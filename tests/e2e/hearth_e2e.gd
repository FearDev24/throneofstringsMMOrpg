extends E2EDriver
## Hollowmere's houses (2026-10-22): every roof chimney stands over a fire inside, a hearth in
## the north wall (Brom's shop, Hilda's smithy behind her anvil, the depot hall). Inside each house the roof
## fades and the hearth shows; outside, the chimney sits over it.
##   .\tools\e2e_run.ps1 -Data e2e_hearth -Fresh -Runs "casas=dev:pw123456:Bram" -Script "res://tests/e2e/hearth_e2e.gd"

const SPOTS := [[31, 12, "01_loja_brom"], [43, 11, "02_forja_hilda"], [45, 27, "03_salao_depositos"], [36, 17, "04_chamines_fora"]]

func run() -> void:
	var hearths := 0
	for n in gc.world._decor_nodes:
		if n is Sprite2D and n.texture == AssetRegistry.texture("objects", "hearth"):
			hearths += 1
	check("three hearths in the town (Brom's shop, Hilda's forge and the depot hall)", hearths == 3, str(hearths))
	var cols: Array = []
	for rn in gc.world._roofs:
		cols.append([rn.style, rn.chimney])
	check("each chimney roof knows its column", cols.has(["red", 32]) and cols.has(["red", 42]) and cols.has(["thatch", 45]), str(cols))
	for s in SPOTS:
		check("travel to %s" % s[2], await travel(int(s[0]), int(s[1]), "town"))
		await sleep(1.5)
		shot(s[2])
