extends "res://tests/e2e/ui_tickets_e2e.gd"
## Tibia-reference lots (docs/tibia_reference) in the real PC client on a scratch server.
##   inv     L5: backpack search and categories, Split a stack, buy any amount from Brom
##   trade_a L6 (with trade_b): Bram offers, both see the offer, both accept, items swap
##   trade_b
##   an      L7: the analyser's drop tracker and per-minute damage

func run() -> void:
	var phase := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--e2e-phase="):
			phase = a.get_slice("=", 1)
	match phase:
		"inv": await _inv()
		"trade_a": await _trade_a()
		"trade_b": await _trade_b()
		"an": await _an()
		_: check("known phase", false, phase)

func _count(id: String) -> int:
	var n := 0
	for st in gc.state.inv.get("items", []):
		if str(st.get("id", "")) == id:
			n += int(st.get("count", 1))
	return n

func _stacks(id: String) -> Array:
	return gc.state.inv.get("items", []).filter(func(st): return str(st.get("id", "")) == id)

func _slot_of_item(win, id: String):
	var all: Array = []
	win._collect_slots(win.body, all)
	for c in all:
		if c.source == "inv" and str(c.stack.get("id", "")) == id:
			return c
	return null

func _click_button(text: String) -> bool:
	var hold: Array = [null]
	if not await wait(func(): hold[0] = find_button(text); return hold[0] != null, 8, "button " + text):
		return false
	var b: Button = hold[0]
	await _click(b.get_global_transform_with_canvas() * (b.size / 2.0))
	await frames(6)
	return true

func _inv() -> void:
	await gm("/give health_potion 9")
	await gm("/give crawler_fang 3")
	await gm("/give platinum_mark 30")
	await sleep(1.0)
	var hud = gc.hud
	if not hud.windows.has("backpack"):
		hud.open_inventory()
	await wait(func(): return hud.windows.has("backpack"), 6, "backpack")
	var w = hud.windows["backpack"]
	await frames(6)
	# search
	var s: LineEdit = w._search
	check("search field in the backpack", s != null and s.is_visible_in_tree())
	s.text = "potion"
	s.text_changed.emit(s.text)
	await frames(4)
	var pot = _slot_of_item(w, "health_potion")
	var fang = _slot_of_item(w, "crawler_fang")
	check("'potion' keeps potions bright", pot != null and pot.modulate.a > 0.9)
	check("and fades the rest", fang != null and fang.modulate.a < 0.5)
	check("typing kept the field's text", s.text == "potion")
	shot("01_busca_potion")
	s.text = ""
	s.text_changed.emit("")
	check("Loot category", await _click_node("InvCat_loot"))
	check("loot bright, potions faded", fang.modulate.a > 0.9 and pot.modulate.a < 0.5)
	shot("02_categoria_loot")
	await _click_node("InvCat_all")
	# split: select the potion stack, 4 of 9 into a new slot
	var pots := _count("health_potion")
	pot = _slot_of_item(w, "health_potion")
	pot.tapped.emit(pot)
	await frames(8)
	var sp: SpinBox = null
	var all: Array = []
	_all_nodes(w, all, false)
	for n in all:
		if n is SpinBox and n.name == "SplitQty":
			sp = n
	check("Split offered for a stack", sp != null)
	if sp:
		sp.value = 4
		shot("03_dividir")
		var fired := [false]
		var l2: Array = []
		_all_nodes(w, l2, false)
		for n in l2:
			if n is Button and n.name == "SplitBtn":
				n.pressed.connect(func(): fired[0] = true)
				say("SPLIT at %s window %s" % [n.get_global_rect(), w.get_global_rect()])
		check("Split pressed", await _click_node("SplitBtn"))
		await frames(4)
		check("the Split button really fired", fired[0])
		check("two potion stacks, one of 4", await wait(func():
			var c := _stacks("health_potion").map(func(st): return int(st["count"]))
			c.sort()
			return c == [4, pots - 4], 5, "split"), str(_stacks("health_potion")))
		check("no potion created or lost", _count("health_potion") == pots, "%d" % _count("health_potion"))
	# buy any amount from Brom
	await travel(30, 13, "town")
	check("Brom talks", await talk("merchant"))
	check("Trade topic", await _click_button("Trade"))
	var before := _count("health_potion")
	var qh: Array = [null]
	await wait(func():
		var l: Array = []
		_all_nodes(gc.ui, l, false)
		for n in l:
			if n is SpinBox and n.name == "Qty_health_potion" and n.is_visible_in_tree():
				qh[0] = n
				return true
		return false, 8, "quantity box")
	var q: SpinBox = qh[0]
	check("quantity box for potions", q != null)
	if q:
		q.value = 37
		shot("04_npc_quantidade")
		check("Buy pressed", await _click_node("BuyQty_health_potion"))
		check("37 potions bought", await wait(func(): return _count("health_potion") == before + 37, 6, "bought"), "%d -> %d" % [before, _count("health_potion")])
		shot("05_npc_comprou")

func _entity_named(n: String) -> Dictionary:
	for e in gc.state.entities.values():
		if str(e.get("k", "")) == "p" and str(e.get("n", "")) == n:
			return e
	return {}

func _inv_index(id: String) -> int:
	var items: Array = gc.state.inv.get("items", [])
	for i in items.size():
		if str(items[i].get("id", "")) == id:
			return i
	return -1

