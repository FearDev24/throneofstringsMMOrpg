extends TestCase
## Website API (WebApi): HTTP parsing, sign-up rules, rate limits, trusted proxy address,
## and one real request over TCP.

var tw: TestWorld
var web: WebApi

func before_each() -> void:
	tw = TestWorld.make()
	web = WebApi.new(tw.gs)

func _register(acc: String, pw: String, ip := "1.2.3.4", email := "player@example.com") -> Dictionary:
	return web.handle("POST", "/api/register", {}, JSON.stringify({"account": acc, "password": pw, "email": email}), ip)

func _login(acc: String, pw: String, ip := "1.2.3.4") -> Dictionary:
	return web.handle("POST", "/api/login", {}, JSON.stringify({"account": acc, "password": pw}), ip)

func _auth(token: String) -> Dictionary:
	return {"authorization": "Bearer " + token}

func test_register_creates_an_account_that_logs_in() -> void:
	var r := _register("Web_User", "secret123")
	assert_eq(r.status, 201)
	assert_eq(r.body.account, "web_user", "lower-cased like in game")
	assert_true(tw.gs.persistence.account_exists("web_user"))
	var sid := 50
	tw.gs.on_connect(sid, "test")
	tw.gs.handle_message(sid, {"t": Proto.C_HELLO, "v": Proto.VERSION})
	tw.gs.handle_message(sid, {"t": Proto.C_LOGIN, "account": "web_user", "password": "secret123"})
	var ok := false
	for m in tw.sent.get(sid, []):
		ok = ok or m["t"] == Proto.S_LOGIN_OK
	assert_true(ok, "the game accepts an account made on the website")

func test_register_rules_match_the_game() -> void:
	assert_eq(_register("ab", "secret123").body.code, "bad_account")
	assert_eq(_register("good_name", "123").body.code, "bad_password")
	assert_eq(_register("good_name", "secret123", "1.2.3.4", "").body.code, "bad_email", "the site asks for an e-mail")
	assert_eq(_register("good_name", "secret123", "1.2.3.4", "not-an-email").body.code, "bad_email")
	assert_eq(_register("administrator", "secret123").body.code, "account_taken", "reserved names stay reserved")
	_register("taken_one", "secret123", "9.9.9.9")
	var r := _register("taken_one", "secret123")
	assert_eq(r.status, 409)
	assert_eq(r.body.code, "account_taken")
	assert_eq(web.handle("POST", "/api/register", {}, "[1]", "1.2.3.4").body.code, "bad_request")
	assert_eq(web.handle("POST", "/api/register", {}, "not json", "1.2.3.4").body.code, "bad_request")
	var bot := web.handle("POST", "/api/register", {}, JSON.stringify({"account": "botty", "password": "secret123", "website": "x"}), "1.2.3.4")
	assert_eq(bot.status, 400, "honeypot field rejects bots")
	assert_false(tw.gs.persistence.account_exists("botty"))

func test_signups_per_address_are_limited() -> void:
	tw.gs.cfg.web_signups_per_hour = 3            # the real limit (TestWorld relaxes it, D-082)
	for i in tw.gs.cfg.web_signups_per_hour:
		assert_eq(_register("user_%d" % i, "secret123").status, 201)
	var r := _register("one_more", "secret123")
	assert_eq(r.status, 429)
	assert_eq(r.body.code, "rate_limited")
	assert_eq(_register("other_ip", "secret123", "5.6.7.8").status, 201, "another address is not affected")
	tw.gs.unix_offset += 3601
	assert_eq(_register("next_hour", "secret123").status, 201, "the limit is per hour")

func test_requests_per_minute_are_limited() -> void:
	for i in WebApi.REQUESTS_PER_MINUTE:
		web.handle("GET", "/api/status", {}, "", "7.7.7.7")
	assert_eq(web.handle("GET", "/api/status", {}, "", "7.7.7.7").status, 429)

func test_status_and_routes() -> void:
	var r := web.handle("GET", "/api/status", {}, "", "1.2.3.4")
	assert_eq(r.status, 200)
	assert_eq(r.body.online, 0)
	assert_eq(r.body.name, tw.gs.cfg.server_name)
	assert_eq(web.handle("POST", "/api/status", {}, "", "1.2.3.4").status, 405)
	assert_eq(web.handle("GET", "/api/register", {}, "", "1.2.3.4").status, 405)
	assert_eq(web.handle("GET", "/nope", {}, "", "1.2.3.4").status, 404)
	assert_eq(web.handle("OPTIONS", "/api/register", {}, "", "1.2.3.4").status, 204)

