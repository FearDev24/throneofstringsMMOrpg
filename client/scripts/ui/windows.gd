class_name Windows
extends RefCounted
## All game windows. Every action sends an INTENT; the server answers with state.

# ------------------------------------------------------------------------------ menu
class MenuWindow extends GameWindow:
	## Menu entries that have a HUD menu icon (GameHud.menu_icon).
	const ICON_IDS := {"Ideas & Tickets": "ticket", "Store & Premium": "cash", "Inventory": "inventory",
		"Character & Skills": "character", "Spellbook": "spellbook", "Quests": "quests", "Hunt Analyzer": "analyzer",
		"Party": "party", "Hotkeys (set up the bar)": "!keys", "Bestiary": "bestiary", "Bosstiary": "bosstiary",
		"Daily chest": "daily", "Battle Pass": "pass", "Mail": "mail", "Pets": "pets", "Achievements": "achievements", "Guild": "guild", "Friends": "friends", "Help & Codex": "codex", "GM Panel": "admin",
		"Outfit": "@items/cloth_robe", "Chat log": "@ui/icon_list", "Quest tracker": "@items/etched_rubbing",
		"Hunters' Lodge": "@items/huntmasters_fang",
		"Loot list": "@items/leather_backpack", "What's new": "@items/etched_rubbing"}
	static var _blank: Texture2D
	## Every entry gets an icon (or the same empty space), so the names line up.
	func _iconize(b: Button, label: String) -> void:
		var id := str(ICON_IDS.get(label, ""))
		var tex: Texture2D = null
		if label.begins_with("Language"):
			tex = load("res://assets/ui/flag_br.png" if Lang.current == "pt_BR" else "res://assets/ui/flag_us.png")
		elif id.begins_with("@"):
			tex = load("res://assets/%s.png" % id.substr(1))
		elif id != "":
			tex = gc.hud.menu_icon(id)
		if tex == null:
			if _blank == null:
				var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
				_blank = ImageTexture.create_from_image(img)
			tex = _blank
		b.icon = tex
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_constant_override("h_separation", 4)
	func _init(p_gc: Node) -> void:
		super(p_gc, "Menu", Vector2(170, (468 if UiKit.text_boost == 0 else 568) + (22 if p_gc.state.gm_revealed else 0)), "menu")
		refresh()
	func refresh() -> void:
		UiKit.clear(body)
		var h = gc.hud
		# Ideas & tickets first and highlighted, so every player sees it
		var ideas := UiKit.button("Ideas & Tickets", func(): h.open_window("ticket"), 150, 20)
		TicketWindow.highlight(ideas)
		_iconize(ideas, "Ideas & Tickets")
		body.add_child(ideas)
		var store := UiKit.button("Store & Premium", func(): h.open_window("cash"), 150, 20)
		TicketWindow.highlight(store)
		_iconize(store, "Store & Premium")
		body.add_child(store)
		for e in [["Inventory", func(): h.open_inventory()], ["Character & Skills", func(): h.open_window("character")],
				["Outfit", func(): h.open_window("outfit")],
				["Spellbook", func(): h.open_window("spellbook")],
				["Quests", func(): h.open_window("quests")], ["Hunt Analyzer", func(): h.open_window("analyzer")],
				["Party", func(): h.open_window("party")], ["Chat log", func():
				h.chat.toggle_expand()
				if h.hidden_parts.has("chat"):
					h.chat.visible = h.chat.expanded     # hidden chat: shown only while the log is open
				close()],
				["HUD: %s  (switch)" % ("PC" if gc.pc_layout else "Mobile"),
					func(): close(); gc.set_hud_pref("mobile" if gc.pc_layout else "pc")],
				["Hotkeys (set up the bar)", func(): close(); h.begin_edit_bar()],
				["Quest tracker", func(): h.toggle_window("tracker"); close()],
				["World map", func(): h.toggle_window("worldmap"); close()],
				["Sound", func(): h.open_window("sound")],
				["Interface (size, text)", func(): h.open_window("interface")],
				["Language: %s" % Lang.LANGS[Lang.current], func(): close(); gc.set_language("en" if Lang.current == "pt_BR" else "pt_BR")],
				["Bestiary", func(): h.toggle_window("bestiary"); close()],
				["Hunters' Lodge", func(): h.toggle_window("hunt"); close()],
				["Bosstiary", func(): h.toggle_window("bosstiary"); close()],
				["Daily chest", func(): h.toggle_window("daily"); close()],
				["Battle Pass", func(): h.toggle_window("pass"); close()],
				["Mail", func(): h.toggle_window("mail"); close()],
				["Pets", func(): h.toggle_window("pets"); close()],
				["Achievements", func(): h.toggle_window("achievements"); close()],
				["Guild", func(): h.toggle_window("guild"); close()],
				["Friends", func(): h.toggle_window("friends"); close()],
				["Loot list", func(): h.toggle_window("lootfilter"); close()],
				["What's new", func(): h.open_window("whatsnew")],
				["Help & Codex", func(): h.open_window("codex")],
				["GM Panel", func(): h.open_window("admin")],
				["Debug overlay", func(): h.toggle_debug(); close()], ["Logout", func(): gc.send({"t": Proto.C_LOGOUT}); close()]]:
			if e[0] == "GM Panel" and not state().gm_revealed:
				continue
			# the newcomer's menu (GameHud.MENU_UNLOCK): the same entries wait on the phone layout
			var wid := str(ICON_IDS.get(e[0], ""))
			if wid != "" and not wid.begins_with("@") and not h.menu_unlocked(wid):
				continue
			var b := UiKit.button(e[0], e[1], 150, 18)
			_iconize(b, e[0])
			body.add_child(b)
		if state().is_admin:
			text("Admin: type /help in chat.", 7, UiKit.C_MUTED)

# ------------------------------------------------------------------------------ interface
## Mobile: the HUD's size (the map keeps its scale) and the parts the player can hide.
## PC: the text size, which there enlarges the windows with it (UiKit.layout_k), and the
## cosmetic effects; the map has its own zoom buttons (player ticket, 2026-10-13: the entry was
## hidden on PC, so the text size could not be found).
class InterfaceWindow extends GameWindow:
	const NAMES := {"chat": "Chat", "battle": "Battle list", "minimap": "Minimap", "turn": "Turn button"}
	var slider: HSlider
	var pct: Label
	var _dragging := false
	func _init(p_gc: Node) -> void:
		super(p_gc, "Interface", Vector2(250, 290), "interface")
		refresh()
	func refresh() -> void:
		UiKit.clear(body)
		if gc.pc_layout:
			_refresh_pc()
			return
		var h = gc.hud
		# interface size: drag the pin; the new size is applied when it is let go (the window
		# itself changes size, so applying mid-drag would make the pin jump under the finger)
		var head := HBoxContainer.new()
		var t := UiKit.label("Interface size", 9, UiKit.C_ACCENT)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(t)
		pct = UiKit.label("", 9, UiKit.C_TEXT)
		pct.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		head.add_child(pct)
		body.add_child(head)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		row.add_child(UiKit.button("-", func(): _apply(slider.value - 5), 22, 22))
		slider = HSlider.new()
		slider.min_value = gc.HUD_SCALE_MIN * 100.0
		slider.max_value = gc.hud_scale_max() * 100.0
		slider.step = 5
		slider.value = gc.hud_scale * 100.0
		slider.custom_minimum_size = Vector2(150, 22)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.focus_mode = Control.FOCUS_NONE
		slider.drag_started.connect(func(): _dragging = true)
		slider.drag_ended.connect(func(_changed): _dragging = false; _apply(slider.value))
		slider.value_changed.connect(func(v):
			_show(v)
			if not _dragging:
				_apply(v))                    # a tap on the bar: apply at once
		row.add_child(slider)
		row.add_child(UiKit.button("+", func(): _apply(slider.value + 5), 22, 22))
		body.add_child(row)
		body.add_child(UiKit.button("Largest size", func(): _apply(slider.max_value), 110, 18))
		# the map's closeness, on its own (whole steps keep the pixel art sharp)
		var cam := HBoxContainer.new()
		cam.add_theme_constant_override("separation", 4)
		var ct := UiKit.label("Camera", 9, UiKit.C_ACCENT)
		ct.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cam.add_child(ct)
		cam.add_child(UiKit.button("Farther", func(): gc.step_mobile_zoom(-1), 60, 22))
		cam.add_child(UiKit.button("Closer", func(): gc.step_mobile_zoom(1), 60, 22))
		body.add_child(cam)
		_show(slider.value)
		# text size for every window, tooltip and name (D-078), saved with the UI prefs
		text("Text size", 9, UiKit.C_ACCENT)
		_text_sizes()
		text("Show on screen", 9, UiKit.C_ACCENT)
		for id in h.HIDEABLE:
			var key: String = id
			var cb := CheckBox.new()
			cb.text = NAMES[key]
			cb.focus_mode = Control.FOCUS_NONE
			cb.button_pressed = not h.hidden_parts.has(key)
			cb.add_theme_font_size_override("font_size", UiKit.tsz(8))
			cb.toggled.connect(func(on): h.set_hidden(key, not on))
			body.add_child(cb)
		text("The chat can also be hidden here; messages still reach Menu > Chat log.", 7, UiKit.C_MUTED)
		_map_options()
		# cosmetic effects of other players (D-092): fewer effects in busy places and hunts
		_cosmetic_effects()
		_camera_shake()
	func _refresh_pc() -> void:
		text("Interface and text size", 9, UiKit.C_ACCENT)
		_text_sizes()
		text("On PC this enlarges the text and the windows together.", 7, UiKit.C_MUTED)
		text("Map zoom: the Map - and + buttons under the map.", 7, UiKit.C_MUTED)
		_map_options()
		_cosmetic_effects()
		_camera_shake()
	func _text_sizes() -> void:
		var ts := HBoxContainer.new()
		ts.add_theme_constant_override("separation", 4)
		for i in UiKit.TEXT_SIZES.size():
			var n: int = i
			var b := UiKit.button(UiKit.TEXT_SIZES[n], func(): gc.set_text_size(n), 64, 22)
			b.name = "TextSize_%d" % n
			if n == UiKit.text_size:
				b.disabled = true
				b.add_theme_color_override("font_disabled_color", UiKit.C_ACCENT)
			ts.add_child(b)
		body.add_child(ts)
	func _map_options() -> void:
		var cb := CheckBox.new()
		cb.name = "MapFog"
		cb.text = "Fog over unexplored areas"
		cb.tooltip_text = "On the minimap and the world map"
		cb.focus_mode = Control.FOCUS_NONE
		cb.button_pressed = MapMemory.fog_enabled()
		cb.add_theme_font_size_override("font_size", UiKit.tsz(8))
		cb.toggled.connect(func(on): MapMemory.set_fog_enabled(on); gc.hud.minimap.queue_redraw())
		body.add_child(cb)
		if gc.pc_layout:
			var tb := CheckBox.new()
			tb.name = "TopBars"
			tb.text = "HP and mana bars on top"
			tb.tooltip_text = "A full-width strip at the top of the screen (the vitals panel already shows them)"
			tb.focus_mode = Control.FOCUS_NONE
			tb.button_pressed = gc.hud.show_top_bars
			tb.add_theme_font_size_override("font_size", UiKit.tsz(8))
			tb.toggled.connect(func(on): gc.hud.set_top_bars(on))
			body.add_child(tb)
	func _cosmetic_effects() -> void:
		text("Cosmetic effects", 9, UiKit.C_ACCENT)
		var fx := HFlowContainer.new()
		fx.add_theme_constant_override("h_separation", 4)
		for m in [["all", "Show all"], ["mine", "Only mine"], ["reduce", "Reduce others'"], ["hide_large", "Hide large manifestations"]]:
			var key: String = m[0]
			var b := UiKit.button(m[1], func(): gc.set_cosmetic_view(key); refresh(), 0, 20)
			b.name = "CosFx_" + key
			if key == CosmeticFx.view_mode:
				b.disabled = true
				b.add_theme_color_override("font_disabled_color", UiKit.C_ACCENT)
			fx.add_child(b)
		body.add_child(fx)
	func _camera_shake() -> void:
		text("Camera shake (bosses)", 9, UiKit.C_ACCENT)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		for m in [[100, "Normal"], [35, "Reduced"], [0, "Off"]]:
			var v: int = m[0]
			var b := UiKit.button(m[1], func(): gc.set_camera_shake(v); refresh(), 64, 20)
			b.name = "Shake_%d" % v
			if v == WorldView.shake_pct:
				b.disabled = true
				b.add_theme_color_override("font_disabled_color", UiKit.C_ACCENT)
			row.add_child(b)
		body.add_child(row)
		text("Danger marks and sounds stay the same.", 7, UiKit.C_MUTED)
	func _show(v: float) -> void:
		pct.text = "%d%%" % int(round(v))
	func _apply(v: float) -> void:
		var target := clampf(v, slider.min_value, slider.max_value)
		if is_equal_approx(target / 100.0, gc.hud_scale):
			_show(target)
			return
		gc.set_hud_scale(target / 100.0)
		call_deferred("refresh")             # rebuilt at the new size, the pin where it was let go

