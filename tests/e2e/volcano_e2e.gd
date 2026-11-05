extends "res://tests/e2e/cosmetic_e2e.gd"
## The Ashfall Peaks (D-119, the region for levels 35-60, its first part): the way up from the
## High Mesas' north edge, views of the ash at the foot, the lava crust, the obsidian plateau's
## camps and the crater, the new monsters up close, and a fight with an ash hound.
##   .\tools\e2e_run.ps1 -Data e2e_volcano -Fresh -Runs "vulcao=dev:pw123456:Bram" -Script "res://tests/e2e/volcano_e2e.gd"

const SPOTS := [["ashfall_peaks", 48, 57, "02_chegada"], ["ashfall_peaks", 24, 48, "03_cinza_caes"],
	["ashfall_peaks", 34, 47, "04_rampa_oeste"], ["ashfall_peaks", 26, 40, "05_crosta_diabretes"],
	["ashfall_peaks", 30, 27, "06_plato_acampamento"], ["ashfall_peaks", 48, 30, "07_plato_centro"],
	["ashfall_peaks", 46, 18, "08_cratera"], ["ashfall_peaks", 70, 40, "09_crosta_leste"], ["ashfall_peaks", 48, 43, "11_lava_crosta"]]

func _near(def_id: String, within := 10) -> bool:
	return not nearest_monster(def_id, within).is_empty()

func run() -> void:
	await gm("/level 45")
	# the way in: the High Mesas' north edge
	check("beside the way north", await travel(40, 3, "high_mesas"))
	await sleep(1.0)
	shot("01_mesas_saida_norte")
	gc.send({"t": Proto.C_WALK_TO, "x": 40, "y": 1, "r": 0})
	var up := await wait(func(): return gc.state.map_id == "ashfall_peaks", 10, "up to the Ashfall Peaks")
	check("the High Mesas lead to the Ashfall Peaks", up, gc.state.map_id)
	await sleep(1.5)
	for s in SPOTS:
		var ok := await travel(int(s[1]), int(s[2]), str(s[0]))
		check("travel %s" % s[3], ok)
		await sleep(1.5)
		shot(str(s[3]))
		if str(s[3]) == "03_cinza_caes":
			check("ash hounds on the ash", _near("ash_hound", 12))
		elif str(s[3]) == "05_crosta_diabretes":
			check("cinder imps on the crust", _near("cinder_imp", 12))
		elif str(s[3]) == "08_cratera":
			check("basalt golems in the crater", _near("basalt_golem", 12))
	# a fight: an ash hound, shown, then beaten (it leaves its corpse)
	await travel(24, 48, "ashfall_peaks")
	await sleep(1.0)
	var killed = await kill("ash_hound", 14)
	check("an ash hound can be killed", killed != null, str(killed))
	await sleep(0.8)
	shot("10_cao_derrotado")
