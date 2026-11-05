extends TestCase
## Cosmetic effects (D-092, docs/STRINGS_COSMETIC_SELECTION_SYSTEM.md): the catalogue (only
## approved cosmetics in production; prototypes only in lab mode), the server checking every
## choice, independence from the outfit and the old addons, the save (old saves included), what
## others see (cfx, and bt = the battle lock), and the 10 s out-of-combat manifestation rule.

var tw: TestWorld
var gd: GameData
var _saved_cfg := {}

func before_each() -> void:
	tw = TestWorld.make()
	gd = tw.gs.data
	_saved_cfg = gd.cosmetics_cfg.duplicate(true)
	CosmeticCatalog.set_lab(false)
	CosmeticCatalog.reset()

func after_each() -> void:
	gd.cosmetics_cfg = _saved_cfg
	CosmeticCatalog.set_lab(false)
	CosmeticCatalog.reset()

## An approved test cosmetic injected in memory (never written to cosmetics.json).
func _approve(id: String, cat := "aura", beh := "continuous", approved := true, free := false) -> void:
	var list: Array = gd.cosmetics_cfg.get("cosmetics", [])
	list.append({"id": id, "name": "Test " + id, "category": cat, "behavior": beh, "approved": approved, "free": free,
		"w": 32, "h": 32, "anchor": [16, 31], "frames": 4, "frame_ms": 100, "layers": ["main"]})
	gd.cosmetics_cfg["cosmetics"] = list
	CosmeticCatalog.reset()

func test_production_lists_only_approved_cosmetics() -> void:
	# the approved cosmetics: the battle pass wings (D-094, from a pass token) and the six of the
	# PC Store (D-103, bought with Spools); nothing else
	var ids: Array = CosmeticCatalog.all().map(func(d): return str(d["id"]))
	ids.sort()
	assert_eq(ids, ["ancestral_wolf", "crimson_avatar", "forest_spirit", "herald_wings", "pass_wings_angel",
		"pass_wings_ashen", "pass_wings_demon", "phantom_sentinel", "string_guardian"], "only the pass wings (beta and season 1, D-118) and the Store six are approved")
	for e in GameData.get_instance().cosmetics_cfg.get("cosmetics", []):
		if bool(e.get("approved", false)):
			assert_true(str(e.get("source", "")) in ["battle_pass", "store"], "%s comes from the battle pass or the Store" % e["id"])
	assert_false(CosmeticCatalog.lab, "lab mode is off by default")
	assert_false(CosmeticCatalog.exists("lab_asas_do_arauto"), "prototypes are not production items")
	_approve("test_unapproved", "aura", "continuous", false)
	assert_false(CosmeticCatalog.exists("test_unapproved"), "an entry without approved: true is ignored")
	_approve("test_halo")
	assert_true(CosmeticCatalog.exists("test_halo"), "an approved entry is listed")
	assert_eq(str(CosmeticCatalog.get_def("test_halo")["behavior"]), "continuous")

func test_categories_and_behaviours_are_separate() -> void:
	CosmeticCatalog.set_lab(true)
	var arauto := CosmeticCatalog.get_def("lab_asas_do_arauto")
	var abismo := CosmeticCatalog.get_def("lab_asas_do_abismo")
	var lobo := CosmeticCatalog.get_def("lab_lobo_ancestral")
	var coroa := CosmeticCatalog.get_def("lab_coroa_espectral")
	assert_eq(str(arauto["category"]), "wings")
	assert_eq(str(arauto["behavior"]), "continuous", "permanent wings")
	assert_eq(str(abismo["category"]), "wings", "the same category...")
	assert_eq(str(abismo["behavior"]), "periodic_out_of_combat", "...another behaviour")
	assert_eq(str(lobo["category"]), "spirit")
	assert_eq(str(lobo["behavior"]), "periodic_out_of_combat")
	assert_eq(str(coroa["behavior"]), "continuous")
	assert_eq(CosmeticCatalog.interval_s(), 10.0, "one manifestation every 10 s")

