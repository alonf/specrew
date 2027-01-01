#requires -Version 7.0
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# W52 (2026-08-24, maintainer ruling): EXHAUSTION IS A DECISION, NOT A CONDITION. There is no
# situation of no-review without the human saying so. Chosen absence is honest; accumulated absence
# is the thing this release exists to prevent.
#
#   1. ONE decision stop when the allowance is exhausted AND source drift exists - typed decisions:
#      replenish (`approved for allowance reset`) / `continue without coverage until the review
#      phase` (recorded, so the signoff gate can distinguish deliberate deferral from nobody
#      noticing) / `hold implementation here`.
#   2. A standing coverage line in every re-entry packet: last delivered review, tree covered,
#      source files changed since, rounds remaining. The number climbing is its own alarm.

BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
    . (Join-Path $script:RepoRoot 'extensions\specrew-speckit\scripts\shared-governance.ps1')
    . (Join-Path $script:RepoRoot 'scripts\internal\bootstrap\HumanAuthorityStore.ps1')
    . (Join-Path $script:RepoRoot 'tests\support\cited-typed-turn.ps1')
    # Loaded at SCRIPT scope: a dot-source inside a function dies with the function's scope, and the
    # coverage state then silently skips drift on bundle-less fixtures - measured by this suite's own
    # first red.
    . (Join-Path $script:RepoRoot 'scripts\internal\continuous-co-review\reviewed-state-digest.ps1')

    # Feature 207 E157: an iteration plan as reviewed, and the downstream project's bookkeeping written into it after
    # the last round (its capacity line updated, a round marked done).
    $script:E157ReviewedPlan = "# Iteration Plan: 001`n`n**Status**: executing`n**Capacity**: 3/10 points`n`n## Approach`n`nRead the input, then write the report.`n"
    $script:E157BookkeptPlan = "# Iteration Plan: 001`n`n**Status**: executing`n**Capacity**: 3/10 points (used: 3)`n`n## Approach`n`nRead the input, then write the report.`n`nReview round 2: done.`n"

    # The coverage-decision Stop block and its cap-release correction, lifted from the shipped provider and run as
    # written, with the state the provider would hold (the branch reads $projectRoot and $coverageDecisionState).
    $providerAst = [System.Management.Automation.Language.Parser]::ParseFile(
        (Join-Path $script:RepoRoot 'extensions\specrew-speckit\scripts\specrew-conformance-provider.ps1'), [ref]$null, [ref]$null)
    $script:E157Branches = @{}
    foreach ($ifAst in $providerAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.IfStatementAst] }, $true)) {
        foreach ($clause in $ifAst.Clauses) {
            $condition = $clause.Item1.Extent.Text
            $bodyText = $clause.Item2.Extent.Text
            if ($condition -ceq "`$blockKind -eq 'coverage-decision'" -and $bodyText.Contains('# W52: the one-time decision stop')) { $script:E157Branches['stop'] = $bodyText.Substring(1, $bodyText.Length - 2) }
            if ($condition -ceq "`$cappedKind -eq 'coverage-decision'") { $script:E157Branches['cap'] = $bodyText.Substring(1, $bodyText.Length - 2) }
        }
    }

    function script:Invoke-E157StopBranch {
        param([Parameter(Mandatory)][string]$Root, [Parameter(Mandatory)][ValidateSet('stop', 'cap')][string]$Branch)
        $projectRoot = $Root
        $coverageDecisionState = Get-SpecrewReviewCoverageState -ProjectRoot $Root
        $sb = [System.Text.StringBuilder]::new()
        $corrections = [System.Collections.Generic.List[string]]::new()
        . ([scriptblock]::Create($script:E157Branches[$Branch]))
        if ($Branch -eq 'stop') { return $sb.ToString() }
        return ($corrections -join "`n")
    }

    function script:Save-E157Commit {
        param([Parameter(Mandatory)][string]$Root, [string]$Message = 'change')
        & git -C $Root add -A 2>&1 | Out-Null; & git -C $Root commit -q -m $Message 2>&1 | Out-Null
    }

    function script:New-CoveredProject {
        param([switch]$WithBundle, [switch]$WithFeature)
        $root = Join-Path ([IO.Path]::GetTempPath()) ('w52-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path (Join-Path $root 'src') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $root '.specrew') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $root 'src/app.ts') -Value 'export const a = 1;' -Encoding UTF8
        if ($WithFeature) {
            # Feature 207 E157: an active feature with an iteration plan, reviewed as it stands at the base commit.
            New-Item -ItemType Directory -Path (Join-Path $root 'specs/001-feat/iterations/001'), (Join-Path $root '.specify') -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $root 'specs/001-feat/spec.md') -Value "# Feature Specification: Feat`n`nBody." -Encoding UTF8
            Set-Content -LiteralPath (Join-Path $root 'specs/001-feat/iterations/001/plan.md') -Value $script:E157ReviewedPlan -Encoding UTF8 -NoNewline
            Set-Content -LiteralPath (Join-Path $root '.specify/feature.json') -Value '{"feature":"001-feat","feature_directory":"specs/001-feat"}' -Encoding UTF8
            Set-Content -LiteralPath (Join-Path $root '.specrew/start-context.json') -Value '{"schema":"v2","session_state":{"active":true,"feature_ref":"001-feat","iteration_number":"001","boundary_type":"implement"}}' -Encoding UTF8
        }
        if ($WithBundle) {
            New-Item -ItemType Directory -Path (Join-Path $root 'scripts/internal') -Force | Out-Null
            Copy-Item -LiteralPath (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review') `
                -Destination (Join-Path $root 'scripts/internal/continuous-co-review') -Recurse -Force
            # 203 (ruling 2026-11-11, item 2b): the bundle's loader also needs agent-tasks (process-tree.ps1). Without
            # it the loader threw part-way and the counter came from a half-loaded engine; a deployed project has both.
            Copy-Item -LiteralPath (Join-Path $script:RepoRoot 'scripts/internal/agent-tasks') `
                -Destination (Join-Path $root 'scripts/internal/agent-tasks') -Recurse -Force
        }
        & git -C $root init -q 2>&1 | Out-Null
        & git -C $root config user.email 'f@x.invalid'; & git -C $root config user.name 'F'
        & git -C $root add -A 2>&1 | Out-Null; & git -C $root commit -q -m base 2>&1 | Out-Null
        $covered = [string](Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $root).tree_id
        # E157: the coverage state reads only the active feature's campaigns (cmp-<feature>-iNNN).
        $campaignId = if ($WithFeature) { 'cmp-001-feat-i001' } else { 'cmp-fixture-i001' }
        $runDir = Join-Path $root (".specrew/review/authority/campaigns/{0}/runs/run-20260824-000000001-aaaaaaaa" -f $campaignId)
        New-Item -ItemType Directory -Path $runDir -Force | Out-Null
        $result = [ordered]@{
            schema_version = '1.0'; campaign_id = $campaignId; run_id = 'run-20260824-000000001-aaaaaaaa'
            target_digest = $covered; harness_id = 'fx'; completion = 'complete'; verdict = 'pass'
            runtime_outcome = 'completed'; termination_verified = $true; containment = 'verified'
            currentness = 'current'; validation = 'valid'; can_approve_current = $true; failure_reason = $null
            summary = 's'; findings = @(); started_at = '2026-08-24T00:00:00Z'; ended_at = '2026-08-24T00:01:00Z'
            duration_ms = 60000; examined_paths = @('src/app.ts')
        }
        [IO.File]::WriteAllText((Join-Path $runDir 'result.json'), ($result | ConvertTo-Json -Depth 12), [Text.UTF8Encoding]::new($false))
        return [pscustomobject]@{ Root = $root; Covered = $covered }
    }
}

Describe 'W52 the coverage state answers the one question' {
    It 'zero source drift after the delivered review reads clean - planning is not uncovered work' {
        $f = New-CoveredProject
        try {
            # Records-only movement after the review: execution records do not count as drift.
            New-Item -ItemType Directory -Path (Join-Path $f.Root 'specs/001-x/iterations/001') -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $f.Root 'specs/001-x/iterations/001/drift-log.md') -Value "# Drift`n" -Encoding UTF8
            & git -C $f.Root add -A 2>&1 | Out-Null; & git -C $f.Root commit -q -m records 2>&1 | Out-Null
            $state = Get-SpecrewReviewCoverageState -ProjectRoot $f.Root
            $state.available | Should -BeTrue
            $state.source_drift_count | Should -Be 0
        }
        finally { Remove-Item -LiteralPath $f.Root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'source drift counts, and the standing line carries run, tree, count' {
        $f = New-CoveredProject
        try {
            Set-Content -LiteralPath (Join-Path $f.Root 'src/new.ts') -Value 'export const b = 2;' -Encoding UTF8
            & git -C $f.Root add -A 2>&1 | Out-Null; & git -C $f.Root commit -q -m drift 2>&1 | Out-Null
            $state = Get-SpecrewReviewCoverageState -ProjectRoot $f.Root
            $state.source_drift_count | Should -Be 1
            $line = Get-SpecrewReviewCoverageLine -ProjectRoot $f.Root
            $line | Should -Match 'run-20260824-000000001-aaaaaaaa'
            $line | Should -Match '1 source file\(s\) changed since'
        }
        finally { Remove-Item -LiteralPath $f.Root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'latest delivered means latest in TIME - a loud run id does not outrank a newer delivery' {
        # Round-12 finding (DRIFT-199-I001-120): run ids are not a chronological contract - callers
        # may mint any valid identifier - and the lexicographic max let an older `run-zzz...`
        # permanently outrank every newer timestamped delivery, answering the coverage question with
        # the wrong covered tree and the wrong campaign's meter.
        $f = New-CoveredProject
        try {
            $oldRun = Join-Path $f.Root '.specrew/review/authority/campaigns/cmp-older-i001/runs/run-zzzzzzzz-loud-identifier'
            New-Item -ItemType Directory -Path $oldRun -Force | Out-Null
            $stale = [ordered]@{
                schema_version = '1.0'; campaign_id = 'cmp-older-i001'; run_id = 'run-zzzzzzzz-loud-identifier'
                target_digest = ('f' * 40); harness_id = 'fx'; completion = 'complete'; verdict = 'pass'
                runtime_outcome = 'completed'; termination_verified = $true; containment = 'verified'
                currentness = 'current'; validation = 'valid'; can_approve_current = $true; failure_reason = $null
                summary = 's'; findings = @(); started_at = '2026-08-20T00:00:00Z'; ended_at = '2026-08-20T00:01:00Z'
                duration_ms = 60000; examined_paths = @()
            }
            [IO.File]::WriteAllText((Join-Path $oldRun 'result.json'), ($stale | ConvertTo-Json -Depth 12), [Text.UTF8Encoding]::new($false))

            $state = Get-SpecrewReviewCoverageState -ProjectRoot $f.Root
            [string]$state.last_delivered_run | Should -Be 'run-20260824-000000001-aaaaaaaa' -Because 'the 2026-08-24 delivery is newer than the 2026-08-20 one, whatever their ids spell'
            [string]$state.covered_tree | Should -Be $f.Covered
        }
        finally { Remove-Item -LiteralPath $f.Root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'rounds come from the ONE production counter when the bundle is present' {
        $f = New-CoveredProject -WithBundle
        try {
            # 203 T008 / FR-008 (maintainer ruling 2026-11-11, item 2b): with no grant recorded, the total is the
            # engine's floor. Read from the engine the coverage state loads (the fixture's bundle), in a child scope
            # so its functions do not leak into this suite and change what the coverage state loads.
            $floor = & { . (Join-Path $f.Root 'scripts/internal/continuous-co-review/_load.ps1'); [int]$script:ReviewBudgetFloor }
            $floor | Should -BeGreaterThan 0 -Because 'the engine defines the floor'
            $state = Get-SpecrewReviewCoverageState -ProjectRoot $f.Root
            $state.budget_total | Should -Be $floor -Because 'the floor, resolved by the engine, never a parallel counter'
            $state.rounds_used | Should -Be 1
            $state.exhausted | Should -BeFalse
        }
        finally { Remove-Item -LiteralPath $f.Root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'a recorded grant of another size is the total - the counter is the production one' {
        $f = New-CoveredProject -WithBundle
        try {
            # 203 (maintainer ruling 2026-11-11, item 2b): a grant of 5, written by the engine's own writer, is what
            # the coverage state reports. A parallel counter with its own default would still say the floor.
            $granted = 5
            $floor = & {
                . (Join-Path $f.Root 'scripts/internal/continuous-co-review/_load.ps1')
                $resolution = [pscustomobject]@{
                    budget_total = $granted; host_order = @(); host_order_stated = $false; infra_failure_cap = 2
                    budget_source = 'plan'; ceiling = 10; plan_path = 'specs/001-x/plan.md'; plan_hash = ('a' * 64)
                }
                $fact = New-ReviewBudgetGrantFact -CampaignId 'cmp-fixture-i001' -Resolution $resolution -VerdictEntry 'auth-w52-grant' -ObservedAt '2026-08-23T00:00:00.0000000+00:00'
                $null = Add-ReviewCampaignBudgetGrantFact -StoreRoot (Join-Path $f.Root '.specrew/review/authority') -Fact $fact
                [int]$script:ReviewBudgetFloor
            }
            $granted | Should -Not -Be $floor -Because 'the grant must differ from the floor, or this case proves nothing'
            $state = Get-SpecrewReviewCoverageState -ProjectRoot $f.Root
            $state.budget_total | Should -Be $granted -Because 'the recorded grant, read by the production counter'
            $state.rounds_used | Should -Be 1
            $state.exhausted | Should -BeFalse
        }
        finally { Remove-Item -LiteralPath $f.Root -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Describe 'W52 the chosen-absence disposition' {
    It 'captures the typed deferral with the coverage state it was chosen against' {
        $f = New-CoveredProject
        try {
            # Feature 203 T013 (B5F-066): the deferral is used only when the human typed it - a real-shaped typed turn.
            $turn = New-SpecrewTypedTurnFixture -ProjectRoot $f.Root -Text 'continue without coverage until the review phase'
            $fact = Write-SpecrewCoverageDeferralAuthorization -ProjectRoot $f.Root -Response 'continue without coverage until the review phase' -HostKind 'claude' -SourceEvent 'UserPromptSubmit' -TurnIdentity $turn.TurnIdentity
            $fact | Should -Not -BeNullOrEmpty
            [string]$fact.covered_tree_at_deferral | Should -Be $f.Covered -Because 'the deferral binds to the coverage state the human saw'
            (Get-SpecrewCoverageDeferralAuthorization -ProjectRoot $f.Root).verdict_text | Should -Be 'continue without coverage until the review phase'
        }
        finally { Remove-Item -LiteralPath $f.Root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'a deferral covers the drift the human saw, not the drift that came after' {
        # Round-12 finding (DRIFT-199-I001-120): the disposition compared only covered-tree equality,
        # which stays constant as more source changes - so one deferral silently covered ALL later
        # uncovered work, contradicting W52's own recorded rule that the choice binds to the drift
        # in front of the human and later drift re-arms the stop.
        $f = New-CoveredProject
        try {
            Set-Content -LiteralPath (Join-Path $f.Root 'src/app.ts') -Value 'export const a = 2;' -Encoding UTF8
            & git -C $f.Root add -A 2>&1 | Out-Null; & git -C $f.Root commit -q -m 'drift the human saw' 2>&1 | Out-Null

            $fact = Write-SpecrewCoverageDeferralAuthorization -ProjectRoot $f.Root -Response 'continue without coverage until the review phase' -HostKind 'claude' -SourceEvent 'UserPromptSubmit'
            [string]$fact.current_tree_at_deferral | Should -Not -BeNullOrEmpty -Because 'the deferral must record the tree the human actually saw, not only the covered tree'

            $state = Get-SpecrewReviewCoverageState -ProjectRoot $f.Root
            Test-SpecrewCoverageDeferralCurrent -ProjectRoot $f.Root -Deferral $fact -CoverageState $state |
                Should -BeTrue -Because 'no source has moved past the deferral point yet'

            # Records moving stays deferred - coverage is about source (W51's classification).
            New-Item -ItemType Directory -Path (Join-Path $f.Root 'docs') -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $f.Root 'docs/note.md') -Value 'a note' -Encoding UTF8
            & git -C $f.Root add -A 2>&1 | Out-Null; & git -C $f.Root commit -q -m 'records only' 2>&1 | Out-Null
            $state = Get-SpecrewReviewCoverageState -ProjectRoot $f.Root
            Test-SpecrewCoverageDeferralCurrent -ProjectRoot $f.Root -Deferral $fact -CoverageState $state |
                Should -BeTrue -Because 'a document is not uncovered product source'

            # NEW source past the deferral point re-arms.
            Set-Content -LiteralPath (Join-Path $f.Root 'src/new.ts') -Value 'export const b = 3;' -Encoding UTF8
            & git -C $f.Root add -A 2>&1 | Out-Null; & git -C $f.Root commit -q -m 'drift the human never saw' 2>&1 | Out-Null
            $state = Get-SpecrewReviewCoverageState -ProjectRoot $f.Root
            Test-SpecrewCoverageDeferralCurrent -ProjectRoot $f.Root -Deferral $fact -CoverageState $state |
                Should -BeFalse -Because 'they decided about the drift in front of them, not about all future drift'
        }
        finally { Remove-Item -LiteralPath $f.Root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'a deferral that cannot prove what the human saw does not hold' {
        # A pre-fix fact carries no current_tree_at_deferral; re-arming once is correct - the human
        # re-decides with one typed phrase, and silence-by-default is the class W52 exists to prevent.
        $f = New-CoveredProject
        try {
            $fact = Write-SpecrewCoverageDeferralAuthorization -ProjectRoot $f.Root -Response 'continue without coverage until the review phase' -HostKind 'claude' -SourceEvent 'UserPromptSubmit'
            $legacy = $fact | Select-Object * -ExcludeProperty current_tree_at_deferral
            $state = Get-SpecrewReviewCoverageState -ProjectRoot $f.Root
            Test-SpecrewCoverageDeferralCurrent -ProjectRoot $f.Root -Deferral $legacy -CoverageState $state |
                Should -BeFalse -Because 'an unverifiable deferral is not a standing one'
        }
        finally { Remove-Item -LiteralPath $f.Root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'rejects questions, negations, and machinery envelopes' {
        foreach ($text in @('continue without coverage?', 'do not continue without coverage', '<system-reminder>continue without coverage</system-reminder>')) {
            (Test-SpecrewCoverageDeferralPhrase -Text $text).Matched | Should -BeFalse -Because $text
        }
        (Test-SpecrewCoverageDeferralPhrase -Text 'continue without coverage until the review phase').Matched | Should -BeTrue
    }
}

Describe 'W52 the decision stop and the packet line, wired' {
    It 'the stop fires only on exhaustion AND drift, silenced by a CURRENT deferral' {
        $provider = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'extensions\specrew-speckit\scripts\specrew-conformance-provider.ps1') -Raw -Encoding UTF8
        $signal = [regex]::Match($provider, '(?s)\$coverageDecisionBlock = \$false.+?catch \{ \$coverageDecisionBlock = \$false \}').Value
        $signal | Should -Not -BeNullOrEmpty
        $signal.Contains('[bool]$coverageDecisionState.exhausted') | Should -BeTrue
        $signal.Contains('[int]$coverageDecisionState.source_drift_count -gt 0') | Should -BeTrue -Because 'exhaustion with zero source drift stays silent'
        $signal.Contains('Test-SpecrewCoverageDeferralCurrent') | Should -BeTrue -Because 'deferral currency is the ONE shared decision - superseded-review AND later-drift re-arms both live in it (round-12 finding)'
        $provider | Should -Match "elseif \(\`$coverageDecisionBlock\) \{ 'coverage-decision' \}"
    }

    It 'the decision packet offers the three typed decisions, never numbered' {
        $provider = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'extensions\specrew-speckit\scripts\specrew-conformance-provider.ps1') -Raw -Encoding UTF8
        # Anchored on the branch's own W52 comment - the advance-key branch shares the kind test.
        $block = [regex]::Match($provider, "(?s)elseif \(\`$blockKind -eq 'coverage-decision'\) \{\s*\r?\n\s*# W52.+?\r?\n            \}").Value
        $block | Should -Not -BeNullOrEmpty
        $block.Contains('`approved for allowance reset`') | Should -BeTrue
        $block.Contains('`continue without coverage until the review phase`') | Should -BeTrue
        $block.Contains('`hold implementation here`') | Should -BeTrue
        $block.Contains('never numbered') | Should -BeTrue
        $block.Contains('never record a decision on their behalf') | Should -BeTrue
    }

    It 'the deferral says it covers the product source as it stands, and the next product source change asks again (207 E200)' {
        # The record binds to the tree the human saw (Test-SpecrewCoverageDeferralCurrent): the next product source
        # change asks again, whatever the phrase's own words say. The typed phrase is unchanged; what is said
        # about it must not promise more than the record keeps.
        $provider = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'extensions\specrew-speckit\scripts\specrew-conformance-provider.ps1') -Raw -Encoding UTF8
        $block = [regex]::Match($provider, "(?s)elseif \(\`$blockKind -eq 'coverage-decision'\) \{\s*\r?\n\s*# W52.+?\r?\n            \}").Value
        $deferralLine = @($block -split '\r?\n' | Where-Object { $_.Contains('`continue without coverage until the review phase` -') })
        $deferralLine.Count | Should -Be 1 -Because 'the stop states the consequence on the deferral line'
        $deferralLine[0] | Should -Match ([regex]::Escape('the product source as it stands now'))
        $deferralLine[0] | Should -Match ([regex]::Escape('the next product source change asks again'))
        $capped = [regex]::Match($provider, "(?s)elseif \(\`$cappedKind -eq 'coverage-decision'\) \{.+?\r?\n            \}").Value
        $capped | Should -Not -BeNullOrEmpty
        $capped | Should -Match ([regex]::Escape('the next product source change asks again')) -Because 'the capped reminder offers the same decision and must not promise more'
    }

    It 'every packet source carries the standing coverage line' {
        $sync = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'scripts\internal\sync-boundary-state.ps1') -Raw -Encoding UTF8
        $sync.Contains('Get-SpecrewReviewCoverageLine') | Should -BeTrue -Because 'boundary packets render from the pending-verdict artifact'
        $provider = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'extensions\specrew-speckit\scripts\specrew-conformance-provider.ps1') -Raw -Encoding UTF8
        ([regex]::Matches($provider, [regex]::Escape('Get-SpecrewReviewCoverageLine'))).Count | Should -BeGreaterOrEqual 2 -Because 'material packets carry it too'
        $contract = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'scripts\internal\launch-contract.ps1') -Raw -Encoding UTF8
        $contract.Contains('review-coverage line') | Should -BeTrue -Because 'the packet contract names it'
    }

    It 'the signoff gate names a recorded deferral, so chosen absence is not mistaken for unnoticed absence' {
        $gate = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'scripts\internal\continuous-co-review\review-signoff-evidence-gate.ps1') -Raw -Encoding UTF8
        $gate.Contains('Get-SpecrewCoverageDeferralAuthorization') | Should -BeTrue
        $gate.Contains('the review phase is now, so the round is due') | Should -BeTrue
    }
}

# Feature 207 E157 (major, found in a downstream project on beta42, part of E147): bookkeeping written into an iteration's
# plan.md after the last review round (its capacity line, a round marked done) counts against that review, because the
# plan is part of what it judged - and that stays so. What changes is the words. The Stop block said "product source has
# moved beyond the last delivered review" and the coverage line "1 source file(s) changed since", with nothing on where
# such notes belong. Now a plan-only change is called a reviewed file, a change that also holds code names both (a code
# change is never described as only a plan change), and one line of advice says where such notes go and that restoring
# plan.md to its reviewed content clears the change. The three typed decisions are offered as before.
Describe 'E157 a plan written after the last round: still counted, named as what it is, with the advice' {
    It 'the coverage line calls a plan-only change a reviewed file, names both when code moved too, and says where notes go' {
        $f = New-CoveredProject -WithFeature
        try {
            Set-Content -LiteralPath (Join-Path $f.Root 'specs/001-feat/iterations/001/plan.md') -Value $script:E157BookkeptPlan -Encoding UTF8 -NoNewline
            Save-E157Commit -Root $f.Root -Message 'bookkeeping after the last round'
            $state = Get-SpecrewReviewCoverageState -ProjectRoot $f.Root
            $state.source_drift_count | Should -Be 1 -Because 'the changed plan still counts against the review'
            $line = Get-SpecrewReviewCoverageLine -ProjectRoot $f.Root
            $line | Should -Match ([regex]::Escape("1 reviewed file(s) (the iteration's plan.md) changed since"))
            $line | Should -Not -Match 'source file' -Because 'a plan is not product source'
            $line | Should -Match ([regex]::Escape('belong in state.md, drift-log.md or the quality/ folder'))
            $line | Should -Match ([regex]::Escape('restoring plan.md to its reviewed content clears that change'))

            Set-Content -LiteralPath (Join-Path $f.Root 'src/app.ts') -Value 'export const a = 2;' -Encoding UTF8
            Save-E157Commit -Root $f.Root -Message 'and a code change'
            $both = Get-SpecrewReviewCoverageLine -ProjectRoot $f.Root
            $both | Should -Match ([regex]::Escape("1 source file(s) and the iteration's plan.md changed since")) -Because 'a code change is never described as only a plan change'
            $both | Should -Match ([regex]::Escape('belong in state.md, drift-log.md or the quality/ folder'))
        }
        finally { Remove-Item -LiteralPath $f.Root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'the coverage line for a code-only change keeps its words and gives no plan advice' {
        $f = New-CoveredProject -WithFeature
        try {
            Set-Content -LiteralPath (Join-Path $f.Root 'src/app.ts') -Value 'export const a = 2;' -Encoding UTF8
            Save-E157Commit -Root $f.Root -Message 'code only'
            $line = Get-SpecrewReviewCoverageLine -ProjectRoot $f.Root
            $line | Should -Match '1 source file\(s\) changed since'
            $line | Should -Not -Match 'plan\.md'
        }
        finally { Remove-Item -LiteralPath $f.Root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'the decision stop names what moved, gives the advice, and still offers the three typed decisions' {
        $script:E157Branches['stop'] | Should -Not -BeNullOrEmpty -Because 'the branch is lifted from the shipped provider'
        $f = New-CoveredProject -WithFeature
        try {
            Set-Content -LiteralPath (Join-Path $f.Root 'specs/001-feat/iterations/001/plan.md') -Value $script:E157BookkeptPlan -Encoding UTF8 -NoNewline
            Save-E157Commit -Root $f.Root -Message 'bookkeeping after the last round'
            $text = Invoke-E157StopBranch -Root $f.Root -Branch stop
            $text | Should -Match ([regex]::Escape("the iteration's plan.md, which the review judged, has changed since the last delivered review"))
            $text | Should -Not -Match 'product source has moved' -Because 'only the plan moved'
            $text | Should -Match ([regex]::Escape('belong in state.md, drift-log.md or the quality/ folder'))
            $text | Should -Match ([regex]::Escape('restoring plan.md to its reviewed content clears that change'))
            foreach ($decision in '`approved for allowance reset`', '`continue without coverage until the review phase`', '`hold implementation here`') {
                $text.Contains($decision) | Should -BeTrue -Because "the decision $decision is still offered"
            }
            $text | Should -Match ([regex]::Escape('the decision below is still theirs to make'))

            Set-Content -LiteralPath (Join-Path $f.Root 'src/app.ts') -Value 'export const a = 2;' -Encoding UTF8
            Save-E157Commit -Root $f.Root -Message 'and a code change'
            $both = Invoke-E157StopBranch -Root $f.Root -Branch stop
            $both | Should -Match ([regex]::Escape("product source and the iteration's plan.md have moved beyond the last delivered review"))
        }
        finally { Remove-Item -LiteralPath $f.Root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'the decision stop for a code-only change keeps its words and gives no plan advice' {
        $f = New-CoveredProject -WithFeature
        try {
            Set-Content -LiteralPath (Join-Path $f.Root 'src/app.ts') -Value 'export const a = 2;' -Encoding UTF8
            Save-E157Commit -Root $f.Root -Message 'code only'
            $text = Invoke-E157StopBranch -Root $f.Root -Branch stop
            $text | Should -Match 'product source has moved beyond the last delivered review'
            $text | Should -Not -Match 'plan\.md'
        }
        finally { Remove-Item -LiteralPath $f.Root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'the cap-release correction names what moved and gives the advice' {
        $script:E157Branches['cap'] | Should -Not -BeNullOrEmpty -Because 'the branch is lifted from the shipped provider'
        $f = New-CoveredProject -WithFeature
        try {
            Set-Content -LiteralPath (Join-Path $f.Root 'specs/001-feat/iterations/001/plan.md') -Value $script:E157BookkeptPlan -Encoding UTF8 -NoNewline
            Save-E157Commit -Root $f.Root -Message 'bookkeeping after the last round'
            $text = Invoke-E157StopBranch -Root $f.Root -Branch cap
            $text | Should -Match ([regex]::Escape("the iteration's plan.md, which the review judged, has changed since the last delivered review"))
            $text | Should -Not -Match 'source has moved'
            $text | Should -Match ([regex]::Escape('belong in state.md, drift-log.md or the quality/ folder'))
            $text.Contains('`approved for allowance reset`') | Should -BeTrue
        }
        finally { Remove-Item -LiteralPath $f.Root -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

# Feature 207 iteration 003 T024, second part (FR-104): in one hook run the turn-end check asks the coverage question
# twice, for the decision and for the packet's line, and each asking built the whole reviewed tree. The line now takes the
# first answer when its tree was built in this process. An answer read from the cache is for the decision only: the cache
# is keyed by metadata, so the line in a packet still builds its own tree.
Describe 'T024 the reviewed tree is built once in a hook run, and a packet line never comes from a cached tree' {
    BeforeAll {
        $script:RealGit = (Get-Command git -CommandType Application | Select-Object -First 1).Source
        # One 'git write-tree' is one build of the reviewed tree, whoever asks for it.
        function script:Start-BuildCount { $global:T024Builds = 0; $global:T024Git = $script:RealGit; function global:git { if ($args -contains 'write-tree') { $global:T024Builds++ }; & $global:T024Git @args } }
        function script:Stop-BuildCount { Remove-Item Function:\global:git -ErrorAction SilentlyContinue; Remove-Item Function:\git -ErrorAction SilentlyContinue; return $global:T024Builds }
        # The hook run as the provider does it: the decision's state with the cache allowed, then the stop's own text.
        function script:Invoke-T024Run {
            param([Parameter(Mandatory)][string]$Root)
            $projectRoot = $Root
            $sb = [System.Text.StringBuilder]::new()
            Start-BuildCount
            try {
                $coverageDecisionState = Get-SpecrewReviewCoverageState -ProjectRoot $Root -AllowCache
                . ([scriptblock]::Create($script:E157Branches['stop']))
            }
            finally { $builds = Stop-BuildCount }
            return [pscustomobject]@{ Builds = $builds; Text = $sb.ToString(); State = $coverageDecisionState }
        }
        function script:New-T024Project {
            $f = New-CoveredProject
            Set-Content -LiteralPath (Join-Path $f.Root 'src/new.ts') -Value 'export const b = 2;' -Encoding UTF8
            Save-E157Commit -Root $f.Root -Message drift
            return $f
        }
    }

    It 'the counter sees each build: two direct questions are two builds' {
        $f = New-T024Project
        try {
            Start-BuildCount
            try { $null = Get-SpecrewReviewCoverageState -ProjectRoot $f.Root; $null = Get-SpecrewReviewCoverageState -ProjectRoot $f.Root } finally { $n = Stop-BuildCount }
            $n | Should -Be 2
        }
        finally { Remove-Item -LiteralPath $f.Root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'nothing in the cache: the decision and the packet line share one build, and the line is the one a direct question gives' {
        $f = New-T024Project
        try {
            $run = Invoke-T024Run -Root $f.Root
            $run.State.source_drift_count | Should -Be 1
            $run.Builds | Should -Be 1 -Because 'the second question is answered by the tree this process has just built'
            $run.Text.Contains((Get-SpecrewReviewCoverageLine -ProjectRoot $f.Root)) | Should -BeTrue
        }
        finally { Remove-Item -LiteralPath $f.Root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'a cached tree answers the decision only: the packet line builds its own and tells the truth the cache cannot see' {
        $f = New-T024Project
        try {
            # The cache's key holds a changed file's size and time, so the same length with the time put back is the one
            # change it cannot see.
            $late = Join-Path $f.Root 'src/app.ts'
            $reviewed = [IO.File]::ReadAllText($late); $when = [IO.File]::GetLastWriteTimeUtc($late)
            [IO.File]::WriteAllText($late, $reviewed.Replace('a = 1', 'a = 7')); [IO.File]::SetLastWriteTimeUtc($late, $when.AddSeconds(5))
            (Get-SpecrewReviewCoverageState -ProjectRoot $f.Root -AllowCache).source_drift_count | Should -Be 2
            [IO.File]::WriteAllText($late, $reviewed.Replace('a = 1', 'a = 9')); [IO.File]::SetLastWriteTimeUtc($late, $when.AddSeconds(5))
            $run = Invoke-T024Run -Root $f.Root
            $direct = Get-SpecrewReviewCoverageState -ProjectRoot $f.Root
            $run.State.current_tree | Should -Not -BeExactly $direct.current_tree -Because 'the decision was answered by the cache, which is what this case is about'
            $run.Builds | Should -Be 1 -Because 'the line does not take a cached answer'
            $run.Text.Contains((Get-SpecrewReviewCoverageLine -ProjectRoot $f.Root)) | Should -BeTrue
        }
        finally { Remove-Item -LiteralPath $f.Root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'the line takes an answer only on proof that its tree was built here' {
        $f = New-T024Project
        try {
            $built = Get-SpecrewReviewCoverageState -ProjectRoot $f.Root
            $line = Get-SpecrewReviewCoverageLine -ProjectRoot $f.Root
            $ask = { param($State) Start-BuildCount; try { $said = Get-SpecrewReviewCoverageLine -ProjectRoot $f.Root -CoverageState $State } finally { $n = Stop-BuildCount }; [pscustomobject]@{ Said = $said; Builds = $n } }
            $taken = & $ask $built
            $taken.Said | Should -BeExactly $line
            $taken.Builds | Should -Be 0
            # Each copy carries a wrong count, which the line may never repeat. 'no mark' is an engine older than the mark.
            foreach ($case in 'no mark', 'marked as not built here', 'the mark is a text', 'not available', 'nothing') {
                $copy = $built.PSObject.Copy(); $copy.source_drift_count = 99; $copy.source_drift = @('src/wrong.ts', 'src/wrong2.ts')
                switch ($case) {
                    'no mark' { $copy.PSObject.Properties.Remove('current_tree_built') }
                    'marked as not built here' { $copy.current_tree_built = $false }
                    'the mark is a text' { $copy.current_tree_built = 'false' }
                    'not available' { $copy.available = $false }
                    'nothing' { $copy = $null }
                }
                $r = & $ask $copy
                $r.Said | Should -BeExactly $line -Because $case
                $r.Builds | Should -Be 1 -Because $case
            }
        }
        finally { Remove-Item -LiteralPath $f.Root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'every packet line of the turn-end check is given the state the decision read' {
        $provider = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'extensions/specrew-speckit/scripts/specrew-conformance-provider.ps1') -Raw -Encoding UTF8
        $calls = @([regex]::Matches($provider, 'Get-SpecrewReviewCoverageLine -ProjectRoot \$projectRoot[^)]*') | ForEach-Object Value)
        $calls.Count | Should -Be 2
        foreach ($call in $calls) { $call | Should -Match ([regex]::Escape('-CoverageState $coverageDecisionState')) }
    }
}
