extends Node
## Client root: owns the connection, the state mirror, the world view and the UI.
## The client only sends intents and renders what the server says.
##
## Dev CLI (after "--"): --host=IP --port=N --auto=account:password[:character[:vocation]]
##   --register (create the account first). Handy for running several local clients.

var net := ClientNet.new()
var state := ClientState.new()
var ui: CanvasLayer
var ui_root: Control
var world: WorldView
var hud: GameHud
var screen: Control = null
var creds := {}
var _pending := ""               # "login" | "register"
var _want_character := ""
var _auto_vocation := ""
var _reconnecting := false
var _reconnect_attempts := 0
var _reconnect_at := 0
var _ping_acc := 0.0
var _overlay: Label
var cli_host := ""                # --host / --port override saved prefs on the login screen
var cli_port := 0
var _auto_session := false        # dev --auto sessions never overwrite the player's prefs
var _connect_deadline := 0

const PREFS := "user://client_prefs.cfg"

func _ready() -> void:
	get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	RenderingServer.set_default_clear_color(Color(0.05, 0.05, 0.07))
	ui = CanvasLayer.new()
	ui.layer = 10
	add_child(ui)
	ui_root = Control.new()
	ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.theme = UiKit.theme()
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(ui_root)
	_overlay = UiKit.label("", 10, UiKit.C_ACCENT)
	_overlay.visible = false
	net.connected.connect(_on_connected)
	net.disconnected.connect(_on_disconnected)
	net.message.connect(_on_message)
	state.error.connect(_on_error)
	state.login_ok.connect(_on_login_ok)
	state.characters_changed.connect(_on_characters_changed)
	state.logged_out.connect(_on_logged_out)
	show_login()
	_parse_cli()

func _parse_cli() -> void:
	var host := "127.0.0.1"
	var port := Fe4rConst.DEFAULT_PORT
	var auto := ""
	var register := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--host="):
			host = a.get_slice("=", 1)
			cli_host = host
		elif a.begins_with("--port="):
			port = int(a.get_slice("=", 1))
			cli_port = port
		elif a.begins_with("--auto="): auto = a.get_slice("=", 1)
		elif a == "--register": register = true
		elif a.begins_with("--shot="):
			_schedule_shots(a.get_slice("=", 1))
		elif a.begins_with("--say="):
			_schedule_says(a.substr(6))
		elif a.begins_with("--window="):
			var p := a.get_slice("=", 1).split(",")
			if p.size() == 2: get_window().position = Vector2i(int(p[0]), int(p[1]))
	# Debug builds only: user://dev_autologin.cfg ([login] host, port, account, password,
	# character, vocation, register, shots) lets devices/emulators log in unattended.
	if auto == "" and OS.is_debug_build():
		var c := ConfigFile.new()
		if c.load("user://dev_autologin.cfg") == OK:
			host = str(c.get_value("login", "host", host))
			port = int(c.get_value("login", "port", port))
			register = bool(c.get_value("login", "register", false))
			auto = "%s:%s:%s:%s" % [c.get_value("login", "account", ""), c.get_value("login", "password", ""),
				c.get_value("login", "character", ""), c.get_value("login", "vocation", "warrior")]
			var shots := str(c.get_value("login", "shots", ""))
			if shots != "":
				_schedule_shots(shots)
	if screen is Screens.LoginScreen and (cli_host != "" or cli_port != 0):
		screen.apply_defaults(default_login())
	if auto != "":
		_auto_session = true
		var parts := auto.split(":")
		if parts.size() >= 2:
			_want_character = parts[2] if parts.size() > 2 else ""
			_auto_vocation = parts[3] if parts.size() > 3 else "warrior"
			start_session(host, port, parts[0], parts[1], register)

## Dev: --shot=path1@sec1,path2@sec2[,quit@sec] saves real viewport screenshots.
func _schedule_shots(spec: String) -> void:
	for part in spec.split(","):
		var p := part.split("@")
		if p.size() != 2:
			continue
		var path := p[0]
		var t := float(p[1])
		get_tree().create_timer(t).timeout.connect(func():
			if path == "quit":
				get_tree().quit()
				return
			var img := get_viewport().get_texture().get_image()
			img.save_png(path)
			print("screenshot saved: ", path))

