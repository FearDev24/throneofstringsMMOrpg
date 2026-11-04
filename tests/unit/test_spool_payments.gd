extends TestCase
## Buying Spools on the website (D-106, SpoolPayments): orders, Mercado Pago's Checkout Pro
## through the Orders API and its notifications (with its API stubbed), amounts checked, credited
## once, refunds, the fake provider of dev servers, and what the website shows.

var tw: TestWorld
var web: WebApi
var calls: Array = []           # {method, url, headers, body} sent to the stubbed Mercado Pago
var mp_orders := {}             # Mercado Pago order id -> the order its API returns
var created := 0
var token := ""

func before_each() -> void:
	tw = TestWorld.make()
	web = WebApi.new(tw.gs)
	calls.clear()
	mp_orders.clear()
	created = 0
	web.handle("POST", "/api/register", {}, JSON.stringify({"account": "buyer", "password": "secret123", "email": "b@example.com"}), "1.2.3.4")
	token = web.handle("POST", "/api/login", {}, JSON.stringify({"account": "buyer", "password": "secret123"}), "1.2.3.4").body.token

## Mercado Pago with its Orders API answered here, at once.
func _mercadopago() -> void:
	tw.gs.cfg.site_url = "https://jogo.example"
	web.payments.provider = "mercadopago"
	web.payments.token = "APP_USR-test"
	web.payments.http = func(method: int, url: String, headers: PackedStringArray, body: String, done: Callable):
		calls.append({"method": method, "url": url, "headers": headers, "body": body})
		if method == HTTPClient.METHOD_POST and url.ends_with("/v1/orders"):
			created += 1
			var b = JSON.parse_string(body)
			var id := "ORDX%04d" % created
			mp_orders[id] = {"id": id, "status": "created", "status_detail": "created", "currency": "BRL",
				"total_amount": b.total_amount, "total_paid_amount": "0.00", "external_reference": b.external_reference}
			done.call(201, {"id": id, "status": "created", "checkout_url": "https://www.mercadopago.com.br/checkout/v1/redirect?order_id=" + id})
		elif method == HTTPClient.METHOD_GET and url.contains("/v1/orders/"):
			var id := url.get_slice("/v1/orders/", 1)
			done.call(200 if mp_orders.has(id) else 404, mp_orders.get(id, {}))

func _auth() -> Dictionary:
	return {"authorization": "Bearer " + token}

func _buy(pack: String) -> Dictionary:
	return web.handle("POST", "/api/spools/checkout", _auth(), JSON.stringify({"pack": pack, "rules": SpoolPayments.RULES_VERSION}), "1.2.3.4")

func _doc() -> Dictionary:
	return web.payments.account_doc("buyer")

## The Mercado Pago order behind one of ours.
func _mp(oid: String) -> String:
	return str(_doc()["orders"][oid]["mp_order"])

## Mercado Pago's side changes: status, amount paid, currency.
func _mp_set(oid: String, status: String, paid := "", currency := "BRL", card := false) -> String:
	var id := _mp(oid)
	var m: Dictionary = mp_orders[id]
	m["status"] = status
	m["currency"] = currency
	m["transactions"] = {"payments": [{"payment_method": {"id": "master" if card else "pix", "type": "credit_card" if card else "bank_transfer"}}]}
	m["total_paid_amount"] = paid if paid != "" else (str(m["total_amount"]) if status == "processed" else "0.00")
	return id

func _notify(mp_id: String) -> Dictionary:
	return web.handle("POST", "/api/payments/mp", {}, JSON.stringify({"action": "order.processed", "type": "order", "data": {"id": mp_id}}),
		"9.9.9.9", {"type": "order", "data.id": mp_id})

func test_packs_are_public_and_priced_on_the_server() -> void:
	var r := web.handle("GET", "/api/spools/packs", {}, "", "1.2.3.4")
	assert_eq(r.status, 200)
	assert_eq(r.body.packs.size(), 5)
	var by := {}
	for p in r.body.packs:
		by[p.id] = p
	assert_eq(by["punhado"].spools, 100)
	assert_eq(by["punhado"].price, 4.9)
	assert_eq(by["carretel"].spools, 210)
	assert_eq(by["tear"].spools, 2400)
	assert_eq(by["tear"].price, 99.9)
	assert_false(r.body.enabled, "off without an access token")

