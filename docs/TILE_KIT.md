# Strings — Reusable Tile Kit (biomes and maps)

Maps are ASCII rows (`resources/maps/<id>.json`); every character is a tile from
`resources/data/tiles.json`. The client blends terrains, draws depth and animations by
itself, so a map author only places characters. See `/tp kit_showcase` in game (built by
`tools/art/kit_showcase.py`) for every biome side by side.

## How the kit works
- **Organic borders:** each ground tile has a `border` priority. Where two terrains meet, the higher one spills a ragged, outlined edge onto the lower one (edges, rounded outer and inner corners). The edge is generated from the terrain's own texture, so a new terrain needs only its base art and a priority.
  Order: water/swamp water 1 < ice 3 < stone floors 10 < sand 20 < mud 22 < dirt 25 < leaf litter 28 < grass 30 < snow 35.
- **Variants:** `<id>_v1`…`<id>_v7` art is picked per cell by a hash, so large areas never repeat visibly. Grass, dark grass, flowers, dirt, sand, town stone, cave, dungeon and boss floors, snow, mud, leaf litter and swamp water have 8 variants; ice and sewer floor have 6 (D-040). One or two of them hold a rare detail (pebble, flowers, crack, moss, shell…). Every variant must join every other one (`tools/art/ground_art.py`: edge-pinned noise, details 1 px inside the tile). Review with `python tools/art/tile_sheet.py out.png <ids>`, which picks variants with the client's hash.
- **Border depth:** the spilled edge is a lip lit from the top-left (dark bottom/right rim, a shadow cast to the bottom-right). Solid ground spilling onto a liquid draws a foam line instead of a shadow (D-039). The line takes the liquid's `foam` colour: white surf with broken spray on open water (default), moss scum on swamp water, grime on sewer water (D-040).
- **Water animation:** `water` and `water_deep` use `floor_anim: water_anim` (crest overlay); `swamp_water` and `sewer_water` use `murk_anim` (a bubble rises, pops and leaves a fading ring). Each cell has its own phase, and the overlay is drawn under the borders.
- **Calm textures:** tone patches, hollows and depths are scattered hand-shaped blobs (`biome_art.py` `blobs`), not thresholded noise, which makes angular shapes at 16 px.
- **Depth (mandatory, docs/ART_STANDARD.md "Depth"):**
  - Decor tiles stand on a `ground` tile (`"auto"` = the most common walkable neighbour) and their 32 px art rises above the tile.
  - Walls have `autoface` plus `height_px`.
  - Roofs `lift`.
  - Characters behind things are hidden, and the object turns see-through for your own character.
  - `tests/unit/test_depth_rules.gd` enforces all of this.
- **Floor animations:** walkable tiles with `floor_anim` (the portal vortex) animate at floor level.
- **Layouts:** plan shapes (symmetric gardens, straight avenues, round ponds); never scatter single patches.

## Ground
| Char | Tile | Walk | Border | Use |
|---|---|---|---|---|
| `.` `,` `f` | grass, dark grass, flowers | yes | 30 | plains, meadows |
| `:` | dirt | yes | 25 | roads, paths |
| `s` | sand | yes | 20 | beach, desert |
| `e` | leaf_litter | yes | 28 | forest floor |
| `m` | mud | yes | 22 | swamp ground |
| `n` | snow | yes | 35 | snowfields |
| `i` | ice | yes | 3 | frozen lakes |
| `~` | water (shallow, animated crests) | no | 2 | sea, rivers, lakes |
| `V` | water_deep (animated crests) | no | 1 | open sea, river channels (inside `~`) |
| `w` | swamp_water (bubbles, moss scum shore) | no | 1 | swamp ponds |
| `v` | sewer_water (bubbles, grime shore) | no | 1 | sewer channels |
| `_` `c` `d` `u` `x` | town stone, cave, dungeon, sewer, boss floors | yes | 10 | interiors |
| `+` `=` | temple / wood floor | yes | – | house interiors |
| `j` `y` | garden grass / garden flowers (PZ, grass art) | yes | 30 | town gardens |

