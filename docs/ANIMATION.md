# Strings — Animations and Effects

This covers everything that moves on the client for a character, a spell, a hit or the scenery.
All of it is client-side presentation only:
- the server sends the same `fx` messages as before (the network protocol is unchanged);
- the server never reads any of these looks.

**Rules** (D-042):
- DawnBringer-32 colours from `art_src/palette.json` only;
- pixel-snapped;
- light and subtle;
- no ground shadows;
- no floating or bob on characters or objects;
- original art only.

## 1. Vocations — `client/scripts/world/entity_view.gd`, `resources/data/sprites.json`

**Sheet layout** (16 px frames):
```
[IDLE][WALK_A][WALK_B][BLINK][ATTACK_A][ATTACK_B][CAST_A][CAST_B]
```
- Old 3-frame sheets (`[IDLE][WALK_A][WALK_B]`) still work.
- `EntityView.frame_count()` counts the square frames.
- A pose whose frames a sheet does not have is ignored.

**Art:** `tools/art/char_pose_art.py`.
- The warrior, archer and cleric grids live in `art_src/characters/*.sprite.json`.
- The **mage** was redrawn in the standard style on the owner's request (2026-10-09), with a grid source like the others (`tools/art/char_dirs_art.py`). The old hand-painted sheet is kept in `assets/source/mage_sheet_before_redo.png` (and the original GIF in `assets/source/mage_test.gif`).
- `test_animation` checks the mage's frames 0-2 by hash.

**Per-sprite timing** (`sprites.json`):

| Field | Effect |
|---|---|
| `walk_frames` `[1,0,2,0]` + `stride_px` | Walk cycle driven by the pixels walked, not by a clock. The feet never slide, at any speed. |
| `blink_frame`, `blink_ms` | Idle life: the eyes close for 130 ms every few seconds, out of step between characters. No body motion. |
| `attack_frames` | Played on melee hits, shots and melee strike spells (Crushing Blow, Executioner). |
| `cast_frames` | Played on every other spell and on thrown runes. |
| `pose_ms` | Frame time of the poses. The last pose frame is held for a moment. |
| `idle_bob_ms`, `walk_bob_px` | Stay **0**: no floating or bob. |

**Proof:** `docs/art_screens/animations/vocation_poses.png` (all 8 frames per vocation).

## 2. Spells and runes — `client/scripts/world/spell_fx.gd` + `world_view.gd`

Every spell in `spells.json` gets its look from its data, so a new spell needs no code change.

**How a spell's look is decided** (`SpellFx.signature(sd)`):
- **Type** decides the shape of the effect:
  - projectile + impact;
  - area tiles lighting in sequence;
  - buff sheet;
  - heal size;
  - conjure swirl;
  - rune landing burst.
- **Element / tint.** The element, or for spells without one, the element root in the magic words:

  | Root | Tint |
  |---|---|
  | `pyra` | fire |
  | `gel` | ice |
  | `vol` | energy |
  | `terr`, `silva` | earth |
  | `sanc` | holy |
  | `nekr` | death |
  | `fer` | physical |
  | `kor` | fury |
  | `arcana` | arcane |
  | `sag` | focus |
  | `tul` | party |

  Conjures take the element of the rune they make.
- **Tier:**
  - `min` = lesser (a stub trail);
  - default;
  - `dur` = greater (longer trail);
  - `mor` = supreme (long sparking trail, impact flash).

  Spell id prefixes (`greater_`, `supreme_`) count too.
- **Special cases:**
  - Hurl Blade throws `bolt_blade`;
  - melee strikes get a heavier impact;
  - Cleave spins `fx_cleave`.

`test_animation` checks three things:
- every spell's sheets exist;
- no two spells with different words have the same signature;
- conjured icons and area shapes exist.

**Projectiles.** Animated 4-frame bolts per element (`bolt_*`) and `rune_stone` for thrown runes.
- A pixel trail follows the bolt (`FxTrail`, length by tier).
- The bolt carries a small light.
- `_shot()` returns the flight time, so rune landings are timed to the impact.

