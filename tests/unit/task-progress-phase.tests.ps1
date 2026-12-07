#requires -Version 7.0
# specrew-test-home: not-a-writer - calls the task-progress writers and the iteration state-truth check on fixture projects in temp folders; runs no Specrew entry point and no process
#
# Feature 207 T005 (E13, FR-014, FR-015).
#   FR-014: a write of task progress MUST NOT change a finished iteration's state, whatever the task ids, and MUST NOT
#           invent a phase.
#   FR-015: the phase a plan sync writes MUST pass its own state check; a refusal caused by a file under a name the
#           check reserves for evidence MUST say that the name is the cause.
#
# Measured before the fix: the state writer wrote "Current Phase: before-implement" (or "review-signoff") where
# state.md had no phase (this iteration's own DRIFT-003); a sync of a complete iteration whose plan task ids differ
# from tasks.md's rewrote it to "not-started"; the state check counted "plan" as a phase that implies progress, so a
# scaffolded iteration at the plan phase was refused; and a planning file named like evidence (dashboard.md) was
# refused as "evidence artifacts exist", which does not say the name alone is the cause.
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:AssertionCount = 0
$script:Failures = [Collections.Generic.List[string]]::new()
function Assert-True {
    param([bool] $Condition, [string] $Message)
    $script:AssertionCount++
    if (-not $Condition) { $script:Failures.Add($Message); Write-Host "FAIL: $Message" -ForegroundColor Red; return }
    Write-Host "PASS: $Message" -ForegroundColor Green
}

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
. (Join-Path $repoRoot 'scripts/internal/task-progress.ps1')
. (Join-Path $repoRoot 'scripts/internal/sync-boundary-state.ps1')

