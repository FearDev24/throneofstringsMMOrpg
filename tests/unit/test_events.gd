extends TestCase
## Timed world events (D-130) and the forge's achievements: an event raises XP and loot only on
## its maps and only between its dates, shortens only the bosses it names, tells who enters; the
## Sunken Forge's steps and the Forgelord unlock their achievements; the Forgelord counts for
## the Lair Lords hunts; the hunters' marker stands by the crater.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _forge_event() -> Dictionary:
	for e in tw.gs.events.list:
		if str(e["id"]) == "forge_awakens":
			return e
	return {}

func test_the_forge_event_runs_only_between_its_dates() -> void:
	var e := _forge_event()
	assert_false(e.is_empty(), "the Forge Awakens is scheduled")
	var start := int(Time.get_unix_time_from_datetime_string(str(e["start"])))
	var end := int(Time.get_unix_time_from_datetime_string(str(e["end"])))
	assert_gt(end - start, 2 * 86400, "a whole weekend")
	tw.gs.unix_offset = start - int(Time.get_unix_time_from_system()) - 60
	assert_false(tw.gs.events.is_active(e), "not before it starts")
	tw.gs.unix_offset = start - int(Time.get_unix_time_from_system()) + 60
	assert_true(tw.gs.events.is_active(e), "on while it runs")
	assert_eq(tw.gs.events.xp_mult("sunken_forge"), 1.5)
	assert_eq(tw.gs.events.loot_mult("magma_depths"), 1.25)
	assert_eq(tw.gs.events.xp_mult("town"), 1.0, "only on its maps")
	assert_eq(tw.gs.events.boss_cooldown_mult("forgelord"), 0.5)
	assert_eq(tw.gs.events.boss_cooldown_mult("orc_chief"), 1.0, "only the bosses it names")
	tw.gs.unix_offset = end - int(Time.get_unix_time_from_system()) + 60
	assert_false(tw.gs.events.is_active(e), "off after it ends")

func test_an_event_raises_the_experience_on_its_maps() -> void:
	var p := tw.spawn_player("Hunter", "warrior", "magma_depths", Vector2i(40, 7), 55)
	var m := tw.spawn_monster("magma_salamander", "magma_depths", Vector2i(41, 7))
	m.damage_by_player[p.id] = 100
	var before := p.xp
	tw.gs.experience.distribute_monster_xp(m)
	var plain := p.xp - before
	tw.gs.events.forced["forge_awakens"] = true
	before = p.xp
	tw.gs.experience.distribute_monster_xp(m)
	var during := p.xp - before
	assert_true(abs(during - int(round(plain * 1.5))) <= 2, "+50%% during the event (%d -> %d)" % [plain, during])

func test_the_forgelord_waits_half_as_long_during_the_event() -> void:
	tw.gs.events.forced["forge_awakens"] = true
	var b: Dictionary = tw.gs.bosses.by_id["forgelord"]
	var p := tw.spawn_player("Puller", "warrior", "sunken_forge", GridUtil.arr_to_v2i(b["slots"][0]), 58)
	var lever: WorldEntities.WorldObject = null
	for o in tw.gs.world.get_map("sunken_forge").objects.values():
		if o.type == "boss_lever":
			lever = o
	tw.send(p, {"t": Proto.C_BOSS_LEVER, "obj": lever.id})
	tw.advance(1500)
	var left := tw.gs.bosses.cooldown_left(p, "forgelord")
	assert_true(left > 9 * 3600 and left <= 10 * 3600, "10 hours instead of 20 (%d s)" % left)

func test_who_enters_is_told_and_gms_can_switch_it() -> void:
	assert_true(tw.gs.events.command(["forge_awakens", "on"]).contains("on"))
	var p := tw.spawn_player("Arrival", "warrior", "town", Vector2i(36, 32), 55)
	tw.clear_msgs()
	tw.gs.events.on_enter(p)
	var said := tw.msgs(p, Proto.S_NOTICE).map(func(n): return str(n["text"]))
	assert_true(said.any(func(t): return t.contains("Forge Awakens")), "told on arrival: %s" % [said])
	tw.gs.events.command(["forge_awakens", "auto"])
	assert_false(tw.gs.events.forced.has("forge_awakens"), "back to its dates")

func test_the_forge_achievements_unlock() -> void:
	var p := tw.spawn_player("Smith", "warrior", "town", Vector2i(36, 32), 58)
	tw.gs.dungeons.grant(p, "sunken_forge.bellows")
	tw.gs.dungeons.grant(p, "sunken_forge.quench")
	p.bosstiary["forgelord"] = {"seen": true, "kills": 1}
	tw.gs.achievements.check(p)
	for id in ["bellows_singer", "quencher", "mountain_heart"]:
		assert_true(p.achievements.has(id), "%s unlocked" % id)
	assert_false(p.achievements.has("forgebreaker"), "ten victories for that one")

func test_the_forgelord_counts_for_the_lair_lords_and_the_marker_stands() -> void:
	for t in tw.gs.hunting.cfg["tasks"]:
		if str(t["id"]) in ["lairlords", "elite_lairs"]:
			assert_true((t["monsters"] as Array).has("forgelord"), "%s includes the Forgelord" % t["id"])
	var found := false
	for o in tw.gs.world.get_map("ashfall_peaks").objects.values():
		if str(o.props.get("key", "")) == "forge_marker":
			found = str(o.props.get("text", "")).contains("Tamsin")
	assert_true(found, "the hunters' marker by the crater points at Tamsin")

