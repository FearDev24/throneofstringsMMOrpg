extends TestCase
## The Sunken Forge (the Ashfall Peaks, part 3, D-128, docs/DUNGEONS.md): the map and its routes,
## the Forge Gate in the Magma Depths, Tamsin's quests and hints, the Bellows Song, the Quenching
## Rite, the Heart Gate and the Heart Seal (per character, shared only with present party
## members), the Forgelord's lever room, the shortcut earned by a real victory, the new drops,
## and the Forgelord's own mechanics (molten slag instead of venom).

var tw: TestWorld
const MAP := "sunken_forge"
const ROOM := "forgelord_lair"

func before_each() -> void:
	tw = TestWorld.make()
	tw.clear_monsters(MAP)
	tw.clear_monsters(ROOM)

func _obj(map_id: String, key_or_type: String) -> WorldEntities.WorldObject:
	for o in tw.gs.world.get_map(map_id).objects.values():
		if str(o.props.get("key", "")) == key_or_type or o.type == key_or_type or str(o.props.get("name", "")) == key_or_type:
			return o
	return null

func _use(p: ServerPlayer, o: WorldEntities.WorldObject) -> void:
	var m := tw.gs.world.get_map(o.map_id)
	if p.map_id != o.map_id or GridUtil.dist(p.pos, o.pos) > 1:
		for d in [Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			if not m.is_blocked_for(p, o.pos + d):
				if p.map_id != o.map_id:
					tw.gs.world.change_map(p, o.map_id, o.pos + d)
				else:
					m.move_creature(p, o.pos + d)
				break
	tw.send(p, {"t": Proto.C_OBJECT_USE, "obj": o.id})

func _notice(p: ServerPlayer) -> String:
	var n = tw.last(p, Proto.S_NOTICE)
	return str(n.get("text", "")) if n else ""

func _npc(def_id: String) -> WorldEntities.ServerNpc:
	for c in tw.gs.world.entities.values():
		if c is WorldEntities.ServerNpc and c.def.id == def_id:
			return c
	return null

func _rite(p: ServerPlayer) -> void:
	tw.gs.inventory.add_item(p, "slag_ingot", 3)
	tw.gs.inventory.add_item(p, "ember_essence", 3)
	tw.gs.inventory.add_item(p, "basalt_core", 2)

# ---- map ---------------------------------------------------------------------------------
func test_the_main_loop_runs_both_ways_and_every_place_is_reachable() -> void:
	var m := tw.gs.world.get_map(MAP)
	var loop := [Vector2i(40, 42), Vector2i(9, 36), Vector2i(12, 22), Vector2i(20, 11), Vector2i(60, 11),
		Vector2i(68, 22), Vector2i(73, 36), Vector2i(40, 42)]
	for i in loop.size() - 1:
		assert_false(m.find_path(false, loop[i], loop[i + 1], 500).is_empty(), "clockwise leg %s -> %s" % [loop[i], loop[i + 1]])
		assert_false(m.find_path(false, loop[i + 1], loop[i], 500).is_empty(), "counter-clockwise leg %s -> %s" % [loop[i + 1], loop[i]])
		assert_false(m.find_path(true, loop[i], loop[i + 1], 500).is_empty(), "monsters can follow that leg too")
	var entry := Vector2i(40, 51)
	for sd in tw.gs.data.maps[MAP].spawns:
		assert_false(m.find_path(false, entry, sd.center, 500).is_empty(), "spawn %s reachable" % sd.id)
	for o in m.objects.values():
		var ok := false
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				if (dx != 0 or dy != 0) and m.is_walkable(o.pos + Vector2i(dx, dy)):
					ok = true
		assert_true(ok, "%s at %s can be reached" % [o.type, o.pos])

func test_entrance_and_lever_room_are_safe_and_the_way_out_leads_back() -> void:
	var m := tw.gs.world.get_map(MAP)
	assert_true(m.teleports.has(Vector2i(40, 54)), "the way out")
	assert_eq(str(m.teleports[Vector2i(40, 54)]["map"]), "magma_depths")
	var o := tw.spawn_monster("forge_thrall", MAP, Vector2i(40, 41))
	for y in range(45, 53):
		assert_true(m.is_blocked_for(o, Vector2i(40, y)), "no monster in the entrance hall (40,%d)" % y)
	for x in range(58, 76):
		assert_true(m.is_pz(Vector2i(x, 5)), "the lever room is a protection zone (%d,5)" % x)
	for t in tw.gs.data.maps[ROOM].teleports:
		assert_eq(str(t["to_map"]), MAP, "the hall's way out leads back to the lever room")

# ---- the Forge Gate ------------------------------------------------------------------------
func test_the_forge_gate_opens_after_the_forgemark_for_good() -> void:
	var p := tw.spawn_player("Seeker", "warrior", "magma_depths", Vector2i(76, 30), 55)
	var gate := _obj("magma_depths", "forge_gate")
	assert_true(gate != null, "the Forge Gate stands in the Magma Depths")
	_use(p, gate)
	assert_eq(p.map_id, "magma_depths", "shut before the forgemark")
	assert_true(_notice(p).contains("Tamsin"), "the denial points at Ranger Tamsin")
	p.quests["forge_mark"] = {"state": "done", "progress": {}}
	_use(p, gate)
	assert_eq(p.map_id, MAP, "open with the forgemark")
	assert_true(GridUtil.dist(p.pos, Vector2i(40, 51)) <= 2)
	_use(p, gate)

func test_the_quest_chain_runs_through_tamsin() -> void:
	var tam := _npc("ranger")
	var p := tw.spawn_player("Smith", "warrior", tam.map_id, tam.pos + Vector2i(0, 1), 58)
	if p.pos != tam.pos + Vector2i(0, 1):
		tw.gs.world.get_map(tam.map_id).move_creature(p, tam.pos + Vector2i(0, 1))
	tw.send(p, {"t": Proto.C_QUEST_ACCEPT, "npc": tam.id, "quest": "forge_mark"})
	assert_eq(tw.gs.quests.state_of(p, "forge_mark"), "none", "not before Glass Guardians")
	for qid in ["the_ashfall_peaks", "into_the_mountain", "glass_guardians"]:
		p.quests[qid] = {"state": "done", "progress": {}}
	tw.send(p, {"t": Proto.C_QUEST_ACCEPT, "npc": tam.id, "quest": "forge_mark"})
	assert_eq(tw.gs.quests.state_of(p, "forge_mark"), "active")
	tw.gs.inventory.add_item(p, "basalt_core", 4)
	tw.gs.inventory.add_item(p, "magma_gland", 3)
	tw.send(p, {"t": Proto.C_QUEST_TURN_IN, "npc": tam.id, "quest": "forge_mark"})
	assert_eq(tw.gs.quests.state_of(p, "forge_mark"), "done", "the mark is cast")
	assert_true(tw.gs.dungeons.meets(p, "quest:forge_mark"), "the gate's requirement is met")
	tw.send(p, {"t": Proto.C_QUEST_ACCEPT, "npc": tam.id, "quest": "the_sunken_forge"})
	assert_eq(tw.gs.quests.state_of(p, "the_sunken_forge"), "active")
	p.quests["the_sunken_forge"] = {"state": "done", "progress": {}}
	tw.send(p, {"t": Proto.C_QUEST_ACCEPT, "npc": tam.id, "quest": "forge_heart_seal"})
	tw.send(p, {"t": Proto.C_QUEST_TURN_IN, "npc": tam.id, "quest": "forge_heart_seal"})
	assert_eq(tw.gs.quests.state_of(p, "forge_heart_seal"), "active", "not before the seals")
	for f in ["sunken_forge.bellows", "sunken_forge.quench", "sunken_forge.heart"]:
		tw.gs.dungeons.grant(p, f)
	tw.send(p, {"t": Proto.C_QUEST_TURN_IN, "npc": tam.id, "quest": "forge_heart_seal"})
	assert_eq(tw.gs.quests.state_of(p, "forge_heart_seal"), "done")
	tw.send(p, {"t": Proto.C_QUEST_ACCEPT, "npc": tam.id, "quest": "the_forgelord"})
	assert_eq(tw.gs.quests.state_of(p, "the_forgelord"), "active", "the Forgelord's quest is offered")

func test_tamsins_hints_get_clearer_and_stay() -> void:
	var tam := _npc("ranger")
	var p := tw.spawn_player("Lost", "warrior", tam.map_id, tam.pos + Vector2i(0, 1), 55)
	tw.gs.world.get_map(tam.map_id).move_creature(p, tam.pos + Vector2i(0, 1))
	for topic in ["bellows", "quench"]:
		var said: Array = []
		for i in 4:
			tw.send(p, {"t": Proto.C_NPC_TALK, "npc": tam.id, "topic": topic})
			said.append(str(tw.last(p, Proto.S_NPC)["text"]))
		var hints: Array = tam.def.topics[topic]
		assert_eq(said[0], str(hints[0]), "%s: first a nudge" % topic)
		assert_eq(said[2], str(hints[2]), "%s: then the clear answer" % topic)
		assert_eq(said[3], str(hints[2]), "%s: which stays" % topic)

# ---- puzzles ---------------------------------------------------------------------------------
func test_the_ledger_halves_name_the_bellows_order() -> void:
	var p := tw.spawn_player("Reader", "warrior", MAP, Vector2i(40, 50), 55)
	_use(p, _obj(MAP, "The Smiths' Ledger (torn)"))
	var r = tw.last(p, Proto.S_READ)
	assert_true(r != null and str(r["text"]).contains("FOUNDRY") and str(r["text"]).contains("WEST"), "the first half")
	_use(p, _obj(MAP, "The Smiths' Ledger (second half)"))
	r = tw.last(p, Proto.S_READ)
	assert_true(r != null and str(r["text"]).contains("EAST") and str(r["text"]).contains("QUENCH"), "the second half")

func test_the_bellows_song_needs_the_right_order_and_forgives_mistakes() -> void:
	var p := tw.spawn_player("Bellower", "warrior", MAP, Vector2i(40, 40), 55)
	var fo := _obj(MAP, "bellows_foundry")
	var we := _obj(MAP, "bellows_west")
	var ea := _obj(MAP, "bellows_east")
	var qu := _obj(MAP, "bellows_quench")
	_use(p, fo)
	_use(p, ea)                                          # wrong: the west comes second
	assert_eq(int(p.flags.get("sunken_forge.bellows.step", 0)), 0, "a wrong bellows starts it over")
	assert_true(_notice(p).contains("start again"))
	for b in [fo, we, ea]:
		_use(p, b)
	assert_eq(int(p.flags.get("sunken_forge.bellows.step", 0)), 3, "three verses")
	_use(p, qu)
	assert_true(p.flags.has("sunken_forge.bellows"), "the Bellows Song is complete")

func test_the_quench_altar_takes_all_or_nothing_and_only_once() -> void:
	var p := tw.spawn_player("Quencher", "warrior", MAP, Vector2i(40, 21), 55)
	var altar := _obj(MAP, "quench_altar")
	tw.gs.inventory.add_item(p, "slag_ingot", 3)
	tw.gs.inventory.add_item(p, "basalt_core", 2)
	_use(p, altar)
	assert_false(p.flags.has("sunken_forge.quench"), "missing the essences")
	assert_eq(tw.gs.inventory.count_item(p, "slag_ingot"), 3, "nothing taken when something is missing")
	assert_true(_notice(p).contains("Ember Essence"), "it says what is missing: %s" % _notice(p))
	tw.gs.inventory.add_item(p, "ember_essence", 4)
	_use(p, altar)
	assert_true(p.flags.has("sunken_forge.quench"), "the rite is done for this character")
	assert_eq(tw.gs.inventory.count_item(p, "ember_essence"), 1, "exactly three essences taken")
	assert_eq(tw.gs.inventory.count_item(p, "slag_ingot"), 0)
	_use(p, altar)
	assert_eq(tw.gs.inventory.count_item(p, "ember_essence"), 1, "using it again takes nothing")

func test_the_heart_gate_and_the_heart_seal_check_each_character() -> void:
	var p := tw.spawn_player("Sealer", "warrior", MAP, Vector2i(40, 11), 55)
	var gate := _obj(MAP, "Heart Gate")
	var seal := _obj(MAP, "Heart Seal")
	_use(p, gate)
	assert_true(p.pos.y >= 10, "the Heart Gate stays shut without the rite")
	p.flags["sunken_forge.quench"] = 1
	tw.gs.world.move_player_to(p, Vector2i(40, 10))
	_use(p, gate)
	assert_true(p.pos.y <= 8, "through the Heart Gate: %s" % p.pos)
	tw.gs.world.move_player_to(p, Vector2i(55, 5))
	_use(p, seal)
	assert_false(p.flags.has("sunken_forge.heart"), "the seal needs the song too")
	assert_true(_notice(p).contains("Bellows Song"), "it says which socket is dark")
	p.flags["sunken_forge.bellows"] = 1
	tw.gs.world.move_player_to(p, Vector2i(55, 5))
	_use(p, seal)
	assert_true(p.flags.has("sunken_forge.heart"), "the seal breaks for good")
	assert_true(p.pos.x >= 57 and tw.gs.world.get_map(MAP).is_pz(p.pos), "into the lever room: %s" % p.pos)

func test_progress_is_shared_only_with_present_party_members() -> void:
	var a := tw.spawn_player("Leader", "warrior", MAP, Vector2i(40, 21), 55)
	var b := tw.spawn_player("Friend", "cleric", MAP, Vector2i(42, 21), 55)
	var far := tw.spawn_player("Faraway", "mage", MAP, Vector2i(40, 40), 55)
	var stranger := tw.spawn_player("Stranger", "archer", MAP, Vector2i(38, 21), 55)
	for q in [b, far]:
		tw.send(a, {"t": Proto.C_PARTY_INVITE, "id": q.id})
		tw.send(q, {"t": Proto.C_PARTY_ACCEPT, "id": a.id})
	_rite(a)
	_use(a, _obj(MAP, "quench_altar"))
	assert_true(a.flags.has("sunken_forge.quench"))
	assert_true(b.flags.has("sunken_forge.quench"), "the party member beside the altar took part")
	assert_false(far.flags.has("sunken_forge.quench"), "a member in the Foundry did not")
	assert_false(stranger.flags.has("sunken_forge.quench"), "another group beside it gets nothing")

# ---- the lever room and the shortcut ----------------------------------------------------------
func _fight(group: Array) -> ServerMonster:
	var b: Dictionary = tw.gs.bosses.by_id["forgelord"]
	var lever := _obj(MAP, "boss_lever")
	for i in group.size():
		tw.gs.world.change_map(group[i], MAP, GridUtil.arr_to_v2i(b["slots"][i]))
	tw.send(group[0], {"t": Proto.C_BOSS_LEVER, "obj": lever.id})
	tw.advance(1500)
	for c in tw.gs.world.get_map(ROOM).creatures.values():
		if c is ServerMonster and c.def.id == "forgelord":
			return c
	return null

func test_the_lever_takes_a_group_in_and_only_real_participants_earn_the_shortcut() -> void:
	var lever := _obj(MAP, "boss_lever")
	assert_true(lever != null and tw.gs.bosses.lever_boss(lever).get("id", "") == "forgelord", "the Forgelord's lever stands in the forge")
	var tank := tw.spawn_player("Tank", "warrior", MAP, Vector2i(65, 7), 58)
	var healer := tw.spawn_player("Healer", "cleric", MAP, Vector2i(64, 7), 58)
	var idle := tw.spawn_player("Idle", "mage", MAP, Vector2i(63, 7), 58)
	var lord := _fight([tank, healer, idle])
	assert_true(lord != null, "the Forgelord spawned")
	assert_eq(idle.map_id, ROOM, "the whole group went in")
	assert_gt(tw.gs.bosses.cooldown_left(tank, "forgelord"), 19 * 3600, "20 h cooldown")
	tw.gs.combat.damage_monster(tank, lord, 100, "physical")
	tank.hp -= 50
	tw.gs.combat.heal(healer, tank, 50)
	tw.gs.combat.damage_monster(tank, lord, lord.hp + 10, "physical")
	assert_false(lord.is_alive(), "the Forgelord fell")
	assert_true(tank.flags.has("sunken_forge.shortcut"), "damage: earned")
	assert_true(healer.flags.has("sunken_forge.shortcut"), "healing the tank: earned")
	assert_false(idle.flags.has("sunken_forge.shortcut"), "standing in the room: not earned")

func test_the_shortcut_opens_the_side_door_and_portal_but_never_the_hall() -> void:
	var p := tw.spawn_player("Runner", "warrior", MAP, Vector2i(45, 49), 58)
	var door := _obj(MAP, "Side Door")
	var portal := _obj(MAP, "Forge Portal")
	_use(p, door)
	assert_true(p.pos.x <= 47, "barred without a victory")
	p.flags["sunken_forge.shortcut"] = 1
	tw.gs.world.move_player_to(p, Vector2i(47, 49))
	_use(p, door)
	assert_true(p.pos.x >= 49, "through the side door: %s" % p.pos)
	_use(p, portal)
	assert_eq(p.map_id, MAP, "still in the forge")
	assert_true(GridUtil.dist(p.pos, Vector2i(65, 7)) <= 2 and tw.gs.world.get_map(MAP).is_pz(p.pos), "in the lever room: %s" % p.pos)
	tw.gs.world.move_player_to(p, Vector2i(60, 7))
	tw.send(p, {"t": Proto.C_OBJECT_USE, "obj": _obj(MAP, "Way Out").id})
	assert_true(GridUtil.dist(p.pos, Vector2i(40, 51)) <= 2, "Way Out leads to the entrance: %s" % p.pos)

# ---- drops ---------------------------------------------------------------------------------------
func test_thralls_and_wraiths_carry_the_rites_ingredients() -> void:
	var p := tw.spawn_player("Looter", "warrior", MAP, Vector2i(40, 40), 55)
	var ingots := 0
	var essences := 0
	for i in 400:
		for it in tw.gs.loot.roll("forge_thrall", 1.0, p)["items"]:
			if it["id"] == "slag_ingot": ingots += 1
		for it in tw.gs.loot.roll("ember_wraith", 1.0, p)["items"]:
			if it["id"] == "ember_essence": essences += 1
	assert_true(ingots > 60 and ingots < 140, "about a quarter of the thralls drop an ingot (%d in 400)" % ingots)
	assert_true(essences > 60 and essences < 140, "about a quarter of the wraiths drop an essence (%d in 400)" % essences)

# ---- the Forgelord's mechanics ----------------------------------------------------------------
func _boss() -> ServerMonster:
	var b := tw.gs.spawns.spawn_free("forgelord", ROOM, Vector2i(14, 10))
	b.leash_override = 0
	b.home_radius = 2
	b.aggro_override = 30
	tw.gs.boss_mech.reset(b)
	return b

func test_three_phases_every_special_telegraphed() -> void:
	var cfg: Dictionary = tw.gs.bosses.by_id["forgelord"]["mechanics"]
	assert_eq((cfg["phases"] as Array).size(), 3)
	assert_true((tw.gs.data.monsters["forgelord"] as Defs.MonsterDefinition).abilities.is_empty(), "no plain area blasts")
	for sid in cfg["skills"]:
		var sk: Dictionary = cfg["skills"][sid]
		if str(sk.get("type", "")) == "summon":
			for mid in sk["monsters"]:
				assert_true(tw.gs.data.monsters.has(str(mid)), "%s calls a real creature (%s)" % [sid, mid])
		else:
			assert_gt(int(sk.get("windup_ms", 0)), 999, "%s gives at least a second to step out" % sid)

func test_slag_hurl_leaves_molten_ground_that_burns_and_cools() -> void:
	var b := _boss()
	b.next_attack_at = tw.now() + 999999
	b.mech["next_at"] = tw.now() + 999999
	var near := tw.spawn_player("Near", "warrior", ROOM, Vector2i(13, 10), 58)
	var far := tw.spawn_player("Far", "mage", ROOM, Vector2i(22, 12), 58)
	b.target_id = near.id
	b.state = ServerMonster.State.CHASE
	tw.gs.boss_mech._start(b, tw.gs.world.get_map(ROOM), "slag_hurl", near)
	var tg := tw.msgs(far, Proto.S_FX).filter(func(m): return str(m["type"]) == "tg")
	assert_false(tg.is_empty(), "the hurl is marked first")
	assert_eq(str(tg[-1].get("look", "")), "slag", "marked as molten slag, not venom")
	var hp := far.hp
	tw.advance(1700)
	assert_lt(far.hp, hp, "who stayed in the marks is burnt")
	b.mech["next_at"] = tw.now() + 999999
	var pools: Dictionary = tw.gs.boss_mech.pool_tiles(b)
	assert_false(pools.is_empty(), "molten slag is left behind")
	var shown := tw.msgs(far, Proto.S_FX).filter(func(m): return str(m["type"]) == "pool")
	assert_true(not shown.is_empty() and str(shown[-1].get("look", "")) == "slag", "shown as slag")
	var spot: Vector2i = pools.keys()[0]
	tw.gs.world.get_map(ROOM).move_creature(far, spot)
	far.hp = far.max_hp
	tw.advance(1600)
	assert_lt(far.hp, far.max_hp, "standing in it burns")
	tw.advance(14000, 200)
	assert_true(tw.gs.boss_mech.pool_tiles(b).is_empty(), "it cools")

# ---- the forge's daily task (D-133) ------------------------------------------------------------
func test_cold_iron_is_a_daily_after_the_sunken_forge() -> void:
	var tam := _npc("ranger")
	var p := tw.spawn_player("Daily", "warrior", tam.map_id, tam.pos + Vector2i(0, 1), 58)
	tw.gs.world.get_map(tam.map_id).move_creature(p, tam.pos + Vector2i(0, 1))
	tw.send(p, {"t": Proto.C_QUEST_ACCEPT, "npc": tam.id, "quest": "daily_forge_slag"})
	assert_eq(tw.gs.quests.state_of(p, "daily_forge_slag"), "none", "not before The Sunken Forge")
	p.quests["the_sunken_forge"] = {"state": "done", "progress": {}}
	tw.send(p, {"t": Proto.C_QUEST_ACCEPT, "npc": tam.id, "quest": "daily_forge_slag"})
	tw.gs.inventory.add_item(p, "slag_ingot", 5)
	tw.send(p, {"t": Proto.C_QUEST_TURN_IN, "npc": tam.id, "quest": "daily_forge_slag"})
	assert_eq(tw.gs.quests.state_of(p, "daily_forge_slag"), "done")
	assert_eq(tw.gs.inventory.count_item(p, "slag_ingot"), 0, "the ingots were handed over")
	tw.send(p, {"t": Proto.C_QUEST_ACCEPT, "npc": tam.id, "quest": "daily_forge_slag"})
	assert_ne(tw.gs.quests.state_of(p, "daily_forge_slag"), "active", "once a day")

func test_a_click_reaches_the_training_yard_from_the_arrival() -> void:
	var p := tw.spawn_player("Walker", "warrior", "town", Vector2i(16, 24), 1)
	tw.gs.world.set_walk_to(p, Vector2i(57, 32), 1)
	for i in 300:
		tw.advance(100)
		if GridUtil.dist(p.pos, Vector2i(57, 32)) <= 1:
			break
	assert_true(GridUtil.dist(p.pos, Vector2i(57, 32)) <= 1, "walked the 45 tiles to the yard: %s" % p.pos)