### Region grounds (Update 3.0 swamp, Art Pass 3.1 fortress)
| Char | Tile | Walk | Border | Use |
|---|---|---|---|---|
| `0` | marsh_grass | yes | 29 | Mirefen Verge |
| `e` | leaf_litter (Rootwood's dark forest floor since 3.1) | yes | 28 | Rootwood Hollow |
| `8` | peat_floor | yes | 10 | Peat Grottos / Depths, the Matriarch's bog |
| `!` | shallows (animated water) | yes | 4 | fen shallows |
| `$` | ruin_floor (irregular drowned flagstones) | yes | 12 | Sunken Galleries, Drowned Crypts, Blighted Ruins |
| `;` | blight_ground | yes | 24 | Blighted Ruins |
| `[` | sanctum_floor (slabs, pearl light in a few joints) | yes | 11 | the Matriarch's Sanctum |
| `?` | toxic_pool | no | 1 | toxic pits |
| `6` | fort_floor (trodden earth, a few worn flagstones) | yes | 11 | Orc Fortress yard, halls, gatehouse |
| `{` | fort_planks | yes | 9 | Orc Fortress barracks |
| `}` | fort_stone (ashlar) | yes | 10 | fortress gallery, guard hall, lever rooms, Orc Chief arena |
| `\|` | fort_ritual (rough dark stone) | yes | 8 | ritual chambers, arena ring |
| `µ` | cave_moss (mottled moss mat over cave stone, lit tufts) | yes | 11 | Mossy Cave: wall feet and damp corridors |

Free symbols: the ASCII set is used up, except `` ` ``, which `tests/unit/test_map_editor.gd`
keeps as the "unknown symbol" example. Since 2026-10-22, a tile symbol may be **any single
character beyond ASCII** (`µ` cave_moss was the first). Rows stay one character per cell;
nothing reads them as bytes. Pick a character that is easy to tell apart in a text editor.
Before taking a new symbol, a new ground can still re-style a family that only one region
uses, as the leaf litter became the Rootwood's floor.

## Decor (32 px art on a 1-tile base, solid)
| Char | Tile | Ground | Notes |
|---|---|---|---|
| `T` | tree (oak ×3 / pine) | grass | forests, map borders |
| `t` | garden_tree (PZ) | grass | town gardens |
| `Y` | tree_autumn | grass | autumn groves |
| `%` | bush | grass | hedges, plains |
| `O` | boulder | grass | isolated rocks |
| `P` | palm | sand | beaches |
| `Z` | cactus | sand | deserts |
| `N` | snow_pine | snow | snow forests |
| `X` | dead_tree | auto | swamps, wastelands |
| `R` | reeds | auto | swamp and pond edges |
| `M` | mushrooms | auto | forest floor |
| `U` `l` `p` | stump, fallen log, small rocks | auto | forests, road sides, river banks |
| `a` `z` | crate, barrel | auto | shop fronts, camps |
| `F` | fence (one segment spans the tile, rows join) | auto | paddocks, camps (horizontal runs) |
| `I` `J` `G` | lamppost, signpost, well | auto | plazas, gates, road ends, camps |
| `A` | snow_rock (boulder under a snow cap) | snow | snowfields (use it instead of `O` on snow) |
| `E` | fern | auto | forest floor, at the foot of tree clumps |
| `K` | stalagmite | auto | caves, against the chamber walls (never in 2-wide corridors) |
| `h` | woodpile | auto | forges, camps (mirrored pairs) |
| `/` `^` `*` `(` `)` `<` `-` | twisted tree, giant root, fungus, spawn clutch, broken pillar, stilt lamp, drowned bones | auto | the swamp (3.0) |
| `1` `2` `3` `4` `5` | orc banner, weapon rack, barricade (palisade stakes), brazier (lights in the dark), bone pile | auto | the Orc Fortress |
| `'` | decor block: blocks, shows the floor around it | auto | under a map `decor` prop (orc barrels, crates, cages, campfire, cauldron...) |

`%` picks bush / bush_2 / bush_flower and `O` picks boulder / boulder_2 per cell.

## Structures
| Char | Tile | Notes |
|---|---|---|
| `#` `W` `D` `C` | stone / wood / dungeon / cave walls | autoface + height_px (2.5D fronts) |
| `7` `9` `@` `]` | fortress / peat / abbey ruin / sanctum walls | tops darker than their floors (Art Pass 3.1) |
| `r` | rock (cliff) | seamless rock mass with a cliff face; masses of 2×2 or more only (a lone `r` reads as a tombstone: use `O`) |
| `B` `k` `H` | battlement / rampart walkway / stairs | city walls you can climb (D-025) |
| `>` | portal | animated void vortex over auto ground |
| `g` `L` | sewer grate / ladder | teleports between floors |
| `o` | fountain base | footprint of the fountain decor |

## Adding a new biome
1. Draw the base ground art (plus `_v1`…`_v7` variants, 1-2 of them with a rare detail) with a generator in `tools/art/` (e.g. `biome_art.py`), then export it with `tools/sprite_forge.gd`. A liquid gets `"foam": "<hex>"` for its shore line and may use `floor_anim`.
2. Add the tile to `tiles.json` with a free symbol and a `border` priority that places it correctly between its neighbours.
3. For decor, draw 32x32 art with the base on the bottom-center (`nature_art.py`), and add a solid tile with `ground` and `decor`.
4. Run the unit tests. `test_depth_rules` must pass.
5. Paint the map with planned shapes and check it in game (`/tp <map>`) with screenshots.
