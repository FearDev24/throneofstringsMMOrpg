extends TestCase
## Hunt: targeting, auto-attack rounds, Stand/Chase, range, corpse/loot, respawn, analyzer.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()
	tw.clear_monsters("greenwood")

func _count_attack_fx(p: ServerPlayer) -> int:
	var n := 0
	for m in tw.msgs(p, Proto.S_FX):
		if m["src"] == p.id and m["type"] in ["hit", "miss", "block", "shot"]:
			n += 1
	return n

func test_select_target_valid_and_invalid() -> void:
	var p := tw.spawn_player("Alda", "warrior", "greenwood", Vector2i(10, 31))
	var rat := tw.spawn_monster("rat", "greenwood", Vector2i(12, 31))
	tw.send(p, {"t": Proto.C_TARGET, "id": rat.id})
	assert_eq(p.target_id, rat.id, "target accepted")
	# NPC / unknown ids are rejected by the server
	tw.send(p, {"t": Proto.C_TARGET, "id": 999999})
	assert_eq(p.target_id, rat.id, "unknown target ignored")
	assert_eq(tw.last(p, Proto.S_TARGET)["reason"], "not_found")

func test_cannot_attack_from_pz() -> void:
	var p := tw.spawn_player("Pz", "warrior", "town")
	var rat := tw.spawn_monster("rat", "town", p.pos + Vector2i(1, 0))
	tw.send(p, {"t": Proto.C_TARGET, "id": rat.id})
	assert_eq(p.target_id, 0, "no targeting inside protection zone")

func test_auto_attack_rounds_follow_interval() -> void:
	tw.gs.monster_ai.enabled = false
	var p := tw.spawn_player("Alda", "warrior", "greenwood", Vector2i(10, 31), 20)
	var orc := tw.spawn_monster("orc", "greenwood", Vector2i(11, 31))
	tw.send(p, {"t": Proto.C_TARGET, "id": orc.id})
	tw.advance(10100)
	var rounds := _count_attack_fx(p)
	# interval 2000 ms -> attacks at t=0,2,4,6,8,10 s (6 rounds); hit+block may both appear
	assert_ge(rounds, 6, "rounds executed")
	assert_lt(orc.hp, orc.max_hp, "orc damaged")
	assert_true(p.is_battle_locked(tw.now()), "battle lock after attacking")

func test_stand_does_not_chase() -> void:
	tw.gs.monster_ai.enabled = false
	var p := tw.spawn_player("Stand", "warrior", "greenwood", Vector2i(10, 31))
	tw.send(p, {"t": Proto.C_FIGHT_MODE, "mode": "stand"})
	var rat := tw.spawn_monster("rat", "greenwood", Vector2i(15, 31))
	tw.send(p, {"t": Proto.C_TARGET, "id": rat.id})
	tw.advance(4000)
	assert_eq(p.pos, Vector2i(10, 31), "stand keeps position")
	assert_eq(rat.hp, rat.max_hp, "out of range: no damage")

func test_chase_reaches_and_attacks() -> void:
	tw.gs.monster_ai.enabled = false
	var p := tw.spawn_player("Chase", "warrior", "greenwood", Vector2i(10, 31), 5)
	tw.send(p, {"t": Proto.C_FIGHT_MODE, "mode": "chase"})
	var rat := tw.spawn_monster("rat", "greenwood", Vector2i(16, 31))
	tw.send(p, {"t": Proto.C_TARGET, "id": rat.id})
	tw.advance(8000)
	assert_true(GridUtil.dist(p.pos, rat.pos) <= 1 or not rat.is_alive(), "chased into melee range")
	assert_true(rat.hp < rat.max_hp or not rat.is_alive(), "attacked after chase")

