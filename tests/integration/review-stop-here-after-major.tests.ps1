# Feature 207 iteration 002 T005 (FR-063, E219): THE LINE A REVIEW STOP OFFERS FOR ENDING THE REVIEW WORKS WHEN THE ROUND
# FOUND A MAJOR FINDING.
#
# What the human met on beta44: the round that spent the last of the review budget found one major finding; the stop
# offered `stop the review here`; they typed it, and were told that the summary they were shown did not match what the
# round found ("it reported 0 findings needing your attention, and the round actually found 1"), and to run a fresh
# review. A fresh review costs a round and ends the same way.
#
# The cause: the stop-here landing compared the round's major findings with a count on the stop record. The stop record
# has carried no count since the numbered menu was removed (feature 203 T008 step (iii)): a stop names its open findings
# one by one. A missing count read as 0, and 0 is never the number of a round with a major finding.
#
# This suite takes the line from where the product writes it:
#   - the two rounds' results are published to a real authority store;
#   - the stop is written by the engine's own writer for a round (Add-ReviewCampaignRoundPause);
#   - the human's line goes through the prompt hook's capture, in a child process, with the host's record of the typed
#     message;
#   - the review command relays it, in its own process, with only reviewer stubs on its PATH; nothing in the landing is
#     injected, so the files are checked by the fixture's verification plan and the sign-off gate runs.
#
# The walk case of 002 T013 for this refusal is group 2: start from the refused state, do what the stop says, reach the
# next step (the review is ended and signed off).
#
# Everything runs in a temporary folder of its own with a private home and a private temp.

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
$firstRun = 'run-major-round-1'; $stopRun = 'run-major-round-2'
$findingId = 'finding-0123456789abcdef'

. (Join-Path $repoRoot 'tests/support/private-test-home.ps1')
$homeState = Enter-SpecrewPrivateTestHome -Label 'stop-here-after-major'
$Work = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('specrew-stop-major-' + [guid]::NewGuid().ToString('N').Substring(0, 10))))
$envBefore = @{}
foreach ($name in @('USERPROFILE', 'HOME', 'TEMP', 'TMP', 'TMPDIR', 'PATH')) { $envBefore[$name] = [Environment]::GetEnvironmentVariable($name) }
$sessionBefore = @{}

