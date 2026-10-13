extends TestCase
## Spells are cast from hotkeys and the spell book only (D-077): the hotkey sends C_CAST with the
## spell id (GameHud._cast_spell) and runes C_USE_RUNE with the item (GameHud.use_rune). Every
## spell of every vocation is cast here through that same message, with mana, cooldown, range
## and what another player sees checked. Typed words cast nothing any more.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()
	tw.gs.monster_ai.enabled = false
	tw.clear_monsters("greenwood")

func _fx_spells(p: ServerPlayer, spell_id: String) -> int:
	var n := 0
	for m in tw.msgs(p, Proto.S_FX):
		if m["type"] == "spell" and str(m.get("spell", "")) == spell_id:
			n += 1
	return n

func _ready_to_cast(p: ServerPlayer) -> void:
	p.cooldowns.clear()
	p.mana = p.max_mana
	p.hp = p.max_hp

func test_every_spell_of_every_vocation_works_from_a_hotkey() -> void:
	var gd := tw.gs.data
	for vid in ["warrior", "archer", "mage", "cleric"]:
		var p := tw.spawn_player("Caster" + vid.capitalize(), vid, "greenwood", Vector2i(10, 31), 1)
		var watcher := tw.spawn_player("Watch" + vid.capitalize(), "warrior", "greenwood", Vector2i(10, 33), 1)
		tw.gs.experience.set_level(p, 200)                  # every spell of the kit unlocked
		assert_gt(gd.vocations[vid].spells.size(), 8, "%s kit size" % vid)
		for sid in gd.vocations[vid].spells:
			var s: Defs.SpellDefinition = gd.spells[sid]
			tw.advance(250)        # a player presses keys over time (the server drops > 40 messages a second)
			_ready_to_cast(p)
			var target := 0
			if s.type == "target_damage":
				var m := tw.spawn_monster("threadbound_sentinel", "greenwood", Vector2i(11, 31))
				target = m.id
			if s.type == "conjure":
				p.inventory.clear()
				if str(s.conjure.get("uses", "")) != "":
					tw.gs.inventory.add_item(p, str(s.conjure["uses"]), 1)
			var mana0 := p.mana
			var seen0 := _fx_spells(watcher, sid)
			tw.send(p, {"t": Proto.C_CAST, "spell": sid, "target": target})   # what the hotkey sends
			assert_eq(mana0 - p.mana, s.mana, "%s (%s): the hotkey cast spends its mana" % [sid, vid])
			assert_gt(int(p.cooldowns.get(sid, 0)), tw.gs.now_ms, "%s: on cooldown after the cast" % sid)
			assert_eq(_fx_spells(watcher, sid), seen0 + 1, "%s: another player nearby sees it" % sid)
			# the same hotkey again at once: exhausted, nothing spent
			var mana1 := p.mana
			tw.send(p, {"t": Proto.C_CAST, "spell": sid, "target": target})
			assert_eq(p.mana, mana1, "%s: a second cast during the cooldown spends nothing" % sid)
			for c in tw.gs.world.get_map("greenwood").creatures.values():
				if c is ServerMonster:
					tw.gs.world.remove_creature(c)

func test_hotkey_cast_checks_mana_range_level_and_vocation() -> void:
	var p := tw.spawn_player("Rules", "mage", "greenwood", Vector2i(10, 31), 20)
	var far := tw.spawn_monster("orc", "greenwood", Vector2i(18, 31))      # 8 SQM away
	_ready_to_cast(p)
	var mana0 := p.mana
	tw.send(p, {"t": Proto.C_CAST, "spell": "ember_lance", "target": far.id})
	assert_eq(p.mana, mana0, "out of range: nothing spent")
	assert_eq(far.hp, far.max_hp, "and no damage")
	var near := tw.spawn_monster("orc", "greenwood", Vector2i(12, 31))
	tw.send(p, {"t": Proto.C_CAST, "spell": "ember_lance", "target": near.id})
	assert_lt(near.hp, near.max_hp, "in range: damage")
	assert_eq(mana0 - p.mana, tw.gs.data.spells["ember_lance"].mana)
	p.cooldowns.clear()
	p.mana = 0
	tw.send(p, {"t": Proto.C_CAST, "spell": "ember_lance", "target": near.id})
	assert_true(str(tw.last(p, Proto.S_NOTICE)["text"]).contains("mana"), "not enough mana is said")
	p.mana = p.max_mana
	tw.send(p, {"t": Proto.C_CAST, "spell": "supreme_ember_lance", "target": near.id})
	assert_eq(p.mana, p.max_mana, "a spell above the level is refused")
	tw.send(p, {"t": Proto.C_CAST, "spell": "crushing_blow", "target": near.id})
	assert_eq(p.mana, p.max_mana, "another vocation's spell is refused")

func test_rune_hotkey_still_throws_runes() -> void:
	var p := tw.spawn_player("Runer", "mage", "greenwood", Vector2i(10, 31), 40)
	p.skills["magic"]["level"] = 30
	var watcher := tw.spawn_player("RuneWatch", "warrior", "greenwood", Vector2i(10, 33), 1)
	var m := tw.spawn_monster("orc", "greenwood", Vector2i(13, 31))
	tw.gs.inventory.add_item(p, "rune_ember_burst", 3)
	tw.send(p, {"t": Proto.C_USE_RUNE, "item": "rune_ember_burst", "target": m.id})   # the rune hotkey
	assert_eq(tw.gs.inventory.count_item(p, "rune_ember_burst"), 2, "one rune used")
	assert_lt(m.hp, m.max_hp, "the burst hit")
	assert_eq(_fx_spells(watcher, "rune_ember_burst"), 1, "others see the rune")

func test_typed_words_cast_nothing_and_are_plain_chat() -> void:
	var p := tw.spawn_player("Talker", "warrior", "greenwood", Vector2i(10, 31), 20)
	var watcher := tw.spawn_player("Listener", "mage", "greenwood", Vector2i(10, 33), 1)
	_ready_to_cast(p)
	p.hp = 10
	var mana0 := p.mana
	tw.send(p, {"t": Proto.C_CHAT, "ch": "local", "text": "vaen min"})   # Bruise Bane's old words
	assert_eq(p.mana, mana0, "no mana spent")
	assert_eq(p.hp, 10, "no heal")
	assert_eq(_fx_spells(watcher, "bruise_bane"), 0, "no spell")
	var said = tw.last(watcher, Proto.S_MSG)
	assert_true(said != null and str(said["ch"]) == "local" and str(said["text"]) == "vaen min", "it is ordinary chat")
	for msg in tw.msgs(watcher, Proto.S_MSG):
		assert_ne(str(msg.get("ch", "")), "spell", "no incantation channel any more")
	assert_false(tw.gs.spells.has_method("try_words"), "the typed-casting hook is gone")
