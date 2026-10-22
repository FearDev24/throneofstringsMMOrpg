extends TestCase
## Every game script parses. The unit tests run the server side, so a parse error in a client
## script (the arrival scene, a window) only showed when a real client started (art round A16).

const ROOTS := ["res://client", "res://shared", "res://server", "res://tests/e2e"]   # e2e: a broken scenario hangs the runner

static func _scripts(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		_scripts(dir + "/" + d, out)

func test_every_game_script_parses() -> void:
	var files: Array = []
	for r in ROOTS:
		_scripts(r, files)
	assert_true(files.size() > 50, "found the game scripts (%d)" % files.size())
	for p in files:
		var s = load(p)
		assert_true(s is GDScript and (s as GDScript).can_instantiate(), "%s parses" % p)
