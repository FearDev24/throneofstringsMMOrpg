class_name CharacterRename
extends RefCounted
## Renaming a character from the character list, for Spools (D-113, docs/STORE.md "Name change").
## - Price and wait in cash_shop.json "rename" {price, cooldown_days}; the Spools come from the
##   account (a negative balance never pays). The Store is offered on the PC client only, so the
##   button is there only too.
## - Not while the character is in the game (or can still resume its session), or has market
##   offers or deliveries waiting: those are kept under the old name.
## - Everything that names the character follows: its record and account, its guild membership
##   and invites, its market history, every account's friends and ignore lists (a rename never
##   escapes an ignore), and a GM grant.
## - The old name stays held for HOLD_DAYS (only the same account can take it back) and every
##   old name is kept in the record ("old_names") and in "renamed_names", for the team.

const COL := "renamed_names"
const HOLD_DAYS := 30

var gs: GameServer

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func price() -> int:
	return int(_cfg().get("price", 250))

func cooldown_s() -> int:
	return int(_cfg().get("cooldown_days", 30)) * 86400

func _cfg() -> Dictionary:
	var c = gs.shop.cfg.get("rename", {}) if gs.shop != null else {}
	return c if c is Dictionary else {}

## A name given up in a rename is held for HOLD_DAYS, except for the account that gave it up.
func name_held(name: String, acc := "") -> bool:
	var h = gs.persistence.backend.load_doc(COL, PersistenceService.key(name))
	if not h is Dictionary or gs.unix_time() - int(h.get("at", 0)) >= HOLD_DAYS * 86400:
		return false
	return acc == "" or str(h.get("account", "")) != acc

## Why this character cannot be renamed now ("" = it can).
func blocker(name: String, rec: Dictionary) -> String:
	if gs.world.find_player_by_name(name) != null or gs.resume.has(name):
		return "%s is still in the game. Wait a moment and try again." % name
	if gs.market != null:
		if not gs.market._offers_of(name).is_empty():
			return "%s has offers on the market: cancel them first." % name
		if gs.market.doc["mail"].has(name.to_lower()):
			return "%s has market deliveries waiting: play it once to receive them first." % name
	var wait := int(rec.get("renamed_at", 0)) + cooldown_s() - gs.unix_time()
	if wait > 0:
		return "%s was renamed recently: try again in %d days." % [name, ceili(wait / 86400.0)]
	return ""

## C_RENAME_CHAR {name, new_name} from the character list.
func handle(s: GameServer.Session, m: Dictionary) -> void:
	var want := Proto.get_str(m, "name", 32).strip_edges()
	var old := ""
	for n in s.account_doc.get("characters", []):
		if str(n).to_lower() == want.to_lower():
			old = str(n)
	if old == "":
		gs.auth._err(s, "not_yours", "That character is not on this account."); return
	var raw := Proto.get_str(m, "new_name", 32)
	if PersistenceService.key(raw.strip_edges()) == PersistenceService.key(old):
		gs.auth._err(s, "bad_name", "That is already its name."); return
	var nn: Dictionary = gs.auth.new_name(raw, s.account)
	if nn.has("code"):
		gs.auth._err(s, str(nn["code"]), str(nn["text"])); return
	var new: String = nn["name"]
	var rec = gs.persistence.load_character(old)
	if not rec is Dictionary:
		gs.auth._err(s, "server", "Could not rename the character."); return
	var why := blocker(old, rec)
	if why != "":
		gs.auth._err(s, "cannot_rename", why); return
	var have := int(s.account_doc.get("spools", 0))
	if have < price():
		gs.auth._err(s, "no_spools", "A name change costs %d Spools; you have %d." % [price(), have]); return
	if not rename(s, old, new, rec):
		gs.auth._err(s, "server", "Could not rename the character."); return
	gs.send_session(s.id, {"t": Proto.S_CHAR_LIST, "characters": gs.auth.character_list(s.account_doc),
		"renamed": {"from": old, "to": new}, "spools": int(s.account_doc.get("spools", 0))})

