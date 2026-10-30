extends TestCase
## Buying Spools on the website (D-106, SpoolPayments): orders, Mercado Pago's checkout and
## notifications (with its API stubbed), amounts checked, credited once, refunds, the fake
## provider of dev servers, and what the website shows.

var tw: TestWorld
var web: WebApi
var calls: Array = []           # {method, url, headers, body} sent to the stubbed Mercado Pago
var payments_api := {}          # payment id -> the payment Mercado Pago's API returns
var token := ""

func before_each() -> void:
	tw = TestWorld.make()
	web = WebApi.new(tw.gs)
	calls.clear()
	payments_api.clear()
	web.handle("POST", "/api/register", {}, JSON.stringify({"account": "buyer", "password": "secret123", "email": "b@example.com"}), "1.2.3.4")
	token = web.handle("POST", "/api/login", {}, JSON.stringify({"account": "buyer", "password": "secret123"}), "1.2.3.4").body.token

## Mercado Pago with its API answered here, at once.
func _mercadopago() -> void:
	tw.gs.cfg.site_url = "https://jogo.example"
	web.payments.provider = "mercadopago"
	web.payments.token = "APP_USR-test"
	web.payments.http = func(method: int, url: String, headers: PackedStringArray, body: String, done: Callable):
		calls.append({"method": method, "url": url, "headers": headers, "body": body})
		if url.ends_with("/checkout/preferences"):
			done.call(201, {"id": "pref-1", "init_point": "https://www.mercadopago.com.br/checkout/v1/redirect?pref_id=pref-1",
				"sandbox_init_point": "https://sandbox.mercadopago.com.br/checkout/v1/redirect?pref_id=pref-1"})
		elif url.contains("/v1/payments/search"):
			var found: Array = []
			for p in payments_api.values():
				if url.contains(str(p["external_reference"]).uri_encode()):
					found.append(p)
			done.call(200, {"results": found})
		elif url.contains("/v1/payments/"):
			var id := url.get_slice("/v1/payments/", 1)
			done.call(200 if payments_api.has(id) else 404, payments_api.get(id, {}))

func _auth() -> Dictionary:
	return {"authorization": "Bearer " + token}

func _buy(pack: String) -> Dictionary:
	return web.handle("POST", "/api/spools/checkout", _auth(), JSON.stringify({"pack": pack}), "1.2.3.4")

func _doc() -> Dictionary:
	return web.payments.account_doc("buyer")

func _notify(payment_id: String) -> Dictionary:
	return web.handle("POST", "/api/payments/mp", {}, JSON.stringify({"type": "payment", "data": {"id": payment_id}}),
		"9.9.9.9", {"type": "payment", "data.id": payment_id})

func _pay(id: String, order: String, status := "approved", amount := 9.9, currency := "BRL") -> void:
	payments_api[id] = {"id": int(id), "status": status, "transaction_amount": amount, "currency_id": currency,
		"external_reference": "buyer/" + order}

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
	var pref = JSON.parse_string(calls[0].body)
	assert_eq(pref.items[0].unit_price, 9.9, "the price comes from the server")
	assert_eq(pref.items[0].currency_id, "BRL")
	assert_eq(pref.external_reference, "buyer/" + oid)
	assert_eq(pref.notification_url, "https://jogo.example/api/payments/mp")
	assert_true(str(pref.back_urls.success).contains("compra=" + oid))
	assert_true(Array(calls[0].headers).has("Authorization: Bearer APP_USR-test"), "the token goes only to Mercado Pago")
	assert_eq(_buy("nope").body.code, "bad_pack")
	web.payments.token = "TEST-123"
	assert_true(str(_buy("punhado").body.url).begins_with("https://sandbox."), "test credentials use the sandbox page")

func test_an_approved_payment_credits_once() -> void:
	_mercadopago()
	var oid := str(_buy("carretel").body.order)
	_pay("1001", oid)
	assert_eq(_notify("1001").status, 200)
	assert_eq(int(_doc().get("spools", 0)), 210, "credited after reading the payment from the API")
	assert_eq(_doc()["orders"][oid].status, "paid")
	assert_eq(_doc()["orders"][oid].payment_id, "1001")
	_notify("1001")
	_notify("1001")
	assert_eq(int(_doc().get("spools", 0)), 210, "never twice")
	assert_eq(_notify("999999").status, 200, "an unknown payment is ignored")
	assert_eq(int(_doc().get("spools", 0)), 210)

