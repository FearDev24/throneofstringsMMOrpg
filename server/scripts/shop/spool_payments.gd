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
## Refund abuse (docs/WEBSITE.md "Refunds"): every refund or chargeback takes its Spools back and
## is recorded in the account ("refunds"). The second one warns; the third locks buying Spools
## ("buy_locked") and goes to the GM audit log, where the team decides about the account itself.
const REFUND_WARN := 2
const REFUND_LOCK := 3
## Version of the purchase rules shown on the page; the buyer must accept them to buy.
const RULES_VERSION := 3
## Launch bonus (D-109): at the official launch, every account gets this share of the Spools it
## bought during the beta (real payments, refunds excluded), once.
const LAUNCH_BONUS := 0.5
## The purchase ledger lives apart from the accounts, so it survives the launch reset.
const LEDGER := "purchases"
## The first card purchase of an account waits this long before its Spools arrive (a stolen card
## is usually disputed within hours). Pix arrives at once.
const CARD_HOLD_S := 2 * 3600

var gs: GameServer
var provider := "off"
var token := ""
var webhook_secret := ""
var host: Node = null
## func(method: int, url: String, headers: PackedStringArray, body: String, done: Callable)
## with done(code: int, data). HTTPRequest by default; tests replace it.
var http: Callable
var _checked := {}                 # order id -> unix time of the last lookup on Mercado Pago
## Receipts: an approved purchase and a refund are e-mailed to the account's confirmed e-mail
## (proof for the buyer, and for the team in a dispute). WebApi hands over its Mailer.
var mailer: Mailer = null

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
	return live_doc(gs, acc)

static func live_doc(p_gs: GameServer, acc: String):
	for s in p_gs.sessions.values():
		if s.account == acc and not s.account_doc.is_empty():
			return s.account_doc
	return p_gs.persistence.load_account(acc)

func _save(acc: String, doc: Dictionary) -> bool:
	if not save_doc(gs, acc, doc):
		return false
	sync_ledger(acc, doc)
	return true

static func save_doc(p_gs: GameServer, acc: String, doc: Dictionary) -> bool:
	if not p_gs.persistence.save_account(acc, doc):
		return false
	for s in p_gs.sessions.values():
		if s.account == acc:
			s.account_doc = doc
	return true

## GM /buyunlock: lets a locked account buy Spools again. The refund history stays.
static func unlock(p_gs: GameServer, acc: String) -> String:
	var doc = live_doc(p_gs, acc)
	if not doc is Dictionary:
		return "No account %s." % acc
	if not doc.has("buy_locked"):
		return "%s can already buy Spools (%d refunds on record)." % [acc, doc.get("refunds", []).size()]
	doc.erase("buy_locked")
	save_doc(p_gs, acc, doc)
	return "%s can buy Spools again (%d refunds stay on record; the next one locks it again)." % [acc, doc.get("refunds", []).size()]

