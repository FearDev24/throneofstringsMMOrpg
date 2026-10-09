class_name Ranking
extends RefCounted
## Public ranking for the website (GET /api/ranking, docs/WEBSITE.md): the best characters by
## level, by each skill, by bosses defeated and by achievements. Read from the saved characters
## (online players are saved every minute), rebuilt at most every CACHE_SEC so a busy site never
## makes the server read every file on each visit. GM characters are left out.

const CACHE_SEC := 300
const TOP := 50

var gs: GameServer
var _cache := {}
var _built_at := -CACHE_SEC

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func get_ranking() -> Dictionary:
	var now := gs.unix_time()
	if _cache.is_empty() or now - _built_at >= CACHE_SEC:
		_cache = build()
		_built_at = now
	return _cache

func build() -> Dictionary:
	var rows: Array = []
	var gm_cache := {}
	for k in gs.persistence.character_keys():
		var r = gs.persistence.load_character(str(k))
		if not r is Dictionary:
			continue
		var acc := str(r.get("account", ""))
		if not gm_cache.has(acc):
			gm_cache[acc] = gs.security.is_gm_account(acc)
		if gm_cache[acc]:
			continue
		var voc := str(r.get("vocation", ""))
		var skills := {}
		var sk = r.get("skills", {})
		if sk is Dictionary:
			for id in sk:
				skills[id] = int(sk[id].get("level", 0)) if sk[id] is Dictionary else int(sk[id])
		var boss_kills := 0
		var bt = r.get("bosstiary", {})
		if bt is Dictionary:
			for b in bt.values():
				if b is Dictionary:
					boss_kills += int(b.get("kills", 0))
		var ach = r.get("achievements", {})
		rows.append({"name": str(r.get("name", k)), "vocation": voc,
			"vocation_name": gs.data.vocations[voc].name if gs.data.vocations.has(voc) else voc,
			"level": int(r.get("level", 1)), "xp": int(r.get("xp", 0)),
			"skills": skills, "bosses": boss_kills, "achievements": ach.size() if ach is Dictionary else 0})
	var out := {"ok": true, "updated_at": gs.unix_time(), "players": rows.size(), "next_in": CACHE_SEC}
	out["level"] = _top(rows, func(r): return [r["level"], r["xp"]], func(r): return r["level"])
	var by_skill := {}
	for id in ["sword", "axe", "club", "distance", "shielding", "magic"]:
		by_skill[id] = _top(rows, func(r): return [int(r["skills"].get(id, 0)), r["level"]],
			func(r): return int(r["skills"].get(id, 0)))
	out["skills"] = by_skill
	out["bosses"] = _top(rows.filter(func(r): return r["bosses"] > 0), func(r): return [r["bosses"], r["level"]], func(r): return r["bosses"])
	out["achievements"] = _top(rows.filter(func(r): return r["achievements"] > 0), func(r): return [r["achievements"], r["level"]], func(r): return r["achievements"])
	return out

## The TOP best rows by `key` (an array compared in order; the name breaks ties), as
## {rank, name, vocation, vocation_name, level, value}.
static func _top(rows: Array, key: Callable, value: Callable) -> Array:
	var sorted := rows.duplicate()
	sorted.sort_custom(func(a, b):
		var ka: Array = key.call(a)
		var kb: Array = key.call(b)
		for i in ka.size():
			if ka[i] != kb[i]:
				return ka[i] > kb[i]
		return str(a["name"]) < str(b["name"]))
	var out: Array = []
	for i in mini(TOP, sorted.size()):
		var r: Dictionary = sorted[i]
		out.append({"rank": i + 1, "name": r["name"], "vocation": r["vocation"],
			"vocation_name": r["vocation_name"], "level": r["level"], "value": value.call(r)})
	return out
