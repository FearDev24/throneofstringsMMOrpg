extends SceneTree
## Dev tool: compiles every .gd file in the project and reports failures.
##   godot --headless --path . --script res://tools/check_scripts.gd

func _initialize() -> void:
	var bad := 0
	var n := 0
	for path in _walk("res://"):
		n += 1
		var s = load(path)
		if s == null or not (s is GDScript) or not s.can_instantiate() and not path.contains("tools/"):
			if s == null or not s.can_instantiate():
				print("FAILED: ", path)
				bad += 1
	print("%d scripts checked, %d failed" % [n, bad])
	quit(1 if bad > 0 else 0)

func _walk(dir: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		if d.begins_with("."):
			continue
		out.append_array(_walk(dir.path_join(d)))
	return out
