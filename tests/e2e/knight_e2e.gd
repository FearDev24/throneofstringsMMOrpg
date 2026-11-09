extends "res://tests/e2e/e2e_driver.gd"
## The owner's knight (D-134) in the real client: unlocked, worn, and seen walking and standing
## in the four directions (the left one drawn by the owner, not mirrored).
##   .\tools\e2e_run.ps1 -Data e2e_knight -Fresh -Runs "k=dev:pw123456:Bram" -Script "res://tests/e2e/knight_e2e.gd"

func _me_view():
	return gc.world.views.get(gc.state.player_id)

var seen: Array = []

## Walks n tiles and records the frames shown while walking (the knight's own walk, D-134).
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
	await gm("/outfit knight")
	gc.send({"t": Proto.C_OUTFIT_SET, "o": "knight", "c": [0, 0]})
	check("wearing the knight", await wait(func(): return _me_view() != null and _me_view().sprite.texture != null and _me_view().sprite.texture.resource_path.get_file().begins_with("outfit_knight"), 10, "outfit"))
	await sleep(0.5)
	for leg in [["east", Vector2i(1, 0)], ["west", Vector2i(-1, 0)], ["north", Vector2i(0, -1)], ["south", Vector2i(0, 1)]]:
		await _step(leg[1], 3)
		await sleep(0.05)
		var v = _me_view()
		var tex: String = v.sprite.texture.resource_path.get_file() if v and v.sprite.texture else ""
		say("%s: %s flip=%s" % [leg[0], tex, v.sprite.flip_h if v else "-"])
		say("%s walk frames: %s" % [leg[0], seen])
		if str(leg[0]) in ["east", "west"]:
			# four beats, only the legs moving (tools/art/knight_side_steps.py): stride, feet together, passing
			check("%s: the subtle four-beat side walk" % leg[0], seen.has(1) and seen.has(2) and seen.all(func(f): return f in [0, 1, 2]), str(seen))
		else:
			check("%s: the four steps in order" % leg[0], seen.has(0) and seen.has(1) and seen.has(2) and seen.has(3), str(seen))
		match str(leg[0]):
			"west": check("facing left uses the drawn left sheet", tex.begins_with("outfit_knight_w") and not v.sprite.flip_h, tex)
			"east": check("facing right uses the side sheet", tex == "outfit_knight.png", tex)
			"north": check("the back sheet", tex.begins_with("outfit_knight_n"), tex)
			"south": check("the front sheet", tex.begins_with("outfit_knight_s"), tex)
		await sleep(0.4)
		shot("knight_" + str(leg[0]))
