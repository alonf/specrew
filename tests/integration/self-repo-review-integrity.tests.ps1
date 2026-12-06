#requires -Version 7.0
# specrew-test-home: not-a-writer - copies this tree into a temp folder and runs the copy's validator there; runs no updater, init, start, hooks command or deployer
#
# Feature 203 T002 follow-up (B5F-033; DRIFT-047; maintainer, 2026-11-07), rewritten by feature 207 T001 (E02, FR-044).
# The validator applies W43, the deployed machinery's integrity check, only while it checks a review record: inside its
# review-artifact check, which runs for an iteration in reviewing, retro or complete status and returns early when there
# is no review.md or no Task Verdicts table. Validating this repository as it stands never reaches W43 while no
# iteration is in review.
#
# This case validates a copy of this tree that holds one more feature, a fixture written by this suite with a single
# iteration in reviewing status and a review record, so W43 runs against the copy's deployed mirror on every run. The
# fixture is the suite's own: earlier versions borrowed the newest iteration of feature 203, and once that iteration
# was sealed at its closeout, putting it into reviewing in the copy stopped the validator on closed-iteration-edited
# before W43, so the suite went red for a reason that was not its own. A control run with one deployed file hand-edited
# must show the integrity error, so the first run's silence cannot come from the check not being reached.
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$fixtureFeature = '990-review-integrity-fixture'
$iteration = "specs/$fixtureFeature/iterations/001"
$integrityLine = 'does not match what was installed'
$failures = 0
function Write-Result {
    param([bool]$Ok, [string]$Message, [string]$Detail = '')
    if ($Ok) { Write-Host "PASS: $Message" -ForegroundColor Green; return }
    Write-Host "FAIL: $Message" -ForegroundColor Red
    if ($Detail) { Write-Host $Detail }
    $script:failures++
}
function Write-FixtureFile {
    param([string]$Path, [string[]]$Lines)
    $parent = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $parent)) { $null = New-Item -ItemType Directory -Path $parent -Force }
    [IO.File]::WriteAllText($Path, (($Lines -join "`n") + "`n"), [Text.UTF8Encoding]::new($false))
}

if (Test-Path -LiteralPath (Join-Path $repoRoot "specs/$fixtureFeature")) {
    Write-Host "FAIL: specs/$fixtureFeature exists in this tree; the fixture feature needs a name no real feature uses" -ForegroundColor Red
    exit 1
}

