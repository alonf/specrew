# specrew-test-home: not-a-writer - runs tests/f198-regression-suite.ps1 with -ListDispatchOrder only, which prints the dispatch order and exits before running any suite, and reads .github/workflows/specrew-ci.yml; runs no Specrew entry point
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# SHARDS LOSE NOTHING (devops/ci-speed). Specrew CI runs the F-198 registry as a matrix of shard jobs, each running
# tests/f198-regression-suite.ps1 -ShardIndex i -ShardCount n. The registry is the honesty bar, so sharding must not
# drop a suite or run one twice. Checked here: for every shard count from 1 to 4, the union of the shards' dispatched
# suites is the registry, each suite in exactly one shard, and the serial-tagged suites stay serial; one shard is the
# unsharded run; the partition does not depend on -MaxParallel and is the same when listed again; a shard that does
# not exist is refused; the price file the split is made from prices only registry suites and names only files that
# exist; and the workflow's matrix runs every shard of the count it passes, each once.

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
$runner = Join-Path $repoRoot 'tests/f198-regression-suite.ps1'
$workflowPath = Join-Path $repoRoot '.github/workflows/specrew-ci.yml'

function Get-DispatchListing {
    param([string[]] $Arguments = @())
    $output = @(& pwsh -NoProfile -NonInteractive -File $runner -ListDispatchOrder @Arguments 2>&1 | ForEach-Object { [string]$_ })
    [pscustomobject]@{
        Exit = $LASTEXITCODE
        Registry = @($output | Where-Object { $_ -match '^REGISTRY (\S.*)$' } | ForEach-Object { $Matches[1] })
        Parallel = @($output | Where-Object { $_ -match '^DISPATCH parallel (\S.*)$' } | ForEach-Object { $Matches[1] })
        Serial = @($output | Where-Object { $_ -match '^DISPATCH serial (\S.*)$' } | ForEach-Object { $Matches[1] })
    }
}

$serialTagged = @(Get-Content -LiteralPath $runner | Where-Object { $_ -match "path\s*=\s*'([^']+)'" -and $_ -match 'serial\s*=\s*\$true' } |
        ForEach-Object { [regex]::Match($_, "path\s*=\s*'([^']+)'").Groups[1].Value })

$whole = Get-DispatchListing
Assert-True ($whole.Exit -eq 0 -and $whole.Registry.Count -ge 100) ("the runner lists its registry without running a suite (exit {0}, {1} suites)" -f $whole.Exit, $whole.Registry.Count)
$registry = @($whole.Registry)

$partitions = @{}
foreach ($count in 1..4) {
    $shards = @(foreach ($index in 1..$count) { Get-DispatchListing -Arguments @('-ShardIndex', [string]$index, '-ShardCount', [string]$count) })
    $badExit = @($shards | Where-Object { $_.Exit -ne 0 -or (($_.Registry -join "`n") -cne ($registry -join "`n")) })
    $union = @($shards | ForEach-Object { @($_.Parallel) + @($_.Serial) })
    $doubled = @($union | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name })
    $missing = @($registry | Where-Object { $union -notcontains $_ })
    $extra = @($union | Where-Object { $registry -notcontains $_ })
    $empty = @($shards | Where-Object { (@($_.Parallel) + @($_.Serial)).Count -eq 0 })
    Assert-True ($registry.Count -gt 0 -and $badExit.Count -eq 0 -and $empty.Count -eq 0 -and $missing.Count -eq 0 -and $extra.Count -eq 0 -and $doubled.Count -eq 0 -and $union.Count -eq $registry.Count) (
        "{0} shard(s): the union of the shards is the registry, each suite in exactly one shard, none empty (registry {1}, dispatched {2}; per shard {3}; missing: {4}; extra: {5}; doubled: {6})" -f
        $count, $registry.Count, $union.Count, (@($shards | ForEach-Object { (@($_.Parallel) + @($_.Serial)).Count }) -join '/'), ($missing -join ', '), ($extra -join ', '), ($doubled -join ', '))
    $serialUnion = @($shards | ForEach-Object { $_.Serial })
    $serialInPool = @($shards | ForEach-Object { $_.Parallel } | Where-Object { $serialTagged -contains $_ })
    Assert-True ($serialTagged.Count -gt 0 -and $serialUnion.Count -eq $serialTagged.Count -and $serialInPool.Count -eq 0 -and @($serialTagged | Where-Object { $serialUnion -notcontains $_ }).Count -eq 0) (
        "{0} shard(s): the {1} serial-tagged suites stay serial across the shards (serial dispatched {2}, in a pool {3})" -f $count, $serialTagged.Count, $serialUnion.Count, $serialInPool.Count)
    $partitions[$count] = @($shards | ForEach-Object { ((@($_.Parallel) + @($_.Serial)) | Sort-Object) -join '|' }) -join "`n"
}

