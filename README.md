# Luleå RTL

Run Meson from the repository root. It uses C11, C++20, Ninja, GoogleTest, and
Python 3.12 or newer with `python-dotenv` for the shared fixtures.
The default build includes debug symbols and optimization.

```sh
meson setup build
meson compile -C build
meson test -C build --print-errorlogs
```

| Component | Build target | Test suite | Lint target |
| --- | --- | --- | --- |
| [Cache generator](cache_gen/README.md) | `cache_gen` | `cache_gen` | `lint-cache-gen` |
| [C++ libraries](libs_cpp/lulea_verify/README.md) | `libs_cpp` | `libs_cpp` | `lint-libs-cpp` |
| [Golden model](golden_model/README.md) | `golden_model` | `golden_model` | |

```sh
meson compile -C build cache_gen
meson test -C build --suite cache_gen --print-errorlogs
meson compile -C build lint-cache-gen
meson compile -C build lint --ninja-args=-k,0
```

The last command runs both lint targets and keeps checking if one fails.
`lint-cppcheck` and `lint-clang-tidy` each run one tool across both components.
`lint-libs-cpp` runs `cppcheck` across `libs_cpp/` and `clang-tidy` on `lulea_common`.
Use `lulea_builder` or `lulea_model` to build just the CLI or the C library.

## Generate RTL memory images

Set `MRT_SOURCE_DIR` in `.env` or pass it to Make. The editable paths are
at the top of `Makefile`.

| Command | Output |
| --- | --- |
| `make` or `make all` | Convert and sample routes, then generate the RTL memory images. |
| `make rtl-mem` | Build `lulea_builder` and generate the nine `.mem` files in `rtl/mem/`. |
| `make tables` | Convert MRT dumps, then sample the converted tables. |
| `make convert` | Convert MRT dumps into `tables_build/converted/`. |
| `make sample` | Sample the converted tables into `tables_build/sampled/`. |

`rtl-mem` uses the 9,216-route RouteViews sample at `seed_58` by default.
Set `ROUTE_TABLE` to select a different LRB1 file. The conversion checks
the size of each bank against the RTL configuration before publishing the
Vivado images.

```sh
make all MRT_SOURCE_DIR=/path/to/mrt_dumps ROUTE_TABLE=/path/to/sampled/routes.bin
```
