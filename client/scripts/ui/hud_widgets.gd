class_name HudWidgets
extends RefCounted
## Small always-on HUD widgets drawn directly (cheap on mobile): vitals, target frame,
## minimap, training bar.

## Top-left: portrait + level badge, name, HP / MP bars, XP and stamina, then a row of
## status icons (battle lock, protection zone, active buffs with seconds left).
class Vitals extends Control:
	const BUFF_ICON := {"speed": "quick_step", "mana_shield": "mana_ward", "damage_taken_pct": "iron_bastion",
		"weapon_damage_pct": "battle_fury", "distance_damage_pct": "eagle_eye", "melee_skill": "rally",
		"shielding_skill": "shield_wall", "magic_skill": "arcane_chorus", "hp_regen": "blessing", "armor": "iron_bastion",
		"slow": "conjure_binding_rune",                 # slowed by a boss's charge (D-087) or swamp roots
		"poison": "conjure_venom_bomb"}                 # a running poison (D-089)
	var state: ClientState
	var _acc := 0.0
	var trail := BarTrail.new()
	func _init(s: ClientState) -> void:
		state = s
		custom_minimum_size = Vector2(154, 58)
		size = custom_minimum_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		state.changed.connect(func(w): if w == "self": queue_redraw())
	func _process(delta: float) -> void:
		_acc += delta
		if trail.step(state.me, delta) or _acc > 0.5 or BarTrail.low_hp(state.me):
			_acc = 0.0
			queue_redraw()        # bar trails, buff timers and PZ state
	func _in_pz() -> bool:
		var md: Defs.MapDefinition = GameData.get_instance().maps.get(state.map_id)
		if md == null:
			return false
		var t := GameData.get_instance().tile_for_symbol(md.char_at(state.my_tile()))
		return t != null and (t.pz or GameData.get_instance().extra_pz(md.id, state.my_tile()))
	## PC layout C: the panel takes the column's width and grows with it (launch review
	## 2026-11-04: on 1920x1080 the bars were 9 px tall with 8 px numbers). 154 = the design size.
	func fit(w: float) -> void:
		w = maxf(154.0, floorf(w))
		var h := roundf(58.0 * _scale_for(w))
		if size != Vector2(w, h):
			custom_minimum_size = Vector2(w, h)
			size = custom_minimum_size
			queue_redraw()
	static func _scale_for(w: float) -> float:
		var k := clampf(w / 154.0, 1.0, 1.9)
		var pk := 2 if k >= 1.45 else 1           # the portrait grows only at a whole scale
		return (32.0 * pk + 10.0) / 42.0 if pk == 2 else 1.0 + (k - 1.0) * 0.5
	func _draw() -> void:
		var m := state.me
		if m.is_empty():
			return
		var f := ThemeDB.fallback_font
		var s := _scale_for(size.x)               # 1 at the design size
		var pk := 2 if s >= 1.45 else 1
		var fh := roundf(42.0 * s)
		var fs := roundi(UiKit.tsz_hud(7) * s)     # name and bar values
		UiKit.draw_frame(self, Rect2(0, 0, size.x, fh))
		# portrait
		var pr := Rect2(4, 4, 32 * pk + 2, 32 * pk + 2)
		pr.position.y = roundf((fh - pr.size.y) / 2.0)
		draw_rect(pr, Color(0.12, 0.1, 0.14))
		draw_rect(pr, Color(0, 0, 0, 0.9), false, 1.0)
		var vd: Defs.VocationDefinition = GameData.get_instance().vocations.get(str(m.get("voc", "")))
		if vd:
			var tex := AssetRegistry.texture("characters", str(m.get("spr", vd.sprite)))     # the outfit worn
			draw_texture_rect_region(tex, Rect2(pr.position + Vector2(1, 1), Vector2(32, 32) * pk), UiKit.first_frame(tex))
		# level badge
		var lv := str(int(m.get("level", 1)))
		var lfs := roundi(UiKit.tsz_hud(7) * s)
		var bw := maxf(14.0, 5.0 * lv.length() + 6.0) * s
		var bh := roundf(10.0 * s)
		var br := Rect2(pr.end.x - bw + 3, pr.end.y - bh + 2, bw, bh)
		draw_rect(br, Color(0.12, 0.08, 0.04))
		draw_rect(br, UiKit.C_FRAME_GOLD, false, 1.0)
		draw_string_outline(f, Vector2(br.position.x, br.end.y - 2 * s), lv, HORIZONTAL_ALIGNMENT_CENTER, br.size.x, lfs, 2, Color(0, 0, 0))
		draw_string(f, Vector2(br.position.x, br.end.y - 2 * s), lv, HORIZONTAL_ALIGNMENT_CENTER, br.size.x, lfs, UiKit.C_ACCENT)
		# name + bars (the design rows at y 10 / 12 / 22 / 32 / 37 of a 42 px frame, scaled)
		var x0 := pr.end.x + 6
		var bw2 := size.x - x0 - 5
		draw_string_outline(f, Vector2(x0, roundf(10 * s)), str(m.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, bw2, fs, 2, Color(0, 0, 0, 0.9))
		draw_string(f, Vector2(x0, roundf(10 * s)), str(m.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, bw2, fs, UiKit.C_TEXT)
		var hp := float(m.get("hp", 0)); var mhp := maxf(1, float(m.get("max_hp", 1)))
		var mp := float(m.get("mana", 0)); var mmp := maxf(1, float(m.get("max_mana", 1)))
		var bh2 := roundf(9 * s)
		UiKit.draw_bar(self, Rect2(x0, roundf(12 * s), bw2, bh2), hp / mhp, UiKit.C_HP, "%d / %d" % [hp, mhp], roundi(7 * s), trail.hp)
		UiKit.draw_bar(self, Rect2(x0, roundf(22 * s), bw2, bh2), mp / mmp, UiKit.C_MP, "%d / %d" % [mp, mmp], roundi(7 * s), trail.mp)
		var xc := float(m.get("xp_cur", 0)); var xn := float(m.get("xp_next", 1))
		var xf := clampf((float(m.get("xp", 0)) - xc) / maxf(1, xn - xc), 0.0, 1.0)
		var pw := roundf(22 * s)
		UiKit.draw_bar(self, Rect2(x0, roundf(32 * s), bw2 - pw, roundf(4 * s)), xf, UiKit.C_XP)
		draw_string(f, Vector2(size.x - pw - 4, roundf(37 * s)), "%d%%" % int(xf * 100), HORIZONTAL_ALIGNMENT_RIGHT, pw - 1, roundi(UiKit.tsz_hud(6) * s), UiKit.C_XP)
		var st := int(m.get("stamina", 0))
		var scol := UiKit.C_ST if st > 2400 else (Color(0.9, 0.85, 0.3) if st >= 840 else UiKit.C_BAD)
		UiKit.draw_bar(self, Rect2(x0, roundf(37 * s), bw2 - pw, roundf(3 * s)), st / 2520.0, scol)
		# status row
		var icons: Array = []
		if bool(m.get("battle", false)): icons.append(["ui", "status_battle", ""])
		if _in_pz(): icons.append(["ui", "status_pz", ""])
		var buffs: Dictionary = m.get("buffs", {})
		for stat in buffs:
			icons.append(["skills", BUFF_ICON.get(stat, "quick_step"), str(ceili(int(buffs[stat]) / 1000.0))])
		var x := 2.0
		var isz := roundf(13 * s)
		for ic in icons:
			var r := Rect2(x, fh + 2, isz, isz)
			draw_rect(r, Color(0.05, 0.04, 0.07, 0.8))
			draw_texture_rect(AssetRegistry.texture(ic[0], ic[1]), r.grow(-1), false)
			draw_rect(r, UiKit.C_FRAME_GOLD_DK, false, 1.0)
			if ic[2] != "":
				draw_string_outline(f, Vector2(r.position.x, r.end.y), ic[2], HORIZONTAL_ALIGNMENT_RIGHT, r.size.x, UiKit.tsz(6), 2, Color(0, 0, 0))
				draw_string(f, Vector2(r.position.x, r.end.y), ic[2], HORIZONTAL_ALIGNMENT_RIGHT, r.size.x, UiKit.tsz(6), Color(1, 1, 0.85))
			x += isz + 2

## Top-center: current target portrait, name and HP.
class TargetFrame extends Control:
	var state: ClientState
	func _init(s: ClientState) -> void:
		state = s
		custom_minimum_size = Vector2(124, 22)
		size = custom_minimum_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		state.changed.connect(func(w): if w == "target": queue_redraw())
		state.entity_updated.connect(func(e, _o): if int(e["id"]) == state.target_id: queue_redraw())
	func _draw() -> void:
		var e: Dictionary = state.entities.get(state.target_id, {})
		if e.is_empty():
			return
		UiKit.draw_frame(self, Rect2(Vector2.ZERO, size), Color(0.12, 0.03, 0.03, 0.82))
		var cat := {"p": "characters", "n": "npcs"}.get(str(e.get("k", "m")), "monsters")
		var tex := AssetRegistry.texture(cat, str(e.get("s", "")))
		draw_texture_rect_region(tex, Rect2(3, 3, 16, 16), UiKit.first_frame(tex))
		var f := ThemeDB.fallback_font
		draw_string_outline(f, Vector2(22, 9), str(e.get("n", "")), HORIZONTAL_ALIGNMENT_LEFT, size.x - 26, UiKit.tsz(7), 2, Color(0, 0, 0))
		draw_string(f, Vector2(22, 9), str(e.get("n", "")), HORIZONTAL_ALIGNMENT_LEFT, size.x - 26, UiKit.tsz(7), Color(1, 0.85, 0.8))
		var hp := int(e.get("hp", 0))
		UiKit.draw_bar(self, Rect2(22, 12, size.x - 26, 7), hp / 100.0, UiKit.C_HP if hp > 30 else Color(1, 0.35, 0.1), "%d%%" % hp, 6)

## Top-right minimap: 1 px per tile around the player, entity dots.
class Minimap extends Control:
	## The map round the player (lot L1, docs/tibia_reference): explored-area fog and marks kept by
	## MapMemory (shared with the world map), zoom by the mouse wheel (kept for the session), a
	## mark by right-click (PC) or by holding a finger on it (phone), double-click: world map.
	var state: ClientState
	var tex: ImageTexture = null
	var map_id := ""
	var _acc := 0.0
	var zoom := 1.0          # screen pixels per map tile (PC: 2, bigger box)
	var user_zoom := 0.0     # the player's wheel choice (0 = the layout's)
	signal tile_clicked(t: Vector2i)       # tap / click on the minimap: walk there
	signal world_map_requested
	const ZOOMS := [1.0, 2.0, 3.0, 4.0]
	const HOLD_MS := 550
	var _press_ms := -1
	var _press_at := Vector2.ZERO
	func _init(s: ClientState) -> void:
		state = s
		custom_minimum_size = Vector2(72, 54)
		size = custom_minimum_size
		mouse_filter = Control.MOUSE_FILTER_STOP
	## The layout's zoom for this box; the player's wheel choice wins while the game runs.
	func set_base_zoom(z: float) -> void:
		zoom = user_zoom if user_zoom > 0.0 else z
	func memory() -> MapMemory:
		return MapMemory.get_for(str(state.me.get("name", "")))
	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				var i := ZOOMS.find(zoom)
				zoom = ZOOMS[clampi((i if i >= 0 else 1) + (1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1), 0, ZOOMS.size() - 1)]
				user_zoom = zoom
				queue_redraw()
				accept_event()
				return
			if event.button_index == MOUSE_BUTTON_RIGHT:
				toggle_mark(_tile_at(event.position))
				accept_event()
				return
			if event.button_index == MOUSE_BUTTON_LEFT and event.double_click:
				world_map_requested.emit()
				accept_event()
				return
		if event is InputEventScreenTouch:
			if event.pressed:
				_press_ms = Time.get_ticks_msec()
				_press_at = event.position
			else:
				var held := _press_ms >= 0 and Time.get_ticks_msec() - _press_ms >= HOLD_MS and not Input.is_emulating_touch_from_mouse()
				_press_ms = -1
				if held and event.position.distance_to(_press_at) < 12.0:
					toggle_mark(_tile_at(event.position))       # phone: hold to mark
				else:
					var t := _tile_at(event.position)
					var md: Defs.MapDefinition = GameData.get_instance().maps.get(state.map_id)
					if md and t.x >= 0 and t.y >= 0 and t.x < md.width and t.y < md.height:
						tile_clicked.emit(t)
			accept_event()
		clip_contents = true
	func _process(delta: float) -> void:
		_acc += delta
		if _acc > 0.25:
			_acc = 0.0
			if state.map_id != map_id:
				memory().save()
				_build()
			if map_id != "":
				memory().reveal(map_id, state.my_tile())
				memory().tick(0.25)
			queue_redraw()
	func _tile_at(pos: Vector2) -> Vector2i:
		var origin := Vector2(state.my_tile()) - (size / zoom) * 0.5
		return Vector2i((origin + pos / zoom).floor())
	func toggle_mark(t: Vector2i) -> void:
		memory().toggle_mark(map_id, t)
		queue_redraw()
	func marks() -> Array:
		return memory().marks(map_id)
	func seen_count() -> int:
		return memory().seen_count(map_id)
	func _build() -> void:
		map_id = state.map_id
		var md: Defs.MapDefinition = GameData.get_instance().maps.get(map_id)
		if md == null:
			tex = null
			return
		tex = minimap_texture(md)
		memory().ensure(map_id, md.width, md.height)
	## The map's colours, one pixel per tile (protection zones tinted); also used by the world map.
	static func minimap_texture(md: Defs.MapDefinition) -> ImageTexture:
		var data := GameData.get_instance()
		var img := Image.create_empty(md.width, md.height, false, Image.FORMAT_RGBA8)
		for y in md.height:
			var row: String = md.rows[y]
			for x in md.width:
				var t := data.tile_for_symbol(row[x])
				var c := Color(str(t.color))
				if t.pz or data.extra_pz(md.id, Vector2i(x, y)): c = c.lerp(Color(0.5, 0.7, 1.0), 0.25)
				img.set_pixel(x, y, c)
		return ImageTexture.create_from_image(img)
	## Diamond marks in their colours (minimap and world map).
	static func draw_marks(ci: CanvasItem, marks: Array, origin: Vector2, z: float, box: Rect2) -> void:
		for m in marks:
			var mp := box.position + (Vector2(int(m[0]), int(m[1])) - origin + Vector2(0.5, 0.5)) * z
			if box.grow(-2).has_point(mp):
				var c: Color = MapMemory.MARK_COLORS[int(m[2]) % MapMemory.MARK_COLORS.size()]
				var r := 2.5 + z * 0.5
				ci.draw_colored_polygon(PackedVector2Array([mp + Vector2(0, -r), mp + Vector2(r, 0), mp + Vector2(0, r), mp + Vector2(-r, 0)]), Color(0, 0, 0, 0.8))
				ci.draw_colored_polygon(PackedVector2Array([mp + Vector2(0, -r + 1), mp + Vector2(r - 1, 0), mp + Vector2(0, r - 1), mp + Vector2(-r + 1, 0)]), c)
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.75))
		if tex == null:
			return
		var me := state.my_tile()
		var view := size / zoom
		var origin := Vector2(me) - view * 0.5
		draw_texture_rect_region(tex, Rect2(Vector2.ZERO, size), Rect2(origin, view))
		var mem := memory()
		var fog := mem.fog_texture(map_id)
		if fog:
			draw_texture_rect_region(fog, Rect2(Vector2.ZERO, size), Rect2(origin, view))
		for e in state.entities.values():
			var k := str(e.get("k", ""))
			var col := Color(0, 0, 0, 0)
			match k:
				"m": col = Color(1, 0.25, 0.2)
				"p": col = Color(1, 1, 1)
				"n": col = Color(0.4, 0.8, 1)
				"o": col = Color(0.9, 0.8, 0.4)
			if col.a == 0: continue
			if not mem.is_seen(map_id, int(e["x"]), int(e["y"])): continue      # the fog hides them too
			var p := (Vector2(int(e["x"]), int(e["y"])) - origin + Vector2(0.5, 0.5)) * zoom
			if Rect2(Vector2.ZERO, size).has_point(p):
				draw_rect(Rect2((p - Vector2(1, 1)).floor(), Vector2(2, 2)), col)
		draw_marks(self, mem.marks(map_id), origin, zoom, Rect2(Vector2.ZERO, size))
		draw_rect(Rect2(size * 0.5 - Vector2(1, 1), Vector2(3, 3)), Color(0.3, 1, 0.3))
		draw_rect(Rect2(Vector2.ZERO, size), UiKit.C_FRAME_OUT, false, 1.0)
		draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), UiKit.C_FRAME_GOLD, false, 1.0)
		var md: Defs.MapDefinition = GameData.get_instance().maps.get(map_id)
		if md:
			draw_string(ThemeDB.fallback_font, Vector2(2, size.y - 2), md.name, HORIZONTAL_ALIGNMENT_LEFT, size.x - 4, UiKit.tsz(6), Color(1, 1, 1, 0.85))

