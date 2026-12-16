#!/usr/bin/env python3
"""Build and run the isolated Muqarnas-NoC open-loop testbench."""

import argparse
import datetime
import json
import shutil
import subprocess
import sys
import uuid
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
CONFIG_PATH = ROOT / "config" / "openloop_v2.json"
RTL_FILES = [
    "rtl/common/mq_fifo.sv",
    "rtl/common/mq_rr_arb.sv",
    "rtl/router/mq_switch.sv",
    "rtl/router/mq_tile.sv",
    "rtl/endpoint/mq_pe_endpoint.sv",
    "rtl/top/muqarnas_noc16.sv",
    "tb/mq_hs_checker.sv",
    "tb/tb_openloop_muqarnas_noc16.sv",
]
PATTERN_IDS = {"uniform": 0, "transpose": 1, "hotspot": 2}

ACTIVE_RUN_DIR = None  # Set after a run directory has been allocated.


def fail(message):
    raise RuntimeError(message)


def load_config(path):
    try:
        config = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        fail(f"Cannot read config {path}: {exc}")

    required = {
        "source_queue_depth",
        "overflow_policy",
        "drain_limit_cycles",
        "warmup_cycles",
        "measurement_cycles",
        "rate_per_1000",
        "seeds",
        "patterns",
        "configurations",
        "smoke",
    }
    missing = required - set(config)
    if missing:
        fail(f"Missing config keys: {', '.join(sorted(missing))}")
    if config["overflow_policy"] not in {"fail", "drop_newest"}:
        fail("overflow_policy must be 'fail' or 'drop_newest'")
    if not 1 <= int(config["source_queue_depth"]) <= 4096:
        fail("source_queue_depth must be in [1,4096]")
    if not 0 <= int(config["rate_per_1000"]) <= 1000:
        fail("rate_per_1000 must be in [0,1000]")
    if set(config["patterns"]) - set(PATTERN_IDS):
        fail("patterns may contain only uniform, transpose, and hotspot")
    if set(config["configurations"].values()) - {0, 1}:
        fail("configuration values must be 0 (tree-only) or 1 (express)")
    return config


def make_run_directory():
    root = ROOT / "results" / "v2"
    root.mkdir(parents=True, exist_ok=True)
    for _ in range(20):
        stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%SZ")
        run_dir = root / f"{stamp}-{uuid.uuid4().hex[:8]}"
        try:
            run_dir.mkdir(exist_ok=False)
            (run_dir / "build").mkdir()
            (run_dir / "logs").mkdir()
            return run_dir
        except FileExistsError:
            continue
    fail("Could not allocate a unique results/v2 run directory")


def write_new(path, text):
    with path.open("x", encoding="utf-8") as handle:
        handle.write(text)


def save_manifest(run_dir, manifest):
    """Atomically replace manifest.json to avoid partial JSON writes."""
    manifest_path = run_dir / "manifest.json"
    temp_path = run_dir / "manifest.json.tmp"
    temp_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    temp_path.replace(manifest_path)


def update_manifest(run_dir, **fields):
    manifest_path = run_dir / "manifest.json"
    if not manifest_path.is_file():
        return
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    manifest.update(fields)
    save_manifest(run_dir, manifest)


def append_case_record(run_dir, record):
    manifest_path = run_dir / "manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    manifest.setdefault("cases", []).append(record)
    save_manifest(run_dir, manifest)


