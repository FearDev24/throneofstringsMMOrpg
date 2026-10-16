extends SceneTree
## Cosmetic FX lab (proposal only, never loaded by the game): an isolated scene that plays the
## spiritual cosmetics of design/cosmetic_fx on the round-two outfits, over real game captures,
## with the game's own window (640x360 base, 2x) and capture each frame to PNG.
##
##   godot --path . -s res://tools/cosmetic_fx_lab/lab.gd -- --out=<dir> [--only=views,walk,...]
##
## Everything is loaded at runtime from design/ (a .gdignore'd folder): Image.load_from_file.
## Proposed rules it demonstrates (docs/COSMETIC_FX.md):
##  * an effect is a separate VFX layer anchored on the feet; it never touches the body sprite,
##    the animation, collision or picking (no Area2D, no input: these are plain Sprite2Ds);
##  * "back" and "main" layers draw in one layer BELOW every creature, so a manifestation never
##    covers a monster, loot or another player; only the small "front" aura goes over its own body;
##  * boss telegraph rims, HP bars and the HUD stay above everything;
##  * an effect overlapping a danger (telegraph cell) or a hostile creature fades to 30 %;
##  * viewer settings: all / reduce_others / only_mine / hide_large / reduce_particles.

var FX_DIR := "res://design/cosmetic_fx/"         # --fx=res://design/cosmetic_fx_v2/ for the second round
const R2_DIR := "res://design/outfit_studio_r2/"
const SCENES := "res://design/outfit_studio_r2/_scenes/"
const PLAYER_AT := Vector2(259, 150)            # Bram in the captures (world units, the game at 2x)
const DT := 0.05                                 # capture step (s) = GIF frame time

var out_dir := ""
var only: Array = []
var ids: Array = []                              # --ids=a,b: only these effects (views, walk, compare)
var man := {}
var tex_cache := {}
var world: Node2D
var layers := {}
var rigs: Array = []
var viewer: Character = null
var mode := "all"
var intensity := 1.0
var safety := true
var dangers: Array = []                          # Rect2 in world units
var hostiles: Array = []                         # Node2D monsters (rects derived each frame)
var marks: Array = []
var BossFx: GDScript = null
var max_large := 0                               # simultaneous large manifestations on screen (0 = no limit)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
		elif a.begins_with("--only="):
			only = a.substr(7).split(",")
		elif a.begins_with("--ids="):
			ids = a.substr(6).split(",")
		elif a.begins_with("--fx="):
			FX_DIR = a.substr(5)
	if out_dir == "":
		out_dir = ProjectSettings.globalize_path("user://cosmetic_fx_lab")
	DirAccess.make_dir_recursive_absolute(out_dir)
	man = JSON.parse_string(FileAccess.get_file_as_string(FX_DIR + "manifest.json"))
	BossFx = load("res://client/scripts/world/boss_fx.gd")
	DisplayServer.window_set_size(Vector2i(1366, 768))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	# exact 2x like the game captures: the project stretch ("fractional", 640x360 base) would scale a
	# 1366x768 window by 2.133 and make the pixels uneven, so the lab scales the world itself
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	_run.call_deferred()


func want(s: String) -> bool:
	return only.is_empty() or only.has(s)


func _run() -> void:
	await process_frame
	await process_frame
	if want("views"):
		for fid in man:
			if not ids.is_empty() and not ids.has(fid):
				continue
			await scene_views(fid, 1)
			await scene_views(fid, 2)
	if want("walk"):
		for fid in man:
			if not ids.is_empty() and not ids.has(fid):
				continue
			await scene_walk(fid)
	if want("compare"):
		for fid in man:
			if not ids.is_empty() and not ids.has(fid):
				continue
			await scene_compare(fid)
	if want("legibility"):
		await scene_legibility()
	if want("modes"):
		await scene_modes()
	if want("intense"):
		await scene_intense()
	if want("perf"):
		await scene_perf()
	print("LAB DONE ", out_dir)
	quit()


# ---------------------------------------------------------------------------------------------
# textures
# ---------------------------------------------------------------------------------------------

func tex(path: String, lite := false) -> Texture2D:
	var key := path + ("#lite" if lite else "")
	if tex_cache.has(key):
		return tex_cache[key]
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null:
		return null
	img.convert(Image.FORMAT_RGBA8)
	if lite:            # "reduce particles": drop the faint stepped-alpha pixels (trails, embers, dust)
		for y in img.get_height():
			for x in img.get_width():
				if img.get_pixel(x, y).a < 0.6:
					img.set_pixel(x, y, Color(0, 0, 0, 0))
	var t := ImageTexture.create_from_image(img)
	tex_cache[key] = t
	return t