func test_manual_input_overrides_chase() -> void:
	tw.gs.monster_ai.enabled = false
	var p := tw.spawn_player("Manual", "warrior", "greenwood", Vector2i(20, 31))
	var rat := tw.spawn_monster("rat", "greenwood", Vector2i(26, 31))
	tw.send(p, {"t": Proto.C_TARGET, "id": rat.id})
	tw.send(p, {"t": Proto.C_MOVE, "d": Fe4rConst.Dir.LEFT})
	tw.advance(1000)
	assert_lt(p.pos.x, 20, "manual movement wins over chase")
	tw.send(p, {"t": Proto.C_MOVE, "d": 0})

func test_range_validated_on_server_and_ammo_used() -> void:
	tw.gs.monster_ai.enabled = false
	var p := tw.spawn_player("Arrow", "archer", "greenwood", Vector2i(10, 31))
	tw.send(p, {"t": Proto.C_FIGHT_MODE, "mode": "stand"})
	var wolf := tw.spawn_monster("wolf", "greenwood", Vector2i(17, 31))   # 7 tiles > bow range 5
	tw.send(p, {"t": Proto.C_TARGET, "id": wolf.id})
	var ammo0 := int(p.equipment["ammo"]["count"])
	tw.advance(3000)
	assert_eq(int(p.equipment["ammo"]["count"]), ammo0, "no shot out of range")
	tw.gs.world.get_map("greenwood").move_creature(wolf, Vector2i(14, 31))  # 4 tiles
	tw.advance(4100)
	assert_lt(int(p.equipment["ammo"]["count"]), ammo0, "arrows consumed")
	assert_gt(int(p.hunt.supplies.get("arrow", 0)), 0, "ammo tracked as supply")

func test_kill_gives_corpse_xp_skill_and_loot() -> void:
	tw.gs.monster_ai.enabled = false
	var p := tw.spawn_player("Killer", "warrior", "greenwood", Vector2i(10, 31), 10)
	var tries0 := float(p.skills["sword"]["tries"])
	var lvl0 := p.skill_level("sword")
	var wolf := tw.spawn_monster("wolf", "greenwood", Vector2i(11, 31))
	tw.send(p, {"t": Proto.C_TARGET, "id": wolf.id})
	var xp0 := p.xp
	tw.advance(40000)
	assert_false(wolf.is_alive(), "wolf died")
	assert_eq(p.target_id, 0, "target cleared on death")
	assert_gt(p.xp, xp0, "xp gained")
	assert_true(float(p.skills["sword"]["tries"]) > tries0 or p.skill_level("sword") > lvl0, "sword skill progressed")
	assert_eq(int(p.hunt.kills.get("Wolf", 0)), 1, "kill recorded")
	var corpse: WorldEntities.Corpse = null
	for c in tw.gs.world.corpses.values():
		corpse = c
	assert_true(corpse != null, "corpse created")
	assert_true(corpse.owners.has(p.id), "killer owns corpse")
	# roll is server-side; force known content to test the take path
	corpse.items = [{"id": "wolf_pelt", "count": 1}]
	corpse.gold = 5
	var gold0 := p.gold
	tw.send(p, {"t": Proto.C_QUICK_LOOT})
	assert_eq(p.gold, gold0 + 5, "gold looted")
	assert_eq(tw.gs.inventory.count_item(p, "wolf_pelt"), 1, "item looted")
	assert_eq(p.hunt.loot_value, 15, "loot value tracked")

func test_loot_owner_window_blocks_others() -> void:
	tw.gs.monster_ai.enabled = false
	var a := tw.spawn_player("Owner", "warrior", "greenwood", Vector2i(10, 31), 20)
	var b := tw.spawn_player("Thief", "warrior", "greenwood", Vector2i(12, 31))
	var rat := tw.spawn_monster("rat", "greenwood", Vector2i(11, 31))
	tw.send(a, {"t": Proto.C_TARGET, "id": rat.id})
	tw.advance(8000)
	assert_false(rat.is_alive())
	var corpse: WorldEntities.Corpse = tw.gs.world.corpses.values()[0]
	corpse.gold = 3
	tw.send(b, {"t": Proto.C_QUICK_LOOT})
	assert_eq(corpse.gold, 3, "non-owner cannot loot during window")
	tw.advance(tw.gs.data.combat.loot_owner_window_ms)
	tw.send(b, {"t": Proto.C_QUICK_LOOT})
	assert_eq(corpse.gold, 0, "free for all after window")