# ------------------------------------------------------------------------------ HUD choice
## Opening suggestion when the detected device differs from the chosen HUD.
class HudChoiceWindow extends GameWindow:
	var device := "pc"
	func _init(p_gc: Node, p_device: String) -> void:
		device = p_device
		super(p_gc, "HUD", Vector2(230, 96), "hud_choice")
		refresh()
	func _ready() -> void:
		super()
		# a question: always in front, even of the windows that open with the HUD a moment
		# later (the quest tracker used to cover its left edge; launch review 2026-10-22)
		for t in [0.2, 0.8, 1.6]:
			get_tree().create_timer(t).timeout.connect(func(): if is_instance_valid(self): move_to_front())
	func refresh() -> void:
		UiKit.clear(body)
		var where := "a PC" if device == "pc" else "a phone"
		text("You seem to be playing on %s. Switch to the %s HUD?" % [where, "PC" if device == "pc" else "Mobile"], 8)
		text("You can change it any time in Menu > HUD.", 7, UiKit.C_MUTED)
		row([UiKit.button("Switch", func(): close(); gc.set_hud_pref(device), 60, 16),
			UiKit.button("Keep", close, 50, 16),
			UiKit.button("Don't ask again", func(): close(); gc.set_hud_pref("pc" if gc.pc_layout else "mobile", true), 96, 16)])

# ------------------------------------------------------------------------------ hotkey
## Settings of one hotkey bar slot: what it does (spell, item, action) and its key.
class HotkeyWindow extends GameWindow:
	var slot := 0
	var tab := "spells"
	func _init(p_gc: Node, p_slot: int) -> void:
		slot = p_slot
		super(p_gc, "Hotkey slot %d" % (p_slot + 1), Vector2(270, 300), "hotkey")
		var cur: Dictionary = gc.hud.slots[slot] if slot < gc.hud.slots.size() else {}
		if str(cur.get("t", "")) == "item": tab = "items"
		elif str(cur.get("t", "")) == "action": tab = "actions"
		refresh()
	func on_state_changed(w: String) -> void:
		if w in ["inv", "self"]: refresh()
	func refresh() -> void:
		UiKit.clear(body)
		# action-bar presets (lot L4): three bars per character, Ctrl+J on PC
		var pr := HBoxContainer.new()
		pr.add_theme_constant_override("separation", 3)
		pr.add_child(UiKit.label("Preset", 8, UiKit.C_MUTED))
		for n in range(1, gc.hud.PRESETS + 1):
			var pn: int = n
			var pb := UiKit.button(str(pn), func(): gc.hud.set_preset(pn), 22, 16)
			pb.name = "Preset_%d" % pn
			if pn == gc.hud.bar_preset():
				pb.disabled = true
				pb.add_theme_color_override("font_disabled_color", UiKit.C_ACCENT)
			pr.add_child(pb)
		body.add_child(pr)
		var h = gc.hud
		text(Lang.t("Now: %s" % h.slot_desc(slot)), 8, UiKit.C_ACCENT)
		var krow: Array = []
		if gc.pc_layout:
			krow.append(UiKit.label("Key: %s" % h.slot_key_name(slot), 8))
			if h.capture_slot == slot:
				krow.append(UiKit.label("Press a key... (Esc cancels)", 8, UiKit.C_ACCENT))
			else:
				krow.append(UiKit.button("Change key", func(): h.capture_slot = slot; refresh(), 70, 14))
		else:
			text("Tip: hold any action button to change it.", 7, UiKit.C_MUTED)
		krow.append(UiKit.button("Clear slot", func(): h.set_slot(slot, {"t": "", "id": ""}), 64, 14))
		row(krow)
		var tabs: Array = []
		for e in [["spells", "Spells"], ["items", "Items"], ["actions", "Actions"]]:
			var id: String = e[0]
			var b := UiKit.button(e[1], func(): tab = id; refresh(), 64, 14)
			b.toggle_mode = true
			b.set_pressed_no_signal(tab == id)
			tabs.append(b)
		flow(tabs)
		var gd := GameData.get_instance()
		match tab:
			"spells":
				var voc: Defs.VocationDefinition = gd.vocations.get(str(state().me.get("voc", "")))
				if voc == null:
					return
				var lvl := int(state().me.get("level", 1))
				for sid in state().my_spells():
					var s: Defs.SpellDefinition = gd.spells[sid]
					_entry(AssetRegistry.texture("skills", s.id), "%s  (lv %d)" % [s.name, s.level_req], lvl >= s.level_req or state().gm_on("all"), {"t": "spell", "id": s.id})
			"items":
				for d in gd.items.values():
					if d.type != "potion" and d.rune == "":
						continue
					var n: int = state().item_count(d.id)
					_entry(AssetRegistry.texture("items", d.icon if d.icon != "" else d.id), "%s  (x%d)" % [d.name, n], true, {"t": "item", "id": d.id})
			"actions":
				for id in GameHud.ACTIONS:
					_entry(AssetRegistry.texture("ui", GameHud.ACTIONS[id][1]), GameHud.ACTIONS[id][0], true, {"t": "action", "id": id})
	func _entry(tex: Texture2D, label: String, ok: bool, value: Dictionary) -> void:
		var ic := TextureRect.new()
		ic.texture = tex
		ic.custom_minimum_size = Vector2(14, 14)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ic.modulate = Color.WHITE if ok else Color(0.5, 0.5, 0.5)
		var nl := UiKit.label(label, 8, UiKit.C_TEXT if ok else UiKit.C_MUTED)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var b := UiKit.button("SET", func(): gc.hud.set_slot(slot, value), 30, 14)
		b.disabled = not ok
		row([ic, nl, b])

# ------------------------------------------------------------------------------ spellbook
class SpellbookWindow extends GameWindow:
	func _init(p_gc: Node) -> void:
		super(p_gc, "Spellbook", Vector2(300, 230), "spellbook")
		refresh()
	func refresh() -> void:
		UiKit.clear(body)
		var gd := GameData.get_instance()
		var lvl := int(state().me.get("level", 1))
		var gm_all := state().gm_on("all")
		if gm_all:
			text("GM: every vocation's spells, no level limit.", 7, UiKit.C_GOOD)
		text("SET places a spell on the bar (tap a slot next). Right-click a bar slot (or Menu > Hotkeys) to put a spell, item or action on it and change its key.", 7, UiKit.C_MUTED)
		row([UiKit.button("Reset bar", func(): gc.hud.reset_bar(), 70, 14)])
		for sid in state().my_spells():
			var s: Defs.SpellDefinition = gd.spells[sid]
			var ok := lvl >= s.level_req or gm_all
			var ic := TextureRect.new()
			ic.texture = AssetRegistry.texture("skills", s.id)
			ic.custom_minimum_size = Vector2(16, 16)        # 1x, square: never stretched to the row height
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			ic.modulate = Color.WHITE if ok else Color(0.5, 0.5, 0.5)
			var nl := UiKit.label(s.name, 8, UiKit.C_ACCENT if ok else UiKit.C_MUTED)
			nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var b := UiKit.button("SET", func(): gc.hud.begin_assign(sid); close(), 30, 14)
			b.disabled = not ok
			row([ic, nl, b])
			text("      Lv %d · %d mana · %s · cooldown %ss" % [s.level_req, s.mana, describe(s), _secs(s.cooldown_ms)], 7, UiKit.C_TEXT if ok else UiKit.C_MUTED)

	static func _secs(ms: int) -> String:
		return str(ms / 1000) if ms % 1000 == 0 else "%.1f" % (ms / 1000.0)

	## What a spell does, in the player's language: each piece is translated before it is put
	## together (a sentence built in English first could never be matched; UI audit 2026-10-21).
	const BUFF_STATS := {"speed": "speed", "damage_taken_pct": "damage taken", "weapon_damage_pct": "weapon damage",
		"distance_damage_pct": "distance damage", "mana_shield": "mana shield", "hp_regen": "health regeneration",
		"magic_skill": "magic level", "melee_skill": "melee skill", "shielding_skill": "shielding"}
	static func describe(s: Defs.SpellDefinition) -> String:
		var el := "" if s.element == "physical" else " (%s)" % Lang.t(s.element.capitalize())
		match s.type:
			"target_damage": return Lang.tf("target, range %d", s.range_tiles) + el
			"wave": return Lang.tf("wave %d deep", s.widths.size()) + el
			"front": return Lang.t("strike in front") + el
			"beam": return Lang.tf("beam %d tiles", s.length) + el
			"circle": return Lang.tf("area radius %d", s.radius) + el
			"self_heal": return Lang.t("heals you")
			"target_heal": return Lang.tf("heals an ally (range %d)", s.range_tiles)
			"party_heal": return Lang.tf("heals party (radius %d)", s.radius)
			"heal_over_time": return Lang.tf("heals over %ss", _secs(s.duration_ms))
			"taunt": return Lang.tf("pulls monsters (radius %d)", s.radius)
			"conjure":
				var it := GameData.get_instance().item(str(s.conjure.get("item", "")))
				return Lang.tf("creates %d %s", [int(s.conjure.get("count", 1)), it.name if it else str(s.conjure.get("item", ""))])
			"buff", "party_buff":
				var st := Lang.t(str(BUFF_STATS.get(str(s.buff.get("stat", "")), str(s.buff.get("stat", "")).replace("_", " "))))
				var fmt := "party buff: %s for %ss" if s.type == "party_buff" else "buff: %s for %ss"
				return Lang.tf(fmt, [st, _secs(int(s.buff.get("duration_ms", 0)))])
		return s.type

# ------------------------------------------------------------------------------ inventory
## Behind the equipment slots: a warm glow in the middle fading to the frame, and small gold
## corner ornaments, so the paper doll reads as a display case for the character's gear.
class DollBackdrop extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.09, 0.07, 0.1, 0.9))
		var c := r.get_center()
		for k in 6:
			draw_circle(c, (size.x * 0.55) * (1.0 - k * 0.15), Color(0.95, 0.72, 0.4, 0.025))
		draw_rect(r.grow(-0.5), UiKit.C_FRAME_GOLD_DK, false, 1.0)
		draw_rect(r.grow(-2.5), Color(UiKit.C_FRAME_GOLD, 0.25), false, 1.0)
		var g := UiKit.C_FRAME_GOLD
		for q in [[Vector2(0, 0), 1, 1], [Vector2(size.x, 0), -1, 1], [Vector2(0, size.y), 1, -1], [Vector2(size.x, size.y), -1, -1]]:
			var o: Vector2 = q[0]
			var sx: float = q[1]
			var sy: float = q[2]
			var o2 := o + Vector2(sx * 2, sy * 2) - Vector2(1 if sx < 0 else 0, 1 if sy < 0 else 0)
			draw_rect(Rect2(o2, Vector2(sx * 10, sy)).abs(), g)
			draw_rect(Rect2(o2, Vector2(sx, sy * 10)).abs(), g)
			draw_rect(Rect2(o2 + Vector2(sx * 2, sy * 2), Vector2(sx * 2, sy * 2)).abs(), Color(1, 0.85, 0.5))

