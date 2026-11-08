extends TestCase
## The pixelfx feedback pack (2026-11-07, after patch-gg/pixelfx): the server side. A corpse with
## a rare, epic or legendary item glints for its owners only, tinted by its best rarity; a
## common corpse says nothing; a fallen player wakes in a column of light everyone near sees.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _corpse(p: ServerPlayer, items: Array) -> WorldEntities.Corpse:
	var c := WorldEntities.Corpse.new()
	c.id = tw.gs.world.new_id()
	c.map_id = p.map_id
	c.pos = p.pos + Vector2i(1, 0)
	c.items = items
	c.owners = [p.id]
	return c

func _glints(p: ServerPlayer) -> Array:
	return tw.msgs(p, Proto.S_FX).filter(func(m): return str(m["type"]) == "rare_drop")

func test_a_rare_corpse_glints_for_its_owner_only_with_its_best_rarity() -> void:
	var owner := tw.spawn_player("Owner", "warrior", "town", Vector2i(36, 32), 60)
	var other := tw.spawn_player("Other", "warrior", "town", Vector2i(37, 33), 60)
	tw.clear_msgs()
	tw.gs.loot._announce_rare(_corpse(owner, [{"id": "slag_ingot", "count": 2}, {"id": "forgelord_hammer", "count": 1},
		{"id": "forgeheart_amulet", "count": 1}]))
	var g := _glints(owner)
	assert_eq(g.size(), 1, "the owner sees one glint")
	assert_eq(str(g[0]["rarity"]), "legendary", "tinted by the best item in it")
	assert_true(_glints(other).is_empty(), "nobody else learns what is in it")

func test_a_common_corpse_says_nothing() -> void:
	var owner := tw.spawn_player("Plain", "warrior", "town", Vector2i(36, 32), 60)
	tw.clear_msgs()
	tw.gs.loot._announce_rare(_corpse(owner, [{"id": "gold_mark", "count": 30}, {"id": "ember_essence", "count": 1}]))
	assert_true(_glints(owner).is_empty(), "uncommon and coins: no glint")

func test_a_fallen_player_wakes_in_a_column_of_light() -> void:
	var p := tw.spawn_player("Faller", "warrior", "greenwood", Vector2i(20, 20), 20)
	tw.clear_msgs()
	tw.gs.combat._player_died(p, null)
	var fx := tw.msgs(p, Proto.S_FX).filter(func(m): return str(m["type"]) == "respawn")
	assert_eq(fx.size(), 1, "the respawn light is shown")
	assert_eq(int(fx[0]["dst"]), p.id)

# ---- conditions on the body (D-131) -----------------------------------------------------------
func test_poison_and_slow_are_sent_while_they_last() -> void:
	var p := tw.spawn_player("Sick", "warrior", "greenwood", Vector2i(20, 20), 30)
	tw.gs.combat.tick()
	assert_eq(int(p.net_state()["cnd"]), 0, "nothing on a healthy character")
	p.poison = {"ticks": [5, 5, 5], "interval": 2000, "next_at": tw.now() + 2000, "src": 0}
	tw.gs.combat.tick()
	assert_eq(int(p.net_state()["cnd"]), 1, "poisoned")
	p.buffs["slow"] = {"amount": -0.3, "until": tw.now() + 2500}
	tw.gs.combat.tick()
	assert_eq(int(p.net_state()["cnd"]), 3, "poisoned and slowed")
	p.poison = {}
	tw.advance(3000)
	assert_eq(int(p.net_state()["cnd"]), 0, "both wear off and the state clears")
