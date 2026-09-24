extends SceneTree
## Renders the login/character-select backdrop from the real town map (no hand-painted
## art needed): a 960x540 view of Hollowmere, saved to assets/ui/login_bg.png.
## Needs a window (not --headless), since it reads back a rendered frame:
##
##   godot --path . --script res://tools/render_backdrop.gd

const OUT := "res://assets/ui/login_bg.png"

func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(960, 540)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	root.add_child(vp)
	var st := ClientState.new()
	var w := WorldView.new()
	vp.add_child(w)
	w.setup(st)
	w.load_map("town")
	w.camera.position = Vector2(32 * 16, 22 * 16)
	w.camera.make_current()
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT)
	print("backdrop -> ", OUT, " ", img.get_size())
	quit()
