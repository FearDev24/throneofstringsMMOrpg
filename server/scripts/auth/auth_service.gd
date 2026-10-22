class_name AuthService
extends RefCounted
## Account registration/login and character creation.

var gs: GameServer
var _account_re := RegEx.new()
var _name_re := RegEx.new()
var _email_re := RegEx.new()
## Account creation limits (D-082), game and website together: per address per hour, and all
## addresses per 10 minutes. In memory (a restart starts them over).
var _signups_by_ip := {}       # address -> [unix times]
var _signups_all: Array = []   # unix times
## Passwords nobody should use (D-082). Checked lowercase.
const COMMON_PASSWORDS := ["password", "password1", "password123", "12345678", "123456789", "1234567890",
	"qwerty123", "qwertyuiop", "abc12345", "abcd1234", "11111111", "senha123", "senha1234", "iloveyou1",
	"admin123", "welcome1", "strings1", "strings123"]

func _init(p_gs: GameServer) -> void:
	gs = p_gs
	_account_re.compile("^[a-z0-9_]{3,20}$")
	_name_re.compile(gs.data.character.name_regex)
	_email_re.compile("^[^@\\s]{1,64}@[^@\\s.]+(\\.[^@\\s.]+)+$")

func _err(s: GameServer.Session, code: String, text: String) -> void:
	gs.send_session(s.id, {"t": Proto.S_ERROR, "code": code, "text": text})

## Passwords travel only over DTLS once the server asks for it (D-096): on the plain port an
## older client is told to download the version that encrypts them.
func _insecure(s: GameServer.Session) -> bool:
	if gs.cfg.require_secure_login and not s.secure:
		_err(s, "update", "This version of %s is too old. Download the new one at %s" % [Fe4rConst.GAME_NAME, Fe4rConst.DOWNLOAD_URL])
		return true
	return false

func handle_register(s: GameServer.Session, m: Dictionary) -> void:
	if not s.greeted:
		_err(s, "hello_required", "Handshake required."); return
	if _insecure(s):
		return
	var email := Proto.get_str(m, "email", 256).strip_edges()
	# D-096: a server that needs a confirmed e-mail takes in-game sign-ups too, with an e-mail
	# (the website's confirmation link); without the e-mail service, the website it is
	var confirm := gs.cfg.require_email_confirmation
	if confirm and not gs.email_confirm.is_valid():
		_err(s, "register_on_site", "Create your account on the website: %s" % _site()); return
	if confirm and email == "":
		_err(s, "bad_email", "An e-mail address is required."); return
	# one attempt every 2 s per connection (D-082): no scripted guessing loops
	if gs.now_ms - s.last_register_ms < gs.cfg.register_interval_ms:
		_err(s, "rate_limited", "Wait a moment before trying again."); return
	s.last_register_ms = gs.now_ms
	var why := signup_limited(s.address)
	if why != "":
		gs.log.warn("auth", "sign-up refused (%s) from %s" % [why, s.address])
		_err(s, "rate_limited", "Too many new accounts right now. Try again later."); return
	var r := create_account(Proto.get_str(m, "account", 32), Proto.get_str(m, "password", 128), "game", email)
	if r.has("code"):
		_err(s, r.code, r.text); return
	signup_done(s.address)
	var ok := {"t": Proto.S_REGISTER_OK, "account": r.account}
	if email != "" and gs.email_confirm.is_valid() and gs.email_confirm.call(r.account):
		ok["email"] = WebApi.mask_email(email.to_lower())
		ok["confirm"] = confirm          # the client waits for the link instead of logging in
	gs.send_session(s.id, ok)

## "" when a new account may be made from `address` now, else "address" or "global" (D-082).
func signup_limited(address: String) -> String:
	var now := gs.unix_time()
	_signups_all = _signups_all.filter(func(t): return now - int(t) < 600)
	var mine: Array = _signups_by_ip.get(address, []).filter(func(t): return now - int(t) < 3600)
	_signups_by_ip[address] = mine
	if mine.size() >= gs.cfg.web_signups_per_hour:
		return "address"
	if _signups_all.size() >= gs.cfg.signups_per_10min:
		return "global"
	return ""

func signup_done(address: String) -> void:
	var now := gs.unix_time()
	_signups_all.append(now)
	var mine: Array = _signups_by_ip.get(address, [])
	mine.append(now)
	_signups_by_ip[address] = mine

## Why an account name is refused ("" = fine). Letters, digits or _, 3-20, at least one letter,
## not one character repeated ("aaaaaaa", "1111") (D-082).
func account_problem(acc: String) -> String:
	if _account_re.search(acc) == null:
		return "Account: 3-20 characters, letters, digits or _."
	if not RegEx.create_from_string("[a-z]").search(acc):
		return "Account: use at least one letter."
	if acc.replace(acc[0], "") == "":
		return "Account: not the same character repeated."
	return ""

