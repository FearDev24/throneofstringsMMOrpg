# Throne of Strings — Map Editor

A PC dev tool for creating and editing the game's maps without touching code or JSON.
It draws the map with the game's own renderer (`WorldView`: terrain borders, art variants, wall
faces and heights, decor, roofs, portal vortex, water glints, the ambient tint and torches of
dark areas; `EntityView` for NPCs, objects and monsters), so the map looks the same as in game.
It saves `resources/maps/<id>.json` in the exact format the server and client already load.

![Town in the editor](editor_screens/01_town_overview.png)

## Opening it
| How | Command |
|---|---|
| Standalone | `godot --path . res://editor/map_editor.tscn` |
| Open a given map | `godot --path . res://editor/map_editor.tscn -- --open=greenwood` |
| From the game (PC only) | **Map Editor** button on the login screen; **Exit** returns to the login screen |

The editor runs from the project folder (it writes into `res://resources/maps/`), so it is a
development tool: it is not part of the network game, and the button is hidden on mobile.
Without `--open` it opens `town`.

## Screen
- **Top bar:** New, Open, Save, Save as, Validate, Undo, Redo, Test in game, Help, Exit. On the right: map id, name, size, area type and `*unsaved*`.
- **Left panel:**
  - the tools and the brush size (1x1, 3x3, 5x5);
  - the **left / right tile** swatches;
  - four tabs:
    - **Tiles:** the palette, built from `tiles.json` with each tile's art. Groups: Ground, Nature, Water, Walls, Special, Roofs. The search box matches the name or the map symbol.
    - **Things:** decor sprites, interactive objects (training dummy, training statue, depot), lighting.
    - **Creatures:** monster spawns (count, radius, respawn) and NPCs.
    - **Map:** name, area type, size, spawn point, portal target and the list of this map's portals.
- **Right panel:**
  - **Layers:** grid, solid tiles (collision), protection zone, spawn areas, markers, roofs, lighting, NPCs and monsters.
  - The **minimap**: click or drag it to move the camera.
  - The **Selection** inspector, where you edit the selected thing.
- **Status bar:** the tile under the cursor (coordinates, tile, walkable/solid, PZ, what stands there) and tool hints or messages.

## Tools
| Tool | Key | Use |
|---|---|---|
| Paint | B | Left button paints the **left tile**, right button the **right tile**. Brush 1/3/5. Drag to paint strokes. A stroke is one undo step. |
| Rectangle | R | Drag to fill a rectangle. Hold **Shift** for an outline only (walls, fences). |
| Fill | F | Bucket fill: replaces the connected area of the same tile (4 directions). |
| Line | L | Drag from start to end (uses the brush size): roads, rivers, walls. |
| Eraser | E | Paints the **right tile** (the background). It also removes NPCs, objects, portals and spawns under the brush. Decor and roofs are removed with Select + Delete. |
| Eyedropper | I | Left click picks the left tile, right click picks the right tile, then goes back to the previous tool. |
| Select / move | V | Click a portal, spawn, NPC, object, decor, roof or the spawn point to edit it on the right. Drag to move it. **Delete** removes it. Right click deselects. |
| Protection zone | Z | Left = make PZ, right = remove PZ (see below). |
| Spawn point | O | Click where players appear on this map (it must be walkable). |
| Portal | T | Click a tile to add a portal leading to the **Target** map and X/Y set in the Map tab. The target defaults to that map's spawn point. **Paint the portal tile '>'** is on by default (grates `g` and ladders `L` are kept). |
| Place | – | Picked from the Things / Creatures tabs: click to place. Right click or Esc stops. |
| Roof | – | Pick a roof style in Tiles > Roofs, then drag over a house, walls included. |

Palette: left click a tile = left tile; right click a tile = right tile. The left tile has a gold
frame and the right tile a blue one.

### Placing things
- **Decor** (Things tab): big sprites from `assets/objects` (the fountain…), drawn y-sorted like in game.
  - The clicked cell is the bottom-centre of the **footprint** (`x, y, w, h`). The art is centred on it and may rise above it.
  - Change the sprite or footprint in the inspector.
  - Depth rule (docs/ART_STANDARD.md): decor has no collision of its own. Make the footprint's front rows solid with tiles, as the fountain does with `o`.
