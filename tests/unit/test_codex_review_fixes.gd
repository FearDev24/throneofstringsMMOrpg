extends TestCase
## The Codex game-advisor review of 2026-10-23 (docs/codex_review/2026-10-23_codex_sugestoes.md):
## quick loot says why things stayed behind (2), a stalled auto-attack warns once (3), the
## camera shake can be turned down (4), healers get kill and Bosstiary credit (5).
## Item 1 (drops with a buyer) is in test_drop_buyers.gd.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()
	tw.gs.monster_ai.enabled = false

func _corpse(p: ServerPlayer, items: Array) -> WorldEntities.Corpse:
	var c := WorldEntities.Corpse.new()
	c.id = tw.gs.world.new_id()
	c.map_id = p.map_id
	c.pos = p.pos
	c.monster_id = "rat"
	c.monster_name = "Rat"
	c.expire_at = tw.gs.now_ms + 60000
	c.owner_until = tw.gs.now_ms + 60000
	c.owners = [p.id]
	c.items = items
	tw.gs.world.add_corpse(c)
	return c

func _notices(p: ServerPlayer, text: String) -> Array:
	var out: Array = []
	for m in tw.msgs(p, Proto.S_NOTICE):
		if str(m["text"]).contains(text):
			out.append(m)
	return out

# ---- 2. quick loot -------------------------------------------------------------------------
func test_quick_loot_says_the_filter_left_everything() -> void:
	var p := tw.spawn_player("Filter", "warrior", "greenwood", Vector2i(10, 31))
	p.loot_filter = {"mode": "only", "items": ["wolf_pelt"]}
	_corpse(p, [{"id": "rat_tail", "count": 1}])
	_corpse(p, [{"id": "rat_tail", "count": 2}])
	tw.clear_msgs()
	tw.gs.loot.quick_loot(p)
	assert_eq(_notices(p, "Nothing looted: your loot filter left 2.").size(), 1, "one clear line, not 'Looted: nothing'")
	assert_eq(_notices(p, "Looted: nothing").size(), 0)

func test_quick_loot_sums_up_a_full_inventory_once() -> void:
	var p := tw.spawn_player("Full", "warrior", "greenwood", Vector2i(10, 31))
	p.loot_filter = {"mode": "skip", "items": ["bone_shard"]}
	_corpse(p, [{"id": "gold_coin", "count": 5}, {"id": "rat_tail", "count": 1}, {"id": "bone_shard", "count": 1}])
	_corpse(p, [{"id": "rat_tail", "count": 1}])
	var free := tw.gs.inventory.free_slots(p) if tw.gs.inventory.has_method("free_slots") else -1
	if free >= 0:
		for i in free:
			tw.gs.inventory.add_item(p, "blightroot_maul", 1)
	tw.clear_msgs()
	tw.gs.loot.quick_loot(p)
	assert_eq(_notices(p, "Your inventory is full.").size(), 0, "no warning per corpse")
	var lines := tw.msgs(p, Proto.S_NOTICE)
	assert_eq(lines.size(), 1, "one notice for the whole quick loot: %s" % str(lines))
	var t := str(lines[0]["text"]) if not lines.is_empty() else ""
	assert_true(t.contains("Left by your loot filter: 1"), t)
	if free >= 0:
		assert_true(t.contains("No room for 2 more") or t.contains("inventory is full"), t)

func test_quick_loot_text_variants() -> void:
	var l := tw.gs.loot
	assert_eq(l.quick_loot_text(0, [], 0, 3), "Nothing looted: your inventory is full.")
	assert_eq(l.quick_loot_text(0, [], 1, 3), "Nothing looted: your inventory is full. Left by your loot filter: 1.")
	assert_eq(l.quick_loot_text(0, [], 4, 0), "Nothing looted: your loot filter left 4.")
	assert_eq(l.quick_loot_text(12, [], 2, 1), "Looted: 12 gold. Left by your loot filter: 2. No room for 1 more.")
	assert_eq(l.quick_loot_text(12, [], 0, 0), "Looted: 12 gold")

# ---- 3. a stalled auto-attack warns once ---------------------------------------------------
func test_no_ammo_is_said_once_not_every_second() -> void:
	var p := tw.spawn_player("Dry", "archer", "greenwood", Vector2i(10, 31))
	p.equipment.erase("ammo")
	tw.send(p, {"t": Proto.C_FIGHT_MODE, "mode": "stand"})
	var wolf := tw.spawn_monster("wolf", "greenwood", Vector2i(13, 31))
	tw.clear_msgs()
	tw.send(p, {"t": Proto.C_TARGET, "id": wolf.id})
	tw.advance(6000)
	assert_eq(_notices(p, "You have no ammunition.").size(), 1, "one warning in 6 s of trying")
	# a new target is a new attempt: said again
	var rat := tw.spawn_monster("rat", "greenwood", Vector2i(12, 32))
	tw.send(p, {"t": Proto.C_TARGET, "id": rat.id})
	tw.advance(3000)
	assert_eq(_notices(p, "You have no ammunition.").size(), 2, "said again for the new target")

