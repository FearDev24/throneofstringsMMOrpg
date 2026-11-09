class_name EntityView
extends Node2D
## Visual for one replicated entity. Positions come from the server (tiles); the view
## interpolates pixel-by-pixel over the server step time and plays the sheet
## [IDLE][WALK_A][WALK_B] (+ optional [BLINK][ATTACK_A][ATTACK_B][CAST_A][CAST_B], see
## docs/ANIMATION.md) with data-driven timing from sprites.json. Facing: RIGHT = base
## sprite, LEFT = flip_h. UP/DOWN show "<sheet>_n" / "<sheet>_s" when that art exists
## (walking away / toward the viewer); without it they keep the last horizontal facing.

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
var attack_frames: Array = []     # pose played on melee hits and shots (sprites.json; monsters: [6])
var _attack_until_ms := 0
var idle_bob_ms := 520            # 1-px breathing while standing (data: sprites.json)
var walk_bob_px := 1
var stride_px := 0                # >0: walk frames follow the distance walked (feet never slide)
var blink_frame := -1             # idle life: the eyes close for a moment every blink_ms (no body motion)
var blink_ms := 0
var cast_frames: Array = []       # pose played when casting a spell or throwing a rune
var pose_ms := 90
var _pose: Array = []
var _pose_t := 0.0
var _pose_len := 0.0
var _stride := 0.0
var _ring_t := 0.0                # target ring animation clock
var _ring_step := -1
var _phase_ms := 0.0              # desync creatures so they do not breathe in unison
var targeted := false
var followed := false
var friendly := false
var is_self := false
var _pull_ms := -1.0               # boss lever: the pull animation (frames 1 -> 2 -> 1 -> 0)
var look := Vector2i.ZERO          # own character: the direction it faces (server look_dir)
var show_name := false
## PC layout: the map is zoomed (maybe by a fraction), so names are drawn by the HUD at
## screen resolution with an outline instead of here (they would be scaled and blurry).
static var names_in_ui := false
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _t := 1.0
var _dur := 0.25
var _walk_until_ms := 0
## Server simulation step (hello_ok.tick): steps land on whole ticks.
static var tick_ms := 50
## Off screen (WorldView culls every few frames): no animation work; the sprite jumps to
## its tile when it comes back into view.
var offscreen := false
var _anim_ms := 0.0
var _sprite_h := 16
## Depth: creatures stand LIFT px above the tile bottom, so the one in front overlaps the
## feet of the one behind, like classic tile MMOs (no ground shadow: user preference).
const LIFT := 3
var _lift := 0
var marker := ""                    # NPCs: "!" quest available, "?" quest ready to turn in, "shop"
## Four directions (docs/ANIMATION.md): "e" = the side sheet (flipped for west), "s" / "n" =
## the front / back sheets, laid out like the side sheet (poses included), when they exist.
## The facing follows the last step (a diagonal step faces its side) and turns toward whoever
## is attacked, and stays until the next step.
var _dir := "e"
var _face_left := false
var _side_tex: Texture2D
var _dir_tex := {}
var _side_lists := {}
var _seen_look := Vector2i.ZERO
var _turned_ms := -100000
## How far up the name is moved so it does not touch a neighbour's (WorldView lays them out).
var name_lift := 0.0

