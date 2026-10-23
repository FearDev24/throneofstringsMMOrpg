extends E2EDriver
## The Codex review fixes (2026-10-23) in the real client: the new "Camera shake" choice in
## Menu > Interface, and the quick-loot line when the loot filter leaves the drop in the corpse.
##   .\tools\e2e_run.ps1 -Data e2e_codex -Fresh -Runs "codex=dev:pw123456:Bram" -Script "res://tests/e2e/codex_fixes_e2e.gd"

func run() -> void:
	await gm("/level 60")
	# ---- Menu > Interface: camera shake
	gc.hud.open_window("interface")
	await frames(20)
	await shot("01_interface_tremor")
	check("the option is there", await press("Reduced"))
	await frames(10)
	check("Reduced = 35% of the shake", WorldView.shake_pct == 35, str(WorldView.shake_pct))
	await shot("02_tremor_reduzido")
	var cfg := ConfigFile.new()
	cfg.load("user://ui_prefs.cfg")
	check("saved in the UI prefs", int(cfg.get_value("fx", "shake", -1)) == 35, str(cfg.get_value("fx", "shake", -1)))
	await press("Normal")
	# ---- quick loot with a filter that keeps only coins
	check("travel to the Greenwood", await travel(30, 30, "greenwood"))
	await sleep(1.0)
	gc.send({"t": Proto.C_LOOT_FILTER, "op": "clear"})
	gc.send({"t": Proto.C_LOOT_FILTER, "op": "mode", "mode": "only"})
	var before := {}
	for id in gc.state.entities:
		before[id] = true
	await gm("/spawn orc 3")
	await sleep(0.8)
	for id in gc.state.entities.keys():
		var e: Dictionary = gc.state.entities[id]
		if before.has(id) or str(e.get("k", "")) != "m":
			continue
		gc.send({"t": Proto.C_TARGET, "id": int(id)})
		await sleep(3.0)
	await sleep(1.5)
	gc.send({"t": Proto.C_QUICK_LOOT})
	var ok := await wait(func(): return gc.hud.toast.text != "" and (gc.hud.toast.text.contains("filtro") or gc.hud.toast.text.contains("filter") or gc.hud.toast.text.contains("Saquead") or gc.hud.toast.text.contains("Looted")), 6, "quick loot line")
	say("toast: " + gc.hud.toast.text)
	check("quick loot answered in one line", ok, gc.hud.toast.text)
	check("it says what the filter left", gc.hud.toast.text.contains("filtro") or gc.hud.toast.text.contains("filter"), gc.hud.toast.text)
	await shot("03_saque_rapido_filtro")
	gc.send({"t": Proto.C_LOOT_FILTER, "op": "mode", "mode": "off"})
