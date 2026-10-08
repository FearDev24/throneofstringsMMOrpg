extends TestCase
## Backups (docs/BACKUPS.md): hourly ones while running, kept apart from the start-up ones and
## pruned to their own limit.

var tw: TestWorld
var dir := ""

func before_each() -> void:
	tw = TestWorld.make()
	dir = OS.get_user_data_dir() + "/test_bk_hourly_%d" % Time.get_ticks_usec()
	tw.gs.persistence.backend = PersistenceService.JsonFileBackend.new(dir)
	tw.gs.cfg.backup_on_start = true

func after_each() -> void:
	PersistenceService._remove_tree(dir + "_backups")
	PersistenceService._remove_tree(dir)

func test_hourly_backup_saves_and_copies() -> void:
	var p := tw.spawn_player("Hour")
	p.stats["hourly_marker"] = 5
	tw.gs.cfg.hourly_backup_minutes = 60
	tw.advance(1000)                                   # first tick only schedules
	assert_eq(DirAccess.get_directories_at(dir + "_backups/hourly").size() if DirAccess.dir_exists_absolute(dir + "_backups/hourly") else 0, 0, "nothing in the first hour")
	tw.advance(60 * 60000)
	var made := DirAccess.get_directories_at(dir + "_backups/hourly")
	assert_eq(made.size(), 1, "one hourly backup after an hour")
	var copy = JSON.parse_string(FileAccess.get_file_as_string(dir + "_backups/hourly/" + made[0] + "/characters/hour.json"))
	assert_true(copy is Dictionary and int(copy["stats"]["hourly_marker"]) == 5, "the copy has the latest progress (saved first)")

func test_kinds_are_pruned_apart() -> void:
	tw.spawn_player("Prune")
	tw.gs.player_sessions.save_all(false)
	tw.gs.cfg.hourly_backups_to_keep = 2
	for i in 3:
		tw.gs.backups.run()
		OS.delay_msec(1100)                            # backup folders are named by the second
	assert_eq(DirAccess.get_directories_at(dir + "_backups/hourly").size(), 2, "hourly kept to its limit")
	PersistenceService.backup_dir(dir, 1)              # a start-up backup with keep = 1
	assert_true(DirAccess.dir_exists_absolute(dir + "_backups/hourly"), "start-up pruning never removes the hourly folder")

func test_off_with_no_backup() -> void:
	tw.gs.cfg.backup_on_start = false
	assert_false(tw.gs.backups.enabled(), "--no-backup turns hourly backups off too")
