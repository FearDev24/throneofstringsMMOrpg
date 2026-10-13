extends TestCase
## Auth, persistence, protocol validation and anti-cheat behaviour.

var tw: TestWorld
var sid := 1

func before_each() -> void:
	tw = TestWorld.make()

func _session() -> int:
	sid += 1
	tw.gs.on_connect(sid, "test")
	return sid

func _last(s: int, t: String):
	var out = null
	for m in tw.sent.get(s, []):
		if m["t"] == t: out = m
	return out

func _login_flow(account := "tester", pw := "secret123") -> int:
	var s := _session()
	tw.gs.handle_message(s, {"t": Proto.C_HELLO, "v": Proto.VERSION})
	tw.gs.handle_message(s, {"t": Proto.C_REGISTER, "account": account, "password": pw})
	tw.gs.handle_message(s, {"t": Proto.C_LOGIN, "account": account, "password": pw})
	return s

func test_pbkdf2_known_vector() -> void:
	# RFC 7914 / widely published PBKDF2-HMAC-SHA256 vector (P="password", S="salt", c=1)
	var dk := PasswordHasher.pbkdf2_sha256("password".to_utf8_buffer(), "salt".to_utf8_buffer(), 1)
	assert_eq(dk.hex_encode(), "120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b")
	var dk2 := PasswordHasher.pbkdf2_sha256("password".to_utf8_buffer(), "salt".to_utf8_buffer(), 2)
	assert_eq(dk2.hex_encode(), "ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43")

func test_password_never_stored_in_plaintext() -> void:
	_login_flow("plain", "hunter2pass")
	var doc: Dictionary = tw.gs.persistence.load_account("plain")
	assert_false(JSON.stringify(doc).contains("hunter2pass"), "no plaintext password")
	assert_eq(doc["password"]["algo"], "pbkdf2_sha256")
	assert_true(PasswordHasher.verify("hunter2pass", doc["password"]))
	assert_false(PasswordHasher.verify("wrong", doc["password"]))

func test_handshake_required_and_version_checked() -> void:
	var s := _session()
	tw.gs.handle_message(s, {"t": Proto.C_LOGIN, "account": "x", "password": "y"})
	assert_eq(_last(s, Proto.S_ERROR)["code"], "hello_required")
	tw.gs.handle_message(s, {"t": Proto.C_HELLO, "v": 999})
	assert_eq(_last(s, Proto.S_ERROR)["code"], "version")

func test_old_client_build_told_to_update() -> void:
	tw.gs.cfg.min_client_build = 3
	var s := _session()
	tw.gs.handle_message(s, {"t": Proto.C_HELLO, "v": Proto.VERSION, "cb": 2})
	var e = _last(s, Proto.S_ERROR)
	assert_eq(e["code"], "update")
	assert_true(str(e["text"]).contains(Fe4rConst.DOWNLOAD_URL), "error carries the download link")
	assert_true(_last(s, Proto.S_HELLO_OK) == null, "not greeted")
	# no number = the first public build (1)
	tw.gs.handle_message(s, {"t": Proto.C_HELLO, "v": Proto.VERSION})
	assert_eq(_last(s, Proto.S_ERROR)["code"], "update")
	tw.gs.handle_message(s, {"t": Proto.C_HELLO, "v": Proto.VERSION, "cb": 3})
	var ok = _last(s, Proto.S_HELLO_OK)
	assert_true(ok != null, "current enough build greeted")
	assert_eq(ok["build"], Fe4rConst.CLIENT_BUILD)

func test_public_server_requires_the_latest_client() -> void:
	tw.gs.cfg.require_latest_client = true
	var s := _session()
	tw.gs.handle_message(s, {"t": Proto.C_HELLO, "v": Proto.VERSION, "cb": Fe4rConst.CLIENT_BUILD - 1})
	assert_eq(_last(s, Proto.S_ERROR)["code"], "update", "an older release is refused")
	assert_true(_last(s, Proto.S_HELLO_OK) == null)
	tw.gs.handle_message(s, {"t": Proto.C_HELLO, "v": Proto.VERSION, "cb": Fe4rConst.CLIENT_BUILD})
	assert_true(_last(s, Proto.S_HELLO_OK) != null, "the newest release plays")

func test_default_min_build_accepts_first_release() -> void:
	var s := _session()
	tw.gs.handle_message(s, {"t": Proto.C_HELLO, "v": Proto.VERSION})
	assert_true(_last(s, Proto.S_HELLO_OK) != null, "build 1 (no cb) still plays")

