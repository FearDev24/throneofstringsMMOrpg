class_name TutorialService
extends RefCounted
## Guided start in Hollowmere (docs/ONBOARDING.md, D-047). The server owns the tutorial:
## every step is checked against the real character (it walked away from where the step
## began, killed a straw dummy, holds or wears the practice item, started a cooldown) or
## against a real intent the server already handles (talking to the guide, opening the
## bestiary). A client can only skip or restart it and mark first-time tips as read, so a
## modified client cannot fake progress. Progress is saved with the character.

var gs: GameServer
var _next_check := 0
## Runtime notes taken when a step begins (never saved): where "move" started, the kill
## count "attack" must beat, the cooldowns "use" must change.
var _snap := {}                    # player id -> {"step", "map", "pos", "kills", "cds"}

const CHECK_MS := 250

func _init(p_gs: GameServer) -> void:
	gs = p_gs

## A character's saved tutorial, cleaned up. A save from before onboarding has none: that
## character already knows the game, so its tutorial is finished and every tip read.
static func normalized(t) -> Dictionary:
	var known := Onboarding.tip_ids()
	if not (t is Dictionary) or t.is_empty():
		return {"step": Onboarding.DONE, "skipped": false, "tips": known.duplicate()}
	var step := str(t.get("step", Onboarding.DONE))
	if step != Onboarding.DONE and not Onboarding.step_ids().has(step):
		step = Onboarding.DONE
	var tips: Array = []
	var src = t.get("tips", [])
	if src is Array:
		for x in src:
			if known.has(str(x)) and not tips.has(str(x)):
				tips.append(str(x))
	return {"step": step, "skipped": bool(t.get("skipped", false)), "tips": tips}

## Tutorial of a brand-new character.
static func new_record() -> Dictionary:
	var ids := Onboarding.step_ids()
	return {"step": str(ids[0]) if not ids.is_empty() else Onboarding.DONE, "skipped": false, "tips": []}

static func step_of(p: ServerPlayer) -> String:
	return str(p.tutorial.get("step", Onboarding.DONE))

func payload(p: ServerPlayer) -> Dictionary:
	var step := step_of(p)
	return {"t": Proto.S_TUTORIAL, "step": step, "index": Onboarding.index_of(step), "count": Onboarding.steps().size(),
		"done": step == Onboarding.DONE, "skipped": bool(p.tutorial.get("skipped", false)),
		"tips": (p.tutorial.get("tips", []) as Array).duplicate()}

func send_state(p: ServerPlayer) -> void:
	gs.send(p, payload(p))

# ---- intents ------------------------------------------------------------------------
func handle(p: ServerPlayer, m: Dictionary) -> void:
	match Proto.get_str(m, "op", 12):
		"skip":
			if step_of(p) == Onboarding.DONE:
				return
			p.tutorial["step"] = Onboarding.DONE
			p.tutorial["skipped"] = true
			_snap.erase(p.id)
			gs.log.info("tutorial", "%s skipped the tutorial" % p.name)
			gs.player_sessions.save_player(p)
			send_state(p)
		"restart":
			p.tutorial["step"] = str(Onboarding.step_ids()[0])
			p.tutorial["skipped"] = false
			_snap.erase(p.id)
			send_state(p)
		"tip":
			var id := Proto.get_str(m, "id", 24)
			var tips: Array = p.tutorial.get("tips", [])
			if not Onboarding.tip_ids().has(id):
				gs.anticheat(p, "unknown tutorial tip '%s'" % id)
				return
			if not tips.has(id):
				tips.append(id)
				p.tutorial["tips"] = tips
				send_state(p)
		_:
			gs.anticheat(p, "unknown tutorial op")

# ---- events from other services --------------------------------------------------------
## NpcService.talk: a conversation with the guide completes "talk".
## Talking to the guide, or straight to the Herald she sends everyone to (D-083): a newcomer
## who walks to the Herald first is not left on "meet the guide".
func on_npc_talk(p: ServerPlayer, npc_def_id: String) -> void:
	var d := Onboarding.data()
	if step_of(p) == "talk" and npc_def_id in [str(d.get("guide_npc", "")), str(d.get("herald_npc", ""))]:
		_advance(p)

