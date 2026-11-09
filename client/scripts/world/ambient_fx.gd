class_name AmbientFx
extends Node2D
## Subtle scenery life (docs/ANIMATION.md), all pixel-snapped and drawn only around the
## camera. Two instances per map:
##   floor (under creatures): grass tufts swaying in wind gusts, water shimmer lines.
##   air (over the world):    chimney smoke on house roofs, torch embers, falling leaves
##                            near trees, fireflies near reeds/mushrooms (and at night).
##   critters (D-132, after pixelfx's critters): butterflies over the grass, birds crossing the
##   sky of open land, bats fluttering in caves (air); fish shadows gliding in the water (floor).
##   weather (D-133): ash drifting over the volcano (an ember now and then), snow on the northern
##   mountains, a fine rain over the open swamp; open land only, around the camera.
## Particles live in small fixed-size pools; nothing is spawned off screen.
## Nothing here moves a character or an object (no floating/bob: user rule).

const TS := 16
const VIEW := Vector2i(22, 13)          # half the visible area in tiles (+ margin)
const GRASS := ["grass", "grass_dark", "garden_grass", "marsh_grass"]
const WATER := ["water", "sewer_water", "swamp_water", "shallows", "toxic_pool"]
const TREES := ["tree_oak_1", "tree_oak_2", "tree_oak_3", "tree_pine", "tree_autumn", "palm", "twisted_tree", "twisted_tree_2"]
const FIREFLY_DECOR := ["reeds", "mushrooms", "fungus_cluster", "stilt_lamp"]
const MAX_PUFFS := 18
const MAX_EMBERS := 12
const MAX_LEAVES := 6
const MAX_FLIES := 8
# Art Pass 3.1 (D-090): spores over glowing fungus, motes over blighted ground, drips from the
# wet walls of caves and drowned halls. Small budgets of their own, 1 px each.
const MAX_SPORES := 8
const MAX_DRIPS := 5
const SPORE_DECOR := ["fungus_cluster", "mushrooms"]
const DRIP_WALLS := ["cave_wall", "peat_wall", "ruin_wall", "sanctum_wall", "dungeon_wall"]
const C_SPORE := Color("5fcde4")
const C_SPORE_HI := Color("cbdbfc")
const C_MOTE := Color("d77bba")
const C_DRIP := Color("9badb7")
const C_DRIP_HI := Color("cbdbfc")
# DawnBringer tones
const C_OUTLINE := Color("1d1d1c")
const C_STONE := Color("595652")
const C_STONE_HI := Color("989b9a")
const C_STONE_MID := Color("696a6a")
const C_SMOKE := Color("c3c4c6")
const C_SMOKE_HI := Color("ffffff")
const C_EMBER := Color("fbf236")
const C_EMBER_LO := Color("df7126")
const C_FLY := Color("99e550")
const C_FLY_HI := Color("fbf236")
const LEAF_COLS := [Color("6abe30"), Color("8f974a"), Color("df7126"), Color("d9a066")]
# weather per region (D-133): the maps under an open sky that have one
const WEATHER := {"ashfall_peaks": "ash", "frostfen_reach": "snow", "wyrm_spine": "snow", "split_ridge": "snow",
	"mirefen_verge": "rain", "rootwood_hollow": "rain", "blighted_ruins": "rain"}
const MAX_WEATHER := {"ash": 40, "snow": 46, "rain": 60}
const C_ASH := Color("323c39")          # dark flakes: the ash ground is pale
const C_ASH_LO := Color("595652")
const C_SNOW := Color("ffffff")
const C_SNOW_LO := Color("cbdbfc")
const C_RAIN := Color(0.72, 0.8, 1.0, 0.75)
# critters (D-132)
const MAX_BUTTERFLIES := 4
const MAX_BIRDS := 2
const MAX_BATS := 3
const MAX_FISH := 4
const WING_COLS := [Color("fbf236"), Color("d77bba"), Color("ffffff"), Color("df7126"), Color("639bff")]
const C_BIRD := Color("222034")
const C_BAT := Color("847e87")          # mauve wings: a bat must read on a dark cave floor
const C_BAT_HI := Color("cbdbfc")
const C_FISH := Color(0.08, 0.1, 0.16, 0.32)

