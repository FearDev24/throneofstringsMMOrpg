class_name TicketWindow
extends GameWindow
## Ideas & tickets (docs/TICKETS.md): the player writes a suggestion, a complaint or a bug
## report; the server checks and stores it. The editor is built once (a refresh never wipes
## what is being typed); refresh() only redraws the list of the player's own tickets.

const KINDS := [["suggestion", "Suggestion"], ["complaint", "Complaint"], ["bug", "Bug"]]
const C_NOTE := Color(1.0, 0.82, 0.35)

var kind := "suggestion"
var kind_btns := {}
var editor: TextEdit
var counter: Label
var send_btn: Button
var mine_box: VBoxContainer
var _sent_count := -1          # own tickets last shown: a new one clears the editor

func _init(p_gc: Node) -> void:
	super(p_gc, "Ideas & Tickets", Vector2(300, 330) if UiKit.text_boost == 0 else Vector2(400, 430), "ticket")
	auto_height = true                   # as tall as its content, no empty panel (UI audit 2026-10-21)
	# the note every player reads when the window opens
	var note := PanelContainer.new()
	note.add_theme_stylebox_override("panel", UiKit.box(Color(0.16, 0.12, 0.05, 0.95), C_NOTE, 1, 3, 4))
	var nl := UiKit.label("Your opinion shapes Strings! Every suggestion and complaint is read and "
		+ "considered when we plan the next updates.", 8, C_NOTE)
	nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nl.custom_minimum_size.x = custom_minimum_size.x - 30
	note.add_child(nl)
	body.add_child(note)
	var kinds := HBoxContainer.new()
	kinds.add_theme_constant_override("separation", 3)
	for k in KINDS:
		var id: String = k[0]
		var b := UiKit.button(k[1], func(): _pick(id), 80, 18)
		b.toggle_mode = true
		kind_btns[id] = b
		kinds.add_child(b)
	body.add_child(kinds)
	editor = TextEdit.new()
	editor.placeholder_text = "Describe your idea, the problem or what happened..."
	editor.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	editor.custom_minimum_size = Vector2(custom_minimum_size.x - 20, 90 if UiKit.text_boost == 0 else 120)
	editor.add_theme_font_size_override("font_size", UiKit.tsz(8))
	editor.text_changed.connect(_on_text)
	body.add_child(editor)
	counter = UiKit.label("", 7, UiKit.C_MUTED)
	counter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	send_btn = UiKit.button("Send ticket", _send, 100, 20)
	row([counter, send_btn])
	body.add_child(UiKit.label("Your tickets", 9, UiKit.C_ACCENT))
	mine_box = VBoxContainer.new()
	mine_box.add_theme_constant_override("separation", 2)
	body.add_child(mine_box)
	_pick("suggestion")
	_on_text()
	send({"t": Proto.C_TICKET_GET})
	refresh()

## Gold button with a slow glow: the Ideas entry in the PC menu grid and the mobile Menu.
static func highlight(b: Button) -> void:
	var gold := Color(0.95, 0.72, 0.3)
	b.add_theme_stylebox_override("normal", UiKit.box(Color(0.42, 0.28, 0.08), gold, 1, 2, 2))
	b.add_theme_stylebox_override("hover", UiKit.box(Color(0.55, 0.37, 0.1), Color(1, 0.88, 0.5), 1, 2, 2))
	b.add_theme_stylebox_override("pressed", UiKit.box(Color(0.32, 0.21, 0.06), gold, 1, 2, 2))
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, Color(1, 0.95, 0.75))
	b.tooltip_text = "Send suggestions and complaints to the developer"
	if b.is_inside_tree():
		_glow(b)
	else:
		b.tree_entered.connect(_glow.bind(b), CONNECT_ONE_SHOT)     # tweens need the tree

static func _glow(b: Button) -> void:
	var tw := b.create_tween().set_loops()
	tw.tween_property(b, "self_modulate", Color(1.25, 1.2, 1.0), 0.9).set_trans(Tween.TRANS_SINE)
	tw.tween_property(b, "self_modulate", Color.WHITE, 0.9).set_trans(Tween.TRANS_SINE)

func on_state_changed(w: String) -> void:
	if w == "ticket":
		refresh()

func _pick(id: String) -> void:
	kind = id
	for k in kind_btns:
		kind_btns[k].set_pressed_no_signal(k == id)
		kind_btns[k].modulate = Color.WHITE if k == id else Color(0.75, 0.75, 0.75)

func _limits() -> Vector2i:
	var t: Dictionary = state().ticket
	return Vector2i(int(t.get("min", 10)), int(t.get("max", 600)))

func _on_text() -> void:
	var lim := _limits()
	if editor.text.length() > lim.y:
		editor.text = editor.text.left(lim.y)
		editor.set_caret_column(editor.get_line(editor.get_line_count() - 1).length())
		editor.set_caret_line(editor.get_line_count() - 1)
	var n := editor.text.strip_edges().length()
	counter.text = "%d / %d" % [editor.text.length(), lim.y]
	counter.add_theme_color_override("font_color", UiKit.C_MUTED if n >= lim.x or n == 0 else UiKit.C_BAD)
	send_btn.disabled = n < lim.x

func _send() -> void:
	if editor.text.strip_edges().length() < _limits().x:
		return
	send({"t": Proto.C_TICKET_SEND, "kind": kind, "text": editor.text})

func refresh() -> void:
	call_deferred("fit_to_content")      # a new tab or new data: fit again
	UiKit.clear(mine_box)
	var t: Dictionary = state().ticket
	if t.is_empty():
		mine_box.add_child(UiKit.label("Loading...", 7, UiKit.C_MUTED))
		return
	var mine: Array = t.get("mine", [])
	if _sent_count >= 0 and mine.size() > _sent_count:
		editor.text = ""                 # the server took the new ticket
		_on_text()
	_sent_count = mine.size()
	if mine.is_empty():
		mine_box.add_child(UiKit.label("None yet. Send the first one!", 7, UiKit.C_MUTED))
	for e in mine:
		var name := "Suggestion"
		for k in KINDS:
			if k[0] == str(e.get("kind", "")):
				name = k[1]
		var when := Time.get_date_string_from_unix_time(int(e.get("at", 0)))
		var resolved := str(e.get("status", "")) == "resolved"
		var status := ("✓ " + Lang.t("Resolved")) if resolved else Lang.t("received")
		var head := UiKit.label("%s · %s · %s" % [Lang.t(name), when, status], 7, UiKit.C_GOOD if resolved else UiKit.C_MUTED)
		head.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		mine_box.add_child(head)
		var body_text := str(e.get("text", "")).replace("\n", " ")
		var l := UiKit.label(body_text.left(140) + ("..." if body_text.length() > 140 else ""), 7, UiKit.C_TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = custom_minimum_size.x - 30
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED     # the player's own words
		mine_box.add_child(l)
		var note := str(e.get("note", ""))
		if resolved and note != "":
			# the team's reply (written by the developer, shown as is)
			var r := UiKit.label("%s %s" % [Lang.t("Reply from the team:"), note], 7, C_NOTE)
			r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			r.custom_minimum_size.x = custom_minimum_size.x - 30
			r.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			mine_box.add_child(r)
