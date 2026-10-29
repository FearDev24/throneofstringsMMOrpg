class_name OfflineTrainingService
extends RefCounted
## Offline training: choose a skill at a Training Statue, get logged out, and the server
## computes progress mathematically on the next login (never simulated while offline).
##  - only counts if offline > offline_min_minutes (10)
##  - capped by the character's available counter and offline_max_minutes (12 h)
##  - the counter regenerates while not being consumed
##  - a Premium benefit (D-104): only Premium accounts may start it, and Premium trains 5% more
##    (the Premium status when training started is kept with it)

var gs: GameServer

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func start(p: ServerPlayer, obj_id: int, skill: String) -> void:
	var o := gs.world.get_object(obj_id)
	var cfg := gs.data.training
	if o == null or o.type != "training_statue" or o.map_id != p.map_id or GridUtil.dist(o.pos, p.pos) > gs.data.combat.object_interact_range:
		gs.notice(p, "Stand next to a Training Statue.", "error"); return
	if not cfg.offline_allowed_skills.has(skill) or not p.skills.has(skill):
		gs.anticheat(p, "offline training invalid skill '%s'" % skill)
		gs.notice(p, "You cannot train that skill here.", "error"); return
	if p.is_battle_locked(gs.now_ms):
		gs.notice(p, "You cannot do this while in battle.", "error"); return
	var premium := gs.shop != null and gs.shop.is_premium(p)
	if cfg.offline_premium_only and not premium:
		gs.notice(p, "Offline training at the statue is a Premium benefit. See the Store's Premium tab.", "error"); return
	_regen_counter(p, gs.unix_time())
	if float(p.offline_training["minutes_available"]) < 1.0:
		gs.notice(p, "Your offline training counter is empty.", "error"); return
	p.offline_training["skill"] = skill
	p.offline_training["started_at"] = gs.unix_time()
	p.offline_training["premium"] = premium
	gs.log.info("training", "%s started offline training (%s)" % [p.name, skill])
	gs.player_sessions.logout(p, "offline_training")

## Called when leaving the world: accumulate counter regen for the online period.
func on_logout(p: ServerPlayer) -> void:
	if str(p.offline_training.get("skill", "")) == "":
		_regen_counter(p, gs.unix_time())

func _regen_counter(p: ServerPlayer, now_u: int) -> void:
	var ot := p.offline_training
	var last := int(ot.get("counter_updated_at", 0))
	if last <= 0:
		ot["counter_updated_at"] = now_u
		return
	var minutes := maxf(0.0, (now_u - last) / 60.0)
	ot["minutes_available"] = minf(float(gs.data.training.offline_max_minutes),
		float(ot.get("minutes_available", 0.0)) + minutes * gs.data.training.offline_counter_regen_per_minute)
	ot["counter_updated_at"] = now_u

## Pure math, unit-tested: minutes of training granted for an offline period.
static func trained_minutes(cfg: Configs.TrainingConfig, elapsed_minutes: float, available: float) -> float:
	if elapsed_minutes < cfg.offline_min_minutes:
		return 0.0
	return maxf(0.0, minf(minf(elapsed_minutes, available), float(cfg.offline_max_minutes)))

## Applies pending offline training on login. Returns a report ({} if none).
func apply_on_login(p: ServerPlayer) -> Dictionary:
	var ot := p.offline_training
	var now_u := gs.unix_time()
	var skill := str(ot.get("skill", ""))
	var bonus := p.dev_offline_bonus_minutes
	p.dev_offline_bonus_minutes = 0
	if skill == "":
		_regen_counter(p, now_u)
		return {}
	var cfg := gs.data.training
	var elapsed := maxf(0.0, (now_u - int(ot.get("started_at", now_u))) / 60.0) + bonus
	var available := float(ot.get("minutes_available", 0.0))
	var trained := trained_minutes(cfg, elapsed, available)
	var before := {}
	for sid in p.skills:
		before[sid] = p.skill_level(sid)
	var ticks := trained * cfg.offline_ticks_per_minute * p.voc.offline_efficiency
	if bool(ot.get("premium", false)):
		ticks *= 1.0 + cfg.offline_premium_bonus
	if trained > 0.0:
		if skill == "magic":
			gs.skills.add_mana_spent(p, ticks * cfg.dummy_magic_mana_per_tick)
		elif skill == "shielding":
			gs.skills.add_tries(p, "shielding", ticks * cfg.dummy_tries_per_tick)
		else:
			gs.skills.add_tries(p, skill, ticks * cfg.dummy_tries_per_tick)
			gs.skills.add_tries(p, "shielding", ticks * cfg.dummy_tries_per_tick * p.voc.offline_shielding_share)
	# Counter: consumed by trained minutes, regenerates for the untrained remainder.
	var regen := maxf(0.0, elapsed - trained) * cfg.offline_counter_regen_per_minute
	ot["minutes_available"] = minf(float(cfg.offline_max_minutes), available - trained + regen)
	ot["skill"] = ""
	ot["started_at"] = 0
	ot.erase("premium")
	ot["counter_updated_at"] = now_u
	var gained := {}
	for sid in p.skills:
		if p.skill_level(sid) != int(before[sid]):
			gained[sid] = [int(before[sid]), p.skill_level(sid)]
	gs.log.info("training", "%s offline training %s: %.0f min elapsed, %.0f min trained" % [p.name, skill, elapsed, trained])
	return {"skill": skill, "elapsed_min": int(elapsed), "trained_min": int(trained),
		"too_short": elapsed < cfg.offline_min_minutes, "levels": gained,
		"pct": gs.skills.percent(p, skill), "counter_left": int(ot["minutes_available"])}
