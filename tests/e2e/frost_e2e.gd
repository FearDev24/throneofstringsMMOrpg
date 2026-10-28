extends "res://tests/e2e/cosmetic_e2e.gd"
## Frostfen's new hunts (world plan items 5 and 6, round A28): the Rimefall Grotto and Rimefall
## Deep under the snow, and the Wyrm's Spine east of the marsh. Views of each, the cave mouth in
## Frostfen and the trail off its east edge, both stepped on, and the grotto's stair, used.
##   .\tools\e2e_run.ps1 -Data e2e_frost -Fresh -Runs "gelo=dev:pw123456:Bram" -Script "res://tests/e2e/frost_e2e.gd"

const SPOTS := [["frostfen_reach", 50, 11, "01_frostfen_boca_da_gruta"], ["frostfen_reach", 66, 16, "02_frostfen_trilha_leste"],
	["rimefall_grotto", 32, 6, "03_gruta_chegada"], ["rimefall_grotto", 32, 21, "04_gruta_salao_meio"],
	["rimefall_grotto", 50, 34, "05_gruta_sudeste"], ["rimefall_deep", 40, 8, "06_funda_chegada"],
	["rimefall_deep", 22, 35, "07_funda_lago_oeste"], ["rimefall_deep", 68, 30, "08_funda_salao_leste"],
	["rimefall_deep", 73, 30, "09_funda_parede_de_gelo"], ["wyrm_spine", 12, 49, "10_espinha_sopé"],
	["wyrm_spine", 44, 38, "11_espinha_encosta"], ["wyrm_spine", 46, 25, "12_espinha_geleira"],
	["wyrm_spine", 52, 13, "13_espinha_crista"]]

func _use_object_at(x: int, y: int) -> bool:
	var oid := 0
	for id in gc.state.entities:
		var e: Dictionary = gc.state.entities[id]
		if str(e.get("k", "")) == "o" and int(e.get("x", -1)) == x and int(e.get("y", -1)) == y:
			oid = int(id)
	if oid == 0:
		return false
	gc.send({"t": Proto.C_OBJECT_USE, "obj": oid})
	return true

func run() -> void:
	await gm("/level 60")
	await gm("/hide")
	for s in SPOTS:
		var ok := await travel(int(s[1]), int(s[2]), str(s[0]))
		check("travel %s %s" % [s[0], s[3]], ok)
		await sleep(1.2)
		shot(str(s[3]))
	# the cave mouth in Frostfen: one step into the arch
	check("before the grotto", await travel(50, 9, "frostfen_reach"))
	await sleep(0.8)
	gc.send({"t": Proto.C_WALK_TO, "x": 50, "y": 8, "r": 0})
	check("the mouth leads into the Rimefall Grotto", await wait(func(): return gc.state.map_id == "rimefall_grotto", 8, "into the grotto"), gc.state.map_id)
	# the grotto's stair down
	check("beside the stair", await travel(32, 39, "rimefall_grotto"))
	await sleep(0.8)
	check("the stair is there", _use_object_at(32, 40))
	check("the stair leads to Rimefall Deep", await wait(func(): return gc.state.map_id == "rimefall_deep", 8, "down the stair"), gc.state.map_id)
	await sleep(1.0)
	shot("14_desceu_a_escada")
	# the trail off Frostfen's east edge
	check("beside the east trail", await travel(68, 15, "frostfen_reach"))
	await sleep(0.8)
	gc.send({"t": Proto.C_WALK_TO, "x": 69, "y": 15, "r": 0})
	check("the trail leads up the Wyrm's Spine", await wait(func(): return gc.state.map_id == "wyrm_spine", 8, "up the spine"), gc.state.map_id)
	await sleep(1.0)
	shot("15_subiu_a_espinha")
