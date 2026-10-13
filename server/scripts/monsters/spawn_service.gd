class_name SpawnService
extends RefCounted
## Spawn zones and respawn. A dead monster frees its slot; after respawn_seconds the
## slot respawns, unless a player is within the block radius of the spawn point
## (it waits until the area is free).

class Slot extends RefCounted:
	var monster_id := 0
	var respawn_at := 0
	var spawned_once := false
	var blocked := false

class SpawnPoint extends RefCounted:
	var def: Defs.SpawnDefinition
	var map_id := ""
	var slots: Array = []

var gs: GameServer
var points := {}              # spawn id -> SpawnPoint
var _by_monster := {}         # monster id -> [SpawnPoint, Slot]
var _next_check := 0

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func setup() -> void:
	for mid in gs.data.maps:
		for sd in gs.data.maps[mid].spawns:
			var sp := SpawnPoint.new()
			sp.def = sd
			sp.map_id = mid
			for i in sd.count:
				sp.slots.append(Slot.new())
			points[sd.id] = sp

func radius_of(spawn_id: String) -> int:
	var sp: SpawnPoint = points.get(spawn_id)
	return sp.def.radius if sp else 3

func block_radius(sp: SpawnPoint) -> int:
	return sp.def.block_radius if sp.def.block_radius >= 0 else gs.data.combat.respawn_block_radius_tiles

func tick() -> void:
	if gs.now_ms < _next_check:
		return
	_next_check = gs.now_ms + 500
	for sp in points.values():
		for slot in sp.slots:
			if slot.monster_id == 0 and gs.now_ms >= slot.respawn_at:
				_try_spawn(sp, slot)

func _try_spawn(sp: SpawnPoint, slot: Slot) -> void:
	var map := gs.world.get_map(sp.map_id)
	var mdef: Defs.MonsterDefinition = gs.data.monsters.get(sp.def.monster)
	if map == null or mdef == null:
		return
	var br := block_radius(sp)
	if slot.spawned_once and not map.players_within(sp.def.center, br).is_empty():
		slot.blocked = true
		return
	var tile := map.find_free_tile_near(sp.def.center, sp.def.radius, true, gs.rng)
	if tile.x < 0:
		return
	if slot.spawned_once and not map.players_within(tile, 2).is_empty():
		return
	var mon := ServerMonster.new(mdef)
	mon.spawn_id = sp.def.id
	mon.spawn_pos = tile
	mon.chase = chase_profile(mdef, sp.def, gs.data.maps.get(sp.map_id))
	gs.world.add_monster(mon, sp.map_id, tile)
	slot.monster_id = mon.id
	slot.spawned_once = true
	slot.blocked = false
	_by_monster[mon.id] = [sp, slot]

func on_monster_died(m: ServerMonster) -> void:
	var e = _by_monster.get(m.id)
	if e == null:
		return
	_by_monster.erase(m.id)
	var sp: SpawnPoint = e[0]
	var slot: Slot = e[1]
	slot.monster_id = 0
	slot.respawn_at = gs.now_ms + sp.def.respawn_seconds * 1000

## Pursuit profile of a monster (D-084): the spawn's keys win over the creature's, the
## creature's over the map's. Keys: lose_distance (tiles), give_up_ms, max_chase (tiles from
## its spawn). Empty = the classic chase.
static func chase_profile(mdef: Defs.MonsterDefinition, sd: Defs.SpawnDefinition, md: Defs.MapDefinition) -> Dictionary:
	var out := {}
	for src in [md.chase if md else {}, mdef.chase, sd.chase if sd else {}]:
		for k in src:
			out[k] = src[k]
	return out

## Admin/dev helper: spawns a monster outside any spawn zone.
func spawn_free(monster_id: String, map_id: String, pos: Vector2i) -> ServerMonster:
	var mdef: Defs.MonsterDefinition = gs.data.monsters.get(monster_id)
	var map := gs.world.get_map(map_id)
	if mdef == null or map == null:
		return null
	var tile := map.find_free_tile_near(pos, 3, true, null)
	if tile.x < 0:
		return null
	var mon := ServerMonster.new(mdef)
	mon.spawn_pos = tile
	mon.chase = chase_profile(mdef, null, map.def)
	gs.world.add_monster(mon, map_id, tile)
	return mon

## Test/dev helper: forces all due respawns to be evaluated now.
func force_check() -> void:
	_next_check = 0
	tick()
