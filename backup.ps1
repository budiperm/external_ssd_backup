[CmdletBinding()]
param(
    [switch]$SkipArchive,
    [switch]$EnforceSchedule,
    [ValidateSet('Prompt', 'Skip', 'Overwrite')]
    [string]$ArchiveConflict = 'Prompt'
)

$ErrorActionPreference = 'Stop'
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ConfigPath = Join-Path $ScriptDir 'config.json'
$LocalLogDir = Join-Path $ScriptDir 'Logs'
$LocalStatusPath = Join-Path $ScriptDir 'backup-status.json'
$IndicatorScript = Join-Path $ScriptDir 'backup-indicator.ps1'
$RunStarted = Get-Date
$TargetStatusPath = $null
$IndicatorProcess = $null

function New-Directory {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -ItemType Directory -Path $Path -Force | Out-Null
    }
}

function Write-BackupLog {
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO', 'WARN', 'ERROR')]
        [string]$Level = 'INFO'
    )

    $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    Write-Host $line
    if ($script:LogFile) {
        Add-Content -LiteralPath $script:LogFile -Value $line
    }
}

function Set-BackupStatus {
    param([Parameter(Mandatory)][string]$Message)

    $status = [ordered]@{
        IsRunning = $true
        StartedAt = $RunStarted.ToString('o')
        UpdatedAt = (Get-Date).ToString('o')
        Message = $Message
    }

    $json = $status | ConvertTo-Json -Depth 4
    Set-Content -LiteralPath $LocalStatusPath -Value $json -Encoding UTF8

    if ($script:TargetStatusPath) {
        Set-Content -LiteralPath $script:TargetStatusPath -Value $json -Encoding UTF8
    }
}

function Start-BackupIndicator {
    if (-not (Test-Path -LiteralPath $IndicatorScript)) {
        return
    }

    try {
        $script:IndicatorProcess = Start-Process -FilePath 'powershell.exe' -ArgumentList @(
            '-NoProfile',
            '-ExecutionPolicy',
            'Bypass',
            '-File',
            $IndicatorScript,
            '-StatusPath',
            $LocalStatusPath
        ) -PassThru
    }
    catch {
        Write-BackupLog "Could not start backup indicator: $($_.Exception.Message)" 'WARN'
    }
}

function Clear-BackupStatus {
    Remove-Item -LiteralPath $LocalStatusPath -Force -ErrorAction SilentlyContinue

    if ($script:TargetStatusPath) {
        Remove-Item -LiteralPath $script:TargetStatusPath -Force -ErrorAction SilentlyContinue
    }
}

