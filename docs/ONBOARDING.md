# Strings — Onboarding (the first 10 minutes)

Goal: a new player, on a phone or a PC, understands the game in the first 10 minutes and wants
to stay. Decision: D-047 (branch `cloud/onboarding`). Screenshots: `docs/art_screens/onboarding/`.

## 1. Character creation
`client/scripts/ui/screens.gd` (CharacterScreen) + `client/scripts/ui/vocation_card.gd`.
- Four vocation buttons with their sprite. The selected vocation gets a **card**: the real game
  sheet walking in place (its own walk frames from `sprites.json`, no bob), name, role, starting
  health and mana, three strengths and 2-3 **signature spells** (icon, words, unlock level).
  Texts: `onboarding.json` → `vocation_cards`; numbers and spells come from the game data
  (`test_onboarding` checks that every card spell exists and belongs to that vocation).
- **Name rules, live:** under the field the player reads why a name is refused ("Too short",
  "Letters only, with single spaces between words") or the name exactly as it will be saved
  ("You will be known as Sir Rowan." — spaces tidied, words capitalized, like the server does).
  Create is disabled until the name is acceptable. The rules are the server's own
  (`config_character.json`), unchanged; the server still validates every request, and
  `test_onboarding_hud::test_name_rules_match_the_server` checks client and server agree.

## 2. Guided start in Hollowmere (8 steps)
| # | Step | Done when (checked by the server) | Hint points at (Mobile / PC) |
|---|---|---|---|
| 1 | Find your feet | the character is 3+ tiles from where the step began | joystick / your character |
| 2 | Meet Guide Wren | `npc_talk` with the guide NPC (or straight with the Herald) | Wren on the map + TALK button / Wren |
| 3 | Meet the Herald | The Awakening (`story_quest`) handed in to the Herald | the Herald (compass arrow to the sanctuary while far) |
| 4 | Beat a straw dummy | the bestiary kill count of the Straw Dummy grows | nearest dummy (compass arrow while far) + ATK / the Space hotkey slot |
| 5 | Loot what it dropped | the Recruit Cap is in the backpack (or worn) | open loot window or the remains + LOOT / the F slot |
| 6 | Wear your Recruit Cap | the cap is equipped | MENU → Inventory → the cap → Equip / the cap in the docked backpack → Equip |
| 7 | Drink a potion or cast a spell | a cooldown started (potion or spell) | HP button / the F1 slot |
| 8 | Open the Bestiary | `bestiary_get` | MENU → Bestiary / the Beasts button |
Then a "You are ready" card points at Help & Codex and at the Greenwood road.

**One direction at a time (D-083).** Wren tells every newcomer to find the Herald, so the
tutorial does the same: the practice yard comes only after The Awakening is handed in, and
talking to the Herald first also counts for step 2.

**First layout of a newcomer (D-083).** A character whose first story quest is not handed in
follows the story in the **quest tracker** (each story quest is tracked as it begins; decided
once per character, never over choices the player already saved; untracking stops it). On PC
it starts **without the Hunt Analyzer** (empty for a newcomer) and, if this client never chose
a map size, with the biggest map that still leaves a window column. On a phone the tracker ends
above the joystick. Existing characters keep the analyzer and their layout.

- **Guide Wren** (`npcs.json` `guide`, sprite `assets/npcs/guide.png`) stands by the Great Portal,
  next to the arrival point where new characters wake (Chapter I, docs/CHAPTER_1.md). Her topics explain the yard, looting, potions and where to hunt next.
- **Practice yard:** the grass just south of the east road, outside the gate (spawn
  `town_practice_yard`: 3 dummies, 20 s respawn, `block_radius` 0 so they come back while you
  stand there). The **Straw Dummy** (`monsters.json`, class harmless, 12 HP, 4 XP) has the new
  `stationary` flag: it never wanders or chases, and it is not aggressive, so it never starts a
  fight; hit it in melee and its arm swings back for 0-3. It burns well (fire -50%).
- **Recruit Cap** (head, armor 1, value 0: nobody buys it). A dummy killed by a player at the
  fight or loot step who has no cap always drops one (`TutorialService.add_practice_loot`), so
  the loot and equip steps never depend on luck; otherwise it is a 5 % drop.
- **Skippable:** Skip on the card (a second press confirms). Help & Codex > Tutorial replays or
  skips it.
- **Never shown again once done:** progress is saved with the character (below). Characters
  saved before onboarding existed load as "finished, every tip read".

## 3. First-time tips
Shown once per character, then never again (the server keeps the list of read tips):
| Tip | When (client) | Points at |
|---|---|---|
| level_up | a `level_up` fx on yourself | MENU → Spellbook / Spells button |
| death | the `death` message (replaces a low-health tip) | – |
| rune | a rune item appears in the backpack | MENU → Inventory / the backpack |
| party_invite | a `party_invite` message | MENU → Party / Party button |
| low_hp | your health drops to 30 % or less | HP button / the F1 slot |
Tips queue (one at a time, "Got it" or 14 s), and stay clear of open windows and the step card.

