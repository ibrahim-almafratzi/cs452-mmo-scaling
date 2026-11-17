#!/usr/bin/env bash
# Compiles the two plugins with plain javac (no Maven/Gradle) into plugins/dist/.
# Needs jars/ (setup/download.sh) and a Folia server that has run once (servers/folia),
# because the server unpacks the API jars into servers/folia/libraries on first start.
# The built jars are committed, so this only has to run when the plugin code changes.
set -euo pipefail
cd "$(dirname "$0")/.."
SEP=":"; case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) SEP=";" ;; esac
OUT=plugins/dist; BUILD=$(mktemp -d)
mkdir -p "$OUT"

[ -d servers/folia/libraries ] || { echo "Run Folia once first: EULA=true ./run/start.sh folia"; exit 1; }
CP=$(find servers/folia/libraries -name '*.jar' | tr '\n' "$SEP")servers/folia/versions/1.20.1/folia-1.20.1.jar

echo "TickLogger"
mkdir -p "$BUILD/tl"
javac --release 17 -nowarn -cp "$CP" -d "$BUILD/tl" $(find plugins/ticklogger/src -name '*.java')
cp plugins/ticklogger/plugin.yml "$BUILD/tl/"
(cd "$BUILD/tl" && jar cf ticklogger.jar plugin.yml cs452) && mv "$BUILD/tl/ticklogger.jar" "$OUT/"

echo "ShardRouter"
mkdir -p "$BUILD/sr"
javac --release 17 -nowarn -proc:none -cp jars/velocity.jar -d "$BUILD/sr" $(find plugins/shardrouter/src -name '*.java')
cp plugins/shardrouter/velocity-plugin.json "$BUILD/sr/"
(cd "$BUILD/sr" && jar cf shardrouter.jar velocity-plugin.json cs452) && mv "$BUILD/sr/shardrouter.jar" "$OUT/"

rm -rf "$BUILD"
ls -la "$OUT"