static func public_order(id: String, o: Dictionary) -> Dictionary:
	return {"id": id, "pack": str(o.get("pack", "")), "name": str(o.get("name", "")),
		"spools": int(o.get("spools", 0)), "amount": float(o.get("amount", 0)),
		"status": str(o.get("status", "")), "created": int(o.get("created", 0)), "paid_at": int(o.get("paid_at", 0)),
		"release_at": int(o.get("release_at", 0))}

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
## `rules` is the version of the purchase rules the buyer agreed to on the page (RULES_VERSION):
## it is kept with the order, as proof in a dispute.
func checkout(acc: String, pack_id: String, done: Callable, rules := 0) -> void:
	if not enabled():
		done.call(_res(503, "payments_off", "Buying Spools is not available right now."))
		return
	var pack := _pack(pack_id)
	if pack.is_empty():
		done.call(_res(400, "bad_pack", "Unknown pack."))
		return
	if rules != RULES_VERSION:
		done.call(_res(400, "rules", "Read and accept the purchase rules first."))
		return
	var doc = account_doc(acc)
	if not doc is Dictionary:
		done.call(_res(401, "auth", "Sign in again."))
		return
	if doc.has("buy_locked"):
		done.call(_res(403, "buy_locked", "Buying Spools is locked on this account after refunds. Talk to the team."))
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
		"amount": float(pack["price"]), "status": "pending", "created": gs.unix_time(), "rules": RULES_VERSION}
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
			if was == "paid" or was == "holding":
				return "already"
			var amount := float(o["amount"])
			if str(mp.get("currency", "")) != "BRL" or absf(float(mp.get("total_amount", 0)) - amount) > 0.005 \
					or float(mp.get("total_paid_amount", 0)) + 0.005 < amount:
				gs.log.error("pay", "Mercado Pago order %s does not match order %s: %s %s paid %s, expected BRL %.2f" % [str(mp.get("id", "")), ref,
					str(mp.get("currency", "")), str(mp.get("total_amount", "")), str(mp.get("total_paid_amount", "")), amount])
				return "mismatch"
			o["mp_order"] = str(mp.get("id", ""))
			o["card"] = paid_by_card(mp)
			if o["card"] and not _had_card_purchase(doc, oid):
				# first card purchase of this account: the Spools arrive after CARD_HOLD_S
				o["status"] = "holding"
				o["release_at"] = gs.unix_time() + CARD_HOLD_S
				o["receipt_at"] = gs.unix_time()
				if not _save(acc, doc):
					gs.log.error("pay", "could not save the held order %s" % ref)
					return "pending"
				_mail_receipt(acc, doc, oid)
				gs.log.info("pay", "order %s paid by card (Mercado Pago %s): first card purchase, %d Spools held for %d min" % [ref, o["mp_order"], int(o["spools"]), CARD_HOLD_S / 60])
				_tell(acc, "Payment approved! For safety, the Spools of a first card purchase arrive in %d hours." % (CARD_HOLD_S / 3600))
				return "holding"
			if not _credit(acc, doc, oid):
				return "pending"
			return "paid"
		"refunded", "charged_back":
			if was != "paid" and was != "holding":
				return "rejected"
			# the Spools go back; already spent ones leave a negative balance until it is settled
			# (a held order never gave its Spools: nothing to take back, but it still counts)
			if was == "paid":
				doc["spools"] = int(doc.get("spools", 0)) - int(o["spools"])
			o["status"] = status
			var held: Array = _hold_cosmetics(doc, int(o.get("paid_at", 0))) if was == "paid" else []
			var refunds: Array = doc.get("refunds", [])
			refunds.append({"order": oid, "kind": status, "spools": int(o["spools"]), "amount": float(o["amount"]), "at": gs.unix_time()})
			doc["refunds"] = refunds
			if refunds.size() >= REFUND_LOCK and not doc.has("buy_locked"):
				doc["buy_locked"] = {"at": gs.unix_time(), "refunds": refunds.size()}
			_save(acc, doc)
			gs.log.warn("pay", "order %s %s: -%d Spools, now %d (refunds on the account: %d)" % [ref, status, int(o["spools"]), int(doc.get("spools", 0)), refunds.size()])
			_mail_refund(acc, doc, oid, int(o["spools"]) if was == "paid" else 0)
			_tell(acc, "A Spools purchase was refunded: -%d Spools." % (int(o["spools"]) if was == "paid" else 0))
			if not held.is_empty():
				_tell(acc, "The balance is negative: %d Store cosmetics bought after that purchase are held until it is settled." % held.size())
				_cosmetics_changed(acc)
			gs.announce.post_staff(":warning: **%s**: %s of %s (R$ %.2f, %d Spools). Balance now %d. Refunds on the account: %d.%s" % [acc,
				"chargeback" if status == "charged_back" else "refund", str(o.get("name", "")), float(o["amount"]), int(o["spools"]),
				int(doc.get("spools", 0)), refunds.size(), " **Buying locked.**" if doc.has("buy_locked") else ""])
			if doc.has("buy_locked"):
				gs.security.audit(acc, "", "buying Spools locked after %d refunds/chargebacks: review the account (/buyunlock %s)" % [refunds.size(), acc])
				_tell(acc, "Buying Spools is locked on this account after %d refunds. The team will review it." % refunds.size())
			elif refunds.size() >= REFUND_WARN:
				gs.security.audit(acc, "", "%d refunds/chargebacks of Spools purchases" % refunds.size())
				_tell(acc, "This account has %d refunds. One more locks buying Spools and the account may be blocked." % refunds.size())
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

