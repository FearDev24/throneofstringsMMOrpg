extends Node2D
## "Atlas de Fios" test demo: the isometric 2:1 style ChatGPT/Codex proposed
## (docs/art_review/styles_codex/01_atlas_de_fios), playable on its own. Not part of the game:
## no server, no game data; one small map at the east edge of Hollowmere.
##
##   godot --path . res://demos/atlas_fios/atlas_demo.tscn
## Move with WASD / arrows (diagonals too) or by clicking a tile; Space attacks a creature next to
## you; Esc quits. --capture=<dir> plays a short scripted walk and fight, saves screenshots, quits.

const ART := "res://demos/atlas_fios/art/"
const W := 20
const H := 20
const STEP_S := 0.2
const BG := Color("#344a4c")
const C_TEXT := Color("#f1e4bd")
const C_DARK := Color("#202f3d")

var ground: Node2D
var world: Node2D
var cam: Camera2D
var hud: CanvasLayer
var hp_fill: ColorRect
var hint: Label
var font: SystemFont

var blocked := {}                 # Vector2i -> true
var path_cells := {}
var hero: Dictionary
var actors: Array = []            # every Dictionary actor (hero, npc, creatures)
var portal_sprite: Sprite2D
var seam_sprite: Sprite2D
var anim_t := 0.0
var route: Array = []
var capture_dir := ""


func _ready() -> void:
	RenderingServer.set_default_clear_color(BG)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Consolas", "Courier New", "monospace"])
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	font.hinting = TextServer.HINTING_NONE
	ground = Node2D.new()
	ground.z_index = -10
	add_child(ground)
	world = Node2D.new()
	world.y_sort_enabled = true
	add_child(world)
	_build_map()
	hero = _actor("warrior", Vector2i(10, 14), "Bram", 10)
	_actor("mage", Vector2i(12, 13), "Lyra", 0, true)
	_actor("rat", Vector2i(6, 13), "", 3)
	_actor("rat", Vector2i(5, 16), "", 3)
	_actor("orc", Vector2i(14, 9), "", 6)
	cam = Camera2D.new()
	hero.node.add_child(cam)
	cam.position = Vector2(0, -20)
	_build_hud()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--capture="):
			capture_dir = a.get_slice("=", 1)
	if capture_dir != "":
		_run_capture.call_deferred()


# ------------------------------------------------------------------ map
static func iso(c: Vector2i) -> Vector2:
	return Vector2((c.x - c.y) * 32, (c.x + c.y) * 16)


static func cell_at(p: Vector2) -> Vector2i:
	var gx := (p.x / 32.0 + p.y / 16.0) / 2.0
	var gy := (p.y / 16.0 - p.x / 32.0) / 2.0
	return Vector2i(roundi(gx), roundi(gy))


func _tex(name: String) -> Texture2D:
	return load(ART + name + ".png")


func _sprite(name: String, at: Vector2, offset: Vector2, parent: Node2D) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = _tex(name)
	s.centered = false
	s.offset = offset
	s.position = at
	parent.add_child(s)
	return s


