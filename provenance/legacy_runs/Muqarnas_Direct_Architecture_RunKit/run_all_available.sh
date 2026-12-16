#!/usr/bin/env bash
# One-command entry point. Runs only models whose dependencies are available.
set -u
ROOT="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$ROOT/results"
STATUS="$ROOT/results/run_status.csv"
printf 'component,status,detail\n' > "$STATUS"
record(){ printf '"%s","%s","%s"\n' "$1" "$2" "$3" >> "$STATUS"; }

if ! command -v git >/dev/null 2>&1; then
  record 'all' 'NOT_RUN' 'git missing'
  echo 'STOP: git missing; install git then rerun.'
  exit 2
fi
if ! git ls-remote https://github.com/maeri-project/FEATHER.git HEAD >/dev/null 2>&1; then
  record 'source_download' 'BLOCKED' 'GitHub unreachable from this machine'
  echo 'STOP: cannot reach GitHub. No external architecture simulations were run.'
  echo "Status: $STATUS"
  exit 3
fi
record 'source_download' 'PASS' 'GitHub reachable'

if command -v python3.13 >/dev/null 2>&1; then
  echo '=== FEATHER/MINISA ==='
  if bash "$ROOT/scripts/run_feather_smoke.sh"; then record 'FEATHER' 'PASS' 'Two shared GEMM-equivalent workloads verified'; else record 'FEATHER' 'FAIL' 'See FEATHER logs'; fi
else
  record 'FEATHER' 'NOT_RUN' 'Python 3.13 required by current MINISA quick-start; install compatible environment'
fi

if command -v g++ >/dev/null 2>&1 && command -v make >/dev/null 2>&1; then
  echo '=== STONNE with MAERI-like flexible fabric ==='
  if bash "$ROOT/scripts/run_stonne_maeri_smoke.sh"; then record 'STONNE_MAERI_like' 'PASS' 'Two conv workloads simulated'; else record 'STONNE_MAERI_like' 'FAIL' 'See STONNE logs'; fi
else
  record 'STONNE_MAERI_like' 'NOT_RUN' 'g++ or make missing'
fi

if command -v bsc >/dev/null 2>&1; then
  echo '=== Official MAERI BSV ==='
  if bash "$ROOT/scripts/run_maeri_bsv_check.sh"; then record 'MAERI_BSV' 'PASS' 'Official BSV flow ran; check config/workload before inclusion'; else record 'MAERI_BSV' 'FAIL' 'See MAERI logs'; fi
else
  record 'MAERI_BSV' 'NOT_RUN' 'bsc (Bluespec compiler) missing; install it before the official RTL simulation'
fi

record 'ReNoC' 'NOT_RUN' 'No faithful reference implementation configured'
record 'ROZK' 'NOT_RUN' 'No executable reference model installed'
record 'PAC-NoC' 'NOT_RUN' 'No executable reference model installed'
record 'SMART_OpenSMART' 'NOT_RUN' 'OpenSMART model/RTL not present or access unavailable'
record 'GARNET' 'NOT_RUN' 'gem5/Garnet not installed; use a dedicated NoC run'

echo
cat "$STATUS"
echo
printf 'Logs and statistics: %s/results\n' "$ROOT"
echo 'Important: simulator cycles are not directly comparable until precision, buffers, bandwidths and mapping are aligned; BookSim2 packet latency is a separate metric.'
