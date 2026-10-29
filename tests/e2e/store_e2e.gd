extends E2EDriver
## The PC Store's cosmetics (D-103, docs/STORE.md) through the real Store and Outfit windows, on a
## scratch server. Phases (one after the other, same account):
##   pc     the Cosmetics tab lists the six and the Collection; one bought with the window's own
##          button (Spools spent, "Owned", the Cosmetics tab of the Outfit window unlocks it);
##          Preview opens the live preview of one not bought; worn through Confirm and seen in
##          the world; the Collection then costs only the rest and buys it.
##   phone  the phone version of the window (CashShopWindow.phone_test): no Store, no Cosmetics
##          tab, no Buy Spools link, only Premium and the free rewards; the cosmetics bought on PC
##          are still owned (they belong to the account) and still worn.
## Declared setup: /spools 3000 (GM, test servers). The Buy Spools button is never pressed (it
## opens the website in the browser).
##   .\tools\e2e_run.ps1 -Data e2e_store -Fresh -Runs "pc=dev:pw123456:Bram;phone=dev:pw123456:Bram" -Script "res://tests/e2e/store_e2e.gd"

const SIX := ["ancestral_wolf", "forest_spirit", "phantom_sentinel", "herald_wings", "crimson_avatar", "string_guardian"]
var phase := ""

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--e2e-phase="):
			phase = a.get_slice("=", 1)
	match phase:
		"pc": await _pc()
		"phone": await _phone()

func node(n: String) -> Node:
	return gc.ui.find_child(n, true, false)

## A real mouse click on a named control (the price buttons' text is a number).
func click(n: String, timeout := 8.0) -> bool:
	var c: Array = [null]
	if not await wait(func(): c[0] = node(n); return c[0] != null and (c[0] as Control).is_visible_in_tree(), timeout, n):
		return false
	await frames(8)                         # the window redraws when its data arrives: find it again
	var b := node(n) as Control
	if b == null:
		return false
	var p: Node = b.get_parent()
	while p != null and not (p is ScrollContainer):
		p = p.get_parent()
	if p is ScrollContainer:
		(p as ScrollContainer).ensure_control_visible(b)
		await frames(4)
	var at: Vector2 = b.get_viewport().get_screen_transform() * (b.get_global_transform_with_canvas() * (b.size / 2.0))
	say("CLICK %s at %s" % [n, at])
	gc._dev_mouse(at, true)
	await frames(2)
	gc._dev_mouse(at, false)
	await frames(6)
	return true

func cash() -> Dictionary:
	return gc.state.cash

func product(pid: String) -> Dictionary:
	for x in cash().get("products", []):
		if str(x["id"]) == pid:
			return x
	return {}

func owned_cos() -> Array:
	return gc.state.cosmetics.get("owned", [])

func _pc() -> void:
	await gm("/spools 3000")
	await travel(40, 31, "town")
	gc.zoom_map(1)
	gc.hud.open_window("cash")
	check("Store opens", await wait(func(): return gc.hud.windows.has("cash") and int(cash().get("spools", 0)) >= 3000, 8, "store with 3000 spools"))
	check("Store tab on PC", node("Tab_store") != null)
	check("Buy Spools button on PC", node("BuySpools") != null)
	check("Cosmetics tab", await click("Tab_cosmetics"))
	await frames(10)
	await shot("01_aba_cosmeticos")
	for id in SIX:
		check("%s listed with its price" % id, node("Buy_cosmetic_" + id) != null)
	check("Collection listed", node("Buy_cosmetic_collection") != null)
	check("Collection 2200", int(product("cosmetic_collection").get("price", 0)) == 2200)
	# buy one with the window's own button
	check("buy the wolf", await click("Buy_cosmetic_ancestral_wolf"))
	check("wolf bought: 300 Spools", await wait(func(): return int(cash().get("spools", 0)) == 2700 and bool(product("cosmetic_ancestral_wolf").get("owned", false)), 8, "wolf owned"))
	check("wolf in the cosmetics list", await wait(func(): return owned_cos().has("ancestral_wolf"), 8, "S_COSMETICS"))
	check("card says Owned", await wait(func(): return node("Owned_cosmetic_ancestral_wolf") != null, 5, "Owned label"))
	check("Collection now costs the rest (2200)", int(product("cosmetic_collection").get("price", 0)) == 2200)
	await shot("02_lobo_comprado")
	# preview of one not bought: the Outfit window's live preview
	check("Preview the avatar", await click("Preview_cosmetic_crimson_avatar"))
	check("Outfit window on the avatar", await wait(func():
		var w = gc.hud.windows.get("outfit")
		return w != null and w.tab == "cosmetics" and w.csel == "crimson_avatar", 6, "outfit preview"))
	await sleep(2.0)
	await shot("03_previa_avatar_nao_comprado")
	var ok_b = node("Confirm")
	check("not bought: Confirm disabled", ok_b != null and ok_b.disabled)
	# wear the wolf
	check("pick the wolf", await click("Cos_ancestral_wolf"))
	check("Confirm", await click("Confirm"))
	check("wolf worn", await wait(func(): return str(gc.state.cosmetics.get("equipped", "")) == "ancestral_wolf", 6, "equipped"))
	for w in ["outfit", "cash"]:
		if gc.hud.windows.has(w):
			gc.hud.close_window(gc.hud.windows[w])
	await sleep(13.0)                       # out of combat: the wolf comes every 10 s
	await shot("04_lobo_no_mundo")
	var e: Dictionary = gc.state.entities.get(gc.state.player_id, {})
	check("everyone sees it (cfx)", str(e.get("cfx", "")) == "ancestral_wolf")
	# the Collection
	gc.hud.open_window("cash")
	await wait(func(): return gc.hud.windows.has("cash"), 5, "store again")
	check("Cosmetics tab again", await click("Tab_cosmetics"))
	check("buy the Collection", await click("Buy_cosmetic_collection"))
	check("Collection: 2200 spent", await wait(func(): return int(cash().get("spools", 0)) == 500, 8, "500 left"))
	check("all six owned", await wait(func(): return SIX.all(func(i): return owned_cos().has(i)), 8, "six owned"))
	await frames(10)
	await shot("05_colecao_comprada")
	check("Collection Owned", await wait(func(): return node("Owned_cosmetic_collection") != null, 5, "collection owned label"))
	if gc.hud.windows.has("cash"):
		gc.hud.close_window(gc.hud.windows["cash"])

func _phone() -> void:
	CashShopWindow.phone_test = true
	await travel(40, 31, "town")
	gc.hud.open_window("cash")
	check("window opens", await wait(func(): return gc.hud.windows.has("cash") and not cash().is_empty(), 8, "window"))
	await frames(10)
	await shot("10_celular_premium")
	check("no Store tab", node("Tab_store") == null)
	check("no Cosmetics tab", node("Tab_cosmetics") == null)
	check("no Buy Spools link", node("BuySpools") == null)
	check("Premium tab", node("Tab_premium") != null)
	check("Free rewards tab", await click("Tab_free"))
	await frames(10)
	await shot("11_celular_recompensas")
	check("no buy button anywhere", gc.ui.find_children("Buy_*", "", true, false).is_empty())
	gc.hud.close_window(gc.hud.windows["cash"])
	gc.send({"t": Proto.C_COSMETIC_GET})
	check("cosmetics from PC still owned (account)", await wait(func(): return SIX.all(func(i): return owned_cos().has(i)), 8, "owned after relog"))
	check("still wearing the wolf", str(gc.state.cosmetics.get("equipped", "")) == "ancestral_wolf")
	CashShopWindow.phone_test = false
