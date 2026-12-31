# Feature 203 T008 step (iii) (FR-006, FR-011; DRIFT-052 item 5): the human's typed stop lines reach the fact writers.
# The hook captures the line from the typed turn (T004's writer, in its own process, as the hooks run it) bound to the
# open stop; the next review launch lands it as the campaign fact: `allow reviewer <host>` as the allowed-reviewer fact
# that closes stop (d), `defer finding <id> to <destination>` and `drop finding <id>` as the finding's disposition, and
# free text at stop (c) as that stop's answer. A landed line is spent once.

# THE HOOK'S SET (feature 207 round 16; the reviewer session's condition, 07:5x local, 25 Dec). A case types its line by
# calling the capture in this process (script:Invoke-Typed), which keeps this file inside the release sweep's time for one
# file. The cases below type theirs as the hook does, in a process of its own (script:Invoke-TypedAsHook, or a runner of
# their own), so each kind of typed line this file covers is proven on the real path at least once. Do not thin this set
# to save time; move cases to a second file instead.
#   a deferral            'defer finding with a destination: recorded with it, and the finding closes'
#   a drop                'drop finding: closes the open finding at stop (a), and with nothing left open the stop closes'
#   a fix                 'the newest line for a finding wins: drop, then fix, lands fix and records the drop as superseded'
#   an allowed reviewer   'allow reviewer: the hook captures it bound to stop (d), and the next launch records the reviewer, ...'
#   a free answer         'free text at stop (c) is its answer: the stop closes'
#   the halt              'the typed stop the review here that halted the review does not halt it again after a reset'
#   an item deferral      every case of 'a task, requirement or hardening concern is deferred by the human''s typed line'
#                         (their own runner), and 'an item deferral that goes on records nothing and is said'
#   a reply that goes on  'a reply that goes on past a stop line records nothing and is said, at a <kind> stop', all four stops
#   a scheduled prompt    'a line refused because a scheduled prompt sent it is recorded again when the human types it, and lands'
#   round 16's scenarios  'a capture rewritten in other letter case ...: a drop typed with the id in capitals' and
#                         'a first-person approval typed at a judgment stop answers it'
# The allowance reset is not typed in this file; its typed cases are in review-stop-here.Tests.ps1, on the hook's path.

