class_name SharedExperienceService
extends RefCounted
## Shared Experience: enabled by the leader, validated continuously.
## States OFF / ENABLED_INACTIVE / ENABLED_ACTIVE. Failing a rule never clears the
## preference: the party becomes INACTIVE (with reasons) and re-activates by itself.
## Rules (PartyConfig): level range (lowest >= ceil(highest*2/3)), distance to leader,
## recent contribution window, members online/alive, leader present.

var gs: GameServer

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func set_enabled(p: ServerPlayer, on: bool) -> void:
	var pt := gs.party.party_of(p)
	if pt == null or pt.leader != PartyService.key(p):
		gs.notice(p, "Only the party leader can change Shared Experience.", "error"); return
	if on and gs.data.party.shared_requires_leader_not_battle_locked and p.is_battle_locked(gs.now_ms):
		gs.notice(p, "You cannot enable Shared Experience while in battle.", "error"); return
	pt.shared_enabled = on
	gs.party.channel_system(pt, "Shared Experience has been %s." % ("enabled" if on else "disabled"))
	update(pt, true)

static func min_level_required(highest: int, num: int, den: int) -> int:
	return int((highest * num + den - 1) / den)   # ceil(highest * num / den)

## Returns list of {name, reason} for members breaking a rule (empty = eligible).
func evaluate(pt: PartyService.Party) -> Array:
	var cfg := gs.data.party
	var reasons: Array = []
	var leader := gs.party.member_player(pt, pt.leader)
	var players: Array = []
	for n in pt.members:
		var mp := gs.party.member_player(pt, n)
		if mp == null or not mp.has_session():
			reasons.append({"name": pt.display.get(n, n), "reason": "offline"})
		else:
			players.append(mp)
	if leader == null:
		return reasons
	var highest := 0
	for mp in players:
		highest = maxi(highest, mp.level)
	var min_lvl := min_level_required(highest, cfg.shared_level_ratio_num, cfg.shared_level_ratio_den)
	for mp in players:
		var why := ""
		if not mp.is_alive():
			why = "dead"
		elif mp.level < min_lvl:
			why = "level"
		elif mp.map_id != leader.map_id or GridUtil.dist(mp.pos, leader.pos) > cfg.shared_max_distance_tiles:
			why = "distance"
		elif gs.now_ms - mp.last_party_contribution_at > cfg.shared_contribution_window_ms:
			why = "inactive"
		if why != "":
			reasons.append({"name": mp.name, "reason": why})
	return reasons

## Recomputes the state; announces transitions in the party channel.
func update(pt: PartyService.Party, force_broadcast := false) -> bool:
	var old := pt.shared_state
	if not pt.shared_enabled:
		pt.shared_state = "OFF"
		pt.shared_reasons = []
	else:
		pt.shared_reasons = evaluate(pt)
		pt.shared_state = "ENABLED_ACTIVE" if pt.shared_reasons.is_empty() else "ENABLED_INACTIVE"
	if old != pt.shared_state or force_broadcast:
		if pt.shared_state == "ENABLED_ACTIVE":
			gs.party.channel_system(pt, "Shared Experience is active.")
		elif pt.shared_state == "ENABLED_INACTIVE":
			var parts: PackedStringArray = []
			for r in pt.shared_reasons:
				parts.append("%s (%s)" % [r["name"], r["reason"]])
			gs.party.channel_system(pt, "Shared Experience is inactive: " + ", ".join(parts))
		gs.party._broadcast_state(pt)
	return pt.shared_state == "ENABLED_ACTIVE"

func is_active(pt: PartyService.Party) -> bool:
	if pt == null or not pt.shared_enabled:
		return false
	return update(pt)

func vocation_bonus(members: Array) -> float:
	var vocs := {}
	for mp in members:
		vocs[mp.vocation_id] = true
	return gs.data.party.vocation_bonus(vocs.size())

## share: this party's share of the monster XP; base_xp: monster base XP (bonus threshold).
func distribute(pt: PartyService.Party, share: float, base_xp: int, monster_id := "") -> void:
	var members: Array = []
	for n in pt.members:
		var mp := gs.party.member_player(pt, n)
		if mp:
			members.append(mp)
	if members.is_empty():
		return
	var bonus := vocation_bonus(members) if base_xp >= gs.data.party.shared_xp_min_monster_xp else 1.0
	var each := share * bonus / members.size()
	for mp in members:
		# Personal multipliers (stamina) only affect the member's own portion.
		gs.experience.gain_xp(mp, int(round(each * gs.stamina.xp_multiplier(mp) * gs.charms.xp_multiplier(mp, monster_id))))
