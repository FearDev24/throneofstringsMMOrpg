extends TestCase
## Charms (D-045): unlock with charm points, bind to a completed creature, remove for gold,
## server-side procs, persistence and cheating attempts. Intents go through the real router.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()
	tw.clear_monsters("greenwood")

## Next intent: charm intents closer than action_cooldown_ms are dropped.
func _later() -> void:
	tw.advance(tw.gs.data.charm_rules.action_cooldown_ms + 50)

func _hunter(level := 20) -> ServerPlayer:
	var p := tw.spawn_player("Hunter", "mage", "greenwood", Vector2i(61, 9), level)
	p.charm_points = 1000
	return p

func _complete(p: ServerPlayer, mid: String) -> void:
	var st: Array = BestiaryService.class_of(tw.gs.data.monsters[mid])["stages"]
	p.bestiary[mid] = int(st[st.size() - 1])

func _unlock(p: ServerPlayer, cid: String) -> void:
	_later()
	tw.send(p, {"t": Proto.C_CHARM_UNLOCK, "charm": cid})

func _assign(p: ServerPlayer, cid: String, mid: String) -> void:
	_later()
	tw.send(p, {"t": Proto.C_CHARM_ASSIGN, "charm": cid, "monster": mid})

func _remove(p: ServerPlayer, cid: String) -> void:
	_later()
	tw.send(p, {"t": Proto.C_CHARM_REMOVE, "charm": cid})

## Runs `f` with a charm forced to always proc, then restores the shared definition.
func _always(cid: String, f: Callable) -> void:
	var c: CharmDefs.CharmDefinition = tw.gs.data.charms[cid]
	var keep := [c.chance, c.cooldown_ms]
	c.chance = 1.0
	c.cooldown_ms = 0
	f.call()
	c.chance = keep[0]
	c.cooldown_ms = keep[1]

# ---- data ----------------------------------------------------------------------------
func test_charm_data_is_complete_and_valid() -> void:
	var d := tw.gs.data
	assert_ge(d.charms.size(), 10, "about ten charms")
	assert_true(CharmDefs.validate(d.charms).is_empty(), "charms.json validates: %s" % [CharmDefs.validate(d.charms)])
	assert_true(d.validate().is_empty(), "GameData still validates")
	var kinds := {}
	var sig_el := {}
	for c in d.charms.values():
		kinds[c.kind] = true
		if c.kind == "sigil":
			sig_el[c.element] = true
		assert_true(c.text != "", "%s has a description" % c.id)
		assert_true(AssetRegistry.has_final("charms", c.id), "%s has its 16x16 icon" % c.id)
		var img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/charms/%s.png" % c.id))
		assert_eq(img.get_size(), Vector2i(16, 16), "%s icon is 16x16" % c.id)
	for k in CharmDefs.KINDS:
		assert_true(kinds.has(k), "a %s charm exists" % k)
	for el in CharmDefs.SIGIL_ELEMENTS:
		assert_true(sig_el.has(el), "a %s sigil exists" % el)
	assert_gt(d.charm_rules.remove_gold_per_level, 0, "removal cost grows with the level")

func test_charm_icons_use_only_the_palette() -> void:
	var pal := {}
	var pd = DefUtil.load_json("res://art_src/palette.json")
	for k in pd["colors"]:
		pal[Color(str(pd["colors"][k])).to_html(false)] = true
	for cid in tw.gs.data.charms:
		var img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/charms/%s.png" % cid))
		img.convert(Image.FORMAT_RGBA8)
		var bad := 0
		for y in img.get_height():
			for x in img.get_width():
				var px := img.get_pixel(x, y)
				if px.a > 0.0 and not pal.has(px.to_html(false)):
					bad += 1
		assert_eq(bad, 0, "%s: every pixel is a palette colour" % cid)

# ---- unlock / assign / remove --------------------------------------------------------
func test_unlock_spends_charm_points() -> void:
	var p := _hunter()
	p.charm_points = 60
	var cost: int = tw.gs.data.charms["cinder_sigil"].cost
	_unlock(p, "cinder_sigil")
	assert_true(p.charms_unlocked.has("cinder_sigil"), "unlocked")
	assert_eq(p.charm_points, 60 - cost, "points spent")
	_unlock(p, "cinder_sigil")
	assert_eq(p.charm_points, 60 - cost, "unlocking twice costs nothing and does nothing")
	assert_eq(p.charms_unlocked.size(), 1)
	_unlock(p, "rime_sigil")
	assert_false(p.charms_unlocked.has("rime_sigil"), "not enough points left: refused")
	assert_eq(p.charm_points, 60 - cost)
	var st = tw.last(p, Proto.S_BESTIARY)
	assert_true(st != null and st["charms"]["unlocked"] == ["cinder_sigil"], "the bestiary payload lists the unlocked charm")

