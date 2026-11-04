extends E2EDriver
## The phone HUD after the PC layout C (D-110) and the two-row PC bar: the mobile HUD keeps its
## own layout (joystick, 6 slots, action cluster), none of the PC columns, tabs or icon menu show,
## every control is on the screen and big enough to touch, and the main windows open whole.
##   .\tools\e2e_run.ps1 -Data e2e_mobile -Fresh -Hud mobile -WinSize 1600x720 -Runs "m=dev:pw123456:Bram" -Script "res://tests/e2e/mobile_e2e.gd"

const WINDOWS := ["menu", "inventory", "spellbook", "quests", "tracker", "character", "analyzer", "party", "bestiary"]

func run() -> void:
	await gm("/level 40")
	await travel(21, 33, "town")
	await sleep(1.0)
	var h = gc.hud
	for w in h.windows.values().duplicate():         # start-up prompts
		h.close_window(w)
	await frames(10)
	var vs: Vector2 = h.view_size()
	say("screen %s (virtual), pc=%s" % [vs, h.pc])
	check("mobile HUD", not h.pc)
	check("6 slots, not the PC's 24", h.spell_btns.size() == GameHud.SPELL_SLOTS, str(h.spell_btns.size()))
	check("no PC columns", not _shown(h.dock_left_scroll) and not _shown(h.side_bg_left))
	check("no PC tabs", not _shown(h.tabs_left) and not _shown(h.tabs_right))
	check("no PC icon menu", not _shown(h.menu_grid))
	var controls := {"joystick": h.joystick, "turn": h.btn_turn, "menu": h.btn_menu, "battle": h.btn_bl,
		"attack": h.btn_attack, "stop": h.btn_stop, "mode": h.btn_mode, "hp": h.btn_hp, "mp": h.btn_mp,
		"loot": h.btn_loot, "use": h.btn_use, "chat": h.chat, "minimap": h.minimap, "vitals": h.vitals}
	for i in h.spell_btns.size():
		controls["slot%d" % (i + 1)] = h.spell_btns[i]
	var screen := Rect2(Vector2.ZERO, vs)
	var off: Array = []
	var small: Array = []
	for k in controls:
		var c: Control = controls[k]
		if not _shown(c):
			continue
		var r := c.get_global_rect()
		if not screen.grow(0.5).encloses(r):
			off.append("%s %s" % [k, r])
		var px := _px(c)
		if c is Button and minf(px.x, px.y) < 44.0:
			small.append("%s %dx%d" % [k, px.x, px.y])
	check("every control on the screen", off.is_empty(), ", ".join(off))
	say("touch sizes under 44 px: %s" % (", ".join(small) if not small.is_empty() else "none"))
	check("touch targets at least 44 px", small.is_empty(), ", ".join(small))
	# the action cluster: buttons never cover each other
	var cluster: Array = [h.btn_attack, h.btn_stop, h.btn_mode, h.btn_hp, h.btn_mp, h.btn_loot, h.btn_use] + h.spell_btns
	var overlaps: Array = []
	for i in cluster.size():
		for j in range(i + 1, cluster.size()):
			var a: Control = cluster[i]
			var b: Control = cluster[j]
			if a.visible and b.visible and a.get_global_rect().grow(-2).intersects(b.get_global_rect().grow(-2)):
				overlaps.append("%s/%s" % [a.name, b.name])
	check("action buttons do not overlap", overlaps.is_empty(), ", ".join(overlaps))
	check("chat clear of the joystick", not h.chat.get_global_rect().intersects(h.joystick.get_global_rect()))
	var under_chat: Array = cluster.filter(func(b): return _shown(b) and h.chat.get_global_rect().intersects(b.get_global_rect()))
	check("chat clear of the action buttons", under_chat.is_empty(), str(under_chat.map(func(b): return b.name)))
	# a label wider than its button stays on the screen (the USE button says REPOUSO by a statue)
	var lab: Control = h.btn_use
	var f := ThemeDB.fallback_font
	var tw := f.get_string_size(Lang.t("REST"), HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.tsz_hud(6)).x
	check("USE stays at the right edge", lab.get_global_rect().end.x <= vs.x + 0.5)
	say("REPOUSO is %.0f px wide on a %.0f px button" % [tw, lab.size.x])
	await shot("01_hud_celular")
	# windows open whole, one at a time
	var n := 2
	for id in WINDOWS:
		h.open_window(id)
		var opened: bool = await wait(func(): return h.windows.has(id), 4, "window " + id)
		await frames(8)
		if opened:
			var w: Control = h.windows[id]
			check(id + " opens and shows", w.visible and w.is_visible_in_tree())
			check(id + " fits the screen", screen.grow(0.5).encloses(w.get_global_rect()), str(w.get_global_rect()))
			await shot("%02d_%s" % [n, id])
			h.close_window(w)
			await frames(6)
			check(id + " closes", not h.windows.has(id))
		else:
			check("opens " + id, false)
		n += 1
	# a slot still casts on touch: the hotkey window opens on a long press stand-in
	h.open_hotkey(0)
	await frames(8)
	check("slot 1 can be set (hotkey window)", h.windows.has("hotkey"), str(h.windows.keys()))
	await shot("%02d_atalho" % n)

## Built and visible (the PC-only parts are not even built on a phone).
func _shown(c) -> bool:
	return c != null and is_instance_valid(c) and c.is_visible_in_tree()

## A control's size in real screen pixels.
func _px(c: Control) -> Vector2:
	var xf: Transform2D = c.get_viewport().get_screen_transform() * c.get_global_transform_with_canvas()
	return c.size * xf.get_scale()
