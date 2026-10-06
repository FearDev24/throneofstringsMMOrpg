class_name CodexWindow
extends GameWindow
## Help & Codex (Menu > Help & Codex, PC: Help button or G): controls for the HUD in use,
## the vocation's spells, runes, elements, the bestiary and charm points, and the tutorial.
## Texts live in resources/data/onboarding.json ("codex"); lists come from the game data,
## so new spells and runes show up here without code (docs/ONBOARDING.md).

const TABS := [["controls", "Controls"], ["spells", "Spells"], ["runes", "Runes"],
	["elements", "Elements"], ["bestiary", "Bestiary"], ["tutorial", "Tutorial"]]

var tab := "controls"
var show_pc := false               # controls tab: which layout's controls are listed

func _init(p_gc: Node) -> void:
	super(p_gc, "Help & Codex", Vector2(310, 250) if UiKit.text_boost == 0 else Vector2(440, 400), "codex")
	show_pc = gc.pc_layout
	refresh()

func on_state_changed(w: String) -> void:
	if (w == "tutorial" and tab == "tutorial") or (w == "bestiary" and tab in ["bestiary", "elements"]) \
			or (w == "self" and tab == "spells"):
		refresh()

func refresh() -> void:
	UiKit.clear(body)
	var bar := HFlowContainer.new()
	bar.add_theme_constant_override("h_separation", 2)
	bar.add_theme_constant_override("v_separation", 2)
	bar.custom_minimum_size.x = custom_minimum_size.x - 20
	for t in TABS:
		var id: String = t[0]
		var b := UiKit.button(t[1], func(): tab = id; refresh(), 0, 14)
		b.add_theme_font_size_override("font_size", UiKit.tsz(7))
		if id == tab:
			b.add_theme_color_override("font_color", UiKit.C_ACCENT)
			b.add_theme_color_override("font_hover_color", UiKit.C_ACCENT)
		bar.add_child(b)
	body.add_child(bar)
	match tab:
		"controls": _controls()
		"spells": _spells()
		"runes": _runes()
		"elements": _elements()
		"bestiary": _bestiary()
		"tutorial": _tutorial()

func _head(t: String) -> void:
	text(t, 9, UiKit.C_ACCENT)

func _pairs(rows: Array) -> void:
	for r in rows:
		var k := UiKit.label(str(r[0]), 7, UiKit.C_ACCENT)
		k.custom_minimum_size.x = 92 if UiKit.text_boost == 0 else 140
		var v := UiKit.label(str(r[1]), 7)
		v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.custom_minimum_size.x = custom_minimum_size.x - k.custom_minimum_size.x - 26
		row([k, v])

func _controls() -> void:
	var cx := Onboarding.codex()
	_head("PC controls" if show_pc else "Touch controls")
	_pairs(cx.get("controls_pc" if show_pc else "controls_mobile", []))
	var other := "touch" if show_pc else "PC"
	row([UiKit.button("Show %s controls" % other, func(): show_pc = not show_pc; refresh(), 0, 14)])
	text("The HUD layout is your choice: Menu > HUD switches between Mobile and PC.", 7, UiKit.C_MUTED)

func _spells() -> void:
	var gd := GameData.get_instance()
	var voc: Defs.VocationDefinition = gd.vocations.get(str(state().me.get("voc", "")))
	if voc == null:
		return
	var lvl := int(state().me.get("level", 1))
	_head("%s spells" % voc.name)
	text("Cast a spell from a hotkey slot, or say its words in chat. Spells cost mana and share a short cooldown with their group.", 7, UiKit.C_MUTED)
	for sid in voc.spells:
		var s: Defs.SpellDefinition = gd.spells[sid]
		var ok := lvl >= s.level_req
		var ic := UiKit.icon(AssetRegistry.texture("skills", s.id), 16)     # 1x: sharp
		ic.modulate = Color.WHITE if ok else Color(0.5, 0.5, 0.5)
		var nl := UiKit.label("%s  \"%s\"" % [s.name, s.words], 8, UiKit.C_TEXT if ok else UiKit.C_MUTED)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row([ic, nl, UiKit.label("Lv %d" % s.level_req, 7, UiKit.C_GOOD if ok else UiKit.C_MUTED)])
		text("      %s · %d mana" % [Windows.SpellbookWindow.describe(s), s.mana], 7, UiKit.C_MUTED)

