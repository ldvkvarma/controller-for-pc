<#
.SYNOPSIS
Builds a standalone Windows executable bundle (PCRemoteServer.exe) via PyInstaller.

.EXAMPLE
cd D:\projects\pc_remote_controller\windows_server
.\packaging\build_windows_exe.ps1
#>
$ErrorActionPreference = "Stop"

$ServerRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$PythonExe = Join-Path $ServerRoot ".venv\Scripts\python.exe"
$PipExe = Join-Path $ServerRoot ".venv\Scripts\pip.exe"

if (-not (Test-Path $PythonExe)) {
    throw "Virtual environment not found at $PythonExe. Create .venv first."
}

Write-Host "1/4 Running Windows server test suite..." -ForegroundColor Cyan
& $PythonExe -m unittest discover -s (Join-Path $ServerRoot "tests") -v
if ($LASTEXITCODE -ne 0) {
    throw "Server unit tests failed. Aborting build."
}

Write-Host "2/4 Checking PyInstaller in .venv..." -ForegroundColor Cyan
& $PythonExe -c "import importlib.util, sys; sys.exit(0 if importlib.util.find_spec('PyInstaller') else 1)"
if ($LASTEXITCODE -ne 0) {
    & $PipExe install "pyinstaller>=6.0.0,<7.0.0"
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to install PyInstaller."
    }
}

$IcoPath = Join-Path $PSScriptRoot "app_logo.ico"

Write-Host "3/4 Building PCRemoteServer.exe..." -ForegroundColor Cyan
Push-Location $ServerRoot
try {
    & $PythonExe -m PyInstaller `
        --noconfirm `
        --clean `
        --onedir `
        --console `
        --name PCRemoteServer `
        --icon $IcoPath `
        --paths $ServerRoot `
        --collect-all vgamepad `
        --hidden-import websockets `
        --hidden-import pyautogui `
        --hidden-import PIL.Image `
        --hidden-import psutil `
        --hidden-import cryptography `
        (Join-Path $ServerRoot "main.py")
    if ($LASTEXITCODE -ne 0) {
        throw "PyInstaller build failed."
    }
}
finally {
    Pop-Location
}

Write-Host "4/4 Copying helper files into dist\PCRemoteServer..." -ForegroundColor Cyan
$OutDir = Join-Path $ServerRoot "dist\PCRemoteServer"
Copy-Item (Join-Path $ServerRoot ".env.example") (Join-Path $OutDir ".env.example") -Force
Copy-Item (Join-Path $ServerRoot "utils\setup_firewall.ps1") (Join-Path $OutDir "setup_firewall.ps1") -Force

Write-Host "`nBuild complete: $OutDir\PCRemoteServer.exe" -ForegroundColor Green
