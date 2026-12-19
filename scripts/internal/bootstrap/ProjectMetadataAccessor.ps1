<#
.SYNOPSIS
  Resolve a feature ref against project-local metadata and git merged-status.
.DESCRIPTION
  Resource accessor (IDesign): reads the feature's project-local presence (specs/<ref>/) and
  corroborates "not resumable" with git merged-status (data-storage d3). The feature ref is
  always re-resolved against the current project root - the committed absolute path is never
  trusted (FR-015). Git calls fail safe (a failure means "not provably merged", never a false
  clear). Feature 174 (FR-014, FR-015). Active-features registry + closeout-artifact signals
  are layered in later; presence + merged-status is the iteration-001 floor.
#>

function Test-SpecrewFeatureLocal {
    # specs/<ref>/ exists under the current project root.
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string] $SpecsRoot, [Parameter(Mandatory)][string] $FeatureRef)
    return (Test-Path -LiteralPath (Join-Path $SpecsRoot $FeatureRef) -PathType Container)
}

function Test-SpecrewBranchMergedToBase {
    # True when $Branch is fully merged into $BaseBranch (its tip is an ancestor of base).
    # Fails safe: any git error (missing branch/repo) returns $false, never a false "merged".
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string] $RepoRoot,
        [Parameter(Mandatory)][string] $Branch,
        [Parameter(Mandatory)][string] $BaseBranch
    )
    try {
        & git -C $RepoRoot merge-base --is-ancestor $Branch $BaseBranch 2>$null
        return ($LASTEXITCODE -eq 0)
    }
    catch { return $false }
}

function Get-SpecrewFeatureResumable {
    # Compose project-local presence + git merged-status into a resumability verdict.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string] $ProjectRoot,
        [Parameter(Mandatory)][string] $FeatureRef,
        [Parameter()][string] $BaseBranch = 'main'
    )
    $present = Test-SpecrewFeatureLocal -SpecsRoot (Join-Path $ProjectRoot 'specs') -FeatureRef $FeatureRef
    $merged = $false
    if ($present) {
        $merged = Test-SpecrewBranchMergedToBase -RepoRoot $ProjectRoot -Branch $FeatureRef -BaseBranch $BaseBranch
    }
    [pscustomobject]@{
        feature_ref = $FeatureRef
        present     = $present
        merged      = $merged
        resumable   = ($present -and -not $merged)
    }
}

function Resolve-SpecrewBranchFeatureRef {
    # Resolve the active feature from the CURRENT git branch when no persisted anchor names one yet.
    # The pre-specify WORKSHOP window is the gap (F-174 T050): specs/<feature>/ already exists (Spec Kit's
    # create-new-feature scaffolds it before the workshop runs), but no boundary has crossed, so
    # start-context.json session_state.feature_ref is still blank. Without a feature, the Stop floor-writer
    # stamps an empty active_feature -> Test-SpecrewHandoverValidity returns 'no-feature' -> the handover is
    # NEVER surfaced on resume (the agent re-derives the whole situation from scratch - minutes). In Spec Kit
    # the branch name IS the feature slug (the specs dir shares its name), so the branch is the authoritative,
    # MULTI-FEATURE-SAFE key (a disk scan of specs/ would be ambiguous; the branch is not).
    #   Returns the branch as the feature ref ONLY when it matches the Spec Kit feature-branch contract
    #   (^\d{3}[-_]) AND specs/<branch>/ exists locally; else $null. So on main / a non-feature branch / a
    #   closed feature whose dir was deleted -> $null (no bogus stamp; identical to today's behavior). The
    #   read-side Test-SpecrewHandoverValidity still re-checks present + not-merged + the 24h freshness bound,
    #   so a feature merged AFTER the stamp is caught on resume. Git failure -> $null (fail-safe). F-174 (T050).
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string] $ProjectRoot)

    $branch = $null
    try {
        $out = @(& git -C $ProjectRoot branch --show-current 2>$null)
        if ($LASTEXITCODE -eq 0 -and $out.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace([string]$out[0])) {
            $branch = ([string]$out[0]).Trim()
        }
    }
    catch { return $null }

    if ([string]::IsNullOrWhiteSpace($branch)) { return $null }
    if ($branch -notmatch '^\d{3}[-_]') { return $null }
    if (-not (Test-SpecrewFeatureLocal -SpecsRoot (Join-Path $ProjectRoot 'specs') -FeatureRef $branch)) { return $null }
    return $branch
}

function Get-SpecrewLensDecisionSummary {
    # F-174 iter-11 (T008, DF-1): a ONE-LINE decision recap for a design-workshop lens record, so a resume can
    # surface WHAT WAS DECIDED (the decision topics), not just the lens NAME (the iteration-010 multi-host
    # dogfood: pointer-mode hosts echoed lens names while the real decisions sat unread in the records).
    # Extracts the '## Decision N - <title>' headings (the design-workshop record convention) and joins their
    # titles, bounded. Fail-open: any read error / a record with no decision headings -> $null (the caller
    # falls back to the bare lens name).
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string] $RecordPath, [int] $MaxDecisions = 4, [int] $MaxLength = 220)
    try {
        if (-not (Test-Path -LiteralPath $RecordPath -PathType Leaf)) { return $null }
        $titles = New-Object System.Collections.Generic.List[string]
        foreach ($line in (Get-Content -LiteralPath $RecordPath -ErrorAction Stop)) {
            # '## Decision <N|Nb> [-|–|—|:] <title>' - anchor on the decision-id token (\S+) then the FIRST
            # separator, so an internal hyphen in the title (e.g. 'Atomic write-replace') is NOT mistaken for the
            # separator (review-signoff P5-1) and the em-dash (U+2014) is supported alongside hyphen/en-dash/colon.
            $m = [regex]::Match([string]$line, '^##\s+Decision\s+\S+\s*[-–—:]\s*(.+?)\s*$')
            if ($m.Success) {
                $t = ($m.Groups[1].Value -replace '`', '').Trim()
                if (-not [string]::IsNullOrWhiteSpace($t)) { $titles.Add($t) | Out-Null }
            }
        }
        if ($titles.Count -eq 0) { return $null }
        $shown = @($titles | Select-Object -First $MaxDecisions)
        $summary = ($shown -join '; ')
        if ($titles.Count -gt $MaxDecisions) { $summary += (' (+{0} more)' -f ($titles.Count - $MaxDecisions)) }
        if ($summary.Length -gt $MaxLength) { $summary = $summary.Substring(0, $MaxLength - 1).TrimEnd() + [char]0x2026 }
        return $summary
    }
    catch { return $null }
}

