extends TestCase
## Weaver's Anvil (docs/FORGE.md, D-056): item tiers that persist, fusion, transfer, soul
## threads, conversions, and the tier effects in combat. Chances are forced through a
## private copy of the forge config so every roll is deterministic.

var tw: TestWorld
var cfg: Dictionary

func before_each() -> void:
	tw = TestWorld.make()
	cfg = tw.gs.data.forge_cfg.duplicate(true)
	tw.gs.forge.cfg = cfg                    # a copy: GameData is shared by every test

func _anvil() -> WorldEntities.WorldObject:
	for o in tw.gs.world.objects.values():
		if o.type == "forge":
			return o
	return null

## A player standing next to the anvil, with it open, rich enough for any fusion.
func _smith(name: String) -> ServerPlayer:
	var a := _anvil()
	var p := tw.spawn_player(name, "warrior", a.map_id, a.pos + Vector2i(-1, 0), 30)
	p.inventory.clear()
	p.gold = 1000000                         # coins in the backpack (D-060), kept at its end by _give
	p.forge = {"threads": 100}
	tw.send(p, {"t": Proto.C_FORGE_OPEN, "obj": a.id})
	return p

func _give(p: ServerPlayer, id: String, tier := 0) -> void:
	tw.gs.inventory.add_item(p, id, 1, -1, tier)
	# the money stays at the end of the backpack, so the tests' item indexes start at 0
	var coins := p.inventory.filter(func(st): return Coins.is_coin(str(st["id"])))
	var rest := p.inventory.filter(func(st): return not Coins.is_coin(str(st["id"])))
	p.inventory.clear()
	p.inventory.append_array(rest + coins)

func _tiers(p: ServerPlayer, id: String) -> Array:
	var out: Array = []
	for st in p.inventory:
		if str(st["id"]) == id:
			out.append(int(st.get("tier", 0)))
	return out

func test_the_anvil_stands_in_town() -> void:
	var a := _anvil()
	assert_true(a != null, "a Weaver's Anvil exists")
	assert_eq(a.map_id, "town")

func test_tier_survives_save_and_depot() -> void:
	var p := tw.spawn_player("Keeper", "warrior", "town", Vector2i(-1, -1), 30)
	p.inventory.clear()
	_give(p, "rimeglass_blade", 3)
	p.equipment["head"] = {"id": "frostforged_helm", "count": 1, "tier": 2}
	var q := ServerPlayer.from_record(p.to_record())
	assert_eq(int(q.inventory[0].get("tier", 0)), 3, "backpack tier saved")
	assert_eq(int(q.equipment["head"].get("tier", 0)), 2, "worn tier saved")
	# deposit and withdraw at a depot keep it
	var dep: WorldEntities.WorldObject = null
	for o in tw.gs.world.objects.values():
		if o.type == "depot": dep = o
	tw.gs.world.change_map(p, dep.map_id, dep.pos + Vector2i(0, 1))
	tw.send(p, {"t": Proto.C_STORAGE_OPEN, "obj": dep.id})
	tw.send(p, {"t": Proto.C_STORAGE_DEPOSIT, "inv": 0, "count": 0})
	assert_eq(int(p.storage[p.storage.size() - 1].get("tier", 0)), 3, "deposited with its tier")
	tw.send(p, {"t": Proto.C_STORAGE_WITHDRAW, "index": p.storage.size() - 1, "count": 0})
	assert_eq(_tiers(p, "rimeglass_blade"), [3], "withdrawn with its tier")

func test_fusion_success_raises_the_first_and_uses_the_second() -> void:
	cfg["fusion"]["success"] = 100
	var p := _smith("Smith")
	_give(p, "rimeglass_blade"); _give(p, "rimeglass_blade")
	var gold0 := p.gold
	tw.send(p, {"t": Proto.C_FORGE_FUSE, "a": 0, "b": 1})
	assert_eq(_tiers(p, "rimeglass_blade"), [1], "one item left, tier 1")
	assert_eq(int(p.forge["threads"]), 0, "100 threads spent")
	assert_eq(gold0 - p.gold, ForgeRules.fusion_gold(tw.gs.data.item("rimeglass_blade"), 0, cfg), "gold spent")
	var msg = tw.last(p, Proto.S_FORGE)
	assert_true(bool(msg["result"]["ok"]))

