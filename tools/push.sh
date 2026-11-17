#!/usr/bin/env bash
# Copies the project code (not worlds, downloads, results or documents) to CloudLab nodes,
# into ~/mmo on each. Anything already there (downloaded servers, worlds) is kept.
# Usage: ./tools/push.sh user@host1 user@host2 ...
set -euo pipefail
cd "$(dirname "$0")/.."
PKG=.push.tgz  # relative path: Windows tar reads "C:..." as a remote host
tar czf "$PKG" --exclude="./$PKG" --exclude=./.git --exclude=./servers --exclude=./logs \
  --exclude=./jars --exclude=./data --exclude=./results --exclude=./docs --exclude=./old \
  --exclude=./bots/node_modules .
for h in "$@"; do
  scp -q "$PKG" "$h:mmo.tgz" && ssh "$h" 'mkdir -p ~/mmo && tar xzf ~/mmo.tgz -C ~/mmo' &
done
wait
rm -f "$PKG"
echo "pushed to $*"
