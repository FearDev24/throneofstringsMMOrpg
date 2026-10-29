extends TestCase
## Party lifecycle, Shared Experience rules/states/distribution, follow.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()
	tw.clear_monsters("greenwood")
	tw.gs.monster_ai.enabled = false

func _party(a: ServerPlayer, b: ServerPlayer) -> PartyService.Party:
	tw.send(a, {"t": Proto.C_PARTY_INVITE, "id": b.id})
	tw.send(b, {"t": Proto.C_PARTY_ACCEPT, "id": a.id})
	return tw.gs.party.party_of(a)

func _contribute(ps: Array) -> void:
	for p in ps:
		p.last_party_contribution_at = tw.now()

func test_invite_accept_leave_and_leader_transfer() -> void:
	var a := tw.spawn_player("Anna", "warrior", "greenwood", Vector2i(10, 31))
	var b := tw.spawn_player("Bran", "cleric", "greenwood", Vector2i(12, 31))
	var c := tw.spawn_player("Cora", "mage", "greenwood", Vector2i(14, 31))
	tw.send(a, {"t": Proto.C_PARTY_INVITE, "id": b.id})
	assert_true(tw.last(b, Proto.S_PARTY_INVITE) != null, "invite delivered")
	tw.send(b, {"t": Proto.C_PARTY_ACCEPT, "id": a.id})
	var pt := tw.gs.party.party_of(a)
	assert_true(pt != null and tw.gs.party.same_party(a, b), "joined")
	assert_eq(pt.leader, "anna", "inviter is leader")
	# non-leader cannot invite
	tw.send(b, {"t": Proto.C_PARTY_INVITE, "id": c.id})
	assert_false(pt.invites.has("cora"))
	tw.send(a, {"t": Proto.C_PARTY_INVITE, "id": c.id})
	tw.send(c, {"t": Proto.C_PARTY_DECLINE, "id": a.id})
	assert_eq(tw.gs.party.party_of(c), null, "declined")
	tw.send(a, {"t": Proto.C_PARTY_INVITE, "id": c.id})
	tw.send(c, {"t": Proto.C_PARTY_ACCEPT, "id": a.id})
	assert_eq(pt.members.size(), 3)
	# leader leaves -> next in join order
	tw.send(a, {"t": Proto.C_PARTY_LEAVE})
	assert_eq(pt.leader, "bran", "deterministic succession")
	assert_eq(tw.gs.party.party_of(a), null)
	# kick, pass, disband
	tw.send(b, {"t": Proto.C_PARTY_PASS, "id": c.id})
	assert_eq(pt.leader, "cora")
	tw.send(c, {"t": Proto.C_PARTY_KICK, "id": b.id})
	assert_eq(tw.gs.party.party_of(b), null, "kicked")
	assert_eq(tw.gs.party.party_of(c), null, "party of one disbands")

func test_disband_and_channel() -> void:
	var a := tw.spawn_player("Leo", "warrior", "greenwood", Vector2i(10, 31))
	var b := tw.spawn_player("Mia", "archer", "greenwood", Vector2i(12, 31))
	_party(a, b)
	tw.clear_msgs()
	tw.send(a, {"t": Proto.C_CHAT, "ch": "party", "text": "hello team"})
	var m = tw.last(b, Proto.S_MSG)
	assert_true(m != null and m["ch"] == "party" and m["text"] == "hello team", "party channel")
	tw.send(b, {"t": Proto.C_PARTY_DISBAND})
	assert_true(tw.gs.party.party_of(a) != null, "only leader can disband")
	tw.send(a, {"t": Proto.C_PARTY_DISBAND})
	assert_eq(tw.gs.party.party_of(b), null, "disbanded")

func test_level_rule_two_thirds() -> void:
	assert_eq(SharedExperienceService.min_level_required(30, 2, 3), 20)
	assert_eq(SharedExperienceService.min_level_required(31, 2, 3), 21)
	var a := tw.spawn_player("High", "warrior", "greenwood", Vector2i(10, 31), 30)
	var b := tw.spawn_player("Low", "cleric", "greenwood", Vector2i(12, 31), 20)
	var pt := _party(a, b)
	tw.send(a, {"t": Proto.C_PARTY_SHARED, "on": true})
	_contribute([a, b])
	assert_true(tw.gs.shared_xp.is_active(pt), "exactly 2/3 is valid")
	tw.gs.experience.set_level(b, 19)
	_contribute([a, b])
	assert_false(tw.gs.shared_xp.is_active(pt), "below 2/3 is invalid")
	assert_eq(pt.shared_state, "ENABLED_INACTIVE", "preference kept, state inactive")
	assert_eq(pt.shared_reasons[0]["reason"], "level")

