# specrew-test-home: not-a-writer - runs the release full sweep with -ListOnly only, which lists the census and exits before running any test; runs no Specrew entry point
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# THE SHARDED RELEASE GATE LOSES NO FILE (devops/ci-speed). The release census runs as several shards on several
# runners (.github/workflows/publish-module.yml, full-test-census). A partition that drops a file turns the gate into
# a sample without anyone seeing it, and a file in two shards hides a partition that is not the one the runner
# computed. So, for each shard count: the union of every shard's -ListOnly equals the unsharded list, with the same
# kinds, and no file is in two shards. Also: the partition is deterministic, an exclusion moves no other file, held
# files are listed by shard 1 only, and an index outside the count is refused.

$script:Failures = [Collections.Generic.List[string]]::new()
function Assert-True {
    param([bool] $Condition, [string] $Message)
    if (-not $Condition) {
        $script:Failures.Add($Message)
        Write-Host "FAIL: $Message" -ForegroundColor Red
        return
    }
    Write-Host "PASS: $Message" -ForegroundColor Green
}

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$sweep = Join-Path $repoRoot 'tests/full-powershell-test-sweep.ps1'

function Get-SweepListing {
    param([string[]] $Arguments = @())
    $output = @(& pwsh -NoProfile -NonInteractive -File $sweep -ListOnly @Arguments 2>&1 | ForEach-Object { [string]$_ })
    [pscustomobject]@{
        Exit = $LASTEXITCODE
        Listed = @($output | Where-Object { $_ -match '^LIST (pester|script) (\S.*)$' } | ForEach-Object { '{0} {1}' -f $Matches[1], $Matches[2] })
        Held = @($output | Where-Object { $_ -match '^HELD (pester|script) (\S.*)$' } | ForEach-Object { '{0} {1}' -f $Matches[1], $Matches[2] })
        Output = $output
    }
}

$whole = Get-SweepListing
Assert-True ($whole.Exit -eq 0 -and $whole.Listed.Count -ge 400) ("the unsharded sweep lists the census (exit {0}, {1} files)" -f $whole.Exit, $whole.Listed.Count)
Assert-True (@($whole.Output | Where-Object { $_ -like 'SHARD *' }).Count -eq 0) 'the unsharded listing prints no SHARD line, so its output is the one every existing caller reads'
$wholeSorted = @($whole.Listed | Sort-Object)

$shardsOfFour = @{}
foreach ($count in @(1, 2, 4, 6)) {
    $owner = @{}
    $twice = [Collections.Generic.List[string]]::new()
    $union = [Collections.Generic.List[string]]::new()
    $exits = [Collections.Generic.List[int]]::new()
    $heldOutsideFirst = 0
    for ($index = 1; $index -le $count; $index++) {
        $shard = Get-SweepListing -Arguments @('-ShardIndex', $index, '-ShardCount', $count)
        $exits.Add($shard.Exit)
        if ($count -eq 4) { $shardsOfFour[$index] = $shard }
        if ($index -gt 1) { $heldOutsideFirst += $shard.Held.Count }
        foreach ($line in $shard.Listed) {
            if ($owner.ContainsKey($line)) { $twice.Add(('{0} (shards {1} and {2})' -f $line, $owner[$line], $index)) } else { $owner[$line] = $index }
            $union.Add($line)
        }
        if ($count -gt 1) {
            Assert-True ($shard.Listed.Count -gt 0) ("shard {0} of {1} is not empty ({2} files)" -f $index, $count, $shard.Listed.Count)
        }
    }
    $unionSorted = @($union | Sort-Object -Unique)
    $missing = @($wholeSorted | Where-Object { -not $owner.ContainsKey($_) })
    $extra = @($unionSorted | Where-Object { $wholeSorted -notcontains $_ })
    Assert-True (@($exits | Where-Object { $_ -ne 0 }).Count -eq 0) ("every shard of {0} lists with exit 0 (exits: {1})" -f $count, ($exits -join ','))
    Assert-True ($twice.Count -eq 0) ("no file is in two of {0} shards ({1})" -f $count, $(if ($twice.Count) { ($twice | Select-Object -First 5) -join '; ' } else { 'none' }))
    Assert-True ($missing.Count -eq 0 -and $extra.Count -eq 0 -and $unionSorted.Count -eq $wholeSorted.Count) ("the union of {0} shards is the unsharded list, with the same kinds (union {1}, unsharded {2}; missing: {3}; extra: {4})" -f
        $count, $unionSorted.Count, $wholeSorted.Count, (@($missing | Select-Object -First 5) -join ', '), (@($extra | Select-Object -First 5) -join ', '))
    Assert-True ($heldOutsideFirst -eq 0) ("of {0} shards, only shard 1 lists held files ({1} HELD lines elsewhere)" -f $count, $heldOutsideFirst)
}

