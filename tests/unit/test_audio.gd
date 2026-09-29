extends TestCase
## Client audio (D-048, docs/AUDIO.md): the catalog in resources/data/audio.json points at
## files that exist and load, every sound the service asks for is in the catalog, every map
## gets music, missing sounds are skipped without errors, and volume prefs round-trip.

const PREFS := "user://test_audio_prefs.cfg"

## Every sfx id the service can build (fixed ids + the families built from game data).
static func used_ids(d: Dictionary) -> Array:
	var ids := ["swing_miss", "block", "bow_shot", "throw", "rune_throw", "heal", "buff", "conjure", "barrier", "bind",
		"potion", "mana_shield", "level_up", "skill_up", "quest", "train_thud", "player_hurt", "player_death",
		"coin", "loot", "equip", "npc_greet", "door", "portal", "heartbeat", "ui_click", "ui_open", "ui_close",
		"ui_error", "hit_bite", "hit_claw", "impact_physical", "cast_physical", "field_burn", "field_zap", "field_venom"]
	for el in ["physical", "fire", "ice", "energy", "earth", "holy", "death"]:
		ids.append("cast_" + el)
		ids.append("impact_" + el)
		if el != "physical":
			ids.append("wand_" + el)
	for s in ["small", "medium", "large"]:
		ids.append("hurt_" + s)
		ids.append("death_" + s)
	for k in ["ground", "weapon_hits", "vocation_hits", "fields"]:
		for v in d.get(k, {}).values():
			ids.append(str(v))
	return ids

func _service() -> AudioService:
	var au := AudioService.new()
	Engine.get_main_loop().root.add_child(au)
	return au

func test_catalog_files_exist_and_load() -> void:
	var au := _service()
	var d := au.data
	assert_false(d.is_empty(), "audio.json loads")
	for group in ["sfx", "music", "ambient"]:
		assert_gt(d.get(group, {}).size(), 0, group + " not empty")
		for id in d[group]:
			var path := str(d[group][id].get("file", "")) if d[group][id] is Dictionary else str(d[group][id])
			assert_true(FileAccess.file_exists(path), "%s %s: file %s exists" % [group, id, path])
			assert_true(au.stream(path) is AudioStream, "%s %s loads as an AudioStream" % [group, id])
	for id in d["sfx"]:
		assert_true(str(d["sfx"][id].get("bus", "SFX")) in AudioService.BUSES, "sfx %s uses a known bus" % id)
	assert_true(au.missing.is_empty(), "no missing file: %s" % str(au.missing.keys()))
	au.free()

func test_every_used_sound_is_in_the_catalog() -> void:
	var au := _service()
	for id in used_ids(au.data):
		assert_false(au.sfx_def(id).is_empty(), "sound id '%s' is in audio.json" % id)
	au.free()

func test_every_map_has_music_and_ambience() -> void:
	var au := _service()
	var d := au.data
	for mid in GameData.get_instance().maps:
		var area := au.area_of(mid)
		var a: Dictionary = d.get("areas", {}).get(area, {})
		assert_false(a.is_empty(), "map %s (area %s) has an audio area" % [mid, area])
		assert_true(d.get("music", {}).has(str(a.get("music", ""))), "map %s has a music track" % mid)
		for bed in a.get("ambient", {}):
			assert_true(d.get("ambient", {}).has(bed), "map %s: ambient bed %s exists" % [mid, bed])
	assert_true(d.get("music", {}).has(str(d.get("boss_music", ""))), "boss music exists")
	assert_true(d.get("ambient", {}).has(str(d.get("water", {}).get("ambient", ""))), "water bed exists")
	# the biomes the task asked for get their own tracks
	for track in ["town", "forest", "cave", "snow", "desert", "boss"]:
		assert_true(d["music"].has(track), "music track " + track)
	for bed in ["wind", "water", "drips", "crowd"]:
		assert_true(d["ambient"].has(bed), "ambient bed " + bed)
	au.free()

func test_every_walkable_ground_has_a_footstep() -> void:
	var au := _service()
	var ground: Dictionary = au.data.get("ground", {})
	assert_true(ground.has("default"), "default footstep")
	for id in ["grass", "dirt", "sand", "snow", "mud", "wood_floor", "town_stone", "cave_floor"]:
		var s := str(ground.get(id, ground.get("default", "")))
		assert_false(au.sfx_def(s).is_empty(), "footstep for %s" % id)
	# different grounds really sound different
	assert_ne(ground.get("grass"), ground.get("snow"), "grass vs snow")
	assert_ne(ground.get("sand"), ground.get("wood_floor"), "sand vs wood")
	au.free()