function Get-SpecrewWorkshopProgress {
    # Deterministic DISK-TRUTH scan of a feature's in-flight intent + status, for the bootstrap directive
    # (F-174 T050 round-2 finding): on resume, the intent (spec.md) and status (workshop records +
    # lens-applicability.json moved_on flags) ARE on disk, but nothing SURFACED them - so copilot asked
    # "what do you want to build" with the answer sitting in spec.md, and codex reported the hollow handover
    # then stopped ("re-derive from the artifacts" as an abstract pointer gets skimmed; surfaced CONTENT gets
    # followed - the iter-7 inline-the-contract lesson again). This accessor reads, the directive renders.
    # Fail open: any read error -> the empty shape (never blocks the bootstrap).
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string] $ProjectRoot,
        [Parameter(Mandatory)][string] $FeatureRef
    )

    $featureDir = Join-Path (Join-Path $ProjectRoot 'specs') $FeatureRef
    $specPath = Join-Path $featureDir 'spec.md'
    $specExists = Test-Path -LiteralPath $specPath -PathType Leaf

    # Lens records persisted under the workshop folder (the per-lens durable checkpoints).
    $lensRecords = @()
    try {
        $wdir = Join-Path $featureDir 'workshop'
        if (Test-Path -LiteralPath $wdir -PathType Container) {
            $lensRecords = @(Get-ChildItem -LiteralPath $wdir -Filter '*.md' -File |
                    ForEach-Object { [System.IO.Path]::GetFileNameWithoutExtension($_.Name) } |
                    Where-Object { $_ -ne 'lens-applicability' } | Sort-Object)
        }
    }
    catch { $lensRecords = @() }

    # lens-applicability.json: selected lenses + per-lens moved_on (done) flags. Hosts have written it both
    # feature-level (the skill's contract) and under workshop/ - accept either.
    $selected = @(); $done = @(); $applicabilityFound = $false
    foreach ($cand in @((Join-Path $featureDir 'lens-applicability.json'), (Join-Path (Join-Path $featureDir 'workshop') 'lens-applicability.json'))) {
        if (-not (Test-Path -LiteralPath $cand -PathType Leaf)) { continue }
        try {
            $la = Get-Content -LiteralPath $cand -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            $applicabilityFound = $true
            # StrictMode-safe local reads (this accessor stays self-contained; no SessionStateAccessor dep).
            $selProp = $la.PSObject.Properties['selected']
            if ($selProp -and $null -ne $selProp.Value) { $selected = @($selProp.Value | ForEach-Object { [string]$_ }) }
            $wProp = $la.PSObject.Properties['workshop']
            if ($wProp -and $null -ne $wProp.Value) {
                foreach ($p in $wProp.Value.PSObject.Properties) {
                    $mo = $p.Value.PSObject.Properties['moved_on']
                    if ($mo -and [bool]$mo.Value) { $done += [string]$p.Name }
                }
            }
            break
        }
        catch { continue }
    }

    # done = the union of moved_on records and persisted lens files (a host that writes the file but not the
    # json - codex - still counts as progressed); remaining = selected minus done, in selected order.
    $doneAll = @(@($done) + @($lensRecords) | Select-Object -Unique)
    $remaining = @($selected | Where-Object { $doneAll -notcontains $_ })

    # F-174 iter-11 (T008, DF-1): a one-line decision recap per DONE lens that has a workshop record, so the
    # resume directive can surface WHAT WAS DECIDED, not just the lens name. Ordered by $doneAll; only lenses
    # with an extractable decision summary appear (a record-less moved_on lens stays in `done` as a name only).
    $wdir = Join-Path $featureDir 'workshop'
    $doneDecisions = New-Object System.Collections.Generic.List[object]
    foreach ($lens in $doneAll) {
        $summary = Get-SpecrewLensDecisionSummary -RecordPath (Join-Path $wdir ($lens + '.md'))
        if (-not [string]::IsNullOrWhiteSpace($summary)) {
            $doneDecisions.Add([pscustomobject]@{ lens = [string]$lens; summary = $summary }) | Out-Null
        }
    }

    [pscustomobject]@{
        feature_ref    = $FeatureRef
        spec_exists    = $specExists
        spec_path      = if ($specExists) { "specs/$FeatureRef/spec.md" } else { $null }
        selected       = $selected
        done           = $doneAll
        # .ToArray() not @($doneDecisions): the array-subexpression operator on this List[object] of
        # pscustomobjects throws "Argument types do not match" as a hashtable value (a PowerShell quirk); the
        # explicit List.ToArray() is the reliable conversion.
        done_decisions = $doneDecisions.ToArray()
        remaining      = $remaining
        has_applicability = $applicabilityFound
        in_flight      = ($specExists -or ($doneAll.Count -gt 0))
    }
}

function Test-SpecrewWorkshopDecisionBindings {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)]$Applicability)

    $seen = [ordered]@{}
    $selected = if ($Applicability.PSObject.Properties['selected']) { @($Applicability.selected | ForEach-Object { [string]$_ }) } else { @() }
    $records = if ($Applicability.PSObject.Properties['workshop']) { $Applicability.workshop } else { $null }
    if ($null -eq $records) {
        return [pscustomobject]@{ valid = $true; reason = 'workshop-decision-bindings-absent'; conflict = $null }
    }

    foreach ($lens in $selected) {
        $entryProperty = $records.PSObject.Properties[$lens]
        if (-not $entryProperty -or $null -eq $entryProperty.Value) { continue }
        $entry = $entryProperty.Value
        $movedProperty = $entry.PSObject.Properties['moved_on']
        if (-not $movedProperty -or $movedProperty.Value -isnot [bool] -or -not [bool]$movedProperty.Value) { continue }

        $bindingsProperty = $entry.PSObject.Properties['bindings']
        if (-not $bindingsProperty) { continue } # Backward-compatible for workshop records created before bindings existed.
        $bindings = $bindingsProperty.Value
        if ($null -eq $bindings -or $bindings -is [System.Array] -or $bindings -is [string] -or $bindings -is [ValueType]) {
            return [pscustomobject]@{
                valid = $false; reason = 'workshop-decision-bindings-invalid'
                conflict = [pscustomobject]@{ binding = $null; prior_lens = $null; prior_value = $null; lens = $lens; value = $null }
            }
        }

        foreach ($bindingProperty in $bindings.PSObject.Properties) {
            $name = [string]$bindingProperty.Name
            $value = if ($bindingProperty.Value -is [string]) { ([string]$bindingProperty.Value).Trim() } else { '' }
            # THE TWO PATTERNS DIFFER IN EXACTLY ONE CHARACTER, AND IT IS THE ONE PEOPLE USE.
            #
            #   name  ^[a-z][a-z0-9.-]{0,63}$        - dot and hyphen, NO UNDERSCORE
            #   value ^[a-z0-9][a-z0-9._-]{0,127}$   - dot, hyphen AND UNDERSCORE
            #
            # Measured in the field (ConsoleFractal, 2026-08-30): a workshop was rejected for the binding
            # NAME `decomposition_style`, and the refusal printed the VALUE - which was perfectly valid -
            # alongside a casing example that has nothing to do with underscores. The agent recovered by
            # trial rather than by reading the message. A single `-or` cannot say which side failed, so the
            # refusal downstream had nothing to name and named the wrong thing confidently.
            #
            # The asymmetry itself is recorded as a beta4 schema question (DRIFT-199-I002-029): either the
            # name pattern gains `_` or the difference is documented where an author will meet it. Widening
            # what the validator ACCEPTS is a contract change and is not made mid-batch; what is fixed here
            # is that a refusal must name the field that failed and the rule that failed it.
            $namePattern = '^[a-z][a-z0-9.-]{0,63}$'
            $valuePattern = '^[a-z0-9][a-z0-9._-]{0,127}$'
            $nameOk = ($name -cmatch $namePattern)
            $valueOk = ($value -cmatch $valuePattern)
            if (-not $nameOk -or -not $valueOk) {
                $failedField = if (-not $nameOk) { 'name' } else { 'value' }
                $failedText = if (-not $nameOk) { $name } else { $value }
                $failedRule = if (-not $nameOk) {
                    'lowercase letters, digits, dots and hyphens only, starting with a letter - underscores are NOT allowed in a decision name'
                }
                else {
                    'lowercase letters, digits, dots, hyphens and underscores only, starting with a letter or digit'
                }
                return [pscustomobject]@{
                    valid = $false; reason = 'workshop-decision-bindings-invalid'
                    conflict = [pscustomobject]@{
                        binding = $name; prior_lens = $null; prior_value = $null; lens = $lens; value = $value
                        failed_field = $failedField; failed_text = $failedText; failed_rule = $failedRule
                    }
                }
            }
            if ($seen.Contains($name)) {
                $prior = $seen[$name]
                if ([string]$prior.value -cne $value) {
                    return [pscustomobject]@{
                        valid = $false; reason = 'workshop-decision-binding-conflict'
                        conflict = [pscustomobject]@{
                            binding = $name; prior_lens = [string]$prior.lens; prior_value = [string]$prior.value
                            lens = $lens; value = $value
                        }
                    }
                }
            }
            else { $seen[$name] = [pscustomobject]@{ lens = $lens; value = $value } }
        }
    }

    return [pscustomobject]@{ valid = $true; reason = 'workshop-decision-bindings-consistent'; conflict = $null }
}

function Test-SpecrewWorkshopIntakeLensName {
    # The intake-lens set has exactly ONE definition - Get-SpecrewWorkshopIntakeLenses in
    # workshop-authority-store.ps1 - and the comment above that definition records what happened the last time
    # it was enumerated by hand in several places: the copies drifted and the lens writer refused the FIRST lens
    # of every workshop. This accessor is loaded by the Stop hook on paths where the extension is not in scope,
    # so it prefers the shared predicate and keeps its fallback to the literal in exactly one place rather than
    # adding another hand-written copy of the set.
    [OutputType([bool])]
    param([Parameter(Mandatory)][AllowEmptyString()][string] $Lens)
    if (Get-Command Test-SpecrewWorkshopIntakeLens -ErrorAction SilentlyContinue) {
        return [bool](Test-SpecrewWorkshopIntakeLens -Lens $Lens)
    }
    return ($Lens -ceq 'product-domain')
}

