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

func set_cooldown(frac: float) -> void:
	if absf(frac - cooldown_frac) > 0.01:
		var was := cooldown_frac
		cooldown_frac = clampf(frac, 0.0, 1.0)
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

var empty := false             # empty slot (spell bar): drawn faint

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var c := size * 0.5
	var rad := minf(size.x, size.y) * 0.5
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
		var mod := Color(1, 1, 1, 0.45) if disabled else Color.WHITE
		var ic := c - Vector2(isz, isz) * 0.5 - Vector2(0, 2 if text != "" and size.y >= 30 else 0)
		draw_texture_rect(icon, Rect2(ic.round(), Vector2(isz, isz)), false, mod)
	var f := ThemeDB.fallback_font
	if text != "":
		var fs := (8 if Lang.t(text).length() <= 4 else 7) if icon == null else 6
		var ty := c.y + fs * 0.35 if icon == null else size.y - 3
		var col := Color(1, 1, 1, 0.95 * a) if not disabled else Color(0.6, 0.6, 0.6)
		var shown := Lang.t(text)                 # drawn by hand: translated here (docs/LANGUAGES.md)
		draw_string_outline(f, Vector2(0, ty), shown, HORIZONTAL_ALIGNMENT_CENTER, size.x, UiKit.tsz(fs), 2, Color(0, 0, 0, 0.85 * a))
		draw_string(f, Vector2(0, ty), shown, HORIZONTAL_ALIGNMENT_CENTER, size.x, UiKit.tsz(fs), col)
	if cooldown_frac > 0.0:
		if is_round:
			draw_arc(c, rad * 0.5, -PI / 2, -PI / 2 + TAU * cooldown_frac, 24, Color(0, 0, 0, 0.6), rad)
		else:
			draw_rect(Rect2(0, size.y * (1.0 - cooldown_frac), size.x, size.y * cooldown_frac), Color(0, 0, 0, 0.6))
	if _flash > 0.0:
		var fc := Color(1, 0.95, 0.7, _flash)
		if is_round:
			draw_arc(c, rad - 1.5, 0, TAU, 32, fc, 2.0)
		else:
			draw_rect(r.grow(-1), fc, false, 2.0)
	if badge != "":
		draw_string_outline(f, Vector2(0, 1 + UiKit.tsz(7)), badge, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 1, UiKit.tsz(7), 2, Color(0, 0, 0))
		draw_string(f, Vector2(0, 1 + UiKit.tsz(7)), badge, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 1, UiKit.tsz(7), Color(1, 1, 0.8))
