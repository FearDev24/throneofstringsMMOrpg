class_name Screens
extends RefCounted
## Pre-game screens: login/register and character select/create.

## "New version" notice with a button to the downloads on the website. required = this
## client is too old to log in (the server refused it), otherwise playing still works.
static func update_notice(required: bool) -> Control:
	var v := VBoxContainer.new()
	var l := UiKit.label("This version is too old to play. Download the new one." if required
		else "A new version of %s is available." % Fe4rConst.GAME_NAME, 8, UiKit.C_BAD if required else UiKit.C_ACCENT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 165
	v.add_child(l)
	var b := UiKit.button("Download new version", func(): OS.shell_open(Fe4rConst.DOWNLOAD_URL), 165, 18)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(b)
	return v

const LOGO := "res://assets/ui/logo.png"
const C_STEEL := Color(0.86, 0.9, 0.96)
const C_THREAD := Color(0.79, 0.56, 0.18)

## The game's logo (assets/ui/logo.png, tools/art/logo_art.py) at twice its pixel size.
static func logo() -> Control:
	var t := TextureRect.new()
	t.texture = load(LOGO)
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = t.texture.get_size() * 2 if t.texture else Vector2(220, 60)
	t.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t

## The community button under the login / lobby panel: the Discord face (assets/ui/icon_discord,
## tools/art/hud_icons.py) on the same night-glass and steel as the panels, gold text.
static func discord_button() -> Control:
	var b := Button.new()
	b.text = "Join our Discord"
	b.icon = load("res://assets/ui/icon_discord.png")
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(150, 24)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", UiKit.tsz(8))
	b.tooltip_text = Fe4rConst.DISCORD_URL
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.05, 0.04, 0.08, 0.9)
	n.border_color = Color(0.5, 0.55, 0.64)
	n.set_border_width_all(1)
	n.set_corner_radius_all(3)
	n.set_content_margin_all(4)
	var h := n.duplicate()
	h.bg_color = Color(0.16, 0.17, 0.33, 0.95)
	h.border_color = Color(0.6, 0.64, 1.0)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", h)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, C_THREAD.lightened(0.25))
	b.pressed.connect(func(): OS.shell_open(Fe4rConst.DISCORD_URL))
	return b

## Pre-game panels: deep night glass with a steel frame and a thin gold inner line.
static func card_style(p: PanelContainer) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.04, 0.08, 0.9)
	sb.border_color = Color(0.5, 0.55, 0.64)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(8)
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 6
	p.add_theme_stylebox_override("panel", sb)

## Thin gold divider (the logo's thread).
static func rule() -> Control:
	var r := ColorRect.new()
	r.color = Color(C_THREAD, 0.7)
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

## Flag of each language (assets/ui/flag_*.png, art_src/ui via tools/art/hud_icons.py).
const LANG_FLAGS := {"en": "res://assets/ui/flag_us.png", "pt_BR": "res://assets/ui/flag_br.png"}

## Language picker (login screen): one flag per language; the current one is lit, the
## others dimmed. The language's own name shows on hover.
static func language_row(gc: Node) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	for code in Lang.LANGS:
		var c: String = code
		# deferred: the screen is rebuilt after the click ends (rebuilding inside the button's
		# own pressed signal made the next click on the new screen get lost)
		var b := UiKit.button("", func(): gc.set_language.call_deferred(c), 26, 18)
		b.icon = load(LANG_FLAGS.get(c, ""))
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.tooltip_text = Lang.LANGS[c]
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED     # each language keeps its own name
		b.toggle_mode = true
		b.set_pressed_no_signal(Lang.current == c)
		b.modulate = Color.WHITE if Lang.current == c else Color(1, 1, 1, 0.45)
		h.add_child(b)
	return h

