class_name CombatService
extends RefCounted
## Target-based combat: auto-attack rounds, Stand/Chase support, damage application,
## healing, regeneration, battle lock, deaths. All results decided here.
##   AttackIntent -> validation -> CombatFormula -> DamageEvent (fx) -> replication

var gs: GameServer

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func set_fight_mode(p: ServerPlayer, mode: String) -> void:
	if mode != "stand" and mode != "chase":
		gs.anticheat(p, "invalid fight mode")
		return
	p.fight_mode = mode
	if mode == "stand":
		p.path.clear()
	p.dirty_self = true

func weapon_def(p: ServerPlayer) -> Defs.ItemDefinition:
	var d := p.equipped_def("weapon", gs.data)
	return d if d != null and d.weapon != null else null

func attack_range(p: ServerPlayer) -> int:
	var w := weapon_def(p)
	return w.weapon.range_tiles if w else 1

func player_step_ms(p: ServerPlayer) -> int:
	var haste := maxf(-0.5, stat_bonus(p, "speed") + p.buff_amount("slow", gs.now_ms))   # "slow": a boss's charge (D-087)
	var gm_speed := float(p.gm.get("speed", 1.0)) if p.is_admin else 1.0
	return maxi(40, int(gs.data.combat.player_step_ms / (1.0 + haste) / maxf(0.25, gm_speed)))

## Timed buffs plus the bonuses of the worn item sets (D-044). Both come from server
## state only: the equipment the server itself validated.
func stat_bonus(p: ServerPlayer, stat: String) -> float:
	return p.buff_amount(stat, gs.now_ms) + ItemSets.bonus(p.equipment, gs.data, stat)

## Skill level including party/support buffs (Rally, Shield Wall, Arcane Chorus).
func effective_skill(p: ServerPlayer, skill_id: String) -> int:
	var lvl := p.skill_level(skill_id)
	match skill_id:
		"sword", "axe", "club", "distance": lvl += int(stat_bonus(p, "melee_skill"))
		"shielding": lvl += int(stat_bonus(p, "shielding_skill"))
		"magic": lvl += int(stat_bonus(p, "magic_skill"))
	return lvl

## Turns the creature toward a tile (used when attacking/casting at a target).
func face(c: Creature, to: Vector2i) -> void:
	var d := to - c.pos
	if d == Vector2i.ZERO:
		return
	var look := Vector2i(signi(d.x), 0) if absi(d.x) >= absi(d.y) else Vector2i(0, signi(d.y))
	if c is ServerPlayer and c.look_dir != look:
		c.look_dir = look
		c.dirty_self = true
	if d.x != 0 and c.facing_left != (d.x < 0):
		c.facing_left = d.x < 0
		gs.world.mark_dirty(c)

func total_armor(p: ServerPlayer) -> int:
	var a := 0
	for slot in p.equipment:
		var d := p.equipped_def(slot, gs.data)
		if d and d.armor:
			a += d.armor.armor
	return a + int(stat_bonus(p, "armor"))

func shield_defense(p: ServerPlayer) -> int:
	var d := p.equipped_def("shield", gs.data)
	return d.armor.defense if d and d.armor else 0

func mark_battle(p: ServerPlayer) -> void:
	var was := p.is_battle_locked(gs.now_ms)
	p.battle_lock_until = gs.now_ms + gs.data.combat.battle_lock_ms
	if not was:
		p.dirty_self = true
		gs.world.mark_dirty(p)              # others see "bt" (spirit manifestations pause, D-092)

# ---- tick -------------------------------------------------------------------------
func tick() -> void:
	var now := gs.now_ms
	for p in gs.world.players.values():
		_conditions(p, now)
		if not p.is_alive():
			continue
		if now >= p.next_regen_at:
			p.next_regen_at = now + gs.data.combat.regen_interval_ms
			_regen(p)
		if not p.hots.is_empty():
			_tick_hots(p)
		if not p.poison.is_empty():
			_tick_poison(p)
		gs.forge.tick_player(p)             # Quicken (helmet tier)
		if p.target_id != 0:
			_auto_attack(p)
		if p.battle_lock_until > 0 and now >= p.battle_lock_until:
			p.battle_lock_until = 0
			p.dirty_self = true
			gs.world.mark_dirty(p)

