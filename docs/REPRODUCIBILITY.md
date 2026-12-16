# Reproducibility and Execution

## 1. Environment

The main RTL flow is designed for a Linux/Ubuntu environment. The repository includes an environment inventory script:

    bash scripts/inspect_environment.sh

It records OS details and availability/version information for tools including Icarus Verilog (iverilog and vvp), Verilator, GTKWave, Yosys, Make, Python 3, and Git. The script writes **logs/environment.txt**.

### Required and optional tools

- **Required for the main RTL regression:** Icarus Verilog compiler (iverilog) and runtime (vvp).
- **Required for open-loop runner:** Python 3, iverilog, and vvp (except compile-only mode still requires iverilog).
- **Optional in scripts/run_all.sh:** Verilator lint and Yosys generic synthesis. If unavailable, the script records that the stage was not run.
- **BookSim2/BST:** built and invoked through the separate package under **benchmark/muqarnas_benchmark/**; do not assume that the root RTL regression builds or runs them.

Install tool packages using the package manager appropriate to the Ubuntu release in use. Record actual tool versions from **logs/environment.txt**; do not assume that a package name or version is identical across Ubuntu releases.

## 2. Main RTL regression

From the repository root:

    bash scripts/run_all.sh quick

For the longer full-network traffic run:

    bash scripts/run_all.sh

The script creates/updates **build/**, **logs/**, **waveforms/**, **results/**, **synthesis/**, and **reports/**. It executes:

1. Original route-unit test.
2. Exhaustive route test using the working routing copy.
3. Exhaustive route test using the original route-unit source. A failure is recorded as EXPECTED_FAIL(bug FIX-1) by the script rather than treated as an ordinary unexpected failure.
4. FIFO unit test.
5. Round-robin arbiter unit test.
6. Full 16-PE NoC testbench.
7. Optional Verilator lint.
8. Optional Yosys generic synthesis.

The script writes **logs/stage_status.csv** and stage-specific compile/simulation logs. Its final exit code reflects the executed regression stages, while optional lint/synthesis status is also recorded in the status file. Always inspect the CSV and logs; do not infer that every optional stage passed merely because the shell command returned zero.

The quick argument adds the testbench's +quick runtime option. It does not mean that every stage in the script is skipped or that all benchmark workloads are run.

## 3. Open-loop RTL runner

The open-loop flow is separate from **scripts/run_all.sh**. Its default configuration is **config/openloop_v2.json**, and the runner is **scripts/run_openloop_v2.py**.

Compile only (default):

    python3 scripts/run_openloop_v2.py --mode compile-only

Short smoke case:

    python3 scripts/run_openloop_v2.py --mode smoke

Configured benchmark:

    python3 scripts/run_openloop_v2.py --mode benchmark

Use a different JSON configuration with:

    python3 scripts/run_openloop_v2.py --mode benchmark --config path/to/config.json

Each run receives a new directory under **results/v2/**, containing a manifest.json, build output, logs, and per-case outputs. The manifest records configuration, commands, case parameters, timestamps, and status.

### Current default benchmark configuration

The checked-in **config/openloop_v2.json** specifies:

- source queue depth: 128;
- overflow policy: fail;
- warm-up: 100 cycles;
- measurement: 500 cycles;
- drain limit: 5,000 cycles;
- offered rate parameter: 200 per 1,000;
- seeds: 1 and 2;
- patterns: uniform, transpose, hotspot;
- configurations: tree-only (0) and express (1).

The runner generates a traffic trace for the first configuration and replays that trace for the next configuration. It checks that the generated and replayed trace files match byte-for-byte. This is a useful control for paired configuration runs, but it does not by itself establish equivalence with BookSim2 or another simulator.

The smoke settings are intentionally different: source queue depth 8, drop_newest overflow policy, uniform traffic, seed 1, rate 400 per 1,000, warm-up 5 cycles, measurement 40 cycles, drain limit 2,000 cycles, and an 8-cycle receive stall. Smoke results must not be presented as the default benchmark sweep.

## 4. BookSim2/BST benchmark package

The separate benchmark package is located at **benchmark/muqarnas_benchmark/**.

Read its local [README](../benchmark/muqarnas_benchmark/README.md) before running it. That package documents its own setup and scripts. Its stock BookSim stage-1 runner expects an executable path in **results/BOOKSIM_BIN_PATH.txt** and uses three configuration files:

- **configs/stage1/mesh4x4.cfg**
- **configs/stage1/torus4x4.cfg**
- **configs/stage1/flattened_bfly4.cfg**

The checked-in smoke/baseline configurations use 16 nodes (k=4,n=2), uniform traffic, injection rate 0.02, packet size 5 flits, four VCs, VC buffer size four, IQ routers, three warm-up periods, and a sample period of 10,000. These are baseline/smoke settings, not final paper settings.

The stage-2 status script can run a generic BST smoke configuration if its executable is available. The script explicitly says that this does not prove SMART was enabled. It writes EVC as not implemented. Follow the benchmark README's warnings and do not claim SMART/EVC measurements without mechanism-specific configuration and evidence.

## 5. Reproduction record

For every new run, preserve:

- repository commit SHA and branch/tag;
- OS and architecture;
- tool versions;
- exact command line and configuration file;
- topology/configuration and traffic pattern;
- offered load, seed, warm-up, measurement, and drain windows;
- packet/flit width, FIFO depth, VC count, router pipeline and allocator settings where applicable;
- raw logs, trace files, manifests, and output CSVs.

A rerun is not a reproduction merely because a script exits successfully. Check the PASS marker, status CSV, generated artifacts, packet accounting, and any warnings or failures.
