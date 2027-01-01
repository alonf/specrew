$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# T073 / FR-025 / SC-019 / SC-020: the boundary-sync wiring for the deterministic
# co-review signoff gate floor.
#
# The DECISION logic lives in review-signoff-evidence-gate.ps1 (loaded via _load.ps1). This
# file is the thin, testable SEAM that Invoke-SpecrewBoundaryStateSync calls so the 1500-line
# sync function stays free of gate logic:
#
#   1. Get-ContinuousCoReviewGateEnforcementEnabled - returns TRUE by default. The old opt-in
#      scalar made the review-signoff backstop inert in exactly the host-switch/compaction case
#      it is supposed to catch. A present co_review_gate_enforcement key is now informational:
#      false/off/disabled no longer bypass review-signoff.
#
#   2. Invoke-ContinuousCoReviewSignoffGateIfEnabled - the boundary-sync entry point. It is a
#      no-op for every boundary except review-signoff. At review-signoff it dot-sources the
#      gate module, writes durable gate-decision evidence, and throws on any `block` decision.
#      Only a MISSING-gate-infrastructure failure (the _load.ps1 dot-source itself failing) is
#      re-wrapped as a clear error; a real block-refusal is NEVER disguised as infrastructure.
#
# This function emits NOTHING on the allow path. Invoke-SpecrewBoundaryStateSync returns a
# single result object that a downstream dispatcher serializes; a stray emission here would make
# that result a 2-element array and silently suppress the pending-verdict stop.

function Get-ContinuousCoReviewGateEnforcementEnabled {
    <#
    .SYNOPSIS
        Return $true for the review-signoff hard gate. The old opt-in/off switch is retained
        only as a parsed compatibility surface and does not bypass review-signoff.
    #>
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    $configPath = Join-Path $ProjectRoot '.specrew/config.yml'
    if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
        return $true
    }

    # Value grammar matches the sibling specrew_version reader in sync-boundary-state.ps1: strip an
    # optional single OR double quote, stop the value at a '#', and tolerate a trailing inline comment.
    # (The earlier `"?...[^"#]...` form silently dropped `true # comment` and `'true'` -> a governance
    # gate the operator believed was ON would stay OFF. 145 F1.)
    foreach ($line in Get-Content -LiteralPath $configPath -Encoding UTF8) {
        if ($line -match '^\s*co_review_gate_enforcement:\s*[''"]?(?<value>[^''"#]+?)[''"]?\s*(?:#.*)?$') {
            return $true
        }
    }

    return $true
}

function Write-ContinuousCoReviewSignoffGateDecisionEvidence {
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$BoundaryType,
        [Parameter(Mandatory = $true)]$Decision
    )

    $root = Join-Path $ProjectRoot '.specrew/review/signoff-gate'
    $historyRoot = Join-Path $root 'history'
    New-Item -ItemType Directory -Path $historyRoot -Force | Out-Null

    $recordedAt = [datetime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture)
    $record = [pscustomobject][ordered]@{
        schema_version = '1.0'
        boundary_type  = $BoundaryType
        recorded_at    = $recordedAt
        decision       = $Decision
    }
    $json = $record | ConvertTo-Json -Depth 100
    $latestPath = Join-Path $root 'latest.json'
    $historyPath = Join-Path $historyRoot ('{0}-{1}.json' -f ($recordedAt -replace '[:-]', ''), ([guid]::NewGuid().ToString('N').Substring(0, 8)))

    foreach ($path in @($latestPath, $historyPath)) {
        if (Get-Command -Name 'Write-SpecrewFileAtomic' -ErrorAction SilentlyContinue) {
            Write-SpecrewFileAtomic -Path $path -Content $json
        }
        else {
            [System.IO.File]::WriteAllText($path, $json, [System.Text.UTF8Encoding]::new($false))
        }
    }
}