func test_parse_request() -> void:
	var head := "POST /api/register?x=1 HTTP/1.1\r\nHost: a\r\nContent-Length: 5\r\n\r\n"
	assert_true(WebApi.parse_request(head.to_ascii_buffer()).is_empty(), "waits for the body")
	var req := WebApi.parse_request((head + "hello").to_utf8_buffer())
	assert_eq(req.method, "POST")
	assert_eq(req.path, "/api/register", "query string dropped")
	assert_eq(req.headers["content-length"], "5")
	assert_eq(req.body, "hello")
	assert_true(WebApi.parse_request("GET / HTTP/1.1\r\n".to_ascii_buffer()).is_empty(), "headers not finished")
	assert_eq(WebApi.parse_request("garbage\r\n\r\n".to_ascii_buffer()).method, "", "malformed")

func test_client_ip_trusts_only_a_local_proxy() -> void:
	var h := {"x-forwarded-for": "6.6.6.6, 8.8.4.4"}
	assert_eq(WebApi.client_ip("127.0.0.1", h), "8.8.4.4", "the entry the local proxy added")
	assert_eq(WebApi.client_ip("200.1.1.1", h), "200.1.1.1", "a remote client cannot fake its address")
	assert_eq(WebApi.client_ip("127.0.0.1", {}), "127.0.0.1")

func test_real_http_request() -> void:
	var port := 18000 + randi() % 2000
	assert_eq(web.start(port), OK, "listens")
	var tcp := StreamPeerTCP.new()
	tcp.connect_to_host("127.0.0.1", port)
	var body := JSON.stringify({"account": "tcp_user", "password": "secret123", "email": "tcp@example.com"})
	var sent := false
	var got := PackedByteArray()
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 3000:
		web.poll()
		tcp.poll()
		var st := tcp.get_status()
		if st == StreamPeerTCP.STATUS_CONNECTED and not sent:
			tcp.put_data(("POST /api/register HTTP/1.1\r\nHost: x\r\nContent-Type: application/json\r\nContent-Length: %d\r\n\r\n%s" % [body.to_utf8_buffer().size(), body]).to_utf8_buffer())
			sent = true
		if sent and tcp.get_available_bytes() > 0:
			got.append_array(tcp.get_partial_data(tcp.get_available_bytes())[1])
		if sent and (st == StreamPeerTCP.STATUS_NONE or st == StreamPeerTCP.STATUS_ERROR):
			break
		if got.get_string_from_utf8().contains("}"):
			break
		OS.delay_msec(5)
	web.stop()
	var text := got.get_string_from_utf8()
	assert_true(text.begins_with("HTTP/1.1 201"), "201 Created, got: " + text.left(40))
	assert_true(text.contains("\"account\":\"tcp_user\""))
	assert_true(tw.gs.persistence.account_exists("tcp_user"))

func test_login_and_dashboard() -> void:
	_register("dash_user", "secret123", "1.2.3.4", "Dash@Example.com")
	var doc: Dictionary = tw.gs.persistence.load_account("dash_user")
	assert_eq(doc["email"], "dash@example.com", "e-mail saved, lower-cased")
	doc["created_at"] = tw.gs.unix_time() - 3 * 86400 - 60
	var rec := tw.gs.auth.new_character_record("Sir Dash", "dash_user", "mage")
	rec["level"] = 12
	tw.gs.persistence.save_character("Sir Dash", rec)
	doc["characters"] = ["Sir Dash"]
	tw.gs.persistence.save_account("dash_user", doc)
	assert_eq(_login("dash_user", "wrong").body.code, "bad_login")
	var lr := _login("Dash_User", "secret123")
	assert_eq(lr.status, 200)
	var token: String = lr.body.token
	assert_eq(token.length(), 48)
	var a := web.handle("GET", "/api/account", _auth(token), "", "1.2.3.4")
	assert_eq(a.status, 200)
	assert_eq(a.body.account, "dash_user")
	assert_eq(a.body.email, "dash@example.com")
	assert_eq(a.body.days, 3, "whole days since the account was made")
	assert_eq(a.body.characters.size(), 1)
	var c: Dictionary = a.body.characters[0]
	assert_eq(c.name, "Sir Dash")
	assert_eq(c.vocation_name, "Mage")
	assert_eq(c.level, 12)
	assert_eq(c.map_name, "Hollowmere")
	assert_false(c.online)
	assert_false(a.body.has("password"), "never sent")
	assert_false(JSON.stringify(a.body).contains("salt"), "no password data at all")
	assert_eq(web.handle("GET", "/api/account", {}, "", "1.2.3.4").status, 401, "needs a token")
	assert_eq(web.handle("GET", "/api/account", _auth("abc"), "", "1.2.3.4").status, 401, "unknown token")
	assert_eq(web.handle("POST", "/api/logout", _auth(token), "", "1.2.3.4").status, 200)
	assert_eq(web.handle("GET", "/api/account", _auth(token), "", "1.2.3.4").status, 401, "logged out")

