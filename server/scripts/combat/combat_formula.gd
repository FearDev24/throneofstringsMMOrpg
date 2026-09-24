class_name CombatFormula
extends RefCounted
## Pure damage math (no side effects) so it can be unit-tested and balanced from
## CombatConfig. Server-only: clients never send damage.

static func melee_max(skill: int, attack: int, level: int, c: Configs.CombatConfig) -> int:
	return maxi(1, int(skill * attack * c.melee_attack_factor + level * c.level_damage_factor))

static func roll_damage(rng: RandomNumberGenerator, max_dmg: int, c: Configs.CombatConfig) -> int:
	return rng.randi_range(int(max_dmg * c.min_damage_ratio), max_dmg)

static func distance_hit_chance(skill: int, bonus: int, c: Configs.CombatConfig) -> int:
	return clampi(int(c.distance_base_hit + skill * c.distance_hit_per_skill) + bonus, 5, c.distance_max_hit)

static func roll_between(rng: RandomNumberGenerator, value: int, min_ratio: float) -> int:
	if value <= 0:
		return 0
	return rng.randi_range(int(value * min_ratio), value)

## Damage dealt to a monster after defense/armor (physical) and elemental resistance.
## Returns {"damage": int, "blocked": bool}.
static func vs_monster(rng: RandomNumberGenerator, m: Defs.MonsterDefinition, raw: int, element: String, use_defense: bool, c: Configs.CombatConfig) -> Dictionary:
	var d := raw
	if element == "physical":
		if use_defense:
			d -= roll_between(rng, m.defense, c.monster_defense_roll_min)
		d -= roll_between(rng, m.armor, c.armor_roll_min)
	d = int(round(d * (1.0 - m.resistance(element))))
	return {"damage": maxi(0, d), "blocked": d <= 0 and raw > 0}

## Damage dealt to a player. Shield defense (melee only) scales with Shielding.
static func vs_player(rng: RandomNumberGenerator, raw: int, element: String, melee: bool, shield_def: int, shielding: int, armor: int, c: Configs.CombatConfig) -> Dictionary:
	var d := raw
	var shield_used := false
	if melee and shield_def > 0:
		shield_used = true
		var eff := int(shield_def * c.shield_defense_factor * shielding / (shielding + c.shielding_half_point))
		d -= roll_between(rng, eff, c.block_roll_min)
	if element == "physical":
		d -= roll_between(rng, armor, c.armor_roll_min)
	return {"damage": maxi(0, d), "blocked": d <= 0 and raw > 0, "shield_used": shield_used}

## Min/max for a spell roll.
static func spell_range(s: Defs.SpellDefinition, level: int, skill_value: float) -> Vector2i:
	var lvl := level * s.level_factor
	var mn := lvl + skill_value * float(s.skill_factor[0]) + float(s.base[0])
	var mx := lvl + skill_value * float(s.skill_factor[1]) + float(s.base[1])
	return Vector2i(int(mn), maxi(int(mn), int(mx)))
