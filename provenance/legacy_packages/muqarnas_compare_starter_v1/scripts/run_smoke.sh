#!/usr/bin/env bash
set -euo pipefail
if [[ $# -ne 2 ]]; then
  echo "Usage: $0 <Muqarnas-NoC-RTL-Final> <BookSim2-src>" >&2
  exit 2
fi
RTL_ROOT=$(realpath "$1")
BOOKSIM_SRC=$(realpath "$2")
BOOKSIM="$BOOKSIM_SRC/booksim"
GEN_DIR="$RTL_ROOT/results/booksim_muqarnas_smoke_$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p "$GEN_DIR"
python3 "$(dirname "$0")/gen_muqarnas_anynet.py" --rtl-root "$RTL_ROOT" --output-dir "$GEN_DIR"
if [[ ! -x "$BOOKSIM" ]]; then
  echo "BookSim binary not found: $BOOKSIM" >&2
  echo "Build first: cd '$BOOKSIM_SRC' && make -j2" >&2
  exit 3
fi
for mode in tree express; do
  cat > "$GEN_DIR/$mode.cfg" <<EOF
topology = anynet;
routing_function = muqarnas;
network_file = $GEN_DIR/muqarnas_$mode.anynet;
traffic = uniform;
use_read_write = 0;
num_vcs = 1;
vc_buf_size = 4;
wait_for_tail_credit = 0;
packet_size = 1;
injection_rate = 0.01;
sim_type = latency;
seed = 1;
sample_period = 5000;
max_samples = 10;
warmup_periods = 1;
routing_delay = 1;
vc_alloc_delay = 1;
sw_alloc_delay = 1;
st_prepare_delay = 0;
st_final_delay = 1;
credit_delay = 0;
output_delay = 0;
vc_allocator = separable_input_first;
sw_allocator = separable_input_first;
alloc_iters = 1;
EOF
  set +e
  "$BOOKSIM" "$GEN_DIR/$mode.cfg" > "$GEN_DIR/$mode.log" 2>&1
  rc=$?
  set -e
  if [[ $rc -ne 0 ]]; then
    echo "$mode: BookSim exited with $rc (see $GEN_DIR/$mode.log)" >&2
    exit 4
  fi
  if ! grep -q "Packet latency average" "$GEN_DIR/$mode.log" || ! grep -q "Total run time" "$GEN_DIR/$mode.log"; then
    echo "$mode: completion markers missing (see $GEN_DIR/$mode.log)" >&2
    exit 5
  fi
  if grep -Eq "Too many sample periods needed to converge|Simulation unstable" "$GEN_DIR/$mode.log"; then
    echo "$mode: simulator reported unstable/non-convergent run" >&2
    exit 6
  fi
done
cat > "$GEN_DIR/README.txt" <<EOF
This is a topology/routing smoke test only: one seed, uniform random traffic,
injection_rate=0.01, packet_size=1. It validates graph parsing and successful
BookSim completion. It is NOT a scientific performance comparison and MUST NOT
be cited as evidence of superiority. Do not compare with the RTL's 12-case
open-loop figures. Full matched-trace injection and CNN traffic remain pending.
EOF
echo "SMOKE_TEST_PASS: $GEN_DIR"