func test_tokens_expire() -> void:
	_register("exp_user", "secret123")
	var token: String = _login("exp_user", "secret123").body.token
	assert_eq(web.account_for(token), "exp_user")
	tw.gs.unix_offset += WebApi.TOKEN_TTL_S + 1
	assert_eq(web.account_for(token), "", "expired")

func test_change_email_also_updates_a_live_game_session() -> void:
	_register("mail_user", "secret123")
	var sid := 60
	tw.gs.on_connect(sid, "test")
	tw.gs.handle_message(sid, {"t": Proto.C_HELLO, "v": Proto.VERSION})
	tw.gs.handle_message(sid, {"t": Proto.C_LOGIN, "account": "mail_user", "password": "secret123"})
	var token: String = _login("mail_user", "secret123").body.token
	assert_eq(web.handle("POST", "/api/account/email", _auth(token), JSON.stringify({"email": "bad", "password": "secret123"}), "1.2.3.4").body.code, "bad_email")
	tw.gs.unix_offset += WebApi.MAIL_GAP_S     # past the gap after the sign-up e-mail
	var r := web.handle("POST", "/api/account/email", _auth(token), JSON.stringify({"email": "new@example.com", "password": "secret123"}), "1.2.3.4")
	assert_eq(r.status, 200)
	# creating a character in game saves the session's copy of the account
	tw.gs.handle_message(sid, {"t": Proto.C_CREATE_CHAR, "name": "Mail Knight", "vocation": "warrior"})
	var doc: Dictionary = tw.gs.persistence.load_account("mail_user")
	assert_eq(doc["email"], "new@example.com", "the game's save keeps the new e-mail")
	assert_eq(doc["characters"].size(), 1)

func test_website_login_shares_the_game_lockout() -> void:
	_register("lock_user", "secret123")
	for i in 5:
		_login("lock_user", "nope", "3.3.3.%d" % i)
	var r := _login("lock_user", "secret123", "4.4.4.4")
	assert_eq(r.status, 429)
	assert_eq(r.body.code, "locked", "5 failures lock the account, like in game")

# ---- e-mail confirmation and password reset ----------------------------------------------

## The secret from the newest e-mail's link (the part after `key=`).
func _mail_secret(key: String) -> String:
	var re := RegEx.new()
	re.compile(key + "=([0-9a-f]{64})")
	var m := re.search(web.mailer.sent[-1].text)
	return m.get_string(1) if m else ""

func _post(path: String, data: Dictionary, ip := "1.2.3.4", headers := {}) -> Dictionary:
	return web.handle("POST", path, headers, JSON.stringify(data), ip)

func _verified(acc: String) -> bool:
	return bool(tw.gs.persistence.load_account(acc).get("email_verified", false))

