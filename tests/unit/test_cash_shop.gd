extends TestCase
## Store, Premium Time and sponsor rewards (docs/STORE.md).

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _player(name: String, voc := "mage") -> ServerPlayer:
	var p := tw.spawn_player(name, voc)
	# the test world's sessions have no account document: give them one, as a login does
	var s: GameServer.Session = tw.gs.sessions[p.session_id]
	s.account = p.account
	s.account_doc = {"name": p.account, "characters": [p.name]}
	p.inventory.clear()
	return p

func _last(p: ServerPlayer, t: String):
	return tw.last(p, t)

func test_buy_premium_with_spools() -> void:
	var p := _player("Buyer")
	tw.send(p, {"t": Proto.C_CASH_BUY, "product": "premium_7"})
	assert_false(tw.gs.shop.is_premium(p), "no spools: nothing bought")
	tw.gs.shop.add_spools(p, 100, "test")
	tw.send(p, {"t": Proto.C_CASH_BUY, "product": "premium_7"})
	assert_true(tw.gs.shop.is_premium(p))
	assert_eq(tw.gs.shop.spools(p), 30, "70 spent")
	var left := tw.gs.shop.premium_until(p) - tw.gs.unix_time()
	assert_true(left > 167 * 3600 and left <= 168 * 3600, "7 days")
	assert_true(p.net_state()["prm"], "the star is shown")
	var saved = tw.gs.persistence.load_account(p.account)
	assert_eq(int(saved["spools"]), 30, "saved with the account")
	# a second purchase adds to the time left
	tw.gs.shop.add_spools(p, 70, "test")
	tw.send(p, {"t": Proto.C_CASH_BUY, "product": "premium_7"})
	assert_true(tw.gs.shop.premium_until(p) - tw.gs.unix_time() > 335 * 3600, "stacks")

func test_premium_gives_depot_slots() -> void:
	var p := _player("Stash")
	var base: int = tw.gs.data.combat.storage_slots
	assert_eq(tw.gs.shop.storage_slots(p), base)
	tw.gs.shop.add_premium(p, 1)
	assert_eq(tw.gs.shop.storage_slots(p), base + 40)
	tw.gs.unix_offset += 3700
	assert_eq(tw.gs.shop.storage_slots(p), base, "expired")

func test_training_weapon_follows_the_vocation() -> void:
	var p := _player("Trainee", "mage")
	tw.gs.shop.add_spools(p, 100, "test")
	tw.send(p, {"t": Proto.C_CASH_BUY, "product": "training_woven", "skill": "sword"})
	assert_eq(tw.gs.inventory.count_item(p, "woven_training_sword"), 0, "a mage cannot buy a sword")
	assert_eq(tw.gs.shop.spools(p), 100, "nothing spent")
	tw.send(p, {"t": Proto.C_CASH_BUY, "product": "training_woven", "skill": "magic"})
	assert_eq(tw.gs.inventory.count_item(p, "woven_training_wand"), 1)
	assert_eq(tw.gs.shop.spools(p), 75)

func test_sponsor_break_must_last_and_is_limited() -> void:
	var p := _player("Viewer")
	tw.send(p, {"t": Proto.C_AD_START, "reward": "spools"})
	var ad = _last(p, Proto.S_AD)
	assert_true(ad != null, "a break starts")
	tw.advance(3000)
	tw.send(p, {"t": Proto.C_AD_DONE, "token": ad["token"]})
	assert_eq(tw.gs.shop.spools(p), 0, "finished too early: nothing")
	tw.advance(13000)
	tw.send(p, {"t": Proto.C_AD_DONE, "token": ad["token"]})
	assert_eq(tw.gs.shop.spools(p), 1, "after the full break")
	tw.send(p, {"t": Proto.C_AD_DONE, "token": ad["token"]})
	assert_eq(tw.gs.shop.spools(p), 1, "a token works once")
	tw.send(p, {"t": Proto.C_AD_START, "reward": "spools"})
	ad = _last(p, Proto.S_AD)
	if ad != null:
		tw.advance(16000)
		tw.send(p, {"t": Proto.C_AD_DONE, "token": ad["token"]})
	assert_eq(tw.gs.shop.spools(p), 1, "spools: 1 a day")
	var before = _last(p, Proto.S_AD)
	tw.send(p, {"t": Proto.C_AD_START, "reward": "premium_30h"})
	assert_true(_last(p, Proto.S_AD) == before, "the sponsor break gives no Premium (owner, 2026-10-29)")
	assert_false(tw.gs.shop.is_premium(p), "no free Premium")
	tw.gs.unix_offset += 86400
	tw.send(p, {"t": Proto.C_AD_START, "reward": "spools"})
	ad = _last(p, Proto.S_AD)
	tw.advance(16000)
	tw.send(p, {"t": Proto.C_AD_DONE, "token": ad["token"]})
	assert_eq(tw.gs.shop.spools(p), 2, "a new day, new rewards")