**Area tiles.** The tiles are the classic SQM shapes from `resources/data/areas.json`, sent by the server in the `tiles` list.
- `FxTiles` lights them in sequence, outward from the caster (or from the rune's target tile):
  1. the tile's rim flashes;
  2. it fills;
  3. it shrinks away.
- Each tile also plays the element sheet at its own delay.
- Stagger per type: beams race (25 ms per tile), waves roll (50 ms), circles ripple (45 ms).
- Beams also draw a fading light core (`FxBeam`).
- Big elemental circles keep the existing `fx_ult_*` storm.

**Runes:**
- Bursts (circle, cross) light their SQM area.
- Bombs, walls, binding and barriers burst (`hit_<element>` + a flash ring) where the stone lands.
- The field entities then show their own art.

**Heals** (gentle, no flash). Size comes from `SpellFx.heal_size`:
- **Lesser** (`fx_tier: -1`): only the target's green sparkle.
- **Normal:** adds motes rising round the caster (`fx_bless`).
- **Greater:** adds a soft ring.
- **Supreme and party heals:** add a thin column of light (`FxColumn`).
- Holy heals are tinted gold.

**Buffs:** one sheet per buff stat.

| Buff stat | Sheet |
|---|---|
| speed | haste wind |
| damage taken / shielding | shield hexagon |
| mana shield | ward |
| weapon damage / melee | fury |
| distance | focus |
| magic | arcane |
| hp regen | bless |

The words tint the sheet softly: Rush is reddish, Fleet Foot gold.

**Conjures:** the swirl in the rune's element colour. The conjured item's own icon appears beside the caster's hand, holds for a moment and fades. It stays in place, with no motion.

## 3. Combat feedback — `world_view.gd`, `hud_widgets.gd`

- **Damage numbers:**
  - on creatures, in the element's palette colour (`DAMAGE_COLORS`);
  - on players, red.
- **Crit pop.** A hit at least 1.8× the running average (and at least 12):
  - starts one font size step bigger and lighter;
  - snaps back after 80 ms;
  - rises a little higher.

  Whole font sizes only: no smooth scaling.
- **Impact sparks:** `hit_<element>` sheets in the element's own shape. Non-physical hits add a short light.
- **Death fade:**
  1. the death effect plays;
  2. when the server removes the creature, its view flashes pale for 60 ms and fades out over 0.34 s;
  3. the corpse fades in on the same tile.
- **Loot sparkle:** a corpse that still holds loot has a soft pulsing gold frame with twinkles, until the server marks it empty.
- **Level up:**
  - `fx_levelup`, a column of gold light with climbing stars, standing on the character's tile;
  - two rings, a warm light and the "LEVEL N!" text.
- **Target ring:** the thin frame stays and 3-px corner brackets step one pixel out and back, 4 steps a second. The target is red, the followed character green.

## 4. Scenery — `client/scripts/world/ambient_fx.gd`

There are two `AmbientFx` nodes per map:
- **floor** (under creatures);
- **air** (over the world, under roofs).

Both are drawn only within about 22×13 tiles of the camera. The spots are scanned once per map load.

| Effect | Where | Cost |
|---|---|---|
| Grass tufts leaning as a gust rolls across | 1 in 5 plain grass tiles | Redrawn 8×/s, visible cells only |
| Water shimmer lines sliding a pixel | 1 in 3 water tiles (lakes, sewer, swamp) | Same pass as the grass |
| Water glints (existing `WaterGlints`) | Water and fountain | Unchanged |
| Chimney smoke (a stone chimney on the ridge) | House roofs, not slate halls; hidden with the roof | Pool of 18 puffs |
| Torch flames (3-frame `wall_torch`, flickering light) + rising embers | Cave, dungeon and boss walls | Pool of 12 embers; lights off beyond 22×14 tiles |
| Falling leaves | Near trees, outdoors | Pool of 6 |
| Fireflies | Reeds, mushrooms, swamp water; also trees in dark areas (and at night, via the `night` hook) | Pool of 8 |

Particles are plain arrays drawn in one `_draw()`: no nodes, no allocation per frame beyond the tiny arrays, nothing spawned off screen. Nothing moves a character or an object.

## 5. Performance notes (mobile)

- **Effects:**
  - short-lived `Sprite2D`s driven by one tween each, freed at the end;
  - area tiles are **one** node per cast (`FxTiles` draws every cell);
  - a trail is one node per projectile.
- **Scenery:**
  - fixed pool caps (44 particles at most);
  - floor pass redrawn at 8 Hz, not every frame;
  - camera-bounded loops (at most about 45×27 cells).
- **Target ring:** redraws only when its step changes (4 Hz).
- **No shaders added.** No per-pixel work beyond `draw_rect`.

## 6. Proof — `docs/art_screens/animations/`

Real in-game screenshot sequences: local server plus the client under `xvfb-run`, with admin commands sent through chat at least 0.5 s apart.
```bash
python3 tools/anim_proof.py                 # all scenarios: mage cleric warrior archer runes scenery
python3 tools/anim_proof.py mage runes      # some
REBUILD=1 python3 tools/anim_proof.py       # only rebuild strips/GIFs from the last screenshots
python3 tools/anim_strip.py --frames "/tmp/x/f_*.png" --box 640,344,288,160 --scale 2 --strip s.png --gif a.gif
```
- Each clip gives two files:
  - `<scenario>_<clip>_strip.png`: labelled frames, 2× crop;
  - `<scenario>_<clip>.gif`: real-time playback, window pixels.
- Frame times come from the screenshot file names.
- Clips:
  - **mage:** lance, wave, beam, ultimate, supreme heal, haste, mana ward, conjure, supreme lance;
  - **cleric:** frost lance, frost wave, quake wave, endless winter, circle of life, blessing, patch up;
  - **warrior:** melee attack, crushing blow, cleave with death fade, executioner, rush, iron bastion, level up;
  - **archer:** shots, holy bolt, holy nova, piercing spirit, fleet foot, walk, idle;
  - **runes:** ember, frost and storm bursts, shock burst (cross), cinder bomb, venom wall;
  - **scenery:** water and leaves, town chimney smoke, cave torches.

## 7. Environment loops and puzzle feedback (Art Pass 3.1, D-090)
**What moves and why.** Only what is made of fire, cloth, water or light moves; wood, stone and
metal stay still (crates, racks, pillars, roots, trees). Interactive dungeon objects show their
server-validated state in the art (`<sprite>_lit`) and react when used.

**Frames.** `tools/art/ambient_anim_art.py` runs after the art generators and turns frame 0 (the
approved still) into a short loop; its timing goes to `resources/data/sprites.json`
(`idle_frames`, `frame_ms`):

| Kind | Rule | Assets (frames, ms per frame) |
|---|---|---|
| flame | fire pixels (white / yellow / orange) sway 1 px at the tip and change heat | brazier (4, 120), orc_campfire (4, 110), war_altar_lit (4, 115), orc_totem_*_lit (3, 170), chief_seal_lit (3, 160) |
| cloth | the banner's torn hem waves 1 px, travelling down | orc_banner, orc_banner_sign (4, 240) |
| pulse | a DB32 ramp steps brighter / darker together | fungus_cluster (4, 320), stilt_lamp (3, 180), orc_cauldron (4, 260), spring_*_lit and spring_fungus (4, 240-300), sanctum_wellhead_lit (4, 220), sluice_valve_*_lit (3, 160), heart_vein_*_lit (4, 230), brood_cradle_lit (4, 300), mire_heart (4, 260), mire_portal (4, 200) |
| vortex | drawn by its generator with a phase | orc_portal_lit (4, 120) |

**Client.**
- Tile decor and map decor whose art is a strip of square frames loop it (`world_view.gd`
  `_animate_decor`), with a phase per cell so neighbours never move in step, and only near the
  camera.
- Objects animate from 2 frames (`entity_view.gd`); the `_lit` swap reloads the sheet's frames and
  timing, and a change of state seen in view flashes once (not on map load).
- `dungeon_fx.gd`: the server's "altar", "mechanism" (ok / wrong), "door" and "portal" effects show
  a flame column and rune ring, a closing ring and sparks, a shudder and a dull puff, dust, a swirl.
  Right / wrong is shown only to the character who used the object; others see a neutral puff.

**Particles** (`ambient_fx.gd`, 1 px, own budgets):

| Effect | Where | Budget |
|---|---|---|
| smoke | braziers and campfires (via the shared puff budget) | 18 |
| embers | wall torches, braziers, campfires | 12 |
| spores | glowing fungus, mushrooms | 8 (shared with motes) |
| motes | blighted ground | 8 (shared with spores) |
| drips | wet wall fronts over walkable floor, in dark areas | 5 |

**Lights.** Fire and lamp decor in dark areas casts the banded torch light (section 5); only the
lights near the player are on.

**Cost** (measured on the same route as the Art Pass: fortress yard and barracks, the Matriarch
fight, the Verge, at 1366×768 and 1920×1080): 60 fps held before and after, worst frame not worse,
draw calls within ±10%. At most 63 animated decor per map (Blighted Ruins), only the ones near the
camera updated. Not measured on a phone.

**Proof.** Real client bursts (16 frames, 0.1 s apart) as GIFs:
`C:\Projetos\STRINGS_ART_PASS_3_1\animacoes\`.

## Directions
- **Side** (east; west is the same sheet flipped) is the main sheet `<id>.png`, with every pose.
- **Front** (south) and **back** (north) are `<id>_s.png` and `<id>_n.png`, with the side sheet's 8 frames
  (the back's BLINK is its IDLE), so attacks and casts face the target too. On the walk frames one foot lifts
  and the body rises a pixel.
- `EntityView` picks the sheet from the last step: down = front, up = back, sideways = side. Your
  own character also turns with its facing (the turn button, a blocked step). A diagonal
  step faces its side. Whoever attacks or casts at someone turns toward them (mostly sideways =
  the side view facing them, mostly up / down = back / front) and stays so until the next step.
- A sheet without `_s` / `_n` art keeps the old behaviour (up and down keep the side view).
- Every vocation (`tools/art/char_dirs_art.py`) and every outfit with each addon combination
  (`tools/art/outfit_art.py`, the `views` of each outfit, same colours so the dye still works)
  has its front and back sheets. (D-091: addons are being retired; the definitive outfits will
  have one set of front, side and back sheets each, docs/OUTFIT_STUDIO.md.) Monsters and NPCs keep their side sheets.
