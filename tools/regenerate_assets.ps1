# Regenerates placeholder art and docs/ASSET_TODO.md (final art in assets/<category>/ is never touched).
. "$PSScriptRoot\_godot.ps1"
& $Godot --headless --path $Fe4rRoot --script res://tools/generate_placeholders.gd
& $Godot --headless --path $Fe4rRoot --import | Out-Null
& $Godot --headless --path $Fe4rRoot --script res://tools/asset_report.gd
