extends "res://tests/e2e/cosmetic_e2e.gd"
## Clean frames of the underground maps (client started with --cinematic: no HUD), for the art
## review's item 17 (caves after Art Pass 3.1) and the light check of round A4. Only the game's
## own pixels; nothing here changes the game.

const SCENES := [["mossy_cave", 12, 22, "caverna_musgo"], ["ashen_dungeon", 10, 8, "masmorra_cinzas"],
	["hollowmere_sewers", 9, 6, "esgoto"]]

func run() -> void:
	await gm("/level 60")
	await gm("/hide")
	for s in SCENES:
		var ok := await travel(int(s[1]), int(s[2]), str(s[0]))
		check("travel " + str(s[0]), ok)
		await sleep(1.5)
		shot("cena_" + str(s[3]))
