"""Checks that the bots are not the bottleneck (Linux only, reads /proc).

Every 5 s it writes one CSV row: how busy the server cores and the bot cores are (%), the
busiest single bot process (% of one core), CPU steal (time a virtual machine waited for
the real CPU) and free memory. If the busiest bot process stays near 100%, the bots were
too slow and the run measured them, not the server: give each process fewer bots.

Usage: python3 tools/monitor.py <out.csv> --server-cpus 0-15 --bot-cpus 16-31 [--min-free-gb 8]
With --min-free-gb it stops the tests started from the same shell session when free memory
drops below that, so a shared machine never runs out. Stop it with Ctrl+C or kill.
"""
import argparse
import os
import signal
import sys
import time


def cpu_list(text):
    """"0-3,8" -> [0, 1, 2, 3, 8]"""
    out = []
    for part in text.split(","):
        lo, _, hi = part.partition("-")
        out += range(int(lo), int(hi or lo) + 1)
    return out


def cpu_times():
    """cpu number -> (total, idle, steal) jiffies"""
    times = {}
    for line in open("/proc/stat"):
        if line.startswith("cpu") and line[3].isdigit():
            f = line.split()
            v = list(map(int, f[1:9]))
            times[int(f[0][3:])] = (sum(v), v[3] + v[4], v[7])
    return times


def bot_processes(session):
    """pid -> CPU seconds used so far, for wander.js processes in this shell session"""
    hz = os.sysconf("SC_CLK_TCK")
    found = {}
    for pid in filter(str.isdigit, os.listdir("/proc")):
        try:
            if os.getsid(int(pid)) != session or "wander.js" not in open(f"/proc/{pid}/cmdline").read():
                continue
            stat = open(f"/proc/{pid}/stat").read().rsplit(")", 1)[1].split()
            found[int(pid)] = (int(stat[11]) + int(stat[12])) / hz
        except (OSError, IndexError):
            pass
    return found


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("out")
    ap.add_argument("--server-cpus", required=True)
    ap.add_argument("--bot-cpus", required=True)
    ap.add_argument("--min-free-gb", type=float)
    a = ap.parse_args()
    server, bots = cpu_list(a.server_cpus), cpu_list(a.bot_cpus)
    session = os.getsid(0)

    def busy(before, after, cpus):
        total = sum(after[c][0] - before[c][0] for c in cpus) or 1
        idle = sum(after[c][1] - before[c][1] for c in cpus)
        return 100 * (total - idle) / total

    out = open(a.out, "a", buffering=1)
    if out.tell() == 0:
        out.write("time_ms,server_cores_pct,bot_cores_pct,busiest_bot_process_pct,steal_pct,free_mem_gb\n")
    before, procs, t0 = cpu_times(), bot_processes(session), time.time()
    while True:
        time.sleep(5)
        after, now, t1 = cpu_times(), bot_processes(session), time.time()
        busiest = max((100 * (cpu - procs.get(pid, cpu)) / (t1 - t0) for pid, cpu in now.items()), default=0)
        total = sum(after[c][0] - before[c][0] for c in after) or 1
        steal = 100 * sum(after[c][2] - before[c][2] for c in after) / total
        free = next(int(l.split()[1]) for l in open("/proc/meminfo") if l.startswith("MemAvailable")) / 1048576
        out.write(f"{int(t1 * 1000)},{busy(before, after, server):.1f},{busy(before, after, bots):.1f},"
                  f"{busiest:.0f},{steal:.2f},{free:.1f}\n")
        if a.min_free_gb and free < a.min_free_gb:
            out.write("LOW MEMORY: stopping the tests\n")
            os.killpg(session, signal.SIGTERM)  # the whole session, this monitor included
            sys.exit(1)
        before, procs, t0 = after, now, t1


if __name__ == "__main__":
    main()
