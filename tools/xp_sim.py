"""Progression model and simulator for Update 1 (XP rebalance, D-075).

Reads the real game data (resources/data/*.json) and the combat formulas as implemented in
server/scripts/combat/combat_formula.gd, then:

  1. models a reference character of each vocation at a level (weapon, armour, skills, spells:
     HYPOTHESES below, not measured),
  2. estimates the time to kill each monster (fight + rest to heal + walking/looting),
  3. with --calibrate: proposes each monster's XP so that, at the monster's intended level, a
     regular solo player earns the target XP per hour (TARGET_HOURS_PER_LEVEL),
  4. simulates casual / regular / intensive play for solo vocations and groups of 3 and 5
     (shared experience bonus and stamina), and prints hours per level band.

This is a MATHEMATICAL MODEL. It is not a test inside Godot and its hours are not measured.

    PYTHONUTF8=1 python tools/xp_sim.py               # report with the current data
    PYTHONUTF8=1 python tools/xp_sim.py --calibrate   # also print the proposed monster XP
    PYTHONUTF8=1 python tools/xp_sim.py --markdown    # tables for the report
"""
import json
import math
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
D = os.path.join(ROOT, "resources", "data")


def load(name):
    return json.load(open(os.path.join(D, name), encoding="utf-8"))


COMBAT = load("config_combat.json")
PARTY = load("config_party.json")
STAMINA = load("config_stamina.json")
VOCS = {v["id"]: v for v in load("vocations.json")["vocations"]}
ITEMS = {i["id"]: i for i in load("items.json")["items"]}
MONSTERS = {m["id"]: m for m in load("monsters.json")["monsters"]}
SPELLS = load("spells.json")["spells"]


# ---- the experience table (shared/game_data.gd::xp_for_level, "tibia") ------------------
def xp_for_level(level):
    if level <= 1:
        return 0
    l = level
    return 50 * (l * l * l - 6 * l * l + 17 * l - 12) // 3


def xp_to_next(level):
    """XP from `level` to `level + 1` = 50 * (L^2 - 3L + 4)."""
    return xp_for_level(level + 1) - xp_for_level(level)


def old_xp_for_level(level):
    return 0 if level <= 1 else 50 * (level - 1) ** 2


# ---- TARGETS (design goal, D-075) --------------------------------------------------------
def target_hours_per_level(level):
    """Hours a REGULAR solo player should need for one level when hunting the monsters made
    for that level. Early levels are quick, the middle game gradual, then slower and slower.
    Above the levels the current content was made for, the hours keep growing with the
    table (no cap: new content is expected to raise the XP per hour again)."""
    if level <= 30:
        return 0.06 + 0.042 * level            # level 1: 6 min, 8: 24 min, 20: 54 min, 30: 79 min
    return 1.32 + 0.07 * (level - 30)          # 50: 2.7 h, 75: 4.5 h, 100: 6.2 h


def target_xp_per_hour(level):
    return xp_to_next(level) / target_hours_per_level(level)


# The level each monster is made for (its region and its hunting task levels, docs/MONSTERS.md,
# hunting.json). The calibration gives it the target XP/hour at this level.
INTENDED_LEVEL = {
    "straw_dummy": 1, "rat": 2, "gloomwing": 3, "mire_toad": 4, "wolf": 6, "thornling": 7,
    "goblin": 8, "shellback_beetle": 10, "rimewisp": 12, "skeleton": 15, "ashen_ghoul": 17,
    "stonejaw": 18, "bog_lurker": 20, "orc": 21, "sandcoil": 23, "hollow_wraith": 36,
    "scorchback": 42, "glacier_brute": 44, "spindle_hound": 62, "frayed_revenant": 65,
    "loomstalker": 67, "threadbound_sentinel": 72,
    "orc_archer": 22, "orc_guard": 24, "orc_shaman": 26, "orc_brute": 30,      # Orc Fortress (D-084)
    # Corrupted Swamp (D-089): the Verge, the Rootwood, the Grottos, the abbey and the Blighted Ruins
    "spawnling": 18, "fen_spitter": 22, "sporecap": 26, "rootbound_shambler": 27, "peat_crawler": 30,
    "mirelight_wisp": 32, "venomtongue_toad": 35, "brood_keeper": 36, "drowned_sentry": 40, "drowned_chanter": 43,
    "blightroot_colossus": 52,
}
BOSS_LEVEL = {"orc_chief": 25, "mire_matriarch": 32, "hoarfrost_wyrm": 42, "forgelord": 58, "unspooler": 75}


