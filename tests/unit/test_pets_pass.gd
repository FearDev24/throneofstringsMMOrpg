extends TestCase
## Pets, bestiary miniatures and the beta battle pass (D-094): pass XP from play with a daily
## kill cap, rewards claimed once per level, pet tokens tradeable until used, the pet bound
## once unlocked, miniatures from a completed bestiary, saved with the character.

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

func test_catalogue_has_pass_pets_and_miniatures() -> void:
	PetCatalog.reset()
	assert_true(PetCatalog.exists("beta_ember_pup"), "a battle-pass pet")
	assert_eq(str(PetCatalog.get_def("beta_ember_pup")["source"]), "pass")
	assert_true(PetCatalog.exists("mini_rat"), "every creature has a miniature")
	assert_false(PetCatalog.exists("mini_straw_dummy"), "the training dummy does not")
	for d in PetCatalog.all():
		if str(d["source"]) == "pass":
			var tok := tw.gs.data.item(str(d["token"]))
			assert_true(tok != null and tok.type == "pet_token" and tok.pet == str(d["id"]), "pass pet %s has its token" % d["id"])
	assert_false(PetCatalog.valid_id("../x"), "odd ids are rejected")

func test_kills_give_pass_xp_by_class_with_a_daily_cap() -> void:
	var p := _player("Passo")
	_kill(p, "rat")
	assert_eq(int(tw.gs.battle_pass.state(p)["xp"]), 0, "harmless creatures give no pass XP")
	_kill(p, "orc")
	var c: String = tw.gs.data.monsters["orc"].bestiary_class
	var per := int(tw.gs.data.pass_cfg["xp"]["kill"][c])
	assert_eq(int(tw.gs.battle_pass.state(p)["xp"]), per, "an %s kill gives %d" % [c, per])
	var cap := int(tw.gs.data.pass_cfg["xp"]["kill_daily_cap"])
	for i in cap:
		tw.gs.battle_pass.on_kill(p, tw.gs.data.monsters["orc"])
	assert_eq(int(tw.gs.battle_pass.state(p)["xp"]), cap, "kills stop at the daily cap")
	tw.gs.battle_pass.on_event(p, "quest")
	assert_eq(int(tw.gs.battle_pass.state(p)["xp"]), cap + int(tw.gs.data.pass_cfg["xp"]["quest"]), "a quest still counts past the kill cap")
	tw.gs.unix_offset += 86400
	tw.gs.battle_pass.on_kill(p, tw.gs.data.monsters["orc"])
	assert_eq(int(tw.gs.battle_pass.state(p)["kx"]), per, "a new day, a new kill cap")

func test_claim_once_only_when_reached() -> void:
	var p := _player("Coleta")
	tw.send(p, {"t": Proto.C_PASS_CLAIM, "level": 1})
	assert_eq(p.gold, 0, "level 1 not reached: nothing")
	tw.gs.battle_pass.add_xp(p, 100, "test")
	tw.send(p, {"t": Proto.C_PASS_CLAIM, "level": 1})
	assert_eq(Coins.total(p.inventory) + p.bank, 500, "level 1: 500 gold")
	tw.send(p, {"t": Proto.C_PASS_CLAIM, "level": 1})
	assert_eq(Coins.total(p.inventory) + p.bank, 500, "claimed only once")
	var s = tw.last(p, Proto.S_PASS)
	assert_true(s != null and (s["claimed"] as Array).has(1), "the client sees it claimed")
	tw.send(p, {"t": Proto.C_PASS_CLAIM, "level": 999})
	assert_true(tw.gs.data.pass_cfg["levels"].size() < 999, "out of range is refused")

func test_token_is_tradeable_then_the_pet_is_bound() -> void:
	var p := _player("Ficha")
	tw.gs.battle_pass.add_xp(p, 300, "test")
	tw.send(p, {"t": Proto.C_PASS_CLAIM, "level": 3})
	var tok := "pet_token_beta_moss_toad"
	assert_eq(_count(p, tok), 1, "level 3 gives the moss toad token")
	var d := tw.gs.data.item(tok)
	assert_true(TradeService.tradeable(d), "the token can be traded")
	assert_true(tw.gs.market.marketable(tok), "and sold on the market")
	tw.send(p, {"t": Proto.C_USE_ITEM, "inv": _index_of(p, tok)})
	assert_eq(_count(p, tok), 0, "using the token consumes it")
	assert_true(p.pets.has("beta_moss_toad"), "the pet is unlocked on the character")
	tw.send(p, {"t": Proto.C_PET_SET, "id": "beta_moss_toad"})
	assert_eq(p.pet, "beta_moss_toad", "and follows it")
	assert_eq(str(p.net_state()["pet"]), "beta_moss_toad", "everyone around sees it")
	p.inventory.append({"id": tok, "count": 1})
	tw.send(p, {"t": Proto.C_USE_ITEM, "inv": _index_of(p, tok)})
	assert_eq(_count(p, tok), 1, "a second token of an owned pet is kept (it can still be sold)")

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
	tw.advance(500)
	tw.send(p, {"t": Proto.C_PET_SET, "id": ""})
	assert_eq(p.pet, "", "the pet can be sent away")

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
	tw.gs.battle_pass.add_xp(p, 250, "test")
	tw.send(p, {"t": Proto.C_PASS_CLAIM, "level": 2})
	var r := ServerPlayer.from_record(JSON.parse_string(JSON.stringify(p.to_record())))
	assert_eq(r.pet, "beta_dusk_moth")
	assert_true(r.pets.has("beta_dusk_moth"))
	assert_eq(int(r.bpass["xp"]), 250)
	assert_true((r.bpass["claimed"] as Array).has(2))
	var old := p.to_record()
	old.erase("pets"); old.erase("pet"); old.erase("bpass")
	var o := ServerPlayer.from_record(old)
	assert_eq(o.pet, "", "an older save has no pet")
	assert_eq(int(tw.gs.battle_pass.state(o)["xp"]), 0, "and a fresh pass")

func test_metrics_record_the_new_events() -> void:
	var p := _player("Metrica")
	tw.gs.metrics.memory.clear()
	tw.gs.battle_pass.add_xp(p, 100, "test")
	tw.send(p, {"t": Proto.C_PASS_CLAIM, "level": 1})
	var evs: Array = tw.gs.metrics.memory.map(func(e): return str(e["ev"]))
	assert_true(evs.has("pass_level"), "level reached")
	assert_true(evs.has("pass_claim"), "reward claimed")

func test_a_death_is_recorded_where_it_happened() -> void:
	var p := _player("Queda")
	tw.gs.metrics.memory.clear()
	tw.gs.combat._player_died(p, null)
	var deaths: Array = tw.gs.metrics.memory.filter(func(e): return str(e["ev"]) == "death")
	assert_eq(deaths.size(), 1)
	assert_eq(str(deaths[0]["map"]), "greenwood", "the map of the death, not the temple it respawns in")
