# specrew-test-home: not-a-writer - reads registry timing records (local files, or a Specrew CI run's artifact through gh into a temp folder it creates and removes); writes only tests/support/f198-registry-durations.json
#requires -Version 7.0
<#
Builds tests/support/f198-registry-durations.json, the measured per-suite durations the F-198 registry dispatches on,
longest first (tests/f198-regression-suite.ps1, devops/ci-speed). Inputs are the registry's own -TimingOutputPath
records: local files (-TimingRecord, each with the commit it ran on, -RecordCommit, same order), or Specrew CI runs
(-RunId), whose Deterministic gate uploads the record as the artifact f198-registry-timing, or, since the registry runs
in shards, one record per shard as f198-registry-timing-shard-<n>. A sharded run counts only when every shard's record
is there, each once, with no suite in two of them; its records are merged into one record of the whole registry.

HONEST BY CONSTRUCTION: it refuses a record with a failed suite or a suite that did not pass, and a CI run that did not
conclude success. A red run measures the failure, not the suite. The output names every run it was built from, and
each suite's value is the median of its measured seconds over those runs.

Usage:
  pwsh -File tests/support/update-registry-durations.ps1 -RunId <id>[,<id>...] [-Repository <owner/name>]
  pwsh -File tests/support/update-registry-durations.ps1 -TimingRecord <file>[,...] -RecordCommit <sha>[,...]
#>
[CmdletBinding()]
param(
    [long[]]$RunId = @(),
    [string[]]$TimingRecord = @(),
    [string[]]$RecordCommit = @(),
    # Empty: gh's own repository for this checkout.
    [string]$Repository,
    [string]$OutPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
if ([string]::IsNullOrWhiteSpace($OutPath)) { $OutPath = Join-Path $repoRoot 'tests/support/f198-registry-durations.json' }
if ($RunId.Count -eq 0 -and $TimingRecord.Count -eq 0) { throw 'Name at least one -RunId or -TimingRecord.' }
if ($TimingRecord.Count -ne $RecordCommit.Count) { throw 'Give one -RecordCommit for each -TimingRecord, in the same order.' }
$repoArgs = if ([string]::IsNullOrWhiteSpace($Repository)) { @() } else { @('--repo', $Repository) }

$secondsByPath = @{}
$builtFrom = [Collections.Generic.List[object]]::new()
# ConvertFrom-Json turns an ISO time into a local DateTime; write it back as ISO UTC so the file never depends on the
# machine's time zone.
function Format-RecordTime {
    param($Value)
    if ($Value -is [datetime]) { return $Value.ToUniversalTime().ToString('o') }
    if ($Value -is [DateTimeOffset]) { return $Value.UtcDateTime.ToString('o') }
    return [string]$Value
}
function Get-RecordShard {
    param([Parameter(Mandatory)]$Record)
    $index = if ($null -ne $Record.PSObject.Properties['shard_index']) { [int]$Record.shard_index } else { 1 }
    $count = if ($null -ne $Record.PSObject.Properties['shard_count']) { [int]$Record.shard_count } else { 1 }
    return [pscustomobject]@{ Index = $index; Count = $count }
}
# One record of the whole registry from a run's records: the record itself when the run was not sharded, else every
# shard's record, each once, merged. A missing, repeated or extra shard, or a suite in two shards, is refused.
function Merge-ShardRecords {
    param([Parameter(Mandatory)][object[]]$Records, [Parameter(Mandatory)][string]$Label)
    $shards = @($Records | ForEach-Object { Get-RecordShard -Record $_ })
    $count = $shards[0].Count
    if (@($shards | Where-Object { $_.Count -ne $count }).Count -gt 0) { throw "$Label has timing records from different shard counts." }
    $indices = @($shards | ForEach-Object { $_.Index } | Sort-Object)
    $expected = @(1..$count)
    if ($Records.Count -ne $count -or (($indices -join ',') -cne ($expected -join ','))) {
        throw "$Label has the timing records of shards $($indices -join ', ') of $count, not every shard once."
    }
    if ($count -eq 1) { return $Records[0] }
    $suites = @($Records | ForEach-Object { $_.suites })
    $doubled = @($suites | Group-Object path | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name })
    if ($doubled.Count -gt 0) { throw "$Label ran suites in two shards: $($doubled -join ', ')." }
    $first = @($Records | Sort-Object { [string]$_.started_at })[0]
    return [pscustomobject]@{
        mode = $first.mode
        max_parallel = $first.max_parallel
        started_at = $first.started_at
        suite_count = (@($Records | ForEach-Object { [int]$_.suite_count }) | Measure-Object -Sum).Sum
        failed_count = (@($Records | ForEach-Object { [int]$_.failed_count }) | Measure-Object -Sum).Sum
        shard_count = $count
        suites = $suites
    }
}
function Add-TimingRecord {
    param([Parameter(Mandatory)]$Record, [Parameter(Mandatory)][string]$Label)
    if ([int]$Record.failed_count -ne 0) { throw "$Label recorded $($Record.failed_count) failed suite(s). Only a green run measures the suites." }
    $notPassed = @($Record.suites | Where-Object { $_.status -cne 'passed' })
    if ($notPassed.Count -gt 0) { throw "$Label recorded suites that did not pass: $(@($notPassed | ForEach-Object { $_.path }) -join ', ')." }
    if (@($Record.suites).Count -ne [int]$Record.suite_count) { throw "$Label lists $(@($Record.suites).Count) suites but says suite_count $($Record.suite_count)." }
    foreach ($suite in $Record.suites) {
        if (-not $secondsByPath.ContainsKey($suite.path)) { $secondsByPath[$suite.path] = [Collections.Generic.List[double]]::new() }
        $secondsByPath[$suite.path].Add([double]$suite.duration_ms / 1000)
    }
}

