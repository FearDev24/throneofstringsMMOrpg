class_name ServerHost
extends Node
## Headless server entry point: config, logging, persistence, backups, network and the
## fixed-rate simulation tick. Start with:  godot --headless --path . -- --server
##
## CLI options (after "--"): --port=N --data-dir=PATH --no-dev --no-backup --quiet
##   --max-clients=N  --perf-log=PATH (one JSON line of tick/network cost per second)
##   --http-port=N --http-bind=ADDR (website API, WebApi; off unless a port is given)
##   --site-url=URL (public site address, for links in account e-mails)
##   --min-client-build=N (older client releases are told to download the new one)
##   --require-latest-client (only the newest client release may log in: public server)
##   --no-email-confirmation (local play: accounts log in without a confirmed e-mail)
##   --daily-save=HH:MM (UTC; the daily announced restart, public server)
##   --secure-port=N (encrypted login over DTLS, D-096; default the game port + 1, 0 = off)
##   --beta-reset=dry|apply (the launch reset, D-116: runs over the data dir and quits; use
##     `sudo strings-reset` on the VM: it needs the server stopped and archives everything first)
##   --require-secure-login (sign-up and login only over DTLS; the plain port tells older
##     clients to download the new version)

var gs: GameServer
var net: ServerNet
var web: WebApi = null
var log: ServerLog
var cfg: Configs.ServerConfig
var options := {}              # overrides (used by tests / tools)
var _acc_ms := 0.0
var _clock_ms := 0
var _last_stats_ms := 0
var perf: PerfMonitor = null   # --perf-log: tick/network sampling for tools/load_test.gd

static func parse_args(args: PackedStringArray) -> Dictionary:
	var o := {}
	for a in args:
		if a.begins_with("--port="): o["port"] = int(a.get_slice("=", 1))
		elif a.begins_with("--data-dir="): o["data_dir"] = a.get_slice("=", 1)
		elif a == "--no-dev": o["dev_mode"] = false
		elif a == "--gm-insecure-test": o["gm_insecure_test"] = true   # throw-away test servers only
		elif a == "--no-backup": o["backup_on_start"] = false
		elif a == "--quiet": o["quiet"] = true
		elif a.begins_with("--iterations="): o["password_iterations"] = int(a.get_slice("=", 1))
		elif a.begins_with("--max-clients="): o["max_clients"] = clampi(int(a.get_slice("=", 1)), 1, 4095)
		elif a.begins_with("--perf-log="): o["perf_log"] = a.get_slice("=", 1)
		elif a.begins_with("--http-port="): o["http_port"] = clampi(int(a.get_slice("=", 1)), 0, 65535)
		elif a.begins_with("--http-bind="): o["http_bind"] = a.get_slice("=", 1)
		elif a.begins_with("--site-url="): o["site_url"] = a.substr(11)
		elif a == "--require-latest-client": o["require_latest_client"] = true
		elif a.begins_with("--min-client-build="): o["min_client_build"] = maxi(0, int(a.get_slice("=", 1)))
		elif a.begins_with("--daily-save="): o["daily_save_utc"] = a.get_slice("=", 1)
		elif a == "--no-email-confirmation": o["require_email_confirmation"] = false   # local play only
		elif a.begins_with("--secure-port="): o["secure_port"] = clampi(int(a.get_slice("=", 1)), 0, 65535)
		elif a == "--require-secure-login": o["require_secure_login"] = true
		elif a.begins_with("--beta-reset="): o["beta_reset"] = a.get_slice("=", 1)
		elif a.begins_with("--payments="): o["payments_provider"] = a.get_slice("=", 1)   # fake: dev servers only
	return o

func _ready() -> void:
	if options.is_empty():
		options = parse_args(OS.get_cmdline_user_args())
	if not start():
		get_tree().quit(1)

