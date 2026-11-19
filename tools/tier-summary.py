"""Combines repeated tools/tier-test.sh runs into one table and one plot.

Reads <dir>/rep*/summary.txt and, per setup and tier, prints the average median and
worst-1% tick time over the repeats and the lowest-highest range, so you can see whether a
difference between tiers is bigger than the run-to-run noise. Runs with fewer than 5 steady
windows were cut short (a server crashed or players were dropped): they are counted under
"short" and left out of the averages.

Usage: python tools/tier-summary.py results/tiers-laptop-2026-11-19 [--out plot.png]
"""
import argparse
import pathlib
import statistics as st
from collections import defaultdict


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("dir")
    ap.add_argument("--out")
    a = ap.parse_args()

    runs = defaultdict(list)  # (setup, tier) -> [(median, worst1), ...] of full runs
    short = defaultdict(int)  # (setup, tier) -> runs cut short
    reps = sorted(pathlib.Path(a.dir).glob("rep*/summary.txt"))
    for summary in reps:
        for line in summary.read_text().splitlines()[1:]:
            # "<setup> tier <k>  players windows median worst1 [note]"
            setup, _, tier, _, windows, med, w1 = line.split()[:7]
            key = (setup, int(tier))
            runs.setdefault(key, [])
            if med == "-" or int(windows) < 5:
                short[key] += 1
            else:
                runs[key].append((float(med), float(w1)))

    print(f"{len(reps)} repeats\n")
    print(f"{'setup':<11} {'tier':>4}   {'median ms (range)':<20} {'worst 1% ms (range)':<21} short")
    for (setup, tier), vals in runs.items():
        med = [m for m, _ in vals]
        w1 = [w for _, w in vals]
        if not vals:
            print(f"{setup:<11} {tier:>4}   {'-':<20} {'-':<21} {short[(setup, tier)]}")
            continue
        print(f"{setup:<11} {tier:>4}   {st.mean(med):5.1f} ({min(med):.1f}-{max(med):.1f}){'':<5}"
              f"{st.mean(w1):5.1f} ({min(w1):.1f}-{max(w1):.1f}){'':<6} {short[(setup, tier)]}")

    if a.out:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
        setups = list(dict.fromkeys(s for s, _ in runs))
        tiers = sorted({t for _, t in runs})
        shades = ["#d9d9d9", "#969696", "#252525"]
        width = 0.8 / len(tiers)
        fig, ax = plt.subplots(figsize=(7, 3.4))
        for i, tier in enumerate(tiers):
            xs, means, lo, hi = [], [], [], []
            for j, setup in enumerate(setups):
                med = [m for m, _ in runs.get((setup, tier), [])]
                x = j + (i - (len(tiers) - 1) / 2) * width
                if not med:  # every run of this one was cut short
                    ax.text(x, 0.4, "crashed", rotation=90, ha="center", va="bottom", fontsize=8)
                    continue
                xs.append(x)
                means.append(st.mean(med))
                lo.append(st.mean(med) - min(med))
                hi.append(max(med) - st.mean(med))
            ax.bar(xs, means, width, yerr=[lo, hi], capsize=3, color=shades[i % 3],
                   edgecolor="black", lw=0.6, label=f"Tier {tier}")
        names = {"paper": "Paper", "folia": "Folia", "multipaper": "MultiPaper\n(2 servers)", "shards": "Shards\n(2 copies)"}
        ax.set_xticks(range(len(setups)), [names.get(s, s) for s in setups])
        ax.set_ylabel("Median tick time (ms)")
        ax.legend(frameon=False, ncol=len(tiers), loc="lower left", bbox_to_anchor=(0, 1.0), borderaxespad=0)
        ax.spines[["top", "right"]].set_visible(False)
        ax.set_title(f"Same number of bots per tier ({len(reps)} repeats; bar = average, line = range)",
                     fontsize=9, loc="left", pad=26)
        fig.tight_layout()
        fig.savefig(a.out, dpi=200)
        print(f"\nplot: {a.out}")


if __name__ == "__main__":
    main()
