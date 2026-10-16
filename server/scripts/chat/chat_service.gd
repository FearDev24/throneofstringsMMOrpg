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
	if clean.begins_with("@") and ProtoFlags.on("pm"):
		private_message(p, clean)
		return
	match ch:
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

## Prototype "pm" (ProtoFlags, server started with --proto=pm): "@Name message" reaches only that
## character, if online. The sender gets the same echo whether or not the receiver ignores them,
## so an ignore list never tells anyone they were ignored.
func private_message(p: ServerPlayer, line: String) -> void:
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
	if not gs.friends.ignores(target, p):
		gs.send(target, {"t": Proto.S_MSG, "ch": "pm", "from": p.name, "text": text})
	gs.send(p, {"t": Proto.S_MSG, "ch": "pm", "from": "-> " + target.name, "text": text})
