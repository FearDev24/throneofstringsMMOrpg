class_name CashShopService
extends RefCounted
## Store, Premium Time and sponsor rewards (docs/STORE.md, resources/data/cash_shop.json).
## Spools (the store currency) and Premium Time belong to the account and live in the account
## document: "spools", "premium_until" (unix seconds), "ads" (today's sponsor rewards).
## Everything is decided here: prices, balances, limits, what a vocation may train with, and
## that a sponsor break really lasted its seconds (the client only asks).

const AD_GRACE_MS := 1500          # network slack on the sponsor break length

var gs: GameServer
var cfg := {}
var _ads := {}                     # session id -> {token, reward, skill, started_ms}

func _init(p_gs: GameServer) -> void:
	gs = p_gs
	var d = DefUtil.load_json(GameData.DATA_DIR + "cash_shop.json")
	cfg = d if d is Dictionary else {}

# ---- account data --------------------------------------------------------------------------
func _session(p: ServerPlayer) -> GameServer.Session:
	return gs.sessions.get(p.session_id)

func _doc(p: ServerPlayer) -> Dictionary:
	var s := _session(p)
	return s.account_doc if s else {}

func _save(p: ServerPlayer) -> void:
	var s := _session(p)
	if s and s.account != "":
		gs.persistence.save_account(s.account, s.account_doc)

func spools(p: ServerPlayer) -> int:
	return int(_doc(p).get("spools", 0))

func premium_until(p: ServerPlayer) -> int:
	return int(_doc(p).get("premium_until", 0))

func is_premium(p: ServerPlayer) -> bool:
	return premium_until(p) > gs.unix_time()

## Premium benefits used by other services.
func storage_slots(p: ServerPlayer) -> int:
	var base := gs.data.combat.storage_slots
	return base + (int(cfg.get("premium", {}).get("storage_bonus", 0)) if is_premium(p) else 0)

func add_premium(p: ServerPlayer, hours: int) -> void:
	var doc := _doc(p)
	var now := gs.unix_time()
	doc["premium_until"] = maxi(int(doc.get("premium_until", 0)), now) + hours * 3600
	_save(p)
	p.premium = true
	gs.world.mark_dirty(p)
	gs.metrics.event("premium", p, {"hours": hours})

func add_spools(p: ServerPlayer, n: int, why: String) -> void:
	var doc := _doc(p)
	var cur := int(doc.get("spools", 0))
	# a negative balance (a refunded purchase, D-107) is a debt: gains pay it off, never erase it
	doc["spools"] = cur + n if cur < 0 else maxi(0, cur + n)
	var back := SpoolPayments.restore_held(doc)
	_save(p)
	gs.log.info("shop", "%s (%s): spools %+d (%s), now %d" % [p.name, p.account, n, why, int(doc["spools"])])
	if back > 0:
		gs.notice(p, "The balance is settled: your held Store cosmetics are back.", "info")
		gs.cosmetics.apply(p)
		gs.cosmetics.send(p)

## Store cosmetics belong to the account: "cosmetics" {id: unix time bought} in the account
## document, so every character of the account owns them (D-103).
func account_cosmetics(p: ServerPlayer) -> Dictionary:
	var doc := _doc(p)
	if not (doc.get("cosmetics") is Dictionary):
		doc["cosmetics"] = {}
	return doc["cosmetics"]

func owns_cosmetic(p: ServerPlayer, id: String) -> bool:
	return _session(p) != null and account_cosmetics(p).has(id)

## What a cosmetic product costs this account now: a single cosmetic its price; a set its price,
## or the sum of the singles still missing when that is less (never pay twice for one).
## 0 = nothing left to buy.
func cosmetic_price(p: ServerPlayer, prod: Dictionary) -> int:
	var missing := _missing(p, prod)
	if missing.is_empty():
		return 0
	if str(prod.get("kind", "")) == "cosmetic":
		return int(prod.get("price", 0))
	var singles := 0
	for id in missing:
		for x in cfg.get("products", []):
			if str(x.get("kind", "")) == "cosmetic" and str(x.get("cosmetic", "")) == id:
				singles += int(x.get("price", 0))
	return mini(int(prod.get("price", 0)), singles) if singles > 0 else int(prod.get("price", 0))

