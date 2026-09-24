# Throne of Strings — Reusable Tile Kit (biomes and maps)

Maps are ASCII rows (`resources/maps/<id>.json`); every character is a tile from
`resources/data/tiles.json`. The client blends terrains, draws depth and animations by
itself, so a map author only places characters. See `/tp kit_showcase` in game (built by
`tools/art/kit_showcase.py`) for every biome side by side.

## How the kit works
- **Organic borders:** each ground tile has a `border` priority. Where two terrains meet, the higher one spills a ragged, outlined edge onto the lower one (edges, rounded outer and inner corners). The edge is generated from the terrain's own texture, so a new terrain needs only its base art and a priority.
  Order: water/swamp water 1 < ice 3 < stone floors 10 < sand 20 < mud 22 < dirt 25 < leaf litter 28 < grass 30 < snow 35.
- **Variants:** `<id>_v1`, `<id>_v2`… art is picked per cell by a hash, so large areas never repeat visibly.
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
| `~` | water | no | 1 | sea, rivers, lakes |
| `w` | swamp_water | no | 1 | swamp ponds |
| `_` `c` `d` `u` `x` | town stone, cave, dungeon, sewer, boss floors | yes | 10 | interiors |
| `+` `=` | temple / wood floor | yes | – | house interiors |
| `j` `y` | garden grass / garden flowers (PZ, grass art) | yes | 30 | town gardens |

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

## Structures
| Char | Tile | Notes |
|---|---|---|
| `#` `W` `D` `C` | stone / wood / dungeon / cave walls | autoface + height_px (2.5D fronts) |
| `r` | rock (cliff) | seamless rock mass with a cliff face |
| `B` `k` `H` | battlement / rampart walkway / stairs | city walls you can climb (D-025) |
| `>` | portal | animated void vortex over auto ground |
| `g` `L` | sewer grate / ladder | teleports between floors |
| `o` | fountain base | footprint of the fountain decor |

## Adding a new biome
1. Draw the base ground art (plus `_v1`/`_v2` variants) with a generator in `tools/art/` (e.g. `biome_art.py`), then export it with `tools/sprite_forge.gd`.
2. Add the tile to `tiles.json` with a free symbol and a `border` priority that places it correctly between its neighbours.
3. For decor, draw 32x32 art with the base on the bottom-center (`nature_art.py`), and add a solid tile with `ground` and `decor`.
4. Run the unit tests. `test_depth_rules` must pass.
5. Paint the map with planned shapes and check it in game (`/tp <map>`) with screenshots.
