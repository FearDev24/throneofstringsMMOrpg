extends TestCase
## Hostile packets over a REAL ENet connection (ServerNet + a raw ENet client in-process):
## oversized, undecodable, non-Dictionary, object-carrying, flooded and badly typed
## messages never crash the server or change the game state (D-043).

var tw: TestWorld
var net: ServerNet
var client: ENetMultiplayerPeer
var got: Array = []
static var _port := 17640

func before_each() -> void:
	tw = TestWorld.make()
	tw.gs.cfg.password_iterations = 10
	net = ServerNet.new(tw.gs)
	_port += 1
	assert_eq(net.start(_port, 8), OK, "server listens")
	client = ENetMultiplayerPeer.new()
	client.create_client("127.0.0.1", _port)
	client.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	client.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	got = []
	_pump_until(func(): return client.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and tw.gs.sessions.size() == 1, 3000)

func _pump(ms: int) -> void:
	_pump_until(func(): return false, ms)

func _pump_until(cond: Callable, ms: int) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		net.poll()
		client.poll()
		while client.get_available_packet_count() > 0:
			var m = Proto.decode(client.get_packet())
			if m != null:
				got.append(m)
		if cond.call():
			return true
		OS.delay_msec(2)
	return cond.call()

func _raw(bytes: PackedByteArray) -> void:
	client.set_target_peer(1)
	client.put_packet(bytes)

func _send(msg: Dictionary) -> void:
	_raw(var_to_bytes(msg))

func _has(t: String, code := "") -> bool:
	for m in got:
		if m["t"] == t and (code == "" or str(m.get("code", "")) == code):
			return true
	return false

func _finish() -> void:
	client.close()
	net.stop()

func _session_alive() -> bool:
	return tw.gs.sessions.size() == 1

func test_oversized_packet_kicks() -> void:
	_send({"t": Proto.C_PING, "c": 1})
	assert_true(_pump_until(func(): return _has(Proto.S_PONG), 2000), "connection works")
	var big := PackedByteArray()
	big.resize(Proto.MAX_PACKET_BYTES + 1)
	_raw(big)
	assert_true(_pump_until(func(): return tw.gs.sessions.is_empty(), 2000), "oversized packet: session dropped")
	assert_true(_has(Proto.S_ERROR, "kicked"), "told why before the disconnect")
	assert_true(_pump_until(func(): return client.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED, 3000), "then disconnected")
	_finish()

func test_garbage_and_non_dictionary_packets_are_dropped() -> void:
	var junk := PackedByteArray()
	for i in 64:
		junk.append((i * 37 + 11) % 256)
	_raw(junk)
	_raw(PackedByteArray([1]))
	_raw(var_to_bytes([Proto.C_PING, 1]))
	_raw(var_to_bytes(42))
	_raw(var_to_bytes({"t": 5}))
	_raw(var_to_bytes({"c": 1}))
	_raw(var_to_bytes_with_objects(Resource.new()))      # objects are never decoded
	_pump(200)
	assert_true(_session_alive(), "still connected")
	assert_false(_has(Proto.S_PONG), "nothing was run")
	_send({"t": Proto.C_HELLO, "v": Proto.VERSION})
	assert_true(_pump_until(func(): return _has(Proto.S_HELLO_OK), 2000), "a good packet afterwards works")
	_finish()

func test_flood_kicks() -> void:
	for i in tw.gs.cfg.kick_msgs_per_second + 20:
		_send({"t": Proto.C_PING, "c": i})
	assert_true(_pump_until(func(): return tw.gs.sessions.is_empty(), 3000), "flooder dropped")
	assert_true(_has(Proto.S_ERROR, "kicked"))
	assert_true(_pump_until(func(): return client.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED, 3000), "then disconnected")
	var pongs := got.filter(func(m): return m["t"] == Proto.S_PONG).size()
	assert_true(pongs <= tw.gs.cfg.max_msgs_per_second, "rate limit held before the kick (%d pongs)" % pongs)
	_finish()

func test_intents_need_the_handshake_and_a_character() -> void:
	_send({"t": Proto.C_MOVE, "d": 1})
	_send({"t": Proto.C_HELLO, "v": Proto.VERSION + 7})
	_pump_until(func(): return _has(Proto.S_ERROR, "version"), 2000)
	assert_true(_has(Proto.S_ERROR, "hello_required"), "move before hello refused")
	assert_true(_has(Proto.S_ERROR, "version"), "unknown version refused")
	_send({"t": Proto.C_HELLO, "v": Proto.VERSION})
	_send({"t": Proto.C_MOVE, "d": 1})
	_pump_until(func(): return _has(Proto.S_ERROR, "bad_state"), 2000)
	assert_true(_has(Proto.S_ERROR, "bad_state"), "move without a character refused")
	assert_eq(tw.gs.world.players.size(), 0)
	_finish()

