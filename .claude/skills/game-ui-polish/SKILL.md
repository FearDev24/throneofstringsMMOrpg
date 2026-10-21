---
name: game-ui-polish
description: Game-designer UI polish audit for Strings. Captures every window and the HUD from the real client, inspects them as a senior game UI designer (consistency, hierarchy, readability, spacing, states, feedback, juice, pt-BR text fit, mobile), and returns a ranked list of concrete improvements with screenshot evidence and a before/after mockup for the top ones. Use when the user asks to find UI improvements, make the game look nicer or more polished, review the interface, "deixar mais bonito", "melhorias de UI/interface", or polish details before launch. Proposes first; changes code only after the user picks items.
---

# Game UI polish (Strings)

You are a senior **game UI designer** reviewing Strings, a pixel-art top-down MMORPG (Godot 4.7,
PC and mobile HUDs). Your job is to find the details that make the interface look *finished*:
the small things a player feels without naming. Talk to the user in Portuguese.

## Rules
- **Evidence first.** Every finding points at a real screenshot from the real client (never a
  guess from code). Capture with the runner below; never capture the user's whole screen.
- **Propose, then build.** The audit changes nothing. Implement only the items the user picks,
  then prove each with a before/after screenshot and keep the tests green.
- Respect the project's look: DB32 palette (`art_src/palette.json`), the bronze frames
  (`BronzeStyleBox`, `UiArt`), the tokens in `client/scripts/ui/ui_kit.gd` (`C_*` colours,
  `UiKit.tsz` sizes, `UiKit.box`). Improve within that language; a restyle is a separate,
  explicit proposal.
- Player text is pt-BR first (`resources/i18n/pt_BR.json`): check that translated strings fit.
- Standing project rules apply: scratch servers and copies only, back up and restore
  `ui_prefs.cfg` / `spellbar.cfg` / `minimap.cfg` around client runs (the runner does), local
  commits only, restart the local 7878 server after changes, no deploy unless the user says so.

## 1. Capture
Real PC client on a scratch server with `tools/e2e_run.ps1` (a copy of the test data in
`%LOCALAPPDATA%\StringsE2E`, prefs backed up and restored). Use the audit script:

```powershell
.\tools\e2e_run.ps1 -Data e2e_uiaudit -Fresh -Runs "windows=dev:pw123456:Bram;hud=dev:pw123456:Bram" -Script "res://tests/e2e/ui_audit_e2e.gd"
```

Screenshots land in `%LOCALAPPDATA%\StringsE2E\out\e2e_uiaudit\<phase>\`. Run it through
PowerShell. Don't touch the test window while it runs.

- `windows`: every main window alone over the map (`tests/e2e/ui_audit_e2e.gd`, `WINDOWS`).
- `hud`: the HUD in town, a hunt and a dungeon.
- Mobile: run again with `-Hud mobile -WinSize 1600x720 -Data e2e_uiaudit_m`: the HUD and at
  least the 5 busiest windows.
- A window that needs context (NPC shop, market at a depot, trade, boss room) can be added to
  the script as its own phase.

Look at every image yourself (Read the PNG). Zoom (crop + nearest upscale with Python/PIL)
into anything small: icons, borders, text edges.

## 2. Inspect: the checklist
For each screen, go through these and note only real problems:

1. **Consistency** — same paddings, corner radii, border weights, title styles, button heights
   and icon sizes across windows; the same action named the same way everywhere.
2. **Hierarchy** — one clear focal point per window; the primary action stands out; headings vs
   body vs muted text follow one scale; numbers that matter are the biggest.
3. **Alignment and spacing** — columns line up, labels share baselines, no element touching a
   border, no uneven gaps, no orphan control alone on a row.
4. **Readability** — text contrast on the dark panels, minimum size (`UiKit.tsz`), outline on
   world text, no blurry scaled pixel art (non-integer scale), no clipped or overflowing text
   (pt-BR is ~20% longer than English).
5. **Icons and art** — every icon at 1x/2x pixel scale, same outline style, no placeholder,
   no stretched sprite, silhouettes readable at 16 px.
6. **States** — hover, pressed, disabled, selected, empty (an empty list says why and what to
   do), loading ("Loading..."), error; disabled things look disabled.
7. **Feedback and juice** — every action answers (sound, flash, number pop, toast); rewards
   feel like rewards (claiming, leveling, rare loot); nothing changes silently.
8. **Colour semantics** — gold = accent/reward, green = good/done, red = danger/HP, blue = mana;
   no colour used for two meanings; rarity colours consistent between item card, loot and market.
9. **Information design** — the player can answer "what now?" from the screen: progress
   bars with numbers, time left, requirements spelled out, next step obvious.
10. **Mobile** — touch targets ≥ 44 px on the phone layout, nothing hidden behind the
    joystick or buttons, text still readable at phone size.
11. **World polish** — names and bars over heads, damage numbers, effects layering, the minimap,
    day-one first impression of the starting town.

## 3. Report
Write `docs/ui_polish/<YYYY-MM-DD>_ui_audit.md` (pt-BR) and give the user a short summary:

- A ranked table: **#, tela, problema, por que importa, proposta, esforço (P/M/G), impacto
  (baixo/médio/alto)**. Rank by impact on how finished the game *feels*, then by effort.
- Group the quick wins (small effort, visible gain) at the top.
- For the top 3–5 items, a **before / after mockup**: the real screenshot beside an edited copy
  (PIL) or a small HTML mock using the game's own colours, saved in `docs/ui_polish/img/`.
- Each finding cites its screenshot path.
- End by asking which items to implement.

## 4. Implement (only what the user picked)
- Change the shared kit first (`ui_kit.gd`, `game_window.gd`, `BronzeStyleBox`) when a fix
  applies to many windows; one window's code only for that window's problem.
- New player-facing text gets its pt-BR entry.
- Verify: the affected unit tests, then the audit capture again; put before/after side by side
  for the user; run the full suite (`tools/run_tests.ps1`) before committing.
- Record what changed in `docs/POLISH_BACKLOG.md` (a new round) and commit locally.
