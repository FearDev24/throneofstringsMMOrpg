extends TestCase
## Private messages and the ignore list (lot L3, docs/tibia_reference): "@Name message" reaches
## only that character; an account ignore list mutes private and local chat. Server-decided.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _say(p: ServerPlayer, text: String) -> void:
	tw.gs.now_ms += 1000                     # past the chat rate limit
	tw.send(p, {"t": Proto.C_CHAT, "ch": "local", "text": text})

func _lines(p: ServerPlayer, ch: String) -> Array:
	return tw.msgs(p, Proto.S_MSG).filter(func(m): return str(m["ch"]) == ch)

func test_a_private_message_reaches_only_its_target() -> void:
	var a := tw.spawn_player("Arin", "warrior", "town", Vector2i(30, 30))
	var b := tw.spawn_player("Bela", "warrior", "town", Vector2i(31, 30))
	var c := tw.spawn_player("Caio", "warrior", "town", Vector2i(32, 30))
	tw.clear_msgs()
	_say(a, "@bela meet me at the depot")
	assert_eq(_lines(b, "pm").size(), 1, "the target gets it")
	assert_eq(_lines(b, "pm")[0]["from"], "Arin")
	assert_eq(_lines(b, "pm")[0]["text"], "meet me at the depot")
	assert_eq(_lines(a, "pm")[0]["from"], "-> Bela", "the sender sees the echo")
	assert_eq(_lines(c, "pm").size() + _lines(c, "local").size(), 0, "nobody else hears it")

func test_ignore_blocks_private_and_local_without_telling_the_sender() -> void:
	var a := tw.spawn_player("Arin", "warrior", "town", Vector2i(30, 30))
	var b := tw.spawn_player("Bela", "warrior", "town", Vector2i(31, 30))
	tw.send(b, {"t": Proto.C_FRIENDS, "op": "ignore", "name": "arin"})
	var f = tw.last(b, Proto.S_FRIENDS)
	assert_true(f != null and f["ignore"] == ["Arin"], "kept with the right spelling")
	tw.clear_msgs()
	_say(a, "@Bela hello?")
	assert_eq(_lines(b, "pm").size(), 0, "ignored: not delivered")
	assert_eq(_lines(a, "pm").size(), 1, "the sender gets the same echo")
	_say(a, "anyone here?")
	assert_eq(_lines(b, "local").size(), 0, "local chat from an ignored player is not heard")
	tw.send(b, {"t": Proto.C_FRIENDS, "op": "unignore", "name": "Arin"})
	tw.clear_msgs()
	_say(a, "@Bela hello again")
	assert_eq(_lines(b, "pm").size(), 1, "heard again after unignore")

func test_bad_targets_and_the_rate_limit() -> void:
	var a := tw.spawn_player("Arin", "warrior", "town", Vector2i(30, 30))
	var b := tw.spawn_player("Bela", "warrior", "town", Vector2i(31, 30))
	tw.clear_msgs()
	_say(a, "@Nobody hi")
	assert_eq(str(tw.last(a, Proto.S_NOTICE)["text"]), "Nobody is not online.")
	_say(a, "@Arin talking to myself")
	assert_eq(str(tw.last(a, Proto.S_NOTICE)["text"]), "You cannot write to yourself.")
	tw.send(a, {"t": Proto.C_FRIENDS, "op": "ignore", "name": "Arin"})
	assert_eq(str(tw.last(a, Proto.S_NOTICE)["text"]), "You cannot ignore yourself.")
	tw.clear_msgs()
	for i in ChatService.PM_PER_MINUTE + 3:
		_say(a, "@Bela message %d" % i)
	assert_eq(_lines(b, "pm").size(), ChatService.PM_PER_MINUTE, "at most PM_PER_MINUTE in a minute")
	assert_eq(str(tw.last(a, Proto.S_NOTICE)["text"]), "You are sending private messages too fast.")
	tw.gs.now_ms += 61000
	tw.clear_msgs()
	_say(a, "@Bela after a minute")
	assert_eq(_lines(b, "pm").size(), 1, "allowed again a minute later")
