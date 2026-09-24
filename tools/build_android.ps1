# Builds the signed debug APK (debug keystore from Godot editor settings).
#   .\tools\build_android.ps1            -> build\android\fe4r-debug.apk
#   .\tools\build_android.ps1 -Install   (adb install on the connected device/emulator)
param([switch]$Install)
. "$PSScriptRoot\_godot.ps1"
New-Item -ItemType Directory -Force "$Fe4rRoot\build\android" | Out-Null
& $Godot --headless --path $Fe4rRoot --import | Out-Null
& $Godot --headless --path $Fe4rRoot --export-debug "Android Debug" "$Fe4rRoot\build\android\fe4r-debug.apk"
if ($Install) { adb install -r "$Fe4rRoot\build\android\fe4r-debug.apk" }
