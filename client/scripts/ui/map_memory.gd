class_name MapMemory
extends RefCounted
## What the player has explored of each map (fog) and the marks they set, shared by the minimap and
## the world map (docs/tibia_reference, lots L1/L2). Client-only and per character, saved in
## user://minimap.cfg (compressed): nothing reaches the server and no save changes.
## The starting city is known from the start, so nobody opens the game to a black Hollowmere.

const CFG := "user://minimap.cfg"
const REVEAL := Vector2i(12, 9)          # tiles revealed round the player (about the map view)
const KNOWN_MAPS := ["town"]             # revealed whole on the first visit
const MARK_COLORS := [Color(1, 0.85, 0.2), Color(1, 0.3, 0.25), Color(0.35, 0.9, 0.4), Color(0.4, 0.7, 1), Color(0.85, 0.5, 1)]
const MAX_MARKS := 60                    # per map

static var _inst: MapMemory
var character := ""
var _maps := {}                          # map_id -> {w, h, seen: PackedByteArray, marks: Array, img: Image, tex: ImageTexture, dirty}
var _save_acc := 0.0

static func get_for(name: String) -> MapMemory:
	var key := name.to_lower()
	if _inst == null or _inst.character != key:
		if _inst:
			_inst.save()
		_inst = MapMemory.new()
		_inst.character = key
	return _inst

## The fog option (Menu > Interface): on unless the player switched it off. Read once, then kept.
const UI_PREFS := "user://ui_prefs.cfg"
static var _fog := -1

static func fog_enabled() -> bool:
	if _fog < 0:
		var cf := ConfigFile.new()
		cf.load(UI_PREFS)
		_fog = 1 if bool(cf.get_value("map", "fog", true)) else 0
	return _fog == 1

static func set_fog_enabled(on: bool) -> void:
	_fog = 1 if on else 0
	var cf := ConfigFile.new()
	cf.load(UI_PREFS)
	cf.set_value("map", "fog", on)
	cf.save(UI_PREFS)

func _key(map_id: String) -> String:
	return "%s:%s" % [character, map_id]

func ensure(map_id: String, w: int, h: int) -> Dictionary:
	if _maps.has(map_id):
		return _maps[map_id]
	var e := {"w": w, "h": h, "seen": PackedByteArray(), "marks": [], "dirty": false}
	e["seen"].resize(w * h)
	var cf := ConfigFile.new()
	var loaded := false
	if cf.load(CFG) == OK:
		var raw = cf.get_value("seen", _key(map_id)) if cf.has_section_key("seen", _key(map_id)) else null
		if raw is PackedByteArray and raw.size() > 0:
			var un: PackedByteArray = (raw as PackedByteArray).decompress(w * h, FileAccess.COMPRESSION_DEFLATE)
			if un.size() == w * h:
				e["seen"] = un
				loaded = true
		var mk = cf.get_value("marks", _key(map_id), [])
		if mk is Array:
			e["marks"] = mk
	if not loaded and map_id in KNOWN_MAPS:
		e["seen"].fill(1)
		e["dirty"] = true
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.02, 0.02, 0.03, 1))
	var seen: PackedByteArray = e["seen"]
	for y in h:
		for x in w:
			if seen[y * w + x] != 0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	e["img"] = img
	e["tex"] = ImageTexture.create_from_image(img)
	_maps[map_id] = e
	return e

## Reveals round `at`; true when something new was seen.
func reveal(map_id: String, at: Vector2i) -> bool:
	if not _maps.has(map_id):
		return false
	var e: Dictionary = _maps[map_id]
	var w: int = e["w"]
	var h: int = e["h"]
	var seen: PackedByteArray = e["seen"]
	var img: Image = e["img"]
	var changed := false
	for y in range(maxi(0, at.y - REVEAL.y), mini(h, at.y + REVEAL.y + 1)):
		for x in range(maxi(0, at.x - REVEAL.x), mini(w, at.x + REVEAL.x + 1)):
			var i := y * w + x
			if seen[i] == 0:
				seen[i] = 1
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				changed = true
	if changed:
		e["seen"] = seen
		(e["tex"] as ImageTexture).update(img)
		e["dirty"] = true
	return changed

func is_seen(map_id: String, x: int, y: int) -> bool:
	if not fog_enabled() or not _maps.has(map_id):
		return true
	var e: Dictionary = _maps[map_id]
	return x >= 0 and y >= 0 and x < int(e["w"]) and y < int(e["h"]) and (e["seen"] as PackedByteArray)[y * int(e["w"]) + x] != 0

func fog_texture(map_id: String) -> ImageTexture:
	return _maps[map_id]["tex"] if _maps.has(map_id) and fog_enabled() else null

func seen_count(map_id: String) -> int:
	var n := 0
	if _maps.has(map_id):
		for b in _maps[map_id]["seen"]:
			n += b
	return n

func marks(map_id: String) -> Array:
	return (_maps[map_id]["marks"] as Array).duplicate(true) if _maps.has(map_id) else []

## A mark on the tile, or off when one is within a tile of it. Colours rotate.
func toggle_mark(map_id: String, t: Vector2i) -> void:
	if not _maps.has(map_id):
		return
	var e: Dictionary = _maps[map_id]
	var ms: Array = e["marks"]
	for i in ms.size():
		if absi(int(ms[i][0]) - t.x) <= 1 and absi(int(ms[i][1]) - t.y) <= 1:
			ms.remove_at(i)
			e["dirty"] = true
			save()
			return
	if ms.size() >= MAX_MARKS:
		return
	var nxt := (int(ms[-1][2]) + 1) % MARK_COLORS.size() if not ms.is_empty() else 0
	ms.append([t.x, t.y, nxt])
	e["dirty"] = true
	save()

## Maps this character has explored (for the world map's list).
func visited() -> Array:
	var out: Array = []
	var cf := ConfigFile.new()
	if cf.load(CFG) == OK and cf.has_section("seen"):
		for k in cf.get_section_keys("seen"):
			if str(k).begins_with(character + ":"):
				out.append(str(k).substr(character.length() + 1))
	for m in _maps:
		if not out.has(m):
			out.append(m)
	return out

func tick(delta: float) -> void:
	_save_acc += delta
	if _save_acc >= 5.0:
		save()

func save() -> void:
	_save_acc = 0.0
	var any := false
	for m in _maps:
		if _maps[m]["dirty"]:
			any = true
	if not any or character == "":
		return
	var cf := ConfigFile.new()
	cf.load(CFG)
	for m in _maps:
		var e: Dictionary = _maps[m]
		if e["dirty"]:
			cf.set_value("seen", _key(m), (e["seen"] as PackedByteArray).compress(FileAccess.COMPRESSION_DEFLATE))
			cf.set_value("marks", _key(m), e["marks"])
			e["dirty"] = false
	cf.save(CFG)
