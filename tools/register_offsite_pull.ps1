# Registers the Windows scheduled task that downloads the off-VM backup copy once a day
# (tools\pull_offsite_backup.ps1, docs/BACKUPS.md "Off-VM copies"): at 09:00 and at logon, so a
# day the PC was off is caught up when it is turned on. Runs as the current user, no admin.
#   .\tools\register_offsite_pull.ps1            create or update the task
#   .\tools\register_offsite_pull.ps1 -Remove    remove it
param([switch]$Remove)
$ErrorActionPreference = "Stop"
$name = "Strings - copia do backup"
if ($Remove) {
    Unregister-ScheduledTask -TaskName $name -Confirm:$false -ErrorAction SilentlyContinue
    Write-Output "Removed: $name"
    exit 0
}
$script = Join-Path $PSScriptRoot "pull_offsite_backup.ps1"
$action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$script`""
$triggers = @((New-ScheduledTaskTrigger -Daily -At 9am), (New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME))
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 10)
Register-ScheduledTask -TaskName $name -Action $action -Trigger $triggers -Settings $settings -Description "Downloads the encrypted off-VM backup of the Strings server (docs/BACKUPS.md)." -Force | Out-Null
Write-Output "Registered: $name (daily 09:00 and at logon). Copies go to $env:USERPROFILE\Documents\StringsBackups"