function Get-SpecrewWorkshopLifecycleState {
    # Strict, controller-owned workshop lifecycle truth for Stop classification. Unlike
    # Get-SpecrewWorkshopProgress (a deliberately lenient bootstrap/resume projection), this accessor treats the
    # exact scoped lens-applicability.json as authority and requires every completed lens to carry the full skill
    # contract plus its durable Markdown record. Any ambiguous, stale, malformed, or partially-persisted completion
    # fails closed to `invalid`, so the Stop provider resumes ordinary enforcement instead of suppressing forever.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string] $ProjectRoot,
        [Parameter(Mandatory)][string] $FeatureRef,
        [AllowNull()][string] $IterationNumber
    )

    $scope = if ([string]::IsNullOrWhiteSpace($IterationNumber)) { 'feature' } else { 'iteration' }
    $featureRoot = Join-Path (Join-Path $ProjectRoot 'specs') $FeatureRef
    $scopeRoot = if ($scope -eq 'iteration') { Join-Path $featureRoot ("iterations/{0}" -f $IterationNumber) } else { $featureRoot }
    $artifactPath = Join-Path $scopeRoot 'lens-applicability.json'
    $workshopRoot = Join-Path $scopeRoot 'workshop'
    # Intake (`product-domain`) completion is durable in the TWO RECORDS the agenda writer requires, and it is
    # deliberately NOT durable in the controller: confirm-workshop-agenda.ps1 clears the `workshop` map when it
    # writes the confirmed agenda, and that empty map is the product's normal post-agenda state
    # (DRIFT-199-I003-092). Three crews in a row read the emptiness as silent data loss; one of them re-ran the
    # lens writer to "restore" it and left its controller invalid for every lens (B4F-035, B4F-041). Surfacing
    # completion here is the display half of that fix - the state an agent prints now says the intake topic is
    # recorded and names the records, so an empty map is no longer the only thing there is to see.
    #
    # It is a SEPARATE field rather than an entry in `completed`: `completed` is the technical-lens list, two
    # accessor tests pin it by exact count, and `remaining` is unchanged - so no existing reader shifts under
    # this. The records are FEATURE-scoped even when this accessor is called for an iteration, because the
    # writer that guarantees them is feature-scoped.
    $intakeRecordNames = @('workshop/product-domain.md', 'workshop/product-domain.yml')
    $intakeCompleted = $false
    $intakeEvidence = $null
    try {
        $intakeRecordsPresent = $true
        foreach ($intakeRecordName in $intakeRecordNames) {
            $intakeRecordPath = Join-Path $featureRoot $intakeRecordName
            if (-not (Test-Path -LiteralPath $intakeRecordPath -PathType Leaf)) { $intakeRecordsPresent = $false; break }
            $intakeRecordItem = Get-Item -LiteralPath $intakeRecordPath -ErrorAction Stop
            if ($intakeRecordItem.Length -le 0 -or $intakeRecordItem.Length -gt 262144) { $intakeRecordsPresent = $false; break }
        }
        if ($intakeRecordsPresent) {
            $intakeCompleted = $true
            $intakeEvidence = ($intakeRecordNames -join ', ')
        }
    }
    catch { $intakeCompleted = $false; $intakeEvidence = $null }

    function New-WorkshopStateResult {
        param(
            [string] $Status,
            [string] $Reason,
            [string[]] $Selected = @(),
            [string[]] $Completed = @(),
            [string[]] $Remaining = @(),
            [AllowNull()][string] $CurrentLens = $null,
            [AllowNull()][string] $AgendaStatus = $null,
            [AllowNull()]$BindingConflict = $null
        )
        [pscustomobject]@{
            status           = $Status
            valid            = ($Status -in @('active', 'complete'))
            reason           = $Reason
            scope            = $scope
            feature_ref      = $FeatureRef
            iteration_number = if ($scope -eq 'iteration') { $IterationNumber } else { $null }
            artifact_path    = $artifactPath
            selected         = @($Selected)
            completed        = @($Completed)
            remaining        = @($Remaining)
            current_lens     = $CurrentLens
            agenda_status    = $AgendaStatus
            binding_conflict = $BindingConflict
            intake_completed = $intakeCompleted
            intake_evidence  = $intakeEvidence
        }
    }

    try {
        if ($FeatureRef -cnotmatch '^[0-9]{3}-[a-z0-9][a-z0-9-]{0,63}$') {
            return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-feature-ref-invalid'
        }
        if ($scope -eq 'iteration' -and $IterationNumber -cnotmatch '^[0-9]{3,}$') {
            return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-iteration-number-invalid'
        }
        if (-not (Test-Path -LiteralPath $artifactPath -PathType Leaf)) {
            return New-WorkshopStateResult -Status 'absent' -Reason 'workshop-applicability-absent'
        }
        $item = Get-Item -LiteralPath $artifactPath -ErrorAction Stop
        if ($item.Length -le 0 -or $item.Length -gt 262144) {
            return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-applicability-size-invalid'
        }
        $applicability = Get-Content -LiteralPath $artifactPath -Raw -Encoding UTF8 -ErrorAction Stop |
            ConvertFrom-Json -Depth 20 -ErrorAction Stop
        if ($null -eq $applicability -or $applicability -is [System.Array]) {
            return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-applicability-root-invalid'
        }

        foreach ($requiredBoolean in @('workshop_intake', 'confirmation_required')) {
            $property = $applicability.PSObject.Properties[$requiredBoolean]
            if (-not $property -or $property.Value -isnot [bool] -or -not [bool]$property.Value) {
                return New-WorkshopStateResult -Status 'invalid' -Reason ("workshop-{0}-invalid" -f ($requiredBoolean -replace '_', '-'))
            }
        }

        # A new feature enters the workshop before a technical-lens agenda exists: product-domain questions run
        # first, and only their answers make the agenda informed. That phase still needs durable controller truth
        # so an ordinary question is not mistaken for a generic material-work stop. `pending-confirmation` is a
        # deliberately narrow feature-only shape. Once the human confirms the agenda, the writer changes it to
        # `confirmed` and supplies the ordinary nonempty selected list. Artifacts that predate this field remain
        # compatible and are treated as confirmed.
        $agendaStatus = 'confirmed'
        $agendaStatusProperty = $applicability.PSObject.Properties['agenda_status']
        if ($agendaStatusProperty) {
            if ($agendaStatusProperty.Value -isnot [string] -or
                [string]$agendaStatusProperty.Value -cnotin @('pending-confirmation', 'confirmed')) {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-agenda-status-invalid'
            }
            $agendaStatus = [string]$agendaStatusProperty.Value
        }

        $selectedProperty = $applicability.PSObject.Properties['selected']
        if (-not $selectedProperty -or $selectedProperty.Value -isnot [System.Array]) {
            return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-selected-invalid' -AgendaStatus $agendaStatus
        }
        $selected = @($selectedProperty.Value | ForEach-Object { [string]$_ })

        $workshopProperty = $applicability.PSObject.Properties['workshop']
        if (-not $workshopProperty -or $null -eq $workshopProperty.Value -or
            $workshopProperty.Value -is [System.Array] -or $workshopProperty.Value -is [string] -or
            $workshopProperty.Value -is [ValueType]) {
            return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-record-map-invalid' -Selected $selected -AgendaStatus $agendaStatus
        }
        $records = $workshopProperty.Value

        # New beta3 workshops opt into complete agenda coverage. This is intentionally marker-gated so historical
        # v1/v2 workshop records stay readable, while every freshly initialized feature must account for the whole
        # technical-lens catalog: selected lenses carry depth + a concrete decision, omitted lenses carry a visible
        # reason, and the exact selection carries human confirmation before lens 1 can become current.
        $agendaContract = $null
        $agendaContractProperty = $applicability.PSObject.Properties['agenda_contract']
        if ($agendaContractProperty) {
            if ($agendaContractProperty.Value -isnot [string] -or [string]$agendaContractProperty.Value -cne 'complete-coverage-v1') {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-agenda-contract-invalid' -Selected $selected -AgendaStatus $agendaStatus
            }
            $agendaContract = [string]$agendaContractProperty.Value
        }
        $humanTurnContract = $null
        $humanTurnContractProperty = $applicability.PSObject.Properties['human_turn_contract']
        if ($humanTurnContractProperty) {
            if ($humanTurnContractProperty.Value -isnot [string] -or [string]$humanTurnContractProperty.Value -cne 'typed-turns-v1') {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-human-turn-contract-invalid' -Selected $selected -AgendaStatus $agendaStatus
            }
            $humanTurnContract = [string]$humanTurnContractProperty.Value
            $authorityStorePath = Join-Path $ProjectRoot '.specify/extensions/specrew-speckit/scripts/workshop-authority-store.ps1'
            # Feature 203 T002 (DA-8): with a live-engine pin configured, the store loads from the pin's deployed tree
            # only, never the project's; an unusable pin loads none. A pin record with a missing or failing helper
            # loads none either (round 2, finding 4), as in the dispatcher and the turn-end store.
            $liveEngineHelper = Join-Path (Split-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) -Parent) 'extensions/specrew-speckit/scripts/live-engine-resolution.ps1'
            $pinnedStore = Test-Path -LiteralPath (Join-Path $ProjectRoot '.specrew/runtime/live-engine.json') -PathType Leaf
            if ($pinnedStore) {
                $authorityStorePath = $null
                if (Test-Path -LiteralPath $liveEngineHelper -PathType Leaf) {
                    try {
                        if (-not (Get-Command Resolve-SpecrewLiveEngineExtensionScript -ErrorAction SilentlyContinue)) { . $liveEngineHelper }
                        $authorityStorePath = [string](Resolve-SpecrewLiveEngineExtensionScript -ProjectRoot $ProjectRoot -Name 'workshop-authority-store.ps1')
                    }
                    catch { $authorityStorePath = $null }
                }
            }
            if ($pinnedStore -and [string]::IsNullOrWhiteSpace($authorityStorePath)) {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-human-turn-helper-missing' -Selected $selected -AgendaStatus $agendaStatus
            }
            if (-not $pinnedStore -and -not (Test-Path -LiteralPath $authorityStorePath -PathType Leaf)) {
                $moduleAuthorityPath = Join-Path (Split-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) -Parent) 'extensions/specrew-speckit/scripts/workshop-authority-store.ps1'
                if (Test-Path -LiteralPath $moduleAuthorityPath -PathType Leaf) { $authorityStorePath = $moduleAuthorityPath }
            }
            if (-not (Get-Command Test-SpecrewWorkshopAuthorityReceipt -ErrorAction SilentlyContinue) -and (Test-Path -LiteralPath $authorityStorePath -PathType Leaf)) {
                try { . $authorityStorePath } catch { $null = $_ }
            }
            if (-not (Get-Command Test-SpecrewWorkshopAuthorityReceipt -ErrorAction SilentlyContinue)) {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-human-turn-helper-missing' -Selected $selected -AgendaStatus $agendaStatus
            }
        }

        $agenda = $null
        $skipped = $null
        $agendaConfirmation = $null
        $agendaConfirmationScope = $null
        if ($agendaContract -eq 'complete-coverage-v1') {
            foreach ($mapName in @('agenda', 'skipped')) {
                $mapProperty = $applicability.PSObject.Properties[$mapName]
                if (-not $mapProperty -or $null -eq $mapProperty.Value -or $mapProperty.Value -is [System.Array] -or
                    $mapProperty.Value -is [string] -or $mapProperty.Value -is [ValueType]) {
                    return New-WorkshopStateResult -Status 'invalid' -Reason ("workshop-{0}-map-invalid" -f $mapName) -Selected $selected -AgendaStatus $agendaStatus
                }
                if ($mapName -eq 'agenda') { $agenda = $mapProperty.Value } else { $skipped = $mapProperty.Value }
            }
            $agendaConfirmationProperty = $applicability.PSObject.Properties['agenda_confirmation']
            $agendaConfirmationScopeProperty = $applicability.PSObject.Properties['agenda_confirmation_scope']
            if (-not $agendaConfirmationProperty -or $agendaConfirmationProperty.Value -isnot [string] -or
                -not $agendaConfirmationScopeProperty -or $agendaConfirmationScopeProperty.Value -isnot [string]) {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-agenda-confirmation-invalid' -Selected $selected -AgendaStatus $agendaStatus
            }
            $agendaConfirmation = [string]$agendaConfirmationProperty.Value
            $agendaConfirmationScope = [string]$agendaConfirmationScopeProperty.Value
        }

        if ($agendaStatus -eq 'pending-confirmation') {
            if ($scope -ne 'feature') {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-pre-agenda-iteration-invalid' -Selected $selected -AgendaStatus $agendaStatus
            }
            if (Get-Command Resolve-SpecrewWorkshopStateTransition -ErrorAction SilentlyContinue) {
                $readTransition = Resolve-SpecrewWorkshopStateTransition -Controller $applicability -Operation 'read'
                if (-not $readTransition.allowed) {
                    return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-pre-agenda-transition-invalid' -Selected $selected -AgendaStatus $agendaStatus
                }
            }
            elseif ($humanTurnContract -eq 'typed-turns-v1') {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-state-transition-helper-missing' -Selected $selected -AgendaStatus $agendaStatus
            }
            if ($selected.Count -ne 0) {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-pre-agenda-selected-invalid' -Selected $selected -AgendaStatus $agendaStatus
            }
            # product-domain is a pre-agenda phase whose durable authority remains its two records plus the
            # typed-turn receipt. Some hosts also project that completed phase into the workshop map before
            # rendering the technical agenda. Treat that one redundant key as harmless; it is never consumed as
            # technical-lens authority and the agenda writer removes it when it writes the confirmed state.
            $preAgendaRecordKeys = @($records.PSObject.Properties | ForEach-Object { [string]$_.Name })
            $unexpectedPreAgendaRecords = @($preAgendaRecordKeys | Where-Object { $_ -cne 'product-domain' })
            if ($unexpectedPreAgendaRecords.Count -ne 0) {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-pre-agenda-records-invalid' -AgendaStatus $agendaStatus
            }
            if ($agendaContract -eq 'complete-coverage-v1') {
                if (@($agenda.PSObject.Properties).Count -ne 0 -or @($skipped.PSObject.Properties).Count -ne 0) {
                    return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-pre-agenda-coverage-invalid' -AgendaStatus $agendaStatus
                }
                if ($agendaConfirmation -cne 'pending' -or $agendaConfirmationScope -cne 'lens-selection') {
                    return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-pre-agenda-confirmation-invalid' -AgendaStatus $agendaStatus
                }
                if ($humanTurnContract -eq 'typed-turns-v1') {
                    $pendingReceiptProperty = $applicability.PSObject.Properties['agenda_turn_receipt']
                    if (-not $pendingReceiptProperty -or [string]$pendingReceiptProperty.Value -cne 'pending') {
                        return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-pre-agenda-turn-receipt-invalid' -AgendaStatus $agendaStatus
                    }
                }
            }

            $specPath = Join-Path $featureRoot 'spec.md'
            if (-not (Test-Path -LiteralPath $specPath -PathType Leaf)) {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-pre-agenda-spec-missing' -AgendaStatus $agendaStatus
            }
            $specItem = Get-Item -LiteralPath $specPath -ErrorAction Stop
            if ($specItem.Length -le 0 -or $specItem.Length -gt 1048576) {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-pre-agenda-spec-size-invalid' -AgendaStatus $agendaStatus
            }

            # Feature 207 E127: the human typed the phrase that skips the workshop, and the product-domain answer is recorded.
            if ($humanTurnContract -eq 'typed-turns-v1' -and (Get-Command Test-SpecrewWorkshopSkipStands -ErrorAction SilentlyContinue) -and
                (Test-SpecrewWorkshopSkipStands -ProjectRoot $ProjectRoot -FeatureRef $FeatureRef)) {
                return New-WorkshopStateResult -Status 'complete' -Reason 'workshop-skipped-by-human' -AgendaStatus $agendaStatus
            }

            return New-WorkshopStateResult -Status 'active' -Reason 'workshop-pre-agenda-active' `
                -Remaining @('product-domain') -CurrentLens 'product-domain' -AgendaStatus $agendaStatus
        }

        if ($selected.Count -eq 0) {
            return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-selected-empty' -AgendaStatus $agendaStatus
        }
        $seenSelected = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($lens in $selected) {
            if ($lens -cnotmatch '^[a-z][a-z0-9-]{1,63}$' -or -not $seenSelected.Add($lens)) {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-selected-lens-invalid' -Selected $selected -AgendaStatus $agendaStatus
            }
        }

        if ($agendaContract -eq 'complete-coverage-v1') {
            if ($agendaConfirmation -cne 'human-confirmed' -or $agendaConfirmationScope -cne 'lens-selection') {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-agenda-confirmation-invalid' -Selected $selected -AgendaStatus $agendaStatus
            }
            if ($humanTurnContract -eq 'typed-turns-v1') {
                $agendaReceiptProperty = $applicability.PSObject.Properties['agenda_turn_receipt']
                if (-not $agendaReceiptProperty -or $agendaReceiptProperty.Value -isnot [string] -or
                    -not (Test-SpecrewWorkshopAuthorityReceipt -ProjectRoot $ProjectRoot -FeatureRef $FeatureRef -Phase 'agenda' -ReceiptId ([string]$agendaReceiptProperty.Value) -Confirmation 'human-confirmed' -ConfirmationScope 'lens-selection')) {
                    return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-agenda-turn-receipt-invalid' -Selected $selected -AgendaStatus $agendaStatus
                }
            }

            $catalogPath = Join-Path $ProjectRoot '.specify/extensions/specrew-speckit/knowledge/design-lenses/index.yml'
            if (-not (Test-Path -LiteralPath $catalogPath -PathType Leaf)) {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-lens-catalog-missing' -Selected $selected -AgendaStatus $agendaStatus
            }
            $technicalCatalog = @(
                Get-Content -LiteralPath $catalogPath -Encoding UTF8 -ErrorAction Stop |
                    ForEach-Object {
                        if ($_ -cmatch '^\s*-\s+id:\s*([a-z][a-z0-9-]{1,63})\s*$') { $Matches[1] }
                    } |
                    Where-Object { $_ -and $_ -cne 'product-domain' }
            )
            if ($technicalCatalog.Count -eq 0) {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-lens-catalog-empty' -Selected $selected -AgendaStatus $agendaStatus
            }

            $agendaNames = @($agenda.PSObject.Properties | ForEach-Object { [string]$_.Name })
            $skippedNames = @($skipped.PSObject.Properties | ForEach-Object { [string]$_.Name })
            if ($agendaNames.Count -ne $selected.Count -or @(Compare-Object -ReferenceObject $selected -DifferenceObject $agendaNames -SyncWindow 0).Count -gt 0) {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-agenda-selected-mismatch' -Selected $selected -AgendaStatus $agendaStatus
            }
            foreach ($lens in $selected) {
                $agendaEntry = $agenda.PSObject.Properties[$lens].Value
                if ($agendaEntry -is [System.Array] -or $agendaEntry -is [string] -or $agendaEntry -is [ValueType] -or
                    -not $agendaEntry.PSObject.Properties['depth'] -or [string]$agendaEntry.depth -cnotin @('full', 'medium', 'light') -or
                    -not $agendaEntry.PSObject.Properties['decision'] -or [string]::IsNullOrWhiteSpace([string]$agendaEntry.decision)) {
                    return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-agenda-selected-entry-invalid' -Selected $selected -AgendaStatus $agendaStatus
                }
            }
            foreach ($lens in $skippedNames) {
                $skippedValue = $skipped.PSObject.Properties[$lens].Value
                if ($lens -cin $selected -or $skippedValue -isnot [string] -or [string]::IsNullOrWhiteSpace([string]$skippedValue)) {
                    return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-agenda-skipped-entry-invalid' -Selected $selected -AgendaStatus $agendaStatus
                }
            }
            $coverageNames = @($agendaNames + $skippedNames)
            if ($coverageNames.Count -ne $technicalCatalog.Count -or
                @(Compare-Object -ReferenceObject $technicalCatalog -DifferenceObject $coverageNames).Count -gt 0) {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-agenda-coverage-incomplete' -Selected $selected -AgendaStatus $agendaStatus
            }
            if ($humanTurnContract -eq 'typed-turns-v1') {
                $agendaDigestProperty = $applicability.PSObject.Properties['agenda_digest']
                if (-not $agendaDigestProperty -or $agendaDigestProperty.Value -isnot [string] -or
                    [string]$agendaDigestProperty.Value -cnotmatch '^[a-f0-9]{64}$') {
                    return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-agenda-digest-missing' -Selected $selected -AgendaStatus $agendaStatus
                }
                if (-not (Get-Command ConvertTo-SpecrewWorkshopAgendaBinding -ErrorAction SilentlyContinue) -or
                    -not (Get-Command Get-SpecrewWorkshopAgendaDigest -ErrorAction SilentlyContinue)) {
                    return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-agenda-digest-helper-missing' -Selected $selected -AgendaStatus $agendaStatus
                }
                $agendaMap = [ordered]@{}
                foreach ($property in $agenda.PSObject.Properties) { $agendaMap[[string]$property.Name] = $property.Value }
                $skippedMap = [ordered]@{}
                foreach ($property in $skipped.PSObject.Properties) { $skippedMap[[string]$property.Name] = [string]$property.Value }
                $binding = ConvertTo-SpecrewWorkshopAgendaBinding -Agenda $agendaMap -Skipped $skippedMap
                $computedDigest = Get-SpecrewWorkshopAgendaDigest -Binding $binding
                if ($computedDigest -cne [string]$agendaDigestProperty.Value) {
                    return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-agenda-digest-mismatch' -Selected $selected -AgendaStatus $agendaStatus
                }
                $agendaReceiptId = [string]$applicability.PSObject.Properties['agenda_turn_receipt'].Value
                if (-not (Test-SpecrewWorkshopAuthorityReceipt -ProjectRoot $ProjectRoot -FeatureRef $FeatureRef -Phase 'agenda' `
                        -ReceiptId $agendaReceiptId -Confirmation 'human-confirmed' -ConfirmationScope 'lens-selection' -AgendaDigest $computedDigest)) {
                    return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-agenda-turn-receipt-invalid' -Selected $selected -AgendaStatus $agendaStatus
                }
            }
        }

        # Reader tolerance for the intake key, and it HEALS rather than merely permits. `selected` is the
        # TECHNICAL agenda; the intake lens was never a member of it. A controller that still carries - or has
        # been handed back - a `product-domain` entry is therefore not a corrupt controller, but this check read
        # it as one and invalidated the whole feature, which is exactly how the router-skill project lost every
        # lens at once (B4F-035). Tolerating the one intake key means those already-corrupted beta3 controllers
        # read valid again on update, with no repair run to perform.
        #
        # The tolerance is exactly one key wide. A TECHNICAL lens outside `selected` is still the corruption this
        # check exists to catch and still invalidates - that is the scope, and the test asserts it directly.
        foreach ($recordProperty in $records.PSObject.Properties) {
            $recordName = [string]$recordProperty.Name
            if (Test-SpecrewWorkshopIntakeLensName -Lens $recordName) { continue }
            if ($recordName -cnotin $selected) {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-record-not-selected' -Selected $selected -AgendaStatus $agendaStatus
            }
        }

        $completed = New-Object System.Collections.Generic.List[string]
        $remaining = New-Object System.Collections.Generic.List[string]
        $foundIncomplete = $false
        $confirmationScopes = @{
            'human-confirmed' = 'lens-question'
            'human-delegated' = 'explicit-delegation'
            'human-skipped'   = 'explicit-skip'
        }

        foreach ($lens in $selected) {
            $entryProperty = $records.PSObject.Properties[$lens]
            $entry = if ($entryProperty) { $entryProperty.Value } else { $null }
            $movedOn = $false
            if ($null -ne $entry) {
                if ($entry -is [System.Array] -or $entry -is [string] -or $entry -is [ValueType]) {
                    return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-lens-record-invalid' -Selected $selected -Completed $completed.ToArray()
                }
                $movedProperty = $entry.PSObject.Properties['moved_on']
                if ($movedProperty) {
                    if ($movedProperty.Value -isnot [bool]) {
                        return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-moved-on-invalid' -Selected $selected -Completed $completed.ToArray()
                    }
                    $movedOn = [bool]$movedProperty.Value
                }
            }

            if (-not $movedOn) {
                $foundIncomplete = $true
                $remaining.Add($lens) | Out-Null
                continue
            }
            if ($foundIncomplete) {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-completion-out-of-order' -Selected $selected -Completed $completed.ToArray() -Remaining $remaining.ToArray()
            }

            $agendaProperty = $entry.PSObject.Properties['agenda']
            if (-not $agendaProperty -or $agendaProperty.Value -isnot [System.Array] -or @($agendaProperty.Value).Count -eq 0 -or
                @($agendaProperty.Value | Where-Object { $_ -isnot [string] -or [string]::IsNullOrWhiteSpace([string]$_) }).Count -gt 0) {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-completed-agenda-invalid' -Selected $selected -Completed $completed.ToArray()
            }
            foreach ($requiredString in @('decision', 'depth', 'confirmation', 'confirmation_scope')) {
                $property = $entry.PSObject.Properties[$requiredString]
                if (-not $property -or $property.Value -isnot [string] -or [string]::IsNullOrWhiteSpace([string]$property.Value)) {
                    return New-WorkshopStateResult -Status 'invalid' -Reason ("workshop-completed-{0}-invalid" -f ($requiredString -replace '_', '-')) -Selected $selected -Completed $completed.ToArray()
                }
            }
            $confirmation = [string]$entry.confirmation
            if (-not $confirmationScopes.ContainsKey($confirmation) -or [string]$entry.confirmation_scope -cne [string]$confirmationScopes[$confirmation]) {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-completed-confirmation-invalid' -Selected $selected -Completed $completed.ToArray()
            }

            $recordPath = Join-Path $workshopRoot ($lens + '.md')
            if (-not (Test-Path -LiteralPath $recordPath -PathType Leaf)) {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-completed-record-missing' -Selected $selected -Completed $completed.ToArray()
            }
            $recordItem = Get-Item -LiteralPath $recordPath -ErrorAction Stop
            if ($recordItem.Length -le 0 -or $recordItem.Length -gt 262144) {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-completed-record-size-invalid' -Selected $selected -Completed $completed.ToArray()
            }
            $recordText = Get-Content -LiteralPath $recordPath -Raw -Encoding UTF8 -ErrorAction Stop
            if ([string]::IsNullOrWhiteSpace($recordText)) {
                return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-completed-record-empty' -Selected $selected -Completed $completed.ToArray()
            }
            if ($humanTurnContract -eq 'typed-turns-v1') {
                $receiptProperty = $entry.PSObject.Properties['human_turn_receipt']
                if (-not $receiptProperty -or $receiptProperty.Value -isnot [string] -or
                    -not (Test-SpecrewWorkshopAuthorityReceipt -ProjectRoot $ProjectRoot -FeatureRef $FeatureRef -Phase 'lens' -Lens $lens -ReceiptId ([string]$receiptProperty.Value) -Confirmation $confirmation -ConfirmationScope ([string]$entry.confirmation_scope))) {
                    return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-completed-human-turn-receipt-invalid' -Selected $selected -Completed $completed.ToArray()
                }
            }
            if ($lens -eq 'code-implementation') {
                # The manifest is the machine-consumed half of this lens. Marking the lens complete
                # before it exists made the controller invalid only at the specify boundary, after two
                # more workshop questions had already been asked. Keep the invariant local to the lens.
                $implementationRulesPath = Join-Path $featureRoot 'implementation-rules.yml'
                if (-not (Test-Path -LiteralPath $implementationRulesPath -PathType Leaf)) {
                    return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-code-implementation-manifest-missing' -Selected $selected -Completed $completed.ToArray() -Remaining $remaining.ToArray()
                }
                $implementationRulesItem = Get-Item -LiteralPath $implementationRulesPath -ErrorAction Stop
                if ($implementationRulesItem.Length -le 0 -or $implementationRulesItem.Length -gt 262144) {
                    return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-code-implementation-manifest-invalid' -Selected $selected -Completed $completed.ToArray() -Remaining $remaining.ToArray()
                }
            }
            $completed.Add($lens) | Out-Null
        }

        $bindingValidation = Test-SpecrewWorkshopDecisionBindings -Applicability $applicability
        if (-not $bindingValidation.valid) {
            return New-WorkshopStateResult -Status 'invalid' -Reason ([string]$bindingValidation.reason) -Selected $selected -Completed $completed.ToArray() -Remaining $remaining.ToArray() -BindingConflict $bindingValidation.conflict
        }

        if ($remaining.Count -eq 0) {
            return New-WorkshopStateResult -Status 'complete' -Reason 'workshop-complete' -Selected $selected -Completed $completed.ToArray() -AgendaStatus $agendaStatus
        }
        return New-WorkshopStateResult -Status 'active' -Reason 'workshop-active' -Selected $selected -Completed $completed.ToArray() -Remaining $remaining.ToArray() -CurrentLens $remaining[0] -AgendaStatus $agendaStatus
    }
    catch {
        return New-WorkshopStateResult -Status 'invalid' -Reason 'workshop-state-unreadable'
    }
}

