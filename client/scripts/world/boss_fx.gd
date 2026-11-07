class_name BossFx
extends RefCounted
## What players see of a boss's mechanics (BossMechanics, D-087). Only shows what the server
## decided: "tg" marks tiles for `ms` (they fill up like a fuse and blink at the end), "tg_hit"
## is the blow landing on the same tiles, "tg_end" removes the marks of a skill that will not
## land (the boss died, the room was cleared). Also the war cry, the phase banner and the
## reinforcements leaving. The Mire Matriarch (D-089): splash and ring marks in venom green and
## root brown, and the contaminated ground ("pool" / "pool_end"): dark green bubbling tiles that
## stay until the server says they dried up (or their time runs out, or the map changes).
## A boss whose mechanics carry "look": "slag" (the Forgelord, D-128) marks its splashes and leaves
## its pools in molten orange instead of venom green.

const RED := Color(0.93, 0.18, 0.15)
const ORANGE := Color(1.0, 0.55, 0.12)
const PURPLE := Color(0.62, 0.3, 0.75)
const VENOM := Color(0.45, 0.85, 0.2)
const ROOT := Color(0.75, 0.48, 0.22)
const MOLTEN := Color(1.0, 0.42, 0.08)
const KIND_COL := {"front3": RED, "cross": ORANGE, "diagonal": ORANGE, "charge": RED, "summon": PURPLE,
	"splash": VENOM, "ring": ROOT}

static func play(wv: WorldView, t: String, msg: Dictionary, src: EntityView) -> void:
	match t:
		"tg":
			_mark(wv, msg, src)
		"tg_end":
			_unmark(wv, int(msg.get("id", 0)))
		"tg_hit":
			_unmark(wv, int(msg.get("id", 0)))
			_hit(wv, msg, src)
		"boss_shout":
			if src:
				src.play_pose("attack")
				wv._anim(src.visual_center() + Vector2(0, -2), "fx_war_cry", 0.6, 0.0, 1.6)
				wv._ring(src.position + Vector2(0, -3), int(msg.get("r", 6)), Color(0.9, 0.2, 0.15))
				wv._float(src.visual_center() + Vector2(0, -26), str(msg.get("name", "")), Color(1, 0.45, 0.3), 1.2, true)
				wv._fx_light(src.visual_center(), Color(1, 0.3, 0.2), 6.0, 1.2, 0.8)
				wv.shake(2.0, 0.35)
		"boss_phase":
			var at := EntityView.tile_to_px(Vector2i(int(msg.get("x", 0)), int(msg.get("y", 0))))
			if src:
				at = src.visual_center()
				src.play_pose("attack")
			wv._float(at + Vector2(0, -34), Lang.t(str(msg.get("name", ""))).to_upper(), Color(1, 0.82, 0.3), 1.8, true)
			wv._anim(at, "fx_war_cry", 0.7, 0.0, 2.0)
			wv._fx_light(at, Color(1, 0.35, 0.2), 9.0, 1.6, 1.2)
			wv.shake(3.0, 0.5)
			wv.flash(Color(0.8, 0.12, 0.08, 0.22), 0.45)
		"boss_summon_gone":
			var p := EntityView.tile_to_px(Vector2i(int(msg.get("x", 0)), int(msg.get("y", 0))))
			wv._anim(p + Vector2(0, -8), "fx_summon", 0.45, 0.0, 1.0, Color(1, 1, 1, 0.7))
		"pool":
			var pl := _pools(wv)
			var until := Time.get_ticks_msec() + int(msg.get("ms", 12000))
			var slag := str(msg.get("look", "")) == "slag"
			for c in _tiles(msg):
				pl.cells[c] = until
				if slag:
					pl.slag[c] = true
				else:
					pl.slag.erase(c)
				wv._anim(EntityView.tile_to_px(c) + Vector2(0, -6), "fx_earth", 0.45, randf() * 0.15, 0.8, Color(1.0, 0.6, 0.3) if slag else Color(0.6, 1.0, 0.45))
			pl.queue_redraw()
		"pool_end":
			var pl2 := _pools(wv)
			for c in _tiles(msg):
				pl2.cells.erase(c)
				pl2.slag.erase(c)
			pl2.queue_redraw()

