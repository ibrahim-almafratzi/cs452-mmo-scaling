#!/usr/bin/env bash
# Velocity proxy on 25565 with the ShardRouter plugin. Which shards exist is read from
# servers/velocity/plugins/shardrouter/shards.txt ("name host:port" per line), which
# run/start.sh writes and an autoscaler may rewrite while Velocity runs.
# Usage: EULA=true ./run/velocity.sh
source "$(dirname "$0")/common.sh"
DIR="$SERVERS/velocity"
mkdir -p "$DIR/plugins/shardrouter"
cp "$ROOT/plugins/dist/shardrouter.jar" "$DIR/plugins/"

# Offline mode (bots have no accounts), no per-IP login limit (all bots share one IP),
# no backends in the config: ShardRouter registers them from shards.txt.
cat > "$DIR/velocity.toml" <<'EOF'
config-version = "2.7"
bind = "0.0.0.0:25565"
motd = "CS452 shards"
show-max-players = 1000
online-mode = false
force-key-authentication = false
player-info-forwarding-mode = "NONE"
forwarding-secret-file = "forwarding.secret"

[servers]
try = []

[forced-hosts]

[advanced]
login-ratelimit = 0
connection-timeout = 5000
read-timeout = 30000
failover-on-unexpected-server-disconnect = true
log-player-connections = false

[query]
enabled = false
EOF

cd "$DIR"
exec java -Xms1G -Xmx1G -jar "$JARS/velocity.jar"
