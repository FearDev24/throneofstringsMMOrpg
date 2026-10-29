class_name CosmeticService
extends RefCounted
## Cosmetic effects (docs/STRINGS_COSMETIC_SELECTION_SYSTEM.md, D-092): an aura, wings or a
## spirit manifestation equipped independently of the outfit, one per character. Purely visual:
## nothing here touches stats, collision, speed or damage. The server checks every choice
## (a known, approved cosmetic the character owns) and never trusts the id the client sends.
##
## Kept apart from the outfit system on purpose: its own save fields ("cosmetics" owned,
## "cosmetic" equipped) and its own net field ("cfx"); the old addon data is never read or
## written here. Changing the outfit never touches the cosmetic, and the other way round.

const CHANGE_GAP_MS := 400          # equip / unequip at most this often

var gs: GameServer

func _init(p_gs: GameServer) -> void:
	gs = p_gs
	# isolated lab mode for test servers only (prototypes, never real characters): the flag
	# on the command line AND the design folder of a source checkout (CosmeticCatalog.set_lab)
	CosmeticCatalog.set_lab(OS.get_cmdline_user_args().has("--cosmetics-lab") or OS.get_cmdline_args().has("--cosmetics-lab"))
	if CosmeticCatalog.lab:
		gs.log.info("cosmetics", "LAB MODE: design prototypes are equippable on this server (test servers only)")

func owns(p: ServerPlayer, id: String) -> bool:
	var d := CosmeticCatalog.get_def(id)
	if d.is_empty():
		return false
	# a Store cosmetic belongs to the account (every character of it), the rest to the character
	return bool(d.get("free", false)) or p.cosmetics.has(id) or (gs.shop != null and gs.shop.owns_cosmetic(p, id))

## The cosmetic worn, made valid: one no longer known (not approved any more, lab off) or no
## longer owned falls back to none. Used at login, so an old or odd save is always safe.
func current(p: ServerPlayer) -> String:
	var id := p.cosmetic
	if id == "" or not CosmeticCatalog.valid_id(id) or not owns(p, id):
		return ""
	return id

func apply(p: ServerPlayer, dirty := true) -> void:
	var id := current(p)
	if id == p.cosmetic:
		return
	p.cosmetic = id
	if dirty:
		gs.world.mark_dirty(p)

## C_COSMETIC_SET {id}: "" takes the cosmetic off.
func set_cosmetic(p: ServerPlayer, msg: Dictionary) -> void:
	var raw = msg.get("id", "")
	if not (raw is String) or (raw != "" and not CosmeticCatalog.valid_id(raw)):
		gs.anticheat(p, "cosmetic id malformed")
		return
	var id: String = raw
	if gs.now_ms < p.cosmetic_change_at:
		gs.notice(p, "Wait a moment before changing again.", "error")
		send(p)
		return
	if id != "":
		if not CosmeticCatalog.exists(id):
			gs.anticheat(p, "cosmetic unknown: %s" % id)
			send(p)
			return
		if not owns(p, id):
			gs.notice(p, "You have not unlocked that cosmetic yet.", "error")
			send(p)
			return
	p.cosmetic_change_at = gs.now_ms + CHANGE_GAP_MS
	if id != p.cosmetic:
		p.cosmetic = id
		gs.world.mark_dirty(p)                 # everyone around sees it (net field "cfx")
		gs.player_sessions.save_player(p)
	send(p)

## A reward (a quest, an event, a GM on a test server) unlocks a cosmetic for the character.
func unlock(p: ServerPlayer, id: String, announce := true) -> bool:
	if not CosmeticCatalog.exists(id):
		return false
	if not p.cosmetics.has(id):
		p.cosmetics[id] = int(Time.get_unix_time_from_system())
		if announce:
			gs.notice(p, "New cosmetic: %s! Open Menu > Outfit > Cosmetics to equip it." % str(CosmeticCatalog.get_def(id).get("name", id)), "info")
		gs.player_sessions.save_player(p)
	send(p)
	return true

## Using a cosmetic token (inventory, D-094): unlocks its cosmetic and consumes the token.
## Returns "" or why not. The token is tradeable; the cosmetic, once unlocked, is not.
func use_token(p: ServerPlayer, idx: int) -> String:
	var st: Dictionary = p.inventory[idx]
	var d := gs.data.item(str(st.get("id", "")))
	if d == null or d.type != "cosmetic_token" or not CosmeticCatalog.exists(d.cosmetic):
		return "This token does not hold a cosmetic."
	if p.cosmetics.has(d.cosmetic):
		return "You already have this cosmetic. The token can still be sold or traded."
	st["count"] = int(st.get("count", 1)) - 1
	if int(st["count"]) <= 0:
		p.inventory.remove_at(idx)
	p.dirty_inv = true
	unlock(p, d.cosmetic)
	gs.metrics.event("cosmetic_unlock", p, {"cosmetic": d.cosmetic, "how": "token"})
	return ""

## S_COSMETICS: what this character owns and wears (the client has the catalogue itself; lab
## tells it to load the prototypes too, so both sides list the same ids).
func send(p: ServerPlayer) -> void:
	var owned: Array = []
	for d in CosmeticCatalog.all():
		if owns(p, str(d["id"])):
			owned.append(str(d["id"]))
	gs.send(p, {"t": Proto.S_COSMETICS, "owned": owned, "equipped": current(p), "lab": CosmeticCatalog.lab})