class LoginScreen extends PanelContainer:
	var gc: Node
	var host: LineEdit
	var port: LineEdit
	var account: LineEdit
	var password: LineEdit
	var status: Label
	var update_box: VBoxContainer
	var remember: CheckBox
	func _init(p_gc: Node) -> void:
		gc = p_gc
		custom_minimum_size = Vector2(240, 0)
		Screens.card_style(self)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		add_child(v)
		# heading with the language flags on the right (the logo sits above the panel)
		var head := HBoxContainer.new()
		var title := UiKit.label("Sign in", 10, Screens.C_STEEL)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(title)
		head.add_child(Screens.language_row(gc))   # flags: pick the language
		v.add_child(head)
		v.add_child(Screens.rule())
		var cfg: Dictionary = gc.default_login()
		host = _field(v, "Server", str(cfg.get("host", Fe4rConst.default_host())))
		port = _field(v, "Port", str(cfg.get("port", Fe4rConst.DEFAULT_PORT)))
		# player downloads: account and password only (the server is fixed, see Fe4rConst)
		host.get_parent().visible = not Fe4rConst.player_build()
		port.get_parent().visible = not Fe4rConst.player_build()
		account = _field(v, "Account", str(cfg.get("account", "")))
		password = _field(v, "Password", "")
		password.secret = true
		password.text_submitted.connect(func(_t): _go(false))
		# remembers the account name only (never the password, never a GM account)
		remember = CheckBox.new()
		remember.text = "Remember account"
		remember.focus_mode = Control.FOCUS_NONE
		remember.button_pressed = bool(cfg.get("remember", false))
		remember.add_theme_font_size_override("font_size", UiKit.tsz(8))
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			remember.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			remember.add_theme_color_override(c, UiKit.C_MUTED)
		# the theme's empty box is nearly black on the panel: an outlined one instead
		var n := 14   # same size as the theme's checked icon
		var box := Image.create(n, n, false, Image.FORMAT_RGBA8)
		box.fill(Color(0.06, 0.05, 0.07))
		for i in n:
			for p in [Vector2i(i, 0), Vector2i(i, n - 1), Vector2i(0, i), Vector2i(n - 1, i)]:
				box.set_pixelv(p, UiKit.C_MUTED)
		remember.add_theme_icon_override("unchecked", ImageTexture.create_from_image(box))
		v.add_child(remember)
		v.add_child(UiKit.hbox([UiKit.button("Login", func(): _go(false), 110, 20), UiKit.button("Register", func(): _go(true), 110, 20)]))
		# PC dev runs only: the map editor dev tool (editor/map_editor.tscn, docs/MAP_EDITOR.md)
		if not OS.has_feature("mobile") and not Fe4rConst.player_build():
			var ed := UiKit.button("Map Editor", func(): gc.open_map_editor(), 223, 18)
			ed.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			v.add_child(ed)
		status = UiKit.label("", 8, UiKit.C_BAD)
		status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		status.custom_minimum_size.x = 230
		v.add_child(status)
		update_box = VBoxContainer.new()
		v.add_child(update_box)
	var _update_required := false
	func show_update(required: bool) -> void:
		if _update_required and not required:
			return                    # "too old to play" is never softened by a later "new version" notice
		_update_required = required
		UiKit.clear(update_box)
		update_box.add_child(Screens.update_notice(required))
	func _field(parent: Control, label: String, value: String) -> LineEdit:
		var h := HBoxContainer.new()
		var l := UiKit.label(label, 8, UiKit.C_MUTED)
		l.custom_minimum_size.x = 50
		h.add_child(l)
		var e := LineEdit.new()
		e.text = value
		e.custom_minimum_size = Vector2(170, 16)
		e.add_theme_font_size_override("font_size", UiKit.tsz(9))
		h.add_child(e)
		parent.add_child(h)
		return e
	func apply_defaults(d: Dictionary) -> void:
		host.text = str(d.get("host", host.text))
		port.text = str(d.get("port", port.text))

	func _go(register: bool) -> void:
		if account.text.strip_edges() == "" or password.text == "":
			set_status("Enter account and password.")
			return
		set_status("Connecting...", false)
		gc.remember_account = remember.button_pressed
		gc.start_session(host.text.strip_edges(), int(port.text), account.text.strip_edges(), password.text, register)
	func set_status(t: String, err := true) -> void:
		status.text = t
		status.add_theme_color_override("font_color", UiKit.C_BAD if err else UiKit.C_MUTED)

