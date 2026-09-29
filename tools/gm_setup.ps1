# GM security for the owner (docs/SECURITY.md). Run it yourself, on the server machine, where
# nobody else can see the screen.
#   .\tools\gm_setup.ps1                          create the owner ONCE (phone key + 12 words)
#   .\tools\gm_setup.ps1 -Action list             owner, GMs and authorized computers
#   .\tools\gm_setup.ps1 -Action rotate           new phone key + words (asks your code or words)
#   .\tools\gm_setup.ps1 -Action grant -Target <account>      make an account GM (asks your code)
#   .\tools\gm_setup.ps1 -Action revoke-gm -Target <account>  remove a GM (asks your code)
#   .\tools\gm_setup.ps1 -Action revoke -Target <device id>   remove one computer
#   .\tools\gm_setup.ps1 -Action revoke-all [-Target <account>]
param([string]$Action = "init", [string]$Target = "", [string]$DataDir = "")
. "$PSScriptRoot\_godot.ps1"
$a = @("--headless", "--path", $Fe4rRoot, "--script", "res://tools/gm_setup.gd", "--")
switch ($Action) {
    "init"       { $a += "--init" }
    "list"       { $a += "--list" }
    "rotate"     { $a += "--rotate" }
    "grant"      { $a += "--grant=$Target" }
    "revoke-gm"  { $a += "--revoke-gm=$Target" }
    "revoke"     { $a += "--revoke=$Target" }
    "revoke-all" { $a += "--revoke-all"; if ($Target) { $a += "--account=$Target" } }
}
if ($DataDir) { $a += "--data-dir=$DataDir" }
& $Godot @a 2>$null   # not piped: the window must pass your typed code straight to the tool
Write-Host ""
Read-Host "Press Enter to close"
