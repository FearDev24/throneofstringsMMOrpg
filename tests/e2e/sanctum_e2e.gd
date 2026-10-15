extends E2EDriver
## Update 3.1.1: the swamp quest chain and the three Sanctum puzzles, played through the real
## client (tests/e2e/README.md). --e2e-phase picks the part:
##   chain1   Bram: the whole chain from Old Hesk to the Sanctum, the failing cases (no
##            materials, wrong order, closed doors), two springs and one valve, then Logout.
##   chain2   Bram again, a new client process: what was saved is back; the rest of the
##            three puzzles and the turn-in.
##   fullbag  Lyra: gathering with a full backpack loses nothing and gives nothing.
##   party_lead / party_member   Bram and Lyra: a party member who stands by when the sluices
##            are solved earns the drained stair too; before that the stair is shut for both.
##   fortress Bram: the Orc Fortress objects still answer (regression of the old interactions).

const SANCT := "matriarch_sanctum"
var phase := ""

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--e2e-phase="):
			phase = a.get_slice("=", 1)
	say("phase " + phase + " as " + str(gc.state.me.get("name", "")))
	match phase:
		"chain1": await chain1()
		"chain2": await chain2()
		"fullbag": await fullbag()
		"party_lead": await party_lead()
		"party_member": await party_member()
		"fortress": await fortress()
		_: check("known phase", false, phase)

# ---- helpers -----------------------------------------------------------------------------
func obj_at(x: int, y: int) -> int:
	for e in gc.state.entities.values():
		if str(e.get("k", "")) == "o" and int(e["x"]) == x and int(e["y"]) == y:
			return int(e["id"])
	return 0

func lit(x: int, y: int) -> bool:
	return gc.state.dungeon_lit.has(obj_at(x, y))

## Uses an object (real tap) and checks the answer contains `part`; waits out a fight first.
func expect(x: int, y: int, part: String, name: String, shot_name := "") -> String:
	var ans := await use(x, y, 20)
	var tries := 0
	while ans.contains("heat of a fight") and tries < 40:
		await sleep(2.0)
		ans = await use(x, y, 20)
		tries += 1
	check(name, ans != "" and (part == "" or ans.contains(part)), "answer: " + ans)
	if shot_name != "":
		await frames(8)
		await shot(shot_name)
	return ans

## Waits for the backpack to hold exactly `n` of `item` (the inventory update follows the notice).
func has_n(item: String, n: int) -> bool:
	var end := Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < end:
		if count(item) == n:
			return true
		await gc.get_tree().process_frame
	return false

## Money is an item that takes backpack slots (D-060): after the hunts the coins fill the bag,
## so, like a player, visit the town banker and press Change money > Deposit all.
func bank_deposit_all() -> void:
	await travel(42, 31, "town")
	var coins := count("gold_mark") + count("platinum_mark")
	if not await talk("banker"): return
	if not await press("Change money"): return
	await shot("19_banker")
	check("Deposit all at the banker (button)", await press("Deposit all"))
	check("coins left the backpack for the bank", await has_n("gold_mark", 0) and await has_n("platinum_mark", 0), "%d coin items before" % coins)
	await close_npc()

## The Quests window, as a player checks progress (it asks the server for the log; collect
## progress is counted from the backpack when the log is sent).
func open_quest_log() -> void:
	if not gc.hud.windows.has("quests"):
		gc.hud.toggle_window("quests")
	await frames(10)
	await shot("quest_log_%d" % (Time.get_ticks_msec() / 1000))
	if gc.hud.windows.has("quests"):
		gc.hud.close_window(gc.hud.windows["quests"])

func objective(qid: String, i: int) -> int:
	var q := quest(qid)
	if q.is_empty(): return -1
	return int(q["objectives"][i].get("cur", 0))

func wait_objective(qid: String, i: int, cur: int, timeout := 10.0) -> bool:
	return await wait(func(): return objective(qid, i) >= cur, timeout, "%s objective %d = %d" % [qid, i, cur])

