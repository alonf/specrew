[CmdletBinding()]
param()

# Feature 207 iteration 002 T004 (FR-062, D-5): a governance check does not fail on the records of a closed
# iteration, whatever the scope of the run.
#
# Before this task only a whole-repository run left closed iterations out. A run scoped to a branch's changes, or
# to a named iteration, judged every iteration it was handed, closed or not. On a long-lived feature branch the
# closed iterations of the same feature are in the branch's changes for as long as the branch lives, so each rule
# added or tightened later was applied to records nobody may edit any more: the seal refuses the edit that would
# satisfy the rule. Three instances were reported from a downstream project, and each has its fixture here:
#   1. a retro rule applied to a sealed iteration's retro.md;
#   2. a closed iteration's hardening rows read as still needing runtime evidence (the review's own preflight runs
#      this check, so the next iteration's review could not start);
#   3. a closed iteration's review record resting on a run that is no longer current.
#
# What must hold, for each of the three:
#   - the scoped run passes, names no failure for the closed iteration, and says it left one closed iteration out;
#   - the same run with -IncludeClosed still judges it and fails with the rule's own words. That is the control
#     that the fixture really breaks the rule, and the proof that the way to validate history on purpose is kept.
# And for the scope itself:
#   - a closed iteration named explicitly is reported as history, by name, and is not judged; -IncludeClosed judges it;
#   - an open iteration in the same scoped run is still judged: the run fails, on the open iteration only.
#
# The fixture is the one tests/integration/validate-governance-changed-only.tests.ps1 uses: this repository's
# .specrew, .squad, .github and .specify folders, and a minimal feature with a closed iteration 001 that passes
# every check for its status and an open iteration 002 that fails for having no state.md.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$script:Failures = 0
$script:Assertions = 0
function Assert-True {
    param([bool]$Condition, [string]$Message)
    $script:Assertions++
    if ($Condition) { Write-Host "  PASS: $Message" -ForegroundColor Green }
    else { $script:Failures++; Write-Host "  FAIL: $Message" -ForegroundColor Red }
}

function Set-ContentUtf8 {
    param([Parameter(Mandatory = $true)][string]$Path, [Parameter(Mandatory = $true)][string]$Content)
    $parent = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $parent)) { $null = New-Item -ItemType Directory -Path $parent -Force }
    [System.IO.File]::WriteAllText($Path, $Content, [System.Text.UTF8Encoding]::new($false))
}

function Invoke-FixtureGit {
    param([Parameter(Mandatory = $true)][string]$Step, [Parameter(Mandatory = $true)][string[]]$Arguments)
    # Every fixture step is checked: a step that fails silently makes every case below measure the wrong thing.
    $output = @(& git @Arguments 2>&1)
    if ($LASTEXITCODE -ne 0) {
        throw ("fixture: {0} failed: {1}" -f $Step, (($output | Where-Object { "$_" -notmatch 'LF will be replaced' }) -join ' | '))
    }
}

$feature = '013-validator-hardening'
$closedIteration = "specs/$feature/iterations/001"
$openIteration = "specs/$feature/iterations/002"

