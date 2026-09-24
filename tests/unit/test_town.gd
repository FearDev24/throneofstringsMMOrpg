extends TestCase
## Hollowmere layout: ramparts reachable only by stairs, sewers round trip, fountain block.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func test_ramparts_are_reached_by_stairs_only() -> void:
	var m := tw.gs.world.get_map("town")
	var path: Array = m.find_path(false, Vector2i(12, 20), Vector2i(7, 10))
	assert_false(path.is_empty(), "a path from the plaza to the west rampart exists")
	var used_stairs := false
	for p in path:
		if m.def.char_at(p) == "H": used_stairs = true
	assert_true(used_stairs, "the path climbs the stairs")
	# every walkable tile next to a rampart tile is rampart or stairs (no stepping off the wall)
	for y in m.def.height:
		for x in m.def.width:
			if m.def.char_at(Vector2i(x, y)) != "k":
				continue
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					var q := Vector2i(x + dx, y + dy)
					if m.is_walkable(q):
						assert_true(m.def.char_at(q) in ["k", "H"], "rampart %s touches open ground at %s" % [Vector2i(x, y), q])

func test_player_walks_up_to_the_wall_and_it_is_not_pz() -> void:
	var p := tw.spawn_player("Guard", "archer", "town", Vector2i(12, 20))
	tw.send(p, {"t": Proto.C_WALK_TO, "x": 7, "y": 12, "r": 0})
	tw.advance(9000)
	assert_eq(p.pos, Vector2i(7, 12), "on the west rampart")
	assert_false(tw.gs.world.get_map("town").is_pz(p.pos), "walls are not a protection zone (archers can shoot from them)")

func test_battlements_block_walking_but_not_arrows() -> void:
	var m := tw.gs.world.get_map("town")
	assert_false(m.is_walkable(Vector2i(6, 12)), "battlement is solid")
	assert_true(m.has_los(Vector2i(7, 12), Vector2i(4, 12)), "can shoot over the battlement")

func test_sewers_round_trip() -> void:
	var p := tw.spawn_player("Sewer Rat", "warrior", "town", Vector2i(20, 33))
	tw.send(p, {"t": Proto.C_MOVE, "d": Fe4rConst.Dir.DOWN})
	tw.advance(600)
	tw.send(p, {"t": Proto.C_MOVE, "d": 0})
	tw.advance(600)
	assert_eq(p.map_id, "hollowmere_sewers", "the grate leads down")
	assert_true(tw.gs.world.get_map("hollowmere_sewers").is_walkable(p.pos))
	var rats := 0
	for c in tw.gs.world.get_map("hollowmere_sewers").creatures.values():
		if c is ServerMonster and c.def.id == "rat": rats += 1
	assert_gt(rats, 10, "sewer rats spawned")
	tw.gs.world.change_map(p, "hollowmere_sewers", Vector2i(3, 4))
	tw.send(p, {"t": Proto.C_MOVE, "d": Fe4rConst.Dir.UP})
	tw.advance(600)
	tw.send(p, {"t": Proto.C_MOVE, "d": 0})
	tw.advance(600)
	assert_eq(p.map_id, "town", "the ladder leads back up")
	assert_eq(p.pos, Vector2i(21, 34))

func test_fountain_basin_solid_but_walkable_behind() -> void:
	var m := tw.gs.world.get_map("town")
	var open := [Vector2i(28, 26), Vector2i(32, 26)]
	for y in range(24, 27):
		for x in range(28, 33):
			var q := Vector2i(x, y)
			assert_eq(m.is_walkable(q), open.has(q), "fountain tile %s" % q)
	for x in range(28, 33):
		assert_true(m.is_walkable(Vector2i(x, 23)), "the row under the far rim is walkable (behind the basin)")
	var p := tw.spawn_player("Stroller", "warrior", "town", Vector2i(30, 21))
	tw.send(p, {"t": Proto.C_WALK_TO, "x": 30, "y": 28, "r": 0})
	tw.advance(9000)
	assert_eq(p.pos, Vector2i(30, 28), "walked around the basin")
