class_name GameHud
extends Control
## In-game HUD, laid out for landscape phones (keeps the screen center clear):
##  top-left vitals + party list, top-center target, top-right minimap/menu/battle list,
##  bottom-left joystick, bottom-center chat, bottom-right attack/skills/potions/loot/use.

var gc: Node
var state: ClientState
var vitals: HudWidgets.Vitals
var target_frame: HudWidgets.TargetFrame
var minimap: HudWidgets.Minimap
var training_bar: HudWidgets.TrainingBar
var battle_list: HudPanels.BattleList
var party_list: HudPanels.PartyList
var chat: HudPanels.ChatBox
var joystick: Fe4rJoystick
var btn_attack: TouchButton
var btn_stop: TouchButton
var btn_mode: TouchButton
var btn_hp: TouchButton
var btn_mp: TouchButton
var btn_loot: TouchButton
var btn_use: TouchButton
var btn_menu: TouchButton
var btn_bl: TouchButton
var spell_btns: Array = []
var spell_ids: Array = []          # spell id per bar slot ("" = empty slot)
var _bar_sig := ""                 # name|voc|level the bar was built for
var _assign_spell := ""            # spell waiting for a slot tap (from the Spellbook)
const SPELL_SLOTS := 6
const SPELLBAR_CFG := "user://spellbar.cfg"
var windows := {}
var world_drop: WorldDrop        # catches items dragged out of a window onto the map
var window_layer: Control
var debug_label: Label
var vignette: HudWidgets.DangerVignette
var fade: ColorRect
var toast: Label
var _toast_left := 0.0
var _cd_end := {}          # cooldown key -> ms (client clock)
var _kb_dir := 0
var _joy_dir := 0
var _sent_dir := 0
var _held: Array[int] = []
var _ctx: Dictionary = {}

func setup(p_gc: Node) -> void:
	gc = p_gc
	state = gc.state
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette = HudWidgets.DangerVignette.new(state); add_child(vignette)
	vitals = HudWidgets.Vitals.new(state); add_child(vitals)
	party_list = HudPanels.PartyList.new(state); add_child(party_list)
	party_list.member_tapped.connect(_on_member_tapped)
	target_frame = HudWidgets.TargetFrame.new(state); add_child(target_frame)
	training_bar = HudWidgets.TrainingBar.new(state); add_child(training_bar)
	minimap = HudWidgets.Minimap.new(state); add_child(minimap)
	battle_list = HudPanels.BattleList.new(state); add_child(battle_list)
	battle_list.entry_tapped.connect(_on_entity_chosen)
	chat = HudPanels.ChatBox.new(state); add_child(chat)
	chat.send_text.connect(func(ch, t): gc.send({"t": Proto.C_CHAT, "ch": ch, "text": t}))
	joystick = Fe4rJoystick.new(); add_child(joystick)
	joystick.dir_changed.connect(func(d): _joy_dir = d; _push_dir())
	btn_menu = _tb("", 22, false, func(): toggle_window("menu"))
	btn_bl = _tb("", 22, false, func(): battle_list.visible = not battle_list.visible)
	btn_menu.icon = AssetRegistry.texture("ui", "icon_menu")
	btn_bl.icon = AssetRegistry.texture("ui", "icon_list")
	for b in [btn_menu, btn_bl]:
		b.custom_minimum_size = Vector2(24, 22)
		b.size = b.custom_minimum_size
	btn_attack = _tb("", 46, true, target_next)
	btn_attack.tint = Color(1, 0.35, 0.3)
	btn_attack.icon = AssetRegistry.texture("ui", "icon_attack")
	btn_stop = _tb("", 22, true, func(): gc.send({"t": Proto.C_TARGET, "id": 0}); gc.send({"t": Proto.C_FOLLOW, "id": 0}))
	btn_stop.icon = AssetRegistry.texture("ui", "icon_stop")
	btn_stop.tint = Color(0.8, 0.3, 0.3)
	btn_mode = _tb("CHASE", 26, true, _toggle_mode)
	btn_mode.icon = AssetRegistry.texture("ui", "icon_chase")
	btn_hp = _tb("", 26, true, func(): _potion("hp"))
	btn_hp.tint = UiKit.C_HP
	btn_hp.icon = AssetRegistry.texture("ui", "icon_potion_hp")
	btn_mp = _tb("", 26, true, func(): _potion("mp"))
	btn_mp.tint = UiKit.C_MP
	btn_mp.icon = AssetRegistry.texture("ui", "icon_potion_mp")
	btn_loot = _tb("", 26, true, func(): gc.send({"t": Proto.C_QUICK_LOOT}))
	btn_loot.tint = Color(0.5, 1, 0.5)
	btn_loot.icon = AssetRegistry.texture("ui", "icon_loot")
	btn_use = _tb("USE", 26, true, _use_context)
	btn_use.tint = Color(0.6, 0.85, 1)
	btn_use.icon = AssetRegistry.texture("ui", "icon_use")
	for i in SPELL_SLOTS:
		var b := _tb("", 30, true, _cast.bind(i))
		b.tint = Color(0.75, 0.6, 1)
		spell_btns.append(b)
	world_drop = WorldDrop.new()
	world_drop.hud = self
	world_drop.set_anchors_preset(Control.PRESET_FULL_RECT)
	world_drop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(world_drop)
	window_layer = Control.new()
	window_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	window_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(window_layer)
	toast = UiKit.label("", 8, Color(1, 0.95, 0.8))
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	toast.add_theme_constant_override("outline_size", 3)
	add_child(toast)
	debug_label = UiKit.label("", 7, Color(0.7, 1, 0.7))
	debug_label.visible = false
	debug_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	debug_label.add_theme_constant_override("outline_size", 2)
	add_child(debug_label)
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(fade)
	state.changed.connect(_on_state_changed)
	state.notice.connect(func(t, k): notify(t, k))
	state.party_invite.connect(func(_id, n): notify("%s invited you to a party (Menu > Party)." % n); open_window("party"))
	state.died.connect(func(m): _show_message("You are dead", ["Killed by %s." % m.get("killer", "?"), "Experience lost: %d" % int(m.get("xp_lost", 0)), "You wake up in the temple."]))
	state.offline_report.connect(_on_offline_report)
	resized.connect(_layout)
	get_viewport().size_changed.connect(_layout)
	_refresh_spells()
	_layout()
	call_deferred("_layout")