func test_the_notification_body_is_never_trusted() -> void:
	_mercadopago()
	var oid := str(_buy("tear").body.order)
	# a forged notification with an "approved" body: the API has no such payment
	web.handle("POST", "/api/payments/mp", {}, JSON.stringify({"type": "payment", "data": {"id": "5"}, "status": "approved",
		"external_reference": "buyer/" + oid, "transaction_amount": 99.9}), "6.6.6.6", {"type": "payment", "data.id": "5"})
	assert_eq(int(_doc().get("spools", 0)), 0)
	# a real payment of a smaller amount for this order
	_pay("2002", oid, "approved", 4.9)
	_notify("2002")
	assert_eq(int(_doc().get("spools", 0)), 0, "the amount must match the pack")
	_pay("2003", oid, "approved", 99.9, "USD")
	_notify("2003")
	assert_eq(int(_doc().get("spools", 0)), 0, "and the currency")
	_pay("2004", oid, "pending", 99.9)
	_notify("2004")
	assert_eq(_doc()["orders"][oid].status, "pending", "Pix not paid yet")
	_pay("2004", oid, "approved", 99.9)
	_notify("2004")
	assert_eq(int(_doc().get("spools", 0)), 2400)

func test_rejected_and_refunded_payments() -> void:
	_mercadopago()
	var a := str(_buy("punhado").body.order)
	_pay("3001", a, "rejected", 4.9)
	_notify("3001")
	assert_eq(_doc()["orders"][a].status, "rejected")
	var b := str(_buy("carretel").body.order)
	_pay("3002", b)
	_notify("3002")
	assert_eq(int(_doc()["spools"]), 210)
	var d := _doc()
	d["spools"] = 10                       # 200 already spent in the Store
	tw.gs.persistence.save_account("buyer", d)
	_pay("3002", b, "refunded")
	_notify("3002")
	assert_eq(int(_doc()["spools"]), -200, "taken back; a negative balance until it is settled")
	assert_eq(_doc()["orders"][b].status, "refunded")
	_notify("3002")
	assert_eq(int(_doc()["spools"]), -200, "once")

func test_signature_is_checked_when_a_secret_is_set() -> void:
	_mercadopago()
	web.payments.webhook_secret = "s3cret"
	var oid := str(_buy("carretel").body.order)
	_pay("4001", oid)
	var h := HMACContext.new()
	h.start(HashingContext.HASH_SHA256, "s3cret".to_utf8_buffer())
	h.update("id:4001;request-id:req-1;ts:1700000000;".to_utf8_buffer())
	var good := {"x-signature": "ts=1700000000,v1=" + h.finish().hex_encode(), "x-request-id": "req-1"}
	var bad := {"x-signature": "ts=1700000000,v1=00ff", "x-request-id": "req-1"}
	var q := {"type": "payment", "data.id": "4001"}
	assert_eq(web.handle("POST", "/api/payments/mp", bad, "{}", "9.9.9.9", q).status, 401)
	assert_eq(int(_doc().get("spools", 0)), 0)
	assert_eq(web.handle("POST", "/api/payments/mp", {}, "{}", "9.9.9.9", q).status, 401, "no signature")
	assert_eq(web.handle("POST", "/api/payments/mp", good, "{}", "9.9.9.9", q).status, 200)
	assert_eq(int(_doc().get("spools", 0)), 210)

func test_a_lost_notification_is_found_when_the_site_asks() -> void:
	_mercadopago()
	var oid := str(_buy("novelo").body.order)
	_pay("5001", oid, "approved", 19.9)
	var r := web.handle("GET", "/api/spools/order", _auth(), "", "1.2.3.4", {"id": oid})
	assert_eq(r.status, 200)
	assert_eq(int(_doc().get("spools", 0)), 440, "looked up on Mercado Pago by its reference")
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
	_pay("6001", oid)
	_notify("6001")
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
	var req := WebApi.parse_request("POST /api/payments/mp?data.id=123&type=payment HTTP/1.1\r\nContent-Length: 0\r\n\r\n".to_ascii_buffer())
	assert_eq(req.path, "/api/payments/mp")
	assert_eq(req.query["data.id"], "123")
	assert_eq(req.query["type"], "payment")