- **Objects:** training dummy, training statue, depot (the `objects` list).
- **Monster spawns** (Creatures tab):
  - set Count, Radius and Respawn, then click the map;
  - the id is generated as `<map>_<monster>_<n>`, because spawn ids are global on the server;
  - the orange square is the spawn area, with a label showing the monster, the count and the respawn time;
  - one monster of the spawn is drawn at the centre.
- **NPCs** (Creatures tab): any NPC from `npcs.json`, drawn with its sprite and name.
- **Roofs:** drawn like in game, over the house. Turn the **Roofs** layer off to paint inside houses.

### Protection zone
PZ is a flag of the tile in `tiles.json`, so the PZ brush swaps a tile for its **twin** with the
same look and `pz: true`:
- grass `.` ↔ garden grass `j`
- flowers `f` ↔ garden flowers `y`
- tree `T` ↔ garden tree `t`

The twins are found from the tile data (`art` / `ground` + `decor`), so a new twin tile in
tiles.json works without code. Tiles with no twin (dirt, sand…) are left alone and the status
bar says so. For those areas, paint a PZ floor directly: town stone `_`, temple `+`, wood `=`,
stairs `H`, shrine `S`. The **PZ (P)** layer shows the protection zone in blue.

### Lighting
The game lights maps by area type:
- **Town and hunt** areas are fully lit.
- **Cave, dungeon and boss** areas are dark. The game hangs a torch (with a flickering light) on flat wall fronts every few tiles, and gives the player a light.

The editor shows the same torches and ambient tint (the **Lighting** layer turns them off while
you paint). Things > Lighting > **Custom ambient tint** writes the map's optional `ambient`
colour (like the sewers).

## Layers and navigation
| Layer | Key | Shows |
|---|---|---|
| Grid | G | tile grid |
| Solid | C | tiles you cannot walk on (red) |
| PZ | P | protection-zone tiles (blue) |
| Spawns | M | spawn areas with monster, count and respawn |
| Markers | – | spawn point (START), portals with their target, decor/roof footprints while selecting |
| Roofs / Lighting / Creatures | – | the game's roofs, lights and entity sprites |

- **Zoom:** mouse wheel, at the cursor, from 0.25x to 8x; `+` / `-` also work.
- **Pan:** middle-button drag, or Space + drag.
- **Home:** fits the whole map.

## Shortcuts
`F1` in the editor shows them all.

| Keys | Action |
|---|---|
| B R F L E I | Paint, Rectangle, Fill, Line, Eraser, Eyedropper |
| V Z O T | Select/move, Protection zone, Spawn point, Portal |
| 1 2 3 | Brush 1x1, 3x3, 5x5 |
| Ctrl+Z / Ctrl+Y or Ctrl+Shift+Z | Undo / Redo (200 steps) |
| Ctrl+N / Ctrl+O / Ctrl+S / Ctrl+Shift+S | New / Open / Save / Save as |
| Delete | Delete the selection |
| Esc | Cancel a stroke, stop placing, deselect, close a dialog |
| F5 | Test in game |

## New, open, save
- **New:** id (the file name), display name, area type, size (8 to 256 tiles), fill tile and an optional 2-tile border (trees by default). The spawn point starts in the centre.
- **Open:** lists `resources/maps/*.json`. If there are unsaved changes, it asks first (Save / Discard / Cancel).
- **Save:**
  1. Runs the validation.
  2. **Errors block the save**, because the server refuses to start with a broken map.
  3. Warnings are listed after saving.
  4. Click a message to jump to the tile it names.
- **Save as:** writes a copy under a new id and keeps editing the copy. Spawn ids that the original map still uses are renamed, because spawn ids are global.

Validation checks:
- **Map:**
  - valid id;
  - known area type;
  - size, and that width/height match the grid;
  - no unknown tile symbols.
