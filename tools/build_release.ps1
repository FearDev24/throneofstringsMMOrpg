# Builds the client downloads offered on the website (docs/WEBSITE.md, "Client builds"):
#   build\downloads\strings-android.apk   Android, signed with the release key (docs/ANDROID_BUILD.md)
#   build\downloads\strings-windows.zip   Windows: the .exe files and the .pck, zipped
# Needs the Godot 4.7.1 export templates and the Android SDK/JDK set in Godot's Editor
# Settings (docs/ANDROID_BUILD.md). Then send them with .\tools\upload_builds.ps1
#   .\tools\build_release.ps1
#   .\tools\build_release.ps1 -Only windows     (or -Only android)
#   .\tools\build_release.ps1 -AllowPlainLogin  (only while the public server has no certificate yet)
param([ValidateSet("all", "android", "windows")][string]$Only = "all", [switch]$AllowPlainLogin)
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\_godot.ps1"
$out = "$Fe4rRoot\build\downloads"
New-Item -ItemType Directory -Force $out | Out-Null

# D-096: downloads log in over DTLS and pin the public server's certificate. Without it they
# would fall back to the plain port, so a release without it is refused unless asked for.
$cert = "$Fe4rRoot\resources\security\public_server.crt"
if (-not (Test-Path $cert)) {
    if (-not $AllowPlainLogin) {
        throw "Missing $cert (the public server's DTLS certificate, docs/WEBSITE.md 'Encrypted login'). Fetch it from the VM, or pass -AllowPlainLogin."
    }
    Write-Warning "Building WITHOUT the public server's certificate: this release logs in unencrypted."
}

Write-Host "== Importing the project"
& $Godot --headless --path $Fe4rRoot --import | Out-Null

if ($Only -in "all", "android") {
    Write-Host "== Android (APK)"
    $apk = "$out\strings-android.apk"
    Remove-Item $apk -ErrorAction SilentlyContinue
    # the release key lives outside the project (never in git); without it, a debug build
    $ks = "$env:USERPROFILE\.strings\strings-release.keystore"
    $pf = "$env:USERPROFILE\.strings\release-keystore.pass"
    # version code = client build (Android updates need a growing number)
    $m = Select-String -Path "$Fe4rRoot\shared\constants\fe4r_const.gd" -Pattern '^const CLIENT_BUILD := (\d+)'
    $build = [int]$m.Matches[0].Groups[1].Value
    $cfg = [IO.File]::ReadAllText("$Fe4rRoot\export_presets.cfg")
    $rx = New-Object Regex '(?m)^version/code=\d+'
    $cfg = $rx.Replace($cfg, "version/code=$build", 1)
    $rx = New-Object Regex '(?m)^version/name="[^"]*"'
    $cfg = $rx.Replace($cfg, "version/name=`"0.$build`"", 1)
    [IO.File]::WriteAllText("$Fe4rRoot\export_presets.cfg", $cfg)
    if ((Test-Path $ks) -and (Test-Path $pf)) {
        $env:GODOT_ANDROID_KEYSTORE_RELEASE_PATH = $ks
        $env:GODOT_ANDROID_KEYSTORE_RELEASE_USER = "strings"
        $env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD = [IO.File]::ReadAllText($pf).Trim()
        try { & $Godot --headless --path $Fe4rRoot --export-release "Android Debug" $apk }
        finally {
            Remove-Item Env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD, Env:GODOT_ANDROID_KEYSTORE_RELEASE_PATH, Env:GODOT_ANDROID_KEYSTORE_RELEASE_USER -ErrorAction SilentlyContinue
        }
    } else {
        Write-Warning "Release key not found ($ks): building a DEBUG-signed APK. Phones cannot update from one signature to the other."
        & $Godot --headless --path $Fe4rRoot --export-debug "Android Debug" $apk
    }
    if (-not (Test-Path $apk)) { throw "Android export failed: see the messages above (export templates? Android SDK set in Editor Settings?)" }
}

if ($Only -in "all", "windows") {
    Write-Host "== Windows (ZIP)"
    $win = "$Fe4rRoot\build\windows"
    Remove-Item -Recurse -Force $win -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force $win | Out-Null
    & $Godot --headless --path $Fe4rRoot --export-release "Windows Desktop" "$win\Strings.exe"
    if (-not (Test-Path "$win\Strings.exe")) { throw "Windows export failed: see the messages above (export templates installed?)" }
    $zip = "$out\strings-windows.zip"
    Remove-Item $zip -ErrorAction SilentlyContinue
    Compress-Archive -Path "$win\*" -DestinationPath $zip
}

Write-Host ""
Write-Host "Done:"
Get-ChildItem $out | ForEach-Object { "  {0}  ({1:N1} MB)" -f $_.FullName, ($_.Length / 1MB) }
Write-Host "Next: .\tools\upload_builds.ps1   (puts them on the website)"
