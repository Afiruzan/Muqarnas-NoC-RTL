#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
REPO="$ROOT/external/booksim2"
[[ -d "$REPO/.git" ]] || { echo "ERROR: BookSim2 source missing at $REPO"; exit 2; }
# Upstream BookSim2 keeps its Makefile under src/, not at repository root.
MAKEFILE="$(find "$REPO" -maxdepth 3 -name Makefile -type f | head -n1)"
[[ -n "$MAKEFILE" ]] || { echo "ERROR: no Makefile found in $REPO"; find "$REPO" -maxdepth 3 -type f | head -40; exit 2; }
BUILDDIR="$(dirname "$MAKEFILE")"
echo "Building BookSim2 in: $BUILDDIR"
make -C "$BUILDDIR" -j1
BIN="$(find "$BUILDDIR" "$REPO" -maxdepth 3 -type f -name booksim -perm -111 | head -n1)"
[[ -n "$BIN" ]] || { echo "ERROR: build finished but executable 'booksim' not found"; exit 3; }
printf '%s\n' "$BIN" > "$ROOT/results/BOOKSIM_BIN_PATH.txt"
echo "BOOKSIM_BIN=$BIN"
