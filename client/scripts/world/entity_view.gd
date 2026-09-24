class_name EntityView
extends Node2D
## Visual for one replicated entity. Positions come from the server (tiles); the view
## interpolates pixel-by-pixel over the server step time and plays the 3-frame sheet
## [IDLE][WALK_A][WALK_B] with a fixed, data-driven frame time. Facing: RIGHT = base
## sprite, LEFT = flip_h, UP/DOWN keep the last horizontal facing (never N/S sprites).

const TS := 16

static var _anim_cfg := {}

var id := 0
var kind := "m"
var data := {}
var sprite: Sprite2D
var tile := Vector2i.ZERO
var frames := 1
var frame_ms := 150
var idle_frames: Array = [0]
var walk_frames: Array = [1, 2]
var attack_frames: Array = []     # optional pose shown during the attack lunge (sprites.json)
var _attack_until_ms := 0
var idle_bob_ms := 520            # 1-px breathing while standing (data: sprites.json)
var walk_bob_px := 1
var _phase_ms := 0.0              # desync creatures so they do not breathe in unison
var targeted := false
var followed := false
var friendly := false
var is_self := false
var show_name := false
## PC layout: the map is zoomed (maybe by a fraction), so names are drawn by the HUD at
## screen resolution with an outline instead of here (they would be scaled and blurry).
static var names_in_ui := false
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _t := 1.0
var _dur := 0.25
var _walk_until_ms := 0
var _anim_ms := 0.0
var _sprite_h := 16
## Depth: creatures stand LIFT px above the tile bottom, so the one in front overlaps the
## feet of the one behind, like classic tile MMOs (no ground shadow: user preference).
const LIFT := 3
var _lift := 0
var marker := ""                    # NPCs: "!" quest available, "?" quest ready to turn in, "shop"

static func anim_for(sprite_id: String) -> Dictionary:
	if _anim_cfg.is_empty():
		var d = DefUtil.load_json(GameData.DATA_DIR + "sprites.json")
		_anim_cfg = d if d is Dictionary else {"default": {}}
	var def: Dictionary = _anim_cfg.get("default", {})
	var s: Dictionary = _anim_cfg.get("sprites", {}).get(sprite_id, {})
	return {
		"frame_ms": int(s.get("frame_ms", def.get("frame_ms", 150))),
		"idle": s.get("idle_frames", def.get("idle_frames", [0])),
		"walk": s.get("walk_frames", def.get("walk_frames", [1, 2])),
		"attack": s.get("attack_frames", def.get("attack_frames", [])),
		"idle_bob_ms": int(s.get("idle_bob_ms", def.get("idle_bob_ms", 0))),
		"walk_bob_px": int(s.get("walk_bob_px", def.get("walk_bob_px", 0))),
	}

static func tile_to_px(t: Vector2i) -> Vector2:
	return Vector2(t.x * TS + TS / 2, t.y * TS + TS)

func setup(e: Dictionary) -> void:
	data = e
	id = int(e["id"])
	kind = str(e.get("k", "m"))
	sprite = Sprite2D.new()
	sprite.centered = false
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(sprite)
	var cat := "monsters"
	match kind:
		"p": cat = "characters"
		"n": cat = "npcs"
		"o": cat = "objects"
		"c": cat = "effects"
		"f": cat = "objects" if bool(e.get("bar", false)) else "effects"
	var sid := str(e.get("s", ""))
	if kind == "c":
		# each monster leaves its own body when that art exists ("Dead Rat" -> corpse_rat)
		var key := "corpse_" + str(e.get("n", "")).trim_prefix("Dead ").to_lower().replace(" ", "_")
		if AssetRegistry.has_final("effects", key):
			sid = key
	var tex := AssetRegistry.texture(cat, sid)
	sprite.texture = tex
	frames = 3 if tex.get_width() >= tex.get_height() * 3 else 1
	if kind == "m" and frames == 3 and tex.get_width() % tex.get_height() == 0:
		# monster sheets may carry more square frames after [IDLE][WALK_A][WALK_B]
		# (breathing, passing poses, attack: tools/art/monster_art.py)
		frames = tex.get_width() / tex.get_height()
	sprite.hframes = frames
	var fw := tex.get_width() / frames
	_sprite_h = tex.get_height()
	_lift = LIFT if kind in ["p", "n", "m"] else 0
	sprite.offset = Vector2(-fw / 2, -_sprite_h - _lift)
	var a := anim_for(sid)
	frame_ms = maxi(30, int(a["frame_ms"]))
	idle_frames = a["idle"]
	walk_frames = a["walk"]
	attack_frames = a["attack"]
	if kind == "f" and frames >= 3:
		idle_frames = [0, 1, 2]          # rune fields flicker
		frame_ms = 150
	idle_bob_ms = int(a["idle_bob_ms"]) if kind in ["p", "n", "m"] else 0
	walk_bob_px = int(a["walk_bob_px"]) if kind in ["p", "n", "m"] else 0
	_phase_ms = float((id * 137) % 997)
	show_name = kind == "p" or kind == "n" or bool(e.get("boss", false))
	z_index = -1 if kind == "c" or (kind == "f" and not bool(e.get("bar", false))) else 0
	tile = Vector2i(int(e["x"]), int(e["y"]))
	position = tile_to_px(tile)
	_from = position
	_to = position
	sprite.flip_h = bool(e.get("fl", false))
	queue_redraw()

