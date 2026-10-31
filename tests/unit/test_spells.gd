extends TestCase
## Class spell kit: area shapes, heal over time, mana ward, damage reduction, taunt, conjure,
## haste and party buffs. Casting from hotkeys for every spell: test_spell_hotkeys.gd.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()
	tw.gs.monster_ai.enabled = false
	tw.clear_monsters("greenwood")

func _hit(m: ServerMonster) -> bool:
	return m.hp < m.max_hp

func test_every_vocation_has_a_kit_of_real_spells() -> void:
	var gd := tw.gs.data
	for vid in ["warrior", "archer", "mage", "cleric"]:
		assert_gt(gd.vocations[vid].spells.size(), 8, "%s kit size" % vid)
		var names := {}
		for sid in gd.vocations[vid].spells:
			assert_true(gd.spells.has(sid), "%s: %s exists" % [vid, sid])
			var s: Defs.SpellDefinition = gd.spells[sid]
			assert_false(names.has(s.name), "%s: spell names are unique in the kit" % vid)
			names[s.name] = true
			assert_true(s.vocations.has(vid), "%s lists %s" % [sid, vid])

func test_wave_covers_cone_in_look_direction() -> void:
	var p := tw.spawn_player("Waver", "mage", "greenwood", Vector2i(6, 31), 18)
	p.look_dir = Vector2i(1, 0)
	var near := tw.spawn_monster("rat", "greenwood", Vector2i(7, 31))
	var wing := tw.spawn_monster("rat", "greenwood", Vector2i(8, 30))
	var tip := tw.spawn_monster("rat", "greenwood", Vector2i(9, 32))
	var behind := tw.spawn_monster("rat", "greenwood", Vector2i(5, 31))
	var far_end := tw.spawn_monster("rat", "greenwood", Vector2i(10, 33))    # 5-wide last row
	var past := tw.spawn_monster("rat", "greenwood", Vector2i(11, 31))
	var side := tw.spawn_monster("rat", "greenwood", Vector2i(7, 32))
	tw.send(p, {"t": Proto.C_CAST, "spell": "flame_wave"})
	assert_true(_hit(near) and _hit(wing) and _hit(tip) and _hit(far_end), "classic fire-wave cone 1-3-3-5 hit")
	assert_false(_hit(behind), "nothing behind the caster")
	assert_false(_hit(past), "wave length is 4")
	assert_false(_hit(side), "first step is 1 tile wide")
	var tiles: Array = []
	for fx in tw.msgs(p, Proto.S_FX):
		if fx["type"] == "spell": tiles = fx["tiles"]
	assert_eq(tiles.size(), 12 * 2, "fx carries the 12 covered tiles")

func test_beam_stops_at_obstacles_and_turns_to_target() -> void:
	var p := tw.spawn_player("Beamer", "mage", "greenwood", Vector2i(12, 32), 23)
	p.look_dir = Vector2i(1, 0)
	var front := tw.spawn_monster("rat", "greenwood", Vector2i(12, 31))
	var behind_tree := tw.spawn_monster("rat", "greenwood", Vector2i(12, 29))   # tree at (12,30)
	tw.send(p, {"t": Proto.C_TARGET, "id": front.id})
	tw.send(p, {"t": Proto.C_CAST, "spell": "arc_beam"})
	assert_eq(p.look_dir, Vector2i(0, -1), "turned toward the target")
	assert_true(_hit(front), "beam hit")
	assert_false(_hit(behind_tree), "beam blocked by the tree")

## D-077: spells come from hotkeys (C_CAST with the spell id). The targeted heal that used
## to be typed as words + "Name" is the hotkey on the friendly target.
func test_hotkey_attack_and_targeted_heal_on_a_friend() -> void:
	var m := tw.spawn_player("Hotkey", "mage", "greenwood", Vector2i(10, 31), 8)
	var rat := tw.spawn_monster("rat", "greenwood", Vector2i(12, 31))
	tw.send(m, {"t": Proto.C_TARGET, "id": rat.id})
	tw.clear_msgs()
	tw.send(m, {"t": Proto.C_CAST, "spell": "ember_lance", "target": 0})   # the hotkey, on the current target
	assert_true(_hit(rat) or not rat.is_alive(), "the hotkey cast Ember Lance at the target")
	for msg in tw.msgs(m, Proto.S_MSG):
		assert_ne(str(msg["ch"]), "spell", "no incantation is said")
	var c := tw.spawn_player("Healer", "cleric", "greenwood", Vector2i(10, 33), 20)
	var w := tw.spawn_player("Hurt Guy", "warrior", "greenwood", Vector2i(13, 33), 20)
	w.hp = 30
	tw.send(c, {"t": Proto.C_FRIENDLY_TARGET, "id": w.id})
	tw.send(c, {"t": Proto.C_CAST, "spell": "mend_ally", "target": 0})
	assert_gt(w.hp, 30, "Mend Ally healed the friendly target")
	tw.advance(500)
	var mana := m.mana
	tw.send(m, {"t": Proto.C_CAST, "spell": "flame_wave", "target": 0})
	assert_eq(m.mana, mana, "a level-locked spell does nothing")

