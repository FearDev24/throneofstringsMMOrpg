extends SceneTree
## Load test: N headless bots (the integration test's TestBot: real ClientNet + ClientState
## over real ENet) walk, fight and cast on one hunting map against the REAL server process.
## Records server tick cost, bandwidth per client and (with --client) the FPS of a real
## rendering client standing among the bots. Results: docs/PERFORMANCE.md.
##
##   godot --headless --path . --script res://tools/load_test.gd -- --bots=50 --secs=30
##   xvfb-run -s "-screen 0 1280x720x24" godot --headless --path . --script res://tools/load_test.gd \
##       -- --bots=50 --client --out=docs/performance/after_50.json
##   tools/load_test.sh before|after      (10, 50 and 100 bots with a client, as in the docs)
##
## Options: --bots=N --secs=S (measured window) --warmup=S --map=ID --port=N --seed=N
##   --out=PATH (JSON result) --client (launch a real client, needs a display)
##   --shots=DIR (16 client screenshots, 100 ms apart, needs --client)
##   --spread=N (bots start within N tiles of the observer; 0 = anywhere on the map)
##   --per-worker=N (bots per worker process, default 25) --client-args="a;b" (extra client args, ;-separated)
##   --dtls (bots log in over DTLS on the server's secure port, as the clients do since D-096)
##
## The coordinator writes every account and character to a throw-away data dir before the
## server starts (level 30, placed on the map), so no admin command is needed. It then starts
## the server, the worker processes (this script with --worker=i: one GDScript process cannot
## decode the traffic of 100 clients) and the optional client. Workers and coordinator share
## a wall-clock schedule: log in, warm up, measure `secs`, report. The server validates every
## intent exactly as in production; failed casts or blocked steps are part of the load.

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
var dtls := false          # --dtls: every bot connects over DTLS (the encrypted link, D-096)
var shots_dir := ""
var per_worker := 25
var client_args := ""
# worker mode
var worker := -1
var workers := 1
var data_dir := ""
var t_login := 0          # unix ms: every bot should be in game
var t_start := 0          # unix ms: measured window
var t_end := 0

var server_pid := -1
var client_pid := -1
var rng := RandomNumberGenerator.new()
var gd: GameData

class BotDriver extends RefCounted:
	var bot: TestBot
	var account := ""
	var char_name := ""
	var spells: Array = []
	var next_action_ms := 0
	var stop_walk_ms := 0
	var next_ping_ms := 0
	var stage := 0             # 0 connecting, 1 hello sent, 2 login sent, 3 enter sent, 4 in game
	var bytes_mark := 0
	var types_mark := {}
	var rtts: Array = []

func _initialize() -> void:
	Engine.max_fps = 120
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bots="): bots_n = clampi(int(a.get_slice("=", 1)), 1, 1000)
		elif a.begins_with("--secs="): secs = float(a.get_slice("=", 1))
		elif a.begins_with("--warmup="): warmup = float(a.get_slice("=", 1))
		elif a.begins_with("--map="): map_id = a.get_slice("=", 1)
		elif a.begins_with("--port="): port = int(a.get_slice("=", 1))
		elif a.begins_with("--seed="): seed_n = int(a.get_slice("=", 1))
		elif a.begins_with("--spread="): spread = int(a.get_slice("=", 1))
		elif a.begins_with("--out="): out_path = a.get_slice("=", 1)
		elif a == "--client": with_client = true
		elif a == "--dtls": dtls = true
		elif a.begins_with("--shots="): shots_dir = a.get_slice("=", 1)
		elif a.begins_with("--per-worker="): per_worker = maxi(1, int(a.get_slice("=", 1)))
		elif a.begins_with("--client-args="): client_args = a.substr(14)
		elif a.begins_with("--worker="): worker = int(a.get_slice("=", 1))
		elif a.begins_with("--workers="): workers = int(a.get_slice("=", 1))
		elif a.begins_with("--data-dir="): data_dir = a.get_slice("=", 1)
		elif a.begins_with("--t-login="): t_login = int(a.get_slice("=", 1))
		elif a.begins_with("--t-start="): t_start = int(a.get_slice("=", 1))
		elif a.begins_with("--t-end="): t_end = int(a.get_slice("=", 1))
	rng.seed = seed_n + maxi(0, worker) * 7919
	if worker >= 0:
		run_worker()
	else:
		run()

static func unix_ms() -> int:
	return int(Time.get_unix_time_from_system() * 1000.0)

