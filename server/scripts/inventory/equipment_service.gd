class_name EquipmentService
extends RefCounted
## Equip/unequip with vocation, level, two-handed and shield rules.

var gs: GameServer

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func can_equip(p: ServerPlayer, d: Defs.ItemDefinition) -> String:
	var slot := d.equip_slot()
	if slot == "":
		return "You cannot equip that."
	if p.level < d.level_req:
		return "You need level %d to equip this." % d.level_req
	if not d.allowed_for(p.vocation_id):
		return "Your vocation cannot use this item."
	if slot == "weapon" and not p.voc.weapon_categories.has(d.weapon.category):
		return "Your vocation cannot use this weapon."
	if slot == "shield":
		if not p.voc.can_use_shield:
			return "Your vocation cannot use shields."
		var w := gs.combat.weapon_def(p)
		if w and w.weapon.two_handed:
			return "You are wielding a two-handed weapon."
	return ""

func equip(p: ServerPlayer, inv_index: int) -> void:
	if inv_index < 0 or inv_index >= p.inventory.size():
		gs.anticheat(p, "equip invalid index %d" % inv_index)
		return
	var st: Dictionary = p.inventory[inv_index]
	var d := gs.data.item(str(st["id"]))
	if d == null:
		return
	var why := can_equip(p, d)
	if why != "":
		gs.notice(p, why, "error")
		return
	var slot := d.equip_slot()
	var prev = p.equipment.get(slot)
	var drops_shield := slot == "weapon" and d.weapon.two_handed and p.equipment.has("shield")
	var size_after := p.inventory.size() - 1 + (1 if prev != null else 0) + (1 if drops_shield else 0)
	if size_after > gs.inventory.slots(p):
		gs.notice(p, "Your inventory is full.", "error")
		return
	p.inventory.remove_at(inv_index)
	if slot == "ammo" and prev != null and prev["id"] == st["id"]:
		# merge same ammo
		var total := int(prev["count"]) + int(st["count"])
		prev["count"] = mini(total, d.max_stack)
		if total > d.max_stack:
			p.inventory.insert(mini(inv_index, p.inventory.size()), {"id": st["id"], "count": total - d.max_stack})
		p.dirty_inv = true
		return
	p.equipment[slot] = st
	if prev != null:
		p.inventory.insert(mini(inv_index, p.inventory.size()), prev)
	if drops_shield:
		p.inventory.append(p.equipment["shield"])
		p.equipment.erase("shield")
	p.dirty_inv = true
	p.dirty_self = true

func unequip(p: ServerPlayer, slot: String) -> void:
	if not p.equipment.has(slot):
		return
	if gs.inventory.free_slots(p) <= 0:
		gs.notice(p, "Your inventory is full.", "error")
		return
	p.inventory.append(p.equipment[slot])
	p.equipment.erase(slot)
	p.dirty_inv = true
	p.dirty_self = true
