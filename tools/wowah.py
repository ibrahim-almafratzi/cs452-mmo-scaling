"""Downloads the WoW player data and turns it into counts we can use.

The data (WoW Avatar History, Lee et al., MMSys 2011) records, every 10 minutes in 2008,
which characters were online on one WoW realm and which zone each was in. The original
download is offline; this uses the copy hosted by the Ibis project, and if that fails too,
our backup in the repo's GitHub release (needs `gh auth login` while the repo is private).

Writes to data/:
  online_counts.csv  players online at each 10-minute snapshot
  zone_counts.csv    players per zone at each snapshot
and results/wowah_week.png, a plot of one week.

Usage: python tools/wowah.py      (needs: pip install duckdb matplotlib)
"""
import pathlib
import subprocess
import urllib.request

import duckdb

BASE = "https://storage.googleapis.com/ibis-examples/data/"
BACKUP = ["gh", "release", "download", "v0.1-midterm", "-R", "ibrahim-almafratzi/cs452-mmo-scaling"]
ROOT = pathlib.Path(__file__).resolve().parent.parent
DATA = ROOT / "data"


def main():
    DATA.mkdir(exist_ok=True)
    for name in ("wowah_data_raw.parquet", "wowah_zones_raw.parquet"):
        if not (DATA / name).exists():
            print(f"downloading {name}")
            try:
                urllib.request.urlretrieve(BASE + name, DATA / name)
            except OSError:
                print("  official copy failed, using our backup")
                subprocess.run(BACKUP + ["-p", name, "-D", str(DATA)], check=True)

    db = duckdb.connect()
    db.execute(f"""create table s as
        select distinct time_bucket(interval 10 minute, timestamp) t, char, zone
        from '{DATA / 'wowah_data_raw.parquet'}'""")
    db.execute("create table online as select t, count(distinct char) n from s group by t order by t")
    db.execute("create table zones as select t, zone, count(distinct char) n from s group by t, zone order by t")
    db.execute(f"copy online to '{DATA / 'online_counts.csv'}' (header)")
    db.execute(f"copy zones to '{DATA / 'zone_counts.csv'}' (header)")
    print(db.sql("select max(n) peak_online, round(avg(n)) avg_online from online"))

    plot_week(db)


def plot_week(db):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.dates as md
    import matplotlib.pyplot as plt

    week = "t >= '2008-03-03' and t < '2008-03-10'"
    online = db.sql(f"select t, n from online where {week} order by t").fetchall()
    busiest = db.sql(f"select t, max(n) from zones where {week} group by t order by t").fetchall()

    fig, ax = plt.subplots(figsize=(9, 3.4))
    ax.plot(*zip(*online), color="black", lw=1.2, label="Players online")
    ax.plot(*zip(*busiest), color="gray", lw=1, ls="--", label="Players in busiest zone")
    ax.set_ylabel("Players")
    ax.set_ylim(0, 800)
    ax.set_title("One week of a WoW realm (3-9 March 2008, 10-minute snapshots)", pad=24)
    ax.legend(frameon=False, loc="lower left", bbox_to_anchor=(0, 1.0), ncol=2, borderaxespad=0)
    ax.spines[["top", "right"]].set_visible(False)
    ax.xaxis.set_major_formatter(md.DateFormatter("%a %d"))
    fig.tight_layout()
    out = ROOT / "results" / "wowah_week.png"
    out.parent.mkdir(exist_ok=True)
    fig.savefig(out, dpi=200)
    print(f"plot: {out}")


if __name__ == "__main__":
    main()
