class_name WebApi
extends RefCounted
## Small HTTP/1.1 API for the website (docs/WEBSITE.md): account sign-up and server status.
## Runs inside the authoritative server, polled from ServerHost._process like ServerNet, so
## accounts go through the same AuthService and persistence as in-game registration.
##
## Meant to listen on 127.0.0.1 behind a reverse proxy (Caddy) that adds HTTPS and serves the
## site. One request per connection (Connection: close), small bodies only.
##
##   GET  /api/status         -> {"ok": true, "name", "online", "protocol", "motd", "client_build"}
##   POST /api/register       {"account", "password", "email"} -> {"ok": true, "account"}
##   POST /api/login          {"account", "password"} -> {"ok": true, "account", "token"}
##   GET  /api/account        (Authorization: Bearer <token>) -> account dashboard
##   POST /api/account/email  {"email", "password"} (auth) -> {"ok": true, "email"}; sends a confirmation
##   POST /api/account/email/resend (auth) -> {"ok": true}; sends the confirmation again
##   POST /api/logout         (auth) -> {"ok": true}
##   POST /api/email/confirm  {"account", "token"} -> {"ok": true, "email"}   (link from the e-mail)
##   POST /api/password/forgot {"account"} -> {"ok": true} always (never says whether it exists)
##   POST /api/password/reset {"account", "token", "password"} -> {"ok": true}
##   GET  /api/spools/packs   -> {"ok", "enabled", "packs"}   (D-106, SpoolPayments)
##   POST /api/spools/checkout {"pack", "rules"} (auth) -> {"ok", "order", "url"}: Mercado Pago's page
##   GET  /api/spools/order?id=ORDER (auth) -> {"ok", "order", "spools"}
##   POST /api/payments/mp    Mercado Pago's notification (the payment is read from its API)
##   POST /api/payments/fake/approve {"order"} (auth) -> dev servers with payments_provider=fake
## Errors: {"ok": false, "code", "text"} (codes as in-game, plus rate_limited, auth, locked,
## bad_token, already_confirmed, wait, bad_password_check).
## Site sign-in tokens live in memory only: a server restart signs everyone out of the site.
## E-mail links carry a one-time secret; the account keeps only its SHA-256.

const MAX_REQUEST_BYTES := 8192
const MAX_CONNECTIONS := 32
const TIMEOUT_MS := 5000
const WAITING_TIMEOUT_MS := 20000   # a request waiting on Mercado Pago's API
const REQUESTS_PER_MINUTE := 30
const TOKEN_TTL_S := 12 * 3600
const CONFIRM_TTL_S := 48 * 3600
const RESET_TTL_S := 3600
const MAIL_GAP_S := 120            # one e-mail of each kind per account every 2 minutes
const FORGOT_PER_HOUR := 5         # password reset requests per network address

class Conn extends RefCounted:
	var tcp: StreamPeerTCP
	var buf := PackedByteArray()
	var opened_ms := 0
	var waiting := false        # answered later, when its password work is done (HashJobs)

var gs: GameServer
var server: TCPServer = null
var _conns: Array[Conn] = []
var _hits := {}       # ip -> Array of ms of recent requests (last minute)
var _tokens := {}     # token -> {"account", "expires"} (unix time)
var _mail_last := {}  # "kind:account" -> unix time of the last e-mail of that kind
var _forgot := {}     # ip -> Array of unix times of password reset requests (last hour)
var mailer: Mailer
var ranking: Ranking
var payments: SpoolPayments

func _init(p_gs: GameServer, p_mailer: Mailer = null, p_payments: SpoolPayments = null) -> void:
	gs = p_gs
	mailer = p_mailer if p_mailer else Mailer.new(gs.cfg, gs.log)
	payments = p_payments if p_payments else SpoolPayments.new(gs)
	if payments.mailer == null:
		payments.mailer = mailer
	ranking = Ranking.new(gs)

func start(port: int, bind := "127.0.0.1") -> Error:
	server = TCPServer.new()
	var err := server.listen(port, bind)
	if err != OK:
		server = null
	return err