function Get-SafeName {
    param([Parameter(Mandatory)][string]$Path)
    $resolved = $Path.TrimEnd('\')
    $safe = $resolved -replace '[:\\\/]+', '_' -replace '[^\w\-. ]', '_'
    return $safe.Trim('_')
}

function Resolve-TargetRoot {
    param([Parameter(Mandatory)]$Config)

    $driveLetter = [string]$Config.Target.DriveLetter
    if (-not [string]::IsNullOrWhiteSpace($driveLetter)) {
        $letter = $driveLetter.Trim().TrimEnd(':')
        $root = "$letter`:\"
        if (Test-Path -LiteralPath $root) {
            return $root
        }
        throw "Configured target drive $root is not available or is locked."
    }

    $label = [string]$Config.Target.VolumeLabel
    if ([string]::IsNullOrWhiteSpace($label)) {
        throw "Set either Target.DriveLetter or Target.VolumeLabel in config.json."
    }

    $volume = Get-Volume |
        Where-Object { $_.FileSystemLabel -eq $label -and $_.DriveLetter } |
        Select-Object -First 1

    if (-not $volume) {
        throw "No unlocked volume with label '$label' was found. Connect and unlock the external SSD, or update config.json."
    }

    $root = "$($volume.DriveLetter):\"
    if (-not (Test-Path -LiteralPath $root)) {
        throw "Target volume '$label' exists at $root but is not accessible. It may still be BitLocker-locked."
    }
    return $root
}

function Invoke-Robocopy {
    param(
        [Parameter(Mandatory)][string]$Source,
        [Parameter(Mandatory)][string]$Destination,
        [Parameter(Mandatory)]$Config,
        [Parameter(Mandatory)][string]$LogPath
    )

    New-Directory -Path $Destination

    $args = @(
        $Source,
        $Destination,
        '/MIR',
        '/COPY:DAT',
        '/DCOPY:DAT',
        '/XJ',
        '/FFT',
        "/MT:$([int]$Config.Mirror.Threads)",
        "/R:$([int]$Config.Mirror.Retries)",
        "/W:$([int]$Config.Mirror.WaitSeconds)",
        '/NP',
        '/TEE',
        "/LOG+:$LogPath"
    )

    if ($Config.Mirror.ExcludeDirectories -and $Config.Mirror.ExcludeDirectories.Count -gt 0) {
        $args += '/XD'
        $args += @($Config.Mirror.ExcludeDirectories)
    }

    if ($Config.Mirror.ExcludeFiles -and $Config.Mirror.ExcludeFiles.Count -gt 0) {
        $args += '/XF'
        $args += @($Config.Mirror.ExcludeFiles)
    }

    & robocopy @args
    $code = $LASTEXITCODE
    if ($code -ge 8) {
        throw "Robocopy failed with exit code $code for '$Source' -> '$Destination'."
    }

    Write-BackupLog "Robocopy completed with exit code $code for '$Source'."
}

function Remove-OldArchives {
    param(
        [Parameter(Mandatory)][string]$ArchivesRoot,
        [Parameter(Mandatory)][int]$RetentionCount,
        [Parameter(Mandatory)][string]$ArchiveFormat
    )

    if ($RetentionCount -lt 1) {
        throw "Archive.RetentionCount must be at least 1."
    }

    if ($ArchiveFormat -eq 'zip') {
        $archives = Get-ChildItem -LiteralPath $ArchivesRoot -File -Filter '*.zip' -ErrorAction SilentlyContinue |
            Sort-Object BaseName -Descending
    }
    else {
        $archives = Get-ChildItem -LiteralPath $ArchivesRoot -Directory -ErrorAction SilentlyContinue |
            Sort-Object Name -Descending
    }

    $archives |
        Select-Object -Skip $RetentionCount |
        ForEach-Object {
            Write-BackupLog "Removing old archive '$($_.FullName)'."
            Remove-Item -LiteralPath $_.FullName -Recurse -Force
        }
}

function Read-ArchiveConflictChoice {
    param([Parameter(Mandatory)][string]$ExistingPath)

    Write-Host ""
    Write-Host "Archive already exists for this backup period:"
    Write-Host "  $ExistingPath"
    Write-Host ""
    Write-Host "1. Skip archive creation"
    Write-Host "2. Overwrite existing archive"

    while ($true) {
        $choice = Read-Host "Choose an option [1]"
        if ([string]::IsNullOrWhiteSpace($choice) -or $choice -eq '1') {
            return 'Skip'
        }
        if ($choice -eq '2') {
            return 'Overwrite'
        }
        Write-Host "Please choose 1 or 2."
    }
}

function Remove-OldLogs {
    param(
        [Parameter(Mandatory)][string]$LogsRoot,
        [Parameter(Mandatory)][int]$RetentionDays
    )

    if ($RetentionDays -lt 1) {
        return
    }

    $cutoff = (Get-Date).AddDays(-$RetentionDays)
    Get-ChildItem -LiteralPath $LogsRoot -File -Filter '*.log' -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -lt $cutoff } |
        Remove-Item -Force
}

function Test-BackupConfigured {
    param([Parameter(Mandatory)]$Config)

    if ($null -eq $Config.IsConfigured -or -not [bool]$Config.IsConfigured) {
        return $false
    }

    if (-not $Config.SourcePaths -or @($Config.SourcePaths).Count -eq 0) {
        return $false
    }

    $driveLetter = [string]$Config.Target.DriveLetter
    $volumeLabel = [string]$Config.Target.VolumeLabel
    if ([string]::IsNullOrWhiteSpace($driveLetter) -and [string]::IsNullOrWhiteSpace($volumeLabel)) {
        return $false
    }

    if ([string]::IsNullOrWhiteSpace([string]$Config.Target.BackupRoot)) {
        return $false
    }

    return $true
}

