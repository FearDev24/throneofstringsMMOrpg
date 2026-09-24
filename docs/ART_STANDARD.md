# Throne of Strings — Art Standard (immutable rules)

## Scale
| Asset | Real pixel size |
|---|---|
| Tile | 16×16 |
| Player / NPC / common monster frame | 16×16 |
| Large monster frame | 32×32 |
| Boss frame | 32×32 or 48×48 |
| Item / skill icon | 16×16 |
| Map object (dummy, statue, depot) | 16×16 |

Never draw big and downscale. Nearest-neighbour only: no bilinear, no anti-aliasing, no smoothing
(project default texture filter = Nearest, 2D transform/vertex snapping on).

## Camera / screen
- Virtual resolution **640×360**, about 40 tiles across, zoom 1. The character is deliberately small.
- Stretch mode `canvas_items`, aspect `expand`, **integer scale**: 2× at 1280×720, 3× on 1080p
  phones. Pixels stay square and crisp. This matches the user's reference (16×16 character shown at
  about 32–48 screen pixels).
- The camera follows the player's interpolated position, rounded to whole pixels.

## Characters: one side view only
Movement is 4-directional, but the art has **only one lateral orientation**:
- RIGHT: base sprite
- LEFT: `flip_h = true`
- UP / DOWN: keep the last horizontal facing
- **Never** create North/South sprites for regular characters.

### Spritesheet
`[ IDLE ][ WALK_A ][ WALK_B ]`: 3 frames of 16×16 in a **48×16** PNG, facing RIGHT.
Bosses use the same layout with 32×32 frames (96×32) or 48×48 frames (144×48).
- Standing still plays the idle frames; walking alternates WALK_A / WALK_B.
- Frame timing is data-driven per sprite in `resources/data/sprites.json`
  (`frame_ms`, `idle_frames`, `walk_frames`, as frame indices). This lets a 2-frame "breathing"
  idle loop (like the user's test mage: frames 0 and 1 at 100 ms) play smoothly.
- Monsters may extend the sheet with 4 more frames (D-038, docs/MONSTERS.md):
  `[IDLE][WALK_A][WALK_B][IDLE_B][PASS_1][PASS_2][ATTACK]` (112×16, bosses 224×32). Frames 0-2 stay
  the classic layout. IDLE_B is a 1-px breathing change, PASS_1/PASS_2 are the passing poses
  of a 4-step walk, ATTACK is held during the attack lunge (`attack_frames`).
- Movement between tiles is interpolated pixel by pixel over the server step time
  (`player_step_ms` = 250 ms by default), so the small animation looks fluid.

## Style anchor
The user's mage (`assets/characters/mage.png`, source `assets/source/mage_test.gif`) is the
**reference for all art**: chibi proportions (big head/headgear ≈ 60% of the height), 3/4 view
turned right with a visible face, signature item vertical on the right, DawnBringer‑32 palette +
the mage's skin tones, near-black 1‑px outline. Details: `.claude/agents/pixel-artist.md`,
palette: `art_src/palette.json`. The Warrior in `art_src/characters/warrior.sprite.json` is the
first approved sprite in this style.

## Depth (mandatory for EVERY new asset — tiles, objects, decor, NPCs, maps)
User rule (2026-09-23): characters must be able to walk behind things and be hidden by them,
and every new asset must follow this BEFORE it is created. `tests/unit/test_depth_rules.gd`
enforces it: a new asset that breaks a rule fails the test suite.
1. **Objects and decor** (trees, bushes, rocks, fountains, depots, dummies, statues, anything
   standing on the ground): the solid **footprint** is only the base/front. The **art rises
   above the footprint** (art taller than footprint x 16 px) and stands on the bottom-center,
   with its base on the second-to-last row (the last row stays free for the outline). They are
   y-sorted by the footprint base; the client fades them to 60% while they hide your own character.
   - Per-tile decor (`tiles.json` `decor`): 1-tile footprint, 32x32 art (e.g. `tree_oak_1`), plus a `ground` tile.
   - Map decor (`maps/*.json` `decor`): `x, y, w, h` = footprint; the art is centered on it and may be taller.
     Make only the front rows solid, and let the far rim hang over walkable ground (see the fountain).
   - Interactive objects (depot, dummies, statues…): 32x32 art on a 1-tile base.
2. **Walls**: every wall tile has `autoface` (front art `<id>_face`) and `height_px` > 0
   (the front row rises above its tile). Battlement-like edges also have `height_px`.
3. **Houses**: roofs in the map's `roofs` rise `lift` tiles (default 1) above the back wall and
   are y-sorted by the facade base.
4. **Creatures** (players, NPCs, monsters): the engine lifts them 3 px (no ground shadows: the user rejected them).
   Sprite art stays 16x16 (bosses 32x32) with the feet on the last opaque row.
5. **Terrain**: ground tiles get a `border` priority, so edges between terrains are organic, never square.
   The spilled edge is drawn as a lip lit from the top-left, with a dark lower/right rim and a cast shadow toward the bottom-right. Shores get foam (D-038).
   Ground textures use clustered tones (no dithering); tone patches are small hand-shaped blobs, not noise thresholds. Walls read darker than the floor beside them. Raised details are lit on the top-left; grooves (cracks, joints) have a dark upper wall and a lit lower lip.
   Every variant tiles with every other variant.
   Map shapes follow a planned layout (symmetric gardens, straight avenues), never scattered patches.
