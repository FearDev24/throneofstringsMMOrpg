class_name MapInstance
extends RefCounted
## One loaded map: static tile flags, creature occupancy, objects, corpses, pathfinding.

var def: Defs.MapDefinition
var id := ""
var w := 0
var h := 0
var walk := PackedByteArray()
var pz := PackedByteArray()
## Tiles no monster may enter (D-084): map `monster_block` rects (a dungeon's entrance hall,
## a shortcut room) and every teleport tile. Like PZ, but players can fight there.
var nomon := PackedByteArray()
var block_proj := PackedByteArray()
var astar_player := AStarGrid2D.new()
var astar_monster := AStarGrid2D.new()   # PZ tiles are solid for monsters
var creatures := {}                       # id -> Creature
var players := {}                         # id -> ServerPlayer
var tile_index := {}                      # Vector2i -> Array[int] creature ids
var objects := {}                         # id -> WorldObject
var objects_at := {}                      # Vector2i -> WorldObject
var corpses := {}                         # id -> Corpse
var fields := {}                          # id -> Field (rune fields and barriers)
var fields_at := {}                       # Vector2i -> Field (damaging fields)
var barriers_at := {}                     # Vector2i -> Field (barriers block walking)
var teleports := {}                       # Vector2i -> {map, pos}
## Tiles a boss has marked and will hit (BossMechanics, D-087): Vector2i -> cast id. A player's
## automatic walking (chase, follow, click-to-walk) never steps into them; keys still can.
var danger := {}
var net_dirty := {}                       # entity id -> true (pending replication)
var net_removed: Array[int] = []

func _init(d: Defs.MapDefinition, data: GameData) -> void:
	def = d
	id = d.id
	w = d.width
	h = d.height
	walk.resize(w * h); pz.resize(w * h); block_proj.resize(w * h); nomon.resize(w * h)
	for r in d.monster_block:
		if r is Array and r.size() == 4:
			for yy in range(int(r[1]), int(r[3]) + 1):
				for xx in range(int(r[0]), int(r[2]) + 1):
					if xx >= 0 and yy >= 0 and xx < w and yy < h:
						nomon[yy * w + xx] = 1
	for t in d.teleports:
		var tq := GridUtil.arr_to_v2i(t.get("pos"))
		if tq.x >= 0 and tq.y >= 0 and tq.x < w and tq.y < h:
			nomon[tq.y * w + tq.x] = 1
	for a in [astar_player, astar_monster]:
		a.region = Rect2i(0, 0, w, h)
		a.cell_size = Vector2(1, 1)
		# 8-directional paths; no corner-cutting past walls/creatures. Diagonal cost (~1.41)
		# matches the slower diagonal step (diagonal_step_multiplier).
		a.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		a.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		a.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		a.update()
	for y in h:
		var row: String = d.rows[y] if y < d.rows.size() else ""
		for x in w:
			var t := data.tile_for_symbol(row[x] if x < row.length() else " ")
			var i := y * w + x
			walk[i] = 1 if t.walkable else 0
			pz[i] = 1 if t.pz or data.extra_pz(d.id, Vector2i(x, y)) else 0
			block_proj[i] = 1 if t.blocks_projectile else 0
			if not t.walkable:
				astar_player.set_point_solid(Vector2i(x, y), true)
				astar_monster.set_point_solid(Vector2i(x, y), true)
			elif pz[i] == 1 or nomon[i] == 1:
				astar_monster.set_point_solid(Vector2i(x, y), true)
	for t in d.teleports:
		teleports[GridUtil.arr_to_v2i(t.get("pos"))] = {"map": str(t.get("to_map", "")), "pos": GridUtil.arr_to_v2i(t.get("to_pos"))}

