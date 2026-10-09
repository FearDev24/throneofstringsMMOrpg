class_name UiKit
extends RefCounted
## Shared look & small UI builders (all UI is built in code for easy iteration).

const C_BG := Color(0.07, 0.06, 0.09, 0.92)
const C_BG_LIGHT := Color(0.14, 0.12, 0.17, 0.95)
const C_BORDER := Color(0.55, 0.42, 0.28)
const C_TEXT := Color(0.93, 0.9, 0.84)
const C_MUTED := Color(0.76, 0.73, 0.67)
const C_ACCENT := Color(0.95, 0.72, 0.3)
const C_HP := Color(0.85, 0.18, 0.18)
const C_MP := Color(0.22, 0.42, 0.95)
const C_XP := Color(0.95, 0.8, 0.25)
const C_ST := Color(0.35, 0.8, 0.35)
const C_GOOD := Color(0.4, 0.9, 0.45)
const C_BAD := Color(1.0, 0.4, 0.35)
const C_SLOT := Color(0.1, 0.09, 0.12)
const C_SLOT_DARK := Color(0.03, 0.02, 0.04)
const C_SLOT_LIGHT := Color(0.3, 0.26, 0.24)
const C_FRAME_OUT := Color(0.02, 0.015, 0.03, 0.95)
const C_FRAME_GOLD := Color(0.66, 0.5, 0.27)
const C_FRAME_GOLD_DK := Color(0.3, 0.21, 0.12)
const C_PANEL := Color(0.06, 0.05, 0.08, 0.8)

## Standard HUD frame: dark fill, black outline, gold bevel (lit top-left, dark bottom-right).
static func draw_frame(ci: CanvasItem, r: Rect2, fill := C_PANEL) -> void:
	r = r.abs()
	ci.draw_rect(r, fill)
	# subtle top sheen on the fill
	ci.draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(r.size.x - 4, minf(6.0, r.size.y * 0.25))), Color(1, 1, 1, 0.035))
	ci.draw_rect(r, C_FRAME_OUT, false, 1.0)
	# 2-px bronze bevel: lit top/left, shaded bottom/right
	var i := r.grow(-1.0)
	var lit := Color("d9a066")
	var mid := Color("8a6f30")
	var dk := Color("524b24")
	ci.draw_rect(Rect2(i.position, Vector2(i.size.x, 1)), lit)
	ci.draw_rect(Rect2(i.position, Vector2(1, i.size.y)), lit)
	ci.draw_rect(Rect2(i.position + Vector2(1, 1), Vector2(i.size.x - 2, 1)), mid)
	ci.draw_rect(Rect2(i.position + Vector2(1, 1), Vector2(1, i.size.y - 2)), mid)
	ci.draw_rect(Rect2(Vector2(i.position.x, i.end.y - 1), Vector2(i.size.x, 1)), dk)
	ci.draw_rect(Rect2(Vector2(i.end.x - 1, i.position.y), Vector2(1, i.size.y)), dk)
	ci.draw_rect(r.grow(-3.0), Color(0, 0, 0, 0.55), false, 1.0)
	# corner rivets
	if r.size.x >= 24 and r.size.y >= 16:
		for q in [r.position + Vector2(3, 3), Vector2(r.end.x - 5, r.position.y + 3),
				Vector2(r.position.x + 3, r.end.y - 5), r.end - Vector2(5, 5)]:
			ci.draw_rect(Rect2(q, Vector2(2, 2)), Color("fbf236"))
			ci.draw_rect(Rect2(q + Vector2(1, 1), Vector2(1, 1)), dk)

## Resource bar: recessed track, fill with a highlight line on top and shade at the
## bottom, optional centered outlined text.
## `trail` > frac draws the part just lost in a pale tone (it shrinks as the caller animates it).
## Premium Time's gold star (docs/STORE.md) before a name centred in a `width` box at `at`.
static func draw_premium_star(ci: CanvasItem, font: Font, at: Vector2, text: String, width: float, fs: int) -> void:
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var r := maxf(2.0, fs * 0.42)
	var c := Vector2(at.x + (width - tw) / 2.0 - r - 2.0, at.y - fs * 0.38)
	var pts := PackedVector2Array()
	for i in 10:
		var rr := r if i % 2 == 0 else r * 0.45
		var ang := -PI / 2 + i * PI / 5
		pts.append(c + Vector2(cos(ang), sin(ang)) * rr)
	var outline := pts.duplicate()
	outline.append(pts[0])
	ci.draw_colored_polygon(pts, Color(1.0, 0.82, 0.25))
	ci.draw_polyline(outline, Color(0, 0, 0, 0.85), 1.0)

static func draw_bar(ci: CanvasItem, r: Rect2, frac: float, col: Color, text := "", fs := 7, trail := -1.0) -> void:
	ci.draw_rect(r, Color(0.02, 0.02, 0.03, 0.9))
	var w := floorf((r.size.x - 2) * clampf(frac, 0.0, 1.0))
	if trail > frac:
		var tw := floorf((r.size.x - 2) * clampf(trail, 0.0, 1.0))
		if tw > w:
			ci.draw_rect(Rect2(r.position + Vector2(1 + w, 1), Vector2(tw - w, r.size.y - 2)), Color(col.lightened(0.6), 0.85))
	if w > 0:
		var f := Rect2(r.position + Vector2(1, 1), Vector2(w, r.size.y - 2))
		ci.draw_rect(f, col)
		ci.draw_rect(Rect2(f.position, Vector2(w, 1)), col.lightened(0.35))
		if f.size.y > 3:
			ci.draw_rect(Rect2(f.position + Vector2(0, f.size.y - 1), Vector2(w, 1)), col.darkened(0.35))
	ci.draw_rect(r, Color(0, 0, 0, 0.9), false, 1.0)
	if text != "":
		var font := ThemeDB.fallback_font
		var y := r.position.y + r.size.y * 0.5 + fs * 0.36
		ci.draw_string_outline(font, Vector2(r.position.x, y), Lang.t(text), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, tsz(fs), 3, Color(0, 0, 0, 0.9))
		ci.draw_string(font, Vector2(r.position.x, y), Lang.t(text), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, tsz(fs), Color(1, 1, 1))

