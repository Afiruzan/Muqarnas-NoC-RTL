#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"
echo '[1/3] Build BookSim2 from its actual Makefile location'
bash scripts/build_booksim2.sh
echo '[2/3] Run BookSim2 standard topology baselines'
bash scripts/run_stage1_booksim.sh
echo '[3/3] Run BST generic smoke and record EVC status (not SMART/EVC performance claims)'
bash scripts/run_stage2_status.sh
echo "DONE. Outputs: $ROOT/results/"
