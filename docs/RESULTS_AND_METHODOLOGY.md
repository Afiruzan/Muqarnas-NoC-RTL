# Results and Experimental Methodology

## 1. Non-negotiable result separation

This repository contains multiple experiment classes. They answer different questions and must be reported separately.

| Experiment class | Main location | What it can support |
|---|---|---|
| SystemVerilog RTL | results/raw/, results/csv/, results/v2/, logs/ | Functional and performance observations from the specific RTL testbench and run configuration |
| Python cycle model | scripts/model_noc_cycle.py, results/model/ | Model-level exploration and sanity checks only |
| Stock BookSim2 | benchmark/muqarnas_benchmark/results/stage1_booksim/ and related result folders | Results for the specific stock BookSim topology/configuration |
| BST | benchmark/muqarnas_benchmark/results/stage2/ | Only the exact BST status/smoke experiment that was actually executed |
| Generic Yosys synthesis | synthesis/ | Technology-independent synthesis structure/statistics, not physical PPA |

Never combine values from these classes into one comparison table without a validated common model and an explicit methodology explaining how the metrics were made comparable.

## 2. RTL outputs

The main RTL testbench writes raw measurement files under **results/raw/** (including metrics and packet-level records where enabled). The aggregation script **scripts/summarize_metrics.py** reads **results/raw/metrics_sweep.csv** and writes **results/csv/summary.csv**.

The summarizer groups the actual CSV rows by traffic pattern, configuration, and offered rate. It computes means for the fields present in the source file and counts selected packet-integrity indicators. It does not generate simulation data; if the raw metrics file is absent or empty, it reports that there is nothing to summarize.

The open-loop runner creates isolated run directories under **results/v2/**. The per-run manifest records the configuration and case execution history. Preserve the whole run directory, not only a copied summary, so that raw traces, packet accounting, logs, and parameters remain associated.

The main testbench's documented latency interval begins at the TX/network-acceptance handshake and ends at the destination RX handshake. Source-queueing delay is excluded from that particular latency measure. Do not compare it directly with an end-to-end metric that includes source queueing.

## 3. Python model-only results

The Python implementation in **scripts/model_noc_cycle.py** is explicitly labeled in its source as a cycle-level model, not an RTL simulator. It approximates selected microarchitectural semantics such as depth-four input FIFOs, round-robin grant locking, terminal-only tiles, and single-hop express links.

The existing CSV **results/model/MODEL_ONLY_cycle_model_runs.csv** is a model output. Its measurements must be labeled **Python model-only** in plots, tables, abstracts, and papers. They are not measured RTL results, BookSim results, silicon results, or physical implementation results.

The model is useful for design exploration and expected-value checks, but a model/RTL correspondence claim requires explicit tests against the RTL under matched directed and randomized traffic.

## 4. BookSim2 baseline results

The checked-in stage-1 configurations describe stock Mesh, Torus, and Flattened Butterfly networks. The runner extracts packet latency, network latency, flit latency, and average hops from BookSim logs and records status in a CSV.

These BookSim configurations are separate from the Muqarnas RTL testbench. The benchmark package README states that the current package does not include a Muqarnas BookSim topology plugin or a cycle-by-cycle validated adapter. Therefore, these baseline results are not yet a fair direct performance comparison against Muqarnas RTL.

## 5. BST, SMART, and EVC

The package includes a BST smoke/status flow. A successful generic BST smoke configuration does not prove that SMART was enabled or that SMART-specific counters were measured. The checked-in status script explicitly avoids that claim.

EVC is recorded as not implemented in the supplied benchmark package. Do not publish EVC performance numbers until its mechanism, configuration, implementation, and validation are present.

## 6. Conditions for a fair comparative study

Before making a comparative claim between Muqarnas and Mesh/Torus/Flattened Butterfly or bypass architectures, align at least:

1. Identical deterministic packet traces (source, destination, injection cycle, and packet length).
2. Flit width and packet format.
3. Router pipeline and link latency.
4. Buffer depth and VC count.
5. Allocator/arbitration policy and input/output speedup.
6. Endpoint injection/ejection and backpressure semantics.
7. Offered load, seed set, warm-up, measurement, and drain windows.
8. Packet accounting: generated/offered, queued, accepted, delivered, dropped, and undelivered.
9. Metric definitions and sampling windows.
10. Simulator version, source commit, configuration hash, and exact run command.

The Muqarnas simulation path must be validated against RTL on directed and randomized traces before a common-model comparison is used in a paper. Identical nominal injection-rate numbers are not sufficient if offered traffic or timing semantics differ.

## 7. Synthesis and physical claims

The current **synthesis/synth_generic.ys** script runs technology-independent Yosys synthesis. Its output is not a measured physical area, clock frequency, power, or energy result. Physical claims require a specified process/library, constraints, mapping flow, timing analysis, and (where appropriate) placement and routing.

## 8. Reporting checklist

For each result row, report the experiment class, source commit, simulator and version, topology/configuration, traffic pattern, trace identity/hash, seed, offered load, packet size, VC/buffer parameters, measurement window, and metric definition. Keep raw logs and machine-readable outputs with the result.

If a run failed, overflowed a source queue, dropped packets, did not drain, or ended before completion, report that state explicitly. Do not call it saturation, deadlock, or a successful throughput point unless the relevant conditions were tested and demonstrated.
