class_name PetFollower
extends Node2D
## The pet following a player (net field "pet", D-094): its own node under the player's
## EntityView, drawn behind the body. It trails a little behind its owner (on the side the
## owner walks away from), catches up smoothly, walks while it moves and rests with a small
## hop. Purely visual: no tile, no hitbox, no click target.

const TRAIL_PX := 11.0
const CATCH_UP := 7.0                  # how fast it closes the distance (per second)
const STEP_MS := 140.0

var owner_view: Node2D
var def := {}
var sprite: Sprite2D
var frames := 1
var _gpos := Vector2.ZERO
var _anim := 0.0
var _left := false
var _glow := Color(0, 0, 0, 0)

func setup(p_owner: Node2D, p_def: Dictionary) -> void:
	owner_view = p_owner
	def = p_def
	show_behind_parent = true
	sprite = Sprite2D.new()
	sprite.centered = false
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var tex := AssetRegistry.texture(str(def.get("cat", "monsters")), str(def.get("sprite", "")))
	sprite.texture = tex
	var fh := tex.get_height()
	frames = maxi(1, tex.get_width() / maxi(1, fh))
	sprite.hframes = frames
	sprite.offset = Vector2(-fh / 2.0, -fh)
	var s := float(def.get("scale", 0.6))
	sprite.scale = Vector2(s, s)
	add_child(sprite)
	if str(def.get("glow", "")) != "":
		_glow = Color(str(def["glow"]))
		_glow.a = 0.28
	_gpos = owner_view.global_position + Vector2(-TRAIL_PX, 0)
	global_position = _gpos
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.25)

func leave() -> void:
	var t := create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.2)
	t.tween_callback(queue_free)

func _process(delta: float) -> void:
	if owner_view == null or not is_instance_valid(owner_view):
		return
	var facing_left := false
	var spr = owner_view.get("sprite")
	if spr is Sprite2D:
		facing_left = spr.flip_h
	var target: Vector2 = owner_view.global_position + Vector2(TRAIL_PX if facing_left else -TRAIL_PX, 1)
	var before := _gpos
	_gpos = _gpos.lerp(target, clampf(delta * CATCH_UP, 0.0, 1.0))
	if _gpos.distance_to(target) > 64.0:               # a teleport: it comes along at once
		_gpos = target
	global_position = _gpos.round()
	var moved := _gpos.x - before.x
	if absf(moved) > 0.05:
		_left = moved < 0
	sprite.flip_h = _left
	_anim += delta * 1000.0
	var walking := before.distance_to(_gpos) > 0.15
	var f := 0
	if walking and frames >= 3:
		f = 1 + int(_anim / STEP_MS) % 2
	if f < frames and sprite.frame != f:
		sprite.frame = f
	# resting: a small hop every couple of seconds
	sprite.position.y = -1.0 if (not walking and fmod(_anim, 2200.0) < 160.0) else 0.0
	queue_redraw()

func _draw() -> void:
	if _glow.a > 0.0:                                  # a soft light under battle-pass pets
		draw_circle(Vector2(0, -2), 5.0, _glow)
	draw_circle(Vector2(0, 0), 3.5, Color(0, 0, 0, 0.22))   # its shadow
