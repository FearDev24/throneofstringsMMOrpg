class_name GmSecurity
extends RefCounted
## Account security (docs/SECURITY.md).
## Layer 1: reserved names, login lockouts per account and per address, and an audit log of
##   every GM action.
## Layer 2: a GM account gets NO power from its password alone. Powers are unlocked in game by
##   (a) a signature from an authorized computer, whose private key never leaves it (the server
##       keeps only public keys), and
##   (b) the 6-digit code of the owner's phone authenticator app (TOTP).
##   Authorizing a new computer needs the phone code or the 12-word recovery phrase.
## The phone secret and the 12 words belong to the OWNER account (doc.owner) and to no one
## else. The owner manages everything in game, in the GM panel's owner tab: time-limited GM for
## a character, revoking it, and new phone secret + words. Every owner action needs the owner's
## unlocked session (authorized computer + phone code) and a FRESH phone code (or the 12 words).
## All of it lives in the server's data folder (security/gm.json), never in the repository.

var gs: GameServer
var doc := {"accounts": {}}
var audit_lines: Array = []        # last lines, also appended to security/gm_audit.log
var _fails := {}                   # "acc:<name>" / "ip:<addr>" -> {n, until}
var _gm_fails := {}                # account -> {n, until}  (unlock / pair attempts)
var _last_step := {}               # account -> last TOTP step used (a code works once)
var _challenges := {}              # session id -> {nonce, until}

## Account names nobody may register (staff look-alikes and every GM account).
const RESERVED := ["admin", "adm", "administrator", "administrador", "dev", "developer", "gm", "god",
	"root", "staff", "support", "suporte", "mod", "moderator", "owner", "system", "server", "tutor",
	"gamemaster", "sysop", "leo"]
## Character names may not start with a staff title.
const RESERVED_NAME_PREFIXES := ["gm ", "adm ", "admin", "god ", "game master", "gamemaster", "staff ", "support ", "tutor "]
## Lockout after N failures: [failures, seconds].
const LOCK_STEPS := [[15, 3600], [10, 300], [5, 60]]
const GM_LOCK_STEPS := [[9, 86400], [6, 3600], [3, 900]]
const CHALLENGE_MS := 60000
const SIGN_PREFIX := "throne-of-strings-gm-unlock|"

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func reload() -> void:
	var root := _root()
	if root != "":
		DirAccess.make_dir_recursive_absolute(root + "/security")
	var d = gs.persistence.backend.load_doc("security", "gm")
	doc = d if d is Dictionary else {"accounts": {}}
	if not doc.get("accounts") is Dictionary:
		doc["accounts"] = {}
	# One owner (docs/SECURITY.md): the only phone secret and recovery words. Older files had a
	# single account with its own secret: that account is the owner.
	if str(doc.get("owner", "")) == "":
		for acc in doc["accounts"]:
			if str(doc["accounts"][acc].get("totp", "")) != "":
				doc["owner"] = acc
				break

func save() -> bool:
	return gs.persistence.backend.save_doc("security", "gm", doc)

func _root() -> String:
	var b = gs.persistence.backend
	return b.root if b is PersistenceService.JsonFileBackend else ""

# ---- who is a GM ------------------------------------------------------------------------
func is_gm_account(acc: String) -> bool:
	return doc["accounts"].has(acc) or insecure_admin(acc)

## Test servers only (started with --gm-insecure-test, dev mode): the old behaviour, an
## account in admin_accounts is a GM at login. Never used by the owner's real server.
func insecure_admin(acc: String) -> bool:
	return gs.cfg.gm_insecure_test and gs.cfg.dev_mode and gs.cfg.admin_accounts.has(acc)

func reserved_account(acc: String) -> bool:
	var a := acc.to_lower()
	if insecure_admin(a):
		return false               # throw-away test servers create their test GM accounts
	return RESERVED.has(a) or a.begins_with("gm_") or a.begins_with("adm") or is_gm_account(a)

