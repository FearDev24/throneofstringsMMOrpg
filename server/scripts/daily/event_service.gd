class_name EventService
extends RefCounted
## Timed world events (D-130, resources/data/events.json): between `start` and `end` (UTC,
## "YYYY-MM-DDTHH:MM:SS") an event raises the experience and the loot of the creatures on its
## `maps` and shortens the lever wait of the bosses it names. Several events stack by
## multiplying. Who enters the world while one runs is told (`text`). A GM can switch one
## on or off by hand (/event <id> on|off|auto, not saved: a restart goes back to the dates).

var gs: GameServer
var list: Array = []
var _last_check := -1                # unix second of the last reminder check (D-133)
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

## Who arrives while an event runs is told what it is and how long is left; who arrives in the
## two days before one is told when it starts (D-133).
func on_enter(p: ServerPlayer) -> void:
	var now := gs.unix_time()
	for e in list:
		var s := _span(e)
		if is_active(e):
			if str(e.get("text", "")) != "":
				# the notice is also the chat line (client_state adds every non-error notice to
				# the chat): no second system line (mobile audit 2026-11-09)
				gs.notice(p, str(e["text"]), "info")
			if not forced.has(str(e.get("id", ""))) and s.y > now:
				gs.system_msg(p, "%s: %s left." % [str(e.get("name", "")), _hours(s.y - now)])
		elif s.x > now and s.x - now <= 48 * 3600:
			gs.system_msg(p, "%s starts in %s." % [str(e.get("name", "")), _hours(s.x - now)])

static func _hours(sec: int) -> String:
	var h := int(sec / 3600)
	if h >= 1:
		return "%dh" % h
	return "%dmin" % maxi(1, int(sec / 60))

## Reminders to everyone online (D-133): a day before an event starts, an hour before, and when
## it starts. Checked once a minute; a restart never repeats one that already passed.
func tick() -> void:
	var now := gs.unix_time()
	if _last_check < 0:
		_last_check = now
		return
	if now - _last_check < 60:
		return
	var prev := _last_check
	_last_check = now
	for e in list:
		var start := _span(e).x
		if start <= 0:
			continue
		for lead in [24 * 3600, 3600, 0]:
			var at: int = start - int(lead)
			if prev < at and now >= at:
				_remind(e, int(lead))

func _remind(e: Dictionary, lead: int) -> void:
	var text := ""
	if lead >= 24 * 3600:
		text = "Tomorrow: %s. %s" % [str(e.get("name", "")), str(e.get("text", ""))]
	elif lead >= 3600:
		text = "In one hour: %s." % str(e.get("name", ""))
	else:
		text = "%s has begun! %s" % [str(e.get("name", "")), str(e.get("text", ""))]
	for pl in gs.world.players.values():
		gs.notice(pl, text, "info")          # the toast and its chat line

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
