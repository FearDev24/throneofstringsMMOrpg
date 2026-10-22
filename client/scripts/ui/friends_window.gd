class_name FriendsWindow
extends GameWindow
## Friends list (docs/FRIENDS.md): who is online, with level and vocation; add by character
## name, remove with the ×. The server keeps the list with the account and says when a
## friend comes online or leaves.

var name_edit: LineEdit

func _init(p_gc: Node) -> void:
	super(p_gc, "Friends", Vector2(250, 260) if UiKit.text_boost == 0 else Vector2(340, 380), "friends")
	auto_height = true                   # as tall as its content, no empty panel (UI audit 2026-10-21)
	send({"t": Proto.C_FRIENDS, "op": "get"})
	refresh()

func on_state_changed(w: String) -> void:
	if w == "friends":
		refresh()

func refresh() -> void:
	call_deferred("fit_to_content")      # a new tab or new data: fit again
	UiKit.clear(body)
	var f: Dictionary = state().friends
	var list: Array = f.get("list", [])
	# add a friend by character name
	name_edit = LineEdit.new()
	name_edit.placeholder_text = Lang.t("Character name")
	name_edit.max_length = 24
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.text_submitted.connect(func(_t): _add())
	var h := HBoxContainer.new()
	h.add_child(name_edit)
	h.add_child(UiKit.button("Add", _add, 44, 18))
	body.add_child(h)
	var on := list.filter(func(e): return bool(e.get("online", false))).size()
	text(Lang.t("%d of %d online" % [on, list.size()]), 7, UiKit.C_MUTED)
	if list.is_empty():
		text("No friends yet. Type a character's name above to add them.", 8, UiKit.C_MUTED)
	var gd := GameData.get_instance()
	for e in list:
		var online := bool(e.get("online", false))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(5, 5)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.color = UiKit.C_GOOD if online else Color(0.45, 0.43, 0.48)
		row.add_child(dot)
		var voc := str(e.get("voc", ""))
		if voc != "":
			var ic := TextureRect.new()
			ic.texture = UiKit.frame_tex("characters", voc)
			ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			ic.custom_minimum_size = Vector2(16, 16)
			ic.modulate = Color.WHITE if online else Color(1, 1, 1, 0.45)
			row.add_child(ic)
		var vd: Defs.VocationDefinition = gd.vocations.get(voc)
		var line := str(e.get("name", ""))
		if bool(e.get("gone", false)):
			line += "  ·  " + Lang.t("no longer exists")
		elif e.has("level"):
			line += "  ·  " + Lang.t("Level %d" % int(e["level"])) + ("  ·  " + vd.name if vd else "")
		var l := UiKit.label(line, 8, UiKit.C_TEXT if online else UiKit.C_MUTED)
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var n := str(e.get("name", ""))
		var x := UiKit.button("×", func(): send({"t": Proto.C_FRIENDS, "op": "remove", "name": n}), 18, 16)
		x.tooltip_text = Lang.t("Remove")
		row.add_child(x)
		var pm := UiKit.button("@", func(): gc.hud.start_private_message(n), 18, 16)
		pm.name = "Pm_" + n
		pm.tooltip_text = Lang.t("Private message")
		row.add_child(pm)
		body.add_child(row)
	# the ignore list (lot L3): their private and local messages no longer reach you
	text("Ignored", 9, UiKit.C_ACCENT)
	var ign: Array = f.get("ignore", [])
	if ign.is_empty():
		text("Nobody. Use Ignore on a player (right-click) or type a name and press Ignore.", 7, UiKit.C_MUTED)
	for n2 in ign:
		var nm := str(n2)
		var r := HBoxContainer.new()
		var l2 := UiKit.label(nm, 8, UiKit.C_MUTED)
		l2.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(l2)
		var u := UiKit.button("Stop ignoring", func(): send({"t": Proto.C_FRIENDS, "op": "unignore", "name": nm}), 90, 16)
		u.name = "Unignore_" + nm
		r.add_child(u)
		body.add_child(r)
	body.add_child(UiKit.button("Ignore the name above", _ignore, 150, 18))

func _ignore() -> void:
	var n := name_edit.text.strip_edges()
	if n == "":
		return
	send({"t": Proto.C_FRIENDS, "op": "ignore", "name": n})
	name_edit.text = ""

func _add() -> void:
	var n := name_edit.text.strip_edges()
	if n == "":
		return
	send({"t": Proto.C_FRIENDS, "op": "add", "name": n})
	name_edit.text = ""
