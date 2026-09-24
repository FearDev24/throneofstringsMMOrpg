extends TestCase
## Runes (docs/RUNES.md): area bursts, bombs and walls of fields, binding (paralyse),
## barriers, conjuring from blank runes, and the server-side checks.

var tw: TestWorld
const O := Vector2i(61, 9)          # a clear 12x7 area of greenwood (no trees, no PZ)

func _at(dx: int, dy: int) -> Vector2i:
	return O + Vector2i(dx, dy)

func before_each() -> void:
	tw = TestWorld.make()
	tw.clear_monsters("greenwood")

func _thrower(level := 60) -> ServerPlayer:
	var p := tw.spawn_player("Thrower", "mage", "greenwood", _at(0, 0), level)
	p.skills["magic"]["level"] = 5
	for r in ["rune_ember_burst", "rune_cinder_bomb", "rune_arcane_barrier", "rune_shock_burst", "rune_cinder_wall"]:
		tw.gs.inventory.add_item(p, r, 5)
	return p

func test_area_rune_hits_every_monster_in_the_circle() -> void:
	var p := _thrower()
	var a := tw.spawn_monster("orc", "greenwood", _at(4, 0))
	var b := tw.spawn_monster("orc", "greenwood", _at(5, 1))       # inside radius 2 of a
	var c := tw.spawn_monster("orc", "greenwood", _at(8, 0))       # outside the 37-SQM circle
	tw.send(p, {"t": Proto.C_USE_RUNE, "item": "rune_ember_burst", "target": a.id})
	assert_lt(a.hp, a.max_hp, "the target is hit")
	assert_lt(b.hp, b.max_hp, "a monster next to it is hit too")
	assert_eq(c.hp, c.max_hp, "outside the circle: untouched")
	assert_eq(tw.gs.inventory.count_item(p, "rune_ember_burst"), 4, "one rune used")

func test_rune_checks_level_range_and_exhaust() -> void:
	var p := _thrower(10)
	var a := tw.spawn_monster("orc", "greenwood", _at(3, 0))
	tw.send(p, {"t": Proto.C_USE_RUNE, "item": "rune_ember_burst", "target": a.id})
	assert_eq(a.hp, a.max_hp, "level 10 cannot use a level 30 rune")
	tw.gs.experience.set_level(p, 60)
	var far := tw.spawn_monster("orc", "greenwood", _at(11, 0))
	tw.send(p, {"t": Proto.C_USE_RUNE, "item": "rune_ember_burst", "target": far.id})
	assert_eq(far.hp, far.max_hp, "more than 7 tiles away: refused")
	tw.send(p, {"t": Proto.C_USE_RUNE, "item": "rune_ember_burst", "target": a.id})
	var hp1 := a.hp
	tw.send(p, {"t": Proto.C_USE_RUNE, "item": "rune_ember_burst", "target": a.id})
	assert_eq(a.hp, hp1, "exhausted right after a rune")
	tw.send(p, {"t": Proto.C_USE_RUNE, "item": "health_potion", "x": O.x + 2, "y": O.y})
	assert_eq(a.hp, hp1, "a non-rune item cannot be thrown")

func test_bomb_fields_burn_monsters_and_expire() -> void:
	var p := _thrower()
	var o := tw.spawn_monster("orc", "greenwood", _at(4, 1))
	tw.send(p, {"t": Proto.C_USE_RUNE, "item": "rune_cinder_bomb", "x": O.x + 4, "y": O.y})
	var m := tw.gs.world.get_map("greenwood")
	assert_eq(m.fields_at.size(), 9, "a 3x3 of fire fields")
	var hp0 := o.hp
	assert_lt(hp0, o.max_hp, "the bomb lands on it: first burn")
	tw.advance(4200)
	assert_lt(o.hp, hp0, "it keeps burning (condition ticks)")
	tw.advance(121000, 500)
	assert_eq(m.fields_at.size(), 0, "fields go out after 2 minutes")

func test_wall_is_a_line_across_the_throw() -> void:
	var p := _thrower()
	tw.send(p, {"t": Proto.C_USE_RUNE, "item": "rune_cinder_wall", "x": O.x + 4, "y": O.y})
	var m := tw.gs.world.get_map("greenwood")
	var ys: Array = []
	for q in m.fields_at:
		assert_eq(q.x, O.x + 4, "thrown east: the wall runs north-south")
		ys.append(q.y)
	ys.sort()
	assert_eq(ys, [O.y - 2, O.y - 1, O.y, O.y + 1, O.y + 2], "5 fields centred on the tile")

func test_barrier_blocks_walking_and_missiles_then_expires() -> void:
	var p := _thrower()
	var m := tw.gs.world.get_map("greenwood")
	tw.send(p, {"t": Proto.C_USE_RUNE, "item": "rune_arcane_barrier", "x": O.x + 2, "y": O.y})
	assert_false(m.is_walkable(_at(2, 0)), "the barrier blocks walking")
	assert_true(m.blocks_projectile(_at(2, 0)), "and missiles")
	tw.advance(21000, 500)
	assert_true(m.is_walkable(_at(2, 0)), "gone after 20 s")

func test_binding_rune_slows_a_monster() -> void:
	var p := tw.spawn_player("Binder", "cleric", "greenwood", _at(0, 0), 60)
	p.skills["magic"]["level"] = 5
	tw.gs.inventory.add_item(p, "rune_binding_rune", 1)
	var o := tw.spawn_monster("orc", "greenwood", _at(3, 0))
	var normal := tw.gs.world.step_ms_for(o)
	tw.send(p, {"t": Proto.C_USE_RUNE, "item": "rune_binding_rune", "target": o.id})
	assert_eq(tw.gs.world.step_ms_for(o), int(normal * 2.5), "bound: 2.5x slower")
	var mage := _thrower()
	tw.gs.inventory.add_item(mage, "rune_binding_rune", 1)
	var before := o.slow_until
	tw.advance(2500)
	tw.send(mage, {"t": Proto.C_USE_RUNE, "item": "rune_binding_rune", "target": o.id})
	assert_eq(o.slow_until, before, "only clerics can use the Binding Rune")

func test_conjure_turns_a_blank_rune_into_runes() -> void:
	var p := tw.spawn_player("Maker", "mage", "greenwood", _at(0, 0), 60)
	p.mana = 5000
	tw.send(p, {"t": Proto.C_CAST, "spell": "conjure_ember_burst"})
	assert_eq(tw.gs.inventory.count_item(p, "rune_ember_burst"), 0, "no blank rune: nothing")
	tw.gs.inventory.add_item(p, "blank_rune", 1)
	tw.advance(2500)
	tw.send(p, {"t": Proto.C_CAST, "spell": "conjure_ember_burst"})
	assert_eq(tw.gs.inventory.count_item(p, "rune_ember_burst"), 4, "4 charges from one blank rune")
	assert_eq(tw.gs.inventory.count_item(p, "blank_rune"), 0, "the blank rune is used")
