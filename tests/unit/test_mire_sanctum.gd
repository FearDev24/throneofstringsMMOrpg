extends TestCase
## The Mire Matriarch's Sanctum (Update 3.0, D-089, docs/DUNGEONS.md): the map and its access,
## the three puzzles (purification, sluices, the Heart) with their per-character progress, the
## lever room moved into the Sanctum, the shortcut earned by a real victory and the migration
## of earlier victories.

var tw: TestWorld
const MAP := "matriarch_sanctum"

func before_each() -> void:
	tw = TestWorld.make()
	tw.clear_monsters(MAP)

func _obj(key_or_name: String) -> WorldEntities.WorldObject:
	for o in tw.gs.world.get_map(MAP).objects.values():
		if str(o.props.get("key", "")) == key_or_name or o.type == key_or_name or str(o.props.get("name", "")) == key_or_name:
			return o
	return null

func _objs(sprite: String) -> Array:
	return tw.gs.world.get_map(MAP).objects.values().filter(func(o): return str(o.props.get("sprite", "")) == sprite)

## Stands the player on a free tile next to the object and uses it.
func _use(p: ServerPlayer, o: WorldEntities.WorldObject) -> void:
	var m := tw.gs.world.get_map(o.map_id)
	if p.map_id != o.map_id or GridUtil.dist(p.pos, o.pos) > 1:
		for d in [Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			if m.is_walkable(o.pos + d) and not m.is_blocked_for(p, o.pos + d):
				if p.map_id != o.map_id:
					tw.gs.world.change_map(p, o.map_id, o.pos + d)
				else:
					m.move_creature(p, o.pos + d)
				break
	tw.send(p, {"t": Proto.C_OBJECT_USE, "obj": o.id})

func _notice(p: ServerPlayer) -> String:
	var n = tw.last(p, Proto.S_NOTICE)
	return str(n.get("text", "")) if n else ""

func _hero(name := "Seeker", lvl := 50) -> ServerPlayer:
	return tw.spawn_player(name, "warrior", MAP, Vector2i(42, 60), lvl)

func _count(p: ServerPlayer, item: String) -> int:
	return tw.gs.inventory.count_item(p, item)

# ---- map ------------------------------------------------------------------------------------
func test_every_place_is_reachable_and_the_entrance_and_lever_room_are_safe() -> void:
	var m := tw.gs.world.get_map(MAP)
	var entry := Vector2i(42, 60)
	assert_true(m.is_pz(entry) or m.monster_barred(entry), "the entrance is closed to monsters")
	for sd in tw.gs.data.maps[MAP].spawns:
		assert_true(m.is_walkable(sd.center), "spawn %s stands on floor" % sd.id)
	for o in m.objects.values():
		var ok := false
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				if (dx != 0 or dy != 0) and m.is_walkable(o.pos + Vector2i(dx, dy)):
					ok = true
		assert_true(ok, "%s %s at %s can be used" % [o.type, o.props.get("name", ""), o.pos])
	var b: Dictionary = tw.gs.bosses.by_id["mire_matriarch"]
	for s in b["slots"]:
		assert_true(m.is_pz(GridUtil.arr_to_v2i(s)), "plate %s is in the safe zone" % [s])
	var mon := tw.spawn_monster("drowned_sentry", MAP, Vector2i(42, 47))
	for y in range(55, 63):
		assert_true(m.is_blocked_for(mon, Vector2i(42, y)), "no monster in the entrance (42,%d)" % y)
	# a full lap: entrance -> garden -> nave -> sluice hall and back, both ways
	var lap := [Vector2i(42, 56), Vector2i(20, 34), Vector2i(42, 40), Vector2i(64, 42), Vector2i(42, 56)]
	for i in lap.size() - 1:
		assert_false(m.find_path(false, lap[i], lap[i + 1], 600).is_empty(), "%s -> %s" % [lap[i], lap[i + 1]])
		assert_false(m.find_path(false, lap[i + 1], lap[i], 600).is_empty(), "%s -> %s" % [lap[i + 1], lap[i]])

func test_the_sanctum_gate_opens_after_the_seal_quest_and_leads_back() -> void:
	var p := tw.spawn_player("Walker", "warrior", "rootwood_hollow", Vector2i(72, 55), 45)
	var gate: WorldEntities.WorldObject = null
	for o in tw.gs.world.get_map("rootwood_hollow").objects.values():
		if str(o.props.get("to_map", "")) == MAP:
			gate = o
	assert_true(gate != null, "the Sanctum Gate stands in the Rootwood")
	tw.send(p, {"t": Proto.C_OBJECT_USE, "obj": gate.id})
	assert_eq(p.map_id, "rootwood_hollow", "closed before the quest")
	p.quests["mire_waters_open"] = {"state": "done", "progress": {}}
	tw.send(p, {"t": Proto.C_OBJECT_USE, "obj": gate.id})
	assert_eq(p.map_id, MAP, "open after it")
	assert_true(GridUtil.dist(p.pos, Vector2i(42, 60)) <= 2, "lands in the entrance: %s" % p.pos)
	var out := _obj("Sanctum Gate")
	_use(p, out)
	assert_eq(p.map_id, "rootwood_hollow", "and the way out leads back")

# ---- puzzle 1: purification ---------------------------------------------------------------------
func test_gathering_gives_the_item_and_the_spot_regrows_per_character() -> void:
	var p := _hero()
	var q := _hero("Other")
	var bed: WorldEntities.WorldObject = _objs("shell_bed")[0]
	_use(p, bed)
	assert_eq(_count(p, "bog_snail_shell"), 2, "two shells")
	_use(p, bed)
	assert_eq(_count(p, "bog_snail_shell"), 2, "picked clean for a while")
	assert_true(_notice(p).contains("grow back"))
	_use(q, bed)
	assert_eq(_count(q, "bog_snail_shell"), 2, "another character is not affected")
	p.flags["gather.%s.%d.%d" % [MAP, bed.pos.x, bed.pos.y]] = tw.gs.unix_time() - 1
	_use(p, bed)
	assert_eq(_count(p, "bog_snail_shell"), 4, "grown back")

func test_brewing_takes_all_or_nothing() -> void:
	var p := _hero()
	var kiln := _obj("Lime Kiln")
	tw.gs.inventory.add_item(p, "bog_snail_shell", 2)
	_use(p, kiln)
	assert_eq(_count(p, "quicklime"), 0)
	assert_eq(_count(p, "bog_snail_shell"), 2, "nothing taken when something is missing")
	assert_true(_notice(p).contains("Still missing"), _notice(p))
	tw.gs.inventory.add_item(p, "bog_snail_shell", 1)
	_use(p, kiln)
	assert_eq(_count(p, "quicklime"), 1, "quicklime")
	assert_eq(_count(p, "bog_snail_shell"), 0)
	tw.gs.inventory.add_item(p, "spore_sac", 2)
	tw.gs.inventory.add_item(p, "moonreed", 2)
	tw.gs.inventory.add_item(p, "venom_gland", 2)
	_use(p, _obj("Herb Mortar"))
	_use(p, _obj("Abbey Still"))
	assert_eq(_count(p, "sporebane_paste"), 1)
	assert_eq(_count(p, "antivenom_draught"), 1)

func test_each_spring_takes_only_its_own_cure_and_the_wellhead_needs_all_three() -> void:
	var p := _hero()
	for it in ["quicklime", "sporebane_paste", "antivenom_draught"]:
		tw.gs.inventory.add_item(p, it, 1)
	var well := _obj("wellhead")
	_use(p, well)
	assert_false(p.flags.has("mire_sanctum.waters"), "the wellhead waits for the springs")
	# the wrong cure is simply refused (and kept), without naming the right one
	tw.gs.inventory.remove_item(p, "quicklime", 1)
	_use(p, _obj("spring_spawn"))
	assert_false(p.flags.has("mire_sanctum.spring_spawn"))
	assert_eq(_count(p, "sporebane_paste"), 1, "the paste was not used on the wrong spring")
	assert_false(_notice(p).contains("Quicklime"), "no answer given away: %s" % _notice(p))
	tw.gs.inventory.add_item(p, "quicklime", 1)
	_use(p, _obj("spring_spawn"))
	_use(p, _obj("spring_fungus"))
	_use(p, _obj("spring_venom"))
	for k in ["spawn", "fungus", "venom"]:
		assert_true(p.flags.has("mire_sanctum.spring_" + k), k)
	assert_eq(_count(p, "quicklime") + _count(p, "sporebane_paste") + _count(p, "antivenom_draught"), 0)
	_use(p, well)
	assert_true(p.flags.has("mire_sanctum.waters"), "three clean springs: the waters run clean")
	var lit: Array = tw.gs.dungeons.lit_objects(p)
	assert_true(lit.has(well.id) and lit.has(_obj("spring_venom").id), "shown lit for this character")

# ---- puzzle 2: sluices ----------------------------------------------------------------------------
func test_the_sluices_need_the_right_state_with_the_root_last() -> void:
	var p := _hero()
	var moon := _obj("Moon Sluice")
	var sun := _obj("Sun Sluice")
	var root := _obj("Root Sluice")
	var gauge := _obj("Water Gauge")
	var stair := _obj("Flooded Stair")
	_use(p, stair)
	assert_true(p.pos.y >= 30, "the stair is drowned")
	_use(p, root)
	_use(p, moon)
	assert_false(p.flags.has("mire_sanctum.sluice"), "right state, but the Root was not last")
	assert_true(_notice(p).contains("rushes back"), _notice(p))
	_use(p, gauge)
	var r = tw.last(p, Proto.S_READ)
	assert_true(str(r["text"]).contains("lowest"), "the gauge shows how close: %s" % r["text"])
	_use(p, sun)
	_use(p, sun)                                       # a wrong turn and back costs nothing
	_use(p, root)
	assert_false(p.flags.has("mire_sanctum.sluice"))
	_use(p, root)
	assert_true(p.flags.has("mire_sanctum.sluice"), "Moon open, Sun shut, Root last")
	_use(p, gauge)
	assert_true(str(tw.last(p, Proto.S_READ)["text"]).contains("dry"))
	_use(p, moon)
	assert_true(p.flags.has("mire_sanctum.sluice"), "solved stays solved")
	tw.gs.world.get_map(MAP).move_creature(p, Vector2i(64, 30))
	_use(p, stair)
	assert_true(p.pos.y <= 28, "down the drained stair: %s" % p.pos)

# ---- puzzle 3: the Heart -----------------------------------------------------------------------------
func test_the_veins_wake_only_for_finished_tasks_in_the_murals_order() -> void:
	var p := _hero()
	var water := _obj("vein_water")
	var stone := _obj("vein_stone")
	var brood := _obj("vein_brood")
	var gate := _obj("Heart Gate")
	_use(p, water)
	assert_true(_notice(p).contains("still foul"), "a dead vein says which task is left")
	assert_eq(int(p.flags.get("mire_sanctum.heart_rite.step", 0)), 0)
	p.flags["mire_sanctum.waters"] = 1
	p.flags["mire_sanctum.sluice"] = 1
	var cradle := _obj("cradle")
	tw.gs.inventory.add_item(p, "brood_sac", 1)
	_use(p, cradle)
	assert_false(p.flags.has("mire_sanctum.brood"), "a sac alone is not enough")
	assert_eq(_count(p, "brood_sac"), 1, "and nothing was taken")
	tw.gs.inventory.add_item(p, "spawn_jelly", 2)
	_use(p, cradle)
	assert_true(p.flags.has("mire_sanctum.brood"))
	_use(p, stone)                                    # out of order
	assert_eq(int(p.flags.get("mire_sanctum.heart_rite.step", 0)), 0, "the rite starts over")
	_use(p, gate)
	assert_false(p.flags.has("mire_sanctum.heart"), "the Heart Gate stays shut")
	_use(p, water)
	_use(p, stone)
	_use(p, brood)
	assert_true(p.flags.has("mire_sanctum.heart_rite"), "water, stone, brood")
	tw.gs.world.get_map(MAP).move_creature(p, Vector2i(38, 8))
	_use(p, gate)
	assert_true(p.flags.has("mire_sanctum.heart"))
	assert_true(tw.gs.world.get_map(MAP).is_pz(p.pos) or p.pos.y <= 6, "through to the lever room: %s" % p.pos)

func test_the_quest_follows_the_three_flags() -> void:
	var p := _hero()
	p.quests["mire_waters_open"] = {"state": "done", "progress": {}}
	var q: Defs.QuestDefinition = tw.gs.data.quests["mire_heart"]
	p.quests["mire_heart"] = {"state": "active", "progress": {}}
	for f in ["mire_sanctum.waters", "mire_sanctum.sluice", "mire_sanctum.heart"]:
		assert_false(tw.gs.quests.is_complete(p, q), "not before %s" % f)
		p.flags[f] = 1
	assert_true(tw.gs.quests.is_complete(p, q), "all three flags")

func test_progress_is_per_character_and_shared_only_with_party_members_close_by() -> void:
	var a := _hero("Leader")
	var b := _hero("Friend")
	var c := _hero("Stranger")
	tw.send(a, {"t": Proto.C_PARTY_INVITE, "id": b.id})
	tw.send(b, {"t": Proto.C_PARTY_ACCEPT, "id": a.id})
	assert_true(tw.gs.party.same_party(a, b))
	for it in ["quicklime", "sporebane_paste", "antivenom_draught"]:
		tw.gs.inventory.add_item(a, it, 1)
	var spring := _obj("spring_spawn")
	tw.gs.world.get_map(MAP).move_creature(b, spring.pos + Vector2i(2, 1))
	tw.gs.world.get_map(MAP).move_creature(c, spring.pos + Vector2i(2, 2))
	_use(a, spring)
	assert_true(a.flags.has("mire_sanctum.spring_spawn"))
	assert_true(b.flags.has("mire_sanctum.spring_spawn"), "a party member close by took part")
	assert_false(c.flags.has("mire_sanctum.spring_spawn"), "a stranger did not")

func test_progress_survives_a_save() -> void:
	var p := _hero("Saver")
	p.flags["mire_sanctum.waters"] = 1
	_use(p, _obj("Moon Sluice"))
	tw.gs.player_sessions.save_player(p)
	var back := ServerPlayer.from_record(tw.gs.persistence.load_character("Saver"))
	assert_true(back.flags.has("mire_sanctum.waters"))
	assert_eq(int(back.flags.get("mire_sanctum.sluice.valve.moon", 0)), 1, "the valves' state too")
	assert_eq(int(tw.gs.dungeons._valve_state(back, "mire_sanctum.sluice").get("moon", 0)), 1)

# ---- lever, shortcut, migration -----------------------------------------------------------------
func test_the_matriarchs_lever_stands_in_the_sanctum_only() -> void:
	var b: Dictionary = tw.gs.bosses.by_id["mire_matriarch"]
	assert_false(bool(b.get("closed", false)), "her dungeon is open")
	assert_eq(str(b["lever_map"]), MAP)
	for o in tw.gs.world.get_map("frostfen_reach").objects.values():
		assert_true(o.type != "boss_lever" or tw.gs.bosses.lever_boss(o).get("id", "") != "mire_matriarch", "no old lever in Frostfen")
	assert_false(tw.gs.data.extra_pz("frostfen_reach", Vector2i(62, 32)), "no old safe zone in Frostfen")
	for t in tw.gs.data.maps["matriarch_lair"].teleports:
		assert_eq(str(t["to_map"]), MAP, "the bog's way out leads back to the lever room")
	var lever := _obj("boss_lever")
	assert_eq(str(tw.gs.bosses.lever_boss(lever).get("id", "")), "mire_matriarch")
	var p := tw.spawn_player("Diver", "warrior", MAP, GridUtil.arr_to_v2i(b["slots"][0]), 55)
	tw.send(p, {"t": Proto.C_BOSS_LEVER, "obj": lever.id})
	tw.advance(1500)
	assert_eq(p.map_id, "matriarch_lair", "in her bog")
	assert_gt(tw.gs.bosses.cooldown_left(p, "mire_matriarch"), 19 * 3600, "20 h cooldown")
	assert_eq(int(tw.gs.data.bosses_cfg.get("room_minutes", 0)), 30)

func test_a_real_victory_opens_the_side_door_and_the_pearl_pool() -> void:
	var p := _hero("Victor", 55)
	var door := _obj("Side Door")
	var pool := _obj("Pearl Pool")
	_use(p, door)
	assert_true(p.pos.x <= 51, "barred without a victory")
	p.flags["matriarch_sanctum.shortcut"] = 1
	tw.gs.world.get_map(MAP).move_creature(p, Vector2i(50, 58))
	_use(p, door)
	assert_true(p.pos.x >= 52, "through the side door: %s" % p.pos)
	_use(p, pool)
	assert_eq(p.map_id, MAP)
	assert_true(tw.gs.world.get_map(MAP).is_pz(p.pos) and p.pos.y <= 5, "in the lever room: %s" % p.pos)

func test_an_earlier_victory_is_recognised_even_after_the_orc_chiefs_migration() -> void:
	var p := tw.spawn_player("OldHand", "warrior", "town", Vector2i(-1, -1), 50)
	p.flags["migrated.d084"] = 1                      # migrated for the Orc Chief in 2.0
	p.bosstiary["mire_matriarch"] = {"seen": true, "kills": 2}
	tw.gs.dungeons.migrate(p)
	assert_true(p.flags.has("matriarch_sanctum.shortcut"), "her old kills count now")
	assert_false(p.flags.has("orc_fortress.shortcut"), "the Orc Chief is not granted again without a kill")
	var q := tw.spawn_player("Fresh", "warrior", "town", Vector2i(-1, -1), 50)
	tw.gs.dungeons.migrate(q)
	q.bosstiary["mire_matriarch"] = {"seen": true, "kills": 1}
	tw.gs.dungeons.migrate(q)
	assert_false(q.flags.has("matriarch_sanctum.shortcut"), "once only: later kills go through participation")