func _tb(label: String, sz: int, is_round: bool, cb: Callable) -> TouchButton:
	var b := TouchButton.new(label, sz, is_round)
	b.pressed.connect(cb)
	add_child(b)
	return b

func _layout() -> void:
	var vs := get_viewport_rect().size
	var W := vs.x
	var H := vs.y
	vitals.position = Vector2(4, 4)
	party_list.position = Vector2(4, 62)
	target_frame.position = Vector2(W / 2 - 62, 4)
	training_bar.position = Vector2(W / 2 - 70, 28)
	toast.position = Vector2(W / 2 - 150, 48)
	toast.size = Vector2(300, 12)
	minimap.position = Vector2(W - 76, 4)
	btn_menu.position = Vector2(W - 102, 4)
	btn_bl.position = Vector2(W - 102, 30)
	battle_list.position = Vector2(W - 116, 62)
	joystick.position = Vector2(6, H - joystick.custom_minimum_size.y - 6)
	var chat_w := clampf(W - joystick.custom_minimum_size.x - 12 - 170, 160, 260)
	chat.log_label.custom_minimum_size.x = chat_w
	chat.input.custom_minimum_size.x = chat_w - 70
	chat.reset_size()
	chat.position = Vector2(joystick.custom_minimum_size.x + 12, H - chat.size.y - 3)
	# action cluster (bottom-right)
	btn_attack.position = Vector2(W - 52, H - 52)
	btn_stop.position = Vector2(W - 26, H - 76)
	btn_mode.position = Vector2(W - 84, H - 30)
	var sp := [Vector2(W - 86, H - 64), Vector2(W - 78, H - 98), Vector2(W - 44, H - 108), Vector2(W - 118, H - 50),
		Vector2(W - 112, H - 120), Vector2(W - 146, H - 96)]
	for i in SPELL_SLOTS:
		spell_btns[i].position = sp[i]
	btn_hp.position = Vector2(W - 150, H - 30)
	btn_mp.position = Vector2(W - 120, H - 20)
	btn_loot.position = Vector2(W - 150, H - 62)
	btn_use.position = Vector2(W - 28, H - 138)
	debug_label.position = Vector2(W / 2 - 60, 60)
	for w in windows.values():
		_center(w)

