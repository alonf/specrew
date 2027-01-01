$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# T067 / FR-025: the deterministic co-review gate-floor decision (re-architected).
#
# "You cannot sign off on un-reviewed state." The first model (diff_hash recomputed from an
# operator-chosen baseline) was found unsound by the feature's own dogfooded co-reviews:
# HOLE A (gitignored source invisible) and HOLE B (the operator baseline was never verified
# as reviewed). The sound model:
#   1. FRESHNESS - the CURRENT reviewed-state tree-id (content-addressed; includes tracked,
#      untracked, and gitignored source minus secrets) must equal a passing run's recorded
#      reviewed_tree_id. (Closes HOLE A + the untracked/empty/diff-parsing nits.)
#   2. COVERAGE - that run's chain must reach the merge-base-with-trunk anchor with no gap,
#      so everything the feature added on top of shipped trunk was reviewed. (Closes HOLE B.)
#   3. FAIL-CLOSED on every git/digest failure; an empty reviewed state never counts as fresh.
#   4. The only escape is a human-authorized, RECORDED partial-coverage override - never silent.
#
# This is the DECISION logic only. Wiring it into Invoke-SpecrewBoundaryStateSync as a
# throw-to-refuse gate stays deferred until the F-185 host-neutral gate-enforcement branch
# merges; Assert-ContinuousCoReviewSignoffGate is the explicit throw-wrapper for direct callers and
# forwards the complete decision contract. Production boundary wiring persists the decision first,
# then throws itself so evidence cannot be skipped.

# HARD dependency: the ONE path-identity primitive. Test-ReviewCampaignDeltaIsRecordsOnly asks it for
# the volume's case rule, and without this load the call depended on whatever ambient load order the
# caller happened to have - the SHADOWING class where a duplicate loaded later silently answers with
# the OS-family rule, invisibly, at every call site. Third instance of this class in one day
# (DRIFT-199-I001-014 in worktree-navigator.ps1 was the second), which is why beta4's target is making
# the primitive the only REACHABLE path rather than the recommended one.
# Guarded on the exact function this file calls rather than on a sibling name: DRIFT-198-I009-027's
# shadow survived a guard that probed a DIFFERENT name, and a stale copy of path-identity.ps1
# satisfies the older names while lacking anything added since.
if (-not (Get-Command -Name 'Get-ContinuousCoReviewPathComparison' -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'path-identity.ps1')
}

# The shared git reader (Invoke-SpecrewGitNulRecords): loaded when present, from the source tree's extension scripts or
# a deployed project's .specify copy, as checkpoint-diff-provider.ps1 loads it. Never required at load; each reader
# below fails closed without it (feature 207 round 5 sweep, groups #10 to #12).
if (-not (Get-Command -Name 'Invoke-SpecrewGitNulRecords' -ErrorAction SilentlyContinue)) {
    $specrewGitReaders = @((Join-Path $PSScriptRoot '../../../extensions/specrew-speckit/scripts/git-status-entries.ps1'), (Join-Path $PSScriptRoot '../../../.specify/extensions/specrew-speckit/scripts/git-status-entries.ps1')) |
        Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
    if (-not [string]::IsNullOrWhiteSpace([string]$specrewGitReaders)) { try { . $specrewGitReaders } catch { $null = $_ } }
}

function New-ContinuousCoReviewSignoffGateDecision {
    param(
        [Parameter(Mandatory)]
        [ValidateSet('allow', 'block')]
        [string] $Decision,

        [Parameter(Mandatory)]
        [string] $Reason,

        [Parameter(Mandatory)]
        [string] $Message,

        [AllowNull()] [string] $CurrentTreeId,
        [AllowNull()] [string] $MatchedRunId,
        [AllowNull()] [string] $AnchorRef,
        [AllowNull()] $OverrideAuthorization,
        [AllowNull()] $EvidenceLabels,
        [AllowNull()] $Acknowledgement
    )

    return [pscustomobject][ordered]@{
        schema_version = '1.0'
        decision       = $Decision
        reason         = $Reason
        message        = $Message
        current_tree_id = $CurrentTreeId
        matched_run_id = $MatchedRunId
        anchor_ref     = $AnchorRef
        override       = $OverrideAuthorization
        evidence_labels = $EvidenceLabels
        acknowledgement = $Acknowledgement
    }
}

function Get-ContinuousCoReviewRunEvidenceLabels {
    # T094/FR-036 (iter-009 D4): a run record's 3-dimension assurance labels with CONSERVATIVE
    # defaults for records that predate the labels: completeness 'full' (promotion always required an
    # affirmative full pass), independence 'unverified' (unprovable -> not independent, SEC-004),
    # budget 'normal' ('time-extended' is NOT reduced assurance either way).
    param([AllowNull()] $Run)
    $labels = [pscustomobject]@{ completeness = 'full'; independence = 'unverified'; budget = 'normal' }
    if ($null -eq $Run) { return $labels }
    $recorded = Get-ContinuousCoReviewRunIndexProperty -Object $Run -Name 'evidence_labels'
    if ($null -eq $recorded) { return $labels }
    foreach ($dim in @('completeness', 'independence', 'budget')) {
        $val = [string](Get-ContinuousCoReviewRunIndexProperty -Object $recorded -Name $dim)
        if (-not [string]::IsNullOrWhiteSpace($val)) { $labels.$dim = $val }
    }
    return $labels
}

function Test-ContinuousCoReviewEvidenceIsDegraded {
    # D4 tiers: full + independent (any budget) is FULL assurance; anything else (partial OR a
    # not-provably-independent reviewer) is DEGRADED and needs a recorded human ack.
    param([Parameter(Mandatory)] $Labels)
    return (([string]$Labels.completeness -ne 'full') -or ([string]$Labels.independence -ne 'independent'))
}

function Add-ContinuousCoReviewDegradedAck {
    <#
        T094/FR-036: record the FIRST-CLASS human acknowledgement of degraded review evidence, as a
        durable per-run artifact (.specrew/review/inline/<run-id>/degraded-ack.json) the gate reads.
        TRUST BOUNDARY (same as the override + review-run.json, see Test-...OverrideAuthorization):
        construct only from a genuinely human-authored action (the `specrew review --ack-degraded`
        command / a captured human verdict), never from agent-forgeable input.
    #>
    param(
        [Parameter(Mandatory)][string] $RepoRoot,
        [Parameter(Mandatory)][string] $RunId,
        [Parameter(Mandatory)][string] $AuthorizedBy,
        [Parameter(Mandatory)][string] $Rationale,
        [datetime] $Now = [datetime]::UtcNow
    )
    if ([string]::IsNullOrWhiteSpace($AuthorizedBy) -or [string]::IsNullOrWhiteSpace($Rationale)) {
        throw 'Add-ContinuousCoReviewDegradedAck: -AuthorizedBy and -Rationale are both required (an ack is never implicit).'
    }
    $dir = Join-Path (Resolve-Path -LiteralPath $RepoRoot).Path ".specrew/review/inline/$RunId"
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $ack = [pscustomobject][ordered]@{
        schema_version = '1.0'
        run_id         = $RunId
        authorized_by  = $AuthorizedBy
        rationale      = $Rationale
        acknowledged_at = $Now.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture)
    }
    $path = Join-Path $dir 'degraded-ack.json'
    Set-Content -LiteralPath $path -Value ($ack | ConvertTo-Json -Depth 8) -Encoding UTF8 -NoNewline
    return $ack
}

