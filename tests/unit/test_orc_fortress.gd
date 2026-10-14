extends TestCase
## Orc Fortress (Update 2.0, D-084, docs/DUNGEONS.md): the map and its routes, the access
## quests, the puzzles (altar, War Chant, seals, gates, portals), per-character progress in a
## public dungeon, the new Orc Chief lever room and the shortcut earned by a real victory.

var tw: TestWorld
const MAP := "orc_fortress"

func before_each() -> void:
	tw = TestWorld.make()
	tw.clear_monsters(MAP)

func _obj(map_id: String, key_or_type: String) -> WorldEntities.WorldObject:
	for o in tw.gs.world.get_map(map_id).objects.values():
		if str(o.props.get("key", "")) == key_or_type or o.type == key_or_type or str(o.props.get("name", "")) == key_or_type:
			return o
	return null

## Stands the player on a free tile next to the object and uses it.
func _use(p: ServerPlayer, o: WorldEntities.WorldObject) -> void:
	var m := tw.gs.world.get_map(o.map_id)
	if p.map_id != o.map_id or GridUtil.dist(p.pos, o.pos) > 1:
		for d in [Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1)]:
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

func _give_tribute(p: ServerPlayer) -> void:
	tw.gs.inventory.add_item(p, "orc_tusk", 5)
	tw.gs.inventory.add_item(p, "shaman_fetish", 1)
	tw.gs.inventory.add_item(p, "brute_collar", 1)

# ---- map ---------------------------------------------------------------------------------
func test_the_main_loop_runs_both_ways_and_every_place_is_reachable() -> void:
	var m := tw.gs.world.get_map(MAP)
	var loop := [Vector2i(42, 49), Vector2i(11, 40), Vector2i(12, 24), Vector2i(20, 12), Vector2i(64, 12),
		Vector2i(72, 24), Vector2i(73, 40), Vector2i(42, 49)]
	for i in loop.size() - 1:
		assert_false(m.find_path(false, loop[i], loop[i + 1], 400).is_empty(), "clockwise leg %s -> %s" % [loop[i], loop[i + 1]])
		assert_false(m.find_path(false, loop[i + 1], loop[i], 400).is_empty(), "counter-clockwise leg %s -> %s" % [loop[i + 1], loop[i]])
		assert_false(m.find_path(true, loop[i], loop[i + 1], 400).is_empty(), "monsters can follow that leg too")
	var entry := Vector2i(42, 64)
	for sd in tw.gs.data.maps[MAP].spawns:
		assert_false(m.find_path(false, entry, sd.center, 400).is_empty() and entry != sd.center, "spawn %s reachable" % sd.id)
		assert_true(m.is_walkable(sd.center) or not m.find_free_tile_near(sd.center, sd.radius, true, null).x < 0, "spawn %s has room" % sd.id)
	# every object can be used from a walkable tile next to it
	for o in m.objects.values():
		var ok := false
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				if (dx != 0 or dy != 0) and m.is_walkable(o.pos + Vector2i(dx, dy)):
					ok = true
		assert_true(ok, "%s at %s can be reached" % [o.type, o.pos])

func test_entrance_exit_and_lever_room_are_safe() -> void:
	var m := tw.gs.world.get_map(MAP)
	assert_true(m.teleports.has(Vector2i(42, 67)), "the way out")
	assert_eq(str(m.teleports[Vector2i(42, 67)]["map"]), "bramble_hills")
	var o := tw.spawn_monster("orc", MAP, Vector2i(42, 50))
	for y in range(56, 67):
		assert_true(m.is_blocked_for(o, Vector2i(42, y)), "no monster in the entrance hall (42,%d)" % y)
	for x in range(60, 75):
		assert_true(m.is_pz(Vector2i(x, 6)), "the lever room is a protection zone (%d,6)" % x)

