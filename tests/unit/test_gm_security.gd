extends TestCase
## docs/SECURITY.md: layer 1 (reserved names, lockouts, audit) and layer 2 (a GM account's
## powers need an authorized computer's signature + the phone code; recovery words).

var tw: TestWorld
var sid := 500

func before_each() -> void:
	tw = TestWorld.make()
	tw.gs.cfg.gm_insecure_test = false        # the real server's behaviour

func _session(addr := "10.0.0.1") -> int:
	sid += 1
	tw.gs.on_connect(sid, addr)
	tw.gs.handle_message(sid, {"t": Proto.C_HELLO, "v": Proto.VERSION})
	return sid

func _last(s: int, t: String):
	var out = null
	for m in tw.sent.get(s, []):
		if m["t"] == t: out = m
	return out

## A GM account with a phone secret and recovery words, as the owner setupgd makes it.
func _make_gm(acc := "boss", pw := "thr0ne-key") -> Dictionary:     # D-082: no account name in it
	var s := _session()
	tw.gs.handle_message(s, {"t": Proto.C_REGISTER, "account": acc, "password": pw})
	var secret := Totp.new_secret()
	var words := RecoveryWords.generate()
	tw.gs.security.doc["accounts"][acc] = {"totp": secret, "recovery": PasswordHasher.hash_password(words, 10), "devices": []}
	tw.gs.security.doc["owner"] = acc
	tw.gs.security.save()
	return {"secret": secret, "words": words, "acc": acc, "pw": pw}

func _login(acc: String, pw: String, addr := "10.0.0.1") -> int:
	var s := _session(addr)
	tw.gs.handle_message(s, {"t": Proto.C_LOGIN, "account": acc, "password": pw})
	return s

func _code(secret: String, offset := 0) -> String:
	return Totp.code_at(secret, tw.gs.unix_time() / Totp.PERIOD + offset)

func _enter(s: int, name := "Boss Man") -> ServerPlayer:
	tw.gs.handle_message(s, {"t": Proto.C_CREATE_CHAR, "name": name, "vocation": "mage"})
	tw.gs.handle_message(s, {"t": Proto.C_ENTER, "name": name})
	return tw.gs.sessions[s].player

func _sign(key: CryptoKey, acc: String, nonce: String) -> String:
	var payload := GmSecurity.SIGN_PREFIX + acc + "|" + nonce
	return Marshalls.raw_to_base64(Crypto.new().sign(HashingContext.HASH_SHA256, payload.sha256_buffer(), key))

func test_totp_matches_rfc6238_vector() -> void:
	# RFC 6238 appendix B, SHA1 secret "12345678901234567890", T = 59 s -> 94287082 (8 digits)
	var secret := Totp.base32_encode("12345678901234567890".to_utf8_buffer())
	assert_eq(secret, "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ")
	assert_eq(Totp.code_at(secret, 59 / 30), "287082", "last 6 digits of 94287082")
	assert_eq(Totp.code_at(secret, 1111111109 / 30), "081804", "T=1111111109 -> 07081804")
	assert_eq(Totp.base32_decode(secret).get_string_from_utf8(), "12345678901234567890")

func test_recovery_words_list_and_phrase() -> void:
	var w := RecoveryWords.words()
	assert_eq(w.size(), 2048)
	var uniq := {}
	for x in w: uniq[x] = true
	assert_eq(uniq.size(), 2048, "every word is different")
	var ph := RecoveryWords.generate()
	assert_eq(RecoveryWords.normalize(ph.to_upper() + "  "), ph, "normalized")
	assert_eq(RecoveryWords.normalize("bada bada"), "", "12 words needed")
	assert_eq(RecoveryWords.normalize(ph.replace(" ", "")), ph, "typed all together")
	var numbered := ""
	var ws := ph.split(" ")
	for i in ws.size():
		numbered += "%d. %s
" % [i + 1, ws[i]]
	assert_eq(RecoveryWords.normalize(numbered), ph, "copied with the numbering")

