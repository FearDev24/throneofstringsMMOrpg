extends "res://tests/e2e/cosmetic_e2e.gd"
## Wings anatomy review (D-092): the corrected Herald's and Abyss wings recorded in the real
## client on a LAB scratch server (--cosmetics-lab, prototypes, test only). Phases:
##   w_a  Bram, warrior look (its walk frames lift the torso a pixel: the roots must follow):
##        Herald's wings opening, standing in the four facings, walking each way, turning
##        mid-animation, closing; the Abyss wings' 10 s manifestation facing front, back and
##        side; zoom 2x and 1x.
##   w_b  Lyra, another outfit with the same Herald's wings beside Bram (two characters, two
##        looks), recording both from her client.
## Every burst saves frames + the followed character's screen position (crops and the
## annotated anchoring boards are made from them).

const ARAUTO := "lab_asas_do_arauto"
const ABISMO := "lab_asas_do_abismo"

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--e2e-phase="):
			phase = a.get_slice("=", 1)
	say("phase " + phase + " as " + str(gc.state.me.get("name", "")))
	match phase:
		"w_a": await _w_a()
		"w_b": await _w_b()
		"w_alt": await _w_alt()
		"w_sil": await _w_sil()
		_: check("known phase", false, phase)

## Silhouette review: candidate A and the two silhouette proposals (p1 compact, p2 majestic) in
## the same situations: opening, four facings, four walks, a quick change of direction, closing,
## zoom 1x, and four outfits of different silhouettes.
func _w_sil() -> void:
	await gm("/level 80")
	await gm("/outfit all")
	await gm("/cosmetic all")
	await travel(40, 33, "town")
	var me_id: int = gc.state.player_id
	for key in ["a", "p1", "p2"]:
		var id: String = "lab_asas_do_arauto_raiz_a" if key == "a" else "lab_asas_do_arauto_" + str(key)
		gc.send({"t": Proto.C_OUTFIT_SET, "o": "huntsman", "a": 0, "c": [0, 0]})
		await wait(func(): return str(_my_entity().get("of", "")) == "huntsman", 6, "huntsman")
		await set_zoom(2)
		await travel(40, 33, "town")
		await face(3)
		check("%s worn" % key, await equip(id))
		await burst("sil_%s_abertura" % key, 22, 0.02, me_id)
		await sleep(0.6)
		for f in [[3, "frente"], [1, "costas"], [2, "direita"], [4, "esquerda"]]:
			await face(int(f[0]))
			await burst("sil_%s_parado_%s" % [key, f[1]], 14, 0.03, me_id)
		var home := me()
		# the west walk starts 3 tiles east and comes home: tapping west of home hits Captain Brannoc
		for w in [[Vector2i.ZERO, Vector2i(3, 0), "direita"], [Vector2i.ZERO, Vector2i(0, -3), "cima"], [Vector2i(3, 0), Vector2i.ZERO, "esquerda"], [Vector2i.ZERO, Vector2i(0, 3), "baixo"]]:
			var from: Vector2i = home + w[0]
			await travel(from.x, from.y, "town")
			var to: Vector2i = home + w[1]
			await close_windows()
			tap(to.x, to.y)
			await sleep(0.05)
			await burst("sil_%s_andando_%s" % [key, w[2]], 16, 0.02, me_id)
			check("%s walks %s" % [key, w[2]], await wait(func(): return me() == to, 6, "walk"))
		await travel(home.x, home.y, "town")
		await close_windows()
		tap(me().x + 2, me().y)
		await sleep(0.2)
		tap(me().x + 1, me().y - 2)
		await burst("sil_%s_virando" % key, 26, 0.02, me_id)
		await sleep(1.0)
		await travel(home.x, home.y, "town")
		await face(1)
		await sleep(0.4)
		gc.send({"t": Proto.C_COSMETIC_SET, "id": ""})
		await burst("sil_%s_recolhendo_costas" % key, 18, 0.02, me_id)
		await set_zoom(1)
		check("%s worn again" % key, await equip(id))
		await sleep(1.2)
		for f in [[3, "frente"], [1, "costas"], [2, "direita"]]:
			await face(int(f[0]))
			await burst("sil_%s_z1_%s" % [key, f[1]], 10, 0.03, me_id)
		await set_zoom(2)
		for o in ["warrior", "mage", "cleric", "herald"]:
			gc.send({"t": Proto.C_OUTFIT_SET, "o": o, "a": 0, "c": [0, 0]})
			check("%s on %s" % [key, o], await wait(func(): return str(_my_entity().get("of", "")) == o, 6, o))
			await sleep(0.3)
			for f in [[3, "frente"], [1, "costas"], [2, "direita"]]:
				await face(int(f[0]))
				await burst("sil_%s_%s_%s" % [key, o, f[1]], 4, 0.05, me_id)
		gc.send({"t": Proto.C_COSMETIC_SET, "id": ""})
		await sleep(1.0)
	await set_zoom(2)