func _center(w: Control) -> void:
	w.reset_size()
	var vs := get_viewport_rect().size
	if w is GameWindow and w.user_moved:
		w.position = w.position.clamp(Vector2.ZERO, (vs - w.size).max(Vector2.ZERO))
		return
	w.position = ((vs - w.size) / 2).round()
	if w is GameWindow and w.dock == "left":
		w.position.x = 4
	elif w is GameWindow and w.dock == "right":
		w.position.x = vs.x - w.size.x - 4
	w.position.y = maxf(2.0, w.position.y)

# ---- windows ---------------------------------------------------------------------
func open_window(id: String, arg = null) -> void:
	if windows.has(id):
		windows[id].refresh()
		return
	var w: GameWindow
	match id:
		"menu": w = Windows.MenuWindow.new(gc)
		"inventory": w = Windows.InventoryWindow.new(gc)
		"character": w = Windows.CharacterWindow.new(gc)
		"quests": w = Windows.QuestWindow.new(gc)
		"analyzer": w = Windows.AnalyzerWindow.new(gc)
		"npc": w = Windows.NpcWindow.new(gc)
		"corpse": w = Windows.CorpseWindow.new(gc)
		"storage": w = Windows.StorageWindow.new(gc)
		"party": w = Windows.PartyWindow.new(gc)
		"training": w = Windows.TrainingWindow.new(gc, int(arg))
		"offline": w = Windows.OfflineTrainingWindow.new(gc, int(arg))
		"player_actions": w = Windows.PlayerActionsWindow.new(gc, arg)
		"spellbook": w = Windows.SpellbookWindow.new(gc)
		_: return
	if id != "menu" and windows.has("menu"):
		close_window(windows["menu"])
	windows[id] = w
	window_layer.add_child(w)
	_center(w)
	call_deferred("_center", w)

func toggle_window(id: String) -> void:
	if windows.has(id):
		close_window(windows[id])
	else:
		open_window(id)

func close_window(w: GameWindow) -> void:
	for k in windows.keys():
		if windows[k] == w:
			windows.erase(k)
	if w.window_id == "storage":
		state.storage = {}
	if w.window_id == "corpse":
		state.corpse = {}
	w.queue_free()

func close_all_windows() -> void:
	for w in windows.values().duplicate():
		close_window(w)

func _show_message(title: String, lines: Array) -> void:
	var w := Windows.MessageWindow.new(gc, title, lines, "msg_%d" % Time.get_ticks_msec())
	windows[w.window_id] = w
	window_layer.add_child(w)
	_center(w)
	call_deferred("_center", w)

func notify(text: String, kind := "info") -> void:
	toast.text = text
	toast.add_theme_color_override("font_color", UiKit.C_BAD if kind == "error" else Color(1, 0.95, 0.8))
	_toast_left = 3.0

func toggle_debug() -> void:
	debug_label.visible = not debug_label.visible

func _on_offline_report(r: Dictionary) -> void:
	var lines: Array = []
	if r.has("training"):
		var t: Dictionary = r["training"]
		if t.get("too_short", false):
			lines.append("Offline training: you were away only %d min (minimum 10)." % int(t.get("elapsed_min", 0)))
		else:
			lines.append("Offline training (%s): %d minutes trained." % [str(t["skill"]).capitalize(), int(t.get("trained_min", 0))])
			for sid in t.get("levels", {}):
				lines.append("  %s: %d -> %d" % [str(sid).capitalize(), int(t["levels"][sid][0]), int(t["levels"][sid][1])])
			lines.append("  Progress to next level: %d%%" % int(t.get("pct", 0)))
		lines.append("Offline training left: %d:%02d" % [int(t.get("counter_left", 0)) / 60, int(t.get("counter_left", 0)) % 60])
	if r.has("stamina_gained"):
		lines.append("Stamina regenerated: %d min." % int(r["stamina_gained"]))
	if not lines.is_empty():
		_show_message("Welcome back", lines)

