extends TestCase
## D-112: a player deletes a character from the character list, with the name and the account
## password; what blocks it, what it cleans up, the name held for 30 days and the GM restore.

var tw: TestWorld
var sid := 700

func before_each() -> void:
	tw = TestWorld.make()

func _session() -> int:
	sid += 1
	tw.gs.on_connect(sid, "10.0.0.%d" % (sid % 200))
	tw.gs.handle_message(sid, {"t": Proto.C_HELLO, "v": Proto.VERSION})
	return sid

func _last(s: int, t: String):
	var out = null
	for m in tw.sent.get(s, []):
		if m["t"] == t: out = m
	return out

## An account with two characters, on the character list.
func _account(acc := "ana", pw := "secret123") -> int:
	var s := _session()
	tw.gs.handle_message(s, {"t": Proto.C_REGISTER, "account": acc, "password": pw})
	tw.gs.handle_message(s, {"t": Proto.C_LOGIN, "account": acc, "password": pw})
	for n in ["Ana Bela", "Ana Duna"]:
		tw.gs.handle_message(s, {"t": Proto.C_CREATE_CHAR, "name": n, "vocation": "mage"})
	return s

func _guilds_changed() -> void:
	tw.gs.guilds.save()
	tw.gs.guilds.reload()

func _delete(s: int, name: String, pw := "secret123") -> void:
	tw.gs.handle_message(s, {"t": Proto.C_DELETE_CHAR, "name": name, "password": pw})

func _names(s: int) -> Array:
	return tw.gs.sessions[s].account_doc.get("characters", [])

func test_needs_the_right_password_and_an_own_character() -> void:
	var s := _account()
	_delete(s, "Ana Bela", "wrong-pass1")
	assert_eq(str(_last(s, Proto.S_ERROR).code), "bad_password")
	assert_true(tw.gs.persistence.character_exists("Ana Bela"), "nothing deleted")
	var other := _session()
	tw.gs.handle_message(other, {"t": Proto.C_REGISTER, "account": "bruno", "password": "secret123"})
	tw.gs.handle_message(other, {"t": Proto.C_LOGIN, "account": "bruno", "password": "secret123"})
	_delete(other, "Ana Bela")
	assert_eq(str(_last(other, Proto.S_ERROR).code), "not_yours", "only the account's own characters")
	assert_true(tw.gs.persistence.character_exists("Ana Bela"))

func test_deletes_archives_and_frees_the_slot() -> void:
	var s := _account()
	_delete(s, "ana bela")                             # the case does not matter
	var list = _last(s, Proto.S_CHAR_LIST)
	assert_eq(str(list.deleted), "Ana Bela")
	assert_eq(list.characters.size(), 1)
	assert_eq(_names(s), ["Ana Duna"])
	assert_false(tw.gs.persistence.character_exists("Ana Bela"))
	assert_eq(tw.gs.persistence.load_account("ana")["characters"], ["Ana Duna"], "saved on the account")
	var a = tw.gs.deletion.archived("Ana Bela")
	assert_true(a is Dictionary and str(a.account) == "ana" and str(a.record.name) == "Ana Bela", "archived")
	tw.gs.handle_message(s, {"t": Proto.C_ENTER, "name": "Ana Bela"})
	assert_eq(tw.gs.sessions[s].player, null, "it cannot be played any more")

func test_the_name_is_held_for_30_days() -> void:
	var s := _account()
	_delete(s, "Ana Bela")
	var other := _session()
	tw.gs.handle_message(other, {"t": Proto.C_REGISTER, "account": "bruno", "password": "secret123"})
	tw.gs.handle_message(other, {"t": Proto.C_LOGIN, "account": "bruno", "password": "secret123"})
	tw.gs.handle_message(other, {"t": Proto.C_CREATE_CHAR, "name": "Ana Bela", "vocation": "mage"})
	assert_eq(str(_last(other, Proto.S_ERROR).code), "name_taken")
	tw.gs.unix_offset += CharacterDeletion.KEEP_DAYS * 86400 + 1
	tw.gs.handle_message(other, {"t": Proto.C_CREATE_CHAR, "name": "Ana Bela", "vocation": "mage"})
	assert_eq(str(_last(other, Proto.S_CHAR_LIST).get("created", "")), "Ana Bela", "free after 30 days")

