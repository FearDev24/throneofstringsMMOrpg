class_name BetaReset
extends RefCounted
## The launch reset of the beta (D-116, docs/launch/RESET_PLAN.md). Run with the server stopped,
## through `sudo strings-reset` (deploy/strings-reset.sh), which archives the whole data folder
## first:  godot --headless --path . -- --data-dir=DIR --beta-reset=dry|apply
##
## What it does, in this order, stopping at the first failure (nothing is wiped before every
## reward is safely in the Mail and checked):
##   1. records every beta battle pass reward a character earned: claimed (the choice it made),
##      or with its missions done and not claimed yet (the player chooses later). Characters
##      deleted less than 30 days ago (D-112, still restorable) count too;
##   2. keeps that record for good in the "beta_reset" collection (one document per season);
##   3. writes each reward as a Mail message of the character's account (AccountMail), tied to
##      the account's creation time, with an id per character and reward (a second run writes
##      the same ids, never a copy);
##   4. reads every message back and checks it against the record;
##   5. Spools: only the ones bought with real money stay. The new balance is the old one, but
##      never more than the Spools bought and kept (paid, not refunded, not a test); the free
##      ones (gifts, sponsor breaks, GM) go. A debt (a negative balance) stays;
##   6. wipes the characters and what depends on them: market, guilds, tickets, deleted
##      characters, held names; the account keeps its login, e-mail, Premium, Store cosmetics
##      and Spools, and loses its game lists (characters, friends, ignored, sponsor breaks);
##   7. checks the result. The beta season is then closed (BattlePassService.retired).
## Never touched: accounts' logins, "security" (the owner's GM pairing), "purchases" (the beta
## purchase ledger, D-109: the launch bonus comes from it), "account_mail", "beta_reset".

const COL := "beta_reset"
const WIPE := ["characters", "market", "guilds", "tickets", "deleted_characters", "renamed_names"]
const ACCOUNT_GAME_FIELDS := ["characters", "ads", "friends", "ignore"]

var gs: GameServer
var backend: PersistenceService.Backend
var pass_cfg: Dictionary

func _init(p_gs: GameServer) -> void:
	gs = p_gs
	backend = gs.persistence.backend
	pass_cfg = gs.data.pass_cfg

func season() -> String:
	return str(pass_cfg.get("season", ""))

# ---- 1. what was earned -------------------------------------------------------------------

## Every reward earned in the beta season, ONE per account and reward (the beta pass is once per
## account, owner 2026-11-05): the character the account recorded as having claimed it, else
## one that claimed it (the highest level), else one with its missions done (the highest level).
func entitlements() -> Array:
	var best := {}
	for e in earned():
		var k := "%s|%s" % [PersistenceService.key(str(e["account"])), e["reward"]]
		if not best.has(k) or _rank(e) > _rank(best[k]) or (_rank(e) == _rank(best[k]) and str(e["character"]) < str(best[k]["character"])):
			best[k] = e
	var out: Array = []
	for k in best:
		var e: Dictionary = best[k]
		e["id"] = "%s:%s:%s" % [season(), PersistenceService.key(str(e["account"])), e["reward"]]
		out.append(e)
	out.sort_custom(func(a, b): return str(a["id"]) < str(b["id"]))
	return out

## Which of an account's characters keeps a reward: recorded by the account, then claimed, then
## the level (ties: the name, so a second run picks the same one).
func _rank(e: Dictionary) -> int:
	var recorded := 0
	var doc = backend.load_doc("accounts", PersistenceService.key(str(e["account"])))
	if doc is Dictionary and doc.get("pass_claims") is Dictionary and doc["pass_claims"].get(season()) is Dictionary:
		recorded = 1 if str(doc["pass_claims"][season()].get(e["reward"], "")).to_lower() == str(e["character"]).to_lower() else 0
	return recorded * 100000000 + (1000000 if str(e["fixed"]) != "" else 0) + mini(int(e.get("level", 0)), 999999)

## Every character's earned rewards (several per account possible: entitlements() keeps one).
func earned() -> Array:
	var out: Array = []
	for k in backend.keys("characters"):
		var rec = backend.load_doc("characters", str(k))
		if rec is Dictionary:
			_from_record(rec, "character", out)
	for k in backend.keys(CharacterDeletion.COL):
		var a = backend.load_doc(CharacterDeletion.COL, str(k))
		if a is Dictionary and a.get("record") is Dictionary:
			_from_record(a["record"], "deleted", out)
	return out

func _mission(id: String) -> Dictionary:
	for m in pass_cfg.get("missions", []):
		if str(m.get("id", "")) == id:
			return m
	return {}

