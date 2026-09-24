extends SceneTree
## Dev tool: generates ORIGINAL, intentionally simple placeholder art into
## res://assets/placeholders/. Final art goes into res://assets/<category>/ with the
## same file name and automatically overrides these (see AssetRegistry).
##
##   godot --headless --path . --script res://tools/generate_placeholders.gd
##
## Sheets follow docs/ART_STANDARD.md: characters/NPCs/common monsters are 48x16
## ([IDLE][WALK_A][WALK_B], each 16x16, facing RIGHT). Bosses are 96x32.

const OUT := "res://assets/placeholders/"
const OUTLINE := Color(0.08, 0.06, 0.08, 1)
const SKIN := Color("e0b48a")

var data: Dictionary = {}

func _initialize() -> void:
	for sub in ["characters", "monsters", "npcs", "tiles", "items", "skills", "objects", "effects", "ui"]:
		DirAccess.make_dir_recursive_absolute(OUT + sub)
	_characters()
	_monsters()
	_npcs()
	_tiles()
	_items()
	_skills()
	_objects()
	_effects()
	_ui()
	_generic()
	print("placeholders generated")
	quit(0)

# ----------------------------------------------------------------------------- helpers
func _img(w: int, h: int) -> Image:
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img

func _rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			if xx >= 0 and yy >= 0 and xx < img.get_width() and yy < img.get_height():
				img.set_pixel(xx, yy, c)

func _px(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)