func outfit_tex(outfit: String, view: String) -> Texture2D:
	var suf: String = {"s": "_s", "side": "", "n": "_n"}[view]
	for kind in ["concept", "refined"]:
		var p := "%s%s/%s/outfit_%s%s.png" % [R2_DIR, kind, outfit, outfit, suf]
		if FileAccess.file_exists(p):
			return tex(p)
	var c := "res://assets/characters/%s%s.png" % [outfit, suf]
	if FileAccess.file_exists(c):
		return tex(c)
	return null


# ---------------------------------------------------------------------------------------------
# scene graph
# ---------------------------------------------------------------------------------------------

func new_world(bg: String, zoom := 1.0, center := PLAYER_AT) -> void:
	if world != null:
		world.queue_free()
		await process_frame
	rigs.clear()
	marks.clear()
	max_large = 0
	hostiles.clear()
	dangers.clear()
	viewer = null
	mode = "all"
	intensity = 1.0
	safety = true
	world = Node2D.new()
	root.add_child(world)
	world.scale = Vector2(2.0 * zoom, 2.0 * zoom)
	world.position = center * (1.0 - zoom) * 2.0  # zoom about the centre spot
	if bg != "":
		var s := Sprite2D.new()
		s.texture = tex(SCENES + bg + ".png")
		s.centered = false
		s.scale = Vector2(0.5, 0.5)               # the captures are the game at 2x
		s.z_index = -10
		world.add_child(s)
		# hide the capture's own player (Bram, his name and facing arrow) under plain ground two
		# tiles away (tile-aligned: left, or below in town where the fountain is on the left)
		var patch := Sprite2D.new()
		patch.texture = s.texture
		patch.centered = false
		patch.region_enabled = true
		patch.region_rect = Rect2(Vector2(506, 332) if bg == "town" else Vector2(442, 268), Vector2(64, 72))
		patch.position = Vector2(506, 268) * 0.5
		patch.scale = Vector2(0.5, 0.5)
		patch.z_index = -9
		world.add_child(patch)
	else:
		var r := ColorRect.new()
		r.color = Color8(34, 32, 44)
		r.size = Vector2(4000, 4000)
		r.position = Vector2(-2000, -2000)
		r.z_index = -10
		world.add_child(r)
	for n in ["floor", "fx_back", "entities", "rim", "bars"]:
		var l := Node2D.new()
		l.name = n
		l.z_index = {"floor": 0, "fx_back": 1, "entities": 2, "rim": 5, "bars": 6}[n]
		l.y_sort_enabled = n == "entities"
		world.add_child(l)
		layers[n] = l


class Character extends Node2D:
	var body: Sprite2D
	var sheets := {}
	var view := "s"            # s, e, w, n
	var frame := 0
	var hp := 1.0
	var bar := true
	var hostile := false
	func setup(sh: Dictionary) -> void:
		sheets = sh
		body = Sprite2D.new()
		body.centered = false
		add_child(body)
		apply()
	func apply() -> void:
		var key: String = {"s": "s", "n": "n", "e": "side", "w": "side"}[view]
		var t: Texture2D = sheets.get(key, sheets.get("side"))
		body.texture = t
		var fw := t.get_height()
		body.hframes = maxi(1, t.get_width() / fw)
		body.frame = mini(frame, body.hframes - 1)
		body.flip_h = view == "w"
		body.position = Vector2(8 - fw / 2.0, 16 - fw)
	func rect() -> Rect2:
		var fw := body.texture.get_height()
		return Rect2(position + body.position, Vector2(fw, fw))


func add_char(outfit: String, pos: Vector2, view := "s") -> Character:
	var c := Character.new()
	c.position = pos
	c.view = view
	var sh := {}
	for v in ["s", "side", "n"]:
		var t := outfit_tex(outfit, v)
		if t != null:
			sh[v] = t
	c.setup(sh)
	layers["entities"].add_child(c)
	return c


func add_monster(id: String, pos: Vector2, left := false) -> Character:
	var c := Character.new()
	c.position = pos
	c.view = "w" if left else "e"
	c.hostile = true
	c.setup({"side": tex("res://assets/monsters/%s.png" % id)})
	layers["entities"].add_child(c)
	hostiles.append(c)
	return c