function Get-ArchiveFormat {
    param([Parameter(Mandatory)]$Config)

    $format = [string]$Config.Archive.Format
    if ([string]::IsNullOrWhiteSpace($format)) {
        return 'zip'
    }

    $format = $format.ToLowerInvariant()
    if ($format -notin @('zip', 'folder')) {
        throw "Archive.Format must be either 'zip' or 'folder'."
    }

    return $format
}

function Get-ArchivePeriodInfo {
    param(
        [Parameter(Mandatory)]$Config,
        [Parameter(Mandatory)][datetime]$Date
    )

    $period = [string]$Config.Archive.Period
    if ([string]::IsNullOrWhiteSpace($period)) {
        $period = 'daily'
    }
    $period = $period.ToLowerInvariant()

    switch ($period) {
        'daily' {
            return @{
                Label = 'day'
                Prefix = 'daily_{0}' -f $Date.ToString('yyyy-MM-dd')
            }
        }
        'everyndays' {
            $intervalDays = [int]$Config.Archive.IntervalDays
            if ($intervalDays -lt 1) {
                $intervalDays = 1
            }

            $anchorText = [string]$Config.Archive.AnchorDate
            $anchorDate = $Date.Date
            if (-not [string]::IsNullOrWhiteSpace($anchorText)) {
                $anchorDate = [datetime]::ParseExact($anchorText, 'yyyy-MM-dd', $null).Date
            }

            $daysSinceAnchor = [math]::Floor(($Date.Date - $anchorDate).TotalDays)
            $bucket = [math]::Floor($daysSinceAnchor / $intervalDays)
            $periodStart = $anchorDate.AddDays($bucket * $intervalDays)
            return @{
                Label = "every $intervalDays days"
                Prefix = 'every{0}days_{1}' -f $intervalDays, $periodStart.ToString('yyyy-MM-dd')
            }
        }
        'weekly' {
            $calendar = [System.Globalization.CultureInfo]::InvariantCulture.Calendar
            $week = $calendar.GetWeekOfYear($Date, [System.Globalization.CalendarWeekRule]::FirstFourDayWeek, [DayOfWeek]::Monday)
            return @{
                Label = 'week'
                Prefix = 'weekly_{0}-W{1:D2}' -f $Date.Year, $week
            }
        }
        'monthly' {
            return @{
                Label = 'month'
                Prefix = 'monthly_{0}' -f $Date.ToString('yyyy-MM')
            }
        }
        default {
            throw "Archive.Period must be daily, everyNDays, weekly, or monthly."
        }
    }
}

function New-ZipArchive {
    param(
        [Parameter(Mandatory)][string]$SourceDirectory,
        [Parameter(Mandatory)][string]$ZipPath
    )

    Add-Type -AssemblyName System.IO.Compression.FileSystem
    if (Test-Path -LiteralPath $ZipPath) {
        Remove-Item -LiteralPath $ZipPath -Force
    }

    [System.IO.Compression.ZipFile]::CreateFromDirectory(
        $SourceDirectory,
        $ZipPath,
        [System.IO.Compression.CompressionLevel]::Optimal,
        $false
    )
}

function Get-ExistingArchiveForPeriod {
    param(
        [Parameter(Mandatory)][string]$ArchivesRoot,
        [Parameter(Mandatory)][string]$ArchiveFormat,
        [Parameter(Mandatory)][string]$ArchiveNamePrefix
    )

    if (-not (Test-Path -LiteralPath $ArchivesRoot)) {
        return $null
    }

    if ($ArchiveFormat -eq 'zip') {
        return Get-ChildItem -LiteralPath $ArchivesRoot -File -Filter "$ArchiveNamePrefix*.zip" -ErrorAction SilentlyContinue |
            Select-Object -First 1
    }

    return Get-ChildItem -LiteralPath $ArchivesRoot -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like "$ArchiveNamePrefix*" } |
        Select-Object -First 1
}

