# Builds the Windows x64 installer:  PyInstaller (app folder)  ->  NSIS (setup .exe)
# Usage (from anywhere):  powershell -ExecutionPolicy Bypass -File installer\build_installer.ps1 [-Version 1.0.0] [-Makensis path\to\makensis.exe]
param(
    [string]$Version = "1.0.0",
    [string]$Makensis = ""
)
$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent $here
$python = Join-Path $root ".qtcreator\Python_3_13_6venv\Scripts\python.exe"
if (-not (Test-Path $python)) { $python = "python" }

Write-Host "==> PyInstaller" -ForegroundColor Cyan
& $python -m PyInstaller --noconfirm --clean `
    --distpath (Join-Path $here "dist") --workpath (Join-Path $here "build") `
    (Join-Path $here "InventoryApp.spec")
if ($LASTEXITCODE -ne 0) { throw "PyInstaller failed" }

if (-not $Makensis) {
    $cmd = Get-Command makensis.exe -ErrorAction SilentlyContinue
    if ($cmd) { $Makensis = $cmd.Source }
    elseif (Test-Path "${env:ProgramFiles(x86)}\NSIS\makensis.exe") { $Makensis = "${env:ProgramFiles(x86)}\NSIS\makensis.exe" }
    else { throw "makensis.exe not found. Install NSIS (https://nsis.sourceforge.io) or pass -Makensis." }
}

Write-Host "==> NSIS" -ForegroundColor Cyan
Push-Location $here
try {
    & $Makensis "/DAPP_VERSION=$Version" "/DOUT_FILE=InventoryApp-Setup-$Version-x64.exe" "InventoryApp.nsi"
    if ($LASTEXITCODE -ne 0) { throw "makensis failed" }
} finally { Pop-Location }
Write-Host ("Done: " + (Join-Path $here "InventoryApp-Setup-$Version-x64.exe")) -ForegroundColor Green