var world: WorldView
var air := false
var night := false                      # hook for a future day/night cycle: fireflies by the trees too
var tufts := {}                         # Vector2i -> [x_px, y_px, stem Color, tip Color]
var water := {}                         # Vector2i -> dash x offset (px) in the cell
var trees: Array = []                   # Vector2 canopy centres (world px)
var fly_spots: Array = []               # Vector2 (world px)
var chimneys: Array = []                # [Vector2 chimney top (world px), Roof node]
var puffs: Array = []                   # [pos, age, life]
var embers: Array = []                  # [pos, age, life]
var leaves: Array = []                  # [pos, age, fall_y, color]
var flies: Array = []                   # [home, pos, age, life]
var spore_spots: Array = []             # [Vector2 (world px), Color]
var drip_spots: Array = []              # [Vector2 wall foot (world px), floor y]
var spores: Array = []                  # [pos, age, life, color]
var drips: Array = []                   # [pos, age, floor_y]
var lava_spots: Array = []              # Vector2 (world px): lava cells that throw embers (D-121)
var _acc_spore := 0.0
var _acc_drip := 0.0
var _t := 0.0
var _step := -1
var _acc_puff := 0.0
var _acc_ember := 0.0
var _acc_lava := 0.0
var _acc_leaf := 0.0
var _acc_fly := 0.0
var meadow: Array = []                  # Vector2: grass cells where butterflies may come (air)
var roost: Array = []                   # Vector2: cave wall feet where bats hang about (air)
var pools: Array = []                   # Vector2: water cells with a fish (floor)
var butterflies: Array = []             # [home, age, life, colour]
var birds: Array = []                   # [start, velocity, age, life]
var bats: Array = []                    # [home, age, life]
var weather: Array = []                # [pos, age, life, speed, phase]: the region's weather (D-133)
var weather_kind := ""
var _acc_critter := 0.0
var _acc_bird := 0.0

func setup(p_world: WorldView, is_air: bool) -> void:
	world = p_world
	air = is_air
	z_as_relative = true

