extends Node
## Client root: owns the connection, the state mirror, the world view and the UI.
## The client only sends intents and renders what the server says.
##
## Dev CLI (after "--"): --e2e=res://tests/e2e/<scenario>.gd (debug builds) --host=IP --port=N --auto=account:password[:character[:vocation]]
##   --register (create the account first). Handy for running several local clients.
##   --cinematic (no HUD, closer camera) and --window-size=WxH: promo recordings (tools/promo/).

var net := ClientNet.new()
var state := ClientState.new()
var ui: CanvasLayer
var ui_root: Control
var world: WorldView
var hud: GameHud
var audio: AudioService          # client-only sound layer (D-048)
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
var _hello_v := Proto.VERSION      # protocol version offered in hello (steps down on a v1 server)
var newer_build := false           # the server knows a newer client release (hello_ok "build")
var remember_account := false      # "Remember account" on the login screen
## Own-character movement prediction (docs/PERFORMANCE.md): ui_prefs [net] predict, --no-predict.
var predict_moves := false       # off: prediction made the own character drift (tile moves stay server-paced)

const PREFS := "user://client_prefs.cfg"
const UI_PREFS := "user://ui_prefs.cfg"

## HUD layout, chosen by the player (Menu > HUD). Never switched automatically: on entering
## the game, if the detected device (PC / mobile) differs from the saved choice, the player
## is asked once per session whether to switch ("don't ask again" is remembered).
var hud_pref := ""                # mobile | pc ("" = not chosen yet -> mobile)
var hud_never_ask := false
var _hud_asked := false
var pc_layout := false
var world_box: SubViewportContainer = null   # PC layout: the map in its own clean frame
var world_vp: SubViewport = null
var _applied_ws := Vector2i.ZERO
## PC layout: whole-number zoom of the map inside its frame. The map is never stretched by a
## fraction; extra screen space goes to the window columns, like the classic desktop clients.
## Map size on screen, in real screen pixels per world pixel: always a WHOLE number (1, 2, 3),
## so every art pixel is the same square on screen (Art Pass 3.1, D-090; fractional zooms gave
## 1- and 2-px columns). The player picks it with the zoom buttons / Ctrl + mouse wheel; 0 =
## automatic (the largest whole zoom that shows the full 640 px wide view). A bigger zoom than
## that is allowed when a view of at least MAP_VIEW_MIN still fits: the map then shows fewer
## tiles instead of stretching (2x on 1366x768 shows about 33 x 18 tiles).
var map_zoom_pref := 0.0
var map_zoom_max := 1.0           # largest whole zoom the screen allows
var map_zoom_full := 1.0          # largest whole zoom that shows the full-width view (automatic)
const MAP_VIEW_MIN := Vector2i(432, 240)   # smallest map view a bigger zoom may leave (27 x 15 tiles; L8 C keeps two columns)
var map_zoom := 1.0               # the same zoom in UI (virtual) pixels, used for layout   # window size the PC scale was computed for
const WORLD_VIEW := Vector2i(640, 360)
## PC: the map's view grows down to fill the screen above a compact hotbar + chat (D-070), at
## the same whole-number zoom, so it shows more rows instead of stretching the pixels.
const PC_BOTTOM_MIN := 150          # virtual px kept under the map for the hotbar and the chat
const PC_VIEW_MAX_H := 504          # at most ~31 rows (the server sends 56)
var world_view_px := WORLD_VIEW
## Mobile interface size (Menu > Interface slider, UI prefs [hud] size): the root view is
## scaled by f * hud_scale, so text is drawn sharp at that size. Until the player picks a size
## the interface opens at its largest (easier to read and to adjust on a phone).
var hud_scale := 1.0
var hud_scale_auto := true
## Mobile map closeness (Menu > Interface "Camera"): real screen pixels per world pixel, a whole
## number so the pixel art stays sharp. 0 = automatic (about MOBILE_ROWS rows of tiles on screen).
var mobile_zoom_pref := 0
const MOBILE_ROWS := 15
var cinematic := false              # dev: --cinematic (promo videos): no HUD, closer camera

## Errors on this machine go to the server once a session (ErrorReporter, ClientErrorService).
var errors := ErrorReporter.new()
var _greeted := false

