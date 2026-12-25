[CmdletBinding()]
param()

# B5F-039 / B5F-042 follow-up (maintainer ruling 2026-11-11): a private home for this run, so no hook file is written
# into the real home and no other suite's review preflight sees a change (tests/support/private-test-home.ps1).
. (Join-Path $PSScriptRoot '../support/private-test-home.ps1')
$privateTestHome = Enter-SpecrewPrivateTestHome -Label 'psgallery-check.tests'
try {


Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Write-Pass { param([string]$Message) Write-Host "PASS: $Message" -ForegroundColor Green }
function Write-Fail { param([string]$Message) Write-Host "FAIL: $Message" -ForegroundColor Red }

function Invoke-TestScript {
    param(
        [Parameter(Mandatory = $true)][string]$ScriptPath,
        [Parameter(Mandatory = $true)][string[]]$ArgumentList
    )

    $output = @(& pwsh -NoProfile -ExecutionPolicy Bypass -File $ScriptPath @ArgumentList 2>&1)
    return @{
        Output = @($output | ForEach-Object { [string]$_ })
        ExitCode = $LASTEXITCODE
    }
}

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$initScript = Join-Path $repoRoot 'scripts\specrew-init.ps1'
$startScript = Join-Path $repoRoot 'scripts\specrew-start.ps1'
$updateScript = Join-Path $repoRoot 'scripts\specrew-update.ps1'
$manifest = Import-PowerShellDataFile -LiteralPath (Join-Path $repoRoot 'Specrew.psd1')
$currentVersion = [version][string]$manifest.ModuleVersion
$fakeLatestVersion = [version]::new($currentVersion.Major + 1, 0, 0).ToString()
$fakeUncachedVersion = [version]::new($currentVersion.Major + 1, 0, 1).ToString()

$scratchRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('psgallery-check-' + [guid]::NewGuid().ToString('N'))
try {

    $projectRoot = Join-Path $scratchRoot 'project'
    $null = New-Item -ItemType Directory -Path $projectRoot -Force
    $null = & git -C $projectRoot init --quiet 2>&1
    $null = & git -C $projectRoot config user.email 'test@specrew.local' 2>&1
    $null = & git -C $projectRoot config user.name 'Test User' 2>&1

    $env:SPECREW_PSGALLERY_LATEST_VERSION = $fakeLatestVersion
    $env:SPECREW_PSGALLERY_FORCE_FAILURE = $null
    $env:SPECREW_SKIP_UPDATE_CHECK = $null

    $initResult = Invoke-TestScript -ScriptPath $initScript -ArgumentList @('-ProjectPath', $projectRoot, '-Force', '-NoAgents')
    $initOutput = $initResult.Output -join [Environment]::NewLine
    if ($initResult.ExitCode -ne 0 -or $initOutput -notmatch ("WARN: Newer version available: {0}" -f [regex]::Escape($fakeLatestVersion)) -or $initOutput -notmatch 'Update-Module Specrew') {
        Write-Fail ("Init did not surface the PSGallery update warning:`n{0}" -f $initOutput)
        exit 1
    }
    Write-Pass 'specrew init surfaces the PSGallery update warning and seeds the shared cache'

    $cachePath = Join-Path $projectRoot '.specrew\version-check-cache.json'
    if (-not (Test-Path -LiteralPath $cachePath -PathType Leaf)) {
        Write-Fail 'PSGallery cache file was not created.'
        exit 1
    }

    $env:SPECREW_PSGALLERY_LATEST_VERSION = $fakeUncachedVersion
    $startResult = Invoke-TestScript -ScriptPath $startScript -ArgumentList @('-ProjectPath', $projectRoot, '-NoLaunch')
    $startOutput = $startResult.Output -join [Environment]::NewLine
    if ($startResult.ExitCode -ne 0 -or
        $startOutput -notmatch ("WARN: Newer version available: {0}" -f [regex]::Escape($fakeLatestVersion)) -or
        $startOutput -match [regex]::Escape($fakeUncachedVersion)) {
        Write-Fail ("specrew start did not reuse the cached PSGallery value:`n{0}" -f $startOutput)
        exit 1
    }
    Write-Pass 'specrew start reuses the shared PSGallery cache'

    $updateResult = Invoke-TestScript -ScriptPath $updateScript -ArgumentList @('-ProjectPath', $projectRoot)
    $updateOutput = $updateResult.Output -join [Environment]::NewLine
    if ($updateResult.ExitCode -ne 0 -or $updateOutput -notmatch ("WARN: Newer version available: {0}" -f [regex]::Escape($fakeLatestVersion))) {
        Write-Fail ("specrew update did not surface the shared PSGallery warning:`n{0}" -f $updateOutput)
        exit 1
    }
    Write-Pass 'specrew update uses the shared PSGallery warning path'

    $skipResult = Invoke-TestScript -ScriptPath $startScript -ArgumentList @('-ProjectPath', $projectRoot, '-NoLaunch', '-SkipUpdateCheck')
    $skipOutput = $skipResult.Output -join [Environment]::NewLine
    if ($skipResult.ExitCode -ne 0 -or $skipOutput -match 'Newer version available') {
        Write-Fail 'The --skip-update-check flag should suppress the PSGallery warning.'
        exit 1
    }
    Write-Pass '--skip-update-check suppresses the PSGallery warning'

    $env:SPECREW_SKIP_UPDATE_CHECK = '1'
    $envSkipResult = Invoke-TestScript -ScriptPath $startScript -ArgumentList @('-ProjectPath', $projectRoot, '-NoLaunch')
    $envSkipOutput = $envSkipResult.Output -join [Environment]::NewLine
    if ($envSkipResult.ExitCode -ne 0 -or $envSkipOutput -match 'Newer version available') {
        Write-Fail 'SPECREW_SKIP_UPDATE_CHECK=1 should suppress the PSGallery warning.'
        exit 1
    }
    Write-Pass 'SPECREW_SKIP_UPDATE_CHECK=1 suppresses the PSGallery warning'

    $env:SPECREW_SKIP_UPDATE_CHECK = $null
    Remove-Item -LiteralPath $cachePath -Force
    $env:SPECREW_PSGALLERY_LATEST_VERSION = $null
    $env:SPECREW_PSGALLERY_FORCE_FAILURE = '1'
    # This covers the full child PowerShell/start invocation, including startup and runner scheduling.
    # Census 34808258530 measured 10,047 ms; retain a finite end-to-end bound with explicit headroom.
    $offlineStartBoundMilliseconds = 15000
    $timer = [System.Diagnostics.Stopwatch]::StartNew()
    $offlineResult = Invoke-TestScript -ScriptPath $startScript -ArgumentList @('-ProjectPath', $projectRoot, '-NoLaunch')
    $timer.Stop()
    $offlineOutput = $offlineResult.Output -join [Environment]::NewLine
    if ($offlineResult.ExitCode -ne 0 -or $offlineOutput -match 'Newer version available' -or $timer.ElapsedMilliseconds -ge $offlineStartBoundMilliseconds) {
        Write-Fail ("Offline PSGallery failure should stay silent and bounded (<{0} ms). Elapsed={1} ms`n{2}" -f $offlineStartBoundMilliseconds, $timer.ElapsedMilliseconds, $offlineOutput)
        exit 1
    }
    Write-Pass 'Offline PSGallery failures stay silent and bounded'

    exit 0
}
finally {
    # The root is removed only when it is this run's own temp folder: non-empty, under the temp folder (the platform's
    # comparison, undetermined read as distinct), and named <name>-<32 hex>. Anything else is left in place, with a warning.
    if (-not (Get-Command -Name 'Get-ContinuousCoReviewPathComparison' -ErrorAction SilentlyContinue)) { . (Join-Path $repoRoot 'scripts/internal/continuous-co-review/path-identity.ps1') }
    $scratchTempRoot = [System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath())
    $scratchRootFull = if ([string]::IsNullOrEmpty([string]$scratchRoot)) { '' } else { [System.IO.Path]::GetFullPath([string]$scratchRoot) }
    $scratchTempComparison = Get-ContinuousCoReviewPathComparison -Path $scratchTempRoot -WhenUndetermined 'distinct'
    if (-not [string]::IsNullOrEmpty($scratchRootFull) -and $scratchRootFull.StartsWith($scratchTempRoot, $scratchTempComparison) -and [System.IO.Path]::GetFileName($scratchRootFull) -cmatch '^psgallery-check-[0-9a-f]{32}$') {
        Remove-Item -LiteralPath $scratchRootFull -Recurse -Force -ErrorAction SilentlyContinue
    }
    else { Write-Warning ("the scratch root '{0}' is not this run's own temp folder; it was not removed" -f [string]$scratchRoot) }
}
}
finally { Exit-SpecrewPrivateTestHome -State $privateTestHome }
