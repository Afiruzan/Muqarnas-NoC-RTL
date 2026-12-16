#!/usr/bin/env python3
"""Plots ONLY from results/csv/summary.csv (real RTL data). Refuses to plot if the file is missing."""
import csv, os, sys
import matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt
p = "results/csv/summary.csv"
if not os.path.exists(p): print("no summary.csv (no real data) - no figure produced"); sys.exit(0)
rows = list(csv.DictReader(open(p)))
os.makedirs("results/figures", exist_ok=True)
for pat in sorted({r["pattern"] for r in rows if r["pattern"] != "burst"}):
    fig, ax = plt.subplots(1, 2, figsize=(8, 3))
    for cfg in ("tree_only", "axial+main_diag"):
        d = sorted([r for r in rows if r["pattern"] == pat and r["cfg"] == cfg], key=lambda r: int(r["rate_per_1000"]))
        x = [int(r["rate_per_1000"])/1000 for r in d]
        ax[0].plot(x, [float(r["mean_mean_latency_cycles"]) for r in d], "o-", label=cfg)
        ax[1].plot(x, [float(r["mean_delivered_flits_per_cycle_per_pe"]) for r in d], "o-", label=cfg)
    ax[0].set(xlabel="offered packets/cycle/PE", ylabel="mean latency (RTL cycles)", title=pat)
    ax[1].set(xlabel="offered packets/cycle/PE", ylabel="delivered flits/cycle/PE")
    ax[0].legend(); fig.tight_layout(); fig.savefig(f"results/figures/rtl_{pat}.png", dpi=150); plt.close(fig)
print("figures written from real RTL data")