func test_buying_is_off_without_a_provider() -> void:
	var r := _buy("carretel")
	assert_eq(r.status, 503)
	assert_eq(r.body.code, "payments_off")
	assert_eq(web.handle("POST", "/api/spools/checkout", {}, "{}", "1.2.3.4").status, 401, "needs the site sign-in")

func test_checkout_creates_an_order_and_mercado_pagos_page() -> void:
	_mercadopago()
	var r := _buy("carretel")
	assert_eq(r.status, 200)
	assert_true(str(r.body.url).begins_with("https://www.mercadopago.com.br/"), "the payment page")
	var oid := str(r.body.order)
	var o: Dictionary = _doc()["orders"][oid]
	assert_eq(o.status, "pending")
	assert_eq(o.spools, 210)
	assert_eq(o.amount, 9.9)
	assert_eq(o.mp_order, "ORDX0001", "Mercado Pago's order id is kept")
	assert_true(calls[0].url.ends_with("/v1/orders"), "the Orders API")
	var body = JSON.parse_string(calls[0].body)
	assert_eq(body.type, "online")
	assert_eq(body.processing_mode, "manual")
	assert_eq(body.total_amount, "9.90", "the price comes from the server")
	assert_eq(body.items[0].unit_price, "9.90")
	assert_eq(body.external_reference, "buyer-" + oid)
	assert_eq(body.config.online.auto_return, "approved")
	assert_true(str(body.config.online.success_url).begins_with("https://jogo.example/conta.html?compra=" + oid))
	assert_true(Array(calls[0].headers).has("Authorization: Bearer APP_USR-test"), "the token goes only to Mercado Pago")
	assert_true(Array(calls[0].headers).has("X-Idempotency-Key: " + oid), "no duplicate orders on a retry")
	assert_eq(_buy("nope").body.code, "bad_pack")

func test_a_processed_order_credits_once() -> void:
	_mercadopago()
	var oid := str(_buy("carretel").body.order)
	var id := _mp_set(oid, "processed")
	assert_eq(_notify(id).status, 200)
	assert_eq(int(_doc().get("spools", 0)), 210, "credited after reading the order from the API")
	assert_eq(_doc()["orders"][oid].status, "paid")
	_notify(id)
	_notify(id)
	assert_eq(int(_doc().get("spools", 0)), 210, "never twice")
	assert_eq(_notify("ORDNOPE1").status, 200, "an unknown order is ignored")
	assert_eq(_notify("../v1/x").status, 200, "a bad id is not even looked up")
	assert_eq(int(_doc().get("spools", 0)), 210)

func test_the_notification_body_is_never_trusted() -> void:
	_mercadopago()
	var oid := str(_buy("tear").body.order)
	var id := _mp(oid)
	# a forged notification that claims the order was processed: the API still says "created"
	web.handle("POST", "/api/payments/mp", {}, JSON.stringify({"type": "order", "data": {"id": id, "status": "processed",
		"external_reference": "buyer-" + oid, "total_paid_amount": "99.90"}}), "6.6.6.6", {"type": "order", "data.id": id})
	assert_eq(int(_doc().get("spools", 0)), 0)
	_mp_set(oid, "processed", "4.90")
	_notify(id)
	assert_eq(int(_doc().get("spools", 0)), 0, "the amount paid must cover the pack")
	_mp_set(oid, "processed", "", "USD")
	_notify(id)
	assert_eq(int(_doc().get("spools", 0)), 0, "and the currency")
	_mp_set(oid, "action_required")
	_notify(id)
	assert_eq(_doc()["orders"][oid].status, "pending", "Pix not paid yet")
	_mp_set(oid, "processed")
	_notify(id)
	assert_eq(int(_doc().get("spools", 0)), 2400)

