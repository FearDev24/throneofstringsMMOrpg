extends TestCase
## Quest content (D-046): every quest points at real, reachable content; the main chain is a
## single line ending at a boss and a scripted player completes it through the real intents;
## talk / deliver / positional reach objectives; chains, dailies, rewards granted once.

var tw: TestWorld
var gd: GameData

func before_each() -> void:
	tw = TestWorld.make()
	gd = GameData.get_instance()

func _npc(def_id: String) -> WorldEntities.ServerNpc:
	for c in tw.gs.world.entities.values():
		if c is WorldEntities.ServerNpc and c.def.id == def_id:
			return c
	return null

## Where each NPC stands: def id -> map id.
func _npc_maps() -> Dictionary:
	var out := {}
	for m in gd.maps.values():
		for n in m.npcs:
			out[str(n["def"])] = m.id
	return out

## Tiles reachable on foot from the map's spawn point.
func _reachable(mdef: Defs.MapDefinition) -> Dictionary:
	var m := MapInstance.new(mdef, gd)
	var seen := {mdef.spawn_point: true}
	var queue: Array[Vector2i] = [mdef.spawn_point]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + dv
			if not seen.has(n) and m.in_bounds(n) and m.walk[n.y * m.w + n.x] == 1:
				seen[n] = true
				queue.append(n)
	return seen

# ---- content checks ----------------------------------------------------------------

func test_every_quest_references_real_reachable_content() -> void:
	assert_eq(gd.validate().size(), 0, "GameData.validate: %s" % str(gd.validate()))
	var where := _npc_maps()
	var spawned := {}
	for m in gd.maps.values():
		for s in m.spawns:
			spawned[s.monster] = true
	for b in gd.bosses_cfg.get("bosses", []):
		spawned[str(b["id"])] = true
	var obtainable := {}
	for lt in gd.loot_tables.values():
		for e in lt.entries:
			obtainable[str(e["item"])] = true
	for n in gd.npcs.values():
		for it in n.sells:
			obtainable[str(it)] = true
	# made at the Weaver's Anvil from soul threads (forge.json names its thread knot and loom heart)
	var stack: Array = [gd.forge_cfg]
	while not stack.is_empty():
		var v = stack.pop_back()
		if v is Dictionary:
			stack.append_array(v.values())
		elif v is Array:
			stack.append_array(v)
		elif v is String and gd.items.has(v):
			obtainable[v] = true
	assert_ge(gd.quests.size(), 19, "15+ new quests on top of the original 4")
	for q in gd.quests.values():
		assert_true(where.has(q.giver), "%s: giver %s stands on a map" % [q.id, q.giver])
		assert_true(where.has(q.ender()), "%s: turn-in NPC %s stands on a map" % [q.id, q.ender()])
		assert_true(q.description != "" and q.name != "", "%s: has a name and a description" % q.id)
		var starts := {}
		for it in q.start_items:
			starts[str(it["id"])] = true
		for o in q.objectives:
			match str(o["type"]):
				"kill":
					assert_true(spawned.has(str(o["monster"])), "%s: %s spawns somewhere" % [q.id, o["monster"]])
				"collect":
					assert_true(obtainable.has(str(o["item"])), "%s: %s drops or is sold" % [q.id, o["item"]])
				"deliver":
					assert_true(starts.has(str(o["item"])), "%s: the item to deliver is handed over on accept" % q.id)
					assert_true(where.has(str(o["npc"])), "%s: %s stands on a map" % [q.id, o["npc"]])
				"talk":
					assert_true(where.has(str(o["npc"])), "%s: %s stands on a map" % [q.id, o["npc"]])
					assert_ne(str(o["npc"]), q.giver, "%s: talk target is someone else than the giver" % q.id)
				"reach":
					if o.has("pos"):
						var mdef: Defs.MapDefinition = gd.maps[str(o["map"])]
						var reach := _reachable(mdef)
						var p := GridUtil.arr_to_v2i(o["pos"])
						assert_true(reach.has(p), "%s: %s in %s is reachable on foot" % [q.id, p, mdef.id])
		# Balance: rewards in line with the original quests (Crown of Ash: 3000 XP at level 8).
		var lv := maxi(q.level_req, 1)
		var span := gd.xp_for_level(lv + 3) - gd.xp_for_level(lv)
		assert_true(int(q.rewards.get("xp", 0)) <= span * 3 / 2, "%s: XP reward %d within 1.5x of 3 levels (%d)" % [q.id, int(q.rewards["xp"]), span])
		assert_true(int(q.rewards.get("gold", 0)) <= int(q.rewards.get("xp", 0)), "%s: gold never exceeds XP" % q.id)
	# Every region gets at least one quest pointing into it.
	var regions := {}
	for q in gd.quests.values():
		for o in q.objectives:
			if o.has("map"):
				regions[str(o["map"])] = true
			if o.has("monster"):
				for m in gd.maps.values():
					for s in m.spawns:
						if s.monster == str(o["monster"]):
							regions[m.id] = true
	for mid in ["hollowmere_sewers", "greenwood", "mossy_cave", "bramble_hills", "ashen_dungeon", "frostfen_reach", "sunscar_wastes"]:
		assert_true(regions.has(mid), "some quest sends players to %s" % mid)

