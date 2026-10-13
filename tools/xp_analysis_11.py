"""Update 1.1 analysis (D-076), on the model of tools/xp_sim.py. A MATHEMATICAL MODEL, not a
measurement in game.

    PYTHONUTF8=1 python tools/xp_analysis_11.py bosses     # boss XP: solo / 2 / 3 / 5, % of a level
    PYTHONUTF8=1 python tools/xp_analysis_11.py vocations  # why mages and clerics hunt slower
    PYTHONUTF8=1 python tools/xp_analysis_11.py party      # the shared-XP bonus threshold
    PYTHONUTF8=1 python tools/xp_analysis_11.py proposal   # proposed boss XP (time + risk)
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import xp_sim as s  # noqa: E402

BOSSES = ["orc_chief", "mire_matriarch", "hoarfrost_wyrm", "unspooler"]
GROUPS = {
    "solo": ["warrior"],
    "2": ["warrior", "mage"],
    "3": ["warrior", "mage", "cleric"],
    "5": ["warrior", "archer", "mage", "cleric", "warrior"],
}
PARTY = s.PARTY


def bonus_for(group, monster_xp):
    if len(group) < 2 or monster_xp < PARTY["shared_xp_min_monster_xp"]:
        return 1.0
    v = len(set(group))
    key = {1: "1_vocation", 2: "2_vocations", 3: "3_vocations"}.get(v, "4_plus_vocations")
    return PARTY["shared_bonus_" + key]


def per_player(xp, group, shared=True):
    """Each member's XP: with shared experience, XP x bonus / n; without, by damage (equal
    damage assumed here: XP / n)."""
    n = len(group)
    return xp * (bonus_for(group, xp) if shared else 1.0) / n


def levels_from(level, xp):
    """Levels a character at the START of `level` gains from `xp`."""
    total = s.xp_for_level(level) + int(xp)
    return s.level_for_xp_py(total) - level if hasattr(s, "level_for_xp_py") else _lv(total) - level


def _lv(total):
    l = max(1, int((total * 3 / 50) ** (1 / 3)))
    while l > 1 and s.xp_for_level(l) > total:
        l -= 1
    while s.xp_for_level(l + 1) <= total:
        l += 1
    return l


def fight_seconds(bid, level, group):
    m = s.MONSTERS[bid]
    return s.kill_time(group if len(group) > 1 else group[0], level, m, len(group)) - s.WALK_LOOT_S


def worst_round(bid):
    m = s.MONSTERS[bid]
    return m["attack"][1] + sum(a["damage"][1] for a in m.get("abilities", []))


# ---- the proposal (D-076) --------------------------------------------------------------------
ACCESS_S = 600       # walking to the lever, gathering on the plates, entering: ~10 min


def death_cost_seconds(level):
    """A death at `level` (D-075: min(5% of the total, half the level)) in seconds of hunting."""
    loss = min(int(s.xp_for_level(level) * 0.05), int(s.xp_to_next(level) * 0.5))
    return 3600.0 * loss / s.target_xp_per_hour(level)


def death_risk(bid):
    """Chance of dying, estimated from the boss's worst round (its strongest hit plus every
    ability landing at once) against a warrior's HP at the boss's level, between 5% and 50%."""
    hp, _ = s.vitals("warrior", s.BOSS_LEVEL[bid])
    return min(0.5, max(0.05, worst_round(bid) / hp))


def boss_time_seconds(bid):
    """What a boss costs a player in hunting time: the trip, the fight (a solo warrior, the
    slowest way), and the expected cost of dying there."""
    lv = s.BOSS_LEVEL[bid]
    return ACCESS_S + fight_seconds(bid, lv, ["warrior"]) + death_risk(bid) * death_cost_seconds(lv)


def proposed_xp(bid):
    """XP/h of a regular solo hunter at the boss's intended level x that time. Rounded to 100."""
    lv = s.BOSS_LEVEL[bid]
    return int(round(s.target_xp_per_hour(lv) * boss_time_seconds(bid) / 3600.0 / 100.0)) * 100


def bosses(use_proposal=False):
    print("Boss | level | XP | fight s (solo W / 3 / 5) | worst round / warrior HP | per player solo, 2, 3, 5 (shared) | % of a level at its level (solo, 5)")
    for bid in BOSSES:
        m = s.MONSTERS[bid]
        lv = s.BOSS_LEVEL[bid]
        xp = proposed_xp(bid) if use_proposal else m["xp"]
        fs = [fight_seconds(bid, lv, GROUPS[g]) for g in ("solo", "3", "5")]
        hp, _ = s.vitals("warrior", lv)
        pp = [per_player(xp, GROUPS[g]) for g in ("solo", "2", "3", "5")]
        print("%s | %d | %s | %.0f / %.0f / %.0f | %d / %d | %s | %.0f%% / %.0f%%" % (
            m["name"], lv, format(xp, ","), fs[0], fs[1], fs[2], worst_round(bid), hp,
            ", ".join(format(int(x), ",") for x in pp), 100 * pp[0] / s.xp_to_next(lv), 100 * pp[3] / s.xp_to_next(lv)))
    print()
    print("Levels gained by ONE fight, from the start of a level (solo / group of 5 with shared XP):")
    print("Boss | " + " | ".join("L%d" % l for l in (8, 10, 15, 20, 30, 50, 75, 100)))
    for bid in BOSSES:
        xp = proposed_xp(bid) if use_proposal else s.MONSTERS[bid]["xp"]
        cells = []
        for l in (8, 10, 15, 20, 30, 50, 75, 100):
            solo = _lv(s.xp_for_level(l) + xp) - l
            five = _lv(s.xp_for_level(l) + int(per_player(xp, GROUPS["5"]))) - l
            pct = 100 * xp / s.xp_to_next(l)
            cells.append("%d / %d (%.0f%%)" % (solo, five, pct))
        print("%s | %s" % (s.MONSTERS[bid]["name"], " | ".join(cells)))
    print()
    print("Cooldown 20 h: one kill a day vs a day of regular hunting (2.5 h) at the boss's level, solo:")
    for bid in BOSSES:
        lv = s.BOSS_LEVEL[bid]
        xp = proposed_xp(bid) if use_proposal else s.MONSTERS[bid]["xp"]
        day = s.target_xp_per_hour(lv) * 2.5
        print("  %s: %s XP = %.0f%% of a day's hunting XP (%.0f min of hunting)" % (
            s.MONSTERS[bid]["name"], format(xp, ","), 100 * xp / day, 60 * xp / s.target_xp_per_hour(lv)))


