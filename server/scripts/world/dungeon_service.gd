class_name DungeonService
extends RefCounted
## Dungeon objects and their lasting per-character progress (D-084, docs/DUNGEONS.md).
## Everything is data in the map's `objects` (type, pos and the keys below) and is checked
## here; the client only says "use this object". Progress lives in ServerPlayer.flags
## (saved with the character), so groups never block each other: the dungeon is public,
## but every puzzle state belongs to the character who earned it.
##
##   sign      {title, text}                      read (books, tablets, banners)
##   altar     {flag, needs: [{id, count}], share} offer the items: all taken at once, or none
##   mechanism {puzzle, step, steps, name}        press in order; a wrong one starts it over
##   seal      {flag, requires, a, b}             first pass with the requirements sets `flag`
##   gate      {requires | requires_any, a, b}    a door: walks the player to its other side
##   portal    {requires | requires_any, to_map, to_pos}
##
## Requirements: "flag:<id>", "quest:<id>" (handed in), "boss:<id>" (Bosstiary kill).
## `share` (tiles): party members that close, alive and on the map, earn the same flag when an
## altar is lit or a sequence finished (they took part); nobody else does.

var gs: GameServer
const READ_RANGE := 2

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func use(p: ServerPlayer, obj_id: int) -> void:
	var o := gs.world.get_object(obj_id)
	if o == null or o.map_id != p.map_id or not p.is_alive():
		return
	var reach := READ_RANGE if o.type == "sign" else gs.data.combat.object_interact_range
	if GridUtil.dist(o.pos, p.pos) > reach:
		gs.notice(p, "You are too far away.", "error"); return
	match o.type:
		"sign": _read(p, o)
		"altar": _altar(p, o)
		"mechanism": _mechanism(p, o)
		"seal": _seal(p, o)
		"gate": _gate(p, o)
		"portal": _portal(p, o)

# ---- requirements ---------------------------------------------------------------------
func meets(p: ServerPlayer, cond: String) -> bool:
	var kind := cond.get_slice(":", 0)
	var arg := cond.substr(kind.length() + 1)
	match kind:
		"flag": return p.flags.has(arg)
		"quest": return gs.quests.state_of(p, arg) == "done"
		"boss": return int(p.bosstiary.get(arg, {}).get("kills", 0)) > 0
	return false

## All of `requires` and, when given, at least one of `requires_any`.
func allowed(p: ServerPlayer, o: WorldEntities.WorldObject) -> bool:
	for c in o.props.get("requires", []):
		if not meets(p, str(c)):
			return false
	var any: Array = o.props.get("requires_any", [])
	if any.is_empty():
		return true
	for c in any:
		if meets(p, str(c)):
			return true
	return false

func grant(p: ServerPlayer, flag: String) -> bool:
	if flag == "" or p.flags.has(flag):
		return false
	p.flags[flag] = gs.unix_time()
	gs.log.info("dungeon", "%s earned %s" % [p.name, flag])
	gs.quests.send_log(p)               # quest objectives of type "flag" show it at once
	gs.player_sessions.save_player(p)
	return true

## The flag for `p`, and for the party members who took part (close by, alive, same map).
func _grant_shared(p: ServerPlayer, flag: String, at: Vector2i, share: int, msg: String) -> void:
	grant(p, flag)
	if share <= 0 or p.party_id == 0:
		return
	for q in gs.world.get_map(p.map_id).players.values():
		if q != p and q.is_alive() and gs.party.same_party(p, q) and GridUtil.dist(q.pos, at) <= share and grant(q, flag):
			gs.notice(q, msg, "info")
			send_state(q)

# ---- objects ---------------------------------------------------------------------------
func _read(p: ServerPlayer, o: WorldEntities.WorldObject) -> void:
	gs.send(p, {"t": Proto.S_READ, "title": str(o.props.get("title", o.props.get("name", "Inscription"))),
		"text": str(o.props.get("text", ""))})

func _altar(p: ServerPlayer, o: WorldEntities.WorldObject) -> void:
	var flag := str(o.props.get("flag", ""))
	if p.flags.has(flag):
		gs.notice(p, str(o.props.get("lit_text", "The altar already burns for you.")), "info"); return
	if not allowed(p, o):
		gs.notice(p, str(o.props.get("denied", "Nothing happens.")), "error"); return
	var needs: Array = o.props.get("needs", [])
	var missing: Array = []
	for n in needs:
		var have := gs.inventory.count_item(p, str(n["id"]))
		if have < int(n.get("count", 1)):
			missing.append("%d %s" % [int(n.get("count", 1)) - have, gs.data.item(str(n["id"])).name])
	if not missing.is_empty():
		gs.notice(p, "The altar wants more: %s." % ", ".join(missing), "error"); return
	# all or nothing: counted above, removed here in the same server step (no partial loss)
	for n in needs:
		gs.inventory.remove_item(p, str(n["id"]), int(n.get("count", 1)))
	p.dirty_inv = true
	var msg := str(o.props.get("done_text", "The altar flares up."))
	gs.fx(p.map_id, "altar", p.id, o.id)
	_grant_shared(p, flag, o.pos, int(o.props.get("share", 0)), msg)
	gs.notice(p, msg, "info")
	send_state(p)

