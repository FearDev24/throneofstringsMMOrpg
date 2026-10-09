extends SceneTree
## Dev tool: re-saves maps through the map editor's own writer (MapEditModel), so files edited
## by scripts come out byte for byte as the editor writes them.
##   godot --headless --path . --script res://tools/resave_maps.gd -- town greenwood

func _initialize() -> void:
	var ids := OS.get_cmdline_user_args()
	for id in ids:
		var err: Array = []
		var m := MapEditModel.load_map(id, MapEditModel.MAP_DIR, err)
		if m == null:
			print("FAILED: %s %s" % [id, err])
			continue
		var why := m.save()
		print("%s: %s" % [id, "saved" if why == "" else why])
	quit()
