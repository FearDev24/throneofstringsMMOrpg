"""Play statistics -> a Markdown report (docs/METRICS.md).

    python tools/metrics_report.py <metrics folder> <report.md>

Reads the server's <day>.jsonl files (MetricsService) and answers: how many new characters,
how long first sessions last, how far players get (level funnel), who comes back, where the
ones who never return stopped, what kills them. Everything is anonymous (hashed ids).
"""
import collections, glob, json, os, statistics, sys

LEVELS = [2, 5, 10, 20, 30, 50]


def load(folder):
    ev = []
    for path in sorted(glob.glob(os.path.join(folder, "*.jsonl"))):
        for line in open(path, encoding="utf-8"):
            line = line.strip()
            if line:
                try:
                    ev.append(json.loads(line))
                except ValueError:
                    pass
    ev.sort(key=lambda e: e.get("t", 0))
    return ev


def pct(n, d):
    return "%d%%" % round(100.0 * n / d) if d else "-"


def hunts_section(ev):
    """Hunts per map (D-132 "hunt" lines) during world events and outside them, and boss victories:
    what an event changed (characters, minutes, kills, real XP per hour)."""
    L = ["", "## Caçadas por mapa (com e sem evento)", "",
         "| Mapa | Evento | Personagens | Horas | Abates | XP/h por personagem |", "|---|---|---|---|---|---|"]
    rows = collections.defaultdict(lambda: {"chars": set(), "min": 0.0, "kills": 0, "xp": 0})
    for e in ev:
        if e["ev"] != "hunt":
            continue
        key = (e.get("map", "?"), ", ".join(e.get("events", [])) or "-")
        r = rows[key]
        r["chars"].add(e.get("c"))
        r["min"] += float(e.get("min", 0))
        r["kills"] += int(e.get("kills", 0))
        r["xp"] += int(e.get("xp", 0))
    for (m, evn), r in sorted(rows.items(), key=lambda kv: -kv[1]["xp"]):
        hours = r["min"] / 60.0
        L.append("| %s | %s | %d | %.1f | %d | %s |" % (m, evn, len(r["chars"]), hours, r["kills"],
                                                       "%d" % (r["xp"] / hours) if hours >= 0.05 else "-"))
    if not rows:
        L.append("| - | - | 0 | 0 | 0 | - |")
    bosses = collections.Counter(e.get("boss") for e in ev if e["ev"] == "boss_kill")
    L += ["", "## Vitórias sobre chefes", ""] + (["- %s: %d" % (k, n) for k, n in bosses.most_common()] or ["Nenhuma."])
    return L


def main(argv):
    if len(argv) < 3:
        print(__doc__)
        return 1
    ev = load(argv[1]) if os.path.isdir(argv[1]) else []
    chars = {}          # char hash -> info
    for e in ev:
        c = e.get("c")
        if not c:
            continue
        i = chars.setdefault(c, {"created": False, "enters": 0, "max_lvl": 0, "first_min": None,
                                  "last_map": "", "last_lvl": 0, "voc": e.get("voc", "")})
        if e["ev"] == "char_created":
            i["created"] = True
        if e["ev"] == "enter":
            i["enters"] += 1
        if e["ev"] == "leave" and i["first_min"] is None:
            i["first_min"] = float(e.get("min", 0))
        if "lvl" in e:
            i["max_lvl"] = max(i["max_lvl"], int(e["lvl"]))
            i["last_lvl"] = int(e["lvl"])
        if e.get("map"):
            i["last_map"] = e["map"]
    new = [i for i in chars.values() if i["created"]]
    L = ["# Estatísticas dos jogadores", "",
         "Eventos: %d · personagens vistos: %d · personagens novos: %d" % (len(ev), len(chars), len(new)), ""]
    per_day = collections.Counter()
    for e in ev:
        if e["ev"] == "char_created":
            import datetime as dt
            per_day[dt.datetime.fromtimestamp(e["t"], dt.timezone.utc).strftime("%Y-%m-%d")] += 1
    L += ["## Personagens novos por dia", ""] + ["- %s: %d" % (d, n) for d, n in sorted(per_day.items())] + ["" if per_day else "Nenhum.", ""]
    firsts = [i["first_min"] for i in new if i["first_min"] is not None]
    L += ["## Primeira sessão", "",
          "- Duração mediana: %s min" % (round(statistics.median(firsts), 1) if firsts else "-"),
          "- Voltaram depois da 1ª sessão: %s (%d de %d)" % (pct(sum(1 for i in new if i["enters"] > 1), len(new)), sum(1 for i in new if i["enters"] > 1), len(new)), ""]
    L += ["## Até onde chegam (personagens novos)", "", "| Nível | Chegaram |", "|---|---|"]
    for lv in LEVELS:
        n = sum(1 for i in new if i["max_lvl"] >= lv)
        L.append("| %d | %s (%d) |" % (lv, pct(n, len(new)), n))
    gone = [i for i in new if i["enters"] <= 1]
    L += ["", "## Onde pararam os que não voltaram", ""]
    where = collections.Counter((i["last_map"], i["last_lvl"]) for i in gone)
    L += ["- %s, nível %d: %d" % (m or "?", lv, n) for (m, lv), n in where.most_common(10)] or ["Nenhum."]
    deaths = collections.Counter(e.get("by") or "?" for e in ev if e["ev"] == "death")
    L += ["", "## O que mais mata", ""] + (["- %s: %d" % (k, n) for k, n in deaths.most_common(10)] or ["Nenhuma morte."])
    sus = collections.Counter(e.get("why") for e in ev if e["ev"] == "suspect")
    L += ["", "## Alertas de possível bot", ""] + (["- %s: %d" % (k, n) for k, n in sus.items()] or ["Nenhum."])
    L += hunts_section(ev)
    open(argv[2], "w", encoding="utf-8").write("\n".join(L) + "\n")
    print("%d events -> %s" % (len(ev), argv[2]))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
