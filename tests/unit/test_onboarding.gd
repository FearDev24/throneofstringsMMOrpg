extends TestCase
## Guided start (docs/ONBOARDING.md, D-047): the server-side tutorial state machine walked
## through real intents, its persistence (new, saved and pre-onboarding characters), what a
## client can and cannot do to it, first-time tips and the practice yard's straw dummies.

var tw: TestWorld
var sid := 500

func before_each() -> void:
	tw = TestWorld.make()

func _step(p: ServerPlayer) -> String:
	return TutorialService.step_of(p)

func _tick() -> void:
	tw.advance(TutorialService.CHECK_MS * 2)

func _guide() -> WorldEntities.ServerNpc:
	for c in tw.gs.world.entities.values():
		if c is WorldEntities.ServerNpc and c.def.id == "guide":
			return c
	return null

func _npc(def_id: String) -> WorldEntities.ServerNpc:
	for c in tw.gs.world.entities.values():
		if c is WorldEntities.ServerNpc and c.def.id == def_id:
			return c
	return null

func _dummies() -> Array:
	var out: Array = []
	for c in tw.gs.world.get_map("town").creatures.values():
		if c is ServerMonster and c.def.id == "straw_dummy" and c.is_alive():
			out.append(c)
	return out

func _inv_index(p: ServerPlayer, id: String) -> int:
	for i in p.inventory.size():
		if p.inventory[i]["id"] == id:
			return i
	return -1

## Beats a straw dummy the normal way: stand next to it, target it, let the rounds run.
func _kill_dummy(p: ServerPlayer) -> ServerMonster:
	var d: ServerMonster = _dummies()[0]
	var map := tw.gs.world.get_map("town")
	for off in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		if map.is_walkable(d.pos + off) and not map.is_blocked_for(p, d.pos + off):
			map.move_creature(p, d.pos + off)
			break
	tw.send(p, {"t": Proto.C_TARGET, "id": d.id})
	for i in 60:
		if not d.is_alive():
			break
		tw.advance(500)
	return d

func test_data_is_complete() -> void:
	var gd := tw.gs.data
	var d := Onboarding.data()
	assert_ge(Onboarding.steps().size(), 5, "5+ steps")
	assert_true(Onboarding.step_ids().has("attack") and Onboarding.step_ids().has("equip"), "fight and gear steps")
	assert_true(gd.npcs.has(str(d["guide_npc"])), "guide NPC exists")
	assert_true(gd.monsters.has(str(d["practice_monster"])), "practice monster exists")
	assert_true(gd.items.has(str(d["practice_item"])), "practice item exists")
	assert_ne(gd.item(str(d["practice_item"])).equip_slot(), "", "the practice item can be worn")
	var town: Defs.MapDefinition = gd.maps[str(d["yard"]["map"])]
	var yard := Onboarding.yard_tile()
	var near := false
	for sp in town.spawns:
		if sp.monster == str(d["practice_monster"]) and GridUtil.dist(sp.center, yard) <= sp.radius:
			near = true
			assert_eq(sp.block_radius, 0, "dummies respawn with players standing by")
	assert_true(near, "the yard tile is on the practice spawn")
	for s in Onboarding.steps():
		for key in ["title", "mobile", "pc"]:
			assert_ne(str(s.get(key, "")), "", "%s has %s" % [s["id"], key])
	for voc in gd.vocations:
		var card := Onboarding.vocation_card(voc)
		assert_ne(str(card.get("role", "")), "", "%s card role" % voc)
		assert_ge((card.get("strengths", []) as Array).size(), 2, "%s strengths" % voc)
		var spells: Array = card.get("spells", [])
		assert_true(spells.size() >= 2 and spells.size() <= 3, "%s shows 2-3 signature spells" % voc)
		for sp_id in spells:
			assert_true(gd.spells.has(sp_id) and gd.vocations[voc].spells.has(sp_id), "%s can learn %s" % [voc, sp_id])

