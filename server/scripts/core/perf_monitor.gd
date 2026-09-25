class_name PerfMonitor
extends RefCounted
## Opt-in server performance sampler (`--perf-log=PATH`, used by tools/load_test.gd).
## Collects the cost of every simulation tick and of every network poll, and writes one
## JSON line per second: tick avg / p95 / max (us), poll avg, bytes and packets sent and
## received in that second (payload and, for the output, real ENet wire bytes), players and
## sessions. Nothing here changes the simulation.

var path := ""
var _file: FileAccess = null
var _ticks: PackedInt32Array = PackedInt32Array()
var _polls: PackedInt32Array = PackedInt32Array()
var _next_flush_ms := 0
var _last_out := 0
var _last_in := 0
var _last_pk_out := 0
var _last_pk_in := 0

func open(p_path: String) -> bool:
	path = p_path
	_file = FileAccess.open(path, FileAccess.WRITE)
	return _file != null

func add_tick(cost_us: int) -> void:
	_ticks.append(cost_us)

func add_poll(cost_us: int) -> void:
	_polls.append(cost_us)

## Writes a line at most once a second (wall clock).
func maybe_flush(gs: GameServer, net: ServerNet) -> void:
	if _file == null:
		return
	var now := Time.get_ticks_msec()
	if _next_flush_ms == 0:
		_next_flush_ms = now + 1000
		_last_out = net.bytes_out
		_last_in = net.bytes_in
		_last_pk_out = net.packets_out
		_last_pk_in = net.packets_in
		return
	if now < _next_flush_ms:
		return
	_next_flush_ms = now + 1000
	var line := {
		"ms": now, "unix_ms": int(Time.get_unix_time_from_system() * 1000.0), "ticks": _ticks.size(),
		"tick_avg": _avg(_ticks), "tick_p95": _pct(_ticks, 0.95), "tick_max": _max(_ticks),
		"poll_avg": _avg(_polls), "poll_max": _max(_polls),
		"out": net.bytes_out - _last_out, "in": net.bytes_in - _last_in,
		"pk_out": net.packets_out - _last_pk_out, "pk_in": net.packets_in - _last_pk_in,
		"players": gs.world.players.size(), "sessions": gs.sessions.size(),
		"wire_out": _wire_out(net),
		"steps": _steps(gs),
	}
	_last_out = net.bytes_out
	_last_in = net.bytes_in
	_last_pk_out = net.packets_out
	_last_pk_in = net.packets_in
	_ticks.clear()
	_polls.clear()
	_file.store_line(JSON.stringify(line))
	_file.flush()

## Average cost of each tick step over the last second (us), from GameServer.profile.
func _steps(gs: GameServer) -> Dictionary:
	var out := {}
	var n := maxi(1, _ticks.size())
	for k in gs.profile:
		out[k] = int(gs.profile[k]) / n
	gs.profile.clear()
	return out

## Bytes ENet really sent in the last second (after compression, with protocol overhead).
static func _wire_out(net: ServerNet) -> int:
	if net.peer == null or net.peer.host == null:
		return 0
	return net.peer.host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)

func close() -> void:
	if _file:
		_file.close()
		_file = null

static func _avg(a: PackedInt32Array) -> int:
	if a.is_empty():
		return 0
	var s := 0
	for v in a:
		s += v
	return s / a.size()

static func _max(a: PackedInt32Array) -> int:
	var m := 0
	for v in a:
		m = maxi(m, v)
	return m

static func _pct(a: PackedInt32Array, q: float) -> int:
	if a.is_empty():
		return 0
	var s := a.duplicate()
	s.sort()
	return s[mini(s.size() - 1, int(s.size() * q))]
