# Daily chest (D-064)

Data: `resources/data/daily.json`. Server: `server/scripts/daily/daily_service.gd`. Client:
`client/scripts/ui/daily_window.gd`. Tests: `tests/unit/test_daily.gd`.

- One chest per **server day** (UTC). The window opens by itself at login when today's chest
  waits; it is also on the side menu (**Daily**) and in the Menu.
- Opening the chest on the day after the last one keeps the **streak** and moves to the next
  day of the week. A missed day starts again at day 1. After day 7 the week starts over.

| Day | Reward |
|---|---|
| 1 | 500 gold |
| 2 | 20 soul threads |
| 3 | 3 Thread Knots + a training weapon (D-114) |
| 4 | 1,500 gold |
| 5 | 40 soul threads |
| 6 | 6 Thread Knots |
| 7 | 1 Loom Heart + 3,000 gold + a woven training weapon (D-114) |

- Where rewards go:
  - gold goes to the backpack as coins, or to the bank when the backpack is full;
  - soul threads are added up to the cap;
  - items go to the backpack, or to the depot when it is full.
- **Training weapons (D-114):** the weapon of the skill the character has highest, among the
  skills its vocation trains (`CashShopService.best_training_item`): the plain one (300
  charges) on day 3, the woven one (1500 charges, 25% faster) on day 7. The window shows the
  weapon this character would get.
- No experience: the chest does not speed up levelling.
- GM (test servers): `/dailyreset` makes today's chest available again.