function Get-SpecrewHookGitSnapshot {
    # Feature 203 T025 (DRIFT-073): the git snapshot the hook dispatcher took once for this hook run, found through
    # SPECREW_HOOK_GIT_SNAPSHOT, when it describes $ProjectRoot; $null otherwise, and the caller asks git itself exactly as
    # before. A snapshot about another root, an unreadable file or an unknown schema is never used. The same reader lives
    # in scripts/internal/bootstrap/ProjectMetadataAccessor.ps1 for the bootstrap side; a test keeps the two identical.
    # Feature 207 E91 (the reviewer session's ruling, 13 Dec): the snapshot is used only when its bytes hash to the SHA-256
    # the dispatcher put in this process's environment (SPECREW_HOOK_GIT_SNAPSHOT_SHA256). A missing hash (an older
    # dispatcher), a mismatch or an unreadable file: git is asked directly, and the first such fallback in this process is
    # said once on standard error, where the dispatcher records it in .specrew/runtime/hook-handoff-fallbacks.jsonl.
    [OutputType([pscustomobject])]
    param([AllowNull()][AllowEmptyString()][string]$ProjectRoot)
    $path = [string]$env:SPECREW_HOOK_GIT_SNAPSHOT
    if ([string]::IsNullOrWhiteSpace($path) -or [string]::IsNullOrWhiteSpace($ProjectRoot)) { return $null }
    $unverified = {
        param([string]$Reason)
        $key = 'SpecrewHookHandoffUnverified.git-snapshot'
        if ($null -ne [System.AppDomain]::CurrentDomain.GetData($key)) { return }
        [System.AppDomain]::CurrentDomain.SetData($key, $Reason)
        [Console]::Error.WriteLine(('WARN HOOK_HANDOFF_UNVERIFIED kind=git-snapshot reason={0}: the git snapshot handed over for this hook run was not used; git was asked directly.' -f $Reason))
    }
    $loaded = $null
    try {
        $cached = Get-Variable -Name 'SpecrewHookGitSnapshotCache' -Scope Script -ValueOnly -ErrorAction SilentlyContinue
        $loaded = if ($null -ne $cached -and [string]$cached.path -ceq $path) { $cached } else { $null }
        if ($null -eq $loaded) {
            $want = ([string]$env:SPECREW_HOOK_GIT_SNAPSHOT_SHA256).Trim().ToLowerInvariant()
            $failure = $null
            $snapshot = $null
            if ($want -cnotmatch '^[0-9a-f]{64}$') { $failure = 'hash-missing' }
            elseif (-not [System.IO.File]::Exists($path)) { $failure = 'unreadable' }
            else {
                $bytes = [System.IO.File]::ReadAllBytes($path)
                if (([Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData($bytes))).ToLowerInvariant() -cne $want) { $failure = 'hash-mismatch' }
                else { $snapshot = [System.Text.UTF8Encoding]::new($false).GetString($bytes) | ConvertFrom-Json -ErrorAction Stop }
            }
            $loaded = [pscustomobject]@{ path = $path; snapshot = $snapshot; failure = $failure }
            Set-Variable -Name 'SpecrewHookGitSnapshotCache' -Scope Script -Value $loaded
        }
        if ($null -ne $loaded.failure) { & $unverified ([string]$loaded.failure); return $null }
        $snapshot = $loaded.snapshot
        $wanted = [System.IO.Path]::GetFullPath($ProjectRoot).TrimEnd([char]'\', [char]'/')
        if ([string]$snapshot.schema -cne '2' -or [string]$snapshot.project_root -cne $wanted) { return $null }
        return $snapshot
    }
    catch {
        # A snapshot that could not be read is not used; a failure after it was verified is the caller's, as before.
        if ($null -eq $loaded) { & $unverified 'unreadable' }
        return $null
    }
}

function Test-SpecrewIsGitRepoRoot {
    # F-174 iter-10 (Prop-145 round-6, HIGH): is $ProjectRoot the TOP-LEVEL of its own git repo (or a worktree
    # root)? `git rev-parse --show-prefix` answers in O(repo-depth), NOT O(tree): empty output + exit 0 ==
    # $ProjectRoot IS the top-level (a linked worktree root also returns empty -> passes); a NON-empty prefix ==
    # $ProjectRoot sits BELOW some repo's root (nested); a non-zero exit == not a git repo at all. Why this and
    # not `--show-toplevel` + a path-compare: the toplevel path comes back in git's casing/slash form and a temp
    # root under an 8.3-short HOME ($env:TEMP = C:\Users\NAME~1.DOM) never string-equals git's C:\Users\name.DOMAIN
    # -> a false "nested" on the developer's own machine. --show-prefix sidesteps all path normalization. The
    # gate exists so Get-SpecrewSessionDelta never runs `git status` against a PARENT repo it merely lives inside
    # (e.g. a non-repo project root under a HOME that is itself a worktree) - that scan walks the WHOLE parent
    # tree and can hang the hook. Fail-safe: any error -> $false (treat as "not a clean repo root", skip the scan).
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string] $ProjectRoot)
    try {
        # Feature 203 T025: the hook run's one git snapshot answers this when it describes this project.
        $hookSnapshot = Get-SpecrewHookGitSnapshot -ProjectRoot $ProjectRoot
        if ($null -ne $hookSnapshot -and [bool]$hookSnapshot.rev_parse_ok) { return [string]::IsNullOrEmpty(([string]$hookSnapshot.prefix).Trim()) }
        $prefix = (& git -C $ProjectRoot rev-parse --show-prefix 2>$null)
        return (($LASTEXITCODE -eq 0) -and [string]::IsNullOrEmpty(([string]$prefix).Trim()))
    }
    catch { return $false }
}

