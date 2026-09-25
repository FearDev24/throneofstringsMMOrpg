class_name InterestService
extends RefCounted
## Area of interest and delta replication (docs/PERFORMANCE.md, D-043).
##
## Each client only hears about the creatures, corpses and fields inside a box around its
## character (config `aoi_half_w` / `aoi_half_h`; static map objects are always sent). The
## box is centred on the character's position snapped to a QUANT-tile grid and grown by
## QUANT / 2, so it always contains the exact box around the character, and the full scan
## for entities entering or leaving runs only when that snapped centre changes (every few
## steps) instead of on every step. Entities leave only past `aoi_margin` (hysteresis).
##
## Protocol v2 clients get only the changed fields (`ent_upd` entries with "id" + changed
## keys, null = key removed) and partial `self` payloads ("p": true); v1 clients keep getting
## full states, exactly as before. To know what a client holds without a copy per client:
## `_last[id]` is the state last broadcast for an entity, and every client that knows the
## entity holds exactly that state, unless its View lists another one in `bases` (a state it
## got from a snapshot or on entering the box that differed from `_last`). So one delta per
## entity and tick serves every client, and the common case writes nothing per client.

const QUANT := 4
const FAR := Vector2i(-1048576, -1048576)   # "no view box yet": forces a full scan

var gs: GameServer
var _views := {}                # player id -> View
var _last := {}                 # entity id -> state Dictionary last broadcast

class View extends RefCounted:
	var known := {}             # entity id -> true: the client holds this entity
	var bases := {}             # entity id -> state the client holds when it is not _last[id]
	var map_id := ""
	var center := FAR
	var self_base := {}         # the self payload this client holds (v2 partial self)
	var delta := false          # protocol v2 session: partial updates

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func view_of(p: ServerPlayer) -> View:
	var v: View = _views.get(p.id)
	if v == null:
		v = View.new()
		_views[p.id] = v
	return v

static func center_of(pos: Vector2i) -> Vector2i:
	return Vector2i(floori(pos.x / float(QUANT)) * QUANT + QUANT / 2, floori(pos.y / float(QUANT)) * QUANT + QUANT / 2)

## True when `at` is inside the view box centred on `c` (grown by the margin for entities
## the client already knows).
func in_box(c: Vector2i, at: Vector2i, known: bool) -> bool:
	var m := QUANT / 2 + (gs.cfg.aoi_margin if known else 0)
	return absi(at.x - c.x) <= gs.cfg.aoi_half_w + m and absi(at.y - c.y) <= gs.cfg.aoi_half_h + m

## The character itself, its target, follow and heal targets are always known, wherever
## they are on the map (a chase never loses its target at the box edge).
static func forced(p: ServerPlayer, eid: int) -> bool:
	return eid == p.id or eid == p.target_id or eid == p.follow_id or eid == p.friendly_target_id

func _is_v2(p: ServerPlayer) -> bool:
	var s: GameServer.Session = gs.sessions.get(p.session_id)
	return s != null and s.proto >= 2

## Records that client `v` now holds state `s` of entity `eid`.
func _hold(v: View, eid: int, s: Dictionary) -> void:
	v.known[eid] = true
	var last = _last.get(eid)
	if last != null and (is_same(last, s) or last == s):
		v.bases.erase(eid)
	else:
		v.bases[eid] = s

## Entity list for enter_ok / map_enter: everything in view plus every static object.
## Resets what this client is known to hold.
func snapshot(p: ServerPlayer) -> Array:
	var v := view_of(p)
	v.known = {}
	v.bases = {}
	v.map_id = p.map_id
	v.center = center_of(p.pos)
	v.delta = _is_v2(p)
	var out: Array = []
	var m := gs.world.get_map(p.map_id)
	if m == null:
		return out
	for c in m.creatures.values():
		_snap(p, v, c, out)
	for o in m.objects.values():
		out.append(o.net_state())
	for cp in m.corpses.values():
		_snap(p, v, cp, out)
	for f in m.fields.values():
		_snap(p, v, f, out)
	return out

