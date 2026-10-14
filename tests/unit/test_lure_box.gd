extends TestCase
## Lures and boxes (D-084, docs/DUNGEONS.md): in the Orc Fortress monsters keep chasing a
## player who leads them around the hunt (pursuit profile), give up when the player really
## gets away or leaves their ground, never enter the entrance hall or walk through walls,
## and close a box of up to eight around a player, with archers keeping their distance.

var tw: TestWorld
const MAP := "orc_fortress"

func before_each() -> void:
	tw = TestWorld.make()
	tw.clear_monsters(MAP)

func _player(name: String, pos: Vector2i, level := 40) -> ServerPlayer:
	var p := tw.spawn_player(name, "warrior", MAP, pos, level)
	p.hp = p.max_hp
	return p

## Hasted lure: the player walks faster than the orcs, like a real lure with haste.
func _haste(p: ServerPlayer, amount := 0.6) -> void:
	p.buffs["speed"] = {"amount": amount, "until": tw.now() + 600000}

## Walks like a player clicking ahead on the map: a click reaches at most 30 tiles, so the
## route is clicked in legs of 20 along the real path.
func _walk(p: ServerPlayer, to: Vector2i, max_ms := 20000) -> void:
	var t := 0
	while t < max_ms and p.pos != to:
		var path := tw.gs.world.get_map(MAP).find_path(false, p.pos, to, 300)
		var leg: Vector2i = to if path.size() <= 20 else path[19]
		tw.send(p, {"t": Proto.C_WALK_TO, "x": leg.x, "y": leg.y, "r": 0})
		var t0 := t
		while t < max_ms and p.pos != leg and t - t0 < 8000:
			tw.advance(100)
			t += 100
			p.hp = p.max_hp               # this test is about walking, not dying
	assert_eq(p.pos, to, "%s reached %s" % [p.name, to])

func _walkable_everywhere(mons: Array) -> bool:
	var m := tw.gs.world.get_map(MAP)
	for mon in mons:
		if not m.is_walkable(mon.pos) and m.objects_at.get(mon.pos) == null and not m.monster_barred(mon.pos):
			return false
	return true

func test_the_fortress_has_a_pursuit_profile() -> void:
	var md: Defs.MapDefinition = tw.gs.data.maps[MAP]
	assert_gt(int(md.chase.get("lose_distance", 0)), 0)
	assert_gt(int(md.chase.get("give_up_ms", 0)), 0)
	assert_gt(int(md.chase.get("max_chase", 0)), 0)
	var o := tw.spawn_monster("orc", MAP, Vector2i(30, 47))
	assert_eq(int(o.chase["lose_distance"]), int(md.chase["lose_distance"]), "spawned monsters carry it")
	# elsewhere the classic chase is unchanged
	var g := tw.spawn_monster("goblin", "bramble_hills", Vector2i(24, 18))
	assert_true(g.chase.is_empty(), "other maps: classic chase")

func test_a_long_lure_round_the_yard_keeps_the_orcs() -> void:
	var p := _player("Lurer", Vector2i(8, 48))
	var mons: Array = []
	for i in 3:
		mons.append(tw.spawn_monster("orc", MAP, Vector2i(12 + i, 48)))
	tw.advance(1500)
	for m in mons:
		assert_eq(m.target_id, p.id, "orc noticed the lurer")
	# walking without stopping, about 70 tiles: up the yard, east along it, round the middle
	# and back west to a box spot (the orcs' own part of the hunt: within max_chase)
	for wp in [Vector2i(8, 40), Vector2i(40, 40), Vector2i(48, 48), Vector2i(30, 48)]:
		_walk(p, wp, 40000)
	var following := 0
	for m in mons:
		if m.target_id == p.id and m.state in [ServerMonster.State.CHASE, ServerMonster.State.ATTACK]:
			following += 1
	assert_eq(following, 3, "every orc still follows the lure")
	var t := 0
	while t < 8000 and _adjacent(p, mons) < 3:
		tw.advance(250)
		t += 250
		p.hp = p.max_hp
	assert_eq(_adjacent(p, mons), 3, "they catch up and box the player when it stops")
	assert_true(_walkable_everywhere(mons), "nobody walked through a wall")

func test_the_classic_chase_drops_the_same_lure() -> void:
	# the same lure without the pursuit profile: proof the profile is what keeps them
	var p := _player("Classic", Vector2i(8, 48))
	var o := tw.spawn_monster("orc", MAP, Vector2i(12, 48))
	o.chase = {}
	tw.advance(1500)
	assert_eq(o.target_id, p.id)
	for wp in [Vector2i(8, 40), Vector2i(56, 40), Vector2i(70, 48), Vector2i(40, 48)]:
		_walk(p, wp, 40000)
	assert_ne(o.target_id, p.id, "classic: lost the target once it fell aggro*2+2 behind")