## Rebuilds the per-map spots (called on every map load).
func scan() -> void:
	tufts.clear()
	water.clear()
	trees.clear()
	fly_spots.clear()
	chimneys.clear()
	puffs.clear()
	embers.clear()
	leaves.clear()
	flies.clear()
	spore_spots.clear()
	drip_spots.clear()
	lava_spots.clear()
	spores.clear()
	drips.clear()
	meadow.clear()
	roost.clear()
	pools.clear()
	butterflies.clear()
	birds.clear()
	bats.clear()
	weather.clear()
	var md := world.map_def
	weather_kind = str(WEATHER.get(md.id, "")) if md != null and air else ""
	if md == null:
		return
	var data := GameData.get_instance()
	var tone := {}
	for y in md.height:
		var row: String = md.rows[y]
		for x in md.width:
			var raw := data.tile_for_symbol(row[x])
			var t := WorldView._look(raw)
			var h := WorldView._cell_hash(x, y)
			if not air:
				if t.id in GRASS and raw.decor.is_empty() and h % 5 == 0:
					if not tone.has(t.id):
						tone[t.id] = _tones(t)
					var c: Array = tone[t.id]
					tufts[Vector2i(x, y)] = [2 + (h >> 3) % 11, 5 + (h >> 7) % 8, c[0], c[1]]
				elif t.id in WATER and h % 3 == 0:
					water[Vector2i(x, y)] = Vector2(1 + (h >> 4) % 9, 3 + (h >> 9) % 10)
				if t.id in ["water", "shallows", "swamp_water"] and h % 11 == 0 and pools.size() < 400:
					pools.append(Vector2(x * TS + 8, y * TS + 8))
			else:
				for d in raw.decor:
					if str(d) in TREES:
						trees.append(Vector2(x * TS + TS / 2, y * TS - 12))
						break
				var dec := "" if raw.decor.is_empty() else str(raw.decor[0])
				if t.id in GRASS and raw.decor.is_empty() and h % 13 == 0 and meadow.size() < 600:
					meadow.append(Vector2(x * TS + 8, y * TS + 6))
				if raw.autoface and h % 9 == 0 and y + 1 < md.height and roost.size() < 400:
					if data.tile_for_symbol(str(md.rows[y + 1])[x]).walkable:
						roost.append(Vector2(x * TS + 8, (y + 1) * TS - 6))
				if dec in FIREFLY_DECOR or t.id == "swamp_water":
					if h % 2 == 0:
						fly_spots.append(Vector2(x * TS + TS / 2, y * TS + 4))
				if dec in SPORE_DECOR and h % 2 == 0:
					spore_spots.append([Vector2(x * TS + TS / 2, y * TS + 2), C_SPORE])
				elif raw.id == "blight_ground" and h % 9 == 0:
					spore_spots.append([Vector2(x * TS + TS / 2, y * TS + 10), C_MOTE])
				elif raw.id == "lava" and h % 2 == 0:
					lava_spots.append(Vector2(x * TS + 2 + (h >> 4) % 12, y * TS + 4 + (h >> 8) % 8))
				elif raw.id in DRIP_WALLS and h % 6 == 0 and y + 1 < md.height:
					var below := data.tile_for_symbol(str(md.rows[y + 1])[x])
					if below.walkable:
						drip_spots.append([Vector2(x * TS + 3 + (h >> 4) % 10, (y + 1) * TS - 2), float((y + 1) * TS + 5 + (h >> 6) % 6)])
	if air:
		for rn in world._roofs:
			if rn.style == "slate":
				continue                 # temples and halls have no hearth
			var r: Rect2i = rn.rect
			# over the house's hearth or forge (the map's "chimney" column), else 70 % along the roof
			var cx: int = rn.chimney * TS + TS / 2 if rn.chimney >= 0 else r.position.x * TS + int(r.size.x * TS * 0.7)
			var top_y: int = (r.end.y + 1) * TS - (r.size.y + 1 + rn.lift) * TS
			chimneys.append([Vector2(cx, top_y + 3), rn])

## Stem and tip colours for grass tufts, taken from the tile's own art (mid and light).
static func _tones(t: Defs.TileDefinition) -> Array:
	var img := AssetRegistry.texture("tiles", WorldView._art_id(t)).get_image()
	if img == null:
		return [Color("4b692f"), Color("6abe30")]
	if img.is_compressed():
		img.decompress()
	var cols: Array = []
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.9:
				cols.append(c)
	cols.sort_custom(func(a, b): return a.get_luminance() < b.get_luminance())
	if cols.is_empty():
		return [Color("4b692f"), Color("6abe30")]
	return [cols[int(cols.size() * 0.35)], cols[int(cols.size() * 0.97)]]

func _cam_tile() -> Vector2i:
	var c: Vector2 = world.camera.position
	return Vector2i(floori(c.x / TS), floori(c.y / TS))

func _near(p: Vector2, ct: Vector2i) -> bool:
	return absf(p.x / TS - ct.x) <= VIEW.x and absf(p.y / TS - ct.y) <= VIEW.y

func _process(delta: float) -> void:
	if world == null or world.map_def == null:
		return
	_t += delta
	if not air:
		var st := int(_t * 8.0)
		if st != _step or not pools.is_empty():      # fish glide every frame (D-132); grass steps at 8 Hz
			_step = st
			queue_redraw()
		return
	var ct := _cam_tile()
	_spawn(delta, ct)
	_spawn_critters(delta, ct)
	_weather(delta)
	_age(delta)
	queue_redraw()

