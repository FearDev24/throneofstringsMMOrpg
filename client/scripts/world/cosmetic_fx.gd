class_name CosmeticFx
extends Node
## Draws the cosmetic effect a player has equipped (net field "cfx", D-092,
## docs/STRINGS_COSMETIC_SELECTION_SYSTEM.md). Purely visual: plain Sprite2Ds, no collision, no
## Area2D, no input, so clicks and targeting go straight through; the body sprite, its
## animation and the hitbox are never touched.
##
## Layers: the "back" / "main" sprite is depth-sorted in the entity layer JUST BEHIND its own
## character (a holder node one pixel above its feet), so a building or a tree behind the
## character stays behind the wings and one in front covers them, like the body itself; only the
## small "front" aura half is a child of the character, over its own body. Floor telegraph fills
## are below, telegraph rims, names, HP bars and the HUD above. Never hiding a danger: over a
## telegraphed tile the effect fades to 30 %, and over a monster, an NPC, an object, a corpse or
## loot it would cover it fades to 35 %, so they always read through it.
##
## Behaviours (CosmeticCatalog): "continuous" plays all the time, combat included;
## "periodic_out_of_combat" follows CosmeticCycle (every 10 s, only out of combat, cut at once
## by combat, nothing queued), and at most CosmeticCatalog.max_spirits_on_screen() play at the
## same time (the viewer's own always plays).

## Viewer setting (Menu > Interface, ui_prefs [fx] cosmetics):
##   all | mine (only my own) | reduce (others' faded) | hide_large (others' manifestations hidden)
static var view_mode := "all"
static var layer: Node2D = null              # WorldView.entity_layer (y-sorted)
static var world = null                      # WorldView (boss telegraphs, for the safety fade)
static var _active := {}                     # entity id -> true: manifestations playing now
static var _tex := {}
static var _shifts := {}                     # body sheet path -> per-frame torso shift (px)

const MODES := ["all", "mine", "reduce", "hide_large"]

var view                                     # EntityView
var def := {}
var cycle: CosmeticCycle
var holder: Node2D                           # in the y-sorted layer, at the owner's feet
var back: Sprite2D
var front: Sprite2D
var _fade_check := 0
var _covers := 1.0
var _t := 0.0
var _eid := 0                                # the entity id (kept: the view may be gone at exit)
var _leaving := -1.0                         # unequipped: seconds into the closing (exit) phase

static func texture(d: Dictionary, suffix: String) -> Texture2D:
	var path := str(d.get("dir", "")) + str(d.get("sheet", "")) + suffix + ".png"
	if _tex.has(path):
		return _tex[path]
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path)
	elif bool(d.get("lab", false)) and FileAccess.file_exists(path):
		# lab prototypes live in design/ (not imported by Godot): read the PNG directly
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null:
			t = ImageTexture.create_from_image(img)
	_tex[path] = t
	return t

static func set_view_mode(m: String) -> void:
	view_mode = m if m in MODES else "all"

static func playing_count() -> int:
	return _active.size()

func setup(p_view, p_def: Dictionary) -> void:
	view = p_view
	_eid = int(p_view.id)
	def = p_def
	name = "CosmeticFx"
	_ensure_sprites()
	if def["behavior"] == "periodic_out_of_combat":
		var dur := float(def["frames"]) * float(def["frame_ms"]) / 1000.0
		# a stagger on the first wait only, from the id: players who come into view together
		# never all manifest at the same moment; every later interval is the plain 10 s
		var stagger := float((int(view.id) * 7919) % 1000) / 1000.0 * CosmeticCatalog.first_stagger_s()
		cycle = CosmeticCycle.new(CosmeticCatalog.interval_s(), dur, stagger)

## The two sprites, made again when missing: the view (or the whole map, on a layout switch)
## can leave the tree and come back, and the sprites go with it.
func _ensure_sprites() -> bool:
	if layer == null or not is_instance_valid(layer) or view == null or not is_instance_valid(view):
		return false
	if holder == null or not is_instance_valid(holder):
		holder = Node2D.new()
		holder.name = "CosmeticHolder"
		layer.add_child(holder)
		back = null
	if back == null or not is_instance_valid(back):
		back = Sprite2D.new()
		back.centered = false
		back.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		back.visible = false
		holder.add_child(back)
	if front == null or not is_instance_valid(front):
		front = Sprite2D.new()
		front.centered = false
		front.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		front.visible = false
		view.add_child(front)                # after the body sprite: drawn over it
	return true

func _exit_tree() -> void:
	_active.erase(_eid)
	if holder != null and is_instance_valid(holder):
		holder.queue_free()
	if front != null and is_instance_valid(front):
		front.queue_free()