func test_sign_up_sends_a_confirmation_that_confirms_the_email() -> void:
	tw.gs.cfg.site_url = "https://jogue.exemplo.com/"
	_register("conf_user", "secret123", "1.2.3.4", "conf@example.com")
	assert_eq(web.mailer.sent.size(), 1)
	var mail: Dictionary = web.mailer.sent[-1]
	assert_eq(mail.to, "conf@example.com")
	assert_true(mail.text.contains("https://jogue.exemplo.com/conta.html?conta=conf_user&confirmar="), "link to the site")
	assert_true(mail.html.contains("Confirmar e-mail"))
	var secret := _mail_secret("confirmar")
	assert_eq(secret.length(), 64)
	var doc: Dictionary = tw.gs.persistence.load_account("conf_user")
	assert_false(JSON.stringify(doc).contains(secret), "only the hash of the secret is stored")
	assert_false(_verified("conf_user"))
	var token: String = _login("conf_user", "secret123").body.token
	assert_false(web.handle("GET", "/api/account", _auth(token), "", "1.2.3.4").body.email_verified)
	assert_eq(_post("/api/email/confirm", {"account": "conf_user", "token": "0".repeat(64)}).body.code, "bad_token")
	assert_eq(_post("/api/email/confirm", {"account": "other", "token": secret}).body.code, "bad_token")
	var r := _post("/api/email/confirm", {"account": "conf_user", "token": secret})
	assert_eq(r.status, 200)
	assert_true(_verified("conf_user"))
	assert_true(web.handle("GET", "/api/account", _auth(token), "", "1.2.3.4").body.email_verified)
	assert_eq(_post("/api/email/confirm", {"account": "conf_user", "token": secret}).body.code, "bad_token", "single use")

func test_confirmation_links_expire() -> void:
	_register("late_user", "secret123")
	var secret := _mail_secret("confirmar")
	tw.gs.unix_offset += WebApi.CONFIRM_TTL_S + 1
	assert_eq(_post("/api/email/confirm", {"account": "late_user", "token": secret}).body.code, "bad_token")
	assert_false(_verified("late_user"))

func test_resend_confirmation() -> void:
	_register("again_user", "secret123")
	var token: String = _login("again_user", "secret123").body.token
	assert_eq(_post("/api/account/email/resend", {}, "1.2.3.4", _auth(token)).body.code, "wait", "right after the sign-up e-mail")
	tw.gs.unix_offset += WebApi.MAIL_GAP_S
	var old := _mail_secret("confirmar")
	assert_eq(_post("/api/account/email/resend", {}, "1.2.3.4", _auth(token)).status, 200)
	assert_eq(web.mailer.sent.size(), 2)
	assert_eq(_post("/api/email/confirm", {"account": "again_user", "token": old}).body.code, "bad_token", "a newer link replaces the old one")
	assert_eq(_post("/api/email/confirm", {"account": "again_user", "token": _mail_secret("confirmar")}).status, 200)
	tw.gs.unix_offset += WebApi.MAIL_GAP_S
	assert_eq(_post("/api/account/email/resend", {}, "1.2.3.4", _auth(token)).body.code, "already_confirmed")

func test_changing_the_email_needs_the_password_and_a_new_confirmation() -> void:
	_register("chg_user", "secret123", "1.2.3.4", "first@example.com")
	_post("/api/email/confirm", {"account": "chg_user", "token": _mail_secret("confirmar")})
	var token: String = _login("chg_user", "secret123").body.token
	tw.gs.unix_offset += WebApi.MAIL_GAP_S
	var bad := _post("/api/account/email", {"email": "evil@example.com", "password": "nope123"}, "1.2.3.4", _auth(token))
	assert_eq(bad.body.code, "bad_password_check")
	assert_eq(_post("/api/account/email", {"email": "evil@example.com"}, "1.2.3.4", _auth(token)).body.code, "bad_password_check", "no password")
	assert_eq(tw.gs.persistence.load_account("chg_user").email, "first@example.com", "unchanged")
	var r := _post("/api/account/email", {"email": "second@example.com", "password": "secret123"}, "1.2.3.4", _auth(token))
	assert_eq(r.status, 200)
	assert_false(r.body.email_verified)
	assert_false(_verified("chg_user"), "a new address must be confirmed again")
	assert_eq(web.mailer.sent[-1].to, "second@example.com")
	var r2 := _post("/api/account/email", {"email": "third@example.com", "password": "secret123"}, "1.2.3.4", _auth(token))
	assert_eq(r2.body.code, "wait", "each change sends an e-mail, so changes are spaced out")

