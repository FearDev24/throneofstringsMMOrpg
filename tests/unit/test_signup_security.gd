extends TestCase
## Account creation cannot be abused (D-082): weak names and passwords are refused, and new
## accounts are limited per address and for everyone together, in game and on the website.

var tw: TestWorld
var web: WebApi
var _sid := 300

func before_each() -> void:
	tw = TestWorld.make()
	# the real limits (TestWorld relaxes them for the other tests)
	tw.gs.cfg.web_signups_per_hour = 3
	tw.gs.cfg.signups_per_10min = 20
	tw.gs.cfg.register_interval_ms = 2000
	web = WebApi.new(tw.gs, null)

func _session(address: String) -> int:
	_sid += 1
	tw.gs.on_connect(_sid, address)
	tw.gs.handle_message(_sid, {"t": Proto.C_HELLO, "v": Proto.VERSION})
	return _sid

func _register(s: int, acc: String, pw: String) -> String:
	tw.gs.handle_message(s, {"t": Proto.C_REGISTER, "account": acc, "password": pw})
	for i in range(tw.sent.get(s, []).size() - 1, -1, -1):
		var m: Dictionary = tw.sent[s][i]
		if m["t"] == Proto.S_REGISTER_OK:
			return "ok"
		if m["t"] == Proto.S_ERROR:
			return str(m["code"])
	return ""

func test_weak_passwords_are_refused() -> void:
	for pw in ["aaaaaaaaaa", "aaaaaaaaaaaaaaaaaaaa", "12345678", "abcdefgh", "short1", "password1", "Qwerty123",
			"!!!!!!!!", "zzzzzzzz9"]:
		var why := AuthService.password_problem(pw, "player_one")
		if pw == "zzzzzzzz9":
			assert_eq(why, "", "letters and a digit, not one character: accepted")
		else:
			assert_ne(why, "", "refused: %s" % pw)
	assert_ne(AuthService.password_problem("my_player_one!", "player_one"), "", "not containing the account name")
	assert_eq(AuthService.password_problem("integration-pass"), "", "letters and a symbol are two kinds")
	assert_eq(AuthService.password_problem("secret123"), "")

func test_weak_account_names_are_refused() -> void:
	assert_ne(tw.gs.auth.account_problem("aaaaaaaaaaa"), "", "one character repeated")
	assert_ne(tw.gs.auth.account_problem("12345"), "", "no letter")
	assert_ne(tw.gs.auth.account_problem("__"), "", "too short")
	assert_eq(tw.gs.auth.account_problem("aaron_77"), "")

func test_the_reported_case_cannot_register_in_game() -> void:
	var s := _session("5.5.5.5")
	assert_eq(_register(s, "aaaaaaaaaaa", "aaaaaaaaaa"), "bad_account")
	tw.advance(2100)
	assert_eq(_register(s, "real_name", "aaaaaaaaaa"), "bad_password")
	assert_false(tw.gs.persistence.account_exists("aaaaaaaaaaa"))

func test_one_attempt_every_two_seconds_per_connection() -> void:
	var s := _session("6.6.6.6")
	assert_eq(_register(s, "first_one", "secret123"), "ok")
	assert_eq(_register(s, "second_one", "secret123"), "rate_limited", "at once: refused")
	tw.advance(2100)
	assert_eq(_register(s, "second_one", "secret123"), "ok", "after 2 s: fine")

func test_three_accounts_an_hour_per_address() -> void:
	for i in 3:
		tw.advance(2100)
		assert_eq(_register(_session("7.7.7.7"), "player_%d" % i, "secret123"), "ok")
	tw.advance(2100)
	assert_eq(_register(_session("7.7.7.7"), "player_9", "secret123"), "rate_limited", "a 4th from the same address")
	assert_eq(_register(_session("8.8.8.8"), "player_10", "secret123"), "ok", "another address still can")

func test_a_flood_from_many_addresses_is_capped() -> void:
	var made := 0
	for i in 30:
		if _register(_session("10.0.0.%d" % i), "flood_%d" % i, "secret123") == "ok":
			made += 1
	assert_eq(made, 20, "at most 20 new accounts in 10 minutes, whatever the addresses")

func test_the_website_counts_with_the_game() -> void:
	for i in 3:
		tw.advance(2100)
		assert_eq(_register(_session("9.9.9.9"), "mixed_%d" % i, "secret123"), "ok")
	var r := web.handle("POST", "/api/register", {}, JSON.stringify({"account": "web_four", "password": "secret123", "email": "a@b.co"}), "9.9.9.9")
	assert_eq(int(r.status), 429, "the site sees the game's accounts from that address")
	var weak := web.handle("POST", "/api/register", {}, JSON.stringify({"account": "web_weak", "password": "aaaaaaaa", "email": "c@d.co"}), "4.4.4.4")
	assert_eq(str(weak.body.code), "bad_password", "the site uses the same password rule")
