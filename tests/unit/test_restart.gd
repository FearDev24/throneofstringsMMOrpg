extends TestCase
## Announced restarts (docs/RESTART.md): everyone is told and sees the countdown, reminders in
## chat, who enters during it sees it too, cancel stops it, at zero everyone is saved and sent
## off and the server stops; the update script's control file starts one.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _texts(p: ServerPlayer, t: String) -> Array:
	var out := []
	for m in tw.msgs(p, t):
		out.append(str(m.get("text", "")))
	return out

func test_countdown_reminders_and_shutdown() -> void:
	var a := tw.spawn_player("Ann")
	var quit := [0]
	tw.gs.quit_cb = func(): quit[0] += 1
	tw.gs.restart.start(180)
	var r = tw.last(a, Proto.S_RESTART)
	assert_true(r != null, "players are told")
	assert_eq(int(r["left"]), 180)
	assert_true(_texts(a, Proto.S_NOTICE).any(func(t): return t.begins_with("The server will restart in 3:00")), "notice")
	# someone entering during the countdown sees it with the time left
	tw.advance(60000)
	var b := tw.spawn_player("Ben")
	tw.gs.player_sessions._send_enter(b, {})
	var rb = tw.last(b, Proto.S_RESTART)
	assert_true(rb != null and int(rb["left"]) <= 120 and int(rb["left"]) >= 119, "late arrival gets the time left")
	assert_true(_texts(a, Proto.S_MSG).any(func(t): return t.begins_with("Server restart in 2:00")), "2 min reminder")
	a.stats["restart_marker"] = 777
	var sid := a.session_id
	tw.advance(121000)
	assert_eq(quit[0], 0, "goodbyes go out before stopping")
	tw.advance(RestartService.GOODBYE_MS + 100)
	assert_eq(quit[0], 1, "server asked to stop after the goodbyes")
	var saved = tw.gs.persistence.load_character("Ann")
	assert_true(saved is Dictionary and int(saved.get("stats", {}).get("restart_marker", 0)) == 777, "progress saved before stopping")
	var kicked := false
	for m in tw.sent.get(sid, []):
		if str(m.get("t", "")) == Proto.S_ERROR and str(m.get("code", "")) == "kicked" and str(m.get("text", "")).contains("progress was saved"):
			kicked = true
	assert_true(kicked, "sent off with the saved-progress message")

func test_cancel() -> void:
	var a := tw.spawn_player("Cat")
	var quit := [0]
	tw.gs.quit_cb = func(): quit[0] += 1
	tw.gs.restart.start(60)
	tw.advance(5000)
	tw.gs.restart.cancel()
	assert_eq(int(tw.last(a, Proto.S_RESTART)["left"]), -1, "clients told it was cancelled")
	tw.advance(70000)
	assert_eq(quit[0], 0, "no shutdown after cancel")
	assert_false(tw.gs.restart.active())

func test_gm_command() -> void:
	var a := tw.spawn_player("Admin")
	a.is_admin = true
	tw.gs.admin.handle(a, "/restart 2")
	assert_eq(tw.gs.restart.seconds_left(), 120)
	tw.gs.admin.handle(a, "/restart cancel")
	assert_false(tw.gs.restart.active())

func test_control_file_from_the_update_script() -> void:
	var dir := OS.get_user_data_dir() + "/test_restart_%d" % Time.get_ticks_usec()
	tw.gs.persistence.backend = PersistenceService.JsonFileBackend.new(dir)
	DirAccess.make_dir_recursive_absolute(dir + "/control")
	var f := FileAccess.open(dir + "/control/restart.json", FileAccess.WRITE)
	f.store_string('{"seconds": 90}')
	f.close()
	tw.advance(1500)
	assert_true(tw.gs.restart.active(), "the file starts the countdown")
	assert_true(tw.gs.restart.seconds_left() <= 90 and tw.gs.restart.seconds_left() >= 88)
	assert_false(FileAccess.file_exists(dir + "/control/restart.json"), "the request is consumed")
	PersistenceService._remove_tree(dir)

## The daily server save: announced daily_save_warning_s before cfg.daily_save_utc, once a day.
func test_daily_server_save() -> void:
	var a := tw.spawn_player("Dawn")
	tw.gs.cfg.daily_save_utc = "09:00"
	tw.gs.cfg.daily_save_warning_s = 300
	var now := tw.gs.unix_time()
	var to_nine := posmod(9 * 3600 - posmod(now, 86400), 86400)
	tw.gs.unix_offset += to_nine - 400                    # 6 min 40 s before 09:00 UTC
	tw.advance(1000)
	assert_false(tw.gs.restart.active(), "not yet: more than 5 minutes before")
	tw.gs.unix_offset += 120                              # 4 min 40 s before
	tw.advance(1000)
	assert_true(tw.gs.restart.active(), "announced inside the warning window")
	assert_eq(tw.gs.restart.reason, "server_save")
	var left := tw.gs.restart.seconds_left()
	assert_true(left > 270 and left <= 280, "counts down to 09:00 (%d s)" % left)
	assert_true(_texts(a, Proto.S_NOTICE).any(func(t): return t.begins_with("Daily server save in")), "server-save wording")
	tw.gs.restart.cancel()
	tw.advance(1000)
	assert_false(tw.gs.restart.active(), "a cancelled daily save is not announced again the same day")

func test_no_daily_save_when_off() -> void:
	tw.gs.cfg.daily_save_utc = ""
	assert_eq(tw.gs.restart.seconds_to_daily_save(), -1)
