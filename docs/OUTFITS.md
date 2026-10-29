# Outfits (D-071)

> **D-091 is in effect (2026-10-29, D-102): addons are retired.** Every outfit is one complete
> look, one sheet per view, with nothing to unlock on top. The owner approved the five refined
> quest outfits and eight new ones (`design/outfit_studio_r2/`); the eight old addon quests now
> give the new outfits. Migration plan and what stays in old saves: docs/OUTFIT_ADDON_RETIREMENT.md.

Tibia-style looks: what a character wears, apart from its vocation. A warrior may dress as a
Ranger and a mage as a Warden. Outfits only change the look: no stats, no experience.

## For players
- **Menu > Outfit** opens the Set Outfit window: a walking preview, arrows to go through the
  outfits owned, the primary and secondary colours, then **Apply**. The outfits still to earn are
  listed with their quest and who gives it.
- **Base outfits** (Warrior, Archer, Mage, Cleric) belong to every character. A new character
  wears its vocation's.
- **Quest outfits** (the quests give no experience and no gold: the reward is the look):

| Outfit | Quest (giver, level): what to bring |
|---|---|
| Huntsman | The Huntsman's Coat (Huntmaster Corra, 10): 50 wolves + 10 wolf pelts |
| Tunnel Delver | Gear for the Deep (Corra, 15, after the Huntsman): 15 bat wings + 10 goblin ears |
| Frostfen Wyrmslayer | The Wyrmslayer's Furs (Corra, 40, after the Huntsman): 20 frost essences + 20 wolf pelts |
| Ranger | Green Like the Forest (Ranger Tamsin, 8): 40 thornlings + 10 thorn bundles |
| Sunscar Nomad | Veil of the Caravans (Tamsin, 12, after the Ranger): 10 bog slime + 5 coil venom |
| Grove Keeper | Keeper of the Grove (Tamsin, 20, after the Ranger): 15 crawler fangs + 10 beetle shells |
| Warden | Join the Watch (Captain Brannoc, 20): 30 skeletons + 30 orcs |
| Tusk Raider | Trophy of the Fortress (Brannoc, 25, after the Warden): the Orc Chief's signet |
| Ashen Exorcist | The Exorcist's Habit (Brannoc, 40, after the Warden): 10 ember scales + 10 frost essences |
| Thread Weaver | The Weaver's Robe (Old Hesk, 14, after "The Thread in the Ice"): 20 frost essences + 10 grave dust |
| Needlebearer | The Needle of the Strings (Hesk, 30, after the Thread Weaver): 1 loom heart + 25 thread knots |
| Portal Chronicler | The Chronicler's Coat (Hesk, 60, after the Thread Weaver): 30 frayed threads |
| Herald | Vestments of the Veil (the Herald, after Chapter I): parked, the outfit is hidden for now |

- The eight new outfits come from the quests that used to give addons. Their ids are still
  `addon_<outfit>_1/2`, so a quest already in progress keeps its progress.
- **Colours:** 12 choices (or the outfit's own) for the primary and the secondary colour. Each
  outfit names which of its colours are dyed (its cloth, not skin, eyes, metal or wood).

## How it works
- Data: `resources/data/outfits.json` (`outfits`: id, name, sprite, base, quest, dye {primary,
  secondary} as hex shades light to dark; `colors`: the choices, each with light, mid and dark
  shades). Quest rewards: `"outfit": "<id>"` (`quests.json`, checked by `GameData.validate`).
- Server: `server/scripts/outfits/outfit_service.gd`. The character keeps `outfits` (outfit ->
  addon bits earned before D-091, kept in the save but never worn) and `outfit_look` ({o, a, c};
  `a` is always 0 now); both are saved. `C_OUTFIT_SET {o, c}` is checked: an owned outfit, a
  colour that exists; an `a` sent by an older client is ignored. A look that is no longer valid
  falls back to the vocation's outfit at login.
- Everyone sees it: the player's sprite is the outfit sheet (`outfit_<id>`, with `_s` / `_n` for
  the front and back views) and the net state carries `of` (outfit) and `oc` (colours).
- Art: `tools/art/outfit_final_art.py` turns the approved Outfit Studio designs
  (`tools/art/outfit_studio_r2_designs.py`) into `art_src/characters/outfit_*.sprite.json`, then
  `tools/sprite_forge.gd` renders them; `--dye` prints the dye channels for `outfits.json`.
  `tools/art/outfit_art.py` is only the frame builder now (it refuses to write its old addon sheets).
- Colours: `client/shaders/outfit_dye.gdshader` swaps the dye colours shade for shade
  (`OutfitLook.material`). Note: in Godot 4 a canvas shader's `COLOR` already holds texture x
  modulate, so the shader keeps only the modulate part.
- Client: `client/scripts/ui/outfit_window.gd`, `client/scripts/world/outfit_look.gd`; the entity
  view reloads the sheet and the colours when they change.
- GM (test servers): `/outfit <id|all>` gives an outfit.
- Tests: `tests/unit/test_outfits.gd` (including an old save with addon bits) and, in the real
  client, `tests/e2e/outfit_e2e.gd` (all 17 outfits worn through the window).

## The Herald outfit
- Chapter I's guide as clothing: a white hooded vestment with eyes woven into the cloth, pale
  wings, a gold circlet and a staff crowned by an open eye, all in one complete look (D-091). Dye: the wings' blues (primary) and the gold (secondary).
- **Aura:** an outfit with `"aura": true` in `outfits.json` glows round its wearer for everyone
  (`EntityView._draw_aura`): a soft light, a ring on the ground that breathes and three motes of
  gold circling. Only this outfit has one.
- Given by the Herald once *The First Threads* (Chapter I) is done.
