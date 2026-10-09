# Anti-cheat

## What the server already prevents

- **The server decides everything.** The client only sends intents, so speed, damage, loot
  and position cannot be faked.
- **Rate limits:** more than `max_msgs_per_second` messages are dropped, and
  `kick_msgs_per_second` gets the session kicked. Malformed or unknown messages are logged as
  `anticheat`.

## Bot hints (`server/scripts/core/bot_watch.gd`)

These flags are for a GM to review. Nobody is punished automatically.

- **Regular timing:** the last 40 actions (cast, target, use item or rune, loot, walk to)
  averaging under 4 s apart, with a spread (standard deviation divided by the mean) below
  0.06. People always vary; macros and bots do not. Walking keys are not counted, because
  they repeat at a fixed rate by design.
- **Long session:** in the world for more than 6 hours and still acting.

Each reason is flagged at most every 30 minutes. Flags go to the server log
(`anticheat: possible bot ...`), the play statistics (`suspect`) and
`<data dir>/security/suspects.json`. GM command: `/suspects`.

Tests: `tests/unit/test_metrics_botwatch.gd`.
