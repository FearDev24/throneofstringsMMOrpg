# Collects the players' tickets (docs/TICKETS.md) from the public server, read only, and writes
# a report. Nothing on the VM changes. The copies go to build\tickets\ (ignored by git: they
# hold players' text and account names).
#   .\tools\collect_tickets.ps1
#   .\tools\collect_tickets.ps1 -Since 2026-10-01      (only tickets written from that day on)
param(
    [string]$Since = "",
    [string]$Key = "$env:USERPROFILE\.ssh\strings\ssh-key-2026-10-06.key",
    [string]$VmHost = "ubuntu@164.152.51.187"
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$stamp = Get-Date -Format "yyyy-MM-dd_HHmm"
$out = Join-Path $root "build\tickets\$stamp"
New-Item -ItemType Directory -Force $out | Out-Null
$tgz = Join-Path $out "tickets.tgz"
Write-Host "== Downloading tickets from $VmHost"
# tar of the tickets folder as base64 text (PowerShell 5.1 pipes would mangle binary data);
# nothing comes back when nobody wrote a ticket yet
$b64 = & ssh -i $Key -o BatchMode=yes $VmHost "if sudo test -d /var/lib/strings/tickets; then sudo tar -C /var/lib/strings -czf - tickets | base64 -w0; fi"
if ($LASTEXITCODE -ne 0) { throw "ssh failed ($LASTEXITCODE)" }
if ("$b64".Trim() -ne "") {
    [IO.File]::WriteAllBytes($tgz, [Convert]::FromBase64String("$b64".Trim()))
    & tar -xzf $tgz -C $out
}
$a = @("$PSScriptRoot\tickets_report.py", (Join-Path $out "tickets"), (Join-Path $out "report.md"))
if ($Since) { $a += "--since=$Since" }
& python @a
Write-Host "Report: $(Join-Path $out 'report.md')"
