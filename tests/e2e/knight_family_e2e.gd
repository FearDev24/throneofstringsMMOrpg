extends "res://tests/e2e/e2e_driver.gd"
## The new models on the owner's knight (D-134): each worn in the real client and seen facing
## right, left, back and front, on its own sheets.
##   .\tools\e2e_run.ps1 -Data e2e_kfamily -Fresh -Runs "kf=dev:pw123456:Bram" -Script "res://tests/e2e/knight_family_e2e.gd"

func _me_view():
	return gc.world.views.get(gc.state.player_id)

func _walk(dir: Vector2i, ms: int) -> void:
	gc.send({"t": Proto.C_MOVE, "d": Fe4rConst.vec_dir(dir)})
	await sleep(ms / 1000.0)
	gc.send({"t": Proto.C_MOVE, "d": 0})
	await sleep(0.35)

func run() -> void:
	await gm("/god on")
	check("to an open field", await travel(30, 30, "greenwood"))
	await gm("/kill 12")
	for m in ["kranger", "kmage", "kcleric", "kroyal", "kwitch", "karcher", "kdruid", "ksylvan"]:
		await gm("/outfit " + m)
		gc.send({"t": Proto.C_OUTFIT_SET, "o": m, "c": [0, 0]})
		check("wearing " + m, await wait(func(): return _me_view() != null and _me_view().sprite.texture != null and _me_view().sprite.texture.resource_path.get_file().begins_with("outfit_" + m), 10, m))
		for leg in [["e", Vector2i(1, 0)], ["w", Vector2i(-1, 0)], ["n", Vector2i(0, -1)], ["s", Vector2i(0, 1)]]:
			await _walk(leg[1], 600)
			var tex: String = _me_view().sprite.texture.resource_path.get_file()
			var want := "outfit_%s.png" % m if leg[0] == "e" else "outfit_%s_%s.png" % [m, leg[0]]
			check("%s faces %s on %s" % [m, leg[0], want], tex == want, tex)
			shot("%s_%s" % [m, leg[0]])
