extends Node
class_name E2EDriver
## End-to-end scenarios that play through the REAL client: the HUD's tap path
## (`hud.on_tile_tapped`, the same call a mouse or finger tap ends in), real mouse clicks on the
## window buttons (Accept, Turn in, Take all, Invite...) and waits on the state the server sends,
## never on fixed timers. GM chat commands are used only to travel (/goto) and, where a
## scenario says so, to set up an edge case; they never touch quests, flags or puzzle state.
##
## Started by the client with --e2e=res://tests/e2e/<scenario>.gd (debug builds only), with
## --e2e-out=<dir> for the log, the result JSON and the screenshots.

var gc                                   # the GameClient
var out_dir := ""
var results: Array = []                  # {name, ok, detail}
var notices: Array = []                  # [ms, text, kind]
var reads: Array = []                    # [ms, title, text] (signs, gauges)
var log_lines: PackedStringArray = []
var _t0 := 0

func _ready() -> void:
	_t0 = Time.get_ticks_msec()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--e2e-out="):
			out_dir = a.get_slice("=", 1)
	if out_dir == "":
		out_dir = OS.get_user_data_dir().path_join("e2e")
	DirAccess.make_dir_recursive_absolute(out_dir)
	gc.state.notice.connect(func(t, k): notices.append([Time.get_ticks_msec(), t, k]); say("NOTICE[%s] %s" % [k, t]))
	gc.state.changed.connect(func(w):
		if w == "read":
			reads.append([Time.get_ticks_msec(), str(gc.state.reading.get("title", "")), str(gc.state.reading.get("text", ""))])
			say("READ %s: %s" % [gc.state.reading.get("title", ""), gc.state.reading.get("text", "")]))
	gc.state.chat.connect(func(l):
		if str(l.get("ch", "")) == "system": say("SYS %s" % l.get("text", "")))
	_main.call_deferred()

func _main() -> void:
	if not await wait(func(): return gc.state.in_game and gc.hud != null and gc.state.player_id != 0, 60, "in game"):
		finish(); return
	await frames(30)
	for w in ["whatsnew", "daily"]:                # the login pop-ups would cover the captures
		if gc.hud.windows.has(w):
			gc.hud.close_window(gc.hud.windows[w])
	await frames(5)
	await ensure_chase()
	await run()
	finish()

## The scenario (subclasses).
func run() -> void:
	pass

# ---- bookkeeping ------------------------------------------------------------------------
func say(s: String) -> void:
	var line := "[%7.1f] %s" % [(Time.get_ticks_msec() - _t0) / 1000.0, s]
	print("E2E ", line)
	log_lines.append(line)
	if out_dir != "" and (line.contains("PASS ") or line.contains("FAIL ")):
		# written as it goes: the client's stdout is buffered when redirected to a file
		var lf := FileAccess.open(out_dir.path_join("e2e.log"), FileAccess.WRITE)
		if lf:
			lf.store_string("
".join(log_lines))
			lf.close()

func check(name: String, ok: bool, detail := "") -> bool:
	results.append({"name": name, "ok": ok, "detail": detail, "t": (Time.get_ticks_msec() - _t0) / 1000.0})
	say("%s %s %s" % ["PASS" if ok else "FAIL", name, detail])
	return ok

func finish() -> void:
	var fails := results.filter(func(r): return not r["ok"]).size()
	var f := FileAccess.open(out_dir.path_join("result.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"results": results, "notices": notices, "reads": reads,
		"pass": results.size() - fails, "fail": fails}, "  "))
	f.close()
	var lf := FileAccess.open(out_dir.path_join("e2e.log"), FileAccess.WRITE)
	lf.store_string("\n".join(log_lines))
	lf.close()
	say("DONE pass=%d fail=%d" % [results.size() - fails, fails])
	await frames(5)
	gc.get_tree().quit(1 if fails > 0 else 0)

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	gc.get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	say("SHOT " + name)

# ---- waiting ----------------------------------------------------------------------------
func frames(n: int) -> void:
	for i in n:
		await gc.get_tree().process_frame

func sleep(sec: float) -> void:
	await gc.get_tree().create_timer(sec).timeout

## Waits until `cond` is true (checked every frame). False and a FAIL line on timeout.
func wait(cond: Callable, timeout: float, what: String) -> bool:
	var end := Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await gc.get_tree().process_frame
	check("wait: " + what, false, "timeout %.0fs" % timeout)
	return false

