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

var secure := false                # D-096: this connection runs over DTLS

## Connects to `p_host`:`p_port`; with `tls` (NetSecurity.client_options) the link is DTLS and
## only a server holding the pinned certificate gets through the handshake.
func connect_to(p_host: String, p_port: int, tls: TLSOptions = null) -> Error:
	close()
	host = p_host
	port = p_port
	secure = tls != null
	# Phones change networks (mobile data <-> Wi-Fi). Godot caches name lookups, and the
	# address found on one network (on an IPv6-only mobile network, a NAT64 IPv6 one) does not
	# work on the next, so every attempt looks the name up again, IPv4 first (the server is
	# IPv4; Android's 464XLAT carries IPv4 on IPv6-only networks).
	var target := p_host
	if not p_host.is_valid_ip_address():
		IP.clear_cache(p_host)
		var v4 := IP.resolve_hostname(p_host, IP.TYPE_IPV4)
		if v4 != "":
			target = v4
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(target, p_port)
	if err != OK:
		peer = null
		return err
	if tls != null:
		# before the first poll: the connect request leaves inside the DTLS handshake
		err = peer.host.dtls_client_setup(NetSecurity.COMMON_NAME, tls)
		if err != OK:
			peer.close()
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
