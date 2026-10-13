extends TestCase
## Enforces the DEPTH rule of docs/ART_STANDARD.md for every tile, object and map decor, so
## new assets can only be added with depth (characters can walk behind and be hidden).

func _art(cat: String, id: String) -> Image:
	var path := "res://assets/%s/%s.png" % [cat, id]
	if not ResourceLoader.exists(path):
		return null
	var tex := load(path) as Texture2D
	var img := tex.get_image() if tex else null
	if img and img.is_compressed():
		img.decompress()
	return img

## Art taller than `footprint_px` whose lowest opaque row is at the bottom (base on the ground).
func _check_standing(cat: String, id: String, footprint_px: int, who: String) -> void:
	var img := _art(cat, id)
	assert_true(img != null, "%s: final art assets/%s/%s.png exists" % [who, cat, id])
	if img == null:
		return
	assert_gt(img.get_height(), footprint_px, "%s: art (%d px) must rise above its footprint (%d px)" % [who, img.get_height(), footprint_px])
	var lowest := -1
	for y in range(img.get_height() - 1, -1, -1):
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.0:
				lowest = y
				break
		if lowest >= 0:
			break
	assert_true(lowest >= img.get_height() - 3, "%s: base must stand on the bottom rows (lowest opaque row %d of %d)" % [who, lowest, img.get_height()])

func test_walls_have_front_and_height() -> void:
	for t in GameData.get_instance().tiles:
		if t.autoface:
			assert_gt(t.height_px, 0, "wall %s needs height_px (rises above its tile)" % t.id)

func test_tile_decor_stands_on_ground_and_rises() -> void:
	var gd := GameData.get_instance()
	for t in gd.tiles:
		if t.decor.is_empty():
			continue
		assert_true(t.ground == "auto" or gd.tiles_by_id.has(t.ground), "decor tile %s needs a ground tile (or \"auto\")" % t.id)
		for sid in t.decor:
			_check_standing("objects", str(sid), 16, "decor %s/%s" % [t.id, sid])

func test_map_decor_rises_above_footprint() -> void:
	var gd := GameData.get_instance()
	for m in gd.maps.values():
		for d in m.decor:
			_check_standing("objects", str(d.get("sprite", "")), int(d.get("h", 1)) * 16, "map %s decor %s" % [m.id, d.get("sprite", "")])

func test_interactive_objects_rise_above_their_tile() -> void:
	var types := {}
	for m in GameData.get_instance().maps.values():
		for o in m.objects:
			types[str(o.get("sprite", o.get("type", "")))] = true      # dungeon objects name their art (D-084)
	for ty in types:
		_check_standing("objects", ty, 16, "object %s" % ty)

func test_houses_have_roofs_with_lift() -> void:
	for m in GameData.get_instance().maps.values():
		for r in m.roofs:
			assert_ge(int(r.get("lift", 1)), 1, "roof in %s rises above the back wall" % m.id)
