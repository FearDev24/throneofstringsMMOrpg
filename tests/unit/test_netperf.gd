extends TestCase
## Area of interest, protocol v2 partial updates, movement prediction and reconnect resume
## (docs/PERFORMANCE.md, D-043).

var tw: TestWorld
var sid := 1

func before_each() -> void:
	tw = TestWorld.make()
	tw.gs.monster_ai.enabled = false
	tw.clear_monsters("greenwood")

func _ids(msgs: Array, key := "list") -> Array:
	var out: Array = []
	for m in msgs:
		for e in m[key]:
			out.append(int(e) if key == "ids" else int(e["id"]))
	return out

func _entry(p: ServerPlayer, id: int):
	var found = null
	for m in tw.msgs(p, Proto.S_ENT_UPD):
		for e in m["list"]:
			if int(e["id"]) == id:
				found = e
	return found

func _move(c: Creature, to: Vector2i) -> void:
	tw.gs.world.get_map(c.map_id).move_creature(c, to)

# ---- area of interest -----------------------------------------------------------------------
func test_aoi_enter_and_leave_with_hysteresis() -> void:
	var p := tw.spawn_player("Seer", "warrior", "greenwood", Vector2i(8, 31))
	var c := InterestService.center_of(p.pos)
	var hw := tw.gs.cfg.aoi_half_w + InterestService.QUANT / 2
	var far := tw.spawn_monster("rat", "greenwood", Vector2i(c.x + hw + 6, c.y))
	tw.gs.interest.snapshot(p)
	tw.advance(50)
	assert_false(tw.gs.interest.view_of(p).known.has(far.id), "far monster not known")
	tw.clear_msgs()
	_move(far, Vector2i(c.x + hw, c.y))
	tw.advance(50)
	var e = _entry(p, far.id)
	assert_true(e != null and e.has("k") and e.has("n"), "entering the box sends the full state")
	tw.clear_msgs()
	_move(far, Vector2i(c.x + hw + tw.gs.cfg.aoi_margin, c.y))
	tw.advance(50)
	assert_false(_ids(tw.msgs(p, Proto.S_ENT_RM), "ids").has(far.id), "inside the margin: still known")
	assert_true(_entry(p, far.id) != null, "and still updated")
	tw.clear_msgs()
	_move(far, Vector2i(c.x + hw + tw.gs.cfg.aoi_margin + 1, c.y))
	tw.advance(50)
	assert_true(_ids(tw.msgs(p, Proto.S_ENT_RM), "ids").has(far.id), "past the margin: removed")
	assert_false(tw.gs.interest.view_of(p).known.has(far.id))

func test_aoi_follows_the_player_when_it_walks() -> void:
	var p := tw.spawn_player("Walker", "warrior", "greenwood", Vector2i(8, 31))
	var mon := tw.spawn_monster("rat", "greenwood", Vector2i(60, 31))
	tw.gs.interest.snapshot(p)
	tw.advance(50)
	assert_false(tw.gs.interest.view_of(p).known.has(mon.id), "out of view at first")
	tw.clear_msgs()
	_move(p, Vector2i(30, 31))             # the character moves, the monster does not
	tw.advance(50)
	assert_true(tw.gs.interest.view_of(p).known.has(mon.id), "now in view")
	assert_true(_entry(p, mon.id) != null, "sent when the box reached it")
	tw.clear_msgs()
	_move(p, Vector2i(8, 31))
	tw.advance(50)
	assert_true(_ids(tw.msgs(p, Proto.S_ENT_RM), "ids").has(mon.id), "removed when the box left it")

func test_snapshot_holds_view_and_all_objects() -> void:
	var p := tw.spawn_player("Snap", "warrior", "greenwood", Vector2i(8, 31))
	var near := tw.spawn_monster("rat", "greenwood", Vector2i(12, 31))
	var far := tw.spawn_monster("rat", "greenwood", Vector2i(90, 60))
	var ids: Array = []
	for e in tw.gs.interest.snapshot(p):
		ids.append(int(e["id"]))
	assert_true(ids.has(p.id), "self")
	assert_true(ids.has(near.id), "near monster")
	assert_false(ids.has(far.id), "far monster")
	for o in tw.gs.world.get_map("greenwood").objects.values():
		assert_true(ids.has(o.id), "static objects always sent (%s)" % o.type)

