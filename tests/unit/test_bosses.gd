extends TestCase
## Boss levers (5 plates, the only way in), 20 h cooldown, one group per room, time limit,
## and the Bosstiary (seen / kills / loot bonus). docs/BOSSES.md

var tw: TestWorld
var gd: GameData

func before_each() -> void:
	tw = TestWorld.make()
	gd = tw.gs.data

func _boss(id: String) -> Dictionary:
	return tw.gs.bosses.by_id[id]

func _lever(b: Dictionary) -> WorldEntities.WorldObject:
	for o in tw.gs.world.objects.values():
		if o.type == "boss_lever" and o.map_id == str(b["lever_map"]) and o.pos == GridUtil.arr_to_v2i(b["lever"]):
			return o
	return null

func _on_plate(name: String, b: Dictionary, i: int) -> ServerPlayer:
	var p := tw.spawn_player(name, "warrior", str(b["lever_map"]), Vector2i(-1, -1), 60)
	tw.gs.world.change_map(p, str(b["lever_map"]), GridUtil.arr_to_v2i(b["slots"][i]))
	return p

func test_boss_rooms_are_reached_only_by_their_lever() -> void:
	for b in gd.bosses_cfg["bosses"]:
		# D-085: a boss waiting for its dungeon has no lever at all (and no other way in)
		assert_true((_lever(b) == null) if bool(b.get("closed", false)) else (_lever(b) != null), "%s has its lever (unless closed)" % b["id"])
		for m in gd.maps.values():
			for t in m.teleports:
				assert_ne(str(t["to_map"]), str(b["room_map"]), "no portal leads into %s (from %s)" % [b["room_map"], m.id])
		for s in gd.maps[str(b["room_map"])].spawns:
			assert_ne(s.monster, str(b["id"]), "%s does not respawn by itself" % b["id"])

func test_pull_takes_the_group_on_the_plates_in() -> void:
	var b := _boss("orc_chief")
	var a := _on_plate("Alpha", b, 0)
	var c := _on_plate("Charlie", b, 2)
	var e := _on_plate("Echo", b, 4)
	var off := tw.spawn_player("Outsider", "warrior", str(b["lever_map"]), Vector2i(-1, -1), 60)
	tw.gs.world.change_map(off, str(b["lever_map"]), GridUtil.arr_to_v2i(b["exit"]))
	tw.send(a, {"t": Proto.C_BOSS_LEVER, "obj": _lever(b).id})
	tw.advance(800)                 # the lever moves, then the group goes in
	for p in [a, c, e]:
		assert_eq(p.map_id, str(b["room_map"]), "%s went in" % p.name)
		assert_gt(tw.gs.bosses.cooldown_left(p, "orc_chief"), 19 * 3600, "%s has the 20 h cooldown" % p.name)
		assert_true(bool(p.bosstiary["orc_chief"]["seen"]), "%s has met the boss" % p.name)
	assert_eq(off.map_id, str(b["lever_map"]), "who is not on a plate stays outside")
	var bosses := tw.gs.world.get_map(str(b["room_map"])).creatures.values().filter(func(x): return x is ServerMonster and x.def.id == "orc_chief")
	assert_eq(bosses.size(), 1, "the boss is waiting inside")

