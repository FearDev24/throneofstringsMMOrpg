class_name OutfitWindow
extends GameWindow
## Set Outfit (docs/OUTFITS.md, D-071), like the classic client: a walking preview, arrows to
## go through the outfits, the two addons, the primary / secondary colours, then Apply. Outfits
## and addons not owned yet are listed with the quest (and who gives it) that earns them.
## The server checks everything; the window only shows and asks.

var sel := ""                       # outfit being looked at
var addons := 0                     # addons ticked (bit 1, bit 2)
var picks := [0, 0]                 # primary / secondary colour (0 = the outfit's own)
var _preview: TextureRect
var _frame := 0
var _timer: Timer

func _init(p_gc: Node) -> void:
	super(p_gc, "Outfit", Vector2(330, 330) if UiKit.text_boost == 0 else Vector2(430, 470), "outfit")
	send({"t": Proto.C_OUTFIT_GET})
	_timer = Timer.new()
	_timer.wait_time = 0.18
	_timer.autostart = true
	_timer.timeout.connect(_tick)
	add_child(_timer)
	refresh()

func on_state_changed(w: String) -> void:
	if w == "outfits":
		var lk: Dictionary = state().outfits.get("look", {})
		if sel == "" or not _owned().has(sel):
			sel = str(lk.get("o", ""))
			addons = int(lk.get("a", 0))
			picks = (lk.get("c", [0, 0]) as Array).duplicate()
		refresh()

func _owned() -> Dictionary:
	return state().outfits.get("owned", {})

func _all() -> Array:
	return GameData.get_instance().outfits_cfg.get("outfits", [])

## Quest name and who gives it, for something not owned yet.
func _how(qid: String) -> String:
	var q: Defs.QuestDefinition = GameData.get_instance().quests.get(qid)
	if q == null:
		return ""
	var n: Defs.NpcDefinition = GameData.get_instance().npcs.get(q.giver)
	return Lang.t("Quest: %s (%s)" % [q.name, n.name if n else q.giver])

func refresh() -> void:
	UiKit.clear(body)
	if state().outfits.is_empty():
		text("Loading...", 8, UiKit.C_MUTED)
		return
	var owned := _owned()
	var list: Array = _all().filter(func(o): return owned.has(str(o["id"])))
	if list.is_empty():
		return
	var ids: Array = list.map(func(o): return str(o["id"]))
	if not ids.has(sel):                    # first look: what is worn now
		var lk: Dictionary = state().outfits.get("look", {})
		sel = str(lk.get("o", ""))
		addons = int(lk.get("a", 0))
		picks = (lk.get("c", [0, 0]) as Array).duplicate()
		if not ids.has(sel):
			sel = ids[0]
	var o := OutfitLook.outfit(sel)
	addons &= int(owned.get(sel, 0))
	# preview + arrows + name
	_preview = TextureRect.new()
	_preview.custom_minimum_size = Vector2(64, 64) if UiKit.text_boost == 0 else Vector2(96, 96)
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_preview.material = OutfitLook.material(sel, picks)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UiKit.box(Color(0.16, 0.22, 0.13), UiKit.C_FRAME_GOLD_DK, 1, 2, 3))
	box.add_child(_preview)
	var i := ids.find(sel)
	var name_l := UiKit.label(str(o.get("name", sel)), 10, UiKit.C_ACCENT)
	name_l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED     # an outfit's name is official
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.custom_minimum_size.x = 120
	var prev := UiKit.button("<", func(): _go(ids, i - 1), 22, 18)
	var next := UiKit.button(">", func(): _go(ids, i + 1), 22, 18)
	var head := UiKit.hbox([prev, UiKit.vbox([box, name_l]), next])
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(head)
	text("%d / %d outfits" % [ids.size(), _all().size()], 7, UiKit.C_MUTED)
	_show_frame()
	# addons
	var ads: Array = o.get("addons", [])
	for k in ads.size():
		var bit := 1 << k
		var have := (int(owned.get(sel, 0)) & bit) != 0
		var cb := CheckBox.new()
		cb.text = "Addon %d: %s" % [k + 1, str(ads[k].get("name", ""))]
		cb.disabled = not have
		cb.button_pressed = (addons & bit) != 0
		cb.add_theme_font_size_override("font_size", UiKit.tsz(8))
		cb.toggled.connect(func(on: bool): addons = (addons | bit) if on else (addons & ~bit); _show_frame())
		var parts: Array = [cb]
		if not have:
			parts.append(UiKit.label(_how(str(ads[k].get("quest", ""))), 7, UiKit.C_MUTED))
		row(parts)
	# colours
	var dye: Dictionary = o.get("dye", {})
	for pi in 2:
		var part: String = ["primary", "secondary"][pi]
		if (dye.get(part, []) as Array).is_empty():
			continue
		text("Primary colour" if pi == 0 else "Secondary colour", 8, UiKit.C_TEXT)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 2)
		body.add_child(h)
		var cols := OutfitLook.colors()
		for ci in cols.size() + 1:
			var c := ci
			var sw := Button.new()
			sw.custom_minimum_size = Vector2(14, 14) if UiKit.text_boost == 0 else Vector2(20, 20)
			var col := Color(str(cols[ci - 1]["shades"][1])) if ci > 0 else Color(str(dye[part][0]))
			sw.add_theme_stylebox_override("normal", UiKit.box(col, UiKit.C_ACCENT if int(picks[pi]) == ci else Color(0, 0, 0), 2 if int(picks[pi]) == ci else 1, 0, 0))
			sw.add_theme_stylebox_override("hover", UiKit.box(col.lightened(0.15), UiKit.C_ACCENT, 1, 0, 0))
			sw.tooltip_text = Lang.t("Original") if ci == 0 else Lang.t(str(cols[ci - 1]["name"]))
			var idx := pi
			sw.pressed.connect(func(): picks[idx] = c; refresh())
			h.add_child(sw)
	row([UiKit.button("Apply", func(): send({"t": Proto.C_OUTFIT_SET, "o": sel, "a": addons, "c": picks}), 80, 18),
		UiKit.button("Close", close, 60, 18)])
	# the ones still to earn
	# a "hidden" outfit (not released yet, outfits.json) is never advertised
	var locked: Array = _all().filter(func(x): return not owned.has(str(x["id"])) and not bool(x.get("hidden", false)))
	if not locked.is_empty():
		text("To earn", 8, UiKit.C_ACCENT)
		for x in locked:
			var l := UiKit.label("%s  ·  %s" % [str(x.get("name", "")), _how(str(x.get("quest", "")))], 7, UiKit.C_MUTED)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			body.add_child(l)

func _go(ids: Array, i: int) -> void:
	sel = ids[posmod(i, ids.size())]
	addons = int(_owned().get(sel, 0))
	refresh()

## The preview walks in place: idle, step, idle, step.
func _tick() -> void:
	_frame = (_frame + 1) % 4
	_show_frame()

func _show_frame() -> void:
	if _preview == null or not is_instance_valid(_preview):
		return
	var tex := AssetRegistry.texture("characters", OutfitLook.sheet(sel, addons))
	var n := maxi(1, tex.get_width() / maxi(1, tex.get_height()))
	var f: int = [0, 1, 0, 2][_frame] if n >= 3 else 0
	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = Rect2(f * tex.get_height(), 0, tex.get_height(), tex.get_height())
	_preview.texture = at
