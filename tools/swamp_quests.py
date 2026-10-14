"""Corrupted Swamp access chain, NPC hints and the Sanctum's puzzle items (Update 3.0, D-089):
writes resources/data/quests.json, items.json, loot_tables.json and npcs.json (idempotent, only the
entries below are added or replaced; everything else in the files is untouched).

    PYTHONUTF8=1 python tools/swamp_quests.py

The chain (docs/DUNGEONS.md "Mire Matriarch's Sanctum"):
  1 mire_whispers     Old Hesk      -> reach the wardens' camp, talk to Fenwarden Orla
  2 mire_signs        Fenwarden Orla -> the drowned stele, 6 Spawn Jelly, 3 Spore Sacs
  3 mire_abbey        Fenwarden Orla -> Brother Aldren's journal (a drop of the abbey's dead while active), Hesk reads it
  4 mire_waters_open  Fenwarden Orla -> 3 Abbey Relics and 2 Venomtongue Glands: the Warden's Pearl Seal opens the Sanctum Gate
  5 mire_heart        Fenwarden Orla -> the three puzzles of the Sanctum (flags) and the Heart Gate
  6 mire_mother       Old Hesk (existing, unpaused) -> bring the Matriarch down
Every common hunt of the region stays open without any of them.
"""
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from swamp_data import append, _read, _write, DATA  # noqa: E402


def q(qid, name, giver, desc, accept, objectives, complete, rewards, requires=None, turn_in=None, level=22):
    d = {"id": qid, "name": name, "giver": giver}
    if turn_in:
        d["turn_in"] = turn_in
    d.update({"kind": "side", "level_req": level})
    if requires:
        d["requires"] = requires
    d.update({"description": desc, "accept_text": accept, "objectives": objectives, "complete_text": complete, "rewards": rewards})
    return d


QUESTS = [
    q("mire_whispers", "Whispers in the Fen", "hermit",
      "Old Hesk says the fen south of Frostfen has turned strange. The Mire Wardens keep a camp at the Mirefen Verge: find them.",
      "The fen south of here has changed. The toads breed out of season, the water smells of rot, and something glows under it at night. "
      "The Mire Wardens keep a camp past the trail in the south tree line. Find Orla. Tell her Hesk sent you.",
      [{"type": "reach", "map": "mirefen_verge", "pos": [39, 6], "radius": 4, "label": "the wardens' camp (Mirefen Verge, south of Frostfen)"},
       {"type": "talk", "npc": "fenwarden", "label": "Talk to Fenwarden Orla",
        "text": "Hesk sent you? Then he has felt it too. The Matriarch is waking. Sit, I will tell you what we have seen."}],
      "Orla is worried, and Orla does not worry easily. Help her, and come back to tell me what she finds.",
      {"xp": 9000, "gold": 400, "items": [{"id": "strong_health_potion", "count": 3}]}, turn_in="fenwarden"),
    q("mire_signs", "Signs of the Corruption", "fenwarden",
      "Orla wants proof of what is happening: look at the drowned stele in the south of the Verge, and bring her Spawn Jelly from spawnlings and Spore Sacs from the sporecaps of the Rootwood.",
      "Before I send a stranger into the old abbey I want to know you can read the fen. There is a drowned stele in the south of the Verge: look at it closely. "
      "Then bring me six jars of spawn jelly from the spawnlings and three spore sacs from the sporecaps in the Rootwood, east of here. I need to see how far the rot has gone.",
      [{"type": "reach", "map": "mirefen_verge", "pos": [42, 49], "radius": 2, "label": "the drowned stele (Mirefen Verge, south)"},
       {"type": "collect", "item": "spawn_jelly", "count": 6}, {"type": "collect", "item": "spore_sac", "count": 3}],
      "The jelly is clear, the spores are ripe out of season. She is feeding her brood with the whole fen. The marks on the stele are new: three wavy lines, a broken circle. The abbey's sign for poisoned water.",
      {"xp": 11000, "gold": 500, "items": [{"id": "strong_mana_potion", "count": 3}]}, requires=["mire_whispers"]),
    q("mire_abbey", "The Drowned Abbey", "fenwarden",
      "The Brothers of the Mire kept the fen's waters clean. Their prior, Brother Aldren, kept a journal. Find it among the abbey's dead in the Sunken Galleries and have Old Hesk read it.",
      "The abbey of the Still Water stood in the north-east of the Rootwood; its cloister sank into the Sunken Galleries. Brother Aldren, the last prior, wrote everything down. "
      "The drowned brothers still carry their books. Bring me his journal, but take it to Hesk first: he reads the old script, I do not.",
      [{"type": "collect", "item": "aldren_journal", "count": 1},
       {"type": "talk", "npc": "hermit", "label": "Have Old Hesk read Brother Aldren's journal",
        "text": "Aldren's hand, yes. 'We sealed the Mother under the abbey, in the Sanctum below the Rootwood, behind the gate of the pearl. Who would enter must know her waters. "
                "The wardens keep the seal.' And at the end, shaking: 'The springs are fouled. If the waters rot, she wakes.'"}],
      "So the Sanctum is real, and the wardens kept its seal. My grandmother's grandmother did, anyway. Let me think about how to make a new one.",
      {"xp": 14000, "gold": 700, "items": [{"id": "strong_health_potion", "count": 5}]}, requires=["mire_signs"], level=25),
    q("mire_waters_open", "The Warden's Seal", "fenwarden",
      "Orla can make a new Warden's Pearl Seal from abbey relics and venomtongue venom. Bring her 3 Abbey Relics (drowned sentries and chanters) and 2 Venomtongue Glands (Peat Depths): the seal opens the Sanctum Gate in the south-east of the Rootwood.",
      "The old seal was abbey silver set with venom-cured pearl. Bring me three abbey relics from the drowned of the Galleries and two venom glands from the venomtongues of the Peat Depths. "
      "With the seal, the Pearl-Crowned Gate in the south-east of the Rootwood will open for you. For good.",
      [{"type": "collect", "item": "abbey_relic", "count": 3}, {"type": "collect", "item": "venom_gland", "count": 2}],
      "There. The Warden's Pearl Seal. Hold it to the gate in the south-east of the Rootwood and it will know you from now on. Inside, the brothers left their work half done: the springs, the sluices, the heart. Read what they wrote.",
      {"xp": 15000, "gold": 800, "items": [{"id": "warden_pearl_seal", "count": 1}]}, requires=["mire_abbey"], level=25),
    q("mire_heart", "The Heart of the Mire", "fenwarden",
      "Inside the Sanctum: purify the three springs, set the sluices to drain the stair, wake the Heart's three veins in the right order and open the Heart Gate to the Matriarch's lever room.",
      "The brothers kept her asleep with clean water, a dry stair and the rite of the heart. Do what they did: cleanse the springs, set the sluices, wake the heart. Then the gate to her chamber opens.",
      [{"type": "flag", "flag": "mire_sanctum.waters", "label": "Purify the three springs (Flooded Garden)"},
       {"type": "flag", "flag": "mire_sanctum.sluice", "label": "Drain the Flooded Stair (Sluice Hall)"},
       {"type": "flag", "flag": "mire_sanctum.heart", "label": "Open the Heart Gate (Heart Chamber)"}],
      "The heart is open and she knows you are coming. One group at a time through her lever, like every great beast. Go carefully.",
      {"xp": 20000, "gold": 1200, "items": [{"id": "strong_health_potion", "count": 5}]}, requires=["mire_waters_open"], level=25),
]