## The map's contaminated ground: the pools under the creatures (the map reload clears them)
## and, above the creatures, the same tiles' green corners, so ground hidden under a big
## sprite (the Mire Matriarch's 32 px body on 1366x768) still reads as poisoned (Art Pass 3.1).
static func _pools(wv: WorldView) -> Pools:
	var n = wv.floor_fx.get_node_or_null("BossPools")
	if n == null:
		n = Pools.new()
		n.name = "BossPools"
		wv.floor_fx.add_child(n)
		var rim := Pools.new()
		rim.src = n
		rim.corners_only = true
		wv.fx_layer.add_child(rim)
	return n

static func _tiles(msg: Dictionary) -> Array:
	var flat: Array = msg.get("tiles", [])
	var out: Array = []
	for i in range(0, flat.size() - 1, 2):
		out.append(Vector2i(int(flat[i]), int(flat[i + 1])))
	return out

static func _mark(wv: WorldView, msg: Dictionary, src: EntityView) -> void:
	var kind := str(msg.get("kind", ""))
	var n := Marks.new()
	n.id = int(msg.get("id", 0))
	n.kind = kind
	n.cells = _tiles(msg)
	n.life = maxf(0.2, int(msg.get("ms", 1300)) / 1000.0)
	n.color = KIND_COL.get(kind, RED)
	if str(msg.get("look", "")) == "slag" and kind == "splash":
		n.color = MOLTEN
	wv.floor_fx.add_child(n)
	# the same tiles' corners once more above the creatures: a tile under the boss's big sprite
	# or a name tag still shows it is marked (D-088)
	var rim := Marks.new()
	rim.id = n.id
	rim.kind = kind
	rim.cells = n.cells
	rim.color = n.color
	rim.corners_only = true
	wv.fx_layer.add_child(rim)
	n.rim = rim
	wv.boss_marks[n.id] = n
	var tw := n.create_tween()
	tw.tween_property(n, "t", 1.0, n.life)
	tw.parallel().tween_property(rim, "t", 1.0, n.life)
	tw.tween_interval(0.6)                       # safety: a lost "tg_hit" never leaves marks behind
	tw.tween_callback(func(): _unmark(wv, n.id))
	if src:
		src.play_pose("cast")                    # the boss raises its axe while the marks fill
		if kind == "charge" and not n.cells.is_empty():
			src.face_toward(EntityView.tile_to_px(n.cells[-1]))
		elif kind == "front3" and not n.cells.is_empty():
			src.face_toward(EntityView.tile_to_px(n.cells[0]))
	if str(msg.get("name", "")) != "" and src:
		wv._float(src.visual_center() + Vector2(0, -26), str(msg["name"]), Color(1, 0.6, 0.4), n.life)

static func _unmark(wv: WorldView, id: int) -> void:
	var n = wv.boss_marks.get(id)
	if n != null and is_instance_valid(n):
		if n.rim != null and is_instance_valid(n.rim):
			n.rim.queue_free()
		n.queue_free()
	wv.boss_marks.erase(id)

static func _hit(wv: WorldView, msg: Dictionary, src: EntityView) -> void:
	var kind := str(msg.get("kind", ""))
	var cells := _tiles(msg)
	if src:
		src.play_pose("attack")
	match kind:
		"front3":
			var c := _center(cells)
			wv._anim(c, "fx_axe_slam", 0.42, 0.0, 1.0)
			for t in cells:
				wv._anim(EntityView.tile_to_px(t) + Vector2(0, -8), "fx_ground_crack", 0.5, 0.08)
			wv._fx_light(c, Color(1, 0.85, 0.5), 3.0, 1.4, 0.4)
			wv.shake(2.5, 0.25)
		"cross", "diagonal":
			var origin := src.tile if src else Vector2i.ZERO
			for t in cells:
				var d := float(GridUtil.dist(t, origin)) * 0.05     # the crack runs out from the boss
				wv._anim(EntityView.tile_to_px(t) + Vector2(0, -8), "fx_ground_crack", 0.55, d)
			wv._fx_light(_center(cells), Color(0.85, 0.6, 0.3), 5.0, 1.0, 0.6)
			wv.shake(3.0, 0.4)
		"charge":
			for i in cells.size():
				wv._anim(EntityView.tile_to_px(cells[i]) + Vector2(0, -8), "fx_charge_dust", 0.4, i * 0.05)
			wv.shake(2.0, 0.25)
		"summon":
			for t in cells:
				wv._anim(EntityView.tile_to_px(t) + Vector2(0, -8), "fx_summon", 0.6, 0.0, 1.2)
			wv._fx_light(_center(cells), PURPLE, 4.0, 0.9, 0.6)
		"splash":
			var molten := str(msg.get("look", "")) == "slag"
			for t in cells:
				wv._anim(EntityView.tile_to_px(t) + Vector2(0, -8), "fx_earth", 0.5, randf() * 0.1, 1.0, Color(1.0, 0.6, 0.3) if molten else Color(0.7, 1.0, 0.5))
			wv._fx_light(_center(cells), MOLTEN if molten else VENOM, 4.0, 1.0, 0.5)
			wv.shake(1.5, 0.2)
		"ring":
			for t in cells:
				wv._anim(EntityView.tile_to_px(t) + Vector2(0, -8), "fx_ground_crack", 0.5, randf() * 0.12, 1.0, Color(0.9, 0.7, 0.5))
			wv.shake(2.0, 0.3)