class InventoryWindow extends GameWindow:
	## Paper doll (every equipment slot) + backpack grid with all its cells. Drag an item
	## onto a slot to equip it, from a slot into the backpack to unequip, inside the
	## backpack to reorder, or onto a depot in the world (or the depot window) to store it.
	const DOLL := [["neck", 0, 1], ["head", 1, 0], ["backpack", 2, 1],
		["weapon", 0, 2], ["body", 1, 1], ["shield", 2, 2],
		["ring", 0, 3], ["legs", 1, 2], ["ammo", 2, 3], ["feet", 1, 3]]
	## "both": paper doll + backpack in one window (mobile). PC splits them: "eq" is the
	## Inventory window (equipment, armor, gold) and "bag" the Backpack window.
	var mode := "both"
	var sel_src := ""
	var sel_index := -1
	var sel_slot := ""
	func _init(p_gc: Node, p_mode := "both") -> void:
		mode = p_mode
		if mode == "bag":
			super(p_gc, "Backpack", Vector2(200, 215), "backpack")
		elif mode == "eq":
			super(p_gc, "Inventory", Vector2(200, 214), "inventory")
		else:
			super(p_gc, "Inventory", Vector2(290, 216), "inventory")
		dock = "left"
		if mode != "eq":
			send({"t": Proto.C_LOOT_FILTER, "op": "get"})
		refresh()
	## "self" arrives every few seconds (regeneration): rebuilding the slots then freed the one
	## under the mouse and closed its item card mid-read (player ticket, 2026-10-13). Of "self"
	## the inventory only shows the bank, so it rebuilds only when that changes.
	var _bank_shown := -1
	func on_state_changed(w: String) -> void:
		if w == "self" and int(state().me.get("bank", 0)) == _bank_shown:
			return
		if w in ["inv", "storage", "training", "self", "loot_filter"]: refresh()

	func _sel_stack() -> Dictionary:
		var inv := state().inv
		if sel_src == "inv":
			var items: Array = inv.get("items", [])
			return items[sel_index] if sel_index >= 0 and sel_index < items.size() else {}
		if sel_src == "eq":
			var v = inv.get("eq", {}).get(sel_slot)
			return v if v is Dictionary else {}
		var bag: Dictionary = inv.get("bag", {})
		if sel_src == "bag":
			var bi: Array = bag.get("items", [])
			return bi[sel_index] if sel_index >= 0 and sel_index < bi.size() else {}
		if sel_src == "worn" and not bag.is_empty():
			return {"id": str(bag.get("id", "")), "count": 1}
		return {}

	func refresh() -> void:
		UiKit.clear(body)
		_bank_shown = int(state().me.get("bank", 0))
		var inv := state().inv
		var items: Array = inv.get("items", [])
		var eq: Dictionary = inv.get("eq", {})
		var cap := int(inv.get("slots", 30))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		body.add_child(hb)
		var left := VBoxContainer.new()
		if mode != "bag":
			_build_doll(hb, left, inv, eq, cap)
		if mode != "eq":
			_build_bag(hb, items, cap)
		# ---- details / actions for the selection (of this window)
		_details()
		_flash_new(eq, items)

	## What changed since the last refresh flashes: a new item in an equipment slot, or an
	## item (or more of a stack) that just arrived in the backpack. Reordering does not.
	var _seen_eq := {}
	var _seen_bag := {}
	var _primed := false
	func _flash_new(eq: Dictionary, items: Array) -> void:
		var now_eq := {}
		for sname in eq:
			if eq[sname] is Dictionary:
				now_eq[sname] = str(eq[sname].get("id", ""))
		var now_bag := {}
		for st in items:
			var iid := str(st.get("id", ""))
			now_bag[iid] = int(now_bag.get(iid, 0)) + int(st.get("count", 1))
		if _primed:
			var fresh := {}
			for iid in now_bag:
				if int(now_bag[iid]) > int(_seen_bag.get(iid, 0)):
					fresh[iid] = true
			var cells: Array = []
			_collect_slots(body, cells)
			for c in cells:
				var cs: ItemSlot = c
				if cs.stack.is_empty():
					continue
				var cid := str(cs.stack.get("id", ""))
				if cs.source == "inv" and fresh.has(cid):
					fresh.erase(cid)               # one flash per arrival
					cs.flash()
				elif cs.slot != "" and cs.slot != "backpack" and now_eq.get(cs.slot, "") != _seen_eq.get(cs.slot, ""):
					cs.flash()
		_seen_eq = now_eq
		_seen_bag = now_bag
		_primed = true

	static func _collect_slots(n: Node, out: Array) -> void:
		for ch in n.get_children():
			if ch is ItemSlot:
				out.append(ch)
			else:
				_collect_slots(ch, out)

	func _build_doll(hb: HBoxContainer, left: VBoxContainer, inv: Dictionary, eq: Dictionary, cap: int) -> void:
		# ---- paper doll
		hb.add_child(left)
		# the equipment-only window (PC) has big slots: 38 px cells show icons at exactly 2x
		var big := mode == "eq"
		var cs := 38 if big else ItemSlot.SIZE
		var dx := 42 if big else 26
		var dy := 40 if big else 25
		var half := 20 if big else 12
		if big:
			hb.alignment = BoxContainer.ALIGNMENT_CENTER
		if big:
			left.add_child(UiKit.hbox())          # room for the backdrop's top edge
			left.get_child(-1).custom_minimum_size.y = 4
		var doll := Control.new()
		doll.custom_minimum_size = Vector2(2 * dx + cs, 3 * dy + cs + half)
		left.add_child(doll)
		if big:
			var bd := DollBackdrop.new()
			bd.position = Vector2(-10, -7)
			bd.size = doll.custom_minimum_size + Vector2(20, 14)
			doll.add_child(bd)
		for e in DOLL:
			var sname: String = e[0]
			var st: Dictionary = {}
			if eq.get(sname) is Dictionary: st = eq[sname]
			if sname == "backpack" and not inv.get("bag", {}).is_empty():
				st = {"id": str(inv["bag"].get("id", "")), "count": 1}     # the worn backpack (D-074)
			var cell := ItemSlot.new(st, "eq" if sname != "backpack" else "", -1, sname)
			cell.silhouette = sname
			cell.custom_minimum_size = Vector2(cs, cs)
			cell.size = cell.custom_minimum_size
			cell.position = Vector2(e[1] * dx, e[2] * dy + (0 if e[1] == 1 else half))
			if sname == "backpack":
				var bag: Dictionary = inv.get("bag", {})
				if not bag.is_empty():
					cell.tapped.connect(func(_c): _select("worn", -1, "backpack"))
				cell.tooltip_text = Lang.t("Backpack (%d slots)" % int(inv.get("bag_slots", 0))) if not bag.is_empty() else Lang.t("No backpack worn. Brom sells one.")
				cell.accepts = func(d): return d["src"] == "inv" and _is_bag(str(d["id"]))
				cell.dropped = func(d): send({"t": Proto.C_BAG, "op": "wear", "inv": int(d["index"])})
				cell.selected = sel_src == "worn"
			else:
				cell.accepts = func(d): return d["src"] == "inv" and _slot_of(str(d["id"])) == sname
				cell.dropped = func(d): send({"t": Proto.C_EQUIP, "inv": int(d["index"])})
				cell.tapped.connect(func(_c): _select("eq", -1, sname))
			cell.selected = sel_src == "eq" and sel_slot == sname
			doll.add_child(cell)
		if mode == "both":
			var ad := _armor_def(eq)
			left.add_child(UiKit.label("Armor %d   Def %d" % [ad.x, ad.y], 7, UiKit.C_MUTED))
			left.add_child(UiKit.label("Gold %s" % UiKit.fmt_num(int(inv.get("gold", 0))), 7, UiKit.C_ACCENT))
			left.add_child(UiKit.label("Bank %s" % UiKit.fmt_num(int(state().me.get("bank", 0))), 7, UiKit.C_MUTED))

	## Total armor (with set bonuses) and shield defense of the equipped items.
	static func _armor_def(eq: Dictionary) -> Vector2i:
		var out := Vector2i.ZERO
		for sname in eq:
			if not (eq[sname] is Dictionary):
				continue
			var d := GameData.get_instance().item(str(eq[sname].get("id", "")))
			if d and d.armor:
				out += Vector2i(d.armor.armor, d.armor.defense)
		# worn set bonuses, same math as the server (D-044)
		out.x += int(ItemSets.bonus(eq, GameData.get_instance(), "armor"))
		return out

	func _build_bag(hb: HBoxContainer, items: Array, cap: int) -> void:
		# ---- backpack
		var right := VBoxContainer.new()
		hb.add_child(right)
		var head := HBoxContainer.new()
		var hl := UiKit.label(Lang.t("Inventory  %d/%d" % [items.size(), cap]), 8, UiKit.C_ACCENT)
		hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(hl)
		var sb := UiKit.button("Sort", func(): send({"t": Proto.C_INV_SORT}); sel_src = "", 34, 13)
		sb.tooltip_text = "Sort by type and name, merge stacks"
		head.add_child(sb)
		right.add_child(head)
		_build_search(right)
		if mode == "bag":
			# PC: the character's numbers live here (the Inventory window is only the doll)
			var inv := state().inv
			var ad := _armor_def(inv.get("eq", {}))
			# D-080: two figures per line, label quiet and value bright (was one crowded line)
			var g := GridContainer.new()
			g.columns = 4
			g.add_theme_constant_override("h_separation", 8)
			for p in [[Lang.t("Gold"), UiKit.fmt_num(int(inv.get("gold", 0))), UiKit.C_ACCENT], [Lang.t("Bank"), UiKit.fmt_num(int(state().me.get("bank", 0))), UiKit.C_TEXT],
					[Lang.t("Armor"), str(ad.x), UiKit.C_TEXT], [Lang.t("Defense"), str(ad.y), UiKit.C_TEXT]]:
				g.add_child(UiKit.label(str(p[0]), 7, UiKit.C_MUTED))
				var vl := UiKit.label(str(p[1]), 8, p[2])
				vl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
				g.add_child(vl)
			right.add_child(g)
		var grid := GridContainer.new()
		grid.columns = 7
		grid.add_theme_constant_override("h_separation", 1)
		grid.add_theme_constant_override("v_separation", 1)
		right.add_child(grid)
		for i in cap:
			var st2: Dictionary = items[i] if i < items.size() else {}
			var c := ItemSlot.new(st2, "inv", i)
			var to := mini(i, items.size())
			c.accepts = func(d): return d["src"] in ["inv", "eq", "store", "bag"]
			c.dropped = func(d): _drop_into_backpack(d, to)
			if not st2.is_empty():
				c.tapped.connect(func(_c): _select("inv", i, ""))
			c.selected = sel_src == "inv" and sel_index == i
			grid.add_child(c)
		# the worn backpack: a store of its own, under the inventory (D-074)
		var bag: Dictionary = state().inv.get("bag", {})
		if bag.is_empty():
			return
		var bitems: Array = bag.get("items", [])
		var bcap := int(state().inv.get("bag_slots", 0))
		var bd := GameData.get_instance().item(str(bag.get("id", "")))
		var bl := UiKit.label("%s  %d/%d" % [bd.name if bd else Lang.t("Backpack"), bitems.size(), bcap], 8, UiKit.C_ACCENT)
		bl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		right.add_child(bl)
		var bgrid := GridContainer.new()
		bgrid.columns = 7
		bgrid.add_theme_constant_override("h_separation", 1)
		bgrid.add_theme_constant_override("v_separation", 1)
		right.add_child(bgrid)
		for j in bcap:
			var st4: Dictionary = bitems[j] if j < bitems.size() else {}
			var bc := ItemSlot.new(st4, "bag", j)
			bc.accepts = func(d): return d["src"] == "inv"
			bc.dropped = func(d): send({"t": Proto.C_BAG, "op": "put", "inv": int(d["index"]), "count": 0}); sel_src = ""
			if not st4.is_empty():
				bc.tapped.connect(func(_c): _select("bag", j, ""))
			bc.selected = sel_src == "bag" and sel_index == j
			bgrid.add_child(bc)

	static func _is_bag(id: String) -> bool:
		var d := GameData.get_instance().item(id)
		return d != null and d.type == "container"

	# ---- search and categories (lot L5): items that do not match fade out; nothing moves, so
	# dragging keeps working, and typing never rebuilds the window (the field keeps its focus)
	const CATS := [["all", "All"], ["loot", "Loot"], ["supply", "Supplies"], ["gear", "Gear"]]
	const CAT_TYPES := {"loot": ["loot", "money"], "supply": ["potion", "rune", "ammo"], "gear": ["weapon", "armor", "shield", "container"]}
	var _query := ""
	var _cat := "all"
	var _search: LineEdit
	var _cat_btns := {}

	func _build_search(parent: VBoxContainer) -> void:
		var had_focus := _search != null and is_instance_valid(_search) and _search.has_focus()
		var row := HFlowContainer.new()             # wraps in the narrow PC column
		row.add_theme_constant_override("h_separation", 2)
		row.add_theme_constant_override("v_separation", 2)
		_search = LineEdit.new()
		_search.name = "InvSearch"
		_search.placeholder_text = Lang.t("Search item...")
		_search.text = _query
		_search.clear_button_enabled = true
		_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_search.custom_minimum_size.x = 110
		_search.add_theme_font_size_override("font_size", UiKit.tsz(7))
		_search.text_changed.connect(func(t): _query = t; _apply_filter())
		row.add_child(_search)
		_cat_btns.clear()
		for c in CATS:
			var id: String = c[0]
			var b := UiKit.button(c[1], func(): _cat = id; _apply_filter(), 0, 14)
			b.name = "InvCat_" + id
			_cat_btns[id] = b
			row.add_child(b)
		parent.add_child(row)
		if had_focus:
			_search.call_deferred("grab_focus")
			_search.set_deferred("caret_column", _query.length())
		call_deferred("_apply_filter")

	static func matches(d: Defs.ItemDefinition, q: String, cat: String) -> bool:
		if d == null:
			return false
		if cat != "all" and not d.type in CAT_TYPES.get(cat, []):
			return false
		return q.strip_edges() == "" or d.name.to_lower().contains(q.strip_edges().to_lower()) or Lang.t(d.name).to_lower().contains(q.strip_edges().to_lower())

	## Fades the inventory and backpack cells that do not match; returns how many match.
	func _apply_filter() -> int:
		for id in _cat_btns:
			var b: Button = _cat_btns[id]
			b.modulate = Color.WHITE if id == _cat else Color(0.7, 0.7, 0.7)
		var all: Array = []
		_collect_slots(body, all)
		var hits := 0
		var active := _cat != "all" or _query.strip_edges() != ""
		for c in all:
			if not (c is ItemSlot) or not (c.source in ["inv", "bag"]):
				continue
			if c.stack.is_empty():
				c.modulate = Color(1, 1, 1, 0.35 if active else 1.0)
				continue
			var ok := matches(GameData.get_instance().item(str(c.stack.get("id", ""))), _query, _cat)
			c.modulate = Color.WHITE if ok or not active else Color(1, 1, 1, 0.22)
			if ok:
				hits += 1
		return hits

	func _details() -> void:
		var st3 := _sel_stack()
		if st3.is_empty():
			sel_src = ""
			var hint := "Tap an item for details. Drag items to equip, reorder, or drop them on a depot."
			if mode == "eq":
				return                    # the doll speaks for itself
			text(hint, 7, UiKit.C_MUTED)
			return
		var d3 := GameData.get_instance().item(str(st3["id"]))
		for ln in describe_lines(d3, st3):               # D-078: one fact per line, not one long run
			text(ln[0], int(ln[1]), ln[2])
		var acts: Array = []
		var worn: bool = not state().inv.get("bag", {}).is_empty()
		if sel_src == "eq":
			acts.append(UiKit.button("Unequip", func(): send({"t": Proto.C_UNEQUIP, "slot": sel_slot}); sel_src = "", 56, 16))
		elif sel_src == "worn":
			acts.append(UiKit.button("Take off", func(): send({"t": Proto.C_BAG, "op": "remove"}); sel_src = "", 56, 16))
			text("Empty it first: it comes off into your inventory.", 7, UiKit.C_MUTED)
		elif sel_src == "bag":
			acts.append(UiKit.button("To inventory", func(): send({"t": Proto.C_BAG, "op": "take", "index": sel_index, "count": 0}); sel_src = "", 72, 16))
			acts.append(UiKit.button("Discard", func(): _discard_armed = sel_index; refresh(); _scroll_to_end(), 56, 16))
		elif d3:
			if d3.type == "potion":
				acts.append(UiKit.button("Use", func(): send({"t": Proto.C_USE_ITEM, "inv": sel_index}), 50, 16))
			elif Coins.is_coin(d3.id):
				# 100 coins into 1 of the next, or 1 Platinum / Crystal into 100 of the one below
				var label := "Change 100 > 1" if int(st3.get("count", 1)) >= 100 and d3.id != Coins.CRYSTAL else "Break 1 > 100"
				if d3.id != Coins.GOLD or int(st3.get("count", 1)) >= 100:
					acts.append(UiKit.button(label, func(): send({"t": Proto.C_USE_ITEM, "inv": sel_index}), 84, 16))
			elif d3.rune != "":
				var rid := d3.id
				acts.append(UiKit.button("Use", func(): gc.hud.use_rune(rid), 50, 16))
			elif d3.equip_slot() != "":
				acts.append(UiKit.button("Equip", func(): send({"t": Proto.C_EQUIP, "inv": sel_index}); sel_src = "", 50, 16))
			elif d3.type == "pet_token":
				# D-094: the pet is unlocked and bound; the token itself is tradeable until then
				var ub := UiKit.button("Unlock pet", func(): send({"t": Proto.C_USE_ITEM, "inv": sel_index}); sel_src = "", 70, 16)
				ub.name = "PetUnlock"
				acts.append(ub)
			elif d3.type == "cosmetic_token":
				# D-094: the wings are unlocked and bound (Menu > Outfit > Cosmetics); the token is tradeable until then
				var cb := UiKit.button("Unlock cosmetic", func(): send({"t": Proto.C_USE_ITEM, "inv": sel_index}); sel_src = "", 84, 16)
				cb.name = "CosmeticUnlock"
				acts.append(cb)
			elif d3.type == "container":
				acts.append(UiKit.button("Wear", func(): send({"t": Proto.C_BAG, "op": "wear", "inv": sel_index}); sel_src = "", 44, 16))
			if worn and sel_src == "inv" and d3.type != "container":
				acts.append(UiKit.button("To backpack", func(): send({"t": Proto.C_BAG, "op": "put", "inv": sel_index, "count": 0}); sel_src = "", 72, 16))
			if not state().storage.is_empty():
				acts.append(UiKit.button("Deposit", func(): send({"t": Proto.C_STORAGE_DEPOSIT, "inv": sel_index, "count": 0}); sel_src = "", 56, 16))
			if d3.training:
				acts.append(UiKit.button("Train (tap dummy)", func(): gc.hud.notify("Tap a Training Dummy next to you."), 90, 16))
			if sel_src == "inv":
				acts.append(UiKit.button("Discard", func(): _discard_armed = sel_index; refresh(); _scroll_to_end(), 56, 16))
			# split a stack into a new slot (lot L5): pick how many with the box
			var cnt := int(st3.get("count", 1))
			if sel_src == "inv" and d3.stackable and cnt > 1 and not st3.has("charges"):
				var sp := SpinBox.new()
				sp.name = "SplitQty"
				sp.min_value = 1
				sp.max_value = cnt - 1
				sp.value = floori(cnt / 2.0)
				sp.custom_minimum_size = Vector2(52, 16)
				var from_i := sel_index
				var split := UiKit.button("Split", func(): send({"t": Proto.C_INV_MOVE, "from": from_i, "to": 9999, "count": int(sp.value)}); sel_src = "", 40, 16)
				split.name = "SplitBtn"
				acts.append_array([sp, split])
		if d3 and sel_src in ["inv", "bag"] and not Coins.is_coin(d3.id):
			acts.append(_loot_list_button(d3.id))
		# discarding asks once more, in place of the buttons (so it is always in view): the
		# items are destroyed
		if sel_src in ["inv", "bag"] and _discard_armed == sel_index:
			var n := int(st3.get("count", 1))
			text("Throw it away? It is destroyed for good.", 7, UiKit.C_BAD)
			var conf: Array = []
			if n > 1:
				conf.append(UiKit.button("Discard 1", func(): _discard(1), 64, 16))
			var all := UiKit.button(Lang.t("Discard all (%d)" % n) if n > 1 else "Discard", func(): _discard(0), 84, 16)
			all.add_theme_color_override("font_color", UiKit.C_BAD)
			conf.append(all)
			conf.append(UiKit.button("Keep", func(): _discard_armed = -1; refresh(), 44, 16))
			flow(conf)
		else:
			flow(acts)

	var _discard_armed := -1
	## Brings the bottom of the window (the discard confirmation) into view.
	func _scroll_to_end() -> void:
		await get_tree().process_frame
		await get_tree().process_frame
		scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
	func _discard(count: int) -> void:
		if sel_src == "bag":
			send({"t": Proto.C_BAG, "op": "discard", "index": sel_index, "count": count})
		else:
			send({"t": Proto.C_INV_DISCARD, "inv": sel_index, "count": count})
		_discard_armed = -1
		sel_src = ""

	func _select(src: String, idx: int, sname: String) -> void:
		if sel_src == src and sel_index == idx and sel_slot == sname:
			sel_src = ""
		else:
			sel_src = src; sel_index = idx; sel_slot = sname
		_discard_armed = -1
		refresh()

	## Adds or takes an item off the loot list (LootFilterWindow says what the list does).
	func _loot_list_button(id: String) -> Button:
		var lf: Dictionary = state().loot_filter
		var listed: bool = lf.get("items", []).has(id)
		var mode := str(lf.get("mode", "off"))
		var label := "Loot list: remove" if listed else ("Never loot this" if mode != "only" else "Loot only this: add")
		var b := UiKit.button(label, func():
			send({"t": Proto.C_LOOT_FILTER, "op": "remove" if listed else "add", "item": id})
			if not listed and mode == "off":
				send({"t": Proto.C_LOOT_FILTER, "op": "mode", "mode": "skip"}), 92, 16)
		b.tooltip_text = Lang.t("The loot list decides what Take all and Quick loot pick up. Menu > Loot list.")
		return b

	func _drop_into_backpack(d: Dictionary, to: int) -> void:
		match str(d["src"]):
			"eq": send({"t": Proto.C_UNEQUIP, "slot": str(d["slot"])})
			# Shift while dropping moves just one (lot L5); the Split button picks any amount
			"inv": send({"t": Proto.C_INV_MOVE, "from": int(d["index"]), "to": to, "count": 1 if Input.is_key_pressed(KEY_SHIFT) else 0})
			"store": send({"t": Proto.C_STORAGE_WITHDRAW, "index": int(d["index"]), "count": 0})
			"bag": send({"t": Proto.C_BAG, "op": "take", "index": int(d["index"]), "count": 0})
		sel_src = ""

	static func _slot_of(id: String) -> String:
		var d := GameData.get_instance().item(id)
		return d.equip_slot() if d else ""

	## The selected item for the details pane (D-078): the name, then what it does, then what it
	## needs, then what it is worth, each on its own line so they can be read at a glance.
	## [text, size, colour] rows; the texts go through the catalog as whole sentences.
	static func describe_lines(d: Defs.ItemDefinition, st: Dictionary) -> Array:
		if d == null:
			return [[str(st.get("id", "")), 9, UiKit.C_TEXT]]
		var out: Array = []
		var n := int(st.get("count", 1))
		var title := d.name if n <= 1 else "%d %s%s" % [n, d.name, "s" if Coins.is_coin(d.id) else ""]
		out.append([title, 9, UiKit.C_ACCENT])
		var does: PackedStringArray = []
		if Coins.is_coin(d.id):
			does.append(Lang.t("Worth %s gold" % UiKit.fmt_num(int(Coins.VALUE[d.id]) * n)))
		if d.weapon:
			if d.weapon.category == "wand":
				does.append(Lang.t("%s damage %d-%d, %d mana a shot" % [d.weapon.element.capitalize(), int(d.weapon.damage[0]), int(d.weapon.damage[1]), d.weapon.mana_cost]))
			else:
				does.append(Lang.t("Attack %d" % d.weapon.attack) + ((", " + Lang.t("defense %d" % d.weapon.defense)) if d.weapon.defense > 0 else "") + ", " + Lang.t("range %d" % d.weapon.range_tiles))
			if d.weapon.two_handed:
				does.append(Lang.t("Two-handed"))
		if d.armor:
			does.append(Lang.t("Defense %d" % d.armor.defense) if d.armor.slot == "shield" else Lang.t("Armor %d" % d.armor.armor))
		if not d.ammo.is_empty():
			does.append(Lang.t("Attack +%d" % int(d.ammo.get("attack", 0))))
		if d.consumable.has("heal_hp"):
			does.append(Lang.t("Heals %d-%d HP" % [int(d.consumable["heal_hp"][0]), int(d.consumable["heal_hp"][1])]))
		if d.consumable.has("heal_mana"):
			does.append(Lang.t("Restores %d-%d mana" % [int(d.consumable["heal_mana"][0]), int(d.consumable["heal_mana"][1])]))
		if d.type == "container":
			does.append(Lang.t("Holds %d items" % d.slots))
		if st.has("charges"):
			does.append(Lang.t("%d charges left" % int(st["charges"])))
		for t in does:
			out.append([t, 8, UiKit.C_TEXT])
		var needs: PackedStringArray = []
		if d.level_req > 0:
			needs.append(Lang.t("Level %d" % d.level_req))
		if not d.vocations.is_empty():
			var names: PackedStringArray = []
			for v in d.vocations:
				var vd: Defs.VocationDefinition = GameData.get_instance().vocations.get(v)
				names.append(vd.name if vd else str(v))
			needs.append(", ".join(names))
		if not needs.is_empty():
			out.append([Lang.t("Requires: %s" % "  ·  ".join(needs)), 8, Color(1.0, 0.75, 0.55)])
		if d.value > 0:
			out.append([Lang.t("Sells for %s gold" % UiKit.fmt_num(d.value)), 8, UiKit.C_MUTED])
		return out

	static func describe_item(d: Defs.ItemDefinition, st: Dictionary) -> String:
		if d == null:
			return str(st.get("id", ""))
		var t := d.name
		if int(st.get("count", 1)) > 1: t = "%d %s%s" % [int(st["count"]), t, "s" if Coins.is_coin(d.id) else ""]
		if Coins.is_coin(d.id):
			t += "  (worth %s gold)" % UiKit.fmt_num(int(Coins.VALUE[d.id]) * int(st.get("count", 1)))
		if d.weapon:
			if d.weapon.category == "wand":
				t += "  (%s %d-%d, %d mana)" % [d.weapon.element, int(d.weapon.damage[0]), int(d.weapon.damage[1]), d.weapon.mana_cost]
			else:
				t += "  (atk %d%s, range %d)" % [d.weapon.attack, (", def %d" % d.weapon.defense) if d.weapon.defense > 0 else "", d.weapon.range_tiles]
			if d.weapon.two_handed: t += " two-handed"
		if d.armor: t += "  (%s)" % (("def %d" % d.armor.defense) if d.armor.slot == "shield" else ("armor %d" % d.armor.armor))
		if not d.ammo.is_empty(): t += "  (atk +%d)" % int(d.ammo.get("attack", 0))
		if not d.consumable.is_empty():
			if d.consumable.has("heal_hp"): t += "  heals %d-%d HP" % [int(d.consumable["heal_hp"][0]), int(d.consumable["heal_hp"][1])]
			if d.consumable.has("heal_mana"): t += "  restores %d-%d mana" % [int(d.consumable["heal_mana"][0]), int(d.consumable["heal_mana"][1])]
		if d.type == "container": t += "  (%d slots)" % d.slots
		if d.level_req > 0: t += "  · level %d" % d.level_req
		if not d.vocations.is_empty(): t += "  · " + ", ".join(d.vocations)
		if st.has("charges"): t += "  · %d charges" % int(st["charges"])
		if d.value > 0: t += "  · sells for %d g" % d.value
		return t

