extends TestCase
## D-113: a name change for Spools on the character list: the price, the checks, everything that
## names the character follows (guild, market history, friends and ignore lists, GM grant), the
## old name held for its account and the wait between changes.

var tw: TestWorld
var sid := 800

func before_each() -> void:
	tw = TestWorld.make()

func _session() -> int:
	sid += 1
	tw.gs.on_connect(sid, "10.1.0.%d" % (sid % 200))
	tw.gs.handle_message(sid, {"t": Proto.C_HELLO, "v": Proto.VERSION})
	return sid

func _last(s: int, t: String):
	var out = null
	for m in tw.sent.get(s, []):
		if m["t"] == t: out = m
	return out

func _account(acc: String, chars: Array, spools := 0) -> int:
	var s := _session()
	tw.gs.handle_message(s, {"t": Proto.C_REGISTER, "account": acc, "password": "secret123"})
	tw.gs.handle_message(s, {"t": Proto.C_LOGIN, "account": acc, "password": "secret123"})
	for n in chars:
		tw.gs.handle_message(s, {"t": Proto.C_CREATE_CHAR, "name": n, "vocation": "mage"})
	tw.gs.sessions[s].account_doc["spools"] = spools
	tw.gs.persistence.save_account(acc, tw.gs.sessions[s].account_doc)
	return s

func _rename(s: int, from: String, to: String) -> void:
	tw.gs.handle_message(s, {"t": Proto.C_RENAME_CHAR, "name": from, "new_name": to})

func _err(s: int) -> String:
	var e = _last(s, Proto.S_ERROR)
	return str(e.text) if e != null else ""

func test_costs_spools_and_renames() -> void:
	var price := tw.gs.renames.price()
	var s := _account("ana", ["Velho Nome"], price - 1)
	_rename(s, "Velho Nome", "novo nome")
	assert_true(_err(s).contains("costs %d Spools" % price), _err(s))
	assert_true(tw.gs.persistence.character_exists("Velho Nome"), "not without the Spools")
	tw.gs.sessions[s].account_doc["spools"] = price + 10
	_rename(s, "Velho Nome", "novo nome")
	var list = _last(s, Proto.S_CHAR_LIST)
	assert_eq(str(list.renamed.to), "Novo Nome", "capitalized like a new character")
	assert_eq(int(list.spools), 10)
	assert_false(tw.gs.persistence.character_exists("Velho Nome"))
	var rec = tw.gs.persistence.load_character("Novo Nome")
	assert_eq(str(rec.name), "Novo Nome")
	assert_eq(str(rec.old_names[0].name), "Velho Nome", "the old names are kept")
	var acc = tw.gs.persistence.load_account("ana")
	assert_eq(acc.characters, ["Novo Nome"])
	assert_eq(int(acc.spools), 10, "paid once, saved")
	tw.gs.handle_message(s, {"t": Proto.C_ENTER, "name": "Novo Nome"})
	assert_true(tw.gs.sessions[s].player != null and tw.gs.sessions[s].player.name == "Novo Nome", "plays under the new name")

func test_name_rules_and_taken_names() -> void:
	var s := _account("ana", ["Velho Nome"], 5000)
	_account("bruno", ["Ocupado"])
	_rename(s, "Velho Nome", "x")
	assert_eq(str(_last(s, Proto.S_ERROR).code), "bad_name")
	_rename(s, "Velho Nome", "Ocupado")
	assert_eq(str(_last(s, Proto.S_ERROR).code), "name_taken")
	_rename(s, "Velho Nome", "velho nome")
	assert_true(_err(s).contains("already its name"))
	_rename(s, "Ocupado", "Outro Nome")
	assert_eq(str(_last(s, Proto.S_ERROR).code), "not_yours")
	assert_eq(int(tw.gs.persistence.load_account("ana").spools), 5000, "nothing paid")