func reserved_character(name: String) -> bool:
	var n := name.to_lower()
	for pre in RESERVED_NAME_PREFIXES:
		if n.begins_with(pre):
			return true
	return false

# ---- login lockouts (layer 1) -------------------------------------------------------------
## Seconds left before these keys may try again (0 = free).
func locked_for(keys: Array) -> int:
	var left := 0
	for k in keys:
		var f: Dictionary = _fails.get(k, {})
		left = maxi(left, int(ceil((int(f.get("until", 0)) - gs.now_ms) / 1000.0)))
	return left

func login_failed(keys: Array) -> void:
	for k in keys:
		var f: Dictionary = _fails.get(k, {"n": 0, "until": 0})
		f["n"] = int(f["n"]) + 1
		for st in LOCK_STEPS:                  # longest lock first
			if int(f["n"]) >= int(st[0]):
				f["until"] = gs.now_ms + int(st[1]) * 1000
				break
		_fails[k] = f

func login_ok(acc_key: String) -> void:
	_fails.erase(acc_key)

# ---- audit ------------------------------------------------------------------------------
func audit(who: String, address: String, text: String) -> void:
	var line := "%s  %s  %s  %s" % [Time.get_datetime_string_from_unix_time(gs.unix_time()), who, address, text]
	audit_lines.append(line)
	if audit_lines.size() > 500:
		audit_lines.pop_front()
	gs.log.warn("gm", line)
	var root := _root()
	if root == "":
		return
	var path := root + "/security/gm_audit.log"
	var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if f:
		f.seek_end()
		f.store_line(line)
		f.close()

# ---- GM unlock (layer 2) ------------------------------------------------------------------
func _gm_locked(acc: String) -> int:
	return maxi(0, int(ceil((int(_gm_fails.get(acc, {}).get("until", 0)) - gs.now_ms) / 1000.0)))

func _gm_failed(s: GameServer.Session, why: String) -> void:
	var f: Dictionary = _gm_fails.get(s.account, {"n": 0, "until": 0})
	f["n"] = int(f["n"]) + 1
	for st in GM_LOCK_STEPS:
		if int(f["n"]) >= int(st[0]):
			f["until"] = gs.now_ms + int(st[1]) * 1000
			break
	_gm_fails[s.account] = f
	audit(s.account, s.address, "GM auth FAILED: " + why)
	_result(s, false, "Not authorized.")

func _result(s: GameServer.Session, ok: bool, text: String, extra := {}) -> void:
	var m := {"t": Proto.S_GM_RESULT, "ok": ok, "text": text}
	m.merge(extra)
	gs.send_session(s.id, m)

func _entry(acc: String) -> Dictionary:
	return doc["accounts"].get(acc, {})

func owner() -> String:
	return str(doc.get("owner", ""))

## Every GM action is approved by the OWNER's phone: one secret, one authenticator. A code is
## accepted once (replays fail). When a code is wrong only because the phone's clock is off,
## the audit says so (the code itself is never logged).
var last_totp_note := ""
func _check_totp(_acc: String, code: String) -> bool:
	last_totp_note = ""
	var secret := str(_entry(owner()).get("totp", ""))
	if secret == "":
		last_totp_note = "no owner phone secret (run the GM setup)"
		return false
	var now := gs.unix_time()
	var step := Totp.match_step(secret, code, now)
	if step >= 0 and step <= int(_last_step.get("owner", -1)):
		last_totp_note = "code already used"
		return false
	if step < 0:
		var c := code.strip_edges()
		for d in range(-40, 41):
			if c.length() == Totp.DIGITS and Totp.code_at(secret, now / Totp.PERIOD + d) == c:
				last_totp_note = "phone clock is off by about %d s (set the phone to automatic time)" % (d * Totp.PERIOD)
				break
		if last_totp_note == "":
			last_totp_note = "code does not match the owner's authenticator entry"
		return false
	_last_step["owner"] = step
	return true