func test_register_login_create_enter_logout_persist() -> void:
	var s := _login_flow()
	assert_true(_last(s, Proto.S_LOGIN_OK) != null, "login ok")
	tw.gs.handle_message(s, {"t": Proto.C_CREATE_CHAR, "name": "Sir Test", "vocation": "cleric"})
	var cl = _last(s, Proto.S_CHAR_LIST)
	assert_eq(cl["characters"][0]["name"], "Sir Test")
	tw.gs.handle_message(s, {"t": Proto.C_CREATE_CHAR, "name": "Sir Test", "vocation": "cleric"})
	assert_eq(_last(s, Proto.S_ERROR)["code"], "name_taken")
	tw.gs.handle_message(s, {"t": Proto.C_CREATE_CHAR, "name": "x1!", "vocation": "cleric"})
	assert_eq(_last(s, Proto.S_ERROR)["code"], "bad_name")
	tw.gs.handle_message(s, {"t": Proto.C_ENTER, "name": "Sir Test"})
	var enter = _last(s, Proto.S_ENTER_OK)
	assert_true(enter != null, "entered world")
	var p: ServerPlayer = tw.gs.sessions[s].player
	assert_eq(p.vocation_id, "cleric")
	# change state, logout, check persistence
	p.gold = 777
	tw.gs.inventory.add_item(p, "orc_tusk", 3)
	tw.gs.skills.set_level(p, "magic", 7)
	tw.gs.handle_message(s, {"t": Proto.C_LOGOUT})
	assert_true(_last(s, Proto.S_LOGGED_OUT) != null)
	var rec: Dictionary = tw.gs.persistence.load_character("Sir Test")
	assert_eq(Coins.total(rec["inventory"]), 777, "money is saved as coins in the backpack")
	assert_false(rec.has("gold"), "no gold on the character any more (D-060)")
	assert_eq(int(rec["skills"]["magic"]["level"]), 7)
	tw.gs.handle_message(s, {"t": Proto.C_ENTER, "name": "Sir Test"})
	var p2: ServerPlayer = tw.gs.sessions[s].player
	assert_eq(p2.gold, 777, "gold persisted")
	assert_eq(tw.gs.inventory.count_item(p2, "orc_tusk"), 3, "inventory persisted")
	assert_eq(p2.skill_level("magic"), 7, "skills persisted")

func test_cannot_enter_other_accounts_character() -> void:
	var s1 := _login_flow("owner1")
	tw.gs.handle_message(s1, {"t": Proto.C_CREATE_CHAR, "name": "Owned Char", "vocation": "mage"})
	var s2 := _login_flow("intruder")
	tw.gs.handle_message(s2, {"t": Proto.C_ENTER, "name": "Owned Char"})
	assert_eq(_last(s2, Proto.S_ERROR)["code"], "bad_character")
	assert_eq(tw.gs.sessions[s2].player, null)

func test_wrong_password_and_bruteforce_kick() -> void:
	_login_flow("victim", "correct-pw1")       # D-082: letters with a digit or symbol
	var s := _session()
	tw.gs.handle_message(s, {"t": Proto.C_HELLO, "v": Proto.VERSION})
	for i in 5:
		tw.gs.handle_message(s, {"t": Proto.C_LOGIN, "account": "victim", "password": "nope%d" % i})
	assert_false(tw.gs.sessions.has(s), "kicked after repeated failures")

func test_logout_blocked_in_battle_and_linger_reconnect() -> void:
	var s := _login_flow("fighter")
	tw.gs.handle_message(s, {"t": Proto.C_CREATE_CHAR, "name": "Brawler", "vocation": "warrior"})
	tw.gs.handle_message(s, {"t": Proto.C_ENTER, "name": "Brawler"})
	var p: ServerPlayer = tw.gs.sessions[s].player
	tw.gs.combat.mark_battle(p)
	tw.gs.handle_message(s, {"t": Proto.C_LOGOUT})
	assert_true(tw.gs.world.players.has(p.id), "no logout while battle-locked")
	# connection drops -> character lingers
	tw.gs.on_disconnect(s)
	assert_true(tw.gs.world.players.has(p.id), "lingers in world during battle lock")
	# reconnect re-attaches the same character
	var s2 := _session()
	tw.gs.handle_message(s2, {"t": Proto.C_HELLO, "v": Proto.VERSION})
	tw.gs.handle_message(s2, {"t": Proto.C_LOGIN, "account": "fighter", "password": "secret123"})
	tw.gs.handle_message(s2, {"t": Proto.C_ENTER, "name": "Brawler"})
	assert_eq(tw.gs.sessions[s2].player, p, "re-attached (reconnection)")
	assert_eq(p.session_id, s2)
	# disconnect again and let the lock expire
	tw.gs.on_disconnect(s2)
	tw.advance(tw.gs.data.combat.battle_lock_ms + 1000, 500)
	assert_false(tw.gs.world.players.has(p.id), "removed after lock expired")
	assert_true(tw.gs.persistence.character_exists("Brawler"))

