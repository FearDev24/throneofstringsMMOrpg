extends "res://tests/e2e/cosmetic_e2e.gd"
## The Magma Caverns (D-120, the Ashfall Peaks part 2, levels 45-55): the basalt mouth in the
## crater taking a player down, the first floor's loop of halls, the stair down, the ring of
## halls round the lake of fire, the sealed forge gate, the new monsters, and a fight.
##   .\tools\e2e_run.ps1 -Data e2e_magma -Fresh -Runs "magma=dev:pw123456:Bram" -Script "res://tests/e2e/magma_e2e.gd"

const SPOTS := [["magma_caverns", 32, 7, "03_entrada"], ["magma_caverns", 14, 16, "04_salamandras_oeste"],
	["magma_caverns", 30, 24, "05_salao_lava"], ["magma_caverns", 50, 16, "06_diabretes_leste"],
	["magma_depths", 40, 8, "08_profundezas_chegada"], ["magma_depths", 18, 13, "09_sentinelas"],
	["magma_depths", 40, 22, "10_lago_de_fogo"], ["magma_depths", 72, 30, "11_portao_selado"]]

func _near(def_id: String, within := 10) -> bool:
	return not nearest_monster(def_id, within).is_empty()

func run() -> void:
	await gm("/level 55")
	check("in the crater", await travel(48, 14, "ashfall_peaks"))
	await sleep(1.2)
	shot("01_boca_na_cratera")
	gc.send({"t": Proto.C_WALK_TO, "x": 48, "y": 12, "r": 0})
	var down := await wait(func(): return gc.state.map_id == "magma_caverns", 10, "down into the caverns")
	check("the basalt mouth leads to the Magma Caverns", down, gc.state.map_id)
	await sleep(1.5)
	shot("02_desceu")
	for s in SPOTS:
		check("travel %s" % s[3], await travel(int(s[1]), int(s[2]), str(s[0])))
		await sleep(1.5)
		shot(str(s[3]))
		match str(s[3]):
			"04_salamandras_oeste": check("magma salamanders", _near("magma_salamander", 12))
			"09_sentinelas": check("obsidian sentinels", _near("obsidian_sentinel", 12))
	# the stair down from the first floor, walked
	check("beside the stair down", await travel(32, 39, "magma_caverns"))
	await sleep(0.8)
	shot("07_escada")
	var stair_id := 0                      # stairs are dungeon objects: used, not stepped on
	for id in gc.state.entities:
		var e: Dictionary = gc.state.entities[id]
		if str(e.get("k", "")) == "o" and int(e.get("x", -1)) == 32 and int(e.get("y", -1)) == 40:
			stair_id = int(id)
	check("the stair is there", stair_id != 0)
	gc.send({"t": Proto.C_OBJECT_USE, "obj": stair_id})
	check("the stair leads to the Magma Depths", await wait(func(): return gc.state.map_id == "magma_depths", 10, "stair"), gc.state.map_id)
	# a fight: a magma salamander
	await travel(14, 16, "magma_caverns")
	await sleep(1.0)
	var killed = await kill("magma_salamander", 14)
	check("a magma salamander can be killed", killed != null, str(killed))
	await sleep(0.8)
	shot("12_salamandra_derrotada")