## What others see on a character's body (D-131): 1 poisoned, 2 slowed (a boss's charge, the
## roots of the swamp); the state is sent again only when it changes.
func _conditions(p: ServerPlayer, now: int) -> void:
	var c := 0
	if p.is_alive():
		if not p.poison.is_empty():
			c |= 1
		if p.buff_amount("slow", now) < 0.0:
			c |= 2
	if c != p.cond:
		p.cond = c
		gs.world.mark_dirty(p)

func _tick_hots(p: ServerPlayer) -> void:
	var now := gs.now_ms
	for h in p.hots.duplicate():
		if now >= int(h["until"]):
			p.hots.erase(h)
			continue
		if now >= int(h["next_at"]):
			h["next_at"] = int(h["next_at"]) + int(h["interval"])
			heal(p, p, gs.rng.randi_range(int(h["min"]), int(h["max"])))

## Poison on a player (D-089): the classic decreasing list (`start` down to 1, summing to
## `total`), one tick every `interval` ms, earth damage that armour does not stop. It never
## stacks: a new poison only replaces the running one if it has more left to deal, so packs of
## venomous creatures cannot pile it up.
func poison_player(p: ServerPlayer, src: Creature, start: int, total: int, interval := 3000) -> void:
	if not p.is_alive() or p.gm_on("god") or start <= 0 or total <= 0:
		return
	var left := 0
	for t in p.poison.get("ticks", []):
		left += int(t)
	if left >= total:
		return
	p.poison = {"ticks": SpellService.poison_list(start, total), "interval": interval,
		"next_at": gs.now_ms + interval, "src": src.id if src else 0}
	p.dirty_self = true
	gs.fx(p.map_id, "poisoned", src.id if src else 0, p.id)

func cure_poison(p: ServerPlayer) -> void:
	if not p.poison.is_empty():
		p.poison = {}
		p.dirty_self = true

func _tick_poison(p: ServerPlayer) -> void:
	if gs.now_ms < int(p.poison["next_at"]):
		return
	var ticks: Array = p.poison["ticks"]
	if ticks.is_empty():
		cure_poison(p)
		return
	p.poison["next_at"] = gs.now_ms + int(p.poison["interval"])
	var dmg := int(ticks.pop_front())
	var src := gs.world.get_creature(int(p.poison["src"]))
	damage_player(p, dmg, src, "earth", false)
	if ticks.is_empty() and p.is_alive():
		cure_poison(p)

func _regen(p: ServerPlayer) -> void:
	var hp0 := p.hp
	var mp0 := p.mana
	if p.gm_on("god"):                 # GM: HP and mana never run out
		p.hp = p.max_hp
		p.mana = p.max_mana
	p.hp = mini(p.max_hp, p.hp + p.voc.hp_regen + int(stat_bonus(p, "hp_regen")))
	p.mana = mini(p.max_mana, p.mana + p.voc.mana_regen + int(stat_bonus(p, "mana_regen")))
	if hp0 != p.hp or mp0 != p.mana:
		p.dirty_self = true
		if hp0 != p.hp:
			gs.world.mark_dirty(p)

func _auto_attack(p: ServerPlayer) -> void:
	var t := gs.world.get_creature(p.target_id)
	var reason := gs.targets.validate(p, t)
	if reason != "":
		gs.targets.clear(p, reason)
		return
	if gs.now_ms < p.next_attack_at:
		return
	var rng_tiles := attack_range(p)
	if GridUtil.dist(p.pos, t.pos) > rng_tiles:
		return  # out of range: the round pauses (Stand) or chase walks (WorldService)
	var m := gs.world.get_map(p.map_id)
	if rng_tiles > 1 and not m.has_los(p.pos, t.pos):
		return
	if p.attack_block_target != p.target_id:
		p.attack_block = ""                  # a new target: a stall is worth saying again
		p.attack_block_target = p.target_id
	if basic_attack(p, t):
		p.next_attack_at = gs.now_ms + gs.data.combat.basic_attack_interval_ms
		p.attack_block = ""
	else:
		p.next_attack_at = gs.now_ms + 1000

