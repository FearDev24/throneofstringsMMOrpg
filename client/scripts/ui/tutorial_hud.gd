class_name TutorialHud
extends Control
## Guided-start overlay (docs/ONBOARDING.md, D-047), built on top of the HUD in both layouts:
##  - a card with the current tutorial step (what to do, how, on this layout) and Skip;
##  - gold corner brackets on the real control or map spot the step talks about, or a
##    compass arrow around the character when that spot is off screen;
##  - first-time tips (first level-up, death, rune, party invite, low health), each once.
## It only shows what the server says (ClientState.tutorial): the server checks every step
## against the real character, so nothing here can complete one.

const C_GOLD := Color("fbf236")
const C_DARK := Color(0.02, 0.015, 0.03, 0.9)
const TIP_SECONDS := 14.0
const FINISH_SECONDS := 20.0
const LOW_HP_PCT := 30

var gc: Node
var hud: GameHud
var state: ClientState
var card: PanelContainer
var card_step: Label
var card_title: Label
var card_text: Label
var skip_btn: Button
var tip_card: PanelContainer
var tip_title: Label
var tip_text: Label
var _pulse := 0.0
var _last_step := ""
var _skip_armed := 0.0
var _card_left := 0.0             # >0: the "you are ready" card is showing
var _tip := ""                    # tip on screen
var _tip_left := 0.0
var _tip_queue: Array = []
var _asked := {}                  # tips sent as read this session (before the server echoes)
var _marks: Array = []            # [{"rect", "world"}] drawn this frame

func setup(p_gc: Node) -> void:
	gc = p_gc
	hud = gc.hud
	state = gc.state
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	card = _panel()
	var head := HBoxContainer.new()
	card_step = UiKit.label("", 7, UiKit.C_MUTED)
	card_step.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skip_btn = UiKit.button("Skip", _on_skip, 34, 13)
	skip_btn.add_theme_font_size_override("font_size", UiKit.tsz(7))
	head.add_child(card_step)
	head.add_child(skip_btn)
	_box(card).add_child(head)
	card_title = _line(card, "", 9, UiKit.C_ACCENT)
	card_text = _line(card, "", 7, UiKit.C_TEXT)
	tip_card = _panel()
	tip_title = _line(tip_card, "", 9, UiKit.C_ACCENT)
	tip_text = _line(tip_card, "", 7, UiKit.C_TEXT)
	var ok := UiKit.button("Got it", close_tip, 44, 14)
	ok.size_flags_horizontal = Control.SIZE_SHRINK_END
	_box(tip_card).add_child(ok)
	tip_card.visible = false
	state.changed.connect(_on_changed)
	state.fx.connect(func(m: Dictionary):
		if str(m.get("type", "")) == "level_up" and int(m.get("dst", 0)) == state.player_id:
			show_tip("level_up"))
	state.died.connect(func(_m): show_tip("death"))
	state.party_invite.connect(func(_id, _n): show_tip("party_invite"))
	_last_step = str(state.tutorial.get("step", ""))
	_refresh()

func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	# a small inset so the first letters never sit under the frame's gold corner (UI audit 2026-10-22)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 5)
	m.add_theme_constant_override("margin_right", 3)
	m.add_theme_constant_override("margin_top", 1)
	p.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	m.add_child(v)
	add_child(p)
	return p

