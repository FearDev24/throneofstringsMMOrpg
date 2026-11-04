extends E2EDriver
## D-112 in the real client: on the character list, create a character, then delete it with its
## name and the account password (a wrong password first). The runner logs in without a
## character name, so the client stops on the character list.
##   .\tools\e2e_run.ps1 -Data e2e_delchar -Fresh -Runs "apagar=dev:pw123456" -Script "res://tests/e2e/delete_char_e2e.gd"

const NAME := "Fio Solto"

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
	var before: int = gc.state.characters.size()
	cs.name_edit.text = NAME
	cs.name_edit.text_changed.emit(NAME)
	await _click(cs.create_btn)
	check("created", await wait(func(): return _has(NAME), 8, "created"))
	cs = gc.screen
	cs.selected = NAME
	cs.refresh()
	await frames(10)
	check("Delete shows for the chosen character", cs.del_btn.visible)
	await _click(cs.del_btn)
	check("the delete panel replaces Create", cs.del_box.visible and not cs.create_box.visible)
	check("confirm stays off without the name", cs.del_go.disabled)
	await shot("01_painel_excluir")
	_type(cs.del_name, NAME.to_lower())
	_type(cs.del_pw, "wrong-pass1")
	check("confirm on with the name and a password", not cs.del_go.disabled)
	await _click(cs.del_go)
	check("a wrong password is refused", await wait(func(): return cs.status.text != "", 8, "error"), cs.status.text)
	check("still there", _has(NAME))
	check("the password is not kept", cs.del_pw.text == "")
	await shot("02_senha_errada")
	_type(cs.del_pw, "pw123456")
	await _click(cs.del_go)
	check("deleted", await wait(func(): return not _has(NAME), 8, "deleted"))
	await frames(10)
	check("back to the list size", gc.state.characters.size() == before, str(gc.state.characters.size()))
	check("panel closed", not cs.del_box.visible and cs.create_box.visible)
	check("told in green", cs.status.text.contains(NAME), cs.status.text)
	await shot("03_excluido")

func _type(e: LineEdit, t: String) -> void:
	e.text = t
	e.text_changed.emit(t)

func _click(c: Control) -> void:
	var at: Vector2 = c.get_viewport().get_screen_transform() * (c.get_global_transform_with_canvas() * (c.size / 2.0))
	gc._dev_mouse(at, true)
	await frames(2)
	gc._dev_mouse(at, false)
	await frames(8)
