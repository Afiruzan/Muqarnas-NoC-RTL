#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${WORK:-$ROOT/external}"
mkdir -p "$WORK" "$ROOT/results"
if ! command -v git >/dev/null 2>&1; then echo 'ERROR: git required'; exit 2; fi
if ! command -v bsc >/dev/null 2>&1; then
  echo 'BLOCKED: open-source Bluespec compiler (bsc) is missing.'
  echo 'Official MAERI BSV flow needs BSC plus compatible configuration files; see https://github.com/maeri-project/MAERI_bsv.'
  exit 2
fi
if [ ! -d "$WORK/MAERI_bsv/.git" ]; then git clone --depth 1 https://github.com/maeri-project/MAERI_bsv.git "$WORK/MAERI_bsv"; fi
cd "$WORK/MAERI_bsv"
./MAERI -c all 2>&1 | tee "$ROOT/results/maeri_bsv_build.log"
./MAERI -r 2>&1 | tee "$ROOT/results/maeri_bsv_run.log"
echo 'Official MAERI BSV simulation ran; check that the chosen config matches common_workloads.csv before using its cycles in a fair comparison.'