func set_zoom(z: int) -> void:
	gc.map_zoom_pref = float(z)
	gc._apply_scale()
	if gc.hud:
		gc.hud._layout()
	gc._place_world()
	await frames(20)
	say("ZOOM %d (map_zoom %.2f)" % [z, gc.map_zoom])

func face(d: int) -> void:              # 1 up, 2 right, 3 down, 4 left (Shift + direction)
	gc.send({"t": Proto.C_TURN, "d": d})
	await sleep(0.5)

## Closes any window a tap may have opened (a player's actions), so the next taps reach the map.
func close_windows() -> void:
	for w in gc.hud.windows.values():
		if is_instance_valid(w):
			gc.hud.close_window(w)
	await frames(4)

func equip(id: String) -> bool:
	gc.send({"t": Proto.C_COSMETIC_SET, "id": id})
	return await wait(func(): return str(_my_entity().get("cfx", "")) == id, 6, "cfx " + id)

func _w_a() -> void:
	await gm("/level 80")
	await gm("/outfit all")
	await gm("/cosmetic " + ARAUTO)
	await gm("/cosmetic " + ABISMO)
	await travel(40, 33, "town")
	gc.send({"t": Proto.C_OUTFIT_SET, "o": "warrior", "a": 0, "c": [0, 0]})
	check("warrior look (torso lifts on walk frames)", await wait(func(): return str(_my_entity().get("of", "")) == "warrior", 6, "warrior"))
	await set_zoom(2)
	var me_id: int = gc.state.player_id
	await face(3)
	say("SIGNAL ready")
	# 7 opening
	check("Herald's wings worn", await equip(ARAUTO))
	await burst("z2_arauto_abertura", 22, 0.02, me_id)
	await sleep(0.8)
	# 1-4 standing, the four facings
	for f in [[3, "frente"], [1, "costas"], [2, "direita"], [4, "esquerda"]]:
		await face(int(f[0]))
		await burst("z2_arauto_parado_%s" % f[1], 16, 0.03, me_id)
		var cf = _view(me_id).cosmetic
		var b: bool = cf.back.visible
		var fr: bool = cf.front.visible
		match str(f[1]):
			"frente": check("front: the wings behind the body only", b and not fr)
			# from behind: the feathers behind the body (n_back), only the arm and the scapular
			# joints in front (n) - the layer rule of the body-cosmetic review
			"costas": check("back: feathers behind, arm and joints in front", fr and b and cf.back.texture == CosmeticFx.texture(cf.def, "_n_back") and cf.front.texture == CosmeticFx.texture(cf.def, "_n"))
			"direita": check("right: far wing behind, near wing over the back", b and fr and not cf.back.flip_h)
			"esquerda": check("left: the same, mirrored", b and fr and cf.back.flip_h)
	# 5 walking each way (3 tiles), 6 turning mid-animation
	var home := me()
	for w in [[Vector2i(3, 0), "direita"], [Vector2i(-3, 0), "esquerda"], [Vector2i(0, 3), "baixo"], [Vector2i(0, -3), "cima"]]:
		var dv: Vector2i = w[0]
		var to := me() + dv
		await close_windows()
		tap(to.x, to.y)
		await sleep(0.05)
		await burst("z2_arauto_andando_%s" % w[1], 18, 0.02, me_id)
		await wait(func(): return me() == to, 6, "walk " + str(w[1]))
	await close_windows()
	tap(me().x + 2, me().y)
	await sleep(0.2)
	tap(me().x + 1, me().y - 2)
	await burst("z2_arauto_virando", 26, 0.02, me_id)
	await sleep(1.0)
	await travel(home.x, home.y, "town")
	await face(3)
	await sleep(0.5)
	say("SIGNAL pair")
	await sleep(12.0)                    # Lyra comes and records the two of them
	# 8 closing (taken off: the exit phase folds them)
	gc.send({"t": Proto.C_COSMETIC_SET, "id": ""})
	await burst("z2_arauto_recolhendo", 18, 0.02, me_id)
	check("taken off", str(_my_entity().get("cfx", "x")) == "")
	# the Abyss wings: one manifestation per facing (10 s out of combat each)
	check("Abyss wings worn", await equip(ABISMO))
	for f in [[3, "frente"], [1, "costas"], [2, "direita"]]:
		await face(int(f[0]))
		var vv = _view(me_id)
		var ok := await wait(func(): return vv.cosmetic != null and vv.cosmetic.cycle != null and vv.cosmetic.cycle.playing(), 16, "abyss manifestation")
		check("Abyss wings manifest (%s)" % f[1], ok)
		await burst("z2_abismo_%s" % f[1], 50, 0.02, me_id)
	# zoom 1x: the Herald's wings standing front and side, walking
	await set_zoom(1)
	check("Herald's wings again", await equip(ARAUTO))
	await sleep(1.0)
	for f in [[3, "frente"], [2, "direita"], [1, "costas"]]:
		await face(int(f[0]))
		await burst("z1_arauto_parado_%s" % f[1], 12, 0.03, me_id)
	var to2 := me() + Vector2i(3, 0)
	await close_windows()
	tap(to2.x, to2.y)
	await sleep(0.05)
	await burst("z1_arauto_andando", 18, 0.02, me_id)
	await wait(func(): return me() == to2, 6, "walk at 1x")
	await set_zoom(2)
	say("SIGNAL done")
	await sleep(4.0)

