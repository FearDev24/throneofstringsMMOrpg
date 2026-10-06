class_name WeeklyService
extends RefCounted
## Weekly board of the Hunters' Lodge (docs/HUNTING.md, hunting.json -> weekly, D-067).
## Every Monday (UTC) a character gets a new set, picked for its level from the creatures
## of the lodge tasks: kill tasks (that creature, 1.5x the lodge task's kills) and delivery
## tasks (creature products brought to the Huntmaster, which leave the economy).
## Rewards give NO experience (levelling is not sped up): lodge points, soul threads and
## coins per task; finishing all of them opens the weekly chest at the Huntmaster.

var gs: GameServer
var cfg := {}

func _init(p_gs: GameServer) -> void:
	gs = p_gs
	cfg = gs.hunting.cfg.get("weekly", {})

## Weeks start on Monday 00:00 UTC (the Unix epoch was a Thursday).
func week() -> int:
	return int(floor((gs.unix_time() + 3 * 86400) / 604800.0))

## The character's board for this week (made the first time it is needed).
func board(p: ServerPlayer) -> Dictionary:
	if int(p.weekly.get("week", -1)) != week():
		p.weekly = _make(p)
	return p.weekly

func _make(p: ServerPlayer) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s/%d" % [p.name.to_lower(), week()])        # the same board all week
	var kills := {}                                               # creature -> kills
	for t in gs.hunting.cfg.get("tasks", []):
		if bool(t.get("elite", false)) or bool(t.get("furious", false)):
			continue
		var lv: Array = t.get("level", [1, 0])
		if p.level < int(lv[0]) or (int(lv[1]) > 0 and p.level > int(lv[1])):
			continue
		for mid in t.get("monsters", []):
			var md: Defs.MonsterDefinition = gs.data.monsters.get(str(mid))
			if md and not md.is_boss:
				kills[str(mid)] = int(round(int(t["kills"]) * float(cfg.get("kill_mult", 1.5))))
	var pool: Array = kills.keys()
	pool.sort()
	_shuffle(pool, rng)
	var tasks: Array = []
	for mid in pool.slice(0, int(cfg.get("kill_tasks", 4))):
		tasks.append({"kind": "kill", "target": mid, "count": int(kills[mid]), "progress": 0, "done": false})
	# deliveries: creature products of the same creatures
	var products: Array = []
	for mid in pool:
		var lt: Defs.LootTableDefinition = gs.data.loot_tables.get(gs.data.monsters[mid].loot_table)
		if lt == null:
			continue
		for e in lt.entries:
			var d := gs.data.item(str(e["item"]))
			if d and d.type == "loot" and d.value > 0 and not products.any(func(x): return x[0] == d.id):
				products.append([d.id, float(e.get("chance", 0.1))])
	products.sort_custom(func(a, b): return a[0] < b[0])
	_shuffle(products, rng)
	var want := int(cfg.get("kill_tasks", 4)) + int(cfg.get("delivery_tasks", 2)) - tasks.size()
	for pr in products.slice(0, want):
		var count := 30 if float(pr[1]) >= 0.3 else (15 if float(pr[1]) >= 0.1 else 8)
		tasks.append({"kind": "deliver", "target": pr[0], "count": count, "progress": 0, "done": false})
	return {"week": week(), "level": p.level, "tasks": tasks, "chest": false}

static func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t

# ---- progress -------------------------------------------------------------------------------
func on_kill(p: ServerPlayer, monster_id: String) -> void:
	if int(p.weekly.get("week", -1)) != week():
		return                                   # the board is made when it is first opened
	for t in p.weekly.get("tasks", []):
		if t["kind"] == "kill" and t["target"] == monster_id and not bool(t["done"]):
			t["progress"] = int(t["progress"]) + 1
			if int(t["progress"]) >= int(t["count"]):
				_finish(p, t)

