$ErrorActionPreference = 'Stop'

# Trace: T048 / FR-057, FR-060, FR-061, FR-063 / SC-020, SC-021.
Describe 'Synchronous review campaign orchestration through ports (T048)' {
    BeforeAll {
        $script:RepoRoot = (Resolve-Path "$PSScriptRoot/../../..").Path
        $script:OrchestratorPath = Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1'
        . $script:OrchestratorPath
        . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/review-claude-harness-port.ps1')

        function script:New-OrchestratorCandidate {
            param([string]$Run = 'run-one', [string]$Digest = 'digest-one', [string]$Completion = 'complete', [string]$Verdict = 'pass', [object[]]$Findings = @())
            [pscustomobject][ordered]@{ schema_version = '1.0'; run_id = $Run; target_digest = $Digest; completion = $Completion; verdict = $Verdict; summary = 'fixture review'; findings = @($Findings) }
        }
        function script:New-OrchestratorFinding {
            [pscustomobject][ordered]@{ local_id = 'local-1'; severity = 'major'; title = 'Bug'; description = 'Incorrect behavior'; location = 'src/app.ps1:1' }
        }
        function script:New-OrchestratorClock {
            $times = @(0..30 | ForEach-Object { ([DateTimeOffset]'2026-07-16T00:00:00Z').AddSeconds($_).ToString('o') })
            # A successful run reads the monotonic clock three times: the attempt's start, the invocation's start (E192), the end.
            return New-ReviewFixtureClockPort -UtcValues $times -MonotonicValues @(100, 100, 1100)
        }
        function script:Initialize-OrchestratorContext {
            param([Parameter(Mandatory)][string]$Root, [int]$Slots = 1)
            $store = Join-Path $Root 'store'; $staging = Join-Path $Root 'staging'; $snapshot = Join-Path $Root 'snapshot'
            New-Item -ItemType Directory -Path $snapshot -Force | Out-Null
            $prompt = Join-Path $Root 'prompt.md'; [IO.File]::WriteAllText($prompt, 'bounded prompt')
            $config = Join-Path $Root 'authority.json'; [IO.File]::WriteAllText($config, '{"schema_version":"1.0","mode":"campaign"}')
            $grant = [pscustomobject][ordered]@{ schema_version = '1.0'; fact_type = 'grant'; campaign_id = 'cmp-demo'; grant_id = 'grant-human'; slots = $Slots; authority_kind = 'human'; authorization_ref = 'human-verdict'; observed_at = '2026-07-16T00:00:00Z' }
            Add-ReviewCampaignGrantFact -StoreRoot $store -Fact $grant | Out-Null
            return [pscustomobject]@{ store = $store; staging = $staging; snapshot = $snapshot; prompt = $prompt; config = $config }
        }
        function script:Invoke-OrchestratorFixture {
            param(
                [Parameter(Mandatory)]$Context, [string]$Run = 'run-one', [string]$Reservation = 'res-one',
                [Parameter(Mandatory)]$Target, [Parameter(Mandatory)]$Harness, [Parameter(Mandatory)]$Runtime,
                [scriptblock]$ProgressSink, [int]$TimeoutSeconds = 900, $ClockPort
            )
            if ($null -eq $ClockPort) { $ClockPort = New-OrchestratorClock }
            return Invoke-ReviewCampaignRun -StoreRoot $Context.store -StagingRoot $Context.staging -CampaignId cmp-demo -RunId $Run -ReservationId $Reservation -TargetLineage lin-code -TargetPort $Target -HarnessPort $Harness -RuntimePort $Runtime -VerificationPort (New-ReviewFixtureVerificationPort) -ClockPort $ClockPort -PromptPath $Context.prompt -ProgressSink $ProgressSink -TimeoutSeconds $TimeoutSeconds -AuthorityConfigPath $Context.config
        }
        function script:New-OrchestratorGitRepo {
            param([string]$Path)
            New-Item -ItemType Directory -Path $Path -Force | Out-Null
            & git -C $Path init -q 2>&1 | Out-Null; & git -C $Path branch -m main 2>&1 | Out-Null
            [IO.File]::WriteAllText((Join-Path $Path 'app.txt'), 'v1')
            & git -C $Path -c user.name=orchestrator-test -c user.email=test@example.invalid add -A 2>&1 | Out-Null
            & git -C $Path -c user.name=orchestrator-test -c user.email=test@example.invalid commit -qm initial 2>&1 | Out-Null
        }
        function script:New-ClaudeFilePrimaryFixtureHarness {
            param(
                [Parameter(Mandatory)]$FileCandidate,
                [Parameter(Mandatory)][string]$Stdout
            )
            $promptPath = Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/reviewer-candidate-prompt.md'
            $candidateText = if ($FileCandidate -is [string]) { $FileCandidate } else { $FileCandidate | ConvertTo-Json -Depth 20 -Compress }
            $agentInvoker = {
                param($worktreePath, $prompt, $timeout)
                $match = [regex]::Match($prompt, '(?ms)Write the candidate directly to this exact path:\s*(?<path>[^\r\n]+)')
                if (-not $match.Success) { throw 'fixture-candidate-path-not-in-prompt' }
                [IO.File]::WriteAllText($match.Groups['path'].Value.Trim(), $candidateText, [Text.UTF8Encoding]::new($false))
                return [pscustomobject]@{
                    exit_code = 0; stdout = $Stdout; stderr = ''
                    telemetry = [pscustomobject]@{ timed_out = $false; containment = 'fixture'; containment_degraded_reason = $null }
                }
            }.GetNewClosure()
            return New-ReviewClaudeFilePrimaryHarnessPort -PromptTemplatePath $promptPath -TimeoutSeconds 900 -AgentInvoker $agentInvoker -AvailabilityProbe { $true }
        }
    }

    It 'suppresses campaign execution when the single authority seam is not in campaign mode' {
        $root = Join-Path $TestDrive 'suppressed'; $context = Initialize-OrchestratorContext -Root $root
        [IO.File]::WriteAllText($context.config, '{"schema_version":"1.0","mode":"legacy"}')
        $result = Invoke-OrchestratorFixture -Context $context -Target (New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one) -Harness (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate)) -Runtime (New-ReviewFixtureRuntimePort)
        $result.status | Should -Be 'suppressed'
        $result.invoked | Should -BeFalse
        @(Get-ReviewAuthorityCampaignFacts -StoreRoot $context.store -CampaignId cmp-demo -Kind reservations).Count | Should -Be 0
    }

    It 'composes a successful run with preflight-before-spend and informational progress' {
        $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'success')
        $events = [Collections.Generic.List[object]]::new(); $sink = { param($event) $events.Add($event) | Out-Null }.GetNewClosure()
        $result = Invoke-OrchestratorFixture -Context $context -Target (New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one) -Harness (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate)) -Runtime (New-ReviewFixtureRuntimePort) -ProgressSink $sink
        $result.status | Should -Be 'terminal' -Because $result.reason
        $result.invoked | Should -BeTrue
        $result.result.can_approve_current | Should -BeTrue
        $result.result.duration_ms | Should -Be 1000
        $result.result.started_at | Should -Match '^2026-07-16T'
        @(Get-ReviewAuthorityCampaignFacts -StoreRoot $context.store -CampaignId cmp-demo -Kind spend).Count | Should -Be 1
        @(Get-ReviewAuthorityCampaignFacts -StoreRoot $context.store -CampaignId cmp-demo -Kind releases).Count | Should -Be 0
        # Feature 203 T008 (DRIFT-052 item 5; maintainer classification 2026-11-09, class A): a round within the budget records
        # no pause - the per-round pause is gone (FR-006, FR-010). What the next launch reads is the loop state: the last
        # round that collected a review, on this digest, with nothing open, so a launch on the same files is refused with
        # review-tree-unchanged (proven at the public layer in tests/unit/review-loop-stops.Tests.ps1).
        # DRIFT-199-I002-018's half still holds: whatever a terminal round records, the next launch must be able to read.
        [bool]$result.pause.recorded | Should -BeFalse -Because 'a round within the budget owes the human no answer'
        Test-Path -LiteralPath (Join-Path $context.store 'campaigns/cmp-demo/runs/run-one/pending-pause.json') | Should -BeFalse -Because 'no per-round pause is written'
        (Get-ReviewCampaignPendingPause -StoreRoot $context.store -CampaignId cmp-demo) | Should -BeNullOrEmpty
        $loop = Get-ReviewCampaignLoopState -StoreRoot $context.store -CampaignId cmp-demo
        [string]$loop.last_spent_run_id | Should -BeExactly 'run-one' -Because 'the round collected a complete review, so it counts'
        [string]$loop.last_spent_digest | Should -BeExactly 'digest-one' -Because 'the next launch compares the files against this digest'
        [bool]$loop.ended_clean | Should -BeTrue -Because 'nothing is open after a pass'
        @($events).Count | Should -BeGreaterThan 2
        @($events | Where-Object { $_.authority }).Count | Should -Be 0
        @($events | Where-Object { $null -ne $_.validated_finding_count -and $_.stage -ne 'terminal' }).Count | Should -Be 0
    }

    # Feature 207 E192: the stored duration is paired with started_at, the invocation time, and its ceiling is sized for the
    # invocation, its grace and the controller's overhead. A preflight of nearly two hours followed by a ten-minute review
    # measured 7,882 s from the attempt's start and the finished review could not be stored. The monotonic reads in a
    # successful run are: the attempt's start, the invocation's start, the end.
    It 'stores a finished review after a long preflight: the duration measures the invocation, as started_at does (E192)' {
        $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'e192-long-preflight')
        $times = @(0..30 | ForEach-Object { ([DateTimeOffset]'2026-07-16T00:00:00Z').AddSeconds($_).ToString('o') })
        $clock = New-ReviewFixtureClockPort -UtcValues $times -MonotonicValues @(0, 7000000, 7600000)
        $result = Invoke-OrchestratorFixture -Context $context -ClockPort $clock -Target (New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one) -Harness (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate)) -Runtime (New-ReviewFixtureRuntimePort)
        $result.status | Should -Be 'terminal' -Because $result.reason
        $result.result.duration_ms | Should -Be 600000 -Because 'the 7,000 s preflight is not part of the interval that started_at opens'
        $recovery = Get-Content -Raw -LiteralPath (Join-Path $context.store 'campaigns/cmp-demo/runs/run-one/recovery.json') | ConvertFrom-Json
        [long]$recovery.invocation_started_monotonic_ms | Should -Be 7000000 -Because 'the recovery fact names the invocation start, the same one the result uses'
    }

    # Feature 207 E215 (the reviewer session's ruling, 18:1x local, 24 Dec): an invoked run never ends without a terminal
    # record. Round 12 was invoked, the laptop slept, and the monotonic clock (which counts sleep) measured about 10,004 s
    # against the 7,330 s ceiling: the ingest refused duration_ms, specrew-review.ps1 exited with an engine error line, and
    # the run was left with no result, its claim held and its slot spent, so the next launch was claim-contended until a
    # manual reconcile. The E195 rule stays: an over-bound invoked result is never accepted as a review, even a complete
    # pass. The run is closed as the reconciler closes one: non-approving, duration 0 marked unmeasurable, claim retired.
    It 'closes an invocation that outlived its duration bound with a stored non-approving result, and the next launch is not claim-contended (E215)' {
        $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'e215-over-bound') -Slots 2
        $times = @(0..30 | ForEach-Object { ([DateTimeOffset]'2026-07-16T00:00:00Z').AddSeconds($_).ToString('o') })
        $ceiling = [long](Get-ReviewAuthorityTimingLimits).max_duration_ms
        # The clock jumps past the bound between the invocation's start and its end, as a machine that slept would.
        $clock = New-ReviewFixtureClockPort -UtcValues $times -MonotonicValues @(0, 100, (100 + $ceiling + 1))
        $result = $null
        { $script:e215Result = Invoke-OrchestratorFixture -Context $context -ClockPort $clock -Target (New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one) -Harness (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate)) -Runtime (New-ReviewFixtureRuntimePort) } |
            Should -Not -Throw -Because 'an invoked run never ends without a terminal record'
        $result = $script:e215Result
        $result.status | Should -Be 'terminal' -Because $result.reason
        $result.invoked | Should -BeTrue
        $stored = Get-Content -Raw -LiteralPath (Join-Path $context.store 'campaigns/cmp-demo/runs/run-one/result.json') | ConvertFrom-Json
        [long]$stored.duration_ms | Should -Be 0 -Because 'an interval beyond the bound is not a measurement (Resolve-ReviewAuthorityMeasuredDuration)'
        [string]$stored.failure_reason | Should -Match 'duration-unmeasurable' -Because 'the stored reason marks the duration as not measured, as E195 does'
        [string]$stored.failure_reason | Should -Match 'time bound'
        [bool]$stored.can_approve_current | Should -BeFalse -Because 'an over-bound invoked result is never accepted as a review, even a complete pass (E195)'
        [string]$stored.completion | Should -Not -Be 'complete'
        [string]$stored.verdict | Should -Be 'incomplete'
        [bool]$stored.review_collected | Should -BeFalse -Because 'the round is not charged and its answers close nothing'
        (Test-ReviewResultSpendsRound -Result $stored) | Should -BeFalse
        [string]$result.duration_bound_note | Should -Match 'time bound' -Because 'the person is told what happened in plain words'
        [string]$result.duration_bound_note | Should -Match 'next review round can launch'
        @(Get-ReviewAuthorityCampaignFacts -StoreRoot $context.store -CampaignId cmp-demo -Kind spend).Count | Should -Be 1 -Because 'the slot was spent when the reviewer was invoked'
        (Get-ReviewAuthorityActiveClaim -Facts @(Get-ReviewAuthorityClaimFacts -StoreRoot $context.store -CampaignId cmp-demo -TargetLineage lin-code)) | Should -BeNullOrEmpty -Because 'the claim is retired with the run'

        $snapshotTwo = Join-Path $TestDrive 'e215-over-bound/snapshot-two'; New-Item -ItemType Directory -Path $snapshotTwo -Force | Out-Null
        $next = Invoke-OrchestratorFixture -Context $context -Run 'run-two' -Reservation 'res-two' -Target (New-ReviewFixtureTargetPort -SnapshotPath $snapshotTwo -TargetDigest digest-two) -Harness (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate -Run 'run-two' -Digest 'digest-two')) -Runtime (New-ReviewFixtureRuntimePort)
        [string]$next.reason | Should -Not -Match 'claim' -Because 'the next launch is not claim-contended'
        $next.status | Should -Be 'terminal' -Because $next.reason
        $next.result.can_approve_current | Should -BeTrue
    }

    It 'carries the duration-bound note to the person: the command keeps it and the review command renders it (E215)' {
        $orchestratorText = Get-Content -Raw -LiteralPath $script:OrchestratorPath
        $commandStart = $orchestratorText.IndexOf('function Invoke-ReviewCampaignCommand')
        $commandStart | Should -BeGreaterThan -1
        $commandEnd = $orchestratorText.IndexOf("`nfunction ", $commandStart + 10)
        $orchestratorText.Substring($commandStart, $commandEnd - $commandStart) | Should -Match 'duration_bound_note' -Because 'the projection to the review command keeps the note'
        $cliText = Get-Content -Raw -LiteralPath (Join-Path $script:RepoRoot 'scripts/specrew-review.ps1')
        $cliText | Should -Match 'duration_bound_note' -Because 'the review command shows the note where the person is standing'
    }

    # Feature 207 E195: a result whose reviewer never started (preflight-failed, claim-contended, launch-failed) measures
    # the attempt, and the preflight alone runs every suite in the verification plan. Validated against the invocation
    # ceiling, a two-and-a-half-hour preflight failure could not be stored at all. These results are validated against one
    # absolute 24-hour bound; a duration beyond it, or negative, is not a measurement and is stored as 0, marked. The
    # monotonic reads in a preflight failure are: the attempt's start, the end.
    It 'stores a preflight failure after a two-and-a-half-hour preflight with its real duration, and it reads back valid (E195)' {
        $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'e195-long-preflight-failure')
        $clock = New-ReviewFixtureClockPort -UtcValues @('2026-07-16T00:00:00Z', '2026-07-16T02:30:00Z') -MonotonicValues @(0, 9000000)
        $result = Invoke-OrchestratorFixture -Context $context -ClockPort $clock -Target (New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one) -Harness (New-ReviewFixtureHarnessPort -PreflightPass $false) -Runtime (New-ReviewFixtureRuntimePort)
        $result.invoked | Should -BeFalse
        $result.result.runtime_outcome | Should -Be 'preflight-failed'
        $result.result.duration_ms | Should -Be 9000000 -Because 'a measured 9,000 s preflight is stored as measured'
        $result.result.failure_reason | Should -Be $result.reason -Because 'a measurable duration adds nothing to the reason'
        $stored = Get-Content -Raw -LiteralPath $result.result_path | ConvertFrom-Json
        $readBack = Test-ReviewAuthorityContractObject -ContractName ReviewResult -InputObject $stored
        $readBack.valid | Should -BeTrue -Because (@($readBack.errors) -join '; ')
    }

    It 'stores a pre-invocation duration beyond 24 hours, or negative, as 0 marked duration-unmeasurable (E195)' {
        foreach ($case in @(@{ name = 'beyond'; mono = @(0, 90000000) }, @{ name = 'negative'; mono = @(5000, 1000) })) {
            $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive ('e195-unmeasurable-' + $case.name))
            $clock = New-ReviewFixtureClockPort -UtcValues @('2026-07-16T00:00:00Z', '2026-07-17T01:00:00Z') -MonotonicValues $case.mono
            $result = Invoke-OrchestratorFixture -Context $context -ClockPort $clock -Target (New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one) -Harness (New-ReviewFixtureHarnessPort -PreflightPass $false) -Runtime (New-ReviewFixtureRuntimePort)
            $result.result.runtime_outcome | Should -Be 'preflight-failed' -Because $case.name
            $result.result.duration_ms | Should -Be 0 -Because "the $($case.name) interval is not a measurement"
            $result.result.failure_reason | Should -Be ($result.reason + '; duration-unmeasurable') -Because $case.name
            $readBack = Test-ReviewAuthorityContractObject -ContractName ReviewResult -InputObject (Get-Content -Raw -LiteralPath $result.result_path | ConvertFrom-Json)
            $readBack.valid | Should -BeTrue -Because (@($readBack.errors) -join '; ')
        }
    }

    It 'recovers an unclosed run with the invocation interval, not the attempt interval (E192)' {
        $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'e192-recovery')
        $times = @(0..30 | ForEach-Object { ([DateTimeOffset]'2026-07-16T00:00:00Z').AddSeconds($_).ToString('o') })
        $clock = New-ReviewFixtureClockPort -UtcValues $times -MonotonicValues @(0, 7000000, 7100000)
        $target = New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one
        $result = Invoke-OrchestratorFixture -Context $context -ClockPort $clock -Target $target -Harness (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate)) -Runtime (New-ReviewFixtureRuntimePort -Outcome abandoned -TerminationVerified $false -Containment unknown -FailureReason 'fixture controller crash')
        $result.status | Should -Be 'awaiting-termination-verification'
        # Ten minutes by both clocks (207 round 14): a recovery whose clocks disagree is not a measurement.
        $invokedAt = [DateTimeOffset](Get-Content -Raw -LiteralPath (Join-Path $context.store 'campaigns/cmp-demo/runs/run-one/recovery.json') | ConvertFrom-Json).invocation_started_at
        $recoveryClock = New-ReviewFixtureClockPort -UtcValues @($invokedAt.AddMilliseconds(600000).ToUniversalTime().ToString('o')) -MonotonicValues @(7600000)
        $recovered = Invoke-ReviewRunReconciliation -StoreRoot $context.store -CampaignId cmp-demo -RunId run-one -TargetLineage lin-code `
            -TargetPort $target -RuntimePort (New-ReviewFixtureRuntimePort) -ClockPort $recoveryClock
        $recovered.status | Should -Be 'terminal'
        $recovered.result.duration_ms | Should -Be 600000 -Because 'the reconciler measures from the invocation start the recovery fact records'
    }

    It 'contains output-producing progress renderers across the real orchestration call path' {
        $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'outputting-progress-renderer')
        $outputtingSink = { param($event) 'renderer-pipeline-sentinel' }
        $pipelineResult = @(Invoke-OrchestratorFixture -Context $context `
            -Target (New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one) `
            -Harness (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate)) `
            -Runtime (New-ReviewFixtureRuntimePort) -ProgressSink $outputtingSink)

        $pipelineResult.Count | Should -Be 1 -Because 'renderer output must not join the runtime result pipeline'
        $pipelineResult[0].status | Should -Be 'terminal' -Because $pipelineResult[0].reason
        $pipelineResult[0].result.can_approve_current | Should -BeTrue
    }

    It 'models production callback-output containment in the fixture runtime port' {
        $runtime = New-ReviewFixtureRuntimePort
        $harness = [pscustomobject]@{
            invoke = { param($invocation, $environment) [pscustomobject]@{ output_activity = $false } }
        }
        $runtimeOutput = @(& $runtime.invoke $harness ([pscustomobject]@{}) { 'fixture-runtime-start-sentinel' } @{} { param($sample) 'fixture-runtime-progress-sentinel' })

        $runtimeOutput.Count | Should -Be 1 -Because 'the fixture must model the production runtime callback-discard boundaries'
        $runtimeOutput[0].runtime_outcome | Should -Be 'completed'
    }

    It 'warns about a duplicate target-harness-contract before a separately authorized rerun spends' {
        $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'duplicate-warning') -Slots 2
        $target = New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one
        $first = Invoke-OrchestratorFixture -Context $context -Run run-one -Reservation res-one -Target $target `
            -Harness (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate -Run run-one)) -Runtime (New-ReviewFixtureRuntimePort)
        $first.status | Should -Be 'terminal'

        $events = [Collections.Generic.List[object]]::new(); $sink = { param($event) $events.Add($event) | Out-Null }.GetNewClosure()
        $second = Invoke-OrchestratorFixture -Context $context -Run run-two -Reservation res-two -Target $target `
            -Harness (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate -Run run-two)) -Runtime (New-ReviewFixtureRuntimePort) -ProgressSink $sink
        $second.status | Should -Be 'terminal' -Because $second.reason

        $stages = @($events | ForEach-Object { [string]$_.stage })
        $warningIndex = [array]::IndexOf($stages, 'duplicate-warning')
        $runningIndex = [array]::IndexOf($stages, 'running')
        $warningIndex | Should -BeGreaterThan -1
        $runningIndex | Should -BeGreaterThan $warningIndex
        @($events | Where-Object { [string]$_.stage -ceq 'duplicate-warning' -and $_.authority }).Count | Should -Be 0
        @(Get-ReviewAuthorityCampaignFacts -StoreRoot $context.store -CampaignId cmp-demo -Kind spend).Count | Should -Be 2
    }

    It 'accepts the shared invocation-timeout ceiling and rejects a value above it before reservation' {
        $limits = Get-ReviewAuthorityTimingLimits
        $atMax = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'timeout-at-max')
        $accepted = Invoke-OrchestratorFixture -Context $atMax -Target (New-ReviewFixtureTargetPort -SnapshotPath $atMax.snapshot -TargetDigest digest-one) -Harness (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate)) -Runtime (New-ReviewFixtureRuntimePort) -TimeoutSeconds $limits.max_invocation_timeout_seconds
        $accepted.status | Should -Be 'terminal' -Because $accepted.reason

        $aboveMax = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'timeout-above-max')
        { Invoke-OrchestratorFixture -Context $aboveMax -Target (New-ReviewFixtureTargetPort -SnapshotPath $aboveMax.snapshot -TargetDigest digest-one) -Harness (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate)) -Runtime (New-ReviewFixtureRuntimePort) -TimeoutSeconds ($limits.max_invocation_timeout_seconds + 1) } | Should -Throw -ExpectedMessage '*TimeoutSeconds must be between 1 and 7200*'
        @(Get-ReviewAuthorityCampaignFacts -StoreRoot $aboveMax.store -CampaignId cmp-demo -Kind reservations).Count | Should -Be 0
    }

    It 'runs the production Git target through the same synchronous contract' {
        $root = Join-Path $TestDrive 'git-flow'; $context = Initialize-OrchestratorContext -Root $root
        $origin = Join-Path $root 'origin'; $external = Join-Path $root 'external'
        New-OrchestratorGitRepo -Path $origin
        [IO.File]::WriteAllText((Join-Path $origin 'app.txt'), 'dirty-v2')
        $evidence = Get-GitReviewTargetOriginEvidence -OriginRepo $origin
        $candidate = New-OrchestratorCandidate -Digest $evidence.reviewed_state_digest
        $headBefore = $evidence.origin_head
        $result = Invoke-OrchestratorFixture -Context $context -Target (New-GitReviewTargetPort -OriginRepo $origin -ExternalRoot $external) -Harness (New-ReviewFixtureHarnessPort -Candidate $candidate) -Runtime (New-ReviewFixtureRuntimePort)
        $result.status | Should -Be 'terminal' -Because $result.reason
        $result.result.target_digest | Should -Be $evidence.reviewed_state_digest
        $result.result.currentness | Should -Be 'current'
        (Get-GitReviewTargetOriginEvidence -OriginRepo $origin).origin_head | Should -Be $headBefore
        (Get-Content -LiteralPath (Join-Path $origin 'app.txt') -Raw) | Should -Be 'dirty-v2'
        @(& git -C $origin worktree list --porcelain | Select-String 'review-target-run-one').Count | Should -Be 0 -Because 'the synchronous run disposes its external worktree before return'
    }

    It 'fails preflight and launch before spend, releasing allowance without invoking a provider' {
        $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'preflight-launch') -Slots 3
        $target = New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one
        $preflight = Invoke-OrchestratorFixture -Context $context -Run run-one -Reservation res-one -Target $target -Harness (New-ReviewFixtureHarnessPort -PreflightPass $false) -Runtime (New-ReviewFixtureRuntimePort)
        $preflight.invoked | Should -BeFalse
        $preflight.result.runtime_outcome | Should -Be 'preflight-failed'
        Test-Path -LiteralPath $preflight.result_path -PathType Leaf | Should -BeTrue
        Test-Path -LiteralPath $preflight.report_path -PathType Leaf | Should -BeTrue

        $runtimePreflight = Invoke-OrchestratorFixture -Context $context -Run run-two -Reservation res-two -Target $target -Harness (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate -Run run-two)) -Runtime (New-ReviewFixtureRuntimePort -PreflightPass $false)
        $runtimePreflight.invoked | Should -BeFalse
        $runtimePreflight.reason | Should -Be 'preflight-failed:runtime'
        Test-Path -LiteralPath $runtimePreflight.report_path -PathType Leaf | Should -BeTrue

        $launch = Invoke-OrchestratorFixture -Context $context -Run run-three -Reservation res-three -Target $target -Harness (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate -Run run-three)) -Runtime (New-ReviewFixtureRuntimePort -Outcome launch-failed)
        $launch.invoked | Should -BeFalse
        $launch.result.runtime_outcome | Should -Be 'launch-failed'
        Test-Path -LiteralPath $launch.report_path -PathType Leaf | Should -BeTrue
        @(Get-ReviewAuthorityCampaignFacts -StoreRoot $context.store -CampaignId cmp-demo -Kind spend).Count | Should -Be 0
        @(Get-ReviewAuthorityCampaignFacts -StoreRoot $context.store -CampaignId cmp-demo -Kind releases).Count | Should -Be 3
    }

    It 'stops before harness or runtime preflight when OS target protection is unavailable' {
        $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'target-protection-preflight')
        $target = New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one
        $target.protect = { param($snapshot, $candidatePath) [pscustomobject]@{ ok = $false; reason = 'fixture-protection-refused'; lease = $null } }
        $harnessCalls = 0; $runtimeCalls = 0
        $harness = New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate)
        $runtime = New-ReviewFixtureRuntimePort
        $harness.preflight = { param($invocation) $harnessCalls++; [pscustomobject]@{ ok = $true; reason = 'must-not-reach' } }.GetNewClosure()
        $runtime.preflight = { param($invocation) $runtimeCalls++; [pscustomobject]@{ ok = $true; reason = 'must-not-reach' } }.GetNewClosure()

        $result = Invoke-OrchestratorFixture -Context $context -Target $target -Harness $harness -Runtime $runtime

        $result.invoked | Should -BeFalse
        $result.reason | Should -Be 'preflight-failed:harness,runtime,target_protection:fixture-protection-refused'
        $harnessCalls | Should -Be 0
        $runtimeCalls | Should -Be 0
        @(Get-ReviewAuthorityCampaignFacts -StoreRoot $context.store -CampaignId cmp-demo -Kind spend).Count | Should -Be 0
    }

    It 'bounds a long target preflight exception, releases allowance, and publishes the failure' {
        $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'long-preflight')
        $longTarget = [pscustomobject]@{
            prepare = { param($runId) throw ('target materialization failed: ' + ('x' * 4000)) }
            currentness = { param($snapshot) throw 'unreachable' }
            integrity = { param($snapshot) throw 'unreachable' }
            dispose = { param($snapshot) $null }
        }
        $result = Invoke-OrchestratorFixture -Context $context -Target $longTarget -Harness (New-ReviewFixtureHarnessPort) -Runtime (New-ReviewFixtureRuntimePort)
        $result.status | Should -Be 'failed'
        $result.invoked | Should -BeFalse
        $result.result.runtime_outcome | Should -Be 'preflight-failed'
        Test-Path -LiteralPath $result.report_path -PathType Leaf | Should -BeTrue
        $result.result.failure_reason.Length | Should -Be 2000
        $result.result.failure_reason | Should -Match '\.\.\.\[truncated\]$'
        $release = @(Get-ReviewAuthorityCampaignFacts -StoreRoot $context.store -CampaignId cmp-demo -Kind releases)
        $release.Count | Should -Be 1
        $release[0].reason.Length | Should -Be 512
        @(Get-ReviewAuthorityCampaignFacts -StoreRoot $context.store -CampaignId cmp-demo -Kind spend).Count | Should -Be 0
    }

    It 'classifies a losing active-claim race truthfully before spend' {
        $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'claim-contention')
        Request-ReviewAuthorityClaim -StoreRoot $context.store -CampaignId cmp-demo -RunId run-other -TargetLineage lin-code -ObservedAt '2026-07-16T00:00:00Z' | Out-Null
        $result = Invoke-OrchestratorFixture -Context $context -Target (New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one) -Harness (New-ReviewFixtureHarnessPort) -Runtime (New-ReviewFixtureRuntimePort)
        $result.status | Should -Be 'not-started'
        $result.invoked | Should -BeFalse
        $result.result.runtime_outcome | Should -Be 'claim-contended'
        $result.result.failure_reason | Should -Be 'claim-not-acquired:active-claim'
        @(Get-ReviewAuthorityCampaignFacts -StoreRoot $context.store -CampaignId cmp-demo -Kind spend).Count | Should -Be 0
        @(Get-ReviewAuthorityCampaignFacts -StoreRoot $context.store -CampaignId cmp-demo -Kind releases).Count | Should -Be 1
    }

    It 'publishes invalid output once without a hidden provider retry' {
        $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'invalid')
        $result = Invoke-OrchestratorFixture -Context $context -Target (New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one) -Harness (New-ReviewFixtureHarnessPort -RawCandidate 'not-json') -Runtime (New-ReviewFixtureRuntimePort)
        $result.status | Should -Be 'terminal' -Because $result.reason
        $result.result.runtime_outcome | Should -Be 'invalid-output'
        $result.result.can_approve_current | Should -BeFalse
        @(Get-ReviewAuthorityCampaignFacts -StoreRoot $context.store -CampaignId cmp-demo -Kind spend).Count | Should -Be 1
        @(Get-ChildItem -LiteralPath (Join-Path $context.store 'campaigns/cmp-demo/runs') -Directory).Count | Should -Be 1
    }

    It 'rejects a prose-wrapped candidate file even when Claude stdout contains valid raw JSON' {
        $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'claude-file-prose')
        $candidate = New-OrchestratorCandidate
        $rawJson = $candidate | ConvertTo-Json -Depth 20 -Compress
        $harness = New-ClaudeFilePrimaryFixtureHarness -FileCandidate ("All checks are complete.`n`n" + $rawJson) -Stdout $rawJson
        $result = Invoke-OrchestratorFixture -Context $context -Target (New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one) -Harness $harness -Runtime (New-ReviewFixtureRuntimePort)

        $result.status | Should -Be 'terminal'
        $result.result.runtime_outcome | Should -Be 'invalid-output'
        $result.result.validation | Should -Be 'invalid'
        $result.result.can_approve_current | Should -BeFalse
        $result.result.findings.Count | Should -Be 0
    }

    It 'accepts file-primary raw JSON while ignoring prose-wrapped Claude stdout for authority' {
        $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'claude-file-raw')
        $candidate = New-OrchestratorCandidate
        $stdout = "All checks are complete.`n`n" + ($candidate | ConvertTo-Json -Depth 20 -Compress)
        $harness = New-ClaudeFilePrimaryFixtureHarness -FileCandidate $candidate -Stdout $stdout
        $result = Invoke-OrchestratorFixture -Context $context -Target (New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one) -Harness $harness -Runtime (New-ReviewFixtureRuntimePort)

        $result.status | Should -Be 'terminal' -Because $result.reason
        $result.result.runtime_outcome | Should -Be 'completed'
        $result.result.validation | Should -Be 'valid'
        $result.result.verdict | Should -Be 'pass'
        $result.result.can_approve_current | Should -BeTrue
    }

    It 'publishes bounded changed-path evidence when snapshot integrity fails' {
        $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'integrity-path-evidence')
        $target = New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one `
            -IntegrityPass $false -IntegrityChangedPaths @('.claude/settings.local.json')
        $result = Invoke-OrchestratorFixture -Context $context -Target $target `
            -Harness (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate)) -Runtime (New-ReviewFixtureRuntimePort)

        $result.status | Should -Be 'terminal'
        $result.result.runtime_outcome | Should -Be 'containment-violated'
        $result.result.containment | Should -Be 'violated'
        $result.result.failure_reason | Should -Be 'target-integrity-failed:snapshot-tampered:.claude/settings.local.json'
        $result.result.can_approve_current | Should -BeFalse
    }

    It 'publishes verified timeout partials, moved results, and a visible complete rerun under new run IDs' {
        $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'rerun') -Slots 2
        $target = New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one
        $partialCandidate = New-OrchestratorCandidate -Run run-one -Completion partial -Verdict incomplete -Findings @((New-OrchestratorFinding))
        $partialEvents = [Collections.Generic.List[object]]::new(); $partialSink = { param($event) $partialEvents.Add($event) | Out-Null }.GetNewClosure()
        $partial = Invoke-OrchestratorFixture -Context $context -Run run-one -Reservation res-one -Target $target -Harness (New-ReviewFixtureHarnessPort -Candidate $partialCandidate) -Runtime (New-ReviewFixtureRuntimePort -Outcome timed-out -TerminationVerified $true -FailureReason 'timed out after verified kill') -ProgressSink $partialSink
        $partial.result.runtime_outcome | Should -Be 'timed-out'
        $partial.result.completion | Should -Be 'partial'
        $partial.result.findings.Count | Should -Be 1
        @($partialEvents | Where-Object { $null -ne $_.validated_finding_count }).Count | Should -Be 0 -Because 'a valid partial is useful evidence, but not a complete finding-count checkpoint'

        $allowance = Get-ReviewCampaignAllowanceState -CampaignId cmp-demo -Grants @(Get-ReviewAuthorityCampaignFacts -StoreRoot $context.store -CampaignId cmp-demo -Kind grants) -Reservations @(Get-ReviewAuthorityCampaignFacts -StoreRoot $context.store -CampaignId cmp-demo -Kind reservations) -Spends @(Get-ReviewAuthorityCampaignFacts -StoreRoot $context.store -CampaignId cmp-demo -Kind spend) -Releases @(Get-ReviewAuthorityCampaignFacts -StoreRoot $context.store -CampaignId cmp-demo -Kind releases)
        (Resolve-ReviewRerunDecision -PriorResult $partial.result -ProposedRunId run-two -ExistingRunIds @('run-one') -HasAvailableSlot ($allowance.available.Count -gt 0)).action | Should -Be 'launch-visible-rerun'

        $completeEvents = [Collections.Generic.List[object]]::new(); $completeSink = { param($event) $completeEvents.Add($event) | Out-Null }.GetNewClosure()
        $complete = Invoke-OrchestratorFixture -Context $context -Run run-two -Reservation res-two -Target $target -Harness (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate -Run run-two)) -Runtime (New-ReviewFixtureRuntimePort) -ProgressSink $completeSink
        $complete.result.can_approve_current | Should -BeTrue
        @($completeEvents | Where-Object { [string]$_.stage -ceq 'terminal' })[0].validated_finding_count | Should -Be 0
        @(Get-ReviewAuthorityCampaignFacts -StoreRoot $context.store -CampaignId cmp-demo -Kind spend).Count | Should -Be 2
        (Resolve-ReviewCampaignSelectedResult -TargetDigest digest-one -OrderedRunIds @('run-one', 'run-two') -Results @($partial.result, $complete.result)).selected_run_id | Should -Be 'run-two'

        $movedContext = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'moved')
        $moved = Invoke-OrchestratorFixture -Context $movedContext -Target (New-ReviewFixtureTargetPort -SnapshotPath $movedContext.snapshot -TargetDigest digest-one -Currentness snapshot-moved) -Harness (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate -Verdict findings -Findings @((New-OrchestratorFinding)))) -Runtime (New-ReviewFixtureRuntimePort)
        $moved.result.currentness | Should -Be 'snapshot-moved'
        $moved.result.can_approve_current | Should -BeFalse
        $moved.result.findings[0].relevance | Should -Be 'snapshot-moved'
    }

    # Feature 207 round 13 (finding-2370a0ff933d4267): the over-bound rule held only on the live path. A run that outlived its
    # bound and exited without verified termination was closed later by --reconcile-run, which normalized the interval to 0
    # and ingested its complete candidate: review_collected true, and its resolved answers closed an earlier finding. One
    # helper now decides the outside-bound handling for both paths.
    It 'reconciles an over-bound run as the live path closes one: no review collected, and its answers close nothing (E215, round 13)' {
        foreach ($case in @(@{ name = 'over-bound'; over = $true }, @{ name = 'within-bound'; over = $false })) {
            $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive ('r13-reconcile-' + $case.name)) -Slots 2
            $finding = [pscustomobject][ordered]@{ local_id = 'local-1'; severity = 'major'; title = 'Bug'; description = 'Get-Answer reads the store. Failure scenario: when the store is empty, the lookup throws instead of returning null.'; location = 'src/app.ps1:1' }
            $first = Invoke-OrchestratorFixture -Context $context -Target (New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one) -Harness (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate -Verdict findings -Findings @($finding))) -Runtime (New-ReviewFixtureRuntimePort)
            $first.status | Should -Be 'terminal' -Because $first.reason
            $open = @(Get-ReviewCampaignOpenFindings -StoreRoot $context.store -CampaignId cmp-demo)
            $open.Count | Should -Be 1
            $openId = [string]$open[0].finding_id

            $snapshotTwo = Join-Path $TestDrive ('r13-reconcile-' + $case.name + '/snapshot-two'); New-Item -ItemType Directory -Path $snapshotTwo -Force | Out-Null
            $targetTwo = New-ReviewFixtureTargetPort -SnapshotPath $snapshotTwo -TargetDigest digest-two
            $candidate = New-OrchestratorCandidate -Run 'run-two' -Digest 'digest-two'
            $candidate | Add-Member -NotePropertyName finding_resolutions -NotePropertyValue @([pscustomobject][ordered]@{ finding_id = $openId; status = 'resolved' })
            $times = @(0..30 | ForEach-Object { ([DateTimeOffset]'2026-07-16T01:00:00Z').AddSeconds($_).ToString('o') })
            $crash = Invoke-OrchestratorFixture -Context $context -Run 'run-two' -Reservation 'res-two' -ClockPort (New-ReviewFixtureClockPort -UtcValues $times -MonotonicValues @(0, 100, 200)) -Target $targetTwo -Harness (New-ReviewFixtureHarnessPort -Candidate $candidate) -Runtime (New-ReviewFixtureRuntimePort -Outcome abandoned -TerminationVerified $false -Containment unknown -FailureReason 'fixture controller crash')
            $crash.status | Should -Be 'awaiting-termination-verification' -Because $case.name

            $ceiling = [long](Get-ReviewAuthorityTimingLimits).max_duration_ms
            $recoveryMono = if ($case.over) { 100 + $ceiling + 1 } else { 100 + 600000 }
            # The two clocks agree here (207 round 14), so only the bound decides.
            $invokedAt = [DateTimeOffset](Get-Content -Raw -LiteralPath (Join-Path $context.store 'campaigns/cmp-demo/runs/run-two/recovery.json') | ConvertFrom-Json).invocation_started_at
            $recoveryUtc = $invokedAt.AddMilliseconds($recoveryMono - 100).ToUniversalTime().ToString('o')
            $recovered = Invoke-ReviewRunReconciliation -StoreRoot $context.store -CampaignId cmp-demo -RunId run-two -TargetLineage lin-code `
                -TargetPort $targetTwo -RuntimePort (New-ReviewFixtureRuntimePort) -ClockPort (New-ReviewFixtureClockPort -UtcValues @($recoveryUtc) -MonotonicValues @($recoveryMono))
            $recovered.status | Should -Be 'terminal' -Because $case.name
            $stored = Get-Content -Raw -LiteralPath (Join-Path $context.store 'campaigns/cmp-demo/runs/run-two/result.json') | ConvertFrom-Json
            [bool]$stored.can_approve_current | Should -BeFalse -Because "a reconciled run is abandoned ($($case.name))"
            if ($case.over) {
                [bool]$stored.review_collected | Should -BeFalse -Because 'an over-bound run collects no review, on either path'
                (Test-ReviewResultSpendsRound -Result $stored) | Should -BeFalse
                [long]$stored.duration_ms | Should -Be 0
                [string]$stored.failure_reason | Should -Match 'duration-unmeasurable'
                [string]$stored.failure_reason | Should -Match 'time bound' -Because 'the reconciled record says what the live path says'
                [string]$stored.failure_reason | Should -Match 'restart-reconciliation' -Because 'the reconciler keeps its own reason beside it'
                [string]$recovered.duration_bound_note | Should -Match 'next review round can launch' -Because 'the person is told, as on the live path'
                @(Get-ReviewCampaignOpenFindings -StoreRoot $context.store -CampaignId cmp-demo | ForEach-Object { [string]$_.finding_id }) | Should -Be @($openId) -Because 'an over-bound run''s resolved answer closes nothing'
                @(Get-ReviewReconciliationLines -Reconciled $recovered -CampaignId cmp-demo -RunId run-two) -join "`n" | Should -Match 'time bound' -Because 'the reconcile command prints the note'
            }
            else {
                [bool]$stored.review_collected | Should -BeTrue -Because 'a within-bound reconcile is unchanged: a complete review written before the crash is collected'
                [long]$stored.duration_ms | Should -Be 600000
                [string]$stored.failure_reason | Should -Not -Match 'duration-unmeasurable'
                [string]$recovered.duration_bound_note | Should -BeNullOrEmpty
                @(Get-ReviewCampaignOpenFindings -StoreRoot $context.store -CampaignId cmp-demo).Count | Should -Be 0 -Because 'a within-bound reconcile still lets the resolved answer close the finding on moved files'
            }
        }
    }

    # Feature 207 round 14 (finding-83b48d8d4beb3719): the reconciler subtracted the uptime saved at the invocation from the
    # uptime now, without knowing that both belong to one boot. A reboot does not have to make the difference negative: with
    # 7,000,000 ms saved and 7,600,000 ms now, a day later, it read 600 s, so an unmeasurable run was collected, charged and
    # its resolved answer closed a finding. The interval is a measurement only when the UTC clock gives the same one.
    It 'collects no review from a reconcile whose two clocks disagree: <name> (round 14)' -ForEach @(
        @{ name = 'a reboot whose uptime difference looks valid'; utcOffsetMs = 90000000L }
        @{ name = 'a UTC clock that stepped back'; utcOffsetMs = -300000L }
    ) {
        $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive ('r14-clocks-' + $utcOffsetMs)) -Slots 2
        $finding = [pscustomobject][ordered]@{ local_id = 'local-1'; severity = 'major'; title = 'Bug'; description = 'Get-Answer reads the store. Failure scenario: when the store is empty, the lookup throws instead of returning null.'; location = 'src/app.ps1:1' }
        $first = Invoke-OrchestratorFixture -Context $context -Target (New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one) -Harness (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate -Verdict findings -Findings @($finding))) -Runtime (New-ReviewFixtureRuntimePort)
        $first.status | Should -Be 'terminal' -Because $first.reason
        $openId = [string]@(Get-ReviewCampaignOpenFindings -StoreRoot $context.store -CampaignId cmp-demo)[0].finding_id
        $roundsBefore = [int](Get-ReviewCampaignRoundBudgetState -StoreRoot $context.store -CampaignId cmp-demo).rounds_used

        $snapshotTwo = Join-Path $context.snapshot '../snapshot-two'; New-Item -ItemType Directory -Path $snapshotTwo -Force | Out-Null
        $targetTwo = New-ReviewFixtureTargetPort -SnapshotPath $snapshotTwo -TargetDigest digest-two
        $candidate = New-OrchestratorCandidate -Run 'run-two' -Digest 'digest-two'
        $candidate | Add-Member -NotePropertyName finding_resolutions -NotePropertyValue @([pscustomobject][ordered]@{ finding_id = $openId; status = 'resolved' })
        $times = @(0..30 | ForEach-Object { ([DateTimeOffset]'2026-07-16T01:00:00Z').AddSeconds($_).ToString('o') })
        $crash = Invoke-OrchestratorFixture -Context $context -Run 'run-two' -Reservation 'res-two' -ClockPort (New-ReviewFixtureClockPort -UtcValues $times -MonotonicValues @(0, 7000000, 7100000)) -Target $targetTwo -Harness (New-ReviewFixtureHarnessPort -Candidate $candidate) -Runtime (New-ReviewFixtureRuntimePort -Outcome abandoned -TerminationVerified $false -Containment unknown -FailureReason 'fixture controller crash')
        $crash.status | Should -Be 'awaiting-termination-verification'

        $invokedAt = [DateTimeOffset](Get-Content -Raw -LiteralPath (Join-Path $context.store 'campaigns/cmp-demo/runs/run-two/recovery.json') | ConvertFrom-Json).invocation_started_at
        $recovered = Invoke-ReviewRunReconciliation -StoreRoot $context.store -CampaignId cmp-demo -RunId run-two -TargetLineage lin-code -TargetPort $targetTwo -RuntimePort (New-ReviewFixtureRuntimePort) `
            -ClockPort (New-ReviewFixtureClockPort -UtcValues @($invokedAt.AddMilliseconds($utcOffsetMs).ToUniversalTime().ToString('o')) -MonotonicValues @(7600000))
        $recovered.status | Should -Be 'terminal'
        $stored = Get-Content -Raw -LiteralPath (Join-Path $context.store 'campaigns/cmp-demo/runs/run-two/result.json') | ConvertFrom-Json
        [bool]$stored.review_collected | Should -BeFalse -Because 'the uptime difference is not shown to be one boot''s interval'
        [long]$stored.duration_ms | Should -Be 0
        [string]$stored.failure_reason | Should -Match 'duration-unmeasurable'
        [int](Get-ReviewCampaignRoundBudgetState -StoreRoot $context.store -CampaignId cmp-demo).rounds_used | Should -Be $roundsBefore -Because 'no round is charged'
        @(Get-ReviewCampaignOpenFindings -StoreRoot $context.store -CampaignId cmp-demo | ForEach-Object { [string]$_.finding_id }) | Should -Be @($openId) -Because 'its resolved answer closes nothing'
    }

    It 'measures a recovery only by two clocks that agree within 60 s, and by neither when one is missing (round 14)' {
        $start = [DateTimeOffset]'2026-07-16T01:00:00Z'
        $measure = {
            param($Fact, [long]$UtcOffsetMs)
            Get-ReviewRecoveryDurationMilliseconds -Fact ([pscustomobject]$Fact) -ClockPort (New-ReviewFixtureClockPort -UtcValues @($start.AddMilliseconds($UtcOffsetMs).ToString('o')) -MonotonicValues @(4200000))
        }
        $whole = @{ invocation_started_at = $start.ToString('o'); invocation_started_monotonic_ms = 3600000 }
        foreach ($offset in @(600000, 540000, 660000)) {
            $good = & $measure $whole $offset
            $good.measurable | Should -BeTrue -Because "UTC interval $offset"
            $good.duration_ms | Should -Be 600000
        }
        foreach ($offset in @(539999, 660001)) { (& $measure $whole $offset).measurable | Should -BeFalse -Because "UTC interval $offset" }
        foreach ($partial in @(
                @{ invocation_started_monotonic_ms = 3600000 }
                @{ invocation_started_at = ''; invocation_started_monotonic_ms = 3600000 }
                @{ invocation_started_at = 'not a time'; invocation_started_monotonic_ms = 3600000 }
                @{ invocation_started_at = $start.ToString('o') }
                @{ invocation_started_at = $start.ToString('o'); invocation_started_monotonic_ms = $null }
            )) {
            $bad = & $measure $partial 600000
            $bad.measurable | Should -BeFalse -Because ($partial | ConvertTo-Json -Compress)
            $bad.duration_ms | Should -Be 0
        }
    }

    It 'measures nothing when the uptime now is shorter than the time since the invocation: the machine started after it (round 15)' {
        # finding-83b48d8d4beb3719, still open: invoked 30 s after a start, restarted 5 s later, up again 10 s after that. The two
        # clocks then differ by 45 s, inside the tolerance.
        $start = [DateTimeOffset]'2026-07-16T01:00:00Z'
        foreach ($case in @(
                @{ from = 30000; now = 585000; measurable = $false; why = 'the reviewer''s reboot' }
                @{ from = 30000; now = 599999; measurable = $false; why = 'one millisecond short' }
                @{ from = 30000; now = 630000; measurable = $true; why = 'no reboot, invoked 30 s after a start' }
                @{ from = 0; now = 600000; measurable = $true; why = 'no reboot, invoked as the machine started' }
            )) {
            $read = Get-ReviewRecoveryDurationMilliseconds -Fact ([pscustomobject]@{ invocation_started_at = $start.ToString('o'); invocation_started_monotonic_ms = $case.from }) `
                -ClockPort (New-ReviewFixtureClockPort -UtcValues @($start.AddMilliseconds(600000).ToString('o')) -MonotonicValues @($case.now))
            $read.measurable | Should -Be $case.measurable -Because $case.why
            $read.duration_ms | Should -Be $(if ($case.measurable) { 600000 } else { 0 }) -Because $case.why
        }
    }

    It 'leaves an invoked crash unclosed until recovery verifies terminal state' {
        $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'crash')
        $fixtureTarget = New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one
        $disposeLog = [System.Collections.Generic.List[string]]::new()
        $recordDispose = { param($snapshot) $disposeLog.Add([string]$snapshot.snapshot_path) | Out-Null }.GetNewClosure()
        $observedTarget = [pscustomobject]@{ kind = $fixtureTarget.kind; prepare = $fixtureTarget.prepare; currentness = $fixtureTarget.currentness; integrity = $fixtureTarget.integrity; dispose = $recordDispose }
        $result = Invoke-OrchestratorFixture -Context $context -Target $observedTarget -Harness (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate)) -Runtime (New-ReviewFixtureRuntimePort -Outcome abandoned -TerminationVerified $false -Containment unknown -FailureReason 'fixture controller crash')
        $result.status | Should -Be 'awaiting-termination-verification'
        $result.invoked | Should -BeTrue
        $disposeLog.Count | Should -Be 0 -Because 'a possibly live reviewer tree still owns the frozen target until recovery verifies termination'
        Test-Path -LiteralPath (Join-Path $context.store 'campaigns/cmp-demo/runs/run-one/result.json') | Should -BeFalse
        (Get-ReviewRunReconciliationPlan -StoreRoot $context.store -CampaignId cmp-demo -RunId run-one -TargetLineage lin-code).actions | Should -Be @('publish-spent-abandoned-result', 'retire-claim-abandoned')

        $recoveryClock = New-ReviewFixtureClockPort -UtcValues @('2026-07-16T00:01:00Z') -MonotonicValues @(61000)
        $recovered = Invoke-ReviewRunReconciliation -StoreRoot $context.store -CampaignId cmp-demo -RunId run-one -TargetLineage lin-code `
            -TargetPort $observedTarget -RuntimePort (New-ReviewFixtureRuntimePort) -ClockPort $recoveryClock
        $recovered.status | Should -Be 'terminal'
        $recovered.result.runtime_outcome | Should -Be 'abandoned'
        $recovered.result.termination_verified | Should -BeTrue
        $recovered.result.can_approve_current | Should -BeFalse
        $disposeLog.Count | Should -Be 1
        (Get-ReviewRunReconciliationPlan -StoreRoot $context.store -CampaignId cmp-demo -RunId run-one -TargetLineage lin-code).actions | Should -Be @('complete')
        # Feature 203 T008 (DRIFT-052 items 3 and 5; maintainer classification 2026-11-09, class A): a reconciled run counts
        # only if it brought back a complete review (item 3: whatever the exit), and it writes no pause unless it is stop (a)
        # or (c). This reviewer wrote a complete review before the controller crashed, so the round counts; one round of the
        # floor budget of 2 is used with nothing open, which is neither stop (a) nor (c), so it owes the human no answer.
        [bool]$recovered.result.review_collected | Should -BeTrue -Because 'the reviewer had written a complete review'
        Test-ReviewResultSpendsRound -Result $recovered.result | Should -BeTrue -Because 'a collected review spends its round whatever the exit'
        [string](Get-ReviewCampaignLoopState -StoreRoot $context.store -CampaignId cmp-demo).last_spent_run_id | Should -BeExactly 'run-one'
        Test-Path -LiteralPath (Join-Path $context.store 'campaigns/cmp-demo/runs/run-one/pending-pause.json') | Should -BeFalse -Because 'no stop (a) or (c) was reached'
        (Get-ReviewCampaignPendingPause -StoreRoot $context.store -CampaignId cmp-demo) | Should -BeNullOrEmpty
    }

    It 'terminates and abandons a historical four-binding code recovery fact without asserting currentness' {
        $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'crash-historical-binding')
        $fixtureTarget = New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one
        $currentnessCalls = [Collections.Generic.List[string]]::new()
        $disposeLog = [Collections.Generic.List[string]]::new()
        $target = [pscustomobject]@{
            kind = $fixtureTarget.kind
            prepare = $fixtureTarget.prepare
            currentness = { param($snapshot) $currentnessCalls.Add([string]$snapshot.run_id) | Out-Null; throw 'historical currentness must not run' }.GetNewClosure()
            integrity = $fixtureTarget.integrity
            dispose = { param($snapshot) $disposeLog.Add([string]$snapshot.recovery_binding_shape) | Out-Null; [pscustomobject]@{ removed = $true; failure_reason = $null } }.GetNewClosure()
        }
        $run = Invoke-OrchestratorFixture -Context $context -Target $target -Harness (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate)) `
            -Runtime (New-ReviewFixtureRuntimePort -Outcome abandoned -TerminationVerified $false -Containment unknown -FailureReason 'fixture historical crash')
        $run.status | Should -Be 'awaiting-termination-verification'
        $currentnessCalls.Clear() # The interrupted original run performed its own pre-publication check.

        $recoveryPath = Join-Path $context.store 'campaigns/cmp-demo/runs/run-one/recovery.json'
        $historical = Get-Content -LiteralPath $recoveryPath -Raw | ConvertFrom-Json -Depth 30
        $historical.target_kind = 'code'
        $historical.PSObject.Properties.Remove('excluded_path_patterns')
        $historical.PSObject.Properties.Remove('excluded_path_patterns_sha256')
        [IO.File]::WriteAllText($recoveryPath, ($historical | ConvertTo-Json -Depth 30), [Text.UTF8Encoding]::new($false))

        $recovered = Invoke-ReviewRunReconciliation -StoreRoot $context.store -CampaignId cmp-demo -RunId run-one -TargetLineage lin-code `
            -TargetPort $target -RuntimePort (New-ReviewFixtureRuntimePort) -ClockPort (New-OrchestratorClock)
        $recovered.status | Should -Be 'terminal'
        $recovered.result.runtime_outcome | Should -Be 'abandoned'
        $recovered.result.currentness | Should -Be 'unknown'
        $recovered.result.can_approve_current | Should -BeFalse
        $currentnessCalls.Count | Should -Be 0
        $disposeLog | Should -Be @('historical-v1')
        (Get-ReviewRunReconciliationPlan -StoreRoot $context.store -CampaignId cmp-demo -RunId run-one -TargetLineage lin-code).actions |
            Should -Be @('complete')
    }

    It 'hands the person the sentence of a recovery that could not prove whose the processes are (E116)' {
        $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'crash-unproven')
        $target = New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one
        $run = Invoke-OrchestratorFixture -Context $context -Target $target -Harness (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate)) `
            -Runtime (New-ReviewFixtureRuntimePort -Outcome abandoned -TerminationVerified $false -Containment unknown -FailureReason 'fixture controller crash')
        $run.status | Should -Be 'awaiting-termination-verification'
        $sentence = 'The interrupted review cannot be closed yet. 4711 node (since 14:03)'
        $runtime = New-ReviewFixtureRuntimePort
        $runtime.recover = { param($receipt) [pscustomobject]@{ termination_verified = $false; containment = 'unknown'; process_tree_live = $null; failure_reason = 'fixture-unproven'; message = $sentence } }.GetNewClosure()

        $recovered = Invoke-ReviewRunReconciliation -StoreRoot $context.store -CampaignId cmp-demo -RunId run-one -TargetLineage lin-code -TargetPort $target -RuntimePort $runtime -ClockPort (New-OrchestratorClock)
        $recovered.status | Should -Be 'blocked'
        $recovered.reason | Should -Be 'reconciliation-fixture-unproven'
        $recovered.message | Should -BeExactly $sentence
        Test-Path -LiteralPath (Join-Path $context.store 'campaigns/cmp-demo/runs/run-one/result.json') | Should -BeFalse -Because 'a blocked run changes nothing'
        [int](Get-ReviewCampaignRoundBudgetState -StoreRoot $context.store -CampaignId cmp-demo).rounds_used | Should -Be 0 -Because 'a blocked run uses no round'

        $lines = @(Get-ReviewReconciliationLines -Reconciled $recovered -CampaignId cmp-demo -RunId run-one)
        $lines[0] | Should -BeExactly $sentence -Because 'the person reads the sentence first'
        $lines[1] | Should -BeExactly 'review-reconciliation campaign=cmp-demo run_id=run-one status=blocked reason=reconciliation-fixture-unproven'
        [IO.File]::ReadAllText((Join-Path $script:RepoRoot 'scripts/specrew-review.ps1')) | Should -Match 'Get-ReviewReconciliationLines -Reconciled \$reconciled' -Because 'the command prints these lines'
    }

    It 'fails restart reconciliation closed when the immutable recovery receipt is unavailable' {
        $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'crash-no-receipt')
        $fixtureTarget = New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one
        $disposeLog = [Collections.Generic.List[string]]::new()
        $target = [pscustomobject]@{
            kind = $fixtureTarget.kind; prepare = $fixtureTarget.prepare; currentness = $fixtureTarget.currentness; integrity = $fixtureTarget.integrity
            dispose = { param($snapshot) $disposeLog.Add([string]$snapshot.snapshot_path) | Out-Null }.GetNewClosure()
        }
        $run = Invoke-OrchestratorFixture -Context $context -Target $target -Harness (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate)) `
            -Runtime (New-ReviewFixtureRuntimePort -Outcome abandoned -TerminationVerified $false -Containment unknown -FailureReason 'fixture controller crash')
        $run.status | Should -Be 'awaiting-termination-verification'
        Remove-Item -LiteralPath (Join-Path $context.store 'campaigns/cmp-demo/runs/run-one/recovery.json') -Force

        $recovered = Invoke-ReviewRunReconciliation -StoreRoot $context.store -CampaignId cmp-demo -RunId run-one -TargetLineage lin-code `
            -TargetPort $target -RuntimePort (New-ReviewFixtureRuntimePort) -ClockPort (New-OrchestratorClock)
        $recovered.status | Should -Be 'blocked'
        $recovered.reason | Should -Be 'reconciliation-recovery-fact-missing'
        $disposeLog.Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path $context.store 'campaigns/cmp-demo/runs/run-one/result.json') | Should -BeFalse
    }

    It 'continues an interrupted validating boundary and retires its claim in one recovery call' {
        $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'crash-validating')
        $target = New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one
        $run = Invoke-OrchestratorFixture -Context $context -Target $target -Harness (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate)) `
            -Runtime (New-ReviewFixtureRuntimePort -Outcome abandoned -TerminationVerified $false -Containment unknown -FailureReason 'fixture validating crash')
        $run.status | Should -Be 'awaiting-termination-verification'
        Write-ReviewRunAuthorityFact -StoreRoot $context.store -CampaignId cmp-demo -RunId run-one -Stage validating `
            -Fact (New-ReviewRunStateFact -CampaignId cmp-demo -RunId run-one -TargetDigest digest-one -HarnessId fixture-harness -State validating) | Out-Null
        (Get-ReviewRunReconciliationPlan -StoreRoot $context.store -CampaignId cmp-demo -RunId run-one -TargetLineage lin-code).actions | Should -Be @('continue-validation-and-classification')

        $recovered = Invoke-ReviewRunReconciliation -StoreRoot $context.store -CampaignId cmp-demo -RunId run-one -TargetLineage lin-code `
            -TargetPort $target -RuntimePort (New-ReviewFixtureRuntimePort) -ClockPort (New-OrchestratorClock)
        $recovered.status | Should -Be 'terminal'
        (Get-ReviewRunReconciliationPlan -StoreRoot $context.store -CampaignId cmp-demo -RunId run-one -TargetLineage lin-code).actions | Should -Be @('complete')
    }

    It 'reads production time live and contains no background scheduler or provider retry loop' {
        $clock = New-ReviewSystemClockPort
        $firstUtc = Read-ReviewClockUtc -ClockPort $clock; $firstMono = Read-ReviewClockMonotonic -ClockPort $clock
        $secondUtc = Read-ReviewClockUtc -ClockPort $clock; $secondMono = Read-ReviewClockMonotonic -ClockPort $clock
        [DateTimeOffset]::Parse($firstUtc) | Should -Not -BeNullOrEmpty
        [DateTimeOffset]::Parse($secondUtc) | Should -Not -BeNullOrEmpty
        $secondMono | Should -BeGreaterOrEqual $firstMono
        $source = Get-Content -LiteralPath $script:OrchestratorPath -Raw
        $executableSource = $source -replace '(?m)^\s*#.*$', ''
        $executableSource | Should -Not -Match 'Start-Job|Start-ThreadJob|Register-ObjectEvent|Start-Process|while\s*\('
    }

    It 'E114: appends the runtime''s process_kills to the project''s runtime journal with the campaign and run' {
        # The runtime's cleanup reports every kill and every process it spared (E114); the orchestrator writes them to
        # .specrew/runtime/review-process-kills.jsonl so a wrong kill is never silent.
        $context = Initialize-OrchestratorContext -Root (Join-Path $TestDrive 'e114-kill-journal')
        $repo = Join-Path $TestDrive 'e114-repo'; New-Item -ItemType Directory -Path $repo -Force | Out-Null
        $kills = @(
            [pscustomobject][ordered]@{ event = 'process-spared'; at = '2026-07-16T00:00:01Z'; pid = 4242; image = 'stranger.exe'; started_at = '2026-07-15T23:00:00Z'; reason = 'parent-pid-reused'; root_pid = 4040; mode = 'job-object' }
            [pscustomobject][ordered]@{ event = 'job-terminated'; at = '2026-07-16T00:00:01Z'; pid = 4040; image = 'pwsh.exe'; started_at = '2026-07-16T00:00:00Z'; reason = 'review runtime: run ended'; root_pid = 4040; mode = 'job-object' }
        )
        $inner = New-ReviewFixtureRuntimePort
        $innerInvoke = $inner.invoke
        $runtime = $inner.PSObject.Copy()
        $runtime.invoke = {
            param($harness, $invocation, $onStarted, $environment, $progress)
            $r = & $innerInvoke $harness $invocation $onStarted $environment $progress
            $r | Add-Member -NotePropertyName process_kills -NotePropertyValue $kills -Force
            $r
        }.GetNewClosure()

        $result = Invoke-ReviewCampaignRun -StoreRoot $context.store -StagingRoot $context.staging -CampaignId cmp-demo -RunId run-one -ReservationId res-one -TargetLineage lin-code `
            -TargetPort (New-ReviewFixtureTargetPort -SnapshotPath $context.snapshot -TargetDigest digest-one) -HarnessPort (New-ReviewFixtureHarnessPort -Candidate (New-OrchestratorCandidate)) `
            -RuntimePort $runtime -VerificationPort (New-ReviewFixtureVerificationPort) -ClockPort (New-OrchestratorClock) -PromptPath $context.prompt -TimeoutSeconds 900 `
            -AuthorityConfigPath $context.config -RepoRoot $repo

        $result.status | Should -Be 'terminal' -Because $result.reason
        $journal = Join-Path $repo '.specrew/runtime/review-process-kills.jsonl'
        Test-Path -LiteralPath $journal -PathType Leaf | Should -BeTrue
        $lines = @(Get-Content -LiteralPath $journal | Where-Object { $_.Trim() } | ForEach-Object { $_ | ConvertFrom-Json })
        $lines.Count | Should -Be 2
        @($lines | Where-Object { $_.campaign_id -ne 'cmp-demo' -or $_.run_id -ne 'run-one' }).Count | Should -Be 0 -Because 'each line names the campaign and the run'
        $spared = @($lines | Where-Object { $_.event -eq 'process-spared' })
        $spared.Count | Should -Be 1
        [int]$spared[0].pid | Should -Be 4242
        $spared[0].image | Should -Be 'stranger.exe'
        $spared[0].reason | Should -Be 'parent-pid-reused'
        [int]$spared[0].root_pid | Should -Be 4040
    }
}
