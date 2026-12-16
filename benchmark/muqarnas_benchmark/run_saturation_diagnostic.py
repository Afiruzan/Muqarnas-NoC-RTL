#!/usr/bin/env python3

import subprocess
import csv
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent
BIN = Path((ROOT / "results/BOOKSIM_BIN_PATH.txt").read_text().strip())

SOURCE = ROOT / "results/research_benchmark/configs"
OUT = ROOT / "results/saturation_diagnostic"
CFG = OUT / "configs"
LOG = OUT / "logs"

CFG.mkdir(parents=True, exist_ok=True)
LOG.mkdir(parents=True, exist_ok=True)

TOPOLOGIES = ["mesh4x4", "torus4x4", "flattened_bfly4"]
RATES = [0.15, 0.20]
SEED = 101

def extract(pattern, log):
    values = re.findall(pattern, log)
    return values[-1] if values else ""

rows = []

for topology in TOPOLOGIES:
    for rate in RATES:
        rate_text = f"{rate:.3f}"
        source_cfg = SOURCE / f"{topology}_ir{rate_text}.cfg"

        if not source_cfg.exists():
            raise FileNotFoundError(source_cfg)

        config = source_cfg.read_text()

        # Remove unsupported or previously appended diagnostic parameters.
        config = re.sub(
            r"(?m)^\s*latency_thres\s*=.*?;\s*\n?",
            "",
            config
        )
        config = re.sub(
            r"(?m)^\s*max_samples\s*=.*?;\s*\n?",
            "",
            config
        )

        config += "\nmax_samples = 30;\n"

        cfg_file = CFG / f"{topology}_ir{rate_text}.cfg"
        log_file = LOG / f"{topology}_ir{rate_text}_seed{SEED}.log"

        cfg_file.write_text(config)

        cmd = [str(BIN), str(cfg_file), f"seed={SEED}"]

        print(f"\nRunning {topology}, injection={rate_text}")

        with log_file.open("w") as f:
            result = subprocess.run(
                cmd,
                stdout=f,
                stderr=subprocess.STDOUT,
                text=True
            )

        log = log_file.read_text(errors="replace")

        packet_latency = extract(
            r"Packet latency average\s*=\s*([0-9.eE+-]+)", log
        )
        network_latency = extract(
            r"Network latency average\s*=\s*([0-9.eE+-]+)", log
        )
        flit_latency = extract(
            r"Flit latency average\s*=\s*([0-9.eE+-]+)", log
        )
        accepted_packet = extract(
            r"Accepted packet rate average\s*=\s*([0-9.eE+-]+)", log
        )
        accepted_flit = extract(
            r"Accepted flit rate average\s*=\s*([0-9.eE+-]+)", log
        )
        inflight = extract(
            r"Total in-flight flits\s*=\s*(\d+)", log
        )
        runtime = extract(
            r"Total run time\s+([0-9.eE+-]+)", log
        )

        unstable = "Simulation unstable, ending" in log
        parse_error = "Parse error" in log
        latency_abort = "exceeded" in log and "cycles" in log

        has_metrics = bool(packet_latency and accepted_packet)
        has_runtime = bool(runtime)

        if parse_error or not has_metrics:
            status = "ERROR"
        elif unstable:
            status = "UNSTABLE"
        elif has_runtime:
            status = "COMPLETED"
        else:
            status = "INCOMPLETE"

        row = {
            "topology": topology,
            "injection_rate": rate,
            "seed": SEED,
            "status": status,
            "exit_code": result.returncode,
            "packet_latency": packet_latency,
            "network_latency": network_latency,
            "flit_latency": flit_latency,
            "accepted_packet_rate": accepted_packet,
            "accepted_flit_rate": accepted_flit,
            "in_flight_flits": inflight,
            "latency_abort": latency_abort,
            "runtime_seconds": runtime,
            "log_file": str(log_file.relative_to(ROOT)),
        }

        rows.append(row)

        print(
            f"  status={status}, "
            f"packet_latency={packet_latency or 'N/A'}, "
            f"accepted_rate={accepted_packet or 'N/A'}, "
            f"in_flight={inflight or 'N/A'}"
        )

csv_file = OUT / "diagnostic_results.csv"

with csv_file.open("w", newline="") as f:
    writer = csv.DictWriter(f, fieldnames=rows[0].keys())
    writer.writeheader()
    writer.writerows(rows)

print("\n========== SUMMARY ==========")

for row in rows:
    print(
        f"{row['topology']:18s} "
        f"rate={row['injection_rate']:.3f} "
        f"status={row['status']:10s} "
        f"packet_latency={row['packet_latency'] or 'N/A':>12s} "
        f"accepted={row['accepted_packet_rate'] or 'N/A':>10s}"
    )

print("\nCSV:", csv_file)
