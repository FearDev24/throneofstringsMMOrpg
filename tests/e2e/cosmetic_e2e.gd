extends E2EDriver
## Cosmetic selection (D-092, docs/STRINGS_COSMETIC_SELECTION_SYSTEM.md) through the real Outfit
## window, on a scratch server. Phases:
##   vazio   a normal server: no cosmetic is approved, the Cosmetics tab shows None and an empty
##           state; the server refuses a prototype id sent by hand.
##   lab_a   a LAB server (--cosmetics-lab, prototypes, test only): list, a locked one, a forged
##           request, preview without confirming, cancel, confirm, outfit independence, walking,
##           the 10 s out-of-combat manifestation, cut by real combat, restart after it.
##   lab_b   at the same time, a second player: sees lab_a's cosmetic (sync) and the viewer
##           settings (only mine, reduce, hide large).
##   relog   lab_a again in a new client process: the choice survived the logout.
## Declared setup: /level 80 (promodata characters start at 1 on this branch), /cosmetic <id>
## (GM, test servers) unlocks one prototype at a time.

const SPOT := Vector2i(40, 31)                   # the open square in front of the town hall
const WINGS := "lab_asas_do_arauto"
const WOLF := "lab_lobo_ancestral"

var phase := ""

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--e2e-phase="):
			phase = a.get_slice("=", 1)
	say("phase " + phase + " as " + str(gc.state.me.get("name", "")))
	match phase:
		"vazio": await _empty()
		"lab_a": await _lab_a()
		"lab_b": await _lab_b()
		"relog": await _relog()
		_: check("known phase", false, phase)

func _cos() -> Dictionary:
	return gc.state.cosmetics

func _my_entity() -> Dictionary:
	return gc.state.entities.get(gc.state.player_id, {})

func _view(eid: int):
	return gc.world.views.get(eid)

func _win():
	return gc.hud.windows.get("outfit")

## Clicks a control found by its node name (the cosmetic rows carry their id in the name).
func press_node(node_name: String, timeout := 8.0) -> bool:
	var found: Array = [null]
	var ok := await wait(func():
		var all: Array = []
		_flat(gc.ui, all)
		for c in all:
			if c is Control and c.name == node_name and c.is_visible_in_tree():
				found[0] = c
				return true
		return false, timeout, "control %s" % node_name)
	if not ok:
		return false
	var c: Control = found[0]
	var p: Node = c.get_parent()
	while p != null and not (p is ScrollContainer):
		p = p.get_parent()
	if p is ScrollContainer:
		(p as ScrollContainer).ensure_control_visible(c)
		await frames(4)
	var at: Vector2 = c.get_viewport().get_screen_transform() * (c.get_global_transform_with_canvas() * (c.size / 2.0))
	say("CLICK node %s at %s" % [node_name, at])
	gc._dev_mouse(at, true)
	await frames(2)
	gc._dev_mouse(at, false)
	await frames(6)
	return true

func _open_cosmetics() -> bool:
	if _win() == null:
		gc.hud.open_window("outfit")
	if not await wait(func(): return _win() != null, 5, "outfit window"):
		return false
	await frames(8)
	if str(_win().tab) != "cosmetics":
		await press_node("Tab_cosmetics")
	return await wait(func(): return str(_win().tab) == "cosmetics" and not _cos().is_empty(), 6, "cosmetics tab")

# --------------------------------------------------------------------------------- vazio
func _empty() -> void:
	await travel(SPOT.x, SPOT.y, "town")
	gc.hud.open_window("outfit")
	await wait(func(): return _win() != null, 5, "outfit window")
	await frames(10)
	await shot("01_aba_outfits")
	check("Cosmetics tab opens", await _open_cosmetics())
	await frames(10)
	await shot("02_aba_cosmeticos_vazia")
	check("no cosmetic approved: empty catalogue", CosmeticCatalog.all().is_empty())
	check("the server is not in lab mode", not bool(_cos().get("lab", true)))
	check("None is what is worn", str(_cos().get("equipped", "x")) == "" and str(_my_entity().get("cfx", "x")) == "")
	check("empty state shown", find_button("Confirm") == null and _has_label("No cosmetics available yet."))
	# a forged request for a prototype id on a normal server
	gc.send({"t": Proto.C_COSMETIC_SET, "id": WINGS})
	await sleep(1.5)
	check("a prototype id is refused on a normal server", str(_my_entity().get("cfx", "")) == "" and str(_cos().get("equipped", "")) == "")
	# the outfit tab still works as before
	await press_node("Tab_outfits")
	await frames(8)
	check("Outfits tab: Apply still there", find_button("Apply") != null)
	await shot("03_aba_outfits_de_novo")