func _missing(p: ServerPlayer, prod: Dictionary) -> Array:
	var ids: Array = [str(prod.get("cosmetic", ""))] if str(prod.get("kind", "")) == "cosmetic" else prod.get("cosmetics", [])
	return ids.filter(func(id): return CosmeticCatalog.exists(str(id)) and not gs.cosmetics.owns(p, str(id)))

## Entering the world: the premium flag shown by the name.
func on_enter(p: ServerPlayer) -> void:
	p.premium = is_premium(p)

# ---- what the window shows -----------------------------------------------------------------
func send(p: ServerPlayer) -> void:
	var a := _ads_today(p)
	var rewards: Array = []
	for r in cfg.get("ads", {}).get("rewards", []):
		var used := int(a["counts"].get(str(r["id"]), 0))
		rewards.append({"id": r["id"], "name": r["name"], "left": maxi(0, int(r.get("per_day", 1)) - used)})
	gs.send(p, {"t": Proto.S_CASH, "spools": spools(p), "premium_until": premium_until(p), "now": gs.unix_time(),
		"currency": cfg.get("currency", {}), "benefits": cfg.get("premium", {}).get("benefits", []),
		"products": _products_for(p), "ads": rewards,
		"ads_left": maxi(0, int(cfg.get("ads", {}).get("daily_total", 0)) - int(a["total"])),
		"ad_seconds": int(cfg.get("ads", {}).get("watch_seconds", 15)),
		"skills": _skills_for(p)})

## The products as this account sees them: a cosmetic already owned says so, and a set costs
## only what is still missing.
func _products_for(p: ServerPlayer) -> Array:
	var out: Array = []
	for x in cfg.get("products", []):
		var prod: Dictionary = (x as Dictionary).duplicate()
		if str(prod.get("kind", "")) in ["cosmetic", "cosmetic_set"]:
			var price := cosmetic_price(p, x)
			prod["owned"] = price == 0
			if price > 0:
				prod["price"] = price
		out.append(prod)
	return out

## Skills this vocation can train with a woven training weapon.
func _skills_for(p: ServerPlayer) -> Array:
	var out: Array = []
	for skill in cfg.get("training_items", {}):
		var it := gs.data.item(str(cfg["training_items"][skill]))
		if it and it.allowed_for(p.vocation_id):
			out.append(skill)
	return out

## The training weapon for the skill this character has highest (the daily chest, D-114):
## the woven one, or the plain one sold for gold ("" for a vocation with none).
func best_training_item(p: ServerPlayer, woven := true) -> String:
	var best := ""
	var lv := -1
	for skill in _skills_for(p):
		var l := int(p.skills.get(skill, {}).get("level", 0))
		if l > lv:
			best = skill
			lv = l
	if best == "":
		return ""
	var id := str(cfg["training_items"][best])
	return id if woven else id.trim_prefix("woven_")

func _training_item(p: ServerPlayer, skill: String) -> String:
	if not skill in _skills_for(p):
		return ""
	return str(cfg["training_items"][skill])

# ---- buying -------------------------------------------------------------------------------
func buy(p: ServerPlayer, m: Dictionary) -> void:
	var pid := Proto.get_str(m, "product", 32)
	var prod := {}
	for x in cfg.get("products", []):
		if str(x["id"]) == pid:
			prod = x
	if prod.is_empty():
		gs.notice(p, "That is not in the Store.", "error")
		return
	var price := int(prod.get("price", 0))
	if str(prod.get("kind", "")) in ["cosmetic", "cosmetic_set"]:
		price = cosmetic_price(p, prod)
		if price <= 0:
			gs.notice(p, "You already have this.", "error")
			send(p)
			return
	if price <= 0 or spools(p) < price:
		gs.notice(p, "Not enough Spools.", "error")
		send(p)
		return
	match str(prod.get("kind", "")):
		"premium":
			add_spools(p, -price, "bought " + pid)
			add_premium(p, int(prod["hours"]))
			gs.notice(p, "Premium Time added: %s." % str(prod["name"]), "info")
		"training":
			var item := _training_item(p, Proto.get_str(m, "skill", 16))
			if item == "":
				gs.notice(p, "Choose a skill your vocation trains.", "error")
				return
			if gs.inventory.add_item(p, item, 1) > 0:
				gs.notice(p, "Your backpack is full.", "error")
				return
			add_spools(p, -price, "bought " + item)
			gs.notice(p, "You received a %s." % gs.data.item(item).name, "info")
			gs.send(p, gs.inv_payload(p))
		"cosmetic", "cosmetic_set":
			var got := _missing(p, prod)
			var mine := account_cosmetics(p)
			var now := gs.unix_time()
			for id in got:
				mine[str(id)] = now
			add_spools(p, -price, "bought " + pid)      # saves the account with the cosmetics
			gs.metrics.event("cosmetic_unlock", p, {"cosmetic": pid, "how": "store", "spools": price})
			gs.notice(p, "%s is yours, on every character of this account. Open Menu > Outfit > Cosmetics to wear it." % str(prod["name"]), "info")
			gs.cosmetics.send(p)
		_:
			return
	send(p)

