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

## Element roots of the magic language (spells.json "_design") -> effect tint. Spells
## without an element (heals, buffs, conjures) still read their flavour from the words:
## "vaen sanc" is a holy heal, "velo kor" a warrior's rush, "fabra runa gel" an ice rune.
const ROOT_TINT := {"pyra": "fire", "gel": "ice", "vol": "energy", "terr": "earth", "silva": "earth",
	"sanc": "holy", "nekr": "death", "fer": "physical", "kor": "fury", "arcana": "arcane",
	"sag": "focus", "tul": "party", "min": "", "dur": "", "mor": ""}

## Tint colours (DawnBringer-32 tones, art_src/palette.json).
const TINTS := {"fire": Color("df7126"), "ice": Color("5fcde4"), "energy": Color("d77bba"),
	"earth": Color("99e550"), "holy": Color("fbf236"), "death": Color("76428a"),
	"physical": Color("cbdbfc"), "fury": Color("ac3232"), "arcane": Color("639bff"),
	"focus": Color("d9a066"), "party": Color("eec39a"), "heal": Color("6abe30"), "": Color("cbdbfc")}

## 0 = basic, 1 = greater, 2 = supreme (from the spell id, like the icon pips, or from
## the words: "dur" = greater, "mor" = supreme). -1 = lesser ("min": Spark, Patch Up).
static func tier(sid: String, words := "") -> int:
	var w := " " + words + " "
	if sid.begins_with("supreme_") or w.contains(" mor "):
		return 2
	if sid.begins_with("greater_") or sid.ends_with("_greater") or sid.begins_with("great_") or w.contains(" dur "):
		return 1
	if w.contains(" min "):
		return -1
	return 0

## Tint name for a spell: its element, else the first element-like root in its words,
## else "heal" for heals. Conjures take the element of the rune they make.
static func tint(sd: Defs.SpellDefinition) -> String:
	if sd == null:
		return ""
	if sd.type == "conjure":
		var rune: Defs.SpellDefinition = GameData.get_instance().spells.get("rune_" + sd.id.trim_prefix("conjure_"))
		if rune != null and rune.element != "physical":
			return rune.element
	elif sd.element != "" and sd.element != "physical":
		return sd.element
	var roots := sd.words.split(" ", false)
	for i in range(1, roots.size()):
		var r := str(roots[i])
		if ROOT_TINT.has(r) and str(ROOT_TINT[r]) != "":
			return str(ROOT_TINT[r])
	if sd.type.contains("heal"):
		return "heal"
	if sd.element == "physical" and sd.aggressive:
		return "physical"
	return ""

static func tint_color(sd: Defs.SpellDefinition) -> Color:
	return TINTS.get(tint(sd), Color("cbdbfc"))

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

## Heal size: lesser heals a small sparkle, normal ones add the rising motes, greater
## ones a soft ring, supreme ones a column of light (0..3).
static func heal_size(sd: Defs.SpellDefinition) -> int:
	if sd == null or not sd.type.contains("heal"):
		return 0
	if sd.type == "party_heal":
		return 3
	return clampi(tier(sd.id, sd.words) + 1, 0, 3)

## Runes that do not light an area (bombs, walls, binding, barriers) burst where they land.
static func rune_lands(sd: Defs.SpellDefinition) -> bool:
	return sd != null and sd.type in ["bomb", "wall", "paralyze", "barrier"]

## Everything that decides how a spell looks, in one comparable value (the tests check
## that no two spells with different words look the same and that every sheet exists).
static func signature(sd: Defs.SpellDefinition) -> Dictionary:
	var el := sd.element if sd.element != "" else "physical"
	var sig := {"type": sd.type, "tint": tint(sd), "tier": tier(sd.id, sd.words), "sheets": []}
	var sheets: Array = sig["sheets"]
	match sd.type:
		"target_damage":
			if is_strike(sd):
				sheets.append("fx_physical")
				if sd.id == "executioner":
					sheets.append("hit_death")
			else:
				sheets.append(projectile(sd, el, false))
				sheets.append("hit_" + el)
		"wave", "front", "beam", "circle", "cross":
			if is_spin(sd):
				sheets.append("fx_cleave")
			sheets.append("fx_" + el if el != "physical" else "hit_physical")
			sig["area"] = sd.area
		"bomb", "wall", "paralyze", "barrier":
			sheets.append("hit_" + el)
		"buff", "party_buff":
			sheets.append(buff_fx(sd))
		"conjure":
			sheets.append("fx_conjure")
			sig["item"] = str(sd.conjure.get("item", ""))     # the made rune's icon shows in the swirl
		"self_heal", "target_heal", "party_heal", "heal_over_time":
			sheets.append("fx_heal")
			if heal_size(sd) >= 1 or sd.type == "heal_over_time":
				sheets.append("fx_bless")
		"taunt":
			sheets.append("fx_fury")
	if sd.rune:
		sheets.push_front(projectile(sd, el, true))
	sig["radius"] = sd.radius
	return sig

## Stagger (seconds per tile of distance) for area tiles lighting up in sequence:
## beams race along, waves roll, circles ripple.
static func stagger(sd: Defs.SpellDefinition) -> float:
	if sd == null:
		return 0.04
	match sd.type:
		"beam": return 0.025
		"wave", "front": return 0.05
	return 0.045