func _has_label(t: String) -> bool:
	var all: Array = []
	_flat(gc.ui, all)
	for c in all:
		if c is Label and c.is_visible_in_tree() and str(c.text) == t:
			return true
	return false

# --------------------------------------------------------------------------------- lab_a
func _lab_a() -> void:
	await gm("/level 80")
	await gm("/cosmetic " + WINGS)
	await travel(SPOT.x, SPOT.y, "town")
	check("lab server lists the prototypes", await wait(func(): return bool(_cos().get("lab", false)) and CosmeticCatalog.exists(WINGS), 8, "lab catalogue"))
	check("one prototype unlocked", (_cos().get("owned", []) as Array).has(WINGS) and not (_cos().get("owned", []) as Array).has(WOLF))
	var outfit_before := str(_my_entity().get("of", ""))
	check("Cosmetics tab opens", await _open_cosmetics())
	await frames(10)
	await shot("10_lista_lab")
	# a locked one: preview allowed, Confirm not
	check("select a locked cosmetic", await press_node("Cos_" + WOLF))
	await frames(30)
	await shot("11_bloqueado_previa")
	var ok_btn = _find_named("Confirm")
	check("locked: Confirm disabled", ok_btn != null and ok_btn.disabled)
	# a forged request for the locked one
	gc.send({"t": Proto.C_COSMETIC_SET, "id": WOLF})
	await sleep(1.2)
	check("locked: the server refuses a forged request", str(_my_entity().get("cfx", "")) == "")
	# preview the unlocked wings without confirming
	check("select the wings", await press_node("Cos_" + WINGS))
	for i in 4:
		await sleep(0.35)
		await shot("12_previa_dir%d" % i)
		await press_node("Turn_next")
	await press_node("WithToggle")
	await sleep(0.3)
	await shot("13_previa_sem_efeito")
	await press_node("WithToggle")
	await press_node("SizeToggle")
	await sleep(0.5)
	await shot("14_previa_ampliada")
	await press_node("SizeToggle")
	await sleep(1.5)
	check("preview does not change the character on the server", str(_my_entity().get("cfx", "")) == "" and str(_cos().get("equipped", "")) == "")
	check("Cancel", await press_node("Cancel"))
	await frames(6)
	check("Cancel returns to what is worn", str(_win().csel) == "")
	# confirm
	await press_node("Cos_" + WINGS)
	check("Confirm", await press_node("Confirm"))
	check("worn: own net state", await wait(func(): return str(_my_entity().get("cfx", "")) == WINGS, 6, "cfx"))
	check("the outfit did not change", str(_my_entity().get("of", "")) == outfit_before)
	await frames(10)
	await shot("15_equipado_janela")
	# changing the outfit keeps the cosmetic
	await press_node("Tab_outfits")
	await press(">")
	await press("Apply")
	check("a new outfit is worn", await wait(func(): return str(_my_entity().get("of", "")) != outfit_before, 6, "outfit changed"))
	await sleep(0.6)
	check("the cosmetic stayed", str(_my_entity().get("cfx", "")) == WINGS)
	gc.hud.close_window(_win())
	gc.zoom_map(1)
	gc.zoom_map(1)
	await frames(20)
	await shot("16_mundo_asas")
	await burst("m_a_asas_parado", 18, 0.06, gc.state.player_id)
	var home := me()
	tap(home.x + 3, home.y)
	await sleep(0.1)
	await burst("m_a_asas_andando", 14, 0.04, gc.state.player_id)
	await shot("17_mundo_asas_andando")
	await wait(func(): return me() == Vector2i(home.x + 3, home.y), 6, "walk east")
	tap(home.x, home.y + 2)
	await sleep(0.1)
	await burst("m_a_asas_virando", 14, 0.04, gc.state.player_id)
	await shot("18_mundo_asas_virando")
	await wait(func(): return me() == Vector2i(home.x, home.y + 2), 6, "walk south")
	say("SIGNAL wings_on")
	# a spirit: the 10 s out-of-combat rule
	await gm("/cosmetic " + WOLF)
	gc.send({"t": Proto.C_COSMETIC_SET, "id": WOLF})
	check("spirit worn", await wait(func(): return str(_my_entity().get("cfx", "")) == WOLF, 6, "wolf"))
	var t0 := Time.get_ticks_msec()
	var v = _view(gc.state.player_id)
	check("manifests after about 10 s out of combat", await wait(func(): return v.cosmetic != null and v.cosmetic.cycle != null and v.cosmetic.cycle.playing(), 16, "first manifestation"))
	var first_s := (Time.get_ticks_msec() - t0) / 1000.0
	say("FIRST_MANIFESTATION_S %.2f" % first_s)
	check("not before 10 s", first_s >= 9.5, "%.2f s" % first_s)
	await burst("m_a_espirito", 34, 0.03, gc.state.player_id)
	await shot("20_espirito_3")
	await sleep(3.0)                     # the other client is still recording this manifestation
	# into real combat: hunt a rat in greenwood
	await travel(10, 31, "greenwood")
	await ensure_chase()
	var started := Time.get_ticks_msec()
	var hit := false
	while Time.get_ticks_msec() - started < 30000 and not hit:
		var r := nearest_monster("rat", 10)
		if r.is_empty():
			await sleep(0.5)
			continue
		gc.send({"t": Proto.C_TARGET, "id": int(r["id"])})
		hit = await wait(func(): return bool(_my_entity().get("bt", false)), 8, "battle lock")
	check("in combat (server battle lock, bt)", hit)
	check("a manifestation never shows in combat", await wait(func():
		var vv = _view(gc.state.player_id)
		return vv != null and vv.cosmetic != null and not vv.cosmetic.cycle.playing() and not vv.cosmetic.back.visible, 2, "hidden in combat"))
	var never := true
	var until := Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < until and bool(_my_entity().get("bt", false)):
		var vv = _view(gc.state.player_id)
		if vv != null and vv.cosmetic != null and vv.cosmetic.cycle.playing():
			never = false
		await frames(2)
	check("12 s of fighting: no manifestation", never)
	await shot("21_combate_sem_espirito")
	gc.send({"t": Proto.C_TARGET, "id": 0})
	await travel(SPOT.x, SPOT.y, "town")
	check("out of combat again", await wait(func(): return not bool(_my_entity().get("bt", true)), 80, "battle lock over (60 s)"))
	var t1 := Time.get_ticks_msec()
	var vv2 = _view(gc.state.player_id)
	await wait(func(): return vv2 != null and vv2.cosmetic != null and vv2.cosmetic.cycle.playing(), 16, "manifestation after combat")
	var after_s := (Time.get_ticks_msec() - t1) / 1000.0
	say("AFTER_COMBAT_S %.2f" % after_s)
	check("after combat the 10 s count restarts (no backlog)", after_s >= 9.5 and after_s <= 14.0, "%.2f s" % after_s)
	await shot("22_espirito_depois_do_combate")
	say("FPS %d" % Engine.get_frames_per_second())

