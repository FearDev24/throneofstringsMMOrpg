extends TestCase
## Classic SQM shapes (resources/data/areas.json) and the field rules for monsters.

var tw: TestWorld
const O := Vector2i(61, 9)

func before_each() -> void:
	tw = TestWorld.make()
	tw.clear_monsters("greenwood")

func _shape(name: String, origin: Vector2i, look: Vector2i) -> Array:
	return SpellService.shape_tiles(tw.gs.data.areas, name, origin, look)

func test_circle_sizes_match_the_classic_areas() -> void:
	assert_eq(_shape("CIRCLE3X3", Vector2i(20, 20), Vector2i.DOWN).size(), 37, "burst runes / divine / groundshaker")
	assert_eq(_shape("CIRCLE5X5", Vector2i(20, 20), Vector2i.DOWN).size(), 73, "fire / ice ultimate")
	assert_eq(_shape("CIRCLE6X6", Vector2i(20, 20), Vector2i.DOWN).size(), 101, "energy / earth ultimate")
	assert_eq(_shape("SQUARE1X1", Vector2i(20, 20), Vector2i.DOWN).size(), 9, "bombs, berserk")
	assert_eq(_shape("CROSS1X1", Vector2i(20, 20), Vector2i.DOWN).size(), 5, "shock burst")

func test_waves_start_in_front_and_turn_with_the_caster() -> void:
	var c := Vector2i(20, 20)
	var north := _shape("WAVE4", c, Vector2i.UP)
	assert_eq(north.size(), 12, "1 + 3 + 3 + 5")
	assert_true(north.has(Vector2i(20, 19)), "starts on the tile in front")
	assert_true(north.has(Vector2i(18, 16)) and north.has(Vector2i(22, 16)), "5 wide at the far end")
	var east := _shape("WAVE4", c, Vector2i.RIGHT)
	assert_true(east.has(Vector2i(21, 20)) and east.has(Vector2i(24, 18)), "turned east")
	var beam := _shape("BEAM5", c, Vector2i.LEFT)
	assert_eq(beam, [Vector2i(15, 20), Vector2i(16, 20), Vector2i(17, 20), Vector2i(18, 20), Vector2i(19, 20)], "5 tiles straight ahead")
	var sweep := _shape("WAVE6", c, Vector2i.DOWN)
	assert_true(sweep.has(Vector2i(19, 21)) and sweep.has(Vector2i(20, 21)) and sweep.has(Vector2i(21, 21)), "front sweep: the 3 tiles in front")

func test_walls_run_across_the_throw_and_go_diagonal() -> void:
	var t := Vector2i(20, 20)
	var ew := _shape("WALLFIELD", t, Vector2i.RIGHT)
	for q in ew:
		assert_eq(q.x, 20, "thrown east: north-south wall")
	var diag := _shape("WALLFIELD", t, Vector2i(1, -1))
	assert_eq(diag.size(), 9, "diagonal wall field")
	assert_eq(SpellService.throw_dir(Vector2i(0, 0), Vector2i(3, -3)), Vector2i(1, -1))
	assert_eq(SpellService.throw_dir(Vector2i(0, 0), Vector2i(5, -1)), Vector2i(1, 0))

func test_poison_starts_at_5_and_sums_to_100() -> void:
	var l := SpellService.poison_list(5, 100)
	assert_eq(int(l[0]), 5)
	assert_eq(int(l[l.size() - 1]), 1)
	var sum := 0
	for v in l: sum += int(v)
	assert_near(float(sum), 100.0, 5.0, "about 100 poison in total")

func test_monsters_keep_off_fields_unless_immune_walker_or_enraged() -> void:
	var p := tw.spawn_player("Bomber", "mage", "greenwood", O, 60)
	p.skills["magic"]["level"] = 5
	tw.gs.inventory.add_item(p, "rune_cinder_bomb", 1)
	tw.gs.inventory.add_item(p, "rune_venom_bomb", 1)
	tw.send(p, {"t": Proto.C_USE_RUNE, "item": "rune_cinder_bomb", "x": O.x + 4, "y": O.y})
	var m := tw.gs.world.get_map("greenwood")
	var orc := tw.spawn_monster("orc", "greenwood", O + Vector2i(6, 0))
	assert_true(m.is_blocked_for(orc, O + Vector2i(5, 0)), "an orc does not step on fire")
	orc.no_path = true
	tw.gs.combat.damage_monster(p, orc, 1)
	assert_true(orc.ignore_field_damage, "hit while it cannot reach its target")
	assert_false(m.is_blocked_for(orc, O + Vector2i(5, 0)), "now it walks through the fire")
	var chief := tw.spawn_monster("orc_chief", "greenwood", O + Vector2i(6, 2))
	assert_false(m.is_blocked_for(chief, O + Vector2i(5, 1)), "the Orc Chief walks over fire")
	tw.advance(2500)
	tw.send(p, {"t": Proto.C_USE_RUNE, "item": "rune_venom_bomb", "x": O.x + 2, "y": O.y + 2})
	var sk := tw.spawn_monster("skeleton", "greenwood", O + Vector2i(2, 4))
	var wolf := tw.spawn_monster("wolf", "greenwood", O + Vector2i(1, 4))
	assert_false(m.is_blocked_for(sk, O + Vector2i(2, 3)), "skeletons walk over venom")
	assert_true(m.is_blocked_for(wolf, O + Vector2i(1, 3)), "wolves do not")

func test_every_area_spell_uses_a_classic_shape() -> void:
	for s in tw.gs.data.spells.values():
		if s.type in ["wave", "beam", "circle", "front", "cross", "bomb", "wall"]:
			assert_true(tw.gs.data.areas.has(s.area), "%s needs an area from areas.json (has '%s')" % [s.id, s.area])