func _mechanism(p: ServerPlayer, o: WorldEntities.WorldObject) -> void:
	var puzzle := str(o.props.get("puzzle", ""))
	var steps := int(o.props.get("steps", 1))
	var step := int(o.props.get("step", 1))
	if p.flags.has(puzzle):
		gs.notice(p, str(o.props.get("solved_text", "It has already answered you.")), "info"); return
	var key := puzzle + ".step"
	var at := int(p.flags.get(key, 0))
	gs.fx(p.map_id, "mechanism", p.id, o.id, 0, {"ok": step == at + 1})
	if step != at + 1:
		# a wrong one starts the sequence over (never a lasting penalty)
		p.flags.erase(key)
		gs.notice(p, str(o.props.get("wrong_text", "It grinds and falls silent. The sequence must start again.")), "error")
		send_state(p)
		return
	if step < steps:
		p.flags[key] = step
		gs.notice(p, "%s (%d/%d)" % [str(o.props.get("ok_text", "It answers.")), step, steps], "info")
		send_state(p)
		return
	p.flags.erase(key)
	var msg := str(o.props.get("done_text", "The sequence is complete."))
	_grant_shared(p, puzzle, o.pos, int(o.props.get("share", 0)), msg)
	gs.notice(p, msg, "info")
	send_state(p)

## A sealed door: the first time a player brings everything it asks for, the seal opens for
## that character for good (`flag`); then it lets them through like a gate.
func _seal(p: ServerPlayer, o: WorldEntities.WorldObject) -> void:
	var flag := str(o.props.get("flag", ""))
	if not p.flags.has(flag):
		var missing: Array = []
		for c in o.props.get("requires", []):
			if not meets(p, str(c)):
				missing.append(str(o.props.get("labels", {}).get(str(c), c)))
		if not missing.is_empty():
			gs.notice(p, "%s Still dark: %s." % [str(o.props.get("denied", "The seal does not move.")), ", ".join(missing)], "error")
			send_state(p)
			return
		grant(p, flag)
		gs.fx(p.map_id, "altar", p.id, o.id)
		gs.notice(p, str(o.props.get("done_text", "The seal breaks.")), "info")
		send_state(p)
	_pass(p, o)

func _gate(p: ServerPlayer, o: WorldEntities.WorldObject) -> void:
	if not allowed(p, o):
		gs.notice(p, str(o.props.get("denied", "It is locked.")), "error"); return
	_pass(p, o)

## Through a door: from its `a` side to its `b` side or back (whichever is farther from the
## player), onto a free tile next to that side.
func _pass(p: ServerPlayer, o: WorldEntities.WorldObject) -> void:
	var a := GridUtil.arr_to_v2i(o.props.get("a", [o.pos.x, o.pos.y + 1]))
	var b := GridUtil.arr_to_v2i(o.props.get("b", [o.pos.x, o.pos.y - 1]))
	var to := b if GridUtil.dist(p.pos, a) <= GridUtil.dist(p.pos, b) else a
	var m := gs.world.get_map(p.map_id)
	var dest := m.find_free_tile_near(to, 1, false, null, p)
	if dest.x < 0:
		gs.notice(p, "Something blocks the other side.", "error"); return
	gs.world.move_player_to(p, dest)
	gs.fx(p.map_id, "door", p.id, o.id)

func _portal(p: ServerPlayer, o: WorldEntities.WorldObject) -> void:
	if not allowed(p, o):
		gs.notice(p, str(o.props.get("denied", "The portal does not answer you.")), "error"); return
	if p.is_battle_locked(gs.now_ms) and bool(o.props.get("no_battle", true)):
		gs.notice(p, "You cannot use it in the heat of a fight.", "error"); return
	gs.fx(p.map_id, "portal", p.id, o.id)
	gs.world.change_map(p, str(o.props["to_map"]), GridUtil.arr_to_v2i(o.props["to_pos"]))

# ---- what the player sees ----------------------------------------------------------------
## Objects of this map that are "lit" for this character: altars and seals it opened, the
## mechanisms of its running sequence (or of a solved one), doors and portals open to it.
## The client draws a glow on them (S_DUNGEON); nothing else depends on it.
func lit_objects(p: ServerPlayer) -> Array:
	var out: Array = []
	var m := gs.world.get_map(p.map_id)
	if m == null:
		return out
	for o in m.objects.values():
		var lit := false
		match o.type:
			"altar", "seal": lit = p.flags.has(str(o.props.get("flag", "")))
			"mechanism":
				var pz := str(o.props.get("puzzle", ""))
				lit = p.flags.has(pz) or int(o.props.get("step", 1)) <= int(p.flags.get(pz + ".step", 0))
			"gate", "portal": lit = allowed(p, o)
		if lit:
			out.append(o.id)
	return out

func has_objects(map_id: String) -> bool:
	var m := gs.world.get_map(map_id)
	if m == null:
		return false
	for o in m.objects.values():
		if o.type in ["altar", "seal", "mechanism", "gate", "portal"]:
			return true
	return false

func send_state(p: ServerPlayer) -> void:
	if has_objects(p.map_id):
		gs.send(p, {"t": Proto.S_DUNGEON, "map": p.map_id, "lit": lit_objects(p)})

## Characters from before D-084 who already beat a boss keep what that victory now opens
## (bosses.json `victory_flag`): granted once, at login, from their Bosstiary.
func migrate(p: ServerPlayer) -> void:
	if p.flags.has("migrated.d084"):
		return
	for b in gs.data.bosses_cfg.get("bosses", []):
		var f := str(b.get("victory_flag", ""))
		if f != "" and int(p.bosstiary.get(str(b["id"]), {}).get("kills", 0)) > 0 and not p.flags.has(f):
			p.flags[f] = gs.unix_time()
			gs.log.info("dungeon", "%s: %s recognised from an earlier victory" % [p.name, f])
	p.flags["migrated.d084"] = gs.unix_time()