func update_state(e: Dictionary) -> void:
	if sprite:
		sprite.self_modulate = Color(0.62, 0.78, 1.25) if bool(e.get("sl", false)) else Color.WHITE   # bound (Binding Rune)
	var nt := Vector2i(int(e["x"]), int(e["y"]))
	if nt != tile:
		if GridUtil.dist(nt, tile) > 2:
			position = tile_to_px(nt)
			_from = position
			_to = position
			_t = 1.0
		else:
			_from = position
			_to = tile_to_px(nt)
			_t = 0.0
			_dur = maxf(0.06, int(e.get("st", 250)) / 1000.0)
			_walk_until_ms = Time.get_ticks_msec() + int(_dur * 1000.0) + 90
		tile = nt
	data = e
	sprite.flip_h = bool(e.get("fl", false))
	queue_redraw()

func visual_center() -> Vector2:
	return position + Vector2(0, -_sprite_h / 2 - _lift)

func _process(delta: float) -> void:
	if _t < 1.0:
		_t = minf(1.0, _t + delta / _dur)
		position = _from.lerp(_to, _t).round()
	_anim_ms += delta * 1000.0
	var walking := Time.get_ticks_msec() < _walk_until_ms
	var bob := 0
	if frames >= 3:
		var list: Array = walk_frames if walking else idle_frames
		if Time.get_ticks_msec() < _attack_until_ms:
			list = attack_frames
		if list.is_empty():
			list = [0]
		var idx := int((_anim_ms + (0.0 if walking else _phase_ms)) / frame_ms) % list.size()
		var f := int(list[idx])
		if f < frames and sprite.frame != f:
			sprite.frame = f
		if walking:
			bob = walk_bob_px * (idx % 2)
	if not walking and idle_bob_ms > 0:
		bob = int((_anim_ms + _phase_ms) / idle_bob_ms) % 2
	var oy := -float(_sprite_h) - bob - _lift
	if sprite.offset.y != oy:
		sprite.offset.y = oy
	if kind == "c":
		_glow_step(delta)

## Loot highlight: a corpse that still holds loot gets a soft pulsing gold frame until it
## is emptied (the server marks it "empty").
var _glow_t := 0.0
func _glow_step(delta: float) -> void:
	if bool(data.get("empty", true)):
		if _glow_t != 0.0:
			_glow_t = 0.0
			queue_redraw()
		return
	_glow_t += delta
	queue_redraw()

