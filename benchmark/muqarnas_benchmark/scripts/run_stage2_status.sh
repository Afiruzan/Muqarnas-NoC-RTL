#!/usr/bin/env bash
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
OUT="$ROOT/results/stage2"; mkdir -p "$OUT"
BST="$ROOT/external/bst/booksim2/booksim"
if [[ -x "$BST" ]]; then
  echo "BST executable: $BST"
  if "$BST" "$ROOT/configs/stage2/bst_generic_smoke.cfg" > "$OUT/bst_smoke.log" 2>&1; then
    echo 'BST generic smoke configuration completed. This does NOT prove SMART was enabled.' | tee "$OUT/BST_STATUS.txt"
  else
    rc=$?
    echo "BST smoke failed (exit=$rc). Inspect bst_smoke.log. SMART is NOT claimed as run." | tee "$OUT/BST_STATUS.txt"
    tail -40 "$OUT/bst_smoke.log" || true
  fi
else
  echo 'BST executable not found or not built. SMART not run.' | tee "$OUT/BST_STATUS.txt"
fi
cat > "$OUT/EVC_STATUS.txt" <<'STATUS'
EVC is NOT IMPLEMENTED in the supplied sources. No EVC simulation result is produced.
STATUS