# ------------------------------------------------------------------------------ character
class CharacterWindow extends GameWindow:
	func _init(p_gc: Node) -> void:
		super(p_gc, "Character", Vector2(250, 240), "character")
		refresh()
	func on_state_changed(w: String) -> void:
		if w in ["self", "inv"]: refresh()
	func refresh() -> void:
		UiKit.clear(body)
		var m := state().me
		var voc := str(m.get("voc", ""))
		var vd: Defs.VocationDefinition = GameData.get_instance().vocations.get(voc)
		text("%s — %s, level %d" % [m.get("name", ""), vd.name if vd else voc, int(m.get("level", 1))], 9, UiKit.C_ACCENT)
		text("XP %s / next %s   HP %d/%d   MP %d/%d" % [UiKit.fmt_num(int(m.get("xp", 0))), UiKit.fmt_num(int(m.get("xp_next", 0))), int(m.get("hp", 0)), int(m.get("max_hp", 0)), int(m.get("mana", 0)), int(m.get("max_mana", 0))], 7)
		var me_e: Dictionary = state().entities.get(state().player_id, {})
		if str(me_e.get("ttl", "")) != "":
			text("Hunter rank: %s" % me_e["ttl"], 8, Color(0.55, 0.85, 0.45))
		if str(me_e.get("gld", "")) != "":
			text("Guild: %s" % me_e["gld"], 8, Color(0.78, 0.62, 1.0))
		text("Soul threads %d / %d  (Weaver's Anvil)" % [int(m.get("threads", 0)), int(m.get("thread_cap", 100))], 7, ItemSlot.C_TIER)
		var st := int(m.get("stamina", 0))
		text("Stamina %d:%02d   Gold %s   Bank %s   Offline training %d:%02d" % [st / 60, st % 60, UiKit.fmt_num(int(m.get("gold", 0))), UiKit.fmt_num(int(m.get("bank", 0))), int(m.get("offline_min", 0)) / 60, int(m.get("offline_min", 0)) % 60], 7)
		row([UiKit.button("Equipment & backpack", func(): gc.hud.open_inventory(), 120, 15)])
		text("Skills", 8, UiKit.C_MUTED)
		var sk: Dictionary = m.get("skills", {})
		for sid in Fe4rConst.SKILL_IDS:
			if not sk.has(sid): continue
			var sd: Defs.SkillDefinition = GameData.get_instance().skills.get(sid)
			var b := UiKit.bar(UiKit.C_ACCENT, 90, 4)
			b.value = int(sk[sid]["pct"])
			var lbl := UiKit.label("%s %d" % [sd.name if sd else sid, int(sk[sid]["level"])], 8)
			lbl.custom_minimum_size.x = 110
			row([lbl, b, UiKit.label("%d%%" % int(sk[sid]["pct"]), 7, UiKit.C_MUTED)])
		var fm := str(m.get("fight_mode", "chase"))
		row([UiKit.label("Fight mode: ", 8), UiKit.button("Stand" + (" ✓" if fm == "stand" else ""), func(): send({"t": Proto.C_FIGHT_MODE, "mode": "stand"}), 50, 15),
			UiKit.button("Chase" + (" ✓" if fm == "chase" else ""), func(): send({"t": Proto.C_FIGHT_MODE, "mode": "chase"}), 50, 15)])

