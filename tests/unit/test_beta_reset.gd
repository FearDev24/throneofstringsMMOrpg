extends TestCase
## D-116: the launch reset of the beta (BetaReset) and the account's Mail (AccountMail).
## Paid Spools stay and free ones go; every beta battle pass reward a character earned becomes a
## Mail message of its account, claimed once, for every character of the account; nothing is
## wiped before the Mail is checked; security and the purchase ledger are never touched.

var tw: TestWorld
var be                                   # untyped: Backend.load_doc returns a Variant
const CREATED := 1790000000

func before_each() -> void:
	tw = TestWorld.make()
	be = tw.gs.persistence.backend

func _account(acc: String, spools: int, extra := {}) -> void:
	var d := {"name": acc, "created_at": CREATED, "email": acc + "@example.com", "email_verified": true,
		"password": "hash", "spools": spools, "characters": [], "friends": ["Someone"], "ads": {"day": 1}}
	d.merge(extra, true)
	be.save_doc("accounts", PersistenceService.key(acc), d)

## A saved character with its beta pass: `flags` dungeon victories, `boss` victories, `claimed`.
func _char(name: String, acc: String, flags: Array, boss := {}, claimed := {}) -> Dictionary:
	var rec := tw.gs.auth.new_character_record(name, acc, "mage")
	var fl := {}
	for f in flags:
		fl[f] = 1
	rec["flags"] = fl
	rec["bpass"] = {"season": "beta1", "boss": boss, "claimed": claimed}
	be.save_doc("characters", PersistenceService.key(name), rec)
	var a = be.load_doc("accounts", PersistenceService.key(acc))
	if a is Dictionary:
		a["characters"].append(name)
		be.save_doc("accounts", PersistenceService.key(acc), a)
	return rec

const DUNGEONS := ["orc_fortress.shortcut", "matriarch_sanctum.shortcut"]
const BOSSES := {"orc_chief": 15, "mire_matriarch": 15}

func _paid(acc: String, spools: int, status := "paid", test := false) -> void:
	var led = be.load_doc("purchases", PersistenceService.key(acc))
	if not led is Dictionary:
		led = {"account": acc, "orders": {}}
	led["orders"]["o%d" % led["orders"].size()] = {"spools": spools, "amount": 9.9, "status": status, "test": test}
	be.save_doc("purchases", PersistenceService.key(acc), led)

## The usual beta: ana claimed her pet and has the wings ready; bia has nothing; caio deleted a
## character that had claimed the wings.
func _beta() -> void:
	_account("ana", 800)
	_paid("ana", 500)
	_account("bia", 200)
	_account("caio", -50)
	_char("Ana Bela", "ana", DUNGEONS, BOSSES, {"pet": "beta_frost_wisp"})
	_char("Bia Lua", "bia", ["orc_fortress.shortcut"], {"orc_chief": 14})
	var gone := tw.gs.auth.new_character_record("Caio Velho", "caio", "warrior")
	gone["bpass"] = {"season": "beta1", "boss": {}, "claimed": {"wings": "demon"}}
	be.save_doc(CharacterDeletion.COL, PersistenceService.key("Caio Velho"),
		{"name": "Caio Velho", "account": "caio", "deleted_at": tw.gs.unix_time(), "record": gone})
	be.save_doc("market", "state", {"offers": {"1": {}}})
	be.save_doc("guilds", "g1", {"name": "Teares"})
	be.save_doc("security", "owner", {"account": "leo"})

func _messages(acc: String) -> Array:
	return AccountMail.new(tw.gs).load_doc(acc)["messages"]

func test_dry_run_counts_and_changes_nothing() -> void:
	_beta()
	var rep := BetaReset.new(tw.gs).run(false)
	assert_true(rep.ok)
	assert_eq(int(rep.rewards), 3, "ana's pet and wings, caio's deleted character's wings")
	assert_eq(int(rep.by_reward.pet), 1)
	assert_eq(int(rep.by_reward.wings), 2)
	assert_eq(int(rep.spools_before), 1000)
	assert_eq(int(rep.spools_after), 500, "ana keeps the 500 she paid for; bia's free 200 go")
	assert_eq(be.keys("characters").size(), 2, "nothing wiped")
	assert_true(_messages("ana").is_empty(), "no Mail written")
	assert_false(be.exists(BetaReset.COL, "beta1"))