# Deterministic: the same commit gives the same partition, line for line, on every runner.
$again = Get-SweepListing -Arguments @('-ShardIndex', 3, '-ShardCount', 4)
Assert-True (($again.Listed -join "`n") -ceq ($shardsOfFour[3].Listed -join "`n")) 'shard 3 of 4 lists the same files in the same order when listed again'

# The partition is taken before -ExcludeRelativePath: excluding a file removes it from its own shard and moves no
# other file between shards.
$victim = ($shardsOfFour[2].Listed | Select-Object -First 1) -replace '^(pester|script) ', ''
$movedOrLost = [Collections.Generic.List[string]]::new()
for ($index = 1; $index -le 4; $index++) {
    $excluded = Get-SweepListing -Arguments @('-ShardIndex', $index, '-ShardCount', 4, '-ExcludeRelativePath', $victim)
    $expected = @($shardsOfFour[$index].Listed | Where-Object { ($_ -replace '^(pester|script) ', '') -cne $victim })
    if (($excluded.Listed -join "`n") -cne ($expected -join "`n")) { $movedOrLost.Add([string]$index) }
}
Assert-True ($movedOrLost.Count -eq 0) ("excluding {0} removes only that file and moves no other between the 4 shards (shards that changed otherwise: {1})" -f $victim, $(if ($movedOrLost.Count) { $movedOrLost -join ',' } else { 'none' }))

# An index outside the count is refused, never silently read as an empty or a whole shard.
foreach ($bad in @(@{ Index = 5; Count = 4 }, @{ Index = 0; Count = 4 }, @{ Index = 2; Count = 1 })) {
    $refused = Get-SweepListing -Arguments @('-ShardIndex', $bad.Index, '-ShardCount', $bad.Count)
    Assert-True ($refused.Exit -ne 0 -and $refused.Listed.Count -eq 0) ("-ShardIndex {0} -ShardCount {1} is refused and lists nothing (exit {2}, {3} files)" -f $bad.Index, $bad.Count, $refused.Exit, $refused.Listed.Count)
}

