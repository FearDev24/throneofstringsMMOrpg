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

func test_the_test_clock_jumps_to_each_moment_only_on_a_test_server() -> void:
	var p := tw.spawn_player("Rehearsal", "warrior", "town", Vector2i(36, 32), 55)
	tw.gs.cfg.gm_insecure_test = false
	assert_eq(tw.gs.events.command(["clock", "forge_awakens", "day"]), "Only on a test server.")
	assert_eq(tw.gs.unix_offset, 0, "the clock did not move")
	tw.gs.cfg.gm_insecure_test = true
	for step in [["day", "Tomorrow: The Forge Awakens"], ["hour", "In one hour: The Forge Awakens."], ["start", "The Forge Awakens has begun!"]]:
		tw.clear_msgs()
		assert_true(tw.gs.events.command(["clock", "forge_awakens", step[0]]).begins_with("Clock:"))
		tw.gs.events.tick()
		var said := tw.msgs(p, Proto.S_NOTICE).map(func(n): return str(n["text"]))
		assert_eq(said.size(), 1, "%s: one reminder: %s" % [step[0], said])
		assert_true(said.size() == 1 and str(said[0]).begins_with(step[1]), "%s: %s" % [step[0], said])
	assert_true(tw.gs.events.is_active(_forge_event()), "running from its start")
	tw.clear_msgs()
	tw.gs.events.command(["clock", "forge_awakens", "end"])
	tw.gs.events.tick()
	assert_false(tw.gs.events.is_active(_forge_event()), "over at its end")
	assert_true(tw.msgs(p, Proto.S_NOTICE).is_empty(), "no reminder at the end")
	assert_eq(tw.gs.events.command(["clock", "reset"]), "Clock: real time.")
	assert_eq(tw.gs.unix_offset, 0)

func test_the_scoreboard_counts_hunts_and_boss_wins_only_during_the_event() -> void:
	var p := tw.spawn_player("Scorer", "warrior", "magma_depths", Vector2i(40, 7), 55)
	var m := tw.spawn_monster("magma_salamander", "magma_depths", Vector2i(41, 7))
	m.damage_by_player[p.id] = 100
	tw.gs.experience.distribute_monster_xp(m)
	assert_true(p.event_stats.is_empty(), "nothing before the event")
	tw.gs.events.forced["forge_awakens"] = true
	var before := p.xp
	tw.gs.experience.distribute_monster_xp(m)
	var s: Dictionary = p.event_stats.get("forge_awakens", {})
	assert_eq(int(s.get("xp", 0)), p.xp - before, "the experience of the kill")
	assert_eq(int(s.get("kills", 0)), 1)
	var town := tw.spawn_player("Elsewhere", "warrior", "town", Vector2i(36, 32), 55)
	var rat := tw.spawn_monster("rat", "town", Vector2i(37, 32)) if tw.gs.data.monsters.has("rat") else null
	if rat:
		rat.damage_by_player[town.id] = 10
		tw.gs.experience.distribute_monster_xp(rat)
		assert_true(town.event_stats.is_empty(), "a map outside the event does not count")
	tw.gs.events.record_boss(p, "orc_chief")
	assert_eq(int(p.event_stats["forge_awakens"]["boss"]), 0, "another event's boss")
	tw.gs.events.record_boss(p, "forgelord")
	var first := int(p.event_stats["forge_awakens"]["first_boss"])
	assert_true(first > 0 and int(p.event_stats["forge_awakens"]["boss"]) == 1)
	tw.gs.unix_offset += 3600
	tw.gs.events.record_boss(p, "forgelord")
	assert_eq(int(p.event_stats["forge_awakens"]["first_boss"]), first, "the first victory keeps its moment")
	var back := ServerPlayer.from_record(p.to_record())
	assert_eq(back.event_stats, p.event_stats, "saved with the character")

func test_the_site_ranking_shows_the_event_board() -> void:
	tw.gs.events.forced["forge_awakens"] = true
	for row in [["Ana", 9000, 0], ["Bia", 12000, 1700000000], ["Caio", 500, 1690000000]]:
		tw.gs.persistence.save_character(str(row[0]), {"name": row[0], "account": "acc_" + str(row[0]), "vocation": "warrior", "level": 60,
			"events": {"forge_awakens": {"xp": row[1], "kills": 3, "boss": 1 if int(row[2]) > 0 else 0, "first_boss": row[2]}}})
	var ev: Dictionary = Ranking.new(tw.gs).build()["event"]
	assert_eq(str(ev.get("id", "")), "forge_awakens")
	assert_eq(str(ev.get("name_pt", "")), "A Forja Desperta")
	assert_true(bool(ev.get("active", false)))
	assert_eq(str(ev.get("boss", "")), "Forgelord")
	assert_eq((ev["xp"] as Array).map(func(r): return r["name"]), ["Bia", "Ana", "Caio"], "most experience first")
	assert_eq((ev["first"] as Array).map(func(r): return r["name"]), ["Caio", "Bia"], "the earliest victory first")