func test_reserved_accounts_and_staff_names_blocked() -> void:
	var s := _session()
	for acc in ["admin", "dev", "gm", "adm_leo", "gm_joe"]:
		tw.gs.handle_message(s, {"t": Proto.C_REGISTER, "account": acc, "password": "whatever1"})
		assert_true(str(_last(s, Proto.S_ERROR)["code"]) in ["account_taken", "bad_account"], "%s cannot be registered" % acc)
		assert_false(tw.gs.persistence.account_exists(acc) and acc != "admin", "%s was not created" % acc)
	tw.gs.handle_message(s, {"t": Proto.C_REGISTER, "account": "player1", "password": "whatever1"})
	var s2 := _login("player1", "whatever1")
	for nm in ["Adm Leo", "Gm Bob", "Admin", "God King"]:
		tw.gs.handle_message(s2, {"t": Proto.C_CREATE_CHAR, "name": nm, "vocation": "mage"})
		assert_eq(str(_last(s2, Proto.S_ERROR)["code"]), "name_taken", "%s is reserved" % nm)

func test_lockout_survives_reconnects_and_blocks_the_right_password() -> void:
	var s := _session()
	tw.gs.handle_message(s, {"t": Proto.C_REGISTER, "account": "victim2", "password": "rightpass1"})
	for i in 5:
		var si := _login("victim2", "wrong%d" % i, "10.0.0.%d" % (i + 10))   # new connection and address each time
	var s2 := _login("victim2", "rightpass1", "10.9.9.9")
	assert_eq(str(_last(s2, Proto.S_ERROR)["code"]), "locked", "account locked even from a new address")
	tw.advance(61000)
	var s3 := _login("victim2", "rightpass1", "10.9.9.9")
	assert_true(_last(s3, Proto.S_LOGIN_OK) != null, "after the lock ends the right password works")

func test_gm_password_alone_gives_no_power() -> void:
	var g := _make_gm()
	var s := _login(g["acc"], g["pw"])
	var ok = _last(s, Proto.S_LOGIN_OK)
	assert_false(bool(ok["admin"]), "not admin at login")
	assert_true(bool(ok["gm"]), "but the client may offer the unlock")
	var p := _enter(s)
	assert_false(p.is_admin, "no powers in game")
	var gold := p.gold
	tw.gs.sessions[s].last_chat_ms = -100000
	tw.gs.chat.say(tw.gs.sessions[s], "local", "/gold 5000")
	assert_eq(p.gold, gold, "commands refused")

func test_pair_then_unlock_with_device_signature_and_phone_code() -> void:
	var g := _make_gm()
	var s := _login(g["acc"], g["pw"])
	var p := _enter(s)
	var key := Crypto.new().generate_rsa(2048)
	tw.gs.handle_message(s, {"t": Proto.C_GM_PAIR, "pub": key.save_to_string(true), "name": "PC de casa", "totp": _code(g["secret"])})
	var r = _last(s, Proto.S_GM_RESULT)
	assert_true(bool(r["ok"]), "paired with the phone code")
	var dev := str(r["device"])
	tw.gs.unix_offset += 30                              # next phone code
	tw.gs.handle_message(s, {"t": Proto.C_GM_CHALLENGE})
	var nonce := str(_last(s, Proto.S_GM_CHALLENGE)["nonce"])
	tw.gs.handle_message(s, {"t": Proto.C_GM_UNLOCK, "device": dev, "sig": _sign(key, g["acc"], nonce), "totp": _code(g["secret"])})
	assert_true(bool(_last(s, Proto.S_GM_RESULT)["ok"]), "unlocked")
	assert_true(p.is_admin, "powers granted")
	assert_true(p.gm_on("god"), "default powers on")
	assert_true(tw.gs.security.audit_lines.any(func(l): return str(l).contains("GM unlocked")), "audited")

