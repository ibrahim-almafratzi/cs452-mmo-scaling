#!/usr/bin/env bash
# One MultiPaper server. Start the master first, then any number of these.
# Usage: EULA=true ./run/mp-server.sh <n> [master-address]
#   n=1 listens on 25566, n=2 on 25567, ...
source "$(dirname "$0")/common.sh"
N=${1:?usage: mp-server.sh <n> [master-address]}
MASTER=${2:-127.0.0.1:35353}
PORT=$((25565 + N))
DIR="$SERVERS/mp$N"

[ -f "$DIR/server.properties" ] || write_properties "$DIR" "$PORT"
install_ticklogger "$DIR"
cd "$DIR"
# bungeecord=true is required behind MultiPaper's built-in proxy.
exec java $JAVA_OPTS \
  -DbungeecordName="mp$N" \
  -DmultipaperMasterAddress="$MASTER" \
  -Dspigot.settings.bungeecord=true \
  -jar "$JARS/multipaper.jar" --nogui
