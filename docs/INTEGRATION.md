# Integration of the cloud branches (2026-09)

`cloud/integration` = `main` + these branches, merged in this order: `cloud/map-editor`, `cloud/tiles`,
`cloud/monsters`, `cloud/animations`. Nothing was merged into `main`.

## Conflicts and how they were solved
| File | Conflict | Resolution |
|---|---|---|
| `docs/DECISIONS.md` | Each branch added its own `D-038` | Kept all entries, renumbered in merge order: D-038 map editor, D-039 terrain kit v2, D-040 terrain kit v3, D-041 monster roster, D-042 animations. The `D-0xx` references each branch wrote in code comments and docs were renumbered the same way. |
| `resources/data/sprites.json` | Monsters added 7-frame creature timings; animations added stride, blink and pose fields and the vocations | Kept both: the header and `default` come from animations; `mage`, `warrior`, `archer` and `cleric` come from animations; every monster entry comes from monsters. `_notes` documents both sheet layouts. |
| `client/scripts/world/entity_view.gd` | Frame count: monsters had a special case for 7-frame sheets, animations added the general `frame_count()` | `frame_count()` (square frames: 3, 7 or 8) covers both. Idle frames keep the monsters' per-creature phase; walking follows `stride_px` (animations) only while the walk list is playing. The duplicate `attack_frames` declaration left by the auto-merge was removed: one list serves both the monsters' lunge pose and the vocations' `play_pose`. |
| `client/scripts/ui/ui_kit.gd` | Same frame-count logic | Uses `EntityView.frame_count()`. |

## Fix found by looking at the merged game
- `frostfen_reach` (a new map from the monsters branch) was drawn before the terrain kit's `A` snow_rock
  existed. Its 14 snowfield boulders used `O`, a boulder on a grass base, which showed green patches on the
  snow. They are now `A`. Both tiles are solid, so paths and spawns are unchanged.

## Checks
- `sprite_forge.gd -- all`: 463 sprites, 0 errors. Re-forging gives byte-identical PNGs. The `pixel at edge`
  warnings on rune icons were already on `main`.
- Unit tests: 162 tests, 4811 checks, 0 failed. Integration test (`tests/integration/integration_test.gd`,
  real server process + 2 clients): 60 checks, 0 failed.
- Map editor: `tools/editor_open_all.gd` opens the real editor on all 10 maps, including `frostfen_reach` and
  `sunscar_wastes`. Every map has 0 validation errors and 0 warnings, and saving through the editor leaves
  every file byte-identical. `test_map_editor` checks this too.
- Rules:
  - The mage's original 3 frames are pixel-identical to `main`. The animations branch appended 5 pose frames,
    whose only new colour is DawnBringer white.
  - Every changed sprite PNG uses only `art_src/palette.json` colours, except two that were already off the palette
    on `main`: the hand-painted mage (the style anchor) and `ui/login_bg.png` (a scaled, lit render of the game).
  - `idle_bob_ms` and `walk_bob_px` are 0 for every sprite. The only `sin()` motion in new code moves scenery
    particles (embers, leaves, fireflies).
  - None of the new creature names comes from another game. The item "Bat Wing" is a generic term that some
    games also use.

## Screenshots (`docs/art_screens/integration/`)
- `game_01_town.png` … `game_12_sunscar_wastes.png`, `hunting_areas_contact.png`: town and every hunting
  area with its creatures (level-300 admin, monster AI frozen).
- `spells/`: mage spells and runes in action (`tools/anim_proof.py mage runes`), as frame strips and GIFs.
- `editor_<map>.png`: the map editor on every map.