## Group cooldowns (lot L4, docs/tibia_reference): one thin bar per spell group (attack, healing,
## support) that empties as the group's shared cooldown runs out. The server already keeps them
## ("g:<group>" in the player's cooldowns); the slots keep showing each spell's own.
class CooldownStrip extends Control:
	const GROUPS := [["attack", "Attack", Color(0.95, 0.55, 0.3)], ["heal", "Healing", Color(0.4, 0.9, 0.45)], ["support", "Support", Color(0.45, 0.65, 1.0)]]
	var hud
	var _total := {}                     # key -> full length (ms) seen when the cooldown started
	var _end_seen := {}
	func _init() -> void:
		custom_minimum_size = Vector2(74, 33)
		size = custom_minimum_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _process(_dt: float) -> void:
		if visible:
			queue_redraw()
	func left_ms(group: String) -> int:
		var end := int(hud._cd_end.get("g:" + group, 0))
		return maxi(0, end - Time.get_ticks_msec())
	func _draw() -> void:
		var now := Time.get_ticks_msec()
		var h := 9.0
		var font := ThemeDB.fallback_font
		for i in GROUPS.size():
			var g: String = GROUPS[i][0]
			var key := "g:" + g
			var end := int(hud._cd_end.get(key, 0))
			if end != int(_end_seen.get(key, -1)):
				_end_seen[key] = end
				_total[key] = maxi(1, end - now)
			var left := maxi(0, end - now)
			var frac := float(left) / float(_total.get(key, 1))
			var r := Rect2(0, i * (h + 3), size.x, h)
			draw_rect(r, UiKit.C_SLOT_DARK)
			var col: Color = GROUPS[i][2]
			if left > 0:
				draw_rect(Rect2(r.position, Vector2(r.size.x * frac, h)), col.darkened(0.15))
			else:
				draw_rect(Rect2(r.position, Vector2(r.size.x, h)), Color(col.r, col.g, col.b, 0.25))
			draw_rect(r, UiKit.C_FRAME_GOLD_DK, false, 1.0)
			draw_string(font, Vector2(3, r.position.y + h - 1.5), Lang.t(GROUPS[i][1]), HORIZONTAL_ALIGNMENT_LEFT, size.x - 6, 8, Color(1, 1, 1, 0.9))