func test_apply_moves_rewards_to_the_mail_and_wipes() -> void:
	_beta()
	var rep := BetaReset.new(tw.gs).run(true)
	assert_true(rep.ok, str(rep.get("error", "")))
	var ana := _messages("ana")
	assert_eq(ana.size(), 2)
	var pet: Dictionary = ana.filter(func(m): return str(m.id).ends_with(":pet"))[0]
	assert_eq(str(pet.fixed), "beta_frost_wisp", "the choice made in the beta")
	assert_eq(str(pet.character), "Ana Bela")
	assert_eq(int(pet.account_created), CREATED)
	var wings: Dictionary = ana.filter(func(m): return str(m.id).ends_with(":wings"))[0]
	assert_eq(str(wings.fixed), "", "ready, not claimed: the player chooses")
	assert_eq(wings.choices.size(), 2)
	assert_eq(str(wings.choices[0].kind), "cosmetic")
	assert_true(_messages("bia").is_empty(), "missions not done: nothing")
	assert_eq(str(_messages("caio")[0].fixed), "demon", "a deleted character (still restorable) counts")
	# the wipe
	for col in BetaReset.WIPE:
		assert_true(be.keys(col).is_empty(), col + " wiped")
	# the accounts
	var a = be.load_doc("accounts", "ana")
	assert_eq(int(a.spools), 500, "800 with 500 bought: the 500 paid ones stay")
	assert_false(a.has("characters"))
	assert_false(a.has("friends"))
	assert_eq(str(a.password), "hash", "the login stays")
	assert_eq(int(be.load_doc("accounts", "bia").spools), 0, "free Spools go")
	assert_eq(int(be.load_doc("accounts", "caio").spools), -50, "a debt stays")
	# never touched
	assert_true(be.exists("security", "owner"))
	assert_true(be.exists("purchases", "ana"))
	# the record, and the season closed
	var snap = be.load_doc(BetaReset.COL, "beta1")
	assert_eq(snap.rewards.size(), 3)
	assert_eq(int(snap.spools.ana.before), 800)
	assert_eq(tw.gs.battle_pass.season(), "s1", "the beta season closed, the next one started")

func test_refunded_and_test_purchases_do_not_count() -> void:
	_account("duda", 900)
	_paid("duda", 300)
	_paid("duda", 300, "refunded")
	_paid("duda", 300, "paid", true)
	var rep := BetaReset.new(tw.gs).run(true)
	assert_true(rep.ok)
	assert_eq(int(be.load_doc("accounts", "duda").spools), 300)

func test_spent_spools_keep_the_balance_under_what_was_paid() -> void:
	_account("eva", 100)
	_paid("eva", 1000)                      # bought 1000, spent 900 on the Store
	BetaReset.new(tw.gs).run(true)
	assert_eq(int(be.load_doc("accounts", "eva").spools), 100)

func test_running_twice_writes_no_copies() -> void:
	_beta()
	assert_true(BetaReset.new(tw.gs).run(true).ok)
	var mail := AccountMail.new(tw.gs)
	var d := mail.load_doc("ana")
	d.messages[0].claimed_at = 123
	d.messages[0].choice = str(d.messages[0].fixed)
	mail.save_doc("ana", d)
	var rep := BetaReset.new(tw.gs).run(true)
	assert_true(rep.ok, str(rep.get("error", "")))
	assert_eq(_messages("ana").size(), 2, "the same ids, no copies")
	assert_eq(int(_messages("ana")[0].claimed_at), 123, "a claimed message is never touched")
	assert_eq(be.load_doc(BetaReset.COL, "beta1").rewards.size(), 3, "the record keeps the first run")

