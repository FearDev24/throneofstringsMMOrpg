extends "res://tests/e2e/cosmetic_e2e.gd"
## World sweep items 3 and 5 (docs/art_review/2026-11-06_varredura.md): the Sunscar's outcrops
## as sandstone buttes (tools/art/sunscar_outcrops.py) and Frostfen's terrain bands with noisy
## edges. Each spot seen in the real client.
##   .\tools\e2e_run.ps1 -Data e2e_edges -Fresh -Runs "edges=dev:pw123456:Bram" -Script "res://tests/e2e/region_edges_e2e.gd"

const SPOTS := [
	["sunscar_wastes", 33, 9, "sunscar_north"],
	["sunscar_wastes", 20, 18, "sunscar_west"],
	["sunscar_wastes", 48, 22, "sunscar_east"],
	["sunscar_wastes", 30, 33, "sunscar_south"],
	["frostfen_reach", 12, 22, "frostfen_west"],
	["frostfen_reach", 32, 22, "frostfen_mid"],
	["frostfen_reach", 52, 22, "frostfen_east"],
]

func run() -> void:
	await gm("/level 100")
	for s in SPOTS:
		check("travel " + str(s[3]), await travel(int(s[1]), int(s[2]), str(s[0])))
		await sleep(1.2)
		shot(str(s[3]))
