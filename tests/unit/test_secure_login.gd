extends TestCase
## Encrypted login (D-096) over REAL ENet connections in-process: the server listens on its
## plain port and over DTLS on a second one (ServerNet + NetSecurity); clients use ClientNet as
## the game does. Sign-up with an e-mail in the game, the DTLS-only rule and certificate pinning.

var tw: TestWorld
var net: ServerNet
var clients: Array = []
var confirmations: Array = []
static var _port := 17840
static var _tls_dir := ""
static var _server_tls: TLSOptions
static var _cert: X509Certificate

func before_each() -> void:
	if _server_tls == null:
		_tls_dir = OS.get_user_data_dir().path_join("test_dtls")
		_server_tls = NetSecurity.server_options(_tls_dir, 1)
		_cert = X509Certificate.new()
		_cert.load(_tls_dir.path_join(NetSecurity.CERT_FILE))
	tw = TestWorld.make()
	tw.gs.cfg.require_secure_login = true
	confirmations = []
	tw.gs.email_confirm = func(acc: String) -> bool:
		confirmations.append(acc)
		return true
	net = ServerNet.new(tw.gs)
	_port += 2
	assert_eq(net.start(_port, 8, _port + 1, _server_tls), OK, "server listens on both ports")
	clients = []

func after_each() -> void:
	for c in clients:
		c[0].close()
	net.stop()

## A client and the messages it got: [ClientNet, Array].
func _client(secure: bool, trust: X509Certificate = null) -> Array:
	var c := ClientNet.new()
	var got: Array = []
	c.message.connect(func(m): got.append(m))
	var tls: TLSOptions = TLSOptions.client(trust if trust else _cert, NetSecurity.COMMON_NAME) if secure else null
	c.connect_to("127.0.0.1", _port + 1 if secure else _port, tls)
	var pair := [c, got]
	clients.append(pair)
	return pair

func _pump_until(cond: Callable, ms := 4000) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		net.poll()
		for c in clients:
			c[0].poll()
		if cond.call():
			return true
		OS.delay_msec(2)
	return cond.call()

func _msg(pair: Array, t: String, code := ""):
	for m in pair[1]:
		if m["t"] == t and (code == "" or str(m.get("code", "")) == code):
			return m
	return null

func _hello(pair: Array) -> bool:
	if not _pump_until(func(): return pair[0].is_connected_to_server()):
		return false
	pair[0].send({"t": Proto.C_HELLO, "v": Proto.VERSION, "cb": Fe4rConst.CLIENT_BUILD})
	return _pump_until(func(): return _msg(pair, Proto.S_HELLO_OK) != null)

func test_server_key_is_made_once_and_kept() -> void:
	var c1 := X509Certificate.new()
	c1.load(_tls_dir.path_join(NetSecurity.CERT_FILE))
	assert_true(NetSecurity.server_options(_tls_dir, 1) != null, "loads the saved key")
	var c2 := X509Certificate.new()
	c2.load(_tls_dir.path_join(NetSecurity.CERT_FILE))
	assert_eq(c1.save_to_string(), c2.save_to_string(), "same certificate on the next start")
	assert_true(FileAccess.file_exists(NetSecurity.local_trust_path(1)), "certificate left for local clients")

func test_sign_up_with_email_and_login_over_dtls() -> void:
	tw.gs.cfg.require_email_confirmation = true
	var a := _client(true)
	assert_true(_hello(a), "DTLS handshake and hello")
	assert_true(tw.gs.sessions.values()[0].secure, "the session knows it is encrypted")
	a[0].send({"t": Proto.C_REGISTER, "account": "dtlsuser", "password": "Fios-2026x"})
	assert_true(_pump_until(func(): return _msg(a, Proto.S_ERROR, "bad_email") != null), "an e-mail is required")
	a[0].send({"t": Proto.C_REGISTER, "account": "dtlsuser", "password": "Fios-2026x", "email": "Maria.Fios@Example.com"})
	assert_true(_pump_until(func(): return _msg(a, Proto.S_REGISTER_OK) != null), "account made in the game")
	var ok = _msg(a, Proto.S_REGISTER_OK)
	assert_true(bool(ok.get("confirm", false)), "the client is told to wait for the link")
	assert_eq(str(ok.get("email", "")), "m***s@example.com", "the address shown masked")
	assert_eq(confirmations, ["dtlsuser"], "the confirmation e-mail went out")
	var doc = tw.gs.persistence.load_account("dtlsuser")
	assert_eq(str(doc.get("email", "")), "maria.fios@example.com")
	a[0].send({"t": Proto.C_LOGIN, "account": "dtlsuser", "password": "Fios-2026x"})
	assert_true(_pump_until(func(): return _msg(a, Proto.S_ERROR, "email_unconfirmed") != null), "no play before the link is opened")
	doc["email_verified"] = true
	tw.gs.persistence.save_account("dtlsuser", doc)
	a[0].send({"t": Proto.C_LOGIN, "account": "dtlsuser", "password": "Fios-2026x"})
	assert_true(_pump_until(func(): return _msg(a, Proto.S_LOGIN_OK) != null), "logs in over DTLS once confirmed")

func test_plain_port_only_says_update() -> void:
	tw.gs.persistence.save_account("plainuser", {"name": "plainuser", "password": PasswordHasher.hash_password("Fios-2026x", 10), "characters": []})
	var p := _client(false)
	assert_true(_hello(p), "older clients still reach the plain port")
	p[0].send({"t": Proto.C_LOGIN, "account": "plainuser", "password": "Fios-2026x"})
	assert_true(_pump_until(func(): return _msg(p, Proto.S_ERROR, "update") != null), "login refused: download the new version")
	p[0].send({"t": Proto.C_REGISTER, "account": "plainnew", "password": "Fios-2026x", "email": "a@b.com"})
	assert_true(_pump_until(func(): return p[1].filter(func(m): return str(m.get("code", "")) == "update").size() >= 2), "sign-up refused too")
	assert_true(_msg(p, Proto.S_LOGIN_OK) == null, "no login on the plain port")
	assert_false(tw.gs.persistence.account_exists("plainnew"), "no account made on the plain port")

func test_unpinned_server_is_refused() -> void:
	var c := Crypto.new()
	var other := c.generate_self_signed_certificate(c.generate_rsa(2048), "CN=%s,O=Strings,C=BR" % NetSecurity.COMMON_NAME)
	var x := _client(true, other)
	assert_false(_pump_until(func(): return x[0].is_connected_to_server(), 1500), "a server without the pinned key is never reached")
	assert_true(tw.gs.sessions.is_empty(), "and no session opens")

func test_two_encrypted_clients_and_one_plain_get_their_own_sessions() -> void:
	var a := _client(true)
	var b := _client(true)
	var p := _client(false)
	assert_true(_hello(a) and _hello(b) and _hello(p), "all three connected")
	assert_eq(tw.gs.sessions.size(), 3)
	var secure := tw.gs.sessions.values().filter(func(s): return s.secure).size()
	assert_eq(secure, 2, "two DTLS sessions, one plain")
	b[0].send({"t": Proto.C_PING, "c": 77})
	assert_true(_pump_until(func(): return _msg(b, Proto.S_PONG) != null), "answers reach the right client")
	assert_true(_msg(a, Proto.S_PONG) == null, "and only that one")
