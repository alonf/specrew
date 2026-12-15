[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Fail {
    param([Parameter(Mandatory)][string]$Message)
    Write-Host "FAIL: $Message" -ForegroundColor Red
    exit 1
}

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$sourceRunner = Join-Path $repoRoot 'tests\full-powershell-test-sweep.ps1'
$fixtureRoot = Join-Path $repoRoot '.scratch\full-sweep-direct-exit'
$fixtureTests = Join-Path $fixtureRoot 'tests'
$fixtureRunnerTemp = Join-Path ([IO.Path]::GetTempPath()) ('full-sweep-direct-exit-runner-temp-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
$savedRunnerTemp = $env:RUNNER_TEMP

try {
    if (Test-Path -LiteralPath $fixtureRoot) {
        Remove-Item -LiteralPath $fixtureRoot -Recurse -Force
    }
    New-Item -ItemType Directory -Path $fixtureTests -Force | Out-Null
    Copy-Item -LiteralPath $sourceRunner -Destination (Join-Path $fixtureTests 'full-powershell-test-sweep.ps1')
    # The runner reads its definition of a test from the census beside it (feature 206, DRIFT-206-I001-012).
    New-Item -ItemType Directory -Path (Join-Path $fixtureTests 'support') -Force | Out-Null; Copy-Item -LiteralPath (Join-Path $repoRoot 'tests\support\test-census.ps1') -Destination (Join-Path $fixtureTests 'support\test-census.ps1')
    [IO.File]::WriteAllText(
        (Join-Path $fixtureTests 'direct-exit.tests.ps1'),
        "Write-Host 'DIRECT-EXIT-SENTINEL'`nexit 1`n",
        [Text.UTF8Encoding]::new($false))

    & git -C $fixtureRoot init --quiet
    if ($LASTEXITCODE -ne 0) { Fail 'Could not initialize the census fixture repository.' }
    & git -C $fixtureRoot config user.name 'Specrew Census Fixture'
    & git -C $fixtureRoot config user.email 'census-fixture@example.invalid'
    & git -C $fixtureRoot add -- tests
    & git -C $fixtureRoot commit --quiet -m 'fixture: direct exit'
    if ($LASTEXITCODE -ne 0) { Fail 'Could not commit the census fixture baseline.' }

    # The fixture sweep's deliberate red writes its reports to RUNNER_TEMP under the census's fixed names. Under the
    # release census that was the census's own RUNNER_TEMP, and a green shard uploaded this fixture's failure as its
    # own (devops/ci-speed, dry run 49431700282). The fixture gets a RUNNER_TEMP of its own, outside its repository.
    $null = New-Item -ItemType Directory -Path $fixtureRunnerTemp -Force
    $env:RUNNER_TEMP = $fixtureRunnerTemp
    $output = @(& pwsh -NoProfile -File (Join-Path $fixtureTests 'full-powershell-test-sweep.ps1') -MaxParallel 1 2>&1)
    $exitCode = $LASTEXITCODE
    $env:RUNNER_TEMP = $savedRunnerTemp
    $text = $output -join "`n"
    if ($exitCode -eq 0) {
        Fail 'Census reported green when its direct assertion script exited 1.'
    }
    if ($text -notmatch 'direct-exit\.tests\.ps1' -or $text -notmatch 'failed=1') {
        Fail "Census failure did not name and count the direct exit. Output:`n$text"
    }
    Write-Host 'PASS: disk-wide census preserves direct assertion-script exit codes' -ForegroundColor Green
}
finally {
    $env:RUNNER_TEMP = $savedRunnerTemp
    Remove-Item -LiteralPath $fixtureRunnerTemp -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $fixtureRoot) {
        Remove-Item -LiteralPath $fixtureRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}
