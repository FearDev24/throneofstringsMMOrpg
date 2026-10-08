# Sends the client builds made by tools\build_release.ps1 to the server, where the website
# offers them (https://<site>/downloads/...). No restart needed.
#   .\tools\upload_builds.ps1
#   .\tools\upload_builds.ps1 -Server ubuntu@1.2.3.4 -Key C:\path\key.key
#
# Each release gets its own file names (strings-android-v<build>.apk, strings-windows-v<build>.zip;
# build = Fe4rConst.CLIENT_BUILD) and downloads/latest.json names them; the site's buttons use
# those. A file that is being downloaded is never replaced: a download started just before an
# upload used to mix pieces of two releases (multi-part downloaders) and Android refused the APK.
# The plain names (strings-android.apk, ...) are kept for old links and swapped atomically.
# The two newest releases stay on the server.
param(
    [string]$Server = "ubuntu@164.152.51.187",
    [string]$Key = "$env:USERPROFILE\.ssh\strings\ssh-key-2026-10-06.key"
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$out = Join-Path $root "build\downloads"
$m = Select-String -Path "$root\shared\constants\fe4r_const.gd" -Pattern '^const CLIENT_BUILD := (\d+)'
if (-not $m) { throw "CLIENT_BUILD not found in fe4r_const.gd" }
$build = [int]$m.Matches[0].Groups[1].Value
$plain = @("strings-android.apk", "strings-windows.zip") | Where-Object { Test-Path "$out\$_" }
if ($plain.Count -eq 0) { throw "No builds in $out. Run .\tools\build_release.ps1 first." }
if (-not (Test-Path $Key)) { throw "SSH key not found: $Key" }

$versioned = @{}
foreach ($f in $plain) { $versioned[$f] = $f -replace '\.(apk|zip)$', "-v$build.`$1" }
$latest = @{ build = $build }
if ($versioned.ContainsKey("strings-android.apk")) { $latest.android = $versioned["strings-android.apk"] }
if ($versioned.ContainsKey("strings-windows.zip")) { $latest.windows = $versioned["strings-windows.zip"] }
$latestFile = Join-Path $out "latest.json"
[IO.File]::WriteAllText($latestFile, ($latest | ConvertTo-Json -Compress))

Write-Host "== Uploading build $build ($($plain -join ', ')) to $Server"
foreach ($f in $plain) {
    scp -i $Key "$out\$f" "${Server}:/tmp/$($versioned[$f])"
    if ($LASTEXITCODE -ne 0) { throw "Upload of $f failed." }
}
scp -i $Key $latestFile "${Server}:/tmp/strings-latest.json"
if ($LASTEXITCODE -ne 0) { throw "Upload of latest.json failed." }

$D = "/opt/strings/site/downloads"
$cmds = @()
foreach ($f in $plain) {
    $v = $versioned[$f]
    # the versioned file is new (never overwritten); the plain name is swapped with an atomic mv
    $cmds += "sudo install -o strings -g strings -m 644 /tmp/$v $D/$v"
    $cmds += "sudo install -o strings -g strings -m 644 /tmp/$v $D/.$f.new && sudo mv -f $D/.$f.new $D/$f"
    $cmds += "rm /tmp/$v"
}
$cmds += "sudo install -o strings -g strings -m 644 /tmp/strings-latest.json $D/.latest.json.new && sudo mv -f $D/.latest.json.new $D/latest.json && rm /tmp/strings-latest.json"
# keep the two newest releases of each kind
$cmds += "cd $D && for k in android windows; do ls -1 strings-`$k-v*.* 2>/dev/null | sort -V | head -n -2 | xargs -r sudo rm -f; done"
$cmds += "ls -la $D && cat $D/latest.json"
ssh -i $Key $Server ($cmds -join " && ")
if ($LASTEXITCODE -ne 0) { throw "Moving the files into the site failed." }
Write-Host ""
Write-Host "Done: build $build. The site's download buttons point to the new files (refresh the page)."