func test_unlock_attacks_fail() -> void:
	var g := _make_gm()
	var s := _login(g["acc"], g["pw"])
	var p := _enter(s)
	var key := Crypto.new().generate_rsa(2048)
	tw.gs.handle_message(s, {"t": Proto.C_GM_PAIR, "pub": key.save_to_string(true), "name": "pc", "totp": _code(g["secret"])})
	var dev := str(_last(s, Proto.S_GM_RESULT)["device"])
	var used := _code(g["secret"])
	# 1) the same phone code again (replay)
	tw.gs.handle_message(s, {"t": Proto.C_GM_CHALLENGE})
	var n1 := str(_last(s, Proto.S_GM_CHALLENGE)["nonce"])
	tw.gs.handle_message(s, {"t": Proto.C_GM_UNLOCK, "device": dev, "sig": _sign(key, g["acc"], n1), "totp": used})
	assert_false(bool(_last(s, Proto.S_GM_RESULT)["ok"]), "a used code does not work twice")
	# 2) a key that was never authorized
	tw.gs.unix_offset += 30
	var thief := Crypto.new().generate_rsa(2048)
	tw.gs.handle_message(s, {"t": Proto.C_GM_CHALLENGE})
	var n2 := str(_last(s, Proto.S_GM_CHALLENGE)["nonce"])
	tw.gs.handle_message(s, {"t": Proto.C_GM_UNLOCK, "device": dev, "sig": _sign(thief, g["acc"], n2), "totp": _code(g["secret"])})
	assert_false(bool(_last(s, Proto.S_GM_RESULT)["ok"]), "another computer's signature fails")
	assert_false(p.is_admin)
	# 3) a wrong phone code (third failure)
	tw.gs.handle_message(s, {"t": Proto.C_GM_CHALLENGE})
	var nb := str(_last(s, Proto.S_GM_CHALLENGE)["nonce"])
	tw.gs.handle_message(s, {"t": Proto.C_GM_UNLOCK, "device": dev, "sig": _sign(key, g["acc"], nb), "totp": "000000"})
	assert_false(bool(_last(s, Proto.S_GM_RESULT)["ok"]), "wrong phone code fails")
	# now locked: even a correct unlock is refused for a while
	tw.gs.unix_offset += 30
	tw.gs.handle_message(s, {"t": Proto.C_GM_CHALLENGE})
	var n3 := str(_last(s, Proto.S_GM_CHALLENGE)["nonce"])
	tw.gs.handle_message(s, {"t": Proto.C_GM_UNLOCK, "device": dev, "sig": _sign(key, g["acc"], n3), "totp": _code(g["secret"])})
	assert_false(bool(_last(s, Proto.S_GM_RESULT)["ok"]), "3 failures lock GM unlocks for 15 minutes")
	# 4) a signature over an old challenge (replay of a captured unlock)
	tw.advance(15 * 60 * 1000 + 1000)
	tw.gs.unix_offset += 30
	tw.gs.handle_message(s, {"t": Proto.C_GM_UNLOCK, "device": dev, "sig": _sign(key, g["acc"], n3), "totp": _code(g["secret"])})
	assert_false(bool(_last(s, Proto.S_GM_RESULT)["ok"]), "a challenge works once")
	assert_false(p.is_admin)

func test_pair_with_recovery_words_and_normal_accounts_cannot_pair() -> void:
	var g := _make_gm()
	var s := _login(g["acc"], g["pw"])
	var key := Crypto.new().generate_rsa(2048)
	tw.gs.handle_message(s, {"t": Proto.C_GM_PAIR, "pub": key.save_to_string(true), "name": "novo pc", "words": "bada " + str(g["words"]).substr(5)})
	assert_false(bool(_last(s, Proto.S_GM_RESULT)["ok"]), "wrong words fail")
	tw.gs.handle_message(s, {"t": Proto.C_GM_PAIR, "pub": key.save_to_string(true), "name": "novo pc", "words": str(g["words"]).to_upper()})
	assert_true(bool(_last(s, Proto.S_GM_RESULT)["ok"]), "the 12 words authorize a new computer")
	var s2 := _session()
	tw.gs.handle_message(s2, {"t": Proto.C_REGISTER, "account": "sneaky", "password": "quiet-step9"})
	var s3 := _login("sneaky", "quiet-step9")
	tw.gs.handle_message(s3, {"t": Proto.C_GM_PAIR, "pub": key.save_to_string(true), "name": "x", "totp": "123456"})
	assert_false(bool(_last(s3, Proto.S_GM_RESULT)["ok"]), "a normal account cannot pair")
	tw.gs.handle_message(s3, {"t": Proto.C_GM_CHALLENGE})
	assert_eq(_last(s3, Proto.S_GM_CHALLENGE), null, "and gets no challenge")

