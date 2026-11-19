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

## What we found so far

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

1. **Copies scale almost for free.** Two computers held almost twice as many players. But players in different copies can't see each other.
2. **A shared world costs more.** Two computers only gave 1.5 times as many players, because the computers spend effort keeping each other up to date. But everyone stays together.
3. **Folia only helps when players are far apart.** Our fake players were all in one area, so Folia did all the work with one cook, plus extra overhead.
4. **Crowding only matters beyond what players can see.** Packing players into 16 blocks or 128 blocks made no difference, because they could all see each other either way (players see about 160 blocks).

These are early numbers from older computers. The final tests will use faster ones.

The full write-ups are in [docs/](docs/): the [proposal](docs/proposal.docx) and the [midterm report](docs/midterm-report.docx).

### Player tiers (first test, on a laptop)

Real players don't all cost the server the same, so bots now come in three tiers:

- **Tier 1, AFK:** joins and stands still.
- **Tier 2, explored chunks:** walks around an area the server has already loaded (flat world).
- **Tier 3, unexplored chunks:** each bot picks its own direction and keeps walking into brand-new land (flat world).

We ran 50 bots of one tier at a time on every setup, held them for 75 seconds, and did the
whole thing several times. This was on one laptop (servers and bots sharing 6 CPU cores),
so only compare these numbers with each other, not with the CloudLab ones.

![Tick time per tier](results/tiers-laptop-2026-11-19/tiers.png)

| Setup | Tier 1 | Tier 2 | Tier 3 |
|---|---|---|---|
| Paper | 5.0 ms | 11.0 ms | 18.6 ms |
| Folia | 5.8 ms | 16.1 ms | 22.6 ms |
| MultiPaper, 2 servers | 7.8 ms | **crashed every time** | 10.6 ms (but hitches up to 205 ms) |
| Shards, 2 copies | 5.4 ms | 10.9 ms | 14.0 ms |

(Median tick time, average of 3 repeats that agreed closely. Lower is better; 50 ms is the lag line.)

What this means:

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
| [bots/](bots/) | The fake players. `wander.js` makes bots join and act like one tier (`--tier 1`, `2` or `3`). `swarm.js` runs hundreds of them by splitting them into groups of 50, because one group can only use one CPU core. |
| [plugins/](plugins/) | Gadgets that run inside the servers. **TickLogger** is the stopwatch. **ShardRouter** is the doorman for the copies setup: it decides which copy each player goes to, and can add or remove copies while people play without kicking anyone. Ready-to-use versions are in `plugins/dist/`. |
| [tools/](tools/) | Things you run from your laptop. `cloudlab.sh` starts a setup across several CloudLab computers. `push.sh` copies the code to them. `compare.py` compares setups and draws the plot. `tier-test.sh` runs every tier on every setup in a row, and `tier-summary.py` combines repeated runs. `rcon.py` sends a command to a running server. `wowah.py` downloads the WoW player data. |
| [results/](results/) | The measurements (one stopwatch file per server) and the plots. |
| [docs/](docs/) | The proposal and the midterm report. |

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
- Bots got kicked for joining too fast from one address, got stuck in water, and got kicked for "flying" when they jumped. Fixed with server settings and a flat world.
- **Folia ignores remote commands**, so the stopwatch reads Folia's own per-region reports instead. When there are several servers or regions, we always count the **slowest** one, because that's where players feel the lag.
- **On Windows, servers running in the background could crash** in their console code (they have no console window). The scripts now switch that code off.
- **An unplugged laptop gives slower, noisier results**, because Windows slows the CPU down on battery.

## Next steps

### Player tiers

The three tiers work and have been tried on every setup on a laptop (see results above).
Why each one costs the server what it does:

| Tier | What the bot does | Why it costs the server |
|---|---|---|
| **Tier 1: AFK** | Joins and stands still. | Almost nothing: the server only keeps the connection and the area around the player. |
| **Tier 2: walks in explored chunks** | Walks around inside an area that is already loaded (flat world). | The server has to track the movement and tell nearby players, but never loads new parts of the map. |
| **Tier 3: walks off into new chunks** | Each bot picks its own direction and keeps walking into unexplored land (flat world). | The server has to create, load, save and send brand new map pieces all the time. Bots also end up far apart from each other. |

Still to do:

1. ~~Add a `--tier 1|2|3` option to the bots.~~ Done.
2. Rerun the tier test on CloudLab, with bots on their own computer, and find how many players of each tier one server can hold before lagging.
3. Let bots **start** in different places (not all at spawn), so Folia and MultiPaper get a fair chance to split the map.
4. Use the WoW data to pick a realistic mix (for example, a player standing in a city for a long time is tier 1 or 2, a player moving between zones is tier 3), and run that mix on all four setups.
5. Teach the autoscaler (below) to count load by tier, not just by number of players.
6. Find out whether MultiPaper's crashes also happen on Linux (CloudLab), or only on the laptop.

### Everything else

- **Rerun on faster computers** (`r6615`) with 2, 3 and 4 game computers, to see how each trick keeps scaling.
- **Autoscaler:** a script that opens a new copy when the others are full, and closes one when it's quiet. It only has to start or stop a server and edit the doorman's list (`shards.txt`).
- **Replay real WoW players:** bots log in and out when real WoW players did, and go where they went. The WoW zones go far apart in the Minecraft world, so they don't all see each other.
- **Failure test:** turn off a computer in the middle of a busy game and count how many players are affected and how long recovery takes.

## Credits

- Player data: WoW Avatar History, Y.-T. Lee, K.-T. Chen, Y.-M. Cheng and C.-L. Lei, ACM MMSys 2011 (2008 part, copy hosted by the [Ibis project](https://ibis-project.org)).
- Servers: [Paper, Folia and Velocity](https://papermc.io), [MultiPaper](https://github.com/MultiPaper/MultiPaper). Bots: [Mineflayer](https://github.com/PrismarineJS/mineflayer).
- Computers: [CloudLab](https://www.cloudlab.us).
