# Double Pipeline

Two Luleå lookup pipelines share nine ROMs through two independent read ports per ROM. Each pipeline accepts one IPv4 address per cycle. The board top has separate `ip1` and `ip2` inputs and a common `en`. It XORs the two port results and folds the two output IPs into one byte to fit the package pin budget. Throughput counts the two internal one-byte port results.

## Post-route comparison

Both out-of-context builds used Vivado 2026.1, `xc7a35tcpg236-1`, the same ROM images, and a 5.75 ns clock constraint. The minimum periods were checked on the routed designs in 10 ps steps. Latency is measured from the input sampling edge to the result edge.

| Metric | Single pipeline (`5f148c7`) | Double pipeline |
| --- | ---: | ---: |
| Setup WNS at 5.75 ns | +0.010 ns | −0.087 ns |
| Hold WHS at 5.75 ns | +0.062 ns | +0.051 ns |
| Shortest passing period | 5.74 ns | 5.84 ns |
| Maximum verified frequency | 174.216 MHz | 171.233 MHz |
| Latency in clock cycles | 13 | 13 |
| Latency at maximum frequency | 74.62 ns | 75.92 ns |
| Port results per cycle | 1 | 2 |
| Peak throughput | 174.22 MB/s (1.394 Gbit/s) | 342.47 MB/s (2.740 Gbit/s) |
| LUTs | 643 | 1,146 |
| Slice registers | 562 | 1,054 |
| BRAM tiles after synthesis | 43 / 50 | 50 / 50 |
| BRAM tiles after routing | 43 / 50 | 50 / 50 |

The double pipeline increases peak throughput by 96.6%. During synthesis, Vivado uses shared physical read ports for eight ROMs. For `L3 POP`, it combines both ports of one RAMB36E1 into a 64-bit read (36 + 28 bits) and infers one copy per channel. This mapping is already present in the synthesis netlist, and the BRAM count stays the same through implementation.

## Board top

The current top with folded outputs completed routing at 5.75 ns (173.9 MHz) with +0.096 ns setup WNS and +0.025 ns hold WHS. It uses 84 of 106 I/O pins and all 50 BRAM tiles. The folded outputs retain the double pipeline's BRAM count of 49 RAMB36E1 and 2 RAMB18E1 after synthesis. At that clock the two internal pipelines produce up to 347.83 MB/s (2.783 Gbit/s), with 74.75 ns latency.

### Best post-route result

The board top reached **187.97 MHz (5.32 ns)** in post-route static timing analysis. At this frequency, pipeline latency is **13 clock cycles (69.16 ns)** from input sampling to result. In Vivado 2026.1, the design was synthesized and implemented for the `xc7a35tcpg236-1` with a 5.30 ns clock constraint, using `Flow_PerfOptimized_high` for synthesis and `Performance_ExploreWithRemap` with post-route physical optimization for implementation. The shortest passing period was verified on the routed checkpoint in 10 ps steps.
