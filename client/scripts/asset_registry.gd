class_name AssetRegistry
extends RefCounted
## Resolves textures by (category, id) with automatic fallback:
##   res://assets/<category>/<id>.png                (final art — drop-in, no code change)
##   res://assets/placeholders/<category>/<id>.png   (generated placeholder)
##   res://assets/placeholders/<generic>.png         (generic placeholder per category)
##   runtime magenta texture                          (never crashes on missing art)
## See docs/ASSET_GUIDE.md.

const GENERIC := {
	"characters": "character", "monsters": "monster", "npcs": "npc", "tiles": "tile",
	"items": "item", "equipment": "item", "skills": "skill", "objects": "object",
	"effects": "object", "ui": "item",
}

static var _cache := {}
static var _missing: Texture2D = null

static func texture(category: String, id: String) -> Texture2D:
	var key := category + "/" + id
	if _cache.has(key):
		return _cache[key]
	var tex: Texture2D = null
	for path in candidate_paths(category, id):
		if ResourceLoader.exists(path):
			tex = load(path) as Texture2D
			if tex:
				break
	if tex == null:
		tex = _missing_texture()
	_cache[key] = tex
	return tex

static func candidate_paths(category: String, id: String) -> Array[String]:
	return [
		"res://assets/%s/%s.png" % [category, id],
		"res://assets/placeholders/%s/%s.png" % [category, id],
		"res://assets/placeholders/%s.png" % GENERIC.get(category, "item"),
	]

## True when a specific (final or placeholder) asset exists — no generic fallback.
static func exists(category: String, id: String) -> bool:
	return ResourceLoader.exists("res://assets/%s/%s.png" % [category, id]) or ResourceLoader.exists("res://assets/placeholders/%s/%s.png" % [category, id])

## True when the final (non-placeholder) asset exists.
static func has_final(category: String, id: String) -> bool:
	return ResourceLoader.exists("res://assets/%s/%s.png" % [category, id])

static func _missing_texture() -> Texture2D:
	if _missing == null:
		var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
		img.fill(Color(1, 0, 1))
		_missing = ImageTexture.create_from_image(img)
	return _missing

static func clear_cache() -> void:
	_cache.clear()
