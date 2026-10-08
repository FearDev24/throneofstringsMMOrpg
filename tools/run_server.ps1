# Starts the authoritative headless server.
#   .\tools\run_server.ps1                 (port 7878, data in %APPDATA%\Godot\app_userdata\Fe4r\server_data)
#   .\tools\run_server.ps1 -Port 7900 -DataDir C:\fe4r_data -NoDev
param([int]$Port = 7878, [string]$DataDir = "", [switch]$NoDev)
. "$PSScriptRoot\_godot.ps1"
$a = @("--headless", "--path", $Fe4rRoot, "--", "--server", "--port=$Port")
if ($DataDir) { $a += "--data-dir=$DataDir" }
if ($NoDev) { $a += "--no-dev" } else { $a += "--no-email-confirmation" }   # local dev: no e-mail step
& $Godot @a
