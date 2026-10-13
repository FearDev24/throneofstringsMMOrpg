# Mission tracking and HUD polish — 2026-10-10

The existing Godot 2D HUD and window docking remain in place. No sprite, resolution,
protocol, combat, quest reward or hunting rule was changed in this pass.

## Player flow

- Open **Quests / Missões** (J or the existing menu button).
- **Quests**, **Hunting tasks**, and **Completed** separate active quests, active Hunters'
  Lodge kill tasks, and completed quest history.
- **Track / Acompanhar** selects an entry and opens the tracker. **Tracking / Acompanhando**
  deselects it. The small × on a tracker card also deselects only that entry.
- Selection is opt-in and saved locally per character in `ui_prefs.cfg`, section
  `mission_tracking`. Quest and hunt IDs use different prefixes. This is a display
  preference, not account progression; it does not sync between devices.
- Counters and thin progress bars use server quest/hunt messages. Finished objectives
  remain visible until turn-in/report. Done quests and inactive hunt tasks do not appear.
  A repeatable hunt retains its tracking preference if taken again, with fresh server progress.
- Inventory updates request a fresh quest log while either mission window is open, so
  collection objectives stay current without the old three-second tracker polling.
- Details are expandable in the mission list. Tracker cards stay concise.

## Layout

- Docked windows have quiet bronze borders, consistent spacing, and close-button tooltips.
  Standalone windows retain the existing ornate frame.
- PC hotkeys form one centered strip. Map zoom controls sit beside the chat tabs.
- Chat history has a collapse/expand button, saved in the existing HUD preferences. Input,
  channel choice and unread tab indicators stay available. Collapsing does not change map zoom.
- The tracker docks on the left by default on PC (existing side preference takes precedence).
  Mobile opens it below the vitals on the left; it remains draggable and scrollable.

## Verification

- `tests/unit/test_mission_tracking.gd`: per-character persistence, preserving other UI
  preferences, source-ID collisions, real server kill progress, completed/inactive entries,
  repeatable tasks and deselection without changing progression.
- `tests/unit/test_mission_ui.gd`: real window buttons in PC/mobile layouts, track/untrack,
  live state refresh, card width and chat collapse/expand.
- `tools/hud_polish_proof.gd`: renders real Godot UI and the actual town map with deterministic
  sample character/mission data, without a live account or server. Run without `--headless`.
  Screenshots go to `build/hud_polish/`. These are UI proofs, not a production session.

No deployment, release build or Git commit is part of this change.