# ---- skills at a level, from the game's own training rules (D-076) ----------------------
# required_tries(n) = base_tries * rate ^ (n - base_level) (SkillProgressionService), so after
# T tries a skill is at base_level + log(1 + T (rate - 1) / base_tries) / log(rate).
# The tries come from the hours a regular player hunts to reach the level (the targets above).
# HYPOTHESES: in combat half of the hunting time; one weapon try per attack (2 s); one shielding
# try per creature attack blocked (2 s, shield users); mana spent = half the mana budget for
# mages and clerics, a quarter for warriors and archers. Offline training is left out.
SKILL_DEFS = {sk["id"]: sk for sk in load("skills.json")["skills"]}
_hours_cache = {}


def hours_to(level):
    if level not in _hours_cache:
        _hours_cache[level] = sum(target_hours_per_level(l) for l in range(1, level)) * HUNT_EFFICIENCY_SKILLS
    return _hours_cache[level]


HUNT_EFFICIENCY_SKILLS = 0.85
IN_COMBAT = 0.5


def _skill_from_tries(voc, sid, tries):
    sd = SKILL_DEFS[sid]
    rate = VOCS[voc]["skill_rates"].get(sid, 3.0)
    n = sd["base_level"] + math.log(1 + tries * (rate - 1) / sd["base_tries"]) / math.log(rate)
    return max(sd["start_level"], n)


def skill_at(voc, sid, level):
    h = hours_to(level)
    if sid == "magic":
        share = 0.5 if voc in ("mage", "cleric") else 0.25
        mana = h * 3600 * mana_budget(voc, level) * share * IN_COMBAT * 2   # mana is also spent out of combat (heals)
        return _skill_from_tries(voc, sid, mana)
    if sid == "shielding":
        if voc not in ("warrior", "cleric"):
            return SKILL_DEFS[sid]["start_level"]
        return _skill_from_tries(voc, sid, h * 1800 * IN_COMBAT)
    return _skill_from_tries(voc, sid, h * 1800 * IN_COMBAT)


def weapon_skill_id(wpn):
    return {"sword": "sword", "axe": "axe", "club": "club", "distance": "distance"}.get(wpn["category"], "club")


def main_skill(level, voc="warrior", wpn=None):
    """The skill of the weapon in hand (each vocation trains its own weapon type)."""
    return skill_at(voc, weapon_skill_id(wpn) if wpn else ("distance" if voc == "archer" else "sword"), level)


def magic_level(voc, level):
    return skill_at(voc, "magic", level)


def shielding(voc, level):
    return skill_at(voc, "shielding", level)


WALK_LOOT_S = 8.0          # walking to the next creature and looting, per kill
RANGED_TAKEN = 0.45        # archers/mages/clerics keep some distance: share of melee damage taken
POTION_PERIOD_S = 2.0      # one potion every 2 s on average while hunting (potion cooldown 1 s)
HUNT_EFFICIENCY = 0.85     # share of a "hunting hour" really spent hunting (bank, depot, deaths)


def best_item(pred, key, level):
    best = None
    for it in ITEMS.values():
        if it.get("level_req", 0) <= level and pred(it):
            if best is None or key(it) > key(best):
                best = it
    return best


def weapon_for(voc, level):
    cats = VOCS[voc]["weapon_categories"]

    def ok(it):
        w = it.get("weapon")
        return w and w.get("category") in cats and (not it.get("vocations") or voc in it["vocations"])

    def power(it):
        w = it["weapon"]
        return (w["damage"][0] + w["damage"][1]) / 2 if "damage" in w else w.get("attack", 0)

    return best_item(ok, power, level)


def armor_for(voc, level):
    total = 0
    slots = {}
    for it in ITEMS.values():
        a = it.get("armor")
        if not a or it.get("level_req", 0) > level or (it.get("vocations") and voc not in it["vocations"]):
            continue
        if a["slot"] == "shield":
            continue
        slots[a["slot"]] = max(slots.get(a["slot"], 0), a.get("armor") or 0)
    total = sum(slots.values())
    return total