func test_another_order_cannot_pay_this_one() -> void:
	_mercadopago()
	var cheap := str(_buy("punhado").body.order)
	var dear := str(_buy("tear").body.order)
	var cheap_id := _mp_set(cheap, "processed")
	mp_orders[cheap_id]["external_reference"] = "buyer-" + dear     # a paid R$ 4,90 pointing at the R$ 99,90 order
	_notify(cheap_id)
	assert_eq(int(_doc().get("spools", 0)), 0)
	assert_eq(_doc()["orders"][dear].status, "pending")

func test_failed_and_refunded_orders() -> void:
	_mercadopago()
	var a := str(_buy("punhado").body.order)
	_notify(_mp_set(a, "failed"))
	assert_eq(_doc()["orders"][a].status, "rejected")
	var e := str(_buy("punhado").body.order)
	_notify(_mp_set(e, "expired"))
	assert_eq(_doc()["orders"][e].status, "expired")
	var b := str(_buy("carretel").body.order)
	var id := _mp_set(b, "processed")
	_notify(id)
	assert_eq(int(_doc()["spools"]), 210)
	var d := _doc()
	d["spools"] = 10                       # 200 already spent in the Store
	tw.gs.persistence.save_account("buyer", d)
	_mp_set(b, "refunded")
	_notify(id)
	assert_eq(int(_doc()["spools"]), -200, "taken back; a negative balance until it is settled")
	assert_eq(_doc()["orders"][b].status, "refunded")
	_notify(id)
	assert_eq(int(_doc()["spools"]), -200, "once")

func test_signature_is_checked_when_a_secret_is_set() -> void:
	_mercadopago()
	web.payments.webhook_secret = "s3cret"
	var oid := str(_buy("carretel").body.order)
	var id := _mp_set(oid, "processed")
	var h := HMACContext.new()
	h.start(HashingContext.HASH_SHA256, "s3cret".to_utf8_buffer())
	h.update(("id:%s;request-id:req-1;ts:1700000000;" % id.to_lower()).to_utf8_buffer())
	var good := {"x-signature": "ts=1700000000,v1=" + h.finish().hex_encode(), "x-request-id": "req-1"}
	var bad := {"x-signature": "ts=1700000000,v1=00ff", "x-request-id": "req-1"}
	var q := {"type": "order", "data.id": id}
	assert_eq(web.handle("POST", "/api/payments/mp", bad, "{}", "9.9.9.9", q).status, 401)
	assert_eq(int(_doc().get("spools", 0)), 0)
	assert_eq(web.handle("POST", "/api/payments/mp", {}, "{}", "9.9.9.9", q).status, 401, "no signature")
	assert_eq(web.handle("POST", "/api/payments/mp", good, "{}", "9.9.9.9", q).status, 200)
	assert_eq(int(_doc().get("spools", 0)), 210)

func test_a_lost_notification_is_found_when_the_site_asks() -> void:
	_mercadopago()
	var oid := str(_buy("novelo").body.order)
	_mp_set(oid, "processed")
	var r := web.handle("GET", "/api/spools/order", _auth(), "", "1.2.3.4", {"id": oid})
	assert_eq(r.status, 200)
	assert_eq(int(_doc().get("spools", 0)), 440, "read from Mercado Pago by its order id")
	r = web.handle("GET", "/api/spools/order", _auth(), "", "1.2.3.4", {"id": oid})
	assert_eq(r.body.order.status, "paid")
	assert_eq(r.body.spools, 440)
	assert_eq(web.handle("GET", "/api/spools/order", _auth(), "", "1.2.3.4", {"id": "zzz"}).status, 404)

func test_open_orders_are_limited_and_expire() -> void:
	_mercadopago()
	for i in SpoolPayments.MAX_PENDING:
		assert_eq(_buy("punhado").status, 200)
	assert_eq(_buy("punhado").body.code, "too_many_orders")
	tw.gs.unix_offset += SpoolPayments.PENDING_TTL_S + 10
	token = web.handle("POST", "/api/login", {}, JSON.stringify({"account": "buyer", "password": "secret123"}), "1.2.3.4").body.token
	assert_eq(_buy("punhado").status, 200, "old unpaid orders expired")

