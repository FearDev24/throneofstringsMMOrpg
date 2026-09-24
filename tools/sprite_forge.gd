extends SceneTree
## Sprite Forge — turns hand-authored pixel grids (art_src/**/*.sprite.json) into game
## sheets (assets/<category>/<id>.png) plus review previews (build/art_preview/).
## Used by the pixel-artist agent (.claude/agents/pixel-artist.md) and by humans.
##
##   godot --headless --path . --script res://tools/sprite_forge.gd -- art_src/characters/warrior.sprite.json
##   godot --headless --path . --script res://tools/sprite_forge.gd -- all
##   ... -- all --no-export     (previews only; never touches assets/)
##
## Sprite file:
## {
##   "id": "warrior", "category": "characters", "size": 16,
##   "outline": "auto",                 // auto = 1-px outline around opaque pixels (default); "none" = drawn by hand
##   "palette": {".": "transparent", "R": "red", "m": "steel_hi", "x": "#ff00ff"},   // names from art_src/palette.json
##   "frames": [ [16 rows x 16 chars], ... ]   // characters/NPCs/monsters: [IDLE, WALK_A, WALK_B]
## }
## Non-square art (e.g. the 80x64 fountain) adds "width" and "height" (frames are then
## `height` rows of `width` chars; "outline" must be "none").

const PREVIEW_DIR := "res://build/art_preview/"
const SCALE := 8

var master := {}
var outline_color := Color("#1a1420")
var errors := 0
var anchor: Image = null          # style anchor (the user's mage), shown next to every preview

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var export_assets := not args.has("--no-export")
	var pal = DefUtil.load_json("res://art_src/palette.json")
	if pal is Dictionary:
		for k in pal.get("colors", {}):
			master[k] = Color(str(pal["colors"][k]))
	outline_color = master.get("outline", outline_color)
	if pal is Dictionary and str(pal.get("anchor", "")) != "":
		var ap := ProjectSettings.globalize_path(str(pal["anchor"]))
		if FileAccess.file_exists(ap):
			anchor = Image.load_from_file(ap)
			anchor.convert(Image.FORMAT_RGBA8)
	var files: Array = []
	for a in args:
		if a == "all":
			files.append_array(_walk("res://art_src"))
		elif a.ends_with(".sprite.json"):
			files.append(a if a.begins_with("res://") else "res://" + a.replace("\\", "/"))
	if files.is_empty():
		print("usage: -- <file.sprite.json>... | all  [--no-export]")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(PREVIEW_DIR)
	var sheets: Array = []
	for f in files:
		var r := _forge(f, export_assets)
		if not r.is_empty():
			sheets.append(r)
	if sheets.size() > 1:
		_contact_sheet(sheets)
	print("forge: %d sprite(s), %d error(s)" % [sheets.size(), errors])
	quit(1 if errors > 0 else 0)

func _walk(dir: String) -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".sprite.json"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_walk(dir.path_join(d)))
	return out

func _err(file: String, msg: String) -> void:
	errors += 1
	print("ERROR %s: %s" % [file, msg])

func _resolve(v: String, file: String) -> Color:
	if v == "transparent" or v == "":
		return Color(0, 0, 0, 0)
	if v.begins_with("#"):
		return Color(v)
	if master.has(v):
		return master[v]
	_err(file, "unknown palette color '%s'" % v)
	return Color(1, 0, 1)

