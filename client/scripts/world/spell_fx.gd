class_name SpellFx
extends RefCounted
## Picks how each spell looks (docs/ANIMATION.md). Every spell in spells.json maps to a
## readable effect from its type, element, tier and buff stat, so a new spell gets a
## fitting look with no code change. Pure data lookups: world_view.gd plays the result.

## Buff stat -> caster effect sheet (assets/effects, tools/art/anim_fx_art.py).
const BUFF_FX := {"speed": "fx_haste", "damage_taken_pct": "fx_shield", "shielding_skill": "fx_shield",
	"mana_shield": "fx_ward", "weapon_damage_pct": "fx_fury", "melee_skill": "fx_fury",
	"distance_damage_pct": "fx_focus", "magic_skill": "fx_arcane", "hp_regen": "fx_bless"}

## Light colour of buff effects (the sheet's own ramp).
const BUFF_COLORS := {"fx_haste": Color(0.8, 0.9, 1.0), "fx_shield": Color(0.75, 0.82, 0.9),
	"fx_ward": Color(0.4, 0.62, 1.0), "fx_fury": Color(1.0, 0.45, 0.2), "fx_focus": Color(1.0, 0.9, 0.45),
	"fx_arcane": Color(0.85, 0.5, 0.85), "fx_bless": Color(0.5, 1.0, 0.45), "fx_conjure": Color(0.8, 0.5, 0.85)}

## 0 = basic, 1 = greater, 2 = supreme (from the spell id, like the icon pips).
static func tier(sid: String) -> int:
	if sid.begins_with("supreme_"):
		return 2
	if sid.begins_with("greater_") or sid.ends_with("_greater") or sid.begins_with("great_"):
		return 1
	return 0

static func buff_fx(sd: Defs.SpellDefinition) -> String:
	if sd == null:
		return "fx_buff"
	if sd.type == "conjure":
		return "fx_conjure"
	return str(BUFF_FX.get(str(sd.buff.get("stat", "")), "fx_buff"))

## Projectile sheet for a spell or rune flying to its target.
static func projectile(sd: Defs.SpellDefinition, el: String, rune: bool) -> String:
	if rune:
		return "rune_stone"
	if sd != null and sd.id == "hurl_blade":
		return "bolt_blade"
	return "bolt_" + (el if el != "" else "physical")

## Melee spell strikes (range 1, weapon formula) get a heavier impact on the target.
static func is_strike(sd: Defs.SpellDefinition) -> bool:
	return sd != null and sd.type == "target_damage" and sd.formula == "weapon" and sd.range_tiles <= 1

## Small melee circles (Cleave, Fierce Cleave) spin a slash around the caster.
static func is_spin(sd: Defs.SpellDefinition) -> bool:
	return sd != null and sd.type == "circle" and sd.radius <= 1 and sd.element == "physical"

## Stagger (seconds per tile of distance) for area tiles lighting up in sequence:
## beams race along, waves roll, circles ripple.
static func stagger(sd: Defs.SpellDefinition) -> float:
	if sd == null:
		return 0.04
	match sd.type:
		"beam": return 0.025
		"wave", "front": return 0.05
	return 0.045
