extends E2EDriver
## D-116 in the real PC client, after the launch reset ran on a copy of the test data (the
## scratchpad's reset_e2e.ps1 seeds Bram with the beta pass, runs --beta-reset, then this):
##   - the account's characters are gone, the login works, the free Spools went and the paid
##     ones stayed;
##   - a new character finds the Mail in the menu, with the pet chosen in the beta and the wings
##     still to choose; claims both; they are bound (no tokens in the bag);
##   - a second claim gives nothing; the beta pass is closed;
##   - another new character of the account has the pet and the wings too.
##   .\tools\e2e_run.ps1 -Data e2e_reset -Runs "correio=dev:pw123456" -Script "res://tests/e2e/mail_e2e.gd"

const FIRST := "Fio Correio"
const SECOND := "Fio Segundo"

func _main() -> void:
	if not await wait(func(): return gc.screen is Screens.CharacterScreen, 30, "character screen"):
		finish(); return
	await frames(30)
	await run()
	finish()

func _type(e: LineEdit, t: String) -> void:
	e.text = t
	e.text_changed.emit(t)

func _click(c: Control) -> void:
	var at: Vector2 = c.get_viewport().get_screen_transform() * (c.get_global_transform_with_canvas() * (c.size / 2.0))
	gc._dev_mouse(at, true)
	await frames(2)
	gc._dev_mouse(at, false)
	await frames(8)

func _has(n: String) -> bool:
	return gc.state.characters.any(func(c): return str(c["name"]) == n)

func _create_and_enter(n: String) -> bool:
	var cs = gc.screen
	_type(cs.name_edit, n)
	await _click(cs.create_btn)
	if not await wait(func(): return _has(n), 8, "created " + n):
		return false
	gc.enter_world(n)
	return await wait(func(): return gc.state.in_game, 15, "enter " + n)

func _mail_window():
	return gc.hud.windows.get("mail")

func _messages() -> Array:
	return gc.state.mail.get("messages", [])

func _owns_pet(id: String) -> bool:
	return gc.state.pets.get("owned", []).has(id)

func _owns_cosmetic(id: String) -> bool:
	return gc.state.cosmetics.get("owned", []).has(id)

func run() -> void:
	shot("01_lista_vazia")
	check("the beta characters are gone", gc.state.characters.is_empty(), str(gc.state.characters))
	check("paid Spools stay, free ones go (900 with 300 bought -> 300)", gc.state.account_spools == 300, str(gc.state.account_spools))
	if not await _create_and_enter(FIRST):
		return
	check("the Mail arrives at login", await wait(func(): return _messages().size() == 2, 10, "mail at login"))
	# a new character first sees the arrival scene: wait until it is over, as a player would
	await wait(func(): return gc.find_children("*", "ArrivalScene", true, false).is_empty(), 40, "arrival scene over")
	await sleep(1.0)
	var btn: Control = gc.hud.menu_grid.find_child("Menu_mail", true, false) if gc.hud.menu_grid else null
	check("Mail button in the menu", btn != null and btn.visible)
	if btn:
		await frames(10)
		await _click(btn)
	check("Mail window open", await wait(func(): return _mail_window() != null, 5, "mail window"))
	if _mail_window() == null:
		return
	await frames(10)
	shot("02_correio")
	check("no pet before claiming", not _owns_pet("beta_spark_hound"))
	# the pet chosen in the beta: claim as it is
	var w = _mail_window()
	var pet_box: Control = w.find_child("Mail_beta1_bram_pet", true, false)
	check("the pet's message", pet_box != null)
	if pet_box:
		await _click(pet_box.find_child("MailClaim", true, false))
	check("pet claimed", await wait(func(): return _owns_pet("beta_spark_hound"), 8, "pet"))
	# the wings: choose, then claim
	w = _mail_window()
	var wings_box: Control = w.find_child("Mail_beta1_bram_wings", true, false)
	check("the wings' message", wings_box != null)
	if wings_box:
		await _click(wings_box.find_child("MailPick_angel", true, false))
		await frames(6)
		w = _mail_window()
		wings_box = w.find_child("Mail_beta1_bram_wings", true, false)
		shot("03_asas_escolhidas")
		await frames(10)                     # the window rebuilt itself after the pick
		await _click(_mail_window().find_child("Mail_beta1_bram_wings", true, false).find_child("MailClaim", true, false))
	check("wings claimed", await wait(func(): return _owns_cosmetic("pass_wings_angel"), 8, "wings"))
	await frames(10)
	shot("04_resgatado")
	check("both claimed", _messages().all(func(m): return int(m.get("claimed_at", 0)) > 0))
	check("nothing to trade: no token in the bag", not gc.state.inv.get("items", []).any(func(st): return str(st.get("id", "")).contains("token")))
	# a second claim (a reconnection, a forged message) gives nothing more
	gc.send({"t": Proto.C_MAIL_CLAIM, "id": "beta1:bram:wings", "choice": "demon"})
	await sleep(1.5)
	check("a second claim gives nothing", not _owns_cosmetic("pass_wings_demon"))
	# the beta pass is closed
	gc.hud.open_window("pass")
	check("pass closed", await wait(func(): return bool(gc.state.battle_pass.get("retired", false)), 6, "pass retired"))
	await frames(10)
	shot("05_passe_encerrado")
	# another character of the account
	gc.send({"t": Proto.C_LOGOUT})
	check("back on the list", await wait(func(): return gc.screen is Screens.CharacterScreen and not gc.state.in_game, 15, "logout"))
	await frames(20)
	if not await _create_and_enter(SECOND):
		return
	check("the second character has the pet", await wait(func(): return _owns_pet("beta_spark_hound"), 8, "pet 2"))
	check("and the wings", _owns_cosmetic("pass_wings_angel"))
	gc.hud.open_window("mail")
	await wait(func(): return _mail_window() != null and _messages().size() == 2, 6, "mail 2")
	await frames(10)
	shot("06_segundo_personagem")
