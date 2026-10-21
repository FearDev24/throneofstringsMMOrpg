# Collects the play statistics (docs/METRICS.md) from the public server, read only, and writes
# a report. Nothing on the VM changes. The copies go to build\metrics\ (ignored by git).
#   .\tools\collect_metrics.ps1
param(
    [string]$Key = "$env:USERPROFILE\.ssh\strings\ssh-key-2026-10-06.key",
    [string]$VmHost = "ubuntu@164.152.51.187"
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$stamp = Get-Date -Format "yyyy-MM-dd_HHmm"
$out = Join-Path $root "build\metrics\$stamp"
New-Item -ItemType Directory -Force $out | Out-Null
$tgz = Join-Path $out "metrics.tgz"
Write-Host "== Downloading metrics from $VmHost"
# tar of the metrics folder as base64 text (PowerShell 5.1 pipes would mangle binary data);
# nothing comes back when nobody wrote a ticket yet
$b64 = & ssh -i $Key -o BatchMode=yes $VmHost "if sudo test -d /var/lib/strings/metrics; then sudo tar -C /var/lib/strings -czf - metrics | base64 -w0; fi"
if ($LASTEXITCODE -ne 0) { throw "ssh failed ($LASTEXITCODE)" }
if ("$b64".Trim() -ne "") {
    [IO.File]::WriteAllBytes($tgz, [Convert]::FromBase64String("$b64".Trim()))
    & tar -xzf $tgz -C $out
}
$a = @("$PSScriptRoot\metrics_report.py", (Join-Path $out "metrics"), (Join-Path $out "report.md"))
& python @a
& python "$PSScriptRoot/metrics_dashboard.py" (Join-Path $out "metrics") (Join-Path $out "dashboard")
Write-Host "Report: $(Join-Path $out 'report.md')"
Write-Host "Dashboard tables: $(Join-Path $out 'dashboard')"
