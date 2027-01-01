# Feature 207 iteration 002 T006 (FR-064, E216): THE REVIEW SIGN-OFF IS OFFERED AFTER EVERY OPEN FINDING OF THE LAST ROUND
# IS DEFERRED BY THE HUMAN'S TYPED LINES, AND THE PREFLIGHT-ONLY SYNC SAYS WHAT THE SYNC WILL.
#
# What the human met on beta44: the last round of the review found a major finding; they typed the line the stop offers
# for it, `defer finding <id> to <destination>`; the review ended with nothing open. The crew wrote the review record, a
# change of records only, and the review sign-off sync refused: "only governance and records files changed since your
# last review, but that review did not finish with a result that can sign anything off". It cost one more typed line (the
# partial sign-off). Three minutes earlier the same sync, run preflight-only, had reported success.
#
# The cause: the sign-off gate asked whether the latest result still has a blocking or major finding open by reading the
# result's own stored list, where the finding stays open for ever. The human's typed deferral is in the campaign's
# finding ledger, which the review loop reads and this rule did not. And the preflight-only run returned before the gate.
#
# This suite takes each line from where the product writes it:
#   - the rounds' results are published to a real authority store, the stop is written by the engine's own writer;
#   - the human's line goes through the prompt hook's capture, in a child process, with the host's record of the typed
#     message, and the review command lands it, in its own process, with only reviewer stubs on its PATH;
#   - the sign-off is asked of the boundary sync itself (the project's entry script, in its own process), preflight-only
#     and for real.
#
# The walk case of 002 T013 for this refusal is group 2: start from the refused state (every finding deferred, the review
# record committed), run the sign-off sync, reach the next step (the sign-off is offered).
#
# Everything runs in a temporary folder of its own with a private home and a private temp. The sync's child process
# finds a stand-in for npx and npm first on its PATH: the suite starts no npm.

$ErrorActionPreference = 'Stop'
$script:Failures = 0
$script:Checks = 0
function Assert-True {
    param([bool]$Condition, [string]$Message)
    $script:Checks++
    if ($Condition) { Write-Host ('  PASS: ' + $Message) } else { Write-Host ('  FAIL: ' + $Message); $script:Failures++ }
}

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$utf8 = [Text.UTF8Encoding]::new($false)
$feature = '001-fixture'; $iteration = '001'
$firstRun = 'run-deferral-round-1'; $stopRun = 'run-deferral-round-2'
$findingIds = @('finding-0123456789abcdef', 'finding-0123456789abcde0')

. (Join-Path $repoRoot 'tests/support/private-test-home.ps1')
$homeState = Enter-SpecrewPrivateTestHome -Label 'signoff-after-deferrals'
$Work = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('specrew-signoff-deferral-' + [guid]::NewGuid().ToString('N').Substring(0, 10))))
$envBefore = @{}
foreach ($name in @('USERPROFILE', 'HOME', 'TEMP', 'TMP', 'TMPDIR', 'PATH')) { $envBefore[$name] = [Environment]::GetEnvironmentVariable($name) }
$sessionBefore = @{}