## Credits an order's Spools (once) and gives back cosmetics held for a negative balance.
func _credit(acc: String, doc: Dictionary, oid: String) -> bool:
	var o: Dictionary = doc["orders"][oid]
	doc["spools"] = int(doc.get("spools", 0)) + int(o["spools"])
	o["status"] = "paid"
	o["paid_at"] = gs.unix_time()
	o.erase("release_at")
	var receipt := not o.has("receipt_at")      # a held purchase got its receipt when approved
	if receipt:
		o["receipt_at"] = gs.unix_time()
	var back := restore_held(doc)
	if not _save(acc, doc):
		gs.log.error("pay", "could not save the paid order %s-%s" % [acc, oid])
		return false
	if receipt:
		_mail_receipt(acc, doc, oid)
	gs.log.info("pay", "order %s-%s paid (Mercado Pago %s): +%d Spools, now %d" % [acc, oid, str(o.get("mp_order", "")), int(o["spools"]), int(doc.get("spools", 0))])
	_tell(acc, "Payment approved: +%d Spools. Thank you for supporting Strings!" % int(o["spools"]))
	if back > 0:
		_cosmetics_changed(acc)
	return true

## The purchase receipt, once per order, to the account's e-mail if it is confirmed.
func _mail_receipt(acc: String, doc: Dictionary, oid: String) -> void:
	var to := _mail_to(doc)
	if to == "":
		return
	var r := _receipt_fields(acc, doc["orders"][oid], oid)
	mailer.send(to, "Comprovante de compra: %s Carretéis · %s" % [r["spools"], gs.cfg.mail_from_name],
		MailText.receipt_text(r), MailText.receipt_html(r))
	gs.log.info("pay", "receipt of order %s-%s e-mailed" % [acc, oid])

## The refund notice: what was taken back and the account's refund count.
func _mail_refund(acc: String, doc: Dictionary, oid: String, taken: int) -> void:
	var to := _mail_to(doc)
	if to == "":
		return
	var r := _receipt_fields(acc, doc["orders"][oid], oid)
	r["taken"] = str(taken)
	r["balance"] = str(int(doc.get("spools", 0)))
	r["refunds"] = str(doc.get("refunds", []).size())
	r["locked"] = doc.has("buy_locked")
	mailer.send(to, "Reembolso registrado: pedido %s · %s" % [oid, gs.cfg.mail_from_name],
		MailText.refund_text(r), MailText.refund_html(r))

func _mail_to(doc: Dictionary) -> String:
	if mailer == null or not bool(doc.get("email_verified", false)):
		return ""
	return str(doc.get("email", ""))

func _receipt_fields(acc: String, o: Dictionary, oid: String) -> Dictionary:
	var site := gs.cfg.site_url.rstrip("/")
	return {"account": acc, "order": oid, "mp_order": str(o.get("mp_order", "")), "pack": str(o.get("name", "")),
		"spools": str(int(o.get("spools", 0))), "amount": ("R$ %.2f" % float(o.get("amount", 0))).replace(".", ","),
		"method": "Cartão" if bool(o.get("card", false)) else "Pix",
		"date": MailText.brasilia(int(o.get("receipt_at", gs.unix_time()))),
		"rules": str(int(o.get("rules", 0))), "agreed": MailText.brasilia(int(o.get("created", 0))),
		"hold_h": str(CARD_HOLD_S / 3600) if str(o.get("status", "")) == "holding" else "",
		"link": site + "/conta.html#carreteis", "terms": site + "/termos.html"}

## The payment of a Mercado Pago order was made by a card (credit, debit or prepaid). Pix is
## "bank_transfer".
static func paid_by_card(mp: Dictionary) -> bool:
	var t = mp.get("transactions", {})
	for pay in (t.get("payments", []) if t is Dictionary else []):
		var pm = pay.get("payment_method", {}) if pay is Dictionary else {}
		if pm is Dictionary and str(pm.get("type", "")).contains("card"):
			return true
	return false

## The account already had a card purchase delivered (so later ones are not held).
static func _had_card_purchase(doc: Dictionary, except: String) -> bool:
	for id in doc.get("orders", {}):
		var o: Dictionary = doc["orders"][id]
		if str(id) != except and bool(o.get("card", false)) and str(o.get("status", "")) == "paid":
			return true
	return false

## Held first card purchases whose time is up get their Spools. Returns how many were released.
func release_due(acc: String) -> int:
	var doc = account_doc(acc)
	if not doc is Dictionary:
		return 0
	var n := 0
	for id in doc.get("orders", {}).keys():
		var o: Dictionary = doc["orders"][id]
		if str(o.get("status", "")) == "holding" and gs.unix_time() >= int(o.get("release_at", 0)):
			if _credit(acc, doc, str(id)):
				n += 1
	return n

