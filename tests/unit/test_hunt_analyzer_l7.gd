extends TestCase
## Hunt Analyzer additions (lot L7, docs/tibia_reference): damage and healing per minute with the
## best full minute, the valuable drops, and the loot at the market's average price.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func test_per_minute_series_and_best_full_minute() -> void:
	var hs := HuntStats.new()
	hs.reset(0)
	hs.add_damage(10_000, 300)            # minute 0
	hs.add_damage(70_000, 900)            # minute 1
	hs.add_damage(130_000, 5000)          # minute 2 (still running at 130 s)
	hs.add_healing(65_000, 120)
	var d := hs.to_dict(130_000)
	assert_eq(d["dpm"], [300, 900, 5000], "oldest first, current minute last")
	assert_eq(int(d["best_dpm"]), 900, "the running minute is not a record yet")
	assert_eq(d["hpm"], [0, 120, 0])
	assert_eq(int(d["best_hpm"]), 120)

func test_valuable_drops_only_and_capped() -> void:
	var hs := HuntStats.new()
	hs.reset(0)
	hs.note_drop(1000, "rat_tail", 3, 5)
	assert_eq(hs.drops.size(), 0, "cheap loot is not a notable drop")
	for i in HuntStats.MAX_DROPS + 4:
		hs.note_drop(2000 + i, "wyrm_scale", 1, HuntStats.DROP_VALUE)
	assert_eq(hs.drops.size(), HuntStats.MAX_DROPS, "kept to the newest ones")

func test_loot_at_the_market_average_or_npc_value() -> void:
	var loot := {"crawler_fang": 4, "rat_tail": 2}
	var npc_fang := GameData.get_instance().item("crawler_fang").value
	var npc_tail := GameData.get_instance().item("rat_tail").value
	assert_eq(tw.gs.hunt.market_value(loot), npc_fang * 4 + npc_tail * 2, "no trades: NPC value")
	tw.gs.market._record("crawler_fang", 0, 500, 3)
	assert_eq(tw.gs.hunt.market_value(loot), 500 * 4 + npc_tail * 2, "traded: the market's average")

func test_combat_feeds_the_minutes() -> void:
	var p := tw.spawn_player("Hunter", "warrior", "town", Vector2i(30, 30), 20)
	p.hunt.reset(tw.gs.now_ms)
	p.hunt.add_damage(tw.gs.now_ms, 42)
	var d: Dictionary = tw.gs.hunt.personal(p)
	assert_true(d.has("loot_value_market") and d.has("dpm") and d.has("drops"))
	assert_eq(int(d["dpm"][-1]), 42)
