extends E2EDriver
## L8, layout C (owner, 2026-10-29) in the real PC client: a window column on each side and the
## map centred between them; docked windows are tabs of their column; the icon menu and both
## rows of the action bar fit on the screen.
##   .\tools\e2e_run.ps1 -Data e2e_layoutc -Fresh -Runs "c=dev:pw123456:Bram" -Script "res://tests/e2e/layout_c_e2e.gd"
##   (again with -WinSize 1920x1080)

func run() -> void:
	await gm("/level 40")
	await travel(21, 33, "town")
	await sleep(1.0)
	var h = gc.hud
	for w in h.windows.values().duplicate():         # start-up prompts and the default columns
		h.close_window(w)
	await frames(10)
	var vs: Vector2 = h.view_size()
	var wr: Rect2 = h.world_rect()
	var g: Dictionary = h._geom()
	say("screen %s map %s left %s right %s" % [vs, wr, g["left"], g["rw"]])
	check("a left column", float(g["left"]) > 150.0 and h.dock_left_scroll.visible)
	check("the map is centred", absf(wr.position.x - (vs.x - wr.end.x)) <= 12.0, "%s / %s" % [wr.position.x, vs.x - wr.end.x])
	check("the columns are alike", absf(float(g["left"]) - float(g["rw"])) <= 14.0)
	# windows as tabs
	for id in ["inventory", "backpack", "analyzer", "spellbook", "tracker", "quests"]:
		h.open_window(id)
		await frames(6)
	await frames(10)
	var inv: Control = h.windows["inventory"]
	var bag: Control = h.windows["backpack"]
	var ana: Control = h.windows["analyzer"]
	check("equipment docked left", inv.get_parent() == h.dock_left)
	check("backpack docked right", bag.get_parent() == h.dock)
	check("the newest left tab shows (quests)", h.windows["quests"].visible and not inv.visible and not ana.visible)
	check("left tabs strip", h.tabs_left.visible and h.tabs_left.get_child_count() == 4, str(h.tabs_left.get_child_count()))
	check("right tabs strip", h.tabs_right.visible and h.tabs_right.get_child_count() == 2, str(h.tabs_right.get_child_count()))
	check("the battle list stays in view", h.battle_list.visible and h.battle_list.get_parent() == h.dock)
	await shot("01_abas")
	# a real click on the equipment tab
	var tab: Button = h.tabs_left.get_node_or_null("Tab_inventory")
	check("equipment tab", tab != null)
	if tab:
		await _click(tab)
	check("click shows the equipment", inv.visible and not h.windows["quests"].visible)
	var btab: Button = h.tabs_right.get_node_or_null("Tab_backpack")
	check("backpack tab", btab != null)
	if btab:
		await _click(btab)
	check("bag and equipment both in view", inv.visible and bag.visible)
	await shot("02_equip_e_mochila")
	# a hidden tab's menu button brings it to the front instead of closing it
	h.toggle_window("analyzer")
	await frames(6)
	check("menu button shows a hidden tab", h.windows.has("analyzer") and ana.visible and not inv.visible)
	h.close_window(ana)
	await frames(6)
	check("closing a tab shows the next one", (inv.visible or h.windows["quests"].visible) and h.tabs_left.get_child_count() == 3)
	# the icon menu and the two-row bar fit
	var all_in := true
	for b in h.menu_grid.get_children():
		if b.visible and (b.get_global_rect().end.x > vs.x + 0.5 or b.get_global_rect().position.x < 0):
			all_in = false
			say("menu button out: %s %s" % [b.name, b.get_global_rect()])
	check("menu buttons on screen", all_in)
	check("24 slots", h.spell_btns.size() == 24)
	var r0: Rect2 = h.spell_btns[0].get_global_rect()
	var r12: Rect2 = h.spell_btns[12].get_global_rect()
	check("second row under the first", r12.position.y > r0.end.y - 1 and absf(r12.position.x - r0.position.x) < 1)
	var bar_in := true
	for b in h.spell_btns:
		var r: Rect2 = b.get_global_rect()
		if r.end.y > vs.y + 0.5 or r.end.x > wr.end.x + 0.5:
			bar_in = false
	check("the bar fits under the map", bar_in)
	var cr: Rect2 = h.chat.get_global_rect()
	check("the chat fits", cr.end.x <= wr.end.x + 1 and cr.end.y <= vs.y + 1, str(cr))
	await shot("03_layout_c")

func _click(c: Control) -> void:
	var at: Vector2 = c.get_viewport().get_screen_transform() * (c.get_global_transform_with_canvas() * (c.size / 2.0))
	gc._dev_mouse(at, true)
	await frames(2)
	gc._dev_mouse(at, false)
	await frames(8)