func test_keystore_encrypts_the_private_key() -> void:
	GmKeyStore.path = "user://test_gm_device_%d.json" % Time.get_ticks_usec()   # never the real key file
	var pub := GmKeyStore.create("minha frase secreta")
	assert_false(GmKeyStore.exists(), "a new key waits as pending until the server accepts it")
	GmKeyStore.set_device_id("abc123")
	var raw := FileAccess.get_file_as_string(GmKeyStore.path)
	assert_false(raw.contains("PRIVATE KEY"), "the private key is not stored in the clear")
	var sig := GmKeyStore.sign("minha frase secreta", "hello")
	assert_true(GmSecurity.verify_signature(pub, "hello", Marshalls.base64_to_raw(sig)), "signs with the right passphrase")
	assert_eq(GmKeyStore.sign("frase errada", "hello"), "", "wrong passphrase: no signature")
	# a second authorization that fails keeps the working key
	GmKeyStore.create("outra frase qualquer")
	GmKeyStore.discard_pending()
	assert_ne(GmKeyStore.sign("minha frase secreta", "hello"), "", "the working key is untouched")
	GmKeyStore.forget()
	GmKeyStore.path = "user://gm_device.json"

func test_granted_gm_needs_the_owners_phone_code() -> void:
	var g := _make_gm()
	var s0 := _session()
	tw.gs.handle_message(s0, {"t": Proto.C_REGISTER, "account": "helper", "password": "lend-a-hand7"})
	tw.gs.security.doc["accounts"]["helper"] = {"devices": []}      # granted by the owner (tools/gm_setup --grant)
	tw.gs.security.save()
	var s := _login("helper", "lend-a-hand7")
	var p := _enter(s, "Helper Hank")
	var key := Crypto.new().generate_rsa(2048)
	tw.gs.handle_message(s, {"t": Proto.C_GM_PAIR, "pub": key.save_to_string(true), "name": "pc", "words": str(g["words"])})
	assert_false(bool(_last(s, Proto.S_GM_RESULT)["ok"]), "the owner's words are not for other GMs")
	tw.gs.handle_message(s, {"t": Proto.C_GM_PAIR, "pub": key.save_to_string(true), "name": "pc", "totp": _code(g["secret"])})
	var r = _last(s, Proto.S_GM_RESULT)
	assert_true(bool(r["ok"]), "paired with the OWNER's code")
	tw.gs.unix_offset += 30
	tw.gs.handle_message(s, {"t": Proto.C_GM_CHALLENGE})
	var n := str(_last(s, Proto.S_GM_CHALLENGE)["nonce"])
	tw.gs.handle_message(s, {"t": Proto.C_GM_UNLOCK, "device": str(r["device"]), "sig": _sign(key, "helper", n), "totp": _code(g["secret"])})
	assert_true(p.is_admin, "unlocked only with the owner's approval (code)")

func test_wrong_clock_is_reported_in_the_audit() -> void:
	var g := _make_gm()
	var s := _login(g["acc"], g["pw"])
	var key := Crypto.new().generate_rsa(2048)
	tw.gs.handle_message(s, {"t": Proto.C_GM_PAIR, "pub": key.save_to_string(true), "name": "pc", "totp": _code(g["secret"], 6)})
	assert_false(bool(_last(s, Proto.S_GM_RESULT)["ok"]))
	assert_true(tw.gs.security.audit_lines.any(func(l): return str(l).contains("clock is off")), "the audit says the phone clock is off")

## The owner, unlocked (authorized computer + phone code), in game.
func _owner_session(g: Dictionary) -> int:
	var s := _login(g["acc"], g["pw"])
	_enter(s)
	var key := Crypto.new().generate_rsa(2048)
	tw.gs.handle_message(s, {"t": Proto.C_GM_PAIR, "pub": key.save_to_string(true), "name": "pc", "totp": _code(g["secret"])})
	var dev := str(_last(s, Proto.S_GM_RESULT)["device"])
	tw.gs.unix_offset += 30
	tw.gs.handle_message(s, {"t": Proto.C_GM_CHALLENGE})
	var n := str(_last(s, Proto.S_GM_CHALLENGE)["nonce"])
	tw.gs.handle_message(s, {"t": Proto.C_GM_UNLOCK, "device": dev, "sig": _sign(key, g["acc"], n), "totp": _code(g["secret"])})
	tw.gs.unix_offset += 30
	return s