# ---- the Orc Chief's lever moved -----------------------------------------------------------
func test_the_old_lever_is_gone_and_the_new_room_works() -> void:
	for o in tw.gs.world.get_map("ashen_dungeon").objects.values():
		assert_ne(o.type, "boss_lever", "no Orc Chief lever left in the Ashen Dungeon")
	assert_true(tw.gs.world.get_map("ashen_dungeon").teleports.values().all(func(t): return str(t["map"]) != "orc_lair"), "no shortcut to the lair")
	var b: Dictionary = tw.gs.bosses.by_id["orc_chief"]
	assert_eq(str(b["lever_map"]), MAP)
	var lever := _obj(MAP, "boss_lever")
	assert_true(lever != null and tw.gs.bosses.lever_boss(lever).get("id", "") == "orc_chief", "the lever stands in the fortress")
	for t in tw.gs.data.maps["orc_lair"].teleports:
		assert_eq(str(t["to_map"]), MAP, "the lair's way out leads back to the lever room")
	# 1 player is enough; the group goes in, the cooldown starts
	var p := tw.spawn_player("Solo", "warrior", MAP, GridUtil.arr_to_v2i(b["slots"][0]), 40)
	tw.send(p, {"t": Proto.C_BOSS_LEVER, "obj": lever.id})
	tw.advance(1500)
	assert_eq(p.map_id, "orc_lair", "went in")
	assert_gt(tw.gs.bosses.cooldown_left(p, "orc_chief"), 19 * 3600, "20 h cooldown")
	# a second player cannot pull while the lair is busy
	var q := tw.spawn_player("Late", "warrior", MAP, GridUtil.arr_to_v2i(b["slots"][0]), 40)
	tw.send(q, {"t": Proto.C_BOSS_LEVER, "obj": lever.id})
	tw.advance(1500)
	assert_eq(q.map_id, MAP, "busy room: nobody else goes in")
	var said := tw.msgs(q, Proto.S_NOTICE).map(func(n): return str(n["text"]))
	assert_true(said.any(func(t): return t.contains("already fighting")), "told the lair is busy: %s" % [said])

func _fight(group: Array) -> ServerMonster:
	var b: Dictionary = tw.gs.bosses.by_id["orc_chief"]
	var lever := _obj(MAP, "boss_lever")
	for i in group.size():
		tw.gs.world.change_map(group[i], MAP, GridUtil.arr_to_v2i(b["slots"][i]))
	tw.send(group[0], {"t": Proto.C_BOSS_LEVER, "obj": lever.id})
	tw.advance(1500)
	for c in tw.gs.world.get_map("orc_lair").creatures.values():
		if c is ServerMonster and c.def.id == "orc_chief":
			return c
	return null

func test_only_real_participants_earn_the_shortcut() -> void:
	var tank := tw.spawn_player("Tank", "warrior", MAP, Vector2i(64, 8), 40)
	var healer := tw.spawn_player("Healer", "cleric", MAP, Vector2i(64, 7), 40)
	var idle := tw.spawn_player("Idle", "mage", MAP, Vector2i(64, 6), 40)
	var chief := _fight([tank, healer, idle])
	assert_true(chief != null, "the Chief spawned")
	assert_eq(idle.map_id, "orc_lair", "the idle one went in too")
	tw.gs.combat.damage_monster(tank, chief, 100, "physical")
	tank.hp -= 50
	tw.gs.combat.heal(healer, tank, 50)
	tw.gs.combat.damage_monster(tank, chief, chief.hp + 10, "physical")
	assert_false(chief.is_alive(), "the Chief fell")
	assert_true(tank.flags.has("orc_fortress.shortcut"), "damage: earned")
	assert_true(healer.flags.has("orc_fortress.shortcut"), "healing the tank: earned")
	assert_false(idle.flags.has("orc_fortress.shortcut"), "standing in the room: not earned")
	assert_eq(int(idle.bosstiary.get("orc_chief", {}).get("kills", 0)), 0)

