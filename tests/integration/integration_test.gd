extends SceneTree
## END-TO-END test over the real network.
## Starts the REAL headless server as a separate OS process (real ENet/UDP, real JSON
## persistence on disk), then drives two real clients (ClientNet + ClientState) through
## the whole vertical slice. Admin chat commands are used only to travel and to speed up
## levelling; every gameplay result is produced by the server and observed by clients.
##
##   godot --headless --path . --script res://tests/integration/integration_test.gd
##   ... -- --external=127.0.0.1:7878   (use an already running server instead)

var port := 17999
var server_pid := -1
var data_dir := ""
var external := ""
var results: Array = []
var A: TestBot
var B: TestBot
const PW := "integration-pass"

func _initialize() -> void:
	Engine.max_fps = 240
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--external="): external = a.get_slice("=", 1)
		if a.begins_with("--port="): port = int(a.get_slice("=", 1))
	run()

# ---------------------------------------------------------------------------- helpers
func check(name: String, ok: bool, detail := "") -> bool:
	results.append([name, ok, detail])
	print(("  PASS  " if ok else "  FAIL  ") + name + ("" if detail == "" else "   (" + detail + ")"))
	return ok

func poll_all() -> void:
	for b in [A, B]:
		if b: b.poll()

func wait_until(cond: Callable, timeout_s: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(timeout_s * 1000):
		poll_all()
		if cond.call():
			return true
		await process_frame
	poll_all()
	return cond.call()

func wait_s(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(s * 1000):
		poll_all()
		await process_frame

func admin(b: TestBot, cmd: String) -> void:
	await wait_s(0.45)   # chat rate limit is 400 ms
	var n := b.count(Proto.S_MSG)
	b.send({"t": Proto.C_CHAT, "ch": "local", "text": cmd})
	await wait_until(func(): return b.count(Proto.S_MSG) > n, 5.0)

## Spell effects of `spell_id` this bot has seen.
func _spell_fx(b: TestBot, spell_id: String) -> int:
	var n := 0
	for m in b.inbox:
		if m["t"] == Proto.S_FX and m["type"] == "spell" and str(m.get("spell", "")) == spell_id:
			n += 1
	return n

func tp(b: TestBot, map_id: String, x: int, y: int) -> void:
	await admin(b, "/tp %s %d %d" % [map_id, x, y])
	await wait_until(func(): return b.state.map_id == map_id and GridUtil.dist(b.pos(), Vector2i(x, y)) <= 3, 5.0)

func start_server() -> void:
	if data_dir == "":
		data_dir = OS.get_user_data_dir() + "/it_data_%d_%d" % [int(Time.get_unix_time_from_system()), randi() % 100000]   # unique: reruns never reuse old data
	var args := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--", "--server",
		"--port=%d" % port, "--data-dir=" + data_dir, "--no-backup", "--iterations=2000", "--quiet", "--gm-insecure-test",
		"--no-email-confirmation"]   # the test registers in game (public servers use the website)
	server_pid = OS.create_process(OS.get_executable_path(), args, false)

func stop_server() -> void:
	if server_pid > 0:
		OS.kill(server_pid)
		server_pid = -1

func connect_bot(b: TestBot, account: String, register: bool) -> bool:
	var host := "127.0.0.1"
	var p := port
	if external != "":
		host = external.get_slice(":", 0)
		p = int(external.get_slice(":", 1))
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 20000:
		b.net.connect_to(host, p)
		if await wait_until(func(): return b.net.is_connected_to_server(), 2.0):
			break
		await wait_s(0.5)
	if not b.net.is_connected_to_server():
		return false
	b.send({"t": Proto.C_HELLO, "v": Proto.VERSION})
	await wait_until(func(): return b.count(Proto.S_HELLO_OK) > 0, 5.0)
	if register:
		b.send({"t": Proto.C_REGISTER, "account": account, "password": PW})
		await wait_until(func(): return b.count(Proto.S_REGISTER_OK) > 0 or b.count(Proto.S_ERROR) > 0, 10.0)
	var n := b.count(Proto.S_LOGIN_OK)
	b.send({"t": Proto.C_LOGIN, "account": account, "password": PW})
	return await wait_until(func(): return b.count(Proto.S_LOGIN_OK) > n, 10.0)

func enter(b: TestBot, char_name: String) -> bool:
	var n := b.count(Proto.S_ENTER_OK)
	b.send({"t": Proto.C_ENTER, "name": char_name})
	return await wait_until(func(): return b.count(Proto.S_ENTER_OK) > n and b.state.entities.has(b.state.player_id), 10.0)

func walk(b: TestBot, d: int, secs: float) -> void:
	b.send({"t": Proto.C_MOVE, "d": d})
	await wait_s(secs)
	b.send({"t": Proto.C_MOVE, "d": 0})
	await wait_s(0.35)

func item_count(b: TestBot, id: String) -> int:
	return b.state.item_count(id)

func kill_target(b: TestBot, id: int, timeout_s := 30.0) -> bool:
	b.send({"t": Proto.C_TARGET, "id": id})
	return await wait_until(func(): return not b.state.entities.has(id), timeout_s)

func rats_near(b: TestBot, c: Vector2i, r: int) -> int:
	var n := 0
	for e in b.state.entities.values():
		if str(e.get("k", "")) == "m" and str(e.get("n", "")) == "Rat" and GridUtil.dist(Vector2i(int(e["x"]), int(e["y"])), c) <= r:
			n += 1
	return n

# ---------------------------------------------------------------------------- scenario
func run() -> void:
	var t_start := Time.get_ticks_msec()
	print("== Fe4r integration test (real server process + 2 network clients) ==")
	if external == "":
		start_server()
		check("01 server process starts", server_pid > 0, "pid %d" % server_pid)
	A = TestBot.new("A")
	B = TestBot.new("B")

	# 2-6: account, character, vocation, enter city
	check("02 client connects + account registered + login", await connect_bot(A, "admin", true))
	A.send({"t": Proto.C_CREATE_CHAR, "name": "Alda Stone", "vocation": "warrior"})
	await wait_until(func(): return A.count(Proto.S_CHAR_LIST) > 0, 5.0)
	check("04-05 character created with vocation", A.count(Proto.S_CHAR_LIST) > 0 and str(A.last(Proto.S_CHAR_LIST)["characters"][0]["vocation"]) == "warrior")
	check("06 enters the city", await enter(A, "Alda Stone") and A.state.map_id == "town")
	var start_pos := A.pos()

	# 7: movement (authoritative)
	await walk(A, Fe4rConst.Dir.DOWN, 0.9)
	check("07 movement synced from server", A.pos() != start_pos, "%s -> %s" % [start_pos, A.pos()])

	# second client
	check("37 second client connects", await connect_bot(B, "dev", true))
	B.send({"t": Proto.C_CREATE_CHAR, "name": "Brenna", "vocation": "cleric"})
	await wait_until(func(): return B.count(Proto.S_CHAR_LIST) > 0, 5.0)
	check("37b second character enters", await enter(B, "Brenna"))
	await wait_s(0.5)
	check("38 players see each other", not A.find_entity("p", "Brenna").is_empty() and not B.find_entity("p", "Alda").is_empty())
	var a_seen_before: Dictionary = B.find_entity("p", "Alda")
	await walk(A, Fe4rConst.Dir.UP, 0.8)
	var a_seen_after: Dictionary = B.find_entity("p", "Alda")
	check("38b B sees A move", int(a_seen_after.get("y", 0)) != int(a_seen_before.get("y", 0)), "y %s -> %s" % [a_seen_before.get("y"), a_seen_after.get("y")])

	# 8-10: NPC, supplies, equipment
	await tp(A, "town", 30, 13)
	var brom := A.find_entity("n", "Brom")
	A.send({"t": Proto.C_NPC_TALK, "npc": int(brom.get("id", 0)), "topic": ""})
	check("08 talk to NPC", await wait_until(func(): return not A.state.npc.is_empty(), 5.0), str(A.state.npc.get("text", "")).substr(0, 40))
	var pots := item_count(A, "health_potion")
	var gold0 := int(A.state.inv.get("gold", 0))
	A.send({"t": Proto.C_SHOP_BUY, "npc": int(brom["id"]), "item": "health_potion", "count": 2})
	check("09 buy supplies", await wait_until(func(): return item_count(A, "health_potion") == pots + 2, 5.0), "gold %d -> %d" % [gold0, int(A.state.inv.get("gold", 0))])
	await admin(A, "/god off")        # the test measures real damage: no GM god mode
	await admin(A, "/allspells off")
	await admin(A, "/gold 2000")
	await tp(A, "town", 41, 12)       # next to Hilda (42,13 holds the Weaver's Anvil)
	var hilda := A.find_entity("n", "Hilda")
	A.send({"t": Proto.C_SHOP_BUY, "npc": int(hilda.get("id", 0)), "item": "short_sword", "count": 1})
	await wait_until(func(): return item_count(A, "short_sword") == 1, 5.0)
	var idx := -1
	var items: Array = A.state.inv.get("items", [])
	for i in items.size():
		if items[i]["id"] == "short_sword": idx = i
	A.send({"t": Proto.C_EQUIP, "inv": idx})
	check("10 equip weapon", await wait_until(func(): return str(A.state.inv.get("eq", {}).get("weapon", {}).get("id", "")) == "short_sword", 5.0))

	# 27 (part 1): accept a quest
	await tp(A, "town", 31, 21)
	var elsa := A.find_entity("n", "Elsa")
	A.send({"t": Proto.C_QUEST_ACCEPT, "npc": int(elsa.get("id", 0)), "quest": "rat_problem"})
	check("27a quest accepted", await wait_until(func(): return _quest_state(A, "rat_problem") == "active", 5.0))

	# 11-26: hunt
	await admin(A, "/level 16")
	await tp(A, "greenwood", 10, 31)
	check("11-12 left the city, entered hunt area", A.state.map_id == "greenwood")
	var monsters := 0
	for e in A.state.entities.values():
		if str(e.get("k", "")) == "m": monsters += 1
	check("13 battle list data: monsters visible", monsters > 10, "%d monsters" % monsters)
	await admin(A, "/spawn rat 3")
	await wait_s(0.3)
	var rat := A.find_entity("m", "Rat")
	A.send({"t": Proto.C_FIGHT_MODE, "mode": "stand"})
	await wait_until(func(): return str(A.me().get("fight_mode", "")) == "stand", 3.0)
	check("15 stand mode selected", str(A.me().get("fight_mode", "")) == "stand")
	A.send({"t": Proto.C_FIGHT_MODE, "mode": "chase"})
	await wait_until(func(): return str(A.me().get("fight_mode", "")) == "chase", 3.0)
	var xp0 := int(A.me().get("xp", 0))
	var sword_pct0 := A.skill_pct("sword") + A.skill("sword") * 1000
	var hits0 := A.count(Proto.S_FX)
	A.send({"t": Proto.C_TARGET, "id": int(rat["id"])})
	check("14 select monster (server-validated target)", await wait_until(func(): return A.state.target_id == int(rat["id"]), 3.0))
	# 17: a spell from a hotkey (D-077: spells are cast by id, as the hotkey bar does; typed
	# words are plain chat). Bruise Bane, the warrior's self heal: mana, cooldown, range.
	await wait_s(0.3)
	var mana_a := int(A.me().get("mana", 0))
	var fx_a := _spell_fx(A, "bruise_bane")
	A.send({"t": Proto.C_CAST, "spell": "bruise_bane", "target": 0})
	var cast_ok := await wait_until(func(): return _spell_fx(A, "bruise_bane") > fx_a, 3.0)
	check("17 spell cast from a hotkey (C_CAST by id)", cast_ok)
	await wait_until(func(): return int(A.me().get("mana", 0)) < mana_a, 2.0)   # the self state comes after the effect
	var spent := mana_a - int(A.me().get("mana", 0))
	check("17a hotkey cast spends the spell's mana", cast_ok and spent >= 8 and spent <= 10, "%d mana spent (10, less any regeneration tick)" % spent)
	var notes := A.count(Proto.S_NOTICE)
	A.send({"t": Proto.C_CAST, "spell": "bruise_bane", "target": 0})
	await wait_until(func(): return A.count(Proto.S_NOTICE) > notes, 2.0)
	var ex = A.last(Proto.S_NOTICE)
	check("17b same hotkey during the cooldown: exhausted", ex != null and str(ex.get("text", "")).contains("exhausted") and _spell_fx(A, "bruise_bane") == fx_a + 1)
	# a creature past Crushing Blow's reach but inside targeting range (12): one in view, or a
	# rat spawned next to A, then A steps 8 tiles away along the path (and comes back after)
	var reach: int = GameData.get_instance().spells["crushing_blow"].range_tiles
	var back := A.pos()
	var far := {}
	for e in A.state.entities.values():
		var dd := GridUtil.dist(A.pos(), Vector2i(int(e.get("x", 0)), int(e.get("y", 0))))
		if str(e.get("k", "")) == "m" and dd > reach + 1 and dd <= 11:
			far = e
			break
	if far.is_empty():
		await admin(A, "/spawn rat 1")
		await wait_s(0.3)
		var nearest := {}
		for e in A.state.entities.values():
			if str(e.get("k", "")) == "m" and (nearest.is_empty() or GridUtil.dist(A.pos(), Vector2i(int(e["x"]), int(e["y"]))) < GridUtil.dist(A.pos(), Vector2i(int(nearest["x"]), int(nearest["y"])))):
				nearest = e
		if not nearest.is_empty():
			await tp(A, A.state.map_id, int(nearest["x"]) + reach + 3, int(nearest["y"]))
			await wait_s(0.3)
			if A.state.entities.has(int(nearest["id"])) and GridUtil.dist(A.pos(), Vector2i(int(A.state.entities[int(nearest["id"])]["x"]), int(A.state.entities[int(nearest["id"])]["y"]))) > reach:
				far = A.state.entities[int(nearest["id"])]
	if not far.is_empty():
		await admin(A, "/freeze")             # the far monster must not walk into range while we wait
		notes = A.count(Proto.S_NOTICE)
		await wait_s(2.1)                      # attack-group cooldown of the previous casts
		A.send({"t": Proto.C_CAST, "spell": "crushing_blow", "target": int(far["id"])})
		# other notices (an achievement for the rat) may arrive meanwhile: look for the refusal
		var refused := func() -> String:
			var seen := 0
			for m in A.inbox:
				if m["t"] == Proto.S_NOTICE:
					seen += 1
					var tx := str(m.get("text", ""))
					if seen > notes and (tx.contains("range") or tx.contains("sight")):
						return tx
			return ""
		await wait_until(func(): return refused.call() != "", 3.0)
		if refused.call() == "":
			for m in A.inbox:
				if m["t"] == Proto.S_NOTICE: print("    diag17c: ", m)
		check("17c hotkey target out of range is refused by the server", refused.call() != "", refused.call())
		await admin(A, "/freeze")             # monsters move again
		if A.pos() != back:
			await tp(A, A.state.map_id, back.x, back.y)
	else:
		check("17c hotkey target out of range is refused by the server", false, "no far monster in view")
	await wait_s(0.45)
	var local0 := A.count(Proto.S_MSG)
	A.send({"t": Proto.C_CHAT, "ch": "local", "text": "vaen min"})
	await wait_until(func(): return A.count(Proto.S_MSG) > local0, 3.0)
	var said = A.last(Proto.S_MSG)
	check("17d typed words are plain chat, no spell", said != null and str(said.get("ch", "")) == "local" and _spell_fx(A, "bruise_bane") == fx_a + 1)
	var killed := await wait_until(func(): return not A.state.entities.has(int(rat["id"])), 25.0)
	check("16 auto-attack rounds happened", A.count(Proto.S_FX) > hits0)
	check("20 monster killed", killed)
	await wait_s(0.3)
	check("21 XP gained", int(A.me().get("xp", 0)) > xp0, "%d -> %d" % [xp0, int(A.me().get("xp", 0))])
	check("23 corpse appeared", not A.find_entity("c").is_empty())
	# kill the rest (quest needs 8) â€” quick loot every corpse
	var gold_before_loot := int(A.state.inv.get("gold", 0))
	var inv_before_loot := (A.state.inv.get("items", []) as Array).duplicate(true)
	await admin(A, "/spawn rat 8")
	var kills := 1
	for i in 12:
		var r := A.find_entity("m", "Rat")
		if r.is_empty() or GridUtil.dist(A.pos(), Vector2i(int(r["x"]), int(r["y"]))) > 8:
			break
		if await kill_target(A, int(r["id"]), 20.0):
			kills += 1
			await wait_s(0.3)
			A.send({"t": Proto.C_QUICK_LOOT})
		if kills >= 9: break
	await wait_s(0.5)
	check("22 weapon skill progressed (over the hunt)", A.skill_pct("sword") + A.skill("sword") * 1000 > sword_pct0, "sword %d %d%%" % [A.skill("sword"), A.skill_pct("sword")])
	var looted := int(A.state.inv.get("gold", 0)) > gold_before_loot or (A.state.inv.get("items", []) as Array) != inv_before_loot
	check("24 quick-loot corpses", looted, "gold %d -> %d" % [gold_before_loot, int(A.state.inv.get("gold", 0))])
	await admin(A, "/spawn wolf 2")
	for i in 2:
		var w0 := A.find_entity("m", "Wolf")
		if not w0.is_empty(): await kill_target(A, int(w0["id"]), 25.0)
	var took_dmg := false
	for m in A.inbox:
		if m["t"] == Proto.S_FX and m["type"] == "hit" and int(m.get("dst", 0)) == A.state.player_id: took_dmg = true
	var blocks := 0
	for m in A.inbox:
		if m["t"] == Proto.S_FX and m["type"] == "block" and int(m.get("dst", 0)) == A.state.player_id: blocks += 1
	check("18 received damage (server-side hits on player)", took_dmg, "blocked hits %d" % blocks)
	var pots1 := item_count(A, "health_potion") + item_count(A, "strong_health_potion")
	A.send({"t": Proto.C_USE_ITEM, "item": "health_potion"})
	check("19 potion used", await wait_until(func(): return item_count(A, "health_potion") + item_count(A, "strong_health_potion") < pots1, 5.0))
	A.send({"t": Proto.C_ANALYZER_GET, "party": false})
	await wait_until(func(): return A.state.analyzer.has("personal"), 5.0)
	var an: Dictionary = A.state.analyzer.get("personal", {})
	check("25 hunt analyzer: kills, xp, xp/h, supplies", int(an.get("kill_count", 0)) >= 8 and int(an.get("xp", 0)) > 0 and int(an.get("xp_h", 0)) > 0 and int(an.get("supply_cost", 0)) > 0, "kills %d xp %d xp/h %d supplies %d balance %d" % [int(an.get("kill_count", 0)), int(an.get("xp", 0)), int(an.get("xp_h", 0)), int(an.get("supply_cost", 0)), int(an.get("balance", 0))])

	# 26: respawn of a spawn-zone monster
	var sp_center := Vector2i(32, 24)
	await tp(A, "greenwood", 32, 29)
	await wait_s(0.2)
	var near0 := A.find_entity("m", "Rat")
	var cd0 := GridUtil.dist(Vector2i(int(near0.get("x", 0)), int(near0.get("y", 0))), A.pos())
	var extra_id := -1
	if near0.is_empty() or cd0 > 4:
		# wandering rats can all be outside the 5-tile aggro radius: put one in range
		await admin(A, "/spawn rat 1")
		await wait_s(0.3)
		near0 = A.find_entity("m", "Rat")
		extra_id = int(near0.get("id", -1))     # admin rat: never respawns, keep it out of check 26
		cd0 = GridUtil.dist(Vector2i(int(near0.get("x", 0)), int(near0.get("y", 0))), A.pos())
	await wait_s(2.5)
	var near1: Dictionary = A.state.entities.get(int(near0.get("id", 0)), {})
	var cd1 := GridUtil.dist(Vector2i(int(near1.get("x", 0)), int(near1.get("y", 0))), A.pos()) if not near1.is_empty() else 99
	check("monsters acquire and chase the player", cd1 < cd0 or (cd1 <= 1 and not near1.is_empty()), "distance %d -> %d" % [cd0, cd1])
	var before := rats_near(A, sp_center, 6)
	var zr := {}
	for e in A.state.entities.values():
		if str(e.get("n", "")) == "Rat" and int(e["id"]) != extra_id and GridUtil.dist(Vector2i(int(e["x"]), int(e["y"])), sp_center) <= 6:
			zr = e
	var respawned := false
	var after_kill := -1
	if not zr.is_empty():
		await kill_target(A, int(zr["id"]), 20.0)
		await tp(A, "greenwood", 10, 31)
		after_kill = rats_near(A, sp_center, 6)
		respawned = await wait_until(func(): return rats_near(A, sp_center, 6) > after_kill, 45.0)
	if not respawned:
		await admin(A, "/spawninfo")
		print("    spawninfo: ", A.last(Proto.S_MSG)["text"], "  rats near: ", rats_near(A, sp_center, 6), " after_kill ", after_kill)
	check("26 respawn observed", respawned, "rats near spawn before %d" % before)

	# 27 (part 2): complete quest
	await tp(A, "town", 31, 21)
	await wait_s(0.3)
	elsa = A.find_entity("n", "Elsa")
	A.send({"t": Proto.C_QUEST_TURN_IN, "npc": int(elsa.get("id", 0)), "quest": "rat_problem"})
	check("27 quest completed", await wait_until(func(): return _quest_state(A, "rat_problem") == "done", 5.0))

	# 28-30: back in city, sell loot, store items
	await tp(A, "town", 30, 13)
	brom = A.find_entity("n", "Brom")
	var sell_id := "rat_tail" if item_count(A, "rat_tail") > 0 else "health_potion"
	var g1 := int(A.state.inv.get("gold", 0))
	A.send({"t": Proto.C_SHOP_SELL, "npc": int(brom["id"]), "item": sell_id, "count": 1})
	check("29 sell loot", await wait_until(func(): return int(A.state.inv.get("gold", 0)) > g1, 5.0), "%s: gold %d -> %d" % [sell_id, g1, int(A.state.inv.get("gold", 0))])
	await tp(A, "town", 42, 27)
	var depot := {}
	for e in A.state.entities.values():
		if str(e.get("obj", "")) == "depot" and GridUtil.dist(A.pos(), Vector2i(int(e["x"]), int(e["y"]))) <= 1: depot = e
	A.send({"t": Proto.C_STORAGE_OPEN, "obj": int(depot.get("id", 0))})
	await wait_until(func(): return not A.state.storage.is_empty(), 5.0)
	A.send({"t": Proto.C_STORAGE_DEPOSIT, "inv": 0, "count": 1})
	check("30 store items in depot", await wait_until(func(): return (A.state.storage.get("items", []) as Array).size() > 0, 5.0))

	# 31-32: training dummy
	await tp(A, "town", 14, 32)
	var oren := A.find_entity("n", "Oren")
	A.send({"t": Proto.C_SHOP_BUY, "npc": int(oren.get("id", 0)), "item": "training_sword", "count": 1})
	await wait_until(func(): return item_count(A, "training_sword") == 1, 5.0)
	await tp(A, "town", 14, 28)
	var dummy := {}
	for e in A.state.entities.values():
		if str(e.get("obj", "")) == "training_dummy" and GridUtil.dist(A.pos(), Vector2i(int(e["x"]), int(e["y"]))) <= 1: dummy = e
	var ti := -1
	items = A.state.inv.get("items", [])
	for i in items.size():
		if items[i]["id"] == "training_sword": ti = i
	var tr0 := A.skill_pct("sword") + A.skill("sword") * 1000
	A.send({"t": Proto.C_TRAIN_START, "obj": int(dummy.get("id", 0)), "inv": ti})
	check("31 training dummy started", await wait_until(func(): return not A.state.training.is_empty(), 5.0))
	await wait_s(4.4)
	check("31b charges consumed", int(A.state.training.get("charges", 300)) <= 298, "charges %d" % int(A.state.training.get("charges", 0)))
	check("32 skill gained by training", A.skill_pct("sword") + A.skill("sword") * 1000 > tr0 or A.count(Proto.S_TRAINING) >= 2)
	await walk(A, Fe4rConst.Dir.DOWN, 0.3)
	check("31c moving cancels training", await wait_until(func(): return A.state.training.is_empty(), 3.0))

	# 33-36: offline training, logout, login, offline progress
	var lvl_sword := A.skill("sword")
	await tp(A, "town", 21, 32)
	var statue := {}
	for e in A.state.entities.values():
		if str(e.get("obj", "")) == "training_statue": statue = e
	check("battle lock expires before offline training", await wait_until(func(): return not bool(A.me().get("battle", true)), 75.0))
	await admin(A, "/premium 24")                # the statue is a Premium benefit (D-104)
	await admin(A, "/offline 240")
	A.send({"t": Proto.C_OFFLINE_TRAIN, "obj": int(statue.get("id", 0)), "skill": "sword"})
	check("33-34 offline training started, logged out", await wait_until(func(): return A.count(Proto.S_LOGGED_OUT) > 0, 5.0))
	check("35 enter again", await enter(A, "Alda Stone"))
	await wait_until(func(): return A.count(Proto.S_OFFLINE_REPORT) > 0, 5.0)
	var rep = A.last(Proto.S_OFFLINE_REPORT)
	var tr_rep: Dictionary = rep.get("report", {}).get("training", {}) if rep else {}
	check("36 offline progress received (server-computed)", int(tr_rep.get("trained_min", 0)) >= 240 and A.skill("sword") > lvl_sword, "trained %s min, sword %d -> %d" % [tr_rep.get("trained_min", "?"), lvl_sword, A.skill("sword")])

	# 39-46: party, shared xp, follow, party analyzer
	await admin(A, "/level 16")
	await admin(B, "/level 16")
	await admin(B, "/premium 24")                # A has Premium (statue): same stamina bonus for an equal split (D-104)
	await tp(B, "town", 18, 12)
	await wait_s(0.5)
	var b_ent := A.find_entity("p", "Brenna")
	A.send({"t": Proto.C_PARTY_INVITE, "id": int(b_ent.get("id", 0))})
	check("39 invite to party", await wait_until(func(): return B.count(Proto.S_PARTY_INVITE) > 0, 5.0))
	B.send({"t": Proto.C_PARTY_ACCEPT, "id": A.state.player_id})
	check("40 party accepted", await wait_until(func(): return A.state.party != null and (A.state.party["members"] as Array).size() == 2, 5.0))
	check("41 party list shown (both)", await wait_until(func(): return A.state.party_list.size() == 2 and B.state.party_list.size() == 2, 5.0))
	A.send({"t": Proto.C_PARTY_SHARED, "on": true})
	check("42 shared XP enabled", await wait_until(func(): return A.state.party != null and bool(A.state.party.get("shared_enabled", false)), 5.0), str(A.state.party.get("shared_state", "")) if A.state.party else "")
	await tp(A, "greenwood", 44, 31)
	await tp(B, "greenwood", 45, 31)
	await admin(A, "/spawn wolf 4")
	await wait_s(0.3)
	var bxp0 := int(B.me().get("xp", 0))
	var axp0 := int(A.me().get("xp", 0))
	var active_seen := false
	var equal_split := false
	for i in 4:
		var w := A.find_entity("m", "Wolf")
		if w.is_empty(): break
		B.send({"t": Proto.C_TARGET, "id": int(w["id"])})
		var ax := int(A.me().get("xp", 0))
		var bx := int(B.me().get("xp", 0))
		var was_active := A.state.party != null and str(A.state.party.get("shared_state", "")) == "ENABLED_ACTIVE"
		await kill_target(A, int(w["id"]), 25.0)
		await wait_s(0.4)
		if was_active:
			active_seen = true
			var ga := int(A.me().get("xp", 0)) - ax
			var gb := int(B.me().get("xp", 0)) - bx
			if ga > 0 and ga == gb: equal_split = true
		if equal_split: break
	check("43 hunting together, shared XP became ACTIVE", active_seen, str(A.state.party.get("shared_reasons", [])) if A.state.party else "")
	check("44 shared XP received by both (equal split while ACTIVE)", equal_split and int(B.me().get("xp", 0)) > bxp0 and int(A.me().get("xp", 0)) > axp0, "A +%d  B +%d" % [int(A.me().get("xp", 0)) - axp0, int(B.me().get("xp", 0)) - bxp0])
	await tp(A, "greenwood", 40, 31)
	await tp(B, "greenwood", 38, 31)
	B.send({"t": Proto.C_TARGET, "id": 0})
	B.send({"t": Proto.C_FOLLOW, "id": A.state.player_id})
	await wait_until(func(): return B.state.follow_id == A.state.player_id, 3.0)
	await walk(A, Fe4rConst.Dir.RIGHT, 2.0)
	await wait_s(1.5)
	var fd := GridUtil.dist(B.pos(), A.pos())
	check("45 follow party member", B.state.follow_id == A.state.player_id and fd <= 2, "distance %d" % fd)
	B.send({"t": Proto.C_FOLLOW, "id": 0})
	A.send({"t": Proto.C_ANALYZER_GET, "party": true})
	await wait_until(func(): return A.state.analyzer.has("party"), 5.0)
	var pa: Dictionary = A.state.analyzer.get("party", {})
	check("46 party hunt analyzer", (pa.get("members", []) as Array).size() == 2 and int(pa.get("total", {}).get("xp", 0)) > 0, "total xp %d" % int(pa.get("total", {}).get("xp", 0)))

	# 47-49: cave, dungeon, boss
	await tp(A, "mossy_cave", 6, 22)
	check("47a entered cave", A.state.map_id == "mossy_cave")
	await tp(A, "ashen_dungeon", 6, 5)
	check("47b entered dungeon", A.state.map_id == "ashen_dungeon")
	await admin(A, "/level 40")
	await admin(A, "/skill sword 80")
	await admin(A, "/skill shielding 70")
	await admin(B, "/level 40")
	# the only way in: both stand on the lever plates (A on plate 1) and A pulls (docs/BOSSES.md);
	# since Update 2.0 (D-084) the Orc Chief's lever stands in the Orc Fortress's lever room
	await tp(A, "orc_fortress", 65, 8)
	await admin(A, "/freeze")                 # the dungeon's monsters must not stand on the plates
	await admin(A, "/kill 8")
	await tp(B, "orc_fortress", 71, 6)
	await tp(A, "orc_fortress", 72, 6)
	await wait_s(0.5)
	var lever := A.find_entity("o", "Boss Lever")
	check("48a boss lever in front of the plates", not lever.is_empty())
	if not lever.is_empty():
		A.send({"t": Proto.C_BOSS_LEVER, "obj": int(lever["id"])})
	await wait_s(1.0)
	await admin(A, "/freeze")                 # monsters move again for the fight
	check("48c the group went in through the lever", A.state.map_id == "orc_lair" and B.state.map_id == "orc_lair",
		"A %s %s, B %s %s" % [A.state.map_id, A.pos(), B.state.map_id, B.pos()])
	var chief := A.find_entity("m", "Orc Chief")
	check("48 boss present in boss room", not chief.is_empty() and bool(chief.get("boss", false)) and int(chief.get("sz", 0)) == 32)
	var boss_dead := false
	if not chief.is_empty():
		# Update 2.1 (D-087): the chief has 4200 HP (+60% for the second player) and three phases;
		# the fight starts at 40% so the network test sees phases 2 and 3 in its two minutes
		await admin(A, "/bosshp 40")
		A.send({"t": Proto.C_TARGET, "id": int(chief["id"])})
		B.send({"t": Proto.C_FRIENDLY_TARGET, "id": A.state.player_id})
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 120000:
			await wait_s(1.6)
			if not A.state.entities.has(int(chief["id"])):
				boss_dead = true
				break
			if A.state.target_id == 0:
				A.send({"t": Proto.C_TARGET, "id": int(chief["id"])})
			B.send({"t": Proto.C_CAST, "spell": "mend_ally", "target": A.state.player_id})
			if int(A.me().get("hp", 0)) < int(A.me().get("max_hp", 1)) / 2:
				A.send({"t": Proto.C_USE_ITEM, "item": "health_potion"})
	if not boss_dead:
		var ch2: Dictionary = A.state.entities.get(int(chief.get("id", 0)), {})
		print("    diag: A map=%s hp=%s/%s deaths=%d chief_hp=%s%% target=%d B hp=%s map=%s" % [A.state.map_id, A.me().get("hp"), A.me().get("max_hp"), A.count(Proto.S_DEATH), ch2.get("hp", "?"), A.state.target_id, B.me().get("hp"), B.state.map_id])
	check("48b boss defeated", boss_dead)
	var phases := 0
	var marks := 0
	for m in A.inbox:
		if m["t"] == Proto.S_FX and m["type"] == "boss_phase": phases += 1
		if m["t"] == Proto.S_FX and m["type"] == "tg": marks += 1
	check("48e boss phases and marked skills reach the client", phases >= 1 and marks >= 1, "%d phase banners, %d marked skills" % [phases, marks])
	# multiplayer: the healer's hotkey spell on A was seen by A (cast by id from another client)
	var b_heals := 0
	for m in A.inbox:
		if m["t"] == Proto.S_FX and m["type"] == "spell" and str(m.get("spell", "")) == "mend_ally" and int(m.get("src", 0)) == B.state.player_id:
			b_heals += 1
	check("48d other player's hotkey spell synced to this client", b_heals > 0, "%d heals seen" % b_heals)
	await wait_s(0.5)
	A.send({"t": Proto.C_QUICK_LOOT})
	await wait_until(func(): return item_count(A, "chief_signet") > 0, 5.0)
	if item_count(A, "chief_signet") == 0:
		var bc := A.find_entity("c", "Orc Chief")
		if not bc.is_empty():
			await tp(A, "orc_lair", int(bc["x"]), int(bc["y"]))
			A.send({"t": Proto.C_QUICK_LOOT})
			await wait_until(func(): return item_count(A, "chief_signet") > 0, 5.0)
	check("49 boss loot received", item_count(A, "chief_signet") > 0)

	# reconnection: drop connection while battle-locked, reconnect re-attaches
	A.net.close()
	await wait_s(1.0)
	check("reconnect: login again", await connect_bot(A, "admin", false))
	check("reconnect: re-attached to lingering character", await enter(A, "Alda Stone") and A.state.map_id == "orc_lair")

	# charms (D-045): unlock and bind over the real network; checked again after the restart
	await admin(A, "/bestiary orc_chief")
	await admin(A, "/charmpts 100")
	A.send({"t": Proto.C_CHARM_UNLOCK, "charm": "mirror_ward"})
	await wait_s(0.4)
	A.send({"t": Proto.C_CHARM_ASSIGN, "charm": "mirror_ward", "monster": "orc_chief"})
	await wait_until(func(): return A.state.bestiary.get("charms", {}).get("assigned", {}).get("mirror_ward", "") == "orc_chief", 5.0)
	check("charm unlocked and bound to a completed creature", A.state.bestiary.get("charms", {}).get("assigned", {}).get("mirror_ward", "") == "orc_chief")

	# 50-52: logout, server restart, relog, persistence
	var snap := {"level": int(A.me().get("level", 0)), "sword": A.skill("sword"), "gold": int(A.state.inv.get("gold", 0)),
		"signet": item_count(A, "chief_signet"), "storage": 0}
	await tp(A, "town", 17, 12)
	await tp(B, "town", 18, 12)
	var lo_a0 := A.count(Proto.S_LOGGED_OUT)
	var lo_b0 := B.count(Proto.S_LOGGED_OUT)
	for b in [A, B]:
		var n: int = b.count(Proto.S_LOGGED_OUT)
		var t1 := Time.get_ticks_msec()
		while b.count(Proto.S_LOGGED_OUT) == n and Time.get_ticks_msec() - t1 < 75000:
			b.send({"t": Proto.C_LOGOUT})
			await wait_s(2.0)
	check("50 logout (after battle lock)", A.count(Proto.S_LOGGED_OUT) > lo_a0 and B.count(Proto.S_LOGGED_OUT) > lo_b0)
	A.net.close()
	B.net.close()
	if external == "":
		stop_server()
		await wait_s(1.0)
		start_server()
		check("server restarted (same data dir)", server_pid > 0)
	A = TestBot.new("A2")
	check("51 relog after restart", await connect_bot(A, "admin", false) and await enter(A, "Alda Stone"))
	await wait_s(0.5)
	var ok: bool = int(A.me().get("level", 0)) == snap["level"] and A.skill("sword") == snap["sword"] and int(A.state.inv.get("gold", 0)) == snap["gold"] and item_count(A, "chief_signet") == snap["signet"]
	check("52 persistence: level, skills, gold, inventory", ok, "%s vs level %d sword %d gold %d signet %d" % [snap, int(A.me().get("level", 0)), A.skill("sword"), int(A.state.inv.get("gold", 0)), item_count(A, "chief_signet")])
	A.send({"t": Proto.C_QUEST_LOG})
	await wait_until(func(): return A.state.quests.size() > 0, 3.0)
	var qdone := false
	for q in A.state.quests:
		if q["id"] == "rat_problem" and q["state"] == "done": qdone = true
	check("52b persistence: quests", qdone)
	A.send({"t": Proto.C_BESTIARY_GET})
	await wait_until(func(): return not A.state.bestiary.is_empty(), 3.0)
	var ch: Dictionary = A.state.bestiary.get("charms", {})
	check("52c persistence: charms", ch.get("unlocked", []).has("mirror_ward") and ch.get("assigned", {}).get("mirror_ward", "") == "orc_chief", str(ch))
	A.net.close()
	stop_server()

	var failed := 0
	for r in results:
		if not r[1]: failed += 1
	print("\n== %d checks, %d failed, %.0f s ==" % [results.size(), failed, (Time.get_ticks_msec() - t_start) / 1000.0])
	quit(1 if failed > 0 else 0)

## The state of one quest in the client's log ("" when it is not there). New characters
## already carry Chapter I's first quest, so the log is not just the quest the test took.
func _quest_state(c, qid: String) -> String:
	for q in c.state.quests:
		if str(q.get("id", "")) == qid:
			return str(q.get("state", ""))
	return ""
