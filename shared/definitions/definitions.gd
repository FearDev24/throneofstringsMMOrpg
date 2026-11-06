class_name Defs
extends RefCounted
## Typed definition classes for all data-driven content.
## Data files: resources/data/*.json and resources/maps/*.json (see docs/DATA_FORMATS.md).

class TileDefinition:
	var id := ""
	var symbol := "."
	var walkable := true
	var pz := false
	var blocks_projectile := false
	var color := "ff00ff"
	var autoface := false          # wall: client draws "<id>_face" when the tile below is not a wall (2.5D front)
	var vertical_art := false      # client draws "<id>_vert" where the tile runs north-south
	var border := 0                # terrain blend priority: higher terrains spill organic edges onto lower ones (0 = none)
	var ground := ""               # tile id drawn underneath (tiles whose look is a decor sprite, e.g. trees)
	var decor := []                # objects sprite ids; one is chosen per cell and drawn y-sorted (e.g. big trees)
	var art := ""                  # texture id override (reuse another tile's art, e.g. PZ garden grass = grass)
	var floor_anim := ""           # animated floor effect (assets/effects/<id>.png frames): portals, water crests, murk bubbles
	var foam := ""                 # liquids: shore line colour (hex) where ground spills onto them; "" = white surf
	var rare_variant := 0          # 1 in N cells shows the LAST art variant (a feature patch, e.g. a worn paving); 0 = all variants equal
	var height_px := 0             # front-row walls rise this many px above their tile, y-sorted with creatures (depth)
	var index := 0
	static func from_dict(d: Dictionary) -> TileDefinition:
		var o := TileDefinition.new(); DefUtil.fill(o, d); return o

class SkillDefinition:
	var id := ""
	var name := ""
	var kind := "weapon"          # weapon | defense | magic
	var base_tries := 50.0         # tries (or mana, for magic) needed to leave base_level
	var base_level := 10
	var start_level := 10
	static func from_dict(d: Dictionary) -> SkillDefinition:
		var o := SkillDefinition.new(); DefUtil.fill(o, d); return o

class VocationDefinition:
	var id := ""
	var name := ""
	var description := ""
	var sprite := ""
	var base_hp := 100
	var hp_per_level := 10
	var base_mana := 20
	var mana_per_level := 5
	var hp_regen := 1
	var mana_regen := 1
	var skill_rates := {}          # skill_id -> multiplier (1.1 fast ... 3.0 very slow)
	var spells := []
	var weapon_categories := []
	var can_use_shield := true
	var start_items := []          # [{id, count}]
	var start_equipment := {}      # slot -> item id
	var offline_efficiency := 0.5
	var offline_shielding_share := 0.25
	static func from_dict(d: Dictionary) -> VocationDefinition:
		var o := VocationDefinition.new(); DefUtil.fill(o, d); return o
	func skill_rate(skill_id: String) -> float:
		return float(skill_rates.get(skill_id, 2.0))

class WeaponDefinition:
	var category := "sword"        # sword | axe | club | distance | wand
	var attack := 0
	var defense := 0
	var range_tiles := 1
	var element := "physical"
	var two_handed := false
	var ammo_type := ""            # bows need ammo of this type in the ammo slot
	var mana_cost := 0             # wands spend mana per shot (trains magic level)
	var damage := [0, 0]           # fixed range damage for wands
	var hit_chance_bonus := 0
	static func from_dict(d: Dictionary) -> WeaponDefinition:
		var o := WeaponDefinition.new(); DefUtil.fill(o, d); return o
	func skill_id() -> String:
		match category:
			"distance": return "distance"
			"wand": return "magic"
		return category

class ArmorDefinition:
	var slot := "body"
	var armor := 0
	var defense := 0               # shields
	static func from_dict(d: Dictionary) -> ArmorDefinition:
		var o := ArmorDefinition.new(); DefUtil.fill(o, d); return o

class TrainingItemDefinition:
	var training_skill := "sword"
	var charges := 300
	var training_power := 1.0
	var tick_interval_ms := 2000
	var range_tiles := 1
	static func from_dict(d: Dictionary) -> TrainingItemDefinition:
		var o := TrainingItemDefinition.new(); DefUtil.fill(o, d); return o

