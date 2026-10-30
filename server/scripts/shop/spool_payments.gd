class_name SpoolPayments
extends RefCounted
## Buying Spools on the website (D-106, docs/WEBSITE.md "Buying Spools"): Mercado Pago Checkout
## Pro through the Orders API (POST /v1/orders, the buyer goes to its checkout_url). The server is
## the only source of truth: an order is paid only after the server reads it from Mercado Pago's
## own API (never because a browser or a notification says so), once per order, for the exact
## price of its pack in BRL.
##
##   "off"          no buying (the default, and when the access token is missing)
##   "mercadopago"  the access token comes from STRINGS_MP_ACCESS_TOKEN, only on the VM; the
##                  optional STRINGS_MP_WEBHOOK_SECRET checks the notifications' signature
##   "fake"         dev servers only (dev_mode): the site shows an "approve" button, for tests
##
## Orders live in the account document: "orders" {id: {pack, name, spools, amount, status,
## created, mp_order, paid_at}}. Mercado Pago gets external_reference "<account>-<order id>"
## (account names have no "-"). Statuses: pending, paid, rejected, failed, expired, refunded,
## charged_back.

const API := "https://api.mercadopago.com"
const MAX_PENDING := 5             # open orders per account
const KEEP_ORDERS := 50
const PENDING_TTL_S := 3 * 86400   # an unpaid order is forgotten after 3 days
const RECHECK_S := 10              # a pending order is looked up on Mercado Pago at most this often

var gs: GameServer
var provider := "off"
var token := ""
var webhook_secret := ""
var host: Node = null
## func(method: int, url: String, headers: PackedStringArray, body: String, done: Callable)
## with done(code: int, data). HTTPRequest by default; tests replace it.
var http: Callable
var _checked := {}                 # order id -> unix time of the last lookup on Mercado Pago

func _init(p_gs: GameServer, p_host: Node = null) -> void:
	gs = p_gs
	host = p_host
	http = _http_request
	provider = gs.cfg.payments_provider
	token = OS.get_environment("STRINGS_MP_ACCESS_TOKEN")
	webhook_secret = OS.get_environment("STRINGS_MP_WEBHOOK_SECRET")
	match provider:
		"mercadopago":
			if token == "" or host == null or gs.cfg.site_url == "":
				gs.log.warn("pay", "payments_provider=mercadopago needs STRINGS_MP_ACCESS_TOKEN and site_url: buying Spools is off")
				provider = "off"
		"fake":
			if not gs.cfg.dev_mode:
				gs.log.warn("pay", "payments_provider=fake is for dev servers only: buying Spools is off")
				provider = "off"
		"off":
			pass
		_:
			gs.log.warn("pay", "unknown payments_provider %s: buying Spools is off" % provider)
			provider = "off"

func enabled() -> bool:
	return provider != "off"

# ---- packs and orders ----------------------------------------------------------------------
func packs() -> Array:
	return gs.shop.cfg.get("spool_packs", []) if gs.shop != null else []

func _pack(id: String) -> Dictionary:
	for p in packs():
		if str(p["id"]) == id:
			return p
	return {}

func public_packs() -> Array:
	var out: Array = []
	for p in packs():
		out.append({"id": str(p["id"]), "name": str(p["name"]), "spools": int(p["spools"]),
			"bonus": int(p.get("bonus", 0)), "price": float(p["price"])})
	return out

## The account's live document: the game session's copy when it is online (so the game and the
## website never overwrite each other), otherwise the saved one.
func account_doc(acc: String):
	for s in gs.sessions.values():
		if s.account == acc and not s.account_doc.is_empty():
			return s.account_doc
	return gs.persistence.load_account(acc)

func _save(acc: String, doc: Dictionary) -> bool:
	if not gs.persistence.save_account(acc, doc):
		return false
	for s in gs.sessions.values():
		if s.account == acc:
			s.account_doc = doc
	return true

static func public_order(id: String, o: Dictionary) -> Dictionary:
	return {"id": id, "pack": str(o.get("pack", "")), "name": str(o.get("name", "")),
		"spools": int(o.get("spools", 0)), "amount": float(o.get("amount", 0)),
		"status": str(o.get("status", "")), "created": int(o.get("created", 0)), "paid_at": int(o.get("paid_at", 0))}

## The latest orders of an account, newest first (what the website shows).
static func public_orders(doc: Dictionary, n := 10) -> Array:
	var orders: Dictionary = doc.get("orders", {})
	var ids: Array = orders.keys()
	ids.sort_custom(func(a, b): return int(orders[a].get("created", 0)) > int(orders[b].get("created", 0)))
	var out: Array = []
	for id in ids.slice(0, n):
		out.append(public_order(str(id), orders[id]))
	return out

