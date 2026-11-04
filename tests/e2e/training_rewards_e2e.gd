extends E2EDriver
## D-114 in the real client: Master Oren sells the woven training weapons for 60,000 gold, and
## the daily chest shows this character's training weapons on days 3 and 7.
##   .\tools\e2e_run.ps1 -Data e2e_training -Fresh -Runs "t=dev:pw123456:Bram" -Script "res://tests/e2e/training_rewards_e2e.gd"

func _count(id: String) -> int:
	var n := 0
	for list in [gc.state.inv.get("items", []), gc.state.inv.get("bag", [])]:
		for st in list:
			if str(st.get("id", "")) == id:
				n += int(st.get("count", 1))
	return n

func _node(nm: String) -> Node:
	var l: Array = []
	_flat(gc.ui, l)
	for n in l:
		if n.name == nm and n is Control and n.is_visible_in_tree():
			return n
	return null

func run() -> void:
	await gm("/level 40")
	await gm("/gold 70000")
	await travel(21, 33, "town")
	await sleep(1.0)
	for w in gc.hud.windows.values().duplicate():
		gc.hud.close_window(w)
	# the daily chest shows the weapons this character would get
	gc.hud.open_window("daily")
	check("daily window", await wait(func(): return gc.hud.windows.has("daily") and not gc.state.daily.is_empty(), 8, "daily"))
	var days: Array = gc.state.daily.get("days", [])
	var ids: Array = []
	for d in days:
		for r in d.get("rewards", []):
			if str(r.get("kind", "")) == "training":
				ids.append(str(r.get("id", "")))
	say("training rewards: %s" % str(ids))
	check("days 3 and 7 name a real weapon", ids.size() == 2 and ids[0].begins_with("training_") and ids[1].begins_with("woven_training_"), str(ids))
	await frames(10)
	await shot("01_bau_diario")
	gc.hud.close_window(gc.hud.windows["daily"])
	# Master Oren's woven weapons
	check("Oren talks", await talk("trainer"))
	check("Trade topic", await press("Trade"))
	await frames(10)
	var hold: Array = [null]              # a lambda cannot assign a captured local
	await wait(func(): hold[0] = _node("Buy1_woven_training_sword"); return hold[0] != null, 8, "woven sword row")
	var buy: Node = hold[0]
	check("the woven sword is for sale", buy != null)
	await shot("02_oren_tecida")
	var gold_before: int = int(gc.state.me.get("gold", 0)) + int(gc.state.me.get("bank", 0))
	var have := _count("woven_training_sword")
	if buy:
		(buy as BaseButton).pressed.emit()
	check("bought one", await wait(func(): return _count("woven_training_sword") == have + 1, 8, "bought"), str(_count("woven_training_sword")))
	var gold_after: int = int(gc.state.me.get("gold", 0)) + int(gc.state.me.get("bank", 0))
	check("for 60,000 gold", gold_before - gold_after == 60000, "%d -> %d" % [gold_before, gold_after])
	await shot("03_comprou")