function Add-ReviewCampaignSignoffLeftBehind {
    <#
    .SYNOPSIS
        Feature 207 iteration 003 T010 (FR-096): what the review leaves behind, put on the decision of a partial sign-off
        when the refusal it accepts did not carry it (a refusal for findings still open does not). Read from the same
        readers. A store that cannot be read leaves the decision as it is: the human accepted the gap, and the retro then
        says that no listing was recorded.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)]$Decision
    )
    if ($null -ne $Decision.PSObject.Properties['finding_items']) { return }
    try {
        $identity = Resolve-ReviewCampaignPublicIdentity -RepoRoot $ProjectRoot -RunId 'run-gate-probe'
        $campaignId = if ($null -ne $Decision.PSObject.Properties['campaign_id']) { [string]$Decision.campaign_id } else { '' }
        if ([string]::IsNullOrWhiteSpace($campaignId) -or $campaignId -cne [string]$identity.campaign_id) { return }
        $store = Join-Path $ProjectRoot '.specrew/review/authority'
        $read = [ordered]@{
            finding_items = @(Get-ReviewCampaignSignoffFindings -StoreRoot $store -CampaignId $campaignId)
            decided_items = @(Get-ReviewCampaignSignoffDecidedFindings -StoreRoot $store -CampaignId $campaignId)
            feature_id = [string]$identity.feature_id; iteration_number = [string]$identity.iteration_number
        }
        $Decision | Add-Member -NotePropertyMembers $read -Force
    }
    catch { $null = $_ }
}

function Add-ReviewCampaignSignoffUnreviewed {
    # Feature 207 iteration 003 T014 (FR-085): the product files that changed since the last review round, put on the decision
    # that releases the sign-off, and whether the iteration is before a release. A file is left out only when the gate's own
    # rule calls a change to it a record. What cannot be read is said, never left out in silence.
    param([Parameter(Mandatory = $true)][string]$ProjectRoot, [Parameter(Mandatory = $true)]$Decision)
    $value = { param([string]$Name) if ($null -ne $Decision.PSObject.Properties[$Name]) { [string]$Decision.$Name } else { '' } }
    $campaignId = & $value 'campaign_id'; $featureId = & $value 'feature_id'; $current = & $value 'current_tree_id'
    if (-not $current) { $current = & $value 'covered_tree_id' }
    if (-not $campaignId -or -not $featureId -or -not $current) { return }
    $store = Join-Path $ProjectRoot '.specrew/review/authority'
    $changed = @(); $read = $true
    try {
        $reviewed = [string](Get-ReviewCampaignLoopState -StoreRoot $store -CampaignId $campaignId).last_spent_digest
        $paths = Get-ReviewCampaignChangedPathsSinceResult -RepoRoot $ProjectRoot -ReviewedDigest $reviewed -CurrentDigest $current
        if ($null -eq $paths -and $reviewed -cne $current) { $read = $false }
        $changed = @($paths | Where-Object { $null -ne $_ -and
                -not (Test-ReviewCampaignDeltaIsRecordsOnly -ChangedPaths @($_) -RepoRoot $ProjectRoot -FeatureId $featureId -ReviewedTree $reviewed -CurrentTree $current) })
    }
    catch { $read = $false }
    $Decision | Add-Member -NotePropertyMembers ([ordered]@{ changed_since_review = [string[]]$changed; changed_since_review_read = $read }) -Force
    # T015 (FR-088): a sign-off by the human's partial line before a release, with fixes no review has seen, says so.
    try {
        $unreviewed = @(Get-ReviewFeatureUnreviewedFixes -RepoRoot $ProjectRoot -StoreRoot $store -CampaignId $campaignId -UpToThisIteration)
        if ($unreviewed.Count -gt 0 -and [bool](Get-ReviewCampaignFixForward -RepoRoot $ProjectRoot -StoreRoot $store -CampaignId $campaignId).before_release) {
            $Decision | Add-Member -NotePropertyName release_warning -NotePropertyValue ('This iteration is before a release, and these fixes have not been reviewed: {0}.' -f (Format-ReviewUnreviewedFixes -Fixes $unreviewed)) -Force
        }
    }
    catch { $Decision | Add-Member -NotePropertyName release_warning -NotePropertyValue 'This iteration may be before a release, and Specrew could not read which fixes no review has seen.' -Force }
}

