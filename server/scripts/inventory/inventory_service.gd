class_name InventoryService
extends RefCounted
## Inventory slots, stacking, consumables (supplies) and ammo consumption.
## Stacks are {id, count, charges?, tier?} (tier: ForgeService, equipment only). Gold is a separate counter on the player.

var gs: GameServer

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func slots(p: ServerPlayer) -> int:
	return gs.data.combat.player_inventory_slots + p.extra_slots

## Most inventory slots lodge points can add (D-074).
const MAX_EXTRA_SLOTS := 20

# ---- the backpack (D-074): a second store, apart from the inventory ------------------------
## How many stacks the worn backpack holds (0 = none worn).
func bag_slots(p: ServerPlayer) -> int:
	if p.bag.is_empty():
		return 0
	var d := gs.data.item(str(p.bag["id"]))
	return d.slots if d else 0

func bag_items(p: ServerPlayer) -> Array:
	return p.bag["items"] if not p.bag.is_empty() else []

## Wearing a backpack from the inventory; a worn one (empty) goes back in its place.
func wear_bag(p: ServerPlayer, idx: int) -> void:
	if idx < 0 or idx >= p.inventory.size():
		gs.anticheat(p, "bag wear invalid index"); return
	var d := gs.data.item(str(p.inventory[idx]["id"]))
	if d == null or d.type != "container":
		gs.notice(p, "You cannot wear that.", "error"); return
	if not bag_items(p).is_empty():
		gs.notice(p, "Empty your backpack first.", "error"); return
	var old := str(p.bag.get("id", ""))
	_take_from_stack(p.inventory, idx, 1)
	p.bag = {"id": d.id, "items": []}
	if old != "":
		p.inventory.insert(mini(idx, p.inventory.size()), {"id": old, "count": 1})
	p.dirty_inv = true
	gs.notice(p, "You put on the %s (%d slots)." % [d.name, d.slots], "info")

## Taking the backpack off (it must be empty) into the inventory.
func remove_bag(p: ServerPlayer) -> void:
	if p.bag.is_empty():
		return
	if not bag_items(p).is_empty():
		gs.notice(p, "Empty your backpack first.", "error"); return
	if free_slots(p) <= 0:
		gs.notice(p, "Your inventory is full.", "error"); return
	p.inventory.append({"id": str(p.bag["id"]), "count": 1})
	p.bag = {}
	p.dirty_inv = true

## Inventory stack -> backpack (count 0 = the whole stack).
func put_in_bag(p: ServerPlayer, idx: int, count: int) -> void:
	if idx < 0 or idx >= p.inventory.size():
		gs.anticheat(p, "bag put invalid index"); return
	if p.bag.is_empty():
		gs.notice(p, "You are not wearing a backpack.", "error"); return
	_move_stack(p, p.inventory, idx, count, bag_items(p), bag_slots(p), "Your backpack is full.")

## Backpack stack -> inventory (count 0 = the whole stack).
func take_from_bag(p: ServerPlayer, idx: int, count: int) -> void:
	if idx < 0 or idx >= bag_items(p).size():
		gs.anticheat(p, "bag take invalid index"); return
	_move_stack(p, bag_items(p), idx, count, p.inventory, slots(p), "Your inventory is full.")

func _move_stack(p: ServerPlayer, from: Array, idx: int, count: int, to: Array, cap: int, full: String) -> void:
	var st: Dictionary = from[idx]
	var have := int(st.get("count", 1))
	var n := have if count <= 0 else clampi(count, 1, have)
	var id := str(st["id"])
	var d := gs.data.item(id)
	var moved := 0
	if d and d.stackable and not st.has("charges"):
		moved = n - add_to_list(to, cap, id, n)
	elif to.size() < cap:
		to.append(st.duplicate(true))          # one whole stack (tier, charges kept)
		moved = n
	if moved <= 0:
		gs.notice(p, full, "error"); return
	if moved >= have:
		from.remove_at(idx)
	else:
		st["count"] = have - moved
	p.dirty_inv = true
	p.dirty_self = true

## Throwing away from the backpack (same rules as the inventory).
func discard_from_bag(p: ServerPlayer, idx: int, count: int) -> void:
	var items := bag_items(p)
	if idx < 0 or idx >= items.size():
		gs.anticheat(p, "bag discard invalid index"); return
	var st: Dictionary = items[idx]
	var have := int(st.get("count", 1))
	var n := have if count <= 0 else clampi(count, 1, have)
	if n >= have:
		items.remove_at(idx)
	else:
		st["count"] = have - n
	p.dirty_inv = true
	var d := gs.data.item(str(st["id"]))
	gs.log.info("inventory", "%s discarded %dx %s from the backpack" % [p.name, n, str(st["id"])])
	gs.notice(p, "You threw away %dx %s." % [n, d.name if d else str(st["id"])], "info")

