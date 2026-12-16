# Muqarnas-NoC archive audit — 15 November 2026

## Source coverage

The uploaded archive contains the Muqarnas RTL project, testbench files, scripts, synthesis output, logs and results folders, plus the BookSim2 upstream source under `muqarnas_benchmark/external/booksim2`. It does not contain the full `muqarnas_benchmark` project root/harness, nor the runner's expected `config/openloop_v2.json` file. The open-loop run configuration can be reconstructed from preserved manifests, but the original project-level benchmark harness is incomplete in this archive.

## RTL topology confirmed from source

`rtl/common/mq_funcs.svh` defines the row-major PE-to-domain mapping. Domain PE sets are D0={0,1,4,5}, D1={2,3,6,7}, D2={8,9,12,13}, D3={10,11,14,15}. `rtl/top/muqarnas_noc16.sv` instantiates 16 PE tiles, 4 domain switches and one root switch. The fixed backbone is 20 bidirectional logical links. The 24-bit configuration has six candidate links per domain, with simultaneous activation of both diagonals prohibited. `24'h7df7df` enables the 4 axial links and main diagonal in each domain, giving 20 active lateral links.

`rtl/router/mq_tile.sv` explicitly implements terminal-only PE tiles. Each tile injects a packet either upward into the domain switch or directly to a connected PE destination over one lateral link. Incoming traffic is ejected to the PE; tiles do not forward transit packets. A general shortest-path route over the AnyNet graph would therefore be semantically wrong unless it is constrained by source and destination. The supplied custom routing patch does that.

The current top-level packet format is 40 bits and carries one flit per packet. The open-loop testbench creates synthetic Uniform, Transpose and Hotspot patterns; it does not itself establish actual CNN layer communication traces.

## Existing RTL open-loop measurements

The preserved 20%-rate open-loop campaign has 12 test cases (3 patterns × 2 seeds × 2 configurations). The runner generates a stochastic source trace for Tree-only, then replays the exact same `traffic_trace.csv` in Express mode; its file-equality check succeeded in the records. The 12 cases completed with packet accounting equality and drain completion. Means over the two recorded seeds show:

| Pattern | Tree-only E2E latency | Express E2E latency | Relative change |
|---|---:|---:|---:|
| Uniform | 11.6296 | 10.4894 | −9.80% |
| Transpose | 4.0944 | 4.0944 | 0.00% |
| Hotspot | 204.0272 | 164.1685 | −19.54% |

Hotspot delivered throughput increased from 2.098 to 2.239 packets per measurement cycle (+6.72%) in this campaign. These are workload-specific, short-window RTL results with two seeds, one injection setting, 500 measurement cycles, synthetic traffic and RX stalls disabled. They compare only the two Muqarnas configurations, not external competitors.

The 30%-rate run directory is incomplete: 8 cases are present (Uniform and Transpose only), with Hotspot missing. The summary CSV is only a header, so it must not be mistaken for an aggregated benchmark result.

## BookSim findings

BookSim2 upstream AnyNet accepts a user graph, and the correct 21-router / 16-terminal topology can be represented. However, stock `min_anynet` permits shortest-path transit through PE routers, which contradicts the terminal-only RTL. A source-aware `muqarnas_anynet` routing function has been prototyped and smoke-tested on a detached BookSim source copy.

The upstream BookSim `main.cpp` in the supplied source returns `-1` when `Simulate()` reports success and `0` when it reports failure. This inverts conventional process exit codes; the patch included here corrects it to success 0 / failure 1.

The BookSim smoke run used stock BookSim traffic generation, not byte-for-byte replay of the RTL traffic trace. No numerical smoke result is presented as research evidence.

## RTL/synthesis and flow issues

The project reports a standalone Verilator lint pass with zero warnings and Yosys Generic synthesis pass/no inferred latches, with a disclosed memory-to-register warning. Generic cell counts and SKY130 mapped-cell area are not physical place-and-route timing, energy or final silicon area.

The archived `scripts/run_all.sh` mishandles the Verilator include option because `INC="-I rtl/common"` is unquoted as a string expansion; Verilator receives split arguments. It records the lint stage failure but does not propagate that result into `overall`, so the shell command can return 0 while the lint stage is marked `WARN_OR_FAIL`. This regression runner must be repaired before reporting an aggregate full pass.

## Conclusion of audit

The uploaded project supports a credible claim of a preliminary workload-dependent benefit of Express over Tree-only within the current 16-PE RTL prototype. It does not currently support a claim that Muqarnas-NoC outperforms Mesh, Torus, Flattened Butterfly, Rhr-NoC, HT-NoC, Eyeriss v2, or complete CNN accelerators. The next necessary step is exact trace-driven BookSim injection, calibration against RTL, followed by matched comparisons and genuine CNN communication traces.
