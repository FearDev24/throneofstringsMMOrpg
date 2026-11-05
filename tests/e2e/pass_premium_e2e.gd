extends E2EDriver
## D-118 in the real PC client: season 1 runs (the beta season closed), Bram has every mission
## done since the season started and 600 Spools. He opens the pass, unlocks the premium track
## (500 Spools), claims the potions and the Ashen Wings, wears them, and walks a few steps.
##   (scratchpad pass_e2e.ps1 seeds the copy) .\tools\e2e_run.ps1 -Data e2e_pass -Runs "premium=dev:pw123456:Bram" -Script "res://tests/e2e/pass_premium_e2e.gd"

func _click(c: Control) -> void:
	var at: Vector2 = c.get_viewport().get_screen_transform() * (c.get_global_transform_with_canvas() * (c.size / 2.0))
	gc._dev_mouse(at, true)
	await frames(2)
	gc._dev_mouse(at, false)
	await frames(8)

func _win():
	return gc.hud.windows.get("pass")

func _bp() -> Dictionary:
	return gc.state.battle_pass

func _reward(id: String) -> Dictionary:
	for r in _bp().get("rewards", []):
		if str(r.get("id", "")) == id:
			return r
	return {}

func _box_click(name: String) -> bool:
	var w = _win()
	var c: Control = w.find_child(name, true, false) if w else null
	if c == null:
		check("button " + name, false)
		return false
	var sc := c.get_parent()                 # scroll it into view, as a player would
	while sc != null and not (sc is ScrollContainer):
		sc = sc.get_parent()
	if sc:
		(sc as ScrollContainer).ensure_control_visible(c)
		await frames(6)
	await _click(c)
	await frames(10)
	return true

func run() -> void:
	gc.hud.open_window("pass")
	check("pass open", await wait(func(): return _win() != null and not _bp().is_empty(), 6, "pass"))
	check("season 1 runs", str(_bp().get("season", "")) == "s1", str(_bp().get("season", "")))
	check("every mission done", _bp().get("missions", []).all(func(m): return int(m.get("done", 0)) >= int(m.get("of", 1))))
	await frames(10)
	shot("01_temporada")
	check("the premium reward is locked", not bool(_bp().get("has_premium", true)))
	await _box_click("PassBuyPremium")
	check("premium unlocked", await wait(func(): return bool(_bp().get("has_premium", false)), 6, "premium"))
	check("500 Spools spent", await wait(func(): return int(gc.state.cash.get("spools", -1)) == 100, 6, "spools"), str(gc.state.cash.get("spools", -1)))
	# the potions: pick, claim
	await _box_click("PassPick_potions_health")
	await _box_click("PassClaim_potions")
	check("potions claimed", await wait(func(): return str(_reward("potions").get("claimed", "")) == "health", 6, "potions"))
	# the Ashen Wings
	await _box_click("PassPick_ashen_wings_ashen")
	await frames(10)
	shot("02_premium")
	await _box_click("PassClaim_ashen_wings")
	check("Ashen Wings claimed", await wait(func(): return gc.state.cosmetics.get("owned", []).has("pass_wings_ashen"), 6, "wings"))
	check("no token in the bag", not gc.state.inv.get("items", []).any(func(st): return str(st.get("id", "")) == "wings_token_ashen"))
	await frames(10)
	shot("03_resgatado")
	gc.hud.close_window(_win())
	gc.send({"t": Proto.C_COSMETIC_SET, "id": "pass_wings_ashen"})
	check("wearing them", await wait(func(): return str(gc.state.cosmetics.get("equipped", "")) == "pass_wings_ashen", 6, "worn"))
	await sleep(2.0)
	shot("04_asas")
	var p := me()
	await walk_to(p.x + 3, p.y, 0, 8)
	await sleep(1.2)
	shot("05_andando")
