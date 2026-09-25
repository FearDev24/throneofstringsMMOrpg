# Throne of Strings — Network Protocol (v1)

Transport: ENet over UDP (default port **7878**), channel 0, reliable, range-coder compression.
Each packet is `var_to_bytes(Dictionary)`; the server decodes with `bytes_to_var` (Objects are
never decoded) and drops anything that is not a Dictionary with a String `"t"`.
Constants: `shared/protocol/proto.gd`.

## Session states
`connected` → (`hello`) greeted → (`login`) authenticated → (`enter_world`) in game.
Messages sent in the wrong state get `error {code: "bad_state" | "hello_required"}`.

## Client → Server (intents only)
| t | fields | notes |
|---|---|---|
| hello | v | protocol version must match |
| register | account, password | account `[a-z0-9_]{3,20}`, password 6–64 |
| login | account, password | 5 failures → kick; one session per account |
| create_character | name, vocation | name rules in `config_character.json` |
| enter_world | name | must belong to the account; re-attaches a lingering character |
| logout | – | refused while battle-locked |
| ping | c | → pong |
| move | d | 0 stop, 1 up, 2 right, 3 down, 4 left, 5 up-right, 6 down-right, 7 down-left, 8 up-left (server steps at its own speed; diagonal steps take `diagonal_step_multiplier` × longer) |
| walk_to | x, y, r | tap-to-walk: server pathfinds to within r (0–3) tiles; ≤ 30 tiles, same map; manual move cancels |
| target | id | 0 clears |
| fight_mode | mode | stand / chase |
| cast | spell, target | target optional (enemy / friendly) |
| use_item | inv \| item | potions, equip shortcut |
| equip / unequip | inv / slot | slots: head, neck, body, legs, feet, weapon, shield, ring, ammo |
| inv_move | from, to | reorder the backpack (drag & drop); equal stackables merge |
| corpse_open / corpse_take | id / id, index (-1 all, -2 gold) | |
| quick_loot | – | every lootable corpse within `quick_loot_range` |
| npc_talk | npc, topic | "", keyword, "trade", "quest", "bye" |
| shop_buy / shop_sell | npc, item, count | |
| quest_accept / quest_turn_in | npc, quest | |
| quest_log | – | |
| storage_open / storage_deposit / storage_withdraw | obj / inv, count[, obj] / index, count | `obj` on deposit = item dropped on that depot in the world (must stand next to it) |
| train_start / train_stop | obj, inv | dummy + training item |
| offline_train | obj, skill | statue; logs the character out |
| party_invite / party_accept / party_decline / party_kick / party_pass | id | player / inviter id |
| party_leave / party_disband | – | |
| party_shared | on | leader only |
| follow | id | party member, 0 stops |
| friendly_target | id | heal target |
| chat | ch (local \| party), text | "/cmd" = admin command (dev + admin only). A local line equal to a spell's words casts it (same validation as `cast`); `words "Name` targets a player |
| analyzer_get / analyzer_reset | party | |
| bestiary_get | – | → bestiary |
| charm_unlock / charm_assign / charm_remove | charm / charm, monster / charm | D-043, docs/CHARMS.md: points, completed creature, one charm per creature, removal costs gold; 250 ms throttle |

## Server → Client
| t | payload |
|---|---|
| hello_ok | server, motd, v, dev |
| error | code, text |
| register_ok / login_ok | account / characters, vocations, admin |
| char_list | characters, created? |
| enter_ok | player_id, map, x, y, self, entities |
| map_enter | map, x, y, entities |
| ent_upd | list of entity states (creates or updates) |
| ent_rm | ids |
| self | private state: level, xp, hp/mana, stamina, skills {level, pct}, cooldowns, buffs, gold, fight_mode, battle, party_id, offline_min |
| inv | items, eq, gold, slots |
| fx | type (hit, miss, block, heal, mana, mana_hit, shot, spell, aoe, buff, death, level_up, skill_up, train, quest, charm), src, dst, amount, el, …; `charm` adds `charm` (id); area spells add `tiles` = flat [x0, y0, x1, y1, …] |
| msg | ch (system, local, party, loot, spell), from, text; `spell` also carries id (caster) — incantation said aloud |
| notice | text, kind (info, error, trade, loot) |
| target / follow | id (0 = cleared, with reason) |
| corpse | id, name, gold, items (id 0 = closed) |
| npc | npc, name, text, topics, has_shop, quests, shop? / close |
| quests | quest log |
| storage | items, slots |
| training | active, skill, item, charges, pct, level / reason |
| party | party state or null (members, leader, shared_state, shared_reasons) |
| party_list | per-member name, voc, level, hp%, mp%, dist, online, eligible, reason |
| party_invite | from, name |
| analyzer | personal, party? {members, total} |
| bestiary | entries [{id, kills, stages, stage, charms}], charm_points, charms {unlocked, assigned {charm: monster}, remove_cost} |
| offline_report | report {training, stamina_gained} |
| logged_out | reason, characters |
| death | xp_lost, killer |
| pong | c, srv |

Entity state: `{id, k (p|m|n|o|c), n, s (sprite id), sz, x, y, hp (%), fl (facing left), st (step ms), lvl?, voc?, pt? (party id), boss?, obj?, npc?, empty?}`.

## Security
- The client never sends results (damage, XP, gold, skill). Unknown message types such as
  `deal_damage` or `give_gold` are ignored and logged (`anticheat`).
- Every field is read with type-checked helpers and length limits (`Proto.get_*`).
- Range, LOS, cooldowns, mana, charges, ownership, inventory space, prices and NPC distance are
  all checked server-side. Movement speed is server-driven.
- Rate limits: > `max_msgs_per_second` dropped, > `kick_msgs_per_second` kicked; chat 400 ms.
- Chat text is sanitized server-side; the client escapes BBCode before rendering.
- Passwords: PBKDF2-HMAC-SHA256 (random salt, 20 000 iterations), constant-time compare.
- **Not yet encrypted in transit** (plain ENet). Before a public deployment, enable DTLS
  (`ENetConnection.dtls_server_setup` with a real certificate). The only external step is
  obtaining the certificate/key. Until then, run on trusted networks only.