func test_an_online_character_gets_the_spools_at_once() -> void:
	_mercadopago()
	var p := tw.spawn_player("Shopper", "mage")
	var s: GameServer.Session = tw.gs.sessions[p.session_id]
	s.account = "buyer"
	s.account_doc = tw.gs.persistence.load_account("buyer")
	var oid := str(_buy("carretel").body.order)
	_notify(_mp_set(oid, "processed"))
	assert_eq(tw.gs.shop.spools(p), 210, "the game's copy of the account has them")
	assert_true(tw.msgs(p, Proto.S_NOTICE).any(func(n): return str(n.text).contains("+210 Spools")), "and the player is told")
	assert_eq(int(tw.gs.persistence.load_account("buyer").get("spools", 0)), 210, "saved")
	tw.send(p, {"t": Proto.C_CASH_BUY, "product": "premium_7"})
	assert_eq(tw.gs.shop.spools(p), 140, "and can spend them")
	var a := web.handle("GET", "/api/account", _auth(), "", "1.2.3.4")
	assert_eq(a.body.spools, 140, "the website shows the live balance")
	assert_eq(a.body.orders[0].status, "paid")

func test_fake_provider_is_for_dev_servers_only() -> void:
	tw.gs.cfg.payments_provider = "fake"
	tw.gs.cfg.dev_mode = false
	assert_false(SpoolPayments.new(tw.gs).enabled(), "refused on a public server")
	tw.gs.cfg.dev_mode = true
	web.payments = SpoolPayments.new(tw.gs)
	assert_true(web.payments.enabled())
	var r := _buy("fuso")
	assert_true(str(r.body.url).contains("teste=1"))
	var ok := web.handle("POST", "/api/payments/fake/approve", _auth(), JSON.stringify({"order": r.body.order}), "1.2.3.4")
	assert_eq(ok.body.result, "paid")
	assert_eq(int(_doc()["spools"]), 1150)
	_mercadopago()
	assert_eq(web.handle("POST", "/api/payments/fake/approve", _auth(), JSON.stringify({"order": r.body.order}), "1.2.3.4").status, 404,
		"no fake approvals with the real provider")

func test_query_string_is_parsed() -> void:
	var req := WebApi.parse_request("POST /api/payments/mp?data.id=ORD01JQ&type=order HTTP/1.1\r\nContent-Length: 0\r\n\r\n".to_ascii_buffer())
	assert_eq(req.path, "/api/payments/mp")
	assert_eq(req.query["data.id"], "ORD01JQ")
	assert_eq(req.query["type"], "order")

func test_the_purchase_rules_must_be_accepted() -> void:
	_mercadopago()
	var r := web.handle("POST", "/api/spools/checkout", _auth(), JSON.stringify({"pack": "punhado"}), "1.2.3.4")
	assert_eq(r.body.code, "rules", "no tick on \"Li e concordo\": no order")
	r = web.handle("POST", "/api/spools/checkout", _auth(), JSON.stringify({"pack": "punhado", "rules": SpoolPayments.RULES_VERSION - 1}), "1.2.3.4")
	assert_eq(r.body.code, "rules", "an older version of the rules")
	assert_true(calls.is_empty(), "nothing sent to Mercado Pago")
	var oid := str(_buy("punhado").body.order)
	assert_eq(int(_doc()["orders"][oid]["rules"]), SpoolPayments.RULES_VERSION, "the accepted rules stay with the order")

## Refunds and chargebacks: each one is recorded; the second warns, the third locks buying.
func _refunded(pack: String, kind := "refunded") -> void:
	var oid := str(_buy(pack).body.order)
	var id := _mp_set(oid, "processed")
	_notify(id)
	_mp_set(oid, kind)
	_notify(id)

