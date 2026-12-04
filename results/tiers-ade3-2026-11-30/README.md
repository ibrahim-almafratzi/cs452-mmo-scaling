# Player tiers on a 40-core VM (2026-11-30)

The same player tiers as the laptop test, on a bigger machine with the bots on their own
cores. These are the tier results used in the final presentation.

## Setup

- **Machine:** one Ubuntu VM (KVM) with 40 virtual cores (Xeon Gold 6230) and 39 GB of RAM.
- **Cores:** game servers on 0-15, bots on 16-31 (`taskset`). It's a VM, so these are
  virtual cores; CPU steal never went above 0.05%.
- **Bots:** 5 per Node process. A first round with 50 per process was thrown away: that one
  process was 80-95% busy, so the bots, not the server, could have been the limit.
  `monitor.csv` shows the busiest bot process stayed below 45% in the runs kept here.
- **Software:** the same server versions as everywhere else (`setup/download.sh`).

Differences from the scripts in this repo, needed on that shared machine:

- Every server listened on `127.0.0.1` only.
- MultiPaper's own proxy listens on every network address, so MultiPaper used Velocity with
  ShardRouter instead, like the shards setup (bots split evenly with `--shards 2`).
- Paper got 8 GB of heap in the capacity tests (`HEAP=8G`) and 1.5 GB in the tier tests.

## Test 1: same number of bots, every setup (`tiers/`)

`tools/tier-test.sh 50 75`, three times (`rep1`-`rep3`). Median tick time once all 50 bots
were in, average of the three runs (full table with ranges in `tiers/summary.txt`):

| Setup | Tier 1 (AFK) | Tier 2 (walking) | Tier 3 (exploring) |
|---|---|---|---|
| Paper | 5.1 ms | 11.2 ms | 22.1 ms |
| Folia | 5.7 ms | 14.2 ms | 25.5 ms |
| MultiPaper, 2 servers | 5.5 ms | 14.6 ms | 23.6 ms |
| Shards, 2 copies | 4.4 ms | 9.9 ms | 24.6 ms |

![Tick time per tier](tiers.png)

- On Paper, walking took 2.2× as long per tick as standing still, and exploring 4.3×.
  Every setup shows the same order.
- Tier 3 keeps getting slower during the run (in all 12 runs) as bots load new land, so its
  number depends on how long the test lasts.
- MultiPaper crashed once: tier 3, run 2, about 50 s after all bots had joined
  (`NullPointerException` in its chunk code, see `multipaper-crash/`). The windows before the
  crash are still counted. It finished all three tier 2 runs, which crashed every time on the
  laptop, but that test also used a different proxy and more bot processes.
- Folia had a single overworld region in all 9 of its runs.
- With 2 servers on one machine, MultiPaper and shards don't show scaling across machines.

## Test 2: how many of each tier one Paper server holds (`ramp/`)

`tools/ramp-test.sh <tier> 500`, three times per tier: add 2 bots per second until lag.
Counted in groups of 25 (`ramp/summary.txt`):

| Tier | Players before lag (runs 1, 2, 3) |
|---|---|
| 1, standing still | 324, 299, 299 |
| 2, walking | 249, 174, 249 |
| 3, exploring | 124, 124, 99 |

- One server held about 2.4-3× as many standing players as explorers.
- Walking varied a lot between runs. In run 3 the median went over 50 ms in the 200-224
  group, came back under, and stayed under until 249.
- In tier 1, run 1 the busiest bot process went over 80% before the server lagged, so that
  run is less certain; runs 2 and 3 stayed at or below 34%.
- Tier 1, run 3 logged 162 bot errors, all after the server was already lagging (bots timed
  out). The server did not crash.

## Files

- `tiers/rep*/<setup>-tier<n>/*.csv`, `ramp/rep*/tier<n>/paper.csv`: TickLogger output.
- `monitor.csv`, `monitor-round1.csv`: CPU and memory every 5 s (`tools/monitor.py`; these
  older files also have an `other_cores_pct` column). Round 1 includes the discarded runs.
- `run_all.log`: the order the runs happened in.