## The first notice after `mark` (a notices.size()) that contains `part`, or "".
func notice_since(mark: int, part: String) -> String:
	for i in range(mark, notices.size()):
		if str(notices[i][1]).contains(part):
			return str(notices[i][1])
	return ""

func wait_notice(mark: int, part: String, timeout := 8.0) -> String:
	var got := [""]
	await wait(func(): got[0] = notice_since(mark, part); return got[0] != "", timeout, "notice '%s'" % part)
	return got[0]

# ---- the player -------------------------------------------------------------------------
func me() -> Vector2i:
	return gc.state.my_tile()

func count(item: String) -> int:
	return gc.state.item_count(item)

func quest(qid: String) -> Dictionary:
	for q in gc.state.quests:
		if str(q.get("id", "")) == qid:
			return q
	return {}

func quest_state(qid: String) -> String:
	var q := quest(qid)
	return str(q.get("state", "none")) if not q.is_empty() else "none"

## GM chat (travel / declared setup only).
func gm(line: String) -> void:
	say("GM " + line)
	gc.send({"t": Proto.C_CHAT, "ch": "local", "text": line})
	await sleep(0.8)                     # chat is rate limited: lines sent together are dropped

## Travel with /goto and wait until the client is drawn there.
func travel(x: int, y: int, map_id: String) -> bool:
	await gm("/goto %d %d %s" % [x, y, map_id])
	var ok := await wait(func(): return gc.state.map_id == map_id and GridUtil.dist(me(), Vector2i(x, y)) <= 3, 20, "travel to %s %d,%d" % [map_id, x, y])
	await frames(20)
	return ok

## A real tap on a map tile (the HUD's tap path: walk there, or use / talk / attack what is on it).
func tap(x: int, y: int) -> void:
	say("TAP %d,%d" % [x, y])
	gc.hud.on_tile_tapped(Vector2i(x, y))

## Walk by tapping and wait until standing within `r` tiles of the tile.
func walk_to(x: int, y: int, r := 0, timeout := 25.0) -> bool:
	tap(x, y)
	return await wait(func(): return GridUtil.dist(me(), Vector2i(x, y)) <= r, timeout, "walk to %d,%d" % [x, y])

## Taps an object and waits for the server's answer (a notice or a read window).
const UNRELATED := ["Bestiary:", "Achievement:", "Looted", "You advanced", "Level ", "You gained", "Charm", "Bosstiary"]

func _unrelated(t: String) -> bool:
	for u in UNRELATED:
		if t.begins_with(u):
			return true
	return false

## A walk to a far object can be cut short (a monster attacks and Chase answers it): like a
## player, tap again (three tries) before calling it a failure; a screenshot shows why.
func use(x: int, y: int, timeout := 10.0) -> String:
	var mn := notices.size()
	var mr := reads.size()
	var got := [""]
	var per := maxf(timeout / 3.0, 6.0)
	for attempt in 3:
		tap(x, y)
		var end := Time.get_ticks_msec() + int(per * 1000.0)
		while Time.get_ticks_msec() < end:
			while notices.size() > mn and _unrelated(str(notices[mn][1])):
				mn += 1                       # the bestiary, loot or XP may speak at the same time
			if notices.size() > mn:
				got[0] = str(notices[mn][1]); return got[0]
			if reads.size() > mr:
				got[0] = "READ: " + str(reads[mr][2]); return got[0]
			await gc.get_tree().process_frame
		say("no answer from %d,%d (try %d), me at %s target %d" % [x, y, attempt + 1, me(), gc.state.target_id])
		await clear_around(2)                 # boxed in by attackers: fight them first
	await shot("noanswer_%d_%d" % [x, y])
	check("wait: answer from object %d,%d" % [x, y], false, "3 taps, no answer")
	return got[0]

# ---- buttons (real mouse clicks) ----------------------------------------------------------
## Visible buttons in tree order; `after` = only those after a Label containing that text.
func find_button(text: String, after := "") -> Button:
	var all: Array = []
	_flat(gc.ui, all)
	var armed := after == ""
	for c in all:
		if not armed and c is Label and str(c.text).contains(after):
			armed = true
		if armed and c is Button and c.is_visible_in_tree() and str(c.text).strip_edges() == text and not c.disabled:
			return c
	return null

func _flat(root: Node, outl: Array) -> void:
	for c in root.get_children():
		outl.append(c)
		_flat(c, outl)