def shield_def(voc, level):
    if not VOCS[voc]["can_use_shield"] or voc in ("mage",):
        return 0
    s = best_item(lambda it: (it.get("armor") or {}).get("slot") == "shield", lambda it: it["armor"]["defense"], level)
    return s["armor"]["defense"] if s else 0


def ammo_attack(level):
    a = best_item(lambda it: it.get("type") == "ammo", lambda it: it["ammo"]["attack"], level)
    return a["ammo"]["attack"] if a else 0


def vitals(voc, level):
    v = VOCS[voc]
    return v["base_hp"] + (level - 1) * v["hp_per_level"], v["base_mana"] + (level - 1) * v["mana_per_level"]


# ---- damage expectations (CombatFormula) --------------------------------------------------
def melee_max(skill, attack, level):
    return max(1, int(skill * attack * COMBAT["melee_attack_factor"] + level * COMBAT["level_damage_factor"]))


def avg_roll(mx):
    return (int(mx * COMBAT["min_damage_ratio"]) + mx) / 2


def vs_monster(m, raw, element, use_defense):
    d = raw
    if element == "physical":
        if use_defense:
            d -= m["defense"] / 2
        d -= m["armor"] / 2
    d *= 1 - m["resistances"].get(element, 0.0)
    return max(0.0, d)


def spell_avg(s, voc, level, skill_value):
    lvl = level * s.get("level_factor", 0)
    sf = s.get("skill_factor", [0, 0])
    b = s.get("base", [0, 0])
    mn = lvl + skill_value * sf[0] + b[0]
    mx = max(mn, lvl + skill_value * sf[1] + b[1])
    return (mn + mx) / 2


def attack_spells(voc, level):
    return [s for s in SPELLS if voc in s.get("vocations", []) and s.get("group") == "attack"
            and s.get("type") in ("target_damage", "wave", "beam", "circle", "front") and s.get("level_req", 1) <= level]


def heal_spells(voc, level):
    return [s for s in SPELLS if voc in s.get("vocations", []) and s.get("type") == "self_heal" and s.get("level_req", 1) <= level]


def weapons_for(voc, level):
    """Every weapon the vocation may wield at this level (a player carries the right one for
    the creature: a wand of the element it does not resist, D-076)."""
    cats = VOCS[voc]["weapon_categories"]
    return [it for it in ITEMS.values() if it.get("weapon") and it.get("level_req", 0) <= level
            and it["weapon"].get("category") in cats and (not it.get("vocations") or voc in it["vocations"])]


def _auto(voc, level, m, wpn):
    period = COMBAT["basic_attack_interval_ms"] / 1000.0
    if wpn["category"] == "wand":
        dmg = (wpn["damage"][0] + wpn["damage"][1]) / 2 * (1 - m["resistances"].get(wpn["element"], 0.0))
        return dmg / period, wpn.get("mana_cost", 0) / period
    if wpn["category"] == "distance":
        sk = main_skill(level, voc, wpn)
        hit = min(COMBAT["distance_max_hit"], max(5, COMBAT["distance_base_hit"] + sk * COMBAT["distance_hit_per_skill"] + wpn.get("hit_chance_bonus", 0))) / 100
        raw = avg_roll(melee_max(sk, wpn["attack"] + ammo_attack(level), level))
        return vs_monster(m, raw, "physical", True) * hit / period, 0.0
    raw = avg_roll(melee_max(main_skill(level, voc, wpn), wpn["attack"], level))
    return vs_monster(m, raw, "physical", True) / period, 0.0


def mana_budget(voc, level):
    """Mana per second while hunting: regeneration + 60% of one potion every POTION_PERIOD_S."""
    regen = VOCS[voc]["mana_regen"] / (COMBAT["regen_interval_ms"] / 1000.0)
    potion = 105 if level >= 10 else 47
    return regen + potion / POTION_PERIOD_S * 0.6