function Get-ContinuousCoReviewDegradedAck {
    param([Parameter(Mandatory)][string] $RepoRoot, [Parameter(Mandatory)][string] $RunId)
    $path = Join-Path (Resolve-Path -LiteralPath $RepoRoot).Path ".specrew/review/inline/$RunId/degraded-ack.json"
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
    try { return (Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { return $null }
}

function Test-ContinuousCoReviewOverrideAuthorization {
    # A well-formed override is an object carrying a non-empty authorized_by AND rationale.
    # Anything less is ignored (the gate proceeds normally) - an override is never implicit.
    #
    # F3/F4 (145 adversarial review) - TRUST BOUNDARY, bound to the deferred F-185 wiring:
    # this decision layer AUTHENTICATES nothing (it trusts the structural object) and
    # PERSISTS nothing. The wiring owner (the boundary-sync integration) MUST (1) construct
    # this object only from a genuinely human-authored authorization (e.g. the captured
    # verdict / Add-SpecrewBoundaryAuthorization), never from agent-forgeable input, and
    # (2) persist the returned decision (incl. the override) to durable gate-verdict evidence
    # so "RECORDED, never silent" holds. The same boundary applies to the review-run.json
    # records the chain walk trusts. A test MUST assert override persistence when wired.
    param([AllowNull()] $OverrideAuthorization)

    if ($null -eq $OverrideAuthorization) {
        return $false
    }

    $authorizedBy = [string] (Get-ContinuousCoReviewRunIndexProperty -Object $OverrideAuthorization -Name 'authorized_by')
    $rationale = [string] (Get-ContinuousCoReviewRunIndexProperty -Object $OverrideAuthorization -Name 'rationale')
    return (-not [string]::IsNullOrWhiteSpace($authorizedBy)) -and (-not [string]::IsNullOrWhiteSpace($rationale))
}

function Get-ContinuousCoReviewChainReachesAnchor {
    # Walk the chain from the digest-matched run back toward the anchor: each link is a
    # passing run whose reviewed_ref equals the current run's baseline_ref. The chain reaches
    # the anchor when a baseline is an ancestor-of-or-equal-to the anchor (so [anchor, HEAD]
    # is fully covered); a baseline that is neither the anchor-or-earlier nor a prior pass's
    # reviewed point is a GAP (un-reviewed span -> block).
    param(
        [Parameter(Mandatory)]
        [string] $RepoRoot,

        [Parameter(Mandatory)]
        [object[]] $PassingRuns,

        [Parameter(Mandatory)]
        $MatchedRun,

        [Parameter(Mandatory)]
        [string] $AnchorRef
    )

    $byReviewedRef = @{}
    foreach ($run in @($PassingRuns)) {
        $reviewedRef = [string] (Get-ContinuousCoReviewRunIndexProperty -Object $run -Name 'reviewed_ref')
        if (-not [string]::IsNullOrWhiteSpace($reviewedRef) -and -not $byReviewedRef.ContainsKey($reviewedRef)) {
            $byReviewedRef[$reviewedRef] = $run
        }
    }

    $current = $MatchedRun
    $visited = New-Object System.Collections.Generic.HashSet[string]
    for ($i = 0; $i -lt 4096; $i++) {
        $baseline = [string] (Get-ContinuousCoReviewRunIndexProperty -Object $current -Name 'baseline_ref')
        if ([string]::IsNullOrWhiteSpace($baseline)) {
            return [pscustomobject]@{ reached = $false; gap_at = [string] (Get-ContinuousCoReviewRunIndexProperty -Object $current -Name 'run_id') }
        }

        if (Get-ContinuousCoReviewGitIsAncestor -RepoRoot $RepoRoot -Ancestor $baseline -Descendant $AnchorRef) {
            return [pscustomobject]@{ reached = $true; gap_at = $null }
        }

        $runId = [string] (Get-ContinuousCoReviewRunIndexProperty -Object $current -Name 'run_id')
        if (-not $visited.Add($runId)) {
            return [pscustomobject]@{ reached = $false; gap_at = 'cycle' }
        }

        if (-not $byReviewedRef.ContainsKey($baseline)) {
            return [pscustomobject]@{ reached = $false; gap_at = $baseline }
        }

        $current = $byReviewedRef[$baseline]
    }

    return [pscustomobject]@{ reached = $false; gap_at = 'chain-too-long' }
}

function Test-ReviewCampaignFinalizationEnvelope {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$RepoRoot,
        [Parameter(Mandatory)][string]$CampaignId,
        [Parameter(Mandatory)]$Result,
        [Parameter(Mandatory)]$Fact,
        [Parameter(Mandatory)][string]$CurrentDigest,
        [AllowEmptyString()][string]$FeatureId,
        [AllowEmptyString()][string]$IterationNumber,
        [string[]]$ExcludedPathPatterns = @()
    )
    $fail = {
        param([string]$Reason)
        [pscustomobject][ordered]@{
            valid = $false; reason = $Reason; run_id = $null; reviewed_digest = $null
            reviewed_commit = $null; finalization_commit = $null; changed_paths = @()
        }
    }
    if (-not (Test-ReviewCampaignScopeIdentity -FeatureId $FeatureId -IterationNumber $IterationNumber)) {
        return & $fail 'scope-identity-invalid'
    }
    $factValidation = Test-ReviewAuthorityContractObject -ContractName ReviewFinalizationFact -InputObject $Fact -ExpectedCampaignId $CampaignId
    if (-not $factValidation.valid) { return & $fail ('fact-' + $factValidation.category) }
    $runId = [string]$Fact.run_id
    $reviewedDigest = [string]$Fact.reviewed_digest
    $finalizationCommit = [string]$Fact.finalization_commit
    $resultValidation = Test-ReviewAuthorityContractObject -ContractName ReviewResult -InputObject $Result `
        -ExpectedCampaignId $CampaignId -ExpectedRunId $runId -ExpectedTargetDigest $reviewedDigest
    if (-not $resultValidation.valid) { return & $fail ('result-' + $resultValidation.category) }
    if ([string]$Result.completion -cne 'complete' -or [string]$Result.verdict -cne 'pass' -or
        [string]$Result.runtime_outcome -cne 'completed' -or -not [bool]$Result.termination_verified -or
        [string]$Result.containment -cne 'verified' -or [string]$Result.currentness -cne 'current' -or
        [string]$Result.validation -cne 'valid' -or -not [bool]$Result.can_approve_current) {
        return & $fail 'result-not-clean-current-pass'
    }

    $root = (Resolve-Path -LiteralPath $RepoRoot).Path
    $head = [string](@(& git -C $root rev-parse --verify 'HEAD^{commit}' 2>$null) | Select-Object -First 1)
    if ($LASTEXITCODE -ne 0 -or $head.Trim() -cne $finalizationCommit) { return & $fail 'finalization-not-current-head' }
    $parentLine = [string](@(& git -C $root rev-list --parents -n 1 $finalizationCommit 2>$null) | Select-Object -First 1)
    if ($LASTEXITCODE -ne 0) { return & $fail 'finalization-commit-unresolvable' }
    $parentParts = @($parentLine.Trim().Split(' ', [StringSplitOptions]::RemoveEmptyEntries))
    if ($parentParts.Count -ne 2) { return & $fail 'finalization-parent-not-singular' }
    $reviewedCommit = [string]$parentParts[1]
    & git -C $root cat-file -e "$reviewedDigest^{tree}" 2>$null
    if ($LASTEXITCODE -ne 0) { return & $fail 'reviewed-digest-unresolvable' }

    if (-not (Get-Command -Name 'Get-ContinuousCoReviewMachineryPaths' -ErrorAction SilentlyContinue)) {
        $worktreeReviewerPath = Join-Path $PSScriptRoot 'worktree-reviewer.ps1'
        if (Test-Path -LiteralPath $worktreeReviewerPath -PathType Leaf) {
            try { . $worktreeReviewerPath } catch { $null = $_ }
        }
    }
    if (-not (Get-Command -Name 'Get-ContinuousCoReviewDigestRuntimeStripList' -ErrorAction SilentlyContinue) -or
        -not (Get-Command -Name 'Get-ContinuousCoReviewMachineryPaths' -ErrorAction SilentlyContinue) -or
        -not (Get-Command -Name 'Test-ContinuousCoReviewDigestPathDenied' -ErrorAction SilentlyContinue)) {
        return & $fail 'digest-policy-unavailable'
    }
    $stripPatterns = @(Get-ContinuousCoReviewDigestRuntimeStripList) + @($ExcludedPathPatterns)
    try {
        foreach ($machineryPath in @(Get-ContinuousCoReviewMachineryPaths -RepoRoot $root)) {
            if ([string]::IsNullOrWhiteSpace([string]$machineryPath)) { continue }
            $stripPatterns += [string]$machineryPath
            $stripPatterns += ('{0}/**' -f [string]$machineryPath)
        }
    }
    catch { return & $fail 'digest-policy-unavailable' }

    # Both reads are NUL-separated through the shared reader (feature 207 round 5 sweep, group #10): read as lines, a
    # machinery file whose name git quotes was not recognised as stripped, and a valid finalization was refused.
    if (-not (Get-Command -Name 'Invoke-SpecrewGitNulRecords' -ErrorAction SilentlyContinue)) { return & $fail 'git-reader-unavailable' }
    foreach ($comparison in @(
        @{ left = $reviewedDigest; right = $reviewedCommit; reason = 'reviewed-digest-not-parent-state' },
        @{ left = $CurrentDigest; right = $finalizationCommit; reason = 'current-state-not-finalization-commit' }
    )) {
        $diffRun = Invoke-SpecrewGitNulRecords -ProjectRoot $root -Arguments @('diff', '--name-only', '-z', '--no-renames', [string]$comparison.left, [string]$comparison.right)
        if (-not $diffRun.Ok) { return & $fail ([string]$comparison.reason) }
        foreach ($path in @($diffRun.Records)) {
            # git's path as it is (-FromGit): a backslash in it is part of a file's name. Rewritten, a root file
            # `.specrew\evil.json` read as stripped machinery and a finalization the digest never covered was valid
            # (feature 207 round 5 sweep, the backslash group).
            if (-not (Test-ContinuousCoReviewDigestPathDenied -Path ([string]$path) -Denylist $stripPatterns -FromGit)) {
                return & $fail ([string]$comparison.reason)
            }
        }
    }

    $iterationRoot = "specs/$FeatureId/iterations/$IterationNumber"
    $allowed = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    # The same review-evidence set Test-SpecrewLifecycleExecutionRecordPath lists (PRED-BETA4-048 added the
    # scaffold's dashboard.md and security-surface.md to both, so a finalization commit may carry them).
    foreach ($name in @('review.md', 'reviewer-index.md', 'code-map.md', 'coverage-evidence.md', 'dependency-report.md', 'review-diagrams.md', 'dashboard.md', 'security-surface.md')) {
        $null = $allowed.Add("$iterationRoot/$name")
    }
    $changedPaths = [Collections.Generic.List[string]]::new()
    # -z --name-status: each entry is two records, the status and then the path.
    $treeRun = Invoke-SpecrewGitNulRecords -ProjectRoot $root -Arguments @('diff-tree', '--no-commit-id', '--name-status', '--no-renames', '-r', '-z', $reviewedCommit, $finalizationCommit)
    $entries = @($treeRun.Records)
    if (-not $treeRun.Ok -or $entries.Count -eq 0) { return & $fail 'finalization-diff-empty-or-unresolvable' }
    if ($entries.Count % 2 -ne 0) { return & $fail 'finalization-diff-status-denied' }
    for ($i = 0; $i -lt $entries.Count; $i += 2) {
        if ([string]$entries[$i] -cnotmatch '^[AM]$') { return & $fail 'finalization-diff-status-denied' }
        $path = [string]$entries[$i + 1]
        if (-not $allowed.Contains($path)) { return & $fail ('finalization-path-denied:' + $path) }
        $changedPaths.Add($path) | Out-Null
    }
    return [pscustomobject][ordered]@{
        valid = $true; reason = 'valid'; run_id = $runId; reviewed_digest = $reviewedDigest
        reviewed_commit = $reviewedCommit; finalization_commit = $finalizationCommit; changed_paths = @($changedPaths)
    }
}

function New-ReviewCampaignVerdictPacketDecision {
    param(
        [Parameter(Mandatory)][string]$Route,
        [Parameter(Mandatory)][string]$Reason,
        [Parameter(Mandatory)][string]$Message,
        [string]$CampaignId,
        [string]$RunId,
        [string]$TargetDigest,
        [string]$ReviewedDigest,
        [string]$ReviewedCommit,
        [string]$FinalizationCommit,
        [bool]$RenderBoundaryPacket = $false,
        # ONE VALUE WAS SERVING TWO READERS, which is this iteration's most repeated defect shape.
        # `render_boundary_packet` told the NAVIGATOR to release the boundary packet, and the signoff
        # gate ALSO derived its allow/block from it. So a route could not say "the review still covers
        # you" to the gate without also releasing the packet - and round 4 found the consequence from
        # the other side: a recorded ALLOW returned a BLOCK because the flag defaulted to false.
        #
        # $null means "same as RenderBoundaryPacket", so every existing call site keeps its exact
        # behaviour and only the branches that need to differ say so.
        [AllowNull()][object]$GateAllows = $null,
        [bool]$AskNarrowQuestion = $false,
        [string]$ImplementerAction = 'wait'
    )
    return [pscustomobject][ordered]@{
        schema_version = '1.0'; route = $Route; reason = $Reason; message = $Message
        campaign_id = $CampaignId; run_id = $RunId; target_digest = $TargetDigest
        reviewed_digest = $ReviewedDigest; reviewed_commit = $ReviewedCommit; finalization_commit = $FinalizationCommit
        render_boundary_packet = $RenderBoundaryPacket; render_verdict_marker = $RenderBoundaryPacket
        gate_allows = $(if ($null -eq $GateAllows) { $RenderBoundaryPacket } else { [bool]$GateAllows })
        ask_narrow_question = $AskNarrowQuestion; implementer_action = $ImplementerAction
    }
}

function Get-SpecrewCarriedSignoffOverrideAuthorization {
    # W77 (KeyContextAI walk, 2026-08-27): THE SYNC'S PREFLIGHT MOVES THE TREE ITS OWN GATE THEN
    # REFUSES AS MOVED.
    #
    # Measured on a real landing: partial signoff accepted, landing completes, sync runs, its preflight
    # demands the lint commits and the owed review.md, THOSE COMMITS MOVE THE TREE, and the gate
    # re-evaluates coverage against the new digest and refuses - **asking the human to authorize the
    # same gap a second time because the machinery moved it in between.** The override is looked up by
    # the tree AT GATE TIME, so an acceptance captured for tree T is orphaned the instant the
    # preflight's own commits produce T'. Landing and sync judged coverage independently, and an
    # acceptance spent at one did not carry to the other.
    #
    # Same family as DRIFT-008 and the digest race: a gate reasoning about a delta that exists BECAUSE
    # OF the gate. The only escape was chaining commit and sync in one invocation so nothing moved in
    # the window - a workaround the operator has to discover, which is not a control.
    #
    # THE RULE, and it is narrow on purpose: an acceptance carries across a RECORDS-ONLY delta and only
    # that. The human accepted a COVERAGE GAP; records moving does not change that gap, because no
    # source moved - which is the same source-aware question DRIFT-007 settled everywhere else, asked
    # here of the acceptance rather than of the run. If SOURCE moved in between, the gap is genuinely
    # different and a fresh acceptance is right; this returns nothing and the gate refuses as before.
    #
    # Scoped to the campaign, because an acceptance is for the campaign it was typed against.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][AllowEmptyString()][string]$CurrentTreeId,
        [Parameter(Mandatory)][AllowEmptyString()][string]$CampaignId,
        [AllowEmptyString()][AllowNull()][string]$FeatureId
    )
    if ([string]::IsNullOrWhiteSpace($CurrentTreeId) -or [string]::IsNullOrWhiteSpace($CampaignId)) { return $null }
    $root = Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) '.specrew/review/signoff-gate/override-authorizations'
    if (-not [IO.Directory]::Exists($root)) { return $null }
    # The moved paths are read NUL-separated through the shared reader (feature 207 round 5 sweep, group #11): read as
    # lines, a record whose name git quotes read as source and the acceptance did not carry. Without the reader nothing
    # carries.
    if (-not (Get-Command -Name 'Invoke-SpecrewGitNulRecords' -ErrorAction SilentlyContinue)) { return $null }
    $best = $null
    foreach ($file in @(Get-ChildItem -LiteralPath $root -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
        $fact = $null
        try { $fact = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 8 -ErrorAction Stop } catch { continue }
        if ($null -eq $fact) { continue }
        if ([string]$fact.fact_type -cne 'review-signoff-partial-override') { continue }
        if ([string]$fact.authority_kind -cne 'human') { continue }
        if ([string]$fact.campaign_id -cne [string]$CampaignId) { continue }
        $accepted = [string]$fact.target_tree_id
        if ([string]::IsNullOrWhiteSpace($accepted)) { continue }
        # The exact-tree case is the caller's own lookup; this answers only the moved-tree question.
        if ($accepted -ceq [string]$CurrentTreeId) { continue }
        $changed = @()
        try {
            $diffRun = Invoke-SpecrewGitNulRecords -ProjectRoot $ProjectRoot -Arguments @('diff', '--no-renames', '--name-only', '-z', $accepted, $CurrentTreeId)
            if (-not $diffRun.Ok) { continue }
            $changed = @($diffRun.Records)
        }
        catch { continue }
        if (@($changed).Count -eq 0) { continue }
        if (-not (Test-ReviewCampaignDeltaIsRecordsOnly -ChangedPaths $changed -RepoRoot $ProjectRoot -FeatureId $FeatureId -ReviewedTree $accepted -CurrentTree ([string]$CurrentTreeId))) { continue }
        # Newest acceptance wins, so a later one supersedes an earlier carry.
        if ($null -eq $best -or [string]$fact.observed_at -gt [string]$best.observed_at) { $best = $fact }
    }
    return $best
}

function Test-ReviewCampaignPathIsIterationPlan {
    # Feature 207 E147: an iteration's plan.md of the active feature (specs/<feature>/iterations/<n>/plan.md), compared
    # under the project volume's rule, like the gate's other path checks. The feature-level plan.md is not one.
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Path,
        [AllowNull()][AllowEmptyString()][string]$FeatureId,
        [Parameter(Mandatory)][StringComparison]$Comparison
    )
    if ([string]::IsNullOrEmpty($Path) -or [string]::IsNullOrWhiteSpace($FeatureId)) { return $false }
    $featurePrefix = 'specs/' + $FeatureId.Trim().Trim('/') + '/'
    if (-not $Path.StartsWith($featurePrefix, $Comparison)) { return $false }
    $segments = $Path.Substring($featurePrefix.Length).Split('/')
    return ($segments.Count -eq 3 -and $segments[0].Equals('iterations', $Comparison) -and
        -not [string]::IsNullOrEmpty($segments[1]) -and $segments[2].Equals('plan.md', $Comparison))
}
function Test-ReviewCampaignPlanChangeIsLifecycleOnly {
    # Feature 207 E147: the gate's standalone copy of shared-governance's Test-SpecrewPlanLifecycleOnlyChange, for a gate
    # loaded without it (or beside an older shared-governance that lacks it). Delegates when the shared function is
    # loaded; the body below is the same logic, held equal by plan-lifecycle-write-keeps-review.tests.ps1. Specrew's own
    # Status and Completed lines in an iteration's plan.md are a record change; anything else in plan.md is not.
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][AllowEmptyString()][string]$OldTree,
        [Parameter(Mandatory)][AllowEmptyString()][string]$NewTree,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Path
    )
    if (Get-Command -Name 'Test-SpecrewPlanLifecycleOnlyChange' -ErrorAction SilentlyContinue) {
        return [bool](Test-SpecrewPlanLifecycleOnlyChange -ProjectRoot $ProjectRoot -OldTree $OldTree -NewTree $NewTree -Path $Path)
    }
    if ([string]::IsNullOrEmpty($Path)) { return $false }
    foreach ($tree in @($OldTree, $NewTree)) { if ([string]$tree -cnotmatch '^[0-9a-f]{40}(?:[0-9a-f]{24})?$') { return $false } }
    if (-not (Get-Command -Name 'Invoke-SpecrewGitNulRecords' -ErrorAction SilentlyContinue)) { return $false }
    $texts = [System.Collections.Generic.List[string]]::new()
    foreach ($tree in @($OldTree, $NewTree)) {
        $run = Invoke-SpecrewGitNulRecords -ProjectRoot $ProjectRoot -Arguments @('cat-file', 'blob', ($tree + ':' + $Path))
        if (-not $run.Ok -or @($run.Records).Count -ne 1) { return $false }
        $texts.Add([string]@($run.Records)[0])
    }
    $old = [System.Collections.Generic.List[string]]::new([string[]][regex]::Split($texts[0], '(?<=\n)'))
    $new = [System.Collections.Generic.List[string]]::new([string[]][regex]::Split($texts[1], '(?<=\n)'))
    $enum = @('planning', 'executing', 'reviewing', 'retro', 'complete', 'abandoned')
    $placeholder = '^(?:|—|-|none|null|n/a|\(none\)|blank|pending|tbd)$'
    $datePattern = '^\d{4}-\d{2}-\d{2}$'
    # Feature 207 E189: the head ends at the colon. The space after it is not part of the head, so a blank `**Completed**:`
    # and the dated `**Completed**: 2026-12-22` share one head; the value is compared trimmed.
    $linePattern = '^(?<head>\*\*(?<label>Status|Completed)\*\*:)[ \t]*(?<value>[^\r\n]*?)[ \t]*(?<eol>\r?\n?)$'
    # The one line the mirror adds: a Completed line with a date, in a plan that had none.
    if ($new.Count -eq $old.Count + 1 -and @($old | Where-Object { $_ -cmatch '^\*\*Completed\*\*:' }).Count -eq 0) {
        $added = @(for ($i = 0; $i -lt $new.Count; $i++) {
                $m = [regex]::Match($new[$i], $linePattern)
                if ($m.Success -and $m.Groups['label'].Value -ceq 'Completed' -and $m.Groups['value'].Value -cmatch $datePattern) { $i }
            })
        if ($added.Count -eq 1) { $new.RemoveAt($added[0]) }
    }
    if ($new.Count -ne $old.Count) { return $false }
    for ($i = 0; $i -lt $old.Count; $i++) {
        if ($old[$i] -ceq $new[$i]) { continue }
        $a = [regex]::Match($old[$i], $linePattern)
        $b = [regex]::Match($new[$i], $linePattern)
        if (-not $a.Success -or -not $b.Success) { return $false }
        if ($a.Groups['head'].Value -cne $b.Groups['head'].Value -or $a.Groups['eol'].Value -cne $b.Groups['eol'].Value) { return $false }
        $before = $a.Groups['value'].Value.Trim()
        $after = $b.Groups['value'].Value.Trim()
        if ($a.Groups['label'].Value -ceq 'Status') {
            if ($before.ToLowerInvariant() -cin $enum -and $after.ToLowerInvariant() -cin $enum) { continue }
            return $false
        }
        if ($before -match $placeholder -and $after -cmatch $datePattern) { continue }
        return $false
    }
    return $true
}

function Test-ReviewCampaignPathIsRecordKind {
    # Round 2 of 203 iteration 002's review (finding-7a5e1b6f01a5008d): the document and data forms the lifecycle writes as
    # records. For places where nothing executes data files only; a .yml or .json elsewhere can be an agent definition or
    # hook settings, which is why the source repository's machinery and host directories are decided by name, not by this.
    # The extension names a kind of file, so it is compared without case on every volume.
    [OutputType([bool])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Path)
    return ([IO.Path]::GetExtension($Path).ToLowerInvariant() -cin @('.md', '.markdown', '.txt', '.rst', '.adoc', '.json', '.jsonl', '.yml', '.yaml'))
}

function Test-ReviewCampaignPathIsHostCommandConfig {
    # Round 3 of 203 iteration 002's review (finding-9cc1155f2c83f5f7; the reviewer session's rulings inside the
    # maintainer's "203 deployed files: fix it in 203"): a project's own configuration in an exempt host folder that names
    # commands the host starts - hooks and MCP servers. Downstream these are source: a record kind (.json) in a host
    # folder the shared classifier exempts, and still they decide what runs. No Specrew deployer writes any of them inside
    # the project (Specrew's own Claude hooks go to .claude/settings.local.json, a machinery entry; its Cursor and Copilot
    # hooks go to the home folder). THIS IS A LIST OF NAMES: a new host, or a new configuration file of this class for an
    # existing host, needs a new entry here.
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][StringComparison]$Comparison)
    foreach ($name in @('.claude/settings.json', '.cursor/hooks.json', '.cursor/mcp.json', '.copilot/mcp-config.json')) {
        if ($Path.Equals($name, $Comparison)) { return $true }
    }
    return ($Path.StartsWith('.copilot/hooks/', $Comparison) -and $Path.EndsWith('.json', [StringComparison]::OrdinalIgnoreCase))
}

function Test-ReviewCampaignSourceRepoTextPathIsRecord {
    # Feature 203 T022 (the maintainer's "203 T022: 1", B5F-087): in the Specrew source repository a Markdown or text file
    # is records only in a named records place - the active feature's records allowlist under specs/, what the syncs and
    # the scribe write under .squad, the two .specrew logs and review output, docs/**/*.md outside docs/methodology,
    # proposals/**, and the root prose files. Everything else is source, whichever host directory it sits in: a list of
    # source places is always one host directory behind. An allowlist on purpose, failing toward source - a wrong "source"
    # costs one review round, a wrong "records" is unread text that agents execute. The caller has already decided that
    # the path is Markdown or text; -Comparison is the volume's rule for which FILE a path names.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [AllowNull()][AllowEmptyString()][string]$FeatureId,
        [Parameter(Mandatory)][StringComparison]$Comparison
    )

    if ($Path.StartsWith('specs/', $Comparison)) {
        return Test-ReviewCampaignPathIsFeatureProcessRecord -Path $Path -FeatureId $FeatureId -Comparison $Comparison
    }
    # Round 2 of 203 iteration 002's review: this is the source repository's whole records list outside specs/, for every
    # kind of file. An exact name is a record whatever its extension; a path under a prefix is a record only when it is a
    # record kind. The non-text names below came from the census of what this repository's records, boundary, closeout
    # and review commits write under .specrew and .squad (on this branch and on main, 2026-11-23): the lifecycle event log,
    # the feature claims, the closed-iterations list, the validator summary, the start context, the version-check cache,
    # the refocus channel record, and the sign-off gate, test evidence and pause decision records. Added before round 3,
    # from the crew's reading of the writers (the census read past commits, and no stop answer had been committed yet):
    # the review stop answers (.specrew/review/stop-answer/, written at a review stop; gitignored since 2026-11-24, and kept
    # here for a project whose ignore file predates that) and the work-kind bypass audit (.specrew/bypass-audit/). Left out on purpose,
    # so they stay source: the verification plans, config.yml, iteration-config.yml, reviewer-hosts.json, work-kind.yml,
    # roadmap.yml, repository-governance.yml, .squad/config.json, .squad/casting/**, the host mirrors and their
    # .specrew-managed markers, .claude/settings.local.json and .github/workflows/**.
    foreach ($record in @(
            '.squad/decisions.md', '.squad/decisions-archive.md', '.squad/identity/now.md',
            '.specrew/cross-platform-backlog.md', '.specrew/reviewer-regression-log.md',
            '.squad/events/lifecycle-events.jsonl', '.squad/active-features.yml',
            '.specrew/closed-iterations.yml', '.specrew/last-validator-summary.json', '.specrew/start-context.json',
            '.specrew/version-check-cache.json', '.specrew/runtime/refocus-channel1.json',
            'README.md', 'CHANGELOG.md', 'CONTRIBUTING.md', 'NOTICE.md', 'SECURITY.md', 'CODE_OF_CONDUCT.md')) {
        if ($Path.Equals($record, $Comparison)) { return $true }
    }
    foreach ($prefix in @(
            '.squad/decisions/', '.squad/log/', '.squad/orchestration-log/',
            '.specrew/review/inline/', '.specrew/review/signoff-gate/', '.specrew/review/test-evidence/',
            '.specrew/review/pause-decision/', '.specrew/review/stop-answer/', '.specrew/bypass-audit/', 'proposals/')) {
        if ($Path.StartsWith($prefix, $Comparison)) { return (Test-ReviewCampaignPathIsRecordKind -Path $Path) }
    }
    if ($Path.StartsWith('docs/', $Comparison) -and $Path.EndsWith('.md', [StringComparison]::OrdinalIgnoreCase) -and
        -not $Path.StartsWith('docs/methodology/', $Comparison)) { return $true }

    $segments = $Path.Split('/')
    if ($segments.Count -eq 4 -and $Path.StartsWith('.squad/agents/', $Comparison) -and
        -not [string]::IsNullOrWhiteSpace($segments[2]) -and $segments[3].Equals('history.md', $Comparison)) {
        return $true
    }
    return $false
}

function Test-ReviewCampaignDeltaIsRecordsOnly {
    # FR-009. Subject to the source-repository guard below, reviewable content excludes the machinery and
    # lifecycle records tree. The machinery list comes from the ONE FR-012 resolver so this can never
    # drift from the digest and worktree strips; `specs/` is reviewable to a reviewer but is records,
    # not implementation, which is the distinction that stops a drift-log commit invalidating the
    # review that produced it (DRIFT-199-I001-013).
    #
    # -RepoRoot is REQUIRED for that no-drift promise to hold, and its absence is what made the first
    # revision of this predicate fail OPEN. `Get-ContinuousCoReviewMachineryPaths` answers DIFFERENTLY
    # depending on the root it is given: called bare it cannot run Test-ContinuousCoReviewSpecrewSourceRepo,
    # so it takes the DEPLOYED-project branch and appends `scripts/internal/continuous-co-review`,
    # `scripts/internal/agent-tasks` and `scripts/internal/atomic-write.ps1` to the machinery list. In the
    # Specrew SOURCE repo those paths are the feature under review, not machinery - so a bare call
    # classified a change to the co-review engine itself as records-only and left a stale review looking
    # current. Under-staling is the one direction this feature must never fail in, and the digest strip
    # (Test-ReviewCampaignFinalizationEnvelope) already passes -RepoRoot, so a bare call here was also a
    # live divergence from the very list this comment promises it can never drift from.
    #
    # An EMPTY or unknown delta returns $false - fail closed. Absence of evidence is not evidence. An
    # absent or unresolvable RepoRoot fails closed the same way rather than guessing a machinery list:
    # guessing is exactly what produced the defect above. Not [Parameter(Mandatory)] on purpose - this
    # runs on the Stop path, where a missing mandatory parameter prompts an interactive host and hangs
    # the hook instead of failing.
    [CmdletBinding()]
    param(
        [AllowNull()][object[]]$ChangedPaths,
        [AllowNull()][AllowEmptyString()][string]$RepoRoot,
        # The ACTIVE feature. Only ITS records tree can be records-only; another feature's tree is
        # ordinary content. Absent, no specs/ path counts as records - fail closed.
        [AllowNull()][AllowEmptyString()][string]$FeatureId,
        # Feature 207 E147: the reviewed tree and the current tree the changed paths were read between. Given both, an
        # iteration's plan.md whose change is only Specrew's own Status and Completed lines is read by content and counts
        # as records. Absent, plan.md stays source, as before (fail closed).
        [AllowNull()][AllowEmptyString()][string]$ReviewedTree,
        [AllowNull()][AllowEmptyString()][string]$CurrentTree
    )

    if ($null -eq $ChangedPaths -or @($ChangedPaths).Count -eq 0) { return $false }
    if ([string]::IsNullOrWhiteSpace($RepoRoot)) { return $false }
    try { $resolvedRoot = (Resolve-Path -LiteralPath $RepoRoot -ErrorAction Stop).Path }
    catch { return $false }
    # W51: RESOLVE, DON'T REQUIRE. A caller that passed no feature id used to kill the records
    # allowlist outright - and the shared-classifier overlay excludes specs/, so review.md, state.md
    # and the progress sync staled the review that had just measured them. One human approval per
    # loop, live on the walk. The active feature is lifecycle state the project already holds.
    if ([string]::IsNullOrWhiteSpace($FeatureId) -and (Get-Command -Name 'Resolve-SpecrewActiveFeatureRef' -ErrorAction SilentlyContinue)) {
        try { $FeatureId = [string](Resolve-SpecrewActiveFeatureRef -ProjectRoot $resolvedRoot) } catch { $null = $_ }
    }
    if (-not (Get-Command -Name 'Get-ContinuousCoReviewMachineryPaths' -ErrorAction SilentlyContinue)) {
        $reviewerModule = Join-Path $PSScriptRoot 'worktree-reviewer.ps1'
        if (Test-Path -LiteralPath $reviewerModule -PathType Leaf) { try { . $reviewerModule } catch { $null = $_ } }
    }
    if (-not (Get-Command -Name 'Get-ContinuousCoReviewMachineryPaths' -ErrorAction SilentlyContinue)) { return $false }

    $recordsRoots = @()
    try {
        $isSpecrewSourceRepo = Test-ContinuousCoReviewSpecrewSourceRepo -RepoRoot $resolvedRoot
        foreach ($machinery in @(Get-ContinuousCoReviewMachineryPaths -RepoRoot $resolvedRoot)) {
            if (-not [string]::IsNullOrWhiteSpace($machinery)) { $recordsRoots += (([string]$machinery -replace '\\', '/').Trim('/')) }
        }
    }
    catch { return $false }

    # DRIFT-007's TWIN (2026-08-22, found by the downstream walk after b5c84f48 fixed the validator):
    # this predicate classified path-by-path against the machinery list plus the feature allowlist,
    # failing closed on the first unclassifiable path - and the Spec-Kit/Squad deployers write host
    # mirrors (.github/agents/, .github/prompts/, .claude/skills/, Squad skills) that are in NEITHER.
    # So every redeploy permanently staled every review in a downstream project: the same byte-vs-source
    # question the validator had, surviving in a second copy of the check.
    #
    # The fix is the same SHARED classifier the validator got - Test-SpecrewReviewAuthorshipSourcePath,
    # already shared with W33's coverage rule and W34-B's authorship rule - rather than growing this
    # predicate's own parallel list to chase what deployment writes. One decision, now four consumers.
    #
    # SCOPED OUT OF specs/ DELIBERATELY. The classifier calls the whole specs/ tree non-source, but
    # FR-009 as the maintainer ruled it (2026-08-10) distinguishes INPUT from OUTPUT inside the feature
    # tree: spec, plan and tasks are the standard the code was judged against and MUST stale, while
    # review output must not. The allowlist below carries that ruling and stays authoritative for
    # specs/; the shared classifier covers everything outside it. Fail direction preserved: when the
    # classifier is not loaded, nothing changes and an unclassifiable path still stales.
    $sharedClassifier = Get-Command -Name 'Test-SpecrewReviewAuthorshipSourcePath' -ErrorAction SilentlyContinue
    if ($null -eq $sharedClassifier) {
        foreach ($sharedGovernanceCandidate in @(
                (Join-Path $resolvedRoot '.specify/extensions/specrew-speckit/scripts/shared-governance.ps1'),
                (Join-Path $resolvedRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1'))) {
            if (Test-Path -LiteralPath $sharedGovernanceCandidate -PathType Leaf) {
                try { . $sharedGovernanceCandidate } catch { $null = $_ }
                $sharedClassifier = Get-Command -Name 'Test-SpecrewReviewAuthorshipSourcePath' -ErrorAction SilentlyContinue
                if ($null -ne $sharedClassifier) { break }
            }
        }
    }

    # The volume that decides case here is the one holding the CHANGED PATHS - the project - never the
    # one holding this script. They are routinely different volumes: on the default CurrentUser install
    # the engine sits under a OneDrive-backed Modules directory while the project is on a local disk
    # (DRIFT-199-I001-005), and asking the engine's volume for the project's case rule is the same
    # wrong-source mistake as an $IsWindows shortcut. 'distinct' keeps an undetermined volume STALING:
    # this predicate can only ever quiet the surface, so undetermined must never let it.
    $comparison = Get-ContinuousCoReviewPathComparison -Path $resolvedRoot -WhenUndetermined 'distinct'
    # No path is trimmed of spaces, and only an empty one is skipped (feature 207 round 5 sweep, group #12): trimmed, a
    # change under a top-level folder named " specs" read as the active feature's records, and a file named " " was
    # skipped - both left a review current that the change had moved past.
    # Nor rewritten '\' -> '/': every caller passes paths git gave, in which a backslash is part of a name - rewritten,
    # the root file 'specs\<feature>\review.md' read as the feature's records (feature 207 round 5 sweep).
    foreach ($raw in @($ChangedPaths)) {
        $path = ([string]$raw).Trim('/')
        if ([string]::IsNullOrEmpty($path)) { continue }
        # Feature 207 E147: the crossing mirror's own Status and Completed write into an iteration's plan.md is a record
        # change, read by content between the two trees; any other change to plan.md falls through and stays source.
        if (-not [string]::IsNullOrWhiteSpace($ReviewedTree) -and -not [string]::IsNullOrWhiteSpace($CurrentTree) -and
            (Test-ReviewCampaignPathIsIterationPlan -Path $path -FeatureId $FeatureId -Comparison $comparison) -and
            (Test-ReviewCampaignPlanChangeIsLifecycleOnly -ProjectRoot $resolvedRoot -OldTree $ReviewedTree -NewTree $CurrentTree -Path $path)) {
            continue
        }
        # Feature 203 T022: in the source repo, text is records only in named places; .specify and
        # non-Markdown docs are source. Wrong "records" is unread text that agents execute;
        # wrong "source" costs one review round. Apply this before machinery or shared classification.
        if ($isSpecrewSourceRepo) {
            # Round 2 of 203 iteration 002's review (finding-7a5e1b6f01a5008d; the reviewer session's ruling): in the one
            # repository where the machinery and host directories ARE the product, a rule of kind is not enough (a .yml
            # there can be an agent definition, a .json the hook settings), so every path is records only in a named
            # records place - under specs/ the active feature's records, elsewhere Test-ReviewCampaignSourceRepoTextPathIsRecord's
            # names - and source otherwise, whatever its extension. The machinery list and the shared classifier no longer
            # answer here.
            if (-not (Test-ReviewCampaignSourceRepoTextPathIsRecord -Path $path -FeatureId $FeatureId -Comparison $comparison)) {
                return $false
            }
            continue
        }
        # Downstream, round 3 of 203 iteration 002's review (finding-9cc1155f2c83f5f7). The maintainer decided "203
        # deployed files: fix it in 203" (2026-11-23, about 13:14 local), then narrowed it to the parts that work: "203 host
        # folders: record the limit, follow up" (about 14:44 local). Three parts, each proven through the reviewed-state
        # digest by records-only-covers-what-deployment-writes.Tests.ps1:
        #   1. the project's own hook and MCP server configuration is source by name;
        #   2. the shared classifier's directory exemption counts record kinds only (below), which also covers round 2's
        #      C1 row, a script under docs/;
        #   3. the generated Claude launcher is a downstream-only machinery entry (Get-ContinuousCoReviewMachineryPaths).
        # THE RECORDED LIMIT: every path on the machinery list (the host tool folders: a framework subfolder, .agents,
        # .antigravitycli, a marked folder, and the tool folders .specify, .specrew and .squad) is stripped from the
        # reviewer's worktree and from the reviewed-state digest, so a change there never reaches this check. Bringing a
        # project's own runnable files there into the review is a follow-up proposal, not a rule here.
        if (Test-ReviewCampaignPathIsHostCommandConfig -Path $path -Comparison $comparison) { return $false }
        $isRecords = $false
        foreach ($root in $recordsRoots) {
            if ([string]::IsNullOrWhiteSpace($root)) { continue }
            if ($path.Equals($root, $comparison) -or $path.StartsWith(($root + '/'), $comparison)) {
                $isRecords = $true
                break
            }
        }
        if (-not $isRecords -and (Test-ReviewCampaignPathIsFeatureProcessRecord -Path $path -FeatureId $FeatureId -Comparison $comparison)) {
            $isRecords = $true
        }
        # The shared source classifier, outside specs/ only (see the block above): a host mirror, a
        # document, or a dot-directory deployment write is not the reviewed surface. specs/ paths that
        # the allowlist did not accept keep staling - they are review INPUT. A path the classifier exempts by its
        # directory alone is records only when it is a record kind (part 2 above): a script in .claude/ or docs/ can run.
        # The classifier's directory exemptions ignore case; this gate's do not. A path the classifier exempts only by
        # ignoring case (Docs/check.ps1 against docs/ on a case-sensitive volume) is a different path on this volume, so
        # the two disagree and the path stays source: fail closed (round 1 of 203 iteration 002, finding-a0cc0ae3cd9703dc).
        if (-not $isRecords -and $null -ne $sharedClassifier -and
            -not $path.StartsWith('specs/', $comparison) -and
            -not (Test-ReviewCampaignPathMatchesExemptPrefixOnlyIgnoringCase -Path $path -Comparison $comparison) -and
            -not (& $sharedClassifier -Path $path) -and
            (Test-ReviewCampaignPathIsRecordKind -Path $path)) {
            $isRecords = $true
        }
        if (-not $isRecords) { return $false }
    }
    return $true
}

function Test-ReviewCampaignPathMatchesExemptPrefixOnlyIgnoringCase {
    # True when $Path starts with one of the shared classifier's exempt directory prefixes
    # (Test-SpecrewReviewAuthorshipSourcePath in shared-governance.ps1) only when case is ignored, and not under the
    # volume's own rule. On a case-insensitive volume the two always agree, so this is false there. The list must hold
    # every directory exemption of the classifier; its extension rule (.md, .txt and the like) names a kind of file, not
    # a place, and stays case-insensitive on every volume. A directory missing here FAILS TOWARD RECORDS: the classifier
    # is then asked, exempts the path by ignoring case, and the commit reads as records-only. The case "every directory
    # the shared classifier exempts, written in another case, is source on a case-sensitive volume" in
    # tests/continuous-co-review/unit/records-only-source-repo-narrowed.Tests.ps1 reads the classifier's rules from its
    # source and holds the two equal.
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][StringComparison]$Comparison)
    $exemptPrefixes = @(
        'specs/', 'docs/', '.specrew/', '.squad/', '.specify/', '.agents/', '.cursor/', '.copilot/', '.claude/',
        '.github/skills/', '.github/agents/', '.github/prompts/', '.github/instructions/', '.github/chatmodes/',
        '.github/ISSUE_TEMPLATE/', '.github/'
    )
    foreach ($prefix in $exemptPrefixes) {
        if ($Path.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) -and -not $Path.StartsWith($prefix, $Comparison)) {
            return $true
        }
    }
    return $false
}

function Test-ReviewCampaignPathIsFeatureProcessRecord {
    # FR-009 as the maintainer ruled it (2026-08-10): the distinction is NOT the directory, it is whether an
    # artifact is INPUT TO a review or OUTPUT OF one.
    #
    #   OUTPUT - a record of what a review found, or of the process around it. It cannot invalidate the review
    #            that produced it; saying otherwise is circular, and that absurdity is DRIFT-199-I001-013: a
    #            commit whose entire content was the drift log staled the review that wrote it.
    #   INPUT  - spec, plan, tasks, design, contracts, data-model, quickstart, research. These are the STANDARD
    #            the code was judged against. Change one and what the review concluded changes, even though no
    #            code moved. They must stale.
    #
    # ALLOWLIST, deliberately, and this is the one place an enumeration is acceptable in this feature: an
    # allowlist fails toward NAGGING (an artifact nobody listed stales, and the human is asked for a review they
    # may not owe), while a blocklist fails toward SILENCING (an artifact nobody listed goes quiet, and a real
    # change slips past review). An omission here is therefore SAFE - which is exactly what was NOT true of the
    # class guards, where enumeration was rejected for the opposite reason.
    #
    # Scoped to the ACTIVE feature, the narrowing the recorded requirement already named: another feature's
    # records tree is ordinary content to this campaign. No feature id -> nothing qualifies (fail closed).
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Path,
        [AllowNull()][AllowEmptyString()][string]$FeatureId,
        [Parameter(Mandatory)][StringComparison]$Comparison
    )

    if ([string]::IsNullOrWhiteSpace($Path) -or [string]::IsNullOrWhiteSpace($FeatureId)) { return $false }
    # W51: the ONE classification lives in shared-governance (Test-SpecrewLifecycleExecutionRecordPath),
    # consumed by this gate AND the validator's citation-staleness check so the two can never disagree
    # about what recording a review does to the review. Delegate when loaded; the body below is the
    # same logic verbatim, kept for a standalone gate load.
    if (Get-Command -Name 'Test-SpecrewLifecycleExecutionRecordPath' -ErrorAction SilentlyContinue) {
        return [bool](Test-SpecrewLifecycleExecutionRecordPath -Path $Path -FeatureId $FeatureId)
    }
    $featurePrefix = 'specs/' + $FeatureId.Trim().Trim('/') + '/'
    if (-not $Path.StartsWith($featurePrefix, $Comparison)) { return $false }

    # Everything after specs/<feature>/, with a leading iterations/<n>/ removed so one allowlist covers both the
    # feature-level and iteration-level copies of the same artifact.
    $relative = $Path.Substring($featurePrefix.Length)
    $iteration = [regex]::Match($relative, '^iterations/[^/]+/(?<rest>.*)$')
    if ($iteration.Success) { $relative = [string]$iteration.Groups['rest'].Value }
    if ([string]::IsNullOrWhiteSpace($relative)) { return $false }

    # Feature 207 iteration 002 T010 (FR-068): a scaffold that finds an accepted record writes its own version beside it as
    # <name>.pending. A draft is read as the file it stands beside: the draft of a record is a record, and the draft of
    # anything else is what that file is. The shared function does the same.
    if ($relative.Length -gt 8 -and $relative.EndsWith('.pending', $Comparison)) { $relative = $relative.Substring(0, $relative.Length - 8) }

    # Process records and review OUTPUT. The six review-evidence names are the SAME set this file already
    # allowlists for a finalization envelope, so the two cannot disagree about what counts as review evidence.
    $recordFiles = @(
        'drift-log.md', 'state.md', 'tasks-progress.yml',
        'review.md', 'reviewer-index.md', 'code-map.md', 'coverage-evidence.md', 'dependency-report.md', 'review-diagrams.md',
        'dashboard.md', 'security-surface.md',
        'review-signoff.md', 'review-signoff-listing.json', 'retro.md'
    )
    foreach ($name in $recordFiles) {
        if ($relative.Equals($name, $Comparison)) { return $true }
    }
    # Feature 207 E190: the closeout seal is written into the iteration folder as the closeout's last act, so it is a record
    # there. Nothing writes that name at the feature level, where it stays source.
    if ($iteration.Success -and $relative.Equals('.specrew-iteration-seal.json', $comparison)) { return $true }
    # Feature 207 E198: the reviewer scaffold writes current-architecture.md in the feature folder (the iteration-level files
    # it writes are in the list above); records-only-source-repo-narrowed derives that set from the scaffold's write calls.
    if (-not $iteration.Success -and $relative.Equals('current-architecture.md', $comparison)) { return $true }
    # Round 2 of 203 iteration 002's review (finding-7a5e1b6f01a5008d): a closeout* name and the descendants of quality/,
    # checklists/, dashboards/ and gates/ are records only when they are a record KIND, the document and data forms the
    # lifecycle writes there. Anything else is source wherever it sits (a script under quality/ can run). This list is for
    # places where nothing executes data files; do not copy it to a place where a .yml or .json is an agent definition or
    # hook settings. The gate's fallback copy of this function holds the same list (records-only-source-repo-narrowed
    # holds the two bodies equal).
    $recordKind = [IO.Path]::GetExtension($relative).ToLowerInvariant() -cin @('.md', '.markdown', '.txt', '.rst', '.adoc', '.json', '.jsonl', '.yml', '.yaml')
    if ($relative.StartsWith('closeout', $Comparison) -and $relative -notmatch '/') { return $recordKind }

    # workshop/ IS DELIBERATELY ABSENT (maintainer ruling, 2026-08-11, on the signoff round's finding).
    # It sat in this list and was the one entry that inverted the list's own safety argument. A design
    # workshop holds architecture-core, requirements-nfr, security-compliance, product-domain: the
    # binding standard the implementation is judged against, INPUT by the ruling's own test. Classified
    # as a record, a maintainer could change a security or architecture decision after a review and the
    # campaign would keep authorizing sign-off from the old result - a real change going quiet, which is
    # precisely the SILENCING failure this allowlist exists to make impossible. An allowlist is safe
    # because omissions nag; that safety is void for any entry wrongly INCLUDED.
    foreach ($directory in @('quality/', 'checklists/', 'dashboards/', 'gates/')) {
        if ($relative.StartsWith($directory, $Comparison)) { return $recordKind }
    }
    return $false
}

function Get-ContinuousCoReviewRecordedSignoffGateDecision {
    # FR-007's consult, as a READ of the signoff-gate decision store - never a live gate call.
    #
    # A live call would recurse without terminating: when campaign authority is enabled,
    # Get-ContinuousCoReviewSignoffGateDecision is a thin wrapper that calls
    # Get-ReviewCampaignVerdictPacketDecision, which is the very function consulting it. The spec
    # names the store, not the gate ("the campaign stop surface MUST consult the signoff-gate
    # decision store"), and resolves the empty case explicitly: with no recorded decision the surface
    # evaluates as it does today.
    #
    # The stored record wraps the decision and spells the tree `current_tree_id`; the decision logic
    # asks for `reviewed_digest`. Normalizing here keeps Resolve- a pure function over plain shapes,
    # which is what lets its fixtures stay store-free. Anything absent, unreadable or malformed
    # returns $null and confers NOTHING - this consult can only ever quiet the surface, so an
    # unreadable store must never be the reason it goes quiet.
    [CmdletBinding()]
    param([AllowNull()][AllowEmptyString()][string]$RepoRoot)

    if ([string]::IsNullOrWhiteSpace($RepoRoot)) { return $null }
    $latestPath = Join-Path $RepoRoot '.specrew/review/signoff-gate/latest.json'
    if (-not (Test-Path -LiteralPath $latestPath -PathType Leaf)) { return $null }
    try { $record = Get-Content -LiteralPath $latestPath -Raw -Encoding UTF8 | ConvertFrom-Json }
    catch { return $null }
    if ($null -eq $record) { return $null }
    $decision = Get-ReviewAuthorityProperty -Object $record -Name 'decision'
    if ($null -eq $decision) { return $null }
    $verdict = [string](Get-ReviewAuthorityProperty -Object $decision -Name 'decision')
    $treeId = [string](Get-ReviewAuthorityProperty -Object $decision -Name 'current_tree_id')
    if ([string]::IsNullOrWhiteSpace($verdict) -or [string]::IsNullOrWhiteSpace($treeId)) { return $null }
    return [pscustomobject][ordered]@{
        decision        = $verdict
        reviewed_digest = $treeId
        reason          = [string](Get-ReviewAuthorityProperty -Object $decision -Name 'reason')
        boundary_type   = [string](Get-ReviewAuthorityProperty -Object $record -Name 'boundary_type')
        recorded_at     = [string](Get-ReviewAuthorityProperty -Object $record -Name 'recorded_at')
    }
}

function Get-ReviewCampaignChangedPathsSinceResult {
    # FR-009's evidence: what actually changed between the reviewed tree and the current one. Both
    # arguments are reviewed-state digests, which ARE git tree objects, so git answers this directly
    # rather than anything reconstructing a diff by hand.
    #
    # $null means UNKNOWN and stales; @() means genuinely nothing changed. The distinction is
    # load-bearing downstream - Test-ReviewCampaignDeltaIsRecordsOnly fails closed on both, but only
    # $null should ever arise from a git failure. Every failure path here returns $null so an
    # unresolvable tree can never be mistaken for a clean delta.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$RepoRoot,
        [AllowNull()][AllowEmptyString()][string]$ReviewedDigest,
        [AllowNull()][AllowEmptyString()][string]$CurrentDigest
    )

    if ([string]::IsNullOrWhiteSpace($ReviewedDigest) -or [string]::IsNullOrWhiteSpace($CurrentDigest)) { return $null }
    if ($ReviewedDigest -ceq $CurrentDigest) { return @() }
    try { $root = (Resolve-Path -LiteralPath $RepoRoot -ErrorAction Stop).Path }
    catch { return $null }

    foreach ($digest in @($ReviewedDigest, $CurrentDigest)) {
        & git -C $root cat-file -e ("{0}^{{tree}}" -f $digest) 2>$null
        if ($LASTEXITCODE -ne 0) { return $null }
    }
    # NUL-separated through the shared reader, and no path trimmed (feature 207 round 5 sweep, group #12). Without the
    # reader the answer is unknown.
    if (-not (Get-Command -Name 'Invoke-SpecrewGitNulRecords' -ErrorAction SilentlyContinue)) { return $null }
    $diffRun = Invoke-SpecrewGitNulRecords -ProjectRoot $root -Arguments @('diff', '--name-only', '-z', '--no-renames', $ReviewedDigest, $CurrentDigest)
    if (-not $diffRun.Ok) { return $null }
    return @($diffRun.Records)
}

function Test-ReviewCampaignResultReleasesBoundary {
    # "Would this result reach a boundary-releasing route?" - ONE definition, consumed twice below, so
    # the pause guard and the boundary-clean return can never answer it differently. The sequential
    # gates between them stay sequential on purpose: each one owes the consumer a DIFFERENT message
    # about why their review does not release the boundary, which a single predicate cannot give.
    [CmdletBinding()]
    param([AllowNull()]$Result, [Parameter(Mandatory)][AllowEmptyString()][string]$CurrentDigest)

    if ($null -eq $Result) { return $false }
    return (
        (Test-ReviewCampaignResultIsCompleteCurrent -Result $Result -CurrentDigest $CurrentDigest) -and
        [string]$Result.verdict -ceq 'pass' -and
        [bool]$Result.can_approve_current
    )
}

function Test-ReviewCampaignResultIsCompleteCurrent {
    # Everything a result needs before its VERDICT is even worth reading. Split out because a clean pass is not
    # the only boundary-releasing shape: a findings result with a recorded human acceptance releases too, and
    # both need this same conjunction first.
    [CmdletBinding()]
    param([AllowNull()]$Result, [Parameter(Mandatory)][AllowEmptyString()][string]$CurrentDigest)

    if ($null -eq $Result) { return $false }
    return (
        [string]$Result.target_digest -ceq $CurrentDigest -and
        [string]$Result.currentness -ceq 'current' -and
        [string]$Result.completion -ceq 'complete' -and
        [string]$Result.validation -ceq 'valid' -and
        [string]$Result.runtime_outcome -cne 'timed-out'
    )
}

function Test-ReviewCampaignResultAuthorizesOnItsOwnTerms {
    # Complete, valid, contained and ended, whatever files it reviewed: what the records-only rule keeps and what fix forward
    # builds on (feature 207 iteration 003 T012). Never can_approve_current, which carries currentness (W74).
    [OutputType([bool])]
    param([Parameter(Mandatory)]$Result)
    return ([string](Get-ReviewAuthorityProperty -Object $Result -Name 'runtime_outcome') -ceq 'completed' -and
        [string](Get-ReviewAuthorityProperty -Object $Result -Name 'completion') -ceq 'complete' -and
        [string](Get-ReviewAuthorityProperty -Object $Result -Name 'validation') -ceq 'valid' -and
        [string](Get-ReviewAuthorityProperty -Object $Result -Name 'verdict') -cin @('pass', 'findings') -and
        [string](Get-ReviewAuthorityProperty -Object $Result -Name 'containment') -ceq 'verified' -and
        [bool](Get-ReviewAuthorityProperty -Object $Result -Name 'termination_verified'))
}

function Test-ReviewCampaignResultCorrectionRequired {
    # Whether the human asked for a correction of exactly this result, at the files it reviewed.
    [OutputType([bool])]
    param([Parameter(Mandatory)]$Result, [AllowNull()][AllowEmptyCollection()][object[]]$HumanDispositions = @(), [Parameter(Mandatory)][string]$CampaignId)
    return (@($HumanDispositions | Where-Object {
                (Test-ReviewAuthorityContractObject -ContractName HumanDispositionFact -InputObject $_ -ExpectedCampaignId $CampaignId -ExpectedRunId ([string]$Result.run_id) -ExpectedTargetDigest ([string]$Result.target_digest)).valid -and
                [string]$_.decision -ceq 'require-correction'
            }).Count -gt 0)
}

function Test-ReviewCampaignResultHasGatingFindingOpen {
    # Feature 207 iteration 002 T006 (FR-064, E216): ONE definition of "this result still has a blocking or major finding
    # open", for the release at the reviewed files and for the records-only rule. A result's own list keeps a finding
    # open for ever; whether it is still open is the campaign's finding ledger's to say (Get-ReviewCampaignOpenFindings),
    # where the human's typed `defer finding` or `drop finding` line closes it. Both rules read the list alone, so a
    # review whose every finding the human had deferred ended clean for the review loop and signed nothing off here,
    # and the human paid one more typed line.
    #
    # -LedgerOpenFindingKeys $null means the ledger could not be read: every finding the result lists as open counts,
    # as before (fail closed). `fix finding` keeps a finding open in the ledger, so it still counts.
    [OutputType([bool])]
    param([Parameter(Mandatory)]$Result, [AllowNull()]$LedgerOpenFindingKeys = $null)
    foreach ($finding in @(@(Get-ReviewAuthorityProperty -Object $Result -Name 'findings') | ForEach-Object { $_ } | Where-Object { $null -ne $_ })) {
        if ([string]$finding.resolution -cne 'open' -or [string]$finding.severity -notin @('blocking', 'major')) { continue }
        if ($null -eq $LedgerOpenFindingKeys) { return $true }
        if ($LedgerOpenFindingKeys.Contains([string](Get-ReviewCampaignFindingKey -Finding $finding))) { return $true }
    }
    return $false
}

function Test-ReviewCampaignEmptyFindingsListIsExplained {
    # Feature 207 iteration 003 T005 (FR-095): ONE definition of "this verdict of findings with an empty list is explained",
    # for the review of the files exactly as they are and for the records-only rule. A last round that reports nothing new
    # and answers an earlier finding still-open returns the verdict findings with no finding listed; the sign-off read that
    # as the inconsistent review of the 2026-11-09 ruling in both places, after the human had deferred the finding by
    # its typed line, and it cost a partial sign-off line (met on feature 207 iteration 002).
    #
    # Explained means: the round's stored answers (finding_resolutions) hold at least one still-open answer, and every
    # still-open answer names a finding the campaign's ledger knows, open or closed by the human's typed line. It is the
    # rule the intake applies to a candidate, read again here against the ledger. This function releases nothing: an
    # explained list goes on to the same lines as a list of follow-ups, and a finding still open holds the sign-off there.
    #
    # THE EDGE, ON PURPOSE (the reviewer session's ruling, 2026-12-31): one still-open answer on an id the ledger does not
    # know is enough to refuse. That is the reviewer saying something is open that no list holds; the round's report keeps
    # such an answer and names it as unmatched, which is harmless only because this still refuses. No answers, or answers
    # that are all resolved, explain nothing. Either set $null means the ledger was not read: not explained (fail closed).
    #
    # The known set grows with what the reviewer is shown: a campaign that is given findings carried into it counts their
    # ids here, so that an answer on a finding the reviewer was shown is never the cause of this refusal.
    [OutputType([bool])]
    param([Parameter(Mandatory)]$Result, [AllowNull()]$LedgerOpenFindingKeys = $null, [AllowNull()]$LedgerDecidedFindingKeys = $null)
    if ($null -eq $LedgerOpenFindingKeys -or $null -eq $LedgerDecidedFindingKeys) { return $false }
    # The property reader returns an array unenumerated: assigned first, then piped, so each answer is its own item.
    $answers = Get-ReviewAuthorityProperty -Object $Result -Name 'finding_resolutions'
    $named = 0
    foreach ($answer in @($answers | ForEach-Object { $_ } | Where-Object { $null -ne $_ -and $_ -isnot [string] })) {
        if (-not [string]::Equals([string](Get-ReviewAuthorityProperty -Object $answer -Name 'status'), 'still-open', [StringComparison]::Ordinal)) { continue }
        $answeredId = [string](Get-ReviewAuthorityProperty -Object $answer -Name 'finding_id')
        if (-not ($LedgerOpenFindingKeys.Contains($answeredId) -or $LedgerDecidedFindingKeys.Contains($answeredId))) { return $false }
        $named++
    }
    return ($named -gt 0)
}

function Test-ReviewCampaignDispositionAcceptsResult {
    # ONE definition of "the human has explicitly accepted this exact result", consumed by the pause guard and
    # by the boundary-human-disposition return, so the two cannot disagree about whether a decision was made.
    # A require-correction anywhere in the matching set wins over an acceptance - a human who asked for a fix
    # has not accepted, whatever else they also said.
    [CmdletBinding()]
    param(
        [AllowNull()][object[]]$HumanDispositions,
        [Parameter(Mandatory)][string]$CampaignId,
        [Parameter(Mandatory)][AllowEmptyString()][string]$RunId,
        [Parameter(Mandatory)][AllowEmptyString()][string]$CurrentDigest
    )

    if ($null -eq $HumanDispositions -or @($HumanDispositions).Count -eq 0) { return $false }
    $matching = @($HumanDispositions | Where-Object {
            (Test-ReviewAuthorityContractObject -ContractName HumanDispositionFact -InputObject $_ `
                    -ExpectedCampaignId $CampaignId -ExpectedRunId $RunId -ExpectedTargetDigest $CurrentDigest).valid
        })
    if (@($matching | Where-Object { [string]$_.decision -ceq 'require-correction' }).Count -gt 0) { return $false }
    return (@($matching | Where-Object { [string]$_.decision -ceq 'accept-current' }).Count -gt 0)
}

