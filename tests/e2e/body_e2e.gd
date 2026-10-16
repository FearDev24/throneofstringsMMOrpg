extends "res://tests/e2e/wings_e2e.gd"
## Body-cosmetic layer review (D-092): every kind of body cosmetic recorded in the real client on
## a LAB scratch server (--cosmetics-lab, prototypes, test only), with the diagnostic overlay
## (CosmeticDebug) on and off. Phases:
##   b_a  Bram: for each cosmetic, standing in the four facings, walking each way, a quick
##        turn, by a wall, by an NPC, by another player, light (town) and dark (sewers); the
##        continuous ones on eight outfits; the spirits' whole sequence, and none in combat.
##   b_b  Lyra, another player beside Bram, recording him from her client (multiplayer).

const HOME := Vector2i(40, 33)                   # under the town hall wall (the wall is north)
const LYRA_AT := Vector2i(39, 32)                # beside him, out of all his walking paths
const CONT := [["asas_arauto", "lab_asas_do_arauto"], ["coroa", "lab_coroa_espectral"], ["chamas", "lab_chamas_da_alma"], ["tecelagem", "lab_tecelagem_arcana"]]
const SPIRITS := [["asas_abismo", "lab_asas_do_abismo"], ["lobo", "lab_lobo_ancestral"], ["avatar", "lab_avatar_carmesim_a"], ["guardiao", "lab_guardiao_das_cordas_a"]]
const OUTFITS := ["warrior", "archer", "mage", "cleric", "huntsman", "warden", "thread_weaver", "herald"]

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--e2e-phase="):
			phase = a.get_slice("=", 1)
	say("phase " + phase + " as " + str(gc.state.me.get("name", "")))
	match phase:
		"b_a": await _b_a()
		"b_b": await _b_b()
		"b_left": await _b_left()
		"b_pair_a": await _b_pair_a()
		"b_pair_b": await _b_pair_b()
		_: check("known phase", false, phase)

func diag(on: bool) -> void:
	CosmeticDebug.enabled = on
	await frames(3)

func both(name: String) -> void:            # the same moment with and without the diagnostic overlay
	await diag(true)
	await shot(name + "_diag")
	await diag(false)
	await shot(name)

func go_home() -> void:
	if gc.state.map_id != "town" or me() != HOME:
		await travel(HOME.x, HOME.y, "town")
	await face(3)

func walk_each_way(tag: String, me_id: int) -> void:
	# west only two tiles: Captain Brannoc wanders round (36, 34) and a tap on him opens his talk
	for w in [[Vector2i(3, 0), "direita"], [Vector2i(-2, 0), "esquerda"], [Vector2i(0, 3), "baixo"], [Vector2i(0, -3), "cima"]]:
		await go_home()
		var to: Vector2i = HOME + w[0]
		await close_windows()
		tap(to.x, to.y)
		await sleep(0.05)
		await burst("%s_andando_%s" % [tag, w[1]], 16, 0.02, me_id)
		check("%s walks %s" % [tag, w[1]], await wait(func(): return me() == to, 6, "walk"))

func spirit_cycle(tag: String, me_id: int, name: String) -> bool:
	var v = _view(me_id)
	var ok := await wait(func(): return v != null and v.cosmetic != null and v.cosmetic.cycle != null and v.cosmetic.cycle.playing(), 16, tag + " manifestation")
	if ok:
		await burst("%s_%s" % [tag, name], 45, 0.02, me_id)
	return ok

