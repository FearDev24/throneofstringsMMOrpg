class_name HudPanels
extends RefCounted
## Retractable Battle List, compact Party List and chat log.

## Battle List: filters (Monsters/Players/NPCs/Party), sorting (distance/age/HP/name),
## tap = target (monsters) or context actions (players/NPCs). Row height 13 px so it
## works without precise taps on 16x16 sprites.
class BattleList extends PanelContainer:
	signal entry_tapped(id: int)
	var state: ClientState
	var filter := "m"
	var sort_mode := "dist"
	var rows: VBoxContainer
	var _acc := 0.0
	var _filter_btns := {}
	var sort_btn: Button
	var empty_label: Label
	var more_label: Label
	## phones: the panel ends above this y (the USE button), 0 = no limit (mobile audit 2026-11-09)
	var max_bottom := 0.0
	const SORTS := ["dist", "age", "hp", "name"]

	func _init(s: ClientState) -> void:
		state = s
		custom_minimum_size = Vector2(112, 0)
		var v := VBoxContainer.new()
		add_child(v)
		var fb := HBoxContainer.new()
		fb.add_theme_constant_override("separation", 1)
		v.add_child(fb)
		# filters as pictures with a tooltip instead of cryptic abbreviations (UI audit 2026-10-21)
		for f in [["m", "Monsters", "ui", "menu_beasts"], ["p", "Players", "characters", "warrior"],
				["n", "NPCs", "npcs", "banker"], ["pt", "Party", "ui", "menu_party"]]:
			var b := UiKit.button("", _set_filter.bind(f[0]), 0, 20)
			b.name = "BattleFilter_" + str(f[0])
			b.icon = UiKit.frame_tex(str(f[2]), str(f[3]))
			b.expand_icon = true
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.tooltip_text = str(f[1])
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			fb.add_child(b)
			_filter_btns[f[0]] = b
		sort_btn = UiKit.button("Sort: dist", _cycle_sort, 0, 11)
		sort_btn.add_theme_font_size_override("font_size", UiKit.tsz(7))
		v.add_child(sort_btn)
		rows = VBoxContainer.new()
		rows.add_theme_constant_override("separation", 1)
		v.add_child(rows)
		empty_label = UiKit.label("Nothing nearby", 7, UiKit.C_MUTED)
		empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(empty_label)
		more_label = UiKit.label("", 7, UiKit.C_MUTED)
		more_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		more_label.visible = false
		v.add_child(more_label)
		_set_filter("m")

	func _set_filter(f: String) -> void:
		filter = f
		for k in _filter_btns:
			var b: Button = _filter_btns[k]
			b.toggle_mode = true
			b.set_pressed_no_signal(k == f)                  # the chosen filter: the pressed gold button
			b.modulate = Color.WHITE if k == f else Color(0.6, 0.6, 0.65)
		refresh()

	func _cycle_sort() -> void:
		sort_mode = SORTS[(SORTS.find(sort_mode) + 1) % SORTS.size()]
		sort_btn.text = "Sort: " + sort_mode
		refresh()

	func _process(delta: float) -> void:
		_acc += delta
		if _acc > 0.3 and visible:
			_acc = 0.0
			refresh()

	func entries() -> Array:
		var me := state.my_tile()
		var my_party := int(state.party.get("id", -1)) if state.party != null else -1
		var list: Array = []
		for e in state.entities.values():
			var id := int(e["id"])
			if id == state.player_id:
				continue
			var k := str(e.get("k", ""))
			var ok := false
			match filter:
				"m": ok = k == "m"
				"p": ok = k == "p"
				"n": ok = k == "n"
				"pt": ok = k == "p" and int(e.get("pt", 0)) == my_party and my_party > 0
			if not ok:
				continue
			var d := GridUtil.dist(me, Vector2i(int(e["x"]), int(e["y"])))
			if d > 12:
				continue
			list.append({"e": e, "d": d, "age": int(state.seen_at.get(id, 0))})
		match sort_mode:
			"dist": list.sort_custom(func(a, b): return a["d"] < b["d"])
			"age": list.sort_custom(func(a, b): return a["age"] < b["age"])
			"hp": list.sort_custom(func(a, b): return int(a["e"]["hp"]) < int(b["e"]["hp"]))
			"name": list.sort_custom(func(a, b): return str(a["e"]["n"]) < str(b["e"]["n"]))
		return list

	func refresh() -> void:
		var list := entries()
		while rows.get_child_count() < mini(list.size(), 9):
			var row := BattleRow.new()
			row.tapped.connect(func(id): entry_tapped.emit(id))
			rows.add_child(row)
		for i in rows.get_child_count():
			var row: BattleRow = rows.get_child(i)
			if i >= list.size() or i >= 9:
				row.visible = false
				continue
			row.visible = true
			row.set_entry(list[i]["e"], int(list[i]["d"]), int(list[i]["e"]["id"]) == state.target_id)
		empty_label.visible = list.is_empty()
		# nothing to sort: the panel stays small; phones have no room for it (the list is short there)
		sort_btn.visible = not list.is_empty() and max_bottom <= 0.0
		more_label.visible = false
		reset_size()
		if max_bottom > 0.0:
			# phones: rows that would reach the USE button go, a "+N" says how many more
			var shown := mini(list.size(), 9)
			while shown > 1 and position.y + size.y > max_bottom:
				shown -= 1
				rows.get_child(shown).visible = false
				more_label.text = "+%d" % (list.size() - shown)
				more_label.visible = true
				reset_size()