## Low-HP warning: pulsing red screen edges (never covers the center).
class DangerVignette extends Control:
	var state: ClientState
	var _t := 0.0
	func _init(s: ClientState) -> void:
		state = s
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	func _process(delta: float) -> void:
		var m := state.me
		var low := not m.is_empty() and float(m.get("hp", 1)) / maxf(1.0, float(m.get("max_hp", 1))) < 0.3
		visible = low
		if low:
			_t += delta
			queue_redraw()
	func _draw() -> void:
		var vs := get_parent_area_size()
		var a := 0.18 + 0.12 * sin(_t * 6.0)
		for i in 6:
			var c := Color(0.8, 0.0, 0.0, a * (1.0 - i / 6.0))
			var w := 3.0
			draw_rect(Rect2(i * w, 0, w, vs.y), c)
			draw_rect(Rect2(vs.x - (i + 1) * w, 0, w, vs.y), c)
			draw_rect(Rect2(0, i * w, vs.x, w), c)
			draw_rect(Rect2(0, vs.y - (i + 1) * w, vs.x, w), c)

## Training progress (charges, skill %) shown while at a dummy.
class TrainingBar extends Control:
	var state: ClientState
	func _init(s: ClientState) -> void:
		state = s
		custom_minimum_size = Vector2(140, 20)
		size = custom_minimum_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		state.changed.connect(func(w): if w == "training": queue_redraw(); visible = not state.training.is_empty())
		visible = false
	func _draw() -> void:
		var t := state.training
		if t.is_empty():
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.05, 0.1, 0.75))
		var f := ThemeDB.fallback_font
		draw_string(f, Vector2(3, 8), Lang.t("TRAINING %s  lvl %d  (%d charges)" % [str(t.get("skill", "")).to_upper(), int(t.get("level", 0)), int(t.get("charges", 0))]), HORIZONTAL_ALIGNMENT_LEFT, size.x - 6, UiKit.tsz(7), Color(0.9, 0.95, 1))
		draw_rect(Rect2(3, 12, size.x - 6, 4), Color(0, 0, 0, 0.8))
		draw_rect(Rect2(3, 12, (size.x - 6) * int(t.get("pct", 0)) / 100.0, 4), Color(0.5, 0.8, 1))