func _trade_a() -> void:
	await gm("/give health_potion 10")
	await travel(40, 33, "town")
	check("Lyra is here", await _signalled("lyra_here"))
	await wait(func(): return not _entity_named("Lyra").is_empty(), 10, "Lyra visible")
	var potions := _count("health_potion")
	gc.hud.open_window("player_actions", _entity_named("Lyra"))
	check("Lyra's menu opens", await wait(func(): return gc.hud.windows.has("player_actions"), 5, "menu"), str(_entity_named("Lyra")))
	check("Trade in Lyra's menu", await _click_node("PlayerTrade"))
	check("the trade opens", await wait(func(): return str(gc.state.trade.get("state", "")) == "open", 15, "trade open"))
	await sleep(0.5)
	var w = gc.hud.windows.get("trade")
	check("trade window open", w != null)
	w.amount.value = 6
	check("offer 6 potions", await _click_node("TradeInv_%d" % _inv_index("health_potion")))
	check("my offer shows 6", await wait(func(): return gc.state.trade.get("mine", {}).get("items", []).size() == 1 and int(gc.state.trade["mine"]["items"][0]["n"]) == 6, 5, "offer"))
	check("Lyra's offer arrives", await wait(func(): return gc.state.trade.get("theirs", {}).get("items", []).size() == 1, 15, "their offer"))
	await sleep(0.4)
	shot("06_troca_ofertas")
	_signal("bram_offered")
	check("accept", await _click_node("TradeAccept"))
	check("trade complete", await wait(func(): return gc.state.trade.is_empty() and _count("crawler_fang") == 2, 15, "done"), "fangs %d" % _count("crawler_fang"))
	check("6 potions left me", _count("health_potion") == potions - 6, "%d -> %d" % [potions, _count("health_potion")])
	await sleep(0.5)
	shot("07_troca_concluida")
	_signal("bram_done")

func _trade_b() -> void:
	await gm("/give crawler_fang 2")
	await travel(41, 33, "town")
	await sleep(1.0)
	_signal("lyra_here")
	check("invite arrives", await wait(func(): return str(gc.state.trade.get("state", "")) == "invite", 20, "invite"))
	await sleep(0.3)
	shot("05_convite")
	check("join", await _click_node("TradeJoin"))
	await wait(func(): return str(gc.state.trade.get("state", "")) == "open", 5, "open")
	await sleep(0.4)
	var w = gc.hud.windows.get("trade")
	check("offer 2 fangs", await _click_node("TradeInv_%d" % _inv_index("crawler_fang")))
	check("Bram offered", await _signalled("bram_offered"))
	await wait(func(): return gc.state.trade.get("theirs", {}).get("items", []).size() == 1, 5, "Bram's offer")
	check("accept", await _click_node("TradeAccept"))
	check("got the potions", await wait(func(): return gc.state.trade.is_empty() and _count("health_potion") >= 6, 15, "done"))
	check("the fangs left me", _count("crawler_fang") == 0)
	await _signalled("bram_done", 20)

func _an() -> void:
	await gm("/level 30")
	await travel(16, 18, "greenwood")
	ensure_chase()
	var hud = gc.hud
	hud.open_window("analyzer")
	await wait(func(): return hud.windows.has("analyzer"), 5, "analyzer")
	var killed := 0
	for i in 3:
		var r = await kill("rat", 12)
		if r != null:
			killed += 1
	check("hunted some rats", killed >= 1, str(killed))
	await sleep(2.5)                                    # the window asks the server every 2 s
	var a: Dictionary = gc.state.analyzer if "analyzer" in gc.state else {}
	var w = hud.windows["analyzer"]
	var nodes: Array = []
	_all_nodes(w, nodes, false)
	var chart = null
	for n in nodes:
		if n.name == "AnChart":
			chart = n
	check("the per-minute chart is there", chart != null)
	check("this minute's damage is on it", chart != null and int(chart.dpm[-1]) > 0, str(chart.dpm if chart else []))
	var sc: Node = w.get_parent()
	while sc != null:
		if sc is ScrollContainer:
			(sc as ScrollContainer).ensure_control_visible(chart if chart else w)
		sc = sc.get_parent()
	await frames(6)
	shot("08_analisador_minutos")
	check("price toggle", await _click_node("AnPrice"))
	# the window rebuilds every 2 s with fresh numbers: if the click met a replaced button, again
	if not await wait(func(): return w.price_market, 1.5, "market prices"):
		await _click_node("AnPrice")
	check("switched to market prices", await wait(func(): return w.price_market, 2, "market prices"))
	shot("09_analisador_mercado")
	w.price_market = false
func _signal(name: String) -> void:
	var f := FileAccess.open(out_dir.get_base_dir().path_join("SIG_" + name), FileAccess.WRITE)
	f.store_string(name)
	f.close()

func _signalled(name: String, timeout := 40.0) -> bool:
	var p := out_dir.get_base_dir().path_join("SIG_" + name)
	return await wait(func(): return FileAccess.file_exists(p), timeout, "signal " + name)

func _pm_lines(from: String) -> Array:
	return gc.state.chat_lines.filter(func(l): return str(l.get("ch", "")) == "pm" and str(l.get("from", "")).contains(from)) if "chat_lines" in gc.state else []

