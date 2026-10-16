extends "res://tests/e2e/ui_tickets_e2e.gd"
## Feasibility prototypes (docs/STRINGS_TIBIA_IMPLEMENTATION_ROADMAP.md) in the real PC client on a
## scratch server started with --proto=minimap,presets,pm (e2e.ps1 -Proto). Phases:
##   mm     minimap: fog revealed by walking, wheel zoom, a mark by right-click, saved
##   mm2    a new client process: the fog and the mark came back; then the test file is removed
##   pre    action-bar presets: Ctrl+J switches, each preset keeps its own slots, preset 1 intact
##   pm_a   (with pm_b, together) Bram writes "@Lyra ..." twice, before and after being ignored
##   pm_b   Lyra receives the first, ignores Bram, and the second never arrives

const PROTO_MM := MapMemory.CFG

func run() -> void:
	var phase := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--e2e-phase="):
			phase = a.get_slice("=", 1)
	match phase:
		"mm": await _mm()
		"mm2": await _mm2()
		"wm": await _wm()
		"pre": await _pre()
		"pm_a": await _pm_a()
		"pm_b": await _pm_b()
		_: check("known phase", false, phase)

func _minimap():
	return gc.hud.minimap

func _mm_center() -> Vector2:
	var m: Control = _minimap()
	return m.get_global_transform_with_canvas() * (m.size / 2.0)

func _wheel(at: Vector2, up: bool) -> void:
	for down in [true, false]:
		var mb := InputEventMouseButton.new()
		mb.position = at
		mb.global_position = at
		mb.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
		mb.pressed = down
		gc.get_viewport().push_input(mb)
		await frames(2)

func _right_click(at: Vector2) -> void:
	_move_mouse(at)
	await frames(2)
	for down in [true, false]:
		var mb := InputEventMouseButton.new()
		mb.position = at
		mb.global_position = at
		mb.button_index = MOUSE_BUTTON_RIGHT
		mb.pressed = down
		gc.get_viewport().push_input(mb)
		await frames(2)

func _mm_shot(name: String) -> void:
	# the minimap box, enlarged, from the game's own frame
	await RenderingServer.frame_post_draw
	var img: Image = gc.get_viewport().get_texture().get_image()
	var m: Control = _minimap()
	var r := Rect2i(Vector2i(m.get_global_transform_with_canvas().origin), Vector2i(m.size))
	var crop := img.get_region(r)
	crop.resize(crop.get_width() * 3, crop.get_height() * 3, Image.INTERPOLATE_NEAREST)
	crop.save_png(out_dir.path_join(name + ".png"))
	say("SHOT %s" % name)

func _mm() -> void:
	# the harness backs up and restores the user's minimap.cfg around these phases
	if FileAccess.file_exists(PROTO_MM):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PROTO_MM))      # a clean start
	MapMemory._inst = null
	var town: Defs.MapDefinition = GameData.get_instance().maps["town"]
	var mem := MapMemory.get_for(str(gc.state.me.get("name", "")))
	mem.ensure("town", town.width, town.height)
	check("the town is known from the start", mem.seen_count("town") == town.width * town.height, "%d of %d" % [mem.seen_count("town"), town.width * town.height])
	await travel(30, 30, "greenwood")
	await sleep(1.0)
	var m = _minimap()
	var s0: int = m.seen_count()
	check("fog: only the area round the player is revealed", s0 > 0 and s0 < 25 * 19 + 1, str(s0))
	await _mm_shot("01_nevoa_inicio")
	shot("01_tela_inicio")
	var home := me()
	await travel(home.x + 8, home.y + 6, str(gc.state.map_id))
	await sleep(1.0)
	var s1: int = m.seen_count()
	check("walking reveals more", s1 > s0, "%d -> %d" % [s0, s1])
	await _mm_shot("02_nevoa_depois_de_andar")
	var z0: float = m.zoom
	await _wheel(_mm_center(), true)
	check("wheel zooms in", m.zoom > z0, "%s -> %s" % [z0, m.zoom])
	await _mm_shot("03_zoom")
	await _right_click(_mm_center() + Vector2(10, -6))
	check("right-click sets a mark", m.marks().size() == 1, str(m.marks()))
	await _right_click(_mm_center() + Vector2(-14, 8))
	check("a second mark, another colour", m.marks().size() == 2 and int(m.marks()[1][2]) != int(m.marks()[0][2]))
	await frames(4)
	await _mm_shot("04_marcas")
	shot("04_tela_marcas")
	await _wheel(_mm_center(), false)
	MapMemory.get_for(str(gc.state.me.get("name", ""))).save()
	check("saved", FileAccess.file_exists(PROTO_MM))

