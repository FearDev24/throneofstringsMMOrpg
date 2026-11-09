class_name QuestService
extends RefCounted
## Data-driven quests: kill / collect / reach / talk / deliver objectives, NPC givers, chains
## (`requires`), a separate turn-in NPC, items handed over on accept, daily cooldowns, rewards.
## Every step is validated here: the client only names the NPC and the quest.

var gs: GameServer
## Quest ids with a positional `reach` objective: only these are checked while a player walks.
var _pos_quests := {}

func _init(p_gs: GameServer) -> void:
	gs = p_gs
	for q in gs.data.quests.values():
		for o in q.objectives:
			if str(o.get("type", "")) == "reach" and o.has("pos"):
				_pos_quests[q.id] = true

func state_of(p: ServerPlayer, qid: String) -> String:
	return str(p.quests.get(qid, {}).get("state", "none"))

func progress(p: ServerPlayer, q: Defs.QuestDefinition, i: int) -> int:
	var o: Dictionary = q.objectives[i]
	match str(o.get("type", "")):
		"collect":
			return mini(gs.inventory.count_item(p, str(o["item"])), int(o.get("count", 1)))
		"flag":
			# a lasting flag earned in the world (a dungeon altar, a seal: DungeonService, D-084)
			return 1 if p.flags.has(str(o.get("flag", ""))) else 0
		_:
			return int(p.quests.get(q.id, {}).get("progress", {}).get(str(i), 0))

func needed(o: Dictionary) -> int:
	return 1 if str(o.get("type", "")) in ["reach", "talk", "flag"] else int(o.get("count", 1))

func is_complete(p: ServerPlayer, q: Defs.QuestDefinition) -> bool:
	for i in q.objectives.size():
		if progress(p, q, i) < needed(q.objectives[i]):
			return false
	return true

## Every quest in `requires` is done (chain steps stay hidden until then).
func is_unlocked(p: ServerPlayer, q: Defs.QuestDefinition) -> bool:
	for r in q.requires:
		if state_of(p, str(r)) != "done":
			return false
	return true

## Seconds until a finished repeatable quest can be taken again (wall clock, survives restarts).
func ready_in(p: ServerPlayer, q: Defs.QuestDefinition) -> int:
	if not q.repeatable or q.repeat_hours <= 0.0 or state_of(p, q.id) != "done":
		return 0
	var done_at := int(p.quests.get(q.id, {}).get("done_at", 0))
	return maxi(0, done_at + int(q.repeat_hours * 3600.0) - gs.unix_time())

func can_accept(p: ServerPlayer, q: Defs.QuestDefinition) -> bool:
	if q.paused:
		return false                # D-085: comes back with its boss's dungeon
	var st := state_of(p, q.id)
	if st == "active" or (st == "done" and not q.repeatable):
		return false
	return p.level >= q.level_req and is_unlocked(p, q) and ready_in(p, q) == 0

## Quests this NPC offers (once unlocked) plus the ones it takes back for another giver.
func npc_quest_list(p: ServerPlayer, npc: Defs.NpcDefinition) -> Array:
	var out: Array = []
	for q in gs.data.quests.values():
		var gives: bool = npc.quests.has(q.id) and q.giver == npc.id
		var takes: bool = q.ender() == npc.id and state_of(p, q.id) == "active"
		if not (gives or takes):
			continue
		var st := state_of(p, q.id)
		if st == "none" and (not is_unlocked(p, q) or q.paused):
			continue
		out.append({"id": q.id, "name": q.name, "description": q.description, "state": st, "kind": q.kind,
			"level_req": q.level_req, "can_accept": gives and can_accept(p, q), "ready_in": ready_in(p, q),
			"can_turn_in": q.ender() == npc.id and st == "active" and is_complete(p, q)})
	return out

## The NPC entity `npc_id` is `def_id`, on the player's map and within talk range.
func _npc_ok(p: ServerPlayer, npc_id: int, def_id: String) -> bool:
	var n = gs.world.get_creature(npc_id)
	return n is WorldEntities.ServerNpc and n.def.id == def_id and n.map_id == p.map_id and GridUtil.dist(n.pos, p.pos) <= n.def.talk_range