function Get-ReviewCampaignSignoffUnreviewedLines {
    # The fixes and the changed files no review round has seen, in the words of the packet file and of the review record.
    [OutputType([string[]])]
    param([Parameter(Mandatory = $true)]$Decision)
    return [string[]]@(
        if ($null -ne $Decision.PSObject.Properties['release_warning']) { [string]$Decision.release_warning }
        if ($null -ne $Decision.PSObject.Properties['finding_items']) {
            @($Decision.finding_items | Where-Object { $null -ne $_ -and $null -ne $_.PSObject.Properties['state'] -and [string]$_.state -ceq 'fixed-not-reviewed' }) | ForEach-Object { Format-ReviewCampaignSignoffFindingLine -Item $_ }
        }
        if ($null -ne $Decision.PSObject.Properties['changed_since_review']) {
            if (-not [bool]$Decision.changed_since_review_read) { 'Specrew could not read which files changed since the last review round.' }
            elseif (@($Decision.changed_since_review).Count -gt 0) { 'Changed since the last review round, seen by no review: ' + (@($Decision.changed_since_review) -join ', ') }
        }
    )
}

function Update-ReviewCampaignSignoffRecordSection {
    # Feature 207 iteration 003 T014 (FR-085): the review record names them too, as plain text in a section of its own at its
    # end, outside the derived independent-review block. Written at the crossing with the listing; the same answer writes
    # nothing, and a sign-off after a round that saw everything takes the section out again.
    param([Parameter(Mandatory = $true)][string]$ProjectRoot, [Parameter(Mandatory = $true)]$Decision)
    foreach ($required in @('feature_id', 'iteration_number', 'changed_since_review')) { if ($null -eq $Decision.PSObject.Properties[$required]) { return } }
    $path = Join-Path $ProjectRoot ('specs/{0}/iterations/{1}/review.md' -f [string]$Decision.feature_id, [string]$Decision.iteration_number)
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return }
    $before = [IO.File]::ReadAllText($path)
    $newline = if ($before.Contains("`r`n")) { "`r`n" } else { "`n" }
    $heading = '## Fixed After the Last Review Round'
    $text = [regex]::Replace($before, '(?ms)(\r?\n)*^' + [regex]::Escape($heading) + '[ \t]*\r?$.*?(?=^## |\z)', $newline + $newline).TrimEnd() + $newline
    $lines = @(Get-ReviewCampaignSignoffUnreviewedLines -Decision $Decision)
    if ($lines.Count -gt 0) {
        $section = @('', $heading, '', 'Written by Specrew at the review sign-off. No review round has seen what is named here.', '') + @($lines | ForEach-Object { '- ' + ($_ -replace '\s+', ' ') })
        $text += ($section -join $newline) + $newline
    }
    elseif ($before -cnotmatch ('(?m)^' + [regex]::Escape($heading))) { return }
    if ($text -cne $before) { [IO.File]::WriteAllText($path, $text, [Text.UTF8Encoding]::new($false)) }
}

function Get-ReviewCampaignSignoffLeftBehindLines {
    # Feature 207 iteration 003 T010 (FR-096): what the sign-off stop's packet names, from the decision that released it:
    # that the sign-off is partial, when it is, and each finding left behind, in the words of the sign-off listing.
    [OutputType([string[]])]
    param([Parameter(Mandatory = $true)]$Decision)
    return [string[]]@(
        if ([string]$Decision.reason -ceq 'human-authorized-partial-override') {
            'This sign-off is partial: the last review does not cover the files as they are now.'
        }
        if ([string]$Decision.reason -ceq 'fixed-after-the-round') {
            'This iteration is not before a release, as its plan says, so no further review round was asked for. The next review starts with the fixes.'
        }
        if ($null -ne $Decision.PSObject.Properties['finding_items']) { @($Decision.finding_items | Where-Object { $null -ne $_ }) | ForEach-Object { Format-ReviewCampaignSignoffFindingLine -Item $_ } }
        if ($null -ne $Decision.PSObject.Properties['decided_items']) { @($Decision.decided_items | Where-Object { $null -ne $_ }) | ForEach-Object { Format-ReviewCampaignSignoffDecidedLine -Item $_ } }
        @(Get-ReviewCampaignSignoffUnreviewedLines -Decision $Decision | Where-Object { $_ -cnotmatch '^Fixed by the crew' })
    )
}

