class_name TestWorld
extends RefCounted
## Helpers to build a GameServer for tests: in-memory persistence, fixed seed,
## manual clock, fake sessions that capture outgoing messages.

var gs: GameServer
var sent := {}          # session id -> Array[Dictionary]
var _next_sid := 100

static func make() -> TestWorld:
	var tw := TestWorld.new()
	var cfg := Configs.ServerConfig.new()
	cfg.password_iterations = 10
	cfg.dev_mode = true
	cfg.admin_accounts = ["admin"]
	cfg.gm_insecure_test = true             # unit tests use the test-server GM path
	# sign-up limits (D-082) are tested on their own (test_signup_security); other tests make
	# many accounts from one fake address in no time
	cfg.web_signups_per_hour = 100000
	cfg.signups_per_10min = 100000
	cfg.register_interval_ms = 0
	var log := ServerLog.new()
	log.to_console = false
	tw.gs = GameServer.new(GameData.get_instance(), cfg, PersistenceService.new(PersistenceService.MemoryBackend.new(), log), log)
	tw.gs.rng.seed = 12345
	tw.gs.outbox = func(sid: int, msg: Dictionary):
		if not tw.sent.has(sid): tw.sent[sid] = []
		tw.sent[sid].append(msg)
	tw.gs.tick(1000)
	return tw

func now() -> int:
	return gs.now_ms

## Advances the simulation in 50 ms ticks.
func advance(ms: int, step := 50) -> void:
	var target := gs.now_ms + ms
	while gs.now_ms < target:
		gs.tick(mini(gs.now_ms + step, target))

## Creates a character directly in the world (bypasses network/auth).
func spawn_player(name: String, voc := "warrior", map_id := "town", pos := Vector2i(-1, -1), level := 1) -> ServerPlayer:
	var rec := gs.auth.new_character_record(name, "acc_" + name.to_lower(), voc)
	if pos.x >= 0:
		rec["x"] = pos.x
		rec["y"] = pos.y
	rec["map"] = map_id
	var p := ServerPlayer.from_record(rec)
	p.voc = gs.data.vocations[voc]
	p.sprite = p.voc.sprite
	p.id = gs.world.new_id()
	_next_sid += 1
	p.session_id = _next_sid
	var s := GameServer.Session.new()
	s.id = p.session_id
	s.greeted = true
	s.account = p.account
	s.player = p
	gs.sessions[s.id] = s
	gs.skills.ensure_skills(p)
	gs.experience.recalc_vitals(p)
	gs.world.add_player(p)
	if pos.x >= 0:
		gs.world.get_map(map_id).move_creature(p, pos)
	if level > 1:
		gs.experience.set_level(p, level)
	p.hp = p.max_hp
	p.mana = p.max_mana
	p.hunt.reset(gs.now_ms)
	return p

## Premium Time for a test player's account (D-104 Premium benefits): the session gets an
## account document with premium_until a day ahead, as a login with Premium would.
func make_premium(p: ServerPlayer, on := true) -> void:
	var s: GameServer.Session = gs.sessions[p.session_id]
	s.account = p.account
	if s.account_doc.is_empty():
		s.account_doc = {"name": p.account, "characters": [p.name]}
	s.account_doc["premium_until"] = gs.unix_time() + 86400 if on else 0
	p.premium = on

func spawn_monster(id: String, map_id: String, pos: Vector2i) -> ServerMonster:
	var m := ServerMonster.new(gs.data.monsters[id])
	m.spawn_pos = pos
	m.chase = SpawnService.chase_profile(m.def, null, gs.data.maps[map_id])     # the map's pursuit profile (D-084)
	gs.world.add_monster(m, map_id, pos)
	return m

func msgs(p: ServerPlayer, t := "") -> Array:
	var out: Array = []
	for m in sent.get(p.session_id, []):
		if t == "" or m["t"] == t:
			out.append(m)
	return out

func last(p: ServerPlayer, t: String):
	var a := msgs(p, t)
	return a[a.size() - 1] if not a.is_empty() else null

func clear_msgs() -> void:
	sent.clear()

func send(p: ServerPlayer, msg: Dictionary) -> void:
	gs.handle_message(p.session_id, msg)

## Removes every monster from a map (deterministic combat tests).
func clear_monsters(map_id: String) -> void:
	for c in gs.world.get_map(map_id).creatures.values():
		if c is ServerMonster:
			gs.world.remove_creature(c)
	for sp in gs.spawns.points.values():
		if sp.map_id == map_id:
			for slot in sp.slots:
				slot.monster_id = 0
				slot.respawn_at = 1 << 50
