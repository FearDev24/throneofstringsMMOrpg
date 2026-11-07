extends "res://tests/e2e/e2e_driver.gd"
## The Ashfall Peaks, part 3 (D-128): the Sunken Forge played through the real client. The Forge
## Gate in the Magma Depths (shut, then open with the forgemark), every hall, the ledger, the
## Bellows Song (a wrong order first), the Quenching Rite, the Heart Gate, the Heart Seal, the
## lever, the Forgelord's hall and its molten slag; screenshots for the wiki guide.
##   .\tools\e2e_run.ps1 -Data e2e_forge -Fresh -Runs "forge=dev:pw123456:Bram" -Script "res://tests/e2e/forge_e2e.gd"

const F := "sunken_forge"

func expect(x: int, y: int, part: String, name: String, shot_name := "") -> String:
	var ans := await use(x, y, 20)
	var tries := 0
	while ans.contains("heat of a fight") and tries < 20:
		await gm("/kill 8")
		await sleep(1.0)
		ans = await use(x, y, 20)
		tries += 1
	check(name, ans != "" and (part == "" or ans.contains(part)), "answer: " + ans)
	if shot_name != "":
		await frames(8)
		shot(shot_name)
	return ans

func goto_quiet(x: int, y: int, map_id: String, shot_name := "") -> bool:
	var ok := await travel(x, y, map_id)
	await gm("/kill 10")
	await sleep(0.8)
	if shot_name != "":
		shot(shot_name)
	return ok

func run() -> void:
	await gm("/level 60")
	await gm("/god on")
	# ---- the Forge Gate in the Magma Depths
	check("travel to the Forge Gate", await goto_quiet(76, 30, "magma_depths", "01_forge_gate"))
	var ans := await use(78, 30, 12)
	check("the gate is shut without the forgemark (points at Tamsin)", ans.contains("Tamsin") and gc.state.map_id == "magma_depths", ans)
	await gm("/quest forge_mark")
	var tries := 0
	while gc.state.map_id != F and tries < 30:          # a gate does not open in the heat of a fight (about a minute)
		await gm("/kill 10")
		await sleep(2.5)
		tap(78, 30)
		await sleep(1.5)
		tries += 1
	check("through the Forge Gate with the forgemark", await wait(func(): return gc.state.map_id == F, 10, "enter the forge"))
	await frames(20)
	shot("02_entrance")
	await expect(44, 46, "FOUNDRY", "the ledger's first half names the Foundry and the West", "03_ledger")
	await expect(36, 46, "Quench Hall", "the smith's warning")
	await close_read()
	# ---- the Foundry and the Bellows Song (a wrong order first)
	check("the Foundry", await goto_quiet(40, 39, F, "04_foundry"))
	await expect(30, 32, "Foundry", "Foundry bellows (verse 1)")
	check("the east gallery", await goto_quiet(73, 17, F))
	await expect(75, 16, "start again", "east bellows out of order: the song starts over", "05_wrong_bellows")
	check("back to the Foundry", await goto_quiet(31, 34, F))
	await expect(30, 32, "Foundry", "Foundry bellows again")
	check("the west gallery", await goto_quiet(7, 17, F, "06_west_gallery"))
	await expect(5, 16, "west", "west bellows (verse 2)")
	check("the east gallery again", await goto_quiet(73, 17, F, "07_east_gallery"))
	await expect(75, 16, "east", "east bellows (verse 3)")
	check("the Quench Hall", await goto_quiet(36, 26, F, "08_quench_hall"))
	await expect(46, 27, "QUENCH", "the ledger's second half")
	await close_read()
	await expect(34, 27, "together", "Quench bellows: the Bellows Song is sung", "09_song_done")
	# ---- the Quenching Rite
	await expect(40, 18, "", "the altar refuses an empty hand")
	await gm("/give slag_ingot 3")
	await gm("/give ember_essence 3")
	await gm("/give basalt_core 2")
	await expect(40, 18, "hisses", "the Quenching Rite is done", "10_quench_done")
	check("the ingredients were taken", count("slag_ingot") == 0 and count("ember_essence") == 0)
	# ---- the Heart Gate and the Heart Seal
	check("the upper gallery", await goto_quiet(40, 11, F))
	tap(40, 9)
	check("through the Heart Gate", await wait(func(): return me().y <= 8, 8, "past the gate"))
	await gm("/kill 12")
	await sleep(0.8)
	shot("11_heart_hall")
	check("to the Heart Seal", await walk_to(54, 5, 1, 30))
	await expect(56, 5, "", "the Heart Seal opens")
	check("in the lever room", await wait(func(): return me().x >= 57, 8, "past the seal"))
	await walk_to(66, 6, 0, 20)
	await frames(10)
	shot("12_lever_room")
	# ---- the lever and the Forgelord's hall
	check("on the first plate", await walk_to(73, 5, 0, 20))
	await use(74, 5, 12)
	check("into the Forgelord's hall", await wait(func(): return gc.state.map_id == "forgelord_lair", 15, "enter the hall"))
	await sleep(1.5)
	shot("13_forgelord")
	var boss := 0
	for e in gc.state.entities.values():
		if str(e.get("n", "")) == "Forgelord":
			boss = int(e["id"])
	check("the Forgelord stands in its hall", boss != 0)
	await gm("/goto 10 14")
	await sleep(0.6)
	await gm("/bossskill slag_hurl")
	await sleep(0.7)
	shot("14_slag_marks")
	var marks: int = gc.world.boss_marks.size()
	check("the slag hurl is marked first (%d marks)" % marks, marks > 0)
	await sleep(1.6)
	var pools = gc.world.floor_fx.get_node_or_null("BossPools")
	check("molten slag left on the floor", pools != null and pools.cells.size() > 0 and pools.slag.size() == pools.cells.size(),
		"%s" % ("none" if pools == null else "%d cells, %d slag" % [pools.cells.size(), pools.slag.size()]))
	shot("15_molten_slag")
	await gm("/bosshp 60")
	await sleep(3.0)
	shot("16_phase_two")
	await gm("/kill 30")
	await sleep(1.5)

func close_read() -> void:
	if gc.hud.windows.has("read"):
		gc.hud.close_window(gc.hud.windows["read"])
	await frames(4)
