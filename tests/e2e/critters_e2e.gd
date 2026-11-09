extends "res://tests/e2e/e2e_driver.gd"
## D-132 in the real client: the map wipe on a map change, butterflies and birds over open land,
## fish in the water, bats in a cave. Screenshots.
##   .\tools\e2e_run.ps1 -Data e2e_critters -Fresh -Runs "cr=dev:pw123456:Bram" -Script "res://tests/e2e/critters_e2e.gd"

func _air() -> AmbientFx:
	return gc.world.ambient_air

func run() -> void:
	await gm("/god on")
	check("to the Greenwood", await travel(30, 30, "greenwood"))
	check("the wipe plays on a map change", gc.world._wipe != null)
	await sleep(0.4)
	check("and is gone after", gc.world._wipe == null or not gc.world._wipe.visible)
	await gm("/goto 30 30 greenwood")
	var bf := await wait(func(): return _air().butterflies.size() > 0, 30, "butterflies")
	check("butterflies over the grass (%d)" % _air().butterflies.size(), bf)
	var bd := await wait(func(): return _air().birds.size() > 0, 40, "a bird")
	check("a bird crosses the sky", bd)
	await sleep(0.3)
	shot("01_meadow")
	check("fish in the Greenwood's water", gc.world.ambient_floor.pools.size() > 0, "%d pools" % gc.world.ambient_floor.pools.size())
	var cave: Defs.MapDefinition = GameData.get_instance().maps["mossy_cave"]
	check("to a cave", await travel(int(cave.spawn_point.x), int(cave.spawn_point.y), "mossy_cave"))
	var bt := await wait(func(): return _air().bats.size() > 0, 40, "bats")
	check("bats flutter about the cave walls", bt)
	await sleep(0.2)
	shot("02_cave")
	check("no butterflies underground", _air().butterflies.is_empty())