func _snap(p: ServerPlayer, v: View, e, out: Array) -> void:
	if forced(p, e.id) or in_box(v.center, e.pos, false):
		var s: Dictionary = e.net_state()
		_hold(v, e.id, s)
		out.append(s)

## The self payload sent with enter_ok: base for the next partial `self`.
func set_self_base(p: ServerPlayer, payload: Dictionary) -> void:
	view_of(p).self_base = payload

# ---- per-tick replication ------------------------------------------------------------------
func flush() -> void:
	if _views.size() > gs.world.players.size():
		for pid in _views.keys():
			if not gs.world.players.has(pid):
				_views.erase(pid)
	for m in gs.world.maps.values():
		if m.players.is_empty():
			m.net_dirty.clear()
			_forget_removed(m.net_removed, {})
			m.net_removed.clear()
			continue
		if m.net_dirty.is_empty() and m.net_removed.is_empty() and not _anyone_moved(m):
			continue
		_flush_map(m)
	for p in gs.world.players.values():
		if p.dirty_self:
			p.dirty_self = false
			_send_self(p)
		if p.dirty_inv:
			p.dirty_inv = false
			gs.send(p, gs.inv_payload(p))

## Entities gone from the world lose their broadcast state (a player who only changed map
## keeps it: the new map's flush updates it).
func _forget_removed(removed: Array[int], dirty: Dictionary) -> void:
	for eid in removed:
		if not dirty.has(eid) and gs.world.get_creature(eid) == null:
			_last.erase(eid)

func _anyone_moved(m: MapInstance) -> bool:
	for p in m.players.values():
		var v: View = _views.get(p.id)
		if v == null or v.center != center_of(p.pos) or v.map_id != m.id:
			return true
	return false

func _flush_map(m: MapInstance) -> void:
	var dirty: Dictionary = m.net_dirty
	var removed: Array[int] = m.net_removed
	m.net_dirty = {}
	m.net_removed = [] as Array[int]
	_forget_removed(removed, dirty)
	# every dirty entity: its new state, its old broadcast state and the delta between them,
	# computed once for all clients
	var ids := PackedInt32Array()
	var xs := PackedInt32Array()
	var ys := PackedInt32Array()
	var states: Array = []
	var prevs: Array = []
	var deltas: Array = []
	for eid in dirty:
		var e = m.creatures.get(eid)
		if e == null:
			e = m.corpses.get(eid)
		if e == null:
			e = m.fields.get(eid)
		if e == null:
			continue
		var s: Dictionary = e.net_state()
		var prev = _last.get(eid)
		ids.append(eid)
		xs.append(e.pos.x)
		ys.append(e.pos.y)
		states.append(s)
		prevs.append(prev)
		deltas.append(_diff(eid, prev, s) if prev != null else {})
		_last[eid] = s
	var hw := gs.cfg.aoi_half_w + QUANT / 2
	var hh := gs.cfg.aoi_half_h + QUANT / 2
	var mg := gs.cfg.aoi_margin
	var n := ids.size()
	for p in m.players.values():
		var v := view_of(p)
		var known := v.known
		var bases := v.bases
		var rm: Array = []
		var upd: Array = []
		if v.map_id != m.id:
			# never got a snapshot of this map (should not happen): start from nothing
			known.clear()
			bases.clear()
			v.map_id = m.id
			v.delta = _is_v2(p)
			v.center = FAR
		for eid in removed:
			if known.erase(eid):
				bases.erase(eid)
				rm.append(eid)
		var c := center_of(p.pos)
		var cx := c.x
		var cy := c.y
		for i in n:
			var eid := ids[i]
			var has := known.has(eid)
			var pad := mg if has else 0
			var dx := xs[i] - cx
			var dy := ys[i] - cy
			if (dx > hw + pad or -dx > hw + pad or dy > hh + pad or -dy > hh + pad) and not forced(p, eid):
				if has:
					known.erase(eid)
					bases.erase(eid)
					rm.append(eid)
				continue
			if not has:
				known[eid] = true
				upd.append(states[i])
			elif not v.delta:
				upd.append(states[i])
				bases.erase(eid)
			else:
				var d: Dictionary = deltas[i]
				var base = bases.get(eid)
				if base != null:
					d = _diff(eid, base, states[i])
					bases.erase(eid)
				elif prevs[i] == null:
					d = states[i]           # no common base (cannot happen for a known entity)
				if d.size() > 1:
					upd.append(d)
		if c != v.center:
			# the view box moved: scan the map for entities entering or leaving it
			v.center = c
			_scan(p, v, m.creatures, dirty, cx, cy, hw, hh, mg, upd, rm)
			_scan(p, v, m.corpses, dirty, cx, cy, hw, hh, mg, upd, rm)
			_scan(p, v, m.fields, dirty, cx, cy, hw, hh, mg, upd, rm)
		if not rm.is_empty():
			gs.send(p, {"t": Proto.S_ENT_RM, "ids": rm})
		if not upd.is_empty():
			gs.send(p, {"t": Proto.S_ENT_UPD, "list": upd})

