extends "res://tests/e2e/cosmetic_e2e.gd"
## The floors under the town's sewer (world plan item 1, round A26): the Old Galleries (brick
## galleries, the crypt wing, the east fallen into cave) and the Drowned Cistern (five halls round
## the water). Views of each, and the stair in the sewer, when used, taking a player down.
##   .\tools\e2e_run.ps1 -Data e2e_sewer -Fresh -Runs "esgoto=dev:pw123456:Bram" -Script "res://tests/e2e/sewer_floors_e2e.gd"

const SPOTS := [["hollowmere_sewers", 37, 21, "01_esgoto_escada"], ["old_galleries", 57, 22, "02_galerias_chegada"],
	["old_galleries", 31, 22, "03_galerias_meio"], ["old_galleries", 11, 13, "04_galerias_cripta"],
	["old_galleries", 50, 11, "05_galerias_caverna_leste"], ["drowned_cistern", 10, 41, "06_cisterna_chegada"],
	["drowned_cistern", 36, 9, "07_cisterna_salao_norte"], ["drowned_cistern", 20, 24, "08_cisterna_beira_dagua"],
	["drowned_cistern", 60, 37, "09_cisterna_sudeste"]]

func run() -> void:
	await gm("/level 60")
	await gm("/hide")
	for s in SPOTS:
		var ok := await travel(int(s[1]), int(s[2]), str(s[0]))
		check("travel %s %s" % [s[0], s[3]], ok)
		await sleep(1.2)
		shot(str(s[3]))
	# the stair in the sewer is a dungeon object: used, it takes us to the Old Galleries
	check("beside the sewer stair", await travel(39, 21, "hollowmere_sewers"))
	await sleep(0.8)
	var stair_id := 0
	for id in gc.state.entities:
		var e: Dictionary = gc.state.entities[id]
		if str(e.get("k", "")) == "o" and int(e.get("x", -1)) == 40 and int(e.get("y", -1)) == 21:
			stair_id = int(id)
	check("the stair is there", stair_id != 0)
	gc.send({"t": Proto.C_OBJECT_USE, "obj": stair_id})
	var down := await wait(func(): return gc.state.map_id == "old_galleries", 8, "the stair takes us down")
	check("the sewer stair leads to the Old Galleries", down, gc.state.map_id)
	await sleep(1.0)
	shot("10_desceu_do_esgoto")
