extends TestCase
## GM (admin) powers: god mode, every vocation's spells, no cooldowns, ghost, the GM
## commands, and that none of it works for a normal player.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _gm(name := "Adm Test", voc := "mage", level := 1) -> ServerPlayer:
	var p := tw.spawn_player(name, voc, "greenwood", Vector2i(-1, -1), level)
	p.is_admin = true
	p.gm = {"god": true, "all": true, "nocd": false, "ghost": false, "speed": 1.0}
	return p

func _say(p: ServerPlayer, text: String) -> void:
	var s: GameServer.Session = tw.gs.sessions[p.session_id]
	s.last_chat_ms = -100000
	tw.gs.chat.say(s, "local", text)

func test_god_takes_no_damage_and_keeps_full_vitals() -> void:
	var p := _gm()
	var hp := p.hp
	tw.gs.combat.damage_player(p, 500, null, "fire")
	assert_eq(p.hp, hp, "no damage in god mode")
	p.mana = 0
	tw.advance(3000)
	assert_eq(p.mana, p.max_mana, "mana refills in god mode")
	_say(p, "/god off")
	tw.gs.combat.damage_player(p, 5, null, "fire")
	assert_lt(p.hp, hp, "god off: damage again")

func test_all_spells_any_vocation_and_level_without_mana_cost() -> void:
	var p := _gm("Adm Mage", "mage", 1)
	p.mana = 10
	tw.send(p, {"t": Proto.C_CAST, "spell": "rush"})   # warrior's Rush, level 25, 100 mana (hotkey, D-077)
	assert_true(p.cooldowns.has("rush"), "a level-1 mage GM casts the warrior's Rush")
	assert_eq(p.mana, 10, "god mode: the spell cost nothing")
	var n := tw.spawn_player("Plain Mage", "mage", "greenwood", Vector2i(-1, -1), 30)
	n.mana = 500
	tw.gs.spells.cast(n, "rush", 0)
	assert_false(n.cooldowns.has("rush"), "a normal mage cannot cast a warrior spell")

func test_no_cooldowns_toggle() -> void:
	var p := _gm("Adm Cd", "warrior", 30)
	tw.gs.spells.cast(p, "rush", 0)
	var first := int(p.cooldowns.get("rush", 0))
	_say(p, "/nocd on")
	tw.advance(100)
	tw.gs.spells.cast(p, "rush", 0)
	assert_gt(int(p.cooldowns.get("rush", 0)), first, "cast again at once with /nocd")

func test_ghost_is_ignored_by_monsters() -> void:
	var p := _gm("Adm Ghost", "warrior", 30)
	_say(p, "/ghost on")
	var mon := tw.spawn_monster("wolf", p.map_id, p.pos + Vector2i(2, 0))
	tw.advance(3000)
	assert_ne(mon.target_id, p.id, "monsters do not target a ghost")

func test_gm_commands_and_speed() -> void:
	var p := _gm("Adm Cmd", "warrior", 30)
	var step := tw.gs.combat.player_step_ms(p)
	_say(p, "/speed 2")
	assert_lt(tw.gs.combat.player_step_ms(p), step, "faster with /speed 2")
	_say(p, "/goto 10 10")
	assert_eq(p.pos, Vector2i(10, 10), "/goto x y")
	_say(p, "/t")
	assert_eq(p.map_id, "town", "/t goes to the temple")
	var mon := tw.spawn_monster("rat", "town", p.pos + Vector2i(1, 0))
	_say(p, "/kill 3")
	assert_false(mon.is_alive(), "/kill <radius>")

func test_normal_player_has_no_gm_powers() -> void:
	var p := tw.spawn_player("Normal Joe", "warrior", "greenwood", Vector2i(-1, -1), 5)
	p.gm = {"god": true, "all": true, "nocd": true, "ghost": true}   # forged flags are ignored
	var hp := p.hp
	tw.gs.combat.damage_player(p, 5, null, "fire")
	assert_lt(p.hp, hp, "a non-admin takes damage even with forged flags")
	_say(p, "/god")
	assert_false(p.is_admin, "no admin")
	assert_false(p.gm_on("god"), "gm_on is always false for players")

func test_toggles_reach_the_client_in_partial_updates() -> void:
	var p := _gm("Adm Sync", "warrior", 30)
	tw.gs.sessions[p.session_id].proto = 2          # v2 clients get only the changed fields
	tw.advance(200)
	tw.sent[p.session_id] = []
	_say(p, "/nocd on")
	tw.advance(200)
	var got := false
	for m in tw.sent.get(p.session_id, []):
		if m["t"] == Proto.S_SELF and m["self"].has("gm") and bool(m["self"]["gm"].get("nocd", false)):
			got = true
	assert_true(got, "the /nocd toggle is sent to the client")