## PC layout: full-width HP (left) and mana (right) bars along the top of the screen, with
## the experience bar under them.
class TopBars extends Control:
	var state: ClientState
	var trail := BarTrail.new()
	func _init(s: ClientState) -> void:
		state = s
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		state.changed.connect(func(w): if w == "self": queue_redraw())
	func _process(delta: float) -> void:
		if trail.step(state.me, delta) or BarTrail.low_hp(state.me):
			queue_redraw()
	func _draw() -> void:
		var m := state.me
		if m.is_empty():
			return
		UiKit.draw_frame(self, Rect2(Vector2.ZERO, size))
		var half := floorf((size.x - 14) / 2)
		var hp := float(m.get("hp", 0)); var mhp := maxf(1, float(m.get("max_hp", 1)))
		var mp := float(m.get("mana", 0)); var mmp := maxf(1, float(m.get("max_mana", 1)))
		UiKit.draw_bar(self, Rect2(5, 3, half, 9), hp / mhp, UiKit.C_HP, "%d / %d" % [hp, mhp], 7, trail.hp)
		UiKit.draw_bar(self, Rect2(9 + half, 3, half, 9), mp / mmp, UiKit.C_MP, "%d / %d" % [mp, mmp], 7, trail.mp)
		var xc := float(m.get("xp_cur", 0)); var xn := float(m.get("xp_next", 1))
		UiKit.draw_bar(self, Rect2(5, 13, size.x - 10, 3), clampf((float(m.get("xp", 0)) - xc) / maxf(1, xn - xc), 0.0, 1.0), UiKit.C_XP)


