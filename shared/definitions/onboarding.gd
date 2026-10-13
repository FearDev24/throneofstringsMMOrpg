class_name Onboarding
extends RefCounted
## First-10-minutes data (resources/data/onboarding.json): tutorial steps, first-time tips,
## vocation cards and codex texts. Shared by the server (step order, practice yard) and the
## client (hint texts and anchors). Kept out of GameData so other branches can grow GameData
## without touching this file.

const PATH := "res://resources/data/onboarding.json"
const DONE := "done"

static var _data: Dictionary = {}

static func data() -> Dictionary:
	if _data.is_empty():
		var d = DefUtil.load_json(PATH)
		_data = d if d is Dictionary else {"steps": [], "tips": {}}
	return _data

static func steps() -> Array:
	return data().get("steps", [])

static func step_ids() -> Array:
	return steps().map(func(s): return str(s.get("id", "")))

static func step(id: String) -> Dictionary:
	for s in steps():
		if str(s.get("id", "")) == id:
			return s
	return {}

## Position of a step in the tutorial (0-based); `count` for "done" or unknown ids.
static func index_of(id: String) -> int:
	var i := step_ids().find(id)
	return i if i >= 0 else steps().size()

static func tip_ids() -> Array:
	return data().get("tips", {}).keys()

static func tip(id: String) -> Dictionary:
	return data().get("tips", {}).get(id, {})

static func vocation_card(voc_id: String) -> Dictionary:
	return data().get("vocation_cards", {}).get(voc_id, {})

static func codex() -> Dictionary:
	return data().get("codex", {})

static func text(entry: Dictionary, pc: bool) -> String:
	return str(entry.get("pc" if pc else "mobile", entry.get("text", "")))

static func anchors(entry: Dictionary, pc: bool) -> Array:
	return entry.get("anchors_pc" if pc else "anchors_mobile", [])

static func yard_tile() -> Vector2i:
	var y: Dictionary = data().get("yard", {})
	return Vector2i(int(y.get("x", 0)), int(y.get("y", 0)))

## The map spot a step leads to ({map, x, y}; {} = none): "yard" or its own {map, x, y} (D-083).
static func goal(entry: Dictionary) -> Dictionary:
	var g = entry.get("goal", null)
	if str(g) == "yard":
		return data().get("yard", {})
	return g if g is Dictionary else {}
