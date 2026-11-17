package cs452.ticklogger;

import io.papermc.paper.threadedregions.ThreadedRegionizer.ThreadedRegion;
import io.papermc.paper.threadedregions.TickData.SegmentedAverage;
import io.papermc.paper.threadedregions.TickData.TickReportData;
import io.papermc.paper.threadedregions.TickRegions.TickRegionData;
import io.papermc.paper.threadedregions.TickRegions.TickRegionSectionData;
import java.io.BufferedWriter;
import java.io.IOException;
import java.util.ArrayList;
import java.util.List;
import org.bukkit.Bukkit;
import org.bukkit.World;
import org.bukkit.craftbukkit.v1_20_R1.CraftWorld;

/**
 * Folia only (uses Folia internals, so this class is loaded only on Folia). Reads the
 * 5-second tick report Folia keeps for every region, the same numbers its /tps shows.
 * Times are reported in nanoseconds and written in milliseconds.
 */
final class FoliaRegions {
  static final String HEADER =
      "time_ms,world,region,chunks,ticks,mspt_avg,mspt_median,mspt_max,mspt_worst1pct,tps_avg,utilisation,players";
  private final BufferedWriter out;

  FoliaRegions(BufferedWriter out) {
    this.out = out;
  }

  void log() {
    long now = System.nanoTime();
    long wall = System.currentTimeMillis();
    int players = Bukkit.getOnlinePlayers().size(); // whole server, not per region
    List<String> rows = new ArrayList<>();
    for (World w : Bukkit.getWorlds()) {
      ((CraftWorld) w).getHandle().regioniser.computeForAllRegions(
          (ThreadedRegion<TickRegionData, TickRegionSectionData> region) -> {
            TickReportData r = region.getData().getRegionSchedulingHandle().getTickReport5s(now);
            if (r == null || r.collectedTicks() == 0) return;
            SegmentedAverage t = r.timePerTickData();
            rows.add(wall + "," + w.getName() + "," + region.id + ","
                + region.getOwnedChunks().size() + "," + r.collectedTicks() + ","
                + ms(t.segmentAll().average()) + "," + ms(t.segmentAll().median()) + ","
                + ms(t.segmentAll().greatest()) + "," + ms(t.segment1PercentWorst().average()) + ","
                + String.format("%.2f", r.tpsData().segmentAll().average()) + ","
                + String.format("%.3f", r.utilisation()) + "," + players);
          });
    }
    try {
      for (String row : rows) out.write(row + "\n");
      out.flush();
    } catch (IOException e) {
      Bukkit.getLogger().warning("TickLogger write failed: " + e.getMessage());
    }
  }

  private static String ms(double nanos) {
    return String.format("%.3f", nanos / 1e6);
  }
}