## The auto-attack keeps trying every second while ammo or mana is missing; the player hears
## about it once, when the stall starts (and again for a new target).
func _stalled(p: ServerPlayer, why: String, text: String) -> void:
	if p.attack_block == why:
		return
	p.attack_block = why
	gs.notice(p, text, "error")

## One auto-attack round (target already validated in range). Returns true when executed.
func basic_attack(p: ServerPlayer, t: Creature) -> bool:
	var c := gs.data.combat
	var w := weapon_def(p)
	var category := w.weapon.category if w else "club"
	var attack := w.weapon.attack if w else 4
	var element := "physical"
	var res := {}
	var mdef: Defs.MonsterDefinition = t.def if t is ServerMonster else null
	match category:
		"distance":
			var ammo_st = p.equipment.get("ammo")
			var ammo_def: Defs.ItemDefinition = gs.data.item(str(ammo_st["id"])) if ammo_st else null
			if ammo_def == null or str(ammo_def.ammo.get("type", "")) != w.weapon.ammo_type:
				_stalled(p, "ammo", "You have no ammunition.")
				return false
			gs.inventory.consume_ammo(p)
			var dskill := effective_skill(p, "distance")
			gs.skills.add_tries(p, "distance", c.weapon_tries_per_attack)
			gs.fx(p.map_id, "shot", p.id, t.id, 0, {"el": "physical"})
			if gs.rng.randi_range(1, 100) > CombatFormula.distance_hit_chance(dskill, w.weapon.hit_chance_bonus, c):
				_after_attack(p, t)
				gs.fx(p.map_id, "miss", p.id, t.id)
				_damage_creature(p, t, 0, element, false)
				return true
			var raw := CombatFormula.roll_damage(gs.rng, CombatFormula.melee_max(dskill, attack + int(ammo_def.ammo.get("attack", 0)), p.level, c), c)
			raw = int(raw * (1.0 + stat_bonus(p, "distance_damage_pct")))
			res = CombatFormula.vs_monster(gs.rng, mdef, raw, element, true, c) if mdef else {"damage": raw, "blocked": false}
		"wand":
			var cost := w.weapon.mana_cost
			if p.mana < cost:
				_stalled(p, "mana", "You do not have enough mana.")
				return false
			p.mana -= cost
			p.dirty_self = true
			gs.skills.add_mana_spent(p, cost)
			element = w.weapon.element
			gs.fx(p.map_id, "shot", p.id, t.id, 0, {"el": element})
			var raw2 := gs.rng.randi_range(int(w.weapon.damage[0]), int(w.weapon.damage[1]))
			res = CombatFormula.vs_monster(gs.rng, mdef, raw2, element, false, c) if mdef else {"damage": raw2, "blocked": false}
		_:
			var skill := effective_skill(p, category)
			gs.skills.add_tries(p, category, c.weapon_tries_per_attack)
			var raw3 := CombatFormula.roll_damage(gs.rng, CombatFormula.melee_max(skill, attack, p.level, c), c)
			raw3 = int(raw3 * (1.0 + stat_bonus(p, "weapon_damage_pct")))
			res = CombatFormula.vs_monster(gs.rng, mdef, raw3, element, true, c) if mdef else {"damage": raw3, "blocked": false}
	_after_attack(p, t)
	if res.get("blocked", false):
		gs.fx(p.map_id, "block", p.id, t.id)
	_damage_creature(p, t, int(res["damage"]), element, false)
	return true

func _after_attack(p: ServerPlayer, t: Creature) -> void:
	face(p, t.pos)
	mark_battle(p)
	p.last_party_contribution_at = gs.now_ms

func _damage_creature(att: ServerPlayer, t: Creature, amount: int, element: String, from_spell: bool) -> void:
	if t is ServerMonster:
		damage_monster(att, t, amount, element, from_spell)
	elif t is ServerPlayer:
		damage_player(t, amount, att, element, false)

