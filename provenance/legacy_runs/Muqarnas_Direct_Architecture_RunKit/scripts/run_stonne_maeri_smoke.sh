#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${WORK:-$ROOT/external}"
RESULTS="$ROOT/results"
mkdir -p "$WORK" "$RESULTS"
command -v git >/dev/null 2>&1 || { echo 'ERROR: install git.' >&2; exit 2; }
command -v g++ >/dev/null 2>&1 || { echo 'ERROR: install g++.' >&2; exit 2; }
if [ ! -d "$WORK/stonne/.git" ]; then git clone --depth 1 https://github.com/stonne-simulator/stonne.git "$WORK/stonne"; fi
make -C "$WORK/stonne/stonne" -j2 all 2>&1 | tee "$RESULTS/stonne_build.log"
if [ ! -x "$WORK/stonne/stonne/stonne" ]; then echo 'ERROR: expected STONNE binary not found after build.' >&2; exit 3; fi
# Same 3x3 convolution shape as workloads/common_workloads.csv.
# STONNE exposes a configurable DN/MN/RN fabric. These options describe a MAERI-like
# flexible fabric, not the standalone MAERI BSV RTL implementation.
(
 cd "$WORK/stonne/stonne"
 OUTPUT_DIR="$RESULTS" ./stonne -CONV -layer_name=muqarnas_conv3x3 -R=3 -S=3 -C=16 -G=1 -K=16 -N=1 -X=8 -Y=8 -strides=1 -generate_tile=performance -num_ms=16 -dn_bw=4 -rn_bw=4 -rn_type=ASNETWORK -accumulation_buffer=1 -print_stats=1
) 2>&1 | tee "$RESULTS/stonne_maeri_like_conv3x3.log"
# Same pointwise convolution shape.
(
 cd "$WORK/stonne/stonne"
 OUTPUT_DIR="$RESULTS" ./stonne -CONV -layer_name=muqarnas_conv1x1 -R=1 -S=1 -C=16 -G=1 -K=16 -N=1 -X=8 -Y=8 -strides=1 -generate_tile=performance -num_ms=16 -dn_bw=4 -rn_bw=4 -rn_type=ASNETWORK -accumulation_buffer=1 -print_stats=1
) 2>&1 | tee "$RESULTS/stonne_maeri_like_conv1x1.log"
printf '\nSTONNE runs completed. Record exact JSON counters and config; do not label them as original MAERI RTL output.\n'