## Taken off: continuous wings fold away through their exit phase first, then go.
func leave() -> void:
	var ph: Dictionary = def.get("phases", {})
	if cycle == null and ph.has("exit") and ph.has("loop") and is_inside_tree():
		_leaving = 0.0
	else:
		queue_free()

## How far the torso of the body's current frame is moved from frame 0 (some sheets lift the
## upper body a pixel on their walk frames): the wing roots follow it, never sliding on the back.
## Measured once per sheet from its rows 2-11.
static func torso_shift(tex: Texture2D, frame: int) -> int:
	if tex == null:
		return 0
	var key := tex.resource_path if tex.resource_path != "" else str(tex.get_rid())
	if not _shifts.has(key):
		var out: Array = []
		var img := tex.get_image()
		if img != null:
			if img.is_compressed():
				img.decompress()
			var h := img.get_height()
			var n := maxi(1, img.get_width() / maxi(1, h))
			for f in n:
				var best := 0
				var best_d := 1 << 30
				for dy in [0, -1, 1]:
					var d := 0
					for y in range(2, mini(12, h)):
						if y - dy < 0 or y - dy >= h:
							continue
						for x in h:
							if img.get_pixel(f * h + x, y) != img.get_pixel(x, y - dy):
								d += 1
					if d < best_d:
						best_d = d
						best = dy
				out.append(best)
		_shifts[key] = out
	var arr: Array = _shifts[key]
	return int(arr[frame]) if frame >= 0 and frame < arr.size() else 0

func _may_start() -> bool:
	if view.is_self:
		return true
	return _active.size() < CosmeticCatalog.max_spirits_on_screen()

func _process(delta: float) -> void:
	if not _ensure_sprites():
		return
	var frame := -1
	var in_combat := bool(view.data.get("bt", false))
	if _leaving >= 0.0:
		_leaving += delta
		var ex: Array = def["phases"]["exit"]
		frame = int(ex[0]) + int(_leaving * 1000.0 / float(def["frame_ms"]))
		if frame > int(ex[1]):
			queue_free()
			return
	elif cycle != null:
		var el := cycle.step(delta, in_combat, _may_start())
		if el >= 0.0:
			_active[_eid] = true
			frame = mini(int(el * 1000.0 / float(def["frame_ms"])), int(def["frames"]) - 1)
		else:
			_active.erase(_eid)
	else:
		_t += delta
		frame = _continuous_frame()
	var mine: bool = view.is_self
	var show: bool = frame >= 0 and not view.offscreen and view.visible
	if show and not mine:
		match view_mode:
			"mine":
				show = false
			"hide_large":
				show = def["behavior"] != "periodic_out_of_combat" and def["category"] != "spirit"
	back.visible = false
	front.visible = false
	if not show:
		return
	_place(frame, mine)

func _continuous_frame() -> int:
	var n := int(def["frames"])
	var ms := float(def["frame_ms"]) / 1000.0
	var ph: Dictionary = def.get("phases", {})
	var f := int(_t / ms)
	if ph.has("loop") and ph.has("enter"):
		var en: Array = ph["enter"]
		if f <= int(en[1]):
			return f
		var lp: Array = ph["loop"]
		return int(lp[0]) + (f - int(en[1]) - 1) % (int(lp[1]) - int(lp[0]) + 1)
	return f % n

## THE layer plan of a cosmetic in a facing (D-092 body-cosmetic layer review): which sheet
## goes behind the owner, which may come in front, the mirror, and how much of the body the
## front may cover. One function for the world, the Outfit window preview and the lab.
##   behind_body      wings: per-facing sheets; front = the root joints only (back, side)
##   above_head       halos: back half behind, near half in front, above the head only
##   around_body      auras: the near half in front, over torso / legs at FRONT_BODY_ALPHA
##   manifest_behind  spirits: behind only, no front sheet ever
## dir: "s", "n", "e" (with face_left for west) or "w".
const FRONT_BODY_ALPHA := 0.55
static func layer_plan(d: Dictionary, dir: String, face_left := false) -> Dictionary:
	var cls := str(d.get("layer_class", "around_body"))
	var west := dir == "w" or (dir == "e" and face_left)
	var facing := "e" if dir in ["e", "w"] else dir
	var back := ""
	var front := ""
	var views: Dictionary = d.get("views", {})
	if views.has(facing):
		back = str(views[facing].get("back", ""))
		front = str(views[facing].get("front", ""))
	else:                                    # an entry without per-facing sheets: one pair for all
		var layers: Array = d.get("layers", ["main"])
		back = "back" if layers.has("back") else "main"
		front = "front" if layers.has("front") else ""
	if cls == "manifest_behind":
		front = ""
	return {"class": cls, "back": back, "front": front,
		"flip": west and str(d.get("facing", "same")) in ["wings", "mirror"],
		"body_alpha": FRONT_BODY_ALPHA if cls == "around_body" else 1.0}

