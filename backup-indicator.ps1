[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$StatusPath
)

$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$form = New-Object System.Windows.Forms.Form
$form.Text = 'External SSD Backup Running'
$form.Width = 420
$form.Height = 170
$form.StartPosition = 'CenterScreen'
$form.TopMost = $true
$form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
$form.MaximizeBox = $false
$form.MinimizeBox = $true

$title = New-Object System.Windows.Forms.Label
$title.Text = 'Backup is running'
$title.Font = New-Object System.Drawing.Font('Segoe UI', 14, [System.Drawing.FontStyle]::Bold)
$title.Left = 20
$title.Top = 18
$title.Width = 360
$title.Height = 30

$message = New-Object System.Windows.Forms.Label
$message.Text = 'Do not turn off the computer or unplug the external SSD.'
$message.Font = New-Object System.Drawing.Font('Segoe UI', 10)
$message.Left = 20
$message.Top = 56
$message.Width = 360
$message.Height = 24

$detail = New-Object System.Windows.Forms.Label
$detail.Text = 'Starting...'
$detail.Font = New-Object System.Drawing.Font('Segoe UI', 9)
$detail.Left = 20
$detail.Top = 88
$detail.Width = 360
$detail.Height = 24

$progress = New-Object System.Windows.Forms.ProgressBar
$progress.Left = 20
$progress.Top = 116
$progress.Width = 360
$progress.Height = 16
$progress.Style = [System.Windows.Forms.ProgressBarStyle]::Marquee
$progress.MarqueeAnimationSpeed = 35

$form.Controls.Add($title)
$form.Controls.Add($message)
$form.Controls.Add($detail)
$form.Controls.Add($progress)

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 2000
$timer.Add_Tick({
    if (-not (Test-Path -LiteralPath $StatusPath)) {
        $form.Close()
        return
    }

    try {
        $status = Get-Content -LiteralPath $StatusPath -Raw | ConvertFrom-Json
        if ($status.Message) {
            $detail.Text = [string]$status.Message
        }
    }
    catch {
        $detail.Text = 'Backup is still running...'
    }
})

$form.Add_Shown({
    $timer.Start()
})

$form.Add_FormClosed({
    $timer.Stop()
    $timer.Dispose()
})

[void]$form.ShowDialog()