$work = Join-Path ([IO.Path]::GetTempPath()) ('f207-t005-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$feature = '001-fixture'
$utf8 = [Text.UTF8Encoding]::new($false)

function Initialize-PhaseFixture {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][AllowEmptyString()][string[]]$StateLines,
        [string[]]$PlanIds = @('T001', 'T002'),
        [switch]$WithLedger,
        [string[]]$ExtraFiles = @()
    )
    $root = Join-Path $work $Name
    $featureDir = Join-Path $root "specs/$feature"
    $iter = Join-Path $featureDir 'iterations/001'
    [IO.Directory]::CreateDirectory($iter) | Out-Null
    [IO.File]::WriteAllText((Join-Path $featureDir 'spec.md'), "# Fixture`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $featureDir 'tasks.md'), "# Tasks`n`n- [ ] T001 Build the engine`n- [ ] T002 Wire the adapter`n", $utf8)
    $rows = @(for ($i = 0; $i -lt $PlanIds.Count; $i++) { '| {0} | Task {1} | FR-00{1} | US1 | 1 | Implementer | planned |' -f $PlanIds[$i], ($i + 1) })
    [IO.File]::WriteAllText((Join-Path $iter 'plan.md'), ((@('# Iteration Plan: 001', '', '**Status**: executing', '', '## Tasks', '', '| Task | Title | Requirement | Story | Effort | Owner | Status |', '| --- | --- | --- | --- | --- | --- | --- |') + $rows) -join "`n") + "`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $iter 'state.md'), (($StateLines -join "`n") + "`n"), $utf8)
    if ($WithLedger) {
        $ledger = @('schema: "v1"', "feature: `"$feature`"", 'iteration: "001"', 'updated_at: "2026-12-01T00:00:00Z"', 'tasks:')
        for ($i = 0; $i -lt $PlanIds.Count; $i++) {
            $ledger += @(('  {0}:' -f $PlanIds[$i]), ('    title: "Task {0}"' -f ($i + 1)), '    status: "pending"', '    started_at: ""', '    completed_at: ""', '    blocked_reason: ""')
        }
        [IO.File]::WriteAllText((Join-Path $iter 'tasks-progress.yml'), (($ledger -join "`n") + "`n"), $utf8)
    }
    foreach ($extra in $ExtraFiles) { [IO.File]::WriteAllText((Join-Path $iter $extra), "# A planning note saved under this name`n", $utf8) }
    return [pscustomobject]@{ Root = $root; Iteration = $iter; State = (Join-Path $iter 'state.md') }
}

function Get-FileHashMap([string]$Root) {
    $map = [ordered]@{}
    foreach ($f in @(Get-ChildItem -LiteralPath $Root -Recurse -File -Force | Sort-Object FullName)) { $map[[IO.Path]::GetRelativePath($Root, $f.FullName).Replace('\', '/')] = (Get-FileHash -LiteralPath $f.FullName).Hash }
    return $map
}
function Get-ChangedFileList($Before, $After) {
    $out = @(foreach ($k in $After.Keys) { if (-not $Before.Contains($k)) { "added $k" } elseif ($Before[$k] -cne $After[$k]) { "changed $k" } })
    $out += @(foreach ($k in $Before.Keys) { if (-not $After.Contains($k)) { "removed $k" } })
    return $out
}

try {
    Write-Host 'Case 1: a state.md with no phase gets none from a task status change'
    $p = Initialize-PhaseFixture -Name 'no-phase' -WithLedger -StateLines @('# Iteration State: 001', '', '**Schema**: v2', '**Iteration Status**: executing', '**Updated**: 2026-12-01T00:00:00Z')
    $null = Set-TaskStatus -ProjectRoot $p.Root -FeatureRef $feature -IterationNumber '001' -TaskId 'T001' -Status 'in-progress'
    $state = [IO.File]::ReadAllText($p.State)
    Assert-True ($state -match '\*\*In Progress\*\*:\s*T001') 'no-phase: the status change was written (In Progress: T001)'
    Assert-True ($state -notmatch '\*\*Current Phase\*\*') ("no-phase: no Current Phase is invented (state.md says: {0})" -f (@($state -split "`n" | Where-Object { $_ -match 'Current Phase' }) -join ' | '))

    Write-Host 'Case 2: completing every task invents no review-signoff phase either'
    $null = Set-TaskStatus -ProjectRoot $p.Root -FeatureRef $feature -IterationNumber '001' -TaskId 'T001' -Status 'done'
    $null = Set-TaskStatus -ProjectRoot $p.Root -FeatureRef $feature -IterationNumber '001' -TaskId 'T002' -Status 'done'
    $state = [IO.File]::ReadAllText($p.State)
    Assert-True ($state -match '\*\*Iteration Status\*\*:\s*ready-for-review') 'all-done: the derived status is written (ready-for-review)'
    Assert-True ($state -notmatch '\*\*Current Phase\*\*') ("all-done: still no Current Phase (state.md says: {0})" -f (@($state -split "`n" | Where-Object { $_ -match 'Current Phase' }) -join ' | '))

    Write-Host 'Case 3: a canonical phase already there is kept as it is'
    $p = Initialize-PhaseFixture -Name 'kept-phase' -WithLedger -StateLines @('# Iteration State: 001', '', '**Schema**: v2', '**Current Phase**: before-implement', '**Iteration Status**: executing')
    $null = Set-TaskStatus -ProjectRoot $p.Root -FeatureRef $feature -IterationNumber '001' -TaskId 'T002' -Status 'in-progress'
    Assert-True ([IO.File]::ReadAllText($p.State) -match '\*\*Current Phase\*\*:\s*before-implement') 'kept-phase: Current Phase stays before-implement'

    Write-Host 'Case 4: a sync of a complete iteration whose plan ids differ from tasks.md changes nothing'
    $p = Initialize-PhaseFixture -Name 'finished' -PlanIds @('T-001', 'T-002') -StateLines @('# Iteration State: 001', '', '**Schema**: v2', '**Current Phase**: iteration-closeout', '**Iteration Status**: complete', '**Last Completed Task**: T-002', '**Tasks Remaining**: (none)', '**In Progress**: (none)', '**Updated**: 2026-12-01T00:00:00Z')
    $before = Get-FileHashMap $p.Root
    $null = Sync-IterationTaskProgress -ProjectRoot $p.Root -FeatureRef $feature -IterationNumber '001'
    $changes = @(Get-ChangedFileList $before (Get-FileHashMap $p.Root))
    Assert-True ([IO.File]::ReadAllText($p.State) -match '\*\*Iteration Status\*\*:\s*complete') ("finished: Iteration Status stays complete (state.md says: {0})" -f (@([IO.File]::ReadAllText($p.State) -split "`n" | Where-Object { $_ -match 'Iteration Status' }) -join ' | '))
    Assert-True ($changes.Count -eq 0) ("finished: no file changes or is added (changed: {0})" -f ($changes -join ', '))

    Write-Host 'Case 5: the phase a plan sync writes passes the state check'
    $p = Initialize-PhaseFixture -Name 'plan-phase' -StateLines @('# Iteration State: 001', '', '**Schema**: v2', '**Current Phase**: plan', '**Iteration Status**: planning', '**Last Completed Task**: (none)', '**Tasks Remaining**: T001, T002', '**In Progress**: (none)', '', '## Execution Summary', '', '- Execution has not started yet.')
    $issues = @(Get-SpecrewIterationStateTruthIssues -ProjectRoot $p.Root -FeatureRef $feature -FeaturePath (Join-Path $p.Root "specs/$feature") -IterationNumber '001')
    Assert-True ($issues.Count -eq 0) ("plan-phase: no state-truth issue (got: {0})" -f ($issues -join ' | '))

    Write-Host 'Case 6: a planning file under a reserved evidence name is named as the cause'
    $p = Initialize-PhaseFixture -Name 'note-file' -ExtraFiles @('dashboard.md') -StateLines @('# Iteration State: 001', '', '**Schema**: v2', '**Current Phase**: plan', '**Iteration Status**: planning', '**Last Completed Task**: (none)', '**Tasks Remaining**: T001, T002', '**In Progress**: (none)', '', '## Execution Summary', '', '- Execution has not started yet.')
    $issues = @(Get-SpecrewIterationStateTruthIssues -ProjectRoot $p.Root -FeatureRef $feature -FeaturePath (Join-Path $p.Root "specs/$feature") -IterationNumber '001')
    $text = $issues -join ' | '
    Assert-True ($issues.Count -ge 1) 'reserved-name: the check still refuses (the file is there)'
    Assert-True ($text -match 'dashboard\.md' -and $text -match '(?i)reserved') ("reserved-name: the refusal names dashboard.md and says the name is reserved (got: {0})" -f $text)
    Assert-True ($text -match '(?i)\bname\b.*\bcause\b|\bcause\b.*\bname\b|only because of (its|the) name') ("reserved-name: the refusal says the name alone is the cause (got: {0})" -f $text)
}
finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($script:Failures.Count -gt 0) {
    Write-Host ("task-progress phase: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
Write-Host ("task-progress phase: all {0} assertions pass" -f $script:AssertionCount) -ForegroundColor Green
exit 0
