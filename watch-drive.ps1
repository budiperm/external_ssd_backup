[CmdletBinding()]
param(
    [int]$CooldownSeconds = 15,
    [int]$PollSeconds = 5
)

$ErrorActionPreference = 'Stop'
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ConfigPath = Join-Path $ScriptDir 'config.json'
$BackupScript = Join-Path $ScriptDir 'backup.ps1'
$LogDir = Join-Path $ScriptDir 'Logs'
$StatePath = Join-Path $ScriptDir '.watcher-last-run'
$MutexName = 'Local\ExternalSsdBackupDriveWatcher'
$mutex = New-Object System.Threading.Mutex($false, $MutexName)
$hasMutex = $false

if (-not (Test-Path -LiteralPath $LogDir)) {
    New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
}

function Write-WatcherLog {
    param([string]$Message)
    $line = '{0} {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    Add-Content -LiteralPath (Join-Path $LogDir 'drive-watcher.log') -Value $line
}

function Test-TargetPresent {
    $config = Get-Content -LiteralPath $ConfigPath -Raw | ConvertFrom-Json

    if (-not [string]::IsNullOrWhiteSpace([string]$config.Target.DriveLetter)) {
        $letter = ([string]$config.Target.DriveLetter).Trim().TrimEnd(':')
        return Test-Path -LiteralPath "$letter`:\"
    }

    $label = [string]$config.Target.VolumeLabel
    if ([string]::IsNullOrWhiteSpace($label)) {
        return $false
    }

    $volume = Get-Volume |
        Where-Object { $_.FileSystemLabel -eq $label -and $_.DriveLetter } |
        Select-Object -First 1

    return [bool]$volume
}

function Test-CooldownElapsed {
    if (-not (Test-Path -LiteralPath $StatePath)) {
        return $true
    }

    $last = Get-Content -LiteralPath $StatePath -ErrorAction SilentlyContinue | Select-Object -First 1
    $lastRun = [datetime]::MinValue
    if (-not [datetime]::TryParse($last, [ref]$lastRun)) {
        return $true
    }

    return ((Get-Date) - $lastRun).TotalSeconds -ge $CooldownSeconds
}

try {
    $hasMutex = $mutex.WaitOne(0)
    if (-not $hasMutex) {
        Write-WatcherLog "Drive watcher is already running; exiting duplicate instance."
        exit 0
    }

    Write-WatcherLog "Drive watcher started. PollSeconds=$PollSeconds CooldownSeconds=$CooldownSeconds."
    $wasPresent = Test-TargetPresent
    $ranForCurrentPresence = $false
    if ($wasPresent) {
        Write-WatcherLog "Configured target is already connected."
    }

    while ($true) {
        try {
            $isPresent = Test-TargetPresent
            $justConnected = $isPresent -and -not $wasPresent
            $shouldRunAtStartup = $isPresent -and -not $ranForCurrentPresence

            if ($justConnected) {
                Write-WatcherLog "Configured target connected."
            }

            if (-not $isPresent -and $wasPresent) {
                Write-WatcherLog "Configured target disconnected."
            }

            if (($justConnected -or $shouldRunAtStartup) -and -not $ranForCurrentPresence -and (Test-CooldownElapsed)) {
                Write-WatcherLog "Configured target detected; starting backup."
                Set-Content -LiteralPath $StatePath -Value (Get-Date).ToString('o')
                Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $BackupScript, '-ArchiveConflict', 'Skip') -WindowStyle Hidden
                $ranForCurrentPresence = $true
            }
            elseif (($justConnected -or $shouldRunAtStartup) -and -not $ranForCurrentPresence) {
                Write-WatcherLog "Configured target detected, but backup was skipped because the last run was less than $CooldownSeconds seconds ago."
            }

            if (-not $isPresent) {
                $ranForCurrentPresence = $false
            }

            $wasPresent = $isPresent
            Start-Sleep -Seconds $PollSeconds
        }
        catch {
            Write-WatcherLog "ERROR: $($_.Exception.Message)"
            Start-Sleep -Seconds 30
        }
    }
}
finally {
    if ($hasMutex) {
        $mutex.ReleaseMutex()
    }
    $mutex.Dispose()
}
