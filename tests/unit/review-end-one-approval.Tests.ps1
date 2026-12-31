# Feature 203 T022, the gate half (F4: DRIFT-078, DRIFT-091, B5F-071; design-analysis Option A, "built small"). The ordinary
# review end takes one approval: the round comes back with findings, the human stops the review accepting them, the crew
# commits the review record the sign-off sync itself demands, and the sign-off sync passes - with no partial-sign-off line.
#
# Measured on feature 206 (2026-11-17, main's engine) and read on this engine: the stop lands an accept-current disposition
# for the reviewed digest, and then
#   (1) at that exact digest, a gating finding still open makes the sign-off "review-findings-open": the human's stop does
#       not count for the open ones (B5F-071's second half);
#   (2) after the records-only commit, the records-only rule preserves a findings result only when no gating finding is
#       open, and never reads the human's acceptance (DRIFT-078), so the sign-off refuses
#       "records-only-delta-over-non-authorizing-result" and the human types a second line (DRIFT-091).
# Entered at the sign-off check (Get-ContinuousCoReviewSignoffGateDecision, what the review-signoff boundary runs) on a real
# Git repository with a real authority store.

BeforeAll {
    $script:RepoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/_load.ps1')
    . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/continuous-co-review-navigator.ps1')
    . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/signoff-gate-wiring.ps1')
    $script:Utf8 = [Text.UTF8Encoding]::new($false)
    $script:Campaign = 'cmp-demo-i007'
    $script:RunId = 'run-end-1'

    function script:Invoke-EndGit([string]$Root, [string[]]$Arguments) {
        $null = & git -C $Root -c user.name=t -c user.email=t@example.invalid @Arguments 2>&1
        if ($LASTEXITCODE -ne 0) { throw ('fixture-git-failed:' + ($Arguments -join ' ')) }
    }

    function script:New-EndFinding([string]$Id, [string]$Severity, [string]$Title, [string]$Location) {
        return [pscustomobject][ordered]@{
            finding_id = $Id; source_local_id = 'l-' + $Id.Substring(8, 4); lineage_id = 'lin-' + $Id.Substring(8); severity = $Severity; title = $Title
            description = 'Failure scenario: it breaks.'; location = $Location; relevance = 'current'; resolution = 'open'; demoted = $false; demoted_from = ''
        }
    }

    # A project whose one round reviewed the files exactly as they are now and returned one open major finding and one minor.
    # -EmptyFindings: the same round's verdict is findings with an empty list, which the ReviewResult contract accepts at ingest.
    function script:New-EndProject([string]$Name, [switch]$EmptyFindings) {
        $root = Join-Path $TestDrive $Name
        New-Item -ItemType Directory -Path (Join-Path $root 'specs/001-demo/iterations/007'), (Join-Path $root 'src') -Force | Out-Null
        [IO.File]::WriteAllText((Join-Path $root 'specs/001-demo/spec.md'), '# Demo design context', $script:Utf8)
        [IO.File]::WriteAllText((Join-Path $root 'src/app.ps1'), "function Get-Answer { 42 }`n", $script:Utf8)
        [IO.File]::WriteAllText((Join-Path $root '.gitignore'), ".specrew/review/`n", $script:Utf8)
        script:Invoke-EndGit $root @('init', '-q'); script:Invoke-EndGit $root @('branch', '-m', 'main')
        script:Invoke-EndGit $root @('add', '-A'); script:Invoke-EndGit $root @('commit', '-qm', 'initial')
        $store = Join-Path $root '.specrew/review/authority'
        $digest = [string](Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $root).tree_id
        $result = [pscustomobject][ordered]@{
            schema_version = '1.0'; campaign_id = $script:Campaign; run_id = $script:RunId; target_digest = $digest; harness_id = 'fixture'
            completion = 'complete'; verdict = 'findings'; runtime_outcome = 'completed'; termination_verified = $true; containment = 'verified'
            currentness = 'current'; validation = 'valid'; can_approve_current = $false; summary = 'fixture'
            findings = @(if (-not $EmptyFindings) {
                (script:New-EndFinding -Id 'finding-00000000000000a1' -Severity 'major' -Title 'Retry never backs off' -Location 'src/poll.ps1:41')
                (script:New-EndFinding -Id 'finding-00000000000000a2' -Severity 'minor' -Title 'Typo in help text' -Location 'src/app.ps1:3') })
            started_at = '2026-11-17T20:00:00Z'; ended_at = '2026-11-17T20:01:00Z'; duration_ms = 60000; examined_paths = @('src/app.ps1'); review_collected = $true
        }
        Request-ReviewAuthorityClaim -StoreRoot $store -CampaignId $script:Campaign -RunId $script:RunId -TargetLineage 'lin-demo' -ObservedAt '2026-11-17T20:00:00Z' | Out-Null
        Publish-ReviewRunResultFact -StoreRoot $store -CampaignId $script:Campaign -RunId $script:RunId -Fact $result | Out-Null
        Complete-ReviewAuthorityClaim -StoreRoot $store -CampaignId $script:Campaign -RunId $script:RunId -TargetLineage 'lin-demo' -Disposition released -ObservedAt '2026-11-17T20:01:00Z' | Out-Null
        return [pscustomobject]@{ root = $root; store = $store; digest = $digest }
    }

    # What the stop's landing records (the AcceptPort of the stop-here landing): the human's acceptance of this exact result.
    function script:Add-EndDisposition([pscustomobject]$Project, [string]$Decision = 'accept-current', [string]$Rationale = 'Remaining findings accepted at the stop') {
        $null = Add-ReviewCampaignHumanDisposition -StoreRoot $Project.store -CampaignId $script:Campaign -RunId $script:RunId `
            -Decision $Decision -AuthorizedBy 'human' -AuthorizationRef 'turn-stop-1' -Rationale $Rationale -TurnIdentity 'turn-stop-1'
    }

    # The review record the sign-off sync demands, committed after the stop: a records-only change.
    function script:Add-RecordsCommit([pscustomobject]$Project) {
        [IO.File]::WriteAllText((Join-Path $Project.root 'specs/001-demo/iterations/007/drift-log.md'), "# Drift`n`n- the review ended at the stop`n", $script:Utf8)
        [IO.File]::WriteAllText((Join-Path $Project.root 'specs/001-demo/iterations/007/review.md'), "# Review`n", $script:Utf8)
        script:Invoke-EndGit $Project.root @('add', '-A'); script:Invoke-EndGit $Project.root @('commit', '-qm', 'review record')
    }

    function script:Add-CodeCommit([pscustomobject]$Project) {
        [IO.File]::WriteAllText((Join-Path $Project.root 'src/app.ps1'), "function Get-Answer { 43 }`n", $script:Utf8)
        script:Invoke-EndGit $Project.root @('add', '-A'); script:Invoke-EndGit $Project.root @('commit', '-qm', 'code after the stop')
    }

    # A second round on the files as they are now, answering the open finding as the reviewer is asked to (T008).
    function script:Add-FixRound([pscustomobject]$Project, [string]$Status = 'resolved') {
        $digest = [string](Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $Project.root).tree_id
        # The open-findings rule reads only the answer; the verdict is the round's own (no new finding reported).
        $result = [pscustomobject][ordered]@{
            schema_version = '1.0'; campaign_id = $script:Campaign; run_id = 'run-end-2'; target_digest = $digest; harness_id = 'fixture'
            completion = 'complete'; verdict = 'pass'; runtime_outcome = 'completed'; termination_verified = $true; containment = 'verified'
            currentness = 'current'; validation = 'valid'; can_approve_current = $true; summary = 'fixture'; findings = @()
            finding_resolutions = @([pscustomobject][ordered]@{ finding_id = 'finding-00000000000000a1'; status = $Status })
            started_at = '2026-11-17T20:30:00Z'; ended_at = '2026-11-17T20:31:00Z'; duration_ms = 60000; examined_paths = @('src/app.ps1'); review_collected = $true
        }
        Request-ReviewAuthorityClaim -StoreRoot $Project.store -CampaignId $script:Campaign -RunId 'run-end-2' -TargetLineage 'lin-demo' -ObservedAt '2026-11-17T20:30:00Z' | Out-Null
        Publish-ReviewRunResultFact -StoreRoot $Project.store -CampaignId $script:Campaign -RunId 'run-end-2' -Fact $result | Out-Null
        Complete-ReviewAuthorityClaim -StoreRoot $Project.store -CampaignId $script:Campaign -RunId 'run-end-2' -TargetLineage 'lin-demo' -Disposition released -ObservedAt '2026-11-17T20:31:00Z' | Out-Null
    }

    function script:Get-EndSignoff([pscustomobject]$Project) {
        return Get-ContinuousCoReviewSignoffGateDecision -RepoRoot $Project.root -CampaignId $script:Campaign -TargetLineage 'lin-demo' `
            -CampaignStoreRoot $Project.store -FeatureId '001-demo' -IterationNumber '007'
    }
}

Describe 'T022: the human''s stop counts for the findings it accepted (B5F-071, the open ones)' {
    It 'at the reviewed digest, a stop accepting an open major finding releases the sign-off' {
        $project = script:New-EndProject -Name 'stop-at-digest'
        script:Add-EndDisposition -Project $project
        $signoff = script:Get-EndSignoff -Project $project
        [string]$signoff.decision | Should -BeExactly 'allow' -Because 'the human read the open finding at the stop and accepted it; that is the answer the stop exists to record'
    }

    It 'the sign-off still names the accepted finding, as accepted at the stop and not fixed' {
        $project = script:New-EndProject -Name 'stop-listing'
        script:Add-EndDisposition -Project $project
        $message = [string](script:Get-EndSignoff -Project $project).message
        $message | Should -Match 'finding-00000000000000a1'
        $message | Should -Match 'Retry never backs off'
        $message | Should -Match '(?i)accepted at (your|the) stop'
        $message | Should -Match 'finding-00000000000000a2' -Because 'the minor stays listed as a follow-up'
    }

    It 'with no disposition, the open major still blocks (pinned)' {
        $project = script:New-EndProject -Name 'no-stop'
        [string](script:Get-EndSignoff -Project $project).decision | Should -BeExactly 'block'
    }

    It 'a require-correction disposition blocks (pinned)' {
        $project = script:New-EndProject -Name 'require-correction'
        script:Add-EndDisposition -Project $project -Decision 'require-correction'
        [string](script:Get-EndSignoff -Project $project).decision | Should -BeExactly 'block'
    }
}

Describe 'T022: a fixed finding is resolved by the round that reviews its fix (B5F-071, first half; pinned)' {
    # B5F-071 (2026-11-15): no run of 203's iteration 001 campaign carried finding_resolutions, so the sign-off listed every
    # fixed finding of rounds A to D as still open. Those rounds were launched from a pin older than T008; since T008
    # (845e212dc, "an open finding closes only on the reviewer's explicit resolved on moved files") the open findings are
    # given to the next reviewer and its explicit `resolved` on moved files closes them. Pinned here, passing since then.
    It 'the round after the fix answers it resolved: the finding is closed and the sign-off releases' {
        $project = script:New-EndProject -Name 'fixed-by-next-round'
        script:Add-CodeCommit -Project $project
        script:Add-FixRound -Project $project -Status 'resolved'
        @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:Campaign).Count | Should -Be 0
        $signoff = script:Get-EndSignoff -Project $project
        [string]$signoff.decision | Should -BeExactly 'allow'
        [string]$signoff.message | Should -Not -Match 'finding-00000000000000a1' -Because 'a fixed finding is not listed as open'
    }

    It 'the round after the fix answers it still-open: the finding stays open and blocks' {
        $project = script:New-EndProject -Name 'still-open-next-round'
        script:Add-CodeCommit -Project $project
        script:Add-FixRound -Project $project -Status 'still-open'
        @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:Campaign).Count | Should -Be 1
    }
}

Describe 'T022: the ordinary review end takes one approval (DRIFT-078, DRIFT-091)' {
    It 'after the stop, the review-record commit does not take the human''s acceptance away' {
        $project = script:New-EndProject -Name 'records-after-stop'
        script:Add-EndDisposition -Project $project
        script:Add-RecordsCommit -Project $project
        $signoff = script:Get-EndSignoff -Project $project
        [string]$signoff.decision | Should -BeExactly 'allow' -Because 'the record the sign-off sync demands must not cost the human a second typed line'
        [string]$signoff.reason | Should -Not -Be 'human-authorized-partial-override' -Because 'no override was given'
    }

    It 'a code commit after the stop still stales the acceptance (pinned)' {
        $project = script:New-EndProject -Name 'code-after-stop'
        script:Add-EndDisposition -Project $project
        script:Add-CodeCommit -Project $project
        [string](script:Get-EndSignoff -Project $project).decision | Should -BeExactly 'block' -Because 'the human accepted findings about code that has since moved unreviewed'
    }

    It 'a records commit with no stop does not promote a findings result (pinned)' {
        $project = script:New-EndProject -Name 'records-no-stop'
        script:Add-RecordsCommit -Project $project
        [string](script:Get-EndSignoff -Project $project).decision | Should -BeExactly 'block'
    }

    It 'a records commit after a require-correction stays blocked (pinned)' {
        $project = script:New-EndProject -Name 'records-after-correction'
        script:Add-EndDisposition -Project $project -Decision 'require-correction'
        script:Add-RecordsCommit -Project $project
        [string](script:Get-EndSignoff -Project $project).decision | Should -BeExactly 'block'
    }

    It 'a records commit after a stop that accepted an empty findings verdict stays stale: the acceptance does not make an inconsistent review authorize (203 iteration 002, round 4)' {
        # Round 4 of 203 iteration 002's review (finding-4fa0bbeaf9c0ec00): a findings verdict that lists none is an
        # inconsistent review (maintainer, 2026-11-09). At its exact digest it is refused before any human disposition is
        # read; after a records commit, the human-acceptance alternative let it authorize. Proven through the reviewed-state
        # digest: the records commit is a real commit, and the gate reads the digest difference.
        $project = script:New-EndProject -Name 'records-after-stop-empty-list' -EmptyFindings
        script:Add-EndDisposition -Project $project -Rationale 'Accepted at the stop'
        script:Add-RecordsCommit -Project $project
        $signoff = script:Get-EndSignoff -Project $project
        [string]$signoff.decision | Should -BeExactly 'block' -Because 'a human acceptance answers the findings a review listed; a review that listed none has nothing to accept'
        [string]$signoff.reason | Should -BeExactly 'records-only-delta-over-non-authorizing-result'
    }

    It 'at its exact digest, an accepted empty findings verdict is refused as before (pinned)' {
        $project = script:New-EndProject -Name 'stop-at-digest-empty-list' -EmptyFindings
        script:Add-EndDisposition -Project $project -Rationale 'Accepted at the stop'
        $signoff = script:Get-EndSignoff -Project $project
        [string]$signoff.decision | Should -BeExactly 'block'
        [string]$signoff.reason | Should -BeExactly 'findings-verdict-without-findings'
    }
}

Describe 'Feature 207 iteration 002 T006: the human''s typed deferral of every open finding counts for the sign-off (E216, FR-064)' {
    # Measured on feature 207 iteration 001 (DRIFT-095): the last round's major finding was deferred by the human's typed
    # line, the review loop said the review had ended clean, and after the review-record commit the sign-off refused
    # "records-only-delta-over-non-authorizing-result" and cost a partial sign-off line. Both rules that ask whether a
    # findings result still has a blocking or major finding open read the result's own list, where a finding is open for
    # ever; the typed deferral is in the campaign's finding ledger.
    BeforeAll {
        # The typed stop line as the prompt hook stores it and as the landing stamps it once it is applied: the record
        # published 0.40.0-beta44 leaves under .specrew/review/stop-answer/<the stop's run>/ (field for field from a real
        # project's records of 2026-12-25; the writer and the stamp have not changed since). Returns the reference the
        # landing gives the finding's disposition. -Unspent: stored and never applied. -Hash: a hash the text does not have.
        function script:Add-EndStoredTypedLine([pscustomobject]$Project, [string]$Text, [string]$Turn = 'turn-answer-1', [string]$CampaignId = $script:Campaign, [switch]$Unspent, [string]$Hash = '') {
            $textHash = ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($Text)))).ToLowerInvariant()
            if (-not [string]::IsNullOrWhiteSpace($Hash)) { $textHash = $Hash }
            $reference = 'typed-stop-answer:' + $textHash.Substring(0, 32)
            $words = $Text -split ' '
            $record = [pscustomobject][ordered]@{
                schema_version = '1.0'; fact_type = 'review-stop-answer'; authority_kind = 'human'; authorized_by = 'unattributed-human'
                answer = $words[0]; finding = $words[2]; argument = $(if ($words.Count -gt 4) { ($words[4..($words.Count - 1)] -join ' ') } else { '' })
                verdict_text = $Text; response_hash = $textHash; evidence_source = 'hook-captured-user-prompt'; source_event = 'UserPromptSubmit'
                host_kind = 'claude'; turn_identity = $Turn; campaign_id = $CampaignId; run_id = 'run-end-stop-1'; stop_kind = 'b-dispute-or-defer'
                observed_at = [DateTimeOffset]::UtcNow.ToString('o'); spent_at = $(if ($Unspent) { $null } else { [DateTimeOffset]::UtcNow.ToString('o') })
                authorization_ref = $(if ($Unspent) { $null } else { $reference })
            }
            $directory = Join-Path (Split-Path -Parent $Project.store) 'stop-answer/run-end-stop-1'
            New-Item -ItemType Directory -Path $directory -Force | Out-Null
            [IO.File]::WriteAllText((Join-Path $directory ('{0}-{1}-{2}.json' -f $words[0], $textHash.Substring(0, 16), $Turn)), ($record | ConvertTo-Json -Depth 8), $script:Utf8)
            return $reference
        }

        # What the landing of a typed `defer finding <id> to <destination>`, `drop finding <id>` or `fix finding <id>` records:
        # the stored line, stamped, and the finding's disposition naming it.
        function script:Add-EndFindingAnswer([pscustomobject]$Project, [string]$FindingId = 'finding-00000000000000a1', [string]$Answer = 'defer') {
            $open = @(Get-ReviewCampaignOpenFindings -StoreRoot $Project.store -CampaignId $script:Campaign | Where-Object { [string]$_.finding_id -ceq $FindingId }) | Select-Object -First 1
            if ($null -eq $open) { throw "fixture: finding $FindingId is not open" }
            $argument = if ($Answer -ceq 'defer') { 'the next release' } else { '' }
            $text = if ($Answer -ceq 'defer') { "defer finding $FindingId to $argument" } else { "$Answer finding $FindingId" }
            $reference = script:Add-EndStoredTypedLine -Project $Project -Text $text
            $null = Add-ReviewCampaignFindingDisposition -StoreRoot $Project.store -CampaignId $script:Campaign -FindingKey ([string]$open.finding_key) `
                -Answer $Answer -Argument $argument -AuthorizationRef $reference -ObservedAt ([DateTimeOffset]::UtcNow.ToString('o')) -TurnIdentity 'turn-answer-1'
        }

        # A disposition written straight into the store, as any process can write one: the fact is valid by its contract.
        function script:Add-EndBareDisposition([pscustomobject]$Project, [string]$Reference, [string]$Answer = 'drop', [string]$Argument = '', [string]$Turn = 'turn-answer-1') {
            $open = @(Get-ReviewCampaignOpenFindings -StoreRoot $Project.store -CampaignId $script:Campaign | Where-Object { [string]$_.finding_id -ceq 'finding-00000000000000a1' }) | Select-Object -First 1
            if ($null -eq $open) { throw 'fixture: finding-00000000000000a1 is not open' }
            $null = Add-ReviewCampaignFindingDisposition -StoreRoot $Project.store -CampaignId $script:Campaign -FindingKey ([string]$open.finding_key) `
                -Answer $Answer -Argument $Argument -AuthorizationRef $Reference -ObservedAt ([DateTimeOffset]::UtcNow.ToString('o')) -TurnIdentity $Turn
        }

        function script:Assert-EndFindingStillHolds([pscustomobject]$Project, [string]$Because) {
            @(Get-ReviewCampaignOpenFindings -StoreRoot $Project.store -CampaignId $script:Campaign | Where-Object { [string]$_.finding_id -ceq 'finding-00000000000000a1' }).Count |
                Should -Be 1 -Because $Because
            @(Get-ReviewCampaignOpenFindings -StoreRoot $Project.store -CampaignId $script:Campaign -ClosedByTypedLine).Count | Should -Be 0 -Because 'it is not counted as closed by a typed line either'
            [string](script:Get-EndSignoff -Project $Project).decision | Should -BeExactly 'block' -Because $Because
            script:Add-RecordsCommit -Project $Project
            [string](script:Get-EndSignoff -Project $Project).decision | Should -BeExactly 'block' -Because ($Because + ' (after the review-record commit)')
        }
    }

    It 'at the reviewed digest, the typed deferral of the open major finding releases the sign-off' {
        $project = script:New-EndProject -Name 'defer-at-digest'
        script:Add-EndFindingAnswer -Project $project
        @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:Campaign).Count | Should -Be 0 -Because 'the ledger closes a deferred finding'
        $signoff = script:Get-EndSignoff -Project $project
        [string]$signoff.decision | Should -BeExactly 'allow' -Because 'the human answered the one finding that held the sign-off, by name'
        [string]$signoff.reason | Should -Not -Be 'human-authorized-partial-override'
    }

    It 'after the deferral, the review-record commit does not take the sign-off away' {
        $project = script:New-EndProject -Name 'records-after-deferral'
        script:Add-EndFindingAnswer -Project $project
        script:Add-RecordsCommit -Project $project
        $signoff = script:Get-EndSignoff -Project $project
        [string]$signoff.decision | Should -BeExactly 'allow' -Because 'the record the sign-off sync demands must not cost the human a second typed line'
        [string]$signoff.reason | Should -BeExactly 'records-only-delta-does-not-stale'
    }

    It 'a dropped finding counts the same as a deferred one' {
        $project = script:New-EndProject -Name 'records-after-drop'
        script:Add-EndFindingAnswer -Project $project -Answer 'drop'
        script:Add-RecordsCommit -Project $project
        [string](script:Get-EndSignoff -Project $project).decision | Should -BeExactly 'allow'
    }

    It 'a finding answered with fix stays open and holds the sign-off, at the digest and after a records commit (pinned)' {
        $project = script:New-EndProject -Name 'fix-answer'
        script:Add-EndFindingAnswer -Project $project -Answer 'fix'
        [string](script:Get-EndSignoff -Project $project).decision | Should -BeExactly 'block'
        script:Add-RecordsCommit -Project $project
        $signoff = script:Get-EndSignoff -Project $project
        [string]$signoff.decision | Should -BeExactly 'block'
        [string]$signoff.reason | Should -BeExactly 'records-only-delta-over-non-authorizing-result'
    }

    It 'a code commit after the deferral still stales the review (pinned)' {
        $project = script:New-EndProject -Name 'code-after-deferral'
        script:Add-EndFindingAnswer -Project $project
        script:Add-CodeCommit -Project $project
        [string](script:Get-EndSignoff -Project $project).decision | Should -BeExactly 'block' -Because 'the deferral answers a finding; it does not review code that moved afterwards'
    }

    It 'a require-correction on the result still blocks after the deferral (pinned)' {
        $project = script:New-EndProject -Name 'correction-after-deferral'
        script:Add-EndFindingAnswer -Project $project
        script:Add-EndDisposition -Project $project -Decision 'require-correction'
        script:Add-RecordsCommit -Project $project
        [string](script:Get-EndSignoff -Project $project).decision | Should -BeExactly 'block'
    }

    It 'the sign-off stop''s sentence counts what the human deferred or dropped, and how many of them were blocking' {
        $project = script:New-EndProject -Name 'closure-line'
        Get-ReviewCampaignTypedClosureLine -StoreRoot $project.store -CampaignId $script:Campaign | Should -BeExactly '' -Because 'nothing was deferred or dropped'
        script:Add-EndFindingAnswer -Project $project -Answer 'fix'
        Get-ReviewCampaignTypedClosureLine -StoreRoot $project.store -CampaignId $script:Campaign | Should -BeExactly '' -Because 'a finding answered with fix stays open'
        script:Add-EndFindingAnswer -Project $project
        Get-ReviewCampaignTypedClosureLine -StoreRoot $project.store -CampaignId $script:Campaign |
            Should -BeExactly 'Findings of this review deferred or dropped by your typed lines: 1, of them blocking: 0.'
        @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:Campaign -ClosedByTypedLine).Count | Should -Be 1
    }

    It 'when the ledger was not read, the result''s own list decides, as before (fail closed)' {
        $result = [pscustomobject]@{ findings = @((script:New-EndFinding -Id 'finding-00000000000000a1' -Severity 'major' -Title 'Retry never backs off' -Location 'src/poll.ps1:41')) }
        Test-ReviewCampaignResultHasGatingFindingOpen -Result $result -LedgerOpenFindingKeys $null | Should -BeTrue
        $nothingOpen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        Test-ReviewCampaignResultHasGatingFindingOpen -Result $result -LedgerOpenFindingKeys $nothingOpen | Should -BeFalse
        $minorOnly = [pscustomobject]@{ findings = @((script:New-EndFinding -Id 'finding-00000000000000a2' -Severity 'minor' -Title 'Typo in help text' -Location 'src/app.ps1:3')) }
        Test-ReviewCampaignResultHasGatingFindingOpen -Result $minorOnly -LedgerOpenFindingKeys $null | Should -BeFalse
    }
}

Describe 'Feature 207 iteration 002, review round 1 (finding-61bb9816e5aade2e): a finding is closed by a typed line only when Specrew stored that line' {
    # T006 let the sign-off ask the campaign's finding ledger, where a `defer finding` or `drop finding` disposition closes a
    # finding. A disposition is a file of the review store, valid by its contract with any reference in it, so one written
    # with no message from the human released the sign-off; before T006 the result's own open major still held it. The
    # ledger now closes a finding only on a disposition whose reference names the typed line Specrew itself stored when the
    # human sent it (.specrew/review/stop-answer/) and stamped when it was applied. The conversation file is not read again:
    # a host that cleans up its transcripts must not bring a deferred finding back.
    It 'a disposition with no stored line behind it closes nothing, at the reviewed files and after the review record' {
        $project = script:New-EndProject -Name 'bare-drop'
        script:Add-EndBareDisposition -Project $project -Reference 'turn-answer-1'
        script:Assert-EndFindingStillHolds -Project $project -Because 'no line of the human is stored for this disposition'
    }

    It 'a reference in the landing''s own form, with no stored line of that text, closes nothing' {
        $project = script:New-EndProject -Name 'bare-drop-shaped-reference'
        script:Add-EndBareDisposition -Project $project -Reference ('typed-stop-answer:' + ('ab' * 16))
        script:Assert-EndFindingStillHolds -Project $project -Because 'the reference names a line that was never stored'
    }

    It 'a stored line that names another finding closes nothing' {
        $project = script:New-EndProject -Name 'line-for-another-finding'
        $reference = script:Add-EndStoredTypedLine -Project $project -Text 'drop finding finding-00000000000000a2'
        script:Add-EndBareDisposition -Project $project -Reference $reference
        script:Assert-EndFindingStillHolds -Project $project -Because 'the human dropped another finding'
    }

    It 'a stored line that says fix does not prove a drop' {
        $project = script:New-EndProject -Name 'line-says-fix'
        $reference = script:Add-EndStoredTypedLine -Project $project -Text 'fix finding finding-00000000000000a1'
        script:Add-EndBareDisposition -Project $project -Reference $reference
        script:Assert-EndFindingStillHolds -Project $project -Because 'the human asked for a fix'
    }

    It 'a stored deferral to one destination does not prove a deferral to another' {
        $project = script:New-EndProject -Name 'line-other-destination'
        $reference = script:Add-EndStoredTypedLine -Project $project -Text 'defer finding finding-00000000000000a1 to the next release'
        script:Add-EndBareDisposition -Project $project -Reference $reference -Answer 'defer' -Argument 'never'
        script:Assert-EndFindingStillHolds -Project $project -Because 'the destination is not the one the human typed'
    }

    It 'a stored line whose text no longer has its recorded hash closes nothing' {
        $project = script:New-EndProject -Name 'line-text-changed'
        $reference = script:Add-EndStoredTypedLine -Project $project -Text 'drop finding finding-00000000000000a1' -Hash ('cd' * 32)
        script:Add-EndBareDisposition -Project $project -Reference $reference
        script:Assert-EndFindingStillHolds -Project $project -Because 'the stored text is not the text that was hashed'
    }

    It 'a stored line of another review closes nothing' {
        $project = script:New-EndProject -Name 'line-other-campaign'
        $reference = script:Add-EndStoredTypedLine -Project $project -Text 'drop finding finding-00000000000000a1' -CampaignId 'cmp-demo-i006'
        script:Add-EndBareDisposition -Project $project -Reference $reference
        script:Assert-EndFindingStillHolds -Project $project -Because 'the line answered another iteration''s review'
    }

    It 'a stored line of another turn closes nothing' {
        $project = script:New-EndProject -Name 'line-other-turn'
        $reference = script:Add-EndStoredTypedLine -Project $project -Text 'drop finding finding-00000000000000a1' -Turn 'turn-answer-9'
        script:Add-EndBareDisposition -Project $project -Reference $reference -Turn 'turn-answer-1'
        script:Assert-EndFindingStillHolds -Project $project -Because 'the disposition names a turn the stored line is not from'
    }

    It 'a stored line that was never applied closes nothing' {
        $project = script:New-EndProject -Name 'line-unspent'
        $reference = script:Add-EndStoredTypedLine -Project $project -Text 'drop finding finding-00000000000000a1' -Unspent
        script:Add-EndBareDisposition -Project $project -Reference $reference
        script:Assert-EndFindingStillHolds -Project $project -Because 'a line is applied only after its sender was checked, and this one was not applied'
    }

    It 'the finding left open is answered by the same typed line as before: once that line is stored and applied, it is closed' {
        $project = script:New-EndProject -Name 'bare-then-typed'
        script:Add-EndBareDisposition -Project $project -Reference 'turn-answer-1'
        @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:Campaign).Count | Should -Be 1
        script:Add-EndFindingAnswer -Project $project -Answer 'drop'
        @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:Campaign).Count | Should -Be 0
        [string](script:Get-EndSignoff -Project $project).decision | Should -BeExactly 'allow'
    }

    It 'the records published 0.40.0-beta44 leaves for a typed deferral still close the finding (pinned)' {
        $project = script:New-EndProject -Name 'beta44-records'
        script:Add-EndFindingAnswer -Project $project
        @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:Campaign).Count | Should -Be 0
        @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:Campaign -ClosedByTypedLine).Count | Should -Be 1
        [string](script:Get-EndSignoff -Project $project).decision | Should -BeExactly 'allow'
    }

    It 'a line typed twice: the first is stamped as replaced, and the second still closes the finding (pinned)' {
        $project = script:New-EndProject -Name 'typed-twice'
        $text = 'defer finding finding-00000000000000a1 to the next release'
        $reference = script:Add-EndStoredTypedLine -Project $project -Text $text -Turn 'turn-answer-2'
        # The first line's record, as the landing stamps a replaced line.
        $first = script:Add-EndStoredTypedLine -Project $project -Text $text -Turn 'turn-answer-1'
        $firstPath = @(Get-ChildItem -LiteralPath (Join-Path (Split-Path -Parent $project.store) 'stop-answer/run-end-stop-1') -Filter '*turn-answer-1.json')[0].FullName
        $record = Get-Content -LiteralPath $firstPath -Raw | ConvertFrom-Json
        $record.authorization_ref = 'superseded-by:' + $first
        [IO.File]::WriteAllText($firstPath, ($record | ConvertTo-Json -Depth 8), $script:Utf8)
        script:Add-EndBareDisposition -Project $project -Reference $reference -Answer 'defer' -Argument 'the next release' -Turn 'turn-answer-2'
        @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:Campaign).Count | Should -Be 0
    }
}

Describe 'Feature 207 iteration 002, review round 1 (finding-26d63f117f511726): with every finding deferred, the round''s budget stop no longer holds the sign-off on the same files' {
    # The round that spends the review's budget ends in a stop on the files it reviewed. The human defers every finding by
    # typed lines; those are written outside the reviewed files, so the files are still the ones the round reviewed. The
    # review loop then says the review ended clean (the stop is about its open findings, and none is left), but the sign-off
    # asked the pause guard first, found the stop unanswered on the current files, and answered "waiting for your decision"
    # before it reached T006's ledger check. T006's own cases never met it: their fixture has no stop, and the integration
    # walk commits the review record, which moves the files off the stop's digest.
    BeforeAll {
        # The stop the engine writes when a round spends the budget, on the files that round reviewed.
        function script:Add-EndBudgetStop([pscustomobject]$Project) {
            $decision = Resolve-ReviewCampaignPauseDecision -Findings @() -RoundsUsed 2 -BudgetTotal 2
            $stop = New-ReviewCampaignPendingPauseFact -CampaignId $script:Campaign -RunId $script:RunId -TargetDigest $Project.digest -Decision $decision `
                -ObservedAt '2026-11-17T20:02:00Z' -StopKind 'a-budget-spent' -StopReason 'budget-spent'
            $null = Write-ReviewCampaignPendingPauseFact -StoreRoot $Project.store -Fact $stop
        }
        # Feature 207 iteration 002 T028 (FR-078): the stop the crew raises by asking the human a question
        # (specrew review --ask), as Add-ReviewCampaignCrewStop writes it.
        function script:Add-EndAskStop([pscustomobject]$Project, [string]$ObservedAt = '2026-11-17T20:02:00Z') {
            $decision = Resolve-ReviewCampaignPauseDecision -Findings @() -RoundsUsed 1 -BudgetTotal 2
            $stop = New-ReviewCampaignPendingPauseFact -CampaignId $script:Campaign -RunId 'run-crew-0123456789abcdef0123' -TargetDigest $Project.digest -Decision $decision `
                -ObservedAt $ObservedAt -StopKind 'c-judgment' -StopReason 'ask'
            $stop | Add-Member -NotePropertyName recommendation -NotePropertyValue 'What should happen to the open finding?' -Force
            $null = Write-ReviewCampaignPendingPauseFact -StoreRoot $Project.store -Fact $stop
        }
    }

    It 'the stop holds the sign-off while its finding is open (pinned)' {
        $project = script:New-EndProject -Name 'stop-open-finding'
        script:Add-EndBudgetStop -Project $project
        $signoff = script:Get-EndSignoff -Project $project
        [string]$signoff.decision | Should -BeExactly 'block'
        [string]$signoff.reason | Should -BeExactly 'human-pause-decision-outstanding'
    }

    It 'once the human has deferred the finding, the files being the same, the sign-off is released' {
        $project = script:New-EndProject -Name 'stop-then-deferral'
        script:Add-EndBudgetStop -Project $project
        script:Add-EndFindingAnswer -Project $project
        [string](Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $project.root).tree_id | Should -BeExactly $project.digest -Because 'the deferral is written outside the reviewed files'
        $null -eq (Get-ReviewCampaignOpenStop -StoreRoot $project.store -CampaignId $script:Campaign) | Should -BeTrue -Because 'the review loop already reads this stop as closed'
        $signoff = script:Get-EndSignoff -Project $project
        [string]$signoff.reason | Should -Not -Be 'human-pause-decision-outstanding' -Because 'no decision is outstanding: the human answered every finding the stop was about'
        [string]$signoff.decision | Should -BeExactly 'allow'
    }

    It 'a dropped finding releases it the same way' {
        $project = script:New-EndProject -Name 'stop-then-drop'
        script:Add-EndBudgetStop -Project $project
        script:Add-EndFindingAnswer -Project $project -Answer 'drop'
        [string](script:Get-EndSignoff -Project $project).decision | Should -BeExactly 'allow'
    }

    It 'the sign-off reads the same before and after the review-record commit' {
        $project = script:New-EndProject -Name 'stop-deferral-records'
        script:Add-EndBudgetStop -Project $project
        script:Add-EndFindingAnswer -Project $project
        [string](script:Get-EndSignoff -Project $project).decision | Should -BeExactly 'allow'
        script:Add-RecordsCommit -Project $project
        [string](script:Get-EndSignoff -Project $project).decision | Should -BeExactly 'allow'
    }

    It 'a finding answered with fix keeps the stop (pinned)' {
        $project = script:New-EndProject -Name 'stop-then-fix'
        script:Add-EndBudgetStop -Project $project
        script:Add-EndFindingAnswer -Project $project -Answer 'fix'
        $signoff = script:Get-EndSignoff -Project $project
        [string]$signoff.decision | Should -BeExactly 'block'
        [string]$signoff.reason | Should -BeExactly 'human-pause-decision-outstanding'
    }

    It 'a stop of another kind on the same files still holds with every finding deferred: only the budget stop is about the findings (pinned)' {
        # A stop that asks for the human's judgment (the reviewer changed its frozen copy, or the crew asked a question)
        # is closed by its own answer and by nothing else, as the review loop reads it (Get-ReviewCampaignOpenStop).
        $project = script:New-EndProject -Name 'judgment-stop-then-deferral'
        $decision = Resolve-ReviewCampaignPauseDecision -Findings @() -RoundsUsed 2 -BudgetTotal 2
        $null = Write-ReviewCampaignPendingPauseFact -StoreRoot $project.store -Fact (New-ReviewCampaignPendingPauseFact -CampaignId $script:Campaign -RunId $script:RunId `
                -TargetDigest $project.digest -Decision $decision -ObservedAt '2026-11-17T20:02:00Z' -StopKind 'c-judgment' -StopReason 'containment-violated')
        script:Add-EndFindingAnswer -Project $project
        $null -ne (Get-ReviewCampaignOpenStop -StoreRoot $project.store -CampaignId $script:Campaign) | Should -BeTrue -Because 'the review loop reads this stop as open'
        $signoff = script:Get-EndSignoff -Project $project
        [string]$signoff.decision | Should -BeExactly 'block'
        [string]$signoff.reason | Should -BeExactly 'human-pause-decision-outstanding'
    }

    It '(002 T028, FR-078) a question the crew asked about the findings is answered, for the sign-off, by the typed line about each finding' {
        $project = script:New-EndProject -Name 'ask-stop-then-deferral'
        script:Add-EndAskStop -Project $project
        script:Add-EndFindingAnswer -Project $project
        $null -ne (Get-ReviewCampaignOpenStop -StoreRoot $project.store -CampaignId $script:Campaign) | Should -BeTrue -Because 'the review loop is not changed: there the question is closed by its own answer'
        $signoff = script:Get-EndSignoff -Project $project
        [string]$signoff.reason | Should -Not -Be 'human-pause-decision-outstanding' -Because 'the human answered the question finding by finding'
        [string]$signoff.decision | Should -BeExactly 'allow'
    }

    It '(002 T028) the crew''s question holds the sign-off while its finding is open (pinned)' {
        $project = script:New-EndProject -Name 'ask-stop-open-finding'
        script:Add-EndAskStop -Project $project
        $signoff = script:Get-EndSignoff -Project $project
        [string]$signoff.decision | Should -BeExactly 'block'
        [string]$signoff.reason | Should -BeExactly 'human-pause-decision-outstanding'
    }

    It '(002 T028) a question raised after the finding was deferred is not answered by that earlier line (pinned)' {
        $project = script:New-EndProject -Name 'deferral-then-ask-stop'
        script:Add-EndFindingAnswer -Project $project
        script:Add-EndAskStop -Project $project -ObservedAt ([DateTimeOffset]::UtcNow.AddMinutes(5).ToString('o'))
        $signoff = script:Get-EndSignoff -Project $project
        [string]$signoff.decision | Should -BeExactly 'block'
        [string]$signoff.reason | Should -BeExactly 'human-pause-decision-outstanding'
    }

    It 'a disposition with no stored line behind it keeps the stop (pinned)' {
        $project = script:New-EndProject -Name 'stop-then-bare-drop'
        script:Add-EndBudgetStop -Project $project
        script:Add-EndBareDisposition -Project $project -Reference 'turn-answer-1'
        $signoff = script:Get-EndSignoff -Project $project
        [string]$signoff.decision | Should -BeExactly 'block'
        [string]$signoff.reason | Should -BeExactly 'human-pause-decision-outstanding'
    }
}

