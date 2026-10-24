extends "res://tests/e2e/cosmetic_e2e.gd"
## The outer regions in the real client (art round A21, 2026-10-23): the Mirefen Verge, Bramble
## Hills, the Sunscar Wastes and the Frostfen Reach, which no art review had captured yet. Each spot
## is a walkable cell near a hunting ground, so the view shows the place as players meet it.
## Captures only; each travel must land.
##   .\tools\e2e_run.ps1 -Data e2e_regions -Fresh -Runs "regioes=dev:pw123456:Bram" -Script "res://tests/e2e/regions_e2e.gd"

const SPOTS := {
	"mirefen_verge": [[39, 6], [26, 16], [7, 24], [16, 36], [31, 44], [52, 47]],
	"bramble_hills": [[48, 4], [28, 18], [74, 16], [30, 46], [64, 44], [44, 54]],
	"sunscar_wastes": [[5, 22], [14, 9], [14, 35], [42, 16], [55, 9], [55, 35]],
	"frostfen_reach": [[4, 23], [34, 6], [30, 29], [52, 38]],
}

func run() -> void:
	await gm("/level 60")
	await gm("/hide")
	for map_id in SPOTS:
		var i := 1
		for s in SPOTS[map_id]:
			var ok := await travel(int(s[0]), int(s[1]), map_id)
			check("travel %s %d,%d" % [map_id, s[0], s[1]], ok)
			await sleep(1.2)
			shot("%s_%02d" % [map_id, i])
			i += 1