## Hunts any of `defs` until `item` reaches `need` (real kills and Take all). `homes` are the
## spawn spots on this map: with nothing alive in sight for a few seconds it walks (GM travel)
## to the next one instead of waiting for a respawn.
func hunt_any(defs: Array, item: String, need: int, homes: Array, timeout := 900.0) -> bool:
	var end := Time.get_ticks_msec() + int(timeout * 1000.0)
	var kills := 0
	var hi := 0
	var idle := 0.0
	var map_id: String = gc.state.map_id
	while count(item) < need and Time.get_ticks_msec() < end:
		var at = null
		for d in defs:
			if not nearest_monster(d).is_empty():
				at = await kill(d)
				break
		if at == null:
			idle += 1.0
			await sleep(1.0)
			if idle >= 4.0 and homes.size() > 0:
				hi = (hi + 1) % homes.size()
				var h: Vector2i = homes[hi]
				await travel(h.x, h.y, map_id)
				idle = 0.0
			continue
		idle = 0.0
		kills += 1
		await loot_at(at)
		say("kill %d: %s %d/%d" % [kills, item, count(item), need])
		await frames(10)
	return check("hunt %s for %s" % [",".join(defs), item], count(item) >= need, "%d kills, have %d/%d" % [kills, count(item), need])

func wait_out_of_fight() -> void:
	# altars and springs refuse a character still in the heat of a fight (no_battle)
	await sleep(1.0)