# ---- sponsor rewards (beta: a sponsor break in the game; later a real ad network) -----------
func _ads_today(p: ServerPlayer) -> Dictionary:
	var doc := _doc(p)
	var day := int(floor(gs.unix_time() / 86400.0))
	var a = doc.get("ads", {})
	if not (a is Dictionary) or int(a.get("day", -1)) != day:
		a = {"day": day, "counts": {}, "total": 0}
		doc["ads"] = a
	return a

func _reward_cfg(id: String) -> Dictionary:
	for r in cfg.get("ads", {}).get("rewards", []):
		if str(r["id"]) == id:
			return r
	return {}

## The player asks to watch: checks the limits and hands out a one-time token.
func ad_start(p: ServerPlayer, m: Dictionary) -> void:
	var rid := Proto.get_str(m, "reward", 32)
	var r := _reward_cfg(rid)
	if r.is_empty():
		return
	var a := _ads_today(p)
	if int(a["total"]) >= int(cfg.get("ads", {}).get("daily_total", 0)) or int(a["counts"].get(rid, 0)) >= int(r.get("per_day", 1)):
		gs.notice(p, "No more of these today. Come back tomorrow!", "error")
		send(p)
		return
	var skill := Proto.get_str(m, "skill", 16)
	if str(r["kind"]) == "training" and _training_item(p, skill) == "":
		gs.notice(p, "Choose a skill your vocation trains.", "error")
		return
	var token := "%d-%08x" % [gs.now_ms, randi()]
	_ads[p.session_id] = {"token": token, "reward": rid, "skill": skill, "started_ms": gs.now_ms}
	gs.send(p, {"t": Proto.S_AD, "token": token, "seconds": int(cfg.get("ads", {}).get("watch_seconds", 15)), "reward": r["name"]})

## The break ended: the reward is given only for its token, once, after the full length.
func ad_done(p: ServerPlayer, m: Dictionary) -> void:
	var pend: Dictionary = _ads.get(p.session_id, {})
	if pend.is_empty() or Proto.get_str(m, "token", 40) != str(pend["token"]):
		return
	var need_ms := int(cfg.get("ads", {}).get("watch_seconds", 15)) * 1000 - AD_GRACE_MS
	if gs.now_ms - int(pend["started_ms"]) < need_ms:
		gs.anticheat(p, "sponsor break finished too early")
		return
	_ads.erase(p.session_id)
	var r := _reward_cfg(str(pend["reward"]))
	var a := _ads_today(p)
	if int(a["counts"].get(str(r["id"]), 0)) >= int(r.get("per_day", 1)):
		return
	match str(r["kind"]):
		"premium":
			add_premium(p, int(r["hours"]))
		"spools":
			add_spools(p, int(r["amount"]), "sponsor")
		"training":
			var item := _training_item(p, str(pend["skill"]))
			if item == "" or gs.inventory.add_item(p, item, 1) > 0:
				gs.notice(p, "Your backpack is full: make room and watch again.", "error")
				return
			gs.send(p, gs.inv_payload(p))
	a["counts"][str(r["id"])] = int(a["counts"].get(str(r["id"]), 0)) + 1
	a["total"] = int(a["total"]) + 1
	_save(p)
	gs.metrics.event("ad_reward", p, {"reward": r["id"]})
	gs.notice(p, "Thank you for supporting Strings! You received: %s." % str(r["name"]), "info")
	send(p)

func forget(p: ServerPlayer) -> void:
	_ads.erase(p.session_id)
