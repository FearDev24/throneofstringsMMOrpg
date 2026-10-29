# Retiring outfit addons — technical proposal and migration plan (D-091)

**Status (2026-10-29): phase 1 implemented (D-102), locally, not deployed yet.** The owner
approved the definitive designs (Outfit Studio round two: 5 refined and 8 new outfits; Patchwork
Knight and Festival Dancer not approved) and gave the go to migrate. Section 4 was decided as
neither (a) nor (b): each of the eight addon quests now gives one of the eight new outfits (same
ids, objectives, requirements and levels; new texts). Phases 2 and 3 are still to come.

Goal: `selected outfit -> one complete spritesheet -> its animations`. No addons, no layers,
no modular parts. Dye stays as an independent system.

## 1. How addons work today (the audit)

| Area | Where | What it holds / does |
|---|---|---|
| Data | `resources/data/outfits.json` | per outfit: `addons: [{name, quest}]` (2 each for the 5 quest outfits), `dye`, `sprite`, `base`, `hidden`, `aura` |
| Quests | `resources/data/quests.json` | 8 addon quests (`addon_<outfit>_1/2` for Huntsman, Ranger, Warden, Thread Weaver), reward `"addon": [outfit, 1\|2]`; the Herald's outfit and addon quests are parked (`docs/parked/herald_outfit_quests.json`), the outfit is `hidden` |
| NPCs | `resources/data/npcs.json` | the addon quests are listed on Captain Brannoc, Huntmaster Corra, Ranger Tamsin and Old Hesk |
| Server | `server/scripts/outfits/outfit_service.gd` | `p.outfits[outfit] = addon bits` (bit 1, bit 2); `addons_of`, `current` masks the worn addons by those owned; `apply` sets `p.sprite = <sprite>_a<N>`; `set_look` validates `a` (anticheat when an addon is not owned); `unlock(p, outfit, addon)` |
| Quest rewards | `server/scripts/quests/quest_service.gd` | `rewards.addon` -> `outfits.unlock(p, id, n)` |
| Save | `server/scripts/entities/server_player.gd` | `outfits` (outfit -> bits) and `outfit_look` `{o, a, c}`, both saved; `a` clamped 0..3 on load |
| Validation | `shared/game_data.gd` | addon rewards and each addon's quest must exist |
| Protocol | `shared/protocol/proto.gd` | `C_OUTFIT_SET {o, a, c}`; `S_OUTFITS {owned: {outfit: bits}, look: {o, a, c}}`; entity state carries `of`/`oc` (outfit and colours) and the sprite id with its `_a<N>` suffix |
| Client | `client/scripts/world/outfit_look.gd` (`sheet(id, addons)` -> `_a1/_a2/_a3`), `client/scripts/ui/outfit_window.gd` (two addon checkboxes, "how to get" lines), `entity_view.gd`, lobby (`auth_service` sends `look`) |
| Art | `tools/art/outfit_art.py` | every outfit x 4 addon masks x 3 views = 60 sheets for the 5 quest outfits (`outfit_<id>[_a1\|_a2\|_a3][_s\|_n]`) |
| GM | `admin_service.gd` `/outfit` | gives an outfit with both addons (bits = 3) |
| Tests | `tests/unit/test_outfits.gd`, `test_animation.gd` (every addon sheet), `test_orc_fortress.gd` (an addon quest in a chain check), `tests/e2e/outfit_e2e.gd` |
| Text | `resources/i18n/pt_BR.json`, `docs/OUTFITS.md`, `docs/ANIMATION.md`, `docs/DECISIONS.md` (D-071), the wiki (`wiki/missoes/addon_*.html`, `wiki/sistemas/outfits.html`, NPC and item pages, `tools/wiki/`) |

## 2. Principles of the migration
- **Nothing a player earned is deleted.** Outfits owned, addon bits, finished addon quests and
  the look worn stay in every save, untouched, until the new system is confirmed in production.
- **Old data stays readable**, so the change can be rolled back by reverting code only.
- **Server and client change together:** the client-build gate (`player_session_service.gd`,
  `Fe4rConst.CLIENT_BUILD` with `min_client_build` / `require_latest_client`) refuses an older
  client with the download link, and the server keeps accepting the old message shape for one
  release.
- **Backups first** (the server's start-up backup, plus a manual archive of `server_data/`
  before the first start of the migrated build).

## 3. Phases

