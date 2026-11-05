extends TestCase
## Art Pass 3.1 rule 1 (docs/ART_STANDARD.md; art review 2026-10-22): a creature or NPC differs
## from the floor of its habitat by at least 15 L on average (DB32 luminance of its first frame
## without the outline, against the floor tile family). The same measure as
## tools/art/contrast_check.py.

const MIN := 15.0
const PAIRS := [
	["monsters", "mire_toad", "marsh_grass"], ["monsters", "fen_spitter", "marsh_grass"],
	["monsters", "bog_lurker", "marsh_grass"], ["monsters", "spawnling", "marsh_grass"],
	["monsters", "gloomwing", "cave_floor"], ["monsters", "orc_shaman", "fort_floor"],
	["monsters", "orc", "fort_floor"], ["monsters", "orc_guard", "fort_floor"], ["monsters", "orc_archer", "fort_floor"],
	["monsters", "rat", "sewer_floor"], ["monsters", "rat", "cave_floor"], ["monsters", "wolf", "grass"], ["monsters", "thornling", "grass"],
	["monsters", "goblin", "grass"], ["monsters", "goblin", "cave_moss"], ["monsters", "skeleton", "dungeon_floor"], ["monsters", "ashen_ghoul", "dungeon_floor"],
	["monsters", "hollow_wraith", "dungeon_floor"], ["monsters", "orc", "dungeon_floor"],
	["monsters", "glacier_brute", "ice"], ["monsters", "rimewisp", "ice"],          # the Crystal Hollow and the Frostfen lakes (A25)
	["monsters", "goblin_warchief", "cave_moss"], ["monsters", "goblin_warchief", "cave_floor"],     # the Goblin Warren (A29)
	["monsters", "sandcoil", "sand_cave_floor"], ["monsters", "scorchback", "sand_cave_floor"],       # the Sand Burrows (A29)
	["monsters", "sandcoil", "mesa_scree"], ["monsters", "scorchback", "mesa_scree"],                 # the High Mesas (A29)
	# the Ashfall Peaks and the Magma Caverns (D-119/D-120): every floor each creature walks on
	["monsters", "ash_hound", "ash"], 	["monsters", "ash_hound", "crust"], 	["monsters", "ash_hound", "obsidian"],
	["monsters", "ash_hound", "cinder_path"], 	["monsters", "cinder_imp", "crust"], 	["monsters", "cinder_imp", "obsidian"],
	["monsters", "cinder_imp", "hot_rock"], 	["monsters", "cinder_imp", "magma_cave_floor"], 	["monsters", "basalt_golem", "hot_rock"],
	["monsters", "basalt_golem", "obsidian"], 	["monsters", "basalt_golem", "magma_cave_floor"], 	["monsters", "magma_salamander", "magma_cave_floor"],
	["monsters", "magma_salamander", "hot_rock"], 	["monsters", "obsidian_sentinel", "magma_cave_floor"], 	["monsters", "obsidian_sentinel", "hot_rock"],
	["npcs", "huntmaster", "town_stone"], ["npcs", "blacksmith", "town_stone"], ["npcs", "warden", "town_stone"],
	["npcs", "merchant", "town_stone"], ["npcs", "banker", "town_stone"], ["npcs", "captain", "town_stone"],
]

static func _lum(c: Color) -> float:
	return 0.299 * c.r8 + 0.587 * c.g8 + 0.114 * c.b8

static func _img(path: String) -> Image:
	return Image.load_from_file(ProjectSettings.globalize_path(path))

func _sprite_l(path: String) -> float:
	var im := _img(path)
	var h := im.get_height()
	var sum := 0.0
	var n := 0
	for y in h:
		for x in h:
			var c := im.get_pixel(x, y)
			if c.a8 == 0 or (c.r8 == 0x1d and c.g8 == 0x1d and c.b8 == 0x1c) or (c.r8 == 0 and c.g8 == 0 and c.b8 == 0):
				continue
			sum += _lum(c)
			n += 1
	return sum / maxf(1.0, n)

func _floor_l(family: String) -> float:
	var files: Array = []
	for f in DirAccess.get_files_at("res://assets/tiles"):
		if not f.ends_with(".png"):
			continue
		var rest := f.trim_prefix(family)
		if rest != f and (rest == ".png" or rest.begins_with("_v")):
			files.append(f)
	files.sort()
	var sum := 0.0
	var n := 0
	for f in files.slice(0, 8):
		var im := _img("res://assets/tiles/" + str(f))
		for y in im.get_height():
			for x in im.get_width():
				var c := im.get_pixel(x, y)
				if c.a8 > 0:
					sum += _lum(c)
					n += 1
	return sum / maxf(1.0, n)

func test_creatures_and_npcs_read_on_their_floor() -> void:
	for p in PAIRS:
		var d := _sprite_l("res://assets/%s/%s.png" % [p[0], p[1]]) - _floor_l(str(p[2]))
		assert_true(absf(d) >= MIN, "%s on %s: %+.1f L (rule 1 wants %d)" % [p[1], p[2], d, int(MIN)])

## Art review 2026-10-22 (A2 review): a feature variant (the yard's worn paving) is a rare patch,
## not a stamp in 1 cell of 8; the other variants still share the rest evenly.
func test_rare_variant_shows_in_few_cells() -> void:
	var cols := [10, 11, 12, 13, 14, 15, 16, 17]
	var seen := {}
	var rare := 0
	for y in 64:
		for x in 64:
			var c: int = WorldView._pick_variant(cols, 24, x, y)
			seen[c] = true
			if c == 17:
				rare += 1
	var share := float(rare) / (64.0 * 64.0)
	assert_true(share > 0.02 and share < 0.07, "rare variant share %.3f" % share)
	assert_eq(seen.size(), 8, "every variant still used")
	assert_eq(WorldView._pick_variant(cols, 0, 5, 9), cols[WorldView._cell_hash(5, 9) % 8], "rare 0 keeps the old pick")
