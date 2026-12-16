# Validation Status and Limitations

## 1. How to interpret status

A source file, testbench, script, or result archive being present in Git does not prove that it was executed successfully in the current environment. Likewise, an old PASS log proves only what that specific log records for its own source/configuration state.

Use the current run's **logs/stage_status.csv**, compile logs, simulation logs, manifests, and raw outputs as the evidence for that run. Preserve the commit SHA and tool versions.

## 2. Verification stages in the main runner

The current **scripts/run_all.sh** defines these stages:

- original route-unit test;
- exhaustive route-unit test against the working routing copy;
- exhaustive route-unit test against the original source (the script records the known FIX-1 failure as an expected failure);
- FIFO unit test;
- arbiter unit test;
- full 16-PE NoC testbench;
- optional Verilator lint;
- optional Yosys generic synthesis.

The exact status of a particular execution is in **logs/stage_status.csv**. The runner's stage list is not itself proof that every stage passed in a new environment.

## 3. Routing and network scope

- The active complete buffered network top-level is **muqarnas_noc16**, a 16-PE implementation.
- The parameterized route-selection unit includes 16-PE and 256-PE cases. It is not a complete 256-PE network datapath.
- The current 16-PE top-level exposes a 24-bit configuration field: six possible local links for each of four domains. Both diagonals in one domain cannot be enabled simultaneously.
- The tree hierarchy remains the fallback path; lateral links are same-domain, single-hop alternatives.

## 4. Benchmark comparison limits

The stock BookSim2 package currently runs Mesh, Torus, and Flattened Butterfly baselines. Its README explicitly states that a Muqarnas BookSim plugin or validated cycle-by-cycle adapter is not included in that package. Thus, those results cannot yet be presented as a matched direct comparison against the Muqarnas RTL.

The BST generic smoke configuration does not prove SMART was enabled. EVC is explicitly marked not implemented in the supplied benchmark package.

## 5. Python model limits

The Python cycle model is an independent model of selected microarchitectural semantics. It is not an RTL simulator and is not hardware measurement. Report all its outputs as model-only.

## 6. Synthesis limits

The checked-in Yosys flow is technology-independent generic synthesis. It does not establish physical area, frequency, power, or energy for a target process.

## 7. Historical data and version differences

The repository preserves historical archives and snapshots, including files that differ from current files at the same relative path. The historical manifests record hashes to help distinguish versions. Do not silently replace current source with a historical copy, and do not combine result files from different source snapshots as though they came from one immutable experiment.

## 8. Before a paper or public release

Before making strong claims or publishing the repository publicly:

1. Run the current regression from a clean checkout and save the complete logs.
2. Verify all result CSVs against their raw source logs and manifests.
3. Record tool versions and the exact commit used for each reported result.
4. Review third-party source, licenses, and redistribution obligations.
5. Review the repository for credentials, private data, local paths, and machine-specific information.
6. Add an explicit project license only after deciding the intended reuse terms.
7. Tag a stable release and cite that exact version in the paper.

This guide intentionally avoids declaring any unverified current run as passing.
