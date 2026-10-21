extends TestCase
## Pets, bestiary miniatures and the beta battle pass (D-094). The pass is made of missions:
## complete the two dungeons (victory flags), defeat the Orc Chief and the Mire Matriarch 15
## times each during the season, counting only real contributions (5% of the damage, or healing
## 5% of the boss's health). Rewards are a pet of your choice and angel or demon wings, given as
## tokens that can be sold and traded until used; then bound. Saved with the character.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()
	tw.clear_monsters("greenwood")

func _player(name: String) -> ServerPlayer:
	var p := tw.spawn_player(name, "mage", "greenwood", Vector2i(61, 9), 50)
	p.inventory.clear()
	return p

func _kill(p: ServerPlayer, id: String) -> void:
	var m := tw.spawn_monster(id, "greenwood", Vector2i(62, 9))
	tw.gs.combat.damage_monster(p, m, 99999)

func _count(p: ServerPlayer, id: String) -> int:
	var n := 0
	for st in p.inventory:
		if str(st["id"]) == id:
			n += int(st.get("count", 1))
	return n

func _index_of(p: ServerPlayer, id: String) -> int:
	for i in p.inventory.size():
		if str(p.inventory[i]["id"]) == id:
			return i
	return -1

## A boss victory as BossService reports it: `dmg` and `heal` per player.
func _boss_win(boss: String, parts: Array) -> void:
	var m := tw.spawn_monster(boss, "greenwood", Vector2i(70, 9))
	var heals := {}
	var winners: Array = []
	for e in parts:
		var p: ServerPlayer = e[0]
		if int(e[1]) > 0:
			m.damage_by_player[p.id] = int(e[1])
		heals[p.id] = int(e[2])
		winners.append(p)
	tw.gs.battle_pass.on_boss_kill(m, winners, heals)
	tw.gs.world.remove_creature(m)

func _all_missions(p: ServerPlayer) -> void:
	p.flags["orc_fortress.shortcut"] = 1
	p.flags["matriarch_sanctum.shortcut"] = 1
	tw.gs.battle_pass.state(p)["boss"] = {"orc_chief": 15, "mire_matriarch": 15}

func _claim(p: ServerPlayer, reward: String, choice: String) -> void:
	tw.send(p, {"t": Proto.C_PASS_CLAIM, "reward": reward, "choice": choice})

func test_catalogue_has_pass_pets_and_miniatures() -> void:
	PetCatalog.reset()
	assert_true(PetCatalog.exists("beta_ember_pup"), "a battle-pass pet")
	assert_true(PetCatalog.exists("mini_rat"), "every creature has a miniature")
	assert_false(PetCatalog.exists("mini_straw_dummy"), "the training dummy does not")
	for d in PetCatalog.all():
		if str(d["source"]) == "pass":
			var tok := tw.gs.data.item(str(d["token"]))
			assert_true(tok != null and tok.type == "pet_token" and tok.pet == str(d["id"]), "pass pet %s has its token" % d["id"])
	for k in ["angel", "demon"]:
		var w := tw.gs.data.item("wings_token_" + k)
		assert_true(w != null and w.type == "cosmetic_token" and CosmeticCatalog.exists(w.cosmetic), "%s wings: token and cosmetic" % k)
	assert_false(PetCatalog.valid_id("../x"), "odd ids are rejected")

func test_the_season_is_the_two_dungeons_and_thirty_boss_victories() -> void:
	var c: Dictionary = tw.gs.data.pass_cfg
	var bosses := 0
	var flags := 0
	for m in c["missions"]:
		if str(m["kind"]) == "boss":
			bosses += int(m["count"])
		elif str(m["kind"]) == "flag":
			flags += 1
	assert_eq(flags, 2, "both current dungeons")
	assert_eq(bosses, 30, "30 boss victories")
	assert_eq(c["rewards"][0]["choices"].size(), 6, "a choice of six pets")
	assert_eq(c["rewards"][1]["choices"].size(), 2, "angel or demon wings")