## bag {op: wear | remove | put | take | discard, inv, index, count}
func handle_bag(p: ServerPlayer, m: Dictionary) -> void:
	match Proto.get_str(m, "op", 12):
		"wear": wear_bag(p, Proto.get_int(m, "inv", -1))
		"remove": remove_bag(p)
		"put": put_in_bag(p, Proto.get_int(m, "inv", -1), Proto.get_int(m, "count"))
		"take": take_from_bag(p, Proto.get_int(m, "index", -1), Proto.get_int(m, "count"))
		"discard": discard_from_bag(p, Proto.get_int(m, "index", -1), Proto.get_int(m, "count"))
		_: gs.anticheat(p, "bag op")

func free_slots(p: ServerPlayer) -> int:
	return maxi(0, slots(p) - p.inventory.size())

## Generic stack math shared by inventory and storage. Returns count NOT added.
func add_to_list(list: Array, capacity: int, id: String, count: int, charges := -1, tier := 0) -> int:
	var d := gs.data.item(id)
	if d == null or count <= 0:
		return count
	var left := count
	if d.stackable:
		for st in list:
			if left <= 0:
				break
			if st["id"] == id and int(st["count"]) < d.max_stack:
				var add := mini(left, d.max_stack - int(st["count"]))
				st["count"] = int(st["count"]) + add
				left -= add
		while left > 0 and list.size() < capacity:
			var add2 := mini(left, d.max_stack)
			list.append({"id": id, "count": add2})
			left -= add2
	else:
		while left > 0 and list.size() < capacity:
			var st2 := {"id": id, "count": 1}
			if d.training:
				st2["charges"] = charges if charges >= 0 else d.training.charges
			if tier > 0:
				st2["tier"] = tier
			list.append(st2)
			left -= 1
	return left

func can_fit_list(list: Array, capacity: int, id: String, count: int) -> bool:
	var copy := list.duplicate(true)
	return add_to_list(copy, capacity, id, count) == 0

func add_item(p: ServerPlayer, id: String, count: int, charges := -1, tier := 0) -> int:
	var left := add_to_list(p.inventory, slots(p), id, count, charges, tier)
	if left > 0 and not p.bag.is_empty() and not Coins.is_coin(id):
		left = add_to_list(bag_items(p), bag_slots(p), id, left, charges, tier)
	if left != count:
		p.dirty_inv = true
	return left

func can_fit(p: ServerPlayer, id: String, count: int) -> bool:
	var inv := p.inventory.duplicate(true)
	var left := add_to_list(inv, slots(p), id, count)
	if left > 0 and not p.bag.is_empty() and not Coins.is_coin(id):
		left = add_to_list(bag_items(p).duplicate(true), bag_slots(p), id, left)
	return left == 0

## Counts the inventory and the backpack.
func count_item(p: ServerPlayer, id: String) -> int:
	var n := 0
	for st in p.inventory + bag_items(p):
		if st["id"] == id:
			n += int(st["count"])
	return n

## Takes from the inventory first, then the backpack.
func remove_item(p: ServerPlayer, id: String, count: int) -> bool:
	if count_item(p, id) < count:
		return false
	var in_inv := 0
	for st in p.inventory:
		if st["id"] == id:
			in_inv += int(st["count"])
	if count > in_inv:
		remove_from_list(bag_items(p), id, count - in_inv)
		count = in_inv
	var left := count
	for i in range(p.inventory.size() - 1, -1, -1):
		if left <= 0:
			break
		var st: Dictionary = p.inventory[i]
		if st["id"] != id:
			continue
		var take := mini(left, int(st["count"]))
		st["count"] = int(st["count"]) - take
		left -= take
		if int(st["count"]) <= 0:
			p.inventory.remove_at(i)
		if left <= 0:
			break
	p.dirty_inv = true
	return true

## Drag & drop inside the backpack: moves one stack to another position (merges equal
## stackable items).
const SORT_ORDER := ["money", "potion", "weapon", "ammo", "armor", "shield", "training", "quest", "loot"]

