extends "res://tests/e2e/e2e_driver.gd"
## D-133 first-hour fixes in the real client: The Awakening is handed in with the Herald's last
## answer (the window shows the answer, then the closing words); the Herald's name tag matches
## its window; the weather plays where it should.
##   .\tools\e2e_run.ps1 -Data e2e_firsthour -Fresh -Runs "fh=dev:pw123456:Bram" -Script "res://tests/e2e/first_hour_e2e.gd"

func run() -> void:
	await gm("/god on")
	await gm("/quest awakening reset")
	check("Wren gives The Awakening", await accept("guide", "awakening"))
	await close_npc()
	var h := npc_entity("herald")
	check("the Herald is there", not h.is_empty())
	if h.is_empty():
		return
	await travel(int(h["x"]), int(h["y"]) + 2, gc.state.map_id)
	check("talk to the Herald", await talk("herald"))
	for topic in ["where am i?", "who brought me here?", "can i go home?"]:
		gc.send({"t": Proto.C_NPC_TALK, "npc": int(h["id"]), "topic": topic})
		await sleep(0.6)
	check("the third answer hands The Awakening in", await wait(func(): return quest_state("awakening") == "done", 8, "done"))
	await frames(10)
	shot("01_herald_closing_words")
	var view = gc.world.views.get(int(h["id"]))
	check("the Herald's tag reads like its window", view != null and view.shown_name() == Lang.t("The Herald"), view.shown_name() if view else "")
	await close_npc()
