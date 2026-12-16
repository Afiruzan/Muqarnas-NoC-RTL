#!/usr/bin/env python3
"""Export exact STONNE per-layer JSON config/counters and energy-counter text.
Labels this run as STONNE MAERI-like, NOT original MAERI RTL.
"""
from __future__ import annotations
import hashlib
import json
import re
import subprocess
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent
RESULTS = ROOT / "results"
RUNS = {
    "conv3x3_16ch_8x8": {
        "layer_name": "muqarnas_conv3x3",
        "log": "stonne_maeri_like_conv3x3.log",
        "argv": ["./stonne", "-CONV", "-layer_name=muqarnas_conv3x3", "-R=3", "-S=3", "-C=16", "-G=1", "-K=16", "-N=1", "-X=8", "-Y=8", "-strides=1", "-generate_tile=performance", "-num_ms=16", "-dn_bw=4", "-rn_bw=4", "-rn_type=ASNETWORK", "-accumulation_buffer=1", "-print_stats=1"],
        "workload": {"R": 3, "S": 3, "C": 16, "G": 1, "K": 16, "N": 1, "X": 8, "Y": 8, "stride": 1, "output_X": 6, "output_Y": 6, "MACs": 82944},
    },
    "conv1x1_16ch_8x8": {
        "layer_name": "muqarnas_conv1x1",
        "log": "stonne_maeri_like_conv1x1.log",
        "argv": ["./stonne", "-CONV", "-layer_name=muqarnas_conv1x1", "-R=1", "-S=1", "-C=16", "-G=1", "-K=16", "-N=1", "-X=8", "-Y=8", "-strides=1", "-generate_tile=performance", "-num_ms=16", "-dn_bw=4", "-rn_bw=4", "-rn_type=ASNETWORK", "-accumulation_buffer=1", "-print_stats=1"],
        "workload": {"R": 1, "S": 1, "C": 16, "G": 1, "K": 16, "N": 1, "X": 8, "Y": 8, "stride": 1, "output_X": 8, "output_Y": 8, "MACs": 16384},
    },
}

def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()

def read_text(path: Path) -> str:
    return path.read_text(encoding="utf-8", errors="replace")

def main() -> int:
    if not RESULTS.is_dir():
        raise SystemExit(f"ERROR: results folder not found: {RESULTS}")
    try:
        commit = subprocess.check_output(
            ["git", "-C", str(ROOT / "external" / "stonne"), "rev-parse", "HEAD"],
            stderr=subprocess.DEVNULL, text=True, timeout=5
        ).strip()
    except Exception:
        commit = None

    output = {
        "record_schema": "muqarnas.stonne.exact_run.v1",
        "recorded_at_utc": datetime.now(timezone.utc).isoformat(),
        "architecture_label": "STONNE MAERI-like configurable fabric",
        "is_original_maeri_rtl_output": False,
        "simulator": "STONNE",
        "source_repository": "https://github.com/stonne-simulator/stonne",
        "source_commit": commit,
        "measurement_note": "Raw STONNE stats JSON and energy-counter text are preserved below. No cross-simulator normalization is applied.",
        "runs": {},
    }
    errors = []
    for workload_id, meta in RUNS.items():
        layer = meta["layer_name"]
        candidates = sorted(RESULTS.glob(f"output_stats_layer_{layer}_architecture_MSes_16_dnbw_4_rn_bw_4timestamp_*.txt"), key=lambda p: p.stat().st_mtime)
        if not candidates:
            errors.append(f"Missing STONNE JSON stats for {layer} under {RESULTS}")
            continue
        stats_path = candidates[-1]
        raw_stats = read_text(stats_path)
        try:
            stats_obj = json.loads(raw_stats)
        except json.JSONDecodeError as e:
            errors.append(f"Invalid JSON in {stats_path.name}: {e}")
            continue
        energy_path = stats_path.with_suffix(".counters")
        log_path = RESULTS / meta["log"]
        stdout_raw = read_text(log_path) if log_path.exists() else ""
        stdout_summary = [line.strip() for line in stdout_raw.splitlines() if re.search(r"Number of cycles running:|^Time (mem|lt|as|ms|ds):", line.strip())]
        run = {
            "workload_id": workload_id,
            "classification": "STonne MAERI-like fabric run; not original MAERI BSV/RTL",
            "cli_argv": meta["argv"],
            "cli_command": " ".join(meta["argv"]),
            "requested_workload": meta["workload"],
            "stats_json_file": stats_path.name,
            "stats_json_sha256": sha256(stats_path),
            "stats_json_raw_exact": raw_stats,
            "stats_json": stats_obj,
            "energy_counters_file": energy_path.name if energy_path.exists() else None,
            "energy_counters_sha256": sha256(energy_path) if energy_path.exists() else None,
            "energy_counters_raw_exact": read_text(energy_path) if energy_path.exists() else None,
            "stdout_log_file": log_path.name if log_path.exists() else None,
            "stdout_log_sha256": sha256(log_path) if log_path.exists() else None,
            "stdout_summary": stdout_summary,
        }
        output["runs"][workload_id] = run

    if errors:
        print("EXPORT INCOMPLETE; no fabricated counters were written:")
        for err in errors:
            print(" -", err)
        print("Stats files currently found:")
        for p in sorted(RESULTS.glob("output_stats_layer_*")):
            print(" -", p.name)
        return 2

    target = RESULTS / "stonne_exact_results.json"
    target.write_text(json.dumps(output, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"WROTE: {target}")
    print(f"RUNS: {len(output['runs'])}")
    print("LABEL: STONNE MAERI-like configurable fabric; NOT original MAERI RTL")
    for key, run in output["runs"].items():
        print(f"{key}: stats={run['stats_json_file']}; energy_counters={run['energy_counters_file'] or 'MISSING'}; stdout_cycles={run['stdout_summary']}")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
