class_name LfgWindow
extends GameWindow
## Find a group (D-117): post what you want to do (a boss, hunting, quests, dungeons, anything)
## with a short note; see who else is looking and ask to join; accept or decline who asks you.
## The board refreshes every few seconds while open. The server decides everything.

const REFRESH_S := 8.0

var _goal_pick: OptionButton
var _note: LineEdit
var _timer: Timer

func _init(p_gc: Node) -> void:
	super(p_gc, "Find a group", Vector2(330, 340) if UiKit.text_boost == 0 else Vector2(450, 460), "lfg")
	_timer = Timer.new()
	_timer.wait_time = REFRESH_S
	_timer.autostart = true
	_timer.timeout.connect(func(): send({"t": Proto.C_LFG, "op": "get"}))
	add_child(_timer)
	send({"t": Proto.C_LFG, "op": "get"})
	refresh()

func on_state_changed(w: String) -> void:
	if w == "lfg":
		refresh()

func _goal_name(d: Dictionary, id: String) -> String:
	for g in d.get("goals", []):
		if str(g.get("id", "")) == id:
			return Lang.t(str(g.get("name", id)))
	return id

static func voc_name(v: String) -> String:
	var vd = GameData.get_instance().vocations.get(v)
	return Lang.t(vd.name) if vd != null else v

func refresh() -> void:
	# keep what the player is typing across refreshes of the board
	var typed := _note.text if _note != null and is_instance_valid(_note) else ""
	var picked := _goal_pick.selected if _goal_pick != null and is_instance_valid(_goal_pick) else 0
	UiKit.clear(body)
	var d: Dictionary = state().lfg
	if d.is_empty():
		text("Loading...", 8, UiKit.C_MUTED)
		return
	var me := str(state().me.get("name", ""))
	# your listing
	text("Your listing", 8, UiKit.C_ACCENT)
	var mine: Dictionary = d.get("mine", {})
	if mine.is_empty():
		_goal_pick = OptionButton.new()
		_goal_pick.name = "LfgGoal"
		_goal_pick.focus_mode = Control.FOCUS_NONE
		_goal_pick.add_theme_font_size_override("font_size", UiKit.tsz(7))
		for g in d.get("goals", []):
			_goal_pick.add_item(Lang.t(str(g.get("name", ""))))
		_goal_pick.select(clampi(picked, 0, maxi(0, _goal_pick.item_count - 1)))
		_note = LineEdit.new()
		_note.name = "LfgNote"
		_note.max_length = 60
		_note.placeholder_text = Lang.t("A short note (optional)")
		_note.text = typed
		_note.add_theme_font_size_override("font_size", UiKit.tsz(7))
		_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_child(_goal_pick)
		var post := UiKit.button("Post", func():
			var goals: Array = d.get("goals", [])
			var i := _goal_pick.selected
			if i >= 0 and i < goals.size():
				send({"t": Proto.C_LFG, "op": "post", "goal": str(goals[i]["id"]), "note": _note.text}), 50, 16)
		post.name = "LfgPost"
		row([_note, post])
	else:
		var line := _goal_name(d, str(mine.get("goal", "")))
		if str(mine.get("note", "")) != "":
			line += " — " + str(mine["note"])
		var rm := UiKit.button("Remove", func(): send({"t": Proto.C_LFG, "op": "remove"}), 56, 16)
		rm.name = "LfgRemove"
		row([UiKit.label(line, 7, UiKit.C_GOOD), rm])
	for a in d.get("asks", []):
		var nm := str(a.get("name", ""))
		var acc := UiKit.button("Accept", func(): send({"t": Proto.C_LFG, "op": "answer", "name": nm, "yes": true}), 50, 16)
		acc.name = "LfgAccept_" + nm
		row([UiKit.label(Lang.tf("%s (level %d, %s) asks to join", [nm, int(a.get("level", 0)), voc_name(str(a.get("voc", "")))]), 7, UiKit.C_ACCENT), acc,
			UiKit.button("Decline", func(): send({"t": Proto.C_LFG, "op": "answer", "name": nm, "yes": false}), 50, 16)])
	# the board
	add_child_sep()
	text("Looking for a group", 8, UiKit.C_ACCENT)
	var others: Array = d.get("listings", []).filter(func(l): return str(l.get("name", "")) != me)
	if others.is_empty():
		text("Nobody is looking right now. Post yours: the others see it here.", 7, UiKit.C_MUTED)
	for l in others:
		var nm := str(l.get("name", ""))
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 0)
		v.add_child(UiKit.label(Lang.tf("%s · level %d · %s · %d/%d", [nm, int(l.get("level", 0)), voc_name(str(l.get("voc", ""))),
			int(l.get("members", 1)), int(l.get("max", 0))]), 7, UiKit.C_TEXT))
		var what := _goal_name(d, str(l.get("goal", "")))
		if str(l.get("note", "")) != "":
			what += " — " + str(l["note"])
		v.add_child(UiKit.label(what, 6, UiKit.C_MUTED))
		var ask := UiKit.button("Ask to join", func(): send({"t": Proto.C_LFG, "op": "ask", "name": nm}), 70, 16)
		ask.name = "LfgAsk_" + nm
		row([v, ask])

func add_child_sep() -> void:
	body.add_child(UiKit.thread_rule())
