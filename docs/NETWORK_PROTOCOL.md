# Strings — Network Protocol (v2, v1 still accepted)

Transport: ENet over UDP (default port **7878**), channel 0, reliable, range-coder compression.

The same game also runs over **DTLS** on the next port (**7879**, D-096):
- A client that pins the server's certificate (`NetSecurity`) logs in there.
- With `require_secure_login`, the plain port answers `register` and `login` only with
  `error {code: "update"}`.
- `register` may carry `email`. `register_ok` may then carry `email` (masked) and
  `confirm: true`: the client waits for the link and does not log in.

The server queues its packets and sends them together after each poll and each tick. The
packets themselves are the same.
Each packet is `var_to_bytes(Dictionary)`; the server decodes with `bytes_to_var` (Objects are
never decoded) and drops anything that is not a Dictionary with a String `"t"`.
Constants: `shared/protocol/proto.gd`.

## Versions
| v | what changes | since |
|---|---|---|
| 1 | original protocol: every `ent_upd` entry and every `self` is a full state | – |
| 2 | `ent_upd` entries of entities the client already has carry only the changed fields; `self` may be partial | D-043 |

The client sends its highest version in `hello`. The server accepts any version from
`MIN_VERSION` (1) to `VERSION` (2), remembers it for the session and answers with it in
`hello_ok.v`. A v1 client gets exactly the old messages. A v2 client that meets an old
(v1-only) server gets `error {code: "version"}` and says `hello` again with v1.

Separately, `hello.cb` is the client release (`Fe4rConst.CLIENT_BUILD`, missing = 1). Below the
server's `min_client_build` the answer is `error {code: "update"}`; otherwise `hello_ok.build`
is the newest release, and older clients offer the download (docs/WEBSITE.md, "Client builds").

## Area of interest (all versions)
A client only hears about the creatures, corpses and rune fields inside a box around its
character: `aoi_half_w` × `aoi_half_h` tiles (37 × 28 by default, covering the screen and the
largest minimap), grown to a 4-tile grid. Static map objects (depot, dummies, statues) are
always in the snapshot. Things only leave past a 3-tile margin (`aoi_margin`), so walking along
the edge does not make them flicker. The own character, its target, follow target and heal target are
always included. `fx` go only to clients whose box holds the effect's source, target or tile
(effects with no position go to the whole map, as before). Settings: `server_config.json`.

## Session states
`connected` → (`hello`) greeted → (`login`) authenticated → (`enter_world`) in game.
Messages sent in the wrong state get `error {code: "bad_state" | "hello_required"}`.

## Client → Server (intents only)
| t | fields | notes |
|---|---|---|
| hello | v, cb | protocol version, `MIN_VERSION`..`VERSION` (1..2); client release |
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
| charm_unlock / charm_assign / charm_remove | charm / charm, monster / charm | D-045, docs/CHARMS.md: points, completed creature, one charm per creature, removal costs gold; 250 ms throttle |
| tutorial | op (skip \| restart \| tip), id (tip) | guided start (docs/ONBOARDING.md): no op completes a step, the server checks steps itself; `tip` = a known first-time tip was shown |
| ticket_get / ticket_send | – / kind (suggestion \| complaint \| bug), text | → ticket; docs/TICKETS.md: 10-600 characters, 60 s apart, 5 a day per account |

## Server → Client
| t | payload |
|---|---|
| hello_ok | server, motd, v (version in use), dev, tick (simulation step in ms, for client timing), build (newest client release) |
| error | code, text |
| register_ok / login_ok | account / characters, vocations, admin |
| char_list | characters, created? |
| enter_ok | player_id, map, x, y, self, entities (the area of interest + static objects) |
| map_enter | map, x, y, entities (the area of interest + static objects) |
| ent_upd | list of entity states (creates or updates). v2: an entity the client already has comes as `{id, <changed fields>}`; `null` means the field is gone (e.g. `sl` when a Binding Rune ends). A new entity is always a full state. |
| ent_rm | ids: removed, or left the client's area of interest |
| self | private state: level, xp, hp/mana, stamina, skills {level, pct}, cooldowns, buffs, gold, fight_mode, battle, party_id, offline_min. v2: `p: true` = only the changed fields, merge them into the last `self`. |
| inv | items, eq, gold, slots |
| fx | (only to the clients that can see it) type (hit, miss, block, heal, mana, mana_hit, shot, spell, aoe, buff, death, level_up, skill_up, train, quest, charm), src, dst, amount, el, …; `charm` adds `charm` (id); area spells add `tiles` = flat [x0, y0, x1, y1, …] |
| msg | ch (system, local, party, guild, loot), from, text (D-077: no `spell` channel; spells are cast with `cast {spell, target}` only) |
| notice | text, kind (info, error, trade, loot) |
| target / follow | id (0 = cleared, with reason) |
| corpse | id, name, gold, items (id 0 = closed) |
| npc | npc, name, text, topics, has_shop, quests [{id, name, description, state, kind, level_req, can_accept, can_turn_in, ready_in}], shop? / close |
| quests | quest log: [{id, name, description, state, complete, giver (turn-in NPC name), kind, ready_in, objectives [{text, cur, need, npc?}]}] |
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
| tutorial | step (id or "done"), index, count, done, skipped, tips (read tip ids); sent on entering the world and on every change |
| pong | c, srv |
| ticket | mine (latest 10: at, kind, text, status), min, max, per_day |

Entity state: `{id, k (p|m|n|o|c), n, s (sprite id), sz, x, y, hp (%), fl (facing left), st (step ms), lvl?, voc?, pt? (party id), boss?, obj?, npc?, empty?}`.

## Security
- The client never sends results (damage, XP, gold, skill). Unknown message types such as
  `deal_damage` or `give_gold` are ignored and logged (`anticheat`).
- Every field is read with type-checked helpers and length limits (`Proto.get_*`).
- Range, LOS, cooldowns, mana, charges, ownership, inventory space, prices and NPC distance are
  all checked server-side. Movement speed is server-driven.
- Rate limits: > `max_msgs_per_second` dropped, > `kick_msgs_per_second` kicked; chat 400 ms.
- Packets over `MAX_PACKET_BYTES` (8 KB) kick. Undecodable, non-Dictionary and object-carrying
  packets are dropped. A kicked session leaves the game at once. Its connection closes 150 ms
  later, so the client still receives the `error {code: "kicked"}` that explains why. Tested over
  real ENet in `tests/unit/test_net_robustness.gd`.
- Reconnect (D-043): if the connection drops outside a battle, the character leaves the world
  as before. Its unsaved runtime state (Hunt Analyzer, cooldowns, buffs, heals over time,
  target) is kept for `resume_window_ms` (2 min) and restored when it enters again, after
  being validated again. So a relog cannot reset cooldowns. A battle-locked character still
  lingers and is re-attached.
- Chat text is sanitized server-side; the client escapes BBCode before rendering.
- Passwords: PBKDF2-HMAC-SHA256 (random salt, 20 000 iterations), constant-time compare.
- **Not yet encrypted in transit** (plain ENet). Before a public deployment, enable DTLS
  (`ENetConnection.dtls_server_setup` with a real certificate). The only external step is
  obtaining the certificate/key. Until then, run on trusted networks only.