func start() -> bool:
	cfg = Configs.make(Configs.ServerConfig, DefUtil.load_json(GameData.DATA_DIR + "server_config.json"))
	for k in options:
		if k in cfg:
			cfg.set(k, options[k])
	log = ServerLog.new()
	log.to_console = not options.get("quiet", false)
	log.open_file(cfg.log_file)
	log.info("core", "%s server starting (protocol v%d, dev_mode=%s)" % [Fe4rConst.GAME_NAME, Proto.VERSION, cfg.dev_mode])
	var data := GameData.get_instance()
	var errs := data.validate()
	if not errs.is_empty():
		for e in errs:
			log.error("data", e)
		log.error("core", "data validation failed; refusing to start")
		return false
	if cfg.backup_on_start:
		var b := PersistenceService.backup_dir(ProjectSettings.globalize_path(cfg.data_dir), cfg.backups_to_keep)
		if b.begins_with("!"):
			log.error("persist", "BACKUP FAILED: %s" % b.substr(1))
		elif b != "":
			log.info("persist", "backup created: %s" % b)
	var backend := PersistenceService.JsonFileBackend.new(ProjectSettings.globalize_path(cfg.data_dir))
	gs = GameServer.new(data, cfg, PersistenceService.new(backend, log), log)
	# announced restart reached zero: everyone is saved and gone; stop like a clean shutdown,
	# after the current tick (it is called from inside gs.tick)
	gs.quit_cb = func(): _quit_after_restart.call_deferred()
	if options.has("beta_reset"):
		# the launch reset (D-116): no network, no saving on the way out (the wiped guilds and
		# market are still in this GameServer's memory)
		var mode := str(options["beta_reset"])
		if not mode in ["dry", "apply"]:
			log.error("reset", "--beta-reset=dry or --beta-reset=apply")
			return false
		var rep := BetaReset.new(gs).run(mode == "apply")
		print("BETA_RESET_REPORT " + JSON.stringify(rep))
		gs = null
		log.close()
		get_tree().quit(0 if bool(rep.get("ok", false)) else 2)
		return true
	var moved := gs.player_sessions.migrate_saved_levels()
	if moved > 0:
		log.info("persist", "%d saved characters moved to the %s experience table" % [moved, data.combat.xp_curve])
	gs.announce.host = self               # Discord posts run as HTTP requests under this node
	gs.announce.on_start()
	net = ServerNet.new(gs)
	var sport := NetSecurity.secure_port(cfg.port) if cfg.secure_port < 0 else cfg.secure_port
	var tls: TLSOptions = null
	if sport > 0:
		var why: Array = []
		var dir := cfg.dtls_dir if cfg.dtls_dir != "" else ProjectSettings.globalize_path(cfg.data_dir).path_join("security")
		tls = NetSecurity.server_options(dir, sport, why)
		if tls == null:
			log.error("net", "encrypted login off: %s" % ", ".join(why))
	if tls == null and cfg.require_secure_login:
		log.error("net", "require_secure_login is on but there is no DTLS key: refusing to start")
		return false
	var err := net.start(cfg.port, cfg.max_clients, sport, tls)
	if err != OK:
		log.error("net", "cannot listen on port %d / %d (error %d)" % [cfg.port, sport, err])
		return false
	if cfg.http_port > 0:
		web = WebApi.new(gs, Mailer.new(cfg, log, self), SpoolPayments.new(gs, self))
		gs.email_confirm = web.send_confirmation
		gs.web_payments = web.payments
		if cfg.site_url == "":
			log.warn("mail", "site_url is empty: links in account e-mails will not work")
		var werr := web.start(cfg.http_port, cfg.http_bind)
		if werr != OK:
			log.error("net", "cannot listen for the website API on %s:%d (error %d)" % [cfg.http_bind, cfg.http_port, werr])
			return false
		log.info("net", "website API on http://%s:%d" % [cfg.http_bind, cfg.http_port])
	if str(options.get("perf_log", "")) != "":
		perf = PerfMonitor.new()
		if not perf.open(str(options["perf_log"])):
			log.warn("core", "cannot open perf log %s" % options["perf_log"])
			perf = null
		else:
			gs.profiling = true
	_clock_ms = Time.get_ticks_msec()
	gs.tick(_clock_ms)
	log.info("net", "listening on UDP port %d%s; data dir %s" % [cfg.port,
		(" and %d (DTLS%s)" % [net.secure_port(), ", required" if cfg.require_secure_login else ""]) if net.secure_port() > 0 else "",
		ProjectSettings.globalize_path(cfg.data_dir)])
	Engine.max_fps = 60
	return true

func _process(delta: float) -> void:
	if gs == null:
		return
	var t0 := Time.get_ticks_usec()
	net.poll()
	if web:
		web.poll()
	if perf:
		perf.add_poll(Time.get_ticks_usec() - t0)
	_acc_ms += delta * 1000.0
	var step := float(cfg.tick_ms)
	var guard := 0
	while _acc_ms >= step and guard < 5:
		_acc_ms -= step
		_clock_ms += cfg.tick_ms
		gs.tick(_clock_ms)
		if perf:
			perf.add_tick(gs.last_tick_cost_us)
		guard += 1
	if guard > 0:
		net.flush()
	if guard >= 5:
		_acc_ms = 0.0   # overloaded: drop backlog instead of spiralling
	if perf:
		perf.maybe_flush(gs, net)
	if _clock_ms - _last_stats_ms > 300000:
		_last_stats_ms = _clock_ms
		log.info("stats", "players=%d sessions=%d tick=%dus in=%dKB out=%dKB" % [gs.world.players.size(), gs.sessions.size(), gs.last_tick_cost_us, net.bytes_in / 1024, net.bytes_out / 1024])

func shutdown() -> void:
	if gs:
		gs.shutdown()
	if net:
		net.stop()
	if web:
		web.stop()
	if perf:
		perf.close()
	if log:
		log.close()

func _quit_after_restart() -> void:
	if gs:
		shutdown()
		gs = null
	get_tree().quit(0)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		if gs:
			shutdown()
			gs = null
