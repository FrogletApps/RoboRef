<#
.SYNOPSIS
  Builds the RoboRef Flutter app with automatic date-based version (YYYY.M.D) and Git commit count build number.
.PARAMETER Target
  The Flutter build target (e.g. apk, appbundle, web, windows, ipa). Default: apk.
.EXAMPLE
  .\scripts\build.ps1 apk
  .\scripts\build.ps1 appbundle
  .\scripts\build.ps1 web
#>
param (
    [string]$Target = "apk",
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$ExtraArgs
)

$ErrorActionPreference = "Stop"

# Get current date formatted as YYYY.M.D (e.g., 2026.8.23)
$today = Get-Date
$versionName = "$($today.Year).$($today.Month).$($today.Day)"

# Get commit count from git
try {
    $buildNumber = (git rev-list --count HEAD).Trim()
} catch {
    $buildNumber = "1"
}

Write-Host "========================================" -ForegroundColor Cyan
Write-Host " Building RoboRef ($Target)" -ForegroundColor Cyan
Write-Host " Version Name: $versionName" -ForegroundColor Yellow
Write-Host " Build Number: $buildNumber" -ForegroundColor Yellow
Write-Host " Full Version: $versionName+$buildNumber" -ForegroundColor Yellow
Write-Host "========================================" -ForegroundColor Cyan

Write-Host "`n>>> Staging unreleased changelog fragments..." -ForegroundColor Cyan
if (Get-Command node -ErrorAction SilentlyContinue) {
    $isLiveBuild = $false
    if ($ExtraArgs) {
        foreach ($arg in $ExtraArgs) {
            if ($arg -match "APP_ENV=live") {
                $isLiveBuild = $true
                break
            }
        }
    }
    if ($isLiveBuild) {
        node "$PSScriptRoot\changelog.mjs" stage --clear
    } else {
        node "$PSScriptRoot\changelog.mjs" stage
    }
    if ($LASTEXITCODE -ne 0) { throw "Failed to stage unreleased changelog fragments" }
} else {
    Write-Host "    (node not found; skipping unreleased changelog staging)" -ForegroundColor DarkGray
}

Write-Host "`n>>> Building Flutter Client ($Target)..." -ForegroundColor Cyan
$appDir = Join-Path $PSScriptRoot "..\app"
Push-Location $appDir
try {
    if (-not $env:GRADLE_OPTS -or $env:GRADLE_OPTS -notmatch "--enable-native-access") {
        $env:GRADLE_OPTS = "$($env:GRADLE_OPTS) --enable-native-access=ALL-UNNAMED".Trim()
    }
    $flutterArgs = @("build", $Target, "--build-name=$versionName", "--build-number=$buildNumber")
    if ($Target -eq "web") {
        $hasContentHashFlag = $false
        if ($ExtraArgs) {
            foreach ($arg in $ExtraArgs) {
                if ($arg -eq "--web-content-hash" -or $arg -eq "--no-web-content-hash") {
                    $hasContentHashFlag = $true
                    break
                }
            }
        }
        if (-not $hasContentHashFlag) {
            $flutterArgs += "--web-content-hash"
        }
    }
    if ($ExtraArgs) {
        $flutterArgs += $ExtraArgs
    }
    flutter @flutterArgs
    if ($LASTEXITCODE -ne 0) { throw "Flutter build failed for target '$Target'" }
    Write-Host ">>> Flutter client ($Target) build completed successfully." -ForegroundColor Green
} finally {
    Pop-Location
}