$one = Get-DispatchListing -Arguments @('-ShardIndex', '1', '-ShardCount', '1')
Assert-True ($one.Parallel.Count -gt 0 -and (($one.Parallel + $one.Serial) -join "`n") -ceq (($whole.Parallel + $whole.Serial) -join "`n")) 'shard 1 of 1 dispatches exactly what the unsharded run dispatches, in the same order'

$threeAgain = @(foreach ($index in 1..3) { Get-DispatchListing -Arguments @('-ShardIndex', [string]$index, '-ShardCount', '3', '-MaxParallel', '2') })
$threeAgainKey = @($threeAgain | ForEach-Object { ((@($_.Parallel) + @($_.Serial)) | Sort-Object) -join '|' }) -join "`n"
Assert-True ($partitions[3].Length -gt 0 -and $threeAgainKey -ceq $partitions[3]) 'the partition into 3 shards is the same when listed again with another -MaxParallel'

$beyond = Get-DispatchListing -Arguments @('-ShardIndex', '4', '-ShardCount', '3')
Assert-True ($beyond.Exit -ne 0 -and $beyond.Parallel.Count -eq 0 -and $beyond.Serial.Count -eq 0) ("shard 4 of 3 is refused and dispatches nothing (exit {0})" -f $beyond.Exit)

# The prices the split is made from: tests/support/f198-registry-durations.json prices registry suites only, and every
# file its purpose names is in this tree. A price for a suite the registry does not run moves no shard, and a named
# file that is not here sends the next reader to nothing; both mean the file was copied from another tree unchecked.
$durationsPath = Join-Path $repoRoot 'tests/support/f198-registry-durations.json'
$durations = Get-Content -LiteralPath $durationsPath -Raw | ConvertFrom-Json
$priced = @($durations.suites.PSObject.Properties | ForEach-Object { $_.Name })
$unregistered = @($priced | Where-Object { $registry -notcontains $_ })
Assert-True ($priced.Count -gt 0 -and $unregistered.Count -eq 0) ("the price file prices only registry suites ({0} priced; not in the registry: {1})" -f $priced.Count, ($unregistered -join ', '))
$named = @([regex]::Matches([string]$durations.purpose, '[A-Za-z0-9_.-]+(?:/[A-Za-z0-9_.-]+)+\.(?:ps1|json|ya?ml|md)') | ForEach-Object { $_.Value } | Sort-Object -Unique)
$absent = @($named | Where-Object { -not (Test-Path -LiteralPath (Join-Path $repoRoot $_) -PathType Leaf) })
Assert-True ($absent.Count -eq 0) ("every file the price file's purpose names is in this tree (named: {0}; absent: {1})" -f ($named -join ', '), ($absent -join ', '))