func _check_words(acc: String, phrase: String) -> bool:
	var norm := RecoveryWords.normalize(phrase)
	var h = _entry(owner()).get("recovery")
	return acc == owner() and norm != "" and h is Dictionary and PasswordHasher.verify(norm, h)

## Step 1 of an unlock: a fresh random value for the authorized computer to sign.
func handle_challenge(s: GameServer.Session, _m: Dictionary) -> void:
	reload()                     # another session may have changed it
	if not doc["accounts"].has(s.account):
		_result(s, false, "Not authorized."); return
	var nonce := Crypto.new().generate_random_bytes(32).hex_encode()
	_challenges[s.id] = {"nonce": nonce, "until": gs.now_ms + CHALLENGE_MS}
	gs.send_session(s.id, {"t": Proto.S_GM_CHALLENGE, "nonce": nonce})

## Step 2: {device, sig (base64), totp}. Needs a signature from an authorized device over this
## session's challenge AND a fresh phone code.
func handle_unlock(s: GameServer.Session, m: Dictionary) -> void:
	var acc := s.account
	if not doc["accounts"].has(acc):
		_gm_failed(s, "not a GM account"); return
	var wait := _gm_locked(acc)
	if wait > 0:
		_result(s, false, "Too many attempts. Wait %d min." % ceili(wait / 60.0)); return
	var ch: Dictionary = _challenges.get(s.id, {})
	_challenges.erase(s.id)                        # one use per challenge
	if ch.is_empty() or gs.now_ms > int(ch["until"]):
		_gm_failed(s, "no or expired challenge"); return
	var dev_id := Proto.get_str(m, "device", 64)
	var dev: Dictionary = {}
	for d in _entry(acc).get("devices", []):
		if str(d.get("id", "")) == dev_id:
			dev = d
	if dev.is_empty():
		_gm_failed(s, "unknown device %s" % dev_id); return
	var sig := Marshalls.base64_to_raw(Proto.get_str(m, "sig", 2048))
	if not verify_signature(str(dev["pub"]), SIGN_PREFIX + acc + "|" + str(ch["nonce"]), sig):
		_gm_failed(s, "bad signature from device %s" % dev_id); return
	if not _check_totp(acc, Proto.get_str(m, "totp", 12)):
		_gm_failed(s, "phone code: %s (device %s)" % [last_totp_note, dev_id]); return
	_gm_fails.erase(acc)
	dev["last_used"] = gs.unix_time()
	save()
	elevate(s)
	audit(acc, s.address, "GM unlocked on device %s (%s)" % [dev_id, str(dev.get("name", ""))])
	_result(s, true, "GM powers unlocked.")

## Authorize this computer: {pub (PEM public key), name, totp | words}.
func handle_pair(s: GameServer.Session, m: Dictionary) -> void:
	reload()
	var acc := s.account
	if not doc["accounts"].has(acc):
		_gm_failed(s, "pair on a non-GM account"); return
	var wait := _gm_locked(acc)
	if wait > 0:
		_result(s, false, "Too many attempts. Wait %d min." % ceili(wait / 60.0)); return
	var pub := Proto.get_str(m, "pub", 4096)
	var key := CryptoKey.new()
	if not pub.begins_with("-----BEGIN PUBLIC KEY-----") or key.load_from_string(pub, true) != OK:
		_gm_failed(s, "pair with an invalid key"); return
	var words := Proto.get_str(m, "words", 400)
	var by := ""
	if words != "" and _check_words(acc, words):
		by = "recovery phrase"
	elif _check_totp(acc, Proto.get_str(m, "totp", 12)):
		by = "phone code"
	else:
		_gm_failed(s, "pair: %s" % ("recovery words do not match" if words != "" else "phone code: " + last_totp_note)); return
	var e := _entry(acc)
	var devices: Array = e.get("devices", [])
	if devices.size() >= 5:
		_result(s, false, "Device limit reached (5). Remove one in the GM panel's owner tab."); return
	var id := Crypto.new().generate_random_bytes(6).hex_encode()
	devices.append({"id": id, "name": Proto.get_str(m, "name", 40).strip_edges().left(40), "pub": pub,
		"added_at": gs.unix_time(), "last_used": 0})
	e["devices"] = devices
	save()
	_gm_fails.erase(acc)
	audit(acc, s.address, "device %s authorized by %s" % [id, by])
	_result(s, true, "This computer is now authorized.", {"device": id})

