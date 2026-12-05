# How Do Big Online Games Handle So Many Players?

A CS452 Datacenter Computing project (University of Cyprus) by **Ibrahim Al-Mafraji** and **Kimonas Papaevripides**.

## The question

Online games like World of Warcraft have thousands of players at the same time. One computer
can't handle that many, so games use tricks to spread players over many computers.
**Which trick works best, and what does each one cost?**

We can't test real games (their code is secret, and flooding them with fake players would be
unfair to real players). But Minecraft has free server programs that copy each trick. So we
run them ourselves, fill them with fake players, and measure when they start to lag.

## The four tricks

Imagine a restaurant. Players are customers, and a computer is a kitchen.

| Trick | Restaurant version | Real games that do this | Minecraft program |
|---|---|---|---|
| One server | One kitchen, one cook. Gets slow when busy. | None (it's our starting point) | Paper |
| One server, many threads | One kitchen, several cooks, each covering one area. Only helps if customers sit in different areas. | | Folia |
| One shared world | One big dining room run by several kitchens that keep calling each other. Everyone eats together. | EVE Online, Albion Online | MultiPaper |
| Copies (shards) | Several identical restaurants. Easy to add more, but friends in different ones never meet. | WoW, Final Fantasy XIV, Guild Wars 2 | Paper copies behind Velocity |

## What we found

We used 3 identical computers on [CloudLab](https://www.cloudlab.us): one or two ran the game,
one ran only fake players. Fake players joined 2 per second until the game lagged.

A game updates its world 20 times a second, so each update (a **tick**) must take less than
**50 ms**. More than that = lag.

| Setup | Computers | Players before lag |
|---|---|---|
| One server (Paper) | 1 | about 200 |
| One server, many threads (Folia) | 1 | about 150 |
| One shared world (MultiPaper) | 2 | about 300 |
| Copies (shards) | 2 | about 375 |

![Tick time as players join](results/cloudlab-c6320-2026-11-05/capacity_compare.png)

What this means:

1. **Copies scaled best.** Two computers held almost twice as many players (1.9×). But players in different copies can't see each other.
2. **A shared world gained less.** Two computers gave 1.5 times as many players. Keeping one world in sync between them is the likely reason (we did not measure it). But everyone stays together.
3. **Folia only helps when players are far apart.** Our fake players were all in one area, so Folia did all the work with one cook, and was slower than Paper (probably its own overhead; we did not measure that).
4. **Crowding only matters beyond what players can see.** Packing players into 16 blocks or 128 blocks made no difference, because they could all see each other either way (players see about 160 blocks).

Each setup ran once on older computers, so small gaps (like shards vs MultiPaper) could be
noise. Under a stricter lag rule (fewer than 5% of ticks over 50 ms) the two were only 25
players apart.

The write-ups are in [docs/](docs/): the [proposal](docs/proposal.docx), the
[midterm report](docs/midterm-report.docx) and the [final presentation](docs/final-presentation.pptx).

### Player tiers

Real players don't all cost the server the same, so bots now come in three tiers:

- **Tier 1, AFK:** joins and stands still.
- **Tier 2, explored chunks:** walks around an area the server has already loaded (flat world).
- **Tier 3, unexplored chunks:** each bot picks its own direction and keeps walking into brand-new land (flat world).

We ran 50 bots of one tier at a time on every setup, held them for 75 seconds, and did the
whole thing three times. We also added bots of one tier to a single Paper server until it
lagged. The final numbers come from a 40-core VM with the bots on their own cores; full
details are in [results/tiers-ade3-2026-11-30/](results/tiers-ade3-2026-11-30/).

![Tick time per tier](results/tiers-ade3-2026-11-30/tiers.png)

| Setup | Tier 1 | Tier 2 | Tier 3 |
|---|---|---|---|
| Paper | 5.1 ms | 11.2 ms | 22.1 ms |
| Folia | 5.7 ms | 14.2 ms | 25.5 ms |
| MultiPaper, 2 servers | 5.5 ms | 14.6 ms | 23.6 ms |
| Shards, 2 copies | 4.4 ms | 9.9 ms | 24.6 ms |

(Median tick time, average of 3 runs. Lower is better; 50 ms is the lag line.)

| Tier | Players one Paper server held before lag (3 runs) |
|---|---|
| 1, AFK | 300-325 |
| 2, walking | 175-250 |
| 3, exploring | 100-125 |

What this means:

1. **What players do matters, not just how many there are.** On one Paper server, walking took 2.2× as long per tick as standing still, and exploring 4.3×. One server held about 2.4-3× as many AFK players as explorers.
2. **Every setup shows the same order**, and with 50 bots the differences between setups are small. MultiPaper and shards ran both servers on the same VM here, so this test does not show scaling across machines.
3. **MultiPaper also crashed on Linux**, in 1 of 3 tier-3 runs (an error in its chunk code). It finished all three tier-2 runs.
4. **Folia kept a single region** in every run (see below).

#### The first tier test, on a laptop

Before that, we ran the same test on one laptop (servers and bots sharing 6 CPU cores), with
50 bots in one bot process. That process was probably close to its limit too (see "Things
we learned"), so treat these numbers as a first look, and only compare them with each other.

![Tick time per tier, laptop](results/tiers-laptop-2026-11-19/tiers.png)

| Setup | Tier 1 | Tier 2 | Tier 3 |
|---|---|---|---|
| Paper | 5.0 ms | 11.0 ms | 18.6 ms |
| Folia | 5.8 ms | 16.1 ms | 22.6 ms |
| MultiPaper, 2 servers | 7.8 ms | **crashed every time** | 10.6 ms (but hitches up to 205 ms) |
| Shards, 2 copies | 5.4 ms | 10.9 ms | 14.0 ms |

(Median tick time, average of 3 repeats that agreed closely. Lower is better; 50 ms is the lag line.)

On the laptop:

1. **The tiers really do cost different amounts.** On a single server, walking around costs about twice as much as standing still, and exploring new land about three and a half times as much. Counting players is not enough; what they do matters.
2. **Exploring hurts one server the most.** Splitting the same 50 explorers over two copies or two MultiPaper servers kept the median well below a single server's.
3. **MultiPaper broke when players moved around a shared area.** In every tier-2 run (4 out of 4), and in one of the tier-3 runs, one of its two servers crashed with an error in the part that passes map pieces between servers ("Missing chunkholder", "ProtoChunkExtension cannot be cast"), and its players were kicked. Copies never had this problem. Excerpts are in [results/tiers-laptop-2026-11-19/multipaper-crashes/](results/tiers-laptop-2026-11-19/multipaper-crashes/).
4. **Folia still did all the work on one thread, even with tier 3.** In a 5-minute run the bots got about 1,300 blocks apart, but Folia kept one region the whole time. Every bot started at the same spawn and left a trail of loaded land behind it, so all the trails stay connected. To test Folia fairly, bots must *start* in different places.

One extra repeat ran while the laptop was unplugged. On battery, Windows slows the CPU down,
so its numbers are higher and noisier. It is kept in `on-battery-rep3/` but left out of the
averages; it was redone plugged in as `rep3/`.

## How a test works

```
 YOUR LAPTOP (control room)
 writes code, sends commands, collects results, makes plots
        │
        ▼
 CLOUDLAB (3 identical computers on a private network)
 ┌────────────────┐   ┌────────────────┐   ┌────────────────┐
 │ computer 1     │   │ computer 2     │   │ computer 3     │
 │ game server    │   │ 2nd game server│   │ fake players   │
 │ (+ front door) │   │ (2-computer    │   │ only           │
 │                │   │  tests only)   │   │                │
 └────────────────┘   └────────────────┘   └────────────────┘
          ▲                                        │
          └──────── fake players connect here ─────┘
```

1. Start a fresh world for the setup we're testing.
2. Fake players (**bots**) join, 2 every second.
3. A **stopwatch** inside the game server writes down how long every tick takes, and how many players are online.
4. When it's badly lagging, stop everything and copy the stopwatch files to the laptop.
5. Find the number of players where ticks went over 50 ms.

**Bots** are small programs that talk to the server exactly like the real game does. The
server can't tell them apart from real people, so it does all the real work for them. They
don't need Minecraft accounts (the servers run in "offline mode"). Right now they just walk
around randomly.

Bots always run on their own computer. That way, if the game lags, we know it's the server's
fault and not the bots'.

## What's in each folder

| Folder | What's inside |
|---|---|
| [setup/](setup/) | Getting ready. `download.sh` downloads the 5 server programs (always the exact same versions). `node-setup.sh` prepares a CloudLab computer and blocks strangers from joining. |
| [run/](run/) | Starting and stopping. **`start.sh`** starts a whole setup with one command, **`stop.sh`** saves and stops it. The rest are helpers `start.sh` uses. `common.sh` holds the rules every server follows (flat world, same seed, no accounts needed). |
| [bots/](bots/) | The fake players. `wander.js` makes bots join and act like one tier (`--tier 1`, `2` or `3`). `swarm.js` runs hundreds of them by splitting them into groups (50 by default, 5 in the tier test), because one group can only use one CPU core. |
| [plugins/](plugins/) | Gadgets that run inside the servers. **TickLogger** is the stopwatch. **ShardRouter** is the doorman for the copies setup: it decides which copy each player goes to, and can add or remove copies while people play without kicking anyone. Ready-to-use versions are in `plugins/dist/`. |
| [tools/](tools/) | Things you run from your laptop. `cloudlab.sh` starts a setup across several CloudLab computers. `push.sh` copies the code to them. `compare.py` compares setups and draws the plot. `tier-test.sh` runs every tier on every setup in a row, and `tier-summary.py` combines repeated runs. `ramp-test.sh` finds how many players of one tier a Paper server holds. `monitor.py` (Linux) records CPU use, to check that the bots were not the bottleneck. `rcon.py` sends a command to a running server. `wowah.py` downloads the WoW player data. |
| [results/](results/) | The measurements (one stopwatch file per server) and the plots. |
| [docs/](docs/) | The proposal, the midterm report and the final presentation. |

These folders get created when you run things and are not saved in the code:
`jars/` (downloaded servers), `servers/` (worlds), `logs/` (what each program printed),
`data/` (WoW data).

**Downloads:** the exact server programs we tested with and the WoW data are also attached
to the [v0.1-midterm release](https://github.com/ibrahim-almafratzi/cs452-mmo-scaling/releases/tag/v0.1-midterm),
as a backup. You don't need to grab them by hand: `setup/download.sh` and `tools/wowah.py`
download from the official sites and fall back to these copies if a site is gone.

## Try it on your own computer

You need Java 17, Node.js 18 or newer, Python 3 and a Bash terminal (Git Bash on Windows).
Starting a server means you accept Mojang's EULA (https://aka.ms/MinecraftEULA), which is why
the commands say `EULA=true`.

```bash
./setup/download.sh                      # download the servers (once)
(cd bots && npm install)                 # install the bot library (once)

EULA=true ./run/start.sh paper           # or: folia, "multipaper 2", "shards 3"
node bots/swarm.js --count 100           # send in 100 bots
./run/stop.sh                            # stop everything
```

The stopwatch files appear in `servers/<name>/plugins/TickLogger/`. To compare runs:

```bash
python tools/compare.py --out plot.png "Paper=servers/paper/plugins/TickLogger/ticks-123.csv"
```

To run the player-tier test (all tiers on all setups, then a summary). Keep the laptop
plugged in, or Windows slows the CPU down:

```bash
EULA=true HEAP=1536M ./tools/tier-test.sh 50 75 results/my-tiers/rep1   # 50 bots, 75 seconds each
python tools/tier-summary.py results/my-tiers --out results/my-tiers/tiers.png
EULA=true HEAP=8G ./tools/ramp-test.sh 3 500                            # tier 3 bots on Paper until lag
```

On a Linux machine with many cores, keep the servers and bots apart and watch the bots:

```bash
python3 tools/monitor.py results/my-tiers/cpu.csv --server-cpus 0-15 --bot-cpus 16-31 &
SERVER_CPUS=0-15 BOT_CPUS=16-31 EULA=true ./tools/tier-test.sh 50 75 results/my-tiers/rep1
```

Your laptop is fine for trying things out, but not for real numbers: the bots and the server
fight over the same CPU.

## Run it on CloudLab

1. Start an experiment with the `small-lan` profile, 3 nodes of the same type (we plan to use `r6615`), Ubuntu 22.04.
2. From your laptop, copy the code over and prepare each node:
   ```bash
   ./tools/push.sh user@node1 user@node2 user@node3
   ssh user@node1 'cd ~/mmo && ./setup/node-setup.sh'      # repeat for each node
   ```
3. Start a setup:
   - one server: `ssh user@node1 'cd ~/mmo && EULA=true HEAP=16G ./run/start.sh paper'`
   - two computers: `EULA=true ./tools/cloudlab.sh shards user@node1:10.10.1.1 user@node2:10.10.1.2` (or `multipaper`)
4. Send bots from the third node to the first one:
   ```bash
   ssh user@node3 'cd ~/mmo && node bots/swarm.js --host 10.10.1.1 --count 600 --join-delay 500 --spread 128'
   ```
   For copies, add `--shards 2` so each bot picks a fixed copy.
5. Stop with `./run/stop.sh` on each node, then copy the files from `servers/*/plugins/TickLogger/` to your laptop.

## Things we learned the hard way

- **MultiPaper froze** when many players joined at once. Each computer owns part of the map, and two computers waited on each other forever over the spawn area. Fix (built into the scripts): everyone spawns on exactly one spot, and a few bots join slowly first.
- **The first big test "failed" at 190 players**, but it was the bot program that was overloaded, not the server. That's why `swarm.js` splits bots into groups.
- **Moving bots cost the bot program much more.** 50 walking bots kept one bot process 80-95% busy, so the tier test now puts 5 in each. Always check the busiest bot process (`tools/monitor.py`).
- Bots got kicked for joining too fast from one address, got stuck in water, and got kicked for "flying" when they jumped. Fixed with server settings and a flat world.
- **Folia ignores remote commands**, so the stopwatch reads Folia's own per-region reports instead. When there are several servers or regions, we always count the **slowest** one, because that's where players feel the lag.
- **On Windows, servers running in the background could crash** in their console code (they have no console window). The scripts now switch that code off.
- **An unplugged laptop gives slower, noisier results**, because Windows slows the CPU down on battery.

## Next steps

### Player tiers

The three tiers work and have been tested on every setup (see results above).
Why each one costs the server what it does:

| Tier | What the bot does | Why it costs the server |
|---|---|---|
| **Tier 1: AFK** | Joins and stands still. | Almost nothing: the server only keeps the connection and the area around the player. |
| **Tier 2: walks in explored chunks** | Walks around inside an area that is already loaded (flat world). | The server has to track the movement and tell nearby players, but never loads new parts of the map. |
| **Tier 3: walks off into new chunks** | Each bot picks its own direction and keeps walking into unexplored land (flat world). | The server has to create, load, save and send brand new map pieces all the time. Bots also end up far apart from each other. |

Still to do:

1. ~~Add a `--tier 1|2|3` option to the bots.~~ Done.
2. ~~Find how many players of each tier one server can hold before lagging.~~ Done for Paper on one VM. Still to do: the other setups, and several computers.
3. Let bots **start** in different places (not all at spawn), so Folia and MultiPaper get a fair chance to split the map.
4. Use the WoW data to pick a realistic mix (for example, a player standing in a city for a long time is tier 1 or 2, a player moving between zones is tier 3), and run that mix on all four setups.
5. Teach the autoscaler (below) to count load by tier, not just by number of players.
6. ~~Find out whether MultiPaper's crashes also happen on Linux.~~ They do (1 of 3 tier-3 runs). Still to do: find what triggers them and report it to the MultiPaper developers.

### Everything else

- **Rerun on faster computers** (`r6615`) with 1, 2, 4 and 8 game computers, several times each, to see how each trick keeps scaling.
- **Autoscaler:** a script that opens a new copy when the others are full, and closes one when it's quiet. It only has to start or stop a server and edit the doorman's list (`shards.txt`).
- **Replay real WoW players:** bots log in and out when real WoW players did, and go where they went. The WoW zones go far apart in the Minecraft world, so they don't all see each other.
- **Failure test:** turn off a computer in the middle of a busy game and count how many players are affected and how long recovery takes.

## Credits

- Player data: WoW Avatar History, Y.-T. Lee, K.-T. Chen, Y.-M. Cheng and C.-L. Lei, ACM MMSys 2011 (2008 part, copy hosted by the [Ibis project](https://ibis-project.org)).
- Servers: [Paper, Folia and Velocity](https://papermc.io), [MultiPaper](https://github.com/MultiPaper/MultiPaper). Bots: [Mineflayer](https://github.com/PrismarineJS/mineflayer).
- Computers: [CloudLab](https://www.cloudlab.us).

## License

MIT, see [LICENSE](LICENSE).