func deliver(p: ServerPlayer, npc_id: int, idx: int) -> void:
	if not gs.hunting.huntmaster_near(p, npc_id):
		return
	var tasks: Array = board(p)["tasks"]
	if idx < 0 or idx >= tasks.size():
		gs.anticheat(p, "weekly index"); return
	var t: Dictionary = tasks[idx]
	if t["kind"] != "deliver" or bool(t["done"]):
		return
	var need := int(t["count"]) - int(t["progress"])
	var have := gs.inventory.count_item(p, str(t["target"]))
	var give := mini(need, have)
	if give <= 0:
		gs.notice(p, "You carry no %s." % gs.data.item(str(t["target"])).name, "error"); return
	gs.inventory.remove_item(p, str(t["target"]), give)
	t["progress"] = int(t["progress"]) + give
	if int(t["progress"]) >= int(t["count"]):
		_finish(p, t)
	else:
		gs.notice(p, "Delivered %d %s (%d / %d)." % [give, gs.data.item(str(t["target"])).name, int(t["progress"]), int(t["count"])], "info")
	send(p)

## One task done: lodge points, soul threads and coins (no experience).
func _finish(p: ServerPlayer, t: Dictionary) -> void:
	t["done"] = true
	t["progress"] = int(t["count"])
	var r: Dictionary = cfg.get("per_task", {})
	var gold := int(r.get("gold_per_level", 40)) * maxi(1, int(p.weekly.get("level", p.level)))
	p.hunting["points"] = gs.hunting.points(p) + int(r.get("points", 1))
	var have := int(p.forge.get("threads", 0))
	p.forge["threads"] = have + maxi(0, mini(int(r.get("threads", 15)), gs.forge.thread_cap(p) - have))
	gs.inventory.give_money(p, gold)
	gs.hunting.refresh_title(p)
	p.dirty_self = true
	gs.notice(p, "Weekly task done: +%d lodge point, +%d soul threads, +%d gold." % [int(r.get("points", 1)), int(r.get("threads", 15)), gold], "info")
	gs.log.info("hunt", "%s finished a weekly task (%s %s)" % [p.name, t["kind"], t["target"]])
	send(p)

## All tasks done: the weekly chest, at the Huntmaster.
func claim(p: ServerPlayer, npc_id: int) -> void:
	if not gs.hunting.huntmaster_near(p, npc_id):
		return
	var b := board(p)
	if bool(b.get("chest", false)):
		gs.notice(p, "This week's chest is already open.", "error"); return
	for t in b["tasks"]:
		if not bool(t["done"]):
			gs.notice(p, "Finish every weekly task first.", "error"); return
	var c: Dictionary = cfg.get("chest", {})
	b["chest"] = true
	p.hunting["points"] = gs.hunting.points(p) + int(c.get("points", 3))
	var got: PackedStringArray = []
	for it in c.get("items", []):
		var left := gs.inventory.add_item(p, str(it["id"]), int(it.get("count", 1)))
		if left > 0:
			gs.inventory.add_to_list(p.storage, 1 << 30, str(it["id"]), left)
		got.append("%d %s" % [int(it.get("count", 1)), gs.data.item(str(it["id"])).name])
	gs.hunting.refresh_title(p)
	p.dirty_inv = true
	p.dirty_self = true
	gs.notice(p, "Weekly chest: +%d lodge points, %s." % [int(c.get("points", 3)), ", ".join(got)], "info")
	gs.fx(p.map_id, "daily", p.id, p.id)
	gs.player_sessions.save_player(p)
	send(p)

func send(p: ServerPlayer) -> void:
	var b := board(p)
	var out: Array = []
	for t in b["tasks"]:
		var name := ""
		if t["kind"] == "kill":
			var md: Defs.MonsterDefinition = gs.data.monsters.get(str(t["target"]))
			name = md.name if md else str(t["target"])
		else:
			var d := gs.data.item(str(t["target"]))
			name = d.name if d else str(t["target"])
		out.append({"kind": t["kind"], "target": t["target"], "name": name, "count": int(t["count"]),
			"progress": int(t["progress"]), "done": bool(t["done"])})
	var r: Dictionary = cfg.get("per_task", {})
	var next_week := (week() + 1) * 604800 - 3 * 86400
	gs.send(p, {"t": Proto.S_WEEKLY, "tasks": out, "chest": bool(b.get("chest", false)),
		"reward": {"points": int(r.get("points", 1)), "threads": int(r.get("threads", 15)), "gold": int(r.get("gold_per_level", 40)) * maxi(1, int(b.get("level", p.level)))},
		"chest_items": cfg.get("chest", {}).get("items", []), "chest_points": int(cfg.get("chest", {}).get("points", 3)),
		"ends_in": maxi(0, next_week - gs.unix_time())})
