class_name TestBot
extends RefCounted
## Headless client used by the integration test: the real ClientNet + ClientState over
## a real ENet connection. It only sends intents (like the real client).

var name := ""
var net := ClientNet.new()
var state := ClientState.new()
var inbox: Array = []
var errors: Array = []
var keep_inbox := true          # the load test turns it off (thousands of messages per bot)

func _init(p_name: String) -> void:
	name = p_name
	net.message.connect(_on_msg)
	state.error.connect(func(c, t): errors.append("%s: %s" % [c, t]))

func _on_msg(m: Dictionary) -> void:
	if keep_inbox:
		inbox.append(m)
	state.apply(m)

func poll() -> void:
	net.poll()

func send(m: Dictionary) -> void:
	net.send(m)

func count(t: String) -> int:
	var n := 0
	for m in inbox:
		if m["t"] == t: n += 1
	return n

func last(t: String):
	for i in range(inbox.size() - 1, -1, -1):
		if inbox[i]["t"] == t:
			return inbox[i]
	return null

func me() -> Dictionary:
	return state.me

func pos() -> Vector2i:
	return state.my_tile()

func find_entity(kind: String, name_part := "") -> Dictionary:
	var best := {}
	var best_d := 9999
	for e in state.entities.values():
		if str(e.get("k", "")) != kind or int(e["id"]) == state.player_id:
			continue
		if name_part != "" and not str(e.get("n", "")).to_lower().contains(name_part.to_lower()):
			continue
		var d := GridUtil.dist(pos(), Vector2i(int(e["x"]), int(e["y"])))
		if d < best_d:
			best = e
			best_d = d
	return best

func skill(sid: String) -> int:
	return int(me().get("skills", {}).get(sid, {}).get("level", 0))

func skill_pct(sid: String) -> int:
	return int(me().get("skills", {}).get(sid, {}).get("pct", 0))
