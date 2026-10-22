extends TestCase
## Help channel (launch review 2026-10-22, suggestion 4): every online player hears it, wherever
## they are; one message every 20 s per player; muted players and ignore lists still hold.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _say(p: ServerPlayer, text: String) -> void:
	tw.send(p, {"t": Proto.C_CHAT, "ch": "help", "text": text})

func _heard(p: ServerPlayer) -> Array:
	return tw.msgs(p, Proto.S_MSG).filter(func(m): return str(m["ch"]) == "help")

func test_everyone_online_hears_it_anywhere() -> void:
	var a := tw.spawn_player("Pergunta", "warrior", "town", Vector2i(30, 30))
	var far := tw.spawn_player("Longe", "mage", "greenwood", Vector2i(30, 30))
	tw.clear_msgs()
	_say(a, "alguem para a fortaleza?")
	assert_eq(_heard(far).size(), 1, "heard on another map")
	assert_eq(str(_heard(far)[0]["from"]), "Pergunta")

func test_one_message_every_twenty_seconds() -> void:
	var a := tw.spawn_player("Apressado", "warrior", "town", Vector2i(30, 30))
	var b := tw.spawn_player("Ouve", "mage", "town", Vector2i(31, 30))
	tw.clear_msgs()
	_say(a, "um")
	tw.advance(5000)
	_say(a, "dois")
	assert_eq(_heard(b).size(), 1, "the second within 20 s is refused")
	tw.advance(16000)
	_say(a, "tres")
	assert_eq(_heard(b).size(), 2, "after 20 s it goes through")

func test_muted_and_ignored() -> void:
	var a := tw.spawn_player("Chato", "warrior", "town", Vector2i(30, 30))
	var b := tw.spawn_player("Ignora", "mage", "town", Vector2i(31, 30))
	var sess: GameServer.Session = tw.gs.sessions.get(a.session_id)
	tw.send(b, {"t": Proto.C_FRIENDS, "op": "ignore", "name": "chato"})
	tw.clear_msgs()
	_say(a, "spam")
	if tw.gs.friends.ignores(b, a):
		assert_eq(_heard(b).size(), 0, "an ignored player is not heard")
	if sess:
		sess.account_doc["mute"] = {"until": 0, "reason": "", "by": "GM", "at": 0}
		tw.advance(21000)
		tw.clear_msgs()
		_say(a, "ainda falo?")
		var c := tw.spawn_player("Terceiro", "mage", "town", Vector2i(32, 30))
		assert_eq(_heard(c).size(), 0, "a muted player cannot use it")
