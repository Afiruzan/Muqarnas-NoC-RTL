#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BOOKSIM_DIR="$ROOT/external/booksim2"
RESULTS="$ROOT/results"

mkdir -p "$RESULTS"

if [[ -f "$BOOKSIM_DIR/src/Makefile" ]]; then
    BUILDDIR="$BOOKSIM_DIR/src"
else
    BUILDDIR="$(find "$BOOKSIM_DIR" -mindepth 2 -maxdepth 4 \
        -type f -name Makefile ! -path '*/doc/*' \
        -printf '%h\n' | head -n 1)"
fi

if [[ -z "${BUILDDIR:-}" || ! -f "$BUILDDIR/Makefile" ]]; then
    echo "ERROR: BookSim2 source Makefile not found."
    find "$BOOKSIM_DIR" -maxdepth 4 -name Makefile -print
    exit 1
fi

echo "Building BookSim2 in: $BUILDDIR"
make -C "$BUILDDIR" -j1

BIN="$(find "$BOOKSIM_DIR" -type f -name booksim -executable | head -n 1)"

if [[ -z "$BIN" ]]; then
    echo "ERROR: BookSim2 executable was not generated."
    exit 1
fi

echo "$BIN" > "$RESULTS/BOOKSIM_BIN_PATH.txt"
echo "BOOKSIM_BUILD_OK: $BIN"