function Test-ScheduleDue {
    param(
        [Parameter(Mandatory)]$Config,
        [Parameter(Mandatory)][datetime]$Date
    )

    $period = [string]$Config.Archive.Period
    if ([string]::IsNullOrWhiteSpace($period)) {
        return $true
    }

    switch ($period.ToLowerInvariant()) {
        'daily' {
            return $true
        }
        'everyndays' {
            $intervalDays = [int]$Config.Archive.IntervalDays
            if ($intervalDays -lt 1) {
                $intervalDays = 1
            }
            $anchorText = [string]$Config.Archive.AnchorDate
            if ([string]::IsNullOrWhiteSpace($anchorText)) {
                return $true
            }
            $anchorDate = [datetime]::ParseExact($anchorText, 'yyyy-MM-dd', $null).Date
            $daysSinceAnchor = [math]::Floor(($Date.Date - $anchorDate).TotalDays)
            return ($daysSinceAnchor % $intervalDays) -eq 0
        }
        'weekly' {
            $day = [string]$Config.Archive.WeeklyDay
            if ([string]::IsNullOrWhiteSpace($day)) {
                return $true
            }
            return $Date.DayOfWeek.ToString() -eq $day
        }
        'monthly' {
            $day = [int]$Config.Archive.MonthlyDay
            if ($day -lt 1) {
                $day = 1
            }
            $lastDay = [datetime]::DaysInMonth($Date.Year, $Date.Month)
            if ($day -gt $lastDay) {
                $day = $lastDay
            }
            return $Date.Day -eq $day
        }
        default {
            return $true
        }
    }
}

New-Directory -Path $LocalLogDir
$script:LogFile = Join-Path $LocalLogDir ('backup_{0}.log' -f $RunStarted.ToString('yyyyMMdd_HHmmss'))