func test_assign_needs_an_unlocked_charm_and_a_completed_creature() -> void:
	var p := _hunter()
	_assign(p, "scholar", "rat")
	assert_true(p.charms.is_empty(), "not unlocked: refused")
	_unlock(p, "scholar")
	_assign(p, "scholar", "rat")
	assert_true(p.charms.is_empty(), "rat entry not complete: refused")
	p.bestiary["rat"] = 49
	_assign(p, "scholar", "rat")
	assert_true(p.charms.is_empty(), "49 of 50 kills: still refused")
	p.bestiary["rat"] = 50
	_assign(p, "scholar", "rat")
	assert_eq(p.charms.get("scholar", ""), "rat", "bound to the completed rat")
	assert_eq(tw.last(p, Proto.S_BESTIARY)["charms"]["assigned"], {"scholar": "rat"}, "payload shows the binding")

func test_one_creature_holds_one_charm_and_one_charm_one_creature() -> void:
	var p := _hunter()
	_complete(p, "rat")
	_complete(p, "wolf")
	_unlock(p, "scholar")
	_unlock(p, "magpie")
	_assign(p, "scholar", "rat")
	_assign(p, "magpie", "rat")
	assert_false(p.charms.has("magpie"), "the rat already holds Scholar")
	_assign(p, "scholar", "wolf")
	assert_eq(p.charms["scholar"], "rat", "moving a charm needs a removal first")
	_assign(p, "magpie", "wolf")
	assert_eq(p.charms, {"scholar": "rat", "magpie": "wolf"})

func test_remove_costs_gold_by_level_and_frees_the_charm() -> void:
	var p := _hunter(30)
	_complete(p, "rat")
	_complete(p, "wolf")
	_unlock(p, "scholar")
	_assign(p, "scholar", "rat")
	var cost := tw.gs.charms.remove_cost(p)
	var r := tw.gs.data.charm_rules
	assert_eq(cost, r.remove_gold_base + r.remove_gold_per_level * 30, "cost from charms.json rules")
	var low := tw.spawn_player("Novice", "mage", "greenwood", Vector2i(60, 9), 5)
	assert_lt(tw.gs.charms.remove_cost(low), cost, "cheaper at a lower level")
	p.gold = cost - 1
	_remove(p, "scholar")
	assert_eq(p.charms.get("scholar", ""), "rat", "not enough gold: still bound")
	assert_eq(p.gold, cost - 1, "no gold taken")
	p.gold = cost + 7
	var pts := p.charm_points
	_remove(p, "scholar")
	assert_false(p.charms.has("scholar"), "removed")
	assert_eq(p.gold, 7, "paid the removal")
	assert_true(p.charms_unlocked.has("scholar"), "the charm stays unlocked")
	assert_eq(p.charm_points, pts, "no points refunded")
	_assign(p, "scholar", "wolf")
	assert_eq(p.charms["scholar"], "wolf", "free to bind again")
	_remove(p, "magpie")
	assert_eq(p.gold, 7, "removing a charm that is not bound costs nothing")

# ---- cheating ---------------------------------------------------------------------------
func test_cheating_attempts_change_nothing() -> void:
	var p := _hunter()
	p.charm_points = 10
	p.gold = 100000
	_later()
	tw.send(p, {"t": Proto.C_CHARM_UNLOCK, "charm": "cinder_sigil", "cost": 0, "charm_points": 999})
	assert_true(p.charms_unlocked.is_empty(), "client fields for cost/points are ignored")
	assert_eq(p.charm_points, 10)
	_later()
	tw.send(p, {"t": Proto.C_CHARM_UNLOCK, "charm": 12345})
	_later()
	tw.send(p, {"t": Proto.C_CHARM_UNLOCK, "charm": ["scholar"]})
	_later()
	tw.send(p, {"t": Proto.C_CHARM_UNLOCK, "charm": "x".repeat(5000)})
	_later()
	tw.send(p, {"t": Proto.C_CHARM_UNLOCK, "charm": "../../accounts/admin"})
	assert_true(p.charms_unlocked.is_empty(), "bad types, huge and unknown ids are refused")
	p.charm_points = 1000
	_unlock(p, "scholar")
	_assign(p, "scholar", "orc_chief")
	assert_true(p.charms.is_empty(), "cannot bind to a creature never completed")
	_complete(p, "rat")
	_assign(p, "scholar", "not_a_monster")
	_assign(p, "grave_sigil", "rat")
	assert_true(p.charms.is_empty(), "unknown creature / charm not owned: refused")
	_later()
	tw.send(p, {"t": "charm_give", "charm": "grave_sigil"})
	tw.send(p, {"t": "charm_points_set", "n": 9999})
	assert_false(p.charms_unlocked.has("grave_sigil"), "made-up messages are ignored")
	tw.advance(500)
	tw.send(p, {"t": Proto.C_CHAT, "ch": "local", "text": "/charmluck"})
	assert_false(tw.gs.charms.force_procs, "a player cannot switch on the dev proc toggle")
	assert_eq(p.charm_points, 1000 - tw.gs.data.charms["scholar"].cost)

