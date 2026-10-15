# Outfits (D-071)

> **Design direction (D-091, Update 3.1.5): addons are being retired.** Every outfit is to become
> one complete look with no pieces to unlock (docs/OUTFIT_STUDIO.md). The definitive designs are
> proposals awaiting the owner's approval (`design/outfit_proposals/`) and the migration plan is
> docs/OUTFIT_ADDON_RETIREMENT.md. Until the migration is authorised, the game still works as
> described below. New outfits are designed complete from the start: no new addons.

Tibia-style looks: what a character wears, apart from its vocation. A warrior may dress as a
Ranger and a mage as a Warden. Outfits only change the look: no stats, no experience.

## For players
- **Menu > Outfit** opens the Set Outfit window: a walking preview, arrows to go through the
  outfits owned, the two addons, the primary and secondary colours, then **Apply**. The outfits
  still to earn are listed with their quest and who gives it.
- **Base outfits** (Warrior, Archer, Mage, Cleric) belong to every character. A new character
  wears its vocation's.
- **Quest outfits**, each with **two addons**, each addon from its own quest:

| Outfit | Quest (giver, level) | Addon 1 | Addon 2 |
|---|---|---|---|
| Huntsman | The Huntsman's Coat (Huntmaster Corra, 10): 50 wolves + 10 wolf pelts | Feathered Hood (15): 15 bat wings + 10 goblin ears | Fur Mantle (40): 20 frost essences + 20 wolf pelts |
| Ranger | Green Like the Forest (Ranger Tamsin, 8): 40 thornlings + 10 thorn bundles | Leaf Band (12): 10 bog slime + 5 coil venom | Quiver (20): 15 crawler fangs + 10 beetle shells |
| Warden | Join the Watch (Captain Brannoc, 20): 30 skeletons + 30 orcs | Crest Plume (25): the Orc Chief's signet | Watch Cape (40): 10 ember scales + 10 frost essences |
| Thread Weaver | The Weaver's Robe (Old Hesk, 14, after "The Thread in the Ice"): 20 frost essences + 10 grave dust | Loom Circlet (30): 1 loom heart + 25 thread knots | Thread Shawl (60): 30 frayed threads |
| Herald | Vestments of the Veil (the Herald, 5, after Chapter I): 30 thornlings + 20 wolves | Second Wings (10): 15 bat wings + 10 frost essences | Crown of Eyes (15): 10 grave dust + 10 bone shards |

- The quests give no experience and no gold: the reward is the look.
- **Colours:** 12 choices (or the outfit's own) for the primary and the secondary colour. Each
  outfit names which of its colours are dyed (its cloth, not skin, eyes, metal or wood).

## How it works
- Data: `resources/data/outfits.json` (`outfits`: id, name, sprite, base, quest, addons
  [{name, quest}], dye {primary, secondary} as hex shades light to dark; `colors`: the choices,
  each with light, mid and dark shades). Quest rewards: `"outfit": "<id>"` or
  `"addon": ["<id>", 1|2]` (`quests.json`, checked by `GameData.validate`).
- Server: `server/scripts/outfits/outfit_service.gd`. The character keeps `outfits`
  (outfit -> addons owned, bit 1 / bit 2) and `outfit_look` ({o, a, c}); both are saved.
  `C_OUTFIT_SET` is checked: an owned outfit, owned addons, a colour that exists. A look that is
  no longer valid falls back to the vocation's outfit at login.
- Everyone sees it: the player's sprite is the outfit sheet (`outfit_<id>` + `_a1` / `_a2` / `_a3`
  for the addons) and the net state carries `of` (outfit) and `oc` (colours).
- Art: `tools/art/outfit_art.py` draws each outfit once (frame 0 + walk legs) and builds the 8
  pose frames and the addon sheets, each combination baked before the outline.
- Colours: `client/shaders/outfit_dye.gdshader` swaps the dye colours shade for shade
  (`OutfitLook.material`). Note: in Godot 4 a canvas shader's `COLOR` already holds texture x
  modulate, so the shader keeps only the modulate part.
- Client: `client/scripts/ui/outfit_window.gd`, `client/scripts/world/outfit_look.gd`; the entity
  view reloads the sheet and the colours when they change.
- GM (test servers): `/outfit <id|all>` gives an outfit with both addons.
- Tests: `tests/unit/test_outfits.gd`.

## The Herald outfit
- Chapter I's guide as clothing: a white hooded vestment with eyes woven into the cloth, pale
  wings, a gold circlet and a staff crowned by an open eye; addons add a second pair of wings and a
  crown of eyes. Dye: the wings' blues (primary) and the gold (secondary).
- **Aura:** an outfit with `"aura": true` in `outfits.json` glows round its wearer for everyone
  (`EntityView._draw_aura`): a soft light, a ring on the ground that breathes and three motes of
  gold circling. Only this outfit has one.
- Given by the Herald once *The First Threads* (Chapter I) is done.
