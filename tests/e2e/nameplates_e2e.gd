extends "res://tests/e2e/e2e_driver.gd"
## World sweep items 11 and 12 (docs/art_review/2026-11-06_varredura.md):
##  12 - a pack of monsters no longer stacks its names into a tower: a plain monster's name that
##       would touch one already shown is left out; your target and the one under the mouse
##       always show; players, NPCs and bosses keep stacking.
##  11 - the Sunken Galleries and the Drowned Crypts are lighter (ambient, denser lanterns).
##   .\tools\e2e_run.ps1 -Data e2e_names -Fresh -Runs "names=dev:pw123456:Bram" -Script "res://tests/e2e/nameplates_e2e.gd"

const PACKS := [["goblin_warren_deep", 13, 32], ["frayed_approach", 50, 42], ["rimefall_deep", 60, 47]]

func run() -> void:
	await gm("/level 100")
	for pk in PACKS:
		await _pack(str(pk[0]), int(pk[1]), int(pk[2]))
	for mid in ["sunken_galleries", "drowned_crypts"]:
		var md: Defs.MapDefinition = GameData.get_instance().maps.get(mid)
		check("travel " + mid, await travel(int(md.spawn_point.x), int(md.spawn_point.y), mid))
		await sleep(1.5)
		var c: Color = gc.world.ambient.color
		check("%s ambient lighter (%.2f)" % [mid, c.v], c.v >= 0.7)
		check("%s lanterns (%d)" % [mid, gc.world._torches.size()], gc.world._torches.size() >= 6)
		shot(mid)

func _monsters_near() -> Array:
	var out: Array = []
	for v in gc.world.views.values():
		if v.kind == "m" and v.visible and not v.show_name and GridUtil.dist(v.tile, me()) <= 7:
			out.append(v)
	return out

func _pack(mid: String, x: int, y: int) -> void:
	check("travel " + mid, await travel(x, y, mid))
	await wait(func(): return _monsters_near().size() >= 4, 20, "pack near")
	await sleep(2.0)
	var ov = gc.hud.name_overlay
	var drawn: Dictionary = {}
	for d in ov.last_drawn:
		drawn[int(d[0])] = d[1]
	var mons := _monsters_near()
	var plain_boxes: Array = []
	var hidden: Array = []
	for v in mons:
		if drawn.has(v.id):
			plain_boxes.append(drawn[v.id])
		else:
			hidden.append(v)
	var overlap := false
	for i in plain_boxes.size():
		for j in range(i + 1, plain_boxes.size()):
			if (plain_boxes[i] as Rect2).intersects(plain_boxes[j]):
				overlap = true
	check("%s: %d monsters, %d names, %d hidden, none stacked" % [mid, mons.size(), plain_boxes.size(), hidden.size()], not overlap and plain_boxes.size() >= 1)
	shot(mid + "_pack")
	if hidden.is_empty():
		return
	var t = hidden[0]
	gc.state.target_id = t.id
	await frames(4)
	var seen := false
	for d in ov.last_drawn:
		if int(d[0]) == t.id:
			seen = true
	check("%s: the target's name always shows" % mid, seen)
	shot(mid + "_target")
	gc.state.target_id = 0
