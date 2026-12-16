#!/usr/bin/env python3
"""Aggregate results/raw/metrics_sweep.csv (written by the RTL testbench) -> results/csv/summary.csv.
Only processes data that really exists; exits with a message otherwise (never fabricates values)."""
import csv, os, sys, collections
src = "results/raw/metrics_sweep.csv"
if not os.path.exists(src) or os.path.getsize(src) == 0:
    print("no RTL metrics CSV found (simulation was not run) - nothing summarised"); sys.exit(0)
rows = list(csv.DictReader(open(src)))
if not rows: print("metrics CSV has header only"); sys.exit(0)
names = {"0":"uniform","1":"hotspot","2":"transpose","3":"nearest","4":"burst"}
cfgs  = {"0":"tree_only","1":"axial+main_diag"}
grp = collections.defaultdict(list)
for r in rows: grp[(r["pattern"], r["cfg_mode"], r["rate_per_1000"])].append(r)
f = ["mean_latency_cycles","p95_latency","p99_latency","accepted_flits_per_cycle_per_pe","delivered_flits_per_cycle_per_pe","mean_buffered_flits","arb_conflicts"]
os.makedirs("results/csv", exist_ok=True)
with open("results/csv/summary.csv","w",newline="") as o:
    w = csv.writer(o); w.writerow(["pattern","cfg","rate_per_1000","n_seeds"]+["mean_"+x for x in f]+["lost_or_dup_or_corrupt_total"])
    for k,v in sorted(grp.items()):
        m = [sum(float(r[x]) for r in v)/len(v) for x in f]
        bad = sum(int(r["dup"])+int(r["corrupt"])+int(r["misdelivered"])+int(r["pdr_lt_1"]) for r in v)
        w.writerow([names[k[0]],cfgs.get(k[1],k[1]),k[2],len(v)]+[f"{x:.4f}" for x in m]+[bad])
print("wrote results/csv/summary.csv from", len(rows), "real RTL runs")
