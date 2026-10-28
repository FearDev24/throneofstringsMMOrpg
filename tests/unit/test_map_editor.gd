extends TestCase
## Map editor model (editor/map_edit_model.gd): drawing tools, undo/redo, the exact file
## format (every existing map re-saves byte for byte) and validation.

const TMP_DIR := "user://test_map_editor/"

var gd: GameData

func before_each() -> void:
	gd = GameData.get_instance()
	DirAccess.make_dir_recursive_absolute(TMP_DIR)

func _count(m: MapEditModel, sym: String) -> int:
	var n := 0
	for row in m.grid:
		for ch in row:
			if ch == sym: n += 1
	return n

func test_paint_brush_sizes() -> void:
	var m := MapEditModel.create("t_paint", "Paint", 20, 20, ".")
	m.paint(Vector2i(5, 5), ":", 1)
	assert_eq(_count(m, ":"), 1, "brush 1")
	m.paint(Vector2i(10, 10), "s", 3)
	assert_eq(_count(m, "s"), 9, "brush 3")
	m.paint(Vector2i(0, 0), "~", 5)
	assert_eq(_count(m, "~"), 9, "brush 5 clipped at the corner (3x3 inside)")
	m.paint(Vector2i(15, 15), "n", 5)
	assert_eq(_count(m, "n"), 25, "brush 5")
	assert_eq(m.get_cell(Vector2i(13, 13)), "n")
	assert_eq(m.get_cell(Vector2i(12, 12)), ".")

func test_rect_line_and_flood_fill() -> void:
	var m := MapEditModel.create("t_fill", "Fill", 16, 12, ".")
	m.fill_rect(Vector2i(8, 6), Vector2i(2, 2), "#", true)
	assert_eq(_count(m, "#"), 7 * 5 - 5 * 3, "rectangle outline")
	m.fill_rect(Vector2i(3, 3), Vector2i(7, 5), "_")
	assert_eq(_count(m, "_"), 15, "filled interior")
	# the walled room is closed: filling outside must not leak in
	var n := m.flood_fill(Vector2i(0, 0), ",")
	assert_eq(n, 16 * 12 - 35, "flood fill stops at the walls")
	assert_eq(m.get_cell(Vector2i(4, 4)), "_")
	assert_eq(m.flood_fill(Vector2i(0, 0), ","), 0, "filling with the same tile does nothing")
	m.line(Vector2i(0, 11), Vector2i(15, 11), ":")
	assert_eq(_count(m, ":"), 16, "horizontal line")
	assert_eq(MapEditModel.line_cells(Vector2i(0, 0), Vector2i(3, 3)).size(), 4, "diagonal line")

func test_undo_redo_tiles_and_things() -> void:
	var m := MapEditModel.create("t_undo", "Undo", 20, 20, ".")
	var before := m.to_json()
	m.begin("stroke")
	m.paint(Vector2i(1, 1), ":", 3)
	m.paint(Vector2i(2, 1), ":", 3)
	m.commit()
	assert_eq(m.undo_size(), 1, "a stroke is one undo step")
	m.add_entity("npcs", {"def": "merchant", "pos": [5, 5]})
	m.add_entity("decor", {"sprite": "fountain", "x": 8, "y": 8, "w": 5, "h": 4})
	m.move_entity("npcs", 0, Vector2i(6, 6))
	m.set_spawn_point(Vector2i(3, 3))
	var edited := m.to_json()
	assert_eq(m.get_entity("npcs", 0)["pos"], [6, 6])
	for i in 5:
		assert_true(m.undo(), "undo %d" % i)
	assert_false(m.can_undo())
	assert_eq(m.to_json(), before, "all undone = the original map")
	for i in 5:
		assert_true(m.redo(), "redo %d" % i)
	assert_eq(m.to_json(), edited, "all redone = the edited map")
	m.undo()
	m.paint(Vector2i(0, 0), "~")
	assert_false(m.can_redo(), "a new edit clears the redo list")

func test_undo_keeps_at_least_100_steps() -> void:
	var m := MapEditModel.create("t_many", "Many", 40, 40, ".")
	var start := m.to_json()
	for i in 150:
		m.set_cell(Vector2i(i % 40, i / 40), ":" if i % 2 == 0 else "s")
	assert_ge(m.undo_size(), 100)
	for i in 150:
		m.undo()
	assert_eq(m.to_json(), start, "150 single steps undone")