## Backpack "Sort": groups by type (potions first, loot last), then by name, and merges
## partial stacks of the same item (charged items are never merged).
func sort(p: ServerPlayer) -> void:
	var merged: Array = []
	for st in p.inventory:
		var d := gs.data.item(str(st["id"]))
		var placed := false
		if d and d.stackable and not st.has("charges"):
			for o in merged:
				if o["id"] == st["id"] and not o.has("charges") and int(o["count"]) < d.max_stack:
					var n := mini(d.max_stack - int(o["count"]), int(st["count"]))
					o["count"] = int(o["count"]) + n
					st["count"] = int(st["count"]) - n
					if int(st["count"]) <= 0:
						placed = true
						break
		if not placed:
			merged.append(st)
	merged.sort_custom(func(a, b):
		var da := gs.data.item(str(a["id"]))
		var db := gs.data.item(str(b["id"]))
		var ta := SORT_ORDER.find(da.type if da else "loot")
		var tb := SORT_ORDER.find(db.type if db else "loot")
		if ta != tb:
			return ta < tb
		return (da.name if da else str(a["id"])) < (db.name if db else str(b["id"])))
	p.inventory = merged
	p.dirty_inv = true

## Players' request (ticket): throw items away when the backpack is full. The items are
## destroyed (there are no items lying on the ground in Strings). count 0 = the whole stack.
func discard(p: ServerPlayer, index: int, count: int) -> void:
	if index < 0 or index >= p.inventory.size():
		gs.anticheat(p, "inv_discard invalid index"); return
	var st: Dictionary = p.inventory[index]
	var have := int(st.get("count", 1))
	var n := have if count <= 0 else clampi(count, 1, have)
	var d := gs.data.item(str(st["id"]))
	if n >= have:
		p.inventory.remove_at(index)
	else:
		st["count"] = have - n
	p.dirty_inv = true
	gs.log.info("inventory", "%s discarded %dx %s" % [p.name, n, str(st["id"])])
	gs.notice(p, "You threw away %dx %s." % [n, d.name if d else str(st["id"])], "info")

## Moves a stack to another place in the backpack. With `count` (lot L5) only that many move:
## onto the same item they merge (up to its stack limit), elsewhere they become a new stack in a
## free slot. Items with charges never split. count <= 0 or the whole stack: the old behaviour.
func move(p: ServerPlayer, from: int, to: int, count := 0) -> void:
	if from < 0 or from >= p.inventory.size() or to < 0:
		gs.anticheat(p, "inv_move invalid index"); return
	var st: Dictionary = p.inventory[from]
	var d := gs.data.item(str(st["id"]))
	if count > 0 and count < int(st.get("count", 1)) and d and d.stackable and not st.has("charges"):
		_split(p, from, to, count)
		return
	if from == to:
		return
	if to < p.inventory.size():
		var other: Dictionary = p.inventory[to]
		if d and d.stackable and other["id"] == st["id"] and not st.has("charges"):
			var room := d.max_stack - int(other["count"])
			var n := mini(room, int(st["count"]))
			if n > 0:
				other["count"] = int(other["count"]) + n
				st["count"] = int(st["count"]) - n
				if int(st["count"]) <= 0:
					p.inventory.remove_at(from)
				p.dirty_inv = true
				return
	p.inventory.remove_at(from)
	p.inventory.insert(mini(to, p.inventory.size()), st)
	p.dirty_inv = true

func _split(p: ServerPlayer, from: int, to: int, count: int) -> void:
	var st: Dictionary = p.inventory[from]
	var d := gs.data.item(str(st["id"]))
	if to < p.inventory.size() and to != from:
		var other: Dictionary = p.inventory[to]
		if other["id"] == st["id"] and int(other.get("tier", 0)) == int(st.get("tier", 0)) and not other.has("charges"):
			var n := mini(d.max_stack - int(other["count"]), count)
			if n <= 0:
				return
			other["count"] = int(other["count"]) + n
			st["count"] = int(st["count"]) - n
			p.dirty_inv = true
			return
	if p.inventory.size() >= slots(p):
		gs.notice(p, "No free slot to split the stack.", "error")
		return
	var part := st.duplicate(true)            # keeps the tier and anything else the stack carries
	part["count"] = count
	st["count"] = int(st["count"]) - count
	p.inventory.insert(mini(to, p.inventory.size()), part)
	p.dirty_inv = true

# ---- money: coins in the backpack (D-060, shared/util/coins.gd) ---------------------------
func money(p: ServerPlayer) -> int:
	return Coins.total(p.inventory)

