extends SceneTree
## Economy simulation (docs/ECONOMY.md): for each hunting creature, a warrior of a fitting
## level, with the best sword and armour that level allows and fitting skills, fights it on
## the real server code (TestWorld: real combat, real monster AI). It measures the time to
## kill and the health lost; with the expected loot of the creature's table (gold, item
## values) it prints gold, loot, soul threads and experience per hour, and the potions spent.
##   godot --headless --path . --script res://tools/economy_sim.gd
## Assumptions (printed in the report): 6 s per kill to find, walk to and loot the next
## creature; only auto-attacks (no spells: a floor, not a ceiling); health potions refill
## the health lost.

const WALK_S := 6.0
const KILLS := 12
const HUNTS := [            # creature, level of the hunter (the middle of its task range)
	["rat", 4], ["wolf", 10], ["goblin", 14], ["thornling", 14], ["shellback_beetle", 18],
	["rimewisp", 22], ["skeleton", 24], ["stonejaw", 28], ["orc", 32], ["bog_lurker", 34],
	["sandcoil", 36], ["ashen_ghoul", 40], ["hollow_wraith", 50], ["glacier_brute", 58], ["scorchback", 58]]

func _init() -> void:
	var tw := TestWorld.make()
	var gd: GameData = tw.gs.data
	var potion: Defs.ItemDefinition = gd.item("health_potion")
	var heal_avg := (float(potion.consumable["heal_hp"][0]) + float(potion.consumable["heal_hp"][1])) / 2.0
	var lines: Array = []
	lines.append("creature,level,kill_s,kills_h,xp_h,gold_h,loot_h,threads_h,hp_lost_kill,potions_h,supply_h,profit_h")
	for h in HUNTS:
		var mid: String = h[0]
		var lvl: int = h[1]
		var md: Defs.MonsterDefinition = gd.monsters[mid]
		tw.clear_monsters("greenwood")
		var p := tw.spawn_player("Sim%s" % mid.substr(0, 6), "warrior", "greenwood", Vector2i(30, 30), lvl)
		p.gm = {}
		var skill := clampi(10 + int(lvl * 0.9), 10, 120)
		tw.gs.skills.set_level(p, "sword", skill)
		tw.gs.skills.set_level(p, "shielding", skill)
		_equip_best(tw, p, lvl)
		var total_ms := 0
		var lost := 0
		for k in KILLS:
			p.hp = p.max_hp
			var m := tw.spawn_monster(mid, "greenwood", p.pos + Vector2i(1, 0))
			tw.send(p, {"t": Proto.C_TARGET, "id": m.id})
			var t0 := tw.gs.now_ms
			var hp0 := p.hp
			while m.is_alive() and tw.gs.now_ms - t0 < 120000:
				tw.advance(100, 100)
				if p.hp < p.max_hp * 0.3:          # drinks like a player would
					lost += p.max_hp - p.hp
					p.hp = p.max_hp
			lost += hp0 - p.hp if p.hp < hp0 else 0
			total_ms += tw.gs.now_ms - t0
			tw.advance(2000, 200)                  # the corpse rots out of the way
		tw.gs.world.remove_player(p)
		var kill_s := total_ms / 1000.0 / KILLS
		var kills_h := 3600.0 / (kill_s + WALK_S)
		var loot := _loot_value(gd, md)
		var thr: Array = gd.forge_cfg.get("threads", {}).get("per_kill", {}).get(md.bestiary_class, [0, 0])
		var hp_kill := float(lost) / KILLS
		var pots_h := hp_kill * kills_h / heal_avg
		var supply_h := pots_h * potion.price
		var gold_h: float = float(loot[0]) * kills_h
		var items_h: float = float(loot[1]) * kills_h
		lines.append("%s,%d,%.1f,%.0f,%.0f,%.0f,%.0f,%.1f,%.0f,%.0f,%.0f,%.0f" % [mid, lvl, kill_s, kills_h, md.xp * kills_h,
			gold_h, items_h, float(thr[0]) * float(thr[1]) * kills_h if thr.size() == 2 else 0.0,
			hp_kill, pots_h, supply_h, gold_h + items_h - supply_h])
	for l in lines:
		print(l)
	quit()

## Expected [gold, item value] per kill from the creature's loot table.
func _loot_value(gd: GameData, md: Defs.MonsterDefinition) -> Array:
	var lt: Defs.LootTableDefinition = gd.loot_tables.get(md.loot_table)
	if lt == null:
		return [0.0, 0.0]
	var g := (float(lt.gold[0]) + float(lt.gold[1])) / 2.0 * lt.gold_chance
	var v := 0.0
	for e in lt.entries:
		var d := gd.item(str(e["item"]))
		v += float(e.get("chance", 0.0)) * (float(e.get("min", 1)) + float(e.get("max", 1))) / 2.0 * (d.value if d else 0)
	return [g, v]

## The best sword and armour pieces a warrior of this level may wear.
func _equip_best(tw: TestWorld, p: ServerPlayer, lvl: int) -> void:
	var best := {}
	for d in tw.gs.data.items.values():
		if d.level_req > lvl or not d.allowed_for("warrior") or d.type == "training":
			continue
		var slot: String = d.equip_slot()
		if slot == "" or slot == "ammo":
			continue
		if d.weapon and d.weapon.category != "sword":
			continue
		var score: int = (d.weapon.attack if d.weapon else (d.armor.armor + d.armor.defense if d.armor else 0))
		if not best.has(slot) or score > int(best[slot][0]):
			best[slot] = [score, d.id]
	for slot in best:
		p.equipment[slot] = {"id": best[slot][1], "count": 1}