# ------------------------------------------------------------------------------ seeding
func seed_data() -> void:
	gd = GameData.get_instance()
	data_dir = OS.get_user_data_dir() + "/load_test/run_%d_%d" % [bots_n, Time.get_ticks_msec()]
	DirAccess.make_dir_recursive_absolute(data_dir)
	var log := ServerLog.new()
	log.to_console = false
	var tmp := GameServer.new(gd, Configs.ServerConfig.new(), PersistenceService.new(PersistenceService.MemoryBackend.new(), log), log)
	var persist := PersistenceService.new(PersistenceService.JsonFileBackend.new(data_dir), log)
	var m: MapInstance = tmp.world.get_map(map_id)
	var free: Array[Vector2i] = []
	for y in m.h:
		for x in m.w:
			var q := Vector2i(x, y)
			if m.is_walkable(q) and not m.is_pz(q) and not m.teleports.has(q):
				free.append(q)
	var mid := Vector2i(m.w / 2, m.h / 2)
	var center := free[0]
	for q in free:
		if GridUtil.dist(q, mid) < GridUtil.dist(center, mid):
			center = q
	var near: Array = free
	if spread > 0:
		near = free.filter(func(q): return GridUtil.dist(q, center) <= spread)
	var vocs: Array = gd.vocation_order
	var pw_doc := PasswordHasher.hash_password(PW, 1000)
	for i in bots_n + 1:
		var acc := bot_account(i) if i < bots_n else "lt_observer"
		var name := bot_name(i) if i < bots_n else OBSERVER
		var voc: String = vocs[i % vocs.size()]
		var rec := tmp.auth.new_character_record(name, acc, voc)
		var pos: Vector2i = center if i == bots_n else near[rng.randi_range(0, near.size() - 1)]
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
	tmp.dispose()

static func bot_account(i: int) -> String:
	return "lt_bot%03d" % i

## Names must match config_character's rules (letters and spaces): "Bot Abc".
static func bot_name(i: int) -> String:
	var s := ""
	var n := i
	for _k in 3:
		s = char(97 + n % 26) + s
		n /= 26
	return "Bot " + s.capitalize()

static func spells_for(data: GameData, voc: String, level: int) -> Array:
	var out: Array = []
	var v: Defs.VocationDefinition = data.vocations[voc]
	for sid in v.spells:
		var s: Defs.SpellDefinition = data.spells[sid]
		if s.level_req <= level and s.type != "conjure" and s.group in ["attack", "heal", "support"]:
			out.append(sid)
	return out

# ------------------------------------------------------------------------------ coordinator
func start_server() -> void:
	var args := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--", "--server",
		"--port=%d" % port, "--data-dir=" + data_dir, "--no-backup", "--quiet", "--no-email-confirmation",
		"--max-clients=%d" % (bots_n + 16), "--perf-log=" + data_dir + "/server_perf.jsonl"]
	server_pid = OS.create_process(OS.get_executable_path(), args, false)

func start_client() -> void:
	var args := ["--path", ProjectSettings.globalize_path("res://"), "--resolution", "1280x720",
		"--log-file", data_dir + "/client.log", "--",
		"--client", "--port=%d" % port, "--auto=lt_observer:%s:%s" % [PW, OBSERVER],
		"--perf-log=" + data_dir + "/client_perf.jsonl"]
	if client_args != "":
		args.append_array(client_args.split(";", false))
	if shots_dir != "":
		# 16 frames, 100 ms apart, taken in the middle of the measured window
		var at := (t_start - unix_ms()) / 1000.0 + secs * 0.5
		var shots: Array = []
		for k in 16:
			# named by their time, as tools/anim_strip.py expects (f_12.300.png)
			shots.append("%s/f_%.3f.png@%.3f" % [ProjectSettings.globalize_path(shots_dir), at + k * 0.1, at + k * 0.1])
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(shots_dir))
		args.append("--shot=" + ",".join(shots))
	client_pid = OS.create_process(OS.get_executable_path(), args, false)

func start_workers(n: int) -> Array:
	var pids: Array = []
	for w in n:
		var args := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tools/load_test.gd", "--",
			"--worker=%d" % w, "--workers=%d" % n, "--bots=%d" % bots_n, "--port=%d" % port, "--seed=%d" % seed_n,
			"--data-dir=" + data_dir, "--t-login=%d" % t_login, "--t-start=%d" % t_start, "--t-end=%d" % t_end]
		if dtls:
			args.append("--dtls")
		pids.append(OS.create_process(OS.get_executable_path(), args, false))
	return pids