func test_missing_sounds_are_skipped_gracefully() -> void:
	var au := _service()
	assert_false(au.play("no_such_sound"), "unknown id is skipped")
	assert_true(au.missing.has("no_such_sound"), "unknown id reported")
	au.data["sfx"]["ghost"] = {"file": "res://assets/audio/sfx/does_not_exist.wav"}
	assert_false(au.play("ghost"), "missing file is skipped")
	assert_false(au.play("ghost"), "and skipped again without error")
	assert_true(au.missing.has("res://assets/audio/sfx/does_not_exist.wav"), "missing file reported once")
	assert_eq(au.stream(""), null, "empty path gives no stream")
	au.play_music("no_such_track")        # no crash, just silence
	au.set_ambient({"no_such_bed": 1.0})
	assert_false(au._ambient.has("no_such_bed"), "missing ambient bed not created")
	# a real sound still plays (flat voice, no world in unit tests)
	assert_true(au.play("ui_click"), "known sound plays")
	assert_false(au.play("ui_click"), "same id inside its gap is not replayed (no spam)")
	AudioService.ui("ui_open")            # static helper works while a service exists
	au.free()
	AudioService.ui("ui_open")            # ... and does nothing when none exists

func test_voice_budget_and_spam_guard() -> void:
	var au := _service()
	assert_eq(au._flat.size(), AudioService.FLAT_VOICES, "fixed flat voice pool")
	assert_eq(au._music.size(), 2, "two music players (crossfade)")
	assert_true(AudioService.WORLD_VOICES <= 8, "small world voice budget (mobile)")
	var n := 0
	for i in 20:
		if au.play("hit_sword"):
			n += 1
	assert_eq(n, 1, "the same sound requested 20 times in one frame plays once")
	assert_true(au.play("step_grass", Vector2.INF, 0.0, "step:1"), "footstep of one walker")
	assert_true(au.play("step_grass", Vector2.INF, 0.0, "step:2"), "a second walker has its own gap")
	assert_false(au.play("step_grass", Vector2.INF, 0.0, "step:1"), "the first walker's next step is too soon")
	assert_true(au._pick(au._flat) != null, "a voice is always available (oldest one is reused)")
	au.free()

func test_buses_exist() -> void:
	AudioService.ensure_buses()
	for b in AudioService.BUSES:
		var i := AudioServer.get_bus_index(b)
		assert_true(i > 0, "bus %s exists" % b)
		assert_eq(AudioServer.get_bus_send(i), &"Master", "bus %s sends to Master" % b)

func test_volume_prefs_round_trip() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))
	# other sections of the same prefs file survive
	var c := ConfigFile.new()
	c.set_value("ui", "hud", "pc")
	c.save(PREFS)
	var au := _service()
	au.load_prefs(PREFS)
	assert_near(float(au.volumes["Music"]), float(AudioService.DEFAULT_VOLUME["Music"]), 0.001, "defaults without saved values")
	au.set_volume("Music", 0.3)
	au.set_volume("SFX", 0.9)
	au.set_volume("UI", 0.0)
	au.set_volume("Ambient", 1.7)          # clamped
	au.set_muted(true)
	au.save_prefs()
	au.free()
	var b := _service()
	b.load_prefs(PREFS)
	assert_near(float(b.volumes["Music"]), 0.3, 0.001, "music volume")
	assert_near(float(b.volumes["SFX"]), 0.9, 0.001, "sfx volume")
	assert_near(float(b.volumes["UI"]), 0.0, 0.001, "ui volume")
	assert_near(float(b.volumes["Ambient"]), 1.0, 0.001, "clamped volume")
	assert_true(b.muted, "mute saved")
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index("Master")), "mute applied to Master")
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index("UI")), "zero volume mutes its bus")
	assert_near(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")), linear_to_db(0.3), 0.01, "bus volume applied")
	var c2 := ConfigFile.new()
	c2.load(PREFS)
	assert_eq(str(c2.get_value("ui", "hud", "")), "pc", "other prefs kept")
	b.set_muted(false)
	b.set_volume("UI", 0.7)
	b.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))
	var restore := AudioService.new()      # leave the buses unmuted for other tests
	restore.apply_volumes()
	restore.free()

func test_area_mapping() -> void:
	var au := _service()
	assert_eq(au.area_of("town"), "town", "town")
	assert_eq(au.area_of("mossy_cave"), "cave", "cave from area_type")
	assert_eq(au.area_of("frostfen_reach"), "snow", "snow override")
	assert_eq(au.area_of("sunscar_wastes"), "desert", "desert override")
	assert_eq(au.area_of("orc_lair"), "boss", "boss lair")
	assert_eq(str(au.data["areas"]["hunt"]["music"]), "forest", "hunting grounds play the forest theme")
	au.free()

func test_creature_sizes() -> void:
	var au := _service()
	assert_eq(au.creature_size({"s": "rat", "sz": 16}), "small", "rat is small")
	assert_eq(au.creature_size({"s": "orc", "sz": 16}), "medium", "orc is medium")
	assert_eq(au.creature_size({"s": "orc_chief", "sz": 32, "boss": true}), "large", "boss is large")
	au.free()
