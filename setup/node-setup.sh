#!/usr/bin/env bash
# One-time setup of a CloudLab node (Ubuntu 22.04), run on the node from the project folder:
#   ./setup/node-setup.sh
# Installs Java 17 and Node 22, downloads the server jars, installs the bot library, and
# blocks the game/RCON/coordinator ports on the public interface: servers run in offline
# mode, so anyone on the internet could otherwise join (and spoil the measurements).
set -euo pipefail
cd "$(dirname "$0")/.."

sudo apt-get update -qq
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq openjdk-17-jre-headless python3 curl > /dev/null

if ! command -v node > /dev/null || [ "$(node -v | cut -c2- | cut -d. -f1)" -lt 18 ]; then
  NODE=node-v22.11.0-linux-x64
  curl -fsSL "https://nodejs.org/dist/v22.11.0/$NODE.tar.xz" | sudo tar -xJ -C /opt
  sudo ln -sf "/opt/$NODE/bin/node" /usr/local/bin/node
  sudo ln -sf "/opt/$NODE/bin/npm" /usr/local/bin/npm
fi

./setup/download.sh
(cd bots && npm install --no-fund --no-audit --silent)

# The public interface is the one holding the default route; the experiment LAN (10.10.x)
# stays open. Ports: game 25565-25600, RCON 35565-35600, MultiPaper coordinator 35353.
PUB=$(ip route show default | awk '{print $5; exit}')
for ports in 25565:25600 35565:35600 35353; do
  sudo iptables -C INPUT -i "$PUB" -p tcp --dport "$ports" -j DROP 2> /dev/null \
    || sudo iptables -A INPUT -i "$PUB" -p tcp --dport "$ports" -j DROP
done

echo "node ready: java $(java -version 2>&1 | head -1 | cut -d'"' -f2), node $(node -v), public iface $PUB firewalled"