function Get-SpecrewGitScanScope {
    # iter-007 (real-host dogfood): resolve HOW to scope a git scan to $ProjectRoot's OWN subtree, tolerant of
    # $ProjectRoot being a SUBDIR of a larger repo (a Specrew project NESTED in a monorepo - the case that
    # hollowed EnglishIntake's handover). Returns:
    #   InWorkTree : is $ProjectRoot inside ANY git work tree (the repo root OR a subdir)? Replaces the
    #                is-repo-ROOT gate: a nested project is now scanned (scoped), not skipped.
    #   Prefix     : the repo-root-relative prefix of $ProjectRoot ('' when it IS the repo root; e.g.
    #                'Tools/EnglishIntake/' when nested). Callers strip this to map git's repo-root-relative
    #                paths back to project-relative.
    # Pairs with the `-- .` pathspec the callers add: that confines the scan to the cwd (-C $ProjectRoot)
    # subtree so a nested project NEVER scans the unbounded parent tree (the original hook-hang hazard the
    # is-repo-root gate guarded against). Fail-safe: any error / not-in-a-work-tree -> InWorkTree=$false so the
    # caller degrades to the empty/no-scan shape, exactly as before. This helper is the seam the deferred
    # navigator subtree-scoping will reuse (see iterations/007/subtree-scoping-seed.md).
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string] $ProjectRoot)
    try {
        # Feature 203 T025: the hook run's one git snapshot answers this when it describes this project.
        $hookSnapshot = Get-SpecrewHookGitSnapshot -ProjectRoot $ProjectRoot
        # The prefix is taken as git gave it, never trimmed (feature 207 round 5 sweep, D): a project under ' lead café'
        # has the prefix ' lead café/', and a trimmed one matched no path, so every file was listed under the folder name.
        if ($null -ne $hookSnapshot -and [bool]$hookSnapshot.rev_parse_ok) {
            return [pscustomobject]@{ InWorkTree = $true; Prefix = [string]$hookSnapshot.prefix }
        }
        $inside = (& git -C $ProjectRoot rev-parse --is-inside-work-tree 2>$null)
        if ($LASTEXITCODE -ne 0 -or ([string]$inside).Trim() -ne 'true') {
            return [pscustomobject]@{ InWorkTree = $false; Prefix = '' }
        }
        # Read through the shared single-value reader (its own process, UTF-8, only the final newline removed), found
        # where the session delta finds the status reader; through the native pipe the console's code page decoded it.
        # Without the reader - a project deployed before it shipped - the native read stays, untrimmed.
        if (-not (Get-Command -Name 'Invoke-SpecrewGitValue' -ErrorAction SilentlyContinue)) {
            $valueReader = @((Join-Path $PSScriptRoot '../../../extensions/specrew-speckit/scripts/git-status-entries.ps1'), (Join-Path $ProjectRoot '.specify/extensions/specrew-speckit/scripts/git-status-entries.ps1')) |
                Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
            if (-not [string]::IsNullOrWhiteSpace([string]$valueReader)) { try { . $valueReader } catch { $null = $_ } }
        }
        if (Get-Command -Name 'Invoke-SpecrewGitValue' -ErrorAction SilentlyContinue) {
            $prefixRead = Invoke-SpecrewGitValue -ProjectRoot $ProjectRoot -Arguments @('rev-parse', '--show-prefix')
            if (-not $prefixRead.Ok) { return [pscustomobject]@{ InWorkTree = $false; Prefix = '' } }
            return [pscustomobject]@{ InWorkTree = $true; Prefix = [string]$prefixRead.Value }
        }
        $prefix = [string](& git -C $ProjectRoot rev-parse --show-prefix 2>$null)
        return [pscustomobject]@{ InWorkTree = $true; Prefix = $prefix }
    }
    catch { return [pscustomobject]@{ InWorkTree = $false; Prefix = '' } }
}

