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

func reset(now_ms: int) -> void:
	started_ms = now_ms
	xp = 0; kills = {}; loot = {}; loot_value = 0; gold_looted = 0
	supplies = {}; supply_cost = 0; damage_dealt = 0; damage_taken = 0; healing = 0; deaths = 0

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
	}
