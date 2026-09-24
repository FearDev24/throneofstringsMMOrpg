class_name ServerLog
extends RefCounted
## Server logger: console + optional file. Categories keep grep-able output
## (net, auth, combat, loot, trade, persist, anticheat, admin, party ...).

enum Level { DEBUG, INFO, WARN, ERROR }

var min_level := Level.INFO
var to_console := true
var file: FileAccess = null
var warn_count := 0
var error_count := 0
var _rate := {}   # key -> [window_start_ms, count] to suppress spam

func open_file(path: String) -> void:
	if path == "":
		return
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	file = FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if file:
		file.seek_end()

func debug(cat: String, msg: String) -> void: _log(Level.DEBUG, cat, msg)
func info(cat: String, msg: String) -> void: _log(Level.INFO, cat, msg)
func warn(cat: String, msg: String) -> void: _log(Level.WARN, cat, msg)
func error(cat: String, msg: String) -> void: _log(Level.ERROR, cat, msg)

## Logs at most `max_per_min` lines per key per minute (anti-spam for anticheat noise).
func rate_limited(level: int, key: String, cat: String, msg: String, max_per_min := 5) -> void:
	var now := Time.get_ticks_msec()
	var r = _rate.get(key, [now, 0])
	if now - int(r[0]) > 60000:
		r = [now, 0]
	r[1] = int(r[1]) + 1
	_rate[key] = r
	if int(r[1]) <= max_per_min:
		_log(level, cat, msg)

func _log(level: int, cat: String, msg: String) -> void:
	if level < min_level:
		return
	if level == Level.WARN: warn_count += 1
	if level == Level.ERROR: error_count += 1
	var line := "%s [%s] %s: %s" % [Time.get_datetime_string_from_system(false, true), Level.keys()[level], cat, msg]
	if to_console:
		print(line)
	if file:
		file.store_line(line)
		if level >= Level.WARN:
			file.flush()

func close() -> void:
	if file:
		file.flush()
		file = null