func test_distance_rule_30_tiles() -> void:
	var a := tw.spawn_player("Lead", "warrior", "greenwood", Vector2i(5, 31), 10)
	var b := tw.spawn_player("Far", "cleric", "greenwood", Vector2i(35, 31), 10)
	var pt := _party(a, b)
	tw.send(a, {"t": Proto.C_PARTY_SHARED, "on": true})
	_contribute([a, b])
	assert_true(tw.gs.shared_xp.is_active(pt), "30 tiles valid")
	tw.gs.world.get_map("greenwood").move_creature(b, Vector2i(36, 31))
	assert_false(tw.gs.shared_xp.is_active(pt), "31 tiles invalid")
	assert_eq(pt.shared_reasons[0]["reason"], "distance")

func test_contribution_window_and_reactivation() -> void:
	var a := tw.spawn_player("Act", "warrior", "greenwood", Vector2i(10, 31), 10)
	var b := tw.spawn_player("Idle", "mage", "greenwood", Vector2i(12, 31), 10)
	var pt := _party(a, b)
	tw.send(a, {"t": Proto.C_PARTY_SHARED, "on": true})
	_contribute([a, b])
	tw.advance(119000, 500)
	a.last_party_contribution_at = tw.now()
	assert_true(tw.gs.shared_xp.is_active(pt), "contribution within 120 s valid")
	tw.advance(2000, 500)
	a.last_party_contribution_at = tw.now()
	assert_false(tw.gs.shared_xp.is_active(pt), "expired contribution -> inactive")
	assert_eq(pt.shared_reasons[0]["name"], "Idle", "shows which member breaks the rule")
	assert_true(pt.shared_enabled, "preference not destroyed")
	b.last_party_contribution_at = tw.now()
	tw.advance(1100, 100)
	assert_eq(pt.shared_state, "ENABLED_ACTIVE", "re-activates automatically")

func test_leader_in_battle_cannot_enable() -> void:
	var a := tw.spawn_player("Fighter", "warrior", "greenwood", Vector2i(10, 31), 10)
	var b := tw.spawn_player("Friend", "mage", "greenwood", Vector2i(12, 31), 10)
	var pt := _party(a, b)
	tw.gs.combat.mark_battle(a)
	tw.send(a, {"t": Proto.C_PARTY_SHARED, "on": true})
	assert_false(pt.shared_enabled, "battle-locked leader cannot enable")
	tw.send(b, {"t": Proto.C_PARTY_SHARED, "on": true})
	assert_false(pt.shared_enabled, "non-leader cannot enable")

func test_vocation_bonus_values() -> void:
	var c := tw.gs.data.party
	assert_eq(c.vocation_bonus(1), 1.2)
	assert_eq(c.vocation_bonus(2), 1.3)
	assert_eq(c.vocation_bonus(3), 1.6)
	assert_eq(c.vocation_bonus(4), 2.0)
	assert_eq(c.vocation_bonus(5), 2.0)

func test_equal_split_with_bonus_and_individual_stamina() -> void:
	var a := tw.spawn_player("Wa", "warrior", "greenwood", Vector2i(10, 31), 10)
	var b := tw.spawn_player("Cl", "cleric", "greenwood", Vector2i(12, 31), 10)
	var pt := _party(a, b)
	tw.send(a, {"t": Proto.C_PARTY_SHARED, "on": true})
	_contribute([a, b])
	a.stamina_minutes = 1000   # normal 1.0
	b.stamina_minutes = 2450   # rested 1.5 (Premium, D-104) — must NOT raise a's share
	tw.make_premium(b)
	var xa := a.xp
	var xb := b.xp
	tw.gs.shared_xp.distribute(pt, 100.0, 100)
	# pool = 100 * 1.3 (2 vocations) = 130 -> 65 each; b gets 65 * 1.5 = 97.5 -> 98
	assert_eq(a.xp - xa, 65, "equal split with vocation bonus")
	assert_eq(b.xp - xb, 98, "stamina applies only to own share")

func test_small_monster_gets_no_bonus() -> void:
	var a := tw.spawn_player("Wx", "warrior", "greenwood", Vector2i(10, 31), 10)
	var b := tw.spawn_player("Mx", "mage", "greenwood", Vector2i(12, 31), 10)
	var pt := _party(a, b)
	a.stamina_minutes = 1000
	b.stamina_minutes = 1000
	var xa := a.xp
	assert_eq(tw.gs.data.party.shared_xp_min_monster_xp, 5, "the threshold (D-076: was 20)")
	tw.gs.shared_xp.distribute(pt, 4.0, 4)     # a training dummy's worth: below the threshold
	assert_eq(a.xp - xa, 2, "no bonus below minimum monster XP, still split")
	# the early creatures qualify now: a wolf's 14 XP, 2 vocations -> x1.3, split in two
	xa = a.xp
	var wolf_xp: int = tw.gs.data.monsters["wolf"].xp
	tw.gs.shared_xp.distribute(pt, float(wolf_xp), wolf_xp)
	assert_eq(a.xp - xa, int(round(wolf_xp * 1.3 / 2.0)), "early creatures get the vocation bonus")
	assert_lt(a.xp - xa, wolf_xp, "a member's share stays below a solo kill (no gain from artificial groups)")