Write-Host 'review-stop-here-after-major'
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

    function New-FixtureFinding([string]$Severity) {
        [pscustomobject][ordered]@{
            finding_id = $findingId; source_local_id = 'l1'; lineage_id = 'lin-0123456789abcdef'; severity = $Severity; title = 'Empty store'
            description = 'Failure scenario: an empty store throws.'; location = 'src/app.ps1:1'; relevance = 'current'; resolution = 'open'; demoted = $false; demoted_from = ''
        }
    }

    # A project on its feature branch, in the implement window, with a review budget of two rounds and a verification
    # plan whose one command passes. Both rounds are complete and found the same one finding of the given severity; the
    # second spent the budget. The stop is the one the engine writes for that round - or, with -OldShapeMajorCount, a
    # stop record as it was written before the numbered menu was removed, which carries the counts.
    function New-FixtureProject([string]$Name, [string]$Severity = 'major', [int]$OldShapeMajorCount = -1) {
        $root = Join-Path $Work $Name
        New-Item -ItemType Directory -Path (Join-Path $root '.specrew'), (Join-Path $root "specs/$feature/iterations/$iteration"), (Join-Path $root 'src') -Force | Out-Null
        [IO.File]::WriteAllText((Join-Path $root "specs/$feature/spec.md"), '# Fixture design context', $utf8)
        [IO.File]::WriteAllText((Join-Path $root 'src/app.ps1'), "function Get-Answer { 42 }`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root '.gitignore'), ".specrew/review/`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root '.specrew/config.yml'), "specrew_version: `"0.40.0`"`nbootstrap_mode: `"fixture`"`n", $utf8)
        $plan = [pscustomobject][ordered]@{
            schema_version = '1.0'; plan_id = 'verification.stop-here-after-major.fixture.v1'
            commands = @([pscustomobject][ordered]@{
                    command_id = 'fixture-noop'; executable = 'pwsh'; arguments = @('-NoProfile', '-Command', 'exit 0'); timeout_seconds = 60
                    env_refs = @('PATH', 'PATHEXT', 'SYSTEMROOT', 'COMSPEC', 'TEMP', 'TMP', 'TMPDIR', 'HOME', 'USERPROFILE', 'APPDATA', 'LOCALAPPDATA', 'PROGRAMFILES', 'PROGRAMFILES(X86)', 'PROGRAMDATA')
                    provenance = [pscustomobject][ordered]@{ kind = 'project-config'; source = '.specrew/verification-plan.json' }
                    label = 'Fixture check that runs and passes, so the landing reaches the acceptance.'
                })
        }
        [IO.File]::WriteAllText((Join-Path $root '.specrew/verification-plan.json'), ($plan | ConvertTo-Json -Depth 8), $utf8)
        $context = [ordered]@{
            session_state = [ordered]@{ active = $true; boundary_type = 'before-implement'; feature_ref = $feature; iteration_number = $iteration }
            boundary_enforcement = [ordered]@{ verdict_history = @([ordered]@{ from_boundary = 'tasks'; to_boundary = 'before-implement'; verdict_text = 'approved for before-implement'; feature_ref = $feature; recorded_at = '2026-11-01T10:00:00Z'; authorization_id = 'auth-0123456789abcdef' }) }
        }
        [IO.File]::WriteAllText((Join-Path $root '.specrew/start-context.json'), ($context | ConvertTo-Json -Depth 8), $utf8)
        Invoke-FixtureGit $root @('init', '-q', '-b', $feature)
        Invoke-FixtureGit $root @('add', '-A')
        Invoke-FixtureGit $root @('commit', '-qm', 'initial')
        $digest = (@(& git -C $root rev-parse HEAD 2>&1))[0].ToString().Trim()
        $store = Join-Path $root '.specrew/review/authority'
        $resolution = [pscustomobject]@{ budget_total = 2; host_order = @(); host_order_stated = $false; infra_failure_cap = 2; budget_source = 'plan'; ceiling = 10; plan_path = "specs/$feature/plan.md"; plan_hash = ('a' * 64) }
        $null = Add-ReviewCampaignBudgetGrantFact -StoreRoot $store -Fact (New-ReviewBudgetGrantFact -CampaignId $campaign -Resolution $resolution -VerdictEntry 'auth-0123456789abcdef' -ObservedAt '2026-11-08T08:00:00.0000000+00:00')
        $result = $null
        foreach ($round in @(@{ Run = $firstRun; Hour = '08' }, @{ Run = $stopRun; Hour = '09' })) {
            $result = [pscustomobject][ordered]@{
                schema_version = '1.0'; campaign_id = $campaign; run_id = $round.Run; target_digest = $digest; harness_id = 'fixture'
                completion = 'complete'; verdict = 'findings'; runtime_outcome = 'completed'; termination_verified = $true; containment = 'verified'
                currentness = 'current'; validation = 'valid'; can_approve_current = $false; summary = 'one finding'
                findings = @(New-FixtureFinding -Severity $Severity)
                started_at = ('2026-11-09T{0}:00:00Z' -f $round.Hour); ended_at = ('2026-11-09T{0}:01:00Z' -f $round.Hour); duration_ms = 60000; examined_paths = @('src/app.ps1'); review_collected = $true
            }
            Request-ReviewAuthorityClaim -StoreRoot $store -CampaignId $campaign -RunId $round.Run -TargetLineage 'lin-001-fixture' -ObservedAt ('2026-11-09T{0}:00:00Z' -f $round.Hour) | Out-Null
            Publish-ReviewRunResultFact -StoreRoot $store -CampaignId $campaign -RunId $round.Run -Fact $result | Out-Null
            Complete-ReviewAuthorityClaim -StoreRoot $store -CampaignId $campaign -RunId $round.Run -TargetLineage 'lin-001-fixture' -Disposition released -ObservedAt ('2026-11-09T{0}:01:00Z' -f $round.Hour) | Out-Null
        }
        $stop = $null
        $observedAt = [DateTimeOffset]::UtcNow.AddSeconds(-5).ToString('o')
        if ($OldShapeMajorCount -ge 0) {
            $null = Write-ReviewCampaignPendingPauseFact -StoreRoot $store -Fact ([pscustomobject][ordered]@{
                    schema_version = '1.0'; fact_type = 'pending-pause'; campaign_id = $campaign; run_id = $stopRun; target_digest = $digest
                    blocking_count = 0; major_count = $OldShapeMajorCount; minor_count = 0; demoted_count = 0; rounds_used = 2; budget_total = 2; elapsed_minutes = 2.0
                    recommendation = 'Look at the major findings; fix what matters to you, then stop here.'; observed_at = $observedAt
                })
        }
        else {
            $stop = Add-ReviewCampaignRoundPause -StoreRoot $store -CampaignId $campaign -RunId $stopRun -TargetDigest $digest -ProjectName $feature -Result $result -ObservedAt $observedAt -RepoRoot $root
        }
        [pscustomobject]@{ root = $root; store = $store; stop = $stop }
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
    function Get-FixtureAcceptances($Project) { @(Get-ReviewCampaignHumanDispositionFacts -StoreRoot $Project.store -CampaignId $campaign -RunId $stopRun) }

    $relay = @('--live', '--feature', $feature, '--iteration', $iteration, '--pause-choice', 'stop-here')

    Write-Host ''
    Write-Host '  --- 1. the stop the engine writes for the round that spent the budget with a major finding open ---'
    $surfaceProject = New-FixtureProject 'surface'
    $surface = @($surfaceProject.stop.surface) -join "`n"
    Assert-True ([bool]$surfaceProject.stop.recorded -and [string]$surfaceProject.stop.stop_kind -ceq 'a-budget-spent') "the round's stop is recorded as the budget-spent stop (kind '$($surfaceProject.stop.stop_kind)')"
    Assert-True ($surface -match '(?m)^\s*stop the review here\b') 'the stop offers the line: stop the review here'
    Assert-True ($surface -match [regex]::Escape($findingId)) 'the stop names the open finding itself'
    $storedStop = Get-ReviewCampaignOpenStop -StoreRoot $surfaceProject.store -CampaignId $campaign
    Assert-True ($null -ne $storedStop -and [string]$storedStop.run_id -ceq $stopRun) "the open stop is the stop of that round"
    $storedNames = if ($null -ne $storedStop) { @($storedStop.PSObject.Properties.Name) } else { @() }
    Assert-True (@($storedNames | Where-Object { $_ -in @('blocking_count', 'major_count', 'minor_count') }).Count -eq 0) ("the stop record carries no count of findings (its fields: {0})" -f ($storedNames -join ', '))

    Write-Host ''
    Write-Host '  --- 2. the offered line, typed at that stop and relayed by the review command (the walk case of 002 T013) ---'
    $typed = New-FixtureProject 'typed-major'
    Send-FixtureTypedLine $typed 'stop the review here'
    $captureFile = Join-Path $typed.root '.specrew/review/pause-decision/stop-here.json'
    $capturedRun = if (Test-Path -LiteralPath $captureFile) { [string](Get-Content -LiteralPath $captureFile -Raw | ConvertFrom-Json).run_id } else { '' }
    Assert-True ($capturedRun -ceq $stopRun) "the hook captured the typed line, bound to the stop of that round (run '$capturedRun')"
    $landed = Invoke-FixtureReviewCli $typed $relay 'typed-major'
    Assert-True ($landed.Text -notmatch 'does not match what this round found|stop-here-refused-summary-mismatch') ("the line is not refused for a summary that does not match ({0})" -f (Get-FixtureShort $landed.Text))
    Assert-True ($landed.Text -notmatch 'Run a fresh review') 'the human is not told to run a fresh review'
    Assert-True ($landed.ExitCode -eq 0 -and $landed.Text -match 'review sign-off is complete') ("the review command ends the review: exit {0} ({1})" -f $landed.ExitCode, (Get-FixtureShort $landed.Text))
    Assert-True (-not $landed.ReviewerStarted) 'no reviewer was started'
    Assert-True ($null -eq (Get-ReviewCampaignOpenStop -StoreRoot $typed.store -CampaignId $campaign)) 'the stop is closed'
    Assert-True ([bool](Get-ReviewCampaignLoopState -StoreRoot $typed.store -CampaignId $campaign).stopped_here) 'the review is stopped here: no further round launches'
    $acceptances = @(Get-FixtureAcceptances $typed)
    Assert-True ($acceptances.Count -eq 1 -and [string]$acceptances[0].authority_kind -ceq 'human') ("the finding left open is accepted once, by the human ({0} acceptance record(s))" -f $acceptances.Count)
    $spentAt = if (Test-Path -LiteralPath $captureFile) { [string](Get-Content -LiteralPath $captureFile -Raw | ConvertFrom-Json).spent_at } else { '' }
    Assert-True (-not [string]::IsNullOrWhiteSpace($spentAt)) 'the typed line is spent by that landing'
    $again = Invoke-FixtureReviewCli $typed $relay 'typed-major-again'
    Assert-True ($again.Text -notmatch 'does not match what this round found' -and @(Get-FixtureAcceptances $typed).Count -eq 1) 'relayed a second time, nothing more is accepted and the old refusal does not come back'


    # Feature 207 iteration 002 T006 follow-up: the same line after the human first deferred the finding by its own typed
    # line. The stop is still the round's, the ledger holds nothing open, and the line the stop offers still ends the review.
    $deferredFirst = New-FixtureProject 'deferred-then-stop'
    Send-FixtureTypedLine $deferredFirst ("defer finding $findingId to the next release")
    $deferralLanding = Invoke-FixtureReviewCli $deferredFirst @('--live', '--feature', $feature, '--iteration', $iteration) 'deferred-then-stop-deferral'
    Assert-True ($deferralLanding.Text -match 'Your answer to the review stop was recorded: defer finding' -and @(Get-ReviewCampaignOpenFindings -StoreRoot $deferredFirst.store -CampaignId $campaign).Count -eq 0) 'a major finding deferred first by its own typed line is closed in the ledger'
    Send-FixtureTypedLine $deferredFirst 'stop the review here'
    $afterDeferral = Invoke-FixtureReviewCli $deferredFirst $relay 'deferred-then-stop'
    Assert-True ($afterDeferral.ExitCode -eq 0 -and $afterDeferral.Text -match 'review sign-off is complete' -and -not $afterDeferral.ReviewerStarted) ("and the offered line, typed after it, still ends the review: exit {0} ({1})" -f $afterDeferral.ExitCode, (Get-FixtureShort $afterDeferral.Text))

    Write-Host ''
    Write-Host '  --- 3. the consent step of the landing, as the review command reports it in JSON ---'
    $jsonProject = New-FixtureProject 'typed-major-json'
    Send-FixtureTypedLine $jsonProject 'stop the review here'
    $jsonRun = Invoke-FixtureReviewCli $jsonProject ($relay + '--json') 'typed-major-json'
    $landing = $null
    $jsonStart = $jsonRun.Text.IndexOf('{')
    if ($jsonStart -ge 0) { try { $landing = $jsonRun.Text.Substring($jsonStart) | ConvertFrom-Json } catch { $landing = $null } }
    $consent = if ($null -ne $landing) { @($landing.steps | Where-Object { [string]$_.name -ceq 'gating-precondition' }) | Select-Object -First 1 } else { $null }
    Assert-True ($null -ne $consent -and [bool]$consent.ok) ("the consent step passes for the round with one major finding ({0})" -f $(if ($null -ne $consent) { [string]$consent.reason } else { Get-FixtureShort $jsonRun.Text }))
    Assert-True ($null -ne $consent -and [string]$consent.reason -match 'major=1') 'its reason names the one major finding of the result'
    $stepNames = if ($null -ne $landing) { @($landing.steps | ForEach-Object { [string]$_.name }) -join ', ' } else { '' }
    Assert-True ($stepNames -ceq 'gating-precondition, verification, residual-acceptance, gate-sync') "every step of the landing ran, in order ($stepNames)"

    Write-Host ''
    Write-Host '  --- 4. controls: what the consent step still refuses ---'
    $blocking = New-FixtureProject 'typed-blocking' -Severity 'blocking'
    Send-FixtureTypedLine $blocking 'stop the review here'
    $refused = Invoke-FixtureReviewCli $blocking $relay 'typed-blocking'
    Assert-True ($refused.ExitCode -ne 0 -and $refused.Text -match 'must be fixed before sign-off') ("a blocking finding is still refused, in the blocking rule's words (exit {0})" -f $refused.ExitCode)
    # Feature 207 iteration 002 (the reviewer session's ruling, 27 Dec): the refusal sent the human to "option 1 and a new
    # authorization reference", a numbered menu that no longer exists. It names the routes that exist.
    Assert-True ($refused.Text -notmatch 'option 1|authorization reference' -and $refused.Text -match 'run another round' -and $refused.Text -match 'by its own typed line') ("the refusal names no menu option; it names the two routes that exist ({0})" -f (Get-FixtureShort $refused.Text 420))
    Assert-True (@(Get-FixtureAcceptances $blocking).Count -eq 0 -and $null -ne (Get-ReviewCampaignOpenStop -StoreRoot $blocking.store -CampaignId $campaign)) 'nothing is accepted and the stop stays open'

    $oldShape = New-FixtureProject 'old-shape-count' -OldShapeMajorCount 3
    $reached = [Collections.Generic.List[string]]::new()
    $oldLanding = Invoke-ReviewCampaignStopHereLanding -ProjectRoot $oldShape.root -StoreRoot $oldShape.store -CampaignId $campaign -RunId $stopRun -AuthorizedBy 'human' -AuthorizationRef 'fixture' -Rationale 'fixture' `
        -VerifyPort { param($ctx) $reached.Add('verify') | Out-Null; [pscustomobject]@{ ok = $true; reason = 'verified' } }.GetNewClosure() `
        -AcceptPort { param($ctx) $reached.Add('accept') | Out-Null; [pscustomobject]@{ ok = $true; reason = 'residuals-accepted' } }.GetNewClosure() `
        -GateSyncPort { param($ctx) $reached.Add('gate') | Out-Null; [pscustomobject]@{ ok = $true; reason = 'signoff-gate-allow' } }.GetNewClosure()
    Assert-True (-not [bool]$oldLanding.landed -and [string]$oldLanding.reason -match 'stop-here-refused-summary-mismatch:shown=3;actual=1' -and $reached.Count -eq 0) ("a stop record of the old shape, whose count is not the round's, is still refused as a mismatch before anything is checked or accepted ({0})" -f [string]$oldLanding.reason)

    $oldShapeTrue = New-FixtureProject 'old-shape-true-count' -OldShapeMajorCount 1
    $reachedTrue = [Collections.Generic.List[string]]::new()
    $trueLanding = Invoke-ReviewCampaignStopHereLanding -ProjectRoot $oldShapeTrue.root -StoreRoot $oldShapeTrue.store -CampaignId $campaign -RunId $stopRun -AuthorizedBy 'human' -AuthorizationRef 'fixture' -Rationale 'fixture' `
        -VerifyPort { param($ctx) $reachedTrue.Add('verify') | Out-Null; [pscustomobject]@{ ok = $true; reason = 'verified' } }.GetNewClosure() `
        -AcceptPort { param($ctx) $reachedTrue.Add('accept') | Out-Null; [pscustomobject]@{ ok = $true; reason = 'residuals-accepted' } }.GetNewClosure() `
        -GateSyncPort { param($ctx) $reachedTrue.Add('gate') | Out-Null; [pscustomobject]@{ ok = $true; reason = 'signoff-gate-allow' } }.GetNewClosure()
    Assert-True ([bool]$trueLanding.landed -and ($reachedTrue -join ',') -ceq 'verify,accept,gate') ("a stop record of the old shape whose count is the round's lands as before ({0})" -f [string]$trueLanding.reason)

    Write-Host ''
    Write-Host '  --- 5. the review command''s override-block choice on a campaign review (002 T011, FR-069, E218) ---'
    # An agent can run this from a tool call. For a campaign review it recorded, as a human act, that the human accepted
    # every finding of the round, a major one included, and the sign-off gate then allowed. The human saw nothing.
    $override = New-FixtureProject 'override-block'
    $overrideArgs = @('--remediate', 'override-block', '--run-id', $stopRun, '--ack-reason', 'fixture', '--feature', $feature, '--iteration', $iteration)
    $overridden = Invoke-FixtureReviewCli $override $overrideArgs 'override-block'
    $overrideRecords = @(Get-FixtureAcceptances $override).Count
    Assert-True ($overrideRecords -eq 0) ("the command records no acceptance in the human's name ({0} acceptance record(s); {1})" -f $overrideRecords, (Get-FixtureShort $overridden.Text))
    Assert-True ($overridden.Text -notmatch 'disposition recorded') 'and does not say that it recorded one'
    Assert-True ($overridden.ExitCode -ne 0 -and $overridden.Text -match 'records nothing' -and $overridden.Text -match 'review stop') ("it says in plain words that the choice records nothing for a campaign review and that the lines typed at the review stop are the way (exit {0}; {1})" -f $overridden.ExitCode, (Get-FixtureShort $overridden.Text 420))
    Assert-True ($null -ne (Get-ReviewCampaignOpenStop -StoreRoot $override.store -CampaignId $campaign) -and -not $overridden.ReviewerStarted) 'the round''s stop stays open and no reviewer was started'
    # Pinned: the line the human types at that stop is the way, and it still works after the command was tried.
    Send-FixtureTypedLine $override 'stop the review here'
    $afterOverride = Invoke-FixtureReviewCli $override $relay 'override-then-typed'
    $afterRecords = @(Get-FixtureAcceptances $override)
    Assert-True ($afterOverride.ExitCode -eq 0 -and $afterRecords.Count -eq 1 -and [string]$afterRecords[0].authorization_ref -notmatch 'override-block') ("the line the human types at the stop records the acceptance, once, and it is the only record (exit {0}; {1} record(s))" -f $afterOverride.ExitCode, $afterRecords.Count)

    Write-Host ''
    Write-Host '  --- 6. the same line after the crew recorded a fix for the blocking finding, not before a release (207 003) ---'
    # The line stays refused. The ordinary sign-off opens over the recorded fix, so the refusal must not send the human into
    # another round.
    $fixed = New-FixtureProject 'blocking-fixed' -Severity 'blocking'
    [IO.File]::WriteAllText((Join-Path $fixed.root "specs/$feature/iterations/$iteration/plan.md"), "# Plan`n`n**Before a Release**: no`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $fixed.root 'src/app.ps1'), "function Get-Answer { 43 }`n", $utf8)
    Invoke-FixtureGit $fixed.root @('add', '-A'); Invoke-FixtureGit $fixed.root @('commit', '-qm', 'fix')
    $fixCommit = (@(& git -C $fixed.root rev-parse HEAD))[0]
    $recordedFix = Invoke-FixtureReviewCli $fixed @('--record-fix', $findingId, '--commit', $fixCommit, '--feature', $feature, '--iteration', $iteration) 'fixed-record'
    Assert-True ($recordedFix.ExitCode -eq 0) ("the fix is recorded (exit {0}; {1})" -f $recordedFix.ExitCode, (Get-FixtureShort $recordedFix.Text))
    Send-FixtureTypedLine $fixed 'stop the review here'
    $afterFix = Invoke-FixtureReviewCli $fixed $relay 'fixed-typed'
    Assert-True ($afterFix.ExitCode -ne 0 -and $afterFix.Text -match 'stop-here-refused-blocking-findings:blocking=1' -and @(Get-FixtureAcceptances $fixed).Count -eq 0) ("the line is still refused and accepts nothing (exit {0})" -f $afterFix.ExitCode)
    Assert-True ($afterFix.Text -match 'the ordinary review sign-off opens over' -and $afterFix.Text -notmatch 'run another round') ("the refusal names the ordinary sign-off, not another round ({0})" -f (Get-FixtureShort $afterFix.Text 900))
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
if ($script:Failures -gt 0) { Write-Host ("review-stop-here-after-major: {0} of {1} assertions FAILED" -f $script:Failures, $script:Checks); exit 1 }
Write-Host ("review-stop-here-after-major: all {0} assertions pass" -f $script:Checks)
exit 0
