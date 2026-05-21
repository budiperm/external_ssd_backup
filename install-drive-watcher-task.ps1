[CmdletBinding()]
param(
    [string]$TaskName = 'External SSD Backup Drive Watcher'
)

$ErrorActionPreference = 'Stop'
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$WatcherScript = Join-Path $ScriptDir 'watch-drive.ps1'
$StartupValueName = 'ExternalSsdBackupDriveWatcher'
$StartupRegistryPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'

if (-not (Test-Path -LiteralPath $WatcherScript)) {
    throw "Cannot find watch-drive.ps1 at $WatcherScript"
}

function Stop-ExistingWatcher {
    Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -and $_.CommandLine -match [regex]::Escape($WatcherScript) } |
        ForEach-Object {
            Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
            Write-Host "Stopped existing watcher process: $($_.ProcessId)"
        }
}

function Install-StartupWatcher {
    $command = 'powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}"' -f $WatcherScript
    New-Item -Path $StartupRegistryPath -Force | Out-Null
    New-ItemProperty -Path $StartupRegistryPath -Name $StartupValueName -Value $command -PropertyType String -Force | Out-Null

    $oldTask = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    if ($oldTask) {
        Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
        Write-Host "Removed old scheduled-task watcher."
    }

    Write-Host "Installed backup-on-connect watcher using your user Startup registration."
    Stop-ExistingWatcher
    Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', $WatcherScript) -WindowStyle Hidden
    Write-Host "Started the watcher now. It will also start after your next sign-in."
}

Install-StartupWatcher