func test_daily_total_cap() -> void:
	var p := _player("Binge", "warrior")
	var got := 0
	for r in ["training", "training", "training", "spools", "spools"]:
		tw.send(p, {"t": Proto.C_AD_START, "reward": r, "skill": "sword"})
		var ad = _last(p, Proto.S_AD)
		tw.advance(16000)
		if ad != null:
			tw.send(p, {"t": Proto.C_AD_DONE, "token": ad["token"]})
	var s = _last(p, Proto.S_CASH)
	assert_eq(int(s["ads_left"]), 0, "the per-reward limits (2 + 1) are the 3 a day")
	assert_eq(tw.gs.inventory.count_item(p, "woven_training_sword"), 2)

# ---- Store cosmetics (D-103) ----------------------------------------------------------------
func _product(c: Dictionary, pid: String) -> Dictionary:
	for x in c.get("products", []):
		if str(x["id"]) == pid:
			return x
	return {}

func test_cosmetics_are_approved_and_priced() -> void:
	var want := {"ancestral_wolf": 300, "forest_spirit": 300, "phantom_sentinel": 350, "herald_wings": 450, "crimson_avatar": 500, "string_guardian": 600}
	var set_ids: Array = []
	for x in tw.gs.shop.cfg["products"]:
		if str(x["kind"]) == "cosmetic":
			var id := str(x["cosmetic"])
			assert_true(want.has(id), "%s is one of the six" % id)
			assert_eq(int(x["price"]), int(want.get(id, -1)), "%s price" % id)
			var d := CosmeticCatalog.get_def(id)
			assert_false(d.is_empty(), "%s is an approved cosmetic" % id)
			var raw: Array = GameData.get_instance().cosmetics_cfg.get("cosmetics", []).filter(func(e): return str(e.get("id", "")) == id)
			assert_eq(str(raw[0].get("source", "")) if raw else "", "store", "%s comes from the Store" % id)
			assert_true(ResourceLoader.exists(CosmeticCatalog.ART_DIR + id + ".png"), "%s sheet" % id)
		elif str(x["kind"]) == "cosmetic_set":
			set_ids = x["cosmetics"]
			assert_eq(int(x["price"]), 2200, "the collection")
	assert_eq(set_ids.size(), 6, "the collection has the six")
	for id in want:
		assert_true(set_ids.has(id), "collection has %s" % id)

