extends SceneTree
## Load test: N headless bots (the integration test's TestBot: real ClientNet + ClientState
## over real ENet) walk, fight and cast on one hunting map against the REAL server process.
## Records server tick cost, bandwidth per client and (with --client) the FPS of a real
## rendering client standing among the bots. Results: docs/PERFORMANCE.md.
##
##   godot --headless --path . --script res://tools/load_test.gd -- --bots=50 --secs=30
##   xvfb-run -s "-screen 0 1280x720x24" godot --headless --path . --script res://tools/load_test.gd \
##       -- --bots=50 --client --out=docs/performance/after_50.json
##
## Options: --bots=N --secs=S (measured window) --warmup=S --map=ID --port=N --seed=N
##   --out=PATH (JSON result) --client (launch a real client, needs a display)
##   --shots=DIR (16 client screenshots, 100 ms apart, needs --client)
##   --spread=N (bots start within N tiles of the observer; 0 = anywhere on the map)
##   --no-predict (observer client without local movement prediction)
##
## Every account and character is written to a throw-away data dir before the server starts
## (level 30, placed on the map), so the run needs no admin commands. The server validates
## every intent exactly as in production; failed casts or blocked steps are part of the load.

const PW := "load-test-pass"
const OBSERVER := "Observer"

var bots_n := 10
var secs := 30.0
var warmup := 6.0
var map_id := "greenwood"
var port := 18100
var seed_n := 7
var spread := 0
var out_path := ""
var with_client := false
var shots_dir := ""
var predict := true

var data_dir := ""
var server_pid := -1
var client_pid := -1
var bots: Array = []       # [BotDriver]
var rng := RandomNumberGenerator.new()
var gd: GameData

class BotDriver extends RefCounted:
	var bot: TestBot
	var account := ""
	var char_name := ""
	var voc := ""
	var spells: Array = []
	var next_action_ms := 0
	var stop_walk_ms := 0
	var next_ping_ms := 0
	var in_game := false
	var bytes_mark := 0
	var rtts: Array = []

func _initialize() -> void:
	Engine.max_fps = 120
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bots="): bots_n = clampi(int(a.get_slice("=", 1)), 1, 500)
		elif a.begins_with("--secs="): secs = float(a.get_slice("=", 1))
		elif a.begins_with("--warmup="): warmup = float(a.get_slice("=", 1))
		elif a.begins_with("--map="): map_id = a.get_slice("=", 1)
		elif a.begins_with("--port="): port = int(a.get_slice("=", 1))
		elif a.begins_with("--seed="): seed_n = int(a.get_slice("=", 1))
		elif a.begins_with("--spread="): spread = int(a.get_slice("=", 1))
		elif a.begins_with("--out="): out_path = a.get_slice("=", 1)
		elif a == "--client": with_client = true
		elif a.begins_with("--shots="): shots_dir = a.get_slice("=", 1)
		elif a == "--no-predict": predict = false
	rng.seed = seed_n
	run()

# ------------------------------------------------------------------------------ seeding
func seed_data() -> Vector2i:
	gd = GameData.get_instance()
	data_dir = OS.get_user_data_dir() + "/load_test/run_%d_%d" % [bots_n, Time.get_ticks_msec()]
	DirAccess.make_dir_recursive_absolute(data_dir)
	var log := ServerLog.new()
	log.to_console = false
	var cfg := Configs.ServerConfig.new()
	var tmp := GameServer.new(gd, cfg, PersistenceService.new(PersistenceService.MemoryBackend.new(), log), log)
	var backend := PersistenceService.JsonFileBackend.new(data_dir)
	var persist := PersistenceService.new(backend, log)
	var m: MapInstance = tmp.world.get_map(map_id)
	var free: Array[Vector2i] = []
	for y in m.h:
		for x in m.w:
			var q := Vector2i(x, y)
			if m.is_walkable(q) and not m.is_pz(q) and not m.teleports.has(q):
				free.append(q)
	var center := _nearest_free(free, Vector2i(m.w / 2, m.h / 2))
	var near: Array[Vector2i] = free
	if spread > 0:
		near = []
		for q in free:
			if GridUtil.dist(q, center) <= spread:
				near.append(q)
	var vocs: Array = gd.vocation_order
	var pw_doc := PasswordHasher.hash_password(PW, 1000)
	for i in bots_n + 1:
		var acc := "lt_bot%03d" % i if i < bots_n else "lt_observer"
		var name := _bot_name(i) if i < bots_n else OBSERVER
		var voc: String = vocs[i % vocs.size()]
		var rec := tmp.auth.new_character_record(name, acc, voc)
		var pos := center if i == bots_n else near[rng.randi_range(0, near.size() - 1)]
		rec["map"] = map_id
		rec["x"] = pos.x
		rec["y"] = pos.y
		rec["level"] = 30
		rec["xp"] = gd.xp_for_level(30)
		rec["hp"] = 1 << 20
		rec["mana"] = 1 << 20
		if voc in ["mage", "cleric"]:
			rec["skills"]["magic"] = {"level": 12, "tries": 0.0}
		persist.save_character(name, rec)
		persist.save_account(acc, {"name": acc, "password": pw_doc, "created_at": 0, "characters": [name]})
		if i < bots_n:
			var d := BotDriver.new()
			d.bot = TestBot.new(name)
			d.account = acc
			d.char_name = name
			d.voc = voc
			d.spells = _spells_for(voc, 30)
			bots.append(d)
	tmp.dispose()
	return center