func test_the_shortcut_opens_the_side_door_and_portal_but_never_the_lair() -> void:
	var p := tw.spawn_player("Runner", "warrior", MAP, Vector2i(42, 62), 40)
	var door := _obj(MAP, "Side Door")
	var portal := _obj(MAP, "War Portal")
	_use(p, door)
	assert_true(p.pos.x <= 51, "barred without a victory")
	_use(p, portal)
	assert_ne(p.pos, Vector2i(65, 8))
	p.flags["orc_fortress.shortcut"] = 1
	tw.gs.world.move_player_to(p, Vector2i(51, 60))
	_use(p, door)
	assert_true(p.pos.x >= 53, "through the side door: %s" % p.pos)
	_use(p, portal)
	assert_eq(p.map_id, MAP, "still in the fortress")
	assert_true(GridUtil.dist(p.pos, Vector2i(65, 8)) <= 2 and tw.gs.world.get_map(MAP).is_pz(p.pos), "in the lever room, not the lair: %s" % p.pos)
	assert_ne(p.map_id, "orc_lair")
	# the lever still checks the cooldown
	p.boss_cooldowns["orc_chief"] = tw.gs.unix_time() + 3600
	var b: Dictionary = tw.gs.bosses.by_id["orc_chief"]
	tw.gs.world.get_map(MAP).move_creature(p, GridUtil.arr_to_v2i(b["slots"][0]))
	tw.send(p, {"t": Proto.C_BOSS_LEVER, "obj": _obj(MAP, "boss_lever").id})
	tw.advance(1500)
	assert_eq(p.map_id, MAP, "cooldown still applies")
	# the Way Out portal takes anyone back to the entrance
	tw.send(p, {"t": Proto.C_OBJECT_USE, "obj": _obj(MAP, "Way Out").id})
	tw.gs.world.move_player_to(p, Vector2i(62, 8))
	tw.send(p, {"t": Proto.C_OBJECT_USE, "obj": _obj(MAP, "Way Out").id})
	assert_true(GridUtil.dist(p.pos, Vector2i(42, 64)) <= 2, "Way Out leads to the entrance")

func test_earlier_victories_are_recognised_once() -> void:
	var p := tw.spawn_player("Veteran", "warrior", "town", Vector2i(-1, -1), 40)
	p.bosstiary["orc_chief"] = {"seen": true, "kills": 3}
	tw.gs.dungeons.migrate(p)
	assert_true(p.flags.has("orc_fortress.shortcut"), "a kill from before 2.0 opens the shortcut")
	var q := tw.spawn_player("Newcomer", "warrior", "town", Vector2i(-1, -1), 40)
	tw.gs.dungeons.migrate(q)
	assert_false(q.flags.has("orc_fortress.shortcut"))
	q.bosstiary["orc_chief"] = {"seen": true, "kills": 1}       # a damage-only kill after 2.0
	tw.gs.dungeons.migrate(q)
	assert_false(q.flags.has("orc_fortress.shortcut"), "the migration runs once: later victories go through participation")

# ---- access quest ----------------------------------------------------------------------------
func test_the_fortress_gate_opens_after_the_access_quests_for_good() -> void:
	var p := tw.spawn_player("Seeker", "warrior", "bramble_hills", Vector2i(9, 47), 25)
	var gate := _obj("bramble_hills", "fortress_gate")
	assert_true(gate != null, "the Fortress Gate stands in the Bramble Hills")
	_use(p, gate)
	assert_eq(p.map_id, "bramble_hills", "closed before the quests")
	assert_true(_notice(p).contains("Brannoc"), "the denial points at Captain Brannoc")
	for qid in ["fortress_scouting", "fortress_orders", "fortress_open"]:
		p.quests[qid] = {"state": "done", "progress": {}}
	_use(p, gate)
	assert_eq(p.map_id, MAP, "open after The Iron Horn")
	assert_true(GridUtil.dist(p.pos, Vector2i(42, 64)) <= 2)
	# back out and in again, any day: no quest to repeat
	tw.gs.world.move_player_to(p, Vector2i(42, 66))
	tw.gs.world.get_map(MAP).move_creature(p, Vector2i(42, 66))
	p.next_move_at = 0
	tw.send(p, {"t": Proto.C_MOVE, "d": Fe4rConst.vec_dir(Vector2i(0, 1))})
	tw.advance(600)
	tw.send(p, {"t": Proto.C_MOVE, "d": 0})
	assert_eq(p.map_id, "bramble_hills", "the exit leads back to the hills")
	_use(p, gate)
	assert_eq(p.map_id, MAP, "and the gate still opens")