static var _mask_shader: Shader = null

## The front sheet's material: the head never covered, the body at body_alpha (the shader).
static func front_material(d: Dictionary, body_alpha: float) -> ShaderMaterial:
	if _mask_shader == null:
		_mask_shader = load("res://client/shaders/cosmetic_front_mask.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _mask_shader
	var hb: Array = d.get("head_box", [])
	var ax := int(d["anchor"][0])
	var ay := int(d["anchor"][1])
	if hb.size() != 4:
		hb = [ax - 8, ay - 16, ax + 8, ay - 6]
	m.set_shader_parameter("frame_w", float(d["w"]))
	m.set_shader_parameter("head_box", Vector4(hb[0], hb[1], hb[2], hb[3]))
	m.set_shader_parameter("body_box", Vector4(ax - 8, ay - 6, ax + 8, ay + 1))
	m.set_shader_parameter("body_alpha", body_alpha)
	return m

func _place(frame: int, mine: bool) -> void:
	var W := float(def["w"])
	var H := float(def["h"])
	var ax := float(def["anchor"][0])
	var ay := float(def["anchor"][1])
	var plan := layer_plan(def, view._dir, view._face_left)
	var flip: bool = plan["flip"]
	if flip:
		ax = W - ax
	# the body's top-left: the view sits at the bottom-centre of its tile, the 16 px sprite drawn
	# up from it, lifted; the torso's walk-frame lift is followed
	var body_tl: Vector2 = view.position + Vector2(-8, -16 - view._lift + torso_shift(view.sprite.texture, view.sprite.frame))
	var top := body_tl + Vector2(8 - ax, 15 - ay)
	if front.material == null:
		front.material = front_material(def, float(plan["body_alpha"]))
	var alpha := 1.0
	if not mine and view_mode == "reduce":
		alpha = 0.45
	var box := Rect2(top, Vector2(W, H))
	alpha *= _danger_fade(box)
	_fade_check -= 1
	if _fade_check <= 0:                        # a few times a second is enough
		_fade_check = 6
		_covers = _cover_fade(box, {"manifest_behind": 0.35, "behind_body": 0.6}.get(plan["class"], 1.0))
	alpha *= _covers
	# sorted one pixel behind the owner's feet: the holder carries the y, the sprite the offset
	holder.position = view.position - Vector2(0, 1)
	for pair in [[back, str(plan["back"]), top - holder.position], [front, str(plan["front"]), top - view.position]]:
		var sp: Sprite2D = pair[0]
		var key: String = pair[1]
		if key == "":
			continue
		var tx := texture(def, "" if key == "main" else "_" + key)
		if tx == null:
			continue
		sp.texture = tx
		sp.hframes = int(def["frames"])
		sp.frame = clampi(frame, 0, sp.hframes - 1)
		sp.flip_h = flip
		sp.position = pair[2]
		sp.modulate = Color(1, 1, 1, alpha)
		sp.visible = true

## A creature, NPC, object, corpse or loot under the effect (drawn before it, behind its owner):
## fade to 35 % so it always reads through. Another player behind the owner: a spirit fades to
## 35 %, wings to 60 % (player_fade); auras and halos stay (small, and a crowd would flicker).
func _cover_fade(box: Rect2, player_fade := 1.0) -> float:
	if world == null or not is_instance_valid(world):
		return 1.0
	var inner := box.grow(-3)
	var out := 1.0
	for v in world.views.values():
		if v == view or not is_instance_valid(v) or v.offscreen or not v.visible:
			continue
		if v.kind == "p" and player_fade >= 1.0:
			continue
		if v.position.y > view.position.y:
			continue                            # in front of the owner: it is drawn over the effect anyway
		var h: float = v._sprite_h
		var r := Rect2(v.position + Vector2(-h / 2.0, -h - v._lift), Vector2(h, h))
		if inner.intersects(r):
			if v.kind != "p":
				return 0.35
			out = minf(out, player_fade)
	return out

## A boss telegraph under the effect: fade it to 30 % so the marked tiles stay readable.
func _danger_fade(box: Rect2) -> float:
	if world == null or not is_instance_valid(world):
		return 1.0
	var marks: Dictionary = world.boss_marks
	if marks.is_empty():
		return 1.0
	var inner := box.grow(-4)
	for mk in marks.values():
		if mk == null or not is_instance_valid(mk):
			continue
		for c in mk.cells:
			if inner.intersects(Rect2(Vector2(c.x * 16, c.y * 16), Vector2(16, 16))):
				return 0.3
	return 1.0