func _main_chain() -> Array:
	var chain: Array = []
	var prev := ""
	while true:
		var next: Defs.QuestDefinition = null
		for q in gd.quests.values():
			if q.kind == "main" and ((prev == "" and q.requires.is_empty()) or q.requires.has(prev)):
				assert_true(next == null, "the main chain never branches after %s" % prev)
				next = q
		if next == null:
			break
		chain.append(next)
		prev = next.id
	return chain

func test_main_chain_is_one_line_across_regions_ending_at_a_boss() -> void:
	var chain := _main_chain()
	var mains := 0
	for q in gd.quests.values():
		mains += 1 if q.kind == "main" else 0
	assert_eq(chain.size(), mains, "every main quest is on the chain")
	# 8 since The Watcher on the Ice (launch review 2026-10-22: the level 12-20 gap) sits
	# before the paused Wyrm step
	assert_true(chain.size() >= 5 and chain.size() <= 8, "5-8 steps (%d)" % chain.size())
	var last: Defs.QuestDefinition = chain[-1]
	var boss := false
	for o in last.objectives:
		if str(o["type"]) == "kill" and gd.monsters[str(o["monster"])].is_boss:
			boss = true
	assert_true(boss, "the last step is a boss fight")
	var levels := []
	for q in chain:
		levels.append(q.level_req)
	var sorted := levels.duplicate()
	sorted.sort()
	assert_eq(levels, sorted, "levels only go up along the chain")

func test_dailies_are_repeatable_with_a_cooldown() -> void:
	var n := 0
	for q in gd.quests.values():
		if q.kind == "daily":
			n += 1
			assert_true(q.repeatable and q.repeat_hours > 0.0, "%s repeats on a timer" % q.id)
	assert_eq(n, 3, "three daily tasks: rats, curios, and the forge's Cold Iron (D-133)")

# ---- the scripted player -----------------------------------------------------------

## Travels next to an NPC (like /tp), then walks up to it with the real walk_to intent.
func _go_to_npc(p: ServerPlayer, def_id: String) -> WorldEntities.ServerNpc:
	var n := _npc(def_id)
	# NPCs wander: start on the first free tile near where the NPC stands right now
	var m := tw.gs.world.get_map(n.map_id)
	var start := n.pos + Vector2i(0, 3)
	for off in [Vector2i(0, 2), Vector2i(0, -2), Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 3), Vector2i(3, 0), Vector2i(-3, 0), Vector2i(0, -3)]:
		if m.is_walkable(n.pos + off):
			start = n.pos + off
			break
	tw.gs.world.change_map(p, n.map_id, start)
	tw.advance(400)
	# a monster standing in the way (spawns roll differently as maps are added) is cleared, then try again
	for attempt in 3:
		tw.send(p, {"t": Proto.C_WALK_TO, "x": n.pos.x, "y": n.pos.y, "r": 1})
		tw.advance(3000)
		if GridUtil.dist(p.pos, n.pos) <= n.def.talk_range:
			break
		for c in tw.gs.world.entities.values():
			if c is ServerMonster and not c.dead and c.map_id == p.map_id and GridUtil.dist(c.pos, p.pos) <= 5:
				tw.gs.combat.damage_monster(p, c, c.hp + 1000)
	assert_true(GridUtil.dist(p.pos, n.pos) <= n.def.talk_range, "%s walked up to %s" % [p.name, n.def.name])
	return n

