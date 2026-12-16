#!/usr/bin/env bash
# Muqarnas-NoC RTL progress runner (Icarus Verilog)
# Put this file in the project root and run: bash run_progress.sh
set -uo pipefail

# Resolve project root whether this file is in the root or scripts/.
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "$HERE/tb/tb_muqarnas_noc16.sv" && -d "$HERE/rtl" ]]; then
  ROOT="$HERE"
elif [[ -f "$HERE/../tb/tb_muqarnas_noc16.sv" && -d "$HERE/../rtl" ]]; then
  ROOT="$(cd "$HERE/.." && pwd)"
else
  echo "ERROR: Could not find project files (expected tb/tb_muqarnas_noc16.sv and rtl/)."
  echo "Copy run_progress.sh into the Muqarnas-NoC-RTL-Final project root, then run it there."
  exit 2
fi
cd "$ROOT" || exit 2

# Default: quick mode, 180-second timeout. Override with SIM_TIMEOUT=300 bash run_progress.sh
SIM_TIMEOUT="${SIM_TIMEOUT:-180}"
if ! [[ "$SIM_TIMEOUT" =~ ^[1-9][0-9]*$ ]]; then
  echo "ERROR: SIM_TIMEOUT must be a positive number of seconds."
  exit 2
fi

mkdir -p build logs results/raw
COMPILE_LOG="logs/noc16_progress_compile.log"
SIM_LOG="logs/noc16_progress_sim.log"
TB_SOURCE="tb/tb_muqarnas_noc16.sv"
TB_PATCHED="build/tb_muqarnas_noc16_progress.sv"
OUT="build/noc16_progress.vvp"

bar() {
  local pct="$1" label="$2" width=30 filled i
  (( pct < 0 )) && pct=0
  (( pct > 100 )) && pct=100
  filled=$((pct * width / 100))
  printf '\n%-32s [' "$label"
  for ((i=0; i<width; i++)); do
    if (( i < filled )); then printf '#'; else printf '.'; fi
  done
  printf '] %3d%%\n' "$pct"
}

printf '\n============================================================\n'
printf ' Muqarnas-NoC RTL | Progress Runner\n'
printf ' Project: %s\n' "$ROOT"
printf ' Mode: QUICK | Simulation timeout: %ss\n' "$SIM_TIMEOUT"
printf '============================================================\n'

bar 5 "1/5 - Checking tools and source files"
for tool in iverilog vvp python3 timeout awk tee; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "ERROR: Required tool not found: $tool"
    echo "Install the missing tool and try again. On Ubuntu: sudo apt install iverilog python3 coreutils gawk"
    exit 2
  fi
done
if [[ ! -f "$TB_SOURCE" ]]; then
  echo "ERROR: Missing testbench: $TB_SOURCE"
  exit 2
fi
RTL_FILES=(
  rtl/common/mq_fifo.sv
  rtl/common/mq_rr_arb.sv
  rtl/router/mq_switch.sv
  rtl/router/mq_tile.sv
  rtl/endpoint/mq_pe_endpoint.sv
  rtl/top/muqarnas_noc16.sv
)
for f in "${RTL_FILES[@]}"; do
  if [[ ! -f "$f" ]]; then
    echo "ERROR: Missing RTL source: $f"
    echo "This script expects the updated 16-PE source layout used by the recent compile command."
    exit 2
  fi
done

bar 10 "2/5 - Preparing accurate sweep markers"
# Patch only a temporary copy of the testbench. The original file is never changed.
if ! python3 - "$TB_SOURCE" "$TB_PATCHED" <<'PY'
import pathlib, re, sys
src = pathlib.Path(sys.argv[1]).read_text()
old_decl = "integer seeds_n, rates_n;"
if old_decl not in src:
    print("ERROR: Could not locate sweep variable declaration in testbench.", file=sys.stderr)
    sys.exit(3)
src = src.replace(old_decl, "integer seeds_n, rates_n, sweep_step, sweep_total;", 1)
pattern = re.compile(
    r'(?m)^(\s*)start_test\(17,\s*"pattern_sweep"\);\s*\n'
    r'.*?^\s*end_test;',
    re.S,
)
replacement = r'''        start_test(17, "pattern_sweep");
        sweep_step = 0;
        sweep_total = quick ? 10 : 52;
        $display("SWEEP_PROGRESS: 0/%0d", sweep_total);
        for (pat_i = 0; pat_i < 5; pat_i = pat_i + 1) begin
            for (rate_i = 0; rate_i < ((pat_i == 4) ? 1 : rates_n); rate_i = rate_i + 1) begin
                for (cm_i = 0; cm_i < 2; cm_i = cm_i + 1) begin
                    for (seed_i = 1; seed_i <= seeds_n; seed_i = seed_i + 1) begin
                        run_traffic(pat_i, (pat_i == 4) ? 0 : rate_tab[rate_i], cm_i, seed_i, 200, quick ? 500 : 1000);
                        sweep_step = sweep_step + 1;
                        $display("SWEEP_PROGRESS: %0d/%0d pat=%0d rate=%0d cfg=%0d seed=%0d", sweep_step, sweep_total, pat_i, rate_i, cm_i, seed_i);
                    end
                end
            end
        end
        end_test;'''
