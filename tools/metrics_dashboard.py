"""Play statistics -> the tables of the private metrics dashboard (D-094, docs/METRICS.md).

    python tools/metrics_dashboard.py <metrics folder> <out folder>

Reads the server's <day>.jsonl files (MetricsService) and writes small CSV tables of totals
only (no hashes, no names): the dashboard artifact attaches them as its data.
    daily.csv     day, players, new_chars, sessions, minutes_median, deaths, level_ups
    funnel.csv    level, chars (characters that reached it)
    systems.csv   day and counts of boss_kill, quest_done, hunt_task, daily, pass_level,
                  pass_claim, pet_unlock, market_sale, token_sale, trade
    pass.csv      pass_level, chars (characters whose highest pass level is at least it)
    pets.csv      pet, how, unlocks
    deaths.csv    map, deaths
"""
import collections
import csv
import glob
import json
import os
import statistics
import sys
import time

FUNNEL = [2, 5, 10, 20, 30, 50, 80]
SYSTEMS = ["boss_kill", "quest_done", "hunt_task", "daily", "pass_level", "pass_claim", "pet_unlock", "market_sale", "token_sale", "trade"]


def load(folder):
    ev = []
    for path in sorted(glob.glob(os.path.join(folder, "*.jsonl"))):
        for line in open(path, encoding="utf-8"):
            line = line.strip()
            if not line:
                continue
            try:
                e = json.loads(line)
            except ValueError:
                continue
            if isinstance(e, dict) and "ev" in e and "t" in e:
                ev.append(e)
    ev.sort(key=lambda e: e.get("t", 0))
    return ev


def day_of(e):
    return time.strftime("%Y-%m-%d", time.gmtime(int(e["t"])))


def write(path, header, rows):
    with open(path, "w", encoding="utf-8", newline="") as f:
        w = csv.writer(f)
        w.writerow(header)
        w.writerows(rows)


def main(argv):
    if len(argv) < 3:
        print(__doc__)
        return 1
    ev = load(argv[1]) if os.path.isdir(argv[1]) else []
    out = argv[2]
    os.makedirs(out, exist_ok=True)
    days = collections.OrderedDict()
    max_lvl = {}
    max_pass = {}
    pets = collections.Counter()
    deaths = collections.Counter()
    for e in ev:
        d = days.setdefault(day_of(e), {"players": set(), "new": 0, "minutes": [], "deaths": 0, "levels": 0,
                                         "sys": collections.Counter()})
        c = e.get("c", "")
        k = e["ev"]
        if k == "enter" and c:
            d["players"].add(c)
        elif k == "char_created":
            d["new"] += 1
        elif k == "leave":
            d["minutes"].append(float(e.get("min", 0)))
        elif k == "death":
            d["deaths"] += 1
            deaths[str(e.get("map", "?"))] += 1
        elif k == "level":
            d["levels"] += 1
        if c and "lvl" in e:
            max_lvl[c] = max(max_lvl.get(c, 0), int(e["lvl"]))
        if k in SYSTEMS:
            d["sys"][k] += 1
        if k == "market_sale" and e.get("pet_token"):
            d["sys"]["token_sale"] += 1
        if k == "pass_level" and c:
            max_pass[c] = max(max_pass.get(c, 0), int(e.get("pl", 0)))
        if k == "pet_unlock":
            pets[(str(e.get("pet", "?")), str(e.get("how", "?")))] += 1
    write(os.path.join(out, "daily.csv"), ["day", "players", "new_chars", "sessions", "minutes_median", "deaths", "level_ups"],
          [[k, len(v["players"]), v["new"], len(v["minutes"]), round(statistics.median(v["minutes"]), 1) if v["minutes"] else 0,
            v["deaths"], v["levels"]] for k, v in days.items()])
    write(os.path.join(out, "funnel.csv"), ["level", "chars"],
          [[lv, sum(1 for m in max_lvl.values() if m >= lv)] for lv in FUNNEL])
    write(os.path.join(out, "systems.csv"), ["day"] + SYSTEMS, [[k] + [v["sys"][s] for s in SYSTEMS] for k, v in days.items()])
    top = max([20] + list(max_pass.values()))
    write(os.path.join(out, "pass.csv"), ["pass_level", "chars"],
          [[lv, sum(1 for m in max_pass.values() if m >= lv)] for lv in range(1, top + 1)])
    write(os.path.join(out, "pets.csv"), ["pet", "how", "unlocks"], [[p, h, n] for (p, h), n in pets.most_common()])
    write(os.path.join(out, "deaths.csv"), ["map", "deaths"], [[m, n] for m, n in deaths.most_common(12)])
    print("events %d, days %d -> %s" % (len(ev), len(days), out))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