## The Mail cannot be written (a file stands where its folder goes): the reset stops before
## wiping anything.
func test_nothing_is_wiped_when_the_mail_fails() -> void:
	var dir := OS.get_user_data_dir() + "/test_reset_%d" % Time.get_ticks_usec()
	be = PersistenceService.JsonFileBackend.new(dir)
	tw.gs.persistence.backend = be
	_beta()
	var f := FileAccess.open(dir + "/" + AccountMail.COL, FileAccess.WRITE)
	f.store_string("not a folder")
	f.close()
	var rep := BetaReset.new(tw.gs).run(true)
	assert_false(rep.ok)
	assert_true(str(rep.get("error", "")).contains("Mail"), str(rep.get("error", "")))
	assert_eq(be.keys("characters").size(), 2, "characters kept")
	var bia = be.load_doc("accounts", "bia")
	assert_eq(int(bia["spools"]), 200, "Spools kept")
	DirAccess.remove_absolute(dir + "/" + AccountMail.COL)
	PersistenceService._remove_tree(dir)

# ---- the Mail after the reset ---------------------------------------------------------------

## A character of `acc` in game, with its session's account document as a login leaves it.
func _player(name: String, acc: String, created := CREATED) -> ServerPlayer:
	var p := tw.spawn_player(name, "mage")
	p.account = acc
	var s: GameServer.Session = tw.gs.sessions[p.session_id]
	s.account = acc
	s.account_doc = be.load_doc("accounts", acc)
	s.account_doc["created_at"] = created
	return p

func _claim(p: ServerPlayer, id: String, choice := "") -> void:
	tw.send(p, {"t": Proto.C_MAIL_CLAIM, "id": id, "choice": choice})

func test_claim_once_for_every_character_of_the_account() -> void:
	_beta()
	BetaReset.new(tw.gs).run(true)
	var p := _player("Ana Nova", "ana")
	tw.gs.mail.on_login(p)
	var box = tw.last(p, Proto.S_MAIL_BOX)
	assert_eq(box.messages.size(), 2, "the Mail opens itself at login when something waits")
	_claim(p, "beta1:ana:pet")
	assert_true(p.pets.has("beta_frost_wisp"), "the pet chosen in the beta")
	_claim(p, "beta1:ana:wings")
	assert_false(p.cosmetics.has("pass_wings_angel"), "the wings need a choice")
	_claim(p, "beta1:ana:wings", "angel")
	assert_true(p.cosmetics.has("pass_wings_angel"))
	# once only: a second claim (another choice, a reconnection) gives nothing more
	_claim(p, "beta1:ana:wings", "demon")
	assert_false(p.cosmetics.has("pass_wings_demon"))
	assert_eq(str(_messages("ana").filter(func(m): return str(m.id).ends_with(":wings"))[0].choice), "angel")
	# nothing to trade: no token in the bag
	for st in p.inventory:
		assert_false(str(st.id).contains("token"))
	# another character of the account has them too, at login
	var q := _player("Ana Outra", "ana")
	assert_eq(tw.gs.mail.apply(q), 2)
	assert_true(q.pets.has("beta_frost_wisp") and q.cosmetics.has("pass_wings_angel"))
	assert_eq(tw.gs.mail.apply(q), 0, "applying again adds nothing")

func test_a_namesake_account_gets_nothing() -> void:
	_beta()
	BetaReset.new(tw.gs).run(true)
	var p := _player("Ana Falsa", "ana", CREATED + 5)     # "ana" deleted and made again by someone else
	tw.gs.mail.send(p)
	assert_eq(tw.last(p, Proto.S_MAIL_BOX).messages.size(), 0)
	_claim(p, "beta1:ana:pet")
	assert_false(p.pets.has("beta_frost_wisp"))
	assert_eq(int(_messages("ana")[0].claimed_at), 0, "still waiting for the real owner")

