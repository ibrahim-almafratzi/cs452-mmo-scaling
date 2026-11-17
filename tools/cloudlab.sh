#!/usr/bin/env bash
# Starts a multi-machine setup on CloudLab, run from your laptop. Each node is given as
# user@host:lan-ip. The first node also runs the "front door" bots connect to (port 25565).
#
#   multipaper: coordinator + front door + server mp1 on the first node, mpK on node K
#   shards:     Velocity + ShardRouter + copy shard1 on the first node, shardK on node K
#
# Usage: EULA=true ./tools/cloudlab.sh multipaper|shards user@node1:10.10.1.1 user@node2:10.10.1.2 [...]
# Stop:  on each node, cd ~/mmo && ./run/stop.sh
set -euo pipefail
[ "${EULA:-}" = "true" ] || { echo "Set EULA=true to accept Mojang's EULA"; exit 1; }
MODE=${1:?usage: cloudlab.sh multipaper|shards user@host:ip ...}; shift
HEAP=${HEAP:-16G}
FIRST=${1%%:*}
FIRST_IP=${1##*:}

remote_start() { # remote_start <node> <name> <command>: run in the background, wait for "Done ("
  ssh "$1" "cd ~/mmo && mkdir -p logs && (EULA=true HEAP=$HEAP nohup $3 < /dev/null > logs/$2.log 2>&1 & echo \$! > logs/$2.pid)"
  ssh "$1" "for i in \$(seq 1 300); do grep -q 'Done (' ~/mmo/logs/$2.log && exit 0; sleep 1; done; exit 1" \
    && echo "ready  $2 on $1" || { echo "FAILED $2 on $1"; exit 1; }
}
rcon() { ssh "$1" "cd ~/mmo && python3 tools/rcon.py --port $2 ${*:3}"; }

# Stop whatever runs on the nodes and start from fresh worlds.
for spec in "$@"; do
  ssh "${spec%%:*}" "cd ~/mmo && ./run/stop.sh > /dev/null; rm -rf servers/mp* servers/shard* servers/velocity"
done

case "$MODE" in
  multipaper)
    ssh "$FIRST" "cd ~/mmo && (nohup ./run/mp-master.sh < /dev/null > logs/mp-master.log 2>&1 & echo \$! > logs/mp-master.pid)"
    sleep 3
    k=1
    for spec in "$@"; do
      remote_start "${spec%%:*}" "mp$k" "./run/mp-server.sh $k $FIRST_IP:35353"
      # Spawn everyone on one point, or joins can deadlock (see README).
      rcon "${spec%%:*}" $((35565 + k)) gamerule spawnRadius 0 > /dev/null
      k=$((k + 1))
    done
    echo "warm-up: joining $((k - 1)) bots slowly"
    ssh "$FIRST" "cd ~/mmo && node bots/wander.js --host $FIRST_IP --count $((k - 1)) --join-delay 3000 --prefix warmup --duration $((3 * k + 10)) > logs/warmup.log 2>&1"
    rcon "$FIRST" 35566 servers
    ;;
  shards)
    SHARDS=""
    k=1
    for spec in "$@"; do
      remote_start "${spec%%:*}" "shard$k" "./run/single.sh paper 25566 shard$k"
      rcon "${spec%%:*}" 35566 gamerule spawnRadius 0 > /dev/null
      SHARDS+="shard$k ${spec##*:}:25566"$'\n'
      k=$((k + 1))
    done
    ssh "$FIRST" "mkdir -p ~/mmo/servers/velocity/plugins/shardrouter && cat > ~/mmo/servers/velocity/plugins/shardrouter/shards.txt" <<< "$SHARDS"
    remote_start "$FIRST" velocity "./run/velocity.sh"
    ssh "$FIRST" "grep 'Shard added' ~/mmo/logs/velocity.log"
    ;;
  *) echo "usage: EULA=true $0 multipaper|shards user@host:ip ..."; exit 1 ;;
esac
