package cs452.shardrouter;

import com.google.inject.Inject;
import com.velocitypowered.api.event.Subscribe;
import com.velocitypowered.api.event.player.PlayerChooseInitialServerEvent;
import com.velocitypowered.api.event.proxy.ProxyInitializeEvent;
import com.velocitypowered.api.plugin.Plugin;
import com.velocitypowered.api.plugin.annotation.DataDirectory;
import com.velocitypowered.api.proxy.Player;
import com.velocitypowered.api.proxy.ProxyServer;
import com.velocitypowered.api.proxy.server.RegisteredServer;
import com.velocitypowered.api.proxy.server.ServerInfo;
import java.io.IOException;
import java.net.InetSocketAddress;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Optional;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.TimeUnit;
import org.slf4j.Logger;

/**
 * Routes joining players to shards (independent Paper servers).
 *
 * The shard list lives in plugins/shardrouter/shards.txt, one "name host:port" per line,
 * re-read every 2 s, so an autoscaler adds or removes shards by rewriting that file.
 *
 * - Static sharding: a player whose join address starts with a shard's name
 *   (e.g. "shard2.cs452") always goes to that shard, like picking a world.
 * - Dynamic sharding: everyone else goes to the shard with the fewest players.
 * - A shard removed from the file is drained: its players move to the emptiest remaining
 *   shard, then it is unregistered.
 */
@Plugin(id = "shardrouter", name = "ShardRouter", version = "1.0")
public final class ShardRouter {
  private final ProxyServer proxy;
  private final Logger log;
  private final Path shardsFile;
  /** Shards currently accepting players, by name. */
  private final Map<String, RegisteredServer> active = new ConcurrentHashMap<>();

  @Inject
  public ShardRouter(ProxyServer proxy, Logger log, @DataDirectory Path dataDir) {
    this.proxy = proxy;
    this.log = log;
    this.shardsFile = dataDir.resolve("shards.txt");
  }

  @Subscribe
  public void onInit(ProxyInitializeEvent e) {
    reload();
    proxy.getScheduler().buildTask(this, this::reload).repeat(2, TimeUnit.SECONDS).schedule();
  }

  @Subscribe
  public void onChooseServer(PlayerChooseInitialServerEvent e) {
    Optional<RegisteredServer> target = staticShard(e.getPlayer()).or(this::emptiest);
    target.ifPresentOrElse(e::setInitialServer,
        () -> log.warn("No shard available for {}", e.getPlayer().getUsername()));
  }

  private Optional<RegisteredServer> staticShard(Player p) {
    return p.getVirtualHost()
        .map(addr -> addr.getHostString().toLowerCase().split("\\.")[0])
        .map(active::get);
  }

  private Optional<RegisteredServer> emptiest() {
    return active.values().stream()
        .min(Comparator.comparingInt(s -> s.getPlayersConnected().size()));
  }

  private synchronized void reload() {
    Map<String, InetSocketAddress> wanted = new LinkedHashMap<>();
    try {
      if (Files.exists(shardsFile)) {
        for (String line : Files.readAllLines(shardsFile)) {
          String[] parts = line.trim().split("\\s+");
          if (parts.length != 2 || parts[0].startsWith("#")) continue;
          String[] hp = parts[1].split(":");
          wanted.put(parts[0], InetSocketAddress.createUnresolved(hp[0], Integer.parseInt(hp[1])));
        }
      }
    } catch (IOException | RuntimeException ex) {
      log.warn("Could not read {}: {}", shardsFile, ex.getMessage());
      return;
    }

    wanted.forEach((name, addr) -> {
      if (!active.containsKey(name)) {
        active.put(name, proxy.registerServer(new ServerInfo(name, addr)));
        log.info("Shard added: {} {}", name, addr);
      }
    });

    for (String name : active.keySet().toArray(new String[0])) {
      if (!wanted.containsKey(name)) drain(active.remove(name));
    }
  }

  /**
   * Spreads a removed shard's players over the remaining shards (each to whichever is
   * emptiest at that moment, counting the moves already sent), then unregisters it.
   */
  private void drain(RegisteredServer gone) {
    log.info("Shard removed: {} ({} players to move)",
        gone.getServerInfo().getName(), gone.getPlayersConnected().size());
    Map<RegisteredServer, Integer> load = new LinkedHashMap<>();
    active.values().forEach(s -> load.put(s, s.getPlayersConnected().size()));
    for (Player p : gone.getPlayersConnected()) {
      load.entrySet().stream().min(Map.Entry.comparingByValue()).ifPresent(to -> {
        p.createConnectionRequest(to.getKey()).fireAndForget();
        to.setValue(to.getValue() + 1);
      });
    }
    proxy.getScheduler().buildTask(this, () -> proxy.unregisterServer(gone.getServerInfo()))
        .delay(10, TimeUnit.SECONDS).schedule();
  }
}
