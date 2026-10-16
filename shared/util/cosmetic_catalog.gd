class_name CosmeticCatalog
extends RefCounted
## Cosmetic effects (docs/STRINGS_COSMETIC_SELECTION_SYSTEM.md, D-092): what can be equipped,
## shared by the server (which checks every choice) and the client (which draws them).
##
## A cosmetic is purely visual and independent of the outfit: an aura, wings or a spirit
## manifestation drawn in its own layer. Each has a unique id, a visual CATEGORY (aura, wings,
## spirit, other) and a BEHAVIOUR, kept apart on purpose:
##   continuous              always on, combat included (auras, permanent wings)
##   periodic_out_of_combat  one manifestation every 10 s, only while out of combat
##
## Production cosmetics come from resources/data/cosmetics.json, and only those marked
## "approved": true. The design prototypes (design/cosmetic_fx_v2) are NEVER production items:
## they appear only in the isolated lab mode (server --cosmetics-lab, test servers), with ids
## prefixed "lab_", and only when the design folder exists (a source checkout).

const LAB_MANIFEST := "res://design/cosmetic_fx_v2/manifest.json"
const LAB_SHEETS := "res://design/cosmetic_fx_v2/sheets/"
const ART_DIR := "res://assets/cosmetics/"
const CATEGORIES := ["aura", "wings", "spirit", "other"]
const BEHAVIOURS := ["continuous", "periodic_out_of_combat"]
## Layer classes (D-092 body-cosmetic layer review), explicit per cosmetic:
##   behind_body      wings: behind the body; only the root joints may come in front, never the head
##   above_head       halos, crowns: far half behind the head, near half only above the head line
##   around_body      body auras: near half may cross torso / legs at reduced opacity, never the head
##   manifest_behind  spirits: only behind the owner, no front layer
const LAYER_CLASSES := ["behind_body", "above_head", "around_body", "manifest_behind"]
const MAX_ID := 48

static var lab := false              # isolated test mode (server flag; the client follows the server)
static var _defs := {}               # id -> normalised definition
static var _order: Array = []
static var _built_for := ""

static func _cfg() -> Dictionary:
	return GameData.get_instance().cosmetics_cfg

## Every equippable cosmetic, in display order (approved ones, then lab prototypes in lab mode).
static func all() -> Array:
	_build()
	return _order.map(func(i): return _defs[i])

static func get_def(id: String) -> Dictionary:
	_build()
	return _defs.get(id, {})

static func exists(id: String) -> bool:
	_build()
	return _defs.has(id)

## Forget the built list (tests that change cosmetics.json in memory).
static func reset() -> void:
	_built_for = ""

static func set_lab(on: bool) -> void:
	if on and not FileAccess.file_exists(LAB_MANIFEST):
		on = false                       # an exported build has no design folder: never lab
	if on != lab:
		lab = on
		_built_for = ""

