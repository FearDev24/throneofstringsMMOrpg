"""Update 1 (D-075): writes the recalibrated experience into the game data, from the model in
tools/xp_sim.py. Run once; prints a before/after table. Re-running it on already rebalanced
data is a no-op for quests and tasks (it reads the old values from docs/xp_update01_before.json).

    PYTHONUTF8=1 python tools/xp_rebalance.py

Rules:
- Monsters: the model's XP (target XP/h at the monster's intended level x seconds per kill,
  averaged over the four vocations), kept within +-30% of the old value (the model is a model:
  large moves wait for real measurements), rounded (to 5 above 50).
- Bosses (D-076): XP/h at the boss's intended level x the time the boss costs: ~10 min to get
  there, the fight of a solo warrior, and the chance of dying (its worst round / a warrior's HP)
  x what a death costs in hunting time (tools/xp_analysis_11.py: proposed_xp).
- Quests: old XP x (XP of the three levels from the quest's level now / on the old table):
  every quest is worth the same share of those three levels as it was designed to be (the
  rule test_quests checks: at most 1.5x of them).
- Hunting tasks: 25% of the XP of the task's kills (the rule test_weekly checks); the furious
  task: 25% of 10 furious kills (x2 XP) of the hard creatures.
"""
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import xp_sim  # noqa: E402
import xp_analysis_11  # noqa: E402

ROOT = xp_sim.ROOT
D = xp_sim.D
BEFORE = os.path.join(ROOT, "docs", "xp_update01_before.json")


def old_span(level):
    return xp_sim.old_xp_for_level(level + 1) - xp_sim.old_xp_for_level(level)


def nice(x):
    return int(round(x / 5.0)) * 5 if x > 50 else max(1, int(round(x)))


def nice_up(x):
    """Rounded like nice(), but never below x (a lower bound stays met)."""
    n = nice(x)
    step = 5 if x > 50 else 1
    while n < x - 1e-9:
        n += step
    return n


ITEMS = {i["id"]: i for i in json.load(open(os.path.join(D, "items.json"), encoding="utf-8"))["items"]}
LOOT = {t["id"]: t for t in json.load(open(os.path.join(D, "loot_tables.json"), encoding="utf-8"))["loot_tables"]}


def loot_value(m):
    """Expected gold value of a creature's corpse (test_items.test_loot_economy_stays_in_proportion)."""
    lt = LOOT[m["loot_table"]]
    ev = lt.get("gold_chance", 1.0) * (lt["gold"][0] + lt["gold"][1]) / 2.0
    for e in lt["entries"]:
        ev += e["chance"] * (e.get("min", 1) + e.get("max", 1)) / 2.0 * ITEMS[e["item"]].get("value", 0)
    return ev


def nice100(x):
    return int(round(x / 100.0)) * 100 if x >= 1000 else nice(x)


def sub_value(text, entry_id, key, value):
    """Replaces `"key": N` inside the hand-formatted entry `{"id": "entry_id", ...}`."""
    pat = re.compile(r'(\{"id": "%s",.*?"%s": )(\d+)' % (re.escape(entry_id), re.escape(key)), re.S)
    new, n = pat.subn(lambda m: m.group(1) + str(value), text, count=1)
    assert n == 1, (entry_id, key)
    return new


def main():
    if os.path.exists(BEFORE):
        before = json.load(open(BEFORE, encoding="utf-8"))
    else:
        before = {
            "monsters": {m: xp_sim.MONSTERS[m]["xp"] for m in xp_sim.MONSTERS},
            "quests": {q["id"]: int(q.get("rewards", {}).get("xp", 0)) for q in json.load(open(os.path.join(D, "quests.json"), encoding="utf-8"))["quests"]},
            "quest_levels": {q["id"]: int(q.get("level_req", 0)) for q in json.load(open(os.path.join(D, "quests.json"), encoding="utf-8"))["quests"]},
            "tasks": {t["id"]: int(t.get("xp", 0)) for t in json.load(open(os.path.join(D, "hunting.json"), encoding="utf-8"))["tasks"]},
        }
        json.dump(before, open(BEFORE, "w", encoding="utf-8"), indent=1, sort_keys=True)
    # ---- monsters and bosses
    prop = xp_sim.calibrate()
    new_m = {}
    for mid, old in before["monsters"].items():
        if mid in prop:
            m = xp_sim.MONSTERS[mid]
            v = min(max(prop[mid], old * 0.7), old * 1.3)
            # the creatures' design rules (test_monsters, test_items): 0.25-0.65 XP per HP, and
            # at most 0.8 gold of loot per XP (lowering XP must not make a creature a gold farm)
            v = min(max(v, 0.25 * m["hp"], loot_value(m) / 0.8), 0.65 * m["hp"])
            n = nice_up(v)
            while n > 0.65 * m["hp"]:          # rounding must not cross the upper rule either
                n -= 5 if n > 50 else 1
            new_m[mid] = n
        elif mid in xp_sim.BOSS_LEVEL:
            new_m[mid] = xp_analysis_11.proposed_xp(mid)     # time + risk (D-076)
        else:
            new_m[mid] = old
    path = os.path.join(D, "monsters.json")
    t = open(path, encoding="utf-8", newline="").read()
    for mid, v in new_m.items():
        t = sub_value(t, mid, "xp", v)
    json.loads(t)
    open(path, "w", encoding="utf-8", newline="").write(t)
    # ---- quests
    new_q = {}
    for qid, old in before["quests"].items():
        lv = max(1, before["quest_levels"][qid])
        span_new = xp_sim.xp_for_level(lv + 3) - xp_sim.xp_for_level(lv)
        span_old = xp_sim.old_xp_for_level(lv + 3) - xp_sim.old_xp_for_level(lv)
        new_q[qid] = nice(old * span_new / span_old) if old > 0 else 0
    path = os.path.join(D, "quests.json")
    t = open(path, encoding="utf-8", newline="").read()
    for qid, v in new_q.items():
        if before["quests"][qid] > 0:
            t = sub_value(t, qid, "xp", v)
    json.loads(t)
    open(path, "w", encoding="utf-8", newline="").write(t)
    # ---- hunting tasks
    hunting = json.load(open(os.path.join(D, "hunting.json"), encoding="utf-8"))
    hard = [m for m in ("hollow_wraith", "scorchback", "glacier_brute")]
    new_t = {}
    for task in hunting["tasks"]:
        if task.get("furious"):
            avg = sum(new_m[m] for m in hard) / len(hard) * 2      # furious: x2 XP
        else:
            avg = sum(new_m[m] for m in task["monsters"]) / len(task["monsters"])
        new_t[task["id"]] = nice100(0.25 * avg * int(task["kills"]))
    path = os.path.join(D, "hunting.json")
    t = open(path, encoding="utf-8", newline="").read()
    for tid, v in new_t.items():
        t = sub_value(t, tid, "xp", v)
    json.loads(t)
    open(path, "w", encoding="utf-8", newline="").write(t)
    # ---- the table
    print("## Monsters and bosses")
    for mid in before["monsters"]:
        print("%s | %d | %d" % (mid, before["monsters"][mid], new_m[mid]))
    print("## Quests")
    for qid in before["quests"]:
        if before["quests"][qid] > 0:
            print("%s | %d | %d | %d" % (qid, before["quest_levels"][qid], before["quests"][qid], new_q[qid]))
    print("## Tasks")
    for tid in before["tasks"]:
        print("%s | %d | %d" % (tid, before["tasks"][tid], new_t[tid]))


if __name__ == "__main__":
    main()