var _next_release_s := 0
## Called often by WebApi.poll: releases held purchases of the accounts playing now (others get
## theirs when they open the website or log in).
func tick() -> void:
	var now := gs.unix_time()
	if now < _next_release_s:
		return
	_next_release_s = now + 30
	var seen := {}
	for s in gs.sessions.values():
		if s.account != "" and not seen.has(s.account) and not s.account_doc.is_empty():
			seen[s.account] = true
			for o in s.account_doc.get("orders", {}).values():
				if str(o.get("status", "")) == "holding":
					release_due(s.account)
					break

## A refund that leaves the balance negative holds the Store cosmetics bought since that
## purchase was paid (they come back when the balance is settled). Returns the held ids.
static func _hold_cosmetics(doc: Dictionary, since: int) -> Array:
	if int(doc.get("spools", 0)) >= 0:
		return []
	var owned: Dictionary = doc.get("cosmetics", {})
	var held: Dictionary = doc.get("cosmetics_held", {})
	var ids: Array = []
	for id in owned.keys():
		if int(owned[id]) >= since:
			held[id] = owned[id]
			owned.erase(id)
			ids.append(id)
	if not ids.is_empty():
		doc["cosmetics"] = owned
		doc["cosmetics_held"] = held
	return ids

## Held cosmetics come back once the balance is not negative. Returns how many came back.
static func restore_held(doc: Dictionary) -> int:
	var held: Dictionary = doc.get("cosmetics_held", {})
	if held.is_empty() or int(doc.get("spools", 0)) < 0:
		return 0
	var owned: Dictionary = doc.get("cosmetics", {})
	for id in held:
		owned[id] = held[id]
	doc["cosmetics"] = owned
	doc.erase("cosmetics_held")
	return held.size()

## Online characters of the account: what they wear and own is checked again.
func _cosmetics_changed(acc: String) -> void:
	if gs.cosmetics == null:
		return
	for s in gs.sessions.values():
		if s.account == acc and s.player != null:
			gs.cosmetics.apply(s.player)
			gs.cosmetics.send(s.player)

# ---- beta purchase ledger and launch bonus (D-109) -----------------------------------------
## The ledger of an account ({account, email, orders: {id: {spools, amount, status, at, test}},
## bonus_given_at}), in its own collection: the launch reset of accounts never touches it.
func ledger(acc: String) -> Dictionary:
	var d = gs.persistence.backend.load_doc(LEDGER, PersistenceService.key(acc))
	return d if d is Dictionary else {"account": acc, "orders": {}}

## Copies the account's orders that ever got paid into its ledger. Entries are never removed (an
## account keeps only its newest orders), only their status follows (a refund).
func sync_ledger(acc: String, doc: Dictionary) -> void:
	var led := ledger(acc)
	var changed := false
	for id in doc.get("orders", {}):
		var o: Dictionary = doc["orders"][id]
		var st := str(o.get("status", ""))
		if not (st in ["paid", "holding", "refunded", "charged_back"]) and not led["orders"].has(id):
			continue
		var mp := str(o.get("mp_order", ""))
		var e := {"spools": int(o.get("spools", 0)), "amount": float(o.get("amount", 0)), "status": st,
			"at": int(o.get("paid_at", o.get("created", 0))), "pack": str(o.get("pack", "")),
			"test": mp.begins_with("ORDTST") or mp.begins_with("FAKE") or provider == "fake"}
		if led["orders"].get(id, {}) != e:
			led["orders"][id] = e
			changed = true
	var email := str(doc.get("email", "")) if bool(doc.get("email_verified", false)) else ""
	if email != "" and str(led.get("email", "")) != email:
		led["email"] = email
		changed = true
	if changed:
		led["account"] = acc
		led["updated_at"] = gs.unix_time()
		gs.persistence.backend.save_doc(LEDGER, PersistenceService.key(acc), led)

## Spools bought with real money and kept (refunded and test purchases do not count), and the
## launch bonus they give.
static func ledger_totals(led: Dictionary) -> Dictionary:
	var bought := 0
	var paid := 0.0
	for e in led.get("orders", {}).values():
		if str(e.get("status", "")) == "paid" and not bool(e.get("test", false)):
			bought += int(e.get("spools", 0))
			paid += float(e.get("amount", 0))
	return {"bought": bought, "paid": paid, "bonus": int(floor(bought * LAUNCH_BONUS)),
		"given_at": int(led.get("bonus_given_at", 0))}

