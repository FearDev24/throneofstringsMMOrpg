# Throne of Strings — Charms (D-045)

Charms finish the bestiary. Completing a creature's entry gives charm points (D-036). Charms turn those points into small bonuses against the creatures you hunt most.

## Rules
1. **Unlock:** a charm costs charm points (`cost`). Points are spent once, and an unlocked charm stays yours.
2. **Bind:** bind an unlocked charm to **one** creature whose bestiary entry is complete (stage 3).
   - A creature holds **one** charm.
   - A charm marks **one** creature at a time.
3. **Remove:** unbinding costs gold: `remove_gold_base + remove_gold_per_level × level` (100 + 20 × level by default).
   - The charm stays unlocked and can be bound again.
   - Points are never refunded.
   - Moving a charm means removing it first, so moving always costs gold.
4. **Procs:** a charm only works against the creature it marks, and only for its owner.

## The charms (`resources/data/charms.json`)
| Charm | Kind | Cost | Effect |
|---|---|---|---|
| Cinder / Rime / Storm / Thorn / Dawn / Grave Sigil | sigil | 50 | Each hit you deal has a 5% chance to add 5% of the creature's max HP as fire / ice / energy / earth / holy / death. The creature's modifier for that element applies (weakness adds, immunity cancels). |
| Fleetfoot | dodge | 40 | 6% chance that its hit misses you entirely. |
| Mirror Ward | mirror | 40 | 6% chance that a hit you take is also dealt back to it, in the hit's element (its resistances apply). It counts as your damage. |
| Last Breath | last_breath | 30 | When its hit leaves you under 30% HP, 20% chance to heal 15% of your max HP. 8 s rest between heals. |
| Wellspring | mana_leech | 25 | Your hits on it restore mana equal to 5% of the damage. |
| Bloodthread | life_leech | 25 | Your hits on it restore health equal to 5% of the damage. |
| Magpie | magpie | 15 | Its corpses hold 25% more gold. Its item chances are ×1.15. Applies when you own the corpse (top damage). |
| Scholar | scholar | 15 | 5% more experience from it. This works with or without Shared Experience, on your own share only. |

The bestiary can award 343 points in total. All thirteen charms together cost 480, so you have to choose.

### Data fields
`id, name, kind, element, cost, chance, pct, hp_below, cooldown_ms, item_mult, text`, plus
`rules {remove_gold_base, remove_gold_per_level, action_cooldown_ms}`.
- `kind` is one of `sigil, dodge, mirror, last_breath, mana_leech, life_leech, magpie, scholar`.
- A sigil's `element` must be one of the six damage elements. For the other kinds, `element` only picks the feedback colour (`physical, heal, mana, life, gold, xp`).
- `GameData.validate()` checks every charm (`CharmDefs.validate`).
- Adding a charm of an existing kind only takes a new JSON entry and an icon.

## Server (`server/scripts/bestiary/charm_service.gd`)
- **Intents:** `charm_unlock {charm}`, `charm_assign {charm, monster}` and `charm_remove {charm}`.
  - Every field is read with `Proto.get_str` (32 chars max).
  - Unknown ids, charms you don't own and creatures you haven't completed are refused and logged as `anticheat`.
  - Intents closer together than `action_cooldown_ms` (250 ms) are dropped. This is on top of the session rate limit.
  - A successful change saves the character at once, so spent points and gold survive a crash.
- **State:** `S_BESTIARY` carries a new `charms {unlocked, assigned, remove_cost}` field. Older clients ignore it.
- **Hooks:**
  - `CombatService.damage_monster` → leeches and sigils;
  - `damage_player` → Fleetfoot before the hit, Mirror Ward and Last Breath after it;
  - `ExperienceService` / `SharedExperienceService` → Scholar;
  - `LootService.create_corpse` → Magpie.
  - A proc's own damage or heal never triggers another proc. A sigil can land the killing blow; the kill counts once.
  - A creature killed by its own blow coming back (Mirror Ward) stops acting at once. `MonsterAIService` checks this before its abilities.
- **Feedback:** `fx {type: "charm", src: player, dst: creature or player, amount, charm, el}`, sent to the map.
- **Persistence:** the character gains `charms_unlocked` (array) and `charms` ({charm: monster}).
  - Saves from before charms load with none.
  - Junk values and bindings of charms you never unlocked are dropped on load.
  - Ids that no longer exist in `charms.json` are ignored and never proc.
- **Admin (dev mode + admin account only):**
  - `/bestiary <monster|all>` completes entries;
  - `/charmpts <n>` sets the charm points;
  - `/charmluck` makes every charm proc (for screenshots and manual tests).

## Client
- **Bestiary window** (`Windows.BestiaryWindow`) has two tabs: **Creatures** (unchanged) and **Charms** (`client/scripts/ui/charms_panel.gd`).
  - Each charm shows its medallion (greyed while locked), its name in its colour, its text, and the creature it marks.
  - Buttons: `Unlock N` (disabled without enough points) and `Bind`, which lists your free completed creatures, each with `Here`.
  - `Remove` asks for a second tap, showing the gold cost ("Sure? 1240g").
- **Proc feedback** (`client/scripts/world/charm_fx.gd`):
  - the charm's name floats above the creature's name plate in the charm's colour (DawnBringer-32);
  - its medallion flashes beside the creature (no drifting);
  - sigils add their element's impact sparks;
  - every proc adds a short light in its colour.

## Art
`tools/art/charm_art.py` writes `art_src/charms/*.sprite.json`, and `tools/sprite_forge.gd` exports `assets/charms/*.png`.
- The icons are 16x16 bronze medallions on a small bail.
- The rim is lit from the top-left. The face is recessed: a dark upper wall and a lit lower lip.
- The raised motif has a dark outline.
- Only DawnBringer-32 colours are used (`test_charms` checks every pixel).
- The medallion shape is original.

Contact sheet: `docs/art_screens/charms/charm_icons.png`.

## Proof
`docs/art_screens/charms/`: the Bestiary creatures tab, the Charms tab, the bind picker, a bound charm, the removal confirmation, and Cinder Sigil and Rime Sigil procs in combat. All come from a real client against a local server under xvfb.

## Tests
- `tests/unit/test_charms.gd` (21 tests):
  - data and icons;
  - unlock, bind and remove rules;
  - the removal cost scaling;
  - cheating attempts (client-sent costs, bad types, huge or unknown ids, made-up messages, bursts, intents before entering the world);
  - each proc kind, including the sigil proc rate over 3000 hits, a sigil kill counting once, and a Mirror Ward kill during the creature's own turn;
  - persistence, including old and tampered saves.
- The integration test binds Mirror Ward over the real network and checks it again after the server restart (`52c`).

## Known limits
- A charm affects only its owner. Party members need their own.
- There is no bosstiary-style second charm tier, and no charm-point refunds.
- Rolls use the server's shared RNG, which is fine for gameplay. The unit tests use a fixed seed.