func stop() -> void:
	for c: Conn in _conns:
		c.tcp.disconnect_from_host()
	_conns.clear()
	if server:
		server.stop()
		server = null

func poll() -> void:
	if server == null:
		return
	while server.is_connection_available():
		var tcp := server.take_connection()
		if _conns.size() >= MAX_CONNECTIONS:
			tcp.disconnect_from_host()
			continue
		var c := Conn.new()
		c.tcp = tcp
		c.opened_ms = Time.get_ticks_msec()
		_conns.append(c)
	payments.tick()
	var now := Time.get_ticks_msec()
	for c: Conn in _conns.duplicate():
		c.tcp.poll()
		var st := c.tcp.get_status()
		if st != StreamPeerTCP.STATUS_CONNECTED or now - c.opened_ms > (WAITING_TIMEOUT_MS if c.waiting else TIMEOUT_MS):
			_close(c)
			continue
		if c.waiting:
			continue
		var n := c.tcp.get_available_bytes()
		if n > 0:
			var r := c.tcp.get_partial_data(mini(n, MAX_REQUEST_BYTES + 1 - c.buf.size()))
			if r[0] == OK:
				c.buf.append_array(r[1])
		if c.buf.size() > MAX_REQUEST_BYTES:
			_reply(c, 413, {"ok": false, "code": "too_large", "text": "Request too large."})
			continue
		var req := parse_request(c.buf)
		if req.is_empty():
			continue        # incomplete: wait for more bytes
		var ip := client_ip(c.tcp.get_connected_host(), req.headers)
		_conn = c
		var res := handle(req.method, req.path, req.headers, req.body, ip, req.query)
		_conn = null
		if res.has("pending"):
			c.waiting = true            # its answer comes from _later
			continue
		_reply(c, int(res.status), res.body)

## Parses one HTTP request. Returns {} while the request is incomplete, or a bad request
## marker ({"method": "", ...}) when it can never be valid.
var _conn: Conn = null          # the connection being handled (for answers that come later)

## Password work off the game loop for a website request: `finish(result) -> response` runs on
## the main thread. Done at once (tests, low rounds): the response is returned. Otherwise the
## request answers {"pending": true} and its connection gets the response when it is ready.
func _later(iterations: int, work: Callable, finish: Callable) -> Dictionary:
	var c := _conn
	var st := {"done": false, "res": {}, "deferred": false}
	gs.hash_jobs.run(iterations, work, func(r):
		var out: Dictionary = finish.call(r)
		st.res = out
		st.done = true
		if st.deferred and c != null and c in _conns:
			c.waiting = false
			_reply(c, int(out.status), out.body))
	if st.done:
		return st.res
	st.deferred = true
	return {"pending": true}

## Work that answers later (an outside API): `start(done)` calls done(response) when ready. Done
## at once (tests): the response is returned; otherwise the connection gets it later.
func _async(start: Callable) -> Dictionary:
	var c := _conn
	var st := {"done": false, "res": {}, "deferred": false}
	start.call(func(out: Dictionary):
		st.res = out
		st.done = true
		if st.deferred and c != null and c in _conns:
			c.waiting = false
			_reply(c, int(out.status), out.body))
	if st.done:
		return st.res
	st.deferred = true
	return {"pending": true}

static func parse_request(buf: PackedByteArray) -> Dictionary:
	var text := buf.get_string_from_ascii()
	var head_end := text.find("\r\n\r\n")
	if head_end < 0:
		return {}
	var lines := text.substr(0, head_end).split("\r\n")
	var first := lines[0].split(" ")
	if first.size() != 3 or not first[2].begins_with("HTTP/1."):
		return {"method": "", "path": "", "headers": {}, "body": "", "query": {}}
	var headers := {}
	for i in range(1, lines.size()):
		var k := lines[i].find(":")
		if k > 0:
			headers[lines[i].substr(0, k).strip_edges().to_lower()] = lines[i].substr(k + 1).strip_edges()
	var length := int(headers.get("content-length", "0"))
	var body_start := head_end + 4
	if length < 0 or length > MAX_REQUEST_BYTES:
		return {"method": "", "path": "", "headers": {}, "body": "", "query": {}}
	if buf.size() - body_start < length:
		return {}
	var path: String = first[1].get_slice("?", 0)
	var query := {}
	if first[1].contains("?"):
		for kv in first[1].get_slice("?", 1).split("&", false):
			query[kv.get_slice("=", 0).uri_decode()] = kv.get_slice("=", 1).uri_decode() if kv.contains("=") else ""
	return {"method": first[0].to_upper(), "path": path, "headers": headers, "query": query,
		"body": buf.slice(body_start, body_start + length).get_string_from_utf8()}