function Write-ReviewCampaignSignoffListing {
    <#
    .SYNOPSIS
        The ONE writer of the sign-off listing (feature 203 T008, correction 3, maintainer 2026-11-09; FR-013): at the
        review-signoff crossing, what the review leaves behind - not covered, follow-ups, demoted - each with id, title,
        location and severity, into one file in the iteration folder. The retro reads that file; nothing else writes it.
    .DESCRIPTION
        Called only when the crossing releases. An empty listing is still written, so a reader can tell "the review left
        nothing behind" from "nothing was recorded". Emits nothing (the boundary-sync result pipeline stays one object).
    #>
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)]$Decision
    )
    foreach ($required in @('finding_items', 'feature_id', 'iteration_number')) {
        if ($null -eq $Decision.PSObject.Properties[$required]) { return }
    }
    $featureId = [string]$Decision.feature_id
    $iteration = [string]$Decision.iteration_number
    if ([string]::IsNullOrWhiteSpace($featureId) -or [string]::IsNullOrWhiteSpace($iteration)) { return }
    $iterationDirectory = Join-Path $ProjectRoot ('specs/{0}/iterations/{1}' -f $featureId, $iteration)
    if (-not (Test-Path -LiteralPath $iterationDirectory -PathType Container)) {
        throw ("[continuous-co-review-gate] review-signoff could not store what the review leaves behind: the iteration folder specs/{0}/iterations/{1} does not exist." -f $featureId, $iteration)
    }
    $items = @($Decision.finding_items | Where-Object { $null -ne $_ } | ForEach-Object {
            [pscustomobject][ordered]@{
                kind = [string]$_.kind; finding_id = [string]$_.finding_id; title = [string]$_.title
                location = [string]$_.location; severity = [string]$_.severity; demoted_from = [string]$_.demoted_from
                # Feature 207 iteration 003 T014 (FR-085): 'fixed-not-reviewed' with the crew's commit, or empty.
                state = $(if ($null -ne $_.PSObject.Properties['state']) { [string]$_.state } else { '' })
                fix_commit = $(if ($null -ne $_.PSObject.Properties['fix_commit']) { [string]$_.fix_commit } else { '' })
                fix_place_checkable = $(if ($null -ne $_.PSObject.Properties['fix_place_checkable']) { [bool]$_.fix_place_checkable } else { $true })
            }
        })
    # Feature 207 iteration 003 T009 (FR-094): what the human decided goes in a field of its own. An older deployed retro
    # scaffold reads items, and refuses a kind it does not know.
    $decided = @()
    if ($null -ne $Decision.PSObject.Properties['decided_items']) {
        $decided = @($Decision.decided_items | Where-Object { $null -ne $_ } | ForEach-Object {
                [pscustomobject][ordered]@{
                    state = [string]$_.state; finding_id = [string]$_.finding_id; title = [string]$_.title; location = [string]$_.location
                    severity = [string]$_.severity; deferred_to = [string]$_.deferred_to; decided_finding_id = [string]$_.decided_finding_id; note = [string]$_.note
                }
            })
    }
    $listing = [pscustomobject][ordered]@{
        schema_version = '1.0'
        feature_id     = $featureId
        iteration      = $iteration
        campaign_id    = $(if ($Decision.PSObject.Properties['campaign_id']) { [string]$Decision.campaign_id } else { '' })
        run_id         = $(if ($Decision.PSObject.Properties['matched_run_id']) { [string]$Decision.matched_run_id } else { '' })
        decision       = [string]$Decision.reason
        recorded_at    = [DateTimeOffset]::UtcNow.ToString('yyyy-MM-ddTHH:mm:sszzz', [Globalization.CultureInfo]::InvariantCulture)
        items          = $items
        decided        = $decided
        # The product files no review round has seen; null when they could not be read.
        changed_since_review = $(if ($null -ne $Decision.PSObject.Properties['changed_since_review'] -and [bool]$Decision.changed_since_review_read) { , [string[]]@($Decision.changed_since_review) } else { $null })
    }
    $json = ConvertTo-Json -InputObject $listing -Depth 8
    $path = Join-Path $iterationDirectory 'review-signoff-listing.json'
    if (Get-Command -Name 'Write-SpecrewFileAtomic' -ErrorAction SilentlyContinue) {
        Write-SpecrewFileAtomic -Path $path -Content $json | Out-Null
    }
    else {
        [System.IO.File]::WriteAllText($path, $json, [System.Text.UTF8Encoding]::new($false))
    }
}

# Get-ContinuousCoReviewTrunkName retired 2026-07-13: the shared co-review-trunk-resolver.ps1 now owns trunk
# resolution end-to-end. The config `co_review_trunk` is precedence level 1 there (Get-ContinuousCoReviewConfiguredTrunk),
# and the gate auto-detects the rest (origin/HEAD, upstream, conventional refs, single pre-feature branch) instead
# of defaulting to 'main'. The wiring below no longer pre-reads a trunk; it lets the gate resolve.