func test_none_by_default_and_on_the_net() -> void:
	var p := tw.spawn_player("Plain", "warrior", "town", Vector2i(-1, -1), 5)
	assert_eq(p.cosmetic, "", "a new character wears no cosmetic")
	var ns := p.net_state()
	assert_eq(str(ns["cfx"]), "", "others are told: none")
	assert_false(bool(ns["bt"]), "not in combat")
	tw.send(p, {"t": Proto.C_COSMETIC_GET})
	var m = tw.last(p, Proto.S_COSMETICS)
	assert_true(m != null, "the client gets the list")
	assert_eq(m["owned"], [], "nothing owned")
	assert_eq(str(m["equipped"]), "")
	assert_false(bool(m["lab"]))

func test_the_server_never_trusts_the_id() -> void:
	var p := tw.spawn_player("Sneaky", "warrior", "town", Vector2i(-1, -1), 5)
	for bad in ["../../etc", "LAB_X", 42, "x".repeat(80), "lab_asas_do_arauto", "made_up"]:
		tw.advance(500)
		tw.send(p, {"t": Proto.C_COSMETIC_SET, "id": bad})
		assert_eq(p.cosmetic, "", "refused: %s" % str(bad))
	_approve("test_wings", "wings")
	tw.advance(500)
	tw.send(p, {"t": Proto.C_COSMETIC_SET, "id": "test_wings"})
	assert_eq(p.cosmetic, "", "a real cosmetic, but locked: refused")
	tw.gs.cosmetics.unlock(p, "test_wings")
	tw.advance(500)
	tw.send(p, {"t": Proto.C_COSMETIC_SET, "id": "test_wings"})
	assert_eq(p.cosmetic, "test_wings", "owned: worn")
	assert_eq(str(p.net_state()["cfx"]), "test_wings", "others see it")
	tw.advance(500)
	tw.send(p, {"t": Proto.C_COSMETIC_SET, "id": ""})
	assert_eq(p.cosmetic, "", "None takes it off")
	assert_eq(str(p.net_state()["cfx"]), "", "and others see it gone")

func test_changes_are_throttled() -> void:
	var p := tw.spawn_player("Fidget", "warrior", "town", Vector2i(-1, -1), 5)
	_approve("test_a")
	tw.gs.cosmetics.unlock(p, "test_a", false)
	tw.send(p, {"t": Proto.C_COSMETIC_SET, "id": "test_a"})
	tw.send(p, {"t": Proto.C_COSMETIC_SET, "id": ""})
	assert_eq(p.cosmetic, "test_a", "the second change came too soon")
	tw.advance(500)
	tw.send(p, {"t": Proto.C_COSMETIC_SET, "id": ""})
	assert_eq(p.cosmetic, "")

func test_outfit_and_cosmetic_are_independent_and_addons_untouched() -> void:
	var p := tw.spawn_player("Twofold", "warrior", "town", Vector2i(-1, -1), 5)
	tw.gs.outfits.unlock(p, "huntsman", 1)
	var addons_before := p.outfits.duplicate()
	_approve("test_halo")
	tw.gs.cosmetics.unlock(p, "test_halo", false)
	tw.send(p, {"t": Proto.C_COSMETIC_SET, "id": "test_halo"})
	tw.send(p, {"t": Proto.C_OUTFIT_SET, "o": "mage", "a": 0, "c": [3, 4]})
	assert_eq(p.cosmetic, "test_halo", "a new outfit keeps the cosmetic")
	assert_eq(p.sprite, "mage")
	var look := p.outfit_look.duplicate(true)
	tw.advance(500)
	tw.send(p, {"t": Proto.C_COSMETIC_SET, "id": ""})
	assert_eq(p.outfit_look, look, "taking the cosmetic off leaves the outfit and colours alone")
	assert_eq(p.sprite, "mage")
	assert_eq(p.outfits, addons_before, "the old addon data is never touched")
	var rec := p.to_record()
	assert_true(rec.has("cosmetics") and rec.has("cosmetic"), "own save fields")
	assert_eq(rec["outfits"], addons_before, "not stored in the addon fields")

