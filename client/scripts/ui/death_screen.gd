class_name DeathScreen
extends Control
## "You are dead": the screen darkens to a deep red, the gold threads across it tremble and
## snap one by one (each half falls and dangles from its side, a few sparks fly from the cut),
## then the title, who killed you, the experience lost and a "Back to the temple" button.
## The server has already woken the character in the temple; the button only closes this.

const THREADS := 7
var _t := 0.0
var _threads: Array = []        # {y, cut (0..1), at (s), sparks: [[pos, vel]]}
var _box: VBoxContainer

func _init(killer: String, xp_lost: int) -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	for i in THREADS:
		_threads.append({"y": (i + 1.0) / (THREADS + 1.0), "cut": randf_range(0.3, 0.7),
			"at": 0.35 + i * 0.07 + randf_range(0.0, 0.05), "sparks": []})
	_box = VBoxContainer.new()
	_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_box.add_theme_constant_override("separation", 4)
	_box.modulate.a = 0.0
	add_child(_box)
	var title := UiKit.label("You are dead", 18, Color(1.0, 0.42, 0.36))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	title.add_theme_constant_override("outline_size", 6)
	_box.add_child(title)
	for line in [Lang.t("Killed by %s." % killer), Lang.t("Experience lost: %d" % xp_lost), Lang.t("You wake up in the temple.")]:
		var l := UiKit.label(line, 9, Color(0.9, 0.86, 0.84))
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		l.add_theme_constant_override("outline_size", 4)
		_box.add_child(l)
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	_box.add_child(gap)
	var back := UiKit.button("Back to the temple", close, 150, 24)
	back.add_theme_font_size_override("font_size", UiKit.tsz(10))
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	TicketWindow.highlight(back)
	_box.add_child(back)

func close() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.35)
	tw.tween_callback(queue_free)

func _thread_y(th: Dictionary) -> float:
	return float(th["y"]) * size.y * 0.8 + size.y * 0.1

func _process(delta: float) -> void:
	_t += delta
	_box.size = Vector2(minf(size.x - 16, 320), 0)
	_box.reset_size()
	_box.position = ((size - _box.size) / 2).round()
	_box.modulate.a = clampf((_t - 0.9) / 0.5, 0.0, 1.0)
	for th in _threads:
		var dt := _t - float(th["at"])
		if dt >= 0.0 and dt < 0.1 and (th["sparks"] as Array).is_empty():
			for k in 6:
				th["sparks"].append([Vector2(float(th["cut"]) * size.x, _thread_y(th)),
					Vector2(randf_range(-60, 60), randf_range(-70, -10))])
		for sp in th["sparks"]:
			sp[1].y += 160.0 * delta
			sp[0] += sp[1] * delta
	queue_redraw()

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var a := clampf(_t / 0.6, 0.0, 1.0)
	draw_rect(r, Color(0.05, 0.0, 0.01, 0.78 * a))
	# a red vignette, heavier at the edges
	var edge := minf(size.x, size.y) * 0.025
	for i in 10:
		draw_rect(r.grow(-edge * i), Color(0.35, 0.02, 0.03, 0.035 * a), false, edge)
	# the threads
	for th in _threads:
		var y := _thread_y(th)
		var cut := float(th["cut"]) * size.x
		var dt := _t - float(th["at"])
		var col := Color(0.98, 0.82, 0.38, 0.85 * a)
		if dt < 0.0:
			# taut, trembling more as the moment comes
			var amp := 0.6 + 1.6 * clampf(_t / float(th["at"]), 0.0, 1.0)
			var pts := PackedVector2Array()
			for k in 25:
				pts.append(Vector2(size.x * k / 24.0, y + sin(_t * 40.0 + k * 1.3) * amp * sin(PI * k / 24.0)))
			draw_polyline(pts, col, 1.0)
			continue
		var fall := clampf(dt * 1.6, 0.0, 1.0)
		col.a *= clampf(1.0 - (dt - 1.4) / 0.8, 0.0, 1.0)
		# each half hangs from its own side and droops toward the cut
		for side in [0, 1]:
			var x0: float = 0.0 if side == 0 else size.x
			var dir: float = 1.0 if side == 0 else -1.0
			var pts := PackedVector2Array()
			for k in 17:
				var u := k / 16.0
				var drop := pow(u, 2.0) * fall * (size.y * 0.45) * (0.6 + 0.4 * u)
				var curl := sin(u * PI) * fall * 6.0 * dir
				pts.append(Vector2(lerpf(x0, cut, u) + curl * u, y + drop))
			draw_polyline(pts, col, 1.0)
		var sa := clampf(1.0 - dt / 0.7, 0.0, 1.0)
		if sa > 0.0:
			for sp in th["sparks"]:
				draw_rect(Rect2((sp[0] as Vector2).round(), Vector2(1, 1)), Color(1, 0.9, 0.5, sa))
	# a dark band behind the text
	if _box.modulate.a > 0.0:
		draw_rect(Rect2(0, _box.position.y - 10, size.x, _box.size.y + 20), Color(0, 0, 0, 0.45 * _box.modulate.a))