func test_the_quest_chain_runs_through_the_real_npcs() -> void:
	var p := tw.spawn_player("Scout", "warrior", "town", Vector2i(36, 32), 25)
	var cap := _npc("captain")
	tw.gs.world.get_map("town").move_creature(p, cap.pos + Vector2i(0, 1))
	tw.send(p, {"t": Proto.C_QUEST_ACCEPT, "npc": cap.id, "quest": "fortress_scouting"})
	assert_eq(tw.gs.quests.state_of(p, "fortress_scouting"), "active")
	tw.gs.world.change_map(p, "ashen_dungeon", Vector2i(57, 38))
	tw.gs.quests.on_step(p)
	tw.gs.world.change_map(p, "bramble_hills", Vector2i(9, 48))
	tw.gs.quests.on_step(p)
	tw.gs.world.change_map(p, "town", cap.pos + Vector2i(0, 1))
	tw.send(p, {"t": Proto.C_QUEST_TURN_IN, "npc": cap.id, "quest": "fortress_scouting"})
	assert_eq(tw.gs.quests.state_of(p, "fortress_scouting"), "done", "the camp and the gate found")
	tw.send(p, {"t": Proto.C_QUEST_ACCEPT, "npc": cap.id, "quest": "fortress_orders"})
	# war orders drop only while this quest is active, from orcs
	var drops := 0
	for i in 200:
		for it in tw.gs.loot.roll("orc", 1.0, p)["items"]:
			if it["id"] == "orc_war_orders": drops += 1
	assert_gt(drops, 30, "orcs carry war orders (%d in 200)" % drops)
	var other := tw.spawn_player("Bystander", "warrior", "town", Vector2i(30, 30), 25)
	var none := 0
	for i in 200:
		for it in tw.gs.loot.roll("orc", 1.0, other)["items"]:
			if it["id"] == "orc_war_orders": none += 1
	assert_eq(none, 0, "nobody else gets the quest papers")
	tw.gs.inventory.add_item(p, "orc_war_orders", 3)
	var mae := _npc("chronicler")
	tw.gs.world.get_map("town").move_creature(p, mae.pos + Vector2i(0, 1))
	tw.send(p, {"t": Proto.C_NPC_TALK, "npc": mae.id, "topic": ""})
	tw.gs.world.get_map("town").move_creature(p, cap.pos + Vector2i(0, 1))
	tw.send(p, {"t": Proto.C_QUEST_TURN_IN, "npc": cap.id, "quest": "fortress_orders"})
	assert_eq(tw.gs.quests.state_of(p, "fortress_orders"), "done")
	assert_eq(tw.gs.inventory.count_item(p, "orc_war_orders"), 0, "the orders were handed over")
	tw.send(p, {"t": Proto.C_QUEST_ACCEPT, "npc": cap.id, "quest": "fortress_open"})
	tw.gs.inventory.add_item(p, "orc_tusk", 5)
	var hilda := _npc("blacksmith")
	tw.gs.world.get_map("town").move_creature(p, hilda.pos + Vector2i(0, 1))
	tw.send(p, {"t": Proto.C_QUEST_TURN_IN, "npc": hilda.id, "quest": "fortress_open"})
	assert_eq(tw.gs.quests.state_of(p, "fortress_open"), "done", "Hilda forged the horn")
	assert_eq(tw.gs.inventory.count_item(p, "orc_warhorn"), 1)
	assert_true(tw.gs.dungeons.meets(p, "quest:fortress_open"), "the gate's requirement is met")
	# saved and loaded: the access stays
	var rec := p.to_record()
	var back := ServerPlayer.from_record(rec)
	assert_eq(str(back.quests["fortress_open"]["state"]), "done")