BeforeAll {
    $script:RepoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/_load.ps1')
    foreach ($dependency in @('HumanAuthorityStore', 'ConversationCaptureAccessor', 'ClassificationEngine', 'ProjectMetadataAccessor', 'HandoverStore')) {
        . (Join-Path $script:RepoRoot ('scripts/internal/bootstrap/' + $dependency + '.ps1'))
    }
    . (Join-Path $script:RepoRoot 'tests/support/cited-typed-turn.ps1')
    $script:CampaignId = Get-ReviewCampaignIdForIteration -FeatureId '001-fixture' -IterationNumber '001'
    $script:Utf8 = [Text.UTF8Encoding]::new($false)

    $script:CaptureRunner = Join-Path $TestDrive 'capture-runner.ps1'
    [IO.File]::WriteAllText($script:CaptureRunner, @'
param([string]$RepoRoot, [string]$Root, [string]$Text, [string]$HostKind, [string]$MessageId, [string]$TranscriptPath)
$ErrorActionPreference = 'Stop'
foreach ($dependency in @('HumanAuthorityStore', 'ConversationCaptureAccessor', 'ClassificationEngine', 'ProjectMetadataAccessor', 'HandoverStore')) {
    . (Join-Path $RepoRoot ('scripts/internal/bootstrap/' + $dependency + '.ps1'))
}
Invoke-SpecrewTypedAuthorityCapture -ProjectRoot $Root -Response $Text -HostKind $HostKind -SourceEvent 'UserPromptSubmit' `
    -MessageId $MessageId -SessionId 's1' -TurnOrigin 'typed-user' -TranscriptPath $TranscriptPath | Out-Null
'@, $script:Utf8)

    # A project on its feature branch with one open stop of $Kind, written by the engine's own fact writer.
    function script:New-AnswerProject([string]$Name, [string]$Kind, [string]$NextHost = '', [string]$Reason = '') {
        $root = Join-Path $TestDrive $Name
        New-Item -ItemType Directory -Path (Join-Path $root '.specrew'), (Join-Path $root 'specs/001-fixture/iterations/001') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $root '.specrew/config.yml') -Value "specrew_version: `"0.40.0`"`nbootstrap_mode: `"fixture`"" -Encoding UTF8
        $null = & git init -q -b 001-fixture $root 2>&1
        $store = Join-Path $root '.specrew/review/authority'
        $decision = Resolve-ReviewCampaignPauseDecision -Findings @() -RoundsUsed 2 -BudgetTotal 2
        $fact = New-ReviewCampaignPendingPauseFact -CampaignId $script:CampaignId -RunId 'run-answer-stop-1' -TargetDigest ('a' * 40) -Decision $decision `
            -ObservedAt ([DateTimeOffset]::UtcNow.AddSeconds(-5).ToString('o')) -StopKind $Kind -StopReason $Reason -NextHost $NextHost
        $null = Write-ReviewCampaignPendingPauseFact -StoreRoot $store -Fact $fact
        return [pscustomobject]@{ root = $root; store = $store }
    }

    # One open finding, from a run that brought back only part of a review.
    function script:Add-AnswerOpenFinding([pscustomobject]$Project) {
        $result = [pscustomobject][ordered]@{
            schema_version = '1.0'; campaign_id = $script:CampaignId; run_id = 'run-answer-partial'; target_digest = ('a' * 40); harness_id = 'fixture'
            completion = 'partial'; verdict = 'incomplete'; runtime_outcome = 'timed-out'; termination_verified = $true; containment = 'verified'
            currentness = 'current'; validation = 'valid'; can_approve_current = $false; summary = 'half'
            findings = @([pscustomobject][ordered]@{ finding_id = 'finding-0123456789abcdef'; source_local_id = 'l1'; lineage_id = 'lin-0123456789abcdef'; severity = 'major'; title = 'Empty store'; description = 'Failure scenario: an empty store throws.'; location = 'src/app.ps1:1'; relevance = 'current'; resolution = 'open'; demoted = $false; demoted_from = '' })
            started_at = '2026-11-09T08:00:00Z'; ended_at = '2026-11-09T08:01:00Z'; duration_ms = 60000; examined_paths = @('src/app.ps1'); review_collected = $false
        }
        Request-ReviewAuthorityClaim -StoreRoot $Project.store -CampaignId $script:CampaignId -RunId 'run-answer-partial' -TargetLineage 'lin-001-fixture' -ObservedAt '2026-11-09T08:00:00Z' | Out-Null
        Publish-ReviewRunResultFact -StoreRoot $Project.store -CampaignId $script:CampaignId -RunId 'run-answer-partial' -Fact $result | Out-Null
        Complete-ReviewAuthorityClaim -StoreRoot $Project.store -CampaignId $script:CampaignId -RunId 'run-answer-partial' -TargetLineage 'lin-001-fixture' -Disposition released -ObservedAt '2026-11-09T08:01:00Z' | Out-Null
    }

    # Feature 203 T013 (B5F-066): the typed line as the host and the prompt hook leave it - Claude's transcript record of the
    # typed message, and the hook's capture given that message's id and transcript, so the line is used when it lands.
    function script:Invoke-TypedAsHook([pscustomobject]$Project, [string]$Text) {
        $record = Add-SpecrewTestTypedTranscriptRecord -Text $Text -MessageId ('msg-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        $null = & pwsh -NoProfile -NonInteractive -File $script:CaptureRunner -RepoRoot $script:RepoRoot -Root $Project.root -Text $Text -HostKind 'claude' `
            -MessageId $record.MessageId -TranscriptPath $record.TranscriptPath 2>&1
    }

    # Feature 207 round 16: the same capture, called in this process. Each process the hook's way costs about three seconds
    # alone and far more beside other suites (the file took 626 s in a five-suite run), and the release sweep gives a test
    # file a fixed time. Every case types its line this way unless it is in the hook's set, named at the top of this file.
    function script:Invoke-Typed([pscustomobject]$Project, [string]$Text) {
        $record = Add-SpecrewTestTypedTranscriptRecord -Text $Text -MessageId ('msg-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        $null = Invoke-SpecrewTypedAuthorityCapture -ProjectRoot $Project.root -Response $Text -HostKind 'claude' -SourceEvent 'UserPromptSubmit' `
            -MessageId $record.MessageId -SessionId 's1' -TurnOrigin 'typed-user' -TranscriptPath $record.TranscriptPath 2>&1
    }

    # Feature 207 iteration 003 T023 (FR-102): the typed line through the product's own hook program at the prompt, in the
    # hosts' real order (the prompt hook runs before the host writes the message's record); returns what the hook printed.
    function script:Invoke-PromptHook([pscustomobject]$Project, [string]$Text) {
        $earlier = Add-SpecrewTestTypedTranscriptRecord -Text 'hello'
        $messageId = 'msg-' + [guid]::NewGuid().ToString('N').Substring(0, 12)
        $out = & pwsh -NoProfile -NonInteractive -File (Join-Path $script:RepoRoot 'scripts/internal/specrew-handover-provider.ps1') --project-root $Project.root --host-kind claude `
            --source-event UserPromptSubmit --transcript-path $earlier.TranscriptPath --last-user-message $Text --turn-origin typed-user --message-identity declared `
            --message-id $messageId --session-id 's1' --human-line shown 2>&1
        # The host writes the message's record after the prompt hook has run; the landing checks who typed the line from it.
        $null = Add-SpecrewTestTypedTranscriptRecord -Text $Text -TranscriptPath $earlier.TranscriptPath -MessageId $messageId
        return @($out | ForEach-Object { ([string]$_) -replace '\x1b\[[0-9;]*m', '' })
    }

    # What the review command does before a launch: land the typed lines bound to the open stop.
    function script:Invoke-Landing([pscustomobject]$Project) {
        return Invoke-ReviewCampaignStopAnswerLanding -ProjectRoot $Project.root -StoreRoot $Project.store -CampaignId $script:CampaignId
    }
}

Describe 'the typed stop lines reach the fact writers (FR-006, FR-011)' {
    It 'allow reviewer: the hook captures it bound to stop (d), and the next launch records the reviewer, closing the stop' {
        $project = script:New-AnswerProject -Name 'allow' -Kind 'd-host-outside-order' -NextHost 'copilot' -Reason 'host-order-exhausted'
        script:Invoke-TypedAsHook -Project $project -Text 'allow reviewer copilot'
        $landed = script:Invoke-Landing -Project $project
        @($landed.landed).Count | Should -Be 1
        @(Get-ReviewCampaignAllowedReviewers -StoreRoot $project.store -CampaignId $script:CampaignId) | Should -Contain 'copilot'
        Get-ReviewCampaignOpenStop -StoreRoot $project.store -CampaignId $script:CampaignId | Should -BeNullOrEmpty
        @((script:Invoke-Landing -Project $project).landed).Count | Should -Be 0 -Because 'a landed line is spent once'
    }

    It 'drop finding: closes the open finding at stop (a), and with nothing left open the stop closes' {
        $project = script:New-AnswerProject -Name 'drop' -Kind 'a-budget-spent' -Reason 'budget-spent'
        script:Add-AnswerOpenFinding -Project $project
        script:Invoke-TypedAsHook -Project $project -Text 'drop finding finding-0123456789abcdef'
        $null = script:Invoke-Landing -Project $project
        @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:CampaignId).Count | Should -Be 0
        Get-ReviewCampaignOpenStop -StoreRoot $project.store -CampaignId $script:CampaignId | Should -BeNullOrEmpty
    }

    It 'defer finding with a destination: recorded with it, and the finding closes' {
        $project = script:New-AnswerProject -Name 'defer' -Kind 'a-budget-spent' -Reason 'budget-spent'
        script:Add-AnswerOpenFinding -Project $project
        script:Invoke-TypedAsHook -Project $project -Text 'defer finding finding-0123456789abcdef to B5F-099'
        $null = script:Invoke-Landing -Project $project
        $disposition = (Get-ReviewCampaignFindingDispositions -StoreRoot $project.store -CampaignId $script:CampaignId).Values | Select-Object -First 1
        [string]$disposition.answer | Should -BeExactly 'defer'
        [string]$disposition.argument | Should -BeExactly 'B5F-099'
        @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:CampaignId).Count | Should -Be 0
    }

    # Feature 207 iteration 003 T023 (FR-102): a defer or drop line for a finding is acknowledged at the prompt. On the
    # published 0.40.0-beta45 the prompt hook said nothing, and the agent searched the store for the line. The sentence is
    # read by its words: the line as typed, when it is written, and that there is nothing to look for.
    It 'a <Name> line for a finding is acknowledged at the prompt in one sentence: captured, written when the review command next runs, nothing to look for' -ForEach @(
        @{ Name = 'defer'; Line = 'defer finding finding-0123456789abcdef to B5F-099' }
        @{ Name = 'drop'; Line = 'drop finding finding-0123456789abcdef' }
    ) {
        $project = script:New-AnswerProject -Name ('ack-' + $Name) -Kind 'a-budget-spent' -Reason 'budget-spent'
        script:Add-AnswerOpenFinding -Project $project
        $said = script:Invoke-PromptHook -Project $project -Text $Line
        $captured = @($said | Where-Object { $_ -match 'was captured' })
        $captured.Count | Should -Be 1 -Because ("the prompt hook tells the agent once that the line was captured (it printed: {0})" -f ($said -join ' / '))
        $sentence = [string]$captured[0]
        $sentence.Contains("'$Line'") | Should -BeTrue -Because 'the sentence names the line as the human typed it'
        $sentence | Should -Match 'when the review command next runs' -Because 'the sentence says when the line is written'
        $sentence | Should -Match 'do not need to look for it'
        $sentence | Should -Match 'check the store'
        $sentence.StartsWith('<<<SPECREW-VISIBLE-LINE>>>') | Should -BeFalse -Because 'the sentence is for the agent, not a line the human must be shown'
        $sentence | Should -Not -Match 'is recorded' -Because 'at the prompt the line is not recorded yet'
        # The capture is as before: bound to the open stop, and the next launch lands it.
        $null = script:Invoke-Landing -Project $project
        @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:CampaignId).Count | Should -Be 0 -Because 'the line still lands at the next launch'
    }

    It 'a line that is no deferral and no drop gets no such sentence: <Name>' -ForEach @(
        @{ Name = 'a fix line for a finding'; Line = 'fix finding finding-0123456789abcdef' }
        @{ Name = 'an ordinary message'; Line = 'please carry on' }
    ) {
        $project = script:New-AnswerProject -Name ('noack-' + ($Name -replace '[^a-z]', '')) -Kind 'a-budget-spent' -Reason 'budget-spent'
        script:Add-AnswerOpenFinding -Project $project
        $said = script:Invoke-PromptHook -Project $project -Text $Line
        @($said | Where-Object { $_ -match 'was captured' }).Count | Should -Be 0
    }

    It 'a defer line for a finding typed with no review stop waiting is not said to be captured' {
        $root = Join-Path $TestDrive 'ack-no-stop'
        New-Item -ItemType Directory -Path (Join-Path $root '.specrew'), (Join-Path $root 'specs/001-fixture/iterations/001') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $root '.specrew/config.yml') -Value "specrew_version: `"0.40.0`"`nbootstrap_mode: `"fixture`"" -Encoding UTF8
        $null = & git init -q -b 001-fixture $root 2>&1
        $said = script:Invoke-PromptHook -Project ([pscustomobject]@{ root = $root; store = (Join-Path $root '.specrew/review/authority') }) -Text 'defer finding finding-0123456789abcdef to B5F-099'
        @($said | Where-Object { $_ -match 'was captured' }).Count | Should -Be 0 -Because 'nothing was captured, so nothing is said to be'
    }

    It 'free text at stop (c) is its answer: the stop closes' {
        $project = script:New-AnswerProject -Name 'judgment' -Kind 'c-judgment' -Reason 'containment-violated'
        script:Invoke-TypedAsHook -Project $project -Text 'Run it again on copilot and tell me if it writes again.'
        $null = script:Invoke-Landing -Project $project
        Get-ReviewCampaignOpenStop -StoreRoot $project.store -CampaignId $script:CampaignId | Should -BeNullOrEmpty
    }

    # Iteration review round A finding 2 (run-20261113-102531165-8671e9be; FR-021): two lines for one finding before the next
    # launch - the newest is the human's instruction. The older is not applied; it is stamped superseded, naming the newer.
    It 'the newest line for a finding wins: drop, then fix, lands fix and records the drop as superseded' {
        $project = script:New-AnswerProject -Name 'supersede' -Kind 'a-budget-spent' -Reason 'budget-spent'
        script:Add-AnswerOpenFinding -Project $project
        script:Invoke-TypedAsHook -Project $project -Text 'drop finding finding-0123456789abcdef'
        Start-Sleep -Milliseconds 20
        script:Invoke-TypedAsHook -Project $project -Text 'fix finding finding-0123456789abcdef'
        $result = script:Invoke-Landing -Project $project
        $disposition = (Get-ReviewCampaignFindingDispositions -StoreRoot $project.store -CampaignId $script:CampaignId).Values | Select-Object -First 1
        [string]$disposition.answer | Should -BeExactly 'fix' -Because 'the human typed fix after drop'
        @($result.landed).Count | Should -Be 1
        @($result.skipped | Where-Object { [string]$_.reason -ceq 'superseded-by-newer-answer' }).Count | Should -Be 1
        $drop = Get-ChildItem -LiteralPath (Join-Path $project.root '.specrew/review/stop-answer/run-answer-stop-1') -Filter 'drop-*.json' | Select-Object -First 1 | Get-Content -Raw | ConvertFrom-Json
        [string]$drop.spent_at | Should -Not -BeNullOrEmpty -Because 'a superseded line is spent, so it cannot land later'
        [string]$drop.authorization_ref | Should -BeLike 'superseded-by:typed-stop-answer:*'
    }

    # Iteration review round A finding 2, second defect: the capture returned the earlier record for the same text whatever
    # it was, so a line first sent by a scheduled prompt (refused when used) could never be typed again by the human.
    It 'a line refused because a scheduled prompt sent it is recorded again when the human types it, and lands' {
        $project = script:New-AnswerProject -Name 'retype' -Kind 'a-budget-spent' -Reason 'budget-spent'
        script:Add-AnswerOpenFinding -Project $project
        $text = 'drop finding finding-0123456789abcdef'
        $shapes = @((Get-Content -LiteralPath (Join-Path $script:RepoRoot 'tests/fixtures/hook-payloads/claude/transcript-origins/record-shapes.json') -Raw | ConvertFrom-Json).shapes)
        $scheduled = $shapes | Where-Object kind -eq 'scheduled'
        $transcript = Join-Path $TestDrive ('scheduled-' + [guid]::NewGuid().ToString('N').Substring(0, 6) + '.jsonl')
        $messageId = 'msg-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
        $record = [ordered]@{ type = 'user'; uuid = [guid]::NewGuid().ToString(); promptId = $messageId; sessionId = 's1'; timestamp = '2026-11-13T09:00:00.000Z'; message = [ordered]@{ role = 'user'; content = $text } }
        if ($scheduled.turnOrigin) { $record.turnOrigin = [string]$scheduled.turnOrigin }
        if ($scheduled.promptSource) { $record.promptSource = [string]$scheduled.promptSource }
        if ($scheduled.isMeta -eq $true) { $record.isMeta = $true }
        if ($scheduled.origin_kind) { $record.origin = [ordered]@{ kind = [string]$scheduled.origin_kind } }
        [IO.File]::WriteAllText($transcript, (($record | ConvertTo-Json -Depth 6 -Compress) + "`n"), $script:Utf8)
        $null = & pwsh -NoProfile -NonInteractive -File $script:CaptureRunner -RepoRoot $script:RepoRoot -Root $project.root -Text $text -HostKind 'claude' -MessageId $messageId -TranscriptPath $transcript 2>&1
        @((script:Invoke-Landing -Project $project).landed).Count | Should -Be 0 -Because 'the scheduled prompt''s line is refused when used'
        script:Invoke-Typed -Project $project -Text $text
        @((script:Invoke-Landing -Project $project).landed).Count | Should -Be 1 -Because 'the human typed the same line, from a new turn'
        @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:CampaignId).Count | Should -Be 0
    }

    # Iteration review round B finding 4 (run-20261113-172304585-393b6102; FR-006, FR-011): two campaigns in one project,
    # each with an open stop on the same explicit run ID. The line the human typed for one campaign's stop is that stop's
    # answer: the other campaign's launch does not land it, and it stays unspent for its own.
    It 'a line typed for one campaign''s stop does not land on another campaign''s stop with the same run ID' {
        $project = script:New-AnswerProject -Name 'two-campaigns' -Kind 'd-host-outside-order' -NextHost 'copilot' -Reason 'host-order-exhausted'
        # Feature 207 E100 (the reviewer session's ruling, 14 Dec): a fixture change, not an expectation change. Which stop
        # waits is now read from the session's iteration; with no session the highest iteration's campaign is read (pinned by
        # review-stale-pause P5b), which here would be the other campaign. The session names iteration 001, the campaign
        # this line is typed for.
        [IO.File]::WriteAllText((Join-Path $project.root '.specrew/start-context.json'),
            (([ordered]@{ schema = 'v2'; session_state = [ordered]@{ active = $true; feature_ref = '001-fixture'; iteration_number = '001' } }) | ConvertTo-Json -Depth 4),
            [Text.UTF8Encoding]::new($false))
        $other = Get-ReviewCampaignIdForIteration -FeatureId '001-fixture' -IterationNumber '002'
        $decision = Resolve-ReviewCampaignPauseDecision -Findings @() -RoundsUsed 2 -BudgetTotal 2
        $older = New-ReviewCampaignPendingPauseFact -CampaignId $other -RunId 'run-answer-stop-1' -TargetDigest ('b' * 40) -Decision $decision `
            -ObservedAt ([DateTimeOffset]::UtcNow.AddSeconds(-30).ToString('o')) -StopKind 'd-host-outside-order' -StopReason 'host-order-exhausted' -NextHost 'copilot'
        $null = Write-ReviewCampaignPendingPauseFact -StoreRoot $project.store -Fact $older
        script:Invoke-Typed -Project $project -Text 'allow reviewer copilot'
        $wrong = Invoke-ReviewCampaignStopAnswerLanding -ProjectRoot $project.root -StoreRoot $project.store -CampaignId $other
        @($wrong.landed).Count | Should -Be 0 -Because 'the line was typed for the other campaign''s stop'
        @(Get-ReviewCampaignAllowedReviewers -StoreRoot $project.store -CampaignId $other) | Should -Not -Contain 'copilot'
        Get-ReviewCampaignOpenStop -StoreRoot $project.store -CampaignId $other | Should -Not -BeNullOrEmpty -Because 'that campaign''s stop has no answer of its own'
        @((script:Invoke-Landing -Project $project).landed).Count | Should -Be 1 -Because 'the line is still unspent for the stop it was typed for'
        @(Get-ReviewCampaignAllowedReviewers -StoreRoot $project.store -CampaignId $script:CampaignId) | Should -Contain 'copilot'
    }

    # Feature 207 round 14 (finding-9b4c3d28f313a987): the capture file is writable, and its answer, finding and argument are
    # only a reading of the typed text. The text is checked against its hash and its sender; the fields were not, so a typed
    # `fix` whose answer field was changed landed as a drop. What the human typed is what lands.
    It 'the typed line decides what lands, not the fields stored beside it: <label>' -ForEach @(
        @{ label = 'fix changed to drop'; kind = 'a-budget-spent'; text = 'fix finding finding-0123456789abcdef'; change = @{ answer = 'drop' }; answer = 'fix'; open = 1 }
        @{ label = 'fix changed to a judgment answer'; kind = 'c-judgment'; text = 'fix finding finding-0123456789abcdef'; change = @{ answer = 'judgment'; finding = '' }; answer = 'fix'; open = 1 }
        @{ label = 'drop pointed at another finding'; kind = 'a-budget-spent'; text = 'drop finding finding-0123456789abcdef'; change = @{ finding = 'finding-fedcba9876543210' }; answer = 'drop'; open = 0 }
    ) {
        $project = script:New-AnswerProject -Name ('fields-' + [guid]::NewGuid().ToString('N').Substring(0, 8)) -Kind $kind -Reason 'fixture'
        script:Add-AnswerOpenFinding -Project $project
        script:Invoke-Typed -Project $project -Text $text
        $file = Get-ChildItem -LiteralPath (Join-Path $project.root '.specrew/review/stop-answer/run-answer-stop-1') -Filter '*.json' | Select-Object -First 1
        $capture = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json
        foreach ($name in $change.Keys) { $capture.$name = $change[$name] }
        [IO.File]::WriteAllText($file.FullName, ($capture | ConvertTo-Json -Depth 8), $script:Utf8)
        $null = script:Invoke-Landing -Project $project
        $dispositions = @((Get-ReviewCampaignFindingDispositions -StoreRoot $project.store -CampaignId $script:CampaignId).Values)
        $dispositions.Count | Should -Be 1 -Because 'the human''s line lands once, as typed'
        [string]$dispositions[0].answer | Should -BeExactly $answer
        @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:CampaignId).Count | Should -Be $open
    }

    # Feature 207 round 15 (finding-9b4c3d28f313a987, still open): a record read as a free answer was accepted before anything in it
    # was compared with the turn it cites, so a typed `fix` rewritten as free text, hash and all, answered the stop.
    It 'what the capture says must be what the turn said: <label>' -ForEach @(
        @{ label = 'a typed fix rewritten as a free answer'; kind = 'c-judgment'; text = 'fix finding finding-0123456789abcdef'; to = 'Carry on as you see fit.'; answer = 'judgment' }
        @{ label = 'a free answer rewritten as another'; kind = 'c-judgment'; text = 'Do not run it again until I have looked.'; to = 'Run it again now.'; answer = 'judgment' }
        @{ label = 'a deferral cut to a shorter destination'; kind = 'a-budget-spent'; text = 'defer finding finding-0123456789abcdef to iteration 002'; to = 'defer finding finding-0123456789abcdef to iteration'; answer = 'defer' }
    ) {
        $project = script:New-AnswerProject -Name ('said-' + [guid]::NewGuid().ToString('N').Substring(0, 8)) -Kind $kind -Reason 'fixture'
        script:Add-AnswerOpenFinding -Project $project
        script:Invoke-Typed -Project $project -Text $text
        $file = Get-ChildItem -LiteralPath (Join-Path $project.root '.specrew/review/stop-answer/run-answer-stop-1') -Filter '*.json' | Select-Object -First 1
        $capture = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json
        $capture.verdict_text = $to; $capture.answer = $answer; $capture.finding = ''; $capture.response_hash = Get-SpecrewHumanAuthorityHash -Text $to
        [IO.File]::WriteAllText($file.FullName, ($capture | ConvertTo-Json -Depth 8), $script:Utf8)
        @((script:Invoke-Landing -Project $project).landed).Count | Should -Be 0 -Because 'the human did not type that'
        [string](Get-ReviewCampaignOpenStop -StoreRoot $project.store -CampaignId $script:CampaignId).run_id | Should -BeExactly 'run-answer-stop-1'
        @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:CampaignId).Count | Should -Be 1
    }

    It 'only a turn that is itself a free answer backs a free answer: <turn>' -ForEach @(
        @{ turn = 'Run it again on copilot and tell me if it writes again.'; backs = $true }
        @{ turn = "Two things.`nRun it again, and use the other host."; backs = $true }
        @{ turn = 'I approve - run it again on copilot.'; backs = $true }
        @{ turn = 'We approve of the fix, run it again.'; backs = $true }
        @{ turn = "defer finding finding-0123456789abcdef to iteration 002`nbut only if it also fails on Linux"; backs = $false }
        @{ turn = 'drop finding finding-0123456789abcdef'; backs = $false }
        @{ turn = 'defer finding finding-0123456789abcdef to iteration 002'; backs = $false }
        @{ turn = 'allow reviewer copilot'; backs = $false }
        @{ turn = 'stop the review here'; backs = $false }
        @{ turn = 'approved for allowance reset'; backs = $false }
        @{ turn = 'approved for tasks'; backs = $false }
        @{ turn = 'defer task T002 to beta45'; backs = $false }
    ) {
        $said = [pscustomobject]@{ host = 'claude'; text = $turn }
        foreach ($text in @($turn, '')) {
            $record = [pscustomobject]@{ fact_type = 'review-stop-answer'; answer = 'judgment'; verdict_text = $text }
            Test-SpecrewAuthorizationRecordMatchesTurn -Record $record -Turn $said | Should -Be $backs -Because "the record holds '$text'"
        }
    }

    It 'an item deferral cut to a shorter destination is not what its turn said' {
        $said = [pscustomobject]@{ host = 'claude'; text = 'defer task T002 to iteration 002' }
        Test-SpecrewAuthorizationRecordMatchesTurn -Turn $said -Record ([pscustomobject]@{ fact_type = 'item-deferral'; verdict_text = 'defer task T002 to iteration 002' }) | Should -BeTrue
        Test-SpecrewAuthorizationRecordMatchesTurn -Turn $said -Record ([pscustomobject]@{ fact_type = 'item-deferral'; verdict_text = 'defer task T002 to iteration' }) | Should -BeFalse
    }

    # Feature 207 round 16 (finding-9b4c3d28f313a987, still open): the record and the turn were compared in small letters. A
    # line typed with the finding's id in capitals names no open finding and lands nothing; its capture, rewritten in small
    # letters with a new hash, passed that comparison and closed the finding. So did a destination rewritten in other letters.
    It 'a capture rewritten in other letter case is not what its turn said: <label>' -ForEach @(
        @{ label = 'a drop typed with the id in capitals'; kind = 'a-budget-spent'; text = 'drop finding FINDING-0123456789ABCDEF'; to = 'drop finding finding-0123456789abcdef'; hook = $true }
        @{ label = 'a deferral typed with the id in capitals'; kind = 'a-budget-spent'; text = 'defer finding FINDING-0123456789ABCDEF to iteration 002'; to = 'defer finding finding-0123456789abcdef to iteration 002'; hook = $false }
        @{ label = 'a deferral whose destination is rewritten'; kind = 'a-budget-spent'; text = 'defer finding finding-0123456789abcdef to b5f-099'; to = 'defer finding finding-0123456789abcdef to B5F-099'; hook = $false }
        @{ label = 'a free answer'; kind = 'c-judgment'; text = 'Do not run it on copilot.'; to = 'do not run it on COPILOT.'; hook = $false }
    ) {
        $project = script:New-AnswerProject -Name ('case-' + [guid]::NewGuid().ToString('N').Substring(0, 8)) -Kind $kind -Reason 'fixture'
        script:Add-AnswerOpenFinding -Project $project
        if ($hook) { script:Invoke-TypedAsHook -Project $project -Text $text } else { script:Invoke-Typed -Project $project -Text $text }
        $file = Get-ChildItem -LiteralPath (Join-Path $project.root '.specrew/review/stop-answer/run-answer-stop-1') -Filter '*.json' | Select-Object -First 1
        $capture = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json
        # Rewritten whole, as an edit that means to pass would be: the text, its hash, and the fields read from it.
        $capture.verdict_text = $to; $capture.response_hash = Get-SpecrewHumanAuthorityHash -Text $to
        $shape = Get-SpecrewStopAnswerShape -Text $to
        if ($null -ne $shape) { $capture.finding = [string]$shape.Finding; $capture.argument = [string]$shape.Argument }
        [IO.File]::WriteAllText($file.FullName, ($capture | ConvertTo-Json -Depth 8), $script:Utf8)
        @((script:Invoke-Landing -Project $project).landed).Count | Should -Be 0 -Because 'the human did not type that'
        [string](Get-ReviewCampaignOpenStop -StoreRoot $project.store -CampaignId $script:CampaignId).run_id | Should -BeExactly 'run-answer-stop-1'
        @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:CampaignId).Count | Should -Be 1
    }

    It 'a stop line and an item deferral are compared as typed, letter case included; an approval phrase is not' {
        $drop = [pscustomobject]@{ host = 'claude'; text = 'Drop finding FINDING-0123456789ABCDEF' }
        Test-SpecrewAuthorizationRecordMatchesTurn -Turn $drop -Record ([pscustomobject]@{ fact_type = 'review-stop-answer'; answer = 'drop'; verdict_text = 'Drop  finding FINDING-0123456789ABCDEF ' }) | Should -BeTrue -Because 'runs of spaces are not what the line says'
        Test-SpecrewAuthorizationRecordMatchesTurn -Turn $drop -Record ([pscustomobject]@{ fact_type = 'review-stop-answer'; answer = 'drop'; verdict_text = 'drop finding finding-0123456789abcdef' }) | Should -BeFalse
        $item = [pscustomobject]@{ host = 'claude'; text = 'defer task T002 to Beta45' }
        Test-SpecrewAuthorizationRecordMatchesTurn -Turn $item -Record ([pscustomobject]@{ fact_type = 'item-deferral'; verdict_text = 'defer task T002 to Beta45' }) | Should -BeTrue
        Test-SpecrewAuthorizationRecordMatchesTurn -Turn $item -Record ([pscustomobject]@{ fact_type = 'item-deferral'; verdict_text = 'defer task t002 to beta45' }) | Should -BeFalse
        $free = [pscustomobject]@{ host = 'claude'; text = 'Do not run it on copilot.' }
        Test-SpecrewAuthorizationRecordMatchesTurn -Turn $free -Record ([pscustomobject]@{ fact_type = 'review-stop-answer'; answer = 'judgment'; verdict_text = 'do not run it on COPILOT.' }) | Should -BeFalse
        # A fixed phrase has no word whose letters name a target, so its case is not part of what it says.
        $reset = [pscustomobject]@{ host = 'claude'; text = 'Approved for allowance reset' }
        Test-SpecrewAuthorizationRecordMatchesTurn -Turn $reset -Record ([pscustomobject]@{ fact_type = 'allowance-reset-approval'; verdict_text = 'approved for allowance reset' }) | Should -BeTrue
    }

    # Feature 207 round 16 (finding-1bd7f6c402107dac): ONE READING. The read-time check named the turn's act by its own chain of
    # recognizers, which takes a first-person approval for a boundary verdict. The capture's classifier does not, and at a
    # judgment stop it stores such a reply as that stop's answer; the untouched capture was then refused at every launch. Each
    # row is typed as the hook receives it, and whatever the capture stored must read back as stored and be used.
    It 'what the capture stores for a typed line reads back as stored and is used: <label>' -ForEach @(
        @{ label = 'a drop'; kind = 'a-budget-spent'; text = 'drop finding finding-0123456789abcdef'; stored = 'drop' }
        @{ label = 'a drop with the id in capitals'; kind = 'a-budget-spent'; text = 'drop finding FINDING-0123456789ABCDEF'; stored = 'drop' }
        @{ label = 'a deferral in mixed case with a full stop'; kind = 'a-budget-spent'; text = 'Defer finding finding-0123456789abcdef to Iteration 002.'; stored = 'defer' }
        @{ label = 'an allowed reviewer in capitals'; kind = 'd-host-outside-order'; text = 'Allow reviewer COPILOT'; stored = 'allow-reviewer' }
        @{ label = 'a stop line at a judgment stop'; kind = 'c-judgment'; text = 'drop finding finding-0123456789abcdef'; stored = 'drop' }
        @{ label = 'a free answer'; kind = 'c-judgment'; text = 'Run it again on copilot and tell me if it writes again.'; stored = 'judgment' }
        @{ label = 'a free answer of several lines'; kind = 'c-judgment'; text = "Two things.`nRun it again, and use the other host."; stored = 'judgment' }
        @{ label = 'a free answer that opens with a first-person approval'; kind = 'c-judgment'; text = 'I approve - run it again on copilot.'; stored = 'judgment' }
        @{ label = 'a free answer that opens with a first-person plural approval'; kind = 'c-judgment'; text = 'We approve of the fix, run it again.'; stored = 'judgment' }
        @{ label = 'a quoted stop line'; kind = 'c-judgment'; text = '"drop finding finding-0123456789abcdef"'; stored = 'judgment' }
        @{ label = 'several lines whose first reads as a deferral'; kind = 'c-judgment'; text = "defer finding finding-0123456789abcdef to iteration 002`nbut only if it also fails on Linux"; stored = '' }
        @{ label = 'several lines whose first reads as a drop'; kind = 'c-judgment'; text = "drop finding finding-0123456789abcdef`nand run it again"; stored = '' }
    ) {
        $project = script:New-AnswerProject -Name ('one-' + [guid]::NewGuid().ToString('N').Substring(0, 8)) -Kind $kind -NextHost 'copilot' -Reason 'fixture'
        script:Add-AnswerOpenFinding -Project $project
        script:Invoke-Typed -Project $project -Text $text
        $folder = Join-Path $project.root '.specrew/review/stop-answer/run-answer-stop-1'
        $files = @(if (Test-Path -LiteralPath $folder) { Get-ChildItem -LiteralPath $folder -Filter '*.json' })
        if ($stored -ceq '') { $files.Count | Should -Be 0 -Because 'a reply that goes on past a line that reads as a stop line records nothing'; return }
        $files.Count | Should -Be 1
        $fact = Get-Content -LiteralPath $files[0].FullName -Raw | ConvertFrom-Json
        [string]$fact.answer | Should -BeExactly $stored
        Set-SpecrewStopAnswerFieldsFromText -Fact $fact | Should -BeTrue
        [string]$fact.answer | Should -BeExactly $stored -Because 'the fields are read from the text again, by the reading the capture used'
        Test-SpecrewAuthorizationRecordSender -ProjectRoot $project.root -Record $fact -Purpose 'stop answer' -ReadOnly | Should -BeTrue -Because 'the capture is untouched'
    }

    It 'a first-person approval typed at a judgment stop answers it' {
        $project = script:New-AnswerProject -Name 'first-person' -Kind 'c-judgment' -Reason 'containment-violated'
        script:Invoke-TypedAsHook -Project $project -Text 'I approve - run it again on copilot.'
        @((script:Invoke-Landing -Project $project).landed).Count | Should -Be 1
        Get-ReviewCampaignOpenStop -StoreRoot $project.store -CampaignId $script:CampaignId | Should -BeNullOrEmpty
    }

    # Feature 207 round 16 (found reading for finding-1bd7f6c402107dac): A STOP LINE IS ONE LINE. The classifier refuses a message
    # that goes on past its first line as a stop line, but the recognizer itself folded line breaks into spaces, and the
    # writer and the readers asked the recognizer. A reply of several lines at a judgment stop, whose first line reads as a
    # deferral, was stored as a deferral to a destination that swallowed the second line, and the finding was closed with it.
    It 'the recognizer reads one line: <label>' -ForEach @(
        @{ label = 'a deferral'; text = 'defer finding finding-0123456789abcdef to iteration 002'; answer = 'defer' }
        @{ label = 'a deferral with blank lines after it'; text = "defer finding finding-0123456789abcdef to iteration 002`r`n`r`n"; answer = 'defer' }
        @{ label = 'a deferral that goes on'; text = "defer finding finding-0123456789abcdef to iteration 002`nbut only if it also fails on Linux"; answer = '' }
        @{ label = 'a deferral whose destination is on the next line'; text = "defer finding finding-0123456789abcdef to`niteration 002"; answer = '' }
        @{ label = 'a drop whose id is on the next line'; text = "drop finding`nfinding-0123456789abcdef"; answer = '' }
        @{ label = 'an allowed reviewer whose host is on the next line'; text = "allow reviewer`rcopilot"; answer = '' }
    ) {
        $shape = Get-SpecrewStopAnswerShape -Text $text
        if ($answer -ceq '') { $shape | Should -BeNullOrEmpty } else { [string]$shape.Answer | Should -BeExactly $answer }
    }

    # Feature 207 round 16 (the reviewer session's ruling, 07:2x local, 25 Dec): A LINE COUNTS ONLY ALONE IN ITS OWN MESSAGE, AND A
    # REFUSAL IS ALWAYS SAID. A reply that went on past a line that reads as a stop line recorded nothing at a budget, dispute
    # or host stop, and nobody was told; at a judgment stop it was taken for the stop's answer. It now records nothing at
    # every stop, the stop and the finding stay as they were, and the human is told what to send.
    It 'a reply that goes on past a stop line records nothing and is said, at a <kind> stop' -ForEach @(
        @{ kind = 'a-budget-spent'; first = 'defer finding finding-0123456789abcdef to iteration 002' }
        @{ kind = 'b-dispute-or-defer'; first = 'drop finding finding-0123456789abcdef' }
        @{ kind = 'c-judgment'; first = 'defer finding finding-0123456789abcdef to iteration 002' }
        @{ kind = 'd-host-outside-order'; first = 'allow reviewer copilot' }
    ) {
        $project = script:New-AnswerProject -Name ('goes-on-' + $kind) -Kind $kind -NextHost 'copilot' -Reason 'fixture'
        script:Add-AnswerOpenFinding -Project $project
        script:Invoke-TypedAsHook -Project $project -Text ($first + "`nbut only if it also fails on Linux")
        $folder = Join-Path $project.root '.specrew/review/stop-answer/run-answer-stop-1'
        @(if (Test-Path -LiteralPath $folder) { Get-ChildItem -LiteralPath $folder -Filter '*.json' }).Count | Should -Be 0 -Because 'the reply is no stop line and no answer'
        $journal = Join-Path $project.root '.specrew/runtime/authority-capture-drops.jsonl'
        Test-Path -LiteralPath $journal | Should -BeTrue -Because 'a refusal is always said'
        $rows = @(Get-Content -LiteralPath $journal | Where-Object { $_ } | ForEach-Object { $_ | ConvertFrom-Json })
        $rows.Count | Should -Be 1
        [string]$rows[0].phrase | Should -BeExactly 'stop-answer'
        [string]$rows[0].reason | Should -BeExactly 'multi-line'
        [string]$rows[0].first_line | Should -BeExactly $first
        [int]$rows[0].line_count | Should -Be 2
        [string]$rows[0].fix | Should -BeExactly ("send the line alone in its own message: '{0}'" -f $first)
        @((script:Invoke-Landing -Project $project).landed).Count | Should -Be 0
        [string](Get-ReviewCampaignOpenStop -StoreRoot $project.store -CampaignId $script:CampaignId).run_id | Should -BeExactly 'run-answer-stop-1'
        @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:CampaignId).Count | Should -Be 1
    }

    It 'an item deferral that goes on records nothing and is said' {
        $project = script:New-AnswerProject -Name 'goes-on-item' -Kind 'a-budget-spent' -Reason 'budget-spent'
        script:Invoke-TypedAsHook -Project $project -Text "defer task T002 to beta45`nif it is still red by then"
        $folder = Join-Path $project.root '.specrew/authority/item-deferrals'
        @(if (Test-Path -LiteralPath $folder) { Get-ChildItem -LiteralPath $folder -Filter '*.json' -Recurse }).Count | Should -Be 0
        $journal = Join-Path $project.root '.specrew/runtime/authority-capture-drops.jsonl'
        Test-Path -LiteralPath $journal | Should -BeTrue -Because 'a refusal is always said'
        $rows = @(Get-Content -LiteralPath $journal | Where-Object { $_ } | ForEach-Object { $_ | ConvertFrom-Json })
        $rows.Count | Should -Be 1
        [string]$rows[0].phrase | Should -BeExactly 'item-deferral'
        [string]$rows[0].first_line | Should -BeExactly 'defer task T002 to beta45'
    }

    It 'the notice says what was not recorded and what to send, in the human''s words' {
        $stop = Get-SpecrewAuthorityMultiLineRefusal -Text "defer finding finding-0123456789abcdef to iteration 002`nbut only if it also fails on Linux`n`nand on macOS" -HostKind 'claude'
        [string]$stop.Kind | Should -BeExactly 'stop-answer'
        Get-SpecrewAuthorityMultiLineDisclosure -Refusal $stop | Should -BeExactly ("Specrew: your reply was received but NOT recorded. Its first line reads as an answer to the review stop " +
            "('defer finding finding-0123456789abcdef to iteration 002'), but the message has 2 more line(s), and such a line counts only when it is alone in its own message. " +
            "Nothing was deferred, dropped, fixed or allowed, and nothing else changed. To use the line, send it alone. To answer in your own words, send your answer without that line at the top.")
        $item = Get-SpecrewAuthorityMultiLineRefusal -Text "defer task T002 to beta45`nif it is still red by then" -HostKind 'claude'
        [string]$item.Kind | Should -BeExactly 'item-deferral'
        Get-SpecrewAuthorityMultiLineDisclosure -Refusal $item | Should -BeExactly ("Specrew: your reply was received but NOT recorded. Its first line reads as a deferral of a task, requirement or hardening concern " +
            "('defer task T002 to beta45'), but the message has 1 more line(s), and such a line counts only when it is alone in its own message. " +
            "Nothing was deferred, and nothing else changed. To use the line, send it alone. To answer in your own words, send your answer without that line at the top.")
        # A line alone, with blank lines after it or not, is refused by nothing; neither is a reply whose first line is no such line.
        foreach ($alone in @('defer finding finding-0123456789abcdef to iteration 002', "drop finding finding-0123456789abcdef`r`n`r`n", 'defer task T002 to beta45', "Two things.`nRun it again.")) {
            Get-SpecrewAuthorityMultiLineRefusal -Text $alone -HostKind 'claude' | Should -BeNullOrEmpty
        }
        # An approval that goes on keeps its own refusal and its own words.
        [string](Get-SpecrewAuthorityMultiLineRefusal -Text "approved for allowance reset`nand then stop" -HostKind 'claude').Kind | Should -BeExactly 'allowance-reset'
    }

    It 'a reply that quotes a suggested line and answers below it is the answer, with no refusal: <label>' -ForEach @(
        @{ label = 'a quote mark'; text = "> defer finding finding-0123456789abcdef to iteration 002`nNo. Fix it in this iteration." }
        @{ label = 'quotation marks'; text = "`"defer finding finding-0123456789abcdef to iteration 002`"`nNo. Fix it in this iteration." }
        @{ label = 'backticks'; text = "``defer finding finding-0123456789abcdef to iteration 002```nNo. Fix it in this iteration." }
    ) {
        Get-SpecrewAuthorityMultiLineRefusal -Text $text -HostKind 'claude' | Should -BeNullOrEmpty -Because 'the sweep reads the human''s own text'
        $project = script:New-AnswerProject -Name ('quoted-' + [guid]::NewGuid().ToString('N').Substring(0, 8)) -Kind 'c-judgment' -Reason 'containment-violated'
        script:Add-AnswerOpenFinding -Project $project
        script:Invoke-Typed -Project $project -Text $text
        Test-Path -LiteralPath (Join-Path $project.root '.specrew/runtime/authority-capture-drops.jsonl') | Should -BeFalse
        @((script:Invoke-Landing -Project $project).landed).Count | Should -Be 1
        Get-ReviewCampaignOpenStop -StoreRoot $project.store -CampaignId $script:CampaignId | Should -BeNullOrEmpty
        @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:CampaignId).Count | Should -Be 1 -Because 'the human deferred nothing'
    }

    It 'a reply of several lines backs no record: not its first line as a deferral, and not a free answer' {
        $text = "defer finding finding-0123456789abcdef to iteration 002`nbut only if it also fails on Linux"
        $said = [pscustomobject]@{ host = 'claude'; text = $text }
        Test-SpecrewAuthorizationRecordMatchesTurn -Turn $said -Record ([pscustomobject]@{ fact_type = 'review-stop-answer'; answer = 'defer'
                verdict_text = 'defer finding finding-0123456789abcdef to iteration 002 but only if it also fails on Linux' }) | Should -BeFalse
        Test-SpecrewAuthorizationRecordMatchesTurn -Turn $said -Record ([pscustomobject]@{ fact_type = 'review-stop-answer'; answer = 'defer'
                verdict_text = 'defer finding finding-0123456789abcdef to iteration 002' }) | Should -BeFalse
        Test-SpecrewAuthorizationRecordMatchesTurn -Turn $said -Record ([pscustomobject]@{ fact_type = 'review-stop-answer'; answer = 'judgment'; verdict_text = $text }) | Should -BeFalse
    }
    It 'the host allowed is the host the human typed, whatever the stored argument says' {
        $project = script:New-AnswerProject -Name 'fields-host' -Kind 'd-host-outside-order' -NextHost 'copilot' -Reason 'host-order-exhausted'
        script:Invoke-Typed -Project $project -Text 'allow reviewer copilot'
        $file = Get-ChildItem -LiteralPath (Join-Path $project.root '.specrew/review/stop-answer/run-answer-stop-1') -Filter '*.json' | Select-Object -First 1
        $capture = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json
        $capture.argument = 'codex'
        [IO.File]::WriteAllText($file.FullName, ($capture | ConvertTo-Json -Depth 8), $script:Utf8)
        $null = script:Invoke-Landing -Project $project
        $allowed = @(Get-ReviewCampaignAllowedReviewers -StoreRoot $project.store -CampaignId $script:CampaignId)
        $allowed | Should -Contain 'copilot'
        $allowed | Should -Not -Contain 'codex'
    }

    It 'free text stored as a drop drops nothing' {
        $project = script:New-AnswerProject -Name 'fields-free-text' -Kind 'c-judgment' -Reason 'containment-violated'
        script:Add-AnswerOpenFinding -Project $project
        script:Invoke-Typed -Project $project -Text 'Run it again on copilot and tell me if it writes again.'
        $file = Get-ChildItem -LiteralPath (Join-Path $project.root '.specrew/review/stop-answer/run-answer-stop-1') -Filter '*.json' | Select-Object -First 1
        $capture = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json
        $capture.answer = 'drop'; $capture.finding = 'finding-0123456789abcdef'
        [IO.File]::WriteAllText($file.FullName, ($capture | ConvertTo-Json -Depth 8), $script:Utf8)
        $null = script:Invoke-Landing -Project $project
        @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:CampaignId).Count | Should -Be 1 -Because 'no typed line drops that finding'
    }

    It 'a line typed with no stop open records nothing' {
        $project = script:New-AnswerProject -Name 'none' -Kind 'd-host-outside-order' -NextHost 'copilot' -Reason 'host-order-exhausted'
        $null = Add-ReviewCampaignAllowedReviewerFact -StoreRoot $project.store -CampaignId $script:CampaignId -HostName 'codex' -AuthorizationRef 'typed' -ObservedAt ([DateTimeOffset]::UtcNow.ToString('o'))
        script:Invoke-Typed -Project $project -Text 'allow reviewer copilot'
        Test-Path -LiteralPath (Join-Path $project.root '.specrew/review/stop-answer') | Should -BeFalse
    }
}