func test_heal_target_stays_known_outside_the_box() -> void:
	var p := tw.spawn_player("Healer", "cleric", "greenwood", Vector2i(8, 31))
	var friend := tw.spawn_player("Friend", "warrior", "greenwood", Vector2i(12, 31))
	tw.gs.interest.snapshot(p)
	p.friendly_target_id = friend.id
	tw.clear_msgs()
	_move(friend, Vector2i(80, 31))
	tw.advance(50)
	assert_false(_ids(tw.msgs(p, Proto.S_ENT_RM), "ids").has(friend.id), "the heal target is never dropped")
	assert_eq(int(_entry(p, friend.id)["x"]), 80, "and its position keeps coming")
	p.friendly_target_id = 0
	tw.clear_msgs()
	_move(friend, Vector2i(81, 31))
	tw.advance(50)
	assert_true(_ids(tw.msgs(p, Proto.S_ENT_RM), "ids").has(friend.id), "an ordinary far player leaves")

func test_effects_only_reach_players_who_can_see_them() -> void:
	var a := tw.spawn_player("Near", "warrior", "greenwood", Vector2i(8, 31))
	var b := tw.spawn_player("Far", "warrior", "greenwood", Vector2i(90, 31))
	var mon := tw.spawn_monster("rat", "greenwood", Vector2i(10, 31))
	tw.clear_msgs()
	tw.gs.fx("greenwood", "hit", a.id, mon.id, 5)
	tw.gs.fx("greenwood", "level_up", b.id, b.id, 2)
	tw.gs.fx("greenwood", "aoe", 0, 0, 0, {"x": 88, "y": 31, "r": 1})
	var fa: Array = tw.msgs(a, Proto.S_FX).map(func(m): return m["type"])
	var fb: Array = tw.msgs(b, Proto.S_FX).map(func(m): return m["type"])
	assert_eq(fa, ["hit"], "near player: only the hit next to it")
	assert_eq(fb, ["level_up", "aoe"], "far player: its own level up and the area near it")

func test_players_on_other_maps_hear_nothing() -> void:
	var a := tw.spawn_player("Here", "warrior", "greenwood", Vector2i(8, 31))
	var b := tw.spawn_player("There", "warrior", "town")
	tw.clear_msgs()
	var mon := tw.spawn_monster("rat", "greenwood", Vector2i(9, 31))
	tw.advance(50)
	assert_true(_entry(a, mon.id) != null)
	assert_true(_entry(b, mon.id) == null)

# ---- protocol v2 ----------------------------------------------------------------------------
func _v2(p: ServerPlayer) -> void:
	tw.gs.sessions[p.session_id].proto = 2
	tw.gs.interest.snapshot(p)

func test_v2_sends_only_changed_fields_v1_full_states() -> void:
	var new_client := tw.spawn_player("Newer", "warrior", "greenwood", Vector2i(8, 31))
	var old_client := tw.spawn_player("Older", "warrior", "greenwood", Vector2i(8, 33))
	var mon := tw.spawn_monster("rat", "greenwood", Vector2i(14, 31))
	_v2(new_client)
	tw.gs.interest.snapshot(old_client)
	tw.advance(50)
	for step in 2:                          # first from the snapshot's state, then the common delta
		tw.clear_msgs()
		_move(mon, mon.pos + Vector2i(1, 0))
		tw.advance(50)
		var d: Dictionary = _entry(new_client, mon.id)
		assert_eq(d.keys(), ["id", "x"], "v2: id + what changed (step %d)" % step)
		assert_eq(int(d["x"]), mon.pos.x)
		var full: Dictionary = _entry(old_client, mon.id)
		assert_true(full.has("n") and full.has("k") and full.has("hp"), "v1: full state as before")

