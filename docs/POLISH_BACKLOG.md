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
| 9 | General graphics polish | done | Closed 2026-10-06: the asset report shows 315/315 final assets, 0 placeholders. Tiles drawn as ground + decor (trees, barrels, doors) and tiles that reuse another picture ("art") are no longer counted as missing; the 28 rune and conjure spell icons were drawn (`tools/art/rune_skill_art.py`). Done before: 41 final item icons (`tools/art/item_art.py`), corpses, app/launcher icon, wall fronts, town architecture art, spell icons and effects. Placeholders left: only the `void` tile (intentionally black). Door frames: `wood_door` tile (Q) = `door_sill` ground + 16x24 `door_frame_wood` depth decor (lintel, posts, open leaf); the player walks between the posts; used by the 4 town houses. Light pass (D-034): cave, dungeon and boss areas get a darker ambient, a banded warm light around the player and wall torches placed automatically on flat wall fronts (every 6+ tiles), with 3-frame flames and flickering lights (`tools/art/light_art.py`). Checked in the Mossy Cave, the Ashen Dungeon and the sewers |

## Round 2 (user request, 2026-09-23): "Tibia Pocket" look

| # | Item | Status | Notes |
|---|---|---|---|
| 10 | Spell bar: icon only (no spell names) | done | |
| 11 | Organic terrain transitions (no square cut-outs), gardens and trees inside the town | done | Automatic borders: each terrain with `border` priority spills a ragged edge onto lower terrains. Edges, outer and inner corners are generated from the terrain's own texture, so they work for any new biome. Big 32 px trees, pines, bushes and boulders are drawn as y-sorted decor over a `ground` tile. Hollowmere landscaping follows a planned, symmetric design (user feedback: no scattered patches). It has an octagonal plaza cut by a stone cross around the fountain, mirrored flower beds at every door, a tree avenue at the south gate, and mirrored corner gardens (`tools/art/town_layout.py`) |
| 12 | HUD with charm for mobile and PC: ornate frames, joystick, buttons | done (round 1) | `UiArt` generates pixel-exact bronze-rimmed buttons (accent ring, rivets, gloss), an ornate joystick with lit direction notches and a bronze knob. `BronzeStyleBox` is used for every panel, window, button and input |
| 13 | Polish skill graphics, tiles, characters, NPCs, scenery | done | Closed 2026-10-06: rune spells show their rune; conjure spells show the rune with a gold sparkle; spell icons in the spellbook, Codex, vocation card and charms are square and 1x (they were stretched to the row height). Done before:<br>• Walk cycles: the weapon swings 1 px on WALK_A, like the anchor mage's staff.<br>• NPCs turn to face a nearby player.<br>• NPC markers: gold "!" (quest available), "?" (ready to turn in), coin bag (trader).<br>• Palm and snow pine redrawn.<br>• NPCs stroll around their spawn and stop to face nearby players (D-031).<br>• Volume pass (`tools/art/shade_pass.py`): lighter top-left and darker bottom-right tones from the palette ramps, applied to the 3 classes and 4 NPCs.<br>• Attack lunge: players and monsters dash 2 px toward a melee target and back; ranged shots give a 1 px recoil (measured in a real fight).<br>• Monsters redrawn by hand to match the anchor (`tools/art/monster_art.py`): light from the top-left, shade on the bottom-right, darkest tone on the feet. Changes: a grey-brown sewer rat with an eye glint and a tooth; a wolf with a steel-lit back and a red tongue; a goblin with a toothy grin, gold buckle and steel spear tip; an orc with a lit face, dark brow and tusks; a skeleton with deep sockets, teeth and ribs; the Orc Chief relit from its base grid (`tools/art/orc_chief_base.json`). Checked in game in Greenwood. |
| 14 | Reusable tile kit for new biomes and maps (documented) | done | Documented in docs/TILE_KIT.md. New grounds: snow, ice, mud, swamp water, leaf litter, 3 variants each. New decor with depth: palm, cactus, snow pine, dead tree, reeds, mushrooms, boulder. `kit_showcase` map (`/tp kit_showcase`) shows every biome; verified with screenshots |

