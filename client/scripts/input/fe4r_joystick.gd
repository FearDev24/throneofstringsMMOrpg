class_name Fe4rJoystick
extends Control
## Multi-touch virtual joystick (bottom-left). Quantizes to the 8 movement directions
## (4 straight + 4 diagonal, 45° sectors). Works with mouse via emulate_touch_from_mouse.

signal dir_changed(dir: int)

var radius := 34.0
var deadzone := 0.28
var _touch := -1
var _knob := Vector2.ZERO
var dir := 0

func _ready() -> void:
	custom_minimum_size = Vector2(radius * 2 + 8, radius * 2 + 8)
	mouse_filter = Control.MOUSE_FILTER_STOP

func _center() -> Vector2:
	return size * 0.5

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _touch == -1:
			_touch = event.index
			_update(event.position)
			accept_event()
		elif not event.pressed and event.index == _touch:
			_touch = -1
			_knob = Vector2.ZERO
			_set_dir(0)
			queue_redraw()
			accept_event()
	elif event is InputEventScreenDrag and event.index == _touch:
		_update(event.position)
		accept_event()

func _update(local_pos: Vector2) -> void:
	var v := local_pos - _center()
	if v.length() > radius:
		v = v.normalized() * radius
	_knob = v
	var n := v / radius
	var d := 0
	if n.length() >= deadzone:
		var sector := int(round(n.angle() / (PI / 4.0))) % 8   # 0 = right, 2 = down (y grows down)
		if sector < 0: sector += 8
		d = [Fe4rConst.Dir.RIGHT, Fe4rConst.Dir.DOWN_RIGHT, Fe4rConst.Dir.DOWN, Fe4rConst.Dir.DOWN_LEFT,
			Fe4rConst.Dir.LEFT, Fe4rConst.Dir.UP_LEFT, Fe4rConst.Dir.UP, Fe4rConst.Dir.UP_RIGHT][sector]
	_set_dir(d)
	queue_redraw()

func _set_dir(d: int) -> void:
	if d != dir:
		dir = d
		dir_changed.emit(d)

func release() -> void:
	_touch = -1
	_knob = Vector2.ZERO
	_set_dir(0)
	queue_redraw()

const _DIR_NOTCH := {2: 0, 6: 1, 3: 2, 7: 3, 4: 4, 8: 5, 1: 6, 5: 7}   # Dir -> notch index (0 = right, clockwise)

func _draw() -> void:
	var c := _center()
	var bs := int(radius * 2 + 6)
	draw_texture(UiArt.joystick_base(bs, _DIR_NOTCH.get(dir, -1)), (c - Vector2(bs, bs) * 0.5).round())
	var ks := int(radius * 0.9)
	draw_texture(UiArt.knob(ks, _touch >= 0), (c + _knob - Vector2(ks, ks) * 0.5).round())