static func _center(cells: Array) -> Vector2:
	if cells.is_empty():
		return Vector2.ZERO
	var s := Vector2.ZERO
	for t in cells:
		s += EntityView.tile_to_px(t) + Vector2(0, -8)
	return s / cells.size()

## The marked tiles. A dark red floor, a bright rim that blinks faster near the end and a fill
## that grows from the middle of each tile as the wind-up runs out (the fuse). The charge's band
## gets arrows pointing its way; the summon marks are purple rings.
class Marks extends Node2D:
	var id := 0
	var kind := ""
	var cells: Array = []
	var color := Color.RED
	var life := 1.3
	var corners_only := false             # the copy above the creatures: corner brackets only
	var rim: Node2D = null
	var t := 0.0:
		set(v):
			t = v
			queue_redraw()
	func _ready() -> void:
		z_index = 1
	func _draw() -> void:
		var u := clampf(t, 0.0, 1.0)
		var blink := 0.6 + 0.4 * sin(Time.get_ticks_msec() / 1000.0 * (6.0 + 14.0 * u))
		for c in cells:
			var o := Vector2(c.x * 16, c.y * 16)
			if corners_only:
				if kind != "summon":
					var col := Color(1.0, 0.95, 0.6, 0.45 + 0.45 * blink)
					for k3 in 4:
						var cx := 1.0 if k3 % 2 == 0 else 15.0
						var cy := 1.0 if k3 < 2 else 15.0
						var sx := 1.0 if k3 % 2 == 0 else -1.0
						var sy := 1.0 if k3 < 2 else -1.0
						draw_line(o + Vector2(cx, cy), o + Vector2(cx + 4 * sx, cy), col, 1.0)
						draw_line(o + Vector2(cx, cy), o + Vector2(cx, cy + 4 * sy), col, 1.0)
				continue
			if kind == "summon":
				draw_arc(o + Vector2(8, 9), 6.0, 0, TAU, 16, Color(color, 0.85 * blink), 1.0)
				draw_arc(o + Vector2(8, 9), 3.0 + 3.0 * u, 0, TAU, 12, Color(color.lightened(0.3), 0.6), 1.0)
				continue
			# legible on any floor (the lair's is red): a strong fill, diagonal stripes, a dark
			# outline and a bright rim that blinks faster as the blow comes
			draw_rect(Rect2(o, Vector2(16, 16)), Color(color, 0.38 + 0.22 * u))
			for k2 in range(-12, 16, 6):
				draw_line(o + Vector2(maxf(0.0, k2), maxf(0.0, -k2)), o + Vector2(minf(16.0, 16 + k2), minf(16.0, 16 - k2)), Color(color.lightened(0.3), 0.35), 1.0)
			var k := floorf(7.0 * u)
			draw_rect(Rect2(o + Vector2(7 - k, 7 - k), Vector2(2 + k * 2, 2 + k * 2)), Color(1.0, 0.85, 0.4, 0.25 + 0.3 * u))
			draw_rect(Rect2(o + Vector2(0.5, 0.5), Vector2(15, 15)), Color(0.08, 0.02, 0.02, 0.9), false, 1.0)
			draw_rect(Rect2(o + Vector2(1.5, 1.5), Vector2(13, 13)), Color(1.0, 0.95, 0.6, 0.55 + 0.45 * blink), false, 1.0)
			if kind == "charge" and cells.size() > 1:
				var d: Vector2 = (Vector2(cells[-1]) - Vector2(cells[0])).normalized()
				var m := o + Vector2(8, 8)
				draw_line(m - d * 3 + d.orthogonal() * 3, m + d * 2, Color(1, 0.9, 0.7, 0.8), 1.0)
				draw_line(m - d * 3 - d.orthogonal() * 3, m + d * 2, Color(1, 0.9, 0.7, 0.8), 1.0)