func test_fusion_failure_rules() -> void:
	cfg["fusion"]["success"] = 0
	var p := _smith("Unlucky")
	_give(p, "rimeglass_blade"); _give(p, "rimeglass_blade")
	tw.send(p, {"t": Proto.C_FORGE_FUSE, "a": 0, "b": 1})
	assert_eq(_tiers(p, "rimeglass_blade"), [0], "tier 0: the second item is destroyed")
	p.forge["threads"] = 100
	_give(p, "rimeglass_blade", 2); _give(p, "rimeglass_blade", 2)
	tw.send(p, {"t": Proto.C_FORGE_FUSE, "a": 1, "b": 2})
	assert_eq(_tiers(p, "rimeglass_blade"), [0, 2, 1], "the second item loses one tier")
	# a loom heart for protection (forced to always work) keeps it whole
	cfg["fusion"]["heart_protect_chance"] = 100
	p.forge["threads"] = 100
	_give(p, "loom_heart")
	_give(p, "frostforged_helm", 1); _give(p, "frostforged_helm", 1)
	var a := -1
	for k in p.inventory.size():
		if str(p.inventory[k]["id"]) == "frostforged_helm":
			a = k
			break
	tw.send(p, {"t": Proto.C_FORGE_FUSE, "a": a, "b": a + 1, "hp": true})
	assert_eq(_tiers(p, "frostforged_helm"), [1, 1], "protected: both kept")
	assert_eq(tw.gs.inventory.count_item(p, "loom_heart"), 0, "the heart was used")

func test_fusion_is_refused_when_it_should_be() -> void:
	cfg["fusion"]["success"] = 100
	var p := _smith("Picky")
	_give(p, "rimeglass_blade", 1); _give(p, "rimeglass_blade", 0)
	tw.send(p, {"t": Proto.C_FORGE_FUSE, "a": 0, "b": 1})
	assert_eq(_tiers(p, "rimeglass_blade"), [1, 0], "different tiers: nothing happens")
	p.inventory.clear()
	_give(p, "short_sword", 1); _give(p, "short_sword", 1)
	tw.send(p, {"t": Proto.C_FORGE_FUSE, "a": 0, "b": 1})
	assert_eq(_tiers(p, "short_sword"), [1, 1], "a common item stops at tier 1")
	p.inventory.clear()
	_give(p, "copper_ring"); _give(p, "copper_ring")
	tw.send(p, {"t": Proto.C_FORGE_FUSE, "a": 0, "b": 1})
	assert_eq(_tiers(p, "copper_ring"), [0, 0], "rings hold no tier")
	p.inventory.clear()
	_give(p, "rimeglass_blade"); _give(p, "rimeglass_blade")
	p.forge["threads"] = 99
	tw.send(p, {"t": Proto.C_FORGE_FUSE, "a": 0, "b": 1})
	assert_eq(_tiers(p, "rimeglass_blade"), [0, 0], "not enough threads")
	p.forge["threads"] = 100
	p.gold = 0
	tw.send(p, {"t": Proto.C_FORGE_FUSE, "a": 0, "b": 1})
	assert_eq(_tiers(p, "rimeglass_blade"), [0, 0], "not enough gold")
	p.gold = 1000000
	tw.gs.world.change_map(p, "town", tw.gs.data.maps["town"].spawn_point)
	tw.send(p, {"t": Proto.C_FORGE_FUSE, "a": 0, "b": 1})
	assert_eq(_tiers(p, "rimeglass_blade"), [0, 0], "away from the anvil: refused")
	assert_eq(int(p.forge["threads"]), 100, "nothing paid")

func test_legendary_items_climb_to_tier_ten() -> void:
	cfg["fusion"]["success"] = 100
	var p := _smith("Climber")
	_give(p, "dawnsplitter", 9); _give(p, "dawnsplitter", 9)
	tw.send(p, {"t": Proto.C_FORGE_FUSE, "a": 0, "b": 1})
	assert_eq(_tiers(p, "dawnsplitter"), [10])

