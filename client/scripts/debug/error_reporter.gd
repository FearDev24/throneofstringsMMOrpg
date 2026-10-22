class_name ErrorReporter
extends Logger
## Client error reports (launch review 2026-10-22, suggestion 10). Engine and script errors on
## the player's machine are kept here, each distinct one once a session (at most MAX), and the
## GameClient sends them to the server when it is connected (ClientErrorService). Warnings are
## not reported. Only the message and where it happened leave the machine: no file contents,
## no chat, no account data.
##
## The engine may call this from any thread, so the queue sits behind a mutex.

const MAX := 20
var _lock := Mutex.new()
var _queue: Array = []          # [{m, at}]
var _seen := {}
var _count := 0

func _log_error(function: String, file: String, line: int, code: String, rationale: String,
		_editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
	if error_type == ERROR_TYPE_WARNING:
		return
	var msg := (rationale if rationale != "" else code).strip_edges()
	var at := "%s:%d %s" % [file.get_file(), line, function]
	for bt in script_backtraces:
		if bt.get_frame_count() > 0:
			at = "%s:%d %s" % [bt.get_frame_file(0), bt.get_frame_line(0), bt.get_frame_function(0)]
			break
	var key := msg + "|" + at
	_lock.lock()
	if _count < MAX and not _seen.has(key):
		_seen[key] = true
		_count += 1
		_queue.append({"m": msg.left(300), "at": at.left(160)})
	_lock.unlock()

func _log_message(_message: String, _error: bool) -> void:
	pass

## The reports not sent yet (and forgets them).
func take() -> Array:
	_lock.lock()
	var out := _queue
	_queue = []
	_lock.unlock()
	return out