# ---- damage application -----------------------------------------------------------
func damage_monster(att: ServerPlayer, m: ServerMonster, amount: int, element := "physical", _from_spell := false) -> void:
	if not m.is_alive():
		return
	mark_battle(att)
	att.last_party_contribution_at = gs.now_ms
	amount = clampi(gs.forge.outgoing(att, m, amount), 0, m.hp)    # Rend / Ascend (item tiers)
	m.damage_by_player[att.id] = int(m.damage_by_player.get(att.id, 0)) + amount
	m.last_damage_at[att.id] = gs.now_ms
	if amount > 0:
		gs.bosses.note_fight(att, null, m.map_id)      # boss room participation (D-084)
	gs.monster_ai.on_attacked(m, att)
	if amount <= 0:
		return
	if m.no_path:
		m.ignore_field_damage = true
	m.hp -= amount
	att.hunt.damage_dealt += amount
	att.hunt.add_damage(gs.now_ms, amount)
	gs.hunt.party_record(att, "damage_dealt", amount)
	gs.world.mark_dirty(m)
	gs.fx(m.map_id, "hit", att.id, m.id, amount, {"el": element})
	if m.hp <= 0:
		_monster_killed(m, att)
	gs.charms.after_player_hit(att, m, amount)   # leech, sigil (D-045)

func damage_player(p: ServerPlayer, amount: int, src: Creature, element := "physical", _melee := true) -> void:
	if not p.is_alive():
		return
	if p.gm_on("god"):                 # GM: never takes damage
		gs.fx(p.map_id, "block", src.id if src else 0, p.id)
		return
	mark_battle(p)
	gs.training.cancel(p, "attacked")
	amount = gs.forge.fury_damage(src, amount)   # furious creatures hit harder
	if gs.charms.try_dodge(p, src, amount):      # Fleetfoot (D-045)
		return
	amount = gs.forge.incoming(p, src, amount)   # Sidestep / Ascend (item tiers)
	if amount < 0:
		return
	# Protective / risky buffs change incoming damage (Iron Bastion -35%).
	var taken_pct := p.buff_amount("damage_taken_pct", gs.now_ms)
	if taken_pct != 0.0 and amount > 0:
		amount = maxi(0, int(round(amount * (1.0 + taken_pct))))
	# Mana Ward: damage is paid with mana first.
	if amount > 0 and p.buff_amount("mana_shield", gs.now_ms) > 0.0 and p.mana > 0:
		var absorbed := mini(amount, p.mana)
		p.mana -= absorbed
		amount -= absorbed
		p.dirty_self = true
		gs.fx(p.map_id, "mana_hit", src.id if src else 0, p.id, absorbed)
		if amount <= 0:
			return
	if amount <= 0:
		gs.fx(p.map_id, "block", src.id if src else 0, p.id)
		return
	amount = mini(amount, p.hp)
	p.hp -= amount
	p.hunt.damage_taken += amount
	gs.hunt.party_record(p, "damage_taken", amount)
	p.dirty_self = true
	gs.world.mark_dirty(p)
	gs.fx(p.map_id, "hit", src.id if src else 0, p.id, amount, {"el": element})
	if p.hp <= 0:
		_player_died(p, src)
		return
	gs.charms.after_player_hurt(p, src, amount, element)   # mirror, last breath (D-045)

func heal(healer: ServerPlayer, target: ServerPlayer, amount: int) -> int:
	if not target.is_alive():
		return 0
	var real := clampi(amount, 0, target.max_hp - target.hp)
	target.hp += real
	target.dirty_self = true
	gs.world.mark_dirty(target)
	healer.hunt.healing += real
	healer.hunt.add_healing(gs.now_ms, real)
	gs.hunt.party_record(healer, "healing", real)
	gs.fx(target.map_id, "heal", healer.id, target.id, real)
	# Healing an involved party member counts as participation for Shared Experience.
	if healer != target and gs.party.same_party(healer, target) and target.is_battle_locked(gs.now_ms):
		healer.last_party_contribution_at = gs.now_ms
		if real > 0:
			healer.last_support_at = gs.now_ms
	if healer != target and real > 0:
		gs.bosses.note_fight(healer, target, "", real)  # healing the group in a boss room (D-084; amount: D-094)
	return real

## Who gets a kill for quests, tasks, the bestiary and the hunt log: everyone who hit it, plus
## party members who kept them alive (Codex review 2026-10-23, item 5). A supporter is alive, on
## the same map, within SUPPORT_RANGE of the creature and healed a party member in the last
## SUPPORT_WINDOW_MS; being in the party is not enough. Each player once.
const SUPPORT_RANGE := 10
const SUPPORT_WINDOW_MS := 15000

