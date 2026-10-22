extends E2EDriver
## Levels 12-19 (launch review suggestion 6) in the real client: after The Stone in the Sand,
## Old Hesk gives The Watcher on the Ice; Hilda gives Scales for the Forge. Through the NPC
## windows and the real buttons; the quest log shows them.
##   .\tools\e2e_run.ps1 -Data e2e_quests -Fresh -Runs "lacuna=dev:pw123456:Bram" -Script "res://tests/e2e/quest_gap_e2e.gd"
## Declared setup: /level 14 and /quest <id> done for the story before it (GM, test server).

const STORY := ["awakening", "unknown_world", "echoes_of_corruption", "first_threads", "loose_threads_1",
	"loose_threads_2", "loose_threads_3", "loose_threads_4", "loose_threads_5", "loose_threads_6"]

func run() -> void:
	await gm("/level 14")
	for q in STORY:
		await gm("/quest %s done" % q)
	await sleep(1.0)
	check("the next step is the watch on the ice", await wait(func():
		for n in gc.state.quest_next.get("quests", []):
			if str(n.get("id", "")) == "loose_threads_ice":
				return true
		return false, 10, "next step"), str(gc.state.quest_next))
	# Old Hesk lives in his hut in Frostfen Reach
	check("travel to Old Hesk", await travel(6, 23, "frostfen_reach"))
	check("Old Hesk gives The Watcher on the Ice", await accept("hermit", "loose_threads_ice"))
	await shot("01_hesk_vigia")
	await close_npc()
	check("back to Hollowmere", await travel(42, 12, "town"))
	check("Hilda gives Scales for the Forge", await accept("blacksmith", "ember_scales"))
	await close_npc()
	gc.hud.open_window("quests")
	await frames(20)
	await shot("02_registro_missoes")
	check("both in the quest log", quest_state("loose_threads_ice") == "active" and quest_state("ember_scales") == "active",
		"%s / %s" % [quest_state("loose_threads_ice"), quest_state("ember_scales")])