## Why a password is refused ("" = fine) (D-082): 8-64 characters, at least two kinds among
## letters, digits and symbols, not one character repeated, not a well-known password, and
## not containing the account name.
static func password_problem(pw: String, acc := "") -> String:
	if pw.length() < 8 or pw.length() > 64:
		return "Password must have 8 to 64 characters."
	var kinds := 0
	if RegEx.create_from_string("[A-Za-z]").search(pw): kinds += 1
	if RegEx.create_from_string("[0-9]").search(pw): kinds += 1
	if RegEx.create_from_string("[^A-Za-z0-9]").search(pw): kinds += 1
	if kinds < 2:
		return "Password: mix letters with digits or symbols."
	if pw.replace(pw[0], "") == "":
		return "Password: not the same character repeated."
	if COMMON_PASSWORDS.has(pw.to_lower()):
		return "That password is too common. Choose another."
	if acc.length() >= 3 and pw.to_lower().contains(acc.to_lower()):
		return "The password must not contain the account name."
	return ""

## Validates and saves a new account. Shared by the game protocol and the website (WebApi);
## both may give an e-mail, which then gets the confirmation link (D-096).
## Returns {"account": name} on success, or {"code": ..., "text": ...}.
func create_account(account: String, pw: String, via: String, email := "") -> Dictionary:
	var acc := account.strip_edges().to_lower()
	var bad_acc := account_problem(acc)
	if bad_acc != "":
		return {"code": "bad_account", "text": bad_acc}
	var bad_pw := password_problem(pw, acc)
	if bad_pw != "":
		return {"code": "bad_password", "text": bad_pw}
	email = email.strip_edges().to_lower()
	if email != "" and not valid_email(email):
		return {"code": "bad_email", "text": "Invalid e-mail address."}
	if gs.persistence.account_exists(acc) or gs.security.reserved_account(acc):
		return {"code": "account_taken", "text": "Account already exists."}
	var doc := {"name": acc, "password": PasswordHasher.hash_password(pw, gs.cfg.password_iterations),
		"created_at": gs.unix_time(), "characters": []}
	if email != "":
		doc["email"] = email
	if not gs.persistence.save_account(acc, doc):
		return {"code": "server", "text": "Could not create account."}
	gs.log.info("auth", "account registered: %s (%s)" % [acc, via])
	return {"account": acc}

func email_confirmed(doc: Dictionary) -> bool:
	return str(doc.get("email", "")) != "" and bool(doc.get("email_verified", false))

func _site() -> String:
	return gs.cfg.site_url if gs.cfg.site_url != "" else "the website"

func valid_email(email: String) -> bool:
	return email.length() <= 254 and _email_re.search(email) != null

func handle_login(s: GameServer.Session, m: Dictionary) -> void:
	if not s.greeted:
		_err(s, "hello_required", "Handshake required."); return
	if _insecure(s):
		return
	if s.player != null:
		_err(s, "bad_state", "Already in game."); return
	var acc := Proto.get_str(m, "account", 32).strip_edges().to_lower()
	var pw := Proto.get_str(m, "password", 128)
	# Lockouts per account and per address (a new connection does not reset them).
	var keys := ["acc:" + acc, "ip:" + s.address]
	var wait := gs.security.locked_for(keys)
	if wait > 0:
		_err(s, "locked", "Too many failed logins. Try again in %d s." % wait)
		return
	var doc = gs.persistence.load_account(acc)
	if doc == null or not PasswordHasher.verify(pw, doc.get("password", {})):
		gs.security.login_failed(keys)
		if gs.security.is_gm_account(acc):
			gs.security.audit(acc, s.address, "failed login on a GM account")
		s.login_failures += 1
		gs.log.warn("auth", "failed login account=%s session=%d (%d)" % [acc, s.id, s.login_failures])
		_err(s, "bad_login", "Invalid account or password.")
		if s.login_failures >= gs.cfg.max_login_failures:
			gs.kick(s.id, "too many failed logins")
		return
	var banned := gs.moderation.login_refusal(doc)       # launch review 2026-10-22: bans hold at login
	if banned != "":
		gs.log.info("auth", "login refused, banned: %s" % acc)
		_err(s, "banned", banned)
		return
	if gs.cfg.require_email_confirmation and not email_confirmed(doc):
		gs.log.info("auth", "login refused, e-mail not confirmed: %s" % acc)
		_err(s, "email_unconfirmed", "Confirm your e-mail first: open the link we sent you (check spam). For a new link, sign in at %s" % _site())
		return
	# Single session per account: drop any other connection using it.
	for other in gs.sessions.values():
		if other != s and other.account == acc:
			gs.kick(other.id, "logged in from another connection")
			break
	s.account = acc
	s.account_doc = doc
	s.login_failures = 0
	gs.security.login_ok("acc:" + acc)
	gs.security.reload()
	s.gm_ok = gs.security.insecure_admin(acc)
	if gs.security.is_gm_account(acc):
		gs.security.audit(acc, s.address, "login (GM account, powers %s)" % ("on: test server" if s.gm_ok else "locked until unlock"))
	gs.log.info("auth", "login account=%s session=%d" % [acc, s.id])
	gs.send_session(s.id, {"t": Proto.S_LOGIN_OK, "account": acc, "characters": character_list(doc),
		"vocations": _vocation_list(), "admin": s.gm_ok, "gm": gs.security.is_gm_account(acc)})

