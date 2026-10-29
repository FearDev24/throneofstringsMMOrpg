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
	tw.send(p, {"t": Proto.C_AD_START, "reward": "premium_30h"})
	ad = _last(p, Proto.S_AD)
	tw.advance(16000)
	tw.send(p, {"t": Proto.C_AD_DONE, "token": ad["token"]})
	assert_true(tw.gs.shop.is_premium(p), "30 hours of premium")
	tw.gs.unix_offset += 86400
	tw.send(p, {"t": Proto.C_AD_START, "reward": "spools"})
	ad = _last(p, Proto.S_AD)
	tw.advance(16000)
	tw.send(p, {"t": Proto.C_AD_DONE, "token": ad["token"]})
	assert_eq(tw.gs.shop.spools(p), 2, "a new day, new rewards")

func test_daily_total_cap() -> void:
	var p := _player("Binge", "warrior")
	var got := 0
	for r in ["premium_30h", "training", "training", "spools", "spools", "spools"]:
		tw.send(p, {"t": Proto.C_AD_START, "reward": r, "skill": "sword"})
		var ad = _last(p, Proto.S_AD)
		tw.advance(16000)
		if ad != null:
			tw.send(p, {"t": Proto.C_AD_DONE, "token": ad["token"]})
	var s = _last(p, Proto.S_CASH)
	assert_eq(int(s["ads_left"]), 1, "the per-reward limits (1 + 2 + 1) end before the 5 a day")
	assert_eq(tw.gs.inventory.count_item(p, "woven_training_sword"), 2)