func test_saved_and_loaded_and_old_saves_are_safe() -> void:
	var p := tw.spawn_player("Keeper", "warrior", "town", Vector2i(-1, -1), 5)
	_approve("test_halo")
	tw.gs.cosmetics.unlock(p, "test_halo", false)
	tw.send(p, {"t": Proto.C_COSMETIC_SET, "id": "test_halo"})
	var back := ServerPlayer.from_record(p.to_record())
	assert_eq(back.cosmetic, "test_halo", "the choice survives logout")
	assert_true(back.cosmetics.has("test_halo"), "and what was unlocked")
	# a save from before cosmetics existed
	var old := p.to_record()
	old.erase("cosmetics")
	old.erase("cosmetic")
	var o := ServerPlayer.from_record(old)
	assert_eq(o.cosmetic, "", "old save: none worn")
	assert_eq(o.cosmetics, {}, "old save: none owned")
	# a save naming something odd or no longer available falls back to None at login
	var odd := p.to_record()
	odd["cosmetic"] = "../evil"
	assert_eq(ServerPlayer.from_record(odd).cosmetic, "", "a malformed id is dropped on load")
	var gone := ServerPlayer.from_record(p.to_record())
	gd.cosmetics_cfg = _saved_cfg.duplicate(true)               # the cosmetic is withdrawn
	CosmeticCatalog.reset()
	gone.id = 9999
	tw.gs.cosmetics.apply(gone, false)
	assert_eq(gone.cosmetic, "", "no longer approved: back to None")

func test_lab_prototypes_only_in_lab_mode() -> void:
	var p := tw.spawn_player("Tester", "warrior", "town", Vector2i(-1, -1), 5)
	assert_false(tw.gs.cosmetics.unlock(p, "lab_lobo_ancestral", false), "not even a GM can give a prototype on a normal server")
	CosmeticCatalog.set_lab(true)
	assert_true(CosmeticCatalog.exists("lab_lobo_ancestral"), "the isolated lab lists them")
	assert_true(tw.gs.cosmetics.unlock(p, "lab_lobo_ancestral", false))
	tw.send(p, {"t": Proto.C_COSMETIC_SET, "id": "lab_lobo_ancestral"})
	assert_eq(p.cosmetic, "lab_lobo_ancestral")
	CosmeticCatalog.set_lab(false)
	tw.gs.cosmetics.apply(p, false)
	assert_eq(p.cosmetic, "", "outside the lab a prototype falls back to None")

func test_bt_follows_the_real_battle_lock() -> void:
	var p := tw.spawn_player("Fighter", "warrior", "town", Vector2i(-1, -1), 5)
	assert_false(bool(p.net_state()["bt"]))
	tw.gs.combat.mark_battle(p)
	assert_true(bool(p.net_state()["bt"]), "damage dealt or taken locks battle: others are told")
	tw.advance(gd.combat.battle_lock_ms + 200)
	assert_false(bool(p.net_state()["bt"]), "the lock runs out: out of combat again")