func _build_map() -> void:
	# the road from the portal: corner points joined by straight runs along the grid, so the
	# diamonds touch edge to edge (a diagonal step would leave them meeting only at a corner)
	var road := []
	var bends := [Vector2i(9, 8), Vector2i(9, 11), Vector2i(10, 11), Vector2i(10, 14), Vector2i(12, 14),
		Vector2i(12, 17), Vector2i(13, 17), Vector2i(13, 19)]
	var west := [Vector2i(9, 11), Vector2i(6, 11), Vector2i(6, 10), Vector2i(3, 10), Vector2i(3, 9), Vector2i(0, 9)]
	for line in [bends, west]:
		for i in range(line.size() - 1):
			var a: Vector2i = line[i]
			var b: Vector2i = line[i + 1]
			var c := a
			road.append(c)
			while c != b:
				c += Vector2i(signi(b.x - c.x), 0) if c.x != b.x else Vector2i(0, signi(b.y - c.y))
				road.append(c)
	for c in road:
		path_cells[c] = true
	for y in H:
		for x in W:
			var c := Vector2i(x, y)
			var h := (x * 73856093 ^ y * 19349663) & 0xffff
			var name := ("path_%d" % (h % 2)) if path_cells.has(c) else ("grass_%d" % (0 if h % 9 > 1 else 1 + h % 2))
			var s := Sprite2D.new()
			s.texture = _tex(name)
			s.position = iso(c)
			ground.add_child(s)
	# the Great Portal: a 3x2 footprint, its base at (9, 6)
	for c in [Vector2i(8, 5), Vector2i(9, 5), Vector2i(10, 5), Vector2i(8, 6), Vector2i(9, 6), Vector2i(10, 6), Vector2i(9, 7)]:
		blocked[c] = true
	portal_sprite = _sprite("portal_0", iso(Vector2i(9, 6)) + Vector2(0, 16), Vector2(-70, -126), world)
	# a house with a 2x2 footprint, its front corner below (4, 5)
	for c in [Vector2i(3, 4), Vector2i(4, 4), Vector2i(3, 5), Vector2i(4, 5)]:
		blocked[c] = true
	_sprite("house", iso(Vector2i(4, 5)) + Vector2(0, 16), Vector2(-78, -155), world)
	# trees: groves on the edges, a few alone
	var trees := [Vector2i(14, 3), Vector2i(16, 4), Vector2i(15, 6), Vector2i(17, 2), Vector2i(2, 15),
		Vector2i(1, 17), Vector2i(3, 18), Vector2i(6, 7), Vector2i(17, 14), Vector2i(18, 16), Vector2i(16, 17),
		Vector2i(1, 2), Vector2i(0, 5), Vector2i(7, 18), Vector2i(19, 9)]
	for i in trees.size():
		var c: Vector2i = trees[i]
		blocked[c] = true
		_sprite("tree_%d" % (i % 2), iso(c) + Vector2(0, 4), Vector2(-40, -104), world)
	# the seam in the weave, east of the road
	blocked[Vector2i(16, 10)] = true
	seam_sprite = _sprite("seam_0", iso(Vector2i(16, 10)) + Vector2(0, 4), Vector2(-15, -70), world)
	for c in [Vector2i(5, 9), Vector2i(13, 12), Vector2i(8, 16), Vector2i(15, 15)]:
		_sprite("stone", iso(c), Vector2(-10, -9), world)


# ------------------------------------------------------------------ actors
func _actor(kind: String, at: Vector2i, label: String, hp: int, npc := false) -> Dictionary:
	var n := Node2D.new()
	n.position = iso(at)
	world.add_child(n)
	var sh := Sprite2D.new()
	sh.texture = _tex("shadow")
	sh.position = Vector2(0, 1)
	n.add_child(sh)
	var sp := Sprite2D.new()
	sp.texture = _tex(kind)
	sp.hframes = sp.texture.get_width() / 40
	sp.centered = false
	sp.offset = Vector2(-20, -45)
	n.add_child(sp)
	if label != "":
		var l := Label.new()
		l.text = label
		l.add_theme_font_override("font", font)
		l.add_theme_font_size_override("font_size", 10)
		l.add_theme_color_override("font_color", C_TEXT)
		var bg := StyleBoxFlat.new()
		bg.bg_color = C_DARK
		bg.content_margin_left = 3
		bg.content_margin_right = 3
		l.add_theme_stylebox_override("normal", bg)
		l.position = Vector2(-int(label.length() * 3) - 3, -62)
		n.add_child(l)
	var a := {"kind": kind, "node": n, "sprite": sp, "cell": at, "home": at, "hp": hp, "max_hp": hp,
		"npc": npc, "busy": 0.0, "wander": randf_range(0.5, 1.5), "dead": false, "face_left": false}
	actors.append(a)
	return a


func _occupied(c: Vector2i, except: Dictionary = {}) -> bool:
	if c.x < 0 or c.y < 0 or c.x >= W or c.y >= H or blocked.has(c):
		return true
	for a in actors:
		if a != except and not a.dead and a.cell == c:
			return true
	return false


func _step(a: Dictionary, to: Vector2i) -> bool:
	if a.busy > 0.0 or _occupied(to, a):
		return false
	var from: Vector2i = a.cell
	a.cell = to
	a.busy = STEP_S
	var d := iso(to) - iso(from)
	_face(a, d)
	var tw := create_tween()
	tw.tween_property(a.node, "position", iso(to), STEP_S)
	var walk := [1, 2] if d.y >= 0 or a.kind == "orc" else [5, 5]
	if a.kind == "rat":
		walk = [1, 0]
	elif a.kind == "orc":
		walk = [1, 0]
	(a.sprite as Sprite2D).frame = walk[0]
	tw.parallel().tween_callback(func(): (a.sprite as Sprite2D).frame = walk[1]).set_delay(STEP_S / 2.0)
	tw.tween_callback(func(): _rest(a))
	return true