$featureFiles = [ordered]@{
    'iterations/001/plan.md'                   = @'
# Iteration Plan: 001 - Scope fixture

**Schema**: v1
**Status**: complete
**Capacity**: 1/20 story_points
**Started**: 2026-05-12
**Completed**: 2026-05-12

## Effort Model

| Setting | Value |
| --- | --- |
| Effort Unit | story_points |
| Capacity per Iteration | 20 |
| Iteration Bounding | scope |
| Time Limit (hours) | n/a |
| Overcommit Threshold | 1.0 |
| Defer Strategy | manual |
| Calibration Enabled | true |

## Tasks

| Task | Title | Requirement | Story | Effort | Owner | Status | Actual | Verdict |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| T001 | Fixture task | FR-001 | US1 | 1 | Implementer | done | 1 | pass |
'@
    'iterations/001/state.md'                  = @'
# Iteration State: 001

**Schema**: v1
**Last Completed Task**: T001 (Fixture task)
**Tasks Remaining**: none
**In Progress**: none
**Baseline Ref**: commit 0000000 (fixture baseline)
**Updated**: 2026-05-12
**Current Phase**: complete
**Iteration Status**: Closeout validation green; iteration 001 closed
'@
    'iterations/001/drift-log.md'              = @'
# Drift Log: Iteration 001

No drift events recorded.
'@
    'iterations/001/review.md'                 = @'
# Review: Iteration 001

**Overall Verdict**: accepted

## Task Verdicts

| Task | Verdict | Notes |
| --- | --- | --- |
| T001 | pass | Fixture task accepted. |

## Gap Ledger

No known gaps remain.
'@
    'iterations/001/retro.md'                  = @'
# Retrospective: Iteration 001

## Estimation Accuracy

Planned 1, actual 1.

## Drift Summary

No drift.

## Process Notes

None.

## Improvement Actions

None.
'@
    'iterations/001/quality/hardening-gate.md' = @'
# Hardening Gate: Iteration 001

**Schema**: v1
**Gate ID**: `pre-implementation-hardening`
**Iteration Ref**: `specs/013-validator-hardening/iterations/001`
**Overall Verdict**: ready
**Reviewed By**: Fixture Reviewer
**Reviewed At**: 2026-05-12
**Post-Implementation Verification**: review accepted
**Verified At**: 2026-05-12

## Concern Review

| Concern | Category | Status | Evidence Basis | Runtime Evidence Status | Expected Controls | Blocking | Rationale | Approval |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `security-surface` | `security` | `not-applicable` | `not-applicable` | `not-needed` | None. | `false` | Fixture. | - |
| `error-handling-expectations` | `error-handling` | `not-applicable` | `not-applicable` | `not-needed` | None. | `false` | Fixture. | - |
| `retry-idempotency-requirements` | `retry-idempotency` | `not-applicable` | `not-applicable` | `not-needed` | None. | `false` | Fixture. | - |
| `test-integrity-targets` | `test-integrity` | `not-applicable` | `not-applicable` | `not-needed` | None. | `false` | Fixture. | - |
| `operational-resilience-concerns` | `operational` | `not-applicable` | `not-applicable` | `not-needed` | None. | `false` | Fixture. | - |
'@
    'iterations/002/plan.md'                   = @'
# Iteration Plan: 002 - Open invalid fixture

**Schema**: v1
**Status**: executing
**Capacity**: 1/20 story_points
**Started**: 2026-05-13

## Effort Model

| Setting | Value |
| --- | --- |
| Effort Unit | story_points |
| Capacity per Iteration | 20 |
| Iteration Bounding | scope |
| Time Limit (hours) | n/a |
| Overcommit Threshold | 1.0 |
| Defer Strategy | manual |
| Calibration Enabled | true |

## Tasks

| Task | Title | Requirement | Story | Effort | Owner | Status | Actual | Verdict |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| T002 | Fixture task | FR-001 | US1 | 1 | Implementer | in-progress | - | - |
'@
}

