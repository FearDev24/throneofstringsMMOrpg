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
		var evs = r.get("events", {})
		rows.append({"name": str(r.get("name", k)), "vocation": voc,
			"vocation_name": gs.data.vocations[voc].name if gs.data.vocations.has(voc) else voc,
			"level": int(r.get("level", 1)), "xp": int(r.get("xp", 0)),
			"skills": skills, "bosses": boss_kills, "achievements": ach.size() if ach is Dictionary else 0,
			"events": evs if evs is Dictionary else {}})
	var out := {"ok": true, "updated_at": gs.unix_time(), "players": rows.size(), "next_in": CACHE_SEC}
	out["level"] = _top(rows, func(r): return [r["level"], r["xp"]], func(r): return r["level"])
	var by_skill := {}
	for id in ["sword", "axe", "club", "distance", "shielding", "magic"]:
		by_skill[id] = _top(rows, func(r): return [int(r["skills"].get(id, 0)), r["level"]],
			func(r): return int(r["skills"].get(id, 0)))
	out["skills"] = by_skill
	out["bosses"] = _top(rows.filter(func(r): return r["bosses"] > 0), func(r): return [r["bosses"], r["level"]], func(r): return r["bosses"])
	out["achievements"] = _top(rows.filter(func(r): return r["achievements"] > 0), func(r): return [r["achievements"], r["level"]], func(r): return r["achievements"])
	out["event"] = event_board(rows)
	return out

## The weekend scoreboard: the event shown (running, just ended or next), who earned the most
## experience on its maps, and who beat its boss first (the moment of each first victory).
func event_board(rows: Array) -> Dictionary:
	var e: Dictionary = gs.events.scoreboard_event()
	if e.is_empty():
		return {}
	var id := str(e.get("id", ""))
	var st := func(r): return (r["events"].get(id, {}) as Dictionary) if r["events"].get(id, {}) is Dictionary else {}
	var span := Vector2i(int(Time.get_unix_time_from_datetime_string(str(e.get("start", "")))),
		int(Time.get_unix_time_from_datetime_string(str(e.get("end", "")))))
	var bosses: Array = (e.get("boss_cooldown_mult", {}) as Dictionary).keys()
	var boss_name := ""
	if not bosses.is_empty() and gs.data.monsters.has(str(bosses[0])):
		boss_name = gs.data.monsters[str(bosses[0])].name
	var hunters := rows.filter(func(r): return int(st.call(r).get("xp", 0)) > 0)
	var winners := rows.filter(func(r): return int(st.call(r).get("first_boss", 0)) > 0)
	return {"id": id, "name": str(e.get("name", "")), "name_pt": str(e.get("name_pt", e.get("name", ""))),
		"start": span.x, "end": span.y, "active": gs.events.is_active(e), "boss": boss_name,
		"xp": _top(hunters, func(r): return [int(st.call(r)["xp"]), r["level"]], func(r): return int(st.call(r)["xp"])),
		# the earliest first: the key is negated so the shared sort (largest first) puts it on top
		"first": _top(winners, func(r): return [-int(st.call(r)["first_boss"]), r["level"]], func(r): return int(st.call(r)["first_boss"]))}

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
