extends "res://tests/e2e/cosmetic_e2e.gd"
## Players' tickets of 2026-10-13 (docs/TICKETS.md), in the real PC client on a scratch server:
##   tip    the item card stays open while the mouse rests on an item, through the "self"
##          updates that regeneration sends every few seconds (they used to rebuild the
##          backpack, freeing the slot under the mouse and closing its card)
##   iface  Menu > Interface exists on PC: the text size (which there enlarges the windows too)
##          changes from it, and the window comes back after the HUD is rebuilt

func run() -> void:
	var phase := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--e2e-phase="):
			phase = a.get_slice("=", 1)
	match phase:
		"tip": await _tip()
		"iface": await _iface()
		"res": await _resolved()
		_: check("known phase", false, phase)

func _all_nodes(root: Node, out: Array, internal := true) -> void:
	for c in root.get_children(internal):
		out.append(c)
		_all_nodes(c, out, internal)

## The tooltip popup Godot shows for the control under the mouse (a visible PopupPanel).
func _tooltip_open() -> bool:
	var all: Array = []
	_all_nodes(gc.get_viewport(), all)
	for n in all:
		if n is PopupPanel and n.visible:
			return true
	return false

## The pointer goes straight to the game's viewport (the OS cursor is the user's: never moved).
func _move_mouse(at: Vector2) -> void:
	var vp: Viewport = gc.get_viewport()
	vp.notification(NOTIFICATION_WM_MOUSE_ENTER)
	var mm := InputEventMouseMotion.new()
	mm.position = at
	mm.global_position = at
	mm.relative = Vector2(1, 0)
	vp.push_input(mm)

## A click straight into the game's viewport (press and release on the same spot; the OS cursor
## is the user's and may move between them, which cancels a button press).
func _click(at: Vector2) -> void:
	_move_mouse(at)
	await frames(2)
	for down in [true, false]:
		var mb := InputEventMouseButton.new()
		mb.position = at
		mb.global_position = at
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = down
		mb.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		gc.get_viewport().push_input(mb)
		await frames(2)

func _click_node(node_name: String) -> bool:
	var found: Array = [null]
	if not await wait(func():
		var all: Array = []
		_all_nodes(gc.ui, all, false)
		for c in all:
			if c is Control and c.name == node_name and c.is_visible_in_tree():
				found[0] = c
				return true
		return false, 8, "control " + node_name):
		return false
	var c: Control = found[0]
	# below the fold: scroll every scrolling ancestor to it (the window, then the side column)
	var sc: Node = c.get_parent()
	while sc != null:
		if sc is ScrollContainer:
			(sc as ScrollContainer).ensure_control_visible(c)
			await frames(3)
		sc = sc.get_parent()
	await _click(c.get_global_transform_with_canvas() * (c.size / 2.0))
	await frames(6)
	return true

## The game's frame with the item card on it: the card is an embedded subwindow, which the
## viewport's own texture leaves out, so its rendered texture is laid over at its position
## (only the game's own pixels: never a capture of the user's screen).
func _screen_shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = gc.get_viewport().get_texture().get_image()
	var all: Array = []
	_all_nodes(gc.get_viewport(), all)
	for n in all:
		if n is PopupPanel and n.visible:
			var card: Image = (n as Window).get_texture().get_image()
			card.convert(img.get_format())
			img.blit_rect(card, Rect2i(Vector2i.ZERO, card.get_size()), (n as Window).position)
	img.save_png(out_dir.path_join(name + ".png"))
	say("SHOT %s" % name)

func _screen_center(c: Control) -> Vector2:
	return c.get_viewport().get_screen_transform() * (c.get_global_transform_with_canvas() * (c.size / 2.0))

func _tip() -> void:
	await gm("/give health_potion 7")
	await gm("/give mana_potion 4")
	await sleep(1.0)
	var hud = gc.hud
	if not hud.windows.has("backpack"):
		hud.open_inventory()
	check("backpack open", await wait(func(): return hud.windows.has("backpack"), 6, "backpack"))
	var slot: Control = null
	var all: Array = []
	_all_nodes(hud.windows["backpack"], all, false)
	for n in all:
		if n is ItemSlot and not n.stack.is_empty() and n.is_visible_in_tree():
			slot = n
			break
	check("an item in the backpack", slot != null)
	if slot == null:
		return
	var at: Vector2 = slot.get_global_transform_with_canvas() * (slot.size / 2.0)     # viewport coordinates
	say("HOVER %s at %s" % [str(slot.stack.get("id", "")), at])
	_move_mouse(at)
	await frames(3)
	_move_mouse(at + Vector2(1, 0))
	await sleep(1.0)
	var hov: Control = gc.get_viewport().gui_get_hovered_control()
	var wins: Array = []
	var nodes: Array = []
	_all_nodes(gc.get_viewport(), nodes)
	for n in nodes:
		if n is Window and n.visible:
			wins.append("%s(%s)" % [n.get_class(), n.name])
	say("DEBUG hovered=%s tooltip=%s mouse=%s windows=%s" % [hov.get_class() + ":" + str(hov.name) if hov else "none",
		hov.get_tooltip(hov.get_local_mouse_position()) if hov else "", gc.get_viewport().get_mouse_position(), wins])
	check("item card opens", await wait(func(): return _tooltip_open(), 4, "tooltip"))
	var pops: Array = []
	_all_nodes(gc.get_viewport(), pops)
	for n in pops:
		if n is PopupPanel and n.visible:
			say("CARD at %s size %s (window %s)" % [n.position, n.size, gc.get_window().size])
	_screen_shot("01_card_aberto")
	# the mouse rests; "self" arrives as regeneration sends it (every second here, faster than real)
	var real_self := [0]
	var events: Array = []
	gc.state.changed.connect(func(w):
		if w == "self": real_self[0] += 1
		events.append(w))
	var open_seconds := 0
	for i in 10:
		events.clear()
		gc.state.changed.emit("self")
		await sleep(1.0)
		if _tooltip_open():
			open_seconds += 1
		say("SEC %d open=%s mouse=%s events=%s" % [i, _tooltip_open(), gc.get_viewport().get_mouse_position(), events])
		if i == 4:
			_screen_shot("02_card_5s")
	_screen_shot("03_card_10s")
	# the cause, checked directly: the slot under the mouse must survive the "self" updates
	check("the hovered slot is the same node after 10 s", is_instance_valid(slot) and slot.is_inside_tree())
	say("self updates in 10 s: %d (%d sent by the test)" % [real_self[0], 10])
	check("item card still open after 10 s of self updates", open_seconds == 10, "%d of 10 s" % open_seconds)
	# a real change the backpack shows (gold) may still rebuild it: that is expected
	_move_mouse(at + Vector2(300, 0))
	await sleep(0.5)