func _mm2() -> void:
	await travel(38, 36, "greenwood")
	await sleep(1.5)
	var m = _minimap()
	check("the explored area came back", m.seen_count() > 25 * 19, str(m.seen_count()))
	check("the two marks came back", m.marks().size() == 2, str(m.marks()))
	await _mm_shot("05_reaberto")
	var first: Array = m.marks()[0]
	m.toggle_mark(Vector2i(int(first[0]), int(first[1])))
	check("right-click on a mark removes it", m.marks().size() == 1)
	MapMemory.get_for(str(gc.state.me.get("name", ""))).save()

func _wm() -> void:
	await travel(38, 36, "greenwood")
	await sleep(1.0)
	var hud = gc.hud
	var k := InputEventKey.new()
	k.keycode = KEY_N
	k.pressed = true
	Input.parse_input_event(k)
	await frames(4)
	var up := k.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	check("N opens the world map", await wait(func(): return hud.windows.has("worldmap"), 5, "world map"))
	await sleep(0.8)
	var w = hud.windows["worldmap"]
	check("it shows this map", w.map_sel == "greenwood")
	check("the marks are the minimap's", w.memory().marks("greenwood").size() == 1, str(w.memory().marks("greenwood")))
	check("visited maps listed (town + greenwood)", w.memory().visited().has("town") and w.memory().visited().has("greenwood"), str(w.memory().visited()))
	shot("06_mapa_mundi")
	var c: Control = w.canvas
	var at: Vector2 = c.get_global_transform_with_canvas() * (c.size / 2.0)
	await _wheel(at, true)
	check("wheel zooms the world map", c.zoom > 3.0, str(c.zoom))
	await _right_click(at + Vector2(30, 0))
	check("a mark from the world map reaches the minimap", hud.minimap.marks().size() == 2)
	await frames(6)
	shot("07_mapa_mundi_marca")
	check("Town button lists the town", await _click_node("Map_town"))
	await sleep(0.5)
	check("switches to the town", w.map_sel == "town")
	shot("08_mapa_mundi_cidade")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PROTO_MM))      # leave nothing behind

func _bar() -> Array:
	return gc.hud.slots.map(func(s): return "%s:%s" % [s.get("t", ""), s.get("id", "")])

func _ctrl_j() -> void:
	var k := InputEventKey.new()
	k.keycode = KEY_J
	k.ctrl_pressed = true
	k.pressed = true
	Input.parse_input_event(k)
	await frames(3)
	k = k.duplicate()
	k.pressed = false
	Input.parse_input_event(k)
	await frames(6)