func test_new_character_starts_the_tutorial_and_old_saves_do_not() -> void:
	var rec := tw.gs.auth.new_character_record("Fresh", "acc", "mage")
	assert_eq(str(rec["tutorial"]["step"]), "move", "new character starts at step 1")
	assert_eq(ServerPlayer.from_record(rec).tutorial["tips"], [], "no tip read yet")
	# a character saved before onboarding existed has no "tutorial" field at all
	rec.erase("tutorial")
	var old := ServerPlayer.from_record(rec)
	assert_eq(str(old.tutorial["step"]), Onboarding.DONE, "old character: tutorial finished")
	assert_eq((old.tutorial["tips"] as Array).size(), Onboarding.tip_ids().size(), "old character: tips already read")
	# damaged or unknown data never breaks loading
	rec["tutorial"] = {"step": "fly_to_the_moon", "tips": ["low_hp", "low_hp", "bogus", 7]}
	var odd := ServerPlayer.from_record(rec)
	assert_eq(str(odd.tutorial["step"]), Onboarding.DONE, "unknown step = finished")
	assert_eq(odd.tutorial["tips"], ["low_hp"], "unknown and repeated tips dropped")

func test_whole_tutorial_through_real_intents() -> void:
	var town: Defs.MapDefinition = tw.gs.data.maps["town"]
	var p := tw.spawn_player("Rookie", "warrior", "town", town.spawn_point)
	p.quests["awakening"] = {"state": "active", "progress": {}}     # as for every new character
	_tick()
	assert_eq(_step(p), "move")
	# 1. walk (the server moves the character at its own speed)
	tw.send(p, {"t": Proto.C_MOVE, "d": 3})
	tw.advance(1500)
	tw.send(p, {"t": Proto.C_MOVE, "d": 0})
	_tick()
	assert_eq(_step(p), "talk", "walked 3 tiles")
	# 2. talk to Brom first: not the guide, nothing happens; then Wren
	var brom := _npc("merchant")
	tw.gs.world.get_map("town").move_creature(p, brom.pos + Vector2i(0, 2))
	tw.send(p, {"t": Proto.C_NPC_TALK, "npc": brom.id, "topic": ""})
	assert_eq(str(tw.last(p, Proto.S_NPC)["name"]), brom.def.name, "talked to Brom")
	_tick()
	assert_eq(_step(p), "talk", "another NPC does not count")
	var g := _guide()
	tw.gs.world.get_map("town").move_creature(p, town.spawn_point + Vector2i(0, 2))
	tw.send(p, {"t": Proto.C_WALK_TO, "x": g.pos.x, "y": g.pos.y, "r": 1})
	tw.advance(4000)
	tw.send(p, {"t": Proto.C_NPC_TALK, "npc": g.id, "topic": ""})
	assert_eq(_step(p), "herald", "talked to the guide: next, the Herald she speaks of (D-083)")
	assert_eq(str(tw.last(p, Proto.S_TUTORIAL)["step"]), "herald", "client told")
	# 3. the Herald: its three questions, then The Awakening handed in
	_hand_in_awakening(p)
	_tick()
	assert_eq(_step(p), "attack", "The Awakening handed in: now the practice yard")
	# 3. beat a straw dummy in the practice yard
	var d := _kill_dummy(p)
	assert_false(d.is_alive(), "dummy beaten by auto-attack rounds")
	_tick()
	assert_eq(_step(p), "loot")
	var corpse: WorldEntities.Corpse = null
	for c in tw.gs.world.corpses.values():
		if c.monster_id == "straw_dummy":
			corpse = c
	assert_true(corpse != null and corpse.items.any(func(it): return it["id"] == "recruit_cap"), "a Recruit Cap is always in the first dummy")
	# 4. loot
	tw.send(p, {"t": Proto.C_QUICK_LOOT})
	_tick()
	assert_eq(_step(p), "equip")
	# 5. equip
	tw.send(p, {"t": Proto.C_EQUIP, "inv": _inv_index(p, "recruit_cap")})
	_tick()
	assert_eq(str(p.equipment.get("head", {}).get("id", "")), "recruit_cap")
	assert_eq(_step(p), "use")
	# 6. drink a potion (full health is fine: it is about finding the button)
	tw.advance(3000)
	tw.send(p, {"t": Proto.C_USE_ITEM, "item": "health_potion"})
	_tick()
	assert_eq(_step(p), "bestiary")
	# 7. open the bestiary
	tw.send(p, {"t": Proto.C_BESTIARY_GET})
	assert_eq(_step(p), Onboarding.DONE)
	var st: Dictionary = tw.last(p, Proto.S_TUTORIAL)
	assert_true(bool(st["done"]) and not bool(st["skipped"]), "finished, not skipped")
	assert_eq(int(st["index"]), int(st["count"]), "progress full")
	# finished = saved right away, and never shown again
	var rec: Dictionary = tw.gs.persistence.load_character("Rookie")
	assert_eq(str(rec["tutorial"]["step"]), Onboarding.DONE, "saved with the character")

