class_name GuildWindow
extends GameWindow
## Guild (docs/GUILDS.md, D-066). Without a guild: found one (name, cost) and answer
## invitations. In a guild: name, message of the day, members with rank and online state,
## and what your rank allows (invite, kick, promote/demote, pass leadership, leave, disband).
## The server checks every request.

const C_GUILD := Color(0.78, 0.62, 1.0)

var _name := ""
var _invite := ""
var _motd := ""
var _confirm := ""                   # "disband" / "leave": asks once more

func _init(p_gc: Node) -> void:
	super(p_gc, "Guild", Vector2(300, 320) if UiKit.text_boost == 0 else Vector2(400, 440), "guild")
	auto_height = true                   # as tall as its content, no empty panel (UI audit 2026-10-21)
	send({"t": Proto.C_GUILD, "op": "get"})
	refresh()

func on_state_changed(w: String) -> void:
	if w == "guild":
		refresh()

func _op(op: String, extra := {}) -> void:
	var m := {"t": Proto.C_GUILD, "op": op}
	m.merge(extra)
	send(m)

func _field(placeholder: String, value: String, cb: Callable, w := 150) -> LineEdit:
	var le := LineEdit.new()
	le.placeholder_text = placeholder
	le.text = value
	le.custom_minimum_size.x = w
	le.add_theme_font_size_override("font_size", UiKit.tsz(8))
	le.text_changed.connect(cb)
	return le

func refresh() -> void:
	call_deferred("fit_to_content")      # a new tab or new data: fit again
	UiKit.clear(body)
	var g: Dictionary = state().guild
	if g.is_empty():
		text("Loading...", 8, UiKit.C_MUTED)
		return
	for inv in g.get("invites", []):
		var gid := str(inv["gid"])
		text("%s invited you to %s." % [inv["by"], inv["name"]], 8, C_GUILD)
		row([UiKit.button("Join", func(): _op("accept", {"gid": gid}), 50, 16), UiKit.button("Decline", func(): _op("decline", {"gid": gid}), 56, 16)])
	var mine: Dictionary = g.get("guild", {})
	if mine.is_empty():
		text("You are not in a guild.", 8, UiKit.C_TEXT)
		text("Found a guild: %s gold, level %d or more. Names have 3-24 letters." % [UiKit.fmt_num(int(g.get("cost", 5000))), int(g.get("level", 8))], 7, UiKit.C_MUTED)
		row([_field("guild name", _name, func(t): _name = t), UiKit.button("Found", func(): _op("create", {"name": _name}), 50, 16)])
		return
	var rank := str(mine.get("rank", "member"))
	text(str(mine["name"]), 11, C_GUILD)
	var motd := str(mine.get("motd", ""))
	text(motd if motd != "" else "No message of the day.", 7, UiKit.C_TEXT if motd != "" else UiKit.C_MUTED)
	var members: Array = mine.get("members", [])
	var online := members.filter(func(m): return bool(m["online"])).size()
	text("Members %d  ·  online %d  ·  you are %s" % [members.size(), online, rank], 8, UiKit.C_ACCENT)
	var me := str(state().me.get("name", ""))
	for m in members:
		var mname := str(m["name"])
		var mr := str(m["rank"])
		var l := UiKit.label("%s %s  %s" % ["●" if bool(m["online"]) else "○", mname, {"leader": "(leader)", "vice": "(vice)"}.get(mr, "")],
			8, UiKit.C_GOOD if bool(m["online"]) else UiKit.C_MUTED)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var acts: Array = [l]
		if mname != me:
			if rank == "leader":
				if mr == "member":
					acts.append(UiKit.button("Vice", func(): _op("promote", {"target": mname}), 34, 14))
				elif mr == "vice":
					acts.append(UiKit.button("Member", func(): _op("demote", {"target": mname}), 46, 14))
				acts.append(UiKit.button("Lead", func(): _op("pass", {"target": mname}), 34, 14))
			if rank == "leader" or (rank == "vice" and mr == "member"):
				acts.append(UiKit.button("Kick", func(): _op("kick", {"target": mname}), 32, 14))
		row(acts)
	if rank != "member":
		row([_field("character name", _invite, func(t): _invite = t, 120), UiKit.button("Invite", func(): _op("invite", {"target": _invite}), 50, 16)])
		var inv_list: Array = mine.get("invited", [])
		if not inv_list.is_empty():
			text("Invited: " + ", ".join(inv_list), 7, UiKit.C_MUTED)
		row([_field("message of the day", _motd, func(t): _motd = t, 160), UiKit.button("Set", func(): _op("motd", {"text": _motd}), 34, 16)])
	text("Guild chat: switch the chat channel (Local / Party / Guild) next to the chat box.", 7, UiKit.C_MUTED)
	var acts2: Array = []
	if rank == "leader":
		acts2.append(UiKit.button("Disband?" if _confirm != "disband" else "Sure? Disband", func():
			if _confirm == "disband":
				_op("disband")
				_confirm = ""
			else:
				_confirm = "disband"
				refresh(), 90, 16))
	if rank != "leader" or members.size() == 1:
		acts2.append(UiKit.button("Leave" if _confirm != "leave" else "Sure? Leave", func():
			if _confirm == "leave":
				_op("leave")
				_confirm = ""
			else:
				_confirm = "leave"
				refresh(), 80, 16))
	row(acts2)
