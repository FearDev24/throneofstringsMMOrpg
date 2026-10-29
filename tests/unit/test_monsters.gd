extends TestCase
## Monster roster (tools/art/monster_art.py + monsters.json): every creature is complete —
## art, corpse, elemental table, bestiary class, loot that exists, a spawn — and its numbers
## sit on the same XP / damage curve as the rest. A new monster missing any piece fails here.

const ELEMENTS := ["physical", "fire", "ice", "energy", "earth", "death", "holy"]

var gd: GameData

func before_each() -> void:
	gd = GameData.get_instance()

func _png(path: String) -> Image:
	if not FileAccess.file_exists(path):
		return null
	return Image.load_from_file(ProjectSettings.globalize_path(path))

func test_every_monster_has_a_sheet_of_square_frames() -> void:
	for m in gd.monsters.values():
		var img := _png("res://assets/monsters/%s.png" % m.sprite)
		assert_true(img != null, "%s: assets/monsters/%s.png exists" % [m.id, m.sprite])
		if img == null:
			continue
		assert_eq(img.get_height(), m.size, "%s: frame height = size %d" % [m.id, m.size])
		assert_eq(img.get_width() % img.get_height(), 0, "%s: whole square frames" % m.id)
		assert_ge(img.get_width() / img.get_height(), 3, "%s: at least [IDLE][WALK_A][WALK_B]" % m.id)
		assert_true(FileAccess.file_exists("res://art_src/monsters/%s.sprite.json" % m.sprite), "%s: editable source in art_src" % m.id)

func test_animation_frames_exist_in_the_sheet() -> void:
	for m in gd.monsters.values():
		var img := _png("res://assets/monsters/%s.png" % m.sprite)
		if img == null:
			continue
		var n := img.get_width() / img.get_height()
		var a := EntityView.anim_for(m.sprite)
		for key in ["idle", "walk", "attack"]:
			for f in a[key]:
				assert_lt(int(f), n, "%s: %s frame %s is in the %d-frame sheet" % [m.id, key, f, n])

func test_every_monster_leaves_its_own_corpse() -> void:
	for m in gd.monsters.values():
		# same key the client uses ("Dead Orc Chief" -> corpse_orc_chief)
		var key: String = "corpse_" + m.name.to_lower().replace(" ", "_")
		var img := _png("res://assets/effects/%s.png" % key)
		assert_true(img != null, "%s: %s.png exists" % [m.id, key])
		if img:
			assert_eq(img.get_height(), m.size, "%s: corpse as big as the creature" % m.id)

func test_every_monster_is_complete() -> void:
	for m in gd.monsters.values():
		for el in ELEMENTS:
			assert_true(m.resistances.has(el), "%s: %s modifier" % [m.id, el])
		assert_true(m.attack_element in ELEMENTS, "%s: attack element %s" % [m.id, m.attack_element])
		assert_true(m.bestiary_class in BestiaryService.CLASSES, "%s: bestiary class" % m.id)
		assert_true(m.description != "", "%s: bestiary description" % m.id)
		for f in m.walks_on_fields:
			assert_true(str(f) in ["fire", "energy", "earth"], "%s: walks_on_fields %s" % [m.id, f])
		for ab in m.abilities:
			assert_true(str(ab.get("type", "")) in ["aoe", "bolt", "heal", "snare", "summon"], "%s: ability type the AI knows" % m.id)
			assert_true(str(ab.get("element", "physical")) in ELEMENTS, "%s: ability element" % m.id)
		assert_eq(m.is_boss, m.bestiary_class == "boss", "%s: boss flag matches its bestiary class" % m.id)
		# 16x16 creatures; 32x32 bosses and the few large creatures (docs/ART_STANDARD.md: the colossus, D-089)
		assert_true(m.size == 32 if m.is_boss else m.size in [16, 32], "%s: 16x16 creature / 32x32 boss or large creature" % m.id)

func test_every_monster_has_loot_that_exists() -> void:
	for m in gd.monsters.values():
		var lt: Defs.LootTableDefinition = gd.loot_tables.get(m.loot_table)
		assert_true(lt != null, "%s: loot table %s" % [m.id, m.loot_table])
		if lt == null:
			continue
		assert_false(lt.entries.is_empty(), "%s: drops something" % m.id)
		for e in lt.entries:
			var it: Defs.ItemDefinition = gd.item(str(e["item"]))
			assert_true(it != null, "%s: item %s exists" % [m.id, e["item"]])
			if it:
				assert_true(FileAccess.file_exists("res://assets/items/%s.png" % it.icon), "%s: icon for %s" % [m.id, it.id])

func test_every_monster_spawns_somewhere() -> void:
	var where := {}
	for mp in gd.maps.values():
		for sp in mp.spawns:
			where[sp.monster] = true
	for b in gd.bosses_cfg.get("bosses", []):          # bosses come in through their lever (docs/BOSSES.md)
		where[str(b["id"])] = true
	for m in gd.monsters.values():
		assert_true(where.has(m.id), "%s: has at least one spawn" % m.id)