func _b_a() -> void:
	await gm("/level 80")
	await gm("/outfit all")
	await gm("/cosmetic all")
	await go_home()
	gc.send({"t": Proto.C_OUTFIT_SET, "o": "warrior", "a": 0, "c": [0, 0]})
	await wait(func(): return str(_my_entity().get("of", "")) == "warrior", 6, "warrior")
	await set_zoom(2)
	var me_id: int = gc.state.player_id
	# ---- continuous cosmetics: wings, halo, auras
	for c in CONT:
		var tag: String = c[0]
		await go_home()
		check("%s worn" % tag, await equip(c[1]))
		say("SIGNAL wear %s" % c[1])
		await sleep(1.2)
		for f in [[3, "frente"], [1, "costas"], [2, "direita"], [4, "esquerda"]]:
			await face(int(f[0]))
			await both("%s_parado_%s" % [tag, f[1]])
			await burst("%s_parado_%s_anim" % [tag, f[1]], 10, 0.04, me_id)
			var cf = _view(me_id).cosmetic
			check("%s %s: front layer masked off the head" % [tag, f[1]], cf.front.material != null or not cf.front.visible)
		await walk_each_way(tag, me_id)
		await go_home()
		gc.send({"t": Proto.C_TURN, "d": 2})
		await sleep(0.1)
		gc.send({"t": Proto.C_TURN, "d": 1})
		await sleep(0.1)
		gc.send({"t": Proto.C_TURN, "d": 4})
		await sleep(0.1)
		gc.send({"t": Proto.C_TURN, "d": 3})
		await burst("%s_troca_rapida" % tag, 12, 0.03, me_id)
		await face(3)
		await both("%s_perto_da_parede" % tag)
		await face(1)
		await both("%s_perto_da_parede_costas" % tag)
		await travel(37, 34, "town")                    # beside Captain Brannoc (36, 34)
		await face(4)
		await both("%s_perto_de_npc" % tag)
		await go_home()
		await face(1)
		await both("%s_perto_de_jogador" % tag)         # Lyra stands at (39, 32)
		await travel(5, 9, "hollowmere_sewers")
		await face(3)
		await both("%s_escuro" % tag)
		await face(2)
		await burst("%s_escuro_anim" % tag, 10, 0.04, me_id)
		await go_home()
		await both("%s_claro" % tag)
		# the same cosmetic on eight outfits
		for o in OUTFITS:
			gc.send({"t": Proto.C_OUTFIT_SET, "o": o, "a": 0, "c": [0, 0]})
			await wait(func(): return str(_my_entity().get("of", "")) == o, 6, "outfit " + o)
			for f in [[3, "frente"], [2, "lado"], [1, "costas"]]:
				await face(int(f[0]))
				await diag(true)
				await shot("%s_outfit_%s_%s_diag" % [tag, o, f[1]])
				await diag(false)
				await shot("%s_outfit_%s_%s" % [tag, o, f[1]])
		gc.send({"t": Proto.C_OUTFIT_SET, "o": "warrior", "a": 0, "c": [0, 0]})
		await wait(func(): return str(_my_entity().get("of", "")) == "warrior", 6, "warrior again")
	# ---- spirits and periodic wings: whole sequences
	for c in SPIRITS:
		var tag: String = c[0]
		await go_home()
		check("%s worn" % tag, await equip(c[1]))
		say("SIGNAL wear %s" % c[1])
		await face(3)
		check("%s: manifests out of combat (front)" % tag, await spirit_cycle(tag, me_id, "sequencia_frente"))
		await face(4)
		check("%s: manifests facing left" % tag, await spirit_cycle(tag, me_id, "sequencia_esquerda"))
		await travel(37, 34, "town")
		await face(4)
		await spirit_cycle(tag, me_id, "perto_de_npc")
		await travel(5, 9, "hollowmere_sewers")
		await face(3)
		await spirit_cycle(tag, me_id, "escuro")
		var v = _view(me_id)
		await diag(true)
		await wait(func(): return v.cosmetic != null and v.cosmetic.cycle.playing(), 16, "diag cycle")
		await sleep(0.8)
		await shot("%s_diag" % tag)
		await diag(false)
	# ---- a spirit in combat: never shown while the battle lock is on
	check("wolf worn for the combat check", await equip("lab_lobo_ancestral"))
	await travel(10, 31, "greenwood")
	await ensure_chase()
	var hit := false
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < 30000 and not hit:
		var r := nearest_monster("rat", 10)
		if r.is_empty():
			await sleep(0.5)
			continue
		gc.send({"t": Proto.C_TARGET, "id": int(r["id"])})
		hit = await wait(func(): return bool(_my_entity().get("bt", false)), 8, "battle lock")
	check("in combat", hit)
	var never := true
	var until := Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < until and bool(_my_entity().get("bt", false)):
		var vv = _view(me_id)
		if vv != null and vv.cosmetic != null and vv.cosmetic.cycle.playing():
			never = false
		await frames(2)
	check("no spirit during 12 s of combat", never)
	await both("lobo_em_combate")
	await burst("lobo_em_combate_anim", 20, 0.05, me_id)
	gc.send({"t": Proto.C_TARGET, "id": 0})
	await go_home()
	say("SIGNAL done")
	await sleep(3.0)

