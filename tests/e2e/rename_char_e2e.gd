extends E2EDriver
## D-113 in the real PC client: a character gets Spools in the game (GM /spools), goes back to
## the character list, and changes its name there (a taken name first, then a free one).
##   .\tools\e2e_run.ps1 -Data e2e_rename -Fresh -Runs "renomear=dev:pw123456" -Script "res://tests/e2e/rename_char_e2e.gd"

const OLD := "Troca Fio"
const NEW := "Fio Novo"

func _main() -> void:
	if not await wait(func(): return gc.screen is Screens.CharacterScreen, 30, "character screen"):
		finish(); return
	await frames(30)
	await run()
	finish()

func _has(n: String) -> bool:
	return gc.state.characters.any(func(c): return str(c["name"]) == n)

func run() -> void:
	var cs = gc.screen
	_type(cs.name_edit, OLD)
	await _click(cs.create_btn)
	check("created", await wait(func(): return _has(OLD), 8, "created"))
	# Spools in the game, then back to the list
	gc.enter_world(OLD)
	check("in game", await wait(func(): return gc.state.in_game, 15, "enter"))
	await sleep(1.0)
	await gm("/spools 600")
	gc.send({"t": Proto.C_LOGOUT})
	check("back on the list", await wait(func(): return gc.screen is Screens.CharacterScreen and not gc.state.in_game, 15, "logout"))
	await frames(20)
	check("the list knows the new balance", gc.state.account_spools >= 600, str(gc.state.account_spools))
	cs = gc.screen
	cs.selected = OLD
	cs.refresh()
	await frames(10)
	check("Change name shows on PC", cs.ren_btn.visible)
	await _click(cs.ren_btn)
	check("the panel replaces Create", cs.ren_box.visible and not cs.create_box.visible)
	check("off until a name is typed", cs.ren_go.disabled)
	await shot("01_trocar_nome")
	_type(cs.ren_name, "Bram")                       # the dev account's own character
	await frames(4)
	await _click(cs.ren_go)
	check("a taken name is refused", await wait(func(): return cs.status.text != "", 8, "error"), cs.status.text)
	check("not renamed", _has(OLD))
	await shot("02_nome_ocupado")
	_type(cs.ren_name, NEW.to_lower())
	check("the hint shows the final name", cs.ren_hint.text.contains(NEW), cs.ren_hint.text)
	var before: int = gc.state.account_spools
	await _click(cs.ren_go)
	check("renamed", await wait(func(): return _has(NEW) and not _has(OLD), 8, "renamed"))
	await frames(10)
	check("panel closed", not cs.ren_box.visible and cs.create_box.visible)
	check("told in green", cs.status.text.contains(NEW), cs.status.text)
	check("the new name is chosen", cs.selected == NEW)
	check("paid the price", gc.state.account_spools == before - gc.state.rename_price, "%d -> %d" % [before, gc.state.account_spools])
	await shot("03_renomeado")
	gc.enter_world(NEW)
	check("plays under the new name", await wait(func(): return gc.state.in_game and str(gc.state.me.get("name", "")) == NEW, 15, "enter"))
	await sleep(1.0)
	await shot("04_no_jogo")

func _type(e: LineEdit, t: String) -> void:
	e.text = t
	e.text_changed.emit(t)

func _click(c: Control) -> void:
	var at: Vector2 = c.get_viewport().get_screen_transform() * (c.get_global_transform_with_canvas() * (c.size / 2.0))
	gc._dev_mouse(at, true)
	await frames(2)
	gc._dev_mouse(at, false)
	await frames(8)
