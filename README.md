# Muqarnas-NoC-RTL

Research RTL, verification, simulation, and provenance repository for the Muqarnas Network-on-Chip project.

## Start here

- [Technical guide](docs/TECHNICAL_GUIDE.md) — architecture, RTL modules, packet format, hierarchy, and configurable links.
- [Reproducibility guide](docs/REPRODUCIBILITY.md) — environment, commands, test stages, open-loop runner, and BookSim2/BST workflows.
- [Results and methodology](docs/RESULTS_AND_METHODOLOGY.md) — result classes, metric definitions, and fair-comparison requirements.
- [Repository map](docs/REPOSITORY_MAP.md) — source, tests, scripts, results, benchmark and provenance directories.
- [Validation and limitations](docs/VALIDATION_AND_LIMITATIONS.md) — what the current artifacts do and do not establish.
- [راهنمای فارسی](docs/USER_GUIDE_FA.md) — راهنمای سریع فارسی.

## Current implementation scope

The active complete buffered RTL top-level is **muqarnas_noc16**, a 16-PE network arranged as four 2×2 domains. It has four domain switches and one root switch. The tree path is always present; each domain has six configurable local pair links, controlled by a 24-bit configuration input.

The repository also contains a parameterized routing-decision unit with 16-PE and 256-PE cases. That unit is not a complete 256-PE buffered NoC implementation. See the technical guide for the distinction.

## Experiments: keep result classes separate

The repository contains:
- SystemVerilog RTL testbench results;
- independent Python cycle-model results;
- stock BookSim2 topology baseline results;
- BST smoke/status artifacts;
- technology-independent Yosys synthesis outputs.

These are different experiment classes. **Python model-only values are not RTL measurements. Stock BookSim2 Mesh/Torus/Flattened-Butterfly runs are not yet a matched direct comparison against Muqarnas RTL.** The current benchmark package does not include a validated Muqarnas BookSim topology plugin/adapter. The generic BST smoke flow does not prove SMART was enabled; EVC is marked not implemented in the supplied package.

## Quick RTL regression

On a Linux/Ubuntu environment with Icarus Verilog installed, from the repository root:

```bash
bash scripts/inspect_environment.sh
bash scripts/run_all.sh quick
```

For the longer full-network regression:

```bash
bash scripts/run_all.sh
```

Inspect `logs/stage_status.csv` and the stage-specific logs after each run. Optional lint and generic synthesis stages depend on Verilator and Yosys being installed.

For the open-loop flow, see [Reproducibility](docs/REPRODUCIBILITY.md).

## Repository contents

- `rtl/` — synthesizable RTL and routing-decision sources.
- `tb/` — SystemVerilog testbenches and handshake checker.
- `scripts/` and `config/` — regression, open-loop automation, model, and configurations.
- `benchmark/muqarnas_benchmark/` — separate BookSim2/BST benchmark package.
- `results/`, `logs/`, `synthesis/`, `waveforms/` — generated experiment artifacts.
- `provenance/` — preserved archives, historical snapshots, manifests, and nested Git metadata.

Historical snapshots are retained separately and are not automatically the active source of truth.

## Research and redistribution notes

Before citing results, identify the exact commit, simulator, configuration, seed, traffic, and measurement window. Do not infer physical area, timing, power, or energy from generic Yosys synthesis alone.

Third-party dependencies and archived materials may have separate licenses and redistribution terms. No project-wide reuse license is asserted by this README; review third-party notices and choose an explicit project license before inviting reuse or making the repository public.
