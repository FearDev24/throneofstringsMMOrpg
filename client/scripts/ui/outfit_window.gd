class_name OutfitWindow
extends GameWindow
## Set Outfit (docs/OUTFITS.md, D-071) and Cosmetics (D-092,
## docs/STRINGS_COSMETIC_SELECTION_SYSTEM.md), two tabs of one window.
##
## Outfits: a walking preview, arrows to go through the outfits, the two addons, the primary /
## secondary colours, then Apply. Outfits and addons not owned yet are listed with the quest
## (and who gives it) that earns them.
## Cosmetics: an aura, wings or a spirit manifestation, chosen independently of the outfit
## (changing one never changes the other). Pick one from the list (or None) and the live preview
## shows it on the outfit worn now, animated, turning, with and without it, at the game's size or
## enlarged; nothing reaches the server until Confirm.
## The server checks everything; the window only shows and asks.

var tab := "outfits"                # outfits | cosmetics
var sel := ""                       # outfit being looked at
var addons := 0                     # addons ticked (bit 1, bit 2)
var picks := [0, 0]                 # primary / secondary colour (0 = the outfit's own)
var _preview: TextureRect
var _frame := 0
var _timer: Timer
# cosmetics tab
var csel := "-"                     # cosmetic being looked at ("" = None, "-" = not chosen yet)
var cfilter := "all"                # all | aura | wings | spirit | other
var _stage: CosmeticPreview

func _init(p_gc: Node) -> void:
	super(p_gc, "Outfit", Vector2(340, 400) if UiKit.text_boost == 0 else Vector2(450, 540), "outfit")
	send({"t": Proto.C_OUTFIT_GET})
	send({"t": Proto.C_COSMETIC_GET})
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
	elif w == "cosmetics":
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
	_preview = null
	_stage = null
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	for t in [["outfits", "Outfits"], ["cosmetics", "Cosmetics"]]:
		var key: String = t[0]
		var b := UiKit.button(t[1], func(): tab = key; refresh(), 110, 20)
		b.name = "Tab_" + key
		if key == tab:
			b.disabled = true
			b.add_theme_color_override("font_disabled_color", UiKit.C_ACCENT)
		tabs.add_child(b)
	body.add_child(tabs)
	if tab == "cosmetics":
		_refresh_cosmetics()
	else:
		_refresh_outfits()

# ------------------------------------------------------------------------------ outfits

func _refresh_outfits() -> void:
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

# ------------------------------------------------------------------------------ cosmetics

func _cos_owned() -> Array:
	return state().cosmetics.get("owned", [])

func _cos_equipped() -> String:
	return str(state().cosmetics.get("equipped", ""))

func _cos_state(d: Dictionary) -> String:
	var id := str(d["id"])
	if id == _cos_equipped():
		return "Equipped"
	return "Unlocked" if _cos_owned().has(id) else "Locked"