def _rotation(opts, mana_left):
    """Attack spells: at most one per 2 s (group cooldown), each at most once per its own
    cooldown, within the mana left. Two greedy orders (damage per cast, damage per mana);
    the better one is kept."""
    best = 0.0
    for key in (lambda o: -o[0], lambda o: -(o[0] / max(1, o[1].get("mana", 0)))):
        budget = 0.5
        mana = mana_left
        dps = 0.0
        for dmg, sp in sorted(opts, key=key):
            if budget <= 0:
                break
            rate = min(1000.0 / sp["cooldown_ms"], budget)
            cost = sp.get("mana", 0)
            if cost > 0 and rate * cost > mana:
                rate = max(0.0, mana / cost)
            dps += rate * dmg
            budget -= rate
            mana -= rate * cost
        best = max(best, dps)
    return best


def player_dps(voc, level, m, detail=False):
    """Expected damage per second against one monster: auto-attack with the best weapon for
    that creature + the best attack-spell rotation within the mana budget."""
    ml = magic_level(voc, level)
    result = (0.0, 0.0, 0.0, None)
    for w in weapons_for(voc, level):
        wpn = w["weapon"]
        auto, wand_mana = _auto(voc, level, m, wpn)
        opts = []
        for sp in attack_spells(voc, level):
            if sp.get("formula") == "weapon":
                atk = wpn.get("attack", 4) + (ammo_attack(level) if wpn["category"] == "distance" else 0)
                sv = main_skill(level, voc, wpn) * atk / 20.0
            else:
                sv = ml
            opts.append((vs_monster(m, spell_avg(sp, voc, level, sv), sp.get("element", "physical"), False), sp))
        spell = _rotation(opts, max(0.0, mana_budget(voc, level) - wand_mana))
        if auto + spell > result[0] + result[1]:
            result = (auto, spell, wand_mana, w)
    if detail:
        return result
    return result[0] + result[1]


def monster_dps_on(voc, level, m):
    """Damage per second a monster deals to the character (after armour / shield)."""
    period = m["attack_interval_ms"] / 1000.0
    raw = (m["attack"][0] + m["attack"][1]) / 2
    arm = armor_for(voc, level)
    melee = m["attack_range"] <= 1
    d = raw
    if melee:
        sd = shield_def(voc, level)
        sh = shielding(voc, level)
        eff = sd * COMBAT["shield_defense_factor"] * sh / (sh + COMBAT["shielding_half_point"])
        d -= eff * 0.75
    if m["attack_element"] == "physical":
        d -= arm / 2
    d = max(0.0, d) / period
    for a in m.get("abilities", []):
        if "damage" not in a:          # heals (orc shaman, D-084) hurt nobody
            continue
        dd = (a["damage"][0] + a["damage"][1]) / 2
        if a.get("element", "physical") == "physical":
            dd = max(0.0, dd - arm / 2)
        d += dd / (a["interval_ms"] / 1000.0)
    if voc != "warrior" and melee:
        d *= RANGED_TAKEN
    return d


def heal_rate(voc, level):
    """HP per second the character can heal while fighting: regeneration + its best self heal
    used every other heal-group cooldown + health potions (40% of the potions)."""
    regen = VOCS[voc]["hp_regen"] / (COMBAT["regen_interval_ms"] / 1000.0)
    best = 0.0
    for s in heal_spells(voc, level):
        best = max(best, spell_avg(s, voc, level, magic_level(voc, level)) / max(2.0, s["cooldown_ms"] / 1000.0))
    potion = 125 if level >= 10 else 52
    return regen + best + potion / POTION_PERIOD_S * 0.4


def kill_time(voc, level, m, group=1):
    """Seconds per kill: fight + rest (only for damage beyond what is healed during the
    fight) + walking/looting. A group adds its damage; the damage is taken by one tank."""
    dps = player_dps(voc, level, m) if isinstance(voc, str) else sum(player_dps(v, level, m) for v in voc)
    if dps <= 0:
        return math.inf
    fight = m["hp"] / dps
    tank = voc if isinstance(voc, str) else ("warrior" if "warrior" in voc else voc[0])
    taken = monster_dps_on(tank, level, m) * fight
    healers = 1 if isinstance(voc, str) else len(voc)
    healed = heal_rate(tank, level) * fight * (1 if healers == 1 else 1.6)
    rest = max(0.0, taken - healed) / max(1.0, heal_rate(tank, level))
    return fight + rest + WALK_LOOT_S


def danger(voc, level, m):
    """Seconds the character survives against the monster with no healing at all."""
    hp, _ = vitals(voc, level)
    d = monster_dps_on(voc, level, m)
    return math.inf if d <= 0 else hp / d


