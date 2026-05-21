$ErrorActionPreference = 'Stop'

Get-Volume |
    Where-Object { $_.DriveLetter } |
    Sort-Object DriveLetter |
    Select-Object DriveLetter, FileSystemLabel, FileSystem, DriveType, HealthStatus, SizeRemaining, Size |
    Format-Table -AutoSize
