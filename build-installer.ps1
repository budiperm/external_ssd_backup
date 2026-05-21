[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$IssPath = Join-Path $ScriptDir 'ExternalSsdBackup.iss'
$IconScript = Join-Path $ScriptDir 'create-icons.ps1'

if (-not (Test-Path -LiteralPath $IssPath)) {
    throw "Cannot find installer script: $IssPath"
}

if (Test-Path -LiteralPath $IconScript) {
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $IconScript
}

$iscc = Get-Command ISCC.exe -ErrorAction SilentlyContinue
if (-not $iscc) {
    $candidatePaths = @(
        "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
        "$env:ProgramFiles\Inno Setup 6\ISCC.exe"
    )

    foreach ($candidate in $candidatePaths) {
        if ($candidate -and (Test-Path -LiteralPath $candidate)) {
            $iscc = Get-Item -LiteralPath $candidate
            break
        }
    }
}

if (-not $iscc) {
    throw "Inno Setup Compiler was not found. Install Inno Setup 6, then run this script again."
}

& $iscc.FullName $IssPath
if ($LASTEXITCODE -ne 0) {
    throw "Inno Setup Compiler failed with exit code $LASTEXITCODE."
}

Write-Host ""
Write-Host "Installer built:"
Write-Host "  $(Join-Path $ScriptDir 'dist\ExternalSsdBackupSetup.exe')"
