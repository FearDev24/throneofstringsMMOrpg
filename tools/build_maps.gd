extends SceneTree
## Dev tool: (re)generates resources/maps/*.json from simple drawing commands.
## The generated JSON (ASCII rows + metadata) is the source of truth used by the game;
## you can hand-edit it afterwards, or edit this script and regenerate.
##
##   godot --headless --path . --script res://tools/build_maps.gd

class Canvas:
	var w: int
	var h: int
	var g: Array = []
	var rng := RandomNumberGenerator.new()

	func _init(width: int, height: int, fill_ch: String, seed_value: int) -> void:
		w = width; h = height
		rng.seed = seed_value
		for y in h:
			var row: Array = []
			row.resize(w)
			row.fill(fill_ch)
			g.append(row)

	func put(x: int, y: int, ch: String) -> void:
		if x >= 0 and y >= 0 and x < w and y < h:
			g[y][x] = ch

	func get_ch(x: int, y: int) -> String:
		if x >= 0 and y >= 0 and x < w and y < h:
			return g[y][x]
		return ""

	func rect(x: int, y: int, rw: int, rh: int, ch: String) -> void:
		for yy in range(y, y + rh):
			for xx in range(x, x + rw):
				put(xx, yy, ch)

	func frame(x: int, y: int, rw: int, rh: int, ch: String, thickness := 1) -> void:
		for t in thickness:
			for xx in range(x + t, x + rw - t):
				put(xx, y + t, ch); put(xx, y + rh - 1 - t, ch)
			for yy in range(y + t, y + rh - t):
				put(x + t, yy, ch); put(x + rw - 1 - t, yy, ch)

	func circle(cx: int, cy: int, r: int, ch: String) -> void:
		for yy in range(cy - r, cy + r + 1):
			for xx in range(cx - r, cx + r + 1):
				if (xx - cx) * (xx - cx) + (yy - cy) * (yy - cy) <= r * r:
					put(xx, yy, ch)

	func scatter(ch: String, chance: float, x: int, y: int, rw: int, rh: int, only_on := "") -> void:
		for yy in range(y, y + rh):
			for xx in range(x, x + rw):
				if (only_on == "" or only_on.contains(get_ch(xx, yy))) and rng.randf() < chance:
					put(xx, yy, ch)

	## L-shaped corridor: horizontal first, then vertical.
	func path(a: Vector2i, b: Vector2i, ch: String, width := 1) -> void:
		var x0 := mini(a.x, b.x)
		var x1 := maxi(a.x, b.x)
		for xx in range(x0, x1 + 1):
			for t in width: put(xx, a.y + t, ch)
		var y0 := mini(a.y, b.y)
		var y1 := maxi(a.y, b.y)
		for yy in range(y0, y1 + 1):
			for t in width: put(b.x + t, yy, ch)

	func rows() -> Array:
		var out: Array = []
		for row in g:
			out.append("".join(PackedStringArray(row)))
		return out

func _initialize() -> void:
	var maps := [_town(), _greenwood(), _bramble(), _cave(), _dungeon(), _lair()]
	DirAccess.make_dir_recursive_absolute("res://resources/maps")
	for m in maps:
		var path := "res://resources/maps/%s.json" % m["id"]
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(JSON.stringify(m, "  ", false))
		f.close()
		print("wrote ", path, " (", m["width"], "x", m["height"], ")")
	quit(0)

func _pack(id: String, name: String, area: String, c: Canvas, spawn_point: Vector2i, extra: Dictionary) -> Dictionary:
	var d := {
		"id": id, "name": name, "area_type": area,
		"width": c.w, "height": c.h,
		"spawn_point": [spawn_point.x, spawn_point.y],
		"npcs": extra.get("npcs", []),
		"objects": extra.get("objects", []),
		"teleports": extra.get("teleports", []),
		"spawns": extra.get("spawns", []),
		"rows": c.rows(),
	}
	return d

func _tp(pos: Vector2i, to_map: String, to_pos: Vector2i) -> Dictionary:
	return {"pos": [pos.x, pos.y], "to_map": to_map, "to_pos": [to_pos.x, to_pos.y]}

