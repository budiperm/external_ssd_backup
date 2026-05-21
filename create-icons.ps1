[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$IconDir = Join-Path $ScriptDir 'icons'

if (-not (Test-Path -LiteralPath $IconDir)) {
    New-Item -ItemType Directory -Path $IconDir -Force | Out-Null
}

Add-Type -AssemblyName System.Drawing

function Convert-PngToIco {
    param(
        [Parameter(Mandatory)][System.Drawing.Bitmap]$Bitmap,
        [Parameter(Mandatory)][string]$Path
    )

    $memory = New-Object System.IO.MemoryStream
    $Bitmap.Save($memory, [System.Drawing.Imaging.ImageFormat]::Png)
    $pngBytes = $memory.ToArray()
    $memory.Dispose()

    $file = [System.IO.File]::Create($Path)
    $writer = New-Object System.IO.BinaryWriter($file)

    try {
        $writer.Write([UInt16]0)
        $writer.Write([UInt16]1)
        $writer.Write([UInt16]1)
        $writer.Write([Byte]0)
        $writer.Write([Byte]0)
        $writer.Write([Byte]0)
        $writer.Write([Byte]0)
        $writer.Write([UInt16]1)
        $writer.Write([UInt16]32)
        $writer.Write([UInt32]$pngBytes.Length)
        $writer.Write([UInt32]22)
        $writer.Write($pngBytes)
    }
    finally {
        $writer.Dispose()
        $file.Dispose()
    }
}

function New-BackupIcon {
    param([Parameter(Mandatory)][string]$Path)

    $bitmap = New-Object System.Drawing.Bitmap 256, 256
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $graphics.Clear([System.Drawing.Color]::Transparent)

    $bgBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 33, 111, 174))
    $folderBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 255, 193, 89))
    $folderDarkBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 226, 153, 55))
    $driveBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 39, 45, 56))
    $whitePen = New-Object System.Drawing.Pen ([System.Drawing.Color]::White), 16
    $whitePen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $whitePen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $whitePen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round

    $graphics.FillEllipse($bgBrush, 16, 16, 224, 224)
    $graphics.FillRectangle($folderDarkBrush, 54, 70, 62, 28)
    $graphics.FillRectangle($folderBrush, 44, 88, 150, 86)
    $graphics.FillRectangle($driveBrush, 72, 162, 128, 34)
    $graphics.FillEllipse((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 98, 211, 139))), 172, 173, 12, 12)

    $graphics.DrawArc($whitePen, 78, 94, 92, 74, 40, 250)
    $graphics.DrawLine($whitePen, 78, 128, 56, 128)
    $graphics.DrawLine($whitePen, 78, 128, 72, 102)

    Convert-PngToIco -Bitmap $bitmap -Path $Path

    $whitePen.Dispose()
    $bgBrush.Dispose()
    $folderBrush.Dispose()
    $folderDarkBrush.Dispose()
    $driveBrush.Dispose()
    $graphics.Dispose()
    $bitmap.Dispose()
}

function New-RunBackupIcon {
    param([Parameter(Mandatory)][string]$Path)

    $bitmap = New-Object System.Drawing.Bitmap 256, 256
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $graphics.Clear([System.Drawing.Color]::Transparent)

    $bgBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 37, 134, 86))
    $driveBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 35, 40, 50))
    $arrowBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::White)
    $accentBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 117, 226, 151))

    $graphics.FillEllipse($bgBrush, 16, 16, 224, 224)
    $graphics.FillRectangle($driveBrush, 54, 148, 148, 48)
    $graphics.FillEllipse($accentBrush, 174, 166, 14, 14)

    $points = @(
        (New-Object System.Drawing.Point 122, 58),
        (New-Object System.Drawing.Point 174, 112),
        (New-Object System.Drawing.Point 142, 112),
        (New-Object System.Drawing.Point 142, 150),
        (New-Object System.Drawing.Point 102, 150),
        (New-Object System.Drawing.Point 102, 112),
        (New-Object System.Drawing.Point 70, 112)
    )
    $graphics.FillPolygon($arrowBrush, $points)

    Convert-PngToIco -Bitmap $bitmap -Path $Path

    $bgBrush.Dispose()
    $driveBrush.Dispose()
    $arrowBrush.Dispose()
    $accentBrush.Dispose()
    $graphics.Dispose()
    $bitmap.Dispose()
}

New-BackupIcon -Path (Join-Path $IconDir 'app.ico')
New-RunBackupIcon -Path (Join-Path $IconDir 'run-backup.ico')

Write-Host "Created icons:"
Write-Host "  $(Join-Path $IconDir 'app.ico')"
Write-Host "  $(Join-Path $IconDir 'run-backup.ico')"
