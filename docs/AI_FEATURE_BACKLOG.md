# Future AI-assisted features

These are proposals, not implemented features. Each one has a concrete acceptance boundary so a future agent can work from evidence instead of inflating the portfolio.

## 1. Authoritative-server observability and load harness

Requirements:

- attach a correlation id to login, intent, server decision and persistence events;
- emit structured logs without passwords, tokens or chat secrets;
- add a deterministic loopback harness that can run 10 scripted clients for 5 minutes;
- report rejected intents, reconnects, tick latency and state mismatches.

Acceptance:

- every simulated client session is identifiable by correlation id;
- malformed or unauthorized intent is rejected server-side and appears in the report;
- the 10-client run finishes without a client/server state mismatch;
- logs contain no credential or secret fields.

Tests:

- unit tests for redaction and correlation propagation;
- protocol tests for invalid intent rejection;
- integration test with 10 clients and a bounded mismatch counter.

## 2. Mobile reconnect and session-resume QA harness

Requirements:

- simulate temporary UDP loss, delayed packets and server restart;
- expose client connection state to the UI;
- prevent duplicate actions during retry;
- restore the latest authoritative character snapshot after reconnect.

Acceptance:

- the client returns to a playable state after a bounded retry window;
- no duplicated purchase, attack or loot action is committed during retry;
- restored character state matches the server snapshot;
- the UI communicates reconnecting and failed states.

Tests:

- deterministic packet-loss integration tests;
- idempotency tests for purchase and loot intents;
- two-client reconnect regression covering party state.

## 3. Map/content validation pipeline

Requirements:

- validate map JSON schema, unique ids, portals, spawn references and required NPC fields;
- detect unreachable portal targets and duplicate content identifiers;
- run the validator in CI before the game integration suite.

Acceptance:

- a deliberately broken fixture fails with a human-readable path and rule;
- all current maps pass without manual exceptions;
- content validation completes before server startup in CI.

Tests:

- fixture tests for every validation rule;
- round-trip load tests for each shipped map;
- CI job that fails on invalid content.
