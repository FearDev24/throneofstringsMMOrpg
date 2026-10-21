class_name PetService
extends RefCounted
## Pets (D-094): one pet follows the character, in its own slot ("pets" owned, "pet" following,
## net field "pet"), apart from the outfit and the cosmetic effect. Purely visual. The server
## checks every choice and never trusts the id the client sends.
##
## How a pet is unlocked:
##   - a battle-pass pet: using its token item (the token is consumed; the pet is then bound)
##   - a bestiary miniature: completing that creature's bestiary (BestiaryService)
## Pets themselves are never traded; only unused battle-pass tokens are.

const CHANGE_GAP_MS := 400

var gs: GameServer

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func owns(p: ServerPlayer, id: String) -> bool:
	return PetCatalog.exists(id) and p.pets.has(id)

func current(p: ServerPlayer) -> String:
	var id := p.pet
	if id == "" or not PetCatalog.valid_id(id) or not owns(p, id):
		return ""
	return id

## At login: the pet made valid, and miniatures for every bestiary already completed (a save
## from before pets existed gets the ones it has earned).
func on_login(p: ServerPlayer) -> void:
	for mid in p.bestiary:
		var m = gs.data.monsters.get(str(mid))
		if m != null and BestiaryService.stage_for(int(p.bestiary[mid]), BestiaryService.class_of(m)["stages"]) >= 3:
			var id := PetCatalog.miniature_of(m.id)
			if PetCatalog.exists(id) and not p.pets.has(id):
				p.pets[id] = int(Time.get_unix_time_from_system())
	p.pet = current(p)

## C_PET_SET {id}: "" sends the pet away.
func set_pet(p: ServerPlayer, msg: Dictionary) -> void:
	var raw = msg.get("id", "")
	if not (raw is String) or (raw != "" and not PetCatalog.valid_id(raw)):
		gs.anticheat(p, "pet id malformed")
		return
	var id: String = raw
	if gs.now_ms < p.pet_change_at:
		gs.notice(p, "Wait a moment before changing again.", "error")
		send(p)
		return
	if id != "" and not owns(p, id):
		gs.notice(p, "You have not unlocked that pet yet.", "error")
		send(p)
		return
	p.pet_change_at = gs.now_ms + CHANGE_GAP_MS
	if id != p.pet:
		p.pet = id
		gs.world.mark_dirty(p)                 # everyone around sees it (net field "pet")
		gs.player_sessions.save_player(p)
	send(p)

## Unlocks a pet for the character. Returns false when it is unknown or already owned.
func unlock(p: ServerPlayer, id: String, how: String, announce := true) -> bool:
	if not PetCatalog.exists(id) or p.pets.has(id):
		return false
	p.pets[id] = int(Time.get_unix_time_from_system())
	if announce:
		gs.notice(p, "New pet: %s! Open Menu > Pets to call it." % str(PetCatalog.get_def(id).get("name", id)), "good")
	gs.metrics.event("pet_unlock", p, {"pet": id, "how": how})
	gs.player_sessions.save_player(p)
	send(p)
	return true

## Using a pet token (inventory): unlocks its pet and consumes the token. Returns "" or why not.
func use_token(p: ServerPlayer, idx: int) -> String:
	var st: Dictionary = p.inventory[idx]
	var d := gs.data.item(str(st.get("id", "")))
	if d == null or d.type != "pet_token" or not PetCatalog.exists(d.pet):
		return "This token does not hold a pet."
	if p.pets.has(d.pet):
		return "You already have this pet. The token can still be sold or traded."
	st["count"] = int(st.get("count", 1)) - 1
	if int(st["count"]) <= 0:
		p.inventory.remove_at(idx)
	p.dirty_inv = true
	unlock(p, d.pet, "token")
	return ""

## BestiaryService: a creature's bestiary was completed.
func on_bestiary_complete(p: ServerPlayer, m: Defs.MonsterDefinition) -> void:
	unlock(p, PetCatalog.miniature_of(m.id), "bestiary")

## S_PETS: what this character owns and which one follows it (the client has the catalogue).
func send(p: ServerPlayer) -> void:
	var owned: Array = []
	for d in PetCatalog.all():
		if p.pets.has(str(d["id"])):
			owned.append(str(d["id"]))
	gs.send(p, {"t": Proto.S_PETS, "owned": owned, "equipped": current(p)})