func _spawn(delta: float, ct: Vector2i) -> void:
	_acc_puff += delta
	if _acc_puff > 0.45:
		_acc_puff = 0.0
		for ch in chimneys:
			if puffs.size() < MAX_PUFFS and _near(ch[0], ct) and (ch[1] as Node2D).modulate.a > 0.5:
				puffs.append([ch[0] + Vector2(randi_range(0, 1), 0), 0.0, randf_range(1.6, 2.4)])
	_acc_ember += delta
	if _acc_ember > 0.3:
		_acc_ember = 0.0
		for tr in world._torches:
			var l: PointLight2D = tr[1]
			if world.torch_embers and l.enabled and embers.size() < MAX_EMBERS and randf() < 0.35:
				embers.append([l.position + Vector2(randi_range(-1, 1), -3), 0.0, randf_range(0.5, 0.9)])
		for dl in world._decor_lights:                   # braziers and campfires too (Art Pass 3.1)
			var fl: PointLight2D = dl[0]
			if bool(dl[3]) and fl.enabled and embers.size() < MAX_EMBERS and randf() < 0.3:
				embers.append([fl.position + Vector2(randi_range(-2, 2), -4), 0.0, randf_range(0.5, 0.9)])
			if bool(dl[3]) and fl.enabled and air and puffs.size() < MAX_PUFFS and randf() < 0.12:
				puffs.append([fl.position + Vector2(randi_range(-1, 1), -9), 0.0, randf_range(1.2, 1.8)])   # a thin smoke
	# D-121: lava throws embers now and then (their own budget, so the torches keep theirs)
	_acc_lava += delta
	if _acc_lava > 0.2 and not lava_spots.is_empty() and embers.size() < MAX_EMBERS + 10:
		_acc_lava = 0.0
		for i in 2:
			var ls: Vector2 = lava_spots[randi() % lava_spots.size()]
			if _near(ls, ct) and randf() < 0.25:
				embers.append([ls, 0.0, randf_range(0.6, 1.1)])
	_acc_spore += delta
	if _acc_spore > 0.4:
		_acc_spore = 0.0
		if spores.size() < MAX_SPORES and not spore_spots.is_empty():
			var ss: Array = spore_spots[randi() % spore_spots.size()]
			if _near(ss[0], ct) and randf() < 0.6:
				spores.append([(ss[0] as Vector2) + Vector2(randi_range(-5, 5), randi_range(-3, 1)), 0.0, randf_range(2.2, 3.4), ss[1]])
	var wet: bool = world.map_def.area_type in WorldView.DARK_AREAS
	_acc_drip += delta
	if _acc_drip > 0.35 and wet:
		_acc_drip = 0.0
		if drips.size() < MAX_DRIPS and not drip_spots.is_empty():
			var ds: Array = drip_spots[randi() % drip_spots.size()]
			if _near(ds[0], ct) and randf() < 0.5:
				drips.append([ds[0], 0.0, float(ds[1])])
	var dark: bool = world.map_def.area_type in WorldView.DARK_AREAS
	_acc_leaf += delta
	if _acc_leaf > 0.7 and not dark:
		_acc_leaf = 0.0
		if leaves.size() < MAX_LEAVES and not trees.is_empty():
			var tp: Vector2 = trees[randi() % trees.size()]
			if _near(tp, ct) and randf() < 0.5:
				leaves.append([tp + Vector2(randi_range(-7, 7), randi_range(-4, 4)), 0.0,
					tp.y + randi_range(20, 26), LEAF_COLS[randi() % LEAF_COLS.size()]])
	_acc_fly += delta
	if _acc_fly > 0.5:
		_acc_fly = 0.0
		var spots: Array = fly_spots
		if night or dark:
			spots = fly_spots + trees
		if flies.size() < MAX_FLIES and not spots.is_empty():
			var sp: Vector2 = spots[randi() % spots.size()]
			if _near(sp, ct):
				var home := sp + Vector2(randi_range(-6, 6), randi_range(-10, -2))
				flies.append([home, home, 0.0, randf_range(2.5, 4.0)])