class Rig extends RefCounted:
	var fid := ""
	var m := {}
	var ch: Character
	var back: Sprite2D           # in fx_back (below every creature)
	var front: Sprite2D          # child of the character (over its own body only)
	var offset := 0.0            # where in its cycle this player's effect is at t = 0
	var start := 0.0             # when the effect was switched on (wings unfold)
	var tex_main := {}           # layer -> Texture2D (normal / lite)
	var mine := false
	var stop := -1.0             # continuous wings: when they are switched off (the exit plays)
	var admitted := -1.0         # the cycle start the simultaneous-manifestation limit let through
	var active_until := -1.0


func add_rig(fid: String, ch: Character, offset := 0.0, mine := false) -> Rig:
	var r := Rig.new()
	r.fid = fid
	r.m = man[fid]
	r.ch = ch
	r.offset = offset
	r.mine = mine
	r.back = Sprite2D.new()
	r.back.centered = false
	layers["fx_back"].add_child(r.back)
	r.front = Sprite2D.new()
	r.front.centered = false
	r.front.z_index = 1
	ch.add_child(r.front)
	for lite in [false, true]:
		for l in r.m["layers"]:
			var name: String = fid + ("" if l == "main" else "_" + l)
			r.tex_main["%s%s" % [l, "#lite" if lite else ""]] = tex(FX_DIR + "sheets/" + name + ".png", lite)
			if r.m["kind"] == "wings":
				r.tex_main["side%s" % ("#lite" if lite else "")] = tex(FX_DIR + "sheets/" + fid + "_side.png", lite)
		# per-facing sheets (the corrected wings: front, back, side far + side near)
		for f in r.m.get("views", {}):
			for slot in r.m["views"][f]:
				var key: String = r.m["views"][f][slot]
				if key != "" and key != "main":
					r.tex_main["%s%s" % [key, "#lite" if lite else ""]] = tex(FX_DIR + "sheets/" + fid + "_" + key + ".png", lite)
	rigs.append(r)
	return r


## the frame of the effect at time t, or -1 when nothing shows (between two manifestations)
func fx_frame(r: Rig, t: float) -> int:
	var m := r.m
	var ms := float(m["frame_ms"]) / 1000.0
	var n := int(m["frames"])
	if m.has("interval_s"):
		var local := fposmod(t + r.offset, float(m["interval_s"]))
		var f := int(local / ms)
		return f if f < n else -1
	if m.has("phases") and m["phases"].has("loop"):
		if r.stop >= 0.0 and t >= r.stop and m["phases"].has("exit"):
			var ex: Array = m["phases"]["exit"]
			var fe := int(ex[0]) + int((t - r.stop) / ms)
			return fe if fe <= int(ex[1]) else -1
		var f := int(maxf(0.0, t - r.start) / ms)
		var enter: Array = m["phases"]["enter"]
		if f <= int(enter[1]):
			return f
		var lp: Array = m["phases"]["loop"]
		return int(lp[0]) + (f - int(enter[1]) - 1) % (int(lp[1]) - int(lp[0]) + 1)
	return posmod(int(floorf((t + r.offset) / ms)), n)


func is_large(r: Rig) -> bool:
	return r.m["kind"] == "manifestation" or r.m.has("interval_s")


## the limit on simultaneous large manifestations: a cycle that would start while the slots
## are full waits (retries every half second) instead of cutting another one short; the
## viewer's own effect always plays
func gate(r: Rig, t: float, f: int) -> int:
	if max_large <= 0 or not is_large(r) or f < 0:
		return f
	var m := r.m
	var local := fposmod(t + r.offset, float(m["interval_s"]))
	var cs := t - local
	if absf(r.admitted - cs) < 0.001:
		return f
	var active := 0
	for o: Rig in rigs:
		if o != r and o.active_until > t:
			active += 1
	if active < max_large or r.mine:
		r.admitted = cs
		r.active_until = cs + float(m["frames"]) * float(m["frame_ms"]) / 1000.0
		return f
	r.offset -= 0.5
	return -1


