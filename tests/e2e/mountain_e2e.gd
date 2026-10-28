extends "res://tests/e2e/cosmetic_e2e.gd"
## The Split Ridge, the first mountain (world plan item 4, round A27): views of the foot, the
## slopes, the orc outpost on the plateau and the two summits, and the trail marker in the
## Bramble Hills, stepped on, taking a player up to the mountain.
##   .\tools\e2e_run.ps1 -Data e2e_ridge -Fresh -Runs "serra=dev:pw123456:Bram" -Script "res://tests/e2e/mountain_e2e.gd"

const SPOTS := [["bramble_hills", 9, 6, "01_bramble_entrada"], ["split_ridge", 14, 56, "02_sopé"],
	["split_ridge", 22, 44, "03_encosta_solo"], ["split_ridge", 41, 43, "04_primeira_rampa"],
	["split_ridge", 30, 31, "05_platô_acampamento_so"], ["split_ridge", 48, 28, "06_platô_centro"],
	["split_ridge", 48, 12, "07_acampamento_norte"], ["split_ridge", 34, 16, "08_cume_oeste"],
	["split_ridge", 62, 17, "09_cume_leste"], ["split_ridge", 80, 40, "10_encosta_leste"]]

func run() -> void:
	await gm("/level 60")
	await gm("/hide")
	for s in SPOTS:
		var ok := await travel(int(s[1]), int(s[2]), str(s[0]))
		check("travel %s %s" % [s[0], s[3]], ok)
		await sleep(1.2)
		shot(str(s[3]))
	# the teleport at the Bramble's north-west corner: one step onto it
	check("beside the trail up", await travel(8, 3, "bramble_hills"))
	await sleep(0.8)
	gc.send({"t": Proto.C_WALK_TO, "x": 8, "y": 2, "r": 0})
	var up := await wait(func(): return gc.state.map_id == "split_ridge", 8, "the trail takes us up")
	check("the Bramble trail leads to the Split Ridge", up, gc.state.map_id)
	await sleep(1.0)
	shot("11_subiu_a_serra")
