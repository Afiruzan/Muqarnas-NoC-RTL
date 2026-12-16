#!/usr/bin/env python3

import csv
import math
import re
import subprocess
import statistics
from pathlib import Path

ROOT = Path(__file__).resolve().parent
BIN_FILE = ROOT / "results/BOOKSIM_BIN_PATH.txt"

OUT = ROOT / "results/research_benchmark"
CFG_DIR = OUT / "configs"
LOG_DIR = OUT / "logs"

RATES = [0.01, 0.02, 0.05, 0.10, 0.15, 0.20]
SEEDS = list(range(101, 111))

TOPOLOGIES = {
    "mesh4x4": {
        "topology": "mesh",
        "routing_function": "dim_order",
    },
    "torus4x4": {
        "topology": "torus",
        "routing_function": "dim_order",
    },
    "flattened_bfly4": {
        "topology": "flatfly",
        "routing_function": "xyyx",
    },
}

METRICS = [
    "packet_latency",
    "network_latency",
    "flit_latency",
    "hops",
]

T_CRITICAL_95 = {
    2: 12.706, 3: 4.303, 4: 3.182,
    5: 2.776, 6: 2.571, 7: 2.447,
    8: 2.365, 9: 2.306, 10: 2.262,
}

def write_config(name, rate):
    t = TOPOLOGIES[name]

    cfg = CFG_DIR / f"{name}_ir{rate:.3f}.cfg"

    content = f"""
topology = {t['topology']};
k = 4;
n = 2;

routing_function = {t['routing_function']};

router = iq;
num_vcs = 4;
vc_buf_size = 4;
wait_for_tail_credit = 0;

input_speedup = 1;
output_speedup = 1;

traffic = uniform;
injection_rate = {rate};
packet_size = 5;

sim_type = latency;
warmup_periods = 3;
sample_period = 10000;
sim_count = 1;
"""

    cfg.write_text(content.strip() + "\n")
    return cfg


def extract(pattern, log):
    matches = re.findall(pattern, log)
    if not matches:
        return ""
    return matches[-1]


def run_one(name, rate, seed):
    cfg = write_config(name, rate)

    log_file = LOG_DIR / (
        f"{name}_ir{rate:.3f}_seed{seed}.log"
    )

    cmd = [
        str(BIN),
        str(cfg),
        f"seed={seed}",
    ]

    print(
        f"Running {name:18s} "
        f"rate={rate:.3f} seed={seed}"
    )

    with log_file.open("w") as f:
        result = subprocess.run(
            cmd,
            stdout=f,
            stderr=subprocess.STDOUT,
            text=True,
        )

    log = log_file.read_text(errors="replace")

    packet = extract(
        r"Packet latency average = ([0-9.]+)", log
    )

    network = extract(
        r"Network latency average = ([0-9.]+)", log
    )

    flit = extract(
        r"Flit latency average = ([0-9.]+)", log
    )

    hops = extract(
        r"Hops average = ([0-9.]+)", log
    )

    unstable = "Simulation unstable, ending" in log

    completed = (
        "Overall Traffic Statistics" in log
        and "Total run time" in log
        and packet != ""
        and network != ""
        and flit != ""
        and hops != ""
    )

    if unstable:
        status = "UNSTABLE"
    elif completed:
        status = "COMPLETED"
    else:
        status = "INCOMPLETE"

    print(
        f"  {status:12s} "
        f"packet={packet} "
        f"flit={flit} hops={hops}"
    )

    return {
        "topology": name,
        "injection_rate": rate,
        "seed": seed,
        "exit_code": result.returncode,
        "status": status,
        "packet_latency": packet,
        "network_latency": network,
        "flit_latency": flit,
        "hops": hops,
        "log_file": str(log_file.relative_to(ROOT)),
    }


