class_name ArrivalScene
extends Control
## Chapter I (docs/CHAPTER_1.md): the crossing through the Great Portal, shown once, the first
## time a new character enters the world. A white flash, the void turning, fragments of the
## memories the crossing tore away, then "You wake beside the Great Portal." and the world
## fades in. A tap hurries it along; Skip ends it. Nothing here is decided by the client: the
## server only says this is the character's first entry.

const FRAGMENTS := [
	"...a voice, calling a name that might be yours...",
	"...rain on a roof, under another sky...",
	"...a road you walked a thousand times. Where did it lead?",
	"...a door of light. Falling.",
]
const LINE_TIME := 1.6
var _t := 0.0
var _speed := 1.0
var _done := false
var _end := 0.0
var _motes: Array = []

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_end = 1.2 + FRAGMENTS.size() * LINE_TIME + 2.4
	for i in 60:
		_motes.append([randf() * TAU, randf_range(0.1, 1.0), randf_range(0.4, 1.4)])
	var skip := UiKit.button("Skip", finish, 50, 16)
	add_child(skip)
	skip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 8)

func _gui_input(event: InputEvent) -> void:
	if (event is InputEventScreenTouch or event is InputEventMouseButton) and event.pressed:
		_speed = 3.0                       # a tap hurries the memories along
		accept_event()

func finish() -> void:
	if _done:
		return
	_done = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.8)
	tw.tween_callback(queue_free)

func _process(delta: float) -> void:
	_t += delta * _speed
	if _t >= _end:
		finish()
	queue_redraw()

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var c := size / 2
	draw_rect(r, Color(0.03, 0.02, 0.06))
	# the void turning: rings of thread, purple and cyan, slowly spiralling inward
	var k := minf(size.x, size.y)
	for i in 14:
		var rad := fposmod(k * 0.9 - _t * 40.0 - i * k * 0.065, k * 0.9)
		if rad < 4.0:
			continue
		var a0 := _t * (0.6 + i * 0.05) + i
		var fade := clampf(rad / (k * 0.25), 0.0, 1.0)          # rings fade as they reach the centre
		var col := Color(0.55, 0.3, 0.9, 0.42 * fade) if i % 2 == 0 else Color(0.35, 0.8, 0.95, 0.32 * fade)
		draw_arc(c, rad, a0, a0 + PI * 1.3, 64, col, 3.0)
	# motes drawn toward the centre
	for m in _motes:
		var ang: float = m[0] + _t * 0.4 * m[2]
		var d: float = fmod(m[1] - _t * 0.08 * m[2], 1.0)
		if d < 0.0:
			d += 1.0
		var p := c + Vector2(cos(ang), sin(ang)) * d * k * 0.7
		draw_rect(Rect2(p.round(), Vector2(1, 1)), Color(1, 0.92, 0.7, 0.7 * d))
	# the white flash of the crossing
	var flash := clampf(1.0 - _t / 1.2, 0.0, 1.0)
	if flash > 0.0:
		draw_rect(r, Color(1, 0.97, 0.9, flash))
	var f := ThemeDB.fallback_font
	var fs := UiKit.tsz(11)                # the opening lines: large enough for a full black screen (UI audit 2026-10-22)
	# the fragments: each fades in, holds, and dims as the next arrives
	for i in FRAGMENTS.size():
		var t0 := 1.2 + i * LINE_TIME
		var a := clampf((_t - t0) / 0.6, 0.0, 1.0) * clampf(1.0 - (_t - t0 - LINE_TIME * 1.6) / 0.8, 0.25, 1.0)
		if _t < t0:
			continue
		var y := c.y - 48 + i * (fs + 10)
		var line := Lang.t(FRAGMENTS[i])
		draw_string_outline(f, Vector2(16, y), line, HORIZONTAL_ALIGNMENT_CENTER, size.x - 32, fs, 3, Color(0, 0, 0, 0.8 * a))
		draw_string(f, Vector2(16, y), line, HORIZONTAL_ALIGNMENT_CENTER, size.x - 32, fs, Color(0.85, 0.82, 0.95, 0.9 * a))
	# waking
	var tw := 1.2 + FRAGMENTS.size() * LINE_TIME
	if _t >= tw:
		var a2 := clampf((_t - tw) / 0.6, 0.0, 1.0)
		var big := UiKit.tsz(15)
		var wake := Lang.t("You wake beside the Great Portal.")
		var y2 := c.y + 40 + FRAGMENTS.size() * 4
		draw_string_outline(f, Vector2(16, y2), wake, HORIZONTAL_ALIGNMENT_CENTER, size.x - 32, big, 5, Color(0, 0, 0, 0.9 * a2))
		draw_string(f, Vector2(16, y2), wake, HORIZONTAL_ALIGNMENT_CENTER, size.x - 32, big, Color(0.98, 0.84, 0.42, a2))
