"""Convert the nine packed cache_gen banks to Vivado readmemb images."""

import argparse
import re
from pathlib import Path
from tempfile import TemporaryDirectory


def read_parameter(config: str, name: str) -> int:
    match = re.search(rf"\blocalparam\s+int\s+unsigned\s+{name}\s*=\s*([0-9][0-9_]*)\s*;", config)
    if match is None:
        raise ValueError(f"Expected a decimal literal for RTL parameter {name}")
    return int(match[1])


def write_bank(source: Path, output: Path, width: int, depth: int) -> None:
    data: bytes = source.read_bytes()
    word_count: int = len(data) * 8 // width
    used_bits: int = word_count * width
    packed: int = int.from_bytes(data, "little")

    if word_count > depth:
        raise ValueError(f"{source.name} needs {word_count:,} entries, but the RTL bank holds {depth:,}")
    if len(data) != (used_bits + 7) // 8 or packed >> used_bits:
        raise ValueError(f"Invalid packed data or padding in {source}")

    mask: int = (1 << width) - 1
    with output.open("w", encoding="ascii") as stream:
        for _ in range(word_count):
            stream.write(f"{packed & mask:0{width}b}\n")
            packed >>= width
        # Vivado reads the full ROM range with $readmemb.
        stream.write(("0" * width + "\n") * (depth - word_count))
    print(f"[rtl] {output.name}: {word_count:,}/{depth:,} entries, {width} bits per entry")


def convert_caches(cache_dir: Path, config_path: Path, output_dir: Path) -> None:
    config: str = config_path.read_text(encoding="utf-8")
    output_dir.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(prefix=".rom-images-", dir=output_dir.parent) as temp_dir:
        staging: Path = Path(temp_dir)
        for level in range(1, 4):
            for bank in ("pop", "chunk", "seq"):
                name: str = f"l{level}_{bank}"
                width_param: str = f"L{level}_SEQ_WORD_WIDTH" if bank == "seq" else f"{bank.upper()}_WORD_WIDTH"
                width: int = read_parameter(config, width_param)
                size: int = read_parameter(config, f"{name.upper()}_SIZE_BITS")
                if width < 8 or size < width or size % width:
                    raise ValueError(f"Invalid RTL dimensions for {name}: {size} bits of {width}-bit entries")
                write_bank(cache_dir / f"{name}.bin", staging / f"{name}.mem", width, size // width)

        # Validate all banks before replacing the images used by Vivado.
        output_dir.mkdir(exist_ok=True)
        for image in sorted(staging.iterdir()):
            image.replace(output_dir / image.name)
    print(f"[rtl] Generated nine ROM images in {output_dir}")


def main() -> None:
    parser: argparse.ArgumentParser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("cache_dir", type=Path, help="Directory containing the packed .bin files")
    parser.add_argument("config", type=Path, help="RTL configuration header")
    parser.add_argument("output_dir", type=Path, help="Directory for Vivado .mem files")
    args: argparse.Namespace = parser.parse_args()
    try:
        convert_caches(args.cache_dir, args.config, args.output_dir)
    except (OSError, ValueError) as error:
        parser.exit(1, f"Error: {error}\n")


if __name__ == "__main__":
    main()