ITEMS = [
    {"id": "aldren_journal", "name": "Brother Aldren's Journal", "rarity": "uncommon", "type": "quest", "value": 0,
     "description": "A waterlogged prior's journal in the abbey's old script. Old Hesk can read it."},
    {"id": "warden_pearl_seal", "name": "Warden's Pearl Seal", "rarity": "rare", "type": "quest", "value": 0,
     "description": "Abbey silver set with a venom-cured pearl. The Sanctum Gate knows its bearer."},
]

# the Sanctum's puzzle components (3.0E): gathered (shells, moonreed) and brewed in the Sanctum (tools/maps/sanctum_map.py)
PUZZLE_ITEMS = [
    {"id": "bog_snail_shell", "name": "Bog Snail Shell", "type": "loot", "stackable": True, "value": 0,
     "description": "A chalky snail shell from the Sanctum's shell beds. Burnt, it gives lime."},
    {"id": "moonreed", "name": "Moonreed", "type": "loot", "stackable": True, "value": 0,
     "description": "A pale reed that grows only in clean water. The brothers used it in every remedy."},
    {"id": "quicklime", "name": "Quicklime", "rarity": "uncommon", "type": "quest", "stackable": True, "value": 0,
     "description": "Burnt shell lime from the brothers' kiln. It binds spawn and slime."},
    {"id": "sporebane_paste", "name": "Sporebane Paste", "rarity": "uncommon", "type": "quest", "stackable": True, "value": 0,
     "description": "A paste of crushed spore sacs and moonreed. Fungus withers where it is spread."},
    {"id": "antivenom_draught", "name": "Antivenom Draught", "rarity": "uncommon", "type": "quest", "stackable": True, "value": 0,
     "description": "The brothers' distilled antidote. Venom loses its bite in it."},
]

LOOT_QUEST = {          # loot table -> quest-only entries (dropped only while the quest is active)
    "drowned_chanter": [{"item": "aldren_journal", "chance": 0.35, "min": 1, "max": 1, "quest": "mire_abbey"}],
    "drowned_sentry": [{"item": "aldren_journal", "chance": 0.15, "min": 1, "max": 1, "quest": "mire_abbey"}],
}

