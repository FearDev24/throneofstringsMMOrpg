extends "res://tests/e2e/cosmetic_e2e.gd"
## World sweep item 4 (docs/art_review/2026-11-06_varredura.md): the boss arenas dressed
## (tools/art/arena_dress.py): marks on the floor, props by the walls, a focal point behind the
## boss, the fight circle left clear. Each arena seen from the entry and from the boss's place.
##   .\tools\e2e_run.ps1 -Data e2e_arena -Fresh -Runs "arena=dev:pw123456:Bram" -Script "res://tests/e2e/arena_dress_e2e.gd"

const ARENAS := ["orc_lair", "unspooler_lair", "wyrm_lair", "matriarch_lair"]

func run() -> void:
	await gm("/level 100")
	var data := GameData.get_instance()
	for mid in ARENAS:
		var md: Defs.MapDefinition = data.maps.get(mid)
		check(mid + " exists", md != null)
		var c := Vector2i(md.width / 2, md.height / 2)
		check("travel " + mid, await travel(c.x, c.y, mid))
		await sleep(1.4)
		check(mid + " centre walkable", data.tile_for_symbol(str(md.rows[c.y])[c.x]).walkable)
		shot(mid)
