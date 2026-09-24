class_name ServerNet
extends RefCounted
## ENet transport for the server. Raw packets (no scene RPC): each packet is one
## var_to_bytes(Dictionary) message (objects never decoded). Session id == ENet peer id.

var peer: ENetMultiplayerPeer
var gs: GameServer
var bytes_in := 0
var bytes_out := 0
var packets_in := 0
var packets_out := 0

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func start(port: int, max_clients: int) -> Error:
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_server(port, max_clients)
	if err != OK:
		return err
	peer.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	peer.peer_connected.connect(_on_connected)
	peer.peer_disconnected.connect(_on_disconnected)
	gs.outbox = send
	gs.disconnect_cb = func(sid: int): if peer: peer.disconnect_peer(sid)
	return OK

func _on_connected(id: int) -> void:
	var addr := ""
	var pp := peer.get_peer(id)
	if pp:
		addr = "%s:%d" % [pp.get_remote_address(), pp.get_remote_port()]
	gs.on_connect(id, addr)

func _on_disconnected(id: int) -> void:
	gs.on_disconnect(id)

func poll() -> void:
	if peer == null:
		return
	peer.poll()
	while peer.get_available_packet_count() > 0:
		var sender := peer.get_packet_peer()
		var bytes := peer.get_packet()
		bytes_in += bytes.size()
		packets_in += 1
		if bytes.size() > Proto.MAX_PACKET_BYTES:
			gs.kick(sender, "oversized packet")
			continue
		var msg = Proto.decode(bytes)
		if msg == null:
			gs.log.rate_limited(ServerLog.Level.WARN, "badpkt%d" % sender, "anticheat", "undecodable packet from %d" % sender)
			continue
		gs.handle_message(sender, msg)

func send(sid: int, msg: Dictionary) -> void:
	if peer == null:
		return
	var bytes := Proto.encode(msg)
	bytes_out += bytes.size()
	packets_out += 1
	peer.set_target_peer(sid)
	peer.put_packet(bytes)

func stop() -> void:
	if peer:
		peer.close()
		peer = null
