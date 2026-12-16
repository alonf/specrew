# specrew-test-home: not-a-writer - reads GitHub run metadata and artifacts with gh into a temp folder it creates and removes; writes only tests/support/census-durations.json
#requires -Version 7.0
<#
Builds tests/support/census-durations.json, the measured per-file durations the release census starts its files by,
longest first (tests/full-powershell-test-sweep.ps1, devops/ci-speed), from the per-shard timing artifacts of
publish-module.yml runs.

HONEST BY CONSTRUCTION: it refuses a run that did not conclude success, a run whose census shards are not all present
and green, and a timing record with any file that did not pass. A red or timed-out run measures the failure, not the
file. It also refuses a run that was rerun: its artifacts mix attempts. The output names every run it was built from
(id, head commit, conclusion).

RUNNER SPEED IS TAKEN OUT. Hosted runners differ: on one commit, with the same files in the same order, a shard took up
to 1.6 times as long on another runner, nearly every file slower by a similar ratio (dry-run-evidence.md). Raw seconds
would therefore price a file by the runner it landed on. The model is seconds = file cost x shard-run factor, fitted
by alternating medians of the logarithms; the factors are scaled to a median of 1 and written beside each run. One run
cannot separate a slow file from a slow runner, because each file ran once on one runner, so at least two are needed.

Usage, in a PowerShell session (pwsh -File would pass the list as one string):
  ./tests/support/update-census-durations.ps1 -RunId <id>,<id>[,<id>...] [-Repository <owner/name>]
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][long[]]$RunId,
    # Empty: gh's own repository for this checkout.
    [string]$Repository,
    [string]$OutPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
if (@($RunId | Sort-Object -Unique).Count -lt 2) { throw 'Name at least two different runs: one run cannot separate a slow file from a slow runner.' }
if ([string]::IsNullOrWhiteSpace($OutPath)) { $OutPath = Join-Path $repoRoot 'tests/support/census-durations.json' }

$repoArgs = if ([string]::IsNullOrWhiteSpace($Repository)) { @() } else { @('--repo', $Repository) }
# One entry per shard run: its label, its run and shard, and the natural logarithm of each file's seconds.
$shardRuns = [Collections.Generic.List[object]]::new()
$builtFrom = [Collections.Generic.List[object]]::new()
$work = Join-Path ([IO.Path]::GetTempPath()) ('census-durations-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
try {
    foreach ($id in $RunId) {
        $run = & gh run view $id @repoArgs --json conclusion,headSha,workflowName,jobs,attempt | ConvertFrom-Json
        if ($LASTEXITCODE -ne 0) { throw "gh could not read run $id." }
        if ($run.workflowName -cne 'Publish Specrew module') { throw "Run $id is '$($run.workflowName)', not the publish workflow that runs the census." }
        if ($run.conclusion -cne 'success') { throw "Run $id concluded '$($run.conclusion)'. Only a green run measures the files; a red or timed-out run measures the failure." }
        if ([int]$run.attempt -ne 1) { throw "Run $id is at attempt $($run.attempt). Its timing artifacts mix attempts; use a run that was green at once." }
        $censusJobs = @($run.jobs | Where-Object { $_.name -like 'full-test-census*' })
        if ($censusJobs.Count -eq 0 -or @($censusJobs | Where-Object { $_.conclusion -cne 'success' }).Count -gt 0) {
            throw "Run $id has no census jobs or a census job that is not green ($(@($censusJobs | ForEach-Object { '{0}={1}' -f $_.name, $_.conclusion }) -join ', '))."
        }
        $runDir = Join-Path $work ([string]$id)
        $null = New-Item -ItemType Directory -Path $runDir -Force
        & gh run download $id @repoArgs --dir $runDir --pattern 'full-test-census-timings-shard-*'
        if ($LASTEXITCODE -ne 0) { throw "gh could not download the timing artifacts of run $id." }
        $records = @(Get-ChildItem -LiteralPath $runDir -Recurse -File -Filter 'specrew-full-sweep-timings.json' | ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw | ConvertFrom-Json })
        $shardCount = @($records | ForEach-Object { $_.shard_count } | Sort-Object -Unique)
        if ($records.Count -eq 0 -or $shardCount.Count -ne 1 -or $records.Count -ne [int]$shardCount[0] -or
            @($records | ForEach-Object { $_.shard_index } | Sort-Object -Unique).Count -ne $records.Count) {
            throw "Run $id does not carry one timing record per shard ($($records.Count) records; shard counts: $($shardCount -join ','))."
        }
        foreach ($record in $records) {
            $notPassed = @($record.files | Where-Object { $_.status -cne 'passed' })
            if ($notPassed.Count -gt 0) { throw "Run $id shard $($record.shard_index) recorded files that did not pass: $(@($notPassed | ForEach-Object { $_.path }) -join ', ')." }
            $logs = @{}
            foreach ($file in $record.files) { $logs[[string]$file.path] = [math]::Log([math]::Max([double]$file.seconds, 0.1)) }
            $shardRuns.Add([pscustomobject]@{ run_id = $id; shard = [int]$record.shard_index; logs = $logs; factor = 0.0 })
        }
        $builtFrom.Add([ordered]@{ run_id = $id; head_sha = $run.headSha; conclusion = $run.conclusion; shards = $records.Count; runner_factors = [ordered]@{} })
    }
}
finally {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}

