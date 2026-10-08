extends TestCase
## Outfits (docs/OUTFITS.md, D-071): base looks for everyone, quest outfits and addons, the
## server checking every change, colours, the save, what others see, and the art for each look.

var tw: TestWorld
var gd: GameData

func before_each() -> void:
	tw = TestWorld.make()
	gd = tw.gs.data

func _npc(def_id: String) -> WorldEntities.ServerNpc:
	for c in tw.gs.world.entities.values():
		if c is WorldEntities.ServerNpc and c.def.id == def_id:
			return c
	return null

func _near(p: ServerPlayer, def_id: String) -> WorldEntities.ServerNpc:
	var n := _npc(def_id)
	var m := tw.gs.world.get_map(n.map_id)
	for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1)]:
		if m.is_walkable(n.pos + off):
			tw.gs.world.change_map(p, n.map_id, n.pos + off)
			break
	return n

func test_everyone_starts_with_the_base_outfits_wearing_their_vocation() -> void:
	var p := tw.spawn_player("Newbie", "archer", "town", Vector2i(-1, -1), 1)
	tw.gs.outfits.apply(p)
	for oid in ["warrior", "archer", "mage", "cleric"]:
		assert_true(tw.gs.outfits.owns(p, oid), "%s is a base outfit" % oid)
	assert_false(tw.gs.outfits.owns(p, "huntsman"), "quest outfits are earned")
	assert_eq(str(p.outfit_look["o"]), "archer", "wears the vocation's look")
	assert_eq(p.sprite, "archer")
	var ns := p.net_state()
	assert_eq(str(ns["of"]), "archer", "others see the outfit")
	assert_eq(ns["oc"], [0, 0], "and its own colours")

func test_wearing_another_base_outfit_with_colours() -> void:
	var p := tw.spawn_player("Dresser", "warrior", "town", Vector2i(-1, -1), 5)
	tw.send(p, {"t": Proto.C_OUTFIT_SET, "o": "mage", "a": 0, "c": [7, 3]})
	assert_eq(p.sprite, "mage", "a warrior may look like a mage")
	assert_eq(p.outfit_look["c"], [7, 3])
	assert_eq(p.vocation_id, "warrior", "the vocation does not change")
	var m = tw.last(p, Proto.S_OUTFITS)
	assert_true(m != null and str(m["look"]["o"]) == "mage", "the client is told")

func test_the_server_refuses_what_is_not_owned() -> void:
	var p := tw.spawn_player("Cheater", "warrior", "town", Vector2i(-1, -1), 5)
	tw.gs.outfits.apply(p)
	tw.send(p, {"t": Proto.C_OUTFIT_SET, "o": "huntsman", "a": 0, "c": [0, 0]})
	assert_eq(p.sprite, "warrior", "an outfit not earned")
	tw.gs.outfits.unlock(p, "huntsman")
	tw.send(p, {"t": Proto.C_OUTFIT_SET, "o": "huntsman", "a": 3, "c": [0, 0]})
	assert_eq(p.sprite, "warrior", "addons not earned")
	tw.send(p, {"t": Proto.C_OUTFIT_SET, "o": "huntsman", "a": 0, "c": [99, 0]})
	assert_eq(p.sprite, "warrior", "a colour that does not exist")
	tw.send(p, {"t": Proto.C_OUTFIT_SET, "o": "huntsman", "a": 0, "c": [2, 5]})
	assert_eq(p.sprite, "outfit_huntsman", "the earned outfit is worn")

func test_quests_give_the_outfit_and_its_addons() -> void:
	var p := tw.spawn_player("Recruit", "warrior", "town", Vector2i(-1, -1), 45)
	var xp0 := p.xp
	var q: Defs.QuestDefinition = gd.quests["outfit_warden"]
	var n := _near(p, q.giver)
	tw.send(p, {"t": Proto.C_QUEST_ACCEPT, "npc": n.id, "quest": "outfit_warden"})
	assert_eq(tw.gs.quests.state_of(p, "outfit_warden"), "active")
	p.quests["outfit_warden"]["progress"] = {"0": 30, "1": 30}      # the skeletons and orcs are down
	tw.send(p, {"t": Proto.C_QUEST_TURN_IN, "npc": n.id, "quest": "outfit_warden"})
	assert_true(tw.gs.outfits.owns(p, "warden"), "the watch's tabard")
	assert_eq(tw.gs.outfits.addons_of(p, "warden"), 0, "no addon yet")
	# the first addon: the Orc Chief's signet
	tw.send(p, {"t": Proto.C_QUEST_ACCEPT, "npc": n.id, "quest": "addon_warden_1"})
	tw.gs.inventory.add_item(p, "chief_signet", 1)
	tw.send(p, {"t": Proto.C_QUEST_TURN_IN, "npc": n.id, "quest": "addon_warden_1"})
	assert_eq(tw.gs.outfits.addons_of(p, "warden"), 1, "the plume")
	assert_eq(tw.gs.inventory.count_item(p, "chief_signet"), 0, "the signet was handed over")
	tw.send(p, {"t": Proto.C_OUTFIT_SET, "o": "warden", "a": 1, "c": [0, 0]})
	assert_eq(p.sprite, "outfit_warden_a1", "the outfit with its first addon")
	assert_eq(p.xp, xp0, "outfit quests give no experience")

func test_the_look_is_saved() -> void:
	var p := tw.spawn_player("Keeper", "cleric", "town", Vector2i(-1, -1), 10)
	tw.gs.outfits.unlock(p, "ranger")
	tw.gs.outfits.unlock(p, "ranger", 2)
	tw.send(p, {"t": Proto.C_OUTFIT_SET, "o": "ranger", "a": 2, "c": [4, 9]})
	var back := ServerPlayer.from_record(p.to_record())
	assert_eq(back.outfits, {"ranger": 2})
	assert_eq(back.outfit_look, {"o": "ranger", "a": 2, "c": [4, 9]})

func test_every_look_has_its_art() -> void:
	for o in gd.outfits_cfg.get("outfits", []):
		var masks := [0] if (o.get("addons", []) as Array).is_empty() else [0, 1, 2, 3]
		for a in masks:
			var sid := str(o["sprite"]) + ("_a%d" % a if a > 0 else "")
			assert_true(ResourceLoader.exists("res://assets/characters/%s.png" % sid), "%s sheet" % sid)
			var tex: Texture2D = load("res://assets/characters/%s.png" % sid)
			assert_eq(tex.get_width(), tex.get_height() * 8, "%s has the 8 pose frames" % sid)
		for part in ["primary", "secondary"]:
			for h in o.get("dye", {}).get(part, []):
				assert_true(Color.html_is_valid(str(h)), "%s dye colour %s" % [o["id"], h])
	for c in gd.outfits_cfg.get("colors", []):
		assert_eq((c["shades"] as Array).size(), 3, "%s has light, mid and dark" % c["id"])
