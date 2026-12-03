# ⚡ Luleå Algorithm RTL

A hardware implementation of the **Luleå compressed trie algorithm** for high-speed IPv4 longest-prefix-match (LPM) routing lookup in SystemVerilog, targeting Xilinx Artix-7 (`xc7a35tcpg236-1` / Basys 3).

Built around a **dual-pipeline, shared-BRAM architecture**, the repository also provides a complete end-to-end toolchain: BGP MRT table ingestion, a C++20 cache image builder, a cycle-accurate C golden model, and automated verification across GoogleTest, Verilator, and Vivado.

### 🧠 Core Architecture

The lookup engine splits 32-bit IPv4 addresses using an **18–6–8** hierarchy (`ip[31:14]` → `ip[13:8]` → `ip[7:0]`):

*   **Dual-Pipeline Datapath:** Two independent `pipeline` instances share nine dual-port ROM banks (`lulea_cache`), accepting **two IPv4 addresses per clock cycle** (one lookup/cycle per port).
*   **4-Stage Pipelined Levels:** Each level (`L1`, `L2`, `L3`) registers the masked 64-bit bitmap before popcount reduction, paired with inter-level registers and bypass paths to preserve request order.
*   **Deterministic Latency:** Every lookup completes in **13 clock cycles** regardless of whether it terminates at L1, L2, or L3.

---

## 📊 Post-Route FPGA Results

Measured on **Xilinx Artix-7 (`xc7a35tcpg236-1`)** with Vivado 2026.1 using a 9,216-route RouteViews snapshot (`rib.20251101.0000`, `seed_58`):

| Metric | Single Pipeline | Dual Pipeline (OOC) | Board Top (Folded I/O) |
| --- | ---: | ---: | ---: |
| **Max Verified Frequency** | 174.22 MHz | 171.23 MHz | **187.97 MHz** |
| **Shortest Period** | 5.74 ns | 5.84 ns | **5.32 ns** |
| **Pipeline Latency** | 13 cycles (74.62 ns) | 13 cycles (75.92 ns) | **13 cycles (69.16 ns)** |
| **Throughput** | 1 lookup / cycle | 2 lookups / cycle | **2 lookups / cycle** |
| **Peak Lookup Rate** | 174.22M / s | 342.47M / s | **375.94M / s** |
| **Peak Byte Rate (8-bit port)** | 174.22 MB/s | 342.47 MB/s | **375.94 MB/s** |
| **Slice LUTs / Registers** | 643 / 562 | 1,146 / 1,054 | 1,143 / 1,278 |
| **BRAM Tiles Used** | 43 / 50 | 50 / 50 | 50 / 50 |

---

## 💻 Software Toolchain & Verification

Beyond the RTL, the repository includes a full **C11 / C++20 / Python** toolchain that turns raw internet BGP routing dumps into verified FPGA memory images and models BRAM scaling:

```text
[ BGP MRT Dumps (.bz2/.gz) ]
        │
        ▼  table_gen (Python + bgpkit-parser)
[ Sampled LRB1 Tables ] ──► stats (BRAM estimation & allocation search)
        │
        ▼  cache_gen (C++20 lulea_builder)
[ 9 Packed Cache Banks ] ──► golden_model (C11 cycle-accurate reference)
        │                             │
        ▼  cache_to_mem.py            ▼  lulea_verify (GoogleTest + linear LPM)
[ Vivado .mem ROM Images ] ◄──── Cross-checked against RTL (Verilator)
```

*   **`table_gen` — BGP Table Ingestion & Sampling:** Streams raw RouteViews and RIPE RIS MRT archives using `bgpkit-parser` without temporary disk unpacking, filters IPv6 and RFC 5549 routes, and generates stratified binary (`LRB1` / `LPB1`) samples across sizes (`1024`–`16384`) using fork Copy-on-Write multiprocessing.
*   **`cache_gen` — C++20 Cache Builder:** `lulea_builder` builds the Luleå `18–6–8` compressed trie from `LRB1` tables, packs the nine `pop` / `chunk` / `seq` binary banks, and reports Artix-7 BRAM tile estimates.
*   **`golden_model` — Cycle-Accurate C11 Model:** `liblulea_model.so` models the lookup pipeline in C11, validates bank capacities, cumulative chunk sums, and pointer bounds on load, and serves as the cycle-by-cycle reference for RTL testbenches.
*   **`libs_cpp` — Shared Core & Verification (`lulea_common`, `lulea_verify`):** Provides the `LRB1` binary reader and a GoogleTest verification harness that checks tree, cache, and golden-model lookups against a linear LPM scan across prefix boundaries, random addresses, and IPv4 sweeps.
*   **`stats` — Memory Modeling & Allocation Search:** Evaluates BRAM growth from `1,024` to `2,097,152` routes across `16-8-8`, `18-6-8`, and `20-4-8` address splits, and searches for per-bank allocations that fit the Basys 3's 50-BRAM budget.

---

## 📁 Project Layout

