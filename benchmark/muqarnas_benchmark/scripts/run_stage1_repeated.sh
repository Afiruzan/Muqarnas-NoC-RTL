#!/usr/bin/env bash
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

BIN="$(cat results/BOOKSIM_BIN_PATH.txt)"
OUT="results/stage1_repeated"
mkdir -p "$OUT"

if [[ ! -x "$BIN" ]]; then
    echo "ERROR: BookSim binary not executable: $BIN"
    exit 1
fi

CSV="$OUT/raw_results.csv"
echo "topology,seed,exit_code,status,packet_latency,network_latency,flit_latency,hops" > "$CSV"

run_one() {
    local name="$1"
    local seed="$2"
    local cfg="configs/stage1/${name}.cfg"
    local log="$OUT/${name}_seed${seed}.log"

    echo
    echo "Running $name | seed=$seed"

    "$BIN" "$cfg" "seed=$seed" > "$log" 2>&1
    local rc=$?

    local packet network flit hops status

    packet=$(grep 'Packet latency average = .*samples' "$log" | tail -1 | sed -E 's/.*= ([0-9.]+).*/\1/')
    network=$(grep 'Network latency average = .*samples' "$log" | tail -1 | sed -E 's/.*= ([0-9.]+).*/\1/')
    flit=$(grep 'Flit latency average = .*samples' "$log" | tail -1 | sed -E 's/.*= ([0-9.]+).*/\1/')
    hops=$(grep 'Hops average =' "$log" | tail -1 | sed -E 's/.*= ([0-9.]+).*/\1/')

    if grep -q 'Simulation unstable, ending' "$log"; then
        status="UNSTABLE"
    elif grep -q 'Overall Traffic Statistics' "$log" &&
         grep -q 'Total run time' "$log" &&
         [[ -n "$packet" && -n "$network" && -n "$flit" && -n "$hops" ]]; then
        status="COMPLETED"
    else
        status="INCOMPLETE"
    fi

    echo "$name,$seed,$rc,$status,$packet,$network,$flit,$hops" >> "$CSV"

    echo "Status=$status | packet=$packet | network=$network | flit=$flit | hops=$hops"
}

for seed in 101 102 103 104 105 106 107 108 109 110; do
    run_one mesh4x4 "$seed"
    run_one torus4x4 "$seed"
    run_one flattened_bfly4 "$seed"
done

echo
echo "========================================"
echo "REPEATED EXPERIMENTS FINISHED"
echo "========================================"
echo "Raw results: $CSV"
echo
column -t -s, "$CSV" 2>/dev/null || cat "$CSV"
