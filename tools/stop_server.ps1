# Stops the local game server(s) started by tools/play.ps1 or tools/run_server.ps1.
# The server saves players on logout and on its autosave; close the game first.
Get-CimInstance Win32_Process -Filter "Name like 'Godot%'" |
    Where-Object { $_.CommandLine -like "*--server*" } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