func update_all(t: float) -> void:
	for mk in marks:
		mk.t = clampf(t / 1.3, 0.0, 1.0)
		mk.queue_redraw()
	var host_rects: Array = []
	for h in hostiles:
		host_rects.append(h.rect().grow(-2))
	for r: Rig in rigs:
		var f := fx_frame(r, t)
		var m: Dictionary = r.m
		var lite := mode == "reduce_particles" or (mode == "reduce_others" and not r.mine)
		var alpha := intensity
		var show := f >= 0
		if mode == "only_mine" and not r.mine:
			show = false
		if mode == "hide_large" and not r.mine and is_large(r):
			show = false
		if mode == "reduce_others" and not r.mine:
			alpha *= 0.45
		if show:
			f = gate(r, t, f)
			show = f >= 0
		var W := float(m["w"])
		var H := float(m["h"])
		var ax := float(m["anchor"][0])
		var ay := float(m["anchor"][1])
		var v := r.ch.view
		var flip := false
		if m["facing"] == "wings" or m["facing"] == "mirror":
			flip = v == "w"
		if flip:
			ax = W - ax
		var top := r.ch.position + Vector2(8 - ax, 15 - ay)
		# safety: an effect over a telegraphed cell fades to 30 %; a large one over a hostile
		# creature to 60 % (it is drawn below creatures anyway, this keeps their outline clean)
		if safety and show:
			var box := Rect2(top, Vector2(W, H)).grow(-4)
			var hit := 1.0
			for d in dangers:
				if box.intersects(d):
					hit = 0.3
					break
			if hit == 1.0 and is_large(r):
				for d in host_rects:
					if box.intersects(d):
						hit = 0.6
						break
			alpha *= hit
		var suf := "#lite" if lite else ""
		r.back.visible = false
		r.front.visible = false
		if not show:
			continue
		var back_key := ""
		var front_key := ""
		if m.has("views"):
			var vv: Dictionary = m["views"].get("e" if v == "e" or v == "w" else v, {})
			back_key = str(vv.get("back", ""))
			front_key = str(vv.get("front", ""))
		elif m["kind"] == "wings":
			if v == "e" or v == "w":
				back_key = "side"
			elif v == "n":
				front_key = "main"
			else:
				back_key = "main"
		elif m["layers"].has("back"):
			back_key = "back"
			front_key = "front"
			if v == "n":          # seen from behind, the far half of the orbit is the near one
				back_key = "front"
				front_key = "back"
		else:
			back_key = "main"
		for pair in [[r.back, back_key, top], [r.front, front_key, top - r.ch.position]]:
			var sp: Sprite2D = pair[0]
			var key: String = pair[1]
			if key == "":
				continue
			sp.texture = r.tex_main[key + suf]
			sp.hframes = int(m["frames"])
			sp.frame = f
			sp.flip_h = flip
			sp.position = pair[2]
			sp.modulate = Color(1, 1, 1, alpha)
			sp.visible = true


func add_mark(cells: Array, kind := "front3") -> void:
	if BossFx == null:
		return
	for corners in [false, true]:
		var mk = BossFx.Marks.new()
		mk.kind = kind
		mk.cells = cells
		mk.color = BossFx.KIND_COL.get(kind, Color.RED)
		mk.corners_only = corners
		layers["rim" if corners else "floor"].add_child(mk)
		marks.append(mk)
	for c in cells:
		dangers.append(Rect2(Vector2(c.x * 16, c.y * 16), Vector2(16, 16)))


func add_bars() -> void:
	var bars := BarLayer.new()
	bars.lab = self
	layers["bars"].add_child(bars)


class BarLayer extends Node2D:
	var lab
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		for c in lab.layers["entities"].get_children():
			if not (c is Character) or not c.bar:
				continue
			var r: Rect2 = c.rect()
			var o := Vector2(r.position.x + r.size.x / 2 - 8, r.position.y - 4)
			draw_rect(Rect2(o, Vector2(16, 2)), Color(0.05, 0.05, 0.08, 0.9))
			draw_rect(Rect2(o, Vector2(16 * c.hp, 2)), Color(0.85, 0.2, 0.2) if c.hostile else Color(0.3, 0.85, 0.35))


# ---------------------------------------------------------------------------------------------
# capture
# ---------------------------------------------------------------------------------------------

func snap(dir: String, name: String, k: int, crop: Rect2i) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var c := crop.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	img = img.get_region(c)
	var d := out_dir.path_join(dir)
	DirAccess.make_dir_recursive_absolute(d)
	img.save_png(d.path_join("%s_%03d.png" % [name, k]))


