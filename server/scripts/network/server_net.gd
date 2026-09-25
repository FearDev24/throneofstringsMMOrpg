class_name ServerNet
extends RefCounted
## ENet transport for the server. Raw packets (no scene RPC): each packet is one
## var_to_bytes(Dictionary) message (objects never decoded). Session id == ENet peer id.
##
## Outgoing packets are queued on the peer (ENetPacketPeer.send, ~15x cheaper than
## ENetMultiplayerPeer.put_packet, which sends a datagram per call) and leave together on
## flush(): once after the intents of a poll and once after the simulation ticks. They use
## the channel put_packet uses for reliable packets, so clients see no difference.

var peer: ENetMultiplayerPeer
var gs: GameServer
var bytes_in := 0
var bytes_out := 0
var packets_in := 0
var packets_out := 0
const CH_RELIABLE := 1          # ENet channel of ENetMultiplayerPeer's reliable transfer channel 0
## A kicked session is gone from the game at once, but its connection closes a moment later:
## ENet drops queued packets on disconnect, so the client would never see why it was kicked.
const DROP_DELAY_MS := 150
var _drop_at := {}              # session id -> ms when its connection is closed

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
	gs.outbox_many = send_many
	gs.disconnect_cb = func(sid: int):
		if peer:
			flush()
			_drop_at[sid] = Time.get_ticks_msec() + DROP_DELAY_MS
	return OK

func _on_connected(id: int) -> void:
	var addr := ""
	var pp := peer.get_peer(id)
	if pp:
		addr = "%s:%d" % [pp.get_remote_address(), pp.get_remote_port()]
	gs.on_connect(id, addr)

func _on_disconnected(id: int) -> void:
	_drop_at.erase(id)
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
		if _drop_at.has(sender):
			continue                # kicked: nothing it sends counts any more
		if bytes.size() > Proto.MAX_PACKET_BYTES:
			gs.kick(sender, "oversized packet")
			continue
		var msg = Proto.decode(bytes)
		if msg == null:
			gs.log.rate_limited(ServerLog.Level.WARN, "badpkt%d" % sender, "anticheat", "undecodable packet from %d" % sender)
			continue
		gs.handle_message(sender, msg)
	flush()
	if not _drop_at.is_empty():
		var now := Time.get_ticks_msec()
		for sid in _drop_at.keys():
			if now >= int(_drop_at[sid]):
				_drop_at.erase(sid)
				peer.disconnect_peer(sid)

func send(sid: int, msg: Dictionary) -> void:
	if peer == null:
		return
	_put(sid, Proto.encode(msg))

func _put(sid: int, bytes: PackedByteArray) -> void:
	var pp := peer.get_peer(sid)
	if pp == null:
		return
	bytes_out += bytes.size()
	packets_out += 1
	pp.send(CH_RELIABLE, bytes, ENetPacketPeer.FLAG_RELIABLE)

## Sends every queued packet now.
func flush() -> void:
	if peer != null and peer.host != null:
		peer.host.flush()

## One message to several sessions: encoded once (fx, broadcasts).
func send_many(sids: Array, msg: Dictionary) -> void:
	if peer == null:
		return
	var bytes := Proto.encode(msg)
	for sid in sids:
		_put(sid, bytes)

func stop() -> void:
	if peer:
		peer.close()
		peer = null
