# Marks players' tickets as resolved on the server (docs/TICKETS.md), with an optional short
# reply the player reads in the Ideas & Tickets window. The player gets a notice at once if
# online, otherwise at the next login. No restart needed.
#   .\tools\resolve_tickets.ps1 -Account ady -Id 1791862564-aea2 -Note "Corrigido na versão 15."
#   .\tools\resolve_tickets.ps1 -Account ady -Id 1791862564-aea2,1791792109-c4db -Note "..."
#   .\tools\resolve_tickets.ps1 -Account ady -Id 1791862564-aea2 -Reopen      (back to "received")
# Account and ids come from the report of tools\collect_tickets.ps1. The request goes as a file
# (scp) to <data dir>/control/tickets.json; the server reads it within two seconds.
param(
    [Parameter(Mandatory = $true)][string]$Account,
    [Parameter(Mandatory = $true)][string[]]$Id,
    [string]$Note = "",
    [switch]$Reopen,
    [string]$Key = "$env:USERPROFILE\.ssh\strings\ssh-key-2026-10-06.key",
    [string]$VmHost = "ubuntu@164.152.51.187"
)
$ErrorActionPreference = "Stop"
# only plain account names and ticket ids reach the shell
if ($Account -notmatch '^[A-Za-z0-9 _-]{1,32}$') { throw "Invalid account name: $Account" }
$ids = @($Id | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
foreach ($i in $ids) { if ($i -notmatch '^\d{6,12}-[0-9a-f]{4}$') { throw "Invalid ticket id: $i" } }
if ($Note.Length -gt 300) { throw "The note is longer than 300 characters." }
if (-not (Test-Path $Key)) { throw "SSH key not found: $Key" }
$status = if ($Reopen) { "new" } else { "resolved" }
$req = @{ resolve = @($ids | ForEach-Object { @{ account = $Account; id = $_; note = $Note; status = $status } }) }
$tmp = Join-Path $env:TEMP "strings-tickets-$PID.json"
[IO.File]::WriteAllText($tmp, ($req | ConvertTo-Json -Depth 4 -Compress), (New-Object Text.UTF8Encoding($false)))
try {
    scp -i $Key -o BatchMode=yes $tmp "${VmHost}:/tmp/strings-tickets.json"
    if ($LASTEXITCODE -ne 0) { throw "Upload failed ($LASTEXITCODE)." }
} finally { Remove-Item $tmp -ErrorAction SilentlyContinue }
$C = "/var/lib/strings/control"
# wait for an earlier request still pending, then drop this one atomically
$cmd = "for i in `$(seq 1 15); do sudo test -e $C/tickets.json || break; sleep 1; done; " +
    "sudo install -d -o strings -g strings -m 750 $C && " +
    "sudo install -o strings -g strings -m 640 /tmp/strings-tickets.json $C/.tickets.json.new && " +
    "sudo mv -f $C/.tickets.json.new $C/tickets.json && rm /tmp/strings-tickets.json && " +
    "for i in `$(seq 1 15); do sudo test -e $C/tickets.json || break; sleep 1; done; " +
    "sudo test -e $C/tickets.json && echo PENDING || echo TAKEN"
$r = ssh -i $Key -o BatchMode=yes $VmHost $cmd
if ($LASTEXITCODE -ne 0) { throw "Could not place the request ($LASTEXITCODE)." }
if ($r -match "PENDING") { throw "The server did not take the request within 15 s (is it running?)." }
# read back what the server saved
$k = ($Account.ToLower() -replace '[ _-]', '_') -replace '[^a-z0-9_]', ''
$doc = ssh -i $Key -o BatchMode=yes $VmHost "sudo cat /var/lib/strings/tickets/$k.json"
if ($LASTEXITCODE -ne 0) { throw "No tickets saved for account $Account." }
$list = ($doc | Out-String | ConvertFrom-Json).list
$bad = 0
foreach ($i in $ids) {
    $t = $list | Where-Object { $_.id -eq $i }
    if (-not $t) { Write-Host "  $i : not found"; $bad++; continue }
    Write-Host ("  {0} : {1}{2}" -f $i, $t.status, $(if ($t.note) { " (note: " + $t.note + ")" } else { "" }))
    if ($t.status -ne $status) { $bad++ }
}
if ($bad -gt 0) { throw "$bad ticket(s) not marked $status." }
Write-Host "Done: $($ids.Count) ticket(s) marked $status."