## Asks the Herald its three questions and hands in The Awakening, like the NPC window does.
func _hand_in_awakening(p: ServerPlayer) -> void:
	var h := _npc("herald")
	tw.gs.world.get_map("town").move_creature(p, h.pos + Vector2i(0, 2))
	for topic in ["where am i?", "who brought me here?", "can i go home?"]:
		tw.send(p, {"t": Proto.C_NPC_TALK, "npc": h.id, "topic": topic})
	tw.send(p, {"t": Proto.C_QUEST_TURN_IN, "npc": h.id, "quest": "awakening"})
	assert_eq(tw.gs.quests.state_of(p, "awakening"), "done", "The Awakening handed in")

func test_wren_the_herald_and_the_hints_point_the_same_way() -> void:
	# D-083: a newcomer who walks straight to the Herald is not left on "meet Wren"
	var town: Defs.MapDefinition = tw.gs.data.maps["town"]
	var p := tw.spawn_player("Hasty", "archer", "town", town.spawn_point)
	p.quests["awakening"] = {"state": "active", "progress": {}}
	p.tutorial["step"] = "talk"
	_tick()
	var h := _npc("herald")
	tw.gs.world.get_map("town").move_creature(p, h.pos + Vector2i(0, 2))
	tw.send(p, {"t": Proto.C_NPC_TALK, "npc": h.id, "topic": ""})
	assert_eq(_step(p), "herald", "the Herald counts for the guide step")
	_tick()
	assert_eq(_step(p), "herald", "only talking is not enough: The Awakening must be handed in")
	_hand_in_awakening(p)
	_tick()
	assert_eq(_step(p), "attack")
	# the yard comes only after the Herald: the "attack" hint never shows while Wren and the
	# Herald still send the player north
	var ids := Onboarding.step_ids()
	assert_lt(ids.find("talk"), ids.find("herald"))
	assert_lt(ids.find("herald"), ids.find("attack"))
	assert_eq(Onboarding.goal(Onboarding.step("herald")).get("map", ""), "town", "the compass points at the sanctuary")
	assert_eq(Vector2i(int(Onboarding.goal(Onboarding.step("attack")).get("x", 0)), int(Onboarding.goal(Onboarding.step("attack")).get("y", 0))), Onboarding.yard_tile())
	# a character that already handed it in (an older save) passes the step at once
	var old := tw.spawn_player("Veteran", "mage", "town", town.spawn_point)
	old.quests["awakening"] = {"state": "done", "progress": {}}
	old.tutorial["step"] = "herald"
	_tick()
	_tick()
	assert_eq(_step(old), "attack", "nothing to do at the Herald: on to the yard")

