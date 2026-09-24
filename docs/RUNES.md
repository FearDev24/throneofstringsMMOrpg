# Runes (design, 2026-09-24)

The user asked for the classic rune system, keeping only the **area** runes plus paralyse,
bombs, magic wall and wild growth, and removing the ones that are not area (single-target).
This is the survey of the classic client's runes and what we implement. Mechanics follow the
reference. Names, words, art and numbers are our own.

## Survey of the classic runes

| Classic rune | Kind | Area? | Decision |
|---|---|---|---|
| Great Fireball | fire damage, round area | yes | **Implemented**: Ember Burst |
| Avalanche | ice damage, round area | yes | **Implemented**: Frost Burst |
| Thunderstorm | energy damage, round area | yes | **Implemented**: Storm Burst |
| Stone Shower | earth damage, round area | yes | **Implemented**: Rock Burst |
| Explosion | physical damage, cross area | yes | **Implemented**: Shock Burst |
| Fire Bomb | 3x3 fire fields | yes | **Implemented**: Cinder Bomb |
| Energy Bomb | 3x3 energy fields | yes | **Implemented**: Spark Bomb |
| Poison Bomb | 3x3 poison (earth) fields | yes | **Implemented**: Venom Bomb |
| Fire Wall | line of fire fields | yes | **Implemented**: Cinder Wall |
| Energy Wall | line of energy fields | yes | **Implemented**: Spark Wall |
| Poison Wall | line of poison fields | yes | **Implemented**: Venom Wall |
| Paralyse | slows a creature | requested | **Implemented**: Binding Rune |
| Magic Wall | temporary wall (blocks walking and missiles) | requested | **Implemented**: Arcane Barrier |
| Wild Growth | temporary bush (blocks walking) | requested | **Implemented**: Bramble Growth |
| Light/Heavy Magic Missile, Fireball, Icicle, Stalagmite, Holy Missile, Sudden Death | single target | no | Removed |
| Fire/Energy/Poison Field | one tile | no | Removed (the bombs and walls cover fields) |
| Intense/Ultimate Healing Rune | single target heal | no | Removed |
| Destroy Field, Disintegrate, Chameleon, Convince Creature, Animate Dead, Soulfire, Cure Poison | single target / utility | no | Removed |

## Our runes

| Rune | Effect | Use: level / magic level | Who can use | Conjure (mage/cleric) |
|---|---|---|---|---|
| Ember Burst | fire, CIRCLE3X3 (37 SQMs) around the target tile | 30 / 1 | all | `fabra runa pyra` |
| Frost Burst | ice, CIRCLE3X3 | 30 / 1 | all | `fabra runa gel` |
| Storm Burst | energy, CIRCLE3X3 | 28 / 1 | all | `fabra runa vol` |
| Rock Burst | earth, CIRCLE3X3 | 28 / 1 | all | `fabra runa terr` |
| Shock Burst | physical, CROSS1X1 (5 SQMs), hits harder | 31 / 2 | all | `fabra runa kor` |
| Cinder Bomb | SQUARE1X1 (3x3) of fire fields, 2 minutes | 27 / 1 | all | `fabra globa pyra` |
| Spark Bomb | 3x3 energy fields | 37 / 2 | all | `fabra globa vol` |
| Venom Bomb | 3x3 venom (earth) fields | 25 / 1 | all | `fabra globa terr` |
| Cinder Wall | WALLFIELD: 5 fire fields across the throw (diagonal version for diagonal throws) | 33 / 2 | all | `fabra murus pyra` |
| Spark Wall | line of 5 energy fields | 41 / 2 | all | `fabra murus vol` |
| Venom Wall | line of 5 venom fields | 29 / 2 | all | `fabra murus terr` |
| Binding Rune | a creature moves 2.5x slower for 10 s | 54 / 3 | cleric | `fabra nexus` |
| Arcane Barrier | wall on a free tile for 20 s: blocks walking and missiles | 32 / 2 | all | `fabra murus arcana` |
| Bramble Growth | bush on a free tile for 45 s: blocks walking | 27 / 2 | cleric | `fabra murus silva` |

- **Using a rune:** hotbar item slot or the Backpack. Attack runes and the Binding Rune fly
  to your current target. Without a target, and always for walls, barriers and growths,
  the next click on the map picks the tile. Range 7 tiles, with line of sight, never
  inside a protection zone. Runes share the attack/support 2 s exhaust with spells.
- **Damage:** the same formula as spells (level/5 + magic level x factor + base), against
  the creature's elemental table. A field hurts a monster when it steps in (or the field
  lands on it) through a condition that keeps ticking (see the classic rules below). The
  XP and loot go to the thrower.
- **Getting runes:** Brom sells every rune and blank runes. Mages and clerics can also
  conjure them from a blank rune with mana (several charges per conjure).

## Classic rules we follow (checked against the reference server's data)

- **Areas (SQMs):** `resources/data/areas.json` holds the classic shapes and every area
  spell or rune names its own. Waves and beams start on the tile in front of the caster and
  turn with the caster; a diagonal throw uses the diagonal grid.

  | Spell / rune (classic analogue) | Area |
  |---|---|
  | Flame Wave, Frost Wave (fire / ice wave) | WAVE4 (1-3-3-5) |
  | Storm Wave, Quake Wave (energy / terra wave) | SQUAREWAVE5 (1-1 then 3x3) |
  | Inferno Wave (great fire wave) | WAVE7 (1-3-3-5-5) |
  | Arc Beam / Great Arc Beam | BEAM5 / BEAM8 |
  | Wide Sweep (front sweep) | WAVE6 (the 3 tiles in front) |
  | Cleave, Fierce Cleave, Taunt (berserk, fierce berserk, challenge) | SQUARE1X1 |
  | Earthbreaker, Holy Nova (groundshaker, divine caldera) | CIRCLE3X3 |
  | Molten Core, Endless Winter (fire / ice ultimate) | CIRCLE5X5 (73 SQMs) |
  | Sky Wrath, Nature's Wrath (energy / earth ultimate) | CIRCLE6X6 (101 SQMs) |
  | Burst runes / Shock Burst / bombs / walls | CIRCLE3X3 / CROSS1X1 / SQUARE1X1 / WALLFIELD |

- **Fields:** fire, energy and venom fields last 2 minutes. Stepping in, or a field landing
  on you, starts a condition that keeps ticking after you leave: burning (20, then 10 x 7),
  electrified (30, then 25) or poisoned (5, going down to 1, about 100 in total). Stepping in
  again renews it.
- **Who steps on a field:** a monster enters a field only if it is **immune** to its element,
  **walks over** that kind of field (`walks_on_fields` in monsters.json: skeletons on venom,
  the Orc Chief on fire), or is **ignoring field damage**. That happens when it is **hit
  while it cannot reach its target**: trapped behind fields, it pushes through. It stops
  ignoring when the condition ends. Every other monster walks around the fields or waits.
