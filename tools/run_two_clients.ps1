# Dev convenience: starts a server and two logged-in clients side by side.
param([int]$Port = 7878)
. "$PSScriptRoot\_godot.ps1"
Start-Process -FilePath $Godot -ArgumentList @("--headless", "--path", $Fe4rRoot, "--", "--server", "--port=$Port") -WindowStyle Minimized
Start-Sleep -Seconds 3
& "$PSScriptRoot\run_client.ps1" -Port $Port -Auto "admin:secret123:Alda:warrior" -Register -Window "0,40"
& "$PSScriptRoot\run_client.ps1" -Port $Port -Auto "dev:secret123:Brenna:cleric" -Register -Window "640,400"