func accept(p: ServerPlayer, npc_id: int, qid: String) -> void:
	var q: Defs.QuestDefinition = gs.data.quests.get(qid)
	if q == null or not _npc_ok(p, npc_id, q.giver):
		gs.notice(p, "You cannot accept that here.", "error"); return
	var st := state_of(p, qid)
	if st == "active" or (st == "done" and not q.repeatable):
		gs.notice(p, "You already took that quest.", "error"); return
	if not is_unlocked(p, q):
		gs.anticheat(p, "quest accept before its chain step: %s" % qid)
		gs.notice(p, "You cannot accept that here.", "error"); return
	if ready_in(p, q) > 0:
		gs.notice(p, "Come back later for this task (%s)." % _fmt_wait(ready_in(p, q)), "error"); return
	if p.level < q.level_req:
		gs.notice(p, "You need level %d for this quest." % q.level_req, "error"); return
	var sim := p.inventory.duplicate(true)
	for it in q.start_items:
		if gs.inventory.add_to_list(sim, gs.inventory.slots(p), str(it["id"]), int(it.get("count", 1))) > 0:
			gs.notice(p, "Free some inventory space first.", "error"); return
	var times := int(p.quests.get(qid, {}).get("times", 0))
	p.quests[qid] = {"state": "active", "progress": {}}
	if times > 0:
		p.quests[qid]["times"] = times
	for it in q.start_items:
		gs.inventory.add_item(p, str(it["id"]), int(it.get("count", 1)))
		gs.system_msg(p, "You receive %s." % gs.data.item(str(it["id"])).name)
	if not q.start_items.is_empty():
		p.dirty_inv = true
	gs.system_msg(p, "Quest accepted: %s" % q.name)
	gs.player_sessions.save_player(p)
	_check_reach(p)
	send_log(p)
	gs.npcs.talk(p, npc_id, "quest", q.accept_text)

## A story quest of only conversations, complete, whose turn-in NPC is `npc_def_id` (D-133).
func auto_turn_in(p: ServerPlayer, npc_def_id: String) -> String:
	for qid in p.quests.keys():
		if state_of(p, qid) != "active":
			continue
		var q: Defs.QuestDefinition = gs.data.quests.get(qid)
		if q == null or q.kind != "story" or q.ender() != npc_def_id or not is_complete(p, q):
			continue
		if q.objectives.all(func(o): return str(o.get("type", "")) == "talk"):
			return str(qid)
	return ""

func turn_in(p: ServerPlayer, npc_id: int, qid: String, lead := "") -> void:
	var q: Defs.QuestDefinition = gs.data.quests.get(qid)
	if q == null or not _npc_ok(p, npc_id, q.ender()):
		gs.notice(p, "You cannot do that here.", "error"); return
	if state_of(p, qid) != "active" or not is_complete(p, q):
		gs.notice(p, "The quest is not complete yet.", "error"); return
	# Space check for reward items (after collect items are removed).
	var sim := p.inventory.duplicate(true)
	for o in q.objectives:
		if str(o.get("type", "")) == "collect":
			_remove_from(sim, str(o["item"]), int(o.get("count", 1)))
	for it in q.rewards.get("items", []):
		if gs.inventory.add_to_list(sim, gs.inventory.slots(p), str(it["id"]), int(it.get("count", 1))) > 0:
			gs.notice(p, "Free some inventory space first.", "error"); return
	for o in q.objectives:
		if str(o.get("type", "")) == "collect":
			gs.inventory.remove_item(p, str(o["item"]), int(o.get("count", 1)))
	for it in q.rewards.get("items", []):
		gs.inventory.add_item(p, str(it["id"]), int(it.get("count", 1)))
	gs.inventory.give_money(p, int(q.rewards.get("gold", 0)))
	# The state flips before any reward can be granted again: a second turn-in finds "done".
	p.quests[qid] = {"state": "done", "progress": {}, "done_at": gs.unix_time(), "times": int(p.quests.get(qid, {}).get("times", 0)) + 1}
	gs.experience.gain_xp(p, int(q.rewards.get("xp", 0)))
	if q.rewards.has("outfit"):                  # outfit quests (docs/OUTFITS.md)
		gs.outfits.unlock(p, str(q.rewards["outfit"]))
	if q.rewards.has("addon"):
		gs.outfits.unlock(p, str(q.rewards["addon"][0]), int(q.rewards["addon"][1]))
	p.dirty_inv = true
	p.dirty_self = true
	gs.log.info("quest", "%s completed quest %s" % [p.name, qid])
	gs.system_msg(p, "Quest completed: %s! Reward: %d XP, %d gold." % [q.name, int(q.rewards.get("xp", 0)), int(q.rewards.get("gold", 0))])
	gs.fx(p.map_id, "quest", p.id, p.id)
	send_log(p)
	gs.npcs.talk(p, npc_id, "quest", (lead + "\n\n" + q.complete_text) if lead != "" else q.complete_text)
	gs.metrics.event("quest_done", p, {"quest": qid})
	gs.player_sessions.save_player(p)

static func _fmt_wait(sec: int) -> String:
	return "%dh %02dm" % [sec / 3600, (sec % 3600) / 60]

