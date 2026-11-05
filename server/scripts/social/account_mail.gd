class_name AccountMail
extends RefCounted
## The account's Mail (Correio, D-116): rewards kept for the account and claimed in game, once.
## The first use is the launch reset (BetaReset): every beta battle pass reward a character
## earned becomes a message of its account, claimed after the reset.
##
## Collection "account_mail", one document per account:
##   {account, messages: [{id, kind, title, body, character, account_created, created_at,
##     choices: [{id, kind: "pet"|"cosmetic", target}], fixed: choice id or "",
##     claimed_at, claimed_by, choice}]}
##
## Safe by design:
##   - the reward is never an item: claiming records the choice in this document, and every
##     character of the account owns what its claimed messages hold (apply(), at login and on
##     claim). Nothing to trade, sell or drop, and nothing to duplicate;
##   - one write decides a claim (the message's claimed_at): a crash or a reconnection before or
##     after it leaves the reward either unclaimed or claimed, never both or lost;
##   - a message belongs to the account it was written for: its creation time is kept and must
##     match (an account deleted and made again with the same name gets nothing);
##   - messages are written by the server only (BetaReset, never from a client message).

const COL := "account_mail"

var gs: GameServer

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func load_doc(acc: String) -> Dictionary:
	var d = gs.persistence.backend.load_doc(COL, PersistenceService.key(acc))
	if d is Dictionary and d.get("messages") is Array:
		return d
	return {"account": acc, "messages": []}

func save_doc(acc: String, d: Dictionary) -> bool:
	d["account"] = acc
	return gs.persistence.backend.save_doc(COL, PersistenceService.key(acc), d)

## Adds a message, or refreshes one with the same id that was not claimed yet (a reset run twice
## writes the same ids). A claimed message is never touched. Returns false if it was not saved.
func put(acc: String, msg: Dictionary) -> bool:
	var d := load_doc(acc)
	var id := str(msg.get("id", ""))
	if id == "":
		return false
	for i in d["messages"].size():
		var m: Dictionary = d["messages"][i]
		if str(m.get("id", "")) == id:
			if int(m.get("claimed_at", 0)) > 0:
				return true
			var keep := msg.duplicate(true)
			keep["created_at"] = int(m.get("created_at", gs.unix_time()))
			keep["claimed_at"] = 0
			d["messages"][i] = keep
			return save_doc(acc, d)
	var fresh := msg.duplicate(true)
	fresh["created_at"] = gs.unix_time()
	fresh["claimed_at"] = 0
	fresh["claimed_by"] = ""
	fresh["choice"] = ""
	d["messages"].append(fresh)
	return save_doc(acc, d)

func pending(acc: String) -> int:
	var n := 0
	for m in load_doc(acc)["messages"]:
		if int(m.get("claimed_at", 0)) <= 0:
			n += 1
	return n

## The account document as this player's session holds it.
func _account_doc(p: ServerPlayer) -> Dictionary:
	var s: GameServer.Session = gs.sessions.get(p.session_id)
	return s.account_doc if s and s.account_doc is Dictionary else {}

## Is this message for the account as it is now (not a namesake made after the reset)?
func _same_account(p: ServerPlayer, m: Dictionary) -> bool:
	var want := int(m.get("account_created", 0))
	return want <= 0 or int(_account_doc(p).get("created_at", 0)) == want

## The choice a claimed message gave.
static func _given(m: Dictionary) -> Dictionary:
	var cid := str(m.get("choice", ""))
	for c in m.get("choices", []):
		if str(c.get("id", "")) == cid:
			return c
	return {}