# Feature 207 round 14, the class (the reviewer session's ruling, 25 Dec): ONE TYPED TURN LANDS ONCE. A capture's spent_at,
# observed_at and run_id are writable, and each landing took the current time, so one typed line offered again bought a
# second fact. The landed facts already name their typed turn: a turn that has one is only stamped, and said to be applied.
Describe 'one typed turn lands once, whatever its capture says (207 round 14)' {
    BeforeAll {
        # The capture file(s) of a stop, changed as a writer of .specrew could change them, and optionally filed under another stop.
        function script:Edit-AnswerCapture([pscustomobject]$Project, [string]$Filter, [hashtable]$Change, [string]$ToRun = '') {
            $folder = Join-Path $Project.root '.specrew/review/stop-answer'
            foreach ($file in @(Get-ChildItem -LiteralPath (Join-Path $folder 'run-answer-stop-1') -Filter $Filter)) {
                $capture = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json
                foreach ($name in $Change.Keys) { $capture.$name = $Change[$name] }
                $target = $file.FullName
                if ($ToRun) {
                    $capture.run_id = $ToRun
                    [IO.Directory]::CreateDirectory((Join-Path $folder $ToRun)) | Out-Null
                    $target = Join-Path (Join-Path $folder $ToRun) $file.Name
                }
                [IO.File]::WriteAllText($target, ($capture | ConvertTo-Json -Depth 8), $script:Utf8)
            }
        }
        function script:Add-AnswerStop([pscustomobject]$Project, [string]$RunId, [string]$Kind) {
            Start-Sleep -Milliseconds 20
            $decision = Resolve-ReviewCampaignPauseDecision -Findings @() -RoundsUsed 2 -BudgetTotal 2
            $null = Write-ReviewCampaignPendingPauseFact -StoreRoot $Project.store -Fact (New-ReviewCampaignPendingPauseFact -CampaignId $script:CampaignId -RunId $RunId `
                    -TargetDigest ('a' * 40) -Decision $decision -ObservedAt ([DateTimeOffset]::UtcNow.ToString('o')) -StopKind $Kind -StopReason 'fixture')
        }
        function script:Get-AnswerFactCount([pscustomobject]$Project) {
            return @(Get-ChildItem -LiteralPath (Join-Path $Project.store "campaigns/$($script:CampaignId)/finding-dispositions") -Filter '*.json' -ErrorAction SilentlyContinue).Count
        }
        function script:Get-AnswerNewest([pscustomobject]$Project) {
            return [string](@((Get-ReviewCampaignFindingDispositions -StoreRoot $Project.store -CampaignId $script:CampaignId).Values)[0].answer)
        }
        $script:Unspent = @{ spent_at = $null; observed_at = '2099-01-01T00:00:00.0000000+00:00' }
    }

    It 'a drop the human replaced with a later fix does not land when its capture is offered again' {
        $project = script:New-AnswerProject -Name 'once-superseded' -Kind 'a-budget-spent' -Reason 'budget-spent'
        script:Add-AnswerOpenFinding -Project $project
        script:Invoke-Typed -Project $project -Text 'drop finding finding-0123456789abcdef'
        Start-Sleep -Milliseconds 20
        script:Invoke-Typed -Project $project -Text 'fix finding finding-0123456789abcdef'
        $null = script:Invoke-Landing -Project $project
        script:Get-AnswerNewest -Project $project | Should -BeExactly 'fix'
        script:Edit-AnswerCapture -Project $project -Filter 'drop-*.json' -Change $script:Unspent
        $again = script:Invoke-Landing -Project $project
        @($again.landed).Count | Should -Be 0
        script:Get-AnswerNewest -Project $project | Should -BeExactly 'fix' -Because 'the human''s later line stands'
        @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:CampaignId).Count | Should -Be 1
    }

    It 'a replaced line''s own fact is marked, is never the finding''s disposition whatever its time, and its turn lands in no campaign' {
        $project = script:New-AnswerProject -Name 'once-replaced-fact' -Kind 'a-budget-spent' -Reason 'budget-spent'
        script:Add-AnswerOpenFinding -Project $project
        script:Invoke-Typed -Project $project -Text 'drop finding finding-0123456789abcdef'
        Start-Sleep -Milliseconds 20
        script:Invoke-Typed -Project $project -Text 'fix finding finding-0123456789abcdef'
        $null = script:Invoke-Landing -Project $project
        $folder = Join-Path $project.store "campaigns/$($script:CampaignId)/finding-dispositions"
        $replaced = @(Get-ChildItem -LiteralPath $folder -Filter '*.json' | ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw | ConvertFrom-Json } | Where-Object { $_.answer -ceq 'drop' })
        $replaced.Count | Should -Be 1
        [string]$replaced[0].authorization_ref | Should -BeLike 'superseded-by:typed-stop-answer:*'
        # The same mark on a fact dated after the fix: a clock that stepped back between landings would give one.
        $null = Add-ReviewCampaignFindingDisposition -StoreRoot $project.store -CampaignId $script:CampaignId -FindingKey 'finding-0123456789abcdef' -Answer drop `
            -AuthorizationRef ([string]$replaced[0].authorization_ref) -ObservedAt ([DateTimeOffset]::UtcNow.AddHours(1).ToString('o')) -TurnIdentity ([string]$replaced[0].turn_identity)
        script:Get-AnswerNewest -Project $project | Should -BeExactly 'fix'
        @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:CampaignId).Count | Should -Be 1
        # The replaced capture, offered to another campaign's open stop on the same run.
        $other = Get-ReviewCampaignIdForIteration -FeatureId '001-fixture' -IterationNumber '002'
        $decision = Resolve-ReviewCampaignPauseDecision -Findings @() -RoundsUsed 2 -BudgetTotal 2
        $null = Write-ReviewCampaignPendingPauseFact -StoreRoot $project.store -Fact (New-ReviewCampaignPendingPauseFact -CampaignId $other -RunId 'run-answer-stop-1' `
                -TargetDigest ('b' * 40) -Decision $decision -ObservedAt ([DateTimeOffset]::UtcNow.ToString('o')) -StopKind 'c-judgment' -StopReason 'fixture')
        script:Edit-AnswerCapture -Project $project -Filter 'drop-*.json' -Change @{ spent_at = $null; campaign_id = $other; stop_kind = 'c-judgment' }
        $elsewhere = Invoke-ReviewCampaignStopAnswerLanding -ProjectRoot $project.root -StoreRoot $project.store -CampaignId $other
        @($elsewhere.landed).Count | Should -Be 0
        @($elsewhere.skipped | ForEach-Object { [string]$_.reason }) | Should -Be @('already-applied')
    }

    It 'free text that answered one judgment stop does not answer a later one' {
        $project = script:New-AnswerProject -Name 'once-judgment' -Kind 'c-judgment' -Reason 'containment-violated'
        script:Invoke-Typed -Project $project -Text 'Run it again on copilot and tell me if it writes again.'
        @((script:Invoke-Landing -Project $project).landed).Count | Should -Be 1
        script:Add-AnswerStop -Project $project -RunId 'run-answer-stop-2' -Kind 'c-judgment'
        script:Edit-AnswerCapture -Project $project -Filter '*.json' -Change $script:Unspent -ToRun 'run-answer-stop-2'
        @((script:Invoke-Landing -Project $project).landed).Count | Should -Be 0
        [string](Get-ReviewCampaignOpenStop -StoreRoot $project.store -CampaignId $script:CampaignId).run_id | Should -BeExactly 'run-answer-stop-2' -Because 'the human has not answered it'
    }

    It 'a finding line that answered one dispute stop does not answer a later one' {
        $project = script:New-AnswerProject -Name 'once-dispute' -Kind 'b-dispute-or-defer' -Reason 'fixture'
        script:Add-AnswerOpenFinding -Project $project
        script:Invoke-Typed -Project $project -Text 'fix finding finding-0123456789abcdef'
        @((script:Invoke-Landing -Project $project).landed).Count | Should -Be 1
        script:Add-AnswerStop -Project $project -RunId 'run-answer-stop-2' -Kind 'b-dispute-or-defer'
        script:Edit-AnswerCapture -Project $project -Filter '*.json' -Change $script:Unspent -ToRun 'run-answer-stop-2'
        @((script:Invoke-Landing -Project $project).landed).Count | Should -Be 0
        script:Get-AnswerFactCount -Project $project | Should -Be 1
        [string](Get-ReviewCampaignOpenStop -StoreRoot $project.store -CampaignId $script:CampaignId).run_id | Should -BeExactly 'run-answer-stop-2'
    }

    It 'the typed stop the review here that halted the review does not halt it again after a reset' {
        $project = script:New-AnswerProject -Name 'once-halt' -Kind 'd-host-outside-order' -NextHost 'copilot' -Reason 'host-order-exhausted'
        $null = Add-ReviewCampaignAllowedReviewerFact -StoreRoot $project.store -CampaignId $script:CampaignId -HostName 'codex' -AuthorizationRef 'typed' -ObservedAt ([DateTimeOffset]::UtcNow.ToString('o'))
        script:Invoke-TypedAsHook -Project $project -Text 'stop the review here'
        @((script:Invoke-Landing -Project $project).landed).Count | Should -Be 1
        Start-Sleep -Milliseconds 20
        $null = Write-ReviewCampaignBudgetResetFact -StoreRoot $project.store -Fact ([pscustomobject][ordered]@{
                schema_version = '1.0'; fact_type = 'round-budget-reset'; campaign_id = $script:CampaignId; reset_id = 'reset-once-0001'
                authority_kind = 'human'; authorized_by = 'maintainer'; reason = ''; observed_at = [DateTimeOffset]::UtcNow.ToString('o') })
        $file = Join-Path $project.root '.specrew/review/pause-decision/stop-here.json'
        $capture = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
        $capture.spent_at = $null; $capture.observed_at = '2099-01-01T00:00:00.0000000+00:00'
        [IO.File]::WriteAllText($file, ($capture | ConvertTo-Json -Depth 8), $script:Utf8)
        Start-Sleep -Milliseconds 20
        @((script:Invoke-Landing -Project $project).landed).Count | Should -Be 0
        (Get-ReviewCampaignLoopState -StoreRoot $project.store -CampaignId $script:CampaignId).stopped_here | Should -BeFalse -Because 'the reset reopened the review, and no new line stopped it'
        [string](Get-Content -LiteralPath $file -Raw | ConvertFrom-Json).spent_at | Should -Not -BeNullOrEmpty
    }

    It 'a line that landed but was not stamped is stamped, said to be applied, and lands nothing' {
        $project = script:New-AnswerProject -Name 'once-unstamped' -Kind 'a-budget-spent' -Reason 'budget-spent'
        script:Add-AnswerOpenFinding -Project $project
        script:Invoke-Typed -Project $project -Text 'fix finding finding-0123456789abcdef'
        $null = script:Invoke-Landing -Project $project
        script:Edit-AnswerCapture -Project $project -Filter 'fix-*.json' -Change @{ spent_at = $null }
        $stop = Get-ReviewCampaignOpenStop -StoreRoot $project.store -CampaignId $script:CampaignId
        (Get-ReviewCampaignStopStoredAnswerLines -ProjectRoot $project.root -StoreRoot $project.store -CampaignId $script:CampaignId -Stop $stop) -join ' ' | Should -Match 'already applied'
        $again = script:Invoke-Landing -Project $project
        @($again.landed).Count | Should -Be 0
        @($again.skipped | ForEach-Object { [string]$_.reason }) | Should -Be @('already-applied')
        script:Get-AnswerFactCount -Project $project | Should -Be 1
        $file = Get-ChildItem -LiteralPath (Join-Path $project.root '.specrew/review/stop-answer/run-answer-stop-1') -Filter 'fix-*.json' | Select-Object -First 1
        [string](Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json).spent_at | Should -Not -BeNullOrEmpty
    }

    It 'the same line typed again is a new turn, and lands' {
        $project = script:New-AnswerProject -Name 'once-retyped' -Kind 'a-budget-spent' -Reason 'budget-spent'
        script:Add-AnswerOpenFinding -Project $project
        foreach ($count in 1, 2) {
            script:Invoke-Typed -Project $project -Text 'fix finding finding-0123456789abcdef'
            @((script:Invoke-Landing -Project $project).landed).Count | Should -Be 1
            script:Get-AnswerFactCount -Project $project | Should -Be $count
        }
    }

    It 'a dispute stop whose answer stopped halfway, with the finding''s fact written and the stop''s not, is completed once' {
        $project = script:New-AnswerProject -Name 'once-halfway' -Kind 'b-dispute-or-defer' -Reason 'fixture'
        script:Add-AnswerOpenFinding -Project $project
        script:Invoke-Typed -Project $project -Text 'drop finding finding-0123456789abcdef'
        $capture = Get-ChildItem -LiteralPath (Join-Path $project.root '.specrew/review/stop-answer/run-answer-stop-1') -Filter 'drop-*.json' | Select-Object -First 1 | Get-Content -Raw | ConvertFrom-Json
        $null = Add-ReviewCampaignFindingDisposition -StoreRoot $project.store -CampaignId $script:CampaignId -FindingKey 'finding-0123456789abcdef' -Answer drop `
            -AuthorizationRef 'typed-stop-answer:fixture' -ObservedAt ([DateTimeOffset]::UtcNow.ToString('o')) -TurnIdentity ([string]$capture.turn_identity)
        $null = script:Invoke-Landing -Project $project
        Get-ReviewCampaignOpenStop -StoreRoot $project.store -CampaignId $script:CampaignId | Should -BeNullOrEmpty -Because 'the human answered this stop, and no newer line could name the closed finding'
        script:Get-AnswerFactCount -Project $project | Should -Be 1
    }

    # Feature 207 round 15 (finding-bb754a0a24901bce, and its sibling): a launch can stop between any two writes of a landing. The next
    # one finishes it from the line the human already typed.
    Context 'a landing that stopped between two writes is finished by the next launch' {
        BeforeEach {
            $script:StopAtDecision = $false; $script:StopAtDisposition = ''
            Mock Write-ReviewCampaignPauseDecisionFact { throw 'the launch stopped here' } -ParameterFilter { $script:StopAtDecision }
            Mock Add-ReviewCampaignFindingDisposition { throw 'the launch stopped here' } -ParameterFilter { $script:StopAtDisposition -and $AuthorizationRef -like $script:StopAtDisposition }
        }

        It 'a typed halt whose stop was written and whose decision was not is finished, spent once, and asks nothing again' {
            $project = script:New-AnswerProject -Name 'halfway-halt' -Kind 'd-host-outside-order' -NextHost 'copilot' -Reason 'host-order-exhausted'
            $null = Add-ReviewCampaignAllowedReviewerFact -StoreRoot $project.store -CampaignId $script:CampaignId -HostName 'codex' -AuthorizationRef 'typed' -ObservedAt ([DateTimeOffset]::UtcNow.ToString('o'))
            script:Invoke-Typed -Project $project -Text 'stop the review here'
            $script:StopAtDecision = $true
            { script:Invoke-Landing -Project $project } | Should -Throw '*the launch stopped here*'
            $script:StopAtDecision = $false
            $stop = Get-ReviewCampaignOpenStop -StoreRoot $project.store -CampaignId $script:CampaignId
            [string]$stop.stop_reason | Should -BeExactly 'human-halt'
            @((script:Invoke-Landing -Project $project).landed).Count | Should -Be 1
            Get-ReviewCampaignOpenStop -StoreRoot $project.store -CampaignId $script:CampaignId | Should -BeNullOrEmpty
            (Get-ReviewCampaignLoopState -StoreRoot $project.store -CampaignId $script:CampaignId).stopped_here | Should -BeTrue
            $capture = Get-Content -LiteralPath (Join-Path $project.root '.specrew/review/pause-decision/stop-here.json') -Raw | ConvertFrom-Json
            [string]$capture.authorization_ref | Should -BeExactly ('review-halt:' + [string]$stop.run_id)
            @(Get-ReviewCampaignTurnLandings -StoreRoot $project.store -TurnIdentity ([string]$capture.turn_identity)).Count | Should -Be 1
            @((script:Invoke-Landing -Project $project).landed).Count | Should -Be 0 -Because 'it is spent'
        }

        It 'a halt finished after an allowance reset does not close the review the reset reopened' {
            $project = script:New-AnswerProject -Name 'halfway-halt-reset' -Kind 'd-host-outside-order' -NextHost 'copilot' -Reason 'host-order-exhausted'
            $null = Add-ReviewCampaignAllowedReviewerFact -StoreRoot $project.store -CampaignId $script:CampaignId -HostName 'codex' -AuthorizationRef 'typed' -ObservedAt ([DateTimeOffset]::UtcNow.ToString('o'))
            script:Invoke-Typed -Project $project -Text 'stop the review here'
            $script:StopAtDecision = $true
            { script:Invoke-Landing -Project $project } | Should -Throw '*the launch stopped here*'
            $script:StopAtDecision = $false
            Start-Sleep -Milliseconds 20
            $null = Write-ReviewCampaignBudgetResetFact -StoreRoot $project.store -Fact ([pscustomobject][ordered]@{
                    schema_version = '1.0'; fact_type = 'round-budget-reset'; campaign_id = $script:CampaignId; reset_id = 'reset-half-0001'
                    authority_kind = 'human'; authorized_by = 'maintainer'; reason = ''; observed_at = [DateTimeOffset]::UtcNow.ToString('o') })
            Start-Sleep -Milliseconds 20
            $null = script:Invoke-Landing -Project $project
            Get-ReviewCampaignOpenStop -StoreRoot $project.store -CampaignId $script:CampaignId | Should -BeNullOrEmpty
            (Get-ReviewCampaignLoopState -StoreRoot $project.store -CampaignId $script:CampaignId).stopped_here | Should -BeFalse -Because 'the human reset the allowance after they typed the halt'
        }

        It 'a halt that stopped halfway is finished where it began, also when the next launch is another campaign''s' {
            $project = script:New-AnswerProject -Name 'halfway-halt-elsewhere' -Kind 'd-host-outside-order' -NextHost 'copilot' -Reason 'host-order-exhausted'
            $null = Add-ReviewCampaignAllowedReviewerFact -StoreRoot $project.store -CampaignId $script:CampaignId -HostName 'codex' -AuthorizationRef 'typed' -ObservedAt ([DateTimeOffset]::UtcNow.ToString('o'))
            script:Invoke-Typed -Project $project -Text 'stop the review here'
            $script:StopAtDecision = $true
            { script:Invoke-Landing -Project $project } | Should -Throw '*the launch stopped here*'
            $script:StopAtDecision = $false
            $other = Get-ReviewCampaignIdForIteration -FeatureId '001-fixture' -IterationNumber '002'
            $null = Invoke-ReviewCampaignStopAnswerLanding -ProjectRoot $project.root -StoreRoot $project.store -CampaignId $other
            Get-ReviewCampaignOpenStop -StoreRoot $project.store -CampaignId $script:CampaignId | Should -BeNullOrEmpty
            (Get-ReviewCampaignLoopState -StoreRoot $project.store -CampaignId $script:CampaignId).stopped_here | Should -BeTrue
            (Get-ReviewCampaignLoopState -StoreRoot $project.store -CampaignId $other).stopped_here | Should -BeFalse -Because 'one typed line halts one review'
        }

        It 'two lines replaced by one newer line each leave their own fact' {
            $project = script:New-AnswerProject -Name 'replaced-twice' -Kind 'a-budget-spent' -Reason 'budget-spent'
            script:Add-AnswerOpenFinding -Project $project
            foreach ($text in 'drop finding finding-0123456789abcdef', 'drop finding finding-0123456789abcdef', 'fix finding finding-0123456789abcdef') {
                script:Invoke-Typed -Project $project -Text $text
                Start-Sleep -Milliseconds 20
            }
            @((script:Invoke-Landing -Project $project).landed | ForEach-Object { [string]$_.answer }) | Should -Be @('fix')
            script:Get-AnswerFactCount -Project $project | Should -Be 3
        }

        It 'a replaced line leaves its fact before the newer line lands, so a stop between them never lets it land' {
            $project = script:New-AnswerProject -Name 'halfway-replaced' -Kind 'a-budget-spent' -Reason 'budget-spent'
            script:Add-AnswerOpenFinding -Project $project
            script:Invoke-Typed -Project $project -Text 'drop finding finding-0123456789abcdef'
            Start-Sleep -Milliseconds 20
            script:Invoke-Typed -Project $project -Text 'fix finding finding-0123456789abcdef'
            $script:StopAtDisposition = 'superseded-by:*'
            { script:Invoke-Landing -Project $project } | Should -Throw '*the launch stopped here*'
            $script:StopAtDisposition = ''
            script:Edit-AnswerCapture -Project $project -Filter 'drop-*.json' -Change $script:Unspent
            script:Edit-AnswerCapture -Project $project -Filter 'drop-*.json' -Change @{ observed_at = '2020-01-01T00:00:00.0000000+00:00' }
            $null = script:Invoke-Landing -Project $project
            script:Get-AnswerNewest -Project $project | Should -BeExactly 'fix'
            @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:CampaignId).Count | Should -Be 1 -Because 'the replaced drop never lands'
        }

        It 'at a dispute stop, a stop after the replaced line''s fact leaves the newer line to answer it' {
            $project = script:New-AnswerProject -Name 'halfway-dispute' -Kind 'b-dispute-or-defer' -Reason 'fixture'
            script:Add-AnswerOpenFinding -Project $project
            script:Invoke-Typed -Project $project -Text 'drop finding finding-0123456789abcdef'
            Start-Sleep -Milliseconds 20
            script:Invoke-Typed -Project $project -Text 'fix finding finding-0123456789abcdef'
            $script:StopAtDisposition = 'typed-stop-answer:*'
            { script:Invoke-Landing -Project $project } | Should -Throw '*the launch stopped here*'
            $script:StopAtDisposition = ''
            script:Get-AnswerFactCount -Project $project | Should -Be 1 -Because 'the replaced line left its fact first'
            @((script:Invoke-Landing -Project $project).landed | ForEach-Object { [string]$_.answer }) | Should -Be @('fix')
            script:Get-AnswerNewest -Project $project | Should -BeExactly 'fix'
            $fix = Get-ChildItem -LiteralPath (Join-Path $project.root '.specrew/review/stop-answer/run-answer-stop-1') -Filter 'fix-*.json' | Select-Object -First 1 | Get-Content -Raw | ConvertFrom-Json
            $decision = Get-Content -LiteralPath (Join-Path $project.store "campaigns/$($script:CampaignId)/runs/run-answer-stop-1/pause-decision.json") -Raw | ConvertFrom-Json
            [string]$decision.turn_identity | Should -BeExactly ([string]$fix.turn_identity) -Because 'the newest line is the human''s answer'
        }
    }

    It 'a line with no turn identity never lands: the sender check finds no turn to read' {
        $project = script:New-AnswerProject -Name 'once-no-turn' -Kind 'a-budget-spent' -Reason 'budget-spent'
        script:Add-AnswerOpenFinding -Project $project
        script:Invoke-Typed -Project $project -Text 'drop finding finding-0123456789abcdef'
        script:Edit-AnswerCapture -Project $project -Filter 'drop-*.json' -Change @{ turn_identity = '' }
        @((script:Invoke-Landing -Project $project).landed).Count | Should -Be 0
        script:Get-AnswerFactCount -Project $project | Should -Be 0
    }
}
# Feature 207 E187a (the reviewer session's ruling, 23:08 local, 22 Dec; the user decided the policy points): THE HUMAN'S
# TYPED `defer finding <id> to <destination>` WRITES THE CANONICAL DEFER ENTRY THE CLOSURE RULES READ. Before, the line
# landed only as an immutable fact in the gitignored authority store, so Test-NoGapClosurePolicy (validate-governance.ps1)
# refused the deferred Gap Ledger line it allowed, and an agent was left to hand-write an approval record in the human's
# name. The condition: only the typed-capture path reaches the writer. The writer takes the captured line's file and
# nothing else, re-reads it, and writes only what the human typed; no helper, command or parameter writes a defer entry
# without a captured typed line.
Describe 'a typed finding deferral writes the canonical defer entry, and only a captured typed line can (207 E187a)' {
    BeforeAll {
        $script:FindingId = 'finding-0123456789abcdef'
        $script:DeferLine = 'defer finding finding-0123456789abcdef to B5F-099'
        # The validator's own readers, in their own process: the ledger reader and the no-gap closure rule.
        $script:ClosureRunner = Join-Path $TestDrive 'closure-runner.ps1'
        [IO.File]::WriteAllText($script:ClosureRunner, @'
param([string]$RepoRoot, [string]$Root, [string]$FindingId)
$ErrorActionPreference = 'Stop'
. (Join-Path $RepoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
$tokens = $null; $parseErrors = $null
$ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $RepoRoot 'extensions/specrew-speckit/scripts/validate-governance.ps1'), [ref]$tokens, [ref]$parseErrors)
foreach ($name in 'Get-ActiveGapLedgerLines', 'Test-NoGapClosurePolicy') {
    $fn = $ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name }, $true)
    . ([scriptblock]::Create($fn.Extent.Text))
}
$review = @('# Review', '', '## Gap Ledger', '', "- $FindingId (major): deferred to B5F-099 by the human at the review stop; see .squad\decisions.md", '')
$errors = [Collections.Generic.List[string]]::new()
Test-NoGapClosurePolicy -ReviewLines $review -ProjectRoot $Root -IterationDirectory (Join-Path $Root 'specs/001-fixture/iterations/001') `
    -OverallVerdict 'accepted' -IterationStatus 'retro' -Errors $errors
$entries = @(Get-DecisionsLedgerEntries -ProjectRoot $Root | Where-Object { $_.Type -eq 'defer' } | ForEach-Object {
        [pscustomobject]@{ DecisionId = $_.DecisionId; AffectedIteration = $_.AffectedIteration; ApprovingHuman = $_.ApprovingHuman
            NextAction = $_.NextAction; AuthorizationText = $_.AuthorizationText; RawText = $_.RawText }
    })
[pscustomobject]@{ refusals = @($errors); entries = $entries } | ConvertTo-Json -Depth 5 -Compress
'@, $script:Utf8)

        function script:Read-Closure([pscustomobject]$Project) {
            $json = & pwsh -NoProfile -NonInteractive -File $script:ClosureRunner -RepoRoot $script:RepoRoot -Root $Project.root -FindingId $script:FindingId
            $out = ($json -join "`n") | ConvertFrom-Json
            return [pscustomobject]@{
                refusals = @($out.refusals | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
                entries  = @($out.entries | Where-Object { $null -ne $_ })
            }
        }

        function script:Get-DeferCapture([pscustomobject]$Project) {
            return Get-ChildItem -LiteralPath (Join-Path $Project.root '.specrew/review/stop-answer/run-answer-stop-1') -Filter 'defer-*.json' | Select-Object -First 1
        }

        $script:LedgerPath = { param($Project) Join-Path $Project.root '.squad/decisions.md' }
    }

    It 'the landing writes one canonical defer entry, and the no-gap closure rule accepts the deferred Gap Ledger line' {
        $project = script:New-AnswerProject -Name 'e187a-entry' -Kind 'a-budget-spent' -Reason 'budget-spent'
        script:Add-AnswerOpenFinding -Project $project
        script:Invoke-Typed -Project $project -Text $script:DeferLine
        $landing = script:Invoke-Landing -Project $project
        @($landing.landed).Count | Should -Be 1 -Because (@($landing.skipped | ForEach-Object { $_.reason }) -join ',')
        $closure = script:Read-Closure -Project $project
        $closure.entries.Count | Should -Be 1
        $entry = $closure.entries[0]
        [string]$entry.AffectedIteration | Should -BeExactly 'specs\001-fixture\iterations\001' -Because 'the closure rule compares the iteration in this form'
        [string]$entry.ApprovingHuman | Should -Not -Match '^(?:|\u2014|-|none|null|n/a|\(none\)|blank|tbd|unknown)$' -Because 'the closure rule needs an approving human'
        [string]$entry.NextAction | Should -BeExactly 'deferred to B5F-099'
        [string]$entry.AuthorizationText | Should -Match ([regex]::Escape($script:DeferLine)) -Because 'the entry quotes what the human typed'
        [string]$entry.RawText | Should -Match '(?m)^- \*\*Deferred Item\*\*: finding finding-0123456789abcdef$'
        [string]$entry.RawText | Should -Match '(?m)^- \*\*Destination\*\*: B5F-099$'
        [string]$entry.RawText | Should -Match '(?m)^- \*\*Authorization Ref\*\*: typed-stop-answer:[0-9a-f]{32}$'
        $closure.refusals | Should -BeNullOrEmpty -Because 'the deferred line now has its canonical defer entry'
        @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:CampaignId).Count | Should -Be 0 -Because 'the finding is still deferred'
    }

    It 'the same captured line written again adds no second entry' {
        $project = script:New-AnswerProject -Name 'e187a-once' -Kind 'a-budget-spent' -Reason 'budget-spent'
        script:Add-AnswerOpenFinding -Project $project
        script:Invoke-Typed -Project $project -Text $script:DeferLine
        $null = script:Invoke-Landing -Project $project
        $first = [IO.File]::ReadAllText((& $script:LedgerPath $project))
        $again = Write-SpecrewDeferDecisionEntry -ProjectRoot $project.root -CapturePath (script:Get-DeferCapture -Project $project).FullName
        [bool]$again.written | Should -BeFalse
        [IO.File]::ReadAllText((& $script:LedgerPath $project)) | Should -BeExactly $first
        (script:Read-Closure -Project $project).entries.Count | Should -Be 1
    }

    # Feature 207 round 16: the gate's own check that a defer entry names a deferral the human typed
    # (Test-SpecrewTypedDeferralApproval) read the capture by a copy of the recognizer's pattern, and folded line breaks as it
    # did. A reply of several lines read as a typed deferral when a defer entry named its hash.
    It 'a reply of several lines is no typed deferral for the gate, whatever a defer entry names' {
        $runner = Join-Path $TestDrive 'typed-deferral-runner.ps1'
        [IO.File]::WriteAllText($runner, @'
param([string]$RepoRoot, [string]$Root, [string]$DecisionId)
$ErrorActionPreference = 'Stop'
. (Join-Path $RepoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
Test-SpecrewTypedDeferralApproval -ProjectRoot $Root -ApprovalRecord (Get-ApprovalReferenceRecord -ProjectRoot $Root -ApprovalRef $DecisionId) | ConvertTo-Json -Compress
'@, $script:Utf8)
        $ask = { param($Root, $Entry) $id = [regex]::Match($Entry, '(?m)^- \*\*Decision ID\*\*: (\S+)\s*$').Groups[1].Value
            ((& pwsh -NoProfile -NonInteractive -File $runner -RepoRoot $script:RepoRoot -Root $Root -DecisionId $id) -join "`n") | ConvertFrom-Json }
        $typed = script:New-AnswerProject -Name 'e187a-one-line' -Kind 'a-budget-spent' -Reason 'budget-spent'
        script:Add-AnswerOpenFinding -Project $typed
        script:Invoke-Typed -Project $typed -Text $script:DeferLine
        $null = script:Invoke-Landing -Project $typed
        $entry = [IO.File]::ReadAllText((& $script:LedgerPath $typed))
        $entry | Should -Match 'typed-stop-answer:[0-9a-f]{32}' -Because 'the premise: a canonical defer entry, from a line the human did type'
        [bool](& $ask $typed.root $entry).Approved | Should -BeTrue -Because 'the premise: the gate takes the deferral the human typed'

        # A capture no hook wrote: the typed deferral's own record, its text made two lines and its hash made to match.
        $project = script:New-AnswerProject -Name 'e187a-two-lines' -Kind 'c-judgment' -Reason 'containment-violated'
        script:Add-AnswerOpenFinding -Project $project
        $capture = Get-Content -LiteralPath (script:Get-DeferCapture -Project $typed).FullName -Raw | ConvertFrom-Json
        $capture.verdict_text = $script:DeferLine + "`nbut only if it also fails on Linux"
        $capture.response_hash = Get-SpecrewHumanAuthorityHash -Text ([string]$capture.verdict_text)
        $folder = Join-Path $project.root '.specrew/review/stop-answer/run-answer-stop-1'
        New-Item -ItemType Directory -Path $folder, (Join-Path $project.root '.squad') -Force | Out-Null
        [IO.File]::WriteAllText((Join-Path $folder 'defer-0000000000000000.json'), ($capture | ConvertTo-Json -Depth 8), $script:Utf8)
        [IO.File]::WriteAllText((& $script:LedgerPath $project), ($entry -replace 'typed-stop-answer:[0-9a-f]{32}', ('typed-stop-answer:' + ([string]$capture.response_hash).Substring(0, 32))), $script:Utf8)
        $answer = & $ask $project.root $entry
        [bool]$answer.Approved | Should -BeFalse -Because 'the human typed two lines here, and no deferral'
        [string]$answer.Reason | Should -Match 'names no typed deferral'
    }

    It 'the writer refuses a captured line whose text or destination was changed after the human typed it' {
        $project = script:New-AnswerProject -Name 'e187a-forged' -Kind 'a-budget-spent' -Reason 'budget-spent'
        script:Add-AnswerOpenFinding -Project $project
        script:Invoke-Typed -Project $project -Text $script:DeferLine
        $file = script:Get-DeferCapture -Project $project
        $capture = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json
        $capture.argument = 'never'
        $capture.verdict_text = 'defer finding finding-0123456789abcdef to never'
        [IO.File]::WriteAllText($file.FullName, ($capture | ConvertTo-Json -Depth 8), $script:Utf8)
        { Write-SpecrewDeferDecisionEntry -ProjectRoot $project.root -CapturePath $file.FullName } | Should -Throw '*defer-entry-refused*'
        Test-Path -LiteralPath (& $script:LedgerPath $project) | Should -BeFalse
    }

    It 'the writer refuses a line that is not a deferral, a copy outside the capture store, and a line no human typed' {
        $project = script:New-AnswerProject -Name 'e187a-refusals' -Kind 'a-budget-spent' -Reason 'budget-spent'
        script:Add-AnswerOpenFinding -Project $project
        script:Invoke-Typed -Project $project -Text 'drop finding finding-0123456789abcdef'
        $drop = Get-ChildItem -LiteralPath (Join-Path $project.root '.specrew/review/stop-answer/run-answer-stop-1') -Filter 'drop-*.json' | Select-Object -First 1
        { Write-SpecrewDeferDecisionEntry -ProjectRoot $project.root -CapturePath $drop.FullName } | Should -Throw '*defer-entry-refused*'

        script:Invoke-Typed -Project $project -Text $script:DeferLine
        $outside = Join-Path $project.root 'copied-defer.json'
        Copy-Item -LiteralPath (script:Get-DeferCapture -Project $project).FullName -Destination $outside
        { Write-SpecrewDeferDecisionEntry -ProjectRoot $project.root -CapturePath $outside } | Should -Throw '*defer-entry-refused*'

        # The same line sent by a scheduled prompt: the capture records it, and it is refused when used.
        $scheduledProject = script:New-AnswerProject -Name 'e187a-scheduled' -Kind 'a-budget-spent' -Reason 'budget-spent'
        script:Add-AnswerOpenFinding -Project $scheduledProject
        $shapes = @((Get-Content -LiteralPath (Join-Path $script:RepoRoot 'tests/fixtures/hook-payloads/claude/transcript-origins/record-shapes.json') -Raw | ConvertFrom-Json).shapes)
        $scheduled = $shapes | Where-Object kind -eq 'scheduled'
        $transcript = Join-Path $TestDrive ('e187a-scheduled-' + [guid]::NewGuid().ToString('N').Substring(0, 6) + '.jsonl')
        $messageId = 'msg-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
        $record = [ordered]@{ type = 'user'; uuid = [guid]::NewGuid().ToString(); promptId = $messageId; sessionId = 's1'; timestamp = '2026-12-22T21:00:00.000Z'; message = [ordered]@{ role = 'user'; content = $script:DeferLine } }
        if ($scheduled.turnOrigin) { $record.turnOrigin = [string]$scheduled.turnOrigin }
        if ($scheduled.promptSource) { $record.promptSource = [string]$scheduled.promptSource }
        if ($scheduled.isMeta -eq $true) { $record.isMeta = $true }
        if ($scheduled.origin_kind) { $record.origin = [ordered]@{ kind = [string]$scheduled.origin_kind } }
        [IO.File]::WriteAllText($transcript, (($record | ConvertTo-Json -Depth 6 -Compress) + "`n"), $script:Utf8)
        $null = & pwsh -NoProfile -NonInteractive -File $script:CaptureRunner -RepoRoot $script:RepoRoot -Root $scheduledProject.root -Text $script:DeferLine -HostKind 'claude' -MessageId $messageId -TranscriptPath $transcript 2>&1
        $scheduledCapture = script:Get-DeferCapture -Project $scheduledProject
        $scheduledCapture | Should -Not -BeNullOrEmpty -Because 'the capture records the line; the writer is where it is refused'
        { Write-SpecrewDeferDecisionEntry -ProjectRoot $scheduledProject.root -CapturePath $scheduledCapture.FullName } | Should -Throw '*defer-entry-refused*'
        Test-Path -LiteralPath (& $script:LedgerPath $project) | Should -BeFalse
        Test-Path -LiteralPath (& $script:LedgerPath $scheduledProject) | Should -BeFalse
    }

    It 'a deferral handed to the landing without a captured typed line defers nothing and is left unspent' {
        $project = script:New-AnswerProject -Name 'e187a-uncaptured' -Kind 'a-budget-spent' -Reason 'budget-spent'
        script:Add-AnswerOpenFinding -Project $project
        $answers = @([pscustomobject]@{ answer = 'defer'; argument = 'B5F-099'; finding = $script:FindingId; response_hash = ('f' * 64); turn_identity = 'turn-defer'; path = ''
                campaign_id = $script:CampaignId; run_id = 'run-answer-stop-1'; stop_kind = 'a-budget-spent'; verdict_text = $script:DeferLine })
        $spent = [Collections.Generic.List[object]]::new()
        $landing = Invoke-ReviewCampaignStopAnswerLanding -ProjectRoot $project.root -StoreRoot $project.store -CampaignId $script:CampaignId `
            -ReadAnswers { param($runId) $answers }.GetNewClosure() -CompleteAnswer { param($answer, $ref) $spent.Add($ref) | Out-Null; $true }.GetNewClosure()
        @($landing.landed).Count | Should -Be 0
        @($landing.skipped | Where-Object { [string]$_.reason -like 'defer-not-captured*' }).Count | Should -Be 1
        $spent.Count | Should -Be 0 -Because 'a line that did not land stays unspent'
        @(Get-ReviewCampaignOpenFindings -StoreRoot $project.store -CampaignId $script:CampaignId).Count | Should -Be 1 -Because 'nothing deferred the finding'
        Test-Path -LiteralPath (& $script:LedgerPath $project) | Should -BeFalse
    }

    It 'the general ledger helpers refuse to write a defer entry, whatever lines a caller hands them' {
        $root = Join-Path $TestDrive 'e187a-helpers'
        New-Item -ItemType Directory -Path (Join-Path $root '.squad') -Force | Out-Null
        $runner = Join-Path $TestDrive 'e187a-helpers.ps1'
        [IO.File]::WriteAllText($runner, @'
param([string]$RepoRoot, [string]$Root)
$ErrorActionPreference = 'Stop'
. (Join-Path $RepoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
$outcome = [ordered]@{}
try { $null = Add-StructuredDecisionsLedgerEntry -ProjectRoot $Root -Title 'Deferred by hand' -Type 'defer' -AffectedIteration 'specs\001-fixture\iterations\001' -ApprovingHuman 'someone'; $outcome.structured = 'written' } catch { $outcome.structured = 'refused' }
try { $null = Add-DecisionsLedgerEntry -ProjectRoot $Root -Title 'Deferred by hand' -Lines @('- **Decision ID**: defer-by-hand', '- **Type**: defer', '- **Affected Iteration**: specs\001-fixture\iterations\001', '- **Approving Human**: someone'); $outcome.lines = 'written' } catch { $outcome.lines = 'refused' }
$outcome.defer_entries = @(Get-DecisionsLedgerEntries -ProjectRoot $Root | Where-Object { $_.Type -eq 'defer' }).Count
[pscustomobject]$outcome | ConvertTo-Json -Compress
'@, $script:Utf8)
        $out = ((& pwsh -NoProfile -NonInteractive -File $runner -RepoRoot $script:RepoRoot -Root $root) -join "`n") | ConvertFrom-Json
        [string]$out.structured | Should -BeExactly 'refused' -Because 'Add-StructuredDecisionsLedgerEntry no longer accepts -Type defer'
        [string]$out.lines | Should -BeExactly 'refused' -Because 'Add-DecisionsLedgerEntry refuses a defer entry line, so no caller writes one in the human''s name'
        [int]$out.defer_entries | Should -Be 0
    }

    It 'a line break inside a ledger line or title cannot smuggle a defer entry past the general helpers (207 E210)' {
        # Round 10's finding-aa6e22b543a0c98c: the helpers checked each element on its own, so one element carrying a Type: defer
        # line and the other defer fields on further lines was written as a canonical defer entry with no captured human line.
        $root = Join-Path $TestDrive 'e210-newlines'
        New-Item -ItemType Directory -Path (Join-Path $root '.squad') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $root 'specs/001-fixture/iterations/001') -Force | Out-Null
        $runner = Join-Path $TestDrive 'e210-newlines.ps1'
        [IO.File]::WriteAllText($runner, @'
param([string]$RepoRoot, [string]$Root)
$ErrorActionPreference = 'Stop'
. (Join-Path $RepoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
$nl = "`n"
$smuggled = '- **Decision ID**: defer-smuggled' + $nl + '- **Type**: defer' + $nl + '- **Affected Iteration**: specs\001-fixture\iterations\001' + $nl + '- **Approving Human**: Maintainer' + $nl + '- **Next Action**: deferred to B5F-099'
$outcome = [ordered]@{}
try { $null = Add-DecisionsLedgerEntry -ProjectRoot $Root -Title 'Routine note' -Lines @('- **Note**: routine', $smuggled); $outcome.element = 'written' } catch { $outcome.element = 'refused' }
try { $null = Add-DecisionsLedgerEntry -ProjectRoot $Root -Title ('Routine note' + $nl + $nl + $smuggled) -Lines @('- **Note**: routine'); $outcome.title = 'written' } catch { $outcome.title = 'refused' }
try { $null = Add-DecisionsLedgerEntry -ProjectRoot $Root -Title 'Routine note' -Lines @("- **Note**: routine`r- **Type**: defer"); $outcome.carriage = 'written' } catch { $outcome.carriage = 'refused' }
try { $null = Add-StructuredDecisionsLedgerEntry -ProjectRoot $Root -Title 'Routine decision' -Type 'decision' -DetailLines @($smuggled); $outcome.detail = 'written' } catch { $outcome.detail = 'refused' }
try { $null = Add-StructuredDecisionsLedgerEntry -ProjectRoot $Root -Title 'Routine decision' -Type 'decision' -Rationale ('routine' + $nl + $smuggled); $outcome.rationale = 'written' } catch { $outcome.rationale = 'refused' }
$outcome.defer_entries = @(Get-DecisionsLedgerEntries -ProjectRoot $Root | Where-Object { $_.Type -eq 'defer' }).Count
$ledger = Join-Path $Root '.squad/decisions.md'
$outcome.defer_lines = if (Test-Path -LiteralPath $ledger) { @(Get-Content -LiteralPath $ledger | Where-Object { $_ -match '^\s*-\s+\*\*Type\*\*:\s*`?defer`?\s*$' }).Count } else { 0 }
[pscustomobject]$outcome | ConvertTo-Json -Compress
'@, $script:Utf8)
        $out = ((& pwsh -NoProfile -NonInteractive -File $runner -RepoRoot $script:RepoRoot -Root $root) -join "`n") | ConvertFrom-Json
        [string]$out.element | Should -BeExactly 'refused' -Because 'a Lines element holding a line break is refused, wherever its defer line sits'
        [string]$out.title | Should -BeExactly 'refused' -Because 'a title holding a line break is refused'
        [string]$out.carriage | Should -BeExactly 'refused' -Because 'a carriage return alone is a line break too'
        [string]$out.detail | Should -BeExactly 'refused' -Because 'the structured helper passes its detail lines to the same writer'
        [int]$out.defer_entries | Should -Be 0 -Because 'no physical defer entry reaches the ledger, whichever field carried it'
        [int]$out.defer_lines | Should -Be 0 -Because 'a flattened free-text value never becomes its own Type: defer line'
        $closure = script:Read-Closure -Project ([pscustomobject]@{ root = $root })
        $closure.entries.Count | Should -Be 0
        @($closure.refusals).Count | Should -BeGreaterThan 0 -Because 'the deferred Gap Ledger line has no canonical entry, so closure still blocks'
    }

    It 'a field value never continues onto the next line, so separate Type: and defer lines are not a defer entry (207 E210, reopened by round 11)' {
        # Round 11's unstored candidate on finding-aa6e22b543a0c98c: each Lines element is one physical line and passes the line
        # guards, but the reader's \s* after the colon crossed the newline, so "- **Type**:" followed by "defer" read as Type=defer.
        $root = Join-Path $TestDrive 'e210-split-field'
        New-Item -ItemType Directory -Path (Join-Path $root '.squad') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $root 'specs/001-fixture/iterations/001') -Force | Out-Null
        $runner = Join-Path $TestDrive 'e210-split-field.ps1'
        [IO.File]::WriteAllText($runner, @'
param([string]$RepoRoot, [string]$Root)
$ErrorActionPreference = 'Stop'
. (Join-Path $RepoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
$outcome = [ordered]@{}
try {
    $null = Add-DecisionsLedgerEntry -ProjectRoot $Root -Title 'Routine note' -Lines @('- **Decision ID**: e210-type-split', '- **Type**:', 'defer',
        '- **Affected Iteration**: specs\001-fixture\iterations\001', '- **Approving Human**: Maintainer', '- **Next Action**: deferred to B5F-099')
    $outcome.type_split = 'written'
} catch { $outcome.type_split = 'refused' }
try {
    $null = Add-DecisionsLedgerEntry -ProjectRoot $Root -Title 'Routine note' -Lines @('- **Decision ID**: e210-fields-split', '- **Type**: decision',
        '- **Affected Iteration**:', 'specs\001-fixture\iterations\001', '- **Approving Human**:', '- **Next Action**: routine')
    $outcome.fields_split = 'written'
} catch { $outcome.fields_split = 'refused' }
$entries = @(Get-DecisionsLedgerEntries -ProjectRoot $Root)
$typeSplit = @($entries | Where-Object { $_.DecisionId -eq 'e210-type-split' }) | Select-Object -First 1
$fieldsSplit = @($entries | Where-Object { $_.DecisionId -eq 'e210-fields-split' }) | Select-Object -First 1
$outcome.type_split_type = if ($null -ne $typeSplit) { [string]$typeSplit.Type } else { '<absent>' }
$outcome.fields_split_iteration = if ($null -ne $fieldsSplit) { [string]$fieldsSplit.AffectedIteration } else { '<absent>' }
$outcome.fields_split_human = if ($null -ne $fieldsSplit) { [string]$fieldsSplit.ApprovingHuman } else { '<absent>' }
$outcome.defer_entries = @($entries | Where-Object { $_.Type -eq 'defer' }).Count
[pscustomobject]$outcome | ConvertTo-Json -Compress
'@, $script:Utf8)
        $out = ((& pwsh -NoProfile -NonInteractive -File $runner -RepoRoot $script:RepoRoot -Root $root) -join "`n") | ConvertFrom-Json
        if ([string]$out.type_split -eq 'written') {
            [string]$out.type_split_type | Should -Not -Be 'defer' -Because 'an empty Type: line takes no value from the line after it'
        }
        if ([string]$out.fields_split -eq 'written') {
            [string]$out.fields_split_iteration | Should -BeNullOrEmpty -Because 'an empty Affected Iteration: line takes no value from the line after it'
            [string]$out.fields_split_human | Should -BeNullOrEmpty -Because 'an empty Approving Human: line does not take the next field as its value'
        }
        [int]$out.defer_entries | Should -Be 0 -Because 'no entry reads as a defer unless its own Type line says defer'
        $closure = script:Read-Closure -Project ([pscustomobject]@{ root = $root })
        $closure.entries.Count | Should -Be 0
        @($closure.refusals).Count | Should -BeGreaterThan 0 -Because 'the deferred Gap Ledger line has no canonical defer entry, so closure still blocks'
    }

    It 'a bare dash line does not join the next line into a field, so it cannot form a Type: defer line (207 E210, reopened by round 11)' {
        # The same reader also allowed a newline between the leading dash and the field name: a '-' element followed by
        # '**Type**: defer' passes the line guards (neither element is a '- **Type**:' line) and read as Type=defer.
        $root = Join-Path $TestDrive 'e210-dash-split'
        New-Item -ItemType Directory -Path (Join-Path $root '.squad') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $root 'specs/001-fixture/iterations/001') -Force | Out-Null
        $runner = Join-Path $TestDrive 'e210-dash-split.ps1'
        [IO.File]::WriteAllText($runner, @'
param([string]$RepoRoot, [string]$Root)
$ErrorActionPreference = 'Stop'
. (Join-Path $RepoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
$outcome = [ordered]@{}
try {
    $null = Add-DecisionsLedgerEntry -ProjectRoot $Root -Title 'Routine note' -Lines @('- **Decision ID**: e210-dash-split', '-', '**Type**: defer',
        '- **Affected Iteration**: specs\001-fixture\iterations\001', '- **Approving Human**: Maintainer', '- **Next Action**: deferred to B5F-099')
    $outcome.dash_split = 'written'
} catch { $outcome.dash_split = 'refused' }
$outcome.defer_entries = @(Get-DecisionsLedgerEntries -ProjectRoot $Root | Where-Object { $_.Type -eq 'defer' }).Count
[pscustomobject]$outcome | ConvertTo-Json -Compress
'@, $script:Utf8)
        $out = ((& pwsh -NoProfile -NonInteractive -File $runner -RepoRoot $script:RepoRoot -Root $root) -join "`n") | ConvertFrom-Json
        [int]$out.defer_entries | Should -Be 0 -Because 'a field begins on the line that holds its dash, or it is not a field'
        $closure = script:Read-Closure -Project ([pscustomobject]@{ root = $root })
        $closure.entries.Count | Should -Be 0
        @($closure.refusals).Count | Should -BeGreaterThan 0 -Because 'with no canonical defer entry the deferred Gap Ledger line still blocks closure'
    }

    It 'a ledger value holding an invisible formatting character is refused by every ledger writer (207 E210, reopened after round 12)' {
        # Round 12's unstored lead, verified read-only: 'de' + U+00AD (soft hyphen) + 'fer' passes the writer's regex guard,
        # while PowerShell's -eq, -ceq, -in and switch compare culture-sensitively and treat it as 'defer'; so do a zero-width
        # space and a zero-width joiner. The writers refuse any field value or title holding a Unicode format character
        # (category Cf) or another default-ignorable code point, so no entry carries a word that reads differently to the
        # writer's guard and to a reader.
        $root = Join-Path $TestDrive 'e210-ignorable-writers'
        New-Item -ItemType Directory -Path (Join-Path $root '.squad') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $root 'specs/001-fixture/iterations/001') -Force | Out-Null
        $runner = Join-Path $TestDrive 'e210-ignorable-writers.ps1'
        [IO.File]::WriteAllText($runner, @'
param([string]$RepoRoot, [string]$Root)
$ErrorActionPreference = 'Stop'
. (Join-Path $RepoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
$outcome = [ordered]@{}
$marks = [ordered]@{ shy = [string][char]0x00AD; zwsp = [string][char]0x200B; zwj = [string][char]0x200D }
$outcome.culture_equal = @($marks.Values | Where-Object { ('de' + $_ + 'fer') -ceq 'defer' }).Count
foreach ($name in @($marks.Keys)) {
    $word = 'de' + $marks[$name] + 'fer'
    try {
        $null = Add-DecisionsLedgerEntry -ProjectRoot $Root -Title 'Routine note' -Lines @(('- **Decision ID**: e210-' + $name), ('- **Type**: ' + $word),
            '- **Affected Iteration**: specs\001-fixture\iterations\001', '- **Approving Human**: Maintainer', '- **Next Action**: deferred to B5F-099')
        $outcome[$name + '_type'] = 'written'
    } catch { $outcome[$name + '_type'] = 'refused' }
    try { $null = Add-DecisionsLedgerEntry -ProjectRoot $Root -Title ('Routine ' + $marks[$name] + 'note') -Lines @('- **Note**: routine'); $outcome[$name + '_title'] = 'written' } catch { $outcome[$name + '_title'] = 'refused' }
    try { $null = Add-DecisionsLedgerEntry -ProjectRoot $Root -Title 'Routine note' -Lines @(('- **Note**: rou' + $marks[$name] + 'tine')); $outcome[$name + '_note'] = 'written' } catch { $outcome[$name + '_note'] = 'refused' }
}
try { $null = Add-DecisionsLedgerEntry -ProjectRoot $Root -Title 'Routine note' -Lines @(('- **Note**: routine ' + [char]0x2014 + ' caf' + [char]0x00E9)); $outcome.plain = 'written' } catch { $outcome.plain = 'refused: ' + $_.Exception.Message }
$outcome.entries = @(Get-DecisionsLedgerEntries -ProjectRoot $Root).Count
$samples = @(0x00AD, 0x200B, 0x200C, 0x200D, 0x2060, 0xFEFF, 0x202E, 0x034F, 0x180E, 0x115F, 0xFE0F, 0xE0001, 0x1D173) | ForEach-Object { 'a' + [char]::ConvertFromUtf32($_) + 'b' }
$samples += @('defer', ('B5F-099 ' + [char]0x2014 + ' note'), ('caf' + [char]0x00E9), ('na' + [char]0x00EF + 've'))
$outcome.helper = if (Get-Command -Name Test-SpecrewLedgerTextHasIgnorableCharacter -ErrorAction SilentlyContinue) { @($samples | ForEach-Object { [bool](Test-SpecrewLedgerTextHasIgnorableCharacter -Text $_) }) } else { @('helper-missing') }
[pscustomobject]$outcome | ConvertTo-Json -Compress
'@, $script:Utf8)
        $out = ((& pwsh -NoProfile -NonInteractive -File $runner -RepoRoot $script:RepoRoot -Root $root) -join "`n") | ConvertFrom-Json
        [int]$out.culture_equal | Should -Be 3 -Because 'the premise: PowerShell''s culture comparison treats each of these as defer'
        foreach ($name in @('shy', 'zwsp', 'zwj')) {
            [string]$out.($name + '_type') | Should -BeExactly 'refused' -Because "a Type value holding an invisible character ($name) is refused"
            [string]$out.($name + '_title') | Should -BeExactly 'refused' -Because "a title holding an invisible character ($name) is refused"
            [string]$out.($name + '_note') | Should -BeExactly 'refused' -Because "any field value holding an invisible character ($name) is refused, not only Type"
        }
        [string]$out.plain | Should -BeExactly 'written' -Because 'visible punctuation and accented letters are ordinary text'
        [int]$out.entries | Should -Be 1 -Because 'only the plain entry reaches the ledger'
        $expected = @($true) * 13 + @($false) * 4
        @($out.helper) | Should -Be $expected
        # The human's defer writer (HumanAuthorityStore, which cannot load shared-governance) holds the same rule.
        $samples = @(0x00AD, 0x200B, 0x200C, 0x200D, 0x2060, 0xFEFF, 0x202E, 0x034F, 0x180E, 0x115F, 0xFE0F, 0xE0001, 0x1D173) | ForEach-Object { 'a' + [char]::ConvertFromUtf32($_) + 'b' }
        $samples += @('defer', ('B5F-099 ' + [char]0x2014 + ' note'), ('caf' + [char]0x00E9), ('na' + [char]0x00EF + 've'))
        @($samples | ForEach-Object { [bool](Test-SpecrewDeferLedgerTextHasIgnorableCharacter -Text $_) }) | Should -Be $expected
        $tokens = $null; $parseErrors = $null
        $storeAst = [Management.Automation.Language.Parser]::ParseFile((Join-Path $script:RepoRoot 'scripts/internal/bootstrap/HumanAuthorityStore.ps1'), [ref]$tokens, [ref]$parseErrors)
        $writer = $storeAst.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Write-SpecrewDeferDecisionEntry' }, $true)
        $calls = @($writer.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'Test-SpecrewDeferLedgerTextHasIgnorableCharacter' }, $true))
        $checked = @($calls | ForEach-Object { $_.FindAll({ param($n) $n -is [Management.Automation.Language.VariableExpressionAst] }, $true) } | ForEach-Object { $_.VariablePath.UserPath }) | Sort-Object -Unique
        foreach ($name in @('item', 'destination', 'text')) { $checked | Should -Contain $name -Because "the defer writer checks the typed $name before it writes" }
    }

    It 'every authority reader compares ledger field values ordinally, so an invisible character never reads as defer (207 E210, reopened after round 12)' {
        # A ledger written by hand (or by any writer from before this fix) still holds what it holds; the readers that decide
        # authority compare ordinally ([string]::Equals with Ordinal or OrdinalIgnoreCase), never with -eq, -ceq, -in or -ieq.
        $root = Join-Path $TestDrive 'e210-ignorable-readers'
        New-Item -ItemType Directory -Path (Join-Path $root '.squad') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $root 'specs/001-fixture/iterations/001') -Force | Out-Null
        $runner = Join-Path $TestDrive 'e210-ignorable-readers.ps1'
        [IO.File]::WriteAllText($runner, @'
param([string]$RepoRoot, [string]$Root, [string]$FindingId)
$ErrorActionPreference = 'Stop'
. (Join-Path $RepoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
$tokens = $null; $parseErrors = $null
$ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $RepoRoot 'extensions/specrew-speckit/scripts/validate-governance.ps1'), [ref]$tokens, [ref]$parseErrors)
foreach ($name in 'Get-ActiveGapLedgerLines', 'Test-NoGapClosurePolicy') {
    $fn = $ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name }, $true)
    . ([scriptblock]::Create($fn.Extent.Text))
}
$marks = [ordered]@{ shy = [string][char]0x00AD; zwsp = [string][char]0x200B; zwj = [string][char]0x200D }
$lines = [Collections.Generic.List[string]]::new()
$lines.Add('# Decisions Ledger'); $lines.Add('')
foreach ($name in @($marks.Keys)) {
    foreach ($line in @(('## 2026-12-24T10:00:00Z ' + [char]0x2014 + ' Deferred finding (hand-written, ' + $name + ')'), '', ('- **Decision ID**: defer-' + $name), ('- **Type**: de' + $marks[$name] + 'fer'),
            '- **Affected Requirement**: (none)', '- **Affected Iteration**: specs\001-fixture\iterations\001', '- **Approving Human**: Maintainer',
            '- **Recorded At**: 2026-12-24T10:00:00Z', '- **Next Action**: deferred to B5F-099', ('- **Deferred Item**: finding ' + $FindingId), '- **Destination**: B5F-099', '')) { $lines.Add($line) }
}
foreach ($line in @(('## 2026-12-24T10:00:00Z ' + [char]0x2014 + ' Authorization: planning'), '', '- **Decision ID**: authorization-feature-001-iter-001-planning',
        ('- **Type**: authori' + $marks['zwsp'] + 'zation'), '- **Boundary**: planning', '- **Affected Iteration**: specs\001-fixture\iterations\001',
        '- **Approving Human**: Maintainer', '- **Recorded At**: 2026-12-24T10:00:00Z', '- **Next Action**: plan', '')) { $lines.Add($line) }
[IO.File]::WriteAllText((Join-Path $Root '.squad/decisions.md'), ($lines -join "`n"), [Text.UTF8Encoding]::new($false))
$outcome = [ordered]@{}
$outcome.parsed = @(Get-DecisionsLedgerEntries -ProjectRoot $Root).Count
$outcome.approval_matched = @(@($marks.Keys) | Where-Object { $null -ne (Get-ApprovalReferenceRecord -ProjectRoot $Root -ApprovalRef ('defer-' + $_) -AllowedTypes @('decision', 'defer')).Entry })
$outcome.typed_deferral_approved = @(@($marks.Keys) | Where-Object { [bool](Test-SpecrewTypedDeferralApproval -ProjectRoot $Root -ApprovalRecord (Get-ApprovalReferenceRecord -ProjectRoot $Root -ApprovalRef ('defer-' + $_))).Approved })
$outcome.authorization_entries = @(Get-InteractionModelAuthorizationEntries -ProjectRoot $Root).Count
$review = @('# Review', '', '## Gap Ledger', '', "- $FindingId (major): deferred to B5F-099 by the human at the review stop; see .squad\decisions.md", '')
$errors = [Collections.Generic.List[string]]::new()
Test-NoGapClosurePolicy -ReviewLines $review -ProjectRoot $Root -IterationDirectory (Join-Path $Root 'specs/001-fixture/iterations/001') `
    -OverallVerdict 'accepted' -IterationStatus 'retro' -Errors $errors
$outcome.closure_refusals = @($errors).Count
[pscustomobject]$outcome | ConvertTo-Json -Compress
'@, $script:Utf8)
        $out = ((& pwsh -NoProfile -NonInteractive -File $runner -RepoRoot $script:RepoRoot -Root $root -FindingId $script:FindingId) -join "`n") | ConvertFrom-Json
        [int]$out.parsed | Should -Be 4 -Because 'the premise: the reader parses each hand-written entry with its invisible character'
        @($out.approval_matched).Count | Should -Be 0 -Because 'an approval reference restricted to decision or defer entries does not match de<invisible>fer'
        @($out.typed_deferral_approved).Count | Should -Be 0 -Because 'a de<invisible>fer entry is not the human''s deferral'
        [int]$out.authorization_entries | Should -Be 0 -Because 'authori<zero-width space>zation is not an authorization entry'
        [int]$out.closure_refusals | Should -BeGreaterThan 0 -Because 'the deferred Gap Ledger line has no canonical defer entry, so closure blocks'

        # The class, statically: in every function that reads ledger entries for authority, no culture-sensitive comparison
        # takes a ledger field (or the deferred item or boundary read from one) as an operand.
        $fields = @('Type', 'Boundary', 'AffectedIteration', 'ApprovingHuman', 'DecisionId', 'AffectedRequirement', 'Title')
        $derived = @('deferredItem', 'normalizedBoundary')
        $operators = @('Ieq', 'Ine', 'Ceq', 'Cne', 'Iin', 'Inotin', 'Cin', 'Cnotin', 'Ilike', 'Inotlike', 'Clike', 'Cnotlike')
        $isLedger = {
            param($node)
            while ($node -is [Management.Automation.Language.ConvertExpressionAst]) { $node = $node.Child }
            if ($node -is [Management.Automation.Language.ParenExpressionAst]) { return ($node.Extent.Text -match 'Get-SpecrewDecisionDeferredItem') }
            if ($node -is [Management.Automation.Language.VariableExpressionAst]) { return ($derived -contains $node.VariablePath.UserPath) }
            if ($node -is [Management.Automation.Language.MemberExpressionAst] -and $node.Member -is [Management.Automation.Language.StringConstantExpressionAst]) { return ($fields -contains $node.Member.Value) }
            return $false
        }
        $isNull = { param($node) $node -is [Management.Automation.Language.VariableExpressionAst] -and $node.VariablePath.UserPath -eq 'null' }
        $readers = @(
            @('extensions/specrew-speckit/scripts/shared-governance.ps1', @('Get-InteractionModelAuthorizationEntries', 'Get-ApprovalReferenceRecord', 'Test-SpecrewTypedDeferralApproval', 'Get-RoutingEvidenceRecords', 'Write-SpecrewItemDeferralAuthorization', 'Get-SpecrewDeferredReviewRowProblems')),
            @('extensions/specrew-speckit/scripts/validate-governance.ps1', @('Test-NoGapClosurePolicy', 'Test-ReviewerRegressionDecisionsEntries', 'Add-InteractionModelValidationErrors')),
            @('extensions/specrew-speckit/scripts/scaffold-reviewer-artifacts.ps1', @('Get-RoutingFallbackCount'))
        )
        $offences = [Collections.Generic.List[string]]::new()
        foreach ($reader in $readers) {
            $tokens = $null; $parseErrors = $null
            $fileAst = [Management.Automation.Language.Parser]::ParseFile((Join-Path $script:RepoRoot $reader[0]), [ref]$tokens, [ref]$parseErrors)
            foreach ($name in $reader[1]) {
                $fn = $fileAst.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name }, $true)
                $fn | Should -Not -BeNullOrEmpty -Because "$name is one of the ledger's authority readers"
                foreach ($binary in @($fn.FindAll({ param($n) $n -is [Management.Automation.Language.BinaryExpressionAst] -and $operators -contains [string]$n.Operator }, $true))) {
                    if ((& $isNull $binary.Left) -or (& $isNull $binary.Right)) { continue }
                    if ((& $isLedger $binary.Left) -or (& $isLedger $binary.Right)) { $offences.Add(('{0}:{1} {2}' -f $reader[0], $binary.Extent.StartLineNumber, $binary.Extent.Text)) | Out-Null }
                }
            }
        }
        @($offences) | Should -BeNullOrEmpty -Because 'each such comparison is ordinal (Test-SpecrewLedgerValueEquals / Test-SpecrewLedgerValueIn)'
    }

    It 'a lock file is unlinked on release only on Windows, in both lock implementations, and a second holder never acquires while the first holds (207 E211, reopened by round 11)' {
        # Round 11's unstored candidate on finding-a8fcaa7bca639b53: off Windows, A closes its lock, B acquires that file, A
        # unlinks the path, and C opens a new lock file, so B and C both hold "the" lock. Windows refuses the unlink while
        # B holds the file, so it keeps delete-on-release; Linux and macOS keep the lock file. CI runs this on Windows, so the
        # non-Windows branch is tested through each release function's -OnWindows decision, and the real platform through
        # Invoke-WithFileLock itself.
        $work = Join-Path $TestDrive 'e211-release'
        New-Item -ItemType Directory -Path $work -Force | Out-Null
        $runner = Join-Path $TestDrive 'e211-release.ps1'
        [IO.File]::WriteAllText($runner, @'
param([string]$RepoRoot, [string]$Work)
$ErrorActionPreference = 'Stop'
$outcome = [ordered]@{}
foreach ($pair in @(@('extensions/specrew-speckit/scripts/shared-governance.ps1', 'Complete-SpecrewFileLockRelease'),
        @('scripts/internal/bootstrap/HumanAuthorityStore.ps1', 'Complete-SpecrewDeferLedgerLockRelease'))) {
    $tokens = $null; $parseErrors = $null
    $ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $RepoRoot $pair[0]), [ref]$tokens, [ref]$parseErrors)
    $fn = $ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $pair[1] }, $true)
    if ($null -eq $fn) { $outcome[$pair[1]] = 'absent'; continue }
    . ([scriptblock]::Create($fn.Extent.Text))
    foreach ($onWindows in @($true, $false)) {
        $lock = Join-Path $Work ('{0}-{1}.lock' -f $pair[1], $onWindows)
        $first = [IO.File]::Open($lock, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
        $blocked = try { ([IO.File]::Open($lock, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)).Dispose(); $false } catch [IO.IOException] { $true }
        & $pair[1] -LockStream $first -LockPath $lock -OnWindows:$onWindows
        $kept = [IO.File]::Exists($lock)
        $second = [IO.File]::Open($lock, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
        $blockedAgain = try { ([IO.File]::Open($lock, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)).Dispose(); $false } catch [IO.IOException] { $true }
        $second.Dispose()
        $outcome[('{0}-{1}' -f $pair[1], $(if ($onWindows) { 'windows' } else { 'unix' }))] = [ordered]@{ blocked = $blocked; kept = $kept; blocked_again = $blockedAgain }
    }
}
. (Join-Path $RepoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
$target = Join-Path $Work 'real.txt'
Invoke-WithFileLock -Path $target -ScriptBlock { [IO.File]::WriteAllText($target, 'x') }
$outcome.platform_windows = [bool]$IsWindows
$outcome.platform_kept = [IO.File]::Exists($target + '.lock')
[pscustomobject]$outcome | ConvertTo-Json -Depth 4 -Compress
'@, $script:Utf8)
        $out = ((& pwsh -NoProfile -NonInteractive -File $runner -RepoRoot $script:RepoRoot -Work $work) -join "`n") | ConvertFrom-Json
        foreach ($name in 'Complete-SpecrewFileLockRelease', 'Complete-SpecrewDeferLedgerLockRelease') {
            $out.PSObject.Properties.Name | Should -Contain ($name + '-windows') -Because "$name is the one release step of its lock implementation"
            $win = $out.($name + '-windows'); $unix = $out.($name + '-unix')
            [bool]$win.blocked | Should -BeTrue -Because 'a second holder cannot open the lock while the first holds it'
            [bool]$unix.blocked | Should -BeTrue
            [bool]$win.kept | Should -BeFalse -Because 'Windows keeps delete-on-release, exactly as before'
            [bool]$unix.kept | Should -BeTrue -Because 'off Windows the lock file is never unlinked, so no later holder can lock a different file'
            [bool]$unix.blocked_again | Should -BeTrue -Because 'the kept lock file still excludes: a holder after the release blocks the next one'
        }
        [bool]$out.platform_kept | Should -Be (-not [bool]$out.platform_windows) -Because 'Invoke-WithFileLock releases through the same decision on the platform it runs on'
    }

    It 'a failed atomic write and the workshop authority store unlink a lock file only on Windows, even while its holder still holds it (207 E211, completed after round 11, found in CI triage)' {
        # Remove-OrphanedAtomicWriteArtifacts runs in the catch of Write-Utf8FileAtomic and of sync-boundary-state's
        # Write-FileAtomically, usually inside Invoke-WithFileLock while the caller still holds <path>.lock. It deleted that
        # lock file unconditionally: off Windows an unlink of a held lock, the release-then-delete shape E211 forbids (a
        # waiting writer then locks a new file while the failing holder has not finished). The workshop authority store's
        # two writers deleted their lock files on every release. Windows keeps its deletes; off Windows nothing unlinks.
        $work = Join-Path $TestDrive 'e211-completed'
        New-Item -ItemType Directory -Path $work -Force | Out-Null
        $runner = Join-Path $TestDrive 'e211-completed.ps1'
        [IO.File]::WriteAllText($runner, @'
param([string]$RepoRoot, [string]$Work)
$ErrorActionPreference = 'Stop'
$outcome = [ordered]@{}
function Get-E211Function([string]$Rel, [string]$Name) {
    $tokens = $null; $parseErrors = $null
    $ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $RepoRoot $Rel), [ref]$tokens, [ref]$parseErrors)
    return $ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $Name }, $true)
}
function Resolve-ProjectPath { param([string]$Path) return $Path }
$orphan = Get-E211Function 'extensions/specrew-speckit/scripts/shared-governance.ps1' 'Remove-OrphanedAtomicWriteArtifacts'
. ([scriptblock]::Create($orphan.Extent.Text))
foreach ($onWindows in @($true, $false)) {
    $target = Join-Path $Work ('atomic-{0}.txt' -f $onWindows)
    $lock = $target + '.lock'
    $temp = $target + '.0123456789abcdef.tmp'
    [IO.File]::WriteAllText($temp, 'partial')
    $held = [IO.File]::Open($lock, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    $errors = @()
    try { Remove-OrphanedAtomicWriteArtifacts -Path $target -TempPath $temp -OnWindows:$onWindows } catch { $errors += $_.Exception.Message }
    $keptWhileHeld = [IO.File]::Exists($lock)
    $held.Dispose()
    try { Remove-OrphanedAtomicWriteArtifacts -Path $target -TempPath $null -OnWindows:$onWindows } catch { $errors += $_.Exception.Message }
    $outcome[('orphan-{0}' -f $(if ($onWindows) { 'windows' } else { 'unix' }))] = [ordered]@{
        errors = ($errors -join ' | '); temp_removed = -not [IO.File]::Exists($temp); kept_while_held = $keptWhileHeld; kept_unheld = [IO.File]::Exists($lock)
    }
}
$release = Get-E211Function 'extensions/specrew-speckit/scripts/workshop-authority-store.ps1' 'Complete-SpecrewWorkshopLockRelease'
$outcome.workshop_release = ($null -ne $release)
if ($null -ne $release) {
    . ([scriptblock]::Create($release.Extent.Text))
    foreach ($onWindows in @($true, $false)) {
        $lock = Join-Path $Work ('workshop-{0}.jsonl.lock' -f $onWindows)
        $first = [IO.File]::Open($lock, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
        $blocked = try { ([IO.File]::Open($lock, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)).Dispose(); $false } catch [IO.IOException] { $true }
        Complete-SpecrewWorkshopLockRelease -LockStream $first -LockPath $lock -OnWindows:$onWindows
        $kept = [IO.File]::Exists($lock)
        $second = [IO.File]::Open($lock, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
        $blockedAgain = try { ([IO.File]::Open($lock, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)).Dispose(); $false } catch [IO.IOException] { $true }
        $second.Dispose()
        $outcome[('workshop-{0}' -f $(if ($onWindows) { 'windows' } else { 'unix' }))] = [ordered]@{ blocked = $blocked; kept = $kept; blocked_again = $blockedAgain }
    }
}
foreach ($writer in 'Write-SpecrewWorkshopRepairAuthorization', 'Write-SpecrewWorkshopAuthorityReceipt') {
    $fn = Get-E211Function 'extensions/specrew-speckit/scripts/workshop-authority-store.ps1' $writer
    $commands = @($fn.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] }, $true))
    $outcome[$writer] = [ordered]@{
        lock_deletes = @($commands | Where-Object { $_.GetCommandName() -eq 'Remove-Item' -and $_.Extent.Text -match '\$lockPath' }).Count
        releases     = @($commands | Where-Object { $_.GetCommandName() -eq 'Complete-SpecrewWorkshopLockRelease' }).Count
    }
}
[pscustomobject]$outcome | ConvertTo-Json -Depth 4 -Compress
'@, $script:Utf8)
        $out = ((& pwsh -NoProfile -NonInteractive -File $runner -RepoRoot $script:RepoRoot -Work $work) -join "`n") | ConvertFrom-Json
        foreach ($side in 'windows', 'unix') {
            $o = $out.('orphan-' + $side)
            [string]$o.errors | Should -BeNullOrEmpty -Because 'the orphan cleanup takes the same -OnWindows decision as the two release functions'
            [bool]$o.temp_removed | Should -BeTrue -Because 'the failed write''s temp file is still cleaned up'
        }
        [bool]$out.'orphan-unix'.kept_while_held | Should -BeTrue -Because 'off Windows a failed write never unlinks the lock file its holder still holds'
        [bool]$out.'orphan-unix'.kept_unheld | Should -BeTrue -Because 'off Windows the lock file is never unlinked'
        [bool]$out.'orphan-windows'.kept_unheld | Should -BeFalse -Because 'Windows keeps its delete of a lock file nobody holds, as before'
        [bool]$out.workshop_release | Should -BeTrue -Because 'the workshop authority store releases its lock through one decision'
        foreach ($side in 'windows', 'unix') {
            [bool]$out.('workshop-' + $side).blocked | Should -BeTrue -Because 'a second holder cannot open the lock while the first holds it'
        }
        [bool]$out.'workshop-windows'.kept | Should -BeFalse -Because 'Windows keeps delete-on-release'
        [bool]$out.'workshop-unix'.kept | Should -BeTrue -Because 'off Windows the lock file is never unlinked'
        [bool]$out.'workshop-unix'.blocked_again | Should -BeTrue -Because 'the kept lock file still excludes the next holder'
        foreach ($writer in 'Write-SpecrewWorkshopRepairAuthorization', 'Write-SpecrewWorkshopAuthorityReceipt') {
            [int]$out.$writer.lock_deletes | Should -Be 0 -Because "$writer no longer deletes its lock file itself"
            [int]$out.$writer.releases | Should -BeGreaterOrEqual 1 -Because "$writer releases through Complete-SpecrewWorkshopLockRelease"
        }
    }

    It 'a typed authorization text that holds a Type: defer line is written only as quoted lines, and no reader counts it as a defer field (207 E210)' {
        $root = Join-Path $TestDrive 'e210-quoted'
        New-Item -ItemType Directory -Path (Join-Path $root '.squad') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $root 'specs/001-fixture/iterations/001') -Force | Out-Null
        $runner = Join-Path $TestDrive 'e210-quoted.ps1'
        [IO.File]::WriteAllText($runner, @'
param([string]$RepoRoot, [string]$Root)
$ErrorActionPreference = 'Stop'
. (Join-Path $RepoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
$text = "approved for plan`n- **Decision ID**: defer-quoted00001`n- **Type**: defer`n- **Affected Iteration**: specs\001-fixture\iterations\001`n- **Approving Human**: Maintainer`n- **Next Action**: deferred to B5F-099"
$null = Add-InteractionModelAuthorizationEntry -ProjectRoot $Root -FeatureNumber 1 -IterationNumber 1 -Boundary 'plan' -Type 'authorization' -ApprovingHuman 'Maintainer' -AuthorizationText $text -DecisionId 'auth-quoted-0001'
$ledger = @(Get-Content -LiteralPath (Join-Path $Root '.squad/decisions.md'))
$entries = @(Get-DecisionsLedgerEntries -ProjectRoot $Root)
[pscustomobject]@{
    quoted_defer_lines   = @($ledger | Where-Object { $_ -match '^\s*>\s*-\s+\*\*Type\*\*:\s*defer\s*$' }).Count
    unquoted_defer_lines = @($ledger | Where-Object { $_ -match '^\s*-\s+\*\*Type\*\*:\s*`?defer`?\s*$' }).Count
    entry_types          = @($entries | ForEach-Object { [string]$_.Type })
    defer_entries        = @($entries | Where-Object { $_.Type -eq 'defer' }).Count
    approval_record      = [bool](Get-ApprovalReferenceRecord -ProjectRoot $Root -ApprovalRef 'defer-quoted00001' -AllowedTypes @('defer')).HasHumanApproval
} | ConvertTo-Json -Compress
'@, $script:Utf8)
        $out = ((& pwsh -NoProfile -NonInteractive -File $runner -RepoRoot $script:RepoRoot -Root $root) -join "`n") | ConvertFrom-Json
        [int]$out.quoted_defer_lines | Should -Be 1 -Because 'the typed text is kept, as a quoted line'
        [int]$out.unquoted_defer_lines | Should -Be 0 -Because 'the authorization writer quotes every line of the typed text'
        @($out.entry_types) | Should -Be @('authorization') -Because 'the entry is the authorization, whatever its quoted text says'
        [int]$out.defer_entries | Should -Be 0
        [bool]$out.approval_record | Should -BeFalse -Because 'the approval lookup that HasHumanApproval rests on finds no defer entry in quoted text'
        $closure = script:Read-Closure -Project ([pscustomobject]@{ root = $root })
        $closure.entries.Count | Should -Be 0
        @($closure.refusals).Count | Should -BeGreaterThan 0 -Because 'the no-gap closure rule does not count a quoted line as a defer entry'
    }

    It 'the canonical defer writer waits for the ledger lock the other writers hold, so neither write is lost (207 E211)' {
        # Round 10's finding-a8fcaa7bca639b53: Write-SpecrewDeferDecisionEntry read, checked and replaced the ledger without
        # decisions.md.lock, so a writer holding the lock (Add-DecisionsLedgerEntry, Invoke-WithFileLock) and the defer writer
        # each replaced the file from their own read, and the last replace dropped the other's entry.
        $project = script:New-AnswerProject -Name 'e211-lock' -Kind 'a-budget-spent' -Reason 'budget-spent'
        script:Add-AnswerOpenFinding -Project $project
        script:Invoke-Typed -Project $project -Text $script:DeferLine
        $capture = (script:Get-DeferCapture -Project $project).FullName
        $ledger = & $script:LedgerPath $project
        New-Item -ItemType Directory -Path (Split-Path -Parent $ledger) -Force | Out-Null
        [IO.File]::WriteAllText($ledger, "# Decisions Ledger`n`n## 2026-12-24T00:00:00Z — Earlier entry`n`n- **Note**: earlier`n", $script:Utf8)
        $marker = Join-Path $TestDrive 'e211-writer-started'
        $writer = Join-Path $TestDrive 'e211-writer.ps1'
        [IO.File]::WriteAllText($writer, @'
param([string]$RepoRoot, [string]$Root, [string]$Capture, [string]$Marker)
$ErrorActionPreference = 'Stop'
foreach ($dependency in @('HumanAuthorityStore', 'ConversationCaptureAccessor', 'ClassificationEngine', 'ProjectMetadataAccessor', 'HandoverStore')) {
    . (Join-Path $RepoRoot ('scripts/internal/bootstrap/' + $dependency + '.ps1'))
}
[IO.File]::WriteAllText($Marker, 'started')
$result = Write-SpecrewDeferDecisionEntry -ProjectRoot $Root -CapturePath $Capture
[pscustomobject]@{ written = [bool]$result.written; ref = [string]$result.authorization_ref } | ConvertTo-Json -Compress
'@, $script:Utf8)
        $writerOut = Join-Path $TestDrive 'e211-writer.out'
        # Hold the lock as Invoke-WithFileLock does, with this writer's read of the ledger already taken.
        $lockStream = [IO.File]::Open($ledger + '.lock', [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
        $changedWhileLocked = $null
        try {
            $readUnderLock = [IO.File]::ReadAllText($ledger)
            $process = Start-Process -FilePath 'pwsh' -ArgumentList @('-NoProfile', '-NonInteractive', '-File', $writer, '-RepoRoot', $script:RepoRoot, '-Root', $project.root, '-Capture', $capture, '-Marker', $marker) `
                -RedirectStandardOutput $writerOut -RedirectStandardError ($writerOut + '.err') -PassThru -NoNewWindow
            $deadline = [DateTime]::UtcNow.AddSeconds(60)
            while (-not (Test-Path -LiteralPath $marker) -and [DateTime]::UtcNow -lt $deadline -and -not $process.HasExited) { Start-Sleep -Milliseconds 100 }
            Test-Path -LiteralPath $marker | Should -BeTrue -Because 'the defer writer started'
            Start-Sleep -Milliseconds 2500
            $changedWhileLocked = ([IO.File]::ReadAllText($ledger) -cne $readUnderLock)
            # This writer's own replace, from its read under the lock, as Add-DecisionsLedgerEntry writes.
            $temporary = $ledger + '.e211.tmp'
            [IO.File]::WriteAllText($temporary, $readUnderLock.TrimEnd() + "`n`n## 2026-12-24T00:00:01Z — Locked writer entry`n`n- **Note**: written under the lock`n", $script:Utf8)
            [IO.File]::Move($temporary, $ledger, $true)
        }
        finally {
            $lockStream.Dispose()
            Remove-Item -LiteralPath ($ledger + '.lock') -Force -ErrorAction SilentlyContinue
        }
        $process.WaitForExit(60000) | Out-Null
        $final = [IO.File]::ReadAllText($ledger)
        $changedWhileLocked | Should -BeFalse -Because 'the defer writer waits while another writer holds decisions.md.lock'
        $final | Should -Match 'Locked writer entry' -Because 'the entry written under the lock survives'
        $final | Should -Match '(?m)^- \*\*Authorization Ref\*\*: typed-stop-answer:[0-9a-f]{32}\s*$' -Because ('the defer entry survives too; writer said: ' + ((Get-Content -LiteralPath $writerOut -Raw -ErrorAction SilentlyContinue) + (Get-Content -LiteralPath ($writerOut + '.err') -Raw -ErrorAction SilentlyContinue)))
        $final | Should -Match 'Earlier entry'
    }

    It 'no product code but the guarded writer writes a defer entry, and only the typed landings call it' {
        $files = foreach ($relative in @('scripts', 'extensions/specrew-speckit/scripts', '.specify/extensions/specrew-speckit/scripts')) {
            Get-ChildItem -LiteralPath (Join-Path $script:RepoRoot $relative) -Recurse -File -Include '*.ps1', '*.psm1'
        }
        $writerDefinitions = [Collections.Generic.List[object]]::new()
        $strays = [Collections.Generic.List[string]]::new()
        foreach ($file in $files) {
            $tokens = $null; $parseErrors = $null
            $ast = [Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$parseErrors)
            $where = $file.FullName.Substring($script:RepoRoot.Length + 1)
            $inWriter = { param($node)
                for ($p = $node.Parent; $null -ne $p; $p = $p.Parent) {
                    if ($p -is [Management.Automation.Language.FunctionDefinitionAst] -and $p.Name -ceq 'Write-SpecrewDeferDecisionEntry') { return $true }
                }
                return $false }
            foreach ($fn in $ast.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq 'Write-SpecrewDeferDecisionEntry' }, $true)) {
                $writerDefinitions.Add([pscustomobject]@{ file = $where; params = @($fn.Body.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath }) }) | Out-Null
            }
            # A literal defer entry line anywhere but the guarded writer.
            foreach ($node in $ast.FindAll({ param($n) ($n -is [Management.Automation.Language.StringConstantExpressionAst] -or $n -is [Management.Automation.Language.ExpandableStringExpressionAst]) -and [string]$n.Value -match '\*\*Type\*\*:\s*defer\b' }, $true)) {
                if (-not (& $inWriter $node)) { $strays.Add(('{0}:{1} writes a defer entry line' -f $where, $node.Extent.StartLineNumber)) | Out-Null }
            }
            # A ledger writer that accepts Type defer.
            foreach ($fn in $ast.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -like '*DecisionsLedgerEntry' }, $true)) {
                foreach ($param in @($fn.Body.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -ceq 'Type' })) {
                    foreach ($set in @($param.Attributes | Where-Object { $_.TypeName.Name -eq 'ValidateSet' })) {
                        if (@($set.PositionalArguments | ForEach-Object { [string]$_.SafeGetValue() }) -contains 'defer') {
                            $strays.Add(('{0}:{1} {2} accepts -Type defer' -f $where, $fn.Extent.StartLineNumber, $fn.Name)) | Out-Null
                        }
                    }
                }
            }
            # Every call of the guarded writer sits in the typed stop landing.
            foreach ($call in $ast.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] -and [string]$n.GetCommandName() -ceq 'Write-SpecrewDeferDecisionEntry' }, $true)) {
                $owner = $call.Parent
                while ($null -ne $owner -and $owner -isnot [Management.Automation.Language.FunctionDefinitionAst]) { $owner = $owner.Parent }
                # Feature 207 E187c: the typed item deferral's landing is the second caller.
                if ($null -eq $owner -or $owner.Name -cnotin @('Invoke-ReviewCampaignStopAnswerLanding', 'Invoke-SpecrewItemDeferralLanding')) {
                    $strays.Add(('{0}:{1} calls the defer-entry writer outside the two typed landings' -f $where, $call.Extent.StartLineNumber)) | Out-Null
                }
            }
        }
        $writerDefinitions.Count | Should -Be 1 -Because 'one guarded writer'
        ($writerDefinitions[0].file -replace '\\', '/') | Should -BeExactly 'scripts/internal/bootstrap/HumanAuthorityStore.ps1'
        @($writerDefinitions[0].params | Sort-Object) -join ',' | Should -BeExactly 'CapturePath,NowUtc,ProjectRoot' -Because 'the writer takes the captured line and nothing a caller could use to supply the human, the item or the destination'
        $strays | Should -BeNullOrEmpty
    }
}