## PC layout: names of players / NPCs / bosses over the map, drawn at screen resolution with
## a dark outline (the map itself is zoomed, which would blur small text).
class NameOverlay extends Control:
	var gc: Node
	var last_drawn: Array = []          # [entity id, label box after the lift] of the last frame (tests)
	func _init(p_gc: Node) -> void:
		gc = p_gc
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		var w = gc.world
		if w == null or not is_instance_valid(w):
			return
		var xf: Transform2D = w.get_viewport().get_canvas_transform()
		var z: float = gc.map_zoom
		var f := ThemeDB.fallback_font
		var fsz := UiKit.tsz(7)
		# names that would touch are stacked upward (yours keeps its place, then the ones in front)
		var shown: Array = []
		for v in w.views.values():
			# PC shows every creature's name (monsters too, like the classic desktop clients)
			if not (v.show_name or v.kind == "m") or not v.visible or w.roof_covers(v.tile):
				continue
			var p: Vector2 = (xf * v.global_position + Vector2(0, v.label_top() - 3)) * z
			if p.x < -80 or p.x > size.x + 80 or p.y < -10 or p.y > size.y + 20:
				continue
			shown.append([v, p])
		# sweep item 12: a pack of monsters stacked its names into a tower. Order: yours, your
		# target and the one under the mouse, then players / NPCs / bosses, then plain monsters;
		# a plain monster whose name would touch one already shown is left out (not stacked)
		var tid: int = int(gc.state.target_id)
		var mouse := get_local_mouse_position()
		var hover_id := -1
		var best := 18.0 * maxf(1.0, z)
		for e in shown:
			var dd: float = (e[1] + Vector2(0, 10.0 * z)).distance_to(mouse)
			if e[0].kind == "m" and dd < best:
				best = dd
				hover_id = e[0].id
		var rank := func(v) -> int:
			if v.is_self: return 0
			if v.id == tid or v.id == hover_id: return 1
			if v.show_name: return 2
			return 3
		shown.sort_custom(func(a, b):
			var ra: int = rank.call(a[0])
			var rb: int = rank.call(b[0])
			return ra < rb if ra != rb else a[1].y > b[1].y)
		var rects: Array = []
		var keep: Array = []
		for e in shown:
			var n := str(e[0].data.get("n", ""))
			var tw: float = f.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x + (float(fsz) if bool(e[0].data.get("prm", false)) else 0.0)
			var th: float = fsz + 1.0 + (fsz - 1.0 if str(e[0].data.get("gld", "")) != "" else 0.0)
			var r := Rect2(e[1].x - tw / 2.0, e[1].y - th, tw, th)
			if rank.call(e[0]) == 3 and EntityView.label_hits(r, rects):
				continue
			rects.append(r)
			keep.append(e)
		shown = keep
		var lifts := EntityView.stack_labels(rects, fsz + 1.0)
		last_drawn = []
		for i in shown.size():
			last_drawn.append([shown[i][0].id, Rect2(rects[i].position - Vector2(0, lifts[i]), rects[i].size)])
		for i in shown.size():
			var v = shown[i][0]
			var p: Vector2 = shown[i][1] - Vector2(0, lifts[i])
			var t := str(v.data.get("n", ""))
			var at := Vector2(roundf(p.x) - 80, roundf(p.y))
			draw_string_outline(f, at, t, HORIZONTAL_ALIGNMENT_CENTER, 160, fsz, 4, Color(0, 0, 0, 0.9))
			draw_string(f, at, t, HORIZONTAL_ALIGNMENT_CENTER, 160, fsz, v.name_color() if v.show_name or bool(v.data.get("fury", false)) else Color(0.93, 0.86, 0.8))
			if bool(v.data.get("prm", false)):
				UiKit.draw_premium_star(self, f, at, t, 160, fsz)
			var gld := str(v.data.get("gld", ""))
			if gld != "":                                 # guild above the name (D-066)
				var ga := at - Vector2(0, fsz + 1)
				draw_string_outline(f, ga, gld, HORIZONTAL_ALIGNMENT_CENTER, 160, fsz - 2, 4, Color(0, 0, 0, 0.9))
				draw_string(f, ga, gld, HORIZONTAL_ALIGNMENT_CENTER, 160, fsz - 2, Color(0.78, 0.62, 1.0))
		# floating combat text (damage, heals, "QUEST!"), animated in the world
		var tsz := UiKit.tsz(8)
		for n in w.fx_layer.get_children():
			if not (n is WorldView.FxText):
				continue
			var q: Vector2 = xf * n.global_position * z
			var at2 := Vector2(roundf(q.x) - 80, roundf(q.y))
			var a: float = n.modulate.a
			var nsz: int = tsz + (5 if n.big == 2 else (2 if n.big == 1 else 0)) - (2 if n.small else 0)    # heavy hits pop, misses whisper
			draw_string_outline(f, at2, Lang.t(n.text), HORIZONTAL_ALIGNMENT_CENTER, 160, nsz, 4, Color(0, 0, 0, 0.9 * a))
			draw_string(f, at2, Lang.t(n.text), HORIZONTAL_ALIGNMENT_CENTER, 160, nsz, Color(n.color, n.color.a * a))


