class_name StorageService
extends RefCounted
## Depot storage (bank of items), accessible next to a depot object.

var gs: GameServer

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func _near_depot(p: ServerPlayer, obj_id: int) -> bool:
	var o := gs.world.get_object(obj_id)
	return o != null and o.type == "depot" and o.map_id == p.map_id and GridUtil.dist(o.pos, p.pos) <= gs.data.combat.object_interact_range

func open(p: ServerPlayer, obj_id: int) -> void:
	if not _near_depot(p, obj_id):
		gs.notice(p, "Stand next to a depot to open your storage.", "error")
		return
	p.storage_obj_id = obj_id
	send_state(p)

func send_state(p: ServerPlayer) -> void:
	gs.send(p, {"t": Proto.S_STORAGE, "items": p.storage.duplicate(true), "slots": gs.data.combat.storage_slots})

## `obj_id` != 0: the item was dropped onto a depot in the world (Tibia-style), which
## also opens that depot when the player stands next to it.
func deposit(p: ServerPlayer, inv_index: int, count: int, obj_id := 0) -> void:
	if obj_id != 0 and _near_depot(p, obj_id):
		p.storage_obj_id = obj_id
	if not _near_depot(p, p.storage_obj_id):
		gs.notice(p, "You are not at a depot.", "error"); return
	if inv_index < 0 or inv_index >= p.inventory.size():
		gs.anticheat(p, "deposit invalid index"); return
	var st: Dictionary = p.inventory[inv_index]
	var n := int(st["count"]) if count <= 0 else mini(count, int(st["count"]))
	var charges := int(st.get("charges", -1))
	var left := gs.inventory.add_to_list(p.storage, gs.data.combat.storage_slots, str(st["id"]), n, charges, int(st.get("tier", 0)))
	var moved := n - left
	if moved <= 0:
		gs.notice(p, "Your storage is full.", "error"); return
	st["count"] = int(st["count"]) - moved
	if int(st["count"]) <= 0:
		p.inventory.remove_at(inv_index)
	p.dirty_inv = true
	gs.log.info("trade", "%s deposited %dx %s" % [p.name, moved, st["id"]])
	send_state(p)

func withdraw(p: ServerPlayer, index: int, count: int) -> void:
	if not _near_depot(p, p.storage_obj_id):
		gs.notice(p, "You are not at a depot.", "error"); return
	if index < 0 or index >= p.storage.size():
		gs.anticheat(p, "withdraw invalid index"); return
	var st: Dictionary = p.storage[index]
	var n := int(st["count"]) if count <= 0 else mini(count, int(st["count"]))
	var left := gs.inventory.add_item(p, str(st["id"]), n, int(st.get("charges", -1)), int(st.get("tier", 0)))
	var moved := n - left
	if moved <= 0:
		gs.notice(p, "Your inventory is full.", "error"); return
	st["count"] = int(st["count"]) - moved
	if int(st["count"]) <= 0:
		p.storage.remove_at(index)
	gs.log.info("trade", "%s withdrew %dx %s" % [p.name, moved, st["id"]])
	send_state(p)
