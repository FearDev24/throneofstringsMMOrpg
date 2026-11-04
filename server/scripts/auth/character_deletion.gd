class_name CharacterDeletion
extends RefCounted
## Deleting a character from the character list (D-112, docs/SECURITY.md "Deleting a character").
## - The player types the character's name and the account password (checked like a login, with
##   the same lockouts). The server decides everything.
## - Not while the character is in the game, leads a guild, has market offers or market
##   deliveries waiting: the player settles those first, so nothing is lost on the way.
## - The record is archived in "deleted_characters" and the name stays held for KEEP_DAYS: the
##   team can bring the character back in that time (GM /restorechar <name>); afterwards the name
##   is free again. Spools, Premium and Store cosmetics belong to the account and stay.

const COL := "deleted_characters"
const KEEP_DAYS := 30

var gs: GameServer

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func archived(name: String):
	return gs.persistence.backend.load_doc(COL, PersistenceService.key(name))

## The name of a character deleted less than KEEP_DAYS ago cannot be taken yet.
func name_held(name: String) -> bool:
	var a = archived(name)
	return a is Dictionary and gs.unix_time() - int(a.get("deleted_at", 0)) < KEEP_DAYS * 86400

## Why this character cannot be deleted now ("" = it can).
func blocker(name: String) -> String:
	if gs.world.find_player_by_name(name) != null:
		return "%s is still in the game. Wait a moment and try again." % name
	if gs.guilds != null:
		var g: Dictionary = gs.guilds.guild_of(name)
		if not g.is_empty() and gs.guilds.rank_of(g, name) == "leader":
			return "%s leads the guild %s: pass the leadership or disband it first." % [name, str(g.get("name", ""))]
	if gs.market != null:
		if not gs.market._offers_of(name).is_empty():
			return "%s has offers on the market: cancel them first." % name
		if gs.market.doc["mail"].has(name.to_lower()):
			return "%s has market deliveries waiting: play it once to receive them first." % name
	return ""

## C_DELETE_CHAR {name, password} from the character list.
func handle(s: GameServer.Session, m: Dictionary) -> void:
	if gs.auth._insecure(s):
		return
	var want := Proto.get_str(m, "name", 32).strip_edges()
	var pw := Proto.get_str(m, "password", 128)
	var name := ""
	for n in s.account_doc.get("characters", []):
		if str(n).to_lower() == want.to_lower():
			name = str(n)
	if name == "":
		gs.auth._err(s, "not_yours", "That character is not on this account."); return
	var keys := ["acc:" + s.account, "ip:" + s.address]
	var wait := gs.security.locked_for(keys)
	if wait > 0:
		gs.auth._err(s, "locked", "Too many wrong passwords. Try again in %d s." % wait); return
	if s.auth_busy:
		return
	s.auth_busy = true
	var sid := s.id
	gs.auth.check_password(s.account, pw, func(_doc, ok: bool):
		var cs: GameServer.Session = gs.sessions.get(sid)
		if cs == null:
			return
		cs.auth_busy = false
		if not ok:
			gs.security.login_failed(keys)
			cs.login_failures += 1
			gs.log.warn("auth", "character deletion: wrong password account=%s (%d)" % [cs.account, cs.login_failures])
			gs.auth._err(cs, "bad_password", "Wrong password.")
			if cs.login_failures >= gs.cfg.max_login_failures:
				gs.kick(cs.id, "too many failed logins")
			return
		cs.login_failures = 0
		var why := blocker(name)
		if why != "":
			gs.auth._err(cs, "cannot_delete", why); return
		if not delete(cs.account, name):
			gs.auth._err(cs, "server", "Could not delete the character."); return
		cs.account_doc = gs.persistence.load_account(cs.account)
		gs.send_session(cs.id, {"t": Proto.S_CHAR_LIST, "characters": gs.auth.character_list(cs.account_doc), "deleted": name}))

## Archives the character, removes it from the account, its guild and guild invites.
func delete(acc: String, name: String) -> bool:
	var rec = gs.persistence.load_character(name)
	var doc = gs.persistence.load_account(acc)
	if not rec is Dictionary or not doc is Dictionary:
		return false
	var arch := {"name": str(rec.get("name", name)), "account": acc, "deleted_at": gs.unix_time(), "record": rec}
	if not gs.persistence.backend.save_doc(COL, PersistenceService.key(name), arch):
		return false
	if not gs.persistence.delete_character(name):
		return false
	doc["characters"] = doc.get("characters", []).filter(func(n): return str(n).to_lower() != name.to_lower())
	gs.persistence.save_account(acc, doc)
	if gs.guilds != null:
		var g: Dictionary = gs.guilds.guild_of(name)
		if not g.is_empty():
			gs.guilds._remove(g, name)
		for og in gs.guilds.doc["guilds"].values():
			og.get("invites", {}).erase(name.to_lower())
		gs.guilds.save()
	gs.log.info("auth", "character deleted %s (level %d) account=%s; archived for %d days" % [name, int(rec.get("level", 1)), acc, KEEP_DAYS])
	if gs.security.is_gm_account(acc):
		gs.security.audit(acc, "", "character deleted: %s" % name)
	gs.metrics.event("char_deleted", null, {"a": MetricsService.anon(acc), "c": MetricsService.anon(name), "lvl": int(rec.get("level", 1))})
	return true

## GM /restorechar <name>: brings an archived character back to its account.
func restore(name: String) -> String:
	var a = archived(name)
	if not a is Dictionary:
		return "No deleted character called %s." % name
	var real := str(a.get("name", name))
	var acc := str(a.get("account", ""))
	if gs.persistence.character_exists(real):
		return "The name %s is taken again: cannot restore." % real
	var doc = gs.persistence.load_account(acc)
	if not doc is Dictionary:
		return "The account %s no longer exists." % acc
	if doc.get("characters", []).size() >= gs.data.character.max_characters_per_account:
		return "The account %s has no free character slot." % acc
	if not gs.persistence.save_character(real, a["record"]):
		return "Could not save %s." % real
	doc["characters"] = doc.get("characters", []) + [real]
	gs.persistence.save_account(acc, doc)
	gs.persistence.backend.delete_doc(COL, PersistenceService.key(real))
	for s in gs.sessions.values():
		if s.account == acc:
			s.account_doc = doc
			if s.player == null:
				gs.send_session(s.id, {"t": Proto.S_CHAR_LIST, "characters": gs.auth.character_list(doc)})
	gs.log.info("auth", "character restored %s account=%s" % [real, acc])
	return "%s is back on the account %s (deleted %s)." % [real, acc, Time.get_datetime_string_from_unix_time(int(a.get("deleted_at", 0)))]
