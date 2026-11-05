class_name LfgService
extends RefCounted
## Looking for group (D-117): a board where a player (alone, or leading a party with room)
## posts what it wants to do (a boss, a hunt, a quest, a dungeon, anything) and a short note.
## Others ask to join; the poster accepts and the asker joins the party right away (the usual
## invite and accept, done by the server). Kept in memory only: a listing goes when its player
## leaves the world, when the party is full, after LISTING_MS, or when it is removed.
##
## C_LFG {op}: "get" -> S_LFG {listings, goals, mine, asks}; "post" {goal, note}; "remove";
## "ask" {name}; "answer" {name, yes}. S_LFG_ASK {name, level, voc} tells the poster.

const LISTING_MS := 30 * 60 * 1000
const ASK_MS := 60 * 1000
const POST_GAP_MS := 10 * 1000
const ASK_GAP_MS := 8 * 1000
const NOTE_LEN := 60
const BASE_GOALS := ["any", "hunt", "quest", "dungeon"]

var gs: GameServer
var listings := {}        # lowercase name -> {name, goal, note, at}
var asks := {}            # lowercase poster -> {lowercase asker: expire ms}
var _last_post := {}      # lowercase name -> ms
var _last_ask := {}       # lowercase name -> ms
var _next_sweep := 0

func _init(p_gs: GameServer) -> void:
	gs = p_gs

static func key(p: ServerPlayer) -> String:
	return p.name.to_lower()

## Every goal a listing can name: the general ones, then the bosses (weakest first).
func goals() -> Array:
	var out: Array = []
	for g in BASE_GOALS:
		out.append({"id": g, "name": {"any": "Anything", "hunt": "Hunting", "quest": "Quests", "dungeon": "Dungeons"}[g]})
	var bosses: Array = []
	for m in gs.data.monsters.values():
		if m.is_boss:
			bosses.append(m)
	bosses.sort_custom(func(a, b): return a.hp < b.hp)
	for m in bosses:
		out.append({"id": "boss:" + m.id, "name": m.name})
	return out

func _valid_goal(g: String) -> bool:
	return goals().any(func(x): return str(x["id"]) == g)

func _player(lname: String) -> ServerPlayer:
	return gs.world.find_player_by_name(lname)

func _members(p: ServerPlayer) -> int:
	var pt = gs.party.party_of(p)
	return 1 if pt == null else pt.members.size()

## Can this player post (alone, or leading a party that has room)?
func _can_lead(p: ServerPlayer) -> String:
	var pt = gs.party.party_of(p)
	if pt != null and pt.leader != key(p):
		return "Only the party leader can look for members."
	if _members(p) >= gs.data.party.max_members:
		return "Your party is full."
	return ""

func handle(p: ServerPlayer, msg: Dictionary) -> void:
	match Proto.get_str(msg, "op", 10):
		"get": send(p)
		"post": post(p, Proto.get_str(msg, "goal", 40), Proto.get_str(msg, "note", 200))
		"remove": remove(p)
		"ask": ask(p, Proto.get_str(msg, "name", 32))
		"answer": answer(p, Proto.get_str(msg, "name", 32), Proto.get_bool(msg, "yes"))

func post(p: ServerPlayer, goal: String, note: String) -> void:
	var why := _can_lead(p)
	if why != "":
		gs.notice(p, why, "error"); return
	if not _valid_goal(goal):
		gs.anticheat(p, "lfg goal unknown: %s" % goal); return
	if gs.now_ms - int(_last_post.get(key(p), -POST_GAP_MS)) < POST_GAP_MS:
		gs.notice(p, "Wait a moment before posting again.", "error"); return
	var s: GameServer.Session = gs.sessions.get(p.session_id)
	if s and gs.moderation.chat_refusal(s) != "":
		gs.notice(p, "You are muted and cannot post.", "error"); return
	_last_post[key(p)] = gs.now_ms
	listings[key(p)] = {"name": p.name, "goal": goal, "note": ChatService.sanitize(note).substr(0, NOTE_LEN), "at": gs.now_ms}
	gs.notice(p, "Your listing is on the group board.", "good")
	send(p)

func remove(p: ServerPlayer) -> void:
	listings.erase(key(p))
	asks.erase(key(p))
	send(p)

