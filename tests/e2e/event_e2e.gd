extends "res://tests/e2e/e2e_driver.gd"
## The Forge Awakens, dress rehearsal in the real client on a throw-away server: the test clock
## (/event clock, --gm-insecure-test only) jumps to a day before, an hour before and the start,
## and each reminder shows once; with the event on, a kill on the Ashfall Peaks gives 1.5x the
## experience of the same kill with it off. Phase "arrive" logs in while it runs: told once.
##   .\tools\e2e_run.ps1 -Data e2e_event -Fresh -Runs "rehearse=dev:pw123456:Bram;arrive=dev:pw123456:Bram" -Script "res://tests/e2e/event_e2e.gd"

func _phase() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--e2e-phase="):
			return a.get_slice("=", 1)
	return ""

func _chat_with(part: String) -> int:
	return gc.state.chat_log.filter(func(l): return str(l.get("text", "")).contains(part)).size()

## The experience of `n` ash hounds killed beside the player.
func _hounds_xp(n: int) -> int:
	await gm("/kill 12")
	await sleep(1.0)
	var before: int = int(gc.state.me.get("xp", 0))
	for i in n:
		await gm("/spawn ash_hound 1")
		await sleep(0.4)
		await gm("/kill 4")
		await sleep(0.6)
	await sleep(1.0)
	return int(gc.state.me.get("xp", 0)) - before

func run() -> void:
	if _phase() == "arrive":
		await sleep(3.0)
		shot("05_login_during_event")
		check("told on arrival", notice_since(0, "Forge Awakens") != "", str(notices))
		check("the event text once in the chat", _chat_with("+50%") == 1, str(_chat_with("+50%")))
		check("the time left in the chat", _chat_with("left") + _chat_with("faltam") >= 1)
		await gm("/event clock reset")
		return
	await gm("/level 60")
	await gm("/god on")
	var steps := [["day", "Tomorrow", "01_reminder_day"], ["hour", "In one hour", "02_reminder_hour"], ["start", "has begun", "03_event_start"]]
	for st in steps:
		var mark := notices.size()
		var chat0: int = gc.state.chat_log.size()
		await gm("/event clock forge_awakens " + str(st[0]))
		var got := await wait_notice(mark, "Forge Awakens", 75.0)      # the reminders are checked once a minute
		check("%s: the reminder shows" % st[0], got != "", got)
		await sleep(0.6)
		shot(str(st[2]))
		var lines: Array = gc.state.chat_log.slice(chat0).filter(func(l): return str(l.get("text", "")).contains("Forge Awakens") or str(l.get("text", "")).contains("Forja Desperta"))
		check("%s: one chat line" % st[0], lines.size() == 1, str(lines))
	# the experience: the same kills with the event off, then on
	check("to the Ashfall Peaks", await travel(48, 59, "ashfall_peaks"))
	await gm("/event forge_awakens off")
	var off := await _hounds_xp(3)
	await gm("/event forge_awakens auto")                      # running by the (test) clock again
	var on := await _hounds_xp(3)
	say("xp off %d, on %d" % [off, on])
	check("the event gives 1.5x the experience (%d vs %d)" % [on, off], off > 0 and absf(float(on) / float(off) - 1.5) < 0.06)
	await gm("/spawn ash_hound 4")                             # a pack still standing, for the guide
	await sleep(1.5)
	shot("04_hunting_in_event")
	await gm("/kill 8")
	await gm("/event clock forge_awakens inside")              # the next login comes mid-event
