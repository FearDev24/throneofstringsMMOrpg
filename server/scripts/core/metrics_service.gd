class_name MetricsService
extends RefCounted
## Play statistics (docs/METRICS.md): one JSON line per event in <data dir>/metrics/<day>.jsonl,
## so the developer can see where new players stop playing (tools/collect_metrics.ps1 ->
## tools/metrics_report.py). Anonymous: accounts and characters appear only as short hashes.
## Events: char_created, enter, leave (minutes played), level, death, suspect (BotWatch).

var gs: GameServer
var memory: Array = []                 # tests / servers without a data folder
var _entered := {}                     # player id -> now_ms of entering the world

func _init(p_gs: GameServer) -> void:
	gs = p_gs

static func anon(s: String) -> String:
	return ("strings:" + s.to_lower()).sha256_text().left(12)

func event(ev: String, p: ServerPlayer = null, extra := {}) -> void:
	var e := {"t": gs.unix_time(), "ev": ev}
	if p:
		e["a"] = anon(p.account)
		e["c"] = anon(p.name)
		e["lvl"] = p.level
		e["voc"] = p.vocation_id
		e["map"] = p.map_id
	e.merge(extra, true)
	var root = gs.persistence.backend.get("root")
	if not (root is String) or root == "":
		memory.append(e)
		return
	var dir: String = root + "/metrics"
	DirAccess.make_dir_recursive_absolute(dir)
	var day := Time.get_date_string_from_unix_time(gs.unix_time())
	var path := "%s/%s.jsonl" % [dir, day]
	var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if f == null:
		return
	f.seek_end()
	f.store_line(JSON.stringify(e))
	f.close()

func entered(p: ServerPlayer, first_time: bool) -> void:
	_entered[p.id] = gs.now_ms
	event("enter", p, {"first": first_time})

func left(p: ServerPlayer, reason: String) -> void:
	var since := int(_entered.get(p.id, gs.now_ms))
	_entered.erase(p.id)
	event("leave", p, {"min": snappedf((gs.now_ms - since) / 60000.0, 0.1), "why": reason})

## Minutes the player has been in the world this session (BotWatch).
func session_minutes(p: ServerPlayer) -> float:
	return (gs.now_ms - int(_entered.get(p.id, gs.now_ms))) / 60000.0