func _refresh_cosmetics() -> void:
	if state().cosmetics.is_empty():
		text("Loading...", 8, UiKit.C_MUTED)
		return
	var eq := _cos_equipped()
	if csel == "-":
		csel = eq
	var shown: Array = CosmeticCatalog.all().filter(func(d): return not bool(d.get("hidden", false)) or _cos_owned().has(str(d["id"])))
	if csel != "" and not shown.any(func(d): return str(d["id"]) == csel):
		csel = eq
	# the live preview on the outfit worn now
	var lk: Dictionary = state().outfits.get("look", {})
	_stage = CosmeticPreview.new()
	_stage.name = "CosmeticPreview"
	_stage.setup(str(lk.get("o", "")), int(lk.get("a", 0)), lk.get("c", [0, 0]), CosmeticCatalog.get_def(csel))
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UiKit.box(Color(0.16, 0.22, 0.13), UiKit.C_FRAME_GOLD_DK, 1, 2, 3))
	box.add_child(_stage)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_child(box)
	body.add_child(hb)
	var cur: Dictionary = CosmeticCatalog.get_def(csel)
	var title := UiKit.label(str(cur.get("name", "None")) if csel != "" else "None", 10, UiKit.C_ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(title)
	if not cur.is_empty():
		var sub := UiKit.label("%s  ·  %s" % [Lang.t(CosmeticCatalog.category_name(str(cur["category"]))),
			Lang.t("Every 10 s, out of combat" if cur["behavior"] == "periodic_out_of_combat" else "Always on")], 7, UiKit.C_MUTED)
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(sub)
	# preview controls: turn, with / without, size
	var ctl := HBoxContainer.new()
	ctl.alignment = BoxContainer.ALIGNMENT_CENTER
	ctl.add_theme_constant_override("separation", 3)
	var tl := UiKit.button("<", func(): _stage.turn(-1), 22, 18)
	tl.name = "Turn_prev"
	ctl.add_child(tl)
	var tr := UiKit.button(">", func(): _stage.turn(1), 22, 18)
	tr.name = "Turn_next"
	ctl.add_child(tr)
	var with_b := UiKit.button("Without", func(): pass, 70, 18)
	with_b.name = "WithToggle"
	with_b.pressed.connect(func():
		_stage.with_fx = not _stage.with_fx
		with_b.text = Lang.t("Without") if _stage.with_fx else Lang.t("With"))
	ctl.add_child(with_b)
	var big_b := UiKit.button("Enlarged", func(): pass, 76, 18)
	big_b.name = "SizeToggle"
	big_b.pressed.connect(func():
		_stage.set_zoom(_stage.big_zoom() if _stage.zoom == 2 else 2)
		big_b.text = Lang.t("Real size") if _stage.zoom != 2 else Lang.t("Enlarged"))
	ctl.add_child(big_b)
	body.add_child(ctl)
	# confirm / cancel: the server hears of it only now
	var can_confirm := csel != eq and (csel == "" or _cos_owned().has(csel))
	var ok := UiKit.button("Confirm", func(): send({"t": Proto.C_COSMETIC_SET, "id": csel}), 80, 18)
	ok.name = "Confirm"
	ok.disabled = not can_confirm
	var cancel := UiKit.button("Cancel", func(): csel = eq; refresh(), 70, 18)
	cancel.name = "Cancel"
	cancel.disabled = csel == eq
	var cr := row([ok, cancel])
	cr.alignment = BoxContainer.ALIGNMENT_CENTER
	if csel != eq:
		text("Preview only: confirm to wear it." if can_confirm else "Locked: it cannot be worn yet.", 7, UiKit.C_MUTED)
	# categories
	var cats := HFlowContainer.new()
	cats.add_theme_constant_override("h_separation", 3)
	for c in [["all", "All"], ["aura", "Auras"], ["wings", "Wings"], ["spirit", "Spirits"], ["other", "Other"]]:
		var key: String = c[0]
		var b := UiKit.button(c[1], func(): cfilter = key; refresh(), 0, 18)
		if key == cfilter:
			b.disabled = true
			b.add_theme_color_override("font_disabled_color", UiKit.C_ACCENT)
		cats.add_child(b)
	body.add_child(cats)
	# the list: None first, then each cosmetic of the category
	_cos_row({}, eq)
	var list: Array = shown.filter(func(d): return cfilter == "all" or str(d["category"]) == cfilter)
	for d in list:
		_cos_row(d, eq)
	if shown.is_empty():
		var e1 := UiKit.label("No cosmetics available yet.", 8, UiKit.C_TEXT)
		e1.name = "EmptyState"
		body.add_child(e1)
		var e2 := UiKit.label("Auras, wings and spirit manifestations will appear here when they are released. Your outfit is not affected.", 7, UiKit.C_MUTED)
		e2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(e2)
	elif list.is_empty():
		text("Nothing in this category yet.", 7, UiKit.C_MUTED)

func _cos_row(d: Dictionary, eq: String) -> void:
	var id := str(d.get("id", ""))
	var b := Button.new()
	b.name = "Cos_" + (id if id != "" else "none")
	b.toggle_mode = true
	b.button_pressed = id == csel
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 30 if UiKit.text_boost == 0 else 40)
	b.pressed.connect(func(): csel = id; refresh())
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.add_theme_constant_override("separation", 6)
	var thumb := TextureRect.new()
	thumb.custom_minimum_size = Vector2(26, 26) if UiKit.text_boost == 0 else Vector2(36, 36)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not d.is_empty():
		thumb.texture = CosmeticPreview.thumbnail(d)
	h.add_child(thumb)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 0)
	var n := UiKit.label(str(d.get("name", "None")) if id != "" else "None", 8, UiKit.C_TEXT)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(n)
	var info := ""
	if id == "":
		info = Lang.t("Equipped") if eq == "" else Lang.t("No effect")
	else:
		var st := _cos_state(d)
		info = "%s  ·  %s" % [Lang.t(CosmeticCatalog.category_name(str(d["category"]))), Lang.t(st)]
		if st == "Locked" and str(d.get("how", "")) != "":
			info += "  ·  " + Lang.t(str(d["how"]))
	var il := UiKit.label(info, 7, UiKit.C_ACCENT if (id == eq) else UiKit.C_MUTED)
	il.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(il)
	h.add_child(v)
	b.add_child(h)
	body.add_child(b)