function New-SeedFixture {
    param([Parameter(Mandatory = $true)][string]$SeedRoot)

    $null = New-Item -ItemType Directory -Path $SeedRoot -Force
    foreach ($item in @('.specrew', '.squad', '.github', '.specify')) {
        $source = Join-Path $repoRoot $item
        if (Test-Path -LiteralPath $source) { Copy-Item -LiteralPath $source -Destination (Join-Path $SeedRoot $item) -Recurse -Force }
    }
    # This repository's own review store and runtime state belong to another feature; a clean checkout has neither.
    foreach ($relative in @('.specrew/review/authority', '.specrew/runtime')) {
        $copied = Join-Path $SeedRoot $relative
        if (Test-Path -LiteralPath $copied) { Remove-Item -LiteralPath $copied -Recurse -Force }
    }

    # The closed index is this fixture's own: iteration 001 closed, iteration 002 not.
    Set-ContentUtf8 -Path (Join-Path $SeedRoot '.specrew/closed-iterations.yml') -Content (@(
            '# Specrew closed-iteration index (Proposal 085).',
            'closed:',
            "  - feature: $feature",
            '    iteration: 001',
            '    closed_at: 2026-05-12T00:00:00Z',
            ''
        ) -join "`n")

    $featureRoot = Join-Path $SeedRoot "specs/$feature"
    foreach ($relativePath in $featureFiles.Keys) {
        Set-ContentUtf8 -Path (Join-Path $featureRoot $relativePath) -Content $featureFiles[$relativePath]
    }

    $remoteRoot = Join-Path $SeedRoot '.git-remote'
    Invoke-FixtureGit -Step 'git init' -Arguments @('-C', $SeedRoot, 'init', '--quiet')
    Invoke-FixtureGit -Step 'git config user.email' -Arguments @('-C', $SeedRoot, 'config', 'user.email', 'test@specrew.local')
    Invoke-FixtureGit -Step 'git config user.name' -Arguments @('-C', $SeedRoot, 'config', 'user.name', 'Test User')
    Invoke-FixtureGit -Step 'git config core.longpaths' -Arguments @('-C', $SeedRoot, 'config', 'core.longpaths', 'true')
    Invoke-FixtureGit -Step 'git config core.autocrlf' -Arguments @('-C', $SeedRoot, 'config', 'core.autocrlf', 'false')
    Add-Content -LiteralPath (Join-Path $SeedRoot '.git/info/exclude') -Value ([Environment]::NewLine + '.git-remote/' + [Environment]::NewLine)
    Invoke-FixtureGit -Step 'git add -A' -Arguments @('-C', $SeedRoot, 'add', '-A')
    Invoke-FixtureGit -Step 'seed commit' -Arguments @('-C', $SeedRoot, 'commit', '-m', 'Seed validator fixture', '--quiet')
    Invoke-FixtureGit -Step 'git branch -M main' -Arguments @('-C', $SeedRoot, 'branch', '-M', 'main')
    $null = New-Item -ItemType Directory -Path $remoteRoot -Force
    Invoke-FixtureGit -Step 'git init --bare' -Arguments @('-C', $remoteRoot, 'init', '--bare', '--quiet')
    Invoke-FixtureGit -Step 'git remote add origin' -Arguments @('-C', $SeedRoot, 'remote', 'add', 'origin', $remoteRoot)
    Invoke-FixtureGit -Step 'git push -u origin main' -Arguments @('-C', $SeedRoot, 'push', '--quiet', '-u', 'origin', 'main')
    Invoke-FixtureGit -Step 'git checkout -b feature-long-lived' -Arguments @('-C', $SeedRoot, 'checkout', '--quiet', '-b', 'feature-long-lived')
    Invoke-FixtureGit -Step 'git repack' -Arguments @('-C', $SeedRoot, 'repack', '-a', '-d', '-q')
    Invoke-FixtureGit -Step 'origin/main present' -Arguments @('-C', $SeedRoot, 'rev-parse', '--verify', 'refs/remotes/origin/main')
}

function New-Workspace {
    param([Parameter(Mandatory = $true)][string]$WorkspaceName)
    $workspaceRoot = Join-Path $scratchRoot $WorkspaceName
    Copy-Item -LiteralPath $seedRoot -Destination $workspaceRoot -Recurse -Force
    Invoke-FixtureGit -Step "point $WorkspaceName at its own remote" -Arguments @('-C', $workspaceRoot, 'remote', 'set-url', 'origin', (Join-Path $workspaceRoot '.git-remote'))
    return $workspaceRoot
}

function Save-Workspace {
    param([Parameter(Mandatory = $true)][string]$WorkspaceRoot, [Parameter(Mandatory = $true)][string]$Message)
    Invoke-FixtureGit -Step "add ($Message)" -Arguments @('-C', $WorkspaceRoot, 'add', '-A')
    Invoke-FixtureGit -Step "commit ($Message)" -Arguments @('-C', $WorkspaceRoot, 'commit', '-m', $Message, '--quiet')
}

# The three reported instances, each as a change to the closed iteration's records committed on the branch.
function Set-RetroRuleInstance {
    param([Parameter(Mandatory = $true)][string]$WorkspaceRoot)
    $path = Join-Path $WorkspaceRoot "$closedIteration/retro.md"
    $text = [IO.File]::ReadAllText($path)
    $changed = [regex]::Replace($text, '(?s)\r?\n## Improvement Actions.*$', "`n")
    if ($changed -ceq $text) { throw 'fixture: the retro section to remove was not found' }
    Set-ContentUtf8 -Path $path -Content $changed
}