func _on_state_changed(what: String) -> void:
	match what:
		"self":
			_refresh_spells()
			var cds: Dictionary = state.me.get("cooldowns", {})
			var now := Time.get_ticks_msec()
			_cd_end.clear()
			for k in cds:
				_cd_end[k] = now + int(cds[k])
			var fm := str(state.me.get("fight_mode", "chase"))
			btn_mode.text = fm.to_upper()
			btn_mode.icon = AssetRegistry.texture("ui", "icon_chase" if fm == "chase" else "icon_stand")
			btn_mode.active = str(state.me.get("fight_mode", "")) == "chase"
			btn_mode.queue_redraw()
		"npc":
			if not state.npc.is_empty():
				open_window("npc")
		"corpse":
			if not state.corpse.is_empty():
				open_window("corpse")
		"storage":
			if not state.storage.is_empty():
				open_window("storage")
		"map":
			if windows.has("npc"): close_window(windows["npc"])
			fade.color.a = 1.0
			create_tween().tween_property(fade, "color:a", 0.0, 0.4)
		"inv":
			btn_hp.badge = str(state.item_count("health_potion") + state.item_count("strong_health_potion"))
			btn_mp.badge = str(state.item_count("mana_potion") + state.item_count("strong_mana_potion"))
			btn_hp.queue_redraw()
			btn_mp.queue_redraw()
	for w in windows.values():
		w.on_state_changed(what)

# ---- spell bar ----------------------------------------------------------------------
## The bar is a client preference saved per character. Without a saved layout it shows
## the best spells for the current level (updated on level up).
func _refresh_spells(force := false) -> void:
	var voc: Defs.VocationDefinition = GameData.get_instance().vocations.get(str(state.me.get("voc", "")))
	var sig := "%s|%s|%d" % [_bar_key(), state.me.get("voc", ""), int(state.me.get("level", 1))]
	if sig == _bar_sig and not force:
		return
	_bar_sig = sig
	var ids: Array = []
	if voc:
		var saved := _load_bar()
		if saved.is_empty():
			ids = default_bar(voc, int(state.me.get("level", 1)))
		else:
			for sid in saved:
				ids.append(sid if voc.spells.has(sid) else "")
	ids.resize(SPELL_SLOTS)
	for i in SPELL_SLOTS:
		if ids[i] == null: ids[i] = ""
	spell_ids = ids
	for i in SPELL_SLOTS:
		var b: TouchButton = spell_btns[i]
		b.visible = voc != null
		if ids[i] != "":
			var sd: Defs.SpellDefinition = GameData.get_instance().spells[ids[i]]
			b.text = ""                     # the icon alone identifies the spell
			b.icon = AssetRegistry.texture("skills", sd.id)
			b.tint = Color(0.75, 0.6, 1)
			b.empty = false
		else:
			b.text = "+"
			b.icon = null
			b.tint = Color(0.45, 0.45, 0.5)
			b.empty = true
		b.queue_redraw()

## Best kit for a level: newest attacks, newest heals, newest support.
static func default_bar(voc: Defs.VocationDefinition, level: int) -> Array:
	var gd := GameData.get_instance()
	var heals: Array = []
	var attacks: Array = []
	var support: Array = []
	for sid in voc.spells:
		var s: Defs.SpellDefinition = gd.spells[sid]
		if s.level_req > level:
			continue
		if s.group == "heal": heals.push_front(sid)
		elif s.group == "attack": attacks.push_front(sid)
		else: support.push_front(sid)
	var out: Array = []
	out.append_array(attacks.slice(0, 3))
	out.append_array(heals.slice(0, 2))
	out.append_array(support.slice(0, 1))
	for rest in [attacks.slice(3), heals.slice(2), support.slice(1)]:
		for sid in rest:
			if out.size() < SPELL_SLOTS: out.append(sid)
	return out.slice(0, SPELL_SLOTS)

func _bar_key() -> String:
	return str(state.me.get("name", "")).to_lower()

func _load_bar() -> Array:
	var cf := ConfigFile.new()
	if cf.load(SPELLBAR_CFG) != OK or not cf.has_section_key("bars", _bar_key()):
		return []
	var v = cf.get_value("bars", _bar_key(), [])
	return v if v is Array else []

func _save_bar(ids) -> void:
	var cf := ConfigFile.new()
	cf.load(SPELLBAR_CFG)
	if ids == null:
		if cf.has_section_key("bars", _bar_key()): cf.erase_section_key("bars", _bar_key())
	else:
		cf.set_value("bars", _bar_key(), ids)
	cf.save(SPELLBAR_CFG)
	_refresh_spells(true)

