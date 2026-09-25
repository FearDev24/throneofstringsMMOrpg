class_name PerfProbe
extends Node
## Dev-only client sampler (`--perf-log=PATH`, used by tools/load_test.gd): one JSON line
## per second with FPS, average / worst frame time, draw calls, the number of entities,
## entity views and live FX nodes, and the bytes received in that second.
## It only reads state.

var gc: Node
var _file: FileAccess = null
var _frames := 0
var _sum_ms := 0.0
var _worst_ms := 0.0
var _acc := 0.0
var _last_in := 0
var _draws := 0.0

func open(path: String) -> bool:
	_file = FileAccess.open(path, FileAccess.WRITE)
	return _file != null

func _process(delta: float) -> void:
	if _file == null:
		return
	var ms := delta * 1000.0
	_frames += 1
	_sum_ms += ms
	_worst_ms = maxf(_worst_ms, ms)
	_draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	_acc += delta
	if _acc < 1.0:
		return
	var views := 0
	var fx_nodes := 0
	if gc.world != null:
		views = gc.world.views.size()
		fx_nodes = gc.world.fx_layer.get_child_count()
	var line := {
		"ms": Time.get_ticks_msec(), "unix_ms": int(Time.get_unix_time_from_system() * 1000.0), "fps": _frames / _acc, "frame_avg_ms": _sum_ms / maxf(1.0, _frames),
		"frame_max_ms": _worst_ms, "draw_calls": _draws / maxf(1.0, _frames),
		"in_game": gc.state.in_game, "entities": gc.state.entities.size(),
		"views": views, "fx_nodes": fx_nodes, "in": gc.net.bytes_in - _last_in, "rtt": gc.net.last_rtt_ms,
	}
	_last_in = gc.net.bytes_in
	_frames = 0
	_sum_ms = 0.0
	_worst_ms = 0.0
	_draws = 0.0
	_acc = 0.0
	_file.store_line(JSON.stringify(line))
	_file.flush()

func _exit_tree() -> void:
	if _file:
		_file.close()
		_file = null
