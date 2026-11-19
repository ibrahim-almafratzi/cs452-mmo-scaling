# Shared settings for the run scripts. Sourced, not executed.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
JARS="$ROOT/jars"
SERVERS="$ROOT/servers"

SEED=452          # same world for every setup and every run
HEAP=${HEAP:-2G}  # per server; raise on CloudLab (e.g. HEAP=16G)
# Remote console, used by tools/rcon.py to read tick times. Port = game port + 10000.
# Block RCON ports from the internet on CloudLab.
RCON_PASSWORD=${RCON_PASSWORD:-cs452}

if [ "${EULA:-}" != "true" ]; then
  echo "Minecraft servers require accepting Mojang's EULA: https://aka.ms/MinecraftEULA"
  echo "If you accept it, run again with EULA=true, e.g.  EULA=true $0 $*"
  exit 1
fi

# Writes a minimal server.properties: offline mode (bots have no accounts), fixed seed,
# flat world (no water/trees for bots to get stuck in; same terrain every run),
# allow-flight so the anti-cheat does not kick bots for jumping around.
write_properties() { # write_properties <dir> <port>
  mkdir -p "$1"
  cat > "$1/server.properties" <<EOF
online-mode=false
server-port=$2
level-seed=$SEED
level-type=minecraft\:flat
generate-structures=false
allow-flight=true
allow-nether=false
spawn-protection=0
max-players=1000
view-distance=10
simulation-distance=10
enable-rcon=true
rcon.port=$(($2 + 10000))
rcon.password=$RCON_PASSWORD
broadcast-rcon-to-ops=false
motd=CS452 $(basename "$1")
EOF
  # All bots join from one IP, so turn off the per-IP join throttle. No End world (and
  # no Nether above): nobody goes there and their ticks would add noise.
  # Bukkit fills in every other setting with its defaults.
  printf 'settings:\n  connection-throttle: -1\n  allow-end: false\n' > "$1/bukkit.yml"
}

# Copies the tick-time logger into a server; it writes plugins/TickLogger/*.csv.
install_ticklogger() { # install_ticklogger <dir>
  mkdir -p "$1/plugins"
  cp "$ROOT/plugins/dist/ticklogger.jar" "$1/plugins/"
}

# terminal.jline=false: servers run in the background with no console, and on Windows the
# console library (jansi) can crash the whole server when it has none.
JAVA_OPTS="-Xms$HEAP -Xmx$HEAP -XX:+UseG1GC -Dcom.mojang.eula.agree=true -Dterminal.jline=false -Dterminal.ansi=false"
