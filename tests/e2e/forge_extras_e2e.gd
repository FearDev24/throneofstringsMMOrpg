extends "res://tests/e2e/e2e_driver.gd"
## D-130 in the real client: the hunters' marker by the crater mouth reads, a GM switches the
## Forge Awakens on, and a Forgelord kill unlocks Heart of the Mountain.
##   .\tools\e2e_run.ps1 -Data e2e_fextra -Fresh -Runs "fx=dev:pw123456:Bram" -Script "res://tests/e2e/forge_extras_e2e.gd"

func run() -> void:
	await gm("/level 70")
	await gm("/god on")
	check("to the crater", await travel(45, 14, "ashfall_peaks"))
	await gm("/kill 10")
	var ans := await use(45, 13, 12)
	check("the hunters' marker points at Tamsin", ans.contains("Tamsin"), ans)
	await frames(8)
	shot("01_marker")
	var mark := notices.size()
	await gm("/event forge_awakens on")
	await gm("/event")
	await sleep(0.5)
	var sys_ok := false
	for l in log_lines:
		if str(l).contains("forge_awakens") and str(l).contains("ACTIVE"):
			sys_ok = true
	check("the event is on", sys_ok)
	await gm("/spawn forgelord 1")
	await sleep(0.6)
	await gm("/bosshp 1")
	var boss := nearest_monster("forgelord", 8)
	if not boss.is_empty():
		tap(int(boss["x"]), int(boss["y"]))
	var got := await wait(func(): return notices.slice(mark).any(func(n): return str(n[1]).contains("Heart of the Mountain")), 20, "achievement")
	check("Heart of the Mountain unlocked", got)
	await sleep(0.4)
	shot("02_achievement")