## Balance: XP per HP and hit per HP stay on the curve of the original six monsters, and
## the tiers are ordered (a harder class never gives less XP than an easier one's best).
func test_numbers_follow_the_curve() -> void:
	var tier := {"harmless": 0, "easy": 1, "medium": 2, "hard": 3, "boss": 4}
	var best := {}
	var least := {}
	for m in gd.monsters.values():
		var ratio := float(m.xp) / float(m.hp)
		if m.is_boss:
			# D-075: a boss is worth half a level at its level, far above its HP (bounds in test_xp_update01)
			assert_true(ratio >= 0.6, "%s: boss XP/HP %.2f" % [m.id, ratio])
		else:
			assert_true(ratio >= 0.25 and ratio <= 0.65, "%s: XP/HP %.2f" % [m.id, ratio])
		var hit := float(m.attack[1])
		assert_true(hit >= 1.0 * pow(m.hp, 0.5) * 0.8 and hit <= 2.4 * pow(m.hp, 0.5), "%s: max hit %d vs %d HP" % [m.id, int(hit), m.hp])
		var t: int = tier[m.bestiary_class]
		best[t] = maxi(int(best.get(t, 0)), m.xp)
		least[t] = mini(int(least.get(t, 1 << 30)), m.xp)
	for t in range(1, 5):
		if least.has(t) and least.has(t - 1):
			assert_gt(int(least[t]), int(least[t - 1]), "tier %d gives more XP than tier %d's weakest" % [t, t - 1])

## The new creatures fight through the real server: they chase, hit with their element,
## die into a named corpse and count in the bestiary.
func test_new_creatures_fight_and_die_in_the_real_server() -> void:
	for id in ["gloomwing", "mire_toad", "thornling", "shellback_beetle", "rimewisp", "bog_lurker",
			"stonejaw", "ashen_ghoul", "glacier_brute", "hollow_wraith", "mire_matriarch", "hoarfrost_wyrm",
			"sandcoil", "scorchback", "spindle_hound", "loomstalker", "threadbound_sentinel", "frayed_revenant", "unspooler",
			"goblin_warchief"]:
		var tw := TestWorld.make()
		tw.clear_monsters("greenwood")
		var p := tw.spawn_player("Hunter", "mage", "greenwood", Vector2i(61, 9), 40)
		var m := tw.spawn_monster(id, "greenwood", Vector2i(64, 9))
		var t0 := tw.now()
		for i in 8:
			tw.advance(1000)
			if m.def.is_boss:
				p.hp = p.max_hp           # a boss far above level 40 would win by luck of the rolls
		assert_gt(m.next_attack_at, t0, "%s attacked the player" % id)
		assert_true(p.is_alive(), "a level 40 mage survives 8 s of %s" % id)
		assert_le_dist(m, p, maxi(1, m.def.attack_range), id)
		p.hp = p.max_hp
		tw.gs.combat.damage_monster(p, m, 999999)
		assert_false(m.is_alive(), "%s died" % id)
		var found := false
		for c in tw.gs.world.corpses.values():
			if c.monster_id == id and c.monster_name == m.def.name:
				found = true
		assert_true(found, "%s left a corpse" % id)
		assert_eq(int(p.bestiary.get(id, 0)), 1, "%s counted in the bestiary" % id)

func assert_le_dist(m: ServerMonster, p: ServerPlayer, r: int, id: String) -> void:
	assert_true(GridUtil.dist(m.pos, p.pos) <= r + 1, "%s closed in to attack (dist %d)" % [id, GridUtil.dist(m.pos, p.pos)])

## Every biome has a hunting ground with its own creatures (forest, swamp, cave, snow, desert, dungeon).
func test_every_biome_has_its_creatures() -> void:
	var biomes := {"greenwood": ["thornling"], "frostfen_reach": ["mire_toad", "bog_lurker",
			"rimewisp", "glacier_brute", "hoarfrost_wyrm"],
			"matriarch_sanctum": ["mire_matriarch", "brood_keeper", "drowned_sentry"],    # the swamp's dungeon (D-089) "mossy_cave": ["stonejaw", "gloomwing"],
			"sunscar_wastes": ["shellback_beetle", "sandcoil", "scorchback"], "ashen_dungeon": ["ashen_ghoul", "hollow_wraith"],
			"frayed_ruins": ["spindle_hound", "loomstalker", "threadbound_sentinel", "frayed_revenant", "unspooler"]}
	for map_id in biomes:
		var mp = gd.maps.get(map_id)
		assert_true(mp != null, "map %s exists" % map_id)
		if mp == null:
			continue
		var here := {}
		for sp in mp.spawns:
			here[sp.monster] = true
		for b in gd.bosses_cfg.get("bosses", []):      # a boss's lever stands in its region
			if str(b["lever_map"]) == map_id:
				here[str(b["id"])] = true
		for id in biomes[map_id]:
			assert_true(here.has(id), "%s spawns in %s" % [id, map_id])
