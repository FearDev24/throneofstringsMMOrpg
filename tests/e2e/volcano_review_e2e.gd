extends "res://tests/e2e/cosmetic_e2e.gd"
## The volcano's art review (D-121), before it goes live: close views of every join the maps
## make (cliff fronts, ledges, ramps, ash against crust, crust against obsidian, the crater and
## its mouth, cave walls against the floor, the stair, lava pools and the lake of fire), the
## lava animation (two shots a moment apart must differ) and the lights in the caves.
##   .\tools\e2e_run.ps1 -Data e2e_vreview -Fresh -Runs "revisao=dev:pw123456:Bram" -Script "res://tests/e2e/volcano_review_e2e.gd"

const SPOTS := [
	["ashfall_peaks", 48, 58, "a01_chegada_cinza"],
	["ashfall_peaks", 30, 52, "a02_penhasco_sul_e_sombra"],
	["ashfall_peaks", 36, 50, "a03_rampa_sudoeste"],
	["ashfall_peaks", 11, 33, "a04_borda_oeste_cinza_crosta"],
	["ashfall_peaks", 24, 34, "a05_trilha_na_crosta"],
	["ashfall_peaks", 25, 24, "a06_beira_do_plato"],
	["ashfall_peaks", 56, 33, "a07_acampamento_obsidiana"],
	["ashfall_peaks", 70, 36, "a08_rampa_leste"],
	["ashfall_peaks", 48, 14, "a09_cratera_e_boca"],
	["ashfall_peaks", 85, 24, "a10_borda_leste_lava"],
	["magma_caverns", 32, 6, "c01_entrada_paredes"],
	["magma_caverns", 14, 15, "c02_salao_oeste"],
	["magma_caverns", 28, 22, "c03_lava_no_salao"],
	["magma_caverns", 32, 38, "c04_escada_e_placa"],
	["magma_depths", 40, 7, "d01_chegada"],
	["magma_depths", 26, 24, "d02_margem_do_lago"],
	["magma_depths", 60, 46, "d03_salao_sudeste"],
	["magma_depths", 72, 30, "d04_portao"]]

func _img() -> Image:
	await RenderingServer.frame_post_draw
	return gc.get_viewport().get_texture().get_image()

func run() -> void:
	await gm("/level 60")
	for s in SPOTS:
		check("travel %s" % s[3], await travel(int(s[1]), int(s[2]), str(s[0])))
		await sleep(1.4)
		shot(str(s[3]))
	# the lava moves: two shots of the lake of fire a moment apart differ
	await travel(40, 19, "magma_depths")
	await sleep(1.2)
	var a: Image = await _img()
	await sleep(0.35)
	var b: Image = await _img()
	var diff := 0
	for y in range(0, a.get_height(), 3):
		for x in range(0, a.get_width(), 3):
			if a.get_pixel(x, y) != b.get_pixel(x, y):
				diff += 1
	say("pixels changed between the two lake shots: %d" % diff)
	check("the lava is animated", diff > 50, str(diff))
	shot("d05_lago_animado")
	# the caves are lit by their lava: the lights are there
	var lava_lights := 0
	for dl in gc.world._decor_lights:
		if (dl[0] as PointLight2D).color.g < 0.6:
			lava_lights += 1
	check("the lake of fire lights the cave", lava_lights > 5, str(lava_lights))