static func _nearest_free(free: Array[Vector2i], p: Vector2i) -> Vector2i:
	var best := free[0]
	for q in free:
		if GridUtil.dist(q, p) < GridUtil.dist(best, p):
			best = q
	return best

## Names must match config_character's rules (letters and spaces): "Bot Abc".
static func _bot_name(i: int) -> String:
	var s := ""
	var n := i
	for _k in 3:
		s = char(97 + n % 26) + s
		n /= 26
	return "Bot " + s.capitalize()

func _spells_for(voc: String, level: int) -> Array:
	var out: Array = []
	var v: Defs.VocationDefinition = gd.vocations[voc]
	for sid in v.spells:
		var s: Defs.SpellDefinition = gd.spells[sid]
		if s.level_req <= level and s.type != "conjure" and s.group in ["attack", "heal", "support"]:
			out.append(sid)
	return out

# ------------------------------------------------------------------------------ processes
func start_server() -> void:
	var args := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--", "--server",
		"--port=%d" % port, "--data-dir=" + data_dir, "--no-backup", "--quiet",
		"--max-clients=%d" % (bots_n + 16), "--perf-log=" + data_dir + "/server_perf.jsonl"]
	server_pid = OS.create_process(OS.get_executable_path(), args, false)

func start_client() -> void:
	var args := ["--path", ProjectSettings.globalize_path("res://"), "--resolution", "1280x720", "--",
		"--client", "--port=%d" % port, "--auto=lt_observer:%s:%s" % [PW, OBSERVER],
		"--perf-log=" + data_dir + "/client_perf.jsonl"]
	if not predict:
		args.append("--no-predict")
	if shots_dir != "":
		# 16 frames, 100 ms apart, taken once the bots have been walking for a while
		var shots: Array = []
		for k in 16:
			shots.append("%s/frame_%02d.png@%.2f" % [ProjectSettings.globalize_path(shots_dir), k, 10.0 + k * 0.1])
		args.append("--shot=" + ",".join(shots))
	client_pid = OS.create_process(OS.get_executable_path(), args, false)

func stop_all() -> void:
	if client_pid > 0:
		OS.kill(client_pid)
	if server_pid > 0:
		OS.kill(server_pid)
	client_pid = -1
	server_pid = -1

# ------------------------------------------------------------------------------ helpers
func poll_all() -> void:
	for d in bots:
		d.bot.poll()