func _line(p: PanelContainer, t: String, size: int, col: Color) -> Label:
	var l := UiKit.label(t, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = _card_w() - 10
	_box(p).add_child(l)
	return l

func _card_w() -> float:
	return 250.0 if hud.pc else 170.0

## Tutorial on, and not finished: the card shows the current step.
func active() -> bool:
	return not state.tutorial.is_empty() and not bool(state.tutorial.get("done", true))

func current_entry() -> Dictionary:
	if active():
		return Onboarding.step(str(state.tutorial.get("step", "")))
	if _card_left > 0.0:
		return Onboarding.data().get("finish", {})
	return {}

func _on_changed(what: String) -> void:
	match what:
		"tutorial":
			var step := str(state.tutorial.get("step", ""))
			if step != _last_step and _last_step != "":
				var old := Onboarding.step(_last_step)
				if not old.is_empty():
					hud.notify("Done: %s" % str(old.get("title", "")))
				if step == Onboarding.DONE and not bool(state.tutorial.get("skipped", false)) and not old.is_empty():
					_card_left = FINISH_SECONDS
			_last_step = step
			_refresh()
		"inv":
			for st in state.inv.get("items", []):
				var d := GameData.get_instance().item(str(st.get("id", "")))
				if d and d.rune != "":
					show_tip("rune")
					break
		"self":
			var mx := int(state.me.get("max_hp", 0))
			var hp := int(state.me.get("hp", 0))
			if mx > 0 and hp > 0 and hp * 100 <= mx * LOW_HP_PCT:
				show_tip("low_hp")

func _refresh() -> void:
	var e := current_entry()
	card.visible = not e.is_empty()
	if e.is_empty():
		return
	if active():
		card_step.text = "Tutorial  %d / %d" % [int(state.tutorial.get("index", 0)) + 1, int(state.tutorial.get("count", 0))]
		skip_btn.visible = true
		skip_btn.text = "Skip"
		_skip_armed = 0.0
	else:
		card_step.text = "Tutorial complete"
		skip_btn.visible = true
		skip_btn.text = "Close"
	card_title.text = str(e.get("title", ""))
	card_text.text = Onboarding.text(e, hud.pc)
	card.reset_size()

## Skip asks once more before it tells the server (a stray tap must not end the tutorial).
func _on_skip() -> void:
	if not active():
		_card_left = 0.0
		_refresh()
		return
	if _skip_armed <= 0.0:
		_skip_armed = 3.0
		skip_btn.text = "Sure?"
		return
	gc.send({"t": Proto.C_TUTORIAL, "op": "skip"})

## Shows a first-time tip once per character (the server keeps the list of read tips).
func show_tip(id: String) -> void:
	if state.tutorial.is_empty() or Onboarding.tip(id).is_empty():
		return
	if (state.tutorial.get("tips", []) as Array).has(id) or _asked.has(id):
		return
	_asked[id] = true
	gc.send({"t": Proto.C_TUTORIAL, "op": "tip", "id": id})
	if _tip == "low_hp" and id == "death":
		_tip = ""                          # too late for a potion: the death tip replaces it
	if _tip != "":
		_tip_queue.append(id)
		return
	_open_tip(id)

func _open_tip(id: String) -> void:
	var t := Onboarding.tip(id)
	_tip = id
	_tip_left = TIP_SECONDS
	tip_title.text = str(t.get("title", ""))
	tip_text.text = str(t.get("text", ""))
	tip_card.visible = true
	tip_card.reset_size()

## "Got it" (or the tip's time ran out): the next queued tip, if any.
func close_tip() -> void:
	_tip = ""
	tip_card.visible = false
	if not _tip_queue.is_empty():
		_open_tip(str(_tip_queue.pop_front()))

func _place() -> void:
	# Mobile: left column under the vitals (the centre stays clear for the character).
	# PC: the top-left corner of the map frame. Both move below the party list when shown,
	# and to the other side when a window covers that spot (never over what it points at).
	var vs := hud.view_size()
	var wr := hud.world_rect()
	var cs := card.get_combined_minimum_size()
	var left := Vector2(4, 62)
	var right := Vector2(vs.x - cs.x - 4, 62)
	if hud.pc:
		left = wr.position + Vector2(4, 4)
		right = Vector2(wr.end.x - cs.x - 4, wr.position.y + 4)
	if hud.party_list.visible and hud.party_list.size.y > 4:
		left.y = maxf(left.y, hud.party_list.position.y + hud.party_list.size.y + 4)
	if not hud.pc and hud.battle_list.visible:
		right.y = maxf(right.y, hud.battle_list.position.y + hud.battle_list.size.y + 4)
	# every spot covered: the player is reading a window, the card waits behind it
	var at := Vector2(-1, -1)
	for cand in [left, right, Vector2((vs.x - cs.x) / 2, vs.y - cs.y - 60)]:
		if not _under_window(Rect2(cand, cs)):
			at = cand
			break
	card.modulate.a = 0.0 if at.x < 0 else 1.0
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE if at.x < 0 else Control.MOUSE_FILTER_STOP
	card.position = (left if at.x < 0 else at).round()
	# tips: top centre of the map, else a side that is free of windows and of the step card
	var ts := tip_card.get_combined_minimum_size()
	var step_r := Rect2(card.position, cs) if card.visible and card.modulate.a > 0.0 else Rect2()
	var top := Vector2(wr.position.x + (wr.size.x - ts.x) / 2, wr.position.y + (70.0 if hud.pc else 62.0))
	var tip_at := top
	for cand in [top, right, left, Vector2((vs.x - ts.x) / 2, vs.y - ts.y - 60)]:
		var r := Rect2(cand, ts)
		if not _under_window(r) and not r.intersects(step_r):
			tip_at = cand
			break
	tip_card.position = Vector2(clampf(tip_at.x, 0, vs.x - ts.x), tip_at.y).round()

func _process(delta: float) -> void:
	_pulse += delta
	if _skip_armed > 0.0:
		_skip_armed -= delta
		if _skip_armed <= 0.0 and active():
			skip_btn.text = "Skip"
	if _card_left > 0.0:
		_card_left -= delta
		if hud.windows.has("codex"):
			_card_left = 0.0             # it pointed at Help: done
		if _card_left <= 0.0:
			_refresh()
	if _tip != "":
		_tip_left -= delta
		if _tip_left <= 0.0:
			close_tip()
	_place()
	_marks.clear()
	var specs: Array = []
	if card.visible:
		specs.append_array(Onboarding.anchors(current_entry(), hud.pc))
		# the step's spot (the practice yard, the Herald's sanctuary): point at it until what
		# the step is about is in sight
		var goal := Onboarding.goal(current_entry()) if active() else {}
		if not goal.is_empty() and state.map_id == str(goal.get("map", "")):
			specs.append("~goal")
	if _tip != "":
		specs.append_array(Onboarding.anchors(Onboarding.tip(_tip), hud.pc))
	var have_world := false
	for spec in specs:
		if spec == "~goal":
			if not have_world and gc.world:
				var gt := Onboarding.goal(current_entry())
				var y := Vector2i(int(gt.get("x", 0)), int(gt.get("y", 0)))
				_marks.append({"rect": HintAnchors.tile_rect(hud, Vector2(y) * 16 + Vector2(8, 8)), "world": true})
			continue
		var r := HintAnchors.resolve(hud, str(spec))
		if not r.is_empty():
			_marks.append(r)
			have_world = have_world or bool(r["world"])
	queue_redraw()

## The map area in HUD coordinates (world spots outside it get a compass arrow).
func _map_area() -> Rect2:
	return hud.world_rect()

## A map spot hidden by a floating window (menu, NPC talk...) is not marked through it.
func _under_window(r: Rect2) -> bool:
	for w in hud.window_layer.get_children():
		if w is Control and w.visible and w.get_global_rect().intersects(r):
			return true
	return false

func _draw() -> void:
	var a := 0.6 + 0.4 * absf(sin(_pulse * 3.0))       # brightness only: nothing moves
	var area := _map_area().grow(-6)
	for m in _marks:
		var r: Rect2 = m["rect"]
		if bool(m["world"]):
			if not area.encloses(r):
				if not _under_window(HintAnchors.world_rect(hud, state.player_id).grow(40.0 * _k())):
					_compass(r.get_center(), a)
				continue
			if _under_window(r):
				continue
		_brackets(r.grow(3), a)
		_pointer(r, a)

## Marker scale: the PC interface runs at 1x on a big screen, so lines and arrows grow.
func _k() -> float:
	return 2.0 if hud.pc else 1.0

## Corner brackets around a spot: dark outline, gold line (the HUD frame colours).
func _brackets(r: Rect2, a: float) -> void:
	var k := _k()
	r = r.grow(k - 1.0)
	var n := clampf(minf(r.size.x, r.size.y) * 0.35, 4.0 * k, 10.0 * k)
	var col := Color(C_GOLD, a)
	for c in [[r.position, Vector2(1, 0), Vector2(0, 1)], [Vector2(r.end.x, r.position.y), Vector2(-1, 0), Vector2(0, 1)],
			[Vector2(r.position.x, r.end.y), Vector2(1, 0), Vector2(0, -1)], [r.end, Vector2(-1, 0), Vector2(0, -1)]]:
		var p: Vector2 = c[0]
		for w in [[C_DARK, 3.0 * k], [col, 1.0 * k]]:
			draw_line(p, p + c[1] * n, w[0], w[1])
			draw_line(p, p + c[2] * n, w[0], w[1])

## A small gold triangle above the spot (below it when the spot is at the top of the screen).
func _pointer(r: Rect2, a: float) -> void:
	var k := _k()
	var up := r.position.y > 18 * k
	var d := -1.0 if up else 1.0
	var tip := Vector2(r.get_center().x, r.position.y - 5 * k if up else r.end.y + 5 * k).round()
	var pts := PackedVector2Array([tip, tip + Vector2(-5, 7 * d) * k, tip + Vector2(5, 7 * d) * k])
	draw_colored_polygon(PackedVector2Array([tip + Vector2(0, -d) * k, tip + Vector2(-7, 8 * d) * k, tip + Vector2(7, 8 * d) * k]), C_DARK)
	draw_colored_polygon(pts, Color(C_GOLD, a))

## Off-screen target: a gold arrow on a ring around the character, pointing the way, with
## the distance in squares (the edges of the screen belong to the HUD's buttons).
func _compass(target: Vector2, a: float) -> void:
	var me := HintAnchors.world_rect(hud, state.player_id)
	if not me.has_area():
		return
	var z: float = gc.map_zoom if hud.pc else 1.0
	var c := me.get_center()
	var dir := (target - c).normalized()
	if dir == Vector2.ZERO:
		return
	var p := (c + dir * 30.0 * z).round()
	var side := dir.orthogonal()
	var k := z if hud.pc else 1.0
	draw_colored_polygon(PackedVector2Array([p + dir * 9 * k, p - dir * 5 * k + side * 8 * k, p - dir * 5 * k - side * 8 * k]), C_DARK)
	draw_colored_polygon(PackedVector2Array([p + dir * 7 * k, p - dir * 4 * k + side * 6 * k, p - dir * 4 * k - side * 6 * k]), Color(C_GOLD, a))
	var tiles := int(round(target.distance_to(c) / (16.0 * z)))
	if tiles > 0:
		var f := ThemeDB.fallback_font
		var fs := UiKit.tsz(7)
		var at := p + dir * 16 * k + Vector2(-30, 4)
		draw_string_outline(f, at, "%d sq" % tiles, HORIZONTAL_ALIGNMENT_CENTER, 60, fs, 3, C_DARK)
		draw_string(f, at, Lang.t("%d sq" % tiles), HORIZONTAL_ALIGNMENT_CENTER, 60, fs, Color(C_GOLD, a))

## The card's line column (inside its inset margin).
func _box(p: PanelContainer) -> VBoxContainer:
	return p.get_child(0).get_child(0)
