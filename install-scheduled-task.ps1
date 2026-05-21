[CmdletBinding()]
param(
    [string]$TaskName = 'External SSD Daily Backup',
    [string]$At,
    [switch]$NonInteractive
)

$ErrorActionPreference = 'Stop'
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$BackupScript = Join-Path $ScriptDir 'backup.ps1'
$ConfigPath = Join-Path $ScriptDir 'config.json'

if (-not (Test-Path -LiteralPath $BackupScript)) {
    throw "Cannot find backup.ps1 at $BackupScript"
}

function Read-TimeValue {
    param([string]$DefaultValue = '20:00')

    while ($true) {
        $inputValue = Read-Host "Daily backup time in 24-hour format [$DefaultValue]"
        if ([string]::IsNullOrWhiteSpace($inputValue)) {
            $inputValue = $DefaultValue
        }

        $parsed = [datetime]::MinValue
        if ([datetime]::TryParseExact($inputValue, 'HH:mm', $null, [System.Globalization.DateTimeStyles]::None, [ref]$parsed)) {
            return $inputValue
        }

        Write-Host "Please enter a time like 08:30 or 20:00."
    }
}

function Read-YesNo {
    param(
        [Parameter(Mandatory)][string]$Prompt,
        [bool]$DefaultYes = $true
    )

    $suffix = if ($DefaultYes) { '[y]' } else { '[n]' }
    while ($true) {
        $inputValue = Read-Host "$Prompt (y/n) $suffix"
        if ([string]::IsNullOrWhiteSpace($inputValue)) {
            return $DefaultYes
        }
        if ($inputValue -match '^(y|yes)$') {
            return $true
        }
        if ($inputValue -match '^(n|no)$') {
            return $false
        }
        Write-Host "Please answer y or n."
    }
}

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

function Read-DayOfWeek {
    $days = @('Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday')
    Write-Host ""
    Write-Host "Weekly backup day"
    for ($i = 0; $i -lt $days.Count; $i++) {
        Write-Host ("{0}. {1}" -f ($i + 1), $days[$i])
    }
    $choice = Read-ChoiceNumber -Prompt 'Choose day number' -Min 1 -Max $days.Count
    return $days[$choice - 1]
}

function Update-ArchiveScheduleConfig {
    param(
        [Parameter(Mandatory)][string]$Period,
        [int]$IntervalDays = 1,
        [string]$WeeklyDay = 'Monday',
        [int]$MonthlyDay = 1
    )

    if (-not (Test-Path -LiteralPath $ConfigPath)) {
        return
    }

    $config = Get-Content -LiteralPath $ConfigPath -Raw | ConvertFrom-Json
    if (-not $config.Archive) {
        $config | Add-Member -MemberType NoteProperty -Name Archive -Value ([pscustomobject]@{}) -Force
    }

    $config.Archive | Add-Member -MemberType NoteProperty -Name Period -Value $Period -Force
    $config.Archive | Add-Member -MemberType NoteProperty -Name IntervalDays -Value $IntervalDays -Force
    $config.Archive | Add-Member -MemberType NoteProperty -Name AnchorDate -Value (Get-Date -Format 'yyyy-MM-dd') -Force
    $config.Archive | Add-Member -MemberType NoteProperty -Name WeeklyDay -Value $WeeklyDay -Force
    $config.Archive | Add-Member -MemberType NoteProperty -Name MonthlyDay -Value $MonthlyDay -Force

    $config | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $ConfigPath -Encoding UTF8
}

function Show-ExistingTask {
    param([string]$Name)

    $task = Get-ScheduledTask -TaskName $Name -ErrorAction SilentlyContinue
    if (-not $task) {
        return
    }

    Write-Host ""
    Write-Host "Existing scheduled task found:"
    Write-Host "  $Name"
    Get-ScheduledTaskInfo -TaskName $Name -ErrorAction SilentlyContinue |
        Select-Object LastRunTime, LastTaskResult, NextRunTime |
        Format-List
}

$scheduleMode = 'daily'
$intervalDays = 1
$weeklyDay = 'Monday'
$monthlyDay = 1

if (-not $At) {
    if ($NonInteractive) {
        $At = '20:00'
    }
    else {
        Write-Host "Backup Schedule Setup"
        Show-ExistingTask -Name $TaskName
        Write-Host ""
        $At = Read-TimeValue -DefaultValue '20:00'

        Write-Host ""
        Write-Host "Schedule interval"
        Write-Host "1. Daily"
        Write-Host "2. Every N days"
        Write-Host "3. Weekly"
        Write-Host "4. Monthly"
        $modeChoice = Read-ChoiceNumber -Prompt 'Choose schedule interval' -Min 1 -Max 4

        switch ($modeChoice) {
            1 {
                $scheduleMode = 'daily'
                $intervalDays = 1
            }
            2 {
                $scheduleMode = 'everyNDays'
                $intervalDays = Read-PositiveInt -Prompt 'Run every how many days?' -DefaultValue 2 -Min 2
            }
            3 {
                $scheduleMode = 'weekly'
                $weeklyDay = Read-DayOfWeek
            }
            4 {
                $scheduleMode = 'monthly'
                $monthlyDay = Read-PositiveInt -Prompt 'Day of month to run' -DefaultValue 1 -Min 1
                if ($monthlyDay -gt 31) {
                    $monthlyDay = 31
                }
            }
        }

        $install = Read-YesNo -Prompt "Install or update scheduled task '$TaskName' for $scheduleMode at $At?" -DefaultYes $true
        if (-not $install) {
            Write-Host "Cancelled. No scheduled task was changed."
            exit 0
        }
    }
}

$time = [datetime]::ParseExact($At, 'HH:mm', $null)
$action = New-ScheduledTaskAction `
    -Execute 'powershell.exe' `
    -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$BackupScript`" -EnforceSchedule -ArchiveConflict Skip"

switch ($scheduleMode) {
    'daily' {
        $trigger = New-ScheduledTaskTrigger -Daily -At $time
    }
    'everyNDays' {
        $trigger = New-ScheduledTaskTrigger -Daily -DaysInterval $intervalDays -At $time
    }
    'weekly' {
        $trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek $weeklyDay -At $time
    }
    'monthly' {
        $trigger = New-ScheduledTaskTrigger -Daily -At $time
    }
}

$settings = New-ScheduledTaskSettingsSet `
    -AllowStartIfOnBatteries `
    -DontStopIfGoingOnBatteries `
    -StartWhenAvailable `
    -MultipleInstances IgnoreNew

Register-ScheduledTask `
    -TaskName $TaskName `
    -Action $action `
    -Trigger $trigger `
    -Settings $settings `
    -Description 'Runs the external SSD backup script on the configured interval.' `
    -Force | Out-Null

Update-ArchiveScheduleConfig -Period $scheduleMode -IntervalDays $intervalDays -WeeklyDay $weeklyDay -MonthlyDay $monthlyDay

Write-Host "Installed scheduled task '$TaskName' for $scheduleMode at $At."
Write-Host "Updated archive period in config.json to '$scheduleMode'."
if ($scheduleMode -eq 'monthly') {
    Write-Host "Monthly schedules use a daily Windows trigger with an app-side monthly guard."
}
