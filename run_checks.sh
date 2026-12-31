#!/bin/bash
# Runs every test part side by side. Usage: ./run_checks.sh <godot console exe> [log folder]
G="$1"; L="${2:-.godot/test_logs}"; mkdir -p "$L"
timeout 60 "$G" --headless --path . --import > "$L/import.log" 2>&1
grep -E "SCRIPT ERROR|res://" "$L/import.log" && exit 1
T() { timeout 110 "$G" --headless --path . --script res://tests/run_tests.gd -- "$@"; }
for p in rules coop identity; do T --only=$p > "$L/$p.log" 2>&1 & done
for s in player dual net; do
  (T --only=first_blood --style=$s; T --only=pair --style=$s) > "$L/early_$s.log" 2>&1 &
  T --only=bull --style=$s > "$L/bull_$s.log" 2>&1 &
done
timeout 70 "$G" --headless --path . --script res://tests/run_input.gd > "$L/input.log" 2>&1 &
wait
for p in rules input identity early_player bull_player early_dual bull_dual early_net bull_net coop; do echo "== $p"; grep -E "ERROR|res://|FAIL|passed|failed|/30|weapon |marks |tutorial |/16" "$L/$p.log" | head -24; done