func test_monster_acquires_and_chases_player() -> void:
	var p := tw.spawn_player("Bait", "warrior", "greenwood", Vector2i(10, 31))
	var wolf := tw.spawn_monster("wolf", "greenwood", Vector2i(15, 31))
	var d0 := GridUtil.dist(wolf.pos, p.pos)
	tw.advance(2500)
	assert_eq(wolf.target_id, p.id, "wolf targeted player")
	assert_lt(GridUtil.dist(wolf.pos, p.pos), d0, "wolf moved toward player")
	tw.advance(4000)
	assert_lt(p.hp, p.max_hp + 1, "player may be hit")
	assert_eq(GridUtil.dist(wolf.pos, p.pos), 1, "wolf in melee")

func test_monsters_do_not_enter_pz() -> void:
	var p := tw.spawn_player("Safe", "warrior", "greenwood", Vector2i(51, 34))  # shrine tile (PZ)
	assert_true(tw.gs.world.get_map("greenwood").is_pz(p.pos))
	var wolf := tw.spawn_monster("wolf", "greenwood", Vector2i(51, 31))
	tw.advance(6000)
	assert_false(tw.gs.world.get_map("greenwood").is_pz(wolf.pos), "monster stays out of PZ")
	assert_eq(p.hp, p.max_hp, "no damage inside PZ")

func test_respawn_blocked_near_player_and_resumes() -> void:
	var sp: SpawnService.SpawnPoint = tw.gs.spawns.points["gw_rats_a"]
	var slot: SpawnService.Slot = sp.slots[0]
	slot.spawned_once = true
	slot.monster_id = 0
	slot.respawn_at = tw.now()
	var p := tw.spawn_player("Camper", "warrior", "greenwood", sp.def.center)
	tw.advance(2000)
	assert_eq(slot.monster_id, 0, "no respawn with player nearby")
	assert_true(slot.blocked, "slot reports blocked")
	tw.gs.world.change_map(p, "town", Vector2i(17, 12))
	tw.advance(1500)
	assert_ne(slot.monster_id, 0, "respawned once area is free")

func test_respawn_after_death_uses_timer() -> void:
	tw.gs.monster_ai.enabled = false
	var sp: SpawnService.SpawnPoint = tw.gs.spawns.points["gw_rats_c"]
	for s in sp.slots:
		s.respawn_at = 0
	tw.gs.spawns.force_check()
	var slot: SpawnService.Slot = sp.slots[0]
	var mon: ServerMonster = tw.gs.world.get_creature(slot.monster_id)
	assert_true(mon != null, "spawned")
	var p := tw.spawn_player("Hunter", "warrior", "greenwood", Vector2i(10, 31), 30)
	tw.gs.world.get_map("greenwood").move_creature(p, mon.pos + Vector2i(1, 0) if tw.gs.world.get_map("greenwood").is_walkable(mon.pos + Vector2i(1, 0)) else mon.pos + Vector2i(-1, 0))
	tw.send(p, {"t": Proto.C_TARGET, "id": mon.id})
	tw.advance(6000)
	assert_false(mon.is_alive(), "killed")
	assert_eq(slot.monster_id, 0)
	tw.gs.world.change_map(p, "town", Vector2i(17, 12))
	tw.advance(sp.def.respawn_seconds * 1000 + 1500)
	assert_ne(slot.monster_id, 0, "respawned after respawn_seconds")