func _npc(def_id: String) -> WorldEntities.ServerNpc:
	for c in tw.gs.world.entities.values():
		if c is WorldEntities.ServerNpc and c.def.id == def_id:
			return c
	return null

func test_npc_hints_get_clearer_each_time_and_stay() -> void:
	var p := tw.spawn_player("Lost", "warrior", "town", Vector2i(36, 32), 25)
	var cap := _npc("captain")
	tw.gs.world.get_map("town").move_creature(p, cap.pos + Vector2i(0, 1))
	var said: Array = []
	for i in 4:
		tw.send(p, {"t": Proto.C_NPC_TALK, "npc": cap.id, "topic": "fortress"})
		said.append(str(tw.last(p, Proto.S_NPC)["text"]))
	var hints: Array = cap.def.topics["fortress"]
	assert_eq(said[0], str(hints[0]), "first: a nudge")
	assert_eq(said[1], str(hints[1]), "second: more precise")
	assert_eq(said[2], str(hints[2]), "third: clear")
	assert_eq(said[3], str(hints[2]), "and the clear one stays")
	assert_true(str(hints[2]).contains("south-west"), "the clear hint says where")

# ---- puzzles ---------------------------------------------------------------------------------
func test_signs_can_be_read_again() -> void:
	var p := tw.spawn_player("Reader", "warrior", MAP, Vector2i(42, 62), 25)
	var s := _obj(MAP, "The War Chant (broken)")
	_use(p, s)
	var r = tw.last(p, Proto.S_READ)
	assert_true(r != null and str(r["text"]).contains("HORN"), "the broken tablet reads")
	tw.clear_msgs()
	_use(p, s)
	assert_true(tw.last(p, Proto.S_READ) != null, "read again")

func test_the_war_altar_takes_all_or_nothing_and_only_once() -> void:
	var p := tw.spawn_player("Offerer", "warrior", MAP, Vector2i(42, 22), 25)
	var altar := _obj(MAP, "war_altar")
	tw.gs.inventory.add_item(p, "orc_tusk", 5)
	tw.gs.inventory.add_item(p, "shaman_fetish", 1)
	_use(p, altar)
	assert_false(p.flags.has("orc_fortress.altar"), "missing the collar")
	assert_eq(tw.gs.inventory.count_item(p, "orc_tusk"), 5, "nothing taken when something is missing")
	assert_true(_notice(p).contains("Brute's Iron Collar"), "it says what is missing")
	tw.gs.inventory.add_item(p, "brute_collar", 1)
	tw.gs.inventory.add_item(p, "orc_tusk", 3)          # extra tusks stay with the player
	_use(p, altar)
	assert_true(p.flags.has("orc_fortress.altar"), "the altar burns for this character")
	assert_eq(tw.gs.inventory.count_item(p, "orc_tusk"), 3, "exactly five tusks taken")
	assert_eq(tw.gs.inventory.count_item(p, "shaman_fetish"), 0)
	_use(p, altar)
	_use(p, altar)
	assert_eq(tw.gs.inventory.count_item(p, "orc_tusk"), 3, "using it again takes nothing")
	var st = tw.last(p, Proto.S_DUNGEON)
	assert_true(st != null and (st["lit"] as Array).has(altar.id), "the client is told it is lit")

