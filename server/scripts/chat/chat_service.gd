class_name ChatService
extends RefCounted
## Chat channels: local (nearby on the same map), party, guild. Text is sanitized and
## rate-limited. Lines starting with "/" are admin commands (dev/admin only).

const LOCAL_RANGE := 20
const MAX_LEN := 120
const MIN_INTERVAL_MS := 400

var gs: GameServer

func _init(p_gs: GameServer) -> void:
	gs = p_gs

static func sanitize(text: String) -> String:
	var out := ""
	for ch in text:
		if ch.unicode_at(0) >= 32:
			out += ch
	return out.strip_edges().substr(0, MAX_LEN)

func say(s: GameServer.Session, ch: String, text: String) -> void:
	var p := s.player
	var clean := sanitize(text)
	if clean == "":
		return
	if gs.now_ms - s.last_chat_ms < MIN_INTERVAL_MS:
		gs.notice(p, "You are sending messages too fast.", "error")
		return
	s.last_chat_ms = gs.now_ms
	if clean.begins_with("/"):
		gs.admin.handle(p, clean)
		return
	var muted := gs.moderation.chat_refusal(s)            # a muted account cannot speak or whisper
	if muted != "":
		gs.notice(p, muted, "error")
		return
	if clean.begins_with("@"):
		private_message(p, clean)
		return
	match ch:
		"help":
			help_say(p, clean)
		"party":
			gs.party.channel_say(p, clean)
		"guild":
			gs.guilds.channel_say(p, clean)
		_:
			# chat is only chat: spells are cast from hotkeys (D-077)
			var m := gs.world.get_map(p.map_id)
			for other in m.players_within(p.pos, LOCAL_RANGE):
				if other != p and gs.friends.ignores(other, p):
					continue                     # an ignored player is not heard (prototype "pm")
				gs.send(other, {"t": Proto.S_MSG, "ch": "local", "from": p.name, "text": clean})

## Help channel (launch review 2026-10-22, suggestion 4): one channel every online player hears,
## for questions and finding a group ("anyone for the Orc Fortress?"). One message every
## HELP_GAP_MS per player; muted players are already stopped in say(); ignore lists hold.
const HELP_GAP_MS := 20000
var _help_last := {}                     # player id -> ms of the last help message

func help_say(p: ServerPlayer, text: String) -> void:
	var last := int(_help_last.get(p.id, -HELP_GAP_MS))
	if gs.now_ms - last < HELP_GAP_MS:
		gs.notice(p, "One message in the Help channel every %d seconds." % (HELP_GAP_MS / 1000), "error")
		return
	_help_last[p.id] = gs.now_ms
	for other in gs.world.players.values():
		if other != p and gs.friends.ignores(other, p):
			continue
		gs.send(other, {"t": Proto.S_MSG, "ch": "help", "from": p.name, "text": text})
	gs.metrics.event("help_msg", p)

## Private messages (lot L3, docs/tibia_reference): "@Name message" reaches only that character,
## if online. The sender gets the same echo whether or not the receiver ignores them, so an ignore
## list never tells anyone they were ignored. At most PM_PER_MINUTE private messages a minute.
const PM_PER_MINUTE := 20
var _pm_log := {}                        # player id -> send times (ms) in the last minute

func private_message(p: ServerPlayer, line: String) -> void:
	var times: Array = (_pm_log.get(p.id, []) as Array).filter(func(t): return gs.now_ms - int(t) < 60000)
	if times.size() >= PM_PER_MINUTE:
		gs.notice(p, "You are sending private messages too fast.", "error")
		return
	var body := line.substr(1)
	var cut := body.find(" ")
	if cut <= 0:
		gs.notice(p, "Write @Name and the message.", "error")
		return
	var to := body.substr(0, cut).strip_edges()
	var text := body.substr(cut + 1).strip_edges()
	if text == "":
		gs.notice(p, "Write @Name and the message.", "error")
		return
	var target: ServerPlayer = null
	for other in gs.world.players.values():
		if other.has_session() and other.name.to_lower() == to.to_lower():
			target = other
			break
	if target == null:
		gs.notice(p, "%s is not online." % to, "error")
		return
	if target == p:
		gs.notice(p, "You cannot write to yourself.", "error")
		return
	times.append(gs.now_ms)                 # only messages that go out count towards the limit
	_pm_log[p.id] = times
	if not gs.friends.ignores(target, p):
		gs.send(target, {"t": Proto.S_MSG, "ch": "pm", "from": p.name, "text": text})
	gs.send(p, {"t": Proto.S_MSG, "ch": "pm", "from": "-> " + target.name, "text": text})