# The workflow: the one job that runs the registry is a matrix over shard 1..N, each once, passes its own index and
# the matrix size as the count, keeps every shard running when another fails, uploads one timing record per shard, and
# is needed by the required "Deterministic gate" job.
$workflow = Get-Content -LiteralPath $workflowPath -Raw
$jobMatches = [regex]::Matches($workflow, '(?ms)^  (?<key>[A-Za-z0-9_-]+):\s*\r?\n(?<body>.*?)(?=^  [A-Za-z0-9_-]+:\s*\r?$|\z)')
$jobs = @{}
foreach ($match in $jobMatches) { $jobs[$match.Groups['key'].Value] = $match.Groups['body'].Value }
$registryJobs = @($jobs.Keys | Where-Object { $jobs[$_] -match 'tests/f198-regression-suite\.ps1' } | Sort-Object)
Assert-True ($registryJobs.Count -eq 1) ("exactly one Specrew CI job runs the registry (found: {0})" -f ($registryJobs -join ', '))
if ($registryJobs.Count -eq 1) {
    $body = $jobs[$registryJobs[0]]
    $matrixMatch = [regex]::Match($body, '(?m)^    strategy:\s*\r?\n(?<strategy>(?:^      .*\r?\n|^\s*\r?\n)+)')
    $strategy = if ($matrixMatch.Success) { $matrixMatch.Groups['strategy'].Value } else { '' }
    $matrixKeys = @([regex]::Matches($strategy, '(?m)^        (?<k>[A-Za-z0-9_-]+):') | ForEach-Object { $_.Groups['k'].Value })
    $shardList = [regex]::Match($strategy, '(?m)^        shard:\s*\[(?<list>[^\]]*)\]\s*$')
    $shardValues = @(if ($shardList.Success) { $shardList.Groups['list'].Value -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ } })
    $expected = @(if ($shardValues.Count) { 1..$shardValues.Count | ForEach-Object { [string]$_ } })
    Assert-True ($shardValues.Count -ge 2 -and (($shardValues -join ',') -ceq ($expected -join ',')) -and $matrixKeys.Count -eq 1 -and $matrixKeys[0] -ceq 'shard') (
        "the registry job's matrix is shard 1..N, each once, and nothing else (shard: [{0}]; matrix keys: {1})" -f ($shardValues -join ', '), ($matrixKeys -join ', '))
    Assert-True ($strategy -match '(?m)^      fail-fast:\s*false\s*$') 'a failing shard does not cancel the other shards (fail-fast: false)'
    $runLines = @([regex]::Matches($body, '(?m)^\s*run:.*tests/f198-regression-suite\.ps1.*$') | ForEach-Object { $_.Value })
    Assert-True ($runLines.Count -eq 1 -and $runLines[0] -match '-ShardIndex \$\{\{ matrix\.shard \}\}' -and $runLines[0] -match '-ShardCount \$\{\{ strategy\.job-total \}\}') (
        "the registry step runs the matrix's shard of the matrix's size (-ShardIndex matrix.shard -ShardCount strategy.job-total; run lines: {0})" -f $runLines.Count)
    Assert-True ($body -match '(?m)^\s*name:\s*f198-registry-timing-shard-\$\{\{ matrix\.shard \}\}\s*$') 'each shard uploads its own timing record (f198-registry-timing-shard-<n>)'
    $gate = @($jobs.Keys | Where-Object { $jobs[$_] -match '(?m)^    name:\s*Deterministic gate\s*$' })
    $needs = if ($gate.Count -eq 1) { [regex]::Match($jobs[$gate[0]], '(?m)^    needs:\s*\[(?<list>[^\]]*)\]') } else { $null }
    $needed = @(if ($null -ne $needs -and $needs.Success) { $needs.Groups['list'].Value -split ',' | ForEach-Object { $_.Trim() } })
    Assert-True ($gate.Count -eq 1 -and $needed -contains $registryJobs[0]) ("the required Deterministic gate job needs the registry job '{0}', so every shard reaches the required check" -f $registryJobs[0])
}

if ($script:Failures.Count -gt 0) {
    Write-Host ("f198-registry-shards: {0} check(s) failed." -f $script:Failures.Count) -ForegroundColor Red
    exit 1
}
Write-Host 'f198-registry-shards: all checks passed.' -ForegroundColor Green
exit 0
