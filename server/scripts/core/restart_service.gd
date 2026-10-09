class_name RestartService
extends RefCounted
## Announced restarts (docs/RESTART.md): a countdown every player sees (a notice, a timer next
## to the map, chat reminders) so they can log out without losing progress. At zero the
## server saves every character, sends everyone off with a message and shuts down cleanly
## (the update script then starts the new version).
## Started by the GM command "/restart <minutes>", by the update script, which writes
## <data dir>/control/restart.json ({"seconds": 180}) on the VM, or every day by itself at
## cfg.daily_save_utc (the daily server save, reason "server_save"). "/restart cancel" stops it.

const CONTROL := "control/restart.json"
const REMIND_AT := [120, 60, 30, 10]       # seconds left: chat reminders
const CHECK_MS := 1000                     # how often the control file is looked for

var gs: GameServer
var ends_at := 0                           # now_ms when the countdown ends; 0 = none
var reason := ""
var _reminded := {}
var _next_check := 0
var _done := false
var _daily_day := -1                       # the day the daily save was announced (once a day)
var _quit_at := 0                          # stop a moment after the goodbyes, so they reach the players
const GOODBYE_MS := 2000

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func active() -> bool:
	return ends_at > 0

func seconds_left() -> int:
	return maxi(0, ceili((ends_at - gs.now_ms) / 1000.0)) if active() else -1

func start(seconds: int, why := "update") -> void:
	seconds = clampi(seconds, 10, 3600)
	ends_at = gs.now_ms + seconds * 1000
	reason = why
	_reminded.clear()
	gs.log.warn("core", "restart announced in %d s (%s)" % [seconds, why])
	gs.announce.on_restart(seconds, why)
	for p in gs.world.players.values():
		if p.has_session():
			send(p)
			if why == "server_save":
				gs.notice(p, "Daily server save in %s: the Weaver stitches the world. Log out before it ends to keep all your progress." % _mmss(seconds), "error")
			else:
				gs.notice(p, "The server will restart in %s for an update. Log out before it ends to keep all your progress." % _mmss(seconds), "error")

func cancel() -> void:
	if not active():
		return
	ends_at = 0
	gs.log.warn("core", "restart cancelled")
	for p in gs.world.players.values():
		if p.has_session():
			send(p)
			gs.system_msg(p, "The server restart was cancelled.")

## The countdown for one player (sent when it starts and when someone enters the world).
func send(p: ServerPlayer) -> void:
	gs.send(p, {"t": Proto.S_RESTART, "left": seconds_left(), "reason": reason})

func tick() -> void:
	if gs.now_ms >= _next_check:
		_next_check = gs.now_ms + CHECK_MS
		_check_control_file()
	if _done:
		if _quit_at > 0 and gs.now_ms >= _quit_at:
			_quit_at = 0
			if gs.quit_cb.is_valid():
				gs.quit_cb.call()
		return
	if not active():
		_check_daily_save()
		return
	var left := seconds_left()
	for r in REMIND_AT:
		if left <= r and not _reminded.has(r):
			_reminded[r] = true
			for p in gs.world.players.values():
				if p.has_session():
					if reason == "server_save":
						gs.system_msg(p, "Server save in %s. Log out now to keep your progress." % _mmss(left))
					else:
						gs.system_msg(p, "Server restart in %s. Log out now to keep your progress." % _mmss(left))
	if left <= 0:
		_finish()

## Saves everyone, sends them off and stops the server (the update script restarts it).
func _finish() -> void:
	_done = true
	gs.player_sessions.save_all(true)
	for sid in gs.sessions.keys():
		if reason == "server_save":
			gs.kick(sid, "Daily server save: the Weaver is stitching the world. Your progress was saved: come back in a minute.")
		else:
			gs.kick(sid, "The server is restarting for an update. Your progress was saved: come back in a minute.")
	gs.log.warn("core", "restart: everyone saved, shutting down")
	_quit_at = gs.now_ms + GOODBYE_MS

## Seconds from now to the next daily save time (cfg.daily_save_utc, "HH:MM" UTC); -1 if none.
func seconds_to_daily_save() -> int:
	var hm := str(gs.cfg.daily_save_utc).split(":")
	if hm.size() != 2 or not hm[0].is_valid_int() or not hm[1].is_valid_int():
		return -1
	var at := clampi(int(hm[0]), 0, 23) * 3600 + clampi(int(hm[1]), 0, 59) * 60
	var now := gs.unix_time()
	var target := now - posmod(now, 86400) + at
	if target <= now:
		target += 86400
	return target - now

## The daily server save: announced daily_save_warning_s before its time, once a day.
func _check_daily_save() -> void:
	var secs := seconds_to_daily_save()
	if secs < 0 or secs > gs.cfg.daily_save_warning_s:
		return
	var day := int(floor((gs.unix_time() + secs) / 86400.0))
	if day == _daily_day:
		return
	_daily_day = day
	start(maxi(10, secs), "server_save")

## The update script asks for a restart by dropping a small JSON file in the data folder.
func _check_control_file() -> void:
	var root: String = gs.persistence.backend.get("root") if gs.persistence.backend.get("root") != null else ""
	if root == "":
		return
	var path := root + "/" + CONTROL
	if not FileAccess.file_exists(path):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	DirAccess.remove_absolute(path)
	if d is Dictionary and str(d.get("cancel", "")) != "":
		cancel()
		return
	var secs := int(d.get("seconds", 180)) if d is Dictionary else 180
	start(secs, str(d.get("reason", "update")) if d is Dictionary else "update")

static func _mmss(s: int) -> String:
	return "%d:%02d" % [s / 60, s % 60]
