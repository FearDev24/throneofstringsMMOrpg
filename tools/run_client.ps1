# Starts a desktop client window (1280x720 = 2x the 640x360 virtual resolution).
#   .\tools\run_client.ps1
#   .\tools\run_client.ps1 -Auto "admin:secret123:Alda:warrior" -Register -Window "0,0"
param([string]$Server = "127.0.0.1", [int]$Port = 7878, [string]$Auto = "", [switch]$Register, [string]$Window = "")
. "$PSScriptRoot\_godot.ps1"
$exe = $Godot -replace "_console\.exe$", ".exe"
if (-not (Test-Path $exe)) { $exe = $Godot }
$a = @("--path", $Fe4rRoot, "--", "--client", "--host=$Server", "--port=$Port")
if ($Auto) { $a += "--auto=$Auto" }
if ($Register) { $a += "--register" }
if ($Window) { $a += "--window=$Window" }
Start-Process -FilePath $exe -ArgumentList $a