func test_steps_cannot_be_faked_or_skipped_ahead() -> void:
	var p := tw.spawn_player("Cheater", "mage", "town", tw.gs.data.maps["town"].spawn_point)
	_tick()
	# opening the bestiary or talking to the guide early does nothing
	tw.send(p, {"t": Proto.C_BESTIARY_GET})
	tw.send(p, {"t": Proto.C_NPC_TALK, "npc": _guide().id, "topic": ""})
	_tick()
	assert_eq(_step(p), "move", "steps only complete in order")
	# there is no intent that completes a step; unknown ops and tips are refused
	tw.send(p, {"t": Proto.C_TUTORIAL, "op": "complete", "step": "move"})
	tw.send(p, {"t": Proto.C_TUTORIAL, "op": "tip", "id": "free_gold"})
	tw.send(p, {"t": Proto.C_TUTORIAL, "op": 42})
	_tick()
	assert_eq(_step(p), "move")
	assert_eq(p.tutorial["tips"], [], "unknown tip not stored")
	# the guaranteed cap is only for someone at the fight/loot step who has none
	# (the dummy's own 5 % cap drop is switched off so only the tutorial's cap is counted)
	for e in tw.gs.data.loot_tables["straw_dummy"].entries:
		if str(e["item"]) == "recruit_cap":
			e["chance"] = 0.0
	p.tutorial["step"] = "attack"
	tw.gs.inventory.add_item(p, "recruit_cap", 1)
	_kill_dummy(p)
	var caps := 0
	for c in tw.gs.world.corpses.values():
		for it in c.items:
			if it["id"] == "recruit_cap": caps += 1
	assert_eq(caps, 0, "no free cap for a player who already has one")
	# nor for one who left it in the depot before replaying the tutorial
	tw.gs.inventory.remove_item(p, "recruit_cap", 1)
	p.storage.append({"id": "recruit_cap", "count": 1})
	for c in tw.gs.world.corpses.values():
		tw.gs.world.remove_corpse(c)
	tw.advance(21000)
	_kill_dummy(p)
	for c in tw.gs.world.corpses.values():
		for it in c.items:
			if it["id"] == "recruit_cap": caps += 1
	assert_eq(caps, 0, "a cap in the depot counts too")

func test_skip_restart_and_tips_are_saved() -> void:
	var p := tw.spawn_player("Veteran", "archer", "town", tw.gs.data.maps["town"].spawn_point)
	tw.send(p, {"t": Proto.C_TUTORIAL, "op": "tip", "id": "low_hp"})
	tw.send(p, {"t": Proto.C_TUTORIAL, "op": "tip", "id": "low_hp"})
	assert_eq(p.tutorial["tips"], ["low_hp"], "a tip is read once")
	tw.send(p, {"t": Proto.C_TUTORIAL, "op": "skip"})
	assert_eq(_step(p), Onboarding.DONE)
	assert_true(bool(p.tutorial["skipped"]))
	var rec: Dictionary = tw.gs.persistence.load_character("Veteran")
	assert_eq(str(rec["tutorial"]["step"]), Onboarding.DONE, "skip saved immediately")
	assert_eq(rec["tutorial"]["tips"], ["low_hp"], "read tips saved")
	var back := ServerPlayer.from_record(rec)
	assert_eq(str(back.tutorial["step"]), Onboarding.DONE, "still done after reloading")
	# the codex can replay it
	tw.send(p, {"t": Proto.C_TUTORIAL, "op": "restart"})
	assert_eq(_step(p), "move")
	assert_false(bool(p.tutorial["skipped"]))
	assert_eq(p.tutorial["tips"], ["low_hp"], "restarting keeps read tips")

