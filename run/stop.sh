#!/usr/bin/env bash
# Stops everything that was started into logs/ (by run/start.sh or tools/cloudlab.sh), and
# only that: asks each game server to save and stop over RCON, then ends whatever is left.
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LOGS="$ROOT/logs"
shopt -s nullglob

for f in "$LOGS"/*.pid; do
  props="$ROOT/servers/$(basename "$f" .pid)/server.properties"
  [ -f "$props" ] || continue  # coordinator and Velocity have no RCON
  port=$(sed -n 's/^rcon.port=//p' "$props" | tr -d '\r')
  # The password this server was started with, whatever it is set to now.
  export RCON_PASSWORD=$(sed -n 's/^rcon.password=//p' "$props" | tr -d '\r')
  python3 "$ROOT/tools/rcon.py" --port "$port" stop 2>/dev/null \
    || py -3 "$ROOT/tools/rcon.py" --port "$port" stop 2>/dev/null || true
done

# Servers first (they may still be saving), Velocity and the MultiPaper coordinator last.
# Never use `ls "$LOGS"/*.pid` here: with nullglob and no .pid files it lists the current
# folder instead, and this loop deletes what it is given.
first=()
for f in "$LOGS"/*.pid; do
  case "${f##*/}" in mp-master.pid|velocity.pid) ;; *) first+=("$f") ;; esac
done
for f in "${first[@]}" "$LOGS"/mp-master.pid "$LOGS"/velocity.pid; do
  [ -f "$f" ] || continue
  pid=$(cat "$f")
  for _ in $(seq 1 30); do kill -0 "$pid" 2>/dev/null || break; sleep 1; done
  kill "$pid" 2>/dev/null && echo "killed $(basename "$f" .pid)" || echo "stopped $(basename "$f" .pid)"
  # Wait until it is really gone: on Windows its files stay locked for a moment after.
  for _ in $(seq 1 15); do kill -0 "$pid" 2>/dev/null || break; sleep 1; done
  rm -f "$f"
done