func test_resize_and_undo() -> void:
	var m := MapEditModel.create("t_size", "Size", 10, 10, ".")
	m.set_cell(Vector2i(9, 9), "~")
	m.resize(14, 8, ",")
	assert_eq(m.width(), 14)
	assert_eq(m.height(), 8)
	assert_eq(int(m.data["width"]), 14)
	assert_eq(m.get_cell(Vector2i(13, 0)), ",")
	m.undo()
	assert_eq(m.width(), 10)
	assert_eq(m.get_cell(Vector2i(9, 9)), "~")

func test_save_load_round_trip() -> void:
	var m := MapEditModel.create("t_round", "Round Trip", 24, 18, ".", "hunt")
	m.fill_rect(Vector2i(0, 0), Vector2i(23, 17), "T", true)
	m.paint(Vector2i(10, 10), ":", 3)
	m.add_entity("npcs", {"def": "merchant", "pos": [6, 6]})
	m.add_entity("objects", {"type": "depot", "pos": [7, 7]})
	m.add_entity("teleports", {"pos": [2, 9], "to_map": "town", "to_pos": [17, 12]})
	m.add_entity("spawns", {"id": m.new_spawn_id("rat"), "monster": "rat", "center": [15, 10], "radius": 3, "count": 4, "respawn_seconds": 30})
	m.add_entity("decor", {"sprite": "fountain", "x": 4, "y": 12, "w": 5, "h": 4})
	m.add_entity("roofs", {"x": 12, "y": 3, "w": 6, "h": 4, "style": "thatch"})
	m.set_prop("ambient", [0.8, 0.8, 1.0])
	assert_eq(m.save(TMP_DIR), "", "saved")
	var err: Array = []
	var back := MapEditModel.load_map("t_round", TMP_DIR, err)
	assert_true(back != null, "loads back: %s" % [err])
	if back == null:
		return
	assert_eq(back.to_json(), m.to_json(), "identical text after save -> load")
	assert_eq(back.to_dict(), m.to_dict(), "identical map after save -> load")
	assert_eq(FileAccess.get_file_as_string(TMP_DIR + "t_round.json"), back.to_json(), "re-save is byte identical")
	# the keys land where tools/build_maps.gd puts them
	assert_eq(back.to_dict().keys(), ["id", "name", "area_type", "width", "height", "spawn_point", "ambient",
		"npcs", "objects", "teleports", "spawns", "rows", "decor", "roofs"])
	# the game's own loader reads it (definitions + server map instance)
	var def := Defs.MapDefinition.from_dict(JSON.parse_string(FileAccess.get_file_as_string(TMP_DIR + "t_round.json")))
	assert_eq(def.width, 24)
	assert_eq(def.spawns.size(), 1)
	assert_eq(def.spawns[0].monster, "rat")
	var inst := MapInstance.new(def, gd)
	assert_false(inst.is_walkable(Vector2i(0, 0)), "tree border is solid in the server map")
	assert_true(inst.is_walkable(Vector2i(10, 10)))
	assert_true(inst.teleports.has(Vector2i(2, 9)), "portal loaded by the server")
	DirAccess.remove_absolute(TMP_DIR + "t_round.json")

func test_every_existing_map_resaves_unchanged() -> void:
	var ids := MapEditModel.list_maps()
	assert_gt(ids.size(), 5, "maps found")
	for id in ids:
		var text := FileAccess.get_file_as_string(MapEditModel.MAP_DIR + id + ".json")
		var m := MapEditModel.load_map(id)
		assert_true(m != null, "%s loads" % id)
		if m == null:
			continue
		assert_eq(m.to_json(), text, "%s re-saves byte for byte" % id)
		assert_false(m.dirty, "%s is not dirty after loading" % id)
		# an edit and its undo leave the file untouched, too
		m.paint(Vector2i(1, 1), "~", 3)
		m.add_entity("decor", {"sprite": "fountain", "x": 1, "y": 1, "w": 2, "h": 2})
		m.undo()
		m.undo()
		assert_eq(m.to_json(), text, "%s unchanged after edit + undo" % id)
		var v := m.validate(gd)
		assert_eq(v.errors.size(), 0, "%s validates: %s" % [id, v.errors])

func test_ids_cannot_escape_the_maps_folder() -> void:
	for bad in ["", "../town", "a/b", "a\\b", "Town", "c:x", "a.b", "x.json", "..", "name with space", "ação"]:
		assert_false(MapEditModel.valid_id(bad), "rejected id '%s'" % bad)
		assert_eq(MapEditModel.map_path(bad), "", "no path for '%s'" % bad)
	assert_true(MapEditModel.valid_id("new_map_2"))
	assert_eq(MapEditModel.map_path("new_map_2"), "res://resources/maps/new_map_2.json")
	var m := MapEditModel.create("../evil", "Evil", 10, 10)
	assert_ne(m.save(TMP_DIR), "", "saving an invalid id is refused")
	assert_false(FileAccess.file_exists("user://evil.json"))

