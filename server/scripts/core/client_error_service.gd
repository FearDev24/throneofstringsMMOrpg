class_name ClientErrorService
extends RefCounted
## Client error reports (launch review 2026-10-22, suggestion 10: "an error on a player's machine
## never reaches us"). The client's ErrorReporter sends script and engine errors once each; the
## server keeps them in <data dir>/client_errors.jsonl (one JSON line each, capped) and counts
## them, and /errors lists the most frequent since the server started.
##
## Untrusted input: every field is cut to size, at most MAX_PER_SESSION reports a connection,
## nothing in a report is ever run or shown to other players.

const MAX_PER_SESSION := 20
const MAX_FILE_BYTES := 2 * 1024 * 1024
var gs: GameServer
var _sent := {}                 # session id -> reports accepted
var counts := {}                # "message @ where" -> {n, build, os, last}

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func _path() -> String:
	return ProjectSettings.globalize_path(gs.cfg.data_dir).path_join("client_errors.jsonl")

func handle_report(s: GameServer.Session, m: Dictionary) -> void:
	if not s.greeted:
		return
	var n := int(_sent.get(s.id, 0))
	if n >= MAX_PER_SESSION:
		return
	_sent[s.id] = n + 1
	var msg := Proto.get_str(m, "m", 300).strip_edges()
	var at := Proto.get_str(m, "at", 160).strip_edges()
	if msg == "":
		return
	var rec := {"t": gs.unix_time(), "m": msg, "at": at, "cb": Proto.get_int(m, "cb", 0),
		"os": Proto.get_str(m, "os", 24), "acc": s.account}
	var key := "%s @ %s" % [msg, at]
	var c: Dictionary = counts.get(key, {"n": 0})
	c["n"] = int(c["n"]) + 1
	c["build"] = rec["cb"]
	c["os"] = rec["os"]
	c["last"] = rec["t"]
	counts[key] = c
	gs.log.rate_limited(ServerLog.Level.WARN, "clienterr", "client", "client error (build %d, %s): %s @ %s" % [rec["cb"], rec["os"], msg, at])
	_append(rec)

func _append(rec: Dictionary) -> void:
	var path := _path()
	if FileAccess.file_exists(path):
		var f0 := FileAccess.open(path, FileAccess.READ)
		if f0 and f0.get_length() > MAX_FILE_BYTES:
			f0.close()
			DirAccess.rename_absolute(path, path + ".old")     # keep one older file, then start over
	var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if f == null:
		return
	f.seek_end()
	f.store_line(JSON.stringify(rec))

func forget(sid: int) -> void:
	_sent.erase(sid)

## /errors [n]: the most frequent client errors since the server started.
func summary(top := 8) -> String:
	if counts.is_empty():
		return "No client errors since the server started."
	var keys := counts.keys()
	keys.sort_custom(func(a, b): return int(counts[a]["n"]) > int(counts[b]["n"]))
	var lines: PackedStringArray = ["Client errors since start (%d kinds):" % keys.size()]
	for k in keys.slice(0, top):
		var c: Dictionary = counts[k]
		lines.append("%dx [b%d %s] %s" % [int(c["n"]), int(c["build"]), str(c["os"]), str(k).left(140)])
	return "\n".join(lines)
