extends "res://tests/e2e/cosmetic_e2e.gd"
## Mountain ramps read as ramps (owner's screenshot 2026-11-06, the Ashfall crater trail): steps
## cut where the trail climbs a cliff on the Ashfall Peaks, the Split Ridge and the Wyrm Spine
## (tools/art/ramp_steps.py). Each ramp seen in the real client; the steps are walkable.
##   .\tools\e2e_run.ps1 -Data e2e_ramps -Fresh -Runs "ramps=dev:pw123456:Bram" -Script "res://tests/e2e/ramp_steps_e2e.gd"

const SPOTS := [["ashfall_peaks", 47, 21, "ash_a"], ["ashfall_peaks", 25, 30, "ash_b"], ["split_ridge", 22, 23, "ridge_a"], ["split_ridge", 43, 45, "ridge_b"], ["wyrm_spine", 46, 17, "spine_a"], ["wyrm_spine", 44, 44, "spine_b"], ["high_mesas", 19, 21, "mesa_a"], ["high_mesas", 38, 31, "mesa_b"]]

func run() -> void:
	await gm("/level 100")
	var data := GameData.get_instance()
	for id in ["cinder_steps", "ridge_steps", "frost_steps", "mesa_steps"]:
		var t: Defs.TileDefinition = data.tiles_by_id.get(id)
		check(id + " is a walkable tile", t != null and t.walkable)
	for s in SPOTS:
		check("travel " + str(s[3]), await travel(int(s[1]), int(s[2]), str(s[0])))
		await sleep(1.2)
		shot(str(s[3]))
