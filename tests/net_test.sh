#!/bin/bash
# Full online fight between separate game processes, through a local relay with added delay.
# Usage: tests/net_test.sh <godot console exe> <players> <fight index> <one-way delay ms> [log folder] [drop]
G="$1"; N="$2"; F="$3"; D="$4"; L="${5:-.godot/net_logs}/n$N-f$F-d$D$6"
mkdir -p "$L"; : > "$L/code"
PORT=$((20000 + RANDOM % 20000)); PY=$(command -v python || command -v python3)
"$PY" relay/relay.py --port $PORT --bind 127.0.0.1 --delay-ms "$D" > "$L/relay.log" 2>&1 & R=$!
sleep 1
run() { timeout 85 "$G" --headless --path . -- --relay=127.0.0.1:$PORT --demo=$F "$@"; }
run --name=Host --host=$N --codefile="$L/code" > "$L/host.log" 2>&1 & W="$!"
for i in $(seq 60); do [ -s "$L/code" ] && break; sleep 0.25; done
for i in $(seq 2 "$N"); do
  X=""; [ "$6" = drop ] && [ "$i" = 2 ] && X="--drop=4"
  run --name=Friend$i --join="$(cat "$L/code")" $X > "$L/friend$i.log" 2>&1 & W="$W $!"
done
wait $W; kill $R 2>/dev/null
echo "== $N players, fight $F, ${D} ms each way $6"
for f in relay host $(seq -f 'friend%g' 2 "$N"); do echo "  $f: $(grep -hE 'ERROR|Traceback|res://|demo finished|reconnecting' "$L/$f.log" | sort | uniq -c | head -6 | tr '\n' ';')"; done
