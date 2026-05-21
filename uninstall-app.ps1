[CmdletBinding()]
param(
    [string]$InstallDir = "$env:LOCALAPPDATA\ExternalSsdBackup"
)

$ErrorActionPreference = 'Stop'
$StartMenuDir = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\External SSD Backup'
$DesktopShortcutPath = Join-Path ([Environment]::GetFolderPath('Desktop')) 'External SSD Backup.lnk'
$DesktopBackupShortcutPath = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Run Backup Now.lnk'
$StartupRegistryPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$StartupValueName = 'ExternalSsdBackupDriveWatcher'
$WatcherScript = Join-Path $InstallDir 'watch-drive.ps1'
$taskNames = @(
    'External SSD Daily Backup',
    'External SSD Backup Drive Watcher'
)

foreach ($taskName in $taskNames) {
    $task = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
    if ($task) {
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
        Write-Host "Removed scheduled task: $taskName"
    }
}

Remove-ItemProperty -Path $StartupRegistryPath -Name $StartupValueName -ErrorAction SilentlyContinue

Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -and $_.CommandLine -match [regex]::Escape($WatcherScript) } |
    ForEach-Object {
        Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
        Write-Host "Stopped watcher process: $($_.ProcessId)"
    }

if (Test-Path -LiteralPath $StartMenuDir) {
    Remove-Item -LiteralPath $StartMenuDir -Recurse -Force
    Write-Host "Removed Start Menu shortcut folder."
}

if (Test-Path -LiteralPath $DesktopShortcutPath) {
    Remove-Item -LiteralPath $DesktopShortcutPath -Force
    Write-Host "Removed Desktop shortcut."
}

if (Test-Path -LiteralPath $DesktopBackupShortcutPath) {
    Remove-Item -LiteralPath $DesktopBackupShortcutPath -Force
    Write-Host "Removed Run Backup Now Desktop shortcut."
}

if (Test-Path -LiteralPath $InstallDir) {
    $confirm = Read-Host "Remove installed app files at '$InstallDir'? This does not remove backups from the SSD. (y/n)"
    if ($confirm -match '^(y|yes)$') {
        Remove-Item -LiteralPath $InstallDir -Recurse -Force
        Write-Host "Removed installed app files."
    }
    else {
        Write-Host "Kept installed app files."
    }
}

Write-Host "Uninstall complete."