static func anim_for(sprite_id: String) -> Dictionary:
	if _anim_cfg.is_empty():
		var d = DefUtil.load_json(GameData.DATA_DIR + "sprites.json")
		_anim_cfg = d if d is Dictionary else {"default": {}}
	var def: Dictionary = _anim_cfg.get("default", {})
	var sprites: Dictionary = _anim_cfg.get("sprites", {})
	var s: Dictionary = sprites.get(sprite_id, {})
	if s.is_empty() and sprite_id.begins_with("outfit_"):
		s = sprites.get("warrior", {})          # outfits share the vocations' 8-frame layout and timing
	return {
		"frame_ms": int(s.get("frame_ms", def.get("frame_ms", 150))),
		"idle": s.get("idle_frames", def.get("idle_frames", [0])),
		"walk": s.get("walk_frames", def.get("walk_frames", [1, 2])),
		"attack": s.get("attack_frames", def.get("attack_frames", [])),
		"idle_bob_ms": int(s.get("idle_bob_ms", def.get("idle_bob_ms", 0))),
		"walk_bob_px": int(s.get("walk_bob_px", def.get("walk_bob_px", 0))),
		"stride_px": int(s.get("stride_px", def.get("stride_px", 0))),
		"blink_frame": int(s.get("blink_frame", def.get("blink_frame", -1))),
		"blink_ms": int(s.get("blink_ms", def.get("blink_ms", 0))),
		"attack_frames": s.get("attack_frames", def.get("attack_frames", [])),
		"cast_frames": s.get("cast_frames", def.get("cast_frames", [])),
		"pose_ms": int(s.get("pose_ms", def.get("pose_ms", 90))),
		# the back and front sheets' own walk, when a sprite has one (the owner's knight, D-134:
		# four steps in order there, two on the side): null keeps the classic [1, 0, 2, 0]
		"dir_walk": s.get("dir_walk_frames", null),
		"dir_stride_px": int(s.get("dir_stride_px", -1)),
		"dir_blink_frame": int(s.get("dir_blink_frame", 3)),
	}

## Frames in a sheet of square frames laid out in a row (48x16 = 3, 128x16 = 8).
## Art that is not a whole number of squares (e.g. the 80x64 fountain) is one frame.
static func frame_count(tex: Texture2D) -> int:
	var w := tex.get_width()
	var h := tex.get_height()
	if h <= 0 or w < h * 2 or w % h != 0:
		return 1
	return w / h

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
	_cat = cat
	_sid = sid
	_load_sheet(sid)
	_apply_dye(e)
	_apply_cosmetic(e)
	_apply_pet(e)
	_phase_ms = float((id * 137) % 997)
	show_name = kind == "p" or kind == "n" or bool(e.get("boss", false))
	z_index = -1 if kind == "c" or (kind == "f" and not bool(e.get("bar", false))) else 0
	tile = Vector2i(int(e["x"]), int(e["y"]))
	position = tile_to_px(tile)
	_from = position
	_to = position
	_face_left = bool(e.get("fl", false))
	sprite.flip_h = _face_left
	if kind == "c":
		# a fresh body fades in while the creature's death effect fades out
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, 0.3)
	queue_redraw()

var _cat := ""
var _sid := ""

## The sheet and its animation timing (again when a player changes outfit, docs/OUTFITS.md).
func _load_sheet(sid: String) -> void:
	var tex := AssetRegistry.texture(_cat, sid)
	sprite.texture = tex
	_side_tex = tex
	_dir_tex.clear()
	if kind in ["p", "n"]:
		for d in ["s", "n", "w"]:               # "w": an optional sheet drawn facing left (D-134)
			if AssetRegistry.has_final(_cat, sid + "_" + d):
				_dir_tex[d] = AssetRegistry.texture(_cat, sid + "_" + d)
	frames = frame_count(tex)   # square frames: 3 (old), 7 (monsters), 8 (vocations with poses)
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
	if kind in ["p", "n", "m"]:
		stride_px = int(a["stride_px"])
		blink_frame = int(a["blink_frame"]) if int(a["blink_frame"]) < frames else -1
		blink_ms = int(a["blink_ms"])
		attack_frames = _valid(a["attack_frames"])
		cast_frames = _valid(a["cast_frames"])
		pose_ms = maxi(40, int(a["pose_ms"]))
	_side_lists = {"idle": idle_frames, "walk": walk_frames, "blink": blink_frame, "frames": frames,
		"stride": stride_px, "dir_walk": a["dir_walk"], "dir_stride": int(a["dir_stride_px"]), "dir_blink": int(a["dir_blink_frame"])}
	var keep := _dir
	_dir = "e"
	_set_dir(keep)