func test_v2_removed_field_is_null_and_unchanged_is_silent() -> void:
	var p := tw.spawn_player("Binder", "mage", "greenwood", Vector2i(8, 31))
	var mon := tw.spawn_monster("rat", "greenwood", Vector2i(14, 31))
	_v2(p)
	tw.advance(50)
	mon.slow_until = tw.now() + 10000
	tw.gs.world.mark_dirty(mon)
	tw.clear_msgs()
	tw.advance(50)
	assert_eq(_entry(p, mon.id), {"id": mon.id, "sl": true}, "slowed")
	mon.slow_until = 0
	tw.gs.world.mark_dirty(mon)
	tw.clear_msgs()
	tw.advance(50)
	assert_eq(_entry(p, mon.id), {"id": mon.id, "sl": null}, "null removes the field")
	tw.gs.world.mark_dirty(mon)          # dirty but nothing changed
	tw.clear_msgs()
	tw.advance(50)
	assert_eq(_entry(p, mon.id), null, "nothing changed: nothing sent")

func test_v2_partial_self() -> void:
	var p := tw.spawn_player("Selfie", "warrior", "greenwood", Vector2i(8, 31))
	_v2(p)
	tw.gs.interest.set_self_base(p, tw.gs.self_payload(p))
	tw.clear_msgs()
	assert_true(tw.gs.world.try_step(p, Fe4rConst.Dir.RIGHT) or tw.gs.world.try_step(p, Fe4rConst.Dir.LEFT), "stepped")
	tw.advance(50)
	var m = tw.last(p, Proto.S_SELF)
	assert_true(m != null and bool(m.get("p", false)), "partial self")
	assert_true(m["self"].has("x"), "position changed")
	assert_false(m["self"].has("name") or m["self"].has("skills"), "unchanged fields not resent")

func test_hello_negotiates_the_version() -> void:
	for v in [1, 2]:
		sid += 1
		tw.gs.on_connect(sid, "t")
		tw.gs.handle_message(sid, {"t": Proto.C_HELLO, "v": v})
		assert_eq(int(tw.sent[sid][0]["v"]), v, "hello_ok echoes v%d" % v)
		assert_eq(tw.gs.sessions[sid].proto, v)
	for bad in [0, Proto.VERSION + 1, -5]:
		sid += 1
		tw.gs.on_connect(sid, "t")
		tw.gs.handle_message(sid, {"t": Proto.C_HELLO, "v": bad})
		assert_eq(str(tw.sent[sid][0].get("code", "")), "version", "v%d refused" % bad)
		assert_false(tw.gs.sessions[sid].greeted)

func test_client_state_merges_partial_updates() -> void:
	var cs := ClientState.new()
	cs.apply({"t": Proto.S_HELLO_OK, "v": 2, "tick": 50})
	cs.apply({"t": Proto.S_ENTER_OK, "player_id": 1, "map": "town", "self": {"hp": 10, "x": 1},
		"entities": [{"id": 7, "k": "m", "n": "Rat", "x": 3, "y": 4, "hp": 100, "sl": true}]})
	var seen: Array = []
	cs.entity_updated.connect(func(e, old): seen.append([e, old]))
	cs.apply({"t": Proto.S_ENT_UPD, "list": [{"id": 7, "x": 4, "sl": null}, {"id": 99, "x": 1}]})
	assert_eq(cs.entities[7], {"id": 7, "k": "m", "n": "Rat", "x": 4, "y": 4, "hp": 100}, "merged, null removed")
	assert_eq(int(seen[0][1]["x"]), 3, "the old state is untouched")
	assert_false(cs.entities.has(99), "partial for an unknown entity ignored")
	cs.apply({"t": Proto.S_SELF, "self": {"x": 2}, "p": true})
	assert_eq(cs.me, {"hp": 10, "x": 2}, "partial self merged")
	var v1 := ClientState.new()
	v1.apply({"t": Proto.S_HELLO_OK, "v": 1})
	v1.apply({"t": Proto.S_ENTER_OK, "player_id": 1, "map": "town", "self": {}, "entities": [{"id": 7, "k": "m", "x": 3, "y": 4, "sl": true}]})
	v1.apply({"t": Proto.S_ENT_UPD, "list": [{"id": 7, "k": "m", "x": 5, "y": 4}]})
	assert_eq(v1.entities[7], {"id": 7, "k": "m", "x": 5, "y": 4}, "v1: full states replace")