func test_refund_abuse_locks_buying() -> void:
	_mercadopago()
	var p := tw.spawn_player("Refunder", "mage")
	var s: GameServer.Session = tw.gs.sessions[p.session_id]
	s.account = "buyer"
	s.account_doc = tw.gs.persistence.load_account("buyer")
	_refunded("punhado")
	var a := web.handle("GET", "/api/account", _auth(), "", "1.2.3.4")
	assert_eq(a.body.refunds, 1)
	assert_false(a.body.buy_locked)
	_refunded("punhado", "charged_back")
	assert_true(tw.msgs(p, Proto.S_NOTICE).any(func(n): return str(n.text).contains("One more locks buying")), "the second warns")
	assert_eq(_buy("punhado").status, 200, "still allowed after two")
	_refunded("carretel")
	assert_true(_doc().has("buy_locked"), "the third locks buying")
	assert_true(tw.msgs(p, Proto.S_NOTICE).any(func(n): return str(n.text).contains("locked")))
	var r := _buy("punhado")
	assert_eq(r.status, 403)
	assert_eq(r.body.code, "buy_locked")
	a = web.handle("GET", "/api/account", _auth(), "", "1.2.3.4")
	assert_eq(a.body.refunds, 3)
	assert_true(a.body.buy_locked)
	assert_eq(int(_doc()["spools"]), 0, "every refunded purchase was taken back")
	# the team reviews and lets the account buy again; the history stays
	assert_true(SpoolPayments.unlock(tw.gs, "buyer").contains("can buy Spools again"))
	assert_eq(_buy("punhado").status, 200)
	_refunded("punhado")
	assert_true(_doc().has("buy_locked"), "the next refund locks it again")
	assert_eq(_doc()["refunds"].size(), 4)

## The account online in game, as "buyer".
func _online(name: String) -> ServerPlayer:
	var p := tw.spawn_player(name, "mage")
	var s: GameServer.Session = tw.gs.sessions[p.session_id]
	s.account = "buyer"
	s.account_doc = tw.gs.persistence.load_account("buyer")
	return p

func test_first_card_purchase_waits_two_hours() -> void:
	_mercadopago()
	var p := _online("Carder")
	var a := str(_buy("carretel").body.order)
	_notify(_mp_set(a, "processed", "", "BRL", true))
	assert_eq(_doc()["orders"][a].status, "holding", "the first card purchase is held")
	assert_eq(int(_doc().get("spools", 0)), 0, "no Spools yet")
	assert_true(tw.msgs(p, Proto.S_NOTICE).any(func(n): return str(n.text).contains("arrive in 2 hours")))
	var r := web.handle("GET", "/api/spools/order", _auth(), "", "1.2.3.4", {"id": a})
	assert_eq(r.body.order.status, "holding")
	assert_true(int(r.body.order.release_at) > tw.gs.unix_time(), "the page shows when they arrive")
	_notify(_mp_id_of(a))
	assert_eq(int(_doc().get("spools", 0)), 0, "a repeated notification does not credit it early")
	tw.gs.unix_offset += SpoolPayments.CARD_HOLD_S + 1
	token = web.handle("POST", "/api/login", {}, JSON.stringify({"account": "buyer", "password": "secret123"}), "1.2.3.4").body.token
	web.payments._next_release_s = 0
	web.payments.tick()
	assert_eq(int(_doc()["spools"]), 210, "released while playing")
	assert_eq(_doc()["orders"][a].status, "paid")
	assert_eq(tw.gs.shop.spools(p), 210)
	var b := str(_buy("punhado").body.order)
	_notify(_mp_set(b, "processed", "", "BRL", true))
	assert_eq(int(_doc()["spools"]), 310, "the next card purchase arrives at once")
	var c := str(_buy("punhado").body.order)
	_notify(_mp_set(c, "processed"))
	assert_eq(int(_doc()["spools"]), 410, "Pix always arrives at once")

func _mp_id_of(oid: String) -> String:
	return _mp(oid)

func test_a_held_purchase_refunded_gives_nothing_but_counts() -> void:
	_mercadopago()
	var a := str(_buy("tear").body.order)
	var id := _mp_set(a, "processed", "", "BRL", true)
	_notify(id)
	_mp_set(a, "charged_back", "", "BRL", true)
	_notify(id)
	assert_eq(_doc()["orders"][a].status, "charged_back")
	assert_eq(int(_doc().get("spools", 0)), 0, "nothing given, nothing taken")
	assert_eq(_doc()["refunds"].size(), 1, "but it counts")
	tw.gs.unix_offset += SpoolPayments.CARD_HOLD_S + 1
	assert_eq(web.payments.release_due("buyer"), 0, "never released")
	assert_true(tw.gs.announce.staff_sent.any(func(t): return str(t).contains("chargeback")), "the team is told")

