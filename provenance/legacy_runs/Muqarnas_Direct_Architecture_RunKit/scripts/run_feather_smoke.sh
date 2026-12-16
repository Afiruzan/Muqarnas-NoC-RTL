#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${WORK:-$ROOT/external}"
RESULTS="$ROOT/results"
mkdir -p "$WORK" "$RESULTS"
if ! command -v git >/dev/null 2>&1; then echo 'ERROR: install git first.' >&2; exit 2; fi
if ! command -v python3.13 >/dev/null 2>&1; then echo 'ERROR: FEATHER MINISA README currently specifies Python 3.13. Install it or use its documented environment before running.' >&2; exit 2; fi
if [ ! -d "$WORK/FEATHER/.git" ]; then git clone --depth 1 https://github.com/maeri-project/FEATHER.git "$WORK/FEATHER"; fi
if [ ! -x "$WORK/feather-venv/bin/python" ]; then python3.13 -m venv "$WORK/feather-venv"; fi
"$WORK/feather-venv/bin/python" -m pip install --upgrade pip
"$WORK/feather-venv/bin/python" -m pip install numpy pandas pyyaml matplotlib
(
 cd "$WORK/FEATHER"
 "$WORK/feather-venv/bin/python" -m minisa search -M 36 -K 144 -N 16 --ah 4 --aw 4 --verify
) 2>&1 | tee "$RESULTS/feather_conv3x3.log"
(
 cd "$WORK/FEATHER"
 "$WORK/feather-venv/bin/python" -m minisa search -M 64 -K 16 -N 16 --ah 4 --aw 4 --verify
) 2>&1 | tee "$RESULTS/feather_conv1x1.log"
printf '\nFEATHER smoke tests completed. Do not combine these cycles with BookSim2 packet latency; use common workload/config metadata when creating the layer-level comparison.\n'