func test_charm_intents_are_rate_limited() -> void:
	var p := _hunter()
	_later()
	for cid in ["scholar", "magpie", "wellspring", "bloodthread"]:
		tw.send(p, {"t": Proto.C_CHARM_UNLOCK, "charm": cid})
	assert_eq(p.charms_unlocked.size(), 1, "a burst in the same instant only runs the first intent")

func test_charm_intents_need_to_be_in_game() -> void:
	var s := GameServer.Session.new()
	s.id = 9001
	s.greeted = true
	s.account = "ghost"
	tw.gs.sessions[s.id] = s
	tw.gs.handle_message(s.id, {"t": Proto.C_CHARM_UNLOCK, "charm": "scholar"})
	var got: Array = tw.sent.get(9001, [])
	assert_true(not got.is_empty() and got[0]["t"] == Proto.S_ERROR and got[0]["code"] == "bad_state", "refused before entering the world")

# ---- procs ------------------------------------------------------------------------------
func _bind(p: ServerPlayer, cid: String, mid: String) -> void:
	_complete(p, mid)
	p.charms_unlocked.append(cid)
	p.charms[cid] = mid

func test_sigil_deals_a_share_of_max_health_in_its_element() -> void:
	var p := _hunter()
	_bind(p, "cinder_sigil", "orc")
	var m := tw.spawn_monster("orc", "greenwood", Vector2i(62, 9))
	var c: CharmDefs.CharmDefinition = tw.gs.data.charms["cinder_sigil"]
	var extra := int(round(m.def.hp * c.pct * (1.0 - m.def.resistance("fire"))))
	assert_gt(extra, 0)
	_always("cinder_sigil", func():
		tw.clear_msgs()
		tw.gs.combat.damage_monster(p, m, 10, "physical"))
	assert_eq(m.hp, m.def.hp - 10 - extra, "hit + sigil damage (fire, after its fire modifier)")
	var fx: Array = tw.msgs(p, Proto.S_FX).filter(func(f): return f["type"] == "charm")
	assert_eq(fx.size(), 1, "one charm fx")
	assert_eq(fx[0]["charm"], "cinder_sigil")
	assert_eq(fx[0]["el"], "fire", "fx carries the element colour")
	var other := tw.spawn_monster("wolf", "greenwood", Vector2i(62, 10))
	_complete(p, "wolf")
	_always("cinder_sigil", func(): tw.gs.combat.damage_monster(p, other, 5, "physical"))
	assert_eq(other.hp, other.def.hp - 5, "no proc on a creature without the charm")

func test_sigil_proc_rate_matches_its_chance() -> void:
	var p := _hunter()
	_bind(p, "storm_sigil", "orc_chief")
	var procs := 0
	var n := 3000
	for i in n:
		var m := tw.spawn_monster("orc_chief", "greenwood", Vector2i(62, 9))
		var before := m.hp
		tw.gs.combat.damage_monster(p, m, 1, "physical")
		if before - m.hp > 1:
			procs += 1
		tw.gs.world.remove_creature(m)
	var rate := float(procs) / n
	var want: float = tw.gs.data.charms["storm_sigil"].chance
	assert_true(absf(rate - want) < 0.015, "proc rate %.3f close to %.3f" % [rate, want])

func test_sigil_can_kill_and_does_not_count_twice() -> void:
	var p := _hunter()
	_bind(p, "grave_sigil", "rat")
	var m := tw.spawn_monster("rat", "greenwood", Vector2i(62, 9))
	var kills := int(p.bestiary["rat"])
	_always("grave_sigil", func(): tw.gs.combat.damage_monster(p, m, m.hp - 1, "physical"))
	assert_false(m.is_alive(), "the sigil finished it")
	assert_eq(int(p.bestiary["rat"]), kills + 1, "one kill, not two")