## The live preview: the outfit worn now (its sheet and colours) with the chosen cosmetic in its
## three layers, animated like in the game (a periodic manifestation replays with a short gap
## here: in the game it waits 10 s and only out of combat), in four facings, at the game's 2x or
## enlarged 4x, with or without the effect.
class CosmeticPreview extends Control:
	var outfit := ""
	var addons := 0
	var picks: Array = [0, 0]
	var def := {}
	var dir_i := 0
	const DIRS := ["s", "e", "w", "n"]
	var zoom := 2
	var with_fx := true
	var _t := 0.0
	var _back: TextureRect
	var _body: TextureRect
	var _front: TextureRect
	var _box := Vector2(96, 104)

	static func thumbnail(d: Dictionary) -> Texture2D:
		var key := "back" if (d.get("layers", []) as Array).has("back") else "main"
		var t := CosmeticFx.texture(d, "" if key == "main" else "_" + key)
		if t == null:
			return null
		var ph: Dictionary = d.get("phases", {})
		var f := 0
		if ph.has("action"):
			f = int((int(ph["action"][0]) + int(ph["action"][1])) / 2)
		elif ph.has("loop"):
			f = int(ph["loop"][0]) + 2
		var at := AtlasTexture.new()
		at.atlas = t
		at.region = Rect2(f * int(d["w"]), 0, int(d["w"]), int(d["h"]))
		return at

	func setup(p_outfit: String, p_addons: int, p_picks: Array, p_def: Dictionary) -> void:
		outfit = p_outfit
		addons = p_addons
		picks = p_picks
		def = p_def
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		clip_contents = true
		for n in ["back", "body", "front"]:
			var r := TextureRect.new()
			r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			r.stretch_mode = TextureRect.STRETCH_SCALE
			r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			r.name = n
			add_child(r)
		_back = get_node("back")
		_body = get_node("body")
		_front = get_node("front")
		_body.material = OutfitLook.material(outfit, picks)
		_box = Vector2(maxf(48.0, float(def.get("w", 32))), maxf(40.0, float(def.get("h", 32))))
		set_zoom(2)

	## 2 = the game's own size; "enlarged" = the largest whole step that fits the window
	## (whole steps keep the pixels square)
	func big_zoom() -> int:
		return 4 if _box.x * 4.0 <= 300.0 else 3

	func set_zoom(z: int) -> void:
		zoom = z
		custom_minimum_size = _box * float(zoom) + Vector2(8, 8)
		_render()

	func turn(step: int) -> void:
		dir_i = posmod(dir_i + step, 4)
		_render()

	func _process(delta: float) -> void:
		_t += delta
		_render()

	func _render() -> void:
		if _body == null:
			return
		var s := float(zoom)
		var dir: String = DIRS[dir_i]
		var feet := Vector2(size.x / 2.0, size.y - 6.0)
		# body: the facing's sheet, idle frame (walk step every other half second)
		var sheet := OutfitLook.sheet(outfit, addons)
		var suf := "_s" if dir == "s" else ("_n" if dir == "n" else "")
		var id := sheet + suf if suf != "" and AssetRegistry.exists("characters", sheet + suf) else sheet
		var tex := AssetRegistry.texture("characters", id)
		var fh := tex.get_height()
		var f: int = [0, 1, 0, 2][int(_t / 0.25) % 4] if tex.get_width() >= fh * 3 else 0
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(f * fh, 0, fh, fh)
		_body.texture = at
		_body.flip_h = dir == "w"
		_body.size = Vector2(fh, fh) * s
		_body.position = feet - Vector2(fh * s / 2.0, fh * s)
		_back.visible = false
		_front.visible = false
		if def.is_empty() or not with_fx:
			return
		var n := int(def["frames"])
		var ms := float(def["frame_ms"]) / 1000.0
		var fr := 0
		if def["behavior"] == "periodic_out_of_combat":
			var cyc := n * ms + 0.8                       # here a short gap; in the game 10 s out of combat
			var lt := fmod(_t, cyc)
			if lt >= n * ms:
				return
			fr = int(lt / ms)
		else:
			var ph: Dictionary = def.get("phases", {})
			var k := int(_t / ms)
			if ph.has("loop") and ph.has("enter"):
				var en: Array = ph["enter"]
				var lp: Array = ph["loop"]
				fr = k if k <= int(en[1]) else int(lp[0]) + (k - int(en[1]) - 1) % (int(lp[1]) - int(lp[0]) + 1)
			else:
				fr = k % n
		var W := float(def["w"])
		var H := float(def["h"])
		var ax := float(def["anchor"][0])
		var ay := float(def["anchor"][1])
		var flip: bool = dir == "w" and def["facing"] in ["wings", "mirror"]
		if flip:
			ax = W - ax
		var top := feet + Vector2(-ax, -ay - 1) * s
		var layers: Array = def["layers"]
		var back_key := "main"
		var front_key := ""
		var vmap: Dictionary = def.get("views", {})
		if not vmap.is_empty():                       # per-facing sheets, as CosmeticFx draws them
			var vv: Dictionary = vmap.get("e" if dir in ["e", "w"] else dir, {})
			back_key = str(vv.get("back", ""))
			front_key = str(vv.get("front", ""))
		elif def["category"] == "wings" and def["facing"] == "wings":
			if dir == "n":
				back_key = ""
				front_key = "main"
			elif dir in ["e", "w"]:
				back_key = "side"
		elif layers.has("back"):
			back_key = "back"
			front_key = "front" if layers.has("front") else ""
			if dir == "n":
				back_key = front_key
				front_key = "back"
		for pair in [[_back, back_key], [_front, front_key]]:
			var r: TextureRect = pair[0]
			var key: String = pair[1]
			if key == "":
				continue
			var t := CosmeticFx.texture(def, "" if key == "main" else "_" + key)
			if t == null:
				continue
			var a := AtlasTexture.new()
			a.atlas = t
			a.region = Rect2(fr * W, 0, W, H)
			r.texture = a
			r.flip_h = flip
			r.size = Vector2(W, H) * s
			r.position = top
			r.visible = true