class CharacterScreen extends PanelContainer:
	var gc: Node
	var list_box: VBoxContainer
	var name_edit: LineEdit
	var name_hint: Label
	var create_btn: Button
	var voc := "warrior"
	var voc_btns := {}
	var card: VocationCard
	var status: Label
	func _init(p_gc: Node) -> void:
		gc = p_gc
		Screens.card_style(self)
		custom_minimum_size = Vector2(470, 270)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		add_child(h)
		var left := VBoxContainer.new()
		left.custom_minimum_size.x = 170
		h.add_child(left)
		left.add_child(UiKit.label("Your characters", 10, UiKit.C_ACCENT))
		list_box = VBoxContainer.new()
		left.add_child(list_box)
		left.add_child(UiKit.button("Logout", func(): gc.back_to_login(), 80, 16))
		if gc.get("newer_build"):
			left.add_child(Screens.update_notice(false))
		var right := VBoxContainer.new()
		right.custom_minimum_size.x = 280
		h.add_child(right)
		right.add_child(UiKit.label("Create character", 10, UiKit.C_ACCENT))
		var cd := GameData.get_instance().character
		name_edit = LineEdit.new()
		name_edit.placeholder_text = "Name (%d-%d letters)" % [cd.name_min, cd.name_max]
		name_edit.max_length = cd.name_max
		name_edit.custom_minimum_size = Vector2(200, 16)
		name_edit.text_changed.connect(func(_t): _check_name())
		name_edit.text_submitted.connect(func(_t): if not create_btn.disabled: _create())
		right.add_child(name_edit)
		name_hint = UiKit.label("", 7, UiKit.C_MUTED)
		right.add_child(name_hint)
		var vb := HBoxContainer.new()
		right.add_child(vb)
		for v in gc.state.vocations:
			var vid := str(v["id"])
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(62, 34)
			b.icon = UiKit.frame_tex("characters", vid)
			b.expand_icon = true
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
			b.text = str(v["name"])
			b.add_theme_font_size_override("font_size", UiKit.tsz(7))
			b.pressed.connect(func(): _pick(vid))
			vb.add_child(b)
			voc_btns[vid] = b
		card = VocationCard.new()
		card.custom_minimum_size.x = 270
		right.add_child(card)
		create_btn = UiKit.button("Create", _create, 80, 18)
		right.add_child(create_btn)
		status = UiKit.label("", 8, UiKit.C_BAD)
		status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		status.custom_minimum_size.x = 270
		right.add_child(status)
		_pick("warrior")
		_check_name()
		refresh()
	func _pick(v: String) -> void:
		voc = v
		for k in voc_btns:
			voc_btns[k].modulate = Color(1, 0.85, 0.5) if k == v else Color(0.7, 0.7, 0.7)
		card.show_vocation(v)

	## What is wrong with a name, by the same rules the server applies
	## (config_character.json); "" = acceptable. The server still decides.
	static func name_problem(raw: String) -> String:
		var cd := GameData.get_instance().character
		var n := raw.strip_edges()
		while n.contains("  "):
			n = n.replace("  ", " ")
		if n.is_empty():
			return "Choose a name: %d to %d letters." % [cd.name_min, cd.name_max]
		if n.length() < cd.name_min:
			return "Too short: at least %d letters." % cd.name_min
		if n.length() > cd.name_max:
			return "Too long: at most %d characters." % cd.name_max
		var re := RegEx.new()
		re.compile(cd.name_regex)
		if re.search(n) == null:
			return "Letters only, with single spaces between words."
		return ""

	## The name as the server will save it (spaces tidied, words capitalized).
	static func final_name(raw: String) -> String:
		var n := raw.strip_edges()
		while n.contains("  "):
			n = n.replace("  ", " ")
		return n.capitalize()

	func _check_name() -> void:
		var why := name_problem(name_edit.text)
		var empty := name_edit.text.strip_edges().is_empty()
		if why == "":
			name_hint.text = "You will be known as %s." % final_name(name_edit.text)
		else:
			name_hint.text = why
		name_hint.add_theme_color_override("font_color", UiKit.C_GOOD if why == "" else (UiKit.C_MUTED if empty else UiKit.C_BAD))
		create_btn.disabled = why != ""
	func _create() -> void:
		gc.send({"t": Proto.C_CREATE_CHAR, "name": name_edit.text.strip_edges(), "vocation": voc})
	func refresh() -> void:
		UiKit.clear(list_box)
		if gc.state.characters.is_empty():
			list_box.add_child(UiKit.label("No characters yet.", 8, UiKit.C_MUTED))
		for c in gc.state.characters:
			var n := str(c["name"])
			var b := UiKit.button("%s  L%d %s" % [n, int(c.get("level", 1)), str(c.get("vocation", "")).capitalize()], func(): gc.enter_world(n), 165, 20)
			b.icon = UiKit.frame_tex("characters", str(c.get("vocation", "")))
			b.expand_icon = false
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			list_box.add_child(b)
	func set_status(t: String) -> void:
		status.text = t
