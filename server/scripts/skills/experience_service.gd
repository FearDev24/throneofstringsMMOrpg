class_name ExperienceService
extends RefCounted
## Level/XP and distribution of monster XP (by damage contribution, or through
## Shared Experience for parties whose shared state is ACTIVE).

var gs: GameServer

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func recalc_vitals(p: ServerPlayer) -> void:
	var v := p.voc
	p.max_hp = v.base_hp + (p.level - 1) * v.hp_per_level
	p.max_mana = v.base_mana + (p.level - 1) * v.mana_per_level
	p.hp = mini(p.hp, p.max_hp)
	p.mana = mini(p.mana, p.max_mana)
	p.dirty_self = true
	gs.world.mark_dirty(p)

## Adds XP (already multiplied by stamina/shared rules). Handles level ups.
func gain_xp(p: ServerPlayer, amount: int) -> void:
	if amount <= 0:
		return
	p.xp = GameData.XP_MAX if amount > GameData.XP_MAX - p.xp else p.xp + amount   # no wrap-around
	p.hunt.xp += amount
	gs.hunt.party_record(p, "xp", amount)
	var leveled := false
	while p.level < GameData.TABLE_MAX_LEVEL and p.xp >= gs.data.xp_for_level(p.level + 1):   # no level cap (D-075)
		p.level += 1
		leveled = true
		p.hp += p.voc.hp_per_level
		p.mana += p.voc.mana_per_level
		recalc_vitals(p)
		gs.system_msg(p, "You advanced from level %d to level %d." % [p.level - 1, p.level])
		gs.fx(p.map_id, "level_up", p.id, p.id, p.level)
		gs.log.info("progress", "%s reached level %d" % [p.name, p.level])
		gs.metrics.event("level", p)
		gs.announce.on_level(p)
	if leveled:
		gs.player_sessions.save_player(p)
	p.dirty_self = true

## Experience a death costs (D-075): death_xp_loss_ratio of the total, at most
## death_xp_max_level_share of the XP of the current level. Below about level 30 the first
## rule is the smaller (as before); above it a death costs at most half a level.
func death_loss(p: ServerPlayer) -> int:
	var c := gs.data.combat
	var by_total := int(p.xp * c.death_xp_loss_ratio)
	var by_level := int(gs.data.xp_to_next(p.level) * c.death_xp_max_level_share)
	return maxi(0, mini(by_total, by_level))

func lose_xp(p: ServerPlayer, amount: int) -> void:
	p.xp = maxi(0, p.xp - amount)
	while p.level > 1 and p.xp < gs.data.xp_for_level(p.level):
		p.level -= 1
	recalc_vitals(p)

func set_level(p: ServerPlayer, level: int) -> void:
	p.level = clampi(level, 1, GameData.TABLE_MAX_LEVEL)
	p.xp = gs.data.xp_for_level(p.level)
	recalc_vitals(p)
	p.hp = p.max_hp
	p.mana = p.max_mana

## Splits a dead monster's XP between contributors. Parties with ACTIVE shared
## experience are treated as a single unit and their share goes through SharedExperienceService.
func distribute_monster_xp(m: ServerMonster) -> void:
	var base := gs.forge.fury_xp(m, m.def.xp)
	base = int(round(base * gs.events.xp_mult(m.map_id)))      # a world event on this map (D-130)
	if base <= 0:
		return
	var total := 0
	var units := {}   # key -> {"party": Party|null, "player": ServerPlayer|null, "damage": int}
	for pid in m.damage_by_player:
		var p := gs.world.get_player(pid)
		if p == null or p.map_id != m.map_id:
			continue
		var dmg := int(m.damage_by_player[pid])
		total += dmg
		var party = gs.party.party_of(p)
		if party != null and gs.shared_xp.is_active(party):
			var key := "party:%d" % party.id
			if not units.has(key):
				units[key] = {"party": party, "player": null, "damage": 0}
			units[key]["damage"] += dmg
		else:
			units["p:%d" % p.id] = {"party": null, "player": p, "damage": dmg}
	if total <= 0:
		return
	var before := {}                       # who took part, and their experience before (D-132 metrics)
	for pid in m.damage_by_player:
		var pp := gs.world.get_player(pid)
		if pp:
			before[pp] = pp.xp
	for u in units.values():
		var share := float(base) * float(u["damage"]) / float(total)
		if u["party"] != null:
			gs.shared_xp.distribute(u["party"], share, base, m.def.id)
		else:
			var p2: ServerPlayer = u["player"]
			gain_xp(p2, int(round(share * gs.stamina.xp_multiplier(p2) * gs.charms.xp_multiplier(p2, m.def.id))))
	for pp in before:
		if is_instance_valid(pp) and pp.map_id == m.map_id:
			gs.metrics.hunt_xp(pp, maxi(0, pp.xp - int(before[pp])))
			gs.events.record_hunt(pp, maxi(0, pp.xp - int(before[pp])), m.map_id)   # the event scoreboard
