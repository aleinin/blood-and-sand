#!/bin/bash
# Runs every test part side by side. Usage: ./run_checks.sh <godot console exe> [log folder]
G="$1"; L="${2:-.godot/test_logs}"; mkdir -p "$L"
timeout 60 "$G" --headless --path . --import > "$L/import.log" 2>&1
grep -E "SCRIPT ERROR|res://" "$L/import.log" && exit 1
for p in rules first_blood pair bull coop; do timeout 100 "$G" --headless --path . --script res://tests/run_tests.gd -- --only=$p > "$L/$p.log" 2>&1 & done
timeout 60 "$G" --headless --path . --script res://tests/run_input.gd > "$L/input.log" 2>&1 &
wait
for p in rules first_blood pair bull coop input; do echo "== $p"; grep -E "ERROR|res://|FAIL|passed|failed|/40|/16" "$L/$p.log" | head -20; done