## The real client address. Only a proxy on this machine is trusted to report it (Caddy sets
## X-Forwarded-For to the address it saw; the last entry is the one it added).
static func client_ip(peer_ip: String, headers: Dictionary) -> String:
	var local := peer_ip == "127.0.0.1" or peer_ip == "::1" or peer_ip == "::ffff:127.0.0.1"
	if local and headers.has("x-forwarded-for"):
		var parts := str(headers["x-forwarded-for"]).split(",")
		var last := parts[parts.size() - 1].strip_edges()
		if last != "":
			return last
	return peer_ip

## Routes one request. Returns {"status": int, "body": Dictionary}; no I/O, so tests call it.
func handle(method: String, path: String, headers: Dictionary, body: String, ip: String, query := {}) -> Dictionary:
	if method == "":
		return _res(400, "bad_request", "Malformed request.")
	if method == "OPTIONS":
		return {"status": 204, "body": {}}
	if not _allow_request(ip):
		return _res(429, "rate_limited", "Too many requests. Try again in a minute.")
	match path:
		"/api/status":
			if method != "GET":
				return _res(405, "method", "Use GET.")
			return {"status": 200, "body": {"ok": true, "name": gs.cfg.server_name,
				"online": gs.world.players.size(), "protocol": Proto.VERSION, "motd": gs.events.motd(),
				"client_build": Fe4rConst.CLIENT_BUILD}}
		"/api/ranking":
			if method != "GET":
				return _res(405, "method", "Use GET.")
			return {"status": 200, "body": ranking.get_ranking()}
		"/api/register":
			if method != "POST":
				return _res(405, "method", "Use POST.")
			return _register(body, ip)
		"/api/login":
			if method != "POST":
				return _res(405, "method", "Use POST.")
			return _login(body, ip)
		"/api/email/confirm", "/api/password/forgot", "/api/password/reset":
			if method != "POST":
				return _res(405, "method", "Use POST.")
			var m = _json_body(body)
			if not m is Dictionary:
				return _res(400, "bad_request", "Send a JSON object.")
			if path == "/api/email/confirm":
				return _confirm_email(m)
			if path == "/api/password/forgot":
				return _forgot_password(m, ip)
			return _reset_password(m, ip)
		"/api/spools/packs":
			if method != "GET":
				return _res(405, "method", "Use GET.")
			return {"status": 200, "body": {"ok": true, "enabled": payments.enabled(), "packs": payments.public_packs(),
				"launch_bonus": SpoolPayments.LAUNCH_BONUS}}
		"/api/payments/mp":
			if method != "POST":
				return _res(405, "method", "Use POST.")
			return payments.webhook(query, headers, body)
		"/api/spools/checkout", "/api/spools/order", "/api/payments/fake/approve":
			var want_p := "GET" if path == "/api/spools/order" else "POST"
			if method != want_p:
				return _res(405, "method", "Use %s." % want_p)
			var acc_p := account_for(_bearer(headers))
			if acc_p == "":
				return _res(401, "auth", "Sign in again.")
			if path == "/api/spools/order":
				return payments.order_status(acc_p, str(query.get("id", "")).left(32))
			var m_p = _json_body(body)
			if not m_p is Dictionary:
				return _res(400, "bad_request", "Send a JSON object.")
			if path == "/api/payments/fake/approve":
				return payments.fake_approve(acc_p, str(m_p.get("order", "")).left(32), bool(m_p.get("card", false)))
			var pack := str(m_p.get("pack", "")).left(32)
			var r_v = m_p.get("rules", 0)
			var rules := int(r_v) if (r_v is float or r_v is int) else 0
			return _async(func(done): payments.checkout(acc_p, pack, done, rules))
		"/api/account", "/api/account/email", "/api/account/email/resend", "/api/logout":
			var want := "GET" if path == "/api/account" else "POST"
			if method != want:
				return _res(405, "method", "Use %s." % want)
			var token := _bearer(headers)
			var acc := account_for(token)
			if acc == "":
				return _res(401, "auth", "Sign in again.")
			if path == "/api/logout":
				_tokens.erase(token)
				return {"status": 200, "body": {"ok": true}}
			if path == "/api/account/email":
				return _set_email(acc, body, ip)
			if path == "/api/account/email/resend":
				return _resend_confirmation(acc)
			return _account(acc)
	return _res(404, "not_found", "Unknown endpoint.")

