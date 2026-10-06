# Guilds (D-066)

Server: `server/scripts/guilds/guild_service.gd` (one document: `data/guilds/guilds.json`).
Client: `client/scripts/ui/guild_window.gd` (side menu **Guild**, Menu → Guild). Tests:
`tests/unit/test_guilds.gd`.

- **Found:** level 8+, 5,000 gold (coins or bank).
  - The name has 3-24 letters; spaces and `'` are allowed.
  - The name must be unique, ignoring case.
- **Ranks:**

| Rank | Can |
|---|---|
| Leader (one) | everything |
| Vice | invite, kick members, write the message of the day |
| Member | chat, leave |

- **Invitations:**
  - The leader or a vice invites any character, online or not, who is not in a guild.
  - The invited character joins or declines in the Guild window.
- **Leaving:** a member or vice leaves at any time. The leader first passes the leadership,
  unless they are alone, in which case leaving disbands the guild.
- **Leader actions:** promote a member to vice, demote a vice, pass the leadership (the old
  leader becomes vice), disband the guild.
- **Guild chat:** the chat channel button cycles Local → Party → Guild. Guild lines show as
  `[G]` in purple. Members get the message of the day at login.
- **Shown to others:** the guild name shows in purple above the character's name, in the look
  text ("member of …") and in the character window.
- Up to 100 members. Every request is checked on the server, and the guilds are saved after
  every change.