- **Spawn point:** inside the map and walkable.
- **NPCs:** exist in npcs.json, inside the map, on walkable tiles.
- **Objects:** a known type, inside the map.
- **Portals:**
  - inside the map, and never two on one tile;
  - the target map exists;
  - the target position is inside that map and walkable.
- **Spawns:**
  - an id that is unique across all maps;
  - a known monster;
  - count ≥ 1, radius ≥ 0, respawn ≥ 1 s.
  - A warning when the centre is on a solid tile or inside a protection zone.
- **Decor and roofs:** inside the map. A warning for a missing decor sprite or an unknown roof style.

## Test in game (F5)
1. Saves the map; validation errors stop the test.
2. Starts a local dev server: port **7979**, data in `user://editor_test_data`, no backups. It never touches your normal server data.
3. Four seconds later, starts a client that registers or logs in as the dev admin account `admin` (character `Mapper`, warrior).
4. The client types `/tp <map> <spawn x> <spawn y>`, so you land on the spawn point of the map you just saved.

Pressing F5 again restarts both. Exit closes them.

To test by hand:
```powershell
godot --headless --path . -- --server --port=7979 --data-dir=user://editor_test_data --no-backup
godot --path . -- --client --host=127.0.0.1 --port=7979 --auto=admin:editortest:Mapper:warrior --register
# in game chat: /tp <map id> [x y]
```
Players reach a new map in the normal game only through a portal. Add one from an existing map
(for example town) with the Portal tool.

![Test in game](editor_screens/12_test_in_game_client.png)

## File format notes
The editor keeps the format of `docs/DATA_FORMATS.md` exactly. It adds no fields and changes no loader.
- The text is `JSON.stringify(map, "  ")` with no trailing newline, the same output as `tools/build_maps.gd`.
  - Keys keep their order.
  - A key the editor adds goes to its usual place: `ambient` after `spawn_point`; `decor` and `roofs` after `rows`.
  - Numbers that were integers stay integers (`17`, not `17.0`).
  - Optional keys (`ambient`, `decor`, `roofs`) are written only when used, or when the file already had them.
- Loading a map and saving it unchanged gives back the same bytes. An edit followed by its undo does too. `tests/unit/test_map_editor.gd` checks this for every map in `resources/maps`.
- Security: the editor writes only `res://resources/maps/<id>.json`, and ids must match `[a-z0-9_]+` (at most 48 characters). `..`, slashes, drive letters, dots and uppercase are rejected. Files larger than 4 MB are not loaded. The server still validates every map when it starts (`GameData.validate()`).

## Code
| File | Role |
|---|---|
| `editor/map_edit_model.gd` (`MapEditModel`) | The document. Load/save in the exact format, tools (paint, line, rectangle, flood fill, PZ twins), placed things, undo/redo, validation, safe paths. No nodes, so the unit tests drive it directly. |
| `editor/map_editor.gd` + `map_editor.tscn` | The UI: `WorldView` + `ClientState` (unsaved work is shown by putting it in GameData's map table, in the editor process only), input, panels, dialogs, Test in game. |
| `editor/editor_overlay.gd` | Overlays drawn in screen space, so text stays crisp and the map's tint does not touch them. |
| `editor/editor_minimap.gd` | The minimap. |

Screenshots (`docs/editor_screens/`) are real viewport captures from a scripted run:
```
godot --path . res://editor/map_editor.tscn -- --shots=docs/editor_screens
# Linux without a display:  xvfb-run -a godot --path . res://editor/map_editor.tscn -- --shots=docs/editor_screens
```
The run also drives a real mouse stroke and Ctrl+Z / Ctrl+Y through Godot's input and prints `[check]` lines.

## Known limitations
- A tile edit redraws the whole map with the game's renderer, about 40–110 ms on the biggest maps. While you drag, it redraws at most about every 140 ms. Big strokes on 96x64 maps show up in steps.
- The format has no per-cell PZ flag and no hand-placed lights, because the loaders were not changed:
  - PZ is painted by swapping tiles for their PZ twins;
  - torches come from the area type;
  - the tint comes from `ambient`.
- Test in game needs the Godot executable the editor runs with, and free port 7979.
- Resize keeps the top-left corner. Things outside the new size are reported by validation, not moved.