# ------------------------------------------------------------------------------ quests
class QuestWindow extends GameWindow:
	const KIND_PREFIX := {"main": "Main: ", "daily": "Daily: ", "story": "Story: "}
	var tab := "quest"
	var expanded := {}
	func _init(p_gc: Node) -> void:
		super(p_gc, "Quests", Vector2(270, 240), "quests")
		send({"t": Proto.C_QUEST_LOG})
		send({"t": Proto.C_HUNT_GET})
		refresh()
	func on_state_changed(w: String) -> void:
		if w in ["quests", "hunt", "tracking"]: refresh()
		if w == "inv" and not gc.hud.windows.has("tracker"):
			send({"t": Proto.C_QUEST_LOG})
	func refresh() -> void:
		var old_scroll := scroll.scroll_vertical
		UiKit.clear(body)
		var tabs: Array = []
		for item in [["quest", "Quests"], ["hunt", "Hunting tasks"], ["done", "Completed"]]:
			var id: String = item[0]
			var b := UiKit.button(item[1], func(): tab = id; scroll.scroll_vertical = 0; refresh(), 0, 20)
			b.toggle_mode = true
			b.set_pressed_no_signal(tab == id)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tabs.append(b)
		flow(tabs)
		text("Choose what appears in your tracker.", 7, UiKit.C_MUTED)
		row([UiKit.button("Open tracker", func(): gc.hud.open_window("tracker"), 0, 20)])
		var entries := MissionTracking.entries(state(), tab == "done")
		var shown := 0
		for entry in entries:
			if tab != "done" and entry["source"] != tab:
				continue
			shown += 1
			MissionCard.add(body, entry, gc.hud, false)
			var key: String = entry["key"]
			if str(entry["description"]) != "":
				row([UiKit.button("Hide details" if expanded.has(key) else "Details", func():
					if expanded.has(key): expanded.erase(key)
					else: expanded[key] = true
					refresh(), 0, 17)])
				if expanded.has(key): text(str(entry["description"]), 8, UiKit.C_TEXT)     # D-078: the quest text in body size, full contrast
		if shown == 0:
			text("No active hunting tasks. Visit a Huntmaster." if tab == "hunt" else ("No completed quests yet." if tab == "done" else "No active quests."), 8, UiKit.C_MUTED)
		if tab == "quest":
			NextStep.add(self, state().quest_next)
		if tab == "hunt":
			row([UiKit.button("Hunters' Lodge", func(): gc.hud.open_window("hunt"), 0, 20)])
		scroll.set_deferred("scroll_vertical", old_scroll)

## "What now?" (metrics 2026-10-21: most new characters stop between levels 5 and 10): the
## quests this character can take now with who gives them and where, the hunting task for its
## level, or the level of the next quest. The server picks them (QuestService.next_steps).
class NextStep:
	static func add(w: GameWindow, nx: Dictionary) -> bool:
		var qs: Array = nx.get("quests", [])
		var hunt: Dictionary = nx.get("hunt", {})
		var later := int(nx.get("later", 0))
		if qs.is_empty() and hunt.is_empty() and later <= 0:
			return false
		w.text("Next step", 9, UiKit.C_ACCENT)
		for q in qs:
			var where := str(q.get("map", ""))
			w.text("• " + Lang.tf("%s: talk to %s", [Lang.t(str(q.get("name", ""))), str(q.get("npc", ""))]) + ((" (" + where + ")") if where != "" else ""), 8, UiKit.C_TEXT)
		if not hunt.is_empty():
			w.text("• " + Lang.tf("Hunting task %s: %d %s", [Lang.t(str(hunt.get("name", ""))), int(hunt.get("kills", 0)), ", ".join(hunt.get("monsters", []))]), 8, UiKit.C_TEXT)
			w.text(Lang.t("Hunting tasks are taken from Huntmaster Corra (Hollowmere, by the east garden)."), 7, UiKit.C_MUTED)
		if qs.is_empty() and later > 0:
			w.text(Lang.tf("Your next quest opens at level %d.", later), 8, UiKit.C_MUTED)
		return true

## Shared compact cards: translated objective name, authoritative counter and a quiet bar.
class MissionCard:
	static func add(parent: VBoxContainer, entry: Dictionary, hud: GameHud, compact: bool) -> void:
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", UiKit.box(Color("17171f"), Color("403b36"), 1, 0, 6))
		parent.add_child(panel)
		var content := VBoxContainer.new()
		content.add_theme_constant_override("separation", 4)
		panel.add_child(content)
		var head := HBoxContainer.new()
		content.add_child(head)
		var title := UiKit.label(str(entry["name"]), 8, UiKit.C_GOOD if entry["complete"] else UiKit.C_TEXT)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		head.add_child(title)
		if not entry["done"]:
			var key: String = entry["key"]
			var tracked := hud.mission_tracking.has(key)
			var toggle := UiKit.button("×" if compact else ("Tracking" if tracked else "Track"), func(): hud.set_mission_tracked(key, not tracked), 20, 20)
			toggle.tooltip_text = "Stop tracking" if tracked else "Show in tracker"
			toggle.set_meta("mission_key", key)
			toggle.toggle_mode = not compact
			toggle.set_pressed_no_signal(tracked and not compact)
			head.add_child(toggle)
		for objective in entry["objectives"]:
			var need := maxi(1, int(objective.get("need", 1)))
			var current := clampi(int(objective.get("cur", 0)), 0, need)
			var line := HBoxContainer.new()
			content.add_child(line)
			var label := UiKit.label(str(objective.get("text", "")), 7, UiKit.C_MUTED if current == need else UiKit.C_TEXT)
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(label)
			line.add_child(UiKit.label("%d / %d" % [current, need], 7, UiKit.C_GOOD if current == need else UiKit.C_ACCENT))
			var progress := UiKit.bar(UiKit.C_GOOD if current == need else Color("aa874d"), 0, 3)
			progress.value = 100.0 * current / need
			progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			content.add_child(progress)
		if str(entry["status"]) != "":
			var status := UiKit.label(str(entry["status"]), 7, UiKit.C_GOOD)
			status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			content.add_child(status)

# ------------------------------------------------------------------------------ bestiary
## Every creature, with kills and three stages; each stage unlocks more of its entry:
## 1) health, XP and speed; 2) weaknesses, resistances, armour; 3) loot, where it lives and
## the charm points it gave. The Charms tab (CharmsPanel, D-045) spends those points.
class BestiaryWindow extends GameWindow:
	const EL_NAMES := ["physical", "fire", "ice", "energy", "earth", "death", "holy"]
	var sel := ""
	var tab := "creatures"
	var charms_panel := CharmsPanel.new()
	var _acc := 0.0
	func _init(p_gc: Node) -> void:
		super(p_gc, "Bestiary", Vector2(260, 260), "bestiary")
		send({"t": Proto.C_BESTIARY_GET})
		refresh()
	func _process(delta: float) -> void:
		_acc += delta
		if _acc > 3.0:
			_acc = 0.0
			send({"t": Proto.C_BESTIARY_GET})
	func on_state_changed(w: String) -> void:
		if w == "bestiary": refresh()
	func refresh() -> void:
		UiKit.clear(body)
		var tabs: Array = []
		for e in [["creatures", "Creatures"], ["charms", "Charms"]]:
			var id: String = e[0]
			var tb := UiKit.button(e[1], func(): tab = id; refresh(), 64, 14)
			tb.toggle_mode = true
			tb.set_pressed_no_signal(tab == id)
			tabs.append(tb)
		flow(tabs)
		if tab == "charms":
			charms_panel.build(self)
			return
		var b := state().bestiary
		var entries: Array = b.get("entries", [])
		text("Charm points: %d" % int(b.get("charm_points", 0)), 8, UiKit.C_ACCENT)
		if entries.is_empty():
			text("Loading...", 7, UiKit.C_MUTED)
			return
		var gd := GameData.get_instance()
		for e in entries:
			var md: Defs.MonsterDefinition = gd.monsters.get(str(e["id"]))
			if md == null:
				continue
			var kills := int(e["kills"])
			var stages: Array = e["stages"]
			var stage := int(e["stage"])
			var known := kills > 0
			var ic := TextureRect.new()
			ic.custom_minimum_size = Vector2(16, 16)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			var tex := AssetRegistry.texture("monsters", md.sprite)
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = UiKit.first_frame(tex)
			ic.texture = at
			ic.modulate = Color.WHITE if known else Color(0, 0, 0, 0.8)
			var goal := int(stages[mini(stage, stages.size() - 1)])
			var nl := UiKit.label("%s  %s" % [md.name if known else "???", "★".repeat(stage) + "☆".repeat(3 - stage)], 8, UiKit.C_ACCENT if stage >= 3 else UiKit.C_TEXT)
			nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var kl := UiKit.label("%d/%d" % [kills, goal] if stage < 3 else "%d done" % kills, 7, UiKit.C_MUTED)
			var mid := md.id
			var btn := UiKit.button(">", func(): sel = "" if sel == mid else mid; refresh(), 16, 14)
			row([ic, nl, kl, btn])
			var bar := ProgressBar.new()
			bar.show_percentage = false
			bar.custom_minimum_size = Vector2(0, 3)
			bar.max_value = goal
			bar.value = mini(kills, goal)
			body.add_child(bar)
			if sel == mid:
				_details(md, stage, stages, kills, int(e.get("charms", 0)))
	func _details(md: Defs.MonsterDefinition, stage: int, stages: Array, kills: int, charms: int) -> void:
		if stage < 1:
			text("  Kill %d to start its entry." % (int(stages[0]) - kills), 7, UiKit.C_MUTED)
			return
		var speed := "fast" if md.step_ms < 320 else ("normal" if md.step_ms < 400 else "slow")
		if md.description != "":
			text("  " + md.description, 7, UiKit.C_MUTED)
		text("  Health %d   XP %d   Speed %s" % [md.hp, md.xp, speed], 7)
		if stage < 2:
			text("  Kill %d more to learn its weaknesses." % (int(stages[1]) - kills), 7, UiKit.C_MUTED)
			return
		var weak: PackedStringArray = []
		var strong: PackedStringArray = []
		var immune: PackedStringArray = []
		for el in EL_NAMES:
			var v := float(md.resistances.get(el, 0.0))
			if v >= 1.0: immune.append(el)
			elif v > 0.0: strong.append("%s %d%%" % [el, roundi(v * 100)])
			elif v < 0.0: weak.append("%s +%d%%" % [el, roundi(-v * 100)])
		text("  Weak to: " + (", ".join(weak) if not weak.is_empty() else "nothing"), 7, UiKit.C_GOOD)
		text("  Resists: " + (", ".join(strong) if not strong.is_empty() else "nothing"), 7, UiKit.C_BAD)
		if not immune.is_empty():
			text("  Immune to: " + ", ".join(immune), 7, UiKit.C_BAD)
		text("  Armour %d   Defence %d" % [md.armor, md.defense], 7)
		if stage < 3:
			text("  Kill %d more to complete it." % (int(stages[2]) - kills), 7, UiKit.C_MUTED)
			return
		var gd := GameData.get_instance()
		var lt: Defs.LootTableDefinition = gd.loot_tables.get(md.loot_table)
		if lt:
			var parts: PackedStringArray = []
			if int(lt.gold[1]) > 0:
				parts.append("gold %d-%d" % [int(lt.gold[0]), int(lt.gold[1])])
			for en in lt.entries:
				parts.append("%s %d%%" % [GameWindow.item_name(str(en.get("item", ""))), roundi(float(en.get("chance", 0)) * 100)])
			text("  Loot: " + ", ".join(parts), 7)
		var where: PackedStringArray = []
		for mp in gd.maps.values():
			for sp in mp.spawns:
				if sp.monster == md.id and not where.has(mp.name):
					where.append(mp.name)
		text("  Lives in: " + (", ".join(where) if not where.is_empty() else "unknown"), 7)
		text("  Completed: +%d charm points" % charms, 7, UiKit.C_ACCENT)

