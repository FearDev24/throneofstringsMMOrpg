extends TestCase
## Client error reports (launch review suggestion 10): the client's ErrorReporter keeps each
## distinct error once and skips warnings; the server's ClientErrorService takes them only from
## a greeted connection, cuts them to size, caps them per connection, counts them for /errors
## and keeps them in client_errors.jsonl.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()
	# a scratch folder: the test world's default is the local server's own data folder
	tw.gs.cfg.data_dir = "user://test_client_errors"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(tw.gs.cfg.data_dir))
	DirAccess.remove_absolute(tw.gs.client_errors._path())

func _session(greeted := true) -> GameServer.Session:
	var sid := 9000 + tw.gs.sessions.size()
	tw.gs.on_connect(sid, "127.0.0.1:1")
	var s: GameServer.Session = tw.gs.sessions[sid]
	s.greeted = greeted
	return s

func test_reporter_keeps_each_error_once_and_skips_warnings() -> void:
	var r := ErrorReporter.new()
	var bt: Array[ScriptBacktrace] = []
	r._log_error("f", "core/x.cpp", 10, "boom", "", false, Logger.ERROR_TYPE_ERROR, bt)
	r._log_error("f", "core/x.cpp", 10, "boom", "", false, Logger.ERROR_TYPE_ERROR, bt)
	r._log_error("f", "core/x.cpp", 11, "careful", "", false, Logger.ERROR_TYPE_WARNING, bt)
	r._log_error("g", "core/y.cpp", 5, "", "script broke", false, Logger.ERROR_TYPE_SCRIPT, bt)
	var got := r.take()
	assert_eq(got.size(), 2, "one per distinct error, no warnings")
	assert_eq(str(got[1]["m"]), "script broke", "the rationale when there is one")
	assert_true(r.take().is_empty(), "taken once")

func test_reporter_stops_at_its_cap() -> void:
	var r := ErrorReporter.new()
	var bt: Array[ScriptBacktrace] = []
	for i in ErrorReporter.MAX + 10:
		r._log_error("f", "x.cpp", i, "e%d" % i, "", false, Logger.ERROR_TYPE_ERROR, bt)
	assert_eq(r.take().size(), ErrorReporter.MAX)

func test_server_takes_reports_from_a_greeted_connection_only() -> void:
	var stranger := _session(false)
	tw.gs.client_errors.handle_report(stranger, {"m": "boom", "at": "a.gd:1"})
	assert_true(tw.gs.client_errors.counts.is_empty(), "no hello, no report")
	var s := _session()
	tw.gs.client_errors.handle_report(s, {"m": "boom", "at": "a.gd:1", "cb": 18, "os": "Android"})
	tw.gs.client_errors.handle_report(s, {"m": "boom", "at": "a.gd:1", "cb": 18, "os": "Android"})
	assert_eq(int(tw.gs.client_errors.counts["boom @ a.gd:1"]["n"]), 2, "counted")
	assert_true(tw.gs.client_errors.summary().contains("2x [b18 Android] boom"), tw.gs.client_errors.summary())

func test_server_cuts_and_caps_reports() -> void:
	var s := _session()
	tw.gs.client_errors.handle_report(s, {"m": "x".repeat(5000), "at": "y".repeat(5000)})
	var key: String = tw.gs.client_errors.counts.keys()[0]
	assert_true(key.length() <= 300 + 3 + 160, "message and place cut to size")
	for i in ClientErrorService.MAX_PER_SESSION + 10:
		tw.gs.client_errors.handle_report(s, {"m": "e%d" % i, "at": "z"})
	var total := 0
	for k in tw.gs.client_errors.counts:
		total += int(tw.gs.client_errors.counts[k]["n"])
	assert_eq(total, ClientErrorService.MAX_PER_SESSION, "at most %d a connection" % ClientErrorService.MAX_PER_SESSION)

func test_reports_are_kept_on_disk() -> void:
	var s := _session()
	tw.gs.client_errors.handle_report(s, {"m": "kept", "at": "k.gd:2"})
	var path: String = tw.gs.client_errors._path()
	assert_true(FileAccess.file_exists(path), "client_errors.jsonl written")
	assert_true(FileAccess.get_file_as_string(path).contains("\"kept\""), "with the report")