func play(dir: String, name: String, seconds: float, crop: Rect2i, per_frame: Callable = Callable()) -> void:
	var n := int(ceil(seconds / DT))
	for k in n:
		var t := k * DT
		if per_frame.is_valid():
			per_frame.call(t)
		update_all(t)
		await snap(dir, name, k, crop)
	var meta := {"frames": n, "ms": int(DT * 1000)}
	var f := FileAccess.open(out_dir.path_join(dir).path_join(name + ".json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(meta))


func cycle_s(fid: String) -> float:
	var m: Dictionary = man[fid]
	var dur := float(m["frames"]) * float(m["frame_ms"]) / 1000.0
	if m.has("interval_s"):
		return dur + 0.6
	if m.has("phases") and m["phases"].has("loop"):
		var lp: Array = m["phases"]["loop"]
		return dur + (int(lp[1]) - int(lp[0]) + 1) * float(m["frame_ms"]) / 1000.0 + 0.3
	return dur * 2.0


## continuous wings: switched off near the end of the demo so the exit (fold) plays too
func wings_stop(fid: String, total: float) -> float:
	var m: Dictionary = man[fid]
	if m.has("interval_s") or not m.has("phases") or not m["phases"].has("exit"):
		return -1.0
	var ex: Array = m["phases"]["exit"]
	return total - (int(ex[1]) - int(ex[0]) + 1) * float(m["frame_ms"]) / 1000.0 - 0.3


func region(fid: String) -> String:
	return {"portal_chronicler": "town", "ashen_exorcist": "ashen", "thread_weaver": "frostfen",
		"herald": "town", "patchwork_knight": "frayed", "tusk_raider": "rootwood",
		"grove_keeper": "rootwood", "needlebearer": "frayed"}.get(man[fid]["outfit"], "town")


func screen(p: Vector2) -> Vector2i:          # world (unzoomed) -> screen pixels
	return Vector2i(p * 2.0)


func zscreen(p: Vector2, c: Vector2, zoom: float) -> Vector2i:   # world -> screen with the zoom pivot c
	return Vector2i((c + (p - c) * zoom) * 2.0)


## where the demo characters stand: tall effects stand four tiles lower so they fit on screen
func spot_for(fid: String) -> Vector2:
	return PLAYER_AT + (Vector2(0, 64) if float(man[fid]["h"]) > 56.0 else Vector2.ZERO)


# ---------------------------------------------------------------------------------------------
# scenes
# ---------------------------------------------------------------------------------------------

## the four facings side by side: front, side right, side left, back (real size or 2x enlarged)
func scene_views(fid: String, zoom: int) -> void:
	var m: Dictionary = man[fid]
	var W := float(m["w"])
	var Hh := float(m["h"])
	var c0 := spot_for(fid)
	await new_world(region(fid), zoom, c0)
	var gap := maxf(44.0, W * 0.8)
	var views := ["s", "e", "w", "n"]
	# the enlarged view of a wide effect keeps the zoom whole (2x) and shows front and side only
	if zoom == 2 and (3.0 * gap + W) * 4.0 > 1300.0:
		views = ["s", "e"]
	var nv := views.size()
	var total := cycle_s(fid)
	for i in nv:
		var x := c0.x + (i - (nv - 1) / 2.0) * gap
		var ch := add_char(m["outfit"], Vector2(roundf(x) - 8, c0.y), views[i])
		var r := add_rig(fid, ch, 0.0, true)
		r.stop = wings_stop(fid, total)
	var span := (nv - 1) * gap + W
	var a := zscreen(Vector2(c0.x + 8 - span / 2.0 - 6, c0.y + 15 - Hh - 6), c0, zoom)
	var b := zscreen(Vector2(c0.x + 8 + span / 2.0 + 6, c0.y + 24), c0, zoom)
	await play("views", "%s_x%d" % [fid, zoom * 2], total, Rect2i(a, b - a))


## walking right, turning, walking left, then down and up: the effect follows and turns
func scene_walk(fid: String) -> void:
	await new_world(region(fid))
	var ch := add_char(man[fid]["outfit"], spot_for(fid) + Vector2(-40, 0), "e")
	var r := add_rig(fid, ch, 0.0, true)
	if man[fid].has("interval_s"):
		r.offset = float(man[fid]["interval_s"]) - 0.8        # the manifestation comes mid-walk
	var path := [Vector2(1, 0), Vector2(1, 0), Vector2(1, 0), Vector2(1, 0), Vector2(1, 0),
		Vector2(-1, 0), Vector2(-1, 0), Vector2(-1, 0), Vector2(-1, 0), Vector2(-1, 0),
		Vector2(0, 1), Vector2(0, 1), Vector2(0, -1), Vector2(0, -1), Vector2(0, 0), Vector2(0, 0)]
	var step_s := 0.32
	var start := ch.position
	var walk := [1, 0, 2, 0]
	var per := func(t: float) -> void:
		var i := int(t / step_s)
		var p := start
		for j in mini(i, path.size()):
			p += path[j] * 16
		if i < path.size():
			var d: Vector2 = path[i]
			var u := fmod(t, step_s) / step_s
			p += d * 16 * u
			if d == Vector2.ZERO:
				ch.frame = 0
			else:
				ch.view = "e" if d.x > 0 else "w" if d.x < 0 else "s" if d.y > 0 else "n"
				ch.frame = walk[int(u * 4) % 4]
		else:
			ch.frame = 0
		ch.position = p
		ch.apply()
	var W := float(man[fid]["w"])
	var Hh := float(man[fid]["h"])
	var a := screen(start + Vector2(8 - W / 2.0 - 12, 15 - Hh - 6))
	var b := screen(start + Vector2(8 + 80 + W / 2.0 + 12, 15 + 32 + 10))
	await play("walk", fid, path.size() * step_s, Rect2i(a, b - a), per)


## without / 100 % / 60 % / 30 % / reduced particles, side by side
func scene_compare(fid: String) -> void:
	var c0 := spot_for(fid)
	await new_world(region(fid))
	var labels := ["sem", "100", "60", "30", "lite"]
	var chars: Array = []
	var W := float(man[fid]["w"])
	var Hh := float(man[fid]["h"])
	var gap := roundf(maxf(56.0, W * 0.85))
	for i in 5:
		var ch := add_char(man[fid]["outfit"], Vector2(c0.x + (i - 2) * gap, c0.y), "s")
		chars.append(ch)
		if i > 0:
			add_rig(fid, ch, 0.0, true)
	# per-rig intensity: patch alpha after update_all by re-running with per-rig settings
	var n := int(ceil(cycle_s(fid) / DT))
	var pa := screen(Vector2(c0.x + 8 - 2 * gap - W / 2.0 - 4, c0.y + 15 - Hh - 6))
	var pb := screen(Vector2(c0.x + 8 + 2 * gap + W / 2.0 + 4, c0.y + 30))
	var crop := Rect2i(pa, pb - pa)
	for k in n:
		var t := k * DT
		mode = "all"
		intensity = 1.0
		update_all(t)
		for i in range(1, 5):
			var r: Rig = rigs[i - 1]
			var a: float = [1.0, 1.0, 0.6, 0.3, 1.0][i]
			for sp in [r.back, r.front]:
				sp.modulate.a = a
			if i == 4:
				for pair in [[r.back, "back"], [r.front, "front"]]:
					var sp: Sprite2D = pair[0]
					if sp.visible and sp.texture != null:
						for key in r.tex_main:
							if r.tex_main[key] == sp.texture and not key.ends_with("#lite"):
								sp.texture = r.tex_main[key + "#lite"]
								break
		await snap("compare", fid, k, crop)
	var f := FileAccess.open(out_dir.path_join("compare").path_join(fid + ".json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"frames": n, "ms": int(DT * 1000), "labels": labels}))


func effects_by_outfit() -> Array:
	var a: Array = []
	for fid in man:
		if not fid.ends_with("_b"):                  # one entry per effect (alternative A stands in)
			a.append([fid, man[fid]["outfit"]])
	return a


## an effect id in this round: the A alternative when the effect has two
func F(fid: String) -> String:
	return fid if man.has(fid) else fid + "_a"


## the six legibility situations, at real size in real captures
func scene_legibility() -> void:
	var c0 := PLAYER_AT
	var all := effects_by_outfit()
	var crop := Rect2i(Vector2i(0, 20), Vector2i(1060, 598))       # the map area of the HUD
	# 1 solo
	await new_world("town")
	add_rig("asas_do_arauto", add_char("herald", c0, "s"), 0.0, true)
	add_bars()
	await play("legibility", "1_solo", 2.0, crop)
	# 2 versus monsters (rootwood): a manifestation fires while the player fights
	await new_world("rootwood")
	var me := add_char("tusk_raider", c0, "e")
	add_rig(F("avatar_carmesim"), me, float(man[F("avatar_carmesim")]["interval_s"]) - 0.1, true)
	add_monster("rootbound_shambler", c0 + Vector2(16, 0), true)
	add_monster("rootbound_shambler", c0 + Vector2(16, -16), true)
	add_monster("bog_lurker", c0 + Vector2(-16, -16))
	add_bars()
	await play("legibility", "2_monstros", 1.8, crop)
	# 3 group of five (each with a different effect)
	await new_world("frostfen")
	var grp := [["sentinela_fantasma", "warden"], ["chamas_da_alma", "ashen_exorcist"], ["tecelagem_arcana", "thread_weaver"],
		["coroa_espectral", "portal_chronicler"], ["lobo_ancestral", "huntsman"]]
	for i in 5:
		var ch := add_char(grp[i][1], c0 + Vector2((i - 2) * 18, (i % 2) * 14), "s")
		add_rig(grp[i][0], ch, 0.4 * i + float(man[grp[i][0]].get("interval_s", 0.0)) - 0.3, i == 0)
	add_monster("rimewisp", c0 + Vector2(0, -40))
	add_monster("glacier_brute", c0 + Vector2(40, -36), true)
	add_bars()
	await play("legibility", "3_grupo5", 2.0, crop)
	# 4 crowd: all ten effects plus plain players in town, manifestations peaking together
	await crowd("town", c0)
	await play("legibility", "4_multidao", 2.4, crop)
	# 5 boss arena: telegraphs under a crowd of effects, safety on and off
	for s in [true, false]:
		await boss_arena(c0)
		safety = s
		await play("legibility", "5_boss_" + ("seguro" if s else "sem_regra"), 1.6, crop)
	# 6 light vs dark
	for bg in ["town", "sewers"]:
		await crowd(bg, c0)
		await play("legibility", "6_" + bg, 1.6, crop)


func crowd(bg: String, c0: Vector2) -> void:
	await new_world(bg)
	var all := effects_by_outfit()
	var spots := [Vector2(0, 0), Vector2(-32, -16), Vector2(32, -16), Vector2(-64, 16), Vector2(64, 16), Vector2(-16, 32),
		Vector2(16, -40), Vector2(-48, -48), Vector2(48, 40), Vector2(96, -24)]
	for i in all.size():
		var ch := add_char(all[i][1], c0 + spots[i], ["s", "e", "w", "n"][i % 4])
		var fid: String = all[i][0]
		add_rig(fid, ch, float(man[fid].get("interval_s", 0.0)) - 0.1 - 0.08 * i, i == 3)   # the viewer: the Herald
	for i in 4:
		add_char(["warrior", "mage", "archer", "cleric"][i], c0 + Vector2(-96 + i * 24, 56), "s")
	add_monster("goblin", c0 + Vector2(-80, -8))
	add_monster("rat", c0 + Vector2(80, 0), true)
	add_bars()


func boss_arena(c0: Vector2) -> void:
	await new_world("rootwood")
	var boss := add_monster("blightroot_colossus", c0 + Vector2(-8, -48))
	boss.hp = 0.6
	var party := [["asas_do_abismo", "patchwork_knight"], [F("avatar_carmesim"), "tusk_raider"], [F("guardiao_das_cordas"), "needlebearer"],
		["espirito_da_floresta", "grove_keeper"], ["sentinela_fantasma", "warden"]]
	var spots := [Vector2(-24, 0), Vector2(8, 8), Vector2(40, 0), Vector2(-40, 24), Vector2(24, 32)]
	for i in 5:
		var ch := add_char(party[i][1], c0 + spots[i], "n")
		add_rig(party[i][0], ch, float(man[party[i][0]]["interval_s"]) - 0.2 - 0.1 * i, i == 0)
	# the colossus slams the column in front of it: three cells wide, three deep
	var tl := Vector2i(int(floor((c0.x - 24) / 16.0)), int(floor(c0.y / 16.0)))
	var cells: Array = []
	for dx in 3:
		for dy in 3:
			cells.append(Vector2i(tl.x + dx, tl.y - 1 + dy))
	add_mark(cells, "front3")
	add_bars()


## the crowd under each viewer setting
func scene_modes() -> void:
	var c0 := PLAYER_AT
	var crop := Rect2i(Vector2i(0, 20), Vector2i(1060, 598))
	for md in ["all", "reduce_others", "only_mine", "hide_large", "reduce_particles"]:
		await crowd("town", c0)
		mode = md
		await play("modes", md, 2.4, crop)


## the most intense case: a group of five whose large manifestations all fire at once, in
## the open with monsters and in the boss arena, with and without the safety rule and the
## simultaneous-manifestation limit
func scene_intense() -> void:
	var c0 := PLAYER_AT
	var crop := Rect2i(Vector2i(0, 20), Vector2i(1060, 598))
	var big := [[F("avatar_carmesim"), "tusk_raider"], [F("guardiao_das_cordas"), "needlebearer"], ["sentinela_fantasma", "warden"],
		["espirito_da_floresta", "grove_keeper"], ["lobo_ancestral", "huntsman"]]
	for lim in [0, 2]:
		await new_world("rootwood")
		max_large = lim
		var spots := [Vector2(-32, 0), Vector2(0, 8), Vector2(32, 0), Vector2(-16, 32), Vector2(16, 32)]
		for i in 5:
			var ch := add_char(big[i][1], c0 + spots[i], "s")
			add_rig(big[i][0], ch, float(man[big[i][0]]["interval_s"]) - 0.2, i == 0)
		add_monster("rootbound_shambler", c0 + Vector2(-48, -32), true)
		add_monster("sporecap", c0 + Vector2(48, -24))
		add_monster("bog_lurker", c0 + Vector2(64, 16), true)
		add_bars()
		await play("legibility", "3_grupo5_intenso" + ("" if lim == 0 else "_limite%d" % lim), 3.2, crop)
	for cfg in [[true, 0, "5_boss_intenso"], [false, 0, "5_boss_intenso_sem_regra"], [true, 2, "5_boss_intenso_limite2"]]:
		await new_world("rootwood")
		safety = cfg[0]
		max_large = cfg[1]
		var boss := add_monster("blightroot_colossus", c0 + Vector2(-8, -48))
		boss.hp = 0.45
		var spots := [Vector2(-40, 8), Vector2(-8, 16), Vector2(24, 8), Vector2(-24, 40), Vector2(8, 40)]
		for i in 5:
			var ch := add_char(big[i][1], c0 + spots[i], "n")
			add_rig(big[i][0], ch, float(man[big[i][0]]["interval_s"]) - 0.2, i == 0)
		var tl := Vector2i(int(floor((c0.x - 24) / 16.0)), int(floor(c0.y / 16.0)))
		var cells: Array = []
		for dx in 3:
			for dy in 3:
				cells.append(Vector2i(tl.x + dx, tl.y - 1 + dy))
		add_mark(cells, "front3")
		add_bars()
		await play("legibility", cfg[2], 3.2, crop)
	max_large = 0
	for lim in [0, 3]:
		await crowd("town", c0)
		max_large = lim
		await play("modes", "limite_%d" % lim if lim else "sem_limite", 3.2, crop)


## many characters with effects, real time: frame time, draw calls, texture memory
func scene_perf() -> void:
	var res := {}
	var all := effects_by_outfit()
	for n in [0, 25, 50, 100, 200, 400]:
		await new_world("town")
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for i in n:
			var e: Array = all[i % all.size()]
			var ch := add_char(e[1], Vector2(rng.randf_range(20, 500), rng.randf_range(30, 290)), ["s", "e", "w", "n"][i % 4])
			add_rig(e[0], ch, rng.randf() * 10.0)
		for i in 30:
			update_all(i * 0.016)
			await process_frame
		var t0 := Time.get_ticks_usec()
		var frames := 0
		var worst := 0
		var last := t0
		var upd_us := 0
		while Time.get_ticks_usec() - t0 < 3000000:
			var u0 := Time.get_ticks_usec()
			update_all((u0 - t0) / 1000000.0)
			upd_us += Time.get_ticks_usec() - u0
			await process_frame
			var now := Time.get_ticks_usec()
			worst = maxi(worst, now - last)
			last = now
			frames += 1
		var el := (Time.get_ticks_usec() - t0) / 1000000.0
		res[str(n)] = {"fps": snappedf(frames / el, 0.1), "frame_ms": snappedf(el * 1000.0 / frames, 0.01),
			"worst_ms": snappedf(worst / 1000.0, 0.01), "update_ms": snappedf(upd_us / 1000.0 / frames, 0.001),
			"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			"objects": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			"tex_mem_mb": snappedf(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, 0.01),
			"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT)}
		print("perf ", n, " ", res[str(n)])
	# the sheets alone: size of every effect texture in VRAM (RGBA8)
	var bytes := 0
	for fid in man:
		for l in man[fid]["layers"]:
			bytes += int(man[fid]["w"]) * int(man[fid]["frames"]) * int(man[fid]["h"]) * 4
		if man[fid]["kind"] == "wings":
			bytes += int(man[fid]["w"]) * int(man[fid]["frames"]) * int(man[fid]["h"]) * 4
	res["sheets_kb"] = snappedf(bytes / 1024.0, 0.1)
	res["gpu"] = RenderingServer.get_video_adapter_name()
	res["renderer"] = ProjectSettings.get_setting("rendering/renderer/rendering_method")
	var f := FileAccess.open(out_dir.path_join("perf.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(res, " "))