## Unpaid orders older than PENDING_TTL_S expire; only the newest KEEP_ORDERS are kept.
func _tidy(doc: Dictionary) -> void:
	var orders: Dictionary = doc.get("orders", {})
	var now := gs.unix_time()
	for id in orders:
		var o: Dictionary = orders[id]
		if str(o.get("status", "")) == "pending" and now - int(o.get("created", now)) > PENDING_TTL_S:
			o["status"] = "expired"
	if orders.size() > KEEP_ORDERS:
		var ids: Array = orders.keys()
		ids.sort_custom(func(a, b): return int(orders[a].get("created", 0)) > int(orders[b].get("created", 0)))
		for id in ids.slice(KEEP_ORDERS):
			orders.erase(id)
	doc["orders"] = orders

static func _res(status: int, code: String, text: String) -> Dictionary:
	return {"status": status, "body": {"ok": false, "code": code, "text": text}}

## Starts a purchase: saves a pending order and asks Mercado Pago for its checkout page.
## done({"status", "body"}) gets {"ok", "order", "url"}: the browser goes to that url to pay.
func checkout(acc: String, pack_id: String, done: Callable) -> void:
	if not enabled():
		done.call(_res(503, "payments_off", "Buying Spools is not available right now."))
		return
	var pack := _pack(pack_id)
	if pack.is_empty():
		done.call(_res(400, "bad_pack", "Unknown pack."))
		return
	var doc = account_doc(acc)
	if not doc is Dictionary:
		done.call(_res(401, "auth", "Sign in again."))
		return
	_tidy(doc)
	var pending := 0
	for o in doc["orders"].values():
		pending += 1 if str(o.get("status", "")) == "pending" else 0
	if pending >= MAX_PENDING:
		done.call(_res(429, "too_many_orders", "You have unpaid orders open. Pay one of them or wait for them to expire."))
		return
	var oid := Crypto.new().generate_random_bytes(8).hex_encode()
	doc["orders"][oid] = {"pack": str(pack["id"]), "name": str(pack["name"]), "spools": int(pack["spools"]),
		"amount": float(pack["price"]), "status": "pending", "created": gs.unix_time()}
	if not _save(acc, doc):
		done.call(_res(500, "server", "Could not save."))
		return
	gs.log.info("pay", "order %s: %s, %s (%d Spools, R$ %.2f)" % [oid, acc, pack["id"], int(pack["spools"]), float(pack["price"])])
	if provider == "fake":
		done.call({"status": 200, "body": {"ok": true, "order": oid, "url": "conta.html?compra=%s&teste=1#carreteis" % oid}})
		return
	var back := "%s/conta.html?compra=%s" % [gs.cfg.site_url.rstrip("/"), oid]
	var price := "%.2f" % float(pack["price"])
	var body := {
		"type": "online",
		"processing_mode": "manual",
		"total_amount": price,
		"external_reference": ref_of(acc, oid),
		"description": "Strings: %s (%d Carretéis)" % [pack["name"], int(pack["spools"])],
		"items": [{"title": "Strings: %s (%d Carretéis)" % [pack["name"], int(pack["spools"])],
			"unit_price": price, "quantity": 1}],
		"config": {"online": {"success_url": back, "pending_url": back, "failure_url": back, "auto_return": "approved"}},
	}
	http.call(HTTPClient.METHOD_POST, API + "/v1/orders", _headers(oid), JSON.stringify(body), func(code: int, data):
		var d = account_doc(acc)
		var o: Dictionary = d.get("orders", {}).get(oid, {}) if d is Dictionary else {}
		var url := str(data.get("checkout_url", "")) if data is Dictionary else ""
		var mp_id := str(data.get("id", "")) if data is Dictionary else ""
		if code < 200 or code >= 300 or not url.begins_with("https://") or mp_id == "":
			gs.log.error("pay", "Mercado Pago did not create the checkout of order %s (HTTP %d): %s" % [oid, code, JSON.stringify(data).left(300)])
			if not o.is_empty():
				o["status"] = "failed"
				_save(acc, d)
			done.call(_res(502, "payments_down", "The payment service did not answer. Try again in a few minutes."))
			return
		if not o.is_empty():
			o["mp_order"] = mp_id
			_save(acc, d)
		done.call({"status": 200, "body": {"ok": true, "order": oid, "url": url}}))

## Mercado Pago's external_reference of an order. Account names are [a-z0-9_]: no "-".
static func ref_of(acc: String, oid: String) -> String:
	return "%s-%s" % [acc, oid]

