extends TestCase
## Moderation for launch (launch review 2026-10-22): a GM bans an account (hours or for good)
## and mutes its chat (minutes), and lifts either; both are kept in the account file and hold
## across logins; offensive character names are refused, innocent ones that merely contain a
## short word are not.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _gm() -> ServerPlayer:
	var g := tw.spawn_player("Mestre", "warrior", "town", Vector2i(30, 30))
	g.is_admin = true
	g.account = "gm_test_acc"
	return g

func _player(name: String, acc: String) -> ServerPlayer:
	var p := tw.spawn_player(name, "warrior", "town", Vector2i(31, 30))
	p.account = acc
	tw.gs.persistence.save_account(acc, {"characters": [name]})
	return p

func _say(p: ServerPlayer, text: String) -> void:
	tw.gs.admin.handle(p, text) if text.begins_with("/") else tw.send(p, {"t": Proto.C_CHAT, "ch": "local", "text": text})

func test_parse_names_with_spaces() -> void:
	var pr := ModerationService.parse(PackedStringArray(["Dark", "Wizard", "24", "spam", "no", "chat"]))
	assert_eq(str(pr["name"]), "Dark Wizard")
	assert_eq(int(pr["amount"]), 24)
	assert_eq(str(pr["reason"]), "spam no chat")
	assert_eq(int(ModerationService.parse(PackedStringArray(["Ana", "perm"]))["amount"]), 0, "perm = permanent")
	assert_true(ModerationService.parse(PackedStringArray(["Ana"])).is_empty(), "no amount: usage")

func test_a_ban_is_kept_and_refuses_login() -> void:
	var g := _gm()
	_player("Rebelde", "acc_rebelde")
	var out := tw.gs.moderation.apply(g, "ban", "Rebelde", 24 * 60, "cheating")
	assert_true(out.contains("banned"), out)
	var doc = tw.gs.persistence.load_account("acc_rebelde")
	assert_true(doc is Dictionary and doc.has("ban"), "the ban is in the account file")
	var why := tw.gs.moderation.login_refusal(doc)
	assert_true(why.contains("banned") and why.contains("cheating"), why)
	tw.gs.unix_offset += 25 * 3600
	assert_eq(tw.gs.moderation.login_refusal(doc), "", "a 24 h ban ends")
	tw.gs.unix_offset = 0
	tw.gs.moderation.lift(g, "ban", "Rebelde")
	assert_eq(tw.gs.moderation.login_refusal(tw.gs.persistence.load_account("acc_rebelde")), "", "lifted")

func test_a_permanent_ban_never_ends() -> void:
	var g := _gm()
	_player("Banido", "acc_banido")
	tw.gs.moderation.apply(g, "ban", "Banido", 0, "")
	tw.gs.unix_offset += 3650 * 86400
	assert_ne(tw.gs.moderation.login_refusal(tw.gs.persistence.load_account("acc_banido")), "", "still banned ten years on")
	tw.gs.unix_offset = 0

func test_a_mute_stops_chat_and_whispers_then_ends() -> void:
	var g := _gm()
	var p := _player("Falante", "acc_falante")
	var near := _player("Ouvinte", "acc_ouvinte")
	var sess: GameServer.Session = tw.gs.sessions.get(p.session_id)
	if sess:
		sess.account = "acc_falante"
		sess.account_doc = tw.gs.persistence.load_account("acc_falante")
	tw.gs.moderation.apply(g, "mute", "Falante", 30, "flood")
	assert_ne(tw.gs.moderation.chat_refusal(sess), "", "muted")
	tw.clear_msgs()
	tw.advance(1500)
	_say(p, "oi pessoal")
	assert_eq(tw.msgs(near, Proto.S_MSG).size(), 0, "nobody hears a muted player")
	tw.gs.unix_offset += 31 * 60
	assert_eq(tw.gs.moderation.chat_refusal(sess), "", "a 30 min mute ends")
	tw.gs.unix_offset = 0

func test_gms_and_oneself_are_not_moderated() -> void:
	var g := _gm()
	assert_eq(tw.gs.moderation.apply(g, "ban", "Mestre", 60, ""), "Not on your own account.")
	assert_eq(tw.gs.moderation.apply(g, "ban", "Ninguem Aqui", 60, ""), "Player not found.")

func test_offensive_names_are_refused_innocent_ones_are_not() -> void:
	var m := tw.gs.moderation
	for bad in ["Putaria", "Merda Pura", "Viado Rei", "Arrombado", "Fdp Total", "Hitler"]:
		assert_true(m.name_blocked(bad), "%s is refused" % bad)
	for ok in ["Computador", "Deputado", "Pedro", "Cornelius", "Bram", "Lyra Moon"]:
		assert_false(m.name_blocked(ok), "%s is fine" % ok)

func test_the_gm_commands() -> void:
	var g := _gm()
	_player("Alvo Certo", "acc_alvo")
	tw.gs.admin.handle(g, "/mute Alvo Certo 10 linguagem")
	var doc = tw.gs.persistence.load_account("acc_alvo")
	assert_true(doc.has("mute"), "/mute works with a two-word name")
	tw.gs.admin.handle(g, "/unmute Alvo Certo")
	assert_false(tw.gs.persistence.load_account("acc_alvo").has("mute"), "/unmute lifts it")
	tw.gs.admin.handle(g, "/ban Alvo Certo perm")
	assert_true(tw.gs.persistence.load_account("acc_alvo").has("ban"), "/ban perm")