func test_the_stall_clears_when_ammo_is_back() -> void:
	var p := tw.spawn_player("Refill", "archer", "greenwood", Vector2i(10, 31))
	var ammo: Dictionary = p.equipment["ammo"].duplicate()
	p.equipment.erase("ammo")
	tw.send(p, {"t": Proto.C_FIGHT_MODE, "mode": "stand"})
	var wolf := tw.spawn_monster("wolf", "greenwood", Vector2i(13, 31))
	tw.send(p, {"t": Proto.C_TARGET, "id": wolf.id})
	tw.advance(2500)
	assert_eq(p.attack_block, "ammo")
	p.equipment["ammo"] = ammo
	tw.advance(2500)
	assert_eq(p.attack_block, "", "shooting again clears the stall")
	tw.advance(10000)                     # an arrow can miss: give the bow a few rounds
	assert_lt(wolf.hp, wolf.max_hp, "and the attack resumed by itself")

# ---- 4. camera shake -----------------------------------------------------------------------
func test_camera_shake_follows_the_setting() -> void:
	var wv := WorldView.new()
	var keep := WorldView.shake_pct
	WorldView.shake_pct = 35
	wv.shake(3.0, 0.4)
	assert_true(absf(wv._shake_px - 1.05) < 0.01, "reduced: 35%% of 3 px (%.2f)" % wv._shake_px)
	wv._shake_px = 0.0
	wv._shake_left = 0.0
	WorldView.shake_pct = 0
	wv.shake(3.0, 0.4)
	assert_eq(wv._shake_left, 0.0, "off: no shake at all")
	WorldView.shake_pct = keep
	wv.free()

# ---- 5. healers get credit -----------------------------------------------------------------
func _duo() -> Array:
	var w := tw.spawn_player("Blade", "warrior", "greenwood", Vector2i(10, 31), 20)
	var c := tw.spawn_player("Mender", "cleric", "greenwood", Vector2i(12, 31), 20)
	tw.gs.party.invite(w, c.id)
	tw.gs.party.accept(c, w.id)
	return [w, c]

func test_a_healer_gets_the_kill_for_tasks_and_bestiary() -> void:
	var d := _duo()
	var w: ServerPlayer = d[0]
	var c: ServerPlayer = d[1]
	var far := tw.spawn_player("Idle Friend", "mage", "greenwood", Vector2i(40, 31), 20)
	tw.gs.party.invite(w, far.id)
	tw.gs.party.accept(far, w.id)
	var rat := tw.spawn_monster("rat", "greenwood", Vector2i(11, 32))
	w.hp = 50
	tw.gs.combat.mark_battle(w)
	tw.gs.combat.heal(c, w, 30)
	assert_eq(c.last_support_at, tw.now(), "an effective heal on a party member in combat")
	tw.gs.combat.damage_monster(w, rat, 9999)
	assert_eq(int(c.hunt.kills.get("Rat", 0)), 1, "the healer's hunt log counts the rat")
	assert_eq(int(w.hunt.kills.get("Rat", 0)), 1, "the attacker too, once")
	assert_eq(int(far.hunt.kills.get("Rat", 0)), 0, "a member who did nothing gets nothing")

func test_an_old_heal_is_not_support() -> void:
	var d := _duo()
	var w: ServerPlayer = d[0]
	var c: ServerPlayer = d[1]
	w.hp = 50
	tw.gs.combat.mark_battle(w)
	tw.gs.combat.heal(c, w, 30)
	tw.advance(20000)
	var rat := tw.spawn_monster("rat", "greenwood", Vector2i(11, 32))
	tw.gs.combat.damage_monster(w, rat, 9999)
	assert_eq(int(c.hunt.kills.get("Rat", 0)), 0, "a heal 20 s ago is not support for this kill")

func test_a_boss_victor_who_only_healed_gets_the_bosstiary_kill() -> void:
	var boss_id := ""
	for m in tw.gs.data.monsters.values():
		if m.is_boss:
			boss_id = m.id
			break
	assert_true(boss_id != "", "a boss exists")
	if boss_id == "":
		return
	var d := _duo()
	var w: ServerPlayer = d[0]
	var c: ServerPlayer = d[1]
	var boss := tw.spawn_monster(boss_id, "greenwood", Vector2i(11, 32))
	w.hp = 50
	tw.gs.combat.mark_battle(w)
	tw.gs.combat.heal(c, w, 30)
	tw.gs.bosses.note_fight(c, w, "", 30)
	tw.gs.combat.damage_monster(w, boss, 999999)
	assert_eq(int(c.bosstiary.get(boss_id, {}).get("kills", 0)), 1, "the healer's Bosstiary counts it")
	assert_eq(int(w.bosstiary.get(boss_id, {}).get("kills", 0)), 1, "the attacker's too, once")