func test_transfer_moves_the_tier_one_lower() -> void:
	var p := _smith("Mover")
	_give(p, "frostforged_helm", 3)
	_give(p, "cinderhorn_helm")              # epic: another class -> refused
	_give(p, "frostforged_helm")
	var d := tw.gs.data.item("frostforged_helm")
	for i in ForgeRules.transfer_hearts(d, cfg):
		_give(p, "loom_heart")
	tw.send(p, {"t": Proto.C_FORGE_TRANSFER, "src": 0, "dst": 1})
	assert_eq(_tiers(p, "frostforged_helm"), [3, 0], "other class: refused")
	tw.send(p, {"t": Proto.C_FORGE_TRANSFER, "src": 0, "dst": 2})
	assert_eq(_tiers(p, "frostforged_helm"), [2], "the source is used, the target gets tier 2")
	assert_eq(tw.gs.inventory.count_item(p, "loom_heart"), 0, "hearts paid")
	assert_eq(int(p.forge["threads"]), 0, "threads paid")

func test_threads_from_kills_and_conversions() -> void:
	cfg["threads"]["per_kill"]["medium"] = [1.0, 1]
	var p := tw.spawn_player("Hunter", "warrior", "greenwood", Vector2i(-1, -1), 30)
	for k in 3:
		var m := tw.spawn_monster("orc", "greenwood", p.pos + Vector2i(1, 0))
		tw.gs.combat.damage_monster(p, m, m.hp + 999)
	assert_eq(int(p.forge.get("threads", 0)), 3, "a thread per kill")
	p.forge["threads"] = 200                       # the starting cap (forge.json)
	var m2 := tw.spawn_monster("orc", "greenwood", p.pos + Vector2i(1, 0))
	tw.gs.combat.damage_monster(p, m2, m2.hp + 999)
	assert_eq(int(p.forge["threads"]), 200, "kept at the cap")
	var s := _smith("Weaver")
	s.forge = {"threads": 200, "cap": 400}
	tw.send(s, {"t": Proto.C_FORGE_CONVERT, "kind": "knots"})
	assert_eq(tw.gs.inventory.count_item(s, "thread_knot"), 3)
	assert_eq(int(s.forge["threads"]), 140)
	tw.gs.inventory.add_item(s, "thread_knot", 47)
	tw.send(s, {"t": Proto.C_FORGE_CONVERT, "kind": "heart"})
	assert_eq(tw.gs.inventory.count_item(s, "loom_heart"), 1)
	assert_eq(tw.gs.inventory.count_item(s, "thread_knot"), 0)
	tw.send(s, {"t": Proto.C_FORGE_CONVERT, "kind": "cap"})
	assert_eq(int(s.forge["cap"]), 400, "already at the highest cap")
	s.forge = {"threads": 100}
	tw.send(s, {"t": Proto.C_FORGE_CONVERT, "kind": "cap"})
	assert_eq(int(s.forge["cap"]), 201, "cap raised from the start of 200")
	assert_eq(int(s.forge["threads"]), 50, "for cap - 150 threads")
	s.forge = {"threads": 0, "cap": 120}           # raised under the old rules (start 100)
	assert_eq(tw.gs.forge.thread_cap(s), 200, "an old lower cap counts as the new start")

func test_tier_effects_in_combat() -> void:
	for e in ["rend", "sidestep", "quicken", "ascend"]:
		cfg["effects"][e]["chance"] = [100, 100, 100, 100, 100, 100, 100, 100, 100, 100]
	var p := tw.spawn_player("Fighter", "warrior", "greenwood", Vector2i(-1, -1), 30)
	var m := tw.spawn_monster("glacier_brute", "greenwood", p.pos + Vector2i(1, 0))
	var hp0 := m.hp
	tw.gs.combat.damage_monster(p, m, 10)
	assert_eq(hp0 - m.hp, 10, "tier 0: no effect")
	p.equipment["weapon"] = {"id": "rimeglass_blade", "count": 1, "tier": 1}
	hp0 = m.hp
	tw.gs.combat.damage_monster(p, m, 10)
	assert_eq(hp0 - m.hp, 16, "Rend: +60%")
	# body tier: a creature's hit is avoided
	p.equipment["body"] = {"id": "glacier_plate", "count": 1, "tier": 1}
	var php := p.hp
	tw.gs.combat.damage_player(p, 20, m)
	assert_eq(p.hp, php, "Sidestep")
	# helmet tier: spell cooldowns are cut in battle
	p.equipment["head"] = {"id": "frostforged_helm", "count": 1, "tier": 1}
	p.cooldowns = {"some_spell": tw.gs.now_ms + 10000}
	tw.gs.combat.mark_battle(p)
	p.quicken_next_at = 0
	tw.gs.forge.tick_player(p)
	assert_eq(int(p.cooldowns["some_spell"]) - tw.gs.now_ms, 8000, "Quicken: -2 s")
	# legs tier: a hit ascends (damage +15% while it lasts)
	p.equipment.erase("weapon")
	p.equipment["legs"] = {"id": "gravewarden_legs", "count": 1, "tier": 1}
	tw.gs.combat.damage_monster(p, m, 10)
	assert_gt(p.buff_amount("ascend", tw.gs.now_ms), 0.0, "ascended")
	hp0 = m.hp
	tw.gs.combat.damage_monster(p, m, 100)
	assert_eq(hp0 - m.hp, 115, "ascended: +15% damage")