## Dev: --say="text@sec|text@sec" sends chat lines (admin commands, spell words);
## "!<window>" toggles a HUD window (e.g. !spellbook); "!target" targets the nearest monster.
func _schedule_says(spec: String) -> void:
	for part in spec.split("|"):
		var at := part.rfind("@")
		if at < 0:
			continue
		var line := part.substr(0, at)
		get_tree().create_timer(float(part.substr(at + 1))).timeout.connect(func():
			if not state.in_game:
				return
			if line == "!target":
				hud.target_next()
			elif line.begins_with("!drag "):
				_dev_drag(line.substr(6))
			elif line.begins_with("!tap "):
				var q := line.substr(5).split(",")
				_dev_mouse(Vector2(float(q[0]), float(q[1])), true)
				_dev_mouse(Vector2(float(q[0]), float(q[1])), false)
			elif line.begins_with("!"):
				hud.toggle_window(line.substr(1))
			else:
				send({"t": Proto.C_CHAT, "ch": "local", "text": line}))

## Dev: "!drag x1,y1>x2,y2" (window pixels) replays a real mouse drag through the input
## pipeline, so drag & drop is tested exactly like a player does it.
func _dev_drag(spec: String) -> void:
	var ab := spec.split(">")
	var p1 := ab[0].split(",")
	var p2 := ab[1].split(",")
	var a := Vector2(float(p1[0]), float(p1[1]))
	var b := Vector2(float(p2[0]), float(p2[1]))
	_dev_mouse(a, true)
	for i in range(1, 13):
		await get_tree().process_frame
		var mm := InputEventMouseMotion.new()
		mm.position = a.lerp(b, i / 12.0)
		mm.global_position = mm.position
		mm.relative = (b - a) / 12.0
		mm.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.warp_mouse(mm.position)
		Input.parse_input_event(mm)
	await get_tree().process_frame
	_dev_mouse(b, false)

func _dev_mouse(at: Vector2, pressed: bool) -> void:
	Input.warp_mouse(at)
	var mb := InputEventMouseButton.new()
	mb.position = at
	mb.global_position = at
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = pressed
	mb.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	Input.parse_input_event(mb)

## Login screen defaults: command line > saved prefs > built-in defaults.
func default_login() -> Dictionary:
	var d := load_prefs()
	if str(d.get("host", "")) == "": d["host"] = "127.0.0.1"
	if int(d.get("port", 0)) <= 0: d["port"] = Fe4rConst.DEFAULT_PORT
	if cli_host != "": d["host"] = cli_host
	if cli_port != 0: d["port"] = cli_port
	return d

func load_prefs() -> Dictionary:
	var c := ConfigFile.new()
	var out := {}
	if c.load(PREFS) == OK:
		for k in ["host", "port", "account"]:
			out[k] = c.get_value("login", k, "")
	return out

func _save_prefs() -> void:
	if _auto_session:
		return
	var c := ConfigFile.new()
	c.set_value("login", "host", creds.get("host", ""))
	c.set_value("login", "port", creds.get("port", Fe4rConst.DEFAULT_PORT))
	c.set_value("login", "account", creds.get("account", ""))   # never the password
	c.save(PREFS)

func _process(delta: float) -> void:
	net.poll()
	if _connect_deadline > 0 and Time.get_ticks_msec() > _connect_deadline and not net.is_connected_to_server() and not _reconnecting:
		_connect_deadline = 0
		net.close()
		_login_status("Could not reach server %s:%d. Is the server running? Check Server/Port." % [creds.get("host", "?"), int(creds.get("port", 0))])
	if state.in_game:
		_ping_acc += delta
		if _ping_acc > 2.0:
			_ping_acc = 0.0
			net.ping()
	if _reconnecting and Time.get_ticks_msec() >= _reconnect_at and not net.is_connected_to_server() and net.peer == null:
		_reconnect_attempts += 1
		if _reconnect_attempts > 10:
			_reconnecting = false
			_hide_overlay()
			_teardown_game()
			show_login("Connection lost.")
			return
		_show_overlay("Reconnecting... (%d)" % _reconnect_attempts)
		_reconnect_at = Time.get_ticks_msec() + 3000
		_pending = "login"
		net.connect_to(str(creds["host"]), int(creds["port"]))

func send(msg: Dictionary) -> void:
	net.send(msg)

# ---- session flow -----------------------------------------------------------------
func start_session(host: String, port: int, account: String, password: String, register: bool) -> void:
	creds = {"host": host, "port": port, "account": account, "password": password}
	_pending = "register" if register else "login"
	var err := net.connect_to(host, port)
	if err != OK:
		_login_status("Cannot connect (%d)." % err)
	else:
		_connect_deadline = Time.get_ticks_msec() + 5000

func _on_connected() -> void:
	_connect_deadline = 0
	send({"t": Proto.C_HELLO, "v": Proto.VERSION})