func test_game_intents_rejected_before_login() -> void:
	var s := _session()
	tw.gs.handle_message(s, {"t": Proto.C_HELLO, "v": Proto.VERSION})
	tw.gs.handle_message(s, {"t": Proto.C_MOVE, "d": 1})
	assert_eq(_last(s, Proto.S_ERROR)["code"], "bad_state")

func test_malformed_and_unknown_messages_are_harmless() -> void:
	var s := _login_flow("fuzz")
	tw.gs.handle_message(s, {"t": "deal_damage", "amount": 500})
	tw.gs.handle_message(s, {"t": "give_gold", "amount": 99999})
	tw.gs.handle_message(s, {"t": 5})
	tw.gs.handle_message(s, "not a dict")
	assert_true(tw.gs.sessions.has(s), "still connected; nothing happened")
	assert_eq(Proto.decode(var_to_bytes([1, 2, 3])), null, "non-dict packets rejected")
	assert_eq(Proto.decode(PackedByteArray([1, 2, 3])), null, "garbage rejected")

func test_rate_limit_kicks_flooders() -> void:
	var s := _login_flow("flooder")
	for i in 200:
		tw.gs.handle_message(s, {"t": Proto.C_PING, "c": i})
	assert_false(tw.gs.sessions.has(s), "flood kicked")

func test_speed_is_server_controlled() -> void:
	var p := tw.spawn_player("Speedy", "warrior", "greenwood", Vector2i(10, 31))
	tw.gs.monster_ai.enabled = false
	for i in 20:
		tw.send(p, {"t": Proto.C_MOVE, "d": Fe4rConst.Dir.RIGHT})
	tw.advance(1000)
	assert_true(p.pos.x - 10 <= 5, "at most ~4 steps per second regardless of spam (moved %d)" % (p.pos.x - 10))
	tw.send(p, {"t": Proto.C_MOVE, "d": 9})
	assert_eq(p.move_dir, Fe4rConst.Dir.RIGHT, "invalid direction ignored")

func test_admin_commands_restricted() -> void:
	var p := tw.spawn_player("Normal", "warrior")
	var s: GameServer.Session = tw.gs.sessions[p.session_id]
	s.last_chat_ms = -100000
	var g := p.gold
	tw.gs.chat.say(s, "local", "/gold 5000")
	assert_eq(p.gold, g, "non-admin cannot use commands")
	p.is_admin = true
	s.last_chat_ms = -100000
	tw.gs.chat.say(s, "local", "/gold 5000")
	assert_eq(p.gold, g + 5000, "admin command works in dev mode")

func test_json_backend_atomic_roundtrip() -> void:
	var dir := OS.get_user_data_dir() + "/test_backend_%d" % Time.get_ticks_usec()
	var b := PersistenceService.JsonFileBackend.new(dir)
	assert_true(b.save_doc("characters", "abc", {"x": 1}))
	assert_true(b.save_doc("characters", "abc", {"x": 2}))
	assert_eq(int(b.load_doc("characters", "abc")["x"]), 2)
	# corrupt main file -> falls back to .bak
	var f := FileAccess.open(dir + "/characters/abc.json", FileAccess.WRITE)
	f.store_string("{broken")
	f.close()
	assert_eq(int(b.load_doc("characters", "abc")["x"]), 1, "backup copy used")
	PersistenceService._remove_tree(dir)

func test_start_up_backup_reports_failure() -> void:
	var dir := OS.get_user_data_dir() + "/test_bk_%d" % Time.get_ticks_usec()
	var b := PersistenceService.JsonFileBackend.new(dir)
	assert_true(b.save_doc("accounts", "abc", {"x": 1}))
	var made := PersistenceService.backup_dir(dir, 3)
	assert_false(made.begins_with("!"), "backup written")
	assert_true(FileAccess.file_exists(made + "/accounts/abc.json"), "data copied")
	PersistenceService._remove_tree(dir + "_backups")
	# the backups folder cannot be created (here a file is in the way; on the VM, permissions)
	var block := FileAccess.open(dir + "_backups", FileAccess.WRITE)
	block.store_string("x")
	block.close()
	var failed := PersistenceService.backup_dir(dir, 3)
	assert_true(failed.begins_with("!"), "failure reported, not a fake backup path: %s" % failed)
	DirAccess.remove_absolute(dir + "_backups")
	PersistenceService._remove_tree(dir)
