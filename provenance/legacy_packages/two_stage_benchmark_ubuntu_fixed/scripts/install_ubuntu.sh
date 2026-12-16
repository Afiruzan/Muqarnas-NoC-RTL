#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
sudo apt-get update
sudo apt-get install -y git build-essential g++ make flex bison python3 python3-venv python3-pip iverilog verilator
if [[ ! -d external/booksim2/.git ]]; then
  mkdir -p external
  git clone --depth 1 https://github.com/booksim/booksim2.git external/booksim2
fi
make -C external/booksim2 -j1
if [[ ! -d external/bst/.git ]]; then
  git clone --depth 1 https://github.com/farabimahmud/booksim-bst-unican.git external/bst
fi
if [[ -f external/bst/booksim2/Makefile ]]; then
  make -C external/bst/booksim2 -j1 || echo 'BST build needs manual review; see README.'
fi
printf '\nInstall finished. BookSim: %s\n' "$ROOT/external/booksim2/booksim"
printf 'BST executable (if build succeeded): %s\n' "$ROOT/external/bst/booksim2/booksim"
