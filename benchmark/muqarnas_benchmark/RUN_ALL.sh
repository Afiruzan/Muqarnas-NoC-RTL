#!/usr/bin/env bash
# One-command launcher for the supplied Muqarnas NoC two-stage benchmark.
# Run from the extracted muqarnas_benchmark directory: bash RUN_ALL.sh
set -uo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"
mkdir -p results
LOG="$ROOT/results/RUN_ALL_$(date +%Y%m%d_%H%M%S).log"
exec > >(tee -a "$LOG") 2>&1

stage() {
  local title="$1"; shift
  echo
  echo "============================================================"
  echo "$title"
  echo "============================================================"
  "$@"
  local rc=$?
  echo "STAGE_EXIT_CODE=$rc"
  return 0
}

echo "Muqarnas NoC two-stage benchmark"
echo "Root: $ROOT"
echo "Host: $(uname -a)"
echo "Started: $(date -Is)"
echo "NOTE: This run keeps RTL and stock BookSim results separate; it does not claim a validated four-way matched comparison."

if ! command -v apt-get >/dev/null 2>&1; then
  echo "ERROR: Ubuntu/Debian apt-get is required."; exit 2
fi
if ! command -v sudo >/dev/null 2>&1; then
  echo "ERROR: sudo is required for package installation."; exit 2
fi
stage "1/4 - Install build and RTL tools" sudo apt-get update
stage "1b/4 - Install packages" sudo apt-get install -y git build-essential g++ make flex bison python3 python3-venv python3-pip iverilog verilator

mkdir -p external
if [[ ! -d external/booksim2/.git ]]; then
  stage "2/4 - Clone BookSim2" git clone --depth 1 https://github.com/booksim/booksim2.git external/booksim2
fi
if [[ -d external/booksim2 ]]; then
  stage "2b/4 - Build BookSim2 (single job; Makefile may be under src/)" bash scripts/build_booksim2.sh
fi
if [[ ! -d external/bst/.git ]]; then
  stage "2c/4 - Clone BST source" git clone --depth 1 https://github.com/farabimahmud/booksim-bst-unican.git external/bst
fi
if [[ -f external/bst/booksim2/Makefile ]]; then
  stage "2d/4 - Attempt BST build" make -C external/bst/booksim2 -j1
else
  echo "BST build layout differs from the expected path; see external/bst/README and package README."
fi

if command -v iverilog >/dev/null 2>&1 && command -v vvp >/dev/null 2>&1; then
  stage "3/4 - Run Muqarnas RTL quick regression" bash scripts/run_rtl_regression.sh
else
  echo "SKIP RTL: iverilog/vvp unavailable"
fi

if [[ -f results/BOOKSIM_BIN_PATH.txt ]] || find external/booksim2 -maxdepth 4 -type f -name booksim -perm -111 -print -quit | grep -q .; then
  stage "4/4 - Run stock BookSim topology baselines" bash scripts/run_stage1_booksim.sh
else
  echo "SKIP BookSim runs: executable not found; see build log"
fi
stage "Stage 2 status: SMART/BST and EVC" bash scripts/run_stage2_status.sh

echo
echo "==================== FINISHED ===================="
echo "Master log: $LOG"
echo "RTL logs: results/rtl/"
echo "BookSim logs: results/stage1_booksim/"
echo "SMART/EVC status: results/stage2/"
echo "Review all exit codes and logs. Stock BookSim baselines are not yet a fair matched comparison with Muqarnas RTL. EVC remains NOT IMPLEMENTED unless a faithful EVC model is added."