## BestiaryService.send: the player opened the bestiary.
func on_bestiary_opened(p: ServerPlayer) -> void:
	if step_of(p) == "bestiary":
		_advance(p)

## LootService: a straw dummy killed by a player who still needs the practice item always
## leaves one, so the "loot" and "equip" steps never depend on a lucky roll.
func add_practice_loot(m: ServerMonster, items: Array) -> void:
	var d := Onboarding.data()
	if m.def.id != str(d.get("practice_monster", "")):
		return
	var item := str(d.get("practice_item", ""))
	for it in items:
		if str(it.get("id", "")) == item:
			return
	for pid in m.damage_by_player:
		var p := gs.world.get_player(pid)
		if p and step_of(p) in ["attack", "loot"] and not _has_item(p, item) and not _stored(p, item):
			items.append({"id": item, "count": 1})
			return

# ---- per-tick checks ------------------------------------------------------------------
func tick() -> void:
	if gs.now_ms < _next_check:
		return
	_next_check = gs.now_ms + CHECK_MS
	for p in gs.world.players.values():
		if p.has_session() and p.is_alive() and step_of(p) != Onboarding.DONE:
			_check(p)
	for id in _snap.keys():
		if gs.world.get_player(id) == null:
			_snap.erase(id)

func _check(p: ServerPlayer) -> void:
	var step := step_of(p)
	var s: Dictionary = _snap.get(p.id, {})
	if str(s.get("step", "")) != step:
		# the step just began (or the character just logged in): note where it starts
		var d := Onboarding.data()
		_snap[p.id] = {"step": step, "map": p.map_id, "pos": p.pos, "cds": p.cooldowns.duplicate(),
			"kills": int(p.bestiary.get(str(d.get("practice_monster", "")), 0))}
		if step in ["loot", "equip", "herald"]:
			_check_now(p, step, _snap[p.id])     # may already be true: no need to wait
		return
	_check_now(p, step, s)

func _check_now(p: ServerPlayer, step: String, s: Dictionary) -> void:
	var d := Onboarding.data()
	var item := str(d.get("practice_item", ""))
	var ok := false
	match step:
		"move":
			ok = p.map_id != str(s["map"]) or GridUtil.dist(p.pos, s["pos"]) >= int(d.get("move_tiles", 3))
		"attack":
			ok = int(p.bestiary.get(str(d.get("practice_monster", "")), 0)) > int(s["kills"])
		"loot":
			ok = _has_item(p, item)
		"equip":
			ok = _wears(p, item)
		"herald":
			# the first story quest handed in to the Herald (D-083)
			ok = gs.quests.state_of(p, str(d.get("story_quest", ""))) == "done"
		"use":
			var before: Dictionary = s["cds"]
			for k in p.cooldowns:
				if int(p.cooldowns[k]) != int(before.get(k, -1)):
					ok = true
	if ok:
		_advance(p)

func _advance(p: ServerPlayer) -> void:
	var ids := Onboarding.step_ids()
	var i := ids.find(step_of(p))
	var next := str(ids[i + 1]) if i >= 0 and i + 1 < ids.size() else Onboarding.DONE
	p.tutorial["step"] = next
	_snap.erase(p.id)
	if next == Onboarding.DONE:
		gs.log.info("tutorial", "%s finished the tutorial" % p.name)
		gs.player_sessions.save_player(p)
	send_state(p)

func _wears(p: ServerPlayer, item: String) -> bool:
	for slot in p.equipment:
		if str(p.equipment[slot].get("id", "")) == item:
			return true
	return false

func _has_item(p: ServerPlayer, item: String) -> bool:
	return _wears(p, item) or gs.inventory.count_item(p, item) > 0

## A cap left in the depot still counts: replaying the tutorial never hands out another.
func _stored(p: ServerPlayer, item: String) -> bool:
	for st in p.storage:
		if str(st.get("id", "")) == item:
			return true
	return false
