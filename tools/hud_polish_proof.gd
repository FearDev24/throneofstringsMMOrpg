extends SceneTree
## Render the real HUD/windows with deterministic sample state and the real town renderer.
## No live account/server access. Run without --headless; outputs only build/hud_polish/.
const Fixture = preload("res://tests/unit/test_mission_ui.gd")

class ProofClient extends Node:
	const UI_PREFS := "user://hud_polish_proof.cfg"
	var state := ClientState.new()
	var hud: GameHud
	var world = null
	var net = null
	var pc_layout := false
	var map_zoom := 1.0
	var world_view_px := Vector2i(640, 504)
	func send(_m: Dictionary) -> void: pass
	func zoom_map(_s: float) -> void: pass
	func set_hud_pref(_p: String, _never := false) -> void: pass

func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/hud_polish"))
	Lang.set_language("pt_BR")
	for pc in [true, false]:
		root.size = Vector2i(1280, 720)
		root.content_scale_size = root.size
		root.content_scale_factor = 1.0 if pc else 2.0
		UiKit.text_boost = 3 if pc else 0
		var gc := ProofClient.new()
		gc.pc_layout = pc
		gc.world_view_px = Vector2i(640, 504) if pc else Vector2i(640, 360)
		Fixture.sample_state(gc.state)
		gc.state.map_id = "town"
		root.add_child(gc)
		var hud := GameHud.new()
		hud.theme = UiKit.theme()
		hud.pc = pc
		gc.hud = hud
		root.add_child(hud)
		hud.setup(gc)
		var box := SubViewportContainer.new()
		box.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		root.add_child(box)
		root.move_child(box, 0)
		var vp := SubViewport.new()
		vp.size = gc.world_view_px
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		box.add_child(vp)
		box.position = hud.world_rect().position
		var world := WorldView.new()
		vp.add_child(world)
		world.setup(gc.state)
		world.camera.position = Vector2(32 * 16, 22 * 16)
		world.camera.make_current()
		for i in 8: await process_frame
		for id in ["analyzer", "inventory", "backpack"]:
			if hud.windows.has(id): hud.close_window(hud.windows[id])
		hud.set_mission_tracked("quest:echoes_of_corruption", true)
		hud.set_mission_tracked("hunt:wolves", true)
		for i in 8: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://build/hud_polish/%s-tracker.png" % ("pc" if pc else "mobile"))
		if not pc: hud.close_window(hud.windows["tracker"])
		hud.open_window("quests")
		hud.windows["quests"].tab = "hunt"
		hud.windows["quests"].refresh()
		for i in 8: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://build/hud_polish/%s-missions.png" % ("pc" if pc else "mobile"))
		if pc:
			hud.chat.collapse_button.pressed.emit()
			for i in 4: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://build/hud_polish/pc-compact.png")
		hud.queue_free()
		gc.queue_free()
		box.queue_free()
		for i in 3: await process_frame
	if FileAccess.file_exists(ProofClient.UI_PREFS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ProofClient.UI_PREFS))
	Lang.shutdown()
	print("HUD proof saved to build/hud_polish (PC + mobile).")
	quit()
