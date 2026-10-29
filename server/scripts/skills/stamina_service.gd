class_name StaminaService
extends RefCounted
## Hunt stamina. Drains while hunting (battle-locked), regenerates offline after a minimum
## offline period. All numbers in StaminaConfig. The rested bonus (+50% experience in the first
## 2 hours of a full stamina) is a Premium benefit, as in Tibia (D-104); the low and empty
## penalties apply to everyone.

var gs: GameServer

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func xp_multiplier(p: ServerPlayer) -> float:
	var c := gs.data.stamina
	var s := p.stamina_minutes
	if s <= 0.0:
		return c.zero_xp_multiplier
	if s > c.rested_threshold_minutes:
		if c.rested_premium_only and not (gs.shop != null and gs.shop.is_premium(p)):
			return c.normal_xp_multiplier
		return c.rested_xp_multiplier
	if s < c.low_threshold_minutes:
		return c.low_xp_multiplier
	return c.normal_xp_multiplier

## Pure regen math: returns new stamina after `offline_minutes` offline.
static func regen(cfg: Configs.StaminaConfig, stamina: float, offline_minutes: float) -> float:
	var m := offline_minutes - cfg.regen_start_after_offline_minutes
	if m <= 0.0:
		return stamina
	var s := stamina
	var rested := float(cfg.rested_threshold_minutes)
	if s < rested:
		var need := (rested - s) * cfg.regen_offline_minutes_per_point_normal
		if m >= need:
			s = rested
			m -= need
		else:
			s += m / cfg.regen_offline_minutes_per_point_normal
			m = 0.0
	if m > 0.0:
		s = minf(float(cfg.max_stamina_minutes), s + m / cfg.regen_offline_minutes_per_point_rested)
	return minf(s, float(cfg.max_stamina_minutes))

## Returns stamina minutes gained.
func apply_offline(p: ServerPlayer, offline_minutes: int) -> float:
	var before := p.stamina_minutes
	p.stamina_minutes = regen(gs.data.stamina, before, float(offline_minutes))
	return p.stamina_minutes - before

func tick(dt_ms: int) -> void:
	if dt_ms <= 0:
		return
	for p in gs.world.players.values():
		if p.is_battle_locked(gs.now_ms) and p.stamina_minutes > 0.0:
			p.stamina_acc_ms += dt_ms
			if p.stamina_acc_ms >= 60000:
				p.stamina_acc_ms -= 60000
				p.stamina_minutes = maxf(0.0, p.stamina_minutes - gs.data.stamina.drain_per_minute_hunting)
				p.dirty_self = true