## The region's weather (D-133): flakes, ash or drops enter at the top of the view and leave at
## its bottom; a fixed budget, so a crowded screen costs the same as an empty one.
func _weather(delta: float) -> void:
	if weather_kind == "":
		return
	var c: Vector2 = world.camera.position
	var half := Vector2(VIEW.x * TS, VIEW.y * TS)
	var cap: int = MAX_WEATHER[weather_kind]
	var spawn_n := 3 if weather_kind == "rain" else 1
	for i in spawn_n:
		if weather.size() < cap:
			var top := c + Vector2(randf_range(-half.x, half.x), -half.y + randf_range(-8, 30))
			var speed := randf_range(150, 190) if weather_kind == "rain" else (randf_range(14, 24) if weather_kind == "snow" else randf_range(9, 16))
			weather.append([top, 0.0, half.y * 2.0 / speed, speed, randf() * TAU])
	var keep: Array = []
	for w in weather:
		w[1] += delta
		if w[1] < w[2]:
			keep.append(w)
	weather = keep

## Critters (D-132): butterflies over open grass by day, birds now and then across open land,
## bats about the walls of caves. Few at a time, only near the camera.
func _spawn_critters(delta: float, ct: Vector2i) -> void:
	var at: String = world.map_def.area_type
	var dark: bool = at in WorldView.DARK_AREAS
	_acc_critter += delta
	if _acc_critter > 1.2:
		_acc_critter = 0.0
		if not dark and butterflies.size() < MAX_BUTTERFLIES and not meadow.is_empty():
			var m: Vector2 = meadow[randi() % meadow.size()]
			if _near(m, ct):
				butterflies.append([m, 0.0, randf_range(6.0, 10.0), WING_COLS[randi() % WING_COLS.size()]])
		if at == "cave" and bats.size() < MAX_BATS and not roost.is_empty():
			var r: Vector2 = roost[randi() % roost.size()]
			if _near(r, ct) and randf() < 0.5:
				bats.append([r, 0.0, randf_range(3.0, 5.0)])
	_acc_bird += delta
	if _acc_bird > 9.0 and at in ["hunt", "town"]:
		_acc_bird = 0.0
		if birds.size() < MAX_BIRDS and randf() < 0.6:
			var c: Vector2 = world.camera.position
			var side := -1.0 if randf() < 0.5 else 1.0
			var start := c + Vector2(-side * VIEW.x * TS, randf_range(-VIEW.y, 0) * TS)
			birds.append([start, Vector2(side * randf_range(38, 52), randf_range(-6, 6)), 0.0, VIEW.x * 2.0 * TS / 45.0])

func _age(delta: float) -> void:
	for arr in [butterflies, bats]:
		var k: Array = []
		for c in arr:
			c[1] += delta
			if c[1] < c[2]:
				k.append(c)
		arr.assign(k)
	var kb: Array = []
	for b in birds:
		b[2] += delta
		if b[2] < b[3]:
			kb.append(b)
	birds = kb
	var keep: Array = []
	for p in puffs:
		p[1] += delta
		if p[1] < p[2]:
			keep.append(p)
	puffs = keep
	keep = []
	for e in embers:
		e[1] += delta
		if e[1] < e[2]:
			keep.append(e)
	embers = keep
	keep = []
	for lf in leaves:
		lf[1] += delta
		if lf[1] < 5.0:
			keep.append(lf)
	leaves = keep
	keep = []
	for f in flies:
		f[2] += delta
		if f[2] < f[3]:
			keep.append(f)
	flies = keep
	keep = []
	for s in spores:
		s[1] += delta
		if s[1] < s[2]:
			keep.append(s)
	spores = keep
	keep = []
	for d in drips:
		d[1] += delta
		if d[1] < 1.1:
			keep.append(d)
	drips = keep

