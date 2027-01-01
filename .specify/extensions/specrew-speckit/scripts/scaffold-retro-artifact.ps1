[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$IterationDirectory,

    [string]$RetroDate = (Get-Date -Format 'yyyy-MM-dd'),
    [switch]$DryRun,
    [switch]$PassThru
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
# Feature 207 E197: a task deferred by a recorded decision may close the review, by the rule governance applies
# (Get-SpecrewDeferredReviewRowProblems in shared-governance.ps1). This script's own helpers below are defined after the
# shared ones, and are the ones it uses.
$sharedGovernancePath = Join-Path $PSScriptRoot 'shared-governance.ps1'
if (-not (Test-Path -LiteralPath $sharedGovernancePath -PathType Leaf)) {
    throw "Missing shared governance helper '$sharedGovernancePath'."
}
. $sharedGovernancePath
$allowedReviewTaskVerdicts = @('pass', 'needs-work', 'blocked', 'deferred')

function Add-ScaffoldAction {
    param(
        [AllowEmptyCollection()]
        [Parameter(Mandatory = $true)]
        [System.Collections.ArrayList]$Actions,

        [Parameter(Mandatory = $true)]
        [string]$Action,

        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $null = $Actions.Add([pscustomobject]@{
            Action = $Action
            Path   = $Path
        })
}

function Test-SpecrewFileHasPopulatedVerdict {
    param([string]$TargetPath)

    if (-not (Test-Path -LiteralPath $TargetPath -PathType Leaf)) {
        return $false
    }

    $content = Get-Content -LiteralPath $TargetPath -Raw -Encoding UTF8
    if ($content -match '(?m)^\s*\*\*Overall Verdict\*\*:\s*accepted\s*$' -or
        $content -match 'Overall Verdict:\s*accepted' -or
        $content -match '\|\s*(pass|blocked)\s*\|') {
        return $true
    }

    $iterationDir = Split-Path -Parent $TargetPath
    $reviewPath = Join-Path $iterationDir 'review.md'
    $retroPath = Join-Path $iterationDir 'retro.md'
    
    if (Test-Path -LiteralPath $reviewPath -PathType Leaf) {
        $reviewContent = Get-Content -LiteralPath $reviewPath -Raw -Encoding UTF8
        if ($reviewContent -match 'Overall Verdict\*\*?:\s*accepted') {
            return $true
        }
    }
    
    if (Test-Path -LiteralPath $retroPath -PathType Leaf) {
        $retroContent = Get-Content -LiteralPath $retroPath -Raw -Encoding UTF8
        if ($retroContent -match 'Overall Verdict\*\*?:\s*accepted') {
            return $true
        }
    }

    return $false
}

function Write-MissingFile {
    param(
        [Parameter(Mandatory = $true)]
        [string]$TargetPath,

        [Parameter(Mandatory = $true)]
        [string]$Content,

        [AllowEmptyCollection()]
        [Parameter(Mandatory = $true)]
        [System.Collections.ArrayList]$Actions
    )

    $finalPath = $TargetPath
    if (Test-SpecrewFileHasPopulatedVerdict -TargetPath $TargetPath) {
        $finalPath = "$TargetPath.pending"
        Write-Host "WARN: Protected existing accepted artifact '$TargetPath'. Emitting template default to sibling '$finalPath' instead." -ForegroundColor Yellow
    }

    if (Test-Path -LiteralPath $finalPath) {
        Add-ScaffoldAction -Actions $Actions -Action 'preserved' -Path $finalPath
        return
    }

    Add-ScaffoldAction -Actions $Actions -Action $(if ($DryRun) { 'would-create' } else { 'created' }) -Path $finalPath
    if (-not $DryRun) {
        $parent = Split-Path -Parent $finalPath
        if (-not (Test-Path -LiteralPath $parent)) {
            New-Item -ItemType Directory -Path $parent -Force | Out-Null
        }

        [System.IO.File]::WriteAllText($finalPath, $Content, [System.Text.UTF8Encoding]::new($false))
    }
}

function Get-MarkdownContent {
    param([string]$Path)

    return @(Get-Content -LiteralPath $Path -Encoding UTF8)
}

function Get-MarkdownSectionTable {
    param(
        [AllowEmptyString()]
        [string[]]$Lines,
        [string]$Heading
    )

    $headingPattern = '^##\s+' + [regex]::Escape($Heading) + '\b'
    $startIndex = -1

    for ($index = 0; $index -lt $Lines.Count; $index++) {
        if ($Lines[$index] -match $headingPattern) {
            $startIndex = $index
            break
        }
    }

    if ($startIndex -lt 0) {
        return @()
    }

    $tableLines = New-Object System.Collections.Generic.List[string]
    for ($index = $startIndex + 1; $index -lt $Lines.Count; $index++) {
        $currentLine = $Lines[$index]
        if ($currentLine -match '^##\s+') {
            break
        }

        if ($currentLine.Trim().StartsWith('|')) {
            $null = $tableLines.Add($currentLine)
        }
    }

    if ($tableLines.Count -lt 2) {
        return @()
    }

    $headers = ($tableLines[0].Trim('|') -split '\|') | ForEach-Object { $_.Trim() }
    $rows = New-Object System.Collections.Generic.List[object]

    for ($rowIndex = 1; $rowIndex -lt $tableLines.Count; $rowIndex++) {
        $cells = ($tableLines[$rowIndex].Trim('|') -split '\|') | ForEach-Object { $_.Trim() }
        $isSeparator = $true
        foreach ($cell in $cells) {
            if ($cell -notmatch '^:?-{3,}:?$') {
                $isSeparator = $false
                break
            }
        }

        if ($isSeparator) {
            continue
        }

        $row = [ordered]@{}
        for ($cellIndex = 0; $cellIndex -lt $headers.Count; $cellIndex++) {
            $value = if ($cellIndex -lt $cells.Count) { $cells[$cellIndex] } else { '' }
            $row[$headers[$cellIndex]] = $value
        }

        $rows.Add([pscustomobject]$row)
    }

    return $rows.ToArray()
}

function Get-IterationLabel {
    param(
        [AllowEmptyString()]
        [string[]]$PlanLines,
        [string]$Fallback
    )

    $titleLine = @($PlanLines | Select-Object -First 1)[0]
    if (-not [string]::IsNullOrWhiteSpace($titleLine) -and $titleLine -match '^#\s+Iteration Plan:\s+(.+?)(?:\s+\(stub\))?\s*$') {
        return $Matches[1].Trim()
    }

    return $Fallback
}

function Test-IsNullish {
    param([AllowNull()][string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return $true
    }

    return $Value.Trim() -match '^(?:—|-|none|null|n/a|\(none\)|blank)$'
}

function Test-IsPlaceholderReviewNote {
    param([AllowNull()][string]$Value)

    if (Test-IsNullish $Value) {
        return $false
    }

    return $Value.Trim() -match '^(?:Review delivered output against .+ and adjust verdict if needed\.|Execution reported blocked; confirm blocker status and escalation path\.|Deferred work; confirm the deferral is still acceptable for this iteration\.|Task already marked needs-rework during execution; confirm re-entry scope\.|Populate verdict after reviewing the delivered evidence\.)$'
}

function Get-NormalizedReviewTaskVerdict {
    param([AllowNull()][string]$Value)

    if (Test-IsNullish $Value) {
        return $null
    }

    $normalized = $Value.Trim().ToLowerInvariant()
    if ($normalized -match '\bneeds[- ]work\b') {
        return 'needs-work'
    }

    if ($normalized -match '\bblocked\b') {
        return 'blocked'
    }

    if ($normalized -match '\bpass(?:ed)?\b') {
        return 'pass'
    }

    return $normalized
}

function ConvertTo-NullableDecimal {
    param([string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return $null
    }

    $trimmed = $Value.Trim()
    if ($trimmed -notmatch '^-?\d+(?:\.\d+)?$') {
        return $null
    }

    return [decimal]$trimmed
}

function Format-Delta {
    param(
        [AllowNull()]
        [Nullable[decimal]]$Estimated,

        [AllowNull()]
        [Nullable[decimal]]$Actual
    )

    if ($null -eq $Estimated -or $null -eq $Actual) {
        return 'TBD'
    }

    $delta = $Actual - $Estimated
    if ($delta -gt 0) {
        return ('+{0}' -f $delta.ToString('0.##'))
    }

    return $delta.ToString('0.##')
}

function Get-PhaseVarianceNote {
    param([string]$PhaseName)

    switch ($PhaseName.Trim().ToLowerInvariant()) {
        'planning' { return 'Capture approval, clarification, and task-decomposition variance.' }
        'discovery/spikes' { return 'Record any preflight or research effort that changed execution certainty.' }
        'implementation' { return 'Note whether reuse, blockers, or rework changed delivery effort.' }
        'review' { return 'Capture late-found gaps, batch drift checks, or demo overhead.' }
        'rework' { return 'Record whether needs-work loops were avoided, deferred, or underestimated.' }
        default { return 'Document why actual effort differed from the planned baseline.' }
    }
}

function Get-ReviewOverallVerdict {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string[]]$ReviewLines
    )

    foreach ($line in $ReviewLines) {
        if ($line -match '^\*\*Overall Verdict\*\*:\s*(.+?)\s*$') {
            $verdict = $Matches[1].Trim()
            if ($verdict -in @('accepted', 'needs-rework', 'blocked')) {
                return $verdict
            }

            throw "review.md contains an invalid overall verdict: '$verdict'."
        }
    }

    throw 'review.md must record an overall verdict before retrospective scaffolding can run.'
}

function Assert-ReviewArtifactReadyForRetro {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string[]]$ReviewLines,

        # E197: what a deferred row is checked against, as governance checks it.
        [AllowEmptyCollection()][object[]]$PlanTasks = @(),
        [hashtable]$LedgerStatuses = @{},
        [AllowNull()][string]$ProjectRoot
    )

    $overallVerdict = Get-ReviewOverallVerdict -ReviewLines $ReviewLines
    if ($overallVerdict -ne 'accepted') {
        throw "review.md overall verdict must be 'accepted' before retrospective scaffolding can run (found '$overallVerdict')."
    }

    foreach ($line in $ReviewLines) {
        if ($line.Trim() -eq '- Replace default verdicts with the actual per-task review outcome before closing the review phase.') {
            throw 'review.md still contains scaffold reminder text and is not ready for retrospective scaffolding.'
        }
    }

    $taskVerdicts = @(Get-MarkdownSectionTable -Lines $ReviewLines -Heading 'Task Verdicts')
    if ($taskVerdicts.Count -eq 0) {
        throw 'review.md must contain a populated Task Verdicts table before retrospective scaffolding can run.'
    }

    foreach ($row in $taskVerdicts) {
        $taskId = [string]$row.Task
        if (Test-IsNullish $taskId) {
            throw 'review.md contains a verdict row without a task identifier.'
        }

        $verdict = Get-NormalizedReviewTaskVerdict -Value ([string]$row.Verdict)
        if ($null -eq $verdict) {
            throw "review.md is missing a verdict for task '$taskId'."
        }

        if ($verdict -notin $allowedReviewTaskVerdicts) {
            throw "review.md contains invalid verdict '$($row.Verdict)' for task '$taskId'."
        }

        if ($verdict -eq 'deferred') {
            $problems = @(Get-SpecrewDeferredReviewRowProblems -Row $row -TaskId $taskId -PlanTasks $PlanTasks -LedgerStatuses $LedgerStatuses -ProjectRoot $ProjectRoot)
            if ($problems.Count -gt 0) {
                throw ("The retrospective was not scaffolded: {0}." -f ($problems -join '; '))
            }
        }
        elseif ($verdict -ne 'pass') {
            throw "review.md task '$taskId' is still marked '$verdict'; resolve review findings before retrospective scaffolding."
        }

        $notes = if ($null -ne $row.PSObject.Properties['Notes']) { [string]$row.Notes } else { $null }
        if (Test-IsPlaceholderReviewNote -Value $notes) {
            throw "review.md still contains scaffold placeholder notes for task '$taskId'."
        }
    }

    return $overallVerdict
}

