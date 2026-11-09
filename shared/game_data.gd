class_name GameData
extends RefCounted
## Registry of every data-driven definition. Shared by client and server.
## Adding content = adding JSON entries (and optionally assets); no code changes.

const DATA_DIR := "res://resources/data/"
const MAP_DIR := "res://resources/maps/"

static var _instance: GameData = null

var tiles: Array = []               # Array[Defs.TileDefinition], index = atlas index
var tiles_by_symbol := {}           # symbol -> TileDefinition
var tiles_by_id := {}
var skills := {}                    # id -> Defs.SkillDefinition
var vocations := {}                 # id -> Defs.VocationDefinition
var vocation_order: Array = []
var items := {}                     # id -> Defs.ItemDefinition
var item_sets := {}                 # id -> Defs.ItemSetDefinition (item_sets.json)
var monsters := {}
var loot_tables := {}
var spells := {}
var areas := {}                     # name -> {grid, front?, diag?, wall?} (areas.json, classic SQMs)
var charms := {}                    # id -> CharmDefs.CharmDefinition (charms.json)
var charm_rules: CharmDefs.CharmRules
var quests := {}
var bosses_cfg := {}                 # resources/data/bosses.json: boss levers, rooms, Bosstiary stages
var forge_cfg := {}                  # resources/data/forge.json: item tiers, Weaver's Anvil (ForgeRules)
var outfits_cfg := {}                # resources/data/outfits.json: looks, addons, colours (docs/OUTFITS.md)
var cosmetics_cfg := {}              # resources/data/cosmetics.json: cosmetic effects (CosmeticCatalog, D-092)
var pets_cfg := {}                   # resources/data/pets.json: pets and bestiary miniatures (PetCatalog, D-094)
var events_cfg := {}                 # resources/data/events.json: timed world events (EventService, D-130)
var pass_cfg := {}                   # resources/data/battle_pass.json: the battle pass season (BattlePassService, D-094)
var pass_next_cfg := {}              # resources/data/battle_pass_next.json: the season after the beta (D-118)
var npcs := {}
var maps := {}                      # id -> Defs.MapDefinition
var character: Defs.CharacterDefinition
var combat: Configs.CombatConfig
var stamina: Configs.StaminaConfig
var party: Configs.PartyConfig
var training: Configs.TrainingConfig

static func get_instance() -> GameData:
	if _instance == null:
		_instance = GameData.new()
		_instance.load_all()
	return _instance

