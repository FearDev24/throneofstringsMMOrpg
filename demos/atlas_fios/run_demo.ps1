# Opens the "Atlas de Fios" isometric test demo (not the game; no server, no saves).
#   .\demos\atlas_fios\run_demo.ps1
. "$PSScriptRoot\..\..\tools\_godot.ps1"
& $Godot --path "$PSScriptRoot\..\.." res://demos/atlas_fios/atlas_demo.tscn