def summarize(rows):
    output = []

    for name in TOPOLOGIES:
        for rate in RATES:
            group = [
                r for r in rows
                if r["topology"] == name
                and r["injection_rate"] == rate
                and r["status"] == "COMPLETED"
            ]

            for metric in METRICS:
                values = [
                    float(r[metric])
                    for r in group
                    if r[metric] != ""
                ]

                n = len(values)

                if n == 0:
                    mean = sd = ci_low = ci_high = ""
                else:
                    mean = statistics.mean(values)

                    if n >= 2:
                        sd = statistics.stdev(values)
                        t = T_CRITICAL_95.get(
                            n, 1.96
                        )
                        margin = t * sd / math.sqrt(n)
                        ci_low = mean - margin
                        ci_high = mean + margin
                    else:
                        sd = ci_low = ci_high = ""

                output.append({
                    "topology": name,
                    "injection_rate": rate,
                    "metric": metric,
                    "n_completed": n,
                    "mean": mean,
                    "sample_sd": sd,
                    "ci95_low": ci_low,
                    "ci95_high": ci_high,
                    "n_unstable": sum(
                        1 for r in rows
                        if r["topology"] == name
                        and r["injection_rate"] == rate
                        and r["status"] == "UNSTABLE"
                    ),
                })

    return output


def write_csv(path, rows):
    if not rows:
        return

    with path.open("w", newline="") as f:
        writer = csv.DictWriter(
            f,
            fieldnames=list(rows[0].keys())
        )
        writer.writeheader()
        writer.writerows(rows)


def main():
    global BIN

    if not BIN_FILE.exists():
        raise SystemExit(
            "ERROR: results/BOOKSIM_BIN_PATH.txt not found"
        )

    BIN = Path(BIN_FILE.read_text().strip())

    if not BIN.is_absolute():
        BIN = ROOT / BIN

    if not BIN.exists():
        raise SystemExit(
            f"ERROR: BookSim binary not found: {BIN}"
        )

    CFG_DIR.mkdir(parents=True, exist_ok=True)
    LOG_DIR.mkdir(parents=True, exist_ok=True)

    raw = []

    total = (
        len(TOPOLOGIES)
        * len(RATES)
        * len(SEEDS)
    )

    print("=" * 65)
    print("MUQARNAS RESEARCH BENCHMARK")
    print("=" * 65)
    print(f"BookSim: {BIN}")
    print(f"Topologies: {len(TOPOLOGIES)}")
    print(f"Injection rates: {RATES}")
    print(f"Seeds: {SEEDS}")
    print(f"Total simulations: {total}")
    print("=" * 65)

    for rate in RATES:
        for seed in SEEDS:
            for name in TOPOLOGIES:
                raw.append(
                    run_one(name, rate, seed)
                )

                write_csv(
                    OUT / "raw_results.csv",
                    raw
                )

    summary = summarize(raw)

    write_csv(
        OUT / "summary.csv",
        summary
    )

    architecture_status = [
        {
            "architecture": "Muqarnas",
            "status": "NOT_IN_BOOKSIM_YET",
            "reason": (
                "Needs validated BookSim topology and "
                "routing implementation"
            ),
        },
        {
            "architecture": "SMART",
            "status": "REQUIRES_BST_OR_OPENSMART",
            "reason": (
                "Ordinary BookSim IQ router is not SMART"
            ),
        },
        {
            "architecture": "EVC",
            "status": "NOT_IMPLEMENTED",
            "reason": (
                "Requires EVC flow-control and express "
                "channel implementation"
            ),
        },
        {
            "architecture": "IEEE_2026_3D_DRL",
            "status": "REQUIRES_3D_MODEL",
            "reason": (
                "Different 3D topology and physical-cost model"
            ),
        },
    ]

    write_csv(
        OUT / "architecture_status.csv",
        architecture_status
    )

    print("\n" + "=" * 65)
    print("EXPERIMENTS FINISHED")
    print("=" * 65)

    print(f"Raw data: {OUT / 'raw_results.csv'}")
    print(f"Statistics: {OUT / 'summary.csv'}")
    print(f"Model status: {OUT / 'architecture_status.csv'}")

    completed = sum(
        r["status"] == "COMPLETED" for r in raw
    )

    unstable = sum(
        r["status"] == "UNSTABLE" for r in raw
    )

    incomplete = sum(
        r["status"] == "INCOMPLETE" for r in raw
    )

    print(f"\nCompleted: {completed}/{total}")
    print(f"Unstable: {unstable}")
    print(f"Incomplete: {incomplete}")


if __name__ == "__main__":
    main()