func _headers(idempotency := "") -> PackedStringArray:
	var h := PackedStringArray(["Authorization: Bearer " + token, "Content-Type: application/json", "Accept: application/json"])
	if idempotency != "":
		h.append("X-Idempotency-Key: " + idempotency)
	return h

# ---- payments ------------------------------------------------------------------------------
## Applies an order read from Mercado Pago's Orders API (or the fake provider) to our order.
## Returns what happened: "paid", "already", "reversed", "rejected", "pending", "mismatch" or
## "unknown". Mercado Pago's statuses: created / action_required (waiting), processed
## (accredited, partially_refunded), refunded, charged_back, failed, canceled, expired.
func apply_order(mp: Dictionary) -> String:
	var ref := str(mp.get("external_reference", ""))
	var cut := ref.rfind("-")
	if cut < 1:
		gs.log.warn("pay", "Mercado Pago order %s has no order reference" % str(mp.get("id", "")))
		return "unknown"
	var acc := ref.substr(0, cut)
	var oid := ref.substr(cut + 1)
	var doc = account_doc(acc)
	if not doc is Dictionary or not doc.get("orders", {}).has(oid):
		gs.log.warn("pay", "Mercado Pago order %s for an unknown order %s" % [str(mp.get("id", "")), ref])
		return "unknown"
	var o: Dictionary = doc["orders"][oid]
	if str(o.get("mp_order", "")) != "" and str(o["mp_order"]) != str(mp.get("id", "")):
		gs.log.error("pay", "Mercado Pago order %s does not belong to order %s" % [str(mp.get("id", "")), ref])
		return "mismatch"
	var status := str(mp.get("status", ""))
	var was := str(o.get("status", ""))
	match status:
		"processed":
			if was == "paid":
				return "already"
			var amount := float(o["amount"])
			if str(mp.get("currency", "")) != "BRL" or absf(float(mp.get("total_amount", 0)) - amount) > 0.005 \
					or float(mp.get("total_paid_amount", 0)) + 0.005 < amount:
				gs.log.error("pay", "Mercado Pago order %s does not match order %s: %s %s paid %s, expected BRL %.2f" % [str(mp.get("id", "")), ref,
					str(mp.get("currency", "")), str(mp.get("total_amount", "")), str(mp.get("total_paid_amount", "")), amount])
				return "mismatch"
			doc["spools"] = int(doc.get("spools", 0)) + int(o["spools"])
			o["status"] = "paid"
			o["mp_order"] = str(mp.get("id", ""))
			o["paid_at"] = gs.unix_time()
			if not _save(acc, doc):
				gs.log.error("pay", "could not save the paid order %s" % ref)
				return "pending"
			gs.log.info("pay", "order %s paid (Mercado Pago %s): +%d Spools, now %d" % [ref, o["mp_order"], int(o["spools"]), int(doc["spools"])])
			_tell(acc, "Payment approved: +%d Spools. Thank you for supporting Strings!" % int(o["spools"]))
			return "paid"
		"refunded", "charged_back":
			if was != "paid":
				return "rejected"
			# the Spools go back; already spent ones leave a negative balance until it is settled
			doc["spools"] = int(doc.get("spools", 0)) - int(o["spools"])
			o["status"] = status
			_save(acc, doc)
			gs.log.warn("pay", "order %s %s: -%d Spools, now %d" % [ref, status, int(o["spools"]), int(doc["spools"])])
			_tell(acc, "A Spools purchase was refunded: -%d Spools." % int(o["spools"]))
			return "reversed"
		"failed", "canceled", "expired":
			if was == "pending":
				o["status"] = "expired" if status == "expired" else "rejected"
				_save(acc, doc)
			return "rejected"
	return "pending"

## The account's characters in game hear about it and see the new balance.
func _tell(acc: String, text: String) -> void:
	for s in gs.sessions.values():
		if s.account == acc and s.player != null:
			gs.notice(s.player, text, "info")
			if gs.shop != null:
				gs.shop.send(s.player)

## Mercado Pago's order ids are letters and digits ("ORD01JQ4S4KY8HWQ6NA5PXB65B3D3").
static func valid_mp_id(id: String) -> bool:
	if id.length() < 4 or id.length() > 64:
		return false
	for c in id:
		if not ((c >= "A" and c <= "Z") or (c >= "a" and c <= "z") or (c >= "0" and c <= "9")):
			return false
	return true

## Reads one order from Mercado Pago and applies it.
func fetch_order(mp_id: String) -> void:
	if provider != "mercadopago" or not valid_mp_id(mp_id):
		return
	http.call(HTTPClient.METHOD_GET, API + "/v1/orders/" + mp_id, _headers(), "", func(code: int, data):
		if code == 200 and data is Dictionary:
			apply_order(data)
		else:
			gs.log.warn("pay", "could not read Mercado Pago order %s (HTTP %d)" % [mp_id, code]))