static func _json_body(body: String):
	var json := JSON.new()            # not JSON.parse_string: bad bodies must not spam the engine log
	return json.data if json.parse(body) == OK else null

static func _bearer(headers: Dictionary) -> String:
	var h := str(headers.get("authorization", ""))
	return h.substr(7).strip_edges() if h.to_lower().begins_with("bearer ") else ""

## The account a site token belongs to ("" when unknown or expired).
func account_for(token: String) -> String:
	if token == "" or not _tokens.has(token):
		return ""
	var t: Dictionary = _tokens[token]
	if gs.unix_time() >= int(t.expires):
		_tokens.erase(token)
		return ""
	return t.account

## Same lockouts as the game's login (per account and per address, GmSecurity).
func _login(body: String, ip: String) -> Dictionary:
	var m = _json_body(body)
	if not m is Dictionary:
		return _res(400, "bad_request", "Send JSON: {\"account\": ..., \"password\": ...}.")
	var acc := str(m.get("account", "")).left(32).strip_edges().to_lower()
	var pw := str(m.get("password", "")).left(128)
	var keys := ["acc:" + acc, "ip:" + ip]
	var wait := gs.security.locked_for(keys)
	if wait > 0:
		return _res(429, "locked", "Too many failed logins. Try again in %d s." % wait)
	var st := {"doc": null, "ok": false}
	var it := gs.cfg.password_iterations
	var doc0 = gs.persistence.load_account(acc) if acc != "" else null
	if doc0 is Dictionary:
		it = int(doc0.get("password", {}).get("iterations", it))
	return _later(it, func():
		if not doc0 is Dictionary:
			PasswordHasher.hash_password(pw, it)          # same work for an unknown name
			return false
		return PasswordHasher.verify(pw, doc0.get("password", {})), func(ok): return _login_checked(acc, doc0 if ok else null, keys, ip))

func _login_checked(acc: String, doc, keys: Array, ip: String) -> Dictionary:
	if doc == null:
		gs.security.login_failed(keys)
		if gs.security.is_gm_account(acc):
			gs.security.audit(acc, ip, "failed website login on a GM account")
		gs.log.warn("auth", "failed website login account=%s ip=%s" % [acc, ip])
		return _res(401, "bad_login", "Invalid account or password.")
	gs.security.login_ok("acc:" + acc)
	# An account with an unconfirmed e-mail stays locked until the link is opened; the right
	# password resends the link (spaced like every account e-mail). An account with no e-mail at
	# all (made in game before) may sign in, to add one.
	if gs.cfg.require_email_confirmation and str(doc.get("email", "")) != "" and not gs.auth.email_confirmed(doc):
		var resent := false
		if _mail_wait("confirm:" + acc) == 0:
			resent = _send_confirmation(acc, doc)
		var r := _res(403, "email_unconfirmed", "Confirm your e-mail first: open the link we sent you.")
		r.body["email"] = mask_email(str(doc.email))
		r.body["resent"] = resent
		return r
	if gs.security.is_gm_account(acc):
		gs.security.audit(acc, ip, "website login (read-only dashboard)")
	var now := gs.unix_time()
	for k in _tokens.keys():
		if now >= int(_tokens[k].expires):
			_tokens.erase(k)
	var token := Crypto.new().generate_random_bytes(24).hex_encode()
	_tokens[token] = {"account": acc, "expires": now + TOKEN_TTL_S}
	return {"status": 200, "body": {"ok": true, "account": acc, "token": token}}