func _player(acc: String, char_name: String) -> Array:
	var s0 := _session()
	tw.gs.handle_message(s0, {"t": Proto.C_REGISTER, "account": acc, "password": "pass12345"})
	var s := _login(acc, "pass12345")
	return [s, _enter(s, char_name)]

func test_owner_grants_time_limited_gm_by_character_name() -> void:
	var g := _make_gm()
	var os := _owner_session(g)
	assert_true(tw.gs.sessions[os].player.gm_on("owner"), "the owner's powers carry the owner flag")
	var pl := _player("friend", "Friend Guy")
	var p: ServerPlayer = pl[1]
	# a wrong code is refused
	tw.gs.handle_message(os, {"t": Proto.C_GM_OWNER, "op": "grant", "name": "Friend Guy", "minutes": 60, "totp": "000000"})
	assert_false(bool(_last(os, Proto.S_GM_OWNER)["ok"]))
	assert_false(p.is_admin)
	tw.gs.handle_message(os, {"t": Proto.C_GM_OWNER, "op": "grant", "name": "Friend Guy", "minutes": 60, "totp": _code(g["secret"])})
	assert_true(bool(_last(os, Proto.S_GM_OWNER)["ok"]), "granted with a fresh code")
	assert_true(p.is_admin, "the online character is GM at once")
	assert_false(p.gm_on("owner"), "but never the owner")
	# the granted GM cannot grant anyone
	tw.gs.handle_message(pl[0], {"t": Proto.C_GM_OWNER, "op": "grant", "name": "Friend Guy", "minutes": 43200, "totp": _code(g["secret"])})
	assert_false(bool(_last(pl[0], Proto.S_GM_OWNER)["ok"]), "only the owner's session can grant")
	# time runs out
	tw.gs.unix_offset += 3601
	tw.advance(6000)
	assert_false(p.is_admin, "powers end when the time is over")

func test_owner_revokes_and_normal_accounts_cannot_use_the_owner_tab() -> void:
	var g := _make_gm()
	var os := _owner_session(g)
	var pl := _player("friend2", "Other Guy")
	tw.gs.handle_message(os, {"t": Proto.C_GM_OWNER, "op": "grant", "name": "Other Guy", "minutes": 1440, "totp": _code(g["secret"])})
	assert_true(pl[1].is_admin)
	tw.gs.handle_message(os, {"t": Proto.C_GM_OWNER, "op": "revoke", "name": "Other Guy"})
	assert_false(pl[1].is_admin, "revoked at once")
	var pl2 := _player("sneaky2", "Sneaky Guy")
	tw.gs.handle_message(pl2[0], {"t": Proto.C_GM_OWNER, "op": "list"})
	assert_false(bool(_last(pl2[0], Proto.S_GM_OWNER)["ok"]), "a normal account gets nothing")
	# the owner account logged in but NOT unlocked cannot use it either
	var s3 := _login(g["acc"], g["pw"])
	tw.gs.handle_message(s3, {"t": Proto.C_GM_OWNER, "op": "list"})
	assert_false(bool(_last(s3, Proto.S_GM_OWNER)["ok"]), "the owner's password alone gives no owner tab")

func test_owner_rotates_phone_key_and_words() -> void:
	var g := _make_gm()
	var os := _owner_session(g)
	tw.gs.handle_message(os, {"t": Proto.C_GM_OWNER, "op": "rotate", "totp": "111111"})
	assert_false(bool(_last(os, Proto.S_GM_OWNER)["ok"]), "needs the current code or words")
	tw.gs.handle_message(os, {"t": Proto.C_GM_OWNER, "op": "rotate", "words": str(g["words"])})
	var r = _last(os, Proto.S_GM_OWNER)
	assert_true(bool(r["ok"]) and str(r.get("new_secret", "")) != "", "new key shown once")
	assert_ne(str(r["new_secret"]), str(g["secret"]))
	assert_eq(str(r["new_words"]).split(" ").size(), 12)
	assert_false(tw.gs.security.audit_lines.any(func(l): return str(l).contains(str(r["new_secret"]))), "the new key is never logged")