# ---- chain1 ------------------------------------------------------------------------------
func chain1() -> void:
	# declared setup: the test characters' saves predate the XP rebalance and load at level 1;
	# the swamp asks for level 22-25. Only the level changes (no quest, flag or item).
	if int(gc.state.me.get("level", 1)) < 60:
		await gm("/level 80")
		await wait(func(): return int(gc.state.me.get("level", 1)) >= 80, 10, "level 80")
	# 1. Old Hesk, Frostfen
	await travel(6, 23, "frostfen_reach")
	await shot("01_hesk")
	check("accept mire_whispers at Hesk (Accept button)", await accept("hermit", "mire_whispers"))
	await shot("02_hesk_accepted")
	await close_npc()
	# 2. the wardens' camp: reach it on foot, talk to Orla, hand in, take the next one
	await travel(39, 12, "mirefen_verge")
	await walk_to(39, 8, 1)
	check("reach the wardens' camp", await wait_objective("mire_whispers", 0, 1))
	await talk("fenwarden")
	check("talk to Orla", await wait_objective("mire_whispers", 1, 1))
	await close_npc()
	check("turn in mire_whispers at Orla (Turn in button)", await turn_in("fenwarden", "mire_whispers"))
	await close_npc()
	check("accept mire_signs", await accept("fenwarden", "mire_signs"))
	await close_npc()
	# 3. the drowned stele, then spawn jelly and spore sacs from real kills
	await travel(42, 53, "mirefen_verge")
	await walk_to(42, 51, 1)                  # the stele stands on 42,49 (tapping it reads it)
	check("reach the drowned stele", await wait_objective("mire_signs", 0, 1))
	await shot("03_stele")
	await travel(27, 46, "mirefen_verge")
	await hunt_any(["spawnling"], "spawn_jelly", 6, [Vector2i(27, 44), Vector2i(22, 16), Vector2i(11, 24), Vector2i(60, 47), Vector2i(66, 31), Vector2i(57, 8)])
	await shot("04_loot_jelly")
	await travel(72, 34, "rootwood_hollow")
	await hunt_any(["sporecap"], "spore_sac", 3, [Vector2i(72, 32), Vector2i(42, 25), Vector2i(50, 54)])
	await open_quest_log()
	check("mire_signs complete in the quest log (Quests window)", await wait(func(): return bool(quest("mire_signs").get("complete", false)), 8, "mire_signs complete"))
	await travel(39, 9, "mirefen_verge")
	var jelly := count("spawn_jelly")
	var sacs := count("spore_sac")
	check("turn in mire_signs", await turn_in("fenwarden", "mire_signs"))
	check("mire_signs took 6 jelly and 3 sacs", await has_n("spawn_jelly", jelly - 6) and await has_n("spore_sac", sacs - 3), "jelly %d -> %d, sacs %d -> %d" % [jelly, count("spawn_jelly"), sacs, count("spore_sac")])
	await close_npc()
	check("accept mire_abbey", await accept("fenwarden", "mire_abbey"))
	await close_npc()
	# 4. Brother Aldren's journal (quest drop) in the Blighted Ruins plaza
	await travel(40, 30, "blighted_ruins")
	await hunt_any(["drowned_chanter", "drowned_sentry"], "aldren_journal", 1, [Vector2i(40, 28), Vector2i(46, 14), Vector2i(18, 28), Vector2i(61, 44)], 1200)
	await shot("05_journal")
	await travel(6, 23, "frostfen_reach")
	await talk("hermit")
	check("Hesk reads the journal (talk objective)", await wait_objective("mire_abbey", 1, 1))
	await close_npc()
	await travel(39, 9, "mirefen_verge")
	check("turn in mire_abbey", await turn_in("fenwarden", "mire_abbey"))
	await close_npc()
	check("accept mire_waters_open", await accept("fenwarden", "mire_waters_open"))
	await close_npc()
	# 5. relics and glands; the Sanctum Gate stays shut until the quest is handed in
	await travel(40, 30, "blighted_ruins")
	await hunt_any(["drowned_sentry", "drowned_chanter"], "abbey_relic", 3, [Vector2i(40, 32), Vector2i(40, 9), Vector2i(70, 32), Vector2i(40, 53), Vector2i(14, 22)], 1200)
	await travel(9, 9, "blighted_ruins")
	await hunt_any(["venomtongue_toad"], "venom_gland", 2, [Vector2i(9, 7), Vector2i(70, 20), Vector2i(20, 52), Vector2i(64, 52)], 900)
	await travel(72, 53, "rootwood_hollow")
	var ans := await use(72, 56, 20)
	check("Sanctum Gate shut before mire_waters_open is handed in", gc.state.map_id == "rootwood_hollow" and ans != "", "answer: " + ans)
	await shot("06_gate_shut")
	await travel(39, 9, "mirefen_verge")
	check("turn in mire_waters_open", await turn_in("fenwarden", "mire_waters_open"))
	check("the pearl seal was given", await has_n("warden_pearl_seal", 1))
	await close_npc()
	check("accept mire_heart", await accept("fenwarden", "mire_heart"))
	await close_npc()
	await bank_deposit_all()
	# 6. into the Sanctum through the real gate
	await travel(72, 53, "rootwood_hollow")
	# the gate refuses a character still in the heat of a fight (no_battle): wait it out, retry
	var gate := ""
	for tries in 40:                                  # the battle lock lasts 60 s after the last blow
		var mark := notices.size()
		tap(72, 56)
		await wait(func(): return gc.state.map_id == SANCT or notices.size() > mark, 20, "gate answers")
		if gc.state.map_id == SANCT:
			break
		gate = str(notices[mark][1]) if notices.size() > mark else ""
		say("gate refused: " + gate)
		await sleep(2.0)
	check("Sanctum Gate opens (portal)", gc.state.map_id == SANCT, gate)
	await frames(30)
	await shot("07_sanctum_entry")
	# 7. failing cases first: no materials, closed wellhead, drowned stair
	await travel(10, 23, SANCT)
	await expect(10, 21, "nothing to burn", "kiln without shells says what it needs", "08_kiln_empty")
	await expect(14, 21, "mortar is empty", "mortar without ingredients")
	await expect(18, 21, "cold and dry", "still without ingredients")
	await expect(8, 34, "None of what you carry", "sick spring without a remedy", "09_spring_no_remedy")
	await expect(18, 32, "wellhead is dry", "wellhead shut before the three springs")
	# 8. gathering: shell beds and moonreed
	await travel(6, 48, SANCT)
	await expect(6, 46, "snail shells", "shell bed gives shells", "10_gather_shells")
	check("2 shells in the backpack", await has_n("bog_snail_shell", 2), str(count("bog_snail_shell")))
	await expect(6, 46, "grow back", "shell bed is empty for a while (no double gather)")
	await travel(30, 49, SANCT)
	await expect(30, 47, "snail shells", "second shell bed")
	await expect(26, 50, "moonreed", "moonreed gives a stem", "11_gather_reed")
	await travel(6, 40, SANCT)
	await expect(6, 38, "moonreed", "second moonreed")
	# the kiln with too few shells is still refused, then makes quicklime
	await travel(10, 23, SANCT)
	await expect(10, 21, "quicklime", "kiln: 3 shells -> quicklime", "12_kiln")
	check("quicklime made, 1 shell left", await has_n("quicklime", 1) and await has_n("bog_snail_shell", 1), "%d / %d" % [count("quicklime"), count("bog_snail_shell")])
	# spore sacs and venom glands for the remedies (garden monsters)
	await travel(25, 37, SANCT)
	await hunt_any(["sporecap"], "spore_sac", 2, [Vector2i(25, 35), Vector2i(7, 43)])
	await travel(13, 46, SANCT)
	await hunt_any(["venomtongue_toad"], "venom_gland", 2, [Vector2i(13, 48), Vector2i(28, 44), Vector2i(39, 36)])
	await travel(14, 23, SANCT)
	await expect(14, 21, "bitter grey paste", "mortar: 2 sacs + reed -> sporebane paste", "13_mortar")
	await expect(18, 21, "clear, bitter draught", "still: 2 glands + reed -> antivenom", "14_still")
	# 9. two springs, cured in the right way
	await travel(8, 36, SANCT)
	await wait_out_of_fight()
	await expect(8, 34, "scalds it away", "spawn spring cured with quicklime", "15_spring_spawn")
	check("spawn spring lit for Bram", lit(8, 34))
	await travel(28, 36, SANCT)
	await wait_out_of_fight()
	await expect(28, 34, "shrivel and sink", "fungus spring cured with sporebane paste", "16_spring_fungus")
	await expect(28, 34, "runs clear for you", "a cured spring stays cured")
	# 10. one valve and the gauge, then log out
	await travel(58, 35, SANCT)
	await expect(58, 33, "Moon Sluice opens", "moon valve turns", "17_moon_valve")
	await travel(64, 49, SANCT)
	# moon open, sun still shut (its right place), root shut: two of three right
	await expect(64, 47, "near the lowest mark", "gauge reads two of three right (moon open, sun shut)", "18_gauge_one")
	# Menu > Logout; the server refuses it for 60 s after a fight (battle lock): wait, try again
	var r := false
	for tries in 12:
		gc.hud.toggle_window("menu")
		await frames(10)
		var mark := notices.size()
		r = await press("Logout")
		await wait(func(): return not gc.state.in_game or notices.size() > mark, 10, "logout answer")
		if not gc.state.in_game:
			break
		say("logout refused: %s" % (str(notices[mark][1]) if notices.size() > mark else ""))
		if gc.hud.windows.has("menu"):
			gc.hud.close_window(gc.hud.windows["menu"])
		await sleep(8.0)
	check("Logout button", r)
	check("logged out", await wait(func(): return not gc.state.in_game, 20, "logout"))