function Get-SignoffListingLines {
    # Feature 203 T008, correction 3 (DRIFT-052, maintainer 2026-11-09; FR-013): what the review left behind, as the
    # review-signoff crossing stored it (review-signoff-listing.json, one writer, in this iteration folder). Absent is said
    # as absent - never as "nothing left behind" - and an unreadable listing refuses rather than being dropped.
    param([Parameter(Mandatory = $true)][string]$IterationDirectory)

    $listingPath = Join-Path $IterationDirectory 'review-signoff-listing.json'
    if (-not (Test-Path -LiteralPath $listingPath -PathType Leaf)) {
        return @('- No sign-off listing was recorded for this iteration (review-signoff-listing.json is absent), so what the review left behind is not known from the record.')
    }
    try {
        $listing = Get-Content -LiteralPath $listingPath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        if ($null -eq $listing -or $null -eq $listing.PSObject.Properties['items']) { throw 'it has no items list' }
        $lines = @(foreach ($item in @($listing.items | Where-Object { $null -ne $_ })) {
                $at = if ([string]::IsNullOrWhiteSpace([string]$item.location)) { '' } else { ' at ' + [string]$item.location }
                switch -CaseSensitive ([string]$item.kind) {
                    { $_ -ceq 'not-covered' -and $null -ne $item.PSObject.Properties['state'] -and [string]$item.state -ceq 'fixed-not-reviewed' } {
                        # Feature 207 iteration 003 T014 (FR-085): fixed by the crew after the last round.
                        '- Fixed by the crew, not reviewed: {0} ({1}) {2}{3} - commit {4}{5}' -f [string]$item.finding_id, [string]$item.severity, [string]$item.title, $at, ([string]$item.fix_commit -replace '^(.{10}).*$', '$1'),
                            $(if ([bool]$item.fix_place_checkable) { '' } else { ' (claimed by the crew, place not checkable)' })
                        break
                    }
                    'not-covered' { '- Not covered (still open): {0} ({1}) {2}{3}' -f [string]$item.finding_id, [string]$item.severity, [string]$item.title, $at }
                    'follow-up' { '- Follow-up: {0} ({1}) {2}{3}' -f [string]$item.finding_id, [string]$item.severity, [string]$item.title, $at }
                    'demoted' { '- Demoted: {0} {1}{2} - the reviewer reported it as {3}; it was recorded as {4} because it states no concrete failure scenario.' -f [string]$item.finding_id, [string]$item.title, $at, [string]$item.demoted_from, [string]$item.severity }
                    default { throw ("an item has an unknown kind '{0}'" -f [string]$item.kind) }
                }
            })
        # Feature 207 iteration 003 T010 (FR-096): what the human decided, in a field of its own. A state this version does not
        # know is shown by its name: a newer sign-off never costs the retro.
        $decidedField = $listing.PSObject.Properties['decided']
        $decidedLines = @(if ($null -ne $decidedField) {
                foreach ($item in @($decidedField.Value | Where-Object { $null -ne $_ })) {
                    $state = [string]$item.state
                    $label = switch -CaseSensitive ($state) { 'deferred' { 'Deferred to ' + [string]$item.deferred_to } 'dropped' { 'Dropped' } 'reported-again' { 'Kept closed' } default { $state } }
                    $at = if ([string]::IsNullOrWhiteSpace([string]$item.location)) { '' } else { ' at ' + [string]$item.location }
                    $note = if ([string]::IsNullOrWhiteSpace([string]$item.note)) { '' } else { ' - ' + [string]$item.note }
                    '- {0}: {1} ({2}) {3}{4}{5}' -f $label, [string]$item.finding_id, [string]$item.severity, [string]$item.title, $at, $note
                }
            })
        $partial = [string]$listing.decision -ceq 'human-authorized-partial-override'
        $lines = @(
            if ($partial) { '- The sign-off was partial: the last review did not cover the files as they were signed off.' }
            $lines
            $decidedLines
            $changedField = $listing.PSObject.Properties['changed_since_review']
            if ($null -ne $changedField) {
                if ($null -eq $changedField.Value) { '- Specrew could not read which files changed since the last review round.' }
                elseif (@($changedField.Value).Count -gt 0) { '- Changed since the last review round, seen by no review: {0}' -f (@($changedField.Value) -join ', ') }
            }
            if ($null -eq $decidedField -and $lines.Count -eq 0) { '- The sign-off listing names no finding. It was written by an older version of Specrew, which did not record what you deferred or dropped.' }
        )
    }
    catch {
        throw ("The retro could not read what the review left behind, so it was not scaffolded. Specrew could not read '{0}': {1}" -f $listingPath, $_.Exception.Message)
    }
    if ($lines.Count -eq 0) {
        return @('- The review left nothing behind: no finding was still open, kept as a follow-up, demoted, deferred or dropped at sign-off.')
    }
    return $lines
}