func _spawn(id: String, monster: String, c: Vector2i, radius: int, count: int, respawn: int) -> Dictionary:
	return {"id": id, "monster": monster, "center": [c.x, c.y], "radius": radius, "count": count, "respawn_seconds": respawn}

# ---------------------------------------------------------------------------- town
func _town() -> Dictionary:
	var c := Canvas.new(64, 44, ".", 1001)
	c.scatter(",", 0.15, 0, 0, 64, 44)
	c.scatter("f", 0.03, 0, 0, 64, 44)
	c.frame(0, 0, 64, 44, "T", 2)
	c.frame(8, 6, 48, 32, "#")
	c.rect(9, 7, 46, 30, "_")
	# east gate + road
	c.rect(55, 20, 1, 3, "_")
	c.rect(56, 20, 6, 3, ":")
	c.put(61, 21, ">")
	# south gate + road
	c.rect(30, 37, 3, 1, "_")
	c.rect(30, 38, 3, 4, ":")
	c.put(31, 41, ">")
	# temple
	c.frame(12, 9, 11, 8, "W"); c.rect(13, 10, 9, 6, "+"); c.put(17, 16, "+")
	# merchant
	c.frame(26, 9, 9, 7, "W"); c.rect(27, 10, 7, 5, "="); c.put(30, 15, "=")
	# blacksmith
	c.frame(38, 9, 9, 7, "W"); c.rect(39, 10, 7, 5, "="); c.put(42, 15, "=")
	# fountain
	c.rect(29, 24, 3, 2, "~")
	# depot
	c.frame(38, 24, 10, 8, "W"); c.rect(39, 25, 8, 6, "="); c.put(42, 31, "=")
	# decorative trees inside walls
	for p in [Vector2i(52, 9), Vector2i(52, 34), Vector2i(10, 36), Vector2i(26, 33)]:
		c.put(p.x, p.y, "T")
	var extra := {
		"npcs": [
			{"def": "merchant", "pos": [30, 11]},
			{"def": "blacksmith", "pos": [42, 11]},
			{"def": "trainer", "pos": [13, 32]},
			{"def": "warden", "pos": [31, 20]},
			{"def": "huntmaster", "pos": [50, 32]},    # Hunters' Lodge (D-058), mirrors the trainer
			{"def": "banker", "pos": [42, 29]},        # changes coins (D-060), in the depot house
		],
		"objects": [
			{"type": "training_dummy", "pos": [13, 27]},
			{"type": "training_dummy", "pos": [15, 27]},
			{"type": "training_dummy", "pos": [17, 27]},
			{"type": "training_dummy", "pos": [19, 27]},
			{"type": "training_dummy", "pos": [21, 27]},
			{"type": "training_statue", "pos": [22, 32]},
			{"type": "depot", "pos": [40, 26]},
			{"type": "depot", "pos": [42, 26]},
			{"type": "depot", "pos": [44, 26]},
			{"type": "forge", "pos": [42, 13]},          # Weaver's Anvil (D-056), in the smithy
		],
		"teleports": [
			_tp(Vector2i(61, 21), "greenwood", Vector2i(4, 31)),
			_tp(Vector2i(31, 41), "bramble_hills", Vector2i(48, 4)),
		],
	}
	return _pack("town", "Hollowmere", "town", c, Vector2i(17, 12), extra)