func wait_until(cond: Callable, timeout_s: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(timeout_s * 1000):
		poll_all()
		if cond.call():
			return true
		await process_frame
	return cond.call()

func wait_s(s: float) -> void:
	await wait_until(func(): return false, s)

func connect_bot(d: BotDriver) -> void:
	d.bot.net.connect_to("127.0.0.1", port)

## Drives the login handshake of every bot from its inbox (no per-bot awaits, so 100 bots
## log in in parallel).
func handshake(d: BotDriver) -> void:
	var b := d.bot
	if d.in_game or not b.net.is_connected_to_server():
		return
	if b.count(Proto.S_HELLO_OK) == 0 and not b.state.server_info.has("_sent"):
		b.state.server_info["_sent"] = true
		b.send({"t": Proto.C_HELLO, "v": Proto.VERSION})
	elif b.count(Proto.S_HELLO_OK) > 0 and b.count(Proto.S_LOGIN_OK) == 0 and not b.state.server_info.has("_login"):
		b.state.server_info["_login"] = true
		b.send({"t": Proto.C_LOGIN, "account": d.account, "password": PW})
	elif b.count(Proto.S_LOGIN_OK) > 0 and b.count(Proto.S_ENTER_OK) == 0 and not b.state.server_info.has("_enter"):
		b.state.server_info["_enter"] = true
		b.send({"t": Proto.C_ENTER, "name": d.char_name})
	elif b.count(Proto.S_ENTER_OK) > 0:
		d.in_game = true

## One bot's behaviour: walk in bursts, pick fights with nearby monsters (chase mode),
## cast its vocation's spells, tap-to-walk now and then, ping every 2 s.
func act(d: BotDriver, now: int) -> void:
	var b := d.bot
	if not d.in_game:
		return
	if now >= d.next_ping_ms:
		d.next_ping_ms = now + 2000
		if b.net.last_rtt_ms >= 0:
			d.rtts.append(b.net.last_rtt_ms)
		b.net.ping()
	if d.stop_walk_ms > 0 and now >= d.stop_walk_ms:
		d.stop_walk_ms = 0
		b.send({"t": Proto.C_MOVE, "d": 0})
	if now < d.next_action_ms:
		return
	d.next_action_ms = now + rng.randi_range(400, 1200)
	var roll := rng.randf()
	if roll < 0.45:
		b.send({"t": Proto.C_MOVE, "d": rng.randi_range(1, 8)})
		d.stop_walk_ms = now + rng.randi_range(500, 2500)
	elif roll < 0.72:
		var mon := b.find_entity("m")
		if not mon.is_empty() and GridUtil.dist(b.pos(), Vector2i(int(mon["x"]), int(mon["y"]))) <= 8:
			b.send({"t": Proto.C_TARGET, "id": int(mon["id"])})
	elif roll < 0.9:
		if not d.spells.is_empty():
			b.send({"t": Proto.C_CAST, "spell": d.spells[rng.randi_range(0, d.spells.size() - 1)], "target": b.state.target_id})
	else:
		var p := b.pos() + Vector2i(rng.randi_range(-8, 8), rng.randi_range(-8, 8))
		b.send({"t": Proto.C_WALK_TO, "x": p.x, "y": p.y, "r": 0})

static func read_lines(path: String) -> Array:
	var out: Array = []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return out
	while not f.eof_reached():
		var l := f.get_line().strip_edges()
		if l == "":
			continue
		var v = JSON.parse_string(l)
		if v is Dictionary:
			out.append(v)
	return out

static func mean(a: Array, key: String) -> float:
	if a.is_empty():
		return 0.0
	var s := 0.0
	for x in a:
		s += float(x.get(key, 0))
	return s / a.size()

static func maxof(a: Array, key: String) -> float:
	var m := 0.0
	for x in a:
		m = maxf(m, float(x.get(key, 0)))
	return m

static func minof(a: Array, key: String) -> float:
	var m := 1.0e12
	for x in a:
		m = minf(m, float(x.get(key, 0)))
	return m if not a.is_empty() else 0.0

# ------------------------------------------------------------------------------ run
func run() -> void:
	print("== load test: %d bots on %s, %.0f s window%s ==" % [bots_n, map_id, secs, " + rendering client" if with_client else ""])
	seed_data()
	start_server()
	await wait_s(1.5)
	# connect in waves so the ENet handshakes do not all time out together
	var t0 := Time.get_ticks_msec()
	var i := 0
	while Time.get_ticks_msec() - t0 < 90000:
		for k in 10:
			if i < bots.size():
				connect_bot(bots[i])
				i += 1
		for d in bots:
			handshake(d)
		poll_all()
		var ready := 0
		for d in bots:
			if d.in_game: ready += 1
			elif d.bot.net.peer == null and bots.find(d) < i:
				connect_bot(d)       # retry a failed connection
		if ready == bots.size():
			break
		if not OS.is_process_running(server_pid):
			printerr("server process exited")
			break
		await wait_s(0.1)
	var ready_n := 0
	for d in bots:
		if d.in_game: ready_n += 1
	print("bots in game: %d / %d (%.1f s)" % [ready_n, bots.size(), (Time.get_ticks_msec() - t0) / 1000.0])
	if with_client:
		if shots_dir != "":
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(shots_dir))
		start_client()
	# warm-up: bots already act, numbers are not recorded yet
	var warm_end := Time.get_ticks_msec() + int(warmup * 1000.0) + (6000 if with_client else 0)
	while Time.get_ticks_msec() < warm_end:
		var now := Time.get_ticks_msec()
		for d in bots:
			act(d, now)
		poll_all()
		await process_frame
	var srv_lines0 := read_lines(data_dir + "/server_perf.jsonl").size()
	var cli_lines0 := read_lines(data_dir + "/client_perf.jsonl").size()
	for d in bots:
		d.bytes_mark = d.bot.net.bytes_in
		d.rtts.clear()
		d.bot.inbox.clear()
	var w0 := Time.get_ticks_msec()
	var w_end := w0 + int(secs * 1000.0)
	var loop_frames := 0
	while Time.get_ticks_msec() < w_end:
		var now := Time.get_ticks_msec()
		for d in bots:
			act(d, now)
		poll_all()
		loop_frames += 1
		await process_frame
	var window_s := (Time.get_ticks_msec() - w0) / 1000.0
	var srv: Array = read_lines(data_dir + "/server_perf.jsonl").slice(srv_lines0)
	var cli: Array = read_lines(data_dir + "/client_perf.jsonl").slice(cli_lines0)
	var in_bytes := 0.0
	var rtt_all: Array = []
	var ents := 0.0
	for d in bots:
		in_bytes += d.bot.net.bytes_in - d.bytes_mark
		rtt_all.append_array(d.rtts)
		ents += d.bot.state.entities.size()
	rtt_all.sort()
	# bytes per message type (pre-compression payload), averaged per client and second
	var by_type := {}
	for d in bots:
		for m in d.bot.inbox:
			by_type[m["t"]] = int(by_type.get(m["t"], 0)) + var_to_bytes(m).size()
	for k in by_type:
		by_type[k] = snappedf(by_type[k] / maxf(1, ready_n) / window_s / 1024.0, 0.01)
	var cli_in_game: Array = cli.filter(func(l): return bool(l.get("in_game", false)))
	var res := {
		"bots": bots_n, "in_game": ready_n, "map": map_id, "window_s": snappedf(window_s, 0.1),
		"server_tick_avg_us": int(mean(srv, "tick_avg")), "server_tick_p95_us": int(mean(srv, "tick_p95")),
		"server_tick_max_us": int(maxof(srv, "tick_max")), "server_poll_avg_us": int(mean(srv, "poll_avg")),
		"server_out_kbps": snappedf(mean(srv, "out") / 1024.0, 0.1),
		"server_out_packets_s": int(mean(srv, "pk_out")),
		"per_client_in_kbps": snappedf(in_bytes / maxf(1, ready_n) / window_s / 1024.0, 0.01),
		"entities_known_avg": snappedf(ents / maxf(1, ready_n), 0.1),
		"rtt_median_ms": int(rtt_all[rtt_all.size() / 2]) if not rtt_all.is_empty() else -1,
		"rtt_p95_ms": int(rtt_all[int(rtt_all.size() * 0.95)]) if not rtt_all.is_empty() else -1,
		"server_wire_out_kbps": snappedf(mean(srv, "wire_out") / 1024.0, 0.1),
		"tool_loop_fps": snappedf(loop_frames / window_s, 0.1),
		"per_client_kbps_by_type": by_type,
	}
	if with_client:
		res["client_fps_avg"] = snappedf(mean(cli_in_game, "fps"), 0.1)
		res["client_fps_min"] = snappedf(minof(cli_in_game, "fps"), 0.1)
		res["client_frame_avg_ms"] = snappedf(mean(cli_in_game, "frame_avg_ms"), 0.01)
		res["client_frame_max_ms"] = snappedf(maxof(cli_in_game, "frame_max_ms"), 0.1)
		res["client_views_avg"] = snappedf(mean(cli_in_game, "views"), 0.1)
		res["client_in_kbps"] = snappedf(mean(cli_in_game, "in") / 1024.0, 0.01)
	print(JSON.stringify(res, "  "))
	if out_path != "":
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify(res, "  ") + "\n")
			f.close()
	for d in bots:
		d.bot.net.close()
	stop_all()
	quit(0 if ready_n == bots_n else 1)