Write-Host 'signoff-after-typed-deferrals'
try {
    $privateHome = Join-Path $Work 'home'; $privateTemp = Join-Path $Work 'tmp'
    New-Item -ItemType Directory -Path $privateHome, $privateTemp -Force | Out-Null
    $env:USERPROFILE = $privateHome; $env:HOME = $privateHome; $env:TEMP = $privateTemp; $env:TMP = $privateTemp; $env:TMPDIR = $privateTemp

    $reviewCli = Join-Path $repoRoot 'scripts/specrew-review.ps1'
    . (Join-Path $repoRoot 'scripts/internal/continuous-co-review/_load.ps1')
    foreach ($dependency in @('HumanAuthorityStore', 'ConversationCaptureAccessor', 'ClassificationEngine', 'ProjectMetadataAccessor', 'HandoverStore')) {
        . (Join-Path $repoRoot ('scripts/internal/bootstrap/' + $dependency + '.ps1'))
    }
    . (Join-Path $repoRoot 'tests/support/cited-typed-turn.ps1')
    . (Join-Path $repoRoot 'tests/support/reviewer-stub.ps1')
    $ErrorActionPreference = 'Stop'
    $campaign = Get-ReviewCampaignIdForIteration -FeatureId $feature -IterationNumber $iteration

    # The crew runs the review command inside a host session: the session signals are set to one host's for the run.
    $sessionSignals = @(Get-SpecrewAgentSessionSignalNames)
    foreach ($name in $sessionSignals) { $sessionBefore[$name] = [Environment]::GetEnvironmentVariable($name); [Environment]::SetEnvironmentVariable($name, $null) }
    [Environment]::SetEnvironmentVariable('CLAUDECODE', '1')

    $captureRunner = Join-Path $Work 'capture-runner.ps1'
    [IO.File]::WriteAllText($captureRunner, @'
param([string]$RepoRoot, [string]$Root, [string]$Text, [string]$HostKind, [string]$MessageId, [string]$TranscriptPath)
$ErrorActionPreference = 'Stop'
foreach ($dependency in @('HumanAuthorityStore', 'ConversationCaptureAccessor', 'ClassificationEngine', 'ProjectMetadataAccessor', 'HandoverStore')) {
    . (Join-Path $RepoRoot ('scripts/internal/bootstrap/' + $dependency + '.ps1'))
}
Invoke-SpecrewTypedAuthorityCapture -ProjectRoot $Root -Response $Text -HostKind $HostKind -SourceEvent 'UserPromptSubmit' `
    -MessageId $MessageId -SessionId 's1' -TurnOrigin 'typed-user' -TranscriptPath $TranscriptPath | Out-Null
'@, $utf8)

    function Invoke-FixtureGit([string]$Root, [string[]]$A) { $o = & git -C $Root -c user.name=Fixture -c user.email=fixture@specrew.local @A 2>&1; if ($LASTEXITCODE -ne 0) { throw ('git failed: ' + ($A -join ' ') + ' :: ' + ($o -join ' ')) } }

    function New-FixtureFinding([int]$Index, [string]$Severity) {
        $id = $findingIds[$Index]
        [pscustomobject][ordered]@{
            finding_id = $id; source_local_id = ('l' + $Index); lineage_id = ('lin-' + $id.Substring(8)); severity = $Severity; title = ('Empty store ' + $Index)
            description = 'Failure scenario: an empty store throws.'; location = ('src/app.ps1:' + ($Index + 1)); relevance = 'current'; resolution = 'open'; demoted = $false; demoted_from = ''
        }
    }

    # A project on its feature branch, in the implement window, with a review budget of two rounds. Both rounds are complete
    # and found the same findings, one per severity given; the second spent the budget, and its stop is the one the engine
    # writes for that round.
    # -RecordFirst: the iteration's review record is in the first commit, before the rounds, so nothing has to be
    # committed between the last round and the sign-off.
    function New-FixtureProject([string]$Name, [string[]]$Severities = @('major'), [switch]$RecordFirst) {
        $root = Join-Path $Work $Name
        New-Item -ItemType Directory -Path (Join-Path $root '.specrew'), (Join-Path $root "specs/$feature/iterations/$iteration"), (Join-Path $root 'src') -Force | Out-Null
        [IO.File]::WriteAllText((Join-Path $root "specs/$feature/spec.md"), "# Fixture design context`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root 'src/app.ps1'), "function Get-Answer { 42 }`n", $utf8)
        $iterationRoot = Join-Path $root "specs/$feature/iterations/$iteration"
        [IO.File]::WriteAllText((Join-Path $iterationRoot 'state.md'), "# State: $iteration`n`n**Current Phase**: before-implement`n**Iteration Status**: in-progress`n**Last Completed Task**: T001`n**Tasks Remaining**: none`n**In Progress**: none`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $iterationRoot 'tasks.md'), "# Tasks`n`n- [x] T001 Answer`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $iterationRoot 'tasks-progress.yml'), "feature: $feature`niteration: `"$iteration`"`ntasks:`n  T001:`n    title: Answer`n    status: done`n    started_at: `"2026-11-08T10:00:00Z`"`n    completed_at: `"2026-11-08T11:00:00Z`"`n    blocked_reason: `"`"`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root '.gitignore'), ".specrew/review/`n.specrew/start-context.json`n", $utf8)
        if ($RecordFirst) {
            [IO.File]::WriteAllText((Join-Path $iterationRoot 'review.md'), "# Review`n`nThe review's record, written before its last round.`n", $utf8)
            [IO.File]::WriteAllText((Join-Path $iterationRoot 'drift-log.md'), "# Drift`n`n- nothing yet`n", $utf8)
        }
        [IO.File]::WriteAllText((Join-Path $root '.specrew/config.yml'), "specrew_version: `"0.40.0`"`nbootstrap_mode: `"fixture`"`n", $utf8)
        Invoke-FixtureGit $root @('init', '-q', '-b', $feature)
        Invoke-FixtureGit $root @('add', '-A')
        Invoke-FixtureGit $root @('commit', '-qm', 'initial')
        $head = (@(& git -C $root rev-parse HEAD 2>&1))[0].ToString().Trim()
        $context = [ordered]@{
            session_state = [ordered]@{ active = $true; boundary_type = 'before-implement'; feature_ref = $feature; iteration_number = $iteration }
            boundary_enforcement = [ordered]@{ enabled = $true; last_authorized_boundary = 'before-implement'; pending_next_boundary = 'review-signoff'; bypass_history = @(); verdict_history = @([ordered]@{ from_boundary = 'tasks'; to_boundary = 'before-implement'; verdict_text = 'approved for before-implement'; feature_ref = $feature; recorded_at = '2026-11-01T10:00:00Z'; authorization_ref = 'auth-0123456789abcdef'; authorizing_human = 'fixture'; auth_commit_hash = $head }) }
        }
        [IO.File]::WriteAllText((Join-Path $root '.specrew/start-context.json'), ($context | ConvertTo-Json -Depth 8), $utf8)
        $digest = [string](Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $root).tree_id
        $store = Join-Path $root '.specrew/review/authority'
        $resolution = [pscustomobject]@{ budget_total = 2; host_order = @(); host_order_stated = $false; infra_failure_cap = 2; budget_source = 'plan'; ceiling = 10; plan_path = "specs/$feature/plan.md"; plan_hash = ('a' * 64) }
        $null = Add-ReviewCampaignBudgetGrantFact -StoreRoot $store -Fact (New-ReviewBudgetGrantFact -CampaignId $campaign -Resolution $resolution -VerdictEntry 'auth-0123456789abcdef' -ObservedAt '2026-11-08T08:00:00.0000000+00:00')
        $result = $null
        foreach ($round in @(@{ Run = $firstRun; Hour = '08' }, @{ Run = $stopRun; Hour = '09' })) {
            $index = 0
            $result = [pscustomobject][ordered]@{
                schema_version = '1.0'; campaign_id = $campaign; run_id = $round.Run; target_digest = $digest; harness_id = 'fixture'
                completion = 'complete'; verdict = 'findings'; runtime_outcome = 'completed'; termination_verified = $true; containment = 'verified'
                currentness = 'current'; validation = 'valid'; can_approve_current = $false; summary = 'findings'
                findings = @(foreach ($severity in $Severities) { New-FixtureFinding -Index $index -Severity $severity; $index++ })
                started_at = ('2026-11-09T{0}:00:00Z' -f $round.Hour); ended_at = ('2026-11-09T{0}:01:00Z' -f $round.Hour); duration_ms = 60000; examined_paths = @('src/app.ps1'); review_collected = $true
            }
            Request-ReviewAuthorityClaim -StoreRoot $store -CampaignId $campaign -RunId $round.Run -TargetLineage 'lin-001-fixture' -ObservedAt ('2026-11-09T{0}:00:00Z' -f $round.Hour) | Out-Null
            Publish-ReviewRunResultFact -StoreRoot $store -CampaignId $campaign -RunId $round.Run -Fact $result | Out-Null
            Complete-ReviewAuthorityClaim -StoreRoot $store -CampaignId $campaign -RunId $round.Run -TargetLineage 'lin-001-fixture' -Disposition released -ObservedAt ('2026-11-09T{0}:01:00Z' -f $round.Hour) | Out-Null
        }
        $observedAt = [DateTimeOffset]::UtcNow.AddSeconds(-5).ToString('o')
        $stop = Add-ReviewCampaignRoundPause -StoreRoot $store -CampaignId $campaign -RunId $stopRun -TargetDigest $digest -ProjectName $feature -Result $result -ObservedAt $observedAt -RepoRoot $root
        [pscustomobject]@{ root = $root; store = $store; stop = $stop; digest = $digest }
    }

    # The typed line as the host and the prompt hook leave it: the host's record of the typed message, and the hook's
    # capture given that message's id and record, in a child process.
    function Send-FixtureTypedLine($Project, [string]$Text) {
        $record = Add-SpecrewTestTypedTranscriptRecord -Text $Text -MessageId ('msg-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        $out = @(& pwsh -NoProfile -NonInteractive -File $captureRunner -RepoRoot $repoRoot -Root $Project.root -Text $Text -HostKind 'claude' -MessageId $record.MessageId -TranscriptPath $record.TranscriptPath 2>&1 | ForEach-Object { [string]$_ })
        if ($LASTEXITCODE -ne 0) { throw ('the capture child failed: ' + ($out -join ' ')) }
    }

    # The review command, in its own process with stdin closed, able to find only reviewer stubs.
    function Invoke-FixtureReviewCli($Project, [string[]]$CliArgs, [string]$Tag) {
        $out = Join-Path $Work ('cli-' + $Tag)
        [IO.File]::WriteAllText("$out.in", '')
        $stubDir = "$out-stub"; $marker = "$out-reviewer-started.txt"
        $commands = @('claude', 'codex', 'copilot', 'cursor-agent', 'agy')
        $null = New-SpecrewTestReviewerStub -Directory $stubDir -Marker $marker -CommandName $commands
        $safePath = Get-SpecrewTestReviewerSafePath -StubDirectory $stubDir
        Assert-SpecrewTestReviewerStubResolves -StubDirectory $stubDir -Path $safePath -CommandName $commands -RepoRoot $repoRoot
        $argumentList = @('-NoProfile', '-NonInteractive', '-File', $reviewCli, '-ProjectPath', $Project.root) + $CliArgs
        $pathBefore = $env:PATH
        try { $env:PATH = $safePath; $process = Start-Process -FilePath 'pwsh' -ArgumentList $argumentList -RedirectStandardInput "$out.in" -RedirectStandardOutput "$out.out" -RedirectStandardError "$out.err" -NoNewWindow -PassThru -Wait }
        finally { $env:PATH = $pathBefore }
        $text = (@("$out.out", "$out.err") | Where-Object { Test-Path -LiteralPath $_ } | ForEach-Object { Get-Content -LiteralPath $_ -Raw }) -join "`n"
        [pscustomobject]@{ ExitCode = $process.ExitCode; Text = ((([string]$text) -replace '\x1b\[[0-9;]*m', '') -replace '\s+', ' '); ReviewerStarted = (Test-Path -LiteralPath $marker) }
    }
    function Get-FixtureShort([string]$Text, [int]$Length = 260) { if ($Text.Length -le $Length) { $Text } else { $Text.Substring(0, $Length) + '...' } }

    # The review record the sign-off sync asks for, committed after the review ended: a change of records only.
    function Add-FixtureRecordsCommit($Project) {
        [IO.File]::WriteAllText((Join-Path $Project.root "specs/$feature/iterations/$iteration/review.md"), "# Review`n`nThe review ended with every finding deferred.`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $Project.root "specs/$feature/iterations/$iteration/drift-log.md"), "# Drift`n`n- the finding of the last round is deferred`n", $utf8)
        Invoke-FixtureGit $Project.root @('add', '-A')
        Invoke-FixtureGit $Project.root @('commit', '-qm', 'review record')
    }

    function Add-FixtureCodeCommit($Project) {
        [IO.File]::WriteAllText((Join-Path $Project.root 'src/app.ps1'), "function Get-Answer { 43 }`n", $utf8)
        Invoke-FixtureGit $Project.root @('add', '-A')
        Invoke-FixtureGit $Project.root @('commit', '-qm', 'code after the review')
    }

    # The human's deferral of one finding: typed at the stop, captured by the hook, landed by the review command.
    $launch = @('--live', '--feature', $feature, '--iteration', $iteration)
    function Send-FixtureDeferral($Project, [int]$Index, [string]$Tag) {
        Send-FixtureTypedLine $Project ('defer finding {0} to the next release' -f $findingIds[$Index])
        return (Invoke-FixtureReviewCli $Project $launch $Tag)
    }

    # The review sign-off, asked of the boundary sync itself: the project's entry script in its own process.
    $syncScript = Join-Path $repoRoot 'extensions/specrew-speckit/scripts/sync-boundary-state.ps1'
    function Invoke-FixtureSignoffSync($Project, [string]$Tag, [switch]$PreflightOnly, [string]$Boundary = 'review-signoff') {
        $out = Join-Path $Work ('sync-' + $Tag)
        [IO.File]::WriteAllText("$out.in", '')
        $argumentList = @('-NoProfile', '-NonInteractive', '-File', $syncScript, '-ProjectPath', $Project.root, '-BoundaryType', $Boundary, '-FeatureRef', $feature, '-IterationNumber', $iteration)
        if ($PreflightOnly) { $argumentList += '-PreflightOnly' }
        # The sync's lint step starts npx when a Markdown file has changed. None has here; a stand-in first on the PATH
        # makes sure that this suite starts no npm, whatever the step decides.
        $npmDir = "$out-npm"; $npmMarker = "$out-npm-started.txt"
        $null = New-SpecrewTestReviewerStub -Directory $npmDir -Marker $npmMarker -CommandName @('npx', 'npm')
        $pathBefore = $env:PATH
        try { $env:PATH = $npmDir + [IO.Path]::PathSeparator + $pathBefore; $process = Start-Process -FilePath 'pwsh' -ArgumentList $argumentList -RedirectStandardInput "$out.in" -RedirectStandardOutput "$out.out" -RedirectStandardError "$out.err" -NoNewWindow -PassThru -Wait }
        finally { $env:PATH = $pathBefore }
        $text = (@("$out.out", "$out.err") | Where-Object { Test-Path -LiteralPath $_ } | ForEach-Object { Get-Content -LiteralPath $_ -Raw }) -join "`n"
        # A refusal comes back as PowerShell's error report, which wraps the message with a bar at each line start.
        [pscustomobject]@{ ExitCode = $process.ExitCode; Text = (((([string]$text) -replace '\x1b\[[0-9;]*m', '') -replace '(?m)^\s*\|\s?', '') -replace '\s+', ' ') }
    }
    function Get-FixtureGateReason([string]$Text) { if ($Text -match 'review-signoff (?:refused|would be refused) \((?<reason>[a-z][a-z0-9:-]*)\)') { $Matches['reason'] } else { '' } }
    function Get-FixtureTreeState($Project) { (@(& git -C $Project.root status --porcelain 2>&1) -join '|') + '#' + (@(Get-ChildItem -LiteralPath (Join-Path $Project.root '.specrew') -Recurse -File -Force | Sort-Object FullName | ForEach-Object { $_.FullName.Substring($Project.root.Length) + ':' + $_.Length + ':' + $_.LastWriteTimeUtc.Ticks }) -join '|') }

    function Get-FixtureOpenCount($Project) { @(Get-ReviewCampaignOpenFindings -StoreRoot $Project.store -CampaignId $campaign).Count }
    function Get-FixturePacketFile($Project) {
        $file = Join-Path $Project.root '.specrew/runtime/pending-verdict-stop.md'
        if (Test-Path -LiteralPath $file -PathType Leaf) { Get-Content -LiteralPath $file -Raw } else { '' }
    }
    function Get-FixtureGateRecord($Project) {
        $file = Join-Path $Project.root '.specrew/review/signoff-gate/latest.json'
        if (Test-Path -LiteralPath $file -PathType Leaf) { (Get-Content -LiteralPath $file -Raw | ConvertFrom-Json -Depth 100).decision } else { $null }
    }
    $refusedReason = 'records-only-delta-over-non-authorizing-result'

    Write-Host ''
    Write-Host '  --- 1. the stop of the last round, and the human''s typed deferral of its one major finding ---'
    $deferred = New-FixtureProject 'deferred-major'
    $surface = @($deferred.stop.surface) -join "`n"
    Assert-True ([bool]$deferred.stop.recorded -and $surface -match '(?m)^\s*defer finding <id> to ') 'the stop of the round offers the line: defer finding <id> to <backlog item or iteration>'
    Assert-True ($surface -match [regex]::Escape($findingIds[0])) 'the stop names the open finding itself'
    $landing = Send-FixtureDeferral $deferred 0 'deferred-major'
    Assert-True ($landing.Text -match ('Your answer to the review stop was recorded: defer finding ' + [regex]::Escape($findingIds[0]))) ("the review command recorded the typed deferral ({0})" -f (Get-FixtureShort $landing.Text 160))
    Assert-True (-not $landing.ReviewerStarted) 'no reviewer was started'
    Assert-True ((Get-FixtureOpenCount $deferred) -eq 0) ("the campaign's finding ledger holds nothing open ({0} open)" -f (Get-FixtureOpenCount $deferred))

    Write-Host ''
    Write-Host '  --- 2. the review record is committed, and the sign-off sync is run (the walk case of 002 T013) ---'
    Add-FixtureRecordsCommit $deferred
    $before = Get-FixtureTreeState $deferred
    $preflight = Invoke-FixtureSignoffSync $deferred 'deferred-major-preflight' -PreflightOnly
    Assert-True ($preflight.ExitCode -eq 0 -and $preflight.Text -match '"preflight_only": true') ("the preflight-only run reports that the sign-off is ready: exit {0} ({1})" -f $preflight.ExitCode, (Get-FixtureShort $preflight.Text 200))
    Assert-True ((Get-FixtureTreeState $deferred) -ceq $before) 'the preflight-only run changed no file of the project'
    $signoff = Invoke-FixtureSignoffSync $deferred 'deferred-major-sync'
    Assert-True ((Get-FixtureGateReason $signoff.Text) -cne $refusedReason) ("the sync is not refused as a review that can sign nothing off (reason '{0}')" -f (Get-FixtureGateReason $signoff.Text))
    Assert-True ($signoff.Text -notmatch 'approved for partial review signoff') 'the human is not asked for the partial sign-off line'
    Assert-True ($signoff.ExitCode -eq 0 -and $signoff.Text -match '"pending_verdict_approval_phrase": "approved for review-signoff"') ("the sync passes and offers the review sign-off: exit {0} ({1})" -f $signoff.ExitCode, (Get-FixtureShort $signoff.Text 200))
    $gateRecord = Get-FixtureGateRecord $deferred
    $gateDecision = if ($null -ne $gateRecord) { [string]$gateRecord.decision } else { '(no record)' }
    $gateReason = if ($null -ne $gateRecord) { [string]$gateRecord.reason } else { '' }
    Assert-True ($gateDecision -ceq 'allow' -and $gateReason -cne 'human-authorized-partial-override') ("the sign-off gate's record reads allow, and not by a partial sign-off (decision '{0}', reason '{1}')" -f $gateDecision, $gateReason)
    Assert-True ((Get-FixturePacketFile $deferred) -match 'Deferred findings line \(include it verbatim in the packet''s What Needs Your Review\): Findings of this review deferred or dropped by your typed lines: 1, of them blocking: 0\.') 'the file the sign-off stop''s packet is written from counts what the human deferred: 1, of them blocking: 0'
    Assert-True ((Get-FixtureOpenCount $deferred) -eq 0 -and @(Get-ReviewCampaignHumanDispositionFacts -StoreRoot $deferred.store -CampaignId $campaign -RunId $stopRun).Count -eq 0) 'nothing was accepted or reopened on the way: the deferral is the only answer on record'

    Write-Host ''
    Write-Host '  --- 3. the preflight-only run reaches the sign-off gate: it says what the sync will ---'
    $open = New-FixtureProject 'open-major'
    Add-FixtureRecordsCommit $open
    $openBefore = Get-FixtureTreeState $open
    $openPreflight = Invoke-FixtureSignoffSync $open 'open-major-preflight' -PreflightOnly
    Assert-True ($openPreflight.ExitCode -ne 0 -and $openPreflight.Text -notmatch '"success": true') ("with the major finding still open, the preflight-only run does not report success (exit {0})" -f $openPreflight.ExitCode)
    Assert-True ((Get-FixtureGateReason $openPreflight.Text) -ceq $refusedReason) ("it names the sign-off gate's reason (found '{0}')" -f (Get-FixtureGateReason $openPreflight.Text))
    Assert-True ($openPreflight.Text -match 'preflight-only run: nothing was written') 'it says that it was the preflight-only run and that nothing was written'
    Assert-True ((Get-FixtureTreeState $open) -ceq $openBefore -and $null -eq (Get-FixtureGateRecord $open)) 'and nothing was written: no file of the project changed, and the gate left no record'
    $openSync = Invoke-FixtureSignoffSync $open 'open-major-sync'
    Assert-True ($openSync.ExitCode -ne 0 -and (Get-FixtureGateReason $openSync.Text) -ceq $refusedReason) ("the sync itself then refuses for the same reason (exit {0}, reason '{1}')" -f $openSync.ExitCode, (Get-FixtureGateReason $openSync.Text))

    Write-Host ''
    Write-Host '  --- 4. controls: what still holds the sign-off ---'
    $oneOfTwo = New-FixtureProject 'one-of-two' -Severities @('major', 'major')
    $null = Send-FixtureDeferral $oneOfTwo 0 'one-of-two'
    Add-FixtureRecordsCommit $oneOfTwo
    $oneOfTwoSync = Invoke-FixtureSignoffSync $oneOfTwo 'one-of-two-sync'
    Assert-True ((Get-FixtureOpenCount $oneOfTwo) -eq 1 -and $oneOfTwoSync.ExitCode -ne 0 -and (Get-FixtureGateReason $oneOfTwoSync.Text) -ceq $refusedReason) ("one of two major findings deferred: the other is still open and the sync refuses (exit {0}, reason '{1}')" -f $oneOfTwoSync.ExitCode, (Get-FixtureGateReason $oneOfTwoSync.Text))

    $toFix = New-FixtureProject 'fix-answer'
    Send-FixtureTypedLine $toFix ('fix finding {0}' -f $findingIds[0])
    $null = Invoke-FixtureReviewCli $toFix $launch 'fix-answer'
    Add-FixtureRecordsCommit $toFix
    $toFixSync = Invoke-FixtureSignoffSync $toFix 'fix-answer-sync'
    Assert-True ((Get-FixtureOpenCount $toFix) -eq 1 -and $toFixSync.ExitCode -ne 0 -and (Get-FixtureGateReason $toFixSync.Text) -ceq $refusedReason) ("a finding answered with 'fix finding' stays open and the sync refuses (exit {0}, reason '{1}')" -f $toFixSync.ExitCode, (Get-FixtureGateReason $toFixSync.Text))

    $moved = New-FixtureProject 'code-after-deferral'
    $null = Send-FixtureDeferral $moved 0 'code-after-deferral'
    Add-FixtureCodeCommit $moved
    Add-FixtureRecordsCommit $moved
    $movedSync = Invoke-FixtureSignoffSync $moved 'code-after-deferral-sync'
    Assert-True ($movedSync.ExitCode -ne 0 -and -not [string]::IsNullOrWhiteSpace((Get-FixtureGateReason $movedSync.Text))) ("code changed after the deferral: the review no longer covers the files and the sync refuses at the gate (exit {0}, reason '{1}')" -f $movedSync.ExitCode, (Get-FixtureGateReason $movedSync.Text))

    # A deferral names one finding and the stop says what it does ("moves that finding to the place you name and closes it
    # here"), whatever its severity. The line that ends a review without naming a finding still refuses a blocking one
    # (tests/integration/review-stop-here-after-major.tests.ps1, group 4).
    $blocking = New-FixtureProject 'deferred-blocking' -Severities @('blocking')
    $null = Send-FixtureDeferral $blocking 0 'deferred-blocking'
    Add-FixtureRecordsCommit $blocking
    $blockingSync = Invoke-FixtureSignoffSync $blocking 'deferred-blocking-sync'
    Assert-True ((Get-FixtureOpenCount $blocking) -eq 0 -and $blockingSync.ExitCode -eq 0) ("a blocking finding deferred by its own typed line is closed, as the stop says, and the sign-off is offered (exit {0}, reason '{1}')" -f $blockingSync.ExitCode, (Get-FixtureGateReason $blockingSync.Text))
    Assert-True ((Get-FixturePacketFile $blocking) -match 'deferred or dropped by your typed lines: 1, of them blocking: 1\.') 'and the sign-off stop counts it as blocking: 1, of them blocking: 1'

    $minorOnly = New-FixtureProject 'nothing-deferred' -Severities @('minor')
    Add-FixtureRecordsCommit $minorOnly
    $minorSync = Invoke-FixtureSignoffSync $minorOnly 'nothing-deferred-sync'
    $minorPacket = Get-FixturePacketFile $minorOnly
    Assert-True ($minorSync.ExitCode -eq 0 -and $minorPacket -match 'approved for review-signoff' -and $minorPacket -notmatch 'deferred or dropped') ("a review that left nothing deferred or dropped gets no such line (exit {0})" -f $minorSync.ExitCode)

    Write-Host ''
    Write-Host '  --- 5. nothing is committed between the deferral and the sign-off (review round 1, finding-26d63f117f511726) ---'
    # The review record was committed before the last round, so the files are still the ones that round reviewed when the
    # sign-off is asked for: the stop of that round is on the current files. Groups 1 to 4 commit the record after the
    # deferral, which moves the files off the stop's digest, and never met the stop.
    function Get-FixtureDigest($Project) { [string](Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $Project.root).tree_id }
    $stopReason = 'human-pause-decision-outstanding'
    $held = New-FixtureProject 'same-files-open' -RecordFirst
    $heldPreflight = Invoke-FixtureSignoffSync $held 'same-files-open-preflight' -PreflightOnly
    Assert-True ($heldPreflight.ExitCode -ne 0 -and (Get-FixtureGateReason $heldPreflight.Text) -ceq $stopReason) ("control: with the finding open and the stop unanswered, the preflight-only run names the stop (exit {0}, reason '{1}')" -f $heldPreflight.ExitCode, (Get-FixtureGateReason $heldPreflight.Text))
    Assert-True ($heldPreflight.Text -match 'This review is waiting for your decision; nothing is running and nothing is being spent\.') 'and says that the review is waiting for the human''s decision'

    $same = New-FixtureProject 'same-files-deferred' -RecordFirst
    $sameLanding = Send-FixtureDeferral $same 0 'same-files-deferred'
    Assert-True ($sameLanding.Text -match 'Your answer to the review stop was recorded: defer finding ' -and (Get-FixtureOpenCount $same) -eq 0) 'the typed deferral is recorded and the ledger holds nothing open'
    Assert-True ((Get-FixtureDigest $same) -ceq [string]$same.digest -and [string]::IsNullOrWhiteSpace((@(& git -C $same.root status --porcelain --untracked-files=no 2>&1) -join ''))) 'the files are the ones the last round reviewed: no tracked file changed, the same digest (the deferral''s own entry is written outside the reviewed files)'
    $sameBefore = Get-FixtureTreeState $same
    $samePreflight = Invoke-FixtureSignoffSync $same 'same-files-deferred-preflight' -PreflightOnly
    Assert-True ((Get-FixtureGateReason $samePreflight.Text) -cne $stopReason) ("the preflight-only run does not say a decision is outstanding (reason '{0}')" -f (Get-FixtureGateReason $samePreflight.Text))
    Assert-True ($samePreflight.ExitCode -eq 0 -and $samePreflight.Text -match '"preflight_only": true') ("it reports that the sign-off is ready: exit {0} ({1})" -f $samePreflight.ExitCode, (Get-FixtureShort $samePreflight.Text 200))
    Assert-True ((Get-FixtureTreeState $same) -ceq $sameBefore) 'and changed no file of the project'
    $sameSync = Invoke-FixtureSignoffSync $same 'same-files-deferred-sync'
    Assert-True ((Get-FixtureGateReason $sameSync.Text) -cne $stopReason) ("the sync does not say a decision is outstanding (reason '{0}')" -f (Get-FixtureGateReason $sameSync.Text))
    Assert-True ($sameSync.ExitCode -eq 0 -and $sameSync.Text -match '"pending_verdict_approval_phrase": "approved for review-signoff"') ("the sync passes and offers the review sign-off: exit {0} ({1})" -f $sameSync.ExitCode, (Get-FixtureShort $sameSync.Text 200))
    Assert-True ((Get-FixturePacketFile $same) -match 'deferred or dropped by your typed lines: 1, of them blocking: 0\.') 'and the sign-off stop counts the deferred finding'

    Write-Host ''
    Write-Host '  --- 6. what the sign-off leaves behind is named (feature 207 iteration 003 T010; FR-096, FR-032) ---'
    # The packet file, the listing and the retro name each finding the human closed: a deferred one with where it goes, a
    # dropped one as dropped. The partial sign-off does too, and says that it is partial.
    function Get-FixtureListing($Project) {
        $file = Join-Path $Project.root "specs/$feature/iterations/$iteration/review-signoff-listing.json"
        if (Test-Path -LiteralPath $file -PathType Leaf) { Get-Content -LiteralPath $file -Raw | ConvertFrom-Json } else { $null }
    }
    function Get-FixtureDecided($Project) { @((Get-FixtureListing $Project).PSObject.Properties['decided'].Value | ForEach-Object { '{0}:{1}:{2}' -f $_.state, $_.finding_id, $_.deferred_to }) -join ' ' }
    $both = New-FixtureProject 'left-behind' -Severities @('major', 'major')
    $null = Send-FixtureDeferral $both 0 'left-behind-defer'
    Send-FixtureTypedLine $both ('drop finding {0}' -f $findingIds[1])
    $null = Invoke-FixtureReviewCli $both $launch 'left-behind-drop'
    Add-FixtureRecordsCommit $both
    $bothSync = Invoke-FixtureSignoffSync $both 'left-behind-sync'
    Assert-True ($bothSync.ExitCode -eq 0) ("one deferred and one dropped: the sign-off is offered (exit {0}, reason '{1}')" -f $bothSync.ExitCode, (Get-FixtureGateReason $bothSync.Text))
    $deferredLine = 'Deferred to the next release: {0} (major) Empty store 0 at src/app.ps1:1' -f $findingIds[0]
    $droppedLine = 'Dropped: {0} (major) Empty store 1 at src/app.ps1:2' -f $findingIds[1]
    $bothPacket = Get-FixturePacketFile $both
    Assert-True ($bothPacket.Contains($deferredLine) -and $bothPacket.Contains($droppedLine)) 'the packet file names the deferred one with where it goes, and the dropped one'
    Assert-True ($bothPacket -notmatch 'This sign-off is partial') 'and does not say that the sign-off is partial'
    Assert-True ((Get-FixtureDecided $both) -ceq ('deferred:{0}:the next release dropped:{1}:' -f $findingIds[0], $findingIds[1])) ("the listing holds both, by state ({0})" -f (Get-FixtureDecided $both))

    $partial = New-FixtureProject 'left-behind-partial' -Severities @('major', 'major')
    $null = Send-FixtureDeferral $partial 0 'left-behind-partial'
    Add-FixtureCodeCommit $partial
    Add-FixtureRecordsCommit $partial
    $null = Invoke-FixtureSignoffSync $partial 'left-behind-partial-refused'
    Send-FixtureTypedLine $partial 'approved for partial review signoff - the second finding is known'
    $partialSync = Invoke-FixtureSignoffSync $partial 'left-behind-partial-sync'
    $partialReason = [string](Get-FixtureGateRecord $partial).reason
    Assert-True ($partialSync.ExitCode -eq 0 -and $partialReason -ceq 'human-authorized-partial-override') ("the typed partial sign-off is taken (exit {0}, reason '{1}')" -f $partialSync.ExitCode, $partialReason)
    $partialPacket = Get-FixturePacketFile $partial
    Assert-True ($partialPacket -match 'This sign-off is partial: the last review does not cover the files as they are now\.') 'its packet file says that the sign-off is partial'
    Assert-True ($partialPacket.Contains($deferredLine) -and $partialPacket.Contains(('Not covered (still open): {0} (major) Empty store 1 at src/app.ps1:2' -f $findingIds[1]))) 'and names the deferred one and the open one'
    $partialListing = Get-FixtureListing $partial
    Assert-True ($null -ne $partialListing -and (@($partialListing.items | ForEach-Object { $_.kind + ':' + $_.finding_id }) -join ' ') -ceq ('not-covered:' + $findingIds[1])) 'its listing holds the open one'
    Assert-True ((Get-FixtureDecided $partial) -ceq ('deferred:{0}:the next release' -f $findingIds[0])) 'and the deferred one'

    Write-Host ''
    Write-Host '  --- 7. a fix that no review round has seen is named (feature 207 iteration 003 T014; FR-085) ---'
    # The iteration is not before a release, as its plan says. Two findings are open and the round budget is spent; the crew
    # fixes one and records it, and the human defers the other. The sign-off opens, and the packet file, the listing, the
    # review record and the retro name the fix and the files that changed since the round.
    function Set-FixtureRelease($Project, [string]$Value) { [IO.File]::WriteAllText((Join-Path $Project.root "specs/$feature/plan.md"), "# Plan`n`n## Before a release`n`n**Before a Release (iteration $iteration)**: $Value`n", $utf8) }
    function Get-FixtureReviewRecord($Project) { Get-Content -LiteralPath (Join-Path $Project.root "specs/$feature/iterations/$iteration/review.md") -Raw }
    $fixed = New-FixtureProject 'fixed-after' -Severities @('blocking', 'major')
    Set-FixtureRelease $fixed 'no'
    $null = Send-FixtureDeferral $fixed 1 'fixed-after-defer'
    Add-FixtureCodeCommit $fixed
    $fixCommit = (@(& git -C $fixed.root rev-parse HEAD 2>&1))[0].ToString().Trim().Substring(0, 10)
    $record = Invoke-FixtureReviewCli $fixed @('--record-fix', $findingIds[0], '--commit', 'HEAD', '--feature', $feature, '--iteration', $iteration) 'fixed-after-record'
    Assert-True ($record.ExitCode -eq 0) ("the fix is recorded (exit {0}: {1})" -f $record.ExitCode, (Get-FixtureShort $record.Text))
    Add-FixtureRecordsCommit $fixed
    $fixedSync = Invoke-FixtureSignoffSync $fixed 'fixed-after-sync'
    $fixedReason = [string](Get-FixtureGateRecord $fixed).reason
    Assert-True ($fixedSync.ExitCode -eq 0 -and $fixedReason -ceq 'fixed-after-the-round') ("the sign-off is offered (exit {0}, reason '{1}')" -f $fixedSync.ExitCode, $fixedReason)
    $fixedLine = 'Fixed by the crew, not reviewed: {0} (blocking) Empty store 0 at src/app.ps1:1 - commit {1}' -f $findingIds[0], $fixCommit
    $changedLine = 'Changed since the last review round, seen by no review: specs/{0}/plan.md, src/app.ps1' -f $feature
    $fixedPacket = Get-FixturePacketFile $fixed
    Assert-True ($fixedPacket.Contains($fixedLine)) 'the packet file names the fix, with its commit'
    Assert-True ($fixedPacket.Contains($changedLine)) 'and every file that changed since the round'
    Assert-True ($fixedPacket.Contains('This iteration is not before a release, as its plan says')) 'and says why no round was asked for'
    Assert-True (-not $fixedPacket.Contains('Not covered (still open): ' + $findingIds[0])) 'and does not show the fixed one as still open too'
    $fixedListing = Get-FixtureListing $fixed
    $fixedItem = @($fixedListing.items)[0]
    Assert-True ([string]$fixedItem.finding_id -ceq $findingIds[0] -and [string]$fixedItem.PSObject.Properties['state'].Value -ceq 'fixed-not-reviewed' -and [string]$fixedItem.PSObject.Properties['fix_commit'].Value -match ('^' + $fixCommit)) 'the listing holds its state and its commit'
    Assert-True ((@($fixedListing.PSObject.Properties['changed_since_review'].Value) -join ' ') -ceq "specs/$feature/plan.md src/app.ps1") 'and the files'
    $fixedRecord = Get-FixtureReviewRecord $fixed
    Assert-True ($fixedRecord.Contains('The review ended with every finding deferred.') -and $fixedRecord.Contains('## Fixed After the Last Review Round') -and $fixedRecord.Contains($fixedLine) -and $fixedRecord.Contains($changedLine)) 'the review record names both, in a section of its own after what the crew wrote'
    Assert-True (-not ($fixedRecord -match '(?s)SPECREW-DERIVED-INDEPENDENT-REVIEW v1.*Fixed by the crew')) 'and not in the derived block'
    # The crew commits the record and the listing, as after every sign-off sync, and runs the sync once more.
    Invoke-FixtureGit $fixed.root @('add', '-A'); Invoke-FixtureGit $fixed.root @('commit', '-qm', 'the sign-off record')
    $again = Invoke-FixtureSignoffSync $fixed 'fixed-after-again'
    Assert-True ($again.ExitCode -eq 0 -and (Get-FixtureReviewRecord $fixed) -ceq $fixedRecord) ("the sync run again changes nothing in the record (exit {0})" -f $again.ExitCode)
    Assert-True ((Get-FixtureReviewRecord $both) -notmatch 'Fixed After the Last Review Round') 'a sign-off with no change after the round adds no section'
    Invoke-FixtureGit $fixed.root @('add', '-A'); Invoke-FixtureGit $fixed.root @('commit', '-q', '--allow-empty', '-m', 'before the closeout')
    $closeout = Invoke-FixtureSignoffSync $fixed 'fixed-after-closeout' -Boundary 'feature-closeout'
    Assert-True ($closeout.ExitCode -ne 0 -and $closeout.Text -match 'feature-closeout refused' -and $closeout.Text.Contains($findingIds[0]) -and $closeout.Text.Contains('specrew review --live')) ("the feature closeout is refused and names the fix and the round (exit {0}: {1})" -f $closeout.ExitCode, (Get-FixtureShort $closeout.Text))

    Write-Host ''
    Write-Host '  --- 8. before a release: the ordinary line is refused over an unreviewed fix, the partial line works with a warning (003 T015; FR-088) ---'
    $held = New-FixtureProject 'held' -Severities @('major')
    Set-FixtureRelease $held 'yes'
    $null = Invoke-FixtureReviewCli $held @('--pause-choice', 'stop-here') 'held-none'
    Add-FixtureCodeCommit $held
    $heldRecord = Invoke-FixtureReviewCli $held @('--record-fix', $findingIds[0], '--commit', 'HEAD', '--feature', $feature, '--iteration', $iteration) 'held-record'
    $warning = 'This iteration is before a release, and these fixes have not been reviewed:'
    Assert-True ($heldRecord.ExitCode -eq 0) ("the fix is recorded (exit {0})" -f $heldRecord.ExitCode)
    Assert-True ($heldRecord.Text.Contains($warning + ' ' + $findingIds[0])) ('and the answer says it, before any line is typed: {0}' -f (Get-FixtureShort $heldRecord.Text))
    Add-FixtureRecordsCommit $held
    $heldSync = Invoke-FixtureSignoffSync $held 'held-refused'
    Assert-True ($heldSync.ExitCode -ne 0 -and (Get-FixtureGateReason $heldSync.Text) -ceq 'fixes-not-reviewed') ("the ordinary sign-off is refused (exit {0}, reason '{1}')" -f $heldSync.ExitCode, (Get-FixtureGateReason $heldSync.Text))
    Assert-True ($heldSync.Text.Contains($warning) -and $heldSync.Text.Contains($findingIds[0]) -and $heldSync.Text.Contains('specrew review --live')) 'the refusal names the fix and the review round'
    Assert-True ($heldSync.Text -notmatch 'partial') 'and offers nothing that looks like a shortcut'
    Send-FixtureTypedLine $held 'approved for partial review signoff - the fix is known and small'
    $heldPartial = Invoke-FixtureSignoffSync $held 'held-partial'
    Assert-True ($heldPartial.ExitCode -eq 0 -and [string](Get-FixtureGateRecord $held).reason -ceq 'human-authorized-partial-override') ("the human's typed partial line still works (exit {0})" -f $heldPartial.ExitCode)
    Assert-True ((Get-FixturePacketFile $held).Contains($warning + ' ' + $findingIds[0])) 'the packet file carries the warning with the fix named'
    Assert-True ((Get-FixtureReviewRecord $held).Contains($warning + ' ' + $findingIds[0])) 'and so does the review record'
    Invoke-FixtureGit $held.root @('add', '-A'); Invoke-FixtureGit $held.root @('commit', '-qm', 'the sign-off record')
    $heldCloseout = Invoke-FixtureSignoffSync $held 'held-closeout' -Boundary 'feature-closeout'
    Assert-True ($heldCloseout.ExitCode -ne 0 -and $heldCloseout.Text -match 'feature-closeout refused' -and $heldCloseout.Text.Contains($findingIds[0])) 'and the feature closeout is refused until a round has answered the fix'
}
finally {
    Exit-SpecrewPrivateTestHome -State $homeState
    foreach ($name in $sessionBefore.Keys) { [Environment]::SetEnvironmentVariable($name, $sessionBefore[$name]) }
    if ($sessionBefore.Count -gt 0 -and -not $sessionBefore.ContainsKey('CLAUDECODE')) { [Environment]::SetEnvironmentVariable('CLAUDECODE', $null) }
    foreach ($name in $envBefore.Keys) { [Environment]::SetEnvironmentVariable($name, $envBefore[$name]) }
    try { if ([IO.Directory]::Exists($Work)) { Get-ChildItem -LiteralPath $Work -Recurse -Force -File | ForEach-Object { $_.Attributes = 'Normal' }; [IO.Directory]::Delete($Work, $true) } }
    catch { Write-Warning ("temporary folder not removed: {0}: {1}" -f $Work, $_.Exception.Message) }
}

Write-Host ''
if ($script:Failures -gt 0) { Write-Host ("signoff-after-typed-deferrals: {0} of {1} assertions FAILED" -f $script:Failures, $script:Checks); exit 1 }
Write-Host ("signoff-after-typed-deferrals: all {0} assertions pass" -f $script:Checks)
exit 0
