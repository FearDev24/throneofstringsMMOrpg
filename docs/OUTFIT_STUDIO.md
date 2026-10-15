# Outfit Studio — how outfits are designed (D-091)

The owner's decision of Update 3.1.5: **every outfit is one complete, unique look**. The addon
system is being retired (see `docs/OUTFIT_ADDON_RETIREMENT.md`). A player who earns an outfit
gets its final appearance at once, with nothing more to unlock.

This is the brief for anyone (person or agent) who designs an outfit. Production outfits
(`tools/art/outfit_art.py`, `resources/data/outfits.json`) keep working unchanged until the owner
approves the new designs and authorises the migration.

## 1. The rule
- **One outfit = one complete design.** Headgear, clothes, cloak or mantle, shoulders,
  accessories, ornaments and decorative details are all drawn into the outfit's own sprites.
- **No addons.** There are no "addon 1 / addon 2" versions and no pieces unlocked later.
- **No layers.** No sprite overlays or modular parts assembled at runtime. One outfit, one set of
  sheets: `selected outfit -> complete spritesheet -> its animations`.
- **No recolours as new outfits.** A different colour is what dye is for; a new outfit needs its
  own design and its own silhouette.
- **Quality over quantity.** No outfit reaches production without the owner's visual approval.

### Outfits vs cosmetic effects
The "no layers" rule applies to the **outfit itself**: its clothes, armour and accessories are
always drawn into its complete sheets. A **cosmetic effect** is something else: an aura, energy
wings or a spirit manifestation rendered in its **own VFX layer**, anchored on the character.
It is allowed (D-091 note) as long as it:
- never modifies the body sprite, the equipment, the base animation or the collision, and never
  takes part in picking (clicks go through it);
- never covers telegraphs, monsters, loot or the HUD (it draws below creatures; see
  docs/COSMETIC_FX.md for the layer order, the safety fade and the viewer settings);
- has its own silhouette, its own animation, and entry and exit effects.
Proposals live in `tools/art/cosmetic_fx_lab.py` -> `design/cosmetic_fx/`, tested in the isolated
Godot lab `tools/cosmetic_fx_lab/lab.gd`. None is in the game.

## 2. What every outfit must have
- **Its own design and its own silhouette.** It must be recognisable in game at 16 px, on any
  ground, next to every other outfit (check the collection line-up, section 5). Two outfits that
  only differ in colour, or that blur together at game scale, fail.
- **Front, side and back views** (`_s`, side, `_n`), 16x16 each.
- **The eight poses of every view**, compatible with the game's animation
  (`[IDLE][WALK_A][WALK_B][BLINK][ATTACK_A][ATTACK_B][CAST_A][CAST_B]`, built by
  `outfit_art._frames`: walk legs on rows 13-14, the held tool raised and thrust, a glint on its tip).
- **DawnBringer-32 only** (`art_src/palette.json`, the `db_*` names), plus the project's skin and
  eye anchors; the outline is added by the build. No other colours (production still uses `gold`
  #fcc501 and `bone` / `grey` #c3c4c6 / #989b9a; new work does not).
- **The anchor style** (docs/ART_STANDARD.md, `assets/characters/mage.png`): chibi proportions,
  head and headgear dominant, 1 px dark outline, few shade bands, light from the top-left.
- **Original** proportions and shapes: never traced or paraphrased from another game.

## 3. Readable at 16 px
- Prefer one strong accent over many small ones. Pieces of 1-3 scattered pixels (rows of
  alternating colours, single stitches) read as noise in game: merge them into one clear shape (a
  plume, a seam, a band, a mantle).
- Give each outfit a silhouette mark the others do not have: a wide brim, a plume, wings, a
  mantle, a tall hood, a carried shape. Check it against the closest outfits.
- The tool (staff, spear, halberd...) must stay inside columns and rows 1..14 in every pose,
  including the attack frames (it moves one pixel): draw blades and heads to one side when needed.

## 4. Dye channels
Dye stays an independent system (two parts, primary and secondary, 12 colours). It swaps
colours shade for shade (`client/shaders/outfit_dye.gdshader`), so:
- **A dye channel is a set of colours, and it repaints every pixel of those colours.** A material
  that is not in the channel (wood, metal, skin, eyes, gold work, gems) must never use a colour
  that is in a channel. The build checks this and fails otherwise.
- Channels are cloth (or an equally "dyeable" part such as a plume or glowing thread). Two
  channels must not share a colour either.
- A channel should cover enough of the outfit to be seen in game; a channel of three pixels is
  not worth offering.
- Dye never becomes an addon (no colour unlocked by a quest as a piece of the look).

## 5. Workflow
1. **Brief:** name, who wears it in the world, the silhouette mark, the two dye channels.
2. **Draw a proposal** in `tools/art/outfit_proposals.py` (`PROPOSALS[...]`): palette letters,
   dye channels, three views with rows, walk legs, tool cells, tip, eyes. It reuses the production
   frame builder, so the poses are the game's.
3. **Build:** `PYTHONUTF8=1 python tools/art/outfit_proposals.py`. It runs the checks
   (DB32, dye isolation, drawing area) and writes, in `design/outfit_proposals/`:
   - `<id>_s.png`, `<id>_side.png`, `<id>_n.png`: the sheets (8 poses, 1x);
   - `<id>_board.png`: current production (no addon / both addons) next to the proposal, and the
     proposal's eight poses for each view;
   - `_colecao_nos_chaos.png`: the whole collection on four of the game's grounds;
   - `_cores_das_propostas.png`: every proposal in the twelve colours (wood and metal must stay put).
4. **Look at it** at game scale and on every ground; iterate until it reads as a complete,
   well-drawn character.
5. **Owner's visual approval.** Nothing in `design/` is used by the game. Proposals never
   replace production art on their own.
6. **Integration** only after approval and an explicit go for the migration
   (`docs/OUTFIT_ADDON_RETIREMENT.md`): the approved design moves into `tools/art/outfit_art.py`
   as the outfit's single set of sheets.

## 6. The current proposals (Update 3.1.5)
The five outfits that have addons today were redrawn as definitive looks, choosing what reads
best at 16 px rather than switching every addon on:

| Outfit | Kept | Dropped / changed |
|---|---|---|
| Huntsman | the fur mantle (as grey wolf fur), one red feather | the white quill, the cream fur that read as skin; ash spear shaft out of the dye |
| Ranger | the wide-brimmed hat with a leaf band, the quiver | the hat in wood colours (the staff was dyed with it) |
| Warden | the red crest plume (now the secondary dye), the cape | the skin strip on the back; the halberd kept inside the frame |
| Thread Weaver | the circlet (with a cyan gem), thread at the shoulders | pink thread that shared the robe's colour; scattered stitches become one glowing seam |
| Herald | taller wings (the Second Wings), a plain circlet | the Crown of Eyes (noise at 16 px); the gold staff (in the dye) becomes pale steel |

The four base outfits (Warrior, Archer, Mage, Cleric) are already single looks with no addons;
their review notes (dye channels too small on some) are in the 3.1.5 review package.