## Pays with backpack coins: the lowest coins first, a bigger coin is broken only when needed
## and the change comes back as coins. Returns "" or why it cannot (not enough, no room).
## Simulated on a copy first, then applied to the real backpack in place (other stacks keep
## their identity: the forge holds references to them).
## Everything the player can spend: coins carried plus the bank balance (D-061).
func funds(p: ServerPlayer) -> int:
	return money(p) + p.bank

## Pays with the coins carried first; what they do not cover comes from the bank balance
## (like classic NPC trades). Returns "" or why it cannot.
func pay(p: ServerPlayer, amount: int) -> String:
	if amount <= 0:
		return ""
	var carried := money(p)
	if carried >= amount:
		return pay_coins(p, amount)
	if carried + p.bank < amount:
		return "You do not have enough money."
	var why := pay_coins(p, carried)          # every coin carried (exact: no change)
	if why != "":
		return why
	p.bank -= amount - carried
	gs.notice(p, "%d gold were paid from your bank account." % (amount - carried), "info")
	return ""

## Pays with backpack coins only (deposits; pay() uses it first).
func pay_coins(p: ServerPlayer, amount: int) -> String:
	if amount <= 0:
		return ""
	if money(p) < amount:
		return "You do not have enough money."
	var plan := _pay_plan(p.inventory, amount)
	var sim: Array = p.inventory.duplicate(true)
	if not _apply_coins(sim, plan, slots(p)):
		return "You have no room for the change."
	_apply_coins(p.inventory, plan, slots(p))
	p.dirty_inv = true
	p.dirty_self = true
	return ""

## {take: {id: n}, give: {id: n}} for paying `amount` from the coins of `list`.
func _pay_plan(list: Array, amount: int) -> Dictionary:
	var need := amount
	var take := {}
	for id in Coins.IDS:
		if need <= 0:
			break
		var v: int = Coins.VALUE[id]
		var have := 0
		for st in list:
			if st["id"] == id:
				have += int(st["count"])
		var n := mini(have, ceili(need / float(v)))
		if n > 0:
			take[id] = n
			need -= n * v
	return {"take": take, "give": Coins.split(-need) if need < 0 else {}}

func _apply_coins(list: Array, plan: Dictionary, capacity: int) -> bool:
	for id in plan.get("take", {}):
		remove_from_list(list, id, int(plan["take"][id]))
	for id2 in plan.get("give", {}):
		if add_to_list(list, capacity, id2, int(plan["give"][id2])) > 0:
			return false
	return true

## Puts money in the backpack as the fewest coins. All or nothing: returns 0, or `amount`
## when it does not fit.
func add_money(p: ServerPlayer, amount: int) -> int:
	if amount <= 0:
		return 0
	var plan := {"give": Coins.split(amount)}
	var sim: Array = p.inventory.duplicate(true)
	if not _apply_coins(sim, plan, slots(p)):
		return amount
	_apply_coins(p.inventory, plan, slots(p))
	p.dirty_inv = true
	p.dirty_self = true
	return 0

## Money into the depot (deliveries: no slot limit there).
func money_to_depot(p: ServerPlayer, amount: int) -> void:
	var c := Coins.split(amount)
	for id in c:
		add_to_list(p.storage, 1 << 30, id, int(c[id]))
	p.dirty_inv = true

## Rewards: into the backpack, or the depot when the backpack is full (the player is told).
func give_money(p: ServerPlayer, amount: int) -> void:
	if add_money(p, amount) > 0:
		p.bank += amount
		p.dirty_self = true
		gs.notice(p, "Your backpack is full: %d gold went to your bank account." % amount, "info")

## Using a coin (D-061): a stack of 100 changes into 1 coin of the next value; a single
## Platinum or Crystal Mark breaks into 100 of the coin below. Returns "" or why not.
func use_coin(p: ServerPlayer, idx: int) -> String:
	var st: Dictionary = p.inventory[idx]
	var id := str(st["id"])
	var i := Coins.IDS.find(id)
	var up := int(st["count"]) >= 100 and i < Coins.IDS.size() - 1
	if not up and i == 0:
		return "Use 100 Gold Marks to change them into a Platinum Mark."
	var to: String = Coins.IDS[i + 1] if up else Coins.IDS[i - 1]
	var take := 100 if up else 1
	var give := 1 if up else 100
	var sim: Array = p.inventory.duplicate(true)
	_take_from_stack(sim, idx, take)
	if add_to_list(sim, slots(p), to, give) > 0:
		return "You have no room for the coins."
	_take_from_stack(p.inventory, idx, take)
	add_to_list(p.inventory, slots(p), to, give)
	p.dirty_inv = true
	p.dirty_self = true
	return ""