func _remove_from(list: Array, id: String, count: int) -> void:
	var left := count
	for i in range(list.size() - 1, -1, -1):
		if list[i]["id"] == id and left > 0:
			var take := mini(left, int(list[i]["count"]))
			list[i]["count"] = int(list[i]["count"]) - take
			left -= take
			if int(list[i]["count"]) <= 0:
				list.remove_at(i)

func _bump(p: ServerPlayer, q: Defs.QuestDefinition, i: int, amount: int) -> bool:
	var entry: Dictionary = p.quests[q.id]
	if not entry.has("progress") or not (entry["progress"] is Dictionary):
		entry["progress"] = {}
	var cur := int(entry["progress"].get(str(i), 0))
	var need := needed(q.objectives[i])
	if cur >= need:
		return false
	entry["progress"][str(i)] = mini(need, cur + amount)
	return true

func on_kill(p: ServerPlayer, monster_id: String) -> void:
	var changed := false
	for qid in p.quests:
		if state_of(p, qid) != "active":
			continue
		var q: Defs.QuestDefinition = gs.data.quests.get(qid)
		if q == null:
			continue
		for i in q.objectives.size():
			var o: Dictionary = q.objectives[i]
			if str(o.get("type", "")) == "kill" and str(o.get("monster", "")) == monster_id:
				changed = _bump(p, q, i, 1) or changed
	if changed:
		send_log(p)

func on_map_enter(p: ServerPlayer, _map_id: String) -> void:
	_check_reach(p)

## Called after every player step; cheap unless the player has a positional reach objective.
func on_step(p: ServerPlayer) -> void:
	for qid in p.quests:
		if _pos_quests.has(qid) and state_of(p, qid) == "active":
			_check_reach(p)
			return

## `reach` objectives: the map, and when `pos` is set, within `radius` tiles of it.
func _check_reach(p: ServerPlayer) -> void:
	var changed := false
	for qid in p.quests:
		if state_of(p, qid) != "active":
			continue
		var q: Defs.QuestDefinition = gs.data.quests.get(qid)
		if q == null:
			continue
		for i in q.objectives.size():
			var o: Dictionary = q.objectives[i]
			if str(o.get("type", "")) != "reach" or str(o.get("map", "")) != p.map_id:
				continue
			if o.has("pos") and GridUtil.dist(p.pos, GridUtil.arr_to_v2i(o["pos"])) > int(o.get("radius", 1)):
				continue
			if _bump(p, q, i, 1):
				changed = true
				gs.system_msg(p, "Quest objective reached: %s" % q.name)
	if changed:
		send_log(p)

## Talking to an NPC (already range-checked by NpcService): completes `talk` objectives aimed
## at it, hands over `deliver` items the player carries, and gives the giver's start items
## back if they were lost. Returns what the NPC says about it ("" = nothing quest-related).
func on_talk(p: ServerPlayer, npc_def_id: String, topic: String) -> String:
	var lines: Array = []
	var changed := false
	for qid in p.quests.keys():
		if state_of(p, qid) != "active":
			continue
		var q: Defs.QuestDefinition = gs.data.quests.get(qid)
		if q == null:
			continue
		for i in q.objectives.size():
			var o: Dictionary = q.objectives[i]
			var t := str(o.get("type", ""))
			if not (t in ["talk", "deliver"]) or str(o.get("npc", "")) != npc_def_id:
				continue
			if t == "talk":
				if o.has("topic") and str(o["topic"]) != topic:
					continue
				if _bump(p, q, i, 1):
					changed = true
					lines.append(str(o.get("text", "")))
			else:
				var left := needed(o) - progress(p, q, i)
				var give := mini(left, gs.inventory.count_item(p, str(o["item"])))
				if give <= 0:
					continue
				gs.inventory.remove_item(p, str(o["item"]), give)
				_bump(p, q, i, give)
				p.dirty_inv = true
				changed = true
				gs.system_msg(p, "You hand over %dx %s." % [give, gs.data.item(str(o["item"])).name])
				lines.append(str(o.get("text", "")))
		if q.giver == npc_def_id and _restore_start_items(p, q):
			lines.append("You lost what I gave you? Here, take another.")
	if changed:
		gs.player_sessions.save_player(p)
		send_log(p)
	return " ".join(lines.filter(func(l): return l != "")).strip_edges()

