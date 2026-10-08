# One click to play: starts the local server on port 7878 (minimized) unless it is already
# running, then opens the game window. Used by the "Jogar" desktop shortcut (tools/make_shortcuts.ps1),
# so the game works without any assistant or terminal.
#   .\tools\play.ps1
#   .\tools\play.ps1 -Editor      (opens the map editor instead of the game)
param([switch]$Editor, [int]$Port = 7878)
. "$PSScriptRoot\_godot.ps1"
$gui = $Godot -replace "_console\.exe$", ".exe"
if (-not (Test-Path $gui)) { $gui = $Godot }
if ($Editor) {
    Start-Process -FilePath $gui -ArgumentList @("--path", "`"$Fe4rRoot`"", "res://editor/map_editor.tscn")
    exit 0
}
$running = Get-CimInstance Win32_Process -Filter "Name like 'Godot%'" |
    Where-Object { $_.CommandLine -like "*--server*" -and $_.CommandLine -like "*--port=$Port*" }
if (-not $running) {
    # local play: no e-mail confirmation (that is for the public server, docs/WEBSITE.md)
    Start-Process -FilePath $Godot -WindowStyle Minimized -ArgumentList @("--headless", "--path", "`"$Fe4rRoot`"", "--", "--server", "--port=$Port", "--no-email-confirmation")
    Start-Sleep -Seconds 4          # let the server load the maps before the client connects
}
# always this PC's server: the downloaded game shares the saved login settings on this machine
Start-Process -FilePath $gui -ArgumentList @("--path", "`"$Fe4rRoot`"", "--", "--host=127.0.0.1", "--port=$Port")
