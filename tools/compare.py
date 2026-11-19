"""Compares capacity runs of different setups on equal terms.

Every run is cut into 5-second windows (Folia already logs that way). For each window:
  players     = everyone online (summed over servers for multi-server setups)
  median      = median tick time; with several servers/regions, the worst one, since
                its players are the ones who lag
  worst1      = average of the slowest 1% of ticks, same rule
Windows are grouped by players (bins of --bin), and per setup:
  capacity    = top of the largest bin whose median stays at or under 50 ms (the server
                still keeps up 20 ticks/s), and
  smooth cap. = same, but for worst1 (no visible hitches either).

With --steady (for runs that hold a fixed number of bots instead of ramping up), it prints
one line per run instead: the median and worst1 over the windows where everyone had joined
(at least 95% of the run's most players), skipping the first 10 s of that.

Usage: python tools/compare.py --out plot.png "Paper=a/ticks-1.csv" "MultiPaper=b/ticks-1.csv,c/ticks-2.csv" "Folia=d/regions-1.csv"
       python tools/compare.py --steady "Paper tier 1=a.csv" "Paper tier 3=b.csv"
"""
import argparse
import csv
import statistics as st
from collections import defaultdict

WINDOW_MS = 5000


def windows_from_ticks(path):
    """Per-tick CSV -> {window_start: (players, median, worst1)}."""
    groups = defaultdict(list)
    with open(path) as f:
        for r in csv.DictReader(f):
            groups[int(r["time_ms"]) // WINDOW_MS].append((float(r["mspt"]), int(r["players"])))
    out = {}
    for w, ticks in groups.items():
        times = sorted(t for t, _ in ticks)
        if len(times) < 20:
            continue
        k = max(1, len(times) // 100)
        out[w] = (ticks[-1][1], st.median(times), st.mean(times[-k:]))
    return out


def windows_from_regions(path):
    """Folia region CSV -> same shape; worst overworld region per window."""
    out = {}
    with open(path) as f:
        for r in csv.DictReader(f):
            if r["world"] != "world":
                continue
            w = int(r["time_ms"]) // WINDOW_MS
            cur = (int(r["players"]), float(r["mspt_median"]), float(r["mspt_worst1pct"]))
            prev = out.get(w)
            out[w] = cur if prev is None else (cur[0], max(prev[1], cur[1]), max(prev[2], cur[2]))
    return out


def load(files):
    """Merges several servers' windows: players summed, tick times = worst server."""
    merged = {}
    for path in files:
        with open(path) as f:
            is_folia = "mspt_median" in f.readline()
        part = windows_from_regions(path) if is_folia else windows_from_ticks(path)
        for w, (p, med, w1) in part.items():
            if w in merged:
                p0, m0, w0 = merged[w]
                merged[w] = (p0 + p, max(m0, med), max(w0, w1))
            else:
                merged[w] = (p, med, w1)
    return merged


def summarise(win, bin_size, budget=50.0):
    bins = defaultdict(list)
    for p, med, w1 in win.values():
        if p > 0:
            bins[p // bin_size * bin_size].append((med, w1))
    rows, cap, smooth = [], None, None
    for b in sorted(bins):
        meds = [m for m, _ in bins[b]]
        w1s = [w for _, w in bins[b]]
        med, w1 = st.median(meds), st.median(w1s)
        rows.append((b, len(meds), med, w1))
        if med <= budget:
            cap = b + bin_size - 1
        if w1 <= budget:
            smooth = b + bin_size - 1
    return rows, cap, smooth


def steady(win):
    """(players, windows, median, worst1) once everyone has joined. A run cut short by a
    crash may have no such windows; then median and worst1 are None."""
    top = max(p for p, _, _ in win.values())
    full = [win[w] for w in sorted(win) if win[w][0] >= 0.95 * top]
    if len(full) > 4:
        full = full[2:]  # skip the first 10 s after the last join
    if not full:
        return top, 0, None, None
    return top, len(full), st.median(m for _, m, _ in full), st.median(w for _, _, w in full)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("runs", nargs="+", help='"Label=file1,file2"')
    ap.add_argument("--bin", type=int, default=25)
    ap.add_argument("--out", help="write a plot of median tick time vs players here")
    ap.add_argument("--steady", action="store_true", help="one line per fixed-size run")
    a = ap.parse_args()

    if a.steady:
        print(f"{'run':<28} {'players':>7} {'windows':>7} {'median':>7} {'worst1%':>8}  (ms)")
        for spec in a.runs:
            label, files = spec.split("=", 1)
            players, n, med, w1 = steady(load(files.split(",")))
            if med is None:
                print(f"{label:<28} {players:>7} {n:>7} {'-':>7} {'-':>8}  (no steady part, crashed?)")
            else:
                print(f"{label:<28} {players:>7} {n:>7} {med:>7.1f} {w1:>8.1f}")
        return

    results = {}
    for spec in a.runs:
        label, files = spec.split("=", 1)
        rows, cap, smooth = summarise(load(files.split(",")), a.bin)
        results[label] = rows
        print(f"\n{label}: capacity {cap} players (median <= 50 ms), smooth up to {smooth} (worst 1% <= 50 ms)")
        print(f"  {'players':>9} {'windows':>7} {'median':>7} {'worst1%':>8}  (ms)")
        for b, n, med, w1 in rows:
            print(f"  {b:>4}-{b + a.bin - 1:<4} {n:>7} {med:>7.1f} {w1:>8.1f}")

    if a.out:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
        fig, ax = plt.subplots(figsize=(7, 3.6))
        styles = ["-", "--", "-.", ":"]
        for i, (label, rows) in enumerate(results.items()):
            ax.plot([b + a.bin / 2 for b, *_ in rows], [m for _, _, m, _ in rows],
                    color="black", ls=styles[i % 4], lw=1.4, label=label)
        ax.axhline(50, color="gray", lw=0.8)
        ax.text(ax.get_xlim()[1], 53, "50 ms = lag", ha="right", fontsize=9, color="gray")
        ax.set_xlabel("Players online")
        ax.set_ylabel("Median tick time (ms)")
        ax.set_ylim(0, 300)
        ax.legend(frameon=False, loc="upper left")
        ax.spines[["top", "right"]].set_visible(False)
        fig.tight_layout()
        fig.savefig(a.out, dpi=200)
        print(f"\nplot: {a.out}")


if __name__ == "__main__":
    main()