## Spellbook "SET": the next tap on a bar slot receives this spell.
func begin_assign(spell_id: String) -> void:
	_assign_spell = spell_id
	var sd: Defs.SpellDefinition = GameData.get_instance().spells.get(spell_id)
	notify("Tap a spell slot to place %s." % (sd.name if sd else spell_id))

func reset_bar() -> void:
	_save_bar(null)
	notify("Spell bar reset to the recommended spells.")

# ---- actions ------------------------------------------------------------------------
func _cast(i: int) -> void:
	if i >= spell_ids.size():
		return
	if _assign_spell != "":
		var ids := spell_ids.duplicate()
		var had := ids.find(_assign_spell)
		if had >= 0: ids[had] = ids[i]   # swap when the spell was already on the bar
		ids[i] = _assign_spell
		_assign_spell = ""
		_save_bar(ids)
		return
	if spell_ids[i] == "":
		open_window("spellbook")
		return
	var sd: Defs.SpellDefinition = GameData.get_instance().spells[spell_ids[i]]
	var target := 0
	if sd.needs_enemy_target():
		target = state.target_id
		if target == 0:
			target_next()
			target = state.target_id
	elif sd.type == "target_heal":
		target = state.friendly_target_id
	gc.send({"t": Proto.C_CAST, "spell": sd.id, "target": target})

func _potion(kind: String) -> void:
	var lvl := int(state.me.get("level", 1))
	var ids := ["strong_health_potion", "health_potion"] if kind == "hp" else ["strong_mana_potion", "mana_potion"]
	for id in ids:
		var d := GameData.get_instance().item(id)
		if state.item_count(id) > 0 and lvl >= d.level_req:
			gc.send({"t": Proto.C_USE_ITEM, "item": id})
			return
	notify("No %s potions." % ("health" if kind == "hp" else "mana"), "error")

func _toggle_mode() -> void:
	var m := "stand" if str(state.me.get("fight_mode", "chase")) == "chase" else "chase"
	gc.send({"t": Proto.C_FIGHT_MODE, "mode": m})

func _monsters_by_distance() -> Array:
	var me := state.my_tile()
	var list: Array = []
	for e in state.entities.values():
		if str(e.get("k", "")) == "m":
			var d := GridUtil.dist(me, Vector2i(int(e["x"]), int(e["y"])))
			if d <= 10:
				list.append([d, int(e["id"])])
	list.sort_custom(func(a, b): return a[0] < b[0])
	return list

## Target nearest monster, or cycle to the next one.
func target_next() -> void:
	var list := _monsters_by_distance()
	if list.is_empty():
		notify("No monsters nearby.")
		return
	var idx := -1
	for i in list.size():
		if list[i][1] == state.target_id:
			idx = i
	var pick: int = list[(idx + 1) % list.size()][1]
	gc.send({"t": Proto.C_TARGET, "id": pick})

func target_prev() -> void:
	var list := _monsters_by_distance()
	if list.is_empty():
		return
	var idx := 0
	for i in list.size():
		if list[i][1] == state.target_id:
			idx = i
	gc.send({"t": Proto.C_TARGET, "id": list[(idx - 1 + list.size()) % list.size()][1]})

func _on_entity_chosen(id: int) -> void:
	var e: Dictionary = state.entities.get(id, {})
	if e.is_empty():
		return
	_interact(e)

func _on_member_tapped(m: Dictionary) -> void:
	var id := int(m.get("id", 0))
	if id != 0 and state.entities.has(id):
		open_window("player_actions", state.entities[id])
	else:
		open_window("party")

var _pending: Dictionary = {}     # entity we are walking to before interacting

func _reach(k: String) -> int:
	return 3 if k == "n" else 1

func on_tile_tapped(t: Vector2i) -> void:
	var views: Array = gc.world.entities_near(t, 1)
	var best: EntityView = null
	for pri in ["m", "n", "o", "c", "p"]:
		for v in views:
			if v.kind == pri and v.id != state.player_id:
				best = v
				break
		if best:
			break
	if best:
		_interact(best.data)
	else:
		_pending = {}
		gc.send({"t": Proto.C_WALK_TO, "x": t.x, "y": t.y, "r": 0})

func _interact(e: Dictionary) -> void:
	var k := str(e.get("k", ""))
	if k in ["n", "o", "c"]:
		var tile := Vector2i(int(e["x"]), int(e["y"]))
		if GridUtil.dist(state.my_tile(), tile) > _reach(k):
			_pending = e
			gc.send({"t": Proto.C_WALK_TO, "x": tile.x, "y": tile.y, "r": _reach(k)})
			return
	_pending = {}
	_do_interact(e)

