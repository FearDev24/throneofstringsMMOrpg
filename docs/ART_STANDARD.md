# Strings — Art Standard (immutable rules)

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
- **PC map zoom is always a whole number** (Art Pass 3.1, D-090). A fractional factor with
  nearest filtering draws art pixels 1 and 2 screen pixels wide (measured: 60% of pixel runs of
  odd width at 1.5×, 2% at 2×). Automatic = the largest whole zoom that shows the full 640 px view;
  the player may pick a bigger whole zoom (zoom buttons, Ctrl + wheel) as long as a view of at
  least 30×15 tiles fits, and the map then shows fewer tiles instead of stretching (1366×768:
  1× shows the full view, 2× about 33×18 tiles). Old fractional preferences round to the nearest
  whole zoom. Mobile already used a whole camera zoom.
- The camera follows the player's interpolated position, rounded to whole pixels.

## Characters and creatures: orientation and sheets
(Updated in the Art Pass 3.1 to match the assets and docs/ANIMATION.md; the old text described
3-frame 48×16 sheets and forbade front/back views.)
- Side view facing RIGHT is the base; LEFT is `flip_h = true`.
- The four vocations and the outfits also have a back view (`<id>_n`) and a front view
  (`<id>_s`), used when walking up / down (docs/ANIMATION.md). Monsters and NPCs stay side or
  3/4 views.
- Outfits (D-091, docs/OUTFIT_STUDIO.md): one complete design per outfit, with its own silhouette,
  in all three views and eight poses; no addon versions, no layered parts, no recolours as new
  outfits; dye channels never share a colour with wood, metal, skin or other fixed materials.
- Player sheets: **8 frames of 16×16 (128×16)**: idle, 2 steps, blink, 2 attack, 2 cast.

### Spritesheet
NPC sheets: `[ IDLE ][ WALK_A ][ WALK_B ]`, 3 frames of 16×16 in a **48×16** PNG, facing RIGHT.
- Standing still plays the idle frames; walking alternates WALK_A / WALK_B.
- Frame timing is data-driven per sprite in `resources/data/sprites.json`
  (`frame_ms`, `idle_frames`, `walk_frames`, as frame indices). This lets a 2-frame "breathing"
  idle loop (like the user's test mage: frames 0 and 1 at 100 ms) play smoothly.
- Monsters may extend the sheet with 4 more frames (D-041, docs/MONSTERS.md):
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
   The spilled edge is drawn as a lip lit from the top-left, with a dark lower/right rim and a cast shadow toward the bottom-right. Shores get foam (D-039).
   Ground textures use clustered tones (no dithering); tone patches are small hand-shaped blobs, not noise thresholds. Walls read darker than the floor beside them. Raised details are lit on the top-left; grooves (cracks, joints) have a dark upper wall and a lit lower lip.
   Every variant tiles with every other variant.
   Map shapes follow a planned layout (symmetric gardens, straight avenues), never scattered patches.

## Art Pass 3.1 rules (approved with D-090)
Measured and applied in the Art Pass; they hold for every new asset.
1. **Value per layer.** Floors are mid or dark (L ≈ 50–120 in DB32 luminance); wall tops are 1–2
   value steps darker than the floor next to them; a creature differs from the floor of its
   habitat by at least 15 L on average (check: `mean value` of the sprite without its outline
   against the floor family).
2. **No visible 16 px grid.** Repeating patterns (slabs, bricks, boards) never repeat on the
   tile edge: stones are irregular cells whose edge seeds are shared by the family (Voronoi on a
   torus), boards and stone courses run across the tile edge (end joints only inside a tile),
   earth uses edge-pinned noise. Joints are one value step darker than the stone, not black.
3. **A material per sector / region.** A dungeon sector (yard, barracks, gallery, ritual room)
   or a region (Verge, Rootwood, grottos, drowned abbey, Sanctum) has its own dominant floor;
   never the same floor with a colour filter.
4. **Masses are never single tiles.** A cliff/rock tile `r` alone reads as a tombstone: loose
   stones are boulders `O` (same collision). Decor props stand in small compositions at the
   edges of a room, never on a lure route, a box or a spawn centre.
5. **Arenas keep their playable floor.** Decor goes on tiles that already block (walls, the
   tree ring) so the boss's fairness rules and telegraph marks are untouched; the middle stays
   calm. Ground effects (poisoned pools) also draw corner brackets above the creatures, like the
   telegraph rims, so a big sprite never hides them.
6. **Interactive objects show their state in the art.** Objects with a lit / open state get a
   `<sprite>_lit` frame the client swaps to (totem awake, altar burning, seal open, door ajar,
   portal vortex), besides the glow; decorative props never look interactive.
7. **Light comes from sources.** Braziers, campfires, cauldrons and lamps light their
   surroundings in dark areas with the same banded light as torches, coloured by what burns.
   No blur, no bloom, no continuous gradients.
