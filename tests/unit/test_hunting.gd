extends TestCase
## Hunters' Lodge (docs/HUNTING.md, D-058): tasks from the Huntmaster, kills counted, report
## for points / xp / gold, ranks and the title, the rank shop, limits, and saving.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _huntmaster() -> WorldEntities.ServerNpc:
	for c in tw.gs.world.entities.values():
		if c is WorldEntities.ServerNpc and c.def.hunt_tasks:
			return c
	return null

func _hunter(name: String, level := 30) -> ServerPlayer:
	var n := _huntmaster()
	return tw.spawn_player(name, "warrior", n.map_id, n.pos + Vector2i(1, 0), level)

func _kill(p: ServerPlayer, monster: String, times: int) -> void:
	for i in times:
		var m := tw.spawn_monster(monster, "greenwood", Vector2i(10, 10))
		tw.gs.combat.damage_monster(p, m, m.hp + 9999)

func test_the_huntmaster_is_in_town_and_the_data_is_sound() -> void:
	var n := _huntmaster()
	assert_true(n != null, "a Huntmaster stands in the world")
	assert_eq(n.map_id, "town")
	var gd := tw.gs.data
	for t in tw.gs.hunting.tasks.values():
		for mid in t["monsters"]:
			assert_true(gd.monsters.has(str(mid)), "task %s: monster %s exists" % [t["id"], mid])
	for e in tw.gs.hunting.cfg["shop"]:
		assert_true(gd.item(str(e["item"])) != null, "shop item %s exists" % e["item"])
	var last := 0
	for r in tw.gs.hunting.cfg["ranks"]:
		assert_gt(int(r["points"]), last, "ranks go up")
		last = int(r["points"])

func test_take_kill_report() -> void:
	var p := _hunter("Stalker")
	var n := _huntmaster()
	tw.send(p, {"t": Proto.C_HUNT_TAKE, "npc": n.id, "task": "wolves"})
	assert_true(p.hunting["active"].has("wolves"))
	_kill(p, "wolf", 10)
	_kill(p, "rat", 5)
	assert_eq(int(p.hunting["active"]["wolves"]), 10, "only wolves count")
	tw.send(p, {"t": Proto.C_HUNT_REPORT, "npc": n.id, "task": "wolves"})
	assert_true(p.hunting["active"].has("wolves"), "not done yet")
	_kill(p, "wolf", 60)
	assert_eq(int(p.hunting["active"]["wolves"]), 60, "stops at the goal")
	var gold0 := p.gold
	var xp0 := p.xp
	tw.send(p, {"t": Proto.C_HUNT_REPORT, "npc": n.id, "task": "wolves"})
	assert_false(p.hunting["active"].has("wolves"))
	assert_eq(int(p.hunting["points"]), 2)
	assert_eq(p.gold - gold0, 400)
	assert_gt(p.xp, xp0)
	assert_eq(int(p.hunting["done"]["wolves"]), 1)
	var msg = tw.last(p, Proto.S_HUNT)
	assert_eq(int(msg["points"]), 2)

func test_limits() -> void:
	var p := _hunter("Greedy", 30)
	var n := _huntmaster()
	tw.send(p, {"t": Proto.C_HUNT_TAKE, "npc": n.id, "task": "vermin"})     # level 1-25: too high
	assert_false(p.hunting.get("active", {}).has("vermin"), "level range")
	for t in ["wolves", "goblins", "orcs", "undead"]:
		tw.send(p, {"t": Proto.C_HUNT_TAKE, "npc": n.id, "task": t})
	assert_eq(p.hunting["active"].size(), 3, "three tasks at once")
	tw.send(p, {"t": Proto.C_HUNT_CANCEL, "task": "orcs"})
	assert_eq(p.hunting["active"].size(), 2)
	# away from the Huntmaster nothing is taken
	tw.gs.world.change_map(p, "greenwood", Vector2i(10, 12))
	tw.send(p, {"t": Proto.C_HUNT_TAKE, "npc": n.id, "task": "orcs"})
	assert_eq(p.hunting["active"].size(), 2, "only next to the Huntmaster")
	tw.send(p, {"t": Proto.C_HUNT_TAKE, "npc": n.id, "task": "nope"})
	assert_eq(p.hunting["active"].size(), 2)

func test_ranks_title_and_shop() -> void:
	var p := _hunter("Ranked", 60)
	var n := _huntmaster()
	p.gold = 1000000
	tw.send(p, {"t": Proto.C_HUNT_BUY, "npc": n.id, "item": "trailstalker_boots"})
	assert_eq(tw.gs.inventory.count_item(p, "trailstalker_boots"), 0, "no rank: locked")
	p.hunting["points"] = 9
	tw.send(p, {"t": Proto.C_HUNT_TAKE, "npc": n.id, "task": "vermin"})   # level 60: not allowed
	tw.send(p, {"t": Proto.C_HUNT_TAKE, "npc": n.id, "task": "wolves"})
	assert_false(p.hunting["active"].has("wolves"), "level 60 is above the wolf range")
	tw.send(p, {"t": Proto.C_HUNT_TAKE, "npc": n.id, "task": "brutes"})
	_kill(p, "glacier_brute", 120)
	tw.send(p, {"t": Proto.C_HUNT_REPORT, "npc": n.id, "task": "brutes"})
	assert_eq(int(p.hunting["points"]), 14)
	assert_eq(tw.gs.hunting.rank_of(14), 1)
	assert_eq(p.title, "Trapper", "the rank is the title")
	assert_eq(str(p.net_state().get("ttl", "")), "Trapper", "others see it")
	tw.send(p, {"t": Proto.C_HUNT_BUY, "npc": n.id, "item": "trailstalker_boots"})
	assert_eq(tw.gs.inventory.count_item(p, "trailstalker_boots"), 1, "Trapper gear")
	tw.send(p, {"t": Proto.C_HUNT_BUY, "npc": n.id, "item": "trackers_hood"})
	assert_eq(tw.gs.inventory.count_item(p, "trackers_hood"), 0, "Tracker gear stays locked")
	assert_eq(tw.gs.hunting.rank_name(tw.gs.hunting.rank_of(100)), "Master of the Hunt")

func test_hunting_is_saved() -> void:
	var p := _hunter("Saver")
	p.hunting = {"points": 33, "active": {"orcs": 12}, "done": {"wolves": 3}}
	var q := ServerPlayer.from_record(p.to_record())
	assert_eq(int(q.hunting["points"]), 33)
	assert_eq(int(q.hunting["active"]["orcs"]), 12)
	assert_eq(int(q.hunting["done"]["wolves"]), 3)