class ItemDefinition:
	var id := ""
	var name := ""
	var type := "loot"             # weapon|armor|shield|ammo|potion|training|loot|quest
	var icon := ""
	var stackable := false
	var max_stack := 100
	var price := 0                 # NPC sell price (what the player pays) — supply cost
	var value := 0                 # NPC buy price (what the player receives) — loot value
	var level_req := 0
	var vocations := []            # empty = all
	var description := ""
	var consumable := {}           # {heal_hp:[a,b], heal_mana:[a,b], cooldown_ms}
	var ammo := {}                 # {type, attack}
	var weapon: WeaponDefinition = null
	var armor: ArmorDefinition = null
	var training: TrainingItemDefinition = null
	var rune := ""                 # rune items: id of the rune spell they cast
	var rarity := "common"         # common|uncommon|rare|epic|legendary (client look only)
	var fx := ""                   # icon effect in the UI: embers|frost|spark|venom|nature|holy|arcane|bubbles
	var slots := 0                 # containers (backpacks, D-074): how many stacks they hold
	var stack_icons := {}          # min count -> icon: a bigger pile drawn for more coins (D-060)
	var set_id := ""               # filled by GameData from item_sets.json ("" = no set)
	var pet := ""                  # pet tokens (type "pet_token", D-094): the pet unlocked when the token is used
	var cosmetic := ""             # cosmetic tokens (type "cosmetic_token", D-094): the cosmetic unlocked when used
	static func from_dict(d: Dictionary) -> ItemDefinition:
		var o := ItemDefinition.new(); DefUtil.fill(o, d)
		if d.get("weapon") is Dictionary: o.weapon = WeaponDefinition.from_dict(d["weapon"])
		if d.get("armor") is Dictionary: o.armor = ArmorDefinition.from_dict(d["armor"])
		if d.get("training") is Dictionary: o.training = TrainingItemDefinition.from_dict(d["training"])
		if o.icon == "": o.icon = o.id
		return o
	## The icon for a stack of `count` (coins show a pile that grows with the count).
	func icon_for(count: int) -> String:
		var best := icon
		var at := 1
		for k in stack_icons:
			if count >= int(k) and int(k) > at:
				at = int(k)
				best = str(stack_icons[k])
		return best
	func equip_slot() -> String:
		if weapon != null: return "weapon"
		if armor != null: return armor.slot
		if type == "ammo": return "ammo"
		return ""
	func allowed_for(voc_id: String) -> bool:
		return vocations.is_empty() or vocations.has(voc_id)

## A small gear set (item_sets.json, D-044): wearing `pieces` of its items grants `stats`.
class ItemSetDefinition:
	var id := ""
	var name := ""
	var items := []                # item ids, one per equipment slot
	var bonuses := []              # [{pieces, stats {stat: amount}}], ascending pieces
	static func from_dict(d: Dictionary) -> ItemSetDefinition:
		var o := ItemSetDefinition.new(); DefUtil.fill(o, d); return o

class LootTableDefinition:
	var id := ""
	var gold := [0, 0]
	var gold_chance := 1.0
	var entries := []              # [{item, chance, min, max}]
	static func from_dict(d: Dictionary) -> LootTableDefinition:
		var o := LootTableDefinition.new(); DefUtil.fill(o, d); return o

class MonsterDefinition:
	var bestiary_class := ""       # harmless | easy | medium | hard | boss (BestiaryService.CLASSES)
	var walks_on_fields := []      # field elements it walks over although not immune (fire/energy/earth)
	var id := ""
	var name := ""
	var sprite := ""
	var size := 16
	var hp := 10
	var xp := 1
	var step_ms := 400
	var attack := [0, 1]           # damage roll range
	var attack_range := 1
	var attack_interval_ms := 2000
	var attack_element := "physical"
	var defense := 0
	var armor := 0
	var resistances := {}          # element -> fraction (0.2 = 20% less, -0.5 = 50% more)
	var aggro_radius := 5
	var leash_radius := 10
	var loot_table := ""
	var abilities := []            # [{type:"aoe", radius, damage:[a,b], interval_ms, element}]
	var is_boss := false
	var aggressive := true
	var stationary := false        # never walks (practice dummies): no wandering, no chasing
	## Pursuit profile (D-084, docs/MONSTERS.md "Lures"): {lose_distance, give_up_ms, max_chase}.
	## The spawn's and the map's profile complete it; empty everywhere = the classic chase.
	var chase := {}
	var keep_distance := 0         # ranged: steps back when a player comes closer than this
	var poison_attack := {}        # {chance, start, total}: a melee hit may poison the player (D-089)
	var description := ""        # bestiary text (shown from stage 1)
	static func from_dict(d: Dictionary) -> MonsterDefinition:
		var o := MonsterDefinition.new(); DefUtil.fill(o, d); return o
	func resistance(element: String) -> float:
		return float(resistances.get(element, 0.0))

