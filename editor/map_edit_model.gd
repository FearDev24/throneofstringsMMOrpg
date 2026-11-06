class_name MapEditModel
extends RefCounted
## The map editor's document: one map from resources/maps/<id>.json, its drawing tools and
## undo history. Pure data (no nodes), so tests can drive it without a window.
##
## The file format is exactly the one the server and client already load (docs/DATA_FORMATS.md):
## keys keep their order, integers stay integers, and the text is JSON.stringify(map, "  ") with
## no trailing newline, the same output as tools/build_maps.gd. Loading a map and saving it
## unchanged gives back the same bytes.

const MAP_DIR := "res://resources/maps/"
const TS_PX := 16
const MIN_SIZE := 8
const MAX_SIZE := 256
const UNDO_LIMIT := 200
const MAX_FILE_BYTES := 4 * 1024 * 1024
const AREA_TYPES := ["town", "hunt", "cave", "dungeon", "boss"]
const OBJECT_TYPES := ["training_dummy", "training_statue", "depot", "boss_lever", "forge",
	"sign", "altar", "mechanism", "seal", "gate", "portal",     # dungeon objects (DungeonService, D-084)
	"gather", "brew", "valve", "gauge"]                          # the Sanctum's puzzles (D-089)
const ROOF_STYLES := ["red", "slate", "thatch"]
## Placed things, in "top-most first" order for picking.
const KINDS := ["npcs", "objects", "teleports", "spawns", "decor", "roofs"]
## Canonical key order (tools/build_maps.gd): a key added by the editor lands at its place,
## keys already in the file keep theirs.
const KEY_ORDER := ["id", "name", "area_type", "width", "height", "spawn_point", "ambient",
	"npcs", "objects", "teleports", "spawns", "monster_block", "chase", "torch", "rows", "heights", "decor", "roofs"]
## Optional keys: written only when used, or when the file already had them.
const OPTIONAL := ["ambient", "decor", "roofs", "monster_block", "chase", "torch", "heights"]

var data := {}                  # every map field in file order; "rows" is a placeholder (see grid)
var grid: Array = []            # grid[y][x] = one-character tile symbol
var dirty := false
var _orig_keys := {}            # keys present in the loaded file (kept even when emptied)
var _undo: Array = []
var _redo: Array = []
var _cur = null                 # action being recorded (see begin)

# ---- create / load / save -------------------------------------------------------------

## A new map filled with `fill` (build_maps.gd key order).
static func create(id: String, map_name: String, w: int, h: int, fill := ".", area := "hunt") -> MapEditModel:
	var m := MapEditModel.new()
	w = clampi(w, MIN_SIZE, MAX_SIZE)
	h = clampi(h, MIN_SIZE, MAX_SIZE)
	m.data = {"id": id, "name": map_name, "area_type": area, "width": w, "height": h,
		"spawn_point": [w / 2, h / 2], "npcs": [], "objects": [], "teleports": [], "spawns": [], "rows": []}
	for y in h:
		var row: Array = []
		row.resize(w)
		row.fill(fill.substr(0, 1) if fill != "" else ".")
		m.grid.append(row)
	for k in m.data:
		m._orig_keys[k] = true
	m.dirty = true
	return m

static func from_dict(d: Dictionary) -> MapEditModel:
	var m := MapEditModel.new()
	m.data = {}
	for k in d:
		var key := str(k)
		# ambient is a colour: its floats stay floats (1.0 must not become 1)
		m.data[key] = d[k] if key == "ambient" else _ints(d[k])
		m._orig_keys[key] = true
	var rows: Array = d.get("rows", []) if d.get("rows") is Array else []
	var h := int(m.data.get("height", rows.size()))
	var w := int(m.data.get("width", str(rows[0]).length() if rows.size() > 0 else 0))
	h = clampi(h, 1, MAX_SIZE)
	w = clampi(w, 1, MAX_SIZE)
	m.grid = []
	for y in h:
		var s: String = str(rows[y]) if y < rows.size() else ""
		var row: Array = []
		for x in w:
			row.append(s[x] if x < s.length() else " ")
		m.grid.append(row)
	m.data["rows"] = []
	if not m.data.has("width"): m._put("width", w)
	if not m.data.has("height"): m._put("height", h)
	return m