func _outline(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var src := img.duplicate()
	for y in h:
		for x in w:
			if src.get_pixel(x, y).a > 0.1:
				continue
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + o.x
				var ny: int = y + o.y
				if nx >= 0 and ny >= 0 and nx < w and ny < h and src.get_pixel(nx, ny).a > 0.1 and src.get_pixel(nx, ny) != OUTLINE:
					img.set_pixel(x, y, OUTLINE)
					break

func _save(img: Image, path: String) -> void:
	img.save_png(OUT + path)

## Humanoid facing right. ox = frame x offset, frame 0 idle, 1 walk A, 2 walk B.
func _humanoid(img: Image, ox: int, oy: int, frame: int, skin: Color, body: Color, legs: Color, hair: Color, tool: String, tool_color: Color) -> void:
	# legs
	var l1 := 6
	var l2 := 9
	if frame == 1: l1 = 5; l2 = 10
	if frame == 2: l1 = 7; l2 = 8
	_rect(img, ox + l1, oy + 12, 2, 3, legs)
	_rect(img, ox + l2, oy + 12, 2, 3, legs)
	_rect(img, ox + l1, oy + 14, 2, 1, legs.darkened(0.4))
	_rect(img, ox + l2, oy + 14, 2, 1, legs.darkened(0.4))
	# body
	_rect(img, ox + 5, oy + 7, 6, 5, body)
	_rect(img, ox + 5, oy + 11, 6, 1, body.darkened(0.3))
	# head
	_rect(img, ox + 6, oy + 2, 5, 5, skin)
	_rect(img, ox + 6, oy + 1, 5, 2, hair)
	_px(img, ox + 6, oy + 3, hair)
	_px(img, ox + 9, oy + 4, OUTLINE)
	# arm (front)
	var arm_y := oy + 8 + (1 if frame == 1 else 0)
	_rect(img, ox + 10, arm_y, 2, 3, skin.darkened(0.1))
	match tool:
		"sword":
			_rect(img, ox + 12, oy + 3, 1, 7, tool_color); _rect(img, ox + 11, oy + 9, 3, 1, Color("6b4a2a"))
		"bow":
			_rect(img, ox + 13, oy + 5, 1, 7, tool_color); _px(img, ox + 12, oy + 4, tool_color); _px(img, ox + 12, oy + 12, tool_color)
			_rect(img, ox + 12, oy + 5, 1, 7, Color(0.9, 0.9, 0.9, 0.6))
		"staff":
			_rect(img, ox + 12, oy + 2, 1, 12, Color("7a5230")); _rect(img, ox + 11, oy + 1, 3, 2, tool_color)
		"mace":
			_rect(img, ox + 12, oy + 6, 1, 6, Color("7a5230")); _rect(img, ox + 11, oy + 4, 3, 3, tool_color)
		"axe":
			_rect(img, ox + 12, oy + 4, 1, 8, Color("7a5230")); _rect(img, ox + 13, oy + 4, 2, 3, tool_color)
		"hammer":
			_rect(img, ox + 12, oy + 5, 1, 7, Color("7a5230")); _rect(img, ox + 11, oy + 4, 4, 2, tool_color)
		"spear":
			_rect(img, ox + 12, oy + 1, 1, 13, Color("7a5230")); _rect(img, ox + 12, oy + 0, 1, 2, tool_color)
		"none":
			pass

func _sheet(skin: Color, body: Color, legs: Color, hair: Color, tool: String, tool_color: Color) -> Image:
	var img := _img(48, 16)
	for f in 3:
		_humanoid(img, f * 16, 0, f, skin, body, legs, hair, tool, tool_color)
	_outline(img)
	return img

# ----------------------------------------------------------------------------- characters
func _characters() -> void:
	_save(_sheet(SKIN, Color("b03a2e"), Color("4a3a2a"), Color("5a3a1a"), "sword", Color("d8d8e0")), "characters/warrior.png")
	_save(_sheet(SKIN, Color("3d8a3a"), Color("5a4a2a"), Color("c9a045"), "bow", Color("8a5a2a")), "characters/archer.png")
	_save(_sheet(SKIN, Color("3a4fb0"), Color("2a3070"), Color("dcdcdc"), "staff", Color("5ad0ff")), "characters/mage.png")
	_save(_sheet(SKIN, Color("e8e2cf"), Color("b09a5a"), Color("8a6a3a"), "mace", Color("f0d060")), "characters/cleric.png")

func _npcs() -> void:
	_save(_sheet(SKIN, Color("8a5a2a"), Color("4a3a2a"), Color("3a2a1a"), "none", Color.WHITE), "npcs/merchant.png")
	_save(_sheet(SKIN.darkened(0.15), Color("4a4a50"), Color("2a2a2a"), Color("1a1a1a"), "hammer", Color("a0a0a8")), "npcs/blacksmith.png")
	_save(_sheet(SKIN, Color("d0782a"), Color("5a3a1a"), Color("aa2a2a"), "sword", Color("c8a060")), "npcs/trainer.png")
	_save(_sheet(SKIN, Color("6a3a8a"), Color("3a2a4a"), Color("2a1a3a"), "spear", Color("d0d0d8")), "npcs/warden.png")

# ----------------------------------------------------------------------------- monsters
func _monsters() -> void:
	# rat
	var img := _img(48, 16)
	for f in 3:
		var ox := f * 16
		var bob := 1 if f == 1 else 0
		_rect(img, ox + 4, 9 - bob, 8, 4, Color("8a8a8a"))
		_rect(img, ox + 11, 9 - bob, 3, 3, Color("9a9a9a"))
		_px(img, ox + 13, 10 - bob, OUTLINE)
		_px(img, ox + 11, 8 - bob, Color("d09090"))
		_rect(img, ox + 1, 11, 3, 1, Color("d09090"))
		var lx := 5 if f != 2 else 6
		_rect(img, ox + lx, 13, 1, 2, Color("5a5a5a")); _rect(img, ox + lx + 5, 13, 1, 2, Color("5a5a5a"))
	_outline(img); _save(img, "monsters/rat.png")
	# wolf
	img = _img(48, 16)
	for f in 3:
		var ox := f * 16
		_rect(img, ox + 2, 7, 10, 4, Color("7a7064"))
		_rect(img, ox + 11, 5, 4, 4, Color("8a8074"))
		_px(img, ox + 11, 4, Color("7a7064")); _px(img, ox + 13, 4, Color("7a7064"))
		_px(img, ox + 14, 6, OUTLINE)
		_rect(img, ox + 0, 6, 2, 2, Color("7a7064"))
		var a := 0 if f == 0 else (1 if f == 1 else -1)
		for lx in [3 + a, 5 - a, 9 + a, 11 - a]:
			_rect(img, ox + lx, 11, 1, 3, Color("5a5044"))
	_outline(img); _save(img, "monsters/wolf.png")
	# goblin, skeleton, orc (humanoids)
	_save(_sheet(Color("6aa84a"), Color("7a5a3a"), Color("4a3a2a"), Color("4a7a3a"), "spear", Color("c0c0c0")), "monsters/goblin.png")
	_save(_sheet(Color("e8e4d8"), Color("d8d4c4"), Color("c8c4b4"), Color("e8e4d8"), "sword", Color("9a9a9a")), "monsters/skeleton.png")
	_save(_sheet(Color("4a7a3a"), Color("6a6a70"), Color("3a3a3a"), Color("2a3a1a"), "axe", Color("b0b0b8")), "monsters/orc.png")
	# orc chief — native 32x32 frames (96x32 sheet)
	img = _img(96, 32)
	for f in 3:
		var ox := f * 32
		var l1 := 11
		var l2 := 18
		if f == 1: l1 = 9; l2 = 20
		if f == 2: l1 = 13; l2 = 16
		_rect(img, ox + l1, 24, 4, 6, Color("3a3a3a")); _rect(img, ox + l2, 24, 4, 6, Color("3a3a3a"))
		_rect(img, ox + 9, 13, 14, 11, Color("5a5a62"))          # armor
		_rect(img, ox + 9, 20, 14, 2, Color("8a6a2a"))           # belt
		_rect(img, ox + 7, 13, 3, 12, Color("9a2a2a"))           # cape
		_rect(img, ox + 11, 4, 10, 9, Color("4a7a3a"))           # head
		_rect(img, ox + 11, 2, 10, 2, Color("e0b030"))           # crown
		_px(img, ox + 11, 1, Color("e0b030")); _px(img, ox + 15, 1, Color("e0b030")); _px(img, ox + 20, 1, Color("e0b030"))
		_rect(img, ox + 18, 7, 2, 2, Color("ff3020"))            # eye
		_rect(img, ox + 19, 11, 2, 2, Color("f0f0e0"))           # tusk
		_rect(img, ox + 23, 14, 3, 6, Color("4a7a3a"))           # arm
		_rect(img, ox + 25, 6, 2, 18, Color("6b4a2a"))           # axe handle
		_rect(img, ox + 26, 5, 5, 6, Color("c0c0c8"))            # axe head
	_outline(img); _save(img, "monsters/orc_chief.png")

# ----------------------------------------------------------------------------- tiles
func _tiles() -> void:
	var tiles = DefUtil.load_json("res://resources/data/tiles.json")["tiles"]
	var rng := RandomNumberGenerator.new()
	for t in tiles:
		rng.seed = hash(t["id"])
		var base := Color(str(t["color"]))
		var img := _img(16, 16)
		img.fill(base)
		var id: String = t["id"]
		match id:
			"grass", "grass_dark", "flowers":
				for i in 10:
					_px(img, rng.randi_range(0, 15), rng.randi_range(0, 15), base.lightened(0.15))
				for i in 6:
					_px(img, rng.randi_range(0, 15), rng.randi_range(0, 15), base.darkened(0.15))
				if id == "flowers":
					for i in 4:
						_px(img, rng.randi_range(1, 14), rng.randi_range(1, 14), [Color("f0e050"), Color("e05070"), Color.WHITE][i % 3])
			"dirt", "sand", "cave_floor", "dungeon_floor", "boss_floor":
				for i in 14:
					_px(img, rng.randi_range(0, 15), rng.randi_range(0, 15), base.darkened(0.12) if i % 2 else base.lightened(0.08))
			"town_stone", "temple_floor", "wood_floor", "shrine":
				_rect(img, 0, 7, 16, 1, base.darkened(0.2)); _rect(img, 0, 15, 16, 1, base.darkened(0.2))
				_rect(img, 7, 0, 1, 7, base.darkened(0.2)); _rect(img, 3, 8, 1, 7, base.darkened(0.2)); _rect(img, 11, 8, 1, 7, base.darkened(0.2))
				if id == "shrine":
					_rect(img, 6, 5, 4, 6, Color("e8f4ff"))
			"stone_wall", "wood_wall", "cave_wall", "dungeon_wall":
				img.fill(base)
				_rect(img, 0, 0, 16, 2, base.lightened(0.2))
				for row in 4:
					var yy := row * 4 + 3
					_rect(img, 0, yy, 16, 1, base.darkened(0.3))
					var off := 0 if row % 2 == 0 else 4
					for xx in range(off, 16, 8):
						_rect(img, xx, yy - 3, 1, 3, base.darkened(0.3))
			"tree":
				img.fill(Color("3f7a38"))
				_rect(img, 7, 10, 2, 5, Color("5a3a1a"))
				for yy in range(1, 12):
					for xx in range(2, 14):
						if Vector2(xx - 7.5, yy - 6).length() < 5.8:
							_px(img, xx, yy, base if (xx + yy) % 3 else base.lightened(0.15))
			"water":
				for yy in [3, 9, 14]:
					_rect(img, rng.randi_range(0, 8), yy, 5, 1, base.lightened(0.25))
			"bridge":
				for xx in range(0, 16, 4):
					_rect(img, xx, 0, 1, 16, base.darkened(0.3))
			"rock":
				img.fill(Color("5a4d40"))   # neutral dirt base: reads on grass and cave floors
				for yy in range(3, 15):
					for xx in range(2, 15):
						if Vector2(xx - 8, (yy - 9) * 1.3).length() < 6.5:
							_px(img, xx, yy, base if xx + yy > 14 else base.lightened(0.2))
			"portal":
				img.fill(Color("2a2a30"))
				for r in [7, 5, 3]:
					for yy in 16:
						for xx in 16:
							if abs(Vector2(xx - 7.5, yy - 7.5).length() - r) < 0.7:
								_px(img, xx, yy, base.lightened(0.1 * (7 - r)))
			"void":
				img.fill(Color(0, 0, 0, 1))
		_save(img, "tiles/%s.png" % id)

# ----------------------------------------------------------------------------- items
func _items() -> void:
	var items = DefUtil.load_json("res://resources/data/items.json")["items"]
	for it in items:
		var id: String = it["id"]
		var img := _img(16, 16)
		var metal := Color("c8c8d0")
		if id.begins_with("training"): metal = Color("b08850")
		elif id.contains("rusty"): metal = Color("a06a4a")
		elif id in ["broadsword", "battle_axe", "war_hammer", "iron_shield", "iron_helmet", "iron_legs", "chain_armor"]: metal = Color("9aa4b8")
		var wood := Color("7a5230")
		var cat := ""
		if it.has("weapon"): cat = str(it["weapon"]["category"])
		if it.has("training"):
			match str(it["training"]["training_skill"]):
				"sword": cat = "sword"
				"axe": cat = "axe"
				"club": cat = "club"
				"distance": cat = "distance"
				"magic": cat = "wand"
				"shielding": cat = "shield"
		var slot := ""
		if it.has("armor"): slot = str(it["armor"]["slot"])
		if cat == "sword":
			for i in 9: _px(img, 4 + i, 11 - i, metal); _px(img, 5 + i, 11 - i, metal.darkened(0.2))
			_rect(img, 3, 10, 4, 1, Color("8a6a2a")); _rect(img, 2, 12, 2, 2, wood)
		elif cat == "axe":
			for i in 11: _px(img, 3 + i, 13 - i, wood)
			_rect(img, 9, 2, 5, 5, metal)
		elif cat == "club":
			for i in 8: _px(img, 3 + i, 13 - i, wood)
			_rect(img, 9, 2, 5, 5, metal.darkened(0.1)); _px(img, 11, 1, metal)
		elif cat == "distance":
			for yy in range(2, 14): _px(img, 5 + int(abs(yy - 8) / 2.0), yy, wood)
			_rect(img, 9, 2, 1, 12, Color(0.9, 0.9, 0.9))
		elif cat == "wand":
			for i in 9: _px(img, 3 + i, 13 - i, wood)
			var gem := Color("ff6030") if str(it.get("weapon", {}).get("element", "")) == "fire" else Color("f0e070")
			if id.begins_with("training"): gem = Color("80c0ff")
			_rect(img, 11, 2, 3, 3, gem)
		elif cat == "shield" or slot == "shield":
			for yy in range(2, 15):
				for xx in range(3, 13):
					if Vector2(xx - 7.5, (yy - 7) * 0.9).length() < 6: _px(img, xx, yy, metal if not id.begins_with("wooden") else Color("8a5a2a"))
			_rect(img, 7, 4, 2, 9, Color("d0b040"))
		elif slot == "body":
			var col := Color("8a5a2a") if id.begins_with("leather") else (Color("5060c0") if id == "cloth_robe" else metal)
			_rect(img, 4, 3, 8, 11, col); _rect(img, 2, 3, 2, 5, col); _rect(img, 12, 3, 2, 5, col); _rect(img, 7, 3, 2, 2, Color(0, 0, 0, 0))
		elif slot == "head":
			var col2 := Color("8a5a2a") if id.begins_with("leather") else metal
			_rect(img, 4, 5, 8, 6, col2); _rect(img, 5, 4, 6, 1, col2); _rect(img, 4, 10, 2, 3, col2); _rect(img, 10, 10, 2, 3, col2)
		elif slot == "legs":
			var col3 := Color("8a5a2a") if id.begins_with("leather") else metal
			_rect(img, 4, 3, 8, 4, col3); _rect(img, 4, 7, 3, 7, col3); _rect(img, 9, 7, 3, 7, col3)
		elif slot == "feet":
			_rect(img, 4, 5, 3, 7, Color("6a4a2a")); _rect(img, 4, 11, 6, 3, Color("6a4a2a"))
		elif str(it.get("type", "")) == "potion":
			var liquid := Color("d02030") if it.get("consumable", {}).has("heal_hp") else Color("2050d0")
			if id.begins_with("strong"): liquid = liquid.lightened(0.2)
			_rect(img, 7, 2, 2, 3, Color("c0c0c0")); _rect(img, 4, 5, 8, 9, Color(0.85, 0.9, 1.0, 0.8)); _rect(img, 5, 8, 6, 5, liquid)
		elif str(it.get("type", "")) == "ammo":
			for i in 10: _px(img, 3 + i, 12 - i, wood)
			_rect(img, 11, 2, 3, 3, metal); _rect(img, 2, 12, 2, 2, Color.WHITE)
		else:
			match id:
				"rat_tail": for i in 10: _px(img, 3 + i, 8 + int(sin(i) * 2), Color("d09090"))
				"wolf_pelt": _rect(img, 3, 4, 10, 8, Color("7a7064")); _rect(img, 2, 5, 1, 6, Color("5a5044"))
				"goblin_ear": _rect(img, 5, 4, 5, 8, Color("6aa84a")); _px(img, 10, 3, Color("6aa84a"))
				"bone_shard": _rect(img, 4, 7, 8, 2, Color("e8e4d8")); _rect(img, 3, 6, 2, 4, Color("e8e4d8")); _rect(img, 11, 6, 2, 4, Color("e8e4d8"))
				"orc_tusk": for i in 8: _px(img, 5 + i / 2, 12 - i, Color("f0ecd0")); _px(img, 6 + i / 2, 12 - i, Color("d0ccb0"))
				"war_totem": _rect(img, 6, 2, 4, 12, Color("8a3a2a")); _rect(img, 5, 4, 6, 2, Color("e0b030")); _rect(img, 5, 9, 6, 2, Color("e0b030"))
				"chief_signet":
					for yy in 16:
						for xx in 16:
							if abs(Vector2(xx - 7.5, yy - 8.5).length() - 4) < 1.0: _px(img, xx, yy, Color("e0b030"))
					_rect(img, 6, 2, 4, 3, Color("d02030"))
				_: _rect(img, 4, 4, 8, 8, Color("a0a0a0"))
		_outline(img)
		_save(img, "items/%s.png" % id)

# ----------------------------------------------------------------------------- skills
func _skills() -> void:
	var spells = DefUtil.load_json("res://resources/data/spells.json")["spells"]
	var elem_col := {"physical": Color("c0c0c0"), "fire": Color("ff6a20"), "ice": Color("80d0ff"), "holy": Color("f0e070"),
		"energy": Color("b080ff"), "earth": Color("70c040"), "death": Color("a04890")}
	for s in spells:
		var img := _img(16, 16)
		var col: Color = elem_col.get(str(s.get("element", "physical")), Color.WHITE)
		var typ := str(s.get("type", ""))
		if typ.contains("heal"): col = Color("50e070")
		if typ.contains("buff"): col = Color("5aa0e0")
		if typ == "taunt": col = Color("e04040")
		if typ == "conjure": col = Color("c09050")
		var hi := col.lightened(0.55)
		for yy in 16:
			for xx in 16:
				var d := Vector2(xx - 7.5, yy - 7.5).length()
				if d < 7.0: _px(img, xx, yy, col.darkened(0.55))
				if d < 5.5: _px(img, xx, yy, col.darkened(0.3))
		match typ:
			"wave", "front":      # cone opening to the right
				for i in 6:
					for k in range(-(i / 2), i / 2 + 1):
						_px(img, 4 + i, 7 + k, hi)
			"beam":
				_rect(img, 3, 7, 10, 2, hi)
			"circle", "party_heal", "party_buff":
				for r in [2, 4]:
					for yy in 16:
						for xx in 16:
							if abs(Vector2(xx - 7.5, yy - 7.5).length() - r) < 0.6: _px(img, xx, yy, hi)
			"self_heal", "target_heal", "heal_over_time":
				_rect(img, 7, 4, 2, 8, Color.WHITE); _rect(img, 4, 7, 8, 2, Color.WHITE)
				if typ == "heal_over_time":
					_px(img, 3, 3, hi); _px(img, 12, 3, hi); _px(img, 3, 12, hi); _px(img, 12, 12, hi)
				if typ == "target_heal":
					_px(img, 11, 11, hi); _px(img, 12, 12, hi)
			"buff":               # up arrow
				_rect(img, 7, 5, 2, 7, hi)
				for i in 3: _rect(img, 5 + i, 7 - i, 6 - 2 * i, 1, hi)
			"taunt":
				_rect(img, 7, 3, 2, 6, Color.WHITE); _rect(img, 7, 11, 2, 2, Color.WHITE)
			"conjure":            # arrow
				for i in 8: _px(img, 4 + i, 11 - i, hi)
				_rect(img, 9, 4, 3, 1, hi); _rect(img, 11, 4, 1, 3, hi)
			_:                    # single-target missile
				for i in 7: _px(img, 4 + i, 11 - i, hi)
				_rect(img, 10, 4, 2, 2, Color.WHITE)
		_save(img, "skills/%s.png" % str(s["id"]))

# ----------------------------------------------------------------------------- objects / effects / ui
func _objects() -> void:
	var img := _img(16, 16)
	_rect(img, 7, 9, 2, 6, Color("6b4a2a")); _rect(img, 4, 14, 8, 1, Color("5a3a1a"))
	_rect(img, 5, 4, 6, 6, Color("d8c070")); _rect(img, 6, 1, 4, 3, Color("d8c070")); _rect(img, 3, 5, 10, 2, Color("6b4a2a"))
	_px(img, 7, 7, Color("b03a2e")); _px(img, 8, 7, Color("b03a2e"))
	_outline(img); _save(img, "objects/training_dummy.png")
	img = _img(16, 16)
	_rect(img, 3, 12, 10, 3, Color("7a7a82")); _rect(img, 6, 6, 4, 6, Color("a0a0aa")); _rect(img, 6, 2, 4, 4, Color("b0b0ba"))
	_rect(img, 10, 1, 1, 10, Color("c8c8d0")); _rect(img, 5, 7, 1, 3, Color("a0a0aa"))
	_outline(img); _save(img, "objects/training_statue.png")
	img = _img(16, 16)
	_rect(img, 2, 5, 12, 9, Color("8a5a2a")); _rect(img, 2, 4, 12, 3, Color("a06a34")); _rect(img, 2, 8, 12, 1, Color("5a3a1a"))
	_rect(img, 7, 7, 2, 3, Color("e0b030"))
	_outline(img); _save(img, "objects/depot.png")

func _effects() -> void:
	var img := _img(16, 16)
	_rect(img, 3, 9, 10, 5, Color("6a2a2a")); _rect(img, 5, 8, 6, 1, Color("7a3a3a")); _rect(img, 2, 12, 12, 2, Color("5a1a1a"))
	_px(img, 6, 10, Color("e8e4d8")); _px(img, 10, 11, Color("e8e4d8"))
	_outline(img); _save(img, "effects/corpse.png")
	img = _img(32, 32)
	_rect(img, 5, 18, 22, 10, Color("6a2a2a")); _rect(img, 8, 16, 16, 2, Color("7a3a3a")); _rect(img, 3, 25, 26, 3, Color("5a1a1a"))
	_rect(img, 12, 14, 8, 3, Color("e0b030"))
	_outline(img); _save(img, "effects/corpse_32.png")

func _ui() -> void:
	var img := _img(128, 128)
	img.fill(Color("141018"))
	for yy in 128:
		for xx in 128:
			var d := Vector2(xx - 63.5, (yy - 63.5) * 1.8).length()
			if d < 44: img.set_pixel(xx, yy, Color("e8e2cf"))
			if Vector2(xx - 63.5, yy - 63.5).length() < 16: img.set_pixel(xx, yy, Color("b01818"))
			if Vector2(xx - 63.5, yy - 63.5).length() < 7: img.set_pixel(xx, yy, Color("100808"))
	_save(img, "ui/icon.png")

func _generic() -> void:
	var img := _sheet(SKIN, Color("ff00ff"), Color("808080"), Color("404040"), "none", Color.WHITE)
	_save(img, "character.png")
	_save(img, "npc.png")
	var m := _img(48, 16)
	for f in 3:
		_rect(m, f * 16 + 3, 5 + (f % 2), 10, 9, Color("ff00ff"))
		_px(m, f * 16 + 10, 7 + (f % 2), OUTLINE)
	_outline(m); _save(m, "monster.png")
	var t := _img(16, 16)
	t.fill(Color("ff00ff")); _rect(t, 0, 0, 8, 8, Color("202020")); _rect(t, 8, 8, 8, 8, Color("202020"))
	_save(t, "tile.png")
	var i := _img(16, 16)
	_rect(i, 3, 3, 10, 10, Color("ff00ff")); _outline(i)
	_save(i, "item.png")
	_save(i, "skill.png")
	_save(i, "object.png")
