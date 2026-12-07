# AI-assisted development

## Project-specific workflow

The agent workflow for this MMORPG is constrained by the server-authoritative design:

1. read the master document and implementation status;
2. model a player action as a network intent;
3. implement or review the server-side validation and state transition;
4. keep client rendering and input as projections of server state;
5. add protocol, unit or integration coverage before calling the slice complete;
6. record limitations separately from passing evidence.

The useful engineering pattern here is not “generate a large feature”. It is short feedback loops around a real server process, two clients, persistence and reconnect behavior.

## Verified evidence — 2026-12-07

- `tools/run_tests.ps1` executed 367 test cases and 28,344 checks. 360 test cases passed; the 7 failed cases are all in `test_net_robustness.gd`.
- The 7 failures share the same observed symptom: the raw ENet client remains `CONNECTING`, so subsequent `put_packet` calls are rejected as disconnected. They are not evidence that combat, inventory or persistence rules failed.
- `server/scripts/network/server_net.gd` was corrected to send on reliable channel `0`, matching the client's `ENetMultiplayerPeer.put_packet` default. This is a real transport correction, but the available runtime still did not complete the in-process robustness handshake after the change.
- `tools/run_integration.ps1` was attempted with a real server process and two clients. The run did not establish a stable client session and stopped after cascading empty-payload failures; it is not reported as a passing integration result.
- The prior README claim of zero failures was stale and has been corrected. No production server, public service, load test or credentialed deployment was touched.

## Boundaries

The repository does not claim a hosted service, mobile-device validation, load capacity or production security review. Those require separate infrastructure and evidence. The next reproducible network step is to run the same commands on a host where Godot 4.7.1 can keep the local UDP server and client processes alive, then capture the 7 robustness cases and the two-client scenario independently.