func _talk(p: ServerPlayer, def_id: String, topic := "") -> Dictionary:
	var n := _go_to_npc(p, def_id)
	tw.send(p, {"t": Proto.C_NPC_TALK, "npc": n.id, "topic": topic})
	var m = tw.last(p, Proto.S_NPC)
	return m if m != null else {}

func _accept(p: ServerPlayer, qid: String) -> void:
	var q: Defs.QuestDefinition = gd.quests[qid]
	var n := _go_to_npc(p, q.giver)
	tw.send(p, {"t": Proto.C_QUEST_ACCEPT, "npc": n.id, "quest": qid})
	assert_eq(tw.gs.quests.state_of(p, qid), "active", "accepted %s" % qid)

func _turn_in(p: ServerPlayer, qid: String) -> void:
	var q: Defs.QuestDefinition = gd.quests[qid]
	var n := _go_to_npc(p, q.ender())
	if tw.gs.quests.state_of(p, qid) == "done":
		# a talk-only story quest is handed in with its last answer (D-133)
		assert_eq(q.kind, "story", "%s was handed in on its own: only talk-only story quests are" % qid)
		assert_true(q.objectives.all(func(o): return str(o["type"]) == "talk"), "%s: only conversations" % qid)
		return
	var xp := p.xp
	var gold := p.gold
	tw.send(p, {"t": Proto.C_QUEST_TURN_IN, "npc": n.id, "quest": qid})
	assert_eq(tw.gs.quests.state_of(p, qid), "done", "turned in %s" % qid)
	assert_eq(p.xp - xp, int(q.rewards["xp"]), "%s: XP reward" % qid)
	assert_eq(p.gold - gold, int(q.rewards["gold"]), "%s: gold reward" % qid)
	if q.complete_text != "":
		assert_eq(str(tw.last(p, Proto.S_NPC).get("text", "")), q.complete_text, "%s: the NPC says its line" % qid)

## Walks with the real walk_to intent; creatures that block the way are fought down first.
func _walk_fighting(p: ServerPlayer, goal: Vector2i, radius: int) -> void:
	for attempt in 6:
		tw.send(p, {"t": Proto.C_WALK_TO, "x": goal.x, "y": goal.y, "r": 0})
		tw.advance(4000)
		if GridUtil.dist(p.pos, goal) <= radius:
			return
		for c in tw.gs.world.entities.values():
			if c is ServerMonster and not c.dead and c.map_id == p.map_id and GridUtil.dist(c.pos, p.pos) <= 5:
				tw.gs.combat.damage_monster(p, c, c.hp + 1000)

## Travels to the hunting ground of `monster` (its first spawn), like a player would.
func _go_hunt(p: ServerPlayer, monster: String) -> void:
	for b in gd.bosses_cfg.get("bosses", []):            # a boss lives in its lever room
		if str(b["id"]) == monster:
			if p.map_id != str(b["room_map"]):
				tw.gs.world.change_map(p, str(b["room_map"]), GridUtil.arr_to_v2i(b["entry"]))
				tw.advance(400)
			return
	for m in gd.maps.values():
		for s in m.spawns:
			if s.monster == monster:
				if p.map_id != m.id:
					tw.gs.world.change_map(p, m.id, s.center)
					tw.advance(400)
				return

## Kills a monster through the real damage path (death -> XP, quest credit, corpse, loot).
func _kill(p: ServerPlayer, monster: String) -> Vector2i:
	var at := tw.gs.world.get_map(p.map_id).find_free_tile_near(p.pos, 1, true, null)
	var m := tw.spawn_monster(monster, p.map_id, at)
	tw.gs.combat.damage_monster(p, m, m.hp + 1000)
	return at