func test_progress_survives_logout_through_the_real_login_flow() -> void:
	sid += 1
	var s := sid
	tw.gs.on_connect(s, "test")
	tw.gs.handle_message(s, {"t": Proto.C_HELLO, "v": Proto.VERSION})
	tw.gs.handle_message(s, {"t": Proto.C_REGISTER, "account": "newbie", "password": "secret123"})
	tw.gs.handle_message(s, {"t": Proto.C_LOGIN, "account": "newbie", "password": "secret123"})
	tw.gs.handle_message(s, {"t": Proto.C_CREATE_CHAR, "name": "Brand New", "vocation": "cleric"})
	tw.gs.handle_message(s, {"t": Proto.C_ENTER, "name": "Brand New"})
	var first = null
	for m in tw.sent.get(s, []):
		if m["t"] == Proto.S_TUTORIAL and first == null:
			first = m
	assert_true(first != null, "tutorial state sent on entering the world")
	assert_eq(str(first["step"]), "move")
	var p: ServerPlayer = tw.gs.sessions[s].player
	p.tutorial["step"] = "loot"
	tw.gs.handle_message(s, {"t": Proto.C_LOGOUT})
	tw.gs.handle_message(s, {"t": Proto.C_ENTER, "name": "Brand New"})
	var p2: ServerPlayer = tw.gs.sessions[s].player
	assert_eq(_step(p2), "loot", "the step is kept across a logout")

func test_straw_dummies_stand_still_and_never_start_a_fight() -> void:
	var d: ServerMonster = _dummies()[0]
	var home := d.pos
	var p := tw.spawn_player("Bystander", "mage", "town", d.pos + Vector2i(0, 2))
	var hp := p.hp
	tw.advance(20000)
	assert_eq(d.pos, home, "never wanders")
	assert_eq(p.hp, hp, "never attacks on its own")
	# attacked from range, it cannot chase
	tw.gs.world.get_map("town").move_creature(p, d.pos + Vector2i(0, 3))
	tw.gs.combat.damage_monster(p, d, 1)
	tw.advance(6000)
	assert_eq(d.pos, home, "does not chase an attacker")
	assert_true(d.def.stationary and not d.def.aggressive)

# ---- first-hour review (D-133) ---------------------------------------------------------------
func test_the_awakening_is_handed_in_with_the_last_answer() -> void:
	var tw2 := TestWorld.make()
	var p := tw2.spawn_player("Waker", "warrior", "town", Vector2i(36, 32), 1)
	p.quests["awakening"] = {"state": "active", "progress": {}}
	var herald: WorldEntities.ServerNpc = null
	for c in tw2.gs.world.entities.values():
		if c is WorldEntities.ServerNpc and c.def.id == "herald":
			herald = c
	tw2.gs.world.change_map(p, herald.map_id, herald.pos + Vector2i(0, 1))
	for topic in ["where am i?", "who brought me here?"]:
		tw2.send(p, {"t": Proto.C_NPC_TALK, "npc": herald.id, "topic": topic})
	assert_eq(tw2.gs.quests.state_of(p, "awakening"), "active", "two of three questions: still going")
	tw2.send(p, {"t": Proto.C_NPC_TALK, "npc": herald.id, "topic": "can i go home?"})
	assert_eq(tw2.gs.quests.state_of(p, "awakening"), "done", "the third answer hands it in")
	var said := str(tw2.last(p, Proto.S_NPC)["text"])
	var q: Defs.QuestDefinition = tw2.gs.data.quests["awakening"]
	assert_true(said.ends_with(q.complete_text), "the closing words follow the answer")

func test_the_awakening_still_pays_its_rewards() -> void:
	var tw2 := TestWorld.make()
	var p := tw2.spawn_player("Payee", "warrior", "town", Vector2i(36, 32), 1)
	p.quests["awakening"] = {"state": "active", "progress": {}}
	var herald: WorldEntities.ServerNpc = null
	for c in tw2.gs.world.entities.values():
		if c is WorldEntities.ServerNpc and c.def.id == "herald":
			herald = c
	tw2.gs.world.change_map(p, herald.map_id, herald.pos + Vector2i(0, 1))
	var xp := p.xp
	for topic in ["where am i?", "who brought me here?", "can i go home?"]:
		tw2.send(p, {"t": Proto.C_NPC_TALK, "npc": herald.id, "topic": topic})
	var q: Defs.QuestDefinition = tw2.gs.data.quests["awakening"]
	assert_eq(p.xp - xp, int(q.rewards["xp"]), "the XP reward")
	assert_gt(tw2.gs.inventory.count_item(p, "health_potion"), 0, "the potions")
