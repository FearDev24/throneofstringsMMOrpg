class_name AchievementService
extends RefCounted
## Achievements (docs/ACHIEVEMENTS.md, resources/data/achievements.json, D-065).
## Each achievement reads a value the character already records (bestiary kills, level,
## Bosstiary, lodge points, forge and market counters, daily streak, quests, charms, bank)
## and is reached when that value meets its goal. The server checks online characters every
## few seconds; reaching one is saved with its date and gives achievement points.

var gs: GameServer
var list: Array = []
var _next_check := 0
const CHECK_MS := 3000

func _init(p_gs: GameServer) -> void:
	gs = p_gs
	var d = DefUtil.load_json(GameData.DATA_DIR + "achievements.json")
	list = d.get("achievements", []) if d is Dictionary else []

## The current value for an achievement.
func value(p: ServerPlayer, a: Dictionary) -> int:
	match str(a.get("kind", "")):
		"kills_total":
			var n := 0
			for k in p.bestiary.values():
				n += int(k)
			return n
		"kills":
			return int(p.bestiary.get(str(a["monster"]), 0))
		"level":
			return p.level
		"bosses":
			var b := 0
			for e in p.bosstiary.values():
				if int(e.get("kills", 0)) > 0:
					b += 1
			return b
		"boss_kills":
			return int(p.bosstiary.get(str(a["monster"]), {}).get("kills", 0))
		"hunter_rank":
			return gs.hunting.rank_of(gs.hunting.points(p))
		"max_tier", "market_sold", "furious_kills", "daily_best":
			return int(p.stats.get(str(a["kind"]), 0))
		"quests_done":
			var q := 0
			for e in p.quests.values():
				if e is Dictionary and str(e.get("state", "")) == "done":
					q += 1
			return q
		"charms":
			return p.charms_unlocked.size()
		"bank":
			return p.bank
		"flag":
			return 1 if p.flags.has(str(a.get("flag", ""))) else 0       # a dungeon step done (D-130)
	return 0

func points(p: ServerPlayer) -> int:
	var t := 0
	for a in list:
		if p.achievements.has(str(a["id"])):
			t += int(a.get("points", 0))
	return t

func tick() -> void:
	if gs.now_ms < _next_check:
		return
	_next_check = gs.now_ms + CHECK_MS
	for p in gs.world.players.values():
		check(p)

## Unlocks every achievement the character now meets.
func check(p: ServerPlayer) -> void:
	for a in list:
		var id := str(a["id"])
		if p.achievements.has(id):
			continue
		if value(p, a) >= int(a.get("goal", 1)):
			p.achievements[id] = gs.unix_time()
			gs.notice(p, "Achievement: %s (+%d points)." % [a["name"], int(a.get("points", 0))], "info")
			gs.fx(p.map_id, "achievement", p.id, p.id, int(a.get("points", 0)), {"name": str(a["name"])})
			gs.log.info("ach", "%s reached %s" % [p.name, id])

func send(p: ServerPlayer) -> void:
	check(p)
	var out: Array = []
	for a in list:
		var id := str(a["id"])
		out.append({"id": id, "name": a["name"], "text": a.get("text", ""), "points": int(a.get("points", 0)),
			"done": p.achievements.has(id), "at": int(p.achievements.get(id, 0)),
			"progress": mini(value(p, a), int(a.get("goal", 1))), "goal": int(a.get("goal", 1))})
	gs.send(p, {"t": Proto.S_ACH, "points": points(p), "list": out})
