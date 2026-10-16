class_name LootService
extends RefCounted
## Corpses and loot. Rolls happen on the server when a monster dies; the killer (or
## their party) gets a short exclusive window. Quick-loot is only a convenience: every
## take is validated here (range, ownership, inventory space).

var gs: GameServer
var _next_check := 0

func _init(p_gs: GameServer) -> void:
	gs = p_gs

## `item_mult` scales every item chance (Magpie charm, D-045). An entry with "quest" drops
## only while the corpse's owner has that quest active (D-084: quest papers, no junk later).
func roll(table_id: String, item_mult := 1.0, owner: ServerPlayer = null) -> Dictionary:
	var out := {"gold": 0, "items": []}
	var lt: Defs.LootTableDefinition = gs.data.loot_tables.get(table_id)
	if lt == null:
		return out
	if gs.rng.randf() < lt.gold_chance:
		out["gold"] = gs.rng.randi_range(int(lt.gold[0]), int(lt.gold[1]))
	for e in lt.entries:
		if e.has("quest") and (owner == null or gs.quests.state_of(owner, str(e["quest"])) != "active"):
			continue
		if gs.rng.randf() < float(e.get("chance", 0.0)) * item_mult:
			out["items"].append({"id": str(e["item"]), "count": gs.rng.randi_range(int(e.get("min", 1)), int(e.get("max", 1)))})
	return out

func create_corpse(m: ServerMonster) -> WorldEntities.Corpse:
	var c := WorldEntities.Corpse.new()
	c.id = gs.world.new_id()
	c.map_id = m.map_id
	c.pos = m.pos
	c.monster_id = m.def.id
	c.monster_name = m.def.name
	c.size_px = m.def.size
	c.expire_at = gs.now_ms + gs.data.combat.corpse_lifetime_ms
	c.owner_until = gs.now_ms + gs.data.combat.loot_owner_window_ms
	# Owner = top damage dealer (and their whole party).
	var top: ServerPlayer = null
	var top_dmg := -1
	for pid in m.damage_by_player:
		var p := gs.world.get_player(pid)
		if p and int(m.damage_by_player[pid]) > top_dmg:
			top = p
			top_dmg = int(m.damage_by_player[pid])
	# the owner's Magpie charm on this creature fills the corpse a little more
	var bonus := gs.charms.loot_bonus(top, m.def.id)
	var mult := float(bonus["item_mult"])
	if m.def.is_boss:
		mult *= gs.bosses.loot_mult(top, m.def.id)   # Bosstiary stage of the corpse's owner
	var r := roll(m.def.loot_table, mult, top)
	# gold drops as coins (items, D-060) at the top of the corpse, in the fewest coins: a boss's
	# 650 gold is 6 Platinum Marks and 50 Gold Marks, not 7 slots of Gold Marks (D-068)
	var coins := int(round(int(r["gold"]) * float(bonus["gold_mult"])))
	c.gold = 0
	c.items = Coins.stacks(Coins.split(coins)) + r["items"]
	gs.forge.fury_loot(m, c.items)             # furious creature: thread knots
	gs.tutorial.add_practice_loot(m, c.items)
	if top:
		var members := gs.party.online_members(top)
		if members.is_empty():
			c.owners = [top.id]
		else:
			for mem in members:
				c.owners.append(mem.id)
		var text := "Loot of %s: %s" % [m.def.name, describe(c.gold, c.items)]
		if members.is_empty():
			gs.send(top, {"t": Proto.S_MSG, "ch": "loot", "from": "", "text": text})
		else:
			gs.party.channel_system(gs.party.party_of(top), text)
		if m.def.is_boss:
			gs.log.info("loot", "boss corpse %s owner=%s: %s" % [m.def.name, top.name, text])
	gs.world.add_corpse(c)
	return c

func describe(gold: int, items: Array) -> String:
	var parts: PackedStringArray = []
	gold += Coins.total(items)                # coins in a corpse read as "N gold"
	if gold > 0:
		parts.append("%d gold" % gold)
	for it in items:
		if Coins.is_coin(str(it["id"])):
			continue
		var d := gs.data.item(str(it["id"]))
		var nm := d.name if d else str(it["id"])
		parts.append(("%d %s" % [int(it["count"]), nm]) if int(it["count"]) > 1 else nm)
	return "nothing" if parts.is_empty() else ", ".join(parts)

func _check_access(p: ServerPlayer, c: WorldEntities.Corpse, rng: int) -> String:
	if c == null or c.map_id != p.map_id:
		return "There is nothing to loot here."
	if GridUtil.dist(c.pos, p.pos) > rng:
		return "You are too far away."
	if not c.can_loot(p.id, gs.now_ms):
		return "You are not allowed to loot this yet."
	return ""

func open_corpse(p: ServerPlayer, corpse_id: int) -> void:
	var c: WorldEntities.Corpse = gs.world.corpses.get(corpse_id)
	var why := _check_access(p, c, gs.data.combat.loot_range)
	if why != "":
		gs.notice(p, why, "error")
		return
	p.open_corpse_id = corpse_id
	_send_corpse(p, c)

func _send_corpse(p: ServerPlayer, c: WorldEntities.Corpse) -> void:
	gs.send(p, {"t": Proto.S_CORPSE, "id": c.id, "name": "Dead " + c.monster_name, "gold": c.gold, "items": c.items.duplicate(true)})