VOC_IDS = ["warrior", "archer", "mage", "cleric"]


def calibrate():
    """Proposed XP per monster: target XP/h at its intended level x the average seconds per
    kill of the four vocations at that level, rounded."""
    out = {}
    for mid, lv in INTENDED_LEVEL.items():
        m = MONSTERS[mid]
        secs = sum(kill_time(v, lv, m) for v in VOC_IDS) / len(VOC_IDS)
        xp = target_xp_per_hour(lv) * HUNT_EFFICIENCY * secs / 3600.0 / HUNT_EFFICIENCY
        out[mid] = int(round(xp / 5.0)) * 5 if xp > 50 else max(1, int(round(xp)))
    return out


def boss_fight_seconds(bid, level, group):
    m = MONSTERS[bid]
    return kill_time(group, level, m, len(group)) - WALK_LOOT_S


# ---- hunting: the best monster for a character -----------------------------------------
def xp_per_hour(voc, level, mid, group=None):
    m = MONSTERS[mid]
    if group:
        n = len(group)
        secs = kill_time(group, level, m, n)
        vocs = len(set(group))
        bonus = PARTY["shared_bonus_%s" % {1: "1_vocation", 2: "2_vocations", 3: "3_vocations"}.get(vocs, "4_plus_vocations")]
        if m["xp"] < PARTY["shared_xp_min_monster_xp"]:
            bonus = 1.0
        return 3600.0 / secs * m["xp"] * bonus / n * HUNT_EFFICIENCY
    return 3600.0 / kill_time(voc, level, m) * m["xp"] * HUNT_EFFICIENCY


def best_hunt(voc, level, group=None, safety=25.0):
    """Best XP/hour among the monsters made for at most a little above the character's level
    (level + max(3, 15%)) that it survives at least `safety` seconds against without healing."""
    best = (0.0, None)
    tank = voc if not group else ("warrior" if "warrior" in group else group[0])
    for mid in INTENDED_LEVEL:
        if mid == "straw_dummy" or INTENDED_LEVEL[mid] > level + max(3, int(level * 0.15)):
            continue          # regions and tasks are made for a level: no hunting far above it
        m = MONSTERS[mid]
        if danger(tank, level, m) * (2.0 if group else 1.0) < safety:
            continue
        x = xp_per_hour(voc, level, mid, group)
        if x > best[0]:
            best = (x, mid)
    return best


# ---- stamina-aware play scenarios -------------------------------------------------------
SCENARIOS = {"casual": 1.0, "regular": 2.5, "intensive": 6.0}   # hunting hours per day


def stamina_mult_hours(hours, stamina_min):
    """XP multiplier averaged over `hours` of hunting starting at `stamina_min`, and the
    stamina left (StaminaService: rested >= threshold x1.5, low < threshold x0.5)."""
    total = 0.0
    s = stamina_min
    steps = int(hours * 60)
    for _ in range(steps):
        if s <= 0:
            m = STAMINA["zero_xp_multiplier"]
        elif s >= STAMINA["rested_threshold_minutes"]:
            m = STAMINA["rested_xp_multiplier"]
        elif s < STAMINA["low_threshold_minutes"]:
            m = STAMINA["low_xp_multiplier"]
        else:
            m = STAMINA["normal_xp_multiplier"]
        total += m
        s = max(0, s - STAMINA["drain_per_minute_hunting"])
    return (total / steps if steps else 1.0), s


def regen_offline(stamina, minutes):
    s = stamina
    left = minutes - STAMINA["regen_start_after_offline_minutes"]
    while left > 0 and s < STAMINA["max_stamina_minutes"]:
        per = STAMINA["regen_offline_minutes_per_point_rested"] if s >= STAMINA["rested_threshold_minutes"] else STAMINA["regen_offline_minutes_per_point_normal"]
        left -= per
        s += 1
    return s