# ------------------------------------------------------------------------------ quest tracker
## Compact list of the active quests' objectives (dockable; refreshes itself while open).
class QuestTrackerWindow extends GameWindow:
	func _init(p_gc: Node) -> void:
		super(p_gc, "Quest Tracker", Vector2(200, 220) if p_gc.hud.pc else Vector2(180, 165), "tracker")
		dock = "left"
		send({"t": Proto.C_QUEST_LOG})
		send({"t": Proto.C_HUNT_GET})
		refresh()
	func on_state_changed(w: String) -> void:
		if w in ["quests", "hunt", "tracking"]: refresh()
		if w == "inv": send({"t": Proto.C_QUEST_LOG})
	func refresh() -> void:
		if gc.hud == null:
			return                       # back on the character list: the HUD is gone
		var old_scroll := scroll.scroll_vertical
		UiKit.clear(body)
		var entries: Array = gc.hud.mission_tracking.visible_entries(state())
		for entry in entries:
			MissionCard.add(body, entry, gc.hud, true)
		if entries.is_empty():
			if not NextStep.add(self, state().quest_next):
				text("Choose quests or hunting tasks in Missions to track them here.", 7, UiKit.C_MUTED)
		row([UiKit.button("Choose missions", func(): gc.hud.open_window("quests"), 0, 19)])
		scroll.set_deferred("scroll_vertical", old_scroll)

# ------------------------------------------------------------------------------ analyzer
## Bars of damage (orange) and healing (green) per minute, oldest on the left (lot L7).
class MinuteChart extends Control:
	var dpm: Array = []
	var hpm: Array = []
	func _init() -> void:
		custom_minimum_size = Vector2(220, 46)
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), UiKit.C_SLOT_DARK)
		draw_rect(Rect2(Vector2.ZERO, size), UiKit.C_FRAME_GOLD_DK, false, 1.0)
		var top := 1
		for v in dpm + hpm:
			top = maxi(top, int(v))
		var n := maxi(1, maxi(dpm.size(), hpm.size()))
		var bw := (size.x - 6) / n
		for i in n:
			var x := 3 + i * bw
			var d := float(dpm[i]) if i < dpm.size() else 0.0
			var h := float(hpm[i]) if i < hpm.size() else 0.0
			var hd := (size.y - 6) * d / top
			var hh := (size.y - 6) * h / top
			draw_rect(Rect2(x + 1, size.y - 3 - hd, bw * 0.45, hd), Color(0.95, 0.55, 0.3))
			draw_rect(Rect2(x + 1 + bw * 0.48, size.y - 3 - hh, bw * 0.4, hh), Color(0.4, 0.9, 0.45))

class AnalyzerWindow extends GameWindow:
	var party_mode := false
	var _acc := 0.0
	func _init(p_gc: Node) -> void:
		super(p_gc, "Hunt Analyzer", Vector2(260, 300), "analyzer")
		_request()
		refresh()
	func _request() -> void:
		send({"t": Proto.C_ANALYZER_GET, "party": party_mode})
	func _process(delta: float) -> void:
		_acc += delta
		if _acc > 2.0:
			_acc = 0.0
			_request()
	func on_state_changed(w: String) -> void:
		if w == "analyzer": refresh()
	## Lot L7: the loot at NPC value or at the market's 30-day average (kept for the session).
	static var price_market := false
	func _stats(s: Dictionary, header: String) -> void:
		text(header, 8, UiKit.C_ACCENT)
		var market_v := int(s.get("loot_value_market", -1))
		if market_v >= 0 and not party_mode:
			var pb := UiKit.button("Price: market" if price_market else "Price: NPC", func(): price_market = not price_market; refresh(), 0, 15)
			pb.name = "AnPrice"
			pb.tooltip_text = "Loot at the NPC value, or at the market's 30-day average price"
			body.add_child(pb)
			if price_market:
				s = s.duplicate()
				s["balance"] = int(s.get("balance", 0)) - int(s.get("loot_value", 0)) + market_v
				s["loot_value"] = market_v
		# D-080: one figure per line, label and value apart (was four figures in one row)
		var bal0 := int(s.get("balance", 0))
		stats([[Lang.t("Session"), UiKit.fmt_ms(int(s.get("elapsed_ms", 0)))],
			[Lang.t("Experience"), "%s  (%s/h)" % [UiKit.fmt_num(int(s.get("xp", 0))), UiKit.fmt_num(int(s.get("xp_h", 0)))]],
			[Lang.t("Kills"), UiKit.fmt_num(int(s.get("kill_count", 0)))],
			[Lang.t("Loot"), Lang.t("%s + %s gold" % [UiKit.fmt_num(int(s.get("loot_value", 0))), UiKit.fmt_num(int(s.get("gold", 0)))])],
			[Lang.t("Supplies"), UiKit.fmt_num(int(s.get("supply_cost", 0)))],
			[Lang.t("Balance"), "%s  (%s/h)" % [UiKit.fmt_num(bal0), UiKit.fmt_num(int(s.get("balance_h", 0)))], UiKit.C_GOOD if bal0 >= 0 else UiKit.C_BAD],
			[Lang.t("Damage dealt"), UiKit.fmt_num(int(s.get("damage_dealt", 0)))],
			[Lang.t("Damage taken"), UiKit.fmt_num(int(s.get("damage_taken", 0)))],
			[Lang.t("Healing"), UiKit.fmt_num(int(s.get("healing", 0)))],
			[Lang.t("Deaths"), str(int(s.get("deaths", 0)))]])
		if not party_mode:
			var me := state().me
			var left := int(me.get("xp_next", 0)) - int(me.get("xp", 0))
			var xph := int(s.get("xp_h", 0))
			if xph > 0 and left > 0:
				var mins := ceili(left * 60.0 / xph)
				text("Next level in ~%s at this pace" % ("%d min" % mins if mins < 120 else "%.1f h" % (mins / 60.0)), 7, UiKit.C_ACCENT)
		# per-minute damage and healing (last 10 minutes) with the session's best minute (lot L7)
		if s.has("dpm") and not party_mode:
			var ch := MinuteChart.new()
			ch.name = "AnChart"
			ch.dpm = s.get("dpm", [])
			ch.hpm = s.get("hpm", [])
			body.add_child(ch)
			text(Lang.t("Best minute: %s damage, %s healing" % [UiKit.fmt_num(int(s.get("best_dpm", 0))), UiKit.fmt_num(int(s.get("best_hpm", 0)))]), 7, UiKit.C_MUTED)
		var drops: Array = s.get("drops", [])
		if not drops.is_empty() and not party_mode:
			var dp: PackedStringArray = []
			for e in drops.slice(-6):
				dp.append("%s x%d (%s)" % [GameWindow.item_name(str(e["id"])), int(e["n"]), UiKit.fmt_ms(int(e["at"]))])
			var dl := UiKit.label(Lang.t("Valuable drops: ") + ", ".join(dp), 7, UiKit.C_ACCENT)
			dl.name = "AnDrops"
			dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			dl.custom_minimum_size.x = custom_minimum_size.x - 30
			dl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			body.add_child(dl)
		var kills: Dictionary = s.get("kills", {})
		if not kills.is_empty():
			var parts: PackedStringArray = []
			for k in kills: parts.append("%s x%d" % [k, int(kills[k])])
			text("Creatures: " + ", ".join(parts), 7, UiKit.C_MUTED)
		var sup: Dictionary = s.get("supplies", {})
		if not sup.is_empty():
			var parts2: PackedStringArray = []
			for k in sup: parts2.append("%s x%d" % [GameWindow.item_name(k), int(sup[k])])
			text("Used: " + ", ".join(parts2), 7, UiKit.C_MUTED)
		var loot: Dictionary = s.get("loot", {})
		if not loot.is_empty():
			var parts3: PackedStringArray = []
			for k in loot: parts3.append("%s x%d" % [GameWindow.item_name(k), int(loot[k])])
			text("Looted: " + ", ".join(parts3), 7, UiKit.C_MUTED)
	## Loot split: everyone ends with the same profit (party balance / members). Whoever is
	## above the share pays whoever is below it (greedy, fewest transfers).
	func _split(members: Array) -> void:
		if members.size() < 2:
			return
		var r := split_transfers(members)
		text("LOOT SPLIT: %s each" % UiKit.fmt_num(int(r["share"])), 8, UiKit.C_ACCENT)
		for t in r["transfers"]:
			text("  %s pays %s %s gold" % [t[0], t[1], UiKit.fmt_num(int(t[2]))], 7)
		if r["transfers"].is_empty():
			text("  Already even.", 7, UiKit.C_MUTED)

	## {share, transfers: [[payer, receiver, gold], ...]} from the members' balances.
	static func split_transfers(members: Array) -> Dictionary:
		var total := 0
		for m in members:
			total += int(m["stats"].get("balance", 0))
		var share := total / maxi(1, members.size())
		var payers: Array = []
		var takers: Array = []
		for m in members:
			var diff := int(m["stats"].get("balance", 0)) - share
			if diff > 0: payers.append([str(m["name"]), diff])
			elif diff < 0: takers.append([str(m["name"]), -diff])
		var out: Array = []
		var i := 0
		var j := 0
		while i < payers.size() and j < takers.size():
			var n := mini(int(payers[i][1]), int(takers[j][1]))
			if n > 0:
				out.append([payers[i][0], takers[j][0], n])
			payers[i][1] = int(payers[i][1]) - n
			takers[j][1] = int(takers[j][1]) - n
			if int(payers[i][1]) <= 0: i += 1
			if int(takers[j][1]) <= 0: j += 1
		return {"share": share, "transfers": out}

	func refresh() -> void:
		UiKit.clear(body)
		row([UiKit.button("Personal", func(): party_mode = false; _request(), 60, 15), UiKit.button("Party", func(): party_mode = true; _request(), 60, 15),
			UiKit.button("Reset", func(): send({"t": Proto.C_ANALYZER_RESET, "party": party_mode}), 50, 15)])
		var a := state().analyzer
		if party_mode:
			if not a.has("party"):
				text("You are not in a party.", 8, UiKit.C_MUTED)
				return
			_stats(a["party"]["total"], "PARTY TOTAL")
			_split(a["party"]["members"])
			for m in a["party"]["members"]:
				_stats(m["stats"], str(m["name"]))
		elif a.has("personal"):
			_stats(a["personal"], "PERSONAL")

