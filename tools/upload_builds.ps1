# Sends the client builds made by tools\build_release.ps1 to the server, where the website
# offers them (https://<site>/downloads/...). No restart needed.
#   .\tools\upload_builds.ps1
#   .\tools\upload_builds.ps1 -Server ubuntu@1.2.3.4 -Key C:\path\key.key
param(
    [string]$Server = "ubuntu@164.152.51.187",
    [string]$Key = "$env:USERPROFILE\.ssh\strings\ssh-key-2026-10-06.key"
)
$ErrorActionPreference = "Stop"
$out = Join-Path (Split-Path -Parent $PSScriptRoot) "build\downloads"
$files = @("strings-android.apk", "strings-windows.zip") | Where-Object { Test-Path "$out\$_" }
if ($files.Count -eq 0) { throw "No builds in $out. Run .\tools\build_release.ps1 first." }
if (-not (Test-Path $Key)) { throw "SSH key not found: $Key" }

Write-Host "== Uploading $($files -join ', ') to $Server"
foreach ($f in $files) {
    scp -i $Key "$out\$f" "${Server}:/tmp/$f"
    if ($LASTEXITCODE -ne 0) { throw "Upload of $f failed." }
}
$moves = ($files | ForEach-Object { "sudo install -o strings -g strings -m 644 /tmp/$_ /opt/strings/site/downloads/$_ && rm /tmp/$_" }) -join " && "
ssh -i $Key $Server "$moves && ls -la /opt/strings/site/downloads"
if ($LASTEXITCODE -ne 0) { throw "Moving the files into the site failed." }
Write-Host ""
Write-Host "Done. The download buttons on the site now work (refresh the page)."
