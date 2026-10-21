extends "res://tests/e2e/ui_tickets_e2e.gd"
## Battle pass, pets and bestiary miniatures (D-094) in the real PC client on a scratch server.
##   pp   pass XP, claim level 3, the token in the backpack, Unlock pet, call it from the
##        Pets window, the pet follows in the world; then a completed bestiary gives a miniature

const TOKEN := "pet_token_beta_moss_toad"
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

func _pp() -> void:
	var hud = gc.hud
	await gm("/passxp 320")
	await sleep(0.6)
	hud.toggle_window("pass")
	check("Battle Pass window", await wait(func(): return hud.windows.has("pass") and not gc.state.battle_pass.is_empty(), 6, "pass"))
	await frames(8)
	check("the season is shown", str(gc.state.battle_pass.get("season", "")) != "", str(gc.state.battle_pass.get("season", "")))
	check("level 3 reached", int(gc.state.battle_pass.get("xp", 0)) >= 300, str(gc.state.battle_pass.get("xp", 0)))
	await shot("01_passe")
	check("Claim level 3 pressed", await _click_node("PassClaim_3"))
	check("the token arrives", await wait(func(): return count(TOKEN) == 1, 6, "token"), str(count(TOKEN)))
	check("level 3 marked claimed", (gc.state.battle_pass.get("claimed", []) as Array).has(3))
	await shot("02_passe_resgatado")
	hud.close_window(hud.windows["pass"])
	# the token in the backpack: select it, Unlock pet
	if not hud.windows.has("backpack"):
		hud.open_inventory()
	await wait(func(): return hud.windows.has("backpack"), 6, "backpack")
	var w = hud.windows["backpack"]
	await frames(6)
	var slot = _slot_of_item(w, TOKEN)
	check("token shown in the backpack", slot != null)
	if slot:
		slot.tapped.emit(slot)
		await frames(8)
		await shot("03_ficha_na_mochila")
		check("Unlock pet pressed", await _click_node("PetUnlock"))
		check("the pet is owned", await wait(func(): return (gc.state.pets.get("owned", []) as Array).has(PET), 6, "owned"))
		check("the token was used up", count(TOKEN) == 0, str(count(TOKEN)))
	# the Pets window: call it
	hud.toggle_window("pets")
	check("Pets window", await wait(func(): return hud.windows.has("pets"), 6, "pets"))
	await frames(8)
	check("pet cell pressed", await _click_node("Pet_" + PET))
	check("the pet follows (server)", await wait(func(): return str(gc.state.pets.get("equipped", "")) == PET, 6, "equipped"))
	check("everyone sees it (net field)", await wait(func(): return str(gc.state.me_entity().get("pet", "")) == PET, 6, "net"))
	await frames(10)
	await shot("04_janela_mascotes")
	hud.close_window(hud.windows["pets"])
	if hud.windows.has("backpack"):
		hud.close_window(hud.windows["backpack"])
	var v = _my_view()
	check("a pet node under my character", v != null and v.pet != null and is_instance_valid(v.pet))
	# walk a little: the pet trails behind
	var at := me()
	await walk_to(at.x + 3, at.y, 0, 10.0)
	await sleep(0.5)
	if v and v.pet:
		var gap: float = v.pet.global_position.distance_to(v.global_position)
		check("the pet keeps close behind", gap > 2.0 and gap < 30.0, "%.1f px" % gap)
	await shot("05_mascote_no_mundo")
	# a completed bestiary: the miniature
	await gm("/bestiary rat 50")
	check("the rat miniature is unlocked", await wait(func(): return (gc.state.pets.get("owned", []) as Array).has("mini_rat"), 6, "mini"))
	hud.toggle_window("pets")
	await wait(func(): return hud.windows.has("pets"), 6, "pets")
	await frames(8)
	check("miniature called", await _click_node("Pet_mini_rat"))
	check("the miniature follows", await wait(func(): return str(gc.state.me_entity().get("pet", "")) == "mini_rat", 6, "mini net"))
	await frames(10)
	await shot("06_miniatura")
	hud.close_window(hud.windows["pets"])
	await sleep(0.6)
	await shot("07_miniatura_no_mundo")

func _slot_of_item(win, id: String):
	var all: Array = []
	win._collect_slots(win.body, all)
	for c in all:
		if c.source == "inv" and str(c.stack.get("id", "")) == id:
			return c
	return null