## Dashboard data: account name, e-mail, age, and each character's vocation and level.
func _account(acc: String) -> Dictionary:
	payments.release_due(acc)                    # held first card purchases whose time is up
	var doc = payments.account_doc(acc)          # the game's live copy when a character is online
	if not doc is Dictionary:
		return _res(401, "auth", "Sign in again.")
	var now := gs.unix_time()
	var created := int(doc.get("created_at", now))
	var chars: Array = []
	for n in doc.get("characters", []):
		var r = gs.persistence.load_character(str(n))
		if not r is Dictionary:
			continue
		var voc_id := str(r.get("vocation", ""))
		var map_id := str(r.get("map", ""))
		var online: bool = gs.world.players_by_name.has(str(r.get("name", n)).to_lower())
		chars.append({"name": str(r.get("name", n)), "vocation": voc_id,
			"vocation_name": gs.data.vocations[voc_id].name if gs.data.vocations.has(voc_id) else voc_id,
			"level": int(r.get("level", 1)), "map": map_id,
			"map_name": gs.data.maps[map_id].name if gs.data.maps.has(map_id) else map_id,
			"created_at": int(r.get("created_at", 0)), "last_logout_at": int(r.get("last_logout_at", 0)),
			"online": online})
	return {"status": 200, "body": {"ok": true, "account": acc, "email": str(doc.get("email", "")),
		"email_verified": bool(doc.get("email_verified", false)),
		"created_at": created, "days": maxi(0, (now - created) / 86400), "characters": chars,
		"max_characters": gs.data.character.max_characters_per_account,
		"spools": int(doc.get("spools", 0)), "premium_until": int(doc.get("premium_until", 0)),
		"orders": SpoolPayments.public_orders(doc), "buy_enabled": payments.enabled(),
		"refunds": doc.get("refunds", []).size(), "buy_locked": doc.has("buy_locked"), "rules_version": SpoolPayments.RULES_VERSION,
		"launch_bonus": _launch_bonus(acc, doc)}}

## The beta purchases of an account and the launch bonus they give (D-109).
func _launch_bonus(acc: String, doc: Dictionary) -> Dictionary:
	if not doc.get("orders", {}).is_empty():
		payments.sync_ledger(acc, doc)
	var t := payments.launch_bonus(acc)
	return {"bought": t.bought, "bonus": t.bonus, "given": t.given_at > 0, "rate": SpoolPayments.LAUNCH_BONUS}

## Changing the e-mail needs the password: a stolen site session must not be able to send the
## account's password resets to another inbox. The new address starts unconfirmed.
func _set_email(acc: String, body: String, ip: String) -> Dictionary:
	var m = _json_body(body)
	if not m is Dictionary:
		return _res(400, "bad_request", "Send JSON: {\"email\": ..., \"password\": ...}.")
	var email := str(m.get("email", "")).left(256).strip_edges().to_lower()
	if not gs.auth.valid_email(email):
		return _res(400, "bad_email", "Invalid e-mail address.")
	var doc = gs.persistence.load_account(acc)
	if not doc is Dictionary:
		return _res(401, "auth", "Sign in again.")
	var keys := ["acc:" + acc, "ip:" + ip]
	var wait := gs.security.locked_for(keys)
	if wait > 0:
		return _res(429, "locked", "Too many failed logins. Try again in %d s." % wait)
	var pw := str(m.get("password", "")).left(128)
	var stored: Dictionary = doc.get("password", {})
	return _later(int(stored.get("iterations", gs.cfg.password_iterations)), func(): return PasswordHasher.verify(pw, stored),
		func(ok): return _email_checked(acc, email, keys) if ok else _wrong_password(keys))

func _wrong_password(keys: Array) -> Dictionary:
	gs.security.login_failed(keys)
	return _res(401, "bad_password_check", "Wrong password.")

