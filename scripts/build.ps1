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

$isIosTarget = $Target -ieq "ipa" -or $Target -ieq "ios"
if (-not $isIosTarget) {
    Write-Host "`n>>> Updating changelog..." -ForegroundColor Cyan
    $unreleasedAssetPath = Join-Path $PSScriptRoot "..\app\assets\generated\unreleasedChangeLog.md"
    $changelogPath = Join-Path $PSScriptRoot "..\app\assets\changeLog.md"
    $fullVersion = "$versionName+$buildNumber"
    if (Get-Command node -ErrorAction SilentlyContinue) {
        if ($ExtraArgs) {
            node "$PSScriptRoot\changelog.mjs" stage --target $Target --version $fullVersion "--" @ExtraArgs
        } else {
            node "$PSScriptRoot\changelog.mjs" stage --target $Target --version $fullVersion
        }
        if ($LASTEXITCODE -ne 0) { throw "Failed to update changelog" }
    } else {
        Write-Host "    (node not found; clearing any stale unreleased changelog preview)" -ForegroundColor DarkGray
        if (Test-Path $unreleasedAssetPath) {
            Remove-Item -Path $unreleasedAssetPath -Force
        }
        $isStampTarget = $Target -ieq "web" -or $Target -ieq "appbundle" -or $Target -ieq "aab"
        if ($isStampTarget -and (Test-Path $changelogPath)) {
            $hasNonProdArg = $false
            if ($ExtraArgs) {
                $appEnv = $null
                $buildMode = "release"
                for ($i = 0; $i -lt $ExtraArgs.Count; $i++) {
                    $arg = $ExtraArgs[$i]
                    if ($arg -like "--dart-define=APP_ENV=*") {
                        $appEnv = $arg.Substring("--dart-define=APP_ENV=".Length).Trim().ToLower()
                    } elseif ($arg -eq "--dart-define" -and ($i + 1) -lt $ExtraArgs.Count) {
                        $next = $ExtraArgs[$i + 1]
                        if ($next -like "APP_ENV=*") {
                            $appEnv = $next.Substring("APP_ENV=".Length).Trim().ToLower()
                        }
                        $i++
                    } elseif ($arg -eq "--debug" -or $arg -eq "--profile" -or $arg -eq "--release") {
                        $buildMode = $arg.Substring(2)
                    }
                }
                if ($appEnv -in @("local", "dev", "development", "test", "staging")) {
                    $hasNonProdArg = $true
                } elseif ($appEnv -notin @("live", "prod", "production") -and $buildMode -in @("debug", "profile")) {
                    $hasNonProdArg = $true
                }
            }
            if (-not $hasNonProdArg) {
                $changelogContent = Get-Content -Path $changelogPath -Raw
                if ($changelogContent -match "(?mi)^##\s+Unreleased\s*$") {
                    throw "Node.js is required to replace the '## Unreleased' header in app/assets/changeLog.md with '$fullVersion' for $Target builds."
                }
            }
        }
    }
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
