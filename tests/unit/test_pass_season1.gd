extends TestCase
## D-118: the season after the beta (battle_pass_next.json). It starts when the launch reset
## closes the beta season, lasts its days, counts kills, quests, levels and boss victories from
## the moment the character opens it, and has a premium track bought per character with Spools
## whose reward (the Ashen Wings) is unlocked bound, with no token.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _close_beta() -> void:
	tw.gs.persistence.backend.save_doc(BetaReset.COL, PersistenceService.key(str(tw.gs.data.pass_cfg["season"])), {"season": "beta1"})
	tw.gs.battle_pass.refresh()

func _player(name := "Fio Ardente") -> ServerPlayer:
	var p := tw.spawn_player(name, "warrior", "town", Vector2i(-1, -1), 30)
	p.inventory.clear()
	return p

func _spools(p: ServerPlayer, n: int) -> void:
	tw.gs.sessions[p.session_id].account_doc["spools"] = n

func _count(p: ServerPlayer, id: String) -> int:
	var n := 0
	for st in p.inventory:
		if str(st["id"]) == id:
			n += int(st.get("count", 1))
	return n

func _claim(p: ServerPlayer, rid: String, choice: String) -> void:
	tw.send(p, {"t": Proto.C_PASS_CLAIM, "reward": rid, "choice": choice})

func _reward(p: ServerPlayer, rid: String) -> Dictionary:
	tw.send(p, {"t": Proto.C_PASS_GET})
	return tw.last(p, Proto.S_PASS).rewards.filter(func(r): return str(r.id) == rid)[0]

func test_the_beta_runs_until_the_reset_then_season_1() -> void:
	assert_eq(tw.gs.battle_pass.season(), "beta1")
	_close_beta()
	assert_eq(tw.gs.battle_pass.season(), "s1")
	var st := tw.gs.battle_pass.started_at()
	assert_gt(st, 0, "its start is recorded")
	assert_eq(tw.gs.battle_pass.ends_at(), st + 60 * 86400, "60 days")
	assert_true(tw.gs.battle_pass.is_open())
	tw.gs.battle_pass.refresh()
	assert_eq(tw.gs.battle_pass.started_at(), st, "the start is kept")

func test_missions_count_from_the_season_start() -> void:
	_close_beta()
	var p := _player()
	p.bestiary["rat"] = 500                        # kills from before the season
	tw.send(p, {"t": Proto.C_PASS_GET})
	var m = tw.last(p, Proto.S_PASS).missions.filter(func(x): return str(x.id) == "kills_100")[0]
	assert_eq(int(m.done), 0, "old kills do not count")
	p.bestiary["rat"] = 600
	_claim(p, "potions", "health")
	assert_eq(_count(p, "strong_health_potion"), 10, "100 new kills: ten potions")
	_claim(p, "potions", "mana")
	assert_eq(_count(p, "strong_mana_potion"), 0, "once")

func test_the_premium_track() -> void:
	_close_beta()
	var p := _player()
	tw.send(p, {"t": Proto.C_PASS_GET})
	assert_eq(int(tw.last(p, Proto.S_PASS).premium_price), 500)
	# every mission done
	p.bestiary["rat"] = 1000
	for i in 5:
		p.quests["q%d" % i] = {"state": "done"}
	tw.gs.experience.set_level(p, 35)
	p.bosstiary["orc_chief"] = {"kills": 3}
	_claim(p, "ashen_wings", "ashen")
	assert_false(p.cosmetics.has("pass_wings_ashen"), "premium track needed")
	_spools(p, 300)
	tw.send(p, {"t": Proto.C_PASS_BUY})
	assert_false(tw.gs.battle_pass.has_premium(p), "not enough Spools")
	_spools(p, 600)
	tw.send(p, {"t": Proto.C_PASS_BUY})
	assert_true(tw.gs.battle_pass.has_premium(p))
	assert_eq(tw.gs.shop.spools(p), 100, "500 Spools")
	tw.send(p, {"t": Proto.C_PASS_BUY})
	assert_eq(tw.gs.shop.spools(p), 100, "bought once")
	_claim(p, "ashen_wings", "ashen")
	assert_true(p.cosmetics.has("pass_wings_ashen"), "the Ashen Wings, bound")
	assert_eq(_count(p, "wings_token_ashen"), 0, "no token to trade")
	assert_true(bool(_reward(p, "ashen_wings").premium))

func test_premium_is_per_character() -> void:
	_close_beta()
	var a := _player("Fio Um")
	_spools(a, 500)
	tw.send(a, {"t": Proto.C_PASS_BUY})
	assert_true(tw.gs.battle_pass.has_premium(a))
	var b := _player("Fio Dois")
	assert_false(tw.gs.battle_pass.has_premium(b), "another character buys its own")

func test_no_premium_on_the_beta_season() -> void:
	var p := _player()
	_spools(p, 1000)
	tw.send(p, {"t": Proto.C_PASS_BUY})
	assert_false(tw.gs.battle_pass.has_premium(p))
	assert_eq(tw.gs.shop.spools(p), 1000)

func test_premium_and_the_baseline_survive_a_relog() -> void:
	_close_beta()
	var p := _player()
	p.bestiary["rat"] = 40
	_spools(p, 500)
	tw.send(p, {"t": Proto.C_PASS_BUY})
	var q := ServerPlayer.from_record(JSON.parse_string(JSON.stringify(p.to_record())))
	assert_true(bool(q.bpass.get("premium", false)), "the bought premium track is saved")
	assert_eq(int(q.bpass.get("base", {}).get("kills", -1)), 40, "the season's starting point is saved")
