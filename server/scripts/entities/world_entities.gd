class_name WorldEntities
extends RefCounted
## Small non-creature world entities: NPCs, interactive objects and corpses.

class ServerNpc extends Creature:
	var def: Defs.NpcDefinition
	var home := Vector2i.ZERO          # spawn tile: the NPC strolls around it
	var next_wander_at := 0
	func _init(d: Defs.NpcDefinition = null) -> void:
		kind = Kind.NPC
		if d:
			def = d
			name = d.name
			sprite = d.sprite
			max_hp = 100
			hp = 100
	func net_state() -> Dictionary:
		var s := super.net_state()
		s["npc"] = def.id if def else ""
		return s

## Interactive map object: training_dummy | training_statue | depot | forge | boss_lever, and
## the dungeon objects of DungeonService (D-084): sign, altar, mechanism, seal, gate, portal.
## Blocks movement. `props` = the map entry's other keys (key, sprite, name, text...).
class WorldObject extends RefCounted:
	var id := 0
	var type := ""
	var map_id := ""
	var pos := Vector2i.ZERO
	var props := {}
	func net_state() -> Dictionary:
		var s := {"id": id, "k": "o", "n": str(props.get("name", type.capitalize())), "s": str(props.get("sprite", type)), "sz": 16,
			"x": pos.x, "y": pos.y, "hp": 100, "fl": false, "st": 0, "obj": type}
		if props.has("key"):
			s["key"] = str(props["key"])
		return s

## Rune field (fire/energy/venom: hurts monsters standing on it) or barrier (arcane wall /
## bramble growth: blocks walking, the wall also blocks missiles). Expires by itself.
class Field extends RefCounted:
	var id := 0
	var map_id := ""
	var pos := Vector2i.ZERO
	var barrier := false
	var name := ""
	var sprite := ""
	var element := "fire"
	var damage := [0, 0]
	var tick_ms := 2000
	var until := 0
	var owner_id := 0
	var blocks_projectiles := false
	var next_hit := {}             # creature id -> ms
	func net_state() -> Dictionary:
		return {"id": id, "k": "f", "n": name, "s": sprite, "sz": 16, "x": pos.x, "y": pos.y,
			"hp": 100, "fl": false, "st": 0, "bar": barrier}

## Temporary corpse holding server-rolled loot.
class Corpse extends RefCounted:
	var id := 0
	var map_id := ""
	var pos := Vector2i.ZERO
	var monster_id := ""
	var monster_name := ""
	var size_px := 16
	var items: Array = []           # [{id, count}]
	var gold := 0
	var owners: Array = []          # player ids allowed during the owner window
	var owner_until := 0
	var expire_at := 0
	func net_state() -> Dictionary:
		return {"id": id, "k": "c", "n": "Dead " + monster_name, "s": "corpse_32" if size_px > 16 else "corpse",
			"sz": size_px, "x": pos.x, "y": pos.y, "hp": 0, "fl": false, "st": 0,
			"empty": items.is_empty() and gold == 0}
	func can_loot(player_id: int, now_ms: int) -> bool:
		return now_ms >= owner_until or owners.has(player_id)
