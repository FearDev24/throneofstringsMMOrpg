extends TestCase
## D-117: the group board. Post a listing, others ask to join, the poster accepts and the asker
## is in the party; what is refused; listings that go away.

var tw: TestWorld
var _max := 0

func before_each() -> void:
	tw = TestWorld.make()
	_max = tw.gs.data.party.max_members

func after_each() -> void:
	tw.gs.data.party.max_members = _max          # shared game data: put it back

func _lfg(p: ServerPlayer, m: Dictionary) -> void:
	m["t"] = Proto.C_LFG
	tw.send(p, m)

func _board(p: ServerPlayer) -> Dictionary:
	_lfg(p, {"op": "get"})
	return tw.last(p, Proto.S_LFG)

func test_post_ask_accept_joins_the_party() -> void:
	var a := tw.spawn_player("Ana", "warrior", "town", Vector2i(-1, -1), 30)
	var b := tw.spawn_player("Beto", "cleric", "town", Vector2i(-1, -1), 28)
	_lfg(a, {"op": "post", "goal": "boss:orc_chief", "note": "  Chefe orc, preciso de cura\u0007  "})
	var board := _board(b)
	assert_eq(board.listings.size(), 1)
	assert_eq(str(board.listings[0].name), "Ana")
	assert_eq(str(board.listings[0].goal), "boss:orc_chief")
	assert_eq(str(board.listings[0].note), "Chefe orc, preciso de cura", "control characters and spaces cleaned")
	assert_true(board.goals.any(func(g): return str(g.id) == "boss:orc_chief"))
	_lfg(b, {"op": "ask", "name": "ana"})
	var ask = tw.last(a, Proto.S_LFG_ASK)
	assert_eq(str(ask.name), "Beto")
	assert_eq(_board(a).asks.size(), 1, "the poster sees the request")
	_lfg(a, {"op": "answer", "name": "Beto", "yes": true})
	assert_true(tw.gs.party.same_party(a, b), "Beto joined Ana's party")
	assert_eq(int(_board(b).listings[0].members), 2)

func test_declined_or_expired_requests_do_nothing() -> void:
	var a := tw.spawn_player("Ana", "warrior")
	var b := tw.spawn_player("Beto", "mage")
	_lfg(a, {"op": "post", "goal": "hunt", "note": ""})
	_lfg(b, {"op": "ask", "name": "Ana"})
	_lfg(a, {"op": "answer", "name": "Beto", "yes": false})
	assert_false(tw.gs.party.same_party(a, b))
	_lfg(a, {"op": "answer", "name": "Beto", "yes": true})
	assert_false(tw.gs.party.same_party(a, b), "a request is answered once")
	tw.advance(LfgService.ASK_GAP_MS + 100)
	_lfg(b, {"op": "ask", "name": "Ana"})
	tw.advance(LfgService.ASK_MS + 1000)
	_lfg(a, {"op": "answer", "name": "Beto", "yes": true})
	assert_false(tw.gs.party.same_party(a, b), "an old request expired")

func test_cannot_accept_someone_who_never_asked() -> void:
	var a := tw.spawn_player("Ana", "warrior")
	var c := tw.spawn_player("Caio", "archer")
	_lfg(a, {"op": "post", "goal": "any", "note": ""})
	_lfg(a, {"op": "answer", "name": "Caio", "yes": true})
	assert_false(tw.gs.party.same_party(a, c))

func test_refusals() -> void:
	var a := tw.spawn_player("Ana", "warrior")
	var b := tw.spawn_player("Beto", "mage")
	_lfg(a, {"op": "post", "goal": "nonsense", "note": ""})
	assert_eq(_board(b).listings.size(), 0, "an unknown goal is refused")
	# a party member who is not the leader cannot post
	tw.gs.party.invite(a, b.id)
	tw.gs.party.accept(b, a.id)
	_lfg(b, {"op": "post", "goal": "hunt", "note": ""})
	assert_eq(_board(b).listings.size(), 0)
	# the note is cut
	tw.advance(LfgService.POST_GAP_MS + 100)
	_lfg(a, {"op": "post", "goal": "hunt", "note": "x".repeat(300)})
	assert_eq(str(_board(a).mine.note).length(), LfgService.NOTE_LEN)
	# someone already in a party cannot ask
	var c := tw.spawn_player("Caio", "archer")
	var d := tw.spawn_player("Duda", "cleric")
	_lfg(c, {"op": "post", "goal": "any", "note": ""})
	_lfg(b, {"op": "ask", "name": "Caio"})
	assert_eq(_board(c).asks.size(), 0)
	_lfg(d, {"op": "ask", "name": "Duda"})
	assert_eq(_board(d).asks.size(), 0, "not your own listing")

func test_listings_go_away() -> void:
	var a := tw.spawn_player("Ana", "warrior")
	var b := tw.spawn_player("Beto", "mage")
	_lfg(a, {"op": "post", "goal": "hunt", "note": ""})
	_lfg(a, {"op": "remove"})
	assert_eq(_board(b).listings.size(), 0, "removed")
	tw.advance(LfgService.POST_GAP_MS + 100)
	_lfg(a, {"op": "post", "goal": "hunt", "note": ""})
	tw.gs.world.remove_player(a)
	tw.advance(6000)
	assert_eq(_board(b).listings.size(), 0, "the player left the world")
	var c := tw.spawn_player("Caio", "archer")
	_lfg(c, {"op": "post", "goal": "hunt", "note": ""})
	tw.advance(LfgService.LISTING_MS + 6000)
	assert_eq(_board(b).listings.size(), 0, "too old")

func test_a_full_party_leaves_the_board() -> void:
	tw.gs.data.party.max_members = 2
	var a := tw.spawn_player("Ana", "warrior")
	var b := tw.spawn_player("Beto", "mage")
	_lfg(a, {"op": "post", "goal": "dungeon", "note": ""})
	_lfg(b, {"op": "ask", "name": "Ana"})
	_lfg(a, {"op": "answer", "name": "Beto", "yes": true})
	assert_true(tw.gs.party.same_party(a, b))
	assert_eq(_board(b).listings.size(), 0, "full: off the board")
