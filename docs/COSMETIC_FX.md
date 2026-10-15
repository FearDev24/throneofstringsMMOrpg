# Cosmetic effects (spiritual cosmetics) — proposal

Status: **proposal for the owner's review (2026-10-15). Nothing is integrated**: no outfit, save,
combat, collision, protocol or client code uses these effects.

Outfits stay complete looks without addons (D-091). A cosmetic effect is a separate, independent
VFX layer anchored on the character (see the note under D-091 and docs/OUTFIT_STUDIO.md).

## Files
| What | Where |
|---|---|
| Art generator (the ten effects, DB32) | `tools/art/cosmetic_fx_lab.py` -> `design/cosmetic_fx/sheets/*.png`, `manifest.json`, `previews/` |
| Isolated Godot lab (never loaded by the game) | `tools/cosmetic_fx_lab/lab.gd` |
| Review package builder (GIFs, boards, catalogue) | `tools/art/cosmetic_fx_review.py` |

```
python tools/art/cosmetic_fx_lab.py
godot --path . -s res://tools/cosmetic_fx_lab/lab.gd -- --out=<dir> [--only=views,walk,compare,legibility,modes,perf]
python tools/art/cosmetic_fx_review.py <dir> <review_dir>
```
The lab opens a window (it captures the screen): keep it on screen and do not touch it.

## The three kinds
- **A, continuous aura**: a short seamless loop (8-16 frames), few pixels, `back` and `front`
  layers (the half of an orbit behind the body and the half in front). Coroa Espectral,
  Chamas da Alma, Tecelagem Arcana.
- **B, periodic manifestation**: every `interval_s` seconds an entity rises behind the character:
  energy emerges, the figure materialises, a striking action, a short hold, then it dissolves
  into pixels. One `main` layer. Lobo Ancestral, Sentinela Fantasma, Avatar Carmesim,
  Espírito da Floresta, Guardião das Cordas.
- **C, wings**: real frame motion (arm angle, spread and feather fan change every frame), with
  an unfold entry; a side sheet (`<id>_side.png`) for the side views. Asas do Arauto (continuous
  after unfolding), Asas do Abismo (periodic).

## Data (`manifest.json`, the future `resources/data/cosmetics.json`)
`w, h` (frame size), `anchor` (the character's feet: the body's bottom-centre pixel), `frames`,
`frame_ms`, `layers` (`back`/`front` or `main`), `phases` (`enter`, `loop` or
`action`/`hold`/`exit`), `interval_s` (periodic only), `facing` (`same`, `mirror`: flipped when
facing left, `wings`: front sheet behind the body, back view in front of it, side sheet for
left/right), `outfit` (the outfit it was designed with).

## Rendering rules (as implemented in the lab)
1. The effect is plain `Sprite2D`s: no `Area2D`, no collision shape, no input. Picking goes
   through it; the body sprite and its animation are never touched.
2. Layer order on the map: floor and telegraph fills < **cosmetic back/main layer** < creatures
   (y-sorted players, monsters, NPCs, loot) < telegraph rims < HP bars, names < HUD. A
   manifestation therefore can never cover a monster, a corpse or another player. Only the small
   `front` aura layer is a child of its own character and goes over its own body.
3. Back view: the `back`/`front` halves swap; wings are drawn in front of the body.
4. **Safety fade** (always on, not a setting): an effect whose box overlaps a telegraphed cell
   fades to 30 %; a large effect (manifestation, periodic wings) over a hostile creature fades to
   60 %. The lab shows the boss arena with and without this rule.
5. Phase: client side only. A periodic effect's cycle is offset per entity (from its id) so a
   crowd never fires all at once; the server never sends frames.

## Viewer settings (client, `ui_prefs`)
| Setting | Effect |
|---|---|
| Show all (default) | everything |
| Reduce others' effects | other players' effects at 45 % and with reduced particles |
| Only mine | other players' effects hidden |
| Hide large manifestations | other players' manifestations and periodic wings hidden |
| Reduce particles | every sheet without its faint pixels (stepped alpha < 60 %) |

## Proposed integration (after approval only)
- Server: `cosmetics.json` (id, name, how it is earned), an unlocked list in the account save,
  one validated field (`cfx`, an id or empty) in the entity snapshot; the server checks the
  player owns it.
- Client: a `CosmeticFx` node created by `EntityView` when `cfx` is set, with its back sprite in
  a `cosmetic_layer` node of `WorldView` below the entity layer; settings in the Options window.
- Performance measured in the lab: see the review package's `ARQUITETURA_E_PERFORMANCE.md`.

## Second round: Cosmetic FX 2.0 (proposals, 2026-10-15)
- `tools/art/cosmetic_fx_v2.py` writes `design/cosmetic_fx_v2/`, in the same format; round one
  stays untouched in `design/cosmetic_fx/` as the "before".
- **Puppet renderer.** The large manifestations are drawn part by part (ellipses, tapered limbs,
  curved chains, polygons) with a 4-step DB32 ramp, an inner contour, a dark outline and a glow
  ring. Each frame re-renders from joint angles, so in-betweens stay crisp.
- **Seven beats** in every manifestation: prep, energy, enter, anticipation, action, hold, exit.
- **Two alternatives** each for the priority effects: Avatar Carmesim (A "Colosso", B "Furia")
  and Guardiao das Cordas (A "Tecelao Velado", B "Sentinela Tecida").
- **Refined:** both wings (articulated bones, lagging feathers, membrane ripple, fold exit, a
  two-wing side view), Lobo, Espirito da Floresta, Sentinela, Tecelagem.
- **Carried over unchanged:** Coroa Espectral and Chamas da Alma.
- **Lab changes:**
  - `--fx=res://design/cosmetic_fx_v2/` picks the round;
  - exact 2x scale (`content_scale_mode` disabled; the project's fractional stretch gave 2.133x);
  - a simultaneous-manifestation limit (`max_large`): a cycle that would start on a full screen
    waits, and the viewer's own always plays;
  - a fold exit for continuous wings;
  - effect-sized framing;
  - intense scenes: five large manifestations at once in a group and in the boss arena, with and
    without the safety rule and the limit.
- **Package:**
  `python tools/art/cosmetic_fx_review2.py <lab_v1_out> <lab_v2_out> <review_dir>`.