# ---------------------------------------------------------------------------- greenwood
func _greenwood() -> Dictionary:
	var c := Canvas.new(96, 64, ".", 2002)
	c.scatter(",", 0.2, 0, 0, 96, 64)
	c.scatter("f", 0.04, 0, 0, 96, 64)
	c.scatter("T", 0.07, 2, 2, 92, 60)
	c.frame(0, 0, 96, 64, "T", 2)
	c.rect(58, 2, 3, 60, "~")
	c.rect(58, 30, 3, 3, "b")                         # main bridge (bottleneck)
	c.rect(44, 50, 32, 2, "."); c.rect(58, 50, 3, 2, "b") # south bridge (loop route)
	var spawns := [
		_spawn("gw_rats_a", "rat", Vector2i(16, 18), 4, 4, 30),
		_spawn("gw_rats_b", "rat", Vector2i(18, 46), 4, 4, 30),
		_spawn("gw_rats_c", "rat", Vector2i(32, 24), 3, 3, 30),
		_spawn("gw_wolves_a", "wolf", Vector2i(40, 12), 5, 4, 45),
		_spawn("gw_wolves_b", "wolf", Vector2i(42, 50), 5, 4, 45),
		_spawn("gw_wolves_c", "wolf", Vector2i(74, 16), 5, 5, 45),
		_spawn("gw_wolves_d", "wolf", Vector2i(76, 46), 5, 4, 45),
	]
	for s in spawns:
		var ctr := Vector2i(s["center"][0], s["center"][1])
		c.circle(ctr.x, ctr.y, s["radius"] + 1, ".")
		c.path(Vector2i(ctr.x, ctr.y), Vector2i(ctr.x, 31), ".")
	# road west->east, cave entrance
	c.circle(87, 31, 3, "r")
	c.rect(2, 31, 56, 1, ":"); c.rect(61, 31, 25, 1, ":")
	c.put(86, 31, ">")
	c.put(2, 31, ">")
	c.rect(50, 33, 3, 3, "S")                          # small safe shrine
	var extra := {
		"teleports": [
			_tp(Vector2i(2, 31), "town", Vector2i(59, 21)),
			_tp(Vector2i(86, 31), "mossy_cave", Vector2i(6, 22)),
		],
		"spawns": spawns,
	}
	return _pack("greenwood", "Greenwood", "hunt", c, Vector2i(4, 31), extra)

# ---------------------------------------------------------------------------- bramble hills
func _bramble() -> Dictionary:
	var c := Canvas.new(96, 64, ".", 3003)
	c.scatter("s", 0.25, 0, 0, 96, 64)
	c.scatter(",", 0.1, 0, 0, 96, 64)
	c.scatter("r", 0.05, 2, 2, 92, 60)
	c.scatter("T", 0.03, 2, 2, 92, 60)
	c.frame(0, 0, 96, 64, "T", 2)
	var spawns := [
		_spawn("bh_goblins_a", "goblin", Vector2i(24, 18), 5, 5, 45),
		_spawn("bh_goblins_b", "goblin", Vector2i(70, 16), 5, 5, 45),
		_spawn("bh_goblins_c", "goblin", Vector2i(26, 46), 5, 5, 45),
		_spawn("bh_goblins_d", "goblin", Vector2i(60, 44), 4, 4, 45),
		_spawn("bh_wolves", "wolf", Vector2i(40, 54), 4, 3, 45),
	]
	for s in spawns:
		var ctr := Vector2i(s["center"][0], s["center"][1])
		c.circle(ctr.x, ctr.y, s["radius"] + 1, "s")
		c.path(Vector2i(ctr.x, ctr.y), Vector2i(ctr.x, 30), "s")
	c.rect(48, 2, 1, 29, ":")
	c.rect(20, 30, 61, 1, ":")
	c.rect(80, 30, 1, 25, ":")
	c.rect(77, 56, 7, 3, "r"); c.rect(78, 53, 1, 3, "r"); c.rect(82, 53, 1, 3, "r")
	c.put(80, 54, ">")
	c.put(48, 2, ">")
	c.rect(46, 32, 3, 3, "S")
	var extra := {
		"teleports": [
			_tp(Vector2i(48, 2), "town", Vector2i(31, 39)),
			_tp(Vector2i(80, 54), "ashen_dungeon", Vector2i(6, 5)),
		],
		"spawns": spawns,
	}
	return _pack("bramble_hills", "Bramble Hills", "hunt", c, Vector2i(48, 4), extra)