function Get-SpecrewEmptySessionDelta {
    # The empty/zero delta shape Get-SpecrewSessionDelta returns when there is no git scan to run (not a repo
    # root). Single source of truth so the gate and the happy path can never drift in shape.
    [OutputType([pscustomobject])]
    param()
    [pscustomobject]@{
        branch                = ''
        head_short            = ''
        head_subject          = ''
        uncommitted_count     = 0
        uncommitted_files     = @()
        uncommitted_truncated = $false
        has_uncommitted       = $false
        user_file_count       = 0
        user_files            = @()
        managed_file_count    = 0
        new_commits           = @()
        new_commit_count      = 0
        status_warning        = ''
    }
}

function Get-SpecrewSessionDelta {
    # F-174 iter-9: the git/filesystem delta the Stop hook captures as the rolling handover's MECHANICAL
    # body - host-universal, needs NO transcript and NO agent cooperation (the iter-8 dogfood proved the
    # agent-/gate-dependent author is hollow in practice; the git delta is always available). Fail-safe: any
    # git error yields the empty/zero shape so the handover degrades, never throws. $SinceCommit (the prior
    # handover's from_commit) bounds "new commits this session"; $null/unresolvable -> no new-commit list.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string] $ProjectRoot,
        [Parameter()][AllowNull()][string] $SinceCommit,
        [Parameter()][int] $MaxFiles = 12,
        [Parameter()][int] $MaxCommits = 8
    )
    # Prop-145 round-6 (HIGH): gate the scan on "$ProjectRoot is its own repo root". When it is NOT (a non-repo
    # project root that merely sits under a parent git repo / worktree), `git status --untracked-files=all`
    # would scan the entire PARENT tree - unbounded, hangs the hook, and reports the parent's files as this
    # project's delta. Returning the empty shape here is the same fail-safe degrade as any git error.
    # iter-007 fix: scope the scan to $ProjectRoot's OWN subtree, tolerant of a project NESTED in a larger repo
    # (governance-root != git-root). InWorkTree=$false (not inside any git work tree) keeps the original
    # fail-safe: degrade to the empty shape, never scan a parent repo unbounded. Prefix maps the scoped scan's
    # repo-root-relative paths back to project-relative. (Dogfood: EnglishIntake under iTeach-Avatar hollowed.)
    $scanScope = Get-SpecrewGitScanScope -ProjectRoot $ProjectRoot
    if (-not $scanScope.InWorkTree) { return Get-SpecrewEmptySessionDelta }

    $branch = ''; $headShort = ''; $headSubject = ''
    # Feature 203 T025: the hook run's one git snapshot carries the branch, the short HEAD and the subject, and (schema 2)
    # the shared reader's status entries, read below.
    $hookSnapshot = Get-SpecrewHookGitSnapshot -ProjectRoot $ProjectRoot
    if ($null -ne $hookSnapshot -and [bool]$hookSnapshot.rev_parse_ok -and [bool]$hookSnapshot.head_ok) {
        $branch = ([string]$hookSnapshot.branch).Trim(); $headShort = ([string]$hookSnapshot.head_short).Trim(); $headSubject = ([string]$hookSnapshot.subject).Trim()
    }
    else {
        try { $branch = ([string](& git -C $ProjectRoot rev-parse --abbrev-ref HEAD 2>$null)).Trim() } catch { $null = $_ }
        try { $headShort = ([string](& git -C $ProjectRoot rev-parse --short HEAD 2>$null)).Trim() } catch { $null = $_ }
        try { $headSubject = ([string](& git -C $ProjectRoot log -1 --format=%s 2>$null)).Trim() } catch { $null = $_ }
    }

    $uncommittedFiles = @()
    $statusWarning = ''
    try {
        # Every untracked file is listed on its own, so the user's real work (specs/<feature>/spec.md,
        # workshop/<lens>.md) surfaces instead of a bare "specs/". `-- .` confines the scan to $ProjectRoot's subtree so
        # a nested project never walks the parent repo; paths come back REPO-ROOT-relative, so the subtree prefix is
        # stripped back to project-relative (Prefix='' at the repo root -> the strip is a no-op).
        # Feature 207 round 2 sweep (reader 4): the paths are the ONE git status reader's - from the hook snapshot's
        # entries, or read here through the reader - so a path with a space or a non-ASCII character and a rename's new
        # path are listed as themselves; the plain porcelain lines quoted, escaped and wrote "old -> new". When nothing
        # can be read, orientation carries one warning saying so (the dispatcher's, when its snapshot has one).
        $statusPaths = $null
        if ($null -ne $hookSnapshot -and [bool]$hookSnapshot.status_ok) {
            $statusPaths = @(@($hookSnapshot.status_entries) | ForEach-Object { [string]$_.path })
        }
        else {
            if ($null -ne $hookSnapshot -and $hookSnapshot.PSObject.Properties['status_warning']) { $statusWarning = [string]$hookSnapshot.status_warning }
            if (-not (Get-Command -Name 'Get-SpecrewGitStatusEntries' -ErrorAction SilentlyContinue)) {
                $statusReader = @((Join-Path $PSScriptRoot '../../../extensions/specrew-speckit/scripts/git-status-entries.ps1'), (Join-Path $ProjectRoot '.specify/extensions/specrew-speckit/scripts/git-status-entries.ps1')) |
                    Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
                if (-not [string]::IsNullOrWhiteSpace([string]$statusReader)) { try { . $statusReader } catch { $null = $_ } }
            }
            if (Get-Command -Name 'Get-SpecrewGitStatusEntries' -ErrorAction SilentlyContinue) {
                $read = Get-SpecrewGitStatusEntries -ProjectRoot $ProjectRoot -Pathspec @('.')
                if ($read.Ok) { $statusPaths = @(@($read.Entries) | ForEach-Object { [string]$_.Path }) }
            }
            elseif ([string]::IsNullOrWhiteSpace($statusWarning)) {
                $statusWarning = "Uncommitted files could not be listed this turn: Specrew's git status reader (git-status-entries.ps1) is missing from its extension scripts. Running 'specrew update' restores it."
            }
        }
        $uncommittedFiles = @(@($statusPaths) | ForEach-Object {
                $p = [string]$_
                if ($scanScope.Prefix -and $p.StartsWith([string]$scanScope.Prefix, [System.StringComparison]::Ordinal)) { $p = $p.Substring(([string]$scanScope.Prefix).Length) }
                $p
            } | Where-Object { $_ })
    }
    catch { $uncommittedFiles = @() }

    # F-174 dogfood fix: the Specrew/Squad/Spec-Kit managed scaffolding (.agents/.claude/.copilot/.cursor/
    # .github/.specify/.squad/.specrew + the init config files) sorts first in `git status` and was filling
    # the MaxFiles cap, capping OUT the user's REAL work (specs/, src/) - so the rolling handover surfaced
    # the same ~53 scaffolding paths every refresh and never the actual workshop/spec files. Partition
    # managed vs user and surface USER files FIRST so the real work is never drowned or capped.
    $managedRegex = '^\.(agents|claude|copilot|cursor|github|specify|squad|specrew)[/\\]|^\.(gitattributes|gitignore|markdownlint\.json)$'
    $userFiles = @($uncommittedFiles | Where-Object { ($_ -replace '\\', '/') -notmatch $managedRegex })
    $managedFiles = @($uncommittedFiles | Where-Object { ($_ -replace '\\', '/') -match $managedRegex })
    $prioritized = @(@($userFiles) + @($managedFiles))

    $newCommits = @()
    if (-not [string]::IsNullOrWhiteSpace($SinceCommit)) {
        try {
            # `-- .` scopes "new commits this session" to commits touching $ProjectRoot's subtree (a nested
            # project's own commits, not the whole monorepo's).
            $log = @(& git -C $ProjectRoot log --oneline ("{0}..HEAD" -f $SinceCommit) -- . 2>$null) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
            if ($LASTEXITCODE -eq 0) { $newCommits = @($log) }
        }
        catch { $newCommits = @() }
    }

    [pscustomobject]@{
        branch                = $branch
        head_short            = $headShort
        head_subject          = $headSubject
        uncommitted_count     = $uncommittedFiles.Count
        uncommitted_files     = @($prioritized | Select-Object -First $MaxFiles)
        uncommitted_truncated = ($uncommittedFiles.Count -gt $MaxFiles)
        has_uncommitted       = ($uncommittedFiles.Count -gt 0)
        user_file_count       = $userFiles.Count
        user_files            = @($userFiles | Select-Object -First $MaxFiles)
        managed_file_count    = $managedFiles.Count
        new_commits           = @($newCommits | Select-Object -First $MaxCommits)
        new_commit_count      = $newCommits.Count
        status_warning        = $statusWarning
    }
}