func rename(s: GameServer.Session, old: String, new: String, rec: Dictionary) -> bool:
	var acc := s.account
	var now := gs.unix_time()
	rec["name"] = new
	rec["renamed_at"] = now
	var olds: Array = rec.get("old_names", [])
	olds.append({"name": old, "at": now})
	rec["old_names"] = olds
	if not gs.persistence.save_character(new, rec):
		return false
	if not gs.persistence.delete_character(old):
		gs.persistence.delete_character(new)
		return false
	gs.persistence.backend.save_doc(COL, PersistenceService.key(old), {"name": old, "account": acc, "renamed_to": new, "at": now})
	# the account: its list and the price
	var doc := s.account_doc
	doc["characters"] = doc.get("characters", []).map(func(n): return new if str(n).to_lower() == old.to_lower() else n)
	doc["spools"] = int(doc.get("spools", 0)) - price()
	gs.persistence.save_account(acc, doc)
	_follow(old, new, acc)
	gs.log.info("auth", "character renamed %s -> %s account=%s (-%d Spools, now %d)" % [old, new, acc, price(), int(doc["spools"])])
	gs.log.info("shop", "%s (%s): spools %+d (name change %s -> %s), now %d" % [new, acc, -price(), old, new, int(doc["spools"])])
	if gs.security.is_gm_account(acc):
		gs.security.audit(acc, "", "character renamed: %s -> %s" % [old, new])
	gs.metrics.event("char_renamed", null, {"a": MetricsService.anon(acc), "spools": price()})
	return true

## Everything else that names the character.
func _follow(old: String, new: String, acc: String) -> void:
	var lo := old.to_lower()
	var ln := new.to_lower()
	if gs.guilds != null:
		var gid: String = gs.guilds.member_of.get(lo, "")
		if gid != "":
			var g: Dictionary = gs.guilds.doc["guilds"][gid]
			var mem: Dictionary = g["members"][lo]
			mem["name"] = new
			g["members"].erase(lo)
			g["members"][ln] = mem
			gs.guilds.member_of.erase(lo)
			gs.guilds.member_of[ln] = gid
		for g in gs.guilds.doc["guilds"].values():
			var inv: Dictionary = g.get("invites", {})
			if inv.has(lo):
				inv[ln] = inv[lo]
				inv[ln]["name"] = new
				inv.erase(lo)
			for k in inv:
				if str(inv[k].get("by", "")).to_lower() == lo:
					inv[k]["by"] = new
		gs.guilds.save()
	if gs.market != null and gs.market.doc["personal"].has(lo):
		gs.market.doc["personal"][ln] = gs.market.doc["personal"][lo]
		gs.market.doc["personal"].erase(lo)
		gs.market.save()
	# friends and ignore lists of every account (the live copy of an account that is playing)
	for k in gs.persistence.backend.keys("accounts"):
		var live: GameServer.Session = null
		for s in gs.sessions.values():
			if PersistenceService.key(s.account) == str(k) and s.account_doc is Dictionary and not s.account_doc.is_empty():
				live = s
		var d = live.account_doc if live != null else gs.persistence.load_account(str(k))
		if not d is Dictionary:
			continue
		var changed := false
		for list in ["friends", "ignore"]:
			var l = d.get(list, [])
			if l is Array and l.any(func(n): return str(n).to_lower() == lo):
				d[list] = l.map(func(n): return new if str(n).to_lower() == lo else n)
				changed = true
		if changed:
			gs.persistence.save_account(live.account if live != null else str(k), d)
			if live != null and live.player != null:
				gs.friends.send(live.player)
	# a time-limited GM grant follows the character
	var gr: Dictionary = gs.security.grants()
	if gr.has(lo):
		gr[ln] = gr[lo]
		gr[ln]["name"] = new
		gr.erase(lo)
		gs.security.save()
