extends "res://tests/e2e/e2e_driver.gd"
## The older outfits with the knight's walk and empty hands (tools/art/legacy_walk.py) in the
## real client: worn, walked in the four directions, the frames shown while walking recorded.
##   .\tools\e2e_run.ps1 -Data e2e_legacy -Fresh -Runs "l=dev:pw123456:Bram" -Script "res://tests/e2e/legacy_walk_e2e.gd"

func _me_view():
	return gc.world.views.get(gc.state.player_id)

var seen: Array = []

func _step(dir: Vector2i, n: int) -> void:
	seen = []
	gc.send({"t": Proto.C_MOVE, "d": Fe4rConst.vec_dir(dir)})
	var end := Time.get_ticks_msec() + n * 300
	while Time.get_ticks_msec() < end:
		var v = _me_view()
		if v and Time.get_ticks_msec() < v._walk_until_ms:
			if seen.is_empty() or seen[-1] != v.sprite.frame:
				seen.append(v.sprite.frame)
		await frames(1)
	gc.send({"t": Proto.C_MOVE, "d": 0})

func run() -> void:
	await gm("/god on")
	check("to an open field", await travel(30, 30, "greenwood"))
	await gm("/kill 12")
	for o in ["huntsman", "warrior", "mage", "herald"]:
		await gm("/outfit " + o)
		gc.send({"t": Proto.C_OUTFIT_SET, "o": o, "c": [0, 0]})
		var sheet: String = o if o in ["warrior", "archer", "mage", "cleric"] else "outfit_" + o
		check("%s worn" % o, await wait(func(): return _me_view() != null and _me_view().sprite.texture != null and _me_view().sprite.texture.resource_path.get_file().begins_with(sheet), 10, "outfit"))
		await sleep(0.5)
		for leg in [["east", Vector2i(1, 0)], ["west", Vector2i(-1, 0)], ["north", Vector2i(0, -1)], ["south", Vector2i(0, 1)]]:
			await _step(leg[1], 3)
			say("%s %s walk frames: %s" % [o, leg[0], seen])
			check("%s %s: walks on frames 0-2 only" % [o, leg[0]], seen.has(1) and seen.has(2) and seen.all(func(f): return f in [0, 1, 2]), str(seen))
			await sleep(0.4)
			if leg[0] == "east" or leg[0] == "south":
				shot("%s_%s" % [o, leg[0]])
