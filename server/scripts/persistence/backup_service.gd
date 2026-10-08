class_name BackupService
extends RefCounted
## Backups while the server runs (docs/BACKUPS.md): every `hourly_backup_minutes` everyone is
## saved and the data folder is copied to <data dir>_backups/hourly/<timestamp>/, keeping the
## newest `hourly_backups_to_keep`. Nothing stops and nobody notices. The start-up backup (one a
## day with the daily server save) is made by ServerHost.

var gs: GameServer
var _next := 0

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func enabled() -> bool:
	return gs.cfg.hourly_backup_minutes > 0 and gs.cfg.backup_on_start

func tick() -> void:
	if not enabled():
		return
	var every := gs.cfg.hourly_backup_minutes * 60000
	if _next == 0:
		_next = gs.now_ms + every          # the start-up backup covers the first hour
		return
	if gs.now_ms < _next:
		return
	_next = gs.now_ms + every
	run()

## Saves everyone, then copies the data folder. Returns the backup folder ("" when the data is
## not on disk, "!<reason>" on failure).
func run() -> String:
	var root = gs.persistence.backend.get("root")
	if not (root is String) or root == "":
		return ""
	gs.player_sessions.save_all(false)
	var b := PersistenceService.backup_dir(root, gs.cfg.hourly_backups_to_keep, "hourly")
	if b.begins_with("!"):
		gs.log.error("persist", "HOURLY BACKUP FAILED: %s" % b.substr(1))
	elif b != "":
		gs.log.info("persist", "hourly backup: %s" % b)
	return b