func _ready() -> void:
	OS.add_logger(errors)
	get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	# PC: the game opens filling the screen as a maximized window, so the title bar keeps the
	# minimize / restore / close buttons (F11: borderless full screen and back; --windowed keeps
	# a normal window, for tools)
	if not OS.has_feature("mobile") and not OS.get_cmdline_user_args().has("--windowed"):
		get_window().mode = Window.MODE_MAXIMIZED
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
	# the item card shows which set bonuses the worn equipment reaches (display only)
	state.changed.connect(func(what: String): if what == "inv": ItemTooltip.worn = state.inv.get("eq", {}))
	audio = AudioService.new()
	add_child(audio)
	audio.setup(self)
	var uc := ConfigFile.new()
	var lang := ""
	if uc.load(UI_PREFS) == OK:
		lang = str(uc.get_value("ui", Lang.PREFS_KEY, ""))
		hud_pref = str(uc.get_value("ui", "hud", ""))
		# "size" replaced "scale" (saved by older builds): those phones start at the largest size once
		hud_scale_auto = not uc.has_section_key("hud", "size")
		hud_scale = float(uc.get_value("hud", "size", 1.0))
		mobile_zoom_pref = int(uc.get_value("hud", "map_zoom", 0))
		hud_never_ask = bool(uc.get_value("ui", "never_ask", false))
		map_zoom_pref = float(uc.get_value("ui", "map_zoom", 0.0))
		predict_moves = bool(uc.get_value("net", "predict", false))
		UiKit.text_size = clampi(int(uc.get_value("ui", "text_size", 0)), 0, UiKit.TEXT_SIZES.size() - 1)
		CosmeticFx.set_view_mode(str(uc.get_value("fx", "cosmetics", "all")))     # D-092
		WorldView.shake_pct = int(uc.get_value("fx", "shake", 100)) if int(uc.get_value("fx", "shake", 100)) in [0, 35, 100] else 100
	if hud_pref not in ["mobile", "pc"]:
		hud_pref = ""
	# language (docs/LANGUAGES.md): the saved choice, else the system's; --lang= overrides it
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			lang = a.get_slice("=", 1)
		elif a == "--cinematic":
			# promo recordings (tools/promo/): the world fills the window, closer, with no HUD
			cinematic = true
			hud_pref = "mobile"
		elif a.begins_with("--window-size="):
			var wh := a.get_slice("=", 1).split("x")
			if wh.size() == 2:
				get_window().size = Vector2i(int(wh[0]), int(wh[1]))
		elif a.begins_with("--text-size="):             # tests: 0 normal, 1 large, 2 larger (not saved)
			UiKit.text_size = clampi(int(a.get_slice("=", 1)), 0, UiKit.TEXT_SIZES.size() - 1)
		elif a.begins_with("--lang-report="):
			Lang.report_path = a.get_slice("=", 1)
	Lang.set_language(lang if Lang.LANGS.has(lang) else Lang.default_language())
	get_window().size_changed.connect(_on_window_resized)
	state.fx.connect(func(m: Dictionary):
		if str(m.get("type", "")) == "level_up" and int(m.get("dst", 0)) == state.player_id:
			auto_screenshot("level_%d" % int(m.get("amount", 0))))
	show_login()
	_parse_cli()
	_check_version()

## Downloads (player builds) ask the website which client release is the newest as soon as
## they open, so an old copy shows its "new version" notice before anyone logs in (the game
## server tells it again on connect). --version-url=URL points the check elsewhere (tests).
func _check_version() -> void:
	var url := (Fe4rConst.SITE_URL + "/api/status") if Fe4rConst.player_build() else ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--version-url="):
			url = a.substr(14)
	if url == "":
		return
	var req := HTTPRequest.new()
	req.timeout = 8.0
	add_child(req)
	req.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray):
		req.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			return
		var j = JSON.parse_string(body.get_string_from_utf8())
		if j is Dictionary and int(j.get("client_build", 0)) > Fe4rConst.CLIENT_BUILD:
			newer_build = true
			if screen is Screens.LoginScreen:
				screen.show_update(false))
	if req.request(url) != OK:
		req.queue_free()

func _exit_tree() -> void:
	Lang.shutdown()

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
		elif a.begins_with("--gm-keyfile="):
			# test clients keep their GM key elsewhere, never in the owner's user:// key file
			GmKeyStore.path = a.get_slice("=", 1)
		elif a == "--no-predict":
			predict_moves = false
		elif a.begins_with("--perf-log="):
			var probe := PerfProbe.new()
			probe.gc = self
			if probe.open(a.get_slice("=", 1)):
				add_child(probe)
		elif a.begins_with("--window="):
			var p := a.get_slice("=", 1).split(",")
			if p.size() == 2: get_window().position = Vector2i(int(p[0]), int(p[1]))
		elif a.begins_with("--e2e=") and OS.is_debug_build():
			# end-to-end tests (tests/e2e): a scenario that plays through the real HUD
			var sc = load(a.get_slice("=", 1))
			if sc:
				var drv: Node = sc.new()
				drv.set("gc", self)
				add_child(drv)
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

## Dev: "!trace <sec>" prints the own character's drawn position every frame (movement checks).
var _trace_until := 0

func _trace_step() -> void:
	if _trace_until == 0 or Time.get_ticks_msec() > _trace_until or world == null:
		return
	var v = world.views.get(state.player_id)
	if v:
		print("TRACE %d %.1f %.1f %s look=%s" % [Time.get_ticks_msec(), v.position.x, v.position.y, v.tile, str(state.me.get("look", ""))])