## GM powers come only from GmSecurity (device + phone unlock, or a test server).
func is_admin_account(acc: String) -> bool:
	return gs.security.insecure_admin(acc)

func character_list(doc: Dictionary) -> Array:
	var out: Array = []
	for n in doc.get("characters", []):
		var r = gs.persistence.load_character(str(n))
		if r is Dictionary:
			out.append({"name": r.get("name", n), "vocation": r.get("vocation", ""), "level": int(r.get("level", 1)), "map": r.get("map", ""),
				"look": r.get("outfit_look", {})})    # the lobby shows the hero as last dressed
	return out

func _vocation_list() -> Array:
	var out: Array = []
	for vid in gs.data.vocation_order:
		var v: Defs.VocationDefinition = gs.data.vocations[vid]
		out.append({"id": v.id, "name": v.name, "description": v.description})
	return out

func handle_create_character(s: GameServer.Session, m: Dictionary) -> void:
	var cdef := gs.data.character
	var name := Proto.get_str(m, "name", 32).strip_edges()
	var voc_id := Proto.get_str(m, "vocation", 16)
	while name.contains("  "):
		name = name.replace("  ", " ")
	if name.length() < cdef.name_min or name.length() > cdef.name_max or _name_re.search(name) == null:
		_err(s, "bad_name", "Name: %d-%d letters (spaces allowed)." % [cdef.name_min, cdef.name_max]); return
	name = name.capitalize()
	if not gs.data.vocations.has(voc_id):
		_err(s, "bad_vocation", "Unknown vocation."); return
	var chars: Array = s.account_doc.get("characters", [])
	if chars.size() >= cdef.max_characters_per_account:
		_err(s, "too_many", "Character limit reached."); return
	if gs.persistence.character_exists(name) or gs.security.reserved_character(name):
		_err(s, "name_taken", "That name is taken."); return
	if gs.moderation.name_blocked(name):
		_err(s, "bad_name", "That name is not allowed. Please choose another."); return
	var rec := new_character_record(name, s.account, voc_id)
	if not gs.persistence.save_character(name, rec):
		_err(s, "server", "Could not create character."); return
	chars.append(name)
	s.account_doc["characters"] = chars
	gs.persistence.save_account(s.account, s.account_doc)
	gs.log.info("auth", "character created %s (%s) account=%s" % [name, voc_id, s.account])
	gs.metrics.event("char_created", null, {"a": MetricsService.anon(s.account), "c": MetricsService.anon(name), "voc": voc_id})
	gs.send_session(s.id, {"t": Proto.S_CHAR_LIST, "characters": character_list(s.account_doc), "created": name})

func new_character_record(name: String, account: String, voc_id: String) -> Dictionary:
	var data := gs.data
	var voc: Defs.VocationDefinition = data.vocations[voc_id]
	var skills := {}
	for sid in data.skills:
		skills[sid] = {"level": data.skills[sid].start_level, "tries": 0.0}
	var equipment := {}
	for slot in voc.start_equipment:
		var iid := str(voc.start_equipment[slot])
		var st := {"id": iid, "count": 1}
		if slot == "ammo":
			st["count"] = 50
		equipment[slot] = st
	var inv: Array = []
	for it in voc.start_items:
		var iid2 := str(it.get("id", ""))
		var cnt := int(it.get("count", 1))
		if equipment.get("ammo", {}).get("id", "") == iid2:
			continue
		inv.append({"id": iid2, "count": cnt})
	inv.append_array(Coins.stacks(Coins.split(data.character.start_gold)))     # starting money, as coins (D-060)
	var start_map: Defs.MapDefinition = data.maps[data.character.start_map]
	# a new character wakes in front of the Great Portal (Chapter I, docs/CHAPTER_1.md)
	var start := start_map.arrival_point if start_map.arrival_point.x >= 0 else start_map.spawn_point
	var now_u := gs.unix_time()
	return {
		"name": name, "account": account, "vocation": voc_id, "level": 1, "xp": 0,
		"hp": voc.base_hp, "mana": voc.base_mana, "skills": skills, "inventory": inv, "equipment": equipment,
		"storage": [], "quests": {"awakening": {"state": "active", "progress": {}}},     # Chapter I starts at once
		"map": start_map.id, "x": start.x, "y": start.y, "arrival": true, "xp_table": data.combat.xp_curve,
		"stamina_minutes": float(data.stamina.max_stamina_minutes),
		"offline_training": {"skill": "", "started_at": 0, "minutes_available": float(data.training.offline_max_minutes), "counter_updated_at": now_u},
		"last_logout_at": now_u, "created_at": now_u, "deaths": 0, "fight_mode": "chase",
		"tutorial": TutorialService.new_record(), "version": 1,
	}