# ---- metrics of a hunt (D-132) ---------------------------------------------------------------
func test_a_stay_on_a_map_is_recorded_with_its_kills_xp_and_events() -> void:
	tw.gs.events.forced["forge_awakens"] = true
	var p := tw.spawn_player("Tracker", "warrior", "magma_depths", Vector2i(40, 7), 55)
	tw.gs.metrics.memory.clear()
	var gained := 0
	for i in 2:
		var m := tw.spawn_monster("magma_salamander", "magma_depths", Vector2i(41 + i, 7))
		m.damage_by_player[p.id] = 100
		var before := p.xp
		tw.gs.experience.distribute_monster_xp(m)
		gained += p.xp - before
	assert_true(tw.gs.metrics.memory.filter(func(e): return e["ev"] == "hunt").is_empty(), "nothing written while it lasts")
	tw.gs.world.change_map(p, "town", Vector2i(36, 32))
	var h: Array = tw.gs.metrics.memory.filter(func(e): return e["ev"] == "hunt")
	assert_eq(h.size(), 1, "one line for the stay")
	assert_eq(str(h[0]["map"]), "magma_depths")
	assert_eq(int(h[0]["kills"]), 2)
	assert_eq(int(h[0]["xp"]), gained, "the experience it really gave")
	assert_true((h[0]["events"] as Array).has("forge_awakens"), "tagged with the event running")
	assert_true(str(h[0]["c"]) != "Tracker", "anonymous")
	tw.gs.world.change_map(p, "greenwood", Vector2i(20, 20))
	assert_eq(tw.gs.metrics.memory.filter(func(e): return e["ev"] == "hunt").size(), 1, "a stay without kills writes nothing")

# ---- the calendar (D-132) ---------------------------------------------------------------------
func test_every_scheduled_event_is_well_formed_and_none_overlap() -> void:
	var spans: Array = []
	for e in tw.gs.events.list:
		var id := str(e["id"])
		var s := int(Time.get_unix_time_from_datetime_string(str(e["start"])))
		var en := int(Time.get_unix_time_from_datetime_string(str(e["end"])))
		assert_true(s > 0 and en > s and en - s <= 4 * 86400, "%s: a valid weekend span" % id)
		for m in e.get("maps", []):
			assert_true(tw.gs.data.maps.has(str(m)), "%s: map %s exists" % [id, m])
		for b in (e.get("boss_cooldown_mult", {}) as Dictionary):
			assert_true(tw.gs.bosses.by_id.has(str(b)) and not bool(tw.gs.bosses.by_id[str(b)].get("closed", false)), "%s: boss %s is open" % [id, b])
		assert_ne(str(e["text"]), "", "%s: tells the players" % id)
		for sp in spans:
			assert_true(en <= int(sp.x) or s >= int(sp.y), "%s does not overlap another event" % id)
		spans.append(Vector2i(s, en))
	assert_gt(spans.size(), 3, "a month of weekends is scheduled")

# ---- reminders (D-133) -------------------------------------------------------------------------
func test_reminders_come_a_day_and_an_hour_before_and_at_the_start() -> void:
	var e := _forge_event()
	var start := int(Time.get_unix_time_from_datetime_string(str(e["start"])))
	var sys := int(Time.get_unix_time_from_system())
	var p := tw.spawn_player("Listener", "warrior", "town", Vector2i(36, 32), 55)
	tw.gs.unix_offset = start - 24 * 3600 - 30 - sys
	tw.gs.events._last_check = -1
	tw.gs.events.tick()                                   # the first check only sets the clock
	tw.clear_msgs()
	tw.gs.unix_offset += 90
	tw.gs.events.tick()
	var said := tw.msgs(p, Proto.S_NOTICE).map(func(n): return str(n["text"]))
	assert_true(said.any(func(t): return t.begins_with("Tomorrow: The Forge Awakens")), "a day before: %s" % [said])
	tw.clear_msgs()
	tw.gs.unix_offset += 120
	tw.gs.events.tick()
	assert_true(tw.msgs(p, Proto.S_NOTICE).is_empty(), "nothing twice")
	tw.gs.unix_offset = start - 3600 + 30 - sys
	tw.gs.events.tick()
	said = tw.msgs(p, Proto.S_NOTICE).map(func(n): return str(n["text"]))
	assert_true(said.any(func(t): return t == "In one hour: The Forge Awakens."), "an hour before: %s" % [said])
	tw.clear_msgs()
	tw.gs.unix_offset = start + 30 - sys
	tw.gs.events.tick()
	said = tw.msgs(p, Proto.S_NOTICE).map(func(n): return str(n["text"]))
	assert_true(said.any(func(t): return t.begins_with("The Forge Awakens has begun!")), "at the start: %s" % [said])
	tw.clear_msgs()
	tw.gs.events.on_enter(p)
	var lines := tw.msgs(p, Proto.S_MSG).map(func(n): return str(n.get("text", "")))
	assert_true(lines.any(func(t): return t.contains("left.")), "arrivals see the time left: %s" % [lines])
	Lang.setup()
	Lang.set_language("pt_BR")
	assert_eq(Lang.t("In one hour: The Forge Awakens."), "Em uma hora: A Forja Desperta.", "in Portuguese too")
	assert_eq(Lang.t("The Forge Awakens: 30h left."), "A Forja Desperta: faltam 30h.")
	Lang.set_language("en")
