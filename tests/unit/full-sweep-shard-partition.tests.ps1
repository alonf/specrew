# specrew-test-home: not-a-writer - runs the release full sweep with -ListOnly only, which lists the census and exits before running any test; runs no Specrew entry point
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# THE SHARDED RELEASE GATE LOSES NO FILE (devops/ci-speed). The release census runs as several shards on several
# runners (.github/workflows/release-census.yml, full-test-census). A partition that drops a file turns the gate into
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

# The start order never changes what a shard holds: in path order shard 3 has the same files.
$pathShard = Get-SweepListing -Arguments @('-ShardIndex', 3, '-ShardCount', 4, '-StartOrder', 'Path')
$pathShardKeys = @($pathShard.Listed | ForEach-Object { ($_ -split ' ', 2)[1] })
Assert-True ($pathShard.Exit -eq 0 -and $pathShardKeys.Count -gt 0 -and ((@($pathShard.Listed | Sort-Object) -join "`n") -ceq (@($shardsOfFour[3].Listed | Sort-Object) -join "`n")) -and
    (($pathShard.Listed -join "`n") -cne ($shardsOfFour[3].Listed -join "`n"))) ("-StartOrder Path keeps the files of shard 3 of 4 and changes only their order (exit {0}, {1} files)" -f $pathShard.Exit, $pathShardKeys.Count)

# THE CONTRACT LANE RUNS ONCE (devops/ci-speed; the maintainer's "yes to all", 16 Dec 2026). validation-contract-lane.ps1
# only starts other scripts, and each of them is a census file of its own, so the census ran their work twice. It is
# out of the release census and stays a job in Specrew CI on every push. That loses nothing only while every script it
# starts runs in the census by itself, so this reads the wrapper's own list: a script added there and missing from the
# census, or left out by the census workflow, turns this red.
$wrapperPath = 'tests/integration/validation-contract-lane.ps1'
$wrapperAst = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $repoRoot $wrapperPath), [ref]$null, [ref]$null)
$wrapperScripts = @($wrapperAst.FindAll({ param($node) $node -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $node.Value -match '^tests[\\/].+\.ps1$' }, $true) |
        ForEach-Object { $_.Value -replace '\\', '/' } | Sort-Object -Unique)