## A real-time sequence for a GIF: frames saved as <name>_NN.png, each with its time and where
## the followed character is on screen (for cropping), in <name>.json.
func burst(name: String, n: int, every: float, follow_id: int) -> void:
	var meta := {"frames": [], "follow": follow_id}
	var t0 := Time.get_ticks_msec()
	for i in n:
		await RenderingServer.frame_post_draw
		var img: Image = gc.get_viewport().get_texture().get_image()
		img.save_png(out_dir.path_join("%s_%02d.png" % [name, i]))
		meta["frames"].append({"t": Time.get_ticks_msec() - t0, "at": _screen_of(follow_id)})
		await sleep(every)
	var f := FileAccess.open(out_dir.path_join(name + ".json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(meta))
	say("BURST %s %d" % [name, n])

func _screen_of(eid: int) -> Array:
	var v = _view(eid)
	if v == null:
		return [0, 0]
	var p: Vector2 = v.get_viewport().get_screen_transform() * v.get_global_transform_with_canvas().origin
	return [p.x, p.y]

func _find_named(n: String):
	var all: Array = []
	_flat(gc.ui, all)
	for c in all:
		if c.name == n and c is Control and c.is_visible_in_tree():
			return c
	return null

# --------------------------------------------------------------------------------- lab_b
func _lab_b() -> void:
	await gm("/level 80")
	await travel(SPOT.x + 2, SPOT.y + 1, "town")
	var a_id := [0]
	check("sees the other player wear the wings (sync)", await wait(func():
		for eid in gc.state.entities:
			var e: Dictionary = gc.state.entities[eid]
			if str(e.get("k", "")) == "p" and int(eid) != gc.state.player_id and str(e.get("cfx", "")) == WINGS:
				a_id[0] = int(eid)
				return true
		return false, 120, "other player's cfx"))
	await wait(func():
		var v = _view(a_id[0])
		return v != null and v.cosmetic != null and v.cosmetic.back.visible, 10, "drawn")
	gc.zoom_map(1)
	gc.zoom_map(1)
	await frames(20)
	await shot("30_outro_jogador_ve_asas")
	await burst("m_b_asas_do_outro", 18, 0.06, a_id[0])
	var v = _view(a_id[0])
	check("drawn for the other player", v != null and v.cosmetic != null and v.cosmetic.back.visible)
	check("depth-sorted just behind its owner", v != null and v.cosmetic != null and v.cosmetic.holder.get_parent() == gc.world.entity_layer and v.cosmetic.holder.position.y < v.position.y)
	# viewer settings, through the Interface window
	for m in [["mine", "Only mine", "31_so_os_meus"], ["reduce", "Reduce others'", "32_reduzir_outros"], ["all", "Show all", "33_mostrar_todos"]]:
		gc.hud.open_window("interface")
		await wait(func(): return gc.hud.windows.has("interface"), 5, "interface window")
		await frames(6)
		await press_node("CosFx_" + str(m[0]))
		gc.hud.close_window(gc.hud.windows["interface"])
		await frames(12)
		await shot(str(m[2]))
		var vv = _view(a_id[0])
		match str(m[0]):
			"mine": check("only mine: the other's wings hidden", vv != null and vv.cosmetic != null and not vv.cosmetic.back.visible)
			"reduce": check("reduce: the other's wings faded", vv != null and vv.cosmetic != null and vv.cosmetic.back.visible and vv.cosmetic.back.modulate.a < 0.6)
			# not the "reduce" 45 %; the wings may still fade to 60 % when a player stands behind
			# their owner (the protection fade, D-092 layer review)
			"all": check("show all again", vv != null and vv.cosmetic != null and vv.cosmetic.back.visible and vv.cosmetic.back.modulate.a >= 0.59)
	# the spirit: hidden by "hide large manifestations", shown otherwise
	await wait(func(): return str(gc.state.entities.get(a_id[0], {}).get("cfx", "")) == WOLF, 90, "other switches to the wolf")
	CosmeticFx.set_view_mode("hide_large")
	var hid := true
	var until := Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < until:
		var vv = _view(a_id[0])
		if vv != null and vv.cosmetic != null and vv.cosmetic.back.visible:
			hid = false
		await frames(2)
	check("hide large: the other's spirit never shown", hid)
	CosmeticFx.set_view_mode("all")
	check("show all: the other's spirit manifests", await wait(func():
		var vv = _view(a_id[0])
		return vv != null and vv.cosmetic != null and vv.cosmetic.back.visible, 14, "other's spirit"))
	await burst("m_b_espirito_do_outro", 30, 0.03, a_id[0])
	await shot("34_outro_espirito")

# --------------------------------------------------------------------------------- relog
func _relog() -> void:
	check("after logout the cosmetic is still worn", await wait(func(): return str(_cos().get("equipped", "")) == WOLF and str(_my_entity().get("cfx", "")) == WOLF, 10, "persisted"))
	check("and still owned", (_cos().get("owned", []) as Array).has(WINGS) and (_cos().get("owned", []) as Array).has(WOLF))
	check("Cosmetics tab opens", await _open_cosmetics())
	await frames(10)
	await shot("40_relog_janela")
	# take it off: None
	await press_node("Cos_none")
	await press_node("Confirm")
	check("None: taken off", await wait(func(): return str(_my_entity().get("cfx", "x")) == "", 6, "unequipped"))
	await shot("41_nenhum")
