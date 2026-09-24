class_name TargetService
extends RefCounted
## Offensive target selection (one at a time) and friendly target (heals).

var gs: GameServer

func _init(p_gs: GameServer) -> void:
	gs = p_gs

## Returns "" when `t` is a valid offensive target for `p`, otherwise a reason code.
func validate(p: ServerPlayer, t: Creature) -> String:
	if t == null:
		return "not_found"
	if not t.is_monster():
		if not (t.is_player() and gs.data.combat.pvp_enabled):
			return "invalid"
	if not t.is_alive():
		return "dead"
	if t.map_id != p.map_id:
		return "far"
	if GridUtil.dist(p.pos, t.pos) > gs.data.combat.max_target_distance:
		return "far"
	var m := gs.world.get_map(p.map_id)
	if m.is_pz(p.pos) or m.is_pz(t.pos):
		return "pz"
	return ""

func set_target(p: ServerPlayer, target_id: int) -> void:
	if target_id == 0:
		clear(p, "")
		return
	var t := gs.world.get_creature(target_id)
	var reason := validate(p, t)
	if reason != "":
		gs.send(p, {"t": Proto.S_TARGET, "id": 0, "reason": reason})
		if reason == "invalid" or reason == "not_found":
			gs.anticheat(p, "invalid target %d (%s)" % [target_id, reason])
		return
	gs.training.cancel(p, "attack")
	if p.target_id != target_id:
		p.path.clear()
	p.target_id = target_id
	gs.send(p, {"t": Proto.S_TARGET, "id": target_id})

func clear(p: ServerPlayer, reason: String) -> void:
	if p.target_id == 0:
		return
	p.target_id = 0
	p.path.clear()
	gs.send(p, {"t": Proto.S_TARGET, "id": 0, "reason": reason})

func set_friendly_target(p: ServerPlayer, target_id: int) -> void:
	if target_id == 0:
		p.friendly_target_id = 0
		return
	var t := gs.world.get_player(target_id)
	if t == null or t.map_id != p.map_id:
		gs.notice(p, "Invalid friendly target.", "error")
		return
	p.friendly_target_id = target_id
	gs.notice(p, "Friendly target: %s" % t.name)

## Called when a monster dies/despawns: everyone targeting it loses the target.
func on_creature_gone(c: Creature, reason: String) -> void:
	var m := gs.world.get_map(c.map_id)
	if m == null:
		return
	for p in m.players.values():
		if p.target_id == c.id:
			clear(p, reason)