static func _take_from_stack(list: Array, idx: int, n: int) -> void:
	list[idx]["count"] = int(list[idx]["count"]) - n
	if int(list[idx]["count"]) <= 0:
		list.remove_at(idx)

func remove_from_list(list: Array, id: String, count: int) -> void:
	var left := count
	for i in range(list.size() - 1, -1, -1):
		if left <= 0:
			break
		if list[i]["id"] != id:
			continue
		var take := mini(left, int(list[i]["count"]))
		list[i]["count"] = int(list[i]["count"]) - take
		left -= take
		if int(list[i]["count"]) <= 0:
			list.remove_at(i)

func record_supply(p: ServerPlayer, id: String, n: int) -> void:
	var d := gs.data.item(id)
	p.hunt.supplies[id] = int(p.hunt.supplies.get(id, 0)) + n
	p.hunt.supply_cost += (d.price if d else 0) * n
	gs.hunt.party_record(p, "supply", n, id)

## Consumes one unit of equipped ammo; refills the slot from inventory when empty.
func consume_ammo(p: ServerPlayer) -> void:
	var st = p.equipment.get("ammo")
	if st == null:
		return
	var id: String = st["id"]
	st["count"] = int(st["count"]) - 1
	record_supply(p, id, 1)
	if int(st["count"]) <= 0:
		p.equipment.erase("ammo")
		for i in p.inventory.size():
			if p.inventory[i]["id"] == id:
				p.equipment["ammo"] = p.inventory[i]
				p.inventory.remove_at(i)
				break
	p.dirty_inv = true

# ---- use ---------------------------------------------------------------------------
func handle_use(p: ServerPlayer, msg: Dictionary) -> void:
	var idx := Proto.get_int(msg, "inv", -1)
	if idx < 0:
		var iid := Proto.get_str(msg, "item", 32)
		for i in p.inventory.size():
			if p.inventory[i]["id"] == iid:
				idx = i
				break
		if idx < 0:
			gs.notice(p, "You have none of those.", "error")
			return
	use_index(p, idx)

func use_index(p: ServerPlayer, idx: int) -> void:
	if idx < 0 or idx >= p.inventory.size():
		gs.anticheat(p, "use of invalid inventory index %d" % idx)
		return
	var st: Dictionary = p.inventory[idx]
	var d := gs.data.item(str(st["id"]))
	if d == null:
		return
	if Coins.is_coin(d.id):
		var why := use_coin(p, idx)
		if why != "":
			gs.notice(p, why, "error")
	elif d.type == "potion":
		_use_potion(p, idx, d)
	elif d.equip_slot() != "":
		gs.equipment.equip(p, idx)
	elif d.type == "training":
		gs.notice(p, "Stand next to a Training Dummy and tap it to train.")
	elif d.type == "container":
		wear_bag(p, idx)
	elif d.type == "cosmetic_token":
		var why2 := gs.cosmetics.use_token(p, idx)  # D-094: the cosmetic is unlocked, the token used up
		if why2 != "":
			gs.notice(p, why2, "error")
	elif d.type == "pet_token":
		var why := gs.pets.use_token(p, idx)     # D-094: the pet is unlocked, the token used up
		if why != "":
			gs.notice(p, why, "error")
	else:
		gs.notice(p, "You cannot use this item.")

func _use_potion(p: ServerPlayer, idx: int, d: Defs.ItemDefinition) -> void:
	if not p.is_alive():
		return
	if gs.now_ms < int(p.cooldowns.get("potion", 0)):
		gs.notice(p, "You are exhausted.", "error")
		return
	if p.level < d.level_req:
		gs.notice(p, "You need level %d to use this." % d.level_req, "error")
		return
	p.cooldowns["potion"] = gs.now_ms + gs.data.combat.potion_cooldown_ms
	var c := d.consumable
	if c.has("heal_hp"):
		gs.combat.heal(p, p, gs.rng.randi_range(int(c["heal_hp"][0]), int(c["heal_hp"][1])))
	if c.has("heal_mana"):
		var amt := gs.rng.randi_range(int(c["heal_mana"][0]), int(c["heal_mana"][1]))
		var real := mini(amt, p.max_mana - p.mana)
		p.mana += real
		gs.fx(p.map_id, "mana", p.id, p.id, real)
	p.dirty_self = true
	var st: Dictionary = p.inventory[idx]
	st["count"] = int(st["count"]) - 1
	if int(st["count"]) <= 0:
		p.inventory.remove_at(idx)
	record_supply(p, d.id, 1)
	p.dirty_inv = true
