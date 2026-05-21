[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

function Invoke-Script {
    param(
        [Parameter(Mandatory)][string]$FileName,
        [string[]]$Arguments = @()
    )

    $path = Join-Path $ScriptDir $FileName
    if (-not (Test-Path -LiteralPath $path)) {
        Write-Host "Missing file: $path"
        return
    }

    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $path @Arguments
}

function Pause-Menu {
    Write-Host ""
    Read-Host "Press Enter to return to the menu"
}

function Open-TextFile {
    param([Parameter(Mandatory)][string]$FileName)

    $path = Join-Path $ScriptDir $FileName
    if (Test-Path -LiteralPath $path) {
        Start-Process notepad.exe -ArgumentList "`"$path`""
    }
    else {
        Write-Host "Missing file: $path"
    }
}

function Show-TaskStatus {
    $startupRegistryPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
    $startupValueName = 'ExternalSsdBackupDriveWatcher'
    $statusPath = Join-Path $ScriptDir 'backup-status.json'
    $taskNames = @(
        'External SSD Daily Backup'
    )

    Write-Host ""
    Write-Host "Current backup"
    if (Test-Path -LiteralPath $statusPath) {
        try {
            $status = Get-Content -LiteralPath $statusPath -Raw | ConvertFrom-Json
            Write-Host "  Running"
            Write-Host "  Started: $($status.StartedAt)"
            Write-Host "  Status: $($status.Message)"
        }
        catch {
            Write-Host "  Running"
        }
    }
    else {
        Write-Host "  Not running"
    }

    foreach ($taskName in $taskNames) {
        $task = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
        if ($task) {
            Write-Host ""
            Write-Host $taskName
            Write-Host "  State: $($task.State)"
            $info = Get-ScheduledTaskInfo -TaskName $taskName -ErrorAction SilentlyContinue
            if ($info) {
                Write-Host "  Last run: $($info.LastRunTime)"
                Write-Host "  Last result: $($info.LastTaskResult)"
                Write-Host "  Next run: $($info.NextRunTime)"
            }
        }
        else {
            Write-Host ""
            Write-Host "$taskName"
            Write-Host "  Not installed"
        }
    }

    $startupValue = Get-ItemProperty -Path $startupRegistryPath -Name $startupValueName -ErrorAction SilentlyContinue
    Write-Host ""
    Write-Host "Backup-on-connect Startup fallback"
    if ($startupValue) {
        Write-Host "  Installed for current user"
    }
    else {
        Write-Host "  Not installed"
    }

    $scriptPath = Join-Path $ScriptDir 'watch-drive.ps1'
    $watcherProcess = Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -and $_.CommandLine -match [regex]::Escape($scriptPath) } |
        Select-Object -First 1

    Write-Host ""
    Write-Host "Backup-on-connect watcher process"
    if ($watcherProcess) {
        Write-Host "  Running"
        Write-Host "  Process ID: $($watcherProcess.ProcessId)"
    }
    else {
        Write-Host "  Not running"
        Write-Host "  Run option 4 to start it."
    }

    $watcherLog = Join-Path $ScriptDir 'Logs\drive-watcher.log'
    if (Test-Path -LiteralPath $watcherLog) {
        Write-Host ""
        Write-Host "Recent watcher log:"
        Get-Content -LiteralPath $watcherLog -Tail 8
    }
}

function Remove-BackupTasks {
    $startupRegistryPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
    $startupValueName = 'ExternalSsdBackupDriveWatcher'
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
        else {
            Write-Host "Scheduled task not found: $taskName"
        }
    }

    if (Get-ItemProperty -Path $startupRegistryPath -Name $startupValueName -ErrorAction SilentlyContinue) {
        Remove-ItemProperty -Path $startupRegistryPath -Name $startupValueName -ErrorAction SilentlyContinue
        Write-Host "Removed backup-on-connect Startup fallback."
    }

    $scriptPath = Join-Path $ScriptDir 'watch-drive.ps1'
    Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -and $_.CommandLine -match [regex]::Escape($scriptPath) } |
        ForEach-Object {
            Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
            Write-Host "Stopped watcher process: $($_.ProcessId)"
        }
}

function Read-MenuChoice {
    while ($true) {
        $choice = Read-Host "Choose an option"
        if ($choice -match '^[0-9]+$') {
            return [int]$choice
        }
        Write-Host "Please enter a menu number."
    }
}

while ($true) {
    Clear-Host
    Write-Host "External SSD Backup"
    Write-Host "==================="
    Write-Host ""
    Write-Host "1. First-time setup / edit backup config"
    Write-Host "2. Run backup now"
    Write-Host "3. Install or update daily schedule"
    Write-Host "4. Install/start backup-on-connect watcher"
    Write-Host "5. Show scheduled task status"
    Write-Host "6. List drives"
    Write-Host "7. Open config.json"
    Write-Host "8. Open README"
    Write-Host "9. Remove scheduled tasks"
    Write-Host "0. Exit"
    Write-Host ""

    switch (Read-MenuChoice) {
        1 {
            Invoke-Script -FileName 'setup.ps1'
            Pause-Menu
        }
        2 {
            Invoke-Script -FileName 'backup.ps1'
            Pause-Menu
        }
        3 {
            Invoke-Script -FileName 'install-scheduled-task.ps1'
            Pause-Menu
        }
        4 {
            Invoke-Script -FileName 'install-drive-watcher-task.ps1'
            Pause-Menu
        }
        5 {
            Show-TaskStatus
            Pause-Menu
        }
        6 {
            Invoke-Script -FileName 'list-drives.ps1'
            Pause-Menu
        }
        7 {
            Open-TextFile -FileName 'config.json'
            Pause-Menu
        }
        8 {
            Open-TextFile -FileName 'README.md'
            Pause-Menu
        }
        9 {
            $confirm = Read-Host 'Remove both scheduled tasks? (y/n)'
            if ($confirm -match '^(y|yes)$') {
                Remove-BackupTasks
            }
            else {
                Write-Host "Cancelled."
            }
            Pause-Menu
        }
        0 {
            exit 0
        }
        default {
            Write-Host "Unknown option."
            Pause-Menu
        }
    }
}