$listedPaths = @($whole.Listed | ForEach-Object { ($_ -split ' ', 2)[1] })
$censusText = Get-Content -LiteralPath (Join-Path $repoRoot '.github/workflows/release-census.yml') -Raw
Assert-True ($censusText -match 'full-powershell-test-sweep\.ps1') 'the workflow read for left-out files is the one that runs the census'
$notRunAlone = @($wrapperScripts | Where-Object { $listedPaths -cnotcontains $_ -or $censusText.Contains($_, [StringComparison]::OrdinalIgnoreCase) -or
        $censusText.Contains(($_ -replace '/', '\'), [StringComparison]::OrdinalIgnoreCase) })
Assert-True ($wrapperScripts.Count -ge 7 -and $notRunAlone.Count -eq 0) ("every script the contract lane starts runs in the release census by itself ({0} scripts; missing or left out: {1})" -f $wrapperScripts.Count, $(if ($notRunAlone.Count) { $notRunAlone -join ', ' } else { 'none' }))
Assert-True ($listedPaths -cnotcontains $wrapperPath) 'the release census does not run the contract lane as well, which would run those scripts twice'
$ciText = Get-Content -LiteralPath (Join-Path $repoRoot '.github/workflows/specrew-ci.yml') -Raw
Assert-True ($ciText -match ('(?m)^\s+run:\s+\./' + [regex]::Escape($wrapperPath) + '\s*$')) 'Specrew CI still runs the contract lane as a step of its own'

# LONGEST FIRST (devops/ci-speed). In path order a long file could start late and hold a serial file, and every file
# behind it, until it ended (dry run 49460597849: no file started for 17.3 minutes). The sweep starts the parallel
# files in descending measured seconds (tests/support/census-durations.json), then the serial ones. Only the order
# changes; the checks above prove that each shard still holds the same files, each once.
# (a) The order, on a fixture: a listed file by its measurement, an unlisted one at the model's 45 s, ties by path, a
# serial file last however long it is - and a real run starts the files in the order the listing gives.
$orderBase = Join-Path ([IO.Path]::GetTempPath()) ('sweep-order-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
$orderRepo = Join-Path $orderBase 'repo'
$orderTemp = Join-Path $orderBase 'runner-temp'
try {
    foreach ($dir in @((Join-Path $orderRepo 'tests/unit'), (Join-Path $orderRepo 'tests/support'), $orderTemp)) { $null = New-Item -ItemType Directory -Path $dir -Force }
    $orderSweep = Join-Path $orderRepo 'tests/full-powershell-test-sweep.ps1'
    Copy-Item -LiteralPath $sweep -Destination $orderSweep
    Copy-Item -LiteralPath (Join-Path $repoRoot 'tests/support/test-census.ps1') -Destination (Join-Path $orderRepo 'tests/support/test-census.ps1')
    # position-key-identity is in the sweep's serial table; here it is a trivial script at the same path.
    foreach ($name in @('a.tests.ps1', 'b.tests.ps1', 'c.tests.ps1', 'd.tests.ps1', 'e.tests.ps1', 'position-key-identity.Tests.ps1')) {
        [IO.File]::WriteAllText((Join-Path $orderRepo "tests/unit/$name"), "exit 0`n")
    }
    $orderDurations = Join-Path $orderRepo 'tests/support/census-durations.json'
    $orderFiles = [ordered]@{ 'tests/unit/a.tests.ps1' = 5; 'tests/unit/b.tests.ps1' = 200; 'tests/unit/c.tests.ps1' = 50; 'tests/unit/e.tests.ps1' = 50; 'tests/unit/position-key-identity.Tests.ps1' = 900 }
    [IO.File]::WriteAllText($orderDurations, ([ordered]@{ built_from = @([ordered]@{ run_id = 1; conclusion = 'success' }); files = $orderFiles } | ConvertTo-Json -Depth 5))
    & git -C $orderRepo init --quiet
    & git -C $orderRepo add -- tests
    & git -C $orderRepo -c user.name='Order Fixture' -c user.email='order-fixture@example.invalid' commit --quiet -m 'fixture: order'
    $expectedOrder = 'b,c,e,d,a,position-key-identity'
    $orderListed = @(& pwsh -NoProfile -NonInteractive -File $orderSweep -ListOnly 2>&1 | ForEach-Object { [string]$_ } |
            Where-Object { $_ -match '^LIST \w+ tests/unit/(.+)\.tests\.ps1$' } | ForEach-Object { $Matches[1] }) -join ','
    Assert-True ($orderListed -ceq $expectedOrder) ("fixture: the sweep lists longest first, an unlisted file at 45 s, ties by path, the serial file last (expected {0}; listed {1})" -f $expectedOrder, $orderListed)
    $env:RUNNER_TEMP = $orderTemp
    $orderRun = @(& pwsh -NoProfile -NonInteractive -File $orderSweep -MaxParallel 1 -PerFileTimeoutSeconds 120 -TraceFiles 2>&1 | ForEach-Object { [string]$_ })
    $orderExit = $LASTEXITCODE
    $env:RUNNER_TEMP = $savedRunnerTemp
    $orderStarted = @($orderRun | Where-Object { $_ -match '^TRACE start \S+ tests/unit/(.+?)\.tests\.ps1 ' } | ForEach-Object { $Matches[1] }) -join ','
    Assert-True ($orderExit -eq 0 -and $orderStarted -ceq $expectedOrder) ("fixture: a real run starts the files in that order (exit {0}; started {1})" -f $orderExit, $orderStarted)
    # THE WAY BACK: -StartOrder Path is the order before longest first, serial files in their place in it. Adding it to
    # the census step in release-census.yml is the whole rollback, so it is checked here on every push.
    $pathOrder = 'a,b,c,d,e,position-key-identity'
    $pathListed = @(& pwsh -NoProfile -NonInteractive -File $orderSweep -ListOnly -StartOrder Path 2>&1 | ForEach-Object { [string]$_ } |
            Where-Object { $_ -match '^LIST \w+ tests/unit/(.+)\.tests\.ps1$' } | ForEach-Object { $Matches[1] }) -join ','
    Assert-True ($pathListed -ceq $pathOrder) ("fixture: -StartOrder Path lists the files in path order (expected {0}; listed {1})" -f $pathOrder, $pathListed)
    # ValidateSet accepts any casing, so any casing of the default has to mean the default, never silently path order.
    $casedListed = @(& pwsh -NoProfile -NonInteractive -File $orderSweep -ListOnly -StartOrder longestfirst 2>&1 | ForEach-Object { [string]$_ } |
            Where-Object { $_ -match '^LIST \w+ tests/unit/(.+)\.tests\.ps1$' } | ForEach-Object { $Matches[1] }) -join ','
    Assert-True ($casedListed -ceq $expectedOrder) ("fixture: -StartOrder longestfirst, in another casing, is still longest first (expected {0}; listed {1})" -f $expectedOrder, $casedListed)
    # A durations file that names no run it was built from is refused, not read as an empty one.
    [IO.File]::WriteAllText($orderDurations, '{ "built_from": [], "files": { "tests/unit/a.tests.ps1": 5 } }')
    $sourceless = @(& pwsh -NoProfile -NonInteractive -File $orderSweep -ListOnly 2>&1 | ForEach-Object { [string]$_ })
    $sourcelessExit = $LASTEXITCODE
    Assert-True ($sourcelessExit -ne 0 -and @($sourceless | Where-Object { $_ -like 'LIST *' }).Count -eq 0) ("fixture: a durations file with no source run is refused and lists nothing (exit {0})" -f $sourcelessExit)
}
finally {
    $env:RUNNER_TEMP = $savedRunnerTemp
    Remove-Item -LiteralPath $orderBase -Recurse -Force -ErrorAction SilentlyContinue
}

# AT MOST TWO HEAVY FILES AT ONCE (devops/ci-speed, dry run 49865979968). Longest first started the four heaviest files
# of a shard together, and they ran slower than that runner's speed explains. A file of 200 s or more now waits while two
# such files run, a shorter file takes the free place, and a serial file still waits for every parallel one. Fixture:
# three heavy files that sleep 5 s, four light ones that sleep 1 s and a serial one; the trace gives the order of events.
$capBase = Join-Path ([IO.Path]::GetTempPath()) ('sweep-heavy-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
$capRepo = Join-Path $capBase 'repo'
$capTemp = Join-Path $capBase 'runner-temp'
try {
    foreach ($dir in @((Join-Path $capRepo 'tests/unit'), (Join-Path $capRepo 'tests/support'), $capTemp)) { $null = New-Item -ItemType Directory -Path $dir -Force }
    $capSweep = Join-Path $capRepo 'tests/full-powershell-test-sweep.ps1'
    Copy-Item -LiteralPath $sweep -Destination $capSweep
    Copy-Item -LiteralPath (Join-Path $repoRoot 'tests/support/test-census.ps1') -Destination (Join-Path $capRepo 'tests/support/test-census.ps1')
    $capSeconds = [ordered]@{ 'heavy-a' = 400; 'heavy-b' = 300; 'heavy-c' = 200; 'light-a' = 199; 'light-b' = 50; 'light-c' = 40; 'light-d' = 30; 'position-key-identity' = 20 }
    $capFiles = [ordered]@{}
    foreach ($name in $capSeconds.Keys) {
        $leaf = if ($name -ceq 'position-key-identity') { "$name.Tests.ps1" } else { "$name.tests.ps1" }
        $capFiles["tests/unit/$leaf"] = $capSeconds[$name]
        [IO.File]::WriteAllText((Join-Path $capRepo "tests/unit/$leaf"), ("Start-Sleep -Seconds {0}`nexit 0`n" -f $(if ($name -like 'heavy-*') { 5 } else { 1 })))
    }
    [IO.File]::WriteAllText((Join-Path $capRepo 'tests/support/census-durations.json'), ([ordered]@{ built_from = @([ordered]@{ run_id = 1; conclusion = 'success' }); files = $capFiles } | ConvertTo-Json -Depth 5))
    & git -C $capRepo init --quiet
    & git -C $capRepo add -- tests
    & git -C $capRepo -c user.name='Cap Fixture' -c user.email='cap-fixture@example.invalid' commit --quiet -m 'fixture: heavy files'
    $env:RUNNER_TEMP = $capTemp
    $capRun = @(& pwsh -NoProfile -NonInteractive -File $capSweep -MaxParallel 4 -PerFileTimeoutSeconds 120 -TraceFiles 2>&1 | ForEach-Object { [string]$_ })
    $capExit = $LASTEXITCODE
    $env:RUNNER_TEMP = $savedRunnerTemp
    $capActive = [Collections.Generic.List[string]]::new()
    $capStarted = [Collections.Generic.List[string]]::new()
    $mostHeavy = 0; $mostAtOnce = 0; $besideSerial = 0
    foreach ($line in $capRun) {
        if ($line -notmatch '^TRACE (start|end) \S+ tests/unit/(.+?)\.tests\.ps1 ') { continue }
        $event, $name = $Matches[1], $Matches[2]
        if ($event -ceq 'end') { $null = $capActive.Remove($name); continue }
        $capStarted.Add($name); $capActive.Add($name)
        $mostHeavy = [math]::Max($mostHeavy, @($capActive | Where-Object { $_ -like 'heavy-*' }).Count)
        $mostAtOnce = [math]::Max($mostAtOnce, $capActive.Count)
        if ($capActive -ccontains 'position-key-identity') { $besideSerial += $capActive.Count - 1 }
    }
    $capOrder = $capStarted -join ','
    Assert-True ($mostHeavy -eq 2) ("fixture: two files of 200 s or more run at once, never three (most at once: {0}; started {1})" -f $mostHeavy, $capOrder)
    Assert-True ($mostAtOnce -eq 4 -and $capOrder.StartsWith('heavy-a,heavy-b,light-a,light-b', [StringComparison]::Ordinal)) ("fixture: shorter files take the places a waiting heavy file leaves (most at once: {0}; started {1})" -f $mostAtOnce, $capOrder)
    Assert-True ($capExit -eq 0 -and ((@($capStarted | Sort-Object) -join ',') -ceq (@($capSeconds.Keys | Sort-Object) -join ','))) ("fixture: every file still runs once, a file that waited included (exit {0}; started {1})" -f $capExit, $capOrder)
    Assert-True ($capStarted.Count -gt 0 -and $capStarted[$capStarted.Count - 1] -ceq 'position-key-identity' -and $besideSerial -eq 0) ("fixture: the serial file starts last and alone, not in a place a waiting heavy file leaves (files beside it: {0}; started {1})" -f $besideSerial, $capOrder)
    # The sweep's tables are written with one path separator. The gate on 1697d4ff6's merge (Specrew CI 49887335660, Linux)
    # started the serial file beside three others: its path there has the other one, so no table entry matched.
    $capTiming = Get-Content -LiteralPath (Join-Path $capTemp 'specrew-full-sweep-timings.json') -Raw | ConvertFrom-Json
    $capSerial = @($capTiming.files | Where-Object { $_.serial } | ForEach-Object { [string]$_.path }) -join ','
    Assert-True ($capSerial -ceq 'tests/unit/position-key-identity.Tests.ps1') ("fixture: the sweep finds a file in its tables on every platform; the timing record marks the serial one (marked: '{0}')" -f $capSerial)
}
finally {
    $env:RUNNER_TEMP = $savedRunnerTemp
    Remove-Item -LiteralPath $capBase -Recurse -Force -ErrorAction SilentlyContinue
}

# (b) The committed durations file says where its numbers come from: at least two green runs, because one run cannot
# separate a slow file from a slow runner, and a positive speed factor for every shard.
$durationsPath = Join-Path $repoRoot 'tests/support/census-durations.json'
$durations = if (Test-Path -LiteralPath $durationsPath -PathType Leaf) { Get-Content -LiteralPath $durationsPath -Raw | ConvertFrom-Json } else { $null }
$durationRuns = @(if ($null -ne $durations) { $durations.built_from })
$badRuns = @($durationRuns | Where-Object { $_.conclusion -cne 'success' -or [string]::IsNullOrWhiteSpace([string]$_.head_sha) -or [long]$_.run_id -le 0 -or
        @($_.runner_factors.PSObject.Properties).Count -ne [int]$_.shards -or @($_.runner_factors.PSObject.Properties | Where-Object { [double]$_.Value -le 0 }).Count -gt 0 })
Assert-True ($durationRuns.Count -ge 2 -and $badRuns.Count -eq 0) ("census-durations.json names two or more green runs, with a speed factor per shard ({0} run(s), {1} bad)" -f $durationRuns.Count, $badRuns.Count)
$durationEntries = @(if ($null -ne $durations) { $durations.files.PSObject.Properties })
$negative = @($durationEntries | Where-Object { [double]$_.Value -lt 0 })
Assert-True ($durationEntries.Count -ge 400 -and $negative.Count -eq 0) ("census-durations.json gives every listed file a non-negative duration ({0} files; negative: {1})" -f $durationEntries.Count, $negative.Count)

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
