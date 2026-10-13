class_name BronzeStyleBox
extends StyleBox
## Panel/window style matching UiKit.draw_frame: dark fill with a top sheen, black
## outline, 2-px bronze bevel (lit top-left), inner shadow line and corner rivets.

var fill := Color(0.07, 0.06, 0.09, 1.0)           # D-080: opaque (was 0.92, then 0.97): nothing shows through text
var small := false             # buttons / inputs: 1-px bevel, no rivets, no drop shadow
var lit_col := Color("d9a066")

func _init(p_fill := Color(0.07, 0.06, 0.09, 1.0), margin := 6.0, p_small := false, p_lit := Color("d9a066")) -> void:
	fill = p_fill
	small = p_small
	lit_col = p_lit
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		set_content_margin(side, margin)

func _draw(ci: RID, r: Rect2) -> void:
	var rs := RenderingServer
	var lit := lit_col
	var mid := Color("8a6f30")
	var dk := Color("524b24")
	if small:
		rs.canvas_item_add_rect(ci, r, fill)
		rs.canvas_item_add_rect(ci, Rect2(r.position + Vector2(1, 1), Vector2(r.size.x - 2, maxf(1.0, r.size.y * 0.4))), Color(1, 1, 1, 0.05))
		_outline(ci, r, Color("1d1d1c"))
		var j := r.grow(-1.0)
		rs.canvas_item_add_rect(ci, Rect2(j.position, Vector2(j.size.x, 1)), lit)
		rs.canvas_item_add_rect(ci, Rect2(j.position, Vector2(1, j.size.y)), mid)
		rs.canvas_item_add_rect(ci, Rect2(Vector2(j.position.x, j.end.y - 1), Vector2(j.size.x, 1)), dk)
		rs.canvas_item_add_rect(ci, Rect2(Vector2(j.end.x - 1, j.position.y), Vector2(1, j.size.y)), dk)
		return
	rs.canvas_item_add_rect(ci, Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.35))   # drop shadow
	rs.canvas_item_add_rect(ci, r, fill)
	# the fill darkens a little toward the bottom (light from above, like the art)
	var band := maxf(1.0, floorf(r.size.y / 6.0))
	for k in 3:
		var y0 := r.end.y - band * (k + 1)
		if y0 > r.position.y + 8:
			rs.canvas_item_add_rect(ci, Rect2(r.position.x + 3, y0, r.size.x - 6, band), Color(0, 0, 0, 0.07))
	rs.canvas_item_add_rect(ci, Rect2(r.position + Vector2(3, 3), Vector2(r.size.x - 6, minf(8.0, r.size.y * 0.2))), Color(1, 1, 1, 0.035))
	_outline(ci, r, Color("1d1d1c"))
	var i := r.grow(-1.0)
	rs.canvas_item_add_rect(ci, Rect2(i.position, Vector2(i.size.x, 1)), lit)
	rs.canvas_item_add_rect(ci, Rect2(i.position, Vector2(1, i.size.y)), lit)
	rs.canvas_item_add_rect(ci, Rect2(i.position + Vector2(1, 1), Vector2(i.size.x - 2, 1)), mid)
	rs.canvas_item_add_rect(ci, Rect2(i.position + Vector2(1, 1), Vector2(1, i.size.y - 2)), mid)
	rs.canvas_item_add_rect(ci, Rect2(Vector2(i.position.x, i.end.y - 1), Vector2(i.size.x, 1)), dk)
	rs.canvas_item_add_rect(ci, Rect2(Vector2(i.end.x - 1, i.position.y), Vector2(1, i.size.y)), dk)
	rs.canvas_item_add_rect(ci, Rect2(Vector2(i.position.x + 1, i.end.y - 2), Vector2(i.size.x - 2, 1)), mid)
	rs.canvas_item_add_rect(ci, Rect2(Vector2(i.end.x - 2, i.position.y + 1), Vector2(1, i.size.y - 2)), mid)
	_outline(ci, r.grow(-3.0), Color(0, 0, 0, 0.6))
	if r.size.x >= 60 and r.size.y >= 40:
		# bigger panels (windows): gold corner brackets with a small gem
		for c in [[r.position, Vector2(1, 1)], [Vector2(r.end.x, r.position.y), Vector2(-1, 1)],
				[Vector2(r.position.x, r.end.y), Vector2(1, -1)], [r.end, Vector2(-1, -1)]]:
			_corner(ci, c[0], c[1], dk)
	elif r.size.x >= 24 and r.size.y >= 16:
		for q in [r.position + Vector2(3, 3), Vector2(r.end.x - 5, r.position.y + 3),
				Vector2(r.position.x + 3, r.end.y - 5), r.end - Vector2(5, 5)]:
			rs.canvas_item_add_rect(ci, Rect2(q, Vector2(2, 2)), Color("fbf236"))
			rs.canvas_item_add_rect(ci, Rect2(q + Vector2(1, 1), Vector2(1, 1)), dk)

## One corner bracket. `o` is the panel's corner, `s` points inward ((1, 1) = top-left).
## Pixels are given for the top-left corner and mirrored.
func _corner(ci: RID, o: Vector2, s: Vector2, dk: Color) -> void:
	var rs := RenderingServer
	var k := 2.0 if UiKit.text_boost > 0 else 1.0     # PC runs at 1x: chunkier pixels there
	var px := func(x: float, y: float, w: float, h: float, col: Color) -> void:
		if k > 1.0 and x <= 1.0:
			x = 1.0 / k                                 # keep the outline on the panel's edge
		if k > 1.0 and y <= 1.0:
			y = 1.0 / k
		var a := o + Vector2(x * s.x, y * s.y) * k
		var b := o + Vector2((x + w) * s.x, (y + h) * s.y) * k
		rs.canvas_item_add_rect(ci, Rect2(a, b - a).abs(), col)
	px.call(1, 1, 9, 3, Color("1d1d1c"))      # outline of the two arms
	px.call(1, 1, 3, 9, Color("1d1d1c"))
	px.call(2, 2, 7, 1, Color("fbf236"))      # lit edge
	px.call(2, 2, 1, 7, Color("fbf236"))
	px.call(3, 3, 6, 1, Color("d9a066"))
	px.call(3, 3, 1, 6, Color("d9a066"))
	px.call(4, 4, 4, 4, Color("1d1d1c"))      # gem setting
	px.call(5, 5, 2, 2, Color("5fcde4"))      # the gem, a thread-blue glint
	px.call(5, 5, 1, 1, Color("cbdbfc"))
	px.call(9, 2, 1, 1, dk)
	px.call(2, 9, 1, 1, dk)

func _outline(ci: RID, r: Rect2, c: Color) -> void:
	var rs := RenderingServer
	rs.canvas_item_add_rect(ci, Rect2(r.position, Vector2(r.size.x, 1)), c)
	rs.canvas_item_add_rect(ci, Rect2(Vector2(r.position.x, r.end.y - 1), Vector2(r.size.x, 1)), c)
	rs.canvas_item_add_rect(ci, Rect2(r.position, Vector2(1, r.size.y)), c)
	rs.canvas_item_add_rect(ci, Rect2(Vector2(r.end.x - 1, r.position.y), Vector2(1, r.size.y)), c)
