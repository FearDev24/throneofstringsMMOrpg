extends "res://tests/e2e/cosmetic_e2e.gd"
## The Greenwood after its relayout (art review 2026-10-22, item 11): the arrival, the road
## bending north, the pond, the silent hollow, the seam east of the river and the road to the
## cave, seen through the real client. Captures only; each travel must land on open ground.
##   .\tools\e2e_run.ps1 -Data e2e_gw -Fresh -Runs "floresta=dev:pw123456:Bram" -Script "res://tests/e2e/greenwood_e2e.gd"

const SPOTS := [[5, 31, "01_chegada"], [38, 29, "02_estrada_curva"], [24, 41, "03_lago"],
	[32, 11, "04_clareira_silenciosa"], [66, 37, "05_fenda"], [76, 33, "06_estrada_caverna"]]

func run() -> void:
	await gm("/level 60")
	await gm("/hide")
	for s in SPOTS:
		var ok := await travel(int(s[0]), int(s[1]), "greenwood")
		check("travel to %s" % s[2], ok)
		await sleep(1.2)
		shot(str(s[2]))