## Start items still owed to a `deliver` objective that the player no longer carries.
func _restore_start_items(p: ServerPlayer, q: Defs.QuestDefinition) -> bool:
	var given := false
	for it in q.start_items:
		var iid := str(it["id"])
		var owed := 0
		for i in q.objectives.size():
			var o: Dictionary = q.objectives[i]
			if str(o.get("type", "")) == "deliver" and str(o["item"]) == iid:
				owed += needed(o) - progress(p, q, i)
		owed -= gs.inventory.count_item(p, iid)
		if owed > 0 and gs.inventory.can_fit(p, iid, owed):
			gs.inventory.add_item(p, iid, owed)
			p.dirty_inv = true
			given = true
	return given

func send_log(p: ServerPlayer) -> void:
	var list: Array = []
	for qid in p.quests:
		var q: Defs.QuestDefinition = gs.data.quests.get(qid)
		if q == null:
			continue
		var objs: Array = []
		for i in q.objectives.size():
			var o: Dictionary = q.objectives[i]
			var label := ""
			var npc_name := ""
			if o.has("npc") and gs.data.npcs.has(str(o["npc"])):
				npc_name = gs.data.npcs[str(o["npc"])].name
			match str(o.get("type", "")):
				"kill": label = "Kill %s" % gs.data.monsters[str(o["monster"])].name
				"collect": label = "Collect %s" % gs.data.item(str(o["item"])).name
				"reach": label = "Reach %s" % (str(o["label"]) if o.has("label") else gs.data.maps[str(o["map"])].name)
				"talk": label = str(o["label"]) if o.has("label") else "Talk to %s" % npc_name
				"flag": label = str(o.get("label", ""))
				"deliver": label = "Bring %s to %s" % [gs.data.item(str(o["item"])).name, npc_name]
			var e := {"text": label, "cur": progress(p, q, i), "need": needed(o)}
			if o.has("npc"):
				e["npc"] = str(o["npc"])       # client: marks the NPC to talk to
			objs.append(e)
		var ender: Defs.NpcDefinition = gs.data.npcs.get(q.ender())
		list.append({"id": q.id, "name": q.name, "description": q.description, "state": state_of(p, qid),
			"complete": state_of(p, qid) == "active" and is_complete(p, q), "objectives": objs,
			"giver": ender.name if ender else "", "kind": q.kind, "ready_in": ready_in(p, q)})
	gs.send(p, {"t": Proto.S_QUESTS, "quests": list, "next": next_steps(p)})

## "What now?" (metrics 2026-10-21: most new characters stop between levels 5 and 10): the quests
## this character can take right now, nearest its level first, each with who gives it and where;
## the hunting task that fits its level; and, when nothing is open, the level of the next quest.
func next_steps(p: ServerPlayer) -> Dictionary:
	var open: Array = []
	var later := 0
	for q in gs.data.quests.values():
		if q.kind == "daily" or q.paused:
			continue
		var st := state_of(p, q.id)
		if st != "none":
			continue
		if can_accept(p, q):
			open.append(q)
		elif is_unlocked(p, q) and q.level_req > p.level and (later == 0 or q.level_req < later):
			later = q.level_req
	# the story first, then the closest to the character's level
	var rank := func(q) -> int: return (0 if q.kind in ["main", "story"] else 1)
	open.sort_custom(func(a, b): return rank.call(a) < rank.call(b) or (rank.call(a) == rank.call(b) and a.level_req > b.level_req))
	var quests: Array = []
	for q in open.slice(0, 3):
		var npc: Defs.NpcDefinition = gs.data.npcs.get(q.giver)
		quests.append({"id": q.id, "name": q.name, "level": q.level_req, "npc": npc.name if npc else "",
			"npc_id": q.giver, "map": _npc_map_name(q.giver)})
	var hunt := {}
	if gs.hunting:
		var best := -1
		for tid in gs.hunting.tasks:
			var t: Dictionary = gs.hunting.tasks[tid]
			var lv: Array = t.get("level", [0, 0])
			if bool(t.get("elite", false)) or gs.hunting._active(p).has(tid):
				continue
			if p.level >= int(lv[0]) and (int(lv[1]) <= 0 or p.level <= int(lv[1])) and int(lv[0]) > best:
				best = int(lv[0])
				hunt = {"id": tid, "name": str(t.get("name", tid)), "kills": int(t.get("kills", 0)),
					"monsters": (t.get("monsters", []) as Array).map(func(m): return gs.data.monsters[m].name if gs.data.monsters.has(m) else str(m))}
	return {"quests": quests, "hunt": hunt, "later": later if quests.is_empty() else 0}

static var _npc_maps := {}
func _npc_map_name(def_id: String) -> String:
	if _npc_maps.is_empty():
		for md in gs.data.maps.values():
			for n in md.npcs:
				_npc_maps[str(n.get("def", ""))] = md.name
	return str(_npc_maps.get(def_id, ""))