## One Battle List entry: creature icon, name, distance and HP bar (drawn, tappable).
class BattleRow extends Control:
	signal tapped(id: int)
	var e: Dictionary = {}
	var dist := 0
	var selected := false
	func _init() -> void:
		custom_minimum_size = Vector2(0, 15)
		mouse_filter = Control.MOUSE_FILTER_STOP
	func set_entry(p_e: Dictionary, p_d: int, p_sel: bool) -> void:
		e = p_e; dist = p_d; selected = p_sel
		queue_redraw()
	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			tapped.emit(int(e.get("id", 0)))
			accept_event()
	func _draw() -> void:
		if e.is_empty():
			return
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.35, 0.08, 0.06, 0.8) if selected else Color(0.1, 0.09, 0.12, 0.7))
		draw_rect(r, Color(1, 0.35, 0.3) if selected else Color(0, 0, 0, 0.8), false, 1.0)
		var cat := {"p": "characters", "n": "npcs"}.get(str(e.get("k", "m")), "monsters")
		var tex := AssetRegistry.texture(cat, str(e.get("s", "")))
		draw_texture_rect_region(tex, Rect2(1, 1, 13, 13), UiKit.first_frame(tex))
		var f := ThemeDB.fallback_font
		draw_string(f, Vector2(16, 8), str(e.get("n", "")), HORIZONTAL_ALIGNMENT_LEFT, size.x - 30, UiKit.tsz_hud(7), Color(1, 1, 1))
		draw_string(f, Vector2(size.x - 14, 8), str(dist), HORIZONTAL_ALIGNMENT_RIGHT, 12, UiKit.tsz_hud(6), UiKit.C_MUTED)
		var hp := int(e.get("hp", 100))
		UiKit.draw_bar(self, Rect2(16, 10, size.x - 18, 4), hp / 100.0, Color(0.25, 0.8, 0.25) if hp > 50 else (Color(0.95, 0.7, 0.2) if hp > 25 else UiKit.C_HP))

## Party List (left side): name, vocation, level, HP/MP bars, distance, online,
## Shared XP eligibility. Tap a member for actions.
class PartyList extends VBoxContainer:
	signal member_tapped(member: Dictionary)
	var state: ClientState
	func _init(s: ClientState) -> void:
		state = s
		add_theme_constant_override("separation", 1)
		custom_minimum_size = Vector2(104, 0)
		state.changed.connect(func(w): if w == "party_list" or w == "party": refresh())
	func refresh() -> void:
		UiKit.clear(self)
		visible = state.party != null
		if state.party == null:
			return
		var st := str(state.party.get("shared_state", "OFF"))
		var hdr := UiKit.label("Party  XP:%s" % {"OFF": "off", "ENABLED_INACTIVE": "inactive", "ENABLED_ACTIVE": "ACTIVE"}.get(st, st), 7,
			UiKit.C_GOOD if st == "ENABLED_ACTIVE" else (UiKit.C_BAD if st == "ENABLED_INACTIVE" else UiKit.C_MUTED))
		add_child(hdr)
		for m in state.party_list:
			if str(m.get("name", "")).to_lower() == str(state.me.get("name", "")).to_lower():
				continue
			var row := MemberRow.new()
			row.m = m
			row.pressed_cb = func(): member_tapped.emit(m)
			add_child(row)