## Walks the objectives of an accepted quest the way a player would.
func _play(p: ServerPlayer, qid: String) -> void:
	var q: Defs.QuestDefinition = gd.quests[qid]
	for i in q.objectives.size():
		var o: Dictionary = q.objectives[i]
		match str(o["type"]):
			"talk", "deliver":
				# a topic objective (a question the player asks) is answered by that topic's own line
				var said := _talk(p, str(o["npc"]), str(o.get("topic", "")))
				var line := str(o["text"]) if o.has("text") else str(gd.npcs[str(o["npc"])].topics[str(o["topic"])])
				# a talk-only story quest is handed in with its last answer (D-133): the answer comes
				# first, the closing words after it
				assert_true(str(said.get("text", "")).begins_with(line), "%s: %s tells the story: %s" % [qid, o["npc"], said.get("text", "")])
			"reach":
				var mdef: Defs.MapDefinition = gd.maps[str(o["map"])]
				if o.has("pos"):
					var goal := GridUtil.arr_to_v2i(o["pos"])
					var start := goal
					for t in _reachable(mdef):
						if GridUtil.dist(t, goal) == 6:
							start = t
							break
					tw.gs.world.change_map(p, mdef.id, start)
					tw.advance(400)
					assert_lt(tw.gs.quests.progress(p, q, i), 1, "%s: arriving on the map is not enough" % qid)
					_walk_fighting(p, goal, int(o.get("radius", 1)))
				else:
					tw.gs.world.change_map(p, mdef.id, mdef.spawn_point)
					tw.advance(400)
			"kill":
				_go_hunt(p, str(o["monster"]))
				for k in int(o["count"]):
					_kill(p, str(o["monster"]))
			"collect":
				var src := ""
				for mon in gd.monsters.values():
					var lt: Defs.LootTableDefinition = gd.loot_tables.get(mon.loot_table)
					if lt and (src == "" or gd.monsters[src].is_boss):
						for e in lt.entries:
							if str(e["item"]) == str(o["item"]):
								src = mon.id
				_go_hunt(p, src)
				var tries := 0
				while tw.gs.inventory.count_item(p, str(o["item"])) < int(o["count"]) and tries < 80:
					_kill(p, src)
					tw.advance(100)
					tw.send(p, {"t": Proto.C_QUICK_LOOT})
					tries += 1
		if tw.gs.quests.state_of(p, qid) == "done":
			continue                 # handed in with its last answer (a talk-only story quest, D-133)
		assert_eq(tw.gs.quests.progress(p, q, i), tw.gs.quests.needed(o), "%s objective %d done" % [qid, i])

func test_scripted_player_completes_the_main_chain() -> void:
	var p := tw.spawn_player("Seeker", "warrior", "town", Vector2i(31, 21), 40)
	var chain := _main_chain()
	for q in chain:
		_accept(p, q.id)
		_play(p, q.id)
		_turn_in(p, q.id)
	assert_eq(tw.gs.inventory.count_item(p, "gilded_strand"), 1, "the chain's relic reward")
	assert_eq(tw.gs.inventory.count_item(p, "etched_rubbing"), 0, "the rubbing was handed over")

func test_every_side_quest_can_be_completed() -> void:
	var p := tw.spawn_player("Helper", "warrior", "town", Vector2i(31, 21), 40)
	for q in gd.quests.values():
		if q.kind == "main" or not q.requires.is_empty():
			continue
		if p.level < q.level_req:                       # the volcano's quests go up to level 50 (D-120)
			tw.gs.experience.set_level(p, q.level_req)
		_accept(p, q.id)
		_play(p, q.id)
		_turn_in(p, q.id)
		# Drops pile up while collecting (gear, potions); empty the bag for the next quest.
		p.inventory.clear()

## Chapter I (docs/CHAPTER_1.md): a new character wakes in front of the Great Portal with
## "The Awakening" already running, and the four story quests follow one another.
func test_chapter_one_runs_in_order() -> void:
	var rec := tw.gs.auth.new_character_record("Newcomer", "acc_new", "warrior")
	var town: Defs.MapDefinition = gd.maps["town"]
	assert_eq(Vector2i(int(rec["x"]), int(rec["y"])), town.arrival_point, "wakes in front of the Portal")
	assert_eq(str(rec["quests"]["awakening"]["state"]), "active", "the story starts at once")
	assert_true(bool(rec["arrival"]), "the client plays the crossing once")
	var p := tw.spawn_player("Pilgrim", "warrior", "town", Vector2i(16, 24), 3)
	p.quests["awakening"] = {"state": "active", "progress": {}}
	var chain := ["awakening", "unknown_world", "echoes_of_corruption", "first_threads"]
	for i in chain.size():
		var qid: String = chain[i]
		if i + 1 < chain.size():
			assert_false(tw.gs.quests.can_accept(p, gd.quests[chain[i + 1]]), "%s waits for %s" % [chain[i + 1], qid])
		if qid != "awakening":
			_accept(p, qid)
		assert_eq(gd.quests[qid].kind, "story")
		_play(p, qid)
		_turn_in(p, qid)
	var q4: Defs.QuestDefinition = gd.quests["first_threads"]
	assert_true(q4.complete_text.contains("follow this thread further"), "the chapter ends on a hook")
	for q in chain:
		for t in [gd.quests[q].description, gd.quests[q].accept_text, gd.quests[q].complete_text]:
			assert_false(t.to_lower().contains("weaver"), "%s never names the Weaver" % q)

