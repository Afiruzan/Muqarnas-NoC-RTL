#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/rtl_source"
OUT="$ROOT/results/rtl"
mkdir -p "$OUT"
cd "$SRC"
iverilog -g2012 -Wall -I rtl/common -s tb_muqarnas_noc16 -o "$OUT/muqarnas_tb.vvp" \
  rtl/common/mq_fifo.sv rtl/common/mq_rr_arb.sv \
  rtl/router/mq_switch.sv rtl/router/mq_tile.sv \
  rtl/endpoint/mq_pe_endpoint.sv rtl/routing/muqarnas_route_unit.sv \
  rtl/top/muqarnas_noc16.sv tb/mq_hs_checker.sv tb/tb_muqarnas_noc16.sv \
  2>&1 | tee "$OUT/compile.log"
vvp "$OUT/muqarnas_tb.vvp" +quick 2>&1 | tee "$OUT/run.log"
grep -q 'TB_RESULT: PASS' "$OUT/run.log" || { echo 'RTL regression did not report PASS'; exit 1; }
echo 'RTL_REGRESSION_PASS'
