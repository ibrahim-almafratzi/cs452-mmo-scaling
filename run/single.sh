#!/usr/bin/env bash
# One Paper or Folia server: the single-machine baseline, or one shard behind Velocity.
# Usage: EULA=true ./run/single.sh paper|folia [port=25565] [name=paper|folia]
source "$(dirname "$0")/common.sh"
KIND=${1:?usage: single.sh paper|folia [port] [name]}
PORT=${2:-25565}
DIR="$SERVERS/${3:-$KIND}"

[ -f "$DIR/server.properties" ] || write_properties "$DIR" "$PORT"
install_ticklogger "$DIR"
cd "$DIR"
exec java $JAVA_OPTS -jar "$JARS/$KIND.jar" --nogui