# ---- chain2 ------------------------------------------------------------------------------
func chain2() -> void:
	check("back in the Sanctum after logging in", gc.state.map_id == SANCT, gc.state.map_id)
	check("quest mire_heart still active after logout", quest_state("mire_heart") == "active")
	await frames(30)
	check("spawn spring still cured after logout", lit(8, 34))
	check("fungus spring still cured after logout", lit(28, 34))
	check("moon valve still open after logout", lit(58, 33))
	check("antivenom kept after logout", count("antivenom_draught") == 1)
	await travel(64, 49, SANCT)
	await expect(64, 47, "near the lowest mark", "gauge after logout reads the same level", "20_gauge_after_logout")
	# the stair is shut before the sluices are right
	await travel(64, 31, SANCT)
	await expect(64, 29, "Black water fills the stair", "Flooded Stair shut while the water stands", "21_stair_shut")
	# 11. the third spring and the wellhead
	await travel(18, 52, SANCT)
	await wait_out_of_fight()
	await expect(18, 50, "black thins away", "venom spring cured with antivenom", "22_spring_venom")
	await travel(18, 34, SANCT)
	await wait_out_of_fight()
	await expect(18, 32, "pearl lights up teal", "wellhead: the three springs -> waters", "23_wellhead")
	check("quest: springs purified", await wait_objective("mire_heart", 0, 1))
	# 12. the sluices: wrong states, the order rule, then the right answer
	await travel(64, 35, SANCT)
	await expect(64, 33, "Sun Sluice opens", "sun valve turned (wrong state)", "24_sun_wrong")
	await travel(64, 49, SANCT)
	await expect(64, 47, "", "gauge after a wrong valve")
	await travel(64, 35, SANCT)
	await expect(64, 33, "Sun Sluice closes", "sun valve turned back")
	await travel(58, 35, SANCT)
	await expect(58, 33, "Moon Sluice closes", "moon valve closed")
	await travel(70, 35, SANCT)
	await expect(70, 33, "Root Sluice opens", "root valve opened before the moon")
	await travel(58, 35, SANCT)
	await expect(58, 33, "Root must be the last", "right state, wrong order: the Root must be last", "25_order")
	check("sluice not solved yet", objective("mire_heart", 1) == 0)
	await travel(70, 35, SANCT)
	await expect(70, 33, "Root Sluice closes", "root closed again")
	await expect(70, 33, "sinks away", "root last: the stair drains", "26_sluice_solved")
	check("quest: sluice drained", await wait_objective("mire_heart", 1, 1))
	await expect(70, 33, "stay as they are", "solved sluices do not turn again")
	await travel(64, 49, SANCT)
	await expect(64, 47, "drained", "gauge reads dry", "27_gauge_dry")
	await travel(64, 31, SANCT)
	tap(64, 29)
	check("through the drained Flooded Stair", await wait(func(): return me().y <= 28, 15, "pass the stair"))
	await shot("28_stair_open")
	# 13. the heart: veins out of order, the cradle, the right order, the gate
	await travel(38, 22, SANCT)
	await expect(43, 18, "nothing has been laid", "brood vein dead before the cradle")
	await expect(38, 20, "start from the first vein", "stone vein first: the rite starts over", "29_vein_wrong")
	await travel(58, 25, SANCT)
	await hunt_any(["brood_keeper"], "brood_sac", 1, [Vector2i(58, 23), Vector2i(54, 12), Vector2i(72, 12)], 900)
	if count("spawn_jelly") < 2:
		await hunt_any(["brood_keeper"], "spawn_jelly", 2, [Vector2i(58, 23), Vector2i(54, 12), Vector2i(72, 12)], 900)
	await travel(34, 12, SANCT)
	await wait_out_of_fight()
	await expect(34, 10, "grow warm", "cradle: brood sac + 2 jelly", "30_cradle")
	await travel(38, 22, SANCT)
	await expect(33, 18, "(1/3)", "water vein (1/3)")
	await expect(38, 20, "(2/3)", "stone vein (2/3)")
	await expect(43, 18, "Heart Gate unlocks", "brood vein: the rite is done", "31_veins_done")
	await travel(38, 9, SANCT)
	await expect(38, 7, "unknot themselves", "Heart Gate opens", "32_heart_gate")
	check("quest: Heart Gate", await wait_objective("mire_heart", 2, 1))
	await open_quest_log()
	check("mire_heart complete (Quests window)", await wait(func(): return bool(quest("mire_heart").get("complete", false)), 8, "mire_heart complete (Quests window)"))
	await travel(39, 9, "mirefen_verge")
	check("turn in mire_heart at Orla", await turn_in("fenwarden", "mire_heart"))
	await shot("33_turn_in")
	await close_npc()