## The same rule as BattlePassService.done, on a saved record.
func _done(rec: Dictionary, bp: Dictionary, id: String) -> bool:
	var m := _mission(id)
	match str(m.get("kind", "")):
		"flag":
			var fl = rec.get("flags", {})
			return (fl is Dictionary or fl is Array) and fl.has(str(m.get("flag", "")))
		"boss":
			var boss = bp.get("boss", {})
			return boss is Dictionary and int(boss.get(str(m.get("boss", "")), 0)) >= int(m.get("count", 1))
	return false

## A reward's choices as what they unlock (not the tradeable tokens).
func _choices(r: Dictionary) -> Array:
	var out: Array = []
	for c in r.get("choices", []):
		var d := gs.data.item(str(c.get("item", "")))
		if d == null:
			continue
		if d.type == "pet_token":
			out.append({"id": str(c.get("id", "")), "kind": "pet", "target": str(d.pet)})
		elif d.type == "cosmetic_token":
			out.append({"id": str(c.get("id", "")), "kind": "cosmetic", "target": str(d.cosmetic)})
	return out

func _from_record(rec: Dictionary, source: String, out: Array) -> void:
	var bp = rec.get("bpass", {})
	if not (bp is Dictionary) or str(bp.get("season", "")) != season():
		return
	var claimed = bp.get("claimed", {})
	if not claimed is Dictionary:
		claimed = {}
	var name := str(rec.get("name", ""))
	for r in pass_cfg.get("rewards", []):
		var rid := str(r.get("id", ""))
		var chosen := str(claimed.get(rid, ""))
		var ready := true
		for need in r.get("needs", []):
			ready = ready and _done(rec, bp, str(need))
		if chosen == "" and not ready:
			continue
		var choices := _choices(r)
		if chosen != "" and not choices.any(func(c): return str(c["id"]) == chosen):
			chosen = ""                      # an old choice no longer offered: the player picks again
		out.append({"account": str(rec.get("account", "")), "level": int(rec.get("level", 0)),
			"character": name, "reward": rid, "name": str(r.get("name", rid)), "fixed": chosen,
			"choices": choices, "source": source})

# ---- 5. Spools ----------------------------------------------------------------------------

## Spools bought with real money and kept, from the purchase ledger and the account's own orders.
func paid_spools(acc: String, doc: Dictionary) -> int:
	var orders := {}
	var led = backend.load_doc(SpoolPayments.LEDGER, PersistenceService.key(acc))
	if led is Dictionary and led.get("orders") is Dictionary:
		for id in led["orders"]:
			orders[str(id)] = led["orders"][id]
	var own = doc.get("orders", {})
	if own is Dictionary:
		for id in own:
			var o: Dictionary = own[id]
			var mp := str(o.get("mp_order", ""))
			orders[str(id)] = {"spools": int(o.get("spools", 0)), "status": str(o.get("status", "")),
				"test": mp.begins_with("ORDTST") or mp.begins_with("FAKE")}
	return int(SpoolPayments.ledger_totals({"orders": orders})["bought"])

func spools_plan() -> Array:
	var out: Array = []
	for k in backend.keys("accounts"):
		var doc = backend.load_doc("accounts", str(k))
		if not doc is Dictionary:
			continue
		var cur := int(doc.get("spools", 0))
		var paid := paid_spools(str(k), doc)
		out.append({"account": str(k), "before": cur, "paid": paid, "after": cur if cur < 0 else mini(cur, paid)})
	return out

# ---- the run ------------------------------------------------------------------------------

