#!/usr/bin/env bash
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

BIN_FILE="results/BOOKSIM_BIN_PATH.txt"
OUT="results/stage1_booksim"

mkdir -p "$OUT"
BIN="$(cat "$BIN_FILE")"

if [[ ! -x "$BIN" ]]; then
    echo "ERROR: BookSim binary not executable: $BIN"
    exit 1
fi

STATUS="$OUT/STATUS.csv"

echo "topology,exit_code,simulation_status,packet_latency,network_latency,flit_latency,hops" > "$STATUS"

run_one() {
    local name="$1"
    local cfg="configs/stage1/${name}.cfg"
    local log="$OUT/${name}.log"

    echo
    echo "======================================"
    echo "Running $name"
    echo "======================================"

    if [[ ! -f "$cfg" ]]; then
        echo "MISSING_CONFIG,$name"
        echo "$name,,MISSING_CONFIG,,,," >> "$STATUS"
        return
    fi

    "$BIN" "$cfg" > "$log" 2>&1
    local rc=$?

    local packet network flit hops state

    packet=$(grep 'Packet latency average = .*samples' "$log" | tail -1 | sed -E 's/.*= ([0-9.]+).*/\1/')
    network=$(grep 'Network latency average = .*samples' "$log" | tail -1 | sed -E 's/.*= ([0-9.]+).*/\1/')
    flit=$(grep 'Flit latency average = .*samples' "$log" | tail -1 | sed -E 's/.*= ([0-9.]+).*/\1/')
    hops=$(grep 'Hops average =' "$log" | tail -1 | sed -E 's/.*= ([0-9.]+).*/\1/')

    if grep -q 'Simulation unstable, ending' "$log"; then
        state="UNSTABLE"
    elif grep -q 'Overall Traffic Statistics' "$log" &&
         grep -q 'Total run time' "$log" &&
         [[ -n "$packet" && -n "$network" && -n "$flit" && -n "$hops" ]]; then
        if [[ "$rc" -eq 255 ]]; then
            state="COMPLETED_BOOKSIM_RETURNS_255"
        elif [[ "$rc" -eq 0 ]]; then
            state="COMPLETED_EXIT_0"
        else
            state="COMPLETED_WITH_OTHER_EXIT"
        fi
    else
        state="INCOMPLETE_OR_ERROR"
    fi

    echo "$name,$rc,$state,$packet,$network,$flit,$hops" >> "$STATUS"

    echo "Exit code: $rc"
    echo "Status: $state"
    echo "Packet latency: $packet"
    echo "Network latency: $network"
    echo "Flit latency: $flit"
    echo "Average hops: $hops"
}

run_one mesh4x4
run_one torus4x4
run_one flattened_bfly4

echo
echo "======================================"
echo "STAGE 1 SUMMARY"
echo "======================================"
column -t -s, "$STATUS" 2>/dev/null || cat "$STATUS"
