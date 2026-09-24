extends TestCase
## NPC life: strolls around the spawn tile within its radius, pauses and faces nearby players.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _npc(def_id: String) -> WorldEntities.ServerNpc:
	for c in tw.gs.world.entities.values():
		if c is WorldEntities.ServerNpc and c.def.id == def_id:
			return c
	return null

func test_npcs_stroll_inside_their_radius() -> void:
	var elsa := _npc("warden")
	var brom := _npc("merchant")
	var seen := {}
	var m := tw.gs.world.get_map("town")
	for i in 120:                              # 120 s of game time, sampled each second
		tw.advance(1000)
		seen[elsa.pos] = true
		assert_true(GridUtil.dist(elsa.pos, elsa.home) <= 2, "Elsa stays within 2 tiles (at %s)" % elsa.pos)
		assert_true(GridUtil.dist(brom.pos, brom.home) <= 1, "Brom stays behind his counter (at %s)" % brom.pos)
		assert_false(m.teleports.has(elsa.pos), "never stands on a teleport")
		assert_true(m.is_pz(elsa.pos), "never leaves the protection zone")
	assert_gt(seen.size(), 2, "Elsa actually walked around (%d tiles visited)" % seen.size())

func test_npc_stops_and_faces_a_nearby_player() -> void:
	var elsa := _npc("warden")
	var spot := elsa.pos + Vector2i(-2, 0)
	var p := tw.spawn_player("Chatty", "warrior", "town", spot)
	var at := elsa.pos
	tw.advance(20000)
	assert_eq(elsa.pos, at, "stays put while a player is within 2 tiles")
	assert_true(elsa.facing_left, "turned to the player on her left")

func test_talking_still_works_while_npcs_stroll() -> void:
	var brom := _npc("merchant")
	var p := tw.spawn_player("Buyer", "warrior", "town", brom.home + Vector2i(0, 2))
	tw.advance(8000)
	tw.clear_msgs()
	tw.send(p, {"t": Proto.C_NPC_TALK, "npc": brom.id, "topic": ""})
	assert_gt(tw.msgs(p, Proto.S_NPC).size(), 0, "dialog opens")
