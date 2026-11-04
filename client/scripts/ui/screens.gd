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

## Pre-game panels: the in-game windows' bronze frame (bevel lit top-left, rivets) over a deep
## night glass that lets the key art show a little (art review 2026-10-22: the steel frame made
## the login and the lobby look like another game).
static func card_style(p: PanelContainer) -> void:
	p.add_theme_stylebox_override("panel", BronzeStyleBox.new(Color(0.05, 0.04, 0.08, 0.92), 9.0))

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
	# D-096: sign-up in the game, with an e-mail (the website's confirmation link)
	var email: LineEdit
	var password2: LineEdit
	var reg_box: VBoxContainer
	var login_row: Control
	var reg_row: Control
	var title: Label
	var registering := false
	func _init(p_gc: Node) -> void:
		gc = p_gc
		custom_minimum_size = Vector2(240, 0)
		Screens.card_style(self)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		add_child(v)
		# heading with the language flags on the right (the logo sits above the panel)
		var head := HBoxContainer.new()
		title = UiKit.label("Sign in", 10, Screens.C_STEEL)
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
		password.text_submitted.connect(func(_t): _go(registering))
		reg_box = VBoxContainer.new()
		reg_box.add_theme_constant_override("separation", 4)
		reg_box.visible = false
		v.add_child(reg_box)
		password2 = _field(reg_box, "Confirm", "")
		password2.secret = true
		email = _field(reg_box, "E-mail", "")
		email.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS
		email.text_submitted.connect(func(_t): _go(true))
		var hint := UiKit.label("We will e-mail you a link to confirm the account.", 7, UiKit.C_MUTED)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.custom_minimum_size.x = 230
		reg_box.add_child(hint)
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
		login_row = UiKit.hbox([UiKit.button("Login", func(): _go(false), 110, 20), UiKit.button("Register", func(): set_registering(true), 110, 20)])
		v.add_child(login_row)
		reg_row = UiKit.hbox([UiKit.button("Create account", func(): _go(true), 110, 20), UiKit.button("Back", func(): set_registering(false), 110, 20)])
		reg_row.visible = false
		v.add_child(reg_row)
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

	## The sign-up fields (confirm password, e-mail) open under the password; the buttons become
	## "Create account" and "Back".
	func set_registering(on: bool) -> void:
		registering = on
		reg_box.visible = on
		reg_row.visible = on
		login_row.visible = not on
		remember.visible = not on
		title.text = Lang.t("Create account") if on else Lang.t("Sign in")
		set_status("", false)
		(email if on and account.text != "" else account).grab_focus()
	func _go(register: bool) -> void:
		if account.text.strip_edges() == "" or password.text == "":
			set_status("Enter account and password.")
			return
		if register:
			if password2.text != password.text:
				set_status("The passwords do not match.")
				return
			if not email.text.strip_edges().contains("@"):
				set_status("Enter your e-mail.")
				return
		set_status("Connecting...", false)
		gc.remember_account = remember.button_pressed
		gc.start_session(host.text.strip_edges(), int(port.text), account.text.strip_edges(), password.text, register,
			email.text.strip_edges() if register else "")
	## The account exists and its confirmation link is on its way: back to signing in.
	func registered(masked_email: String) -> void:
		set_registering(false)
		password.text = ""
		password2.text = ""
		set_status(Lang.tf("Account created! We sent a confirmation link to %s. Open it, then log in.", [masked_email]), false)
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
	var stage: HeroStage
	var hero_info: Label
	var play_btn: Button
	var selected := ""
	# deleting a character (D-112): its own panel in place of "Create character"
	var create_box: VBoxContainer
	var del_btn: Button
	var del_box: VBoxContainer
	var del_text: Label
	var del_name: LineEdit
	var del_pw: LineEdit
	var del_go: Button
	var del_target := ""
	# a name change for Spools (D-113, PC only like the Store)
	var ren_btn: Button
	var ren_box: VBoxContainer
	var ren_text: Label
	var ren_name: LineEdit
	var ren_hint: Label
	var ren_go: Button
	var ren_target := ""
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
		# the chosen hero on its pedestal, then Play, then the list (tap to choose, tap again to play)
		stage = HeroStage.new()
		left.add_child(stage)
		hero_info = UiKit.label("", 8, UiKit.C_MUTED)
		hero_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hero_info.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		left.add_child(hero_info)
		play_btn = UiKit.button("Play", func(): if selected != "": gc.enter_world(selected), 165, 22)
		play_btn.add_theme_font_size_override("font_size", UiKit.tsz(10))
		TicketWindow.highlight(play_btn)
		left.add_child(play_btn)
		left.add_child(UiKit.label("Your characters", 10, UiKit.C_ACCENT))
		list_box = VBoxContainer.new()
		left.add_child(list_box)
		left.add_child(UiKit.button("Logout", func(): gc.back_to_login(), 80, 16))
		var lrow := HBoxContainer.new()
		left.add_child(lrow)
		ren_btn = UiKit.button("Change name", func(): show_rename(selected), 80, 16)
		ren_btn.name = "RenameChar"
		lrow.add_child(ren_btn)
		del_btn = UiKit.button("Delete", func(): show_delete(selected), 80, 16)
		del_btn.name = "DeleteChar"
		del_btn.add_theme_color_override("font_color", UiKit.C_BAD)
		lrow.add_child(del_btn)
		if gc.get("newer_build"):
			left.add_child(Screens.update_notice(false))
		var right := VBoxContainer.new()
		right.custom_minimum_size.x = 280
		h.add_child(right)
		create_box = VBoxContainer.new()
		right.add_child(create_box)
		_build_delete(right)
		_build_rename(right)
		right = create_box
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
		create_box.get_parent().add_child(status)     # under either panel
		_pick("warrior")
		_check_name()
		refresh()
	## The delete panel: what is lost and what stays, then the name and the password.
	func _build_delete(parent: Control) -> void:
		del_box = VBoxContainer.new()
		del_box.name = "DeleteBox"
		del_box.visible = false
		parent.add_child(del_box)
		del_box.add_child(UiKit.label("Delete character", 10, UiKit.C_BAD))
		del_text = UiKit.label("", 8)
		del_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		del_text.custom_minimum_size.x = 270
		del_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		del_box.add_child(del_text)
		del_name = LineEdit.new()
		del_name.name = "DeleteName"
		del_name.custom_minimum_size = Vector2(200, 16)
		del_name.text_changed.connect(func(_t): _check_delete())
		del_box.add_child(del_name)
		del_pw = LineEdit.new()
		del_pw.name = "DeletePassword"
		del_pw.secret = true
		del_pw.placeholder_text = "Account password"
		del_pw.custom_minimum_size = Vector2(200, 16)
		del_pw.text_changed.connect(func(_t): _check_delete())
		del_pw.text_submitted.connect(func(_t): if not del_go.disabled: _delete())
		del_box.add_child(del_pw)
		var row := HBoxContainer.new()
		del_box.add_child(row)
		del_go = UiKit.button("Delete forever", _delete, 110, 18)
		del_go.name = "DeleteConfirm"
		del_go.add_theme_color_override("font_color", UiKit.C_BAD)
		row.add_child(del_go)
		row.add_child(UiKit.button("Cancel", hide_delete, 80, 18))

	func show_delete(n: String) -> void:
		if n == "":
			return
		del_target = n
		del_text.text = Lang.tf("%s, its items, gold, bank and progress will be deleted. Spools, Premium and Store cosmetics stay on the account. If it was a mistake, the team can bring it back within 30 days; after that it is gone for good.", n) \
			+ "\n" + Lang.t("To confirm, type the name and your account password.")
		del_name.text = ""
		del_name.placeholder_text = n
		del_pw.text = ""
		_show_panel(del_box)
		set_status("")
		_check_delete()
		del_name.grab_focus()

	func hide_delete() -> void:
		del_target = ""
		del_pw.text = ""
		_show_panel(create_box)

	## One panel on the right at a time: Create, Delete or Change name.
	func _show_panel(box: Control) -> void:
		for b in [create_box, del_box, ren_box]:
			b.visible = b == box

	func _build_rename(parent: Control) -> void:
		ren_box = VBoxContainer.new()
		ren_box.name = "RenameBox"
		ren_box.visible = false
		parent.add_child(ren_box)
		ren_box.add_child(UiKit.label("Change name", 10, UiKit.C_ACCENT))
		ren_text = UiKit.label("", 8)
		ren_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ren_text.custom_minimum_size.x = 270
		ren_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		ren_box.add_child(ren_text)
		ren_name = LineEdit.new()
		ren_name.name = "RenameName"
		ren_name.placeholder_text = "New name"
		ren_name.max_length = GameData.get_instance().character.name_max
		ren_name.custom_minimum_size = Vector2(200, 16)
		ren_name.text_changed.connect(func(_t): _check_rename())
		ren_name.text_submitted.connect(func(_t): if not ren_go.disabled: _rename())
		ren_box.add_child(ren_name)
		ren_hint = UiKit.label("", 7, UiKit.C_MUTED)
		ren_hint.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		ren_box.add_child(ren_hint)
		var row := HBoxContainer.new()
		ren_box.add_child(row)
		ren_go = UiKit.button("", _rename, 140, 18)
		ren_go.name = "RenameConfirm"
		ren_go.icon = CashShopWindow.SPOOL_TEX
		row.add_child(ren_go)
		row.add_child(UiKit.button("Cancel", hide_rename, 80, 18))

	func show_rename(n: String) -> void:
		if n == "":
			return
		ren_target = n
		var price: int = gc.state.rename_price
		var have: int = gc.state.account_spools
		ren_text.text = Lang.tf("A new name for %s costs %d Spools (you have %d). The old name stays held for you for 30 days, and a character can change its name once every 30 days. Its items, level, guild and friends stay with it.", [n, price, have]) \
			+ ("" if have >= price else "\n" + Lang.t("Buy Spools on the website (Minha conta)."))
		ren_go.text = Lang.tf("Change name (%d)", price)
		ren_name.text = ""
		_show_panel(ren_box)
		set_status("")
		_check_rename()
		ren_name.grab_focus()

	func hide_rename() -> void:
		ren_target = ""
		_show_panel(create_box)

	func _check_rename() -> void:
		var why := name_problem(ren_name.text)
		var same := final_name(ren_name.text).to_lower() == ren_target.to_lower()
		if why == "" and same:
			why = "That is already its name."
		if why == "":
			ren_hint.text = Lang.tf("You will be known as %s.", final_name(ren_name.text))
		else:
			ren_hint.text = Lang.t(why)
		var empty := ren_name.text.strip_edges().is_empty()
		ren_hint.add_theme_color_override("font_color", UiKit.C_GOOD if why == "" else (UiKit.C_MUTED if empty else UiKit.C_BAD))
		ren_go.disabled = why != "" or gc.state.account_spools < gc.state.rename_price

	func _rename() -> void:
		gc.send({"t": Proto.C_RENAME_CHAR, "name": ren_target, "new_name": ren_name.text.strip_edges()})

	func _check_delete() -> void:
		del_go.disabled = del_name.text.strip_edges().to_lower() != del_target.to_lower() or del_pw.text == ""

	func _delete() -> void:
		gc.send({"t": Proto.C_DELETE_CHAR, "name": del_target, "password": del_pw.text})
		del_pw.text = ""                      # never kept after it is sent
		_check_delete()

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
		var chars: Array = gc.state.characters
		if chars.is_empty():
			list_box.add_child(UiKit.label("No characters yet.", 8, UiKit.C_MUTED))
		var names := chars.map(func(c): return str(c["name"]))
		if not selected in names:
			selected = str(names[0]) if not names.is_empty() else ""
		for c in chars:
			var n := str(c["name"])
			var b := UiKit.button("%s  L%d %s" % [n, int(c.get("level", 1)), str(c.get("vocation", "")).capitalize()], func():
				if selected == n:
					gc.enter_world(n)          # a second tap plays
				else:
					selected = n
					refresh(), 165, 20)
			b.icon = UiKit.frame_tex("characters", str(c.get("vocation", "")))
			b.expand_icon = false
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.toggle_mode = true
			b.set_pressed_no_signal(n == selected)
			list_box.add_child(b)
			if n == selected:
				stage.show_hero(c)
				var md: Defs.MapDefinition = GameData.get_instance().maps.get(str(c.get("map", "")))
				hero_info.text = Lang.t("Level %d" % int(c.get("level", 1))) + "  ·  " + str(c.get("vocation", "")).capitalize() + ("  ·  " + md.name if md else "")
		stage.visible = selected != ""
		hero_info.visible = selected != ""
		play_btn.visible = selected != ""
		del_btn.visible = selected != ""
		ren_btn.visible = selected != "" and CashShopWindow.store_here()
		if del_box.visible and not del_target in names:
			hide_delete()                     # it was deleted
		if ren_box.visible and not ren_target in names:
			hide_rename()                     # it was renamed
		play_btn.text = Lang.t("Play as %s" % selected) if selected != "" else ""
	func set_status(t: String, ok := false) -> void:
		status.text = t
		status.add_theme_color_override("font_color", UiKit.C_GOOD if ok else UiKit.C_BAD)

