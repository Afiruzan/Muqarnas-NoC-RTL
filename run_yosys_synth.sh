#!/usr/bin/env bash
# Muqarnas-NoC generic synthesis runner (Yosys).
# Reports technology-independent logic-cell counts only; NOT silicon area/timing/power.
set -uo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT" || exit 2

SYNTH_TIMEOUT="${SYNTH_TIMEOUT:-300}"
if ! [[ "$SYNTH_TIMEOUT" =~ ^[1-9][0-9]*$ ]]; then
  echo "ERROR: SYNTH_TIMEOUT must be a positive number of seconds." >&2
  exit 2
fi

bar() {
  local p="$1" text="$2" width=28 filled i
  (( p < 0 )) && p=0
  (( p > 100 )) && p=100
  filled=$((p * width / 100))
  printf '\n%-34s [' "$text"
  for ((i=0; i<width; i++)); do
    if ((i < filled)); then printf '#'; else printf '.'; fi
  done
  printf '] %3d%%\n' "$p"
}

printf '\n============================================================\n'
printf ' Muqarnas-NoC | Generic RTL Synthesis (Yosys)\n'
printf ' Project: %s\n' "$ROOT"
printf ' Timeout: %ss\n' "$SYNTH_TIMEOUT"
printf '============================================================\n'

RTL_FILES=(
  rtl/common/mq_fifo.sv
  rtl/common/mq_rr_arb.sv
  rtl/router/mq_switch.sv
  rtl/router/mq_tile.sv
  rtl/endpoint/mq_pe_endpoint.sv
  rtl/top/muqarnas_noc16.sv
)

bar 5 "1/4 - Checking tools and RTL"
if ! command -v yosys >/dev/null 2>&1; then
  cat <<'MSG'
ERROR: Yosys is not installed.
Install it on Ubuntu with:
  sudo apt update
  sudo apt install yosys
Then run this script again.
MSG
  exit 2
fi
for f in "${RTL_FILES[@]}" rtl/common/mq_defs.svh rtl/common/mq_funcs.svh; do
  if [[ ! -f "$f" ]]; then
    echo "ERROR: Missing required source: $f" >&2
    echo "Run this script from the Muqarnas-NoC-RTL-Final project root." >&2
    exit 2
  fi
done
mkdir -p synthesis build logs reports

echo "Yosys version: $(yosys -V 2>&1)"
bar 15 "2/4 - Preparing Yosys flow"

cat > synthesis/synth_generic.ys <<'YOSYS'
# Technology-independent synthesis. Does NOT produce physical area/timing/power.
read_verilog -sv -I rtl/common \
  rtl/common/mq_fifo.sv \
  rtl/common/mq_rr_arb.sv \
  rtl/router/mq_switch.sv \
  rtl/router/mq_tile.sv \
  rtl/endpoint/mq_pe_endpoint.sv \
  rtl/top/muqarnas_noc16.sv
hierarchy -check -top muqarnas_noc16
synth -top muqarnas_noc16 -flatten
check -assert
tee -o synthesis/yosys_stat.txt stat
write_verilog -noattr -noexpr -nohex synthesis/muqarnas_noc16_generic.v
YOSYS

LOG="logs/yosys_generic_synth.log"
REPORT="reports/generic_synthesis_summary.txt"
bar 25 "3/4 - Synthesizing (bounded run)"
printf 'Live log: %s\n' "$LOG"
START_EPOCH=$(date +%s)
set +e
timeout -k 5s "${SYNTH_TIMEOUT}s" yosys -Q -s synthesis/synth_generic.ys 2>&1 | tee "$LOG"
YOSYS_STATUS=${PIPESTATUS[0]}
set -e
END_EPOCH=$(date +%s)
ELAPSED=$((END_EPOCH - START_EPOCH))

if [[ "$YOSYS_STATUS" -eq 124 || "$YOSYS_STATUS" -eq 137 ]]; then
  echo "TIMEOUT: Yosys stopped after ${SYNTH_TIMEOUT}s. No final synthesis result claimed."
  tail -40 "$LOG"
  exit 124
elif [[ "$YOSYS_STATUS" -ne 0 ]]; then
  echo "ERROR: Yosys exited with code $YOSYS_STATUS. See $LOG"
  tail -60 "$LOG"
  exit "$YOSYS_STATUS"
fi

if [[ ! -s synthesis/yosys_stat.txt || ! -s synthesis/muqarnas_noc16_generic.v ]]; then
  echo "ERROR: Yosys returned success but expected output files are missing/empty." >&2
  exit 3
fi

{
  echo "Muqarnas-NoC 16-PE Generic Synthesis Summary"
  echo "Timestamp: $(date -Is)"
  echo "Yosys: $(yosys -V 2>&1)"
  echo "Elapsed_seconds: $ELAPSED"
  echo "Top_module: muqarnas_noc16"
  echo "Depth_parameter_default: DEPTH=4 (unless changed in source/flow)"
  echo
  echo "IMPORTANT LIMITATION: Generic cell statistics are not physical area,"
  echo "not a maximum clock frequency, and not power in watts. No Liberty PDK,"
  echo "SDC timing model, extracted parasitics, or VCD/SAIF activity was used."
  echo
  echo "===== Yosys stat ====="
  cat synthesis/yosys_stat.txt
} > "$REPORT"

bar 85 "4/4 - Writing and checking report"
echo "\nSynthesis completed successfully."
echo "Generic statistics: synthesis/yosys_stat.txt"
echo "Generic mapped netlist: synthesis/muqarnas_noc16_generic.v"
echo "Summary: $REPORT"
echo "Elapsed: ${ELAPSED}s"
echo "\nIMPORTANT: This is a technology-independent synthesis result only."
echo "For real area/frequency/power estimates, continue with a target PDK,"
echo "Liberty library, SDC constraints and activity (VCD/SAIF) data."
bar 100 "DONE - Generic synthesis complete"
