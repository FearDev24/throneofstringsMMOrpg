extends TestCase
## Splitting stacks (lot L5, docs/tibia_reference): C_INV_MOVE with a count moves only that many,
## merging onto the same item or opening a new stack in a free slot; never more items than before.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _total(p: ServerPlayer, id: String) -> int:
	var n := 0
	for st in p.inventory:
		if str(st["id"]) == id:
			n += int(st["count"])
	return n

func _move(p: ServerPlayer, from: int, to: int, count: int) -> void:
	tw.send(p, {"t": Proto.C_INV_MOVE, "from": from, "to": to, "count": count})

func test_split_into_a_new_slot_keeps_the_total() -> void:
	var p := tw.spawn_player("Splitter")
	p.inventory.clear()
	p.inventory.append({"id": "health_potion", "count": 50})
	_move(p, 0, 9999, 20)
	assert_eq(p.inventory.size(), 2, "a new stack")
	assert_eq(int(p.inventory[0]["count"]), 30)
	assert_eq(int(p.inventory[1]["count"]), 20)
	assert_eq(_total(p, "health_potion"), 50, "nothing created or lost")

func test_split_onto_the_same_item_merges_up_to_the_stack_limit() -> void:
	var p := tw.spawn_player("Merger")
	p.inventory.clear()
	var maxs := GameData.get_instance().item("health_potion").max_stack
	p.inventory.append({"id": "health_potion", "count": 40})
	p.inventory.append({"id": "health_potion", "count": maxs - 5})
	_move(p, 0, 1, 30)
	assert_eq(int(p.inventory[1]["count"]), maxs, "filled to the limit")
	assert_eq(int(p.inventory[0]["count"]), 35, "only 5 moved")
	assert_eq(_total(p, "health_potion"), 40 + maxs - 5)

func test_no_room_no_charges_and_whole_stack() -> void:
	var p := tw.spawn_player("Packed")
	p.inventory.clear()
	var cap := tw.gs.inventory.slots(p)
	p.inventory.append({"id": "health_potion", "count": 10})
	for i in cap - 1:
		p.inventory.append({"id": "arrow", "count": 1})
	tw.clear_msgs()
	_move(p, 0, 9999, 4)
	assert_eq(int(p.inventory[0]["count"]), 10, "full backpack: nothing split")
	assert_eq(str(tw.last(p, Proto.S_NOTICE)["text"]), "No free slot to split the stack.")
	p.inventory.clear()
	p.inventory.append({"id": "health_potion", "count": 10, "charges": 3})
	_move(p, 0, 9999, 4)
	assert_eq(p.inventory.size(), 1, "items with charges never split")
	p.inventory.clear()
	p.inventory.append({"id": "health_potion", "count": 10})
	p.inventory.append({"id": "arrow", "count": 5})
	_move(p, 0, 1, 10)
	assert_eq(p.inventory.size(), 2, "the whole stack: a plain move")
	assert_eq(_total(p, "health_potion"), 10)

func test_a_split_keeps_the_tier() -> void:
	var p := tw.spawn_player("Tiered")
	p.inventory.clear()
	p.inventory.append({"id": "health_potion", "count": 6, "tier": 2})
	_move(p, 0, 9999, 2)
	assert_eq(int(p.inventory[1].get("tier", 0)), 2, "the new stack keeps the tier")
