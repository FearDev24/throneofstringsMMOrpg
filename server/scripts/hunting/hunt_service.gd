class_name HuntService
extends RefCounted
## Hunters' Lodge (docs/HUNTING.md, resources/data/hunting.json, D-058).
## - Kill tasks taken from a Huntmaster (an NPC with hunt_tasks): kill N of the task's
##   creatures, then report back for lodge points, experience and gold. Up to max_active
##   tasks at once; tasks can be repeated; each has a level range.
## - Lodge points give hunter ranks; the rank is the character's title (seen on look and in
##   the character window), opens the rank shop and lists the perks (some "coming soon").
## Taking, reporting and buying happen next to the Huntmaster; everything is checked here.

var gs: GameServer
var cfg := {}
var tasks := {}                      # task id -> task dict

func _init(p_gs: GameServer) -> void:
	gs = p_gs
	var d = DefUtil.load_json(GameData.DATA_DIR + "hunting.json")
	cfg = d if d is Dictionary else {}
	for t in cfg.get("tasks", []):
		tasks[str(t["id"])] = t

func _huntmaster_near(p: ServerPlayer, npc_id: int) -> bool:
	var n = gs.world.get_creature(npc_id)
	if n is WorldEntities.ServerNpc and n.def.hunt_tasks and n.map_id == p.map_id and GridUtil.dist(n.pos, p.pos) <= n.def.talk_range:
		return true
	gs.notice(p, "Talk to a Huntmaster for that.", "error")
	return false

func points(p: ServerPlayer) -> int:
	return int(p.hunting.get("points", 0))

## 0 = no rank yet, 1..5 = index in ranks + 1.
func rank_of(pts: int) -> int:
	var r := 0
	var ranks: Array = cfg.get("ranks", [])
	for i in ranks.size():
		if pts >= int(ranks[i]["points"]):
			r = i + 1
	return r

func rank_name(r: int) -> String:
	var ranks: Array = cfg.get("ranks", [])
	return str(ranks[r - 1]["name"]) if r >= 1 and r <= ranks.size() else ""

## The title shown to everyone (net state "ttl"); refreshed on login and when points change.
func refresh_title(p: ServerPlayer) -> void:
	var t := rank_name(rank_of(points(p)))
	if t != p.title:
		p.title = t
		gs.world.mark_dirty(p)

func _active(p: ServerPlayer) -> Dictionary:
	if not p.hunting.get("active") is Dictionary:
		p.hunting["active"] = {}
	return p.hunting["active"]

func _level_ok(p: ServerPlayer, t: Dictionary) -> bool:
	var lv: Array = t.get("level", [1, 0])
	return p.level >= int(lv[0]) and (int(lv[1]) <= 0 or p.level <= int(lv[1]))

# ---- requests -----------------------------------------------------------------------------
func take(p: ServerPlayer, npc_id: int, task_id: String) -> void:
	if not _huntmaster_near(p, npc_id):
		return
	var t: Dictionary = tasks.get(task_id, {})
	if t.is_empty():
		gs.anticheat(p, "hunt unknown task"); return
	var act := _active(p)
	if act.has(task_id):
		gs.notice(p, "You already hunt for that task.", "error"); return
	if act.size() >= int(cfg.get("max_active", 3)):
		gs.notice(p, "You can hold %d tasks at once." % int(cfg.get("max_active", 3)), "error"); return
	if not _level_ok(p, t):
		gs.notice(p, "That task is not for your level.", "error"); return
	act[task_id] = 0
	gs.notice(p, "Task taken: %s. Kill %d." % [t["name"], int(t["kills"])], "info")
	send(p)

func cancel(p: ServerPlayer, task_id: String) -> void:
	var act := _active(p)
	if not act.has(task_id):
		return
	act.erase(task_id)
	gs.notice(p, "Task dropped. Its kills are lost.", "info")
	send(p)