function Get-Median {
    param([Parameter(Mandatory)][double[]]$Values)
    $sorted = [double[]]@($Values | Sort-Object)
    $middle = [int][math]::Floor($sorted.Count / 2)
    if ($sorted.Count % 2 -eq 1) { return $sorted[$middle] }
    return ($sorted[$middle - 1] + $sorted[$middle]) / 2
}

# The fit. A file under 5 seconds is mostly process start and a file seen once says nothing about a runner, so neither
# sets a factor; both still get a cost. A fixed number of rounds keeps the output a function of the inputs.
$seenIn = @{}
foreach ($shardRun in $shardRuns) { foreach ($path in $shardRun.logs.Keys) { $seenIn[$path] = 1 + [int]$seenIn[$path] } }
$cost = @{}
for ($round = 0; $round -lt 60; $round++) {
    $adjusted = @{}
    foreach ($shardRun in $shardRuns) {
        foreach ($path in $shardRun.logs.Keys) {
            if (-not $adjusted.ContainsKey($path)) { $adjusted[$path] = [Collections.Generic.List[double]]::new() }
            $adjusted[$path].Add($shardRun.logs[$path] - $shardRun.factor)
        }
    }
    foreach ($path in $adjusted.Keys) { $cost[$path] = Get-Median -Values $adjusted[$path].ToArray() }
    if ($round -eq 59) { break }
    foreach ($shardRun in $shardRuns) {
        $ratios = [double[]]@(foreach ($path in $shardRun.logs.Keys) {
                if ($seenIn[$path] -ge 2 -and $shardRun.logs[$path] -ge [math]::Log(5)) { $shardRun.logs[$path] - $cost[$path] }
            })
        if ($ratios.Count -lt 10) { throw "Run $($shardRun.run_id) shard $($shardRun.shard) shares only $($ratios.Count) file(s) of 5 s or more with the other runs, too few to estimate its runner's speed." }
        $shardRun.factor = Get-Median -Values $ratios
    }
    $centre = Get-Median -Values ([double[]]@($shardRuns | ForEach-Object { $_.factor }))
    foreach ($shardRun in $shardRuns) { $shardRun.factor -= $centre }
}
foreach ($entry in $builtFrom) {
    foreach ($shardRun in @($shardRuns | Where-Object { $_.run_id -eq $entry.run_id } | Sort-Object shard)) {
        $entry.runner_factors["shard_$($shardRun.shard)"] = [math]::Round([math]::Exp($shardRun.factor), 2)
    }
}

$files = [ordered]@{}
foreach ($path in @($cost.Keys | Sort-Object { $_ } -CaseSensitive)) { $files[$path] = [math]::Round([math]::Exp($cost[$path]), 1) }
$document = [ordered]@{
    purpose = 'Measured seconds per census file, the start order of the release census, longest first (tests/full-powershell-test-sweep.ps1), with each runner''s speed taken out. Built by tests/support/update-census-durations.ps1 from green runs only; a file not listed is priced by the sweep''s model.'
    statistic = 'file cost at the median runner speed: median over built_from of seconds / runner factor'
    built_from = @($builtFrom)
    files = $files
}
[IO.File]::WriteAllText($OutPath, (($document | ConvertTo-Json -Depth 5) + "`n"), [Text.UTF8Encoding]::new($false))
Write-Host ("census-durations: {0} files from {1} run(s): {2}" -f $files.Count, $builtFrom.Count, (@($builtFrom | ForEach-Object { $_.run_id }) -join ', '))