## Dev: --say="text@sec|text@sec" sends chat lines (admin commands);
## "!<window>" toggles a HUD window (e.g. !spellbook); "!target" targets the nearest monster;
## "!tile x,y" taps a map tile (walk there, or talk to / attack / open what stands on it);
## "!gotit" closes the first-time tip on screen; "!type text" types into the focused field.
## "!tap", "!key" and "!type" also work before
## entering the game (login and character screens).
func _schedule_says(spec: String) -> void:
	for part in spec.split("|"):
		var at := part.rfind("@")
		if at < 0:
			continue
		var line := part.substr(0, at)
		get_tree().create_timer(float(part.substr(at + 1))).timeout.connect(func():
			# taps and typing also work on the login / character screens
			if line.begins_with("!type "):
				_dev_type(line.substr(6))
				return
			if not state.in_game and not (line.begins_with("!tap ") or line.begins_with("!key ")):
				return
			if not state.in_game and line.begins_with("!tap "):
				var q0 := line.substr(5).split(",")
				_dev_mouse(Vector2(float(q0[0]), float(q0[1])), true)
				_dev_mouse(Vector2(float(q0[0]), float(q0[1])), false)
				return
			if line.begins_with("!trace "):
				_trace_until = Time.get_ticks_msec() + int(float(line.substr(7)) * 1000.0)
			elif line == "!target":
				hud.target_next()
			elif line == "!dumpdock":
				print("DOCK scroll=", hud.dock_scroll.position, hud.dock_scroll.size, " dock=", hud.dock.size, " vs=", hud.get_viewport_rect().size)
				for c in hud.dock.get_children(): print("  ", c.name, " min=", c.get_combined_minimum_size(), " size=", c.size)
				print("LEFT scroll vis=", hud.dock_left_scroll.visible, " pos=", hud.dock_left_scroll.position, " size=", hud.dock_left_scroll.size, " geom=", hud._geom(), " windows=", hud.windows.keys())
				for c in hud.dock_left.get_children(): print("  L ", c.get("window_id"), " vis=", c.visible, " size=", c.size, " pos=", c.position)
				print("  dock_left pos=", hud.dock_left.position, " size=", hud.dock_left.size, " scroll_v=", hud.dock_left_scroll.scroll_vertical, " idx scroll=", hud.dock_left_scroll.get_index(), " idx bg=", hud.side_bg_left.get_index(), " bg vis=", hud.side_bg_left.visible, " modulate=", hud.dock_left_scroll.modulate, " global=", hud.dock_left.global_position)
			elif line == "!dumpwin":
				var wn := get_window()
				print("WIN size=", wn.size, " mode=", wn.mode, " css=", wn.content_scale_size, " csf=", wn.content_scale_factor, " stretch=", wn.content_scale_stretch, " aspect=", wn.content_scale_aspect, " vis=", get_viewport().get_visible_rect(), " final=", wn.get_final_transform(), " screen_scale=", DisplayServer.screen_get_scale(), " dpi=", DisplayServer.screen_get_dpi(), " ws_ds=", DisplayServer.window_get_size())
			elif line.begins_with("!zoom "):
				zoom_map(float(line.substr(6)))
			elif line == "!fullscreen":
				get_window().mode = Window.MODE_FULLSCREEN
			elif line.begins_with("!lang "):
				set_language(line.substr(6))         # same as the Menu / login buttons (saves the choice)
			elif line == "!maximize":
				get_window().mode = Window.MODE_MAXIMIZED
			elif line.begins_with("!size "):
				var wh := line.substr(6).split("x")
				get_window().size = Vector2i(int(wh[0]), int(wh[1]))
			elif line.begins_with("!drag "):
				_dev_drag(line.substr(6))
			elif line.begins_with("!rtap "):
				var q2 := line.substr(6).split(",")
				_dev_mouse(Vector2(float(q2[0]), float(q2[1])), true, MOUSE_BUTTON_RIGHT)
				_dev_mouse(Vector2(float(q2[0]), float(q2[1])), false, MOUSE_BUTTON_RIGHT)
			elif line.begins_with("!rune "):
				hud.use_rune(line.substr(6))
			elif line.begins_with("!hover "):
				var q3 := line.substr(7).split(",")
				var hp := Vector2(float(q3[0]), float(q3[1]))
				Input.warp_mouse(hp)
				var mm := InputEventMouseMotion.new()
				mm.position = hp
				mm.global_position = hp
				Input.parse_input_event(mm)
			elif line.begins_with("!key "):
				_dev_key(line.substr(5))
			elif line == "!gotit":
				for c in hud.get_children():
					if c is TutorialHud:
						c.close_tip()
			elif line.begins_with("!tile "):
				# the same as tapping that map tile: walk there, or talk / attack / open what is on it.
				# "!tile corpse" / "!tile npc:guide" / "!tile monster:<id>": the nearest one's tile
				var arg := line.substr(6)
				if arg.contains(","):
					var q4 := arg.split(",")
					hud.on_tile_tapped(Vector2i(int(q4[0]), int(q4[1])))
				else:
					var kinds := {"corpse": "c", "npc": "n", "monster": "m"}
					var kd := arg.get_slice(":", 0)
					var nm := ""
					if kd == "npc": nm = GameData.get_instance().npcs[arg.get_slice(":", 1)].name
					elif kd == "monster": nm = GameData.get_instance().monsters[arg.get_slice(":", 1)].name
					var eid := HintAnchors.nearest(hud, kinds.get(kd, "c"), nm)
					if eid != 0:
						var e: Dictionary = state.entities[eid]
						hud.on_tile_tapped(Vector2i(int(e["x"]), int(e["y"])))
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

func _dev_mouse(at: Vector2, pressed: bool, button := MOUSE_BUTTON_LEFT) -> void:
	Input.warp_mouse(at)
	var mb := InputEventMouseButton.new()
	mb.position = at
	mb.global_position = at
	mb.button_index = button
	mb.pressed = pressed
	mb.button_mask = (1 << (button - 1)) if pressed else 0
	Input.parse_input_event(mb)

## Dev: "!type text" types into the focused field, one key event per character.
func _dev_type(text: String) -> void:
	for ch in text:
		var k := InputEventKey.new()
		k.unicode = ch.unicode_at(0)
		k.pressed = true
		Input.parse_input_event(k)
		var up := k.duplicate()
		up.pressed = false
		Input.parse_input_event(up)

## Dev: "!key F5" presses and releases a key through the input pipeline.
## "!key X" taps a key; "!key down X" / "!key up X" hold and release it (walking needs a held key).
func _dev_key(name: String) -> void:
	var only := ""
	if name.begins_with("down "):
		only = "down"
		name = name.substr(5)
	elif name.begins_with("up "):
		only = "up"
		name = name.substr(3)
	var shift := name.to_lower().begins_with("shift+")     # "!key shift+Left": Shift held
	if shift:
		name = name.substr(6)
	for down in [true, false]:
		if (only == "down" and not down) or (only == "up" and down):
			continue
		var k := InputEventKey.new()
		k.shift_pressed = shift
		k.keycode = OS.find_keycode_from_string(name)
		k.physical_keycode = k.keycode
		k.pressed = down
		Input.parse_input_event(k)

# ---- HUD layout (mobile overlay / PC with panels around a clean map) --------------------
func _want_pc() -> bool:
	return hud_pref == "pc"

## The device the game is running on, for the opening suggestion only.
func detected_device() -> String:
	return "mobile" if OS.has_feature("mobile") else "pc"

func _maybe_ask_hud() -> void:
	if _hud_asked or hud_never_ask or hud == null:
		return
	_hud_asked = true
	var current := "pc" if pc_layout else "mobile"
	if detected_device() != current:
		hud.open_window("hud_choice", detected_device())

## Whole-number pixel scale, done by hand. The project uses the "fractional" stretch mode
## (Godot's "integer" mode computes the on-screen area when the window is resized and leaves
## black margins, e.g. a maximized 1920x1009 window showed a 1370x720 picture). Here the
## virtual screen is always the whole window divided by an integer factor f:
##   mobile: f = biggest that keeps at least 640x360 visible (the classic view);
##   PC:     f = biggest that keeps at least 900x480 (map + panels), so 2 on 1080p.
const HUD_SCALE_MIN := 0.8

## The largest interface size that still leaves a usable layout (480 x 270 virtual pixels: the
## battle list under the minimap stays clear of the action buttons).
func hud_scale_max() -> float:
	var ws := get_window().size
	var f := maxi(1, mini(ws.x / WORLD_VIEW.x, ws.y / WORLD_VIEW.y))
	return maxf(1.0, minf(ws.x / (f * 480.0), ws.y / (f * 270.0)))

## Mobile: the whole-number map scales the player can pick (real px per world px): from the
## classic 640x360 view up to about 9 rows of tiles.
func mobile_zoom_range() -> Vector2i:
	var ws := get_window().size
	var f := maxi(1, mini(ws.x / WORLD_VIEW.x, ws.y / WORLD_VIEW.y))
	return Vector2i(f, maxi(f, ws.y / (9 * Fe4rConst.TILE_SIZE)))

func mobile_map_scale() -> int:
	var r := mobile_zoom_range()
	if mobile_zoom_pref <= 0:
		return clampi(get_window().size.y / (MOBILE_ROWS * Fe4rConst.TILE_SIZE), r.x, r.y)
	return clampi(mobile_zoom_pref, r.x, r.y)

## Mobile camera zoom: the map's scale does not depend on the interface size.
func mobile_camera_zoom() -> float:
	return float(mobile_map_scale()) / float(get_tree().root.content_scale_factor)

## Menu > Interface "Camera" (mobile): closer (+1) or farther (-1); saved in the UI prefs.
func step_mobile_zoom(step: int) -> void:
	var r := mobile_zoom_range()
	mobile_zoom_pref = clampi(mobile_map_scale() + step, r.x, r.y)
	var uc := ConfigFile.new()
	uc.load(UI_PREFS)
	uc.set_value("hud", "map_zoom", mobile_zoom_pref)
	uc.save(UI_PREFS)
	if world and not pc_layout and not cinematic:
		world.camera.zoom = Vector2.ONE * mobile_camera_zoom()

## Menu > Interface slider (mobile): saves and applies the interface size.
func set_hud_scale(s: float) -> void:
	hud_scale = clampf(snappedf(s, 0.05), HUD_SCALE_MIN, hud_scale_max())
	hud_scale_auto = false
	var uc := ConfigFile.new()
	uc.load(UI_PREFS)
	uc.set_value("hud", "size", hud_scale)
	uc.save(UI_PREFS)
	_apply_scale()
	if hud:
		hud._layout()
		hud.call_deferred("_layout")

func _apply_scale() -> void:
	var root := get_tree().root
	var ws := get_window().size
	if ws.x <= 0 or ws.y <= 0:
		return      # minimized
	var base := Vector2i(1280, 700) if pc_layout else (Vector2i(480, 270) if cinematic else WORLD_VIEW)
	var f := maxi(1, mini(ws.x / base.x, ws.y / base.y))
	root.content_scale_size = ws
	if not pc_layout and not cinematic:
		hud_scale = hud_scale_max() if hud_scale_auto else clampf(hud_scale, HUD_SCALE_MIN, hud_scale_max())
		root.content_scale_factor = f * hud_scale
		if world:
			world.camera.zoom = Vector2.ONE * mobile_camera_zoom()
	else:
		root.content_scale_factor = f
		if world:
			world.camera.zoom = Vector2.ONE
	_applied_ws = ws
	var v := Vector2i(ws.x / f, ws.y / f)
	# PC: a whole map zoom that still leaves room for one window column and the chat
	map_zoom = 1.0
	if pc_layout:
		var full := 1
		var cols_w := GameHud.pc_reserve(v.x)        # L8 C: a window column on each side of the map
		while WORLD_VIEW.x * (full + 1) / f + cols_w <= v.x and WORLD_VIEW.y * (full + 1) / f + 150 <= v.y:
			full += 1
		var top := full
		while (v.x - cols_w) * f / (top + 1) >= MAP_VIEW_MIN.x and (v.y - 22 - PC_BOTTOM_MIN) * f / (top + 1) >= MAP_VIEW_MIN.y:
			top += 1
		map_zoom_full = full
		map_zoom_max = top
		var real := full if map_zoom_pref <= 0 else clampi(roundi(map_zoom_pref), 1, top)
		map_zoom = float(real) / f
		var cols := mini(WORLD_VIEW.x, floori((v.x - cols_w) / map_zoom))
		var rows := floori((v.y - 22 - PC_BOTTOM_MIN) / map_zoom)
		var min_rows := WORLD_VIEW.y if real <= full else MAP_VIEW_MIN.y
		world_view_px = Vector2i(cols - cols % 2, clampi(rows, min_rows, PC_VIEW_MAX_H))
	else:
		world_view_px = WORLD_VIEW

func _build_hud() -> void:
	if hud:
		hud.queue_free()
	# PC: bigger text (the UI is 1x there) and names drawn by the HUD at screen resolution
	# PC text (D-078/D-080): 12 px floor on 1366x768; the interface stays 1x up to 1279 px of
	# height, so taller screens get bigger text (1080p: 14 px floor, 15 px body)
	var vh := float(get_window().size.y) / maxf(1.0, get_tree().root.content_scale_factor)
	UiKit.text_boost = (4 + (2 if vh >= 1000.0 else (1 if vh >= 860.0 else 0))) if pc_layout else 0
	ui_root.theme = UiKit.theme()
	EntityView.names_in_ui = pc_layout
	if world:
		for v in world.views.values():
			v.queue_redraw()
	hud = GameHud.new()
	hud.pc = pc_layout
	ui_root.add_child(hud)
	hud.setup(self)
	# guided start and first-time tips, over the HUD in both layouts (docs/ONBOARDING.md)
	var tut := TutorialHud.new()
	hud.add_child(tut)
	tut.setup(self)
	hud.visible = not cinematic
	_place_world()

## Mobile: the world renders straight into the window. PC: into a SubViewport shown in a
## frame at the left of the screen, with nothing drawn over the map.
func _place_world() -> void:
	if world == null:
		return
	if pc_layout:
		if world_box == null:
			world_box = SubViewportContainer.new()
			world_box.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			world_box.mouse_filter = Control.MOUSE_FILTER_STOP
			world_vp = SubViewport.new()
			world_vp.size = world_view_px
			world_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
			world_vp.snap_2d_transforms_to_pixel = true
			world_vp.snap_2d_vertices_to_pixel = true
			world_vp.handle_input_locally = true
			world_box.add_child(world_vp)
			ui_root.add_child(world_box)
			ui_root.move_child(world_box, 0)
		if world.get_parent() != world_vp:
			world.get_parent().remove_child(world)
			world_vp.add_child(world)
		# the view is scaled as a whole, by a whole number of screen pixels per art pixel
		world_box.stretch = false
		world_vp.size = world_view_px
		world_box.size = Vector2(world_view_px)
		world_box.scale = Vector2(map_zoom, map_zoom)
		world_box.position = hud.world_rect().position
	else:
		if world.get_parent() != self:
			world.get_parent().remove_child(world)
			add_child(world)
		if world_box:
			world_box.queue_free()
			world_box = null
			world_vp = null
	# mobile: the camera zooms out by the interface size, so the map keeps its pixel scale
	world.camera.zoom = Vector2.ONE * mobile_camera_zoom() if (not pc_layout and not cinematic) else Vector2.ONE
	world.camera.make_current()

## Resizing or maximizing never changes the HUD; the PC layout only re-computes its scale.
func _on_window_resized() -> void:
	if world == null or not pc_layout:
		return
	_apply_scale()
	if hud:
		hud.call_deferred("_layout")
	call_deferred("_place_world")

## PC: change the map size by `step` real pixels per world pixel (saved in the UI prefs).
func zoom_map(step: float) -> void:
	if not pc_layout or world == null:
		return
	var cur := roundi(map_zoom * float(get_tree().root.content_scale_factor))
	map_zoom_pref = float(clampi(cur + (1 if step > 0 else -1), 1, int(map_zoom_max)))
	var uc := ConfigFile.new()
	uc.load(UI_PREFS)
	uc.set_value("ui", "map_zoom", map_zoom_pref)
	uc.save(UI_PREFS)
	_apply_scale()
	if hud:
		hud._layout()
	_place_world()

func _input(event: InputEvent) -> void:
	# F11: borderless full screen <-> maximized window with its title bar (PC)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11 and not OS.has_feature("mobile"):
		var w := get_window()
		w.mode = Window.MODE_MAXIMIZED if w.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
		get_viewport().set_input_as_handled()
		return
	# Ctrl + mouse wheel resizes the map (PC layout)
	if pc_layout and event is InputEventMouseButton and event.pressed and event.ctrl_pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_map(1.0); get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_map(-1.0); get_viewport().set_input_as_handled()

## Changes the game language and remembers it. Every text on screen follows at once (Godot
## re-reads its translations); windows built from formatted text are rebuilt.
func set_language(code: String) -> void:
	Lang.set_language(code)
	var uc := ConfigFile.new()
	uc.load(UI_PREFS)
	uc.set_value("ui", Lang.PREFS_KEY, Lang.current)
	uc.save(UI_PREFS)
	if hud:
		for w in hud.windows.values():                # windows that built formatted text
			if is_instance_valid(w) and w.has_method("refresh"):
				w.refresh()
	elif screen is Screens.LoginScreen:
		# rebuilt in the new language: keep what the player typed, the box and the notice
		var acc: String = screen.account.text
		var rem: bool = screen.remember.button_pressed
		show_login()
		screen.account.text = acc
		screen.remember.button_pressed = rem
		if newer_build:
			screen.show_update(false)
	elif screen is Screens.CharacterScreen:
		show_characters()

func set_hud_pref(p: String, never_ask := false) -> void:
	hud_pref = p
	if never_ask:
		hud_never_ask = true
	var uc := ConfigFile.new()
	uc.load(UI_PREFS)
	uc.set_value("ui", "hud", p)
	uc.set_value("ui", "never_ask", hud_never_ask)
	uc.save(UI_PREFS)
	if world and _want_pc() != pc_layout:
		_switch_layout()

## Menu > Interface > Cosmetic effects (D-092): which players' cosmetics are drawn; saved.
func set_cosmetic_view(m: String) -> void:
	CosmeticFx.set_view_mode(m)
	var uc := ConfigFile.new()
	uc.load(UI_PREFS)
	uc.set_value("fx", "cosmetics", CosmeticFx.view_mode)
	uc.save(UI_PREFS)

## Menu > Interface > Camera shake: 100, 35 or 0 percent of the bosses' camera shake; saved.
func set_camera_shake(pct: int) -> void:
	WorldView.shake_pct = pct if pct in [0, 35, 100] else 100
	var uc := ConfigFile.new()
	uc.load(UI_PREFS)
	uc.set_value("fx", "shake", WorldView.shake_pct)
	uc.save(UI_PREFS)

## Menu > Interface > Text size (D-078): saved in the UI prefs; the HUD is rebuilt with the
## new sizes (windows reopen at the new size).
func set_text_size(n: int) -> void:
	n = clampi(n, 0, UiKit.TEXT_SIZES.size() - 1)
	if n == UiKit.text_size:
		return
	UiKit.text_size = n
	var uc := ConfigFile.new()
	uc.load(UI_PREFS)
	uc.set_value("ui", "text_size", n)
	uc.save(UI_PREFS)
	ui_root.theme = UiKit.theme()
	if world:
		_switch_layout()
		await get_tree().process_frame
		await get_tree().process_frame
		if hud:
			hud.open_window("interface")       # back where the player was choosing

## Switch in two steps: apply the new screen scale, wait one frame so the window's
## stretch/input transform is up to date, then rebuild the HUD and the map frame.
func _switch_layout() -> void:
	pc_layout = _want_pc()
	_apply_scale()
	await get_tree().process_frame
	if world:
		_build_hud()
		# swallow the rest of the click that triggered the switch (and any click already in
		# flight) so it cannot land on whatever control now sits under the pointer
		var guard := Control.new()
		guard.set_anchors_preset(Control.PRESET_FULL_RECT)
		guard.mouse_filter = Control.MOUSE_FILTER_STOP
		ui_root.add_child(guard)
		get_tree().create_timer(0.35).timeout.connect(guard.queue_free)

## Map tile under a point of the UI (root) viewport, in either layout.
func world_tile_at(root_pos: Vector2) -> Vector2i:
	if pc_layout and world_box:
		return world.screen_to_tile((root_pos - world_box.position) / float(map_zoom))
	return world.screen_to_tile(root_pos)

## Level-up souvenir: a screenshot saved to user://screenshots (like the classic client).
var _shot_tag := ""                # a burst of level-ups saves one picture (the last level)
func auto_screenshot(tag: String) -> void:
	var busy := _shot_tag != ""
	_shot_tag = tag
	if busy:
		return
	await get_tree().create_timer(0.5).timeout      # let the level-up effect show
	await RenderingServer.frame_post_draw
	tag = _shot_tag
	_shot_tag = ""
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var t := Time.get_datetime_string_from_system().replace(":", "-")
	var path := "user://screenshots/%s_%s.png" % [tag, t]
	get_viewport().get_texture().get_image().save_png(path)
	if hud:
		hud.notify("Screenshot saved: %s" % ProjectSettings.globalize_path(path).get_file())

## Login screen defaults: command line > saved prefs > built-in defaults.
func default_login() -> Dictionary:
	var d := load_prefs()
	if str(d.get("host", "")) == "": d["host"] = Fe4rConst.default_host()
	if int(d.get("port", 0)) <= 0: d["port"] = Fe4rConst.DEFAULT_PORT
	if Fe4rConst.player_build():
		# no Server/Port fields there: a saved address could not be fixed by the player
		d["host"] = Fe4rConst.PUBLIC_HOST
		d["port"] = Fe4rConst.DEFAULT_PORT
	if cli_host != "": d["host"] = cli_host
	if cli_port != 0: d["port"] = cli_port
	return d

func load_prefs() -> Dictionary:
	var c := ConfigFile.new()
	var out := {}
	if c.load(PREFS) == OK:
		for k in ["host", "port"]:
			out[k] = c.get_value("login", k, "")
		# the account comes back only when the player ticked "Remember account"
		out["remember"] = c.get_value("login", "remember", false) == true
		if out["remember"]:
			out["account"] = str(c.get_value("login", "account", ""))
	return out

func _save_prefs() -> void:
	if _auto_session:
		return
	var c := ConfigFile.new()
	if Fe4rConst.player_build():
		# downloads always use the public server: keep the address a dev run saved on this PC
		var old := ConfigFile.new()
		if old.load(PREFS) == OK:
			for k in ["host", "port"]:
				if old.has_section_key("login", k):
					c.set_value("login", k, old.get_value("login", k))
	else:
		c.set_value("login", "host", creds.get("host", ""))
		c.set_value("login", "port", creds.get("port", Fe4rConst.DEFAULT_PORT))
	# the account only when asked, and never a GM account; never the password
	if remember_account and not state.gm_capable:
		c.set_value("login", "remember", true)
		c.set_value("login", "account", creds.get("account", ""))
	c.save(PREFS)

func _process(delta: float) -> void:
	net.poll()
	_trace_step()
	if _greeted and net.is_connected_to_server():
		for r in errors.take():
			send({"t": Proto.C_CLIENT_ERROR, "m": r["m"], "at": r["at"], "cb": Fe4rConst.CLIENT_BUILD, "os": OS.get_name()})
	# PC layout: follow the real window size every frame (fullscreen / maximize transitions
	# report their final size late), so the layout always fills the window unstretched.
	var ws := get_window().size
	if ws != _applied_ws and ws.x > 0 and ws.y > 0:
		_apply_scale()
		if hud:
			hud.call_deferred("_layout")
		if pc_layout and world:
			call_deferred("_place_world")
	if _connect_deadline > 0 and Time.get_ticks_msec() > _connect_deadline and not net.is_connected_to_server() and not _reconnecting:
		_connect_deadline = 0
		net.close()
		_login_status("Could not reach server %s:%d. Is the server running? Check Server/Port." % [creds.get("host", "?"), int(creds.get("port", 0))])
	if state.in_game:
		_ping_acc += delta
		if _ping_acc > 2.0:
			_ping_acc = 0.0
			net.ping()
			if world and net.last_rtt_ms >= 0:
				world.predictor.rtt_ms = clampi(net.last_rtt_ms, 20, 2000)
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
		_connect(str(creds["host"]), int(creds["port"]))

## D-096: a server whose certificate this client pins is reached over DTLS on its secure port
## (the public server always; a server on this computer once it has run); any other server on
## its plain port, as before.
func _connect(host: String, port: int) -> Error:
	var tls := NetSecurity.client_options(host, port)
	if tls != null:
		return net.connect_to(host, NetSecurity.secure_port(port), tls)
	return net.connect_to(host, port)

func send(msg: Dictionary) -> void:
	net.send(msg)

# ---- session flow -----------------------------------------------------------------
func start_session(host: String, port: int, account: String, password: String, register: bool, email := "") -> void:
	creds = {"host": host, "port": port, "account": account, "password": password, "email": email}
	_pending = "register" if register else "login"
	var err := _connect(host, port)
	if err != OK:
		_login_status("Cannot connect (%d)." % err)
	else:
		_connect_deadline = Time.get_ticks_msec() + 5000

func _on_connected() -> void:
	_connect_deadline = 0
	_greeted = false                         # reports wait for this connection's hello
	_hello_v = Proto.VERSION
	send({"t": Proto.C_HELLO, "v": _hello_v, "cb": Fe4rConst.CLIENT_BUILD})

func _on_message(msg: Dictionary) -> void:
	var t := str(msg.get("t", ""))
	if t == Proto.S_HELLO_OK:
		_greeted = true
		# the server knows a newer client release: offer the download (playing still works)
		newer_build = int(msg.get("build", 0)) > Fe4rConst.CLIENT_BUILD
		if newer_build and screen is Screens.LoginScreen:
			screen.show_update(false)
		if _pending == "register":
			send({"t": Proto.C_REGISTER, "account": creds["account"], "password": creds["password"], "email": str(creds.get("email", ""))})
		elif _pending == "login":
			send({"t": Proto.C_LOGIN, "account": creds["account"], "password": creds["password"]})
	elif t == Proto.S_REGISTER_OK:
		if bool(msg.get("confirm", false)):
			# D-096: the account plays once its e-mail is confirmed; the password is not kept
			_pending = ""
			creds["password"] = ""
			net.close()
			if screen is Screens.LoginScreen:
				screen.registered(str(msg.get("email", "")))
			return
		_pending = "login"
		send({"t": Proto.C_LOGIN, "account": creds["account"], "password": creds["password"]})
	state.apply(msg)
	if t == Proto.S_ENTER_OK:
		_on_enter_ok()

func _on_error(code: String, text: String) -> void:
	if code == "version" and _hello_v > Proto.MIN_VERSION:
		# an older server: speak its version (v1 = full states, no partial updates)
		_hello_v -= 1
		send({"t": Proto.C_HELLO, "v": _hello_v, "cb": Fe4rConst.CLIENT_BUILD})
		return
	if code == "kicked":
		# the server sent us off on purpose (restart, another login): no reconnecting, back to
		# the login screen with its reason
		_want_character = ""
		_reconnecting = false
		state.in_game = false
		net.close()
		_teardown_game()
		show_login(text)
		return
	if code == "update" and screen is Screens.LoginScreen:
		screen.set_status("")
		screen.show_update(true)
		return
	if code == "register_on_site":
		# Public servers take new accounts only on the website (e-mail confirmation).
		OS.shell_open(Fe4rConst.SITE_URL + "/#conta")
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
		if state.deleted_character != "":
			screen.set_status(Lang.tf("%s was deleted.", state.deleted_character), true)
		elif not state.renamed_character.is_empty():
			screen.selected = str(state.renamed_character["to"])
			screen.refresh()
			screen.set_status(Lang.tf("%s is now called %s.", [state.renamed_character["from"], state.renamed_character["to"]]), true)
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
		_show_backdrop(false)
		world = WorldView.new()
		world.predictor.enabled = predict_moves
		world.predictor.tick_ms = state.tick_ms
		world.predictor.diagonal_mult = GameData.get_instance().combat.diagonal_step_multiplier
		EntityView.tick_ms = state.tick_ms
		add_child(world)
		world.setup(state)
		world.tile_tapped.connect(func(t): if hud: hud.on_tile_tapped(t))
		world.tile_looked.connect(func(t): if hud: hud.look_at_tile(t))
		pc_layout = _want_pc()
		_apply_scale()
		_build_hud()
		call_deferred("_maybe_ask_hud")
		if state.arrival and not cinematic:
			# Chapter I: the crossing through the Great Portal, once (docs/CHAPTER_1.md)
			state.arrival = false
			var scene := ArrivalScene.new()
			hud.add_child(scene)
			scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			WhatsNewWindow.mark_seen()              # a new player has nothing to catch up on
		elif WhatsNewWindow.unseen() and not cinematic:
			hud.call_deferred("open_window", "whatsnew")   # once after an update (D-074)
	else:
		hud.resync_input()          # reconnected: the joystick / keys may still be held
	get_window().title = "%s — %s" % [Fe4rConst.GAME_NAME, str(state.me.get("name", ""))]

func _on_logged_out(msg: Dictionary) -> void:
	_teardown_game()
	_want_character = ""
	show_characters()
	if str(msg.get("reason", "")) == "offline_training" and screen is Screens.CharacterScreen:
		screen.set_status("You are resting at the Training Statue. Log in later to collect your offline training.")

func _on_disconnected() -> void:
	_greeted = false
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

## Pre-game backdrop: a render of Hollowmere (tools/render_backdrop.gd), dimmed.
var _backdrop: TextureRect = null
## Login and lobby backdrop: the key art (tools/art/key_art.py); the city render as a fallback.
const BACKDROP := "res://assets/ui/key_art.png"
const BACKDROP_OLD := "res://assets/ui/login_bg.png"

## The backdrop art at a WHOLE-number scale (2x on 1366x768 and 1080p), centred and cropped to
## cover the screen: every art pixel the same size (a 1.42x stretch mixed 1- and 2-pixel columns;
## art review 2026-10-22).
class PixelCover extends TextureRect:
	var art: Texture2D
	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()
	func _draw() -> void:
		if art == null:
			return
		var src := Vector2(art.get_width(), art.get_height())
		var k := maxf(1.0, ceilf(maxf(size.x / src.x, size.y / src.y)))
		var sz := src * k
		draw_texture_rect(art, Rect2(((size - sz) * 0.5).round(), sz), false)

func _show_backdrop(on: bool) -> void:
	if not on:
		if _backdrop:
			_backdrop.queue_free()
			_backdrop = null
		return
	var art := BACKDROP if ResourceLoader.exists(BACKDROP) else BACKDROP_OLD
	if _backdrop or not ResourceLoader.exists(art):
		return
	var cover := PixelCover.new()
	cover.art = load(art)
	_backdrop = cover
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_backdrop.modulate = Color(0.8, 0.8, 0.86) if art == BACKDROP else Color(0.42, 0.42, 0.5)   # the key art is already lit
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# vignette: the edges fade to night so the logo and the panel stand out
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0))
	g.set_color(1, Color(0.02, 0.01, 0.04, 0.97))
	g.add_point(0.45, Color(0.02, 0.01, 0.04, 0.3))
	var vt := GradientTexture2D.new()
	vt.gradient = g
	vt.fill = GradientTexture2D.FILL_RADIAL
	vt.fill_from = Vector2(0.5, 0.45)
	vt.fill_to = Vector2(1.0, 1.0)
	var vig := TextureRect.new()
	vig.texture = vt
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vig.stretch_mode = TextureRect.STRETCH_SCALE
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(_backdrop)
	ui_root.move_child(_backdrop, 0)
	ui_root.add_child(vig)
	ui_root.move_child(vig, 1)
	_backdrop.tree_exiting.connect(vig.queue_free)