# ---- full backpack ---------------------------------------------------------------------
## Lyra with every slot taken (declared setup: GM swords and one shell). A gather that does not
## fit gives nothing and does not spend the spot; one that stacks fits; a workstation swaps its
## inputs for the result; a spring takes the remedy and frees a slot; then the same spot gives.
func fullbag() -> void:
	await travel(6, 40, SANCT)
	await gm("/give bog_snail_shell 1")
	await gm("/give rusty_sword 200")
	await sleep(1.0)
	await expect(6, 38, "backpack is full", "moonreed with a full backpack is refused", "40_full_bag")
	check("no moonreed added", await has_n("moonreed", 0))
	await travel(6, 48, SANCT)
	await expect(6, 46, "snail shells", "shells still fit on their own stack with a full backpack")
	check("3 shells", await has_n("bog_snail_shell", 3), str(count("bog_snail_shell")))
	await travel(10, 23, SANCT)
	await expect(10, 21, "quicklime", "kiln works with a full backpack (the shells free their slot)", "41_full_kiln")
	await travel(8, 36, SANCT)
	await wait_out_of_fight()
	await expect(8, 34, "scalds it away", "the spring takes the quicklime (a slot frees)")
	await travel(6, 40, SANCT)
	await expect(6, 38, "moonreed", "the refused moonreed was not spent: it gives now", "42_full_then_room")
	check("1 moonreed", await has_n("moonreed", 1))

# ---- party ---------------------------------------------------------------------------------
## Another player in sight (the party scenarios run two characters, nobody else is online).
func _other() -> Dictionary:
	for e in gc.state.entities.values():
		if str(e.get("k", "")) == "p" and int(e["id"]) != gc.state.player_id:
			return e
	return {}

