class_name ItemSets
extends RefCounted
## Set bonuses (D-044), computed only from the worn equipment, so the server never needs
## a client's word for them. The client uses the same math to show which bonuses are active.

const STATS := ["armor", "speed", "melee_skill", "shielding_skill", "magic_skill", "hp_regen", "mana_regen",
	"weapon_damage_pct", "distance_damage_pct"]

## How many items of `set_def` are in the equipment dictionary (slot -> {id, ...}).
static func pieces_worn(set_def: Defs.ItemSetDefinition, equipment: Dictionary) -> int:
	var n := 0
	for st in equipment.values():
		if st is Dictionary and set_def.items.has(str(st.get("id", ""))):
			n += 1
	return n

## Total bonus stats of the worn equipment: {stat: amount}. Every reached tier counts.
static func bonuses(equipment: Dictionary, data: GameData) -> Dictionary:
	var out := {}
	if data.item_sets.is_empty():
		return out
	var worn := {}
	for st in equipment.values():
		if not st is Dictionary:
			continue
		var d := data.item(str(st.get("id", "")))
		if d != null and d.set_id != "":
			worn[d.set_id] = int(worn.get(d.set_id, 0)) + 1
	for sid in worn:
		var set_def: Defs.ItemSetDefinition = data.item_sets[sid]
		for b in set_def.bonuses:
			if int(worn[sid]) >= int(b.get("pieces", 99)):
				var stats: Dictionary = b.get("stats", {})
				for k in stats:
					out[k] = float(out.get(k, 0.0)) + float(stats[k])
	return out

static func bonus(equipment: Dictionary, data: GameData, stat: String) -> float:
	return float(bonuses(equipment, data).get(stat, 0.0))

## Readable line for a stat bonus ("+2 armor", "+5% speed").
static func describe(stat: String, amount: float) -> String:
	match stat:
		"speed": return "+%d%% speed" % roundi(amount * 100.0)
		"weapon_damage_pct": return "+%d%% weapon damage" % roundi(amount * 100.0)
		"distance_damage_pct": return "+%d%% distance damage" % roundi(amount * 100.0)
		"hp_regen": return "+%d health regeneration" % roundi(amount)
		"mana_regen": return "+%d mana regeneration" % roundi(amount)
		"magic_skill": return "+%d magic level" % roundi(amount)
		"melee_skill": return "+%d weapon skills" % roundi(amount)
		"shielding_skill": return "+%d shielding" % roundi(amount)
	return "+%d %s" % [roundi(amount), stat.replace("_", " ")]

static func validate(data: GameData) -> Array[String]:
	var errs: Array[String] = []
	var owner := {}
	for set_def in data.item_sets.values():
		var slots := {}
		if set_def.items.size() < 2:
			errs.append("item set %s: needs at least 2 items" % set_def.id)
		for iid in set_def.items:
			var d := data.item(str(iid))
			if d == null:
				errs.append("item set %s: unknown item %s" % [set_def.id, iid])
				continue
			if owner.has(d.id):
				errs.append("item set %s: %s is already in set %s" % [set_def.id, d.id, owner[d.id]])
			owner[d.id] = set_def.id
			var slot := d.equip_slot()
			if slot == "" or slot == "ammo" or slots.has(slot):
				errs.append("item set %s: %s needs its own equipment slot" % [set_def.id, d.id])
			slots[slot] = true
		var last := 1
		for b in set_def.bonuses:
			var n := int(b.get("pieces", 0))
			if n <= last or n > set_def.items.size():
				errs.append("item set %s: bonus pieces %d out of order or range" % [set_def.id, n])
			last = n
			var stats = b.get("stats")
			if not stats is Dictionary or stats.is_empty():
				errs.append("item set %s: bonus without stats" % set_def.id)
				continue
			for k in stats:
				if not STATS.has(str(k)):
					errs.append("item set %s: unknown stat %s" % [set_def.id, k])
	return errs