func test_forgot_password_sends_a_link_only_to_a_confirmed_email() -> void:
	_register("lost_user", "secret123", "1.2.3.4", "lost@example.com")
	var n := web.mailer.sent.size()
	var r := _post("/api/password/forgot", {"account": "lost_user"}, "2.2.2.2")
	assert_eq(r.status, 200)
	assert_eq(web.mailer.sent.size(), n, "e-mail not confirmed yet: nothing sent")
	assert_eq(_post("/api/password/forgot", {"account": "nobody_here"}, "2.2.2.2").body, {"ok": true}, "same answer for unknown accounts")
	_post("/api/email/confirm", {"account": "lost_user", "token": _mail_secret("confirmar")})
	_post("/api/password/forgot", {"account": "Lost_User"}, "2.2.2.2")
	assert_eq(web.mailer.sent.size(), n + 1)
	assert_eq(web.mailer.sent[-1].to, "lost@example.com")
	assert_true(web.mailer.sent[-1].text.contains("senha.html?conta=lost_user&token="))
	_post("/api/password/forgot", {"account": "lost_user"}, "2.2.2.3")
	assert_eq(web.mailer.sent.size(), n + 1, "one e-mail every few minutes per account")
	for i in WebApi.FORGOT_PER_HOUR:
		_post("/api/password/forgot", {"account": "x%d" % i}, "9.9.9.9")
	assert_eq(_post("/api/password/forgot", {"account": "lost_user"}, "9.9.9.9").status, 429, "per address limit")

func test_reset_password_changes_it_and_signs_everything_out() -> void:
	_register("reset_user", "oldpass1", "1.2.3.4", "reset@example.com")
	_post("/api/email/confirm", {"account": "reset_user", "token": _mail_secret("confirmar")})
	var site_token: String = _login("reset_user", "oldpass1").body.token
	var sid := 70
	tw.gs.on_connect(sid, "test")
	tw.gs.handle_message(sid, {"t": Proto.C_HELLO, "v": Proto.VERSION})
	tw.gs.handle_message(sid, {"t": Proto.C_LOGIN, "account": "reset_user", "password": "oldpass1"})
	assert_true(tw.gs.sessions.has(sid))
	_post("/api/password/forgot", {"account": "reset_user"})
	var secret := _mail_secret("token")
	assert_eq(_post("/api/password/reset", {"account": "reset_user", "token": "f".repeat(64), "password": "newpass1"}).body.code, "bad_token")
	assert_eq(_post("/api/password/reset", {"account": "reset_user", "token": secret, "password": "123"}).body.code, "bad_password")
	var r := _post("/api/password/reset", {"account": "reset_user", "token": secret, "password": "newpass1"})
	assert_eq(r.status, 200)
	assert_eq(_post("/api/password/reset", {"account": "reset_user", "token": secret, "password": "again12"}).body.code, "bad_token", "single use")
	assert_eq(_login("reset_user", "oldpass1").body.code, "bad_login", "old password is gone")
	assert_eq(_login("reset_user", "newpass1").status, 200)
	assert_eq(web.account_for(site_token), "", "site sessions ended")
	assert_false(tw.gs.sessions.has(sid), "game connection kicked")

func test_reset_links_expire() -> void:
	_register("slow_user", "oldpass1")
	_post("/api/email/confirm", {"account": "slow_user", "token": _mail_secret("confirmar")})
	_post("/api/password/forgot", {"account": "slow_user"})
	var secret := _mail_secret("token")
	tw.gs.unix_offset += WebApi.RESET_TTL_S + 1
	assert_eq(_post("/api/password/reset", {"account": "slow_user", "token": secret, "password": "newpass1"}).body.code, "bad_token")

func test_gm_accounts_never_get_a_reset_link() -> void:
	_register("admin", "secret123")          # a test-server GM account (TestWorld)
	_post("/api/email/confirm", {"account": "admin", "token": _mail_secret("confirmar")})
	assert_true(_verified("admin"))
	var n := web.mailer.sent.size()
	assert_eq(_post("/api/password/forgot", {"account": "admin"}).status, 200, "same answer as always")
	assert_eq(web.mailer.sent.size(), n, "but no e-mail")

func test_mail_providers_build_their_requests() -> void:
	var cfg := Configs.ServerConfig.new()
	var m := Mailer.new(cfg, tw.gs.log)
	assert_false(m.is_real(), "log provider by default")
	m.from_email = "no-reply@exemplo.com"
	m.api_key = "KEY"
	var msg := {"to": "a@b.com", "subject": "S", "text": "T", "html": "<p>H</p>"}
	m.provider = "brevo"
	var b := m.build_request(msg)
	assert_eq(b.url, "https://api.brevo.com/v3/smtp/email")
	assert_true("api-key: KEY" in b.headers)
	var bb: Dictionary = JSON.parse_string(b.body)
	assert_eq(bb.to[0].email, "a@b.com")
	assert_eq(bb.htmlContent, "<p>H</p>")
	m.provider = "resend"
	var r := m.build_request(msg)
	assert_eq(r.url, "https://api.resend.com/emails")
	assert_true("Authorization: Bearer KEY" in r.headers)
	assert_eq(JSON.parse_string(r.body).from, "Strings <no-reply@exemplo.com>")
	cfg.mail_provider = "brevo"
	assert_false(Mailer.new(cfg, tw.gs.log).is_real(), "without an API key it falls back to the log")