try {
    if (-not (Test-Path -LiteralPath $ConfigPath)) {
        throw "Missing config file: $ConfigPath"
    }

    $config = Get-Content -LiteralPath $ConfigPath -Raw | ConvertFrom-Json
    Write-BackupLog "Backup started."

    if (-not (Test-BackupConfigured -Config $config)) {
        throw "Backup is not configured yet. Run setup.cmd or choose 'First-time setup / edit backup config' from the main menu first."
    }

    if ($EnforceSchedule -and -not (Test-ScheduleDue -Config $config -Date $RunStarted)) {
        Write-BackupLog "Scheduled backup skipped because today is outside the configured schedule window."
        exit 0
    }

    $targetDriveRoot = Resolve-TargetRoot -Config $config
    $backupRoot = Join-Path $targetDriveRoot ([string]$config.Target.BackupRoot)
    $currentRoot = Join-Path $backupRoot ([string]$config.Mirror.FolderName)
    $archivesRoot = Join-Path $backupRoot ([string]$config.Archive.FolderName)
    $targetLogRoot = Join-Path $backupRoot ([string]$config.Logs.FolderName)
    $script:TargetStatusPath = Join-Path $backupRoot 'BACKUP_IN_PROGRESS_DO_NOT_UNPLUG.json'

    New-Directory -Path $backupRoot
    New-Directory -Path $currentRoot
    New-Directory -Path $targetLogRoot

    $targetLogFile = Join-Path $targetLogRoot ('backup_{0}.log' -f $RunStarted.ToString('yyyyMMdd_HHmmss'))
    Copy-Item -LiteralPath $script:LogFile -Destination $targetLogFile -Force
    $script:LogFile = $targetLogFile

    Write-BackupLog "Target resolved to $targetDriveRoot."
    Set-BackupStatus "Target connected. Preparing file mirror..."

    $validSources = @()
    foreach ($source in @($config.SourcePaths)) {
        if (Test-Path -LiteralPath $source) {
            $validSources += (Resolve-Path -LiteralPath $source).Path
        }
        else {
            Write-BackupLog "Source path does not exist and will be skipped: $source" 'WARN'
        }
    }

    if ($validSources.Count -eq 0) {
        throw "No configured source paths were found."
    }

    $archiveFormat = $null
    $archivePeriod = $null
    $archiveNamePrefix = $null
    $existingArchive = $null
    $resolvedArchiveConflict = $ArchiveConflict

    if (-not $SkipArchive -and [bool]$config.Archive.Enabled) {
        $archiveFormat = Get-ArchiveFormat -Config $config
        $archivePeriod = Get-ArchivePeriodInfo -Config $config -Date $RunStarted
        $archiveNamePrefix = [string]$archivePeriod.Prefix
        $existingArchive = Get-ExistingArchiveForPeriod -ArchivesRoot $archivesRoot -ArchiveFormat $archiveFormat -ArchiveNamePrefix $archiveNamePrefix

        if ([bool]$config.Archive.CreateOncePerDay -and $existingArchive) {
            if ($ArchiveConflict -eq 'Prompt') {
                $resolvedArchiveConflict = Read-ArchiveConflictChoice -ExistingPath $existingArchive.FullName
            }

            if ($resolvedArchiveConflict -eq 'Skip') {
                Write-BackupLog "Archive for this $($archivePeriod.Label) already exists at '$($existingArchive.FullName)'; archive creation will be skipped after mirroring."
            }
            else {
                Write-BackupLog "Archive for this $($archivePeriod.Label) already exists at '$($existingArchive.FullName)'; it will be overwritten after mirroring."
            }
        }
    }

    Set-BackupStatus "Backup is starting..."
    Start-BackupIndicator

    foreach ($source in $validSources) {
        $destination = Join-Path $currentRoot (Get-SafeName -Path $source)
        Write-BackupLog "Mirroring '$source' to '$destination'."
        Set-BackupStatus "Copying files from $source"
        Invoke-Robocopy -Source $source -Destination $destination -Config $config -LogPath $script:LogFile
    }

    if (-not $SkipArchive -and [bool]$config.Archive.Enabled) {
        New-Directory -Path $archivesRoot
        if ([bool]$config.Archive.CreateOncePerDay -and $existingArchive) {
            if ($resolvedArchiveConflict -eq 'Skip') {
                Write-BackupLog "Archive for this $($archivePeriod.Label) already exists at '$($existingArchive.FullName)'; skipping archive creation."
            }
            else {
                Write-BackupLog "Archive for this $($archivePeriod.Label) already exists at '$($existingArchive.FullName)'; overwriting it."
                Remove-Item -LiteralPath $existingArchive.FullName -Recurse -Force
                $existingArchive = $null
            }
        }

        if (-not $existingArchive) {
            $archiveStamp = '{0}_{1}' -f $archiveNamePrefix, $RunStarted.ToString('HHmmss')
            if ($archiveFormat -eq 'zip') {
                $zipPath = Join-Path $archivesRoot ('{0}.zip' -f $archiveStamp)
                Write-BackupLog "Creating full ZIP archive '$zipPath'."
                Set-BackupStatus "Creating archive $([System.IO.Path]::GetFileName($zipPath))"
                New-ZipArchive -SourceDirectory $currentRoot -ZipPath $zipPath
            }
            else {
                $archiveRoot = Join-Path $archivesRoot $archiveStamp
                New-Directory -Path $archiveRoot
                Write-BackupLog "Creating full archive folder '$archiveRoot'."
                Set-BackupStatus "Creating archive folder $archiveStamp"
                Invoke-Robocopy -Source $currentRoot -Destination $archiveRoot -Config $config -LogPath $script:LogFile
            }
            Remove-OldArchives -ArchivesRoot $archivesRoot -RetentionCount ([int]$config.Archive.RetentionCount) -ArchiveFormat $archiveFormat
        }
    }

    Remove-OldLogs -LogsRoot $targetLogRoot -RetentionDays ([int]$config.Logs.RetentionDays)
    Set-BackupStatus "Backup is finishing..."
    Write-BackupLog "Backup finished successfully."
    Clear-BackupStatus
    exit 0
}
catch {
    Write-BackupLog $_.Exception.Message 'ERROR'
    Clear-BackupStatus
    exit 1
}