func test_only_plate_one_pulls_and_rules_block() -> void:
	var b := _boss("orc_chief")              # the bosses with a lever (D-085)
	var second := _on_plate("Second", b, 1)
	tw.send(second, {"t": Proto.C_BOSS_LEVER, "obj": _lever(b).id})
	tw.advance(800)                 # the lever moves, then the group goes in
	assert_eq(second.map_id, str(b["lever_map"]), "only the player on the first plate can pull")
	var first := _on_plate("First", b, 0)
	tw.send(first, {"t": Proto.C_BOSS_LEVER, "obj": _lever(b).id})
	tw.advance(800)                 # the lever moves, then the group goes in
	assert_eq(first.map_id, str(b["room_map"]))
	# room occupied: another group cannot go in
	var other := _on_plate("Other", b, 0)
	tw.send(other, {"t": Proto.C_BOSS_LEVER, "obj": _lever(b).id})
	tw.advance(800)                 # the lever moves, then the group goes in
	assert_eq(other.map_id, str(b["lever_map"]), "one group at a time")
	# back outside, the cooldown blocks the same player (and the whole group with them)
	tw.gs.world.change_map(first, str(b["lever_map"]), GridUtil.arr_to_v2i(b["exit"]))
	tw.gs.world.change_map(second, str(b["lever_map"]), GridUtil.arr_to_v2i(b["exit"]))
	tw.gs.world.change_map(first, str(b["lever_map"]), GridUtil.arr_to_v2i(b["slots"][1]))
	tw.send(other, {"t": Proto.C_BOSS_LEVER, "obj": _lever(b).id})
	tw.advance(800)                 # the lever moves, then the group goes in
	assert_eq(other.map_id, str(b["lever_map"]), "a player on cooldown keeps the whole group out")
	assert_eq(first.map_id, str(b["lever_map"]))
	# 20 h later it works again
	tw.gs.unix_offset += 20 * 3600 + 1
	tw.send(other, {"t": Proto.C_BOSS_LEVER, "obj": _lever(b).id})
	tw.advance(800)                 # the lever moves, then the group goes in
	assert_eq(other.map_id, str(b["room_map"]), "after the cooldown the lever works")

func test_time_limit_takes_the_group_out() -> void:
	var b := _boss("orc_chief")
	var p := _on_plate("Slowpoke", b, 0)
	p.is_admin = true                               # only the time limit is tested here: the boss must not kill it
	p.gm = {"god": true}
	tw.send(p, {"t": Proto.C_BOSS_LEVER, "obj": _lever(b).id})
	tw.advance(800)                 # the lever moves, then the group goes in
	assert_eq(p.map_id, str(b["room_map"]))
	tw.advance(int(gd.bosses_cfg["room_minutes"]) * 60000 + 1000, 1000)
	assert_eq(p.map_id, str(b["lever_map"]), "out when the time is over")

func test_bosstiary_kills_and_loot_bonus() -> void:
	var b := _boss("orc_chief")
	var p := _on_plate("Hunter", b, 0)
	assert_eq(tw.gs.bosses.loot_mult(p, "orc_chief"), 1.0, "no bonus before any kill")
	for k in 3:
		var m := tw.spawn_monster("orc_chief", str(b["room_map"]), GridUtil.arr_to_v2i(b["boss_pos"]))
		tw.gs.combat.damage_monster(p, m, m.hp + 1000)
	assert_eq(int(p.bosstiary["orc_chief"]["kills"]), 3)
	assert_eq(tw.gs.bosses.bonus_for_kills(3), 10, "3 kills: +10%")
	assert_eq(tw.gs.bosses.loot_mult(p, "orc_chief"), 1.10)
	tw.send(p, {"t": Proto.C_BOSSTIARY_GET})
	var msg = tw.last(p, Proto.S_BOSSTIARY)
	var e: Dictionary = msg["entries"].filter(func(x): return x["id"] == "orc_chief")[0]
	assert_eq(int(e["kills"]), 3)
	assert_eq(int(e["bonus"]), 10)
	assert_eq(int(e["next"]["kills"]), 10, "next stage shown")
	var unknown: Dictionary = msg["entries"].filter(func(x): return x["id"] == "hoarfrost_wyrm")[0]
	assert_false(bool(unknown["seen"]), "bosses never met stay unknown")

func test_bosstiary_and_cooldowns_are_saved() -> void:
	var p := tw.spawn_player("Saver", "warrior", "town", Vector2i(-1, -1), 30)
	p.bosstiary = {"orc_chief": {"seen": true, "kills": 4}}
	p.boss_cooldowns = {"orc_chief": 123456789}
	var q := ServerPlayer.from_record(p.to_record())
	assert_eq(int(q.bosstiary["orc_chief"]["kills"]), 4)
	assert_eq(int(q.boss_cooldowns["orc_chief"]), 123456789)

