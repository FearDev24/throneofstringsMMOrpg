# Deployment and local delivery

## Supported local path

The repository currently documents a local development server, not a production deployment.
The authoritative server is started headlessly with Godot 4.7.1:

```powershell
.\tools\run_server.ps1 -Port 7878
```

Clients connect to `127.0.0.1` on the same machine, to the host LAN address on a local network,
or to `10.0.2.2` from an Android emulator. The data directory, backups and logs are configured
by `resources/data/server_config.json` and can be overridden with `--data-dir`.

## Reproducible checks

```powershell
.\tools\run_tests.ps1
.\tools\run_integration.ps1
```

The first command is the in-process suite. The second starts a real server process and drives
two clients. On 2026-12-07 the workspace run recorded 360 passing test cases and 7 ENet
robustness-harness failures; the two-process integration did not establish a stable session in
the available sandbox. Do not describe this as a production deployment or a passing multiplayer
release until rerun on a host with working local UDP process isolation.

## Production boundary

No cloud provider, infrastructure-as-code, TLS termination, firewall policy, monitoring stack or
operational secret is committed here. A production deployment would need those decisions,
credential management, backups, migration strategy, observability, abuse controls and a load
test before publication.