static func verify_signature(pub_pem: String, payload: String, sig: PackedByteArray) -> bool:
	var key := CryptoKey.new()
	if sig.is_empty() or key.load_from_string(pub_pem, true) != OK:
		return false
	return Crypto.new().verify(HashingContext.HASH_SHA256, payload.sha256_buffer(), sig, key)

## Gives this session GM powers (and its character, if already in game).
func elevate(s: GameServer.Session) -> void:
	s.gm_ok = true
	if s.player:
		grant(s.player)

static func default_powers() -> Dictionary:
	return {"god": true, "all": true, "nocd": false, "ghost": false, "speed": 1.0}

func grant(p: ServerPlayer) -> void:
	p.is_admin = true
	if p.gm.is_empty():
		p.gm = default_powers()
	p.gm["owner"] = p.account == owner()
	p.dirty_self = true
	gs.world.mark_dirty(p)

# ---- owner: time-limited GM for other characters -------------------------------------------
const GRANT_MINUTES := [60, 360, 1440, 10080, 43200]    # 1 h, 6 h, 1 day, 7 days, 30 days

func grants() -> Dictionary:
	if not doc.get("grants") is Dictionary:
		doc["grants"] = {}
	return doc["grants"]

## The unexpired grant of a character ({} when none).
func active_grant(char_name: String) -> Dictionary:
	var g: Dictionary = grants().get(char_name.to_lower(), {})
	return g if not g.is_empty() and int(g.get("until", 0)) > gs.unix_time() else {}

## Powers of a character granted GM by the owner: the usual powers, never the owner's tab.
func apply_grant(p: ServerPlayer) -> bool:
	var g := active_grant(p.name)
	if g.is_empty() or str(g.get("account", "")) != p.account:
		return false
	p.is_admin = true
	p.gm = default_powers()
	p.gm["granted_until"] = int(g["until"])
	p.dirty_self = true
	return true

func _is_owner_session(s: GameServer.Session) -> bool:
	return s.gm_ok and owner() != "" and s.account == owner()