# ------------------------------------------------------------------------------ NPC / shop / quests
class NpcWindow extends GameWindow:
	var tab := "talk"
	## A topic key as the player says it: "where am i?" -> "Where am I?".
	static func spoken(key: String) -> String:
		var words := key.split(" ")
		for i in words.size():
			if words[i] == "i" or words[i].begins_with("i?") or words[i] == "i'm":
				words[i] = "I" + words[i].substr(1)
		var out := " ".join(words)
		return out.substr(0, 1).to_upper() + out.substr(1)
	func _init(p_gc: Node) -> void:
		super(p_gc, "NPC", Vector2(300, 280) if UiKit.text_boost == 0 else Vector2(400, 400), "npc")
		auto_height = true                   # as tall as the conversation (D-080)
		refresh()
	func on_state_changed(w: String) -> void:
		if w == "npc":
			if state().npc.is_empty():
				close()
			else:
				refresh()
		elif w in ["inv", "self"] and tab in ["trade", "bank"]:
			refresh()
	func _npc_id() -> int:
		return int(state().npc.get("npc", 0))
	## Walking away ends the conversation (D-083): once the player has moved and the NPC is
	## out of its talk range (or out of sight), the window closes instead of covering the map
	## (the server would refuse its buttons from there anyway). An NPC that wanders a step
	## while the player stands still does not close it.
	var _acc := 0.0
	var _from := Vector2i(-99999, -99999)
	var _speech_h := 0.0
	var _speech_npc := 0
	var _speech: Label = null
	## Measured once the window has its final width and height (not while it is being laid out).
	func _after_fit() -> void:
		if is_instance_valid(_speech):
			_speech_h = maxf(_speech_h, _speech.size.y)
	func _process(delta: float) -> void:
		_acc += delta
		if _acc < 0.25:
			return
		_acc = 0.0
		if gone():
			state().npc = {}
			close()
	func gone() -> bool:
		var st := state()
		if st.npc.is_empty():
			return false
		var me := st.my_tile()
		if _from.x == -99999:
			_from = me
		if me == _from:
			return false
		var e: Dictionary = st.entities.get(_npc_id(), {})
		if e.is_empty():
			return true
		var d: Defs.NpcDefinition = GameData.get_instance().npcs.get(str(e.get("npc", "")))
		var reach := d.talk_range if d else 3
		return GridUtil.dist(me, Vector2i(int(e.get("x", 0)), int(e.get("y", 0)))) > reach
	## Art review 2026-10-22, item 15: whoever speaks gets a face beside the words. The NPC's own
	## sprite (frame 0) at 3x in a bronze frame of 52 px, the speech beside it. No new art.
	func _add_portrait(speech: Label) -> void:
		var e: Dictionary = state().entities.get(_npc_id(), {})
		var d: Defs.NpcDefinition = GameData.get_instance().npcs.get(str(e.get("npc", "")))
		if d == null or d.sprite == "" or not AssetRegistry.exists("npcs", d.sprite):
			return
		var frame := PanelContainer.new()
		frame.add_theme_stylebox_override("panel", UiKit.box(UiKit.C_SLOT, UiKit.C_FRAME_GOLD, 1, 2, 1))
		frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		frame.add_child(UiKit.icon(UiKit.frame_tex("npcs", d.sprite), 48))
		var at := speech.get_index()
		body.remove_child(speech)
		speech.custom_minimum_size.x = maxf(60.0, speech.custom_minimum_size.x - 60.0)
		speech.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row := UiKit.hbox([frame, speech])
		row.add_theme_constant_override("separation", 8)
		body.add_child(row)
		body.move_child(row, at)
	func refresh() -> void:
		UiKit.clear(body)
		var n := state().npc
		if n.is_empty():
			return
		# D-080: three parts that never mix: what the NPC says (its name is the title), what the
		# player can answer (questions and subjects, as dialogue lines) and what can be done
		# (trade, quests, bank, hunting tasks, goodbye), under a rule.
		title_label.text = str(n.get("name", "NPC"))
		var speech := text(str(n.get("text", "")), 9)
		speech.add_theme_color_override("font_color", Color(0.96, 0.93, 0.86))
		# D-083: the speech keeps the height of the longest line said in this conversation, so
		# a shorter answer does not pull the answers up under the pointer
		if _npc_id() != _speech_npc:
			_speech_npc = _npc_id()
			_speech_h = 0.0
		speech.custom_minimum_size.y = _speech_h
		_speech = speech
		_add_portrait(speech)
		var replies: Array = []
		for t in n.get("topics", []):
			if str(t).ends_with("?"):
				replies.append([str(t), Lang.t(NpcWindow.spoken(str(t)))])
		for t in n.get("topics", []):
			if not str(t).ends_with("?"):
				replies.append([str(t), Lang.t("Ask about %s" % Lang.t(str(t).capitalize()))])
		if not replies.is_empty() and tab == "talk":
			text("Your answer", 7, UiKit.C_MUTED)
			for r in replies:
				var key: String = r[0]
				var q := UiKit.button("›  " + str(r[1]), func(): tab = "talk"; send({"t": Proto.C_NPC_TALK, "npc": _npc_id(), "topic": key}), 0, 18)
				q.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
				q.alignment = HORIZONTAL_ALIGNMENT_LEFT
				q.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				q.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				q.add_theme_color_override("font_color", Color(0.75, 0.88, 1.0))
				body.add_child(q)
		body.add_child(UiKit.thread_rule())
		var topics: Array = []
		if tab != "talk":
			topics.append(UiKit.button("Back to the conversation", func(): tab = "talk"; refresh(), 0, 15))
		if n.get("has_shop", false):
			topics.append(UiKit.button("Trade", func(): tab = "trade"; send({"t": Proto.C_NPC_TALK, "npc": _npc_id(), "topic": "trade"}), 0, 15))
		if not n.get("quests", []).is_empty():
			topics.append(UiKit.button("Quests", func(): tab = "quest"; refresh(), 0, 15))
		if n.get("bank", false):
			topics.append(UiKit.button("Change money", func(): tab = "bank"; refresh(), 0, 15))
		if n.get("hunt", false):
			var nid := _npc_id()
			topics.append(UiKit.button("Hunting tasks", func(): close(); gc.hud.open_window("hunt", nid), 0, 15))
		var bye := UiKit.button("Bye", func(): send({"t": Proto.C_NPC_TALK, "npc": _npc_id(), "topic": "bye"}), 0, 15)
		bye.add_theme_color_override("font_color", UiKit.C_MUTED)
		topics.append(bye)
		flow(topics)
		fit_to_content()
		if tab == "bank" and n.get("bank", false):
			_bank()
		elif tab == "trade" and n.has("shop"):
			var shop: Dictionary = n["shop"]
			row([UiKit.icon(AssetRegistry.texture("items", "gold_mark"), 16),
				UiKit.label("You carry %s gold" % UiKit.fmt_num(int(state().inv.get("gold", 0))), 8, UiKit.C_ACCENT),
				UiKit.label("  +  %s in the bank" % UiKit.fmt_num(int(state().me.get("bank", 0))), 7, UiKit.C_MUTED)])
			if not shop.get("sells", []).is_empty():
				text("Buy", 8, UiKit.C_MUTED)
				var myvoc := str(state().me.get("voc", ""))
				for it in shop["sells"]:
					var iid := str(it["id"])
					var idef := GameData.get_instance().item(iid)
					if idef and idef.type == "training" and not idef.allowed_for(myvoc) and not state().gm_on("all"):
						continue                     # training gear of another vocation's specialty
					var sub := "Level %d" % int(it["level"]) if int(it.get("level", 0)) > 0 else ""
					var buy_btns: Array = [
						UiKit.button("x1", func(): send({"t": Proto.C_SHOP_BUY, "npc": _npc_id(), "item": iid, "count": 1}), 26, 16),
						UiKit.button("x10", func(): send({"t": Proto.C_SHOP_BUY, "npc": _npc_id(), "item": iid, "count": 10}), 30, 16)]
					buy_btns[0].name = "Buy1_" + iid
					if idef and idef.stackable:
						# any amount from 1 to 100 (lot L5; the server already caps at 100)
						var qty := SpinBox.new()
						qty.name = "Qty_" + iid
						qty.min_value = 1
						qty.max_value = 100
						qty.value = 25
						qty.custom_minimum_size = Vector2(52, 16)
						qty.focus_mode = Control.FOCUS_CLICK
						var qb := UiKit.button("Buy", func(): send({"t": Proto.C_SHOP_BUY, "npc": _npc_id(), "item": iid, "count": int(qty.value)}), 34, 16)
						qb.name = "BuyQty_" + iid
						buy_btns.append_array([qty, qb])
					_shop_row(iid, str(it["name"]), sub, int(it["price"]), buy_btns)
			if not shop.get("buys", []).is_empty():
				var any := false
				for it in shop["buys"]:
					var iid2 := str(it["id"])
					var have := state().item_count(iid2)
					if have <= 0: continue
					if not any:
						text("Sell", 8, UiKit.C_MUTED)
						any = true
					_shop_row(iid2, str(it["name"]), "You have %d" % have, int(it["value"]), [
						UiKit.button("x1", func(): send({"t": Proto.C_SHOP_SELL, "npc": _npc_id(), "item": iid2, "count": 1}), 26, 16),
						UiKit.button("All", func(): send({"t": Proto.C_SHOP_SELL, "npc": _npc_id(), "item": iid2, "count": 0}), 30, 16)])
		elif tab == "quest":
			for q in n.get("quests", []):
				var qid := str(q["id"])
				var st := str(q["state"])
				text("%s  [%s]" % [q["name"], st], 8, UiKit.C_ACCENT)
				text(str(q.get("description", "")), 7, UiKit.C_MUTED)
				if q.get("can_accept", false):
					row([UiKit.button("Accept", func(): send({"t": Proto.C_QUEST_ACCEPT, "npc": _npc_id(), "quest": qid}), 60, 15)])
				elif q.get("can_turn_in", false):
					row([UiKit.button("Turn in", func(): send({"t": Proto.C_QUEST_TURN_IN, "npc": _npc_id(), "quest": qid}), 60, 15)])
				elif st == "none":
					text("Requires level %d." % int(q.get("level_req", 0)), 7, UiKit.C_BAD)
				elif int(q.get("ready_in", 0)) > 0:
					text("Available again in %dh %02dm." % [int(q["ready_in"]) / 3600, int(q["ready_in"]) % 3600 / 60], 7, UiKit.C_MUTED)
	## One shop line: the item at 2x (hover for its card), its name and a detail line, the
	## price aligned on the right, then the buttons.
	func _shop_row(iid: String, name: String, sub: String, price: int, buttons: Array) -> void:
		var d := GameData.get_instance().item(iid)
		var col: Color = ItemSlot.RARITY_COL[maxi(0, ItemSlot.RARITY.find(d.rarity))] if d and d.rarity != "common" else UiKit.C_TEXT
		var info := UiKit.vbox([UiKit.label(name, 8, col)])
		if sub != "":
			info.add_child(UiKit.label(sub, 7, UiKit.C_MUTED))
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		var pr := UiKit.label("%s gold" % UiKit.fmt_num(price), 8, UiKit.C_ACCENT)
		pr.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pr.custom_minimum_size.x = 64
		for b in buttons:
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER      # not stretched to the 2x item's height
		row([ItemSlot.big({"id": iid, "count": 1}, "shop")] + [info, pr] + buttons)

	## Banker (D-060): change 100 coins into 1 of the next, or 1 into 100 of the one below.
	var _amount := ""
	var _to := ""
	func _bank() -> void:
		# ---- account (D-061)
		var bal := int(state().me.get("bank", 0))
		row([UiKit.label("Balance", 8, UiKit.C_TEXT), UiKit.label("%s gold" % UiKit.fmt_num(bal), 9, UiKit.C_ACCENT)])
		var am := LineEdit.new()
		am.placeholder_text = "amount"
		am.text = _amount
		am.custom_minimum_size.x = 90
		am.add_theme_font_size_override("font_size", UiKit.tsz(8))
		am.text_changed.connect(func(t): _amount = t)
		var dep := UiKit.button("Deposit", func(): send({"t": Proto.C_BANK, "npc": _npc_id(), "op": "deposit", "amount": int(_amount)}), 52, 16)
		var depall := UiKit.button("Deposit all", func(): send({"t": Proto.C_BANK, "npc": _npc_id(), "op": "deposit", "amount": 0}), 66, 16)
		var wd := UiKit.button("Withdraw", func(): send({"t": Proto.C_BANK, "npc": _npc_id(), "op": "withdraw", "amount": int(_amount)}), 58, 16)
		row([am, dep, depall, wd])
		var to := LineEdit.new()
		to.placeholder_text = "character name"
		to.text = _to
		to.custom_minimum_size.x = 120
		to.add_theme_font_size_override("font_size", UiKit.tsz(8))
		to.text_changed.connect(func(t): _to = t)
		row([to, UiKit.button("Transfer amount", func(): send({"t": Proto.C_BANK, "npc": _npc_id(), "op": "transfer", "amount": int(_amount), "to": _to}), 100, 16)])
		text("Shops, the forge and the lodge use your balance when the coins you carry are not enough. Market sales are paid into it.", 7, UiKit.C_MUTED)
		# ---- change coins
		text("Change", 8, UiKit.C_ACCENT)
		text("100 Gold Marks = 1 Platinum Mark.  100 Platinum Marks = 1 Crystal Mark.", 7, UiKit.C_MUTED)
		var names := {"gold_mark": "Gold Marks", "platinum_mark": "Platinum Marks", "crystal_mark": "Crystal Marks"}
		for i in Coins.IDS.size():
			var coin: String = Coins.IDS[i]
			var have := state().item_count(coin)
			var info := UiKit.vbox([UiKit.label(str(names[coin]), 8, UiKit.C_TEXT), UiKit.label("You carry %s" % UiKit.fmt_num(have), 7, UiKit.C_MUTED)])
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			info.alignment = BoxContainer.ALIGNMENT_CENTER
			row([ItemSlot.big({"id": coin, "count": maxi(1, have)}, "bank"), info])
			if i < Coins.IDS.size() - 1:
				var up_to: String = Coins.IDS[i + 1]
				_change_row("100 → 1 %s" % str(names[up_to]).trim_suffix("s"), coin, true, have >= 100)
			if i > 0:
				var down_to: String = Coins.IDS[i - 1]
				_change_row("1 → 100 %s" % str(names[down_to]), coin, false, have >= 1)

	func _change_row(label: String, coin: String, up: bool, can: bool) -> void:
		var l := UiKit.label("      " + label, 7, UiKit.C_TEXT if can else UiKit.C_MUTED)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var b1 := UiKit.button("x1", func(): send({"t": Proto.C_BANK_CHANGE, "npc": _npc_id(), "coin": coin, "up": up, "count": 1}), 26, 15)
		var b2 := UiKit.button("All", func(): send({"t": Proto.C_BANK_CHANGE, "npc": _npc_id(), "coin": coin, "up": up, "count": 0}), 30, 15)
		b1.disabled = not can
		b2.disabled = not can
		b1.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b2.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row([l, b1, b2])

	func _fixed(c: Control, w: int) -> Control:
		c.custom_minimum_size.x = w
		return c