func load_all() -> void:
	tiles.clear(); tiles_by_symbol.clear(); tiles_by_id.clear()
	var i := 0
	for d in _list("tiles.json", "tiles"):
		var t := Defs.TileDefinition.from_dict(d)
		t.index = i
		i += 1
		tiles.append(t)
		tiles_by_symbol[t.symbol] = t
		tiles_by_id[t.id] = t
	skills = _index("skills.json", "skills", Defs.SkillDefinition)
	vocations = _index("vocations.json", "vocations", Defs.VocationDefinition)
	vocation_order = []
	for d in _list("vocations.json", "vocations"):
		vocation_order.append(str(d.get("id", "")))
	items = _index("items.json", "items", Defs.ItemDefinition)
	item_sets = _index("item_sets.json", "item_sets", Defs.ItemSetDefinition)
	for st in item_sets.values():
		for iid in st.items:
			if items.has(str(iid)):
				items[str(iid)].set_id = st.id
	monsters = _index("monsters.json", "monsters", Defs.MonsterDefinition)
	loot_tables = _index("loot_tables.json", "loot_tables", Defs.LootTableDefinition)
	spells = _index("spells.json", "spells", Defs.SpellDefinition)
	var ad = DefUtil.load_json(DATA_DIR + "areas.json")
	areas = ad.get("areas", {}) if ad is Dictionary else {}
	# Each vocation's spell list is derived from the spells' "vocations" (sorted by level).
	for vid in vocations:
		var v: Defs.VocationDefinition = vocations[vid]
		if v.spells.is_empty():
			var mine: Array = []
			for sp in spells.values():
				if sp.vocations.has(vid):
					mine.append(sp)
			mine.sort_custom(func(a, b): return a.level_req < b.level_req or (a.level_req == b.level_req and a.name < b.name))
			for sp in mine:
				v.spells.append(sp.id)
	quests = _index("quests.json", "quests", Defs.QuestDefinition)
	charm_rules = CharmDefs.load_into(charms, DATA_DIR + "charms.json")
	var bc = DefUtil.load_json(DATA_DIR + "bosses.json")
	bosses_cfg = bc if bc is Dictionary else {}
	var ec = DefUtil.load_json(DATA_DIR + "events.json")
	events_cfg = ec if ec is Dictionary else {}
	var fc = DefUtil.load_json(DATA_DIR + "forge.json")
	forge_cfg = fc if fc is Dictionary else {}
	var oc = DefUtil.load_json(DATA_DIR + "outfits.json")
	outfits_cfg = oc if oc is Dictionary else {}
	var cc = DefUtil.load_json(DATA_DIR + "cosmetics.json")
	cosmetics_cfg = cc if cc is Dictionary else {}
	var pc = DefUtil.load_json(DATA_DIR + "pets.json")
	pets_cfg = pc if pc is Dictionary else {}
	var bpc = DefUtil.load_json(DATA_DIR + "battle_pass.json")
	pass_cfg = bpc if bpc is Dictionary else {}
	var bpn = DefUtil.load_json(DATA_DIR + "battle_pass_next.json")
	pass_next_cfg = bpn if bpn is Dictionary else {}
	npcs = _index("npcs.json", "npcs", Defs.NpcDefinition)
	character = Configs.make(Defs.CharacterDefinition, DefUtil.load_json(DATA_DIR + "config_character.json"))
	combat = Configs.make(Configs.CombatConfig, DefUtil.load_json(DATA_DIR + "config_combat.json"))
	stamina = Configs.make(Configs.StaminaConfig, DefUtil.load_json(DATA_DIR + "config_stamina.json"))
	party = Configs.make(Configs.PartyConfig, DefUtil.load_json(DATA_DIR + "config_party.json"))
	training = Configs.make(Configs.TrainingConfig, DefUtil.load_json(DATA_DIR + "config_training.json"))
	maps = {}
	var dir := DirAccess.open(MAP_DIR)
	if dir:
		for f in dir.get_files():
			if f.ends_with(".json"):
				var md = DefUtil.load_json(MAP_DIR + f)
				if md is Dictionary:
					var m := Defs.MapDefinition.from_dict(md)
					maps[m.id] = m

func _list(file: String, key: String) -> Array:
	var d = DefUtil.load_json(DATA_DIR + file)
	if d is Dictionary and d.get(key) is Array:
		return d[key]
	return []

func _index(file: String, key: String, cls) -> Dictionary:
	var out := {}
	for d in _list(file, key):
		if d is Dictionary:
			var o = cls.from_dict(d)
			out[o.id] = o
	return out

func item(id: String) -> Defs.ItemDefinition:
	return items.get(id)

func tile_for_symbol(sym: String) -> Defs.TileDefinition:
	return tiles_by_symbol.get(sym, tiles_by_id.get("void"))

## Levels have no maximum (D-075). The only ceiling is the 64-bit integer that holds the
## experience: the table reaches it at level 821,009 (about 9.2 x 10^18 experience). Above that
## xp_for_level saturates at XP_MAX instead of overflowing, so nothing can loop or wrap.
const XP_MAX := 9223372036854775807
const TABLE_MAX_LEVEL := 821009

## XP needed to REACH `level` (level 1 = 0). Curve is data-driven (CombatConfig).
func xp_for_level(level: int) -> int:
	if level <= 1:
		return 0
	if combat.xp_curve == "tibia":
		# Tibia's table (D-073): level 8 = 4,200, 20 = 98,800, 50 = 1,847,300, 100 = 15,694,800,
		# 200 = 129,389,800, 1000 = 16,566,949,800. L^3 - 6L^2 + 17L - 12 is always a multiple
		# of 3 (it is L^3 - L mod 3), so dividing first keeps the result exact and in range.
		if level > TABLE_MAX_LEVEL:
			return XP_MAX
		var l := level
		return 50 * ((l * l * l - 6 * l * l + 17 * l - 12) / 3)
	var v := combat.xp_curve_base * pow(float(level - 1), combat.xp_curve_exponent)
	return XP_MAX if v >= 9.2e18 else int(floor(v))

## XP from `level` to `level + 1` (on the Tibia table: 50 * (L^2 - 3L + 4)).
func xp_to_next(level: int) -> int:
	return xp_for_level(level + 1) - xp_for_level(level)