func _email_checked(acc: String, email: String, _keys: Array) -> Dictionary:
	var doc = gs.persistence.load_account(acc)
	if not doc is Dictionary:
		return _res(401, "auth", "Sign in again.")
	if email == str(doc.get("email", "")) and bool(doc.get("email_verified", false)):
		return {"status": 200, "body": {"ok": true, "email": email, "email_verified": true}}
	var left := _mail_wait("confirm:" + acc)      # every change sends an e-mail: no spamming inboxes
	if left > 0:
		var w := _res(429, "wait", "Wait %d s before changing the e-mail again." % left)
		w.body["retry_in"] = left
		return w
	doc["email"] = email
	doc["email_verified"] = false
	if not _send_confirmation(acc, doc):
		return _res(500, "server", "Could not save.")
	gs.log.info("auth", "e-mail changed on the website: %s" % acc)
	return {"status": 200, "body": {"ok": true, "email": email, "email_verified": false}}

func _resend_confirmation(acc: String) -> Dictionary:
	var doc = gs.persistence.load_account(acc)
	if not doc is Dictionary:
		return _res(401, "auth", "Sign in again.")
	if str(doc.get("email", "")) == "":
		return _res(400, "bad_email", "Add an e-mail address first.")
	if bool(doc.get("email_verified", false)):
		return _res(400, "already_confirmed", "This e-mail is already confirmed.")
	var left := _mail_wait("confirm:" + acc)
	if left > 0:
		var w := _res(429, "wait", "Wait %d s before asking again." % left)
		w.body["retry_in"] = left
		return w
	if not _send_confirmation(acc, doc):
		return _res(500, "server", "Could not save.")
	return {"status": 200, "body": {"ok": true}}

## The confirmation e-mail of an account made in the game (D-096, AuthService.handle_register):
## the same link the website sends.
func send_confirmation(acc: String) -> bool:
	var doc = gs.persistence.load_account(acc)
	if not doc is Dictionary or str(doc.get("email", "")) == "":
		return false
	return _send_confirmation(acc, doc)

## Stores a new confirmation secret in the account (only its hash) and e-mails the link.
## A newer link replaces the older one.
func _send_confirmation(acc: String, doc: Dictionary) -> bool:
	var secret := _new_secret()
	var email := str(doc.get("email", ""))
	doc["email_confirm"] = {"hash": _sha256(secret), "email": email, "expires": gs.unix_time() + CONFIRM_TTL_S}
	if not _save_account(acc, doc):
		return false
	_mail_last["confirm:" + acc] = gs.unix_time()
	var link := _link("conta.html", {"conta": acc, "confirmar": secret})
	mailer.send(email, "Confirme seu e-mail · %s" % gs.cfg.mail_from_name,
		MailText.confirm_text(acc, link), MailText.confirm_html(acc, link))
	return true

func _confirm_email(m: Dictionary) -> Dictionary:
	var acc := str(m.get("account", "")).left(32).strip_edges().to_lower()
	var doc = gs.persistence.load_account(acc) if acc != "" else null
	var c: Dictionary = doc.get("email_confirm", {}) if doc is Dictionary else {}
	if c.is_empty() or not _token_ok(str(m.get("token", "")), c) or str(c.get("email", "")) != str(doc.get("email", "")):
		return _res(400, "bad_token", "This link is invalid or has expired.")
	doc.erase("email_confirm")
	doc["email_verified"] = true
	if not _save_account(acc, doc):
		return _res(500, "server", "Could not save.")
	gs.log.info("auth", "e-mail confirmed: %s" % acc)
	return {"status": 200, "body": {"ok": true, "account": acc, "email": doc.email}}