func _scan(p: ServerPlayer, v: View, ents: Dictionary, dirty: Dictionary, cx: int, cy: int, hw: int, hh: int,
		mg: int, upd: Array, rm: Array) -> void:
	var known := v.known
	for e in ents.values():
		var eid: int = e.id
		if dirty.has(eid):
			continue                    # already handled with the dirty list
		var has := known.has(eid)
		var pad := mg if has else 0
		var inside := absi(e.pos.x - cx) <= hw + pad and absi(e.pos.y - cy) <= hh + pad
		if inside == has or (not inside and forced(p, eid)):
			continue
		if inside:
			var s: Dictionary = _last.get(eid, {})
			if s.is_empty():
				s = e.net_state()
			_hold(v, eid, s)
			upd.append(s)
		else:
			known.erase(eid)
			v.bases.erase(eid)
			rm.append(eid)

## Changed keys of `s` against `base` (null = key removed), always with "id".
static func _diff(eid: int, base: Dictionary, s: Dictionary) -> Dictionary:
	var d := {"id": eid}
	for k in s:
		if not base.has(k) or base[k] != s[k]:
			d[k] = s[k]
	for k in base:
		if not s.has(k):
			d[k] = null
	return d

func _send_self(p: ServerPlayer) -> void:
	var sp := gs.self_payload(p)
	var v := view_of(p)
	if v.delta and not v.self_base.is_empty():
		var d := {}
		for k in sp:
			if not v.self_base.has(k) or v.self_base[k] != sp[k]:
				d[k] = sp[k]
		v.self_base = sp
		if not d.is_empty():
			gs.send(p, {"t": Proto.S_SELF, "self": d, "p": true})
		return
	v.self_base = sp
	gs.send(p, {"t": Proto.S_SELF, "self": sp})

# ---- effects ----------------------------------------------------------------------------------
## Sends an fx message to the clients that can see it: the ones involved (src / dst) and
## the ones whose view box holds the source, the target or the effect's tile. An effect
## without any position goes to the whole map, as before.
func broadcast_fx(map_id: String, msg: Dictionary) -> void:
	var m := gs.world.get_map(map_id)
	if m == null:
		return
	var src := int(msg.get("src", 0))
	var dst := int(msg.get("dst", 0))
	var anchors: Array[Vector2i] = []
	for id in [src, dst]:
		if id != 0:
			var c := gs.world.get_creature(id)
			if c != null and c.map_id == map_id:
				anchors.append(c.pos)
	if msg.has("x") and msg.has("y"):
		anchors.append(Vector2i(int(msg["x"]), int(msg["y"])))
	if anchors.is_empty():
		gs.send_many(m.players.values(), msg)
		return
	var hw := gs.cfg.aoi_half_w + QUANT / 2 + gs.cfg.aoi_margin
	var hh := gs.cfg.aoi_half_h + QUANT / 2 + gs.cfg.aoi_margin
	var to: Array = []
	for p in m.players.values():
		if p.id == src or p.id == dst:
			to.append(p)
			continue
		var c := center_of(p.pos)
		for a in anchors:
			if absi(a.x - c.x) <= hw and absi(a.y - c.y) <= hh:
				to.append(p)
				break
	gs.send_many(to, msg)
