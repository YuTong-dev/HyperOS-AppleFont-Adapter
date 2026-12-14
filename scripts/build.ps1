<#
.SYNOPSIS
    Build HyperOS-AppleFont-Adapter flashable ZIP on Windows.
.EXAMPLE
    .\scripts\build.ps1
    .\scripts\build.ps1 -SFFonts "F:\Downloads\SFFonts.zip"
    .\scripts\build.ps1 -FontsDir "C:\AppleFonts"
#>
param(
    [string]$SFFonts = "",
    [string]$FontsDir = "",
    [string]$Output = ""
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$BuildPy = Join-Path $ScriptDir "build.py"

$PyCmd = Get-Command python -ErrorAction SilentlyContinue
if (-not $PyCmd) {
    $PyCmd = Get-Command python3 -ErrorAction SilentlyContinue
}
if (-not $PyCmd) {
    Write-Error "Python 3 is required to run scripts\build.py. Install Python 3 from https://www.python.org/ or Microsoft Store."
    exit 1
}

$ArgsList = @($BuildPy)
if ($SFFonts)  { $ArgsList += @("--sffonts", $SFFonts) }
if ($FontsDir) { $ArgsList += @("--fonts-dir", $FontsDir) }
if ($Output)   { $ArgsList += @("--output", $Output) }

& $PyCmd.Source @ArgsList
exit $LASTEXITCODE
