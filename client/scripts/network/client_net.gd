class_name ClientNet
extends RefCounted
## ENet client transport. Sends intents, receives authoritative messages.
## Used by the game client and by headless test bots.

signal connected
signal disconnected
signal message(msg: Dictionary)

var peer: ENetMultiplayerPeer = null
var _was_connected := false
var host := ""
var port := 0
var bytes_in := 0
var bytes_out := 0
var last_rtt_ms := -1
var bytes_by_type := {}            # message type -> payload bytes received (debug / load test)
var _ping_sent := {}

func connect_to(p_host: String, p_port: int) -> Error:
	close()
	host = p_host
	port = p_port
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(p_host, p_port)
	if err != OK:
		peer = null
		return err
	peer.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	_was_connected = false
	return OK

func is_connected_to_server() -> bool:
	return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

func poll() -> void:
	if peer == null:
		return
	peer.poll()
	var status := peer.get_connection_status()
	if status == MultiplayerPeer.CONNECTION_CONNECTED and not _was_connected:
		_was_connected = true
		connected.emit()
	elif status == MultiplayerPeer.CONNECTION_DISCONNECTED:
		var was := _was_connected
		peer = null
		_was_connected = false
		disconnected.emit()
		if not was:
			return
		return
	while peer != null and peer.get_available_packet_count() > 0:
		var bytes := peer.get_packet()
		bytes_in += bytes.size()
		var msg = Proto.decode(bytes)
		if msg == null:
			continue
		bytes_by_type[msg["t"]] = int(bytes_by_type.get(msg["t"], 0)) + bytes.size()
		if msg["t"] == Proto.S_PONG and _ping_sent.has(int(msg.get("c", -1))):
			last_rtt_ms = Time.get_ticks_msec() - int(_ping_sent[int(msg["c"])])
			_ping_sent.erase(int(msg["c"]))
		message.emit(msg)

func send(msg: Dictionary) -> void:
	if not is_connected_to_server():
		return
	var bytes := Proto.encode(msg)
	bytes_out += bytes.size()
	peer.set_target_peer(1)
	peer.put_packet(bytes)

func ping() -> void:
	var c := Time.get_ticks_msec() % 100000
	_ping_sent[c] = Time.get_ticks_msec()
	if _ping_sent.size() > 10:
		_ping_sent.erase(_ping_sent.keys()[0])
	send({"t": Proto.C_PING, "c": c})

func close() -> void:
	if peer:
		peer.close()
		peer = null
	_was_connected = false