func _iface() -> void:
	var hud = gc.hud
	check("PC layout", gc.pc_layout)
	hud.open_window("menu")
	check("menu open", await wait(func(): return hud.windows.has("menu"), 5, "menu"))
	await frames(6)
	var entry: Button = null
	var all: Array = []
	_all_nodes(hud.windows["menu"], all, false)
	for n in all:
		if n is Button and str(n.text).begins_with("Interface") and n.is_visible_in_tree():
			entry = n
	check("Menu has the Interface entry on PC", entry != null)
	shot("01_menu_pc")
	if entry == null:
		return
	var p: Node = entry.get_parent()
	while p != null and not (p is ScrollContainer):
		p = p.get_parent()
	if p is ScrollContainer:
		(p as ScrollContainer).ensure_control_visible(entry)
		await frames(4)
	await _click(entry.get_global_transform_with_canvas() * (entry.size / 2.0))
	check("Interface window opens", await wait(func(): return hud.windows.has("interface"), 5, "interface"))
	await frames(10)
	shot("02_interface_pc_normal")
	var before := UiKit.tsz(9)
	check("text size: Large", await _click_node("TextSize_1"))
	check("bigger text", await wait(func(): return UiKit.text_size == 1 and UiKit.tsz(9) > before, 6, "text size"))
	check("window back after the HUD rebuild", await wait(func(): return gc.hud.windows.has("interface"), 6, "interface again"))
	await sleep(1.0)
	shot("03_interface_pc_grande")
	check("text size: Larger", await _click_node("TextSize_2"))
	await wait(func(): return UiKit.text_size == 2, 6, "larger")
	await sleep(1.0)
	shot("04_interface_pc_maior")
	gc.hud.open_inventory()
	await sleep(1.0)
	shot("05_janelas_maior")
	check("text size back to Normal", await _click_node("TextSize_0"))
	await wait(func(): return UiKit.text_size == 0, 6, "normal")
	await sleep(1.0)
	shot("06_interface_pc_normal_de_novo")

## Resolved tickets: the player sends one through the window; the test asks the harness to drop
## <data dir>/control/tickets.json (as tools/resolve_tickets.ps1 does on the VM) by writing
## SIGNAL_resolve in the output folder; the client must get the notice and show the status and
## the team's reply in the window.
func _resolved() -> void:
	var hud = gc.hud
	hud.open_window("ticket")
	check("ticket window open", await wait(func(): return hud.windows.has("ticket"), 5, "ticket window"))
	var w = hud.windows["ticket"]
	await wait(func(): return not gc.state.ticket.is_empty(), 5, "own tickets")
	w.editor.text = "O card do item some depois de alguns segundos na mochila."
	w._on_text()
	await frames(4)
	await _click(w.send_btn.get_global_transform_with_canvas() * (w.send_btn.size / 2.0))
	check("ticket sent", await wait(func(): return gc.state.ticket.get("mine", []).size() == 1, 6, "sent"))
	await sleep(0.5)
	shot("01_ticket_recebido")
	var mark := notices.size()
	var f := FileAccess.open(out_dir.path_join("SIGNAL_resolve"), FileAccess.WRITE)
	f.store_string("resolve")
	f.close()
	say("SIGNAL resolve")
	var got := await wait(func():
		var m: Array = gc.state.ticket.get("mine", [])
		return not m.is_empty() and str(m[0].get("status", "")) == "resolved", 40, "resolved")
	check("the list shows the ticket resolved", got)
	var n := await wait_notice(mark, "resolv", 5.0)
	check("notice: ticket resolved", n != "", n)
	var m0: Dictionary = gc.state.ticket.get("mine", [{}])[0]
	check("the team's reply arrives", str(m0.get("note", "")) == "Corrigido na versão 15. Obrigado!", str(m0.get("note", "")))
	await sleep(0.6)
	shot("02_ticket_resolvido")