func test_only_real_contributions_count() -> void:
	var a := _player("Tanque")
	var b := _player("Carona")
	var h := _player("Cura")
	var hp := int(tw.gs.data.monsters["orc_chief"].hp)
	_boss_win("orc_chief", [[a, 9800, 0], [b, 200, 0], [h, 0, int(ceil(hp * 0.05))]])
	assert_eq(int(tw.gs.battle_pass.state(a)["boss"].get("orc_chief", 0)), 1, "the damage dealer counts")
	assert_eq(int(tw.gs.battle_pass.state(b)["boss"].get("orc_chief", 0)), 0, "2% of the damage does not")
	assert_eq(int(tw.gs.battle_pass.state(h)["boss"].get("orc_chief", 0)), 1, "healing 5% of the boss's health counts")
	_boss_win("orc_chief", [[h, 0, int(hp * 0.05) - 1]])
	assert_eq(int(tw.gs.battle_pass.state(h)["boss"]["orc_chief"]), 1, "a little less healing does not")
	_boss_win("rat", [[a, 100, 0]])
	assert_false(tw.gs.battle_pass.state(a)["boss"].has("rat"), "other monsters are not pass missions")

func test_victories_stop_counting_when_the_season_ends() -> void:
	var a := _player("Tarde")
	tw.gs.unix_offset = tw.gs.battle_pass.ends_at() + 10 - int(Time.get_unix_time_from_system())
	_boss_win("mire_matriarch", [[a, 5000, 0]])
	assert_eq(int(tw.gs.battle_pass.state(a)["boss"].get("mire_matriarch", 0)), 0, "after the end date nothing counts")

func test_rewards_need_their_missions_and_a_valid_choice() -> void:
	var p := _player("Coleta")
	_claim(p, "pet", "beta_moss_toad")
	assert_eq(_count(p, "pet_token_beta_moss_toad"), 0, "dungeons not done: no pet")
	p.flags["orc_fortress.shortcut"] = 1
	p.flags["matriarch_sanctum.shortcut"] = 1
	_claim(p, "pet", "not_a_pet")
	assert_eq(p.inventory.size(), 0, "an unknown choice gives nothing")
	_claim(p, "pet", "beta_moss_toad")
	assert_eq(_count(p, "pet_token_beta_moss_toad"), 1, "both dungeons: the chosen pet's token")
	_claim(p, "pet", "beta_ember_pup")
	assert_eq(_count(p, "pet_token_beta_ember_pup"), 0, "one pet only")
	_claim(p, "wings", "demon")
	assert_eq(_count(p, "wings_token_demon"), 0, "no wings before 15 + 15 victories")
	tw.gs.battle_pass.state(p)["boss"] = {"orc_chief": 15, "mire_matriarch": 14}
	_claim(p, "wings", "demon")
	assert_eq(_count(p, "wings_token_demon"), 0, "14 of 15 is not enough")
	tw.gs.battle_pass.state(p)["boss"]["mire_matriarch"] = 15
	_claim(p, "wings", "demon")
	assert_eq(_count(p, "wings_token_demon"), 1, "30 victories: the chosen wings' token")
	var s = tw.last(p, Proto.S_PASS)
	assert_eq(str(s["rewards"][1]["claimed"]), "demon", "the client sees the choice")

func test_tokens_are_tradeable_then_the_reward_is_bound() -> void:
	var p := _player("Ficha")
	_all_missions(p)
	_claim(p, "pet", "beta_dusk_moth")
	_claim(p, "wings", "angel")
	for tok in ["pet_token_beta_dusk_moth", "wings_token_angel"]:
		var d := tw.gs.data.item(tok)
		assert_true(TradeService.tradeable(d), "%s can be traded" % tok)
		assert_true(tw.gs.market.marketable(tok), "%s can be sold on the market" % tok)
	tw.send(p, {"t": Proto.C_USE_ITEM, "inv": _index_of(p, "pet_token_beta_dusk_moth")})
	assert_true(p.pets.has("beta_dusk_moth"), "the pet is unlocked")
	tw.send(p, {"t": Proto.C_USE_ITEM, "inv": _index_of(p, "wings_token_angel")})
	assert_true(p.cosmetics.has("pass_wings_angel"), "the wings are unlocked")
	assert_eq(_count(p, "wings_token_angel"), 0, "the token was used up")
	tw.advance(500)
	tw.send(p, {"t": Proto.C_COSMETIC_SET, "id": "pass_wings_angel"})
	assert_eq(p.cosmetic, "pass_wings_angel", "and can be worn")
	p.inventory.append({"id": "wings_token_angel", "count": 1})
	tw.send(p, {"t": Proto.C_USE_ITEM, "inv": _index_of(p, "wings_token_angel")})
	assert_eq(_count(p, "wings_token_angel"), 1, "a second token of owned wings is kept (it can still be sold)")

