# Inter-level pipeline registers

The registered design adds one stage at each of the L1 → L2 and L2 → L3
boundaries. Each stage captures the lookup pointer, IP address, and `valid`.
The L1 and L2 bypass paths delay early results to match the full lookup latency.

## Post-route timing

The baseline is `rtl` before the merge (`64174d55a`). The registered RTL was
measured at `33812f4a2`. Both designs used Vivado 2025.2, the same synthesis,
placement, and routing settings, the `xc7a35tcpg236-1` target, and the same
9,216-route ROM image. Only the pipeline RTL differed within each pair.

| Implementation constraint | Baseline setup WNS | Registered setup WNS |
| --- | ---: | ---: |
| 6.67 ns / 149.9 MHz | +0.034 ns | +0.350 ns |
| 6.10 ns / 163.9 MHz | −0.590 ns | +0.320 ns |
| 5.75 ns / 173.9 MHz | −0.822 ns | +0.168 ns |

Both best routed checkpoints came from the 5.75 ns / 173.9 MHz constraint.
Rechecking each checkpoint with a 10 ps period step gave the following
shortest periods that met both setup and hold. The critical path moved from
the L1 SEQ ROM output to the L2 POP ROM enable in the baseline, to
`offset_right_r[3]` → `u_l1_seq_rom/ENARDEN` in the registered design.

## Latency and throughput

| Metric | Baseline | Registered |
| --- | ---: | ---: |
| Best period / frequency in post-route STA | 6.58 ns / 152.0 MHz | 5.59 ns / 178.9 MHz |
| Result edge for a request accepted on `n` | `n+11` | `n+13` |
| Edge-to-edge latency at 6.67 ns / 149.9 MHz | 73.37 ns | 86.71 ns |
| Edge-to-edge latency at each design's best tested frequency | 72.38 ns | 72.67 ns |
| Throughput at each design's best tested frequency | 152.0 M lookups/s | 178.9 M lookups/s |

Both designs sustain one lookup per cycle. Verilator checked a burst of
10,000 consecutive lookups in both designs, as well as streams with bubbles
and resets. Both implementations used 41.5 BRAM tiles.

Use the registered design with a **5.75 ns / 173.9 MHz** constraint. This
point passed full implementation with +0.168 ns setup slack and +0.104 ns
hold slack. The best measured throughput rose by 17.7%, with nearly equal
edge-to-edge latency at each design's best tested frequency.
