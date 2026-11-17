package cs452.ticklogger;

import com.destroystokyo.paper.event.server.ServerTickEndEvent;
import java.io.BufferedWriter;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import org.bukkit.Bukkit;
import org.bukkit.event.EventHandler;
import org.bukkit.event.Listener;
import org.bukkit.plugin.java.JavaPlugin;

/**
 * Logs tick times to a CSV in plugins/TickLogger/.
 *
 * Paper and MultiPaper have one main tick: every tick becomes one row of ticks-*.csv
 * (time_ms, tick, mspt, players).
 *
 * Folia ticks each region of the map separately and fires no tick event, so every 5 s it
 * writes one row per region to regions-*.csv with that region's stats for the last 5 s
 * (see FoliaRegions).
 */
public final class TickLogger extends JavaPlugin implements Listener {
  private BufferedWriter out;
  private FoliaRegions folia;

  static boolean isFolia() {
    try {
      Class.forName("io.papermc.paper.threadedregions.RegionizedServer");
      return true;
    } catch (ClassNotFoundException e) {
      return false;
    }
  }

  @Override
  public void onEnable() {
    try {
      Path dir = getDataFolder().toPath();
      Files.createDirectories(dir);
      String stamp = String.valueOf(System.currentTimeMillis());
      if (isFolia()) {
        out = Files.newBufferedWriter(dir.resolve("regions-" + stamp + ".csv"));
        out.write(FoliaRegions.HEADER + "\n");
        folia = new FoliaRegions(out);
        Bukkit.getGlobalRegionScheduler().runAtFixedRate(this, t -> folia.log(), 100, 100);
      } else {
        out = Files.newBufferedWriter(dir.resolve("ticks-" + stamp + ".csv"));
        out.write("time_ms,tick,mspt,players\n");
        Bukkit.getPluginManager().registerEvents(this, this);
      }
      getLogger().info("Logging tick times to " + dir.toAbsolutePath());
    } catch (IOException e) {
      throw new RuntimeException("TickLogger could not open its CSV", e);
    }
  }

  @EventHandler
  public void onTickEnd(ServerTickEndEvent e) {
    try {
      out.write(System.currentTimeMillis() + "," + e.getTickNumber() + ","
          + String.format("%.3f", e.getTickDuration()) + ","
          + Bukkit.getOnlinePlayers().size() + "\n");
      if (e.getTickNumber() % 20 == 0) out.flush();
    } catch (IOException ex) {
      getLogger().warning("TickLogger write failed: " + ex.getMessage());
    }
  }

  @Override
  public void onDisable() {
    try {
      if (out != null) out.close();
    } catch (IOException ignored) {
      // closing on shutdown; nothing more to do
    }
  }
}