func test_greater_haste_still_escapes_a_lure() -> void:
	var p := _player("Escaper", Vector2i(8, 48))
	var o := tw.spawn_monster("orc", MAP, Vector2i(12, 48))
	tw.advance(1500)
	_haste(p, 0.7)                        # Greater Haste
	for wp in [Vector2i(8, 40), Vector2i(56, 40), Vector2i(70, 48), Vector2i(40, 48)]:
		_walk(p, wp, 40000)
	tw.advance(int(o.chase["give_up_ms"]))
	assert_ne(o.target_id, p.id, "running away with haste still works: risk stays controllable")

func test_monsters_give_up_when_the_player_really_gets_away() -> void:
	var p := _player("Runner", Vector2i(40, 48))
	var o := tw.spawn_monster("orc", MAP, Vector2i(44, 48))
	tw.advance(1500)
	assert_eq(o.target_id, p.id)
	# the player leaves for the entrance hall: monsters may not enter it
	_walk(p, Vector2i(42, 60))
	assert_true(tw.gs.world.get_map(MAP).monster_barred(p.pos), "the entrance hall is closed to monsters")
	tw.advance(int(tw.gs.data.maps[MAP].chase["give_up_ms"]) + 3000)
	assert_ne(o.target_id, p.id, "no contact for give_up_ms: it gives up")
	tw.advance(15000)
	# back home it may idle-wander within its roaming radius (a loose monster: 3 tiles)
	assert_true(GridUtil.dist(o.pos, o.spawn_pos) <= tw.gs.spawns.radius_of(o.spawn_id), "and walks back to its ground")
	assert_false(tw.gs.world.get_map(MAP).monster_barred(o.pos), "never stepped into the hall")

func test_a_lure_too_far_from_the_spawn_is_dropped() -> void:
	var p := _player("Farlure", Vector2i(8, 48))
	_haste(p, 0.2)
	var o := tw.spawn_monster("orc", MAP, Vector2i(10, 48))
	tw.advance(1500)
	var limit := int(o.chase["max_chase"])
	# far beyond the max chase distance: through the west barracks, the gallery, the east one
	for wp in [Vector2i(12, 34), Vector2i(12, 14), Vector2i(60, 12), Vector2i(72, 30), Vector2i(76, 46)]:
		_walk(p, wp, 30000)
	assert_true(GridUtil.dist(o.pos, o.spawn_pos) <= limit + 1, "never more than max_chase tiles from its spawn")
	assert_ne(o.state, ServerMonster.State.ATTACK)

func test_attacking_another_player_switches_target_and_monsters_stay_out_of_the_hall() -> void:
	var a := _player("Tank", Vector2i(30, 48))
	var b := _player("Mage", Vector2i(36, 40), 40)
	var o := tw.spawn_monster("orc", MAP, Vector2i(31, 49))
	tw.advance(1000)
	assert_eq(o.target_id, a.id, "the nearest first")
	tw.gs.monster_ai.taunt(o, b)
	assert_eq(o.target_id, b.id, "a taunt takes it over")
	# no tile of the entrance hall, the shortcut room or the exit is walkable for a monster
	var m := tw.gs.world.get_map(MAP)
	for r in tw.gs.data.maps[MAP].monster_block:
		for y in range(int(r[1]), int(r[3]) + 1):
			for x in range(int(r[0]), int(r[2]) + 1):
				assert_true(m.is_blocked_for(o, Vector2i(x, y)), "blocked %d,%d" % [x, y])

# ---- boxes ---------------------------------------------------------------------------------
func _adjacent(p: ServerPlayer, mons: Array) -> int:
	var n := 0
	for m in mons:
		if m.is_alive() and GridUtil.dist(m.pos, p.pos) == 1:
			n += 1
	return n

func _box(count: int, at := Vector2i(40, 41)) -> Array:
	var p := _player("Boxed%d" % count, at, 60)
	var mons: Array = []
	for i in count:
		mons.append(tw.spawn_monster("orc", MAP, at + Vector2i(-4 + (i % 4) * 3, 5 + i / 4)))
	var t := 0
	while t < 15000 and _adjacent(p, mons) < count:
		tw.advance(250)
		t += 250
		p.hp = p.max_hp
	return [p, mons]

func test_box_of_three() -> void:
	var r := _box(3)
	assert_eq(_adjacent(r[0], r[1]), 3)

func test_box_of_five() -> void:
	var r := _box(5)
	assert_eq(_adjacent(r[0], r[1]), 5)

