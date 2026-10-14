"""Corrupted Swamp creatures, loot and items (Update 3.0, D-089): writes them into
resources/data/{monsters,loot_tables,items,sprites,npcs}.json (idempotent: entries with the same
id are replaced in place, everything else is untouched).

    PYTHONUTF8=1 python tools/swamp_data.py            # write
    PYTHONUTF8=1 python tools/swamp_data.py --xp       # also take the XP proposed by tools/xp_sim.py

Roles (docs/MONSTERS.md): melee common (spawnling, peat crawler), melee resistant (rootbound
shambler, drowned sentry), ranged (fen spitter, mirelight wisp), venomous (venomtongue toad and
the spitters' spit), support (sporecap, drowned chanter), special (brood keeper: calls its brood;
blightroot colossus: roots and eruptions). Levels in tools/xp_sim.py INTENDED_LEVEL.
"""
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, "resources", "data")


def R(phys=0.0, fire=0.0, ice=0.0, energy=0.0, earth=0.0, death=0.0, holy=0.0):
    return {"physical": phys, "fire": fire, "ice": ice, "energy": energy, "earth": earth, "death": death, "holy": holy}


MONSTERS = [
    {"id": "spawnling", "name": "Spawnling", "sprite": "spawnling", "size": 16, "bestiary_class": "easy", "walks_on_fields": ["earth"],
     "hp": 95, "xp": 30, "step_ms": 300, "attack": [0, 16], "attack_range": 1, "attack_interval_ms": 2000, "attack_element": "physical",
     "defense": 5, "armor": 3, "resistances": R(fire=0.1, ice=-0.15, energy=-0.15, earth=0.3),
     "aggro_radius": 6, "leash_radius": 12, "loot_table": "spawnling",
     "description": "A half-grown toad of the Matriarch's brood, all mouth and hunger. Quick, weak alone, dangerous in a crowd. The cold slows it."},
    {"id": "fen_spitter", "name": "Fen Spitter", "sprite": "fen_spitter", "size": 16, "bestiary_class": "medium", "walks_on_fields": ["earth"],
     "hp": 115, "xp": 45, "step_ms": 320, "attack": [2, 15], "attack_range": 4, "attack_interval_ms": 2000, "attack_element": "earth",
     "keep_distance": 3,
     "defense": 4, "armor": 2, "resistances": R(phys=-0.05, fire=0.1, ice=-0.2, energy=-0.1, earth=0.5),
     "aggro_radius": 7, "leash_radius": 12, "loot_table": "fen_spitter",
     "abilities": [{"type": "bolt", "name": "Venom Spit", "range": 5, "damage": [8, 18], "interval_ms": 6000, "element": "earth", "poison": [4, 24]}],
     "description": "A long-legged marsh lizard that keeps its distance and spits venom that keeps burning. Close in fast."},
    {"id": "sporecap", "name": "Sporecap", "sprite": "sporecap", "size": 16, "bestiary_class": "medium", "walks_on_fields": ["earth"],
     "hp": 170, "xp": 60, "step_ms": 480, "attack": [2, 14], "attack_range": 3, "attack_interval_ms": 2000, "attack_element": "earth",
     "keep_distance": 2,
     "defense": 4, "armor": 4, "resistances": R(phys=0.1, fire=-0.35, earth=0.6, death=0.2, holy=-0.1),
     "aggro_radius": 6, "leash_radius": 12, "loot_table": "sporecap",
     "abilities": [{"type": "heal", "name": "Spore Mend", "radius": 4, "amount": [35, 55], "interval_ms": 7000},
                   {"type": "aoe", "name": "Spore Burst", "radius": 1, "damage": [8, 16], "interval_ms": 8000, "element": "earth", "poison": [3, 15]}],
     "description": "A walking toadstool of the Matriarch's fungus. Its spores mend the creatures around it and choke whoever stands close. Fire withers it; kill it first."},
    {"id": "rootbound_shambler", "name": "Rootbound Shambler", "sprite": "rootbound_shambler", "size": 16, "bestiary_class": "hard", "walks_on_fields": ["earth"],
     "hp": 360, "xp": 120, "step_ms": 440, "attack": [4, 30], "attack_range": 1, "attack_interval_ms": 2000, "attack_element": "physical",
     "defense": 14, "armor": 12, "resistances": R(phys=0.2, fire=-0.3, ice=0.1, earth=0.5),
     "aggro_radius": 6, "leash_radius": 12, "loot_table": "rootbound_shambler",
     "abilities": [{"type": "snare", "name": "Root Grasp", "radius": 1, "amount": 0.3, "ms": 2500, "interval_ms": 9000}],
     "description": "Roots of the Rootwood that took a corpse's shape. Slow and hard as oak; its roots grip the legs of whoever fights it. Fire burns it."},
    {"id": "peat_crawler", "name": "Peat Crawler", "sprite": "peat_crawler", "size": 16, "bestiary_class": "medium",
     "hp": 280, "xp": 110, "step_ms": 340, "attack": [4, 30], "attack_range": 1, "attack_interval_ms": 2000, "attack_element": "physical",
     "defense": 12, "armor": 9, "resistances": R(phys=0.15, fire=-0.2, energy=-0.1, earth=0.3),
     "aggro_radius": 6, "leash_radius": 12, "loot_table": "peat_crawler",
     "description": "A plated larva as long as a man that burrows through the peat of the grottos. Its chitin turns blades; fire cracks it."},
    {"id": "mirelight_wisp", "name": "Mirelight Wisp", "sprite": "mirelight_wisp", "size": 16, "bestiary_class": "medium",
     "hp": 180, "xp": 110, "step_ms": 300, "attack": [6, 24], "attack_range": 4, "attack_interval_ms": 2000, "attack_element": "energy",
     "keep_distance": 3,
     "defense": 4, "armor": 1, "resistances": R(phys=0.35, energy=1.0, earth=-0.25, death=0.1, holy=-0.2),
     "aggro_radius": 7, "leash_radius": 12, "loot_table": "mirelight_wisp",
     "abilities": [{"type": "bolt", "name": "Marsh Flare", "range": 5, "damage": [16, 32], "interval_ms": 5500, "element": "energy"}],
     "description": "A will-o'-wisp of the deep peat, a cold green flame that leads the lost astray and burns them from afar. Weapons pass through it; earth smothers it."},
    {"id": "venomtongue_toad", "name": "Venomtongue Toad", "sprite": "venomtongue_toad", "size": 16, "bestiary_class": "hard", "walks_on_fields": ["earth"],
     "hp": 330, "xp": 150, "step_ms": 380, "attack": [6, 30], "attack_range": 1, "attack_interval_ms": 2000, "attack_element": "earth",
     "poison_attack": {"chance": 0.35, "start": 6, "total": 50},
     "defense": 10, "armor": 8, "resistances": R(phys=0.05, fire=0.1, ice=-0.25, energy=-0.2, earth=0.7),
     "aggro_radius": 6, "leash_radius": 12, "loot_table": "venomtongue_toad",
     "abilities": [{"type": "aoe", "name": "Toxic Belch", "radius": 1, "damage": [10, 22], "interval_ms": 8000, "element": "earth", "poison": [5, 35]}],
     "description": "A toad the size of a calf, its tongue black with venom. Its bite and its belch poison; the poison never stacks, but it keeps burning. Ice and lightning hurt it."},
    {"id": "brood_keeper", "name": "Brood Keeper", "sprite": "brood_keeper", "size": 16, "bestiary_class": "hard", "walks_on_fields": ["earth"],
     "hp": 620, "xp": 260, "step_ms": 460, "attack": [6, 32], "attack_range": 1, "attack_interval_ms": 2000, "attack_element": "earth",
     "defense": 12, "armor": 10, "resistances": R(phys=0.1, fire=0.1, ice=-0.2, energy=-0.25, earth=0.7),
     "aggro_radius": 6, "leash_radius": 12, "loot_table": "brood_keeper",
     "abilities": [{"type": "summon", "name": "Brood Call", "monsters": ["spawnling", "spawnling"], "max_alive": 3, "below": 0.85, "interval_ms": 18000},
                   {"type": "aoe", "name": "Bog Slam", "radius": 1, "damage": [12, 26], "interval_ms": 9000, "element": "earth"}],
     "description": "A bloated toad matron that carries the Matriarch's spawn on her back. Wounded, she croaks and her brood answers; kill her and they melt back into the mud."},
    {"id": "drowned_sentry", "name": "Drowned Sentry", "sprite": "drowned_sentry", "size": 16, "bestiary_class": "hard",
     "hp": 540, "xp": 220, "step_ms": 380, "attack": [8, 38], "attack_range": 1, "attack_interval_ms": 2000, "attack_element": "physical",
     "defense": 18, "armor": 15, "resistances": R(phys=0.25, fire=0.1, ice=0.2, energy=-0.25, earth=0.2, death=0.1, holy=-0.2),
     "aggro_radius": 6, "leash_radius": 12, "loot_table": "drowned_sentry",
     "abilities": [{"type": "aoe", "name": "Shield Bash", "radius": 1, "damage": [14, 28], "interval_ms": 9000, "element": "physical"}],
     "description": "A guard of the drowned abbey, still standing its watch in waterlogged mail. Its shield bash hits everyone around it. Lightning and holy light undo it."},
    {"id": "drowned_chanter", "name": "Drowned Chanter", "sprite": "drowned_chanter", "size": 16, "bestiary_class": "hard",
     "hp": 300, "xp": 200, "step_ms": 340, "attack": [6, 26], "attack_range": 4, "attack_interval_ms": 2000, "attack_element": "death",
     "keep_distance": 3,
     "defense": 6, "armor": 4, "resistances": R(phys=0.1, ice=0.1, earth=0.2, death=0.6, holy=-0.35),
     "aggro_radius": 7, "leash_radius": 12, "loot_table": "drowned_chanter",
     "abilities": [{"type": "heal", "name": "Drowned Hymn", "radius": 5, "amount": [50, 80], "interval_ms": 7000},
                   {"type": "bolt", "name": "Brackish Curse", "range": 5, "damage": [16, 36], "interval_ms": 6000, "element": "death", "poison": [5, 30]}],
     "description": "A drowned brother of the abbey who still sings the old hymns. The hymn mends the dead around it; its curse poisons. Holy light silences it: kill it first."},
    {"id": "blightroot_colossus", "name": "Blightroot Colossus", "sprite": "blightroot_colossus", "size": 32, "bestiary_class": "hard", "walks_on_fields": ["earth"],
     "hp": 1500, "xp": 700, "step_ms": 480, "attack": [10, 52], "attack_range": 1, "attack_interval_ms": 2000, "attack_element": "physical",
     "defense": 20, "armor": 16, "resistances": R(phys=0.2, fire=-0.35, ice=0.1, energy=0.1, earth=0.6, death=0.2),
     "aggro_radius": 7, "leash_radius": 12, "loot_table": "blightroot_colossus",
     "abilities": [{"type": "aoe", "name": "Root Eruption", "radius": 2, "damage": [24, 48], "interval_ms": 8000, "element": "earth"},
                   {"type": "snare", "name": "Strangling Roots", "radius": 3, "amount": 0.4, "ms": 3000, "interval_ms": 12000}],
     "description": "A hill of blighted roots that walks. Its roots burst out of the ground around it and strangle the legs of everyone close. Slow; fire is its bane. Bring friends, or be very strong."},
]