func run() -> void:
	var nw := ceili(float(bots_n) / per_worker)
	print("== load test: %d bots on %s in %d worker(s), %.0f s window%s%s ==" % [bots_n, map_id, nw, secs, " + rendering client" if with_client else "", " over DTLS" if dtls else ""])
	seed_data()
	start_server()
	var now := unix_ms()
	t_login = now + 4000 + bots_n * 60
	t_start = t_login + int(warmup * 1000.0) + (7000 if with_client else 0)
	t_end = t_start + int(secs * 1000.0)
	var pids := start_workers(nw)
	var client_started := false
	while true:
		if not client_started and with_client and unix_ms() >= t_login:
			client_started = true
			start_client()
		var alive := 0
		for p in pids:
			if OS.is_process_running(p): alive += 1
		if alive == 0 or unix_ms() > t_end + 60000:
			break
		await process_frame
	# ---- aggregate
	var srv: Array = read_lines(data_dir + "/server_perf.jsonl").filter(func(l): return int(l.get("unix_ms", 0)) >= t_start and int(l.get("unix_ms", 0)) <= t_end)
	var cli: Array = read_lines(data_dir + "/client_perf.jsonl").filter(func(l): return int(l.get("unix_ms", 0)) >= t_start and int(l.get("unix_ms", 0)) <= t_end and bool(l.get("in_game", false)))
	var in_game := 0
	var in_bytes := 0.0
	var ents := 0.0
	var rtt_all: Array = []
	var by_type := {}
	var loop_fps: Array = []
	for w in nw:
		var r = JSON.parse_string(FileAccess.get_file_as_string(data_dir + "/worker_%d.json" % w))
		if not (r is Dictionary):
			printerr("worker %d wrote no result" % w)
			continue
		in_game += int(r["in_game"])
		in_bytes += float(r["in_bytes"])
		ents += float(r["entities"])
		rtt_all.append_array(r["rtts"])
		loop_fps.append({"v": r["loop_fps"]})
		for k in r["by_type"]:
			by_type[k] = float(by_type.get(k, 0.0)) + float(r["by_type"][k])
	rtt_all.sort()
	var window_s := secs
	for k in by_type:
		by_type[k] = snappedf(by_type[k] / maxf(1, in_game) / window_s / 1024.0, 0.01)
	var res := {
		"bots": bots_n, "in_game": in_game, "map": map_id, "window_s": window_s, "workers": nw,
		"server_tick_avg_us": int(mean(srv, "tick_avg")), "server_tick_p95_us": int(mean(srv, "tick_p95")),
		"server_tick_max_us": int(maxof(srv, "tick_max")), "server_poll_avg_us": int(mean(srv, "poll_avg")),
		"server_ticks_per_s": snappedf(mean(srv, "ticks"), 0.1),
		"server_out_kbps": snappedf(mean(srv, "out") / 1024.0, 0.1),
		"server_wire_out_kbps": snappedf(mean(srv, "wire_out") / 1024.0, 0.1),
		"server_out_packets_s": int(mean(srv, "pk_out")),
		"per_client_in_kbps": snappedf(in_bytes / maxf(1, in_game) / window_s / 1024.0, 0.01),
		"per_client_kbps_by_type": by_type,
		"entities_known_avg": snappedf(ents / maxf(1, in_game), 0.1),
		"rtt_median_ms": int(rtt_all[rtt_all.size() / 2]) if not rtt_all.is_empty() else -1,
		"rtt_p95_ms": int(rtt_all[int(rtt_all.size() * 0.95)]) if not rtt_all.is_empty() else -1,
		"worker_loop_fps_min": snappedf(minof(loop_fps, "v"), 0.1),
	}
	var steps := {}
	for l in srv:
		for k in l.get("steps", {}):
			steps[k] = float(steps.get(k, 0.0)) + float(l["steps"][k]) / srv.size()
	for k in steps:
		steps[k] = int(steps[k])
	res["server_tick_steps_us"] = steps
	if with_client:
		res["client_fps_avg"] = snappedf(mean(cli, "fps"), 0.1)
		res["client_fps_min"] = snappedf(minof(cli, "fps"), 0.1)
		res["client_frame_avg_ms"] = snappedf(mean(cli, "frame_avg_ms"), 0.01)
		res["client_frame_max_ms"] = snappedf(maxof(cli, "frame_max_ms"), 0.1)
		res["client_draw_calls"] = snappedf(mean(cli, "draw_calls"), 0.1)
		res["client_views_avg"] = snappedf(mean(cli, "views"), 0.1)
		res["client_fx_nodes_avg"] = snappedf(mean(cli, "fx_nodes"), 0.1)
		res["client_in_kbps"] = snappedf(mean(cli, "in") / 1024.0, 0.01)
	print(JSON.stringify(res, "  "))
	if out_path != "":
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify(res, "  ") + "\n")
			f.close()
	if with_client:
		print("client log: ", data_dir + "/client.log")
	if client_pid > 0:
		OS.kill(client_pid)
	if server_pid > 0:
		OS.kill(server_pid)
	quit(0 if in_game == bots_n else 1)

