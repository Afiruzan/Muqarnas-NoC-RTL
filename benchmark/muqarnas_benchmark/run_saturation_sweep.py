#!/usr/bin/env python3

import subprocess
import csv
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent
BIN = Path((ROOT / "results/BOOKSIM_BIN_PATH.txt").read_text().strip())

SOURCE = ROOT / "results/research_benchmark/configs"
OUT = ROOT / "results/saturation_sweep"

CFG = OUT / "configs"
LOG = OUT / "logs"

CFG.mkdir(parents=True, exist_ok=True)
LOG.mkdir(parents=True, exist_ok=True)

TOPOLOGIES = ["mesh4x4", "torus4x4", "flattened_bfly4"]
RATES = [0.11, 0.12, 0.13, 0.14]
SEEDS = range(101, 111)

def extract(pattern, log):
    values = re.findall(pattern, log)
    return values[-1] if values else ""

rows = []

for topology in TOPOLOGIES:

    base_cfg = SOURCE / f"{topology}_ir0.100.cfg"

    if not base_cfg.exists():
        raise FileNotFoundError(base_cfg)

    base_text = base_cfg.read_text()

    for rate in RATES:

        rate_text = f"{rate:.3f}"

        config = re.sub(
            r"(?m)^\s*injection_rate\s*=.*?;",
            f"injection_rate = {rate_text};",
            base_text
        )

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
        cfg_file.write_text(config)

        for seed in SEEDS:

            log_file = LOG / (
                f"{topology}_ir{rate_text}_seed{seed}.log"
            )

            print(
                f"\nRunning {topology}, "
                f"rate={rate_text}, seed={seed}",
                flush=True
            )

            cmd = [str(BIN), str(cfg_file), f"seed={seed}"]

            try:
                with log_file.open("w") as f:
                    result = subprocess.run(
                        cmd,
                        stdout=f,
                        stderr=subprocess.STDOUT,
                        text=True,
                        timeout=180
                    )
                exit_code = result.returncode
                timeout = False

            except subprocess.TimeoutExpired:
                exit_code = ""
                timeout = True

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
            has_metrics = bool(packet_latency and accepted_packet)

            if timeout:
                status = "TIMEOUT"
            elif parse_error or not has_metrics:
                status = "ERROR"
            elif unstable:
                status = "UNSTABLE"
            elif runtime:
                status = "COMPLETED"
            else:
                status = "INCOMPLETE"

            row = {
                "topology": topology,
                "injection_rate": rate,
                "seed": seed,
                "status": status,
                "exit_code": exit_code,
                "packet_latency": packet_latency,
                "network_latency": network_latency,
                "flit_latency": flit_latency,
                "accepted_packet_rate": accepted_packet,
                "accepted_flit_rate": accepted_flit,
                "in_flight_flits": inflight,
                "runtime_seconds": runtime,
                "log_file": str(log_file.relative_to(ROOT))
            }

            rows.append(row)

            print(
                f"  {status}: "
                f"latency={packet_latency or 'N/A'}, "
                f"accepted={accepted_packet or 'N/A'}",
                flush=True
            )

            # Save progress after every run.
            csv_file = OUT / "raw_results.csv"
            with csv_file.open("w", newline="") as f:
                writer = csv.DictWriter(
                    f, fieldnames=rows[0].keys()
                )
                writer.writeheader()
                writer.writerows(rows)

print("\nSweep finished.")
print("Results:", OUT / "raw_results.csv")