def loot(mid, gold, chance, entries):
    return {"id": mid, "gold": gold, "gold_chance": chance,
            "entries": [{"item": i, "chance": c, "min": a, "max": b} for (i, c, a, b) in entries]}


LOOT = [
    loot("spawnling", [4, 14], 0.85, [("spawn_jelly", 0.5, 1, 2), ("health_potion", 0.05, 1, 1)]),
    loot("fen_spitter", [6, 18], 0.9, [("spitter_gland", 0.3, 1, 1), ("mana_potion", 0.06, 1, 1), ("reedstring_bow", 0.006, 1, 1)]),
    loot("sporecap", [8, 22], 0.9, [("spore_sac", 0.45, 1, 1), ("strong_mana_potion", 0.04, 1, 1), ("fenbloom_rod", 0.005, 1, 1)]),
    loot("rootbound_shambler", [12, 32], 0.95, [("rootwood_bark", 0.45, 1, 2), ("strong_health_potion", 0.05, 1, 1),
                                               ("bogcleaver", 0.008, 1, 1), ("bogiron_greaves", 0.008, 1, 1)]),
    loot("peat_crawler", [12, 30], 0.95, [("peat_chitin", 0.45, 1, 1), ("strong_health_potion", 0.05, 1, 1), ("fenwood_buckler", 0.01, 1, 1)]),
    loot("mirelight_wisp", [10, 28], 0.9, [("wisp_essence", 0.35, 1, 1), ("strong_mana_potion", 0.06, 1, 1), ("stormglass_wand", 0.008, 1, 1)]),
    loot("venomtongue_toad", [16, 40], 0.95, [("venom_gland", 0.35, 1, 1), ("strong_health_potion", 0.06, 1, 1),
                                             ("bog_opal_ring", 0.004, 1, 1), ("mirewoven_robe", 0.004, 1, 1)]),
    loot("brood_keeper", [30, 70], 1.0, [("brood_sac", 0.6, 1, 1), ("spawn_jelly", 0.5, 2, 4), ("bogroot_wand", 0.01, 1, 1),
                                        ("mirewoven_robe", 0.008, 1, 1), ("bog_opal_ring", 0.006, 1, 1)]),
    loot("drowned_sentry", [20, 50], 0.95, [("abbey_relic", 0.3, 1, 1), ("strong_health_potion", 0.08, 1, 1),
                                           ("drowned_warden_mail", 0.003, 1, 1), ("blightroot_maul", 0.002, 1, 1)]),
    loot("drowned_chanter", [18, 46], 0.95, [("abbey_relic", 0.25, 1, 1), ("brackish_pearl", 0.03, 1, 1), ("strong_mana_potion", 0.08, 1, 1),
                                            ("abbey_censer_rod", 0.003, 1, 1), ("marshlight_wand", 0.003, 1, 1)]),
    loot("blightroot_colossus", [60, 140], 1.0, [("blight_heartwood", 0.4, 1, 1), ("rootwood_bark", 0.6, 2, 3), ("brackish_pearl", 0.08, 1, 1),
                                                ("blightroot_maul", 0.008, 1, 1), ("brackwater_bow", 0.008, 1, 1),
                                                ("marshlight_wand", 0.008, 1, 1), ("abbey_censer_rod", 0.008, 1, 1),
                                                ("drowned_warden_mail", 0.006, 1, 1)]),
]