# ------------------------------------------------------------------------------ corpse
class CorpseWindow extends GameWindow:
	func _init(p_gc: Node) -> void:
		super(p_gc, "Corpse", Vector2(200, 120), "corpse")
		refresh()
	func on_state_changed(w: String) -> void:
		if w == "corpse":
			if state().corpse.is_empty(): close()
			else: refresh()
	func refresh() -> void:
		UiKit.clear(body)
		var c := state().corpse
		if c.is_empty(): return
		title_label.text = str(c.get("name", "Corpse"))
		var cid := int(c["id"])
		if int(c.get("gold", 0)) > 0:
			row([UiKit.label("%d gold" % int(c["gold"]), 8, UiKit.C_ACCENT), UiKit.button("Take", func(): send({"t": Proto.C_CORPSE_TAKE, "id": cid, "index": -2}), 40, 14)])
		var grid := GridContainer.new()
		grid.columns = 6
		body.add_child(grid)
		var items: Array = c.get("items", [])
		for i in items.size():
			grid.add_child(GameWindow.item_button(items[i], func(): send({"t": Proto.C_CORPSE_TAKE, "id": cid, "index": i})))
		if items.is_empty() and int(c.get("gold", 0)) == 0:
			text("Empty.", 8, UiKit.C_MUTED)
		else:
			row([UiKit.button("Take all", func(): send({"t": Proto.C_CORPSE_TAKE, "id": cid, "index": -1}), 70, 16)])

# ------------------------------------------------------------------------------ storage
class StorageWindow extends GameWindow:
	## Depot: drag between the depot and the backpack (tap also moves the whole stack).
	func _init(p_gc: Node) -> void:
		super(p_gc, "Depot", Vector2(292, 226), "storage")
		dock = "right"
		refresh()
	func on_state_changed(w: String) -> void:
		if w in ["storage", "inv"]: refresh()
	func _grid(cols: int) -> GridContainer:
		var g := GridContainer.new()
		g.columns = cols
		g.add_theme_constant_override("h_separation", 1)
		g.add_theme_constant_override("v_separation", 1)
		body.add_child(g)
		return g
	func refresh() -> void:
		UiKit.clear(body)
		var st := state().storage
		var items: Array = st.get("items", [])
		var cap := int(st.get("slots", 60))
		var head := UiKit.label("Depot  %d/%d   (drag or tap to move)" % [items.size(), cap], 8, UiKit.C_ACCENT)
		head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row([head, UiKit.button("Market", func(): close(); gc.hud.open_window("market"), 50, 15)])
		var g := _grid(12)
		for i in maxi(items.size() + 1, mini(cap, 24)):
			var s2: Dictionary = items[i] if i < items.size() else {}
			var c := ItemSlot.new(s2, "store", i)
			c.accepts = func(d): return d["src"] == "inv"
			c.dropped = func(d): send({"t": Proto.C_STORAGE_DEPOSIT, "inv": int(d["index"]), "count": 0})
			if not s2.is_empty():
				c.tapped.connect(func(_c): send({"t": Proto.C_STORAGE_WITHDRAW, "index": i, "count": 0}))
			g.add_child(c)
		var inv: Array = state().inv.get("items", [])
		text("Backpack  %d/%d" % [inv.size(), int(state().inv.get("slots", 30))], 8, UiKit.C_ACCENT)
		var g2 := _grid(12)
		for i in int(state().inv.get("slots", 30)):
			var s3: Dictionary = inv[i] if i < inv.size() else {}
			var c2 := ItemSlot.new(s3, "inv", i)
			c2.accepts = func(d): return d["src"] == "store"
			c2.dropped = func(d): send({"t": Proto.C_STORAGE_WITHDRAW, "index": int(d["index"]), "count": 0})
			if not s3.is_empty():
				c2.tapped.connect(func(_c): send({"t": Proto.C_STORAGE_DEPOSIT, "inv": i, "count": 0}))
			g2.add_child(c2)

# ------------------------------------------------------------------------------ party
class PartyWindow extends GameWindow:
	func _init(p_gc: Node) -> void:
		super(p_gc, "Party", Vector2(270, 220), "party")
		refresh()
	func on_state_changed(w: String) -> void:
		if w in ["party", "party_list", "self"]: refresh()
	func refresh() -> void:
		UiKit.clear(body)
		var s := state()
		for inviter in s.pending_invites.keys():
			var iid := int(inviter)
			row([UiKit.label("Invite from %s" % s.pending_invites[inviter], 8, UiKit.C_ACCENT),
				UiKit.button("Accept", func(): send({"t": Proto.C_PARTY_ACCEPT, "id": iid}); s.pending_invites.erase(iid); refresh(), 44, 14),
				UiKit.button("Decline", func(): send({"t": Proto.C_PARTY_DECLINE, "id": iid}); s.pending_invites.erase(iid); refresh(), 44, 14)])
		var my_name := str(s.me.get("name", ""))
		var finder := UiKit.button("Find a group", func(): gc.hud.open_window("lfg"), 90, 15)   # the group board (D-117)
		finder.name = "PartyFindGroup"
		TicketWindow.highlight(finder)
		body.add_child(finder)
		if s.party == null:
			text("You are not in a party. Invite a nearby player:", 8, UiKit.C_MUTED)
		else:
			var p: Dictionary = s.party
			var leader := str(p.get("leader", "")) == my_name
			var st := str(p.get("shared_state", "OFF"))
			text("Leader: %s    Shared XP: %s" % [p.get("leader", ""), st], 8, UiKit.C_ACCENT)
			for r in p.get("shared_reasons", []):
				text("  %s — %s" % [r["name"], {"level": "level too low (needs 2/3 of highest)", "distance": "too far from leader (30 tiles)", "inactive": "no recent participation (120 s)", "offline": "offline", "dead": "dead"}.get(str(r["reason"]), r["reason"])], 7, UiKit.C_BAD)
			if leader:
				row([UiKit.button("Shared XP: " + ("ON" if p.get("shared_enabled", false) else "OFF"), func(): send({"t": Proto.C_PARTY_SHARED, "on": not p.get("shared_enabled", false)}), 100, 15),
					UiKit.button("Disband", func(): send({"t": Proto.C_PARTY_DISBAND}), 50, 15)])
			row([UiKit.button("Leave", func(): send({"t": Proto.C_PARTY_LEAVE}), 50, 15),
				UiKit.button("Party Analyzer", func(): gc.hud.open_window("analyzer"); gc.hud.windows["analyzer"].party_mode = true, 80, 15)])
			for m in s.party_list:
				var mid := int(m.get("id", 0))
				if str(m.get("name", "")) == my_name: continue
				var acts: Array = [UiKit.label("%s L%d %s %s" % [m["name"], int(m.get("level", 0)), str(m.get("voc", "")).substr(0, 3), "" if m.get("online", false) else "(off)"], 7)]
				if mid != 0:
					acts.append(UiKit.button("Follow", func(): send({"t": Proto.C_FOLLOW, "id": mid}), 36, 13))
					acts.append(UiKit.button("Heal tgt", func(): gc.set_friendly_target(mid), 40, 13))
					if leader:
						acts.append(UiKit.button("Lead", func(): send({"t": Proto.C_PARTY_PASS, "id": mid}), 28, 13))
						acts.append(UiKit.button("Kick", func(): send({"t": Proto.C_PARTY_KICK, "id": mid}), 28, 13))
				flow(acts)
		if s.party == null or str(s.party.get("leader", "")) == my_name:
			for e in s.entities.values():
				if str(e.get("k", "")) != "p" or int(e["id"]) == s.player_id: continue
				if s.party != null and int(e.get("pt", 0)) == int(s.party.get("id", -1)): continue
				var pid := int(e["id"])
				row([UiKit.label("%s (L%d)" % [e.get("n", ""), int(e.get("lvl", 0))], 8), UiKit.button("Invite", func(): send({"t": Proto.C_PARTY_INVITE, "id": pid}), 44, 14)])

# ------------------------------------------------------------------------------ training dummy
class TrainingWindow extends GameWindow:
	var obj_id := 0
	func _init(p_gc: Node, p_obj: int) -> void:
		obj_id = p_obj
		super(p_gc, "Training Dummy", Vector2(220, 150), "training")
		refresh()
	func on_state_changed(w: String) -> void:
		if w in ["inv", "training"]: refresh()
	func refresh() -> void:
		UiKit.clear(body)
		var t := state().training
		if not t.is_empty():
			var sk := str(t.get("skill", ""))
			var sd = GameData.get_instance().skills.get(sk)
			text("Training: %s %d" % [sd.name if sd else sk.capitalize(), int(t.get("level", 0))], 8, UiKit.C_ACCENT)
			var bar := UiKit.bar(Color(0.5, 0.8, 1), 150, 7)
			bar.value = int(t.get("pct", 0))
			row([bar, UiKit.label("%d%%" % int(t.get("pct", 0)), 7, UiKit.C_TEXT)])
			text("%d charges left" % int(t.get("charges", 0)), 7, UiKit.C_MUTED)
			row([UiKit.button("Stop", func(): send({"t": Proto.C_TRAIN_STOP}), 60, 16)])
			text("Moving, casting or attacking also stops training.", 7, UiKit.C_MUTED)
			return
		var any := false
		var items: Array = state().inv.get("items", [])
		for i in items.size():
			var d := GameData.get_instance().item(str(items[i]["id"]))
			if d == null or d.training == null: continue
			any = true
			row([ItemSlot.new(items[i], "train", i), UiKit.label("%s (%d ch.)" % [d.name, int(items[i].get("charges", 0))], 8),
				UiKit.button("Train", func(): send({"t": Proto.C_TRAIN_START, "obj": obj_id, "inv": i}), 44, 14)])
		if not any:
			text("You need a training item. Master Oren (trainer) sells them.", 8, UiKit.C_MUTED)
			# a newcomer clicks these first (they stand by the arrival): point at the free ones
			text("To practise for free, hit the straw dummies in the training yard, east of the square.", 8, UiKit.C_ACCENT)

# ------------------------------------------------------------------------------ offline training
class OfflineTrainingWindow extends GameWindow:
	var obj_id := 0
	func _init(p_gc: Node, p_obj: int) -> void:
		obj_id = p_obj
		super(p_gc, "Training Statue", Vector2(240, 170) if UiKit.text_boost == 0 else Vector2(320, 230), "offline")
		auto_height = true               # the Premium line (D-104) made it scroll: as tall as its content
		refresh()
	func refresh() -> void:
		call_deferred("fit_to_content")
		UiKit.clear(body)
		var mins := int(state().me.get("offline_min", 0))
		text("Choose a skill and log out. Progress is computed when you return (min. 10 minutes, max. 12 hours). Available: %d:%02d" % [mins / 60, mins % 60], 7)
		text("A Premium benefit: Premium accounts train here with 5% more progress.", 7, CashShopWindow.GOLD)
		for s in [["sword", "Sword + Shielding"], ["axe", "Axe + Shielding"], ["club", "Club + Shielding"], ["distance", "Distance + Shielding"], ["magic", "Magic Level"], ["shielding", "Shielding"]]:
			var sid: String = s[0]
			body.add_child(UiKit.button(s[1], func(): send({"t": Proto.C_OFFLINE_TRAIN, "obj": obj_id, "skill": sid}), 180, 15))

# ------------------------------------------------------------------------------ generic message
class MessageWindow extends GameWindow:
	func _init(p_gc: Node, title: String, lines: Array, id := "message") -> void:
		# room for wrapped lines (about two rows each) and the OK button
		var row := 22 if UiKit.text_boost == 0 else 34     # PC text is bigger
		super(p_gc, title, Vector2(300, 60 + row * lines.size()), id)
		for l in lines:
			text(str(l), 8)
		body.add_child(UiKit.button("OK", close, 60, 16))
	## A sign's text (D-084): it closes once the player walks away from where it was read.
	var _origin := Vector2i(-99999, -99999)
	var _acc := 0.0
	func close_when_far(at: Vector2i) -> void:
		_origin = at
	func _process(delta: float) -> void:
		if _origin.x == -99999:
			return
		_acc += delta
		if _acc >= 0.25:
			_acc = 0.0
			if GridUtil.dist(state().my_tile(), _origin) > 3:
				close()

# ------------------------------------------------------------------------------ player actions
class PlayerActionsWindow extends GameWindow:
	func _init(p_gc: Node, e: Dictionary) -> void:
		super(p_gc, str(e.get("n", "Player")), Vector2(170, 170), "player_actions")
		var pid := int(e["id"])
		text("Level %d %s" % [int(e.get("lvl", 0)), str(e.get("voc", "")).capitalize()], 8, UiKit.C_MUTED)
		body.add_child(UiKit.button("Invite to party", func(): send({"t": Proto.C_PARTY_INVITE, "id": pid}); close(), 150, 15))
		body.add_child(UiKit.button("Follow", func(): send({"t": Proto.C_FOLLOW, "id": pid}); close(), 150, 15))
		body.add_child(UiKit.button("Set as heal target", func(): gc.set_friendly_target(pid); close(), 150, 15))
		var pname := str(e.get("n", ""))
		body.add_child(UiKit.button("Private message", func(): gc.hud.start_private_message(pname); close(), 150, 15))
		var tb := UiKit.button("Trade", func(): send({"t": Proto.C_TRADE, "op": "request", "id": pid}); close(), 150, 15)
		tb.name = "PlayerTrade"
		body.add_child(tb)
		body.add_child(UiKit.button("Ignore", func(): send({"t": Proto.C_FRIENDS, "op": "ignore", "name": pname}); close(), 150, 15))
