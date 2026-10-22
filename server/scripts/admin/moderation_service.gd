class_name ModerationService
extends RefCounted
## Moderation for launch (launch review 2026-10-22, blocker 2): a game master can ban an account
## (for some hours or for good) and mute its chat (for some minutes), and lift either. Both are
## kept in the account file ("ban" / "mute": {until, reason, by, at}; until 0 = permanent), so
## they hold across logins and restarts. A banned account cannot log in (and is sent off at once);
## a muted one cannot speak in local, party or guild chat nor send private messages.
## Character names on creation are also checked against a list of offensive words
## (resources/data/name_blocklist.json).
## The GM commands live in AdminService; every one is in the GM audit log.

var gs: GameServer
var _blocked: Array = []                  # lower-case words a character name may not contain

func _init(p_gs: GameServer) -> void:
	gs = p_gs
	var d = DefUtil.load_json(GameData.DATA_DIR + "name_blocklist.json")
	if d is Dictionary:
		for w in d.get("words", []):
			_blocked.append(str(w).to_lower())

# ---- state ----------------------------------------------------------------------------------
func _active(e) -> bool:
	return e is Dictionary and not e.is_empty() and (int(e.get("until", 0)) == 0 or int(e["until"]) > gs.unix_time())

func ban_of(doc: Dictionary) -> Dictionary:
	return doc.get("ban", {}) if _active(doc.get("ban")) else {}

func mute_of(doc: Dictionary) -> Dictionary:
	return doc.get("mute", {}) if _active(doc.get("mute")) else {}

## Why this account may not log in ("" = it may).
func login_refusal(doc: Dictionary) -> String:
	var b := ban_of(doc)
	if b.is_empty():
		return ""
	var reason := str(b.get("reason", ""))
	if int(b.get("until", 0)) == 0:
		return "This account is banned. Reason: %s" % reason if reason != "" else "This account is banned."
	var when := Time.get_datetime_string_from_unix_time(int(b["until"])).replace("T", " ").left(16)
	return "This account is banned until %s (UTC). Reason: %s" % [when, reason] if reason != "" else "This account is banned until %s (UTC)." % when

## Why this session may not chat ("" = it may).
func chat_refusal(s: GameServer.Session) -> String:
	var m := mute_of(s.account_doc if s.account_doc is Dictionary else {})
	if m.is_empty():
		return ""
	if int(m.get("until", 0)) == 0:
		return "You are muted."
	return "You are muted for %d more minutes." % maxi(1, ceili((int(m["until"]) - gs.unix_time()) / 60.0))

## A character name with an offensive word, case ignored. A long word (6+ letters) counts
## anywhere in the name; a short one only where a part of the name starts with it, so an innocent
## name that merely contains it ("Computador", "Deputado") is not refused.
func name_blocked(name: String) -> bool:
	var low := name.to_lower()
	var flat := low.replace(" ", "")
	var parts := low.split(" ", false)
	for w in _blocked:
		if w == "":
			continue
		if w.length() >= 6 and flat.contains(w):
			return true
		for part in parts:
			if part.begins_with(w):
				return true
	return false

# ---- GM actions ------------------------------------------------------------------------------
## The account behind a character name (online or not) and the session using it, if any.
func _target(name: String) -> Dictionary:
	var online := gs.world.find_player_by_name(name)
	var acc := ""
	if online:
		acc = online.account
	else:
		var r = gs.persistence.load_character(name.strip_edges().capitalize())
		if r is Dictionary:
			acc = str(r.get("account", ""))
	if acc == "":
		return {}
	var sess: GameServer.Session = null
	for s in gs.sessions.values():
		if s.account == acc:
			sess = s
	var doc = sess.account_doc if sess != null and sess.account_doc is Dictionary else gs.persistence.load_account(acc)
	if not (doc is Dictionary):
		return {}
	return {"account": acc, "doc": doc, "session": sess, "player": online}

## /ban, /mute: `minutes` 0 = permanent. Returns the GM's answer.
func apply(gm: ServerPlayer, kind: String, name: String, minutes: int, reason: String) -> String:
	var online := gs.world.find_player_by_name(name)
	if online == gm or (online != null and online.account == gm.account):
		return "Not on your own account."
	var t := _target(name)
	if t.is_empty():
		return "Player not found."
	if t["account"] == gm.account:
		return "Not on your own account."
	if gs.security.is_gm_account(t["account"]):
		return "Game master accounts are not moderated from here."
	var doc: Dictionary = t["doc"]
	doc[kind] = {"until": 0 if minutes <= 0 else gs.unix_time() + minutes * 60, "reason": reason.left(120), "by": gm.name, "at": gs.unix_time()}
	gs.persistence.save_account(t["account"], doc)
	var span := "permanently" if minutes <= 0 else ("for %d min" % minutes if kind == "mute" else "for %d h" % maxi(1, minutes / 60))
	gs.log.warn("moderation", "%s %s %s (%s) %s: %s" % [gm.name, kind, name, t["account"], span, reason])
	if kind == "ban" and t["session"] != null:
		gs.kick(t["session"].id, login_refusal(doc))
	elif kind == "mute" and t["player"] != null:
		gs.notice(t["player"], chat_refusal(t["session"]) if t["session"] != null else "You are muted.", "error")
	return "%s %s %s." % [name, "banned" if kind == "ban" else "muted", span]

## /unban, /unmute.
func lift(gm: ServerPlayer, kind: String, name: String) -> String:
	var t := _target(name)
	if t.is_empty():
		return "Player not found."
	var doc: Dictionary = t["doc"]
	if not doc.has(kind):
		return "%s is not %s." % [name, "banned" if kind == "ban" else "muted"]
	doc.erase(kind)
	gs.persistence.save_account(t["account"], doc)
	gs.log.warn("moderation", "%s lifted %s on %s (%s)" % [gm.name, kind, name, t["account"]])
	if kind == "mute" and t["player"] != null:
		gs.notice(t["player"], "You can chat again.", "info")
	return "%s: %s lifted." % [name, kind]

## "/ban Dark Wizard 24 spam" -> name "Dark Wizard", amount 24, reason "spam" (names have spaces:
## the name ends at the first number or "perm").
static func parse(a: PackedStringArray) -> Dictionary:
	var i := 0
	while i < a.size() and not (a[i].is_valid_int() or a[i].to_lower() == "perm"):
		i += 1
	if i == 0 or i >= a.size():
		return {}
	var amount := 0 if a[i].to_lower() == "perm" else maxi(1, int(a[i]))
	return {"name": " ".join(a.slice(0, i)), "amount": amount, "reason": " ".join(a.slice(i + 1))}
