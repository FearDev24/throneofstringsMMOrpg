extends SceneTree
## Dev tool (D-092): the real client classes (EntityView + CosmeticFx) with many players wearing
## lab cosmetics, in a window, frame time measured. Lab prototypes only, nothing touches a save.
##   godot --path . -s res://tools/cosmetic_bench.gd -- --out=<file.json>

class FakeWorld extends Node2D:
	var views := {}
	var boss_marks := {}

var out := ""

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_run.call_deferred()

func _run() -> void:
	CosmeticCatalog.set_lab(true)
	var ids: Array = CosmeticCatalog.all().map(func(d): return str(d["id"]))
	var res := {"cosmetics": ids.size()}
	for n in [0, 25, 50, 100, 200]:
		var w := FakeWorld.new()
		root.add_child(w)
		var layer := Node2D.new()
		layer.y_sort_enabled = true
		w.add_child(layer)
		CosmeticFx.layer = layer
		CosmeticFx.world = w
		var cam := Camera2D.new()
		cam.zoom = Vector2(2, 2)
		cam.position = Vector2(320, 180)
		w.add_child(cam)
		cam.make_current()
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		for i in n:
			var v := EntityView.new()
			v.setup({"id": 1000 + i, "k": "p", "s": "warrior", "n": "P%d" % i, "x": rng.randi_range(1, 38), "y": rng.randi_range(1, 21),
				"cfx": ids[i % ids.size()], "bt": i % 5 == 0})
			layer.add_child(v)
			w.views[1000 + i] = v
		# 12 s first: past the 10 s interval (and the stagger), so manifestations are playing
		var warm := Time.get_ticks_msec() + 12000
		while Time.get_ticks_msec() < warm:
			await process_frame
		var t0 := Time.get_ticks_usec()
		var frames := 0
		var worst := 0
		var last := t0
		while Time.get_ticks_usec() - t0 < 3000000:
			await process_frame
			var now := Time.get_ticks_usec()
			worst = maxi(worst, now - last)
			last = now
			frames += 1
		var el := (Time.get_ticks_usec() - t0) / 1000000.0
		res[str(n)] = {"fps": snappedf(frames / el, 0.1), "frame_ms": snappedf(el * 1000.0 / frames, 0.01), "worst_ms": snappedf(worst / 1000.0, 0.01),
			"spirits_playing": CosmeticFx.playing_count(), "draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)}
		print("bench ", n, " ", res[str(n)])
		w.queue_free()
		await process_frame
		await process_frame
	res["gpu"] = RenderingServer.get_video_adapter_name()
	if out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(JSON.stringify(res, " "))
	quit()
