extends TestCase
## Mobile hotbar: a tap acts at once; holding also asks to configure the slot.

func _touch(b: TouchButton, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.pressed = down
	b._gui_input(e)

func test_hold_opens_the_setting_and_tap_still_acts() -> void:
	var b := TouchButton.new("", 30, true)
	b.long_press = 0.6
	var taps := [0]
	var alts := [0]
	b.pressed.connect(func(): taps[0] += 1)
	b.alt_pressed.connect(func(): alts[0] += 1)
	_touch(b, true)
	assert_eq(taps[0], 1, "acts on the first touch (combat never waits)")
	b._process(0.3)
	assert_eq(alts[0], 0, "a short hold does nothing more")
	b._process(0.4)
	assert_eq(alts[0], 1, "held 0.7 s: configure")
	b._process(1.0)
	assert_eq(alts[0], 1, "only once per hold")
	_touch(b, false)
	_touch(b, true)
	b._process(0.2)
	_touch(b, false)
	b._process(1.0)
	assert_eq(alts[0], 1, "a quick tap never opens the setting")
	b.free()

func test_off_by_default() -> void:
	var b := TouchButton.new("", 30, true)
	var alts := [0]
	b.alt_pressed.connect(func(): alts[0] += 1)
	_touch(b, true)
	b._process(2.0)
	assert_eq(alts[0], 0)
	b.free()
