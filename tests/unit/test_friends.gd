extends TestCase
## Friends list (FriendService, docs/FRIENDS.md) and throwing items away (InventoryService.discard),
## both asked for in players' tickets.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _player(name: String, voc := "mage") -> ServerPlayer:
	var p := tw.spawn_player(name, voc)
	# test-world sessions have no account document: give them one, as a login does
	var s: GameServer.Session = tw.gs.sessions[p.session_id]
	s.account = p.account
	s.account_doc = {"name": p.account, "characters": [p.name]}
	tw.gs.persistence.save_character(p.name, p.to_record())
	return p

func _list(p: ServerPlayer) -> Array:
	var m = tw.last(p, Proto.S_FRIENDS)
	return m["list"] if m != null else []

func test_add_validate_and_remove() -> void:
	var a := _player("Aldric")
	var b := _player("Brina", "archer")
	tw.send(a, {"t": Proto.C_FRIENDS, "op": "add", "name": "nobody here"})
	assert_eq(tw.gs.friends.names(a).size(), 0, "an unknown name is refused")
	tw.send(a, {"t": Proto.C_FRIENDS, "op": "add", "name": "Aldric"})
	assert_eq(tw.gs.friends.names(a).size(), 0, "not yourself")
	tw.send(a, {"t": Proto.C_FRIENDS, "op": "add", "name": "brina"})
	assert_eq(tw.gs.friends.names(a), ["Brina"], "the character's own spelling")
	tw.send(a, {"t": Proto.C_FRIENDS, "op": "add", "name": "Brina"})
	assert_eq(tw.gs.friends.names(a).size(), 1, "no duplicates")
	var l := _list(a)
	assert_eq(l.size(), 1)
	assert_true(bool(l[0]["online"]), "Brina is online")
	assert_eq(str(l[0]["voc"]), "archer")
	assert_false(l[0].has("map"), "where a friend is stays private")
	var saved = tw.gs.persistence.load_account(a.account)
	assert_eq(saved["friends"], ["Brina"], "kept with the account")
	tw.send(a, {"t": Proto.C_FRIENDS, "op": "remove", "name": "BRINA"})
	assert_eq(tw.gs.friends.names(a).size(), 0, "removed")
	assert_true(b != null)

func test_friends_are_told_when_you_come_and_go() -> void:
	var a := _player("Corin")
	var b := _player("Dela")
	tw.send(a, {"t": Proto.C_FRIENDS, "op": "add", "name": "Dela"})
	tw.gs.player_sessions.logout(b, "logout")
	var l := _list(a)
	assert_false(bool(l[0]["online"]), "Dela went offline")
	assert_eq(int(l[0]["level"]), b.level, "the saved level while offline")
	var told := false
	for m in tw.sent.get(a.session_id, []):
		if m["t"] == Proto.S_NOTICE and str(m.get("text", "")).contains("Dela went offline"):
			told = true
	assert_true(told, "a notice says so")

func test_discard_destroys_part_or_all_of_a_stack() -> void:
	var p := _player("Hoarder", "warrior")
	p.inventory.clear()
	tw.gs.inventory.add_item(p, "health_potion", 5)
	tw.send(p, {"t": Proto.C_INV_DISCARD, "inv": 0, "count": 2})
	assert_eq(tw.gs.inventory.count_item(p, "health_potion"), 3, "two thrown away")
	tw.send(p, {"t": Proto.C_INV_DISCARD, "inv": 0, "count": 0})
	assert_eq(tw.gs.inventory.count_item(p, "health_potion"), 0, "the rest of the stack")
	tw.send(p, {"t": Proto.C_INV_DISCARD, "inv": 7, "count": 1})
	assert_eq(p.inventory.size(), 0, "a slot that does not exist changes nothing")
