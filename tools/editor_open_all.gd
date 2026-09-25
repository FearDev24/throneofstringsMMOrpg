# Dev check (docs/INTEGRATION.md): opens the real map editor on every map, screenshots it,
# saves it through the editor and prints validation. Maps must stay byte-identical (git diff).
#   xvfb-run -a godot --path . --resolution 1280x760 --script res://tools/editor_open_all.gd
extends SceneTree
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var ed = load("res://editor/map_editor.tscn").instantiate()
	root.add_child(ed)
	for i in 30: await process_frame
	var out := ProjectSettings.globalize_path("res://docs/art_screens/integration/")
	for id in MapEditModel.list_maps():
		ed.open_map(id)
		for i in 5: await process_frame
		var loaded: bool = ed.model != null and ed.model.map_id() == id
		await ed._shot(out, "editor_%s.png" % id)
		var v = ed.model.validate(ed.gd)
		ed._save()
		if ed.has_method("_close_modal"): ed._close_modal()
		for i in 3: await process_frame
		print("[editor] %s loaded=%s errors=%d warnings=%d dirty=%s" % [id, loaded, v.errors.size(), v.warnings.size(), ed.model.dirty])
		for w in v.warnings: print("   warn: ", w)
	quit(0)