func test_fleetfoot_dodges_the_creatures_hit() -> void:
	var p := _hunter()
	_bind(p, "fleetfoot", "orc")
	var m := tw.spawn_monster("orc", "greenwood", Vector2i(62, 9))
	var hp := p.hp
	_always("fleetfoot", func(): tw.gs.combat.damage_player(p, 30, m, "physical"))
	assert_eq(p.hp, hp, "hit avoided")
	var w := tw.spawn_monster("wolf", "greenwood", Vector2i(62, 10))
	_always("fleetfoot", func(): tw.gs.combat.damage_player(p, 30, w, "physical"))
	assert_eq(p.hp, hp - 30, "other creatures still hit")

func test_mirror_ward_throws_the_hit_back() -> void:
	var p := _hunter()
	_bind(p, "mirror_ward", "orc")
	var m := tw.spawn_monster("orc", "greenwood", Vector2i(62, 9))
	var hp := p.hp
	_always("mirror_ward", func(): tw.gs.combat.damage_player(p, 20, m, "physical"))
	assert_eq(p.hp, hp - 20, "you still take the hit")
	var back := int(round(20 * (1.0 - m.def.resistance("physical"))))
	assert_eq(m.hp, m.def.hp - back, "it takes the hit back")
	assert_true(m.damage_by_player.has(p.id), "counts as your damage (XP, loot, bestiary)")

func test_mirror_ward_kill_during_the_creatures_own_turn() -> void:
	var p := _hunter()
	_bind(p, "mirror_ward", "orc_chief")
	var m := tw.spawn_monster("orc_chief", "greenwood", Vector2i(62, 9))
	m.hp = 1
	var c: CharmDefs.CharmDefinition = tw.gs.data.charms["mirror_ward"]
	c.chance = 1.0
	var t0 := tw.gs.now_ms
	while m.is_alive() and tw.gs.now_ms - t0 < 10000:
		tw.advance(50)
	c.chance = 0.06
	assert_false(m.is_alive(), "its own blow came back and killed it")
	assert_eq(int(p.bestiary["orc_chief"]), int(BestiaryService.class_of(m.def)["stages"][2]) + 1, "counted as one kill for the player")
	assert_true(p.is_alive(), "the player survives")
	tw.advance(8000)
	assert_true(tw.gs.world.get_creature(m.id) == null, "gone from the world; nothing acts for it afterwards")

func test_last_breath_heals_only_when_low() -> void:
	var p := _hunter()
	_bind(p, "last_breath", "orc")
	var m := tw.spawn_monster("orc", "greenwood", Vector2i(62, 9))
	var c: CharmDefs.CharmDefinition = tw.gs.data.charms["last_breath"]
	_always("last_breath", func(): tw.gs.combat.damage_player(p, 10, m, "physical"))
	assert_eq(p.hp, p.max_hp - 10, "healthy: no heal")
	p.hp = int(p.max_hp * c.hp_below) + 5
	var hp := p.hp
	_always("last_breath", func(): tw.gs.combat.damage_player(p, 10, m, "physical"))
	assert_eq(p.hp, hp - 10 + int(round(p.max_hp * c.pct)), "dropped under the line: healed")
	# its cooldown (restored by _always) keeps it from firing on every hit
	c.chance = 1.0
	p.charm_ready.clear()
	p.hp = int(p.max_hp * c.hp_below) - 1
	tw.gs.combat.damage_player(p, 1, m, "physical")
	var after_first := p.hp
	tw.gs.combat.damage_player(p, 1, m, "physical")
	assert_eq(p.hp, after_first - 1, "resting: no second heal")
	c.chance = 0.2

func test_leeches_restore_a_share_of_the_damage() -> void:
	var p := _hunter()
	_bind(p, "wellspring", "orc")
	_bind(p, "bloodthread", "wolf")
	p.mana = 0
	p.hp = 10
	var o := tw.spawn_monster("orc", "greenwood", Vector2i(62, 9))
	tw.gs.combat.damage_monster(p, o, 100, "physical")
	assert_eq(p.mana, int(round(100 * tw.gs.data.charms["wellspring"].pct)), "mana leech")
	var w := tw.spawn_monster("wolf", "greenwood", Vector2i(62, 10))
	tw.gs.combat.damage_monster(p, w, 40, "physical")
	assert_eq(p.hp, 10 + int(round(40 * tw.gs.data.charms["bloodthread"].pct)), "life leech")

