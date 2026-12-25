#requires -Version 7.0
# Feature 207 E86 (downstream desktop, a Codex project's review launch): A PROJECT RUNNING THE DEPLOYED REVIEW ENGINE LOADS
# THE HUMAN AUTHORITY STORE FROM THE INSTALLED MODULE, NEVER FROM THE PROJECT TREE.
#
# The review command runs the project's deployed engine (<project>/scripts/internal/continuous-co-review) when its bundle hash
# equals the installed one. The engine looked for the authority store beside its own folder (scripts/internal/bootstrap), which
# is never deployed, so on every such project a plain launch could not land a typed stop line (STOP_ANSWER_LANDING_FAILED
# stop-answer-reader-unavailable), refused the typed before-implement verdict as "not typed by you", and the stop-here landing
# could not load the sign-off gate. A folder the agent can create there would have been loaded as the store.
#
# The cases deploy the engine with the real deployer into temp projects, run the real review command and the real deployed
# navigator provider in their own processes with a home folder of their own, and check the real home hook files did not change.
# No real reviewer can start: every launch case resolves each reviewer command to a stub with the runtime's own resolver first.
BeforeAll {
    $script:RepoRoot = (Resolve-Path "$PSScriptRoot/../..").Path
    if ($env:E86_REPO_ROOT) { $script:RepoRoot = $env:E86_REPO_ROOT }
    . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/_load.ps1')
    foreach ($dependency in @('HumanAuthorityStore', 'ConversationCaptureAccessor', 'ClassificationEngine', 'ProjectMetadataAccessor', 'HandoverStore')) {
        . (Join-Path $script:RepoRoot ('scripts/internal/bootstrap/' + $dependency + '.ps1'))
    }
    . (Join-Path $script:RepoRoot 'tests/support/cited-typed-turn.ps1')
    if ($env:E86_STUB_HELPER) { . $env:E86_STUB_HELPER } else { . (Join-Path $script:RepoRoot 'tests/support/reviewer-stub.ps1') }
    $script:Utf8 = [Text.UTF8Encoding]::new($false)
    $script:SessionSignals = @(Get-SpecrewAgentSessionSignalNames)
    $script:CampaignId = Get-ReviewCampaignIdForIteration -FeatureId '001-fixture' -IterationNumber '001'
    $script:Phrase = 'approved for before-implement'
    $script:FindingA = 'finding-0123456789abcdef'
    $script:Work = Join-Path ([IO.Path]::GetTempPath()) ('f207-e86-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Path $script:Work -Force | Out-Null

    # The real home's hook files, hashed before and after: a case that changes one fails the suite.
    function script:Get-HomeHookHashes {
        $h = [Environment]::GetFolderPath('UserProfile')
        $files = [Collections.Generic.List[string]]::new()
        foreach ($dir in '.specrew/hooks', '.specrew/hook-bindings', '.copilot/hooks') {
            $full = Join-Path $h $dir
            if (Test-Path -LiteralPath $full) { Get-ChildItem -LiteralPath $full -Recurse -File | ForEach-Object { $files.Add($_.FullName) } }
        }
        foreach ($f in '.specrew/specrew-hook-launch.ps1', '.codex/hooks.json', '.cursor/hooks.json') {
            $full = Join-Path $h $f
            if (Test-Path -LiteralPath $full -PathType Leaf) { $files.Add($full) }
        }
        return (@($files | Sort-Object | ForEach-Object { '{0} {1}' -f (Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash, $_ }) -join "`n")
    }
    $script:HomeBefore = script:Get-HomeHookHashes

    $script:CaptureRunner = Join-Path $script:Work 'capture-runner.ps1'
    [IO.File]::WriteAllText($script:CaptureRunner, @'
param([string]$RepoRoot, [string]$Root, [string]$Text, [string]$HostKind, [string]$MessageId, [string]$TranscriptPath)
$ErrorActionPreference = 'Stop'
foreach ($dependency in @('HumanAuthorityStore', 'ConversationCaptureAccessor', 'ClassificationEngine', 'ProjectMetadataAccessor', 'HandoverStore')) {
    . (Join-Path $RepoRoot ('scripts/internal/bootstrap/' + $dependency + '.ps1'))
}
Invoke-SpecrewTypedAuthorityCapture -ProjectRoot $Root -Response $Text -HostKind $HostKind -SourceEvent 'UserPromptSubmit' `
    -MessageId $MessageId -SessionId 's1' -TurnOrigin 'typed-user' -TranscriptPath $TranscriptPath | Out-Null
'@, $script:Utf8)

    $script:DeployRunner = Join-Path $script:Work 'deploy-runner.ps1'
    [IO.File]::WriteAllText($script:DeployRunner, @'
param([string]$EngineRoot, [string]$Project)
$ErrorActionPreference = 'Stop'
& (Join-Path $EngineRoot 'extensions/specrew-speckit/scripts/deploy-squad-runtime.ps1') -ProjectPath $Project | Out-Null
'@, $script:Utf8)

    function script:Invoke-E86Git([string]$Root, [string[]]$Arguments) {
        $null = & git -C $Root -c user.name=t -c user.email=t@example.invalid @Arguments 2>&1
        if ($LASTEXITCODE -ne 0) { throw ('fixture-git-failed:' + ($Arguments -join ' ')) }
    }

    # A private environment for a child process: HOME and USERPROFILE point into this suite's temp folder and every
    # agent-session signal is cleared, so neither the deployer nor the review command can reach the real home or think it
    # runs inside a host. With -StubDirectory, PATH is the shared reviewer-stub PATH: the stub first, and no directory that
    # holds a reviewer of its own. -ModulePath sets SPECREW_MODULE_PATH (the hook launcher's installed-module pointer).
    function script:Use-E86PrivateEnvironment([scriptblock]$Body, [string]$StubDirectory, [string]$ModulePath) {
        $saved = @{}
        $names = @($script:SessionSignals) + @('HOME', 'USERPROFILE', 'PATH', 'SPECREW_MODULE_PATH', 'SPECREW_USER_HOME_OVERRIDE')
        foreach ($name in $names) { $saved[$name] = [Environment]::GetEnvironmentVariable($name) }
        foreach ($name in $script:SessionSignals) { [Environment]::SetEnvironmentVariable($name, $null) }
        [Environment]::SetEnvironmentVariable('SPECREW_MODULE_PATH', $(if ($ModulePath) { $ModulePath } else { $null }))
        $fixtureHome = Join-Path $script:Work ('home-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        New-Item -ItemType Directory -Path $fixtureHome -Force | Out-Null
        [Environment]::SetEnvironmentVariable('HOME', $fixtureHome)
        [Environment]::SetEnvironmentVariable('USERPROFILE', $fixtureHome)
        [Environment]::SetEnvironmentVariable('SPECREW_USER_HOME_OVERRIDE', $fixtureHome)
        if ($StubDirectory) { [Environment]::SetEnvironmentVariable('PATH', (Get-SpecrewTestReviewerSafePath -StubDirectory $StubDirectory -BasePath $saved['PATH'])) }
        try { & $Body $fixtureHome }
        finally { foreach ($name in $names) { [Environment]::SetEnvironmentVariable($name, $saved[$name]) } }
    }

    # A project on its feature branch (over a main with one commit) in the implement window, with the engine deployed by the
    # real deployer of -EngineRoot. -HookVerdict records the before-implement verdict as the prompt hook captures it, from a
    # typed turn, so the launch runs the sender check. -OpenStop adds a spent budget and an open stop (a) over one finding, as
    # the engine writes them. -Plant writes a store and an accessor into <project>/scripts/internal/bootstrap that record they
    # were loaded, as an agent could create them.
    function script:New-E86Project([string]$Name, [string]$EngineRoot = $script:RepoRoot, [switch]$HookVerdict, [switch]$OpenStop, [switch]$MinorRoundStop, [switch]$Plant, [string]$At = $script:Work) {
        $root = Join-Path $At $Name
        New-Item -ItemType Directory -Path (Join-Path $root '.specrew'), (Join-Path $root '.squad'), (Join-Path $root '.specify'), (Join-Path $root 'specs/001-fixture/iterations/001'), (Join-Path $root 'src') -Force | Out-Null
        [IO.File]::WriteAllText((Join-Path $root 'specs/001-fixture/spec.md'), '# Fixture design context', $script:Utf8)
        [IO.File]::WriteAllText((Join-Path $root '.gitignore'), ".specrew/review/`n.specrew/authority/`n.specrew/runtime/`n", $script:Utf8)
        script:Use-E86PrivateEnvironment -Body { param($h) $null = & pwsh -NoProfile -NonInteractive -File $script:DeployRunner -EngineRoot $EngineRoot -Project $root 2>&1; if ($LASTEXITCODE -ne 0) { throw 'fixture-deploy-failed' } }
        $plan = [ordered]@{ schema_version = '1.0'; plan_id = 'e86-fixture'; commands = @([ordered]@{ command_id = 'fixture-pass'; executable = 'pwsh'; arguments = @('-NoProfile', '-Command', 'exit 0'); timeout_seconds = 60; provenance = [ordered]@{ kind = 'project-config'; source = '.specrew/verification-plan.json' }; label = 'E86 fixture: always passes' }) }
        [IO.File]::WriteAllText((Join-Path $root '.specrew/verification-plan.json'), ($plan | ConvertTo-Json -Depth 6), $script:Utf8)
        Set-Content -LiteralPath (Join-Path $root '.specrew/config.yml') -Value "specrew_version: `"0.40.0`"`nbootstrap_mode: `"fixture`"" -Encoding UTF8
        [IO.File]::WriteAllText((Join-Path $root '.specify/feature.json'), '{"feature_directory":"specs/001-fixture"}', $script:Utf8)
        $entry = [ordered]@{ from_boundary = 'tasks'; to_boundary = 'before-implement'; verdict_text = $script:Phrase; feature_ref = '001-fixture'; recorded_at = '2026-11-01T10:00:00Z'; authorization_id = 'auth-0123456789abcdef' }
        if ($HookVerdict) {
            $record = Add-SpecrewTestTypedTranscriptRecord -Text $script:Phrase -TranscriptPath (Join-Path $script:Work ($Name + '-session.jsonl'))
            $entry.turn_identity = Register-SpecrewTestTypedTurn -ProjectRoot $root -Text $script:Phrase -MessageId $record.MessageId -TranscriptPath $record.TranscriptPath
            $entry.evidence_source = 'hook-captured-user-prompt'
            $entry.authorizing_human = 'unattributed'
        }
        $context = [ordered]@{
            session_state = [ordered]@{ active = $true; boundary_type = 'before-implement'; feature_ref = '001-fixture'; iteration_number = '001' }
            boundary_enforcement = [ordered]@{ last_authorized_boundary = 'before-implement'; verdict_history = @($entry) }
        }
        [IO.File]::WriteAllText((Join-Path $root '.specrew/start-context.json'), ($context | ConvertTo-Json -Depth 8), $script:Utf8)
        script:Invoke-E86Git $root @('init', '-q', '-b', 'main')
        script:Invoke-E86Git $root @('add', '-A')
        script:Invoke-E86Git $root @('commit', '-qm', 'initial')
        script:Invoke-E86Git $root @('checkout', '-q', '-b', '001-fixture')
        [IO.File]::WriteAllText((Join-Path $root 'src/app.ps1'), "function Get-Answer { 42 }`n", $script:Utf8)
        script:Invoke-E86Git $root @('add', '-A')
        script:Invoke-E86Git $root @('commit', '-qm', 'implementation')
        $store = Join-Path $root '.specrew/review/authority'
        $budget = if ($OpenStop) { 2 } else { 4 }
        $resolution = [pscustomobject]@{ budget_total = $budget; host_order = @(); host_order_stated = $false; infra_failure_cap = 2; budget_source = 'plan'; ceiling = 10; plan_path = 'specs/001-fixture/plan.md'; plan_hash = ('a' * 64) }
        $null = Add-ReviewCampaignBudgetGrantFact -StoreRoot $store -Fact (New-ReviewBudgetGrantFact -CampaignId $script:CampaignId -Resolution $resolution -VerdictEntry 'auth-0123456789abcdef' -ObservedAt '2026-11-08T08:00:00.0000000+00:00')
        if ($OpenStop) {
            $finding = [pscustomobject][ordered]@{ finding_id = $script:FindingA; source_local_id = 'l-0123'; lineage_id = 'lin-0123456789abcdef'; severity = 'major'; title = 'Empty store'; description = 'Failure scenario: it breaks.'; location = 'src/app.ps1:1'; relevance = 'current'; resolution = 'open'; demoted = $false; demoted_from = '' }
            $partial = [pscustomobject][ordered]@{
                schema_version = '1.0'; campaign_id = $script:CampaignId; run_id = 'run-e86-partial'; target_digest = ('a' * 40); harness_id = 'fixture'
                completion = 'partial'; verdict = 'incomplete'; runtime_outcome = 'timed-out'; termination_verified = $true; containment = 'verified'
                currentness = 'current'; validation = 'valid'; can_approve_current = $false; summary = 'half'; findings = @($finding)
                started_at = '2026-11-09T08:00:00Z'; ended_at = '2026-11-09T08:01:00Z'; duration_ms = 60000; examined_paths = @('src/app.ps1'); review_collected = $false
            }
            Request-ReviewAuthorityClaim -StoreRoot $store -CampaignId $script:CampaignId -RunId 'run-e86-partial' -TargetLineage 'lin-001-fixture' -ObservedAt '2026-11-09T08:00:00Z' | Out-Null
            Publish-ReviewRunResultFact -StoreRoot $store -CampaignId $script:CampaignId -RunId 'run-e86-partial' -Fact $partial | Out-Null
            Complete-ReviewAuthorityClaim -StoreRoot $store -CampaignId $script:CampaignId -RunId 'run-e86-partial' -TargetLineage 'lin-001-fixture' -Disposition released -ObservedAt '2026-11-09T08:01:00Z' | Out-Null
            $decision = Resolve-ReviewCampaignPauseDecision -Findings @() -RoundsUsed 2 -BudgetTotal 2
            $stopA = New-ReviewCampaignPendingPauseFact -CampaignId $script:CampaignId -RunId 'run-e86-stop-a' -TargetDigest ('a' * 40) -Decision $decision `
                -ObservedAt ([DateTimeOffset]::UtcNow.AddSeconds(-10).ToString('o')) -StopKind 'a-budget-spent' -StopReason 'budget-spent'
            $null = Write-ReviewCampaignPendingPauseFact -StoreRoot $store -Fact $stopA
        }
        if ($MinorRoundStop) {
            # A complete round whose only finding is minor, and the stop (a) the engine wrote for it: the stop-here landing's
            # checks pass, so it runs to the sign-off gate.
            $minor = [pscustomobject][ordered]@{ finding_id = 'finding-fedcba9876543210'; source_local_id = 'm1'; lineage_id = 'lin-001-fixture'; severity = 'minor'; title = 'A follow-up'; description = 'Saved as a follow-up.'; location = 'src/app.ps1:1'; relevance = 'current'; resolution = 'open' }
            Request-ReviewAuthorityClaim -StoreRoot $store -CampaignId $script:CampaignId -RunId 'run-e86-minor' -TargetLineage 'lin-001-fixture' -ObservedAt '2026-11-09T08:00:00Z' | Out-Null
            Publish-ReviewRunResultFact -StoreRoot $store -CampaignId $script:CampaignId -RunId 'run-e86-minor' -Fact ([pscustomobject][ordered]@{
                    schema_version = '1.0'; campaign_id = $script:CampaignId; run_id = 'run-e86-minor'; target_digest = ('b' * 40); harness_id = 'fixture'
                    completion = 'complete'; verdict = 'findings'; runtime_outcome = 'completed'; termination_verified = $true; containment = 'verified'
                    currentness = 'current'; validation = 'valid'; can_approve_current = $false; summary = 'minor only'; findings = @($minor)
                    started_at = '2026-11-09T08:00:00Z'; ended_at = '2026-11-09T08:01:00Z'; duration_ms = 60000
                }) | Out-Null
            Complete-ReviewAuthorityClaim -StoreRoot $store -CampaignId $script:CampaignId -RunId 'run-e86-minor' -TargetLineage 'lin-001-fixture' -Disposition released -ObservedAt '2026-11-09T08:01:00Z' | Out-Null
            $decision = Resolve-ReviewCampaignPauseDecision -Findings @($minor) -RoundsUsed 4 -BudgetTotal 4
            $stopM = New-ReviewCampaignPendingPauseFact -CampaignId $script:CampaignId -RunId 'run-e86-minor' -TargetDigest ('b' * 40) -Decision $decision `
                -ObservedAt ([DateTimeOffset]::UtcNow.AddSeconds(-10).ToString('o')) -StopKind 'a-budget-spent' -StopReason 'budget-spent'
            $null = Write-ReviewCampaignPendingPauseFact -StoreRoot $store -Fact $stopM
        }
        $marker = Join-Path $script:Work ($Name + '-planted-loaded.txt')
        if ($Plant) { script:Add-E86PlantedBootstrap -ProjectRoot $root -Marker $marker }
        return [pscustomobject]@{ root = $root; store = $store; marker = $marker }
    }

    # A store and an accessor an agent could write into <project>/scripts/internal/bootstrap: loaded, each records it.
    function script:Add-E86PlantedBootstrap([string]$ProjectRoot, [string]$Marker) {
        $dir = Join-Path $ProjectRoot 'scripts/internal/bootstrap'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        foreach ($name in 'HumanAuthorityStore', 'ConversationCaptureAccessor') {
            [IO.File]::WriteAllText((Join-Path $dir ($name + '.ps1')), ("Add-Content -LiteralPath '{0}' -Value '{1}'`n" -f ($Marker -replace "'", "''"), $name), $script:Utf8)
        }
    }

    # A typed line as the host and the prompt hook leave it: Claude's transcript record, and the hook's capture of it.
    function script:Invoke-E86Typed([pscustomobject]$Project, [string]$Text) {
        $record = Add-SpecrewTestTypedTranscriptRecord -Text $Text -MessageId ('msg-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        $null = & pwsh -NoProfile -NonInteractive -File $script:CaptureRunner -RepoRoot $script:RepoRoot -Root $Project.root -Text $Text -HostKind 'claude' -MessageId $record.MessageId -TranscriptPath $record.TranscriptPath 2>&1
        return $record
    }

    # The real review command of -EngineRoot in its own process with stdin closed and a private home. A stub for every
    # reviewer command comes first on its PATH and records that it was started; before the command runs, each reviewer
    # command is resolved with the runtime's own resolver and the case fails without launching unless all resolve to the stub.
    function script:Invoke-E86Review([pscustomobject]$Project, [string[]]$Arguments = @('--live', '--host', 'codex'), [string]$EngineRoot = $script:RepoRoot) {
        $stubDir = Join-Path $script:Work ('stub-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        $marker = Join-Path $stubDir 'reviewer-started.txt'
        $commands = @('claude', 'codex', 'copilot', 'cursor-agent', 'agy')
        $null = New-SpecrewTestReviewerStub -Directory $stubDir -Marker $marker -CommandName $commands
        $result = script:Use-E86PrivateEnvironment -StubDirectory $stubDir -Body {
            param($h)
            Assert-SpecrewTestReviewerStubResolves -StubDirectory $stubDir -Path $env:PATH -CommandName $commands -RepoRoot $script:RepoRoot
            $out = Join-Path $script:Work ('cli-' + [guid]::NewGuid().ToString('N'))
            [IO.File]::WriteAllText("$out.in", '')
            $argumentList = @('-NoProfile', '-NonInteractive', '-File', (Join-Path $EngineRoot 'scripts/specrew-review.ps1'), '-ProjectPath', $Project.root) + $Arguments
            $process = Start-Process -FilePath 'pwsh' -ArgumentList $argumentList -RedirectStandardInput "$out.in" -RedirectStandardOutput "$out.out" -RedirectStandardError "$out.err" -NoNewWindow -PassThru -Wait
            $stdout = [string](Get-Content -LiteralPath "$out.out" -Raw -ErrorAction SilentlyContinue)
            $stderr = [string](Get-Content -LiteralPath "$out.err" -Raw -ErrorAction SilentlyContinue)
            $flat = { param([string]$t) ((($t -replace "`e\[[0-9;]*m", '') -replace '\s*\|\s+', ' ') -replace '\s+', ' ') }
            ([pscustomobject]@{ ExitCode = $process.ExitCode; Out = (& $flat $stdout); Err = (& $flat $stderr); Text = (& $flat ($stdout + ' ' + $stderr)); ReviewerStarted = (Test-Path -LiteralPath $marker) })
        }
        return $result
    }

    # The real deployed navigator provider on a Stop, as the dispatcher runs it: cwd at the project, the double-dash
    # arguments, SPECREW_MODULE_PATH at the installed module.
    function script:Invoke-E86NavigatorStop([pscustomobject]$Project, [string]$TranscriptPath) {
        $stubDir = Join-Path $script:Work ('stub-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        $marker = Join-Path $stubDir 'reviewer-started.txt'
        $commands = @('claude', 'codex', 'copilot', 'cursor-agent', 'agy')
        $null = New-SpecrewTestReviewerStub -Directory $stubDir -Marker $marker -CommandName $commands
        $result = script:Use-E86PrivateEnvironment -StubDirectory $stubDir -ModulePath $script:RepoRoot -Body {
            param($h)
            Assert-SpecrewTestReviewerStubResolves -StubDirectory $stubDir -Path $env:PATH -CommandName $commands -RepoRoot $script:RepoRoot
            # The extension's provider and its pin helper, where `specrew init` installs them (the squad-runtime deployer above
            # deploys the engine, not the extension).
            $extensionScripts = Join-Path $Project.root '.specify/extensions/specrew-speckit/scripts'
            New-Item -ItemType Directory -Path $extensionScripts -Force | Out-Null
            foreach ($name in 'specrew-co-review-navigator-provider.ps1', 'live-engine-resolution.ps1') {
                Copy-Item -LiteralPath (Join-Path $script:RepoRoot ('extensions/specrew-speckit/scripts/' + $name)) -Destination (Join-Path $extensionScripts $name) -Force
            }
            $provider = Join-Path $Project.root '.specify/extensions/specrew-speckit/scripts/specrew-co-review-navigator-provider.ps1'
            $psi = [Diagnostics.ProcessStartInfo]::new('pwsh')
            foreach ($a in @('-NoProfile', '-NonInteractive', '-File', $provider, '--source-event', 'Stop', '--host-kind', 'claude', '--transcript-path', $TranscriptPath, '--session-id', 's1')) { $psi.ArgumentList.Add($a) }
            $psi.WorkingDirectory = $Project.root
            $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.UseShellExecute = $false
            $p = [Diagnostics.Process]::Start($psi)
            $o = $p.StandardOutput.ReadToEndAsync(); $e = $p.StandardError.ReadToEndAsync()
            if (-not $p.WaitForExit(180000)) { try { $p.Kill($true) } catch { $null = $_ } }
            $flat = { param([string]$t) (($t -replace "`e\[[0-9;]*m", '') -replace '\s+', ' ') }
            ([pscustomobject]@{ ExitCode = $p.ExitCode; Argv = (@($psi.ArgumentList) -join ' | '); Out = (& $flat $o.Result); Err = (& $flat $e.Result); ReviewerStarted = (Test-Path -LiteralPath $marker) })
        }
        return $result
    }

    # Runs -Script in a child pwsh with a private home and returns its output lines. Used for the engine's own functions
    # loaded from a deployed project's tree, the way the review command and the hook provider load them.
    function script:Invoke-E86Child([string]$Script, [hashtable]$Arguments = @{}) {
        $file = Join-Path $script:Work ('child-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.ps1')
        [IO.File]::WriteAllText($file, $Script, $script:Utf8)
        $lines = script:Use-E86PrivateEnvironment -Body {
            param($h)
            $argv = @('-NoProfile', '-NonInteractive', '-File', $file)
            foreach ($k in $Arguments.Keys) { $argv += @(('-' + $k), [string]$Arguments[$k]) }
            @(& pwsh @argv 2>&1 | ForEach-Object { [string]$_ })
        }
        return @($lines)
    }

    # The store loader of the engine deployed into -ProjectRoot, dot-sourced from -EngineFolder (the deployed engine folder,
    # possibly spelled another way), with no store root set: the fallback. Prints RESULT:<loaded|refusal message>.
    $script:FallbackChild = @'
param([string]$EngineFolder, [string]$ProjectRoot)
$ErrorActionPreference = 'Stop'
. (Join-Path $EngineFolder '_load.ps1')
$p = @{ RequiredFunctions = @('Get-SpecrewStopAnswerAuthorizations') }
if ((Get-Command -Name 'Import-ReviewCampaignHumanAuthorityStore').Parameters.ContainsKey('ProjectRoot')) { $p.ProjectRoot = $ProjectRoot }
try { $ok = Import-ReviewCampaignHumanAuthorityStore @p; 'RESULT:' + $(if ($ok) { 'loaded' } else { 'not-loaded' }) }
catch { 'RESULT:' + $_.Exception.Message }
'@

    # The launch reached the reviewer. On a generic unprivileged Linux lane the contained review runtime cannot create its
    # cgroup v2 root, so the run stops at the runtime preflight, after the review-budget and store checks this suite is
    # about (the repository's rule: review-cross-platform-fault-matrix.Tests.ps1, SPECREW_REQUIRE_POSIX_RUNTIME_PROOF). There
    # the launch must have been requested and stopped at exactly that check; everywhere else the reviewer stub must start.
    # On every path, first: no store failure of any kind was reported. The launch authority (the budget verdict's sender
    # check, which needs the store) runs before the run is requested, so 'run requested' is reached only once the store
    # loaded and confirmed the typed verdict; each case checks the planted marker itself.
    function script:Assert-E86ReachedReviewer([pscustomobject]$Run, [string]$Because) {
        $Run.Text | Should -Not -Match 'authority-store-unavailable|stop-answer-reader-unavailable|STOP_ANSWER_LANDING_FAILED|review-budget-verdict-not-confirmed|could not confirm that you typed' -Because ($Because + '. Output: ' + $Run.Text)
        if ($IsLinux -and $env:SPECREW_REQUIRE_POSIX_RUNTIME_PROOF -ne '1') {
            $Run.Text | Should -Match 'run requested' -Because ($Because + ' (Linux, no runtime proof lane). Output: ' + $Run.Text)
            $Run.Text | Should -Match 'Failure: preflight-failed:runtime\b' -Because ($Because + ' - on this lane the run may stop only at the runtime preflight. Output: ' + $Run.Text)
            return
        }
        $Run.ReviewerStarted | Should -BeTrue -Because ($Because + '. Output: ' + $Run.Text)
    }

    # A directory link: a junction on Windows (no privilege needed), a symbolic link elsewhere.
    function script:New-E86DirectoryLink([string]$Path, [string]$Target) {
        if ($IsWindows) { $null = New-Item -ItemType Junction -Path $Path -Target $Target }
        else { $null = New-Item -ItemType SymbolicLink -Path $Path -Target $Target }
    }
}

AfterAll {
    foreach ($link in @(Get-ChildItem -LiteralPath $script:Work -Directory -Force -ErrorAction SilentlyContinue | Where-Object { $_.LinkType })) { [IO.Directory]::Delete($link.FullName) }
    Remove-Item -LiteralPath $script:Work -Recurse -Force -ErrorAction SilentlyContinue
    (script:Get-HomeHookHashes) | Should -BeExactly $script:HomeBefore -Because 'no case may change the real home hook files'
}

Describe 'E86: the review command on a project running the deployed engine' {
    It 'D0: the project runs the deployed engine, and the store it needs is not deployed beside it' {
        $project = script:New-E86Project -Name 'd0-layout'
        . (Join-Path $script:RepoRoot 'scripts/internal/review-engine-resolution.ps1')
        $selection = Resolve-SpecrewReviewEngineRoot -ProjectRoot $project.root -InstalledRuntimeRoot (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review')
        [string]$selection.source | Should -BeExactly 'project-deployed'
        Test-Path -LiteralPath (Join-Path $project.root 'scripts/internal/bootstrap/HumanAuthorityStore.ps1') | Should -BeFalse
    }

    It 'D1: a typed before-implement verdict is accepted and the plain launch reaches the reviewer (deployed-engine smoke)' {
        $project = script:New-E86Project -Name 'd1-smoke' -HookVerdict
        $run = script:Invoke-E86Review -Project $project
        $run.Text | Should -Not -Match 'STOP_ANSWER_LANDING_FAILED'
        $run.Text | Should -Not -Match 'review-budget-verdict-not-confirmed|could not confirm that you typed'
        Test-Path -LiteralPath $project.marker | Should -BeFalse -Because 'no store but the installed one is loaded'
        script:Assert-E86ReachedReviewer -Run $run -Because 'the launch passed the review-budget check and invoked the reviewer'
    }

    It 'D1b: the review command never loads a store or accessor planted in the project tree, and still reaches the reviewer' {
        $project = script:New-E86Project -Name 'd1b-planted' -HookVerdict -Plant
        $run = script:Invoke-E86Review -Project $project
        Test-Path -LiteralPath $project.marker | Should -BeFalse -Because ('nothing in the project tree is loaded as the store. Loaded: ' + [string](Get-Content -LiteralPath $project.marker -Raw -ErrorAction SilentlyContinue))
        script:Assert-E86ReachedReviewer -Run $run -Because 'the installed store checked the typed verdict'
    }

    It 'D2: a typed stop line lands through the plain launch' {
        $project = script:New-E86Project -Name 'd2-stop-line' -OpenStop
        $line = 'defer finding finding-0123456789abcdef to B5F-099'
        $null = script:Invoke-E86Typed -Project $project -Text $line
        $run = script:Invoke-E86Review -Project $project
        $run.Err | Should -Not -Match 'STOP_ANSWER_LANDING_FAILED'
        $run.Out | Should -Match ([regex]::Escape('Your answer to the review stop was recorded: ' + $line))
        $dispositions = @((Get-ReviewCampaignFindingDispositions -StoreRoot $project.store -CampaignId $script:CampaignId).Values)
        $dispositions.Count | Should -Be 1
        [string]$dispositions[0].answer | Should -BeExactly 'defer'
    }

    It 'D3: a store that cannot be loaded is refused under its own name, with the load error, never as "not typed by you"' {
        # A copy of the installed module whose store throws when it is loaded; the project's engine is deployed from it, so the
        # deployed engine's hash still equals the copy's and the copy is the installed module the command runs from.
        $engine = Join-Path $script:Work 'engine-broken-store'
        New-Item -ItemType Directory -Path (Join-Path $engine 'extensions') -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $script:RepoRoot 'scripts') -Destination $engine -Recurse
        Copy-Item -LiteralPath (Join-Path $script:RepoRoot 'extensions/specrew-speckit') -Destination (Join-Path $engine 'extensions') -Recurse
        foreach ($rel in @('specs/197-continuous-co-review/contracts', 'templates', 'Specrew.psd1')) {
            $src = Join-Path $script:RepoRoot $rel
            if (Test-Path -LiteralPath $src) {
                $dst = Join-Path $engine $rel
                New-Item -ItemType Directory -Path (Split-Path -Parent $dst) -Force | Out-Null
                Copy-Item -LiteralPath $src -Destination $dst -Recurse
            }
        }
        [IO.File]::WriteAllText((Join-Path $engine 'scripts/internal/bootstrap/HumanAuthorityStore.ps1'), "throw 'fixture: this copy of the store cannot be loaded'`n", $script:Utf8)
        $project = script:New-E86Project -Name 'd3-broken-store' -EngineRoot $engine -HookVerdict
        $run = script:Invoke-E86Review -Project $project -EngineRoot $engine
        $run.ReviewerStarted | Should -BeFalse
        $run.Text | Should -Not -Match 'either the message was not typed by you'
        $run.Text | Should -Match 'authority-store-unavailable'
        $run.Text | Should -Match ([regex]::Escape('fixture: this copy of the store cannot be loaded'))
    }

    It 'D4: stop the review here lands through the sign-off gate on a deployed project, and the gate loads' {
        # Passes before E86's fix as well: the review command's own start loads the installed gate wiring (see D4b).
        $project = script:New-E86Project -Name 'd4-stop-here' -MinorRoundStop
        $null = script:Invoke-E86Typed -Project $project -Text 'stop the review here'
        $run = script:Invoke-E86Review -Project $project -Arguments @('--live', '--feature', '001-fixture', '--iteration', '001', '--pause-choice', 'stop-here')
        $run.Text | Should -Not -Match 'gate infrastructure failed to load'
        $run.Text | Should -Not -Match 'human authority store not found'
        $run.Text | Should -Not -Match 'stop-here-result-unavailable|stop-here-refused' -Because ('the landing''s checks before the gate pass. Output: ' + $run.Text)
        $run.Text | Should -Match 'review sign-off is complete|review-signoff refused' -Because ('the landing ran the sign-off gate it loaded, which decided. Output: ' + $run.Text)
        $run.ReviewerStarted | Should -BeFalse
    }
}

Describe 'E86: the sign-off gate wiring of a deployed engine, loaded on its own' {
    It 'D4b: with the store root set it loads the installed store and decides; with none it refuses by name; a planted store is never loaded' {
        # The review command loads the installed sync-boundary-state.ps1 at start (scripts/specrew-review.ps1), which loads the
        # installed gate wiring, so the landing in D4 calls the installed gate. The deployed engine's own copy is what any
        # process that loads only the deployed engine reaches, through the landing's gate port (signoff-gate-wiring.ps1).
        $project = script:New-E86Project -Name 'd4b-gate-wiring' -MinorRoundStop -Plant
        $child = @'
param([string]$EngineFolder, [string]$ProjectRoot, [string]$ModulePath, [string]$SetRoot)
$ErrorActionPreference = 'Stop'
. (Join-Path $EngineFolder 'signoff-gate-wiring.ps1')
$rootFile = Join-Path $EngineFolder 'human-authority-store-root.ps1'
if ($SetRoot -eq 'yes' -and (Test-Path -LiteralPath $rootFile)) { . $rootFile; Set-ContinuousCoReviewHumanAuthorityStoreRoot -BootstrapDirectory (Join-Path $ModulePath 'scripts/internal/bootstrap') }
try { Invoke-ContinuousCoReviewSignoffGateIfEnabled -ProjectRoot $ProjectRoot -BoundaryType 'review-signoff'; 'GATE:allow' }
catch { 'GATE:' + $_.Exception.Message }
'@
        $engineFolder = Join-Path $project.root 'scripts/internal/continuous-co-review'
        $withRoot = (@(script:Invoke-E86Child -Script $child -Arguments @{ EngineFolder = $engineFolder; ProjectRoot = $project.root; ModulePath = $script:RepoRoot; SetRoot = 'yes' }) | Where-Object { $_ -like 'GATE:*' }) -join ' '
        $withRoot | Should -Not -Match 'gate infrastructure failed to load' -Because ('the gate loaded the installed store. Output: ' + $withRoot)
        $withRoot | Should -Match 'GATE:allow|review-signoff refused' -Because ('the gate decided. Output: ' + $withRoot)
        $noRoot = (@(script:Invoke-E86Child -Script $child -Arguments @{ EngineFolder = $engineFolder; ProjectRoot = $project.root; ModulePath = $script:RepoRoot; SetRoot = 'no' }) | Where-Object { $_ -like 'GATE:*' }) -join ' '
        $noRoot | Should -Match 'authority-store-unavailable' -Because ('with no root set, a deployed engine refuses by name. Output: ' + $noRoot)
        Test-Path -LiteralPath $project.marker | Should -BeFalse -Because ('the store planted in the project tree is never loaded. Loaded: ' + [string](Get-Content -LiteralPath $project.marker -Raw -ErrorAction SilentlyContinue))
    }
}

Describe 'E86: the hook-side navigator on a project running the deployed engine' {
    It 'D5: on a Stop with a review stop open, the stop names the line the human already typed, not "could not check"' {
        $project = script:New-E86Project -Name 'd5-navigator' -OpenStop
        $line = 'defer finding finding-0123456789abcdef to B5F-099'
        $record = script:Invoke-E86Typed -Project $project -Text $line
        $run = script:Invoke-E86NavigatorStop -Project $project -TranscriptPath $record.TranscriptPath
        $run.Out | Should -Not -Match 'could not check whether you already typed a line for this stop'
        $run.Out | Should -Match 'B5F-099' -Because ('the stop names the stored line. Argv: ' + $run.Argv + ' Output: ' + $run.Out + ' Err: ' + $run.Err)
        $run.ReviewerStarted | Should -BeFalse
    }

    It 'D5b: the escalation latch of a deployed engine reads the typed human turn through the installed accessor, never a planted one' {
        $project = script:New-E86Project -Name 'd5b-latch' -Plant
        $record = Add-SpecrewTestTypedTranscriptRecord -Text 'yes, proceed' -MessageId ('msg-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        $child = @'
param([string]$EngineFolder, [string]$ProjectRoot, [string]$ModulePath, [string]$TranscriptPath, [string]$SetRoot)
$ErrorActionPreference = 'Stop'
. (Join-Path $EngineFolder 'escalation-latch.ps1')
$rootFile = Join-Path $EngineFolder 'human-authority-store-root.ps1'
if ($SetRoot -eq 'yes' -and (Test-Path -LiteralPath $rootFile)) { . $rootFile; Set-ContinuousCoReviewHumanAuthorityStoreRoot -BootstrapDirectory (Join-Path $ModulePath 'scripts/internal/bootstrap') }
$p = @{ TranscriptPath = $TranscriptPath }
if ((Get-Command -Name 'Get-ContinuousCoReviewTranscriptTurns').Parameters.ContainsKey('ProjectRoot')) { $p.ProjectRoot = $ProjectRoot }
$turns = @(Get-ContinuousCoReviewTranscriptTurns @p)
'TURNS:' + (@($turns | Where-Object { [string]$_.role -eq 'user' } | ForEach-Object { [string]$_.text }) -join '|')
'@
        $engineFolder = Join-Path $project.root 'scripts/internal/continuous-co-review'
        $withRoot = script:Invoke-E86Child -Script $child -Arguments @{ EngineFolder = $engineFolder; ProjectRoot = $project.root; ModulePath = $script:RepoRoot; TranscriptPath = $record.TranscriptPath; SetRoot = 'yes' }
        (@($withRoot | Where-Object { $_ -like 'TURNS:*' }) -join '') | Should -Match 'yes, proceed' -Because ('the installed accessor read the turn. Output: ' + ($withRoot -join ' '))
        $noRoot = script:Invoke-E86Child -Script $child -Arguments @{ EngineFolder = $engineFolder; ProjectRoot = $project.root; ModulePath = $script:RepoRoot; TranscriptPath = $record.TranscriptPath; SetRoot = 'no' }
        (@($noRoot | Where-Object { $_ -like 'TURNS:*' }) -join '') | Should -BeExactly 'TURNS:' -Because 'with no root set, a deployed engine reads no turns (the latch keeps blocking)'
        Test-Path -LiteralPath $project.marker | Should -BeFalse -Because ('the accessor planted in the project tree is never loaded. Loaded: ' + [string](Get-Content -LiteralPath $project.marker -Raw -ErrorAction SilentlyContinue))
    }
}

Describe 'E86: with no store root set, a deployed engine refuses rather than load from the project tree, by final path' {
    It 'D5c: a planted source-repository layout and a pin pointing into the project are passed over: the hook stop and the launch load the installed store, the planted ones never' {
        # The two store-root candidates the project tree can satisfy: a Specrew.psd1 plus a store at the project root (the
        # source-repository layout the provider probes) and a live-engine pin record pointing at a folder inside the
        # project that holds a working pin (a checkout at the recorded commit, every file a pin needs, the engine real, the
        # store and accessor planted). Every planted store and accessor records it when loaded.
        $project = script:New-E86Project -Name 'd5c-planted' -HookVerdict -OpenStop -Plant
        [IO.File]::WriteAllText((Join-Path $project.root 'Specrew.psd1'), "@{ ModuleVersion = '9.9.9'; RootModule = 'Specrew.psm1' }`n", $script:Utf8)
        $pin = Join-Path $project.root 'engine-pin'
        $commit = 'c' * 40
        New-Item -ItemType Directory -Path (Join-Path $pin 'scripts'), (Join-Path $pin 'extensions/specrew-speckit'), (Join-Path $pin '.specify/extensions/specrew-speckit/scripts'), (Join-Path $pin '.pin-git') -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $script:RepoRoot 'scripts/internal') -Destination (Join-Path $pin 'scripts') -Recurse -Force
        Copy-Item -LiteralPath (Join-Path $script:RepoRoot 'extensions/specrew-speckit/scripts') -Destination (Join-Path $pin 'extensions/specrew-speckit') -Recurse -Force
        Copy-Item -LiteralPath (Join-Path $script:RepoRoot '.specify/extensions/specrew-speckit/scripts/specrew-hook-dispatcher.ps1') -Destination (Join-Path $pin '.specify/extensions/specrew-speckit/scripts') -Force
        script:Add-E86PlantedBootstrap -ProjectRoot $pin -Marker $project.marker
        [IO.File]::WriteAllText((Join-Path $pin '.git'), 'gitdir: .pin-git', $script:Utf8)
        [IO.File]::WriteAllText((Join-Path $pin '.pin-git/HEAD'), $commit, $script:Utf8)
        New-Item -ItemType Directory -Path (Join-Path $project.root '.specrew/runtime') -Force | Out-Null
        $pinRecord = Join-Path $project.root '.specrew/runtime/live-engine.json'
        [IO.File]::WriteAllText($pinRecord, ([ordered]@{ schema_version = '1'; path = $pin; commit = $commit } | ConvertTo-Json), $script:Utf8)
        . (Join-Path $script:RepoRoot 'extensions/specrew-speckit/scripts/live-engine-resolution.ps1')
        $pinState = Get-SpecrewLiveEnginePin -ProjectRoot $project.root
        $pinState.Valid | Should -BeTrue -Because ('the planted pin is a working pin, so the provider loads the navigator from it: ' + [string]$pinState.Reason + ' ' + [string]$pinState.Detail)

        $line = 'defer finding finding-0123456789abcdef to B5F-099'
        $record = script:Invoke-E86Typed -Project $project -Text $line
        $run = script:Invoke-E86NavigatorStop -Project $project -TranscriptPath $record.TranscriptPath
        $run.Out | Should -Not -Match 'could not check whether you already typed a line for this stop'
        $run.Out | Should -Match 'B5F-099' -Because ('the stop names the stored line, read through the installed store. Output: ' + $run.Out + ' Err: ' + $run.Err)
        (Test-Path -LiteralPath $project.marker) | Should -BeFalse -Because ('no planted store or accessor is loaded by the hook stop. Loaded: ' + [string](Get-Content -LiteralPath $project.marker -Raw -ErrorAction SilentlyContinue))

        # The plain launch: with the pin record, the review command refuses before any store is read (only the pin's own
        # review command may launch for a pinned project); without it, the launch reaches the reviewer. Neither loads a
        # planted store.
        $pinned = script:Invoke-E86Review -Project $project
        $pinned.ReviewerStarted | Should -BeFalse -Because ('a pinned project is launched only by the pin''s own review command. Output: ' + $pinned.Text)
        Remove-Item -LiteralPath $pinRecord -Force
        $plain = script:Invoke-E86Review -Project $project
        $plain.Text | Should -Not -Match 'STOP_ANSWER_LANDING_FAILED|authority-store-unavailable|either the message was not typed by you'
        script:Assert-E86ReachedReviewer -Run $plain -Because 'the launch reaches the reviewer'
        (Test-Path -LiteralPath $project.marker) | Should -BeFalse -Because ('no planted store or accessor is loaded by the launch. Loaded: ' + [string](Get-Content -LiteralPath $project.marker -Raw -ErrorAction SilentlyContinue))
    }

    It 'D6: the project opened through a directory link, the engine loaded from the real path: refused, the planted store never loaded' {
        $real = Join-Path $script:Work 'd6-real'
        New-Item -ItemType Directory -Path $real -Force | Out-Null
        $project = script:New-E86Project -Name 'proj' -At $real -Plant
        $link = Join-Path $script:Work 'd6-link'
        script:New-E86DirectoryLink -Path $link -Target $project.root
        $out = script:Invoke-E86Child -Script $script:FallbackChild -Arguments @{ EngineFolder = (Join-Path $project.root 'scripts/internal/continuous-co-review'); ProjectRoot = $link }
        (@($out | Where-Object { $_ -like 'RESULT:*' }) -join '') | Should -Match 'authority-store-unavailable' -Because ('Output: ' + ($out -join ' '))
        Test-Path -LiteralPath $project.marker | Should -BeFalse -Because 'the store planted in the project tree is never loaded'
    }

    It 'D6b: the engine loaded through an 8.3 short path, the project root in long form: refused, the planted store never loaded' {
        if (-not $IsWindows) { Set-ItResult -Skipped -Because '8.3 short names exist only on Windows volumes'; return }
        $project = script:New-E86Project -Name 'd6b-project-with-a-long-name' -Plant
        $engineLong = Join-Path $project.root 'scripts/internal/continuous-co-review'
        $engineShort = (& cmd.exe /d /c ('for %I in ("{0}") do @echo %~sI' -f $engineLong) | Select-Object -Last 1).Trim()
        if ($engineShort -notmatch '~\d') { Set-ItResult -Skipped -Because ('8.3 short names are not generated on this volume (short form of the engine folder: {0})' -f $engineShort); return }
        $out = script:Invoke-E86Child -Script $script:FallbackChild -Arguments @{ EngineFolder = $engineShort; ProjectRoot = $project.root }
        (@($out | Where-Object { $_ -like 'RESULT:*' }) -join '') | Should -Match 'authority-store-unavailable' -Because ('Output: ' + ($out -join ' '))
        Test-Path -LiteralPath $project.marker | Should -BeFalse -Because 'the store planted in the project tree is never loaded'
    }

    It 'D6c: a subst drive is covered by the junction case' {
        Set-ItResult -Skipped -Because 'GetFinalPathNameByHandle maps a subst drive to its backing path, so a subst drive is covered by the same code path as the junction case (D6); creating one would add a session-wide drive letter that other processes see, outside this suite''s temp folders'
    }

    It 'D6d: the engine outside the project (the installed module or a pin checkout) still loads its own sibling store' {
        $project = script:New-E86Project -Name 'd6d-outside'
        $out = script:Invoke-E86Child -Script $script:FallbackChild -Arguments @{ EngineFolder = (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review'); ProjectRoot = $project.root }
        (@($out | Where-Object { $_ -like 'RESULT:*' }) -join '') | Should -BeExactly 'RESULT:loaded' -Because ('Output: ' + ($out -join ' '))
    }
}