# quest-only drops (docs/QUESTS.md: only while that quest is active): Brother Aldren's journal
for _t in LOOT:
    if _t["id"] == "drowned_chanter":
        _t["entries"].append({"item": "aldren_journal", "chance": 0.35, "min": 1, "max": 1, "quest": "mire_abbey"})
    if _t["id"] == "drowned_sentry":
        _t["entries"].append({"item": "aldren_journal", "chance": 0.15, "min": 1, "max": 1, "quest": "mire_abbey"})


def mat(iid, name, value, rarity=None, desc=""):
    d = {"id": iid, "name": name}
    if rarity:
        d["rarity"] = rarity
    d.update({"type": "loot", "stackable": True, "value": value})
    if desc:
        d["description"] = desc
    return d


ITEMS = [
    mat("spawn_jelly", "Spawn Jelly", 10, desc="Clear jelly from the Matriarch's spawn. Alchemists buy it by the jar."),
    mat("spitter_gland", "Spitter Gland", 22, desc="The venom gland of a fen spitter. Still warm, still dripping."),
    mat("spore_sac", "Spore Sac", 28, desc="A sporecap's ripe spore sac. Handle gently."),
    mat("rootwood_bark", "Rootwood Bark", 30, desc="Bark from a rootbound shambler, hard as horn."),
    mat("peat_chitin", "Peat Chitin", 52, desc="A plate of a peat crawler's shell, dark and oily."),
    mat("wisp_essence", "Wisp Essence", 58, "uncommon", "A cold green glow caught in a stoppered vial. It never goes out."),
    mat("venom_gland", "Venomtongue Gland", 46, "uncommon", "The black venom sac of a venomtongue toad."),
    mat("brood_sac", "Brood Sac", 50, "uncommon", "A sac of the Matriarch's spawn, carried by her brood keepers."),
    mat("abbey_relic", "Abbey Relic", 90, "uncommon", "A tarnished medallion of the Brothers of the Mire."),
    mat("brackish_pearl", "Brackish Pearl", 140, "rare", "A grey pearl from the drowned abbey's waters. Collectors pay well."),
    mat("blight_heartwood", "Blight Heartwood", 220, "rare", "The purple-veined heart of a blightroot colossus. It hums faintly."),
    {"id": "blightroot_maul", "name": "Blightroot Maul", "rarity": "rare", "fx": "venom", "type": "weapon", "price": 0, "value": 1950, "level_req": 48,
     "description": "A colossus root bound with abbey iron. It still twitches when it hits.",
     "weapon": {"category": "club", "attack": 33, "defense": 12, "range_tiles": 1}},
    {"id": "brackwater_bow", "name": "Brackwater Bow", "rarity": "rare", "type": "weapon", "price": 0, "value": 1950, "level_req": 48,
     "description": "A longbow of drowned yew, strung with tarred gut. It never warps in the wet.",
     "weapon": {"category": "distance", "attack": 15, "range_tiles": 6, "two_handed": True, "ammo_type": "arrow", "hit_chance_bonus": 6}},
    {"id": "marshlight_wand", "name": "Marshlight Wand", "rarity": "rare", "fx": "spark", "type": "weapon", "price": 0, "value": 1950, "level_req": 48,
     "vocations": ["mage"], "description": "A reed wand with a wisp sealed in its glass tip. It leads lightning, not travellers.",
     "weapon": {"category": "wand", "range_tiles": 4, "element": "energy", "mana_cost": 10, "damage": [41, 69]}},
    {"id": "abbey_censer_rod", "name": "Abbey Censer Rod", "rarity": "rare", "fx": "holy", "type": "weapon", "price": 0, "value": 1950, "level_req": 48,
     "vocations": ["cleric"], "description": "The censer of the drowned abbey on a rod of black oak. Its smoke still smells of incense.",
     "weapon": {"category": "wand", "range_tiles": 4, "element": "holy", "mana_cost": 10, "damage": [40, 67]}},
    {"id": "drowned_warden_mail", "name": "Drowned Warden Mail", "rarity": "rare", "type": "armor", "price": 0, "value": 1400, "level_req": 45,
     "description": "Mail of the abbey's wardens, scrubbed of a century of silt. Heavy, and it never rusts.",
     "armor": {"slot": "body", "armor": 9}},
]