function Invoke-ContinuousCoReviewSignoffTypedLines {
    <#
    .SYNOPSIS
        Feature 207 iteration 002 T028 (FR-078): the review sign-off sync applies the human's stored typed stop lines
        before the sign-off gate decides.
    .DESCRIPTION
        Until this change only a review launch applied the lines a human typed at a review stop. A human who answered
        the stop and was then asked for the sign-off, with no launch in between, was refused as if they had typed
        nothing. The sync now calls the one landing the review command calls (Invoke-ReviewCampaignStopAnswerLanding:
        the same store reader, sender check, plan, facts and stamp) and says of each line what the review command says.
        A line that ends the review, or an answer in the human's own words at a stop that waits for one, is relayed the
        same way.

        -PreflightOnly applies nothing and writes nothing: it names each line the sync will apply and returns them, so
        the caller can say that the sync's answer can differ from the one given as things stand.

        Never a refusal: when the lines cannot be read, that is said in one line and the gate decides on the finding
        ledger as it is. Returns { applied; waiting }.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [switch]$PreflightOnly
    )
    $outcome = [pscustomobject]@{ applied = @(); waiting = @() }
    try {
        $authority = Get-ContinuousCoReviewAuthorityDecision
        if (-not [bool]$authority.valid -or -not [bool]$authority.campaign_authority_enabled) { return $outcome }
        $identity = Resolve-ReviewCampaignPublicIdentity -RepoRoot $ProjectRoot -FeatureId '' -IterationNumber '' -RunId 'run-stop-answer-landing'
        $campaignId = [string]$identity.campaign_id
        if ([string]::IsNullOrWhiteSpace($campaignId)) { return $outcome }
        $storeRoot = Join-Path $ProjectRoot '.specrew/review/authority'
        if ($PreflightOnly) {
            $outcome.waiting = @(Get-ReviewCampaignStopAnswerWaitingLines -ProjectRoot $ProjectRoot -StoreRoot $storeRoot -CampaignId $campaignId)
            foreach ($line in $outcome.waiting) { [Console]::Error.WriteLine(('The sign-off sync will first apply your line "{0}".' -f [string]$line)) }
            return $outcome
        }
        $landing = Invoke-ReviewCampaignStopAnswerLanding -ProjectRoot $ProjectRoot -StoreRoot $storeRoot -CampaignId $campaignId
        $outcome.applied = @($landing.landed | ForEach-Object { [string]$_.verdict_text })
        foreach ($line in $outcome.applied) { [Console]::Error.WriteLine(('Your answer to the review stop was recorded: {0}' -f [string]$line)) }
        foreach ($skippedAnswer in @($landing.skipped)) {
            if ([string]$skippedAnswer.reason -ceq 'already-applied') {
                [Console]::Error.WriteLine(('Your answer was already applied: {0}' -f [string]$skippedAnswer.answer.verdict_text))
                continue
            }
            [Console]::Error.WriteLine(('[continuous-co-review-gate] WARN STOP_ANSWER_NOT_LANDED {0}: {1}' -f [string]$skippedAnswer.reason, [string]$skippedAnswer.answer.verdict_text))
        }
    }
    catch {
        [Console]::Error.WriteLine('[continuous-co-review-gate] WARN STOP_ANSWER_LANDING_FAILED ' + $_.Exception.Message)
        if (-not $PreflightOnly) {
            [Console]::Error.WriteLine('Specrew could not read the lines you typed at the review stop, so none of them was applied this time. They are kept for the next review launch or sign-off.')
        }
    }
    return $outcome
}

