class_name Coins
extends RefCounted
## Money is an item (docs/MONEY.md, D-060): Gold, Platinum and Crystal Marks live in the
## backpack, take a slot each stack (up to 100 per stack) and are changed by a banker:
## 100 Gold Marks = 1 Platinum Mark, 100 Platinum Marks = 1 Crystal Mark.

const GOLD := "gold_mark"
const PLATINUM := "platinum_mark"
const CRYSTAL := "crystal_mark"
const IDS := [GOLD, PLATINUM, CRYSTAL]                  # low to high
const VALUE := {GOLD: 1, PLATINUM: 100, CRYSTAL: 10000}
const STACK := 100

static func is_coin(id: String) -> bool:
	return VALUE.has(id)

## Value (in gold) of the coins in a list of stacks.
static func total(list: Array) -> int:
	var t := 0
	for st in list:
		var id := str(st.get("id", ""))
		if VALUE.has(id):
			t += int(VALUE[id]) * int(st.get("count", 0))
	return t

## Fewest coins worth `amount`: {crystal_mark: n, platinum_mark: n, gold_mark: n}.
static func split(amount: int) -> Dictionary:
	var out := {}
	var left := maxi(0, amount)
	for i in range(IDS.size() - 1, -1, -1):
		var v: int = VALUE[IDS[i]]
		var n := left / v
		if n > 0:
			out[IDS[i]] = n
			left -= n * v
	return out

## Stacks (at most STACK coins each) for coin counts.
static func stacks(counts: Dictionary) -> Array:
	var out: Array = []
	for id in IDS:
		var n := int(counts.get(id, 0))
		while n > 0:
			var c := mini(n, STACK)
			out.append({"id": id, "count": c})
			n -= c
	return out

## Replaces the coins of a list with the fewest coins worth `amount` (tests and the old-save
## migration only: in play, coins change only by paying, receiving and the banker).
static func set_total(list: Array, amount: int) -> void:
	for i in range(list.size() - 1, -1, -1):
		if is_coin(str(list[i].get("id", ""))):
			list.remove_at(i)
	list.append_array(stacks(split(amount)))
