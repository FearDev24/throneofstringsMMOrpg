extends TestCase
## D-122 review (owner 2026-11-06: wrong edges on a mountain): on every map with terrace heights,
## each level change between two neighbouring cells is either a drop (rock on the higher side:
## cliff, front, ledge, rim) or a ramp (open ground on both sides). Rock lying lower than the open
## ground beside it would have its shadow and its lit rim drawn the wrong way round
## (tools/art/check_mountain_edges.py, the same rule).

func _is_rock(t: Defs.TileDefinition) -> bool:
	return t.autoface or t.id.ends_with("_drop") or t.id.ends_with("ledge") or t.id.begins_with("mesa_rim")

func test_every_terrace_edge_is_a_drop_or_a_ramp() -> void:
	var data := GameData.get_instance()
	var maps := 0
	for id in data.maps:
		var m: Defs.MapDefinition = data.maps[id]
		if m.heights.is_empty():
			continue
		maps += 1
		assert_eq(m.heights.size(), m.height, "%s: one heights row per map row" % id)
		var bad: Array = []
		for y in m.height:
			assert_eq(str(m.heights[y]).length(), m.width, "%s: heights row %d is as wide as the map" % [id, y])
			for x in m.width:
				var t := data.tile_for_symbol(str(m.rows[y])[x])
				if not _is_rock(t):
					continue
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nx: int = x + d.x
					var ny: int = y + d.y
					if nx < 0 or ny < 0 or nx >= m.width or ny >= m.height:
						continue
					var nt := data.tile_for_symbol(str(m.rows[ny])[nx])
					if nt.walkable and not _is_rock(nt) and int(str(m.heights[y])[x]) < int(str(m.heights[ny])[nx]):
						bad.append(Vector2i(x, y))
		assert_eq(bad, [], "%s: rock lying lower than the ground beside it" % id)
	assert_eq(maps, 4, "the four mountains carry heights")
