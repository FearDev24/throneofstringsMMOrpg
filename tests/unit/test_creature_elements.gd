extends TestCase
## Every creature is created with weaknesses and resistances for ALL elements (like the
## classic bestiary): a new monster without the full table fails here.

const ELEMENTS := ["physical", "fire", "ice", "energy", "earth", "death", "holy"]

func test_every_creature_has_a_full_element_table() -> void:
	for m in GameData.get_instance().monsters.values():
		for el in ELEMENTS:
			assert_true(m.resistances.has(el), "%s: missing %s modifier" % [m.id, el])
			var v := float(m.resistances.get(el, 0.0))
			assert_true(v >= -1.0 and v <= 1.0, "%s: %s modifier %s must be between -1 (double damage) and 1 (immune)" % [m.id, el, v])

func test_weakness_and_resistance_change_damage() -> void:
	var gd := GameData.get_instance()
	var rng := RandomNumberGenerator.new()
	var sk: Defs.MonsterDefinition = gd.monsters["skeleton"]
	var holy := int(CombatFormula.vs_monster(rng, sk, 100, "holy", false, gd.combat)["damage"])
	var death := int(CombatFormula.vs_monster(rng, sk, 100, "death", false, gd.combat)["damage"])
	var ice := int(CombatFormula.vs_monster(rng, sk, 100, "ice", false, gd.combat)["damage"])
	assert_eq(holy, 150, "skeleton is weak to holy (+50%)")
	assert_eq(death, 0, "skeleton is immune to death")
	assert_eq(ice, 70, "skeleton resists ice (-30%)")
