class_name DefUtil
extends RefCounted
## Generic "JSON dictionary -> typed definition object" filler.
## Each definition class declares typed vars; unknown keys are ignored.

static func fill(obj: Object, d: Dictionary) -> void:
	for key in d:
		var k := str(key)
		if not (k in obj):
			continue
		var cur = obj.get(k)
		var v = d[key]
		match typeof(cur):
			TYPE_INT:
				obj.set(k, int(v))
			TYPE_FLOAT:
				obj.set(k, float(v))
			TYPE_STRING:
				obj.set(k, str(v))
			TYPE_BOOL:
				obj.set(k, bool(v))
			TYPE_VECTOR2I:
				obj.set(k, GridUtil.arr_to_v2i(v))
			TYPE_ARRAY:
				if v is Array:
					obj.set(k, v.duplicate(true))
			TYPE_DICTIONARY:
				if v is Dictionary:
					obj.set(k, v.duplicate(true))
			TYPE_OBJECT, TYPE_NIL:
				pass # nested definitions are built explicitly by the owner class
			_:
				obj.set(k, v)

static func load_json(path: String):
	if not FileAccess.file_exists(path):
		push_error("Game data file missing: %s" % path)
		return null
	var txt := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(txt)
	if parsed == null:
		push_error("Game data file is not valid JSON: %s" % path)
	return parsed

## Reads a {min,max} pair written as [a, b] in data.
static func range_pair(v, fallback := Vector2i.ZERO) -> Vector2i:
	return GridUtil.arr_to_v2i(v, fallback)
