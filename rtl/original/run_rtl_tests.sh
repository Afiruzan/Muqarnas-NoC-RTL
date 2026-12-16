#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build logs
if command -v iverilog >/dev/null 2>&1; then
  iverilog -g2012 -Wall -s tb_muqarnas_route_unit -o build/tb_route.vvp \
    muqarnas_route_unit.sv tb_muqarnas_route_unit.sv
  vvp build/tb_route.vvp | tee logs/route_unit_test.log
elif command -v verilator >/dev/null 2>&1; then
  verilator --binary --timing --top-module tb_muqarnas_route_unit \
    -Wall -Wno-fatal --Mdir build/obj_dir muqarnas_route_unit.sv tb_muqarnas_route_unit.sv \
    > logs/verilator_build.log 2>&1
  build/obj_dir/Vtb_muqarnas_route_unit | tee logs/route_unit_test.log
else
  echo "ERROR: neither iverilog/vvp nor verilator is installed." >&2
  echo "Install Icarus Verilog or Verilator, then rerun this script." >&2
  exit 127
fi