func _w_b() -> void:
	await gm("/level 80")
	await gm("/outfit all")
	await gm("/cosmetic " + ARAUTO)
	await travel(32, 31, "town")                # out of Bram's way while he walks
	gc.send({"t": Proto.C_OUTFIT_SET, "o": "herald", "a": 0, "c": [0, 0]})
	check("another look: the Herald outfit", await wait(func(): return str(_my_entity().get("of", "")) == "herald", 6, "herald"))
	check("the same Herald's wings", await equip(ARAUTO))
	await set_zoom(2)
	# wait for Bram's wings, then stand beside him when he is back home
	var a_id := [0]
	await wait(func():
		for eid in gc.state.entities:
			var e: Dictionary = gc.state.entities[eid]
			if str(e.get("k", "")) == "p" and int(eid) != gc.state.player_id and str(e.get("cfx", "")) == ARAUTO:
				a_id[0] = int(eid)
				return true
		return false, 120, "Bram's wings")
	# Bram ends his walks up at row 31 or above, then goes home to (40, 33): then stand beside him
	await wait(func():
		var e: Dictionary = gc.state.entities.get(a_id[0], {})
		return int(e.get("y", 99)) <= 31, 150, "Bram's last walk")
	await wait(func():
		var e: Dictionary = gc.state.entities.get(a_id[0], {})
		return int(e.get("x", 0)) == 40 and int(e.get("y", 0)) == 33, 60, "Bram at home")
	await sleep(1.0)
	await travel(42, 33, "town")
	await wait(func(): return me() == Vector2i(42, 33), 8, "beside Bram")
	await face(3)
	await sleep(0.6)
	check("two characters, two looks, the same wings", str(gc.state.entities.get(a_id[0], {}).get("of", "")) != str(_my_entity().get("of", "")))
	await burst("z2_dois_personagens", 22, 0.03, gc.state.player_id)
	await face(2)
	await burst("z2_dois_personagens_lado", 16, 0.03, gc.state.player_id)
	await sleep(2.0)
	# Bram's Abyss wings seen from here
	var ok := await wait(func():
		var vv = _view(a_id[0])
		return vv != null and vv.cosmetic != null and vv.cosmetic.cycle != null and vv.cosmetic.cycle.playing(), 40, "Bram's abyss wings")
	check("sees Bram's Abyss wings", ok)
	await burst("z2_abismo_visto_por_lyra", 40, 0.02, a_id[0])

## The three root alternatives of the Herald's Wings (final pass), each in the four facings,
## opening, walking both ways, closing, at zoom 2x and 1x.
func _w_alt() -> void:
	await gm("/level 80")
	await gm("/outfit all")
	await gm("/cosmetic all")
	await travel(40, 33, "town")
	gc.send({"t": Proto.C_OUTFIT_SET, "o": "huntsman", "a": 0, "c": [0, 0]})
	await wait(func(): return str(_my_entity().get("of", "")) == "huntsman", 6, "huntsman")
	var me_id: int = gc.state.player_id
	for key in ["a", "b", "c"]:
		var id: String = "lab_asas_do_arauto_raiz_" + str(key)
		await set_zoom(2)
		await travel(40, 33, "town")
		await face(3)
		check("root %s worn" % key, await equip(id))
		await burst("alt_%s_abertura" % key, 22, 0.02, me_id)
		await sleep(0.6)
		for f in [[3, "frente"], [1, "costas"], [2, "direita"], [4, "esquerda"]]:
			await face(int(f[0]))
			await burst("alt_%s_parado_%s" % [key, f[1]], 14, 0.03, me_id)
		var home := me()
		for w in [[Vector2i(3, 0), "direita"], [Vector2i(0, -3), "cima"]]:
			var to: Vector2i = home + w[0]
			await close_windows()
			tap(to.x, to.y)
			await sleep(0.05)
			await burst("alt_%s_andando_%s" % [key, w[1]], 16, 0.02, me_id)
			check("root %s walks %s" % [key, w[1]], await wait(func(): return me() == to, 6, "walk"))
			await travel(home.x, home.y, "town")
		await face(1)
		gc.send({"t": Proto.C_COSMETIC_SET, "id": ""})
		await burst("alt_%s_recolhendo_costas" % key, 18, 0.02, me_id)
		await set_zoom(1)
		check("root %s worn again" % key, await equip(id))
		await sleep(1.2)
		for f in [[1, "costas"], [2, "direita"], [3, "frente"]]:
			await face(int(f[0]))
			await burst("alt_%s_z1_%s" % [key, f[1]], 10, 0.03, me_id)
		gc.send({"t": Proto.C_COSMETIC_SET, "id": ""})
		await sleep(1.0)
	await set_zoom(2)
