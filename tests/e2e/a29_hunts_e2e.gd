extends "res://tests/e2e/cosmetic_e2e.gd"
## The last hunts of the world plan (items 3, 7 and 8, round A29): the Goblin Warren east of the
## Bramble Hills (two floors, the warchief at the bottom), the Sand Burrows under the Sunscar (two
## floors, the second running into the top of the Frayed Ruins) and the High Mesas north of the
## Sunscar. Views of each; every way in stepped on, every stair used.
##   .\tools\e2e_run.ps1 -Data e2e_a29 -Fresh -Runs "cacadas=dev:pw123456:Bram" -Script "res://tests/e2e/a29_hunts_e2e.gd"

const SPOTS := [["bramble_hills", 88, 41, "01_bramble_boca_da_toca"], ["goblin_warren", 32, 36, "02_toca_chegada"],
	["goblin_warren", 32, 22, "03_toca_salao_meio"], ["goblin_warren", 50, 13, "04_toca_nordeste"],
	["goblin_warren_deep", 32, 13, "05_fundo_salao_do_chefe"], ["goblin_warren_deep", 13, 32, "06_fundo_sudoeste"],
	["sunscar_wastes", 10, 19, "07_sunscar_boca_de_arenito"], ["sunscar_wastes", 53, 6, "08_sunscar_escada_talhada"],
	["sand_burrows", 32, 8, "09_tocas_chegada"], ["sand_burrows", 32, 21, "10_tocas_meio"],
	["frayed_approach", 58, 10, "11_aproximacao_chegada"], ["frayed_approach", 50, 30, "12_aproximacao_queda"],
	["frayed_approach", 14, 26, "13_aproximacao_ala_das_ruinas"], ["high_mesas", 40, 48, "14_mesas_sope"],
	["high_mesas", 40, 26, "15_mesas_topo_da_grande"], ["high_mesas", 16, 15, "16_mesas_noroeste"]]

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

func _step_into(map_from: String, before: Vector2i, gate: Vector2i, map_to: String, label: String) -> void:
	check("beside %s" % label, await travel(before.x, before.y, map_from))
	await sleep(0.8)
	gc.send({"t": Proto.C_WALK_TO, "x": gate.x, "y": gate.y, "r": 0})
	check("%s leads to %s" % [label, map_to], await wait(func(): return gc.state.map_id == map_to, 8, label), gc.state.map_id)

func _stair(map_from: String, before: Vector2i, stair: Vector2i, map_to: String, label: String) -> void:
	check("beside %s" % label, await travel(before.x, before.y, map_from))
	await sleep(0.8)
	check("%s is there" % label, _use_object_at(stair.x, stair.y))
	check("%s leads to %s" % [label, map_to], await wait(func(): return gc.state.map_id == map_to, 8, label), gc.state.map_id)

func run() -> void:
	await gm("/level 60")
	await gm("/hide")
	for s in SPOTS:
		var ok := await travel(int(s[1]), int(s[2]), str(s[0]))
		check("travel %s %s" % [s[0], s[3]], ok)
		await sleep(1.2)
		shot(str(s[3]))
	await _step_into("bramble_hills", Vector2i(88, 39), Vector2i(88, 38), "goblin_warren", "the warren's mouth")
	await _stair("goblin_warren", Vector2i(32, 5), Vector2i(32, 4), "goblin_warren_deep", "the warren's stair down")
	await sleep(1.0)
	shot("17_desceu_ao_fundo_da_toca")
	await _step_into("sunscar_wastes", Vector2i(10, 17), Vector2i(10, 16), "sand_burrows", "the sandstone mouth")
	await _stair("sand_burrows", Vector2i(32, 39), Vector2i(32, 40), "frayed_approach", "the burrows' stair down")
	await _stair("frayed_approach", Vector2i(9, 8), Vector2i(8, 7), "frayed_ruins", "the stair into the ruins")
	await sleep(1.0)
	shot("18_chegou_nas_frayed_ruins")
	await _stair("frayed_ruins", Vector2i(7, 4), Vector2i(7, 3), "frayed_approach", "the ruins' stair up")
	await _step_into("sunscar_wastes", Vector2i(53, 3), Vector2i(53, 2), "high_mesas", "the cut stair")
	await sleep(1.0)
	shot("19_subiu_as_mesas")
