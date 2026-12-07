# Cloud infrastructure status

## Confirmed facts

- The codebase contains a headless Godot server using ENet/UDP and JSON persistence.
- The local server exposes configurable port, data directory, backups, log file, tick rate and
  maximum clients through `resources/data/server_config.json` and CLI flags.
- `tools/run_server.ps1` is a local launcher; it is not a cloud provisioning script.
- This repository contains no verified Terraform, Docker, Kubernetes, cloud-init, CI deployment
  or managed-database configuration for the public MMO service.

## Public reference

The project brief supplied a public demo, wiki and updates site. They are references for a human
review, not evidence of infrastructure ownership or production configuration. During this audit
the current browsing tool could not retrieve those URLs, so provider, instance size, firewall,
database and deployment history remain unverified.

## Safe next step

Document the actual hosting provider and deployment pipeline only after inspecting the public
configuration or receiving a non-secret operational summary. Never commit credentials, private
export URLs, player data or production database files. No production request, load test or
credentialed action was performed by this audit.