## Frame 0 of a creature sheet (16 px frames; bosses 32 px).
static func first_frame(tex: Texture2D) -> Rect2:
	var h := float(tex.get_height())
	var n := EntityView.frame_count(tex)       # 48x16 = 3 frames, 112x16 (monsters) = 7, 128x16 (with poses) = 8
	return Rect2(0, 0, tex.get_width() / n, h)
const FONT_SIZE := 9
const FONT_SMALL := 8

static var _theme: Theme = null

static func box(bg: Color, border := C_BORDER, bw := 1, radius := 2, pad := 3) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad
	s.content_margin_bottom = pad
	return s

## PC layout: the interface runs at 1x on a 1080p screen, so every text size gets a boost
## (and a floor) to stay readable. 0 on mobile, where the whole screen is scaled up.
static var text_boost := 0
static var _theme_boost := -1

## Font size to use for a design size `n` (all UI text goes through this).
static func tsz(n: int) -> int:
	return n if text_boost == 0 else maxi(10, n + text_boost)

static func theme() -> Theme:
	if _theme and _theme_boost == text_boost:
		return _theme
	_theme_boost = text_boost
	var t := Theme.new()
	t.default_font_size = tsz(FONT_SIZE)
	var panel := BronzeStyleBox.new()
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	t.set_stylebox("normal", "Button", BronzeStyleBox.new(Color(0.16, 0.13, 0.17), 3, true))
	t.set_stylebox("hover", "Button", BronzeStyleBox.new(Color(0.22, 0.18, 0.2), 3, true, Color("fbf236")))
	t.set_stylebox("pressed", "Button", BronzeStyleBox.new(Color(0.3, 0.2, 0.12), 3, true, Color("fbf236")))
	t.set_stylebox("disabled", "Button", BronzeStyleBox.new(Color(0.08, 0.07, 0.09), 3, true, Color("524b24")))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", C_TEXT)
	t.set_color("font_disabled_color", "Button", C_MUTED.darkened(0.3))
	t.set_color("font_color", "Label", C_TEXT)
	t.set_stylebox("normal", "LineEdit", BronzeStyleBox.new(Color(0.03, 0.02, 0.05, 0.75), 3, true, Color("8a6f30")))
	t.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, 0.6), C_ACCENT, 1, 2, 3))
	t.set_color("font_color", "LineEdit", C_TEXT)
	t.set_stylebox("panel", "ItemList", box(Color(0, 0, 0, 0.35)))
	t.set_constant("separation", "VBoxContainer", 2)
	t.set_constant("separation", "HBoxContainer", 3)
	t.set_stylebox("background", "ProgressBar", box(Color(0, 0, 0, 0.6), Color(0, 0, 0, 0.8), 1, 1, 0))
	t.set_stylebox("fill", "ProgressBar", box(C_ACCENT, C_ACCENT, 0, 1, 0))
	t.set_font_size("font_size", "ProgressBar", tsz(FONT_SMALL))
	t.set_stylebox("panel", "TabContainer", box(C_BG))
	t.set_stylebox("tab_selected", "TabContainer", box(C_BG_LIGHT, C_ACCENT, 1, 2, 2))
	t.set_stylebox("tab_unselected", "TabContainer", box(C_BG, C_BORDER.darkened(0.3), 1, 2, 2))
	t.set_stylebox("tab_hovered", "TabContainer", box(C_BG_LIGHT, C_BORDER, 1, 2, 2))
	t.set_color("font_selected_color", "TabContainer", C_ACCENT)
	t.set_color("font_unselected_color", "TabContainer", C_MUTED)
	t.set_stylebox("panel", "PopupMenu", box(C_BG))
	t.set_stylebox("panel", "TooltipPanel", box(C_BG))
	_theme = t
	return t

static func label(text: String, size := FONT_SIZE, color := C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", tsz(size))
	l.add_theme_color_override("font_color", color)
	return l

static func button(text: String, cb: Callable, min_w := 0, min_h := 16) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func(): AudioService.ui("ui_click"))
	b.pressed.connect(cb)
	return b

static func hbox(children: Array = []) -> HBoxContainer:
	var h := HBoxContainer.new()
	for c in children:
		h.add_child(c)
	return h

static func vbox(children: Array = []) -> VBoxContainer:
	var v := VBoxContainer.new()
	for c in children:
		v.add_child(c)
	return v

static func bar(color: Color, w := 60, h := 5) -> ProgressBar:
	var p := ProgressBar.new()
	p.custom_minimum_size = Vector2(w, h)
	p.show_percentage = false
	p.add_theme_stylebox_override("fill", box(color, color, 0, 1, 0))
	return p

static func icon(tex: Texture2D, size := 16) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.custom_minimum_size = Vector2(size, size)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER       # square, never stretched by a taller row
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return r

## First frame of a 48x16 sheet (for portraits/battle list icons).
static func frame_tex(category: String, id: String) -> Texture2D:
	var src := AssetRegistry.texture(category, id)
	var at := AtlasTexture.new()
	at.atlas = src
	var fs := src.get_height()
	at.region = Rect2(0, 0, fs, fs)
	return at

static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()

static func fmt_ms(ms: int) -> String:
	var s := ms / 1000
	return "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]

static func fmt_num(n: int) -> String:
	var neg := n < 0
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if neg else "") + s + out
