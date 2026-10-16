class_name HuntStats
extends RefCounted
## One Hunt Analyzer session (per player, or per party member inside a party session).

var started_ms := 0
var xp := 0
var kills := {}              # monster name -> count
var loot := {}               # item id -> count
var loot_value := 0
var gold_looted := 0
var supplies := {}           # item id -> count
var supply_cost := 0
var damage_dealt := 0
var damage_taken := 0
var healing := 0
var deaths := 0
# lot L7 (docs/tibia_reference): damage and healing per minute, and the valuable drops
const DROP_VALUE := 300            # an item worth at least this much (each) is a notable drop
const MAX_DROPS := 20
const MINUTES := 30                # per-minute history kept
var dmg_min := {}                  # minute index since the session start -> damage dealt
var heal_min := {}                 # minute index -> healing done
var drops: Array = []              # [{id, n, at (ms into the session)}], newest last

func reset(now_ms: int) -> void:
	started_ms = now_ms
	xp = 0; kills = {}; loot = {}; loot_value = 0; gold_looted = 0
	supplies = {}; supply_cost = 0; damage_dealt = 0; damage_taken = 0; healing = 0; deaths = 0
	dmg_min = {}; heal_min = {}; drops = []

func _minute(now_ms: int) -> int:
	return elapsed_ms(now_ms) / 60000

func add_damage(now_ms: int, amount: int) -> void:
	var m := _minute(now_ms)
	dmg_min[m] = int(dmg_min.get(m, 0)) + amount
	dmg_min.erase(m - MINUTES)

func add_healing(now_ms: int, amount: int) -> void:
	var m := _minute(now_ms)
	heal_min[m] = int(heal_min.get(m, 0)) + amount
	heal_min.erase(m - MINUTES)

func note_drop(now_ms: int, id: String, n: int, value_each: int) -> void:
	if value_each < DROP_VALUE:
		return
	drops.append({"id": id, "n": n, "at": elapsed_ms(now_ms)})
	if drops.size() > MAX_DROPS:
		drops.pop_front()

## The last `count` minutes (oldest first; the current one is still filling) and the best full one.
func _series(buckets: Dictionary, now_ms: int, count := 10) -> Array:
	var cur := _minute(now_ms)
	var out: Array = []
	for m in range(maxi(0, cur - count + 1), cur + 1):
		out.append(int(buckets.get(m, 0)))
	return out

func _best(buckets: Dictionary, now_ms: int) -> int:
	var cur := _minute(now_ms)
	var best := 0
	for m in buckets:
		if int(m) < cur:
			best = maxi(best, int(buckets[m]))
	return best

func elapsed_ms(now_ms: int) -> int:
	return maxi(0, now_ms - started_ms)

func per_hour(value: float, now_ms: int) -> int:
	var hours := elapsed_ms(now_ms) / 3600000.0
	if hours <= 0.0:
		return 0
	return int(round(value / maxf(hours, 1.0 / 60.0)))  # at least one minute of sample

func balance() -> int:
	return loot_value + gold_looted - supply_cost

func kill_count() -> int:
	var n := 0
	for k in kills:
		n += int(kills[k])
	return n

func to_dict(now_ms: int) -> Dictionary:
	return {
		"elapsed_ms": elapsed_ms(now_ms), "xp": xp, "xp_h": per_hour(xp, now_ms),
		"kills": kills.duplicate(), "kill_count": kill_count(), "loot": loot.duplicate(),
		"loot_value": loot_value, "gold": gold_looted, "supplies": supplies.duplicate(),
		"supply_cost": supply_cost, "balance": balance(), "balance_h": per_hour(balance(), now_ms),
		"damage_dealt": damage_dealt, "damage_taken": damage_taken, "healing": healing, "deaths": deaths,
		"dpm": _series(dmg_min, now_ms), "hpm": _series(heal_min, now_ms),
		"best_dpm": _best(dmg_min, now_ms), "best_hpm": _best(heal_min, now_ms), "drops": drops.duplicate(true),
	}