func test_player_takes_damage_uses_potion_and_supply_tracked() -> void:
	var p := tw.spawn_player("Pot", "warrior", "greenwood", Vector2i(10, 31))
	p.hp = 50
	var n0 := tw.gs.inventory.count_item(p, "health_potion")
	tw.send(p, {"t": Proto.C_USE_ITEM, "item": "health_potion"})
	assert_gt(p.hp, 50, "healed")
	assert_eq(tw.gs.inventory.count_item(p, "health_potion"), n0 - 1)
	assert_eq(int(p.hunt.supplies["health_potion"]), 1)
	assert_eq(p.hunt.supply_cost, 40)
	var hp1 := p.hp
	tw.send(p, {"t": Proto.C_USE_ITEM, "item": "health_potion"})
	assert_eq(tw.gs.inventory.count_item(p, "health_potion"), n0 - 1, "potion exhaust")
	assert_eq(p.hp, hp1)

func test_hunt_analyzer_math() -> void:
	var h := HuntStats.new()
	h.reset(0)
	h.xp = 5000
	h.loot_value = 300
	h.gold_looted = 200
	h.supply_cost = 150
	var d := h.to_dict(30 * 60 * 1000)
	assert_eq(int(d["xp_h"]), 10000, "xp/h")
	assert_eq(int(d["balance"]), 350, "balance = loot + gold - supplies")
	assert_eq(int(d["balance_h"]), 700)

func test_player_death_respawns_in_temple() -> void:
	var p := tw.spawn_player("Doom", "mage", "greenwood", Vector2i(10, 31), 5)
	var xp0 := p.xp
	var orc := tw.spawn_monster("orc", "greenwood", Vector2i(11, 31))
	tw.gs.combat.damage_player(p, p.hp, orc)
	assert_eq(p.map_id, "town", "back to town")
	assert_eq(p.hp, p.max_hp, "full hp after death")
	assert_lt(p.xp, xp0, "death penalty")
	assert_eq(p.deaths, 1)

func test_spells_damage_and_cooldown_and_magic_level() -> void:
	tw.gs.monster_ai.enabled = false
	var p := tw.spawn_player("Mage", "mage", "greenwood", Vector2i(10, 31), 8)
	var orc := tw.spawn_monster("orc", "greenwood", Vector2i(13, 31))
	var tries0 := float(p.skills["magic"]["tries"])
	var mana0 := p.mana
	tw.send(p, {"t": Proto.C_CAST, "spell": "ember_lance", "target": orc.id})
	assert_lt(orc.hp, orc.max_hp, "spell damage")
	assert_eq(p.mana, mana0 - 20)
	assert_near(float(p.skills["magic"]["tries"]) - tries0, 20.0, 0.01, "magic tries = mana spent")
	var hp1 := orc.hp
	tw.send(p, {"t": Proto.C_CAST, "spell": "ember_lance", "target": orc.id})
	assert_eq(orc.hp, hp1, "cooldown blocks recast")
	tw.advance(2100)
	var mana1 := p.mana
	tw.send(p, {"t": Proto.C_CAST, "spell": "flame_wave"})
	assert_eq(p.mana, mana1, "level 18 spell refused at level 8")
	# forbidden spell for vocation
	tw.send(p, {"t": Proto.C_CAST, "spell": "cleave", "target": 0})
	assert_eq(p.mana, mana1, "cannot cast other vocation spells")

func test_aoe_spell_hits_multiple() -> void:
	tw.gs.monster_ai.enabled = false
	tw.clear_monsters("greenwood")
	var p := tw.spawn_player("Nova", "warrior", "greenwood", Vector2i(10, 31), 40)
	var a := tw.spawn_monster("orc", "greenwood", Vector2i(11, 31))
	var b := tw.spawn_monster("orc", "greenwood", Vector2i(9, 32))
	var far := tw.spawn_monster("orc", "greenwood", Vector2i(12, 31))
	tw.send(p, {"t": Proto.C_CAST, "spell": "cleave"})
	assert_lt(a.hp, a.max_hp, "adjacent hit")
	assert_lt(b.hp, b.max_hp, "diagonal hit")
	assert_eq(far.hp, far.max_hp, "outside the 3x3 circle untouched")