func test_old_name_held_for_its_account_and_the_wait() -> void:
	var s := _account("ana", ["Velho Nome"], 5000)
	_rename(s, "Velho Nome", "Novo Nome")
	var b := _account("bruno", [])
	tw.gs.handle_message(b, {"t": Proto.C_CREATE_CHAR, "name": "Velho Nome", "vocation": "mage"})
	assert_eq(str(_last(b, Proto.S_ERROR).code), "name_taken", "held from others")
	_rename(s, "Novo Nome", "Terceiro")
	assert_true(_err(s).contains("renamed recently"), "one change every 30 days")
	tw.gs.unix_offset += 30 * 86400 + 1
	tw.gs.handle_message(s, {"t": Proto.C_LOGIN, "account": "ana", "password": "secret123"})
	_rename(s, "Novo Nome", "Velho Nome")
	assert_eq(str(_last(s, Proto.S_CHAR_LIST).renamed.to), "Velho Nome", "its account takes it back")

func test_not_in_game_or_with_market_business() -> void:
	var s := _account("ana", ["Velho Nome"], 5000)
	tw.gs.market.doc["offers"]["7"] = {"id": 7, "owner": "Velho Nome"}
	_rename(s, "Velho Nome", "Novo Nome")
	assert_true(_err(s).contains("offers on the market"))
	tw.gs.market.doc["offers"].erase("7")
	tw.gs.market.doc["mail"]["velho nome"] = {"name": "Velho Nome", "gold": 5, "items": []}
	_rename(s, "Velho Nome", "Novo Nome")
	assert_true(_err(s).contains("market deliveries"))
	tw.gs.market.doc["mail"].erase("velho nome")
	tw.gs.handle_message(s, {"t": Proto.C_ENTER, "name": "Velho Nome"})
	_rename(s, "Velho Nome", "Novo Nome")
	assert_true(tw.gs.persistence.character_exists("Velho Nome"), "not from inside the game")

func test_everything_that_names_it_follows() -> void:
	var s := _account("ana", ["Velho Nome"], 5000)
	var b := _account("bruno", ["Amigo"])
	var c := _account("carla", ["Chata"])
	# bruno lists it as a friend (and plays now); carla ignores it (offline)
	tw.gs.sessions[b].account_doc["friends"] = ["velho nome", "Outro"]
	tw.gs.persistence.save_account("bruno", tw.gs.sessions[b].account_doc)
	tw.gs.handle_message(b, {"t": Proto.C_ENTER, "name": "Amigo"})
	var cd = tw.gs.persistence.load_account("carla")
	cd["ignore"] = ["Velho Nome"]
	tw.gs.persistence.save_account("carla", cd)
	tw.gs.handle_message(c, {"t": Proto.C_LOGOUT})
	tw.gs.sessions.erase(c)
	# its guild, an invite it sent, its market history, a GM grant
	tw.gs.guilds.doc["guilds"]["1"] = {"name": "Fios", "members": {"velho nome": {"name": "Velho Nome", "rank": "leader"}},
		"invites": {"amigo": {"name": "Amigo", "by": "Velho Nome", "at": 0}}}
	tw.gs.guilds.save()
	tw.gs.guilds.reload()
	tw.gs.market.doc["personal"]["velho nome"] = [[0, "Sold 1x Wolf Pelt"]]
	tw.gs.security.grants()["velho nome"] = {"name": "Velho Nome", "account": "ana", "until": tw.gs.unix_time() + 3600}
	_rename(s, "Velho Nome", "Novo Nome")
	assert_eq(_err(s), "", "renamed")
	var g: Dictionary = tw.gs.guilds.guild_of("Novo Nome")
	assert_eq(str(g.get("name", "")), "Fios", "still in its guild")
	assert_eq(tw.gs.guilds.rank_of(g, "Novo Nome"), "leader", "with its rank")
	assert_true(tw.gs.guilds.guild_of("Velho Nome").is_empty())
	assert_eq(str(g.invites.amigo.by), "Novo Nome")
	assert_true(tw.gs.market.doc["personal"].has("novo nome"), "its market history")
	assert_eq(tw.gs.sessions[b].account_doc.friends, ["Novo Nome", "Outro"], "a friend's live list")
	assert_eq(tw.gs.persistence.load_account("bruno").friends, ["Novo Nome", "Outro"], "saved")
	assert_eq(tw.gs.persistence.load_account("carla").ignore, ["Novo Nome"], "an ignore holds")
	assert_true(tw.gs.security.grants().has("novo nome") and not tw.gs.security.grants().has("velho nome"), "the GM grant follows")