Describe 'Feature 207 iteration 003 T005: a last round with nothing new opens the ordinary sign-off once every finding is decided (FR-095)' {
    # Met on feature 207 iteration 002 (2026-12-29): the last round of the budget reported nothing new and answered the one
    # earlier finding still-open; the human deferred that finding by its typed line. The sign-off then refused twice over,
    # "the latest review said it found problems but listed none" on the reviewed files and, once the review record was
    # committed, "that review did not finish with a result that can sign anything off", and it cost a partial sign-off line.
    # A verdict of findings with an empty list is explained when the round's stored answers say which earlier finding is
    # still open, and each finding so named is one the campaign's ledger knows: open, or closed by the human's typed line.
    # The ledger then decides, as it does for every other result. Anything else stays the inconsistent review it was.
    BeforeAll {
        # A later round on the files as they are now: verdict findings, no finding listed, and the given answers to earlier
        # findings (none: the result carries no finding_resolutions). Returns the ids that were open before it, which is
        # what the round's report compares its answers with.
        function script:Add-EndNothingNewRound([pscustomobject]$Project, [object[]]$Answers = @(), [string]$Run = 'run-end-2', [string]$At = '2026-11-17T20:30:00Z') {
            $openBefore = [string[]]@(Get-ReviewCampaignOpenFindings -StoreRoot $Project.store -CampaignId $script:Campaign | ForEach-Object { [string]$_.finding_id })
            $digest = [string](Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $Project.root).tree_id
            $ended = [DateTimeOffset]::Parse($At, [Globalization.CultureInfo]::InvariantCulture).AddMinutes(1).UtcDateTime.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)
            $result = [pscustomobject][ordered]@{
                schema_version = '1.0'; campaign_id = $script:Campaign; run_id = $Run; target_digest = $digest; harness_id = 'fixture'
                completion = 'complete'; verdict = 'findings'; runtime_outcome = 'completed'; termination_verified = $true; containment = 'verified'
                currentness = 'current'; validation = 'valid'; can_approve_current = $false; summary = 'fixture'; findings = @()
                started_at = $At; ended_at = $ended; duration_ms = 60000; examined_paths = @('src/app.ps1'); review_collected = $true
            }
            if (@($Answers).Count -gt 0) { $result | Add-Member -NotePropertyName finding_resolutions -NotePropertyValue @($Answers) }
            Request-ReviewAuthorityClaim -StoreRoot $Project.store -CampaignId $script:Campaign -RunId $Run -TargetLineage 'lin-demo' -ObservedAt $At | Out-Null
            Publish-ReviewRunResultFact -StoreRoot $Project.store -CampaignId $script:Campaign -RunId $Run -Fact $result | Out-Null
            Complete-ReviewAuthorityClaim -StoreRoot $Project.store -CampaignId $script:Campaign -RunId $Run -TargetLineage 'lin-demo' -Disposition released -ObservedAt $ended | Out-Null
            # The intake renders the round's report from its own object, which always carries failure_reason; a stored result
            # of a completed review has none.
            $result | Add-Member -NotePropertyName failure_reason -NotePropertyValue ''
            return [pscustomobject]@{ open_before = $openBefore; result = $result }
        }

        function script:New-EndAnswer([string]$FindingId, [string]$Status = 'still-open') {
            return [pscustomobject][ordered]@{ finding_id = $FindingId; status = $Status }
        }

        $script:EndKnown = 'finding-00000000000000a1'
        $script:EndUnknown = 'finding-00000000000000ff'
    }

    Context 'the round answered the earlier finding still-open, and the human then deferred or dropped it' {
        It 'on the reviewed files, the ordinary sign-off opens' {
            $project = script:New-EndProject -Name 'nothing-new-at-digest'
            $null = script:Add-EndNothingNewRound -Project $project -Answers @((script:New-EndAnswer $script:EndKnown))
            script:Add-EndFindingAnswer -Project $project
            @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:Campaign).Count | Should -Be 0 -Because 'the one finding still open is deferred by the typed line'
            $signoff = script:Get-EndSignoff -Project $project
            [string]$signoff.decision | Should -BeExactly 'allow' -Because ('the round said which finding is still open, and the human decided it: ' + [string]$signoff.reason)
            [string]$signoff.reason | Should -Not -Be 'human-authorized-partial-override'
        }

        It 'after the review record is committed, it stays open, with no second line' {
            $project = script:New-EndProject -Name 'nothing-new-records'
            $null = script:Add-EndNothingNewRound -Project $project -Answers @((script:New-EndAnswer $script:EndKnown))
            script:Add-EndFindingAnswer -Project $project
            script:Add-RecordsCommit -Project $project
            $signoff = script:Get-EndSignoff -Project $project
            [string]$signoff.decision | Should -BeExactly 'allow' -Because ('the record the sign-off sync demands takes nothing away: ' + [string]$signoff.reason)
            [string]$signoff.reason | Should -BeExactly 'records-only-delta-does-not-stale'
        }

        It 'a dropped finding counts the same' {
            $project = script:New-EndProject -Name 'nothing-new-drop'
            $null = script:Add-EndNothingNewRound -Project $project -Answers @((script:New-EndAnswer $script:EndKnown))
            script:Add-EndFindingAnswer -Project $project -Answer 'drop'
            [string](script:Get-EndSignoff -Project $project).decision | Should -BeExactly 'allow'
            script:Add-RecordsCommit -Project $project
            [string](script:Get-EndSignoff -Project $project).decision | Should -BeExactly 'allow'
        }
    }

    Context 'the finding the round named is still open' {
        It 'the sign-off is refused for the open finding, and no longer as an inconsistent review' {
            $project = script:New-EndProject -Name 'nothing-new-still-open'
            $null = script:Add-EndNothingNewRound -Project $project -Answers @((script:New-EndAnswer $script:EndKnown))
            @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:Campaign).Count | Should -Be 1
            $signoff = script:Get-EndSignoff -Project $project
            [string]$signoff.decision | Should -BeExactly 'block'
            [string]$signoff.reason | Should -Not -Be 'findings-verdict-without-findings' -Because 'the round is consistent: it says which finding is still open, and that finding holds the sign-off'
        }

        It 'a finding answered with fix holds it the same way, on the reviewed files and after the review record (pinned)' {
            $project = script:New-EndProject -Name 'nothing-new-fix'
            $null = script:Add-EndNothingNewRound -Project $project -Answers @((script:New-EndAnswer $script:EndKnown))
            script:Add-EndFindingAnswer -Project $project -Answer 'fix'
            [string](script:Get-EndSignoff -Project $project).decision | Should -BeExactly 'block'
            script:Add-RecordsCommit -Project $project
            [string](script:Get-EndSignoff -Project $project).decision | Should -BeExactly 'block'
        }
    }

    Context 'what stays refused as an inconsistent review, with every finding decided (pinned)' {
        It 'an empty list with no answers, on the reviewed files and after the review record' {
            $project = script:New-EndProject -Name 'empty-no-answers'
            script:Add-EndFindingAnswer -Project $project
            $null = script:Add-EndNothingNewRound -Project $project
            $signoff = script:Get-EndSignoff -Project $project
            [string]$signoff.decision | Should -BeExactly 'block'
            [string]$signoff.reason | Should -BeExactly 'findings-verdict-without-findings'
            script:Add-RecordsCommit -Project $project
            $signoff = script:Get-EndSignoff -Project $project
            [string]$signoff.decision | Should -BeExactly 'block'
            [string]$signoff.reason | Should -BeExactly 'records-only-delta-over-non-authorizing-result'
        }

        It 'an empty list whose only answer is resolved' {
            $project = script:New-EndProject -Name 'empty-resolved-only'
            $null = script:Add-EndNothingNewRound -Project $project -Answers @((script:New-EndAnswer $script:EndKnown 'resolved'))
            script:Add-EndFindingAnswer -Project $project
            $signoff = script:Get-EndSignoff -Project $project
            [string]$signoff.decision | Should -BeExactly 'block'
            [string]$signoff.reason | Should -BeExactly 'findings-verdict-without-findings'
        }

        It 'a still-open answer that names no finding of the review' {
            $project = script:New-EndProject -Name 'empty-unknown-id'
            $round = script:Add-EndNothingNewRound -Project $project -Answers @((script:New-EndAnswer $script:EndUnknown))
            script:Add-EndFindingAnswer -Project $project
            $signoff = script:Get-EndSignoff -Project $project
            [string]$signoff.decision | Should -BeExactly 'block' -Because 'the reviewer says something is open that no list holds'
            [string]$signoff.reason | Should -BeExactly 'findings-verdict-without-findings'
            script:Add-RecordsCommit -Project $project
            [string](script:Get-EndSignoff -Project $project).reason | Should -BeExactly 'records-only-delta-over-non-authorizing-result'
            # The human can see which answer it was: the round's report names it as matching no open finding.
            $report = ConvertTo-ReviewRunReportMarkdown -Result $round.result -OpenFindingIds $round.open_before
            $report | Should -Match ([regex]::Escape('`' + $script:EndUnknown + '` | still-open | unmatched'))
        }

        It 'one answer on a finding the human deferred and one that names no finding, together' {
            $project = script:New-EndProject -Name 'empty-known-and-unknown'
            $round = script:Add-EndNothingNewRound -Project $project -Answers @((script:New-EndAnswer $script:EndKnown), (script:New-EndAnswer $script:EndUnknown))
            script:Add-EndFindingAnswer -Project $project
            @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:Campaign).Count | Should -Be 0
            $signoff = script:Get-EndSignoff -Project $project
            [string]$signoff.decision | Should -BeExactly 'block' -Because 'one answer the ledger cannot place is enough'
            [string]$signoff.reason | Should -BeExactly 'findings-verdict-without-findings'
            script:Add-RecordsCommit -Project $project
            [string](script:Get-EndSignoff -Project $project).reason | Should -BeExactly 'records-only-delta-over-non-authorizing-result'
            $report = ConvertTo-ReviewRunReportMarkdown -Result $round.result -OpenFindingIds $round.open_before
            $report | Should -Match ([regex]::Escape('`' + $script:EndKnown + '` | still-open | open finding'))
            $report | Should -Match ([regex]::Escape('`' + $script:EndUnknown + '` | still-open | unmatched'))
        }

        It 'a still-open answer on a finding an earlier round closed as resolved: the ledger holds nothing for it' {
            $project = script:New-EndProject -Name 'empty-closed-by-reviewer'
            script:Add-CodeCommit -Project $project
            script:Add-FixRound -Project $project -Status 'resolved'
            @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:Campaign).Count | Should -Be 0 -Because 'the second round closed it on moved files'
            @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:Campaign -ClosedByTypedLine).Count | Should -Be 0
            $round = script:Add-EndNothingNewRound -Project $project -Answers @((script:New-EndAnswer $script:EndKnown)) -Run 'run-end-3' -At '2026-11-17T21:00:00Z'
            $signoff = script:Get-EndSignoff -Project $project
            [string]$signoff.decision | Should -BeExactly 'block'
            [string]$signoff.reason | Should -BeExactly 'findings-verdict-without-findings'
            $report = ConvertTo-ReviewRunReportMarkdown -Result $round.result -OpenFindingIds $round.open_before
            $report | Should -Match ([regex]::Escape('`' + $script:EndKnown + '` | still-open | unmatched'))
        }
    }
}