```text
lulea-algoritm-rtl/
├── rtl/                        # SystemVerilog RTL, Vivado build, and timing docs
│   ├── src/
│   │   ├── include/            # 18-6-8 configuration & shared types (lulea_config.svh)
│   │   ├── lib/                # Dual-port ROM wrapper & tree popcount
│   │   ├── lulea_cache/        # 9-bank dual-port cache & SystemVerilog interfaces
│   │   ├── pipeline/           # L1/L2/L3 stages, seq address calc, top pipeline
│   │   └── top.sv              # Dual-pipeline board top
│   ├── scripts/                # Cache binary -> Vivado .mem converter
│   ├── constraints/            # Basys 3 XDC constraints
│   └── docs/                   # Timing experiments & architectural decisions
├── cache_gen/                  # C++20 Luleå cache builder (lulea_builder)
├── golden_model/               # Cycle-accurate C11 reference model (liblulea_model.so)
├── libs_cpp/                   # Shared LRB1 reader (lulea_common) & test harness (lulea_verify)
├── table_gen/                  # Python BGP MRT converter & stratified table sampler
├── stats/                      # BRAM memory estimation & allocation search tools
├── sim_build/                  # Verilator pipeline simulation & Vivado timing snapshots
├── docs/                       # Architecture diagrams (.drawio) & IPv4 stats
├── Makefile                    # Automation for table conversion, sampling, and .mem generation
└── meson.build                 # Unified C/C++ build, test, and lint configuration
```

---

## 🛠️ Prerequisites

*   **C / C++ Toolchain:** C11 & C++20 compiler, Meson (`>= 1.1.0`), Ninja, GoogleTest
*   **Python:** Python 3.12+ with dependencies from `requirements.txt` (`python-dotenv`, `pybgpkit-parser`, `numpy`, `pandas`, etc.)
*   **Hardware Tools _(optional)_:** Verilator (`5.052+`) for RTL simulation, Xilinx Vivado (`2025.2` / `2026.1`) for synthesis & STA

Install Python dependencies:

```bash
python3 -m pip install -r requirements.txt
```

---

## 🚀 Quick Start (Build & Test)

Configure and compile all C/C++ components (`cache_gen`, `libs_cpp`, `golden_model`) and run the test suite from the repository root:

```bash
meson setup build
meson compile -C build
meson test -C build --print-errorlogs
```

Run individual targets or static analysis (`cppcheck` / `clang-tidy`):

```bash
meson compile -C build cache_gen
meson test -C build --suite cache_gen --print-errorlogs
meson compile -C build lint --ninja-args=-k,0
```

| Component | Build Target | Test Suite | Lint Target |
| --- | --- | --- | --- |
| [Cache Generator](cache_gen/README.md) | `cache_gen` | `cache_gen` | `lint-cache-gen` |
| [C++ Libraries](libs_cpp/lulea_verify/README.md) | `libs_cpp` | `libs_cpp` | `lint-libs-cpp` |
| [Golden Model](golden_model/README.md) | `golden_model` | `golden_model` | — |

---

## 💾 Generating RTL Memory Images

The root `Makefile` automates MRT conversion, table sampling, `lulea_builder` execution, and `.mem` generation into `rtl/mem/`. Set `MRT_SOURCE_DIR` in `.env` or pass variables directly:

```bash
make all MRT_SOURCE_DIR=/path/to/mrt_dumps ROUTE_TABLE=/path/to/sampled/routes.bin
```

| Command | Action |
| --- | --- |
| `make` / `make all` | Convert and sample MRT dumps, then generate all 9 RTL `.mem` images |
| `make rtl-mem` | Build `lulea_builder` and write the 9 `.mem` files to `rtl/mem/` |
| `make tables` | Convert raw MRT dumps and generate sampled `LRB1` tables |
| `make convert` | Convert MRT dumps into `tables_build/converted/` |
| `make sample` | Sample converted tables into `tables_build/sampled/` |

> By default, `make rtl-mem` uses the 9,216-route RouteViews sample (`seed_58`) and validates bank capacities against `rtl/src/include/lulea_config.svh` before writing the Vivado ROM images.

---

## 🔬 RTL Simulation & Synthesis

### Verilator Simulation

Run the cycle-accurate RTL simulation (checks `valid`, 32-bit `ip_out`, `payload`, and 13-cycle latency):

```bash
cd sim_build/verilator-pipeline
./run.sh
```

### Vivado Out-of-Context Synthesis

Synthesize `top` for `xc7a35tcpg236-1` and generate post-synth checkpoint & utilization reports in `rtl/prj/`:

```bash
cd rtl
./build_run.sh
```

---

## 📚 Documentation Map

| Document | Scope |
| --- | --- |
| [rtl/docs/double_pipeline.md](rtl/docs/double_pipeline.md) | Dual-pipeline architecture, BRAM sharing, and best post-route timing |
| [rtl/docs/interlevel_registers.md](rtl/docs/interlevel_registers.md) | L1 → L2 and L2 → L3 register stages and bypass paths |
| [rtl/docs/popcount_pipeline.md](rtl/docs/popcount_pipeline.md) | Popcount stage balancing and mask-register experiments |
| [sim_build/verilator-pipeline/README.md](sim_build/verilator-pipeline/README.md) | Verilator RTL testbench and simulation driver |
| [cache_gen/README.md](cache_gen/README.md) | `lulea_builder` CLI, binary cache layout, and BRAM estimation |
| [golden_model/README.md](golden_model/README.md) | Cycle-accurate C11 lookup model and clocking semantics |
| [libs_cpp/lulea_verify/README.md](libs_cpp/lulea_verify/README.md) | Shared verification framework and `LRB1` fixtures |
| [table_gen/README.md](table_gen/README.md) | BGP MRT conversion and stratified sampling pipeline |
| [stats/README.md](stats/README.md) | Memory estimation scripts and BRAM allocation search |