func test_another_accounts_message_cannot_be_claimed() -> void:
	_beta()
	BetaReset.new(tw.gs).run(true)
	_account("bia", 0)
	var p := _player("Bia Nova", "bia")
	_claim(p, "beta1:ana:pet")
	assert_false(p.pets.has("beta_frost_wisp"))
	assert_eq(int(_messages("ana")[0].claimed_at), 0)

func test_after_the_reset_the_beta_pass_cannot_be_claimed_again() -> void:
	_beta()
	BetaReset.new(tw.gs).run(true)
	var p := tw.spawn_player("Novo Heroi", "mage", "town", Vector2i(-1, -1), 50)
	for f in DUNGEONS:
		p.flags[f] = 1
	tw.send(p, {"t": Proto.C_PASS_CLAIM, "reward": "pet", "choice": "beta_ember_pup"})
	for st in p.inventory:
		assert_false(str(st.id).begins_with("pet_token"), "no beta token after the reset")
	tw.send(p, {"t": Proto.C_PASS_GET})
	assert_eq(str(tw.last(p, Proto.S_PASS).season), "s1", "the next season runs (D-118)")

# ---- once per account (owner, 2026-11-05) ---------------------------------------------------

func test_one_reward_of_each_kind_per_account() -> void:
	_account("gil", 0)
	_char("Gil Alto", "gil", DUNGEONS, BOSSES)                              # level 1, ready, not claimed
	var hi := _char("Gil Forte", "gil", DUNGEONS, {}, {"pet": "beta_dusk_moth"})
	hi["level"] = 80
	be.save_doc("characters", "gil_forte", hi)
	_char("Gil Baixo", "gil", DUNGEONS, {}, {"pet": "beta_moss_toad"})     # claimed too (the exploit)
	var rep := BetaReset.new(tw.gs).run(true)
	assert_true(rep.ok, str(rep.get("error", "")))
	assert_eq(int(rep.earned_by_characters), 4, "3 pets and 1 wings earned by characters")
	var m := _messages("gil")
	assert_eq(m.size(), 2, "one pet and one pair of wings for the account")
	var pet: Dictionary = m.filter(func(x): return str(x.id) == "beta1:gil:pet")[0]
	assert_eq(str(pet.fixed), "beta_dusk_moth", "a claimed one, the highest level")
	assert_eq(str(pet.character), "Gil Forte")

func test_the_character_the_account_recorded_keeps_it() -> void:
	_account("hana", 0, {"pass_claims": {"beta1": {"pet": "Hana Um"}}})
	_char("Hana Um", "hana", DUNGEONS, {}, {"pet": "beta_ember_pup"})
	var hi := _char("Hana Dois", "hana", DUNGEONS, {}, {"pet": "beta_frost_wisp"})
	hi["level"] = 99
	be.save_doc("characters", "hana_dois", hi)
	BetaReset.new(tw.gs).run(true)
	assert_eq(str(_messages("hana")[0].fixed), "beta_ember_pup")

func test_the_beta_pass_is_claimed_once_per_account() -> void:
	_account("ivo", 0)
	var a := _player("Ivo Um", "ivo")
	var b := _player("Ivo Dois", "ivo")
	tw.gs.sessions[b.session_id].account_doc = tw.gs.sessions[a.session_id].account_doc   # one account, one document
	for p in [a, b]:
		for f in DUNGEONS:
			p.flags[f] = 1
		p.inventory.clear()
	tw.send(a, {"t": Proto.C_PASS_CLAIM, "reward": "pet", "choice": "beta_ember_pup"})
	assert_eq(a.inventory.size(), 1, "the first character claims")
	tw.send(b, {"t": Proto.C_PASS_CLAIM, "reward": "pet", "choice": "beta_frost_wisp"})
	assert_eq(b.inventory.size(), 0, "another character of the account cannot")
	var r = tw.last(b, Proto.S_PASS).rewards.filter(func(x): return str(x.id) == "pet")[0]
	assert_eq(str(r.account_claimed), "Ivo Um")
	assert_eq(str(be.load_doc("accounts", "ivo").pass_claims.beta1.pet), "Ivo Um", "recorded in the account")
