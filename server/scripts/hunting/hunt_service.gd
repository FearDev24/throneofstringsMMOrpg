class_name HuntService
extends RefCounted
## Hunters' Lodge (docs/HUNTING.md, resources/data/hunting.json, D-058).
## - Kill tasks taken from a Huntmaster (an NPC with hunt_tasks): kill N of the task's
##   creatures, then report back for lodge points, experience and gold. Up to max_active
##   tasks at once; tasks can be repeated; each has a level range.
## - Lodge points give hunter ranks; the rank is the character's title (seen on look and in
##   the character window) and opens the rank shop and the perks (D-062):
##   Tracker: trail shortcut (travel to a hunting ground already reached), Beastbreaker: lever
##   shortcut (travel to a boss lever already pulled), Trophy Warden: quick report (report
##   from anywhere), Master of the Hunt: elite tasks (furious creatures, apex beasts, lords).
## Taking, buying and travelling happen next to the Huntmaster; everything is checked here.

var gs: GameServer
var cfg := {}
var tasks := {}                      # task id -> task dict

func _init(p_gs: GameServer) -> void:
	gs = p_gs
	var d = DefUtil.load_json(GameData.DATA_DIR + "hunting.json")
	cfg = d if d is Dictionary else {}
	for t in cfg.get("tasks", []):
		tasks[str(t["id"])] = t

func huntmaster_near(p: ServerPlayer, npc_id: int) -> bool:
	return _huntmaster_near(p, npc_id)

func _huntmaster_near(p: ServerPlayer, npc_id: int) -> bool:
	var n = gs.world.get_creature(npc_id)
	if n is WorldEntities.ServerNpc and n.def.hunt_tasks and n.map_id == p.map_id and GridUtil.dist(n.pos, p.pos) <= n.def.talk_range:
		return true
	gs.notice(p, "Talk to a Huntmaster for that.", "error")
	return false

func points(p: ServerPlayer) -> int:
	return int(p.hunting.get("points", 0))

## Points earned keep the rank; spending (D-074) only lowers what is left to spend.
func spendable(p: ServerPlayer) -> int:
	return maxi(0, points(p) - int(p.hunting.get("spent", 0)))

## The point shop (hunting.json "point_shop"): extra inventory slots and the Woven Pack.
func spend(p: ServerPlayer, npc_id: int, offer_id: String) -> void:
	if not _huntmaster_near(p, npc_id):
		return
	var o := {}
	for e in cfg.get("point_shop", []):
		if str(e["id"]) == offer_id:
			o = e
	if o.is_empty():
		gs.anticheat(p, "hunt point offer"); return
	var cost := int(o["points"])
	if spendable(p) < cost:
		gs.notice(p, "You need %d lodge points to spend." % cost, "error"); return
	if offer_id == "slots":
		if p.extra_slots >= InventoryService.MAX_EXTRA_SLOTS:
			gs.notice(p, "Your inventory cannot grow any more.", "error"); return
		p.extra_slots = mini(InventoryService.MAX_EXTRA_SLOTS, p.extra_slots + 5)
		gs.notice(p, "Your inventory now has %d slots." % gs.inventory.slots(p), "info")
	else:
		var iid := str(o.get("item", ""))
		if gs.data.item(iid) == null:
			return
		if not gs.inventory.can_fit(p, iid, 1):
			gs.notice(p, "Your inventory is full.", "error"); return
		gs.inventory.add_item(p, iid, 1)
		gs.notice(p, "The Huntmaster gives you a %s." % gs.data.item(iid).name, "trade")
	p.hunting["spent"] = int(p.hunting.get("spent", 0)) + cost
	p.dirty_inv = true
	p.dirty_self = true
	gs.log.info("hunt", "%s spent %d lodge points on %s" % [p.name, cost, offer_id])
	gs.player_sessions.save_player(p)
	send(p)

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

## Rank a perk needs (hunting.json -> perk_ranks).
func perk_rank(perk: String) -> int:
	return int(cfg.get("perk_ranks", {}).get(perk, 99))

func has_perk(p: ServerPlayer, perk: String) -> bool:
	return rank_of(points(p)) >= perk_rank(perk)