func _do_interact(e: Dictionary) -> void:
	var id := int(e["id"])
	match str(e.get("k", "")):
		"m":
			gc.send({"t": Proto.C_TARGET, "id": id})
		"n":
			gc.send({"t": Proto.C_NPC_TALK, "npc": id, "topic": ""})
		"c":
			gc.send({"t": Proto.C_CORPSE_OPEN, "id": id})
		"o":
			match str(e.get("obj", "")):
				"depot": gc.send({"t": Proto.C_STORAGE_OPEN, "obj": id})
				"training_dummy": open_window("training", id)
				"training_statue": open_window("offline", id)
		"p":
			if id != state.player_id:
				open_window("player_actions", e)

## Contextual USE button: nearest interactable (NPC ≤3 tiles, objects/corpses ≤1).
func _find_context() -> Dictionary:
	var me := state.my_tile()
	var best := {}
	var best_d := 99
	for e in state.entities.values():
		var k := str(e.get("k", ""))
		var d := GridUtil.dist(me, Vector2i(int(e["x"]), int(e["y"])))
		var limit := 3 if k == "n" else 1
		if k in ["n", "o", "c"] and d <= limit and d < best_d:
			if k == "c" and e.get("empty", false):
				continue
			best = e
			best_d = d
	return best

func _use_context() -> void:
	if _ctx.is_empty():
		notify("Nothing to use here.")
		return
	_interact(_ctx)

# ---- per-frame ------------------------------------------------------------------------
var _acc := 0.0
func _process(delta: float) -> void:
	_acc += delta
	# The map only accepts drops while an item is being dragged (never steals taps).
	var dragging := get_viewport().gui_is_dragging()
	world_drop.mouse_filter = Control.MOUSE_FILTER_STOP if dragging else Control.MOUSE_FILTER_IGNORE
	if _toast_left > 0.0:
		_toast_left -= delta
		toast.modulate.a = clampf(_toast_left, 0.0, 1.0)
	var now := Time.get_ticks_msec()
	for i in spell_ids.size():
		if spell_ids[i] == "":
			spell_btns[i].set_cooldown(0.0)
			spell_btns[i].disabled = false
			continue
		var sd: Defs.SpellDefinition = GameData.get_instance().spells[spell_ids[i]]
		var left := maxi(int(_cd_end.get(sd.id, 0)) - now, int(_cd_end.get("g:" + sd.group, 0)) - now)
		spell_btns[i].set_cooldown(float(maxi(0, left)) / maxf(1.0, float(sd.cooldown_ms)))
		spell_btns[i].disabled = int(state.me.get("mana", 0)) < sd.mana or int(state.me.get("level", 1)) < sd.level_req
	btn_hp.set_cooldown(float(maxi(0, int(_cd_end.get("potion", 0)) - now)) / 1000.0)
	btn_mp.set_cooldown(float(maxi(0, int(_cd_end.get("potion", 0)) - now)) / 1000.0)
	if _acc >= 0.2:
		_acc = 0.0
		if not _pending.is_empty():
			var pe: Dictionary = state.entities.get(int(_pending["id"]), {})
			if pe.is_empty():
				_pending = {}
			elif GridUtil.dist(state.my_tile(), Vector2i(int(pe["x"]), int(pe["y"]))) <= _reach(str(pe.get("k", ""))):
				_pending = {}
				_do_interact(pe)
		_ctx = _find_context()
		var label := "USE"
		match str(_ctx.get("k", "")):
			"n": label = "TALK"
			"c": label = "OPEN"
			"o":
				label = {"depot": "DEPOT", "training_dummy": "TRAIN", "training_statue": "REST"}.get(str(_ctx.get("obj", "")), "USE")
		btn_use.text = label
		btn_use.disabled = _ctx.is_empty()
		btn_use.queue_redraw()
		if debug_label.visible:
			var me := state.my_tile()
			debug_label.text = "FPS %d  ping %dms  ents %d  %s %d,%d\nnet in %dKB out %dKB  target %d  follow %d" % [Engine.get_frames_per_second(), gc.net.last_rtt_ms, state.entities.size(), state.map_id, me.x, me.y, gc.net.bytes_in / 1024, gc.net.bytes_out / 1024, state.target_id, state.follow_id]