func test_not_while_in_game_leading_a_guild_or_with_market_business() -> void:
	var s := _account()
	tw.gs.handle_message(s, {"t": Proto.C_ENTER, "name": "Ana Bela"})
	_delete(s, "Ana Bela")
	assert_true(tw.gs.persistence.character_exists("Ana Bela"), "not from inside the game")
	tw.gs.handle_message(s, {"t": Proto.C_LOGOUT})
	# a guild it leads
	tw.gs.guilds.doc["guilds"]["1"] = {"name": "Fios", "members": {"ana bela": {"name": "Ana Bela", "rank": "leader"}}, "invites": {}}
	_guilds_changed()
	_delete(s, "Ana Bela")
	assert_true(str(_last(s, Proto.S_ERROR).text).contains("leads the guild Fios"))
	tw.gs.guilds.doc["guilds"]["1"]["members"]["ana bela"]["rank"] = "member"
	tw.gs.guilds.doc["guilds"]["1"]["members"]["chefe"] = {"name": "Chefe", "rank": "leader"}
	tw.gs.guilds.doc["guilds"]["1"]["invites"]["ana duna"] = {"name": "Ana Duna", "by": "Chefe", "at": 0}
	_guilds_changed()
	# market offers and deliveries
	tw.gs.market.doc["offers"]["9"] = {"id": 9, "owner": "Ana Bela", "kind": "sell"}
	_delete(s, "Ana Bela")
	assert_true(str(_last(s, Proto.S_ERROR).text).contains("offers on the market"))
	tw.gs.market.doc["offers"].erase("9")
	tw.gs.market.doc["mail"]["ana bela"] = {"name": "Ana Bela", "gold": 50, "items": []}
	_delete(s, "Ana Bela")
	assert_true(str(_last(s, Proto.S_ERROR).text).contains("market deliveries"))
	tw.gs.market.doc["mail"].erase("ana bela")
	assert_true(tw.gs.persistence.character_exists("Ana Bela"), "blocked every time")
	# a plain member leaves the guild with it; invites to it go too
	_delete(s, "Ana Bela")
	assert_false(tw.gs.persistence.character_exists("Ana Bela"))
	assert_true(tw.gs.guilds.guild_of("Ana Bela").is_empty(), "out of the guild")
	assert_false(tw.gs.guilds.doc["guilds"]["1"]["members"].has("ana bela"))
	_delete(s, "Ana Duna")
	assert_false(tw.gs.guilds.doc["guilds"]["1"]["invites"].has("ana duna"), "its invites are gone")

func test_wrong_passwords_lock_like_a_login() -> void:
	var s := _account()
	for i in tw.gs.cfg.max_login_failures:
		_delete(s, "Ana Bela", "wrong-pass%d" % i)
	assert_false(tw.gs.sessions.has(s) and tw.gs.sessions[s].account == "ana" and _last(s, Proto.S_CHAR_LIST).has("deleted"), "never deleted")
	assert_true(tw.gs.persistence.character_exists("Ana Bela"))

func test_gm_restores_within_the_window() -> void:
	var s := _account()
	_delete(s, "Ana Bela")
	assert_true(tw.gs.deletion.restore("Nobody").contains("No deleted character"))
	var r := tw.gs.deletion.restore("Ana Bela")
	assert_true(r.contains("is back on the account ana"), r)
	assert_true(tw.gs.persistence.character_exists("Ana Bela"))
	assert_true("Ana Bela" in tw.gs.persistence.load_account("ana")["characters"])
	assert_true("Ana Bela" in _names(s), "the open character list knows it")
	assert_eq(tw.gs.deletion.archived("Ana Bela"), null, "no longer archived")
	assert_false(tw.gs.deletion.name_held("Ana Bela"))