func test_pet_choice_is_checked() -> void:
	var p := _player("Escolha")
	tw.advance(500)
	tw.send(p, {"t": Proto.C_PET_SET, "id": "beta_ember_pup"})
	assert_eq(p.pet, "", "a pet not owned cannot be called")
	tw.send(p, {"t": Proto.C_PET_SET, "id": 42})
	assert_eq(p.pet, "", "a malformed id changes nothing")
	p.pets["beta_ember_pup"] = 1
	tw.send(p, {"t": Proto.C_PET_SET, "id": "beta_ember_pup"})
	assert_eq(p.pet, "beta_ember_pup")
	assert_eq(str(p.net_state()["pet"]), "beta_ember_pup", "everyone around sees it")

func test_completing_the_bestiary_unlocks_the_miniature() -> void:
	var p := _player("Bestia")
	var cl := BestiaryService.class_of(tw.gs.data.monsters["rat"])
	for i in int(cl["stages"][2]) - 1:
		_kill(p, "rat")
	assert_false(p.pets.has("mini_rat"), "not before completing")
	_kill(p, "rat")
	assert_true(p.pets.has("mini_rat"), "completion unlocks the miniature")
	var q := _player("Antigo")
	q.bestiary["wolf"] = 9999
	tw.gs.pets.on_login(q)
	assert_true(q.pets.has("mini_wolf"), "an older save gets the miniatures it has earned at login")

func test_pets_and_pass_are_saved() -> void:
	var p := _player("Salvo")
	p.pets["beta_dusk_moth"] = 7
	p.pet = "beta_dusk_moth"
	_all_missions(p)
	_claim(p, "wings", "demon")
	var r := ServerPlayer.from_record(JSON.parse_string(JSON.stringify(p.to_record())))
	assert_eq(r.pet, "beta_dusk_moth")
	assert_eq(int(r.bpass["boss"]["orc_chief"]), 15)
	assert_eq(str(r.bpass["claimed"]["wings"]), "demon")
	var old := p.to_record()
	old.erase("pets"); old.erase("pet"); old.erase("bpass")
	var o := ServerPlayer.from_record(old)
	assert_eq(o.pet, "", "an older save has no pet")
	assert_true(tw.gs.battle_pass.state(o)["boss"].is_empty(), "and a fresh pass")

func test_metrics_record_the_new_events() -> void:
	var p := _player("Metrica")
	tw.gs.metrics.memory.clear()
	tw.gs.battle_pass.state(p)["boss"] = {"orc_chief": 14}
	_boss_win("orc_chief", [[p, 5000, 0]])
	_all_missions(p)
	_claim(p, "pet", "beta_spark_hound")
	var evs: Array = tw.gs.metrics.memory.map(func(e): return str(e["ev"]))
	assert_true(evs.has("pass_mission"), "a mission completed")
	assert_true(evs.has("pass_claim"), "a reward claimed")

func test_a_death_is_recorded_where_it_happened() -> void:
	var p := _player("Queda")
	tw.gs.metrics.memory.clear()
	tw.gs.combat._player_died(p, null)
	var deaths: Array = tw.gs.metrics.memory.filter(func(e): return str(e["ev"]) == "death")
	assert_eq(deaths.size(), 1)
	assert_eq(str(deaths[0]["map"]), "greenwood", "the map of the death, not the temple it respawns in")
