extends "res://tests/e2e/e2e_driver.gd"
## D-131 in the real client: a venomtongue toad poisons and a rootbound shambler roots the
## character; the bubbles and the roots play on the body while they last, then go.
##   .\tools\e2e_run.ps1 -Data e2e_cond -Fresh -Runs "cond=dev:pw123456:Bram" -Script "res://tests/e2e/conditions_e2e.gd"

func _mine():
	return gc.world.views.get(gc.state.player_id)

func run() -> void:
	await gm("/level 25")
	await gm("/god off")
	check("to a quiet field", await travel(30, 30, "greenwood"))
	await gm("/kill 12")
	await gm("/spawn venomtongue_toad 2")
	await gm("/spawn fen_spitter 3")
	await gm("/spawn rootbound_shambler 1")
	var poisoned := await wait(func(): return _mine() != null and _mine().conditions().has(1), 40, "poisoned")
	check("the poison bubbles play on the body", poisoned)
	var rooted := await wait(func(): return _mine() != null and _mine().conditions().has(2), 40, "rooted")
	check("the roots coil round the feet", rooted)
	await sleep(0.2)
	shot("01_conditions")
	await gm("/kill 12")
	await gm("/full")
	var clear := await wait(func(): return _mine() != null and _mine().conditions().is_empty(), 60, "conditions clear")
	check("both go when they wear off", clear)
	shot("02_clear")