function Get-DriftSummary {
    param(
        [AllowEmptyString()]
        [string[]]$DriftLines
    )

    $summary = [ordered]@{
        Total              = 0
        SpecUpdated        = 0
        ImplementationRevert = 0
        Deferred           = 0
        HumanDecision      = 0
    }

    foreach ($line in $DriftLines) {
        if ($line -match '^\*\*Total drift events\*\*:\s*(\d+)\s*$') {
            $summary.Total = [int]$Matches[1]
            continue
        }

        if ($line -match '^\s*-\s+\*\*Resolution\*\*:\s*(spec-updated|implementation-reverted|deferred|human-decision)\s*$') {
            switch ($Matches[1]) {
                'spec-updated' { $summary.SpecUpdated++ }
                'implementation-reverted' { $summary.ImplementationRevert++ }
                'deferred' { $summary.Deferred++ }
                'human-decision' { $summary.HumanDecision++ }
            }
        }
    }

    return [pscustomobject]$summary
}

$resolvedIterationDirectory = [System.IO.Path]::GetFullPath($IterationDirectory)
$planPath = Join-Path $resolvedIterationDirectory 'plan.md'
$statePath = Join-Path $resolvedIterationDirectory 'state.md'
$driftLogPath = Join-Path $resolvedIterationDirectory 'drift-log.md'
$reviewPath = Join-Path $resolvedIterationDirectory 'review.md'
$retroPath = Join-Path $resolvedIterationDirectory 'retro.md'
$reviewerArtifactScriptPath = Join-Path $PSScriptRoot 'scaffold-reviewer-artifacts.ps1'
$actions = [System.Collections.ArrayList]::new()

