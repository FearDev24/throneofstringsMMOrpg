class_name TicketService
extends RefCounted
## Player tickets (docs/TICKETS.md): suggestions, complaints and bug reports written in the
## game's Ideas window. One document per account in <data dir>/tickets/<account>.json; the
## developer collects them with tools/collect_tickets.ps1. Only plain text is kept, and the
## server decides everything (kinds, length, how often).

const KINDS := ["suggestion", "complaint", "bug"]
const MIN_LEN := 10
const MAX_LEN := 600
const PER_DAY := 5             # tickets per account in 24 h
const COOLDOWN_S := 60         # between two tickets
const KEEP := 50               # newest tickets kept per account
const SHOWN := 10              # own tickets listed in the window
## Statuses: "new" (received) and "resolved" (the developer marked it, with an optional short
## reply the player reads in the window). Marked with tools/resolve_tickets.ps1, which drops
## <data dir>/control/tickets.json ({"resolve": [{"account", "id", "note"}]}); the server picks
## it up within CHECK_MS, saves, and tells the player (at once, or at the next login).
const STATUSES := ["new", "resolved"]
const NOTE_MAX := 300
const CONTROL := "control/tickets.json"
const CHECK_MS := 2000

var gs: GameServer
var _next_check := 0

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func _key(p: ServerPlayer) -> String:
	return PersistenceService.key(p.account)

func _doc(p: ServerPlayer) -> Dictionary:
	var d = gs.persistence.backend.load_doc("tickets", _key(p))
	if d is Dictionary and d.get("list") is Array:
		return d
	return {"account": p.account, "list": []}

## Printable text only (line breaks kept), trimmed, at most MAX_LEN characters.
static func clean(raw: String) -> String:
	var out := ""
	for ch in raw:
		var c := ch.unicode_at(0)
		if c >= 32 or ch == "\n":
			out += ch
	while out.contains("\n\n\n"):
		out = out.replace("\n\n\n", "\n\n")
	return out.strip_edges().left(MAX_LEN)

## The player's latest tickets and the limits, for the window.
func send(p: ServerPlayer) -> void:
	var mine: Array = []
	for t in _doc(p)["list"].slice(-SHOWN):
		mine.push_front({"at": int(t.get("at", 0)), "kind": str(t.get("kind", "")),
			"text": str(t.get("text", "")), "status": str(t.get("status", "new")),
			"note": str(t.get("note", "")), "resolved_at": int(t.get("resolved_at", 0))})
	gs.send(p, {"t": Proto.S_TICKET, "mine": mine, "min": MIN_LEN, "max": MAX_LEN, "per_day": PER_DAY})

func submit(p: ServerPlayer, m: Dictionary) -> void:
	var kind := Proto.get_str(m, "kind", 16)
	if not kind in KINDS:
		gs.notice(p, "Choose what kind of ticket this is.", "error")
		return
	var text := clean(Proto.get_str(m, "text", MAX_LEN * 2))
	if text.length() < MIN_LEN:
		gs.notice(p, "Write at least %d characters." % MIN_LEN, "error")
		return
	var d := _doc(p)
	var list: Array = d["list"]
	var now := gs.unix_time()
	if not list.is_empty() and now - int(list[-1].get("at", 0)) < COOLDOWN_S:
		gs.notice(p, "Wait a minute before sending another ticket.", "error")
		return
	var today := 0
	for t in list:
		if now - int(t.get("at", 0)) < 86400:
			today += 1
	if today >= PER_DAY:
		gs.notice(p, "You already sent %d tickets today. Thank you! Try again tomorrow." % PER_DAY, "error")
		return
	list.append({"id": "%d-%04x" % [now, randi() % 0x10000], "at": now, "kind": kind, "text": text,
		"character": p.name, "level": p.level, "vocation": p.vocation_id,
		"map": p.map_id, "x": p.pos.x, "y": p.pos.y, "status": "new"})
	while list.size() > KEEP:
		list.pop_front()
	d["account"] = p.account
	d["list"] = list
	if not gs.persistence.backend.save_doc("tickets", _key(p), d):
		gs.log.error("ticket", "cannot save the tickets of %s" % p.account)
		gs.notice(p, "The ticket could not be saved. Please try again later.", "error")
		return
	gs.log.info("ticket", "%s (%s) sent a %s ticket" % [p.name, p.account, kind])
	gs.notice(p, "Thank you! Your ticket was sent.", "info")
	send(p)

# ---- resolving (the developer) --------------------------------------------------------------
func tick() -> void:
	if gs.now_ms < _next_check:
		return
	_next_check = gs.now_ms + CHECK_MS
	var root = gs.persistence.backend.get("root")
	if root == null or str(root) == "":
		return
	var path := str(root) + "/" + CONTROL
	if not FileAccess.file_exists(path):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	DirAccess.remove_absolute(path)
	if not (d is Dictionary) or not (d.get("resolve") is Array):
		gs.log.warn("ticket", "control file ignored: no resolve list")
		return
	for e in d["resolve"]:
		if e is Dictionary:
			resolve(str(e.get("account", "")), str(e.get("id", "")), str(e.get("note", "")), str(e.get("status", "resolved")))

## Marks one ticket resolved (or back to new with status "new"). Returns false when the
## account or the ticket does not exist. The note is the developer's short reply.
func resolve(account: String, id: String, note := "", status := "resolved") -> bool:
	if account == "" or id == "" or not status in STATUSES:
		return false
	var key := PersistenceService.key(account)
	var d = gs.persistence.backend.load_doc("tickets", key)
	if not (d is Dictionary) or not (d.get("list") is Array):
		gs.log.warn("ticket", "resolve: no tickets for account %s" % account)
		return false
	for t in d["list"]:
		if str(t.get("id", "")) != id:
			continue
		t["status"] = status
		t["note"] = clean(note).left(NOTE_MAX)
		t["resolved_at"] = gs.unix_time() if status == "resolved" else 0
		t["told"] = false
		if not gs.persistence.backend.save_doc("tickets", key, d):
			gs.log.error("ticket", "resolve: cannot save the tickets of %s" % account)
			return false
		gs.log.info("ticket", "%s %s -> %s" % [account, id, status])
		for p in gs.world.players.values():
			if p.account == account and p.has_session():
				tell_resolved(p)
		return true
	gs.log.warn("ticket", "resolve: ticket %s not found for %s" % [id, account])
	return false

## At login (and when a ticket is resolved while the player is online): one notice for the
## tickets resolved since the player last heard, then they are marked as told.
func tell_resolved(p: ServerPlayer) -> void:
	var d := _doc(p)
	var fresh := 0
	for t in d["list"]:
		if str(t.get("status", "")) == "resolved" and not bool(t.get("told", true)):
			t["told"] = true
			fresh += 1
	if fresh == 0:
		return
	gs.persistence.backend.save_doc("tickets", _key(p), d)
	gs.notice(p, "Your ticket was resolved! Thank you. See the reply in Ideas & Tickets." if fresh == 1
		else "%d of your tickets were resolved! Thank you. See the replies in Ideas & Tickets." % fresh, "info")
	send(p)
