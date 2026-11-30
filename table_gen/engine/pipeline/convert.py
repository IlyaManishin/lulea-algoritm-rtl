"""Stage 1: discover binary MRT archives and convert to intermediate route tables."""

from collections.abc import Iterator, Sequence
from dataclasses import dataclass
from enum import Enum, auto
from pathlib import Path

from ..config import CONVERT_WORKERS, INFO_FILENAME, MAGIC_PORT_BIN, PORT_MAP_FILENAME, ROUTE_STEM
from ..core.gen_types import FileFormat, MrtRecord, PortMapping, RouteRecord
from ..core.mrt_reader import MRTParseError, ReaderResponse, parse_mrt_binary
from ..utils.concurrency import run_in_thread_pool
from ..utils.port_mapping import map_next_hops_to_ports
from ..utils.route_writer import save_routes_and_ports

_ARCHIVE_SUFFIXES = (".bz2", ".gz")


@dataclass(frozen=True, slots=True)
class MrtFileEntry:
    path: Path
    rel_parent: Path
    stem: str


class ConvertStatus(Enum):
    SUCCESS = auto()
    SKIPPED = auto()
    ERROR = auto()


@dataclass(frozen=True, slots=True)
class ConvertResult:
    entry: MrtFileEntry
    status: ConvertStatus
    route_count: int = 0
    port_count: int = 0
    total_elements: int = 0
    filtered_ipv6_count: int = 0
    error_message: str = ""


def _strip_archive_suffix(name: str) -> str:
    for suffix in _ARCHIVE_SUFFIXES:
        if name.endswith(suffix):
            return name[: -len(suffix)]
    return name


def discover_mrt_files(source_root: Path) -> list[MrtFileEntry]:
    """Walk source_root and return all MRT file entries."""
    entries: list[MrtFileEntry] = []
    for candidate in sorted(source_root.rglob("*")):
        if not candidate.is_file():
            continue
        rel_parent = candidate.parent.relative_to(source_root)
        stem = _strip_archive_suffix(candidate.name)
        entries.append(MrtFileEntry(
            path=candidate, rel_parent=rel_parent, stem=stem))
    return entries


def output_dir_for(entry: MrtFileEntry, output_root: Path) -> Path:
    return output_root / entry.rel_parent / entry.stem


def _is_already_converted(routes_file: Path, file_format: FileFormat) -> bool:
    out_dir = routes_file.parent
    ports_file = out_dir / PORT_MAP_FILENAME
    info_file = out_dir / INFO_FILENAME
    if not (
        routes_file.exists()
        and routes_file.stat().st_size > 0
        and ports_file.exists()
        and ports_file.stat().st_size > 0
        and info_file.exists()
        and info_file.stat().st_size > 0
    ):
        return False

    # Both route formats share the same port map filename.
    with ports_file.open("rb") as stream:
        binary_ports = stream.read(len(MAGIC_PORT_BIN)) == MAGIC_PORT_BIN
    return binary_ports == (file_format == FileFormat.BINARY)


def _save_convert_info(
    info_path: Path,
    source_file: str,
    reader_resp: ReaderResponse,
    port_map: PortMapping,
    routes: list[RouteRecord],
) -> None:
    with open(info_path, "w", encoding="utf-8") as f:
        f.write(f"source_file: {source_file}\n")
        f.write(f"total_elements: {reader_resp.total_elems}\n")
        f.write(f"unique_routes: {len(routes)}\n")
        f.write(f"unique_ports: {len(port_map)}\n")
        f.write(f"filtered_ipv6: {reader_resp.filtered_ipv6_count}\n")
        f.write(f"skipped_elements: {reader_resp.skipped_elems}\n")


def convert_mrt_file(
    entry: MrtFileEntry,
    output_root: Path,
    *,
    file_format: FileFormat = FileFormat.TEXT,
    force: bool = False,
) -> ConvertResult:
    """
    Parse a binary MRT archive directly via streaming and write converted files.

    Streaming reads .bz2 and .gz directly without temp files on disk/RAM.
    """
    out_dir = output_dir_for(entry, output_root)
    routes_file = out_dir / f"{ROUTE_STEM}{file_format.value}"

    if not force and _is_already_converted(routes_file, file_format):
        return ConvertResult(entry=entry, status=ConvertStatus.SKIPPED)

    label = entry.rel_parent / entry.path.name
    print(f"  [converting] {label} ...", flush=True)

    try:
        reader_resp: ReaderResponse = parse_mrt_binary(entry.path)
    except (OSError, MRTParseError, ValueError) as exc:
        return ConvertResult(
            entry=entry,
            status=ConvertStatus.ERROR,
            error_message=str(exc),
        )

    mrt_records: list[MrtRecord] = reader_resp.routes
    if not mrt_records:
        return ConvertResult(
            entry=entry,
            status=ConvertStatus.ERROR,
            error_message="No valid IPv4 routes found in file",
        )

    port_map: PortMapping = map_next_hops_to_ports(mrt_records)
    hop_to_port: dict[str, int] = {hop: pid for pid, hop in port_map.items()}
    routes: list[RouteRecord] = [
        RouteRecord(prefix=m.prefix, mask=m.mask, port_id=hop_to_port[m.next_hop])
        for m in mrt_records
    ]

    total_elements = reader_resp.total_elems
    filtered_ipv6_count = reader_resp.filtered_ipv6_count

    try:
        out_dir.mkdir(parents=True, exist_ok=True)
        info_path = out_dir / INFO_FILENAME
        _save_convert_info(info_path, entry.path.name, reader_resp, port_map, routes)

        del reader_resp
        del mrt_records

        save_routes_and_ports(
            routes=routes,
            port_map=port_map,
            routes_path=routes_file,
            port_map_path=out_dir / PORT_MAP_FILENAME,
            file_format=file_format,
        )
    except Exception as exc:
        return ConvertResult(
            entry=entry,
            status=ConvertStatus.ERROR,
            error_message=f"Failed to save converted files: {exc}",
        )

    return ConvertResult(
        entry=entry,
        status=ConvertStatus.SUCCESS,
        route_count=len(routes),
        port_count=len(port_map),
        total_elements=total_elements,
        filtered_ipv6_count=filtered_ipv6_count,
    )


def convert_all(
    entries: Sequence[MrtFileEntry],
    output_root: Path,
    *,
    file_format: FileFormat = FileFormat.TEXT,
    force: bool = False,
    max_workers: int = CONVERT_WORKERS,
) -> Iterator[ConvertResult]:
    """Iterate over all MRT entries in parallel and yield conversion results."""
    def _worker(entry: MrtFileEntry) -> ConvertResult:
        return convert_mrt_file(entry, output_root, file_format=file_format, force=force)

    yield from run_in_thread_pool(_worker, entries, max_workers=max_workers)