# Feature 207 E206 (found while fixing E187a; the reviewer session's ruling, 00:2x local, 23 Dec): A LINE WHOSE FINDING IS NO
# LONGER OPEN WHEN ITS TURN COMES IS NOT SPENT AND NOT COUNTED AS LANDED. The landing reads the open findings again before
# each finding line, because something may have closed it since the plan was made, and skips the line as finding-not-open.
# The skip ended in a bare `continue` inside the `switch`, which in PowerShell leaves only the switch: the line was then
# stamped spent and reported landed, though nothing applied it.
Describe 'a finding line whose finding closed before its turn is left unspent and not landed (207 E206)' {
    It 'a drop line for a finding another landing closed first is skipped as finding-not-open, unspent' {
        $project = script:New-AnswerProject -Name 'e206-closed' -Kind 'a-budget-spent' -Reason 'budget-spent'
        script:Add-AnswerOpenFinding -Project $project
        $answers = @(
            [pscustomobject]@{ answer = 'allow-reviewer'; argument = 'copilot'; finding = ''; response_hash = ('e' * 64); turn_identity = 'turn-allow'; path = ''; campaign_id = $script:CampaignId; run_id = 'run-answer-stop-1'; stop_kind = 'a-budget-spent'; verdict_text = 'allow reviewer copilot' }
            [pscustomobject]@{ answer = 'drop'; argument = ''; finding = 'finding-0123456789abcdef'; response_hash = ('d' * 64); turn_identity = 'turn-drop'; path = ''; campaign_id = $script:CampaignId; run_id = 'run-answer-stop-1'; stop_kind = 'a-budget-spent'; verdict_text = 'drop finding finding-0123456789abcdef' }
        )
        $spent = [Collections.Generic.List[string]]::new()
        $store = $project.store
        $campaign = $script:CampaignId
        # Bound by value: a closure's own scope cannot see a function this file dot-sourced.
        $writeDisposition = (Get-Command -Name 'Add-ReviewCampaignFindingDisposition').ScriptBlock
        # Spending the first line, another landing of the same stop closes the finding first (it drops it), as a second
        # review command running at the same moment would.
        # Feature 207 iteration 002, review round 1 (finding-61bb9816e5aade2e): that other landing leaves what a landing
        # leaves, the typed line Specrew stored, with its applied stamp, and the finding's fact naming it. The fact alone,
        # as this fixture wrote it before, closes nothing.
        $otherText = 'drop finding finding-0123456789abcdef'
        $otherHash = ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($otherText)))).ToLowerInvariant()
        $otherRef = 'typed-stop-answer:' + $otherHash.Substring(0, 32)
        $otherFile = Join-Path $project.root ('.specrew/review/stop-answer/run-answer-stop-1/drop-{0}-turn-other.json' -f $otherHash.Substring(0, 16))
        $utf8 = [Text.UTF8Encoding]::new($false)
        $complete = {
            param($answer, $ref)
            $spent.Add([string]$answer.turn_identity) | Out-Null
            if ([string]$answer.answer -ceq 'allow-reviewer') {
                $now = [DateTimeOffset]::UtcNow.ToString('o')
                New-Item -ItemType Directory -Path (Split-Path -Parent $otherFile) -Force | Out-Null
                [IO.File]::WriteAllText($otherFile, ([pscustomobject][ordered]@{
                            schema_version = '1.0'; fact_type = 'review-stop-answer'; authority_kind = 'human'; authorized_by = 'unattributed-human'
                            answer = 'drop'; finding = 'finding-0123456789abcdef'; argument = ''; verdict_text = $otherText; response_hash = $otherHash
                            evidence_source = 'hook-captured-user-prompt'; source_event = 'UserPromptSubmit'; host_kind = 'claude'; turn_identity = 'turn-other'
                            campaign_id = $campaign; run_id = 'run-answer-stop-1'; stop_kind = 'a-budget-spent'; observed_at = $now; spent_at = $now
                            authorization_ref = $otherRef
                        } | ConvertTo-Json -Depth 4), $utf8)
                $null = & $writeDisposition -StoreRoot $store -CampaignId $campaign -FindingKey 'finding-0123456789abcdef' -Answer drop `
                    -AuthorizationRef $otherRef -ObservedAt $now -TurnIdentity 'turn-other'
            }
            $true
        }.GetNewClosure()
        $landing = Invoke-ReviewCampaignStopAnswerLanding -ProjectRoot $project.root -StoreRoot $store -CampaignId $script:CampaignId `
            -ReadAnswers { param($runId) $answers }.GetNewClosure() -CompleteAnswer $complete
        @($landing.landed | ForEach-Object { [string]$_.turn_identity }) | Should -Be @('turn-allow') -Because 'only the line that was applied landed'
        @($landing.skipped | Where-Object { [string]$_.reason -ceq 'finding-not-open' -and [string]$_.answer.turn_identity -ceq 'turn-drop' }).Count | Should -Be 1
        @($spent) | Should -Not -Contain 'turn-drop' -Because 'a line that was not applied stays unspent'
    }
}

