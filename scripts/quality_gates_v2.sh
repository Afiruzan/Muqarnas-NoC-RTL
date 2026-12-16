#!/usr/bin/env bash
# Non-destructive lint and technology-independent Yosys synthesis for Muqarnas-NoC.
# Does not edit RTL or overwrite previous logs/results.
set -u
set -o pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 2
MODE="${1:-all}"
case "$MODE" in lint|synth|all) ;; *) echo "Usage: $0 [lint|synth|all]" >&2; exit 2 ;; esac

STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
OUT="$ROOT/reports/quality_gates/${STAMP}-$$"
mkdir -p "$OUT" || exit 2
STATUS="$OUT/stage_status.csv"
printf 'stage,status,exit_code,details\n' > "$STATUS"
OVERALL=0

RTL_NOC=(
  rtl/common/mq_fifo.sv
  rtl/common/mq_rr_arb.sv
  rtl/router/mq_switch.sv
  rtl/router/mq_tile.sv
  rtl/endpoint/mq_pe_endpoint.sv
  rtl/top/muqarnas_noc16.sv
)

for f in "${RTL_NOC[@]}"; do
  if [[ ! -f "$f" ]]; then
    echo "Missing required RTL source: $f" | tee "$OUT/preflight_error.txt"
    printf 'preflight,FAIL,2,%s\n' "$f" >> "$STATUS"
    exit 2
  fi
done
for f in rtl/common/mq_defs.svh rtl/common/mq_funcs.svh; do
  if [[ ! -f "$f" ]]; then
    echo "Missing include file: $f" | tee "$OUT/preflight_error.txt"
    printf 'preflight,FAIL,2,%s\n' "$f" >> "$STATUS"
    exit 2
  fi
done

{
  echo "utc_started=$STAMP"
  echo "root=$ROOT"
  echo "mode=$MODE"
  echo "kernel=$(uname -srmo 2>/dev/null || true)"
  echo ""
  for t in verilator yosys; do
    if command -v "$t" >/dev/null 2>&1; then
      "$t" --version 2>&1 | head -n 2 || true
    else
      echo "$t=MISSING"
    fi
  done
  echo ""
  if command -v free >/dev/null 2>&1; then free -h; fi
  echo ""
  sha256sum "${RTL_NOC[@]}" rtl/common/mq_defs.svh rtl/common/mq_funcs.svh 2>/dev/null || true
  if git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "git_commit=$(git -C "$ROOT" rev-parse HEAD)"
    echo "git_status_begin"
    git -C "$ROOT" status --short
    echo "git_status_end"
  else
    echo "git_commit=UNAVAILABLE"
  fi
} > "$OUT/metadata.txt"

if [[ "$MODE" == lint || "$MODE" == all ]]; then
  if ! command -v verilator >/dev/null 2>&1; then
    printf 'verilator_lint,NOT_RUN,127,verilator_not_installed\n' >> "$STATUS"
    OVERALL=1
  else
    # Verilator requires the include directory attached to -I; the spaced form
    # used by the old shared INC variable was parsed as a separate input file.
    if verilator --lint-only --Wall -Wno-fatal -Irtl/common \
        --top-module muqarnas_noc16 "${RTL_NOC[@]}" \
        > "$OUT/verilator_lint.log" 2>&1; then
      VRC=0
    else
      VRC=$?
    fi
    WARNINGS="$(grep -c '^%Warning' "$OUT/verilator_lint.log" 2>/dev/null || true)"
    ERRORS="$(grep -c '^%Error' "$OUT/verilator_lint.log" 2>/dev/null || true)"
    if [[ "$VRC" -eq 0 && "${WARNINGS:-0}" -eq 0 ]]; then
      printf 'verilator_lint,PASS,0,warnings=0\n' >> "$STATUS"
    elif [[ "$VRC" -eq 0 ]]; then
      printf 'verilator_lint,PASS_WITH_WARNINGS,0,warnings=%s\n' "$WARNINGS" >> "$STATUS"
    else
      printf 'verilator_lint,FAIL,%s,errors=%s_warnings=%s\n' "$VRC" "$ERRORS" "$WARNINGS" >> "$STATUS"
      OVERALL=1
    fi
  fi
fi

if [[ "$MODE" == synth || "$MODE" == all ]]; then
  if ! command -v yosys >/dev/null 2>&1; then
    printf 'yosys_generic_synth,NOT_RUN,127,yosys_not_installed\n' >> "$STATUS"
    OVERALL=1
  else
    YS="$OUT/synth_generic.ys"
    cat > "$YS" <<EOF
# Technology-independent synthesis only. Not physical PPA.
read_verilog -sv -Irtl/common \\
  rtl/common/mq_fifo.sv \\
  rtl/common/mq_rr_arb.sv \\
  rtl/router/mq_switch.sv \\
  rtl/router/mq_tile.sv \\
  rtl/endpoint/mq_pe_endpoint.sv \\
  rtl/top/muqarnas_noc16.sv
hierarchy -check -top muqarnas_noc16
synth -top muqarnas_noc16 -flatten
check -assert
tee -o $OUT/yosys_stat.txt stat
write_verilog -noattr -noexpr -nohex $OUT/muqarnas_noc16_generic.v
EOF
    if command -v timeout >/dev/null 2>&1; then
      timeout --signal=TERM --kill-after=30s 900s yosys -Q -l "$OUT/yosys.log" -s "$YS" > "$OUT/yosys_console.log" 2>&1
      YRC=$?
    else
      yosys -Q -l "$OUT/yosys.log" -s "$YS" > "$OUT/yosys_console.log" 2>&1
      YRC=$?
    fi
    if [[ "$YRC" -eq 0 && -s "$OUT/yosys_stat.txt" && -s "$OUT/muqarnas_noc16_generic.v" ]]; then
      printf 'yosys_generic_synth,PASS,0,technology_independent_only\n' >> "$STATUS"
    else
      printf 'yosys_generic_synth,INCOMPLETE_OR_FAIL,%s,see_yosys.log_and_console.log\n' "$YRC" >> "$STATUS"
      OVERALL=1
    fi
  fi
fi

cp "$STATUS" "$OUT/stage_status.final.csv"
echo "QUALITY_GATE_OUTPUT=$OUT"
echo "--- status ---"
cat "$STATUS"
exit "$OVERALL"
