# Achievements (D-065)

Data: `resources/data/achievements.json`. Server: `server/scripts/achievements/achievement_service.gd`.
Client: `client/scripts/ui/achievements_window.gd` (side menu **Awards**, Menu → Achievements).
Tests: `tests/unit/test_achievements.gd`.

- 26 achievements with points, reached from what the character already records:

| Kind | Reads |
|---|---|
| kills_total, kills | bestiary kills (all creatures, or one creature) |
| level | character level |
| bosses, boss_kills | Bosstiary kills (different bosses, or one boss) |
| hunter_rank | Hunters' Lodge rank |
| max_tier | highest tier made at the Weaver's Anvil (fusion or transfer) |
| market_sold | sales on the market (an offline seller gets the count at login) |
| furious_kills | furious creatures killed |
| daily_best | longest daily-chest streak |
| quests_done, charms, bank | quests done, charms unlocked, bank balance |

- The server checks online characters every 3 s. Reaching one is saved with its date. The
  player gets a notice and a gold "ACHIEVEMENT!" effect.
- The window shows the total points and each achievement with its progress bar (All / To do /
  Reached).
- Achievements give points only: no experience, no items.
