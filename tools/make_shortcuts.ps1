# Creates desktop shortcuts: "Throne of Strings - Jogar", "... - Editor de Mapas" and
# "... - Parar Servidor". Run once:  .\tools\make_shortcuts.ps1
$root = Split-Path -Parent $PSScriptRoot
$desk = [Environment]::GetFolderPath("Desktop")
$ws = New-Object -ComObject WScript.Shell
$icon = Join-Path $root "icon.ico"
foreach ($s in @(
    @("Throne of Strings - Jogar", "play.ps1", ""),
    @("Throne of Strings - Editor de Mapas", "play.ps1", "-Editor"),
    @("Throne of Strings - Parar Servidor", "stop_server.ps1", ""))) {
    $lnk = $ws.CreateShortcut((Join-Path $desk ($s[0] + ".lnk")))
    $lnk.TargetPath = "powershell.exe"
    $lnk.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$(Join-Path $PSScriptRoot $s[1])`" $($s[2])"
    $lnk.WorkingDirectory = $root
    if (Test-Path $icon) { $lnk.IconLocation = $icon }
    $lnk.Save()
}
"Shortcuts created on $desk"
