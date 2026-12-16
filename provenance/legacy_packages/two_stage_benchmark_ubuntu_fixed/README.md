# Muqarnas NoC: two-stage benchmark package

## Scope and honesty statement

This package is a reproducible Ubuntu setup and execution harness built around the RTL source archive supplied for this project. The supplied RTL implements 16 PEs in four domains. It is not the 256-PE future architecture.

**Important:** this package does not pretend that BookSim's stock Mesh/Torus/Flattened-Butterfly results are already a fair comparison against Muqarnas RTL. Stock BookSim supports common topologies and is cycle-accurate, but the current source archive does not contain a Muqarnas BookSim topology plugin. The Muqarnas RTL regression and BookSim runs are therefore reported separately until a validated common-model Muqarnas plugin/adapter is implemented.

Likewise, BST is the selected path for SMART-style single-/multi-hop bypass evaluation. EVC is not implemented in the supplied archive; do not report EVC results until its mechanism is implemented and validated.


## One-command execution

After extracting the archive, run the complete available flow with:

```bash
bash RUN_ALL.sh
```

This installs the required tools, builds BookSim2/BST where the upstream source layout permits, runs the Muqarnas RTL quick regression, runs stock BookSim topology baselines, and writes SMART/EVC status files. It uses one build job to reduce memory pressure on a small Ubuntu VM. The master log is saved under `results/RUN_ALL_*.log`. A successful script completion does **not** mean all architecture comparisons are scientifically matched: see the scope and validation requirements below.

## 1. Ubuntu VM setup

Recommended for the current VM: run one build at a time (`-j1`); avoid parallel builds and high injection-rate sweeps. From this directory:

```bash
chmod +x scripts/*.sh
./scripts/install_ubuntu.sh
```

This installs Icarus Verilog, Verilator, compiler tools, BookSim2 and the public BST baseline repository. Upstream references:
- BookSim2: https://github.com/booksim/booksim2
- BST baseline: https://github.com/farabimahmud/booksim-bst-unican

## 2. Stage 1: fast topology baselines + Muqarnas RTL regression

Run the Muqarnas RTL regression:

```bash
./scripts/run_rtl_regression.sh
```

Run the three stock BookSim baselines:

```bash
./scripts/run_stage1_booksim.sh
```

Current configs use 16 nodes (`k=4,n=2`), uniform traffic, packet size 5 flits, 4 VCs and buffer depth 4. They are smoke/baseline configs, not final paper settings. First verify BookSim accepts `flattened_bfly` on the installed revision. If the topology name differs, check `external/booksim2/src` and update only that config's topology identifier.

### What is needed before the final four-way stage-1 claim

1. Implement Muqarnas as a BookSim topology/routing extension, preserving four domains, always-on tree links and configurable express links; OR build a trace-driven adapter that has been validated cycle-by-cycle against the RTL.
2. Feed the same deterministic packet trace (source, destination, injection cycle, packet length) to all four networks.
3. Match flit width, router pipeline, buffer depth, VC count, allocator policy, link latency and endpoint injection/ejection rules.
4. Use identical seeds and offered load, not merely identical nominal rate. Record generated, accepted and delivered packets separately.
5. Validate Muqarnas simulator behavior against RTL on directed and randomized traces before using it for comparative claims.

The current testbench has a self-generated traffic generator; its traffic is not yet a common external trace interface. Thus RTL `+quick` PASS confirms functional regression, not topology superiority.

## 3. Stage 2: SMART and EVC

Run the BST smoke/status script:

```bash
./scripts/run_stage2_status.sh
```

BST is specifically described by its authors as a BookSim-based toolset for single- and multi-hop bypass and includes cycle-accurate bypass router models. Use it for SMART only after checking the exact configuration options and SMART-specific counters in the checked-out revision. The generic smoke config alone does not prove SMART was enabled.

EVC must be modeled separately with its actual virtual-channel/bypass mechanism and resource overhead. No EVC source or validated config was included in the uploaded RTL archive, so the package records EVC as NOT IMPLEMENTED rather than generating fabricated numbers.

## 4. Outputs

- `results/rtl/compile.log`, `results/rtl/run.log`
- `results/stage1_booksim/*.log`
- `results/stage2/BST_STATUS.txt`, `results/stage2/EVC_STATUS.txt`

Keep raw logs and source revision identifiers with every result. Do not merge latency values from the RTL testbench and BookSim until the common timing/traffic model is validated.

## 5. Paper methodology / reporting

Report at least: average latency, 95th/99th percentile latency (if collected consistently), accepted throughput per node per cycle, packet delivery ratio, average/max buffer occupancy, injection stalls, hop count, and router/link area or energy only when measured with a documented implementation flow. Include warm-up, measurement, and drain windows. For each result row include simulator, commit, topology, traffic trace hash, seed, injection load, packet length, VC/buffer settings and router pipeline.

Suggested citations:
- BookSim: Jiang et al., “A Detailed and Flexible Cycle-Accurate Network-on-Chip Simulator,” ISPASS 2013.
- BST: Pérez et al., “BST: A BookSim-based toolset to simulate NoCs with single- and multi-hop bypass,” ISPASS 2020.