class SpellDefinition:
	var id := ""
	var name := ""
	var short := ""                # 3-4 letter button label
	var vocations := []
	var level_req := 1
	var mana := 10
	var cooldown_ms := 2000
	var group := "attack"          # attack | heal | support
	var group_cooldown_ms := 1000
	var type := "target_damage"    # target_damage|wave|beam|circle|front|self_heal|target_heal|party_heal|heal_over_time|buff|party_buff|taunt|conjure
	var fx_tint := ""              # effect colour for spells without an element (D-077: was read from the words)
	var fx_tier := 0               # effect size: -1 lesser, 1 greater, 2 supreme (ids supreme_/greater_ also count)
	var range_tiles := 5
	var radius := 0
	var widths := []               # wave/front: tiles wide per step away from the caster
	var length := 0                # beam length
	var conjure := {}              # {item, count}
	var tick_ms := 2000            # heal_over_time
	var duration_ms := 0
	var element := "physical"
	var formula := "magic"         # magic | weapon
	var base := [5, 10]            # flat part of the min/max roll
	var level_factor := 0.2
	var skill_factor := [1.0, 2.0] # min/max multiplier of magic level (magic) or weapon skill*attack/20 (weapon)
	var buff := {}                 # {stat, amount, duration_ms}
	var aggressive := true
	# ---- runes (docs/RUNES.md): cast from a rune item at a tile or creature, never typed
	var rune := false
	var ml_req := 0
	var area := ""                 # classic SQM shape from areas.json (overrides radius/widths/length)
	var field := {}                # bomb/wall: {damage:[a,b], tick_ms, duration_ms, sprite}
	var slow := {}                 # paralyze: {factor, duration_ms}
	var barrier := {}              # barrier: {duration_ms, blocks_projectiles, sprite}
	static func from_dict(d: Dictionary) -> SpellDefinition:
		var o := SpellDefinition.new(); DefUtil.fill(o, d)
		if o.short == "": o.short = o.name.substr(0, 3)
		return o
	func needs_enemy_target() -> bool:
		return type == "target_damage" or type == "aoe_target"
	func is_area() -> bool:
		return type in ["wave", "beam", "circle", "front"]

class QuestDefinition:
	var id := ""
	var name := ""
	var giver := ""                # npc id
	var description := ""
	var level_req := 0
	var objectives := []           # [{type:"kill",monster,count}|{type:"collect",item,count}|{type:"reach",map,pos?,radius?,label?}
	                               #  |{type:"talk",npc,topic?,text}|{type:"deliver",npc,item,count,text}]
	var rewards := {}              # {xp, gold, items:[{id,count}]}
	var repeatable := false
	var repeat_hours := 0.0        # repeatable quests: wall-clock wait after a turn-in (daily tasks); 0 = none
	var kind := "side"             # main | side | daily (quest log grouping)
	var requires := []             # quest ids that must be done first (a chain unlocks step by step)
	var turn_in := ""              # npc id that takes the quest back; "" = the giver
	var paused := false            # D-085: not offered for now (its boss waits for a dungeon); an active one keeps its progress
	var start_items := []          # [{id,count}] handed over on accept (letters, rubbings to deliver)
	var accept_text := ""          # what the giver says on accept / the turn-in NPC on completion
	var complete_text := ""
	func ender() -> String:
		return turn_in if turn_in != "" else giver
	static func from_dict(d: Dictionary) -> QuestDefinition:
		var o := QuestDefinition.new(); DefUtil.fill(o, d); return o

