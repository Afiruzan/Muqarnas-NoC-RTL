#!/usr/bin/env bash
set +e
mkdir -p logs reports build results/raw results/csv waveforms synthesis
OUT=logs/environment.txt
{
 echo '=== timestamp ==='; date -Is
 echo '=== uname ==='; uname -a
 echo '=== os-release ==='; cat /etc/os-release 2>&1
 echo '=== architecture ==='; dpkg --print-architecture 2>&1; dpkg --print-foreign-architectures 2>&1
 for t in iverilog vvp verilator gtkwave yosys make python3 git; do
   echo "=== $t ==="
   if command -v "$t" >/dev/null 2>&1; then command -v "$t"; "$t" --version 2>&1 | head -n 8
   else echo NOT_INSTALLED; fi
 done
 echo '=== project files ==='
 find . -maxdepth 4 -type f ! -path './.git/*' ! -path './build/*' | sort | head -n 500
} > "$OUT" 2>&1
cat "$OUT"
