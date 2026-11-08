class_name EventService
extends RefCounted
## Timed world events (D-130, resources/data/events.json): between `start` and `end` (UTC,
## "YYYY-MM-DDTHH:MM:SS") an event raises the experience and the loot of the creatures on its
## `maps` and shortens the lever wait of the bosses it names. Several events stack by
## multiplying. Who enters the world while one runs is told (`text`). A GM can switch one
## on or off by hand (/event <id> on|off|auto, not saved: a restart goes back to the dates).

var gs: GameServer
var list: Array = []
var forced := {}                    # event id -> true (on) / false (off), set by a GM (not saved)

func _init(p_gs: GameServer) -> void:
	gs = p_gs
	list = gs.data.events_cfg.get("events", [])

func _span(e: Dictionary) -> Vector2i:
	return Vector2i(int(Time.get_unix_time_from_datetime_string(str(e.get("start", "")))),
		int(Time.get_unix_time_from_datetime_string(str(e.get("end", "")))))

func is_active(e: Dictionary) -> bool:
	var id := str(e.get("id", ""))
	if forced.has(id):
		return bool(forced[id])
	var s := _span(e)
	var now := gs.unix_time()
	return s.x > 0 and s.y > s.x and now >= s.x and now < s.y

func active() -> Array:
	return list.filter(func(e): return is_active(e))

func xp_mult(map_id: String) -> float:
	var m := 1.0
	for e in active():
		if (e.get("maps", []) as Array).has(map_id):
			m *= float(e.get("xp_mult", 1.0))
	return m

func loot_mult(map_id: String) -> float:
	var m := 1.0
	for e in active():
		if (e.get("maps", []) as Array).has(map_id):
			m *= float(e.get("loot_mult", 1.0))
	return m

func boss_cooldown_mult(boss_id: String) -> float:
	var m := 1.0
	for e in active():
		m *= float((e.get("boss_cooldown_mult", {}) as Dictionary).get(boss_id, 1.0))
	return clampf(m, 0.1, 1.0)

## Who arrives while an event runs is told what it is.
func on_enter(p: ServerPlayer) -> void:
	for e in active():
		if str(e.get("text", "")) != "":
			gs.notice(p, str(e["text"]), "info")
			gs.system_msg(p, str(e["text"]))

## GM /event: lists the events, or switches one by hand on a test server.
func command(a: Array) -> String:
	if a.is_empty():
		var out: Array = []
		for e in list:
			out.append("%s (%s .. %s)%s" % [e.get("id", ""), e.get("start", ""), e.get("end", ""), " ACTIVE" if is_active(e) else ""])
		return "Events: " + ("none" if out.is_empty() else "; ".join(PackedStringArray(out)))
	var id := str(a[0])
	if not list.any(func(e): return str(e.get("id", "")) == id):
		return "Unknown event."
	var mode := str(a[1]) if a.size() > 1 else "on"
	if mode == "auto":
		forced.erase(id)
	else:
		forced[id] = mode in ["on", "1", "true"]
	return "Event %s: %s." % [id, mode]