func test_badly_typed_fields_change_nothing() -> void:
	_send({"t": Proto.C_HELLO, "v": Proto.VERSION})
	_send({"t": Proto.C_REGISTER, "account": "typer", "password": "secret123"})
	_send({"t": Proto.C_LOGIN, "account": "typer", "password": "secret123"})
	_pump_until(func(): return _has(Proto.S_LOGIN_OK), 3000)
	_send({"t": Proto.C_CREATE_CHAR, "name": "Typer", "vocation": "warrior"})
	_send({"t": Proto.C_ENTER, "name": "Typer"})
	assert_true(_pump_until(func(): return _has(Proto.S_ENTER_OK), 3000), "in game")
	var p: ServerPlayer = tw.gs.world.find_player_by_name("Typer")
	var pos := p.pos
	var gold := p.gold
	_send({"t": Proto.C_MOVE, "d": "up"})
	_send({"t": Proto.C_MOVE, "d": 99})
	_send({"t": Proto.C_WALK_TO, "x": 1.0e30, "y": -5, "r": "far"})
	_send({"t": Proto.C_CAST, "spell": ["bruise_bane"], "target": {"id": 1}})
	_send({"t": Proto.C_CHAT, "ch": "local", "text": 12345})
	_send({"t": Proto.C_CHAT, "ch": "local", "text": "x".repeat(7000)})
	_send({"t": Proto.C_SHOP_BUY, "npc": "1", "item": 5, "count": -100})
	_send({"t": Proto.C_INV_MOVE, "from": -1, "to": 1 << 40})
	_send({"t": Proto.C_STORAGE_WITHDRAW, "index": 999999, "count": 1 << 40})
	_pump(300)
	for i in 10:
		tw.gs.tick(tw.gs.now_ms + 50)
	_pump(100)
	assert_true(_session_alive(), "still connected")
	assert_eq(p.pos, pos, "did not move")
	assert_eq(p.gold, gold, "no gold changed")
	for m in got:
		if m["t"] == Proto.S_MSG and str(m.get("from", "")) == "Typer":
			assert_true(str(m["text"]).length() <= 200, "chat line capped")
	_finish()

func test_deeply_nested_packet_is_harmless() -> void:
	var inner := {}
	for i in 200:
		inner = {"a": inner}
	var msg := {"t": Proto.C_PING, "c": 3, "junk": inner}
	var bytes := var_to_bytes(msg)
	assert_true(bytes.size() <= Proto.MAX_PACKET_BYTES, "fits the limit (%d bytes)" % bytes.size())
	_raw(bytes)
	_pump(300)
	assert_true(_session_alive(), "server fine")
	_send({"t": Proto.C_PING, "c": 4})
	assert_true(_pump_until(func(): return got.any(func(m): return m["t"] == Proto.S_PONG and int(m["c"]) == 4), 2000), "still answers")
	_finish()

func test_reconnect_over_the_network_resumes() -> void:
	_send({"t": Proto.C_HELLO, "v": Proto.VERSION})
	_send({"t": Proto.C_REGISTER, "account": "roamer", "password": "secret123"})
	_send({"t": Proto.C_LOGIN, "account": "roamer", "password": "secret123"})
	_pump_until(func(): return _has(Proto.S_LOGIN_OK), 3000)
	_send({"t": Proto.C_CREATE_CHAR, "name": "Roamer", "vocation": "mage"})
	_send({"t": Proto.C_ENTER, "name": "Roamer"})
	assert_true(_pump_until(func(): return _has(Proto.S_ENTER_OK), 3000), "in game")
	var p: ServerPlayer = tw.gs.world.find_player_by_name("Roamer")
	p.hunt.xp = 777
	p.cooldowns["g:attack"] = tw.gs.now_ms + 60000
	client.close()                          # the phone loses its connection
	assert_true(_pump_until(func(): return tw.gs.sessions.is_empty(), 5000), "server saw the drop")
	assert_eq(tw.gs.world.players.size(), 0, "not in battle: left the world")
	client = ENetMultiplayerPeer.new()
	client.create_client("127.0.0.1", _port)
	client.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	got = []
	_pump_until(func(): return client.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED, 3000)
	_send({"t": Proto.C_HELLO, "v": Proto.VERSION})
	_send({"t": Proto.C_LOGIN, "account": "roamer", "password": "secret123"})
	_pump_until(func(): return _has(Proto.S_LOGIN_OK), 3000)
	_send({"t": Proto.C_ENTER, "name": "Roamer"})
	assert_true(_pump_until(func(): return _has(Proto.S_ENTER_OK), 3000), "back in game")
	var p2: ServerPlayer = tw.gs.world.find_player_by_name("Roamer")
	assert_eq(p2.hunt.xp, 777, "hunt analyzer resumed")
	var enter: Dictionary = got.filter(func(m): return m["t"] == Proto.S_ENTER_OK)[0]
	assert_true(enter["self"]["cooldowns"].has("g:attack"), "the client sees the cooldown still running")
	_finish()
