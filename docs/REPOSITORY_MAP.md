# Repository Map

This page describes the main paths identified in the current repository. It is a guide to the project layout, not a claim that every historical artifact is an active executable component.

## Main source and verification

| Path | Purpose |
|---|---|
| rtl/common/ | Shared definitions, PE/domain mapping functions, FIFO, and round-robin arbiter |
| rtl/router/ | Tile and switch RTL |
| rtl/endpoint/ | PE network endpoint wrapper |
| rtl/top/ | Current 16-PE top-level network |
| rtl/routing/ | Working routing-decision RTL used by the exhaustive route test |
| rtl/original/ | Retained original routing-decision source and original route-unit test |
| tb/ | SystemVerilog testbenches and handshake checker |
| scripts/ | Environment inspection, regression automation, metrics aggregation, and Python model/open-loop runner |
| config/ | Open-loop experiment configuration |
| synthesis/ | Generic Yosys synthesis script and generated synthesis artifacts |

## Results and runtime artifacts

| Path | Purpose |
|---|---|
| build/ | Compiled simulator executables (generated) |
| logs/ | Environment, compile, simulation, lint, and stage-status logs |
| waveforms/ | Simulation waveform files |
| results/raw/ | Raw RTL testbench measurement outputs |
| results/csv/ | CSV summaries derived from raw RTL results |
| results/v2/ | Isolated open-loop run directories, manifests, logs, traces, and per-case outputs |
| results/model/ | Python model-only results; not RTL measurements |
| reports/ | Reports and supporting research documents, when generated |

## Separate benchmark package

**benchmark/muqarnas_benchmark/** is a separate Ubuntu benchmark harness. It contains its own README, scripts, configurations, external dependency snapshots, RTL source snapshot, and benchmark outputs. It includes stock BookSim2 topology baselines and a BST status/smoke flow.

The benchmark package contains a separate **rtl_source/** snapshot. Do not assume it is byte-identical to the active root-level **rtl/** tree; use hashes or a source comparison when the distinction matters.

The benchmark package README documents a critical limitation: the current package does not provide a Muqarnas BookSim topology plugin or a cycle-accurate validated adapter. Its stock BookSim results must therefore remain distinct from the Muqarnas RTL measurements.

## Provenance and historical material

| Path | Purpose |
|---|---|
| provenance/legacy_archives/ | Preserved original archives and packages |
| provenance/legacy_snapshots/ | Distinct historical file versions retained without overwriting current files |
| provenance/legacy_packages/ | Extracted historical packages kept in separate directories |
| provenance/nested-git/ | Archived Git metadata for nested third-party repositories |
| provenance/ audit/manifests | Historical hash and provenance records |

Historical archives and snapshots preserve evidence and prior versions. They are not automatically the current source of truth and should not be executed or copied over active source without a deliberate review.

## Suggested starting points

- Start with the root README.md.
- Read [Technical Guide](TECHNICAL_GUIDE.md) to understand the active 16-PE RTL.
- Read [Reproducibility](REPRODUCIBILITY.md) before running scripts.
- Read [Results and Methodology](RESULTS_AND_METHODOLOGY.md) before interpreting CSVs.
- Read [Validation and Limitations](VALIDATION_AND_LIMITATIONS.md) before making research claims.