ORLA_TOPICS = {
    "abbey": ["The abbey of the Still Water: its brothers kept the fen's waters clean, and the Matriarch asleep.",
              "What is left of the abbey stands in the north-east of the Rootwood. Its stair goes down into the Sunken Galleries.",
              "Abbey stair: north-east corner of the Rootwood Hollow, by the broken columns. Brother Aldren's journal is carried by the drowned chanters and sentries down there."],
    "sanctum": ["Under the Rootwood the brothers kept a place they never named in front of us.",
                "In the south-east of the Rootwood there is a black gate with a pearl-crowned toad. That is the Sanctum.",
                "The Pearl-Crowned Gate, south-east of the Rootwood Hollow. It opens to the Warden's Pearl Seal: bring me three abbey relics and two venomtongue glands and I will make you one."],
    "springs": ["Every spring in the Sanctum is fouled by something different. Look at the water before you pour anything into it.",
                "The brothers' herbal lies open in the Still-House, beside the kiln, the mortar and the still. It says what cleans what.",
                "Spawn-choked water takes Quicklime (shells burnt in the kiln). Spore-choked water takes Sporebane Paste (spore sacs and moonreed in the mortar). Venom-fouled water takes the Antivenom Draught (venom glands and moonreed in the still). Shells and moonreed grow in the Flooded Garden."],
    "sluices": ["The brothers drained the Flooded Stair with three sluices: the Moon, the Sun and the Root.",
                "Read the sluice-keeper's rhyme in the Sluice Hall, and look at the gauge: it tells you how deep the stair is.",
                "Moon open, Sun shut, Root open, and the Root last of all. If the water rushes back, close the Root and open it again."],
    "heart": ["The heart has three veins: water, stone and brood. They wake only for one who did the work.",
              "The mural in the Heart Chamber gives the order. And the brood vein wants an offering at the Brood Cradle first.",
              "Feed the Brood Cradle a Brood Sac and two Spawn Jelly. Then touch the veins: Water first, then Stone, then Brood. A dead vein means a task left undone."],
    "matriarch": "The mother of every toad in this fen. Grown too big, crowned with fungus and a pearl. When she belches the ground turns to poison. Do not stand where it is wet and green.",
}

HESK_TOPICS = {
    "mire": ["The fen south of here has turned. Toads out of season, a glow under the water.",
             "The Mire Wardens keep a camp past the trail in the south tree line of Frostfen. Orla leads them.",
             "Take the trail through the south tree line, in the middle of the fen. The camp is on the boardwalks just past it."],
    "matriarch": "The Mire Matriarch. The brothers of the old abbey kept her asleep for longer than Hollowmere has stood. If she is waking, the abbey's work has failed.",
}


def update_npcs():
    path = os.path.join(DATA, "npcs.json")
    raw, nl = _read(path)
    d = json.loads(raw)
    by = {n["id"]: n for n in d["npcs"]}
    orla = by["fenwarden"]
    orla["topics"].update(ORLA_TOPICS)
    orla["quests"] = ["mire_signs", "mire_abbey", "mire_waters_open", "mire_heart"]
    append("npcs.json", [orla])
    # Hesk keeps his multi-line entry: only his topics and quest list grow
    raw, nl = _read(path)
    m = re.search(r'(\{"id": "hermit".*?"topics": \{)', raw, re.S)
    ins = "".join('"%s": %s, ' % (k, json.dumps(v, ensure_ascii=False)) for k, v in HESK_TOPICS.items() if '"%s":' % k not in raw[m.end():m.end() + 4000].split('"sells"')[0])
    raw = raw[:m.end()] + ins + raw[m.end():]
    m = re.search(r'(\{"id": "hermit".*?"quests": \[)', raw, re.S)
    if '"mire_whispers"' not in raw[m.end():m.end() + 300]:
        raw = raw[:m.end()] + '"mire_whispers", ' + raw[m.end():]
    _write(path, raw)


def update_quests():
    append("quests.json", QUESTS)
    path = os.path.join(DATA, "quests.json")
    raw, nl = _read(path)
    # the Matriarch's quest comes back with her dungeon (D-085 paused it): after the access chain
    raw = raw.replace('{"id": "mire_mother", "paused": true, ', '{"id": "mire_mother", ')
    if '"id": "mire_mother", "requires"' not in raw:
        raw = raw.replace('{"id": "mire_mother", ', '{"id": "mire_mother", "requires": ["mire_waters_open"], ')
    raw = raw.replace('"description": "The Mire Matriarch rules the fen south-east of Hesk\'s camp. Bring her down."',
                      '"description": "The Mire Matriarch sleeps in the Sanctum under the Rootwood. Bring her down: her lever waits behind the Heart Gate."')
    _write(path, raw)


def update_loot():
    path = os.path.join(DATA, "loot_tables.json")
    raw, nl = _read(path)
    d = json.loads(raw)
    tables = {t["id"]: t for t in d["loot_tables"]}
    out = []
    for tid, extra in LOOT_QUEST.items():
        t = tables[tid]
        t["entries"] = [e for e in t["entries"] if not e.get("quest")] + extra
        out.append(t)
    append("loot_tables.json", out)


def main():
    append("items.json", ITEMS + PUZZLE_ITEMS)
    update_loot()
    update_quests()
    update_npcs()
    print("swamp quests written: %d quests, %d items" % (len(QUESTS), len(ITEMS)))


if __name__ == "__main__":
    main()