## Mercado Pago's notification (webhook, the "Order (Mercado Pago)" event set in its panel). It
## only says which order changed: the order is then read from the API. The signature is checked
## when STRINGS_MP_WEBHOOK_SECRET is set.
func webhook(query: Dictionary, headers: Dictionary, body: String) -> Dictionary:
	if provider != "mercadopago":
		return _res(404, "not_found", "Unknown endpoint.")
	var m = JSON.new()
	var b = m.data if m.parse(body) == OK else {}
	if not b is Dictionary:
		b = {}
	var bd = b.get("data", {})
	var kind := str(query.get("type", b.get("type", "")))
	var id := str(query.get("data.id", bd.get("id", "") if bd is Dictionary else ""))
	if webhook_secret != "" and not signature_ok(webhook_secret, str(headers.get("x-signature", "")), str(headers.get("x-request-id", "")), id):
		gs.log.warn("pay", "notification with a bad signature (order %s)" % id)
		return _res(401, "bad_signature", "Bad signature.")
	if kind == "order":
		fetch_order(id)
	return {"status": 200, "body": {"ok": true}}

## Mercado Pago's x-signature: "ts=<unix>,v1=<hex HMAC-SHA256>" over
## "id:<data.id>;request-id:<x-request-id>;ts:<ts>;" (parts that are missing are left out).
static func signature_ok(secret: String, header: String, request_id: String, data_id: String) -> bool:
	var ts := ""
	var v1 := ""
	for part in header.split(","):
		var kv := part.strip_edges().split("=", true, 1)
		if kv.size() == 2:
			if kv[0] == "ts":
				ts = kv[1]
			elif kv[0] == "v1":
				v1 = kv[1].to_lower()
	if ts == "" or v1 == "":
		return false
	var manifest := ""
	if data_id != "":
		manifest += "id:%s;" % data_id.to_lower()
	if request_id != "":
		manifest += "request-id:%s;" % request_id
	manifest += "ts:%s;" % ts
	var h := HMACContext.new()
	h.start(HashingContext.HASH_SHA256, secret.to_utf8_buffer())
	h.update(manifest.to_utf8_buffer())
	return h.finish().hex_encode() == v1

## The order as the website shows it after paying. A pending order is also read from Mercado
## Pago (at most every RECHECK_S), in case its notification was lost.
func order_status(acc: String, oid: String) -> Dictionary:
	var doc = account_doc(acc)
	if not doc is Dictionary:
		return _res(401, "auth", "Sign in again.")
	var orders: Dictionary = doc.get("orders", {})
	if not orders.has(oid):
		return _res(404, "bad_order", "Unknown order.")
	var o: Dictionary = orders[oid]
	var now := gs.unix_time()
	if str(o.get("status", "")) == "pending" and str(o.get("mp_order", "")) != "" and now - int(_checked.get(oid, 0)) >= RECHECK_S:
		_checked[oid] = now
		fetch_order(str(o["mp_order"]))
	return {"status": 200, "body": {"ok": true, "order": public_order(oid, o), "spools": int(doc.get("spools", 0))}}

## Dev servers only: pays a pending order as if Mercado Pago had processed it.
func fake_approve(acc: String, oid: String) -> Dictionary:
	if provider != "fake":
		return _res(404, "not_found", "Unknown endpoint.")
	var doc = account_doc(acc)
	if not doc is Dictionary or not doc.get("orders", {}).has(oid):
		return _res(404, "bad_order", "Unknown order.")
	var o: Dictionary = doc["orders"][oid]
	var price := "%.2f" % float(o["amount"])
	var r := apply_order({"id": "FAKE" + oid, "status": "processed", "status_detail": "accredited", "currency": "BRL",
		"total_amount": price, "total_paid_amount": price, "external_reference": ref_of(acc, oid)})
	return {"status": 200, "body": {"ok": true, "result": r}}

# ---- HTTP ----------------------------------------------------------------------------------
func _http_request(method: int, url: String, headers: PackedStringArray, body: String, done: Callable) -> void:
	var req := HTTPRequest.new()
	req.timeout = 15.0
	host.add_child(req)
	req.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, raw: PackedByteArray):
		var j := JSON.new()
		var data = j.data if j.parse(raw.get_string_from_utf8()) == OK else null
		req.queue_free()
		done.call(code if result == HTTPRequest.RESULT_SUCCESS else 0, data))
	var err := req.request(url, headers, method, body)
	if err != OK:
		req.queue_free()
		done.call(0, null)