func test_heal_over_time_ticks() -> void:
	var a := tw.spawn_player("Hot", "warrior", "greenwood", Vector2i(10, 31), 50)
	var b := tw.spawn_player("Cold", "warrior", "greenwood", Vector2i(10, 33), 50)
	a.hp = 100
	b.hp = 100
	tw.send(a, {"t": Proto.C_CAST, "spell": "second_wind"})
	assert_eq(a.hp, 100, "no instant heal")
	tw.advance(6100)
	assert_ge(a.hp - b.hp, 3 * 8, "three ticks of 8+")
	tw.advance(60000)
	assert_true(a.hots.is_empty(), "expires")

func test_mana_ward_absorbs_with_mana() -> void:
	var p := tw.spawn_player("Warded", "mage", "greenwood", Vector2i(10, 31), 14)
	var rat := tw.spawn_monster("rat", "greenwood", Vector2i(11, 31))
	tw.send(p, {"t": Proto.C_CAST, "spell": "mana_ward"})
	var hp := p.hp
	var mana := p.mana
	tw.gs.combat.damage_player(p, 40, rat)
	assert_eq(p.hp, hp, "hp untouched")
	assert_eq(p.mana, mana - 40, "mana paid")
	p.mana = 10
	tw.gs.combat.damage_player(p, 40, rat)
	assert_eq(p.mana, 0)
	assert_eq(p.hp, hp - 30, "overflow goes to hp")

func test_iron_bastion_reduces_damage() -> void:
	var p := tw.spawn_player("Bastion", "warrior", "greenwood", Vector2i(10, 31), 55)
	var rat := tw.spawn_monster("rat", "greenwood", Vector2i(11, 31))
	tw.send(p, {"t": Proto.C_CAST, "spell": "iron_bastion"})
	var hp := p.hp
	tw.gs.combat.damage_player(p, 100, rat)
	assert_eq(hp - p.hp, 65, "-35% damage taken")

func test_taunt_pulls_monsters() -> void:
	var w := tw.spawn_player("Tank", "warrior", "greenwood", Vector2i(10, 31), 20)
	var c := tw.spawn_player("Squishy", "cleric", "greenwood", Vector2i(13, 31), 20)
	var wolf := tw.spawn_monster("wolf", "greenwood", Vector2i(11, 32))      # in the 3x3 around the tank
	var far := tw.spawn_monster("wolf", "greenwood", Vector2i(12, 31))       # 2 tiles away: outside
	wolf.target_id = c.id
	far.target_id = c.id
	tw.send(w, {"t": Proto.C_CAST, "spell": "taunt"})
	assert_eq(wolf.target_id, w.id, "wolf in radius switches to the taunter")
	assert_eq(far.target_id, c.id, "wolf out of radius keeps its target")

func test_summon_arrows_conjures_ammo() -> void:
	var p := tw.spawn_player("Fletch", "archer", "town", Vector2i(-1, -1), 1)
	var n := tw.gs.inventory.count_item(p, "arrow")
	tw.send(p, {"t": Proto.C_CAST, "spell": "summon_arrows"})
	assert_eq(tw.gs.inventory.count_item(p, "arrow"), n + 30)

func test_haste_speeds_up_steps() -> void:
	var p := tw.spawn_player("Runner", "archer", "greenwood", Vector2i(10, 31), 14)
	var base := tw.gs.combat.player_step_ms(p)
	tw.send(p, {"t": Proto.C_CAST, "spell": "quick_step"})
	assert_lt(tw.gs.combat.player_step_ms(p), base, "faster with Quick Step")

func test_rally_boosts_party_skills() -> void:
	var w := tw.spawn_player("Leader", "warrior", "greenwood", Vector2i(10, 31), 32)
	var a := tw.spawn_player("Buddy", "archer", "greenwood", Vector2i(12, 31), 32)
	var alone := tw.spawn_player("Loner", "archer", "greenwood", Vector2i(11, 33), 32)
	tw.gs.party.invite(w, a.id)
	tw.gs.party.accept(a, w.id)
	var d0 := tw.gs.combat.effective_skill(a, "distance")
	tw.send(w, {"t": Proto.C_CAST, "spell": "rally"})
	assert_eq(tw.gs.combat.effective_skill(a, "distance"), d0 + 3, "party member buffed")
	assert_eq(tw.gs.combat.effective_skill(w, "sword"), w.skill_level("sword") + 3, "caster buffed")
	assert_eq(tw.gs.combat.effective_skill(alone, "distance"), alone.skill_level("distance"), "non-member untouched")

func test_default_spell_bar_fits_level() -> void:
	var gd := tw.gs.data
	var bar := GameHud.default_bar(gd.vocations["mage"], 1)
	assert_eq(bar, ["patch_up"], "level 1 mage only knows Patch Up")
	bar = GameHud.default_bar(gd.vocations["mage"], 30)
	assert_eq(bar.size(), 6)
	for sid in bar:
		assert_true(gd.spells[sid].level_req <= 30, "%s castable at 30" % sid)
	assert_true(bar.has("supreme_healing"), "newest heal on the bar")
	assert_true(bar.has("great_arc_beam"), "newest attack on the bar")