## Always gives the same answer, so nobody learns which accounts exist or have an e-mail.
## Only a confirmed e-mail gets a reset link. GM and staff accounts never get one
## (docs/SECURITY.md): their owner resets them on the server.
func _forgot_password(m: Dictionary, ip: String) -> Dictionary:
	var done := {"status": 200, "body": {"ok": true}}
	var now := gs.unix_time()
	var recent: Array = _forgot.get(ip, []).filter(func(t): return now - int(t) < 3600)
	_forgot[ip] = recent
	if recent.size() >= FORGOT_PER_HOUR:
		return _res(429, "rate_limited", "Too many requests. Try again later.")
	recent.append(now)
	var acc := str(m.get("account", "")).left(32).strip_edges().to_lower()
	var doc = gs.persistence.load_account(acc) if acc != "" else null
	if not doc is Dictionary or not bool(doc.get("email_verified", false)) or str(doc.get("email", "")) == "":
		return done
	if gs.security.is_gm_account(acc) or gs.security.reserved_account(acc):
		gs.security.audit(acc, ip, "website password reset refused (GM account)")
		return done
	if _mail_wait("reset:" + acc) > 0:
		return done
	var secret := _new_secret()
	doc["password_reset"] = {"hash": _sha256(secret), "expires": now + RESET_TTL_S}
	if not _save_account(acc, doc):
		return done
	_mail_last["reset:" + acc] = now
	var link := _link("senha.html", {"conta": acc, "token": secret})
	mailer.send(str(doc.email), "Redefinir sua senha · %s" % gs.cfg.mail_from_name,
		MailText.reset_text(acc, link), MailText.reset_html(acc, link))
	gs.log.info("auth", "password reset e-mail sent: %s (%s)" % [acc, ip])
	return done

func _reset_password(m: Dictionary, ip: String) -> Dictionary:
	var acc := str(m.get("account", "")).left(32).strip_edges().to_lower()
	var pw := str(m.get("password", "")).left(128)
	var doc = gs.persistence.load_account(acc) if acc != "" else null
	var r: Dictionary = doc.get("password_reset", {}) if doc is Dictionary else {}
	if r.is_empty() or not _token_ok(str(m.get("token", "")), r):
		return _res(400, "bad_token", "This link is invalid or has expired.")
	var bad_pw := AuthService.password_problem(pw, acc)
	if bad_pw != "":
		return _res(400, "bad_password", bad_pw)
	var it := gs.cfg.password_iterations
	return _later(it, func(): return PasswordHasher.hash_password(pw, it), func(h): return _reset_done(acc, h, r, ip))

func _reset_done(acc: String, hashed: Dictionary, used_reset: Dictionary, ip: String) -> Dictionary:
	var doc = gs.persistence.load_account(acc)
	if not doc is Dictionary or doc.get("password_reset", {}) != used_reset:
		return _res(400, "bad_token", "This link is invalid or has expired.")
	doc.erase("password_reset")
	doc["password"] = hashed
	if not _save_account(acc, doc):
		return _res(500, "server", "Could not save.")
	# Everything signed in with the old password ends: site sessions and game connections.
	for t in _tokens.keys():
		if _tokens[t].account == acc:
			_tokens.erase(t)
	for s in gs.sessions.values().duplicate():
		if s.account == acc:
			gs.kick(s.id, "password changed")
	gs.security.login_ok("acc:" + acc)
	gs.log.info("auth", "password reset on the website: %s (%s)" % [acc, ip])
	return {"status": 200, "body": {"ok": true, "account": acc}}

## Saves an account and hands the same document to any game connection of it: in game,
## creating a character saves the session's copy, which would otherwise undo this change.
func _save_account(acc: String, doc: Dictionary) -> bool:
	if not gs.persistence.save_account(acc, doc):
		return false
	for s in gs.sessions.values():
		if s.account == acc:
			s.account_doc = doc
	return true

func _token_ok(secret: String, stored: Dictionary) -> bool:
	return secret.length() == 64 and gs.unix_time() < int(stored.get("expires", 0)) \
		and _sha256(secret) == str(stored.get("hash", ""))

func _mail_wait(key: String) -> int:
	return maxi(0, MAIL_GAP_S - (gs.unix_time() - int(_mail_last.get(key, -MAIL_GAP_S))))

func _link(page: String, query: Dictionary) -> String:
	var parts: Array = []
	for k in query:
		parts.append("%s=%s" % [k, str(query[k]).uri_encode()])
	return "%s/%s?%s" % [gs.cfg.site_url.rstrip("/"), page, "&".join(parts)]

