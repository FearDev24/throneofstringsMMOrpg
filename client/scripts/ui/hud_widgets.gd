class_name HudWidgets
extends RefCounted
## Small always-on HUD widgets drawn directly (cheap on mobile): vitals, target frame,
## minimap, training bar.

## Top-left: portrait + level badge, name, HP / MP bars, XP and stamina, then a row of
## status icons (battle lock, protection zone, active buffs with seconds left).
class Vitals extends Control:
	const BUFF_ICON := {"speed": "quick_step", "mana_shield": "mana_ward", "damage_taken_pct": "iron_bastion",
		"weapon_damage_pct": "battle_fury", "distance_damage_pct": "eagle_eye", "melee_skill": "rally",
		"shielding_skill": "shield_wall", "magic_skill": "arcane_chorus", "hp_regen": "blessing", "armor": "iron_bastion"}
	var state: ClientState
	var _acc := 0.0
	func _init(s: ClientState) -> void:
		state = s
		custom_minimum_size = Vector2(154, 58)
		size = custom_minimum_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		state.changed.connect(func(w): if w == "self": queue_redraw())
	func _process(delta: float) -> void:
		_acc += delta
		if _acc > 0.5:
			_acc = 0.0
			queue_redraw()        # buff timers and PZ state
	func _in_pz() -> bool:
		var md: Defs.MapDefinition = GameData.get_instance().maps.get(state.map_id)
		if md == null:
			return false
		var t := GameData.get_instance().tile_for_symbol(md.char_at(state.my_tile()))
		return t != null and t.pz
	func _draw() -> void:
		var m := state.me
		if m.is_empty():
			return
		var f := ThemeDB.fallback_font
		UiKit.draw_frame(self, Rect2(0, 0, size.x, 42))
		# portrait
		var pr := Rect2(4, 4, 34, 34)
		draw_rect(pr, Color(0.12, 0.1, 0.14))
		draw_rect(pr, Color(0, 0, 0, 0.9), false, 1.0)
		var vd: Defs.VocationDefinition = GameData.get_instance().vocations.get(str(m.get("voc", "")))
		if vd:
			var tex := AssetRegistry.texture("characters", vd.sprite)
			draw_texture_rect_region(tex, Rect2(pr.position + Vector2(1, 1), Vector2(32, 32)), UiKit.first_frame(tex))
		# level badge
		var lv := str(int(m.get("level", 1)))
		var bw := maxf(14.0, 5.0 * lv.length() + 6.0)
		var br := Rect2(pr.end.x - bw + 3, pr.end.y - 8, bw, 10)
		draw_rect(br, Color(0.12, 0.08, 0.04))
		draw_rect(br, UiKit.C_FRAME_GOLD, false, 1.0)
		draw_string_outline(f, Vector2(br.position.x, br.end.y - 2), lv, HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 7, 2, Color(0, 0, 0))
		draw_string(f, Vector2(br.position.x, br.end.y - 2), lv, HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 7, UiKit.C_ACCENT)
		# name + bars
		var x0 := 44.0
		var bw2 := size.x - x0 - 5
		draw_string_outline(f, Vector2(x0, 10), str(m.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, bw2, 7, 2, Color(0, 0, 0, 0.9))
		draw_string(f, Vector2(x0, 10), str(m.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, bw2, 7, UiKit.C_TEXT)
		var hp := float(m.get("hp", 0)); var mhp := maxf(1, float(m.get("max_hp", 1)))
		var mp := float(m.get("mana", 0)); var mmp := maxf(1, float(m.get("max_mana", 1)))
		UiKit.draw_bar(self, Rect2(x0, 12, bw2, 9), hp / mhp, UiKit.C_HP, "%d / %d" % [hp, mhp])
		UiKit.draw_bar(self, Rect2(x0, 22, bw2, 9), mp / mmp, UiKit.C_MP, "%d / %d" % [mp, mmp])
		var xc := float(m.get("xp_cur", 0)); var xn := float(m.get("xp_next", 1))
		var xf := (float(m.get("xp", 0)) - xc) / maxf(1, xn - xc)
		UiKit.draw_bar(self, Rect2(x0, 32, bw2 - 22, 4), xf, UiKit.C_XP)
		draw_string(f, Vector2(size.x - 26, 37), "%d%%" % int(xf * 100), HORIZONTAL_ALIGNMENT_RIGHT, 21, 6, UiKit.C_XP)
		var st := int(m.get("stamina", 0))
		var scol := UiKit.C_ST if st > 2340 else (Color(0.9, 0.85, 0.3) if st >= 840 else UiKit.C_BAD)
		UiKit.draw_bar(self, Rect2(x0, 37, bw2 - 22, 3), st / 2520.0, scol)
		# status row
		var icons: Array = []
		if bool(m.get("battle", false)): icons.append(["ui", "status_battle", ""])
		if _in_pz(): icons.append(["ui", "status_pz", ""])
		var buffs: Dictionary = m.get("buffs", {})
		for stat in buffs:
			icons.append(["skills", BUFF_ICON.get(stat, "quick_step"), str(ceili(int(buffs[stat]) / 1000.0))])
		var x := 2.0
		for ic in icons:
			var r := Rect2(x, 44, 13, 13)
			draw_rect(r, Color(0.05, 0.04, 0.07, 0.8))
			draw_texture_rect(AssetRegistry.texture(ic[0], ic[1]), r.grow(-1), false)
			draw_rect(r, UiKit.C_FRAME_GOLD_DK, false, 1.0)
			if ic[2] != "":
				draw_string_outline(f, Vector2(r.position.x, r.end.y), ic[2], HORIZONTAL_ALIGNMENT_RIGHT, r.size.x, 6, 2, Color(0, 0, 0))
				draw_string(f, Vector2(r.position.x, r.end.y), ic[2], HORIZONTAL_ALIGNMENT_RIGHT, r.size.x, 6, Color(1, 1, 0.85))
			x += 15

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
		draw_string_outline(f, Vector2(22, 9), str(e.get("n", "")), HORIZONTAL_ALIGNMENT_LEFT, size.x - 26, 7, 2, Color(0, 0, 0))
		draw_string(f, Vector2(22, 9), str(e.get("n", "")), HORIZONTAL_ALIGNMENT_LEFT, size.x - 26, 7, Color(1, 0.85, 0.8))
		var hp := int(e.get("hp", 0))
		UiKit.draw_bar(self, Rect2(22, 12, size.x - 26, 7), hp / 100.0, UiKit.C_HP if hp > 30 else Color(1, 0.35, 0.1), "%d%%" % hp, 6)

## Top-right minimap: 1 px per tile around the player, entity dots.
class Minimap extends Control:
	var state: ClientState
	var tex: ImageTexture = null
	var map_id := ""
	var _acc := 0.0
	func _init(s: ClientState) -> void:
		state = s
		custom_minimum_size = Vector2(72, 54)
		size = custom_minimum_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
	func _process(delta: float) -> void:
		_acc += delta
		if _acc > 0.25:
			_acc = 0.0
			if state.map_id != map_id:
				_build()
			queue_redraw()
	func _build() -> void:
		map_id = state.map_id
		var md: Defs.MapDefinition = GameData.get_instance().maps.get(map_id)
		if md == null:
			tex = null
			return
		var data := GameData.get_instance()
		var img := Image.create_empty(md.width, md.height, false, Image.FORMAT_RGBA8)
		for y in md.height:
			var row: String = md.rows[y]
			for x in md.width:
				var t := data.tile_for_symbol(row[x])
				var c := Color(str(t.color))
				if t.pz: c = c.lerp(Color(0.5, 0.7, 1.0), 0.25)
				img.set_pixel(x, y, c)
		tex = ImageTexture.create_from_image(img)
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.75))
		if tex == null:
			return
		var me := state.my_tile()
		var origin := Vector2(me) - size * 0.5
		draw_texture_rect_region(tex, Rect2(Vector2.ZERO, size), Rect2(origin, size))
		for e in state.entities.values():
			var k := str(e.get("k", ""))
			var col := Color(0, 0, 0, 0)
			match k:
				"m": col = Color(1, 0.25, 0.2)
				"p": col = Color(1, 1, 1)
				"n": col = Color(0.4, 0.8, 1)
				"o": col = Color(0.9, 0.8, 0.4)
			if col.a == 0: continue
			var p := Vector2(int(e["x"]), int(e["y"])) - origin
			if Rect2(Vector2.ZERO, size).has_point(p):
				draw_rect(Rect2(p - Vector2(1, 1), Vector2(2, 2)), col)
		draw_rect(Rect2(size * 0.5 - Vector2(1, 1), Vector2(3, 3)), Color(0.3, 1, 0.3))
		draw_rect(Rect2(Vector2.ZERO, size), UiKit.C_FRAME_OUT, false, 1.0)
		draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), UiKit.C_FRAME_GOLD, false, 1.0)
		var md: Defs.MapDefinition = GameData.get_instance().maps.get(map_id)
		if md:
			draw_string(ThemeDB.fallback_font, Vector2(2, size.y - 2), md.name, HORIZONTAL_ALIGNMENT_LEFT, size.x - 4, 6, Color(1, 1, 1, 0.85))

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
		var vs := get_viewport_rect().size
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
		draw_string(f, Vector2(3, 8), "TRAINING %s  lvl %d  (%d charges)" % [str(t.get("skill", "")).to_upper(), int(t.get("level", 0)), int(t.get("charges", 0))], HORIZONTAL_ALIGNMENT_LEFT, size.x - 6, 7, Color(0.9, 0.95, 1))
		draw_rect(Rect2(3, 12, size.x - 6, 4), Color(0, 0, 0, 0.8))
		draw_rect(Rect2(3, 12, (size.x - 6) * int(t.get("pct", 0)) / 100.0, 4), Color(0.5, 0.8, 1))
