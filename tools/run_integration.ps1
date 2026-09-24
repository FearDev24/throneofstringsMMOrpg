# End-to-end test: launches the REAL server process and two network clients and plays
# the whole vertical slice (takes ~6 minutes). Use -External host:port for a running server.
param([string]$External = "")
. "$PSScriptRoot\_godot.ps1"
$a = @("--headless", "--path", $Fe4rRoot, "--script", "res://tests/integration/integration_test.gd")
if ($External) { $a += @("--", "--external=$External") }
& $Godot @a
exit $LASTEXITCODE
