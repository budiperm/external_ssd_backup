[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ConfigPath = Join-Path $ScriptDir 'config.json'

function Read-ChoiceNumber {
    param(
        [Parameter(Mandatory)][string]$Prompt,
        [Parameter(Mandatory)][int]$Min,
        [Parameter(Mandatory)][int]$Max
    )

    while ($true) {
        $inputValue = Read-Host $Prompt
        $number = 0
        if ([int]::TryParse($inputValue, [ref]$number) -and $number -ge $Min -and $number -le $Max) {
            return $number
        }
        Write-Host "Please enter a number from $Min to $Max."
    }
}

function Select-FolderDialog {
    param([string]$Description = 'Choose a folder to back up')

    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
        $dialog.Description = $Description
        $dialog.ShowNewFolderButton = $false
        $result = $dialog.ShowDialog()
        if ($result -eq [System.Windows.Forms.DialogResult]::OK) {
            return $dialog.SelectedPath
        }
    }
    catch {
        Write-Host "Folder picker is not available in this PowerShell session."
    }

    return $null
}

function Select-SourcePaths {
    $sources = New-Object System.Collections.Generic.List[string]

    Write-Host ""
    Write-Host "Source folders"
    Write-Host "1. Choose folders using a browse dialog"
    Write-Host "2. Type folder or drive paths manually"
    $mode = Read-ChoiceNumber -Prompt 'Choose source selection mode' -Min 1 -Max 2

    if ($mode -eq 1) {
        while ($true) {
            $folder = Select-FolderDialog -Description 'Choose a source folder or drive to back up'
            if (-not [string]::IsNullOrWhiteSpace($folder)) {
                $sources.Add($folder) | Out-Null
                Write-Host "Added: $folder"
            }

            $again = Read-Host 'Add another source folder? (y/n)'
            if ($again -notmatch '^(y|yes)$') {
                break
            }
        }
    }
    else {
        Write-Host "Enter one source path per line. Examples: C:\Users\you\Documents or D:\"
        Write-Host "Press Enter on a blank line when done."
        while ($true) {
            $path = Read-Host 'Source path'
            if ([string]::IsNullOrWhiteSpace($path)) {
                break
            }
            $sources.Add($path.Trim('"')) | Out-Null
        }
    }

    $validSources = @()
    foreach ($source in $sources) {
        if (Test-Path -LiteralPath $source) {
            $validSources += (Resolve-Path -LiteralPath $source).Path
        }
        else {
            Write-Host "Skipping missing path: $source"
        }
    }

    if ($validSources.Count -eq 0) {
        throw "No valid source paths were selected."
    }

    return $validSources
}

function Select-TargetDrive {
    $volumes = @(Get-Volume |
        Where-Object { $_.DriveLetter -and $_.DriveType -ne 'CD-ROM' } |
        Sort-Object DriveLetter)

    if ($volumes.Count -eq 0) {
        throw "No mounted drives were found. Connect and unlock your external SSD, then run setup again."
    }

    Write-Host ""
    Write-Host "Target drive"
    Write-Host "Choose the external SSD to store backups:"
    for ($i = 0; $i -lt $volumes.Count; $i++) {
        $volume = $volumes[$i]
        $sizeGb = if ($volume.Size) { [math]::Round($volume.Size / 1GB, 1) } else { 0 }
        $freeGb = if ($volume.SizeRemaining) { [math]::Round($volume.SizeRemaining / 1GB, 1) } else { 0 }
        $label = if ($volume.FileSystemLabel) { $volume.FileSystemLabel } else { '(no label)' }
        Write-Host ("{0}. {1}:  {2}  {3}  Free: {4} GB / {5} GB" -f ($i + 1), $volume.DriveLetter, $label, $volume.FileSystem, $freeGb, $sizeGb)
    }

    $choice = Read-ChoiceNumber -Prompt 'Target drive number' -Min 1 -Max $volumes.Count
    return $volumes[$choice - 1]
}

function Read-PositiveInt {
    param(
        [Parameter(Mandatory)][string]$Prompt,
        [Parameter(Mandatory)][int]$DefaultValue,
        [Parameter(Mandatory)][int]$Min
    )

    while ($true) {
        $inputValue = Read-Host "$Prompt [$DefaultValue]"
        if ([string]::IsNullOrWhiteSpace($inputValue)) {
            return $DefaultValue
        }

        $number = 0
        if ([int]::TryParse($inputValue, [ref]$number) -and $number -ge $Min) {
            return $number
        }
        Write-Host "Please enter a number greater than or equal to $Min."
    }
}

Write-Host "External SSD Backup Setup"
Write-Host "This will create/update config.json."

$sources = Select-SourcePaths
$target = Select-TargetDrive
$backupRoot = Read-Host 'Backup root folder on target drive [Backups]'
if ([string]::IsNullOrWhiteSpace($backupRoot)) {
    $backupRoot = 'Backups'
}

$retentionCount = Read-PositiveInt -Prompt 'Number of archive files/folders to keep' -DefaultValue 3 -Min 1
$threads = Read-PositiveInt -Prompt 'Robocopy thread count' -DefaultValue 16 -Min 1
$archiveFormatChoice = Read-Host 'Archive format: zip file or folder copy? (zip/folder) [zip]'
if ([string]::IsNullOrWhiteSpace($archiveFormatChoice)) {
    $archiveFormatChoice = 'zip'
}
$archiveFormat = if ($archiveFormatChoice -match '^(folder|directory|dir)$') { 'folder' } else { 'zip' }

$useLabel = $false
if (-not [string]::IsNullOrWhiteSpace($target.FileSystemLabel)) {
    $labelChoice = Read-Host "Use volume label '$($target.FileSystemLabel)' instead of fixed drive letter $($target.DriveLetter):? Recommended if the label is unique. (y/n) [y]"
    $useLabel = [string]::IsNullOrWhiteSpace($labelChoice) -or $labelChoice -match '^(y|yes)$'
}

$config = [ordered]@{
    IsConfigured = $true
    SourcePaths = @($sources)
    Target = [ordered]@{
        DriveLetter = if ($useLabel) { '' } else { [string]$target.DriveLetter }
        VolumeLabel = if ($useLabel) { [string]$target.FileSystemLabel } else { '' }
        BackupRoot = $backupRoot
    }
    Mirror = [ordered]@{
        FolderName = 'Current'
        Threads = $threads
        Retries = 2
        WaitSeconds = 5
        ExcludeDirectories = @('$RECYCLE.BIN', 'System Volume Information')
        ExcludeFiles = @()
    }
    Archive = [ordered]@{
        Enabled = $true
        FolderName = 'Archives'
        Format = $archiveFormat
        Period = 'daily'
        IntervalDays = 1
        AnchorDate = (Get-Date -Format 'yyyy-MM-dd')
        WeeklyDay = 'Monday'
        MonthlyDay = 1
        RetentionCount = $retentionCount
        CreateOncePerDay = $true
    }
    Logs = [ordered]@{
        FolderName = 'Logs'
        RetentionDays = 30
    }
}

$config | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $ConfigPath -Encoding UTF8

Write-Host ""
Write-Host "Saved config:"
Write-Host "  $ConfigPath"
Write-Host ""
Write-Host "Selected sources:"
$sources | ForEach-Object { Write-Host "  $_" }
Write-Host ""
if ($useLabel) {
    Write-Host "Selected target: volume label '$($target.FileSystemLabel)'"
}
else {
    Write-Host "Selected target: drive $($target.DriveLetter):"
}
Write-Host ""
Write-Host "Next: double-click run-backup.cmd, or install the scheduled tasks from README.md."