func _place(c: Control) -> void:
	_clear_screen()
	_show_backdrop(world == null)
	screen = c
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# the game's logo above the login and character screens, the version under them
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(Screens.logo())
	col.add_child(c)
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var ver := UiKit.label("Beta · build %d" % Fe4rConst.CLIENT_BUILD, 7, Color(0.62, 0.6, 0.68))
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(ver)
	col.add_child(Screens.discord_button())
	center.add_child(col)
	ui_root.add_child(center)
	c.tree_exiting.connect(func(): if is_instance_valid(center): center.queue_free())
	# a screen taller or wider than the view (the character screen on a phone, with the large
	# interface size) is shrunk as a whole to fit, never cut
	# (containers reset their children's scale, so the centring box itself is scaled)
	center.set_anchors_preset(Control.PRESET_TOP_LEFT)
	# a lambda per screen: bound copies of one method compare equal, so the next screen's
	# connect was refused ("already connected") and the old one's disconnect failed
	var fit := func(): _fit_screen(center, col)
	col.resized.connect(fit)
	ui_root.resized.connect(fit)
	center.tree_exiting.connect(func(): if ui_root.resized.is_connected(fit): ui_root.resized.disconnect(fit))
	fit.call()

## Scales a lobby screen down until it fits inside the view (with a margin), centred.
func _fit_screen(center: Control, col: Control) -> void:
	if not is_instance_valid(center) or not is_instance_valid(col):
		return
	var view := ui_root.size
	var need := col.get_combined_minimum_size() + Vector2(8, 8)
	var s := 1.0
	if need.x > 0 and need.y > 0 and view.x > 0 and view.y > 0:
		s = minf(1.0, minf(view.x / need.x, view.y / need.y))
	center.position = Vector2.ZERO
	center.scale = Vector2(s, s)
	center.size = view / s

## PC dev tool: the map editor replaces the client scene; its Exit button comes back here.
func open_map_editor() -> void:
	net.close()
	Engine.set_meta("map_editor_from_game", true)
	get_tree().change_scene_to_file("res://editor/map_editor.tscn")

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
	if world_box:
		world_box.queue_free()
		world_box = null
		world_vp = null
	pc_layout = false
	_apply_scale()
	state.in_game = false
	UiKit.text_boost = 0
	ui_root.theme = UiKit.theme()
	EntityView.names_in_ui = false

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