# ---- rules --------------------------------------------------------------------------

func test_rewards_are_granted_once() -> void:
	var p := tw.spawn_player("Once", "warrior", "town", Vector2i(31, 21), 10)
	_accept(p, "sewer_wings")
	_play(p, "sewer_wings")
	_turn_in(p, "sewer_wings")
	var xp := p.xp
	var gold := p.gold
	var n := _npc("captain")
	for i in 3:
		tw.send(p, {"t": Proto.C_QUEST_TURN_IN, "npc": n.id, "quest": "sewer_wings"})
	tw.send(p, {"t": Proto.C_QUEST_ACCEPT, "npc": n.id, "quest": "sewer_wings"})
	assert_eq(p.xp, xp, "no XP the second time")
	assert_eq(p.gold, gold, "no gold the second time")
	assert_eq(tw.gs.quests.state_of(p, "sewer_wings"), "done", "not repeatable")
	# Kill credit after completion does not reopen anything.
	_kill(p, "gloomwing")
	assert_eq(tw.gs.quests.state_of(p, "sewer_wings"), "done")

func test_daily_waits_for_its_cooldown_and_pays_each_time() -> void:
	var p := tw.spawn_player("Daily", "warrior", "town", Vector2i(31, 21), 10)
	_accept(p, "daily_rat_patrol")
	_play(p, "daily_rat_patrol")
	_turn_in(p, "daily_rat_patrol")
	var n := _npc("captain")
	tw.send(p, {"t": Proto.C_NPC_TALK, "npc": n.id, "topic": "quest"})
	var offer: Dictionary = {}
	for q in tw.last(p, Proto.S_NPC)["quests"]:
		if q["id"] == "daily_rat_patrol":
			offer = q
	assert_false(offer["can_accept"], "not again right away")
	assert_gt(int(offer["ready_in"]), 19 * 3600, "about 20 h to wait")
	tw.send(p, {"t": Proto.C_QUEST_ACCEPT, "npc": n.id, "quest": "daily_rat_patrol"})
	assert_eq(tw.gs.quests.state_of(p, "daily_rat_patrol"), "done", "refused during the cooldown")
	tw.gs.unix_offset += 20 * 3600
	_accept(p, "daily_rat_patrol")
	_play(p, "daily_rat_patrol")
	_turn_in(p, "daily_rat_patrol")
	assert_eq(int(p.quests["daily_rat_patrol"]["times"]), 2, "completed twice")

func test_chain_steps_stay_locked_until_the_previous_one_is_done() -> void:
	var p := tw.spawn_player("Eager", "warrior", "town", Vector2i(31, 21), 40)
	var n := _go_to_npc(p, "chronicler")
	tw.send(p, {"t": Proto.C_NPC_TALK, "npc": n.id, "topic": "quest"})
	var ids := []
	for q in tw.last(p, Proto.S_NPC)["quests"]:
		ids.append(q["id"])
	assert_false(ids.has("loose_threads_2"), "the next step is not even offered")
	assert_true(ids.has("old_guard"), "side quests are")
	tw.send(p, {"t": Proto.C_QUEST_ACCEPT, "npc": n.id, "quest": "loose_threads_2"})
	assert_eq(tw.gs.quests.state_of(p, "loose_threads_2"), "none", "a forged accept is refused")
	p.quests["loose_threads_1"] = {"state": "done", "progress": {}}
	tw.send(p, {"t": Proto.C_QUEST_ACCEPT, "npc": n.id, "quest": "loose_threads_2"})
	assert_eq(tw.gs.quests.state_of(p, "loose_threads_2"), "active", "unlocked")