def simulate(profile, hours_per_day, to_level=120):
    """Days and hunting hours to reach each level. profile: a vocation id, or a list of
    vocations (a party with shared experience; the first one is followed)."""
    group = profile if isinstance(profile, list) else None
    voc = group[0] if group else profile
    level, xp = 1, 0
    stamina = STAMINA["max_stamina_minutes"]
    hours = 0.0
    days = 0
    reached = {1: (0, 0.0)}
    cache = {}
    while level < to_level and days < 20000:
        days += 1
        mult, stamina = stamina_mult_hours(hours_per_day, stamina)
        stamina = regen_offline(stamina, int((24 - hours_per_day) * 60))
        left_h = hours_per_day
        while left_h > 1e-9 and level < to_level:
            if level not in cache:
                cache[level] = best_hunt(voc, level, group)[0]
            rate = cache[level] * mult
            need = xp_for_level(level + 1) - xp
            if rate <= 0:
                return reached, "no content"
            h = need / rate
            if h <= left_h:
                left_h -= h
                hours += h
                xp = xp_for_level(level + 1)
                level += 1
                reached[level] = (days, hours)
            else:
                xp += int(rate * left_h)
                hours += left_h
                left_h = 0
    return reached, ""


BANDS = [(1, 8), (8, 20), (20, 30), (30, 50), (50, 75), (75, 100), (100, 150), (150, 200)]


def band_table(reached):
    rows = []
    for a, b in BANDS:
        if a in reached and b in reached:
            rows.append((a, b, reached[b][1] - reached[a][1], reached[b][0] - reached[a][0]))
        else:
            rows.append((a, b, None, None))
    return rows


def main():
    md = "--markdown" in sys.argv
    if "--calibrate" in sys.argv:
        prop = calibrate()
        print("monster | intended level | HP | old XP | proposed XP | s/kill (avg of 4 vocations)")
        for mid, lv in INTENDED_LEVEL.items():
            secs = sum(kill_time(v, lv, MONSTERS[mid]) for v in VOC_IDS) / 4
            print("%s | %d | %d | %d | %d | %.1f" % (mid, lv, MONSTERS[mid]["hp"], MONSTERS[mid]["xp"], prop[mid], secs))
        for bid, lv in BOSS_LEVEL.items():
            g = ["warrior", "archer", "mage", "cleric", "warrior"]
            s3 = boss_fight_seconds(bid, lv, g[:3])
            s1 = boss_fight_seconds(bid, lv, ["warrior"])
            print("BOSS %s lvl %d: fight %.0f s (3 players) / %.0f s (warrior solo); level span %d" % (bid, lv, s3, s1, xp_to_next(lv)))
        return
    print("XP to next level: " + ", ".join("%d:%s" % (l, format(xp_to_next(l), ",")) for l in [1, 8, 20, 30, 50, 75, 100, 150, 200, 500, 1000]))
    print()
    print("Best solo hunt (regular model) at some levels:")
    for lv in [5, 10, 20, 30, 40, 50, 60, 75, 100, 150, 200]:
        parts = []
        for v in VOC_IDS:
            x, mid = best_hunt(v, lv)
            parts.append("%s %s %.0fk/h -> %.1f h/level" % (v, mid, x / 1000, xp_to_next(lv) / x if x else float("inf")))
        print("  L%d: target %.2f h/level | " % (lv, target_hours_per_level(lv)) + " | ".join(parts))
    print()
    profiles = [("warrior", "warrior"), ("archer", "archer"), ("mage", "mage"), ("cleric", "cleric"),
                ("group of 3", ["warrior", "mage", "cleric"]), ("group of 5", ["warrior", "archer", "mage", "cleric", "warrior"])]
    for sname, hpd in SCENARIOS.items():
        print("== %s (%.1f hunting hours a day)" % (sname, hpd))
        if md:
            print("| Profile | " + " | ".join("%d-%d" % b for b in BANDS) + " |")
            print("|---|" + "---|" * len(BANDS))
        for name, prof in profiles:
            reached, why = simulate(prof, hpd, 200)
            rows = band_table(reached)
            if md:
                print("| %s | " % name + " | ".join(("%.0f h / %d d" % (h, d)) if h is not None else "-" for (_, _, h, d) in rows) + " |")
            else:
                print("  %-11s " % name + "  ".join(("%d-%d: %.0fh/%dd" % (a, b, h, d)) if h is not None else "%d-%d: -" % (a, b) for (a, b, h, d) in rows) + ("  (%s)" % why if why else ""))
        print()


if __name__ == "__main__":
    main()
