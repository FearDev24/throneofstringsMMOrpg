extends TestCase
## Password hashing off the game loop (HashJobs, launch review quick win 7): with the real
## number of rounds, sign-up and login hand the PBKDF2 work to a worker thread, the game loop
## goes on, the answer comes on a later tick, and an older, weaker hash is raised at login.
## (The other tests use 10 rounds: the same code, run at once.)

const ROUNDS := 60000          # above HashJobs.ASYNC_MIN: the threaded path
var tw: TestWorld
var _sid := 700

func before_each() -> void:
	tw = TestWorld.make()
	tw.gs.cfg.password_iterations = ROUNDS

func _session() -> int:
	_sid += 1
	tw.gs.on_connect(_sid, "10.0.0.%d:1" % _sid)
	tw.gs.handle_message(_sid, {"t": Proto.C_HELLO, "v": Proto.VERSION})
	return _sid

func _got(sid: int, t: String, code := "") -> bool:
	for m in tw.sent.get(sid, []):
		if m["t"] == t and (code == "" or str(m.get("code", "")) == code):
			return true
	return false

func _until(cond: Callable, ms := 8000) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		tw.gs.hash_jobs.poll()
		if cond.call():
			return true
		OS.delay_msec(5)
	return cond.call()

func test_sign_up_and_login_do_not_hold_the_game_loop() -> void:
	var s := _session()
	var t0 := Time.get_ticks_usec()
	tw.gs.handle_message(s, {"t": Proto.C_REGISTER, "account": "asyncuser", "password": "Fios-2026x"})
	var spent := (Time.get_ticks_usec() - t0) / 1000.0
	assert_true(spent < 40.0, "sign-up returned at once (%.1f ms)" % spent)
	assert_false(_got(s, Proto.S_REGISTER_OK), "the answer is not there yet")
	assert_true(_until(func(): return _got(s, Proto.S_REGISTER_OK)), "it comes when the hash is done")
	var doc = tw.gs.persistence.load_account("asyncuser")
	assert_eq(int(doc["password"]["iterations"]), ROUNDS, "stored with the server's rounds")
	t0 = Time.get_ticks_usec()
	tw.gs.handle_message(s, {"t": Proto.C_LOGIN, "account": "asyncuser", "password": "Fios-2026x"})
	spent = (Time.get_ticks_usec() - t0) / 1000.0
	assert_true(spent < 40.0, "login returned at once (%.1f ms)" % spent)
	assert_true(_until(func(): return _got(s, Proto.S_LOGIN_OK)), "logged in when the check is done")

func test_wrong_password_and_unknown_account_answer_the_same() -> void:
	var s := _session()
	tw.gs.handle_message(s, {"t": Proto.C_REGISTER, "account": "asyncuser2", "password": "Fios-2026x"})
	assert_true(_until(func(): return _got(s, Proto.S_REGISTER_OK)))
	var a := _session()
	tw.gs.handle_message(a, {"t": Proto.C_LOGIN, "account": "asyncuser2", "password": "wrong-pass9"})
	var b := _session()
	tw.gs.handle_message(b, {"t": Proto.C_LOGIN, "account": "nobody_here", "password": "wrong-pass9"})
	assert_true(_until(func(): return _got(a, Proto.S_ERROR, "bad_login") and _got(b, Proto.S_ERROR, "bad_login")), "both refused alike")

func test_a_weaker_old_hash_is_raised_at_login() -> void:
	tw.gs.persistence.save_account("olduser", {"name": "olduser", "characters": [],
		"password": PasswordHasher.hash_password("Fios-2026x", 1000)})
	var s := _session()
	tw.gs.handle_message(s, {"t": Proto.C_LOGIN, "account": "olduser", "password": "Fios-2026x"})
	assert_true(_until(func(): return _got(s, Proto.S_LOGIN_OK)), "the old hash still logs in")
	assert_true(_until(func(): return int(tw.gs.persistence.load_account("olduser")["password"]["iterations"]) == ROUNDS),
		"and is saved again with %d rounds" % ROUNDS)
	assert_true(PasswordHasher.verify("Fios-2026x", tw.gs.persistence.load_account("olduser")["password"]), "same password")

func test_a_player_who_leaves_while_checked_is_simply_forgotten() -> void:
	var s := _session()
	tw.gs.handle_message(s, {"t": Proto.C_REGISTER, "account": "leaver", "password": "Fios-2026x"})
	tw.gs.on_disconnect(s)
	tw.gs.hash_jobs.finish_all()
	assert_true(tw.gs.persistence.account_exists("leaver"), "the account is made all the same")
	assert_false(_got(s, Proto.S_REGISTER_OK), "nothing sent to a closed connection")

func test_website_login_answers_later() -> void:
	tw.gs.persistence.save_account("webuser", {"name": "webuser", "characters": [],
		"password": PasswordHasher.hash_password("Fios-2026x", ROUNDS)})
	var web := WebApi.new(tw.gs, null)
	var res := web.handle("POST", "/api/login", {}, JSON.stringify({"account": "webuser", "password": "Fios-2026x"}), "10.1.1.1")
	assert_true(res.has("pending"), "the request waits for its password check")
	tw.gs.hash_jobs.finish_all()
	assert_eq(tw.gs.hash_jobs.pending(), 0, "and the check finished")
