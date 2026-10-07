# Builds the client downloads offered on the website (docs/WEBSITE.md, "Client builds"):
#   build\downloads\strings-android.apk   Android, signed with the debug keystore (for testing)
#   build\downloads\strings-windows.zip   Windows: the .exe files and the .pck, zipped
# Needs the Godot 4.7.1 export templates and the Android SDK/JDK set in Godot's Editor
# Settings (docs/ANDROID_BUILD.md). Then send them with .\tools\upload_builds.ps1
#   .\tools\build_release.ps1
#   .\tools\build_release.ps1 -Only windows     (or -Only android)
param([ValidateSet("all", "android", "windows")][string]$Only = "all")
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\_godot.ps1"
$out = "$Fe4rRoot\build\downloads"
New-Item -ItemType Directory -Force $out | Out-Null

Write-Host "== Importing the project"
& $Godot --headless --path $Fe4rRoot --import | Out-Null

if ($Only -in "all", "android") {
    Write-Host "== Android (APK)"
    $apk = "$out\strings-android.apk"
    Remove-Item $apk -ErrorAction SilentlyContinue
    & $Godot --headless --path $Fe4rRoot --export-debug "Android Debug" $apk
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
