extends SceneTree
## Renders a view of a real map for the website background (docs/WEBSITE.md), like
## tools/render_backdrop.gd does for the login screen. Needs a window (not --headless);
## on a Linux box without a screen use xvfb-run:
##
##   godot --path . --script res://tools/render_site_backdrop.gd -- \
##       --map=greenwood --size=1536x864 --center=48,32 --out=res://site/img/bg_greenwood.png

func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	var o := {"map": "greenwood", "size": "1536x864", "center": "", "out": "res://site/img/backdrop.png"}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			o[a.substr(2).get_slice("=", 0)] = a.get_slice("=", 1)
	var size := Vector2i(int(o.size.get_slice("x", 0)), int(o.size.get_slice("x", 1)))
	var vp := SubViewport.new()
	vp.size = size
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	root.add_child(vp)
	var st := ClientState.new()
	var w := WorldView.new()
	vp.add_child(w)
	w.setup(st)
	w.load_map(o.map)
	var def: Defs.MapDefinition = GameData.get_instance().maps[o.map]
	var c := Vector2(def.width / 2.0, def.height / 2.0)
	if o.center != "":
		c = Vector2(float(o.center.get_slice(",", 0)), float(o.center.get_slice(",", 1)))
	w.camera.position = c * 16.0
	w.camera.make_current()
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(o.out)
	print("site backdrop -> ", o.out, " ", img.get_size())
	quit()