func report(p: ServerPlayer, npc_id: int, task_id: String) -> void:
	if not _huntmaster_near(p, npc_id):
		return
	var act := _active(p)
	var t: Dictionary = tasks.get(task_id, {})
	if t.is_empty() or not act.has(task_id):
		gs.notice(p, "You do not have that task.", "error"); return
	if int(act[task_id]) < int(t["kills"]):
		gs.notice(p, "Not done yet: %d / %d." % [int(act[task_id]), int(t["kills"])], "error"); return
	act.erase(task_id)
	var done: Dictionary = p.hunting.get("done", {}) if p.hunting.get("done") is Dictionary else {}
	done[task_id] = int(done.get(task_id, 0)) + 1
	p.hunting["done"] = done
	var before := rank_of(points(p))
	p.hunting["points"] = points(p) + int(t.get("points", 1))
	gs.inventory.give_money(p, int(t.get("gold", 0)))
	gs.experience.gain_xp(p, int(t.get("xp", 0)))
	p.dirty_inv = true
	p.dirty_self = true
	gs.notice(p, "Task done: %s. +%d lodge points, +%d experience, +%d gold." % [t["name"], int(t.get("points", 1)), int(t.get("xp", 0)), int(t.get("gold", 0))], "info")
	var now := rank_of(points(p))
	if now > before:
		gs.notice(p, "New hunter rank: %s!" % rank_name(now), "info")
		gs.fx(p.map_id, "level_up", p.id, p.id, 0)
	refresh_title(p)
	gs.log.info("hunt", "%s reported %s (%d points)" % [p.name, task_id, points(p)])
	gs.player_sessions.save_player(p)
	send(p)

func buy(p: ServerPlayer, npc_id: int, item_id: String) -> void:
	if not _huntmaster_near(p, npc_id):
		return
	var entry := {}
	for e in cfg.get("shop", []):
		if str(e["item"]) == item_id:
			entry = e
	if entry.is_empty():
		gs.anticheat(p, "hunt shop item"); return
	if rank_of(points(p)) < int(entry["rank"]):
		gs.notice(p, "Only a %s or higher may buy that." % rank_name(int(entry["rank"])), "error"); return
	var price := int(entry["price"])
	if gs.inventory.funds(p) < price:
		gs.notice(p, "You need %d gold." % price, "error"); return
	if not gs.inventory.can_fit(p, item_id, 1):
		gs.notice(p, "Your inventory is full.", "error"); return
	var why := gs.inventory.pay(p, price)
	if why != "":
		gs.notice(p, why, "error"); return
	if gs.inventory.add_item(p, item_id, 1) > 0:          # the change took the last slot: refund
		gs.inventory.give_money(p, price)
		gs.notice(p, "Your inventory is full.", "error"); return
	p.dirty_inv = true
	p.dirty_self = true
	gs.log.info("trade", "%s bought %s from the lodge for %d gold" % [p.name, item_id, price])
	gs.notice(p, "Bought %s." % gs.data.item(item_id).name, "trade")
	send(p)

# ---- kills --------------------------------------------------------------------------------
func on_kill(p: ServerPlayer, monster_id: String) -> void:
	var act := _active(p)
	if act.is_empty():
		return
	var changed := false
	for tid in act:
		var t: Dictionary = tasks.get(tid, {})
		if t.is_empty() or not t.get("monsters", []).has(monster_id):
			continue
		var need := int(t["kills"])
		if int(act[tid]) >= need:
			continue
		act[tid] = int(act[tid]) + 1
		changed = true
		if int(act[tid]) == need:
			gs.notice(p, "Task complete: %s. Report to the Huntmaster." % t["name"], "info")
	if changed:
		send(p)

# ---- state --------------------------------------------------------------------------------
func send(p: ServerPlayer) -> void:
	var act := _active(p)
	var done: Dictionary = p.hunting.get("done", {}) if p.hunting.get("done") is Dictionary else {}
	var list: Array = []
	for t in cfg.get("tasks", []):
		var tid := str(t["id"])
		var names: Array = []
		for mid in t.get("monsters", []):
			var md: Defs.MonsterDefinition = gs.data.monsters.get(str(mid))
			names.append(md.name if md else str(mid))
		list.append({"id": tid, "name": t["name"], "monsters": names, "kills": int(t["kills"]), "level": t.get("level", [1, 0]),
			"points": int(t.get("points", 1)), "xp": int(t.get("xp", 0)), "gold": int(t.get("gold", 0)),
			"active": act.has(tid), "progress": int(act.get(tid, 0)), "done": int(done.get(tid, 0)), "level_ok": _level_ok(p, t)})
	var pts := points(p)
	var r := rank_of(pts)
	var ranks: Array = cfg.get("ranks", [])
	gs.send(p, {"t": Proto.S_HUNT, "points": pts, "rank": r, "title": rank_name(r),
		"next": ranks[r] if r < ranks.size() else {}, "ranks": ranks, "tasks": list,
		"max_active": int(cfg.get("max_active", 3)), "shop": cfg.get("shop", []), "perks": cfg.get("perks", []), "gold": p.gold})