### Phase 0 — now (Update 3.1.5): proposals and documentation
- The definitive designs live in `tools/art/outfit_proposals.py` and `design/outfit_proposals/`,
  isolated from the game. No production file changes.

### Phase 1 — after visual approval: one sheet per outfit (data preserved, addons ignored)
- **Art:** the approved design replaces each outfit's base sheets (`outfit_<id>`, `_s`, `_n`) in
  `tools/art/outfit_art.py`; the `_a1/_a2/_a3` sheets stop being generated and are removed from
  `assets/` (the sprite id with a suffix is never sent any more, see below).
- **outfits.json:** `addons` removed from every outfit (or kept as `legacy_addons` for the record,
  read by nothing); `dye` updated to the approved channels.
- **Server (`outfit_service.gd`):**
  - `apply`: `p.sprite = <sprite>` (no suffix) whatever `a` holds;
  - `current`: returns `a: 0`;
  - `set_look`: accepts and ignores `a` (no anticheat on it any more), so an old client message is harmless;
  - `unlock(p, id, addon > 0)`: never called by content any more; it keeps writing the bit if it ever is (old data shape).
- **Saves:** no change. `p.outfits` keeps its bits (0..3), `outfit_look.a` stays as stored. A
  character who had both addons simply sees the definitive outfit.
- **Protocol:**
  - `S_OUTFITS` keeps `owned: {outfit: bits}` (the client ignores the value);
  - `look.a` is always 0;
  - `C_OUTFIT_SET` still takes an optional `a`;
  - entity `of`/`oc` unchanged;
  - raise `CLIENT_BUILD` and the server's minimum client build, so an old client (that would ask for `_aN` sheets) is told to download the new one.
- **Client:**
  - `outfit_look.sheet` returns the outfit's sheet;
  - `outfit_window.gd` loses the two addon checkboxes and their "how to get" lines;
  - the preview walks the complete look.
- **Quests and NPCs:**
  - the 8 addon quests leave the NPCs' quest lists (no longer offered);
  - an addon quest already *active* in a save stays in the log until completed or abandoned;
  - finishing it gives no addon (the reward line goes);
  - their definitions stay in `quests.json`, marked `"retired": true`, so old saves still resolve them.
- **GM:** `/outfit` gives the outfit (no bits needed).
- **Tests:**
  - `test_outfits.gd` gains: an old save with bits 3 loads, keeps its bits, wears the plain sheet; `C_OUTFIT_SET` with `a` is accepted and ignored;
  - `test_animation.gd` checks the 3 views of each outfit;
  - `test_orc_fortress.gd` drops the addon quest from its list;
  - `outfit_e2e.gd` drops the addon assumption.
- **Text:**
  - i18n strings for addons removed;
  - `docs/OUTFITS.md` rewritten;
  - the wiki addon pages turned into a short "retired" note and the NPC pages updated.

### Phase 2 — confirmation in production
- Run with real players for an agreed period. Watch the logs for anticheat lines about outfits
  (there must be none), and check a sample of saves loads and wears the right sheet.

### Phase 3 — clean-up (only after a second explicit go)
- Move the addon bits into an archive field instead of the live one: `p.legacy["outfit_addons"] =
  {outfit: bits}` and `p.outfits[outfit] = 0` (idempotent, logged, behind a `migrated.d091` mark
  like `migrated.d084`), then drop `a` from `outfit_look` and from the protocol.
- Remove the dead code (`addons_of`, the addon branch of `unlock`, `legacy_addons`).

## 4. The open decision for the owner: what an addon quest becomes
Addons only ever changed the look, and the definitive outfits already include the best of each
addon, so a player who earned addons loses nothing visible. What remains to decide is the eight
addon quests:
- **(a)** retire them (recommended for a clean collection): no longer offered, history kept in
  saves;
- **(b)** keep them as ordinary quests with another reward that is not a look piece (for example
  experience or a bestiary/achievement mark). They must not become dye unlocks: dye is not an addon.

Nothing is deleted under either choice.

## 5. Implications in short
- **Existing saves:** load unchanged; no schema change in phase 1.
- **Characters with addons:** keep their bits (archived in phase 3) and see the definitive look.
- **Database / storage:** JSON saves untouched in phase 1; one idempotent, logged move in phase 3.
- **Selection UI:** the addon checkboxes go; outfits and dye remain.
- **Multiplayer protocol:** same messages; `a` ignored then dropped; one client-build bump.
- **Unlocks and rewards:** outfit quests unchanged; addon quests retired (or re-rewarded, owner's call).
