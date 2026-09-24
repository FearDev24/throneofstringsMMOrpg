extends TestCase
## Data integrity: every definition cross-reference resolves, maps are consistent and
## every important point is reachable.

func test_data_validates() -> void:
	var errs := GameData.get_instance().validate()
	for e in errs:
		fail(e)
	assert_true(errs.is_empty(), "data validation errors")

func test_content_minimums() -> void:
	var d := GameData.get_instance()
	for m in ["rat", "wolf", "goblin", "skeleton", "orc", "orc_chief"]:
		assert_true(d.monsters.has(m), "monster " + m)
	for v in ["warrior", "archer", "mage", "cleric"]:
		assert_true(d.vocations.has(v), "vocation " + v)
	var types := {}
	for m in d.maps.values():
		types[m.area_type] = int(types.get(m.area_type, 0)) + 1
	assert_ge(int(types.get("town", 0)), 1, "towns")
	assert_ge(int(types.get("hunt", 0)), 2, "hunts")
	assert_ge(int(types.get("cave", 0)), 1, "caves")
	assert_ge(int(types.get("dungeon", 0)), 1, "dungeons")
	assert_ge(int(types.get("boss", 0)), 1, "boss rooms")
	for t in ["training_sword", "training_axe", "training_club", "training_bow", "training_wand", "training_shield"]:
		assert_true(d.items.has(t), "training item " + t)

func test_xp_curve_monotonic() -> void:
	var d := GameData.get_instance()
	assert_eq(d.xp_for_level(1), 0)
	for l in range(2, 100):
		assert_gt(d.xp_for_level(l), d.xp_for_level(l - 1), "level %d" % l)

## BFS from each map's spawn point: spawns, NPC neighbours, objects and teleports reachable.
func test_maps_connected() -> void:
	var d := GameData.get_instance()
	for mdef in d.maps.values():
		var m := MapInstance.new(mdef, d)
		var seen := {}
		var queue: Array[Vector2i] = [mdef.spawn_point]
		seen[mdef.spawn_point] = true
		assert_true(m.is_walkable(mdef.spawn_point), "%s spawn point walkable" % mdef.id)
		while not queue.is_empty():
			var c: Vector2i = queue.pop_back()
			for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = c + dv
				if not seen.has(n) and m.in_bounds(n) and m.walk[n.y * m.w + n.x] == 1:
					seen[n] = true
					queue.append(n)
		for t in mdef.teleports:
			assert_true(seen.has(GridUtil.arr_to_v2i(t["pos"])), "%s teleport %s reachable" % [mdef.id, t["pos"]])
			var dest: Defs.MapDefinition = d.maps[t["to_map"]]
			var tp := GridUtil.arr_to_v2i(t["to_pos"])
			assert_true(MapInstance.new(dest, d).is_walkable(tp), "%s -> %s landing walkable" % [mdef.id, dest.id])
		for s in mdef.spawns:
			assert_true(seen.has(s.center), "%s spawn %s reachable" % [mdef.id, s.id])
			assert_false(m.is_pz(s.center), "%s spawn %s not in PZ" % [mdef.id, s.id])
		for n2 in mdef.npcs + mdef.objects:
			var p := GridUtil.arr_to_v2i(n2["pos"])
			var ok := false
			for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if seen.has(p + dv): ok = true
			assert_true(ok, "%s %s at %s reachable" % [mdef.id, n2.get("def", n2.get("type", "")), p])
