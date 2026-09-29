# GM security setup for the owner (docs/SECURITY.md). Run it yourself, on the server machine,
# in a window nobody else can see: it shows the phone secret and the 12 recovery words ONCE.
#   .\tools\gm_setup.ps1                     make 'admin' a GM (new phone secret + 12 words)
#   .\tools\gm_setup.ps1 -Action list        authorized computers
#   .\tools\gm_setup.ps1 -Action revoke -Id <id>
#   .\tools\gm_setup.ps1 -Action revoke-all
param([string]$Account = "admin", [string]$Action = "init", [string]$Id = "", [string]$DataDir = "")
. "$PSScriptRoot\_godot.ps1"
$a = @("--headless", "--path", $Fe4rRoot, "--script", "res://tools/gm_setup.gd", "--", "--account=$Account")
switch ($Action) {
    "init"       { $a += "--init" }
    "list"       { $a += "--list" }
    "revoke"     { $a += "--revoke=$Id" }
    "revoke-all" { $a += "--revoke-all" }
    "remove"     { $a += "--remove" }
}
if ($DataDir) { $a += "--data-dir=$DataDir" }
& $Godot @a 2>$null | Where-Object { $_ -notmatch "^Godot Engine" }
Write-Host ""
Read-Host "Press Enter to close (the words disappear with this window)"
