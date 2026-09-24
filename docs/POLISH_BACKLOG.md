# Polish backlog (user request, 2026-09-23)

The user's standing request is to focus on polish until they are satisfied, and to resume this
list whenever work continues. Each item is verified concretely: tests plus screenshots from the
real client.

| # | Item | Status | Notes |
|---|---|---|---|
| 1 | Mage animates only while walking | done | `sprites.json` mage idle = frame 0 only; verified with 4 identical idle screenshots |
| 2 | Better house walls and city ramparts; towers the player can climb | done | 3-tile ramparts, corner and gate towers, stairs, wall fronts (2.5D) and vertical battlements (D-025). Tests: `test_town.gd` + screenshots on the wall |
| 3 | Town fountain outline | done | 80x64 fountain decor (stone rim, water, jet) over solid `o` tiles |
| 4 | Roofs shown from outside, hidden when the player is inside | done | Red, slate and thatch roofs; fade out while inside (verified in the depot hall and the temple) |
| 5 | Town underground (sewers) | done | `hollowmere_sewers` map (rats, channels, bridges), grate in the SW plaza, ladder back up; round trip tested |
| 6 | Tibia-like depot (drag items onto it) | done | Drag a backpack item onto a depot on the map to store it (`storage_deposit` + `obj`). The depot window supports drag both ways and docks right. Verified in the client with a real mouse drag |
| 7 | Inventory with all equipment slots (paper doll, drag to equip) | done | 10 slots incl. new neck/ring (+4 jewellery items), slot silhouettes, full backpack grid, drag to equip/unequip/reorder (`inv_move`), movable windows. Tests: `test_inventory_ui.gd` + client drags |
| 8 | Professional HUD | done (round 1) | Changes:<br>• One framed style (gold bevel), used for panels and windows too.<br>• Vitals: portrait, level badge, glossy HP/MP bars, XP % and stamina, plus a status row (battle, PZ, buffs with seconds left).<br>• Target frame with portrait.<br>• Icon buttons (attack, stop, chase/stand, potions with counts, loot, use, menu, list).<br>• Faint empty spell slots.<br>• Battle list rows with creature icon, distance and HP; "Nothing nearby" when empty.<br>• Framed chat, with spell words in orange.<br>• Windows can be moved by their title bar. |
| 9 | General graphics polish | in progress | Done so far: 41 final item icons (`tools/art/item_art.py`), corpses, app/launcher icon, wall fronts, town architecture art, spell icons and effects. Placeholders left: only the `void` tile (intentionally black). Next: door frames, tile transitions (grass/stone edges), a light pass for caves/dungeons |

## Round 2 (user request, 2026-09-23): "Tibia Pocket" look

| # | Item | Status | Notes |
|---|---|---|---|
| 10 | Spell bar: icon only (no spell names) | done | |
| 11 | Organic terrain transitions (no square cut-outs), gardens and trees inside the town | done | Automatic borders: each terrain with `border` priority spills a ragged edge onto lower terrains. Edges, outer and inner corners are generated from the terrain's own texture, so they work for any new biome. Big 32 px trees, pines, bushes and boulders are drawn as y-sorted decor over a `ground` tile. Hollowmere landscaping follows a planned, symmetric design (user feedback: no scattered patches). It has an octagonal plaza cut by a stone cross around the fountain, mirrored flower beds at every door, a tree avenue at the south gate, and mirrored corner gardens (`tools/art/town_layout.py`) |
| 12 | HUD with charm for mobile and PC: ornate frames, joystick, buttons | done (round 1) | `UiArt` generates pixel-exact bronze-rimmed buttons (accent ring, rivets, gloss), an ornate joystick with lit direction notches and a bronze knob. `BronzeStyleBox` is used for every panel, window, button and input |
| 13 | Polish skill graphics, tiles, characters, NPCs, scenery | in progress | Done so far:<br>• Walk cycles: the weapon swings 1 px on WALK_A, like the anchor mage's staff.<br>• NPCs turn to face a nearby player.<br>• NPC markers: gold "!" (quest available), "?" (ready to turn in), coin bag (trader).<br>• Palm and snow pine redrawn.<br>• NPCs stroll around their spawn and stop to face nearby players (D-031).<br>• Volume pass (`tools/art/shade_pass.py`): lighter top-left and darker bottom-right tones from the palette ramps, applied to the 3 classes and 4 NPCs.<br>• Attack lunge: players and monsters dash 2 px toward a melee target and back; ranged shots give a 1 px recoil (measured in a real fight). |
| 14 | Reusable tile kit for new biomes and maps (documented) | done | Documented in docs/TILE_KIT.md. New grounds: snow, ice, mud, swamp water, leaf litter, 3 variants each. New decor with depth: palm, cactus, snow pine, dead tree, reeds, mushrooms, boulder. `kit_showcase` map (`/tp kit_showcase`) shows every biome; verified with screenshots |
