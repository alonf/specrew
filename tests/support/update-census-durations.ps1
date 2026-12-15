# specrew-test-home: not-a-writer - reads GitHub run metadata and artifacts with gh into a temp folder it creates and removes; writes only tests/support/census-durations.json
#requires -Version 7.0
<#
Builds tests/support/census-durations.json, the measured per-file durations the release census partitions on
(tests/full-powershell-test-sweep.ps1, devops/ci-speed W7), from the per-shard timing artifacts of publish-module.yml
runs.

HONEST BY CONSTRUCTION: it refuses a run that did not conclude success, a run whose census shards are not all present
and green, and a timing record with any file that did not pass. A red or timed-out run measures the failure, not the
file. The output names every run it was built from (id, head commit, conclusion), and each file's value is the median
of its measured seconds over those runs.

Usage: pwsh -File tests/support/update-census-durations.ps1 -RunId <id>[,<id>...] [-Repository <owner/name>]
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
if ([string]::IsNullOrWhiteSpace($OutPath)) { $OutPath = Join-Path $repoRoot 'tests/support/census-durations.json' }

$repoArgs = if ([string]::IsNullOrWhiteSpace($Repository)) { @() } else { @('--repo', $Repository) }
$secondsByPath = @{}
$builtFrom = [Collections.Generic.List[object]]::new()
$work = Join-Path ([IO.Path]::GetTempPath()) ('census-durations-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
try {
    foreach ($id in $RunId) {
        $run = & gh run view $id @repoArgs --json conclusion,headSha,workflowName,jobs | ConvertFrom-Json
        if ($LASTEXITCODE -ne 0) { throw "gh could not read run $id." }
        if ($run.workflowName -cne 'Publish Specrew module') { throw "Run $id is '$($run.workflowName)', not the publish workflow that runs the census." }
        if ($run.conclusion -cne 'success') { throw "Run $id concluded '$($run.conclusion)'. Only a green run measures the files; a red or timed-out run measures the failure." }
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
            foreach ($file in $record.files) {
                if (-not $secondsByPath.ContainsKey($file.path)) { $secondsByPath[$file.path] = [Collections.Generic.List[double]]::new() }
                $secondsByPath[$file.path].Add([double]$file.seconds)
            }
        }
        $builtFrom.Add([ordered]@{ run_id = $id; head_sha = $run.headSha; conclusion = $run.conclusion; shards = $records.Count })
    }
}
finally {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}

$files = [ordered]@{}
foreach ($path in @($secondsByPath.Keys | Sort-Object { $_ } -CaseSensitive)) {
    $values = @($secondsByPath[$path] | Sort-Object)
    $middle = [int][math]::Floor($values.Count / 2)
    $median = if ($values.Count % 2 -eq 1) { $values[$middle] } else { ($values[$middle - 1] + $values[$middle]) / 2 }
    $files[$path] = [math]::Round($median, 1)
}
$document = [ordered]@{
    purpose = 'Measured seconds per census file, the input of the release census partition (tests/full-powershell-test-sweep.ps1). Built by tests/support/update-census-durations.ps1 from green runs only; a file not listed is priced by the sweep''s model.'
    statistic = 'median over built_from'
    built_from = @($builtFrom)
    files = $files
}
[IO.File]::WriteAllText($OutPath, (($document | ConvertTo-Json -Depth 5) + "`n"), [Text.UTF8Encoding]::new($false))
Write-Host ("census-durations: {0} files from {1} run(s): {2}" -f $files.Count, $builtFrom.Count, (@($builtFrom | ForEach-Object { $_.run_id }) -join ', '))
