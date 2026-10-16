extends "res://tests/e2e/cosmetic_e2e.gd"
## Clean world frames (client started with --cinematic: no HUD) used as the world area of the
## interface proposals (docs/STRINGS_TIBIA_IMPLEMENTATION_ROADMAP.md, tools/art/ui_proposals.py).
## Only the game's own pixels; nothing here changes the game.

const SCENES := [["town", 40, 33, "cidade"], ["mirefen_verge", 30, 30, "pantano"], ["greenwood", 30, 30, "floresta"], ["orc_fortress", 30, 40, "fortaleza"]]

func run() -> void:
	await gm("/level 60")
	await gm("/hide")
	for s in SCENES:
		var ok := await travel(int(s[1]), int(s[2]), str(s[0]))
		check("travel " + str(s[0]), ok)
		await sleep(1.5)
		shot("cena_" + str(s[3]))