func in_bounds(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < w and p.y < h

func is_walkable(p: Vector2i) -> bool:
	return in_bounds(p) and walk[p.y * w + p.x] == 1 and not objects_at.has(p) and not barriers_at.has(p)

func is_pz(p: Vector2i) -> bool:
	return in_bounds(p) and pz[p.y * w + p.x] == 1

## A tile monsters never enter: protection zones, `monster_block` areas and teleports (D-084).
func monster_barred(p: Vector2i) -> bool:
	return in_bounds(p) and (pz[p.y * w + p.x] == 1 or nomon[p.y * w + p.x] == 1)

func blocks_projectile(p: Vector2i) -> bool:
	if not in_bounds(p) or block_proj[p.y * w + p.x] == 1:
		return true
	var b = barriers_at.get(p)
	return b != null and b.blocks_projectiles

func add_field(f: WorldEntities.Field) -> void:
	fields[f.id] = f
	if f.barrier:
		barriers_at[f.pos] = f
		astar_player.set_point_solid(f.pos, true)
		astar_monster.set_point_solid(f.pos, true)
	else:
		fields_at[f.pos] = f
	net_dirty[f.id] = true

func remove_field(f: WorldEntities.Field) -> void:
	fields.erase(f.id)
	if f.barrier:
		barriers_at.erase(f.pos)
		var i := f.pos.y * w + f.pos.x
		if walk[i] == 1 and not objects_at.has(f.pos):
			astar_player.set_point_solid(f.pos, false)
			if pz[i] == 0 and nomon[i] == 0:
				astar_monster.set_point_solid(f.pos, false)
	elif fields_at.get(f.pos) == f:
		fields_at.erase(f.pos)
	net_dirty.erase(f.id)
	net_removed.append(f.id)

func add_object(o: WorldEntities.WorldObject) -> void:
	objects[o.id] = o
	objects_at[o.pos] = o
	astar_player.set_point_solid(o.pos, true)
	astar_monster.set_point_solid(o.pos, true)

# ---- occupancy ----------------------------------------------------------------
func add_creature(c: Creature) -> void:
	creatures[c.id] = c
	if c.is_player():
		players[c.id] = c
	_index_add(c.pos, c.id)
	net_dirty[c.id] = true

func remove_creature(c: Creature) -> void:
	creatures.erase(c.id)
	players.erase(c.id)
	_index_remove(c.pos, c.id)
	net_dirty.erase(c.id)
	net_removed.append(c.id)

func move_creature(c: Creature, to: Vector2i) -> void:
	_index_remove(c.pos, c.id)
	c.pos = to
	_index_add(to, c.id)
	net_dirty[c.id] = true

func _index_add(p: Vector2i, cid: int) -> void:
	if not tile_index.has(p):
		tile_index[p] = []
	tile_index[p].append(cid)

func _index_remove(p: Vector2i, cid: int) -> void:
	var a = tile_index.get(p)
	if a:
		a.erase(cid)
		if a.is_empty():
			tile_index.erase(p)

func creatures_at(p: Vector2i) -> Array:
	var out: Array = []
	for cid in tile_index.get(p, []):
		var c = creatures.get(cid)
		if c:
			out.append(c)
	return out

## Movement blocking rules: monsters/NPCs block everyone; players only block monsters.
func is_blocked_for(mover: Creature, p: Vector2i) -> bool:
	if not is_walkable(p):
		return true
	if mover.is_monster() and monster_barred(p):
		return true
	if mover is ServerMonster and fields_at.has(p) and not SpellService.can_enter_field(mover, fields_at[p]):
		return true                      # classic: only immune / field-walkers / enraged monsters step in
	for c in creatures_at(p):
		if c.id == mover.id or not c.is_alive():
			continue
		if c.is_player() and mover.is_player():
			continue
		return true
	return false

func has_los(a: Vector2i, b: Vector2i) -> bool:
	for p in GridUtil.line(a, b):
		if p == a or p == b:
			continue
		if blocks_projectile(p):
			return false
	return true

## A* on the static grid. `avoid` tiles (e.g. other creatures) are treated as solid for this
## query only, so paths go AROUND blockers instead of queueing behind them. Path excludes `from`.
func find_path(for_monster: bool, from: Vector2i, to: Vector2i, max_len := 60, avoid: Array = []) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not in_bounds(from) or not in_bounds(to):
		return out
	var a := astar_monster if for_monster else astar_player
	var toggled: Array[Vector2i] = []
	for q in avoid:
		if q != from and q != to and in_bounds(q) and not a.is_point_solid(q):
			a.set_point_solid(q, true)
			toggled.append(q)
	out = _astar(a, from, to, max_len)
	for q in toggled:
		a.set_point_solid(q, false)
	return out

func _astar(a: AStarGrid2D, from: Vector2i, to: Vector2i, max_len: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var solid_to := a.is_point_solid(to)
	if solid_to:
		# Aim for the goal anyway (e.g. a creature standing on an object-free tile we cannot enter).
		var ids := a.get_id_path(from, to, true)
		for i in range(1, ids.size()):
			out.append(ids[i])
	else:
		var ids2 := a.get_id_path(from, to, true)
		for i in range(1, ids2.size()):
			out.append(ids2[i])
	if out.size() > max_len:
		out.resize(max_len)
	return out

func find_free_tile_near(p: Vector2i, radius: int, for_monster: bool, rng: RandomNumberGenerator, mover: Creature = null) -> Vector2i:
	var candidates: Array[Vector2i] = []
	for yy in range(p.y - radius, p.y + radius + 1):
		for xx in range(p.x - radius, p.x + radius + 1):
			var q := Vector2i(xx, yy)
			if not is_walkable(q) or teleports.has(q):
				continue
			if for_monster and monster_barred(q):
				continue
			var occupied := false
			for c in creatures_at(q):
				if c.is_alive() and (mover == null or c.id != mover.id):
					occupied = true
					break
			if not occupied:
				candidates.append(q)
	if candidates.is_empty():
		return Vector2i(-1, -1)
	if rng == null:
		candidates.sort_custom(func(a, b): return GridUtil.dist(a, p) < GridUtil.dist(b, p))
		return candidates[0]
	return candidates[rng.randi_range(0, candidates.size() - 1)]

func players_within(p: Vector2i, radius: int) -> Array:
	var out: Array = []
	for pl in players.values():
		if GridUtil.dist(pl.pos, p) <= radius:
			out.append(pl)
	return out
