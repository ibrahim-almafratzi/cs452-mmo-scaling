#!/usr/bin/env bash
# MultiPaper coordinator. Also runs MultiPaper's built-in proxy, which sends each
# joining player to the least-loaded MultiPaper server.
# Usage: EULA=true ./run/mp-master.sh            (master on 35353, proxy on 25565)
source "$(dirname "$0")/common.sh"
mkdir -p "$SERVERS/mp-master"
cd "$SERVERS/mp-master"
exec java -Xmx1G -jar "$JARS/multipaper-master.jar" 35353 25565