func test_validation_reports_problems() -> void:
	var m := MapEditModel.create("t_bad", "Bad", 12, 12, ".")
	var v := m.validate(gd)
	assert_eq(v.errors.size(), 0, "a fresh map is valid: %s" % [v.errors])
	m.set_cell(Vector2i(6, 6), "#")
	m.set_spawn_point(Vector2i(6, 6))
	m.set_cell(Vector2i(0, 0), "¬")                 # (no tile uses it; '@' became ruin_wall (D-089), '`' the fort dais (3.1.1), '¤' the chasm (A25))
	m.add_entity("teleports", {"pos": [2, 2], "to_map": "nowhere", "to_pos": [1, 1]})
	m.add_entity("teleports", {"pos": [3, 3], "to_map": "town", "to_pos": [0, 0]})
	m.add_entity("spawns", {"id": "gw_rats_a", "monster": "dragon", "center": [4, 4], "radius": 2, "count": 0, "respawn_seconds": 30})
	m.add_entity("npcs", {"def": "merchant", "pos": [30, 30]})
	var e: Array = m.validate(gd).errors
	var all := "\n".join(PackedStringArray(e))
	assert_true(all.contains("Spawn point 6,6"), "spawn point on a wall")
	assert_true(all.contains("Unknown tile symbol '¬'"), "unknown symbol")
	assert_true(all.contains("'nowhere', which does not exist"), "portal to a missing map")
	assert_true(all.contains("solid tile 0,0 in 'town'"), "portal into a wall of another map")
	assert_true(all.contains("already used in map"), "spawn ids are global")
	assert_true(all.contains("unknown monster 'dragon'"), "unknown monster")
	assert_true(all.contains("count must be at least 1"), "spawn count")
	assert_true(all.contains("outside the map"), "npc out of bounds")

func test_pz_brush_swaps_to_twin_tiles() -> void:
	assert_eq(MapEditModel.pz_twin(".", gd, true), "j", "grass -> garden grass")
	assert_eq(MapEditModel.pz_twin("f", gd, true), "y", "flowers -> garden flowers")
	assert_eq(MapEditModel.pz_twin("T", gd, true), "t", "tree -> garden tree")
	assert_eq(MapEditModel.pz_twin("j", gd, false), ".", "and back")
	assert_eq(MapEditModel.pz_twin("t", gd, false), "T")
	assert_eq(MapEditModel.pz_twin(":", gd, true), "", "dirt has no PZ twin")
	assert_eq(MapEditModel.pz_twin("_", gd, true), "_", "town stone already is PZ")
	var m := MapEditModel.create("t_pz", "PZ", 10, 10, ".")
	m.set_cell(Vector2i(5, 4), ":")
	var missing := m.paint_pz(Vector2i(5, 5), true, gd, 3)
	assert_eq(missing, 1, "the dirt cell is reported")
	assert_eq(_count(m, "j"), 8)
	m.paint_pz(Vector2i(5, 5), false, gd, 3)
	assert_eq(_count(m, "j"), 0, "PZ removed again")

func test_things_pick_move_erase() -> void:
	var m := MapEditModel.create("t_things", "Things", 20, 20, ".")
	m.add_entity("roofs", {"x": 2, "y": 2, "w": 5, "h": 4, "style": "red"})
	m.add_entity("npcs", {"def": "merchant", "pos": [3, 3]})
	var at := m.entities_at(Vector2i(3, 3))
	assert_eq(at.size(), 2)
	assert_eq(at[0][0], "npcs", "the NPC is picked before the roof under it")
	m.add_entity("spawns", {"id": m.new_spawn_id("rat"), "monster": "rat", "center": [10, 10], "radius": 2, "count": 2, "respawn_seconds": 20})
	assert_eq(m.get_entity("spawns", 0)["id"], "t_things_rat_1")
	assert_eq(m.new_spawn_id("rat"), "t_things_rat_2")
	assert_eq(m.erase_things(m.brush_cells(Vector2i(10, 10), 3)), 1, "eraser removes the spawn")
	assert_eq(m.list("spawns").size(), 0)
	assert_eq(m.list("roofs").size(), 1, "the eraser leaves roofs alone")
