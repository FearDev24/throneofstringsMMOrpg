class_name PetsWindow
extends GameWindow
## Pets (D-094): the collection, battle-pass pets first, then the bestiary miniatures. The
## owned ones can be called (one follows the character); the missing ones are dimmed and say
## how they are earned. The server checks every choice.

const C_ON := Color(1.0, 0.82, 0.35)

func _init(p_gc: Node) -> void:
	super(p_gc, "Pets", Vector2(330, 300) if UiKit.text_boost == 0 else Vector2(440, 400), "pets")
	send({"t": Proto.C_PET_GET})
	refresh()

func on_state_changed(w: String) -> void:
	if w == "pets":
		refresh()

func refresh() -> void:
	UiKit.clear(body)
	var d: Dictionary = state().pets
	if d.is_empty():
		text("Loading...", 8, UiKit.C_MUTED)
		return
	var owned: Array = d.get("owned", [])
	var on := str(d.get("equipped", ""))
	var on_name := _name(PetCatalog.get_def(on)) if on != "" else Lang.t("none")
	var away := UiKit.button("Send away", func(): send({"t": Proto.C_PET_SET, "id": ""}), 80, 18)
	away.disabled = on == ""
	row([UiKit.label("Following you: %s" % on_name, 8, C_ON if on != "" else UiKit.C_MUTED), away])
	text("A pet only follows you: it never fights and never blocks the way.", 7, UiKit.C_MUTED)
	for src in ["pass", "miniature"]:
		var mine := 0
		var list: Array = PetCatalog.all().filter(func(p): return str(p["source"]) == src)
		for p in list:
			if owned.has(str(p["id"])):
				mine += 1
		text(("Battle pass pets (%d / %d)" if src == "pass" else "Bestiary miniatures (%d / %d)") % [mine, list.size()], 8, UiKit.C_ACCENT)
		text("From pet tokens of the battle pass. Unused tokens can be sold on the market or traded." if src == "pass"
			else "Complete a creature's bestiary to earn its miniature.", 6, UiKit.C_MUTED)
		var g := GridContainer.new()
		g.columns = 7
		g.add_theme_constant_override("h_separation", 3)
		g.add_theme_constant_override("v_separation", 3)
		body.add_child(g)
		for p in list:
			g.add_child(_cell(p, owned.has(str(p["id"])), str(p["id"]) == on))

func _cell(p: Dictionary, have: bool, worn: bool) -> Control:
	var id := str(p["id"])
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(38, 38)
	b.icon = UiKit.frame_tex(str(p["cat"]), str(p["sprite"]))
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_stylebox_override("normal", UiKit.box(Color(0.1, 0.08, 0.12, 0.9), C_ON if worn else (UiKit.C_BORDER if have else UiKit.C_SLOT_DARK), 2 if worn else 1, 3, 2))
	b.tooltip_text = _name(p) if have else Lang.tf("%s (not unlocked)", _name(p))
	b.name = "Pet_" + id
	if have:
		b.pressed.connect(func(): send({"t": Proto.C_PET_SET, "id": "" if worn else id}))
	else:
		# not earned yet: still recognisable (UI audit 2026-10-21), greyed, with a small padlock
		b.disabled = true
		b.self_modulate = Color(0.62, 0.62, 0.68, 0.9)
		var lock := LockBadge.new()
		lock.position = Vector2(26, 26)
		b.add_child(lock)
	return b

## A tiny gold padlock drawn in the corner of a locked cell.
class LockBadge extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(10, 10)
		size = Vector2(10, 10)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var dark := Color(0.05, 0.04, 0.06, 0.95)
		var gold := Color(0.9, 0.72, 0.36)
		draw_rect(Rect2(1, 4, 8, 6), dark)
		draw_rect(Rect2(2, 5, 6, 4), gold)
		draw_arc(Vector2(5, 4), 2.5, PI, TAU, 8, dark, 2.5)
		draw_arc(Vector2(5, 4), 2.5, PI, TAU, 8, gold, 1.2)
		draw_rect(Rect2(4.5, 6, 1, 2), dark)

## A pet's name in the player's language (a miniature is named after its creature).
static func _name(p: Dictionary) -> String:
	if str(p.get("source", "")) == "miniature":
		var m = GameData.get_instance().monsters.get(str(p.get("monster", "")))
		return Lang.tf("Miniature %s", Lang.t(m.name) if m else "?")
	return Lang.t(str(p.get("name", "")))
