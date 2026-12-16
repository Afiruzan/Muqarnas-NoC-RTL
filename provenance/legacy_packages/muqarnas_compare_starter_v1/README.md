# Muqarnas-NoC BookSim2 comparison starter (engineering prototype)

## What this package does

This starter creates a BookSim2 `AnyNet` representation of the **current 4×4 / 16-PE RTL** and applies a source-aware routing callback that matches the terminal-only behavior of `rtl/router/mq_tile.sv`.

It also fixes a stock BookSim2 process exit-code inversion: in the supplied `main.cpp`, a successful `Simulate()` returns `-1` from `main`, while an unsuccessful run returns `0`. The patch changes this to conventional success `0` / failure `1` so shell scripts can classify runs correctly.

This is a topology and routing integration step. It does **not** establish that Muqarnas is better than Mesh, Torus, Flattened Butterfly, Rhr-NoC, HT-NoC, Eyeriss v2, or any other competitor.

## Important RTL facts encoded

- 16 PE terminals (IDs 0–15), row-major.
- 4 domain switches (router IDs 16–19) and root switch (router ID 20): 21 routers total.
- Domain mapping from `mq_funcs.svh`:
  - D0: PEs 0, 1, 4, 5
  - D1: PEs 2, 3, 6, 7
  - D2: PEs 8, 9, 12, 13
  - D3: PEs 10, 11, 14, 15
- 20 fixed tree backbone links.
- Configuration `24'h7df7df` selects the four axial links plus the main diagonal in each 2×2 domain: 20 enabled lateral links. It does not enable the anti-diagonal.
- Tile routers are terminal-only. A lateral edge is used only when the current source PE has a direct link to the destination PE; a packet is never forwarded through a third PE tile.
- Current RTL packet is one 40-bit flit; the starter smoke uses `packet_size=1`.

## Install

1. Extract this package.
2. Go to the BookSim2 source folder in the VM, expected in this setup at:
   `~/Downloads/muqarnas_benchmark/external/booksim2/src`
3. Apply the patch (it creates timestamped backups first):

```bash
python3 /path/to/package/scripts/apply_booksim_patch.py \
  --booksim-src "$HOME/Downloads/muqarnas_benchmark/external/booksim2/src"
```

4. Rebuild:

```bash
cd "$HOME/Downloads/muqarnas_benchmark/external/booksim2/src"
make -j2
```

5. Run the graph/routing smoke test:

```bash
bash /path/to/package/scripts/run_smoke.sh \
  "$HOME/Downloads/Muqarnas-NoC-RTL-Final" \
  "$HOME/Downloads/muqarnas_benchmark/external/booksim2/src"
```

The smoke script stores its files under a new `results/booksim_muqarnas_smoke_<UTC timestamp>` folder and does not overwrite old results.

## Critical limitations before any superiority claim

1. **No exact RTL trace replay in stock BookSim yet.** The existing RTL `traffic_trace.csv` captures cycle, source, PID, destination, and payload. The supplied BookSim TrafficManager generates arrivals/destinations internally from an injection process and traffic pattern; the smoke runner does not replay the RTL trace byte-for-byte. A proper comparison still needs trace-driven injection in BookSim or a common trace-driven cycle model.
2. **No real CNN trace set is present in the uploaded archive.** Current RTL open-loop patterns are synthetic Uniform, Transpose, and Hotspot. They are useful for network microbenchmarks, not a substitute for ResNet-50/MobileNetV3/EfficientNet traces.
3. **This AnyNet abstraction does not reproduce the RTL datapath/buffers/arbiter cycle-by-cycle.** The custom route function preserves routing semantics, but BookSim router implementation, VC/buffer behavior and link timing still require calibration against RTL. In the graph, disabled candidate ports are absent; this is not an area/PPA comparison.
4. **The current RTL is 16 PE, not 256 PE.** The 256-PE route selector must not be reported as a complete 256-PE buffered network.
5. **The smoke run is not a benchmark.** It uses one seed and a low uniform injection rate. Do not use its latency or hop counts as evidence in a paper.
6. **Competitor implementations are not all in the uploaded archive.** Mesh/Torus/Flattened Butterfly can be evaluated via BookSim built-ins. Rhr-NoC and HT-NoC require faithful reconstruction from their original papers before a direct comparison.
7. **PPA remains separate.** BookSim results do not produce physical area, timing or energy. Those require a consistent synthesis/physical-design/power flow for each implementation.

## Recommended sequence

1. Apply this patch and pass the smoke test.
2. Add trace replay to BookSim TrafficManager and demonstrate that injected `(cycle,src,dst)` events match the RTL trace exactly.
3. Calibrate BookSim Muqarnas timing against RTL for isolated routes and contention cases; document the residual differences.
4. Add Mesh, Torus and Flattened Butterfly with identical traffic events and matched buffer/VC/allocator assumptions.
5. Reconstruct Rhr-NoC and HT-NoC only from the complete original specifications; record every modeling deviation.
6. Generate CNN communication traces from a fixed mapping/dataflow and replay exactly the same events on every network.
7. Add area, timing and energy analysis under a common technology and tool flow.
8. Run enough independent seeds/rates to obtain confidence intervals and saturation curves.

## Current test result in package development

The patched BookSim source compiled in an isolated test copy. The tree-only and express AnyNet smoke runs both terminated successfully and emitted latency/hop statistics. These were software sanity checks only; the numerical values are intentionally not reported here as benchmark results.
