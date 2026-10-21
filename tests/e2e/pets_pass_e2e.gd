extends "res://tests/e2e/ui_tickets_e2e.gd"
## Battle pass, pets and wings (D-094) in the real PC client on a scratch server.
##   pp   the pass window (missions, rewards), pick and claim a pet and the demon wings, unlock
##        both from the backpack, wear the wings, the pet following; the wings in each facing
##        and the angel wings beside them for comparison

const PET := "beta_moss_toad"

func run() -> void:
	var phase := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--e2e-phase="):
			phase = a.get_slice("=", 1)
	match phase:
		"pp": await _pp()
		_: check("known phase", false, phase)

func _my_view():
	return gc.world.views.get(gc.state.player_id) if gc.world else null

func _unlock_from_backpack(item: String, button: String) -> void:
	var hud = gc.hud
	if not hud.windows.has("backpack"):
		hud.open_inventory()
	await wait(func(): return hud.windows.has("backpack"), 6, "backpack")
	await frames(6)
	var slot = _slot_of_item(hud.windows["backpack"], item)
	check("%s in the backpack" % item, slot != null)
	if slot:
		slot.tapped.emit(slot)
		await frames(8)
		_move_mouse(Vector2(4, 4))                       # away from the slot: its item card must not catch the click
		await sleep(0.3)
		var w = hud.windows["backpack"]
		say("SELECTED src=%s index=%d (item at %d)" % [w.sel_src, w.sel_index, gc.state.inv.get("items", []).map(func(s): return str(s.get("id", ""))).find(item)])
		var fired := [false]
		var l2: Array = []
		_all_nodes(w, l2, false)
		for n in l2:
			if n is Button and n.name == button:
				n.pressed.connect(func(): fired[0] = true)
		for attempt in 3:                                  # the layout may still be settling under load
			await _click_node(button)
			await sleep(0.4)
			if fired[0]:
				break
		check("%s pressed (and fired)" % button, fired[0])
		check("%s used up" % item, await wait(func(): return count(item) == 0, 6, "used"), str(count(item)))

func _pp() -> void:
	var hud = gc.hud
	hud.toggle_window("pass")
	check("Battle Pass window", await wait(func(): return hud.windows.has("pass") and not gc.state.battle_pass.is_empty(), 6, "pass"))
	await frames(8)
	var ms: Array = gc.state.battle_pass.get("missions", [])
	check("four missions", ms.size() == 4, str(ms.size()))
	await shot("01_passe_inicio")
	await gm("/passdone")
	check("every mission done", await wait(func():
		return gc.state.battle_pass.get("missions", []).all(func(m): return int(m["done"]) >= int(m["of"])), 6, "done"))
	await frames(8)
	check("pet picked", await _click_node("PassPick_pet_" + PET))
	check("pet claimed", await _click_node("PassClaim_pet"))
	check("the pet token arrives", await wait(func(): return count("pet_token_" + PET) == 1, 6, "pet token"))
	check("demon wings picked", await _click_node("PassPick_wings_demon"))
	await frames(4)
	await shot("02_passe_escolha_asas")
	check("wings claimed", await _click_node("PassClaim_wings"))
	check("the wings token arrives", await wait(func(): return count("wings_token_demon") == 1, 6, "wings token"))
	await frames(8)
	await shot("03_passe_resgatado")
	hud.close_window(hud.windows["pass"])
	await _unlock_from_backpack("pet_token_" + PET, "PetUnlock")
	await _unlock_from_backpack("wings_token_demon", "CosmeticUnlock")
	check("the wings are owned", await wait(func(): return (gc.state.cosmetics.get("owned", []) as Array).has("pass_wings_demon"), 6, "owned"))
	if hud.windows.has("backpack"):
		hud.close_window(hud.windows["backpack"])
	gc.send({"t": Proto.C_PET_SET, "id": PET})
	await sleep(0.5)
	gc.send({"t": Proto.C_COSMETIC_SET, "id": "pass_wings_demon"})
	check("wings worn (net)", await wait(func(): return str(gc.state.me_entity().get("cfx", "")) == "pass_wings_demon", 6, "cfx"))
	check("pet follows (net)", await wait(func(): return str(gc.state.me_entity().get("pet", "")) == PET, 6, "pet"))
	await gm("/tp town 35 25")                              # open ground: no NPC under the wings (they fade over one)
	await sleep(2.0)                                       # the wings open
	var v = _my_view()
	check("wings drawn on my character", v != null and v.cosmetic != null and is_instance_valid(v.cosmetic))
	var at := me()
	await walk_to(at.x, at.y + 1, 0, 10.0)                 # facing the camera
	await sleep(0.8)
	await shot("04_demonio_frente")
	at = me()
	await walk_to(at.x + 2, at.y, 0, 10.0)
	await sleep(0.8)
	await shot("05_demonio_direita")
	at = me()
	await walk_to(at.x, at.y - 2, 0, 10.0)
	await sleep(0.8)
	await shot("06_demonio_costas")
	at = me()
	await walk_to(at.x - 2, at.y, 0, 10.0)
	await sleep(0.8)
	await shot("07_demonio_esquerda")
	# the angel wings, to compare (a GM grants them on this scratch server)
	await gm("/give wings_token_angel 1")
	await _unlock_from_backpack("wings_token_angel", "CosmeticUnlock")
	if hud.windows.has("backpack"):
		hud.close_window(hud.windows["backpack"])
	await sleep(0.5)
	gc.send({"t": Proto.C_COSMETIC_SET, "id": "pass_wings_angel"})
	check("angel wings worn", await wait(func(): return str(gc.state.me_entity().get("cfx", "")) == "pass_wings_angel", 6, "angel"))
	at = me()
	await walk_to(at.x, at.y + 2, 0, 10.0)
	await sleep(1.8)
	await shot("08_anjo_frente")

func _slot_of_item(win, id: String):
	var all: Array = []
	win._collect_slots(win.body, all)
	for c in all:
		if c.source == "inv" and str(c.stack.get("id", "")) == id:
			return c
	return null