func _draw() -> void:
	if world == null or world.map_def == null:
		return
	if air:
		_draw_air()
		return
	var ct := _cam_tile()
	# grass: a 2-px blade per tuft; the tip leans one pixel as a gust rolls across the map
	for y in range(ct.y - VIEW.y, ct.y + VIEW.y + 1):
		for x in range(ct.x - VIEW.x, ct.x + VIEW.x + 1):
			var k := Vector2i(x, y)
			if tufts.has(k):
				var tf: Array = tufts[k]
				var p := Vector2(x * TS + int(tf[0]), y * TS + int(tf[1]))
				var gust := sin(_step * 0.35 - x * 0.45 - y * 0.2)
				var lean := 1 if gust > 0.45 else 0
				draw_rect(Rect2(p, Vector2(1, 2)), tf[2])
				draw_rect(Rect2(p + Vector2(2, 1), Vector2(1, 1)), tf[2])
				draw_rect(Rect2(p + Vector2(lean, -1), Vector2(1, 1)), tf[3])
				draw_rect(Rect2(p + Vector2(2 + lean, 0), Vector2(1, 1)), tf[3])
			elif water.has(k):
				# water shimmer: a short pale line sliding a pixel back and forth
				var w: Vector2 = water[k]
				var ph := (_step + x * 3 + y * 5) % 8
				var dx: int = [0, 1, 2, 2, 2, 1, 0, 0][ph]
				var a := 0.28 if ph in [2, 3, 4] else 0.16
				draw_rect(Rect2(Vector2(x * TS, y * TS) + w + Vector2(dx, 0), Vector2(3, 1)), Color(1, 1, 1, a))
	# fish (D-132): a dark shadow gliding round its pool cell, its tail flicking
	var n := 0
	for fp in pools:
		if n >= MAX_FISH * 3 or not _near(fp, ct):
			continue
		n += 1
		var ph: float = _t * 0.6 + fp.x * 0.13 + fp.y * 0.07
		var q: Vector2 = (fp + Vector2(roundf(cos(ph) * 5.0), roundf(sin(ph * 1.3) * 3.0))).floor()
		var tail := -1.0 if sin(ph) <= 0.0 else 3.0
		draw_rect(Rect2(q, Vector2(3, 1)), C_FISH)
		draw_rect(Rect2(q + Vector2(1, -1), Vector2(1, 1)), C_FISH)
		draw_rect(Rect2(q + Vector2(tail, float(int(_t * 6.0) % 2) - 1.0), Vector2(1, 1)), C_FISH)