function Format-ReviewCampaignFixForwardHint {
    # What the crew does next about the open findings that have no recorded fix, when the iteration is not before a release.
    # '' when it is, or when there is none.
    [OutputType([string])]
    param([AllowNull()]$FixForward)
    if ($null -eq $FixForward -or [bool]$FixForward.before_release -or @($FixForward.unfixed).Count -eq 0) { return '' }
    return ('This iteration is not before a release, so its review sign-off opens without another round once each of these is fixed and the fix is recorded, or the human defers or drops it. Record a fix after its commit: {0}' -f
        (@($FixForward.unfixed | ForEach-Object { 'specrew review --record-fix {0} --commit <commit>' -f [string]$_.finding_id }) -join '; '))
}

function Resolve-ReviewCampaignVerdictPacketDecision {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$CampaignId,
        [Parameter(Mandatory)][string]$CurrentDigest,
        # The project root the delta below belongs to. Absent, the records-only classification fails
        # CLOSED (stales) rather than guessing a machinery list - see Test-ReviewCampaignDeltaIsRecordsOnly.
        [AllowNull()][AllowEmptyString()][string]$RepoRoot,
        # The ACTIVE feature, so its PROCESS RECORDS can be told apart from its requirement- and
        # design-bearing artifacts, and from another feature's tree entirely. Absent -> nothing under
        # specs/ counts as records (fail closed).
        [AllowNull()][AllowEmptyString()][string]$FeatureId,
        [AllowEmptyCollection()][string[]]$OrderedRunIds = @(),
        [AllowEmptyCollection()][object[]]$Results = @(),
        [AllowNull()]$ActiveRun,
        [AllowEmptyCollection()][object[]]$HumanDispositions = @(),
        # T003 / FR-009: the paths that changed since the latest result. A delta touching only the
        # methodology machinery or the lifecycle records tree is not reviewable content, so it must
        # not stale a reviewed state - DRIFT-199-I001-013 caught this twice in one session, once when
        # a commit containing nothing but the drift log invalidated the review that produced it.
        # $null (unknown) fails CLOSED and stales as before: absence of evidence is not evidence.
        [AllowNull()][object[]]$ChangedPathsSinceResult = $null,
        # FR-009 ON THE IN-FLIGHT PATH (maintainer ruling 2026-08-11, DRIFT-199-I001-036). The same
        # question as ChangedPathsSinceResult, asked against the RUNNING round's frozen target instead
        # of the last published result. It needs its own baseline: while a round is in flight the newest
        # reviewed tree is that round's target, not the previous result's.
        #
        # This closes DRIFT-199-I001-013 on the path it was never applied to. The terminal branch below
        # has exempted records-only deltas since T003; this branch compared digests exactly, so writing
        # down what a review is about invalidated the review that was running - and every
        # governance-required commit during a round made the human pay for a round they could not use.
        # $null (unknown) fails CLOSED and stales, exactly as on the terminal path.
        [AllowNull()][object[]]$ChangedPathsSinceActiveRun = $null,
        # T003 / FR-007: the recorded signoff-gate decision. T067's two-governor collision made an
        # agent adjudicate between a gate that said allow and a surface that said blocked - a call a
        # consumer cannot make. The surface consults the record instead of contradicting it.
        [AllowNull()]$SignoffGateDecision = $null,
        # T003: a pending pause on the CURRENT tree is a sanctioned quiet state (the maintainer's
        # architecture-lens addition). A superseded pause - one describing a tree that has moved on -
        # confers nothing, because a stale pause would SILENCE the surface rather than nag it.
        [AllowNull()]$PendingPause = $null,
        # Feature 207 iteration 002 T006 (FR-064, E216): the keys of the findings the campaign's ledger still holds open
        # (a set), or $null when the ledger was not read. See Test-ReviewCampaignResultHasGatingFindingOpen.
        [AllowNull()]$LedgerOpenFindingKeys = $null,
        # Feature 207 iteration 003 T005 (FR-095): the keys of the findings the human's typed defer or drop line closed (a
        # set), or $null when the ledger was not read. See Test-ReviewCampaignEmptyFindingsListIsExplained.
        [AllowNull()]$LedgerDecidedFindingKeys = $null,
        # Feature 207 iteration 002 T028 (FR-078): the pending stop is a question the crew asked, and the human deferred
        # or dropped at least one finding by a typed line since it was raised (Test-ReviewCampaignAskStopAnsweredByLines).
        [bool]$AskStopAnsweredByLines = $false,
        # Feature 207 iteration 003 T012 (FR-083): Get-ReviewCampaignFixForward, or $null when it could not be read; the files
        # then ask for a round after a change, as before.
        [AllowNull()]$FixForward = $null
    )
    if (-not (Test-ReviewAuthorityIdentifier -Value $CampaignId -Kind campaign) -or [string]::IsNullOrWhiteSpace($CurrentDigest)) {
        return New-ReviewCampaignVerdictPacketDecision -Route 'review-failure' -Reason 'campaign-or-digest-invalid' -Message 'Specrew cannot tell which review this is, or what state your files are in, so it cannot ask you for a decision yet.' -CampaignId $CampaignId -TargetDigest $CurrentDigest -ImplementerAction 'repair-review-state'
    }
    $byRun = @{}
    foreach ($result in @($Results)) {
        $validation = Test-ReviewAuthorityContractObject -ContractName ReviewResult -InputObject $result -ExpectedCampaignId $CampaignId
        if (-not $validation.valid) {
            return New-ReviewCampaignVerdictPacketDecision -Route 'review-failure' -Reason ('campaign-result-invalid:' + $validation.category) -Message 'Campaign result authority is malformed or identity-mismatched; no lifecycle verdict may be requested.' -CampaignId $CampaignId -TargetDigest $CurrentDigest -ImplementerAction 'repair-review-state'
        }
        $runId = [string]$result.run_id
        if ($byRun.ContainsKey($runId)) {
            return New-ReviewCampaignVerdictPacketDecision -Route 'review-failure' -Reason 'duplicate-terminal-result-for-run' -Message 'Conflicting terminal results exist for one run; review authority fails closed.' -CampaignId $CampaignId -RunId $runId -TargetDigest $CurrentDigest -ImplementerAction 'repair-review-state'
        }
        $byRun[$runId] = $result
    }
    $ordered = [Collections.Generic.List[string]]::new()
    foreach ($runId in @($OrderedRunIds)) {
        if (-not (Test-ReviewAuthorityIdentifier -Value $runId -Kind run) -or $ordered.Contains($runId)) {
            return New-ReviewCampaignVerdictPacketDecision -Route 'review-failure' -Reason 'campaign-run-order-invalid' -Message 'Campaign run order is malformed or ambiguous; review authority fails closed.' -CampaignId $CampaignId -TargetDigest $CurrentDigest -ImplementerAction 'repair-review-state'
        }
        $ordered.Add($runId) | Out-Null
    }

    if ($null -ne $ActiveRun) {
        $activeValidation = Test-ReviewAuthorityContractObject -ContractName ReviewRun -InputObject $ActiveRun -ExpectedCampaignId $CampaignId
        if (-not $activeValidation.valid) {
            return New-ReviewCampaignVerdictPacketDecision -Route 'review-failure' -Reason 'active-run-invalid' -Message 'The active campaign run is malformed; review authority fails closed.' -CampaignId $CampaignId -TargetDigest $CurrentDigest -ImplementerAction 'repair-review-state'
        }
        $activeRunId = [string]$ActiveRun.run_id
        if ($byRun.ContainsKey($activeRunId)) {
            return New-ReviewCampaignVerdictPacketDecision -Route 'review-failure' -Reason 'terminal-result-still-has-active-claim' -Message 'A terminal result exists while its run claim is still active; reconciliation must retire the claim before signoff.' -CampaignId $CampaignId -RunId $activeRunId -TargetDigest $CurrentDigest -ImplementerAction 'reconcile-run-claim'
        }
        if ([string]$ActiveRun.target_digest -ceq $CurrentDigest) {
            return New-ReviewCampaignVerdictPacketDecision -Route 'review-running' -Reason 'current-review-in-flight' -Message 'A review of your files as they are now is still running; there is nothing for you to decide yet.' -CampaignId $CampaignId -RunId $activeRunId -TargetDigest $CurrentDigest -ImplementerAction 'poll-existing-run'
        }
        # The tree moved while the round runs - but a records-only move is not reviewable content, and
        # the running round still covers the code. Same predicate, same fail-closed default, as the
        # terminal path: the exemption exists so that WRITING DOWN what a review is about cannot
        # invalidate that review, and a round in flight has exactly the same claim to it.
        if ($null -ne $ChangedPathsSinceActiveRun -and
            (Test-ReviewCampaignDeltaIsRecordsOnly -ChangedPaths $ChangedPathsSinceActiveRun -RepoRoot $RepoRoot -FeatureId $FeatureId -ReviewedTree ([string]$ActiveRun.target_digest) -CurrentTree $CurrentDigest)) {
            return New-ReviewCampaignVerdictPacketDecision -Route 'review-running' -Reason 'current-review-in-flight-records-only-delta' -Message 'A review of your files is still running; only governance and records files have changed since it started, so it still covers your project. There is nothing for you to decide yet.' -CampaignId $CampaignId -RunId $activeRunId -TargetDigest $CurrentDigest -ImplementerAction 'poll-existing-run'
        }
        return New-ReviewCampaignVerdictPacketDecision -Route 'review-stale' -Reason 'in-flight-review-target-moved' -Message 'The review that is running started from an earlier version of your files, so it cannot sign off what you have now.' -CampaignId $CampaignId -RunId $activeRunId -TargetDigest $CurrentDigest -ImplementerAction 'complete-or-reconcile-then-rerun-current'
    }

    # A pause recorded against the CURRENT tree is a decision already sitting with the human. Nagging
    # for a review there would ask them to spend on a question they are mid-answer to.
    #
    # The quiet rule comes from Test-ReviewCampaignPendingPauseQuiet rather than being re-decided
    # here. An inline copy of the comparison was the shadowing class in miniature: two
    # implementations of one rule, and the SILENCING direction is where a divergence does real harm -
    # a stale pause that still confers quiet suppresses the surface on a tree it never described.
    #
    # ...AND A PAUSE NEVER SUPPRESSES A BOUNDARY-RELEASING RESULT. This ordering was latent while the
    # consult was inert and became a wedge the moment it went live: T001 makes EVERY round end in a
    # pause, so after any completed round a pending pause and that round's clean pass describe the
    # same tree simultaneously. Quieting there left the human holding a decision with no packet to
    # answer it through - the boundary packet IS how they answer - which is the wedge class this
    # feature exists to remove, arriving from the direction the pause rule was meant to protect.
    # What the pause legitimately suppresses is a DEMAND: do not nag for another review or
    # disposition while one is already sitting with them. Releasing what they need in order to answer
    # is not a demand. Caught by T051's own fixture rather than by reasoning.
    $pauseQuiets = (Test-ReviewCampaignPendingPauseQuiet -PendingPause $PendingPause -CurrentDigest $CurrentDigest).confers_quiet
    if ($pauseQuiets -and $ordered.Count -gt 0) {
        $newestRunId = $ordered[$ordered.Count - 1]
        if ($byRun.ContainsKey($newestRunId)) {
            $newest = $byRun[$newestRunId]
            # A CLEAN pass is not the only boundary-releasing shape. A findings result the human has explicitly
            # ACCEPTED releases too - and an acceptance IS an answer to the pause, recorded through a different
            # instrument. Exempting only the clean pass left that case wedged in exactly the way the clean case
            # was: the human answers, and the surface keeps telling them a decision is outstanding.
            if (Test-ReviewCampaignResultReleasesBoundary -Result $newest -CurrentDigest $CurrentDigest) {
                $pauseQuiets = $false
            }
            elseif ((Test-ReviewCampaignResultIsCompleteCurrent -Result $newest -CurrentDigest $CurrentDigest) -and
                [string]$newest.verdict -ceq 'findings' -and
                (Test-ReviewCampaignDispositionAcceptsResult -HumanDispositions $HumanDispositions -CampaignId $CampaignId -RunId $newestRunId -CurrentDigest $CurrentDigest)) {
                $pauseQuiets = $false
            }
            # Feature 207 iteration 002, review round 1 (finding-26d63f117f511726): THE THIRD RELEASING SHAPE. Since T006
            # (FR-064) a findings result releases the sign-off when the campaign's ledger holds none of its blocking or
            # major findings open: the human deferred or dropped each by a typed line. Those lines are the answer to the
            # stop of the round that reported them, and they are written outside the reviewed files, so the stop is still
            # on the current files; the review loop reads it as closed and this guard did not, and the sign-off said a
            # decision was outstanding before it reached the ledger check below. With the ledger not read ($null) the
            # stop holds, as before. A finding answered `fix`, or one whose disposition has no stored line, is open in
            # the ledger and keeps the stop. Only the budget stop is released this way: it is the one stop that is about
            # the open findings, and the review loop closes it by the same rule (Get-ReviewCampaignOpenStop). A stop of
            # another kind asks something else and holds until its own answer.
            # Feature 207 iteration 002 T028 (FR-078): one more stop is about the open findings, the question the crew asked
            # about them. The human who typed a deferral or a drop for each finding has answered it finding by finding, and
            # was told that a decision is outstanding. It releases the same way, by the same ledger check, once such lines
            # were applied since it was raised; with a blocking or major finding still open it holds.
            elseif (([string](Get-ReviewAuthorityProperty -Object $PendingPause -Name 'stop_kind') -ceq 'a-budget-spent' -or $AskStopAnsweredByLines) -and
                (Test-ReviewCampaignResultIsCompleteCurrent -Result $newest -CurrentDigest $CurrentDigest) -and
                [string]$newest.verdict -ceq 'findings' -and $null -ne $LedgerOpenFindingKeys -and
                -not (Test-ReviewCampaignResultHasGatingFindingOpen -Result $newest -LedgerOpenFindingKeys $LedgerOpenFindingKeys)) {
                $pauseQuiets = $false
            }
        }
    }
    if ($pauseQuiets) {
        return New-ReviewCampaignVerdictPacketDecision -Route 'pause-pending' -Reason 'human-pause-decision-outstanding' -Message 'This review is waiting for your decision; nothing is running and nothing is being spent.' -CampaignId $CampaignId -RunId ([string](Get-ReviewAuthorityProperty -Object $PendingPause -Name 'run_id')) -TargetDigest $CurrentDigest -ImplementerAction 'await-human-pause-decision'
    }

    if ($ordered.Count -eq 0) {
        # W52: if the human deliberately deferred coverage to the review phase, this refusal is the
        # review phase - the ask must say the absence was CHOSEN and is now due, not imply nobody
        # noticed. The deferral fact is the store's distinction between the two.
        $w52DeferralNote = ''
        if (Get-Command -Name 'Get-SpecrewCoverageDeferralAuthorization' -ErrorAction SilentlyContinue) {
            try {
                $w52Deferral = Get-SpecrewCoverageDeferralAuthorization -ProjectRoot $RepoRoot
                if ($null -ne $w52Deferral) {
                    $w52DeferralNote = (' You deferred coverage on {0} ("{1}") - that deferral ran until the review phase, and the review phase is now, so the round is due.' -f ([string]$w52Deferral.observed_at), [string]$w52Deferral.verdict_text)
                }
            }
            catch { $null = $_ }
        }
        return New-ReviewCampaignVerdictPacketDecision -Route 'review-required' -Reason 'no-authoritative-campaign-result' -Message ('No completed review covers your files as they are now. Run the review: specrew review --live. The review budget approved with the implementation pays for the round.' + $w52DeferralNote) -CampaignId $CampaignId -TargetDigest $CurrentDigest -ImplementerAction 'request-authorized-review'
    }

    # A newer claimed invocation supersedes every older result, including an older clean result.
    # Otherwise a final timed-out/partial review (for example T061's signoff harness) could silently
    # fall back to an earlier pass. A claimed run without its terminal result is recovery work, not
    # permission to select around the gap.
    $latestRunId = $ordered[$ordered.Count - 1]
    if (-not $byRun.ContainsKey($latestRunId)) {
        return New-ReviewCampaignVerdictPacketDecision -Route 'review-failure' -Reason 'latest-claimed-run-missing-result' -Message 'The latest claimed campaign run has no terminal result; reconciliation must close the gap before signoff.' -CampaignId $CampaignId -RunId $latestRunId -TargetDigest $CurrentDigest -ImplementerAction 'reconcile-run-claim'
    }
    $latest = $byRun[$latestRunId]
    if ([string]$latest.target_digest -cne $CurrentDigest -or [string]$latest.currentness -ceq 'snapshot-moved') {
        # FR-007: a recorded gate decision for THIS tree is authority, not an opinion to argue with.
        if ($null -ne $SignoffGateDecision -and
            [string](Get-ReviewAuthorityProperty -Object $SignoffGateDecision -Name 'decision') -ceq 'allow' -and
            [string](Get-ReviewAuthorityProperty -Object $SignoffGateDecision -Name 'reviewed_digest') -ceq $CurrentDigest) {
            # -RenderBoundaryPacket $true, because line ~1007 maps this flag DIRECTLY to allow/block and
            # it defaults to $false. Without it this branch said "Your review is signed off for the files
            # as they are now" and returned a BLOCK - the message and the decision contradicting each
            # other, with the message being the true one. A recorded allow for THIS exact tree is
            # authority (FR-007); projecting it back into a block wedges sign-off against the store's own
            # record.
            return New-ReviewCampaignVerdictPacketDecision -Route 'review-current' -Reason 'signoff-gate-allow-recorded' -Message 'Your review is signed off for the files as they are now.' -CampaignId $CampaignId -RunId $latestRunId -TargetDigest $CurrentDigest -GateAllows $true -ImplementerAction 'proceed'
        }
        # Feature 207 iteration 003 T012 (FR-083): FIX FORWARD. In an iteration that is not before a release, a last result that
        # is complete, valid and contained signs off the changed files when no blocking or major finding is open without a
        # recorded fix. The fixes are named to the human and given to the next review. An inconsistent review and a human's
        # require-correction for that result hold, as they do below.
        $fixedForward = $false
        if ($null -ne $FixForward -and -not [bool]$FixForward.before_release -and @($FixForward.unfixed).Count -eq 0 -and
            [string]$latest.target_digest -cne $CurrentDigest -and $null -ne $ChangedPathsSinceResult -and
            (Test-ReviewCampaignResultAuthorizesOnItsOwnTerms -Result $latest)) {
            $forwardListed = @(@(Get-ReviewAuthorityProperty -Object $latest -Name 'findings') | ForEach-Object { $_ } | Where-Object { $null -ne $_ })
            $forwardInconsistent = ([string]$latest.verdict -ceq 'findings' -and $forwardListed.Count -eq 0 -and
                -not (Test-ReviewCampaignEmptyFindingsListIsExplained -Result $latest -LedgerOpenFindingKeys $LedgerOpenFindingKeys -LedgerDecidedFindingKeys $LedgerDecidedFindingKeys))
            $fixedForward = (-not $forwardInconsistent -and -not (Test-ReviewCampaignResultCorrectionRequired -Result $latest -HumanDispositions $HumanDispositions -CampaignId $CampaignId))
        }
        $fixedForwardDecision = {
            New-ReviewCampaignVerdictPacketDecision -Route 'review-current' -Reason 'fixed-after-the-round' -Message 'The files changed after the last review round, and no review round has seen those changes. This iteration is not before a release, as its plan says, so its review can be signed off; the next review starts with the fixes.' -CampaignId $CampaignId -RunId $latestRunId -TargetDigest $CurrentDigest -GateAllows $true -ImplementerAction 'proceed'
        }
        # FR-009: only reviewable content stales a review. Machinery and the lifecycle records tree
        # are not reviewable content, so recording what a review found cannot invalidate it.
        if ($null -ne $ChangedPathsSinceResult -and
            (Test-ReviewCampaignDeltaIsRecordsOnly -ChangedPaths $ChangedPathsSinceResult -RepoRoot $RepoRoot -FeatureId $FeatureId -ReviewedTree ([string]$latest.target_digest) -CurrentTree $CurrentDigest)) {
            # THE EXEMPTION PRESERVES AN ALREADY-AUTHORIZING RESULT; IT NEVER PROMOTES ONE.
            #
            # My own regression, found by round 5. Setting GateAllows here unconditionally meant a
            # reviewer that TIMED OUT or published a partial/invalid findings result, followed by a
            # drift-log commit, produced a digest differing only by that record - and this branch handed
            # the signoff gate an ALLOW for a result that could never have authorized anything. The
            # records-only rule is about STALENESS, not about authority: it says a records commit does
            # not take your review away. It must not be able to give you one you never had.
            #
            # So the allow is conditional on the result being one that authorizes on its own terms. When
            # it is not, this falls through to the ordinary handling, which stales - the safe direction.
            # W74 / round-30 finding, graded BLOCKING: NOT `can_approve_current` - IT CARRIES CURRENTNESS.
            #
            # That flag is composed at ingest as (complete AND currentness='current' AND verdict='pass'
            # AND termination verified). Currentness is stamped SNAPSHOT-EXACT, so a records-only commit
            # landing WHILE the reviewer runs makes it false for a complete, valid, passing, contained
            # result - and this branch then refused to preserve the very pass it exists to preserve.
            # Governance requires records commits; each one could invalidate the round that was running,
            # and so could the next retry.
            #
            # The currentness half is already supplied here, and better: the records-only delta above is
            # a VERIFIED SOURCE-AWARE comparison, not a frozen flag. So this asks only the other half -
            # does the result authorize on its own terms - spelled out rather than borrowed:
            # complete, valid, passing, contained. The round-5 rule is untouched: this preserves an
            # authorizing result and still cannot promote one.
            #
            # THE SIBLING OF THE READER FIXED ONE COMMIT EARLIER (W72), missed under method rule 10 in
            # the same commit that recorded it.
            $recordsOnlyAuthorizes = Test-ReviewCampaignResultAuthorizesOnItsOwnTerms -Result $latest
            # Feature 203 T008 (cf2285d7's sibling, FR-004, FR-009): a review whose findings are all non-gating authorizes on its
            # own terms - it releases on the exact digest - so a records commit must not take it away either. Same rule as that
            # release: no open blocking or major finding, and no identity-bound require-correction for the reviewed tree. The
            # campaign's open-finding ledger is still consulted after this route, so a finding still open keeps it from release.
            if ($recordsOnlyAuthorizes -and [string](Get-ReviewAuthorityProperty -Object $latest -Name 'verdict') -ceq 'findings') {
                # A findings verdict that lists none is an inconsistent review (maintainer, 2026-11-09), never one that authorizes.
                $listed = @(@(Get-ReviewAuthorityProperty -Object $latest -Name 'findings') | ForEach-Object { $_ } | Where-Object { $null -ne $_ })
                # Feature 207 iteration 003 T005 (FR-095): unless the round's stored answers explain the empty list.
                $emptyList = ($listed.Count -eq 0 -and
                    -not (Test-ReviewCampaignEmptyFindingsListIsExplained -Result $latest -LedgerOpenFindingKeys $LedgerOpenFindingKeys -LedgerDecidedFindingKeys $LedgerDecidedFindingKeys))
                # Feature 207 iteration 002 T006 (FR-064, E216): open by the campaign's ledger, not by the result's own list.
                $gatingOpen = Test-ReviewCampaignResultHasGatingFindingOpen -Result $latest -LedgerOpenFindingKeys $LedgerOpenFindingKeys
                $correctionRequired = Test-ReviewCampaignResultCorrectionRequired -Result $latest -HumanDispositions $HumanDispositions -CampaignId $CampaignId
                # Feature 203 T022 (F4; DRIFT-078, DRIFT-091): THE HUMAN'S STOP AUTHORIZES ON ITS OWN TERMS TOO. An accept-current
                # disposition recorded for this result at the digest it reviewed is the human's answer to its open findings -
                # the same answer that releases it on that exact digest - so the review record the sign-off sync itself
                # demands, committed after the stop, must not take it away and cost a second typed line. Only for a records-only
                # difference (this branch); a code change after the stop still stales, and require-correction still wins.
                $humanAccepted = Test-ReviewCampaignDispositionAcceptsResult -HumanDispositions $HumanDispositions -CampaignId $CampaignId `
                    -RunId $latestRunId -CurrentDigest ([string]$latest.target_digest)
                # Round 4 of 203 iteration 002's review (finding-4fa0bbeaf9c0ec00): the empty list stays a refusal outside the
                # human-acceptance alternative, as it is at the exact digest; a human acceptance answers listed findings, and
                # an inconsistent review has none to answer. The partial-coverage override and its carried form
                # (Get-SpecrewCarriedSignoffOverrideAuthorization; the explicit override below) are the documented human
                # escape hatch, not bypasses of this rule.
                $recordsOnlyAuthorizes = ((-not $emptyList) -and ((-not $gatingOpen -and -not $correctionRequired) -or $humanAccepted))
            }
            if (-not $recordsOnlyAuthorizes) {
                if ($fixedForward) { return (& $fixedForwardDecision) }
                return New-ReviewCampaignVerdictPacketDecision -Route 'review-stale' -Reason 'records-only-delta-over-non-authorizing-result' -Message 'Only governance and records files changed since your last review, but that review did not finish with a result that can sign anything off. Run a fresh review of your files as they are now: specrew review --live' -CampaignId $CampaignId -RunId $latestRunId -TargetDigest $CurrentDigest -ImplementerAction 'request-current-digest-review'
            }
            return New-ReviewCampaignVerdictPacketDecision -Route 'review-current' -Reason 'records-only-delta-does-not-stale' -Message 'Only governance and records files changed since your review, so it still covers your project.' -CampaignId $CampaignId -RunId $latestRunId -TargetDigest $CurrentDigest -GateAllows $true -ImplementerAction 'proceed'
        }
        if ($fixedForward) { return (& $fixedForwardDecision) }
        # T010 / FR-015, FR-016. MEASURED four times in one reviewer session: every word of the old
        # sentence was true and the reader still could not act, because the two facts that resolve it
        # were missing.
        #
        # (1) WHOSE result it is - and the FIRST attempt at this got the mechanism wrong, so the
        #     corrected version is recorded here. The observed block named `run-f198-beta2-...-certify`
        #     during beta3 work, which reads as a beta2 result leaking in. It is NOT: results are
        #     validated with -ExpectedCampaignId above, so a foreign-campaign result returns
        #     review-failure and can never reach this branch. What actually happened is a RUN ID whose
        #     TEXT names another feature (an explicit --run-id) inside THIS campaign. So the fix is not
        #     a conditional "belongs to a different review" - that case is unreachable - it is to state
        #     unconditionally which campaign the result belongs to, so a misleading run id cannot imply
        #     otherwise. The reader then sees the run id and its true owner in the same sentence.
        # (2) WHO CAN CLEAR IT. The only remediation, `request-current-digest-review`, is addressed to
        #     the implementer. A reader in any other role holds an instruction they cannot execute, so
        #     the block re-fires at every stop - and a block correctly declined every time trains people
        #     to stop reading blocks, which is how the one that matters gets missed.
        #
        # The structured `implementer_action` is UNCHANGED; only the human sentence gains these clauses.
        $latestCampaignId = [string](Get-ReviewAuthorityProperty -Object $latest -Name 'campaign_id')
        $ownership = if (-not [string]::IsNullOrWhiteSpace($latestCampaignId)) {
            ' That result belongs to this review ({0}) - whatever its run name suggests - so it is about your own earlier snapshot, not another project.' -f $latestCampaignId
        }
        else { '' }
        $staleMessage = 'The latest campaign result remains useful evidence but targets a moved or earlier snapshot and cannot authorize the current tree.' +
        $ownership +
        ' If you are not the person running reviews for this project, this is advisory: there is nothing here for you to run, and it does not block your work.'
        # Feature 207 iteration 003 T012 (FR-087): what is missing for the sign-off to open without a round.
        $forwardHint = Format-ReviewCampaignFixForwardHint -FixForward $FixForward
        if ($forwardHint) { $staleMessage += ' ' + $forwardHint }
        return New-ReviewCampaignVerdictPacketDecision -Route 'review-stale' -Reason 'latest-result-not-current' -Message $staleMessage -CampaignId $CampaignId -RunId $latestRunId -TargetDigest $CurrentDigest -ImplementerAction 'request-current-digest-review'
    }
    if ([string]$latest.runtime_outcome -ceq 'timed-out') {
        # FR-018: a consumer who loses a review to the budget must be told which setting to change.
        # Shape: what happened -> what it means for their project -> the exact next step.
        return New-ReviewCampaignVerdictPacketDecision -Route 'review-timeout' -Reason 'latest-review-timed-out' -Message (
            'The review ran out of time before it finished (' + [string]$latest.failure_reason + '), so it produced no usable result. ' +
            'Reviews of this size often need a longer window: raise co_review_timeout_seconds in .specrew/config.yml, ' +
            'or pass --timeout-seconds on the next run, then run the review again.'
        ) -CampaignId $CampaignId -RunId $latestRunId -TargetDigest $CurrentDigest -ImplementerAction 'rerun-within-budget'
    }
    # SPECREW-AUTHORITY-CONSUMER: review-result-produced
    # Feature 203 T008 step (iii) (maintainer ruling 2026-11-09): one answer to "did a complete review come back" -
    # review_collected, as the engine reads it; a result written before T008 has none, and its completion stands in.
    $latestCollected = if ((Get-ReviewAuthorityPropertyNames -Object $latest) -contains 'review_collected') { [bool](Get-ReviewAuthorityProperty -Object $latest -Name 'review_collected') } else { [string]$latest.completion -ceq 'complete' }
    if (-not $latestCollected) {
        return New-ReviewCampaignVerdictPacketDecision -Route 'review-partial' -Reason 'latest-review-incomplete' -Message 'The latest review did not complete, so it cannot clear your files, and any findings it reported stay open. The next round runs within the review budget approved with the implementation; nothing is needed from you for it.' -CampaignId $CampaignId -RunId $latestRunId -TargetDigest $CurrentDigest -ImplementerAction 'use-partial-findings-and-request-rerun-grant'
    }
    if ([string]$latest.validation -cne 'valid' -or [string]$latest.currentness -cne 'current') {
        return New-ReviewCampaignVerdictPacketDecision -Route 'review-failure' -Reason ('latest-review-' + [string]$latest.runtime_outcome) -Message ('The campaign review failed: ' + [string]$latest.failure_reason) -CampaignId $CampaignId -RunId $latestRunId -TargetDigest $CurrentDigest -ImplementerAction 'rerun-within-budget'
    }
    # The SAME predicate the pause guard above consults. Reaching here means the sequential gates have
    # already excluded every other shape, so this is equivalent to the conjunction it replaces - and
    # sharing one definition is what stops the pause guard and this return drifting apart.
    if (Test-ReviewCampaignResultReleasesBoundary -Result $latest -CurrentDigest $CurrentDigest) {
        return New-ReviewCampaignVerdictPacketDecision -Route 'boundary-clean' -Reason 'complete-current-clean-result' -Message 'Your review passed, and it covers your files exactly as they are now.' -CampaignId $CampaignId -RunId $latestRunId -TargetDigest $CurrentDigest -RenderBoundaryPacket $true -ImplementerAction 'render-boundary-packet'
    }
    if ([string]$latest.verdict -ceq 'findings') {
        # Maintainer correction 2026-11-09: a reviewer that says "findings" and lists none is an INCONSISTENT review - most
        # likely its findings were lost or could not be read - never a clean one. The candidate contract refuses that shape at
        # intake; a stored result carrying it refuses here, before any release, including the non-gating one below.
        # Feature 207 iteration 003 T005 (FR-095): unless the round's stored answers explain the empty list; the same
        # definition as the records-only rule above.
        if (@(@($latest.findings) | ForEach-Object { $_ } | Where-Object { $null -ne $_ }).Count -eq 0 -and
            -not (Test-ReviewCampaignEmptyFindingsListIsExplained -Result $latest -LedgerOpenFindingKeys $LedgerOpenFindingKeys -LedgerDecidedFindingKeys $LedgerDecidedFindingKeys)) {
            return New-ReviewCampaignVerdictPacketDecision -Route 'review-failure' -Reason 'findings-verdict-without-findings' -Message 'The latest review said it found problems but listed none, so its result is inconsistent - most likely its findings were lost or could not be read. It cannot sign anything off; the next round runs within the review budget approved with the implementation.' -CampaignId $CampaignId -RunId $latestRunId -TargetDigest $CurrentDigest -ImplementerAction 'rerun-within-budget'
        }
        $matchingDispositions = @($HumanDispositions | Where-Object {
            $v = Test-ReviewAuthorityContractObject -ContractName HumanDispositionFact -InputObject $_ -ExpectedCampaignId $CampaignId -ExpectedRunId $latestRunId -ExpectedTargetDigest $CurrentDigest
            $v.valid
        })
        $requiresCorrection = @($matchingDispositions | Where-Object { [string]$_.decision -ceq 'require-correction' }).Count -gt 0
        # The SAME predicate the pause guard consults, so a disposition can never answer the pause and fail to
        # release here, or the reverse.
        if (Test-ReviewCampaignDispositionAcceptsResult -HumanDispositions $HumanDispositions -CampaignId $CampaignId -RunId $latestRunId -CurrentDigest $CurrentDigest) {
            return New-ReviewCampaignVerdictPacketDecision -Route 'boundary-human-disposition' -Reason 'complete-current-findings-human-accepted' -Message 'The exact current result has an explicit identity-bound human disposition accepting its findings.' -CampaignId $CampaignId -RunId $latestRunId -TargetDigest $CurrentDigest -RenderBoundaryPacket $true -ImplementerAction 'render-boundary-packet'
        }
        # Feature 207 iteration 002 T006 (FR-064, E216): the same definition as the records-only rule above.
        $actionable = Test-ReviewCampaignResultHasGatingFindingOpen -Result $latest -LedgerOpenFindingKeys $LedgerOpenFindingKeys
        if ($actionable -or $requiresCorrection) {
            return New-ReviewCampaignVerdictPacketDecision -Route 'review-actionable' -Reason 'complete-current-actionable-findings' -Message 'The review of your files as they are now has findings to fix. They are fixed within the approved tasks, and the next round checks the fixes within the review budget.' -CampaignId $CampaignId -RunId $latestRunId -TargetDigest $CurrentDigest -ImplementerAction 'fix-and-request-rerun-grant'
        }
        # Feature 203 T008 step (iii) (FR-004, FR-013; maintainer ruling 2026-11-09): non-gating findings never block sign-off.
        # A complete, current, valid review of these files whose findings are all non-gating releases the boundary, and the
        # sign-off lists each one as a follow-up (or as demoted, with the reviewer's severity).
        $nonGatingRelease = ([string]$latest.validation -ceq 'valid' -and [string]$latest.currentness -ceq 'current' -and
            [string]$latest.containment -ceq 'verified' -and [string]$latest.target_digest -ceq $CurrentDigest)
        if ($nonGatingRelease) {
            return New-ReviewCampaignVerdictPacketDecision -Route 'boundary-clean' -Reason 'complete-current-follow-ups-only' -Message 'Your review found nothing that blocks sign-off, and it covers your files exactly as they are now.' -CampaignId $CampaignId -RunId $latestRunId -TargetDigest $CurrentDigest -RenderBoundaryPacket $true -ImplementerAction 'render-boundary-packet'
        }
        return New-ReviewCampaignVerdictPacketDecision -Route 'review-human-decision' -Reason 'complete-current-advisory-findings' -Message 'The exact current review has advisory findings that require a narrow human disposition before any boundary packet.' -CampaignId $CampaignId -RunId $latestRunId -TargetDigest $CurrentDigest -AskNarrowQuestion $true -ImplementerAction 'ask-narrow-non-boundary-question'
    }
    return New-ReviewCampaignVerdictPacketDecision -Route 'review-failure' -Reason ('latest-review-' + [string]$latest.runtime_outcome) -Message ('The campaign review failed: ' + [string]$latest.failure_reason) -CampaignId $CampaignId -RunId $latestRunId -TargetDigest $CurrentDigest -ImplementerAction 'rerun-within-budget'
}

function Get-ReviewCampaignVerdictPacketDecision {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$RepoRoot,
        [string]$CampaignId,
        [string]$TargetLineage,
        [string]$StoreRoot,
        [string]$FeatureId,
        [string]$IterationNumber,
        [string[]]$ExcludedPathPatterns = @(),
        # R1: only the navigator's Stop-hook call passes this; the signoff gate never does.
        [switch]$AllowCache,
        # Feature 207 iteration 002 T006 (FR-064): the preflight-only sync asks what the sign-off will say and writes
        # nothing (FR-050). A finalization that is due is validated as the publishing run validates it, and not published.
        [switch]$NoPublish
    )
    $root = (Resolve-Path -LiteralPath $RepoRoot).Path
    $identity = $null
    if ([string]::IsNullOrWhiteSpace($CampaignId) -or [string]::IsNullOrWhiteSpace($TargetLineage)) {
        $identity = Resolve-ReviewCampaignPublicIdentity -RepoRoot $root -FeatureId $FeatureId -IterationNumber $IterationNumber -RunId 'run-gate-probe'
        if ([string]::IsNullOrWhiteSpace($CampaignId)) { $CampaignId = [string]$identity.campaign_id }
        if ([string]::IsNullOrWhiteSpace($TargetLineage)) { $TargetLineage = [string]$identity.target_lineage }
        if ([string]::IsNullOrWhiteSpace($FeatureId)) { $FeatureId = [string]$identity.feature_id }
        if ([string]::IsNullOrWhiteSpace($IterationNumber)) { $IterationNumber = [string]$identity.iteration_number }
    }
    if ($null -ne $identity -and ([string]::IsNullOrWhiteSpace($CampaignId) -or [string]::IsNullOrWhiteSpace($TargetLineage) -or
        -not (Test-ReviewCampaignScopeIdentity -FeatureId $FeatureId -IterationNumber $IterationNumber))) {
        return New-ReviewCampaignVerdictPacketDecision -Route 'review-failure' -Reason 'scope-identity-unresolvable' `
            -Message 'Campaign, lineage, feature, and iteration identity must resolve before finalization validation or publication.' `
            -CampaignId $CampaignId -ImplementerAction 'repair-review-state'
    }
    if ([string]::IsNullOrWhiteSpace($StoreRoot)) { $StoreRoot = Join-Path $root '.specrew/review/authority' }
    $digest = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $root -ExcludedPathPatterns $ExcludedPathPatterns -AllowCache:$AllowCache
    if ($null -eq $digest -or -not $digest.ok -or [string]::IsNullOrWhiteSpace([string]$digest.tree_id)) {
        return New-ReviewCampaignVerdictPacketDecision -Route 'review-failure' -Reason 'digest-unresolvable' -Message 'Specrew could not read the current state of your files, so it cannot ask you for a decision yet.' -CampaignId $CampaignId -ImplementerAction 'repair-review-state'
    }
    $claimFacts = @(Get-ReviewAuthorityClaimFacts -StoreRoot $StoreRoot -CampaignId $CampaignId -TargetLineage $TargetLineage)
    $orderedRunIds = @($claimFacts | Where-Object { [string]$_.fact_type -ceq 'claim-held' } | Sort-Object { [int]$_.generation } | ForEach-Object { [string]$_.run_id })
    $activeClaim = Get-ReviewAuthorityActiveClaim -Facts $claimFacts
    $activeRun = if ($null -ne $activeClaim) { Get-ReviewRunLatestStateFact -StoreRoot $StoreRoot -CampaignId $CampaignId -RunId ([string]$activeClaim.run_id) } else { $null }
    if ($null -ne $activeClaim -and $null -eq $activeRun) {
        return New-ReviewCampaignVerdictPacketDecision -Route 'review-failure' -Reason 'active-claim-run-state-missing' -Message 'An active campaign claim has no readable run state; reconciliation must repair the authority gap before signoff.' -CampaignId $CampaignId -RunId ([string]$activeClaim.run_id) -TargetDigest ([string]$digest.tree_id) -ImplementerAction 'reconcile-run-claim'
    }
    $results = @(Get-ReviewAuthorityCampaignRunResults -StoreRoot $StoreRoot -CampaignId $CampaignId)
    $dispositions = @(Get-ReviewCampaignHumanDispositionFacts -StoreRoot $StoreRoot -CampaignId $CampaignId)
    $finalizationFact = Get-ReviewCampaignFinalizationFact -StoreRoot $StoreRoot -CampaignId $CampaignId
    $finalizationEnvelope = $null
    $latestResult = $null
    if ($orderedRunIds.Count -gt 0) {
        $latestRunId = [string]$orderedRunIds[$orderedRunIds.Count - 1]
        $latestResult = @($results | Where-Object { [string]$_.run_id -ceq $latestRunId } | Select-Object -First 1)
        if ($latestResult.Count -gt 0) { $latestResult = $latestResult[0] } else { $latestResult = $null }
    }
    $finalizationCandidateEligible = $null -eq $activeRun -and $null -ne $latestResult -and
        [string]$latestResult.target_digest -cne [string]$digest.tree_id -and
        [string]$latestResult.completion -ceq 'complete' -and [string]$latestResult.verdict -ceq 'pass' -and
        [string]$latestResult.runtime_outcome -ceq 'completed' -and [bool]$latestResult.can_approve_current
    if (($null -ne $finalizationFact -or $finalizationCandidateEligible) -and
        -not (Test-ReviewCampaignScopeIdentity -FeatureId $FeatureId -IterationNumber $IterationNumber)) {
        return New-ReviewCampaignVerdictPacketDecision -Route 'review-failure' -Reason 'scope-identity-unresolvable' `
            -Message 'Feature and iteration identity must resolve before finalization validation or publication.' `
            -CampaignId $CampaignId -RunId $(if ($null -ne $latestResult) { [string]$latestResult.run_id } else { $null }) `
            -TargetDigest ([string]$digest.tree_id) -ImplementerAction 'repair-review-state'
    }
    if ($null -ne $finalizationFact) {
        if ($null -eq $latestResult) {
            return New-ReviewCampaignVerdictPacketDecision -Route 'review-failure' -Reason 'review-finalization-result-missing' -Message 'The one-time finalization fact has no matching latest campaign result; authority fails closed.' -CampaignId $CampaignId -TargetDigest ([string]$digest.tree_id) -ImplementerAction 'repair-review-state'
        }
        $finalizationEnvelope = Test-ReviewCampaignFinalizationEnvelope -RepoRoot $root -CampaignId $CampaignId -Result $latestResult `
            -Fact $finalizationFact -CurrentDigest ([string]$digest.tree_id) -FeatureId $FeatureId -IterationNumber $IterationNumber `
            -ExcludedPathPatterns $ExcludedPathPatterns
        if (-not $finalizationEnvelope.valid) {
            return New-ReviewCampaignVerdictPacketDecision -Route 'review-failure' -Reason ('review-finalization-invalid:' + [string]$finalizationEnvelope.reason) -Message 'The one-time review finalization fact or its commit envelope is invalid; authority fails closed.' -CampaignId $CampaignId -RunId ([string]$finalizationFact.run_id) -TargetDigest ([string]$digest.tree_id) -ImplementerAction 'repair-review-state'
        }
    }
    elseif ($finalizationCandidateEligible) {
        $candidateFact = [pscustomobject][ordered]@{
            schema_version = '1.0'; fact_type = 'review-finalization'; campaign_id = $CampaignId
            run_id = [string]$latestResult.run_id; reviewed_digest = [string]$latestResult.target_digest
            finalization_commit = [string](@(& git -C $root rev-parse --verify 'HEAD^{commit}' 2>$null) | Select-Object -First 1)
        }
        $candidateEnvelope = Test-ReviewCampaignFinalizationEnvelope -RepoRoot $root -CampaignId $CampaignId -Result $latestResult `
            -Fact $candidateFact -CurrentDigest ([string]$digest.tree_id) -FeatureId $FeatureId -IterationNumber $IterationNumber `
            -ExcludedPathPatterns $ExcludedPathPatterns
        if ($candidateEnvelope.valid -and $NoPublish) { $finalizationEnvelope = $candidateEnvelope }
        elseif ($candidateEnvelope.valid) {
            try {
                Write-ReviewCampaignFinalizationFact -StoreRoot $StoreRoot -Fact $candidateFact | Out-Null
            }
            catch {
                if ($_.Exception.Message -notlike 'review-store-corruption:conflicting-immutable-fact:*') { throw }
                # Another gate may have won CreateNew after this gate validated its candidate. The
                # winner is authoritative only if the normal read + envelope validation below proves
                # it binds this same clean result and current finalization commit.
            }
            $finalizationFact = Get-ReviewCampaignFinalizationFact -StoreRoot $StoreRoot -CampaignId $CampaignId
            if ($null -eq $finalizationFact) { throw 'review-finalization-post-publish-missing' }
            $finalizationEnvelope = Test-ReviewCampaignFinalizationEnvelope -RepoRoot $root -CampaignId $CampaignId -Result $latestResult `
                -Fact $finalizationFact -CurrentDigest ([string]$digest.tree_id) -FeatureId $FeatureId -IterationNumber $IterationNumber `
                -ExcludedPathPatterns $ExcludedPathPatterns
            if (-not $finalizationEnvelope.valid) { throw ('review-finalization-post-publish-invalid:' + [string]$finalizationEnvelope.reason) }
        }
    }
    $decisionDigest = if ($null -ne $finalizationEnvelope) { [string]$finalizationEnvelope.reviewed_digest } else { [string]$digest.tree_id }

    # T003: the four consults, resolved HERE because this is the only place that holds the store, the
    # repository and the digests at once. They were accepted by Resolve- but never supplied, so every
    # rule they carry was inert on the path a consumer actually runs - the stop surface kept demanding
    # reviews it had the evidence to skip. Each resolves to $null on any failure, and $null is the
    # fail-closed value for all four: the surface stays LIVE rather than going quiet on a bad read.
    $pendingPause = $null
    try { $pendingPause = Get-ReviewCampaignPendingPause -StoreRoot $StoreRoot -CampaignId $CampaignId }
    catch { $pendingPause = $null }

    $recordedGateDecision = Get-ContinuousCoReviewRecordedSignoffGateDecision -RepoRoot $root

    # FR-009 evidence, computed only when there IS a latest result to have moved away from. Note this
    # deliberately uses the LATEST RESULT's digest rather than $decisionDigest's history: the question
    # is "what changed since the thing that reviewed you", not "what changed recently".
    $changedSinceResult = $null
    if ($null -ne $latestResult) {
        $changedSinceResult = Get-ReviewCampaignChangedPathsSinceResult -RepoRoot $root `
            -ReviewedDigest ([string]$latestResult.target_digest) -CurrentDigest $decisionDigest
    }

    # The same evidence for a RUNNING round, against its own frozen target. Computed separately rather
    # than reusing the delta above, because while a round is in flight the newest reviewed tree is that
    # round's target and the last result's digest is older - so the result baseline would report changes
    # the running round already covers (DRIFT-199-I001-036).
    $changedSinceActiveRun = $null
    if ($null -ne $activeRun) {
        $changedSinceActiveRun = Get-ReviewCampaignChangedPathsSinceResult -RepoRoot $root `
            -ReviewedDigest ([string]$activeRun.target_digest) -CurrentDigest $decisionDigest
    }

    # Feature 207 iteration 002 T006 (FR-064, E216): which findings the campaign's ledger still holds open. $null on any
    # failure, the fail-closed value: the result's own list then decides, as before.
    $ledgerOpenFindingKeys = $null
    try {
        $openKeys = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($openFinding in @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $CampaignId)) { $null = $openKeys.Add([string]$openFinding.finding_key) }
        $ledgerOpenFindingKeys = $openKeys
    }
    catch { $ledgerOpenFindingKeys = $null }
    # Feature 207 iteration 003 T005 (FR-095): and which the human's typed defer or drop line closed. $null on any failure.
    $ledgerDecidedFindingKeys = $null
    try {
        $decidedKeys = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($decidedFinding in @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $CampaignId -ClosedByTypedLine)) { $null = $decidedKeys.Add([string]$decidedFinding.finding_key) }
        $ledgerDecidedFindingKeys = $decidedKeys
    }
    catch { $ledgerDecidedFindingKeys = $null }

    # Feature 207 iteration 002 T028 (FR-078): $false on any failure, the value that holds the stop.
    $askStopAnsweredByLines = $false
    try { $askStopAnsweredByLines = [bool](Test-ReviewCampaignAskStopAnsweredByLines -StoreRoot $StoreRoot -CampaignId $CampaignId -Stop $pendingPause) }
    catch { $askStopAnsweredByLines = $false }

    # Feature 207 iteration 003 T012 (FR-083): the recorded fixes and what the plan says about a release. $null on any failure,
    # and when the files are the ones the last round reviewed: there is then no change a fix could cover.
    $fixForward = $null
    try { if ($null -ne $latestResult -and [string]$latestResult.target_digest -cne $decisionDigest) { $fixForward = Get-ReviewCampaignFixForward -RepoRoot $root -StoreRoot $StoreRoot -CampaignId $CampaignId -FeatureId $FeatureId -IterationNumber $IterationNumber } }
    catch { $fixForward = $null }

    $packet = Resolve-ReviewCampaignVerdictPacketDecision -CampaignId $CampaignId -CurrentDigest $decisionDigest `
        -RepoRoot $root -OrderedRunIds $orderedRunIds -Results $results -ActiveRun $activeRun `
        -FeatureId $FeatureId -HumanDispositions $dispositions -PendingPause $pendingPause `
        -SignoffGateDecision $recordedGateDecision -ChangedPathsSinceResult $changedSinceResult `
        -ChangedPathsSinceActiveRun $changedSinceActiveRun -LedgerOpenFindingKeys $ledgerOpenFindingKeys -LedgerDecidedFindingKeys $ledgerDecidedFindingKeys `
        -AskStopAnsweredByLines $askStopAnsweredByLines -FixForward $fixForward
    # Feature 203 T008 step (iii) (DRIFT-052 item 3; FR-013): a finding still open - from a round, or from a run that
    # brought back only part of a review - keeps the review from counting as clean, so it cannot release the sign-off,
    # whatever the latest result says. It closes only by a fix the next round confirms, or by the human's typed line.
    # Feature 203 T008 step (iii) (FR-011, FR-013): the sign-off names what the review leaves behind, finding by finding.
    # Fail closed (maintainer, 2026-11-09): a sign-off that cannot list what the review leaves behind does not release.
    # Correction 3 (DRIFT-052): the listing is structured; the lines are rendered from it, the crossing stores it, and the
    # demotion lead counts the reviewer's own severity from `demoted_from`, never by parsing a rendered line.
    $findingItems = @()
    try {
        $findingItems = @(Get-ReviewCampaignSignoffFindings -StoreRoot $StoreRoot -CampaignId $CampaignId -RepoRoot $root)
        # Feature 207 iteration 003 T009 (FR-094): and what the human decided, in a list of its own.
        $decidedItems = @(Get-ReviewCampaignSignoffDecidedFindings -StoreRoot $StoreRoot -CampaignId $CampaignId)
    }
    catch {
        return New-ReviewCampaignVerdictPacketDecision -Route 'review-failure' -Reason 'signoff-listing-unreadable' `
            -Message ('Specrew could not list the findings this review leaves behind, so it cannot ask for your sign-off yet. What could not be read: ' + $_.Exception.Message) `
            -CampaignId $CampaignId -RunId ([string]$packet.run_id) -TargetDigest ([string]$digest.tree_id) -ImplementerAction 'repair-review-state'
    }
    # Feature 203 T022 (F4; B5F-071's second half, DRIFT-091): THE HUMAN'S STOP COUNTS FOR THE OPEN ONES. The stop's landing
    # records an accept-current disposition for the latest result at the digest that round reviewed; the stop packet showed
    # every finding still open, so each one open now was open when the human accepted. Those findings are not fixed and
    # stay listed - as accepted at the stop, not as merely "still open" - but they no longer hold the sign-off: the human
    # has answered them. A require-correction anywhere in the matching set wins (Test-ReviewCampaignDispositionAcceptsResult),
    # and a later claimed round makes a newer latest result that this acceptance does not name, so a finding a later round
    # reports is never covered by an earlier stop.
    $acceptedAtStop = $false
    if ($null -ne $latestResult -and [string]$latestResult.verdict -ceq 'findings') {
        $acceptedAtStop = Test-ReviewCampaignDispositionAcceptsResult -HumanDispositions $dispositions -CampaignId $CampaignId `
            -RunId ([string]$latestResult.run_id) -CurrentDigest ([string]$latestResult.target_digest)
    }
    if ($acceptedAtStop) {
        foreach ($item in @($findingItems | Where-Object { [string]$_.kind -ceq 'not-covered' })) {
            $item | Add-Member -NotePropertyName accepted -NotePropertyValue $true -Force
        }
    }
    $findingLines = @(
        $findingItems | ForEach-Object { Format-ReviewCampaignSignoffFindingLine -Item $_ }
        $decidedItems | ForEach-Object { Format-ReviewCampaignSignoffDecidedLine -Item $_ }
    )
    $packet | Add-Member -NotePropertyName decided_items -NotePropertyValue $decidedItems -Force
    $packet | Add-Member -NotePropertyName finding_items -NotePropertyValue $findingItems -Force
    $packet | Add-Member -NotePropertyName feature_id -NotePropertyValue ([string]$FeatureId) -Force
    $packet | Add-Member -NotePropertyName iteration_number -NotePropertyValue ([string]$IterationNumber) -Force
    if ($findingLines.Count -gt 0) {
        # When the ingestor demoted anything, the release leads with that, never with "found nothing that blocks".
        $demoted = @($findingItems | Where-Object { [string]$_.kind -ceq 'demoted' })
        if ($demoted.Count -gt 0 -and [bool]$packet.render_boundary_packet) {
            $bySeverity = @($demoted | Group-Object -Property { [string]$_.demoted_from } | Sort-Object Name |
                    ForEach-Object { '{0} {1} finding{2}' -f $_.Count, $_.Name, $(if ($_.Count -eq 1) { '' } else { 's' }) })
            $lead = ('The reviewer reported {0}. Specrew recorded {1} as minor because {2} no concrete failure scenario. Read {3} below before you approve.' -f `
                    ($bySeverity -join ' and '), $(if ($demoted.Count -eq 1) { 'it' } else { 'them' }), $(if ($demoted.Count -eq 1) { 'it states' } else { 'they state' }), $(if ($demoted.Count -eq 1) { 'it' } else { 'them' }))
            $packet.message = $lead
        }
        $packet.message = ([string]$packet.message + [Environment]::NewLine + ($findingLines -join [Environment]::NewLine))
        $packet | Add-Member -NotePropertyName finding_lines -NotePropertyValue $findingLines -Force
    }
    # Feature 207 iteration 003 T015 (FR-088): THE ONE NEW REFUSAL. Before a release, a recorded fix that no review round has
    # answered holds the sign-off, in this iteration or an earlier one of the feature, whether the files would have signed off
    # otherwise or are refused already for the change the fix made. The human's typed partial line is theirs (maintainer, 1 January
    # 2027): it is read before this decision, and the packet and the record then carry the same warning.
    if ([bool]$packet.gate_allows -or [string]$packet.reason -cin @('latest-result-not-current', 'records-only-delta-over-non-authorizing-result', 'complete-current-actionable-findings')) {
        $warning = Get-ReviewReleaseWarning -RepoRoot $root -StoreRoot $StoreRoot -CampaignId $CampaignId -FeatureId $FeatureId -IterationNumber $IterationNumber
        if ($warning) {
            $held = New-ReviewCampaignVerdictPacketDecision -Route 'review-stale' -Reason 'fixes-not-reviewed' `
                -Message ($warning + ' Run a review round: specrew review --live. The round is asked about each of them, and the sign-off can follow it.') `
                -CampaignId $CampaignId -RunId ([string]$packet.run_id) -TargetDigest ([string]$digest.tree_id) -ImplementerAction 'request-current-digest-review'
            $held | Add-Member -NotePropertyMembers ([ordered]@{ finding_items = $findingItems; decided_items = $decidedItems; feature_id = [string]$FeatureId; iteration_number = [string]$IterationNumber }) -Force
            return $held
        }
    }
    if ([bool]$packet.render_boundary_packet -or [string]$packet.route -cin @('boundary-clean', 'review-current')) {
        $openFindings = @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $CampaignId)
        # Feature 207 iteration 003 T012 (FR-083): each open finding has its recorded fix on this route, or it was not taken. With
        # the record of a fix and no change since the round there is nothing to cover, so only a changed tree counts.
        if ($null -ne $fixForward -and -not [bool]$fixForward.before_release) { $openFindings = @($fixForward.unfixed) }
        if ($openFindings.Count -gt 0 -and -not $acceptedAtStop) {
            $openMessage = ('{0} from the review {1} still open, so the review has not ended clean. A finding closes when the next round confirms its fix, or with your typed defer or drop line.' -f `
                    $(if ($openFindings.Count -eq 1) { '1 finding' } else { ('{0} findings' -f $openFindings.Count) }), $(if ($openFindings.Count -eq 1) { 'is' } else { 'are' }))
            if ($findingLines.Count -gt 0) { $openMessage = $openMessage + [Environment]::NewLine + ($findingLines -join [Environment]::NewLine) }
            return New-ReviewCampaignVerdictPacketDecision -Route 'review-findings-open' -Reason 'open-findings' -Message $openMessage `
                -CampaignId $CampaignId -RunId ([string]$packet.run_id) -TargetDigest ([string]$digest.tree_id) -ImplementerAction 'proceed'
        }
    }
    if ($null -eq $finalizationEnvelope) { return $packet }
    if ([string]$packet.route -cne 'boundary-clean') {
        return New-ReviewCampaignVerdictPacketDecision -Route 'review-failure' -Reason 'review-finalization-result-not-clean' -Message 'The finalization envelope is valid but its bound result is not an authorizing clean result; authority fails closed.' -CampaignId $CampaignId -RunId ([string]$finalizationEnvelope.run_id) -TargetDigest ([string]$digest.tree_id) -ImplementerAction 'repair-review-state'
    }
    $message = 'The authoritative campaign result reviewed commit {0} at digest {1}; the controller finalized its allowlisted review evidence exactly once as commit {2}.' -f `
        [string]$finalizationEnvelope.reviewed_commit, [string]$finalizationEnvelope.reviewed_digest, [string]$finalizationEnvelope.finalization_commit
    return New-ReviewCampaignVerdictPacketDecision -Route 'boundary-finalized' -Reason 'complete-clean-finalized-result' -Message $message `
        -CampaignId $CampaignId -RunId ([string]$finalizationEnvelope.run_id) -TargetDigest ([string]$digest.tree_id) `
        -ReviewedDigest ([string]$finalizationEnvelope.reviewed_digest) -ReviewedCommit ([string]$finalizationEnvelope.reviewed_commit) `
        -FinalizationCommit ([string]$finalizationEnvelope.finalization_commit) -RenderBoundaryPacket $true -ImplementerAction 'render-boundary-packet'
}

function Get-ContinuousCoReviewSignoffGateDecision {
    param(
        [Parameter(Mandatory)]
        [string] $RepoRoot,

        [AllowEmptyString()][string] $TrunkName = '',

        [string[]] $ExcludedPathPatterns = @(),

        [AllowNull()] $OverrideAuthorization,

        # T094/FR-036: an explicit degraded-evidence acknowledgement (authorized_by + rationale).
        # When omitted, the persisted per-run ack (degraded-ack.json) is honoured instead.
        [AllowNull()] $DegradedAcknowledgement,

        [string] $AuthorityConfigPath,
        [string] $CampaignId,
        [string] $TargetLineage,
        [string] $FeatureId,
        [string] $IterationNumber,
        [string] $CampaignStoreRoot,

        # Feature 207 iteration 002 T006 (FR-064): the preflight-only sync. The decision is read and nothing is published.
        [switch] $NoPublish
    )

    $resolvedRepoRoot = (Resolve-Path -LiteralPath $RepoRoot).Path

    $authority = if (Get-Command -Name 'Get-ContinuousCoReviewAuthorityDecision' -ErrorAction SilentlyContinue) {
        Get-ContinuousCoReviewAuthorityDecision -ConfigPath $AuthorityConfigPath
    }
    else { [pscustomobject]@{ mode = 'disabled'; valid = $false; legacy_promotion_enabled = $false; campaign_authority_enabled = $false; reason = 'authority-cutover-helper-missing' } }
    if (-not $authority.valid -or [string]$authority.mode -ceq 'disabled') {
        return New-ContinuousCoReviewSignoffGateDecision -Decision 'block' -Reason ('review-authority-disabled:' + [string]$authority.reason) -Message 'Review authority is missing, malformed, or disabled; neither legacy nor campaign evidence may authorize signoff.'
    }

    # T067 / FR-025: the explicit human-authorized partial-coverage escape hatch applies
    # to both authority models. Campaign cutover originally returned at line 1047 before
    # reaching the legacy-positioned check below, which made the documented escape hatch
    # unreachable precisely when the hard gate became the default. Keep authority config
    # validation ahead of the override (a missing trust model is never bypassed), then let
    # a complete, explicit authorization short-circuit either evidence evaluator.
    if (Test-ContinuousCoReviewOverrideAuthorization -OverrideAuthorization $OverrideAuthorization) {
        return New-ContinuousCoReviewSignoffGateDecision -Decision 'allow' -Reason 'human-authorized-partial-override' -Message 'Signoff allowed under a recorded human-authorized partial-coverage override.' -OverrideAuthorization $OverrideAuthorization
    }

    if ([bool]$authority.campaign_authority_enabled) {
        try {
            $packet = Get-ReviewCampaignVerdictPacketDecision -RepoRoot $resolvedRepoRoot -CampaignId $CampaignId -TargetLineage $TargetLineage -StoreRoot $CampaignStoreRoot -FeatureId $FeatureId -IterationNumber $IterationNumber -ExcludedPathPatterns $ExcludedPathPatterns -NoPublish:$NoPublish
        }
        catch {
            return New-ContinuousCoReviewSignoffGateDecision -Decision 'block' -Reason 'campaign-review-state-invalid' -Message ('Campaign review authority could not be read safely: ' + $_.Exception.Message)
        }
        $decision = New-ContinuousCoReviewSignoffGateDecision -Decision $(if ($packet.gate_allows) { 'allow' } else { 'block' }) -Reason $packet.reason -Message $packet.message -CurrentTreeId $packet.target_digest -MatchedRunId $packet.run_id
        foreach ($property in @('route', 'campaign_id', 'render_boundary_packet', 'render_verdict_marker', 'gate_allows', 'ask_narrow_question', 'implementer_action', 'reviewed_digest', 'reviewed_commit', 'finalization_commit')) {
            $decision | Add-Member -NotePropertyName $property -NotePropertyValue $packet.$property
        }
        # Correction 3: what the crossing stores. Absent on the routes that return before the listing is built.
        foreach ($property in @('finding_items', 'decided_items', 'feature_id', 'iteration_number')) {
            if ($null -ne $packet.PSObject.Properties[$property]) { $decision | Add-Member -NotePropertyName $property -NotePropertyValue $packet.$property -Force }
        }
        return $decision
    }

    # 1. Current reviewed-state digest (fail-closed on any digest/git failure).
    $digest = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $resolvedRepoRoot -ExcludedPathPatterns $ExcludedPathPatterns
    if (-not $digest.ok) {
        return New-ContinuousCoReviewSignoffGateDecision -Decision 'block' -Reason 'digest-unresolvable' -Message "The current reviewed-state digest could not be computed ($($digest.failure_reason)); treat as unsafe."
    }
    if ($digest.is_empty) {
        return New-ContinuousCoReviewSignoffGateDecision -Decision 'block' -Reason 'empty-reviewed-state' -Message 'The current reviewable working tree is empty; there is no reviewed content to sign off on.' -CurrentTreeId $digest.tree_id
    }

    # 2. Trusted anchor = merge-base with the trunk (fail-closed if it cannot be resolved).
    $anchor = Get-ContinuousCoReviewMergeBaseAnchor -RepoRoot $resolvedRepoRoot -TrunkName $TrunkName
    if ([string]::IsNullOrWhiteSpace($anchor)) {
        return New-ContinuousCoReviewSignoffGateDecision -Decision 'block' -Reason 'anchor-unresolvable' -Message "The trusted anchor (merge-base with '$TrunkName') could not be resolved; coverage cannot be verified." -CurrentTreeId $digest.tree_id
    }

    # 3. Lineage-valid passing runs.
    $passingRuns = @(Get-ContinuousCoReviewPassingReviewRuns -RepoRoot $resolvedRepoRoot -AncestorOfRef 'HEAD')
    if ($passingRuns.Count -eq 0) {
        return New-ContinuousCoReviewSignoffGateDecision -Decision 'block' -Reason 'no-co-review-evidence' -Message 'No passing or escalated co-review run on this lineage; the current state has not been co-reviewed.' -CurrentTreeId $digest.tree_id -AnchorRef $anchor
    }

    # 4. Freshness: a passing run whose recorded reviewed_tree_id equals the current digest.
    $matched = $null
    $emptyTreeId = Get-ContinuousCoReviewEmptyTreeId
    foreach ($run in $passingRuns) {
        $recordedTreeId = [string] (Get-ContinuousCoReviewRunIndexProperty -Object $run -Name 'reviewed_tree_id')
        if ([string]::IsNullOrWhiteSpace($recordedTreeId) -or $recordedTreeId -eq $emptyTreeId) {
            continue
        }
        if ($recordedTreeId -eq $digest.tree_id) {
            $matched = $run
            break
        }
    }
    # 4b. F-198 FR-020 (mechanism b): the ANNOUNCED tracker-only bypass. When no run matches
    # exactly, a passing run whose ONLY delta to the current tree is machine-managed tracker
    # bookkeeping - with claims verified as a subset of the review record that run already
    # accepted - keeps its evidence fresh. Fail-closed: any parse ambiguity or claim increase
    # falls through to the stale block exactly as before. The digest formula is untouched.
    $honestyBypassNote = $null
    $dishonestReason = $null
    if ($null -eq $matched -and (Get-Command -Name 'Get-ContinuousCoReviewTrackerOnlyDelta' -ErrorAction SilentlyContinue)) {
        foreach ($run in $passingRuns) {
            $recordedTreeId = [string] (Get-ContinuousCoReviewRunIndexProperty -Object $run -Name 'reviewed_tree_id')
            if ([string]::IsNullOrWhiteSpace($recordedTreeId) -or $recordedTreeId -eq $emptyTreeId) { continue }
            $delta = Get-ContinuousCoReviewTrackerOnlyDelta -RepoRoot $resolvedRepoRoot -FromTreeId $recordedTreeId -ToTreeId $digest.tree_id
            if (-not $delta.Ok -or -not $delta.TrackerOnly) { continue }
            $honesty = Test-ContinuousCoReviewTrackerReconcileHonest -RepoRoot $resolvedRepoRoot -FromTreeId $recordedTreeId -ToTreeId $digest.tree_id -TrackerPaths @($delta.Paths)
            if ($honesty.Honest) {
                $matched = $run
                $honestyBypassNote = ("TRACKER-ONLY RECONCILE ACCEPTED: the only change since the reviewed tree is tracker bookkeeping ({0}) whose claims match the already-accepted review record; that run's evidence is kept fresh. " -f (@($delta.Paths) -join ', '))
                break
            }
            $dishonestReason = $honesty.Reason
        }
    }
    if ($null -eq $matched) {
        $staleMessage = 'The current working tree does not match any passing co-review; re-run continuous co-review before signoff.'
        if (-not [string]::IsNullOrWhiteSpace($dishonestReason)) {
            $staleMessage = ("The current working tree does not match any passing co-review, and the tracker-only change could not be accepted ({0}) - a claims-increasing tracker edit needs a fresh review, exactly as any content change." -f $dishonestReason)
        }
        return New-ContinuousCoReviewSignoffGateDecision -Decision 'block' -Reason 'stale-co-review-evidence' -Message $staleMessage -CurrentTreeId $digest.tree_id -AnchorRef $anchor
    }

    # 5. Coverage: the matched run's chain must reach the anchor with no gap.
    $chain = Get-ContinuousCoReviewChainReachesAnchor -RepoRoot $resolvedRepoRoot -PassingRuns $passingRuns -MatchedRun $matched -AnchorRef $anchor
    if (-not $chain.reached) {
        return New-ContinuousCoReviewSignoffGateDecision -Decision 'block' -Reason 'coverage-gap' -Message "The reviewed chain does not reach the trunk anchor (gap at $($chain.gap_at)); some feature content was never co-reviewed." -CurrentTreeId $digest.tree_id -MatchedRunId ([string] (Get-ContinuousCoReviewRunIndexProperty -Object $matched -Name 'run_id')) -AnchorRef $anchor
    }

    # 6. T094/FR-036 (iter-009 D4) - the TIERED assurance decision on the matched evidence:
    #    full + independent (any budget: 'time-extended' is NOT reduced assurance) -> auto-allow;
    #    partial OR not-provably-independent -> allow ONLY with a recorded first-class human ack.
    #    NEVER deadlocks: the worst case is the ack ask below, always satisfiable via
    #    `specrew review --ack-degraded <run-id> --ack-reason "<why>"`.
    $matchedRunId = [string] (Get-ContinuousCoReviewRunIndexProperty -Object $matched -Name 'run_id')
    $labels = Get-ContinuousCoReviewRunEvidenceLabels -Run $matched
    if (-not (Test-ContinuousCoReviewEvidenceIsDegraded -Labels $labels)) {
        return New-ContinuousCoReviewSignoffGateDecision -Decision 'allow' -Reason 'fresh-and-covered' -Message ("{0}The current reviewed-state matches a passing co-review whose chain covers the feature back to the trunk anchor." -f [string]$honestyBypassNote) -CurrentTreeId $digest.tree_id -MatchedRunId $matchedRunId -AnchorRef $anchor -EvidenceLabels $labels
    }

    $ack = $DegradedAcknowledgement
    if (-not (Test-ContinuousCoReviewOverrideAuthorization -OverrideAuthorization $ack)) {
        $ack = Get-ContinuousCoReviewDegradedAck -RepoRoot $resolvedRepoRoot -RunId $matchedRunId
    }
    if (Test-ContinuousCoReviewOverrideAuthorization -OverrideAuthorization $ack) {
        # FR-020 ANNOUNCED (run-86af61e6 review catch): when the matched run was accepted via the
        # tracker-only reconcile, the human's ack decision must carry that fact too - the reviewed
        # tree id was reused across a tracker-only reconcile, not reviewed against the exact
        # current tree. Withholding it from the degraded-ack paths hid a material fact from the
        # human decision while the fresh path announced it.
        return New-ContinuousCoReviewSignoffGateDecision -Decision 'allow' -Reason 'degraded-evidence-acknowledged' -Message ("{0}Signoff allowed on DEGRADED review evidence (completeness={1}, independence={2}, budget={3}) under a recorded human acknowledgement." -f [string]$honestyBypassNote, $labels.completeness, $labels.independence, $labels.budget) -CurrentTreeId $digest.tree_id -MatchedRunId $matchedRunId -AnchorRef $anchor -EvidenceLabels $labels -Acknowledgement $ack
    }

    return New-ContinuousCoReviewSignoffGateDecision -Decision 'block' -Reason 'degraded-evidence-needs-ack' -Message ("{0}The matching co-review evidence is DEGRADED (completeness={1}, independence={2}, budget={3}); signing off on it needs a recorded human acknowledgement: run ``specrew review --ack-degraded {4} --ack-reason `"<why this assurance level is acceptable>`"`` (or re-run a full independent review)." -f [string]$honestyBypassNote, $labels.completeness, $labels.independence, $labels.budget, $matchedRunId) -CurrentTreeId $digest.tree_id -MatchedRunId $matchedRunId -AnchorRef $anchor -EvidenceLabels $labels
}

function Assert-ContinuousCoReviewSignoffGate {
    param(
        [Parameter(Mandatory)]
        [string] $RepoRoot,

        [AllowEmptyString()][string] $TrunkName = '',

        [string[]] $ExcludedPathPatterns = @(),

        [AllowNull()] $OverrideAuthorization,

        [AllowNull()] $DegradedAcknowledgement,

        [string] $AuthorityConfigPath,
        [string] $CampaignId,
        [string] $TargetLineage,
        [string] $FeatureId,
        [string] $IterationNumber,
        [string] $CampaignStoreRoot
    )

    $decision = Get-ContinuousCoReviewSignoffGateDecision -RepoRoot $RepoRoot -TrunkName $TrunkName `
        -ExcludedPathPatterns $ExcludedPathPatterns -OverrideAuthorization $OverrideAuthorization `
        -DegradedAcknowledgement $DegradedAcknowledgement -AuthorityConfigPath $AuthorityConfigPath `
        -CampaignId $CampaignId -TargetLineage $TargetLineage -FeatureId $FeatureId `
        -IterationNumber $IterationNumber -CampaignStoreRoot $CampaignStoreRoot
    if ($decision.decision -eq 'block') {
        throw "[continuous-co-review-gate] review-signoff refused ($($decision.reason)): $($decision.message)"
    }

    return $decision
}
