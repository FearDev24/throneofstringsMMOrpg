extends TestCase
## Player tickets (docs/TICKETS.md): stored per account, checked kinds and length, a minute
## between tickets, a daily cap, the player's own list sent back.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _ticket(p: ServerPlayer, kind: String, text: String) -> void:
	tw.send(p, {"t": Proto.C_TICKET_SEND, "kind": kind, "text": text})

func _saved(p: ServerPlayer) -> Array:
	var d = tw.gs.persistence.backend.load_doc("tickets", PersistenceService.key(p.account))
	return d["list"] if d is Dictionary else []

func _last_notice(p: ServerPlayer) -> String:
	var n = tw.last(p, Proto.S_NOTICE)
	return str(n["text"]) if n != null else ""

func test_a_ticket_is_saved_with_where_it_was_written() -> void:
	var p := tw.spawn_player("Idea", "warrior", "town", Vector2i(-1, -1), 12)
	_ticket(p, "suggestion", "  Please add fishing\u0007 to the lake.\n\n\n\nThanks!  ")
	var list := _saved(p)
	assert_eq(list.size(), 1, "saved")
	var t: Dictionary = list[0]
	assert_eq(t["kind"], "suggestion")
	assert_eq(t["text"], "Please add fishing to the lake.\n\nThanks!", "control characters and extra blank lines removed")
	assert_eq(t["character"], "Idea")
	assert_eq(int(t["level"]), 12)
	assert_eq(t["map"], "town")
	assert_eq(t["status"], "new")
	var s = tw.last(p, Proto.S_TICKET)
	assert_true(s != null, "own list sent back")
	assert_eq(s["mine"].size(), 1)
	assert_eq(s["mine"][0]["text"], t["text"])
	assert_false(s["mine"][0].has("account"), "the list does not repeat account data")

func test_bad_tickets_are_refused() -> void:
	var p := tw.spawn_player("Picky")
	_ticket(p, "praise", "This kind does not exist at all.")
	assert_eq(_saved(p).size(), 0, "unknown kind")
	_ticket(p, "bug", "short")
	assert_eq(_saved(p).size(), 0, "too short")
	assert_true(_last_notice(p).begins_with("Write at least"))
	_ticket(p, "bug", "x".repeat(5000))
	assert_eq(_saved(p).size(), 1, "long text accepted but cut")
	assert_eq(str(_saved(p)[0]["text"]).length(), TicketService.MAX_LEN)

func test_a_minute_between_tickets_and_a_daily_cap() -> void:
	var p := tw.spawn_player("Chatty")
	_ticket(p, "complaint", "The first complaint about something.")
	_ticket(p, "complaint", "A second one right away is refused.")
	assert_eq(_saved(p).size(), 1, "cooldown")
	assert_true(_last_notice(p).begins_with("Wait a minute"))
	for i in TicketService.PER_DAY:
		tw.gs.unix_offset += TicketService.COOLDOWN_S + 1
		_ticket(p, "suggestion", "Idea number %d for the game." % i)
	assert_eq(_saved(p).size(), TicketService.PER_DAY, "daily cap")
	assert_true(_last_notice(p).begins_with("You already sent"))
	tw.gs.unix_offset += 86400
	_ticket(p, "suggestion", "A new day, a new idea for the game.")
	assert_eq(_saved(p).size(), TicketService.PER_DAY + 1, "next day works again")

func test_tickets_belong_to_the_account() -> void:
	var a := tw.spawn_player("Alpha")
	var b := tw.spawn_player("Beta")
	_ticket(a, "bug", "The door in town does not open.")
	assert_eq(_saved(a).size(), 1)
	assert_eq(_saved(b).size(), 0, "another account sees nothing")
	tw.send(b, {"t": Proto.C_TICKET_GET})
	assert_eq(tw.last(b, Proto.S_TICKET)["mine"].size(), 0)

# ---- resolved status (tools/resolve_tickets.ps1 -> control/tickets.json -> TicketService.resolve)
func test_resolving_a_ticket_tells_the_player_online_with_the_reply() -> void:
	var p := tw.spawn_player("Asker")
	_ticket(p, "suggestion", "Keep the item card open while I read it.")
	var id := str(_saved(p)[0]["id"])
	tw.clear_msgs()
	assert_true(tw.gs.tickets.resolve(p.account, id, "  Corrigido na versão 15.\u0007  "), "resolved")
	var t: Dictionary = _saved(p)[0]
	assert_eq(t["status"], "resolved")
	assert_eq(t["note"], "Corrigido na versão 15.", "the reply is cleaned like ticket text")
	assert_true(int(t["resolved_at"]) > 0)
	assert_true(bool(t["told"]), "an online player is told at once")
	assert_true(_last_notice(p).begins_with("Your ticket was resolved"))
	var s = tw.last(p, Proto.S_TICKET)
	assert_true(s != null, "the list is sent again")
	assert_eq(s["mine"][0]["status"], "resolved")
	assert_eq(s["mine"][0]["note"], "Corrigido na versão 15.")

func test_a_player_away_is_told_once_at_the_next_login() -> void:
	var p := tw.spawn_player("Away")
	_ticket(p, "bug", "The door in the sewers does not open.")
	tw.gs.unix_offset += TicketService.COOLDOWN_S + 1
	_ticket(p, "complaint", "Too many rats near the gate, honestly.")
	var ids := _saved(p).map(func(t): return str(t["id"]))
	var account := p.account
	tw.gs.world.remove_player(p)                 # logged out
	assert_true(tw.gs.tickets.resolve(account, ids[0], "Porta corrigida."))
	assert_true(tw.gs.tickets.resolve(account, ids[1]))
	var back := tw.spawn_player("Away")          # the same account comes back
	tw.clear_msgs()
	tw.gs.tickets.tell_resolved(back)            # what entering the world does
	assert_eq(_last_notice(back), "2 of your tickets were resolved! Thank you. See the replies in Ideas & Tickets.")
	tw.clear_msgs()
	tw.gs.tickets.tell_resolved(back)
	assert_eq(_last_notice(back), "", "told only once")

func test_reopen_and_bad_requests() -> void:
	var p := tw.spawn_player("Again")
	_ticket(p, "suggestion", "A mount that swims across the lake.")
	var id := str(_saved(p)[0]["id"])
	assert_true(tw.gs.tickets.resolve(p.account, id, "Feito."))
	assert_true(tw.gs.tickets.resolve(p.account, id, "", "new"), "reopened")
	assert_eq(_saved(p)[0]["status"], "new")
	assert_eq(int(_saved(p)[0]["resolved_at"]), 0)
	assert_false(tw.gs.tickets.resolve(p.account, "123-abcd"), "unknown id")
	assert_false(tw.gs.tickets.resolve("nobody_here", id), "unknown account")
	assert_false(tw.gs.tickets.resolve(p.account, id, "", "deleted"), "unknown status")
	assert_true(tw.gs.tickets.resolve(p.account, id, "x".repeat(900)))
	assert_eq(str(_saved(p)[0]["note"]).length(), TicketService.NOTE_MAX, "the reply is capped")
