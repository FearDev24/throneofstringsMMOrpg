class_name OutfitLook
extends RefCounted
## How an outfit is drawn (docs/OUTFITS.md, D-071): which sheet and the colour swap for the
## primary / secondary colours the player picked. One complete sheet per outfit (D-091).

static var _shader: Shader = null

## Colour choices of resources/data/outfits.json: [{id, name, shades [light, mid, dark]}].
static func colors() -> Array:
	return GameData.get_instance().outfits_cfg.get("colors", [])

static func outfit(id: String) -> Dictionary:
	for o in GameData.get_instance().outfits_cfg.get("outfits", []):
		if str(o.get("id", "")) == id:
			return o
	return {}

## The sheet worn: the outfit's sprite. addons is ignored (retired by D-091; old callers pass it).
static func sheet(id: String, _addons := 0) -> String:
	return str(outfit(id).get("sprite", id))

## The shader that repaints the outfit's dye colours, or null when nothing changes.
## picks = [primary, secondary] colour indexes (0 = the outfit's own colours).
static func material(id: String, picks: Array) -> ShaderMaterial:
	var o := outfit(id)
	if o.is_empty():
		return null
	var src: Array = []
	var dst: Array = []
	var parts := ["primary", "secondary"]
	for k in parts.size():
		var pick := int(picks[k]) if k < picks.size() else 0
		var from: Array = o.get("dye", {}).get(parts[k], [])
		if pick <= 0 or pick > colors().size() or from.is_empty():
			continue
		var shades: Array = colors()[pick - 1].get("shades", [])
		for i in from.size():
			src.append(Color(str(from[i])))
			dst.append(Color(str(shades[mini(i, shades.size() - 1)])))
	if src.is_empty():
		return null
	if _shader == null:
		_shader = load("res://client/shaders/outfit_dye.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _shader
	for i in 6:
		var s: Color = src[i] if i < src.size() else Color(0, 0, 0, 0)     # alpha 0 = unused slot
		var d: Color = dst[i] if i < dst.size() else Color(0, 0, 0, 0)
		m.set_shader_parameter("src%d" % i, Vector4(s.r, s.g, s.b, s.a))
		m.set_shader_parameter("dst%d" % i, Vector4(d.r, d.g, d.b, d.a))
	return m