func ask(p: ServerPlayer, name: String) -> void:
	var lname := name.to_lower()
	if lname == key(p) or not listings.has(lname):
		gs.notice(p, "That listing is gone.", "error"); send(p); return
	var owner := _player(lname)
	if owner == null:
		listings.erase(lname)
		gs.notice(p, "That listing is gone.", "error"); send(p); return
	if gs.party.party_of(p) != null:
		gs.notice(p, "Leave your party first to join another.", "error"); return
	if gs.party.same_party(p, owner):
		return
	if gs.now_ms - int(_last_ask.get(key(p), -ASK_GAP_MS)) < ASK_GAP_MS:
		gs.notice(p, "Wait a moment before asking again.", "error"); return
	_last_ask[key(p)] = gs.now_ms
	if not asks.has(lname):
		asks[lname] = {}
	asks[lname][key(p)] = gs.now_ms + ASK_MS
	gs.send(owner, {"t": Proto.S_LFG_ASK, "name": p.name, "level": p.level, "voc": p.vocation_id})
	gs.notice(owner, "%s asks to join your group (Party > Find a group)." % p.name, "info")
	gs.notice(p, "Request sent. If %s accepts, you join the party." % owner.name, "info")

func answer(p: ServerPlayer, name: String, yes: bool) -> void:
	var lname := name.to_lower()
	var pending: Dictionary = asks.get(key(p), {})
	if not pending.has(lname) or gs.now_ms > int(pending[lname]):
		pending.erase(lname)
		gs.notice(p, "That request is no longer valid.", "error"); send(p); return
	pending.erase(lname)
	var asker := _player(lname)
	if asker == null:
		gs.notice(p, "%s is no longer online." % name, "error"); send(p); return
	if not yes:
		gs.notice(asker, "%s declined your request." % p.name, "info")
		send(p); return
	if gs.party.party_of(asker) != null:
		gs.notice(p, "%s already joined another party." % asker.name, "error"); send(p); return
	var why := _can_lead(p)
	if why != "":
		gs.notice(p, why, "error"); send(p); return
	gs.party.invite(p, asker.id)
	gs.party.accept(asker, p.id)
	if gs.party.same_party(p, asker):
		gs.log.info("lfg", "%s joined %s's group from the board" % [asker.name, p.name])
		gs.metrics.event("lfg_join", asker, {"goal": str(listings.get(key(p), {}).get("goal", ""))})
		if _members(p) >= gs.data.party.max_members:
			listings.erase(key(p))
	send(p)

## Housekeeping (GameServer.tick): listings of players gone, full or too old; old requests.
func tick() -> void:
	if gs.now_ms < _next_sweep:
		return
	_next_sweep = gs.now_ms + 5000
	for k in listings.keys():
		var p := _player(str(k))
		if p == null or gs.now_ms - int(listings[k]["at"]) > LISTING_MS or _can_lead(p) != "":
			listings.erase(k)
			asks.erase(k)
	for k in asks.keys():
		for a in asks[k].keys():
			if gs.now_ms > int(asks[k][a]):
				asks[k].erase(a)

## S_LFG: the board (newest first), the goals, this player's listing and the requests it got.
func send(p: ServerPlayer) -> void:
	var rows: Array = []
	for k in listings:
		var o := _player(str(k))
		if o == null:
			continue
		var l: Dictionary = listings[k]
		rows.append({"name": o.name, "level": o.level, "voc": o.vocation_id, "goal": str(l["goal"]), "note": str(l["note"]),
			"members": _members(o), "max": gs.data.party.max_members, "at": int(l["at"])})
	rows.sort_custom(func(a, b): return int(a["at"]) > int(b["at"]))
	var mine := {}
	if listings.has(key(p)):
		mine = {"goal": str(listings[key(p)]["goal"]), "note": str(listings[key(p)]["note"])}
	var in_asks: Array = []
	for a in asks.get(key(p), {}):
		var who := _player(str(a))
		if who != null and gs.now_ms <= int(asks[key(p)][a]):
			in_asks.append({"name": who.name, "level": who.level, "voc": who.vocation_id})
	gs.send(p, {"t": Proto.S_LFG, "listings": rows, "goals": goals(), "mine": mine, "asks": in_asks})