## Clicks a visible button with a real mouse press/release at its centre.
func press(text: String, after := "", timeout := 8.0) -> bool:
	var b: Array = [null]
	if not await wait(func(): b[0] = find_button(text, after); return b[0] != null, timeout, "button '%s'%s" % [text, (" after '%s'" % after) if after != "" else ""]):
		return false
	var btn: Button = b[0]
	# a button below the fold of a scrolling list: scroll to it first, as a player would
	var p: Node = btn.get_parent()
	while p != null and not (p is ScrollContainer):
		p = p.get_parent()
	if p is ScrollContainer:
		(p as ScrollContainer).ensure_control_visible(btn)
		await frames(4)
	# canvas -> viewport (UI layer) -> window pixels (content scale), where real clicks land
	var at: Vector2 = btn.get_viewport().get_screen_transform() * (btn.get_global_transform_with_canvas() * (btn.size / 2.0))
	if not Rect2(Vector2.ZERO, Vector2(gc.get_window().size)).has_point(at):
		check("button '%s' on screen" % text, false, "at %s, window %s" % [at, gc.get_window().size])
		return false
	say("CLICK '%s' at %s" % [text, at])
	gc._dev_mouse(at, true)
	await frames(2)
	gc._dev_mouse(at, false)
	await frames(6)
	return true

# ---- NPCs and quests ---------------------------------------------------------------------
func npc_entity(def_id: String) -> Dictionary:
	var nm: String = GameData.get_instance().npcs[def_id].name
	for e in gc.state.entities.values():
		if str(e.get("k", "")) == "n" and str(e.get("n", "")) == nm:
			return e
	return {}

## Taps the NPC (talks to it) and waits for its window.
func talk(def_id: String) -> bool:
	var e := npc_entity(def_id)
	if e.is_empty():
		return check("npc %s visible" % def_id, false)
	var id := int(e["id"])
	var reach: int = GameData.get_instance().npcs[def_id].talk_range
	tap(int(e["x"]), int(e["y"]))
	# the window answers this NPC and the character stands within its talk range (the server
	# checks the range again on Accept / Turn in)
	var ok := await wait(func():
		var n: Dictionary = gc.state.entities.get(id, {})
		return int(gc.state.npc.get("npc", 0)) == id and not n.is_empty() 			and GridUtil.dist(me(), Vector2i(int(n["x"]), int(n["y"]))) <= reach, 25, "npc window " + def_id)
	await frames(10)
	return ok

func accept(def_id: String, qid: String) -> bool:
	var name: String = GameData.get_instance().quests[qid].name
	if not await talk(def_id): return false
	if not await press("Quests"): return false
	if not await press("Accept", name): return false
	return await wait(func(): return quest_state(qid) == "active", 8, "quest %s active" % qid)

func turn_in(def_id: String, qid: String) -> bool:
	var name: String = GameData.get_instance().quests[qid].name
	if not await talk(def_id): return false
	if not await press("Quests"): return false
	if not await press("Turn in", name): return false
	return await wait(func(): return quest_state(qid) == "done", 8, "quest %s done" % qid)

func close_npc() -> void:
	if gc.state.npc.is_empty(): return
	await press("Bye", "", 3)
	await wait(func(): return gc.state.npc.is_empty(), 5, "npc window closed")
	await frames(5)

# ---- combat and loot ----------------------------------------------------------------------
## Fight mode Chase (the HUD's Chase / Stand control and its own handler): with Stand a player
## who targets a monster out of reach just waits, as in the real game.
func ensure_chase() -> void:
	if str(gc.state.me.get("fight_mode", "chase")) == "chase":
		return
	say("fight mode %s -> chase (HUD Chase / Stand)" % gc.state.me.get("fight_mode", ""))
	gc.hud._toggle_mode()
	await wait(func(): return str(gc.state.me.get("fight_mode", "")) == "chase", 5, "chase mode")

func nearest_monster(def_id: String, within := 12) -> Dictionary:
	var nm: String = GameData.get_instance().monsters[def_id].name
	var best := {}
	var bd := within + 1
	for e in gc.state.entities.values():
		if str(e.get("k", "")) != "m" or str(e.get("n", "")) != nm:
			continue
		var d := GridUtil.dist(me(), Vector2i(int(e["x"]), int(e["y"])))
		if d < bd:
			bd = d
			best = e
	return best

