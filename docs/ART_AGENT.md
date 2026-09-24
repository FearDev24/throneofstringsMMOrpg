# Throne of Strings — Pixel Art Agent

An agent that creates original art for the project in the "chunky outlined 16×16" style
(dark outline, 3‑step shading, strong silhouettes, bright eyes).

## Pieces
| File | Role |
|---|---|
| `.claude/agents/pixel-artist.md` | Claude Code subagent: style guide, hard rules, workflow, quality checklist |
| `art_src/palette.json` | Throne of Strings master palette (original), 3‑step ramps per material |
| `art_src/<category>/<id>.sprite.json` | editable sprite sources: pixel grids as text + palette |
| `tools/sprite_forge.gd` | validates grids, adds the outline, exports `assets/<category>/<id>.png`, writes previews |
| `build/art_preview/<id>.png` | 8× frames + 3× in-game previews on grass / stone / dungeon |
| `build/art_preview/_contact.png` | all sprites side by side (consistency check) |

## Using it
In Claude Code, just ask, for example:
- "use o pixel-artist para desenhar o lobo"
- "pixel-artist: crie os 6 monstros e mostre o contact sheet"
- "pixel-artist: refaça os tiles de grama e parede"

The agent reads the game data, draws, renders, **looks at the preview**, fixes problems, and only
then exports into `assets/`. Because `AssetRegistry` prefers `assets/<category>/<id>.png` over
placeholders, the new art shows in game without any code change (restart the client).

## Manual use
```powershell
$g = "$env:USERPROFILE\Desktop\godot\Godot_v4.7.1-stable_win64_console.exe"
& $g --headless --path . --script res://tools/sprite_forge.gd -- art_src/characters/warrior.sprite.json --no-export   # preview only
& $g --headless --path . --script res://tools/sprite_forge.gd -- all                                                 # export everything
& $g --headless --path . --import
& $g --headless --path . --script res://tools/asset_report.gd
```

## Spell icons and effects
`tools/art/spell_art.py` generates the 63 spell icons (`art_src/skills/`) and the effect sheets
(`art_src/effects/`) from `spells.json`: an icon frame (ring colour = attack/heal/support group, gold
= supreme tier, pips = greater/supreme) plus a motif per spell type and element ramp. The effects are
`fx_<element>` (4-frame tile/impact animations for fire, ice, energy, earth, holy, death and physical),
`fx_heal`, `fx_buff` and `fx_mana`, and `bolt_<element>` (a projectile pointing right that the client
rotates). The outputs are ordinary sprite sources, so hand edits work, but rerunning the script
overwrites them.
```powershell
$env:PYTHONUTF8=1; python tools/art/spell_art.py --preview build/art_preview/_spells.png   # review only
python tools/art/spell_art.py                                                              # write sources, then forge
```

## Notes
- Style references (like a commercial sprite sheet) are used only for **style**; the agent must
  design original sprites.
- `assets/characters/mage.png` (the user's own art) has no source in `art_src/`, so the forge never
  touches it.
- Sources are plain text, so they can be versioned, diffed and edited by hand.