func test_hotkey_slots_convert_old_spell_bars() -> void:
	# old saves were plain spell ids; new slots are {t, id} (spell / item / action)
	assert_eq(GameHud._norm_slot("patch_up"), {"t": "spell", "id": "patch_up"})
	assert_eq(GameHud._norm_slot(""), {"t": "", "id": ""})
	assert_eq(GameHud._norm_slot({"t": "item", "id": "mana_potion"}), {"t": "item", "id": "mana_potion"})
	# PC defaults keep the old fixed buttons on their old keys
	assert_eq(GameHud.PC_SLOTS, GameHud.DEFAULT_KEYS.size(), "one default key per slot")
	assert_eq(GameHud.SPELL_SLOTS + GameHud.PC_DEFAULT_ACTIONS.size(), GameHud.PC_ROW, "the first row: spells, then the actions")
	assert_eq(GameHud.PC_SLOTS, GameHud.PC_ROW * 2, "layout C: two rows")
	var seen := {}
	for k in GameHud.DEFAULT_KEYS:
		assert_false(seen.has(k), "default key %s used once" % OS.get_keycode_string(k))
		seen[k] = true
	for a in GameHud.PC_DEFAULT_ACTIONS:
		assert_true(GameHud.ACTIONS.has(a), "default action %s exists" % a)
	for k in GameHud.DEFAULT_KEYS:
		assert_false(k in GameHud.RESERVED_KEYS, "default key %s is bindable" % OS.get_keycode_string(k))

func test_attack_combo_rewards_rotation() -> void:
	var p := tw.spawn_player("Comboist", "mage", "greenwood", Vector2i(-1, -1), 60)
	var sp: Dictionary = tw.gs.data.spells
	var ss := tw.gs.spells
	assert_eq(ss._combo(p, sp["ember_lance"], 1000), 1.0, "first attack: no bonus")
	assert_near(ss._combo(p, sp["shock_lance"], 3000), 1.05, 0.001, "a different spell within 4 s: x2")
	assert_near(ss._combo(p, sp["death_lance"], 5000), 1.10, 0.001, "x3")
	assert_near(ss._combo(p, sp["spark"], 7000), 1.15, 0.001, "x4")
	assert_near(ss._combo(p, sp["ember_lance"], 9000), 1.15, 0.001, "capped at x4")
	assert_eq(ss._combo(p, sp["ember_lance"], 11000), 1.0, "the same spell twice resets the combo")
	assert_eq(ss._combo(p, sp["shock_lance"], 20000), 1.0, "a pause over 4 s resets the combo")
	assert_eq(ss._combo(p, sp["supreme_healing"], 20500), 1.0, "heals never count")

func test_attack_cooldowns_follow_the_tiers() -> void:
	var sp: Dictionary = tw.gs.data.spells
	var allowed := [2000, 4000, 8000, 24000, 40000]
	for s in sp.values():
		if s.group == "attack":
			assert_true(s.cooldown_ms in allowed, "%s cooldown %d is one of the tiers" % [s.id, s.cooldown_ms])
	assert_eq(sp["sky_wrath"].cooldown_ms, 40000, "area ultimate")
	assert_eq(sp["supreme_ember_lance"].cooldown_ms, 24000, "supreme strike")

func test_turn_in_place_aims_the_wave() -> void:
	# Shift + direction (C_TURN): face a side without stepping; the wave goes that way
	var p := tw.spawn_player("Turner", "mage", "greenwood", Vector2i(6, 31), 18)
	p.look_dir = Vector2i(1, 0)
	var before := p.pos
	tw.send(p, {"t": Proto.C_TURN, "d": Fe4rConst.Dir.LEFT})
	assert_eq(p.pos, before, "turning does not move")
	assert_eq(p.look_dir, Vector2i(-1, 0), "faces left")
	assert_true(p.facing_left, "the sprite flips too")
	tw.send(p, {"t": Proto.C_TURN, "d": Fe4rConst.Dir.UP_LEFT})
	assert_eq(p.look_dir, Vector2i(-1, 0), "a diagonal is not a facing")
	tw.send(p, {"t": Proto.C_TURN, "d": Fe4rConst.Dir.UP})
	assert_eq(p.look_dir, Vector2i(0, -1))
	var above := tw.spawn_monster("rat", "greenwood", Vector2i(6, 30))
	var right := tw.spawn_monster("rat", "greenwood", Vector2i(7, 31))
	tw.send(p, {"t": Proto.C_CAST, "spell": "flame_wave"})
	assert_true(_hit(above), "the wave goes where the character turned")
	assert_false(_hit(right), "not the old direction")
	tw.advance(200)
	var lk = null
	for m in tw.msgs(p, Proto.S_SELF):
		if m["self"].has("look"): lk = m["self"]["look"]
	assert_eq(lk, [0, -1], "the client is told the facing (for the arrow)")
