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
## The GM list, the TOTP secret, the phrase hash and the device keys live in the server's data
## folder (security/gm.json), written by tools/gm_setup.gd, never in the repository.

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
	reload()                     # tools/gm_setup.gd may have changed it while the server runs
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
		_result(s, false, "Device limit reached (5). Revoke one with tools/gm_setup."); return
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
	p.dirty_self = true
	gs.world.mark_dirty(p)