# ---- movement input -------------------------------------------------------------------
func _push_dir() -> void:
	var d := _joy_dir if _joy_dir != 0 else _kb_dir
	if d != 0:
		_pending = {}
	if d != _sent_dir:
		_sent_dir = d
		gc.send({"t": Proto.C_MOVE, "d": d})

func handle_key(event: InputEventKey) -> bool:
	if chat.input.has_focus():
		if event.pressed and event.keycode == KEY_ESCAPE:
			chat.input.release_focus()
			return true
		return false
	# Straight: WASD / arrows / numpad 8-6-2-4. Diagonals: Q E Z C / numpad 7-9-1-3.
	var dir_keys := {KEY_W: 1, KEY_UP: 1, KEY_KP_8: 1, KEY_D: 2, KEY_RIGHT: 2, KEY_KP_6: 2,
		KEY_S: 3, KEY_DOWN: 3, KEY_KP_2: 3, KEY_A: 4, KEY_LEFT: 4, KEY_KP_4: 4,
		KEY_E: 5, KEY_KP_9: 5, KEY_C: 6, KEY_KP_3: 6, KEY_Z: 7, KEY_KP_1: 7, KEY_Q: 8, KEY_KP_7: 8}
	if dir_keys.has(event.keycode):
		var d: int = dir_keys[event.keycode]
		if event.pressed and not event.echo:
			_held.erase(d)
			_held.append(d)
		elif not event.pressed:
			_held.erase(d)
		_kb_dir = _held[_held.size() - 1] if not _held.is_empty() else 0
		_push_dir()
		return true
	if not event.pressed or event.echo:
		return false
	match event.keycode:
		KEY_SPACE, KEY_TAB: target_next()
		KEY_ESCAPE:
			if not windows.is_empty(): close_all_windows()
			else: gc.send({"t": Proto.C_TARGET, "id": 0})
		KEY_1: _cast(0)
		KEY_2: _cast(1)
		KEY_3: _cast(2)
		KEY_4: _cast(3)
		KEY_5: _cast(4)
		KEY_6: _cast(5)
		KEY_B: toggle_window("spellbook")
		KEY_F1: _potion("hp")
		KEY_F2: _potion("mp")
		KEY_F: gc.send({"t": Proto.C_QUICK_LOOT})
		KEY_R: _use_context()
		KEY_X: _toggle_mode()
		KEY_I: toggle_window("inventory")
		KEY_K: toggle_window("character")
		KEY_J: toggle_window("quests")
		KEY_H: toggle_window("analyzer")
		KEY_P: toggle_window("party")
		KEY_M: toggle_window("menu")
		KEY_F3: toggle_debug()
		KEY_ENTER: chat.input.grab_focus()
		_: return false
	return true


## Drop target covering the map: an item dragged from the backpack onto a depot tile is
## stored there (Tibia-style). The server checks that the player stands next to it.
class WorldDrop extends Control:
	var hud: GameHud
	func _depot_at(screen_pos: Vector2) -> Dictionary:
		if hud.gc.world == null:
			return {}
		var t: Vector2i = hud.gc.world.screen_to_tile(screen_pos)
		for e in hud.state.entities.values():
			if str(e.get("k", "")) == "o" and str(e.get("obj", "")) == "depot":
				var et := Vector2i(int(e["x"]), int(e["y"]))
				if GridUtil.dist(et, t) <= 0 or (et.x == t.x and et.y == t.y + 1):
					return e
		return {}
	func _can_drop_data(at: Vector2, data: Variant) -> bool:
		return data is Dictionary and data.get("fe4r_item", false) and data["src"] == "inv"
	func _drop_data(at: Vector2, data: Variant) -> void:
		var dep := _depot_at(get_viewport().get_mouse_position())
		if dep.is_empty():
			hud.notify("Drop items on a depot to store them.", "error")
			return
		if GridUtil.dist(hud.state.my_tile(), Vector2i(int(dep["x"]), int(dep["y"]))) > 1:
			hud.notify("Stand next to the depot first.", "error")
			return
		hud.gc.send({"t": Proto.C_STORAGE_DEPOSIT, "inv": int(data["index"]), "count": 0, "obj": int(dep["id"])})
