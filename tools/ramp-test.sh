#!/usr/bin/env bash
# How many players of one tier can one Paper server hold? Starts a fresh Paper server, adds
# bots of that tier 2 per second up to <bots>, holds them for 20 s, then stops and saves the
# tick log. The capacity is printed at the end (median tick still <= 50 ms).
#
# Usage: EULA=true HEAP=8G ./tools/ramp-test.sh <tier> [bots=500] [out=results/ramp-<date>/tier<tier>]
# On Linux, keep servers and bots off each other's CPU cores (needs taskset):
#        SERVER_CPUS=0-15 BOT_CPUS=16-31 EULA=true HEAP=8G ./tools/ramp-test.sh 3
set -euo pipefail
cd "$(dirname "$0")/.."
[ "${EULA:-}" = "true" ] || { echo "Set EULA=true to accept Mojang's EULA"; exit 1; }
export EULA
TIER=${1:?usage: ramp-test.sh <tier> [bots] [out]}
BOTS=${2:-500}
OUT=${3:-results/ramp-$(date +%F)/tier$TIER}
PER_PROCESS=${PER_PROCESS:-32}  # watch the busiest bot process: if it nears 100%, lower this
PY="python3"; command -v python3 > /dev/null || PY="py -3"
command -v cygpath > /dev/null && OUT=$(cygpath -m "$OUT")
mkdir -p logs "$OUT"

pin() { # pin <cpu list or empty> <command...>
  local cpus=$1; shift
  if [ -n "$cpus" ]; then taskset -c "$cpus" "$@"; else "$@"; fi
}
trap 'pin "${SERVER_CPUS:-}" ./run/stop.sh > /dev/null || true' EXIT

pin "${SERVER_CPUS:-}" ./run/stop.sh > /dev/null
rm -rf servers/paper; rm -f logs/*.log
pin "${SERVER_CPUS:-}" ./run/start.sh paper
pin "${BOT_CPUS:-}" node bots/swarm.js --count "$BOTS" --per-process "$PER_PROCESS" --tier "$TIER" \
  --spread 48 --join-delay 500 --duration $((BOTS / 2 + 20)) > logs/bots.log 2>&1
pin "${SERVER_CPUS:-}" ./run/stop.sh > /dev/null
cp servers/paper/plugins/TickLogger/*.csv "$OUT/paper.csv"
mkdir -p "logs/runs/ramp-tier$TIER" && cp logs/*.log "logs/runs/ramp-tier$TIER/"
echo "bot errors: $(grep -cE 'kicked|error' logs/bots.log || true)"
$PY tools/compare.py "Paper, tier $TIER=$OUT/paper.csv"
