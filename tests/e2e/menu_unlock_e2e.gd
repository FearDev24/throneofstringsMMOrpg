extends E2EDriver
## The newcomer's menu (launch review suggestion 5) in the real client: a new character sees
## only the first buttons; skipping the tutorial brings the next ones with a glow and a notice.
##   .\tools\e2e_run.ps1 -Data e2e_menu -Fresh -Runs "novo=menunovo1:pw123456:Ysolde" `
##     -Script "res://tests/e2e/menu_unlock_e2e.gd" -Extra "--register"

## The menu buttons shown: the side grid on PC; on the phone, the entries of the Menu window
## (opened again, so it lists what the character has now).
func _visible_ids() -> Array:
	var out: Array = []
	if gc.hud.menu_grid != null:
		for b in gc.hud.menu_grid.get_children():
			if b.visible and str(b.get_meta("window", "")) != "":
				out.append(str(b.get_meta("window", "")))
		return out
	if gc.hud.windows.has("menu"):
		gc.hud.close_window(gc.hud.windows["menu"])
	gc.hud.open_window("menu")
	for c in gc.hud.windows["menu"].find_children("*", "Button", true, false):
		var id := str(Windows.MenuWindow.ICON_IDS.get(str(c.text), ""))
		if id != "" and not id.begins_with("@"):
			out.append(id)
	return out

func run() -> void:
	var first := _visible_ids()
	say("menu at level 1: %s" % [first])
	if gc.hud.menu_grid != null:
		check("a new character sees 10 menu buttons", first.size() == 10 and first.has("party"), str(first))
	else:
		check("the phone menu lists the first entries only", first.has("inventory") and first.has("party") and not first.has("daily"), str(first))
	check("Feras is there for the tutorial's step 8", first.has("bestiary"))
	check("Ficha, Caça and Guilda wait", not first.has("character") and not first.has("analyzer") and not first.has("guild"))
	# a new character first sees the arrival scene: wait until it is over, as a player would
	await wait(func(): return gc.find_children("*", "ArrivalScene", true, false).is_empty(), 40, "arrival scene over")
	await frames(20)
	await shot("01_menu_novato")
	if gc.hud.pc:
		var inv: GameWindow = gc.hud.windows.get("inventory")
		var bag: GameWindow = gc.hud.windows.get("backpack")
		check("the paperdoll starts folded for a newcomer", inv != null and inv.is_collapsed())
		var vh: float = gc.get_viewport().get_visible_rect().size.y
		check("the backpack's title and slots are on screen", bag != null and bag.get_global_rect().position.y + 60.0 < vh,
			"%s of %s" % [bag.get_global_rect() if bag else "-", vh])
		check("Equip opens the folded paperdoll", await press("Equip") and not inv.is_collapsed())
		await frames(10)
		await shot("01c_equipar_aberto")
	var mark := notices.size()
	# Skip asks once more ("Sure?") before it tells the server
	check("the tutorial can be skipped", await press("Skip") and await press("Sure?"))
	var note := await wait_notice(mark, "menu", 8.0)
	check("a notice names what is new", note != "", note)
	await frames(10)
	await shot("02_menu_liberado")
	var after := _visible_ids()
	say("menu after the tutorial: %s" % [after])
	check("the after-tutorial buttons appear", after.has("character") and after.has("analyzer") and after.has("friends") and after.has("daily"), str(after))
	check("guild, bosses, pass and pets still wait for their levels", not after.has("guild") and not after.has("bosstiary") and not after.has("pass") and not after.has("pets"), str(after))