func test_the_war_chant_needs_the_right_order_and_forgives_mistakes() -> void:
	var p := tw.spawn_player("Chanter", "warrior", MAP, Vector2i(42, 49), 25)
	var horn := _obj(MAP, "horn")
	var axe := _obj(MAP, "axe")
	var skull := _obj(MAP, "skull")
	var banner := _obj(MAP, "banner")
	_use(p, horn)
	_use(p, skull)                                      # wrong: the axe comes second
	assert_eq(int(p.flags.get("orc_fortress.chant.step", 0)), 0, "a wrong totem starts it over")
	assert_true(_notice(p).contains("start again"))
	for t in [horn, axe, skull]:
		_use(p, t)
	assert_eq(int(p.flags.get("orc_fortress.chant.step", 0)), 3, "three verses sung")
	_use(p, banner)
	assert_true(p.flags.has("orc_fortress.chant"), "the War Chant is complete")
	assert_false(p.flags.has("orc_fortress.chant.step"))

func test_the_tribute_gate_and_the_chiefs_seal_check_each_character() -> void:
	var p := tw.spawn_player("Sealer", "warrior", MAP, Vector2i(42, 12), 25)
	var gate := _obj(MAP, "Tribute Gate")
	var seal := _obj(MAP, "Chief's Seal")
	_use(p, gate)
	assert_true(p.pos.y >= 11, "the Tribute Gate stays shut without the altar")
	p.flags["orc_fortress.altar"] = 1
	tw.gs.world.move_player_to(p, Vector2i(42, 11))
	_use(p, gate)
	assert_true(p.pos.y <= 9, "through the Tribute Gate: %s" % p.pos)
	tw.gs.world.move_player_to(p, Vector2i(57, 6))
	_use(p, seal)
	assert_false(p.flags.has("orc_fortress.seal"), "the seal needs the chant too")
	assert_true(_notice(p).contains("War Chant"), "it says which socket is dark")
	assert_true(p.pos.x <= 57)
	p.flags["orc_fortress.chant"] = 1
	_use(p, seal)
	assert_true(p.flags.has("orc_fortress.seal"), "the seal breaks for good")
	assert_true(p.pos.x >= 59 and tw.gs.world.get_map(MAP).is_pz(p.pos), "into the lever room: %s" % p.pos)
	_use(p, seal)
	assert_true(p.pos.x <= 57, "and back out the same way")

func test_progress_is_per_character_shared_only_with_present_party_members() -> void:
	var a := tw.spawn_player("Leader", "warrior", MAP, Vector2i(42, 22), 25)
	var b := tw.spawn_player("Friend", "cleric", MAP, Vector2i(44, 22), 25)
	var far := tw.spawn_player("Faraway", "mage", MAP, Vector2i(40, 48), 25)
	var stranger := tw.spawn_player("Stranger", "archer", MAP, Vector2i(40, 22), 25)
	for q in [b, far]:
		tw.send(a, {"t": Proto.C_PARTY_INVITE, "id": q.id})
		tw.send(q, {"t": Proto.C_PARTY_ACCEPT, "id": a.id})
	assert_true(tw.gs.party.same_party(a, b) and tw.gs.party.same_party(a, far), "a party of three")
	_give_tribute(a)
	_use(a, _obj(MAP, "war_altar"))
	assert_true(a.flags.has("orc_fortress.altar"))
	assert_true(b.flags.has("orc_fortress.altar"), "the party member beside the altar took part")
	assert_false(far.flags.has("orc_fortress.altar"), "a member in the yard did not")
	assert_false(stranger.flags.has("orc_fortress.altar"), "another group beside it gets nothing")
	# the stranger's group still does its own altar: nothing was used up for them
	_give_tribute(stranger)
	_use(stranger, _obj(MAP, "war_altar"))
	assert_true(stranger.flags.has("orc_fortress.altar"), "two groups, two altars lit")

func test_progress_survives_logout_and_a_server_restart() -> void:
	var p := tw.spawn_player("Saver", "warrior", MAP, Vector2i(42, 22), 25)
	_give_tribute(p)
	_use(p, _obj(MAP, "war_altar"))
	_use(p, _obj(MAP, "horn"))
	tw.gs.player_sessions.save_player(p)
	var rec: Dictionary = tw.gs.persistence.load_character("Saver")
	var back := ServerPlayer.from_record(rec)
	assert_true(back.flags.has("orc_fortress.altar"), "saved with the character")
	assert_eq(int(back.flags.get("orc_fortress.chant.step", 0)), 1, "a sequence in progress too")
	# a fresh server on the same saves (restart)
	var tw2 := TestWorld.make()
	tw2.gs.persistence = tw.gs.persistence
	var rec2: Dictionary = tw2.gs.persistence.load_character("Saver")
	assert_true(ServerPlayer.from_record(rec2).flags.has("orc_fortress.altar"), "after a restart")