## HP/MP "just lost" trail: after a drop, the old value lingers a moment as a pale segment
## and then shrinks to the new value (gains are shown at once).
class BarTrail extends RefCounted:
	## Under a quarter of health: the bar pulses (UiKit.draw_bar), so it is redrawn every frame.
	static func low_hp(m: Dictionary) -> bool:
		return not m.is_empty() and float(m.get("hp", 1)) / maxf(1.0, float(m.get("max_hp", 1))) < 0.25
	var hp := -1.0
	var mp := -1.0
	var _hold_hp := 0.0
	var _hold_mp := 0.0
	## Returns true while something moved (the owner redraws).
	func step(m: Dictionary, delta: float) -> bool:
		if m.is_empty():
			return false
		var th := float(m.get("hp", 0)) / maxf(1.0, float(m.get("max_hp", 1)))
		var tm := float(m.get("mana", 0)) / maxf(1.0, float(m.get("max_mana", 1)))
		var moved := false
		if hp < th:
			hp = th
		elif hp > th:
			_hold_hp += delta
			if _hold_hp > 0.35:
				hp = move_toward(hp, th, delta * 0.6)
			moved = true
		if hp <= th:
			_hold_hp = 0.0
		if mp < tm:
			mp = tm
		elif mp > tm:
			_hold_mp += delta
			if _hold_mp > 0.35:
				mp = move_toward(mp, tm, delta * 0.6)
			moved = true
		if mp <= tm:
			_hold_mp = 0.0
		return moved