func test_buy_cosmetic_for_the_account() -> void:
	var p := _player("Dresser")
	tw.send(p, {"t": Proto.C_CASH_BUY, "product": "cosmetic_ancestral_wolf"})
	assert_false(tw.gs.cosmetics.owns(p, "ancestral_wolf"), "no spools: not bought")
	tw.gs.shop.add_spools(p, 400, "test")
	tw.send(p, {"t": Proto.C_CASH_BUY, "product": "cosmetic_ancestral_wolf"})
	assert_true(tw.gs.cosmetics.owns(p, "ancestral_wolf"), "bought")
	assert_eq(tw.gs.shop.spools(p), 100, "300 spent")
	assert_false(p.cosmetics.has("ancestral_wolf"), "kept on the account, not the character")
	var saved = tw.gs.persistence.load_account(p.account)
	assert_true((saved.get("cosmetics", {}) as Dictionary).has("ancestral_wolf"), "saved with the account")
	var cos = _last(p, Proto.S_COSMETICS)
	assert_true((cos["owned"] as Array).has("ancestral_wolf"), "the Cosmetics tab hears of it")
	assert_true(bool(_product(_last(p, Proto.S_CASH), "cosmetic_ancestral_wolf").get("owned", false)), "the Store shows it owned")
	tw.gs.shop.add_spools(p, 300, "test")
	tw.send(p, {"t": Proto.C_CASH_BUY, "product": "cosmetic_ancestral_wolf"})
	assert_eq(tw.gs.shop.spools(p), 400, "never bought twice")
	tw.send(p, {"t": Proto.C_COSMETIC_SET, "id": "ancestral_wolf"})
	assert_eq(p.cosmetic, "ancestral_wolf", "worn")
	# another character of the same account owns it too
	var q := _player("Dresser Two")
	tw.gs.sessions[q.session_id].account = p.account
	tw.gs.sessions[q.session_id].account_doc = tw.gs.sessions[p.session_id].account_doc
	assert_true(tw.gs.cosmetics.owns(q, "ancestral_wolf"), "every character of the account")
	var r := _player("Stranger")
	assert_false(tw.gs.cosmetics.owns(r, "ancestral_wolf"), "not another account")

func test_collection_charges_only_what_is_missing() -> void:
	var p := _player("Collector")
	tw.gs.shop.add_spools(p, 5000, "test")
	tw.send(p, {"t": Proto.C_CASH_GET})
	assert_eq(int(_product(_last(p, Proto.S_CASH), "cosmetic_collection")["price"]), 2200, "the whole set")
	tw.send(p, {"t": Proto.C_CASH_BUY, "product": "cosmetic_string_guardian"})
	tw.send(p, {"t": Proto.C_CASH_BUY, "product": "cosmetic_crimson_avatar"})
	tw.send(p, {"t": Proto.C_CASH_BUY, "product": "cosmetic_herald_wings"})
	assert_eq(tw.gs.shop.spools(p), 5000 - 1550, "three singles")
	# missing: 300 + 300 + 350 = 950, less than 2200
	assert_eq(int(_product(_last(p, Proto.S_CASH), "cosmetic_collection")["price"]), 950, "the rest only")
	tw.send(p, {"t": Proto.C_CASH_BUY, "product": "cosmetic_collection"})
	assert_eq(tw.gs.shop.spools(p), 5000 - 1550 - 950, "paid the rest")
	for id in ["ancestral_wolf", "forest_spirit", "phantom_sentinel", "herald_wings", "crimson_avatar", "string_guardian"]:
		assert_true(tw.gs.cosmetics.owns(p, id), "owns %s" % id)
	assert_true(bool(_product(_last(p, Proto.S_CASH), "cosmetic_collection")["owned"]), "nothing left")
	tw.send(p, {"t": Proto.C_CASH_BUY, "product": "cosmetic_collection"})
	assert_eq(tw.gs.shop.spools(p), 5000 - 2500, "an owned set is refused")
	var q := _player("Bulk")
	tw.gs.shop.add_spools(q, 2200, "test")
	tw.send(q, {"t": Proto.C_CASH_BUY, "product": "cosmetic_collection"})
	assert_eq(tw.gs.shop.spools(q), 0, "the set at 2200")
	assert_true(tw.gs.cosmetics.owns(q, "string_guardian"), "all six")

func test_store_cosmetic_not_owned_falls_back_at_login() -> void:
	var p := _player("Faker")
	p.cosmetic = "crimson_avatar"           # an edited save: worn but never bought
	tw.gs.cosmetics.apply(p, false)
	assert_eq(p.cosmetic, "", "not owned: none")
	tw.send(p, {"t": Proto.C_COSMETIC_SET, "id": "crimson_avatar"})
	assert_eq(p.cosmetic, "", "cannot wear what was not bought")