func test_scholar_adds_experience() -> void:
	var a := tw.spawn_player("Plain", "mage", "greenwood", Vector2i(60, 9), 20)
	var b := tw.spawn_player("Studious", "mage", "greenwood", Vector2i(60, 10), 20)
	_bind(b, "scholar", "orc")
	var xa := a.xp
	var xb := b.xp
	tw.gs.combat.damage_monster(a, tw.spawn_monster("orc", "greenwood", Vector2i(62, 9)), 9999)
	tw.gs.combat.damage_monster(b, tw.spawn_monster("orc", "greenwood", Vector2i(62, 10)), 9999)
	var ga := a.xp - xa
	var gb := b.xp - xb
	assert_gt(ga, 0)
	assert_near(float(gb), ga * (1.0 + tw.gs.data.charms["scholar"].pct), 1.0, "Scholar: +5%")

func test_magpie_fills_the_owners_corpse() -> void:
	var p := _hunter()
	var m := tw.spawn_monster("orc", "greenwood", Vector2i(62, 9))
	m.damage_by_player[p.id] = 10
	tw.gs.rng.seed = 777
	var plain := Coins.total(tw.gs.loot.create_corpse(m).items)     # gold drops as Gold Marks (D-060)
	_bind(p, "magpie", "orc")
	tw.gs.rng.seed = 777
	var rich := Coins.total(tw.gs.loot.create_corpse(m).items)
	assert_gt(plain, 0, "the orc dropped gold with this seed")
	assert_eq(rich, int(round(plain * (1.0 + tw.gs.data.charms["magpie"].pct))), "Magpie: more gold")
	var b := tw.gs.charms.loot_bonus(p, "orc")
	assert_gt(float(b["item_mult"]), 1.0, "and better item chances")

# ---- persistence ------------------------------------------------------------------------
func test_charms_are_saved_with_the_character() -> void:
	var p := _hunter()
	_complete(p, "rat")
	_unlock(p, "scholar")
	_assign(p, "scholar", "rat")
	var saved: Dictionary = tw.gs.persistence.load_character("Hunter")
	assert_true(saved.get("charms_unlocked", []).has("scholar"), "saved right after the change")
	var q := ServerPlayer.from_record(JSON.parse_string(JSON.stringify(p.to_record())))
	assert_eq(q.charms_unlocked, ["scholar"], "unlocked charms survive a save (JSON round trip)")
	assert_eq(q.charms, {"scholar": "rat"}, "the binding survives a save")
	assert_eq(q.charm_points, p.charm_points)

func test_old_and_tampered_saves_load() -> void:
	var rec := tw.gs.auth.new_character_record("Oldtimer", "acc_old", "mage")
	rec.erase("charms")
	rec.erase("charms_unlocked")
	rec["bestiary"] = {"rat": 50}
	rec["charm_points"] = 3
	var p := ServerPlayer.from_record(rec)
	assert_true(p.charms.is_empty() and p.charms_unlocked.is_empty(), "a save from before charms loads empty")
	assert_eq(p.charm_points, 3, "points kept")
	rec["charms_unlocked"] = ["scholar", 5, "scholar"]
	rec["charms"] = {"magpie": "rat", "scholar": 12}
	var q := ServerPlayer.from_record(rec)
	assert_eq(q.charms_unlocked, ["scholar"], "junk and duplicates dropped")
	assert_true(q.charms.is_empty(), "a binding of a charm never unlocked is dropped")
	# unknown charm ids (e.g. removed from charms.json) are ignored, never crash
	rec["charms_unlocked"] = ["retired_charm"]
	rec["charms"] = {"retired_charm": "rat"}
	var r := tw.spawn_player("Retiree", "mage", "greenwood", Vector2i(60, 9), 5)
	var loaded := ServerPlayer.from_record(rec)
	r.charms_unlocked = loaded.charms_unlocked
	r.charms = loaded.charms
	var pl := tw.gs.charms.payload(r)
	assert_true(pl["unlocked"].is_empty() and pl["assigned"].is_empty(), "unknown ids are not sent")
	var m := tw.spawn_monster("rat", "greenwood", Vector2i(62, 9))
	tw.gs.combat.damage_monster(r, m, 1, "physical")
	assert_eq(m.hp, m.def.hp - 1, "and never proc")