function Set-HardeningRowsInstance {
    param([Parameter(Mandatory = $true)][string]$WorkspaceRoot)
    $path = Join-Path $WorkspaceRoot "$closedIteration/quality/hardening-gate.md"
    $text = [IO.File]::ReadAllText($path)
    $old = '| `security-surface` | `security` | `not-applicable` | `not-applicable` | `not-needed` | None. | `false` | Fixture. | - |'
    $new = '| `security-surface` | `security` | `addressed` | `planning-time-analysis` | `pending-post-implementation` | Input checks. | `true` | Fixture. | - |'
    if (-not $text.Contains($old)) { throw 'fixture: the hardening row to change was not found' }
    Set-ContentUtf8 -Path $path -Content $text.Replace($old, $new)
}

function Set-ReviewEvidenceInstance {
    param([Parameter(Mandatory = $true)][string]$WorkspaceRoot)
    # The record rests on a stored run, and that run's stored result no longer reads current.
    $runId = 'run-20260512-101500000-0123abcd'
    $path = Join-Path $WorkspaceRoot "$closedIteration/review.md"
    Set-ContentUtf8 -Path $path -Content ([IO.File]::ReadAllText($path).TrimEnd() + "`n`n<!-- SPECREW-REVIEW-EVIDENCE: $runId -->`n")
    $result = [ordered]@{ run_id = $runId; completion = 'complete'; verdict = 'pass'; currentness = 'stale'; validation = 'valid' }
    Set-ContentUtf8 -Path (Join-Path $WorkspaceRoot ".specrew/review/authority/campaigns/cmp-$feature-i001/runs/$runId/result.json") -Content (($result | ConvertTo-Json) + "`n")
}

# A closure claim the records do not back: the closed iteration's review is no longer accepted and its retro is gone.
function Set-UnbackedClaimInstance {
    param([Parameter(Mandatory = $true)][string]$WorkspaceRoot)
    $reviewPath = Join-Path $WorkspaceRoot "$closedIteration/review.md"
    $text = [IO.File]::ReadAllText($reviewPath)
    $changed = [regex]::Replace($text, '(?m)^\*\*Overall Verdict\*\*: accepted\s*$', '**Overall Verdict**: changes-requested')
    if ($changed -ceq $text) { throw 'fixture: the review verdict line was not found' }
    Set-ContentUtf8 -Path $reviewPath -Content $changed
    Remove-Item -LiteralPath (Join-Path $WorkspaceRoot "$closedIteration/retro.md") -Force
}

function Invoke-Validator {
    param(
        [Parameter(Mandatory = $true)][string]$ProjectPath,
        [switch]$ChangedOnly,
        [switch]$IncludeClosed,
        [string[]]$IterationPath = @(),
        [AllowNull()][string]$BaseBranch
    )

    # -Command, not -File: a list of named iterations reaches the script as a list only this way.
    $quote = { param($value) "'" + ([string]$value).Replace("'", "''") + "'" }
    $call = '& ' + (& $quote $validatorScriptPath) + ' -ProjectPath ' + (& $quote $ProjectPath)
    if ($ChangedOnly) { $call += ' -ChangedOnly' }
    if ($IncludeClosed) { $call += ' -IncludeClosed' }
    if (@($IterationPath).Count -gt 0) { $call += ' -IterationPath ' + (@($IterationPath | ForEach-Object { & $quote (Join-Path $ProjectPath $_) }) -join ',') }
    $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', ($call + '; exit $LASTEXITCODE'))

    $previousBaseRef = $env:GITHUB_BASE_REF
    $previousVerbose = $env:SPECREW_VALIDATOR_VERBOSE
    try {
        if ([string]::IsNullOrWhiteSpace($BaseBranch)) { Remove-Item Env:GITHUB_BASE_REF -ErrorAction SilentlyContinue } else { $env:GITHUB_BASE_REF = $BaseBranch }
        $env:SPECREW_VALIDATOR_VERBOSE = '1'
        $output = @(& pwsh @arguments 2>&1)
        $exitCode = $LASTEXITCODE
    }
    finally {
        if ($null -eq $previousBaseRef) { Remove-Item Env:GITHUB_BASE_REF -ErrorAction SilentlyContinue } else { $env:GITHUB_BASE_REF = $previousBaseRef }
        if ($null -eq $previousVerbose) { Remove-Item Env:SPECREW_VALIDATOR_VERBOSE -ErrorAction SilentlyContinue } else { $env:SPECREW_VALIDATOR_VERBOSE = $previousVerbose }
    }

    $text = (@($output | ForEach-Object { [string]$_ }) -join "`n")
    return [pscustomobject]@{
        ExitCode    = $exitCode
        Text        = $text
        # A failure line that names the closed iteration, in either path spelling.
        JudgedClosed = ($text -match '(?m)^.*FAIL.*iterations[/\\]001')
        JudgedOpen   = ($text -match '(?m)^.*FAIL.*iterations[/\\]002')
    }
}

