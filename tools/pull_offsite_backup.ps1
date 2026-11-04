# The owner's PC copy of the off-VM backups (docs/BACKUPS.md "Off-VM copies", D-115): downloads
# the newest encrypted archive the VM made (/var/lib/strings_offsite) when it is not here yet,
# checks its SHA-256 against the VM's last.json and keeps the newest $Keep archives. The archives
# stay encrypted: they open only with the key kept in the owner's password manager.
#   .\tools\pull_offsite_backup.ps1
#   .\tools\register_offsite_pull.ps1     (runs this once a day and at logon)
param(
    [string]$Server = "ubuntu@164.152.51.187",
    [string]$Key = "$env:USERPROFILE\.ssh\strings\ssh-key-2026-10-06.key",
    [string]$Dest = "$env:USERPROFILE\Documents\StringsBackups",
    [int]$Keep = 30
)
# ssh / scp report on stderr; Windows PowerShell 5.1 would make that fatal, so exit codes decide
$ErrorActionPreference = "Continue"
New-Item -ItemType Directory -Force $Dest | Out-Null
$log = Join-Path $Dest "pull.log"
function Say([string]$t) {
    $line = "{0}  {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $t
    Add-Content -Path $log -Value $line -Encoding utf8
    Write-Output $t
}
if (-not (Test-Path $Key)) { Say "SSH key not found: $Key"; exit 1 }
$ssh = @("-i", $Key, "-o", "BatchMode=yes", "-o", "ConnectTimeout=20")
$status = & ssh @ssh $Server "cat /var/lib/strings_offsite/last.json" 2>$null
if ($LASTEXITCODE -ne 0 -or -not $status) { Say "The VM has no off-VM copy yet (or could not be reached)."; exit 1 }
$st = $status | ConvertFrom-Json
if (-not $st.file) { Say "The VM's last copy failed: $($st.message)"; exit 1 }
$target = Join-Path $Dest $st.file
if (Test-Path $target) {
    Say "Already here: $($st.file)"
} else {
    $tmp = "$target.part"
    & scp @ssh "${Server}:/var/lib/strings_offsite/$($st.file)" $tmp 2>$null
    if ($LASTEXITCODE -ne 0) { Remove-Item $tmp -ErrorAction SilentlyContinue; Say "Download failed: $($st.file)"; exit 1 }
    $sha = (Get-FileHash -Algorithm SHA256 $tmp).Hash.ToLower()
    if ($st.sha256 -and $sha -ne $st.sha256) { Remove-Item $tmp; Say "SHA-256 mismatch for $($st.file): not kept."; exit 1 }
    Move-Item -Force $tmp $target
    Say ("Downloaded {0} ({1:N0} bytes, SHA-256 ok){2}" -f $st.file, (Get-Item $target).Length, $(if ($st.uploaded) { "" } else { "; the VM did NOT upload it to the bucket: $($st.message)" }))
}
Get-ChildItem $Dest -Filter "strings-*.tar.gz.enc" | Sort-Object Name -Descending | Select-Object -Skip $Keep | Remove-Item -Force
exit 0