class MemberRow extends Control:
	var m := {}
	var pressed_cb: Callable
	func _init() -> void:
		custom_minimum_size = Vector2(104, 17)
		mouse_filter = Control.MOUSE_FILTER_STOP
	func _gui_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch and event.pressed:
			pressed_cb.call()
			accept_event()
	func _draw() -> void:
		var f := ThemeDB.fallback_font
		var online := bool(m.get("online", false))
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.05, 0.08, 0.65))
		var name_col := Color.WHITE if online else Color(0.55, 0.55, 0.55)
		var voc := str(m.get("voc", "")).substr(0, 3).to_upper()
		var dist := int(m.get("dist", -1))
		var dtxt := ("%dt" % dist) if dist >= 0 else "--"
		draw_string(f, Vector2(2, 7), "%s%s %s L%d %s" % ["★" if m.get("leader", false) else "", str(m.get("name", "")), voc, int(m.get("level", 0)), dtxt], HORIZONTAL_ALIGNMENT_LEFT, size.x - 10, UiKit.tsz_hud(6), name_col)
		draw_rect(Rect2(2, 10, 90, 2), Color(0, 0, 0, 0.8))
		draw_rect(Rect2(2, 10, 90 * int(m.get("hp", 0)) / 100.0, 2), UiKit.C_HP)
		draw_rect(Rect2(2, 13, 90, 2), Color(0, 0, 0, 0.8))
		draw_rect(Rect2(2, 13, 90 * int(m.get("mp", 0)) / 100.0, 2), UiKit.C_MP)
		var ok := bool(m.get("eligible", true))
		draw_circle(Vector2(size.x - 5, 12), 2.5, UiKit.C_GOOD if ok else UiKit.C_BAD)

