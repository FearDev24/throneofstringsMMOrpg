# Strings — Data Formats

All content is JSON under `resources/`. `GameData` loads it into typed classes
(`shared/definitions/definitions.gd`, `configs.gd`). `GameData.validate()` checks every
cross-reference; the server refuses to start on errors and `tests/unit/test_data.gd` fails.
**Adding content = editing JSON (+ optional art).** JSON numbers are floats; code converts.

| File | Definition | Key fields |
|---|---|---|
| `tiles.json` | TileDefinition | id, symbol (map char), walkable, pz, blocks_projectile, color (placeholder), autoface (walls: client draws `<id>_face` where the tile below is not a wall), vertical_art (client draws `<id>_vert` on north-south runs), border (terrain blend priority), ground/decor (big y-sorted sprite over a ground tile), art (texture override), height_px (front-row walls rise above their tile for depth), floor_anim (animated floor effect, e.g. `portal_anim`, `water_anim`, `murk_anim`), foam (liquids: hex colour of the shore line where ground spills onto them; empty = white surf), ground `"auto"` = the most common walkable neighbour |
| `skills.json` | SkillDefinition | id, name, kind, base_tries, base_level, start_level |
| `vocations.json` | VocationDefinition | base/per-level hp & mana, regen, `skill_rates` (1.1 fast … 3.0 very slow), weapon_categories, can_use_shield, spells, start_equipment, start_items, offline_efficiency, offline_shielding_share |
| `items.json` | ItemDefinition (+ WeaponDefinition, ArmorDefinition, TrainingItemDefinition) | type, stackable, max_stack, **price** (buy from NPC = supply cost), **value** (NPC pays = loot value), level_req, vocations, `weapon {category, attack, range_tiles, element, two_handed, ammo_type, mana_cost, damage}`, `armor {slot, armor, defense}`, `consumable {heal_hp, heal_mana}`, `ammo {type, attack}`, `training {training_skill, charges, training_power, tick_interval_ms, range_tiles}`, rune (rune spell id), **rarity** (common/uncommon/rare/epic/legendary: frame, glow, light sweep and sparkles in the UI), **fx** (icon effect in the UI: embers, frost, spark, venom, nature, holy, arcane, bubbles) |
| `item_sets.json` | ItemSetDefinition | id, name, items (one per equipment slot), bonuses [{pieces, stats {stat: amount}}]; stats: armor, speed, melee_skill, shielding_skill, magic_skill, hp_regen, mana_regen, weapon_damage_pct, distance_damage_pct. An item's set is derived from this file (`ItemDefinition.set_id`); bonuses are computed from the worn equipment on the server (D-044, docs/ITEMS.md) |
| `monsters.json` | MonsterDefinition | sprite, size (16/32), hp, xp, step_ms, attack [min,max], attack_range, attack_interval_ms, defense, armor, resistances {element: fraction}, aggro_radius, leash_radius, loot_table, abilities [{type:"aoe", radius, damage, interval_ms}], is_boss, aggressive (false = never starts a fight), stationary (true = never walks: practice dummies) |
| `loot_tables.json` | LootTableDefinition | gold [min,max], gold_chance, entries [{item, chance, min, max}] |
| `spells.json` | SpellDefinition | name, short, fx_tint / fx_tier (look only, D-077: no incantations), vocations, level_req, mana, cooldown_ms, group (attack/heal/support), group_cooldown_ms, type (target_damage, wave, front, beam, circle, self_heal, target_heal, party_heal, heal_over_time, buff, party_buff, taunt, conjure), range_tiles, radius (circle/taunt/party), widths (wave/front: tiles wide per step), length (beam), tick_ms + duration_ms (heal_over_time), conjure {item, count}, element (physical, fire, ice, energy, earth, holy, death), formula (magic/weapon), base, level_factor, skill_factor, buff {stat, amount, duration_ms}. Buff stats: speed, damage_taken_pct, weapon_damage_pct, distance_damage_pct, mana_shield, melee_skill, shielding_skill, magic_skill, hp_regen. A vocation's spell list is derived from `vocations` when its `spells` is empty. |
| `charms.json` | CharmDefs.CharmDefinition (+ CharmRules) | id, name, kind (sigil, dodge, mirror, last_breath, mana_leech, life_leech, magpie, scholar), element, cost (charm points), chance, pct, hp_below, cooldown_ms, item_mult, text; `rules {remove_gold_base, remove_gold_per_level, action_cooldown_ms}` (docs/CHARMS.md) |
| `quests.json` | QuestDefinition | giver (npc id, must list the quest), level_req, objectives: `kill {monster, count}`, `collect {item, count}`, `reach {map, pos?, radius?, label?}`, `talk {npc, topic?, text}`, `deliver {npc, item, count, text}` (`text` = what that NPC says); rewards {xp, gold, items}, repeatable, repeat_hours (wall-clock cooldown), kind (main/side/daily), requires [quest ids], turn_in (npc id, default the giver), start_items [{id, count}], accept_text, complete_text. See docs/QUESTS.md |
| `npcs.json` | NpcDefinition | greeting, topics {keyword: text}, sells [item ids], buys [item ids], quests, talk_range, wander_radius (tiles the NPC strolls around its spawn; 0 = stands still) |
| `config_combat.json` | CombatConfig | attack interval, damage factors, rolls, battle lock, PZ/loot/corpse timers, respawn block radius, inventory/storage slots, XP curve |
| `config_stamina.json` | StaminaConfig | thresholds, multipliers, regen rates |
| `config_party.json` | PartyConfig | Shared XP rules and bonuses, invites, follow |
| `config_training.json` | TrainingConfig | dummy tries/mana per tick, offline min/max minutes, ticks per minute, counter regen |
| `config_character.json` | CharacterDefinition | name rules, start map, start gold, home map |
| `server_config.json` | ServerConfig | port, tick, data dir, dev mode, admin accounts, iterations, autosave, rate limits, backups |
| `sprites.json` | (client) | animation timing per sprite: frame_ms, idle_frames, walk_frames |
| `onboarding.json` | `Onboarding` (shared/definitions/onboarding.gd) | guide_npc, practice_monster, practice_item, yard {map, x, y}, move_tiles, steps [{id, title, mobile, pc, anchors_mobile, anchors_pc, goal?}], finish, tips {id: {title, text, anchors_*}}, vocation_cards {voc: {role, strengths, spells}}, codex {controls_mobile, controls_pc, elements, runes, bestiary, charms}. See docs/ONBOARDING.md |