## Shows the sheet for direction `d` ("e", "s" or "n"); a direction without art keeps the side
## sheet. The side sheet also comes back for a pose (attack / cast).
func _set_dir(d: String) -> void:
	_dir = d
	var use_dir := _dir != "e" and _dir_tex.has(_dir)
	var tex: Texture2D = _dir_tex[_dir] if use_dir else _side_tex
	if tex == null or sprite.texture == tex:
		return
	sprite.texture = tex
	if use_dir:
		frames = frame_count(tex)
		idle_frames = [0]
		walk_frames = [1, 0, 2, 0] if frames >= 3 else [0]
		var dw = _side_lists.get("dir_walk", null)
		if dw is Array and not dw.is_empty():
			walk_frames = _valid(dw)
		if int(_side_lists.get("dir_stride", -1)) > 0:
			stride_px = int(_side_lists["dir_stride"])
		var db := int(_side_lists.get("dir_blink", 3))
		blink_frame = db if db >= 0 and frames > db and _dir == "s" else -1
		if frames < 8:
			_pose = []                    # an older 4-frame sheet has no poses
	else:
		frames = int(_side_lists.get("frames", frame_count(tex)))
		idle_frames = _side_lists.get("idle", [0])
		walk_frames = _side_lists.get("walk", [1, 2])
		blink_frame = int(_side_lists.get("blink", -1))
		stride_px = int(_side_lists.get("stride", stride_px))
	sprite.hframes = frames
	sprite.frame = 0
	sprite.flip_h = _face_left and not use_dir

## Turns toward a spot (the one being attacked): mostly sideways = the side view facing it,
## mostly up or down = the back or front view. Kept until the next step.
func face_toward(p: Vector2) -> void:
	var d := p - position
	if d.length() < 1.0:
		return
	if absf(d.x) >= absf(d.y):
		_face_left = d.x < 0
		_set_dir("e")
		sprite.flip_h = _face_left
	else:
		_set_dir("s" if d.y > 0 else "n")
	_turned_ms = Time.get_ticks_msec()

## Players: the outfit's colours (OutfitLook, a shader that swaps the dye colours).
func _apply_dye(e: Dictionary) -> void:
	if kind != "p" or sprite == null:
		return
	sprite.material = OutfitLook.material(str(e.get("of", "")), e.get("oc", [0, 0]))
	# an outfit with an aura (outfits.json "aura": the Herald's) glows around its wearer
	_aura = bool(OutfitLook.outfit(str(e.get("of", ""))).get("aura", false))
	queue_redraw()

## Players: the cosmetic effect equipped (net "cfx", D-092), its own node and layer; the body,
## its animation and the hitbox are untouched. An id this client does not know shows nothing.
var cosmetic: CosmeticFx = null
func _apply_cosmetic(e: Dictionary) -> void:
	if kind != "p":
		return
	var cid := str(e.get("cfx", ""))
	if cosmetic != null and is_instance_valid(cosmetic):
		if cosmetic.def.get("id", "") == cid:
			return
		cosmetic.leave()                        # wings fold away before they go
		cosmetic = null
	if cid == "" or not CosmeticCatalog.exists(cid):
		return
	cosmetic = CosmeticFx.new()
	cosmetic.setup(self, CosmeticCatalog.get_def(cid))
	add_child(cosmetic)

## Players: the pet following them (net "pet", D-094), its own node drawn behind the body.
var pet: PetFollower = null
func _apply_pet(e: Dictionary) -> void:
	if kind != "p":
		return
	var pid := str(e.get("pet", ""))
	if pet != null and is_instance_valid(pet):
		if pet.def.get("id", "") == pid:
			return
		pet.leave()
		pet = null
	if pid == "" or not PetCatalog.exists(pid):
		return
	pet = PetFollower.new()
	add_child(pet)
	pet.setup(self, PetCatalog.get_def(pid))

## Pose frame lists from sprites.json, kept only when this sheet really has every frame
## (old 3-frame sheets simply play no pose).
func _valid(list) -> Array:
	var out: Array = []
	if list is Array:
		for f in list:
			if int(f) < frames:
				out.append(int(f))
		if out.size() != (list as Array).size():
			out.clear()
	return out

## Plays the attack or cast pose once (pose_ms per frame, the last frame held a moment).
## Returns false when this sprite has no such pose.
func play_pose(which: String) -> bool:
	var list: Array = attack_frames if which == "attack" else cast_frames
	if list.is_empty():
		return false
	_pose = list
	_pose_t = 0.0
	_pose_len = (list.size() * pose_ms + (120 if which == "attack" else 180)) / 1000.0
	return true