# ---------------------------------------------------------------------------- mossy cave
func _cave() -> Dictionary:
	var c := Canvas.new(64, 44, "C", 4004)
	c.circle(8, 22, 4, "c")
	c.circle(28, 12, 6, "c")
	c.circle(46, 28, 7, "c")
	c.circle(22, 34, 5, "c")
	c.circle(54, 10, 5, "c")
	c.path(Vector2i(8, 22), Vector2i(18, 12), "c", 2)
	c.path(Vector2i(18, 12), Vector2i(28, 12), "c", 2)
	c.path(Vector2i(28, 14), Vector2i(46, 28), "c", 2)
	c.path(Vector2i(8, 22), Vector2i(10, 34), "c", 2)
	c.path(Vector2i(10, 34), Vector2i(22, 34), "c", 2)
	c.path(Vector2i(22, 36), Vector2i(46, 30), "c", 2)
	c.path(Vector2i(46, 22), Vector2i(54, 10), "c", 2)
	c.scatter("r", 0.03, 1, 1, 62, 42, "c")
	c.circle(8, 22, 2, "c")
	c.put(4, 22, ">")
	var spawns := [
		_spawn("mc_goblins", "goblin", Vector2i(28, 12), 5, 4, 40),
		_spawn("mc_skeletons_a", "skeleton", Vector2i(46, 28), 6, 4, 50),
		_spawn("mc_skeletons_b", "skeleton", Vector2i(54, 10), 4, 3, 50),
		_spawn("mc_rats", "rat", Vector2i(22, 34), 4, 5, 30),
	]
	var extra := {
		"teleports": [_tp(Vector2i(4, 22), "greenwood", Vector2i(84, 31))],
		"spawns": spawns,
	}
	return _pack("mossy_cave", "Mossy Cave", "cave", c, Vector2i(6, 22), extra)

# ---------------------------------------------------------------------------- ashen dungeon
func _dungeon() -> Dictionary:
	var c := Canvas.new(64, 44, "D", 5005)
	c.rect(2, 2, 10, 8, "d")      # entry hall
	c.rect(9, 7, 2, 2, "S")       # safe corner
	c.rect(12, 5, 16, 2, "d")     # corridor east
	c.rect(28, 2, 14, 12, "d")    # room 1 (skeletons)
	c.rect(34, 14, 2, 10, "d")    # corridor south
	c.rect(26, 24, 18, 10, "d")   # room 2 (orcs)
	c.rect(5, 10, 2, 20, "d")     # west corridor
	c.rect(2, 30, 16, 10, "d")    # room 3 (mixed)
	c.rect(18, 34, 8, 2, "d")     # room3 -> room2 (loop)
	c.rect(44, 28, 10, 2, "d")    # corridor to antechamber
	c.rect(50, 30, 12, 12, "d")   # antechamber
	c.put(3, 3, ">")
	c.put(58, 38, ">")
	var spawns := [
		_spawn("ad_skeletons_a", "skeleton", Vector2i(34, 7), 5, 5, 50),
		_spawn("ad_orcs_a", "orc", Vector2i(34, 28), 5, 4, 60),
		_spawn("ad_skeletons_b", "skeleton", Vector2i(9, 35), 4, 3, 50),
		_spawn("ad_orcs_b", "orc", Vector2i(12, 36), 3, 2, 60),
		_spawn("ad_orcs_c", "orc", Vector2i(54, 34), 3, 3, 60),
	]
	var extra := {
		"teleports": [
			_tp(Vector2i(3, 3), "bramble_hills", Vector2i(80, 52)),
			_tp(Vector2i(58, 38), "orc_lair", Vector2i(5, 10)),
		],
		"spawns": spawns,
	}
	return _pack("ashen_dungeon", "Ashen Dungeon", "dungeon", c, Vector2i(6, 5), extra)

# ---------------------------------------------------------------------------- boss room
func _lair() -> Dictionary:
	var c := Canvas.new(28, 22, "D", 6006)
	c.rect(2, 2, 24, 18, "x")
	c.put(3, 10, ">")
	var spawns := [
		_spawn("ol_chief", "orc_chief", Vector2i(18, 10), 1, 1, 300),
		# no regular orcs in the arena (D-088): they respawned mid-fight among the chief's own
		# reinforcements (BossMechanics), which now bring the guards
	]
	var extra := {
		"teleports": [_tp(Vector2i(3, 10), "ashen_dungeon", Vector2i(56, 38))],
		"spawns": spawns,
	}
	return _pack("orc_lair", "Orc Chief's Lair", "boss", c, Vector2i(5, 10), extra)