## Kills every monster within `r` tiles (whatever kind), as a player boxed in would.
func clear_around(r: int) -> void:
	for i in 12:
		var near := {}
		for e in gc.state.entities.values():
			if str(e.get("k", "")) == "m" and GridUtil.dist(me(), Vector2i(int(e["x"]), int(e["y"]))) <= r:
				near = e
				break
		if near.is_empty():
			return
		var did := ""
		for d in GameData.get_instance().monsters:
			if GameData.get_instance().monsters[d].name == str(near.get("n", "")):
				did = d
				break
		if did == "":
			return
		say("clearing %s next to me" % did)
		await kill(did, r)

## Attacks the nearest `def_id` by tapping it and waits until it is gone. Returns its last tile.
func kill(def_id: String, within := 12) -> Variant:
	var e := nearest_monster(def_id, within)
	if e.is_empty():
		return null
	var id := int(e["id"])
	var last := Vector2i(int(e["x"]), int(e["y"]))
	var end := Time.get_ticks_msec() + 45000
	tap(last.x, last.y)
	var retap := Time.get_ticks_msec() + 3000
	while gc.state.entities.has(id) and Time.get_ticks_msec() < end:
		var cur: Dictionary = gc.state.entities[id]
		last = Vector2i(int(cur["x"]), int(cur["y"]))
		if gc.state.target_id != id and Time.get_ticks_msec() > retap:
			tap(last.x, last.y)
			retap = Time.get_ticks_msec() + 3000
		await gc.get_tree().process_frame
	if gc.state.entities.has(id):
		say("could not kill %s %d" % [def_id, id])
		return null
	return last

## Opens the corpse at (about) `at` by tapping it and clicks Take all.
func loot_at(at: Vector2i) -> bool:
	var cid := [0]
	var empty := [false]
	if not await wait(func():
		for e in gc.state.entities.values():
			if str(e.get("k", "")) == "c" and GridUtil.dist(at, Vector2i(int(e["x"]), int(e["y"]))) <= 1:
				cid[0] = int(e["id"]); empty[0] = bool(e.get("empty", false)); return true
		return false, 4, "corpse at %s" % at):
		return false
	if empty[0]:
		return true                          # nothing dropped
	var c: Dictionary = gc.state.entities[cid[0]]
	gc.state.corpse = {}
	tap(int(c["x"]), int(c["y"]))
	if not await wait(func(): return not gc.state.corpse.is_empty() or not gc.state.entities.has(cid[0]), 15, "corpse window"):
		return false
	if gc.state.corpse.is_empty():
		return true
	if gc.state.corpse.get("items", []).is_empty() and int(gc.state.corpse.get("gold", 0)) == 0:
		return true
	var names: PackedStringArray = []
	for it in gc.state.corpse.get("items", []):
		names.append("%s x%d" % [it.get("id", "?"), int(it.get("count", 1))])
	say("CORPSE %s gold %d" % [", ".join(names), int(gc.state.corpse.get("gold", 0))])
	if not await press("Take all", "", 5):
		return false
	await frames(4)
	if gc.hud.windows.has("corpse"):          # the emptied corpse window would cover the map
		gc.hud.close_window(gc.hud.windows["corpse"])
	# Take all answers with a new corpse state: what is left (the loot list may keep some)
	await wait(func(): return gc.state.corpse.is_empty() or gc.state.corpse.get("items", []).size() < names.size() or names.is_empty(), 4, "corpse emptied")
	return true

## Hunts `def_id` around the current spot until `item` reaches `need` (real kills, real loot).
## No monster in sight for `idle_s`: walks to the spawn centre `home` and waits for respawns.
func hunt(def_id: String, item: String, need: int, home: Vector2i, timeout := 900.0) -> bool:
	var end := Time.get_ticks_msec() + int(timeout * 1000.0)
	var kills := 0
	while count(item) < need and Time.get_ticks_msec() < end:
		var at = await kill(def_id)
		if at == null:
			if GridUtil.dist(me(), home) > 2:
				tap(home.x, home.y)
			await sleep(1.5)
			continue
		kills += 1
		await loot_at(at)
		await frames(10)
		if gc.state.corpse.size() > 0:
			gc.state.corpse = {}
	say("hunt %s: %d kills, %s %d/%d" % [def_id, kills, item, count(item), need])
	return check("hunt %s for %s" % [def_id, item], count(item) >= need, "%d kills, have %d/%d" % [kills, count(item), need])
