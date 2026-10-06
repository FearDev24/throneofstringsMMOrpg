class_name DailyWindow
extends GameWindow
## Daily reward (docs/DAILY.md, D-064): the week of chests, today's highlighted, the ones
## already opened this week ticked, the coming ones dimmed. Opens by itself at login when
## today's chest waits; the server decides what is given.

const C_TODAY := Color(1.0, 0.82, 0.35)

func _init(p_gc: Node) -> void:
	super(p_gc, "Daily Chest", Vector2(400, 210) if UiKit.text_boost == 0 else Vector2(520, 290), "daily")
	if state().daily.is_empty():
		send({"t": Proto.C_DAILY_GET})
	refresh()

func on_state_changed(w: String) -> void:
	if w == "daily":
		refresh()

func refresh() -> void:
	UiKit.clear(body)
	var d: Dictionary = state().daily
	if d.is_empty():
		text("Loading...", 8, UiKit.C_MUTED)
		return
	var can := bool(d.get("can_claim", false))
	var day := int(d.get("day", 1))
	var streak := int(d.get("streak", 0))
	text("Log in every day: each day opens a better chest. Missing a day starts the week again.", 7, UiKit.C_MUTED)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	body.add_child(h)
	for e in d.get("days", []):
		var n := int(e["day"])
		var opened := n < day or (n == day and not can)
		h.add_child(_card(n, e.get("rewards", []), opened, n == day and can))
	var line := "Streak: %d day%s." % [streak, "" if streak == 1 else "s"]
	if can:
		row([UiKit.label("Today: day %d." % day, 9, C_TODAY), UiKit.button("Open today's chest", func(): send({"t": Proto.C_DAILY_CLAIM}), 130, 20)])
	else:
		line += "  Today's chest is open: come back tomorrow for day %d." % (day % maxi(1, d.get("days", []).size()) + 1)
	text(line, 8, UiKit.C_TEXT)

## A picture that is not an item (soul threads) in the same 22 px cell look.
func _framed(tex: Texture2D) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.box(UiKit.C_SLOT, UiKit.C_SLOT_DARK, 1, 0, 2))
	p.add_child(UiKit.icon(tex, 16))
	return p

## One day: its number, the reward pictures and a mark (ticked, today, or dimmed).
func _card(n: int, rewards: Array, opened: bool, today: bool) -> Control:
	var panel := PanelContainer.new()
	var col := C_TODAY if today else (UiKit.C_GOOD if opened else UiKit.C_BORDER)
	panel.add_theme_stylebox_override("panel", UiKit.box(Color(0.1, 0.08, 0.12, 0.9), col, 2 if today else 1, 3, 2))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(v)
	var title := UiKit.label(("Day %d" % n) + (" ✓" if opened else ""), 7, col if (today or opened) else UiKit.C_MUTED)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	for r in rewards:
		var pic: Control
		var cap := ""
		match str(r.get("kind", "")):
			"gold":
				pic = ItemSlot.new({"id": Coins.GOLD, "count": 1}, "daily")
				cap = "%s gold" % UiKit.fmt_num(int(r["amount"]))
			"threads":
				pic = _framed(AssetRegistry.texture("ui", "soul_threads"))
				cap = "%d soul threads" % int(r["amount"])
			"item":
				var c := int(r.get("count", 1))
				pic = ItemSlot.new({"id": str(r["id"]), "count": 1}, "daily")
				cap = ("%dx " % c if c > 1 else "") + GameWindow.item_name(str(r["id"]))
		pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		pic.modulate = Color(1, 1, 1, 1.0 if (today or not opened) else 0.45)
		v.add_child(pic)
		var l := UiKit.label(cap, 6, UiKit.C_TEXT if not opened or today else UiKit.C_MUTED)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 44
		v.add_child(l)
	return panel