func update_state(e: Dictionary) -> void:
	if e.has("cnd"):
		_set_conditions(int(e["cnd"]))
	if sprite:
		sprite.self_modulate = Color(0.62, 0.78, 1.25) if bool(e.get("sl", false)) else Color.WHITE   # bound (Binding Rune)
		if bool(e.get("fury", false)) and not bool(e.get("sl", false)):
			sprite.self_modulate = Color(1.3, 0.72, 0.68)                # furious creature: a red flush
		if bool(e.get("enr", false)) and not bool(e.get("sl", false)):
			sprite.self_modulate = Color(1.35, 0.8, 0.72)                # a boss's last stand (D-087)
	var nt := Vector2i(int(e["x"]), int(e["y"]))
	if nt != tile:
		if GridUtil.dist(nt, tile) > 2 and bool(e.get("dash", false)):
			# a boss's charge (D-087): a fast glide over the whole line, not a jump
			_from = position
			_to = tile_to_px(nt)
			_t = 0.0
			_dur = maxf(0.08, int(e.get("st", 300)) / 1000.0)
			_walk_until_ms = Time.get_ticks_msec() + int(_dur * 1000.0) + 90
			if nt.x != tile.x:
				_face_left = nt.x < tile.x
		elif GridUtil.dist(nt, tile) > 2:
			position = tile_to_px(nt)
			_from = position
			_to = position
			_t = 1.0
		else:
			# Tibia-like: one tile per step, gliding exactly over the server's step time.
			# (A "continuous" cadence glide was tried and made walking drift and stall.)
			_from = position
			_to = tile_to_px(nt)
			_t = 0.0
			var step := nt - tile
			if step.x != 0:
				_face_left = step.x < 0           # a diagonal step faces its side too
				_set_dir("e")
			elif step.y != 0:
				_set_dir("s" if step.y > 0 else "n")
			_dur = maxf(0.06, int(e.get("st", 250)) / 1000.0)
			_walk_until_ms = Time.get_ticks_msec() + int(_dur * 1000.0) + 90
		tile = nt
	if kind == "p":                             # a new outfit, addons or colours (docs/OUTFITS.md)
		if str(e.get("s", "")) != str(data.get("s", "")):
			_load_sheet(str(e.get("s", "")))
		if str(e.get("of", "")) != str(data.get("of", "")) or str(e.get("oc", [])) != str(data.get("oc", [])):
			_apply_dye(e)
		if str(e.get("cfx", "")) != str(data.get("cfx", "")) or (str(e.get("cfx", "")) != "" and cosmetic == null):
			_apply_cosmetic(e)                  # independent of the outfit (D-092)
		if str(e.get("pet", "")) != str(data.get("pet", "")) or (str(e.get("pet", "")) != "" and pet == null):
			_apply_pet(e)                       # D-094
	# the server's facing counts when it changes and we did not just turn on our own (a step
	# or an attack seen here comes first)
	var fl := bool(e.get("fl", false))
	if fl != bool(data.get("fl", fl)) and Time.get_ticks_msec() - _turned_ms > 400:
		_face_left = fl
	data = e
	sprite.flip_h = _face_left and (_dir == "e" or not _dir_tex.has(_dir))
	queue_redraw()

func set_offscreen(off: bool) -> void:
	if off == offscreen:
		return
	offscreen = off
	if not off and _t < 1.0:
		_t = 1.0
		position = _to
	set_process(not off)

func visual_center() -> Vector2:
	return position + Vector2(0, -_sprite_h / 2 - _lift)

func _process(delta: float) -> void:
	# hit-stop (pixelfx pack): a creature caught by a heavy blow holds still for a few frames;
	# your own character keeps moving (only its pose holds), so the controls never lag
	var frozen := Time.get_ticks_msec() < _freeze_until_ms
	for n in _cond_nodes.values():                     # condition loops, 8 frames a second
		n.frame = int(Time.get_ticks_msec() / 125) % n.hframes
	if frozen and not is_self:
		return
	if _t < 1.0:
		var before := position
		_t = minf(1.0, _t + delta / _dur)
		position = _from.lerp(_to, _t).round()
		_stride += absf(position.x - before.x) + absf(position.y - before.y)
	_anim_ms += delta * 1000.0
	var walking := Time.get_ticks_msec() < _walk_until_ms
	var bob := 0
	if not _pose.is_empty():
		_pose_t += delta
		if _pose_t >= _pose_len:
			_pose = []
	if is_self and look != _seen_look:
		# your own character turning in place (VIRAR, or a step blocked by a wall)
		_seen_look = look
		if look.y != 0 and look.x == 0:
			_set_dir("s" if look.y > 0 else "n")
		elif look.x != 0:
			_face_left = look.x < 0
			_set_dir("e")
			sprite.flip_h = _face_left
	if frames >= 3 or (kind == "o" and frames >= 2):
		var list: Array = walk_frames if walking else idle_frames
		if Time.get_ticks_msec() < _attack_until_ms:
			list = attack_frames
		if list.is_empty():
			list = [0]
		var idx := int((_anim_ms + (0.0 if walking else _phase_ms)) / frame_ms) % list.size()
		if walking and stride_px > 0 and list == walk_frames:
			idx = int(_stride / stride_px) % list.size()     # the step follows the pixels walked
		var f := int(list[idx])
		if not _pose.is_empty():
			f = int(_pose[mini(int(_pose_t * 1000.0 / pose_ms), _pose.size() - 1)])
		elif not walking and blink_frame >= 0 and blink_ms > 0 and f == 0:
			# idle life: a short blink now and then, out of step between characters
			if fmod(_anim_ms + _phase_ms * 3.0, float(blink_ms)) > blink_ms - 130:
				f = blink_frame
		if _pull_ms >= 0.0:
			_pull_ms += delta * 1000.0
			f = 1 if _pull_ms < 110.0 else (2 if _pull_ms < 900.0 else (1 if _pull_ms < 1010.0 else 0))
			if _pull_ms >= 1010.0:
				_pull_ms = -1.0
		if f < frames and sprite.frame != f and not frozen:
			sprite.frame = f
		if walking:
			bob = walk_bob_px * (idx % 2)
	# a side view drawn facing left (the owner's knight, D-134): used instead of mirroring
	if _dir == "e" and _dir_tex.has("w"):
		var want: Texture2D = _dir_tex["w"] if _face_left else _side_tex
		if sprite.texture != want:
			sprite.texture = want
		if sprite.flip_h:
			sprite.flip_h = false
	if not walking and idle_bob_ms > 0:
		bob = int((_anim_ms + _phase_ms) / idle_bob_ms) % 2
	var oy := -float(_sprite_h) - bob - _lift
	if sprite.offset.y != oy:
		sprite.offset.y = oy
	if kind == "c":
		_glow_step(delta)
	elif lit:
		_glow_t += delta
		queue_redraw()
	if _aura or bool(data.get("enr", false)):
		queue_redraw()
	if targeted or followed:
		# target ring: the corner brackets step out and back by a pixel (4 steps a second)
		_ring_t += delta
		var st := int(_ring_t * 4.0) % 4
		if st != _ring_step:
			_ring_step = st
			queue_redraw()

## Dungeon object open or lit for this character (S_DUNGEON, D-084): embers rising from it
## and a warm pulse at its base. Only the character who earned it sees it. An object whose art
## has a `<sprite>_lit` version shows it while lit (a purified spring, an open valve, D-089).
var lit := false:
	set(v):
		if v == lit:
			return
		lit = v
		_apply_lit()

func _apply_lit() -> void:
	if kind != "o" or sprite == null or _sid == "":
		return
	var alt := _sid + "_lit"
	var use := alt if lit and AssetRegistry.has_final(_cat, alt) else _sid
	var tex := AssetRegistry.texture(_cat, use)
	if tex and sprite.texture != tex:
		sprite.texture = tex
		_side_tex = tex
		# each state has its own sheet and loop (Art Pass 3.1: a still portal, a turning vortex)
		frames = frame_count(tex)
		sprite.hframes = frames
		sprite.frame = 0
		var a := anim_for(use)
		frame_ms = maxi(30, int(a["frame_ms"]))
		idle_frames = _valid(a["idle"])
		if idle_frames.is_empty():
			idle_frames = [0]
		_side_lists = {"idle": idle_frames, "walk": walk_frames, "blink": -1, "frames": frames}
		sprite.offset.x = -(tex.get_width() / frames) / 2
	# the change itself, when it happens in front of you (not when the map loads)
	if _anim_ms > 1500.0 and is_inside_tree():
		var tw := create_tween()
		sprite.modulate = Color(1.7, 1.6, 1.3) if lit else Color(0.6, 0.6, 0.65)
		tw.tween_property(sprite, "modulate", Color.WHITE, 0.45)
func _draw_lit(w: float, top: float) -> void:
	var hw := w * 0.5
	var pulse := 0.55 + 0.45 * sin(_glow_t * 2.5)
	draw_rect(Rect2(-hw + 3, -3, w - 6, 2), Color(1.0, 0.62, 0.2, 0.35 * pulse))
	for i in 4:
		var ph := fmod(_glow_t * 0.7 + i * 0.25, 1.0)
		var x := roundf(-hw * 0.45 + (i * 7 % 11) - 4 + sin(_glow_t * 3.0 + i) * 1.5)
		var y := roundf(lerpf(-4.0, top + 6.0, ph))
		draw_rect(Rect2(Vector2(x, y), Vector2(1, 1)), Color(1.0, 0.85 - ph * 0.4, 0.35, 1.0 - ph))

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
	if _aura:
		_draw_aura(top)
	if bool(data.get("enr", false)):
		_draw_rage(w, top)
	if kind == "o" and lit:
		_draw_lit(w, top)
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
		_draw_target_ring(Rect2(-w / 2 - 1, top - 1, w + 2, _sprite_h + 2), Color(1, 0.15, 0.15))
	elif followed:
		_draw_target_ring(Rect2(-w / 2 - 1, top - 1, w + 2, _sprite_h + 2), Color(0.3, 1, 0.3))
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
		_draw_marker(top - name_lift)
	if is_self and look != Vector2i.ZERO:
		_draw_facing(w, top)
	if show_name and not names_in_ui:
		var f := ThemeDB.fallback_font
		top -= name_lift
		draw_string_outline(f, Vector2(-40, top - 5), shown_name(), HORIZONTAL_ALIGNMENT_CENTER, 80, 6, 2, Color(0, 0, 0, 0.85))
		draw_string(f, Vector2(-40, top - 5), shown_name(), HORIZONTAL_ALIGNMENT_CENTER, 80, 6, name_color())
		if bool(data.get("prm", false)):
			UiKit.draw_premium_star(self, f, Vector2(-40, top - 5), str(data.get("n", "")), 80, 6)
		var gld := str(data.get("gld", ""))
		if gld != "":                                   # guild above the name (D-066)
			draw_string_outline(f, Vector2(-40, top - 11), gld, HORIZONTAL_ALIGNMENT_CENTER, 80, 5, 2, Color(0, 0, 0, 0.85))
			draw_string(f, Vector2(-40, top - 11), gld, HORIZONTAL_ALIGNMENT_CENTER, 80, 5, Color(0.78, 0.62, 1.0))

## The Herald outfit's aura (drawn before the sprite, so it stays behind the body): a soft
## glow round the body, a ring of light on the ground that breathes, and three motes of gold
## circling the wearer.
var _aura := false
func _draw_aura(top: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0 + _phase_ms / 1000.0
	var pulse := 0.5 + 0.5 * sin(t * 2.2)
	var c := Vector2(0, top + _sprite_h * 0.55)
	for k in 4:
		draw_circle(c, 11.0 - k * 2.5, Color(1.0, 0.93, 0.65, 0.07 + 0.04 * pulse))
	draw_set_transform(Vector2(0, -_lift + 1), 0.0, Vector2(1.0, 0.4))
	draw_arc(Vector2.ZERO, 8.0 + pulse, 0, TAU, 28, Color(0.7, 0.88, 1.0, 0.5 + 0.3 * pulse), 1.0)
	draw_set_transform(Vector2.ZERO)
	for i in 3:
		var a := t * 1.4 + i * TAU / 3.0
		var p := c + Vector2(cos(a) * 9.0, sin(a) * 4.0 - 3.0)
		draw_rect(Rect2(p.round(), Vector2(1, 1)), Color(1.0, 0.97, 0.7, 1.0))
		draw_rect(Rect2(p.round() - Vector2(1, 0), Vector2(3, 1)), Color(1.0, 0.85, 0.4, 0.35))

## A boss's last stand (D-087): a red heat haze round its body, flickering embers rising.
func _draw_rage(w: float, top: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var c := Vector2(0, top + _sprite_h * 0.6)
	var pulse := 0.5 + 0.5 * sin(t * 6.0)
	for k in 3:
		draw_circle(c, w * 0.55 - k * 3.0, Color(1.0, 0.18, 0.1, 0.06 + 0.05 * pulse))
	draw_set_transform(Vector2(0, -_lift + 1), 0.0, Vector2(1.0, 0.4))
	draw_arc(Vector2.ZERO, w * 0.45 + pulse * 2.0, 0, TAU, 28, Color(1.0, 0.3, 0.15, 0.55 + 0.3 * pulse), 1.0)
	draw_set_transform(Vector2.ZERO)
	for i in 5:
		var ph := fmod(t * 0.9 + i * 0.2, 1.0)
		var p := Vector2(roundf(sin(i * 2.3 + t) * w * 0.35), roundf(lerpf(-2.0, top - 4.0, ph)))
		draw_rect(Rect2(p, Vector2(1, 1)), Color(1.0, 0.6 - ph * 0.4, 0.2, 1.0 - ph))

## Facing arrow (own character only): the side the character looks at, where waves and beams
## go. A small gold chevron with a dark outline, beside the body (left/right), under the feet
## (down) or above the name (up). It does not move.
func _draw_facing(w: float, top: float) -> void:
	var c := Vector2.ZERO
	match look:
		Vector2i(1, 0): c = Vector2(w / 2 + 3, top + _sprite_h * 0.55)
		Vector2i(-1, 0): c = Vector2(-w / 2 - 3, top + _sprite_h * 0.55)
		Vector2i(0, 1): c = Vector2(0, 3)
		_: c = Vector2(0, top - 14 - name_lift if show_name and not names_in_ui else top - 7)
	c = c.round()
	var dir := Vector2(look)
	var side := Vector2(-dir.y, dir.x)
	var fill := Color(1.0, 0.82, 0.35)
	var dark := Color(0.08, 0.05, 0.03, 0.9)
	# chevron: tip 2 px ahead, arms 2 px back and 2 px to each side
	for i in range(-2, 3):
		var back := absi(i)
		var p := c + dir * (2 - back) + side * i
		draw_rect(Rect2(p - Vector2(1, 1), Vector2(3, 3)), dark)
	for i in range(-2, 3):
		var back2 := absi(i)
		var q := c + dir * (2 - back2) + side * i
		draw_rect(Rect2(q, Vector2(1, 1)), fill)
		if back2 < 2:
			draw_rect(Rect2(q - dir, Vector2(1, 1)), fill.darkened(0.25))

## Animated target frame: the thin rectangle stays (a little dimmer) and 3-px corner
## brackets step one pixel outward and back, so the target reads at a glance.
func _draw_target_ring(r: Rect2, col: Color) -> void:
	draw_rect(r, Color(col, 0.6), false, 1.0)
	var rr := r.grow([0, 1, 1, 0][maxi(0, _ring_step)])
	for cx in [rr.position.x, rr.end.x - 3]:
		for cy in [rr.position.y, rr.end.y - 1]:
			draw_rect(Rect2(cx, cy, 3, 1), col)
	for cx in [rr.position.x, rr.end.x - 1]:
		for cy in [rr.position.y, rr.end.y - 3]:
			draw_rect(Rect2(cx, cy, 1, 3), col)

func name_color() -> Color:
	if is_self: return Color(0.55, 1.0, 0.55)
	if bool(data.get("fury", false)): return Color(1.0, 0.22, 0.2)      # furious creature (forge material)
	if bool(data.get("boss", false)): return Color(1.0, 0.55, 0.35)
	if kind == "n": return Color(0.62, 0.86, 1.0)
	return Color(1, 1, 1)

## Top of the sprite (world pixels, relative to the entity origin), for labels above it.
## Boss lever: the arm goes down (the rune flares) and comes back up.
func play_pull() -> void:
	_pull_ms = 0.0

func label_top() -> float:
	return -float(_sprite_h) - _lift

## Name labels that would touch are stacked upward: `rects` are the label boxes in one space,
## in priority order (the first ones keep their place). Returns how far up each one moves
## (whole `step`s, at most 3).
static func stack_labels(rects: Array, step: float) -> Array:
	var placed: Array = []
	var out: Array = []
	for r in rects:
		var rr: Rect2 = r
		var lift := 0.0
		for _i in 3:
			var hit := false
			for p in placed:
				if rr.grow_individual(3, -0.5, 3, -0.5).intersects(p):     # a little air between names side by side
					hit = true
					break
			if not hit:
				break
			lift += step
			rr.position.y -= step
		placed.append(rr)
		out.append(lift)
	return out

## True when label box `r` would touch any of `placed` (same air as stack_labels).
static func label_hits(r: Rect2, placed: Array) -> bool:
	for p in placed:
		if r.grow_individual(3, -0.5, 3, -0.5).intersects(p):
			return true
	return false

## The name shown over the head: an NPC's title goes through the catalog, so the tag and its
## window say the same (first-hour review 2026-11-09: "The Herald" over "O Arauto"); players
## and creatures keep their names.
func shown_name() -> String:
	var n := str(data.get("n", ""))
	return Lang.t(n) if kind == "n" else n

## Box of the name (and guild) label in this view's parent space, before any lift.
func name_rect(font: Font, fs: int) -> Rect2:
	var n := shown_name()
	var w: float = font.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + (float(fs) if bool(data.get("prm", false)) else 0.0)
	var h: float = fs + 1.0 + (float(fs) if str(data.get("gld", "")) != "" else 0.0)
	var bottom := position.y + label_top() - 3.0
	return Rect2(position.x - w / 2.0, bottom - h, w, h)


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


## Conditions on the body (D-131): while a character is poisoned or slowed, a loop plays round
## it (green bubbles rising, roots coiling round the feet), so the whole group sees it, not
## only a word that fades. The server sends `cnd` (1 poisoned, 2 slowed) when it changes.
const COND_FX := {1: "fx_cond_poison", 2: "fx_cond_slow"}
var _cond_nodes := {}                # bit -> Sprite2D
func _set_conditions(bits: int) -> void:
	for bit in COND_FX:
		var on := (bits & int(bit)) != 0
		var n: Sprite2D = _cond_nodes.get(bit)
		if on and n == null and AssetRegistry.has_final("effects", COND_FX[bit]):
			n = Sprite2D.new()
			n.texture = AssetRegistry.texture("effects", COND_FX[bit])
			n.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			n.hframes = maxi(1, n.texture.get_width() / n.texture.get_height())
			n.position = Vector2(0, -14)
			n.z_index = 1
			add_child(n)
			_cond_nodes[bit] = n
		elif not on and n != null:
			n.queue_free()
			_cond_nodes.erase(bit)

func conditions() -> Array:
	return _cond_nodes.keys()

## Hit-stop and recoil (the pixelfx pack, 2026-11-07, after patch-gg/pixelfx's "acting"): what
## sells a blow is the freeze on contact and the target rocking back.
var _freeze_until_ms := 0
func hitstop(sec: float) -> void:
	_freeze_until_ms = maxi(_freeze_until_ms, Time.get_ticks_msec() + int(sec * 1000.0))

func recoil(away: Vector2, px := 1.0, delay := 0.0) -> void:
	if sprite == null or away.length() < 0.1:
		return
	if _lunge_tw and _lunge_tw.is_valid():
		_lunge_tw.kill()
	var d := (away.normalized() * px).round()
	_lunge_tw = create_tween()
	if delay > 0.0:
		_lunge_tw.tween_interval(delay)
	_lunge_tw.tween_property(sprite, "position", d, 0.04)
	_lunge_tw.tween_property(sprite, "position", Vector2.ZERO, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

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
