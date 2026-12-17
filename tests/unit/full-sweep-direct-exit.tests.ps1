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

    # A Pester file runs silently, so one stopped at its limit used to show nothing at all (devops/ci-speed, dry run
    # 49910714192). The sweep now names its cases with their times, for a file that fails or times out and for no other.
    # The stopped file is the only one that has to wait for the limit; the limit leaves a slow runner time to load Pester.
    Remove-Item -LiteralPath (Join-Path $fixtureTests 'direct-exit.tests.ps1') -Force
    $pesterFixtures = [ordered]@{
        'stopped.Tests.ps1' = @("Describe 'stopped' {", "    It 'ends first' { 1 | Should -Be 1 }", "    It 'never ends' { Start-Sleep -Seconds 600 }", '}')
        'fails.Tests.ps1' = @("Describe 'fails' {", "    It 'is green' { 1 | Should -Be 1 }", "    It 'is red' { 'FAILS-SENTINEL' | Should -Be 'other' }",
            "    It 'takes <n>' -TestCases @(@{ n = 'one' }, @{ n = 'two' }) { 1 | Should -Be 1 }", "    It 'is left out' -Skip { 1 | Should -Be 2 }", '}')
        'dies.Tests.ps1' = @("throw 'DIES-SENTINEL'", "Describe 'dies' {", "    It 'never starts' { 1 | Should -Be 1 }", '}')
        'passes.Tests.ps1' = @("Describe 'passes' {", "    It 'QUIET-SENTINEL' { [Console]::Error.WriteLine('a line on stderr'); 1 | Should -Be 1 }", '}')
    }
    foreach ($name in $pesterFixtures.Keys) {
        [IO.File]::WriteAllText((Join-Path $fixtureTests $name), (($pesterFixtures[$name] -join "`n") + "`n"), [Text.UTF8Encoding]::new($false))
    }
    & git -C $fixtureRoot add -A -- tests
    & git -C $fixtureRoot commit --quiet -m 'fixture: pester files'
    if ($LASTEXITCODE -ne 0) { Fail 'Could not commit the Pester fixtures.' }
    $env:RUNNER_TEMP = $fixtureRunnerTemp
    # A temp folder of its own too: under the census, the census's own case files lie in the shared one.
    $savedTemp = @{ TEMP = $env:TEMP; TMP = $env:TMP; TMPDIR = $env:TMPDIR }
    foreach ($name in $savedTemp.Keys) { [Environment]::SetEnvironmentVariable($name, $fixtureRunnerTemp) }
    $output = @(& pwsh -NoProfile -File (Join-Path $fixtureTests 'full-powershell-test-sweep.ps1') -MaxParallel 4 -PerFileTimeoutSeconds 45 2>&1)
    $exitCode = $LASTEXITCODE
    foreach ($name in $savedTemp.Keys) { [Environment]::SetEnvironmentVariable($name, $savedTemp[$name]) }
    $env:RUNNER_TEMP = $savedRunnerTemp
    $text = $output -join "`n"
    $failures = @{}
    foreach ($entry in @(Get-Content -LiteralPath (Join-Path $fixtureRunnerTemp 'specrew-full-sweep-failures.json') -Raw | ConvertFrom-Json)) {
        $failures[[IO.Path]::GetFileName(($entry.path -replace '\\', '/'))] = $entry
    }
    $caseFailures = [Collections.Generic.List[string]]::new()
    function Assert-Case { param([bool]$Condition, [string]$Message) if ($Condition) { Write-Host "PASS: $Message" -ForegroundColor Green } else { Write-Host "FAIL: $Message" -ForegroundColor Red; $caseFailures.Add($Message) } }
    Assert-Case ($exitCode -eq 1 -and $text -match 'failed=3' -and $failures.Count -eq 3) 'the stopped, the failing and the dying file are red, the passing one is not'
    Assert-Case ($failures['stopped.Tests.ps1'].status -ceq 'timeout' -and $null -eq $failures['stopped.Tests.ps1'].exit_code) 'the stopped file is a timeout without an exit code'
    Assert-Case ($text -match 'ended at [0-9.]+ s, took [0-9.]+ s: Passed stopped\.ends first') 'a stopped file shows the case that ended, with its times'
    Assert-Case ($text -match 'started at [0-9.]+ s, still running [0-9.]+ s later: stopped\.never ends') 'a stopped file shows the case it was in, and for how long'
    Assert-Case ($text -match 'took [0-9.]+ s: Failed fails\.is red' -and $text -match 'Passed fails\.is green') 'a failing file shows its cases too'
    Assert-Case ($text -match 'Passed fails\.takes one' -and $text -match 'Passed fails\.takes two' -and $text -notmatch 'still running [0-9.]+ s later: fails') 'each case made from a template ends under its own name'
    Assert-Case ($text -match 'Skipped fails\.is left out') 'a skipped case is called skipped'
    Assert-Case ($null -ne $failures['dies.Tests.ps1'].PSObject.Properties['case_times'] -and $null -ne $failures['dies.Tests.ps1'].case_times -and @($failures['dies.Tests.ps1'].case_times).Count -eq 0) 'a file without cases has an empty list of them'
    Assert-Case ($text -match 'dies\.Tests\.ps1: no case started') 'a file that dies before its first case says so'
    Assert-Case ($text -notmatch 'QUIET-SENTINEL' -and $text -notmatch 'passes\.Tests\.ps1') 'a passing file adds nothing to the log'
    $failsOutput = [string]$failures['fails.Tests.ps1'].output
    Assert-Case ($failsOutput -match '^FAILED: fails\.is red' -and $failsOutput -match 'FAILS-SENTINEL' -and $failsOutput -notmatch 'is green|ended at') 'the failure output is what it was: the failed case and its error, no case times'
    Assert-Case ([string]$failures['stopped.Tests.ps1'].output -notmatch '\S' -and @($failures['stopped.Tests.ps1'].PSObject.Properties['case_times'].ForEach({ $_.Value })).Count -eq 2) 'the case times have their own field in the failures file'
    $leftCaseFiles = @(Get-ChildItem -LiteralPath $fixtureRunnerTemp -Filter '*.cases' -File)
    Assert-Case ($leftCaseFiles.Count -eq 0) 'the sweep leaves no case file behind'

    # The hook is Pester's own and may change (the reviewer's ruling, 17 Dec 2026): without it a green file stays green, a
    # red one stays red with the same output, and the sweep says that no case was noted. The same holds for a hook that
    # still exists but hands over something else: the loss is said, never shown as a case without a name or a wrong result.
    $hooklessRunner = Join-Path $fixtureTests 'full-powershell-test-sweep.ps1'
    $runnerText = [IO.File]::ReadAllText($hooklessRunner)
    Remove-Item -LiteralPath (Join-Path $fixtureTests 'stopped.Tests.ps1'), (Join-Path $fixtureTests 'dies.Tests.ps1') -Force
    $hookChanges = @(
        @{ Name = 'without the hook'; From = 'New-PluginObject -Name'; To = 'New-PluginObjectThatIsGone -Name'; Says = 'fails\.Tests\.ps1: no case started, or Pester noted none' }
        @{ Name = 'with a hook that hands over no case'; From = '$Context.Test'; To = '$Context.CaseThatMoved'; Says = 'fails\.Tests\.ps1: no case started, or Pester noted none' }
        @{ Name = 'with a hook that no longer gives the error'; From = 'ErrorRecord'''''; To = 'ErrorThatMoved'''''; Says = 'took [0-9.]+ s: Unknown fails\.is red' }
        @{ Name = 'with a hook that never ends a case'; From = '& $n ''''E'''''; To = '& $n ''''X'''''; Says = 'started at [0-9.]+ s, no end was noted: fails\.is red' }
    )
    foreach ($change in $hookChanges) {
        $changedText = $runnerText.Replace($change.From, $change.To)
        Assert-Case ($changedText -cne $runnerText) ('the fixture runs {0}' -f $change.Name)
        [IO.File]::WriteAllText($hooklessRunner, $changedText, [Text.UTF8Encoding]::new($false))
        & git -C $fixtureRoot add -A -- tests
        & git -C $fixtureRoot commit --quiet --allow-empty -m 'fixture: another hook'
        if ($LASTEXITCODE -ne 0) { Fail 'Could not commit the fixture with another hook.' }
        $env:RUNNER_TEMP = $fixtureRunnerTemp
        $output = @(& pwsh -NoProfile -File $hooklessRunner -MaxParallel 2 2>&1)
        $exitCode = $LASTEXITCODE
        $env:RUNNER_TEMP = $savedRunnerTemp
        $changedLog = $output -join "`n"
        $changed = @(Get-Content -LiteralPath (Join-Path $fixtureRunnerTemp 'specrew-full-sweep-failures.json') -Raw | ConvertFrom-Json)
        Assert-Case ($exitCode -eq 1 -and $changedLog -match 'files=2, pester=2, scripts=0, failed=1' -and $changedLog -notmatch 'passes\.Tests\.ps1') ('{0} a green file stays green' -f $change.Name)
        Assert-Case ($changed.Count -eq 1 -and $changed[0].path -match 'fails\.Tests\.ps1$' -and $changed[0].exit_code -eq 1 -and [string]$changed[0].output -match '^FAILED: fails\.is red' -and [string]$changed[0].output -notmatch 'PluginObject|Moved') ('{0} a red file is red for its own reason, with the same output' -f $change.Name)
        Assert-Case ($changedLog -match $change.Says -and $changedLog -notmatch 'Passed fails\.is red|s: (Passed|Failed|Skipped|Unknown)?\s*(\n|$)|s later:') ('{0} the sweep says what it could not note' -f $change.Name)
    }

    # A PESTER RUN THAT BREAKS OUTSIDE A CASE SAYS WHY (devops/ci-speed, dry run 49948722861: every case of a file failed
    # without a reason, because the error belonged to the run around them). 'framework' is that run: Pester's own start
    # fails before the first case. It replaces Pester's function inside the child only, and no registry key is touched.
    Get-ChildItem -LiteralPath $fixtureTests -Filter '*.Tests.ps1' -File | ForEach-Object { Remove-Item -LiteralPath $_.FullName -Force }
    $brokenFixtures = [ordered]@{
        'found.Tests.ps1' = @("throw 'FOUND-SENTINEL'", "Describe 'found' {", "    It 'never starts' { 1 | Should -Be 1 }", '}')
        'block.Tests.ps1' = @("Describe 'block' {", "    BeforeAll { throw 'BLOCK-SENTINEL' }", "    It 'never starts' { 1 | Should -Be 1 }", '}')
        'root.Tests.ps1' = @("BeforeAll { throw 'ROOT-SENTINEL' }", "Describe 'root' {", "    It 'never starts' { 1 | Should -Be 1 }", '}')
    }
    if ($IsWindows) {
        $brokenFixtures['framework.Tests.ps1'] = @("& (Get-Module Pester) { function script:Get-TempRegistry { throw 'FRAMEWORK-SENTINEL' } }", "Describe 'framework' {", "    It 'never starts' { 1 | Should -Be 1 }", '}')
    }
    foreach ($name in $brokenFixtures.Keys) {
        [IO.File]::WriteAllText((Join-Path $fixtureTests $name), (($brokenFixtures[$name] -join "`n") + "`n"), [Text.UTF8Encoding]::new($false))
    }
    [IO.File]::WriteAllText($hooklessRunner, $runnerText, [Text.UTF8Encoding]::new($false))
    & git -C $fixtureRoot add -A -- tests
    & git -C $fixtureRoot commit --quiet -m 'fixture: broken runs'
    if ($LASTEXITCODE -ne 0) { Fail 'Could not commit the broken fixtures.' }
    $env:RUNNER_TEMP = $fixtureRunnerTemp
    $output = @(& pwsh -NoProfile -File $hooklessRunner -MaxParallel 4 -TraceFiles 2>&1)
    $exitCode = $LASTEXITCODE
    $env:RUNNER_TEMP = $savedRunnerTemp
    $brokenLog = $output -join "`n"
    $broken = @(Get-Content -LiteralPath (Join-Path $fixtureRunnerTemp 'specrew-full-sweep-failures.json') -Raw | ConvertFrom-Json)
    Assert-Case ($exitCode -eq 1 -and $broken.Count -eq $brokenFixtures.Count -and @($broken | Where-Object { $_.status -cne 'failed' -or $_.exit_code -ne 1 }).Count -eq 0) 'every broken run is a failed file with exit code 1'
    foreach ($name in $brokenFixtures.Keys) {
        $sentinel = ($name -replace '\..*$', '').ToUpperInvariant() + '-SENTINEL'
        $entry = @($broken | Where-Object { [IO.Path]::GetFileName(($_.path -replace '\\', '/')) -ceq $name })
        Assert-Case ($entry.Count -eq 1 -and [string]$entry[0].output -match ('BROKEN OUTSIDE A CASE[\s\S]*' + $sentinel)) ('{0}: the failures file holds the reason' -f $name)
        Assert-Case ($brokenLog -match ('BROKEN OUTSIDE A CASE[\s\S]*' + $sentinel)) ('{0}: the log holds the reason' -f $name)
    }

    # PESTER'S ROOT KEY IS THERE BEFORE THE FIRST FILE STARTS (the same dry run; the reviewer's ruling, 17 Dec 2026). Two
    # Pester files that start together on a fresh Windows machine can collide over creating it. These checks use keys of
    # their own, never HKCU:\Software\Pester, and remove them by name.
    if ($IsWindows) {
        Get-ChildItem -LiteralPath $fixtureTests -Filter '*.Tests.ps1' -File | ForEach-Object { Remove-Item -LiteralPath $_.FullName -Force }
        $ownKey = 'Software\SpecrewSweepTest-' + [guid]::NewGuid().ToString('N')
        $asksForKey = "if (-not (Test-Path -LiteralPath 'HKCU:\$ownKey')) { Write-Host 'NO-KEY-SENTINEL'; exit 1 }`nexit 0`n"
        [IO.File]::WriteAllText((Join-Path $fixtureTests 'asks-for-key.tests.ps1'), $asksForKey, [Text.UTF8Encoding]::new($false))
        & git -C $fixtureRoot add -A -- tests
        & git -C $fixtureRoot commit --quiet -m 'fixture: the key'
        if ($LASTEXITCODE -ne 0) { Fail 'Could not commit the key fixture.' }
        $env:RUNNER_TEMP = $fixtureRunnerTemp
        try {
            Assert-Case (-not (Test-Path -LiteralPath "HKCU:\$ownKey")) 'the fixture starts without the key'
            $output = @(& pwsh -NoProfile -File $hooklessRunner -PesterRegistrySubKey $ownKey 2>&1)
            Assert-Case ($LASTEXITCODE -eq 0) 'the key exists before the first file starts'
            # The sweep opens or creates the key in one step and never looks first. So a key that another process made a
            # moment before is the same case as this one, and it must be kept as it is.
            $null = New-Item -Path "HKCU:\$ownKey" -ErrorAction SilentlyContinue
            $null = New-ItemProperty -LiteralPath "HKCU:\$ownKey" -Name 'kept' -Value 'yes' -ErrorAction SilentlyContinue
            $null = New-Item -Path "HKCU:\$ownKey\child" -ErrorAction SilentlyContinue
            $output = @(& pwsh -NoProfile -File $hooklessRunner -PesterRegistrySubKey $ownKey 2>&1)
            Assert-Case ($LASTEXITCODE -eq 0 -and (Get-ItemPropertyValue -LiteralPath "HKCU:\$ownKey" -Name 'kept') -ceq 'yes' -and (Test-Path -LiteralPath "HKCU:\$ownKey\child")) 'a key that another process has made is no error, and is kept with what it holds'
        }
        finally { Remove-Item -LiteralPath "HKCU:\$ownKey" -Recurse -Force -ErrorAction SilentlyContinue }
        # A key that appears at the same moment: the sweep's own call, taken from its source, made by six threads at once,
        # 30 times, each time without the key. Looking first and then creating fails here in most of the rounds.
        $createCall = [regex]::Match($runnerText, '\[Microsoft\.Win32\.Registry\]::CurrentUser\.CreateSubKey\(\$PesterRegistrySubKey\)\.Dispose\(\)').Value
        $raceErrors = [Collections.Generic.List[string]]::new()
        $raceKey = 'Software\SpecrewSweepTest-' + [guid]::NewGuid().ToString('N')
        try {
            for ($round = 0; $createCall -and $round -lt 30; $round++) {
                Remove-Item -LiteralPath "HKCU:\$raceKey" -Recurse -Force -ErrorAction SilentlyContinue
                $barrier = [Threading.Barrier]::new(6)
                foreach ($message in @(1..6 | ForEach-Object -ThrottleLimit 6 -Parallel {
                            $PesterRegistrySubKey = $using:raceKey
                            $call = [scriptblock]::Create($using:createCall)
                            if (-not ($using:barrier).SignalAndWait(30000)) { 'the six threads did not meet' }
                            try { . $call } catch { $_.Exception.Message }
                        })) { $raceErrors.Add([string]$message) }
                if (-not (Test-Path -LiteralPath "HKCU:\$raceKey")) { $raceErrors.Add('no key after the round') }
            }
        }
        finally { Remove-Item -LiteralPath "HKCU:\$raceKey" -Recurse -Force -ErrorAction SilentlyContinue }
        Assert-Case ($createCall -and $raceErrors.Count -eq 0) ('a key that appears at the same moment is no error ({0})' -f $(if (-not $createCall) { 'the sweep makes no key' } elseif ($raceErrors.Count) { $raceErrors[0] } else { '30 rounds of six' }))
        $output = @(& pwsh -NoProfile -File $hooklessRunner -PesterRegistrySubKey ('Software\' + ('x' * 300)) 2>&1)
        $refused = $LASTEXITCODE
        $refusedLog = $output -join "`n"
        Assert-Case ($refused -eq 1 -and $refusedLog -match "FAIL: the sweep could not open or create Pester's registry key HKCU:\\Software\\x+" -and $refusedLog -notmatch 'NO-KEY-SENTINEL|asks-for-key|Per-file timings') 'a key that cannot be made stops the sweep with a message, before any file runs'
        $env:RUNNER_TEMP = $savedRunnerTemp
        Import-Module Pester -MinimumVersion 5.0
        $pesterRoot = & (Get-Module Pester) { (Get-Command Get-TempRegistry).Definition }
        Assert-Case ($runnerText -match "\`$PesterRegistrySubKey = '([^']+)'" -and $pesterRoot.Contains('HKEY_CURRENT_USER\' + $Matches[1] + "'")) 'the key the sweep makes is the one this Pester uses'
    }
    if ($caseFailures.Count -gt 0) { Fail ("{0} of the case-time checks failed. Output:`n{1}" -f $caseFailures.Count, $text) }
}
finally {
    $env:RUNNER_TEMP = $savedRunnerTemp
    if (Test-Path -LiteralPath variable:savedTemp) { foreach ($name in $savedTemp.Keys) { [Environment]::SetEnvironmentVariable($name, $savedTemp[$name]) } }
    Remove-Item -LiteralPath $fixtureRunnerTemp -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $fixtureRoot) {
        Remove-Item -LiteralPath $fixtureRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}
