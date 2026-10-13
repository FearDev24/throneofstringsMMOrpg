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
	match ch:
		"party":
			gs.party.channel_say(p, clean)
		"guild":
			gs.guilds.channel_say(p, clean)
		_:
			# chat is only chat: spells are cast from hotkeys (D-077)
			var m := gs.world.get_map(p.map_id)
			for other in m.players_within(p.pos, LOCAL_RANGE):
				gs.send(other, {"t": Proto.S_MSG, "ch": "local", "from": p.name, "text": clean})
