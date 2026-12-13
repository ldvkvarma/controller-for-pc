<#
.SYNOPSIS
Installs the built PCRemoteServer bundle for the current Windows user (no Admin required)
and creates Start Menu (and optional Desktop / Startup) shortcuts.

.EXAMPLE
.\packaging\install_local_user.ps1
.\packaging\install_local_user.ps1 -DesktopShortcut -AutoStart
#>
param(
    [switch]$DesktopShortcut,
    [switch]$AutoStart
)

$ErrorActionPreference = "Stop"

$ServerRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$DistDir = Join-Path $ServerRoot "dist\PCRemoteServer"
if (-not (Test-Path (Join-Path $DistDir "PCRemoteServer.exe"))) {
    throw "PCRemoteServer.exe not found at $DistDir. Run .\packaging\build_windows_exe.ps1 first."
}

$InstallDir = Join-Path $env:LOCALAPPDATA "Programs\PCRemoteController"
if (Test-Path $InstallDir) {
    Remove-Item $InstallDir -Recurse -Force
}
New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
Copy-Item (Join-Path $DistDir "*") $InstallDir -Recurse -Force

$TargetExe = Join-Path $InstallDir "PCRemoteServer.exe"
$WshShell = New-Object -ComObject WScript.Shell

function New-AppShortcut {
    param([string]$ShortcutPath)
    $sc = $WshShell.CreateShortcut($ShortcutPath)
    $sc.TargetPath = $TargetExe
    $sc.WorkingDirectory = $InstallDir
    $sc.IconLocation = $TargetExe
    $sc.Description = "Controller Windows Server"
    $sc.Save()
}

$StartMenuDir = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs"
New-AppShortcut (Join-Path $StartMenuDir "Controller Server.lnk")
Write-Host "Created Start Menu shortcut." -ForegroundColor Green

if ($DesktopShortcut) {
    $DesktopDir = [Environment]::GetFolderPath("Desktop")
    New-AppShortcut (Join-Path $DesktopDir "Controller Server.lnk")
    Write-Host "Created Desktop shortcut." -ForegroundColor Green
}

if ($AutoStart) {
    $StartupDir = [Environment]::GetFolderPath("Startup")
    New-AppShortcut (Join-Path $StartupDir "Controller Server.lnk")
    Write-Host "Enabled auto-start on Windows sign-in." -ForegroundColor Green
}

Write-Host "`nInstalled to: $InstallDir" -ForegroundColor Cyan
Write-Host "Run '.\utils\setup_firewall.ps1 -Apply' in an Admin PowerShell if not yet configured." -ForegroundColor Yellow
