extends TestCase
## Website API (WebApi): HTTP parsing, sign-up rules, rate limits, trusted proxy address,
## and one real request over TCP.

var tw: TestWorld
var web: WebApi

func before_each() -> void:
	tw = TestWorld.make()
	web = WebApi.new(tw.gs)

func _register(acc: String, pw: String, ip := "1.2.3.4") -> Dictionary:
	return web.handle("POST", "/api/register", {}, JSON.stringify({"account": acc, "password": pw}), ip)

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
	var body := JSON.stringify({"account": "tcp_user", "password": "secret123"})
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