func _draw() -> void:
	var w := float(sprite.texture.get_width() / frames) if sprite and sprite.texture else 16.0
	var top := -float(_sprite_h) - _lift
	if kind == "c" and not bool(data.get("empty", true)):
		# three gold twinkles over the body, out of phase ("loot here")
		var hw := w * 0.5
		var spots := [Vector2(-hw * 0.5, -5), Vector2(hw * 0.35, -8), Vector2(hw * 0.1, -3)]
		for i in spots.size():
			var a := sin(_glow_t * 3.0 + i * 2.1)
			if a <= 0.0:
				continue
			var p: Vector2 = spots[i].round()
			draw_rect(Rect2(p, Vector2(1, 1)), Color(1, 1, 0.75, a))
			if a > 0.5:
				draw_rect(Rect2(p + Vector2(-1, 0), Vector2(3, 1)), Color(1, 0.85, 0.3, 0.7 * a))
				draw_rect(Rect2(p + Vector2(0, -1), Vector2(1, 3)), Color(1, 0.85, 0.3, 0.7 * a))
	if targeted:
		draw_rect(Rect2(-w / 2 - 1, top - 1, w + 2, _sprite_h + 2), Color(1, 0.15, 0.15), false, 1.0)
	elif followed:
		draw_rect(Rect2(-w / 2 - 1, top - 1, w + 2, _sprite_h + 2), Color(0.3, 1, 0.3), false, 1.0)
	elif friendly:
		draw_rect(Rect2(-w / 2 - 1, top - 1, w + 2, _sprite_h + 2), Color(0.35, 0.7, 1.0), false, 1.0)
	if kind == "p" or kind == "m":
		var hp := int(data.get("hp", 100))
		if hp < 100 or targeted or kind == "p":
			var bw := 14.0 if _sprite_h <= 16 else 24.0
			var y := top - 3
			draw_rect(Rect2(-bw / 2, y, bw, 2), Color(0, 0, 0, 0.8))
			var col := Color(0.2, 0.9, 0.2) if hp > 60 else (Color(0.95, 0.8, 0.2) if hp > 30 else Color(0.95, 0.2, 0.2))
			draw_rect(Rect2(-bw / 2, y, bw * hp / 100.0, 2), col)
	if marker != "":
		_draw_marker(top)
	if show_name and not names_in_ui:
		var f := ThemeDB.fallback_font
		draw_string_outline(f, Vector2(-40, top - 5), str(data.get("n", "")), HORIZONTAL_ALIGNMENT_CENTER, 80, 6, 2, Color(0, 0, 0, 0.85))
		draw_string(f, Vector2(-40, top - 5), str(data.get("n", "")), HORIZONTAL_ALIGNMENT_CENTER, 80, 6, name_color())

func name_color() -> Color:
	if is_self: return Color(0.55, 1.0, 0.55)
	if bool(data.get("boss", false)): return Color(1.0, 0.55, 0.35)
	if kind == "n": return Color(0.62, 0.86, 1.0)
	return Color(1, 1, 1)

## Top of the sprite (world pixels, relative to the entity origin), for labels above it.
func label_top() -> float:
	return -float(_sprite_h) - _lift


## Marker above an NPC's name: gold "!" (quest available), silver-gold "?" (quest ready to
## turn in), or a coin bag for traders. Static (no floating).
func _draw_marker(top: float) -> void:
	var y := top - 16
	if marker == "shop":
		var tex := AssetRegistry.texture("ui", "icon_loot")
		draw_texture_rect(tex, Rect2(-5, y - 1, 10, 10), false)
		return
	var f := ThemeDB.fallback_font
	var col := Color("fbf236") if marker == "!" else Color("cbdbfc")
	draw_string_outline(f, Vector2(-8, y + 8), marker, HORIZONTAL_ALIGNMENT_CENTER, 16, 11, 3, Color("1d1d1c"))
	draw_string(f, Vector2(-8, y + 8), marker, HORIZONTAL_ALIGNMENT_CENTER, 16, 11, col)


## Attack feedback: a quick 2-px lunge toward the target and back (no new art needed).
var _lunge_tw: Tween = null
func lunge(toward: Vector2, px := 2.0) -> void:
	if sprite == null or toward.length() < 0.1:
		return
	if _lunge_tw and _lunge_tw.is_valid():
		_lunge_tw.kill()
	if not attack_frames.is_empty():
		_attack_until_ms = Time.get_ticks_msec() + 260
	var d := (toward.normalized() * px).round()
	_lunge_tw = create_tween()
	_lunge_tw.tween_property(sprite, "position", d, 0.06)
	_lunge_tw.tween_property(sprite, "position", Vector2.ZERO, 0.1)
