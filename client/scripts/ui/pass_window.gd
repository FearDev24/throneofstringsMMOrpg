class_name PassWindow
extends GameWindow
## Battle pass (D-094): the season's levels in order, each with its reward; the levels reached
## and not claimed carry a Claim button, the claimed ones a tick, the coming ones are dimmed.
## Pet tokens say they can be sold and traded until used. The server decides everything.

const C_GOLD := Color(1.0, 0.82, 0.35)

func _init(p_gc: Node) -> void:
	super(p_gc, "Battle Pass", Vector2(330, 330) if UiKit.text_boost == 0 else Vector2(440, 440), "pass")
	send({"t": Proto.C_PASS_GET})
	refresh()

func on_state_changed(w: String) -> void:
	if w == "pass":
		refresh()

func refresh() -> void:
	UiKit.clear(body)
	var d: Dictionary = state().battle_pass
	if d.is_empty():
		text("Loading...", 8, UiKit.C_MUTED)
		return
	var per := maxi(1, int(d.get("per_level", 100)))
	var xp := int(d.get("xp", 0))
	var levels: Array = d.get("levels", [])
	var lv := mini(levels.size(), xp / per)
	text("%s: free for everyone. Play to earn pass XP (hunts, bosses, quests, hunting tasks, the daily chest)." % str(d.get("name", "")), 7, UiKit.C_MUTED)
	var head := "Level %d of %d" % [lv, levels.size()]
	var into := xp - lv * per
	var bar := UiKit.bar(C_GOLD, 180, 7)
	bar.max_value = per
	bar.value = per if lv >= levels.size() else into
	row([UiKit.label(head, 9, C_GOLD), bar, UiKit.label("%d / %d XP" % [per if lv >= levels.size() else into, per], 7, UiKit.C_TEXT)])
	text("Kills today: %d / %d pass XP (bosses, quests and tasks have no daily limit)." % [int(d.get("kx", 0)), int(d.get("kx_cap", 0))], 7, UiKit.C_MUTED)
	var claimed: Array = d.get("claimed", [])
	for e in levels:
		var n := int(e.get("level", 0))
		body.add_child(_level_row(n, e.get("rewards", []), n <= lv, claimed.has(n)))

func _level_row(n: int, rewards: Array, reached: bool, got: bool) -> Control:
	var panel := PanelContainer.new()
	var col := UiKit.C_GOOD if got else (C_GOLD if reached else UiKit.C_BORDER)
	panel.add_theme_stylebox_override("panel", UiKit.box(Color(0.1, 0.08, 0.12, 0.9), col, 2 if reached and not got else 1, 3, 2))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	panel.add_child(h)
	var num := UiKit.label("%d" % n, 9, col if reached else UiKit.C_MUTED)
	num.custom_minimum_size.x = 18
	h.add_child(num)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	for r in rewards:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 3)
		var cap := ""
		var note := ""
		match str(r.get("kind", "")):
			"gold":
				line.add_child(ItemSlot.new({"id": Coins.GOLD, "count": 1}, "pass"))
				cap = "%s gold" % UiKit.fmt_num(int(r["amount"]))
			"item":
				var c := int(r.get("count", 1))
				line.add_child(ItemSlot.new({"id": str(r["id"]), "count": 1}, "pass"))
				cap = ("%dx " % c if c > 1 else "") + GameWindow.item_name(str(r["id"]))
				var idef := GameData.get_instance().item(str(r["id"]))
				if idef and idef.type == "pet_token":
					note = "Pet. Tradeable until used."
		var t := UiKit.vbox([UiKit.label(cap, 7, UiKit.C_TEXT if not got else UiKit.C_MUTED)])
		if note != "":
			t.add_child(UiKit.label(note, 6, C_GOLD))
		line.add_child(t)
		line.modulate = Color(1, 1, 1, 1.0 if reached or got else 0.55)
		v.add_child(line)
	if got:
		h.add_child(UiKit.label("✓", 10, UiKit.C_GOOD))
	elif reached:
		var b := UiKit.button("Claim", func(): send({"t": Proto.C_PASS_CLAIM, "level": n}), 52, 18)
		b.name = "PassClaim_%d" % n
		h.add_child(b)
	return panel