## The level a total of experience reaches on the current table (no maximum). Starts from the
## cube-root estimate and corrects it, so it costs a few steps at any level.
func level_for_xp(xp: int) -> int:
	if xp <= 0:
		return 1
	var l := 1
	if combat.xp_curve == "tibia":
		l = clampi(int(pow(float(xp) * 3.0 / 50.0, 1.0 / 3.0)), 1, TABLE_MAX_LEVEL)
	while l > 1 and xp_for_level(l) > xp:
		l -= 1
	while l < TABLE_MAX_LEVEL and xp_for_level(l + 1) <= xp:
		l += 1
	return l

## Cross-reference validation. Returns a list of human-readable problems (empty = ok).
## Protection zones that are not tiles: the safe area around each boss lever (bosses.json).
func extra_pz(map_id: String, p: Vector2i) -> bool:
	for b in bosses_cfg.get("bosses", []):
		var r = b.get("safe", [])
		if not bool(b.get("closed", false)) and str(b.get("lever_map", "")) == map_id and r.size() == 4 and p.x >= int(r[0]) and p.y >= int(r[1]) and p.x <= int(r[2]) and p.y <= int(r[3]):
			return true
	return false

func validate() -> Array[String]:
	var errs: Array[String] = []
	for b in bosses_cfg.get("bosses", []):
		var bid := str(b.get("id", ""))
		if not monsters.has(bid) or not monsters[bid].is_boss: errs.append("bosses.json: %s is not a boss monster" % bid)
		for k in ["room_map", "lever_map"]:
			if not maps.has(str(b.get(k, ""))): errs.append("bosses.json %s: unknown %s" % [bid, k])
		if b.get("slots", []).size() != 5: errs.append("bosses.json %s: needs 5 slots" % bid)
	for v in vocations.values():
		for s in v.spells:
			if not spells.has(s): errs.append("vocation %s: unknown spell %s" % [v.id, s])
		for slot in v.start_equipment:
			if not items.has(v.start_equipment[slot]): errs.append("vocation %s: unknown start item %s" % [v.id, v.start_equipment[slot]])
		for it in v.start_items:
			if not items.has(str(it.get("id", ""))): errs.append("vocation %s: unknown start item %s" % [v.id, it])
		for sk in skills:
			if not v.skill_rates.has(sk): errs.append("vocation %s: missing skill rate %s" % [v.id, sk])
	for m in monsters.values():
		if m.loot_table != "" and not loot_tables.has(m.loot_table):
			errs.append("monster %s: unknown loot table %s" % [m.id, m.loot_table])
	for lt in loot_tables.values():
		for e in lt.entries:
			if not items.has(str(e.get("item", ""))): errs.append("loot %s: unknown item %s" % [lt.id, e])
	for n in npcs.values():
		for it in n.sells + n.buys:
			if not items.has(str(it)): errs.append("npc %s: unknown item %s" % [n.id, it])
		for q in n.quests:
			if not quests.has(str(q)): errs.append("npc %s: unknown quest %s" % [n.id, q])
	for q in quests.values():
		for o in q.objectives:
			var t := str(o.get("type", ""))
			if t == "kill" and not monsters.has(str(o.get("monster", ""))): errs.append("quest %s: unknown monster" % q.id)
			if t == "collect" and not items.has(str(o.get("item", ""))): errs.append("quest %s: unknown item" % q.id)
			if t == "reach" and not maps.has(str(o.get("map", ""))): errs.append("quest %s: unknown map" % q.id)
			if t == "reach" and o.has("pos") and maps.has(str(o.get("map", ""))):
				var rm: Defs.MapDefinition = maps[str(o["map"])]
				var rp := GridUtil.arr_to_v2i(o["pos"])
				if rp.x < 0 or rp.y < 0 or rp.x >= rm.width or rp.y >= rm.height or not tile_for_symbol(str(rm.rows[rp.y])[rp.x]).walkable:
					errs.append("quest %s: reach pos %s is not a walkable tile of %s" % [q.id, rp, rm.id])
			if t in ["talk", "deliver"]:
				var tn: Defs.NpcDefinition = npcs.get(str(o.get("npc", "")))
				if tn == null: errs.append("quest %s: unknown npc %s" % [q.id, o.get("npc", "")])
				elif o.has("topic") and not tn.topics.has(str(o["topic"])): errs.append("quest %s: npc %s has no topic %s" % [q.id, tn.id, o["topic"]])
				if str(o.get("text", "")) == "" and not o.has("topic"): errs.append("quest %s: %s objective needs the npc's text" % [q.id, t])     # a topic answers by itself
			if t == "deliver" and not items.has(str(o.get("item", ""))): errs.append("quest %s: unknown deliver item" % q.id)
			if t == "flag" and str(o.get("flag", "")) == "": errs.append("quest %s: flag objective without a flag" % q.id)
			if not (t in ["kill", "collect", "reach", "talk", "deliver", "flag"]): errs.append("quest %s: unknown objective type %s" % [q.id, t])
		for it in q.rewards.get("items", []) + q.start_items:
			if not items.has(str(it.get("id", ""))): errs.append("quest %s: unknown reward item" % q.id)
		if not npcs.has(q.giver) or not npcs[q.giver].quests.has(q.id): errs.append("quest %s: giver %s does not offer it" % [q.id, q.giver])
		if q.turn_in != "" and not npcs.has(q.turn_in): errs.append("quest %s: unknown turn-in npc %s" % [q.id, q.turn_in])
		for r in q.requires:
			if not quests.has(str(r)) or str(r) == q.id: errs.append("quest %s: bad requirement %s" % [q.id, r])
		if not (q.kind in ["main", "side", "daily", "story"]): errs.append("quest %s: unknown kind %s" % [q.id, q.kind])
		if q.repeat_hours > 0.0 and not q.repeatable: errs.append("quest %s: repeat_hours needs repeatable" % q.id)
		# outfit rewards (docs/OUTFITS.md): the outfit, or one of its two addons
		var oids := {}
		for o in outfits_cfg.get("outfits", []):
			oids[str(o.get("id", ""))] = (o.get("addons", []) as Array).size()
		if q.rewards.has("outfit") and not oids.has(str(q.rewards["outfit"])):
			errs.append("quest %s: unknown outfit %s" % [q.id, q.rewards["outfit"]])
		if q.rewards.has("addon"):
			var ad = q.rewards["addon"]
			if not (ad is Array and ad.size() == 2 and oids.has(str(ad[0])) and int(ad[1]) >= 1 and int(ad[1]) <= int(oids[str(ad[0])])):
				errs.append("quest %s: bad addon reward %s" % [q.id, ad])
	for o in outfits_cfg.get("outfits", []):
		if bool(o.get("hidden", false)):
			continue      # not in the game yet; its quests are parked (docs/parked/)
		if bool(o.get("test", false)):
			continue      # an art test (the owner's knight, D-134): no quest gives it, a GM unlocks it
		if not bool(o.get("base", false)) and not quests.has(str(o.get("quest", ""))):
			errs.append("outfit %s: unknown quest %s" % [o.get("id", ""), o.get("quest", "")])
		for a in o.get("addons", []):
			if not quests.has(str(a.get("quest", ""))):
				errs.append("outfit %s: addon %s has an unknown quest" % [o.get("id", ""), a.get("name", "")])
	for it in items.values():
		if it.training and not skills.has(it.training.training_skill):
			errs.append("item %s: unknown training skill" % it.id)
	errs.append_array(ItemSets.validate(self))
	for m in maps.values():
		if m.rows.size() != m.height: errs.append("map %s: row count %d != height %d" % [m.id, m.rows.size(), m.height])
		for y in m.rows.size():
			if str(m.rows[y]).length() != m.width: errs.append("map %s: row %d has wrong width" % [m.id, y])
			for ch in str(m.rows[y]):
				if not tiles_by_symbol.has(ch): errs.append("map %s: unknown tile symbol '%s'" % [m.id, ch]); break
		for s in m.spawns:
			if not monsters.has(s.monster): errs.append("map %s: spawn %s unknown monster" % [m.id, s.id])
		for n in m.npcs:
			if not npcs.has(str(n.get("def", ""))): errs.append("map %s: unknown npc %s" % [m.id, n])
		for t in m.teleports:
			if not maps.has(str(t.get("to_map", ""))): errs.append("map %s: teleport to unknown map %s" % [m.id, t])
	errs.append_array(CharmDefs.validate(charms))
	if not maps.has(character.start_map): errs.append("start map missing: %s" % character.start_map)
	return errs