# ------------------------------------------------------------------------------ worker
func run_worker() -> void:
	gd = GameData.get_instance()
	var bots: Array = []
	var vocs: Array = gd.vocation_order
	for i in range(worker, bots_n, workers):
		var d := BotDriver.new()
		d.bot = TestBot.new(bot_name(i))
		d.bot.keep_inbox = false
		d.account = bot_account(i)
		d.char_name = bot_name(i)
		d.spells = spells_for(gd, vocs[i % vocs.size()], 30)
		bots.append(d)
	var marked := false
	var frames := 0
	var t_frames0 := 0
	while unix_ms() < t_end:
		var now := Time.get_ticks_msec()
		for d in bots:
			if d.stage < 4:
				handshake(d)
			else:
				act(d, now)
			d.bot.poll()
		if not marked and unix_ms() >= t_start:
			marked = true
			t_frames0 = Time.get_ticks_msec()
			for d in bots:
				d.bytes_mark = d.bot.net.bytes_in
				d.types_mark = d.bot.net.bytes_by_type.duplicate()
				d.rtts.clear()
		if marked:
			frames += 1
		await process_frame
	var res := {"in_game": 0, "in_bytes": 0, "entities": 0, "rtts": [], "by_type": {},
		"loop_fps": frames / maxf(0.001, (Time.get_ticks_msec() - t_frames0) / 1000.0)}
	for d in bots:
		if d.stage < 4:
			continue
		res["in_game"] += 1
		res["in_bytes"] += d.bot.net.bytes_in - d.bytes_mark
		res["entities"] += d.bot.state.entities.size()
		res["rtts"].append_array(d.rtts)
		for k in d.bot.net.bytes_by_type:
			res["by_type"][k] = int(res["by_type"].get(k, 0)) + int(d.bot.net.bytes_by_type[k]) - int(d.types_mark.get(k, 0))
	var f := FileAccess.open(data_dir + "/worker_%d.json" % worker, FileAccess.WRITE)
	f.store_string(JSON.stringify(res))
	f.close()
	for d in bots:
		d.bot.net.close()
	quit(0)

## Login state machine (no per-bot awaits, so every bot logs in in parallel).
func handshake(d: BotDriver) -> void:
	var b := d.bot
	var now := Time.get_ticks_msec()
	match d.stage:
		0:
			if b.net.peer == null or now >= d.next_action_ms:
				d.next_action_ms = now + 3000       # retry if the handshake never completes
				if dtls:
					# the server leaves its certificate for local clients once it is up
					var tls := NetSecurity.client_options("127.0.0.1", port)
					if tls != null:
						b.net.connect_to("127.0.0.1", NetSecurity.secure_port(port), tls)
				else:
					b.net.connect_to("127.0.0.1", port)
			if b.net.is_connected_to_server():
				b.send({"t": Proto.C_HELLO, "v": Proto.VERSION})
				d.stage = 1
		1:
			if not b.state.server_info.is_empty():
				b.send({"t": Proto.C_LOGIN, "account": d.account, "password": PW})
				d.stage = 2
		2:
			if b.state.account != "":
				b.send({"t": Proto.C_ENTER, "name": d.char_name})
				d.stage = 3
		3:
			if b.state.in_game:
				d.stage = 4

## One bot's behaviour: walk in bursts, pick fights with nearby monsters (chase mode),
## cast its vocation's spells, tap-to-walk now and then, ping every 2 s.
func act(d: BotDriver, now: int) -> void:
	var b := d.bot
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

# ------------------------------------------------------------------------------ stats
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
	if a.is_empty():
		return 0.0
	var m := 1.0e12
	for x in a:
		m = minf(m, float(x.get(key, 0)))
	return m