func _face(a: Dictionary, d: Vector2) -> void:
	if absf(d.x) > 0.1:
		a.face_left = d.x < 0
	(a.sprite as Sprite2D).flip_h = a.face_left


func _rest(a: Dictionary) -> void:
	if a.dead:
		return
	var sp: Sprite2D = a.sprite
	if a.kind in ["warrior", "mage"] and sp.frame == 5:
		return                    # walked up the screen: keeps showing the back
	sp.frame = 0


# ------------------------------------------------------------------ combat
func _attack() -> void:
	if hero.busy > 0.0:
		return
	var target: Dictionary = {}
	for a in actors:
		if a.npc or a == hero or a.dead:
			continue
		var d: Vector2i = a.cell - hero.cell
		if absi(d.x) <= 1 and absi(d.y) <= 1:
			target = a
			break
	hero.busy = 0.35
	var sp: Sprite2D = hero.sprite
	sp.frame = 3
	if not target.is_empty():
		_face(hero, iso(target.cell) - iso(hero.cell))
	var slash := _sprite("slash", Vector2(14 if not hero.face_left else -14, -30), Vector2(-24, -20), hero.node)
	slash.flip_h = hero.face_left
	var tw := create_tween()
	tw.tween_property(slash, "modulate:a", 0.0, 0.25)
	tw.tween_callback(slash.queue_free)
	tw.parallel().tween_callback(func(): _rest(hero)).set_delay(0.3)
	if target.is_empty():
		return
	var dmg := randi_range(1, 2)
	target.hp -= dmg
	_float(target, str(dmg), Color("#e06859"))
	_flash(target)
	if target.hp <= 0:
		_die(target)
	elif target.kind == "orc":
		_strike_back(target)


func _strike_back(orc: Dictionary) -> void:
	orc.busy = 0.6
	var tw := create_tween()
	tw.tween_interval(0.25)
	tw.tween_callback(func():
		(orc.sprite as Sprite2D).frame = 2
		_face(orc, iso(hero.cell) - iso(orc.cell))
		hero.hp = maxi(1, hero.hp - 1)
		_float(hero, "1", Color("#d9ae58"))
		_flash(hero)
		_refresh_hp())
	tw.tween_interval(0.3)
	tw.tween_callback(func(): (orc.sprite as Sprite2D).frame = 0)


func _flash(a: Dictionary) -> void:
	var sp: Sprite2D = a.sprite
	var tw := create_tween()
	tw.tween_property(sp, "modulate", Color(3, 3, 3), 0.05)
	tw.tween_property(sp, "modulate", Color.WHITE, 0.15)


func _float(a: Dictionary, text: String, c: Color) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_outline_color", C_DARK)
	l.add_theme_constant_override("outline_size", 3)
	l.position = Vector2(-4, -54)
	(a.node as Node2D).add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "position:y", -74.0, 0.6)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.6).set_delay(0.2)
	tw.tween_callback(l.queue_free)


func _die(a: Dictionary) -> void:
	a.dead = true
	var tw := create_tween()
	tw.tween_property(a.node, "modulate:a", 0.0, 0.4)
	tw.tween_interval(4.0)
	tw.tween_callback(func():
		a.cell = a.home
		(a.node as Node2D).position = iso(a.home)
		a.hp = a.max_hp
		a.dead = false)
	tw.tween_property(a.node, "modulate:a", 1.0, 0.4)


# ------------------------------------------------------------------ loop and input
func _process(delta: float) -> void:
	anim_t += delta
	var f := int(anim_t / 0.18) % 4
	portal_sprite.texture = _tex("portal_%d" % f)
	seam_sprite.texture = _tex("seam_%d" % (int(anim_t / 0.12) % 4))
	for a in actors:
		a.busy = maxf(0.0, a.busy - delta)
		if a.dead or a == hero:
			continue
		if a.kind == "orc" and a.busy == 0.0:
			(a.sprite as Sprite2D).frame = 1 if int(anim_t / 0.6) % 2 == 1 else 0
		if a.kind == "rat":
			a.wander -= delta
			if a.wander <= 0.0:
				a.wander = randf_range(0.8, 2.0)
				var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
				var to: Vector2i = a.cell + dirs[randi() % 4]
				if (to - a.home).length() <= 3.0:
					_step(a, to)
	if capture_dir != "":
		return
	var dir := Vector2i.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		dir += Vector2i(-1, -1)
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		dir += Vector2i(1, 1)
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		dir += Vector2i(-1, 1)
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		dir += Vector2i(1, -1)
	dir = Vector2i(clampi(dir.x, -1, 1), clampi(dir.y, -1, 1))
	if dir != Vector2i.ZERO:
		route.clear()
		_try_step(dir)
	elif not route.is_empty() and hero.busy == 0.0:
		var nxt: Vector2i = route.pop_front()
		if not _step(hero, nxt):
			route.clear()


