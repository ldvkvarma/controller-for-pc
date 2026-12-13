<#
.SYNOPSIS
Runs static analysis + unit/widget tests and builds the Android release APK.

.EXAMPLE
cd D:\projects\pc_remote_controller\mobile_app
.\build_release_apk.ps1
.\build_release_apk.ps1 -SplitPerAbi
#>
param(
    [switch]$SplitPerAbi
)

$ErrorActionPreference = "Stop"

$AppRoot = (Resolve-Path $PSScriptRoot).Path
Push-Location $AppRoot
try {
    Write-Host "1/3 Running flutter analyze..." -ForegroundColor Cyan
    flutter analyze
    if ($LASTEXITCODE -ne 0) {
        throw "flutter analyze failed."
    }

    Write-Host "2/3 Running flutter test..." -ForegroundColor Cyan
    flutter test
    if ($LASTEXITCODE -ne 0) {
        throw "flutter test failed."
    }

    Write-Host "3/3 Building Android release APK..." -ForegroundColor Cyan
    if ($SplitPerAbi) {
        flutter build apk --release --split-per-abi
    }
    else {
        flutter build apk --release
    }
    if ($LASTEXITCODE -ne 0) {
        throw "flutter build apk failed."
    }

    $OutDir = Join-Path $AppRoot "build\app\outputs\flutter-apk"
    Write-Host "`nAPK output folder: $OutDir" -ForegroundColor Green
    Get-ChildItem $OutDir -Filter "*.apk" | ForEach-Object {
        $sizeMb = [Math]::Round($_.Length / 1MB, 2)
        Write-Host (" - {0} ({1} MB)" -f $_.Name, $sizeMb)
    }
}
finally {
    Pop-Location
}