## Contaminated ground: a murky green tile with a darker rim and a few slow bubbles. A tile
## whose time ran out disappears by itself (the server's "pool_end" usually comes first).
class Pools extends Node2D:
	var cells := {}                          # Vector2i -> Time.get_ticks_msec() when it dries up
	var slag := {}                           # Vector2i -> true: molten slag, not venom (D-128)
	var src: Pools = null                    # the copy above the creatures reads the floor's cells
	var corners_only := false
	func _ready() -> void:
		z_index = 0
	func _process(_dt: float) -> void:
		if src != null:
			if not is_instance_valid(src):
				queue_free()                     # the map was reloaded: the floor pools are gone
				return
			cells = src.cells
			slag = src.slag
		if cells.is_empty():
			return
		var now := Time.get_ticks_msec()
		for c in cells.keys():
			if now >= int(cells[c]):
				cells.erase(c)
				slag.erase(c)
		queue_redraw()
	func _draw() -> void:
		var now := Time.get_ticks_msec()
		for c in cells:
			var o := Vector2(c.x * 16, c.y * 16)
			var left := clampf((int(cells[c]) - now) / 2000.0, 0.0, 1.0)     # fades in its last two seconds
			var hot := slag.has(c)
			if corners_only:
				# venom-green (or molten) corner brackets with a dark edge, like the telegraph rims (D-088)
				for k3 in 4:
					var cx := 1.0 if k3 % 2 == 0 else 15.0
					var cy := 1.0 if k3 < 2 else 15.0
					var sx := 1.0 if k3 % 2 == 0 else -1.0
					var sy := 1.0 if k3 < 2 else -1.0
					for pass_ in 2:
						var col := (Color(0.12, 0.04, 0.02, 0.7 * left) if hot else Color(0.08, 0.12, 0.04, 0.7 * left)) if pass_ == 0 else (Color(1.0, 0.6, 0.15, 0.9 * left) if hot else Color(0.62, 0.98, 0.3, 0.9 * left))
						var d := Vector2(sx, sy) * (0.0 if pass_ == 1 else 1.0)
						draw_line(o + Vector2(cx, cy) + d, o + Vector2(cx + 4 * sx, cy) + d, col, 1.0)
						draw_line(o + Vector2(cx, cy) + d, o + Vector2(cx, cy + 4 * sy) + d, col, 1.0)
				continue
			draw_rect(Rect2(o, Vector2(16, 16)), Color(0.45, 0.12, 0.03, 0.7 * left + 0.12) if hot else Color(0.2, 0.42, 0.08, 0.68 * left + 0.12))
			for k2 in range(-12, 16, 8):              # a slick of venom streaks, never mistaken for a red mark
				draw_line(o + Vector2(maxf(0.0, k2), maxf(0.0, -k2)), o + Vector2(minf(16.0, 16 + k2), minf(16.0, 16 - k2)), Color(1.0, 0.55, 0.15, 0.35 * left) if hot else Color(0.55, 0.9, 0.25, 0.3 * left), 1.0)
			draw_rect(Rect2(o + Vector2(0.5, 0.5), Vector2(15, 15)), Color(1.0, 0.62, 0.18, 0.9 * left) if hot else Color(0.55, 0.92, 0.22, 0.9 * left), false, 1.0)
			var h := int(c.x * 7 + c.y * 13)
			for k in 2:
				var ph := fposmod(now / 900.0 + (h + k * 5) * 0.37, 1.0)
				var bp := o + Vector2(4 + (h + k * 7) % 9, 12 - 8 * ph)
				draw_circle(bp, 1.0 + ph, Color(1.0, 0.85, 0.3, (1.0 - ph) * 0.8 * left) if hot else Color(0.6, 0.95, 0.35, (1.0 - ph) * 0.8 * left))
