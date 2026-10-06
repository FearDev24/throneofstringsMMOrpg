extends TestCase
## Guilds (docs/GUILDS.md, D-066): founding (name, level, gold), invitations, ranks and what
## each may do, leaving, kicking, passing the lead, disbanding, the chat, the name shown to
## others, and saving.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _p(name: String, level := 20) -> ServerPlayer:
	var p := tw.spawn_player(name, "warrior", "town", Vector2i(-1, -1), level)
	p.gold = 20000
	return p

func _g(p: ServerPlayer, op: String, extra := {}) -> void:
	var m := {"t": Proto.C_GUILD, "op": op}
	m.merge(extra)
	tw.send(p, m)

func _gid(p: ServerPlayer) -> String:
	return str(tw.gs.guilds.guild_of(p.name).get("id", ""))

func test_founding_rules() -> void:
	var low := _p("Squire", 5)
	_g(low, "create", {"name": "Low Ones"})
	assert_eq(_gid(low), "", "level too low")
	var a := _p("Founder")
	_g(a, "create", {"name": "x"})
	_g(a, "create", {"name": "Bad_Name!"})
	assert_eq(_gid(a), "", "bad names refused")
	var g0 := a.gold
	_g(a, "create", {"name": "Silver Threads"})
	assert_ne(_gid(a), "", "founded")
	assert_eq(g0 - a.gold, GuildService.CREATE_GOLD, "paid")
	assert_eq(tw.gs.guilds.rank_of(tw.gs.guilds.guild_of(a.name), a.name), "leader")
	assert_eq(str(a.net_state()["gld"]), "Silver Threads", "others see the guild")
	var b := _p("Copycat")
	_g(b, "create", {"name": "silver threads"})
	assert_eq(_gid(b), "", "the name is taken (any case)")

func test_invite_join_ranks_and_kick() -> void:
	var lead := _p("Lead")
	_g(lead, "create", {"name": "Night Watch"})
	var gid := _gid(lead)
	var b := _p("Bram")
	var c := _p("Cora")
	_g(b, "accept", {"gid": gid})
	assert_eq(_gid(b), "", "no invitation, no joining")
	_g(lead, "invite", {"target": "Bram"})
	_g(b, "accept", {"gid": gid})
	assert_eq(_gid(b), gid, "joined")
	_g(b, "invite", {"target": "Cora"})
	assert_eq(_gid(c), "", "a member cannot invite")
	_g(lead, "promote", {"target": "Bram"})
	assert_eq(tw.gs.guilds.rank_of(tw.gs.guilds.guild_of("Bram"), "Bram"), "vice")
	_g(b, "invite", {"target": "Cora"})
	_g(c, "decline", {"gid": gid})
	assert_eq(_gid(c), "", "declined")
	_g(b, "invite", {"target": "Cora"})
	_g(c, "accept", {"gid": gid})
	assert_eq(_gid(c), gid)
	_g(c, "kick", {"target": "Bram"})
	assert_eq(_gid(b), gid, "a member cannot kick")
	_g(b, "kick", {"target": "Lead"})
	assert_eq(_gid(lead), gid, "a vice cannot kick the leader")
	_g(b, "kick", {"target": "Cora"})
	assert_eq(_gid(c), "", "a vice kicks a member")
	assert_eq(str(c.net_state()["gld"]), "", "the name is gone")

func test_leader_passes_and_disbands() -> void:
	var lead := _p("Boss")
	_g(lead, "create", {"name": "Iron Pact"})
	var gid := _gid(lead)
	var b := _p("Heir")
	_g(lead, "invite", {"target": "Heir"})
	_g(b, "accept", {"gid": gid})
	_g(lead, "leave")
	assert_eq(_gid(lead), gid, "the leader cannot just leave")
	_g(lead, "pass", {"target": "Heir"})
	assert_eq(tw.gs.guilds.rank_of(tw.gs.guilds.guild_of("Heir"), "Heir"), "leader")
	_g(lead, "leave")
	assert_eq(_gid(lead), "", "as vice, leaving works")
	_g(b, "disband")
	assert_eq(_gid(b), "", "disbanded")
	assert_false(tw.gs.guilds.doc["guilds"].has(gid))

func test_chat_motd_and_saving() -> void:
	var lead := _p("Talker")
	_g(lead, "create", {"name": "Loud Ones"})
	var b := _p("Listener")
	var out := _p("Outsider")
	_g(lead, "invite", {"target": "Listener"})
	_g(b, "accept", {"gid": _gid(lead)})
	tw.clear_msgs()
	tw.gs.chat.say(tw.gs.sessions[lead.session_id], "guild", "hello guild")
	var got = tw.last(b, Proto.S_MSG)
	assert_eq(str(got["ch"]), "guild")
	assert_eq(str(got["text"]), "hello guild")
	assert_eq(tw.last(out, Proto.S_MSG), null, "outsiders hear nothing")
	_g(lead, "motd", {"text": "Hunt at dusk"})
	assert_eq(str(tw.gs.guilds.guild_of("Talker")["motd"]), "Hunt at dusk")
	var gid := _gid(lead)
	tw.gs.guilds.doc = {}
	tw.gs.guilds.reload()
	assert_eq(_gid(b), gid, "the guilds come back from the saved document")