# ---- servers that require a confirmed e-mail (require_email_confirmation) ----------------

func _game_login(sid: int, acc: String, pw: String) -> Dictionary:
	tw.gs.on_connect(sid, "test")
	tw.gs.handle_message(sid, {"t": Proto.C_HELLO, "v": Proto.VERSION})
	tw.gs.handle_message(sid, {"t": Proto.C_LOGIN, "account": acc, "password": pw})
	return tw.sent[sid][-1]

func test_unconfirmed_accounts_cannot_play_or_sign_in() -> void:
	tw.gs.cfg.require_email_confirmation = true
	_register("new_player", "secret123", "1.2.3.4", "new@example.com")
	var first := _mail_secret("confirmar")
	var n := web.mailer.sent.size()
	# website: right password, but locked; the link is resent once the 2-minute gap is over
	var r := _login("new_player", "secret123")
	assert_eq(r.status, 403)
	assert_eq(r.body.code, "email_unconfirmed")
	assert_eq(r.body.email, "n***w@example.com", "masked")
	assert_false(r.body.resent, "the sign-up e-mail just went out")
	assert_false(r.body.has("token"), "no session")
	assert_eq(_login("new_player", "wrong99").body.code, "bad_login", "a wrong password says nothing about the account")
	tw.gs.unix_offset += WebApi.MAIL_GAP_S
	assert_true(_login("new_player", "secret123").body.resent)
	assert_eq(web.mailer.sent.size(), n + 1, "link sent again")
	# game: locked too
	var g := _game_login(80, "new_player", "secret123")
	assert_eq(g["t"], Proto.S_ERROR)
	assert_eq(g["code"], "email_unconfirmed")
	assert_eq(tw.gs.sessions[80].account, "", "not logged in")
	# confirming (with the newest link) opens both
	assert_eq(_post("/api/email/confirm", {"account": "new_player", "token": first}).body.code, "bad_token", "replaced by the resent link")
	assert_eq(_post("/api/email/confirm", {"account": "new_player", "token": _mail_secret("confirmar")}).status, 200)
	assert_eq(_login("new_player", "secret123").status, 200)
	assert_eq(_game_login(81, "new_player", "secret123")["t"], Proto.S_LOGIN_OK)

func test_in_game_sign_up_is_closed_when_confirmation_is_required() -> void:
	tw.gs.cfg.require_email_confirmation = true
	tw.gs.cfg.site_url = "https://jogue.exemplo.com"
	var sid := 90
	tw.gs.on_connect(sid, "test")
	tw.gs.handle_message(sid, {"t": Proto.C_HELLO, "v": Proto.VERSION})
	tw.gs.handle_message(sid, {"t": Proto.C_REGISTER, "account": "ingame_acc", "password": "secret123"})
	var e: Dictionary = tw.sent[sid][-1]
	assert_eq(e["code"], "register_on_site")
	assert_true(str(e["text"]).contains("https://jogue.exemplo.com"))
	assert_false(tw.gs.persistence.account_exists("ingame_acc"))

func test_accounts_without_email_may_sign_in_to_add_one() -> void:
	tw.gs.auth.create_account("old_acc", "secret123", "game")      # made in game, before the rule
	tw.gs.cfg.require_email_confirmation = true
	var lr := _login("old_acc", "secret123")
	assert_eq(lr.status, 200, "website: allowed, to add an e-mail")
	assert_eq(_game_login(95, "old_acc", "secret123")["code"], "email_unconfirmed", "game: not until confirmed")

func test_mask_email() -> void:
	assert_eq(WebApi.mask_email("maria@gmail.com"), "m***a@gmail.com")
	assert_eq(WebApi.mask_email("ab@x.com"), "a***@x.com")
	assert_eq(WebApi.mask_email("bad"), "***")
