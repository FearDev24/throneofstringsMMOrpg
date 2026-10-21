class_name BestiaryService
extends RefCounted
## Bestiary: every monster killed counts for each player who damaged it. Three stages per
## creature unlock its details (stats, then elemental weaknesses/resistances, then loot and
## where it lives); completing a creature awards charm points, spent on charms (CharmService). The thresholds depend on
## the creature's bestiary class (monsters.json "bestiary_class").

var gs: GameServer

## kills needed for stages 1, 2, 3 (complete) and the charm points for completing it
const CLASSES := {
	"harmless": {"stages": [5, 25, 50], "charms": 1},
	"easy": {"stages": [10, 50, 150], "charms": 5},
	"medium": {"stages": [10, 75, 250], "charms": 15},
	"hard": {"stages": [25, 150, 500], "charms": 25},
	"boss": {"stages": [1, 3, 5], "charms": 50},
}

func _init(p_gs: GameServer) -> void:
	gs = p_gs

static func class_of(m: Defs.MonsterDefinition) -> Dictionary:
	var c := m.bestiary_class if m.bestiary_class != "" else ("boss" if m.is_boss else "easy")
	return CLASSES.get(c, CLASSES["easy"])

static func stage_for(kills: int, stages: Array) -> int:
	var s := 0
	for t in stages:
		if kills >= int(t):
			s += 1
	return s

func on_kill(p: ServerPlayer, m: Defs.MonsterDefinition) -> void:
	var before := int(p.bestiary.get(m.id, 0))
	var after := before + 1
	p.bestiary[m.id] = after
	var cl := class_of(m)
	var s0 := stage_for(before, cl["stages"])
	var s1 := stage_for(after, cl["stages"])
	if s1 > s0:
		if s1 >= 3:
			p.charm_points += int(cl["charms"])
			gs.notice(p, "Bestiary completed: %s (+%d charm points)." % [m.name, int(cl["charms"])], "good")
			gs.pets.on_bestiary_complete(p, m)      # its miniature, as a pet (D-094)
		else:
			gs.notice(p, "Bestiary: you learned more about the %s (stage %d of 3)." % [m.name, s1], "good")

func send(p: ServerPlayer) -> void:
	var entries: Array = []
	for m in gs.data.monsters.values():
		var cl := class_of(m)
		var k := int(p.bestiary.get(m.id, 0))
		entries.append({"id": m.id, "kills": k, "stages": cl["stages"], "stage": stage_for(k, cl["stages"]), "charms": cl["charms"]})
	gs.send(p, {"t": Proto.S_BESTIARY, "entries": entries, "charm_points": p.charm_points, "charms": gs.charms.payload(p)})
	gs.tutorial.on_bestiary_opened(p)