func test_the_seals_quest_follows_the_flags() -> void:
	var p := tw.spawn_player("Questor", "warrior", "town", Vector2i(36, 32), 25)
	for qid in ["fortress_scouting", "fortress_orders", "fortress_open"]:
		p.quests[qid] = {"state": "done", "progress": {}}
	var cap := _npc("captain")
	tw.gs.world.get_map("town").move_creature(p, cap.pos + Vector2i(0, 1))
	tw.send(p, {"t": Proto.C_QUEST_ACCEPT, "npc": cap.id, "quest": "fortress_seals"})
	tw.send(p, {"t": Proto.C_QUEST_TURN_IN, "npc": cap.id, "quest": "fortress_seals"})
	assert_eq(tw.gs.quests.state_of(p, "fortress_seals"), "active", "not before the seals")
	for f in ["orc_fortress.altar", "orc_fortress.chant", "orc_fortress.seal"]:
		tw.gs.dungeons.grant(p, f)
	var log = tw.last(p, Proto.S_QUESTS)
	var entry: Dictionary = (log["quests"] as Array).filter(func(q): return q["id"] == "fortress_seals")[0]
	assert_true(bool(entry["complete"]), "the quest log shows it complete")
	tw.send(p, {"t": Proto.C_QUEST_TURN_IN, "npc": cap.id, "quest": "fortress_seals"})
	assert_eq(tw.gs.quests.state_of(p, "fortress_seals"), "done")

# ---- D-085: bosses without a dungeon wait for it -------------------------------------------
func test_bosses_without_a_dungeon_have_no_lever_and_their_quests_wait() -> void:
	for bid in ["hoarfrost_wyrm", "unspooler"]:          # the Mire Matriarch has her Sanctum since Update 3.0 (D-089)
		var b: Dictionary = tw.gs.bosses.by_id[bid]
		assert_true(bool(b.get("closed", false)), "%s waits for its dungeon" % bid)
		for o in tw.gs.world.get_map(str(b["lever_map"])).objects.values():
			assert_ne(o.type, "boss_lever", "%s: no lever left in %s" % [bid, b["lever_map"]])
		assert_false(tw.gs.data.extra_pz(str(b["lever_map"]), GridUtil.arr_to_v2i(b["slots"][0])), "%s: no safe zone left" % bid)
	assert_false(bool(tw.gs.bosses.by_id["orc_chief"].get("closed", false)), "the Orc Chief stays open")
	var p := tw.spawn_player("Waiter", "warrior", "town", Vector2i(36, 32), 60)
	for qid in ["loose_threads_7", "addon_thread_weaver_1"]:      # mire_mother opened with the Sanctum (D-089)
		var q: Defs.QuestDefinition = tw.gs.data.quests[qid]
		assert_true(q.paused, "%s paused" % qid)
		for r in q.requires:
			p.quests[str(r)] = {"state": "done", "progress": {}}
		assert_false(tw.gs.quests.can_accept(p, q), "%s is not offered" % qid)
	# someone who already had it keeps it
	var mm: Defs.QuestDefinition = tw.gs.data.quests["mire_mother"]
	assert_false(mm.paused, "the Matriarch's quest is open since Update 3.0")
	assert_true(mm.requires.has("mire_waters_open"), "after the Sanctum's waters are opened")
	p.quests["mire_mother"] = {"state": "active", "progress": {}}
	var rec := p.to_record()
	assert_eq(str(ServerPlayer.from_record(rec).quests["mire_mother"]["state"]), "active", "progress kept")
