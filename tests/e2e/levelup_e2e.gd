extends E2EDriver
## The level-up effect (art review item 14) in the real client: gold threads spiral up around
## the character, tie a knot above its head and burst. Frames captured along the way.
##   .\tools\e2e_run.ps1 -Data e2e_levelup -Fresh -Runs "nivel=dev:pw123456:Bram" -Script "res://tests/e2e/levelup_e2e.gd"
## Declared setup: /xp (GM, test server) gives the experience for the next level.

func run() -> void:
	check("travel to the square", await travel(40, 33, "town"))
	await sleep(1.0)
	var lvl := int(gc.state.me.get("level", 1))
	var need := GameData.get_instance().xp_for_level(lvl + 1) - int(gc.state.me.get("xp", 0)) + 1
	# sent directly: gm() waits 0.8 s after a line, and the effect would be half over
	gc.send({"t": Proto.C_CHAT, "ch": "local", "text": "/xp %d" % need})
	await wait(func(): return int(gc.state.me.get("level", 1)) > lvl, 5, "level up")
	for i in 6:
		await shot("nivel_%d" % i)
		await sleep(0.18)
	check("the level went up", await wait(func(): return int(gc.state.me.get("level", 1)) > lvl, 5, "level up"))