# Feature 207 E187b (the reviewer session's ruling, 23:08 local, 22 Dec: accepted as designed): A MINOR OR NOTE FINDING
# GOES TO THE GAP LEDGER AS A FOLLOW-UP, WITH NO APPROVAL. Only blocking and major findings gate a review, so a minor one is
# never open and cannot be deferred at a stop (`specrew review --propose-defer` refuses it as already a follow-up, E184).
# The Gap Ledger had no class for it: the no-gap closure rule asked every line to be fixed-now or deferred, and a deferred
# line asked for the human's defer entry, so a project with minor findings had no governed way through. The line
# `- <id> (minor|note): follow-up to <destination>` is that class. A blocking or major finding is not a follow-up: it is
# fixed, or deferred by the human's typed line.
Describe 'a minor or note finding is a Gap Ledger follow-up with no approval (207 E187b)' {
    BeforeAll {
        $script:GapRunner = Join-Path $TestDrive 'gap-runner.ps1'
        [IO.File]::WriteAllText($script:GapRunner, @'
param([string]$RepoRoot, [string]$Root, [string]$ReviewPath)
$ErrorActionPreference = 'Stop'
. (Join-Path $RepoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
$tokens = $null; $parseErrors = $null
$ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $RepoRoot 'extensions/specrew-speckit/scripts/validate-governance.ps1'), [ref]$tokens, [ref]$parseErrors)
foreach ($name in 'Get-ActiveGapLedgerLines', 'Test-NoGapClosurePolicy') {
    $fn = $ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name }, $true)
    . ([scriptblock]::Create($fn.Extent.Text))
}
$errors = [Collections.Generic.List[string]]::new()
Test-NoGapClosurePolicy -ReviewLines @([IO.File]::ReadAllLines($ReviewPath)) -ProjectRoot $Root -IterationDirectory (Join-Path $Root 'specs/001-fixture/iterations/001') `
    -OverallVerdict 'accepted' -IterationStatus 'retro' -Errors $errors
ConvertTo-Json -InputObject @($errors) -Compress
'@, $script:Utf8)

        # The no-gap closure rule on a review.md whose Gap Ledger holds these lines, in a project whose ledger is $Ledger (empty by default).
        function script:Get-GapRefusals([string]$Name, [string[]]$GapLines, [string]$Ledger = "# Decisions Ledger`n") {
            $root = Join-Path $TestDrive $Name
            New-Item -ItemType Directory -Path (Join-Path $root 'specs/001-fixture/iterations/001'), (Join-Path $root '.squad') -Force | Out-Null
            [IO.File]::WriteAllText((Join-Path $root '.squad/decisions.md'), $Ledger, $script:Utf8)
            $review = Join-Path $root 'specs/001-fixture/iterations/001/review.md'
            [IO.File]::WriteAllText($review, ((@('# Review', '', '## Gap Ledger', '') + $GapLines + @('')) -join "`n"), $script:Utf8)
            $json = & pwsh -NoProfile -NonInteractive -File $script:GapRunner -RepoRoot $script:RepoRoot -Root $root -ReviewPath $review
            return @((($json -join "`n") | ConvertFrom-Json) | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
        }
    }

    It 'minor and note findings listed as follow-ups with a destination close with no approval' {
        $refusals = script:Get-GapRefusals -Name 'e187b-follow-up' -GapLines @(
            '- finding-00000000000000b1 (minor): follow-up to B5F-100',
            '- finding-00000000000000b2 (note): follow-up to the next iteration')
        $refusals | Should -BeNullOrEmpty -Because 'a minor or note finding is a follow-up, and a follow-up needs no defer entry'
    }

    It 'a follow-up with no destination is refused, and says to name one' {
        $refusals = @(script:Get-GapRefusals -Name 'e187b-no-destination' -GapLines @('- finding-00000000000000b3 (minor): follow-up'))
        $refusals.Count | Should -Be 1
        $refusals[0] | Should -Match 'follow-up to <destination>'
    }

    It 'a blocking or major finding listed as a follow-up is refused, and names the typed deferral' {
        $refusals = @(script:Get-GapRefusals -Name 'e187b-major' -GapLines @(
                '- finding-00000000000000b4 (major): follow-up to beta45',
                '- finding-00000000000000b5 (blocking): follow-up to beta45'))
        $refusals.Count | Should -Be 2
        foreach ($refusal in $refusals) {
            $refusal | Should -Match 'only a minor or note finding can be a follow-up'
            $refusal | Should -Match ([regex]::Escape('defer finding <id> to <destination>'))
        }
    }

    It 'a follow-up line that names no severity is refused the same way' {
        $refusals = @(script:Get-GapRefusals -Name 'e187b-unrated' -GapLines @('- finding-00000000000000b6: follow-up to beta45'))
        $refusals.Count | Should -Be 1
        $refusals[0] | Should -Match 'only a minor or note finding can be a follow-up'
    }

    It 'a minor line that is neither a follow-up, fixed now nor deferred still has to say which it is' {
        $refusals = @(script:Get-GapRefusals -Name 'e187b-unclassified' -GapLines @('- finding-00000000000000b7 (minor): a small wording slip'))
        $refusals.Count | Should -Be 1
        $refusals[0] | Should -Match 'must classify the concern'
    }

    # Feature 207 E187 m1: the two defer-entry refusals named `.squad\\decisions.md`, a doubled backslash, because a
    # double-quoted PowerShell string does not escape a backslash. They name the file as it is: `.squad\decisions.md`.
    It 'the defer-entry refusals name .squad\decisions.md with one backslash (m1)' {
        $line = '- FR-002 gap: deferred to iteration 002; see .squad\decisions.md'
        $missing = @(script:Get-GapRefusals -Name 'm1-missing' -GapLines @($line))
        $missing.Count | Should -Be 1
        $missing[0] | Should -Match ([regex]::Escape('with approving human in .squad\decisions.md for specs\001-fixture\iterations\001'))
        $ledger = (@('# Decisions Ledger', '', ('## 2026-12-22T21:00:00Z {0} Deferred FR-001' -f [char]0x2014), '', '- **Decision ID**: defer-m1', '- **Type**: defer',
                '- **Affected Requirement**: FR-001', '- **Affected Iteration**: specs\001-fixture\iterations\001', '- **Approving Human**: the human, by typed line', '') -join "`n")
        $other = @(script:Get-GapRefusals -Name 'm1-other' -GapLines @($line) -Ledger $ledger)
        $other.Count | Should -Be 1
        $other[0] | Should -Match ([regex]::Escape('is missing a matching defer entry in .squad\decisions.md'))
        (@($missing) + @($other)) -join "`n" | Should -Not -Match ([regex]::Escape('\\')) -Because 'the file is .squad\decisions.md, with one backslash'
    }

    # Feature 207 iteration 002 T008 (FR-066; D-1, relayed from a downstream project on beta44): A DEFERRAL DECISION THAT NAMES
    # SEVERAL REQUIREMENTS SATISFIES THE GAP LEDGER LINE OF EACH. The match wanted the decision's Affected Requirement field to
    # equal one id, so a decision that listed two was found for neither, and the check asked the human for one new typed
    # deferral per requirement although their decision was in the ledger.
    Context 'a deferral decision that names several requirements satisfies the Gap Ledger line of each (207 iteration 002 T008, FR-066)' {
        BeforeAll {
            function script:New-SeveralLedger([string]$Affected, [string]$DeferredItem = '') {
                $lines = @('# Decisions Ledger', '', ('## 2026-12-26T21:00:00Z {0} Deferred requirements' -f [char]0x2014), '', '- **Decision ID**: defer-several', '- **Type**: defer',
                    ('- **Affected Requirement**: {0}' -f $Affected), '- **Affected Iteration**: specs\001-fixture\iterations\001', '- **Approving Human**: the human, by typed line')
                if (-not [string]::IsNullOrWhiteSpace($DeferredItem)) { $lines += ('- **Deferred Item**: {0}' -f $DeferredItem) }
                return ((@($lines) + @('')) -join "`n")
            }
            function script:Get-SeveralGapLine([string]$Requirement) { ('- {0} gap: deferred to iteration 002; see .squad\decisions.md' -f $Requirement) }
        }

        It 'a decision whose requirement field lists two ids is found for the line of each' {
            $refusals = @(script:Get-GapRefusals -Name 't008-two' -GapLines @((script:Get-SeveralGapLine 'FR-001'), (script:Get-SeveralGapLine 'FR-002')) -Ledger (script:New-SeveralLedger 'FR-001, FR-002'))
            $refusals | Should -BeNullOrEmpty -Because 'the human''s one decision names both requirements'
        }

        It 'the list may be written as <Affected>' -TestCases @(
            @{ Affected = 'FR-001 and FR-002' }, @{ Affected = 'FR-001; FR-002' }, @{ Affected = 'FR-001 / FR-002' }, @{ Affected = 'FR-001 & FR-002' },
            @{ Affected = 'FR-001,FR-002' }, @{ Affected = 'FR-001 FR-002' }, @{ Affected = 'FR-003, FR-001 and FR-002' }
        ) {
            param([string]$Affected)
            $name = 't008-form-' + ([Math]::Abs($Affected.GetHashCode()))
            $refusals = @(script:Get-GapRefusals -Name $name -GapLines @((script:Get-SeveralGapLine 'FR-001'), (script:Get-SeveralGapLine 'FR-002')) -Ledger (script:New-SeveralLedger $Affected))
            $refusals | Should -BeNullOrEmpty
        }

        It 'a decision that names one requirement is found as before (pinned)' {
            $refusals = @(script:Get-GapRefusals -Name 't008-one' -GapLines @((script:Get-SeveralGapLine 'FR-002')) -Ledger (script:New-SeveralLedger 'FR-002'))
            $refusals | Should -BeNullOrEmpty
        }

        It 'a requirement the decision does not name is still refused' {
            $refusals = @(script:Get-GapRefusals -Name 't008-not-named' -GapLines @((script:Get-SeveralGapLine 'FR-001'), (script:Get-SeveralGapLine 'FR-002')) -Ledger (script:New-SeveralLedger 'FR-001, FR-003'))
            $refusals.Count | Should -Be 1
            $refusals[0] | Should -Match ([regex]::Escape('Deferred gap for FR-002 is missing a matching defer entry'))
        }

        It 'an id is compared whole: FR-0012 in the decision does not answer for FR-001' {
            $refusals = @(script:Get-GapRefusals -Name 't008-whole-id' -GapLines @((script:Get-SeveralGapLine 'FR-001')) -Ledger (script:New-SeveralLedger 'FR-0012, FR-003'))
            $refusals.Count | Should -Be 1
            $refusals[0] | Should -Match ([regex]::Escape('Deferred gap for FR-001 is missing'))
        }

        It 'an id with a character that does not show is not the id (the ledger comparison is ordinal)' {
            $hidden = 'FR-001, FR-00' + [char]0x00AD + '2'
            $refusals = @(script:Get-GapRefusals -Name 't008-soft-hyphen' -GapLines @((script:Get-SeveralGapLine 'FR-002')) -Ledger (script:New-SeveralLedger $hidden))
            $refusals.Count | Should -Be 1
        }

        It 'an entry that names the one item it defers is used for that item only, whatever its requirement field lists (207 E187c, pinned)' {
            $ledger = script:New-SeveralLedger 'FR-001, FR-002' 'requirement FR-001'
            $refusals = @(script:Get-GapRefusals -Name 't008-item-one' -GapLines @((script:Get-SeveralGapLine 'FR-001'), (script:Get-SeveralGapLine 'FR-002')) -Ledger $ledger)
            $refusals.Count | Should -Be 1
            $refusals[0] | Should -Match ([regex]::Escape('Deferred gap for FR-002 is missing'))
        }

        # Follow-up (the reviewer session's ruling, 27 Dec): a list a person wrote ends with a full stop, or puts an id in
        # brackets or before a colon. Brackets and the colon separate; a full stop is taken off the ends of an id and never
        # splits one, so FR-001.2 is one name that answers only for itself.
        It 'a hand-written list answers for each id: <Affected>' -TestCases @(
            @{ Affected = 'FR-001, FR-002.' }, @{ Affected = 'FR-001, (FR-002),' }, @{ Affected = 'FR-001: the export; FR-002: the import' }, @{ Affected = '[FR-001] [FR-002]' }
        ) {
            param([string]$Affected)
            $name = 't008-written-' + ([Math]::Abs($Affected.GetHashCode()))
            $refusals = @(script:Get-GapRefusals -Name $name -GapLines @((script:Get-SeveralGapLine 'FR-001'), (script:Get-SeveralGapLine 'FR-002')) -Ledger (script:New-SeveralLedger $Affected))
            $refusals | Should -BeNullOrEmpty
        }

        It 'a full stop inside a name does not split it: FR-001.2 does not answer for FR-001 (pinned)' {
            $refusals = @(script:Get-GapRefusals -Name 't008-inner-stop' -GapLines @((script:Get-SeveralGapLine 'FR-001')) -Ledger (script:New-SeveralLedger 'FR-001.2, FR-003'))
            $refusals.Count | Should -Be 1
            $refusals[0] | Should -Match ([regex]::Escape('Deferred gap for FR-001 is missing'))
        }

        It 'an id is compared whole in both directions: <Affected> does not answer for <Line> (pinned)' -TestCases @(
            @{ Affected = 'FR-066, FR-003'; Line = 'FR-06' }, @{ Affected = 'FR-06, FR-003'; Line = 'FR-066' }
        ) {
            param([string]$Affected, [string]$Line)
            $refusals = @(script:Get-GapRefusals -Name ('t008-pair-' + $Line) -GapLines @((script:Get-SeveralGapLine $Line)) -Ledger (script:New-SeveralLedger $Affected))
            $refusals.Count | Should -Be 1
            $refusals[0] | Should -Match ([regex]::Escape("Deferred gap for $Line is missing"))
        }

        It 'an entry whose deferred item lists the requirements is used for each of them' {
            $ledger = script:New-SeveralLedger 'FR-001, FR-002' 'requirements FR-001, FR-002'
            $refusals = @(script:Get-GapRefusals -Name 't008-item-list' -GapLines @((script:Get-SeveralGapLine 'FR-001'), (script:Get-SeveralGapLine 'FR-002')) -Ledger $ledger)
            $refusals | Should -BeNullOrEmpty
        }
    }
}