func kill_credit(m: ServerMonster) -> Array:
	var out: Array = []
	var attackers: Array = []
	for pid in m.damage_by_player:
		var p := gs.world.get_player(pid)
		if p != null:
			out.append(p)
			attackers.append(p)
	var rm := gs.world.get_map(m.map_id)
	if rm == null or attackers.is_empty():
		return out
	for pl in rm.players.values():
		if out.has(pl) or not pl.is_alive():
			continue
		if gs.now_ms - pl.last_support_at > SUPPORT_WINDOW_MS or GridUtil.dist(pl.pos, m.pos) > SUPPORT_RANGE:
			continue
		for a in attackers:
			if gs.party.same_party(pl, a):
				out.append(pl)
				break
	return out

# ---- deaths -----------------------------------------------------------------------
func _monster_killed(m: ServerMonster, killer: ServerPlayer) -> void:
	m.dead = true
	m.hp = 0
	m.state = ServerMonster.State.DEAD
	gs.fx(m.map_id, "death", killer.id if killer else 0, m.id)
	gs.boss_mech.on_death(m)                   # a boss: its wind-up is cancelled, its reinforcements leave
	gs.monster_ai.release_brood(m)            # a brood keeper's spawnlings go with it (D-089)
	if m.summoned_by != 0:
		# a boss's reinforcement (D-087) or a brood keeper's spawnling (D-089): no experience,
		# loot, bestiary, task or quest progress
		gs.world.remove_creature(m)
		gs.targets.on_creature_gone(m, "dead")
		return
	gs.experience.distribute_monster_xp(m)
	for p in kill_credit(m):
		p.hunt.kills[m.def.name] = int(p.hunt.kills.get(m.def.name, 0)) + 1
		gs.hunt.party_record(p, "kill", 1, m.def.name)
		gs.quests.on_kill(p, m.def.id)
		gs.bestiary.on_kill(p, m.def)
		gs.forge.on_kill(p, m)                     # soul threads
		gs.hunting.on_kill(p, m)                   # hunting tasks (elite ones count furious kills)
		gs.weekly.on_kill(p, m.def.id)             # weekly board
		if m.def.is_boss:
			gs.metrics.event("boss_kill", p, {"boss": m.def.id, "group": m.damage_by_player.size()})
	gs.bosses.on_kill(m)                       # Bosstiary (before the corpse: the loot bonus counts this kill)
	gs.loot.create_corpse(m)
	gs.spawns.on_monster_died(m)
	gs.world.remove_creature(m)
	gs.targets.on_creature_gone(m, "dead")
	if m.def.is_boss:
		gs.log.info("combat", "boss %s killed by %s" % [m.def.name, killer.name if killer else "?"])

func _player_died(p: ServerPlayer, killer: Creature) -> void:
	var c := gs.data.combat
	p.deaths += 1
	p.hunt.deaths += 1
	gs.hunt.party_record(p, "death", 1)
	var loss := gs.experience.death_loss(p)       # D-075
	gs.experience.lose_xp(p, loss)
	gs.fx(p.map_id, "death", killer.id if killer else 0, p.id)
	gs.log.info("combat", "%s died (killer %s, xp lost %d)" % [p.name, killer.name if killer else "?", loss])
	p.hp = p.max_hp
	p.mana = p.max_mana
	p.battle_lock_until = 0
	gs.world.mark_dirty(p)
	p.buffs.clear()
	p.hots.clear()
	p.poison = {}                                 # a death ends any poison (D-089)
	p.poison = {}
	gs.targets.clear(p, "dead")
	gs.world.set_follow(p, 0)
	gs.training.cancel(p, "dead")
	var died_on := p.map_id                       # the metric names where it happened, not the temple
	var home: Defs.MapDefinition = gs.data.maps[gs.data.character.home_map]
	gs.world.change_map(p, home.id, home.spawn_point)
	gs.fx(home.id, "respawn", p.id, p.id)             # a column of light where it wakes (pixelfx pack)
	gs.send(p, {"t": Proto.S_DEATH, "xp_lost": loss, "killer": killer.name if killer else ""})
	gs.metrics.event("death", p, {"by": killer.name if killer else "", "map": died_on})
	gs.player_sessions.save_player(p)