## A well-formed id: lower-case letters, digits and "_", bounded (never trusted beyond this).
static func valid_id(id) -> bool:
	if not (id is String):
		return false
	var s: String = id
	if s.length() == 0 or s.length() > MAX_ID:
		return false
	for c in s:
		if not ((c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c == "_"):
			return false
	return true

static func interval_s() -> float:
	return float(_cfg().get("behaviors", {}).get("periodic_out_of_combat", {}).get("interval_s", 10))

static func first_stagger_s() -> float:
	return float(_cfg().get("behaviors", {}).get("periodic_out_of_combat", {}).get("first_stagger_s", 3))

static func max_spirits_on_screen() -> int:
	return int(_cfg().get("limits", {}).get("max_spirits_on_screen", 3))

static func category_name(cat: String) -> String:
	for c in _cfg().get("categories", []):
		if str(c.get("id", "")) == cat:
			return str(c.get("name", cat))
	return cat

static func _build() -> void:
	var key := ("lab" if lab else "prod") + str(GameData.get_instance().get_instance_id()) + str(_cfg().get("cosmetics", []).size())
	if _built_for == key:
		return
	_built_for = key
	_defs = {}
	_order = []
	for c in _cfg().get("cosmetics", []):
		if c is Dictionary and bool(c.get("approved", false)):
			var d := _normalise(c, ART_DIR)
			if not d.is_empty():
				_add(d)
	if lab:
		var m = DefUtil.load_json(LAB_MANIFEST)
		if m is Dictionary:
			for fid in m:
				var e: Dictionary = m[fid]
				var kind := str(e.get("kind", ""))
				var periodic := kind == "manifestation" or e.has("interval_s")
				var d := _normalise({
					"id": "lab_" + str(fid), "name": str(e.get("name", fid)) + " (lab)", "sheet": str(fid),
					"category": {"aura": "aura", "wings": "wings", "manifestation": "spirit"}.get(kind, "other"),
					"behavior": "periodic_out_of_combat" if periodic else "continuous",
					"w": e.get("w", 16), "h": e.get("h", 16), "anchor": e.get("anchor", [8, 15]),
					"frames": e.get("frames", 1), "frame_ms": e.get("frame_ms", 100), "layers": e.get("layers", ["main"]),
					"facing": e.get("facing", "same"), "phases": e.get("phases", {}), "views": e.get("views", {}),
					"layer_class": e.get("layer_class", ""), "head_box": e.get("head_box", []),
					"how": "Prototype (lab only, awaiting approval)", "lab": true}, LAB_SHEETS)
				if not d.is_empty():
					_add(d)

static func _add(d: Dictionary) -> void:
	if _defs.has(d["id"]):
		return
	_defs[d["id"]] = d
	_order.append(d["id"])

static func _normalise(c: Dictionary, dir: String) -> Dictionary:
	var id := str(c.get("id", ""))
	if not valid_id(id):
		return {}
	var cat := str(c.get("category", "other"))
	var beh := str(c.get("behavior", "continuous"))
	if cat not in CATEGORIES or beh not in BEHAVIOURS:
		return {}
	var layers: Array = []
	for l in c.get("layers", ["main"]):
		if str(l) in ["main", "back", "front"]:
			layers.append(str(l))
	var an = c.get("anchor", [8, 15])
	# per-facing sheets (wings: front / back / side far + side near), each a sheet suffix
	var views := {}
	var vin = c.get("views", {})
	if vin is Dictionary:
		for f in ["s", "n", "e"]:
			var vv = vin.get(f)
			if vv is Dictionary:
				var d := {}
				for slot in ["back", "front"]:
					var key := str(vv.get(slot, ""))
					if key == "" or valid_id(key):
						d[slot] = key
				views[f] = d
	return {
		"id": id, "name": str(c.get("name", id)), "category": cat, "behavior": beh,
		"sheet": str(c.get("sheet", id)), "dir": dir,
		"w": maxi(1, int(c.get("w", 16))), "h": maxi(1, int(c.get("h", 16))),
		"anchor": [int(an[0]), int(an[1])] if an is Array and an.size() == 2 else [8, 15],
		"frames": maxi(1, int(c.get("frames", 1))), "frame_ms": maxi(30, int(c.get("frame_ms", 100))),
		"layers": layers if not layers.is_empty() else ["main"],
		"facing": str(c.get("facing", "same")), "phases": c.get("phases", {}) if c.get("phases") is Dictionary else {},
		"views": views,
		"layer_class": _layer_class(c, cat),
		"head_box": _box(c.get("head_box", []), an),
		"how": str(c.get("how", "")), "quest": str(c.get("quest", "")),
		"free": bool(c.get("free", false)), "hidden": bool(c.get("hidden", false)), "lab": bool(c.get("lab", false)),
	}

## The layer class: the one given, else inferred from the category (never left implicit).
static func _layer_class(c: Dictionary, cat: String) -> String:
	var lc := str(c.get("layer_class", ""))
	if lc in LAYER_CLASSES:
		return lc
	return {"wings": "behind_body", "spirit": "manifest_behind", "aura": "around_body"}.get(cat, "around_body")

## The owner's head inside the frame (x0, y0, x1, y1): given, else rows -1..8 of the 16 px body
## round the anchor (the chibi head, one row more for a lifted torso).
static func _box(b, an) -> Array:
	if b is Array and b.size() == 4:
		return [int(b[0]), int(b[1]), int(b[2]), int(b[3])]
	var ax := int(an[0]) if an is Array and an.size() == 2 else 8
	var ay := int(an[1]) if an is Array and an.size() == 2 else 15
	return [ax - 8, ay - 16, ax + 8, ay - 6]
