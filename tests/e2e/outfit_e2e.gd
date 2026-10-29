extends E2EDriver
## Outfits through the real Set Outfit window (docs/OUTFITS.md): every outfit is reached with the
## window's own arrows, worn through Apply, and seen in the world by everyone's net state ("of").
## Since D-091 each outfit is one complete look (no addons): 4 base + 5 quest + 8 new = 17.
## Declared setup: /outfit all (GM, test servers) gives every outfit. Screenshots of the window
## and of the character walk.
##   .\tools\e2e_run.ps1 -Data e2e_outfits -Fresh -Runs "outfits=dev:pw123456:Bram" -Script "res://tests/e2e/outfit_e2e.gd"

func run() -> void:
	await gm("/outfit all")
	check("every outfit owned", await wait(func(): return (gc.state.outfits.get("owned", {}) as Dictionary).size() >= 17, 10, "outfits owned"))
	await travel(40, 31, "town")                    # the open square in front of the hall
	gc.zoom_map(1)
	gc.zoom_map(1)                                   # closer, so the looks can be reviewed
	await frames(10)
	gc.hud.open_window("outfit")
	check("Set Outfit window opens", await wait(func(): return gc.hud.windows.has("outfit"), 5, "outfit window"))
	await frames(10)
	var seen := {}
	for step in 20:
		var win = gc.hud.windows.get("outfit")
		if win == null:
			break
		var sel := str(win.sel)
		if seen.has(sel):
			break
		seen[sel] = true
		await frames(6)
		await shot("janela_%02d_%s" % [seen.size(), sel])
		check("%s: Apply" % sel, await press("Apply"))
		check("%s: worn (net state)" % sel, await wait(func():
			var e: Dictionary = gc.state.entities.get(gc.state.player_id, {})
			return str(e.get("of", "")) == sel, 8, "%s worn" % sel))
		# the character in the world: standing, then a few steps east and back
		gc.hud.close_window(win)
		await frames(10)
		await shot("mundo_%02d_%s_parado" % [seen.size(), sel])
		say("PLAYER_SCREEN %s %s" % [sel, _player_screen()])
		var home := me()
		tap(home.x + 3, home.y)
		await sleep(0.35)
		await shot("mundo_%02d_%s_andando" % [seen.size(), sel])
		await wait(func(): return me() == Vector2i(home.x + 3, home.y), 6, "walk east")
		tap(home.x, home.y)
		await wait(func(): return me() == home, 6, "walk back")
		gc.hud.open_window("outfit")
		await wait(func(): return gc.hud.windows.has("outfit"), 5, "outfit window again")
		await frames(6)
		if not await press(">"):
			break
		await frames(6)
	check("every outfit reached with the arrows", seen.size() >= 17, "%d: %s" % [seen.size(), ", ".join(PackedStringArray(seen.keys()))])
	# colours: the first two swatches of each part on the current outfit (the window's own buttons)
	if gc.hud.windows.has("outfit"):
		gc.hud.close_window(gc.hud.windows["outfit"])


## Where the own character is drawn, in window pixels (to crop the review images).
func _player_screen() -> Vector2:
	var v = gc.world.views.get(gc.state.player_id)
	if v == null:
		return Vector2.ZERO
	return v.get_viewport().get_screen_transform() * v.get_global_transform_with_canvas().origin