func _pre() -> void:
	var hud = gc.hud
	check("preset shown beside the bar", hud.preset_label.visible and hud.preset_label.text == "1/3", hud.preset_label.text)
	check("group cooldown strip shown", hud.cd_strip.visible)
	# a healing spell from the bar: the strip's Healing group starts its cooldown (server data)
	var heal_slot := -1
	for i in hud.slots.size():
		var sl: Dictionary = hud.slots[i]
		if str(sl.get("t", "")) == "spell":
			var sd = GameData.get_instance().spells.get(str(sl["id"]))
			if sd and sd.group == "heal":
				heal_slot = i
				break
	check("a healing spell on the bar", heal_slot >= 0)
	if heal_slot >= 0:
		hud._cast(heal_slot)
		check("Healing group cooling down", await wait(func(): return hud.cd_strip.left_ms("heal") > 0, 4, "heal cooldown"), str(hud.cd_strip.left_ms("heal")))
		await frames(3)
		shot("00_cooldowns_de_grupo")
		check("and it runs out", await wait(func(): return hud.cd_strip.left_ms("heal") == 0, 4, "heal cooldown over"))
	var p1 := _bar()
	check("preset 1 at start", hud.bar_preset() == 1)
	shot("01_preset_1")
	await _ctrl_j()
	check("Ctrl+J: preset 2", hud.bar_preset() == 2)
	hud.set_slot(0, {"t": "action", "id": hud.slots[hud.slots.size() - 1]["id"]} if str(hud.slots[hud.slots.size() - 1].get("t", "")) == "action" else {"t": "", "id": ""})
	await frames(6)
	var p2 := _bar()
	shot("02_preset_2_editado")
	check("preset 2 has its own slots", p2 != p1, "%s" % [p2.slice(0, 3)])
	await _ctrl_j()
	await _ctrl_j()
	check("back to preset 1 (three presets)", hud.bar_preset() == 1)
	check("preset 1 untouched", _bar() == p1)
	await _ctrl_j()
	check("preset 2 kept its change", _bar() == p2)
	await _ctrl_j()
	await _ctrl_j()
	shot("03_preset_1_de_novo")
	# leave the user's spellbar file as it was for this test character
	var cf := ConfigFile.new()
	cf.load(hud.SPELLBAR_CFG)
	var k := str(gc.state.me.get("name", "")).to_lower()
	for key in [k + ":p2", k + ":p3"]:
		if cf.has_section_key("hotbar", key): cf.erase_section_key("hotbar", key)
	if cf.has_section_key("preset", k): cf.erase_section_key("preset", k)
	cf.save(hud.SPELLBAR_CFG)

func _signal(name: String) -> void:
	var f := FileAccess.open(out_dir.get_base_dir().path_join("SIG_" + name), FileAccess.WRITE)
	f.store_string(name)
	f.close()

func _signalled(name: String, timeout := 40.0) -> bool:
	var p := out_dir.get_base_dir().path_join("SIG_" + name)
	return await wait(func(): return FileAccess.file_exists(p), timeout, "signal " + name)

func _pm_lines(from: String) -> Array:
	return gc.state.chat_lines.filter(func(l): return str(l.get("ch", "")) == "pm" and str(l.get("from", "")).contains(from)) if "chat_lines" in gc.state else []

func _pm_a() -> void:
	check("Lyra is online", await _signalled("lyra_ready"))
	# the real path: Friends window > "@" next to Lyra > the chat opens with "@Lyra " > type, Enter
	gc.send({"t": Proto.C_FRIENDS, "op": "add", "name": "Lyra"})
	gc.hud.open_window("friends")
	check("Friends window lists Lyra", await _click_node("Pm_Lyra"))
	var inp: LineEdit = gc.hud.chat.input
	check("the chat input reads @Lyra", inp.text == "@Lyra ", inp.text)
	inp.text += "encontro no depot em 5 min"
	inp.text_submitted.emit(inp.text)
	await sleep(1.0)
	shot("01_bram_envia")
	_signal("first_sent")
	check("Lyra ignored Bram", await _signalled("ignored"))
	gc.send({"t": Proto.C_CHAT, "ch": "local", "text": "@Lyra voce ainda me ouve?"})
	await sleep(1.0)
	shot("02_bram_envia_de_novo")
	_signal("second_sent")
	await _signalled("done", 30.0)

func _pm_b() -> void:
	var got := [0]
	gc.state.chat.connect(func(l): if str(l.get("ch", "")) == "pm": got[0] += 1)
	await sleep(1.0)
	_signal("lyra_ready")
	check("first message arrives", await wait(func(): return got[0] >= 1, 20, "first pm"))
	await sleep(0.5)
	shot("01_lyra_recebe")
	check("Bram's first message only", got[0] == 1)
	gc.send({"t": Proto.C_FRIENDS, "op": "ignore", "name": "Bram"})
	check("ignore list kept on the server", await wait(func(): return gc.state.friends.get("ignore", []).has("Bram"), 6, "ignore list"))
	_signal("ignored")
	check("Bram sent again", await _signalled("second_sent"))
	await sleep(2.0)
	check("the second never arrives", got[0] == 1, str(got[0]))
	shot("02_lyra_nao_recebe")
	gc.send({"t": Proto.C_FRIENDS, "op": "unignore", "name": "Bram"})
	await sleep(0.5)
	_signal("done")
