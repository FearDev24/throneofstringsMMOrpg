# Hunters' Lodge — hunting tasks and hunter ranks (D-058)

Data: `resources/data/hunting.json`. Server: `server/scripts/hunting/hunt_service.gd`. Client:
`client/scripts/ui/hunt_window.gd` (from the Huntmaster's **Hunting tasks** button, or
**Menu → Hunters' Lodge** to follow progress anywhere). Tests: `tests/unit/test_hunting.gd`.

## The Huntmaster
**Huntmaster Corra** stands in Hollowmere by the east garden (town 50,32), mirroring Master
Oren at the training yard. Taking, reporting and buying are done next to her.

## Tasks
- Take up to **3 tasks** at once. Each task names creatures and a kill count, and has a level
  range (so high levels do not farm the easy tasks).
- Every kill of a task's creature by you (any damage dealt counts, like quests) adds one.
- When the count is reached, report to the Huntmaster: **lodge points**, experience and gold.
- Tasks can be repeated. Dropping a task loses its kills.

| Task | Creatures | Kills | Level | Points |
|---|---|---|---|---|
| Vermin Sweep | Rat, Gloomwing, Mire Toad | 50 | 1-25 | 1 |
| Wolf Pack | Wolf | 60 | 5-35 | 2 |
| Goblin Raiders | Goblin | 70 | 6-40 | 2 |
| Walking Thorns | Thornling | 60 | 6-40 | 2 |
| Shell Cracker | Shellback Beetle | 70 | 8-45 | 2 |
| Cold Lights | Rimewisp | 70 | 10-50 | 2 |
| Restless Bones | Skeleton, Ashen Ghoul | 100 | 15-60 | 3 |
| Stonejaws | Stonejaw | 90 | 15-60 | 3 |
| Orc Warband | Orc | 100 | 18-70 | 3 |
| Bog Lurkers | Bog Lurker | 90 | 18-70 | 3 |
| Sand Serpents | Sandcoil | 100 | 20-80 | 3 |
| Hollow Wraiths | Hollow Wraith | 120 | 35+ | 5 |
| Glacier Brutes | Glacier Brute | 120 | 40+ | 5 |
| Scorchbacks | Scorchback | 120 | 40+ | 5 |
| Lair Lords | Orc Chief, Mire Matriarch, Hoarfrost Wyrm | 3 | 30+ | 5 |

## Ranks (the hunter title)
| Points | Rank |
|---|---|
| 10 | Trapper |
| 20 | Tracker |
| 40 | Beastbreaker |
| 70 | Trophy Warden |
| 100 | Master of the Hunt |

The rank is the character's **title**: it shows in the character window and when someone
looks at the character ("You see Aeron (Tracker).").

## Rank shop
Gear sold only to hunters of a rank (all five pieces form the **Huntsman's Regalia** set:
2 pieces +5% speed, 3 pieces +3 health and mana regeneration, 5 pieces +6% weapon and
distance damage):

| Item | Rank | Price |
|---|---|---|
| Trailstalker Boots (rare, level 20) | Trapper | 12,000 |
| Tracker's Hood (rare, level 30) | Tracker | 25,000 |
| Beastbreaker Mail (epic, level 45) | Beastbreaker | 60,000 |
| Trophy Greaves (epic, level 55) | Trophy Warden | 90,000 |
| Huntmaster's Fang (legendary, level 60) | Master of the Hunt | 150,000 |

## Perks (D-062)
`hunting.json → perks` (texts) and `perk_ranks` (the rank each perk needs). All are active:

| Rank | Perk | What it does |
|---|---|---|
| Trapper | Hunter's title | the rank shows on the character and on look |
| Trapper | Rank shop | the Huntsman's Regalia, piece by rank |
| Tracker | **Trail shortcut** | Huntmaster → **Travel** tab: go to the entrance of a hunting ground you have reached (Greenwood, Bramble Hills, Mossy Cave, Ashen Dungeon, Frostfen Reach, Sunscar Wastes, Hollowmere Sewers) for 100 gold |
| Beastbreaker | **Lever shortcut** | Travel tab: go to the lever of a boss you have faced (its Bosstiary entry is "seen") for 300 gold |
| Trophy Warden | **Quick report** | report finished tasks from anywhere (Menu → Hunters' Lodge) |
| Master of the Hunt | **Elite hunts** | elite tasks (below) |

- Travel leaves from the Huntmaster, never during a fight, and the fee is paid with the coins
  carried (then the bank). The hunting grounds reached are saved (`hunting.visited`).
- **Elite tasks** (Master of the Hunt, level 40-50+):

| Task | What | Kills | Reward |
|---|---|---|---|
| Furious Hunt | any **furious** creature (red name) | 10 | 10 pt, 60,000 xp, 15,000 gold, 1 Loom Heart |
| Apex Predators | Glacier Brute, Hollow Wraith, Scorchback | 300 | 8 pt, 70,000 xp, 12,000 gold, 25 Thread Knots |
| Elite Lair Lords | the three lever bosses | 6 | 10 pt, 80,000 xp, 20,000 gold, 2 Loom Hearts |

  Reward items that do not fit in the backpack go to the depot.

## GM (test servers)
`/huntpts <n>` sets your lodge points (and so your rank).

## Weekly board (D-067)
`hunting.json → weekly`. Server: `server/scripts/hunting/weekly_service.gd`. Huntmaster →
**Weekly** tab. Tests: `tests/unit/test_weekly.gd`.

- A new board every **Monday** (UTC), the same all week. It is made for the character's level
  from the creatures of the lodge tasks (no bosses, no elite tasks):
  - **4 kill tasks:** one creature each, 1.5x the kills of its lodge task;
  - **2 delivery tasks:** creature products from the same creatures (8-30 depending on how
    often they drop), brought to the Huntmaster. The items leave the game, which is a sink.
  - When fewer creatures fit the level, deliveries fill the free places.
- **Each task done:** +1 lodge point, +15 soul threads, 40 gold x level. **No experience.**
- **All tasks done:** the weekly chest at the Huntmaster: +3 lodge points, 1 Loom Heart,
  5 Thread Knots.
- GM (test servers): `/weeklyreset` makes a fresh board.

## Task experience (D-067)
Lodge tasks used to give about as much experience as their kills already gave, doubling it,
and the elite ones far more (60,000-80,000). Now a task gives **25% of the experience of its
own kills** (e.g. Glacier Brutes 28,000 → 5,700; Furious Hunt 60,000 → 200). Gold, points and
items are unchanged. The game does not yet have enough content for fast levelling.

## Frayed Ruins tasks (D-068)
For levels 60+: Spindle Hounds (150), Loomstalkers (150), Threadbound Sentinels (120, level 65+)
and Frayed Revenants (140), each 5-6 points, experience 25% of the kills'. The Unspooler counts
for Lair Lords and Elite Lair Lords. These creatures also feed the weekly board at level 60+.
