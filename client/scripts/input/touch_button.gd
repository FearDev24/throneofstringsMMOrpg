class_name TouchButton
extends Control
## Multi-touch action button (works while the joystick is held). Shows an icon or
## label, a cooldown sweep and an optional count badge.

signal pressed
signal alt_pressed           # right mouse button or a long press (hotbar: configure the slot)

var text := ""
var icon: Texture2D = null
var tint := Color(0.95, 0.72, 0.3)
var is_round := true
var cooldown_frac := 0.0      # 1 = just used, 0 = ready
var cooldown_secs := 0.0      # seconds left (shown in the middle when 1 s or more)
var pulse := false            # a slow pulsing ring (the attack button while a target is chosen)
var _pulse_t := 0.0
var badge := ""
var active := false           # highlighted state (e.g. Chase on)
var disabled := false
var _down := false
var _flash := 0.0              # bright rim: pressed, or cooldown just finished
## Touch: holding this long also sends alt_pressed (the tap itself still acts at once, so
## combat never waits). 0 = off.
var long_press := 0.0
var _held := -1.0

func _init(p_text := "", p_size := 28, p_round := true) -> void:
	text = p_text
	is_round = p_round
	custom_minimum_size = Vector2(p_size, p_size)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			alt_pressed.emit()
		accept_event()
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_down = true
			_held = 0.0
			if not disabled:
				_flash = maxf(_flash, 0.7)
				pressed.emit()
		else:
			_down = false
			_held = -1.0
		queue_redraw()
		accept_event()

func set_cooldown(frac: float, secs := -1.0) -> void:
	var s := ceilf(secs) if secs > 0.0 else 0.0
	if absf(frac - cooldown_frac) > 0.01 or s != cooldown_secs:
		var was := cooldown_frac
		cooldown_frac = clampf(frac, 0.0, 1.0)
		cooldown_secs = s
		if was > 0.02 and cooldown_frac <= 0.0:
			_flash = 1.0               # ready again
		queue_redraw()

func _process(delta: float) -> void:
	if long_press > 0.0 and _held >= 0.0:
		_held += delta
		if _held >= long_press:
			_held = -1.0
			alt_pressed.emit()
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 2.5)
		queue_redraw()
	if pulse:
		_pulse_t += delta
		queue_redraw()