## dry: counts everything and changes nothing. apply: the whole reset. The report says what it
## found and did; "ok" false means it stopped (with "error"), before wiping anything if the
## Mail was not right.
func run(apply: bool) -> Dictionary:
	var ents := entitlements()
	var spools := spools_plan()
	var rep := {"ok": true, "mode": "apply" if apply else "dry", "season": season(), "earned_by_characters": earned().size(),
		"accounts": backend.keys("accounts").size(), "characters": backend.keys("characters").size(),
		"deleted_kept": backend.keys(CharacterDeletion.COL).size(), "rewards": ents.size(), "by_reward": {},
		"accounts_with_rewards": 0, "no_account": [], "spools_before": 0, "spools_after": 0, "spools_removed": 0}
	var accs := {}
	for e in ents:
		rep["by_reward"][e["reward"]] = int(rep["by_reward"].get(e["reward"], 0)) + 1
		accs[e["account"]] = true
		if not backend.exists("accounts", PersistenceService.key(str(e["account"]))):
			rep["no_account"].append("%s (%s)" % [e["character"], e["account"]])
	rep["accounts_with_rewards"] = accs.size()
	for s in spools:
		rep["spools_before"] += maxi(0, int(s["before"]))
		rep["spools_after"] += maxi(0, int(s["after"]))
	rep["spools_removed"] = int(rep["spools_before"]) - int(rep["spools_after"])
	if not apply:
		return rep
	# 2. the record, kept for good (a second run adds what is new and keeps the first numbers)
	var key := PersistenceService.key(season())
	var snap = backend.load_doc(COL, key)
	if not snap is Dictionary:
		snap = {"season": season(), "made_at": gs.unix_time(), "rewards": [], "spools": {}}
	var known := {}
	for e in snap["rewards"]:
		known[str(e["id"])] = true
	for e in ents:
		if not known.has(str(e["id"])):
			snap["rewards"].append(e)
	for s in spools:
		if not snap["spools"].has(s["account"]):
			snap["spools"][s["account"]] = s
	snap["applied_at"] = gs.unix_time()
	if not backend.save_doc(COL, key, snap):
		return _fail(rep, "the record of the rewards could not be saved: nothing changed")
	# 3. the Mail
	var mail := AccountMail.new(gs)
	for e in snap["rewards"]:
		var acc := str(e["account"])
		var doc = backend.load_doc("accounts", PersistenceService.key(acc))
		if not doc is Dictionary:
			continue                         # no account any more: listed in no_account
		var msg := {"id": str(e["id"]), "kind": "beta_pass", "title": "Beta battle pass reward",
			"body": str(e["name"]), "character": str(e["character"]), "account_created": int(doc.get("created_at", 0)),
			"choices": e["choices"], "fixed": str(e["fixed"])}
		if not mail.put(acc, msg):
			return _fail(rep, "the Mail of %s could not be saved: nothing wiped" % acc)
	# 4. every reward is in its account's Mail
	var missing: Array = []
	for e in snap["rewards"]:
		var acc := str(e["account"])
		if not backend.exists("accounts", PersistenceService.key(acc)):
			continue
		var found := false
		for m in mail.load_doc(acc)["messages"]:
			if str(m.get("id", "")) == str(e["id"]) and (int(m.get("claimed_at", 0)) > 0 or (str(m.get("fixed", "")) == str(e["fixed"]) and m.get("choices", []) == e["choices"])):
				found = true
		if not found:
			missing.append(str(e["id"]))
	if not missing.is_empty():
		return _fail(rep, "rewards missing from the Mail, nothing wiped: %s" % ", ".join(missing))
	rep["mail_checked"] = snap["rewards"].size()
	# 5. Spools and the accounts' game lists
	for s in spools:
		var acc := str(s["account"])
		var doc = backend.load_doc("accounts", acc)
		if not doc is Dictionary:
			continue
		var cur := int(doc.get("spools", 0))
		var paid := int(s["paid"])
		doc["spools"] = cur if cur < 0 else mini(cur, paid)
		for f in ACCOUNT_GAME_FIELDS:
			doc.erase(f)
		if not backend.save_doc("accounts", acc, doc):
			return _fail(rep, "the account %s could not be saved (the Mail is ready; run it again)" % acc)
	# 6. the wipe
	var wiped := {}
	for col in WIPE:
		var n := 0
		for k in backend.keys(col):
			if backend.delete_doc(col, str(k)):
				n += 1
		wiped[col] = n
	rep["wiped"] = wiped
	# 7. the result
	var left: Array = []
	for col in WIPE:
		if not backend.keys(col).is_empty():
			left.append(col)
	if not left.is_empty():
		return _fail(rep, "not everything was wiped: %s (run it again)" % ", ".join(left))
	for s in spools:
		var doc = backend.load_doc("accounts", str(s["account"]))
		if doc is Dictionary and int(doc.get("spools", 0)) > 0 and int(doc.get("spools", 0)) > int(s["paid"]):
			return _fail(rep, "Spools above what was bought on %s" % s["account"])
	if gs.battle_pass != null:
		gs.battle_pass.refresh()             # the beta season is closed: the next one starts
	gs.log.info("reset", "beta reset applied: %d rewards to the Mail, %d Spools removed, %s" % [ents.size(), rep["spools_removed"], wiped])
	return rep

func _fail(rep: Dictionary, why: String) -> Dictionary:
	rep["ok"] = false
	rep["error"] = why
	gs.log.error("reset", "beta reset stopped: %s" % why)
	return rep
