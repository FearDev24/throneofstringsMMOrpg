extends TestCase

func test_server_boots_and_spawns() -> void:
	var tw := TestWorld.make()
	tw.advance(1000)
	var monsters := 0
	for e in tw.gs.world.entities.values():
		if e is ServerMonster: monsters += 1
	assert_gt(monsters, 50, "monsters spawned")
	var p := tw.spawn_player("Alda", "warrior")
	tw.advance(500)
	assert_eq(p.map_id, "town")
	assert_true(tw.gs.world.get_map("town").is_pz(p.pos), "starts in PZ temple")
	assert_true(tw.last(p, Proto.S_SELF) != null, "self state sent")
