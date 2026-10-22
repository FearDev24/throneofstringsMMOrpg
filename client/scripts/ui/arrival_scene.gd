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
# DB32 ramps of the void (the Great Portal's colours): [even ring, odd ring]. Dim on purpose:
# the memories are read over the centre, so no ring is brighter than violet there.
const RAMP_OUT := [Color("222034"), Color("45283c")]      # db_night, db_plum
const RAMP_MID := [Color("3f3f74"), Color("306082")]      # db_indigo, db_navy
const RAMP_IN := [Color("76428a"), Color("3f3f74")]       # db_purple, db_indigo
const MOTE := Color("eec39a")                               # db_peach
const ARMS := 3
const BAND := Color("222034")                               # db_night, behind each memory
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
	# the void turning (art review 2026-10-22, item 7): rings of thread drawn in art pixels, squares
	# of `px` screen pixels on one grid (was smooth vector arcs, "another game"), in the Great
	# Portal's DB32 ramp: indigo far out, violet, then pink and cyan near the centre. No blending.
	var k := minf(size.x, size.y)
	var px := maxf(2.0, floorf(k / 180.0))
	# (A11 review) concentric rings read as a radar: three spiral arms instead, each winding in
	# toward the centre and turning; 2 art pixels thick in the inner third
	var rmax := k * 0.9
	for arm in ARMS:
		var base := TAU * arm / ARMS + _t * 0.9
		var last := Vector2(-1e9, -1e9)
		var rr := rmax
		while rr > 6.0:
			var near := 1.0 - rr / rmax
			var ang := base + log(rmax / rr) * 2.2
			var col: Color = RAMP_OUT[arm % 2] if near < 0.4 else (RAMP_MID[arm % 2] if near < 0.75 else RAMP_IN[arm % 2])
			var q := ((c + Vector2(cos(ang), sin(ang)) * rr) / px).floor() * px
			if q != last:
				var w := px * (2.0 if near > 0.66 else 1.0)
				draw_rect(Rect2(q, Vector2(w, w)), col)
				last = q
			rr -= px * 0.5 * (0.35 + rr / rmax)                    # finer steps where the arm is tight
	# faint thread rings still pass outward-in between the arms
	for i in 6:
		var rad := fposmod(rmax - _t * 40.0 - i * k * 0.15, rmax)
		if rad < k * 0.25:
			continue
		var a0 := _t * (0.6 + i * 0.05) + i
		var steps := int(rad * PI * 0.6 / px) + 1
		var prev := Vector2(-1e9, -1e9)
		for st in steps:
			var ang2 := a0 + PI * 0.6 * st / steps
			var q2 := ((c + Vector2(cos(ang2), sin(ang2)) * rad) / px).floor() * px
			if q2 != prev:
				draw_rect(Rect2(q2, Vector2(px, px)), RAMP_OUT[i % 2])
				prev = q2
	# motes drawn toward the centre, one art pixel each
	for m in _motes:
		var ang: float = m[0] + _t * 0.4 * m[2]
		var d: float = fmod(m[1] - _t * 0.08 * m[2], 1.0)
		if d < 0.0:
			d += 1.0
		if d < 0.15:
			continue
		var p := ((c + Vector2(cos(ang), sin(ang)) * d * k * 0.7) / px).floor() * px
		draw_rect(Rect2(p, Vector2(px, px)), MOTE if d > 0.5 else RAMP_MID[0])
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
		var tw0 := f.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_rect(Rect2(Vector2(c.x - tw0 / 2 - 10, y - fs - 2), Vector2(tw0 + 20, fs + 8)), Color(BAND, 0.85 * a))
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
