class_name FriendService
extends RefCounted
## Friends list (players' request, ticket 2026-10-10; docs/FRIENDS.md). Kept in the account
## document ("friends": character names), so every character of the account shares it. It shows
## who is online with their level and vocation, never where they are. When a friend logs in or
## out, everyone who lists them is told.

const MAX := 30

var gs: GameServer

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func _doc(p: ServerPlayer) -> Dictionary:
	var s: GameServer.Session = gs.sessions.get(p.session_id)
	return s.account_doc if s else {}

func _save(p: ServerPlayer) -> void:
	var s: GameServer.Session = gs.sessions.get(p.session_id)
	if s and s.account != "":
		gs.persistence.save_account(s.account, s.account_doc)

func names(p: ServerPlayer) -> Array:
	var l = _doc(p).get("friends", [])
	return l if l is Array else []

func handle(p: ServerPlayer, m: Dictionary) -> void:
	match Proto.get_str(m, "op", 12):
		"add": add(p, Proto.get_str(m, "name", 24))
		"remove": remove(p, Proto.get_str(m, "name", 24))
		"ignore": set_ignored(p, Proto.get_str(m, "name", 24), true)
		"unignore": set_ignored(p, Proto.get_str(m, "name", 24), false)
		_: send(p)

func add(p: ServerPlayer, raw: String) -> void:
	var rec = gs.persistence.load_character(raw.strip_edges())
	if not rec is Dictionary:
		gs.notice(p, "There is no character with that name.", "error"); return
	var name := str(rec.get("name", raw))
	if name.to_lower() == p.name.to_lower():
		gs.notice(p, "You cannot add yourself.", "error"); return
	var l := names(p)
	for n in l:
		if str(n).to_lower() == name.to_lower():
			gs.notice(p, "%s is already on your friends list." % name, "error"); return
	if l.size() >= MAX:
		gs.notice(p, "Your friends list is full (%d)." % MAX, "error"); return
	l.append(name)
	_doc(p)["friends"] = l
	_save(p)
	gs.notice(p, "%s was added to your friends." % name, "info")
	send(p)

func remove(p: ServerPlayer, name: String) -> void:
	var l := names(p)
	var keep: Array = l.filter(func(n): return str(n).to_lower() != name.to_lower())
	if keep.size() == l.size():
		return
	_doc(p)["friends"] = keep
	_save(p)
	send(p)

## The list with each friend's state: online, level and vocation (from the live player when
## online, else from the saved character).
func send(p: ServerPlayer) -> void:
	var out: Array = []
	for n in names(p):
		var live: ServerPlayer = gs.world.players_by_name.get(str(n).to_lower())
		var e := {"name": str(n), "online": live != null}
		if live:
			e["level"] = live.level
			e["voc"] = live.vocation_id
		else:
			var rec = gs.persistence.load_character(str(n))
			if rec is Dictionary:
				e["level"] = int(rec.get("level", 1))
				e["voc"] = str(rec.get("vocation", ""))
			else:
				e["gone"] = true                   # the character no longer exists
		out.append(e)
	out.sort_custom(func(a, b): return a["online"] and not b["online"] if a["online"] != b["online"] else str(a["name"]).to_lower() < str(b["name"]).to_lower())
	var msg := {"t": Proto.S_FRIENDS, "list": out, "max": MAX}
	if ProtoFlags.on("pm"):
		msg["ignore"] = ignored(p)
	gs.send(p, msg)

## A player came online or left: tell everyone who lists them.
func on_presence(p: ServerPlayer, online: bool) -> void:
	for other in gs.world.players.values():
		if other == p:
			continue
		for n in names(other):
			if str(n).to_lower() == p.name.to_lower():
				gs.notice(other, ("%s is online." if online else "%s went offline.") % p.name, "info")
				send(other)
				break

# ---- ignore list (prototype "pm", ProtoFlags) ----------------------------------------------
const IGNORE_MAX := 50

func ignored(p: ServerPlayer) -> Array:
	var l = _doc(p).get("ignore", [])
	return l if l is Array else []

## Does `listener` ignore `speaker`? Kept with the account, so it covers every character of it.
func ignores(listener: ServerPlayer, speaker: ServerPlayer) -> bool:
	if not ProtoFlags.on("pm"):
		return false
	for n in ignored(listener):
		if str(n).to_lower() == speaker.name.to_lower():
			return true
	return false

func set_ignored(p: ServerPlayer, raw: String, on: bool) -> void:
	if not ProtoFlags.on("pm"):
		send(p)
		return
	var name := raw.strip_edges()
	var l := ignored(p)
	var keep: Array = l.filter(func(n): return str(n).to_lower() != name.to_lower())
	if on:
		# any valid name, as in the classic ignore lists (a name freed later stays ignored);
		# the live character's spelling when online
		if name.length() < 2 or name.length() > 24:
			gs.notice(p, "There is no character with that name.", "error"); return
		var live: ServerPlayer = gs.world.players_by_name.get(name.to_lower())
		if live:
			name = live.name
		if name.to_lower() == p.name.to_lower():
			gs.notice(p, "You cannot ignore yourself.", "error"); return
		if keep.size() >= IGNORE_MAX:
			gs.notice(p, "Your ignore list is full (%d)." % IGNORE_MAX, "error"); return
		keep.append(name)
		gs.notice(p, "You ignore %s: their messages no longer reach you." % name, "info")
	elif keep.size() == l.size():
		return
	else:
		gs.notice(p, "You no longer ignore %s." % name, "info")
	_doc(p)["ignore"] = keep
	_save(p)
	send(p)
