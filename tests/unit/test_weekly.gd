extends TestCase
## Weekly board (docs/HUNTING.md, D-067): a set for the character's level, the same all
## week, kill and delivery tasks, rewards without experience, the chest, a new board on
## Monday, saving. Also: lodge task experience is 25% of the kills' own experience.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _hm() -> WorldEntities.ServerNpc:
	for c in tw.gs.world.entities.values():
		if c is WorldEntities.ServerNpc and c.def.hunt_tasks:
			return c
	return null

func _p(name: String, level := 30) -> ServerPlayer:
	var n := _hm()
	var p := tw.spawn_player(name, "warrior", n.map_id, n.pos + Vector2i(1, 0), level)
	p.inventory.clear()
	return p

func test_board_fits_the_level_and_lasts_the_week() -> void:
	var p := _p("Weekly", 30)
	var b := tw.gs.weekly.board(p)
	var tasks: Array = b["tasks"]
	assert_eq(tasks.size(), 6, "6 tasks")
	assert_eq(tasks.filter(func(t): return t["kind"] == "kill").size(), 4)
	assert_eq(tasks.filter(func(t): return t["kind"] == "deliver").size(), 2)
	for t in tasks:
		if t["kind"] == "kill":
			var md: Defs.MonsterDefinition = tw.gs.data.monsters[t["target"]]
			assert_false(md.is_boss, "no bosses")
			assert_ne(md.id, "rat", "level 30 does not get vermin")
	var again: Array = tw.gs.weekly.board(p)["tasks"]
	assert_eq(again, tasks, "the same board all week")
	tw.gs.unix_offset += 7 * 86400
	assert_ne(int(tw.gs.weekly.board(p)["week"]), int(b["week"]), "a new board next week")

func test_kills_and_deliveries_reward_without_experience() -> void:
	var p := _p("Hunter", 30)
	var n := _hm()
	p.forge = {"threads": 0}
	var tasks: Array = tw.gs.weekly.board(p)["tasks"]
	var kt: Dictionary = tasks.filter(func(t): return t["kind"] == "kill")[0]
	var xp0 := p.xp
	var pts0 := tw.gs.hunting.points(p)
	kt["progress"] = int(kt["count"]) - 1
	var m := tw.spawn_monster(str(kt["target"]), "greenwood", Vector2i(10, 10))
	var gold0 := p.gold
	tw.gs.combat.damage_monster(p, m, m.hp + 9999)
	assert_true(bool(kt["done"]), "the last kill finishes it")
	assert_eq(tw.gs.hunting.points(p), pts0 + 1, "+1 lodge point")
	assert_ge(int(p.forge["threads"]), 15, "+15 soul threads (the kill itself may add one)")
	assert_gt(p.gold - gold0, 0, "coins")
	# the creature died on another map, so its own experience is not given either:
	# whatever the player got would have come from the task, and it is nothing
	assert_eq(p.xp - xp0, 0, "the weekly task gives no experience")
	var dt: Dictionary = tasks.filter(func(t): return t["kind"] == "deliver")[0]
	var idx := tasks.find(dt)
	tw.gs.inventory.add_item(p, str(dt["target"]), 3)
	tw.send(p, {"t": Proto.C_WEEKLY_DELIVER, "npc": n.id, "idx": idx})
	assert_eq(int(dt["progress"]), 3, "partial delivery")
	assert_eq(tw.gs.inventory.count_item(p, str(dt["target"])), 0, "the items are taken")
	tw.gs.inventory.add_item(p, str(dt["target"]), int(dt["count"]))
	tw.send(p, {"t": Proto.C_WEEKLY_DELIVER, "npc": n.id, "idx": idx})
	assert_true(bool(dt["done"]))
	assert_eq(tw.gs.inventory.count_item(p, str(dt["target"])), 3, "only what was needed")

func test_weekly_chest() -> void:
	var p := _p("Chest", 30)
	var n := _hm()
	tw.send(p, {"t": Proto.C_WEEKLY_CLAIM, "npc": n.id})
	assert_false(bool(tw.gs.weekly.board(p)["chest"]), "not before every task is done")
	for t in tw.gs.weekly.board(p)["tasks"]:
		t["done"] = true
	var pts := tw.gs.hunting.points(p)
	tw.send(p, {"t": Proto.C_WEEKLY_CLAIM, "npc": n.id})
	assert_true(bool(tw.gs.weekly.board(p)["chest"]))
	assert_eq(tw.gs.inventory.count_item(p, "loom_heart"), 1)
	assert_eq(tw.gs.hunting.points(p), pts + 3)
	tw.send(p, {"t": Proto.C_WEEKLY_CLAIM, "npc": n.id})
	assert_eq(tw.gs.inventory.count_item(p, "loom_heart"), 1, "once a week")
	var q := ServerPlayer.from_record(p.to_record())
	assert_true(bool(q.weekly["chest"]), "saved")
	assert_eq(q.weekly["tasks"].size(), 6)

func test_lodge_task_experience_is_a_quarter_of_the_kills() -> void:
	var gd := tw.gs.data
	for t in tw.gs.hunting.cfg["tasks"]:
		if bool(t.get("furious", false)):
			continue
		var avg := 0.0
		for mid in t["monsters"]:
			avg += gd.monsters[str(mid)].xp
		avg /= t["monsters"].size()
		assert_lt(int(t["xp"]), int(avg * int(t["kills"]) * 0.3) + 101, "%s: at most ~25%% of the kills' experience" % t["id"])