func test_talk_needs_the_right_npc_in_range() -> void:
	var p := tw.spawn_player("Talker", "warrior", "town", Vector2i(31, 21), 5)
	_accept(p, "pell_returns")
	var q: Defs.QuestDefinition = gd.quests["pell_returns"]
	var brom := _npc("merchant")
	tw.gs.world.change_map(p, "town", brom.pos + Vector2i(0, 8))
	tw.advance(400)
	tw.send(p, {"t": Proto.C_NPC_TALK, "npc": brom.id, "topic": ""})
	assert_eq(tw.gs.quests.progress(p, q, 0), 0, "too far: nothing")
	_talk(p, "captain")
	assert_eq(tw.gs.quests.progress(p, q, 0) + tw.gs.quests.progress(p, q, 1), 0, "the wrong NPC: nothing")
	_talk(p, "merchant", "trade")
	assert_eq(tw.gs.quests.progress(p, q, 0), 0, "opening the shop is not a conversation")
	_talk(p, "merchant")
	assert_eq(tw.gs.quests.progress(p, q, 0), 1, "talking to Brom counts")
	var n := _go_to_npc(p, "peddler")
	tw.send(p, {"t": Proto.C_QUEST_TURN_IN, "npc": n.id, "quest": "pell_returns"})
	assert_eq(tw.gs.quests.state_of(p, "pell_returns"), "active", "Hilda still to visit")

func test_deliver_consumes_the_item_turns_in_elsewhere_and_restores_lost_items() -> void:
	var p := tw.spawn_player("Courier", "warrior", "town", Vector2i(31, 21), 5)
	_accept(p, "orders_for_tamsin")
	assert_eq(tw.gs.inventory.count_item(p, "sealed_orders"), 1, "orders handed over on accept")
	tw.gs.inventory.remove_item(p, "sealed_orders", 1)
	_talk(p, "ranger")
	assert_eq(tw.gs.quests.progress(p, gd.quests["orders_for_tamsin"], 0), 0, "nothing to deliver")
	var n := _go_to_npc(p, "captain")
	tw.send(p, {"t": Proto.C_QUEST_TURN_IN, "npc": n.id, "quest": "orders_for_tamsin"})
	assert_eq(tw.gs.quests.state_of(p, "orders_for_tamsin"), "active", "the giver does not take it back")
	_talk(p, "captain")
	assert_eq(tw.gs.inventory.count_item(p, "sealed_orders"), 1, "the captain writes new orders")
	_talk(p, "captain")
	assert_eq(tw.gs.inventory.count_item(p, "sealed_orders"), 1, "only once")
	_talk(p, "ranger")
	assert_eq(tw.gs.inventory.count_item(p, "sealed_orders"), 0, "delivered")
	_turn_in(p, "orders_for_tamsin")

func test_old_saves_keep_working() -> void:
	var p := tw.spawn_player("Veteran", "warrior", "town", Vector2i(31, 21), 10)
	p.quests = {"rat_problem": {"state": "done", "progress": {}}, "wolf_pelts": {"state": "active", "progress": {}}, "gone_quest": {"state": "active"}}
	tw.gs.quests.send_log(p)
	var log = tw.last(p, Proto.S_QUESTS)
	assert_eq(log["quests"].size(), 2, "known quests listed, unknown ids skipped")
	_kill(p, "rat")
	_accept(p, "loose_threads_1")
	assert_eq(tw.gs.quests.state_of(p, "rat_problem"), "done", "old progress untouched")

func test_new_npcs_stand_where_they_should() -> void:
	var cap := _npc("captain")
	var pell := _npc("peddler")
	assert_eq(cap.map_id, "town")
	assert_eq(cap.pos.y, pell.pos.y, "captain and Pell flank the south gate")
	assert_eq(cap.pos.x - 31, 31 - pell.pos.x, "mirrored on the gate's axis")
	var at := cap.pos
	tw.advance(30000)
	assert_eq(cap.pos, at, "the captain holds his post (wander_radius 0)")
	for id in ["chronicler", "ranger", "hermit"]:
		assert_true(_npc(id) != null, "%s is in the world" % id)