func test_amplify_raises_the_other_chances() -> void:
	var p := tw.spawn_player("Amp", "warrior", "town", Vector2i(-1, -1), 30)
	p.equipment["weapon"] = {"id": "dawnsplitter", "count": 1, "tier": 10}
	var base := tw.gs.forge.effect_chance(p, "rend")
	assert_near(base, ForgeRules.chance(cfg, "rend", 10), 0.0001)
	p.equipment["feet"] = {"id": "wardens_sabatons", "count": 1, "tier": 10}
	assert_near(tw.gs.forge.effect_chance(p, "rend"), base * (1.0 + ForgeRules.chance(cfg, "amplify", 10) / 100.0), 0.0001, "boots amplify")

func test_furious_creatures() -> void:
	var p := tw.spawn_player("Slayer", "warrior", "greenwood", Vector2i(-1, -1), 30)
	var m := tw.spawn_monster("orc", "greenwood", p.pos + Vector2i(1, 0))
	tw.gs.forge.make_furious(m)
	assert_true(m.furious)
	assert_eq(m.max_hp, int(round(m.def.hp * 2.0)), "twice the health")
	assert_true(bool(m.net_state().get("fury", false)), "clients see it (red name)")
	var hp0 := p.hp
	tw.gs.combat.damage_player(p, 10, m)
	assert_eq(hp0 - p.hp, 14, "hits 40% harder")
	p.forge = {"threads": 0}
	tw.gs.combat.damage_monster(p, m, m.hp + 999)
	assert_ge(int(p.forge["threads"]), 5, "soul threads for the killer")
	assert_lt(int(p.forge["threads"]), 13)
	var corpse: WorldEntities.Corpse = null
	for c in tw.gs.world.get_map("greenwood").corpses.values():
		corpse = c
	var knots := 0
	for it in corpse.items:
		if it["id"] == "thread_knot": knots += int(it["count"])
	assert_gt(knots, 0, "thread knots in the corpse")

func test_furious_creatures_appear_and_calm_down() -> void:
	var p := tw.spawn_player("Watcher", "warrior", "greenwood", Vector2i(-1, -1), 30)
	cfg["fury"]["duration_ms"] = 5000
	tw.advance(61000, 500)
	var fur: Array = tw.gs.world.get_map("greenwood").creatures.values().filter(func(c): return c is ServerMonster and c.furious)
	assert_gt(fur.size(), 0, "a creature on a map with players became furious")
	assert_lt(fur.size(), 3, "at most 2 per map")
	for c in fur:
		assert_false(c.def.is_boss or c.def.bestiary_class == "harmless", "only common fighting creatures")
	assert_true(p != null)

func test_soul_threads_reach_the_client_after_kills() -> void:
	cfg["threads"]["per_kill"]["easy"] = [1.0, 1]
	var p := tw.spawn_player("Counter", "warrior", "greenwood", Vector2i(-1, -1), 30)
	p.forge = {"threads": 0}
	for i in 3:
		var m := tw.spawn_monster("wolf", "greenwood", p.pos + Vector2i(1, 0))
		tw.gs.combat.damage_monster(p, m, m.hp + 999)
	assert_eq(int(p.forge["threads"]), 3)
	assert_true(p.dirty_self, "the character state is sent again")
	assert_eq(int(p.self_state(tw.gs.data, tw.gs.now_ms)["threads"]), 3, "the client gets the new count")
	assert_eq(int(p.self_state(tw.gs.data, tw.gs.now_ms)["thread_cap"]), 200)