func _on_message(msg: Dictionary) -> void:
	var t := str(msg.get("t", ""))
	if t == Proto.S_HELLO_OK:
		if _pending == "register":
			send({"t": Proto.C_REGISTER, "account": creds["account"], "password": creds["password"]})
		elif _pending == "login":
			send({"t": Proto.C_LOGIN, "account": creds["account"], "password": creds["password"]})
	elif t == Proto.S_REGISTER_OK:
		_pending = "login"
		send({"t": Proto.C_LOGIN, "account": creds["account"], "password": creds["password"]})
	state.apply(msg)
	if t == Proto.S_ENTER_OK:
		_on_enter_ok()

func _on_error(code: String, text: String) -> void:
	if code == "account_taken" and _pending == "register":
		_pending = "login"
		send({"t": Proto.C_LOGIN, "account": creds["account"], "password": creds["password"]})
		return
	if screen is Screens.LoginScreen:
		screen.set_status(text)
	elif screen is Screens.CharacterScreen:
		screen.set_status(text)
	elif hud:
		hud.notify(text, "error")

func _on_login_ok(_msg: Dictionary) -> void:
	_save_prefs()
	_pending = ""
	if _reconnecting and _want_character != "":
		enter_world(_want_character)
		return
	if _want_character != "":
		var exists := false
		for c in state.characters:
			if str(c["name"]).to_lower() == _want_character.to_lower():
				exists = true
		if exists:
			enter_world(_want_character)
		else:
			send({"t": Proto.C_CREATE_CHAR, "name": _want_character, "vocation": _auto_vocation})
			show_characters()
		return
	show_characters()

func _on_characters_changed() -> void:
	if screen is Screens.CharacterScreen:
		screen.refresh()
		screen.set_status("")
	if _want_character != "" and not state.in_game:
		for c in state.characters:
			if str(c["name"]).to_lower() == _want_character.to_lower():
				enter_world(str(c["name"]))

func enter_world(name: String) -> void:
	_want_character = name
	send({"t": Proto.C_ENTER, "name": name})

func _on_enter_ok() -> void:
	_reconnecting = false
	_reconnect_attempts = 0
	_hide_overlay()
	if hud == null:
		_clear_screen()
		world = WorldView.new()
		add_child(world)
		world.setup(state)
		world.tile_tapped.connect(func(t): if hud: hud.on_tile_tapped(t))
		hud = GameHud.new()
		ui_root.add_child(hud)
		hud.setup(self)
	get_window().title = "%s — %s" % [Fe4rConst.GAME_NAME, str(state.me.get("name", ""))]

func _on_logged_out(msg: Dictionary) -> void:
	_teardown_game()
	_want_character = ""
	show_characters()
	if str(msg.get("reason", "")) == "offline_training" and screen is Screens.CharacterScreen:
		screen.set_status("You are resting at the Training Statue. Log in later to collect your offline training.")

func _on_disconnected() -> void:
	if state.in_game or _reconnecting:
		state.in_game = false
		_reconnecting = true
		_reconnect_at = Time.get_ticks_msec() + 1000
		_show_overlay("Connection lost. Reconnecting...")
		return
	_teardown_game()
	show_login("Disconnected from server.")

func back_to_login() -> void:
	_want_character = ""
	net.close()
	_teardown_game()
	show_login()

func set_friendly_target(id: int) -> void:
	state.friendly_target_id = id
	send({"t": Proto.C_FRIENDLY_TARGET, "id": id})

# ---- screens ------------------------------------------------------------------------
func _clear_screen() -> void:
	if screen:
		screen.queue_free()
		screen = null

func _place(c: Control) -> void:
	_clear_screen()
	screen = c
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(c)
	ui_root.add_child(center)
	c.tree_exiting.connect(func(): if is_instance_valid(center): center.queue_free())

func show_login(status := "") -> void:
	_place(Screens.LoginScreen.new(self))
	if status != "":
		screen.set_status(status)

func _login_status(t: String) -> void:
	if screen is Screens.LoginScreen:
		screen.set_status(t)

func show_characters() -> void:
	_place(Screens.CharacterScreen.new(self))

func _teardown_game() -> void:
	if hud:
		hud.queue_free()
		hud = null
	if world:
		world.queue_free()
		world = null
	state.in_game = false

func _show_overlay(t: String) -> void:
	if _overlay.get_parent() == null:
		ui_root.add_child(_overlay)
	_overlay.text = t
	_overlay.position = Vector2(ui_root.size.x / 2 - 90, 80)
	_overlay.visible = true

func _hide_overlay() -> void:
	_overlay.visible = false

func _unhandled_key_input(event: InputEvent) -> void:
	if hud and event is InputEventKey:
		if hud.handle_key(event):
			get_viewport().set_input_as_handled()