func test_cosmetics_bought_with_refunded_spools_are_held() -> void:
	_mercadopago()
	var p := _online("Wolfy")
	tw.gs.shop.add_spools(p, 50, "test")
	var a := str(_buy("novelo").body.order)
	var id := _mp_set(a, "processed")
	_notify(id)
	assert_eq(tw.gs.shop.spools(p), 490)
	tw.send(p, {"t": Proto.C_CASH_BUY, "product": "cosmetic_ancestral_wolf"})
	assert_true(tw.gs.shop.owns_cosmetic(p, "ancestral_wolf"))
	tw.send(p, {"t": Proto.C_COSMETIC_SET, "id": "ancestral_wolf"})
	assert_eq(p.cosmetic, "ancestral_wolf")
	assert_eq(tw.gs.shop.spools(p), 190)
	_mp_set(a, "refunded")
	_notify(id)
	assert_eq(tw.gs.shop.spools(p), -250, "440 taken back")
	assert_false(tw.gs.shop.owns_cosmetic(p, "ancestral_wolf"), "held while the balance is negative")
	assert_eq(p.cosmetic, "", "and taken off")
	assert_true(tw.msgs(p, Proto.S_NOTICE).any(func(n): return str(n.text).contains("held until it is settled")))
	assert_true(tw.gs.announce.staff_sent.any(func(t): return str(t).contains("refund") and str(t).contains("buyer")), "the team is told")
	tw.gs.shop.add_spools(p, 1, "sponsor")
	assert_eq(tw.gs.shop.spools(p), -249, "a gain pays the debt off, it never erases it")
	assert_false(tw.gs.shop.owns_cosmetic(p, "ancestral_wolf"))
	tw.gs.shop.add_spools(p, 249, "GM")
	assert_eq(tw.gs.shop.spools(p), 0)
	assert_true(tw.gs.shop.owns_cosmetic(p, "ancestral_wolf"), "back once the balance is settled")

# ---- beta purchase ledger and launch bonus (D-109) -----------------------------------------
func _verify_email() -> void:
	var d := _doc()
	d["email_verified"] = true
	tw.gs.persistence.save_account("buyer", d)

func test_beta_purchases_are_recorded_for_the_launch_bonus() -> void:
	_mercadopago()
	_verify_email()
	var a := str(_buy("novelo").body.order)
	_notify(_mp_set(a, "processed"))
	var b := str(_buy("carretel").body.order)
	var bid := _mp_set(b, "processed")
	_notify(bid)
	var c := str(_buy("tear").body.order)            # never paid
	var t := web.payments.launch_bonus("buyer")
	assert_eq(t.bought, 650, "440 + 210")
	assert_eq(t.bonus, 325, "+50%")
	_mp_set(b, "refunded")
	_notify(bid)
	t = web.payments.launch_bonus("buyer")
	assert_eq(t.bought, 440, "a refunded purchase does not count")
	assert_eq(t.bonus, 220)
	assert_false(web.payments.ledger("buyer")["orders"].has(c), "an unpaid order is not a purchase")
	assert_eq(web.payments.ledger("buyer").get("email", ""), "b@example.com", "the confirmed e-mail is kept")
	var acc := web.handle("GET", "/api/account", _auth(), "", "1.2.3.4")
	assert_eq(acc.body.launch_bonus.bought, 440, "the page shows it")
	assert_eq(acc.body.launch_bonus.bonus, 220)
	assert_true(web.handle("GET", "/api/spools/packs", {}, "", "1.2.3.4").body.has("launch_bonus"))

func test_test_payments_never_count() -> void:
	_mercadopago()
	var a := str(_buy("tear").body.order)
	var id := _mp_set(a, "processed")
	mp_orders[id]["id"] = id             # the stub keeps its id; mark the order as a sandbox one
	_doc()["orders"][a]["mp_order"] = "ORDTST" + id
	web.payments.sync_ledger("buyer", _doc())
	assert_eq(web.payments.launch_bonus("buyer").bought, 0, "sandbox (ORDTST) purchases give no bonus")