## Character screen: the chosen hero on a stone pedestal with the gold thread, in a shaft of
## light with motes rising, as last dressed (outfit and dye colours), breathing and now and
## then striking a pose.
class HeroStage extends Control:
	var sprite: Sprite2D
	var _anim := {}
	var _t := 0.0
	var _frame_t := 0.0
	var _idle_i := 0
	var _pose: Array = []
	var _pose_i := 0
	var _next_pose := 3.0
	var _motes: Array = []
	const SCALE := 4
	func _init() -> void:
		custom_minimum_size = Vector2(170, 104)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
		sprite = Sprite2D.new()
		sprite.centered = false
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.scale = Vector2(SCALE, SCALE)
		add_child(sprite)
		for i in 10:
			_motes.append(Vector2(randf(), randf()))
	## The hero to show: a character entry from the server's list (vocation, look).
	func show_hero(c: Dictionary) -> void:
		var look: Dictionary = c.get("look", {}) if c.get("look", {}) is Dictionary else {}
		var oid := str(look.get("o", ""))
		var sid := OutfitLook.sheet(oid, int(look.get("a", 0))) if oid != "" else str(c.get("vocation", ""))
		if sid == "" or not AssetRegistry.has_final("characters", sid):
			sid = str(c.get("vocation", "warrior"))
		var tex := AssetRegistry.texture("characters", sid)
		sprite.texture = tex
		sprite.hframes = EntityView.frame_count(tex)
		sprite.material = OutfitLook.material(oid, look.get("c", [0, 0])) if oid != "" else null
		_anim = EntityView.anim_for(sid)
		_pose = []
		_idle_i = 0
		sprite.frame = int((_anim.get("idle", [0]) as Array)[0]) if not (_anim.get("idle", [0]) as Array).is_empty() else 0
		visible = true
		_place()
	func _place() -> void:
		if sprite.texture == null:
			return
		var fh := float(sprite.texture.get_height())
		var fw := float(sprite.texture.get_width()) / sprite.hframes
		var bob := 0.0
		if _pose.is_empty() and int(_anim.get("idle_bob_ms", 0)) > 0:
			bob = 1.0 if fmod(_t * 1000.0, float(_anim["idle_bob_ms"]) * 2.0) > float(_anim["idle_bob_ms"]) else 0.0
		sprite.position = Vector2(roundf(size.x / 2 - fw * SCALE / 2), roundf(_top() - fh * SCALE + 6 + bob * SCALE))
	func _top() -> float:
		return size.y - 22.0               # where the feet stand on the pedestal
	func _process(delta: float) -> void:
		if not is_visible_in_tree() or sprite.texture == null:
			return
		_t += delta
		_frame_t += delta
		var fms := maxf(0.06, float(_anim.get("frame_ms", 150)) / 1000.0)
		if not _pose.is_empty():
			if _frame_t >= maxf(0.07, float(_anim.get("pose_ms", 90)) / 1000.0):
				_frame_t = 0.0
				_pose_i += 1
				if _pose_i >= _pose.size():
					_pose = []
				else:
					sprite.frame = int(_pose[_pose_i])
		elif _frame_t >= fms * 2.0:
			_frame_t = 0.0
			var idle: Array = _anim.get("idle", [0])
			if not idle.is_empty():
				_idle_i = (_idle_i + 1) % idle.size()
				sprite.frame = int(idle[_idle_i])
		_next_pose -= delta
		if _next_pose <= 0.0:
			_next_pose = randf_range(3.5, 6.0)
			var list: Array = _anim.get("attack_frames", [])
			if not list.is_empty() and int(list.max()) < sprite.hframes:
				_pose = list
				_pose_i = 0
				_frame_t = 0.0
				sprite.frame = int(list[0])
		for i in _motes.size():
			var m: Vector2 = _motes[i]
			m.y -= delta * 0.12
			if m.y < 0.0:
				m = Vector2(randf(), 1.0)
			_motes[i] = m
		_place()
		queue_redraw()
	func _draw() -> void:
		var w := size.x
		var cx := floorf(w / 2.0)
		var base := _top()
		# shaft of light from above, in soft bands
		for k in 6:
			var hw := 14.0 + k * 7.0
			var pts := PackedVector2Array([Vector2(cx - 6 - k * 2, 0), Vector2(cx + 6 + k * 2, 0), Vector2(cx + hw, base), Vector2(cx - hw, base)])
			draw_colored_polygon(pts, Color(1.0, 0.86, 0.55, 0.035))
		# motes rising in the light
		for m in _motes:
			var p := Vector2(cx + (m.x - 0.5) * 70.0, m.y * base)
			var a := 0.55 * sin(m.y * PI)
			draw_rect(Rect2(p.round(), Vector2(1, 1)), Color(1, 0.92, 0.6, a))
		# the pedestal: a stone drum seen from slightly above, a gold thread round its rim
		var rx := 46.0
		var ry := 8.0
		for y in range(-int(ry), int(ry) + 1):
			var half := floorf(rx * sqrt(maxf(0.0, 1.0 - pow(y / ry, 2.0))))
			var lit := 0.42 + 0.1 * (1.0 - (y + ry) / (2.0 * ry))
			draw_rect(Rect2(cx - half, base + y, half * 2, 1), Color(lit * 0.78, lit * 0.74, lit * 0.82))
		# the drum's front face: each column hangs from the rim's curve, darker downward and
		# toward the sides (it is round), with a stone joint every 12 px
		for x in range(-int(rx), int(rx) + 1):
			var yy := roundf(ry * sqrt(maxf(0.0, 1.0 - pow(x / rx, 2.0))))
			var side := absf(x) / rx
			for y in 10:
				var sh := (0.3 - y * 0.014) * (1.0 - 0.35 * side * side)
				var col := Color(sh * 0.82, sh * 0.76, sh * 0.9)
				if (x + int(rx)) % 12 == 0 and y < 9:
					col = col.darkened(0.35)
				draw_rect(Rect2(cx + x, base + yy + 1 + y, 1, 1), col)
			draw_rect(Rect2(cx + x, base + yy + 11, 1, 1), Color(0, 0, 0, 0.55))
		# rim highlight and the gold thread
		for x in range(-int(rx), int(rx) + 1):
			var yy := ry * sqrt(maxf(0.0, 1.0 - pow(x / rx, 2.0)))
			draw_rect(Rect2(cx + x, base - roundf(yy), 1, 1), Color(0.78, 0.76, 0.84, 0.9))
			var gy := base + roundf(yy) + 1
			draw_rect(Rect2(cx + x, gy, 1, 1), Color(0.98, 0.82, 0.38, 0.95 if x % 4 != 3 else 0.35))
		# a soft glow on the stone under the hero
		for k in 3:
			var gw := 18.0 - k * 5.0
			draw_rect(Rect2(cx - gw, base - 2 + k, gw * 2, 2), Color(1, 0.85, 0.5, 0.06))
