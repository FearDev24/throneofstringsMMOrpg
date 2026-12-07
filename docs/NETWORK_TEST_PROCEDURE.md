# Reproducible local network test procedure

This procedure is for a throw-away local environment only. It does not target the public server,
does not perform a load test and does not use production credentials.

## Unit transport harness

```powershell
.\tools\run_tests.ps1 -Filter net_robustness
```

This covers oversized packets, malformed/non-dictionary packets, flood control, handshake and
character-state gates, badly typed fields, nested payloads and reconnect persistence. Every case
creates a fresh `TestWorld`, a local `ServerNet` and a raw ENet client.

## Two-process vertical slice

```powershell
.\tools\run_integration.ps1
```

The runner starts a throw-away server data directory and two headless clients. It is expected to
exercise registration, character creation, movement sync, combat, loot, quests, party/shared XP,
reconnect and server restart persistence.

## Evidence rule

Record the exact Godot version, exit code, test/check totals and any transport error. Do not copy
historical totals from a README into a new audit. In the 2026-12-07 workspace run, the raw client
stayed `CONNECTING` and the two-process scenario did not establish a stable session; those are
the current results.
