class_name CosmeticDebug
extends Node2D
## DIAGNOSTIC ONLY (D-092 body-cosmetic layer review): over every character wearing a cosmetic,
## draws the 16x16 sprite box, the feet, the head (rows 0-8) and torso (rows 9-12), the
## effect's anchor, the wing attachment points, the effect's bounds, and the layer class with
## the sheets drawn behind / in front. Exists only in debug builds (never in the exported game)
## and draws only when switched on: --cosmetic-debug, or CosmeticDebug.enabled from a test.

static var enabled := false

var world                                    # WorldView

func _ready() -> void:
	z_index = 30
	if OS.get_cmdline_user_args().has("--cosmetic-debug"):
		enabled = true

func _process(_d: float) -> void:
	visible = enabled
	if enabled:
		queue_redraw()

func _draw() -> void:
	if world == null or not is_instance_valid(world):
		return
	var font := ThemeDB.fallback_font
	for v in world.views.values():
		if not is_instance_valid(v) or v.kind != "p" or v.cosmetic == null or not is_instance_valid(v.cosmetic):
			continue
		var fx: CosmeticFx = v.cosmetic
		var d: Dictionary = fx.def
		var shift := CosmeticFx.torso_shift(v.sprite.texture, v.sprite.frame)
		var tl: Vector2 = v.position + Vector2(-8, -16 - v._lift + shift)
		draw_rect(Rect2(tl, Vector2(16, 16)), Color(1, 1, 1, 0.9), false, 1.0)                     # sprite box
		draw_rect(Rect2(tl, Vector2(16, 9)), Color(1.0, 0.82, 0.35, 0.9), false, 1.0)             # head rows 0-8
		draw_rect(Rect2(tl + Vector2(0, 9), Vector2(16, 4)), Color(0.47, 0.86, 1.0, 0.9), false, 1.0)  # torso 9-12
		var feet := tl + Vector2(8, 16)
		draw_line(feet + Vector2(-3, 0), feet + Vector2(3, 0), Color(0.4, 1, 0.4), 1.0)          # feet
		draw_line(feet + Vector2(0, -2), feet + Vector2(0, 2), Color(0.4, 1, 0.4), 1.0)
		var plan := CosmeticFx.layer_plan(d, v._dir, v._face_left)
		var W := float(d["w"])
		var H := float(d["h"])
		var ax := float(d["anchor"][0])
		var ay := float(d["anchor"][1])
		if plan["flip"]:
			ax = W - ax
		var top := tl + Vector2(8 - ax, 15 - ay)
		draw_rect(Rect2(top, Vector2(W, H)), Color(1.0, 0.55, 0.15, 0.7), false, 1.0)           # effect bounds
		draw_circle(top + Vector2(ax + 0.5, ay + 0.5), 1.2, Color(1, 0.3, 1))                    # anchor
		var att: Dictionary = d.get("attach", {})
		if not att.is_empty():
			var pts: Array = []
			var facing: String = "e" if v._dir == "e" else v._dir
			if facing == "s":
				pts = att.get("s", [])
			elif facing == "n":
				pts = att.get("n", [])
			else:
				pts = [att.get("e_near", [4, 9]), att.get("e_far", [6, 8])]
				if v._face_left:
					pts = pts.map(func(p): return [15 - int(p[0]), int(p[1])])
			for p in pts:
				var c: Vector2 = tl + Vector2(float(p[0]) + 0.5, float(p[1]) + 0.5)
				draw_arc(c, 2.0, 0, TAU, 12, Color(1, 0.25, 0.25), 1.0)                           # wing root
		var txt := "%s | atras:%s frente:%s%s" % [plan["class"], plan["back"], plan["front"] if plan["front"] != "" else "-", " | espelhado" if plan["flip"] else ""]
		draw_string(font, top + Vector2(0, -2), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color(1, 1, 1))
