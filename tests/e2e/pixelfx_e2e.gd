extends "res://tests/e2e/e2e_driver.gd"
## The pixelfx feedback pack (2026-11-07) in the real client: real fights for the hit weight,
## the dust a creature leaves and the rare-drop glint (a Forgelord's corpse always holds its epic
## Heartstone); the respawn light, the daily chest and the achievement star played through the
## client's own fx path. Screenshots mid-animation.
##   .\tools\e2e_run.ps1 -Data e2e_pixelfx -Fresh -Runs "pfx=dev:pw123456:Bram" -Script "res://tests/e2e/pixelfx_e2e.gd"

func _fx_nodes(sheet: String) -> int:
	var n := 0
	for c in gc.world.fx_layer.get_children():
		if c is Sprite2D and c.texture and c.texture.resource_path.ends_with("/%s.png" % sheet):
			n += 1
	return n

func _wait_fx(sheet: String, timeout := 6.0) -> bool:
	return await wait(func(): return _fx_nodes(sheet) > 0, timeout, "fx " + sheet)

func run() -> void:
	await gm("/level 80")
	await gm("/god on")
	check("to a quiet field", await travel(30, 30, "greenwood"))
	await gm("/kill 12")
	await sleep(1.0)
	# ---- hit weight and the dust of a fall: a real fight
	await gm("/spawn forge_thrall 1")
	await sleep(0.6)
	var wolf := nearest_monster("forge_thrall", 6)
	check("a sturdy creature to fight", not wolf.is_empty())
	var froze := false
	var recoiled := false
	var poofed := false
	if not wolf.is_empty():
		tap(int(wolf["x"]), int(wolf["y"]))
		var end := Time.get_ticks_msec() + 40000
		var wid := int(wolf["id"])
		while Time.get_ticks_msec() < end:
			var v = gc.world.views.get(wid)
			if v != null:
				if v._freeze_until_ms > Time.get_ticks_msec():
					froze = true
				if v.sprite.position != Vector2.ZERO and not recoiled:
					recoiled = true
					shot("00_recoil")
			if _fx_nodes("fx_poof") > 0:
				poofed = true
				shot("01_poof")
				break
			await frames(1)
	check("a hit rocks the target back", recoiled)
	say("hit-stop seen on a heavy blow: %s" % froze)
	check("the creature falls in a puff of dust", poofed)
	# ---- the rare-drop glint: a Forgelord's corpse holds an epic Heartstone
	await sleep(1.0)
	await gm("/spawn forgelord 1")
	await sleep(0.6)
	await gm("/bosshp 1")
	var boss := nearest_monster("forgelord", 8)
	check("a Forgelord to fell", not boss.is_empty())
	if not boss.is_empty():
		tap(int(boss["x"]), int(boss["y"]))
		var glint := await _wait_fx("fx_rare_drop", 15)
		check("its corpse glints for its owner", glint)
		await sleep(0.2)
		shot("02_rare_drop")
	# ---- respawn, daily chest, achievement: the client's own fx path
	var me_id: int = gc.state.player_id
	gc.world.show_fx({"type": "respawn", "src": me_id, "dst": me_id})
	check("the respawn light plays", _fx_nodes("fx_respawn") > 0)
	await sleep(0.3)
	shot("03_respawn")
	await sleep(1.2)
	gc.world.show_fx({"type": "daily", "src": me_id, "dst": me_id})
	check("the daily chest opens", _fx_nodes("fx_chest") > 0)
	await sleep(0.55)
	shot("04_chest")
	await sleep(1.2)
	gc.world.show_fx({"type": "achievement", "src": me_id, "dst": me_id, "amount": 10, "name": "Test"})
	check("the achievement star stamps in", _fx_nodes("fx_achievement") > 0)
	await sleep(0.35)
	shot("05_achievement")
	await sleep(1.0)
