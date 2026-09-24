# Resolves the Godot 4.7 console executable. Override with $env:FE4R_GODOT.
$Global:Fe4rRoot = Split-Path -Parent $PSScriptRoot
if ($env:FE4R_GODOT) { $Global:Godot = $env:FE4R_GODOT }
else {
    $candidates = @(
        "$env:USERPROFILE\Desktop\godot\Godot_v4.7.1-stable_win64_console.exe",
        "C:\Godot\Godot_v4.7.1-stable_win64_console.exe"
    )
    $Global:Godot = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
    if (-not $Global:Godot) { $Global:Godot = (Get-Command godot -ErrorAction SilentlyContinue).Source }
}
if (-not $Global:Godot) { throw "Godot 4.7 not found. Set `$env:FE4R_GODOT to the console executable." }