func party_lead() -> void:
	await travel(63, 35, SANCT)
	check("the other member arrives", await wait(func(): return not _other().is_empty(), 60, "member in sight"))
	var other := str(_other().get("n", ""))
	await expect(64, 29, "Black water", "stair shut for the leader")
	gc.hud.open_window("party")
	await frames(10)
	check("Invite button (party window)", await press("Invite", other))
	check("party formed", await wait(func(): return gc.state.party != null and gc.state.party.get("members", []).size() >= 2, 30, "party of 2"))
	await shot("50_party")
	if gc.hud.windows.has("party"):
		gc.hud.close_window(gc.hud.windows["party"])
	await sleep(4.0)                      # the member checks the stair is shut for them too
	await travel(58, 35, SANCT)
	await expect(58, 33, "Moon Sluice opens", "leader: moon")
	await travel(70, 35, SANCT)
	await expect(70, 33, "sinks away", "leader: root last drains the stair", "51_party_solved")

func party_member() -> void:
	await travel(65, 36, SANCT)
	await expect(64, 29, "Black water", "stair shut for the member before the solve")
	check("party invite arrives", await wait(func(): return not gc.state.pending_invites.is_empty(), 90, "invite"))
	check("Accept button (party window)", await press("Accept", "Invite from"))
	check("in a party", await wait(func(): return gc.state.party != null, 15, "party"))
	var mark := notices.size()
	check("member hears the stair drain", await wait(func(): return notice_since(mark, "sinks away") != "", 120, "shared solve"))
	await shot("52_member_notice")
	await travel(64, 49, SANCT)
	await expect(64, 47, "drained", "member's gauge reads dry")
	await travel(64, 31, SANCT)
	tap(64, 29)
	check("member passes the drained stair", await wait(func(): return me().y <= 28, 15, "member through"))
	await shot("53_member_stair")

# ---- Orc Fortress regression ---------------------------------------------------------------
## The Fortress objects (D-084) through the same tap path: the War Chant with a wrong verse, the
## altar refused then lit (offerings given by GM: declared setup, the Fortress drops are not
## what this test is about), the Tribute Gate, the Chief's Seal and the barred side door.
func fortress() -> void:
	await travel(42, 12, "orc_fortress")
	await expect(42, 10, "", "Tribute Gate shut before the altar", "60_tribute_shut")
	await travel(5, 18, "orc_fortress")
	await expect(5, 16, "(1/4)", "horn totem: first verse", "61_totem_horn")
	await travel(36, 32, "orc_fortress")
	await expect(36, 30, "start again", "skull totem out of order: the chant starts over", "62_totem_wrong")
	await travel(5, 18, "orc_fortress")
	await expect(5, 16, "(1/4)", "horn totem again")
	await travel(79, 18, "orc_fortress")
	await expect(79, 16, "(2/4)", "axe totem: second verse")
	await travel(36, 32, "orc_fortress")
	await expect(36, 30, "(3/4)", "skull totem: third verse")
	await travel(42, 41, "orc_fortress")
	await expect(42, 39, "", "banner totem: the chant is done", "63_chant_done")
	await travel(42, 21, "orc_fortress")
	await expect(42, 19, "wants more", "war altar refuses without offerings", "64_altar_empty")
	await gm("/give orc_tusk 5")
	await gm("/give shaman_fetish 1")
	await gm("/give brute_collar 1")
	await wait(func(): return count("brute_collar") == 1, 10, "offerings given")
	await expect(42, 19, "", "war altar takes the offerings", "65_altar_lit")
	check("war altar lit for Bram", lit(42, 19))
	check("offerings taken by the altar", await has_n("orc_tusk", 0) and await has_n("brute_collar", 0))
	await travel(42, 12, "orc_fortress")
	tap(42, 10)
	check("Tribute Gate lets Bram through", await wait(func(): return me().y <= 9, 15, "through the Tribute Gate"))
	await shot("66_tribute_open")
	await travel(58, 8, "orc_fortress")
	var seal := await expect(58, 6, "", "Chief's Seal answers", "67_seal")
	check("Chief's Seal opens with altar and chant", not seal.contains("Still dark"), seal)
	await travel(51, 61, "orc_fortress")
	await expect(52, 60, "Only those who beat", "side door barred without the shortcut", "68_side_door")
