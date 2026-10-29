extends E2EDriver
## Premium benefits (D-104) in the real client, on a scratch server:
##   free   no Premium: the Training Statue window says it is a Premium benefit and choosing a
##          skill is refused (the character stays online); the Store's Premium tab lists the new
##          benefits.
##   prem   /premium 24 (GM, test servers): the same statue logs the character out to train.
##   back   the next login brings the offline training report (with /offline 120 the server
##          counts two hours).
##   .\tools\e2e_run.ps1 -Data e2e_premium -Fresh -Runs "free=dev:pw123456:Bram;prem=dev:pw123456:Bram;back=dev:pw123456:Bram" -Script "res://tests/e2e/premium_e2e.gd"

const STATUE := Vector2i(22, 32)
var phase := ""

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--e2e-phase="):
			phase = a.get_slice("=", 1)
	match phase:
		"free": await _free()
		"prem": await _prem()
		"back": await _back()

func _open_statue() -> bool:
	tap(STATUE.x, STATUE.y)
	return await wait(func(): return gc.hud.windows.has("offline"), 8, "statue window")

## A real click on the first skill button of the statue window (Sword + Shielding).
func _click_first_skill() -> bool:
	var w = gc.hud.windows.get("offline")
	if w == null:
		return false
	var all: Array = []
	_flat(w, all)
	for b in all:
		if b is Button and b.is_visible_in_tree() and b.size.x > 100:
			var at: Vector2 = b.get_viewport().get_screen_transform() * (b.get_global_transform_with_canvas() * (b.size / 2.0))
			say("CLICK skill '%s' at %s" % [b.text, at])
			gc._dev_mouse(at, true)
			await frames(2)
			gc._dev_mouse(at, false)
			await frames(6)
			return true
	return false

func _free() -> void:
	await gm("/premium -10000")
	await travel(21, 33, "town")
	check("statue window", await _open_statue())
	await frames(10)
	await shot("01_estatua_sem_premium")
	var mark := notices.size()
	check("click a skill", await _click_first_skill())
	check("refused: Premium benefit", (await wait_notice(mark, "Premium")) != "")
	await sleep(1.0)
	check("still online", gc.state.player_id != 0 and gc.state.entities.has(gc.state.player_id))
	await shot("02_recusado")
	if gc.hud.windows.has("offline"):
		gc.hud.close_window(gc.hud.windows["offline"])
	gc.hud.open_window("cash")
	await wait(func(): return gc.hud.windows.has("cash") and not gc.state.cash.is_empty(), 8, "store")
	var w = gc.hud.windows["cash"]
	w.tab = "premium"
	w.refresh()
	await frames(10)
	await shot("03_beneficios_premium")
	var ben: Array = gc.state.cash.get("benefits", [])
	check("benefit: +50% experience", ben.any(func(b): return str(b).contains("+50% experience")))
	check("benefit: offline training", ben.any(func(b): return str(b).contains("Offline training")))
	gc.hud.close_window(w)

func _prem() -> void:
	await gm("/premium 24")
	await gm("/offline 120")
	await travel(21, 33, "town")
	check("statue window", await _open_statue())
	await frames(10)
	await shot("10_estatua_premium")
	check("click a skill", await _click_first_skill())
	check("logged out to train", await wait(func(): return not gc.state.entities.has(gc.state.player_id) or gc.state.player_id == 0 or gc.hud == null, 10, "logout"))

func _back() -> void:
	check("training report window", await wait(func(): return gc.hud.windows.keys().any(func(k): return str(k).begins_with("msg_")), 10, "Welcome back window"))
	await frames(10)
	await shot("20_volta_do_treino")