# The tree as the validator would see it at sign-off: tracked and unignored files, uncommitted changes included.
$listed = @(& git -C $repoRoot ls-files -co --exclude-standard 2>&1)
if ($LASTEXITCODE -ne 0) { Write-Host "FAIL: could not list this tree's files with git: $($listed -join ' ')" -ForegroundColor Red; exit 1 }
$copy = Join-Path ([IO.Path]::GetTempPath()) ('self-repo-review-' + [guid]::NewGuid().ToString('N'))
try {
    foreach ($relative in $listed) {
        $from = Join-Path $repoRoot $relative
        if (-not (Test-Path -LiteralPath $from -PathType Leaf)) { continue }   # deleted in the work tree
        # A tracked symbolic link (e.g. under .antigravitycli) may point at nothing on this machine; the validator reads none.
        if ((Get-Item -LiteralPath $from -Force).LinkType) { continue }
        $to = Join-Path $copy $relative
        $parent = Split-Path -Parent $to
        if (-not (Test-Path -LiteralPath $parent)) { $null = New-Item -ItemType Directory -Path $parent -Force }
        [IO.File]::Copy($from, $to, $true)
    }

    # The fixture feature: one iteration in reviewing status, every task done, a review record with a verdict per task.
    # It is written only in the copy and is never sealed, so no closeout seal can stop the validator before W43.
    $today = Get-Date -Format 'yyyy-MM-dd'
    $featureRoot = Join-Path $copy "specs/$fixtureFeature"
    Write-FixtureFile -Path (Join-Path $featureRoot 'spec.md') -Lines @(
        '# Feature Specification: Review-Integrity Fixture', '',
        "**Feature Branch**: ``$fixtureFeature``", "**Created**: $today", '**Status**: Approved', '',
        'Written by self-repo-review-integrity in a copy of the tree, so the validator reaches its review-artifact check.', '',
        '## Requirements', '',
        '- **FR-001**: The fixture has one task, so its review record has one verdict.')
    Write-FixtureFile -Path (Join-Path $copy "$iteration/plan.md") -Lines @(
        '# Iteration Plan: 001', '', '**Schema**: v1', '**Spec**: [../../spec.md](../../spec.md)', '**Status**: reviewing',
        '**Capacity**: 1/20 story_points', "**Started**: $today", '**Completed**:', '',
        '## Tasks', '',
        '| Task | Title | Requirement | Story | Effort | Owner | Owner File Globs | Status | Agent | Actual | Verdict |',
        '| ---- | ----- | ----------- | ----- | ------ | ----- | ---------------- | ------ | ----- | ------ | ------- |',
        "| T001 | The fixture's one task | FR-001 | US1 | 1.0 | Implementer | specs/$fixtureFeature/** | done | Claude | 1.0 | |")
    Write-FixtureFile -Path (Join-Path $copy "$iteration/state.md") -Lines @(
        '# Iteration State: 001', '', '**Schema**: v2', '**Current Phase**: review', '**Iteration Status**: reviewing',
        '**Last Completed Task**: T001', '**Tasks Remaining**: (none)', '**In Progress**: (none)', "**Updated**: $today")
    Write-FixtureFile -Path (Join-Path $copy "$iteration/review.md") -Lines @(
        '# Review: Iteration 001', '', '**Schema**: v1', "**Reviewed**: $today", '**Overall Verdict**: needs-rework', '',
        'Written by self-repo-review-integrity in a copy of the tree, so the review-artifact check runs. No review ran.', '',
        '## Task Verdicts', '',
        '| Task | Requirement | Verdict | Notes |', '| ---- | ----------- | ------- | ----- |',
        "| T001 | FR-001 | needs-work | The fixture's verdict row; this case checks the deployed mirror only. |", '',
        '## Gap Ledger', '', '- None recorded in the fixture.')

    $validator = Join-Path $copy 'extensions/specrew-speckit/scripts/validate-governance.ps1'
    # The iteration path is given absolute and the validator runs from inside the copy: a relative -IterationPath
    # resolves against the current directory, and the first draft of this case validated the real tree instead.
    $copyIteration = Join-Path $copy $iteration
    function Invoke-CopyValidator {
        Push-Location -LiteralPath $copy
        try { $out = @(& pwsh -NoProfile -ExecutionPolicy Bypass -File $validator -ProjectPath $copy -IterationPath $copyIteration -NoCacheRead -NoParallel 2>&1 | ForEach-Object { [string]$_ }) }
        finally { Pop-Location }
        $text = ($out -join "`n")
        if ($text -notmatch [regex]::Escape([IO.Path]::GetFullPath($copyIteration))) { throw "the validator did not report on the copy's fixture iteration ($copyIteration):`n$text" }
        return $text
    }

    $clean = Invoke-CopyValidator
    Write-Result -Ok ($clean -notmatch 'closed-iteration-edited') -Message 'The fixture iteration is not stopped by a closeout seal, so the validator goes on to its review-artifact check.' -Detail (@($clean -split "`n" | Select-Object -Last 15) -join "`n")
    $hit = @($clean -split "`n" | Where-Object { $_ -match [regex]::Escape($integrityLine) })
    Write-Result -Ok ($hit.Count -eq 0) -Message 'With the fixture iteration in reviewing status, the deployed mirror matches its install record (no integrity error).' -Detail ($hit -join "`n")

    Add-Content -LiteralPath (Join-Path $copy '.specify/extensions/specrew-speckit/scripts/validate-governance.ps1') -Value '# hand-patched in the copy; extensions/ unchanged' -Encoding UTF8
    $edited = Invoke-CopyValidator
    Write-Result -Ok ($edited -match 'does not match what was installed \(modified: scripts/validate-governance\.ps1\)') -Message 'Control: in the same setup a hand edit to a deployed file is reported, so the check is reached.' -Detail (@($edited -split "`n" | Select-Object -Last 15) -join "`n")
}
finally {
    if (Test-Path -LiteralPath $copy) { Remove-Item -LiteralPath $copy -Recurse -Force -ErrorAction SilentlyContinue }
}
if ($failures) { exit 1 }
exit 0