for ($i = 0; $i -lt $TimingRecord.Count; $i++) {
    $record = Get-Content -LiteralPath $TimingRecord[$i] -Raw | ConvertFrom-Json
    Add-TimingRecord -Record $record -Label ("Timing record {0}" -f (Split-Path -Leaf $TimingRecord[$i]))
    $builtFrom.Add([ordered]@{ source = 'local'; commit = $RecordCommit[$i]; started_at = (Format-RecordTime $record.started_at); mode = $record.mode; max_parallel = $record.max_parallel; suites = [int]$record.suite_count })
}

$work = Join-Path ([IO.Path]::GetTempPath()) ('registry-durations-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
try {
    foreach ($id in $RunId) {
        $run = & gh run view $id @repoArgs --json conclusion,headSha,workflowName | ConvertFrom-Json
        if ($LASTEXITCODE -ne 0) { throw "gh could not read run $id." }
        if ($run.workflowName -cne 'Specrew CI') { throw "Run $id is '$($run.workflowName)', not Specrew CI, whose Deterministic gate runs the registry." }
        if ($run.conclusion -cne 'success') { throw "Run $id concluded '$($run.conclusion)'. Only a green run measures the suites." }
        $runDir = Join-Path $work ([string]$id)
        $null = New-Item -ItemType Directory -Path $runDir -Force
        & gh run download $id @repoArgs --dir $runDir --pattern 'f198-registry-timing*'
        if ($LASTEXITCODE -ne 0) { throw "gh could not download the f198-registry-timing artifacts of run $id." }
        $file = @(Get-ChildItem -LiteralPath $runDir -Recurse -File -Filter '*.json' | Sort-Object FullName)
        if ($file.Count -eq 0) { throw "Run $id has no f198-registry-timing record." }
        $parts = @($file | ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw | ConvertFrom-Json })
        $record = Merge-ShardRecords -Records $parts -Label "Run $id"
        Add-TimingRecord -Record $record -Label "Run $id"
        $builtFrom.Add([ordered]@{ source = 'ci'; run_id = $id; commit = $run.headSha; conclusion = $run.conclusion; started_at = (Format-RecordTime $record.started_at); mode = $record.mode; max_parallel = $record.max_parallel; suites = [int]$record.suite_count; shards = (Get-RecordShard -Record $record).Count })
    }
}
finally {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}

$suites = [ordered]@{}
foreach ($path in @($secondsByPath.Keys | Sort-Object { $_ } -CaseSensitive)) {
    $values = @($secondsByPath[$path] | Sort-Object)
    $middle = [int][math]::Floor($values.Count / 2)
    $median = if ($values.Count % 2 -eq 1) { $values[$middle] } else { ($values[$middle - 1] + $values[$middle]) / 2 }
    $suites[$path] = [math]::Round($median, 1)
}
$document = [ordered]@{
    purpose = 'Measured seconds per F-198 registry suite, the dispatch order of tests/f198-regression-suite.ps1 (longest first). Built by tests/support/update-registry-durations.ps1 from green runs only; a suite not listed gets the runner''s default price.'
    statistic = 'median over built_from'
    built_from = @($builtFrom)
    suites = $suites
}
[IO.File]::WriteAllText($OutPath, (($document | ConvertTo-Json -Depth 5) + "`n"), [Text.UTF8Encoding]::new($false))
Write-Host ("registry-durations: {0} suites from {1} run(s)" -f $suites.Count, $builtFrom.Count)
