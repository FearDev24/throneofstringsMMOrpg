class_name CharmDefs
extends RefCounted
## Bestiary charms (resources/data/charms.json, docs/CHARMS.md). Kept out of Defs so the
## charm branch only adds files; GameData loads them next to the other definitions.

const KINDS := ["sigil", "dodge", "mirror", "last_breath", "mana_leech", "life_leech", "magpie", "scholar"]
const SIGIL_ELEMENTS := ["fire", "ice", "energy", "earth", "holy", "death"]

class CharmDefinition:
	var id := ""
	var name := ""
	var kind := ""                 # one of CharmDefs.KINDS
	var element := "physical"      # sigils: damage element; others: the colour of their feedback
	var cost := 0                  # charm points to unlock
	var chance := 1.0              # proc chance per event (leeches, magpie, scholar always apply)
	var pct := 0.0                 # sigil: of the creature's max HP; leech: of the damage; last_breath: of your max HP; magpie/scholar: bonus
	var hp_below := 0.0            # last_breath: triggers when a hit leaves you under this fraction of max HP
	var cooldown_ms := 0           # minimum time between two procs of this charm
	var item_mult := 1.0           # magpie: loot chance multiplier
	var text := ""
	static func from_dict(d: Dictionary) -> CharmDefinition:
		var o := CharmDefinition.new(); DefUtil.fill(o, d); return o

class CharmRules:
	var remove_gold_base := 100
	var remove_gold_per_level := 20
	var action_cooldown_ms := 250  # unlock/assign/remove intents closer than this are dropped

## Loads charms.json into `charms` (id -> CharmDefinition) and returns the rules.
static func load_into(charms: Dictionary, path: String) -> CharmRules:
	charms.clear()
	var rules := CharmRules.new()
	var d = DefUtil.load_json(path)
	if not (d is Dictionary):
		return rules
	if d.get("rules") is Dictionary:
		DefUtil.fill(rules, d["rules"])
	if d.get("charms") is Array:
		for c in d["charms"]:
			if c is Dictionary:
				var o := CharmDefinition.from_dict(c)
				charms[o.id] = o
	return rules

static func validate(charms: Dictionary) -> Array[String]:
	var errs: Array[String] = []
	for c in charms.values():
		if c.id == "" or c.name == "": errs.append("charm %s: needs id and name" % c.id)
		if not KINDS.has(c.kind): errs.append("charm %s: unknown kind %s" % [c.id, c.kind])
		if c.kind == "sigil" and not SIGIL_ELEMENTS.has(c.element): errs.append("charm %s: sigil element %s" % [c.id, c.element])
		if c.cost <= 0: errs.append("charm %s: cost must be positive" % c.id)
		if c.chance <= 0.0 or c.chance > 1.0: errs.append("charm %s: chance out of range" % c.id)
		if c.pct < 0.0 or c.pct > 1.0: errs.append("charm %s: pct out of range" % c.id)
	return errs
