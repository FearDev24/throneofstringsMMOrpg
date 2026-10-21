class_name PetCatalog
extends RefCounted
## Pets (D-094), shared by the server (which checks every choice) and the client (which draws
## them). A pet follows its owner in a slot of its own, beside the cosmetic effect; purely
## visual, never in combat, never blocking a tile.
##
## Two sources:
##   pass        resources/data/pets.json "pets": battle-pass pets with their own art
##               (assets/pets/<id>.png). They come only from their token item
##               (pet_token_<id>), which is tradeable until used.
##   miniature   "mini_<monster id>": unlocked by completing that creature's bestiary; drawn
##               with the creature's own sheet, smaller. Always bound to the character.

const MINI := "mini_"
const MAX_ID := 48

static var _defs := {}
static var _order: Array = []
static var _built := false

static func _cfg() -> Dictionary:
	return GameData.get_instance().pets_cfg

static func _build() -> void:
	if _built:
		return
	_built = true
	_defs.clear()
	_order.clear()
	var cfg := _cfg()
	var ps := float(cfg.get("pet_scale", 0.75))
	for d in cfg.get("pets", []):
		if not (d is Dictionary) or str(d.get("id", "")) == "":
			continue
		var id := str(d["id"])
		_defs[id] = {"id": id, "name": str(d.get("name", id)), "source": "pass", "cat": "pets", "sprite": id,
			"scale": ps, "glow": str(d.get("glow", "")), "token": "pet_token_" + id}
		_order.append(id)
	var ms := float(cfg.get("miniature_scale", 0.6))
	var skip: Array = cfg.get("excluded_miniatures", [])
	var mons: Array = GameData.get_instance().monsters.values()
	mons.sort_custom(func(a, b): return a.name < b.name)
	for m in mons:
		if skip.has(m.id):
			continue
		var id: String = MINI + str(m.id)
		_defs[id] = {"id": id, "name": "Miniature " + m.name, "source": "miniature", "cat": "monsters",
			"sprite": m.sprite if m.sprite != "" else m.id, "scale": ms * (0.5 if m.size >= 32 else 1.0), "monster": m.id}
		_order.append(id)

static func all() -> Array:
	_build()
	return _order.map(func(i): return _defs[i])

static func get_def(id: String) -> Dictionary:
	_build()
	return _defs.get(id, {})

static func exists(id: String) -> bool:
	_build()
	return _defs.has(id)

static func reset() -> void:
	_built = false

## Safe as an id (the server checks this before looking anything up).
static func valid_id(id) -> bool:
	if not (id is String) or id == "" or id.length() > MAX_ID:
		return false
	for ch in id:
		if not (ch == "_" or (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9")):
			return false
	return true

static func miniature_of(monster_id: String) -> String:
	return MINI + monster_id