SELLABLE = ["spawn_jelly", "spitter_gland", "spore_sac", "rootwood_bark", "peat_chitin", "wisp_essence", "venom_gland", "brood_sac",
            "abbey_relic", "brackish_pearl", "blight_heartwood"]

FENWARDEN = {
    "id": "fenwarden", "wander_radius": 1, "name": "Fenwarden Orla", "sprite": "fenwarden",
    "greeting": "Orla, of the Mire Wardens. Keep to the boardwalks if you value your boots, hunter.",
    "topics": {
        "wardens": "We are what is left of the Mire Wardens. The abbey's brothers kept the fen's waters clean once; now we only count the dead.",
        "hunting": "The Verge is for those still learning: spawnlings, spitters, lurkers. East, the Rootwood. Under the south-west cliff, the Peat Grottos; deeper still, the toads with black tongues.",
        "rootwood": "Past the east road. Shamblers walk there, roots in a dead man's shape. Burn them. Kill the sporecaps first, or they mend everything you cut.",
        "grottos": "Under the cliff in the south-west of the Verge. Two floors: crawlers and wisps above, venomtongues below. The poison does not stack, but it burns a while.",
        "galleries": "In the north-east of the Rootwood stands what is left of the abbey. A stair goes down into the Sunken Galleries, and lower still the crypts. Take a group.",
        "ruins": "East of the Rootwood the blight ate a whole town. The Blighted Ruins. The colossi there walk like hills. Do not go alone unless you are very strong.",
        "supplies": "I sell what keeps hunters alive and buy what the swamp gives up. Spore sacs, glands, relics, I take them all.",
    },
    "sells": ["health_potion", "mana_potion", "strong_health_potion", "strong_mana_potion", "arrow"],
    "buys": SELLABLE,
    "quests": [],
}