func test_ten_seconds_out_of_combat_only_with_nothing_queued() -> void:
	var c := CosmeticCycle.new(10.0, 2.0, 0.0)
	var t := 0.0
	var started := []
	for i in 600:                                  # 30 s out of combat, 50 ms steps
		var was := c.playing()
		c.step(0.05, false)
		if c.playing() and not was:
			started.append(snappedf(t, 0.05))
		t += 0.05
	assert_eq(started.size(), 2, "every 10 s plus its 2 s animation: at 10 s and 22 s")
	assert_near(float(started[0]), 9.95, 0.11)
	# combat cuts it at once and stops the count; nothing queues
	var d := CosmeticCycle.new(10.0, 2.0, 0.0)
	for i in 205:
		d.step(0.05, false)
	assert_true(d.playing(), "playing at 10.2 s")
	assert_eq(d.step(0.05, true), -1.0, "combat hides it at once")
	assert_false(d.playing())
	for i in 1200:                                 # 60 s of combat
		d.step(0.05, true)
	var fired := 0
	for i in 190:                                  # 9.5 s after combat: nothing yet
		var was := d.playing()
		d.step(0.05, false)
		if d.playing() and not was:
			fired += 1
	assert_eq(fired, 0, "leaving combat restarts the 10 s: no backlog fires")
	for i in 20:
		d.step(0.05, false)
	assert_true(d.playing(), "and after 10 s out of combat it plays once")

func test_the_screen_limit_puts_a_start_off_without_doubling() -> void:
	var c := CosmeticCycle.new(10.0, 2.0, 0.0)
	for i in 199:
		c.step(0.05, false)
	assert_eq(c.step(0.1, false, false), -1.0, "the screen is full: it waits")
	assert_false(c.playing())
	c.step(0.25, false, false)
	assert_false(c.playing(), "still full")
	c.step(0.3, false, true)
	assert_true(c.playing(), "a slot frees: it plays, once")

func test_wings_join_the_back_in_every_facing() -> void:
	# D-092 wings review: per-facing sheets and anatomical attachment points (the shoulder
	# blades, body row 9 or lower: never the head, rows 0-8)
	CosmeticCatalog.set_lab(true)
	var man = DefUtil.load_json(CosmeticCatalog.LAB_MANIFEST)
	for fid in ["asas_do_arauto", "asas_do_abismo"]:
		var d := CosmeticCatalog.get_def("lab_" + fid)
		var views: Dictionary = d["views"]
		for f in ["s", "n", "e"]:
			assert_true(views.has(f), "%s has a %s view" % [fid, f])
			for slot in ["back", "front"]:
				var key := str(views[f].get(slot, ""))
				if key != "":
					var path: String = str(d["dir"]) + str(d["sheet"]) + ("" if key == "main" else "_" + key) + ".png"
					assert_true(FileAccess.file_exists(path), "%s sheet exists: %s" % [fid, path])
		assert_eq(str(views["n"].get("front", "")), "n", "%s: from behind, its own back-view sheet in front of the body" % fid)
		assert_eq(str(views["e"].get("front", "")), "side_front", "%s: from the side, the near wing over the back" % fid)
		var att: Dictionary = man[fid]["attach"]
		for k in att:
			var pts: Array = att[k] if att[k][0] is Array else [att[k]]
			for p in pts:
				assert_true(int(p[1]) >= 8 and int(p[1]) <= 10, "%s %s attaches at the shoulder blades (row %d)" % [fid, k, int(p[1])])

func test_wing_roots_follow_the_torso_on_walk_frames() -> void:
	# some sheets lift the upper body a pixel on their walk frames: the roots must follow it
	var warrior: Texture2D = load("res://assets/characters/warrior_s.png")
	var herald: Texture2D = load("res://assets/characters/outfit_herald_s.png")
	assert_eq(CosmeticFx.torso_shift(warrior, 0), 0)
	assert_eq(CosmeticFx.torso_shift(warrior, 1), -1, "the warrior's walk frame lifts the torso")
	assert_eq(CosmeticFx.torso_shift(warrior, 2), -1)
	assert_eq(CosmeticFx.torso_shift(herald, 1), 0, "the herald's does not")

