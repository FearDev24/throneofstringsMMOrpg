# Server architecture

## Runtime boundary

```mermaid
flowchart LR
    Client[Godot client\ninput + rendering] -->|ENet intents| Protocol[shared/protocol/proto.gd]
    Protocol --> Server[server/scripts/core/game_server.gd]
    Server --> Services[combat, quests, party, inventory, progression]
    Server --> Persistence[JSON persistence service]
    Server -->|authoritative snapshots| Client
```

The client sends intentions such as movement, targeting, shopping and spell casts. The server
validates the session state, types, permissions, range, costs and game rules before changing
authoritative state. `shared/` contains protocol, data and grid definitions used by both sides.

## Confirmed code paths

- Entry point: `main.gd` and `main.tscn`.
- Server lifecycle: `server/scripts/server_main.gd`.
- Network transport: `server/scripts/network/server_net.gd`.
- Domain orchestration: `server/scripts/core/game_server.gd`.
- Domain services: `server/scripts/` subfolders for combat, quests, party, economy, training and
  persistence.
- Client transport/state: `client/scripts/network/client_net.gd` and
  `client/scripts/state/client_state.gd`.
- Persistence: JSON records in the configured server data directory with atomic writes and
  backups.

## Review boundary

The architecture is locally inspectable and has extensive unit coverage. The current audit did
not prove cloud topology, production capacity, device performance or internet-facing security.
