#!/usr/bin/env bash
# Runs each player tier on each setup on this machine, one after another, and saves the
# tick logs. Every run starts from a fresh world (tier 3 creates new land, which would
# change the next run), joins a fixed number of bots, holds them, then stops.
#
# Usage: EULA=true ./tools/tier-test.sh [bots=50] [seconds=90] [out=results/tiers-<date>]
#        SETUPS="paper folia" TIERS="1 3" EULA=true ./tools/tier-test.sh   (only some)
#
# On Linux, keep servers and bots off each other's CPU cores (needs taskset):
#        SERVER_CPUS=0-15 BOT_CPUS=16-31 EULA=true ./tools/tier-test.sh
# Each run's server and bot logs are kept in logs/runs/<out folder name>/.
set -euo pipefail
cd "$(dirname "$0")/.."
[ "${EULA:-}" = "true" ] || { echo "Set EULA=true to accept Mojang's EULA"; exit 1; }
export EULA
BOTS=${1:-50}
SECS=${2:-90}
OUT=${3:-results/tiers-$(date +%F)}
SETUPS=${SETUPS:-paper folia multipaper shards}
TIERS=${TIERS:-1 2 3}
# Bots per Node process. 50 walking bots kept one process 80-95% busy on a 2.1 GHz core,
# which can slow the bots down and make the test easier on the server. 5 per process
# stayed below 45%.
PER_PROCESS=${PER_PROCESS:-5}
PY="python3"; command -v python3 > /dev/null || PY="py -3"
command -v cygpath > /dev/null && OUT=$(cygpath -m "$OUT")  # Git Bash: give Windows Python a path it can read
mkdir -p logs

pin() { # pin <cpu list or empty> <command...>: run on those cores only, if a list is given
  local cpus=$1; shift
  if [ -n "$cpus" ]; then taskset -c "$cpus" "$@"; else "$@"; fi
}
trap 'pin "${SERVER_CPUS:-}" ./run/stop.sh > /dev/null || true' EXIT  # never leave servers running

summary=()
for setup in $SETUPS; do
  for tier in $TIERS; do
    echo "== $setup, tier $tier: $BOTS bots for ${SECS}s"
    pin "${SERVER_CPUS:-}" ./run/stop.sh > /dev/null
    rm -rf servers/paper servers/folia servers/mp-master servers/mp[0-9]* servers/shard* servers/velocity
    rm -f logs/*.log
    case "$setup" in
      multipaper|shards) pin "${SERVER_CPUS:-}" ./run/start.sh "$setup" 2 ;;
      *)                 pin "${SERVER_CPUS:-}" ./run/start.sh "$setup" ;;
    esac
    extra=""; [ "$setup" = shards ] && extra="--shards 2"  # split bots evenly over the copies
    pin "${BOT_CPUS:-}" node bots/swarm.js --count "$BOTS" --per-process "$PER_PROCESS" --tier "$tier" \
      --spread 48 --join-delay 300 --duration "$SECS" $extra > "logs/bots-$setup-tier$tier.log" 2>&1
    pin "${SERVER_CPUS:-}" ./run/stop.sh > /dev/null
    keep="logs/runs/$(basename "$OUT")/$setup-tier$tier"
    mkdir -p "$keep" && cp logs/*.log "$keep/"

    dir="$OUT/$setup-tier$tier"
    mkdir -p "$dir"
    files=""
    for f in servers/*/plugins/TickLogger/*.csv; do
      name=$(basename "$(dirname "$(dirname "$(dirname "$f")")")")  # servers/<name>/plugins/...
      cp "$f" "$dir/$name.csv"
      files+="${files:+,}$dir/$name.csv"
    done
    echo "   bot errors: $(grep -cE 'kicked|error' "logs/bots-$setup-tier$tier.log" || true)"
    summary+=("$setup tier $tier=$files")
  done
done

echo
$PY tools/compare.py --steady "${summary[@]}" | tee "$OUT/summary.txt"