## Announced restart (docs/RESTART.md): the Weaver takes hold of the interface. Golden
## threads weave across everything around the game view (panels, bars, chat) and a stitched
## seam frames the map, so the player feels the Weaver is pulling the strings; the game view
## itself (`hole`) is never covered. With no hole (mobile, where the world fills the screen)
## the threads only run along the edges. Never takes clicks. flare() brightens them for a
## moment (start, reminders); urgent keeps them bright (last seconds).
class RestartFx extends Control:
	const GOLD := Color(0.98, 0.8, 0.35)
	var level := 0.0          # 0 = hidden, 1 = full
	var hole := Rect2()       # the game view: kept clear
	var urgent := false
	var _flare := 0.0
	var _t := 0.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
	func flare(seconds := 4.0) -> void:
		_flare = maxf(_flare, seconds)
	func _process(delta: float) -> void:
		_t += delta
		_flare = maxf(0.0, _flare - delta)
		var target := 0.0
		if visible:
			target = 1.0 if (urgent or _flare > 0.0) else 0.45
		level = move_toward(level, target, delta * 1.5)
		queue_redraw()
	func _draw() -> void:
		if level <= 0.01:
			return
		if hole.has_area():
			_weave()
			_seam()
		else:
			_edges()
	# ---- PC: the whole interface is woven over, the map stays clear ----
	func _weave() -> void:
		var s := size
		var clear := hole.grow(3)
		var y := 6.0
		var i := 0
		while y < s.y:                          # horizontal threads
			var a := level * (0.32 + 0.18 * sin(_t * 2.0 + i))
			_strand(Vector2(0, y), Vector2(s.x, y), 3.0 + (i % 3), 0.5 + 0.15 * (i % 4) * (1 if i % 2 else -1), Color(GOLD, a), clear)
			y += 26.0
			i += 1
		var x := 10.0
		while x < s.x:                          # vertical threads
			var a2 := level * (0.26 + 0.16 * sin(_t * 1.7 + i))
			_strand(Vector2(x, 0), Vector2(x, s.y), 2.5 + (i % 3), 0.45 + 0.12 * (i % 3) * (1 if i % 2 else -1), Color(GOLD, a2), clear)
			x += 34.0
			i += 1
		# needles of light running along some threads
		for k in 10:
			var row := 6.0 + 26.0 * (k * 3 % maxi(1, int(s.y / 26.0)))
			var px := fmod(_t * (60.0 + k * 9.0) + k * 97.0, s.x)
			var p := Vector2(px, row)
			if not clear.has_point(p):
				draw_rect(Rect2(p - Vector2(1.5, 1.5), Vector2(3, 3)), Color(1, 0.97, 0.8, level))
	# a stitched seam around the game view: the Weaver sewing the world shut
	func _seam() -> void:
		var r := hole.grow(2)
		var step := 9.0
		var shimmer := fmod(_t * 40.0, step)
		var c := Color(GOLD, level * 0.95)
		var pts := []
		var x := r.position.x + shimmer
		while x < r.end.x:
			pts.append([Vector2(x, r.position.y), Vector2(0, 1)])
			pts.append([Vector2(r.end.x - (x - r.position.x), r.end.y), Vector2(0, -1)])
			x += step
		var y := r.position.y + shimmer
		while y < r.end.y:
			pts.append([Vector2(r.position.x, r.end.y - (y - r.position.y)), Vector2(1, 0)])
			pts.append([Vector2(r.end.x, y), Vector2(-1, 0)])
			y += step
		for e in pts:
			var p: Vector2 = e[0]
			var n: Vector2 = e[1]
			var t := Vector2(n.y, -n.x)
			draw_line(p - n * 2.5 - t * 2.0, p - n * 2.5 + t * 2.0, c, 1.0)      # one stitch across the seam
		draw_rect(r, Color(GOLD, level * 0.5), false, 1.0)
	# ---- mobile: threads only along the screen edges ----
	func _edges() -> void:
		var s := size
		for i in 3:
			var off := 3.0 + i * 5.0
			var a := level * (0.75 - i * 0.18) * (0.75 + 0.25 * sin(_t * 3.0 + i))
			var col := Color(GOLD, a)
			var sp := 0.6 + i * 0.25
			_strand(Vector2(0, off), Vector2(s.x, off), 2.0 + i, sp, col, Rect2())
			_strand(Vector2(0, s.y - off), Vector2(s.x, s.y - off), 2.0 + i, -sp, col, Rect2())
			_strand(Vector2(off, 0), Vector2(off, s.y), 2.0 + i, -sp, col, Rect2())
			_strand(Vector2(s.x - off, 0), Vector2(s.x - off, s.y), 2.0 + i, sp, col, Rect2())
	## A wavy thread from a to b, broken wherever it would cross `clear`.
	func _strand(a: Vector2, b: Vector2, amp: float, speed: float, col: Color, clear: Rect2) -> void:
		var n := 64
		var d := b - a
		var nrm := Vector2(-d.y, d.x).normalized()
		var run := PackedVector2Array()
		for j in n + 1:
			var f := float(j) / n
			var p := a + d * f + nrm * amp * sin(f * TAU * 7.0 + _t * speed * 4.0)
			if clear.has_area() and clear.has_point(p):
				if run.size() >= 2:
					draw_polyline(run, col, 1.0)
				run = PackedVector2Array()
			else:
				run.append(p)
		if run.size() >= 2:
			draw_polyline(run, col, 1.0)
