extends TestCase
## Website ranking (Ranking, GET /api/ranking).

var tw: TestWorld
var web: WebApi

func before_each() -> void:
	tw = TestWorld.make()
	web = WebApi.new(tw.gs)

func _char(name: String, acc: String, voc: String, level: int, xp := 0, sword := 10, bosses := {}, ach := {}) -> void:
	tw.gs.persistence.save_character(name, {"name": name, "account": acc, "vocation": voc, "level": level, "xp": xp,
		"skills": {"sword": {"level": sword, "tries": 0.0}, "magic": {"level": 5, "tries": 0.0}},
		"bosstiary": bosses, "achievements": ach})

func test_orders_by_level_skill_bosses_and_achievements() -> void:
	_char("Alda", "a1", "warrior", 30, 100, 60, {"orc_chief": {"kills": 3}}, {"first_blood": 1})
	_char("Bern", "a2", "mage", 45, 50, 12)
	_char("Cora", "a3", "archer", 45, 900, 20, {"orc_chief": {"kills": 1}, "unspooler": {"kills": 1}}, {"first_blood": 1, "level_20": 1})
	var r := web.handle("GET", "/api/ranking", {}, "", "1.2.3.4")
	assert_eq(r.status, 200)
	var b: Dictionary = r.body
	assert_eq(b["level"].map(func(x): return x["name"]), ["Cora", "Bern", "Alda"], "level, then experience")
	assert_eq(b["level"][0]["rank"], 1)
	assert_eq(b["level"][0]["vocation_name"], tw.gs.data.vocations["archer"].name)
	assert_eq(b["skills"]["sword"][0]["name"], "Alda")
	assert_eq(b["skills"]["sword"][0]["value"], 60)
	assert_eq(b["bosses"].map(func(x): return [x["name"], x["value"]]), [["Alda", 3], ["Cora", 2]], "only who defeated a boss")
	assert_eq(b["achievements"][0]["name"], "Cora")
	assert_eq(b["achievements"].size(), 2)

func test_gm_characters_are_left_out() -> void:
	_char("Player", "someone", "warrior", 10)
	_char("Overseer", "boss_gm", "mage", 300)
	tw.gs.security.doc["accounts"]["boss_gm"] = {}
	var b: Dictionary = web.ranking.build()
	assert_eq(b["level"].map(func(x): return x["name"]), ["Player"])

func test_cached_for_a_few_minutes() -> void:
	_char("First", "a1", "warrior", 10)
	assert_eq(web.ranking.get_ranking()["level"].size(), 1)
	_char("Second", "a2", "warrior", 20)
	assert_eq(web.ranking.get_ranking()["level"].size(), 1, "the cached list")
	tw.gs.unix_offset += Ranking.CACHE_SEC
	assert_eq(web.ranking.get_ranking()["level"].size(), 2, "rebuilt after the cache time")