# ---- vocations -------------------------------------------------------------------------------
def vocations():
    """Damage, mana and healing of each vocation against the same creature (the warrior's best
    hunt at that level): where the hunting time of mages and clerics goes."""
    for lv in (30, 50, 75, 100):
        _, mid = s.best_hunt("warrior", lv)
        m = s.MONSTERS[mid]
        print("== level %d vs %s (HP %d, def %d, arm %d, resist %s)" % (lv, m["name"], m["hp"], m["defense"], m["armor"],
              ", ".join("%s %+d%%" % (k, round(v * 100)) for k, v in m["resistances"].items() if v)))
        print("voc | weapon | auto dps | spell dps | total | wand mana/s | mana budget/s | s per kill | best hunt there: monster, XP/h")
        for v in s.VOC_IDS:
            auto, spell, wand_mana, w = s.player_dps(v, lv, m, detail=True)
            x, bm = s.best_hunt(v, lv)
            print("%s | %s | %.1f | %.1f | %.1f | %.1f | %.1f | %.1f | %s, %s" % (v, w["id"], auto, spell, auto + spell, wand_mana,
                  s.mana_budget(v, lv), s.kill_time(v, lv, m), bm, format(int(x), ",")))
        print()


# ---- party threshold -------------------------------------------------------------------------
def party():
    print("Per-member share of one kill with shared XP (bonus / members):")
    for n, vocs in ((2, 1), (2, 2), (3, 3), (4, 4), (5, 4)):
        key = {1: "1_vocation", 2: "2_vocations", 3: "3_vocations"}.get(vocs, "4_plus_vocations")
        b = PARTY["shared_bonus_" + key]
        print("  %d members, %d vocations: bonus %.1f -> %.2f of the kill each" % (n, vocs, b, b / n))
    print()
    print("Early creatures and the threshold (current %d):" % PARTY["shared_xp_min_monster_xp"])
    for mid in ("rat", "gloomwing", "mire_toad", "wolf", "thornling", "goblin", "shellback_beetle", "rimewisp"):
        x = s.MONSTERS[mid]["xp"]
        print("  %-17s %3d XP: bonus at 20: %s | at 5: %s" % (mid, x, "yes" if x >= 20 else "NO", "yes" if x >= 5 else "NO"))
    print()
    print("Group of 2 (warrior + mage) vs solo warrior, XP/h per member at early levels (model):")
    for lv in (5, 8, 10, 12, 15):
        solo, smid = s.best_hunt("warrior", lv)
        res = []
        for th in (20, 5):
            PARTY["shared_xp_min_monster_xp"] = th
            g, gmid = s.best_hunt("warrior", lv, ["warrior", "mage"])
            res.append("%.0f (%s)" % (g, gmid))
        PARTY["shared_xp_min_monster_xp"] = 20
        print("  L%d solo %.0f (%s) | group, threshold 20: %s | threshold 5: %s" % (lv, solo, smid, res[0], res[1]))


def proposal():
    print("Proposed boss XP = XP/h at the boss level x (%d s access + solo warrior fight + P(death) x death cost) / 3600" % ACCESS_S)
    print("Boss | level | XP/h at level | fight s | worst round / HP = P(death) | death cost (min of hunting) | time (min) | XP proposed | XP before")
    for bid in BOSSES:
        lv = s.BOSS_LEVEL[bid]
        hp, _ = s.vitals("warrior", lv)
        print("%s | %d | %s | %.0f | %d / %d = %.2f | %.0f | %.1f | %s | %s" % (s.MONSTERS[bid]["name"], lv,
              format(int(s.target_xp_per_hour(lv)), ","), fight_seconds(bid, lv, ["warrior"]), worst_round(bid), hp, death_risk(bid),
              death_cost_seconds(lv) / 60, boss_time_seconds(bid) / 60, format(proposed_xp(bid), ","), format(s.MONSTERS[bid]["xp"], ",")))
    print()
    bosses(True)


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "bosses"
    {"bosses": bosses, "vocations": vocations, "party": party, "proposal": proposal}[cmd]()
