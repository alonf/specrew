# Feature 207 iteration 002 T028 (FR-078): THE REVIEW SIGN-OFF SYNC APPLIES THE HUMAN'S STORED TYPED STOP LINES ITSELF.
#
# What a human met on beta44: one round of two found major findings; the crew asked what should happen to them (the review
# command's --ask, a stop that waits for the human's judgment); the human typed a deferral for each finding; the crew asked
# for the sign-off. Only a review launch applied typed lines and none was run, so none of the lines counted, and the
# sign-off was refused. It cost the partial sign-off line.
#
# The sync now applies the stored lines first, by the landing the review command uses, and a question the crew asked about
# the findings counts as answered, for the sign-off, once the human's typed lines have left no blocking or major finding
# open. In every group below no review command runs between the typed lines and the sync.
#
# This suite takes each line from where the product writes it:
#   - the round's result is published to a real authority store; the crew's question is asked through the review command,
#     in its own process, with only reviewer stubs on its PATH;
#   - the human's lines go through the prompt hook's capture, in a child process, with the host's record of the typed
#     message;
#   - the sign-off is asked of the boundary sync itself (the project's entry script, in its own process), preflight-only
#     and for real.
#
# Group 1 is the order the human met, and also the project that was updated with lines typed and never applied: the stored
# line's fields are the ones 0.40.0-beta44 wrote. Its fixture is the one of signoff-applies-typed-lines, with one round
# of two run.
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
$firstRun = 'run-lines-round-1'; $stopRun = 'run-lines-round-2'
$findingIds = @('finding-0123456789abcdef', 'finding-0123456789abcde0', 'finding-0123456789abcde1')

. (Join-Path $repoRoot 'tests/support/private-test-home.ps1')
$homeState = Enter-SpecrewPrivateTestHome -Label 'signoff-applies-lines'
$Work = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('specrew-signoff-lines-' + [guid]::NewGuid().ToString('N').Substring(0, 10))))
$envBefore = @{}
foreach ($name in @('USERPROFILE', 'HOME', 'TEMP', 'TMP', 'TMPDIR', 'PATH')) { $envBefore[$name] = [Environment]::GetEnvironmentVariable($name) }
$sessionBefore = @{}