function Get-FailureSummary {
    param([Parameter(Mandatory = $true)]$Result)
    $lines = @($Result.Text -split "\r?\n" | Where-Object { $_ -match 'FAIL|\[validator-scope\]' } | Select-Object -First 4 |
            ForEach-Object { $line = $_.Replace($scratchRoot, '<fixture>').Trim(); if ($line.Length -gt 150) { $line.Substring(0, 150) + '...' } else { $line } })
    return ('exit {0}: {1}' -f $Result.ExitCode, ($lines -join ' || '))
}

$repoRoot = (Resolve-Path (Join-Path -Path $PSScriptRoot -ChildPath '../..')).Path
$validatorScriptPath = Join-Path $repoRoot 'extensions/specrew-speckit/scripts/validate-governance.ps1'
$scratchRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('specrew-vg-closed-scope-' + [guid]::NewGuid().ToString('N').Substring(0, 12))
$seedRoot = Join-Path $scratchRoot 'seed'

try {
    New-SeedFixture -SeedRoot $seedRoot

    Write-Host '  --- the fixture: with nothing changed, the closed iteration passes when it is judged on purpose ---'
    $clean = New-Workspace -WorkspaceName 'clean'
    $cleanJudged = Invoke-Validator -ProjectPath $clean -IterationPath @($closedIteration) -IncludeClosed
    Assert-True ($cleanJudged.ExitCode -eq 0 -and -not $cleanJudged.JudgedClosed) ("the fixture: the closed iteration as seeded passes every check for its status ({0})" -f (Get-FailureSummary $cleanJudged))

    $instances = @(
        [pscustomobject]@{ Name = 'a retro rule on a sealed iteration'; Workspace = 'retro-rule'; Stage = { param($w) Set-RetroRuleInstance -WorkspaceRoot $w }; Words = 'retro\.md is missing required section: Improvement Actions'; ChangedOnly = $true }
        [pscustomobject]@{ Name = "a closed iteration's hardening rows"; Workspace = 'hardening-rows'; Stage = { param($w) Set-HardeningRowsInstance -WorkspaceRoot $w }; Words = 'still requires runtime evidence'; ChangedOnly = $false }
        [pscustomobject]@{ Name = "a closed iteration's review record resting on a run that is no longer current"; Workspace = 'review-evidence'; Stage = { param($w) Set-ReviewEvidenceInstance -WorkspaceRoot $w }; Words = 'cannot support a review claim'; ChangedOnly = $true }
    )
    $workspaces = @{}
    foreach ($instance in $instances) {
        $mode = if ($instance.ChangedOnly) { '-ChangedOnly against main' } else { 'no flags, from the project root' }
        Write-Host ("  --- {0} ({1}) ---" -f $instance.Name, $mode)
        $w = New-Workspace -WorkspaceName $instance.Workspace
        $workspaces[$instance.Workspace] = $w
        & $instance.Stage $w
        Save-Workspace -WorkspaceRoot $w -Message ("closed iteration: {0}" -f $instance.Name)

        $scoped = if ($instance.ChangedOnly) { Invoke-Validator -ProjectPath $w -ChangedOnly -BaseBranch 'main' } else { Invoke-Validator -ProjectPath $w }
        Assert-True ($scoped.Text -match '(?m)^\[validator-scope\] (changed-only|auto-scoped) to origin/main\.\.\.HEAD \(1 iterations, ') ("the fixture: the run is scoped to the branch's changes, which hold the closed iteration ({0})" -f (Get-FailureSummary $scoped))
        Assert-True ($scoped.ExitCode -eq 0 -and -not $scoped.JudgedClosed) ("{0}: the scoped run passes and names no failure for the closed iteration ({1})" -f $instance.Name, (Get-FailureSummary $scoped))
        Assert-True ($scoped.Text -match '(?m)^\[validator-scope\] closed-iteration filter: 1 closed iterations skipped \(use -IncludeClosed to validate them\)') ("{0}: the scoped run says it left one closed iteration out, and how to validate it" -f $instance.Name)
        # The history report reads the records a closure claim rests on (review, retro, gate). It does not evaluate the
        # closed iteration's hardening rows or its working tree: on a repository with many closed iterations that
        # evaluation took minutes, and a row's evidence is one of the three instances this suite exists for.
        Assert-True ($scoped.Text -notmatch '(?m)^\[validator-scope\] closed-iteration history: .*(hardening-gate concern|uncommitted changes)') ("{0}: the history report does not evaluate the closed iteration's hardening rows or its working tree ({1})" -f $instance.Name, (Get-FailureSummary $scoped))

        $judged = if ($instance.ChangedOnly) { Invoke-Validator -ProjectPath $w -ChangedOnly -IncludeClosed -BaseBranch 'main' } else { Invoke-Validator -ProjectPath $w -IncludeClosed }
        Assert-True ($judged.ExitCode -ne 0 -and $judged.JudgedClosed -and $judged.Text -match $instance.Words) ("control, {0}: the same run with -IncludeClosed judges the iteration and fails with the rule's words ({1})" -f $instance.Name, (Get-FailureSummary $judged))
    }

    Write-Host '  --- a closed iteration named explicitly ---'
    $named = $workspaces['retro-rule']
    $explicit = Invoke-Validator -ProjectPath $named -IterationPath @($closedIteration)
    Assert-True ($explicit.ExitCode -eq 0 -and -not $explicit.JudgedClosed) ("a closed iteration named explicitly is not judged: the run passes ({0})" -f (Get-FailureSummary $explicit))
    Assert-True ($explicit.Text -match ('(?m)^\[validator-scope\] .*' + [regex]::Escape("$feature/001") + '.*history')) 'and it is reported as history, by name'
    $explicitJudged = Invoke-Validator -ProjectPath $named -IterationPath @($closedIteration) -IncludeClosed
    Assert-True ($explicitJudged.ExitCode -ne 0 -and $explicitJudged.JudgedClosed -and $explicitJudged.Text -match 'retro\.md is missing required section') ("control: named with -IncludeClosed, it is judged and fails with the rule's words ({0})" -f (Get-FailureSummary $explicitJudged))
    $explicitBoth = Invoke-Validator -ProjectPath $named -IterationPath @($closedIteration, $openIteration)
    Assert-True ($explicitBoth.ExitCode -ne 0 -and $explicitBoth.JudgedOpen -and -not $explicitBoth.JudgedClosed) ("named beside an open iteration, only the open one is judged ({0})" -f (Get-FailureSummary $explicitBoth))
    # Two named iterations go to the check's parallel workers, one child run each. With -IncludeClosed the child run of
    # the closed iteration judges it too: left without the switch, the child reported it as history, and the run failed
    # it with a worker error in place of the rule's words (a whole-repository run with the switch failed every closed
    # iteration that way).
    # A workspace of its own, so that neither iteration's result is in the check's cache and both go to the workers. The
    # check uses its cache and its workers only in a project that holds the check's own two scripts (the Specrew
    # repository does), so the workspace gets a copy of them.
    $workers = New-Workspace -WorkspaceName 'named-both-judged'
    $workerScripts = Join-Path $workers 'extensions/specrew-speckit/scripts'
    $null = New-Item -ItemType Directory -Path $workerScripts -Force
    foreach ($scriptName in 'validate-governance.ps1', 'shared-governance.ps1') { Copy-Item -LiteralPath (Join-Path $repoRoot "extensions/specrew-speckit/scripts/$scriptName") -Destination (Join-Path $workerScripts $scriptName) }
    Set-RetroRuleInstance -WorkspaceRoot $workers
    Save-Workspace -WorkspaceRoot $workers -Message 'closed iteration: a retro rule, for the parallel workers'
    $explicitBothJudged = Invoke-Validator -ProjectPath $workers -IterationPath @($closedIteration, $openIteration) -IncludeClosed
    Assert-True ($explicitBothJudged.Text -match '(?m)^\[validator-parallelism\] 2 targets, 0 cache hits served from pre-pass, 2 misses validated in parallel') ("the fixture: the two named iterations went to the parallel workers ({0})" -f (@($explicitBothJudged.Text -split "\r?\n" | Where-Object { $_ -match 'validator-parallelism' }) -join ' '))
    Assert-True ($explicitBothJudged.Text -notmatch 'parallel-subprocess-error') ("both named with -IncludeClosed: no worker error ({0})" -f (Get-FailureSummary $explicitBothJudged))
    Assert-True ($explicitBothJudged.ExitCode -ne 0 -and $explicitBothJudged.JudgedClosed -and $explicitBothJudged.JudgedOpen -and $explicitBothJudged.Text -match 'retro\.md is missing required section') ("and both are judged, the closed one by the rule's words ({0})" -f (Get-FailureSummary $explicitBothJudged))

    Write-Host '  --- a long-lived branch: the closed iteration with all three, and an open iteration, in the same changes ---'
    $long = New-Workspace -WorkspaceName 'long-lived'
    Set-RetroRuleInstance -WorkspaceRoot $long
    Set-HardeningRowsInstance -WorkspaceRoot $long
    Set-ReviewEvidenceInstance -WorkspaceRoot $long
    Save-Workspace -WorkspaceRoot $long -Message 'closed iteration: all three instances'
    $longClosedOnly = Invoke-Validator -ProjectPath $long
    Assert-True ($longClosedOnly.ExitCode -eq 0 -and -not $longClosedOnly.JudgedClosed) ("validated from the project root with no flags, the branch passes ({0})" -f (Get-FailureSummary $longClosedOnly))
    $openPlan = Join-Path $long "$openIteration/plan.md"
    Set-ContentUtf8 -Path $openPlan -Content ([IO.File]::ReadAllText($openPlan).TrimEnd() + "`n`n<!-- work on the open iteration -->`n")
    Save-Workspace -WorkspaceRoot $long -Message 'open iteration: work'
    $longBoth = Invoke-Validator -ProjectPath $long
    Assert-True ($longBoth.Text -match '(?m)^\[validator-scope\] auto-scoped to origin/main\.\.\.HEAD \(2 iterations, ') ("the fixture: both iterations are in the branch's changes ({0})" -f (Get-FailureSummary $longBoth))
    Assert-True ($longBoth.ExitCode -ne 0 -and $longBoth.JudgedOpen) ("control: an open iteration in the same scoped run is still judged, and the run fails on it ({0})" -f (Get-FailureSummary $longBoth))
    Assert-True (-not $longBoth.JudgedClosed) 'and that run names no failure for the closed iteration'

    # The reviewer session's ruling of 2026-12-27 on what "reported as history" holds: the closure-evidence read still
    # runs for an iteration the run leaves out, as a read. What it finds is shown in one line and changes no exit code;
    # -IncludeClosed turns it back into the error. And a run says how many iterations it judged.
    Write-Host '  --- a closure claim the records do not back: shown as history, never an error ---'
    $unbacked = New-Workspace -WorkspaceName 'unbacked-claim'
    Set-UnbackedClaimInstance -WorkspaceRoot $unbacked
    Save-Workspace -WorkspaceRoot $unbacked -Message 'closed iteration: the review is not accepted and the retro is gone'
    $historyLine = '(?m)^\[validator-scope\] closed-iteration history: ' + [regex]::Escape("$feature/001") + ' claims closure and its review, retro or gate file does not back the claim: .*$'
    $numbersLine = { param([int]$InScope, [int]$Judged, [int]$Closed, [int]$Unbacked) '(?m)^\[validator-scope\] iterations: {0} in scope, {1} judged, {2} left out as closed \({3} with a closure claim its review, retro or gate file does not back\), 0 left out as frozen\s*$' -f $InScope, $Judged, $Closed, $Unbacked }
    $nothingJudgedLine = '(?m)^\[validator-scope\] no iteration was judged by this run'

    $unbackedScoped = Invoke-Validator -ProjectPath $unbacked -ChangedOnly -BaseBranch 'main'
    $scopedHistory = @([regex]::Matches($unbackedScoped.Text, $historyLine) | ForEach-Object { $_.Value })
    Assert-True ($unbackedScoped.ExitCode -eq 0 -and -not $unbackedScoped.JudgedClosed) ("a run scoped to the branch's changes passes on the closed iteration whose claim is not backed ({0})" -f (Get-FailureSummary $unbackedScoped))
    Assert-True ($scopedHistory.Count -eq 1 -and $scopedHistory[0] -match "review\.md overall verdict is 'changes-requested' instead of accepted" -and $scopedHistory[0] -match 'retro\.md is missing') ("and says so in one line that names what is missing (lines found: {0}; {1})" -f $scopedHistory.Count, (Get-FailureSummary $unbackedScoped))
    Assert-True ($unbackedScoped.Text -match (& $numbersLine 1 0 1 1)) ("and gives the numbers: 1 in scope, 0 judged, 1 left out as closed, 1 of them with a claim that is not backed ({0})" -f (Get-FailureSummary $unbackedScoped))
    Assert-True ($unbackedScoped.Text -match $nothingJudgedLine) 'and, having judged no iteration, ends by saying that no iteration was judged'

    $unbackedNamed = Invoke-Validator -ProjectPath $unbacked -IterationPath @($closedIteration)
    $namedHistory = @([regex]::Matches($unbackedNamed.Text, $historyLine) | ForEach-Object { $_.Value })
    Assert-True ($unbackedNamed.ExitCode -eq 0 -and -not $unbackedNamed.JudgedClosed -and $namedHistory.Count -eq 1) ("named explicitly, the same: the run passes and the one line is there (lines found: {0}; {1})" -f $namedHistory.Count, (Get-FailureSummary $unbackedNamed))
    Assert-True ($unbackedNamed.Text -match (& $numbersLine 1 0 1 1) -and $unbackedNamed.Text -match $nothingJudgedLine) 'with the same numbers and the same last word'

    $unbackedJudged = Invoke-Validator -ProjectPath $unbacked -IterationPath @($closedIteration) -IncludeClosed
    Assert-True ($unbackedJudged.ExitCode -ne 0 -and $unbackedJudged.JudgedClosed -and $unbackedJudged.Text -match "Iteration Status claims closure but review\.md overall verdict is 'changes-requested' instead of accepted" -and $unbackedJudged.Text -match 'Iteration Status claims closure but retro\.md is missing') ("control: with -IncludeClosed the same facts are the rule's errors, in the rule's words ({0})" -f (Get-FailureSummary $unbackedJudged))
    Assert-True ($unbackedJudged.Text -notmatch $historyLine -and $unbackedJudged.Text -notmatch $nothingJudgedLine) 'and that run prints neither the history line nor the last word of a run that judged nothing'

    $unbackedBoth = Invoke-Validator -ProjectPath $unbacked -IterationPath @($closedIteration, $openIteration)
    Assert-True ($unbackedBoth.Text -match (& $numbersLine 2 1 1 1) -and $unbackedBoth.Text -notmatch $nothingJudgedLine) ("named beside an open iteration: 2 in scope, 1 judged, 1 left out as closed, and no word about a run that judged nothing ({0})" -f (Get-FailureSummary $unbackedBoth))

    $backedNamed = Invoke-Validator -ProjectPath $clean -IterationPath @($closedIteration)
    Assert-True ($backedNamed.ExitCode -eq 0 -and $backedNamed.Text -notmatch $historyLine -and $backedNamed.Text -match (& $numbersLine 1 0 1 0)) ("a closed iteration whose records back its claim gets no such line, and the count of unbacked claims is 0 ({0})" -f (Get-FailureSummary $backedNamed))
}
finally {
    if ($script:Failures -eq 0 -and (Test-Path -LiteralPath $scratchRoot)) {
        for ($attempt = 0; $attempt -lt 5; $attempt++) {
            try { Remove-Item -LiteralPath $scratchRoot -Recurse -Force -ErrorAction Stop; break }
            catch { if ($attempt -ge 4) { Write-Host ("fixture folder not removed: {0}" -f $scratchRoot) } else { Start-Sleep -Seconds 2 } }
        }
    }
    elseif (Test-Path -LiteralPath $scratchRoot) {
        # Kept for diagnosis; it is a uniquely named temp folder this run created.
        Write-Host ("Fixture workspaces kept for inspection: {0}" -f $scratchRoot)
    }
}

if ($script:Failures -gt 0) {
    Write-Host ("validator-scope-closed-iterations: {0} of {1} assertions FAILED" -f $script:Failures, $script:Assertions) -ForegroundColor Red
    exit 1
}
Write-Host ("validator-scope-closed-iterations: all {0} assertions pass" -f $script:Assertions) -ForegroundColor Green
exit 0