func test_every_cosmetic_has_an_explicit_layer_class_and_plan() -> void:
	# D-092 body-cosmetic layer review: one plan for the world, the preview and the lab
	CosmeticCatalog.set_lab(true)
	var expect := {"lab_asas_do_arauto": "behind_body", "lab_asas_do_abismo": "behind_body", "lab_coroa_espectral": "above_head",
		"lab_chamas_da_alma": "around_body", "lab_tecelagem_arcana": "around_body", "lab_lobo_ancestral": "manifest_behind",
		"lab_avatar_carmesim_a": "manifest_behind", "lab_guardiao_das_cordas_b": "manifest_behind"}
	for id in expect:
		assert_eq(str(CosmeticCatalog.get_def(id)["layer_class"]), str(expect[id]), id)
	for d in CosmeticCatalog.all():
		for dir in ["s", "n", "e", "w"]:
			var plan := CosmeticFx.layer_plan(d, dir)
			if d["layer_class"] == "manifest_behind":
				assert_eq(str(plan["front"]), "", "%s %s: a spirit never comes in front" % [d["id"], dir])
		if d["layer_class"] in ["around_body", "above_head"]:
			var s_plan := CosmeticFx.layer_plan(d, "s")
			var n_plan := CosmeticFx.layer_plan(d, "n")
			assert_eq(str(n_plan["front"]), str(s_plan["front"]), "%s: the halves are never swapped from behind" % d["id"])
	assert_eq(float(CosmeticFx.layer_plan(CosmeticCatalog.get_def("lab_chamas_da_alma"), "s")["body_alpha"]), CosmeticFx.FRONT_BODY_ALPHA, "an aura crosses the body faded")

func test_no_front_sheet_ever_covers_the_head() -> void:
	CosmeticCatalog.set_lab(true)
	for d in CosmeticCatalog.all():
		var hb: Array = d["head_box"]
		var W := int(d["w"])
		for dir in ["s", "n", "e"]:
			var key := str(CosmeticFx.layer_plan(d, dir)["front"])
			if key == "":
				continue
			var img := Image.load_from_file(ProjectSettings.globalize_path(str(d["dir"]) + str(d["sheet"]) + ("" if key == "main" else "_" + key) + ".png"))
			var over := 0
			for f in int(d["frames"]):
				for y in range(maxi(0, int(hb[1])), int(hb[3])):
					for x in range(int(hb[0]), int(hb[2])):
						if img.get_pixel(f * W + x, y).a > 0.0:
							over += 1
			assert_eq(over, 0, "%s %s: front pixels over the head" % [d["id"], dir])

func test_wings_cover_the_body_only_with_their_root_joints() -> void:
	CosmeticCatalog.set_lab(true)
	var man = DefUtil.load_json(CosmeticCatalog.LAB_MANIFEST)
	for id in ["lab_asas_do_arauto", "lab_asas_do_abismo", "lab_asas_do_arauto_raiz_a", "lab_asas_do_arauto_raiz_b", "lab_asas_do_arauto_raiz_c", "lab_asas_do_arauto_p1", "lab_asas_do_arauto_p2"]:
		var d := CosmeticCatalog.get_def(id)
		var jt: Array = man[str(id).trim_prefix("lab_")].get("joint", [2.6, 2.6])
		var limit := int(2.0 * ceilf(PI * float(jt[0]) * float(jt[1]))) + 6        # the two joint areas
		var W := int(d["w"])
		var ax := int(d["anchor"][0])
		var ay := int(d["anchor"][1])
		for key in ["n", "side_front"]:
			var img := Image.load_from_file(ProjectSettings.globalize_path(str(d["dir"]) + str(d["sheet"]) + "_" + key + ".png"))
			var most := 0
			for f in int(d["frames"]):
				var c := 0
				for y in range(ay - 6, ay + 1):
					for x in range(ax - 8, ax + 8):
						if img.get_pixel(f * W + x, y).a > 0.0:
							c += 1
				most = maxi(most, c)
			assert_true(most <= limit, "%s %s: at most the two joint areas over the body (%d px, limit %d)" % [id, key, most, limit])
