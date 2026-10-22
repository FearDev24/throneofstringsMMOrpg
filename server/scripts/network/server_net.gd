class_name ServerNet
extends RefCounted
## ENet transport for the server. Raw packets (no scene RPC): each packet is one
## var_to_bytes(Dictionary) message (objects never decoded).
##
## Outgoing packets are queued on the peer (ENetPacketPeer.send, ~15x cheaper than
## ENetMultiplayerPeer.put_packet, which sends a datagram per call) and leave together on
## flush(): once after the intents of a poll and once after the simulation ticks. They use
## the channel put_packet uses for reliable packets, so clients see no difference.
##
## Two links (D-096): the plain port, and the same game over DTLS on a second port
## (NetSecurity). Session ids are this server's own numbers, mapped to (link, ENet peer id),
## so the two hosts' peer ids never collide; the session knows if its link is encrypted.

## One listening ENet host.
class Link extends RefCounted:
	var peer: ENetMultiplayerPeer
	var secure := false
	var port := 0
	var sid_of := {}             # ENet peer id -> session id

var links: Array[Link] = []
## The plain link's peer (older callers and tests read it).
var peer: ENetMultiplayerPeer:
	get:
		return links[0].peer if not links.is_empty() else null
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
var _route := {}                # session id -> [Link, ENet peer id]
var _next_sid := 1

func _init(p_gs: GameServer) -> void:
	gs = p_gs

## Listens on `port` (plain) and, with `tls`, on `secure_port` (DTLS).
func start(port: int, max_clients: int, secure_port := 0, tls: TLSOptions = null) -> Error:
	var err := _open(port, max_clients, null)
	if err != OK:
		return err
	if tls != null and secure_port > 0:
		err = _open(secure_port, max_clients, tls)
		if err != OK:
			stop()
			return err
	gs.outbox = send
	gs.outbox_many = send_many
	gs.disconnect_cb = func(sid: int):
		if not links.is_empty():
			flush()
			_drop_at[sid] = Time.get_ticks_msec() + DROP_DELAY_MS
	return OK

func _open(port: int, max_clients: int, tls: TLSOptions) -> Error:
	var l := Link.new()
	l.peer = ENetMultiplayerPeer.new()
	var err := l.peer.create_server(port, max_clients)
	if err != OK:
		return err
	if tls != null:
		err = l.peer.host.dtls_server_setup(tls)
		if err != OK:
			l.peer.close()
			return err
		l.secure = true
	l.port = port
	l.peer.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	l.peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	l.peer.peer_connected.connect(_on_connected.bind(l))
	l.peer.peer_disconnected.connect(_on_disconnected.bind(l))
	links.append(l)
	return OK

## The DTLS port, or 0 when the server has none.
func secure_port() -> int:
	for l in links:
		if l.secure:
			return l.port
	return 0

func _on_connected(id: int, l: Link) -> void:
	var addr := ""
	var pp := l.peer.get_peer(id)
	if pp:
		addr = "%s:%d" % [pp.get_remote_address(), pp.get_remote_port()]
	var sid := _next_sid
	_next_sid += 1
	l.sid_of[id] = sid
	_route[sid] = [l, id]
	gs.on_connect(sid, addr, l.secure)

func _on_disconnected(id: int, l: Link) -> void:
	var sid := int(l.sid_of.get(id, 0))
	l.sid_of.erase(id)
	if sid == 0:
		return
	_route.erase(sid)
	_drop_at.erase(sid)
	gs.on_disconnect(sid)

func poll() -> void:
	for l in links:
		_poll_link(l)
	flush()
	if not _drop_at.is_empty():
		var now := Time.get_ticks_msec()
		for sid in _drop_at.keys():
			if now >= int(_drop_at[sid]):
				_drop_at.erase(sid)
				var r = _route.get(sid)
				if r != null:
					(r[0] as Link).peer.disconnect_peer(int(r[1]))

func _poll_link(l: Link) -> void:
	l.peer.poll()
	while l.peer.get_available_packet_count() > 0:
		var from := l.peer.get_packet_peer()
		var bytes := l.peer.get_packet()
		var sender := int(l.sid_of.get(from, 0))
		if sender == 0:
			continue                # not (or no longer) a session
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

func send(sid: int, msg: Dictionary) -> void:
	if links.is_empty():
		return
	_put(sid, Proto.encode(msg))

func _put(sid: int, bytes: PackedByteArray) -> void:
	var r = _route.get(sid)
	if r == null:
		return
	var pp := (r[0] as Link).peer.get_peer(int(r[1]))
	if pp == null:
		return
	bytes_out += bytes.size()
	packets_out += 1
	pp.send(CH_RELIABLE, bytes, ENetPacketPeer.FLAG_RELIABLE)

## Sends every queued packet now.
func flush() -> void:
	for l in links:
		if l.peer != null and l.peer.host != null:
			l.peer.host.flush()

## One message to several sessions: encoded once (fx, broadcasts).
func send_many(sids: Array, msg: Dictionary) -> void:
	if links.is_empty():
		return
	var bytes := Proto.encode(msg)
	for sid in sids:
		_put(sid, bytes)

## Bytes ENet really sent on every link since the last call (PerfMonitor).
func pop_wire_out() -> int:
	var n := 0
	for l in links:
		if l.peer != null and l.peer.host != null:
			n += l.peer.host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)
	return n

func stop() -> void:
	for l in links:
		if l.peer:
			l.peer.close()
	links.clear()
	_route.clear()