## Loads resources/maps/<id>.json. Returns null (and `err[0]` = reason) on failure.
static func load_map(id: String, dir := MAP_DIR, err: Array = []) -> MapEditModel:
	if not valid_id(id):
		err.append("Invalid map id '%s' (use a-z, 0-9 and _)." % id)
		return null
	var path := dir + id + ".json"
	if not FileAccess.file_exists(path):
		err.append("Map file not found: %s" % path)
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MAX_FILE_BYTES:
		err.append("Cannot read %s." % path)
		return null
	var parsed = JSON.parse_string(f.get_as_text())
	if not parsed is Dictionary:
		err.append("%s is not valid JSON." % path)
		return null
	return from_dict(parsed)

## Map ids are file names: lowercase letters, digits and underscores only, so a name can
## never climb out of resources/maps/ ("../x", "a/b", "C:" are all rejected).
static func valid_id(id: String) -> bool:
	if id.length() < 1 or id.length() > 48:
		return false
	for ch in id:
		if not ((ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_"):
			return false
	return true

## The only path the editor ever writes to ("" for an invalid id).
static func map_path(id: String, dir := MAP_DIR) -> String:
	return dir + id + ".json" if valid_id(id) else ""

## Map ids found in the maps folder (sorted).
static func list_maps(dir := MAP_DIR) -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".json") and valid_id(f.get_basename()):
			out.append(f.get_basename())
	out.sort()
	return out

func to_dict() -> Dictionary:
	var d := {}
	for k in data:
		if k in OPTIONAL and not _orig_keys.has(k) and _is_empty(data[k]):
			continue
		if k == "rows":
			d[k] = rows()
		elif data[k] is Array or data[k] is Dictionary:
			d[k] = data[k].duplicate(true)
		else:
			d[k] = data[k]
	return d

func to_json() -> String:
	return JSON.stringify(to_dict(), "  ", false)

## Writes resources/maps/<id>.json. Returns "" on success or the reason it refused.
func save(dir := MAP_DIR) -> String:
	var path := map_path(map_id(), dir)
	if path == "":
		return "Invalid map id '%s' (use a-z, 0-9 and _)." % map_id()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return "Cannot write %s (%s)." % [path, error_string(FileAccess.get_open_error())]
	f.store_string(to_json())
	f.close()
	dirty = false
	for k in data:
		if not (k in OPTIONAL and _is_empty(data[k])):
			_orig_keys[k] = true
	return ""

func rows() -> Array:
	var out: Array = []
	for row in grid:
		out.append("".join(PackedStringArray(row)))
	return out

func to_definition() -> Defs.MapDefinition:
	return Defs.MapDefinition.from_dict(to_dict())

# ---- properties ---------------------------------------------------------------------------

func map_id() -> String: return str(data.get("id", ""))
func width() -> int: return grid[0].size() if grid.size() > 0 else 0
func height() -> int: return grid.size()
func in_bounds(p: Vector2i) -> bool: return p.x >= 0 and p.y >= 0 and p.x < width() and p.y < height()
func spawn_point() -> Vector2i: return _v(data.get("spawn_point", [0, 0]))

func set_prop(key: String, value) -> void:
	if data.get(key) == value:
		return
	var own := _auto("Change " + key)
	_touch_meta()
	_put(key, value)
	_end_auto(own)

func set_spawn_point(p: Vector2i) -> void:
	if in_bounds(p):
		set_prop("spawn_point", [p.x, p.y])

## Grows or crops the map (the top-left corner stays put); new cells get `fill`.
func resize(w: int, h: int, fill := ".") -> void:
	w = clampi(w, MIN_SIZE, MAX_SIZE)
	h = clampi(h, MIN_SIZE, MAX_SIZE)
	if w == width() and h == height():
		return
	var own := _auto("Resize")
	_touch_meta()
	if _cur.grid_before == null:
		_cur.grid_before = grid.duplicate(true)
	var g: Array = []
	for y in h:
		var row: Array = []
		for x in w:
			row.append(grid[y][x] if y < height() and x < width() else fill)
		g.append(row)
	grid = g
	_put("width", w)
	_put("height", h)
	_cur.grid_after = true
	_end_auto(own)

# ---- tiles --------------------------------------------------------------------------------

func get_cell(p: Vector2i) -> String:
	return grid[p.y][p.x] if in_bounds(p) else ""

func set_cell(p: Vector2i, sym: String) -> void:
	if not in_bounds(p) or sym.length() != 1:
		return
	var old: String = grid[p.y][p.x]
	if old == sym:
		return
	var own := _auto("Paint")
	if _cur.cells.has(p):
		_cur.cells[p][1] = sym
	else:
		_cur.cells[p] = [old, sym]
	grid[p.y][p.x] = sym
	dirty = true
	_end_auto(own)

## Cells covered by a square brush of `size` (1, 3, 5...) centred on p.
func brush_cells(p: Vector2i, size: int) -> Array:
	var r := maxi(0, (size - 1) / 2)
	var out: Array = []
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var q := p + Vector2i(dx, dy)
			if in_bounds(q):
				out.append(q)
	return out

func paint(p: Vector2i, sym: String, size := 1) -> void:
	var own := _auto("Paint")
	for q in brush_cells(p, size):
		set_cell(q, sym)
	_end_auto(own)

static func line_cells(a: Vector2i, b: Vector2i) -> Array:
	var out: Array = []
	var dx := absi(b.x - a.x)
	var dy := -absi(b.y - a.y)
	var sx := 1 if a.x < b.x else -1
	var sy := 1 if a.y < b.y else -1
	var e := dx + dy
	var p := a
	while true:
		out.append(p)
		if p == b:
			break
		var e2 := 2 * e
		if e2 >= dy:
			e += dy
			p.x += sx
		if e2 <= dx:
			e += dx
			p.y += sy
	return out

func line(a: Vector2i, b: Vector2i, sym: String, size := 1) -> void:
	var own := _auto("Line")
	for p in line_cells(a, b):
		paint(p, sym, size)
	_end_auto(own)

static func rect_between(a: Vector2i, b: Vector2i) -> Rect2i:
	var tl := Vector2i(mini(a.x, b.x), mini(a.y, b.y))
	return Rect2i(tl, Vector2i(absi(b.x - a.x) + 1, absi(b.y - a.y) + 1))

func fill_rect(a: Vector2i, b: Vector2i, sym: String, outline := false) -> void:
	var own := _auto("Rectangle")
	var r := rect_between(a, b)
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if outline and x != r.position.x and y != r.position.y and x != r.end.x - 1 and y != r.end.y - 1:
				continue
			set_cell(Vector2i(x, y), sym)
	_end_auto(own)

## 4-connected bucket fill of the region of the same symbol. Returns the cells changed.
func flood_fill(p: Vector2i, sym: String) -> int:
	if not in_bounds(p):
		return 0
	var target := get_cell(p)
	if target == sym:
		return 0
	var own := _auto("Fill")
	var n := 0
	var stack: Array = [p]
	var seen := {p: true}
	while not stack.is_empty():
		var q: Vector2i = stack.pop_back()
		set_cell(q, sym)
		n += 1
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var r: Vector2i = q + o
			if in_bounds(r) and not seen.has(r) and get_cell(r) == target:
				seen[r] = true
				stack.append(r)
	_end_auto(own)
	return n

## Most common symbol (a sensible "background" for the eraser on a loaded map).
func most_common_symbol() -> String:
	var count := {}
	for row in grid:
		for ch in row:
			count[ch] = int(count.get(ch, 0)) + 1
	var best := "."
	for ch in count:
		if not count.has(best) or count[ch] > count[best]:
			best = ch
	return best

# ---- protection zone ------------------------------------------------------------------------
## PZ is a flag of the tile (tiles.json "pz"), so the PZ brush swaps a tile for its
## protection-zone twin with the same look (grass <-> garden grass, flowers <-> garden flowers,
## tree <-> garden tree). Tiles without a twin are left alone and reported.

## Twin symbol of `sym` with pz == `to_pz` and the same look, or "".
static func pz_twin(sym: String, gd: GameData, to_pz: bool) -> String:
	var t: Defs.TileDefinition = gd.tiles_by_symbol.get(sym)
	if t == null:
		return ""
	if t.pz == to_pz:
		return sym
	for o: Defs.TileDefinition in gd.tiles:
		if o.pz != to_pz or o.walkable != t.walkable:
			continue
		var pz_t: Defs.TileDefinition = o if to_pz else t
		var open_t: Defs.TileDefinition = t if to_pz else o
		if _same_look(pz_t, open_t):
			return o.symbol
	return ""

static func _same_look(pz_t: Defs.TileDefinition, open_t: Defs.TileDefinition) -> bool:
	if pz_t.art != "" and pz_t.decor.is_empty() and open_t.decor.is_empty():
		return pz_t.art == open_t.id or pz_t.art == open_t.art
	if not pz_t.decor.is_empty() and pz_t.ground != "" and pz_t.ground == open_t.ground:
		for d in pz_t.decor:
			if not open_t.decor.has(d):
				return false
		return true
	return false

## Sets PZ on/off under a brush. Returns the number of cells that have no twin.
func paint_pz(p: Vector2i, on: bool, gd: GameData, size := 1) -> int:
	var own := _auto("PZ")
	var missing := 0
	for q in brush_cells(p, size):
		var tw := pz_twin(get_cell(q), gd, on)
		if tw == "":
			missing += 1
		else:
			set_cell(q, tw)
	_end_auto(own)
	return missing

# ---- placed things (npcs, objects, portals, spawns, decor, roofs) ---------------------------

func list(kind: String) -> Array:
	var v = data.get(kind)
	return v if v is Array else []

static func entity_pos(kind: String, e: Dictionary) -> Vector2i:
	match kind:
		"spawns": return _v(e.get("center", [0, 0]))
		"decor", "roofs": return Vector2i(int(e.get("x", 0)), int(e.get("y", 0)))
	return _v(e.get("pos", [0, 0]))

static func entity_rect(kind: String, e: Dictionary) -> Rect2i:
	if kind in ["decor", "roofs"]:
		return Rect2i(int(e.get("x", 0)), int(e.get("y", 0)), maxi(1, int(e.get("w", 1))), maxi(1, int(e.get("h", 1))))
	return Rect2i(entity_pos(kind, e), Vector2i.ONE)

## [kind, index] of every placed thing covering p, top-most first.
func entities_at(p: Vector2i) -> Array:
	var out: Array = []
	for kind in KINDS:
		var l := list(kind)
		for i in range(l.size() - 1, -1, -1):
			if entity_rect(kind, l[i]).has_point(p):
				out.append([kind, i])
	return out

func add_entity(kind: String, e: Dictionary) -> int:
	var own := _auto("Add " + kind)
	_touch_meta()
	if not data.has(kind):
		_put(kind, [])
	data[kind].append(_ints(e))
	_end_auto(own)
	return data[kind].size() - 1

func get_entity(kind: String, idx: int) -> Dictionary:
	var l := list(kind)
	return l[idx] if idx >= 0 and idx < l.size() else {}

## Merges `fields` into the entity (only keys that change).
func update_entity(kind: String, idx: int, fields: Dictionary) -> void:
	var e := get_entity(kind, idx)
	if e.is_empty():
		return
	var changed := false
	for k in fields:
		if e.get(k) != _ints(fields[k]):
			changed = true
	if not changed:
		return
	var own := _auto("Edit " + kind)
	_touch_meta()
	for k in fields:
		e[k] = _ints(fields[k])
	_end_auto(own)

func remove_entity(kind: String, idx: int) -> void:
	var l := list(kind)
	if idx < 0 or idx >= l.size():
		return
	var own := _auto("Delete " + kind)
	_touch_meta()
	l.remove_at(idx)
	_end_auto(own)

func move_entity(kind: String, idx: int, p: Vector2i) -> void:
	var e := get_entity(kind, idx)
	if e.is_empty() or entity_pos(kind, e) == p:
		return
	match kind:
		"spawns": update_entity(kind, idx, {"center": [p.x, p.y]})
		"decor", "roofs": update_entity(kind, idx, {"x": p.x, "y": p.y})
		_: update_entity(kind, idx, {"pos": [p.x, p.y]})

## Removes npcs, objects, portals and spawns standing on any of `cells` (the eraser).
func erase_things(cells: Array) -> int:
	var own := _auto("Erase")
	var n := 0
	for kind in ["npcs", "objects", "teleports", "spawns"]:
		var l := list(kind)
		for i in range(l.size() - 1, -1, -1):
			if cells.has(entity_pos(kind, l[i])):
				remove_entity(kind, i)
				n += 1
	_end_auto(own)
	return n

## Spawn ids are global on the server, so new ones carry the map id: "<map>_<monster>_<n>".
func new_spawn_id(monster: String, taken: Dictionary = {}) -> String:
	var used := taken.duplicate()
	for s in list("spawns"):
		used[str(s.get("id", ""))] = true
	var n := 1
	while used.has("%s_%s_%d" % [map_id(), monster, n]):
		n += 1
	return "%s_%s_%d" % [map_id(), monster, n]

# ---- undo / redo --------------------------------------------------------------------------
## An action records changed cells (old/new) plus, when placed things or properties change,
## a copy of the metadata before and after. Strokes: begin() on press, commit() on release.

func begin(action_name: String) -> void:
	if _cur != null:
		commit()
	_cur = {"name": action_name, "cells": {}, "before": null, "after": null, "grid_before": null, "grid_after": null}

func commit() -> void:
	if _cur == null:
		return
	var a: Dictionary = _cur
	_cur = null
	for p in a.cells.keys():
		if a.cells[p][0] == a.cells[p][1]:
			a.cells.erase(p)
	if a.before != null:
		a.after = _meta_copy()
		if a.after == a.before and a.grid_before == null:
			a.before = null
	if a.grid_after != null:
		a.grid_after = grid.duplicate(true)
	if a.cells.is_empty() and a.before == null and a.grid_before == null:
		return
	_undo.append(a)
	if _undo.size() > UNDO_LIMIT:
		_undo.pop_front()
	_redo.clear()
	dirty = true

## Forgets the history (a freshly created document starts with nothing to undo).
func clear_history() -> void:
	_cur = null
	_undo.clear()
	_redo.clear()

func in_action() -> bool: return _cur != null
func can_undo() -> bool: return not _undo.is_empty()
func can_redo() -> bool: return not _redo.is_empty()
func undo_name() -> String: return _undo.back().name if can_undo() else ""
func redo_name() -> String: return _redo.back().name if can_redo() else ""
func undo_size() -> int: return _undo.size()

func undo() -> bool:
	commit()
	if _undo.is_empty():
		return false
	var a: Dictionary = _undo.pop_back()
	_apply(a, true)
	_redo.append(a)
	return true

func redo() -> bool:
	commit()
	if _redo.is_empty():
		return false
	var a: Dictionary = _redo.pop_back()
	_apply(a, false)
	_undo.append(a)
	return true

func _apply(a: Dictionary, back: bool) -> void:
	if a.grid_before != null:
		grid = (a.grid_before if back else a.grid_after).duplicate(true)
	for p in a.cells:
		grid[p.y][p.x] = a.cells[p][0 if back else 1]
	if a.before != null:
		var m: Dictionary = a.before if back else a.after
		var rebuilt := {}
		for k in m:
			rebuilt[k] = m[k].duplicate(true) if (m[k] is Array or m[k] is Dictionary) else m[k]
		data = rebuilt
	dirty = true

func _auto(action_name: String) -> bool:
	if _cur != null:
		return false
	begin(action_name)
	return true

func _end_auto(own: bool) -> void:
	if own:
		commit()

func _touch_meta() -> void:
	if _cur != null and _cur.before == null:
		_cur.before = _meta_copy()
	dirty = true

func _meta_copy() -> Dictionary:
	return data.duplicate(true)

# ---- validation ---------------------------------------------------------------------------

## Checks everything the server relies on, with messages a map author can act on.
## `gd` supplies tiles, monsters, npcs and the other maps (portal targets, spawn ids).
func validate(gd: GameData) -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	var id := map_id()
	if not valid_id(id):
		errors.append("Map id '%s' is not a valid file name (use a-z, 0-9 and _)." % id)
	if str(data.get("name", "")).strip_edges() == "":
		warnings.append("The map has no display name.")
	if not str(data.get("area_type", "")) in AREA_TYPES:
		errors.append("Area type '%s' is unknown (use %s)." % [data.get("area_type", ""), ", ".join(AREA_TYPES)])
	var w := width()
	var h := height()
	if w < MIN_SIZE or h < MIN_SIZE or w > MAX_SIZE or h > MAX_SIZE:
		errors.append("Map size %dx%d is outside %d..%d." % [w, h, MIN_SIZE, MAX_SIZE])
	if int(data.get("width", -1)) != w or int(data.get("height", -1)) != h:
		errors.append("Width/height fields do not match the tile grid.")
	# unknown tile symbols (first position of each)
	var unknown := {}
	for y in h:
		for x in w:
			var ch: String = grid[y][x]
			if not gd.tiles_by_symbol.has(ch) and not unknown.has(ch):
				unknown[ch] = Vector2i(x, y)
	for ch in unknown:
		errors.append("Unknown tile symbol '%s' at %d,%d (not in tiles.json)." % [ch, unknown[ch].x, unknown[ch].y])
	var sp := spawn_point()
	if not in_bounds(sp):
		errors.append("Spawn point %d,%d is outside the map." % [sp.x, sp.y])
	elif not _walkable(gd, sp):
		errors.append("Spawn point %d,%d is on a tile you cannot walk on (%s)." % [sp.x, sp.y, _tile_name(gd, sp)])
	for i in list("npcs").size():
		var n: Dictionary = list("npcs")[i]
		var p := entity_pos("npcs", n)
		if not gd.npcs.has(str(n.get("def", ""))):
			errors.append("NPC #%d: unknown NPC '%s' (not in npcs.json)." % [i + 1, n.get("def", "")])
		if not in_bounds(p):
			errors.append("NPC '%s' at %d,%d is outside the map." % [n.get("def", ""), p.x, p.y])
		elif not _walkable(gd, p):
			errors.append("NPC '%s' stands on a solid tile at %d,%d." % [n.get("def", ""), p.x, p.y])
	for o in list("objects"):
		var p := entity_pos("objects", o)
		if not str(o.get("type", "")) in OBJECT_TYPES:
			errors.append("Object '%s' at %d,%d: unknown type (use %s)." % [o.get("type", ""), p.x, p.y, ", ".join(OBJECT_TYPES)])
		if not in_bounds(p):
			errors.append("Object '%s' at %d,%d is outside the map." % [o.get("type", ""), p.x, p.y])
	var seen_tp := {}
	for t in list("teleports"):
		var p := entity_pos("teleports", t)
		var to_map := str(t.get("to_map", ""))
		var to_pos := _v(t.get("to_pos", [0, 0]))
		if not in_bounds(p):
			errors.append("Portal at %d,%d is outside the map." % [p.x, p.y])
		elif not _walkable(gd, p):
			warnings.append("Portal at %d,%d is on a solid tile: nobody can step on it." % [p.x, p.y])
		if seen_tp.has(p):
			errors.append("Two portals share the tile %d,%d." % [p.x, p.y])
		seen_tp[p] = true
		if to_map == id:
			if not in_bounds(to_pos):
				errors.append("Portal at %d,%d leads to %d,%d, outside this map." % [p.x, p.y, to_pos.x, to_pos.y])
			elif not _walkable(gd, to_pos):
				errors.append("Portal at %d,%d leads to a solid tile %d,%d." % [p.x, p.y, to_pos.x, to_pos.y])
		elif not gd.maps.has(to_map):
			errors.append("Portal at %d,%d leads to map '%s', which does not exist." % [p.x, p.y, to_map])
		else:
			var tm: Defs.MapDefinition = gd.maps[to_map]
			if to_pos.x < 0 or to_pos.y < 0 or to_pos.x >= tm.width or to_pos.y >= tm.height:
				errors.append("Portal at %d,%d leads to %d,%d, outside map '%s' (%dx%d)." % [p.x, p.y, to_pos.x, to_pos.y, to_map, tm.width, tm.height])
			elif not gd.tile_for_symbol(tm.char_at(to_pos)).walkable:
				errors.append("Portal at %d,%d leads to a solid tile %d,%d in '%s'." % [p.x, p.y, to_pos.x, to_pos.y, to_map])
	var other_ids := {}
	for mid in gd.maps:
		if mid != id:
			for s in gd.maps[mid].spawns:
				other_ids[s.id] = mid
	var ids := {}
	for s in list("spawns"):
		var sid := str(s.get("id", ""))
		var c := entity_pos("spawns", s)
		if sid == "":
			errors.append("A spawn at %d,%d has no id." % [c.x, c.y])
		elif ids.has(sid):
			errors.append("Spawn id '%s' is used twice." % sid)
		elif other_ids.has(sid):
			errors.append("Spawn id '%s' is already used in map '%s' (ids are global)." % [sid, other_ids[sid]])
		ids[sid] = true
		if not gd.monsters.has(str(s.get("monster", ""))):
			errors.append("Spawn '%s': unknown monster '%s'." % [sid, s.get("monster", "")])
		if not in_bounds(c):
			errors.append("Spawn '%s' centre %d,%d is outside the map." % [sid, c.x, c.y])
		elif not _walkable(gd, c):
			warnings.append("Spawn '%s' centre %d,%d is on a solid tile." % [sid, c.x, c.y])
		elif _tile(gd, c).pz:
			warnings.append("Spawn '%s' is inside a protection zone (monsters cannot stand there)." % sid)
		if int(s.get("count", 0)) < 1: errors.append("Spawn '%s': count must be at least 1." % sid)
		if int(s.get("radius", -1)) < 0: errors.append("Spawn '%s': radius cannot be negative." % sid)
		if int(s.get("respawn_seconds", 0)) < 1: errors.append("Spawn '%s': respawn must be at least 1 second." % sid)
	for d in list("decor"):
		var r := entity_rect("decor", d)
		if not Rect2i(0, 0, w, h).encloses(r):
			errors.append("Decor '%s' at %d,%d (%dx%d) sticks out of the map." % [d.get("sprite", ""), r.position.x, r.position.y, r.size.x, r.size.y])
		if not AssetRegistry.exists("objects", str(d.get("sprite", ""))):
			warnings.append("Decor sprite '%s' has no art in assets/objects." % d.get("sprite", ""))
	for rf in list("roofs"):
		var r := entity_rect("roofs", rf)
		if not Rect2i(0, 0, w, h).encloses(r):
			errors.append("Roof at %d,%d (%dx%d) sticks out of the map." % [r.position.x, r.position.y, r.size.x, r.size.y])
		if not str(rf.get("style", "red")) in ROOF_STYLES:
			warnings.append("Roof at %d,%d: unknown style '%s' (drawn red)." % [r.position.x, r.position.y, rf.get("style", "")])
	var amb = data.get("ambient")
	if amb != null and not (amb is Array and (amb.is_empty() or amb.size() >= 3)):
		errors.append("Ambient must be [r, g, b].")
	return {"errors": errors, "warnings": warnings}

func _tile(gd: GameData, p: Vector2i) -> Defs.TileDefinition:
	return gd.tile_for_symbol(get_cell(p))

func _walkable(gd: GameData, p: Vector2i) -> bool:
	return in_bounds(p) and gd.tiles_by_symbol.has(get_cell(p)) and _tile(gd, p).walkable

func _tile_name(gd: GameData, p: Vector2i) -> String:
	return _tile(gd, p).id

# ---- helpers ------------------------------------------------------------------------------

## Adds or sets a key; a new key goes to its canonical place (KEY_ORDER).
func _put(key: String, value) -> void:
	if data.has(key) or not key in KEY_ORDER:
		data[key] = value
		return
	var rank := KEY_ORDER.find(key)
	var out := {}
	var placed := false
	for k in data:
		var kr := KEY_ORDER.find(k)
		if not placed and kr > rank:
			out[key] = value
			placed = true
		out[k] = data[k]
	if not placed:
		out[key] = value
	data = out

static func _is_empty(v) -> bool:
	return v == null or ((v is Array or v is Dictionary) and v.is_empty())

## JSON numbers load as floats; whole numbers go back to ints so the file keeps "17", not "17.0".
static func _ints(v):
	if v is float and v == floorf(v) and absf(v) < 1e15:
		return int(v)
	if v is Array:
		var a: Array = []
		for e in v:
			a.append(_ints(e))
		return a
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = _ints(v[k])
		return d
	return v

static func _v(a) -> Vector2i:
	if a is Array and a.size() >= 2:
		return Vector2i(int(a[0]), int(a[1]))
	return Vector2i.ZERO
