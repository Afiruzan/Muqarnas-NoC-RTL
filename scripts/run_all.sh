#!/usr/bin/env bash
# Runs every verification stage from the project root, saving logs and exit codes.
# Usage: bash scripts/run_all.sh [quick]      (quick = shorter sweep)
# Exit code: 0 only if every executed stage PASSED; 127 if no simulator is available.
set -u
cd "$(dirname "$0")/.."
mkdir -p build logs waveforms results/raw results/csv results/figures synthesis reports
QUICK=""; [[ "${1:-}" == "quick" ]] && QUICK="+quick"
STATUS=logs/stage_status.csv
echo "stage,status,exit_code,log" > "$STATUS"

RTL_COMMON="rtl/common/mq_fifo.sv rtl/common/mq_rr_arb.sv"
RTL_NOC="$RTL_COMMON rtl/router/mq_switch.sv rtl/router/mq_tile.sv rtl/endpoint/mq_pe_endpoint.sv rtl/top/muqarnas_noc16.sv"
INC="-I rtl/common"

bash scripts/inspect_environment.sh > /dev/null 2>&1 || true

if ! command -v iverilog >/dev/null 2>&1 || ! command -v vvp >/dev/null 2>&1; then
  echo "BLOCKED: iverilog/vvp not installed (see logs/environment.txt)" | tee logs/BLOCKED.txt
  echo "environment,BLOCKED,127,logs/environment.txt" >> "$STATUS"
  exit 127
fi
echo "iverilog: $(iverilog -V 2>&1 | head -1)" | tee logs/tool_versions.txt

overall=0
# stage NAME TOP "FILES" [vvp plusargs...]  -> PASS decided by exit codes AND the PASS marker in the log
stage() {
  local name="$1" top="$2" files="$3" marker="$4"; shift 4
  iverilog -g2012 -Wall $INC -s "$top" -o "build/$name.vvp" $files > "logs/${name}_compile.log" 2>&1
  local crc=$?; echo "$crc" > "logs/${name}_compile_exit_code.txt"
  if [[ $crc -ne 0 ]]; then echo "$name,COMPILE_FAIL,$crc,logs/${name}_compile.log" >> "$STATUS"; overall=1; return; fi
  local t0=$(date +%s)
  vvp "build/$name.vvp" "$@" > "logs/${name}_sim.log" 2>&1
  local src=$?; echo "$src" > "logs/${name}_sim_exit_code.txt"
  local t1=$(date +%s); echo "wall_seconds=$((t1-t0))" >> "logs/${name}_sim.log"
  if [[ $src -eq 0 ]] && grep -q "$marker" "logs/${name}_sim.log" && ! grep -q "^FAIL" "logs/${name}_sim.log"; then
       echo "$name,PASS,$src,logs/${name}_sim.log" >> "$STATUS"
  else echo "$name,FAIL,$src,logs/${name}_sim.log" >> "$STATUS"; overall=1; fi
}

# 1) ORIGINAL unit + original testbench (unchanged sources)
stage original_route_tb tb_muqarnas_route_unit "rtl/original/muqarnas_route_unit.sv rtl/original/tb_muqarnas_route_unit.sv" "PASS: route-unit"
# 2) exhaustive walk: working copy (must PASS) and original (documents FIX-1; FAIL expected on 256-PE)
stage route_exh_fixed tb_route_exhaustive "rtl/routing/muqarnas_route_unit.sv tb/tb_route_exhaustive.sv" "ROUTE_EXH: PASS"
stage route_exh_original tb_route_exhaustive "rtl/original/muqarnas_route_unit.sv tb/tb_route_exhaustive.sv" "ROUTE_EXH: PASS"
#    (original is EXPECTED to fail; record as EXPECTED_FAIL instead of polluting the overall result)
if grep -q "^route_exh_original,FAIL" "$STATUS"; then
  sed -i 's/^route_exh_original,FAIL/route_exh_original,EXPECTED_FAIL(bug FIX-1)/' "$STATUS"; overall=$(( $(grep -c ',FAIL\|COMPILE_FAIL' "$STATUS") > 0 ))
fi
# 3) unit tests
stage unit_fifo tb_unit_fifo "$RTL_COMMON tb/tb_unit_fifo.sv" "UNIT_FIFO: PASS"
stage unit_arb  tb_unit_arb  "$RTL_COMMON tb/tb_unit_arb.sv"  "UNIT_ARB: PASS"
# 4) full NoC
stage noc16 tb_muqarnas_noc16 "$RTL_NOC tb/mq_hs_checker.sv tb/tb_muqarnas_noc16.sv" "TB_RESULT: PASS" +vcd $QUICK
[[ -f results/raw/metrics_sweep.csv ]] && cp results/raw/metrics_sweep.csv results/csv/metrics_sweep_raw_copy.csv
python3 scripts/summarize_metrics.py >> logs/summarize.log 2>&1 || true

# 5) lint / synthesis (optional)
if command -v verilator >/dev/null 2>&1; then
  verilator --lint-only -Wall $INC --top-module muqarnas_noc16 $RTL_NOC > logs/verilator_lint.log 2>&1; lrc=$?
  echo "verilator_lint,$([[ $lrc -eq 0 ]] && echo PASS || echo WARN_OR_FAIL),$lrc,logs/verilator_lint.log" >> "$STATUS"
else echo "verilator_lint,NOT_RUN(tool missing),127," >> "$STATUS"; fi
if command -v yosys >/dev/null 2>&1; then
  yosys -V > synthesis/yosys_version.txt 2>&1
  yosys -q -l synthesis/yosys.log synthesis/synth_generic.ys > /dev/null 2>&1; yrc=$?
  echo "yosys_generic_synth,$([[ $yrc -eq 0 ]] && echo DONE || echo FAIL),$yrc,synthesis/yosys.log" >> "$STATUS"
else echo "yosys_generic_synth,NOT_RUN(tool missing),127," >> "$STATUS"; fi

cat "$STATUS"
exit $overall