# ---- movement prediction ----------------------------------------------------------------------
func _pred() -> MovePredictor:
	var mp := MovePredictor.new()
	mp.tick_ms = 50
	mp.rtt_ms = 100
	mp.reset(Vector2i(5, 5))
	mp.on_server(Vector2i(6, 5), 280)       # a first server step teaches the step time
	return mp

func test_prediction_steps_at_once_and_is_confirmed() -> void:
	var mp := _pred()
	assert_eq(mp.base_ms, 280)
	assert_eq(mp.step_ms(Fe4rConst.Dir.RIGHT), 300, "rounded up to whole ticks like the server")
	var ok := func(_t): return true
	mp.set_dir(Fe4rConst.Dir.RIGHT)
	assert_eq(mp.update(1000, ok), Vector2i(7, 5), "steps at once")
	assert_eq(mp.update(1100, ok), Vector2i(-1, -1), "not before the step time")
	assert_eq(mp.update(1300, ok), Vector2i(8, 5), "next step after 300 ms")
	assert_eq(mp.update(1600, ok), Vector2i(-1, -1), "never more than MAX_AHEAD unconfirmed")
	assert_eq(mp.on_server(Vector2i(7, 5), 280), Vector2i(8, 5), "server confirms the first: still shows the head")
	assert_eq(mp.pending.size(), 1)
	assert_eq(mp.on_server(Vector2i(8, 5), 280), Vector2i(8, 5))
	assert_eq(mp.pending.size(), 0)
	assert_eq(mp.mispredictions, 0)

func test_prediction_reconciles_to_the_server() -> void:
	var mp := _pred()
	var ok := func(_t): return true
	mp.set_dir(Fe4rConst.Dir.RIGHT)
	mp.update(1000, ok)
	# the server moved us down instead (e.g. a monster took the tile): follow the server
	assert_eq(mp.on_server(Vector2i(6, 6), 280), Vector2i(6, 6))
	assert_eq(mp.mispredictions, 1)
	assert_true(mp.pending.is_empty())
	assert_eq(mp.update(1400, ok), Vector2i(-1, -1), "suspended until the server moves us again")
	mp.on_server(Vector2i(7, 6), 280)
	assert_eq(mp.update(1500, ok), Vector2i(8, 6), "predicts again after a server step")

func test_prediction_rolls_back_when_never_confirmed() -> void:
	var mp := _pred()
	mp.set_dir(Fe4rConst.Dir.UP)
	assert_eq(mp.update(1000, func(_t): return true), Vector2i(6, 4))
	assert_eq(mp.update(1500, func(_t): return true), Vector2i(6, 3), "a second step, then it waits")
	assert_eq(mp.update(1700, func(_t): return true), Vector2i(-1, -1), "waiting for the server")
	assert_eq(mp.update(2000, func(_t): return true), Vector2i(6, 5), "rolled back to the server tile")
	assert_eq(mp.update(2500, func(_t): return true), Vector2i(-1, -1), "and stays until the server moves")

func test_prediction_respects_blocked_tiles_and_switch() -> void:
	var mp := _pred()
	mp.set_dir(Fe4rConst.Dir.RIGHT)
	assert_eq(mp.update(1000, func(_t): return false), Vector2i(-1, -1), "blocked tile: no prediction")
	mp.enabled = false
	assert_eq(mp.update(1000, func(_t): return true), Vector2i(-1, -1), "disabled")
	var unknown := MovePredictor.new()
	unknown.reset(Vector2i(1, 1))
	unknown.set_dir(Fe4rConst.Dir.RIGHT)
	assert_eq(unknown.update(1000, func(_t): return true), Vector2i(-1, -1), "no step time seen yet: no guess")