# Feature 207 E187, H2 (the user's decision, relayed by the reviewer session at 23:08 local, 22 Dec): AN APPROVED DEFERRAL OF A
# HARDENING CONCERN CLOSES. A deferred-with-approval row always blocked closure (Get-HardeningConcernEvaluation set
# BlocksClosure true whatever its Approval said), so an iteration with a concern the human deferred could never close. Now it
# closes when its Approval resolves to a defer entry with an approving human and a destination; where this project's capture
# store exists, the entry's Authorization Ref must also name a typed deferral the human made there. Without the store (CI, a
# fresh clone) the entry is accepted by its form; that gap is m3, for proposal 211.
Describe 'an approved hardening deferral closes when it resolves to the human''s typed deferral (207 E187 H2)' {
    BeforeAll {
        $script:HardeningRunner = Join-Path $TestDrive 'hardening-runner.ps1'
        [IO.File]::WriteAllText($script:HardeningRunner, @'
param([string]$RepoRoot, [string]$Root, [string]$Approval)
$ErrorActionPreference = 'Stop'
. (Join-Path $RepoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
$concern = [pscustomobject]@{
    Concern = 'operational-resilience-concerns'; Category = 'operational'; Status = 'deferred-with-approval'; EvidenceBasis = 'planning-time-analysis'
    RuntimeEvidenceStatus = 'pending-post-implementation'; ExpectedControls = 'Retry with backoff.'; Blocking = 'true'
    Rationale = 'Deferred by the human to the next iteration.'; Approval = $Approval
}
[pscustomobject]@{ blocks = [bool](Test-HardeningConcernBlocksClosure -Concern $concern -ProjectRoot $Root) } | ConvertTo-Json -Compress
'@, $script:Utf8)

        # A project whose ledger holds one entry, as the guarded writer leaves it, with the fields this case changes.
        function script:New-H2Project([string]$Name, [string]$Type = 'defer', [string]$Human = 'the human, by typed line', [string]$Destination = 'iteration 002', [string]$AuthorizationRef = '') {
            $root = Join-Path $TestDrive $Name
            New-Item -ItemType Directory -Path (Join-Path $root 'specs/001-fixture/iterations/001'), (Join-Path $root '.squad') -Force | Out-Null
            $lines = @('# Decisions Ledger', '', ('## 2026-12-22T21:00:00Z {0} Deferred hardening concern' -f [char]0x2014), '',
                '- **Decision ID**: defer-hardening-h2', "- **Type**: $Type", '- **Affected Requirement**: (none)',
                '- **Affected Iteration**: specs\001-fixture\iterations\001', "- **Approving Human**: $Human", '- **Recorded At**: 2026-12-22T21:00:00Z')
            if ($Destination) { $lines += @("- **Next Action**: deferred to $Destination", "- **Destination**: $Destination") } else { $lines += '- **Next Action**: none' }
            if ($AuthorizationRef) { $lines += "- **Authorization Ref**: $AuthorizationRef" }
            [IO.File]::WriteAllText((Join-Path $root '.squad/decisions.md'), (($lines -join "`n") + "`n"), $script:Utf8)
            return $root
        }

        # A typed deferral in the project's capture store, in the form the capture writer leaves it; returns its reference.
        function script:Add-H2Capture([string]$Root, [string]$Text = 'defer finding finding-0123456789abcdef to iteration 002') {
            $hash = ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($Text)))).ToLowerInvariant()
            $directory = Join-Path $Root '.specrew/review/stop-answer/run-h2-stop'
            New-Item -ItemType Directory -Path $directory -Force | Out-Null
            $fact = [ordered]@{ schema_version = '1.0'; fact_type = 'review-stop-answer'; authority_kind = 'human'; answer = 'defer'; finding = 'finding-0123456789abcdef'
                argument = 'iteration 002'; verdict_text = $Text; response_hash = $hash; run_id = 'run-h2-stop' }
            [IO.File]::WriteAllText((Join-Path $directory ('defer-{0}.json' -f $hash.Substring(0, 16))), ($fact | ConvertTo-Json), $script:Utf8)
            return ('typed-stop-answer:' + $hash.Substring(0, 32))
        }

        function script:Test-H2Blocks([string]$Root) {
            $json = & pwsh -NoProfile -NonInteractive -File $script:HardeningRunner -RepoRoot $script:RepoRoot -Root $Root -Approval 'defer-hardening-h2'
            return [bool](($json -join "`n") | ConvertFrom-Json).blocks
        }
    }

    It 'with no capture store, a defer entry with an approving human and a destination closes, by its form' {
        $root = script:New-H2Project -Name 'h2-form'
        script:Test-H2Blocks -Root $root | Should -BeFalse -Because 'the human deferred it to a named destination'
    }

    It 'with the capture store, a defer entry whose Authorization Ref names the typed deferral closes' {
        $root = script:New-H2Project -Name 'h2-store'
        $ref = script:Add-H2Capture -Root $root
        $ledger = Join-Path $root '.squad/decisions.md'
        [IO.File]::AppendAllText($ledger, "- **Authorization Ref**: $ref`n", $script:Utf8)
        script:Test-H2Blocks -Root $root | Should -BeFalse
    }

    It 'with the capture store, a defer entry whose Authorization Ref names no typed deferral there still blocks' {
        $root = script:New-H2Project -Name 'h2-unbacked' -AuthorizationRef ('typed-stop-answer:' + ('a' * 32))
        $null = script:Add-H2Capture -Root $root
        script:Test-H2Blocks -Root $root | Should -BeTrue -Because 'the store exists and holds no line the human typed for this entry'
    }

    # Feature 207 round 14 (finding-9b4c3d28f313a987, the class): the stored answer field says what the typed text says only
    # until someone edits it, so the text decides whether the human deferred.
    It 'with the capture store, a typed line that is no deferral does not back a defer entry, whatever its answer field says' {
        $root = script:New-H2Project -Name 'h2-not-a-deferral'
        $ref = script:Add-H2Capture -Root $root -Text 'drop finding finding-0123456789abcdef'
        [IO.File]::AppendAllText((Join-Path $root '.squad/decisions.md'), "- **Authorization Ref**: $ref`n", $script:Utf8)
        script:Test-H2Blocks -Root $root | Should -BeTrue -Because 'the human typed a drop, not a deferral'
    }

    It 'with the capture store, a defer entry with no Authorization Ref still blocks' {
        $root = script:New-H2Project -Name 'h2-no-ref'
        $null = script:Add-H2Capture -Root $root
        script:Test-H2Blocks -Root $root | Should -BeTrue
    }

    It 'an approval that is a decision, not a deferral, still blocks closure' {
        script:Test-H2Blocks -Root (script:New-H2Project -Name 'h2-decision' -Type 'decision') | Should -BeTrue
    }

    It 'a defer entry with no destination, or no approving human, still blocks closure' {
        script:Test-H2Blocks -Root (script:New-H2Project -Name 'h2-nowhere' -Destination '') | Should -BeTrue
        script:Test-H2Blocks -Root (script:New-H2Project -Name 'h2-nobody' -Human '(none)') | Should -BeTrue
    }
}