## Round 3 (user request, 2026-09-24): PC client

| # | Item | Status | Notes |
|---|---|---|---|
| 15 | PC HUD that fills the screen, like the classic desktop client | done | The map is centered between two window columns (one when narrow), with the hotbar and chat under it. Windows dock into the columns and can be minimized. The map size is chosen by the player (Map -/+ or Ctrl+wheel, 0.25 steps, saved). The HUD is switched by hand (Menu > HUD), with a device prompt at startup. Fullscreen/maximize black bars: fixed by using the fractional stretch plus a manual whole-number factor (D-033) |
| 16 | Readable text on PC | done | PC text boost (`UiKit.tsz`: +3 px, floor 10). Names and floating combat text are drawn by the HUD at screen resolution with a dark outline (no blur from the map zoom), hidden under shown roofs. Brighter muted text. Bigger PC hotbar (34 px). PC also shows monster names (overlay). A 2x minimap (100 px tall) sits beside the vitals, with the target frame under the vitals |
| 17 | Login / character screens with atmosphere | done | Dimmed backdrop rendered from the real town map (`tools/render_backdrop.gd` -> `assets/ui/login_bg.png`; rerun after town changes). Gold outlined title with a shadow |
| 18 | PC chat tabs and window sides | done | Chat has two tabs: "Chat" (players, spells) and "Server Log" (system, loot), with up to 60 lines, a `*` marker for unread messages and a pressed look on the active tab. Docked windows have a "<>" button that moves them to the other column; the choice is saved in `ui_prefs.cfg` (`dock_sides`) |
| 19 | Configurable hotkey bar | done | Every bar slot holds a spell, an item (potions) or an action (attack next, stop, best HP/MP potion, quick loot, use/talk/open, chase/stand). Right-click a slot, or use Menu > Hotkeys / the "Keys" button, to open the Hotkey window: Spells/Items/Actions lists, "Change key" (the next key press, Esc cancels; movement/chat keys are reserved) and "Clear slot". PC has 12 slots whose defaults match the old layout (1-6, F1, F2, F, R, X, Space); mobile has 6 slots plus its round action buttons. Layouts are saved per character in `spellbar.cfg [hotbar]`, and old spell-only bars are converted. Keys are saved in `ui_prefs.cfg hotkeys` |
| 20 | Inventory and Backpack in separate windows (PC) | done | "Inventory" = paper doll, armor/def, gold; "Backpack" = the grid. Both dock and open by default; Equip/Bag buttons in the side menu; I toggles both. Drag works across the two windows (checked by unequipping and re-equipping the wand). Mobile keeps the combined window |
| 21 | Bigger equipment slots; windows only in the side columns | done | PC Inventory = paper doll with 38 px slots (icons at 2x). Gold/Armor/Def moved to the Backpack header. A docked window dragged by its title bar never floats: a gold line shows where it will land, and the drop picks the column (left or right of the map's middle) and the place among the column's windows. The battle list stays first on the right. Column choices are saved (`dock_sides`) |
| 22 | Light, pleasant animations (HUD, skills, scenery) | done | HUD: HP/MP bars show the part just lost in a pale tone that shrinks after 0.35 s; hotbar slots flash a bright rim when pressed and when a cooldown ends. Skills: coloured light bursts for elemental hits, heals and area spells, and bolts carry their own light (strong in caves, faint outdoors). Level-up: gold rings, holy sparkle and light; death plays `fx_death`. Scenery: water glints blink on water tiles near the camera and on the fountain basin (nothing floats). Checked with real screenshots |
| 23 | Community quality-of-life (see docs/QOL_IDEAS.md) | done | Loot highlight, look (Shift/right-click), minimap click-to-walk, Backpack Sort (server `inv_sort` + unit test), Quest Tracker, next-level ETA, auto screenshot on level up, party loot split |
| 24 | Per-monster corpses, footstep dust, caster glyph, hotbar tooltips | done | Each monster leaves its own body (`corpse_<monster>` in `tools/art/monster_art.py`; the client picks it from "Dead <Name>", falling back to the generic corpse): a rat on its back, a wolf on its side, a goblin with its spear, an orc with its helm off, a skeleton as a pile of bones. Soft ground (dirt, sand, mud, snow, leaf litter) leaves a small pale puff as someone walks off it. Casting draws a brief ring in the element colour at the caster's feet. Hovering a hotbar slot shows its name, mana, cooldown, level, words and key |
| 25 | No blocking popup at login | done | A "Welcome back" that only reports regenerated stamina goes to the Server Log with a toast. The window only opens for offline-training reports, which have several lines worth reading |
| 26 | Ultimate spells look like ultimates | done | The elemental area spells (Sky Wrath energy, Molten Core fire, Nature's Wrath earth, Endless Winter ice, Holy Nova holy; circles of radius 2+) no longer flash a grid of tiles. Big 32x32 six-frame bursts (`tools/art/ult_fx_art.py` -> `fx_ult_<element>`: lightning strikes, fire explosions, ice spikes, earth eruptions, pillars of light) are scattered over the area, slightly off-grid and out of step, rippling out from the caster, with a shockwave ring and a big light. Damage and costs are unchanged. All five checked in game |
| 27 | Terrain quality: tiles, borders, wall fronts, nature and props | done | Terrain kit v2 (D-039): 8 seam-safe variants for the big grounds, with rare details. Lit border lips and shore foam. Cave and dungeon wall fronts, plus a third stone and wood front. Deep water with animated crests. New decor with depth: stump, log, small rocks, crate, barrel, fence, lamppost, signpost, well, bush and boulder variants. Placed in Hollowmere, Greenwood and the kit showcase. Before/after screenshots in `docs/art_screens/tiles/` |
| 28 | Terrain kit v3: calm biome grounds, murky water, new decor | done | D-040. Snow, ice, mud, leaf litter, swamp and sewer water redrawn calmer (blob patches, drifts), 8 variants for more grounds, boss and sewer flagstones, darker cave rock. Murky water bubbles (`murk_anim`) and a per-liquid shore colour (`foam`). New decor: snow rock, fern, stalagmite, woodpile, placed in the kit showcase, Greenwood, the Mossy Cave and Hollowmere. Screenshots in `docs/art_screens/terrain_v3/` |
| 29 | Windows show items sharp and square | done | 2026-10-02 to 10-06: item cells draw icons square and pixel-perfect (1x or 2x), never stretched by the row. Shops, forge, market, lodge and banker use 2x items; Codex, training, GM panel and spell lists use 1x cells/icons. Checked in game on PC and in the phone layout |

## Round 4 (UI audit, 2026-10-21): seven quick wins

Audit: `docs/ui_polish/2026-10-21_ui_audit.md` (skill game-ui-polish). Verified in the real
client, PC and mobile, with before/after captures (`tests/e2e/ui_audit_e2e.gd`).

| # | Item | Status | Notes |
|---|---|---|---|
| 30 | Interface sentences fully in Portuguese | done | Sentences built from pieces are translated piece by piece with the new `Lang.tf(format, values)` (the template is translated before the values go in). Fixed: daily streak, Hunters' Lodge header and task rows (level, kills, rewards), spell effect descriptions (target, wave, area, buffs), Codex control switch. Tibia vocabulary kept on purpose (Outfit, Bosstiary, Charms, Magic Level, Shielding), as are official names (monsters, items, maps, quests, ranks) |
| 31 | Numbers written the Portuguese way | done | `UiKit.fmt_num` groups thousands with "." in pt-BR ("1.500", "917.800") and "," in English |
| 32 | Bosstiary honest about closed bosses | done | The server sends `closed`; a boss whose dungeon has not opened shows "Em breve" instead of a lever "ready". Plurals spelled out ("1 vez", "mais 1 vitória") |
| 33 | Windows as tall as their content | done | Guild, Friends, Ideas & Tickets, Daily chest, Store and Sound use `auto_height` and fit again after each refresh (no empty panel) |
| 34 | One tab look | done | `UiKit.tab()`: the active tab is the pressed gold button. Hunters' Lodge, Achievements, Market and Forge no longer mark it with "> " |
| 35 | Daily chest: the chest is the focus | done | A big gold "Abrir o baú de hoje (dia N)" button, centred; the streak and the next day in words |
| 36 | Docked windows keep their first controls | done | A docked window is never shorter than 170 px (a saved smaller height grows to it), so tabs and the first button are never cut |

## Round 5 (UI audit, 2026-10-21): the medium items

| # | Item | Status | Notes |
|---|---|---|---|
| 37 | No HP / mana strip across the top of the PC screen | done | It repeated the vitals panel. Off by default; Menu > Interface "Vida e mana no topo da tela" turns it back on. The map and both columns start at the top (`GameHud.top_h()`). Real-client E2E `ui_audit_e2e.gd` phase topbars: on and off by click, 5 / 0 |
| 38 | World map shows the map, not stretched grass | done | Only the part of the view that is on the map is drawn (outside it the texture repeated its edge colour), on a dark parchment with a faint grid. It opens at the biggest zoom where the whole map fits (2x or more), and the view stays on the map while dragging |
| 39 | Store prices readable when Spools are short | done | The price stays gold, its tooltip says how many are missing, and the card has "Faltam N: Recompensas grátis", which opens the free-rewards tab |
| 40 | Battle list filters as pictures | done | Monsters / players / NPCs / party as icons with tooltips (no "Mon/Jog/NPC/Grp"); the chosen one is the pressed gold button. With nothing nearby the sort row hides, so the panel stays small on mobile |
| 41 | Locked pets recognisable | done | Locked cells are lighter grey with a small gold padlock in the corner |
| 42 | Interface options fit their window | done | Shorter labels ("Névoa nas áreas não exploradas"), the details in the tooltip |

## Round 6 (UI audit, 2026-10-21): the small items

| # | Item | Status | Notes |
|---|---|---|---|
| 43 | Bar slot keys readable | done | Short key names on the slot ("Kp 5" -> "Num5", "Space" -> "Spc"; tooltips keep the full name) on a small dark plate, apart from the frame's rivets. The plate also helps the labelled mobile buttons (USAR, SEGUIR) over a busy map |
| 44 | Floating windows open in one place | not needed | They already open centred on the map; only their height differs |
| 45 | Empty chat says what it is for | done | An empty Chat tab says to type below to talk to players nearby; an empty Server Log tab says what appears there |

## Round 7 (UI audit, 2026-10-22): screens that need a place

New capture phase `context` in `tests/e2e/ui_audit_e2e.gd`: NPC talk (Brom, the captain, the banker, the blacksmith), Brom's shop, the item card, the market.

| # | Item | Status | Notes |
|---|---|---|---|
| 46 | Market away from a depot | done | It used to stay on "Loading..." forever. The server now answers `away` and the window says the market opens at a depot and how to get there, at the size of that message |
| 47 | NPC topics capitalised the Portuguese way | done | "Perguntar sobre Trompa de guerra", not "Trompa De Guerra": a lower-case catalogue entry shown as a topic capitalises only its first letter |
| — | NPC talk, shop, banker, item card | checked | No other problem found |

## Round 8 (UI audit, 2026-10-22): a new player's first minute

New capture phase `newbie` (a new account and character with `--register` on the scratch server): the arrival scene, the first tutorial step, the quest tracker, the Quests window; PC and mobile.

| # | Item | Status | Notes |
|---|---|---|---|
| 48 | Opening lines large enough | done | The arrival scene's lines were ~11 px on a full black screen; now `tsz(11)` with more spacing, the waking line `tsz(15)` |
| 49 | Tutorial card title inside its frame | done | The card's lines sit in a small margin: "Tutorial 1 / 8" no longer starts under the gold corner |
| 50 | Mobile first minute: tracker size | to check | On the mobile layout the quest tracker opens large on the left for a new character. The test runs on a PC (the HUD-choice prompt appears too), so this needs a real phone before changing anything |

## Round 9 (2026-10-22): translation sweeps in the code

Static sweeps over the server messages, the client's own texts and the data files (no client run):

| # | Item | Status | Notes |
|---|---|---|---|
| 51 | Last untranslated server messages | done | GM summon, broadcast, the e-mail and website sign-up messages at login, "game master until" |
| 52 | Last untranslated client texts | done | "Drag to resize", "No trade.", the market's amount box |
| 53 | Item descriptions | done | The Leather Backpack and the Woven Pack; a unit test now requires a pt-BR entry for every player-facing data text (`test_ui_polish`), so new content cannot ship in English |
| — | Fixed-width buttons in Portuguese | checked | A sweep found 15 labels longer than their minimum width; Godot buttons grow to fit, and the captures show them whole, so nothing to fix |

## Round 10 (2026-10-22): "what now?" — the next step

The metrics (2026-10-21) show most new characters stop between levels 5 and 10, and the launch review (`docs/launch/2026-10-22_launch_review.md`, suggestion 2) found the first chapter ends near level 3 without pointing anywhere.

| # | Item | Status | Notes |
|---|---|---|---|
| 54 | Next step in the tracker and the Quests window | done | The server picks it (`QuestService.next_steps`, sent with the quest log): up to three quests the character can take now (story first, then nearest its level, never dailies or paused ones) with who gives each and on which map; the hunting task that fits its level (never elite); with nothing open, the level of the next quest. Shown when nothing is tracked, and under the Quests tab. Tests: `test_next_step` (4); real client: tracker and Quests window |

## Round 12 (2026-10-22): level signposts at the town gates

Launch review suggestion 3: 8 of 30 new characters went first to the Bramble Hills (south gate) instead of the Greenwood, and one new warrior died three times to goblins at levels 1-2 and never came back.

| # | Item | Status | Notes |
|---|---|---|---|
| 55 | Signposts at Hollowmere's east and south gates | done | Readable signs (the dungeons' `sign` object, `signpost` art) beside each gate. East: "Portão leste: o Greenwood", rats, wolves and thornlings, levels 1 to 8, "start on this road". South: "Portão sul: as Bramble Hills", goblins and beetles, level 8 and up, "new here? take the east gate first". Levels from the creatures' intended levels (`tools/xp_sim.py`). Map saved through the editor's writer (`tools/resave_maps.gd`). Real client: both read in pt-BR (`ui_audit_e2e.gd` phase signs) |

## Round 13 (2026-10-22): launch review quick wins

| # | Item | Status | Notes |
|---|---|---|---|
| 56 | The "switch HUD?" question is always in front | done | The quest tracker that opens with the HUD a moment later covered its left edge ("arece que você..."); the question now comes to the front |
| 57 | Public server name | done | `server_name` "Strings" (it said "Strings Dev Server" in /api/status). The message of the day is already translated by the client |
| 58 | Wiki plurals | done | "1 criatura · 11 NPCs", "3 pontos": no "(s)" (`plural()` in `tools/wiki/build_wiki.py`); wiki regenerated |
| 59 | Chapter I points onward | done | The Herald's last line of "The First Threads" now sends the player to Warden Elsa at the Portal (the next main quest, "Tracks That End") |
| 60 | Mobile first minute, checked like a real phone | done | `tools/e2e_run.ps1` now also sets "never ask" during a run (restored after), so a mobile capture shows what a phone shows: the tutorial card on the right, the tracker on the left, the centre clear |
| — | Stronger password hashing (200k rounds) | not now | Measured: 20k rounds = 60 ms, 200k = 590 ms per login on this PC, on the game's own thread (every login would stall the server for everyone). The hashing must move off the main thread first |

## Round 14 (2026-10-22): a Help channel

| # | Item | Status | Notes |
|---|---|---|---|
| 61 | Global Help channel | done | Launch review suggestion 4: with at most 15 players a day, nobody met. Every online player hears it, on any map; the channel button cycles Local > Help > Party > Guild; lines show as "[Ajuda] Name: ..." in gold. One message every 20 s per player; muted players and ignore lists hold; metric `help_msg`. Tests: `test_help_channel` (3); real client with two players on different maps (`ui_audit_e2e.gd` phases help_a + help_b) |

## Art round A1 (2026-10-22): the art review, first pass

Art review: `docs/art_review/2026-10-22_art_review.md` (an art-director agent over the real-client captures). This pass takes its items 3 (login, scale) and 5 (creatures that vanish on their floor).

| # | Item | Status | Notes |
|---|---|---|---|
| 62 | Login backdrop at a whole-number scale | done | The 960x540 key art was stretched 1.42x (1- and 2-pixel columns mixed). Now drawn at the smallest whole scale that covers the screen (2x on 1366x768 and 1080p), centred and cropped (`PixelCover` in `game_client.gd`). The art itself (it shows a boss that is still closed) is left for a later pass |
| 63 | Creatures and NPCs read on their floor (rule 1) | done | `tools/art/contrast_check.py` measures it (and `test_art_contrast` holds it): 8 cases were under 15 L. Recoloured one value step: mire toad with an ochre back, fen spitter and bog lurker a step lighter, gloomwing with steel-grey wings and lighter shadows, orc shaman in a purple robe (corpses to match); Warden Elsa in a dark indigo cloak, Huntmaster Corra with a pale wolf pelt, Hilda with a pale shirt. Now every pair is 17 L or more. Before / after: `docs/art_review/img/10_contraste_monstros.png`; checked in the real client (swamp, town, fortress) |

## Art round A2 (2026-10-31): icons for the layout-C tabs and the Spools

| # | Item | Status | Notes |
|---|---|---|---|
| 64 | A Spools icon in the game | done | `icon_spool` (tools/art/menu_icons.py, sprite_forge): a wooden spool wound with gold thread. It sits beside the Store balance, on every price button and on "Buy Spools". `site/img/spool.png` is the same art, so the site and the game match. Capture: `docs/decisoes/loja_icone_carretel.png`; store e2e 38/0 |
| 65 | The mission tracker tab gets its icon | done | `menu_tracker`, a clipboard with ticked lines (it was the only tab with none); "Tracker" is translated ("Rastreador") |
| 66 | Tab icons at 1x | done | They were drawn at 12 px from 16 px art (a non-integer scale, so blurry). Now 16 px |
| 67 | No icon alone on the menu's last row | done | The icon menu spreads its icons evenly over the rows (17 visible: 6/6/5 instead of 8/8/1). Capture: `docs/decisoes/layout_c_abas_icones.png`; layout e2e 20/0 |

## Phone check after layout C (2026-11-04)

The real client with the phone HUD at 1600x720 and 1280x720 (`tests/e2e/mobile_e2e.gd`; 39/0 at each size): none of the PC parts (columns, tabs, icon menu, 24 slots) appears, every control is on the screen and at least 44 px to touch, and 9 main windows open whole and close.

| # | Item | Status | Notes |
|---|---|---|---|
| 68 | The mana potion was cut at the bottom of the phone screen | done | It sat 6 px below the edge since the first HUD. The two potions are now side by side at the bottom of the action cluster, and the chat ends before them (it never covers them, even at 1280x720). Before / after: `docs/decisoes/celular_acoes_antes_depois.png` |
| 69 | "REPOUSO" was cut at the right edge | done | A touch button's label wider than the button (the USE button by a statue) moves inwards instead of leaving the screen (`TouchButton`) |