# ---- reconnect ----------------------------------------------------------------------------------
func _connect(account: String) -> int:
	sid += 1
	tw.gs.on_connect(sid, "t")
	tw.gs.handle_message(sid, {"t": Proto.C_HELLO, "v": Proto.VERSION})
	tw.gs.handle_message(sid, {"t": Proto.C_REGISTER, "account": account, "password": "secret123"})
	tw.gs.handle_message(sid, {"t": Proto.C_LOGIN, "account": account, "password": "secret123"})
	return sid

func test_reconnect_resumes_hunt_cooldowns_buffs_and_target() -> void:
	var s := _connect("dropper")
	tw.gs.handle_message(s, {"t": Proto.C_CREATE_CHAR, "name": "Dropper", "vocation": "warrior"})
	tw.gs.handle_message(s, {"t": Proto.C_ENTER, "name": "Dropper"})
	var p: ServerPlayer = tw.gs.sessions[s].player
	tw.gs.world.change_map(p, "greenwood", Vector2i(8, 31))
	var mon := tw.spawn_monster("rat", "greenwood", p.pos + Vector2i(2, 0))
	tw.gs.targets.set_target(p, mon.id)
	p.hunt.xp = 1234
	p.cooldowns["g:attack"] = tw.now() + 30000
	p.buffs["speed"] = {"amount": 20.0, "until": tw.now() + 30000}
	p.battle_lock_until = 0
	tw.gs.on_disconnect(s)                   # the network drops (not a logout)
	assert_false(tw.gs.world.players.has(p.id), "left the world (not battle-locked)")
	tw.advance(2000)
	var s2 := _connect("dropper")
	tw.gs.handle_message(s2, {"t": Proto.C_ENTER, "name": "Dropper"})
	var p2: ServerPlayer = tw.gs.sessions[s2].player
	assert_true(p2 != null and p2 != p, "a fresh character object")
	assert_eq(p2.hunt.xp, 1234, "hunt analyzer goes on")
	assert_eq(int(p2.cooldowns.get("g:attack", 0)), int(p.cooldowns["g:attack"]), "cooldown kept (no reset by relog)")
	assert_true(p2.buffs.has("speed"), "buff kept")
	assert_eq(p2.target_id, mon.id, "target restored")
	var types: Array = tw.sent[s2].map(func(m): return m["t"])
	assert_gt(types.rfind(Proto.S_TARGET), types.find(Proto.S_ENTER_OK), "target sent after the world snapshot")

func test_resume_expires_and_logout_does_not_resume() -> void:
	tw.gs.cfg.resume_window_ms = 5000
	var s := _connect("slowpoke")
	tw.gs.handle_message(s, {"t": Proto.C_CREATE_CHAR, "name": "Slowpoke", "vocation": "warrior"})
	tw.gs.handle_message(s, {"t": Proto.C_ENTER, "name": "Slowpoke"})
	var p: ServerPlayer = tw.gs.sessions[s].player
	p.hunt.xp = 50
	tw.gs.on_disconnect(s)
	tw.advance(6000)
	var s2 := _connect("slowpoke")
	tw.gs.handle_message(s2, {"t": Proto.C_ENTER, "name": "Slowpoke"})
	assert_eq(tw.gs.sessions[s2].player.hunt.xp, 0, "window over: a fresh hunt")
	var p2: ServerPlayer = tw.gs.sessions[s2].player
	p2.hunt.xp = 70
	tw.gs.handle_message(s2, {"t": Proto.C_LOGOUT})
	tw.gs.handle_message(s2, {"t": Proto.C_ENTER, "name": "Slowpoke"})
	assert_eq(tw.gs.sessions[s2].player.hunt.xp, 0, "a real logout starts over, as before")
