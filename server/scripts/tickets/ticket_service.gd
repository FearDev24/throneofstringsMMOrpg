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

var gs: GameServer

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
			"text": str(t.get("text", "")), "status": str(t.get("status", "new"))})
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
