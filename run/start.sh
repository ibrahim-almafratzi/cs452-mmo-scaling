#!/usr/bin/env bash
# Starts a whole setup in the background and waits until it is ready.
# Logs and PIDs go to logs/. Stop with ./run/stop.sh.
#
# Usage: EULA=true ./run/start.sh paper | folia | multipaper [servers=2] | shards [servers=2]
source "$(dirname "$0")/common.sh"
LOGS="$ROOT/logs"
mkdir -p "$LOGS"

start_bg() { # start_bg <name> <command...>
  local name=$1; shift
  # nohup: keep running after the SSH session that started it ends
  nohup "$@" < /dev/null > "$LOGS/$name.log" 2>&1 &
  echo $! > "$LOGS/$name.pid"
}

wait_ready() { # wait_ready <name>: until the server prints "Done (", or fail if it dies
  local name=$1 pid
  pid=$(cat "$LOGS/$name.pid")
  for _ in $(seq 1 300); do
    grep -q "Done (" "$LOGS/$name.log" 2>/dev/null && { echo "ready  $name"; return; }
    kill -0 "$pid" 2>/dev/null || { echo "FAILED $name (see logs/$name.log)"; exit 1; }
    sleep 1
  done
  echo "TIMEOUT $name (see logs/$name.log)"; exit 1
}

py_rcon() { python3 "$ROOT/tools/rcon.py" "$@" 2>/dev/null || py -3 "$ROOT/tools/rcon.py" "$@"; }

case "${1:-}" in
  paper|folia)
    start_bg "$1" "$ROOT/run/single.sh" "$1"
    wait_ready "$1"
    py_rcon --port 35565 gamerule spawnRadius 0 > /dev/null  # same spawn rule as MultiPaper
    ;;
  multipaper)
    N=${2:-2}
    start_bg mp-master "$ROOT/run/mp-master.sh"
    sleep 3
    for n in $(seq 1 "$N"); do
      start_bg "mp$n" "$ROOT/run/mp-server.sh" "$n"
      wait_ready "mp$n"
    done
    # A joining player is placed at a random spot near spawn. If that spot's chunk is
    # owned by another MultiPaper server, the joining server freezes waiting for it,
    # and a burst of joins can deadlock the cluster. So: spawn everyone on the exact
    # spawn point, and join a few bots slowly first so spawn is loaded everywhere.
    for n in $(seq 1 "$N"); do
      py_rcon --port $((35565 + n)) gamerule spawnRadius 0 > /dev/null
    done
    echo "warm-up: joining $N bots slowly"
    node "$ROOT/bots/wander.js" --count "$N" --join-delay 3000 --prefix warmup \
      --duration $((3 * N + 10)) > "$LOGS/warmup.log" 2>&1
    ;;
  shards)
    # N independent Paper copies of the same world behind Velocity. Static vs dynamic
    # sharding is decided by who picks the shard: bots started with --shards pick a
    # fixed one (static); otherwise ShardRouter sends each to the emptiest (dynamic),
    # and an autoscaler can add/remove shards by rewriting shards.txt.
    N=${2:-2}
    SHARDS_FILE="$SERVERS/velocity/plugins/shardrouter/shards.txt"
    mkdir -p "$(dirname "$SHARDS_FILE")"
    : > "$SHARDS_FILE"
    for n in $(seq 1 "$N"); do
      start_bg "shard$n" "$ROOT/run/single.sh" paper $((25565 + n)) "shard$n"
      wait_ready "shard$n"
      py_rcon --port $((35565 + n)) gamerule spawnRadius 0 > /dev/null
      echo "shard$n 127.0.0.1:$((25565 + n))" >> "$SHARDS_FILE"
    done
    start_bg velocity "$ROOT/run/velocity.sh"
    wait_ready velocity
    ;;
  *)
    echo "usage: EULA=true $0 paper | folia | multipaper [servers] | shards [servers]"; exit 1 ;;
esac
echo "running. stop with ./run/stop.sh"
