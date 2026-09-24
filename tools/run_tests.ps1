# Unit tests (fast, in-process, fake clock). Exit code 0 = all green.
#   .\tools\run_tests.ps1            .\tools\run_tests.ps1 -Filter party
param([string]$Filter = "")
. "$PSScriptRoot\_godot.ps1"
& $Godot --headless --path $Fe4rRoot --import | Out-Null
$a = @("--headless", "--path", $Fe4rRoot, "--script", "res://tests/run_tests.gd")
if ($Filter) { $a += @("--", $Filter) }
& $Godot @a
exit $LASTEXITCODE