func test_box_of_eight_fills_every_side() -> void:
	var r := _box(8)
	var p: ServerPlayer = r[0]
	assert_eq(_adjacent(p, r[1]), 8, "eight orcs, one on each tile around the player")
	var tiles := {}
	for m in r[1]:
		tiles[m.pos] = true
	assert_eq(tiles.size(), 8, "no two on the same tile")
	# they stay put and hit: nobody walks around uselessly once boxed
	var before: Array = r[1].map(func(m): return m.pos)
	var hp0 := p.hp
	tw.advance(2500)
	assert_eq(r[1].map(func(m): return m.pos), before, "the box holds still")
	assert_lt(p.hp, hp0, "and every side hits")

func test_box_against_a_wall_takes_the_free_sides() -> void:
	# a player with its back to the yard's north wall (x 30, y 37): 5 free tiles around it
	var at := Vector2i(30, 37)
	var p := _player("Wallback", at, 60)
	var m := tw.gs.world.get_map(MAP)
	var free := 0
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if (dx != 0 or dy != 0) and m.is_walkable(at + Vector2i(dx, dy)):
				free += 1
	var mons: Array = []
	for i in 7:
		mons.append(tw.spawn_monster("orc", MAP, at + Vector2i(-3 + i, 6)))
	tw.advance(12000)
	p.hp = p.max_hp
	assert_eq(_adjacent(p, mons), free, "every free side taken (%d), none inside the wall" % free)

func test_the_box_follows_the_tank() -> void:
	var r := _box(3)
	var p: ServerPlayer = r[0]
	# the orcs came from the south: the tank steps out north and the box closes again there
	_walk(p, p.pos + Vector2i(0, -3))
	var t := 0
	while t < 10000 and _adjacent(p, r[1]) < 3:
		tw.advance(250)
		t += 250
		p.hp = p.max_hp
	assert_eq(_adjacent(p, r[1]), 3, "the box closes again where the tank stops")

func test_archers_and_shamans_stay_out_of_the_box() -> void:
	var p := _player("Front", Vector2i(40, 41), 60)
	var mons: Array = []
	for i in 4:
		mons.append(tw.spawn_monster("orc", MAP, Vector2i(37 + i * 2, 46)))
	var ranged := [tw.spawn_monster("orc_archer", MAP, Vector2i(36, 47)), tw.spawn_monster("orc_shaman", MAP, Vector2i(44, 47))]
	var hp_min := p.max_hp
	for i in 40:
		tw.advance(250)
		hp_min = mini(hp_min, p.hp)
		p.hp = p.max_hp
	assert_eq(_adjacent(p, mons), 4, "the warriors box")
	for r in ranged:
		var d := GridUtil.dist(r.pos, p.pos)
		assert_true(d >= 2 and d <= r.def.attack_range, "%s keeps its distance (%d)" % [r.def.id, d])
	assert_lt(hp_min, p.max_hp, "and still hurts")

func test_an_archer_steps_back_from_a_player_at_its_side() -> void:
	var p := _player("Rusher", Vector2i(40, 44), 60)
	var a := tw.spawn_monster("orc_archer", MAP, Vector2i(41, 44))
	tw.advance(3000)
	p.hp = p.max_hp
	assert_ge(GridUtil.dist(a.pos, p.pos), 2, "it stepped back to shoot")

func test_a_shaman_heals_its_kin_and_bolts_the_back_line() -> void:
	var tank := _player("Tank", Vector2i(40, 41), 60)
	var back := _player("Healer", Vector2i(40, 46), 60)
	var sh := tw.spawn_monster("orc_shaman", MAP, Vector2i(44, 43))
	var o := tw.spawn_monster("orc", MAP, Vector2i(41, 42))
	o.hp = o.max_hp / 3
	sh.target_id = tank.id
	sh.state = ServerMonster.State.CHASE
	var healed := false
	var back_hit := false
	for i in 80:
		var hp0 := o.hp
		var bhp := back.hp
		tw.advance(250)
		if o.hp > hp0:
			healed = true
		if back.hp < bhp:
			back_hit = true
		tank.hp = tank.max_hp
		back.hp = back.max_hp
	assert_true(healed, "Blood Mend healed the hurt orc")
	assert_true(back_hit, "Cinder Bolt went for the player it was not targeting")

func test_two_groups_in_the_same_hall_keep_their_own_boxes() -> void:
	var a := _player("GroupA", Vector2i(10, 22), 60)
	var b := _player("GroupB", Vector2i(24, 28), 60)
	var ma: Array = []
	var mb: Array = []
	for i in 3:
		ma.append(tw.spawn_monster("orc", MAP, Vector2i(8 + i, 17)))
		mb.append(tw.spawn_monster("orc", MAP, Vector2i(26 + i, 31)))
	for i in 40:
		tw.advance(250)
		a.hp = a.max_hp
		b.hp = b.max_hp
	assert_eq(_adjacent(a, ma), 3, "group A boxed by its own orcs")
	assert_eq(_adjacent(b, mb), 3, "group B boxed by its own orcs")