## index: -1 = everything, -2 = gold only, >= 0 = one item stack.
func take(p: ServerPlayer, corpse_id: int, index: int) -> Dictionary:
	var c: WorldEntities.Corpse = gs.world.corpses.get(corpse_id)
	var why := _check_access(p, c, gs.data.combat.loot_range)
	if why != "":
		gs.notice(p, why, "error")
		return {}
	var got := _take(p, c, index)
	if p.open_corpse_id == c.id:
		_send_corpse(p, c)
	return got

func _take(p: ServerPlayer, c: WorldEntities.Corpse, index: int) -> Dictionary:
	var got := {"gold": 0, "items": [], "full": false}
	if index >= c.items.size() or index < -2:
		gs.anticheat(p, "corpse take invalid index %d" % index)
		return got
	if c.gold > 0 and index < 0:              # a corpse holding plain gold (tests, old code): taken as coins
		c.items = Coins.stacks({Coins.GOLD: c.gold}) + c.items
		c.gold = 0
	# -1 = everything, -2 = only the coins, >= 0 = one stack
	var i := 0 if index < 0 else index
	while i < c.items.size():
		var it: Dictionary = c.items[i]
		var id := str(it["id"])
		if index == -2 and not Coins.is_coin(id):
			i += 1
			continue
		if index == -1 and not wanted(p, id):          # the loot filter (D-074): left in the corpse
			i += 1
			continue
		var want := int(it["count"])
		var left := gs.inventory.add_item(p, id, want)
		var taken := want - left
		if taken > 0:
			if Coins.is_coin(id):              # money: counted as gold looted, not as an item
				var v := int(Coins.VALUE[id]) * taken
				got["gold"] = int(got["gold"]) + v
				p.hunt.gold_looted += v
				gs.hunt.party_record(p, "gold", v)
			else:
				got["items"].append({"id": id, "count": taken})
				var d := gs.data.item(id)
				p.hunt.loot[id] = int(p.hunt.loot.get(id, 0)) + taken
				p.hunt.loot_value += (d.value if d else 0) * taken
				p.hunt.note_drop(gs.now_ms, id, taken, d.value if d else 0)
				gs.hunt.party_record(p, "loot", taken, id)
		if left > 0:
			it["count"] = left
			got["full"] = true
			i += 1
		else:
			c.items.remove_at(i)
		if index >= 0:
			break
	p.dirty_inv = true
	p.dirty_self = true
	gs.world.mark_dirty(c)
	if got["full"]:
		gs.notice(p, "Your inventory is full.", "error")
	return got

# ---- loot filter (D-074): like the classic quick-loot lists ------------------------------
## "skip": everything but the listed items; "only": only the listed items; "off": everything.
## Money is always taken. Taking one stack by hand ignores the filter.
const FILTER_MAX := 100

func wanted(p: ServerPlayer, id: String) -> bool:
	if Coins.is_coin(id):
		return true
	var mode := str(p.loot_filter.get("mode", "off"))
	var listed: bool = p.loot_filter.get("items", []).has(id)
	if mode == "skip":
		return not listed
	if mode == "only":
		return listed
	return true

func handle_filter(p: ServerPlayer, m: Dictionary) -> void:
	var items: Array = p.loot_filter.get("items", [])
	match Proto.get_str(m, "op", 8):
		"add":
			var id := Proto.get_str(m, "item", 40)
			if gs.data.item(id) == null or Coins.is_coin(id):
				gs.anticheat(p, "loot filter item"); return
			if items.size() >= FILTER_MAX:
				gs.notice(p, "The loot list is full (%d items)." % FILTER_MAX, "error"); return
			if not items.has(id):
				items.append(id)
		"remove":
			items.erase(Proto.get_str(m, "item", 40))
		"clear":
			items.clear()
		"mode":
			var mode := Proto.get_str(m, "mode", 8)
			if not mode in ["off", "skip", "only"]:
				gs.anticheat(p, "loot filter mode"); return
			p.loot_filter["mode"] = mode
		"get":
			pass
		_:
			gs.anticheat(p, "loot filter op"); return
	p.loot_filter["items"] = items
	gs.send(p, {"t": Proto.S_LOOT_FILTER, "mode": p.loot_filter["mode"], "items": items.duplicate(), "max": FILTER_MAX})

func quick_loot(p: ServerPlayer) -> Dictionary:
	var total := {"gold": 0, "items": [], "corpses": 0}
	var rng := gs.data.combat.quick_loot_range
	for c in gs.world.get_map(p.map_id).corpses.values():
		if _check_access(p, c, rng) != "":
			continue
		if c.gold == 0 and c.items.is_empty():
			continue
		var got := _take(p, c, -1)
		if p.open_corpse_id == c.id:
			_send_corpse(p, c)          # an open loot window shows what is left
		total["gold"] += int(got.get("gold", 0))
		total["items"].append_array(got.get("items", []))
		total["corpses"] += 1
	if total["corpses"] == 0:
		gs.notice(p, "No lootable corpse nearby.")
	else:
		gs.notice(p, "Looted: %s" % describe(int(total["gold"]), total["items"]), "loot")
	return total

func tick() -> void:
	if gs.now_ms < _next_check:
		return
	_next_check = gs.now_ms + 1000
	for c in gs.world.corpses.values():
		if gs.now_ms >= c.expire_at:
			gs.world.remove_corpse(c)