func _forge(file: String, export_assets: bool) -> Dictionary:
	var d = DefUtil.load_json(file)
	if not (d is Dictionary):
		_err(file, "not valid JSON")
		return {}
	var id := str(d.get("id", file.get_file().get_basename().get_basename()))
	var cat := str(d.get("category", file.get_base_dir().get_file()))
	var size := int(d.get("size", 16))
	var fw := int(d.get("width", size))
	var fh := int(d.get("height", size))
	var frames: Array = d.get("frames", [])
	if frames.is_empty():
		_err(file, "no frames")
		return {}
	var pal := {}
	for k in d.get("palette", {}):
		if str(k).length() != 1:
			_err(file, "palette key '%s' must be 1 character" % k)
			continue
		pal[str(k)] = _resolve(str(d["palette"][k]), file)
	if not pal.has("."):
		pal["."] = Color(0, 0, 0, 0)
	var ol := outline_color
	if d.has("outline_color"):
		ol = _resolve(str(d["outline_color"]), file)
	var img := Image.create_empty(fw * frames.size(), fh, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var used := {}
	for fi in frames.size():
		var rows: Array = frames[fi]
		if rows.size() != fh:
			_err(file, "frame %d has %d rows (expected %d)" % [fi, rows.size(), fh])
			continue
		for y in fh:
			var row := str(rows[y])
			if row.length() != fw:
				_err(file, "frame %d row %d has %d chars (expected %d): \"%s\"" % [fi, y, row.length(), fw, row])
				continue
			for x in fw:
				var ch := row[x]
				if not pal.has(ch):
					_err(file, "frame %d row %d: char '%s' not in palette" % [fi, y, ch])
					continue
				var c: Color = pal[ch]
				if c.a > 0.0:
					img.set_pixel(fi * fw + x, y, c)
					used[c.to_html(false)] = true
		if str(d.get("outline", "auto")) == "auto" and fw == size and fh == size:
			for i in size:
				for q in [Vector2i(i, 0), Vector2i(i, size - 1), Vector2i(0, i), Vector2i(size - 1, i)]:
					if img.get_pixel(fi * size + q.x, q.y).a > 0.0:
						print("WARN %s frame %d: pixel at edge %s leaves no room for the outline" % [id, fi, q])
						break
			_outline_frame(img, fi * size, size, ol)
	# warnings
	if used.size() > 20:
		print("WARN %s: %d distinct colors (keep it <= ~16 for a clean look)" % [id, used.size()])
	if export_assets:
		var out_dir := "res://assets/%s" % cat
		DirAccess.make_dir_recursive_absolute(out_dir)
		img.save_png("%s/%s.png" % [out_dir, id])
	if fw != size or fh != size:
		var big := img.duplicate()
		big.resize(img.get_width() * 4, img.get_height() * 4, Image.INTERPOLATE_NEAREST)
		big.save_png(PREVIEW_DIR + "%s.png" % id)
		print("ok %s/%s  %dx%d  (non-square)  %d colors" % [cat, id, img.get_width(), img.get_height(), used.size()])
		return {"id": id, "img": img, "size": maxi(fw, fh), "frames": frames.size()}
	var prev := _mosaic(img, size, file) if cat == "tiles" else _preview(img, size, frames.size())
	prev.save_png(PREVIEW_DIR + "%s.png" % id)
	print("ok %s/%s  %dx%d  %d frame(s)  %d colors  -> %s" % [cat, id, img.get_width(), img.get_height(), frames.size(), used.size(),
		("assets/%s/%s.png" % [cat, id]) if export_assets else "(preview only)"])
	return {"id": id, "img": img, "size": size, "frames": frames.size()}

func _outline_frame(img: Image, ox: int, size: int, col: Color) -> void:
	var opaque := {}
	for y in size:
		for x in size:
			if img.get_pixel(ox + x, y).a > 0.0:
				opaque[Vector2i(x, y)] = true
	for y in size:
		for x in size:
			if opaque.has(Vector2i(x, y)):
				continue
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if opaque.has(Vector2i(x, y) + o):
					img.set_pixel(ox + x, y, col)
					break

## Preview: frames at 8x on a checkerboard, then 3x on grass / floor / dungeon tiles.
func _preview(img: Image, size: int, nframes: int) -> Image:
	var fw := size * SCALE
	var pad := 8
	var w := maxi(nframes * (fw + pad) + pad, 3 * ((size * 3 + 4) * nframes + 12 + 54) + pad)
	var h := fw + pad * 3 + size * 3 + 24
	var out := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	out.fill(Color("#3a3f4a"))
	for fi in nframes:
		var x0 := pad + fi * (fw + pad)
		for yy in fw:
			for xx in fw:
				var checker := ((xx / SCALE) + (yy / SCALE)) % 2 == 0
				var c := Color("#9aa0aa") if checker else Color("#b8bdc6")
				var p := img.get_pixel(fi * size + xx / SCALE, yy / SCALE)
				if p.a > 0.0:
					c = p
				out.set_pixel(x0 + xx, pad + yy, c)
	var tiles := ["grass", "town_stone", "dungeon_floor"]
	var ty := fw + pad * 2
	var tx := pad
	for tid in tiles:
		var tile := _tile_img(tid)
		if anchor != null and size == 16:
			# style anchor (frame 0 of the user's mage) on the same background, for comparison
			for yy in 48:
				for xx in 48:
					var c0: Color = tile.get_pixel((xx / 3) % 16, (yy / 3) % 16) if tile else Color("#4f9b3f")
					var p0 := anchor.get_pixel(xx / 3, yy / 3)
					if p0.a > 0.0:
						c0 = p0
					if tx + xx < w and ty + yy < h:
						out.set_pixel(tx + xx, ty + yy, c0)
			tx += 48 + 2
			for yy in 48:
				if tx < w and ty + yy < h:
					out.set_pixel(tx, ty + yy, Color("#fbf236"))
			tx += 4
		for fi in nframes:
			for yy in size * 3:
				for xx in size * 3:
					var c: Color = tile.get_pixel((xx / 3) % 16, (yy / 3) % 16) if tile else Color("#4f9b3f")
					var p := img.get_pixel(fi * size + xx / 3, yy / 3)
					if p.a > 0.0:
						c = p
					if tx + xx < w and ty + yy < h:
						out.set_pixel(tx + xx, ty + yy, c)
			tx += size * 3 + 4
		tx += 12
	return out

## Tiles: 8x single tile + a 3x mosaic mixing the tile with its variants (<id>_v1, <id>_v2...)
## found in art_src/tiles, so seams and repetition are visible, with the anchor mage on top.
func _mosaic(img: Image, size: int, file: String) -> Image:
	var base_id := file.get_file().get_basename().get_basename()
	var root_id := base_id.get_slice("_v", 0) if base_id.contains("_v") else base_id
	var variants: Array = [img]
	for n in range(1, 8):
		var vp := "res://art_src/tiles/%s_v%d.sprite.json" % [root_id, n]
		if FileAccess.file_exists(vp) and vp != file:
			var sub := _render_only(vp)
			if sub: variants.append(sub)
	var cols := 10
	var rows := 5
	var out := Image.create_empty(size * 8 + 16 + cols * size * 3, maxi(size * 8, rows * size * 3) + 16, false, Image.FORMAT_RGBA8)
	out.fill(Color("#3a3f4a"))
	for yy in size * 8:
		for xx in size * 8:
			out.set_pixel(8 + xx, 8 + yy, img.get_pixel(xx / 8, yy / 8))
	var ox := size * 8 + 16
	for ty in rows:
		for tx in cols:
			var v: Image = variants[abs(hash(Vector2i(tx, ty))) % variants.size()]
			for yy in size * 3:
				for xx in size * 3:
					out.set_pixel(ox + tx * size * 3 + xx, 8 + ty * size * 3 + yy, v.get_pixel(xx / 3, yy / 3))
	if anchor != null:
		for yy in 48:
			for xx in 48:
				var p := anchor.get_pixel(xx / 3, yy / 3)
				if p.a > 0.0:
					out.set_pixel(ox + 4 * 48 + xx, 8 + 2 * 48 + yy, p)
	return out

func _render_only(file: String) -> Image:
	var d = DefUtil.load_json(file)
	if not (d is Dictionary): return null
	var size := int(d.get("size", 16))
	var pal := {".": Color(0, 0, 0, 0)}
	for k in d.get("palette", {}):
		pal[str(k)] = _resolve(str(d["palette"][k]), file)
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var rows: Array = d["frames"][0]
	for y in size:
		for x in size:
			var ch := str(rows[y])[x]
			if pal.has(ch): img.set_pixel(x, y, pal[ch])
	return img

func _tile_img(tid: String) -> Image:
	for p in ["res://assets/tiles/%s.png" % tid, "res://assets/placeholders/tiles/%s.png" % tid]:
		if FileAccess.file_exists(p):
			var i := Image.load_from_file(ProjectSettings.globalize_path(p))
			if i:
				i.convert(Image.FORMAT_RGBA8)
				return i
	return null

func _contact_sheet(sheets: Array) -> void:
	var cell := 16 * 4 * 3 + 8
	var cols := 4
	var rows := int(ceil(sheets.size() / float(cols)))
	var out := Image.create_empty(cols * cell, rows * (16 * 4 + 8) * 2, false, Image.FORMAT_RGBA8)
	out.fill(Color("#3a3f4a"))
	for i in sheets.size():
		var s: Dictionary = sheets[i]
		var img: Image = s["img"]
		var sc := 4 if int(s["size"]) <= 16 else 2
		var x0 := (i % cols) * cell + 4
		var y0 := (i / cols) * (16 * 4 + 8) * 2 + 4
		for yy in img.get_height() * sc:
			for xx in img.get_width() * sc:
				var p := img.get_pixel(xx / sc, yy / sc)
				if p.a > 0.0 and x0 + xx < out.get_width() and y0 + yy < out.get_height():
					out.set_pixel(x0 + xx, y0 + yy, p)
	out.save_png(PREVIEW_DIR + "_contact.png")
	print("contact sheet -> build/art_preview/_contact.png")