var empty := false             # empty slot (spell bar): drawn faint

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var c := size * 0.5
	var rad := minf(size.x, size.y) * 0.5
	if pulse and not disabled:
		# a target is chosen: a slow red ring breathes around the button (drawn first, behind)
		var k := 0.5 + 0.5 * sin(_pulse_t * 4.0)
		if is_round:
			draw_arc(c, rad + 1.0 + k * 1.5, 0, TAU, 40, Color(1, 0.3, 0.25, 0.35 + 0.4 * k), 1.5)
		else:
			draw_rect(r.grow(1.0 + k), Color(1, 0.3, 0.25, 0.35 + 0.4 * k), false, 1.0)
	if _down and not disabled:
		# pressed: the whole button sinks a little (drawn 6% smaller, 1 px lower)
		draw_set_transform(c * 0.06 + Vector2(0, 1), 0.0, Vector2(0.94, 0.94))
	var a := 0.45 if empty else 1.0
	var bg := Color(0.07, 0.06, 0.09, 0.78 * a) if not _down else Color(0.22, 0.16, 0.1, 0.9)
	var ring := tint if (active or _down) else tint.darkened(0.35)
	if disabled:
		ring = Color(0.35, 0.35, 0.38)
	if is_round:
		var sz := int(minf(size.x, size.y))
		var accent := Color(0.35, 0.35, 0.38) if disabled else (tint.lightened(0.2) if active else tint)
		draw_texture(UiArt.button(sz, accent, _down, empty), (size - Vector2(sz, sz)) * 0.5)
	else:
		UiKit.draw_frame(self, r, bg)
	if icon:
		var isz := minf(24.0, floorf(rad * 1.25 / 8.0) * 8.0) if not empty else 12.0
		isz = maxf(isz, 12.0)
		var strip := not is_round and size.y >= size.x + 6.0     # a key strip under a square icon area
		if not is_round and not empty and size.x >= 36:
			# square PC slots: the 16 px art at a whole scale (2x), never squeezed (art review item 16)
			isz = floorf((size.x - 4.0) / 16.0) * 16.0
		var mod := Color(1, 1, 1, 0.45) if disabled else Color.WHITE
		var ic := c - Vector2(isz, isz) * 0.5 - Vector2(0, 2 if text != "" and size.y >= 30 else 0)
		if strip:
			ic = Vector2((size.x - isz) * 0.5, (size.x - isz) * 0.5)   # the icon in the top square
		draw_texture_rect(icon, Rect2(ic.round(), Vector2(isz, isz)), false, mod)
	var f := ThemeDB.fallback_font
	if text != "":
		var fs := (8 if Lang.t(text).length() <= 4 else 7) if icon == null else 6
		var ty := c.y + fs * 0.35 if icon == null else size.y - 3
		if icon == null and not is_round and size.y >= size.x + 6.0:
			ty = size.x * 0.5 + fs * 0.35                          # "+" of an empty slot: in its square
		var col := Color(1, 1, 1, 0.95 * a) if not disabled else Color(0.6, 0.6, 0.6)
		var shown := Lang.t(text)                 # drawn by hand: translated here (docs/LANGUAGES.md)
		var tw := f.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.tsz_hud(fs)).x
		# centred on the button, but a label wider than a button at the screen's edge ("REPOUSO"
		# on the phone's USE button) moves inwards instead of being cut
		var tx := (size.x - tw) * 0.5
		tx = maxf(minf(tx, get_viewport_rect().size.x - global_position.x - tw - 2.0), 2.0 - global_position.x)
		if icon != null:
			# a key under an icon sits on its own small dark plate, apart from the frame's rivets
			var plate := Rect2(Vector2(tx - 2.0, ty - UiKit.tsz_hud(fs) + 1.0), Vector2(tw + 4.0, UiKit.tsz_hud(fs) - 1.0))
			draw_rect(plate, Color(0.03, 0.02, 0.05, 0.75 * a))
		draw_string_outline(f, Vector2(tx, ty), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.tsz_hud(fs), 2, Color(0, 0, 0, 0.85 * a))
		draw_string(f, Vector2(tx, ty), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.tsz_hud(fs), col)
	if cooldown_frac > 0.0:
		# a clock sweep: the dark part shrinks clockwise from 12 o'clock, with a lit edge
		var a0 := -PI / 2 + TAU * (1.0 - cooldown_frac)
		var a1 := -PI / 2 + TAU
		var pts := PackedVector2Array([c])
		var steps := maxi(2, int(40 * cooldown_frac))
		for i in steps + 1:
			var ang := lerpf(a0, a1, float(i) / steps)
			pts.append(_edge(c, rad if is_round else -1.0, ang))
		draw_colored_polygon(pts, Color(0, 0, 0, 0.6))
		draw_line(c, _edge(c, rad if is_round else -1.0, a0), Color(1, 0.9, 0.6, 0.7), 1.0)
		if cooldown_secs >= 1.0 and size.y >= 18:
			var fs := UiKit.tsz_hud(8)
			var t := str(int(cooldown_secs))
			draw_string_outline(f, Vector2(0, c.y + fs * 0.36), t, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, 3, Color(0, 0, 0, 0.95))
			draw_string(f, Vector2(0, c.y + fs * 0.36), t, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, Color(1, 0.95, 0.8))
	if _flash > 0.0:
		var fc := Color(1, 0.95, 0.7, _flash)
		if is_round:
			draw_circle(c, rad - 2.0, Color(1, 1, 0.85, _flash * 0.18))
			draw_arc(c, rad - 1.5, 0, TAU, 32, fc, 2.0)
		else:
			draw_rect(r.grow(-2), Color(1, 1, 0.85, _flash * 0.18))
			draw_rect(r.grow(-1), fc, false, 2.0)
	if badge != "":
		draw_string_outline(f, Vector2(0, 1 + UiKit.tsz_hud(7)), badge, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 1, UiKit.tsz_hud(7), 2, Color(0, 0, 0))
		draw_string(f, Vector2(0, 1 + UiKit.tsz_hud(7)), badge, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 1, UiKit.tsz_hud(7), Color(1, 1, 0.8))
	draw_set_transform(Vector2.ZERO)

## Where a ray from the centre at `ang` leaves the button: on the circle (`rad` > 0) or on
## the square's edge.
func _edge(c: Vector2, rad: float, ang: float) -> Vector2:
	var d := Vector2(cos(ang), sin(ang))
	if rad > 0.0:
		return c + d * (rad - 1.0)
	var hw := size.x * 0.5
	var hh := size.y * 0.5
	var t := minf(hw / maxf(absf(d.x), 0.0001), hh / maxf(absf(d.y), 0.0001))
	return c + d * t
