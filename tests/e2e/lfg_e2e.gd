extends E2EDriver
## D-117 with two real PC clients at once: Ilsa opens Party > Find a group and posts a listing
## for a boss; Oren sees it on the board and asks to join; Ilsa accepts on her board; both end
## in the same party and the listing shows 2 members.
##   .\tools\e2e_run.ps1 -Data e2e_lfg -Fresh -Runs "poster=promo3:pw123456:Ilsa+asker=promo4:pw123456:Oren" -Script "res://tests/e2e/lfg_e2e.gd"

var phase := ""

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--e2e-phase="):
			phase = a.get_slice("=", 1)
	say("phase " + phase + " as " + str(gc.state.me.get("name", "")))
	match phase:
		"poster": await poster()
		"asker": await asker()
		_: check("known phase", false, phase)

func _click(c: Control) -> void:
	var at: Vector2 = c.get_viewport().get_screen_transform() * (c.get_global_transform_with_canvas() * (c.size / 2.0))
	gc._dev_mouse(at, true)
	await frames(2)
	gc._dev_mouse(at, false)
	await frames(8)

func _win():
	return gc.hud.windows.get("lfg")

func _open_board() -> bool:
	gc.hud.open_window("party")
	await frames(10)
	var b: Control = gc.hud.windows["party"].find_child("PartyFindGroup", true, false)
	check("Find a group button in the Party window", b != null)
	if b:
		await _click(b)
	return await wait(func(): return _win() != null and not gc.state.lfg.is_empty(), 6, "board open")

func _in_party_with(n: String) -> bool:
	return gc.state.party != null and gc.state.party_list.any(func(m): return str(m.get("name", "")) == n)

func poster() -> void:
	if not await _open_board():
		return
	var w = _win()
	var pick: OptionButton = w.find_child("LfgGoal", true, false)
	var goals: Array = gc.state.lfg.get("goals", [])
	var at := 0
	for i in goals.size():
		if str(goals[i]["id"]) == "boss:orc_chief":
			at = i
	pick.select(at)
	var note: LineEdit = w.find_child("LfgNote", true, false)
	note.text = "Chefe orc hoje, falta cura"
	await _click(w.find_child("LfgPost", true, false))
	check("listing posted", await wait(func(): return not gc.state.lfg.get("mine", {}).is_empty(), 6, "posted"))
	check("the goal is the Orc Chief", str(gc.state.lfg.get("mine", {}).get("goal", "")) == "boss:orc_chief")
	await frames(10)
	shot("01_anunciado")
	# Oren asks: his request shows on the board
	check("a request arrives", await wait(func(): return gc.state.lfg.get("asks", []).size() > 0, 60, "request"))
	await frames(10)
	shot("02_pedido")
	var acc: Control = _win().find_child("LfgAccept_Oren", true, false)
	check("Accept button for Oren", acc != null)
	if acc:
		await _click(acc)
	check("Oren is in the party", await wait(func(): return _in_party_with("Oren"), 8, "party"))
	await sleep(2.0)
	shot("03_grupo")
	await sleep(8.0)                       # Oren finishes his checks

func asker() -> void:
	if not await _open_board():
		return
	check("Ilsa's listing on the board", await wait(func():
		if gc.state.lfg.get("listings", []).any(func(l): return str(l.get("name", "")) == "Ilsa"):
			return true
		return false, 60, "listing"))
	await frames(10)
	shot("01_quadro")
	var ask: Control = _win().find_child("LfgAsk_Ilsa", true, false)
	check("Ask to join button", ask != null)
	if ask:
		await _click(ask)
	check("in Ilsa's party", await wait(func(): return _in_party_with("Ilsa"), 60, "joined"))
	gc.send({"t": Proto.C_LFG, "op": "get"})
	check("the board shows 2 members", await wait(func(): return gc.state.lfg.get("listings", []).any(func(l): return str(l.get("name", "")) == "Ilsa" and int(l.get("members", 0)) == 2), 10, "members 2"))
	await frames(10)
	shot("02_no_grupo")
