class_name UiArt
extends RefCounted
## Pixel-art HUD pieces generated at their exact on-screen size (never scaled, so they
## stay crisp on phones and PC): bronze-rimmed round buttons, the joystick base and
## knob. Cached per size/colour. Palette: DawnBringer-32 bronzes and golds, lit from the
## top-left like the rest of the art.

const OUTLINE := Color("1d1d1c")
const GOLD_HI := Color("eec39a")
const GOLD := Color("d9a066")
const BRONZE := Color("8a6f30")
const BRONZE_DK := Color("524b24")
const FACE := Color("222034")
const FACE_HI := Color("3f3f74")

static var _cache := {}

static func _light(p: Vector2, c: Vector2) -> float:
	var v := p - c
	if v.length() < 0.001:
		return 0.0
	return v.normalized().dot(Vector2(-0.7071, -0.7071))

## Round button: black outline, bevelled bronze rim, 1-px accent ring, dark glossy face.
static func button(sz: int, accent: Color, pressed := false, faint := false) -> Texture2D:
	var key := "btn|%d|%s|%s|%s" % [sz, accent.to_html(), pressed, faint]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create_empty(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(sz, sz) * 0.5
	var r := sz * 0.5
	var rim := 2.0 if sz < 30 else 3.0
	var a := 0.55 if faint else 1.0
	for y in sz:
		for x in sz:
			var p := Vector2(x + 0.5, y + 0.5)
			var d := p.distance_to(c)
			if d > r:
				continue
			var l := _light(p, c)
			var col: Color
			if d > r - 1.0:
				col = OUTLINE
			elif d > r - 1.0 - rim:
				col = GOLD_HI if l > 0.45 else (GOLD if l > 0.0 else (BRONZE if l > -0.55 else BRONZE_DK))
				if pressed: col = col.darkened(0.25)
			elif d > r - 2.0 - rim:
				col = accent.darkened(0.1) if not faint else accent.darkened(0.5)
			else:
				# face: darker towards the rim, soft gloss top-left
				var t := d / (r - 2.0 - rim)
				col = FACE.lerp(FACE_HI, clampf((1.0 - t) * 0.35 + l * 0.25, 0.0, 0.6))
				if pressed: col = col.lerp(accent, 0.25).darkened(0.2)
				if l > 0.55 and t > 0.55 and t < 0.8:
					col = col.lightened(0.18)                     # gloss crescent
			img.set_pixel(x, y, Color(col, col.a * a))
	if sz >= 40 and not faint:                                   # rivets on big buttons
		for ang in [PI * 0.25, PI * 0.75, PI * 1.25, PI * 1.75]:
			var q := c + Vector2.from_angle(ang) * (r - 1.0 - rim * 0.5)
			img.set_pixel(int(q.x), int(q.y), Color("fbf236"))
			img.set_pixel(int(q.x) + 1, int(q.y) + 1, BRONZE_DK)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex

## Joystick base: ornate ring with 8 direction notches around a recessed stone face.
static func joystick_base(sz: int, lit_dir := -1) -> Texture2D:
	var key := "joy|%d|%d" % [sz, lit_dir]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create_empty(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(sz, sz) * 0.5
	var r := sz * 0.5
	for y in sz:
		for x in sz:
			var p := Vector2(x + 0.5, y + 0.5)
			var d := p.distance_to(c)
			if d > r:
				continue
			var l := _light(p, c)
			var col: Color
			if d > r - 1.0:
				col = OUTLINE
			elif d > r - 4.0:
				col = GOLD_HI if l > 0.5 else (GOLD if l > 0.0 else (BRONZE if l > -0.5 else BRONZE_DK))
			elif d > r - 5.0:
				col = OUTLINE
			else:
				# recessed face: inner shadow at the top-left, grooves every 9 px
				var t := d / (r - 5.0)
				col = Color(0.1, 0.09, 0.13, 0.62).lerp(Color(0.18, 0.16, 0.22, 0.62), clampf(t * 0.6 - l * 0.35, 0.0, 1.0))
				if absf(d - (r - 5.0) * 0.55) < 0.6:
					col = Color(0.3, 0.26, 0.2, 0.5)
			img.set_pixel(x, y, col)
	# 8 direction notches (small triangles pointing outwards)
	for i in 8:
		var ang := i * PI / 4.0
		var dir := Vector2.from_angle(ang)
		var side := Vector2(-dir.y, dir.x)
		var lit := lit_dir == i
		var tip_col := Color("fbf236") if lit else GOLD
		for k in 4:
			var base := c + dir * (r - 9.0 + k)
			for w in range(-(3 - k), 4 - k):
				var q := base + side * w * 0.8
				img.set_pixel(int(q.x), int(q.y), tip_col if k > 0 else BRONZE_DK)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex

## Joystick knob: bronze sphere with a highlight and a small gem.
static func knob(sz: int, active := false) -> Texture2D:
	var key := "knob|%d|%s" % [sz, active]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create_empty(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(sz, sz) * 0.5
	var r := sz * 0.5
	for y in sz:
		for x in sz:
			var p := Vector2(x + 0.5, y + 0.5)
			var d := p.distance_to(c)
			if d > r:
				continue
			var l := _light(p, c)
			var t := d / r
			var v := (1.0 - t) * 0.6 + l * 0.5
			var col := OUTLINE if d > r - 1.0 else (GOLD_HI if v > 0.62 else (GOLD if v > 0.3 else (BRONZE if v > 0.0 else BRONZE_DK)))
			if d < r * 0.28:
				col = Color("d95763") if active else Color("ac3232")   # gem
				if l > 0.3 and d > r * 0.1: col = Color("fbf236") if active else Color("d95763")
			img.set_pixel(x, y, col)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex
