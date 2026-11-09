class_name WorldView
extends Node2D
## Renders the current map (TileMapLayer built at runtime from per-tile textures, so a
## final tile PNG drops in without code changes), entity views, combat FX and the
## pixel-perfect follow camera. Emits taps as tile coordinates.

signal tile_tapped(tile: Vector2i)

const TS := 16

var state: ClientState
var tilemap: TileMapLayer
var entity_layer: Node2D
var fx_layer: Node2D
var camera: Camera2D
var views := {}                     # id -> EntityView
var map_def: Defs.MapDefinition
var ambient: CanvasModulate
var roof_layer: Node2D              # (legacy container, unused: roofs are y-sorted with creatures)
var _roofs: Array = []              # Roof nodes of the current map
var border_layer: BorderBatch       # organic terrain transitions drawn over the tilemap (batched)
var _decor_nodes: Array = []

## Default world tint per area type (a map can override with "ambient": [r, g, b]).
const AREA_AMBIENT := {"town": Color(1, 1, 1), "hunt": Color(1, 1, 1), "cave": Color(0.5, 0.49, 0.56),
	"dungeon": Color(0.44, 0.42, 0.54), "boss": Color(0.56, 0.42, 0.44)}

## Light pass for dark areas: a darker ambient, a warm light carried by the player and wall
## torches hung automatically on wall fronts (every few tiles), each with a flickering light.
const DARK_AREAS := ["cave", "dungeon", "boss"]
const TORCH_SPACING := 6
static var _light_tex := {}         # radius in px -> light texture (art pixels, see _light_texture)
const LIGHT_STEPS := 8.0
var player_light: PointLight2D
var _torches: Array = []            # [Sprite2D torch, PointLight2D, phase]
## the map's wall light (sweep 2026-11-06, item 2): fire for built places, the cave's own glow
## (crystals, fungi, a lava vein) for natural ones. torch: {sprite, color, energy, radius, fps,
## spacing, embers}; only a fire throws embers
var _torch_energy := 0.7
var _torch_fps := 8.0
var torch_embers := true
## Fire and lamp decor that lights its surroundings in dark areas (Art Pass 3.1, D-090: braziers,
## campfires, the shamans' cauldron, the wardens' lamps). Same banded light as the torches, the
## colour of what burns; only the ones near the player are switched on.
const LIT_DECOR := {
	"brazier": [Color(1.0, 0.55, 0.26), 0.75, 3.0],
	"orc_campfire": [Color(1.0, 0.6, 0.3), 0.7, 2.6],
	"orc_cauldron": [Color(0.55, 1.0, 0.4), 0.5, 1.6],
	"stilt_lamp": [Color(0.62, 1.0, 0.52), 0.6, 2.2],
	"hearth": [Color(1.0, 0.6, 0.3), 0.6, 2.4],
}
var _decor_lights: Array = []       # [PointLight2D, phase, energy, is a fire (sheds embers)]
## Decor whose art is a strip of square frames loops it (Art Pass 3.1: braziers, banners, glowing
## fungus, the Mire Heart...): timing from sprites.json, a phase per cell so neighbours never move
## in step, and only near the camera.
var _anim_decor: Array = []         # [Sprite2D, frame list, frame_ms, phase_ms]
var _decor_anim_ms := 0.0
var _light_t := 0.0

static var _tileset: TileSet = null
static var _variant_cols := {}      # tile index -> Array[int] atlas columns (base + <id>_v1.._v7)
static var _face_cols := {}         # autoface wall index -> Array[int] columns of its front face
static var _vert_cols := {}         # vertical_art tile index -> atlas column of "<id>_vert"
static var _border_tex := {}        # "tile|piece|variant" -> ImageTexture (generated from the terrain's own art)
static var _atlas_img: Image = null # tileset atlas (source for tall wall sprites)
static var _tall_tex := {}          # "col|h" -> ImageTexture
var _occluders: Array = []          # [CanvasItem, Rect2i zone]: fades while it hides the own character
var floor_fx: Node2D                # animated floor effects (portals), under creatures
var boss_marks := {}                # cast id -> BossFx.Marks: a boss's marked tiles (D-087)
var _shake_px := 0.0
var _shake_dur := 0.0
var _shake_left := 0.0
var _flash_rect: ColorRect = null

## Menu > Interface > Camera shake (Codex review 2026-10-23, item 4): 100 normal, 35 reduced,
## 0 off. Only the camera moves less: the danger marks, sounds and timings stay the same.
static var shake_pct := 100

## A short camera shake (a boss's heavy blow). Strongest at once, fading out.
func shake(px: float, dur: float) -> void:
	px *= shake_pct / 100.0
	if px < 0.5:
		return
	if px >= _shake_px * clampf(_shake_left / maxf(0.01, _shake_dur), 0.0, 1.0):
		_shake_px = px
		_shake_dur = dur
		_shake_left = dur

## Changing maps (D-132, after pixelfx's transitions): the old map's cut becomes a diamond wipe
## that opens from the middle of the view in pixel steps (0.4 s), so a portal or a stair reads
## as a passage, not a jump cut. Every step is a whole cell: no blur, no fade.
var _wipe: MapWipe = null
func _map_wipe() -> void:
	if _wipe == null:
		var cl := CanvasLayer.new()
		cl.layer = 4
		add_child(cl)
		_wipe = MapWipe.new()
		_wipe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_wipe.set_anchors_preset(Control.PRESET_FULL_RECT)
		cl.add_child(_wipe)
	_wipe.play()

class MapWipe extends Control:
	const CELL := 8.0
	const COL := Color("222034")
	var t := 0.0
	var _tw: Tween = null
	func play() -> void:
		if _tw and _tw.is_valid():
			_tw.kill()
		t = 1.0
		visible = true
		queue_redraw()
		_tw = create_tween()
		_tw.tween_property(self, "t", 0.0, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_tw.tween_callback(func(): visible = false)
	func _process(_d: float) -> void:
		if visible:
			queue_redraw()
	func _draw() -> void:
		if t <= 0.0:
			return
		var sz := get_viewport_rect().size
		var c := sz / 2.0
		var maxd := c.x / CELL + c.y / CELL
		var open := (1.0 - t) * 1.25                  # how far the diamond has opened (0..1.25)
		for gy in range(int(ceil(sz.y / CELL))):
			for gx in range(int(ceil(sz.x / CELL))):
				var cx := gx * CELL + CELL / 2.0
				var cy := gy * CELL + CELL / 2.0
				var d := (absf(cx - c.x) + absf(cy - c.y)) / CELL / maxd     # 0 middle .. 1 corners
				var cover := clampf((d - open + 0.25) * 4.0, 0.0, 1.0)
				if cover <= 0.0:
					continue
				var w := roundf(CELL * cover)
				draw_rect(Rect2(cx - w / 2.0, cy - w / 2.0, w, w), COL)

## A short full-screen tint (a boss's phase change).
func flash(col: Color, dur: float) -> void:
	if _flash_rect == null:
		var cl := CanvasLayer.new()
		cl.layer = 5
		add_child(cl)
		_flash_rect = ColorRect.new()
		_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		cl.add_child(_flash_rect)
	_flash_rect.color = col
	var tw := _flash_rect.create_tween()
	tw.tween_property(_flash_rect, "color:a", 0.0, dur)
var _floor_anims: Array = []        # Sprite2D with hframes, advanced together
var _anim_t := 0.0
var ambient_floor: AmbientFx
var ambient_air: AmbientFx
var dust_layer: DustLayer           # footstep dust, all puffs drawn by one node
## Own character: optional local movement prediction (MovePredictor, docs/PERFORMANCE.md).
var predictor := MovePredictor.new()
var _teleport_tiles := {}           # Vector2i -> true: portals (never predicted into)
var _cull_acc := 0.0
var _fx_lights := 0                 # short FX lights alive (capped: each light is an extra render pass)
const MAX_FX_LIGHTS := 8

func setup(p_state: ClientState) -> void:
	state = p_state
	tilemap = TileMapLayer.new()
	tilemap.z_index = -10
	tilemap.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(tilemap)
	border_layer = BorderBatch.new()
	border_layer.z_index = -9
	border_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(border_layer)
	floor_fx = Node2D.new()
	floor_fx.z_index = -8
	add_child(floor_fx)
	dust_layer = DustLayer.new()
	dust_layer.z_index = -8
	add_child(dust_layer)
	ambient_floor = AmbientFx.new()        # grass sway, water shimmer (docs/ANIMATION.md)
	ambient_floor.z_index = -8
	ambient_floor.setup(self, false)
	add_child(ambient_floor)
	entity_layer = Node2D.new()
	entity_layer.y_sort_enabled = true
	add_child(entity_layer)
	# cosmetic effects (D-092) are depth-sorted here, just behind their own character, and fade
	# over whatever creature, object or loot they would cover (CosmeticFx)
	CosmeticFx.layer = entity_layer
	CosmeticFx.world = self
	ambient_air = AmbientFx.new()          # chimney smoke, torch embers, leaves, fireflies
	ambient_air.z_index = 9
	ambient_air.setup(self, true)
	add_child(ambient_air)
	roof_layer = Node2D.new()
	roof_layer.z_index = 10
	add_child(roof_layer)
	fx_layer = Node2D.new()
	fx_layer.z_index = 20
	add_child(fx_layer)
	if OS.is_debug_build():                # cosmetic layer diagnostics (D-092): never in the exported game
		var dbg := CosmeticDebug.new()
		dbg.world = self
		add_child(dbg)
	ambient = CanvasModulate.new()
	add_child(ambient)
	player_light = _make_light(Color(1.0, 0.88, 0.7), 0.55, 5.0)
	player_light.enabled = false
	add_child(player_light)
	camera = Camera2D.new()
	add_child(camera)
	camera.make_current()
	state.map_entered.connect(load_map)
	state.entity_added.connect(_on_added)
	state.entity_updated.connect(_on_updated)
	state.entity_removed.connect(_on_removed)
	state.fx.connect(show_fx)
	state.changed.connect(_on_state_changed)
	if state.map_id != "":
		load_map(state.map_id)
		for e in state.entities.values():
			_on_added(e)

static func tileset() -> TileSet:
	if _tileset:
		return _tileset
	var data := GameData.get_instance()
	# Columns: every base tile, then any art variants "<id>_v1".."<id>_v7" found on disk.
	var entries: Array = []    # [tile index, asset id]
	for t in data.tiles:
		entries.append([t.index, _art_id(t)])
	for t in data.tiles:
		for vn in range(1, 8):
			var vid := "%s_v%d" % [_art_id(t), vn]
			if AssetRegistry.exists("tiles", vid):
				entries.append([t.index, vid])
	# Wall fronts (2.5D): "<id>_face" (+ _face_v1..v3) art, or a shaded copy of the wall.
	var face_entries := {}       # entries index -> true
	for t in data.tiles:
		if not t.autoface:
			continue
		var any := false
		for fid in ["%s_face" % t.id, "%s_face_v1" % t.id, "%s_face_v2" % t.id, "%s_face_v3" % t.id]:
			if AssetRegistry.exists("tiles", fid):
				face_entries[entries.size()] = true
				entries.append([t.index, fid])
				any = true
		if not any:
			face_entries[entries.size()] = true
			entries.append([t.index, "!" + t.id])
	var vert_entries := {}
	for t in data.tiles:
		if t.vertical_art and AssetRegistry.exists("tiles", t.id + "_vert"):
			vert_entries[entries.size()] = true
			entries.append([t.index, t.id + "_vert"])
	var n := entries.size()
	_variant_cols.clear()
	_face_cols.clear()
	_vert_cols.clear()
	var atlas := Image.create_empty(n * TS, TS, false, Image.FORMAT_RGBA8)
	for col in n:
		var ti: int = entries[col][0]
		var t: Defs.TileDefinition = data.tiles[ti]
		var aid := str(entries[col][1])
		var shaded := aid.begins_with("!")
		if vert_entries.has(col):
			_vert_cols[ti] = col
		elif face_entries.has(col):
			if not _face_cols.has(ti):
				_face_cols[ti] = []
			_face_cols[ti].append(col)
		else:
			if not _variant_cols.has(ti):
				_variant_cols[ti] = []
			_variant_cols[ti].append(col)
		var img := AssetRegistry.texture("tiles", aid.trim_prefix("!")).get_image()
		if img == null:
			img = Image.create_empty(TS, TS, false, Image.FORMAT_RGBA8)
			img.fill(Color(str(t.color)))
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		if img.get_width() != TS or img.get_height() != TS:
			img.resize(TS, TS, Image.INTERPOLATE_NEAREST)
		if shaded:
			_shade_face(img)
		atlas.blit_rect(img, Rect2i(0, 0, TS, TS), Vector2i(col * TS, 0))
	_atlas_img = atlas
	_tall_tex.clear()
	var src := TileSetAtlasSource.new()
	src.texture = ImageTexture.create_from_image(atlas)
	src.texture_region_size = Vector2i(TS, TS)
	for i in n:
		src.create_tile(Vector2i(i, 0))
	var ts := TileSet.new()
	ts.tile_size = Vector2i(TS, TS)
	ts.add_source(src, 0)
	_tileset = ts
	return ts

static func _art_id(t: Defs.TileDefinition) -> String:
	return t.art if t.art != "" else t.id

## The tile whose look a cell shows (decor tiles such as trees show their ground).
static func _look(t: Defs.TileDefinition) -> Defs.TileDefinition:
	if t.ground != "":
		var g: Defs.TileDefinition = GameData.get_instance().tiles_by_id.get(t.ground)
		if g:
			return g
	return t

## Like _look, but ground "auto" takes the most common walkable neighbour (portals sit on
## whatever road, grass or cave floor surrounds them).
func _look_at(t: Defs.TileDefinition, x: int, y: int) -> Defs.TileDefinition:
	if t.ground != "auto":
		return _look(t)
	var data := GameData.get_instance()
	var count := {}
	for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
		var q: Vector2i = Vector2i(x, y) + o
		if q.x < 0 or q.y < 0 or q.x >= map_def.width or q.y >= map_def.height:
			continue
		var n := _look(data.tile_for_symbol(str(map_def.rows[q.y])[q.x]))
		if n.walkable and n.ground != "auto":
			count[n] = int(count.get(n, 0)) + 1
	var best: Defs.TileDefinition = null
	for n in count:
		if best == null or count[n] > count[best]:
			best = n
	return best if best else data.tiles_by_id.get("dirt", t)

## Animated floor effect (portal vortex, water crests): transparent frames drawn at floor
## level. Each cell starts at its own frame so a lake never shows the same crest in every
## tile at once; effects on non-walkable liquids sit under the terrain borders (the shore
## spills over them).
func _add_floor_anim(fx_id: String, x: int, y: int, under_borders := false) -> void:
	if not AssetRegistry.has_final("effects", fx_id):
		return
	var tex := AssetRegistry.texture("effects", fx_id)
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sp.hframes = maxi(1, tex.get_width() / tex.get_height())
	sp.position = Vector2(x * TS + TS / 2, y * TS + TS / 2)
	sp.set_meta("phase", _cell_hash(x, y) % sp.hframes)
	if under_borders:
		sp.z_index = -2          # floor_fx (-8) - 2 = the tilemap's z, drawn right after it
	floor_fx.add_child(sp)
	_floor_anims.append(sp)

## Fallback wall front when no "<id>_face" art exists: darker, with a lit top edge
## and a shadow line at the base.
static func _shade_face(img: Image) -> void:
	for y in TS:
		for x in TS:
			var c := img.get_pixel(x, y)
			var k := 0.62 if y > 2 else 1.05
			if y == TS - 1:
				k = 0.35
			img.set_pixel(x, y, Color(c.r * k, c.g * k, c.b * k, c.a))

## Big per-cell decor (trees, bushes, boulders): 32 px sprites standing on the
## bottom-center of their tile, y-sorted with creatures so canopies overlap.
func _add_decor(sprite_id: String, x: int, y: int, jitter := false) -> void:
	_maybe_decor_light(sprite_id, x, y)
	var tex := AssetRegistry.texture("objects", sprite_id)
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.centered = false
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sp.position = Vector2(x * TS + TS / 2, (y + 1) * TS - 1)
	if jitter:
		# art review 2026-10-22, item 10: tile trees stood on a perfect 16 px grid (the town's
		# south belt read as a row of clones); a few art pixels of offset per cell break it up
		var h := _cell_hash(x, y)
		# only inside a wood does a tree rise off its baseline: one with open ground above stays
		# put, so it never covers the path, a portal or a sign behind it
		var inner := y > 0 and str(map_def.rows[y - 1])[x] == str(map_def.rows[y])[x]
		sp.position += Vector2(float((h >> 4) % 7) - 3.0, -float((h >> 9) % 7) if inner else 0.0)
	var nf := _animate_decor(sp, sprite_id, x, y)
	sp.offset = Vector2(-tex.get_width() / nf / 2, -tex.get_height() + 1)
	entity_layer.add_child(sp)
	_decor_nodes.append(sp)
	_occluders.append([sp, Rect2i(x - 1, y - 1, 3, 1)])

## Sets up a decor sprite's frames; returns how many (1 = still art).
func _animate_decor(sp: Sprite2D, sprite_id: String, x: int, y: int) -> int:
	var n := EntityView.frame_count(sp.texture)
	if n < 2:
		return 1
	sp.hframes = n
	var a := EntityView.anim_for(sprite_id)
	var list: Array = a["idle"]
	if list.size() < 2:
		list = range(n)
	_anim_decor.append([sp, list, maxi(60, int(a["frame_ms"])), float(_cell_hash(x, y) % 997)])
	return n

func _step_decor_anims(delta: float) -> void:
	if _anim_decor.is_empty():
		return
	_decor_anim_ms += delta * 1000.0
	var ct := camera.global_position / TS
	for e in _anim_decor:
		var sp: Sprite2D = e[0]
		if absf(sp.position.x / TS - ct.x) > 24 or absf(sp.position.y / TS - ct.y) > 16:
			continue
		var list: Array = e[1]
		var f := int(list[int((_decor_anim_ms + float(e[3])) / float(e[2])) % list.size()])
		if f < sp.hframes and sp.frame != f:
			sp.frame = f

func _maybe_decor_light(sprite_id: String, x: int, y: int) -> void:
	if not LIT_DECOR.has(sprite_id) or map_def == null or not (map_def.area_type in DARK_AREAS):
		return
	var spec: Array = LIT_DECOR[sprite_id]
	var l := _make_light(spec[0], float(spec[1]), float(spec[2]))
	l.position = Vector2(x * TS + TS / 2, y * TS - 2)      # the fire sits above the base tile
	add_child(l)
	_decor_lights.append([l, float(_cell_hash(x, y) % 100) / 16.0, float(spec[1]), sprite_id in ["brazier", "orc_campfire"]])

## Depth for walls: the front row of a wall (the tile below it is not the same wall)
## rises `height_px` above its tile as a y-sorted sprite whenever there is walkable ground
## behind it, so characters behind walls and battlements are partly hidden by them.
func _maybe_tall(t: Defs.TileDefinition, col: int, x: int, y: int) -> void:
	var data := GameData.get_instance()
	var below := _look(data.tile_for_symbol(str(map_def.rows[y + 1])[x]))
	var above := data.tile_for_symbol(str(map_def.rows[y - 1])[x])
	if below.id == t.id or (t.autoface and below.autoface) or not above.walkable:
		return
	var h := t.height_px
	var key := "%d|%d" % [col, h]
	var tex: Texture2D = _tall_tex.get(key)
	if tex == null:
		# stretch the art upwards by repeating a middle band (keeps courses/merlons crisp)
		var src := _atlas_img.get_region(Rect2i(col * TS, 0, TS, TS))
		var img := Image.create_empty(TS, TS + h, false, Image.FORMAT_RGBA8)
		var k := 11
		img.blit_rect(src, Rect2i(0, 0, TS, k), Vector2i(0, 0))
		img.blit_rect(src, Rect2i(0, k - h, TS, h), Vector2i(0, k))
		img.blit_rect(src, Rect2i(0, k, TS, TS - k), Vector2i(0, k + h))
		tex = ImageTexture.create_from_image(img)
		_tall_tex[key] = tex
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.centered = false
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sp.position = Vector2(x * TS, (y + 1) * TS)
	sp.offset = Vector2(0, -(TS + h))
	entity_layer.add_child(sp)
	_decor_nodes.append(sp)

# ---- organic terrain borders --------------------------------------------------------
const _N := 1
const _E := 2
const _S := 4
const _W := 8
const _NE := 16
const _SE := 32
const _SW := 64
const _NW := 128
const _DIRS := [[0, -1, 1], [1, 0, 2], [0, 1, 4], [-1, 0, 8], [1, -1, 16], [1, 1, 32], [-1, 1, 64], [-1, -1, 128]]

## For every cell, higher-priority neighbouring terrains spill a ragged edge onto it
## (like classic tile-MMO borders), so grass patches, roads and shores never look like
## square cut-outs. Pieces are generated from each terrain's own texture.
func _build_borders() -> void:
	var data := GameData.get_instance()
	var draws: Array = []
	var looks := []
	looks.resize(map_def.height)
	for y in map_def.height:
		var row: Array = []
		var s: String = map_def.rows[y]
		for x in map_def.width:
			row.append(_look_at(data.tile_for_symbol(s[x]), x, y))
		looks[y] = row
	for y in map_def.height:
		for x in map_def.width:
			var t: Defs.TileDefinition = looks[y][x]
			if t.border <= 0:
				continue
			var over := {}
			for d in _DIRS:
				var nx: int = x + d[0]
				var ny: int = y + d[1]
				if nx < 0 or ny < 0 or nx >= map_def.width or ny >= map_def.height:
					continue
				var nt: Defs.TileDefinition = looks[ny][nx]
				if nt.border > t.border:
					over[nt] = int(over.get(nt, 0)) | int(d[2])
			if over.is_empty():
				continue
			var terrains := over.keys()
			terrains.sort_custom(func(a, b): return a.border < b.border)
			var v := _cell_hash(x, y) % 2
			var shore := _is_liquid(t)
			for nt in terrains:
				var m: int = over[nt]
				var pos := Vector2(x * TS, y * TS)
				for piece in _pieces_for(m):
					draws.append([_border_piece(nt, piece, v, _foam_of(t) if shore and not _is_liquid(nt) else ""), pos])
	border_layer.set_draws(draws)

static func _pieces_for(m: int) -> Array:
	var out: Array = []
	for e in [["n", _N], ["e", _E], ["s", _S], ["w", _W]]:
		if m & e[1]:
			out.append(e[0])
	# inner corners (two edges meet) and outer corners (diagonal only)
	for c in [["ne", _N, _E, _NE], ["se", _S, _E, _SE], ["sw", _S, _W, _SW], ["nw", _N, _W, _NW]]:
		if (m & c[1]) and (m & c[2]):
			out.append(c[0] + "_in")
		elif not (m & c[1]) and not (m & c[2]) and (m & c[3]):
			out.append(c[0])
	return out

## Ragged edge depth (px) at position i along a side; both ends meet at 4 px so pieces
## join seamlessly between neighbouring cells.
static func _depth(i: int, seed: int) -> int:
	var n := float((i * 73 + seed * 151) % 97) / 97.0
	var w := 4.0 + sin(float(i) * 0.9 + seed) * 1.3 + (n - 0.5) * 1.6
	if i <= 1 or i >= 14:
		w = 4.0
	return clampi(int(round(w)), 2, 7)

## Liquids (water, deep water, swamp and sewer water): solid terrain that spills onto them
## gets a foam line instead of a cast shadow.
static func _is_liquid(t: Defs.TileDefinition) -> bool:
	return not t.walkable and t.border > 0

const _FOAM := "cbdbfc"      # db_ice: default surf line (open water)
const _SPRAY := Color("#ffffff")    # db_white

## Shore line colour of a liquid: its `foam` hex (swamp scum, sewer grime) or the white surf.
static func _foam_of(liquid: Defs.TileDefinition) -> String:
	return liquid.foam if liquid.foam != "" else _FOAM

## `foam`: "" = no shore line (a cast shadow), else the line colour (hex). Only the default
## surf gets the broken white spray; murky liquids keep a single calm scum line.
static func _border_piece(t: Defs.TileDefinition, piece: String, v: int, foam := "") -> Texture2D:
	var key := "%s|%s|%d|%s" % [t.id, piece, v, foam]
	if _border_tex.has(key):
		return _border_tex[key]
	var src := AssetRegistry.texture("tiles", _art_id(t)).get_image()
	if src.is_compressed():
		src.decompress()
	src.convert(Image.FORMAT_RGBA8)
	if src.get_width() != TS or src.get_height() != TS:
		src.resize(TS, TS, Image.INTERPOLATE_NEAREST)
	var mask := []
	for y in TS:
		var row := []
		for x in TS:
			row.append(_inside(piece, x, y, v + t.index * 3))
		mask.append(row)
	var liquid := _is_liquid(t)
	var img := Image.create_empty(TS, TS, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in TS:
		for x in TS:
			if mask[y][x]:
				var c := src.get_pixel(x, y)
				# Depth (D-039): the edge of the higher terrain is a lip lit from the top-left.
				# Rim pixels whose open side faces down/right show the lip's thickness (dark);
				# those facing up/left catch less shade. Liquids keep a soft rim.
				var lo := _open(mask, x, y + 1) or _open(mask, x + 1, y)
				var hi := _open(mask, x, y - 1) or _open(mask, x - 1, y)
				if liquid:
					c = c.darkened(0.12) if (lo or hi) else c
				elif lo:
					c = c.darkened(0.42)
				elif hi:
					c = c.darkened(0.12)
				elif _open(mask, x, y + 2):
					c = c.darkened(0.14)              # second row of the south lip
				img.set_pixel(x, y, c)
			else:
				# outside the edge: a cast shadow toward the bottom-right, or foam on water
				var from_tl := _in(mask, x, y - 1) or _in(mask, x - 1, y)
				var from_br := _in(mask, x, y + 1) or _in(mask, x + 1, y)
				var surf := foam == _FOAM
				if foam != "" and (from_tl or from_br):
					img.set_pixel(x, y, Color(Color(foam), 0.85 if surf else 0.7))
				elif surf and (_in(mask, x, y - 2) or _in(mask, x - 2, y) or _in(mask, x, y + 2) or _in(mask, x + 2, y)):
					if (x * 7 + y * 3 + v) % 3 == 0:
						img.set_pixel(x, y, Color(_SPRAY, 0.35))   # broken outer spray line
				elif foam == "" and not liquid and from_tl:
					img.set_pixel(x, y, Color(0, 0, 0, 0.28))
				elif foam == "" and (from_br or from_tl):
					img.set_pixel(x, y, Color(0, 0, 0, 0.12))
	var tex := ImageTexture.create_from_image(img)
	_border_tex[key] = tex
	return tex

static func _in(mask: Array, x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < TS and y < TS and mask[y][x]

## An uncovered pixel inside the piece (outside the tile does not count, so pieces get no
## rim along the tile edges where the terrain continues into the next cell).
static func _open(mask: Array, x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < TS and y < TS and not mask[y][x]

static func _inside(piece: String, x: int, y: int, seed: int) -> bool:
	match piece:
		"n": return y < _depth(x, seed)
		"s": return y > TS - 1 - _depth(x, seed + 1)
		"w": return x < _depth(y, seed + 2)
		"e": return x > TS - 1 - _depth(y, seed + 3)
		"ne": return Vector2(x + 0.5, y + 0.5).distance_to(Vector2(TS, 0)) < 4.6
		"se": return Vector2(x + 0.5, y + 0.5).distance_to(Vector2(TS, TS)) < 4.6
		"sw": return Vector2(x + 0.5, y + 0.5).distance_to(Vector2(0, TS)) < 4.6
		"nw": return Vector2(x + 0.5, y + 0.5).distance_to(Vector2(0, 0)) < 4.6
		"ne_in": return Vector2(x + 0.5, y + 0.5).distance_to(Vector2(TS, 0)) < 8.5
		"se_in": return Vector2(x + 0.5, y + 0.5).distance_to(Vector2(TS, TS)) < 8.5
		"sw_in": return Vector2(x + 0.5, y + 0.5).distance_to(Vector2(0, TS)) < 8.5
		"nw_in": return Vector2(x + 0.5, y + 0.5).distance_to(Vector2(0, 0)) < 8.5
	return false

func load_map(map_id: String) -> void:
	_map_wipe()                          # the new map opens behind a pixel diamond wipe (D-132)
	map_def = GameData.get_instance().maps.get(map_id)
	tilemap.clear()
	for v in views.values():
		v.queue_free()
	views.clear()
	for d in _decor_nodes:
		d.queue_free()
	_decor_nodes.clear()
	_occluders.clear()
	for n in floor_fx.get_children():
		n.queue_free()
	dust_layer.clear()
	_floor_anims.clear()
	_teleport_tiles.clear()
	if map_def:
		for tp in map_def.teleports:
			_teleport_tiles[GridUtil.arr_to_v2i(tp.get("pos"))] = true
	for r in roof_layer.get_children():
		r.queue_free()
	_roofs.clear()
	for tr in _torches:
		tr[0].queue_free()
		tr[1].queue_free()
	_torches.clear()
	for dl in _decor_lights:
		dl[0].queue_free()
	_decor_lights.clear()
	_anim_decor.clear()
	if map_def == null:
		return
	tilemap.tile_set = tileset()
	var target_col: Color = AREA_AMBIENT.get(map_def.area_type, Color.WHITE)
	if map_def.ambient.size() >= 3:
		target_col = Color(float(map_def.ambient[0]), float(map_def.ambient[1]), float(map_def.ambient[2]))
	ambient.color = target_col
	var dark: bool = map_def.area_type in DARK_AREAS
	player_light.enabled = dark
	_setup_glints()
	_build_height_shade()
	if dark:
		_place_torches()
		_place_lava_lights()
	var data := GameData.get_instance()
	for y in map_def.height:
		var row: String = map_def.rows[y]
		for x in map_def.width:
			var t := data.tile_for_symbol(row[x])
			if not t.decor.is_empty():
				var pick: Array = t.decor
				# a pine with another tree right in front of it shows only a dark sliver between the
				# crowns (art review 2026-10-22, A8 review): pines stand where nothing hides them
				if y + 1 < map_def.height and str(map_def.rows[y + 1])[x] == row[x]:
					var broad := pick.filter(func(id): return not str(id).contains("pine"))
					if not broad.is_empty():
						pick = broad
				_add_decor(str(pick[_cell_hash(x, y) % pick.size()]), x, y, true)
			if t.floor_anim != "":
				_add_floor_anim(t.floor_anim, x, y, not t.walkable)
			t = _look_at(t, x, y)
			var cols: Array = _variant_cols.get(t.index, [t.index])
			if t.autoface and y + 1 < map_def.height and _face_cols.has(t.index):
				var below := data.tile_for_symbol(str(map_def.rows[y + 1])[x])
				if not below.autoface:
					cols = _face_cols[t.index]
			var col: int = cols[0] if cols.size() == 1 else _pick_variant(cols, t.rare_variant, x, y)
			if t.vertical_art and _vert_cols.has(t.index):
				var sym := row[x]
				var horiz := (x > 0 and row[x - 1] == sym) or (x + 1 < map_def.width and row[x + 1] == sym)
				var vert := (y > 0 and str(map_def.rows[y - 1])[x] == sym) or (y + 1 < map_def.height and str(map_def.rows[y + 1])[x] == sym)
				if vert and not horiz:
					col = _vert_cols[t.index]
			tilemap.set_cell(Vector2i(x, y), 0, Vector2i(col, 0))
			if t.height_px > 0 and y > 0 and y + 1 < map_def.height:
				_maybe_tall(t, col, x, y)
	# big decor sprites (fountain...), y-sorted with creatures by their base row
	for d in map_def.decor:
		_maybe_decor_light(str(d.get("sprite", "")), int(d.get("x", 0)), int(d.get("y", 0)) + int(d.get("h", 1)) - 1)
		var tex := AssetRegistry.texture("objects", str(d.get("sprite", "")))
		var sp := Sprite2D.new()
		sp.texture = tex
		sp.centered = false
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		# (x, y, w, h) is the collision footprint. The sprite stands centered on it and may rise
		# above it: y-sorting by the footprint's base puts characters behind the tall part.
		var w := int(d.get("w", 1))
		var base := Vector2((int(d.get("x", 0)) + w * 0.5) * TS, (int(d.get("y", 0)) + int(d.get("h", 1))) * TS)
		sp.position = base
		var mf := _animate_decor(sp, str(d.get("sprite", "")), int(d.get("x", 0)), int(d.get("y", 0)))
		sp.offset = Vector2(-tex.get_width() / mf / 2, -tex.get_height())
		entity_layer.add_child(sp)
		_decor_nodes.append(sp)
		if str(d.get("sprite", "")) == "fountain":
			_add_basin_glints(sp, tex)
			var flow := FountainFlow.new()
			flow.setup(sp, tex)
			sp.add_child(flow)
		elif str(d.get("sprite", "")) == "great_portal":
			sp.add_child(GreatPortalFlow.new(sp.offset))     # Chapter I: the living void in the arch
		elif str(d.get("sprite", "")) == "thread_tear":
			sp.add_child(TearFlow.new(sp.offset))
		# standing on the row under/behind the art hides you: that zone makes it see-through
		_occluders.append([sp, Rect2i(int(d.get("x", 0)), int(d.get("y", 0)) - 1, w, 2)])
	_build_borders()
	_build_boss_plates()
	for fm in map_def.floor_marks:
		if str(fm.get("kind", "")) == "sanctuary_circle":
			var sc := SanctuaryCircle.new()
			sc.position = Vector2(int(fm.get("x", 0)) * TS + TS / 2, int(fm.get("y", 0)) * TS + TS - 3)
			floor_fx.add_child(sc)
	for r in map_def.roofs:
		# Houses have depth: the roof rises `lift` tiles above the back wall and is y-sorted
		# with creatures by the facade's base, so whoever walks behind a house is hidden.
		var rn := Roof.new()
		rn.rect = Rect2i(int(r.get("x", 0)), int(r.get("y", 0)), int(r.get("w", 1)), int(r.get("h", 1)))
		rn.style = str(r.get("style", "red"))
		rn.lift = int(r.get("lift", 1))
		rn.chimney = int(r.get("chimney", -1))
		rn.position = Vector2(rn.rect.position.x * TS, (rn.rect.end.y + 1) * TS)
		entity_layer.add_child(rn)
		_roofs.append(rn)
		_decor_nodes.append(rn)
	ambient_floor.scan()
	ambient_air.scan()

## Deterministic per-cell choice (same variant every time, no visible pattern).
## The art variant of a cell. With rare_variant N the last variant is a feature (art review
## 2026-10-22: a stamp in 1 cell of 8 reads as a repeated pattern) shown in about 1 cell of N.
static func _pick_variant(cols: Array, rare: int, x: int, y: int) -> int:
	var h := _cell_hash(x, y)
	if rare <= 0 or cols.size() < 3:
		return cols[h % cols.size()]
	if (h >> 3) % rare == 0:
		return cols[cols.size() - 1]
	return cols[h % (cols.size() - 1)]


static func _cell_hash(x: int, y: int) -> int:
	var h := (x * 73856093) ^ (y * 19349663)
	h = (h ^ (h >> 13)) * 1274126177
	return absi(h ^ (h >> 16))

func _on_added(e: Dictionary) -> void:
	var id := int(e["id"])
	if views.has(id):
		views[id].update_state(e)
		return
	var v := EntityView.new()
	v.is_self = id == state.player_id
	entity_layer.add_child(v)
	v.setup(e)
	views[id] = v
	if v.is_self:
		predictor.reset(v.tile)
	_refresh_marks(v)

func _on_updated(e: Dictionary, _old: Dictionary) -> void:
	var v: EntityView = views.get(int(e["id"]))
	if v == null:
		_on_added(e)
	else:
		if v.is_self and predictor.enabled:
			# reconcile with the prediction: show the predicted tile while the server confirms it
			var show := predictor.on_server(Vector2i(int(e["x"]), int(e["y"])), int(e.get("st", 0)))
			if show != Vector2i(int(e["x"]), int(e["y"])):
				e = e.duplicate()
				e["x"] = show.x
				e["y"] = show.y
		if v.kind in ["p", "m"] and _old.has("x"):
			var ot := Vector2i(int(_old["x"]), int(_old["y"]))
			if ot != Vector2i(int(e.get("x", ot.x)), int(e.get("y", ot.y))):
				_dust(ot)
		v.update_state(e)

## Footstep dust: a tiny puff left on soft ground (dirt, sand, mud, snow) as someone walks
## off a tile. It spreads a pixel or two along the ground and fades (nothing rises).
const DUSTY := {"dirt": Color(0.66, 0.53, 0.36), "sand": Color(0.87, 0.78, 0.52),
	"mud": Color(0.42, 0.32, 0.22), "snow": Color(0.95, 0.97, 1.0), "leaf_litter": Color(0.55, 0.42, 0.25)}

func _dust(t: Vector2i) -> void:
	if map_def == null or t.y < 0 or t.y >= map_def.height or t.x < 0 or t.x >= map_def.width:
		return
	var td := _look(GameData.get_instance().tile_for_symbol(str(map_def.rows[t.y])[t.x]))
	if not DUSTY.has(td.id):
		return
	var at := Vector2(t.x * TS + TS / 2, t.y * TS + TS - 3)
	if view_rect().has_point(at):          # nobody sees dust off screen
		dust_layer.add(at, DUSTY[td.id])

## Footstep dust puffs, all drawn by this one node (was a node and a tween per puff): each
## spreads a pixel or two along the ground over 0.4 s and fades.
class DustLayer extends Node2D:
	const LIFE := 0.4
	var puffs: Array = []           # [Vector2 position, Color, age s]
	func add(at: Vector2, color: Color) -> void:
		puffs.append([at, color, 0.0])
	func clear() -> void:
		puffs.clear()
		queue_redraw()
	func _process(delta: float) -> void:
		if puffs.is_empty():
			return
		var keep: Array = []
		for p in puffs:
			p[2] += delta
			if p[2] < LIFE:
				keep.append(p)
		puffs = keep
		queue_redraw()
	func _draw() -> void:
		for pf in puffs:
			var t: float = pf[2] / LIFE
			var a := 0.8 * (1.0 - t)
			var spread := 1.0 + 3.0 * t
			var c := (pf[1] as Color).lightened(0.45)
			for p in [Vector2(-spread - 1, -1), Vector2(spread - 1, -1), Vector2(-1, 0)]:
				draw_rect(Rect2(pf[0] + p.round(), Vector2(2, 2)), Color(c, a))

func _on_removed(id: int) -> void:
	var v: EntityView = views.get(id)
	if v:
		views.erase(id)
		if _dying.has(id) and Time.get_ticks_msec() - int(_dying[id]) < 3000 and v.kind in ["m", "p"]:
			# death fade: a brief pale flash, then the body sinks out of sight (the corpse
			# entity fades in on the same tile)
			v.targeted = false
			v.data["hp"] = 100
			var tw := v.create_tween()
			tw.tween_property(v, "modulate", Color(1.5, 1.5, 1.5, 0.9), 0.06)
			tw.tween_property(v, "modulate", Color(1, 1, 1, 0), 0.34)
			tw.tween_callback(v.queue_free)
		else:
			v.queue_free()
	_dying.erase(id)

func _on_state_changed(what: String) -> void:
	if what == "self":
		var sv = views.get(state.player_id)
		var lk = state.me.get("look", null)
		if sv and lk is Array and lk.size() == 2:
			var nl := Vector2i(int(lk[0]), int(lk[1]))
			if nl != sv.look:
				sv.look = nl
				sv.queue_redraw()
	if what in ["target", "follow", "party", "party_list"]:
		for v in views.values():
			_refresh_marks(v)
	if what == "dungeon":
		for v in views.values():
			if v.kind == "o":
				_refresh_marks(v)

func _refresh_marks(v: EntityView) -> void:
	v.lit = v.kind == "o" and state.dungeon_lit.has(v.id)          # D-084
	v.targeted = v.id == state.target_id
	v.followed = v.id == state.follow_id
	var pt := int(v.data.get("pt", 0))
	v.friendly = v.kind == "p" and not v.is_self and pt != 0 and state.party != null and pt == int(state.party.get("id", -1))
	v.queue_redraw()

func self_view() -> EntityView:
	return views.get(state.player_id)

var _npc_acc := 0.0

## NPC life: they turn to face a nearby player and show quest/shop markers.
func _update_npcs() -> void:
	var me := state.my_tile()
	var gd := GameData.get_instance()
	var level := int(state.me.get("level", 1))
	var taken := {}
	for q in state.quests:
		taken[str(q.get("id", ""))] = q
	for v in views.values():
		if v.kind != "n":
			continue
		var d: Defs.NpcDefinition = gd.npcs.get(str(v.data.get("npc", "")))
		if d == null:
			continue
		if GridUtil.dist(me, v.tile) <= 4 and me.x != v.tile.x:
			v.sprite.flip_h = me.x < v.tile.x
		var mk := _quest_marker(d, taken, level)
		if mk == "" and not d.sells.is_empty():
			mk = "shop"
		if v.marker != mk:
			v.marker = mk
			v.queue_redraw()

## "?" = a quest to hand in here, or a talk/deliver objective aimed at this NPC;
## "!" = a quest this NPC offers whose chain step (`requires`) is unlocked.
func _quest_marker(d: Defs.NpcDefinition, taken: Dictionary, level: int) -> String:
	var mk := ""
	for q in GameData.get_instance().quests.values():
		var t = taken.get(q.id)
		var active: bool = t != null and str(t.get("state", "")) == "active"
		if active and q.ender() == d.id and bool(t.get("complete", false)):
			return "?"
		if active:
			for o in t.get("objectives", []):
				if str(o.get("npc", "")) == d.id and int(o.get("cur", 0)) < int(o.get("need", 1)):
					return "?"
		if t == null and q.giver == d.id and d.quests.has(q.id) and level >= q.level_req and not q.paused:
			var unlocked := true
			for r in q.requires:
				var rt = taken.get(str(r))
				unlocked = unlocked and rt != null and str(rt.get("state", "")) == "done"
			if unlocked:
				mk = "!"
	return mk

## Round light drawn in art pixels (art review 2026-10-22, item 4): one texel per world pixel at
## scale 1 (was a 128 px texture stretched by a fractional scale, so band edges came out soft and
## in screen pixels), and a smooth falloff in 8 small steps instead of 4 hard bands, so where two
## lights overlap their steps no longer add up into rings ("target" look). Cached per radius.
static func _light_texture(radius_px: int) -> Texture2D:
	if _light_tex.has(radius_px):
		return _light_tex[radius_px]
	var d := radius_px * 2
	var img := Image.create_empty(d, d, false, Image.FORMAT_RGBA8)
	for y in d:
		for x in d:
			var r := Vector2(x + 0.5 - radius_px, y + 0.5 - radius_px).length() / radius_px
			var a := 0.0
			if r < 1.0:
				a = pow(1.0 - r, 0.9)            # about the old bands' brightness, without their edges
				a = ceilf(a * LIGHT_STEPS) / LIGHT_STEPS
			img.set_pixel(x, y, Color(1, 1, 1, a))
	var t := ImageTexture.create_from_image(img)
	_light_tex[radius_px] = t
	return t

func _make_light(col: Color, energy: float, radius_tiles: float) -> PointLight2D:
	var l := PointLight2D.new()
	l.texture = _light_texture(int(round(radius_tiles * TS)))
	l.texture_scale = 1.0
	l.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	l.color = col
	l.energy = energy
	return l

## Torches on the front of wall masses facing walkable floor, spaced along each row.
func _place_torches() -> void:
	var data := GameData.get_instance()
	var tex := AssetRegistry.texture("objects", str(map_def.torch.get("sprite", "wall_torch")))   # a region's own lamp (D-089)
	var tc: Array = map_def.torch.get("color", [1.0, 0.66, 0.34])
	_torch_energy = float(map_def.torch.get("energy", 0.7))
	_torch_fps = float(map_def.torch.get("fps", 8.0))
	torch_embers = bool(map_def.torch.get("embers", true))
	var radius := float(map_def.torch.get("radius", 3.4))
	var spacing := int(map_def.torch.get("spacing", TORCH_SPACING))
	var walls: Array = map_def.torch.get("walls", [])      # only these walls carry it (a cave beside ruins)
	for y in range(1, map_def.height - 1):
		var last := -99
		var row: String = map_def.rows[y]
		for x in range(1, map_def.width - 1):
			var t := data.tile_for_symbol(row[x])
			if not t.autoface or (not walls.is_empty() and not walls.has(t.id)):
				continue
			var below := data.tile_for_symbol(str(map_def.rows[y + 1])[x])
			var above := data.tile_for_symbol(str(map_def.rows[y - 1])[x])
			var left := data.tile_for_symbol(row[x - 1])
			var right := data.tile_for_symbol(row[x + 1])
			# a flat stretch of wall front (not a corner) with floor in front of it
			if not below.walkable or above.walkable or not left.autoface or not right.autoface:
				continue
			if x - last < spacing or _cell_hash(x, y) % 3 == 0:
				continue
			last = x
			var sp := Sprite2D.new()
			sp.texture = tex
			sp.hframes = 3
			sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			sp.centered = false
			# y-sorted on the wall's base line, after the wall sprite (drawn on its face)
			sp.position = Vector2(x * TS, (y + 1) * TS)
			sp.offset = Vector2(0, -TS - 5)
			entity_layer.add_child(sp)
			var l := _make_light(Color(float(tc[0]), float(tc[1]), float(tc[2])), _torch_energy, radius)
			l.position = Vector2(x * TS + TS / 2, y * TS + 1)
			add_child(l)
			_torches.append([sp, l, float(_cell_hash(x, y) % 100) / 16.0])

## Height (D-122): on a mountain map (map_def.heights, written by tools/art/mountain_layout.py)
## a terrace must read as higher than the ground below it. Light comes from the top-left, so
## over the floor, under the creatures, one overlay drawn once per map:
##   - the lower a terrace, the darker it lies (the summit is untouched);
##   - where rock makes the drop (a cliff, a ledge, a face: one side of the edge is a wall),
##     the terrace's edge facing north or west is lit, its edge facing east is dark, and the
##     ground east and south of it lies in its shadow, fading away from it;
##   - where the ground runs on from one terrace to the other (a trail's ramp: both sides
##     walkable) there is no edge at all: the darkness fades from one level to the other across
##     the two cells (review 2026-11-06: straight light and dark lines ran along the ramps).
const HEIGHT_DARK := 0.12                      # per terrace below the highest
## The rock a drop is made of: cliffs, their fronts and ledges, the mesas' rims (a tree or a
## boulder standing on a terrace's border is no drop: review 2026-11-06).
static func _is_drop_rock(t: Defs.TileDefinition) -> bool:
	return t.autoface or t.id.ends_with("_drop") or t.id.ends_with("ledge") or t.id.begins_with("mesa_rim")
func _build_height_shade() -> void:
	var old := floor_fx.get_node_or_null("HeightShade")   # the map loaded again: the old one goes now
	if old:
		floor_fx.remove_child(old)
		old.queue_free()
	var hs: Array = map_def.heights
	if hs.size() != map_def.height:
		return
	var w := map_def.width
	var h := map_def.height
	var data := GameData.get_instance()
	var lv := []
	var walk := []
	var rock := []
	var top := 0
	for y in h:
		var row: Array = []
		var wr: Array = []
		var rr: Array = []
		var s := str(hs[y])
		var tr: String = map_def.rows[y]
		for x in w:
			var k := int(s[x]) if x < s.length() and s[x] >= "0" and s[x] <= "9" else 0
			row.append(k)
			var td := data.tile_for_symbol(tr[x])
			wr.append(td.walkable)
			rr.append(_is_drop_rock(td))
			top = maxi(top, k)
		lv.append(row)
		walk.append(wr)
		rock.append(rr)
	if top == 0:
		return
	var img := Image.create_empty(w * TS, h * TS, false, Image.FORMAT_RGBA8)
	var at := func(x: int, y: int) -> int:
		return int(lv[clampi(y, 0, h - 1)][clampi(x, 0, w - 1)])
	var open := func(x: int, y: int) -> bool:
		return bool(walk[clampi(y, 0, h - 1)][clampi(x, 0, w - 1)])
	var hard := func(x: int, y: int) -> bool:
		return bool(rock[clampi(y, 0, h - 1)][clampi(x, 0, w - 1)])
	var dark := func(x: int, y: int) -> float:
		return (top - int(at.call(x, y))) * HEIGHT_DARK
	const SUB := 2                                   # a ramp's fade, in 2 px steps
	for y in h:
		for x in w:
			var k: int = lv[y][x]
			var px := x * TS
			var py := y * TS
			var a: float = dark.call(x, y)
			var me: bool = walk[y][x]
			var me_rock: bool = rock[y][x]
			# 1. the darkness of the level, faded where no rock stands between the two levels
			var ramp := {}
			if not me_rock:
				for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
					if not hard.call(x + d.x, y + d.y) and at.call(x + d.x, y + d.y) != k:
						ramp[d] = (a + float(dark.call(x + d.x, y + d.y))) * 0.5
			if ramp.is_empty():
				if a > 0.0:
					img.fill_rect(Rect2i(px, py, TS, TS), Color(0, 0, 0, a))
			else:
				var n := TS / SUB
				for sy in n:
					for sx in n:
						var u := (sx + 0.5) / n
						var v := (sy + 0.5) / n
						var val := a
						if ramp.has(Vector2i(-1, 0)) and u < 0.5: val += (float(ramp[Vector2i(-1, 0)]) - a) * (1.0 - u * 2.0)
						if ramp.has(Vector2i(1, 0)) and u > 0.5: val += (float(ramp[Vector2i(1, 0)]) - a) * (u * 2.0 - 1.0)
						if ramp.has(Vector2i(0, -1)) and v < 0.5: val += (float(ramp[Vector2i(0, -1)]) - a) * (1.0 - v * 2.0)
						if ramp.has(Vector2i(0, 1)) and v > 0.5: val += (float(ramp[Vector2i(0, 1)]) - a) * (v * 2.0 - 1.0)
						if val > 0.0:
							img.fill_rect(Rect2i(px + sx * SUB, py + sy * SUB, SUB, SUB), Color(0, 0, 0, val))
			# 2. edges and shadows only where rock makes the drop (one side is cliff or ledge)
			var wv: int = at.call(x - 1, y)
			var w_rock: bool = me_rock or hard.call(x - 1, y)
			var n_rock: bool = me_rock or hard.call(x, y - 1)
			var e_rock: bool = me_rock or hard.call(x + 1, y)
			if wv > k and w_rock:                          # the ground east of a higher terrace
				for i in 9:
					img.fill_rect(Rect2i(px + i, py, 1, TS), Color(0, 0, 0, a + 0.42 * (1.0 - i / 9.0)))
			if at.call(x, y - 1) > k and n_rock:           # the ground south of a higher terrace
				for i in 9:
					img.fill_rect(Rect2i(px, py + i, TS, 1), Color(0, 0, 0, a + 0.40 * (1.0 - i / 9.0)))
			if at.call(x, y - 1) < k and n_rock:           # the rim: lit facing north
				img.fill_rect(Rect2i(px, py, TS, 1), Color(1, 0.95, 0.85, 0.40))
				img.fill_rect(Rect2i(px, py + 1, TS, 1), Color(1, 0.95, 0.85, 0.16))
			if wv < k and w_rock:                          # lit facing west
				img.fill_rect(Rect2i(px, py, 1, TS), Color(1, 0.95, 0.85, 0.34))
			if at.call(x + 1, y) < k and e_rock:           # dark facing east
				img.fill_rect(Rect2i(px + TS - 2, py, 2, TS), Color(0, 0, 0, 0.30))
	var sp := Sprite2D.new()
	sp.texture = ImageTexture.create_from_image(img)
	sp.centered = false
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sp.z_index = -1                  # over the tiles and their borders, under the floor effects
	sp.name = "HeightShade"
	floor_fx.add_child(sp)

## Lava lights up dark places (D-121: the Magma Caverns): a warm light over some of its cells,
## one per few tiles so a lake of fire glows without stacking dozens of lights; they breathe
## slowly with the decor lights and switch off away from the player.
const LAVA_TILES := ["lava"]
func _place_lava_lights() -> void:
	var data := GameData.get_instance()
	var taken := {}
	for y in range(1, map_def.height - 1):
		var row: String = map_def.rows[y]
		for x in range(1, map_def.width - 1):
			if not data.tile_for_symbol(row[x]).id in LAVA_TILES:
				continue
			var k := Vector2i(x / 3, y / 3)                  # at most one light per 3x3 block
			if taken.has(k):
				continue
			taken[k] = true
			var l := _make_light(Color(1.0, 0.5, 0.2), 0.55, 2.6)
			l.position = Vector2(x * TS + TS / 2, y * TS + TS / 2)
			add_child(l)
			_decor_lights.append([l, float(_cell_hash(x, y) % 100) / 16.0, 0.55, false])

## Water sparkle: tiny glints that blink on the water tiles near the camera (lakes, sewer
## and swamp water) and on the fountain basin. Nothing moves; they only fade in and out.
const WATER_TILES := ["water", "water_deep", "sewer_water", "swamp_water"]
var glints: WaterGlints

func _setup_glints() -> void:
	if glints == null or not is_instance_valid(glints) or glints.is_queued_for_deletion():
		glints = WaterGlints.new()   # the map reload clears floor_fx
		glints.world = self
		floor_fx.add_child(glints)
	glints.cells.clear()
	glints.spots.clear()
	glints.items.clear()
	var data := GameData.get_instance()
	for y in map_def.height:
		var row: String = map_def.rows[y]
		for x in map_def.width:
			if _look(data.tile_for_symbol(row[x])).id in WATER_TILES:
				glints.cells[Vector2i(x, y)] = true

## Glints on the water drawn inside a decor sprite (fountain basin): a child of the sprite,
## in its local space, so they share its depth and draw over it.
func _add_basin_glints(sp: Sprite2D, tex: Texture2D) -> void:
	var g := WaterGlints.new()
	g.world = self
	var img := tex.get_image()
	for py in range(0, img.get_height(), 2):
		for px in range(0, img.get_width(), 2):
			var c := img.get_pixel(px, py)
			if c.a > 0.9 and c.b > c.r + 0.25 and c.b > 0.45:
				g.spots.append(sp.offset + Vector2(px, py))
	sp.add_child(g)

## Fountain water in motion, drawn over the sprite in its local space (art pixels): light
## runs up the jet, a crown of drops spills from its top into the bowl, drops slide down the
## falling arcs, and rings spread where they land and around the pillar foot. Every pixel of
## a ring is clipped to the basin water, so nothing is drawn over the stone.
class FountainFlow extends Node2D:
	const JET_X := [38, 41]            # the white core of the jet (columns)
	const JET_TOP := 0
	const JET_BASE := 19
	const BOWL_Y := 20
	## the falling arc on the left (the right one mirrors it around x = 39)
	const ARC := [Vector2(25, 22), Vector2(23, 23), Vector2(22, 25), Vector2(22, 27), Vector2(21, 29),
		Vector2(20, 32), Vector2(19, 36), Vector2(18, 39), Vector2(17, 44), Vector2(16, 48), Vector2(16, 52)]
	const LAND := Vector2(19, 56)       # where the arc water hits the basin
	const PILLAR := Vector2(39.5, 66.5)  # the pillar foot, centre of the slow ripples
	const C_LIGHT := Color(0.86, 0.97, 1.0)
	const C_FLOW := Color(0.36, 0.72, 0.95)
	var o := Vector2.ZERO               # sprite offset: art pixel (0,0) in local space
	var water := {}                     # Vector2i art pixel -> true (basin water)
	var t := 0.0
	var crown: Array = []               # [pos, vel] drops thrown from the top of the jet
	var _crown_acc := 0.0

	func setup(sp: Sprite2D, tex: Texture2D) -> void:
		o = sp.offset
		var img := tex.get_image()
		for py in range(44, img.get_height()):
			for px in img.get_width():
				var c := img.get_pixel(px, py)
				if c.a > 0.9 and c.b > c.r + 0.25:
					water[Vector2i(px, py)] = true

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		t += delta
		_crown_acc += delta
		if _crown_acc > 0.16:
			_crown_acc = 0.0
			var side := -1.0 if randf() < 0.5 else 1.0
			crown.append([Vector2(randf_range(38.5, 41.5), JET_TOP), Vector2(side * randf_range(5, 13), randf_range(-16, -9))])
		var keep: Array = []
		for d in crown:
			d[1].y += 70.0 * delta
			d[0] += d[1] * delta
			if d[0].y < BOWL_Y:
				keep.append(d)
		crown = keep
		queue_redraw()

	func _px(p: Vector2, col: Color, sz := Vector2.ONE) -> void:
		draw_rect(Rect2(o + p.floor(), sz), col)

	## An ellipse ring of single pixels, only where it lies on the water.
	func _ring(c: Vector2, rx: float, ry: float, col: Color) -> void:
		var n := int(maxf(8.0, rx * 5.0))
		var seen := {}
		for k in n:
			var a := TAU * k / n
			var q := Vector2i(roundi(c.x + cos(a) * rx), roundi(c.y + sin(a) * ry))
			if water.has(q) and not seen.has(q):
				seen[q] = true
				_px(Vector2(q), col)

	func _arc_point(u: float) -> Vector2:
		var f := clampf(u, 0.0, 1.0) * (ARC.size() - 1)
		var i := mini(int(f), ARC.size() - 2)
		return (ARC[i] as Vector2).lerp(ARC[i + 1], f - i)

	func _draw() -> void:
		# jet: bands of light rising through the column
		for k in 3:
			var y := JET_BASE - fposmod(t * 26.0 + k * 7.0, JET_BASE - JET_TOP + 1)
			_px(Vector2(JET_X[0], y), Color(C_FLOW, 0.35), Vector2(JET_X[1] - JET_X[0] + 1, 2))
		for k in 2:                                  # the edges glint now and then
			var y2 := JET_BASE - fposmod(t * 19.0 + k * 11.0, JET_BASE - JET_TOP + 1)
			_px(Vector2(37 if k == 0 else 42, y2), Color(C_LIGHT, 0.8))
		# crown: drops spilling from the top of the jet into the bowl
		for d in crown:
			_px(d[0], Color(C_LIGHT, 0.9))
		# arcs: drops sliding down (they speed up as they fall)
		for side in [-1, 1]:
			for k in 3:
				var u := fposmod(t * 0.9 + k / 3.0 + (0.17 if side > 0 else 0.0), 1.0)
				u = u * u
				var p := _arc_point(u)
				var q := _arc_point(maxf(0.0, u - 0.06))
				if side > 0:
					p.x = 78 - p.x
					q.x = 78 - q.x
				_px(q, Color(C_FLOW, 0.6))
				_px(p, Color(C_LIGHT, 0.95))
		# landing splashes: small rings where the arcs meet the water
		for side in [-1, 1]:
			var c := LAND if side < 0 else Vector2(78 - LAND.x, LAND.y)
			for k in 2:
				var f := fposmod(t * 1.3 + k * 0.5 + (0.25 if side > 0 else 0.0), 1.0)
				_ring(c, 1.0 + f * 4.0, 0.6 + f * 1.8, Color(C_LIGHT, 0.55 * (1.0 - f)))
		# slow ripples spreading from the pillar foot
		for k in 3:
			var g := fposmod(t * 0.28 + k / 3.0, 1.0)
			var rx := 8.0 + g * 22.0
			_ring(PILLAR, rx, rx * 0.42, Color(C_LIGHT, 0.24 * sin(PI * g)))

## Boss lever plates (docs/BOSSES.md): five stone plates in front of the lever, numbered
## 1-5. Plate 1 (gold rim) is where the puller stands. Slightly raised: lit top edge, dark
## bottom edge, so they read as stones set in the floor.
func _build_boss_plates() -> void:
	for b in GameData.get_instance().bosses_cfg.get("bosses", []):
		if str(b.get("lever_map", "")) != map_def.id or bool(b.get("closed", false)):
			continue                # D-085: a boss waiting for its dungeon has no lever
		var pl := BossPlates.new()
		var r = b.get("safe", [])
		if r.size() == 4:
			pl.safe = Rect2(Vector2(int(r[0]), int(r[1])) * 16.0, Vector2(int(r[2]) - int(r[0]) + 1, int(r[3]) - int(r[1]) + 1) * 16.0)
		for s in b.get("slots", []):
			pl.tiles.append(Vector2(int(s[0]), int(s[1])))
		floor_fx.add_child(pl)

class BossPlates extends Node2D:
	var tiles: Array = []
	var safe := Rect2()                # protection zone around the lever: a faint dotted edge
	func _draw() -> void:
		var f := ThemeDB.fallback_font
		if safe.size != Vector2.ZERO:
			var col := Color(0.6, 0.8, 1.0, 0.35)
			for x in range(int(safe.position.x), int(safe.end.x), 4):
				draw_rect(Rect2(x, safe.position.y, 2, 1), col)
				draw_rect(Rect2(x, safe.end.y - 1, 2, 1), col)
			for y in range(int(safe.position.y), int(safe.end.y), 4):
				draw_rect(Rect2(safe.position.x, y, 1, 2), col)
				draw_rect(Rect2(safe.end.x - 1, y, 1, 2), col)
		for i in tiles.size():
			var o: Vector2 = tiles[i] * 16.0 + Vector2(2, 2)
			var r := Rect2(o, Vector2(12, 12))
			draw_rect(r, Color(0.33, 0.31, 0.36))                            # stone
			draw_rect(Rect2(o, Vector2(12, 1)), Color(0.55, 0.53, 0.58))     # lit top edge
			draw_rect(Rect2(o + Vector2(0, 11), Vector2(12, 1)), Color(0.12, 0.1, 0.13))   # shadowed bottom edge
			var rim := Color(0.95, 0.72, 0.3) if i == 0 else Color(0.55, 0.42, 0.28)
			draw_rect(r.grow(-1), rim, false, 1.0)
			var n := str(i + 1)
			draw_string(f, o + Vector2(3, 10), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.08, 0.05, 0.03))
			draw_string(f, o + Vector2(3, 9), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, rim.lightened(0.2))

class WaterGlints extends Node2D:
	var world: Node2D
	var cells := {}                # Vector2i water tile -> true
	var spots: Array = []          # exact pixel spots (fountain basin)
	var items: Array = []          # [pos, age, life]
	var _acc := 0.0
	func _process(delta: float) -> void:
		if cells.is_empty() and spots.is_empty():
			return
		_acc += delta
		if _acc > 0.09:
			_acc = 0.0
			var cam: Vector2 = world.camera.position
			var ct := Vector2i(floori(cam.x / 16), floori(cam.y / 16))
			for k in 4:
				var t := ct + Vector2i(randi_range(-22, 22), randi_range(-13, 13))
				if cells.has(t):
					items.append([Vector2(t.x * 16 + randi_range(2, 13), t.y * 16 + randi_range(2, 13)), 0.0, randf_range(0.5, 0.9)])
					break
			if not spots.is_empty() and randf() < 0.6:
				items.append([spots[randi() % spots.size()], 0.0, randf_range(0.4, 0.7)])
		var alive: Array = []
		for g in items:
			g[1] += delta
			if g[1] < g[2]:
				alive.append(g)
		items = alive
		queue_redraw()
	func _draw() -> void:
		for g in items:
			var a := sin(PI * float(g[1]) / float(g[2]))
			var p: Vector2 = g[0]
			draw_rect(Rect2(p, Vector2(1, 1)), Color(1, 1, 1, 0.9 * a))
			if a > 0.55:
				draw_rect(Rect2(p + Vector2(-1, 0), Vector2(3, 1)), Color(0.85, 0.95, 1, 0.45 * a))
				draw_rect(Rect2(p + Vector2(0, -1), Vector2(1, 3)), Color(0.85, 0.95, 1, 0.45 * a))

func _update_lights(delta: float) -> void:
	if not player_light.enabled:
		return
	_light_t += delta
	var me_v = views.get(state.player_id)
	if me_v:
		player_light.global_position = me_v.global_position + Vector2(0, -6)
	var me := state.my_tile()
	for tr in _torches:
		var l: PointLight2D = tr[1]
		var ph: float = tr[2]
		var near: bool = absf(l.position.x / TS - me.x) < 22 and absf(l.position.y / TS - me.y) < 14
		l.enabled = near
		if near:
			# 3.1.1: a slow, small breath (was +-17 % with a 2.7 Hz flutter: the banded light
			# jumped bands and the dark rooms pulsed); the flame sprite keeps the motion
			l.energy = _torch_energy + 0.03 * sin(_light_t * 2.6 + ph) + 0.012 * sin(_light_t * 6.1 + ph * 2.0)
			(tr[0] as Sprite2D).frame = int(_light_t * _torch_fps + ph) % 3
	for dl in _decor_lights:
		var dlight: PointLight2D = dl[0]
		var near2: bool = absf(dlight.position.x / TS - me.x) < 22 and absf(dlight.position.y / TS - me.y) < 14
		dlight.enabled = near2
		if near2:
			dlight.energy = float(dl[2]) + 0.03 * sin(_light_t * 2.3 + float(dl[1])) + 0.012 * sin(_light_t * 5.7 + float(dl[1]) * 2.0)

func _process(delta: float) -> void:
	_update_lights(delta)
	_step_decor_anims(delta)
	_anim_t += delta
	_npc_acc += delta
	if _npc_acc > 0.25:
		_npc_acc = 0.0
		_update_npcs()
	var fi := int(_anim_t * 9.0)
	for sp in _floor_anims:
		sp.frame = (fi + int(sp.get_meta("phase", 0))) % sp.hframes
	var sv := self_view()
	if sv and predictor.enabled and state.in_game:
		var step := predictor.update(Time.get_ticks_msec(), _can_enter)
		if step.x >= 0:
			_show_predicted(sv, step)
	if sv:
		camera.position = clamp_camera(sv.position + Vector2(0, -8)).round()
	if _shake_left > 0.0:
		_shake_left -= delta
		var k := _shake_px * clampf(_shake_left / maxf(0.01, _shake_dur), 0.0, 1.0)
		camera.offset = Vector2(randf_range(-k, k), randf_range(-k, k)).round()
	elif camera.offset != Vector2.ZERO:
		camera.offset = Vector2.ZERO
	_cull_acc += delta
	if _cull_acc > 0.2:
		_cull_acc = 0.0
		_cull_views()
	if not EntityView.names_in_ui:
		_layout_names()
	# roofs: hidden while the player stands inside that house (incl. its door row)
	var me := state.my_tile()
	# objects (depot, dummies, statues) are taller than their tile: see-through while they hide you
	for v in views.values():
		if v.kind == "o":
			var hid: bool = me == v.tile + Vector2i(0, -1)
			var wa := 0.6 if hid else 1.0
			if v.modulate.a != wa:
				v.modulate.a = move_toward(v.modulate.a, wa, delta * 5.0)
	for oc in _occluders:
		var hide: bool = (oc[1] as Rect2i).has_point(me)
		var node: CanvasItem = oc[0]
		var want_a := 0.6 if hide else 1.0
		if node.modulate.a != want_a:
			node.modulate.a = move_toward(node.modulate.a, want_a, delta * 5.0)
	for rn: Roof in _roofs:
		var r: Rect2i = rn.rect
		var inside := me.x >= r.position.x and me.x < r.end.x and me.y >= r.position.y and me.y <= r.end.y
		var behind: bool = me.x >= r.position.x and me.x < r.end.x and me.y >= r.position.y - rn.lift and me.y < r.position.y
		var want := 0.0 if inside else (0.72 if behind else 1.0)   # see-through while it hides you
		rn.modulate.a = move_toward(rn.modulate.a, want, delta * 5.0)

## The camera stops at the map's edges, so the screen is never half black beside a border
## (D-070). A map smaller than the view stays centred.
func clamp_camera(want: Vector2) -> Vector2:
	if map_def == null:
		return want
	var half := get_viewport_rect().size / camera.zoom * 0.5
	var size := Vector2(map_def.width, map_def.height) * TS
	var out := want
	for ax in [0, 1]:
		if size[ax] <= half[ax] * 2.0:
			out[ax] = size[ax] * 0.5
		else:
			out[ax] = clampf(want[ax], half[ax], size[ax] - half[ax])
	return out

## World rect the camera shows, grown by a margin (culling of views, dust and effects).
func view_rect(margin := 64.0) -> Rect2:
	var half := get_viewport_rect().size / camera.zoom * 0.5
	return Rect2(camera.position - half, half * 2.0).grow(margin)

## Entity views far off screen stop animating (they jump to their tile when seen again).
func _cull_views() -> void:
	var r := view_rect(96.0)
	for v in views.values():
		v.set_offscreen(not r.has_point(v.position))

## The client's view of whether the own character may step on `t` (the server decides).
func _can_enter(t: Vector2i) -> bool:
	if map_def == null or t.x < 0 or t.y < 0 or t.x >= map_def.width or t.y >= map_def.height:
		return false
	if not GameData.get_instance().tile_for_symbol(str(map_def.rows[t.y])[t.x]).walkable or _teleport_tiles.has(t):
		return false
	for e in state.entities.values():
		if int(e.get("x", -1)) != t.x or int(e.get("y", -1)) != t.y:
			continue
		var k := str(e.get("k", ""))
		if k == "o" or (k == "f" and bool(e.get("bar", false))) or (k in ["m", "n"] and int(e.get("hp", 100)) > 0):
			return false
	return true

func _show_predicted(v: EntityView, t: Vector2i) -> void:
	var e := v.data.duplicate()
	e["x"] = t.x
	e["y"] = t.y
	e["st"] = predictor.step_ms(predictor.dir) if predictor.dir != 0 else int(e.get("st", 250))
	var dx := Fe4rConst.dir_vec(predictor.dir).x
	if dx != 0:
		e["fl"] = dx < 0
	v.update_state(e)

## True when `t` is under a roof that is currently shown (the player is outside), so
## labels of whoever stands there (e.g. a shopkeeper) stay hidden like the sprite.
## Mobile (names drawn in the world): names that would touch are stacked upward. Your own
## keeps its place, then the ones nearer the bottom of the screen (in front).
func _layout_names() -> void:
	var f := ThemeDB.fallback_font
	var named: Array = []
	for v in views.values():
		if v.show_name and v.visible and not v.offscreen:
			named.append(v)
		elif v.name_lift != 0.0:
			v.name_lift = 0.0
	named.sort_custom(func(a, b): return a.is_self or (not b.is_self and a.position.y > b.position.y))
	var rects: Array = []
	for v in named:
		rects.append(v.name_rect(f, 6))
	var lifts := EntityView.stack_labels(rects, 7.0)
	for i in named.size():
		if named[i].name_lift != lifts[i]:
			named[i].name_lift = lifts[i]
			named[i].queue_redraw()

func roof_covers(t: Vector2i) -> bool:
	for rn: Roof in _roofs:
		if rn.modulate.a > 0.5 and rn.rect.has_point(t):
			return true
	return false

func screen_to_tile(screen_pos: Vector2) -> Vector2i:
	var wp := get_viewport().get_canvas_transform().affine_inverse() * screen_pos
	return Vector2i(floori(wp.x / TS), floori(wp.y / TS))

signal tile_looked(t: Vector2i)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		tile_looked.emit(screen_to_tile(event.position))      # right-click on the map: look
		return
	if event is InputEventScreenTouch and event.pressed:
		var t := screen_to_tile(event.position)
		if OS.is_debug_build():
			print("[tap] pos=%s tile=%s me=%s vp=%s" % [event.position, t, state.my_tile(), get_viewport_rect().size])
		tile_tapped.emit(t)

## Entity views at/near a tile (sprites are tiny: 1-tile tolerance, nearest first).
func entities_near(t: Vector2i, tolerance := 1) -> Array:
	var out: Array = []
	for v in views.values():
		var d := GridUtil.dist(v.tile, t)
		if d <= tolerance:
			out.append(v)
	out.sort_custom(func(a, b): return GridUtil.dist(a.tile, t) < GridUtil.dist(b.tile, t))
	return out

# ---- FX -----------------------------------------------------------------------------
const ELEMENT_COLORS := {"physical": Color(1, 1, 1), "fire": Color(1, 0.55, 0.15), "ice": Color(0.55, 0.9, 1),
	"holy": Color(1, 0.95, 0.45), "energy": Color(0.75, 0.55, 1), "earth": Color(0.55, 0.85, 0.3),
	"death": Color(0.6, 0.3, 0.55), "": Color(1, 1, 1)}

## Damage numbers on creatures, in their element colour (DawnBringer tones).
const DAMAGE_COLORS := {"physical": Color("ffffff"), "fire": Color("df7126"), "ice": Color("5fcde4"),
	"holy": Color("fbf236"), "energy": Color("d77bba"), "earth": Color("99e550"), "death": Color("d95763")}

var _dying := {}                    # entity id -> msec of its death fx (fade out on removal)
var _hit_avg := 0.0                 # running average of damage numbers (for the "heavy hit" pop)

## The rare drop glint's colour per rarity (the item tooltip's rarity colours).
const RARITY_GLINT := {"rare": Color(0.45, 0.65, 1.0), "epic": Color(0.8, 0.45, 1.0), "legendary": Color(1.0, 0.8, 0.3)}

## The weight of a blow (the pixelfx pack, 2026-11-07, after patch-gg/pixelfx's "acting"): every
## hit rocks the target back a pixel; a heavy blow of yours freezes it and you for a few frames
## on a white-hot flash and nudges the camera; a big blow on you rocks you back. The hit-stop
## follows Menu > Interface > Camera shake (off: no freeze either).
func _hit_weight(src: EntityView, dst: EntityView, amount: int, heavy: bool) -> void:
	var mine := src != null and src.is_self and dst.kind == "m"
	var away := Vector2.ZERO
	if src and src != dst:
		away = dst.position - src.position
	if heavy and mine:
		dst.modulate = Color(2.4, 2.4, 2.4)                 # white-hot on contact
		var tw := create_tween()
		tw.tween_property(dst, "modulate", Color(1.6, 0.6, 0.6), 0.05)
		tw.tween_property(dst, "modulate", Color.WHITE, 0.16)
		if shake_pct > 0:
			dst.hitstop(0.07)
			src.hitstop(0.07)
			shake(1.0, 0.1)
		dst.recoil(away, 2.0, 0.07 if shake_pct > 0 else 0.0)
		return
	dst.modulate = Color(1.6, 0.6, 0.6)
	create_tween().tween_property(dst, "modulate", Color.WHITE, 0.18)
	var big := false
	if dst.is_self and state != null:
		big = amount * 100 >= 15 * maxi(1, int(state.me.get("max_hp", 100)))   # 15% of your health or more
	dst.recoil(away, 2.0 if big else 1.0)
	if big:
		shake(1.5, 0.15)

## A hit well above the recent average (or big in absolute terms) pops.
var _float_side := 1.0

func _heavy_hit(amount: int) -> bool:
	var heavy := _hit_avg > 0.0 and amount >= maxf(12.0, _hit_avg * 1.8)
	_hit_avg = float(amount) if _hit_avg == 0.0 else lerpf(_hit_avg, float(amount), 0.15)
	return heavy

func show_fx(msg: Dictionary) -> void:
	var t := str(msg.get("type", ""))
	var src: EntityView = views.get(int(msg.get("src", 0)))
	var dst: EntityView = views.get(int(msg.get("dst", 0)))
	if not _fx_on_screen(msg, src, dst):
		# nothing to see: skip the nodes, keep the bookkeeping
		if t == "death" and dst:
			_dying[dst.id] = Time.get_ticks_msec()
		return
	var el := str(msg.get("el", "physical"))
	var ecol: Color = ELEMENT_COLORS.get(el, Color.WHITE)
	if t in ["hit", "miss", "block", "shot"] and src and dst and src != dst and src.kind in ["p", "m"]:
		src.face_toward(dst.position)        # the attacker turns to its target and stays so
	if t in ["hit", "miss", "block"] and src and dst and src != dst and src.kind in ["p", "m"]:
		if GridUtil.dist(src.tile, dst.tile) <= 1:
			src.lunge(dst.position - src.position)
			src.play_pose("attack")
	match t:
		"hit":
			if dst:
				var amount := int(msg.get("amount", 0))
				var col := Color(1, 0.3, 0.25) if dst.is_self or dst.kind == "p" else DAMAGE_COLORS.get(el, Color(1, 0.95, 0.85))
				var heavy := _heavy_hit(amount)
				if heavy and not (dst.is_self or dst.kind == "p"):
					col = Color(1.0, 0.8, 0.28)        # a heavy blow of yours: gold
				_float(dst.visual_center(), str(amount), col, 0.9 if heavy else 0.8, heavy)
				if amount > 0:
					var phys := el == "physical" or el == ""
					# impact sparks in the element's own shape (tools/art/anim_fx_art.py)
					if not _anim(dst.visual_center(), "hit_" + ("physical" if phys else el), 0.3):
						_anim(dst.visual_center(), "fx_" + ("physical" if phys else el), 0.3)
					if not phys:
						_fx_light(dst.visual_center(), ecol, 2.0, 0.9, 0.3)
				_hit_weight(src, dst, amount, heavy)
		"mana_hit":
			if dst:
				_float(dst.visual_center(), str(int(msg.get("amount", 0))), Color(0.45, 0.6, 1))
				_anim(dst.visual_center(), "fx_mana", 0.35)
		"buff":
			if dst:
				# each buff kind has its own gentle effect (haste wind, shield hexagon, mana ward...)
				var bsd: Defs.SpellDefinition = GameData.get_instance().spells.get(str(msg.get("spell", "")))
				var bfx := SpellFx.buff_fx(bsd)
				# the words' flavour tints it softly (Rush "velo kor" reddish, Fleet Foot "velo sanc" gold)
				var btint := Color.WHITE if SpellFx.tint(bsd) in ["", "party"] else SpellFx.tint_color(bsd).lerp(Color.WHITE, 0.55)
				if not _anim(dst.visual_center(), bfx, 0.6, 0.0, 1.0, btint):
					_anim(dst.visual_center() + Vector2(0, -2), "fx_buff", 0.6)
				_fx_light(dst.visual_center(), SpellFx.BUFF_COLORS.get(bfx, Color(0.75, 0.55, 1)), 2.0, 0.6, 0.5)
		"miss":
			if dst: _float(dst.visual_center(), "miss", Color(0.72, 0.72, 0.76), 0.7, false, true)
		"block":
			if dst: _float(dst.visual_center(), "block", Color(0.55, 0.75, 1.0), 0.7, false, true)
		"heal":
			if dst and int(msg.get("amount", 0)) > 0:
				_float(dst.visual_center(), "+%d" % int(msg["amount"]), Color(0.4, 1, 0.45))
				_anim(dst.visual_center() + Vector2(0, -2), "fx_heal", 0.6)
				_fx_light(dst.visual_center(), Color(0.45, 1, 0.55), 2.2, 0.7, 0.6)
		"mana":
			if dst and int(msg.get("amount", 0)) > 0: _float(dst.visual_center(), "+%d" % int(msg["amount"]), Color(0.45, 0.6, 1))
		"shot":
			if src and dst:
				_shot(src.visual_center(), dst.visual_center(), ecol, el)
				src.lunge(src.position - dst.position, 1.0)       # small recoil when shooting
				src.play_pose("attack")
		"spell", "aoe":
			var center := EntityView.tile_to_px(Vector2i(int(msg.get("x", 0)), int(msg.get("y", 0)))) + Vector2(0, -8)
			var r := int(msg.get("r", 0))
			var sid := str(msg.get("spell", ""))
			var sd: Defs.SpellDefinition = GameData.get_instance().spells.get(sid)
			var rune := bool(msg.get("rune", false))
			if sd and (sd.type.contains("heal") or sd.type.contains("buff") or sd.type == "conjure"):
				ecol = SpellFx.tint_color(sd)      # holy heals gold, a fire rune's conjure orange...
			if src:
				if dst and dst != src:
					src.face_toward(dst.position)     # a spell at someone: turn to them
				elif center.distance_to(src.position) > 8.0:
					src.face_toward(center + Vector2(0, 8))      # a rune or an area thrown at a spot
				# melee strikes swing the weapon; everything else raises it to cast
				src.play_pose("attack" if SpellFx.is_strike(sd) else "cast")
			if src and rune:
				var land := _shot(src.visual_center(), center + Vector2(0, 4), ecol, el, SpellFx.projectile(sd, el, true))   # the rune flies to its tile
				if SpellFx.rune_lands(sd):
					# bombs, walls, binding and barriers burst where the stone lands
					_anim(center + Vector2(0, 4), "hit_" + (el if el != "" else "physical"), 0.3, land)
					_ring(center + Vector2(0, 4), 0, ecol, land)
			elif src:
				_ring(src.position + Vector2(0, -3), 0, ecol)    # the caster's glyph
			var tl: Array = msg.get("tiles", [])
			var ult: bool = sd != null and sd.type == "circle" and sd.radius >= 2 and AssetRegistry.has_final("effects", "fx_ult_" + el)
			if SpellFx.is_spin(sd) and src:
				_anim(src.visual_center(), "fx_cleave", 0.32)     # Cleave: the blade spins around the caster
			if ult and not tl.is_empty():
				_ultimate(tl, el, src.tile if src else Vector2i.ZERO, center)
				_fx_light(_tiles_center(tl), ecol, sd.radius + 3.0, 1.2, 0.8)
			elif not tl.is_empty():
				var origin: Vector2i = src.tile if src and not rune else Vector2i(int(msg.get("x", 0)), int(msg.get("y", 0)))
				_tiles(tl, ecol, el, origin, SpellFx.stagger(sd))
				if sd and sd.type == "beam" and src:
					_beam(src.visual_center(), tl, ecol)
				_fx_light(_tiles_center(tl), ecol, 2.5 + sqrt(tl.size() / 2.0) * 0.5, 1.0, 0.45)
			elif r > 0:
				_ring(center, r, ecol)
				_fx_light(center, ecol, r + 2.0, 0.9, 0.4)
			elif dst and sd and sd.type == "target_damage" and src:
				if SpellFx.is_strike(sd):
					# a heavy melee strike: a white flash ring and a second slash on the target
					_ring(dst.visual_center(), 0, Color(1, 1, 1))
					_anim(dst.visual_center(), "fx_physical", 0.24, 0.06)
					if sd.id == "executioner":
						_anim(dst.visual_center(), "hit_death", 0.35, 0.1)
				else:
					_shot(src.visual_center(), dst.visual_center(), ecol, el, SpellFx.projectile(sd, el, false), SpellFx.tier(sid, sd.fx_tier))
			if sd and not rune and src:
				match sd.type:
					"conjure":
						# the conjured rune's element colours the swirl (fire orange, ice cyan...)
						_anim(src.visual_center(), "fx_conjure", 0.6, 0.0, 1.0, ecol.lerp(Color.WHITE, 0.35))
						_item_flash(src.visual_center() + Vector2(13 * (-1 if src.sprite.flip_h else 1), -3), str(sd.conjure.get("item", "")), 0.3)
					"heal_over_time":
						_anim(src.visual_center(), "fx_bless", 0.7, 0.0, 1.0, ecol.lerp(Color.WHITE, 0.5))
					"self_heal", "target_heal", "party_heal":
						_heal_fx(src, sd, ecol)
					"taunt":
						_ring(src.visual_center(), 1, Color(1, 0.35, 0.25))
						_anim(src.visual_center(), "fx_fury", 0.5)
			if t == "aoe" and str(msg.get("name", "")) != "":
				_float(center + Vector2(0, -14), str(msg["name"]), Color(1, 0.5, 0.3))
		"paralyze":
			if dst:
				_float(dst.visual_center() + Vector2(0, -10), "BOUND", Color(0.55, 0.75, 1.0), 1.0)
				_anim(dst.visual_center(), "fx_ice", 0.4)
		"charm":
			CharmFx.play(self, msg, dst)      # bestiary charm proc (D-045)
		"poisoned":
			# swamp venom (D-089): a green word and a puff of venom on the poisoned player
			if dst:
				_float(dst.visual_center() + Vector2(0, -10), "POISONED", Color(0.6, 0.9, 0.31), 0.9, false, true)
				_anim(dst.visual_center(), "fx_earth", 0.4, 0.0, 0.8, Color(0.75, 1.0, 0.55))
		"snare":
			# Root Grasp / Strangling Roots (D-089): roots grip the player's feet
			if dst:
				_float(dst.visual_center() + Vector2(0, -10), "ROOTED", Color(0.85, 0.65, 0.4), 0.9, false, true)
				_anim(dst.position + Vector2(0, -6), "fx_ground_crack", 0.5, 0.0, 1.0, Color(0.9, 0.75, 0.55))
		"brood":
			# a brood keeper calls her brood (D-089)
			if src:
				src.play_pose("attack")
				_float(src.visual_center() + Vector2(0, -18), str(msg.get("name", "")), Color(0.75, 0.9, 0.5), 1.0)
				_anim(src.visual_center(), "fx_summon", 0.5, 0.0, 1.0)
		"tg", "tg_end", "tg_hit", "boss_shout", "boss_phase", "boss_summon_gone", "pool", "pool_end":
			BossFx.play(self, t, msg, src)    # boss mechanics: marked tiles, blows, phases (D-087)
		"tier":
			# item tier effect (Weaver's Anvil, D-056): a thread-pink word over the creature
			var tc := Color(0.95, 0.55, 0.88)
			match str(msg.get("fx", "")):
				"rend":
					if dst: _float(dst.visual_center() + Vector2(0, -12), "REND", tc, 0.9)
				"sidestep":
					if dst: _float(dst.visual_center() + Vector2(0, -12), "SIDESTEP", tc, 0.9)
				"quicken":
					if dst: _float(dst.visual_center() + Vector2(0, -14), "QUICKEN", Color(0.6, 0.9, 1.0), 0.9)
				"ascend":
					if dst:
						_float(dst.visual_center() + Vector2(0, -14), "ASCEND", tc, 1.3)
						_ring(dst.visual_center(), 1, tc)
						_ring(dst.visual_center(), 2, tc.lightened(0.3))
		"achievement":
			if dst:
				# a gold star stamps in just over the head, the word above it (pixelfx pack; rings if the sheet is missing)
				var star := _anim(dst.position + Vector2(0, -28), "fx_achievement", 1.0)
				_float(dst.visual_center() + Vector2(0, -34 if star else -16), "ACHIEVEMENT!", Color(1.0, 0.82, 0.35), 1.6)
				if not star:
					_ring(dst.visual_center(), 1, Color(1.0, 0.82, 0.35))
					_ring(dst.visual_center(), 2, Color(1.0, 0.95, 0.7))
				_fx_light(dst.visual_center(), Color(1, 0.85, 0.4), 3.0, 1.0, 1.0)
		"daily":
			if dst:
				var chest := _anim(dst.position + Vector2(0, -26), "fx_chest", 1.2)      # the chest opens over the head (pixelfx pack)
				_float(dst.visual_center() + Vector2(0, -34 if chest else -14), "DAILY CHEST!", Color(1.0, 0.82, 0.35), 1.2)
				_fx_light(dst.visual_center(), Color(1, 0.8, 0.35), 2.5, 0.9, 1.1)
		"outfit":
			if dst:
				_float(dst.visual_center() + Vector2(0, -14), "NEW OUTFIT!", Color(0.85, 0.6, 1.0), 1.4)
		"fury":
			if dst:
				_float(dst.visual_center() + Vector2(0, -12), "FURIOUS!", Color(1.0, 0.25, 0.2), 1.1)
				_ring(dst.visual_center(), 1, Color(1.0, 0.25, 0.2))
		"forge":
			# the anvil rings: sparks on success, a grey puff on a failure
			if dst:
				var ok := bool(msg.get("ok", false))
				_ring(dst.visual_center(), 1, Color(0.95, 0.55, 0.88) if ok else Color(0.6, 0.6, 0.65))
				_float(dst.visual_center() + Vector2(0, -16), "SUCCESS" if ok else "FAILED", UiKit.C_GOOD if ok else UiKit.C_BAD, 1.1)
		"combo":
			if dst:
				_float(dst.visual_center() + Vector2(0, -14), "COMBO x%d" % int(msg.get("amount", 2)), Color(1, 0.6, 0.2).lerp(Color(1, 0.25, 0.2), (int(msg.get("amount", 2)) - 2) / 2.0), 0.9)
		"level_up":
			if dst:
				# above the name (it covered it), and no vector rings: the pixel-art threads say it (A24 review)
				_float(dst.visual_center() + Vector2(0, -26), "LEVEL %d!" % int(msg.get("amount", 0)), Color(1, 0.85, 0.3), 1.6)
				# gold threads spiral up around the character and tie a knot above its head (art review item 14)
				if not _anim(dst.position + Vector2(0, -16 - 1), "fx_levelup", 1.2):
					_anim(dst.visual_center() + Vector2(0, -2), "fx_holy", 0.7)
				_fx_light(dst.visual_center(), Color(1, 0.85, 0.4), 4.0, 1.1, 1.2)
		"skill_up":
			if dst: _float(dst.visual_center() + Vector2(0, -8), "%s %d" % [str(msg.get("skill", "")).capitalize(), int(msg.get("amount", 0))], Color(0.8, 0.9, 1), 1.4)
		"death":
			if dst:
				if dst.kind == "m":
					# a creature falls: a white pop and a ring of dust along the ground (pixelfx pack)
					if not _anim(dst.position + Vector2(0, -14), "fx_poof", 0.55):
						_anim(dst.visual_center(), "fx_death", 0.5)
				else:
					_ring(dst.visual_center(), 1, Color(0.8, 0.2, 0.2))
					_anim(dst.visual_center(), "fx_death", 0.5)
				_dying[dst.id] = Time.get_ticks_msec()     # its view fades out when removed
		"respawn":
			# a column of light where a fallen player wakes (pixelfx pack)
			if dst:
				_anim(dst.position + Vector2(0, -16), "fx_respawn", 0.9)
				_fx_light(dst.visual_center(), Color(1, 0.9, 0.55), 3.0, 1.0, 0.9)
		"rare_drop":
			# a rare+ item in your corpse: a glint in the rarity's colour (pixelfx pack)
			var at := EntityView.tile_to_px(Vector2i(int(msg.get("x", 0)), int(msg.get("y", 0)))) + Vector2(0, -10)
			var rc: Color = RARITY_GLINT.get(str(msg.get("rarity", "")), Color.WHITE)
			_anim(at, "fx_rare_drop", 0.8, 0.0, 1.0, rc)
			if str(msg.get("rarity", "")) == "legendary":
				_anim(at, "fx_rare_drop", 0.8, 0.5, 1.0, rc)
			_fx_light(at, rc, 2.0, 0.9, 0.9)
		"train":
			if src: _float(src.visual_center(), "•", Color(0.9, 0.9, 0.6), 0.4)
		"lever":
			if dst:
				dst.play_pull()
		"altar", "mechanism", "door", "portal":
			DungeonFx.play(self, t, msg, src, dst)    # dungeon objects used (Art Pass 3.1)
		"quest":
			if dst: _float(dst.visual_center() + Vector2(0, -8), "QUEST!", Color(1, 0.85, 0.3), 1.5)

## True when an effect touches the screen: its source, target, tile or area (the line from
## source to target for projectiles). Effects with no position are always shown.
func _fx_on_screen(msg: Dictionary, src: EntityView, dst: EntityView) -> bool:
	var pts: Array[Vector2] = []
	if src: pts.append(src.position)
	if dst: pts.append(dst.position)
	if msg.has("x") and msg.has("y"):
		pts.append(EntityView.tile_to_px(Vector2i(int(msg["x"]), int(msg["y"]))))
	var tl = msg.get("tiles", [])
	if tl is Array and tl.size() >= 2:
		pts.append(EntityView.tile_to_px(Vector2i(int(tl[0]), int(tl[1]))))
		pts.append(EntityView.tile_to_px(Vector2i(int(tl[tl.size() - 2]), int(tl[tl.size() - 1]))))
	if pts.is_empty():
		return true
	var box := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		box = box.expand(p)
	return view_rect(80.0).intersects(box.grow(8.0))

## Floating combat text. `pop`: a heavy hit starts a size step bigger, snaps back after a
## moment and rises a little higher (whole font sizes, no smooth scaling).
## `small`: a quieter text ("miss", "block"). Numbers leave in a little arc, to alternate sides,
## so a burst of hits does not pile up on one spot.
func _float(pos: Vector2, text: String, color: Color, dur := 0.8, pop := false, small := false) -> void:
	var n := FxText.new()
	n.text = Lang.t(text)                 # "ACHIEVEMENT!", "LEVEL 5!" (docs/LANGUAGES.md)
	n.color = color
	n.small = small
	_float_side = -_float_side
	var side := _float_side * randf_range(2.0, 5.0)
	n.position = (pos + Vector2(side, -4)).round()
	fx_layer.add_child(n)
	var tw := n.create_tween()
	if pop:
		n.big = 2
		n.color = color.lightened(0.3)
		tw.tween_interval(0.1)
		tw.tween_callback(func(): n.big = 1; n.color = color; n.queue_redraw())
	tw.tween_property(n, "position:y", n.position.y - (20 if pop else 14), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(n, "position:x", n.position.x + side * 1.5, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(n, "modulate:a", 0.0, dur * 0.5).set_delay(dur * 0.5)
	tw.tween_callback(n.queue_free)

## Plays a frame-animated effect sheet (assets/effects/<id>.png, 16-px frames) once.
## Returns false when the sheet has no final art (callers keep their drawn fallback).
func _anim(pos: Vector2, fx_id: String, dur := 0.4, delay := 0.0, sc := 1.0, tint := Color.WHITE) -> bool:
	if not AssetRegistry.has_final("effects", fx_id):
		return false
	var tex := AssetRegistry.texture("effects", fx_id)
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sp.hframes = maxi(1, tex.get_width() / tex.get_height())    # square frames (16 or 32 px)
	sp.position = pos
	sp.scale = Vector2(sc, sc)
	sp.modulate = tint
	sp.visible = delay <= 0.0
	fx_layer.add_child(sp)
	var tw := sp.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(sp.show)
	tw.tween_property(sp, "frame", sp.hframes - 1, dur)
	tw.tween_callback(sp.queue_free)
	return true

## Projectile from a to b. Animated sheets (4 frames: flickering core, spinning blade,
## turning rune stone) loop while it flies; a pixel trail follows it (longer and with
## sparks for greater / supreme spells).
## Returns the flight time (seconds), so callers can time the impact.
func _shot(a: Vector2, b: Vector2, color: Color, el := "", sheet := "", tier := 0) -> float:
	var bolt := sheet if sheet != "" else "bolt_" + (el if el != "" else "physical")
	if not AssetRegistry.has_final("effects", bolt):
		bolt = "bolt_" + (el if el != "" else "physical")
	if AssetRegistry.has_final("effects", bolt):
		var sp := Sprite2D.new()
		sp.texture = AssetRegistry.texture("effects", bolt)
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sp.hframes = EntityView.frame_count(sp.texture)
		sp.position = a
		sp.rotation = (b - a).angle()
		fx_layer.add_child(sp)
		_fx_light(Vector2.ZERO, color, 1.6 + tier * 0.4, 0.8, 0.0, sp)      # the bolt carries its light
		var dur := clampf(a.distance_to(b) / 320.0, 0.07, 0.25)
		var trail := FxTrail.new()
		trail.color = color
		trail.target = sp
		trail.length = maxi(2, 5 + tier * 4)       # lesser (Spark): a stub; supreme: a long tail
		trail.sparks = tier
		fx_layer.add_child(trail)
		var tw2 := sp.create_tween()
		tw2.tween_property(sp, "position", b, dur)
		if sp.hframes > 1:
			var nf := sp.hframes
			tw2.parallel().tween_method(func(v: float): sp.frame = int(v) % nf, 0.0, dur * 16.0, dur)
		if tier >= 2:
			tw2.tween_callback(func(): _ring(b, 0, color))            # supreme: a flash on impact
		tw2.tween_callback(sp.queue_free)
		return dur
	var n := FxShot.new()
	n.color = color
	n.position = a
	fx_layer.add_child(n)
	var tw := n.create_tween()
	var d2 := clampf(a.distance_to(b) / 400.0, 0.06, 0.2)
	tw.tween_property(n, "position", b, d2)
	tw.tween_callback(n.queue_free)
	return d2

## Short coloured light burst for spell effects: strong in dark areas (caves light up for
## a moment), faint outdoors. `follow`: attached to a moving node (a bolt) instead.
func _fx_light(pos: Vector2, col: Color, radius_tiles: float, energy: float, dur: float, follow: Node2D = null) -> void:
	if map_def == null:
		return
	if _fx_lights >= MAX_FX_LIGHTS:
		return                          # a crowd fight: the sprites carry the effect without more light passes
	var dark: bool = map_def.area_type in DARK_AREAS
	var l := _make_light(col, energy if dark else energy * 0.3, radius_tiles)
	l.position = pos
	_fx_lights += 1
	l.tree_exiting.connect(func(): _fx_lights -= 1)
	if follow:
		follow.add_child(l)
		return
	fx_layer.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "energy", 0.0, dur).set_ease(Tween.EASE_IN)
	tw.tween_callback(l.queue_free)

## Ultimate (big elemental area spell): 32 px bursts scattered over the area, out of step
## and slightly off-grid, rippling out from the caster, plus a shockwave ring. The bursts
## overlap into one storm instead of a grid of tiles.
func _ultimate(flat: Array, el: String, origin: Vector2i, center: Vector2) -> void:
	var fx := "fx_ult_" + el
	var far := 0
	for i in range(0, flat.size() - 1, 2):
		var c := Vector2i(int(flat[i]), int(flat[i + 1]))
		var d := GridUtil.dist(c, origin)
		far = maxi(far, d)
		if (c.x + c.y) % 2 != 0 and randf() > 0.3:
			continue
		var p := Vector2(c.x * TS + TS / 2 + randf_range(-4, 4), c.y * TS + randf_range(-3, 3))
		_anim(p, fx, 0.5, d * 0.05 + randf() * 0.12)
	var ring_col: Color = ELEMENT_COLORS.get(el, Color.WHITE)
	_ring(center, far, ring_col)

## Heal spells grow with their power (SpellFx.heal_size): lesser heals only get the
## target's green sparkle (the "heal" message), normal ones motes rising round the
## caster, greater ones a soft ring, supreme and party heals a thin column of light.
## Holy heals ("vaen sanc") are tinted gold. Gentle: no flash, no shake.
func _heal_fx(src: EntityView, sd: Defs.SpellDefinition, col: Color) -> void:
	var size := SpellFx.heal_size(sd)
	var c := src.visual_center()
	if size >= 1:
		_anim(c, "fx_bless", 0.7, 0.05, 1.0, col.lerp(Color.WHITE, 0.5))
	if size >= 2:
		_ring(src.position + Vector2(0, -3), 1 if sd.type == "party_heal" else 0, col)
	if size >= 3:
		var n := FxColumn.new()
		n.color = col
		n.position = src.position.round()
		fx_layer.add_child(n)
		var tw := n.create_tween()
		tw.tween_property(n, "t", 1.0, 0.7)
		tw.tween_callback(n.queue_free)
	_fx_light(c, col, 1.5 + size * 0.5, 0.6, 0.5)

## Conjure: the made item's own icon appears beside the caster's hand (in place, no motion), holds a
## moment and fades, so each conjure shows which rune or ammo it made.
func _item_flash(pos: Vector2, item_id: String, delay: float) -> void:
	if item_id == "" or not AssetRegistry.has_final("items", item_id):
		return
	var sp := Sprite2D.new()
	sp.texture = AssetRegistry.texture("items", item_id)
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sp.hframes = EntityView.frame_count(sp.texture)
	sp.position = pos.round()
	sp.modulate.a = 0.0
	fx_layer.add_child(sp)
	var tw := sp.create_tween()
	tw.tween_interval(delay)
	tw.tween_property(sp, "modulate:a", 1.0, 0.1)
	tw.tween_interval(0.35)
	tw.tween_property(sp, "modulate:a", 0.0, 0.25)
	tw.tween_callback(sp.queue_free)

static func _tiles_center(flat: Array) -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	for i in range(0, flat.size() - 1, 2):
		sum += Vector2(int(flat[i]) * TS + TS / 2, int(flat[i + 1]) * TS + TS / 2)
		n += 1
	return sum / maxf(1.0, n)

func _ring(center: Vector2, radius_tiles: int, color: Color, delay := 0.0) -> void:
	var n := FxRing.new()
	n.color = color
	n.max_r = (radius_tiles + 0.5) * TS
	n.position = center
	fx_layer.add_child(n)
	var tw := n.create_tween()
	if delay > 0.0:
		n.visible = false
		tw.tween_interval(delay)
		tw.tween_callback(n.show)
	tw.tween_property(n, "t", 1.0, 0.35)
	tw.tween_callback(n.queue_free)

## Lights every tile an area spell covered (the classic SQM shape from areas.json) in
## sequence, outward from `origin` (the caster, or the rune's target tile): each tile
## flashes its rim, fills and shrinks, and plays the element animation at its own delay.
func _tiles(flat: Array, color: Color, el := "", origin := Vector2i.ZERO, step := 0.04) -> void:
	var n := FxTiles.new()
	n.color = color
	var animated := AssetRegistry.has_final("effects", "fx_" + el)
	if animated:
		n.strength = 0.5
	var last := 0.0
	for i in range(0, flat.size() - 1, 2):
		var cell := Vector2i(int(flat[i]), int(flat[i + 1]))
		var d := float(GridUtil.dist(cell, origin)) * step
		last = maxf(last, d)
		n.cells.append(Vector2(cell.x * TS, cell.y * TS))
		n.delays.append(d)
		if animated:
			_anim(Vector2(cell.x * TS + TS / 2, cell.y * TS + TS / 2), "fx_" + el, 0.42, d)
	fx_layer.add_child(n)
	var tw := n.create_tween()
	tw.tween_property(n, "t", last + FxTiles.LIFE, last + FxTiles.LIFE)
	tw.tween_callback(n.queue_free)

## Beam spells: a 2-px core of light from the caster along the lit tiles, fading fast.
func _beam(from: Vector2, flat: Array, color: Color) -> void:
	if flat.size() < 2:
		return
	var far := Vector2.ZERO
	var best := -1.0
	for i in range(0, flat.size() - 1, 2):
		var p := Vector2(int(flat[i]) * TS + TS / 2, int(flat[i + 1]) * TS + TS / 2)
		if p.distance_to(from) > best:
			best = p.distance_to(from)
			far = p
	var n := FxBeam.new()
	n.color = color
	n.a = from.round()
	n.b = far.round()
	fx_layer.add_child(n)
	var tw := n.create_tween()
	tw.tween_property(n, "t", 1.0, 0.3)
	tw.tween_callback(n.queue_free)

class FxTiles extends Node2D:
	const LIFE := 0.42
	var color := Color.WHITE
	var strength := 1.0
	var cells: Array = []
	var delays: Array = []
	var t := 0.0:
		set(v):
			t = v
			queue_redraw()
	func _draw() -> void:
		for i in cells.size():
			var u: float = (t - float(delays[i])) / LIFE
			if u <= 0.0 or u >= 1.0:
				continue
			var c: Vector2 = cells[i]
			var a := (1.0 - u) * strength
			var inset := floorf(1.0 + 3.0 * u)
			if u < 0.25:        # the rim lights first, bright
				draw_rect(Rect2(c, Vector2(16, 16)), Color(color.lightened(0.55), 0.9 * strength), false, 1.0)
			draw_rect(Rect2(c + Vector2(inset, inset), Vector2(16 - inset * 2, 16 - inset * 2)), Color(color.lightened(0.15), 0.6 * a))
			draw_rect(Rect2(c + Vector2(1, 1), Vector2(14, 14)), Color(color.lightened(0.4), 0.9 * a), false, 1.0)

class FxBeam extends Node2D:
	var color := Color.WHITE
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	var t := 0.0:
		set(v):
			t = v
			queue_redraw()
	func _draw() -> void:
		var w := 3.0 if t < 0.3 else (2.0 if t < 0.65 else 1.0)
		draw_line(a, b, Color(color, 0.55 * (1.0 - t)), w + 2.0)
		draw_line(a, b, Color(color.lightened(0.7), 0.95 * (1.0 - t)), w)

## Pixel trail behind a projectile: remembers the last positions of `target` and draws
## them as fading 1-px dots (2 px near the head); `sparks` adds stray bright pixels.
class FxTrail extends Node2D:
	var color := Color.WHITE
	var target: Node2D
	var length := 5
	var sparks := 0
	var pts: Array = []
	var _fade := 1.0
	func _process(delta: float) -> void:
		if is_instance_valid(target) and not target.is_queued_for_deletion():
			pts.push_front(target.position.round())
			if pts.size() > length:
				pts.pop_back()
		else:
			_fade -= delta * 5.0
			if _fade <= 0.0:
				queue_free()
				return
		queue_redraw()
	func _draw() -> void:
		for i in range(1, pts.size()):
			var k := 1.0 - float(i) / (length + 1)
			var p: Vector2 = pts[i]
			var sz := 2.0 if i < 3 else 1.0
			draw_rect(Rect2(p - Vector2(sz * 0.5, sz * 0.5).floor(), Vector2(sz, sz)), Color(color.lightened(0.3), 0.8 * k * _fade))
			if sparks > 0 and i % (4 - mini(sparks, 2)) == 0:
				var o := Vector2(((i * 7) % 5) - 2, ((i * 3) % 5) - 2)
				draw_rect(Rect2(p + o, Vector2.ONE), Color(color.lightened(0.6), k * _fade))

class FxText extends Node2D:
	var text := ""
	var color := Color.WHITE
	var big := 0           # heavy hit: 2 = popped (drawn a size step bigger), 1 = settled
	var small := false     # "miss", "block": a size smaller
	func _draw() -> void:
		if EntityView.names_in_ui:
			return          # PC layout: the HUD draws it at screen resolution
		var f := ThemeDB.fallback_font
		var sz := 7 + (4 if big == 2 else (2 if big == 1 else 0)) - (1 if small else 0)
		draw_string_outline(f, Vector2(-30, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 60, sz, 2, Color(0, 0, 0, 0.8))
		draw_string(f, Vector2(-30, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 60, sz, color)

class FxShot extends Node2D:
	var color := Color.WHITE
	func _draw() -> void:
		draw_rect(Rect2(-1, -1, 3, 3), color)

## Supreme heal: a 3-px column of soft light standing on the caster's tile, rising and
## thinning out (pixel rows, no smooth scaling).
class FxColumn extends Node2D:
	var color := Color.WHITE
	var t := 0.0:
		set(v):
			t = v
			queue_redraw()
	func _draw() -> void:
		var h := floorf(8.0 + 18.0 * minf(1.0, t * 2.0))
		var a := 1.0 - t
		draw_rect(Rect2(-2, -h, 5, h), Color(color, 0.18 * a))
		draw_rect(Rect2(-1, -h, 3, h), Color(color.lightened(0.4), 0.35 * a))
		draw_rect(Rect2(0, -h - 2, 1, h), Color(1, 1, 1, 0.5 * a))

class FxRing extends Node2D:
	var color := Color.WHITE
	var max_r := 16.0
	var t := 0.0:
		set(v):
			t = v
			queue_redraw()
	func _draw() -> void:
		var r := maxf(2.0, max_r * t)
		draw_circle(Vector2.ZERO, r, Color(color, 0.18 * (1.0 - t)))
		draw_arc(Vector2.ZERO, r, 0, TAU, 32, Color(color, 0.8 * (1.0 - t)), 1.0)


## House roof seen from above: ridge row, roof body, eave row (art "roof_<style>",
## "roof_<style>_ridge", "roof_<style>_eave"; coloured fallback without art). The side
## columns are shaded for volume.
class Roof extends Node2D:
	## Drawn relative to its node position, which sits on the facade's base line (y-sort).
	const FALLBACK := {"red": Color("8a3a2e"), "slate": Color("4a5570"), "thatch": Color("a07a3c")}
	var rect := Rect2i()
	var style := "red"
	var lift := 1
	var chimney := -1                   # map column of the chimney (over the house's fire); -1 = default spot
	static var _shades := {}            # "WxH" -> hip roof shading (ImageTexture)
	func _init() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	## Art review 2026-10-22, item 2 (mockup img/02_telhado_cumeeira.png): the roof read as a flat
	## striped carpet. This overlay gives it a hip shape in art pixels: the ridge in the upper third,
	## the north slope lit, the west hip a little and the east hip much darker (light from the top
	## left), the south slope darkening in 3 bands to the eave, and 1 px lines on the hips and ridge.
	## `k` scales the shading: thatch (a light, busy texture) needs more than slate or tile to
	## show its slopes (A10 review).
	static func _hip_shade(w: int, h: int, k := 1.0) -> Texture2D:
		var key := "%dx%d@%.2f" % [w, h, k]
		if _shades.has(key):
			return _shades[key]
		var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
		var yr := int(h * 0.45)                                  # ridge line, near the middle (seen from above)
		var a := mini(int(h * 0.42), int(w * 0.4))               # how far the hips reach in
		var line := Color(0.1, 0.06, 0.04, 0.85)               # solid hip and ridge lines
		var prev := 0
		for y in h:
			# the hip's x at this row: slants in to (a, yr), then back out to the eave corners
			var hx := float(a) * y / maxf(1.0, yr) if y <= yr else float(a) * (h - 1 - y) / maxf(1.0, h - 1 - yr)
			var hxi := int(round(hx))
			var l0 := mini(prev, hxi) if y > 0 else hxi          # the hip line, unbroken where it is steep
			var l1 := maxi(prev, hxi)
			prev = hxi
			for x in w:
				var c := Color(0, 0, 0, 0)
				if x < hxi:
					c = Color(1, 0.95, 0.8, 0.05)                # west hip, turned to the light
				elif x > w - 1 - hxi:
					c = Color(0, 0, 0, 0.32)                     # east hip, away from the light
				elif y < yr:
					c = Color(1, 0.95, 0.8, 0.1)                 # north slope, facing the light
				else:
					var band := int(3.0 * (y - yr) / maxf(1.0, h - yr))
					c = Color(0, 0, 0, 0.08 + 0.07 * band)       # south slope, darker to the eave
				if (x >= l0 and x <= l1) or (w - 1 - x >= l0 and w - 1 - x <= l1):
					c = line
				elif y == yr and x > hxi and x < w - 1 - hxi:
					c = line
				elif y == yr - 1 and x > hxi and x < w - 1 - hxi:
					c = Color(1, 0.95, 0.8, 0.22)                # the ridge catches the light
				if c != line:
					c.a = minf(1.0, c.a * k)
				img.set_pixel(x, y, c)
		var t := ImageTexture.create_from_image(img)
		_shades[key] = t
		return t
	func _draw() -> void:
		var ts := WorldView.TS
		var rows := rect.size.y + lift
		var top := -(rect.size.y + 1 + lift) * ts           # roof top relative to the base line
		for y in rows:
			var part := "_ridge" if y == 0 else ("_eave" if y == rows - 1 else "")
			var aid := "roof_%s%s" % [style, part]
			var has_art := AssetRegistry.has_final("tiles", aid)
			var tex := AssetRegistry.texture("tiles", aid) if has_art else null
			for x in rect.size.x:
				var p := Vector2(x * ts, top + y * ts)
				if tex:
					draw_texture(tex, p)
				else:
					var c: Color = FALLBACK.get(style, Color("8a3a2e"))
					if part == "_ridge": c = c.lightened(0.15)
					if part == "_eave": c = c.darkened(0.3)
					draw_rect(Rect2(p, Vector2(ts, ts)), c)
		# volume: a hip roof shaded in art pixels, eave shadow on the facade, dark outline
		var full := Rect2(Vector2(0, top), Vector2(rect.size.x * ts, rows * ts))
		draw_texture(_hip_shade(int(full.size.x), int(full.size.y), 1.8 if style == "thatch" else 1.0), full.position)
		draw_rect(Rect2(Vector2(0, full.end.y), Vector2(full.size.x, 3)), Color(0, 0, 0, 0.28))
		draw_rect(full, Color(0.08, 0.06, 0.08, 0.9), false, 1.0)


## Chapter I (docs/CHAPTER_1.md): the void inside the Great Portal's arch, drawn over the
## stone art in its local space. A swirl of indigo and violet turning around a bright core
## (frames made once and shared), the pillars' glyphs breathing, motes rising from the dais,
## and every few seconds an arrival flare: something comes through.
class GreatPortalFlow extends Node2D:
	const CX := 55.5                    # the void's centre in art pixels
	const CY := 58.0
	const RX := 27.0
	const RY := 36.0
	const FRAMES := 16
	const GLYPHS := [Vector2(19, 52), Vector2(19, 64), Vector2(19, 76), Vector2(91, 52), Vector2(91, 64), Vector2(91, 76)]
	static var _frames: Array = []
	var o := Vector2.ZERO               # the sprite's offset: art pixel -> local
	var t := 0.0
	var _motes: Array = []
	var _flare := -1.0
	var _next_flare := 3.0
	func _init(offset: Vector2) -> void:
		o = offset
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if _frames.is_empty():
			for f in FRAMES:
				_frames.append(_make_frame(f))
	static func _make_frame(f: int) -> Texture2D:
		var w := int(RX * 2) + 2
		var h := int(RY * 2) + 2
		var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		var ph := f * TAU / FRAMES
		var deep := Color("1b1530")
		var indigo := Color("3f3f74")
		var violet := Color("76428a")
		var cyan := Color("5fcde4")
		for y in h:
			for x in w:
				var dx := (x - RX) / RX
				var dy := (y - RY) / RY
				var r := sqrt(dx * dx + dy * dy)
				if r > 1.0:
					continue
				var a := atan2(dy, dx)
				var s := sin(3.0 * a + r * 9.0 - ph)
				var c := deep
				if s > 0.55:
					c = violet
				elif s > 0.1:
					c = indigo
				if r > 0.9:
					c = cyan if sin(a * 8.0 + ph * 2.0) > 0.0 else violet       # the glowing rim
				elif r < 0.16:
					c = Color(1, 0.96, 0.85)                                   # the core
				elif r < 0.28:
					c = cyan.lerp(Color.WHITE, 0.4)
				img.set_pixel(x, y, Color(c, 0.96))
		return ImageTexture.create_from_image(img)
	func _process(delta: float) -> void:
		t += delta
		_next_flare -= delta
		if _next_flare <= 0.0:
			_next_flare = randf_range(7.0, 11.0)
			_flare = 0.0
		if _flare >= 0.0:
			_flare += delta
			if _flare > 1.4:
				_flare = -1.0
		if _motes.size() < 14 and randf() < delta * 6.0:
			_motes.append([Vector2(randf_range(30, 82), randf_range(80, 86)), randf_range(8, 18), 0.0])
		var keep: Array = []
		for m in _motes:
			m[0].y -= m[1] * delta
			m[2] += delta
			if m[2] < 2.2:
				keep.append(m)
		_motes = keep
		queue_redraw()
	func _draw() -> void:
		var fi := int(t * 8.0) % FRAMES
		var tex: Texture2D = _frames[fi]
		draw_texture(tex, o + Vector2(CX - RX, CY - RY).round())
		# the glyphs on the pillars breathe
		var g := 0.45 + 0.35 * sin(t * 2.2)
		for p in GLYPHS:
			draw_rect(Rect2(o + p - Vector2(1, 1), Vector2(3, 3)), Color(0.37, 0.8, 0.9, 0.25 * g))
			draw_rect(Rect2(o + p, Vector2(1, 1)), Color(0.8, 1.0, 1.0, g))
		# motes drifting up from the dais
		for m in _motes:
			var a: float = sin(PI * clampf(m[2] / 2.2, 0.0, 1.0))
			draw_rect(Rect2((o + m[0]).round(), Vector2(1, 1)), Color(0.85, 0.95, 1.0, 0.8 * a))
		# an arrival: a white bloom from the core and a ring rolling out to the rim
		if _flare >= 0.0:
			var k := _flare / 1.4
			var c := o + Vector2(CX, CY)
			draw_circle(c, 3.0 + 22.0 * k, Color(1, 1, 0.92, 0.55 * (1.0 - k)))
			draw_arc(c, 6.0 + 26.0 * k, 0, TAU, 40, Color(0.75, 0.95, 1.0, 0.9 * (1.0 - k)), 1.0)

## The seam of light in the Greenwood (quest The First Threads): it flickers, breathes a pale
## glow and now and then sheds a spark.
class TearFlow extends Node2D:
	var o := Vector2.ZERO
	var t := 0.0
	var _sparks: Array = []
	func _init(offset: Vector2) -> void:
		o = offset
	func _process(delta: float) -> void:
		t += delta
		if randf() < delta * 2.5:
			_sparks.append([Vector2(randf_range(5, 11), randf_range(6, 26)), Vector2(randf_range(-8, 8), randf_range(-14, -4)), 0.0])
		var keep: Array = []
		for s in _sparks:
			s[0] += s[1] * delta
			s[2] += delta
			if s[2] < 0.9:
				keep.append(s)
		_sparks = keep
		queue_redraw()
	func _draw() -> void:
		var g := 0.5 + 0.5 * sin(t * 3.1) * sin(t * 1.7)
		for k in 3:
			draw_rect(Rect2(o + Vector2(5 - k, 4 + k * 2), Vector2(6 + k * 2, 24 - k * 4)), Color(1, 0.92, 0.6, 0.05 * g))
		if fmod(t, 0.45) < 0.08:
			draw_rect(Rect2(o + Vector2(7, 3), Vector2(2, 26)), Color(1, 1, 0.9, 0.35))     # a flicker along the seam
		for s in _sparks:
			draw_rect(Rect2((o + s[0]).round(), Vector2(1, 1)), Color(1, 0.9, 0.5, 1.0 - s[2] / 0.9))

## The sanctuary's floor (Chapter I): a rune circle round the Herald, a gold dotted ring with
## eight glyphs turning slowly and a pale inner ring that breathes. Under every creature.
class SanctuaryCircle extends Node2D:
	var t := 0.0
	func _process(delta: float) -> void:
		t += delta
		queue_redraw()
	func _draw() -> void:
		var rx := 26.0
		var ry := 12.0
		var b := 0.6 + 0.4 * sin(t * 1.5)
		for i in 72:
			var a := i * TAU / 72.0
			if i % 3 == 2:
				continue
			draw_rect(Rect2(Vector2(cos(a) * rx, sin(a) * ry).round(), Vector2(1, 1)), Color(0.98, 0.82, 0.38, 0.75))
		for i in 48:
			var a2 := i * TAU / 48.0
			draw_rect(Rect2(Vector2(cos(a2) * rx * 0.62, sin(a2) * ry * 0.62).round(), Vector2(1, 1)), Color(0.6, 0.9, 1.0, 0.35 * b))
		for k in 8:
			var a3 := k * TAU / 8.0 + t * 0.15
			var p := Vector2(cos(a3) * rx * 0.82, sin(a3) * ry * 0.82).round()
			draw_rect(Rect2(p - Vector2(1, 0), Vector2(3, 1)), Color(1, 0.9, 0.55, 0.8))
			draw_rect(Rect2(p - Vector2(0, 1), Vector2(1, 3)), Color(1, 0.9, 0.55, 0.8))