## Elite tasks need the elite perk (Master of the Hunt).
func _rank_ok(p: ServerPlayer, t: Dictionary) -> bool:
	return not bool(t.get("elite", false)) or has_perk(p, "elite")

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
	if not _rank_ok(p, t):
		gs.notice(p, "Elite hunts are for a %s." % rank_name(perk_rank("elite")), "error"); return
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
	# Quick report (Trophy Warden): from anywhere; otherwise next to a Huntmaster
	if not has_perk(p, "quick_report") and not _huntmaster_near(p, npc_id):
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
	for it in t.get("items", []):                # elite rewards; what does not fit goes to the depot
		var left := gs.inventory.add_item(p, str(it["id"]), int(it.get("count", 1)))
		if left > 0:
			gs.inventory.add_to_list(p.storage, 1 << 30, str(it["id"]), left)
			gs.notice(p, "Your backpack is full: %d %s went to your depot." % [left, gs.data.item(str(it["id"])).name], "info")
	p.dirty_inv = true
	p.dirty_self = true
	gs.notice(p, "Task done: %s. +%d lodge points, +%d experience, +%d gold." % [t["name"], int(t.get("points", 1)), int(t.get("xp", 0)), int(t.get("gold", 0))], "info")
	var now := rank_of(points(p))
	if now > before:
		gs.notice(p, "New hunter rank: %s!" % rank_name(now), "info")
		gs.fx(p.map_id, "level_up", p.id, p.id, 0)
	refresh_title(p)
	gs.log.info("hunt", "%s reported %s (%d points)" % [p.name, task_id, points(p)])
	gs.battle_pass.on_event(p, "hunting")           # pass XP (D-094)
	gs.metrics.event("hunt_task", p, {"task": task_id})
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
		for e2 in cfg.get("point_shop", []):
			if str(e2["id"]) == item_id:
				spend(p, npc_id, item_id)       # an offer paid with lodge points
				return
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

# ---- travel (trail and lever shortcuts) ----------------------------------------------------
func _trail_maps() -> Array:
	var tr: Dictionary = cfg.get("travel", {})
	var out: Array = []
	for m in gs.data.maps.values():
		if tr.get("kinds", []).has(m.area_type) and not tr.get("exclude", []).has(m.id):
			out.append(m)
	out.sort_custom(func(a, b): return a.name < b.name)
	return out

## Hunting grounds the player has reached (for the trail shortcut).
func on_map_enter(p: ServerPlayer, map_id: String) -> void:
	var m: Defs.MapDefinition = gs.data.maps.get(map_id)
	var tr: Dictionary = cfg.get("travel", {})
	if m == null or not tr.get("kinds", []).has(m.area_type) or tr.get("exclude", []).has(map_id):
		return
	var v: Array = p.hunting.get("visited", []) if p.hunting.get("visited") is Array else []
	if not v.has(map_id):
		v.append(map_id)
		p.hunting["visited"] = v

## kind "trail": dest = map id (its entrance); kind "lever": dest = boss id (its lever).
func travel(p: ServerPlayer, npc_id: int, kind: String, dest: String) -> void:
	if not _huntmaster_near(p, npc_id):
		return
	if p.is_battle_locked(gs.now_ms):
		gs.notice(p, "Not while you are in a fight.", "error"); return
	var tr: Dictionary = cfg.get("travel", {})
	var to_map := ""
	var to_pos := Vector2i.ZERO
	var fee := 0
	match kind:
		"trail":
			if not has_perk(p, "trail"):
				gs.notice(p, "The trail shortcut is for a %s." % rank_name(perk_rank("trail")), "error"); return
			var md: Defs.MapDefinition = gs.data.maps.get(dest)
			if md == null or not _trail_maps().has(md):
				gs.anticheat(p, "hunt trail dest"); return
			var visited: Array = p.hunting.get("visited", []) if p.hunting.get("visited") is Array else []
			if not visited.has(dest):
				gs.notice(p, "You have not reached %s yet." % md.name, "error"); return
			to_map = md.id
			to_pos = md.spawn_point
			fee = int(tr.get("trail_fee", 100))
		"lever":
			if not has_perk(p, "lever"):
				gs.notice(p, "The lever shortcut is for a %s." % rank_name(perk_rank("lever")), "error"); return
			var b: Dictionary = gs.bosses.by_id.get(dest, {})
			if b.is_empty():
				gs.anticheat(p, "hunt lever dest"); return
			if not bool(p.bosstiary.get(dest, {}).get("seen", false)):
				gs.notice(p, "You have not pulled that lever yet.", "error"); return
			to_map = str(b["lever_map"])
			to_pos = GridUtil.arr_to_v2i(b["exit"])
			fee = int(tr.get("lever_fee", 300))
		_:
			gs.anticheat(p, "hunt travel kind"); return
	var why := gs.inventory.pay(p, fee)
	if why != "":
		gs.notice(p, why, "error"); return
	gs.world.change_map(p, to_map, to_pos)
	gs.notice(p, "The lodge guides take you to %s." % gs.data.maps[to_map].name, "info")
	gs.log.info("hunt", "%s travelled (%s) to %s %s" % [p.name, kind, to_map, to_pos])