foreach ($requiredPath in @($planPath, $statePath, $driftLogPath, $reviewPath)) {
    if (-not (Test-Path -LiteralPath $requiredPath)) {
        throw "Required retrospective input '$requiredPath' does not exist."
    }
}

$planLines = @(Get-MarkdownContent -Path $planPath)
$reviewLines = @(Get-MarkdownContent -Path $reviewPath)
$driftLines = @(Get-MarkdownContent -Path $driftLogPath)
$tasks = @(Get-MarkdownSectionTable -Lines $planLines -Heading 'Tasks')
$phaseRows = @(Get-MarkdownSectionTable -Lines $planLines -Heading 'Phase Baseline')

if ($tasks.Count -eq 0) {
    throw "Plan '$planPath' does not contain a populated Tasks table."
}

if ($phaseRows.Count -eq 0) {
    # Tolerate plans without an explicit Phase Baseline table — emit a TBD baseline
    # so the retro can still scaffold. The validator can promote this back to a hard
    # requirement once the plan template is consistently emitting the table.
    Write-Warning "Plan '$planPath' has no 'Phase Baseline' table; retro will scaffold with a TBD-only baseline. Populate the Phase Baseline section in the iteration plan and re-run for variance data."
    $phaseRows = @(
        [pscustomobject]@{ Phase = 'Planning';         'Estimated Effort' = 'TBD'; Notes = 'No baseline recorded in plan.md; add a Phase Baseline section to surface variance.' }
        [pscustomobject]@{ Phase = 'Discovery/Spikes'; 'Estimated Effort' = 'TBD'; Notes = 'No baseline recorded in plan.md.' }
        [pscustomobject]@{ Phase = 'Implementation';   'Estimated Effort' = 'TBD'; Notes = 'No baseline recorded in plan.md.' }
        [pscustomobject]@{ Phase = 'Review';           'Estimated Effort' = 'TBD'; Notes = 'No baseline recorded in plan.md.' }
        [pscustomobject]@{ Phase = 'Rework';           'Estimated Effort' = 'TBD'; Notes = 'No baseline recorded in plan.md.' }
    )
}