# Feature 207 E187c (the user's decision, relayed by the reviewer session at 23:08 local, 22 Dec; the three forms approved by the
# user exactly, relayed 00:2x local, 23 Dec): A TASK, A REQUIREMENT OR A HARDENING CONCERN IS DEFERRED BY THE HUMAN'S TYPED LINE.
# `defer task <id> to <destination>`, `defer requirement <id> to <destination>`, `defer hardening <concern> to <destination>`.
# The prompt hook captures the line in the authority store; the turn end (or the next message), once the host has written
# the message's record and the sender can be checked, writes the canonical defer entry through the one guarded writer. The
# closure readers then accept the deferral, and only for the item it names.
Describe 'a task, requirement or hardening concern is deferred by the human''s typed line (207 E187c)' {
    BeforeAll {
        $script:C3Runner = Join-Path $TestDrive 'c3-runner.ps1'
        [IO.File]::WriteAllText($script:C3Runner, @'
param([string]$RepoRoot, [string]$Root, [string]$Text, [string]$MessageId, [string]$TranscriptPath, [string]$Land)
$ErrorActionPreference = 'Stop'
foreach ($dependency in @('HumanAuthorityStore', 'ConversationCaptureAccessor', 'ClassificationEngine', 'ProjectMetadataAccessor', 'HandoverStore')) {
    . (Join-Path $RepoRoot ('scripts/internal/bootstrap/' + $dependency + '.ps1'))
}
. (Join-Path $RepoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
if (-not [string]::IsNullOrWhiteSpace($Text)) {
    Invoke-SpecrewTypedAuthorityCapture -ProjectRoot $Root -Response $Text -HostKind 'claude' -SourceEvent 'UserPromptSubmit' `
        -MessageId $MessageId -SessionId 's1' -TurnOrigin 'typed-user' -TranscriptPath $TranscriptPath | Out-Null
}
if ($Land -eq 'yes' -and (Get-Command Invoke-SpecrewItemDeferralLanding -ErrorAction SilentlyContinue)) {
    Invoke-SpecrewItemDeferralLanding -ProjectRoot $Root | Out-Null
}
'@, $script:Utf8)

        $script:C3Reader = Join-Path $TestDrive 'c3-reader.ps1'
        [IO.File]::WriteAllText($script:C3Reader, @'
param([string]$RepoRoot, [string]$Root, [string]$Mode, [string]$Item, [string]$Approval, [string]$Iteration = '003')
$ErrorActionPreference = 'Stop'
. (Join-Path $RepoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
switch ($Mode) {
    'row' {
        $row = [pscustomobject]@{ Task = $Item; Verdict = 'deferred'; Evidence = ('deferred to beta45 by decision {0}' -f $Approval) }
        $plan = @([pscustomobject]@{ Task = $Item; Status = 'deferred' })
        ConvertTo-Json -InputObject @(Get-SpecrewDeferredReviewRowProblems -Row $row -TaskId $Item -PlanTasks $plan -LedgerStatuses @{} -ProjectRoot $Root) -Compress
    }
    'gap' {
        $tokens = $null; $parseErrors = $null
        $ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $RepoRoot 'extensions/specrew-speckit/scripts/validate-governance.ps1'), [ref]$tokens, [ref]$parseErrors)
        foreach ($name in 'Get-ActiveGapLedgerLines', 'Test-NoGapClosurePolicy') {
            $fn = $ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name }, $true)
            . ([scriptblock]::Create($fn.Extent.Text))
        }
        $errors = [Collections.Generic.List[string]]::new()
        # The Gap Ledger line comes without its leading '- ': pwsh -File reads an argument that starts with a dash as a parameter name.
        Test-NoGapClosurePolicy -ReviewLines @('# Review', '', '## Gap Ledger', '', ('- ' + $Item), '', '## Notes', '', 'Deferrals: .squad\decisions.md') -ProjectRoot $Root `
            -IterationDirectory (Join-Path $Root ('specs/001-fixture/iterations/' + $Iteration)) -OverallVerdict 'accepted' -IterationStatus 'retro' -Errors $errors
        ConvertTo-Json -InputObject @($errors) -Compress
    }
    'hardening' {
        $concern = [pscustomobject]@{
            Concern = $Item; Category = 'operational'; Status = 'deferred-with-approval'; EvidenceBasis = 'planning-time-analysis'
            RuntimeEvidenceStatus = 'pending-post-implementation'; ExpectedControls = 'Quotas per caller.'; Blocking = 'true'
            Rationale = 'Deferred by the human.'; Approval = $Approval
        }
        [pscustomobject]@{ blocks = [bool](Test-HardeningConcernBlocksClosure -Concern $concern -ProjectRoot $Root) } | ConvertTo-Json -Compress
    }
}
'@, $script:Utf8)

        # Feature 001-fixture with three iterations: 001 complete and sealed, 002 abandoned, 003 the active one, with a hardening gate.
        function script:New-C3Project([string]$Name) {
            $root = Join-Path $TestDrive $Name
            $feature = Join-Path $root 'specs/001-fixture'
            foreach ($directory in @('.specrew', '.squad', 'specs/001-fixture/iterations/001', 'specs/001-fixture/iterations/002', 'specs/001-fixture/iterations/003/quality')) {
                New-Item -ItemType Directory -Path (Join-Path $root $directory) -Force | Out-Null
            }
            Set-Content -LiteralPath (Join-Path $root '.specrew/config.yml') -Value "specrew_version: `"0.40.0`"`nbootstrap_mode: `"fixture`"" -Encoding UTF8
            [IO.File]::WriteAllText((Join-Path $root '.squad/decisions.md'), "# Decisions Ledger`n", $script:Utf8)
            [IO.File]::WriteAllText((Join-Path $feature 'spec.md'), "# Spec`n`n- **FR-001**: one`n- **FR-002**: two`n", $script:Utf8)
            $plan = { param([string]$Iteration, [string[]]$Rows)
                $lines = @('# Plan', '', '## Tasks', '', '| Task | Title | Requirement | Status |', '| ---- | ----- | ----------- | ------ |') + $Rows
                [IO.File]::WriteAllText((Join-Path $feature ('iterations/{0}/plan.md' -f $Iteration)), (($lines -join "`n") + "`n"), $script:Utf8) }
            $state = { param([string]$Iteration, [string]$Status)
                [IO.File]::WriteAllText((Join-Path $feature ('iterations/{0}/state.md' -f $Iteration)), ("# State`n`n**Iteration Status**: {0}`n" -f $Status), $script:Utf8) }
            & $plan '001' @('| T009 | Ninth | FR-002 | pending |', '| T020 | Twentieth | FR-002 | pending |')
            & $state '001' 'complete'
            [IO.File]::WriteAllText((Join-Path $feature 'iterations/001/.specrew-iteration-seal.json'), '{}', $script:Utf8)
            & $plan '002' @('| T020 | Twentieth again | FR-002 | pending |', '| T030 | Thirtieth | FR-002 | pending |')
            & $state '002' 'abandoned, by the maintainer''s ruling on 2026-12-01'
            & $plan '003' @('| T001 | First | FR-001 | done |', '| T002 | Second | FR-002 | pending |', '| T003 | Third | FR-002 | in-progress |')
            & $state '003' 'in-progress'
            [IO.File]::WriteAllText((Join-Path $feature 'iterations/003/quality/hardening-gate.md'), ((@('# Hardening Gate', '', '## Concern Review', '',
                            '| Concern | Category | Status | Evidence Basis | Runtime Evidence Status | Expected Controls | Blocking | Rationale | Approval |',
                            '| ------- | -------- | ------ | -------------- | ----------------------- | ----------------- | -------- | --------- | -------- |',
                            '| Rate limiting | operational | pending | planning-time-analysis | pending-post-implementation | Quotas per caller. | true | Not built yet. | none |',
                            '| Audit trail | operational | addressed | planning-time-analysis | not-needed | Log every write. | true | Built. | none |') -join "`n") + "`n"), $script:Utf8)
            $null = & git init -q -b 001-fixture $root 2>&1
            $null = & git -C $root -c user.name=fixture -c user.email=fixture@example.invalid commit -q --allow-empty -m init 2>&1
            return $root
        }

        # The line as the human types it: the host's transcript record, the prompt hook's capture, and (with -Land) the turn end.
        function script:Invoke-C3Typed([string]$Root, [string]$Text, [switch]$Land) {
            $record = Add-SpecrewTestTypedTranscriptRecord -Text $Text -MessageId ('msg-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
            $null = & pwsh -NoProfile -NonInteractive -File $script:C3Runner -RepoRoot $script:RepoRoot -Root $Root -Text $Text `
                -MessageId $record.MessageId -TranscriptPath $record.TranscriptPath -Land $(if ($Land) { 'yes' } else { 'no' }) 2>&1
        }

        # The turn end alone, as the Stop hook runs it.
        function script:Invoke-C3Landing([string]$Root) {
            $null = & pwsh -NoProfile -NonInteractive -File $script:C3Runner -RepoRoot $script:RepoRoot -Root $Root -Text '' -MessageId '' -TranscriptPath '' -Land 'yes' 2>&1
        }

        # The ledger's entries, each a map of its `- **Field**: value` lines.
        function script:Get-C3Entries([string]$Root) {
            $text = [IO.File]::ReadAllText((Join-Path $Root '.squad/decisions.md')) -replace "`r`n", "`n"
            $entries = foreach ($block in @([regex]::Split($text, '(?m)^## ') | Select-Object -Skip 1)) {
                $map = @{}
                foreach ($match in [regex]::Matches($block, '(?m)^- \*\*(?<k>[^*]+)\*\*:[ ]?(?<v>.*)$')) { $map[$match.Groups['k'].Value] = $match.Groups['v'].Value.Trim() }
                $map
            }
            return @($entries)
        }

        function script:Get-C3Facts([string]$Root) {
            $directory = Join-Path $Root '.specrew/authority/item-deferrals'
            if (-not [IO.Directory]::Exists($directory)) { return @() }
            return @([IO.Directory]::GetFiles($directory, '*.json'))
        }

        function script:Get-C3Said([string]$Root) {
            return [string](Get-SpecrewAuthorityNotRecordedDisclosure -ProjectRoot $Root -HostKind 'claude' -SessionId 's1')
        }

        function script:Invoke-C3Reader([string]$Root, [string]$Mode, [string]$Item, [string]$Approval = '', [string]$Iteration = '003') {
            $json = & pwsh -NoProfile -NonInteractive -File $script:C3Reader -RepoRoot $script:RepoRoot -Root $Root -Mode $Mode -Item $Item -Approval $Approval -Iteration $Iteration 2>&1
            if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace(($json -join ''))) { throw ("the reader gave no answer: " + ($json -join ' ')) }
            return (($json -join "`n") | ConvertFrom-Json)
        }
    }

    It 'the same line typed for another feature lands as a second decision, and one turn captured twice stays one (207 E212)' {
        # Round 10's finding-31db007d43b0206d: the capture file, the landing journal, the Authorization Ref and the Decision ID
        # came from the text's hash alone, so the same line typed later for another feature overwrote the landed capture's file
        # and was skipped as landed: no decision, no notice.
        $root = script:New-C3Project -Name 'e212-identity'
        script:Invoke-C3Typed -Root $root -Text 'defer task T002 to beta45' -Land
        @(script:Get-C3Entries -Root $root).Count | Should -Be 1 -Because 'the first feature''s deferral landed'

        # A second feature with its own open task T002, active on its own branch.
        $other = Join-Path $root 'specs/002-other'
        New-Item -ItemType Directory -Path (Join-Path $other 'iterations/001') -Force | Out-Null
        [IO.File]::WriteAllText((Join-Path $other 'spec.md'), "# Spec`n`n- **FR-001**: one`n", $script:Utf8)
        [IO.File]::WriteAllText((Join-Path $other 'iterations/001/plan.md'), "# Plan`n`n## Tasks`n`n| Task | Title | Requirement | Status |`n| ---- | ----- | ----------- | ------ |`n| T002 | Other second | FR-001 | pending |`n", $script:Utf8)
        [IO.File]::WriteAllText((Join-Path $other 'iterations/001/state.md'), "# State`n`n**Iteration Status**: in-progress`n", $script:Utf8)
        $null = & git -C $root add -A 2>&1
        $null = & git -C $root -c user.name=fixture -c user.email=fixture@example.invalid commit -q -m 'second feature' 2>&1
        $null = & git -C $root checkout -q -b 002-other 2>&1

        # The same line, typed in its own turn, for the second feature; then that turn captured a second time.
        $record = Add-SpecrewTestTypedTranscriptRecord -Text 'defer task T002 to beta45' -MessageId ('msg-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        foreach ($pass in 1, 2) {
            $null = & pwsh -NoProfile -NonInteractive -File $script:C3Runner -RepoRoot $script:RepoRoot -Root $root -Text 'defer task T002 to beta45' `
                -MessageId $record.MessageId -TranscriptPath $record.TranscriptPath -Land 'yes' 2>&1
        }
        $entries = @(script:Get-C3Entries -Root $root)
        $entries.Count | Should -Be 2 -Because ('the second feature''s deferral is its own decision; said: ' + (script:Get-C3Said -Root $root))
        @($entries | ForEach-Object { $_['Affected Iteration'] } | Sort-Object) | Should -Be @('specs\001-fixture\iterations\003', 'specs\002-other\iterations\001')
        @($entries | ForEach-Object { $_['Authorization Ref'] } | Select-Object -Unique).Count | Should -Be 2 -Because 'each typed occurrence has its own authorization ref'
        @($entries | ForEach-Object { $_['Decision ID'] } | Select-Object -Unique).Count | Should -Be 2 -Because 'each decision has its own ID'
        @(script:Get-C3Facts -Root $root).Count | Should -Be 2 -Because 'one capture per typed occurrence and target: the second capture of the same turn is the same capture'
        # The capture writer (shared-governance.ps1) and the guarded writer (this module) derive the same identity.
        foreach ($file in @(script:Get-C3Facts -Root $root)) {
            $fact = [IO.File]::ReadAllText($file) | ConvertFrom-Json
            $occurrence = Get-SpecrewItemDeferralOccurrence -Feature $fact.feature -Iteration $fact.iteration -ItemKind $fact.item_kind -Item $fact.item -TurnIdentity $fact.turn_identity -ResponseHash $fact.response_hash
            [IO.Path]::GetFileName($file) | Should -BeExactly ($occurrence.Substring(0, 16) + '.json')
            @($entries | Where-Object { $_['Authorization Ref'] -ceq ('typed-item-deferral:' + $occurrence.Substring(0, 32)) }).Count | Should -Be 1
        }
    }

    It 'defer task T002 to beta45: captured at the prompt, written at the turn end as one entry for task T002, and the deferred review row closes' {
        $root = script:New-C3Project -Name 'c3-task'
        script:Invoke-C3Typed -Root $root -Text 'defer task T002 to beta45'
        @(script:Get-C3Facts -Root $root).Count | Should -Be 1 -Because 'the prompt hook captures the typed line in the authority store'
        @(script:Get-C3Entries -Root $root).Count | Should -Be 0 -Because 'the entry is written once the host has recorded the message, at the turn end'
        $fact = [IO.File]::ReadAllText(@(script:Get-C3Facts -Root $root)[0]) | ConvertFrom-Json
        $fact.fact_type | Should -BeExactly 'item-deferral'
        $fact.authority_kind | Should -BeExactly 'human'
        script:Invoke-C3Landing -Root $root
        $entries = @(script:Get-C3Entries -Root $root)
        $entries.Count | Should -Be 1
        $entries[0]['Type'] | Should -BeExactly 'defer'
        $entries[0]['Deferred Item'] | Should -BeExactly 'task T002'
        $entries[0]['Affected Iteration'] | Should -BeExactly 'specs\001-fixture\iterations\003'
        $entries[0]['Destination'] | Should -BeExactly 'beta45'
        $entries[0]['Approving Human'] | Should -BeExactly 'the human, by typed line'
        $entries[0]['Authorization Ref'] | Should -Match '^typed-item-deferral:[0-9a-f]{32}$'
        $problems = @(script:Invoke-C3Reader -Root $root -Mode 'row' -Item 'T002' -Approval $entries[0]['Decision ID'] | Where-Object { $_ })
        $problems | Should -BeNullOrEmpty -Because 'the review row names the decision the human typed'
        script:Get-C3Said -Root $root | Should -Match ([regex]::Escape($entries[0]['Decision ID']))
        script:Invoke-C3Landing -Root $root
        @(script:Get-C3Entries -Root $root).Count | Should -Be 1 -Because 'a landed line is written once'
    }

    It 'defer requirement FR-002 to beta45: the entry names FR-002, its approving human passes, and the deferred Gap Ledger line closes end to end' {
        $root = script:New-C3Project -Name 'c3-requirement'
        script:Invoke-C3Typed -Root $root -Text 'defer requirement FR-002 to beta45' -Land
        $entries = @(script:Get-C3Entries -Root $root)
        $entries.Count | Should -Be 1
        $entries[0]['Affected Requirement'] | Should -BeExactly 'FR-002'
        $entries[0]['Deferred Item'] | Should -BeExactly 'requirement FR-002'
        $errors = @(script:Invoke-C3Reader -Root $root -Mode 'gap' -Item 'FR-002: deferred to beta45' | Where-Object { $_ })
        $errors | Should -BeNullOrEmpty -Because 'the Gap Ledger check reads the entry the typed line wrote, approving human included'
    }

    It 'defer hardening Rate limiting to beta45 closes the concern with both capture folders present; a reference to a missing item-deferral fact blocks' {
        $root = script:New-C3Project -Name 'c3-hardening'
        New-Item -ItemType Directory -Path (Join-Path $root '.specrew/review/stop-answer/run-other') -Force | Out-Null
        script:Invoke-C3Typed -Root $root -Text 'defer hardening Rate limiting to beta45' -Land
        $entries = @(script:Get-C3Entries -Root $root)
        $entries.Count | Should -Be 1
        $entries[0]['Deferred Item'] | Should -BeExactly 'hardening Rate limiting'
        (script:Invoke-C3Reader -Root $root -Mode 'hardening' -Item 'Rate limiting' -Approval $entries[0]['Decision ID']).blocks | Should -BeFalse -Because 'the Approval resolves to the typed item deferral, whichever capture folders exist'
        foreach ($file in @(script:Get-C3Facts -Root $root)) { Remove-Item -LiteralPath $file }
        (script:Invoke-C3Reader -Root $root -Mode 'hardening' -Item 'Rate limiting' -Approval $entries[0]['Decision ID']).blocks | Should -BeTrue -Because 'the store exists and holds no typed line for the reference'
    }

    It 'an item found only in another iteration of the feature is deferred there and named; a sealed iteration names the re-seal' {
        $root = script:New-C3Project -Name 'c3-other-iteration'
        script:Invoke-C3Typed -Root $root -Text 'defer task T009 to beta45' -Land
        $entries = @(script:Get-C3Entries -Root $root)
        $entries.Count | Should -Be 1
        $entries[0]['Affected Iteration'] | Should -BeExactly 'specs\001-fixture\iterations\001'
        $said = script:Get-C3Said -Root $root
        $said | Should -Match 'iteration 001'
        $said | Should -Match ([regex]::Escape("specrew reseal --feature 001-fixture --iteration 001"))
    }

    It 'an unknown, ambiguous, abandoned or finished item is refused, writes nothing, and the human is told why with the line form' {
        foreach ($case in @(
                @{ Text = 'defer task T999 to beta45'; Said = 'T999'; Form = 'defer task <id> to <destination>' }
                @{ Text = 'defer task T020 to beta45'; Said = 'iterations? 001 and 002'; Form = '' }
                @{ Text = 'defer task T030 to beta45'; Said = 'abandoned'; Form = '' }
                @{ Text = 'defer task T001 to beta45'; Said = 'already done'; Form = '' }
                @{ Text = 'defer hardening Audit trail to beta45'; Said = 'already addressed'; Form = '' }
                @{ Text = 'defer hardening Nothing here to beta45'; Said = 'Nothing here'; Form = 'defer hardening <concern> to <destination>' }
                @{ Text = 'defer task T002'; Said = 'needs a destination'; Form = 'defer task T002 to <destination>' }
            )) {
            $root = script:New-C3Project -Name ('c3-refused-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
            script:Invoke-C3Typed -Root $root -Text $case.Text -Land
            @(script:Get-C3Entries -Root $root).Count | Should -Be 0 -Because ("'{0}' defers nothing" -f $case.Text)
            @(script:Get-C3Facts -Root $root).Count | Should -Be 0 -Because ("'{0}' is not captured" -f $case.Text)
            $said = script:Get-C3Said -Root $root
            $said | Should -Match $case.Said -Because ("the refusal of '{0}' says why" -f $case.Text)
            $said | Should -Match ([regex]::Escape($case.Text)) -Because 'it names the line the human typed'
            if ($case.Form) { $said | Should -Match ([regex]::Escape($case.Form)) }
        }
    }

    It 'a deferral while a review round runs, or of an item already deferred, is refused and names why' {
        $root = script:New-C3Project -Name 'c3-round'
        $campaign = Get-ReviewCampaignIdForIteration -FeatureId '001-fixture' -IterationNumber '003'
        $claims = Join-Path $root (".specrew/review/authority/campaigns/{0}/claims/lin-001-fixture" -f $campaign)
        New-Item -ItemType Directory -Path $claims -Force | Out-Null
        [IO.File]::WriteAllText((Join-Path $claims '000001-held.json'), (@{ generation = 1; disposition = 'held'; run_id = 'run-live' } | ConvertTo-Json), $script:Utf8)
        script:Invoke-C3Typed -Root $root -Text 'defer task T002 to beta45' -Land
        @(script:Get-C3Entries -Root $root).Count | Should -Be 0
        script:Get-C3Said -Root $root | Should -Match 'review round is running'

        $root = script:New-C3Project -Name 'c3-twice'
        script:Invoke-C3Typed -Root $root -Text 'defer task T002 to beta45' -Land
        $first = @(script:Get-C3Entries -Root $root)[0]['Decision ID']
        $null = script:Get-C3Said -Root $root
        script:Invoke-C3Typed -Root $root -Text 'defer task T002 to beta46' -Land
        @(script:Get-C3Entries -Root $root).Count | Should -Be 1 -Because 'one deferral per item'
        $said = script:Get-C3Said -Root $root
        $said | Should -Match 'already deferred'
        $said | Should -Match ([regex]::Escape($first))
    }

    It 'the guarded writer refuses an item-deferral capture whose destination was changed after the human typed it' {
        $root = script:New-C3Project -Name 'c3-forged'
        script:Invoke-C3Typed -Root $root -Text 'defer task T002 to beta45'
        $path = @(script:Get-C3Facts -Root $root)[0]
        $fact = [IO.File]::ReadAllText($path) | ConvertFrom-Json
        $fact.destination = 'never'
        [IO.File]::WriteAllText($path, ($fact | ConvertTo-Json), $script:Utf8)
        { Write-SpecrewDeferDecisionEntry -ProjectRoot $root -CapturePath $path } | Should -Throw '*defer-entry-refused*'
        @(script:Get-C3Entries -Root $root).Count | Should -Be 0
    }

    It 'an entry is used only for the item it names: a review row, a hardening row and a Gap Ledger line citing another item''s deferral are refused' {
        $root = script:New-C3Project -Name 'c3-reuse'
        script:Invoke-C3Typed -Root $root -Text 'defer task T002 to beta45' -Land
        $decision = @(script:Get-C3Entries -Root $root)[0]['Decision ID']
        @(script:Invoke-C3Reader -Root $root -Mode 'row' -Item 'T003' -Approval $decision | Where-Object { $_ }) -join ' ' | Should -Match 'task T002'
        (script:Invoke-C3Reader -Root $root -Mode 'hardening' -Item 'Rate limiting' -Approval $decision).blocks | Should -BeTrue
        @(script:Invoke-C3Reader -Root $root -Mode 'gap' -Item 'finding-0123456789abcdef (major): deferred to beta45' | Where-Object { $_ }) -join ' ' | Should -Match 'finding-0123456789abcdef'
        # An entry from before entries named their item keeps passing.
        $ledger = Join-Path $root '.squad/decisions.md'
        [IO.File]::AppendAllText($ledger, ("`n## 2026-12-01T10:00:00Z {0} An older deferral`n`n- **Decision ID**: older-defer`n- **Type**: defer`n- **Affected Requirement**: (none)`n- **Affected Iteration**: specs\001-fixture\iterations\003`n- **Approving Human**: Maintainer`n- **Recorded At**: 2026-12-01T10:00:00Z`n- **Next Action**: deferred to beta45`n" -f [char]0x2014), $script:Utf8)
        @(script:Invoke-C3Reader -Root $root -Mode 'gap' -Item 'finding-0123456789abcdef (major): deferred to beta45' | Where-Object { $_ }) | Should -BeNullOrEmpty
    }

    It 'the turn end and the next message land captured item deferrals, and only the two landings call the guarded writer' {
        $handover = [IO.File]::ReadAllText((Join-Path $script:RepoRoot 'scripts/internal/bootstrap/HandoverStore.ps1'))
        ([regex]::Matches($handover, '(?m)^\s*.*Invoke-SpecrewItemDeferralLanding -ProjectRoot')).Count | Should -BeGreaterOrEqual 2 -Because 'the Stop path and the prompt path both land'
        $tokens = $null; $parseErrors = $null
        $ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $script:RepoRoot 'scripts/internal/bootstrap/HumanAuthorityStore.ps1'), [ref]$tokens, [ref]$parseErrors)
        $landing = $ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq 'Invoke-SpecrewItemDeferralLanding' }, $true)
        $landing | Should -Not -BeNullOrEmpty
        @($landing.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] -and [string]$n.GetCommandName() -ceq 'Write-SpecrewDeferDecisionEntry' }, $true)).Count | Should -Be 1
    }
}