func test_the_ledger_survives_a_reset_and_pays_once() -> void:
	_mercadopago()
	_verify_email()
	var a := str(_buy("fuso").body.order)
	_notify(_mp_set(a, "processed"))
	assert_eq(int(_doc()["spools"]), 1150)
	# the launch reset: the account is gone
	var store: Dictionary = tw.gs.persistence.backend.store
	store["accounts"].erase("buyer")
	assert_false(tw.gs.persistence.account_exists("buyer"))
	assert_eq(web.payments.launch_bonus("buyer").bought, 1150, "the ledger is kept apart")
	var r := web.payments.grant_launch_bonus()
	assert_true(r.contains("buyer"), "not found yet: " + r)
	# someone else takes the name, with another e-mail
	web.handle("POST", "/api/register", {}, JSON.stringify({"account": "buyer", "password": "secret123", "email": "other@example.com"}), "5.5.5.5")
	r = web.payments.grant_launch_bonus()
	assert_true(r.contains("another e-mail"), r)
	assert_eq(int(_doc().get("spools", 0)), 0, "the bonus never goes to a stranger")
	# the owner gets the name back with the same confirmed e-mail
	var d := _doc()
	d["email"] = "b@example.com"
	d["email_verified"] = true
	tw.gs.persistence.save_account("buyer", d)
	r = web.payments.grant_launch_bonus()
	assert_true(r.contains("given to 1 accounts (575 Spools)"), r)
	assert_eq(int(_doc()["spools"]), 575, "50% of 1150")
	web.payments.grant_launch_bonus()
	assert_eq(int(_doc()["spools"]), 575, "once")
	assert_true(web.payments.purchases_summary().contains("1 accounts already paid"))

## D-111: an approved purchase and a refund are e-mailed (only to a confirmed e-mail), once.
func _mails(subject: String) -> Array:
	return web.mailer.sent.filter(func(m): return str(m.subject).contains(subject))

func test_a_receipt_is_emailed_once_to_a_confirmed_email() -> void:
	_mercadopago()
	var a := str(_buy("punhado").body.order)
	_notify(_mp_set(a, "processed"))
	assert_eq(_mails("Comprovante").size(), 0, "never to an e-mail that is not confirmed")
	_verify_email()
	var b := str(_buy("carretel").body.order)
	var id := _mp_set(b, "processed")
	_notify(id)
	_notify(id)
	var got := _mails("Comprovante")
	assert_eq(got.size(), 1, "once per order")
	var m: Dictionary = got[0]
	assert_eq(m.to, "b@example.com")
	for want in ["Carretel", "210", "R$ 9,90", "Pix", b, id, "versão %d" % SpoolPayments.RULES_VERSION, "https://jogo.example/termos.html", "(Brasília)"]:
		assert_true(str(m.text).contains(want) and str(m.html).contains(want), "receipt shows " + want)
	# a first card purchase: the receipt on approval says when they arrive, none on release
	var c := str(_buy("punhado").body.order)
	_notify(_mp_set(c, "processed", "", "BRL", true))
	assert_eq(_doc()["orders"][c].status, "holding")
	got = _mails("Comprovante")
	assert_eq(got.size(), 2)
	assert_true(str(got[1].text).contains("Cartão") and str(got[1].text).contains("chegam em 2 horas"))
	tw.gs.unix_offset += SpoolPayments.CARD_HOLD_S + 1
	web.payments.release_due("buyer")
	assert_eq(_doc()["orders"][c].status, "paid")
	assert_eq(_mails("Comprovante").size(), 2, "no second receipt when the Spools are released")
	# a refund is e-mailed too
	_mp_set(b, "refunded")
	_notify(id)
	var rf := _mails("Reembolso")
	assert_eq(rf.size(), 1)
	assert_true(str(rf[0].text).contains("Carretéis descontados: 210") and str(rf[0].text).contains("Reembolsos nesta conta: 1"), str(rf[0].text))

func test_brasilia_time() -> void:
	assert_eq(MailText.brasilia(1793790000), "04/11/2026 08:00")