function Get-SpecrewResumeReconciliation {
    # F-174 iter-10 (T001): the SHARED, CHEAP resume reconciliation. On RESUME, re-compute the CURRENT git
    # delta (one `git status` via Get-SpecrewSessionDelta) bounded by the handover's from_commit, so the
    # resuming agent is handed the ACTUAL tree state - NOT a stale last-stop snapshot - and is DIRECTED to
    # read what changed since and continue from the real state (the snapshot may predate the latest work; a
    # hard kill / no-PostToolUse host / antigravity all leave the handover behind the disk). Called by BOTH
    # the SessionStart hook (Invoke-SpecrewSessionBootstrap) AND `specrew start` (T008) so recovery is
    # host-universal. Lean by contract: ONE delta computation; the agent does the reading (the resume budget
    # is already spent on the launch contract). Fail-safe: any error yields $null and the resume degrades to
    # the snapshot, never throws.
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string] $ProjectRoot,
        [Parameter()][AllowNull()][pscustomobject] $Handover
    )
    $sinceCommit = if ($null -ne $Handover) { [string]$Handover.from_commit } else { $null }
    $delta = $null
    try { $delta = Get-SpecrewSessionDelta -ProjectRoot $ProjectRoot -SinceCommit $sinceCommit } catch { $delta = $null }
    if ($null -eq $delta) { return $null }

    $lastStop = if ($null -ne $Handover) { [string]$Handover.recorded_at } else { '' }
    $lastBoundary = if ($null -ne $Handover) { [string]$Handover.active_boundary } else { '' }
    $changedNow = @($delta.user_files)
    $newCommits = @($delta.new_commits)

    $lines = New-Object System.Collections.Generic.List[string]
    if (-not [string]::IsNullOrWhiteSpace($lastStop)) {
        $bn = if (-not [string]::IsNullOrWhiteSpace($lastBoundary)) { " (boundary $lastBoundary)" } else { '' }
        $lines.Add(("Last captured stop: {0}{1}." -f $lastStop, $bn)) | Out-Null
    }
    if ($changedNow.Count -gt 0) {
        $more = if (([int]$delta.user_file_count) -gt $changedNow.Count) { ', +more' } else { '' }
        $lines.Add(("Files changed since (re-computed NOW - may post-date the last stop): {0}{1}." -f ($changedNow -join ', '), $more)) | Out-Null
        $lines.Add('READ those files to recover the true current state (the handover snapshot may predate your latest work), THEN continue.') | Out-Null
    }
    elseif (([int]$delta.managed_file_count) -gt 0) {
        $lines.Add(("No user files changed since the last commit ({0} Specrew-managed scaffolding uncommitted); continue the next lifecycle step." -f $delta.managed_file_count)) | Out-Null
    }
    else {
        $lines.Add('Working tree is clean since the last commit; continue the next lifecycle step.') | Out-Null
    }
    if ($newCommits.Count -gt 0) { $lines.Add(("New commits since the handover: {0}." -f ($newCommits -join ' | '))) | Out-Null }

    [pscustomobject]@{
        last_stop_recorded_at = $lastStop
        last_boundary         = $lastBoundary
        branch                = [string]$delta.branch
        head_short            = [string]$delta.head_short
        changed_user_files    = $changedNow
        user_file_count       = [int]$delta.user_file_count
        managed_file_count    = [int]$delta.managed_file_count
        new_commits           = $newCommits
        directive_text        = ($lines -join ' ')
    }
}
