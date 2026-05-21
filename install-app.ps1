[CmdletBinding()]
param(
    [string]$InstallDir = "$env:LOCALAPPDATA\ExternalSsdBackup",
    [switch]$DesktopShortcut
)

$ErrorActionPreference = 'Stop'
$SourceDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$AppName = 'External SSD Backup'
$LauncherName = 'External SSD Backup.cmd'
$BackupLauncherName = 'Run Backup Now.cmd'
$LauncherSource = Join-Path $SourceDir $LauncherName
$LauncherTarget = Join-Path $InstallDir $LauncherName
$BackupLauncherTarget = Join-Path $InstallDir $BackupLauncherName
$AppIcon = Join-Path $InstallDir 'icons\app.ico'
$BackupIcon = Join-Path $InstallDir 'icons\run-backup.ico'
$StartMenuDir = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\External SSD Backup'
$StartMenuShortcut = Join-Path $StartMenuDir 'External SSD Backup.lnk'
$StartMenuBackupShortcut = Join-Path $StartMenuDir 'Run Backup Now.lnk'
$DesktopShortcutPath = Join-Path ([Environment]::GetFolderPath('Desktop')) 'External SSD Backup.lnk'
$DesktopBackupShortcutPath = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Run Backup Now.lnk'

if (-not (Test-Path -LiteralPath $LauncherSource)) {
    throw "Cannot find launcher: $LauncherSource"
}

$exclude = @(
    '.git',
    '.watcher-last-run'
)

if (-not (Test-Path -LiteralPath $InstallDir)) {
    New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
}

Get-ChildItem -LiteralPath $SourceDir -Force |
    Where-Object { $exclude -notcontains $_.Name } |
    ForEach-Object {
        $destination = Join-Path $InstallDir $_.Name
        if ($_.PSIsContainer) {
            Copy-Item -LiteralPath $_.FullName -Destination $destination -Recurse -Force
        }
        else {
            Copy-Item -LiteralPath $_.FullName -Destination $destination -Force
        }
    }

if (-not (Test-Path -LiteralPath $StartMenuDir)) {
    New-Item -ItemType Directory -Path $StartMenuDir -Force | Out-Null
}

$shell = New-Object -ComObject WScript.Shell
$shortcut = $shell.CreateShortcut($StartMenuShortcut)
$shortcut.TargetPath = $LauncherTarget
$shortcut.WorkingDirectory = $InstallDir
$shortcut.Description = $AppName
if (Test-Path -LiteralPath $AppIcon) {
    $shortcut.IconLocation = $AppIcon
}
$shortcut.Save()

$backupShortcut = $shell.CreateShortcut($StartMenuBackupShortcut)
$backupShortcut.TargetPath = $BackupLauncherTarget
$backupShortcut.WorkingDirectory = $InstallDir
$backupShortcut.Description = 'Run the external SSD backup immediately'
if (Test-Path -LiteralPath $BackupIcon) {
    $backupShortcut.IconLocation = $BackupIcon
}
$backupShortcut.Save()

if ($DesktopShortcut) {
    $desktopShortcut = $shell.CreateShortcut($DesktopShortcutPath)
    $desktopShortcut.TargetPath = $LauncherTarget
    $desktopShortcut.WorkingDirectory = $InstallDir
    $desktopShortcut.Description = $AppName
    if (Test-Path -LiteralPath $AppIcon) {
        $desktopShortcut.IconLocation = $AppIcon
    }
    $desktopShortcut.Save()

    $desktopBackupShortcut = $shell.CreateShortcut($DesktopBackupShortcutPath)
    $desktopBackupShortcut.TargetPath = $BackupLauncherTarget
    $desktopBackupShortcut.WorkingDirectory = $InstallDir
    $desktopBackupShortcut.Description = 'Run the external SSD backup immediately'
    if (Test-Path -LiteralPath $BackupIcon) {
        $desktopBackupShortcut.IconLocation = $BackupIcon
    }
    $desktopBackupShortcut.Save()
}

Write-Host "Installed $AppName to:"
Write-Host "  $InstallDir"
Write-Host ""
Write-Host "Start Menu shortcut:"
Write-Host "  $StartMenuShortcut"
Write-Host "  $StartMenuBackupShortcut"
if ($DesktopShortcut) {
    Write-Host ""
    Write-Host "Desktop shortcut:"
    Write-Host "  $DesktopShortcutPath"
    Write-Host "  $DesktopBackupShortcutPath"
}
Write-Host ""
Write-Host "Open it from the Start Menu as '$AppName'."
