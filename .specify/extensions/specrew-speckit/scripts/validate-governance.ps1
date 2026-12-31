[CmdletBinding()]
param(
    [string]$ProjectPath = (Get-Location).Path,
    [string[]]$IterationPath,
    [switch]$ChangedOnly,
    [switch]$FullRun,
    [switch]$NoCacheRead,
    [switch]$NoParallel,
    [int]$ThrottleLimit = 6,
    [switch]$IncludeClosed,
    [switch]$RebuildClosedIndex,
    [AllowEmptyString()][string]$ResponseText = '',
    [string]$BoundaryName,
    [ValidateSet('auto', 'boundary-handoff', 'narration')][string]$ResponseScope = 'auto',
    [ValidateSet('soft-warning', 'validation-fail')][string]$BarePathBoundaryHandoffSeverity,
    # FR-009: write the run's findings (iteration id, rule, severity; each message only as a hash)
    # to this JSON file, for the nightly's tracking-issue notifier.
    [string]$FindingsJsonPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$sharedGovernancePath = Join-Path $PSScriptRoot 'shared-governance.ps1'
if (-not (Test-Path -LiteralPath $sharedGovernancePath -PathType Leaf)) {
    throw "Missing shared governance helper '$sharedGovernancePath'."
}
. $sharedGovernancePath

$script:ValidatorCommand = 'validate-governance'
$script:ValidatorSoftWarnings = 0
$script:ValidatorMediumWarnings = 0
$script:ValidatorStartTime = [System.Diagnostics.Stopwatch]::StartNew()
$script:ValidatorMode = 'unscoped'
$script:ValidatorIterationsValidated = 0
# Feature 207 iteration 002 T004: set when the run had iterations in scope and judged none of them.
$script:ValidatorNothingJudgedLine = ''
$script:ValidatorTriggerSource = if ($env:CI) { 'ci' } else { 'local' }
$script:ValidatorFindingRecords = New-Object System.Collections.Generic.List[object]

function Add-ValidatorFindingRecord {
    # FR-009: one finding for the findings file. The iteration is "<feature>/<NNN>" for a path under
    # specs/<feature>/iterations/<NNN>, else "(repository)". The rule is the failure's category; a message
    # with no category is "uncategorized". Every message contributes only a hash of its normalized text, never the text.
    param(
        [AllowNull()][string]$TargetPath,
        [AllowNull()][string]$ProjectRoot,
        [AllowNull()][string]$Message,
        [string]$Rule = ''
    )
    $iteration = '(repository)'
    if (-not [string]::IsNullOrWhiteSpace($TargetPath)) {
        # A target is a file-system path: only the platform's separator becomes '/' (feature 207 round 5 sweep).
        $normalizedTarget = ([string]$TargetPath).Replace([System.IO.Path]::DirectorySeparatorChar, '/')
        if ($normalizedTarget -match 'specs/([^/]+)/iterations/([^/]+?)/?$') {
            $iteration = '{0}/{1}' -f $Matches[1], (Normalize-SpecrewIterationNumber -IterationNumber $Matches[2])
        }
    }
    $text = if ($null -eq $Message) { '' } else { [string]$Message }
    if ([string]::IsNullOrWhiteSpace($Rule) -and $text -match '\bcategory=([^\s|]+)') {
        $Rule = $Matches[1]
    }
    $Rule = (([string]$Rule).ToLowerInvariant() -replace '[^a-z0-9-]+', '-').Trim('-')
    $record = [ordered]@{ iteration = $iteration; rule = $Rule; severity = 'error' }
    if ([string]::IsNullOrWhiteSpace($Rule)) {
        $record['rule'] = 'uncategorized'
    }
    # Every error with a message carries a hash of its normalized text (project root
    # removed, separators and whitespace normalized), never the text, so two different failures in one category
    # and iteration are two different findings.
    if (-not [string]::IsNullOrWhiteSpace($text) -or [string]::IsNullOrWhiteSpace($Rule)) {
        $normalized = $text
        if (-not [string]::IsNullOrWhiteSpace($ProjectRoot)) {
            $normalized = $normalized.Replace([string]$ProjectRoot, '').Replace((([string]$ProjectRoot) -replace '\\', '/'), '')
        }
        $normalized = (($normalized -replace '\\', '/') -replace '\s+', ' ').Trim()
        $hashBytes = [System.Security.Cryptography.SHA256]::HashData([System.Text.Encoding]::UTF8.GetBytes($normalized))
        $record['message_hash'] = ([System.BitConverter]::ToString($hashBytes) -replace '-', '').Substring(0, 16).ToLowerInvariant()
    }
    $script:ValidatorFindingRecords.Add([pscustomobject]$record) | Out-Null
}

function Write-ValidatorFindingsFile {
    # FR-009: a red run is never written as an empty list; a stop with no recorded finding is written as one
    # repository finding named by -FailureRule.
    param([int]$ExitCode, [string]$FailureRule)
    if ([string]::IsNullOrWhiteSpace($FindingsJsonPath)) {
        return
    }
    try {
        $records = @()
        if ($ExitCode -ne 0) {
            if ($script:ValidatorFindingRecords.Count -eq 0) {
                $rule = if ([string]::IsNullOrWhiteSpace($FailureRule)) { 'validator-failed' } else { $FailureRule }
                Add-ValidatorFindingRecord -TargetPath $null -ProjectRoot $null -Message $null -Rule $rule
            }
            $records = @($script:ValidatorFindingRecords.ToArray())
        }
        $directory = Split-Path -Parent ([System.IO.Path]::GetFullPath($FindingsJsonPath))
        if (-not [string]::IsNullOrWhiteSpace($directory) -and -not (Test-Path -LiteralPath $directory -PathType Container)) {
            $null = New-Item -ItemType Directory -Path $directory -Force
        }
        $json = [ordered]@{ schema = 'v1'; findings = @($records) } | ConvertTo-Json -Depth 5
        [System.IO.File]::WriteAllText([System.IO.Path]::GetFullPath($FindingsJsonPath), $json, [System.Text.UTF8Encoding]::new($false))
    }
    catch {
        Write-Host ("WARN [findings-file] could not write the findings file: {0}" -f $_.Exception.Message)
    }
}

# Feature 206 T030 (FR-009, bug list items 30 and 34): the repository-level checks that return only a count hand the
# messages they print to this list, so their stop writes each as a hash under its rule and a different failure in the
# same category is a different nightly finding.
$script:ValidatorStopMessages = [System.Collections.Generic.List[string]]::new()

function Add-ValidatorStopMessage {
    param([AllowNull()][AllowEmptyString()][string]$Message)
    if (-not [string]::IsNullOrWhiteSpace($Message)) { $script:ValidatorStopMessages.Add($Message) | Out-Null }
}

function Get-SpecrewRecordApprovalState {
    # Feature 206 T034 (FR-016, design D2-a): whether the boundary a record belongs to (review-signoff for review.md,
    # retro for retro.md) is still waiting for the human's verdict. 'pending': the last authorized boundary is the one right
    # before it, so the record is a normal state. 'decided': that verdict is recorded (or the start context is about another feature
    # or iteration, or cannot be read), so the plan-status check applies as before. 'unknown': .specrew/start-context.json
    # is absent - it is ignored by git, so CI and a fresh clone have none - and the record is accepted with a warning; the
    # local check and the boundary sync's mirror check still hold the line where the file exists.
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$IterationDirectory,
        [Parameter(Mandatory = $true)][ValidateSet('review-signoff', 'retro')][string]$Boundary
    )

    $recordName = if ($Boundary -eq 'retro') { 'retro.md' } else { 'review.md' }
    try { $enforcement = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot } catch { return 'decided' }
    if (-not [bool]$enforcement.Exists) {
        Write-TrustHardeningWarning -Category 'record-before-approval-unverified' -Detail ("{0} beside plan.md's status is accepted, but .specrew/start-context.json is absent (it is not committed), so whether the {1} approval is still pending cannot be read here." -f $recordName, $Boundary)
        return 'unknown'
    }

    $iterationName = Split-Path -Leaf $IterationDirectory
    $featureRef = Split-Path -Leaf (Split-Path -Parent (Split-Path -Parent $IterationDirectory))
    $context = $enforcement.Context
    $session = if ($null -ne $context -and $context.Contains('session_state')) { $context['session_state'] } else { $null }
    if ($null -eq $session) { return 'decided' }
    $sessionFeature = [string]$session['feature_ref']
    $sessionIteration = [string]$session['iteration_number']
    if ($sessionFeature -cne $featureRef) { return 'decided' }
    if (-not [string]::IsNullOrWhiteSpace($sessionIteration) -and $sessionIteration -cne $iterationName) { return 'decided' }
    if ([string]::IsNullOrWhiteSpace($sessionIteration)) {
        # Iteration 002 review round 2, finding 5: a session that names no iteration can be waiting only on the feature's
        # newest iteration; an older iteration's record is judged as decided.
        $iterationsRoot = Split-Path -Parent $IterationDirectory
        $newest = @(Get-ChildItem -LiteralPath $iterationsRoot -Directory -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -match '^\d+$' } | Sort-Object { [int]$_.Name } | Select-Object -Last 1)
        if ($newest.Count -eq 0 -or $newest[0].Name -cne $iterationName) { return 'decided' }
    }

    $effective = $enforcement.EffectiveState
    if ($null -eq $effective) { return 'decided' }
    $last = [string]$effective['last_authorized_boundary']
    $order = @(Get-SpecrewBoundaryOrder)
    $boundaryIndex = [array]::IndexOf($order, $Boundary)
    if ($boundaryIndex -lt 1) { return 'decided' }
    # Iteration 002 review round 2, finding 5: only the approval that comes next is pending - the last authorized boundary
    # is the one right before the record's (before-implement for review.md, review-signoff for retro.md). Any earlier one
    # means the record was written before the work it records was authorized.
    if ($last -ceq $order[$boundaryIndex - 1]) { return 'pending' }
    return 'decided'
}

function Write-ValidatorSummaryAndExit {
    param(
        [AllowNull()]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [int]$ExitCode,

        [int]$HardWarnings = 0,

        # FR-009: the rule a stop with no per-iteration finding is written under in the findings file.
        [string]$FailureRule = '',

        # FR-009: a repository-level stop's own errors. Each is written under -FailureRule as a hash of its
        # normalized text, never the text, so a different failure in the same category is a different finding.
        [AllowNull()]
        [AllowEmptyCollection()]
        [string[]]$FailureMessages = @()
    )

    if ($ExitCode -ne 0) {
        foreach ($failureMessage in @($FailureMessages)) {
            if ([string]::IsNullOrWhiteSpace($failureMessage)) { continue }
            Add-ValidatorFindingRecord -TargetPath $null -ProjectRoot $ProjectRoot -Message $failureMessage -Rule $FailureRule
        }
    }
    Write-ValidatorFindingsFile -ExitCode $ExitCode -FailureRule $FailureRule

    $durationMs = if ($null -ne $script:ValidatorStartTime) {
        [int]$script:ValidatorStartTime.ElapsedMilliseconds
    }
    else {
        0
    }

    if (-not [string]::IsNullOrWhiteSpace($ProjectRoot)) {
        try {
            Write-SpecrewValidatorSummary `
                -ProjectRoot $ProjectRoot `
                -Command $script:ValidatorCommand `
                -SoftWarnings $script:ValidatorSoftWarnings `
                -MediumWarnings $script:ValidatorMediumWarnings `
                -HardWarnings $HardWarnings `
                -DurationMs $durationMs | Out-Null
        }
        catch {
        }
    }

    # Feature 207 iteration 002 T004: a run that judged no iteration says so last, so that its exit code is not read
    # as a pass of iterations it did not look at.
    if ($ExitCode -eq 0 -and -not [string]::IsNullOrWhiteSpace($script:ValidatorNothingJudgedLine)) {
        Write-Host $script:ValidatorNothingJudgedLine
    }
    Write-Output ("[validator-timing] mode={0} elapsed_ms={1} iterations_validated={2} trigger_source={3}" -f $script:ValidatorMode, $durationMs, $script:ValidatorIterationsValidated, $script:ValidatorTriggerSource)
    exit $ExitCode
}

function Get-GitCurrentBranchName {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    $resolvedProjectRoot = Resolve-ProjectPath -Path $ProjectRoot
    $branchOutput = @(& git -C $resolvedProjectRoot branch --show-current 2>$null)
    if ($branchOutput.Count -eq 0) {
        return $null
    }

    $branchName = [string]$branchOutput[0]
    if ([string]::IsNullOrWhiteSpace($branchName)) {
        return $null
    }

    return $branchName.Trim()
}

function Get-ValidatorScopeReasonText {
    param(
        [AllowNull()]
        [string]$Reason,

        [AllowNull()]
        [string]$CurrentBranch
    )

    switch ($Reason) {
        'on-main' {
            if ($CurrentBranch -eq 'master') {
                return 'on master'
            }

            return 'on main'
        }
        'base-ref-undetectable' {
            return 'base-undetectable'
        }
        default {
            return $Reason
        }
    }
}

function Get-ValidatorScopeBanner {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('explicit-targets', 'changed-only', 'auto-scoped', 'full-repo')]
        [string]$Mode,

        [Parameter(Mandatory = $true)]
        [int]$IterationCount,

        [AllowNull()]
        [string]$BaseRef,

        [int]$DiffFileCount = 0,

        [AllowNull()]
        [string]$Reason,

        [AllowNull()]
        [string]$CurrentBranch
    )

    switch ($Mode) {
        'explicit-targets' {
            return "[validator-scope] explicit-targets ($IterationCount iterations)"
        }
        'changed-only' {
            return "[validator-scope] changed-only to $BaseRef...HEAD ($IterationCount iterations, $DiffFileCount files in diff)"
        }
        'auto-scoped' {
            return "[validator-scope] auto-scoped to $BaseRef...HEAD ($IterationCount iterations, $DiffFileCount files in diff)"
        }
        'full-repo' {
            $reasonText = Get-ValidatorScopeReasonText -Reason $Reason -CurrentBranch $CurrentBranch
            return "[validator-scope] full-repo ($reasonText; $IterationCount iterations)"
        }
    }
}

$copilotInstructionsClassifierPath = Join-Path $PSScriptRoot 'Test-CopilotInstructionsChangeType.ps1'
if (-not (Test-Path -LiteralPath $copilotInstructionsClassifierPath -PathType Leaf)) {
    throw "Missing copilot-instructions classifier helper '$copilotInstructionsClassifierPath'."
}
. $copilotInstructionsClassifierPath

$sharedGovernancePath = Join-Path $PSScriptRoot 'shared-governance.ps1'
if (-not (Test-Path -LiteralPath $sharedGovernancePath -PathType Leaf)) {
    throw "Missing shared governance helper '$sharedGovernancePath'."
}
. $sharedGovernancePath

$allowedIterationStatuses = @('planning', 'executing', 'reviewing', 'retro', 'complete', 'abandoned')
$allowedTaskStatuses = @('planned', 'in-progress', 'done', 'needs-rework', 'deferred', 'blocked')
$terminalTaskStatuses = @('done', 'needs-rework', 'deferred', 'blocked')
# Feature 206 T033 (FR-015, design D1-a): `deferred` is a task deferred by a recorded decision; its row names that
# decision (`decision <id>`, an entry in .squad/decisions.md), and it does not count as non-passing.
$allowedReviewTaskVerdicts = @('pass', 'needs-work', 'blocked', 'deferred')
$allowedQualityGateStatuses = @('planned', 'passed', 'failed', 'excepted', 'not-applicable')
$allowedProposalStatuses = @('candidate', 'draft', 'active', 'promoted', 'shipped', 'partially-shipped', 'superseded', 'withdrawn')
$postShipProposalStatuses = @('shipped', 'partially-shipped', 'superseded')
$postShipAmendmentRequiredFields = @('amendment-id', 'date', 'status', 'delta-summary', 'implementation-owner', 'preserve', 'tests-required')
$postShipAmendmentAllowedStatuses = @('proposed', 'accepted-unimplemented', 'active', 'implemented', 'rejected', 'superseded')

function Resolve-IterationTarget {
    param(
        [string]$ResolvedProjectPath,
        [string[]]$ExplicitIterationPaths
    )

    if ($ExplicitIterationPaths -and $ExplicitIterationPaths.Count -gt 0) {
        return @($ExplicitIterationPaths | ForEach-Object { (Resolve-Path -Path (Resolve-ProjectPath -Path $_)).Path })
    }

    $specsPath = Join-Path -Path $ResolvedProjectPath -ChildPath 'specs'
    if (-not (Test-Path -Path $specsPath -PathType Container)) {
        throw "Specs directory not found: $specsPath"
    }

    $targets = Get-ChildItem -Path $specsPath -Directory -Recurse |
        Where-Object { $_.FullName -match '[\\/]iterations[\\/][^\\/]+$' } |
        Where-Object { Test-Path -Path (Join-Path -Path $_.FullName -ChildPath 'plan.md') } |
        Select-Object -ExpandProperty FullName

    if (-not $targets) {
        # Pre-implement / pre-iteration-scaffold state: the spec exists but no iteration plan.md
        # has been written yet (T005 in the typical task plan creates it). This is NORMAL during
        # /speckit.specrew-speckit.after-tasks and the before-implement gate, so we emit a clear
        # INFO line and return zero iterations rather than throwing an "unexpected-validator-error".
        # Downstream checks see zero iterations and skip iteration-scoped work cleanly; the
        # script exits 0 with the summary "0 iterations validated", which is the truth.
        Write-Host ('[validator-info] No iteration directories with plan.md yet under {0}. This is expected pre-implementation; the iteration plan is scaffolded as the first implement task.' -f $specsPath) -ForegroundColor DarkYellow
        return @()
    }

    return @($targets)
}

function Get-MarkdownContent {
    param([string]$Path)

    return @(Get-Content -Path $Path -Encoding UTF8)
}

function Get-MarkdownMetadataValue {
    param(
        [string[]]$Lines,
        [string]$Label
    )

    $pattern = '^\*\*' + [regex]::Escape($Label) + '\*\*:\s*(.+?)\s*$'
    foreach ($line in $Lines) {
        if ($line -match $pattern) {
            return $Matches[1].Trim()
        }
    }

    return $null
}

function Test-DriftLogClassClosure {
    param(
        [Parameter(Mandatory = $true)][string]$DriftPath,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][System.Collections.Generic.List[string]]$Errors
    )

    if (-not (Test-Path -LiteralPath $DriftPath -PathType Leaf)) { return }

    $lines = @(Get-MarkdownContent -Path $DriftPath)
    $schema = [string](Get-MarkdownMetadataValue -Lines $lines -Label 'Schema')
    if ($schema.Trim().ToLowerInvariant() -ne 'v2') {
        # Existing v1 logs predate this contract. Newly scaffolded logs are v2.
        return
    }

    # E117: only what an event says itself counts. The scaffold's template comment names the Class closure line, and it
    # follows the newest event, so that event used to pass without one. Closed comments that start a line are blanked
    # (the line count stays), and an event ends at the next heading of its level or above, outside a code block.
    $lines = @([regex]::Replace(($lines -join "`n"), '(?ms)^[ \t]*<!--.*?-->', { param($comment) $comment.Value -replace '[^\n]', '' }) -split "`n")

    $eventStarts = New-Object System.Collections.Generic.List[int]
    $headings = New-Object System.Collections.Generic.List[int]
    $inCodeBlock = $false
    for ($index = 0; $index -lt $lines.Count; $index++) {
        if ([string]$lines[$index] -match '^\s*(```|~~~)') { $inCodeBlock = -not $inCodeBlock }
        if ([string]$lines[$index] -match '^###[ \t]+DRIFT-') { $eventStarts.Add($index) | Out-Null }
        if (-not $inCodeBlock -and [string]$lines[$index] -match '^#{1,3}[ \t]') { $headings.Add($index) | Out-Null }
    }

    for ($eventIndex = 0; $eventIndex -lt $eventStarts.Count; $eventIndex++) {
        $start = $eventStarts[$eventIndex]
        $end = if (($eventIndex + 1) -lt $eventStarts.Count) { $eventStarts[$eventIndex + 1] - 1 } else { $lines.Count - 1 }
        foreach ($heading in $headings) { if ($heading -gt $start) { $end = [Math]::Min($end, $heading - 1); break } }
        $eventId = ([string]$lines[$start]).TrimStart('#', ' ').Trim()
        $closure = $null
        for ($lineIndex = $start + 1; $lineIndex -le $end; $lineIndex++) {
            if ([string]$lines[$lineIndex] -match '^\s*[-*]\s+\*\*Class closure\*\*:\s*(.*?)\s*$') {
                $closure = [string]$Matches[1]
                break
            }
        }

        if ([string]::IsNullOrWhiteSpace($closure)) {
            $Errors.Add("drift-log.md event '$eventId' is missing required Class closure (name the executable recurrence guard, or write 'NONE — <why>')")
            continue
        }

        $trimmedClosure = $closure.Trim()
        if ($trimmedClosure -match '^(?i:NONE)\b' -and $trimmedClosure -notmatch '^(?i:NONE)\s+[—-]\s+\S.+$') {
            $Errors.Add("drift-log.md event '$eventId' records Class closure as NONE without a reason (expected 'NONE — <why>')")
        }
    }
}

function Get-NormalizedKeyword {
    param([AllowNull()][string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return $null
    }

    $normalized = $Value.ToLowerInvariant()
    if ($normalized -match '(planning|executing|reviewing|retro|complete|abandoned)') {
        return $Matches[1]
    }

    if ($normalized -match '(accepted|needs-rework|blocked)') {
        return $Matches[1]
    }

    return $normalized.Trim()
}

function Get-IterationOrdinal {
    param([AllowNull()][string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return $null
    }

    $candidate = [System.IO.Path]::GetFileName($Value.Trim().TrimEnd('\', '/'))
    if ($candidate -match '^(?<ordinal>\d+)$') {
        return [int]$Matches['ordinal']
    }

    return $null
}

function Test-IterationMeetsCloseoutCutoff {
    param(
        [string]$IterationDirectory,
        [AllowNull()][string]$RequiredSinceIteration
    )

    if (Test-IsNullish $RequiredSinceIteration) {
        return $true
    }

    $cutoffOrdinal = Get-IterationOrdinal -Value $RequiredSinceIteration
    if ($null -eq $cutoffOrdinal) {
        return $true
    }

    $iterationOrdinal = Get-IterationOrdinal -Value $IterationDirectory
    if ($null -eq $iterationOrdinal) {
        return $true
    }

    return $iterationOrdinal -ge $cutoffOrdinal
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

function Normalize-MarkdownCell {
    param([AllowNull()][string]$Value)

    if ($null -eq $Value) {
        return ''
    }

    return $Value.Trim().Trim('`')
}

function Test-ReviewContainsScaffoldReminder {
    param([string[]]$ReviewLines)

    foreach ($line in $ReviewLines) {
        $trimmed = $line.Trim()
        if ($trimmed -eq '- Replace default verdicts with the actual per-task review outcome before closing the review phase.' -or
            $trimmed -eq '- Replace this reminder with either: (a) `No known gaps remain.` or (b) explicit gap entries covering the affected requirement/artifact, whether the gap is fixed now or deferred with approval, and any required spec/plan/tasks updates.') {
            return $true
        }
    }

    return $false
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

function Test-HeadingPresent {
    param(
        [string[]]$Lines,
        [string]$Heading
    )

    $pattern = '^##\s+' + [regex]::Escape($Heading) + '\b'
    return [bool]($Lines | Where-Object { $_ -match $pattern } | Select-Object -First 1)
}

function Get-ProposalFrontMatterBounds {
    param(
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines
    )

    if ($Lines.Count -lt 2 -or $Lines[0].Trim() -ne '---') {
        return $null
    }

    for ($index = 1; $index -lt $Lines.Count; $index++) {
        if ($Lines[$index].Trim() -eq '---') {
            return [pscustomobject]@{
                StartLine = 1
                EndLine   = $index + 1
            }
        }
    }

    return $null
}

function Get-ProposalFrontMatterValue {
    param(
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,

        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    $bounds = Get-ProposalFrontMatterBounds -Lines $Lines
    if ($null -eq $bounds) {
        return $null
    }

    $pattern = '^\s*' + [regex]::Escape($Name) + '\s*:\s*(?<value>.+?)\s*$'
    for ($index = 1; $index -lt ($bounds.EndLine - 1); $index++) {
        if ($Lines[$index] -match $pattern) {
            $value = [string]$Matches['value']
            $value = ($value -replace '\s+#.*$', '').Trim().Trim('"').Trim("'")
            return $value
        }
    }

    return $null
}

function ConvertTo-NormalizedProposalSectionName {
    param([AllowNull()][string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return '(preamble)'
    }

    return (($Value -replace '\s+', ' ').Trim()).ToLowerInvariant()
}

function Get-ProposalTopLevelSectionName {
    param(
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,

        [Parameter(Mandatory = $true)]
        [int]$LineNumber
    )

    if ($LineNumber -le 0 -or $Lines.Count -eq 0) {
        return '(unknown)'
    }

    $bounds = Get-ProposalFrontMatterBounds -Lines $Lines
    if ($null -ne $bounds -and $LineNumber -ge $bounds.StartLine -and $LineNumber -le $bounds.EndLine) {
        return 'frontmatter'
    }

    $maxIndex = [Math]::Min($Lines.Count - 1, $LineNumber - 1)
    $current = '(preamble)'
    for ($index = 0; $index -le $maxIndex; $index++) {
        if ($Lines[$index] -match '^(?<marks>#{1,6})\s+(?<heading>.+?)\s*$') {
            $level = ([string]$Matches['marks']).Length
            if ($level -le 2) {
                $current = ConvertTo-NormalizedProposalSectionName -Value $Matches['heading']
            }
        }
    }

    return $current
}

function Test-AllowedPostShipProposalDirectEdit {
    param(
        [AllowNull()][string]$Section,
        [AllowNull()][string]$LineText
    )

    if ([string]::IsNullOrWhiteSpace($LineText)) {
        return $true
    }

    $normalizedSection = ConvertTo-NormalizedProposalSectionName -Value $Section
    if ($normalizedSection -in @('post-ship amendments', 'status history', 'cross-references', 'errata', 'historical errata', 'typo and link corrections', 'corrections')) {
        return $true
    }

    if ($normalizedSection -eq 'frontmatter') {
        return [bool]($LineText -match '^\s*(?:status|superseded-by|supersedes|replaced-by|replacement-proposal|replacement|discussion)\s*:')
    }

    return $false
}

function Get-ProposalDiffChangedLines {
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$BaseRef,
        [Parameter(Mandatory = $true)][string]$RelativePath
    )

    $diffArgs = @('diff', '--unified=0', '--diff-filter=ACMRT', "$BaseRef...HEAD", '--', $RelativePath)
    $diffLines = @(& git -C $ProjectRoot @diffArgs 2>$null)
    if ($LASTEXITCODE -ne 0) {
        return @()
    }

    $changes = New-Object System.Collections.Generic.List[object]
    $oldCursor = 0
    $newCursor = 0
    foreach ($lineObject in $diffLines) {
        $line = [string]$lineObject
        $hunkMatch = [regex]::Match($line, '^@@\s+-(?<oldStart>\d+)(?:,(?<oldCount>\d+))?\s+\+(?<newStart>\d+)(?:,(?<newCount>\d+))?\s+@@')
        if ($hunkMatch.Success) {
            $oldCursor = [int]$hunkMatch.Groups['oldStart'].Value
            $newCursor = [int]$hunkMatch.Groups['newStart'].Value
            continue
        }

        if ($line.StartsWith('+++') -or $line.StartsWith('---')) {
            continue
        }

        if ($line.StartsWith('+')) {
            $null = $changes.Add([pscustomobject]@{
                    Side       = 'current'
                    LineNumber = $newCursor
                    Text       = $line.Substring(1)
                })
            $newCursor++
            continue
        }

        if ($line.StartsWith('-')) {
            $null = $changes.Add([pscustomobject]@{
                    Side       = 'baseline'
                    LineNumber = $oldCursor
                    Text       = $line.Substring(1)
                })
            $oldCursor++
            continue
        }

        if ($line.StartsWith(' ')) {
            $oldCursor++
            $newCursor++
        }
    }

    return $changes.ToArray()
}

function Get-GitBlobLines {
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$Ref,
        [Parameter(Mandatory = $true)][string]$RelativePath
    )

    $blobText = @(& git -C $ProjectRoot show "$Ref`:$RelativePath" 2>$null)
    if ($LASTEXITCODE -ne 0) {
        return @()
    }

    return @($blobText | ForEach-Object { [string]$_ })
}

function Get-PostShipAmendmentSection {
    param(
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines
    )

    $startIndex = -1
    for ($index = 0; $index -lt $Lines.Count; $index++) {
        if ($Lines[$index] -match '^##\s+Post-Ship Amendments\b') {
            $startIndex = $index
            break
        }
    }

    if ($startIndex -lt 0) {
        return $null
    }

    $sectionLines = New-Object System.Collections.Generic.List[string]
    for ($index = $startIndex + 1; $index -lt $Lines.Count; $index++) {
        if ($Lines[$index] -match '^##\s+') {
            break
        }

        $null = $sectionLines.Add($Lines[$index])
    }

    return [pscustomobject]@{
        StartLine = $startIndex + 2
        Lines     = $sectionLines.ToArray()
    }
}

function Get-PostShipAmendmentField {
    param([AllowNull()][string]$Line)

    if ([string]::IsNullOrWhiteSpace($Line)) {
        return $null
    }

    $fieldPattern = '(?<key>amendment-id|date|status|delta-summary|implementation-owner|preserve|tests-required)'
    $bulletMatch = [regex]::Match($Line, '^\s*(?:[-*]\s*)?(?:\*\*)?' + $fieldPattern + '(?:\*\*)?\s*:\s*(?<value>.*?)\s*$', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
    if ($bulletMatch.Success) {
        return [pscustomobject]@{
            Key   = $bulletMatch.Groups['key'].Value.ToLowerInvariant()
            Value = $bulletMatch.Groups['value'].Value.Trim()
        }
    }

    $tableMatch = [regex]::Match($Line, '^\s*\|\s*' + $fieldPattern + '\s*\|\s*(?<value>[^|]+)\|', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
    if ($tableMatch.Success) {
        return [pscustomobject]@{
            Key   = $tableMatch.Groups['key'].Value.ToLowerInvariant()
            Value = $tableMatch.Groups['value'].Value.Trim()
        }
    }

    return $null
}

function Get-PostShipAmendmentRecords {
    param(
        [AllowNull()]
        [object]$Section
    )

    if ($null -eq $Section) {
        return @()
    }

    $records = New-Object System.Collections.Generic.List[object]
    $current = [ordered]@{}
    $currentStartLine = [int]$Section.StartLine

    for ($index = 0; $index -lt $Section.Lines.Count; $index++) {
        $field = Get-PostShipAmendmentField -Line $Section.Lines[$index]
        if ($null -eq $field) {
            continue
        }

        if ($field.Key -eq 'amendment-id' -and $current.Count -gt 0 -and $current.Contains('amendment-id')) {
            $null = $records.Add([pscustomobject]@{
                    StartLine = $currentStartLine
                    Fields    = $current
                })
            $current = [ordered]@{}
            $currentStartLine = [int]$Section.StartLine + $index
        }

        if ($current.Count -eq 0) {
            $currentStartLine = [int]$Section.StartLine + $index
        }

        $current[$field.Key] = $field.Value
    }

    if ($current.Count -gt 0) {
        $null = $records.Add([pscustomobject]@{
                StartLine = $currentStartLine
                Fields    = $current
            })
    }

    return $records.ToArray()
}

function Test-PostShipAmendmentRecords {
    param(
        [Parameter(Mandatory = $true)][string]$RelativePath,
        [AllowNull()][object]$Section
    )

    $records = @(Get-PostShipAmendmentRecords -Section $Section)
    foreach ($record in $records) {
        $fields = $record.Fields
        $amendmentId = if ($fields.Contains('amendment-id') -and -not [string]::IsNullOrWhiteSpace([string]$fields['amendment-id'])) {
            [string]$fields['amendment-id']
        }
        else {
            '(missing amendment-id)'
        }

        $missingFields = @(
            $postShipAmendmentRequiredFields |
                Where-Object {
                    -not $fields.Contains($_) -or [string]::IsNullOrWhiteSpace([string]$fields[$_])
                }
        )
        if ($missingFields.Count -gt 0) {
            Write-PostShipProposalWarning -Category 'malformed-amendment' -Detail ("{0} amendment {1} is missing required fields: {2}" -f $RelativePath, $amendmentId, ($missingFields -join ', '))
        }

        if ($fields.Contains('status') -and -not [string]::IsNullOrWhiteSpace([string]$fields['status'])) {
            $status = ([string]$fields['status']).Trim().ToLowerInvariant()
            if ($status -notin $postShipAmendmentAllowedStatuses) {
                Write-PostShipProposalWarning -Category 'malformed-amendment' -Detail ("{0} amendment {1} has invalid status '{2}' (expected one of: {3})" -f $RelativePath, $amendmentId, $status, ($postShipAmendmentAllowedStatuses -join ', '))
            }
        }
    }
}

function Test-PostShipProposalAmendmentGovernance {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    $baseRef = Get-SpecrewLocalScopeBaseRef -ProjectRoot $ProjectRoot
    if ([string]::IsNullOrWhiteSpace($baseRef)) {
        return
    }

    # NUL-separated, through the shared reader, and no path is trimmed (feature 207 round 5 sweep, group #7): read as
    # lines, a shipped proposal whose name git quotes looked deleted, its baseline could not be read, and a body edit to it
    # escaped this check without a word.
    $diffArgs = @('diff', '--name-only', '-z', '--diff-filter=ACMRTD', "$baseRef...HEAD", '--', 'proposals/*.md')
    $diffRun = Invoke-SpecrewGitNulRecords -ProjectRoot $ProjectRoot -Arguments $diffArgs
    $changedProposalFiles = @($diffRun.Records | Where-Object { $_ -ne 'proposals/INDEX.md' })
    if (-not $diffRun.Ok -or $changedProposalFiles.Count -eq 0) {
        return
    }

    # Ordinal dedup: `-CaseSensitive` leaves Sort-Object culture-aware, so two byte-distinct proposal
    # paths that are culture-equivalent collapse and one proposal goes ungoverned (DRIFT-198-I009-033).
    $proposalOrder = [Collections.Generic.List[string]]::new()
    $proposalSeen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($candidatePath in @($changedProposalFiles)) {
        if ([string]::IsNullOrWhiteSpace($candidatePath)) { continue }
        if ($proposalSeen.Add([string]$candidatePath)) { $proposalOrder.Add([string]$candidatePath) }
    }
    $proposalOrder.Sort([StringComparer]::Ordinal)

    foreach ($relativePath in $proposalOrder) {
        # git's name, found with Path.Combine and read through [IO.File]: off Windows, Join-Path and the path cmdlets read
        # a '\' in it as a separator, even with -LiteralPath, so an edited 'proposals/9xx-a\b.md' was reported as deleted
        # (review round 6 sweep, G1). The base matches: Get-SpecrewLocalScopeBaseRef scopes only a project at the top level.
        $proposalPath = [System.IO.Path]::Combine($ProjectRoot, $relativePath)

        # Baseline (pre-change) status from the base ref. A shipped/superseded baseline keeps the
        # proposal post-ship-governed even if this change downgraded its status to a mutable one,
        # or deleted the file, in an attempt to slip the body-edit / removal past the check.
        $baselineLines = @(Get-GitBlobLines -ProjectRoot $ProjectRoot -Ref $baseRef -RelativePath $relativePath)
        $baselineStatus = Get-ProposalFrontMatterValue -Lines $baselineLines -Name 'status'
        $normalizedBaselineStatus = if ([string]::IsNullOrWhiteSpace($baselineStatus)) { '' } else { $baselineStatus.Trim().ToLowerInvariant() }
        $baselineIsPostShip = $normalizedBaselineStatus -in $postShipProposalStatuses

        # Deletion bypass: removing a shipped/superseded proposal entirely. Supersede via a new
        # proposal, do not delete.
        if (-not [System.IO.File]::Exists($proposalPath)) {
            if ($baselineIsPostShip) {
                Write-PostShipProposalWarning -Category 'normative-body-edit' -Detail ("{0} ({1} proposal) was deleted; shipped/superseded proposals must be superseded via a new/superseding proposal, not removed." -f $relativePath, $normalizedBaselineStatus)
            }
            continue
        }

        $currentLines = @([System.IO.File]::ReadAllLines($proposalPath, [System.Text.Encoding]::UTF8))
        $status = Get-ProposalFrontMatterValue -Lines $currentLines -Name 'status'
        $normalizedStatus = if ([string]::IsNullOrWhiteSpace($status)) { '' } else { $status.Trim().ToLowerInvariant() }
        if ($normalizedStatus -notin $allowedProposalStatuses) {
            if (-not $baselineIsPostShip) {
                Write-PostShipProposalWarning -Category 'proposal-status' -Detail ("{0} has missing or unknown status '{1}'; skipped shipped/superseded mutability checks." -f $relativePath, $(if ([string]::IsNullOrWhiteSpace($status)) { '(missing)' } else { $status }))
                continue
            }
            # Invalid-status downgrade bypass (Codex C2, #1761): when the baseline was
            # shipped/superseded, a same-change downgrade to a missing/unknown current status
            # (e.g. 'parked') must NOT skip the body-edit check -- the baseline status still
            # governs. Warn about the invalid status, then fall through so the baseline-governed
            # mutability check below still runs.
            Write-PostShipProposalWarning -Category 'proposal-status' -Detail ("{0} has missing or unknown status '{1}'; baseline status '{2}' still governs post-ship mutability checks." -f $relativePath, $(if ([string]::IsNullOrWhiteSpace($status)) { '(missing)' } else { $status }), $normalizedBaselineStatus)
        }

        # Downgrade bypass: governance applies when EITHER the current or the baseline status is
        # shipped/superseded (the baseline arm catches a same-change shipped->mutable downgrade).
        $currentIsPostShip = $normalizedStatus -in $postShipProposalStatuses
        if (-not $currentIsPostShip -and -not $baselineIsPostShip) {
            continue
        }
        $governedStatus = if ($currentIsPostShip) { $normalizedStatus } else { $normalizedBaselineStatus }

        $amendmentSection = Get-PostShipAmendmentSection -Lines $currentLines
        Test-PostShipAmendmentRecords -RelativePath $relativePath -Section $amendmentSection

        $changedLines = @(Get-ProposalDiffChangedLines -ProjectRoot $ProjectRoot -BaseRef $baseRef -RelativePath $relativePath)
        $unsafeSections = New-Object System.Collections.Generic.List[string]

        foreach ($change in $changedLines) {
            $linesForSection = if ($change.Side -eq 'baseline') { $baselineLines } else { $currentLines }
            $section = Get-ProposalTopLevelSectionName -Lines $linesForSection -LineNumber ([int]$change.LineNumber)
            if (Test-AllowedPostShipProposalDirectEdit -Section $section -LineText ([string]$change.Text)) {
                continue
            }

            $sectionLabel = if ([string]::IsNullOrWhiteSpace($section)) { '(unknown)' } else { $section }
            if (-not $unsafeSections.Contains($sectionLabel)) {
                $null = $unsafeSections.Add($sectionLabel)
            }
        }

        if ($unsafeSections.Count -gt 0) {
            Write-PostShipProposalWarning -Category 'normative-body-edit' -Detail ("{0} changed {1} proposal sections outside Post-Ship Amendments: {2}. Use a Post-Ship Amendments entry or a new/superseding proposal; direct edits are limited to typo/link/errata/status-history/cross-reference/supersession metadata." -f $relativePath, $governedStatus, (($unsafeSections.ToArray() | Sort-Object) -join ', '))
        }
    }
}

function Get-ActiveGapLedgerLines {
    param([string[]]$ReviewLines)

    $gapLedgerLines = @(Get-MarkdownSectionLines -Lines $ReviewLines -Heading 'Gap Ledger')
    $activeLines = New-Object System.Collections.Generic.List[string]
    foreach ($line in $gapLedgerLines) {
        $trimmed = $line.Trim()
        if ([string]::IsNullOrWhiteSpace($trimmed) -or $trimmed -eq 'No known gaps remain.' -or $trimmed -eq '---') {
            continue
        }

        $null = $activeLines.Add($trimmed)
    }

    return $activeLines.ToArray()
}

function Test-ReviewDerivedIndependenceBlock {
    # W34-A. The independence claim is a function of the store, so it is recomputed rather than read.
    # Anything may emit the block; a hand-edited one fails here, which is what makes emitting it safe.
    #
    # FAIL-OPEN ON ABSENCE: a record without the block is not refused - the same reasoning that gives
    # W33 and W34-B their fail-open cases, since every record written before this existed has none.
    param(
        # A markdown record is mostly blank lines, and a bare [string[]] refuses an array that
        # contains one - so without this the check throws on every real review.md rather than
        # reading it. Caught by a fixture whose body had a blank line in it.
        [AllowEmptyString()][string[]]$ReviewLines,
        [string]$ProjectRoot,
        [string]$IterationDirectory,
        [System.Collections.Generic.List[string]]$Errors
    )
    if ($null -eq $ReviewLines -or @($ReviewLines).Count -eq 0) { return }
    if (-not (Get-Command -Name 'Get-SpecrewEmbeddedIndependenceBlock' -ErrorAction SilentlyContinue)) { return }
    $embedded = Get-SpecrewEmbeddedIndependenceBlock -ReviewLines $ReviewLines
    if ([string]::IsNullOrWhiteSpace($embedded)) {
        # ITEM 6 / RAMP. An absent block is not silence and it is not automatically a refusal.
        #
        # The exposure this closes is not the boundary - the signoff gate is already fail-closed and its
        # override phrase is tree-bound and prompt-captured, so an out-of-band review cannot advance
        # anything. What is exposed is the MAINTAINER'S DECISION: the override asks whether accepting
        # partial coverage is safe, and the only input to that judgement is prose written by the party
        # under review. This puts the machine-derived truth on the same page as the claim.
        #
        # THE RAMP PROMOTES ITSELF, rather than waiting on a date or a hand-touched list. A record
        # written after W34-A landed carries an observed authorship fact BY CONSTRUCTION; one written
        # before does not. So new records meet the full standard immediately and old ones warn, with no
        # migration step and no false-positive path - the block always renders, including to "No run
        # qualifies", so there is no legitimate case where authorship is observed and nothing derives.
        #
        # Erroring from the start would wedge the gate shut on every project already holding a
        # review.md, which is the same call made for W33's fail-open cases and for W34-B's
        # `unattributed`. A warning that can never become an error is decoration; this one becomes one
        # the moment the project moves forward.
        $observedAuthorship = 'unattributed'
        if ((Get-Command -Name 'Get-SpecrewReviewAuthorship' -ErrorAction SilentlyContinue) -and
            -not [string]::IsNullOrWhiteSpace($IterationDirectory)) {
            $recordPath = Join-Path $IterationDirectory 'review.md'
            if (Test-Path -LiteralPath $recordPath -PathType Leaf) {
                $relativeRecord = try { ([IO.Path]::GetRelativePath($ProjectRoot, (Resolve-Path -LiteralPath $recordPath).Path)).Replace([char]92, [char]47) } catch { '' }
                if (-not [string]::IsNullOrWhiteSpace($relativeRecord)) {
                    $observedAuthorship = [string](Get-SpecrewReviewAuthorship -ProjectRoot $ProjectRoot -ReviewPath $relativeRecord).state
                }
            }
        }
        $derivedForAbsent = Get-SpecrewDerivedIndependenceBlock -ProjectRoot $ProjectRoot
        if ($observedAuthorship -cne 'unattributed') {
            $Errors.Add(("review.md carries no derived independent-review block, and this record was written after the block existed (its authorship was observed: {0}). The block states the machine-checkable part of the independence claim and is recomputed at validation, so it belongs beside whatever the record asserts. Paste the block below into review.md exactly as printed - pasting it unchanged is the intended remedy, and an edited copy is refused again:{1}{2}" -f $observedAuthorship, [Environment]::NewLine, $derivedForAbsent))
        }
        else {
            Write-TrustHardeningWarning -Category 'review-independence-block-absent' -Detail (
                "review.md carries no derived independent-review block, so nothing in this record has been checked against what the review store actually holds. Absent is not clean. This record predates the block; records written from now on are refused without it. The store currently derives:" + [Environment]::NewLine + $derivedForAbsent)
        }
        return
    }
    # THE BLOCK IS COMPARED ONLY WHERE A REVIEW STORE EXISTS (feature 207 iteration 003; B5F-049).
    #
    # The store is never committed, so a clean checkout of the commit that holds this record - CI, a
    # fresh clone - has none. Deriving from that empty place gives "No run ... qualifies", which never
    # equals a block that names the run the project really ran: the record was refused in CI WITH its
    # block and refused in the project WITHOUT it (the absence arm above), so no record passed both.
    #
    # NARROW ON PURPOSE: only a checkout with no store folder at all is left uncompared, the same test
    # Test-ReviewCitedRunEvidence makes before it reads a cited run. A store folder that holds no run
    # is still a store and still compares. Where a store exists nothing here changes.
    #
    # THE LIMIT: a block edited by hand is refused only where a review store exists. The project that
    # ran the review, and the sign-off made there, still recompute it.
    $reviewStoreRoot = Join-Path $ProjectRoot '.specrew/review/authority/campaigns'
    if (-not (Test-Path -LiteralPath $reviewStoreRoot -PathType Container)) {
        Write-TrustHardeningWarning -Category 'review-independence-block-not-recomputed' -Detail (
            "review.md carries a derived independent-review block, and it was not recomputed here: this checkout holds no review store (.specrew/review/authority/campaigns), which is never committed. The block is compared with the store in the project that ran the review; nothing in this checkout can confirm it or contradict it.")
        return
    }
    $derived = Get-SpecrewDerivedIndependenceBlock -ProjectRoot $ProjectRoot
    if ([string]$embedded -cne [string]$derived) {
        $Errors.Add(("review.md carries a derived independent-review block that does not match what this project's review store derives. The block states the machine-checkable part of the independence claim and is recomputed at validation, so a copy that differs from the derived one is refused. To replace it, paste the derived block below exactly as printed - pasting it unchanged is the intended remedy - or remove it and state plainly what the record's independence rests on. Derived:{0}{1}" -f [Environment]::NewLine, $derived))
    }
}

function Test-ClosedIterationSeals {
    # W51 part 3. Closed iterations are SKIPPED from iteration validation - their recorded state is
    # history - but history refusing silent edits is exactly why they can be skipped safely. This
    # walks only the iterations that carry a seal, so pre-seal closeouts stay fail-open, and an
    # active iteration (no seal yet) is never touched.
    param(
        [string]$ProjectRoot,
        [System.Collections.Generic.List[string]]$Errors
    )
    if ([string]::IsNullOrWhiteSpace($ProjectRoot)) { return }
    if (-not (Get-Command -Name 'Test-SpecrewIterationSealIntegrity' -ErrorAction SilentlyContinue)) { return }
    $specsRoot = Join-Path $ProjectRoot 'specs'
    if (-not (Test-Path -LiteralPath $specsRoot -PathType Container)) { return }
    foreach ($seal in @(Get-ChildItem -Path $specsRoot -Filter '.specrew-iteration-seal.json' -Recurse -File -Force -ErrorAction SilentlyContinue)) {
        $iterationDir = Split-Path -Parent $seal.FullName
        $state = $null
        try { $state = Test-SpecrewIterationSealIntegrity -IterationDirectory $iterationDir }
        catch { continue }
        if ($null -eq $state -or -not [bool]$state.checked) { continue }
        $touched = @(@($state.drifted) + @($state.missing) + @($state.added))
        if ($touched.Count -eq 0) { continue }
        $shown = @($touched | Select-Object -First 4) -join ', '
        if ($touched.Count -gt 4) { $shown = "$shown (+$($touched.Count - 4) more)" }
        $relativeIteration = try { ([IO.Path]::GetRelativePath($ProjectRoot, $iterationDir)).Replace([char]92, [char]47) } catch { $iterationDir }
        # THE REFUSAL NAMES ITS REMEDY (B4F-023 put this gate in B4F-017's family: a correct, specific refusal
        # with nowhere to go). Two remedies, by who made the edit: a session's stray write is reverted; the
        # product's own authorized write - the closeout verdict's advance, a closeout re-render - is re-sealed
        # with `specrew reseal`, which prints what drifted before and proves nothing is touched after. The
        # handover journal's `sealed-iteration-resealed` / `sealed-iteration-write-skipped` rows say which it was.
        $Errors.Add(("Closed iteration {0} was edited after its closeout seal: {1}. A closed iteration's records are preserved history - the state the human's verdict accepted - and a later edit silently rewrites what was approved. If a session made the edit, revert it (git checkout -- <file>) or record what needs to change as a drift entry in the ACTIVE iteration's drift-log.md, where new facts belong. If the product's own closeout machinery made it (.specrew/runtime/handover-journal.jsonl names the writer), re-seal it: specrew reseal --feature {2} --iteration {3}. Deliberately superseding closed history is the human's act, not a session's: until the governed supersede mechanism ships, their explicit instruction recorded in the active drift log is the path." -f $relativeIteration, $shown, $(if ($relativeIteration -match '^specs/([^/]+)/iterations/([^/]+)$') { $Matches[1] } else { '<feature>' }), $(if ($relativeIteration -match '^specs/([^/]+)/iterations/([^/]+)$') { $Matches[2] } else { '<NNN>' }))) | Out-Null
    }
}

function Test-DeployedExtensionIntegrity {
    # W43. Every guarantee this validator makes assumes IT ran as shipped. A downstream agent
    # hand-patched a deployed scaffold during the 2026-08-21 walk to clear a blocker - its fix was
    # right and it said so - and nothing would have detected the same edit to this file.
    #
    # An ERROR, not a warning: a modified validator is not information to reconcile, it is a reason to
    # distrust the run. The remedy is named, and it is one the reader can perform.
    param(
        [string]$ProjectRoot,
        [System.Collections.Generic.List[string]]$Errors
    )
    if ([string]::IsNullOrWhiteSpace($ProjectRoot)) { return }
    if (-not (Get-Command -Name 'Test-SpecrewDeployedExtensionIntegrity' -ErrorAction SilentlyContinue)) { return }
    $state = $null
    try { $state = Test-SpecrewDeployedExtensionIntegrity -ProjectRoot $ProjectRoot }
    catch { return }
    if ($null -eq $state -or -not [bool]$state.checked) { return }
    $drifted = @($state.drifted)
    $missing = @($state.missing)
    if (@($drifted).Count -eq 0 -and @($missing).Count -eq 0) { return }
    $detail = @()
    if (@($drifted).Count -gt 0) { $detail += ('modified: ' + ((@($drifted) | Select-Object -First 5) -join ', ')) }
    if (@($missing).Count -gt 0) { $detail += ('missing: ' + ((@($missing) | Select-Object -First 5) -join ', ')) }
    $Errors.Add(("The deployed Specrew machinery under .specify/extensions/specrew-speckit does not match what was installed ({0}). Everything this validator reports assumes those files run as shipped, so a local edit to them makes this run's result unreliable rather than merely different. Restore them with: specrew update --project-path `"{1}`"  (from PowerShell). If the edit was deliberate and you want to keep it, make it in the Specrew repository and reinstall - a project-local patch is overwritten by the next update and is invisible to everyone else." -f ($detail -join '; '), $ProjectRoot)) | Out-Null
}

function Test-ScaffoldPendingSiblings {
    # W41: A GENERATED ARTIFACT DIVERTED TO `.pending` MUST NOT WAIT IN SILENCE.
    #
    # When an iteration is already accepted, the reviewer scaffold protects the existing artifact and
    # writes what it WOULD have produced to `<name>.pending`. That is the right call - overwriting an
    # artifact under an accepted verdict would silently alter accepted evidence - but the only notice
    # was a WARN at scaffold time, which scrolls past. Nothing else in the lifecycle ever mentioned the
    # file again, so a generated version could sit beside an accepted one indefinitely.
    #
    # Raised while deciding a related migration question: whether a project that hand-authored these
    # artifacts to work around a crash would ever receive generated versions. For the five closeout
    # artifacts it does - they are written by the UPDATING writer, so an unaccepted iteration simply
    # gets overwritten. The gap was not there; it was here, one door along.
    #
    # A WARNING, not an error: a `.pending` sibling is information for a human to reconcile, not a
    # governance failure. Refusing on it would block closeout on a file the scaffold itself created.
    param(
        [string]$IterationDirectory,
        [System.Collections.Generic.List[string]]$Errors
    )
    if ([string]::IsNullOrWhiteSpace($IterationDirectory)) { return }
    if (-not (Test-Path -LiteralPath $IterationDirectory -PathType Container)) { return }
    $pending = @(Get-ChildItem -LiteralPath $IterationDirectory -Filter '*.pending' -File -ErrorAction SilentlyContinue |
            ForEach-Object { $_.Name })
    if (@($pending).Count -eq 0) { return }
    Write-TrustHardeningWarning -Category 'scaffold-pending-artifact' -Detail (
        ("the scaffold produced a generated version of {0} artifact(s) and could not write it, because this iteration is already accepted and overwriting accepted evidence would be silent: {1}. Each is the content the generator would have written. Compare it with the accepted artifact and either fold in what it adds or delete the .pending file - leaving it is the only outcome that decides nothing." -f @($pending).Count, (@($pending) -join ', ')))
}

function Test-ReviewRecordAuthorship {
    # W34-B. Report the observed authorship of the review record. It LABELS, it does not launder: a
    # record written by the implementing session becomes honest about that, not clean.
    #
    # A WARNING, not an error, and deliberately so. The observation says who wrote the verdict; it
    # does not say the verdict is wrong, and refusing every such record would fail closed on the
    # unreviewable past - the same reasoning that gives W33 its three fail-open cases. Absence reads
    # as UNATTRIBUTED and is reported as its own state, because an unobserved record is not a clean
    # one and silence here would make it look like one.
    param(
        [string]$ProjectRoot,
        [string]$IterationDirectory,
        [string]$OverallVerdict,
        [System.Collections.Generic.List[string]]$Errors
    )
    if ([string]::IsNullOrWhiteSpace($ProjectRoot) -or [string]::IsNullOrWhiteSpace($IterationDirectory)) { return }
    if (-not (Get-Command -Name 'Get-SpecrewReviewAuthorship' -ErrorAction SilentlyContinue)) { return }
    $reviewPath = Join-Path $IterationDirectory 'review.md'
    if (-not (Test-Path -LiteralPath $reviewPath -PathType Leaf)) { return }
    $relative = try { ([IO.Path]::GetRelativePath($ProjectRoot, (Resolve-Path -LiteralPath $reviewPath).Path)).Replace([char]92, [char]47) } catch { $null }
    if ([string]::IsNullOrWhiteSpace($relative)) { return }
    $authorship = Get-SpecrewReviewAuthorship -ProjectRoot $ProjectRoot -ReviewPath $relative
    switch ([string]$authorship.state) {
        'implementing-session' {
            $who = (@($authorship.implementing_writers) | ForEach-Object { [string]$_.owner } | Select-Object -First 2) -join ', '
            Write-TrustHardeningWarning -Category 'review-authored-by-implementer' -Detail (
                "review.md at {0} was written by the session that also wrote source in this project ({1}). The verdicts in it are the implementer's own judgement of the implementer's own work. That is recorded, not refused - cite an independent run for the claims that rest on one." -f $relative, $who)
        }
        'unattributed' {
            Write-TrustHardeningWarning -Category 'review-authorship-unobserved' -Detail (
                "review.md at {0} carries no observed authorship. Nothing watched it being written - an older record, another host, or a hook that never fired - so who wrote these verdicts is unknown. Unknown is not independent." -f $relative)
        }
        default { }
    }
}

function Test-ReviewCitedRunEvidence {
    # W31: A REVIEW RECORD MAY NOT CLAIM MORE THAN ITS CITED EVIDENCE SUPPORTS.
    #
    # Measured 2026-08-19 (KeyContextAI). review.md asserted "the independent review ran and passed
    # against this exact tree" and closed its verification-independence gap, citing a run id. The
    # authority store said that run examined a single planning document and finished in 57 seconds -
    # the same duration as a review of planning artifacts with no code in the tree - while the only run
    # that read the implementation came back `incomplete`/`partial` with 14 findings and was discarded.
    #
    # The existing gates check that review.md EXISTS and that its gaps are classified. Nothing checked
    # whether the run it names is capable of supporting the claim. That is mechanically checkable: the
    # record cites a run id, the store holds that run's result, and a result that is not complete,
    # current, valid and passing cannot evidence a clean independent review.
    #
    # SCOPED AND FAIL-OPEN BY CONSTRUCTION: it fires only when review.md cites a run id AND that run is
    # found in this project's store. An uncited record, a pruned store, or an unreadable fact leaves
    # the check silent - it exists to catch an overstated claim, never to invent one.
    param(
        [string[]]$ReviewLines,
        [string]$ProjectRoot,
        [System.Collections.Generic.List[string]]$Errors
    )

    # W35: EVIDENCE IS DECLARED, NEVER INFERRED FROM PROSE.
    #
    # This used to scan the WHOLE record for run ids and require every one of them to be complete,
    # current, valid and passing. It had no notion of citation context, so it could not tell a run the
    # record RELIES ON from a run the record NAMES IN ORDER TO RETRACT A CLAIM ABOUT IT.
    #
    # Measured 2026-08-20 (KeyContextAI, review-signoff boundary): a record that rests on a clean 250s
    # run - `pass`/`complete`/`valid`, 31 source paths examined - and preserves a retraction naming the
    # earlier partial run it wrongly relied on, was REFUSED FOR CONTAINING THAT HISTORY. The only way to
    # pass was to delete the retraction, so the check's single available remedy was destroying the
    # honesty it exists to enforce. Second time a text-matching detector has punished compliant output
    # (W16 was bullet glyphs).
    #
    # The fix removes the inference rather than sharpening it, per W27's principle. Prose run ids are
    # NARRATIVE and carry no weight by construction. Evidence comes from two declared sources, and the
    # UNION of them is checked - so naming a run explicitly can only add scrutiny, never remove it:
    #   1. an explicit evidence marker, exact and authored for this purpose;
    #   2. the derived independent-review block, which is computed from the store and recomputed at
    #      validation, so it cannot be authored.
    # A record declaring neither has nothing to check here; W34-A's ramp is what governs the absence of
    # a block, warning for records that predate it and refusing for records written after.
    if ($null -eq $ReviewLines -or @($ReviewLines).Count -eq 0) { return }
    $reviewText = ($ReviewLines -join "`n").Replace("`r`n", "`n")
    # PROVENANCE IS KEPT, not merged away. The first version collapsed both sources into one list of
    # ids and then told every reader to "remove it from the SPECREW-REVIEW-EVIDENCE marker" - which for
    # a block-sourced run names an edit that is both impossible (there is no marker) and forbidden (the
    # block is recomputed and must not be hand-edited). That is the painted-on-door shape W35 had just
    # fixed one layer up: the only offered action is the one the reader must not take.
    $declaredSources = [ordered]@{}

    # 1. The explicit marker. An HTML comment so it is invisible in rendered markdown, and a fixed
    #    shape so reading it needs no judgement:
    #        <!-- SPECREW-REVIEW-EVIDENCE: run-20260820-150735904-458c5888 -->
    foreach ($markerMatch in [regex]::Matches($reviewText, '(?i)<!--\s*SPECREW-REVIEW-EVIDENCE\s*:(?<ids>[^>]*?)-->')) {
        foreach ($idMatch in [regex]::Matches([string]$markerMatch.Groups['ids'].Value, 'run-\d{8}-\d{9}-[0-9a-f]{8}')) {
            $declaredSources[[string]$idMatch.Value] = 'marker'
        }
    }

    # 2. The derived block's run - the authoritative one, and the only run id in the record that no
    #    author chose.
    if (Get-Command -Name 'Get-SpecrewEmbeddedIndependenceBlock' -ErrorAction SilentlyContinue) {
        $blockText = Get-SpecrewEmbeddedIndependenceBlock -ReviewLines $ReviewLines
        if (-not [string]::IsNullOrWhiteSpace($blockText)) {
            foreach ($idMatch in [regex]::Matches([string]$blockText, 'run-\d{8}-\d{9}-[0-9a-f]{8}')) {
                # The block WINS when a run is in both. Removing it from the marker would not remove it
                # from the block, so telling the reader to edit the marker would still be a door that
                # opens onto nothing.
                $declaredSources[[string]$idMatch.Value] = 'derived-block'
            }
        }
    }

    $citedRuns = @($declaredSources.Keys)
    if (@($citedRuns).Count -eq 0) { return }

    $campaignsRoot = Join-Path $ProjectRoot '.specrew/review/authority/campaigns'
    if (-not (Test-Path -LiteralPath $campaignsRoot -PathType Container)) { return }

    foreach ($runId in $citedRuns) {
        $resultPaths = @(Get-ChildItem -LiteralPath $campaignsRoot -Directory -ErrorAction SilentlyContinue |
                ForEach-Object { Join-Path $_.FullName ("runs/$runId/result.json") } |
                Where-Object { Test-Path -LiteralPath $_ -PathType Leaf })
        if (@($resultPaths).Count -eq 0) { continue }
        $result = $null
        try { $result = Get-Content -LiteralPath $resultPaths[0] -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 20 }
        catch { continue }
        if ($null -eq $result) { continue }

        $weak = [System.Collections.Generic.List[string]]::new()
        if ([string]$result.completion -ne 'complete') { $weak.Add("completion '$([string]$result.completion)'") | Out-Null }
        # DRIFT-199-I001-134: StrictMode-safe (see the target_digest precedent below). A result with
        # no verdict is weak evidence, not a crash.
        $citedVerdict = if ($result.PSObject.Properties['verdict']) { [string]$result.verdict } else { '' }
        if ($citedVerdict -notin @('pass', 'findings')) { $weak.Add("verdict '$citedVerdict'") | Out-Null }
        if ([string]$result.currentness -ne 'current') { $weak.Add("currentness '$([string]$result.currentness)'") | Out-Null }
        # W38: `currentness` IS A FIELD THE RUN WROTE ABOUT THE TREE THAT EXISTED THEN.
        #
        # It was computed at ingest and never re-asked, so a record whose reviewed tree has since
        # moved still validated clean - which is how this project's own record kept reading as though
        # a current independent review covered it while three commits of review machinery landed
        # after the reviewed tree. The signoff GATE catches that at the boundary, but a record that
        # reads clean in between is exactly the shape W31 and W33 exist to stop: a stored fact,
        # true when written, quietly no longer true.
        #
        # So the tree is recomputed here, the way W34-A recomputes the derived block rather than
        # reading it. A run's target_digest is the tree it actually froze; if that is not the tree
        # that exists now, the run does not cover the current files whatever its stored field says.
        #
        # FAIL-OPEN: if the digest cannot be computed - no git, a detached state, the helper absent -
        # nothing is claimed. "I could not tell" must never manufacture staleness, the same posture
        # every other check in this file takes.
        # W39: THE FRESHNESS RULE IS SCOPED OUT OF A REVIEW PREFLIGHT.
        #
        # W38 + W36 together produced a wedge every consumer reaches by committing after a review:
        # governance fails on the stale citation, the fix is a fresh round, the round's preflight runs
        # governance, and it fails. For a block-sourced run the message named only "obtain a run that
        # completed against the current tree" - the action the failure prevents - and the block cannot
        # be hand-edited. The escape exists (withdraw the claim in the record's own prose) but nothing
        # said so, so only someone who had already reasoned it out could take it.
        #
        # Broken at the DEPENDENCY, not the rule: staleness still fails ordinary validation and still
        # stops the signoff gate, where it actually matters. It simply does not gate the one operation
        # whose entire purpose is to end the staleness.
        #
        # SCOPED TO THIS RULE ALONE. Completion, verdict, validation and declared coverage are all
        # still enforced during preflight - a preflight is not a licence to cite a bad run.
        #
        # AND SCOPED TO ONE PROJECT. The marker carries the root of the verification copy whose
        # preflight is running, because a bare flag disarmed this rule for EVERY project validated
        # anywhere under that preflight - including the fixture projects the verification suites
        # build, whose armed-staleness cases then red only inside a live review launch, the most
        # expensive place to find out (five failed launches). A bare '1' is what a pre-scoping
        # engine sends; it keeps the old global behavior so pairing this validator with an older
        # engine cannot resurrect the W38+W36 wedge.
        $preflightMarker = [string]$env:SPECREW_REVIEW_PREFLIGHT
        $inReviewPreflight = $false
        if (-not [string]::IsNullOrWhiteSpace($preflightMarker)) {
            if ($preflightMarker.Trim() -ceq '1') { $inReviewPreflight = $true }
            else {
                try {
                    $markerFull = [IO.Path]::GetFullPath($preflightMarker.Trim()).TrimEnd('\', '/')
                    $projectFull = [IO.Path]::GetFullPath([string]$ProjectRoot).TrimEnd('\', '/')
                    # Case semantics come from the VOLUME via the path-identity primitive, never from
                    # the OS family - the class-guard lane enforces this structurally. 'distinct' when
                    # undetermined, and Ordinal when the primitive is unreachable: both err toward NOT
                    # applying the exemption, which leaves the freshness rule live - the safe side.
                    if (-not (Get-Command -Name 'Get-ContinuousCoReviewPathComparer' -ErrorAction SilentlyContinue)) {
                        $pathIdentityHelper = Join-Path $ProjectRoot 'scripts/internal/continuous-co-review/path-identity.ps1'
                        if (Test-Path -LiteralPath $pathIdentityHelper -PathType Leaf) { . $pathIdentityHelper }
                    }
                    if (Get-Command -Name 'Get-ContinuousCoReviewPathComparer' -ErrorAction SilentlyContinue) {
                        $rootComparer = Get-ContinuousCoReviewPathComparer -Path $projectFull -WhenUndetermined 'distinct'
                        $inReviewPreflight = $rootComparer.Equals($markerFull, $projectFull)
                    }
                    else {
                        $inReviewPreflight = [string]::Equals($markerFull, $projectFull, [StringComparison]::Ordinal)
                    }
                }
                catch { $inReviewPreflight = $false }
            }
        }
        $currentTreeId = ''
        try {
            if (-not (Get-Command -Name 'Get-ContinuousCoReviewReviewedStateDigest' -ErrorAction SilentlyContinue)) {
                $digestHelper = Join-Path $ProjectRoot 'scripts/internal/continuous-co-review/reviewed-state-digest.ps1'
                if (Test-Path -LiteralPath $digestHelper -PathType Leaf) { . $digestHelper }
            }
            if (Get-Command -Name 'Get-ContinuousCoReviewReviewedStateDigest' -ErrorAction SilentlyContinue) {
                $digestState = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $ProjectRoot
                if ($null -ne $digestState -and [bool]$digestState.ok) { $currentTreeId = [string]$digestState.tree_id }
            }
        }
        catch { $currentTreeId = '' }
        # StrictMode-safe: a stored result without target_digest must not take the validator down.
        # The existing fixtures in this suite have no such field, and reading it unguarded threw.
        $citedTreeId = if ($result.PSObject.Properties['target_digest']) { [string]$result.target_digest } else { '' }
        # DRIFT-007: THE REVIEWED SURFACE, NOT EVERY BYTE.
        #
        # Exact tree equality made every run stale at its own recording commit, because the digest
        # includes `specs/` - so writing the record moved the tree the record is measured against. With
        # the derived block present the record failed here; with it absent the W34-A absence arm failed
        # instead. No project could satisfy both, and the fix each check offered was the state the other
        # refused. It shipped four days before its first contact with a project that committed a result.
        #
        # A run now stays current while only records have moved, and goes stale the moment code does.
        # Same evidence, better question.
        if (-not $inReviewPreflight -and
            -not [string]::IsNullOrWhiteSpace($currentTreeId) -and -not [string]::IsNullOrWhiteSpace($citedTreeId) -and
            $currentTreeId -cne $citedTreeId) {
            $citedShort = $citedTreeId.Substring(0, [Math]::Min(8, $citedTreeId.Length))
            $currentShort = $currentTreeId.Substring(0, [Math]::Min(8, $currentTreeId.Length))
            $drift = $null
            if (Get-Command -Name 'Get-SpecrewReviewedTreeSourceDrift' -ErrorAction SilentlyContinue) {
                $drift = Get-SpecrewReviewedTreeSourceDrift -ProjectRoot $ProjectRoot -CitedTreeId $citedTreeId -CurrentTreeId $currentTreeId
            }
            if ($null -eq $drift -or -not [bool]$drift.comparable) {
                # Not a licence to pass. The tree moved and what moved cannot be established, so the
                # citation can no longer be checked - which is a weaker claim than staleness and is
                # reported as exactly that.
                $weak.Add(("it reviewed tree {0}, the files now are tree {1}, and that reviewed tree is no longer in this repository's object store - so whether any source changed since cannot be established" -f $citedShort, $currentShort)) | Out-Null
            }
            elseif (@($drift.source).Count -gt 0) {
                $movedSource = @($drift.source)
                $shown = @($movedSource | Select-Object -First 3) -join ', '
                if (@($movedSource).Count -gt 3) { $shown = "$shown (+$(@($movedSource).Count - 3) more)" }
                # Feature 207 E157: a plan written after the round still counts here; it is named as a reviewed file (both
                # kinds named when code moved too), with the advice on where such notes go.
                $movedWording = $null
                if (Get-Command -Name 'Get-SpecrewReviewDriftWording' -ErrorAction SilentlyContinue) {
                    try { $movedWording = Get-SpecrewReviewDriftWording -Paths $movedSource -FeatureId (Resolve-SpecrewActiveFeatureRef -ProjectRoot $ProjectRoot) } catch { $movedWording = $null }
                }
                $movedCounted = if ($null -ne $movedWording) { [string]$movedWording.counted } else { '{0} source file(s)' -f @($movedSource).Count }
                $movedAdvice = if ($null -ne $movedWording -and -not [string]::IsNullOrWhiteSpace([string]$movedWording.advice)) { ' - ' + [string]$movedWording.advice } else { '' }
                $weak.Add(("it reviewed tree {0} and {1} have changed since: {2}{3}" -f $citedShort, $movedCounted, $shown, $movedAdvice)) | Out-Null
            }
        }
        if ([string]$result.validation -ne 'valid') { $weak.Add("validation '$([string]$result.validation)'") | Out-Null }
        # W33. The run's own declared coverage, when it recorded one. A run that says it examined
        # only records or documents cannot evidence a review OF THE CODE, whatever its verdict.
        # This is the case W31 alone could not see: the KeyContextAI run that became the recorded
        # independent review was complete, current, valid and passing by every stored fact.
        if ($result.PSObject.Properties['examined_paths']) {
            $examined = @(@($result.examined_paths) | ForEach-Object { [string]$_ } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
            # Round-13 finding (DRIFT-199-I001-122): a PRESENT empty list is declared ZERO coverage.
            # The ingress refuses new ones since the round-11 fix, but a complete/passing result
            # persisted before it can carry an empty declaration into this reader - and "I read no
            # files" cannot evidence a review of the code. Only ABSENCE keeps the legacy fail-open.
            if (@($examined).Count -eq 0) {
                $weak.Add('declared it examined no files at all') | Out-Null
            }
            if (@($examined).Count -gt 0) {
                $sourceExamined = @($examined | Where-Object {
                        $rel = $_.Trim().Replace([char]92, [char]47)
                        while ($rel.StartsWith('./')) { $rel = $rel.Substring(2) }
                        -not ($rel -match '(?i)^(specs|docs)/') -and
                        -not ($rel -match '(?i)^(?:\.specrew|\.squad|\.specify|\.agents|\.cursor|\.copilot|\.claude)/') -and
                        # Round-16 (DRIFT-199-I001-126): .github workflows and actions are executable
                        # source; only the governance records and host mirrors under it are records.
                        -not ($rel -match '(?i)^\.github/(?:skills|agents|prompts|instructions|chatmodes|ISSUE_TEMPLATE)/') -and
                        -not ($rel -match '(?i)^\.github/[^/]+\.md$') -and
                        -not ($rel -match '(?i)\.(md|markdown|txt|rst|adoc)$')
                    })
                if (@($sourceExamined).Count -eq 0) {
                    $weak.Add(('examined only records or documents ({0})' -f ((@($examined) | Select-Object -First 3) -join ', '))) | Out-Null
                }
            }
        }
        if (@($weak).Count -eq 0) { continue }

        # Every remedy named here is one this function honours AND the reader can perform. The old
        # message ended "or state in review.md what the cited run actually established" - which no code
        # path implemented - and its replacement then told every reader to edit a marker, including the
        # readers whose weak run came from the do-not-hand-edit block and who have no marker at all.
        $declaredFrom = [string]$declaredSources[$runId]
        $remedy = if ($declaredFrom -ceq 'marker') {
            'Either obtain a run that completed against the current tree, or - if this run is named as history rather than relied upon - remove it from the SPECREW-REVIEW-EVIDENCE marker.'
        }
        else {
            'This run is named by the DERIVED independent-review block, which is computed from the review store and recomputed at validation, so it cannot be edited out by hand. Two things you can do: obtain a run that completed against the current tree, and the block will then name it; or, if the claim has simply gone stale and you are not ready to re-run, WITHDRAW it - remove the evidence marker and the block from review.md and say plainly in the record that the independence claim is withdrawn pending a fresh round. Editing the record''s own prose is yours to do; the block and the store are not.'
        }
        $Errors.Add(("review.md declares review run {0} as the evidence it rests on, but that run cannot support a review claim: {1}. {2} Run ids appearing only in prose are treated as narrative and are not checked, so a retraction can name a failed run freely." -f $runId, ($weak -join ', '), $remedy)) | Out-Null
    }
}
function Test-NoGapClosurePolicy {
    param(
        [string[]]$ReviewLines,
        [string]$ProjectRoot,
        [string]$IterationDirectory,
        [string]$OverallVerdict,
        [string]$IterationStatus,
        [System.Collections.Generic.List[string]]$Errors
    )

    $activeGapLines = @(Get-ActiveGapLedgerLines -ReviewLines $ReviewLines)
    if ($activeGapLines.Count -eq 0) {
        return
    }

    if ($OverallVerdict -ne 'accepted' -and $IterationStatus -notin @('retro', 'complete')) {
        return
    }

    $relativeIteration = ([System.IO.Path]::GetRelativePath($ProjectRoot, $IterationDirectory)) -replace '/', '\'
    $reviewText = $ReviewLines -join "`n"
    # SPECREW-AUTHORITY-CONSUMER: defer-entry
    # SPECREW-AUTHORITY-CONSUMER: item-deferral
    # Feature 207 E187a: the canonical defer entry is the one Write-SpecrewDeferDecisionEntry writes from the human's typed
    # deferral (the human authority store); this rule is what it is for.
    $deferEntries = @(
        Get-DecisionsLedgerEntries -ProjectRoot $ProjectRoot |
            Where-Object {
                # Feature 207 E210 (reopened after round 12): ordinal, so de<soft hyphen>fer is not a defer entry.
                (Test-SpecrewLedgerValueEquals -Value $_.Type -Expected 'defer') -and
                (Test-SpecrewLedgerValueEquals -Value $_.AffectedIteration -Expected $relativeIteration) -and
                -not (Test-IsNullish $_.ApprovingHuman)
            }
    )

    foreach ($gapLine in $activeGapLines) {
        $normalizedGap = $gapLine.ToLowerInvariant()
        $isDeferred = $normalizedGap -match '\bdefer(?:red)?\b'
        $isFixedNow = $normalizedGap -match '\b(?:fixed[- ]now|resolved[- ]now|repaired[- ]now|fixed this iteration|resolved this iteration)\b'

        # Feature 207 E187b (the reviewer session's ruling, 23:08 local, 22 Dec): A MINOR OR NOTE FINDING IS A FOLLOW-UP. Only
        # blocking and major findings gate a review, so a minor one is never open and cannot be deferred at a stop (the review
        # command refuses it as already a follow-up, E184). Its line `- <id> (minor|note): follow-up to <destination>` needs
        # no approval. A blocking or major finding, or a line naming no severity, is not a follow-up: it is fixed now, or the
        # human defers it with their typed line at the review stop.
        if (-not $isDeferred -and -not $isFixedNow -and $normalizedGap -match '\bfollow[- ]up\b') {
            $severityMatch = [regex]::Match($normalizedGap, '\((?<severity>blocking|major|minor|note)\)')
            $severity = if ($severityMatch.Success) { $severityMatch.Groups['severity'].Value } else { '' }
            if ($severity -notin @('minor', 'note')) {
                $rated = if ([string]::IsNullOrEmpty($severity)) { 'a finding with no severity' } else { "a $severity finding" }
                $Errors.Add("review.md Gap Ledger lists $rated as a follow-up, but only a minor or note finding can be a follow-up. A blocking or major finding is fixed now, or deferred by the human's typed line at the review stop (defer finding <id> to <destination>): $gapLine")
                continue
            }
            if ($normalizedGap -notmatch '\bfollow[- ]up\s+to\s+\S') {
                $Errors.Add("review.md Gap Ledger follow-up must name where it goes (follow-up to <destination>): $gapLine")
            }
            continue
        }

        if (-not $isDeferred -and -not $isFixedNow) {
            $Errors.Add("review.md Gap Ledger entry must classify the concern as fixed-now or deferred before closure (a minor or note finding may instead be a follow-up to <destination>): $gapLine")
            continue
        }

        if (-not $isDeferred) {
            continue
        }

        if ($reviewText -notmatch '\.squad\\decisions\.md') {
            $Errors.Add('Deferred gap entries must link review.md back to .squad\decisions.md')
        }

        if ($deferEntries.Count -eq 0) {
            $Errors.Add("Deferred gap entries require a canonical defer entry with approving human in .squad\decisions.md for $relativeIteration")
            continue
        }

        # Feature 207 E187c (the reviewer session's refinement 4): an entry that names the item it defers is used for that item
        # only; an entry from before entries named their item keeps passing.
        $requirementMatch = [regex]::Match($gapLine, '(FR-\d+)')
        $findingMatch = [regex]::Match($gapLine, '(?<![A-Za-z0-9-])(finding-[0-9a-f]{6,})(?![A-Za-z0-9])')
        if ($requirementMatch.Success) {
            $requirement = $requirementMatch.Groups[1].Value
            # Feature 207 iteration 002 T008 (FR-066; D-1): A DECISION THAT NAMES SEVERAL REQUIREMENTS SATISFIES THE LINE OF EACH.
            # The match wanted the entry's Affected Requirement to equal one id, so the human's one decision for two
            # requirements was found for neither and the check asked for a new typed deferral of each. The field is read as
            # a list - commas, semicolons, slashes, ampersands, brackets, colons, white space, the word "and" - and each id in it is compared
            # whole, by the one ledger comparison (ordinal): FR-0012 does not answer for FR-001, and an id with a character
            # that does not show is not the id. An entry that names the one item it defers is still used for that item only
            # (E187c); one whose Deferred Item lists requirements is used for each it lists.
            $namesRequirement = {
                param([AllowNull()][string]$List)
                $separators = [Text.RegularExpressions.RegexOptions]'IgnoreCase, CultureInvariant'
                # Follow-up (the reviewer session's ruling, 27 Dec): a list a person wrote. Brackets and the colon separate
                # too; a full stop is taken off the ends of an id and never splits one, so "FR-001, FR-002." answers for
                # FR-002 and "FR-001.2" stays one name that answers only for itself.
                foreach ($id in @([regex]::Split([string]$List, '\s*(?:[,;/&:()\[\]]|\band\b)\s*|\s+', $separators) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })) {
                    if (Test-SpecrewLedgerValueEquals -Value $id.Trim('.') -Expected $requirement) { return $true }
                }
                return $false
            }
            $matchingRequirement = @($deferEntries | Where-Object {
                    $deferredItem = Get-SpecrewDecisionDeferredItem -Entry $_
                    $itemList = [regex]::Match([string]$deferredItem, '^requirements?\s+(?<list>.+)$', [Text.RegularExpressions.RegexOptions]'IgnoreCase, CultureInvariant')
                    (& $namesRequirement ([string]$_.AffectedRequirement)) -and
                    ([string]::IsNullOrWhiteSpace($deferredItem) -or ($itemList.Success -and (& $namesRequirement $itemList.Groups['list'].Value)))
                })
            if ($matchingRequirement.Count -eq 0 -and $findingMatch.Success) {
                # Feature 207 iteration 002 T029 (FR-079): A LINE THAT NAMES A REQUIREMENT AND A FINDING ACCEPTS THE HUMAN'S
                # DEFERRAL OF EITHER. A review that finds a gap in a requirement writes the line with both names. The
                # requirement was looked for first and the finding never, so the deferral the human typed at the review
                # stop did not count for the line the review wrote about that finding, and the check asked for a second
                # typed line. The finding's entry must name this finding: an entry from before entries named their item
                # answers for a line that names a finding alone, as it did, and not for this one, or one old entry of
                # another requirement would release it. A line that names one of the two keeps its rule and its message.
                $finding = $findingMatch.Groups[1].Value
                $namedFinding = @($deferEntries | Where-Object { Test-SpecrewLedgerValueEquals -Value (Get-SpecrewDecisionDeferredItem -Entry $_) -Expected "finding $finding" })
                if ($namedFinding.Count -eq 0) {
                    $Errors.Add("Deferred gap for $requirement is missing a matching defer entry in .squad\decisions.md (the human types: defer requirement <id> to <destination>; a deferral of $finding that the human typed at the review stop also answers for this line)")
                }
            }
            elseif ($matchingRequirement.Count -eq 0) {
                $Errors.Add("Deferred gap for $requirement is missing a matching defer entry in .squad\decisions.md (the human types: defer requirement <id> to <destination>)")
            }
        }
        elseif ($findingMatch.Success) {
            $finding = $findingMatch.Groups[1].Value
            $matchingFinding = @($deferEntries | Where-Object {
                    [string]::IsNullOrWhiteSpace((Get-SpecrewDecisionDeferredItem -Entry $_)) -or (Test-SpecrewLedgerValueEquals -Value (Get-SpecrewDecisionDeferredItem -Entry $_) -Expected "finding $finding")
                })
            if ($matchingFinding.Count -eq 0) {
                $Errors.Add("Deferred gap for $finding is missing a matching defer entry in .squad\decisions.md (the human types, at the review stop: defer finding <id> to <destination>)")
            }
        }
    }
}

function Test-ReviewEvidenceTreeIntegrity {
    <#
    Pillar 5 (Proposal 120 / FR-022, AC9-AC11): when an iteration's review.md is accepted (or the
    iteration is at retro/complete), production files cited as delivered evidence MUST exist in the
    cited "Tree Under Review" commit. A production file cited + present in the working tree + absent
    from the cited commit is the Shape-5 working-tree-only lie → FAIL (gates iteration-closeout).
    Test files → WARN (AC10); cited-but-nonexistent prod files → WARN. Pre-2026-05-27 iterations
    without a Tree Under Review field are unaffected (helper returns no hash).
    #>
    param(
        [string[]]$ReviewLines,
        [string]$ProjectRoot,
        [string]$IterationDirectory,
        [string]$OverallVerdict,
        [string]$IterationStatus,
        [System.Collections.Generic.List[string]]$Errors
    )

    if ($OverallVerdict -ne 'accepted' -and $IterationStatus -notin @('retro', 'complete')) {
        return
    }

    $treeCheck = Test-ReviewCitedFilesInTree -ReviewLines $ReviewLines -ProjectRoot $ProjectRoot
    if ($null -eq $treeCheck -or $null -eq $treeCheck.TreeHash) {
        return
    }

    $relativeIteration = ([System.IO.Path]::GetRelativePath($ProjectRoot, $IterationDirectory)) -replace '/', '\'

    if (-not $treeCheck.TreeResolved) {
        Write-TrustHardeningWarning -Category 'review-tree-unresolved' -Detail ("review.md for {0} cites Tree Under Review '{1}' but git ls-tree could not resolve it; Pillar 5 verification was skipped." -f $relativeIteration, $treeCheck.TreeHash)
        return
    }

    foreach ($missing in @($treeCheck.MissingProduction)) {
        $Errors.Add(("review.md cites production evidence file '{0}' that is present in the working tree but absent from the cited Tree Under Review commit '{1}' for {2}. Either stage + commit the file then re-issue the verdict, or remove it from review.md evidence." -f $missing, $treeCheck.TreeHash, $relativeIteration))
    }

    foreach ($missingTest in @($treeCheck.MissingTest)) {
        Write-TrustHardeningWarning -Category 'review-cited-test-not-in-tree' -Detail ("review.md for {0} cites test file '{1}' that is absent from the cited Tree Under Review commit '{2}'." -f $relativeIteration, $missingTest, $treeCheck.TreeHash)
    }

    foreach ($unresolvedCited in @($treeCheck.UnresolvedCited)) {
        Write-TrustHardeningWarning -Category 'review-cited-file-missing' -Detail ("review.md for {0} cites production file '{1}' that is absent from both the cited tree '{2}' and the working tree (possible stale/typo reference)." -f $relativeIteration, $unresolvedCited, $treeCheck.TreeHash)
    }
}

function Get-MarkdownSectionTable {
    param(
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

function Get-MarkdownSectionTableAnyLevel {
    param(
        [string[]]$Lines,
        [string]$Heading
    )

    $headingPattern = '^#{2,3}\s+' + [regex]::Escape($Heading) + '\b'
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
        if ($currentLine -match '^#{2,3}\s+') {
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

function Convert-ToRepoMarkdownPath {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$TargetPath
    )

    return ([System.IO.Path]::GetRelativePath($ProjectRoot, $TargetPath)) -replace '\\', '/'
}

function Add-RepoStructuredValidationFailure {
    param(
        [AllowEmptyCollection()]
        [Parameter(Mandatory = $true)]
        [System.Collections.Generic.List[string]]$Errors,

        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [AllowNull()][string]$TargetPath,
        [AllowNull()][int]$LineNumber,
        [Parameter(Mandatory = $true)][string]$Category,
        [Parameter(Mandatory = $true)][string]$Message,
        [Parameter(Mandatory = $true)][string]$RemediationHint
    )

    $relativePath = if ([string]::IsNullOrWhiteSpace($TargetPath)) {
        '(none)'
    }
    else {
        Convert-ToRepoMarkdownPath -ProjectRoot $ProjectRoot -TargetPath $TargetPath
    }

    Add-StructuredValidationFailure -Errors $Errors -FilePath $relativePath -LineNumber $LineNumber -Category $Category -Message $Message -RemediationHint $RemediationHint
}

function Write-PublicReadinessWarning {
    param(
        [Parameter(Mandatory = $true)][string]$Category,
        [Parameter(Mandatory = $true)][string]$Detail
    )

    $script:ValidatorSoftWarnings++
    Write-Host ("WARN [public-readiness] {0}: {1}" -f $Category.Trim(), $Detail.Trim()) -ForegroundColor Yellow
}

function Write-DashboardGovernanceWarning {
    param(
        [Parameter(Mandatory = $true)][string]$Category,
        [Parameter(Mandatory = $true)][string]$Detail
    )

    $script:ValidatorSoftWarnings++
    Write-Host ("WARN [dashboard] {0}: {1}" -f $Category.Trim(), $Detail.Trim()) -ForegroundColor Yellow
}

function Write-TrustHardeningWarning {
    param(
        [Parameter(Mandatory = $true)][string]$Category,
        [Parameter(Mandatory = $true)][string]$Detail
    )

    $script:ValidatorSoftWarnings++
    Write-Host ("WARN [trust-hardening] {0}: {1}" -f $Category.Trim(), $Detail.Trim()) -ForegroundColor Yellow
}

function Write-PostShipProposalWarning {
    param(
        [Parameter(Mandatory = $true)][string]$Category,
        [Parameter(Mandatory = $true)][string]$Detail
    )

    $script:ValidatorSoftWarnings++
    Write-Host ("WARN [post-ship-proposal] {0}: {1}" -f $Category.Trim(), $Detail.Trim()) -ForegroundColor Yellow
}

function Get-ObjectPropertyString {
    param(
        [AllowNull()][object]$InputObject,
        [Parameter(Mandatory = $true)][string[]]$Names
    )

    if ($null -eq $InputObject) {
        return ''
    }

    if ($InputObject -is [System.Collections.IDictionary] -or $InputObject -is [System.Collections.Specialized.IOrderedDictionary]) {
        foreach ($name in $Names) {
            if ($InputObject.Contains($name) -and -not [string]::IsNullOrWhiteSpace([string]$InputObject[$name])) {
                return [string]$InputObject[$name]
            }
        }

        return ''
    }

    foreach ($name in $Names) {
        $property = @($InputObject.PSObject.Properties | Where-Object { $_.Name -eq $name } | Select-Object -First 1)
        if ($property.Count -gt 0) {
            $property = $property[0]
        }
        else {
            $property = $null
        }
        if ($null -ne $property -and -not [string]::IsNullOrWhiteSpace([string]$property.Value)) {
            return [string]$property.Value
        }
    }

    return ''
}

function Get-ObjectPropertyBool {
    param(
        [AllowNull()][object]$InputObject,
        [Parameter(Mandatory = $true)][string[]]$Names
    )

    if ($null -eq $InputObject) {
        return $false
    }

    if ($InputObject -is [System.Collections.IDictionary] -or $InputObject -is [System.Collections.Specialized.IOrderedDictionary]) {
        foreach ($name in $Names) {
            if (-not $InputObject.Contains($name)) {
                continue
            }

            $rawValue = [string]$InputObject[$name]
            if ($rawValue -match '^(?i:true|1|yes)$') {
                return $true
            }
        }

        return $false
    }

    foreach ($name in $Names) {
        $property = @($InputObject.PSObject.Properties | Where-Object { $_.Name -eq $name } | Select-Object -First 1)
        if ($property.Count -gt 0) {
            $property = $property[0]
        }
        else {
            $property = $null
        }
        if ($null -eq $property) {
            continue
        }

        $rawValue = [string]$property.Value
        if ($rawValue -match '^(?i:true|1|yes)$') {
            return $true
        }
    }

    return $false
}

function Get-SpecrewHandoffBlocks {
    param([AllowEmptyString()][AllowNull()][string]$Content)

    if ([string]::IsNullOrWhiteSpace($Content)) {
        return @()
    }

    return @(
        [regex]::Matches($Content, '(?ms)===\s*SPECREW HANDOFF\s*===(?<body>.+?)===\s*END SPECREW HANDOFF\s*===') |
            ForEach-Object { [string]$_.Value }
    )
}

function Test-HandoffEvidenceGovernance {
    # Proposal 120 Pillar 1 (FR-018): detect missing === SPECREW HANDOFF === evidence at boundary/
    # lifecycle stops. Shipped in F-047; certified live in F-049 i004 once Add-SpecrewHandoffEvidence
    # (T006) populates .specrew/handoff-evidence.json from real boundary syncs.
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    $evidencePath = Join-Path $ProjectRoot '.specrew\handoff-evidence.json'
    if (-not (Test-Path -LiteralPath $evidencePath -PathType Leaf)) {
        return 0
    }

    try {
        $raw = Get-Content -LiteralPath $evidencePath -Raw -Encoding UTF8
        $parsed = $raw | ConvertFrom-Json -AsHashtable -Depth 12
    }
    catch {
        Write-TrustHardeningWarning -Category 'handoff-evidence-unreadable' -Detail ("Could not parse {0}; handoff-block validation evidence was skipped." -f (Convert-ToRepoMarkdownPath -ProjectRoot $ProjectRoot -TargetPath $evidencePath))
        return 0
    }

    $events = @()
    if ($parsed -is [array]) {
        $events = @($parsed)
    }
    elseif (($parsed -is [System.Collections.IDictionary] -or $parsed -is [System.Collections.Specialized.IOrderedDictionary]) -and $parsed.Contains('boundary_events')) {
        $events = @($parsed['boundary_events'])
    }
    elseif (($parsed -is [System.Collections.IDictionary] -or $parsed -is [System.Collections.Specialized.IOrderedDictionary]) -and $parsed.Contains('events')) {
        $events = @($parsed['events'])
    }
    else {
        $boundaryEvents = @($parsed | Select-Object -ExpandProperty boundary_events -ErrorAction SilentlyContinue)
        $legacyEvents = @($parsed | Select-Object -ExpandProperty events -ErrorAction SilentlyContinue)
        if ($boundaryEvents.Count -gt 0) {
            $events = $boundaryEvents
        }
        elseif ($legacyEvents.Count -gt 0) {
            $events = $legacyEvents
        }
        else {
            $events = @($parsed)
        }
    }
    $flattenedEvents = New-Object System.Collections.Generic.List[object]
    foreach ($candidateEvent in $events) {
        if ($candidateEvent -is [array]) {
            foreach ($innerEvent in $candidateEvent) {
                $flattenedEvents.Add($innerEvent) | Out-Null
            }
        }
        else {
            $flattenedEvents.Add($candidateEvent) | Out-Null
        }
    }
    $events = @($flattenedEvents.ToArray())

    $hardFailureCount = 0
    $handoffValidatorScript = Join-Path (Split-Path -Parent $PSScriptRoot) 'validators\handoff-governance-validator.ps1'
    $latestPacketEvidenceByBoundary = @{}
    for ($eventIndex = 0; $eventIndex -lt $events.Count; $eventIndex++) {
        $event = $events[$eventIndex]
        $boundary = Get-ObjectPropertyString -InputObject $event -Names @('boundary', 'boundary_type', 'BoundaryType')
        if ([string]::IsNullOrWhiteSpace($boundary)) {
            $boundary = '__unknown_boundary__'
        }
        $latestPacketEvidenceByBoundary[$boundary] = $eventIndex
    }

    $eventIndex = -1
    foreach ($event in $events) {
        $eventIndex++
        $commit = Get-ObjectPropertyString -InputObject $event -Names @('commit', 'commit_hash', 'CommitHash')
        $boundary = Get-ObjectPropertyString -InputObject $event -Names @('boundary', 'boundary_type', 'BoundaryType')
        $hasCompactionMarker = Get-ObjectPropertyBool -InputObject $event -Names @('compaction_marker', 'post_compaction', 'PostCompaction')
        $commitMessage = Get-ObjectPropertyString -InputObject $event -Names @('commit_message', 'CommitMessage')
        $responseText = Get-ObjectPropertyString -InputObject $event -Names @('response_text', 'ResponseText', 'handoff_text', 'HandoffText', 'text', 'Text')
        $hasHandoffBlock = Test-SpecrewHandoffBlockPresent -CommitMessage $commitMessage -SessionMetadata $event
        if (-not $hasHandoffBlock -and -not [string]::IsNullOrWhiteSpace($responseText)) {
            # Feature 207 E181: the events are hashtables (ConvertFrom-Json -AsHashtable above), and the helper reads its
            # SessionMetadata through PSObject.Properties, where a hashtable's keys are not properties, so the stored packet
            # was never seen and every event warned handoff-block-missing. The stored text, read from the hashtable, is tested.
            $hasHandoffBlock = Test-SpecrewHandoffBlockPresent -CommitMessage $responseText
        }
        $packetValidationBoundary = if ([string]::IsNullOrWhiteSpace($boundary)) { '__unknown_boundary__' } else { $boundary }
        $isLatestPacketEvidenceForBoundary = $latestPacketEvidenceByBoundary.ContainsKey($packetValidationBoundary) -and $latestPacketEvidenceByBoundary[$packetValidationBoundary] -eq $eventIndex

        if ($isLatestPacketEvidenceForBoundary -and -not [string]::IsNullOrWhiteSpace($responseText)) {
            if (Test-Path -LiteralPath $handoffValidatorScript -PathType Leaf) {
                $validatorArgs = @{
                    ProjectRoot = $ProjectRoot
                    ResponseText = $responseText
                    ResponseScope = 'boundary-handoff'
                    BarePathBoundaryHandoffSeverity = 'validation-fail'
                }
                if (-not [string]::IsNullOrWhiteSpace($boundary)) {
                    $validatorArgs['BoundaryName'] = $boundary
                }

                $packetOutput = @(& pwsh -NoProfile -ExecutionPolicy Bypass -File $handoffValidatorScript @validatorArgs 2>&1)
                if ($LASTEXITCODE -ne 0) {
                    $hardFailureCount++
                    $label = if ([string]::IsNullOrWhiteSpace($commit)) { '(unknown commit)' } else { $commit }
                    if (-not [string]::IsNullOrWhiteSpace($boundary)) {
                        $label = "$label at $boundary"
                    }
                    Write-Host ("FAIL [trust-hardening] handoff-evidence-packet-invalid: Boundary packet evidence for {0} failed handoff governance validation." -f $label) -ForegroundColor Red
                    Add-ValidatorStopMessage -Message ("handoff-evidence-packet-invalid: Boundary packet evidence for {0} failed handoff governance validation." -f $label)
                    foreach ($line in $packetOutput) {
                        Write-Host ("  {0}" -f $line) -ForegroundColor Red
                    }
                }
            }
            else {
                Write-TrustHardeningWarning -Category 'handoff-evidence-validator-missing' -Detail ("Could not find handoff validator at {0}; packet evidence validation was skipped." -f (Convert-ToRepoMarkdownPath -ProjectRoot $ProjectRoot -TargetPath $handoffValidatorScript))
            }
        }

        if ($hasHandoffBlock) {
            continue
        }

        $label = if ([string]::IsNullOrWhiteSpace($commit)) { '(unknown commit)' } else { $commit }
        if (-not [string]::IsNullOrWhiteSpace($boundary)) {
            $label = "$label at $boundary"
        }

        if ($hasCompactionMarker) {
            Write-TrustHardeningWarning -Category 'post-compaction-handoff-drop' -Detail ("Boundary commit {0} has compaction metadata but no preceding handoff evidence (six-section packet or legacy SPECREW HANDOFF block)." -f $label)
        }
        else {
            Write-TrustHardeningWarning -Category 'handoff-block-missing' -Detail ("Boundary commit {0} has no preceding handoff evidence (six-section packet or legacy SPECREW HANDOFF block) in session evidence." -f $label)
        }
    }

    return $hardFailureCount
}

function Test-WrongLocationCanonicalArtifacts {
    # Proposal 120 Pillar 3 (FR-020): detect canonical artifacts written to ephemeral host
    # session-scratch locations. Shipped in F-047; runs on every validation (certified live F-049 i004).
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    $artifactNames = @(
        'review.md',
        'retro.md',
        'reviewer-index.md',
        'review-diagrams.md',
        'code-map.md',
        'coverage-evidence.md',
        'dependency-report.md',
        'hardening-gate.md',
        'dashboard.md',
        'closeout-dashboard.md'
    )

    $ephemeralRoots = @(
        (Join-Path $ProjectRoot '.gemini'),
        (Join-Path $ProjectRoot '.antigravitycli')
    )

    foreach ($root in $ephemeralRoots) {
        if (-not (Test-Path -LiteralPath $root -PathType Container)) {
            continue
        }

        foreach ($file in @(Get-ChildItem -LiteralPath $root -Recurse -File -ErrorAction SilentlyContinue)) {
            if ($artifactNames -notcontains $file.Name) {
                continue
            }

            $relativePath = Convert-ToRepoMarkdownPath -ProjectRoot $ProjectRoot -TargetPath $file.FullName
            Write-TrustHardeningWarning -Category 'canonical-artifact-wrong-location' -Detail ("Canonical lifecycle artifact '{0}' was found under an ephemeral host-scratch path: {1}" -f $file.Name, $relativePath)
        }
    }
}

function Test-HandoffInternalReferenceSurfaces {
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    $internalReferencePattern = '\b(?:F-\d{3,}|Proposal\s+\d{3,}|Feature\s+\d{3,})\b'
    $candidatePaths = New-Object System.Collections.Generic.List[string]
    $excludedSegments = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($segment in @('.git', '.specrew', '.squad', '.scratch', '.agents', '.antigravitycli', '.claude', '.codex', '.github', 'docs', 'proposals', 'specs', 'tests')) {
        $excludedSegments.Add($segment) | Out-Null
    }

    foreach ($file in @(Get-ChildItem -LiteralPath $ProjectRoot -Recurse -Filter '*.md' -File -ErrorAction SilentlyContinue)) {
        $relativePath = Convert-ToRepoMarkdownPath -ProjectRoot $ProjectRoot -TargetPath $file.FullName
        $firstSegment = ($relativePath -split '/')[0]
        if ($excludedSegments.Contains($firstSegment)) {
            continue
        }

        $candidatePaths.Add($file.FullName) | Out-Null
    }

    foreach ($extraPath in @(
            (Join-Path $ProjectRoot 'scripts\specrew-start.ps1'),
            (Join-Path $ProjectRoot 'extensions\specrew-speckit\prompts\coordinator-response.md'),
            (Join-Path $ProjectRoot 'extensions\specrew-speckit\prompts\coordinator-decision-guidance.md')
        )) {
        if ((Test-Path -LiteralPath $extraPath -PathType Leaf) -and -not $candidatePaths.Contains($extraPath)) {
            $candidatePaths.Add($extraPath) | Out-Null
        }
    }

    foreach ($path in $candidatePaths.ToArray()) {
        try {
            $content = Get-Content -LiteralPath $path -Raw -Encoding UTF8
        }
        catch {
            continue
        }

        $blocks = @(Get-SpecrewHandoffBlocks -Content $content)
        if ($blocks.Count -eq 0) {
            continue
        }

        foreach ($block in $blocks) {
            foreach ($match in [regex]::Matches($block, $internalReferencePattern)) {
                Write-TrustHardeningWarning -Category 'internal-reference-in-handoff' -Detail ("Internal reference '{0}' appears inside a SPECREW HANDOFF block in {1}." -f $match.Value, (Convert-ToRepoMarkdownPath -ProjectRoot $ProjectRoot -TargetPath $path))
            }
        }
    }
}

function Test-ReviewDiagramsMermaidBlock {
    param(
        [Parameter(Mandatory = $true)][string]$IterationDirectory,
        [Parameter(Mandatory = $true)][string]$ProjectRoot
    )

    $reviewDiagramsPath = Join-Path $IterationDirectory 'review-diagrams.md'
    if (-not (Test-Path -LiteralPath $reviewDiagramsPath -PathType Leaf)) {
        return
    }

    try {
        $content = Get-Content -LiteralPath $reviewDiagramsPath -Raw -Encoding UTF8
    }
    catch {
        return
    }

    if ($content -notmatch '(?m)^```\s*mermaid\s*$') {
        Write-TrustHardeningWarning -Category 'review-diagrams-missing-mermaid' -Detail ("review-diagrams.md exists but contains no mermaid fence: {0}" -f (Convert-ToRepoMarkdownPath -ProjectRoot $ProjectRoot -TargetPath $reviewDiagramsPath))
    }
}

function Get-MissingDashboardDiagnosis {
    # Proposal 120 Pillar 2 (FR-019): distinguish a trigger-bypass artifact gap (closed iteration
    # missing dashboard.md) from a generic missing-artifact failure. Shipped in F-047; fired live in
    # real F-049 runs (missing-dashboard-non-specrew-managed / -auto-render-regression).
    param(
        [Parameter(Mandatory = $true)][string]$IterationDirectory
    )

    $specrewManagedMarkers = @('plan.md', 'state.md', 'review.md', 'retro.md') |
        Where-Object { Test-Path -LiteralPath (Join-Path $IterationDirectory $_) -PathType Leaf }

    if (@($specrewManagedMarkers).Count -ge 2) {
        return [pscustomobject]@{
            Category = 'missing-dashboard-auto-render-regression'
            DetailPrefix = 'Specrew-managed closed iteration is missing dashboard.md; auto-render regression suspected'
        }
    }

    return [pscustomobject]@{
        Category = 'missing-dashboard-non-specrew-managed'
        DetailPrefix = 'Closed iteration is missing dashboard.md but does not have enough Specrew-managed markers; likely non-Specrew-managed history'
    }
}

function Get-DeclaredSpecrewVersion {
    param([string]$ProjectRoot)

    $configPath = Join-Path $ProjectRoot '.specrew\config.yml'
    if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
        return $null
    }

    try {
        foreach ($line in Get-MarkdownContent -Path $configPath) {
            if ($line -match '^\s*specrew_version:\s*"?(?<version>[^"#]+?)"?\s*$') {
                return $Matches['version'].Trim()
            }
        }
    }
    catch {
        return $null
    }

    return $null
}

function Get-ExtensionManifestVersion {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ManifestPath
    )

    if (-not (Test-Path -LiteralPath $ManifestPath -PathType Leaf)) {
        return $null
    }

    try {
        foreach ($line in Get-MarkdownContent -Path $ManifestPath) {
            if ($line -match '^\s*version:\s*"?(?<version>[^"#]+?)"?\s*$') {
                return $Matches['version'].Trim()
            }
        }
    }
    catch {
        return $null
    }

    return $null
}

function Test-BoundaryStateAdvanceVerdict {
    <#
    Pillar 4 (Proposal 120 / FR-021, AC7): live session-state counterpart to the boundary-sync
    hard-block. If the active session's recorded boundary is a human-judgment boundary
    (before-implement | review-signoff | iteration-closeout | feature-closeout) but
    boundary_enforcement.verdict_history has no matching `to_boundary` entry with a non-empty
    authorizing_human, the state advanced without a recorded human verdict -> WARN. This catches the
    silent-state-progression class (PlanningPoC iter-002 Picard catch; the F-049 i005 stale-cursor
    skip) at validation time; the recording-path repair (T005) prevents it at sync time.
    #>
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    $contextPath = Join-Path $ProjectRoot '.specrew\start-context.json'
    if (-not (Test-Path -LiteralPath $contextPath -PathType Leaf)) { return }

    try {
        $context = Get-Content -LiteralPath $contextPath -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 20
    }
    catch {
        Write-TrustHardeningWarning -Category 'boundary-enforcement-unreadable' -Detail 'Could not parse .specrew/start-context.json; state-advance-without-verdict check was skipped.'
        return
    }

    # Direct PSObject.Properties access (NOT Get-ObjectPropertyString): validate-governance.ps1
    # defines that helper twice with different parameter names (-Names vs -PropertyNames); the later
    # definition shadows the first, so -Names silently returns null. Direct access is unambiguous.
    $sessionState = $context.PSObject.Properties['session_state']
    if ($null -eq $sessionState -or $null -eq $sessionState.Value) { return }
    $btProp = $sessionState.Value.PSObject.Properties['boundary_type']
    $boundary = if ($null -ne $btProp) { [string]$btProp.Value } else { '' }
    if ([string]::IsNullOrWhiteSpace($boundary)) { return }

    $humanVerdictBoundaries = @('before-implement', 'review-signoff', 'iteration-closeout', 'feature-closeout')
    if ($boundary -notin $humanVerdictBoundaries) { return }

    # FR-003/FR-004: this check must NOT count bare to_boundary name matches across the
    # ENTIRE unscoped history, or a PRIOR iteration cycle's same-named approval silences it.
    # It consumes THE shared cycle-aware primitive (fail-closed on an unreadable ledger) so
    # the validator and the sync ratchet cannot drift - sharing input fields is not
    # consuming the primitive.
    $unreconciledCrossing = $null
    try {
        $unreconciledCrossing = Get-SpecrewUnreconciledBoundary -ProjectRoot $ProjectRoot
    }
    catch {
        Write-TrustHardeningWarning -Category 'skipped-boundary-unreconciled' -Detail ("VALIDATION FAIL: {0}" -f $_.Exception.Message)
        return
    }
    if ($null -eq $unreconciledCrossing) { return }

    $iterProp = $sessionState.Value.PSObject.Properties['iteration_number']
    $iterationRef = if ($null -ne $iterProp) { [string]$iterProp.Value } else { '' }
    Write-TrustHardeningWarning -Category 'state-advance-without-verdict' -Detail ("Active session boundary advanced to human-judgment gate '{0}' (iteration {1}) without a matching CURRENT-CYCLE boundary_enforcement.verdict_history entry naming an authorizing human. Record the human verdict explicitly or roll the boundary back." -f $boundary, $(if ([string]::IsNullOrWhiteSpace($iterationRef)) { '(unknown)' } else { $iterationRef }))

    # FR-003 (hardening feature): the unauthorized working boundary is the NORMAL between-packet-and-reply
    # state (WARN above). The FAIL discriminator - was a human-judgment step PASSED, not merely
    # awaited? - is likewise derived from the shared primitives (run-2594b7b5 round-2 catch: a raw
    # pending_next_boundary field read here was still a per-site copy). A multi-boundary gap, or an
    # earliest pending ask that is not the working boundary itself, means the session moved past an
    # unresolved approval; the work recorded under the skipped step has no human decision behind it.
    try {
        $pendingCrossing = Get-SpecrewPendingBoundaryCrossing -LastAuthorizedBoundary ([string]$unreconciledCrossing.LastAuthorized) -WorkingBoundary ([string]$unreconciledCrossing.Boundary)
        $earliestAsk = [string]$pendingCrossing.PendingToBoundary
        $workingCanonical = [string]$unreconciledCrossing.Boundary
        if ([bool]$pendingCrossing.IsMultiBoundaryGap -or ((-not [string]::IsNullOrWhiteSpace($earliestAsk)) -and $earliestAsk -ne $workingCanonical)) {
            Write-TrustHardeningWarning -Category 'skipped-boundary-unreconciled' -Detail ("VALIDATION FAIL: the session's working boundary is '{0}' but the unresolved approval ask is for '{1}' - a human-judgment step was passed without its verdict. Reconcile before closing anything: approve the waiting step when the assistant asks, or roll back to the last approved commit (the assistant asks for explicit confirmation first)." -f $workingCanonical, $earliestAsk)
        }
    }
    catch {
        Write-TrustHardeningWarning -Category 'skipped-boundary-unreconciled' -Detail ("VALIDATION FAIL: {0}" -f $_.Exception.Message)
    }
}

function Test-SourceWithoutImplementAuthorization {
    <#
    W47 (2026-08-23): THE NO-CODE-WITHOUT-APPROVAL PROMISE GETS MECHANICAL ENFORCEMENT.

    On the KeyContextAI walk a session committed product source (7 files) while
    last_authorized_boundary was `tasks`, the hardening gate was blocked, and no before-implement
    crossing had been minted. Nothing fired: Test-BoundaryStateAdvanceVerdict watches the STATE, and
    the state never advanced - the session wrote code where it stood. Gate checks fire at sync time,
    and a session that never runs the sync never meets them.

    So this checks the TREE against the LEDGER: product source (the shared classifier's definition)
    that changed since the last authorized boundary's own commit, while that boundary is still
    pre-implement, FAILS - an error, not a warning, because code without the verdict is outside the
    process whatever its quality. The remedy is named: the crossing's verdict, or reverting the
    source. Detection is shared with the conformance layer (Get-SpecrewUnauthorizedSourceDrift), so
    the live session and the at-rest validation refuse on the same fact.

    Committed drift only, here: a human's uncommitted scratch edits are not a governance fact yet,
    and the conformance layer already speaks to the live session about them.
    #>
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    if (-not (Get-Command -Name 'Get-SpecrewUnauthorizedSourceDrift' -ErrorAction SilentlyContinue)) { return 0 }
    $drift = $null
    try { $drift = Get-SpecrewUnauthorizedSourceDrift -ProjectRoot $ProjectRoot } catch { return 0 }
    if ($null -eq $drift -or -not [bool]$drift.checked -or -not [bool]$drift.pre_implement) { return 0 }
    $committed = @($drift.committed_source)
    if ($committed.Count -eq 0) { return 0 }

    $shown = @($committed | Select-Object -First 5) -join ', '
    if ($committed.Count -gt 5) { $shown = "$shown (+$($committed.Count - 5) more)" }
    $sourceAuthorizationMessage = "source-without-implement-authorization: {0} product source file(s) changed since the '{1}' authorization ({2}), but implementation has not been approved - verdict_history holds no 'approved for before-implement'. Code written without that verdict is outside the process this project follows, whoever wrote it and however good it is. Either obtain the verdict - complete the hardening gate, run the boundary sync, present the packet, and record the human's 'approved for before-implement' - or revert the source changes: {3}" -f $committed.Count, [string]$drift.authorized_boundary, ([string]$drift.anchor_commit).Substring(0, [Math]::Min(8, ([string]$drift.anchor_commit).Length)), $shown
    Write-Host ("FAIL [trust-hardening] " + $sourceAuthorizationMessage) -ForegroundColor Red
    Add-ValidatorStopMessage -Message $sourceAuthorizationMessage
    return 1
}

function Test-ApprovedFeatureStatusVerdictEvidence {
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    $contextPath = Join-Path $ProjectRoot '.specrew\start-context.json'
    if (-not (Test-Path -LiteralPath $contextPath -PathType Leaf)) { return 0 }

    try {
        $context = Get-Content -LiteralPath $contextPath -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 20
    }
    catch {
        return 0
    }

    $sessionState = $context.PSObject.Properties['session_state']
    if ($null -eq $sessionState -or $null -eq $sessionState.Value) { return 0 }

    $featurePathProp = $sessionState.Value.PSObject.Properties['feature_path']
    $featurePath = if ($null -ne $featurePathProp) { [string]$featurePathProp.Value } else { '' }
    if ([string]::IsNullOrWhiteSpace($featurePath)) { return 0 }
    if (-not [System.IO.Path]::IsPathRooted($featurePath)) {
        $featurePath = Join-Path $ProjectRoot $featurePath
    }

    $specPath = Join-Path $featurePath 'spec.md'
    if (-not (Test-Path -LiteralPath $specPath -PathType Leaf)) { return 0 }

    $specText = Get-Content -LiteralPath $specPath -Raw -Encoding UTF8
    if ($specText -notmatch '(?mi)^\s*\*\*Status\*\*:\s*Approved\s*$' -and $specText -notmatch '(?mi)^\s*Status:\s*Approved\s*$') {
        return 0
    }

    $hasVerdictHistoryEvidence = $false
    $enforcement = $context.PSObject.Properties['boundary_enforcement']
    if ($null -ne $enforcement -and $null -ne $enforcement.Value -and $null -ne $enforcement.Value.PSObject.Properties['verdict_history']) {
        $effectiveVerdictHistory = @()
        $enforcementRead = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot
        if ($null -ne $enforcementRead.EffectiveState -and $enforcementRead.Issues.Count -eq 0) {
            $effectiveVerdictHistory = @($enforcementRead.EffectiveState['verdict_history'])
        }
        $hasVerdictHistoryEvidence = @($effectiveVerdictHistory | Where-Object {
                $null -ne $_ -and
                -not [string]::IsNullOrWhiteSpace((Get-ObjectPropertyString -InputObject $_ -PropertyNames 'authorizing_human')) -and
                ((Get-ObjectPropertyString -InputObject $_ -PropertyNames 'verdict_text') -match '(?i)\bapprov')
            }).Count -gt 0
    }

    $decisionsPath = Join-Path $ProjectRoot '.squad\decisions.md'
    $hasDecisionEvidence = $false
    if (Test-Path -LiteralPath $decisionsPath -PathType Leaf) {
        $decisionsText = Get-Content -LiteralPath $decisionsPath -Raw -Encoding UTF8
        $hasDecisionEvidence = (
            $decisionsText -match '(?i)\b(Type|Decision)\*\*:\s*(authorization|sign-off)' -and
            $decisionsText -match '(?i)\b(Approving Human|Authorizing Human)\*\*:\s*(?!pending|none|null)\S+' -and
            $decisionsText -match '(?i)\b(Authorization Text|Verdict Text)\*\*:\s*.*\bapprov'
        )
    }

    if (-not $hasVerdictHistoryEvidence -and -not $hasDecisionEvidence) {
        Write-TrustHardeningWarning -Category 'approved-status-without-verdict' -Detail ("Feature spec declares Status: Approved without matching human verdict evidence in boundary_enforcement.verdict_history or .squad/decisions.md: {0}" -f (Convert-ToRepoMarkdownPath -ProjectRoot $ProjectRoot -TargetPath $specPath))
        Add-ValidatorStopMessage -Message ("Feature spec declares Status: Approved without matching human verdict evidence in boundary_enforcement.verdict_history or .squad/decisions.md: {0}" -f (Convert-ToRepoMarkdownPath -ProjectRoot $ProjectRoot -TargetPath $specPath))
        return 1
    }

    return 0
}

function Test-SessionStateBoundaryCanonical {
    # Proposal 090: catches non-canonical boundary strings (e.g., 'feature-closed',
    # 'iteration-closed') and active=true + boundary=feature-closeout contradiction.
    # Both failure modes manifest when the Crew bypasses Invoke-SpecrewBoundaryStateSync
    # and manually edits state files. See Proposal 090 for empirical motivation.
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    $canonicalSet = Get-SpecrewCanonicalBoundaryTypes
    $closureSet = Get-SpecrewClosureBoundaryTypes
    $failures = New-Object System.Collections.Generic.List[string]

    # 202 T032 (B4F-146's class): a feature stays active while its closeout decision is pending, and becomes inactive
    # when the human approves it. So "active at a closure boundary" is a contradiction only once that closure is
    # the last authorized boundary; before that it is the pending decision.
    $closureAuthorized = $false
    $startContextForClosure = Join-Path -Path $ProjectRoot -ChildPath '.specrew\start-context.json'
    if (Test-Path -LiteralPath $startContextForClosure -PathType Leaf) {
        try {
            $closureContext = Get-Content -LiteralPath $startContextForClosure -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($null -ne $closureContext.boundary_enforcement -and [string]$closureContext.boundary_enforcement.last_authorized_boundary -in $closureSet) { $closureAuthorized = $true }
        }
        catch { $closureAuthorized = $false }
    }

    # Check 1: .specrew/start-context.json
    $startContextPath = Join-Path -Path $ProjectRoot -ChildPath '.specrew\start-context.json'
    if (Test-Path -LiteralPath $startContextPath -PathType Leaf) {
        try {
            $startContext = Get-Content -LiteralPath $startContextPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($null -ne $startContext.session_state) {
                $boundary = [string]$startContext.session_state.boundary_type
                $active = $startContext.session_state.active
                if (-not [string]::IsNullOrWhiteSpace($boundary) -and $boundary -notin $canonicalSet) {
                    $null = $failures.Add("$startContextPath`: session_state.boundary_type value '$boundary' is not in the canonical set. Canonical: $($canonicalSet -join ', '). Use the appropriate /speckit.specrew-speckit.sync-<phase> command (Proposal 090) instead of manual edits.")
                }
                if ($active -eq $true -and $boundary -in $closureSet -and $closureAuthorized) {
                    $null = $failures.Add("$startContextPath`: session_state.active=true is contradictory with session_state.boundary_type='$boundary' (closure boundaries imply inactive state). Invoke /speckit.specrew-speckit.sync-feature-closeout to canonicalize.")
                }
            }
        }
        catch {
            # Skip parse failures; other validator rules handle malformed JSON
        }
    }

    # Check 2: .specrew/last-start-prompt.md frontmatter
    $promptPath = Join-Path -Path $ProjectRoot -ChildPath '.specrew\last-start-prompt.md'
    if (Test-Path -LiteralPath $promptPath -PathType Leaf) {
        try {
            $promptLines = @(Get-Content -LiteralPath $promptPath -Encoding UTF8)
            $promptBoundary = $null
            $promptActive = $null
            $inFrontmatter = $false
            $frontmatterDelimiterCount = 0
            for ($i = 0; $i -lt $promptLines.Count; $i++) {
                $line = $promptLines[$i]
                if ($line.Trim() -eq '---') {
                    $frontmatterDelimiterCount++
                    $inFrontmatter = ($frontmatterDelimiterCount -eq 1)
                    if ($frontmatterDelimiterCount -ge 2) { break }
                    continue
                }
                if (-not $inFrontmatter) { continue }
                if ($line -match '^session_state_boundary:\s*(.+?)\s*$') {
                    $promptBoundary = $matches[1].Trim().Trim('"').Trim("'")
                }
                elseif ($line -match '^session_state_active:\s*(.+?)\s*$') {
                    $promptActive = $matches[1].Trim().ToLower()
                }
            }
            if (-not [string]::IsNullOrWhiteSpace($promptBoundary) -and $promptBoundary -notin $canonicalSet) {
                $null = $failures.Add("$promptPath`: session_state_boundary value '$promptBoundary' is not in the canonical set. Canonical: $($canonicalSet -join ', '). Use the appropriate /speckit.specrew-speckit.sync-<phase> command (Proposal 090) instead of manual edits.")
            }
            if ($promptActive -eq 'true' -and $promptBoundary -in $closureSet -and $closureAuthorized) {
                $null = $failures.Add("$promptPath`: session_state_active=true is contradictory with session_state_boundary='$promptBoundary' (closure boundaries imply inactive state). Invoke /speckit.specrew-speckit.sync-feature-closeout to canonicalize.")
            }
        }
        catch {
            # Skip parse failures
        }
    }

    # Check 3: .squad/identity/now.md frontmatter
    $nowPath = Join-Path -Path $ProjectRoot -ChildPath '.squad\identity\now.md'
    if (Test-Path -LiteralPath $nowPath -PathType Leaf) {
        try {
            $nowLines = @(Get-Content -LiteralPath $nowPath -Encoding UTF8)
            $nowBoundary = $null
            $nowActive = $null
            $inFrontmatter = $false
            $frontmatterDelimiterCount = 0
            for ($i = 0; $i -lt $nowLines.Count; $i++) {
                $line = $nowLines[$i]
                if ($line.Trim() -eq '---') {
                    $frontmatterDelimiterCount++
                    $inFrontmatter = ($frontmatterDelimiterCount -eq 1)
                    if ($frontmatterDelimiterCount -ge 2) { break }
                    continue
                }
                if (-not $inFrontmatter) { continue }
                if ($line -match '^session_state_boundary:\s*(.+?)\s*$') {
                    $nowBoundary = $matches[1].Trim().Trim('"').Trim("'")
                }
                elseif ($line -match '^session_state_active:\s*(.+?)\s*$') {
                    $nowActive = $matches[1].Trim().ToLower()
                }
            }
            if (-not [string]::IsNullOrWhiteSpace($nowBoundary) -and $nowBoundary -notin $canonicalSet) {
                $null = $failures.Add("$nowPath`: session_state_boundary value '$nowBoundary' is not in the canonical set. Canonical: $($canonicalSet -join ', '). Use the appropriate /speckit.specrew-speckit.sync-<phase> command (Proposal 090) instead of manual edits.")
            }
            if ($nowActive -eq 'true' -and $nowBoundary -in $closureSet -and $closureAuthorized) {
                $null = $failures.Add("$nowPath`: session_state_active=true is contradictory with session_state_boundary='$nowBoundary' (closure boundaries imply inactive state). Invoke /speckit.specrew-speckit.sync-feature-closeout to canonicalize.")
            }
        }
        catch {
            # Skip parse failures
        }
    }

    # Check 4: iteration state.md Current Phase value — scoped to the ACTIVE
    # iteration only (per session_state in start-context.json). Legacy historical
    # iterations with non-canonical Current Phase values (e.g., 'complete',
    # 'closed') are out of scope here per Proposal 090 — they're addressed by
    # a separate one-time migration chore. The point of this check is to catch
    # the bug class in NEWLY-active iterations, not retroactively across history.
    $activeFeatureRef = $null
    $activeIterationNumber = $null
    if (Test-Path -LiteralPath $startContextPath -PathType Leaf) {
        try {
            $startContext = Get-Content -LiteralPath $startContextPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($null -ne $startContext.session_state -and $startContext.session_state.active -eq $true) {
                $activeFeatureRef = [string]$startContext.session_state.feature_ref
                $activeIterationNumber = [string]$startContext.session_state.iteration_number
            }
        }
        catch {
            # Skip parse failures
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($activeFeatureRef) -and -not [string]::IsNullOrWhiteSpace($activeIterationNumber)) {
        $activeIterationStatePath = Join-Path -Path $ProjectRoot -ChildPath ("specs\{0}\iterations\{1}\state.md" -f $activeFeatureRef, $activeIterationNumber)
        if (Test-Path -LiteralPath $activeIterationStatePath -PathType Leaf) {
            try {
                $stateLines = @(Get-Content -LiteralPath $activeIterationStatePath -Encoding UTF8)
                for ($i = 0; $i -lt $stateLines.Count; $i++) {
                    if ($stateLines[$i] -match '^\*\*Current Phase\*\*:\s*(.+?)\s*$') {
                        $value = $matches[1].Trim().Trim('"').Trim("'")
                        if (-not [string]::IsNullOrWhiteSpace($value) -and $value -notin $canonicalSet) {
                            $null = $failures.Add(("{0}:{1}: 'Current Phase' value '{2}' is not in the canonical set. Canonical: {3}. Use the canonical sync command (Proposal 090) instead of manual edits." -f $activeIterationStatePath, ($i + 1), $value, ($canonicalSet -join ', ')))
                        }
                        break
                    }
                }
            }
            catch {
                # Skip parse failures
            }
        }
    }

    if ($failures.Count -gt 0) {
        Write-Host 'FAIL Test-SessionStateBoundaryCanonical' -ForegroundColor Red
        foreach ($failure in $failures) {
            Write-Host "  - $failure" -ForegroundColor Red
        Add-ValidatorStopMessage -Message ([string]$failure)
        }
        return $failures.Count
    }

    return 0
}

function Get-PublicReadinessEnabled {
    # Reads `.specrew/config.yml` for `public_readiness.enabled: true|false`.
    # Default false — new projects start private and only opt in to public-readiness
    # checks (LICENSE / NOTICE.md / CHANGELOG.md / docs/versioning.md / README-version-
    # sync) when the user explicitly classifies the project as public-facing. F-025
    # intake (Proposal 063) will flip this to true based on the project-classification
    # question; until then it stays off so new projects don't get noisy WARNs.
    param([string]$ProjectRoot)

    $configPath = Join-Path $ProjectRoot '.specrew\config.yml'
    if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
        return $false
    }

    $insidePublicReadinessBlock = $false
    try {
        foreach ($line in Get-MarkdownContent -Path $configPath) {
            if ($line -match '^public_readiness:\s*$') {
                $insidePublicReadinessBlock = $true
                continue
            }
            if ($insidePublicReadinessBlock) {
                if ($line -match '^\s{2}enabled:\s*"?(true|false)"?\s*$') {
                    return [bool]::Parse($Matches[1])
                }
                if ($line -match '^[^\s]') {
                    # Hit the next top-level key — stop scanning the public_readiness block
                    break
                }
            }
        }
    }
    catch {
        return $false
    }

    return $false
}

function Test-PublicReadinessSurfaces {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    # F-040 dogfooding fix (tip-calc-v2 2026-05-23): public-readiness checks are now
    # opt-in via `.specrew/config.yml#public_readiness.enabled`. New projects default
    # to false — they only fire when the project owner has classified the project as
    # public-facing (intake F-025 will write this from the project-classification
    # answer). Specrew's own dogfooding tree DOES have `public_readiness.enabled: true`
    # in its config so the warnings continue to surface there.
    if (-not (Get-PublicReadinessEnabled -ProjectRoot $ProjectRoot)) {
        return
    }

    try {
        foreach ($artifact in @('LICENSE', 'NOTICE.md', 'CHANGELOG.md')) {
            $artifactPath = Join-Path $ProjectRoot $artifact
            if (-not (Test-Path -LiteralPath $artifactPath -PathType Leaf)) {
                Write-PublicReadinessWarning -Category 'missing-artifact' -Detail $artifact
            }
        }

        $versioningPath = Join-Path $ProjectRoot 'docs\versioning.md'
        if (-not (Test-Path -LiteralPath $versioningPath -PathType Leaf)) {
            Write-PublicReadinessWarning -Category 'missing-artifact' -Detail 'docs/versioning.md'
        }

        $declaredVersion = Get-DeclaredSpecrewVersion -ProjectRoot $ProjectRoot
        if ([string]::IsNullOrWhiteSpace($declaredVersion)) {
            return
        }

        $readmePath = Join-Path $ProjectRoot 'README.md'
        if (-not (Test-Path -LiteralPath $readmePath -PathType Leaf)) {
            return
        }

        $readmeContent = Get-Content -LiteralPath $readmePath -Raw -Encoding UTF8
        if ($readmeContent -notmatch [regex]::Escape($declaredVersion)) {
            Write-PublicReadinessWarning -Category 'stale-version-in-readme' -Detail ("README.md does not contain declared version {0}" -f $declaredVersion)
        }

        $extensionManifestPaths = @(
            @{ Path = (Join-Path $ProjectRoot 'extensions\specrew-speckit\extension.yml'); Label = 'extensions/specrew-speckit/extension.yml' },
            @{ Path = (Join-Path $ProjectRoot '.specify\extensions\specrew-speckit\extension.yml'); Label = '.specify/extensions/specrew-speckit/extension.yml' }
        )

        foreach ($manifest in $extensionManifestPaths) {
            $manifestVersion = Get-ExtensionManifestVersion -ManifestPath $manifest.Path
            if ([string]::IsNullOrWhiteSpace($manifestVersion)) {
                continue
            }

            if ($manifestVersion -ne $declaredVersion) {
                Write-PublicReadinessWarning -Category 'stale-version-in-extension-manifest' -Detail ("{0} declares version '{1}' but .specrew/config.yml declares specrew_version '{2}'. Rule 15 (feature-closeout version management) requires these to match." -f $manifest.Label, $manifestVersion, $declaredVersion)
            }
        }
    }
    catch {
        return
    }
}

function Get-DashboardRendererPath {
    # Resolve the velocity dashboard renderer path. Two layouts supported (same pattern as
    # the sync-boundary-state wrapper after F-040 dogfooding 2026-05-23):
    #   1) Dev-tree: <project>/scripts/internal/dashboard-renderer.ps1
    #   2) Downstream: <installed-Specrew-module-base>/scripts/internal/dashboard-renderer.ps1
    # Returns the first that exists; if neither, returns the dev-tree path so callers'
    # Test-Path checks fail in a predictable way.
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    $devTreePath = Join-Path $ProjectRoot 'scripts\internal\dashboard-renderer.ps1'
    if (Test-Path -LiteralPath $devTreePath -PathType Leaf) {
        return $devTreePath
    }

    $specrewModule = Get-Module -Name 'Specrew' -ListAvailable -ErrorAction SilentlyContinue |
        Sort-Object Version -Descending |
        Select-Object -First 1
    if ($null -ne $specrewModule) {
        $modulePath = Join-Path $specrewModule.ModuleBase 'scripts\internal\dashboard-renderer.ps1'
        if (Test-Path -LiteralPath $modulePath -PathType Leaf) {
            return $modulePath
        }
    }

    return $devTreePath
}

function Get-FeatureOrdinalFromRef {
    param([AllowNull()][string]$FeatureRef)

    if ([string]::IsNullOrWhiteSpace($FeatureRef)) {
        return $null
    }

    if ($FeatureRef -match '^(?<ordinal>\d+)-') {
        return [int]$Matches['ordinal']
    }

    return $null
}

function Get-IterationOrdinalFromRef {
    param([AllowNull()][string]$IterationRef)

    if ([string]::IsNullOrWhiteSpace($IterationRef)) {
        return $null
    }

    if ($IterationRef -match '^\d+$') {
        return [int]$IterationRef
    }

    return $null
}

function Test-DashboardGovernanceSurfaces {
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    $rendererPath = Get-DashboardRendererPath -ProjectRoot $ProjectRoot
    if (-not (Test-Path -LiteralPath $rendererPath -PathType Leaf)) {
        return
    }

    # FR-008 (T009): read the closed index with this validator's own reader, before the renderer is loaded.
    # A renderer from an installed Specrew module dot-sources that module's shared-governance.ps1, which may
    # be older and replace the reader with one that drops the closure stamp.
    $dashboardClosedIndex = Get-SpecrewClosedIterationIndex -ProjectRoot $ProjectRoot

    . $rendererPath

    $features = @(Get-SpecrewFeatureRecords -ProjectRoot $ProjectRoot)
    $roadmapDefinition = Read-SpecrewRoadmapDefinition -ProjectRoot $ProjectRoot
    if ($roadmapDefinition.exists) {
        foreach ($warning in @($roadmapDefinition.warnings)) {
            Write-DashboardGovernanceWarning -Category 'roadmap-schema' -Detail $warning
        }

        $roadmapProgress = Get-SpecrewRoadmapProgress -RoadmapDefinition $roadmapDefinition -FeatureRecords $features
        foreach ($warning in @($roadmapProgress.warnings)) {
            $category = if ($warning -like 'Roadmap drift:*') { 'roadmap-drift' } else { 'roadmap-schema' }
            Write-DashboardGovernanceWarning -Category $category -Detail $warning
        }
    }

    # The feature-closeout dashboard check below keeps its feature-number cut-off (features 017 and later).
    $dashboardRolloutFeatureOrdinal = 17
    $dashboardRolloutIterationFloor = 2

    # FR-008 (T009): the closed-iteration dashboard check declares the date it shipped (d4284c8a) and the
    # status it applies to. It judges an iteration only when iteration closeout stamped it on or after that
    # date (Test-SpecrewClosedCheckApplies); this replaces its feature-number cut-off. Earlier history is
    # covered by the frozen list (FR-007).
    $closedDashboardCheck = @{
        name              = 'missing-dashboard-auto-render-regression'
        since             = [datetime]::new(2026, 5, 26)
        applies_to_status = 'complete'
    }

    foreach ($feature in $features) {
        $featureOrdinal = Get-FeatureOrdinalFromRef -FeatureRef $feature.feature_ref

        foreach ($iteration in @($feature.closed_iterations)) {
            if (-not (Test-SpecrewClosedCheckApplies -ClosedIndex $dashboardClosedIndex -Feature ([string]$feature.feature_ref) -Iteration ([string]$iteration.iteration_ref) -Since $closedDashboardCheck.since)) {
                continue
            }
            # applies_to_status (FR-007, plan verdict): complete iterations only. An abandoned iteration was
            # never closed out, so no dashboard was rendered for it, and it owes none.
            if ((Get-SpecrewIterationStatusValue -StatePath (Join-Path $iteration.iteration_directory 'state.md')) -eq 'abandoned') {
                continue
            }

            $dashboardPath = Join-Path $iteration.iteration_directory 'dashboard.md'
            if (-not (Test-Path -LiteralPath $dashboardPath -PathType Leaf)) {
                $diagnosis = Get-MissingDashboardDiagnosis -IterationDirectory $iteration.iteration_directory
                Write-DashboardGovernanceWarning -Category $diagnosis.Category -Detail ("{0}: closed iteration '{1} {2}'." -f $diagnosis.DetailPrefix, $feature.feature_ref, $iteration.iteration_ref)
            }
            else {
                $dashboardText = Get-Content -LiteralPath $dashboardPath -Raw -Encoding UTF8
                if ($dashboardText -notmatch '\*\*Schema\*\*:\s*v1') {
                    Write-DashboardGovernanceWarning -Category 'dashboard-schema-version' -Detail ("Iteration dashboard '{0}' is missing the expected schema marker." -f $dashboardPath)
                }
                if ($dashboardText -match ([char]27 + '\[[0-9;]*[A-Za-z]')) {
                    Write-DashboardGovernanceWarning -Category 'dashboard-artifact-ansi' -Detail ("Iteration dashboard '{0}' still contains ANSI escape sequences; stored snapshots must strip ANSI while preserving Unicode." -f $dashboardPath)
                }
            }
        }

        if ($null -eq $featureOrdinal -or $featureOrdinal -lt $dashboardRolloutFeatureOrdinal) {
            continue
        }

        $hasFeatureCloseout = $false
        if ($null -ne $feature -and $null -ne $feature.PSObject.Properties['has_feature_closeout']) {
            $hasFeatureCloseout = [bool]$feature.has_feature_closeout
        }
        elseif ([string]$feature.feature_status -match '(?i)complete|closed|shipped') {
            $hasFeatureCloseout = $true
        }

        if ($hasFeatureCloseout) {
            $requiresFeatureDashboard = $false
            if ($featureOrdinal -gt $dashboardRolloutFeatureOrdinal) {
                $requiresFeatureDashboard = $true
            }
            elseif ($featureOrdinal -eq $dashboardRolloutFeatureOrdinal) {
                $requiresFeatureDashboard = (@($feature.closed_iterations | Where-Object {
                            $iterationOrdinal = Get-IterationOrdinalFromRef -IterationRef $_.iteration_ref
                            $null -ne $iterationOrdinal -and $iterationOrdinal -ge $dashboardRolloutIterationFloor
                        })).Count -gt 0
            }

            if (-not $requiresFeatureDashboard) {
                continue
            }

            if (-not (Test-Path -LiteralPath $feature.closeout_dashboard_path -PathType Leaf)) {
                Write-DashboardGovernanceWarning -Category 'missing-feature-dashboard-auto-render-regression' -Detail ("Closed Specrew feature '{0}' is missing closeout-dashboard.md; feature-closeout auto-render regression suspected." -f $feature.feature_ref)
            }
            else {
                $closeoutText = Get-Content -LiteralPath $feature.closeout_dashboard_path -Raw -Encoding UTF8
                if ($closeoutText -notmatch '\*\*Schema\*\*:\s*v1') {
                    Write-DashboardGovernanceWarning -Category 'dashboard-schema-version' -Detail ("Feature closeout dashboard '{0}' is missing the expected schema marker." -f $feature.closeout_dashboard_path)
                }
                if ($closeoutText -match ([char]27 + '\[[0-9;]*[A-Za-z]')) {
                    Write-DashboardGovernanceWarning -Category 'dashboard-artifact-ansi' -Detail ("Feature closeout dashboard '{0}' still contains ANSI escape sequences; stored snapshots must strip ANSI while preserving Unicode." -f $feature.closeout_dashboard_path)
                }
            }
        }
    }
}

function Test-CopilotInstructionsClassifierCompatibility {
    param(
        [string]$ProjectRoot,
        [System.Collections.Generic.List[string]]$Errors
    )

    $instructionsPath = Join-Path $ProjectRoot '.github\copilot-instructions.md'
    if (-not (Test-Path -LiteralPath $instructionsPath -PathType Leaf)) {
        return
    }

    try {
        $classification = Test-CopilotInstructionsChangeType -BeforePath $instructionsPath -AfterPath $instructionsPath
    }
    catch {
        Add-RepoStructuredValidationFailure -Errors $Errors -ProjectRoot $ProjectRoot -TargetPath $instructionsPath -LineNumber $null -Category 'bookkeeping-classifier' -Message ("Unable to evaluate .github/copilot-instructions.md with the classifier helper: {0}" -f $_.Exception.Message) -RemediationHint 'Repair Test-CopilotInstructionsChangeType.ps1 so validator compatibility checks can classify copilot-instructions changes.'
        return
    }

    if ($null -eq $classification -or $classification.Classification -notin @('bookkeeping', 'behavior')) {
        Add-RepoStructuredValidationFailure -Errors $Errors -ProjectRoot $ProjectRoot -TargetPath $instructionsPath -LineNumber $null -Category 'bookkeeping-classifier' -Message 'The copilot-instructions classifier helper returned an invalid classification.' -RemediationHint 'Return either bookkeeping or behavior from Test-CopilotInstructionsChangeType.ps1.'
        return
    }

    if ($classification.Classification -ne 'bookkeeping' -or [bool]$classification.RequiresRestart) {
        Add-RepoStructuredValidationFailure -Errors $Errors -ProjectRoot $ProjectRoot -TargetPath $instructionsPath -LineNumber $null -Category 'bookkeeping-classifier' -Message 'Identical copilot-instructions content must classify as bookkeeping with no restart requirement.' -RemediationHint 'Keep Test-CopilotInstructionsChangeType.ps1 conservative for real behavior changes, but allow identical or bookkeeping-only content to stay restart-free.'
    }
}

function Find-CanonicalMetadataLabelLineNumber {
    param(
        [string[]]$Lines,
        [string]$Label
    )

    $pattern = '^\*\*' + [regex]::Escape($Label) + '\*\*:\s*(.*?)\s*$'
    return Find-LineNumberByPattern -Lines $Lines -Pattern $pattern -CaseSensitive
}

function Find-NonCanonicalMetadataLabelLineNumber {
    param(
        [string[]]$Lines,
        [string]$Label
    )

    $aliasPatterns = switch ($Label) {
        'Iteration Status' { @('^(?!\*\*)\s*Overall Status\s*:\s*.*$') ; break }
        'Current Phase' { @('^(?!\*\*)\s*Planning Phase\s*:\s*.*$') ; break }
        default { @() }
    }

    $trimmedLabel = [regex]::Escape($Label.Trim())
    $patterns = @(
        '^\*\*' + $trimmedLabel + '\*\*:\s*.*$',
        '^(?!\*\*)\s*' + $trimmedLabel + '\s*:\s*.*$',
        '^#+\s*' + $trimmedLabel + '\s*$',
        '^\s*-\s*' + $trimmedLabel + '\s*:\s*.*$'
    ) + $aliasPatterns

    foreach ($pattern in $patterns) {
        $lineNumber = Find-LineNumberByPattern -Lines $Lines -Pattern $pattern
        if ($null -ne $lineNumber) {
            return $lineNumber
        }
    }

    return $null
}

function Resolve-RepoMarkdownArtifactPath {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [AllowNull()][string]$ArtifactRef
    )

    $normalizedRef = Normalize-MarkdownCell $ArtifactRef
    if (Test-IsNullish $normalizedRef) {
        return $null
    }

    if ($normalizedRef -match '<[^>]+>') {
        return $null
    }

    $candidate = $normalizedRef -replace '/', '\'
    if ([System.IO.Path]::IsPathRooted($candidate)) {
        return [System.IO.Path]::GetFullPath($candidate)
    }

    return [System.IO.Path]::GetFullPath((Join-Path $ProjectRoot $candidate))
}

function Get-ObjectPropertyString {
    param(
        [AllowNull()][object]$InputObject,

        [Alias('Names')]
        [string[]]$PropertyNames
    )

    if ($null -eq $InputObject) {
        return $null
    }

    if ($InputObject -is [System.Collections.IDictionary] -or $InputObject -is [System.Collections.Specialized.IOrderedDictionary]) {
        foreach ($propertyName in $PropertyNames) {
            if ($InputObject.Contains($propertyName) -and -not [string]::IsNullOrWhiteSpace([string]$InputObject[$propertyName])) {
                return [string]$InputObject[$propertyName]
            }
        }

        return $null
    }

    foreach ($propertyName in $PropertyNames) {
        $property = $InputObject.PSObject.Properties[$propertyName]
        if ($null -ne $property) {
            return [string]$property.Value
        }
    }

    return $null
}

function Get-Phase2HardeningPlanContext {
    param(
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [Parameter(Mandatory = $true)]
        [string[]]$PlanLines,

        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    $hasPhase2Section = Test-HeadingPresent -Lines $PlanLines -Heading 'Phase 2 Hardening and Specialist Review Planning'
    $sliceScope = Normalize-MarkdownCell (Get-MarkdownMetadataValue -Lines $PlanLines -Label 'Phase 2 Slice Scope')
    $artifactRef = Normalize-MarkdownCell (Get-MarkdownMetadataValue -Lines $PlanLines -Label 'Hardening Gate Artifact')

    if (-not $hasPhase2Section -and (Test-IsNullish $sliceScope) -and (Test-IsNullish $artifactRef)) {
        return $null
    }

    $routingRows = @(Get-MarkdownSectionTableAnyLevel -Lines $PlanLines -Heading 'Routing Policy')
    $requestedReviewClass = if ($routingRows.Count -gt 0) {
        Normalize-MarkdownCell (Get-ObjectPropertyString -InputObject $routingRows[0] -PropertyNames @('Requested Reasoning / Review Class', 'Requested Review Class'))
    }
    else {
        $null
    }

    return [pscustomobject]@{
        HasSection                 = $hasPhase2Section
        SliceScope                 = $sliceScope
        HardeningGateArtifactRef   = $artifactRef
        HardeningGateArtifactPath  = Resolve-RepoMarkdownArtifactPath -ProjectRoot $ProjectRoot -ArtifactRef $artifactRef
        RequestedReviewClass       = $requestedReviewClass
        IsImplicit                 = $false
    }
}

function Get-HardeningExpectedVerdict {
    param(
        [Parameter(Mandatory = $true)]
        [object]$HardeningState
    )

    if ($HardeningState.BlocksImplementation) {
        return 'blocked'
    }

    $hasApprovedDeferral = @(
        $HardeningState.ConcernRows |
            Where-Object { (Normalize-MarkdownCell ([string]$_.Status)).ToLowerInvariant() -eq 'deferred-with-approval' } |
            Select-Object -First 1
    ).Count -gt 0

    if ($hasApprovedDeferral) {
        return 'deferred-with-approval'
    }

    return 'ready'
}

function Test-Phase2HardeningGate {
    param(
        [Parameter(Mandatory = $true)]
        [string]$IterationDirectory,

        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [Parameter(Mandatory = $true)]
        [string[]]$PlanLines,

        [Parameter(Mandatory = $true)]
        [string]$IterationStatus,

        [System.Collections.Generic.List[string]]$Errors
    )

    $requiresGateEnforcement = $IterationStatus -in @('executing', 'reviewing', 'retro', 'complete')
    $planContext = Get-Phase2HardeningPlanContext -PlanLines $PlanLines -ProjectRoot $ProjectRoot
    if ($null -eq $planContext) {
        $implicitHardeningGatePath = Join-Path $IterationDirectory 'quality\hardening-gate.md'
        $implicitHardeningGateRef = Convert-ToRepoMarkdownPath -ProjectRoot $ProjectRoot -TargetPath $implicitHardeningGatePath
        $hasImplicitArtifact = Test-Path -LiteralPath $implicitHardeningGatePath -PathType Leaf
        $hasImplicitPlanSignal = @(
            $PlanLines |
                Where-Object { $_ -match '(?i)hardening-gate\.md|hardening gate' } |
                Select-Object -First 1
        ).Count -gt 0

        if (-not $hasImplicitArtifact -and -not $hasImplicitPlanSignal) {
            return
        }

        if (-not $requiresGateEnforcement -and -not $hasImplicitArtifact) {
            return
        }

        $planContext = [pscustomobject]@{
            HasSection                = $false
            SliceScope                = $null
            HardeningGateArtifactRef  = $implicitHardeningGateRef
            HardeningGateArtifactPath = $implicitHardeningGatePath
            RequestedReviewClass      = $null
            IsImplicit                = $true
        }
    }

    if (-not $planContext.IsImplicit -and -not $planContext.HasSection) {
        $Errors.Add('plan.md must keep the Phase 2 Hardening and Specialist Review Planning section when hardening-gate metadata is present')
        return
    }

    if (-not $planContext.IsImplicit) {
        foreach ($requiredField in @(
                @{ Label = 'Phase 2 Slice Scope'; Value = $planContext.SliceScope },
                @{ Label = 'Hardening Gate Artifact'; Value = $planContext.HardeningGateArtifactRef }
            )) {
            if (Test-IsNullish ([string]$requiredField.Value)) {
                $Errors.Add(("plan.md is missing required Phase 2 hardening metadata: {0}" -f $requiredField.Label))
            }
        }
    }

    if (-not $requiresGateEnforcement -and [string]::IsNullOrWhiteSpace($planContext.HardeningGateArtifactPath)) {
        return
    }

    if ([string]::IsNullOrWhiteSpace($planContext.HardeningGateArtifactPath)) {
        $Errors.Add('plan.md Hardening Gate Artifact must resolve to a concrete repo-relative path before implementation can proceed')
        return
    }

    if (-not (Test-Path -LiteralPath $planContext.HardeningGateArtifactPath -PathType Leaf)) {
        $Errors.Add(("Missing required hardening artifact: {0}" -f $planContext.HardeningGateArtifactRef))
        return
    }

    $hardeningState = Get-HardeningGateState -Path $planContext.HardeningGateArtifactPath -ProjectRoot $ProjectRoot
    $expectedIterationRef = Convert-ToRepoMarkdownPath -ProjectRoot $ProjectRoot -TargetPath $IterationDirectory
    $expectedSpecPath = Resolve-PlanSpecPath -PlanLines $PlanLines -IterationDirectory $IterationDirectory
    $expectedFeatureRef = if ($null -ne $expectedSpecPath) {
        Convert-ToRepoMarkdownPath -ProjectRoot $ProjectRoot -TargetPath $expectedSpecPath
    }
    else {
        $null
    }

    foreach ($metadataCheck in @(
            @{ Label = 'Schema'; Actual = [string]$hardeningState.Metadata.Schema; Expected = 'v1' },
            @{ Label = 'Gate ID'; Actual = [string]$hardeningState.Metadata.GateId; Expected = 'pre-implementation-hardening' },
            @{ Label = 'Iteration Ref'; Actual = [string]$hardeningState.Metadata.IterationRef; Expected = $expectedIterationRef }
        )) {
        if ((Normalize-MarkdownCell $metadataCheck.Actual) -ne (Normalize-MarkdownCell $metadataCheck.Expected)) {
            $Errors.Add(("hardening-gate.md metadata '{0}' should be '{1}' but found '{2}'" -f $metadataCheck.Label, $metadataCheck.Expected, $metadataCheck.Actual))
        }
    }

    if (-not (Test-IsNullish $expectedFeatureRef) -and (Normalize-MarkdownCell ([string]$hardeningState.Metadata.FeatureRef)) -ne $expectedFeatureRef) {
        $Errors.Add(("hardening-gate.md metadata 'Feature Ref' should be '{0}' but found '{1}'" -f $expectedFeatureRef, $hardeningState.Metadata.FeatureRef))
    }

    if (-not (Test-IsNullish $planContext.RequestedReviewClass) -and
        (Normalize-MarkdownCell ([string]$hardeningState.Metadata.RequestedReviewClass)) -ne $planContext.RequestedReviewClass) {
        $Errors.Add(("hardening-gate.md requested review class '{0}' does not match the Phase 2 routing policy '{1}'" -f $hardeningState.Metadata.RequestedReviewClass, $planContext.RequestedReviewClass))
    }

    if (Test-IterationRequiresCanonicalHardeningConcerns -IterationDirectory $IterationDirectory) {
        $hardeningGatePath = $planContext.HardeningGateArtifactPath
        $hardeningGateLines = @(Get-MarkdownContent -Path $hardeningGatePath)
        $concernHeadingLine = Find-LineNumberByPattern -Lines $hardeningGateLines -Pattern '^#{2,3}\s+Concern Review\b'
        $expectedConcernDefinitions = @(Get-CanonicalHardeningConcernDefinitions -ProjectRoot $ProjectRoot)
        $expectedConcernIds = @($expectedConcernDefinitions | ForEach-Object { $_.ConcernId })

        if ($hardeningState.ConcernRows.Count -lt $expectedConcernIds.Count) {
            Add-RepoStructuredValidationFailure -Errors $Errors -ProjectRoot $ProjectRoot -TargetPath $hardeningGatePath -LineNumber $concernHeadingLine -Category 'concern-order' -Message ("hardening-gate.md is missing canonical concern rows; expected at least {0} Concern Review rows but found {1}" -f $expectedConcernIds.Count, $hardeningState.ConcernRows.Count) -RemediationHint 'Ensure the five canonical concerns appear as rows 1 through 5 before any feature-specific concerns.'
        }

        foreach ($definition in $expectedConcernDefinitions) {
            $concernId = $definition.ConcernId
            $matchedItems = @($hardeningState.ConcernRows | Where-Object { [string]$_.Concern -eq $concernId })
            if ($matchedItems.Count -ne 1) {
                Add-RepoStructuredValidationFailure -Errors $Errors -ProjectRoot $ProjectRoot -TargetPath $hardeningGatePath -LineNumber $concernHeadingLine -Category 'concern-order' -Message ("hardening-gate.md must contain exactly one canonical concern row for '{0}'" -f $concernId) -RemediationHint 'Keep each canonical concern visible exactly once in the Concern Review table.'
                continue
            }

            $rowIndex = $definition.Position - 1
            if ($rowIndex -ge $hardeningState.ConcernRows.Count) {
                Add-RepoStructuredValidationFailure -Errors $Errors -ProjectRoot $ProjectRoot -TargetPath $hardeningGatePath -LineNumber $concernHeadingLine -Category 'concern-order' -Message ("hardening-gate.md is missing canonical concern '{0}' at required row position {1}" -f $concernId, $definition.Position) -RemediationHint 'Add the missing canonical concern so rows 1 through 5 match the canonical contract order.'
                continue
            }

            $actualConcern = Normalize-MarkdownCell ([string]$hardeningState.ConcernRows[$rowIndex].Concern)
            if ($actualConcern -ne $concernId) {
                $actualLineNumber = Find-LineNumberByPattern -Lines $hardeningGateLines -Pattern ('^\|\s*`?' + [regex]::Escape($actualConcern) + '`?\s*\|')
                Add-RepoStructuredValidationFailure -Errors $Errors -ProjectRoot $ProjectRoot -TargetPath $hardeningGatePath -LineNumber $actualLineNumber -Category 'concern-order' -Message ("hardening-gate.md row {0} must be canonical concern '{1}' but found '{2}'" -f $definition.Position, $concernId, $actualConcern) -RemediationHint 'Reorder the Concern Review table so the five canonical concerns appear first in the required order.'
            }
        }
    }

    $concernEvaluations = @()
    foreach ($concern in @($hardeningState.ConcernRows)) {
        $evaluation = Get-HardeningConcernEvaluation -Concern $concern -ProjectRoot $ProjectRoot
        $concernEvaluations += $evaluation

        foreach ($issue in @($evaluation.Issues)) {
            # Skip "before implementation can proceed" errors for iterations past executing status
            if ($IterationStatus -ne 'executing' -and $issue -match 'before implementation can proceed') {
                continue
            }
            $Errors.Add(("hardening-gate.md concern '{0}' {1}" -f $concern.Concern, $issue))
        }
    }

    $expectedVerdict = Get-HardeningExpectedVerdict -HardeningState $hardeningState
    $actualVerdict = (Normalize-MarkdownCell ([string]$hardeningState.Metadata.OverallVerdict)).ToLowerInvariant()
    # Feature 207 iteration 002 T003 (FR-061, D-10): AFTER A RECORDED DEFERRAL THE HEADER IS NOT A SECOND APPROVAL. The
    # verdict is computed from the rows, and the gate template says so; a human whose typed deferral was recorded and
    # whose row names that decision was then refused twice more, for a header verdict that still read `ready` and for a
    # gate-level Approval Ref - one reference, which cannot name two rows deferred by two decisions. The header verdict
    # is taken when it is the computed one, or `ready` where the computed one is deferred-with-approval. Every other
    # value is refused as before, and so is `ready` on a gate whose rows compute to blocked.
    $staleReadyAfterDeferral = ($expectedVerdict -eq 'deferred-with-approval' -and $actualVerdict -eq 'ready')
    if ($actualVerdict -ne $expectedVerdict -and -not $staleReadyAfterDeferral) {
        $Errors.Add(("hardening-gate.md overall verdict should be '{0}' based on the concern rows but found '{1}'" -f $expectedVerdict, $hardeningState.Metadata.OverallVerdict))
    }

    switch ($expectedVerdict) {
        'blocked' {
            if (-not (Test-IsNullish ([string]$hardeningState.Metadata.ApprovalRef))) {
                $Errors.Add('hardening-gate.md must not publish a gate-level Approval Ref while the overall verdict remains blocked')
            }

            # Only block validation during executing status (before implementation completes)
            # For retro/complete, the gate records historical state but doesn't block validation
            if ($IterationStatus -eq 'executing') {
                $blockingConcernIds = @($hardeningState.BlockingConcerns | ForEach-Object { [string]$_.Concern })
                $Errors.Add(("hardening-gate.md still blocks implementation via unresolved concern(s): {0}" -f ($blockingConcernIds -join ', ')))
            }
        }
        'deferred-with-approval' {
            if (Test-IsNullish ([string]$hardeningState.Metadata.ApprovalRef)) {
                # T003 (FR-061, D-10): no gate-level reference is asked for when every deferred row names a decision
                # with the human's approval. A deferred row that names none keeps this refusal beside its own.
                $deferredRows = @($concernEvaluations | Where-Object { [string]$_.Status -eq 'deferred-with-approval' })
                $everyDeferredRowApproved = ($deferredRows.Count -gt 0 -and @($deferredRows | Where-Object { -not [bool]$_.HasHumanApproval }).Count -eq 0)
                if (-not $everyDeferredRowApproved) {
                    $Errors.Add('hardening-gate.md must record a gate-level Approval Ref when the verdict is deferred-with-approval')
                }
            }
            elseif ($null -eq $hardeningState.ApprovalRecord -or -not $hardeningState.ApprovalRecord.HasHumanApproval) {
                $Errors.Add(("hardening-gate.md approval reference '{0}' is missing explicit human approval evidence in .squad\decisions.md" -f $hardeningState.Metadata.ApprovalRef))
            }
        }
        'ready' {
            if (-not (Test-IsNullish ([string]$hardeningState.Metadata.ApprovalRef))) {
                $Errors.Add('hardening-gate.md must not retain a gate-level Approval Ref after all blocking concerns are fully ready')
            }
        }
    }

    $explicitEvidenceRows = @(
        $concernEvaluations |
            Where-Object { $_.HasExplicitEvidenceFields }
    )
    if ($IterationStatus -eq 'complete' -and $explicitEvidenceRows.Count -gt 0) {
        $closureBlockingConcernIds = @(
            $hardeningState.ConcernRows |
                Where-Object { Test-HardeningConcernBlocksClosure -Concern $_ -ProjectRoot $ProjectRoot } |
                ForEach-Object { [string]$_.Concern }
        )

        if ($closureBlockingConcernIds.Count -gt 0) {
            $message = "hardening-gate.md still requires runtime evidence or explicit closure follow-through for concern(s): {0}" -f ($closureBlockingConcernIds -join ', ')
            $sealedRemedy = Get-SealedHardeningGapRemedy -IterationDirectory $IterationDirectory
            if (-not [string]::IsNullOrEmpty($sealedRemedy)) {
                $message = '{0}. {1}' -f $message, $sealedRemedy
            }
            $Errors.Add($message)
        }
    }
}

function Get-Phase1RequiredQualityGateRows {
    param([string[]]$PlanLines)

    $phaseScope = Normalize-MarkdownCell (Get-MarkdownMetadataValue -Lines $PlanLines -Label 'Phase Scope')
    if ($phaseScope -ne 'phase-1-first-slice') {
        return @()
    }

    return @(Get-MarkdownSectionTableAnyLevel -Lines $PlanLines -Heading 'Required Quality Gates')
}

function Get-QualityEvidenceRowMap {
    param([string[]]$EvidenceLines)

    $rowsByGate = @{}
    foreach ($row in @(Get-MarkdownSectionTable -Lines $EvidenceLines -Heading 'Gate Matrix')) {
        $gateId = Normalize-MarkdownCell ([string]$row.Gate)
        if ([string]::IsNullOrWhiteSpace($gateId)) {
            continue
        }

        $rowsByGate[$gateId] = [pscustomobject]@{
            Gate           = $gateId
            Requirement    = Normalize-MarkdownCell ([string]$row.Requirement)
            EvidenceSource = Normalize-MarkdownCell ([string]$row.'Evidence Source')
            Status         = Normalize-MarkdownCell ([string]$row.Status).ToLowerInvariant()
            Exception      = Normalize-MarkdownCell ([string]$row.Exception)
        }
    }

    return $rowsByGate
}

function Get-MechanicalFindingsByGate {
    param(
        [string]$MechanicalFindingsPath,
        [System.Collections.Generic.List[string]]$Errors
    )

    $findingsByGate = @{}
    if (-not (Test-Path -LiteralPath $MechanicalFindingsPath -PathType Leaf)) {
        return $findingsByGate
    }

    try {
        $payload = Get-Content -LiteralPath $MechanicalFindingsPath -Encoding UTF8 -Raw | ConvertFrom-Json -Depth 20
    }
    catch {
        $Errors.Add(("mechanical-findings.json is not valid JSON: {0}" -f $_.Exception.Message))
        return $findingsByGate
    }

    if ($null -eq $payload -or $null -eq $payload.findings) {
        return $findingsByGate
    }

    foreach ($finding in @($payload.findings)) {
        $gateId = Normalize-MarkdownCell ([string]$finding.gateId)
        if ([string]::IsNullOrWhiteSpace($gateId)) {
            continue
        }

        if (-not $findingsByGate.ContainsKey($gateId)) {
            $findingsByGate[$gateId] = New-Object System.Collections.Generic.List[object]
        }

        $null = $findingsByGate[$gateId].Add($finding)
    }

    return $findingsByGate
}

function Test-Phase1QualityEvidence {
    param(
        [string]$IterationDirectory,
        [string[]]$PlanLines,
        [System.Collections.Generic.List[string]]$Errors
    )

    $requiredGateRows = @(Get-Phase1RequiredQualityGateRows -PlanLines $PlanLines)
    if ($requiredGateRows.Count -eq 0) {
        return
    }

    $qualityDirectory = Join-Path $IterationDirectory 'quality'
    $qualityEvidencePath = Join-Path $qualityDirectory 'quality-evidence.md'
    $mechanicalFindingsPath = Join-Path $qualityDirectory 'mechanical-findings.json'

    if (-not (Test-Path -LiteralPath $qualityEvidencePath -PathType Leaf)) {
        $Errors.Add('quality-evidence.md is required for Phase 1 required quality gates but is missing')
        return
    }

    $evidenceLines = Get-MarkdownContent -Path $qualityEvidencePath
    $evidenceRowsByGate = Get-QualityEvidenceRowMap -EvidenceLines $evidenceLines
    if ($evidenceRowsByGate.Count -eq 0) {
        $Errors.Add('quality-evidence.md is missing the Gate Matrix table required for Phase 1 quality evidence')
        return
    }

    foreach ($label in @('Profile Ref', 'Findings Ref', 'Reviewed By', 'Reviewed At')) {
        if (Test-IsNullish (Get-MarkdownMetadataValue -Lines $evidenceLines -Label $label)) {
            $Errors.Add(("quality-evidence.md is missing required metadata: {0}" -f $label))
        }
    }

    $mechanicalGateRequired = @($requiredGateRows | Where-Object {
            (Normalize-MarkdownCell ([string]$_.Category)).ToLowerInvariant() -eq 'mechanical'
        }).Count -gt 0
    if ($mechanicalGateRequired -and -not (Test-Path -LiteralPath $mechanicalFindingsPath -PathType Leaf)) {
        $Errors.Add('mechanical-findings.json is required for declared Phase 1 mechanical gates but is missing')
    }

    $mechanicalFindingsByGate = Get-MechanicalFindingsByGate -MechanicalFindingsPath $mechanicalFindingsPath -Errors $Errors

    foreach ($requiredGate in $requiredGateRows) {
        $gateId = Normalize-MarkdownCell ([string]$requiredGate.'Required Quality Gate')
        if ([string]::IsNullOrWhiteSpace($gateId)) {
            continue
        }

        $category = Normalize-MarkdownCell ([string]$requiredGate.Category).ToLowerInvariant()
        if (-not $evidenceRowsByGate.ContainsKey($gateId)) {
            $Errors.Add(("quality-evidence.md is missing evidence for required gate '{0}'" -f $gateId))
            continue
        }

        $evidenceRow = $evidenceRowsByGate[$gateId]
        if ([string]::IsNullOrWhiteSpace($evidenceRow.EvidenceSource)) {
            $Errors.Add(("quality-evidence.md gate '{0}' is missing an Evidence Source entry" -f $gateId))
        }

        if ([string]::IsNullOrWhiteSpace($evidenceRow.Status)) {
            $Errors.Add(("quality-evidence.md gate '{0}' is missing a Status entry" -f $gateId))
        }
        elseif ($evidenceRow.Status -notin $allowedQualityGateStatuses) {
            $Errors.Add(("quality-evidence.md gate '{0}' uses invalid status '{1}'" -f $gateId, $evidenceRow.Status))
        }
        elseif ($evidenceRow.Status -eq 'planned') {
            $Errors.Add(("quality-evidence.md gate '{0}' is still marked planned, so required Phase 1 evidence is incomplete" -f $gateId))
        }

        if ($evidenceRow.Status -eq 'excepted' -and (Test-IsNullish $evidenceRow.Exception)) {
            $Errors.Add(("quality-evidence.md gate '{0}' is excepted but does not cite an approved exception reference" -f $gateId))
        }

        if ($category -ne 'mechanical') {
            continue
        }

        $gateFindings = if ($mechanicalFindingsByGate.ContainsKey($gateId)) {
            @($mechanicalFindingsByGate[$gateId])
        }
        else {
            @()
        }

        $demotedFindings = @($gateFindings | Where-Object { $_.demoted -eq $true })
        if ($demotedFindings.Count -eq 0) {
            continue
        }

        $demotionRefs = New-Object System.Collections.Generic.List[string]
        foreach ($finding in $demotedFindings) {
            $dispositionRef = Normalize-MarkdownCell ([string]$finding.dispositionRef)
            if ([string]::IsNullOrWhiteSpace($dispositionRef)) {
                $Errors.Add(("mechanical finding gate '{0}' includes a demoted rule without dispositionRef visibility" -f $gateId))
                continue
            }

            if ($demotionRefs -notcontains $dispositionRef) {
                $null = $demotionRefs.Add($dispositionRef)
            }
        }

        if ($gateFindings.Count -eq $demotedFindings.Count -and $demotionRefs.Count -gt 0) {
            if ($evidenceRow.Status -ne 'excepted') {
                $Errors.Add(("quality-evidence.md gate '{0}' must remain visible as excepted when all mechanical findings are demoted" -f $gateId))
            }

            foreach ($demotionRef in $demotionRefs) {
                if ($evidenceRow.Exception -notlike ("*{0}*" -f $demotionRef)) {
                    $Errors.Add(("quality-evidence.md gate '{0}' must cite demotion reference '{1}' in the Exception column" -f $gateId, $demotionRef))
                }
            }
        }
    }
}

function Test-IsManifestPath {
    param([string]$Path)

    # A manifest's name at the root or after either separator: git gives every path with '/', so a nested manifest
    # matched only after a backslash was never one (feature 207 round 5 sweep, E2).
    return $Path -match '(?:^|[\\/])(package\.json|package-lock\.json|pnpm-lock\.yaml|yarn\.lock|requirements(?:-dev)?\.txt|pyproject\.toml|Cargo\.toml|Cargo\.lock|go\.mod|go\.sum|pom\.xml|packages\.lock\.json|global\.json|.*\.csproj)$'
}

function Test-IsReviewerSourcePath {
    param([string]$Path)

    $extension = [System.IO.Path]::GetExtension([string]$Path).ToLowerInvariant()
    return $extension -in @('.ps1', '.psm1', '.js', '.jsx', '.ts', '.tsx', '.py', '.go', '.cs', '.java', '.rb', '.php', '.rs', '.kt', '.swift', '.c', '.cc', '.cpp', '.h', '.hpp')
}

function Get-MarkdownSectionLines {
    param(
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

    $sectionLines = New-Object System.Collections.Generic.List[string]
    for ($index = $startIndex + 1; $index -lt $Lines.Count; $index++) {
        $currentLine = $Lines[$index]
        if ($currentLine -match '^##\s+') {
            break
        }

        $null = $sectionLines.Add($currentLine)
    }

    return $sectionLines.ToArray()
}

function Get-TeamRoleMap {
    param([string]$ResolvedProjectPath)

    $teamPath = Join-Path -Path $ResolvedProjectPath -ChildPath '.squad\team.md'
    if (-not (Test-Path -Path $teamPath -PathType Leaf)) {
        return @{}
    }

    $teamLines = Get-MarkdownContent -Path $teamPath
    $teamRoles = @{}

    # Read from Members section (standard Squad format)
    $members = @(Get-MarkdownSectionTable -Lines $teamLines -Heading 'Members')
    foreach ($member in $members) {
        if ((Test-IsNullish $member.Name) -or (Test-IsNullish $member.Role)) {
            continue
        }
        $teamRoles[$member.Name.Trim()] = $member.Role.Trim()
    }

    # Read from Specrew Baseline Roles section (Specrew-managed baseline format)
    $baselineRoles = @(Get-MarkdownSectionTable -Lines $teamLines -Heading 'Specrew Baseline Roles')
    foreach ($role in $baselineRoles) {
        if ((Test-IsNullish $role.Role)) {
            continue
        }
        # For baseline roles, use the role name as both key and value
        $roleName = $role.Role.Trim()
        $teamRoles[$roleName] = $roleName
    }

    return $teamRoles
}

function Test-BaselineTeamMembers {
    param(
        [hashtable]$TeamRoles,
        [System.Collections.Generic.List[string]]$Errors
    )

    $requiredBaselineRoles = @('Spec Steward', 'Planner', 'Implementer', 'Reviewer', 'Retro Facilitator')
    $missingRoles = New-Object System.Collections.Generic.List[string]

    foreach ($requiredRole in $requiredBaselineRoles) {
        $roleFound = $false
        foreach ($memberName in $TeamRoles.Keys) {
            $actualRole = $TeamRoles[$memberName]
            if ($actualRole -eq $requiredRole) {
                $roleFound = $true
                break
            }
        }

        if (-not $roleFound) {
            $null = $missingRoles.Add($requiredRole)
        }
    }

    if ($missingRoles.Count -gt 0) {
        $Errors.Add("Squad team is missing required baseline role(s): $($missingRoles -join ', ')")
    }
}

function Get-RoleToken {
    param([AllowNull()][string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return @()
    }

    $normalized = ($Value.ToLowerInvariant() -replace '[^a-z0-9]+', ' ').Trim()
    if ([string]::IsNullOrWhiteSpace($normalized)) {
        return @()
    }

    return @(
        ($normalized -split '\s+') |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    )
}

function Test-RoleLabelMatchesCanonical {
    param(
        [string]$ObservedRole,
        [string]$CanonicalRole
    )

    $canonicalTokens = @(Get-RoleToken -Value $CanonicalRole)
    $observedTokens = @(Get-RoleToken -Value $ObservedRole)
    if ($canonicalTokens.Count -eq 0 -or $observedTokens.Count -eq 0) {
        return $false
    }

    foreach ($token in $canonicalTokens) {
        if ($observedTokens -notcontains $token) {
            return $false
        }
    }

    return $true
}

function Get-LifecycleStatusLine {
    param([string[]]$Lines)

    $labelPattern = '^\s*(?:[-*]\s*)?\*\*(?:Status|Current Status|Next Phase|Terminal State)\*\*:'
    return @($Lines | Where-Object { $_ -match $labelPattern })
}

function Test-LifecycleNarrative {
    param(
        [hashtable]$ArtifactContents,
        [bool]$HasReviewArtifact,
        [bool]$HasRetroArtifact,
        [bool]$HasCompleteEvidence,
        [System.Collections.Generic.List[string]]$Errors
    )

    $pendingPattern = '\b(?:await(?:ing)?|pending|blocked|remaining|ready\s+for|not(?:\s+yet)?\s+started|next|to\s+be\s+completed|to\s+begin)\b'
    $pendingSignOffPattern = '\b(?:await(?:ing)?|pending|ready\s+for)\b.*\bsign[\s-]?off\b'
    $reviewSatisfiedPattern = '\b(?:accepted|pass(?:ed)?|complete|closed|done|recorded)\b'
    $retroSatisfiedPattern = '\b(?:complete|closed|done|recorded)\b'

    foreach ($artifactName in $ArtifactContents.Keys) {
        $lines = @(Get-LifecycleStatusLine -Lines $ArtifactContents[$artifactName])
        foreach ($line in $lines) {
            $lowerLine = $line.ToLowerInvariant()
            $isNextPhaseLine = $lowerLine -match '^\s*(?:[-*]\s*)?\*\*next phase\*\*:'

            if ($HasReviewArtifact -and (
                    ($isNextPhaseLine -and $lowerLine -match '\breview(?:ing)?\b') -or
                    (($lowerLine -match '\breview(?:ing)?\b') -and ($lowerLine -match $pendingPattern) -and ($lowerLine -notmatch $reviewSatisfiedPattern))
                )) {
                $Errors.Add("$artifactName still describes review as pending even though review.md exists")
            }

            if ($HasRetroArtifact -and (
                    ($isNextPhaseLine -and $lowerLine -match '\b(?:retro|retrospective)\b') -or
                    (($lowerLine -match '\b(?:retro|retrospective)\b') -and ($lowerLine -match $pendingPattern) -and ($lowerLine -notmatch $retroSatisfiedPattern))
                )) {
                $Errors.Add("$artifactName still describes retrospective as pending even though retro.md exists")
            }

            if ($HasCompleteEvidence -and (
                    ($isNextPhaseLine -and $lowerLine -match '\b(?:complete|completion|closeout|closure)\b') -or
                    (($lowerLine -match '\b(?:complete|completion|closeout|closure)\b') -and ($lowerLine -match $pendingPattern))
                )) {
                $Errors.Add("$artifactName still describes completion as pending even though the iteration is complete")
            }

            if ($HasCompleteEvidence -and ($lowerLine -match $pendingSignOffPattern)) {
                $Errors.Add("$artifactName still describes sign-off as pending even though the iteration is complete")
            }
        }
    }
}

function Test-GovernanceGateConsistency {
    param(
        [string[]]$PlanLines,
        [bool]$HasCompletionEvidence,
        [System.Collections.Generic.List[string]]$Errors
    )

    if (-not $HasCompletionEvidence) {
        return
    }

    $governanceRows = @(Get-MarkdownSectionTable -Lines $PlanLines -Heading 'Governance Consistency Check')
    foreach ($row in $governanceRows) {
        $verdict = if ($null -ne $row.PSObject.Properties['Verdict']) { [string]$row.Verdict } else { $null }
        if (Test-IsNullish $verdict) {
            continue
        }

        $normalizedVerdict = $verdict.ToLowerInvariant()
        if ($normalizedVerdict -match '\b(?:pending|tbd|todo|open|blocked|fail(?:ed)?|needs[- ]rework|partial|incomplete|not(?:\s+yet)?\s+started)\b') {
            $gateName = if (Test-IsNullish $row.Gate) { '(unnamed gate)' } else { $row.Gate.Trim() }
            $Errors.Add("plan.md governance gate '$gateName' still reports non-terminal verdict '$verdict' despite later completion evidence")
        }
    }
}

function Test-PlanMetadataEvidenceDrift {
    param(
        [hashtable]$ArtifactContents,
        [string]$PlanStatus,
        [AllowNull()][string]$PlanCompleted,
        [System.Collections.Generic.List[string]]$Errors
    )

    $actualCompletedDate = [regex]::Match([string]$PlanCompleted, '\b\d{4}-\d{2}-\d{2}\b').Value

    foreach ($artifactName in $ArtifactContents.Keys) {
        foreach ($line in $ArtifactContents[$artifactName]) {
            if ($line -notmatch '\bplan\.md\b') {
                continue
            }

            $lowerLine = $line.ToLowerInvariant()

            $statusMatch = [regex]::Match($line, '\*\*Status\*\*:\s*([^|`.;]+)')
            if ($statusMatch.Success) {
                $claimedStatus = Get-NormalizedKeyword $statusMatch.Groups[1].Value
                if ($claimedStatus -and $claimedStatus -ne $PlanStatus) {
                    $Errors.Add("$artifactName contains stale plan.md status evidence ('$claimedStatus') that contradicts current plan.md status '$PlanStatus'")
                }
            }

            $completedMatch = [regex]::Match($line, '\*\*Completed\*\*:\s*([^|`]+)')
            if ($completedMatch.Success) {
                $claimedCompletedDate = [regex]::Match($completedMatch.Groups[1].Value, '\b\d{4}-\d{2}-\d{2}\b').Value
                if ((Test-IsNullish $PlanCompleted) -and $claimedCompletedDate) {
                    $Errors.Add("$artifactName contains stale plan.md completion evidence ('$claimedCompletedDate') even though plan.md Completed is blank")
                }
                elseif (-not (Test-IsNullish $PlanCompleted) -and $actualCompletedDate -and $claimedCompletedDate -and $claimedCompletedDate -ne $actualCompletedDate) {
                    $Errors.Add("$artifactName contains stale plan.md completion evidence ('$claimedCompletedDate') that contradicts current plan.md Completed '$actualCompletedDate'")
                }
            }

            if ((Test-IsNullish $PlanCompleted) -and
                $lowerLine -match '\bplan\.md\b' -and
                $lowerLine -match '\bcompleted date\b' -and
                $lowerLine -match '\b(?:present|recorded|set|filled|available)\b' -and
                $lowerLine -notmatch '\bblank\b' -and
                $lowerLine -notmatch '\b(?:after|pending|await(?:ing)?)\b.{0,24}\bsign[\s-]?off\b') {
                $Errors.Add("$artifactName still claims plan.md has a recorded Completed date even though plan.md Completed is blank")
            }
        }
    }
}

function Test-SignOffRoleNaming {
    param(
        [hashtable]$ArtifactContents,
        [hashtable]$TeamRoles,
        [System.Collections.Generic.List[string]]$Errors
    )

    if ($TeamRoles.Count -eq 0) {
        return
    }

    foreach ($artifactName in $ArtifactContents.Keys) {
        foreach ($line in $ArtifactContents[$artifactName]) {
            foreach ($memberName in $TeamRoles.Keys) {
                $roleMatch = [regex]::Match($line, [regex]::Escape($memberName) + '\s*\(([^)]+)\)(.*)')
                if (-not $roleMatch.Success) {
                    continue
                }

                $observedRole = $roleMatch.Groups[1].Value.Trim()
                $roleTail = $roleMatch.Groups[2].Value
                if ($roleTail -notmatch '\b(?:sign[\s-]?off|approval|approve(?:d|s)?|verdict)\b' -and $roleTail -notmatch '^\s*:') {
                    continue
                }

                $canonicalRole = [string]$TeamRoles[$memberName]
                if (-not (Test-RoleLabelMatchesCanonical -ObservedRole $observedRole -CanonicalRole $canonicalRole)) {
                    $Errors.Add("$artifactName uses outdated sign-off role naming for $memberName ('$observedRole' vs team role '$canonicalRole')")
                }
            }
        }
    }
}

function Test-StateArtifact {
    param(
        [string]$IterationDirectory,
        [string]$ProjectRoot,
        [System.Collections.Generic.List[string]]$Errors
    )

    $statePath = Join-Path -Path $IterationDirectory -ChildPath 'state.md'
    if (-not (Test-Path -Path $statePath -PathType Leaf)) {
        Add-RepoStructuredValidationFailure -Errors $Errors -ProjectRoot $ProjectRoot -TargetPath $statePath -LineNumber $null -Category 'missing-artifact' -Message 'Missing required artifact: state.md' -RemediationHint 'Add state.md to the iteration directory before continuing the lifecycle.'
        return
    }

    try {
        $stateLines = @(Get-MarkdownContent -Path $statePath)
    }
    catch {
        Add-RepoStructuredValidationFailure -Errors $Errors -ProjectRoot $ProjectRoot -TargetPath $statePath -LineNumber $null -Category 'parse-failure' -Message ("Unable to read state.md: {0}" -f $_.Exception.Message) -RemediationHint 'Repair the state.md file encoding or contents and rerun validate-governance.ps1.'
        return
    }

    if (Test-IterationRequiresCanonicalStateSchema -IterationDirectory $IterationDirectory) {
        foreach ($field in @(Get-CanonicalIterationStateFields -ProjectRoot $ProjectRoot)) {
            $label = [string]$field.FieldName
            $canonicalLineNumber = Find-CanonicalMetadataLabelLineNumber -Lines $stateLines -Label $label
            if ($null -ne $canonicalLineNumber) {
                continue
            }

            $nonCanonicalLineNumber = Find-NonCanonicalMetadataLabelLineNumber -Lines $stateLines -Label $label
            if ($null -ne $nonCanonicalLineNumber) {
                Add-RepoStructuredValidationFailure -Errors $Errors -ProjectRoot $ProjectRoot -TargetPath $statePath -LineNumber $nonCanonicalLineNumber -Category 'canonical-schema' -Message ("state.md uses a non-canonical label for '{0}'" -f $label) -RemediationHint ("Replace it with the canonical metadata line '**{0}**:' on its own line." -f $label)
                continue
            }

            $caseVariantLineNumber = Find-LineNumberByPattern -Lines $stateLines -Pattern ('^\*\*' + [regex]::Escape($label) + '\*\*:\s*(.*?)\s*$')
            if ($null -ne $caseVariantLineNumber) {
                Add-RepoStructuredValidationFailure -Errors $Errors -ProjectRoot $ProjectRoot -TargetPath $statePath -LineNumber $caseVariantLineNumber -Category 'canonical-schema' -Message ("state.md uses a non-canonical label for '{0}'" -f $label) -RemediationHint ("Replace it with the canonical metadata line '**{0}**:' on its own line." -f $label)
                continue
            }

            # Feature 207 DRIFT-013 (FR-072): a line no Specrew writer writes is not demanded. The iteration scaffold
            # writes state.md without these two; the boundary step leaves an absent phase line alone; the task writer
            # writes Iteration Status at the first task mark and no phase. Demanding them failed every executing
            # iteration of a feature numbered 13 or higher from its before-implement approval on. Present under a
            # wrong label, each is still reported by the two checks above.
            if ($label -in @('Current Phase', 'Iteration Status')) {
                continue
            }

            Add-RepoStructuredValidationFailure -Errors $Errors -ProjectRoot $ProjectRoot -TargetPath $statePath -LineNumber $null -Category 'canonical-schema' -Message ("state.md is missing canonical field '{0}'" -f $label) -RemediationHint ("Add the canonical metadata line '**{0}**:' to state.md." -f $label)
        }

        return
    }

    foreach ($label in @('Last Completed Task', 'Tasks Remaining', 'In Progress', 'Baseline Ref', 'Updated')) {
        $value = Get-MarkdownMetadataValue -Lines $stateLines -Label $label
        if ($null -eq $value) {
            Add-RepoStructuredValidationFailure -Errors $Errors -ProjectRoot $ProjectRoot -TargetPath $statePath -LineNumber $null -Category 'missing-artifact' -Message ("state.md is missing required metadata: {0}" -f $label) -RemediationHint ("Add the '{0}' metadata line to state.md." -f $label)
        }
    }
}

function Test-ReaderTolerance {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [AllowEmptyCollection()]
        [Parameter(Mandatory = $true)]
        [System.Collections.Generic.List[string]]$Errors
    )

    # TODO (future feature): widen to heuristic detection — flag any function whose body contains a .specrew\ / .specify\ / .squad\ literal AND a ConvertFrom-Json call without -AsHashtable. Current allowlist is correct-but-narrow; new readers added outside this list will not be caught.
    $targets = @(
        @{
            Path      = Join-Path $ProjectRoot 'scripts\specrew-start.ps1'
            Functions = @('Get-SpecrewStartContextSessionState', 'Resolve-FeatureDirectory')
        },
        @{
            Path      = Join-Path $ProjectRoot 'scripts\internal\worktree-awareness.ps1'
            Functions = @('Get-WorktreeFeatureRef')
        },
        @{
            Path      = Join-Path $ProjectRoot 'scripts\internal\coordinator-resume.ps1'
            Functions = @('Get-ValidatorWarningSummary')
        },
        @{
            Path      = Join-Path $ProjectRoot 'scripts\internal\version-check.ps1'
            Functions = @('Get-SpecrewVersionCheckCacheState')
        },
        @{
            Path      = Join-Path $ProjectRoot 'scripts\internal\sync-boundary-state.ps1'
            Functions = @('Update-SpecrewStartContext', 'Clear-SpecrewActiveFeature', 'Invoke-SpecrewBoundaryStateSync')
        },
        @{
            Path      = Join-Path $ProjectRoot 'extensions\specrew-speckit\scripts\scaffold-feature-closeout-dashboard.ps1'
            Functions = @('Get-ResolvedFeatureDirectory')
        },
        @{
            Path      = Join-Path $ProjectRoot '.specify\extensions\specrew-speckit\scripts\scaffold-feature-closeout-dashboard.ps1'
            Functions = @('Get-ResolvedFeatureDirectory')
        }
    )

    foreach ($target in $targets) {
        $scriptPath = $target.Path
        if (-not (Test-Path -LiteralPath $scriptPath -PathType Leaf)) {
            continue
        }

        $tokens = $null
        $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$tokens, [ref]$parseErrors)
        if ($parseErrors.Count -gt 0) {
            Add-RepoStructuredValidationFailure -Errors $Errors -ProjectRoot $ProjectRoot -TargetPath $scriptPath -LineNumber $parseErrors[0].Extent.StartLineNumber -Category 'reader-tolerance' -Message 'Could not parse script for reader-tolerance validation.' -RemediationHint 'Repair the PowerShell syntax errors before rerunning validate-governance.ps1.'
            continue
        }

        foreach ($functionName in @($target.Functions)) {
            $functionAst = @(
                $ast.FindAll({
                        param($node)
                        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $functionName
                    }, $true)
            ) | Select-Object -First 1

            if ($null -eq $functionAst) {
                continue
            }

            $convertCommands = @(
                $functionAst.FindAll({
                        param($node)
                        if ($node -isnot [System.Management.Automation.Language.CommandAst]) {
                            return $false
                        }

                        if ($node.CommandElements.Count -eq 0) {
                            return $false
                        }

                        $commandName = $node.CommandElements[0].Extent.Text.Trim()
                        return $commandName -eq 'ConvertFrom-Json'
                    }, $true)
            )

            foreach ($commandAst in $convertCommands) {
                if ($commandAst.Extent.Text -match '(?i)-AsHashtable\b') {
                    continue
                }

                Add-RepoStructuredValidationFailure -Errors $Errors -ProjectRoot $ProjectRoot -TargetPath $scriptPath -LineNumber $commandAst.Extent.StartLineNumber -Category 'reader-tolerance' -Message ("Function {0} reads Specrew state with ConvertFrom-Json but without -AsHashtable." -f $functionName) -RemediationHint 'Add -AsHashtable and use hashtable indexers so missing fields do not crash under Set-StrictMode -Version Latest.'
            }
        }
    }
}

function Test-ReviewArtifact {
    param(
        [string]$ReviewPath,
        [string]$ProjectRoot,
        [string]$IterationDirectory,
        [string]$IterationStatus,
        [object[]]$PlanTasks,
        [System.Collections.Generic.List[string]]$Errors,
        [switch]$RequireAcceptedVerdict,
        # Feature 207 E172: each task's status as tasks-progress.yml records it (the caller's $ledgerStatuses).
        [hashtable]$LedgerStatuses = @{}
    )

    if (-not (Test-Path -Path $ReviewPath -PathType Leaf)) {
        $Errors.Add('Missing required artifact: review.md')
        return
    }

    $reviewLines = Get-MarkdownContent -Path $ReviewPath
    $overallVerdict = Get-NormalizedKeyword (Get-MarkdownMetadataValue -Lines $reviewLines -Label 'Overall Verdict')
    if ($overallVerdict -notin @('accepted', 'needs-rework', 'blocked')) {
        $Errors.Add('review.md must record a valid overall verdict (accepted | needs-rework | blocked)')
    }
    elseif ($RequireAcceptedVerdict -and $overallVerdict -ne 'accepted') {
        # FR-010: name the iteration's actual status (retro or complete), not always "Complete".
        $statusName = ([string]$IterationStatus).Trim()
        $statusLabel = if ([string]::IsNullOrWhiteSpace($statusName)) { 'Closed' } else { $statusName.Substring(0, 1).ToUpperInvariant() + $statusName.Substring(1) }
        $Errors.Add("$statusLabel iterations require review.md overall verdict 'accepted' (found '$overallVerdict')")
    }

    # A REVIEW VERDICT IS CROSS-CHECKED AGAINST ITS ACTIVE CAMPAIGN, NOT ONLY AGAINST ITSELF.
    #
    # Dogfood measured an accepted artifact after three preflight failures and zero reviewer spends.
    # The first repair recursively counted every result.json under the entire store. That let a valid
    # result from another feature make this feature look reviewed. Use the lifecycle-owned feature and
    # iteration identities instead; once a campaign authority store exists, an absent, unreadable, or
    # unusable active campaign cannot support "accepted". Projects with no campaign store at all remain
    # grandfathered here; the pending review-signoff boundary independently fails closed for new work.
    if ($overallVerdict -eq 'accepted' -and -not (Test-IsNullish $ProjectRoot)) {
        $campaignStoreRoot = Join-Path $ProjectRoot '.specrew/review/authority'
        if (Test-Path -LiteralPath $campaignStoreRoot -PathType Container) {
            $iterationsDirectory = Split-Path -Parent $IterationDirectory
            $featureDirectory = Split-Path -Parent $iterationsDirectory
            $featureRef = Split-Path -Leaf $featureDirectory
            $iterationNumber = Split-Path -Leaf $IterationDirectory
            $campaignEvidence = Get-SpecrewReviewCampaignEvidenceState -ProjectRoot $ProjectRoot `
                -FeatureRef $featureRef -IterationNumber $iterationNumber
            if (-not [bool]$campaignEvidence.Satisfied) {
                $Errors.Add(("review.md says the review was accepted, but {0}. If the reviewer could not run, that is a blocker to resolve - not a review to record. If these verdicts were written by hand, say so in review.md rather than presenting them as review outcomes." -f [string]$campaignEvidence.Message))
            }
        }
    }

    $taskVerdicts = @(Get-MarkdownSectionTable -Lines $reviewLines -Heading 'Task Verdicts')
    if ($taskVerdicts.Count -eq 0) {
        $Errors.Add('review.md must contain a populated Task Verdicts table')
        return
    }

    if (-not (Test-HeadingPresent -Lines $reviewLines -Heading 'Gap Ledger')) {
        $Errors.Add('review.md must contain a Gap Ledger section for no-gap closure tracking')
    }

    if (Test-ReviewContainsScaffoldReminder -ReviewLines $reviewLines) {
        $Errors.Add('review.md still contains scaffold reminder text and is not yet a completed review artifact')
    }

    $reviewedTaskIds = @{}
    $nonPassingVerdictTaskIds = New-Object System.Collections.Generic.List[string]
    foreach ($row in $taskVerdicts) {
        $taskId = $row.Task
        if (Test-IsNullish $taskId) {
            $Errors.Add('review.md contains a verdict row without a task identifier')
            continue
        }

        $reviewedTaskIds[$taskId] = $true
        $normalizedVerdict = Get-NormalizedReviewTaskVerdict -Value ([string]$row.Verdict)
        if ($null -eq $normalizedVerdict) {
            $Errors.Add("review.md is missing a verdict for task '$taskId'")
        }
        elseif ($normalizedVerdict -notin $allowedReviewTaskVerdicts) {
            $Errors.Add("review.md contains invalid verdict '$($row.Verdict)' for task '$taskId' (expected pass | needs-work | blocked | deferred)")
        }
        elseif ($normalizedVerdict -eq 'deferred') {
            # Feature 206 T033, E172; Feature 207 E197: one rule, shared with the retro scaffold's gate (shared-governance.ps1).
            foreach ($problem in @(Get-SpecrewDeferredReviewRowProblems -Row $row -TaskId ([string]$taskId) -PlanTasks $PlanTasks -LedgerStatuses $LedgerStatuses -ProjectRoot $ProjectRoot)) {
                $Errors.Add($problem)
            }
        }
        elseif ($normalizedVerdict -ne 'pass') {
            $null = $nonPassingVerdictTaskIds.Add([string]$taskId)
        }

        $notes = if ($null -ne $row.PSObject.Properties['Notes']) { [string]$row.Notes } else { $null }
        if (Test-IsPlaceholderReviewNote -Value $notes) {
            $Errors.Add("review.md still contains scaffold placeholder notes for task '$taskId'")
        }
    }

    foreach ($task in $PlanTasks) {
        if (-not $reviewedTaskIds.ContainsKey($task.Task)) {
            $Errors.Add("review.md is missing a verdict row for plan task '$($task.Task)'")
        }
    }

    if ($overallVerdict -eq 'accepted' -and $nonPassingVerdictTaskIds.Count -gt 0) {
        $Errors.Add(("review.md cannot record overall verdict 'accepted' while tasks remain non-passing: {0}" -f ($nonPassingVerdictTaskIds -join ', ')))
    }

    Test-NoGapClosurePolicy -ReviewLines $reviewLines -ProjectRoot $ProjectRoot -IterationDirectory $IterationDirectory -OverallVerdict $overallVerdict -IterationStatus $IterationStatus -Errors $Errors
    Test-ReviewCitedRunEvidence -ReviewLines $reviewLines -ProjectRoot $ProjectRoot -Errors $Errors
    Test-ReviewRecordAuthorship -ProjectRoot $ProjectRoot -IterationDirectory $IterationDirectory -OverallVerdict $overallVerdict -Errors $Errors
    Test-ScaffoldPendingSiblings -IterationDirectory $IterationDirectory -Errors $Errors
    Test-DeployedExtensionIntegrity -ProjectRoot $ProjectRoot -Errors $Errors
    Test-ReviewDerivedIndependenceBlock -ReviewLines $reviewLines -ProjectRoot $ProjectRoot -IterationDirectory $IterationDirectory -Errors $Errors

    # Pillar 5 (FR-022): production evidence cited in review.md must exist in the cited Tree Under Review.
    Test-ReviewEvidenceTreeIntegrity -ReviewLines $reviewLines -ProjectRoot $ProjectRoot -IterationDirectory $IterationDirectory -OverallVerdict $overallVerdict -IterationStatus $IterationStatus -Errors $Errors
}

function Test-RetroArtifact {
    param(
        [string]$RetroPath,
        [System.Collections.Generic.List[string]]$Errors
    )

    if (-not (Test-Path -Path $RetroPath -PathType Leaf)) {
        $Errors.Add('Missing required artifact: retro.md')
        return
    }

    $retroLines = Get-MarkdownContent -Path $RetroPath
    foreach ($heading in @('Estimation Accuracy', 'Drift Summary', 'Improvement Actions')) {
        if (-not (Test-HeadingPresent -Lines $retroLines -Heading $heading)) {
            $Errors.Add("retro.md is missing required section: $heading")
        }
    }

    $hasProcessNotes = (Test-HeadingPresent -Lines $retroLines -Heading 'Process Notes') -or (
        (Test-HeadingPresent -Lines $retroLines -Heading 'What Went Well') -and
        (Test-HeadingPresent -Lines $retroLines -Heading "What Didn't Go Well")
    )

    if (-not $hasProcessNotes) {
        $Errors.Add("retro.md must capture process notes via 'Process Notes' or both 'What Went Well' and 'What Didn't Go Well'")
    }
}

function Get-IterationCanonicalArtifactRelativePaths {
    param(
        [string]$IterationDirectory,
        [string]$ProjectRoot
    )

    # Only the platform's separator becomes '/': off Windows a backslash is part of a folder's name (feature 207 round
    # 5 sweep).
    $iterationRelativePath = ([System.IO.Path]::GetRelativePath($ProjectRoot, $IterationDirectory)).Replace([System.IO.Path]::DirectorySeparatorChar, '/')
    return @(
        "$iterationRelativePath/plan.md",
        "$iterationRelativePath/state.md",
        "$iterationRelativePath/drift-log.md",
        "$iterationRelativePath/review.md",
        "$iterationRelativePath/retro.md",
        "$iterationRelativePath/reviewer-index.md",
        "$iterationRelativePath/review-diagrams.md",
        "$iterationRelativePath/code-map.md",
        "$iterationRelativePath/coverage-evidence.md",
        "$iterationRelativePath/dependency-report.md",
        "$iterationRelativePath/quality/hardening-gate.md",
        "$iterationRelativePath/quality/trap-reapplication.md"
    )
}

function Get-IterationDirtyCanonicalArtifacts {
    param(
        [string]$IterationDirectory,
        [string]$ProjectRoot
    )

    $gitCommand = Get-Command -Name 'git' -ErrorAction SilentlyContinue
    if ($null -eq $gitCommand) {
        return @()
    }

    # Only the platform's separator becomes '/', so the pathspec names the iteration's own folder (feature 207 round 5
    # sweep): off Windows a feature folder 'f\g' became 'specs/f/g' and its dirty records went unseen.
    $iterationRelativePath = ([System.IO.Path]::GetRelativePath($ProjectRoot, $IterationDirectory)).Replace([System.IO.Path]::DirectorySeparatorChar, '/')
    # Compared by the checkout's own case rule (review round 7 sweep, C3). Lowercasing both sides read an edited
    # 'State.md' beside a clean 'state.md' as the state record on a case-sensitive checkout. Where git says
    # core.ignorecase=true (git sets it at init or clone on a case-insensitive volume), the index can hold a record under
    # another spelling, and on that volume 'State.md' is the state record, so case is still ignored there.
    $ignoreCaseRead = Invoke-SpecrewGitValue -ProjectRoot $ProjectRoot -Arguments @('config', '--bool', '--get', 'core.ignorecase')
    $canonicalComparer = if ($ignoreCaseRead.Ok -and [string]$ignoreCaseRead.Value -ceq 'true') { [System.StringComparer]::OrdinalIgnoreCase } else { [System.StringComparer]::Ordinal }
    $canonicalPaths = [System.Collections.Generic.HashSet[string]]::new(
        [string[]]@(Get-IterationCanonicalArtifactRelativePaths -IterationDirectory $IterationDirectory -ProjectRoot $ProjectRoot),
        $canonicalComparer)

    # Feature 207 round 2 sweep (reader 5): the shared NUL-separated reader. Plain porcelain quoted a path with a space
    # or a non-ASCII character, so a record under such a feature folder matched no canonical path and went unseen.
    # -ProjectRelative: the canonical paths are relative to the project root, which can be nested inside the repository
    # (review round 6 sweep, string-only sites).
    $status = Get-SpecrewGitStatusEntries -ProjectRoot $ProjectRoot -Pathspec @($iterationRelativePath) -ProjectRelative
    if (-not $status.Ok) {
        throw 'Unable to inspect git working tree state for the iteration directory.'
    }

    $dirtyArtifacts = New-Object System.Collections.Generic.List[object]
    foreach ($entry in @($status.Entries)) {
        # git reports forward slashes on every platform, and the canonical list uses them too: the path is taken as git
        # gave it, since a backslash in it is part of a name (feature 207 round 5 sweep).
        $normalizedPath = [string]$entry.Path
        if (-not $canonicalPaths.Contains($normalizedPath)) {
            continue
        }

        $dirtyArtifacts.Add([pscustomobject]@{
                Status = ([string]$entry.Status).Trim()
                Path   = $normalizedPath
            }) | Out-Null
    }

    return $dirtyArtifacts.ToArray()
}

function Get-SealedHardeningGapRemedy {
    param([string]$IterationDirectory)

    # Feature 207 E191 (a): an iteration closed before the closeout crossing refused an open hardening concern can carry
    # that concern under its seal. A plain edit to the sealed gate is refused as seal drift, so a concern refusal on a
    # sealed iteration names the governed way out. An unsealed iteration is never told to re-seal.
    if ([string]::IsNullOrWhiteSpace($IterationDirectory)) { return '' }
    $directory = $IterationDirectory.TrimEnd('\', '/')
    if (-not (Test-SpecrewIterationSealed -IterationDirectory $directory)) { return '' }
    $iteration = Split-Path -Leaf $directory
    $feature = Split-Path -Leaf (Split-Path -Parent (Split-Path -Parent $directory))
    return ("This iteration is sealed: record what is true in quality/hardening-gate.md (runtime-evidence with recorded; or planning-time-analysis with not-needed, or not-applicable), then run 'specrew reseal --feature {0} --iteration {1}', and note the reason in the drift log." -f $feature, $iteration)
}

function Test-IterationCloseoutEvidence {
    param(
        [string]$IterationDirectory,
        [string]$ProjectRoot,
        [string[]]$StateLines,
        [System.Collections.Generic.List[string]]$Errors,
        # Feature 207 iteration 002 T004: the history report of a closed iteration reads the records a closure claim
        # rests on (review, retro, the gate file and its two header lines) and stops there. It leaves out the two parts
        # that are evaluations, not records: the gate's concern rows, which cost seconds per row, and the working tree.
        # The rule itself never passes this switch.
        [switch]$RecordsOnly
    )

    if (-not (Test-IterationRequiresCanonicalStateSchema -IterationDirectory $IterationDirectory)) {
        return
    }

    $iterationStatus = Normalize-MarkdownCell (Get-MarkdownMetadataValue -Lines $StateLines -Label 'Iteration Status')
    if (-not (Test-ClosedIterationStatus -IterationStatus $iterationStatus)) {
        return
    }

    $statePath = Join-Path $IterationDirectory 'state.md'
    $iterationStatusLineNumber = Find-CanonicalMetadataLabelLineNumber -Lines $StateLines -Label 'Iteration Status'
    $reviewPath = Join-Path $IterationDirectory 'review.md'
    $retroPath = Join-Path $IterationDirectory 'retro.md'
    $gatePath = Join-Path $IterationDirectory 'quality\hardening-gate.md'

    if (-not (Test-Path -LiteralPath $reviewPath -PathType Leaf)) {
        Add-RepoStructuredValidationFailure -Errors $Errors -ProjectRoot $ProjectRoot -TargetPath $reviewPath -LineNumber $null -Category 'over-claim' -Message 'Iteration Status claims closure but review.md is missing.' -RemediationHint 'Add an accepted review.md artifact before claiming the iteration is closed.'
    }
    else {
        $reviewLines = @(Get-MarkdownContent -Path $reviewPath)
        $reviewVerdictLineNumber = Find-LineNumberByPattern -Lines $reviewLines -Pattern '^\*\*Overall Verdict\*\*:\s*(.+?)\s*$'
        $reviewVerdict = Get-NormalizedKeyword (Get-MarkdownMetadataValue -Lines $reviewLines -Label 'Overall Verdict')
        if ($reviewVerdict -ne 'accepted') {
            Add-RepoStructuredValidationFailure -Errors $Errors -ProjectRoot $ProjectRoot -TargetPath $reviewPath -LineNumber $reviewVerdictLineNumber -Category 'over-claim' -Message ("Iteration Status claims closure but review.md overall verdict is '{0}' instead of accepted." -f $reviewVerdict) -RemediationHint 'Record an accepted review.md verdict before claiming the iteration is closed.'
        }
    }

    if (-not (Test-Path -LiteralPath $retroPath -PathType Leaf)) {
        Add-RepoStructuredValidationFailure -Errors $Errors -ProjectRoot $ProjectRoot -TargetPath $retroPath -LineNumber $null -Category 'over-claim' -Message 'Iteration Status claims closure but retro.md is missing.' -RemediationHint 'Add retro.md before claiming the iteration is closed.'
    }

    if (-not (Test-Path -LiteralPath $gatePath -PathType Leaf)) {
        Add-RepoStructuredValidationFailure -Errors $Errors -ProjectRoot $ProjectRoot -TargetPath $gatePath -LineNumber $null -Category 'over-claim' -Message 'Iteration Status claims closure but quality/hardening-gate.md is missing.' -RemediationHint 'Add the hardening gate artifact with recorded post-implementation verification before claiming the iteration is closed.'
    }
    else {
        $gateLines = @(Get-MarkdownContent -Path $gatePath)
        $postImplementationVerification = Normalize-MarkdownCell (Get-MarkdownMetadataValue -Lines $gateLines -Label 'Post-Implementation Verification')
        $verifiedAt = Normalize-MarkdownCell (Get-MarkdownMetadataValue -Lines $gateLines -Label 'Verified At')
        if (Test-IsNullish $postImplementationVerification -or $postImplementationVerification.ToLowerInvariant().Contains('pending')) {
            Add-RepoStructuredValidationFailure -Errors $Errors -ProjectRoot $ProjectRoot -TargetPath $gatePath -LineNumber (Find-LineNumberByPattern -Lines $gateLines -Pattern '^\*\*Post-Implementation Verification\*\*:') -Category 'over-claim' -Message 'Iteration Status claims closure but the hardening gate still shows pending post-implementation verification.' -RemediationHint 'Record post-implementation verification in quality/hardening-gate.md before claiming the iteration is closed.'
        }

        if (Test-IsNullish $verifiedAt -or $verifiedAt.ToLowerInvariant().Contains('pending')) {
            Add-RepoStructuredValidationFailure -Errors $Errors -ProjectRoot $ProjectRoot -TargetPath $gatePath -LineNumber (Find-LineNumberByPattern -Lines $gateLines -Pattern '^\*\*Verified At\*\*:') -Category 'over-claim' -Message 'Iteration Status claims closure but quality/hardening-gate.md does not record Verified At.' -RemediationHint 'Record Verified At in quality/hardening-gate.md before claiming the iteration is closed.'
        }

        if ($RecordsOnly) { return }

        $gateState = Get-HardeningGateState -Path $gatePath -ProjectRoot $ProjectRoot
        $concernHint = 'Promote the concern to runtime evidence or mark it not-applicable before claiming the iteration is closed.'
        $sealedRemedy = Get-SealedHardeningGapRemedy -IterationDirectory $IterationDirectory
        if (-not [string]::IsNullOrEmpty($sealedRemedy)) {
            $concernHint = '{0} {1}' -f $concernHint, $sealedRemedy
        }
        foreach ($concern in @($gateState.ConcernRows | Where-Object { Test-HardeningConcernBlocksClosure -Concern $_ -ProjectRoot $ProjectRoot })) {
            $concernLineNumber = Find-LineNumberByPattern -Lines $gateLines -Pattern ('\|\s*`?' + [regex]::Escape([string]$concern.Concern) + '`?\s*\|')
            Add-RepoStructuredValidationFailure -Errors $Errors -ProjectRoot $ProjectRoot -TargetPath $gatePath -LineNumber $concernLineNumber -Category 'over-claim' -Message ("Iteration Status claims closure but hardening-gate concern '{0}' still lacks recorded post-implementation evidence." -f $concern.Concern) -RemediationHint $concernHint
        }
    }

    if ($RecordsOnly) { return }

    $dirtyArtifacts = @(Get-IterationDirtyCanonicalArtifacts -IterationDirectory $IterationDirectory -ProjectRoot $ProjectRoot)
    if ($dirtyArtifacts.Count -gt 0) {
        $dirtyList = ($dirtyArtifacts | ForEach-Object { $_.Path }) -join ', '
        Add-RepoStructuredValidationFailure -Errors $Errors -ProjectRoot $ProjectRoot -TargetPath $statePath -LineNumber $iterationStatusLineNumber -Category 'over-claim' -Message ("Iteration Status claims closure while canonical iteration artifacts still have uncommitted changes: {0}" -f $dirtyList) -RemediationHint 'Commit or revert the iteration directory canonical artifacts before claiming the iteration is closed.'
    }
}

function Get-ClosedIterationUnbackedClaimFacts {
    # Feature 207 iteration 002 T004 (FR-062; the reviewer session's ruling of 2026-12-27): a closed iteration is
    # reported as history in every scope and judged in none. Its closure claim is still READ: the closure-evidence
    # rule above runs into a list of its own, for the records only (review, retro, the gate file and its header; no
    # evaluation of concern rows or of the working tree), and what it finds comes back as short facts ("review.md is
    # missing").
    # The caller shows them in one line and nothing here reaches the run's errors or its exit code; -IncludeClosed
    # is what makes the same facts errors again. A read that fails is itself a fact, never an exception.
    param(
        [Parameter(Mandatory = $true)][string]$IterationDirectory,
        [Parameter(Mandatory = $true)][string]$ProjectRoot
    )

    $facts = New-Object System.Collections.Generic.List[string]
    try {
        $statePath = Join-Path $IterationDirectory 'state.md'
        if (Test-Path -LiteralPath $statePath -PathType Leaf) {
            $found = New-Object System.Collections.Generic.List[string]
            Test-IterationCloseoutEvidence -IterationDirectory $IterationDirectory -ProjectRoot $ProjectRoot -StateLines @(Get-MarkdownContent -Path $statePath) -Errors $found -RecordsOnly
            foreach ($failure in $found) {
                $factMatch = [regex]::Match([string]$failure, '\| message=Iteration Status claims closure (?:but|while) (?<fact>.+?) \| remediation_hint=')
                $fact = if ($factMatch.Success) { $factMatch.Groups['fact'].Value.Trim().TrimEnd('.') } else { ([string]$failure).Trim() }
                if (-not $facts.Contains($fact)) { $null = $facts.Add($fact) }
            }
        }

        # The status rule speaks about the same review verdict (Test-ReviewArtifact -RequireAcceptedVerdict, for a plan
        # Status of retro or complete), and fires where the closure-evidence rule does not apply. Its fact is read here
        # in the closure-evidence rule's words, so that both rules firing give one fact, not two.
        $planPath = Join-Path $IterationDirectory 'plan.md'
        if (Test-Path -LiteralPath $planPath -PathType Leaf) {
            $planStatus = Get-NormalizedKeyword (Get-MarkdownMetadataValue -Lines @(Get-MarkdownContent -Path $planPath) -Label 'Status')
            if ($planStatus -in @('retro', 'complete')) {
                $reviewPath = Join-Path $IterationDirectory 'review.md'
                $verdictFact = ''
                if (-not (Test-Path -LiteralPath $reviewPath -PathType Leaf)) {
                    $verdictFact = 'review.md is missing'
                }
                else {
                    $statusRuleVerdict = Get-NormalizedKeyword (Get-MarkdownMetadataValue -Lines @(Get-MarkdownContent -Path $reviewPath) -Label 'Overall Verdict')
                    if ($statusRuleVerdict -ne 'accepted') { $verdictFact = "review.md overall verdict is '{0}' instead of accepted" -f $statusRuleVerdict }
                }
                if (-not [string]::IsNullOrEmpty($verdictFact) -and -not $facts.Contains($verdictFact)) { $null = $facts.Add($verdictFact) }
            }
        }
    }
    catch {
        $null = $facts.Add(('its closure evidence could not be read ({0})' -f $_.Exception.Message))
    }
    return @($facts.ToArray())
}

function Get-ReviewerCloseoutDiffArtifacts {
    # Determine which files this iteration touched, for the reviewer-closeout artifact gate.
    #
    # Resolution order (Fix following F-040 calc-v2 dogfooding 2026-05-23 — same pattern as the
    # F-033 markdownlint gate fix in shared-governance.ps1):
    #   1. If BaselineRef resolves: include `git diff $BaselineRef -- ` (committed delta).
    #   2. ALWAYS additionally include working-tree state via:
    #        `git ls-files -m`                 (modified tracked files)
    #        `git ls-files --others --exclude-standard`  (untracked, not gitignored)
    #      Union with the diff results; dedupe by path.
    #
    # The fallback is necessary because:
    #   - Greenfield-new projects (zero commits) cannot resolve BaselineRef = 'iteration-baseline'
    #     OR HEAD, which used to make this function return @() and silently disable the entire
    #     reviewer-artifact requirement check. That's exactly how calc-v2 produced a code-touching
    #     iteration with zero reviewer artifacts (code-map / coverage-evidence / reviewer-index /
    #     review-diagrams / dependency-report) and still passed validation.
    #   - Even in brownfield iterations with a resolvable BaselineRef, in-progress uncommitted edits
    #     should count toward "what this iteration touched" — otherwise the validator sees stale data.
    #
    # BaselineResolved is true when EITHER the diff path OR the working-tree path returned anything,
    # so downstream callers (Test-ReviewerCloseoutArtifacts) can proceed to file-level requirements.
    param(
        [string]$ProjectRoot,
        [AllowNull()][string]$BaselineRef
    )

    $result = [ordered]@{
        BaselineResolved = $false
        Files            = @()
    }

    $gitCommand = Get-Command -Name 'git' -ErrorAction SilentlyContinue
    if ($null -eq $gitCommand) {
        return [pscustomobject]$result
    }

    # Every read is NUL-separated, through the shared reader, and no path is trimmed (feature 207 round 5 sweep, group
    # #8): read as lines, a source file whose name git quotes had the extension `.ps1"`, so it was not source, and an
    # iteration whose only code change it was did not owe the reviewer closeout artifacts; a root file's leading space was
    # trimmed away.
    $pathsCollected = New-Object System.Collections.Generic.HashSet[string]
    $addPath = {
        param([string]$rawPath)
        if ([string]::IsNullOrEmpty($rawPath)) { return }
        if (-not $pathsCollected.Add($rawPath)) { return }
        $result.Files += [pscustomobject]@{
            Path       = $rawPath
            IsManifest = Test-IsManifestPath -Path $rawPath
            IsSource   = Test-IsReviewerSourcePath -Path $rawPath
        }
    }

    # Path 1: committed diff against BaselineRef (preserves existing semantics when ref resolves).
    if (-not [string]::IsNullOrWhiteSpace($BaselineRef)) {
        $null = & git -C $ProjectRoot rev-parse --verify $BaselineRef 2>$null
        $baselineExit = $LASTEXITCODE
        $global:LASTEXITCODE = 0
        if ($baselineExit -eq 0) {
            $result.BaselineResolved = $true
            foreach ($path in @((Invoke-SpecrewGitNulRecords -ProjectRoot $ProjectRoot -Arguments @('diff', '--name-only', '-z', $BaselineRef, '--')).Records)) {
                & $addPath $path
            }
        }
    }

    # Path 2: working-tree state — modified tracked files + untracked-not-ignored.
    # Always runs so brownfield WIP edits + greenfield first-commit-pending state both surface.
    foreach ($path in @((Invoke-SpecrewGitNulRecords -ProjectRoot $ProjectRoot -Arguments @('ls-files', '-z', '-m')).Records)) {
        & $addPath $path
    }

    foreach ($path in @((Invoke-SpecrewGitNulRecords -ProjectRoot $ProjectRoot -Arguments @('ls-files', '-z', '--others', '--exclude-standard')).Records)) {
        # Feature 207 E211 (reopened by round 11): Specrew's own lock files, kept on disk off Windows, are not files this
        # iteration touched.
        if ((Get-Command -Name 'Test-SpecrewLockFilePath' -ErrorAction SilentlyContinue) -and (Test-SpecrewLockFilePath -Path ([string]$path))) { continue }
        & $addPath $path
    }

    # Treat fallback-only success as "baseline resolved enough to proceed". The caller's error
    # message about Baseline Ref still fires when nothing at all could be enumerated (no git, no
    # working tree changes, no resolvable ref). That's the genuinely-broken-state case.
    if (-not $result.BaselineResolved -and $result.Files.Count -gt 0) {
        $result.BaselineResolved = $true
    }

    return [pscustomobject]$result
}

function Test-ReviewerCloseoutArtifacts {
    param(
        [string]$IterationDirectory,
        [string]$ProjectRoot,
        [string[]]$StateLines,
        [bool]$EnforceReviewerCloseout,
        [System.Collections.Generic.List[string]]$Errors
    )

    if (-not $EnforceReviewerCloseout) {
        return
    }

    $baselineRef = Get-MarkdownMetadataValue -Lines $StateLines -Label 'Baseline Ref'
    $diffArtifacts = Get-ReviewerCloseoutDiffArtifacts -ProjectRoot $ProjectRoot -BaselineRef $baselineRef
    if (-not $diffArtifacts.BaselineResolved) {
        $Errors.Add('Reviewer closeout enforcement requires state.md Baseline Ref to resolve to a valid git revision')
        return
    }

    $codeTouched = @($diffArtifacts.Files | Where-Object { $_.IsSource }).Count -gt 0
    $manifestTouched = @($diffArtifacts.Files | Where-Object { $_.IsManifest }).Count -gt 0
    if (-not $codeTouched -and -not $manifestTouched) {
        return
    }

    $requiredArtifacts = New-Object System.Collections.Generic.List[string]
    if ($codeTouched) {
        foreach ($artifactName in @('code-map.md', 'coverage-evidence.md', 'reviewer-index.md', 'review-diagrams.md')) {
            $null = $requiredArtifacts.Add($artifactName)
        }
    }
    if ($manifestTouched) {
        $null = $requiredArtifacts.Add('dependency-report.md')
    }

    foreach ($artifactName in ($requiredArtifacts | Select-Object -Unique)) {
        $artifactPath = Join-Path $IterationDirectory $artifactName
        if (-not (Test-Path -LiteralPath $artifactPath -PathType Leaf)) {
            $Errors.Add(("Missing required reviewer closeout artifact: {0}. Run scaffold-reviewer-artifacts.ps1 before closing a code-touching iteration." -f $artifactName))
        }
    }
}

function Test-PlanTaskSet {
    param(
        [object[]]$Tasks,
        [System.Collections.Generic.List[string]]$Errors
    )

    if ($Tasks.Count -eq 0) {
        $Errors.Add('plan.md must contain at least one task row')
        return
    }

    foreach ($task in $Tasks) {
        if (Test-IsNullish $task.Task) {
            $Errors.Add('plan.md contains a task row without a task ID')
            continue
        }

        if (Test-IsNullish $task.Requirement) {
            $Errors.Add("Task '$($task.Task)' is missing a requirement reference")
        }

        if (Test-IsNullish $task.Story) {
            $Errors.Add("Task '$($task.Task)' is missing a story reference")
        }

        if (Test-IsNullish $task.Owner) {
            $Errors.Add("Task '$($task.Task)' is missing an owner")
        }

        if (Test-IsNullish $task.Status) {
            $Errors.Add("Task '$($task.Task)' is missing a task status")
            continue
        }

        $normalizedTaskStatus = $task.Status.Trim().ToLowerInvariant()
        if ($normalizedTaskStatus -notin $allowedTaskStatuses) {
            $Errors.Add("Task '$($task.Task)' uses invalid status '$($task.Status)' (expected one of: $($allowedTaskStatuses -join ' | ') — note hyphens, e.g. ``in-progress`` not ``in_progress``)")
        }
    }
}

function Get-TaskOwnerFileGlobs {
    param([object]$Task)

    if ($null -eq $Task) {
        return $null
    }

    foreach ($propertyName in @('Owner File Globs', 'owner_file_globs', 'OwnerFileGlobs')) {
        $property = $Task.PSObject.Properties[$propertyName]
        if ($null -ne $property) {
            return [string]$property.Value
        }
    }

    return $null
}

function Get-SameSpecialtyPairGroups {
    param([object[]]$Tasks)

    $groupMap = @{}
    foreach ($task in $Tasks) {
        $owner = [string]$task.Owner
        $match = [regex]::Match($owner, '^(?<tier>Junior|Senior)\s+(?<specialty>.+?)\s+Developer$')
        if (-not $match.Success) {
            continue
        }

        $specialtyKey = $match.Groups['specialty'].Value.Trim().ToLowerInvariant()
        if (-not $groupMap.ContainsKey($specialtyKey)) {
            $groupMap[$specialtyKey] = [ordered]@{
                Specialty = $match.Groups['specialty'].Value.Trim()
                Junior    = New-Object System.Collections.Generic.List[object]
                Senior    = New-Object System.Collections.Generic.List[object]
            }
        }

        $targetList = $groupMap[$specialtyKey][$match.Groups['tier'].Value]
        $null = $targetList.Add($task)
    }

    return @($groupMap.Values | Where-Object { $_.Junior.Count -gt 0 -and $_.Senior.Count -gt 0 })
}

function Test-ConcurrencyPlanningPolicy {
    param(
        [string[]]$PlanLines,
        [object[]]$Tasks,
        [System.Collections.Generic.List[string]]$Errors
    )

    $pairGroups = @(Get-SameSpecialtyPairGroups -Tasks $Tasks)
    if ($pairGroups.Count -eq 0) {
        return
    }

    if (-not (Test-HeadingPresent -Lines $PlanLines -Heading 'Concurrency Rationale')) {
        $Errors.Add('plan.md must contain a Concurrency Rationale section before same-specialty Junior/Senior pair work is planned')
        return
    }

    $concurrencyLines = @(Get-MarkdownSectionLines -Lines $PlanLines -Heading 'Concurrency Rationale')
    $concurrencyText = ($concurrencyLines -join "`n").ToLowerInvariant()
    $serialFallbackDeclared = $concurrencyText -match '\bserial\b'

    foreach ($group in $pairGroups) {
        $pairTasks = @($group.Junior + $group.Senior | Where-Object {
                $normalizedStatus = ([string]$_.Status).Trim().ToLowerInvariant()
                $normalizedStatus -notin @('blocked', 'deferred')
            })

        if ($pairTasks.Count -lt 2) {
            continue
        }

        $missingBoundaryTasks = @($pairTasks | Where-Object { Test-IsNullish (Get-TaskOwnerFileGlobs -Task $_) })
        if ($missingBoundaryTasks.Count -gt 0 -and -not $serialFallbackDeclared) {
            $taskLabels = $missingBoundaryTasks | ForEach-Object { [string]$_.Task }
            $Errors.Add(("plan.md schedules Junior/Senior {0} work without explicit Owner File Globs for task(s) {1}. Add ownership boundaries or state in Concurrency Rationale that the work must remain serial." -f $group.Specialty, ($taskLabels -join ', ')))
            continue
        }

        if ($missingBoundaryTasks.Count -gt 0) {
            continue
        }

        $normalizedBoundaryMap = @{}
        foreach ($task in $pairTasks) {
            $normalizedBoundaries = ((Get-TaskOwnerFileGlobs -Task $task) -split ',' | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)
            $boundaryKey = $normalizedBoundaries -join ';'
            if ([string]::IsNullOrWhiteSpace($boundaryKey)) {
                continue
            }

            if ($normalizedBoundaryMap.ContainsKey($boundaryKey)) {
                $Errors.Add(("plan.md assigns overlapping Owner File Globs '{0}' to same-specialty Junior/Senior {1} tasks '{2}' and '{3}'. Keep the work serial or partition ownership more explicitly." -f $boundaryKey, $group.Specialty, $normalizedBoundaryMap[$boundaryKey], $task.Task))
                break
            }

            $normalizedBoundaryMap[$boundaryKey] = [string]$task.Task
        }
    }
}

function Get-IterationConfigForValidation {
    param([string]$IterationDirectory)

    $config = @{
        effort_unit            = 'story_points'
        capacity_per_iteration = '20'
        iteration_bounding     = 'scope'
        time_limit_hours       = 'null'
        overcommit_threshold   = '1.0'
        defer_strategy         = 'manual'
        calibration_enabled    = 'true'
        closeout_packet_required_since_iteration = ''
        config_present         = $false
    }

    $resolvedIterationDirectory = [System.IO.Path]::GetFullPath($IterationDirectory)
    $specDirectory = Split-Path -Parent (Split-Path -Parent $resolvedIterationDirectory)
    $specsRoot = Split-Path -Parent $specDirectory
    $projectRoot = Split-Path -Parent $specsRoot
    $configPath = Join-Path $projectRoot '.specrew\iteration-config.yml'

    if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
        return $config
    }

    $config.config_present = $true

    foreach ($line in Get-MarkdownContent -Path $configPath) {
        if ($line -match '^\s*effort_unit:\s*"?([^"#]+?)"?\s*$') {
            $config.effort_unit = $Matches[1].Trim()
        }
        elseif ($line -match '^\s*capacity_per_iteration:\s*("?)([^"#]+)\1\s*$') {
            $config.capacity_per_iteration = $Matches[2].Trim()
        }
        elseif ($line -match '^\s*iteration_bounding:\s*"?([^"#]+?)"?\s*$') {
            $config.iteration_bounding = $Matches[1].Trim()
        }
        elseif ($line -match '^\s*time_limit_hours:\s*("?)([^"#]+)\1\s*$') {
            $config.time_limit_hours = $Matches[2].Trim()
        }
        elseif ($line -match '^\s*overcommit_threshold:\s*("?)([^"#]+)\1\s*$') {
            $config.overcommit_threshold = $Matches[2].Trim()
        }
        elseif ($line -match '^\s*defer_strategy:\s*"?([^"#]+?)"?\s*$') {
            $config.defer_strategy = $Matches[1].Trim()
        }
        elseif ($line -match '^\s*calibration_enabled:\s*("?)([^"#]+)\1\s*$') {
            $config.calibration_enabled = $Matches[2].Trim()
        }
        elseif ($line -match '^\s{2}closeout_packet_required_since_iteration:\s*("?)([^"#]+)\1\s*$') {
            $config.closeout_packet_required_since_iteration = $Matches[2].Trim()
        }
    }

    return $config
}

function Test-PlanEffortModel {
    param(
        [string[]]$PlanLines,
        [string]$Capacity,
        [hashtable]$IterationConfig,
        [System.Collections.Generic.List[string]]$Errors,
        [AllowNull()][string]$IterationDirectory,
        [AllowNull()][string]$ProjectRoot
    )

    $hasEffortModel = Test-HeadingPresent -Lines $PlanLines -Heading 'Effort Model'
    if (-not $IterationConfig.config_present -and -not $hasEffortModel) {
        return
    }

    if (-not $hasEffortModel) {
        $Errors.Add('plan.md is missing required section: Effort Model')
        return
    }

    $effortModelRows = @(Get-MarkdownSectionTable -Lines $PlanLines -Heading 'Effort Model')
    if ($effortModelRows.Count -eq 0) {
        $Errors.Add('plan.md Effort Model section must contain a settings table')
        return
    }

    $rowMap = @{}
    foreach ($row in $effortModelRows) {
        $setting = [string]$row.Setting
        if ([string]::IsNullOrWhiteSpace($setting)) {
            continue
        }

        $rowMap[$setting.Trim()] = [string]$row.Value
    }

    $timeLimitDisplay = if ([string]::IsNullOrWhiteSpace([string]$IterationConfig.time_limit_hours) -or [string]$IterationConfig.time_limit_hours -eq 'null') {
        'n/a'
    }
    else {
        [string]$IterationConfig.time_limit_hours
    }

    $expectedValues = [ordered]@{
        'Effort Unit'            = [string]$IterationConfig.effort_unit
        'Capacity per Iteration' = [string]$IterationConfig.capacity_per_iteration
        'Iteration Bounding'     = [string]$IterationConfig.iteration_bounding
        'Time Limit (hours)'     = $timeLimitDisplay
        'Overcommit Threshold'   = [string]$IterationConfig.overcommit_threshold
        'Defer Strategy'         = [string]$IterationConfig.defer_strategy
        'Calibration Enabled'    = [string]$IterationConfig.calibration_enabled
    }

    # Grandfather NON-in-flight iterations: the capacity check is a PLANNING-TIME guard. Only iterations
    # still being planned or executed must match the CURRENT iteration-config; once an iteration reaches
    # reviewing / retro / closeout its capacity is HISTORICAL TRUTH (the baseline at plan time), and a
    # later config change must not retroactively FAIL it. Firing the check on work that is already
    # executed and under review is the actual defect this guards against.
    #
    # Per Specrew's canonical iteration statuses, IN-FLIGHT = planning | executing (subject to current
    # config). Everything past implementation — reviewing | retro | complete | abandoned | *-complete |
    # closed | ... — is grandfathered (validated for self-consistency against the plan's own stated
    # Capacity per Iteration, below). This in-flight blacklist is forward-compatible: future / unlisted
    # closed status forms grandfather automatically without re-editing a whitelist (the bare-`retro`
    # historical corpus regression). A status-less plan is treated as in-flight (enforce config) unless
    # the durable closed-iteration index records it.
    $iterationStatus = ([string](Get-MarkdownMetadataValue -Lines $PlanLines -Label 'Status')).Trim().ToLowerInvariant()
    $inFlightStatuses = @('planning', 'executing')
    $isClosedIteration = (-not [string]::IsNullOrWhiteSpace($iterationStatus)) -and ($iterationStatus -notin $inFlightStatuses)

    # Belt-and-suspenders (Proposal 085): an explicit closed-iteration index entry forces grandfathering
    # even when the plan Status is blank or an unexpected in-flight value. Not load-bearing for the CI
    # path (indexed iterations are filtered out upstream) — covers manual -IncludeClosed audits.
    if (-not $isClosedIteration -and -not (Test-IsNullish $IterationDirectory) -and -not (Test-IsNullish $ProjectRoot)) {
        try {
            $relIterationPath = ([System.IO.Path]::GetRelativePath($ProjectRoot, $IterationDirectory)) -replace '\\', '/'
            if ($relIterationPath -match 'specs/([^/]+)/iterations/([^/]+)/?$') {
                # Index membership only, as before the single closed definition: this grandfathering keys on the durable index entry,
                # not on the closed definition (Test-SpecrewIterationClosed), which also reads state.md.
                $capacityIndexKey = '{0}/{1}' -f $Matches[1], (Normalize-SpecrewIterationNumber -IterationNumber $Matches[2])
                if ((Get-SpecrewClosedIterationIndex -ProjectRoot $ProjectRoot).ContainsKey($capacityIndexKey)) {
                    $isClosedIteration = $true
                }
            }
        }
        catch {
            # Index unavailable / unreadable — fall back to status-based detection.
        }
    }

    foreach ($expectedSetting in $expectedValues.Keys) {
        if (-not $rowMap.ContainsKey($expectedSetting)) {
            $Errors.Add("plan.md Effort Model section is missing required setting '$expectedSetting'")
            continue
        }

        if ($isClosedIteration -and $expectedSetting -eq 'Capacity per Iteration') {
            continue  # grandfathered: historical capacity baseline, not current config
        }

        $actualValue = [string]$rowMap[$expectedSetting]
        $expectedValue = [string]$expectedValues[$expectedSetting]
        if ($actualValue.Trim().ToLowerInvariant() -ne $expectedValue.Trim().ToLowerInvariant()) {
            $Errors.Add("plan.md Effort Model '$expectedSetting' value '$actualValue' does not match iteration-config '$expectedValue'")
        }
    }

    if (Test-IsNullish $Capacity) {
        return
    }

    $capacityMatch = [regex]::Match($Capacity, '^(?<used>\d+(?:\.\d+)?)/(?<total>\d+(?:\.\d+)?)\s+(?<unit>\S+)$')
    if (-not $capacityMatch.Success) {
        return
    }

    $capacityTotal = $capacityMatch.Groups['total'].Value
    $capacityUnit = $capacityMatch.Groups['unit'].Value
    # Closed iterations: validate the Capacity line cap against the plan's OWN stated Effort Model
    # 'Capacity per Iteration' (self-consistency / historical truth), not the current config baseline.
    $expectedCapacityTotal = if ($isClosedIteration -and $rowMap.ContainsKey('Capacity per Iteration')) {
        [string]$rowMap['Capacity per Iteration']
    }
    else {
        [string]$IterationConfig.capacity_per_iteration
    }
    if ($capacityTotal -ne $expectedCapacityTotal) {
        $mismatchSource = if ($isClosedIteration) { "the plan's own stated Capacity per Iteration (closed-iteration grandfathering)" } else { 'iteration-config capacity_per_iteration' }
        $Errors.Add("plan.md Capacity total '$capacityTotal' does not match $mismatchSource '$expectedCapacityTotal'")
    }

    if ($capacityUnit.Trim().ToLowerInvariant() -ne ([string]$IterationConfig.effort_unit).Trim().ToLowerInvariant()) {
        $Errors.Add("plan.md Capacity unit '$capacityUnit' does not match iteration-config effort_unit '$($IterationConfig.effort_unit)'")
    }
}

function Resolve-PlanSpecPath {
    param(
        [string[]]$PlanLines,
        [string]$IterationDirectory
    )

    $specMetadata = Get-MarkdownMetadataValue -Lines $PlanLines -Label 'Spec'
    if (Test-IsNullish $specMetadata) {
        return $null
    }

    $candidate = $null
    $linkMatch = [regex]::Match($specMetadata, '\(([^)]+)\)')
    if ($linkMatch.Success) {
        $candidate = $linkMatch.Groups[1].Value.Trim()
    }
    elseif ($specMetadata -match '^\[([^\]]+)\]$') {
        $candidate = $Matches[1].Trim()
    }
    else {
        $candidate = $specMetadata.Trim()
    }

    if (Test-IsNullish $candidate) {
        return $null
    }

    if ([System.IO.Path]::IsPathRooted($candidate)) {
        return [System.IO.Path]::GetFullPath($candidate)
    }

    return [System.IO.Path]::GetFullPath((Join-Path $IterationDirectory $candidate))
}

function Get-RequirementPriorityContext {
    param([AllowNull()][string]$SpecPath)

    $context = @{
        RequirementPriority = @{}
        StoryPriority       = @{}
    }

    if ((Test-IsNullish $SpecPath) -or -not (Test-Path -LiteralPath $SpecPath -PathType Leaf)) {
        return $context
    }

    $specLines = Get-MarkdownContent -Path $SpecPath
    foreach ($line in $specLines) {
        if ($line -match '^###\s+User Story\s+(\d+)\s+.*\(Priority:\s*(P\d)\)\s*$') {
            $context.StoryPriority["US-$($Matches[1])"] = $Matches[2].ToUpperInvariant()
        }
    }

    foreach ($line in $specLines) {
        if ($line -notmatch '^\s*-\s+(US-\d+)(?:\s*\([^)]+\))?\s+→\s+(.+?)\s*$') {
            continue
        }

        $storyId = $Matches[1].Trim()
        $requirementRefText = $Matches[2]
        if (-not $context.StoryPriority.ContainsKey($storyId)) {
            continue
        }

        $priorityLabel = $context.StoryPriority[$storyId]
        $priorityRank = 99
        if ($priorityLabel -match '^P(\d+)$') {
            $priorityRank = [int]$Matches[1]
        }

        foreach ($requirementId in ([regex]::Matches($requirementRefText, 'FR-\d+') | ForEach-Object { $_.Value } | Select-Object -Unique)) {
            if (-not $context.RequirementPriority.ContainsKey($requirementId) -or $priorityRank -lt $context.RequirementPriority[$requirementId].Rank) {
                $context.RequirementPriority[$requirementId] = [pscustomobject]@{
                    Label = $priorityLabel
                    Rank  = $priorityRank
                }
            }
        }
    }

    return $context
}

function Get-TaskPriorityEvidence {
    param(
        [object]$Task,
        [hashtable]$PriorityContext
    )

    $bestRank = 99
    $bestLabel = $null
    $prioritySources = New-Object System.Collections.Generic.List[string]

    foreach ($requirementId in ([regex]::Matches([string]$Task.Requirement, 'FR-\d+') | ForEach-Object { $_.Value } | Select-Object -Unique)) {
        if (-not $PriorityContext.RequirementPriority.ContainsKey($requirementId)) {
            continue
        }

        $priority = $PriorityContext.RequirementPriority[$requirementId]
        if ($priority.Rank -lt $bestRank) {
            $bestRank = $priority.Rank
            $bestLabel = $priority.Label
        }

        $null = $prioritySources.Add(('{0}→{1}' -f $requirementId, $priority.Label))
    }

    foreach ($storyId in ([regex]::Matches([string]$Task.Story, 'US-\d+') | ForEach-Object { $_.Value } | Select-Object -Unique)) {
        if (-not $PriorityContext.StoryPriority.ContainsKey($storyId)) {
            continue
        }

        $storyPriorityLabel = $PriorityContext.StoryPriority[$storyId]
        $storyPriorityRank = 99
        if ($storyPriorityLabel -match '^P(\d+)$') {
            $storyPriorityRank = [int]$Matches[1]
        }

        if ($storyPriorityRank -lt $bestRank) {
            $bestRank = $storyPriorityRank
            $bestLabel = $storyPriorityLabel
        }

        $null = $prioritySources.Add(('{0}→{1}' -f $storyId, $storyPriorityLabel))
    }

    if ($null -eq $bestLabel) {
        return [pscustomobject]@{
            Rank     = 99
            Label    = 'unmapped'
            Evidence = 'priority unavailable'
        }
    }

    return [pscustomobject]@{
        Rank     = $bestRank
        Label    = $bestLabel
        Evidence = ($prioritySources | Select-Object -Unique) -join ', '
    }
}

# ============================================================================
# Spec 008 Extension: Reviewer-Regression Governance Validation
# ============================================================================

function Test-ReviewerRegressionLedgerInvariants {
    <#
    .SYNOPSIS
    Validates reviewer-regression ledger append-only and schema consistency invariants.
    
    .PARAMETER ProjectRoot
    The root directory of the project.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    $issues = New-Object System.Collections.Generic.List[string]
    $ledgerPath = Get-ReviewerRegressionLedgerPath -ProjectRoot $ProjectRoot
    
    if (-not (Test-Path -LiteralPath $ledgerPath -PathType Leaf)) {
        # Ledger is optional; no events means no violations
        return [pscustomobject]@{
            Pass   = $true
            Issues = @()
        }
    }

    $entries = Get-ReviewerRegressionLedgerEntries -ProjectRoot $ProjectRoot
    
    foreach ($entry in $entries) {
        # FR-006: Validate required fields
        if ([string]::IsNullOrWhiteSpace($entry.Feature)) {
            $issues.Add("$($entry.EventId): Missing required field 'Feature'") | Out-Null
        }
        
        if ([string]::IsNullOrWhiteSpace($entry.EventStatus)) {
            $issues.Add("$($entry.EventId): Missing required field 'Event Status'") | Out-Null
        }
        elseif ($entry.EventStatus -notin @('active', 'resolved', 'withdrawn')) {
            $issues.Add("$($entry.EventId): Invalid Event Status '$($entry.EventStatus)'. Must be active, resolved, or withdrawn.") | Out-Null
        }

        # FR-007: Validate soft-warning classification
        if ($null -ne $entry.Severity -and $entry.Severity -ne 'soft-warning') {
            $issues.Add("$($entry.EventId): Severity must always be 'soft-warning', found '$($entry.Severity)'") | Out-Null
        }

        # FR-015: Validate escalation action consistency
        if ($null -ne $entry.EscalationAction) {
            $validActions = @('stronger-class', 'same-class-independent-owner', 'human-direction-hold', 'none-yet')
            if ($entry.EscalationAction -notin $validActions) {
                $issues.Add("$($entry.EventId): Invalid Escalation Action '$($entry.EscalationAction)'") | Out-Null
            }

            if ($entry.EscalationAction -eq 'stronger-class' -and [string]::IsNullOrWhiteSpace($entry.EscalatedToClass)) {
                $issues.Add("$($entry.EventId): Escalation Action 'stronger-class' requires 'Escalated To Class' to be specified") | Out-Null
            }

            if ($entry.EscalationAction -eq 'same-class-independent-owner' -and [string]::IsNullOrWhiteSpace($entry.SameClassFallbackOwner)) {
                $issues.Add("$($entry.EventId): Escalation Action 'same-class-independent-owner' requires 'Same-Class Fallback Owner' to be specified") | Out-Null
            }
        }

        # FR-008: Validate withdrawal consistency
        if ($entry.EventStatus -eq 'withdrawn' -and [string]::IsNullOrWhiteSpace($entry.WithdrawalReference)) {
            $issues.Add("$($entry.EventId): Status 'withdrawn' requires 'Withdrawal Reference'") | Out-Null
        }
    }

    return [pscustomobject]@{
        Pass   = $issues.Count -eq 0
        Issues = $issues.ToArray()
    }
}

function Test-ReviewerRegressionStateMirrorConsistency {
    <#
    .SYNOPSIS
    Validates that reviewer-regression-state managed blocks mirror ledger state correctly.
    
    .PARAMETER IterationDirectory
    The iteration directory containing state.md.
    
    .PARAMETER ProjectRoot
    The root directory of the project.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$IterationDirectory,
        
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    $issues = New-Object System.Collections.Generic.List[string]
    $stateFilePath = Join-Path $IterationDirectory 'state.md'
    
    if (-not (Test-Path -LiteralPath $stateFilePath -PathType Leaf)) {
        # No state.md means no state mirror to validate
        return [pscustomobject]@{
            Pass   = $true
            Issues = @()
        }
    }

    $stateLines = @(Get-Content -LiteralPath $stateFilePath -Encoding UTF8)
    $hasReviewerRegressionBlock = (@($stateLines | Where-Object { $_ -match '<!-- >>> specrew-managed reviewer-regression-state >>> -->' })).Count -gt 0

    if (-not $hasReviewerRegressionBlock) {
        # Block is optional; no violation if absent
        return [pscustomobject]@{
            Pass   = $true
            Issues = @()
        }
    }

    # Parse the block
    $inBlock = $false
    $blockStatus = $null
    $blockFeature = $null

    foreach ($line in $stateLines) {
        if ($line -match '<!-- >>> specrew-managed reviewer-regression-state >>> -->') {
            $inBlock = $true
            continue
        }

        if ($line -match '<!-- <<< specrew-managed reviewer-regression-state <<< -->') {
            $inBlock = $false
            continue
        }

        if ($inBlock) {
            if ($line -match '^\s*-\s+\*\*Status\*\*:\s*(.+?)\s*$') {
                $blockStatus = $Matches[1].Trim()
            }
            elseif ($line -match '^\s*-\s+\*\*Feature\*\*:\s*(.+?)\s*$') {
                $featureValue = $Matches[1].Trim()
                if ($featureValue -ne '(none)') {
                    $blockFeature = $featureValue
                }
            }
        }
    }

    # Validate status is valid
    $validStatuses = @('inactive', 'active', 'held', 'resolved')
    if ($null -ne $blockStatus -and $blockStatus -notin $validStatuses) {
        $issues.Add("reviewer-regression-state block Status '$blockStatus' is invalid. Must be one of: $($validStatuses -join ', ')") | Out-Null
    }

    return [pscustomobject]@{
        Pass   = $issues.Count -eq 0
        Issues = $issues.ToArray()
    }
}

function Test-ReviewerRegressionDecisionsEntries {
    <#
    .SYNOPSIS
    Validates that decisions ledger entries for reviewer-regression events follow the correct schema.
    
    .PARAMETER ProjectRoot
    The root directory of the project.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    $issues = New-Object System.Collections.Generic.List[string]
    $decisionsEntries = Get-DecisionsLedgerEntries -ProjectRoot $ProjectRoot
    
    $reviewerRegressionEntries = @($decisionsEntries | Where-Object { 
        $null -ne $_.Type -and $_.Type -match 'reviewer-regression'
    })

    foreach ($entry in $reviewerRegressionEntries) {
        $validTypes = @('reviewer-regression-escalation', 'reviewer-regression-withdrawal', 'lockout-cap')
        if (-not (Test-SpecrewLedgerValueIn -Value $entry.Type -Set $validTypes)) {
            $issues.Add("Decision entry '$($entry.DecisionId)' has unknown reviewer-regression Type '$($entry.Type)'. Expected: $($validTypes -join ', ')") | Out-Null
        }

        # FR-011: Lockout-cap decisions must be visible
        if ((Test-SpecrewLedgerValueEquals -Value $entry.Type -Expected 'lockout-cap') -and [string]::IsNullOrWhiteSpace($entry.DecisionId)) {
            $issues.Add("Lockout-cap decision entry must have a Decision ID") | Out-Null
        }
    }

    return [pscustomobject]@{
        Pass   = $issues.Count -eq 0
        Issues = $issues.ToArray()
    }
}

# ============================================================================
# Main Execution (existing code continues)
# ============================================================================

function Test-PlanningCapacity {
    param(
        [string]$IterationDirectory,
        [string]$Status,
        [string]$Capacity,
        [object[]]$Tasks,
        [hashtable]$IterationConfig,
        [System.Collections.Generic.List[string]]$Errors
    )

    if ($Status -ne 'planning' -or $Tasks.Count -eq 0 -or (Test-IsNullish $Capacity)) {
        return
    }

    $capacityMatch = [regex]::Match($Capacity, '^(?<used>\d+(?:\.\d+)?)/(?<total>\d+(?:\.\d+)?)\s+(?<unit>\S+)$')
    if (-not $capacityMatch.Success) {
        return
    }

    $used = [double]$capacityMatch.Groups['used'].Value
    $total = [double]$capacityMatch.Groups['total'].Value
    $unit = $capacityMatch.Groups['unit'].Value
    $plannedEffort = 0.0
    foreach ($task in $Tasks) {
        $numericEffort = 0.0
        if ([double]::TryParse([string]$task.Effort, [ref]$numericEffort)) {
            $plannedEffort += $numericEffort
        }
    }

    if ([math]::Abs($plannedEffort - $used) -gt 0.001) {
        $Errors.Add(("plan.md Capacity used value '{0}' does not match summed task effort '{1}' for planning status" -f $used, ([math]::Round($plannedEffort, 2))))
    }

    $threshold = 1.0
    if (-not [double]::TryParse([string]$IterationConfig.overcommit_threshold, [ref]$threshold)) {
        $threshold = 1.0
    }

    $allowed = [math]::Round(($total * $threshold), 2)
    if ($used -le $allowed) {
        return
    }

    $excess = [math]::Round(($used - $allowed), 2)
    $reclaimed = 0.0
    $candidateLabels = New-Object System.Collections.Generic.List[string]
    $specPath = Resolve-PlanSpecPath -PlanLines @(
        Get-MarkdownContent -Path (Join-Path -Path $IterationDirectory -ChildPath 'plan.md')
    ) -IterationDirectory $IterationDirectory
    $priorityContext = Get-RequirementPriorityContext -SpecPath $specPath
    $orderedTasks = @(
        $Tasks |
            ForEach-Object {
                $priority = Get-TaskPriorityEvidence -Task $_ -PriorityContext $priorityContext
                $numericEffort = 0.0
                [double]::TryParse([string]$_.Effort, [ref]$numericEffort) | Out-Null
                [pscustomobject]@{
                    Task     = $_
                    Priority = $priority
                    Effort   = $numericEffort
                }
            } |
            Sort-Object `
                @{ Expression = { $_.Priority.Rank }; Descending = $true }, `
                @{ Expression = { $_.Effort }; Descending = $true }, `
                @{ Expression = { [string]$_.Task.Task }; Descending = $false }
    )

    foreach ($candidate in $orderedTasks) {
        $task = $candidate.Task
        $effort = 0.0
        if (-not [double]::TryParse([string]$task.Effort, [ref]$effort) -or $effort -le 0) {
            continue
        }

        $priorityLabel = $candidate.Priority.Label
        $priorityEvidence = $candidate.Priority.Evidence
        $candidateLabels.Add(('{0} [{1}; {2}] ({3} {4})' -f $task.Task, $priorityLabel, $priorityEvidence, $effort, $unit))
        $reclaimed += $effort
        if ($reclaimed -ge $excess) {
            break
        }
    }

    $suggestion = if ($candidateLabels.Count -gt 0) {
        if ($IterationConfig.defer_strategy -eq 'lowest_priority') {
            "Configured defer_strategy is 'lowest_priority'; defer the lowest-priority requirement slices first: $($candidateLabels -join ', ')."
        }
        else {
            "Configured defer_strategy is 'manual'; explicit defer candidates ranked by mapped requirement priority are: $($candidateLabels -join ', ')."
        }
    }
    else {
        'Review task effort and mapped requirement priority, then defer enough lowest-priority work to return within the configured threshold.'
    }

    $Errors.Add(("plan.md is over capacity: planned effort {0} {1} exceeds the allowed {2} {1} (capacity {3} x threshold {4}). {5}" -f $used, $unit, $allowed, $total, $IterationConfig.overcommit_threshold, $suggestion))
}

function Test-IsEarlyPlanningStub {
    param(
        [string[]]$PlanLines,
        [string]$Status,
        [object[]]$Tasks
    )

    if ($Status -ne 'planning' -or $Tasks.Count -gt 0) {
        return $false
    }

    $titleLine = $PlanLines | Select-Object -First 1
    $planText = ($PlanLines -join "`n").ToLowerInvariant()

    return ($titleLine -match '\(stub\)\s*$') -or
        ($planText -match 'pending detailed planning') -or
        ($planText -match 'stub captures the planned scope')
}

<#
.SYNOPSIS
Tests form-vs-meaning parity for pre-review commit gate validation.

.DESCRIPTION
Validates that declared task completion in state.md matches observed committed changes
in git diff. Blocks review boundary advancement when form-vs-meaning gap is detected.

.PARAMETER IterationDirectory
Path to iteration directory (e.g., C:\Projects\my-app\specs\001-user-auth).

.PARAMETER Baseline
Git baseline reference to compare against HEAD (e.g., 'main', commit SHA).
Must be resolvable in the current repository.

.OUTPUTS
PSCustomObject with ValidationResult structure when violation detected, $null otherwise.
Returns error severity when declared >= 1 tasks but git diff is empty.

.NOTES
Feature: F-028 (Review Evidence Integrity)
Contract: specs/028-review-evidence-integrity/contracts/validator-rule-contract.md
RuleID: pre-review-commit-gate
Category: review-evidence-integrity
#>
function Test-PreReviewCommitGate {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]
        [string]$IterationDirectory,

        [Parameter(Mandatory=$true)]
        [string]$ProjectRoot,

        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$PlanLines = @(),

        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$StateLines = @(),
        
        [Parameter(Mandatory=$true)]
        [string]$Baseline
    )
    
    $statePath = Join-Path -Path $IterationDirectory -ChildPath 'state.md'
    if ($StateLines.Count -eq 0) {
        if (-not (Test-Path -LiteralPath $statePath -PathType Leaf)) {
            return $null
        }

        $StateLines = Get-MarkdownContent -Path $statePath
    }

    if ($PlanLines.Count -eq 0) {
        $planPath = Join-Path -Path $IterationDirectory -ChildPath 'plan.md'
        if (Test-Path -LiteralPath $planPath -PathType Leaf) {
            $PlanLines = Get-MarkdownContent -Path $planPath
        }
    }

    $completedTaskCount = Get-DeclaredCompletedTaskCount -PlanLines $PlanLines -StateLines $StateLines
    if ($completedTaskCount -lt 0) {
        $completedTaskCount = 0
    }
    
    $observedFileCount = 0
    try {
        $resolvedBaseline = @(& git -C $ProjectRoot rev-parse --verify "$Baseline" 2>$null)
        if ($LASTEXITCODE -ne 0) {
            return $null
        }
        
        $diffFiles = @(& git -C $ProjectRoot diff --name-only "$Baseline...HEAD" -- 2>$null)
        if ($LASTEXITCODE -eq 0) {
            $observedFileCount = @(
                $diffFiles |
                    ForEach-Object { [string]$_ } |
                    Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
            ).Count
        }
    }
    catch {
        return $null
    }
    
    $parityResult = Test-FormMeaningParity -Declared $completedTaskCount -Observed $observedFileCount
    
    if ($parityResult.Gap -and $parityResult.Severity -eq 'error') {
        $message = "Form-vs-meaning gap detected: iteration artifacts declare $($parityResult.Declared) completed task(s) but git diff $Baseline...HEAD is empty (0 files changed)"
        $remediationHint = "Commit implementation work before review. Verify with ``git diff $Baseline...HEAD --stat``, then rerun validate-governance.ps1 before advancing to review."
        
        return [PSCustomObject]@{
            RuleID = 'pre-review-commit-gate'
            Category = 'review-evidence-integrity'
            Severity = 'error'
            Message = $message
            RemediationHint = $remediationHint
            Evidence = @{
                DeclaredTaskCount = $parityResult.Declared
                CommittedFileCount = $parityResult.Observed
                Baseline = $Baseline
                IterationPath = "file:///$($IterationDirectory -replace '\\', '/')"
            }
        }
    }
    
    # No violation detected
    return $null
}

function Get-SpecrewPlanCrossingState {
    # Feature 203 T023 (i) (B5F-083): whether an iteration folder's plan crossing is the NEXT one waiting for the human's
    # verdict, so a scaffolded folder with no plan.md yet is a normal state. Read through the same enforcement-state reader
    # as feature 206's T034 (Get-SpecrewRecordApprovalState), and to that function's round-2 rule from the start:
    #   'pending'  - the pending crossing derived from the last authorized boundary (Get-SpecrewPendingBoundaryCrossing,
    #                which knows the iteration loop) is the plan crossing itself: after clarify, or after iteration-closeout
    #                for a new iteration. A later boundary still to come, or one already behind, is not pending.
    #   'decided'  - anything else, including a start context about another feature or iteration, or one that cannot be
    #                read: the missing plan.md fails as before. A session that names no iteration can be waiting only on
    #                the feature's newest iteration folder.
    #   'unknown'  - .specrew/start-context.json is absent (it is ignored by git, so CI and a fresh clone have none): the
    #                folder is accepted with a warning naming the file; the local check holds the line where it exists.
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$IterationDirectory
    )

    try { $enforcement = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot } catch { return 'decided' }
    if (-not [bool]$enforcement.Exists) {
        Write-TrustHardeningWarning -Category 'plan-before-approval-unverified' -Detail ("The iteration folder '{0}' has no plan.md and is accepted, but .specrew/start-context.json is absent (it is not committed), so whether its plan crossing is still pending cannot be read here." -f (Split-Path -Leaf $IterationDirectory))
        return 'unknown'
    }

    $iterationName = Split-Path -Leaf $IterationDirectory
    $featureRef = Split-Path -Leaf (Split-Path -Parent (Split-Path -Parent $IterationDirectory))
    $context = $enforcement.Context
    $session = if ($null -ne $context -and $context.Contains('session_state')) { $context['session_state'] } else { $null }
    if ($null -eq $session) { return 'decided' }
    if ((Split-Path -Leaf ([string]$session['feature_ref'])) -cne $featureRef) { return 'decided' }
    $sessionIteration = [string]$session['iteration_number']
    if ([string]::IsNullOrWhiteSpace($sessionIteration)) {
        $iterationsRoot = Split-Path -Parent $IterationDirectory
        $newest = @(Get-ChildItem -LiteralPath $iterationsRoot -Directory -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -match '^\d+$' } | Sort-Object { [int]$_.Name } | Select-Object -Last 1)
        if ($newest.Count -eq 0 -or $newest[0].Name -cne $iterationName) { return 'decided' }
    }
    elseif ($sessionIteration -cne $iterationName) { return 'decided' }

    $effective = $enforcement.EffectiveState
    if ($null -eq $effective) { return 'decided' }
    $crossing = Get-SpecrewPendingBoundaryCrossing -LastAuthorizedBoundary ([string]$effective['last_authorized_boundary']) -WorkingBoundary 'plan'
    if ([bool]$crossing.HasPendingVerdict -and [string]$crossing.PendingToBoundary -ceq 'plan') { return 'pending' }
    return 'decided'
}

function Test-IterationGovernance {
    param(
        [string]$IterationDirectory,
        [string]$ProjectRoot,
        [hashtable]$TeamRoles,
        [bool]$EnforceReviewerCloseout = $false
    )

    $errors = New-Object System.Collections.Generic.List[string]
    $planPath = Join-Path -Path $IterationDirectory -ChildPath 'plan.md'

    if (-not (Test-Path -Path $planPath -PathType Leaf)) {
        # Feature 203 T023 (i) (B5F-083): a folder scaffolded before its plan verdict is not missing its plan; it is
        # accepted with a warning while its plan crossing is the next one pending, and refused as before once it is not.
        $planCrossing = Get-SpecrewPlanCrossingState -ProjectRoot $ProjectRoot -IterationDirectory $IterationDirectory
        if ($planCrossing -ceq 'pending') {
            Write-TrustHardeningWarning -Category 'plan-before-approval' -Detail ("The iteration folder '{0}' has no plan.md yet; its plan crossing is the next one waiting for your verdict, so it is accepted. plan.md is required once that crossing is behind." -f (Split-Path -Leaf $IterationDirectory))
        }
        if ($planCrossing -cin @('pending', 'unknown')) {
            return [pscustomobject]@{
                Path = $IterationDirectory
                Errors = $errors
            }
        }
        $errors.Add('Missing required artifact: plan.md')
        return [pscustomobject]@{
            Path = $IterationDirectory
            Errors = $errors
        }
    }

    $planLines = Get-MarkdownContent -Path $planPath
    foreach ($label in @('Schema', 'Status', 'Capacity', 'Started')) {
        if (Test-IsNullish (Get-MarkdownMetadataValue -Lines $planLines -Label $label)) {
            $errors.Add("plan.md is missing required metadata: $label")
        }
    }

    $status = Get-NormalizedKeyword (Get-MarkdownMetadataValue -Lines $planLines -Label 'Status')
    if ($status -notin $allowedIterationStatuses) {
        $errors.Add("plan.md has invalid iteration status '$status' (expected one of: $($allowedIterationStatuses -join ' | '))")
    }

    $completed = Get-MarkdownMetadataValue -Lines $planLines -Label 'Completed'
    if ($status -eq 'complete' -and (Test-IsNullish $completed)) {
        $errors.Add('Complete iterations must record a Completed date in plan.md')
    }

    $tasks = @(Get-MarkdownSectionTable -Lines $planLines -Heading 'Tasks')
    $isEarlyPlanningStub = Test-IsEarlyPlanningStub -PlanLines $planLines -Status $status -Tasks $tasks

    $capacity = Get-MarkdownMetadataValue -Lines $planLines -Label 'Capacity'
    if (-not $isEarlyPlanningStub -and -not (Test-IsNullish $capacity) -and $capacity -notmatch '^\d+(?:\.\d+)?/\d+(?:\.\d+)?\s+\S+$') {
        $errors.Add("plan.md has invalid Capacity format '$capacity' (expected '<used>/<total> <unit>')")
    }

    if (-not $isEarlyPlanningStub) {
        Test-PlanTaskSet -Tasks $tasks -Errors $errors
        Test-ConcurrencyPlanningPolicy -PlanLines $planLines -Tasks $tasks -Errors $errors
    }

    Test-Phase1QualityEvidence -IterationDirectory $IterationDirectory -PlanLines $planLines -Errors $errors
    Test-Phase2HardeningGate -IterationDirectory $IterationDirectory -ProjectRoot $ProjectRoot -PlanLines $planLines -IterationStatus $status -Errors $errors

    $iterationConfig = Get-IterationConfigForValidation -IterationDirectory $IterationDirectory
    Test-PlanEffortModel -PlanLines $planLines -Capacity $capacity -IterationConfig $iterationConfig -Errors $errors -IterationDirectory $IterationDirectory -ProjectRoot $ProjectRoot
    Test-PlanningCapacity -IterationDirectory $IterationDirectory -Status $status -Capacity $capacity -Tasks $tasks -IterationConfig $iterationConfig -Errors $errors

    # Feature 207 E147: a task's status comes from tasks-progress.yml, the ledger every task writer keeps, when the ledger
    # has the task; the plan's cell decides only for a task the ledger does not have (or when there is no ledger). The
    # plan's table is written at planning and kept by no writer afterwards, and a hand edit of it after the last round
    # voids the review.
    $ledgerStatuses = if (Get-Command -Name 'Get-SpecrewLedgerTaskStatuses' -ErrorAction SilentlyContinue) { Get-SpecrewLedgerTaskStatuses -IterationDirectory $IterationDirectory } else { @{} }
    $taskStatuses = $tasks | ForEach-Object {
        $taskId = ([string]$_.Task).Trim()
        if ($ledgerStatuses.ContainsKey($taskId)) { [string]$ledgerStatuses[$taskId] } else { $_.Status.Trim().ToLowerInvariant() }
    }
    $hasNonTerminalTasks = [bool]($taskStatuses | Where-Object { $_ -notin $terminalTaskStatuses } | Select-Object -First 1)

    $driftPath = Join-Path -Path $IterationDirectory -ChildPath 'drift-log.md'
    $reviewPath = Join-Path -Path $IterationDirectory -ChildPath 'review.md'
    $retroPath = Join-Path -Path $IterationDirectory -ChildPath 'retro.md'
    $statePath = Join-Path -Path $IterationDirectory -ChildPath 'state.md'
    Test-DriftLogClassClosure -DriftPath $driftPath -Errors $errors
    Test-ReviewDiagramsMermaidBlock -IterationDirectory $IterationDirectory -ProjectRoot $ProjectRoot
    $stateLines = @(if (Test-Path -Path $statePath -PathType Leaf) { Get-MarkdownContent -Path $statePath } else { @() })
    $reviewLines = @(if (Test-Path -Path $reviewPath -PathType Leaf) { Get-MarkdownContent -Path $reviewPath } else { @() })
    $retroLines = @(if (Test-Path -Path $retroPath -PathType Leaf) { Get-MarkdownContent -Path $retroPath } else { @() })
    $reviewOverallVerdict = if ($reviewLines.Count -gt 0) {
        Get-NormalizedKeyword (Get-MarkdownMetadataValue -Lines $reviewLines -Label 'Overall Verdict')
    }
    else {
        $null
    }
    $hasAcceptedReview = $reviewOverallVerdict -eq 'accepted'
    $hasReviewArtifact = $reviewLines.Count -gt 0
    $hasRetroArtifact = $retroLines.Count -gt 0
    $hasCompleteEvidence = $status -eq 'complete'
    # FR-008 (T009; maintainer, 2026-11-11): state.md says `abandoned` and records the maintainer's ruling.
    # Not held to the plan-status rule (retro.md exists) or the review-verdict rule; `abandoned` with no
    # recorded ruling still gets both.
    $abandonedByRuling = Test-SpecrewIterationAbandonedByRuling -StatePath $statePath

    # Feature 206 T034 (FR-016, bug list item 39, design D2-a): a record written while its boundary approval is still
    # pending is a normal state, since the phase line moves only at the sync after the verdict. Once that approval is
    # recorded and the line has not moved, the check fails as before.
    if ($hasReviewArtifact -and $status -in @('planning', 'executing')) {
        if ((Get-SpecrewRecordApprovalState -ProjectRoot $ProjectRoot -IterationDirectory $IterationDirectory -Boundary 'review-signoff') -eq 'decided') {
            $errors.Add("plan.md status '$status' is stale: review.md exists, so the iteration must be in reviewing, retro, or complete")
        }
    }

    if ($hasRetroArtifact -and $status -notin @('retro', 'complete') -and -not $abandonedByRuling) {
        if ($status -ne 'reviewing' -or (Get-SpecrewRecordApprovalState -ProjectRoot $ProjectRoot -IterationDirectory $IterationDirectory -Boundary 'retro') -eq 'decided') {
            $errors.Add("plan.md status '$status' is stale: retro.md exists, so the iteration must be in retro or complete")
        }
    }

    Test-GovernanceGateConsistency -PlanLines $planLines -HasCompletionEvidence ($hasAcceptedReview -or $hasCompleteEvidence) -Errors $errors

    $closureEvidenceArtifacts = @{}
    if ($hasReviewArtifact) {
        $closureEvidenceArtifacts['review.md'] = $reviewLines
    }
    if ($hasRetroArtifact) {
        $closureEvidenceArtifacts['retro.md'] = $retroLines
    }
    Test-PlanMetadataEvidenceDrift -ArtifactContents $closureEvidenceArtifacts -PlanStatus $status -PlanCompleted $completed -Errors $errors

    $lifecycleArtifacts = @{
        'plan.md' = $planLines
    }
    if ($stateLines.Count -gt 0) {
        $lifecycleArtifacts['state.md'] = $stateLines
    }
    if ($hasReviewArtifact) {
        $lifecycleArtifacts['review.md'] = $reviewLines
    }
    if ($hasRetroArtifact) {
        $lifecycleArtifacts['retro.md'] = $retroLines
    }

    Test-LifecycleNarrative -ArtifactContents $lifecycleArtifacts -HasReviewArtifact $hasReviewArtifact -HasRetroArtifact $hasRetroArtifact -HasCompleteEvidence $hasCompleteEvidence -Errors $errors

    $signOffArtifacts = @{
        'plan.md' = $planLines
    }
    if ($hasReviewArtifact) {
        $signOffArtifacts['review.md'] = $reviewLines
    }
    if ($hasRetroArtifact) {
        $signOffArtifacts['retro.md'] = $retroLines
    }

    Test-SignOffRoleNaming -ArtifactContents $signOffArtifacts -TeamRoles $TeamRoles -Errors $errors
    if ($stateLines.Count -gt 0) {
        Test-IterationCloseoutEvidence -IterationDirectory $IterationDirectory -ProjectRoot $ProjectRoot -StateLines $stateLines -Errors $errors
    }

    switch ($status) {
        'executing' {
            Test-StateArtifact -IterationDirectory $IterationDirectory -ProjectRoot $ProjectRoot -Errors $errors
        }
        'reviewing' {
            Test-StateArtifact -IterationDirectory $IterationDirectory -ProjectRoot $ProjectRoot -Errors $errors
            if (-not (Test-Path -Path $driftPath -PathType Leaf)) {
                $errors.Add('Reviewing iterations require drift-log.md before review can start')
            }
            if ($hasNonTerminalTasks) {
                $errors.Add('Reviewing iterations require all tasks to be in terminal states')
            }
            
            # F-028: Pre-review commit gate - validate form-vs-meaning parity
            if ($stateLines.Count -gt 0) {
                $baselineRef = Get-MarkdownMetadataValue -Lines $stateLines -Label 'Baseline Ref'
                if (-not [string]::IsNullOrWhiteSpace($baselineRef)) {
                    $preReviewGateResult = Test-PreReviewCommitGate -IterationDirectory $IterationDirectory -ProjectRoot $ProjectRoot -PlanLines $planLines -StateLines $stateLines -Baseline $baselineRef
                    if ($null -ne $preReviewGateResult -and $preReviewGateResult.Severity -eq 'error') {
                        $errors.Add("[$($preReviewGateResult.Category)] $($preReviewGateResult.Message)`n    Remediation: $($preReviewGateResult.RemediationHint)")
                    }
                }
            }
            
            Test-ReviewArtifact -ReviewPath $reviewPath -ProjectRoot $ProjectRoot -IterationDirectory $IterationDirectory -IterationStatus $status -PlanTasks $tasks -Errors $errors -LedgerStatuses $ledgerStatuses
        }
        'retro' {
            Test-StateArtifact -IterationDirectory $IterationDirectory -ProjectRoot $ProjectRoot -Errors $errors
            if (-not (Test-Path -Path $driftPath -PathType Leaf)) {
                $errors.Add('Retro iterations require drift-log.md')
            }
            if ($hasNonTerminalTasks) {
                $errors.Add('Retro iterations require all tasks to be in terminal states')
            }
            Test-ReviewArtifact -ReviewPath $reviewPath -ProjectRoot $ProjectRoot -IterationDirectory $IterationDirectory -IterationStatus $status -PlanTasks $tasks -Errors $errors -LedgerStatuses $ledgerStatuses -RequireAcceptedVerdict:(-not $abandonedByRuling)
            Test-ReviewerCloseoutArtifacts -IterationDirectory $IterationDirectory -ProjectRoot $ProjectRoot -StateLines $stateLines -EnforceReviewerCloseout $EnforceReviewerCloseout -Errors $errors
        }
        'complete' {
            Test-StateArtifact -IterationDirectory $IterationDirectory -ProjectRoot $ProjectRoot -Errors $errors
            if (-not (Test-Path -Path $driftPath -PathType Leaf)) {
                $errors.Add('Complete iterations require drift-log.md')
            }
            if ($hasNonTerminalTasks) {
                $errors.Add('Complete iterations require all tasks to be in terminal states')
            }
            Test-ReviewArtifact -ReviewPath $reviewPath -ProjectRoot $ProjectRoot -IterationDirectory $IterationDirectory -IterationStatus $status -PlanTasks $tasks -Errors $errors -LedgerStatuses $ledgerStatuses -RequireAcceptedVerdict:(-not $abandonedByRuling)
            Test-RetroArtifact -RetroPath $retroPath -Errors $errors
            Test-ReviewerCloseoutArtifacts -IterationDirectory $IterationDirectory -ProjectRoot $ProjectRoot -StateLines $stateLines -EnforceReviewerCloseout $EnforceReviewerCloseout -Errors $errors
        }
        'abandoned' {
            Test-StateArtifact -IterationDirectory $IterationDirectory -ProjectRoot $ProjectRoot -Errors $errors
            if (-not (Test-Path -Path $statePath -PathType Leaf)) {
                $errors.Add('Abandoned iterations require state.md with explicit reason')
            }
            else {
                $stateLines = Get-MarkdownContent -Path $statePath
                $stateText = ($stateLines -join "`n").ToLowerInvariant()
                if ($stateText -notmatch 'reason' -and $stateText -notmatch 'abandon') {
                    $errors.Add('Abandoned iterations must record an explicit abandonment reason in state.md')
                }
            }
        }
    }

    # Reviewer-regression governance validation (spec 008)
    $ledgerValidation = Test-ReviewerRegressionLedgerInvariants -ProjectRoot $ProjectRoot
    if (-not $ledgerValidation.Pass) {
        $ledgerValidation.Issues | ForEach-Object { $errors.Add($_) }
    }
    
    $stateMirrorValidation = Test-ReviewerRegressionStateMirrorConsistency -IterationDirectory $IterationDirectory -ProjectRoot $ProjectRoot
    if (-not $stateMirrorValidation.Pass) {
        $stateMirrorValidation.Issues | ForEach-Object { $errors.Add($_) }
    }
    
    $decisionsValidation = Test-ReviewerRegressionDecisionsEntries -ProjectRoot $ProjectRoot
    if (-not $decisionsValidation.Pass) {
        $decisionsValidation.Issues | ForEach-Object { $errors.Add($_) }
    }

    return [pscustomobject]@{
        Path = $IterationDirectory
        Errors = $errors
    }
}

function Get-ReviewerCloseoutEnforcementMap {
    param(
        [string[]]$Targets,
        [bool]$ExplicitTargetsProvided,
        [AllowNull()][string]$RequiredSinceIteration
    )

    $enforcementMap = @{}
    if (@($Targets).Count -eq 0) {
        return $enforcementMap
    }

    if ($ExplicitTargetsProvided) {
        foreach ($target in $Targets) {
            if (Test-IterationMeetsCloseoutCutoff -IterationDirectory $target -RequiredSinceIteration $RequiredSinceIteration) {
                $enforcementMap[$target] = $true
            }
        }

        return $enforcementMap
    }

    $groupedTargets = @{}
    foreach ($target in $Targets) {
        $featureDirectory = Split-Path -Parent (Split-Path -Parent $target)
        if (-not $groupedTargets.ContainsKey($featureDirectory)) {
            $groupedTargets[$featureDirectory] = New-Object System.Collections.Generic.List[string]
        }

        $null = $groupedTargets[$featureDirectory].Add($target)
    }

    foreach ($featureDirectory in $groupedTargets.Keys) {
        $latestTarget = $groupedTargets[$featureDirectory] |
            Sort-Object { [System.IO.Path]::GetFileName($_) } -Descending |
            Select-Object -First 1

        if (-not [string]::IsNullOrWhiteSpace($latestTarget) -and (Test-IterationMeetsCloseoutCutoff -IterationDirectory $latestTarget -RequiredSinceIteration $RequiredSinceIteration)) {
            $enforcementMap[$latestTarget] = $true
        }
    }

    return $enforcementMap
}

function Add-ApprovalReuseValidationErrors {
    param(
        [AllowEmptyCollection()]
        [string[]]$Targets,
        [string]$ProjectRoot,
        [hashtable]$ResultMap
    )

    if (@($Targets).Count -eq 0) {
        return
    }

    $groupedTargets = @{}
    foreach ($target in @($Targets | Where-Object { Test-IterationRequiresCanonicalStateSchema -IterationDirectory $_ })) {
        $featureDirectory = Split-Path -Parent (Split-Path -Parent $target)
        if (-not $groupedTargets.ContainsKey($featureDirectory)) {
            $groupedTargets[$featureDirectory] = New-Object System.Collections.Generic.List[string]
        }

        $null = $groupedTargets[$featureDirectory].Add($target)
    }

    foreach ($featureDirectory in $groupedTargets.Keys) {
        $featureTargets = @($groupedTargets[$featureDirectory])
        if ($featureTargets.Count -lt 2) {
            continue
        }

        $recordsByTarget = @{}
        foreach ($target in $featureTargets) {
            $recordsByTarget[$target] = @(Get-ImplementationApprovalEvidenceRecords -IterationDirectory $target -ProjectRoot $ProjectRoot)
        }

        $seenPairs = @{}
        for ($leftIndex = 0; $leftIndex -lt $featureTargets.Count; $leftIndex++) {
            for ($rightIndex = $leftIndex + 1; $rightIndex -lt $featureTargets.Count; $rightIndex++) {
                $leftTarget = $featureTargets[$leftIndex]
                $rightTarget = $featureTargets[$rightIndex]

                foreach ($leftRecord in $recordsByTarget[$leftTarget]) {
                    foreach ($rightRecord in $recordsByTarget[$rightTarget]) {
                        if ([string]::IsNullOrWhiteSpace($leftRecord.NormalizedText) -or $leftRecord.NormalizedText -cne $rightRecord.NormalizedText) {
                            continue
                        }

                        if ([bool]$leftRecord.BlanketScopeDeclared -or [bool]$rightRecord.BlanketScopeDeclared) {
                            continue
                        }

                        $pairKey = '{0}|{1}|{2}|{3}' -f $leftRecord.RelativeArtifactPath, $rightRecord.RelativeArtifactPath, $leftRecord.NormalizedText, $leftRecord.Heading
                        if ($seenPairs.ContainsKey($pairKey)) {
                            continue
                        }

                        $seenPairs[$pairKey] = $true
                        $leftErrors = $ResultMap[$leftTarget].Errors
                        $rightErrors = $ResultMap[$rightTarget].Errors
                        $leftIterationPath = Convert-ToRepoMarkdownPath -ProjectRoot $ProjectRoot -TargetPath $leftTarget
                        $rightIterationPath = Convert-ToRepoMarkdownPath -ProjectRoot $ProjectRoot -TargetPath $rightTarget
                        $quoteText = $leftRecord.NormalizedText
                        $remediationHint = 'Use iteration-specific implementation approval evidence, or explicitly declare a blanket multi-iteration authorization scope in the approval block.'

                        Add-RepoStructuredValidationFailure -Errors $leftErrors -ProjectRoot $ProjectRoot -TargetPath $leftRecord.ArtifactPath -LineNumber $leftRecord.LineNumber -Category 'approval-reuse' -Message ("Implementation approval evidence in {0} reuses the normalized quote from {1}: ""{2}""" -f $leftIterationPath, $rightRecord.RelativeArtifactPath, $quoteText) -RemediationHint $remediationHint
                        Add-RepoStructuredValidationFailure -Errors $rightErrors -ProjectRoot $ProjectRoot -TargetPath $rightRecord.ArtifactPath -LineNumber $rightRecord.LineNumber -Category 'approval-reuse' -Message ("Implementation approval evidence in {0} reuses the normalized quote from {1}: ""{2}""" -f $rightIterationPath, $leftRecord.RelativeArtifactPath, $quoteText) -RemediationHint $remediationHint
                    }
                }
            }
        }
    }
}

function Get-InteractionModelIterationContextFromPath {
    param([AllowNull()][string]$IterationDirectory)

    if ([string]::IsNullOrWhiteSpace($IterationDirectory)) {
        return $null
    }

    $normalizedPath = [System.IO.Path]::GetFullPath($IterationDirectory)
    $match = [regex]::Match($normalizedPath, '[\\/]specs[\\/](?<feature>\d+)-[^\\/]+[\\/]iterations[\\/](?<iteration>\d+)$')
    if (-not $match.Success) {
        return $null
    }

    return [pscustomobject]@{
        FeatureNumber = [int]$match.Groups['feature'].Value
        IterationNumber = [int]$match.Groups['iteration'].Value
    }
}

function Get-InteractionModelGitBoundaryCommits {
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    $rawLog = @(git -C $ProjectRoot --no-pager log --reverse --format='%H%x09%cI%x09%s' 2>$null)
    $records = New-Object System.Collections.Generic.List[object]
    foreach ($line in $rawLog) {
        if ([string]::IsNullOrWhiteSpace($line)) {
            continue
        }

        $parts = $line -split "`t", 3
        if ($parts.Count -lt 3) {
            continue
        }

        $boundaryMatch = Get-InteractionModelBoundaryCommitMatch -Subject $parts[2]
        if ($null -eq $boundaryMatch) {
            continue
        }

        $committedAt = $null
        try {
            $committedAt = [DateTimeOffset]::Parse($parts[1])
        }
        catch {
            continue
        }

        $records.Add([pscustomobject]@{
                CommitHash      = $parts[0]
                CommittedAt     = $committedAt
                Boundary        = $boundaryMatch.Boundary
                FeatureNumber   = $boundaryMatch.FeatureNumber
                IterationNumber = $boundaryMatch.IterationNumber
                Subject         = $boundaryMatch.Subject
            }) | Out-Null
    }

    return $records.ToArray()
}

function Add-InteractionModelValidationErrors {
    param(
        [AllowEmptyCollection()]
        [Parameter(Mandatory = $true)][string[]]$Targets,
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][hashtable]$ResultMap
    )

    if (@($Targets).Count -eq 0) {
        return
    }

    $boundaryCommits = @(Get-InteractionModelGitBoundaryCommits -ProjectRoot $ProjectRoot)
    foreach ($target in $Targets) {
        if (-not $ResultMap.ContainsKey($target)) {
            continue
        }

        $context = Get-InteractionModelIterationContextFromPath -IterationDirectory $target
        if ($null -eq $context -or $context.FeatureNumber -lt 16) {
            continue
        }

        $errors = $ResultMap[$target].Errors
        $authorizationEntries = @(Get-InteractionModelAuthorizationEntries -ProjectRoot $ProjectRoot -FeatureNumber $context.FeatureNumber -IterationNumber $context.IterationNumber)
        foreach ($entry in $authorizationEntries) {
            $missingFields = New-Object System.Collections.Generic.List[string]
            foreach ($requiredField in @('DecisionId', 'Type', 'Boundary', 'ApprovingHuman', 'RecordedAt', 'CommitReference', 'AuthorizationText')) {
                $value = [string]$entry.$requiredField
                if ([string]::IsNullOrWhiteSpace($value)) {
                    $missingFields.Add($requiredField) | Out-Null
                }
            }

            if ($missingFields.Count -gt 0) {
                Add-RepoStructuredValidationFailure -Errors $errors -ProjectRoot $ProjectRoot -TargetPath (Get-DecisionsLedgerPath -ProjectRoot $ProjectRoot) -LineNumber $null -Category 'authorization-record-shape' -Message ("Authorization entry '{0}' is missing required field(s): {1}" -f $entry.Title, ($missingFields -join ', ')) -RemediationHint 'Record Decision ID, Type, Boundary, Approving Human, Recorded At, Commit Reference, and Authorization Text on every authorization entry.'
            }

            if (-not (Test-SpecrewLedgerValueIn -Value $entry.Type -Set @('authorization', 'sign-off'))) {
                Add-RepoStructuredValidationFailure -Errors $errors -ProjectRoot $ProjectRoot -TargetPath (Get-DecisionsLedgerPath -ProjectRoot $ProjectRoot) -LineNumber $null -Category 'authorization-record-shape' -Message ("Authorization entry '{0}' uses invalid Type '{1}'" -f $entry.Title, $entry.Type) -RemediationHint 'Use Type authorization or sign-off for Feature 016 boundary approvals.'
            }

            if ([string]$entry.RecordedAt -notmatch '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$') {
                Add-RepoStructuredValidationFailure -Errors $errors -ProjectRoot $ProjectRoot -TargetPath (Get-DecisionsLedgerPath -ProjectRoot $ProjectRoot) -LineNumber $null -Category 'authorization-record-shape' -Message ("Authorization entry '{0}' uses non-canonical Recorded At '{1}'" -f $entry.Title, $entry.RecordedAt) -RemediationHint 'Use UTC ISO 8601 seconds precision (YYYY-MM-DDTHH:MM:SSZ) for Feature 016 authorization entries.'
            }

            $normalizedBoundary = Normalize-InteractionModelBoundaryName -Boundary $entry.Boundary
            if ([string]$entry.Boundary -match '[,;/]' -or ([string]$entry.Boundary -match '\band\b' -and -not (Test-SpecrewLedgerValueEquals -Value $normalizedBoundary -Expected 'hardening-gate-and-implementation-auth'))) {
                Add-RepoStructuredValidationFailure -Errors $errors -ProjectRoot $ProjectRoot -TargetPath (Get-DecisionsLedgerPath -ProjectRoot $ProjectRoot) -LineNumber $null -Category 'authorization-record-shape' -Message ("Authorization entry '{0}' records multiple boundaries in one entry: '{1}'" -f $entry.Title, $entry.Boundary) -RemediationHint 'Record one boundary per authorization entry and split paired hardening-gate + implementation authorization into two entries.'
            }
            elseif (-not (Test-SpecrewLedgerValueIn -Value $normalizedBoundary -Set @('planning', 'hardening-gate-and-implementation-auth', 'hardening-gate-signoff', 'implementation', 'review-boundary', 'review-verdict-signoff', 'retro-boundary', 'iteration-closeout', 'feature-closeout'))) {
                Add-RepoStructuredValidationFailure -Errors $errors -ProjectRoot $ProjectRoot -TargetPath (Get-DecisionsLedgerPath -ProjectRoot $ProjectRoot) -LineNumber $null -Category 'authorization-record-shape' -Message ("Authorization entry '{0}' uses unknown Boundary '{1}'" -f $entry.Title, $entry.Boundary) -RemediationHint 'Use the canonical boundary names from Feature 016.'
            }
        }

        $seenAuthorizationTexts = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($entry in $authorizationEntries) {
            $normalizedText = if ([string]::IsNullOrWhiteSpace([string]$entry.AuthorizationText)) {
                ''
            }
            else {
                (([string]$entry.AuthorizationText -replace '(?m)^\s*>\s?', '' -replace '\s+', ' ').Trim().ToLowerInvariant())
            }

            if ([string]::IsNullOrWhiteSpace($normalizedText) -or -not $seenAuthorizationTexts.Add($normalizedText)) {
                continue
            }

            if ($normalizedText -notmatch '(?i)hardening-gate|hardening gate' -or $normalizedText -notmatch '(?i)implement(?:ation)?') {
                continue
            }

            $matchingEntries = @(
                $authorizationEntries |
                    Where-Object {
                        $candidateText = if ([string]::IsNullOrWhiteSpace([string]$_.AuthorizationText)) {
                            ''
                        }
                        else {
                            (([string]$_.AuthorizationText -replace '(?m)^\s*>\s?', '' -replace '\s+', ' ').Trim().ToLowerInvariant())
                        }

                        $candidateText -eq $normalizedText
                    }
            )
            $groupBoundaries = @($matchingEntries | ForEach-Object { Normalize-InteractionModelBoundaryName -Boundary $_.Boundary })
            Write-Verbose "[DEBUG] Paired-auth check: Found $($matchingEntries.Count) matching entries with boundaries: $($groupBoundaries -join ', ')"
            Write-Verbose "[DEBUG] Has hardening-gate-signoff: $($groupBoundaries -contains 'hardening-gate-signoff')"
            Write-Verbose "[DEBUG] Has implementation: $($groupBoundaries -contains 'implementation')"
            
            # Only flag as paired-auth issue if the text appears to be authorizing (not just mentioning) both boundaries
            # Heuristic: if we found entries for this text, at least one must be hardening-gate-signoff or implementation
            # AND the group must have < 2 distinct boundaries when it should have both
            $hasCoreAuthBoundary = ($groupBoundaries -contains 'hardening-gate-signoff') -or ($groupBoundaries -contains 'implementation')
            if (-not $hasCoreAuthBoundary) {
                Write-Verbose "[DEBUG] Skipping paired-auth check for authorization text that mentions both boundaries but isn't authorizing either"
                continue
            }
            
            if ($groupBoundaries -notcontains 'hardening-gate-signoff' -or $groupBoundaries -notcontains 'implementation' -or $matchingEntries.Count -lt 2) {
                Add-RepoStructuredValidationFailure -Errors $errors -ProjectRoot $ProjectRoot -TargetPath (Get-DecisionsLedgerPath -ProjectRoot $ProjectRoot) -LineNumber $null -Category 'authorization-record-shape' -Message 'A paired hardening-gate sign-off + implementation authorization paste was not expanded into two distinct entries.' -RemediationHint 'Create separate hardening-gate-signoff and implementation authorization records that preserve the same authorization text.'
            }
        }

        $iterationBoundaryCommits = @(
            $boundaryCommits |
                Where-Object {
                    $_.FeatureNumber -eq $context.FeatureNumber -and
                    $_.IterationNumber -eq $context.IterationNumber
                }
        )

        if ($iterationBoundaryCommits.Count -eq 0) {
            continue
        }

        foreach ($boundaryCommit in $iterationBoundaryCommits) {
            $normalizedBoundary = Normalize-InteractionModelBoundaryName -Boundary $boundaryCommit.Boundary
            
            # The 'hardening-gate-and-implementation-auth' boundary is a bookkeeping commit that RECORDS authorizations
            # rather than a boundary that requires its own authorization. Skip it.
            if (Test-SpecrewLedgerValueEquals -Value $normalizedBoundary -Expected 'hardening-gate-and-implementation-auth') {
                Write-Verbose "[DEBUG] Skipping hardening-gate-and-implementation-auth boundary commit (bookkeeping boundary)"
                continue
            }
            
            Write-Verbose "[DEBUG] Checking boundary commit: subject='$($boundaryCommit.Subject)' hash='$($boundaryCommit.CommitHash)' boundary='$normalizedBoundary'"
            $matchingAuthorization = @(
                $authorizationEntries |
                    Where-Object {
                        $entryCommitRef = [string]$_.CommitReference
                        # Feature 207 E210 (reopened after round 12): the commit reference and the boundary compare ordinally.
                        if ([string]::IsNullOrWhiteSpace($entryCommitRef) -or (Test-SpecrewLedgerValueEquals -Value $entryCommitRef.Trim() -Expected 'pending')) {
                            return $false
                        }

                        $entryNormalizedBoundary = Normalize-InteractionModelBoundaryName -Boundary $_.Boundary
                        $trimmedEntryRef = $entryCommitRef.Trim()
                        $fullHashMatch = Test-SpecrewLedgerValueEquals -Value $trimmedEntryRef -Expected ([string]$boundaryCommit.CommitHash)
                        $shortHashMatch = $boundaryCommit.CommitHash.StartsWith($trimmedEntryRef, [System.StringComparison]::OrdinalIgnoreCase)
                        
                        $hashMatch = $fullHashMatch -or $shortHashMatch
                        $boundaryMatch = Test-SpecrewLedgerValueEquals -Value $entryNormalizedBoundary -Expected $normalizedBoundary
                        $humanNonNull = -not (Test-IsNullish ([string]$_.ApprovingHuman))
                        
                        if ($hashMatch -and $boundaryMatch -and $humanNonNull) {
                            Write-Verbose "[DEBUG]   ✓ MATCHED: entry boundary='$entryNormalizedBoundary' ref='$trimmedEntryRef' human='$($_.ApprovingHuman)'"
                        }
                        
                        $hashMatch -and $boundaryMatch -and $humanNonNull
                    }
            )

            if ($matchingAuthorization.Count -eq 0) {
                Add-RepoStructuredValidationFailure -Errors $errors -ProjectRoot $ProjectRoot -TargetPath (Join-Path $target 'state.md') -LineNumber $null -Category 'bundled-boundary-advance' -Message ("Boundary commit '{0}' (hash {1}) for Feature {2:d3} iteration {3:d3} was recorded without a matching authorization entry in .squad\decisions.md whose Commit Reference equals or starts with that hash and whose Approving Human is non-null." -f $boundaryCommit.Subject, $boundaryCommit.CommitHash, $context.FeatureNumber, $context.IterationNumber) -RemediationHint 'Record a human authorization whose Commit Reference matches this boundary commit hash (full or short form); one authorization advances at most one boundary.'
            }
        }
    }
}

function Invoke-InteractionModelResponseValidation {
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [AllowEmptyString()][string]$ResponseText,
        [string[]]$IterationTargets,
        [string]$BoundaryName,
        [string]$ResponseScope,
        [string]$BarePathBoundaryHandoffSeverity
    )

    $validatorScript = Join-Path (Split-Path -Parent $PSScriptRoot) 'validators\handoff-governance-validator.ps1'
    if (-not (Test-Path -LiteralPath $validatorScript -PathType Leaf)) {
        throw "Missing handoff governance validator '$validatorScript'."
    }

    $validatorArgs = @{
        ResponseText = $ResponseText
        ProjectRoot  = $ProjectRoot
        ResponseScope = $ResponseScope
    }

    if ($IterationTargets.Count -gt 0) {
        $validatorArgs['IterationPath'] = $IterationTargets[0]
    }

    if (-not [string]::IsNullOrWhiteSpace($BoundaryName)) {
        $validatorArgs['BoundaryName'] = $BoundaryName
    }

    if (-not [string]::IsNullOrWhiteSpace($BarePathBoundaryHandoffSeverity)) {
        $validatorArgs['BarePathBoundaryHandoffSeverity'] = $BarePathBoundaryHandoffSeverity
    }

    $validatorOutput = @(& $validatorScript @validatorArgs 2>&1)
    foreach ($line in $validatorOutput) {
        Write-Host $line
    }
    return [int]$LASTEXITCODE
}

try {
    $resolvedProjectPath = (Resolve-Path -Path (Resolve-ProjectPath -Path $ProjectPath)).Path
    if ($FullRun -and $ChangedOnly) {
        throw '-FullRun and -ChangedOnly are mutually exclusive. Use -FullRun for a deliberate full-repo run or -ChangedOnly for explicit changed-only scope.'
    }

    if (-not [string]::IsNullOrWhiteSpace($ResponseText)) {
        $responseValidationExitCode = Invoke-InteractionModelResponseValidation -ProjectRoot $resolvedProjectPath -ResponseText $ResponseText -IterationTargets @() -BoundaryName $BoundaryName -ResponseScope $ResponseScope -BarePathBoundaryHandoffSeverity $BarePathBoundaryHandoffSeverity
        Write-ValidatorSummaryAndExit -ProjectRoot $resolvedProjectPath -ExitCode $responseValidationExitCode -HardWarnings $(if ($responseValidationExitCode -eq 0) { 0 } else { 1 }) -FailureRule 'response-validation'
    }

    # Proposal 086 Pillar 5: repetition detector. Log the invocation; if the
    # last 2 invocations have the same (target_hash, code_hash), this is the 3rd
    # consecutive run against unchanged code — emit a diagnostic warning.
    # Wrapped in try/catch so the detector never blocks validation (FR-005).
    # Per Copilot review PR #695: target signature normalizes each IterationPath
    # to its absolute resolved form (when the file exists) so different relative
    # vs absolute spellings for the same iteration hash identically.
    try {
        $detectorTargetSig = if ($null -ne $IterationPath -and @($IterationPath | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) }).Count -gt 0) {
            $normalized = foreach ($p in $IterationPath) {
                if ([string]::IsNullOrWhiteSpace([string]$p)) { continue }
                try {
                    $resolved = (Resolve-Path -LiteralPath $p -ErrorAction Stop).Path
                    $resolved.Replace('\', '/').ToLowerInvariant()
                }
                catch {
                    ([string]$p).Replace('\', '/').ToLowerInvariant()
                }
            }
            (@($normalized) | Sort-Object) -join '|'
        } else { '<all>' }
        $detectorTargetHash = [System.BitConverter]::ToString(
            [System.Security.Cryptography.SHA256]::Create().ComputeHash(
                [System.Text.Encoding]::UTF8.GetBytes($detectorTargetSig)
            )
        ).Replace('-', '').ToLowerInvariant()
        $detectorCodeHash = Get-ValidatorCodeHash -ProjectRoot $resolvedProjectPath
        if (-not [string]::IsNullOrWhiteSpace($detectorCodeHash)) {
            $repetitionCount = Test-SpecrewCommandRepetition -ProjectRoot $resolvedProjectPath -TargetHash $detectorTargetHash -CodeHash $detectorCodeHash
            if ($repetitionCount -ge 2) {
                Write-Host ("[validator-repetition-warning] Detected {0}-consecutive invocation against unchanged code (target_hash={1}). Cache served prior runs; re-running is unlikely to surface new findings. To force fresh validation: -NoCacheRead." -f ($repetitionCount + 1), $detectorTargetHash.Substring(0, 8))
            }
            Add-SpecrewCommandInvocation -ProjectRoot $resolvedProjectPath -Command 'validate-governance.ps1' -TargetHash $detectorTargetHash -CodeHash $detectorCodeHash
        }
    }
    catch {
        # Detector failure must not block validation (FR-005)
    }

    # Proposal 085: -RebuildClosedIndex is a special early-exit mode. Walks every
    # specs/<feature>/iterations/<iter>/state.md and adds to .specrew/closed-iterations.yml each iteration
    # the canonical definition reads as closed by its state.md (FR-008a: Iteration Status complete, abandoned
    # with the maintainer's ruling recorded in its Disposition section (T026), or a status that claims closure in an
    # affirmative form; never a frozen entry, never the old state.md text heuristic). An abandoned iteration with no
    # recorded ruling is open, and is not indexed: an entry would make it closed for good. Use after the index is
    # deleted or appears incomplete.
    # The index is append-only: every existing entry is kept as it is, with its
    # closed_at and any closeout stamp, so a rebuild never turns a closed iteration open. New entries carry no
    # stamp: closed_at is the rebuild time, not a closure time.
    #
    # Per Copilot review on PR #661: the rebuild must hold the same file lock that
    # Add-SpecrewClosedIterationEntry uses, otherwise a concurrent iteration-closeout
    # append could be lost. Acquire the lock once, walk state.md files, build the
    # complete YAML in memory, write atomically. No nested locking.
    if ($RebuildClosedIndex) {
        $indexPath = Get-SpecrewClosedIterationIndexPath -ProjectRoot $resolvedProjectPath
        $indexDir = Split-Path -Parent $indexPath
        if (-not (Test-Path -LiteralPath $indexDir -PathType Container)) {
            $null = New-Item -ItemType Directory -Path $indexDir -Force
        }
        $specsRoot = Join-Path -Path $resolvedProjectPath -ChildPath 'specs'
        $stateFiles = if (Test-Path -LiteralPath $specsRoot -PathType Container) {
            Get-ChildItem -Path $specsRoot -Filter 'state.md' -Recurse -File -ErrorAction SilentlyContinue
        }
        else { @() }

        # Build entries in memory (read-only state.md walk; no lock needed for reads).
        $frozenKeys = @(Get-SpecrewLegacyFrozenIterationKeys -ProjectRoot $resolvedProjectPath)
        $rebuildClosedAt = Get-Date -AsUTC -Format 'yyyy-MM-ddTHH:mm:ssZ'
        $entries = New-Object System.Collections.Generic.List[hashtable]
        foreach ($sf in $stateFiles) {
            $normalizedStatePath = $sf.FullName -replace '\\', '/'
            if ($normalizedStatePath -notmatch 'specs/([^/]+)/iterations/([^/]+)/state\.md$') { continue }
            $entryFeature = $Matches[1]
            $entryIteration = Normalize-SpecrewIterationNumber -IterationNumber $Matches[2]
            if ($frozenKeys -contains ('{0}/{1}' -f $entryFeature, $entryIteration)) { continue }
            $entryStatus = Get-SpecrewIterationStatusValue -StatePath $sf.FullName
            if (($entryStatus -notin @('complete', 'abandoned')) -and -not (Test-SpecrewClosureClaimStatus -IterationStatus $entryStatus)) { continue }
            if ($entryStatus -eq 'abandoned' -and -not (Test-SpecrewIterationRulingRecorded -StatePath $sf.FullName)) { continue }
            $null = $entries.Add(@{
                feature   = $entryFeature
                iteration = $entryIteration
                closed_at = $rebuildClosedAt
            })
        }

        # Acquire the same file lock Add-SpecrewClosedIterationEntry uses, then
        # write the complete YAML in one atomic operation. No interleaving possible.
        Invoke-WithFileLock -Path $indexPath -ScriptBlock {
            # Every existing entry is kept first, unchanged (FR-008: a closeout stamp is the durable record of a
            # real closure; an unstamped entry is still what makes its iteration closed today). Then each
            # iteration the walk selected that the index does not hold yet.
            $existingIndex = Get-SpecrewClosedIterationIndex -ProjectRoot $resolvedProjectPath
            $written = @{}
            $indexedCount = 0
            $lines = @(
                '# Specrew closed-iteration index (Proposal 085).',
                '# Append-only. Append at iteration-closeout boundary via Add-SpecrewClosedIterationEntry.',
                '# Regenerate from state.md walk via: validate-governance.ps1 -RebuildClosedIndex',
                'closed:'
            )
            foreach ($key in @($existingIndex.Keys | Sort-Object)) {
                $kept = $existingIndex[$key]
                $slash = $key.LastIndexOf('/')
                $written[$key] = $true
                $indexedCount++
                $lines += "  - feature: $($key.Substring(0, $slash))"
                $lines += "    iteration: $($key.Substring($slash + 1))"
                $keptClosedAt = if ($kept -is [System.Collections.IDictionary] -and $kept.Contains('closed_at')) { [string]$kept['closed_at'] } else { '' }
                $lines += "    closed_at: $(if ([string]::IsNullOrWhiteSpace($keptClosedAt)) { $rebuildClosedAt } else { $keptClosedAt })"
                if ($kept -is [System.Collections.IDictionary] -and $kept.Contains('closed_at_source') -and [string]$kept['closed_at_source'] -eq 'closeout' -and -not [string]::IsNullOrWhiteSpace($keptClosedAt)) {
                    $lines += '    closed_at_source: closeout'
                }
            }
            foreach ($e in $entries) {
                $key = '{0}/{1}' -f $e.feature, $e.iteration
                if ($written.ContainsKey($key)) { continue }
                $written[$key] = $true
                $indexedCount++
                $lines += "  - feature: $($e.feature)"
                $lines += "    iteration: $($e.iteration)"
                $lines += "    closed_at: $($e.closed_at)"
            }
            $combined = $lines -join [Environment]::NewLine
            Set-Content -LiteralPath $indexPath -Value $combined -Encoding UTF8
            $script:RebuildIndexedCount = $indexedCount
        }

        Write-Host ("[closed-iteration-index] rebuilt: {0} closed iterations indexed at {1}" -f $script:RebuildIndexedCount, $indexPath)
        exit 0
    }

    $explicitIterationPathsProvided = ($null -ne $IterationPath) -and @(
        $IterationPath | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) }
    ).Count -gt 0
    $targets = @()
    $validatorScoped = $false
    $scopeChangedIterations = $null
    $scopeFallbackVerboseMessage = $null
    $currentBranch = Get-GitCurrentBranchName -ProjectRoot $resolvedProjectPath

    if ($explicitIterationPathsProvided) {
        $targets = @(Resolve-IterationTarget -ResolvedProjectPath $resolvedProjectPath -ExplicitIterationPaths $IterationPath)
        $validatorScoped = $true
        $scopeBanner = Get-ValidatorScopeBanner -Mode 'explicit-targets' -IterationCount $targets.Count
    }
    elseif ($FullRun) {
        $targets = @(Resolve-IterationTarget -ResolvedProjectPath $resolvedProjectPath -ExplicitIterationPaths $IterationPath)
        $scopeBanner = Get-ValidatorScopeBanner -Mode 'full-repo' -IterationCount $targets.Count -Reason '-FullRun override' -CurrentBranch $currentBranch
    }
    elseif ($ChangedOnly) {
        $scopeChangedIterations = Get-ChangedIterations -ProjectRoot $resolvedProjectPath
        if ($scopeChangedIterations.UseScopedTargets) {
            $targets = @($scopeChangedIterations.IterationPaths)
            $validatorScoped = $true
            $scopeBanner = Get-ValidatorScopeBanner -Mode 'changed-only' -IterationCount $targets.Count -BaseRef $scopeChangedIterations.BaseRef -DiffFileCount $scopeChangedIterations.DiffFileCount
        }
        else {
            $targets = @(Resolve-IterationTarget -ResolvedProjectPath $resolvedProjectPath -ExplicitIterationPaths $IterationPath)
            $scopeReason = if ($scopeChangedIterations.Reason -in @('base-ref-undetectable', 'base-ref-unresolved')) {
                'base-ref-undetectable'
            }
            else {
                $scopeChangedIterations.Reason
            }
            $scopeBanner = Get-ValidatorScopeBanner -Mode 'full-repo' -IterationCount $targets.Count -Reason $scopeReason -CurrentBranch $currentBranch
            if ($env:SPECREW_VALIDATOR_VERBOSE -eq '1') {
                $resolvedBase = if ([string]::IsNullOrWhiteSpace([string]$scopeChangedIterations.BaseRef)) { '(unresolved)' } else { [string]$scopeChangedIterations.BaseRef }
                $scopeFallbackVerboseMessage = "[validator] -ChangedOnly fallback to full validation: {0} (base {1})" -f $scopeChangedIterations.Reason, $resolvedBase
            }
        }
    }
    else {
        if ($currentBranch -in @('main', 'master')) {
            $targets = @(Resolve-IterationTarget -ResolvedProjectPath $resolvedProjectPath -ExplicitIterationPaths $IterationPath)
            $scopeBanner = Get-ValidatorScopeBanner -Mode 'full-repo' -IterationCount $targets.Count -Reason 'on-main' -CurrentBranch $currentBranch
        }
        else {
            $scopeChangedIterations = Get-ChangedIterations -ProjectRoot $resolvedProjectPath
            if ($scopeChangedIterations.UseScopedTargets) {
                $targets = @($scopeChangedIterations.IterationPaths)
                $validatorScoped = $true
                $scopeBanner = Get-ValidatorScopeBanner -Mode 'auto-scoped' -IterationCount $targets.Count -BaseRef $scopeChangedIterations.BaseRef -DiffFileCount $scopeChangedIterations.DiffFileCount
            }
            else {
                $targets = @(Resolve-IterationTarget -ResolvedProjectPath $resolvedProjectPath -ExplicitIterationPaths $IterationPath)
                $scopeReason = if ($scopeChangedIterations.Reason -in @('base-ref-undetectable', 'base-ref-unresolved')) {
                    'base-ref-undetectable'
                }
                else {
                    $scopeChangedIterations.Reason
                }
                $scopeBanner = Get-ValidatorScopeBanner -Mode 'full-repo' -IterationCount $targets.Count -Reason $scopeReason -CurrentBranch $currentBranch
                if ($env:SPECREW_VALIDATOR_VERBOSE -eq '1') {
                    $resolvedBase = if ([string]::IsNullOrWhiteSpace([string]$scopeChangedIterations.BaseRef)) { '(unresolved)' } else { [string]$scopeChangedIterations.BaseRef }
                    $scopeFallbackVerboseMessage = "[validator] Auto-scope fallback to full validation: {0} (base {1})" -f $scopeChangedIterations.Reason, $resolvedBase
                }
            }
        }
    }

    # FR-007: an entry of .specrew/legacy-frozen.yml is judged by no check, in every mode: full-repo,
    # -IncludeClosed, changed-only and explicit targets. Frozen is not closed history; it is outside
    # validation altogether, and the list is closed (no entry after its closed_on date).
    $inScopeCount = $targets.Count
    $frozenLeftOutCount = 0
    if ($targets.Count -gt 0) {
        $frozenTargetKeys = @(Get-SpecrewLegacyFrozenIterationKeys -ProjectRoot $resolvedProjectPath)
        if ($frozenTargetKeys.Count -gt 0) {
            $frozenSkippedCount = 0
            $unfrozen = New-Object System.Collections.Generic.List[string]
            foreach ($tp in $targets) {
                $normalized = ([string]$tp).Replace([System.IO.Path]::DirectorySeparatorChar, '/')
                if ($normalized -match 'specs/([^/]+)/iterations/([^/]+?)/?$') {
                    $frozenKey = '{0}/{1}' -f $Matches[1], (Normalize-SpecrewIterationNumber -IterationNumber $Matches[2])
                    if ($frozenTargetKeys -contains $frozenKey) {
                        $frozenSkippedCount++
                        continue
                    }
                }
                $null = $unfrozen.Add($tp)
            }
            $targets = @($unfrozen.ToArray())
            $frozenLeftOutCount = $frozenSkippedCount
            if ($frozenSkippedCount -gt 0) {
                $frozenNoun = if ($frozenSkippedCount -eq 1) { 'iteration' } else { 'iterations' }
                Write-Host ("[validator-scope] frozen filter: {0} frozen legacy {1} skipped (.specrew/legacy-frozen.yml: judged by no check)" -f $frozenSkippedCount, $frozenNoun)
            }
        }
    }

    # Proposal 085: filter out closed iterations unless -IncludeClosed.
    # Feature 207 iteration 002 T004 (FR-062, D-5): in EVERY scope. The filter used to run on whole-repository runs only,
    # on the belief that closed iterations "naturally aren't" in a scoped set. They are: on a long-lived feature branch
    # the closed iterations of the feature stay in the branch's changes for as long as the branch lives, and a caller can
    # name one. A scoped run then judged them, so every rule added or tightened later failed on records the seal no
    # longer lets anyone edit (three reported instances: a retro rule, hardening rows, a review record's evidence). A
    # closed iteration is history in every scope; -IncludeClosed is the one way to judge it, on purpose. What guards
    # closed records against edits is the seal check below, which runs in every mode and is not part of this filter.
    $closedSkippedCount = 0
    $closedSkippedKeys = New-Object System.Collections.Generic.List[string]
    $closedSkippedPaths = New-Object System.Collections.Generic.List[string]
    $closedUnbackedCount = 0
    if (-not $IncludeClosed -and $targets.Count -gt 0) {
        # W51 part 2 (maintainer ruling): A CLOSED ITERATION'S RECORDED STATE IS HISTORY, NOT A GATE
        # INPUT FOR THE NEXT ITERATION. The walk's before-implement readiness run blocked iteration
        # 002's work on iteration 001's deliberately-preserved FAIL, because this filter keyed ONLY on
        # the index - an iteration whose own state.md says closed but which never made the index was
        # validated as if live. The index stays the fast path; each unindexed candidate now answers
        # from its OWN state.md, so closed is closed whether or not the index heard about it.
        # FR-008a: one definition of closed, Test-SpecrewIterationClosed (index, or Iteration Status
        # complete/abandoned; frozen entries never closed). The state.md text heuristic no longer decides.
        $closedIndex = Get-SpecrewClosedIterationIndex -ProjectRoot $resolvedProjectPath
        $frozenKeys = @(Get-SpecrewLegacyFrozenIterationKeys -ProjectRoot $resolvedProjectPath)
        $filtered = New-Object System.Collections.Generic.List[string]
        foreach ($tp in $targets) {
            # A target is a file-system path: only the platform's separator becomes '/' (feature 207 round 5 sweep).
            $normalized = ([string]$tp).Replace([System.IO.Path]::DirectorySeparatorChar, '/')
            if ($normalized -match 'specs/([^/]+)/iterations/([^/]+?)/?$') {
                $closedFeature = [string]$Matches[1]
                $closedNumber = [string]$Matches[2]
                if (Test-SpecrewIterationClosed -ProjectRoot $resolvedProjectPath -Feature $closedFeature -Iteration $closedNumber -ClosedIndex $closedIndex -FrozenKeys $frozenKeys) {
                    $closedSkippedCount++
                    $null = $closedSkippedKeys.Add(('{0}/{1}' -f $closedFeature, $closedNumber))
                    $null = $closedSkippedPaths.Add([string]$tp)
                    continue
                }
            }
            $null = $filtered.Add($tp)
        }
        $targets = @($filtered.ToArray())
        if ($closedSkippedCount -gt 0) {
            if ($explicitIterationPathsProvided) {
                # A closed iteration the caller named is answered by name: it is history, and it was not judged.
                foreach ($closedKey in $closedSkippedKeys) {
                    Write-Host ("[validator-scope] closed-iteration filter: {0} is closed; it is reported as history and was not judged (use -IncludeClosed to validate it)" -f $closedKey)
                }
            }
            else {
                Write-Host ("[validator-scope] closed-iteration filter: {0} closed iterations skipped (use -IncludeClosed to validate them)" -f $closedSkippedCount)
            }
            # Reported as history: what each closure claim rests on is read and shown, one line for an iteration
            # whose review, retro or gate file does not back its claim - the line names what was read, and no more.
            # Shown, not judged: no error, no effect on the exit code.
            for ($closedPosition = 0; $closedPosition -lt $closedSkippedPaths.Count; $closedPosition++) {
                $unbackedFacts = @(Get-ClosedIterationUnbackedClaimFacts -IterationDirectory $closedSkippedPaths[$closedPosition] -ProjectRoot $resolvedProjectPath)
                if ($unbackedFacts.Count -eq 0) { continue }
                $closedUnbackedCount++
                Write-Host ("[validator-scope] closed-iteration history: {0} claims closure and its review, retro or gate file does not back the claim: {1} (shown, not judged; -IncludeClosed makes each an error)" -f $closedSkippedKeys[$closedPosition], ($unbackedFacts -join '; '))
            }
        }
    }
    Write-Host $scopeBanner
    # The banner's count is the iterations in scope. When some were left out, the numbers are given as they are.
    if (($closedSkippedCount + $frozenLeftOutCount) -gt 0) {
        Write-Host ("[validator-scope] iterations: {0} in scope, {1} judged, {2} left out as closed ({3} with a closure claim its review, retro or gate file does not back), {4} left out as frozen" -f $inScopeCount, $targets.Count, $closedSkippedCount, $closedUnbackedCount, $frozenLeftOutCount)
        if ($targets.Count -eq 0) {
            $script:ValidatorNothingJudgedLine = "[validator-scope] no iteration was judged by this run: {0} in scope, {1} left out as closed, {2} left out as frozen. Its exit code speaks for the project-level checks only." -f $inScopeCount, $closedSkippedCount, $frozenLeftOutCount
        }
    }
    $script:ValidatorMode = if ($validatorScoped) { 'scoped' } else { 'unscoped' }
    $script:ValidatorIterationsValidated = $targets.Count

    $teamRoles = Get-TeamRoleMap -ResolvedProjectPath $resolvedProjectPath

    $teamValidationErrors = New-Object System.Collections.Generic.List[string]
    # W51 part 3: sealed history refuses silent edits. Runs BEFORE the team-composition exit for the
    # same reason as W47: tampering with approved history must not hide behind a config failure.
    $closedSealErrors = New-Object System.Collections.Generic.List[string]
    Test-ClosedIterationSeals -ProjectRoot $resolvedProjectPath -Errors $closedSealErrors
    if ($closedSealErrors.Count -gt 0) {
        foreach ($sealError in $closedSealErrors) { Write-Host ("FAIL [trust-hardening] closed-iteration-edited: {0}" -f $sealError) -ForegroundColor Red }
        Write-ValidatorSummaryAndExit -ProjectRoot $resolvedProjectPath -ExitCode 1 -HardWarnings $closedSealErrors.Count -FailureRule 'closed-iteration-edited' -FailureMessages @($closedSealErrors)
    }
    # Feature 207 iteration 002 T004 (FR-062): the deployed-machinery check (W43) is part of judging an iteration's review
    # record, so in a scoped run it used to reach the run through the closed iterations that run judged. Those are left
    # out now, and the check must not go with them: a hand-edited validator is a reason to distrust the run, whichever
    # iterations it judges. So a scoped run that left a closed iteration out runs the check once, for the run. Its reach
    # is what it was: runs that never judged a closed iteration are not changed by this.
    if ($validatorScoped -and $closedSkippedCount -gt 0) {
        $deployedIntegrityErrors = New-Object System.Collections.Generic.List[string]
        Test-DeployedExtensionIntegrity -ProjectRoot $resolvedProjectPath -Errors $deployedIntegrityErrors
        if ($deployedIntegrityErrors.Count -gt 0) {
            foreach ($integrityError in $deployedIntegrityErrors) { Write-Host ("FAIL [trust-hardening] deployed-extension-modified: {0}" -f $integrityError) -ForegroundColor Red }
            Write-ValidatorSummaryAndExit -ProjectRoot $resolvedProjectPath -ExitCode 1 -HardWarnings $deployedIntegrityErrors.Count -FailureRule 'deployed-extension-modified' -FailureMessages @($deployedIntegrityErrors)
        }
    }
    # W47: the tree-vs-ledger cross-check - source written where the state STOOD, not where it moved.
    # Runs BEFORE the team-composition exit: unauthorized code must not hide behind a config failure.
    $sourceAuthorizationFailureCount = Test-SourceWithoutImplementAuthorization -ProjectRoot $resolvedProjectPath
    if ($sourceAuthorizationFailureCount -gt 0) {
        Write-ValidatorSummaryAndExit -ProjectRoot $resolvedProjectPath -ExitCode 1 -HardWarnings $sourceAuthorizationFailureCount -FailureRule 'source-without-implement-authorization' -FailureMessages @($script:ValidatorStopMessages)
    }
    Test-BaselineTeamMembers -TeamRoles $teamRoles -Errors $teamValidationErrors

    if ($teamValidationErrors.Count -gt 0) {
        Write-Host "FAIL Squad team validation" -ForegroundColor Red
        foreach ($errorMessage in $teamValidationErrors) {
            Write-Host "  - $errorMessage" -ForegroundColor Red
        }
        Write-ValidatorSummaryAndExit -ProjectRoot $resolvedProjectPath -ExitCode 1 -HardWarnings $teamValidationErrors.Count -FailureRule 'squad-team' -FailureMessages @($teamValidationErrors)
    }

    $classifierCompatibilityErrors = New-Object System.Collections.Generic.List[string]
    Test-CopilotInstructionsClassifierCompatibility -ProjectRoot $resolvedProjectPath -Errors $classifierCompatibilityErrors
    if ($classifierCompatibilityErrors.Count -gt 0) {
        Write-Host 'FAIL validate-governance' -ForegroundColor Red
        foreach ($errorMessage in $classifierCompatibilityErrors) {
            Write-Host "  - $errorMessage" -ForegroundColor Red
        }
        Write-ValidatorSummaryAndExit -ProjectRoot $resolvedProjectPath -ExitCode 1 -HardWarnings $classifierCompatibilityErrors.Count -FailureRule 'classifier-compatibility' -FailureMessages @($classifierCompatibilityErrors)
    }

    Test-PublicReadinessSurfaces -ProjectRoot $resolvedProjectPath
    Test-DashboardGovernanceSurfaces -ProjectRoot $resolvedProjectPath
    Test-PostShipProposalAmendmentGovernance -ProjectRoot $resolvedProjectPath
    $handoffEvidenceFailureCount = Test-HandoffEvidenceGovernance -ProjectRoot $resolvedProjectPath
    if ($handoffEvidenceFailureCount -gt 0) {
        Write-ValidatorSummaryAndExit -ProjectRoot $resolvedProjectPath -ExitCode 1 -HardWarnings $handoffEvidenceFailureCount -FailureRule 'handoff-evidence' -FailureMessages @($script:ValidatorStopMessages)
    }
    Test-WrongLocationCanonicalArtifacts -ProjectRoot $resolvedProjectPath
    # Pillar 4 (FR-021): live state-advance-without-verdict cross-check.
    Test-BoundaryStateAdvanceVerdict -ProjectRoot $resolvedProjectPath
    $approvedStatusFailureCount = Test-ApprovedFeatureStatusVerdictEvidence -ProjectRoot $resolvedProjectPath
    if ($approvedStatusFailureCount -gt 0) {
        Write-ValidatorSummaryAndExit -ProjectRoot $resolvedProjectPath -ExitCode 1 -HardWarnings $approvedStatusFailureCount -FailureRule 'approved-status' -FailureMessages @($script:ValidatorStopMessages)
    }
    Test-HandoffInternalReferenceSurfaces -ProjectRoot $resolvedProjectPath

    # Proposal 090: session-state boundary canonical-string + active/boundary
    # contradiction rule. Catches the Crew-bypass bug class that bit F-030/083
    # four separate times (feature-closed string, iteration-closed string,
    # active=true post-closeout, etc.).
    $boundaryCanonicalFailureCount = Test-SessionStateBoundaryCanonical -ProjectRoot $resolvedProjectPath
    if ($boundaryCanonicalFailureCount -gt 0) {
        Write-ValidatorSummaryAndExit -ProjectRoot $resolvedProjectPath -ExitCode 1 -HardWarnings $boundaryCanonicalFailureCount -FailureRule 'boundary-canonical' -FailureMessages @($script:ValidatorStopMessages)
    }

    if (-not [string]::IsNullOrWhiteSpace($scopeFallbackVerboseMessage)) {
        Write-Host $scopeFallbackVerboseMessage
    }
    if (-not [string]::IsNullOrWhiteSpace($ResponseText)) {
        $responseValidationExitCode = Invoke-InteractionModelResponseValidation -ProjectRoot $resolvedProjectPath -ResponseText $ResponseText -IterationTargets $targets -BoundaryName $BoundaryName -ResponseScope $ResponseScope -BarePathBoundaryHandoffSeverity $BarePathBoundaryHandoffSeverity
        Write-ValidatorSummaryAndExit -ProjectRoot $resolvedProjectPath -ExitCode $responseValidationExitCode -HardWarnings $(if ($responseValidationExitCode -eq 0) { 0 } else { 1 }) -FailureRule 'response-validation'
    }
    $iterationConfig = if ($targets.Count -gt 0) { Get-IterationConfigForValidation -IterationDirectory $targets[0] } else { @{ closeout_packet_required_since_iteration = '' } }
    $reviewerCloseoutEnforcement = Get-ReviewerCloseoutEnforcementMap -Targets $targets -ExplicitTargetsProvided $explicitIterationPathsProvided -RequiredSinceIteration $iterationConfig.closeout_packet_required_since_iteration
    # Proposal 086 Pillar 1: precompute validator code hash for memoization cache.
    $validatorCodeHash = Get-ValidatorCodeHash -ProjectRoot $resolvedProjectPath
    $cacheEnabled = -not [string]::IsNullOrWhiteSpace($validatorCodeHash)
    $iterationTotal = $targets.Count
    $iterationStart = Get-Date
    $script:cacheHitCount = 0

    # Proposal 084: parallel iteration validation.
    # 1) Pre-pass (serial, fast): identify cache hits and cache misses.
    # 2) Parallel pass: subprocesses validate misses; each writes to the
    #    file-locked cache (FR-002). Skipped if -NoParallel, PS < 7, or only
    #    one miss (overhead not worth it).
    # 3) Post-pass: re-read cache for all targets; render in sorted order.
    $parallelAvailable = (-not $NoParallel) -and ($PSVersionTable.PSVersion.Major -ge 7) -and $cacheEnabled
    $cacheHitResults = @{}
    $missTargets = New-Object System.Collections.Generic.List[string]
    $cacheKeysByTarget = @{}

    $preIndex = 0
    foreach ($targetPath in $targets) {
        $preIndex++
        $relativeTarget = try { [System.IO.Path]::GetRelativePath($resolvedProjectPath, $targetPath) } catch { $targetPath }
        $cacheKey = $null
        if ($cacheEnabled) {
            $cacheKey = Get-ValidatorCacheKey -IterationPath $targetPath -ValidatorCodeHash $validatorCodeHash
            $cacheKeysByTarget[$targetPath] = $cacheKey
        }
        if (-not $NoCacheRead -and $cacheEnabled -and -not [string]::IsNullOrWhiteSpace($cacheKey)) {
            $cachedEntry = Get-ValidatorCacheEntry -ProjectRoot $resolvedProjectPath -CacheKey $cacheKey
            if ($null -ne $cachedEntry) {
                $script:cacheHitCount++
                $cachedErrors = New-Object System.Collections.Generic.List[string]
                foreach ($e in @($cachedEntry['errors'])) {
                    if (-not [string]::IsNullOrWhiteSpace([string]$e)) {
                        $null = $cachedErrors.Add([string]$e)
                    }
                }
                $cacheHitResults[$targetPath] = [pscustomobject]@{
                    Path   = $targetPath
                    Errors = $cachedErrors
                }
                if ($env:SPECREW_VALIDATOR_VERBOSE -eq '1') {
                    Write-Host ("[validator] ({0}/{1}) {2} -> CACHE HIT" -f $preIndex, $iterationTotal, $relativeTarget)
                }
                continue
            }
        }
        $null = $missTargets.Add($targetPath)
    }

    $useParallel = $parallelAvailable -and ($missTargets.Count -gt 1)
    $missResults = @{}

    if ($useParallel) {
        $validatorScriptPath = $PSCommandPath
        $effectiveThrottle = [Math]::Max(1, $ThrottleLimit)
        Write-Host ("[validator-parallelism] {0} targets, {1} cache hits served from pre-pass, {2} misses validated in parallel (throttle={3})" -f $iterationTotal, $script:cacheHitCount, $missTargets.Count, $effectiveThrottle)

        # Propagate -NoCacheRead through to subprocesses so parallel mode preserves
        # the same cache-bypass semantics as the serial path (per Copilot review PR #627).
        $propagatedNoCacheRead = $NoCacheRead.IsPresent
        $parallelOutputs = $missTargets | ForEach-Object -Parallel {
            $iter = $_
            $script = $using:validatorScriptPath
            $proj = $using:resolvedProjectPath
            $passNoCacheRead = $using:propagatedNoCacheRead
            try {
                # Feature 207 iteration 002 T004: -IncludeClosed, always. The parent has already decided which iterations
                # this run judges (the closed filter ran above); a worker is given one of them by name and must judge
                # it. Without the switch the child left a closed iteration out as history and wrote no result, so a run
                # with -IncludeClosed failed every closed iteration with a worker error.
                $argList = @('-NoProfile', '-NoLogo', '-File', $script, '-ProjectPath', $proj, '-IterationPath', $iter, '-NoParallel', '-IncludeClosed')
                if ($passNoCacheRead) { $argList += '-NoCacheRead' }
                $out = & pwsh @argList 2>&1 | Out-String
                [pscustomobject]@{
                    Path     = $iter
                    ExitCode = $LASTEXITCODE
                    Output   = $out
                }
            }
            catch {
                [pscustomobject]@{
                    Path     = $iter
                    ExitCode = -1
                    Output   = "[validator-parallel-launch-error] $($_.Exception.Message)"
                }
            }
        } -ThrottleLimit $effectiveThrottle

        # After parallel pass, re-read cache for each miss target. Subprocesses
        # populate the cache (file-locked) so the parent reads results uniformly.
        foreach ($po in $parallelOutputs) {
            $missCacheKey = $cacheKeysByTarget[$po.Path]
            $cacheEntry = $null
            if (-not [string]::IsNullOrWhiteSpace($missCacheKey)) {
                $cacheEntry = Get-ValidatorCacheEntry -ProjectRoot $resolvedProjectPath -CacheKey $missCacheKey
            }
            if ($null -ne $cacheEntry) {
                $errs = New-Object System.Collections.Generic.List[string]
                foreach ($e in @($cacheEntry['errors'])) {
                    if (-not [string]::IsNullOrWhiteSpace([string]$e)) { $null = $errs.Add([string]$e) }
                }
                $missResults[$po.Path] = [pscustomobject]@{ Path = $po.Path; Errors = $errs }
            }
            else {
                $errs = New-Object System.Collections.Generic.List[string]
                Add-RepoStructuredValidationFailure -Errors $errs -ProjectRoot $resolvedProjectPath -TargetPath $po.Path -LineNumber $null -Category 'parallel-subprocess-error' -Message ("Parallel subprocess exited with code {0} and did not populate cache. Output: {1}" -f $po.ExitCode, $po.Output) -RemediationHint 'Re-run validate-governance.ps1 with -NoParallel for direct diagnostic output.'
                $missResults[$po.Path] = [pscustomobject]@{ Path = $po.Path; Errors = $errs }
            }
        }
    }
    else {
        # Serial path: original behavior (PS < 7, -NoParallel, single miss, or cache disabled).
        $serialIndex = $script:cacheHitCount
        foreach ($targetPath in $missTargets) {
            $serialIndex++
            $stepStart = Get-Date
            $relativeTarget = try { [System.IO.Path]::GetRelativePath($resolvedProjectPath, $targetPath) } catch { $targetPath }
            if ($env:SPECREW_VALIDATOR_VERBOSE -eq '1') {
                Write-Host ("[validator] ({0}/{1}) validating {2}" -f $serialIndex, $iterationTotal, $relativeTarget)
            }
            $cacheKey = $cacheKeysByTarget[$targetPath]
            try {
                $result = Test-IterationGovernance -IterationDirectory $targetPath -ProjectRoot $resolvedProjectPath -TeamRoles $teamRoles -EnforceReviewerCloseout $reviewerCloseoutEnforcement.ContainsKey($targetPath)
                if ($env:SPECREW_VALIDATOR_VERBOSE -eq '1') {
                    $stepElapsed = [Math]::Round(((Get-Date) - $stepStart).TotalSeconds, 1)
                    Write-Host ("[validator] ({0}/{1}) {2} -> {3}s" -f $serialIndex, $iterationTotal, $relativeTarget, $stepElapsed)
                }
                if ($cacheEnabled -and -not [string]::IsNullOrWhiteSpace($cacheKey)) {
                    $errorsArray = @($result.Errors | ForEach-Object { [string]$_ })
                    Set-ValidatorCacheEntry -ProjectRoot $resolvedProjectPath -CacheKey $cacheKey -Errors $errorsArray -ValidatorCodeHash $validatorCodeHash
                }
                $missResults[$targetPath] = $result
            }
            catch {
                $iterationErrors = New-Object System.Collections.Generic.List[string]
                Add-RepoStructuredValidationFailure -Errors $iterationErrors -ProjectRoot $resolvedProjectPath -TargetPath $targetPath -LineNumber $null -Category 'unexpected-validator-error' -Message $_.Exception.Message -RemediationHint 'Repair the malformed governance artifact or validator input for this iteration and rerun validate-governance.ps1.'
                $missResults[$targetPath] = [pscustomobject]@{ Path = $targetPath; Errors = $iterationErrors }
            }
        }
    }

    # Merge results in target order (deterministic; AC2).
    $results = @($targets | ForEach-Object {
        if ($cacheHitResults.ContainsKey($_)) { $cacheHitResults[$_] } else { $missResults[$_] }
    })

    if ($env:SPECREW_VALIDATOR_VERBOSE -eq '1' -and $script:cacheHitCount -gt 0) {
        Write-Host ("[validator-cache] {0} of {1} iterations served from memoization cache" -f $script:cacheHitCount, $iterationTotal)
    }
    if ($env:SPECREW_VALIDATOR_VERBOSE -eq '1') {
        $totalElapsed = [Math]::Round(((Get-Date) - $iterationStart).TotalSeconds, 1)
        Write-Host ("[validator] iteration loop complete: {0} iterations in {1}s" -f $iterationTotal, $totalElapsed)
    }
    $resultMap = @{}
    foreach ($result in $results) {
        $resultMap[$result.Path] = $result
    }
    Add-ApprovalReuseValidationErrors -Targets $targets -ProjectRoot $resolvedProjectPath -ResultMap $resultMap
    Add-InteractionModelValidationErrors -Targets $targets -ProjectRoot $resolvedProjectPath -ResultMap $resultMap
    $readerToleranceErrors = New-Object System.Collections.Generic.List[string]
    Test-ReaderTolerance -ProjectRoot $resolvedProjectPath -Errors $readerToleranceErrors
    if ($readerToleranceErrors.Count -gt 0) {
        $results += [pscustomobject]@{
            Path   = $resolvedProjectPath
            Errors = $readerToleranceErrors
        }
    }
    $hasFailures = $false
    $hardFailureCount = 0

    foreach ($result in $results) {
        $hardFailureCount += $result.Errors.Count
        if ($result.Errors.Count -eq 0) {
            Write-Host "PASS $($result.Path)" -ForegroundColor Green
            continue
        }

        $hasFailures = $true
        Write-Host "FAIL $($result.Path)" -ForegroundColor Red
        foreach ($errorMessage in $result.Errors) {
            Write-Host "  - $errorMessage" -ForegroundColor Red
            Add-ValidatorFindingRecord -TargetPath ([string]$result.Path) -ProjectRoot $resolvedProjectPath -Message ([string]$errorMessage)
        }
    }

    # Proposal 089: PR review integration soft-warning. NOT counted toward exit
    # code; informational only. Fires when host has automated review AND any
    # target iteration past pr-open boundary is missing the resolution artifact.
    # Wrapped in try/catch to keep validator robust if helpers misbehave.
    # Per Copilot review PR #728: emit BEFORE the failure exit so the warning
    # surfaces on both passing and failing runs (it's independent of pass/fail).
    try {
        $prHostInfo = Test-HostProvidesAutomatedPrReview -ProjectRoot $resolvedProjectPath
        if ($null -ne $prHostInfo -and $prHostInfo.Active) {
            foreach ($iter in $targets) {
                $statePath = Join-Path -Path $iter -ChildPath 'state.md'
                if (-not (Test-Path -LiteralPath $statePath -PathType Leaf)) { continue }
                $stateContent = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8
                # Heuristic: iteration mentions PR / pr-open / pr-merge / Copilot review
                if ($stateContent -notmatch '\b(pr-open|pr-merge|PR open|Copilot review|Copilot PR review|pr-review-resolution)\b') { continue }
                $artifactPath = Get-SpecrewPrReviewResolutionPath -IterationPath $iter
                if (-not (Test-Path -LiteralPath $artifactPath -PathType Leaf)) {
                    $relIter = try { [System.IO.Path]::GetRelativePath($resolvedProjectPath, $iter) } catch { $iter }
                    Write-Host ("[pr-review-soft-warning] Iteration '{0}' mentions PR/Copilot but is missing pr-review-resolution.md. Host '{1}' provides automated review ({2}). Author the artifact to record findings + outcome/root-cause fixes before merging." -f $relIter, $prHostInfo.Host, $prHostInfo.Reviewer)
                }
            }
        }
    }
    catch {
        # Soft warning failure must not affect validation outcome
    }

    if ($hasFailures) {
        Write-ValidatorSummaryAndExit -ProjectRoot $resolvedProjectPath -ExitCode 1 -HardWarnings $hardFailureCount
    }

    Write-ValidatorSummaryAndExit -ProjectRoot $resolvedProjectPath -ExitCode 0 -HardWarnings 0
}
catch {
    # Feature 206 T030 (item 34): the exception's text is passed on, so only its hash reaches the findings file.
    $unexpectedMessage = [string]$_.Exception.Message
    Write-Host 'FAIL validate-governance' -ForegroundColor Red
    Write-Host ('  - {0}' -f (New-StructuredValidationFailureText -FilePath '(none)' -LineNumber $null -Category 'unexpected-validator-error' -Message $_.Exception.Message -RemediationHint 'Repair the validator inputs or configuration and rerun validate-governance.ps1.')) -ForegroundColor Red
    $summaryProjectRoot = $null
    try {
        $summaryProjectRoot = (Resolve-Path -Path (Resolve-ProjectPath -Path $ProjectPath)).Path
    }
    catch {
    }
    Write-ValidatorSummaryAndExit -ProjectRoot $summaryProjectRoot -ExitCode 1 -HardWarnings 1 -FailureRule 'unexpected-validator-error' -FailureMessages @($unexpectedMessage)
}
# specrew-self-provenance-ok: DRIFT-198-I009-033,DRIFT-199-I001-122,DRIFT-199-I001-126,F-025,F-028,F-030,F-033,F-040,F-047,F-049,DRIFT-199-I001-134; implementation history is recorded for maintainers and is never emitted as consumer instruction