function Invoke-ReviewUnreviewedFixesCloseoutGate {
    # Feature 207 iteration 003 T015 (FR-088): the feature closeout is refused while a recorded fix of the feature has been
    # answered by no review round. It reads the store and writes nothing; a project with no review store has none.
    param([Parameter(Mandatory = $true)][string]$ProjectRoot, [AllowNull()][AllowEmptyString()][string]$FeatureRef)
    $store = Join-Path $ProjectRoot '.specrew/review/authority'
    if ([string]::IsNullOrWhiteSpace($FeatureRef) -or -not (Test-Path -LiteralPath (Join-Path $store 'campaigns') -PathType Container)) { return }
    if (-not (Get-Command -Name 'Get-ReviewFeatureUnreviewedFixes' -ErrorAction SilentlyContinue)) { . (Join-Path $PSScriptRoot '_load.ps1') }
    $feature = Split-Path -Leaf $FeatureRef
    try { $fixes = @(Get-ReviewFeatureUnreviewedFixes -RepoRoot $ProjectRoot -StoreRoot $store -CampaignId (Get-ReviewCampaignIdForIteration -FeatureId $feature -IterationNumber '001')) }
    catch { throw ('[continuous-co-review-gate] feature-closeout refused (fixes-unreadable): Specrew could not read whether every recorded fix has been reviewed. What could not be read: {0}' -f $_.Exception.Message) }
    if ($fixes.Count -eq 0) { return }
    $rounds = @($fixes | ForEach-Object { [string]$_.iteration } | Select-Object -Unique | ForEach-Object { 'specrew review --live --feature {0} --iteration {1}' -f $feature, $_ }) -join ' and '
    throw ('[continuous-co-review-gate] feature-closeout refused (fixes-not-reviewed): these fixes have not been reviewed: {0}. Run a review round: {1}. The round is asked about each of them, and the closeout can follow it.' -f (Format-ReviewUnreviewedFixes -Fixes $fixes), $rounds)
}