## 4. Help & Codex
`client/scripts/ui/codex_window.gd`. Opened from Menu > Help & Codex (mobile), the **Help** button
of the PC menu grid or the **G** key. Tabs, in the UiKit window style:
- **Controls** for the layout in use (a button shows the other layout's).
- **Spells** of your vocation (words, level, mana, what it does) — from `spells.json`.
- **Runes**: what runes are and every rune with its level and use — from `items.json`/`spells.json`.
- **Elements**: the seven elements; "Weak to it" lists only creatures you already studied in the
  Bestiary (stage 2), so the codex never tells more than the Bestiary.
- **Bestiary** and **charm points** (how stages work, a button to open it, your charm points).
- **Tutorial**: progress, Replay, Skip, tips read.

## 5. How it works
Server — `server/scripts/tutorial/tutorial_service.gd` (`GameServer.tutorial`):
- Owns the state `ServerPlayer.tutorial = {step, skipped, tips}`, saved in the character record
  (`"tutorial"`). New characters start at step 1 (`AuthService.new_character_record`).
- Every 250 ms it checks the current step of each online character against the real state; talking
  to the guide and opening the bestiary arrive as events from `NpcService` and `BestiaryService`.
  Nothing a client sends can complete a step: the only intents are `skip`, `restart` and `tip`
  (a known tip id), all rate-limited like every other message.
- Sends `tutorial` on entering the world and on every change; saves when the tutorial ends.
Client:
- `ClientState.tutorial` mirrors the server message.
- `client/scripts/ui/tutorial_hud.gd` (added over the HUD by `GameClient._build_hud`, both
  layouts): the step card, gold corner brackets and a small triangle on each anchor, a compass
  arrow with the distance around the character when the target is off screen, the tips.
  Only brightness pulses: nothing moves or bobs.
- `client/scripts/ui/hint_anchors.gd`: turns anchor ids from `onboarding.json` into on-screen
  rectangles for the layout in use (`joystick`, `btn:<name>`, `slot:<action>`, `menu:<window>`,
  `win:<window>`, `wbtn:<window>:<text>`, `item:<id>`, `self`, `npc:<def>`, `monster:<def>`,
  `corpse`; `a|b` = the first one on screen). The PC menu-grid buttons carry a `window` meta.
- Data: `resources/data/onboarding.json` (steps with mobile/PC texts and anchors, finish card,
  tips, vocation cards, codex texts), loaded by `shared/definitions/onboarding.gd`.

Protocol (added, nothing renamed): client `tutorial {op: skip | restart | tip, id?}`; server
`tutorial {step, index, count, done, skipped, tips}`. See docs/NETWORK_PROTOCOL.md.

## 6. Art
`tools/art/onboarding_art.py` → `art_src/` → `tools/sprite_forge.gd` → `assets/`:
Guide Wren (NPC, 3 frames), Straw Dummy (7-frame creature sheet: stationary, so its walk poses
only tilt the crossbar; ATTACK swings the arm), its remains (`corpse_straw_dummy`) and the
Recruit Cap icon. 16x16, DawnBringer-32 names only, auto outline, light from the top-left, feet
on the last opaque row, no bob and no ground shadow.

## 7. Tests and proof
- `tests/unit/test_onboarding.gd`: data completeness; new / old / damaged saves; the whole
  tutorial through real intents; steps cannot be faked or skipped ahead; skip, restart and tips
  are saved; progress survives a logout through the real login flow; dummies never walk or
  start a fight.
- `tests/unit/test_onboarding_hud.gd`: every hint anchor is on screen in the Mobile (1280x720)
  and PC (1920x1080) HUD; Menu and backpack anchors follow the open windows; tips show once;
  Skip needs a confirmation; client and server name rules agree.
- `python3 tools/onboarding_proof.py [mobile|pc|tips]`: real server + real client under xvfb.
  A brand-new account creates its character through the character screen and plays the whole
  tutorial (mobile: taps on the real buttons; PC: keyboard hotkeys and clicks), then opens the
  codex; `tips` shows each first-time tip (admin commands only create the moments; damage rolls
  are random, so the run takes several low-health shots and the committed set keeps the one that
  shows the tip). The HUD layout is written to `ui_prefs.cfg` before a run, which is what
  Menu > HUD saves.
- Dev actions added for these runs: `!tile x,y` / `!tile <anchor>` (tap a map tile), `!type`,
  `!gotit`; `!tap`, `!key` and `!type` also work on the login and character screens.

## 8. Known limits
- Tips are decided by the client (it is what it sees); only "read" is stored on the server.
- The tutorial runs in Hollowmere only; the yard's dummies are shared by everyone in town.
- Help & Codex texts are English, like the rest of the game.