# A real run of one shard runs exactly the files that shard lists, and writes the timing record (fixture). The sweep
# and the census are copied into a temp repository with four trivial scripts; each writes a marker OUTSIDE that
# repository (inside it, the marker would trip the sweep's caller-contamination check). RUNNER_TEMP points at the
# fixture so the timing record lands at its fixed CI name there.
$fixtureBase = Join-Path ([IO.Path]::GetTempPath()) ('shard-sweep-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
$fixtureRepo = Join-Path $fixtureBase 'repo'
$markers = Join-Path $fixtureBase 'markers'
$runnerTemp = Join-Path $fixtureBase 'runner-temp'
$savedRunnerTemp = $env:RUNNER_TEMP
try {
    foreach ($dir in @('tests/unit', 'tests/support', 'markers', 'runner-temp')) {
        $target = if ($dir -like 'tests/*') { Join-Path $fixtureRepo $dir } else { Join-Path $fixtureBase $dir }
        $null = New-Item -ItemType Directory -Path $target -Force
    }
    Copy-Item -LiteralPath $sweep -Destination (Join-Path $fixtureRepo 'tests/full-powershell-test-sweep.ps1')
    Copy-Item -LiteralPath (Join-Path $repoRoot 'tests/support/test-census.ps1') -Destination (Join-Path $fixtureRepo 'tests/support/test-census.ps1')
    $names = @('a', 'b', 'c', 'd')
    foreach ($name in $names) {
        $markerPath = (Join-Path $markers $name).Replace("'", "''")
        [IO.File]::WriteAllText((Join-Path $fixtureRepo "tests/unit/$name.tests.ps1"), "[IO.File]::WriteAllText('$markerPath', 'ran')`nexit 0`n")
    }
    & git -C $fixtureRepo init --quiet
    & git -C $fixtureRepo add -- tests
    & git -C $fixtureRepo -c user.name='Shard Fixture' -c user.email='shard-fixture@example.invalid' commit --quiet -m 'fixture: shards'
    $fixtureSweep = Join-Path $fixtureRepo 'tests/full-powershell-test-sweep.ps1'
    $listed = @(& pwsh -NoProfile -NonInteractive -File $fixtureSweep -ListOnly -ShardIndex 2 -ShardCount 2 2>&1 |
            ForEach-Object { [string]$_ } | Where-Object { $_ -match '^LIST script tests/unit/(\w)\.tests\.ps1$' } | ForEach-Object { $Matches[1] })
    $env:RUNNER_TEMP = $runnerTemp
    $run = @(& pwsh -NoProfile -NonInteractive -File $fixtureSweep -ShardIndex 2 -ShardCount 2 -MaxParallel 1 -PerFileTimeoutSeconds 120 -TraceFiles 2>&1 | ForEach-Object { [string]$_ })
    $runExit = $LASTEXITCODE
    $env:RUNNER_TEMP = $savedRunnerTemp
    $ran = @($names | Where-Object { Test-Path -LiteralPath (Join-Path $markers $_) -PathType Leaf })
    Assert-True ($runExit -eq 0 -and $listed.Count -gt 0 -and $listed.Count -lt $names.Count -and (($ran -join ',') -ceq ((@($listed | Sort-Object)) -join ','))) ("fixture: a real run of shard 2 of 2 runs exactly the files it lists (exit {0}; listed {1}; ran {2}; output: {3})" -f
        $runExit, ($listed -join ','), ($ran -join ','), (@($run | Select-Object -Last 3) -join ' | '))
    # E114 diagnostics: -TraceFiles prints a start and an end line per file, with the state of RUNNER_TEMP, the temp
    # folder and the checkout, and the count of live pwsh processes.
    $traceState = 'runner_temp=True temp=True checkout=True pwsh=[1-9]\d*$'
    $traceStarts = @($listed | Where-Object { $name = $_; @($run | Where-Object { $_ -match ('^TRACE start \d{{4}}-\d\d-\d\dT\S+Z tests/unit/{0}\.tests\.ps1 {1}' -f $name, $traceState) }).Count -eq 1 })
    $traceEnds = @($listed | Where-Object { $name = $_; @($run | Where-Object { $_ -match ('^TRACE end \d{{4}}-\d\d-\d\dT\S+Z tests/unit/{0}\.tests\.ps1 passed [\d.]+s exit=0 {1}' -f $name, $traceState) }).Count -eq 1 })
    Assert-True ($traceStarts.Count -eq $listed.Count -and $traceEnds.Count -eq $listed.Count) ("fixture: -TraceFiles prints one start and one end line per file, with the temp folders, checkout and pwsh count ({0} files; {1} starts, {2} ends; trace lines: {3})" -f
        $listed.Count, $traceStarts.Count, $traceEnds.Count, (@($run | Where-Object { $_ -like 'TRACE *' } | Select-Object -First 2) -join ' | '))
    $timingFile = Join-Path $runnerTemp 'specrew-full-sweep-timings.json'
    $timing = if (Test-Path -LiteralPath $timingFile -PathType Leaf) { Get-Content -LiteralPath $timingFile -Raw | ConvertFrom-Json } else { $null }
    Assert-True ($null -ne $timing -and $timing.shard_index -eq 2 -and $timing.shard_count -eq 2 -and @($timing.files).Count -eq $listed.Count -and
        @($timing.files | Where-Object { $_.status -ceq 'passed' -and $_.seconds -ge 0 }).Count -eq $listed.Count) ("fixture: the run writes the timing record for its shard, one passed entry per file run ({0})" -f $(if ($timing) { ($timing | ConvertTo-Json -Depth 4 -Compress) } else { 'no file at ' + $timingFile }))
}
finally {
    $env:RUNNER_TEMP = $savedRunnerTemp
    Remove-Item -LiteralPath $fixtureBase -Recurse -Force -ErrorAction SilentlyContinue
}

# THE DURATIONS FILE IS HONEST ABOUT ITS SOURCE (W7). The partition prices files by tests/support/census-durations.json;
# it names the runs it was built from, each a green run of the publish workflow, and gives no negative duration.
$durationsPath = Join-Path $repoRoot 'tests/support/census-durations.json'
if (Test-Path -LiteralPath $durationsPath -PathType Leaf) {
    $durations = Get-Content -LiteralPath $durationsPath -Raw | ConvertFrom-Json
    $runs = @($durations.built_from)
    $badRuns = @($runs | Where-Object { $_.conclusion -cne 'success' -or [string]::IsNullOrWhiteSpace([string]$_.head_sha) -or [long]$_.run_id -le 0 })
    Assert-True ($runs.Count -gt 0 -and $badRuns.Count -eq 0) ("census-durations.json names the green runs it was built from ({0} run(s): {1})" -f $runs.Count, (@($runs | ForEach-Object { '{0} {1}' -f $_.run_id, $_.conclusion }) -join ', '))
    $entries = @($durations.files.PSObject.Properties)
    $negative = @($entries | Where-Object { [double]$_.Value -lt 0 })
    Assert-True ($entries.Count -ge 400 -and $negative.Count -eq 0) ("census-durations.json gives every file a non-negative duration ({0} files; negative: {1})" -f $entries.Count, $negative.Count)
}
else {
    Assert-True $false 'tests/support/census-durations.json exists: the release census partition is priced by measurement (W7)'
}

# A CENSUS ARTIFACT NAMES ONLY THE CENSUS (devops/ci-speed, dry run 49431700282). Green shard 3 uploaded a failures
# file that was the deliberate red of full-sweep-direct-exit's fixture sweep: under Actions a sweep writes its
# reports to RUNNER_TEMP under fixed names, and a nested fixture sweep inherited the census's RUNNER_TEMP.
# (a) Every suite that runs the sweep for real leaves nothing at those names in its caller's RUNNER_TEMP.
$reportNames = @('specrew-full-sweep-failures.json', 'specrew-full-sweep-timings.json')
$callerTemp = Join-Path ([IO.Path]::GetTempPath()) ('sweep-caller-temp-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
try {
    $null = New-Item -ItemType Directory -Path $callerTemp -Force
    $env:RUNNER_TEMP = $callerTemp
    foreach ($sweepRunner in @('tests/unit/full-sweep-direct-exit.tests.ps1', 'tests/unit/every-suite-is-named-by-a-lane.tests.ps1')) {
        $null = @(& pwsh -NoProfile -NonInteractive -File (Join-Path $repoRoot $sweepRunner) 2>&1)
        $runnerExit = $LASTEXITCODE
        $left = @($reportNames | Where-Object { Test-Path -LiteralPath (Join-Path $callerTemp $_) -PathType Leaf })
        Assert-True ($runnerExit -eq 0 -and $left.Count -eq 0) ("{0} runs green and leaves no sweep report in its caller's RUNNER_TEMP (exit {1}; left: {2})" -f $sweepRunner, $runnerExit, $(if ($left.Count) { $left -join ', ' } else { 'none' }))
        foreach ($name in $left) { Remove-Item -LiteralPath (Join-Path $callerTemp $name) -Force }
    }
}
finally {
    $env:RUNNER_TEMP = $savedRunnerTemp
    Remove-Item -LiteralPath $callerTemp -Recurse -Force -ErrorAction SilentlyContinue
}

# (b) The belt: a green sweep removes a failures file it finds at the fixed name when it ends, so a report a nested
# run left behind can never be uploaded as the census's (fixture).
$beltBase = Join-Path ([IO.Path]::GetTempPath()) ('sweep-belt-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
$beltRepo = Join-Path $beltBase 'repo'
$beltTemp = Join-Path $beltBase 'runner-temp'
try {
    foreach ($dir in @((Join-Path $beltRepo 'tests/unit'), (Join-Path $beltRepo 'tests/support'), $beltTemp)) { $null = New-Item -ItemType Directory -Path $dir -Force }
    Copy-Item -LiteralPath $sweep -Destination (Join-Path $beltRepo 'tests/full-powershell-test-sweep.ps1')
    Copy-Item -LiteralPath (Join-Path $repoRoot 'tests/support/test-census.ps1') -Destination (Join-Path $beltRepo 'tests/support/test-census.ps1')
    [IO.File]::WriteAllText((Join-Path $beltRepo 'tests/unit/ok.tests.ps1'), "exit 0`n")
    & git -C $beltRepo init --quiet
    & git -C $beltRepo add -- tests
    & git -C $beltRepo -c user.name='Belt Fixture' -c user.email='belt-fixture@example.invalid' commit --quiet -m 'fixture: belt'
    $stale = Join-Path $beltTemp 'specrew-full-sweep-failures.json'
    [IO.File]::WriteAllText($stale, '[{"path":"tests\\nested-fixture.tests.ps1","status":"failed"}]')
    $env:RUNNER_TEMP = $beltTemp
    $beltRun = @(& pwsh -NoProfile -NonInteractive -File (Join-Path $beltRepo 'tests/full-powershell-test-sweep.ps1') -MaxParallel 1 -PerFileTimeoutSeconds 120 2>&1 | ForEach-Object { [string]$_ })
    $beltExit = $LASTEXITCODE
    $env:RUNNER_TEMP = $savedRunnerTemp
    Assert-True ($beltExit -eq 0 -and -not (Test-Path -LiteralPath $stale -PathType Leaf)) ("fixture: a green sweep removes a failures file left at the fixed name (exit {0}; stale file still there: {1}; output: {2})" -f
        $beltExit, (Test-Path -LiteralPath $stale -PathType Leaf), (@($beltRun | Select-Object -Last 2) -join ' | '))
    Assert-True (@($beltRun | Where-Object { $_ -like 'TRACE *' }).Count -eq 0) 'fixture: without -TraceFiles the sweep prints no TRACE line, so every existing caller reads the output it read before'
}
finally {
    $env:RUNNER_TEMP = $savedRunnerTemp
    Remove-Item -LiteralPath $beltBase -Recurse -Force -ErrorAction SilentlyContinue
}

if ($script:Failures.Count -gt 0) {
    Write-Host ("full-sweep-shard-partition: {0} check(s) failed." -f $script:Failures.Count) -ForegroundColor Red
    exit 1
}
Write-Host 'full-sweep-shard-partition: all checks passed.' -ForegroundColor Green
exit 0