$iterationLabel = Get-IterationLabel -PlanLines $planLines -Fallback (Split-Path -Leaf $resolvedIterationDirectory)
# E197: the project root is four folders above specs/<feature>/iterations/<NNN>.
$retroProjectRoot = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $resolvedIterationDirectory)))
$reviewOverallVerdict = Assert-ReviewArtifactReadyForRetro -ReviewLines $reviewLines -PlanTasks $tasks `
    -LedgerStatuses (Get-SpecrewLedgerTaskStatuses -IterationDirectory $resolvedIterationDirectory) -ProjectRoot $retroProjectRoot
$driftSummary = Get-DriftSummary -DriftLines $driftLines
$signoffListingLines = @(Get-SignoffListingLines -IterationDirectory $resolvedIterationDirectory)

if (-not (Test-Path -LiteralPath $reviewerArtifactScriptPath -PathType Leaf)) {
    throw "Reviewer artifact helper '$reviewerArtifactScriptPath' does not exist."
}

$taskVarianceRows = @(
    '| Task | Estimated | Actual | Delta |'
    '| ---- | --------- | ------ | ----- |'
)

$absoluteDeltas = New-Object System.Collections.Generic.List[decimal]
foreach ($task in $tasks) {
    $taskId = [string]$task.Task
    if ([string]::IsNullOrWhiteSpace($taskId)) {
        continue
    }

    $estimatedValue = ConvertTo-NullableDecimal -Value ([string]$task.Effort)
    $actualValue = ConvertTo-NullableDecimal -Value ([string]$task.Actual)
    if ($null -ne $estimatedValue -and $null -ne $actualValue) {
        $null = $absoluteDeltas.Add([math]::Abs($actualValue - $estimatedValue))
    }

    $taskVarianceRows += ('| {0} | {1} | {2} | {3} |' -f
        $taskId.Trim(),
        $(if ($null -eq $estimatedValue) { 'TBD' } else { $estimatedValue.ToString('0.##') }),
        $(if ($null -eq $actualValue) { 'TBD' } else { $actualValue.ToString('0.##') }),
        (Format-Delta -Estimated $estimatedValue -Actual $actualValue))
}

$averageVariance = if ($absoluteDeltas.Count -eq 0) {
    'TBD'
}
else {
    $sum = [decimal]0
    foreach ($delta in $absoluteDeltas) {
        $sum += $delta
    }

    ('+/- {0}' -f (($sum / $absoluteDeltas.Count).ToString('0.##')))
}

$phaseVarianceRows = @(
    '| Phase | Estimated | Actual | Delta | Notes |'
    '| ----- | --------- | ------ | ----- | ----- |'
)

foreach ($phaseRow in $phaseRows) {
    $phaseName = [string]$phaseRow.Phase
    if ([string]::IsNullOrWhiteSpace($phaseName)) {
        continue
    }

    $estimated = ConvertTo-NullableDecimal -Value ([string]$phaseRow.'Estimated Effort')
    $phaseVarianceRows += ('| {0} | {1} | {2} | {3} | {4} |' -f
        $phaseName.Trim(),
        $(if ($null -eq $estimated) { 'TBD' } else { $estimated.ToString('0.##') }),
        'TBD',
        'TBD',
        ((Get-PhaseVarianceNote -PhaseName $phaseName) -replace '\|', '\|'))
}

$retroContent = @"
# Retrospective: Iteration $iterationLabel

**Schema**: v1
**Date**: $RetroDate

## Estimation Accuracy

$($taskVarianceRows -join [Environment]::NewLine)

**Average variance**: $averageVariance

## Phase Variance

$($phaseVarianceRows -join [Environment]::NewLine)

## Drift Summary

- Total drift events: $($driftSummary.Total)
- Resolved via spec update: $($driftSummary.SpecUpdated)
- Resolved via revert: $($driftSummary.ImplementationRevert)
- Deferred: $($driftSummary.Deferred)
- Escalated to human decision: $($driftSummary.HumanDecision)

## What the Review Left Behind

$($signoffListingLines -join [Environment]::NewLine)

## What Went Well

- Review verdict recorded as **$reviewOverallVerdict** before retrospective started.
- Replace with the concrete practices that improved planning accuracy, execution flow, or governance quality.

## What Didn't Go Well

- Replace with the concrete friction, missed gates, or late-found drift that hurt this iteration.
- Call out any repeatable failure pattern that should be prevented in the next planning ceremony.

## Improvement Actions

1. Owner: TBD | Phase: next planning | Type: process | Expected effect: tighten a measurable workflow weakness.
2. Owner: TBD | Phase: next iteration | Type: implementation | Expected effect: remove one repeated source of friction.

## Calibration Suggestion

- Suggested capacity adjustment: current baseline -> TBD
- Rationale: Replace with evidence from task variance, phase variance, and drift timing.

## Notes

- This artifact was scaffolded from plan.md, state.md, drift-log.md, and review.md for Squad's built-in Retrospective ceremony.
- Replace all TBD placeholders with evidence from the completed iteration before marking the retro phase complete.
"@

Write-MissingFile -TargetPath $retroPath -Content $retroContent -Actions $actions

# W40/DRIFT-006: ONE invocation, not two.
#
# This script used to call the reviewer scaffold twice - once with -PassThru to collect actions, and
# again with -SummaryOnly to print. That was harmless while -SummaryOnly skipped the writes. W40 removed
# that skip (correctly: -SummaryOnly must suppress OUTPUT, not work), which turned the second call into
# a second writing pass. On an accepted iteration the artifact-protection check then saw the files the
# FIRST pass had just created, judged them protected, and diverted all seven to `.pending` - junk in
# every closeout, and worse, it trained the reader to ignore the pending warning that exists to be read.
#
# W40 reported precisely what it completed, which is why this was findable. The reporting moved here so
# there is still exactly one call.
$reviewerArtifactActions = @()
try {
    $reviewerArtifactActions = @(
        & $reviewerArtifactScriptPath `
            -IterationDirectory $resolvedIterationDirectory `
            -PassThru `
            -SummaryOnly `
            -KeepAccepted `
            -DryRun:$DryRun
    )
    if ($LASTEXITCODE -ne 0) { throw "reviewer-artifact scaffold exited with code $LASTEXITCODE" }
}
catch {
    # W40: REPORT WHAT COMPLETED, NOT JUST THAT SOMETHING FAILED.
    #
    # retro.md is already written by the time this sub-step runs. When the sub-step threw, this script
    # exited non-zero having half-succeeded, and the exit code alone could not tell a caller which half
    # - so the missing reviewer artifacts went unnoticed until the closeout validator refused, at a
    # gate, much later. Atomicity is not available here (retro.md is a legitimate independent output),
    # so the alternative obligation applies: say precisely what landed and what did not.
    Write-Host ''
    Write-Host 'PARTIAL SCAFFOLD - this run completed some of its work and not the rest.' -ForegroundColor Yellow
    Write-Host ('  WROTE:     {0}' -f $retroPath) -ForegroundColor Yellow
    Write-Host '  DID NOT WRITE: the reviewer closeout artifacts (code-map.md, dependency-report.md,' -ForegroundColor Yellow
    Write-Host '                 coverage-evidence.md, reviewer-index.md, review-diagrams.md).' -ForegroundColor Yellow
    Write-Host ('  REASON:    {0}' -f $_.Exception.Message) -ForegroundColor Yellow
    Write-Host '  The retro artifact above is valid and does not need redoing. Re-run only the reviewer' -ForegroundColor Yellow
    Write-Host ('             artifacts: {0} -IterationDirectory {1}' -f $reviewerArtifactScriptPath, $resolvedIterationDirectory) -ForegroundColor Yellow
    exit 1
}

foreach ($action in $reviewerArtifactActions) {
    if ($null -eq $action) {
        continue
    }

    Add-ScaffoldAction -Actions $actions -Action ([string]$action.Action) -Path ([string]$action.Path)
}

if ($PassThru) {
    $actions
    return
}

$actions | Select-Object Action, Path | Format-Table -AutoSize
Write-Host ("Retro artifact scaffold {0} for {1}" -f ($(if ($DryRun) { 'previewed' } else { 'completed' }), $retroPath)) -ForegroundColor Green
exit 0
