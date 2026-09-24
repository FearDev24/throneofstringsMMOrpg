extends TestCase
## Monsters must spread around the player (take free adjacent tiles) instead of
## queueing behind each other.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()
	tw.clear_monsters("orc_lair")

func _adjacent(p: ServerPlayer, mons: Array) -> int:
	var n := 0
	for m in mons:
		if m.is_alive() and GridUtil.dist(m.pos, p.pos) == 1:
			n += 1
	return n

func test_line_of_wolves_surrounds_player() -> void:
	var p := tw.spawn_player("Bait", "warrior", "orc_lair", Vector2i(12, 10), 40)
	var mons: Array = []
	for i in 4:
		mons.append(tw.spawn_monster("wolf", "orc_lair", Vector2i(15 + i, 10)))
	tw.advance(9000)
	var adj := _adjacent(p, mons)
	var positions := []
	for m in mons: positions.append(m.pos)
	assert_eq(adj, 4, "all 4 wolves reached a free tile next to the player %s" % str(positions))

func test_six_rats_box_in_player() -> void:
	var p := tw.spawn_player("Boxed", "warrior", "orc_lair", Vector2i(12, 10), 40)
	var mons: Array = []
	for i in 6:
		mons.append(tw.spawn_monster("rat", "orc_lair", Vector2i(15 + (i % 3), 9 + int(i / 3))))
	tw.advance(12000)
	assert_ge(_adjacent(p, mons), 6, "six rats closed the box around the player")

func test_monsters_walk_diagonally_and_slower() -> void:
	var p := tw.spawn_player("Target", "warrior", "orc_lair", Vector2i(16, 12), 40)
	var w := tw.spawn_monster("wolf", "orc_lair", Vector2i(11, 7))
	tw.advance(400)
	assert_eq(w.pos, Vector2i(12, 8), "first step is diagonal toward the target")
	assert_eq(w.last_step_ms, int(round(300 * 1.4)), "diagonal step uses the slower time")
	tw.advance(4000)
	assert_eq(GridUtil.dist(w.pos, p.pos), 1, "reached the target")

func test_player_chase_uses_diagonals() -> void:
	tw.gs.monster_ai.enabled = false
	var p := tw.spawn_player("Chaser", "warrior", "orc_lair", Vector2i(6, 5), 40)
	var r := tw.spawn_monster("rat", "orc_lair", Vector2i(11, 10))
	tw.send(p, {"t": Proto.C_TARGET, "id": r.id})
	tw.advance(260)
	assert_eq(p.pos, Vector2i(7, 6), "chase step is diagonal")