## Chat log (last lines) + channel selector + input.
class ChatBox extends VBoxContainer:
	signal send_text(ch: String, text: String)
	signal compact_changed(collapsed: bool)
	var collapse_button: Button
	var log_collapsed := false
	var state: ClientState
	var log_label: RichTextLabel
	var input: LineEdit
	var ch_btn: Button
	var channel := "local"
	var expanded := false
	## PC layout: tabs over a tall log - "Chat" (players, spells) and "Server Log" (system
	## notices, loot), like the classic desktop clients. Mobile keeps the single short log.
	var tabs := false
	var tab := "chat"
	var tab_btns := {}
	var _seen := {"chat": 0, "log": 0}
	const LOG_CHANNELS := ["system", "loot"]
	const COLORS := {"system": "#e8d8a0", "local": "#ffffff", "party": "#80d0ff", "guild": "#c8a0ff", "loot": "#a0ffa0", "spell": "#ffcc66", "pm": "#ffb0d8", "help": "#ffe27a"}

	## Puts text in the input and focuses it (GM panel: "write this command").
	func prefill(t: String) -> void:
		input.text = t
		input.grab_focus()
		input.caret_column = t.length()

	func _init(s: ClientState) -> void:
		state = s
		add_theme_constant_override("separation", 1)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		log_label = RichTextLabel.new()
		log_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # players' words stay as typed
		log_label.bbcode_enabled = true
		log_label.scroll_following = true
		log_label.fit_content = false
		log_label.custom_minimum_size = Vector2(230, 34)
		log_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		log_label.add_theme_font_size_override("normal_font_size", UiKit.tsz(7))
		log_label.add_theme_stylebox_override("normal", UiKit.box(Color(0.03, 0.02, 0.05, 0.55), UiKit.C_FRAME_GOLD_DK, 1, 2, 3))
		add_child(log_label)
		var h := HBoxContainer.new()
		add_child(h)
		ch_btn = UiKit.button("Local", _toggle_channel, 34, 13)
		ch_btn.add_theme_font_size_override("font_size", UiKit.tsz(7))
		h.add_child(ch_btn)
		input = LineEdit.new()
		input.placeholder_text = "say... (@Name for a private message)"
		input.custom_minimum_size = Vector2(120, 13)
		input.add_theme_font_size_override("font_size", UiKit.tsz(7))
		input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		input.text_submitted.connect(_submit)
		input.max_length = 120
		h.add_child(input)
		var b := UiKit.button("Send", func(): _submit(input.text), 30, 13)
		b.add_theme_font_size_override("font_size", UiKit.tsz(7))
		h.add_child(b)
		state.chat.connect(func(_l): _render())
		_render()

	func enable_tabs() -> void:
		if tabs:
			return
		tabs = true
		var bar := HBoxContainer.new()
		bar.add_theme_constant_override("separation", 2)
		add_child(bar)
		move_child(bar, 0)
		for e in [["chat", "Chat"], ["log", "Server Log"]]:
			var id: String = e[0]
			var b := UiKit.button(e[1], func(): _set_tab(id), 84, 14)
			b.add_theme_font_size_override("font_size", UiKit.tsz(7))
			b.toggle_mode = true
			bar.add_child(b)
			tab_btns[id] = b
		collapse_button = UiKit.button("–", func():
			set_log_collapsed(not log_collapsed)
			compact_changed.emit(log_collapsed), 22, 18)
		bar.add_child(collapse_button)
		_set_tab("chat")

	func set_log_collapsed(collapsed: bool) -> void:
		log_collapsed = collapsed
		log_label.visible = not collapsed
		if collapse_button:
			collapse_button.text = "+" if collapsed else "–"
			collapse_button.tooltip_text = "Show chat history" if collapsed else "Hide chat history"
		_render()
		reset_size()

	func _set_tab(id: String) -> void:
		tab = id
		_render()

	func _in_tab(l: Dictionary, id: String) -> bool:
		var is_log: bool = str(l["ch"]) in LOG_CHANNELS
		return is_log if id == "log" else not is_log

	func _toggle_channel() -> void:
		# Local -> Help -> Party -> Guild -> Local (Help: every online player hears it)
		channel = {"local": "help", "help": "party", "party": "guild"}.get(channel, "local")
		ch_btn.text = channel.capitalize()

	func _submit(t: String) -> void:
		var text := t.strip_edges()
		if text != "":
			send_text.emit(channel, text)
		input.text = ""
		input.release_focus()

	func toggle_expand() -> void:
		expanded = not expanded
		log_label.custom_minimum_size.y = 110 if expanded else 34
		_render()
		reset_size()
		var vs := get_parent_area_size()
		position.y = vs.y - size.y - 3

	## Neutralizes BBCode typed by players.
	static func _esc(t: String) -> String:
		return t.replace("[", "[lb]")

	func _render() -> void:
		var lines: PackedStringArray = []
		var shown: Array = state.chat_log
		if tabs:
			shown = state.chat_log.filter(func(l): return _in_tab(l, tab))
			# unread marker on the other tab, current tab marked as the pressed one
			for id in tab_btns:
				var n := state.chat_log.filter(func(l): return _in_tab(l, id)).size()
				if id == tab and not log_collapsed:
					_seen[id] = n
				var b: Button = tab_btns[id]
				var label := "Chat" if id == "chat" else "Server Log"
				b.text = Lang.t(label) + (" *" if n > int(_seen[id]) else "")
				b.set_pressed_no_signal(id == tab)
				b.add_theme_color_override("font_pressed_color", UiKit.C_ACCENT)
				b.add_theme_color_override("font_color", UiKit.C_MUTED)
		var keep := 60 if tabs else (30 if expanded else 8)
		var start := maxi(0, shown.size() - keep)
		for i in range(start, shown.size()):
			var l: Dictionary = shown[i]
			var col: String = COLORS.get(str(l["ch"]), "#ffffff")
			var who := ("%s: " % l["from"]) if str(l["from"]) != "" else ""
			var tag: String = {"party": "[P] ", "guild": "[G] ", "pm": "[PM] ", "help": "[%s] " % Lang.t("Help")}.get(str(l["ch"]), "")
			var txt := str(l["text"])
			if str(l["from"]) == "":
				txt = Lang.t(txt)                  # game and server lines follow the language
			lines.append("[color=%s]%s%s%s[/color]" % [col, tag, _esc(who), _esc(txt)])
		if lines.is_empty() and tabs:
			# an empty tab says what it is for instead of leaving a blank band (UI audit 2026-10-21)
			var hint := "No messages yet. Type below to talk to the players near you." if tab == "chat" else "Loot, server notices and system messages appear here."
			lines.append("[color=#8a8378]%s[/color]" % _esc(Lang.t(hint)))
		log_label.text = "\n".join(lines)
