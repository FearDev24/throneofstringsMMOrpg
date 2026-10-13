extends SceneTree
## Unit test runner:  godot --headless --path . --script res://tests/run_tests.gd [-- filter]
## Runs every tests/unit/test_*.gd; exit code 0 = all green.

var _started := false

## Tests start on the first frame: by then the root viewport is inside the tree, so tests
## can build real UI (tests/unit/test_onboarding_hud.gd lays out the HUD).
func _process(_delta: float) -> bool:
	if not _started:
		_started = true
		_run()
	return false

func _run() -> void:
	var filter := ""
	var ua := OS.get_cmdline_user_args()
	if ua.size() > 0:
		filter = ua[0]
	var files := Array(DirAccess.get_files_at("res://tests/unit"))
	files.sort()
	var total := 0
	var failed := 0
	var checks := 0
	var t0 := Time.get_ticks_msec()
	for f in files:
		if not (f.begins_with("test_") and f.ends_with(".gd")):
			continue
		var script = load("res://tests/unit/" + f)
		if script == null or not script.can_instantiate():   # a parse error must fail the run, not skip the file
			print("  FAIL LOAD ERROR ", f)
			failed += 1
			continue
		for m in script.get_script_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_"):
				continue
			if filter != "" and not (f.contains(filter) or name.contains(filter)):
				continue
			var inst: TestCase = script.new()
			inst.current = "%s::%s" % [f.get_basename(), name]
			inst.before_each()
			inst.call(name)
			inst.after_each()        # the cleanup a test asks for (never called before D-076)
			total += 1
			checks += inst.checks
			if inst.failures.is_empty():
				print("  ok   ", inst.current)
			else:
				failed += 1
				for e in inst.failures:
					print("  FAIL ", e)
	print("\n%d tests, %d checks, %d failed (%d ms)" % [total, checks, failed, Time.get_ticks_msec() - t0])
	# A script Translation still registered when the engine shuts down crashes the exit
	# (0xC0000005, D-076): unhook it, as the game client does in _exit_tree.
	Lang.shutdown()
	quit(1 if failed > 0 else 0)
