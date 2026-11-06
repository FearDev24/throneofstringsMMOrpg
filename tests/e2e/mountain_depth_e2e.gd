extends "res://tests/e2e/cosmetic_e2e.gd"
## D-122: the mountains read as mountains. On every map with terraces (heights), a player on a
## terrace must be seen to stand above the ground below: views of each mountain at its edges,
## and the overlay that draws the depth is there.
##   .\tools\e2e_run.ps1 -Data e2e_depth -Fresh -Runs "altura=dev:pw123456:Bram" -Script "res://tests/e2e/mountain_depth_e2e.gd"

const SPOTS := [
	["ashfall_peaks", 24, 47, "a0_ponto_da_captura"], ["ashfall_peaks", 30, 51, "a0b_face_sul"],
	["ashfall_peaks", 22, 45, "a1_terraco_sobre_a_cinza"], ["ashfall_peaks", 30, 30, "a2_plato_sobre_a_crosta"],
	["ashfall_peaks", 74, 42, "a3_encosta_leste"], ["ashfall_peaks", 48, 16, "a4_cratera"],
	["split_ridge", 22, 44, "s1_encosta"], ["split_ridge", 31, 29, "s2_plato"], ["split_ridge", 34, 16, "s3_cume"],
	["wyrm_spine", 36, 40, "w1_encosta"], ["wyrm_spine", 46, 27, "w2_geleira"], ["wyrm_spine", 50, 12, "w3_espinha"],
	["high_mesas", 16, 39, "m1_mesa"], ["high_mesas", 40, 26, "m2_mesa_alta"]]

func run() -> void:
	await gm("/level 60")
	for s in SPOTS:
		check("travel %s" % s[3], await travel(int(s[1]), int(s[2]), str(s[0])))
		await sleep(1.4)
		var drawn: bool = gc.world.floor_fx.get_children().any(func(n): return str(n.name).contains("HeightShade") and not n.is_queued_for_deletion())
		check("%s: the depth overlay is drawn" % s[3], drawn)
		shot(str(s[3]))