## Maps (`resources/maps/<id>.json`)
```json
{ "id": "greenwood", "name": "Greenwood", "area_type": "hunt", "width": 96, "height": 64,
  "spawn_point": [4, 31],
  "rows": ["TTTT...", "..."],                         // one char per tile, see tiles.json symbols
  "npcs": [{"def": "merchant", "pos": [30, 11]}],
  "objects": [{"type": "training_dummy", "pos": [13, 27]}],   // training_dummy | training_statue | depot
  "teleports": [{"pos": [2, 31], "to_map": "town", "to_pos": [59, 21]}],
  "spawns": [{"id": "gw_rats_a", "monster": "rat", "center": [16, 18], "radius": 4, "count": 4, "respawn_seconds": 30}],
  "roofs": [{"x": 12, "y": 9, "w": 11, "h": 7, "style": "slate"}],   // client: red | slate | thatch; hidden while inside
  "decor": [{"sprite": "fountain", "x": 28, "y": 23, "w": 5, "h": 4}] }  // client: big sprite (assets/objects) centered on its footprint
```
Town architecture: `B` battlement (solid, arrows pass), `k` rampart walkway, `H` stairs, `o` fountain base,
`g` sewer grate / `L` ladder (teleports), `u`/`v` sewer floor/water. `tools/art/town_layout.py` builds the
Hollowmere ramparts, gates, fountain, roofs and the sewers map. `tests/unit/test_town.gd` checks that
ramparts can only be reached by stairs.
Area types: town, hunt, cave, dungeon, boss. PZ comes from tile flags (`_ + = S`).
`tools/build_maps.gd` generated the initial maps; editing the JSON directly is fine. The map editor
(`docs/MAP_EDITOR.md`) edits these files in place and keeps this exact format.

## Persistence documents (server data dir)
`accounts/<account>.json`: name, password {algo, iterations, salt, hash}, created_at, characters.
`characters/<name>.json`: name, account, vocation, level, xp, hp, mana, skills {id: {level, tries}},
inventory, equipment, gold, storage, quests, map, x, y, stamina_minutes,
offline_training {skill, started_at, minutes_available, counter_updated_at}, last_logout_at,
created_at, deaths, fight_mode, bestiary {monster: kills}, charm_points, charms_unlocked [charm ids],
charms {charm: monster} (both optional; older saves load with none), tutorial {step, skipped, tips} (missing in older saves = finished), version.
