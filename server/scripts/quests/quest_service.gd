class_name QuestService
extends RefCounted
## Data-driven quests: kill / collect / reach objectives, NPC givers, rewards.

var gs: GameServer

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func state_of(p: ServerPlayer, qid: String) -> String:
	return str(p.quests.get(qid, {}).get("state", "none"))

func progress(p: ServerPlayer, q: Defs.QuestDefinition, i: int) -> int:
	var o: Dictionary = q.objectives[i]
	match str(o.get("type", "")):
		"collect":
			return mini(gs.inventory.count_item(p, str(o["item"])), int(o.get("count", 1)))
		_:
			return int(p.quests.get(q.id, {}).get("progress", {}).get(str(i), 0))

func needed(o: Dictionary) -> int:
	return 1 if str(o.get("type", "")) == "reach" else int(o.get("count", 1))

func is_complete(p: ServerPlayer, q: Defs.QuestDefinition) -> bool:
	for i in q.objectives.size():
		if progress(p, q, i) < needed(q.objectives[i]):
			return false
	return true

func npc_quest_list(p: ServerPlayer, npc: Defs.NpcDefinition) -> Array:
	var out: Array = []
	for qid in npc.quests:
		var q: Defs.QuestDefinition = gs.data.quests.get(str(qid))
		if q == null:
			continue
		var st := state_of(p, q.id)
		out.append({"id": q.id, "name": q.name, "description": q.description, "state": st,
			"level_req": q.level_req, "can_accept": st == "none" and p.level >= q.level_req,
			"can_turn_in": st == "active" and is_complete(p, q)})
	return out

func accept(p: ServerPlayer, npc_id: int, qid: String) -> void:
	var n = gs.world.get_creature(npc_id)
	var q: Defs.QuestDefinition = gs.data.quests.get(qid)
	if not (n is WorldEntities.ServerNpc) or q == null or q.giver != n.def.id or n.map_id != p.map_id or GridUtil.dist(n.pos, p.pos) > n.def.talk_range:
		gs.notice(p, "You cannot accept that here.", "error"); return
	var st := state_of(p, qid)
	if st == "active" or (st == "done" and not q.repeatable):
		gs.notice(p, "You already took that quest.", "error"); return
	if p.level < q.level_req:
		gs.notice(p, "You need level %d for this quest." % q.level_req, "error"); return
	p.quests[qid] = {"state": "active", "progress": {}}
	gs.system_msg(p, "Quest accepted: %s" % q.name)
	gs.player_sessions.save_player(p)
	on_map_enter(p, p.map_id)
	send_log(p)
	gs.npcs.talk(p, npc_id, "quest")

func turn_in(p: ServerPlayer, npc_id: int, qid: String) -> void:
	var n = gs.world.get_creature(npc_id)
	var q: Defs.QuestDefinition = gs.data.quests.get(qid)
	if not (n is WorldEntities.ServerNpc) or q == null or q.giver != n.def.id or n.map_id != p.map_id or GridUtil.dist(n.pos, p.pos) > n.def.talk_range:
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
	p.gold += int(q.rewards.get("gold", 0))
	p.quests[qid] = {"state": "done", "progress": {}}
	gs.experience.gain_xp(p, int(q.rewards.get("xp", 0)))
	p.dirty_inv = true
	p.dirty_self = true
	gs.log.info("quest", "%s completed quest %s" % [p.name, qid])
	gs.system_msg(p, "Quest completed: %s! Reward: %d XP, %d gold." % [q.name, int(q.rewards.get("xp", 0)), int(q.rewards.get("gold", 0))])
	gs.fx(p.map_id, "quest", p.id, p.id)
	send_log(p)
	gs.npcs.talk(p, npc_id, "quest")
	gs.player_sessions.save_player(p)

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

func on_map_enter(p: ServerPlayer, map_id: String) -> void:
	var changed := false
	for qid in p.quests:
		if state_of(p, qid) != "active":
			continue
		var q: Defs.QuestDefinition = gs.data.quests.get(qid)
		if q == null:
			continue
		for i in q.objectives.size():
			var o: Dictionary = q.objectives[i]
			if str(o.get("type", "")) == "reach" and str(o.get("map", "")) == map_id:
				if _bump(p, q, i, 1):
					changed = true
					gs.system_msg(p, "Quest objective reached: %s" % q.name)
	if changed:
		send_log(p)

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
			match str(o.get("type", "")):
				"kill": label = "Kill %s" % gs.data.monsters[str(o["monster"])].name
				"collect": label = "Collect %s" % gs.data.item(str(o["item"])).name
				"reach": label = "Reach %s" % gs.data.maps[str(o["map"])].name
			objs.append({"text": label, "cur": progress(p, q, i), "need": needed(o)})
		var giver: Defs.NpcDefinition = gs.data.npcs.get(q.giver)
		list.append({"id": q.id, "name": q.name, "description": q.description, "state": state_of(p, qid),
			"complete": state_of(p, qid) == "active" and is_complete(p, q), "objectives": objs,
			"giver": giver.name if giver else ""})
	gs.send(p, {"t": Proto.S_QUESTS, "quests": list})