func _draw_air() -> void:
	for ch in chimneys:
		var rn: Node2D = ch[1]
		if rn.modulate.a <= 0.5:
			continue
		# a small stone chimney on the ridge: outline, lit left column, dark right, pale cap
		var top: Vector2 = ch[0]
		var a := rn.modulate.a
		draw_rect(Rect2(top + Vector2(-3, -1), Vector2(7, 9)), Color(C_OUTLINE, a))
		draw_rect(Rect2(top + Vector2(-2, 0), Vector2(5, 7)), Color(C_STONE_MID, a))
		draw_rect(Rect2(top + Vector2(-2, 0), Vector2(1, 7)), Color(C_STONE_HI, a))
		draw_rect(Rect2(top + Vector2(2, 0), Vector2(1, 7)), Color(C_STONE, a))
		draw_rect(Rect2(top + Vector2(-2, 0), Vector2(5, 1)), Color(C_STONE_HI, a))
		draw_rect(Rect2(top + Vector2(-2, 3), Vector2(5, 1)), Color(C_STONE, a))
	for p in puffs:
		# smoke rises a pixel at a time, leans with the wind, grows and thins out
		var u: float = p[1] / p[2]
		var pos: Vector2 = (p[0] as Vector2) + Vector2(floorf(u * 5.0), -floorf(p[1] * 9.0) - 2)
		var sz := 2.0 if u < 0.45 else 3.0
		draw_rect(Rect2(pos, Vector2(sz, sz)), Color(C_SMOKE, 0.8 * (1.0 - u)))
		if u < 0.3:                  # a fresh puff has a pale core so it reads over grey stone
			draw_rect(Rect2(pos, Vector2.ONE), Color(C_SMOKE_HI, 0.7 * (1.0 - u)))
	for e in embers:
		var u2: float = e[1] / e[2]
		var ep: Vector2 = (e[0] as Vector2) + Vector2(roundf(sin(e[1] * 9.0)), -floorf(e[1] * 14.0))
		draw_rect(Rect2(ep, Vector2.ONE), Color(C_EMBER if u2 < 0.5 else C_EMBER_LO, 1.0 - u2 * 0.7))
	for lf in leaves:
		# a leaf zig-zags down from the canopy, lies on the ground a moment and fades
		var age: float = lf[1]
		var start: Vector2 = lf[0]
		var y := minf(start.y + floorf(age * 7.0), float(lf[2]))
		var x := start.x + (1.0 if int(age * 3.0) % 2 == 0 else 0.0) + floorf(age * 2.0)
		var fa := 1.0 if age < 4.0 else 5.0 - age
		draw_rect(Rect2(Vector2(x, y), Vector2(2, 1)), Color(lf[3], fa))
	for s in spores:
		# a spore (or a blight mote) drifts up in pixel steps, sways and fades
		var su: float = s[1] / s[2]
		var sp: Vector2 = (s[0] as Vector2) + Vector2(roundf(sin(s[1] * 2.3 + s[0].x) * 2.0), -floorf(s[1] * 5.0))
		var sa := (1.0 - su) * (0.9 if su > 0.1 else su * 9.0)
		draw_rect(Rect2(sp, Vector2.ONE), Color(s[3], sa))
		if su < 0.35 and s[3] == C_SPORE:
			draw_rect(Rect2(sp + Vector2(0, -1), Vector2.ONE), Color(C_SPORE_HI, sa * 0.6))
	for d in drips:
		# a drop gathers at the wall's foot, falls a few pixels and splashes
		var dt: float = d[1]
		var top: Vector2 = d[0]
		if dt < 0.45:
			draw_rect(Rect2(top, Vector2.ONE), Color(C_DRIP_HI, dt / 0.45))
		elif dt < 0.7:
			var fy := minf(top.y + floorf((dt - 0.45) * 60.0), float(d[2]))
			draw_rect(Rect2(Vector2(top.x, fy), Vector2(1, 2)), Color(C_DRIP, 0.9))
		else:
			var sa2 := 1.0 - (dt - 0.7) / 0.4
			draw_rect(Rect2(Vector2(top.x - 1, d[2]), Vector2(1, 1)), Color(C_DRIP_HI, sa2))
			draw_rect(Rect2(Vector2(top.x + 1, d[2]), Vector2(1, 1)), Color(C_DRIP_HI, sa2))
	for w in weather:
		var age: float = w[1]
		var sp: float = w[3]
		var fade := minf(1.0, minf(age * 3.0, (float(w[2]) - age) * 3.0))
		match weather_kind:
			"snow":
				# a flake falls slowly, swaying a pixel or two
				var q: Vector2 = ((w[0] as Vector2) + Vector2(roundf(sin(age * 1.7 + w[4]) * 2.0) + age * 4.0, age * sp)).floor()
				var big := int(w[4] * 10.0) % 4 == 0                  # one flake in four is a 2-px one, nearer
				draw_rect(Rect2(q, Vector2(2, 2) if big else Vector2.ONE), Color(C_SNOW if int(w[4] * 10.0) % 3 else C_SNOW_LO, 0.9 * fade))
			"ash":
				# ash drifts down and across; one flake in twelve is still an ember
				var q2: Vector2 = ((w[0] as Vector2) + Vector2(age * 7.0 + roundf(sin(age + w[4]) * 1.5), age * sp)).floor()
				var ember := int(w[4] * 100.0) % 12 == 0
				draw_rect(Rect2(q2, Vector2(2, 1) if int(w[4] * 10.0) % 3 == 0 else Vector2.ONE), Color(C_EMBER_LO if ember else (C_ASH if int(w[4] * 10.0) % 2 else C_ASH_LO), 0.85 * fade))
			"rain":
				# a drop is a short slanted streak, fast
				var q3: Vector2 = ((w[0] as Vector2) + Vector2(age * sp * 0.25, age * sp)).floor()
				draw_rect(Rect2(q3, Vector2(1, 4)), Color(C_RAIN, C_RAIN.a * fade))
	for b in butterflies:
		# a butterfly flutters about its patch of grass, wings open and closed in turn
		var bu: float = b[1]
		var bp: Vector2 = ((b[0] as Vector2) + Vector2(roundf(sin(bu * 0.9 + b[0].x) * 9.0), roundf(cos(bu * 1.4) * 4.0) - 4.0 - roundf(absf(sin(bu * 3.0)) * 2.0))).floor()
		var ba := minf(1.0, minf(bu, float(b[2]) - bu))
		var wy := 0.0 if int(bu * 8.0) % 2 == 0 else -1.0
		draw_rect(Rect2(bp + Vector2(-2, wy), Vector2(2, 2 + wy)), Color(b[3], ba))      # 2-px wings, folding up
		draw_rect(Rect2(bp + Vector2(1, wy), Vector2(2, 2 + wy)), Color(b[3], ba))
		draw_rect(Rect2(bp, Vector2(1, 1)), Color(C_OUTLINE, ba))
	for bd in birds:
		# a bird crosses the sky: a dark V whose wings beat
		var bdp: Vector2 = ((bd[0] as Vector2) + (bd[1] as Vector2) * float(bd[2])).floor()
		var wing := -1.0 if int(bd[2] * 6.0) % 2 == 0 else 0.0
		draw_rect(Rect2(bdp, Vector2(1, 1)), C_BIRD)
		draw_rect(Rect2(bdp + Vector2(-2, wing), Vector2(2, 1)), C_BIRD)
		draw_rect(Rect2(bdp + Vector2(1, wing), Vector2(2, 1)), C_BIRD)
	for bt in bats:
		# a bat flutters off the wall in jerky pixel hops and back
		var tu: float = bt[1]
		var tp: Vector2 = ((bt[0] as Vector2) + Vector2(roundf(sin(tu * 4.1 + bt[0].x) * 7.0), roundf(sin(tu * 6.3) * 4.0) - 6.0)).floor()
		var flap := -1.0 if int(tu * 10.0) % 2 == 0 else 1.0
		draw_rect(Rect2(tp + Vector2(-1, -1), Vector2(3, 3)), C_OUTLINE)
		draw_rect(Rect2(tp, Vector2(1, 2)), C_BAT)
		draw_rect(Rect2(tp + Vector2(-3, flap), Vector2(3, 1)), C_BAT)
		draw_rect(Rect2(tp + Vector2(1, flap), Vector2(3, 1)), C_BAT)
		draw_rect(Rect2(tp, Vector2(1, 1)), C_BAT_HI)
	for f in flies:
		# fireflies wander in pixel steps around their spot and blink
		var fu: float = f[2]
		var q := (f[0] as Vector2) + Vector2(roundf(sin(fu * 1.3 + f[0].x) * 4.0), roundf(cos(fu * 0.9 + f[0].y) * 2.0))
		var on := sin(fu * 5.0 + f[0].x) > -0.2
		if on:
			draw_rect(Rect2(q, Vector2.ONE), Color(C_FLY_HI, 0.95))
			draw_rect(Rect2(q + Vector2(-1, 0), Vector2(3, 1)), Color(C_FLY, 0.3))