func test_shared_kill_distributes_to_all_members() -> void:
	var a := tw.spawn_player("Killa", "warrior", "greenwood", Vector2i(10, 31), 20)
	var b := tw.spawn_player("Healr", "cleric", "greenwood", Vector2i(14, 31), 20)
	var pt := _party(a, b)
	tw.send(a, {"t": Proto.C_PARTY_SHARED, "on": true})
	a.stamina_minutes = 1000
	b.stamina_minutes = 1000
	_contribute([b])
	var wolf := tw.spawn_monster("wolf", "greenwood", Vector2i(11, 31))
	tw.send(a, {"t": Proto.C_TARGET, "id": wolf.id})
	var xa := a.xp
	var xb := b.xp
	tw.advance(30000)
	assert_false(wolf.is_alive())
	# the wolf's XP, x1.3 for 2 vocations when it is worth at least shared_xp_min_monster_xp,
	# split in two (e.g. 20 xp -> 26 -> 13 each)
	var bonus := 1.3 if wolf.def.xp >= tw.gs.data.party.shared_xp_min_monster_xp else 1.0
	var each := int(round(wolf.def.xp * bonus / 2.0))
	assert_eq(a.xp - xa, each)
	assert_eq(b.xp - xb, each, "member who did not hit this monster still shares")
	var rep := tw.gs.hunt.party_report(pt)
	assert_eq(int(rep["total"]["xp"]), 2 * each, "party analyzer total xp")
	assert_eq(int(rep["total"]["kills"]["Wolf"]), 1)
	assert_gt(int(rep["members"][0]["stats"]["damage_dealt"]), 0, "damage per member")

func test_without_shared_xp_goes_by_damage() -> void:
	var a := tw.spawn_player("Solo", "warrior", "greenwood", Vector2i(10, 31), 20)
	var b := tw.spawn_player("Other", "warrior", "greenwood", Vector2i(12, 31), 20)
	a.stamina_minutes = 1000
	b.stamina_minutes = 1000
	var wolf := tw.spawn_monster("wolf", "greenwood", Vector2i(11, 31))
	wolf.damage_by_player[a.id] = 30
	wolf.damage_by_player[b.id] = 10
	var xa := a.xp
	var xb := b.xp
	tw.gs.experience.distribute_monster_xp(wolf)
	assert_eq(a.xp - xa, int(round(wolf.def.xp * 0.75)), "75% of damage -> 75% xp")
	assert_eq(b.xp - xb, int(round(wolf.def.xp * 0.25)))

func test_follow_party_member() -> void:
	var a := tw.spawn_player("Guide", "warrior", "greenwood", Vector2i(10, 31))
	var b := tw.spawn_player("Tail", "mage", "greenwood", Vector2i(6, 31))
	var stranger := tw.spawn_player("Stranger", "mage", "greenwood", Vector2i(4, 31))
	tw.send(stranger, {"t": Proto.C_FOLLOW, "id": a.id})
	assert_eq(stranger.follow_id, 0, "only party members can be followed")
	_party(a, b)
	tw.send(b, {"t": Proto.C_FOLLOW, "id": a.id})
	assert_eq(b.follow_id, a.id)
	tw.send(a, {"t": Proto.C_MOVE, "d": Fe4rConst.Dir.RIGHT})
	tw.advance(3000)
	tw.send(a, {"t": Proto.C_MOVE, "d": 0})
	tw.advance(1500)
	assert_gt(a.pos.x, 12, "leader moved")
	assert_le_dist(b, a, 1)
	# manual move cancels follow
	tw.send(b, {"t": Proto.C_MOVE, "d": Fe4rConst.Dir.LEFT})
	assert_eq(b.follow_id, 0, "manual input cancels follow")
	tw.send(b, {"t": Proto.C_MOVE, "d": 0})
	# map change cancels follow
	tw.send(b, {"t": Proto.C_FOLLOW, "id": a.id})
	tw.gs.world.change_map(a, "town", Vector2i(17, 12))
	tw.advance(500)
	assert_eq(b.follow_id, 0, "target changed map")

func assert_le_dist(a: ServerPlayer, b: ServerPlayer, d: int) -> void:
	assert_true(GridUtil.dist(a.pos, b.pos) <= d, "within %d tiles (got %d)" % [d, GridUtil.dist(a.pos, b.pos)])

func test_party_list_payload() -> void:
	var a := tw.spawn_player("Pa", "warrior", "greenwood", Vector2i(10, 31), 10)
	var b := tw.spawn_player("Pb", "cleric", "greenwood", Vector2i(13, 31), 10)
	_party(a, b)
	tw.advance(1200)
	var pl = tw.last(a, Proto.S_PARTY_LIST)
	assert_true(pl != null, "party list pushed")
	var other: Dictionary = pl["members"][1]
	for k in ["name", "voc", "level", "hp", "mp", "dist", "online", "eligible"]:
		assert_true(other.has(k), "party list has " + k)
	assert_eq(int(other["dist"]), 3)
