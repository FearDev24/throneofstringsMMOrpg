extends TestCase
## Daily chest (docs/DAILY.md, D-064): one per day, the streak moves through the week, a
## missed day starts again, day 7 then the week starts over, rewards and saving.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _player(name: String) -> ServerPlayer:
	var p := tw.spawn_player(name, "warrior", "town", Vector2i(-1, -1), 20)
	p.inventory.clear()
	return p

func _claim(p: ServerPlayer) -> void:
	tw.send(p, {"t": Proto.C_DAILY_CLAIM})

func _next_day() -> void:
	tw.gs.unix_offset += 86400

func test_one_chest_a_day_and_its_rewards() -> void:
	var p := _player("Daily")
	assert_true(bool(tw.gs.daily.status(p)["can_claim"]), "a new character has a chest")
	_claim(p)
	assert_eq(p.gold, 500, "day 1: 500 gold")
	_claim(p)
	assert_eq(p.gold, 500, "only once a day")
	_next_day()
	p.forge = {"threads": 0}
	_claim(p)
	assert_eq(int(p.forge["threads"]), 20, "day 2: soul threads")
	_next_day()
	_claim(p)
	assert_eq(tw.gs.inventory.count_item(p, "thread_knot"), 3, "day 3: thread knots")
	assert_eq(int(p.daily["streak"]), 3)

func test_a_missed_day_starts_again() -> void:
	var p := _player("Lazy")
	_claim(p)
	_next_day()
	_claim(p)
	assert_eq(int(tw.gs.daily.status(p)["day"]), 2)
	_next_day()
	_next_day()                                   # a day missed
	assert_eq(int(tw.gs.daily.status(p)["day"]), 1, "back to day 1")
	_claim(p)
	assert_eq(int(p.daily["streak"]), 1)

func test_day_seven_then_the_week_starts_over() -> void:
	var p := _player("Loyal")
	for i in 7:
		_claim(p)
		_next_day()
	assert_eq(tw.gs.inventory.count_item(p, "loom_heart"), 1, "day 7: a loom heart")
	assert_eq(int(p.daily["streak"]), 7)
	assert_eq(int(tw.gs.daily.status(p)["day"]), 1, "day 8 is day 1 of the next week")
	assert_eq(int(p.stats["daily_best"]), 7)

func test_daily_is_saved_and_told_at_login() -> void:
	var p := _player("Saver")
	_claim(p)
	var q := ServerPlayer.from_record(p.to_record())
	assert_eq(int(q.daily["last_day"]), tw.gs.daily.today())
	assert_eq(int(q.daily["streak"]), 1)
	tw.send(p, {"t": Proto.C_DAILY_GET})
	var m = tw.last(p, Proto.S_DAILY)
	assert_false(bool(m["can_claim"]))
	assert_eq(m["days"].size(), 7)

## D-114: day 3 gives the plain training weapon and day 7 the woven one, of the skill the
## character has highest; the chest shows that weapon before it is opened.
func test_training_weapons_in_the_chest() -> void:
	var p := _player("Treino")
	p.skills["axe"] = {"level": 30, "tries": 0.0}
	p.skills["sword"] = {"level": 12, "tries": 0.0}
	tw.gs.daily.send(p)
	var shown: Array = tw.msgs(p, Proto.S_DAILY).back()["days"]
	assert_eq(str(shown[2]["rewards"][1]["id"]), "training_axe", "day 3 shows this character's weapon")
	assert_eq(str(shown[6]["rewards"][2]["id"]), "woven_training_axe")
	assert_false(tw.gs.daily.days[2]["rewards"][1].has("id"), "the shared table is not changed")
	for d in 3:
		_claim(p)
		_next_day()
	assert_eq(tw.gs.inventory.count_item(p, "training_axe"), 1, "day 3: the plain axe")
	for d in 4:
		_claim(p)
		_next_day()
	assert_eq(tw.gs.inventory.count_item(p, "woven_training_axe"), 1, "day 7: the woven axe")
	var m := tw.spawn_player("Maga", "mage", "town", Vector2i(-1, -1), 20)
	assert_eq(tw.gs.shop.best_training_item(m, true), "woven_training_wand", "a mage trains magic")

func test_master_oren_sells_the_woven_weapons_for_much_gold() -> void:
	var sells: Array = tw.gs.data.npcs["trainer"].sells
	for w in ["sword", "axe", "club", "bow", "wand"]:
		assert_true(("woven_training_" + w) in sells, w)
		assert_eq(tw.gs.data.item("woven_training_" + w).price, 60000, "a gold sink")
		assert_eq(tw.gs.data.item("woven_training_" + w).value, 0, "never sold back")