func _b_b() -> void:
	await gm("/level 80")
	await gm("/outfit all")
	await gm("/cosmetic all")
	await travel(LYRA_AT.x, LYRA_AT.y, "town")
	gc.send({"t": Proto.C_OUTFIT_SET, "o": "herald", "a": 0, "c": [0, 0]})
	await wait(func(): return str(_my_entity().get("of", "")) == "herald", 6, "herald")
	await set_zoom(2)
	await face(3)
	var a_id := [0]
	await wait(func():
		for eid in gc.state.entities:
			var e: Dictionary = gc.state.entities[eid]
			if str(e.get("k", "")) == "p" and int(eid) != gc.state.player_id and str(e.get("n", "")) == "Bram":
				a_id[0] = int(eid)
				return true
		return false, 60, "Bram in view")
	# record Bram each time he wears another cosmetic, while he is at home beside her
	var seen := {}
	var end := Time.get_ticks_msec() + 900000
	while Time.get_ticks_msec() < end:
		var e: Dictionary = gc.state.entities.get(a_id[0], {})
		var cfx := str(e.get("cfx", ""))
		if e.is_empty():
			await sleep(0.5)
			continue
		if cfx != "" and not seen.has(cfx) and int(e.get("x", 0)) == HOME.x and int(e.get("y", 0)) == HOME.y and str(gc.state.map_id) == "town":
			seen[cfx] = true
			await sleep(0.8)
			var tag := cfx.trim_prefix("lab_")
			var vv = _view(a_id[0])
			if vv != null and vv.cosmetic != null and vv.cosmetic.cycle != null:
				await wait(func(): return vv.cosmetic.cycle.playing(), 16, "Bram's " + tag)
			await burst("lyra_ve_%s" % tag, 30, 0.03, a_id[0])
			check("Lyra sees Bram's %s" % tag, true)
			if seen.size() >= CONT.size() + SPIRITS.size():
				break
		await sleep(0.2)
	check("Lyra recorded every cosmetic of Bram", seen.size() >= CONT.size() + SPIRITS.size(), str(seen.keys()))

## The walk west alone (in b_a, Lyra stands diagonally next to the west tile and a tap there
## picks her instead of the ground): each continuous cosmetic, walking two tiles west.
func _b_left() -> void:
	await gm("/level 80")
	await gm("/cosmetic all")
	await go_home()
	gc.send({"t": Proto.C_OUTFIT_SET, "o": "warrior", "a": 0, "c": [0, 0]})
	await wait(func(): return str(_my_entity().get("of", "")) == "warrior", 6, "warrior")
	await set_zoom(2)
	var me_id: int = gc.state.player_id
	for c in CONT:
		await go_home()
		check("%s worn" % c[0], await equip(c[1]))
		await sleep(1.2)
		var to := HOME + Vector2i(-2, 0)
		await close_windows()
		tap(to.x, to.y)
		await sleep(0.05)
		await burst("%s_andando_esquerda" % c[0], 16, 0.02, me_id)
		check("%s walks esquerda" % c[0], await wait(func(): return me() == to, 6, "walk west"))

## Wings over a player behind the owner: they fade (60 %) so she stays readable.
func _b_pair_a() -> void:
	await gm("/level 80")
	await gm("/cosmetic all")
	await go_home()
	await set_zoom(2)
	check("wings worn", await equip("lab_asas_do_arauto"))
	await face(1)
	var me_id: int = gc.state.player_id
	var near := await wait(func():
		for eid in gc.state.entities:
			var e: Dictionary = gc.state.entities[eid]
			if str(e.get("n", "")) == "Lyra" and int(e.get("x", 0)) == LYRA_AT.x and int(e.get("y", 0)) == LYRA_AT.y:
				return true
		return false, 60, "Lyra behind")
	check("Lyra stands behind Bram", near)
	await sleep(1.5)
	var cf = _view(me_id).cosmetic
	check("the wings fade over the player behind (alpha %.2f)" % cf.back.modulate.a, absf(cf.back.modulate.a - 0.6) < 0.05)
	await both("asas_arauto_jogador_atras")
	await burst("asas_arauto_jogador_atras_anim", 14, 0.04, me_id)
	say("SIGNAL done")
	await sleep(3.0)

func _b_pair_b() -> void:
	await gm("/level 80")
	await travel(LYRA_AT.x, LYRA_AT.y, "town")
	gc.send({"t": Proto.C_OUTFIT_SET, "o": "herald", "a": 0, "c": [0, 0]})
	await sleep(25.0)
