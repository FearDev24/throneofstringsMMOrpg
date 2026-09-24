extends TestCase
## Client animation data (docs/ANIMATION.md): every spell and rune has an effect whose
## sheets exist, no two spells with different words look alike, pose frames exist in the
## vocation sheets, the mage's original frames are untouched and every effect colour
## comes from the DawnBringer-32 palette.

var data: GameData

func before_each() -> void:
	data = GameData.get_instance()

func test_every_spell_has_an_effect_with_existing_sheets() -> void:
	assert_gt(data.spells.size(), 80, "spells loaded")
	for sid in data.spells:
		var sd: Defs.SpellDefinition = data.spells[sid]
		var sig := SpellFx.signature(sd)
		assert_false((sig["sheets"] as Array).is_empty(), "%s has an effect" % sid)
		for sheet in sig["sheets"]:
			assert_true(AssetRegistry.has_final("effects", str(sheet)), "%s: sheet %s exists" % [sid, sheet])
		if sig.has("item"):
			assert_true(AssetRegistry.has_final("items", str(sig["item"])), "%s: conjured icon %s exists" % [sid, sig["item"]])
		if sig.has("area") and str(sig["area"]) != "":
			assert_true(data.areas.has(str(sig["area"])), "%s: area %s in areas.json" % [sid, sig["area"]])

func test_spells_with_different_words_look_different() -> void:
	var seen := {}             # signature -> words of the first spell that had it
	for sid in data.spells:
		var sd: Defs.SpellDefinition = data.spells[sid]
		var key := JSON.stringify(SpellFx.signature(sd))
		var words := sd.words if sd.words != "" else sd.id
		if seen.has(key):
			assert_eq(str(seen[key]), words, "%s looks like another spell" % sid)
		else:
			seen[key] = words

func test_elemental_identity_from_words() -> void:
	var s: Dictionary = data.spells
	assert_eq(SpellFx.tint(s["flame_wave"]), "fire")
	assert_eq(SpellFx.tint(s["conjure_frost_burst"]), "ice", "a conjure takes its rune's element")
	assert_eq(SpellFx.tint(s["sacred_light"]), "holy", "vaen sanc = holy heal")
	assert_eq(SpellFx.tint(s["rush"]), "fury", "velo kor")
	assert_eq(SpellFx.tint(s["patch_up"]), "heal")
	assert_eq(SpellFx.tier("spark", s["spark"].words), -1, "ist min = lesser")
	assert_eq(SpellFx.tier("restore", s["restore"].words), 1, "vaen dur = greater")
	assert_eq(SpellFx.tier("supreme_healing", s["supreme_healing"].words), 2, "vaen mor = supreme")
	assert_eq(SpellFx.heal_size(s["circle_of_life"]), 3, "party heal gets the column")
	assert_true(SpellFx.rune_lands(s["rune_cinder_bomb"]), "bombs burst where they land")
	assert_false(SpellFx.rune_lands(s["rune_ember_burst"]), "bursts light their SQM area instead")

func test_effect_colours_are_palette_colours() -> void:
	var pal := {}
	var f := FileAccess.open("res://art_src/palette.json", FileAccess.READ)
	var pj: Dictionary = JSON.parse_string(f.get_as_text())
	for k in pj["colors"]:
		pal[str(pj["colors"][k]).to_lower().trim_prefix("#")] = true
	for k in SpellFx.TINTS:
		assert_true(pal.has((SpellFx.TINTS[k] as Color).to_html(false)), "tint %s in palette" % k)
	for k in WorldView.DAMAGE_COLORS:
		assert_true(pal.has((WorldView.DAMAGE_COLORS[k] as Color).to_html(false)), "damage colour %s in palette" % k)

func test_vocation_sheets_have_every_pose_frame() -> void:
	for voc in ["mage", "warrior", "archer", "cleric"]:
		var tex := AssetRegistry.texture("characters", voc)
		var n := EntityView.frame_count(tex)
		assert_eq(n, 8, "%s: [idle][walk a][walk b][blink][attack a][attack b][cast a][cast b]" % voc)
		var a := EntityView.anim_for(voc)
		for key in ["walk", "idle", "attack_frames", "cast_frames"]:
			for fr in a[key]:
				assert_lt(int(fr), n, "%s %s frame %s exists" % [voc, key, fr])
		assert_false((a["cast_frames"] as Array).is_empty(), "%s has a cast pose" % voc)
		assert_eq(int(a["idle_bob_ms"]), 0, "%s: no floating/bob" % voc)
		assert_eq(int(a["walk_bob_px"]), 0, "%s: no walk bob" % voc)
	assert_eq(EntityView.frame_count(AssetRegistry.texture("objects", "fountain")), 1, "big decor is one frame")

func test_mage_original_frames_are_untouched() -> void:
	# the mage is the user's style anchor: idle + both walk frames must stay byte-identical
	var img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/characters/mage.png"))
	img.convert(Image.FORMAT_RGBA8)
	var region := img.get_region(Rect2i(0, 0, 48, 16))
	var h := HashingContext.new()
	h.start(HashingContext.HASH_MD5)
	h.update(region.get_data())
	assert_eq(h.finish().hex_encode(), "f9aab158e5956cdfe9c53dda2946e23c", "mage frames 0-2")
