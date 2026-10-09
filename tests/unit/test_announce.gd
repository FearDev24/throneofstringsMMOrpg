extends TestCase
## Discord announcements (docs/DISCORD.md): without a webhook they are kept in `sent`.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _last() -> String:
	return str(tw.gs.announce.sent[-1]) if not tw.gs.announce.sent.is_empty() else ""

func test_new_version_is_announced_once() -> void:
	tw.gs.persistence.backend.save_doc("security", "announce", {"build": Fe4rConst.CLIENT_BUILD - 1})
	tw.gs.announce.on_start()
	assert_true(_last().contains("versão %d" % Fe4rConst.CLIENT_BUILD), _last())
	assert_true(_last().contains(Fe4rConst.DOWNLOAD_URL))
	var n: int = tw.gs.announce.sent.size()
	tw.gs.announce.on_start()
	assert_eq(tw.gs.announce.sent.size(), n, "a restart of the same version says nothing")

func test_first_run_says_nothing() -> void:
	tw.gs.announce.on_start()
	assert_eq(tw.gs.announce.sent.size(), 0)

func test_boss_kill_named_and_rate_limited() -> void:
	tw.gs.announce.on_boss_killed("Unspooler", "unspooler", ["Ana", "Bram"])
	assert_true(_last().contains("**Ana**, **Bram** derrotaram **Unspooler**"), _last())
	tw.advance(60000)
	tw.gs.announce.on_boss_killed("Unspooler", "unspooler", ["Cid"])
	assert_eq(tw.gs.announce.sent.size(), 1, "the same boss: at most every 30 min")
	tw.gs.announce.on_boss_killed("Orc Chief", "orc_chief", ["Cid"])
	assert_true(_last().contains("**Cid** derrotou **Orc Chief**"), _last())

func test_level_milestones_only() -> void:
	var p := tw.spawn_player("Stellar")
	tw.gs.experience.gain_xp(p, tw.gs.data.xp_for_level(26) - p.xp)
	assert_eq(tw.gs.announce.sent.filter(func(t): return str(t).contains("nível 25")).size(), 1, "25 is a milestone")
	assert_eq(tw.gs.announce.sent.filter(func(t): return str(t).contains("nível 24")).size(), 0, "24 is not")

func test_update_restart_announced_daily_save_not() -> void:
	tw.gs.restart.start(180, "update")
	assert_true(_last().contains("reiniciar em **3 min**"), _last())
	tw.gs.restart.cancel()
	var n: int = tw.gs.announce.sent.size()
	tw.gs.restart.start(300, "server_save")
	assert_eq(tw.gs.announce.sent.size(), n, "the daily save is not posted")

func test_gm_post() -> void:
	var gm := tw.spawn_player("Gm Leo")
	gm.is_admin = true
	tw.gs.admin.handle(gm, "/discord Evento hoje às 20h!")
	assert_true(_last().contains("**Gm Leo:** Evento hoje às 20h!"), _last())