# ---- kills --------------------------------------------------------------------------------
func on_kill(p: ServerPlayer, m: ServerMonster) -> void:
	var act := _active(p)
	if act.is_empty():
		return
	var monster_id := m.def.id
	var changed := false
	for tid in act:
		var t: Dictionary = tasks.get(tid, {})
		if t.is_empty():
			continue
		var mons: Array = t.get("monsters", [])
		if not mons.is_empty() and not mons.has(monster_id):
			continue
		if bool(t.get("furious", false)) and not m.furious:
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
		if bool(t.get("furious", false)):
			names = ["any furious creature (red name)"]
		var rewards: Array = []
		for it in t.get("items", []):
			var idf := gs.data.item(str(it["id"]))
			rewards.append("%d %s" % [int(it.get("count", 1)), idf.name if idf else str(it["id"])])
		list.append({"id": tid, "name": t["name"], "monsters": names, "kills": int(t["kills"]), "level": t.get("level", [1, 0]),
			"points": int(t.get("points", 1)), "xp": int(t.get("xp", 0)), "gold": int(t.get("gold", 0)), "items": rewards,
			"elite": bool(t.get("elite", false)), "active": act.has(tid), "progress": int(act.get(tid, 0)), "done": int(done.get(tid, 0)),
			"level_ok": _level_ok(p, t) and _rank_ok(p, t)})
	# travel destinations (shown from the Tracker rank on)
	var trails: Array = []
	var visited: Array = p.hunting.get("visited", []) if p.hunting.get("visited") is Array else []
	for md in _trail_maps():
		trails.append({"id": md.id, "name": md.name, "reached": visited.has(md.id)})
	var levers: Array = []
	for bid in gs.bosses.by_id:
		var b: Dictionary = gs.bosses.by_id[bid]
		var bm: Defs.MonsterDefinition = gs.data.monsters.get(bid)
		levers.append({"id": bid, "name": bm.name if bm else bid, "map": gs.data.maps[str(b["lever_map"])].name,
			"pulled": bool(p.bosstiary.get(bid, {}).get("seen", false))})
	var pts := points(p)
	var r := rank_of(pts)
	var ranks: Array = cfg.get("ranks", [])
	gs.send(p, {"t": Proto.S_HUNT, "points": pts, "rank": r, "title": rank_name(r),
		"next": ranks[r] if r < ranks.size() else {}, "ranks": ranks, "tasks": list,
		"max_active": int(cfg.get("max_active", 3)), "shop": cfg.get("shop", []), "perks": cfg.get("perks", []), "gold": p.gold,
		"spendable": spendable(p), "point_shop": cfg.get("point_shop", []), "extra_slots": p.extra_slots,
		"max_extra": InventoryService.MAX_EXTRA_SLOTS,
		"perk_ranks": cfg.get("perk_ranks", {}), "trails": trails, "levers": levers,
		"fees": [int(cfg.get("travel", {}).get("trail_fee", 100)), int(cfg.get("travel", {}).get("lever_fee", 300))]})
