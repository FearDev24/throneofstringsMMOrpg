extends SceneTree
## Renders every map's terrain borders twice, the old way (one draw_texture per piece)
## and batched (BorderBatch: one atlas, culled blocks), and checks the two images are
## pixel-identical (D-043). Needs a display:
##   xvfb-run godot --path . --script res://tools/check_border_batch.gd

class PerPiece extends Node2D:
	var draws: Array = []
	func _draw() -> void:
		for d in draws:
			draw_texture(d[0], d[1])

func _initialize() -> void:
	run()

func render(node: Node2D, size: Vector2i) -> Image:
	var vp := SubViewport.new()
	vp.size = size
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	vp.add_child(node)
	root.add_child(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	return img

func run() -> void:
	var state := ClientState.new()
	var wv := WorldView.new()
	root.add_child(wv)
	wv.setup(state)
	var failed := 0
	var ids: Array = GameData.get_instance().maps.keys()
	ids.sort()
	for mid in ids:
		wv.load_map(mid)
		var draws: Array = wv.border_layer.draws
		var md: Defs.MapDefinition = GameData.get_instance().maps[mid]
		var size := Vector2i(md.width * 16, md.height * 16)
		var a := PerPiece.new()
		a.draws = draws
		var b := BorderBatch.new()
		b.set_draws(draws)
		var ia: Image = await render(a, size)
		var ib: Image = await render(b, size)
		var same := ia.get_data() == ib.get_data()
		if not draws.is_empty() and ia.get_used_rect().size == Vector2i.ZERO:
			same = false            # nothing was drawn: the check proves nothing
			print("  (%s rendered empty)" % mid)
		var blocks := b.get_child_count()
		print("%-20s %5d pieces  %2d blocks  atlas %-12s drawn %-12s %s" % [mid, draws.size(), blocks,
			str(b.atlas.get_size()) if b.atlas else "-", str(ia.get_used_rect().size), "identical" if same else "DIFFERENT"])
		if not same:
			failed += 1
	print("%d maps, %d different" % [ids.size(), failed])
	quit(1 if failed > 0 else 0)