func test_lever_area_is_a_safe_zone_without_monsters() -> void:
	for b in gd.bosses_cfg["bosses"]:
		if bool(b.get("closed", false)):
			continue                    # D-085: no lever, no plates, no safe zone
		var m := tw.gs.world.get_map(str(b["lever_map"]))
		var r: Array = b["safe"]
		for t in [b["lever"]] + b["slots"]:
			var p := GridUtil.arr_to_v2i(t)
			if p != GridUtil.arr_to_v2i(b["lever"]):
				assert_true(m.is_pz(p), "%s: plate %s is in the protection zone" % [b["id"], p])
		for sp in gd.maps[str(b["lever_map"])].spawns:
			var c: Vector2i = sp.center
			assert_false(c.x >= int(r[0]) and c.y >= int(r[1]) and c.x <= int(r[2]) and c.y <= int(r[3]), "%s: no spawn inside the safe zone (%s)" % [b["id"], sp.id])
		# a monster cannot step into it
		var mon := tw.spawn_monster("rat", str(b["lever_map"]), GridUtil.arr_to_v2i(b["exit"]) + Vector2i(0, 4))
		assert_true(m.is_blocked_for(mon, GridUtil.arr_to_v2i(b["slots"][2])), "%s: monsters cannot enter the safe zone" % b["id"])

func test_boss_fights_in_its_room_and_goes_home_when_left_alone() -> void:
	var b := _boss("orc_chief")
	var p := _on_plate("Kiter", b, 0)
	tw.send(p, {"t": Proto.C_BOSS_LEVER, "obj": _lever(b).id})
	tw.advance(800)
	var boss: ServerMonster = null
	for c in tw.gs.world.get_map(str(b["room_map"])).creatures.values():
		if c is ServerMonster and c.def.id == "orc_chief": boss = c
	tw.gs.world.change_map(p, str(b["room_map"]), Vector2i(4, 10))
	tw.gs.combat.damage_monster(p, boss, 5)              # pull it from afar
	tw.advance(12000)
	assert_lt(GridUtil.dist(boss.pos, p.pos), 2, "it follows its attacker across the room")
	# the attacker leaves: the boss walks back to its spot and heals
	tw.gs.world.change_map(p, str(b["lever_map"]), GridUtil.arr_to_v2i(b["exit"]))
	tw.advance(15000)
	assert_lt(GridUtil.dist(boss.pos, boss.spawn_pos), 3, "back at its spot")
	assert_eq(boss.hp, boss.max_hp, "healed back home")
	tw.advance(30000)
	assert_lt(GridUtil.dist(boss.pos, boss.spawn_pos), 3, "idle, it stays by its spot")

func test_the_boss_can_be_targeted_from_the_entry() -> void:
	var limit := gd.combat.max_target_distance
	for b in gd.bosses_cfg["bosses"]:
		var d := GridUtil.dist(GridUtil.arr_to_v2i(b["entry"]), GridUtil.arr_to_v2i(b["boss_pos"]))
		assert_lt(d + 2, limit + 1, "%s: its spot (plus its idle roam of 2) is within target range of the entry" % b["id"])

## The group is noticed as soon as it walks in, even from the far end of the room (D-070).
func test_the_boss_notices_the_group_anywhere_in_its_room() -> void:
	for id in ["orc_chief"]:
		var b := _boss(id)
		var p := _on_plate("Shy" + id.left(4), b, 0)
		tw.send(p, {"t": Proto.C_BOSS_LEVER, "obj": _lever(b).id})
		tw.advance(800)
		assert_eq(p.map_id, str(b["room_map"]), "%s: went in" % id)
		var boss: ServerMonster = null
		for c in tw.gs.world.get_map(str(b["room_map"])).creatures.values():
			if c is ServerMonster and c.def.id == id: boss = c
		tw.gs.world.change_map(p, str(b["room_map"]), Vector2i(3, 3))    # the farthest corner
		assert_gt(GridUtil.dist(boss.pos, p.pos), boss.def.aggro_radius, "%s: the player is beyond its normal sight" % id)
		tw.advance(3000)
		assert_eq(boss.target_id, p.id, "%s: it comes for the player anyway" % id)
		tw.gs.world.change_map(p, str(b["lever_map"]), GridUtil.arr_to_v2i(b["exit"]))
