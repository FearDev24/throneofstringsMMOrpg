class_name ForgeRules
extends RefCounted
## Item tier rules (resources/data/forge.json, docs/FORGE.md), shared by the server (which
## decides everything) and the client (which only shows them on item cards and the forge).

## The tier effect an item of this slot gets ("" = this item cannot hold a tier).
static func effect_for(d: Defs.ItemDefinition, cfg: Dictionary) -> String:
	if d == null or d.type == "training":
		return ""
	return str(cfg.get("tier_slots", {}).get(d.equip_slot(), ""))

static func item_class(d: Defs.ItemDefinition, cfg: Dictionary) -> int:
	return int(cfg.get("class_by_rarity", {}).get(d.rarity, 1)) if d else 0

static func max_tier(d: Defs.ItemDefinition, cfg: Dictionary) -> int:
	if effect_for(d, cfg) == "":
		return 0
	return int(cfg.get("max_tier_by_class", {}).get(str(item_class(d, cfg)), 0))

## Base chance (percent) of an effect at a tier (1..10). 0 at tier 0.
static func chance(cfg: Dictionary, effect: String, tier: int) -> float:
	var t: Array = cfg.get("effects", {}).get(effect, {}).get("chance", [])
	if tier <= 0 or t.is_empty():
		return 0.0
	return float(t[mini(tier, t.size()) - 1])

static func fusion_gold(d: Defs.ItemDefinition, tier: int, cfg: Dictionary) -> int:
	return int(cfg.get("fusion", {}).get("gold_by_class", {}).get(str(item_class(d, cfg)), 0)) * (tier + 1)

static func transfer_gold(d: Defs.ItemDefinition, new_tier: int, cfg: Dictionary) -> int:
	return fusion_gold(d, maxi(0, new_tier - 1), cfg) * int(cfg.get("transfer", {}).get("gold_mult", 3))

static func transfer_hearts(d: Defs.ItemDefinition, cfg: Dictionary) -> int:
	return int(cfg.get("transfer", {}).get("hearts_by_class", {}).get(str(item_class(d, cfg)), 0))

## One line for an item card: "Rend: 3.9% chance to deal 60% more damage".
static func effect_text(cfg: Dictionary, effect: String, tier: int) -> String:
	var e: Dictionary = cfg.get("effects", {}).get(effect, {})
	if e.is_empty():
		return ""
	return "%s: %s" % [str(e.get("name", effect)), str(e.get("text", "%s%%")) % _pct(chance(cfg, effect, tier))]

static func _pct(v: float) -> String:
	return str(snappedf(v, 0.01)).trim_suffix(".0")
