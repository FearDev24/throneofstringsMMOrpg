class_name DailyService
extends RefCounted
## Daily reward (docs/DAILY.md, resources/data/daily.json, D-064).
## One chest per calendar day (server UTC). Claiming on the day after the last claim keeps
## the streak (next day of the week); a missed day starts again at day 1; after day 7 the
## week starts over. Rewards: gold (coins, or the bank), soul threads (up to the cap), items
## (backpack, or the depot). Everything is decided here; the client only asks to claim.

var gs: GameServer
var days: Array = []

func _init(p_gs: GameServer) -> void:
	gs = p_gs
	var d = DefUtil.load_json(GameData.DATA_DIR + "daily.json")
	days = d.get("days", []) if d is Dictionary else []

func today() -> int:
	return int(floor(gs.unix_time() / 86400.0))

## {can_claim, day (1..7 of the chest you get today or got today), streak}
func status(p: ServerPlayer) -> Dictionary:
	var last := int(p.daily.get("last_day", -10))
	var streak := int(p.daily.get("streak", 0))
	var t := today()
	if last == t:
		return {"can_claim": false, "day": _week_day(streak), "streak": streak}
	var next_streak := streak + 1 if last == t - 1 else 1
	return {"can_claim": true, "day": _week_day(next_streak), "streak": next_streak}

func _week_day(streak: int) -> int:
	if days.is_empty():
		return 1
	return ((maxi(1, streak) - 1) % days.size()) + 1

func claim(p: ServerPlayer) -> void:
	var st := status(p)
	if not bool(st["can_claim"]):
		gs.notice(p, "You already opened today's chest. Come back tomorrow.", "error")
		send(p)
		return
	var day := int(st["day"])
	var got: PackedStringArray = []
	for r in days[day - 1].get("rewards", []):
		match str(r.get("kind", "")):
			"gold":
				gs.inventory.give_money(p, int(r["amount"]))
				got.append("%d gold" % int(r["amount"]))
			"threads":
				var have := int(p.forge.get("threads", 0))
				var add := mini(int(r["amount"]), gs.forge.thread_cap(p) - have)
				p.forge["threads"] = have + maxi(0, add)
				got.append("%d soul threads" % maxi(0, add))
			"item":
				var id := str(r["id"])
				var left := gs.inventory.add_item(p, id, int(r.get("count", 1)))
				if left > 0:
					gs.inventory.add_to_list(p.storage, 1 << 30, id, left)
				got.append("%d %s" % [int(r.get("count", 1)), gs.data.item(id).name])
			"training":
				var tid := gs.shop.best_training_item(p, bool(r.get("woven", false)))
				if tid != "":
					if gs.inventory.add_item(p, tid, 1) > 0:
						gs.inventory.add_to_list(p.storage, 1 << 30, tid, 1)
					got.append(gs.data.item(tid).name)
	p.daily = {"last_day": today(), "streak": int(st["streak"])}
	p.stats["daily_best"] = maxi(int(p.stats.get("daily_best", 0)), int(st["streak"]))
	p.dirty_inv = true
	p.dirty_self = true
	gs.notice(p, "Daily chest, day %d: %s." % [day, ", ".join(got)], "info")
	gs.fx(p.map_id, "daily", p.id, p.id)
	gs.log.info("daily", "%s claimed day %d (streak %d)" % [p.name, day, int(st["streak"])])
	gs.metrics.event("daily", p, {"day": day})
	gs.player_sessions.save_player(p)
	send(p)

func send(p: ServerPlayer) -> void:
	var st := status(p)
	st["t"] = Proto.S_DAILY
	# a training reward shows the weapon this character would get
	var shown := days.duplicate(true)
	for d in shown:
		for r in d.get("rewards", []):
			if str(r.get("kind", "")) == "training":
				r["id"] = gs.shop.best_training_item(p, bool(r.get("woven", false)))
	st["days"] = shown
	gs.send(p, st)
