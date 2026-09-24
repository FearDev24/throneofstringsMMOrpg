extends TestCase
## Bestiary: kills count for everyone who hurt the creature, three stages per creature,
## charm points on completion, saved with the character.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()
	tw.clear_monsters("greenwood")

func _kill(p: ServerPlayer, id: String) -> void:
	var m := tw.spawn_monster(id, "greenwood", Vector2i(62, 9))
	tw.gs.combat.damage_monster(p, m, 99999)

func test_kills_unlock_stages_and_charm_points() -> void:
	var p := tw.spawn_player("Hunter", "mage", "greenwood", Vector2i(61, 9), 50)
	for i in 5:
		_kill(p, "rat")
	assert_eq(int(p.bestiary.get("rat", 0)), 5, "5 rats counted")
	var cl := BestiaryService.class_of(tw.gs.data.monsters["rat"])
	assert_eq(BestiaryService.stage_for(5, cl["stages"]), 1, "rats are harmless: stage 1 at 5 kills")
	assert_eq(p.charm_points, 0, "no charm points before completing")
	for i in 45:
		_kill(p, "rat")
	assert_eq(BestiaryService.stage_for(int(p.bestiary["rat"]), cl["stages"]), 3, "50 kills: completed")
	assert_eq(p.charm_points, int(cl["charms"]), "completion gives the class's charm points")

func test_every_attacker_gets_the_kill() -> void:
	var a := tw.spawn_player("Ann", "mage", "greenwood", Vector2i(61, 9), 50)
	var b := tw.spawn_player("Bob", "mage", "greenwood", Vector2i(61, 10), 50)
	var m := tw.spawn_monster("wolf", "greenwood", Vector2i(62, 9))
	tw.gs.combat.damage_monster(a, m, 1)
	tw.gs.combat.damage_monster(b, m, 99999)
	assert_eq(int(a.bestiary.get("wolf", 0)), 1)
	assert_eq(int(b.bestiary.get("wolf", 0)), 1)

func test_bestiary_is_saved_with_the_character() -> void:
	var p := tw.spawn_player("Keeper", "mage", "greenwood", Vector2i(61, 9), 50)
	_kill(p, "orc")
	p.charm_points = 7
	var rec := p.to_record()
	var q := ServerPlayer.from_record(rec)
	assert_eq(int(q.bestiary.get("orc", 0)), 1, "kills survive a save")
	assert_eq(q.charm_points, 7, "charm points survive a save")

func test_every_creature_has_a_bestiary_class() -> void:
	for m in tw.gs.data.monsters.values():
		assert_true(m.bestiary_class in BestiaryService.CLASSES, "%s needs a bestiary_class" % m.id)