func _saved(name: String, acc: String, xp: int, first := 0) -> void:
	tw.gs.persistence.save_character(name, {"name": name, "account": acc, "vocation": "warrior", "level": 60,
		"events": {"forge_awakens": {"xp": xp, "kills": 5, "boss": 1 if first > 0 else 0, "first_boss": first}}})

func _flags(name: String) -> Dictionary:
	var r = tw.gs.persistence.load_character(name)
	return r.get("flags", {}) if r is Dictionary and r.get("flags") is Dictionary else {}

func test_the_event_awards_its_champions_and_first_victor_once_when_it_ends() -> void:
	_saved("Ana", "a_ana", 9000)
	_saved("Bia", "a_bia", 12000, 1700000500)
	_saved("Caio", "a_caio", 500, 1700000100)
	_saved("Duda", "a_duda", 100)
	_saved("Overseer", "a_gm", 99999, 1600000000)
	tw.gs.security.doc["accounts"]["a_gm"] = {}
	var online := tw.spawn_player("Eli", "warrior", "magma_depths", Vector2i(40, 7), 60)
	online.event_stats["forge_awakens"] = {"xp": 10000, "kills": 9, "boss": 0, "first_boss": 0}
	var e := _forge_event()
	var end := int(Time.get_unix_time_from_datetime_string(str(e["end"])))
	tw.gs.unix_offset = end - 60 - int(Time.get_unix_time_from_system())
	tw.gs.events.award_ended()
	assert_false(_flags("Bia").has("event.forge_awakens.champion"), "nothing before the end")
	tw.clear_msgs()
	tw.gs.unix_offset = end + 30 - int(Time.get_unix_time_from_system())
	tw.gs.events.award_ended()
	for n in ["Bia", "Ana"]:
		assert_true(_flags(n).has("event.forge_awakens.champion"), "%s is a champion (saved)" % n)
	assert_true(online.flags.has("event.forge_awakens.champion"), "the online one too, on the live character")
	assert_false(_flags("Caio").has("event.forge_awakens.champion"), "fourth: no")
	assert_false(_flags("Overseer").has("event.forge_awakens.champion"), "a GM is left out")
	assert_true(_flags("Caio").has("event.forge_awakens.first"), "the earliest victory (GM left out)")
	assert_false(_flags("Bia").has("event.forge_awakens.first"))
	var said := tw.msgs(online, Proto.S_NOTICE).map(func(n): return str(n["text"]))
	assert_true(said.any(func(t): return t == "The Forge Awakens is over. Champions: Bia, Eli, Ana. First to beat the Forgelord: Caio."), "told: %s" % [said])
	# once: a later check changes nothing
	_saved("Late", "a_late", 999999)
	tw.gs.events.award_ended()
	assert_false(_flags("Late").has("event.forge_awakens.champion"), "awarded once")
	# the achievements unlock from the flags
	tw.gs.achievements.check(online)
	assert_true(online.achievements.has("ev_forge_champion"))
	Lang.setup()
	Lang.set_language("pt_BR")
	assert_eq(Lang.t("The Forge Awakens is over. Champions: Bia, Eli, Ana. First to beat the Forgelord: Caio."),
		"A Forja Desperta terminou. Campeões: Bia, Eli, Ana. Primeiro a vencer o Forgelord: Caio.")
	assert_eq(Lang.t("Forge Champion"), "Campeão da Forja")
	Lang.set_language("en")

func test_hunting_in_the_event_earns_the_took_part_achievement_and_the_motd_changes() -> void:
	assert_eq(tw.gs.events.motd(), tw.gs.cfg.motd, "the server's own outside an event")
	tw.gs.events.forced["forge_awakens"] = true
	assert_true(tw.gs.events.motd().contains("The Forge Awakens is on"), tw.gs.events.motd())
	var p := tw.spawn_player("Joiner", "warrior", "magma_depths", Vector2i(40, 7), 55)
	var m := tw.spawn_monster("magma_salamander", "magma_depths", Vector2i(41, 7))
	m.damage_by_player[p.id] = 100
	tw.gs.experience.distribute_monster_xp(m)
	tw.gs.achievements.check(p)
	assert_true(p.achievements.has("ev_forge_joined"), "took part")
	Lang.setup()
	Lang.set_language("pt_BR")
	assert_true(Lang.t(tw.gs.events.motd()).begins_with("Bem-vindo a Strings! A Forja Desperta"))
	Lang.set_language("en")
