extends "res://tests/e2e/cosmetic_e2e.gd"
## The Mossy Cave redrawn and the two floors under it (world plan item 2, round A25): views of
## each floor, and the stair in the Mossy Cave, when used, really taking a player down to the Depths.
##   .\tools\e2e_run.ps1 -Data e2e_deep -Fresh -Runs "cavernas=dev:pw123456:Bram" -Script "res://tests/e2e/deep_caves_e2e.gd"

const SPOTS := [["mossy_cave", 9, 22, "01_b1_entrada"], ["mossy_cave", 52, 12, "02_b1_salao_ne_escada"],
	["mossy_depths", 10, 31, "03_b2_chegada"], ["mossy_depths", 48, 13, "04_b2_salao_norte"],
	["mossy_depths", 48, 22, "05_b2_beira_do_abismo"], ["mossy_depths", 76, 41, "06_b2_salao_sudeste"],
	["mossy_depths", 88, 9, "07_b2_bolsao_solo"], ["crystal_hollow", 11, 22, "08_b3_chegada"],
	["crystal_hollow", 32, 21, "09_b3_grande_salao"]]

func run() -> void:
	await gm("/level 60")
	await gm("/hide")
	for s in SPOTS:
		var ok := await travel(int(s[1]), int(s[2]), str(s[0]))
		check("travel %s %s" % [s[0], s[3]], ok)
		await sleep(1.2)
		shot(str(s[3]))
	# the stair down: from beside it in the Mossy Cave, one step onto it
	check("back beside the stair", await travel(57, 14, "mossy_cave"))
	await sleep(0.8)
	var stair_id := 0                      # stairs are dungeon objects: used, like the peat stairs (D-084)
	for id in gc.state.entities:
		var e: Dictionary = gc.state.entities[id]
		if str(e.get("k", "")) == "o" and int(e.get("x", -1)) == 58 and int(e.get("y", -1)) == 14:
			stair_id = int(id)
	check("the stair is there", stair_id != 0)
	gc.send({"t": Proto.C_OBJECT_USE, "obj": stair_id})
	var down := await wait(func(): return gc.state.map_id == "mossy_depths", 8, "the stair takes us down")
	check("the stair leads to the Mossy Depths", down, gc.state.map_id)
	await sleep(1.0)
	shot("10_desceu_pela_escada")
