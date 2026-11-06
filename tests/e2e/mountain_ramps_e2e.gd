extends "res://tests/e2e/cosmetic_e2e.gd"
## D-122 review: every ramp of the four mountains (where a trail runs on from one terrace to
## another without rock between: found from each map's heights and walkable cells), seen in the
## real client, so no light or dark line runs along a ramp.
##   .\tools\e2e_run.ps1 -Data e2e_ramps -Fresh -Runs "rampas=dev:pw123456:Bram" -Script "res://tests/e2e/mountain_ramps_e2e.gd"

const SPOTS := [
	["split_ridge", 24, 24],
	["split_ridge", 25, 13],
	["split_ridge", 30, 29],
	["split_ridge", 37, 8],
	["split_ridge", 38, 46],
	["split_ridge", 44, 44],
	["split_ridge", 47, 8],
	["split_ridge", 54, 30],
	["split_ridge", 55, 8],
	["split_ridge", 60, 8],
	["split_ridge", 65, 30],
	["split_ridge", 70, 12],
	["split_ridge", 79, 41],
	["split_ridge", 83, 40],
	["wyrm_spine", 30, 26],
	["wyrm_spine", 44, 43],
	["wyrm_spine", 46, 15],
	["wyrm_spine", 46, 16],
	["wyrm_spine", 49, 30],
	["wyrm_spine", 53, 10],
	["wyrm_spine", 53, 28],
	["wyrm_spine", 66, 24],
	["high_mesas", 16, 45],
	["high_mesas", 19, 19],
	["high_mesas", 20, 45],
	["high_mesas", 36, 29],
	["high_mesas", 39, 34],
	["high_mesas", 40, 34],
	["high_mesas", 53, 37],
	["high_mesas", 60, 45],
	["high_mesas", 61, 19],
	["ashfall_peaks", 19, 47],
	["ashfall_peaks", 20, 47],
	["ashfall_peaks", 20, 48],
	["ashfall_peaks", 23, 28],
	["ashfall_peaks", 37, 53],
	["ashfall_peaks", 45, 19],
	["ashfall_peaks", 48, 12],
	["ashfall_peaks", 59, 49],
	["ashfall_peaks", 60, 49],
	["ashfall_peaks", 72, 48],
	["ashfall_peaks", 74, 30]]

func run() -> void:
	await gm("/level 60")
	for s in SPOTS:
		var name := "%s_%d_%d" % [s[0], s[1], s[2]]
		check("travel " + name, await travel(int(s[1]), int(s[2]), str(s[0])))
		await sleep(1.0)
		shot(name)
