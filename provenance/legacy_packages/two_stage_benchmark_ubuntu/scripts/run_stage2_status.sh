#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/results/stage2"; mkdir -p "$OUT"
BST="$ROOT/external/bst/booksim2/booksim"
if [[ -x "$BST" ]]; then
  "$BST" "$ROOT/configs/stage2/bst_smart_smoke.cfg" 2>&1 | tee "$OUT/bst_smoke.log" || true
  echo 'BST executable ran; inspect log and verify SMART-specific configuration/metrics.' > "$OUT/BST_STATUS.txt"
else
  echo 'BST executable not found or not built. Build and inspect upstream BST instructions.' | tee "$OUT/BST_STATUS.txt"
fi
cat > "$OUT/EVC_STATUS.txt" <<'STATUS'
EVC is deliberately NOT reported as simulated. The supplied source package contains no EVC implementation or validated simulator configuration. A faithful EVC model and its router/buffer/VC resource accounting must be added before publishing any EVC result.
STATUS
