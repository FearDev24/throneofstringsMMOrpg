extends "res://tests/e2e/e2e_driver.gd"
## D-133 in the real client: ash over the volcano, snow on the northern mountains, rain over the
## open swamp, and none in town or underground. Screenshots.
##   .\tools\e2e_run.ps1 -Data e2e_weather -Fresh -Runs "w=dev:pw123456:Bram" -Script "res://tests/e2e/weather_e2e.gd"

const PLACES := [["ashfall_peaks", "ash"], ["frostfen_reach", "snow"], ["mirefen_verge", "rain"]]

func _air() -> AmbientFx:
	return gc.world.ambient_air

func _to(mid: String) -> bool:
	var md: Defs.MapDefinition = GameData.get_instance().maps[mid]
	return await travel(int(md.spawn_point.x), int(md.spawn_point.y), mid)

func run() -> void:
	await gm("/god on")
	for pl in PLACES:
		check("to " + str(pl[0]), await _to(str(pl[0])))
		var ok := await wait(func(): return _air().weather_kind == str(pl[1]) and _air().weather.size() > 12, 15, str(pl[1]))
		check("%s: %s falls (%d)" % [pl[0], pl[1], _air().weather.size()], ok)
		await sleep(1.0)
		shot("%s_%s" % [pl[1], pl[0]])
	check("to town", await _to("town"))
	await sleep(1.0)
	check("no weather in town", _air().weather_kind == "" and _air().weather.is_empty())
	check("to a cave", await _to("magma_caverns"))
	await sleep(1.0)
	check("none underground", _air().weather.is_empty())