func test_heal_other_counts_party_contribution() -> void:
	var c := tw.spawn_player("Cleric", "cleric", "greenwood", Vector2i(10, 31), 20)
	var w := tw.spawn_player("Warrior", "warrior", "greenwood", Vector2i(12, 31), 5)
	tw.gs.party.invite(w, c.id)
	tw.gs.party.accept(c, w.id)
	w.hp = 40
	tw.gs.combat.mark_battle(w)
	c.last_party_contribution_at = -999999
	tw.send(c, {"t": Proto.C_CAST, "spell": "mend_ally", "target": w.id})
	assert_gt(w.hp, 40, "healed other")
	assert_eq(c.last_party_contribution_at, tw.now(), "healing involved member = contribution")
	assert_gt(c.hunt.healing, 0)

func test_tap_to_walk_pathfinds_and_manual_overrides() -> void:
	var p := tw.spawn_player("Walker", "warrior", "town", Vector2i(17, 12))
	tw.send(p, {"t": Proto.C_WALK_TO, "x": 30, "y": 13, "r": 1})
	tw.advance(8000)
	assert_true(GridUtil.dist(p.pos, Vector2i(30, 13)) <= 1, "walked out of the temple to the shop (%s)" % p.pos)
	tw.send(p, {"t": Proto.C_WALK_TO, "x": 17, "y": 30, "r": 0})
	tw.advance(500)
	tw.send(p, {"t": Proto.C_MOVE, "d": Fe4rConst.Dir.UP})
	tw.send(p, {"t": Proto.C_MOVE, "d": 0})
	assert_eq(p.walk_goal, Vector2i(-1, -1), "manual input cancels tap-to-walk")
	tw.send(p, {"t": Proto.C_WALK_TO, "x": 500, "y": 500, "r": 0})
	assert_eq(p.walk_goal, Vector2i(-1, -1), "invalid goal ignored")

func test_diagonal_steps_are_allowed_and_slower() -> void:
	tw.gs.monster_ai.enabled = false
	var p := tw.spawn_player("Diag", "warrior", "orc_lair", Vector2i(8, 10))
	tw.clear_monsters("orc_lair")
	tw.send(p, {"t": Proto.C_MOVE, "d": Fe4rConst.Dir.DOWN_RIGHT})
	tw.advance(60)
	assert_eq(p.pos, Vector2i(9, 11), "one diagonal tile")
	assert_eq(p.last_step_ms, int(round(250 * 1.4)), "diagonal step time = straight x 1.4")
	assert_false(p.facing_left, "moving right-ish faces right")
	tw.send(p, {"t": Proto.C_MOVE, "d": 0})
	tw.advance(1000)
	# straight vs diagonal over the same 2 seconds
	var a := tw.spawn_player("Straight", "warrior", "orc_lair", Vector2i(4, 4))
	var b := tw.spawn_player("Diagonal", "warrior", "orc_lair", Vector2i(4, 12))
	tw.send(a, {"t": Proto.C_MOVE, "d": Fe4rConst.Dir.RIGHT})
	tw.send(b, {"t": Proto.C_MOVE, "d": Fe4rConst.Dir.UP_RIGHT})
	tw.advance(2000)
	var steps_a := a.pos.x - 4
	var steps_b := b.pos.x - 4
	assert_gt(steps_a, steps_b, "straight covers more steps than diagonal (%d vs %d)" % [steps_a, steps_b])
	assert_gt(steps_b, 0, "diagonal moved")
	tw.send(b, {"t": Proto.C_MOVE, "d": Fe4rConst.Dir.UP_LEFT})
	tw.advance(400)
	assert_true(b.facing_left, "moving up-left faces left")
