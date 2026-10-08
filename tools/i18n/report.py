"""Reads a --lang-report file and lists the shown texts still in English that are not official
names (items, creatures, spells, maps, NPCs, quests...), spell words or plain numbers.

    PYTHONUTF8=1 python tools/i18n/report.py <report.txt>
"""
import json, os, re, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))


def names():
    out = set()
    ddir = os.path.join(ROOT, "resources", "data")
    for fn, key in (("items.json", "items"), ("monsters.json", "monsters"), ("spells.json", "spells"), ("npcs.json", "npcs"),
                    ("quests.json", "quests"), ("charms.json", "charms"), ("vocations.json", "vocations"), ("skills.json", "skills")):
        try:
            for x in json.load(open(os.path.join(ddir, fn), encoding="utf-8"))[key]:
                out.add(x.get("name", ""))
                if x.get("words"):
                    out.add(x["words"])
        except (OSError, KeyError, ValueError):
            pass
    for fn in os.listdir(os.path.join(ROOT, "resources", "maps")):
        if fn.endswith(".json"):
            out.add(json.load(open(os.path.join(ROOT, "resources", "maps", fn), encoding="utf-8")).get("name", ""))
    h = json.load(open(os.path.join(ROOT, "resources", "data", "hunting.json"), encoding="utf-8"))
    out |= {t["name"] for t in h.get("tasks", []) if isinstance(t, dict) and "name" in t}
    out |= {r["name"] for r in h.get("ranks", [])}
    out |= {"Strings", "English", "Português (Brasil)", "Adm Leo", "Aeron", "Bruno"}
    return out


def official(line, nm):
    core = line.strip().strip('"').strip()
    if core in nm or not re.search(r"[A-Za-z]{3}", core):
        return True
    parts = re.split(r"\s{2,}|·|—|:|\(|\)|,", core)
    return all(not re.search(r"[A-Za-z]{3}", p) or p.strip().strip('"') in nm or re.fullmatch(r"[\w\s'-]*\d+", p.strip()) for p in parts)


def main():
    nm = names()
    seen = []
    for line in open(sys.argv[1], encoding="utf-8"):
        line = line.rstrip("\n")
        if not official(line, nm):
            seen.append(line)
    for s in seen:
        print(s)
    print(f"-- {len(seen)} textos a revisar", file=sys.stderr)


if __name__ == "__main__":
    main()
