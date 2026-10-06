class_name WebApi
extends RefCounted
## Small HTTP/1.1 API for the website (docs/WEBSITE.md): account sign-up and server status.
## Runs inside the authoritative server, polled from ServerHost._process like ServerNet, so
## accounts go through the same AuthService and persistence as in-game registration.
##
## Meant to listen on 127.0.0.1 behind a reverse proxy (Caddy) that adds HTTPS and serves the
## site. One request per connection (Connection: close), small bodies only.
##
##   GET  /api/status         -> {"ok": true, "name", "online", "protocol", "motd"}
##   POST /api/register       {"account", "password", "email"} -> {"ok": true, "account"}
##   POST /api/login          {"account", "password"} -> {"ok": true, "account", "token"}
##   GET  /api/account        (Authorization: Bearer <token>) -> account dashboard
##   POST /api/account/email  {"email"} (auth) -> {"ok": true, "email"}
##   POST /api/logout         (auth) -> {"ok": true}
## Errors: {"ok": false, "code", "text"} (codes as in-game, plus rate_limited, auth, locked).
## Tokens live in memory only: a server restart signs everyone out of the site.

const MAX_REQUEST_BYTES := 8192
const MAX_CONNECTIONS := 32
const TIMEOUT_MS := 5000
const REQUESTS_PER_MINUTE := 30
const TOKEN_TTL_S := 12 * 3600

class Conn extends RefCounted:
	var tcp: StreamPeerTCP
	var buf := PackedByteArray()
	var opened_ms := 0

var gs: GameServer
var server: TCPServer = null
var _conns: Array[Conn] = []
var _hits := {}       # ip -> Array of ms of recent requests (last minute)
var _signups := {}    # ip -> Array of unix times of accounts created (last hour)
var _tokens := {}     # token -> {"account", "expires"} (unix time)

func _init(p_gs: GameServer) -> void:
	gs = p_gs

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
	var now := Time.get_ticks_msec()
	for c: Conn in _conns.duplicate():
		c.tcp.poll()
		var st := c.tcp.get_status()
		if st != StreamPeerTCP.STATUS_CONNECTED or now - c.opened_ms > TIMEOUT_MS:
			_close(c)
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
		var res := handle(req.method, req.path, req.headers, req.body, ip)
		_reply(c, int(res.status), res.body)

## Parses one HTTP request. Returns {} while the request is incomplete, or a bad request
## marker ({"method": "", ...}) when it can never be valid.
static func parse_request(buf: PackedByteArray) -> Dictionary:
	var text := buf.get_string_from_ascii()
	var head_end := text.find("\r\n\r\n")
	if head_end < 0:
		return {}
	var lines := text.substr(0, head_end).split("\r\n")
	var first := lines[0].split(" ")
	if first.size() != 3 or not first[2].begins_with("HTTP/1."):
		return {"method": "", "path": "", "headers": {}, "body": ""}
	var headers := {}
	for i in range(1, lines.size()):
		var k := lines[i].find(":")
		if k > 0:
			headers[lines[i].substr(0, k).strip_edges().to_lower()] = lines[i].substr(k + 1).strip_edges()
	var length := int(headers.get("content-length", "0"))
	var body_start := head_end + 4
	if length < 0 or length > MAX_REQUEST_BYTES:
		return {"method": "", "path": "", "headers": {}, "body": ""}
	if buf.size() - body_start < length:
		return {}
	var path: String = first[1].get_slice("?", 0)
	return {"method": first[0].to_upper(), "path": path, "headers": headers,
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
func handle(method: String, path: String, headers: Dictionary, body: String, ip: String) -> Dictionary:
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
				"online": gs.world.players.size(), "protocol": Proto.VERSION, "motd": gs.cfg.motd}}
		"/api/register":
			if method != "POST":
				return _res(405, "method", "Use POST.")
			return _register(body, ip)
		"/api/login":
			if method != "POST":
				return _res(405, "method", "Use POST.")
			return _login(body, ip)
		"/api/account", "/api/account/email", "/api/logout":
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
				return _set_email(acc, body)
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
	var doc = gs.persistence.load_account(acc) if acc != "" else null
	if doc == null or not PasswordHasher.verify(pw, doc.get("password", {})):
		gs.security.login_failed(keys)
		if gs.security.is_gm_account(acc):
			gs.security.audit(acc, ip, "failed website login on a GM account")
		gs.log.warn("auth", "failed website login account=%s ip=%s" % [acc, ip])
		return _res(401, "bad_login", "Invalid account or password.")
	gs.security.login_ok("acc:" + acc)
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
	var doc = gs.persistence.load_account(acc)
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
		"created_at": created, "days": maxi(0, (now - created) / 86400), "characters": chars,
		"max_characters": gs.data.character.max_characters_per_account}}

func _set_email(acc: String, body: String) -> Dictionary:
	var m = _json_body(body)
	if not m is Dictionary:
		return _res(400, "bad_request", "Send JSON: {\"email\": ...}.")
	var email := str(m.get("email", "")).left(256).strip_edges().to_lower()
	if not gs.auth.valid_email(email):
		return _res(400, "bad_email", "Invalid e-mail address.")
	var doc = gs.persistence.load_account(acc)
	if not doc is Dictionary:
		return _res(401, "auth", "Sign in again.")
	doc["email"] = email
	if not gs.persistence.save_account(acc, doc):
		return _res(500, "server", "Could not save.")
	# A game connection of this account keeps its own copy and saves it later (new character):
	# update it too, or that save would bring the old e-mail back.
	for s in gs.sessions.values():
		if s.account == acc:
			s.account_doc["email"] = email
	gs.log.info("auth", "e-mail changed on the website: %s" % acc)
	return {"status": 200, "body": {"ok": true, "email": email}}

func _register(body: String, ip: String) -> Dictionary:
	var m = _json_body(body)
	if not m is Dictionary:
		return _res(400, "bad_request", "Send JSON: {\"account\": ..., \"password\": ...}.")
	if str(m.get("website", "")) != "":
		return _res(400, "bad_request", "Rejected.")       # honeypot field filled in by a bot
	if str(m.get("email", "")).strip_edges() == "":
		return _res(400, "bad_email", "An e-mail address is required.")
	var now := gs.unix_time()
	var recent: Array = _signups.get(ip, []).filter(func(t): return now - int(t) < 3600)
	_signups[ip] = recent
	if recent.size() >= gs.cfg.web_signups_per_hour:
		return _res(429, "rate_limited", "Too many accounts from this address. Try again later.")
	var r := gs.auth.create_account(str(m.get("account", "")).left(32), str(m.get("password", "")).left(128),
		"web " + ip, str(m.get("email", "")).left(256))
	if r.has("code"):
		return _res(409 if r.code == "account_taken" else 400, r.code, r.text)
	recent.append(now)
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
	401: "Unauthorized", 404: "Not Found", 405: "Method Not Allowed", 409: "Conflict", 413: "Payload Too Large",
	429: "Too Many Requests", 500: "Internal Server Error"}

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