## "maria@gmail.com" -> "m***a@gmail.com": enough for the owner to recognise it.
static func mask_email(email: String) -> String:
	var at := email.find("@")
	if at < 1:
		return "***"
	var user := email.substr(0, at)
	var shown := user.left(1) + "***" + (user.right(1) if user.length() > 2 else "")
	return shown + email.substr(at)

static func _new_secret() -> String:
	return Crypto.new().generate_random_bytes(32).hex_encode()

static func _sha256(text: String) -> String:
	return text.sha256_text()

func _register(body: String, ip: String) -> Dictionary:
	var m = _json_body(body)
	if not m is Dictionary:
		return _res(400, "bad_request", "Send JSON: {\"account\": ..., \"password\": ...}.")
	if str(m.get("website", "")) != "":
		return _res(400, "bad_request", "Rejected.")       # honeypot field filled in by a bot
	if str(m.get("email", "")).strip_edges() == "":
		return _res(400, "bad_email", "An e-mail address is required.")
	# the same limits as in game, counted together (D-082): per address and for everyone
	var why := gs.auth.signup_limited(ip)
	if why != "":
		gs.log.warn("auth", "web sign-up refused (%s) from %s" % [why, ip])
		return _res(429, "rate_limited", "Too many accounts from this address. Try again later." if why == "address" else "Too many new accounts right now. Try again later.")
	var r := gs.auth.create_account(str(m.get("account", "")).left(32), str(m.get("password", "")).left(128),
		"web " + ip, str(m.get("email", "")).left(256))
	if r.has("code"):
		return _res(409 if r.code == "account_taken" else 400, r.code, r.text)
	gs.auth.signup_done(ip)
	var doc = gs.persistence.load_account(r.account)
	if doc is Dictionary:
		_send_confirmation(r.account, doc)
	return {"status": 201, "body": {"ok": true, "account": r.account}}

func _allow_request(ip: String) -> bool:
	var now := Time.get_ticks_msec()
	var recent: Array = _hits.get(ip, []).filter(func(t): return now - int(t) < 60000)
	if recent.size() >= REQUESTS_PER_MINUTE:
		_hits[ip] = recent
		return false
	recent.append(now)
	_hits[ip] = recent
	if _hits.size() > 4096:          # forget idle addresses so the table cannot grow forever
		for k in _hits.keys():
			if _hits[k].is_empty() or now - int(_hits[k][-1]) >= 60000:
				_hits.erase(k)
	return true

static func _res(status: int, code: String, text: String) -> Dictionary:
	return {"status": status, "body": {"ok": false, "code": code, "text": text}}

const _REASONS := {200: "OK", 201: "Created", 204: "No Content", 400: "Bad Request",
	401: "Unauthorized", 403: "Forbidden", 404: "Not Found", 405: "Method Not Allowed", 409: "Conflict", 413: "Payload Too Large",
	429: "Too Many Requests", 500: "Internal Server Error", 502: "Bad Gateway", 503: "Service Unavailable"}

func _reply(c: Conn, status: int, body: Dictionary) -> void:
	var payload := "" if status == 204 else JSON.stringify(body)
	var bytes := payload.to_utf8_buffer()
	var head := "HTTP/1.1 %d %s\r\nContent-Type: application/json; charset=utf-8\r\nContent-Length: %d\r\nCache-Control: no-store\r\nConnection: close\r\n" % [status, _REASONS.get(status, "OK"), bytes.size()]
	if gs.cfg.http_cors_origin != "":
		head += "Access-Control-Allow-Origin: %s\r\nAccess-Control-Allow-Methods: GET, POST, OPTIONS\r\nAccess-Control-Allow-Headers: Content-Type, Authorization\r\nVary: Origin\r\n" % gs.cfg.http_cors_origin
	var out := (head + "\r\n").to_ascii_buffer()
	out.append_array(bytes)
	c.tcp.put_data(out)
	_close(c)

func _close(c: Conn) -> void:
	c.tcp.disconnect_from_host()
	_conns.erase(c)