class NpcDefinition:
	var id := ""
	var name := ""
	var sprite := ""
	var greeting := ""
	var topics := {}               # keyword -> text
	var sells := []                # item ids sold to players (priced by item.price)
	var buys := []                 # item ids bought from players (priced by item.value)
	var quests := []
	var talk_range := 3
	var wander_radius := 2         # tiles an NPC may stroll away from its spawn (0 = stands still)
	var hunt_tasks := false        # Huntmaster: gives hunting tasks and sells the rank shop (HuntService)
	var banker := false            # changes Gold <-> Platinum <-> Crystal Marks (NpcService.change, D-060)
	static func from_dict(d: Dictionary) -> NpcDefinition:
		var o := NpcDefinition.new(); DefUtil.fill(o, d); return o

class SpawnDefinition:
	var id := ""
	var monster := ""
	var center := Vector2i.ZERO
	var radius := 3
	var count := 1
	var respawn_seconds := 60
	var block_radius := -1          # -1 = CombatConfig.respawn_block_radius_tiles
	var chase := {}                 # pursuit profile for this spawn's monsters (D-084)
	static func from_dict(d: Dictionary) -> SpawnDefinition:
		var o := SpawnDefinition.new(); DefUtil.fill(o, d); return o

class MapDefinition:
	var id := ""
	var name := ""
	var area_type := "hunt"        # town | hunt | cave | dungeon | boss
	var width := 0
	var height := 0
	var rows := []                 # one character per cell (ASCII, or beyond it: docs/TILE_KIT.md), resolved through tiles.json
	var spawn_point := Vector2i.ZERO
	## Where a brand-new character wakes (Chapter I: in front of the Great Portal). (-1, -1) = the
	## spawn point. Deaths still wake at the spawn point (the temple).
	var arrival_point := Vector2i(-1, -1)
	var floor_marks := []          # [{kind, x, y}] client-only marks on the floor (the sanctuary's rune circle)
	var npcs := []                 # [{def, pos}]
	var objects := []              # [{type, pos}] training_dummy | training_statue | depot
	var teleports := []            # [{pos, to_map, to_pos}]
	var spawns: Array = []         # Array[SpawnDefinition]
	var ambient := []              # optional [r, g, b] world tint; default by area_type (client)
	var roofs := []                # [{x, y, w, h, style}] client-only: drawn over houses, hidden while the player is inside
	var decor := []                # [{sprite, x, y, w, h}] client-only big sprites (fountain...); tiles below carry collision
	var monster_block := []        # [[x0, y0, x1, y1]] areas monsters never enter (D-084)
	var chase := {}                # pursuit profile for every monster of this map (D-084)
	var torch := {}                # client-only: the region's wall light {sprite, color: [r, g, b]} (D-089)
	var heights := []              # client-only: one digit per cell, the terrace it stands on (mountains, D-122)
	static func from_dict(d: Dictionary) -> MapDefinition:
		var o := MapDefinition.new(); DefUtil.fill(o, d)
		o.spawns = []
		for s in d.get("spawns", []):
			if s is Dictionary: o.spawns.append(SpawnDefinition.from_dict(s))
		if o.height == 0: o.height = o.rows.size()
		if o.width == 0 and o.rows.size() > 0: o.width = str(o.rows[0]).length()
		return o
	func char_at(p: Vector2i) -> String:
		if p.y < 0 or p.y >= rows.size(): return ""
		var row: String = rows[p.y]
		if p.x < 0 or p.x >= row.length(): return ""
		return row[p.x]

## Character creation rules ("CharacterDefinition" in the master spec).
class CharacterDefinition:
	var name_min := 3
	var name_max := 16
	var name_regex := "^[A-Za-z][A-Za-z ]*[A-Za-z]$"
	var max_characters_per_account := 5
	var start_map := "town"
	var start_gold := 100
	var home_map := "town"
	static func from_dict(d: Dictionary) -> CharacterDefinition:
		var o := CharacterDefinition.new(); DefUtil.fill(o, d); return o