Write-Host 'signoff-applies-typed-lines'
try {
    $privateHome = Join-Path $Work 'home'; $privateTemp = Join-Path $Work 'tmp'
    New-Item -ItemType Directory -Path $privateHome, $privateTemp -Force | Out-Null
    $env:USERPROFILE = $privateHome; $env:HOME = $privateHome; $env:TEMP = $privateTemp; $env:TMP = $privateTemp; $env:TMPDIR = $privateTemp

    $reviewCli = Join-Path $repoRoot 'scripts/specrew-review.ps1'
    . (Join-Path $repoRoot 'scripts/internal/continuous-co-review/_load.ps1')
    # The turn end's reader of an open review stop, for what is put to the agent before and after the sign-off is offered.
    . (Join-Path $repoRoot 'scripts/internal/continuous-co-review/continuous-co-review-navigator.ps1')
    . (Join-Path $repoRoot 'scripts/internal/continuous-co-review/worktree-navigator.ps1')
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
    # -Rounds 1: only the first of the two rounds has run, so the budget is not spent and the engine wrote no stop.
    function New-FixtureProject([string]$Name, [string[]]$Severities = @('major'), [switch]$RecordFirst, [int]$Rounds = 2) {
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
        foreach ($round in @(@(@{ Run = $firstRun; Hour = '08' }, @{ Run = $stopRun; Hour = '09' }) | Select-Object -First $Rounds)) {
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
        $stop = if ($Rounds -lt 2) { $null } else { Add-ReviewCampaignRoundPause -StoreRoot $store -CampaignId $campaign -RunId $stopRun -TargetDigest $digest -ProjectName $feature -Result $result -ObservedAt $observedAt -RepoRoot $root }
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

    # The fields of a stored typed stop line as 0.40.0-beta44 wrote them, read from a line stored by that release.
    $beta44StoredLineFields = 'answer,argument,authority_kind,authorization_ref,authorized_by,campaign_id,evidence_source,fact_type,finding,host_kind,observed_at,response_hash,run_id,schema_version,source_event,spent_at,stop_kind,turn_identity,verdict_text'

    # The review sign-off, asked of the boundary sync itself: the project's entry script in its own process.
    $syncScript = Join-Path $repoRoot 'extensions/specrew-speckit/scripts/sync-boundary-state.ps1'
    function Invoke-FixtureSignoffSync($Project, [string]$Tag, [switch]$PreflightOnly) {
        $out = Join-Path $Work ('sync-' + $Tag)
        [IO.File]::WriteAllText("$out.in", '')
        $argumentList = @('-NoProfile', '-NonInteractive', '-File', $syncScript, '-ProjectPath', $Project.root, '-BoundaryType', 'review-signoff', '-FeatureRef', $feature, '-IterationNumber', $iteration)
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
    # No review command runs between the human's typed lines and the sign-off sync.
    $pauseReason = 'human-pause-decision-outstanding'
    $threeMajors = @('major', 'major', 'major')
    $askArgs = @('--ask', '"What should happen to the three open major findings?"', '--feature', $feature, '--iteration', $iteration)
    function Send-FixtureDeferralLine($Project, [int]$Index) { Send-FixtureTypedLine $Project ('defer finding {0} to the next release' -f $findingIds[$Index]) }
    function Get-FixtureOpenStop($Project) { Get-ReviewCampaignOpenStop -StoreRoot $Project.store -CampaignId $campaign }
    # The typed lines as the prompt hook stored them, each with the file it is in.
    function Get-FixtureStoredLines($Project) {
        $answerRoot = Join-Path $Project.root '.specrew/review/stop-answer'
        if (-not [IO.Directory]::Exists($answerRoot)) { return @() }
        @(Get-ChildItem -LiteralPath $answerRoot -Recurse -File -Filter '*.json' | Sort-Object FullName | ForEach-Object {
                $record = Get-Content -LiteralPath $_.FullName -Raw | ConvertFrom-Json -Depth 8
                $record | Add-Member -NotePropertyName stored_file -NotePropertyValue $_.FullName -Force
                $record
            })
    }
    function Get-FixtureStampedCount($Project) { @(Get-FixtureStoredLines $Project | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_.spent_at) -and [string]$_.authorization_ref -like 'typed-stop-answer:*' }).Count }
    function Get-FixtureAppliedCount([string]$Text) { [regex]::Matches($Text, 'Your answer to the review stop was recorded: ').Count }
    function Get-FixtureOpenIds($Project) { (@(Get-ReviewCampaignOpenFindings -StoreRoot $Project.store -CampaignId $campaign | ForEach-Object { [string]$_.finding_id } | Sort-Object) -join ',') }
    # One round of two has run and found three major findings; the crew then asks the human what should happen to them.
    function New-FixtureAskProject([string]$Name) {
        $project = New-FixtureProject $Name -Severities $threeMajors -RecordFirst -Rounds 1
        $ask = Invoke-FixtureReviewCli $project $askArgs ($Name + '-ask')
        $project | Add-Member -NotePropertyName ask -NotePropertyValue $ask -Force
        return $project
    }

    Write-Host ''
    Write-Host '  --- 1. a question the crew asked, a typed deferral for each finding, no answer in their own words, then the sign-off (002 T028, FR-078) ---'
    $asked = New-FixtureAskProject 'asked-all-deferred'
    $askedStop = Get-FixtureOpenStop $asked
    Assert-True ($asked.ask.ExitCode -eq 0 -and $null -ne $askedStop -and [string]$askedStop.stop_kind -ceq 'c-judgment' -and [string]$askedStop.stop_reason -ceq 'ask') ("the crew's question is a review stop that waits for the human's judgment: exit {0} ({1})" -f $asked.ask.ExitCode, (Get-FixtureShort $asked.ask.Text 160))
    foreach ($index in 0..2) { Send-FixtureDeferralLine $asked $index }
    $askedStored = @(Get-FixtureStoredLines $asked)
    Assert-True ($askedStored.Count -eq 3 -and (Get-FixtureStampedCount $asked) -eq 0 -and (Get-FixtureOpenCount $asked) -eq 3) ("the three typed lines are stored and none is applied yet: {0} stored, {1} stamped, {2} findings open" -f $askedStored.Count, (Get-FixtureStampedCount $asked), (Get-FixtureOpenCount $asked))
    # The stored line is what 0.40.0-beta44 wrote (its writer is unchanged), so this is also the project that was updated
    # with lines typed and never applied on beta44, the stop still open.
    $storedFields = (@($askedStored[0].PSObject.Properties.Name | Where-Object { $_ -cne 'stored_file' } | Sort-Object) -join ',')
    Assert-True ($storedFields -ceq $beta44StoredLineFields) ("the stored line has the fields 0.40.0-beta44 wrote ({0})" -f $storedFields)
    $navigatorWaiting = Invoke-ContinuousCoReviewWorktreeNavigator -RepoRoot $asked.root
    Assert-True ([string]$navigatorWaiting.reason -ceq 'review-stop-open:c-judgment' -and -not [string]::IsNullOrWhiteSpace([string]$navigatorWaiting.stop_block)) ("while the question waits, the turn end puts the review stop to the agent (reason '{0}')" -f [string]$navigatorWaiting.reason)
    $askedBefore = Get-FixtureTreeState $asked
    $askedPreflight = Invoke-FixtureSignoffSync $asked 'asked-all-deferred-preflight' -PreflightOnly
    Assert-True ((Get-FixtureTreeState $asked) -ceq $askedBefore -and (Get-FixtureOpenCount $asked) -eq 3) 'the preflight-only run wrote nothing and applied nothing'
    $askedNamed = @($findingIds | Where-Object { $askedPreflight.Text -match ('The sign-off sync will first apply your line "defer finding ' + [regex]::Escape($_) + ' to the next release"') }).Count
    Assert-True ($askedNamed -eq 3) ("the preflight-only run names each line the sync will apply ({0} of 3: {1})" -f $askedNamed, (Get-FixtureShort $askedPreflight.Text 240))
    Assert-True ($askedPreflight.ExitCode -ne 0 -and (Get-FixtureGateReason $askedPreflight.Text) -ceq $pauseReason -and $askedPreflight.Text -match 'so the sync''s answer can differ' -and $askedPreflight.Text -notmatch 'will refuse the same way') ("it gives the answer as things stand and says that the sync applies the lines first and can answer differently (exit {0}, reason '{1}')" -f $askedPreflight.ExitCode, (Get-FixtureGateReason $askedPreflight.Text))
    $askedSync = Invoke-FixtureSignoffSync $asked 'asked-all-deferred-sync'
    Assert-True ((Get-FixtureAppliedCount $askedSync.Text) -eq 3) ("the sync says of each of the three lines that it was recorded ({0} of 3: {1})" -f (Get-FixtureAppliedCount $askedSync.Text), (Get-FixtureShort $askedSync.Text 240))
    Assert-True ((Get-FixtureOpenCount $asked) -eq 0 -and (Get-FixtureStampedCount $asked) -eq 3) ("each line is applied: nothing is open in the finding ledger and each stored line is stamped ({0} open, {1} stamped)" -f (Get-FixtureOpenCount $asked), (Get-FixtureStampedCount $asked))
    Assert-True ((Get-FixtureGateReason $askedSync.Text) -cne $pauseReason) ("the sync does not say a decision is outstanding: the human answered the crew's question finding by finding (reason '{0}')" -f (Get-FixtureGateReason $askedSync.Text))
    Assert-True ($askedSync.Text -notmatch 'approved for partial review signoff') 'the human is not asked for the partial sign-off line'
    Assert-True ($askedSync.ExitCode -eq 0 -and $askedSync.Text -match '"pending_verdict_approval_phrase": "approved for review-signoff"') ("the sync passes and offers the review sign-off: exit {0} ({1})" -f $askedSync.ExitCode, (Get-FixtureShort $askedSync.Text 200))
    $askedGate = Get-FixtureGateRecord $asked
    Assert-True ($null -ne $askedGate -and [string]$askedGate.decision -ceq 'allow' -and [string]$askedGate.reason -cne 'human-authorized-partial-override') ("the sign-off gate's record reads allow, and not by a partial sign-off (reason '{0}')" -f $(if ($null -ne $askedGate) { [string]$askedGate.reason } else { '(no record)' }))
    Assert-True ((Get-FixturePacketFile $asked) -match 'deferred or dropped by your typed lines: 3, of them blocking: 0\.') 'the sign-off stop counts the three deferred findings'
    # The crew's question is still an open stop in the review loop, which this change leaves as it is. It is put to the
    # agent only during implementation, and the sync has taken the project to the review sign-off.
    $navigatorAfter = Invoke-ContinuousCoReviewWorktreeNavigator -RepoRoot $asked.root
    Assert-True ($null -ne (Get-FixtureOpenStop $asked) -and [string]$navigatorAfter.reason -notlike 'review-stop-open:*' -and [string]::IsNullOrWhiteSpace([string]$navigatorAfter.stop_block)) ("once the sign-off is offered, the turn end no longer puts the crew's question to the agent or the human (reason '{0}')" -f [string]$navigatorAfter.reason)

    Write-Host ''
    Write-Host '  --- 2. the same, and the human also answered the question in their own words ---'
    $answered = New-FixtureAskProject 'asked-deferred-and-answered'
    foreach ($index in 0..2) { Send-FixtureDeferralLine $answered $index }
    Send-FixtureTypedLine $answered 'yes'
    $answeredSync = Invoke-FixtureSignoffSync $answered 'asked-deferred-and-answered-sync'
    Assert-True ((Get-FixtureAppliedCount $answeredSync.Text) -eq 4 -and $answeredSync.Text -match 'Your answer to the review stop was recorded: yes') ("the sync applies the three deferrals and the answer ({0} of 4)" -f (Get-FixtureAppliedCount $answeredSync.Text))
    Assert-True ((Get-FixtureOpenCount $answered) -eq 0 -and $null -eq (Get-FixtureOpenStop $answered)) 'nothing is open in the finding ledger and the stop is answered'
    Assert-True ($answeredSync.ExitCode -eq 0 -and $answeredSync.Text -match '"pending_verdict_approval_phrase": "approved for review-signoff"' -and $answeredSync.Text -notmatch 'approved for partial review signoff') ("the sync passes and offers the review sign-off: exit {0} ({1})" -f $answeredSync.ExitCode, (Get-FixtureShort $answeredSync.Text 200))

    Write-Host ''
    Write-Host '  --- 3. a stop the engine raised because the reviewer changed its frozen copy holds, with every finding deferred (pinned) ---'
    $frozen = New-FixtureProject 'reviewer-changed-its-copy' -Severities $threeMajors -RecordFirst -Rounds 1
    $frozenDecision = Resolve-ReviewCampaignPauseDecision -Findings @() -RoundsUsed 1 -BudgetTotal 2
    $null = Write-ReviewCampaignPendingPauseFact -StoreRoot $frozen.store -Fact (New-ReviewCampaignPendingPauseFact -CampaignId $campaign -RunId $firstRun -TargetDigest $frozen.digest `
            -Decision $frozenDecision -ObservedAt ([DateTimeOffset]::UtcNow.AddSeconds(-5).ToString('o')) -StopKind 'c-judgment' -StopReason 'containment-violated')
    foreach ($index in 0..2) { Send-FixtureDeferralLine $frozen $index }
    $frozenSync = Invoke-FixtureSignoffSync $frozen 'reviewer-changed-its-copy-sync'
    Assert-True ((Get-FixtureAppliedCount $frozenSync.Text) -eq 3 -and (Get-FixtureOpenCount $frozen) -eq 0) ("the sync applies the three typed lines here as well ({0} of 3, {1} open)" -f (Get-FixtureAppliedCount $frozenSync.Text), (Get-FixtureOpenCount $frozen))
    Assert-True ($frozenSync.ExitCode -ne 0 -and (Get-FixtureGateReason $frozenSync.Text) -ceq $pauseReason) ("and the sign-off is still held: this stop asks about the reviewer's copy, not about the findings (exit {0}, reason '{1}')" -f $frozenSync.ExitCode, (Get-FixtureGateReason $frozenSync.Text))

    Write-Host ''
    Write-Host '  --- 4. the crew''s question with one finding still open holds, and a line typed for another review is not applied ---'
    $partial = New-FixtureAskProject 'asked-one-still-open'
    foreach ($index in 0..2) { Send-FixtureDeferralLine $partial $index }
    # The third line belongs to another review: the same stored record, naming another campaign.
    $otherLine = @(Get-FixtureStoredLines $partial | Where-Object { [string]$_.verdict_text -match [regex]::Escape($findingIds[2]) }) | Select-Object -First 1
    $otherFile = [string]$otherLine.stored_file; $otherLine.PSObject.Properties.Remove('stored_file'); $otherLine.campaign_id = 'cmp-another-review-i001'
    [IO.File]::WriteAllText($otherFile, ($otherLine | ConvertTo-Json -Depth 8), $utf8)
    $partialSync = Invoke-FixtureSignoffSync $partial 'asked-one-still-open-sync'
    Assert-True ((Get-FixtureAppliedCount $partialSync.Text) -eq 2 -and (Get-FixtureOpenIds $partial) -ceq $findingIds[2]) ("the sync applies the two lines of this review and not the line of the other one ({0} applied, open: {1})" -f (Get-FixtureAppliedCount $partialSync.Text), (Get-FixtureOpenIds $partial))
    Assert-True ($partialSync.ExitCode -ne 0 -and (Get-FixtureGateReason $partialSync.Text) -ceq $pauseReason) ("the sign-off is held: the question is not answered for every finding (exit {0}, reason '{1}')" -f $partialSync.ExitCode, (Get-FixtureGateReason $partialSync.Text))
    Assert-True ($partialSync.Text -match ('Not covered \(still open\): ' + [regex]::Escape($findingIds[2])) -and $partialSync.Text -notmatch ('Not covered \(still open\): ' + [regex]::Escape($findingIds[0]))) ("the refusal names the finding that is still open, and not a deferred one ({0})" -f (Get-FixtureShort $partialSync.Text 300))

    Write-Host ''
    Write-Host '  --- 5. a stored line that no typed message stands behind is not applied by the sign-off either ---'
    $forged = New-FixtureAskProject 'asked-one-line-not-typed'
    foreach ($index in 0..1) { Send-FixtureDeferralLine $forged $index }
    # The third line is written into the store by hand, in the stored shape, for a turn the human never typed.
    $forgedLine = @(Get-FixtureStoredLines $forged | Where-Object { [string]$_.verdict_text -match [regex]::Escape($findingIds[1]) }) | Select-Object -First 1
    $forgedDirectory = Split-Path -Parent ([string]$forgedLine.stored_file); $forgedLine.PSObject.Properties.Remove('stored_file')
    $forgedText = 'defer finding {0} to the next release' -f $findingIds[2]
    $forgedLine.verdict_text = $forgedText; $forgedLine.response_hash = Get-SpecrewHumanAuthorityHash -Text $forgedText; $forgedLine.turn_identity = 'turn-nobody-typed'
    if ($forgedLine.PSObject.Properties['finding']) { $forgedLine.finding = $findingIds[2] }
    [IO.File]::WriteAllText((Join-Path $forgedDirectory ('defer-' + ([string]$forgedLine.response_hash).Substring(0, 16) + '-turn-nobody-typed.json')), ($forgedLine | ConvertTo-Json -Depth 8), $utf8)
    $forgedSync = Invoke-FixtureSignoffSync $forged 'asked-one-line-not-typed-sync'
    Assert-True ((Get-FixtureAppliedCount $forgedSync.Text) -eq 2 -and $forgedSync.Text -notmatch ('recorded: defer finding ' + [regex]::Escape($findingIds[2]))) ("the sync applies the two typed lines and not the third ({0} applied)" -f (Get-FixtureAppliedCount $forgedSync.Text))
    Assert-True ($forgedSync.Text -match 'this stop answer was not used, because Specrew could not find the message it came from') 'the human is told that the line was not used, because no typed message of theirs was found for it'
    Assert-True ((Get-FixtureOpenIds $forged) -ceq $findingIds[2] -and (Get-FixtureStampedCount $forged) -eq 2) ("its finding stays open and its record is not stamped (open: {0}; {1} stamped)" -f (Get-FixtureOpenIds $forged), (Get-FixtureStampedCount $forged))
    Assert-True ($forgedSync.ExitCode -ne 0 -and (Get-FixtureGateReason $forgedSync.Text) -ceq $pauseReason) ("and the sign-off is held (exit {0}, reason '{1}')" -f $forgedSync.ExitCode, (Get-FixtureGateReason $forgedSync.Text))

    Write-Host ''
    Write-Host '  --- 6. lines typed at a stop that has since been closed are not applied ---'
    $closed = New-FixtureAskProject 'asked-then-closed'
    $closedStop = Get-FixtureOpenStop $closed
    foreach ($index in 0..2) { Send-FixtureDeferralLine $closed $index }
    $null = Write-ReviewCampaignPauseDecisionFact -StoreRoot $closed.store -Fact (New-ReviewCampaignPauseDecisionFact -CampaignId $campaign -RunId ([string]$closedStop.run_id) -Choice answered `
            -ObservedAt ([DateTimeOffset]::UtcNow.ToString('o')) -TurnIdentity 'turn-closed-the-stop')
    Assert-True ($null -eq (Get-FixtureOpenStop $closed)) 'the stop is closed'
    $closedSync = Invoke-FixtureSignoffSync $closed 'asked-then-closed-sync'
    Assert-True ((Get-FixtureAppliedCount $closedSync.Text) -eq 0 -and (Get-FixtureOpenCount $closed) -eq 3 -and (Get-FixtureStampedCount $closed) -eq 0) ("the sync applies none of them ({0} applied, {1} open, {2} stamped)" -f (Get-FixtureAppliedCount $closedSync.Text), (Get-FixtureOpenCount $closed), (Get-FixtureStampedCount $closed))
    Assert-True ($closedSync.ExitCode -ne 0 -and $closedSync.Text -notmatch '"pending_verdict_approval_phrase": "approved for review-signoff"') ("and the sign-off is not offered with the findings open (exit {0}, reason '{1}')" -f $closedSync.ExitCode, (Get-FixtureGateReason $closedSync.Text))

    Write-Host ''
    Write-Host '  --- 7. a request in the human''s own words, with no finding deferred, answers the crew''s question and does not open the sign-off (pinned) ---'
    # What a real-host walk of this iteration showed: the human's ordinary request is stored as the answer to the crew's
    # question, and the sign-off sync applies it. The question is then answered. The findings are not, and the gate
    # decides in the same sync: a request is never the human's decision on an open major finding.
    $request = New-FixtureAskProject 'asked-a-request-only'
    Send-FixtureTypedLine $request 'Bring me the review sign-off.'
    $requestSync = Invoke-FixtureSignoffSync $request 'asked-a-request-only-sync'
    Assert-True ((Get-FixtureAppliedCount $requestSync.Text) -eq 1 -and (Get-FixtureStampedCount $request) -eq 1 -and $null -eq (Get-FixtureOpenStop $request)) ("the sync applies the sentence as the answer to the crew's question, and the question is closed ({0} applied, {1} stamped)" -f (Get-FixtureAppliedCount $requestSync.Text), (Get-FixtureStampedCount $request))
    Assert-True ((Get-FixtureOpenCount $request) -eq 3) ("the three major findings stay open in the finding ledger ({0} open)" -f (Get-FixtureOpenCount $request))
    Assert-True ($requestSync.ExitCode -ne 0 -and (Get-FixtureGateReason $requestSync.Text) -ceq 'complete-current-actionable-findings' -and $requestSync.Text -notmatch '"pending_verdict_approval_phrase": "approved for review-signoff"') ("the sign-off is refused in the same sync and is not offered (exit {0}, reason '{1}')" -f $requestSync.ExitCode, (Get-FixtureGateReason $requestSync.Text))
    $requestNamed = @($findingIds | Where-Object { $requestSync.Text -match ('Not covered \(still open\): ' + [regex]::Escape($_)) }).Count
    Assert-True ($requestNamed -eq 3 -and [string]::IsNullOrWhiteSpace((Get-FixturePacketFile $request))) ("the refusal names each open finding, and no sign-off stop is written ({0} of 3 named)" -f $requestNamed)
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
if ($script:Failures -gt 0) { Write-Host ("signoff-applies-typed-lines: {0} of {1} assertions FAILED" -f $script:Failures, $script:Checks); exit 1 }
Write-Host ("signoff-applies-typed-lines: all {0} assertions pass" -f $script:Checks)
exit 0
