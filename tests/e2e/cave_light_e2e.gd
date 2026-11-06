extends "res://tests/e2e/cosmetic_e2e.gd"
## World sweep item 2 (docs/art_review/2026-11-06_varredura.md): natural caves have a natural
## rock front and their own light hung on it (crystals, quartz, fungi, a lava vein) instead of
## torches; built places and the goblins keep the torch. Every cave seen in the real client.
##   .\tools\e2e_run.ps1 -Data e2e_cavelight -Fresh -Runs "cavelight=dev:pw123456:Bram" -Script "res://tests/e2e/cave_light_e2e.gd"

const SPOTS := [
	["crystal_hollow", 24, 9, "glow_crystal", "crystal_hollow"],
	["rimefall_grotto", -1, -1, "glow_crystal", "rimefall_grotto"],
	["rimefall_deep", -1, -1, "glow_crystal", "rimefall_deep"],
	["sand_burrows", -1, -1, "glow_quartz", "sand_burrows"],
	["frayed_approach", 60, 8, "glow_quartz", "frayed_approach"],
	["mossy_cave", -1, -1, "glow_fungus", "mossy_cave"],
	["mossy_depths", -1, -1, "glow_fungus", "mossy_depths"],
	["peat_grottos", -1, -1, "glow_fungus", "peat_grottos"],
	["peat_depths", -1, -1, "glow_fungus", "peat_depths"],
	["magma_caverns", -1, -1, "lava_vein", "magma_caverns"],
	["magma_depths", -1, -1, "lava_vein", "magma_depths"],
	["goblin_warren", 32, 22, "wall_torch", "goblin_warren"],
	["hollowmere_sewers", -1, -1, "wall_torch", "hollowmere_sewers"],
]

func run() -> void:
	await gm("/level 100")
	for s in SPOTS:
		var mid := str(s[0])
		var x := int(s[1])
		var y := int(s[2])
		if x < 0:
			var md: Defs.MapDefinition = GameData.get_instance().maps.get(mid)
			x = int(md.spawn_point.x)
			y = int(md.spawn_point.y)
		check("travel " + mid, await travel(x, y, mid))
		await sleep(1.2)
		var torches: Array = gc.world._torches
		var want := "res://assets/objects/%s.png" % str(s[3])
		var right := not torches.is_empty()
		for tr in torches:
			if (tr[0] as Sprite2D).texture == null or (tr[0] as Sprite2D).texture.resource_path != want:
				right = false
		check("%s lit by %s (%d)" % [mid, str(s[3]), torches.size()], right)
		check("%s embers only from fire" % mid, gc.world.torch_embers == (str(s[3]) == "wall_torch"))
		shot(str(s[4]))