patched, n = pattern.subn(replacement, src, count=1)
if n != 1:
    print("ERROR: Could not locate test 17 pattern_sweep loop; no simulation started.", file=sys.stderr)
    sys.exit(4)
pathlib.Path(sys.argv[2]).write_text(patched)
PY
then
  exit 2
fi

bar 20 "3/5 - Compiling RTL + progress-enabled testbench"
printf 'Compile log: %s\n' "$COMPILE_LOG"
if ! iverilog -g2012 -Wall -I rtl/common -s tb_muqarnas_noc16 -o "$OUT" \
    "${RTL_FILES[@]}" tb/mq_hs_checker.sv "$TB_PATCHED" >"$COMPILE_LOG" 2>&1; then
  echo "ERROR: Icarus Verilog compile failed. Relevant output:"
  tail -80 "$COMPILE_LOG"
  echo "Full compile log: $COMPILE_LOG"
  exit 1
fi
if grep -Eiq 'warning:|error:' "$COMPILE_LOG"; then
  echo "Compiler notes (full output is in $COMPILE_LOG):"
  grep -Ei 'warning:|error:' "$COMPILE_LOG" | head -20 || true
fi
bar 35 "Compile complete"
printf 'Simulation starts now. Progress is based on completed testbench markers.\n'
printf 'Simulation log: %s\n\n' "$SIM_LOG"

# Output only useful live status lines while tee preserves the complete simulator log.
# -n keeps VVP non-interactive if an HDL $stop is encountered.
set +e
timeout -k 5s "${SIM_TIMEOUT}s" vvp -n "$OUT" +quick 2>&1 \
  | tee "$SIM_LOG" \
  | awk '
    function draw(done,total,label, pct, width, filled, i) {
      if (total < 1) total = 1;
      pct = int(done * 100 / total);
      if (pct > 100) pct = 100;
      width = 24; filled = int(pct * width / 100);
      printf "\r%-20s [", label;
      for (i=0; i<width; i++) printf (i < filled ? "#" : ".");
      printf "] %3d%% (%d/%d)", pct, done, total;
      fflush();
    }
    /---- TEST [0-9]+:/ {
      printf "\n%s\n", $0; fflush(); next;
    }
    /^TEST [0-9]+ .*: (PASS|FAIL)$/ {
      printf "\n%s\n", $0;
      if ($0 ~ /: PASS$/) passed++;
      if ($0 ~ /: FAIL$/) failed++;
      draw(passed + failed, 17, "Completed tests");
      printf "\n"; fflush(); next;
    }
    /SWEEP_PROGRESS:/ {
      s = $0; sub(/^.*SWEEP_PROGRESS: /, "", s);
      split(s, a, "/"); done = a[1]; split(a[2], b, /[[:space:]]/); total = b[1];
      draw(done, total, "pattern_sweep");
      if (done == total) printf "\n";
      fflush(); next;
    }
    /TB_SUMMARY|TB_RESULT:|global watchdog expired|FAIL:|ERROR:|VVP Stop|Continue/ {
      printf "\n%s\n", $0; fflush(); next;
    }
  '
PIPE_STATUS=("${PIPESTATUS[@]}")
SIM_STATUS="${PIPE_STATUS[0]:-1}"
set -e

if grep -q '^TB_RESULT: PASS' "$SIM_LOG"; then
  bar 100 "5/5 - RTL testbench PASS"
  echo "FINAL STATUS: PASS"
  grep -E '^TB_SUMMARY|^TB_RESULT:' "$SIM_LOG" | tail -5
  echo "Logs: $COMPILE_LOG ; $SIM_LOG"
  exit 0
fi

if grep -q '^TB_RESULT: FAIL' "$SIM_LOG"; then
  bar 100 "5/5 - RTL testbench FAIL"
  echo "FINAL STATUS: FAIL (testbench reported failure)"
  grep -E '^TB_SUMMARY|^TB_RESULT:|^FAIL:' "$SIM_LOG" | tail -30
  echo "Full simulation log: $SIM_LOG"
  exit 1
fi

bar 90 "5/5 - Simulation did not report final result"
if [[ "$SIM_STATUS" -eq 124 || "$SIM_STATUS" -eq 137 ]]; then
  echo "FINAL STATUS: TIMEOUT after ${SIM_TIMEOUT}s; no PASS claim was made."
elif [[ "$SIM_STATUS" -ne 0 ]]; then
  echo "FINAL STATUS: INCOMPLETE (VVP exit code $SIM_STATUS; no TB_RESULT marker)."
else
  echo "FINAL STATUS: INCOMPLETE (simulator exited without TB_RESULT marker)."
fi
echo "Last simulator output:"
tail -35 "$SIM_LOG"
echo "Full simulation log: $SIM_LOG"
exit 1
