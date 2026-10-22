extends E2EDriver
## The character screens (second minute of every player): the list with the chosen hero, and
## the creation side with each vocation's card. Captures only; the runner logs in without a
## character name, so the client stops on the character list.
##   .\tools\e2e_run.ps1 -Data e2e_chars -Fresh -Runs "personagens=dev:pw123456" -Script "res://tests/e2e/char_screen_e2e.gd"

func _main() -> void:
	if not await wait(func(): return gc.screen is Screens.CharacterScreen, 30, "character screen"):
		finish(); return
	await frames(30)
	await run()
	finish()

func run() -> void:
	var cs = gc.screen
	await shot("01_lista")
	for v in ["warrior", "mage", "archer", "cleric"]:
		if cs.voc_btns.has(v):
			(cs.voc_btns[v] as BaseButton).pressed.emit()
			await frames(15)
			await shot("02_criar_%s" % v)
	check("four vocations to pick", cs.voc_btns.size() >= 4, str(cs.voc_btns.keys()))