## Every claimed reward of the account, owned by this character too (idempotent: pets and
## cosmetics are sets). Returns how many were new to it.
func apply(p: ServerPlayer) -> int:
	var n := 0
	for m in load_doc(p.account)["messages"]:
		if int(m.get("claimed_at", 0)) <= 0 or not _same_account(p, m):
			continue
		var c := _given(m)
		var target := str(c.get("target", ""))
		match str(c.get("kind", "")):
			"pet":
				if PetCatalog.exists(target) and not p.pets.has(target):
					p.pets[target] = gs.unix_time()
					n += 1
			"cosmetic":
				if CosmeticCatalog.exists(target) and not p.cosmetics.has(target):
					p.cosmetics[target] = gs.unix_time()
					n += 1
	return n

## Login: rewards claimed by another character of the account are here too; a waiting message
## is announced.
func on_login(p: ServerPlayer) -> void:
	var waiting := 0
	for m in load_doc(p.account)["messages"]:
		if int(m.get("claimed_at", 0)) <= 0 and _same_account(p, m):
			waiting += 1
	if waiting > 0:
		gs.notice(p, "You have rewards waiting in the Mail (Menu > Mail).", "good")
		send(p)

## S_MAIL_BOX: the account's messages (newest first).
func send(p: ServerPlayer) -> void:
	var out: Array = []
	for m in load_doc(p.account)["messages"]:
		if not _same_account(p, m):
			continue
		out.append({"id": str(m.get("id", "")), "kind": str(m.get("kind", "")), "title": str(m.get("title", "")),
			"body": str(m.get("body", "")), "character": str(m.get("character", "")),
			"choices": m.get("choices", []), "fixed": str(m.get("fixed", "")),
			"claimed_at": int(m.get("claimed_at", 0)), "claimed_by": str(m.get("claimed_by", "")),
			"choice": str(m.get("choice", "")), "created_at": int(m.get("created_at", 0))})
	out.reverse()
	gs.send(p, {"t": Proto.S_MAIL_BOX, "messages": out})

## C_MAIL_CLAIM {id, choice}: claims one message, once.
func claim(p: ServerPlayer, msg: Dictionary) -> void:
	var id := Proto.get_str(msg, "id", 96)
	var choice := Proto.get_str(msg, "choice", 48)
	var d := load_doc(p.account)
	var idx := -1
	for i in d["messages"].size():
		if str(d["messages"][i].get("id", "")) == id:
			idx = i
	if idx < 0:
		gs.anticheat(p, "mail claim of an unknown message: %s" % id)
		return
	var m: Dictionary = d["messages"][idx]
	if not _same_account(p, m):
		gs.anticheat(p, "mail claim for another account: %s" % id)
		return
	if int(m.get("claimed_at", 0)) > 0:
		gs.notice(p, "You already claimed that reward.", "error")
		send(p)
		return
	var fixed := str(m.get("fixed", ""))
	if fixed != "":
		choice = fixed
	var c := {}
	for o in m.get("choices", []):
		if str(o.get("id", "")) == choice:
			c = o
	if c.is_empty():
		gs.notice(p, "Pick one of the rewards first.", "error")
		send(p)
		return
	m["claimed_at"] = gs.unix_time()
	m["claimed_by"] = p.name
	m["choice"] = choice
	if not save_doc(p.account, d):
		gs.notice(p, "The Mail could not be saved. Try again in a moment.", "error")
		gs.log.error("mail", "%s (%s): claim of %s not saved" % [p.name, p.account, id])
		return
	gs.log.info("mail", "%s (%s) claimed %s: %s" % [p.name, p.account, id, choice])
	gs.metrics.event("mail_claim", p, {"id": id, "choice": choice})
	apply(p)
	if str(c.get("kind", "")) == "pet":
		gs.notice(p, "Reward claimed: a new pet for every character of your account. Open Menu > Pets to call it.", "good")
	else:
		gs.notice(p, "Reward claimed: a new cosmetic for every character of your account. Open Menu > Outfit > Cosmetics to wear it.", "good")
	gs.player_sessions.save_player(p)
	gs.pets.send(p)
	gs.cosmetics.send(p)
	send(p)
