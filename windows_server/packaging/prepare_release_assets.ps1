<#
.SYNOPSIS
Collects distributable release assets (Controller.apk + ControllerServer-Windows.zip)
into ./release_assets/ for uploading to GitHub Releases.
#>
$ErrorActionPreference = "Stop"

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$OutDir = Join-Path $RepoRoot "release_assets"
New-Item -ItemType Directory -Path $OutDir -Force | Out-Null

$DistDir = Join-Path $RepoRoot "windows_server\dist\PCRemoteServer"
if (-not (Test-Path (Join-Path $DistDir "PCRemoteServer.exe"))) {
    throw "PCRemoteServer.exe not found. Run .\windows_server\packaging\build_windows_exe.ps1 first."
}

$WinZip = Join-Path $OutDir "ControllerServer-Windows.zip"
if (Test-Path $WinZip) { Remove-Item $WinZip -Force }
Compress-Archive -Path (Join-Path $DistDir "*") -DestinationPath $WinZip -CompressionLevel Optimal
Write-Host "Created: $WinZip" -ForegroundColor Green

$SetupExe = Join-Path $RepoRoot "windows_server\dist\installer\PCRemoteControllerSetup.exe"
if (Test-Path $SetupExe) {
    Copy-Item $SetupExe (Join-Path $OutDir "ControllerServerSetup.exe") -Force
    Write-Host "Copied:  $OutDir\ControllerServerSetup.exe" -ForegroundColor Green
}

$ApkPath = Join-Path $RepoRoot "mobile_app\build\app\outputs\flutter-apk\app-release.apk"
if (Test-Path $ApkPath) {
    Copy-Item $ApkPath (Join-Path $OutDir "Controller.apk") -Force
    Write-Host "Copied:  $OutDir\Controller.apk" -ForegroundColor Green
} else {
    Write-Warning "APK not found at $ApkPath. Run .\mobile_app\build_release_apk.ps1 first."
}

Write-Host "`nUpload the files inside '$OutDir' to a GitHub Release." -ForegroundColor Cyan