## A screen direction on the diamond grid: when the straight cell is taken, slide along one axis.
func _try_step(dir: Vector2i) -> void:
	if hero.busy > 0.0:
		return
	if _step(hero, hero.cell + dir):
		return
	if dir.x != 0 and dir.y != 0:
		if not _step(hero, hero.cell + Vector2i(dir.x, 0)):
			_step(hero, hero.cell + Vector2i(0, dir.y))


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_SPACE:
			_attack()
		elif e.physical_keycode == KEY_ESCAPE:
			get_tree().quit()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var c := cell_at(get_global_mouse_position())
		route = _path(hero.cell, c)


func _path(from: Vector2i, to: Vector2i) -> Array:
	if _occupied(to, hero):
		return []
	var prev := {from: from}
	var q := [from]
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		if c == to:
			break
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
			var n: Vector2i = c + d
			if not prev.has(n) and not _occupied(n, hero):
				prev[n] = c
				q.append(n)
	if not prev.has(to):
		return []
	var out := []
	var c := to
	while c != from:
		out.push_front(c)
		c = prev[c]
	return out


# ------------------------------------------------------------------ hud
func _build_hud() -> void:
	hud = CanvasLayer.new()
	add_child(hud)
	var top := ColorRect.new()
	top.color = C_DARK
	top.size = Vector2(2000, 18)
	hud.add_child(top)
	hud.add_child(_hud_label("STRINGS  /  DEMO ATLAS DE FIOS (isométrico)", Vector2(8, 2)))
	var bottom := ColorRect.new()
	bottom.color = C_DARK
	bottom.anchor_top = 1.0
	bottom.anchor_bottom = 1.0
	bottom.anchor_right = 1.0
	bottom.offset_top = -30
	hud.add_child(bottom)
	var name := _hud_label("Bram", Vector2(8, 3))
	bottom.add_child(name)
	var back := ColorRect.new()
	back.color = Color("#594954")
	back.position = Vector2(8, 19)
	back.size = Vector2(100, 4)
	bottom.add_child(back)
	hp_fill = ColorRect.new()
	hp_fill.color = Color("#e06859")
	hp_fill.position = back.position
	hp_fill.size = back.size
	bottom.add_child(hp_fill)
	hint = _hud_label("WASD/setas ou clique: andar   Espaço: atacar   Esc: sair", Vector2(130, 8))
	bottom.add_child(hint)


func _hud_label(t: String, at: Vector2) -> Label:
	var l := Label.new()
	l.text = t
	l.position = at
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", 10)
	l.add_theme_color_override("font_color", C_TEXT)
	return l


func _refresh_hp() -> void:
	hp_fill.size.x = 100.0 * hero.hp / hero.max_hp


# ------------------------------------------------------------------ scripted capture (test)
func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(capture_dir)
	img.save_png(capture_dir.path_join(name + ".png"))
	print("shot ", name, " hero at ", hero.cell)


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _run_capture() -> void:
	await _wait(0.8)
	await _shot("01_inicio")
	for d in [Vector2i(-1, -1), Vector2i(-1, -1), Vector2i(-1, 0)]:
		_try_step(d)
		await _wait(STEP_S + 0.05)
	await _shot("02_andou_para_o_portal")
	# walk to the rats and hit one
	var rat: Dictionary = actors[2]
	rat.wander = 999.0
	route = _path(hero.cell, rat.cell + Vector2i(1, 0))
	while not route.is_empty() or hero.busy > 0.0:
		if hero.busy == 0.0 and not route.is_empty():
			_step(hero, route.pop_front())
		await _wait(0.05)
	await _wait(0.1)
	for i in 4:
		_attack()
		await _wait(0.12)
		if i == 0:
			await _shot("03_ataque")
		await _wait(0.3)
	print("rat hp ", rat.hp, " dead ", rat.dead)
	await _shot("04_depois_da_luta")
	get_tree().quit()