# Risk premium on top of tools/xp_sim.py calibrate() (which equalises XP/hour at the intended
# level from damage and kill time only): the model does not see what makes these creatures
# riskier or slower in a real pull (poison that keeps burning, healing their allies, roots that
# hold the tank, a brood called in, a colossus' eruptions), so their XP carries that risk.
RISK = {"spawnling": 1.0, "fen_spitter": 1.15, "sporecap": 1.2, "rootbound_shambler": 1.1, "peat_crawler": 1.0,
        "mirelight_wisp": 1.1, "venomtongue_toad": 1.2, "brood_keeper": 1.4, "drowned_sentry": 1.1,
        "drowned_chanter": 1.3, "blightroot_colossus": 1.6}


def main():
    if "--xp" in sys.argv:
        sys.path.insert(0, os.path.join(ROOT, "tools"))
        import xp_sim
        cal = xp_sim.calibrate()
        for m in MONSTERS:
            if m["id"] in cal:
                xp = int(round(cal[m["id"]] * RISK.get(m["id"], 1.0) / 5.0)) * 5
                print("  %-22s model %5d  x%.2f risk -> %5d" % (m["id"], cal[m["id"]], RISK.get(m["id"], 1.0), xp))
                m["xp"] = xp
    append("monsters.json", MONSTERS)
    append("loot_tables.json", LOOT)
    append("items.json", ITEMS)
    append("npcs.json", [FENWARDEN])
    sprites()
    merchant_buys()
    print("swamp data written: %d monsters, %d loot tables, %d items" % (len(MONSTERS), len(LOOT), len(ITEMS)))


def _read(path):
    raw = open(path, encoding="utf-8", newline="").read()
    return raw, ("\r\n" if "\r\n" in raw else "\n")


def _write(path, raw):
    json.loads(raw)
    with open(path, "w", encoding="utf-8", newline="") as f:
        f.write(raw)


def append(name, entries):
    """Adds the entries as one line each before the list's closing bracket; an earlier copy
    of the same entries (same id, one line, written by this script) is replaced. Nothing else
    in the file changes (its own line endings are kept)."""
    path = os.path.join(DATA, name)
    raw, nl = _read(path)
    for e in entries:
        raw = re.sub(r',\r?\n    \{"id": "%s", [^\r\n]*\}(?=,?\r?\n)' % re.escape(e["id"]), "", raw)
    end = raw.rstrip().rfind("]")
    body = raw[:end].rstrip()
    text = body + "".join("," + nl + "    " + json.dumps(e, ensure_ascii=False) for e in entries) + nl + "  " + raw[end:].lstrip()
    _write(path, text)


def sprites():
    path = os.path.join(DATA, "sprites.json")
    raw, nl = _read(path)
    for m in MONSTERS:
        entry = {"frame_ms": 120 if m["step_ms"] > 320 else 100, "idle_frames": [0, 0, 0, 0, 0, 3, 3, 3, 3, 3],
                 "walk_frames": [1, 4, 2, 5], "attack_frames": [6], "idle_bob_ms": 0, "walk_bob_px": 0}
        raw = re.sub(r'    "%s": \{[^\r\n]*\},?\r?\n' % re.escape(m["id"]), "", raw)
        anchor = raw.index('    "spindle_hound"')
        raw = raw[:anchor] + '    "%s": %s,' % (m["id"], json.dumps(entry)) + nl + raw[anchor:]
    _write(path, raw)


def merchant_buys():
    path = os.path.join(DATA, "npcs.json")
    raw, _nl = _read(path)
    m = re.search(r'("id": "merchant".*?"buys": \[)([^\]]*)(\])', raw, re.S)
    have = re.findall(r'"([^"]+)"', m.group(2))
    add = [x for x in SELLABLE if x not in have]
    if add:
        raw = raw[:m.end(2)] + "".join(', "%s"' % x for x in add) + raw[m.end(2):]
    _write(path, raw)


if __name__ == "__main__":
    main()
