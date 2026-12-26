#requires -Version 7.0
# Feature 207 iteration 002 T021 (DRIFT-013, FR-072). The validator MUST NOT demand a line in an iteration's state.md that
# none of Specrew's writers writes.
#
# Measured on 2026-12-27 on feature 207's own iteration 002: governance on the iteration passed until the human approved
# implementation, and failed from that approval on with "state.md is missing canonical field 'Current Phase'" and
# "... 'Iteration Status'". The approval moved plan.md's Status to executing, which is when the validator starts to check
# state.md. Nothing had written the two lines:
#   - the iteration scaffold writes state.md with six fields and neither of the two;
#   - the boundary step leaves a state.md with no phase line as it is ("not invented");
#   - the task writer writes Iteration Status at the first task mark and, since iteration 001's T005 (FR-014), no phase.
# The validator demands the full list only for a feature numbered 13 or higher, so a user's project meets this at its
# thirteenth feature, and this repository met it now.
#
# The fix loosens the rule: a missing Current Phase or Iteration Status line is not a failure. A line that is there under
# a wrong label still fails, and the six fields the scaffold writes stay required.
#
# The cases use the product's own scaffold and task writer on a temp repository, so "what the writers write" is run, not
# described. Each case reads the validator's output for the one message; none needs the whole fixture to pass.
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

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..')).Path
$validator = Join-Path $repoRoot 'extensions/specrew-speckit/scripts/validate-governance.ps1'
$scaffold = Join-Path $repoRoot 'extensions/specrew-speckit/scripts/scaffold-iteration-artifacts.ps1'
$taskProgress = Join-Path $repoRoot 'scripts/internal/task-progress.ps1'
$utf8 = [Text.UTF8Encoding]::new($false)
$feature = '013-feat'
$work = Join-Path ([IO.Path]::GetTempPath()) ('f207-i002-t021-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
[IO.Directory]::CreateDirectory($work) | Out-Null

function New-Fixture {
    # A temp repository with one executing iteration of feature 013 and no state.md yet.
    param([string]$Name)
    $root = Join-Path $work $Name
    $iter = Join-Path $root "specs/$feature/iterations/001"
    foreach ($directory in $iter, (Join-Path $root 'src'), (Join-Path $root '.specrew'), (Join-Path $root '.specify'), (Join-Path $root '.squad')) { [IO.Directory]::CreateDirectory($directory) | Out-Null }
    $null = & git -C $root init -q -b main 2>&1
    foreach ($setting in @('user.email', 'f@example.invalid'), @('user.name', 'fixture'), @('core.autocrlf', 'false')) { $null = & git -C $root config $setting[0] $setting[1] 2>&1 }
    $write = { param([string]$Relative, [string[]]$Lines) [IO.File]::WriteAllText((Join-Path $root $Relative), (($Lines -join "`n") + "`n"), $utf8) }
    & $write 'src/app.ps1' @("function Get-App { 'v1' }")
    & $write "specs/$feature/spec.md" @('# Feature Specification: Feat', '', 'Body.')
    & $write "specs/$feature/plan.md" @('# Implementation Plan: Feat', '', '**Status**: executing')
    & $write "specs/$feature/iterations/001/plan.md" @('# Iteration Plan: 001', '', '**Schema**: v1', '**Status**: executing', '**Capacity**: 3/10 points', '**Started**: 2026-12-01', '',
        '## Approach', '', 'Read the input, then write the report.', '', '## Tasks', '',
        '| Task | Title | Requirement | Story | Effort | Owner | Owner File Globs | Status | Agent | Actual | Verdict |',
        '| ---- | ----- | ----------- | ----- | ------ | ----- | ---------------- | ------ | ----- | ------ | ------- |',
        '| T001 | Read the input | FR-001 | US1 | 1 | Implementer | src/** | planned | — | — | — |',
        '| T002 | Write the report | FR-002 | US1 | 2 | Implementer | src/** | planned | — | — | — |')
    & $write '.specify/feature.json' @(('{{"feature":"{0}","feature_directory":"specs/{0}"}}' -f $feature))
    & $write '.specrew/start-context.json' @(('{{"schema":"v2","session_state":{{"active":true,"feature_ref":"{0}","iteration_number":"001","boundary_type":"before-implement"}}}}' -f $feature))
    & $write '.gitignore' @('.specrew/')
    # The validator checks the team before any iteration; a baseline team lets it reach the iteration.
    & $write '.squad/team.md' @('# Squad Team', '', '## Members', '', '| Name | Role |', '| ---- | ---- |', '| spec-steward | Spec Steward |', '| planner | Planner |',
        '| implementer | Implementer |', '| reviewer | Reviewer |', '| retro-facilitator | Retro Facilitator |')
    $null = & git -C $root add -A 2>&1; $null = & git -C $root commit -q -m base 2>&1
    if ($LASTEXITCODE -ne 0) { throw "the fixture's first commit failed in $root" }
    return $root
}

function Get-StatePath { param([string]$Root) Join-Path $Root "specs/$feature/iterations/001/state.md" }

function Invoke-Scaffold {
    # The product's iteration scaffold, in its own process: it writes state.md because the iteration has none.
    param([string]$Root)
    $null = & pwsh -NoProfile -NonInteractive -File $scaffold -SpecDirectory (Join-Path $Root "specs/$feature") -IterationNumber '001' 2>&1
    if (-not (Test-Path -LiteralPath (Get-StatePath $Root))) { throw "the scaffold wrote no state.md in $Root" }
}

function Get-StateIssues {
    # The validator's canonical-schema lines about state.md, for the iteration.
    param([string]$Root)
    $iter = Join-Path $Root "specs/$feature/iterations/001"
    $lines = @(& pwsh -NoProfile -NonInteractive -File $validator -ProjectPath $Root -IterationPath $iter -NoCacheRead -NoParallel 2>&1 | ForEach-Object { [string]$_ })
    return @($lines | Where-Object { $_ -match 'state\.md' -and $_ -match 'category=canonical-schema' })
}

function Test-StateHasLine { param([string]$Root, [string]$Label) return [bool](@(Get-Content -LiteralPath (Get-StatePath $Root)) -match ('^\*\*' + [regex]::Escape($Label) + '\*\*:')) }

try {
    Write-Host 'Case 1: state.md as the iteration scaffold writes it, in an executing iteration of feature 013'
    $root = New-Fixture -Name 'scaffold'
    Invoke-Scaffold -Root $root
    $six = @('Schema', 'Last Completed Task', 'Tasks Remaining', 'In Progress', 'Baseline Ref', 'Updated' | Where-Object { Test-StateHasLine $root $_ })
    Assert-True ($six.Count -eq 6) ("the scaffold writes the six fields it owns (found: {0})" -f ($six -join ', '))
    $issues = @(Get-StateIssues -Root $root)
    Assert-True (@($issues | Where-Object { $_ -match "missing canonical field 'Current Phase'" }).Count -eq 0) 'the validator does not demand a Current Phase line that no writer wrote'
    Assert-True (@($issues | Where-Object { $_ -match "missing canonical field 'Iteration Status'" }).Count -eq 0) 'the validator does not demand an Iteration Status line that no writer wrote'
    Assert-True ($issues.Count -eq 0) ("the scaffold's state.md has no canonical-schema issue (found: {0})" -f (($issues | Select-Object -First 2) -join ' || '))

    Write-Host 'Case 2: the same state.md after the task writer marks the first task in progress'
    $root = New-Fixture -Name 'writer'
    Invoke-Scaffold -Root $root
    $null = & pwsh -NoProfile -NonInteractive -Command ". '$taskProgress'; `$null = Set-TaskStatus -ProjectRoot '$root' -FeatureRef '$feature' -IterationNumber '001' -TaskId 'T001' -Status 'in-progress'" 2>&1
    Assert-True ((Test-StateHasLine $root 'Iteration Status') -and -not (Test-StateHasLine $root 'Current Phase')) 'the task writer writes Iteration Status and no Current Phase (the state this case is about)'
    $issues = @(Get-StateIssues -Root $root)
    Assert-True ($issues.Count -eq 0) ("the task writer's state.md has no canonical-schema issue (found: {0})" -f (($issues | Select-Object -First 2) -join ' || '))

    Write-Host 'Case 3 (control): a phase line under a wrong label still fails'
    # The value is a boundary name: any other value fails an earlier check of the session state, and the iteration is not read.
    $root = New-Fixture -Name 'mislabel'
    Invoke-Scaffold -Root $root
    $statePath = Get-StatePath $root
    [IO.File]::WriteAllText($statePath, ([IO.File]::ReadAllText($statePath) -replace '(?m)^(\*\*Schema\*\*:.*)$', "`$1`n**current phase**: before-implement"), $utf8)
    $issues = @(Get-StateIssues -Root $root)
    Assert-True (@($issues | Where-Object { $_ -match "non-canonical label for 'Current Phase'" }).Count -eq 1) ("a line labelled 'current phase' is still reported as a non-canonical label (found: {0})" -f (($issues | Select-Object -First 2) -join ' || '))

    Write-Host 'Case 4 (control): a field the scaffold writes is still required'
    $root = New-Fixture -Name 'missing-baseline'
    Invoke-Scaffold -Root $root
    $statePath = Get-StatePath $root
    [IO.File]::WriteAllText($statePath, ([IO.File]::ReadAllText($statePath) -replace '(?m)^\*\*Baseline Ref\*\*:.*\r?\n', ''), $utf8)
    $issues = @(Get-StateIssues -Root $root)
    Assert-True (@($issues | Where-Object { $_ -match "missing canonical field 'Baseline Ref'" }).Count -eq 1) ("a missing Baseline Ref is still a failure (found: {0})" -f (($issues | Select-Object -First 2) -join ' || '))
}
finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($script:Failures.Count -gt 0) {
    Write-Host ("state lines nothing writes: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
Write-Host ("state lines nothing writes: all {0} assertions pass" -f $script:AssertionCount) -ForegroundColor Green
exit 0