def finish_run(run_dir, status, error=None):
    fields = {
        "status": status,
        "finished_at_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    }
    if error is not None:
        fields["failure"] = str(error)
    update_manifest(run_dir, **fields)


def run_logged(command, cwd, log_path):
    result = subprocess.run(
        command, cwd=cwd, text=True, stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT, check=False
    )
    write_new(log_path, result.stdout)
    if result.returncode != 0:
        raise RuntimeError(
            f"Command failed ({result.returncode}); see {log_path}; "
            f"exit_code={result.returncode}"
        )
    return result.stdout


def compile_testbench(config, run_dir, source_queue_depth):
    iverilog = shutil.which("iverilog")
    if not iverilog:
        fail("Required simulator compiler 'iverilog' is unavailable")
    binary = run_dir / "build" / "tb_openloop_muqarnas_noc16.vvp"
    command = [
        iverilog,
        "-g2012",
        "-Wall",
        "-I",
        str(ROOT / "rtl" / "common"),
        "-s",
        "tb_openloop_muqarnas_noc16",
        f"-Ptb_openloop_muqarnas_noc16.SRC_Q_DEPTH={int(source_queue_depth)}",
        "-o",
        str(binary),
    ] + [str(ROOT / item) for item in RTL_FILES]
    update_manifest(run_dir, compile_command=command, compile_status="RUNNING")
    try:
        run_logged(command, ROOT, run_dir / "logs" / "compile.log")
    except RuntimeError as exc:
        update_manifest(run_dir, compile_status="FAIL", compile_error=str(exc))
        raise
    update_manifest(run_dir, compile_status="PASS")
    return binary, command


def create_case_directory(run_dir, name):
    path = run_dir / name
    path.mkdir(parents=False, exist_ok=False)
    return path


def invoke_case(binary, run_dir, name, parameters, trace_in=None):
    case_dir = create_case_directory(run_dir, name)
    command = [
        shutil.which("vvp"),
        str(binary),
        f"+outdir={case_dir}",
        f"+mode={parameters['mode']}",
        f"+pattern={parameters['pattern']}",
        f"+seed={int(parameters['seed'])}",
        f"+rate_per_1000={int(parameters['rate_per_1000'])}",
        f"+warmup={int(parameters['warmup_cycles'])}",
        f"+measurement={int(parameters['measurement_cycles'])}",
        f"+drain_limit={int(parameters['drain_limit_cycles'])}",
        f"+cfg={int(parameters['cfg_mode'])}",
        f"+overflow={parameters['overflow_policy']}",
        f"+rx_stall_cycles={int(parameters.get('rx_stall_cycles', 0))}",
    ]
    if trace_in is not None:
        command.append(f"+trace_in={trace_in}")

    started = datetime.datetime.now(datetime.timezone.utc)
    record = {
        "name": name,
        "parameters": parameters,
        "trace_in": str(trace_in) if trace_in else None,
        "command": command,
        "log": str(case_dir / "simulator.log"),
        "started_at_utc": started.isoformat(),
    }
    try:
        output = run_logged(command, ROOT, case_dir / "simulator.log")
        exit_code = 0
        result = "PASS" if "OPENLOOP_RESULT: PASS" in output else "MISSING_PASS_MARKER"
        error = None
    except KeyboardInterrupt:
        finished = datetime.datetime.now(datetime.timezone.utc)
        record.update({
            "result": "INTERRUPTED",
            "exit_code": 130,
            "finished_at_utc": finished.isoformat(),
            "duration_seconds": round((finished - started).total_seconds(), 6),
            "error": "KeyboardInterrupt",
        })
        append_case_record(run_dir, record)
        raise
    except RuntimeError as exc:
        output = ""
        exit_code = None
        marker = "exit_code="
        if marker in str(exc):
            try:
                exit_code = int(str(exc).rsplit(marker, 1)[1].split()[0])
            except (ValueError, IndexError):
                exit_code = None
        result = "COMMAND_FAILED"
        error = str(exc)

    finished = datetime.datetime.now(datetime.timezone.utc)
    record.update({
        "result": result,
        "exit_code": exit_code,
        "finished_at_utc": finished.isoformat(),
        "duration_seconds": round((finished - started).total_seconds(), 6),
    })
    if error is not None:
        record["error"] = error
    append_case_record(run_dir, record)

    if error is not None:
        fail(f"Case {name} failed: {error}")
    if result != "PASS":
        fail(f"Missing PASS marker in {case_dir / 'simulator.log'}")
    return case_dir


def case_parameters(config, mode, pattern, seed, cfg_mode, smoke=False):
    section = config["smoke"] if smoke else config
    return {
        "mode": mode,
        "pattern": pattern,
        "seed": seed,
        "rate_per_1000": int(section["rate_per_1000"]),
        "warmup_cycles": int(section["warmup_cycles"]),
        "measurement_cycles": int(section["measurement_cycles"]),
        "drain_limit_cycles": int(section["drain_limit_cycles"]),
        "cfg_mode": cfg_mode,
        "overflow_policy": section["overflow_policy"],
        "rx_stall_cycles": int(section.get("rx_stall_cycles", 0)),
    }


def execute(args):
    config = load_config(Path(args.config).resolve())
    if not shutil.which("iverilog"):
        fail("Required simulator compiler 'iverilog' is unavailable")
    if args.mode != "compile-only" and not shutil.which("vvp"):
        fail("Required simulator runtime 'vvp' is unavailable")

    global ACTIVE_RUN_DIR
    run_dir = make_run_directory()
    ACTIVE_RUN_DIR = run_dir
    (run_dir / "manifest.json").write_text(
        json.dumps({
            "run_id": run_dir.name,
            "mode": args.mode,
            "status": "RUNNING",
            "started_at_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
            "config": config,
            "cases": [],
        }, indent=2) + "\n",
        encoding="utf-8",
    )
    source_queue_depth = (
        config["smoke"]["source_queue_depth"]
        if args.mode == "smoke"
        else config["source_queue_depth"]
    )
    binary, compile_command = compile_testbench(
        config, run_dir, source_queue_depth
    )
    manifest_path = run_dir / "manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    manifest["compile_command"] = compile_command
    save_manifest(run_dir, manifest)

    if args.mode == "compile-only":
        finish_run(run_dir, "COMPLETED")
        print(f"Compile succeeded; isolated run directory: {run_dir}")
        return

    if args.mode == "smoke":
        smoke = config["smoke"]
        params = case_parameters(
            config, "stochastic", smoke["pattern"], smoke["seed"],
            smoke["cfg_mode"], smoke=True
        )
        invoke_case(binary, run_dir, "smoke", params)
        finish_run(run_dir, "COMPLETED")
        print(f"Smoke run completed; results: {run_dir}")
        return

    case_index = 0
    for pattern in config["patterns"]:
        for seed in config["seeds"]:
            cfg_items = list(config["configurations"].items())
            if not cfg_items:
                fail("No configurations specified")
            first_name, first_cfg = cfg_items[0]
            first_params = case_parameters(
                config, "stochastic", pattern, seed, first_cfg
            )
            first_dir = invoke_case(
                binary, run_dir, f"{case_index:02d}-{pattern}-s{seed}-{first_name}",
                first_params
            )
            generated_trace = first_dir / "traffic_trace.csv"
            for cfg_name, cfg_value in cfg_items[1:]:
                replay_params = case_parameters(
                    config, "trace", pattern, seed, cfg_value
                )
                replay_dir = invoke_case(
                    binary, run_dir,
                    f"{case_index + 1:02d}-{pattern}-s{seed}-{cfg_name}",
                    replay_params,
                    trace_in=generated_trace,
                )
                replay_trace = replay_dir / "traffic_trace.csv"
                if generated_trace.read_bytes() != replay_trace.read_bytes():
                    fail(f"Replay trace mismatch: {generated_trace} vs {replay_trace}")
            case_index += len(cfg_items)
    finish_run(run_dir, "COMPLETED")
    print(f"Benchmark completed; results: {run_dir}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--mode",
        choices=("compile-only", "smoke", "benchmark"),
        default="compile-only",
    )
    parser.add_argument("--config", default=str(CONFIG_PATH))
    args = parser.parse_args()
    try:
        execute(args)
    except KeyboardInterrupt:
        if ACTIVE_RUN_DIR is not None:
            finish_run(ACTIVE_RUN_DIR, "INTERRUPTED", "KeyboardInterrupt")
        print("openloop runner: interrupted by user", file=sys.stderr)
        return 130
    except (RuntimeError, OSError, ValueError) as exc:
        if ACTIVE_RUN_DIR is not None:
            try:
                finish_run(ACTIVE_RUN_DIR, "FAILED", str(exc))
            except (OSError, ValueError, json.JSONDecodeError) as manifest_exc:
                print(f"openloop runner: could not finalize manifest: {manifest_exc}", file=sys.stderr)
        print(f"openloop runner: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