func _runes() -> void:
	var gd := GameData.get_instance()
	_head("Runes")
	text(str(Onboarding.codex().get("runes", "")), 7)
	var runes: Array = gd.items.values().filter(func(it): return it.rune != "")
	runes.sort_custom(func(a, b): return a.level_req < b.level_req or (a.level_req == b.level_req and a.name < b.name))
	for it in runes:
		var sd: Defs.SpellDefinition = gd.spells.get(it.rune)
		var nl := UiKit.label(it.name, 8)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row([ItemSlot.new({"id": it.id, "count": 1}, "codex"), nl, UiKit.label("Lv %d" % it.level_req, 7, UiKit.C_MUTED)])
		if sd:
			text("      %s" % _rune_use(sd), 7, UiKit.C_MUTED)

static func _rune_use(sd: Defs.SpellDefinition) -> String:
	var el := "" if sd.element in ["", "physical"] else " (%s)" % sd.element
	match sd.type:
		"circle", "cross": return "area blast on your target%s" % el
		"bomb": return "field of %s on the target's tiles" % sd.element
		"wall": return "wall of %s on a tile" % sd.element
		"paralyze": return "slows your target"
		"barrier": return "blocks a tile for a while"
	return sd.type

func _elements() -> void:
	_head("Elements")
	text("Every attack has an element. Creatures take more damage from what they are weak to and less from what they resist. The Bestiary shows it once you know a creature well.", 7, UiKit.C_MUTED)
	var weak := _known_weaknesses()
	for e in Onboarding.codex().get("elements", []):
		var el := str(e[0])
		var col: Color = WorldView.DAMAGE_COLORS.get(el, UiKit.C_TEXT)
		var name := UiKit.label(el.capitalize(), 8, col)
		name.custom_minimum_size.x = 60 if UiKit.text_boost == 0 else 90
		var d := UiKit.label(str(e[1]), 7)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size.x = custom_minimum_size.x - name.custom_minimum_size.x - 26
		row([name, d])
		if weak.has(el):
			text("      Weak to it: " + ", ".join(weak[el]), 7, UiKit.C_GOOD)

## Weaknesses of the creatures the player already studied (bestiary stage 2+): the codex
## never tells more than the Bestiary does.
func _known_weaknesses() -> Dictionary:
	var out := {}
	var gd := GameData.get_instance()
	for e in state().bestiary.get("entries", []):
		if int(e.get("stage", 0)) < 2:
			continue
		var md: Defs.MonsterDefinition = gd.monsters.get(str(e["id"]))
		if md == null:
			continue
		for el in md.resistances:
			if float(md.resistances[el]) < 0.0:
				if not out.has(el):
					out[el] = []
				out[el].append(md.name)
	return out

func _bestiary() -> void:
	_head("Bestiary")
	text(str(Onboarding.codex().get("bestiary", "")), 7)
	row([UiKit.button("Open the Bestiary", func(): gc.hud.open_window("bestiary"), 0, 16)])
	_head("Charm points")
	text(str(Onboarding.codex().get("charms", "")), 7)
	if not state().bestiary.is_empty():
		text("You have %d charm points." % int(state().bestiary.get("charm_points", 0)), 8, UiKit.C_ACCENT)

func _tutorial() -> void:
	var t: Dictionary = state().tutorial
	_head("Tutorial")
	if t.is_empty():
		text("Loading...", 7, UiKit.C_MUTED)
		return
	if bool(t.get("done", false)):
		text("Skipped." if bool(t.get("skipped", false)) else "Completed. Well done!", 8, UiKit.C_GOOD)
	else:
		var st := Onboarding.step(str(t.get("step", "")))
		text("Step %d of %d: %s" % [int(t.get("index", 0)) + 1, int(t.get("count", 0)), str(st.get("title", ""))], 8)
		text(Onboarding.text(st, gc.pc_layout), 7, UiKit.C_MUTED)
	for s in Onboarding.steps():
		var i := Onboarding.index_of(str(s["id"]))
		var done := bool(t.get("done", false)) or i < int(t.get("index", 0))
		text(("✓ " if done else "·  ") + str(s["title"]), 7, UiKit.C_GOOD if done else UiKit.C_MUTED)
	var acts: Array = [UiKit.button("Replay tutorial", func(): send({"t": Proto.C_TUTORIAL, "op": "restart"}), 0, 16)]
	if not bool(t.get("done", false)):
		acts.append(UiKit.button("Skip tutorial", func(): send({"t": Proto.C_TUTORIAL, "op": "skip"}), 0, 16))
	row(acts)
	text("First-time tips read: %d of %d." % [(t.get("tips", []) as Array).size(), Onboarding.tip_ids().size()], 7, UiKit.C_MUTED)