function Invoke-ContinuousCoReviewSignoffGateIfEnabled {
    <#
    .SYNOPSIS
        At the review-signoff boundary, refuse signoff unless the current reviewed-state
        matches fresh, anchor-covered co-review evidence (FR-025). A no-op for any
        other boundary.
    .DESCRIPTION
        Lets the gate's block-refusal throw propagate (fail-closed). Wraps ONLY the gate-module
        dot-source failure in a clear infrastructure error so a missing gate is never silently
        swallowed AND a real refusal is never mislabeled as infrastructure.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$BoundaryType,
        # Feature 207 iteration 002 T006 (FR-064, E216): the preflight-only sync reaches this gate, so that it says what
        # the sync will. It reads the same decision, with a typed partial sign-off already on record counted as the sync
        # counts it, and writes nothing (FR-050): no request, no decision record, no listing, no finalization.
        [switch]$PreflightOnly
    )

    if ($BoundaryType -ne 'review-signoff') {
        return
    }

    if (-not (Get-ContinuousCoReviewGateEnforcementEnabled -ProjectRoot $ProjectRoot)) {
        return
    }

    # Lazy-load the decision module (and its deps) only when the gate will actually fire.
    # A dot-source failure here is genuine missing infrastructure, not a co-review verdict.
    try {
        $gateLoaderPath = Join-Path $PSScriptRoot '_load.ps1'
        if (-not (Test-Path -LiteralPath $gateLoaderPath -PathType Leaf)) {
            throw "continuous-co-review gate loader not found at '$gateLoaderPath'."
        }
        . $gateLoaderPath
        # Feature 207 E86: the store comes from the root the entry point set (or beside this engine only when the engine
        # lies outside the project), never from the project tree; a deployed engine with no root throws
        # authority-store-unavailable, reported below as the infrastructure failure it is.
        $humanAuthorityPath = Join-Path (Resolve-ContinuousCoReviewHumanAuthorityStoreDirectory -ProjectRoot $ProjectRoot) 'HumanAuthorityStore.ps1'
        if (-not (Test-Path -LiteralPath $humanAuthorityPath -PathType Leaf)) {
            throw "human authority store not found at '$humanAuthorityPath'."
        }
        . $humanAuthorityPath
    }
    catch {
        throw ("[continuous-co-review-gate] review-signoff cannot be evaluated because the gate infrastructure failed to load: {0}" -f $_.Exception.Message)
    }

    # The throw on a `block` decision propagates verbatim (fail-closed). The trunk is resolved by the shared
    # resolver INSIDE the gate (config co_review_trunk -> origin/HEAD -> upstream -> conventional refs -> single
    # pre-feature branch, else fail-closed with a config instruction), so a non-`main`-trunk repo no longer fails
    # closed and there is no 'main' default to pre-read here. The decision is persisted before either throw/allow
    # so a failed signoff leaves inspectable evidence.
    # Feature 207 iteration 002 T028 (FR-078): the human's stored typed stop lines are applied first, so the gate decides
    # on the finding ledger as their lines left it. The preflight-only run applies none and names them.
    $typedLines = Invoke-ContinuousCoReviewSignoffTypedLines -ProjectRoot $ProjectRoot -PreflightOnly:$PreflightOnly
    $decision = Get-ContinuousCoReviewSignoffGateDecision -RepoRoot $ProjectRoot -NoPublish:$PreflightOnly
    if ($decision.decision -eq 'block') {
        $treeId = [string]$decision.current_tree_id
        $campaignId = if ($decision.PSObject.Properties['campaign_id']) { [string]$decision.campaign_id } else { '' }
        if (-not [string]::IsNullOrWhiteSpace($treeId) -and -not [string]::IsNullOrWhiteSpace($campaignId)) {
            # SPECREW-AUTHORITY-CONSUMER: partial-review-signoff
            $capturedOverride = Get-SpecrewReviewSignoffOverrideAuthorization -ProjectRoot $ProjectRoot `
                -ExpectedTargetTreeId $treeId -ExpectedCampaignId $campaignId
            # W77: THE ACCEPTANCE CARRIES ACROSS THE COMMITS THIS GATE'S OWN PREFLIGHT DEMANDED.
            #
            # The lookup above is exact-tree, so an acceptance typed at the landing is orphaned the
            # moment the sync's preflight requires the lint commits and the owed review.md - the gate
            # then refuses a movement it caused, and asks the human to authorize the same gap twice.
            # Carried only across a RECORDS-ONLY delta: no source moved, so the coverage gap the human
            # accepted is the same gap. A source delta still refuses, correctly.
            if ($null -eq $capturedOverride -and (Get-Command Get-SpecrewCarriedSignoffOverrideAuthorization -ErrorAction SilentlyContinue)) {
                $featureRef = if ($decision.PSObject.Properties['feature_id']) { [string]$decision.feature_id } else { '' }
                try {
                    $capturedOverride = Get-SpecrewCarriedSignoffOverrideAuthorization -ProjectRoot $ProjectRoot `
                        -CurrentTreeId $treeId -CampaignId $campaignId -FeatureId $featureRef
                }
                catch { $capturedOverride = $null }
            }
            if ($null -ne $capturedOverride) {
                $refused = $decision
                $decision = Get-ContinuousCoReviewSignoffGateDecision -RepoRoot $ProjectRoot -OverrideAuthorization $capturedOverride -NoPublish:$PreflightOnly
                # Correction 3: the human accepted the gap the refusal named, so the listing stored at this crossing is the
                # refusal's own: what stays uncovered is exactly what partial coverage leaves behind.
                foreach ($carried in @('finding_items', 'decided_items', 'feature_id', 'iteration_number', 'campaign_id')) {
                    if ($null -ne $refused.PSObject.Properties[$carried] -and $null -eq $decision.PSObject.Properties[$carried]) {
                        $decision | Add-Member -NotePropertyName $carried -NotePropertyValue $refused.$carried -Force
                    }
                }
                # T015 (FR-088): and the files it covers, which the accepted refusal named and this decision does not.
                $decision | Add-Member -NotePropertyName covered_tree_id -NotePropertyValue $treeId -Force
                Add-ReviewCampaignSignoffLeftBehind -ProjectRoot $ProjectRoot -Decision $decision
            }
        }
    }
    if ($PreflightOnly) {
        if ($decision.decision -eq 'block') {
            $waitingCount = @($typedLines.waiting).Count
            if ($waitingCount -gt 0) {
                $waitingWords = if ($waitingCount -eq 1) { 'the line' } else { ('the {0} lines' -f $waitingCount) }
                throw "[continuous-co-review-gate] review-signoff would be refused ($($decision.reason)): $($decision.message) This was the preflight-only run: nothing was written. The sign-off sync first applies $waitingWords you typed at the review stop, which this run did not do because it writes nothing, so the sync's answer can differ: run the sync."
            }
            throw "[continuous-co-review-gate] review-signoff would be refused ($($decision.reason)): $($decision.message) This was the preflight-only run: nothing was written. The sign-off sync itself will refuse the same way, and it is the run that says what you can do next."
        }
        return
    }
    if ($decision.decision -eq 'block') {
        $treeId = [string]$decision.current_tree_id
        $campaignId = if ($decision.PSObject.Properties['campaign_id']) { [string]$decision.campaign_id } else { '' }
        if ($treeId -cmatch '^[a-f0-9]{40,64}$' -and $campaignId -cmatch '^cmp-[a-z0-9][a-z0-9-]{1,190}$') {
            $request = Write-SpecrewReviewSignoffOverrideRequest -ProjectRoot $ProjectRoot -TargetTreeId $treeId `
                -CampaignId $campaignId -RunId ([string]$decision.matched_run_id)
            $decision | Add-Member -NotePropertyName override_request -NotePropertyValue $request -Force
            # Feature 207 iteration 003 T015 (FR-088): a refusal for fixes no review has seen names one way out, a review round.
            if ([string]$decision.reason -cne 'fixes-not-reviewed') {
            # THE MESSAGE MUST NAME THE SEQUENCE, NOT ONLY THE PHRASE.
            #
            # Measured, 2026-08-30 (DRIFT-199-I002-033/-034): a maintainer typed a valid approval three
            # times and signoff refused three times. Not once was the phrase wrong. The approval binds to
            # the reviewed-state digest, and ANY commit under `specs/**` between the request being written
            # and the retry moves that digest - so writing the very records a signoff needs invalidates the
            # approval that permits it. The corrected operator sequence needs three clauses, one of which
            # ("re-run the gate first, to refresh the pending request") no user would guess and this message
            # did not teach. `latest-result-not-current` named the symptom and left no reachable action.
            #
            # The fourth clause is newer and cost a fourth attempt: the capture reads the rationale as
            # EVERYTHING from the dash to the end of the message and rejects it over 2000 characters, so an
            # approval followed by any further discussion in the same message is discarded in silence.
            # Until that is fixed at its source, the message has to say it.
            $decision.message = [string]$decision.message +
                ' If you intentionally accept partial coverage for this exact tree, do these three things in order, with NO commits anywhere between them:' +
                ' (1) run this same command once, which refreshes the pending request against your files as they are right now - an approval binds to a specific state, and a request from before your last commit is already stale;' +
                ' (2) type, as a normal chat message and as the WHOLE message with nothing after it: approved for partial review signoff - <why accepting it is safe>;' +
                ' (3) run this same command again immediately.' +
                ' Writing records - a drift entry, a plan note - between (1) and (3) moves the state your approval was bound to and it will refuse again, which is not a rejection of your reasoning.' +
                ' Specrew captures that typed reply before the next attempt; command-line identity fields are not authority.'
            }
        }
    }
    Write-ContinuousCoReviewSignoffGateDecisionEvidence -ProjectRoot $ProjectRoot -BoundaryType $BoundaryType -Decision $decision
    # Feature 207 iteration 002 T006 follow-up: the sentence that counts what the human deferred or dropped, kept for the
    # writer of the sign-off stop's packet file in this same run (Sync-SpecrewPendingVerdictStopArtifact). A display line: a
    # count that cannot be read leaves the line out and refuses nothing.
    $script:ContinuousCoReviewSignoffTypedClosureLine = ''
    # Feature 207 iteration 003 T010 (FR-096): and each finding the sign-off leaves behind, by name, for the same file.
    $script:ContinuousCoReviewSignoffLeftBehindLines = @()
    if ($decision.decision -ne 'block') {
        Add-ReviewCampaignSignoffUnreviewed -ProjectRoot $ProjectRoot -Decision $decision
        Write-ReviewCampaignSignoffListing -ProjectRoot $ProjectRoot -Decision $decision
        Update-ReviewCampaignSignoffRecordSection -ProjectRoot $ProjectRoot -Decision $decision
        $script:ContinuousCoReviewSignoffLeftBehindLines = @(Get-ReviewCampaignSignoffLeftBehindLines -Decision $decision)
        try {
            $closureCampaign = if ($decision.PSObject.Properties['campaign_id']) { [string]$decision.campaign_id } else { '' }
            if (-not [string]::IsNullOrWhiteSpace($closureCampaign)) {
                $script:ContinuousCoReviewSignoffTypedClosureLine = [string](Get-ReviewCampaignTypedClosureLine `
                        -StoreRoot (Join-Path $ProjectRoot '.specrew/review/authority') -CampaignId $closureCampaign)
            }
        }
        catch { $script:ContinuousCoReviewSignoffTypedClosureLine = '' }
    }
    if ($decision.decision -eq 'block') {
        throw "[continuous-co-review-gate] review-signoff refused ($($decision.reason)): $($decision.message)"
    }
}