func launch_bonus(acc: String) -> Dictionary:
	return ledger_totals(ledger(acc))

## GM /purchases: brings every account's ledger up to date and sums them up.
func purchases_summary() -> String:
	for k in gs.persistence.backend.keys("accounts"):
		var d = gs.persistence.load_account(str(k))
		if d is Dictionary and not d.get("orders", {}).is_empty():
			sync_ledger(str(k), d)
	var buyers := 0
	var bought := 0
	var paid := 0.0
	var bonus := 0
	var given := 0
	for k in gs.persistence.backend.keys(LEDGER):
		var t := ledger_totals(ledger(str(k)))
		if t.bought <= 0:
			continue
		buyers += 1
		bought += t.bought
		paid += t.paid
		bonus += t.bonus
		given += 1 if t.given_at > 0 else 0
	return "Beta purchases: %d accounts, %d Spools bought (R$ %.2f). Launch bonus (+%d%%): %d Spools, %d accounts already paid." % [
		buyers, bought, paid, int(LAUNCH_BONUS * 100), bonus, given]

## GM /launchbonus grant, at the official launch: every ledger with a bonus not given yet credits
## it to the account with that name (made again after a reset if needed), once.
func grant_launch_bonus() -> String:
	var n := 0
	var total := 0
	var missing: Array = []
	for k in gs.persistence.backend.keys(LEDGER):
		var led := ledger(str(k))
		var t := ledger_totals(led)
		if t.bonus <= 0 or t.given_at > 0:
			continue
		var acc := str(led.get("account", k))
		var doc = account_doc(acc)
		if not doc is Dictionary:
			missing.append(acc)
			continue
		# after a reset the name may belong to someone else: the confirmed e-mail must match
		var em := str(led.get("email", ""))
		if em != "" and (str(doc.get("email", "")) != em or not bool(doc.get("email_verified", false))):
			missing.append(acc + " (another e-mail)")
			continue
		doc["spools"] = int(doc.get("spools", 0)) + int(t.bonus)
		restore_held(doc)
		if not save_doc(gs, acc, doc):
			missing.append(acc)
			continue
		led["bonus_given_at"] = gs.unix_time()
		led["bonus_given"] = int(t.bonus)
		gs.persistence.backend.save_doc(LEDGER, PersistenceService.key(acc), led)
		gs.log.info("pay", "launch bonus: %s +%d Spools (bought %d in the beta)" % [acc, int(t.bonus), int(t.bought)])
		_tell(acc, "Launch bonus: +%d Spools, 50%% of the %d you bought during the beta. Thank you!" % [int(t.bonus), int(t.bought)])
		n += 1
		total += int(t.bonus)
	var out := "Launch bonus given to %d accounts (%d Spools)." % [n, total]
	if not missing.is_empty():
		out += " Accounts not found (made again later? run it again): %s" % ", ".join(missing)
	return out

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
	release_due(acc)
	var o: Dictionary = orders[oid]
	var now := gs.unix_time()
	if str(o.get("status", "")) == "pending" and str(o.get("mp_order", "")) != "" and now - int(_checked.get(oid, 0)) >= RECHECK_S:
		_checked[oid] = now
		fetch_order(str(o["mp_order"]))
	return {"status": 200, "body": {"ok": true, "order": public_order(oid, o), "spools": int(doc.get("spools", 0))}}

## Dev servers only: pays a pending order as if Mercado Pago had processed it.
func fake_approve(acc: String, oid: String, card := false) -> Dictionary:
	if provider != "fake":
		return _res(404, "not_found", "Unknown endpoint.")
	var doc = account_doc(acc)
	if not doc is Dictionary or not doc.get("orders", {}).has(oid):
		return _res(404, "bad_order", "Unknown order.")
	var o: Dictionary = doc["orders"][oid]
	var price := "%.2f" % float(o["amount"])
	var r := apply_order({"id": "FAKE" + oid, "status": "processed", "status_detail": "accredited", "currency": "BRL",
		"total_amount": price, "total_paid_amount": price, "external_reference": ref_of(acc, oid),
		"transactions": {"payments": [{"payment_method": {"type": "credit_card" if card else "bank_transfer"}}]}})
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