## Owner requests: {op: list | grant {name, minutes, totp} | revoke {name} | rotate {totp | words}}.
func handle_owner(s: GameServer.Session, m: Dictionary) -> void:
	reload()
	if not _is_owner_session(s):
		audit(s.account, s.address, "owner request REFUSED (not the owner's unlocked session)")
		gs.send_session(s.id, {"t": Proto.S_GM_OWNER, "ok": false, "text": "Not authorized."})
		return
	var op := Proto.get_str(m, "op", 16)
	match op:
		"grant":
			var name := Proto.get_str(m, "name", 32).strip_edges()
			var minutes := Proto.get_int(m, "minutes")
			var rec = gs.persistence.load_character(name)
			if not GRANT_MINUTES.has(minutes):
				_owner_reply(s, false, "Choose a duration."); return
			if not rec is Dictionary:
				_owner_reply(s, false, "Character '%s' not found." % name); return
			if str(rec.get("account", "")) == owner():
				_owner_reply(s, false, "Your own characters are already GM."); return
			if not _check_totp(s.account, Proto.get_str(m, "totp", 12)):
				audit(s.account, s.address, "grant FAILED (%s): %s" % [name, last_totp_note])
				_owner_reply(s, false, "Phone code not accepted: " + last_totp_note); return
			var until := gs.unix_time() + minutes * 60
			grants()[str(rec["name"]).to_lower()] = {"name": str(rec["name"]), "account": str(rec.get("account", "")),
				"until": until, "at": gs.unix_time(), "by": s.account}
			save()
			audit(s.account, s.address, "GM granted to %s (%s) for %d min" % [rec["name"], rec.get("account", ""), minutes])
			var online := gs.world.find_player_by_name(str(rec["name"]))
			if online and apply_grant(online):
				gs.world.mark_dirty(online)
				gs.notice(online, "You are a game master until %s." % Time.get_datetime_string_from_unix_time(until).replace("T", " "), "info")
			_owner_reply(s, true, "%s is GM for %s." % [rec["name"], _dur(minutes)])
		"revoke":
			var name2 := Proto.get_str(m, "name", 32).strip_edges().to_lower()
			if grants().erase(name2):
				save()
				audit(s.account, s.address, "GM revoked from %s" % name2)
				var on2 := gs.world.find_player_by_name(name2)
				if on2 and on2.account != owner():
					_drop_powers(on2, "Your game master powers were removed.")
			_owner_reply(s, true, "Revoked.")
		"rotate":
			var ok := _check_totp(s.account, Proto.get_str(m, "totp", 12)) or _check_words(s.account, Proto.get_str(m, "words", 400))
			if not ok:
				audit(s.account, s.address, "rotate FAILED")
				_owner_reply(s, false, "Give your current phone code or your 12 words."); return
			var e := _entry(owner())
			var secret := Totp.new_secret()
			var words := RecoveryWords.generate()
			e["totp"] = secret
			e["recovery"] = PasswordHasher.hash_password(words, 20000)
			e["rotated_at"] = gs.unix_time()
			_last_step.erase("owner")
			save()
			audit(s.account, s.address, "owner phone secret and recovery words REPLACED")
			# shown once, only to this session; never logged or stored in clear
			gs.send_session(s.id, {"t": Proto.S_GM_OWNER, "ok": true, "text": "New phone key and words.",
				"new_secret": secret, "new_words": words, "grants": _grant_list()})
		"revoke_device":
			var did := Proto.get_str(m, "id", 32)
			var e2 := _entry(owner())
			var keep: Array = []
			for dv in e2.get("devices", []):
				if str(dv.get("id", "")) != did:
					keep.append(dv)
			e2["devices"] = keep
			save()
			audit(s.account, s.address, "owner removed computer %s" % did)
			_owner_reply(s, true, "Computer removed.")
		_:
			_owner_reply(s, true, "")

func _owner_reply(s: GameServer.Session, ok: bool, text: String) -> void:
	var devs: Array = []
	for dv in _entry(owner()).get("devices", []):
		devs.append({"id": dv.get("id", ""), "name": dv.get("name", ""), "last_used": int(dv.get("last_used", 0))})
	gs.send_session(s.id, {"t": Proto.S_GM_OWNER, "ok": ok, "text": text, "grants": _grant_list(), "devices": devs, "now": gs.unix_time()})

func _grant_list() -> Array:
	var out: Array = []
	var now := gs.unix_time()
	for k in grants():
		var g: Dictionary = grants()[k]
		if int(g.get("until", 0)) > now:
			out.append({"name": g.get("name", k), "account": g.get("account", ""), "left": int(g["until"]) - now})
	return out

static func _dur(minutes: int) -> String:
	return {60: "1 hour", 360: "6 hours", 1440: "1 day", 10080: "7 days", 43200: "30 days"}.get(minutes, "%d min" % minutes)

func _drop_powers(p: ServerPlayer, why: String) -> void:
	p.is_admin = false
	p.gm = {}
	p.dirty_self = true
	gs.world.mark_dirty(p)
	gs.notice(p, why, "info")

## Grants run out on their own: checked every few seconds.
var _next_grant_check := 0
func tick() -> void:
	if gs.now_ms < _next_grant_check:
		return
	_next_grant_check = gs.now_ms + 5000
	var now := gs.unix_time()
	for p in gs.world.players.values():
		if p.is_admin and p.gm.has("granted_until") and int(p.gm["granted_until"]) <= now:
			_drop_powers(p, "Your game master time is over.")
			audit(p.account, "", "GM time over for %s" % p.name)
