# Throne of Strings — Implementation Status

States: NOT_STARTED · IN_PROGRESS · DONE · BLOCKED. **DONE = implemented and verified by a
test** (U = unit test, I = end-to-end integration test with the real server process and network
clients, V = visual check of the real client on desktop, A = checked on Android emulator with the
real APK). Last full verification: 2026-09-22 — 76 unit tests (481 checks) green, integration
60/60 green, Android APK run in emulator against the real server.

## Phase 0 — Foundation — DONE
| System | State | Verified |
|---|---|---|
| Godot 4.7 project, GL Compatibility, landscape | DONE | V A |
| Pixel-perfect 640×360, integer scaling, nearest filter | DONE | V A (2× desktop, 3× on 2400×1080) |
| Placeholder map / tiles 16×16 | DONE | U V |
| Player 16×16, side sprite + flip, 3-frame sheet, data-driven frame timing | DONE | V A (user's mage art) |
| 4-direction movement, pixel interpolation, follow camera | DONE | U I A |

## Phase 1 — World — DONE
| Maps (6), collision, PZ tiles, objects, teleports | DONE | U (BFS connectivity) I |
| Entities (players, monsters, NPCs, objects, corpses) | DONE | U I |
| Spawn zones / slots | DONE | U I |

## Phase 2 — Network — DONE
| ENet server/client, protocol v1, intents only | DONE | U I |
| Handshake, auth, sessions, rate limits | DONE | U I |
| Player spawn, movement sync, other players visible | DONE | I A |
| Persistence (JSON backend, atomic, backups) | DONE | U I (server restart) |
| Reconnection (linger + re-attach, client auto-reconnect) | DONE | U I |

## Phase 3 — Basic hunt — DONE
| Monsters + AI (IDLE/ACQUIRE/CHASE/ATTACK/RETURN), leash, PZ avoidance | DONE | U I |
| Target (tap, Battle List, next/prev), server validation | DONE | U I A |
| Stand / Chase, manual input priority | DONE | U I |
| Auto-attack rounds (2000 ms, data) — melee, distance+ammo, wands | DONE | U I A |
| Death, corpse, loot rolls, owner window, quick loot, open corpse | DONE | U I A |
| Respawn with block radius | DONE | U I |

## Phase 4 — Progression — DONE
| Level / XP curve (data) | DONE | U I |
| Skills by use: Sword, Axe, Club, Distance, Shielding, Magic Level | DONE | U I |
| Vocation rates, exponential curve (SkillProgressionService) | DONE | U |
| Stamina (drain in battle, offline regen, XP multipliers) | DONE | U |

## Phase 5 — Training — DONE
| Training Dummy, 6 training items, charges, ticks, cancellation | DONE | U I |
| Offline Training (statue, ≥10 min, ≤12 h, counter, shielding share, server maths) | DONE | U I |

## Phase 6 — Party — DONE
| Invite/accept/decline/leave/kick/pass/disband, succession | DONE | U I |
| Party channel, Party List (HP/MP/dist/online/eligibility) | DONE | U I |
| Follow | DONE | U I |
| Shared Experience (rules, 3 states, reasons, auto-reactivation, bonus, equal split, stamina per member) | DONE | U I |
| Party Hunt Analyzer | DONE | U I |

## Phase 7 — RPG systems — DONE
| Inventory, stacking, equipment rules, consumables/supplies | DONE | U I |
| Shops (buy/sell), NPC dialog | DONE | U I A |
| Quests (kill/collect/reach) | DONE | U I A |
| 4 vocations, 63 class spells with classic-MMO mechanics and Throne of Strings names/incantations (target, wave, beam, circle, front, heals, heal over time, haste, mana ward, damage reduction/increase, taunt, conjure arrows, party buffs); 6-slot spell bar + Spellbook; cast by typing words | DONE | U I |
| Depot storage | DONE | U I |
| Bestiary charms: 13 charms, unlock/bind/remove, server-side procs, Charms tab, proc feedback (docs/CHARMS.md, D-043) | DONE | U I V |

## Phase 8 — Mobile UX — DONE
| Multi-touch joystick + action buttons, tap-to-walk / tap-to-interact | DONE | A (touch input on emulator) |
| Battle List (filters, sorts), Party List, target frame, minimap, HUD bars | DONE | V A |
| Windows: inventory, character/skills, quests, analyzer, NPC/shop, corpse, storage, party, training, offline, menu | DONE | V A (NPC, quests, menu, analyzer on device) |
| Keyboard controls (desktop dev) | DONE | code |

## Phase 9 — Vertical slice content — DONE
| Town, 2 hunts, cave, dungeon, boss room | DONE | U I |
| Rat, Wolf, Goblin, Skeleton, Orc, Orc Chief (32×32 boss with AoE) | DONE | U I |
| 14 new creatures (forest, swamp, cave, snow, desert, dungeon) incl. Mire Matriarch and Hoarfrost Wyrm (32×32 bosses); Frostfen Reach and Sunscar Wastes hunts (docs/MONSTERS.md, D-041) | DONE | U |
| Merchant, Blacksmith, Trainer, Quest NPC; 4 quests | DONE | U I A |
| 57 regional items (levels 15-95, every vocation and slot, common to legendary, fine/legend icons), balance curves, drops by rarity, 3 item sets with server-side bonuses (docs/ITEMS.md, D-043) | DONE | U V |
| Full 52-step flow of the master spec | DONE | I (60 checks) |

## Phase 10 — Hardening — DONE (with documented limits)
| Unit + integration test suites, script compile check | DONE | — |
| Logs (connect, login, invalid actions, loot, trades, persistence failures, stats) | DONE | I (logs observed) |
| Backups on start, atomic writes, `.bak` recovery | DONE | U |
| Security review (intents only, validation, rate limits, PBKDF2, BBCode escaping, admin gating) | DONE | U |
| Performance review (AI only on populated maps, batched replication, cached paths, cheap HUD) | DONE | tick cost visible via `/net` |
| Android build (signed debug APK) | DONE | A |

## Not blocked, deliberately left for later (non-critical)
- Transport encryption (DTLS): code path not enabled; needs a real certificate (external step).
- Play Store release: needs your upload keystore (external step).
- No area-of-interest culling within a map; no client-side movement prediction.
- Floors/levels not modelled (config keeps `shared_max_floor_diff`).
- Parties are not persisted across server restarts (allowed by the spec).
- PvP disabled (`pvp_enabled=false`); no player-to-player trade/drop.
- Final art: 98 of 99 assets are placeholders (see ASSET_TODO.md).

## Onboarding (D-043, docs/ONBOARDING.md) — DONE
| System | State | Verified |
|---|---|---|
| Character creation: vocation cards (sprite, role, strengths, signature spells), live name rules | DONE | U V |
| Guided start in Hollowmere: 7 server-checked steps, Guide Wren, practice yard, skippable, saved | DONE | U V (mobile + PC, brand-new account) |
| Hint anchors on the real controls, both HUD layouts | DONE | U V |
| First-time tips (level-up, death, rune, party invite, low health), read once per character | DONE | U V |
| Help & Codex window | DONE | V |
