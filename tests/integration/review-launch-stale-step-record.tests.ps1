# Feature 207 iteration 002 T002 (FR-060, E220): A REVIEW OF AN APPROVED ITERATION STARTS WHEN THE STEP RECORD NAMES
# ANOTHER ITERATION, AND A REFUSED SYNC CHANGES NO FILE.
#
# The state, as two downstream projects carried it over from beta43: the step record (the session and the crossing in
# .specrew/start-context.json) still names the closed iteration at its closeout, the human's typed approvals for the next
# iteration are on record through before-implement, no sync of the next iteration was ever recorded, and the next
# iteration is implemented and committed with no review.
#
# What the human met on beta44, each one a group here:
#   1. the review refused, saying no before-implement approval is recorded, and told them to type one. The approval
#      exists and typing it again records nothing. The message must name the cause (the step record names another
#      iteration) and the one step that makes the review start, and that step must work (the walk case of 002 T013 for
#      this refusal: start from the refused state, do what the message says, reach the next step);
#   2. the review command must bring the step record up to date by itself before its budget check, so the human meets
#      no refusal at all, and a review started without naming the iteration must go at the iteration the work is in;
#   3. the before-implement approval's review budget was written on the closed iteration's campaign;
#   4. a refused sync left the next iteration's plan.md changed.
#
# Everything runs in a temporary folder of its own with a private home and a private temp; the review command runs in
# its own process and can find only reviewer stubs (tests/support/reviewer-stub.ps1). Fixture shape from
# tests/integration/plan-sync-target-iteration.tests.ps1 (c) and (d), with the (c) sync left out.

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
$feature = '001-fixture'; $closed = '004'; $next = '005'
$closedCampaign = "cmp-$feature-i$closed"; $nextCampaign = "cmp-$feature-i$next"

. (Join-Path $repoRoot 'tests/support/private-test-home.ps1')
$homeState = Enter-SpecrewPrivateTestHome -Label 'stale-step-record'
$Work = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('specrew-stale-step-' + [guid]::NewGuid().ToString('N').Substring(0, 10))))
$envBefore = @{}
foreach ($name in @('USERPROFILE', 'HOME', 'TEMP', 'TMP', 'TMPDIR', 'SPECREW_MODULE_PATH', 'PATH')) { $envBefore[$name] = [Environment]::GetEnvironmentVariable($name) }

Write-Host 'review-launch-stale-step-record'
try {
    $privateHome = Join-Path $Work 'home'; $privateTemp = Join-Path $Work 'tmp'
    New-Item -ItemType Directory -Path $privateHome, $privateTemp -Force | Out-Null
    $env:USERPROFILE = $privateHome; $env:HOME = $privateHome; $env:TEMP = $privateTemp; $env:TMP = $privateTemp; $env:TMPDIR = $privateTemp
    $env:SPECREW_MODULE_PATH = $repoRoot

    $governance = Join-Path $repoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1'
    $scaffolder = Join-Path $repoRoot 'extensions/specrew-speckit/scripts/scaffold-iteration-plan.ps1'
    $syncWrapper = Join-Path $repoRoot '.specify/extensions/specrew-speckit/scripts/sync-boundary-state.ps1'
    $reviewCli = Join-Path $repoRoot 'scripts/specrew-review.ps1'
    . $governance
    . (Join-Path $repoRoot 'tests/support/cited-typed-turn.ps1')
    . (Join-Path $repoRoot 'tests/support/reviewer-stub.ps1')
    . (Join-Path $repoRoot 'scripts/internal/continuous-co-review/_load.ps1')
    foreach ($dependency in @('ConversationCaptureAccessor', 'HumanAuthorityStore')) { . (Join-Path $repoRoot ('scripts/internal/bootstrap/' + $dependency + '.ps1')) }
    $ErrorActionPreference = 'Stop'

    function Invoke-FixtureGit([string]$Root, [string[]]$A) { $o = & git -C $Root @A 2>&1; if ($LASTEXITCODE -ne 0) { throw ('git failed: ' + ($A -join ' ') + ' :: ' + ($o -join ' ')) } }
    function Get-FixtureHead([string]$Root) { (@(& git -C $Root rev-parse HEAD 2>&1))[0].ToString().Trim() }
    function Save-FixtureCommit([string]$Root, [string]$Message) { Invoke-FixtureGit $Root @('add', '-A'); $null = & git -C $Root commit -q -m $Message 2>&1; Get-FixtureHead $Root }
    function Read-FixtureContext([string]$Root) { Get-Content -LiteralPath (Join-Path $Root '.specrew/start-context.json') -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 32 }

    function New-FixtureDownstreamShape([string]$Name) {
        $root = Join-Path $Work $Name
        foreach ($d in @('.specrew/runtime', '.specify', '.squad', '.github/agents', "specs/$feature/iterations/$closed/quality", 'src')) { New-Item -ItemType Directory -Path (Join-Path $root $d) -Force | Out-Null }
        [IO.File]::WriteAllText((Join-Path $root 'README.md'), "# Fixture`n", $utf8)
        Invoke-FixtureGit $root @('init', '-q', '-b', 'main'); Invoke-FixtureGit $root @('config', 'user.email', 'fixture@specrew.local'); Invoke-FixtureGit $root @('config', 'user.name', 'Fixture'); Invoke-FixtureGit $root @('config', 'core.autocrlf', 'false')
        $null = Save-FixtureCommit $root 'trunk'
        Invoke-FixtureGit $root @('checkout', '-q', '-b', $feature)
        [IO.File]::WriteAllText((Join-Path $root '.specrew/config.yml'), "project_name: fixture`nspecrew_version: `"0.40.0`"`nbootstrap_date: `"2026-09-01`"`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root '.specrew/repository-governance.yml'), "release_model: local-only`nrelease_model_provenance: recorded`npublish_target: null`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root '.specify/feature.json'), "{`n  `"feature_directory`": `"specs/$feature`"`n}`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root '.squad/team.md'), "# Team`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root '.squad/config.json'), "{}`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root '.squad/decisions.md'), "# Decisions`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root '.github/agents/squad.agent.md'), "# Squad Agent`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root '.gitignore'), ".specrew/runtime/`n.specrew/review/`n.specrew/authority/`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root "specs/$feature/spec.md"), "# Feature Specification: Fixture`n`n## Requirements`n`n- **FR-001**: Do the thing.`n- **FR-002**: Do the next thing.`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root 'src/app.ps1'), "function Get-Answer { 42 }`n", $utf8)
        $iter = Join-Path $root "specs/$feature/iterations/$closed"
        [IO.File]::WriteAllText((Join-Path $iter 'plan.md'), "# Iteration Plan: $closed`n`n**Status**: retro`n`n## Tasks`n`n| Task | Requirement | Title | Story | Effort |`n| ---- | ----------- | ----- | ----- | ------ |`n| T-001 | FR-001 | Do the thing | S-1 | 2 |`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $iter 'tasks.md'), "# Tasks`n`n- [x] T-001 Do the thing`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $iter 'tasks-progress.yml'), "feature: $feature`niteration: `"$closed`"`ntasks:`n  T-001:`n    title: Do the thing`n    status: done`n    started_at: `"2026-09-10T10:00:00Z`"`n    completed_at: `"2026-09-10T11:00:00Z`"`n    blocked_reason: `"`"`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $iter 'state.md'), "# Iteration State: $closed`n`n**Schema**: v2`n**Current Phase**: retro`n**Iteration Status**: retro`n**Last Completed Task**: T-001`n**Tasks Remaining**: 0`n**In Progress**: none`n**Baseline Ref**: abc1234`n**Updated**: 2026-09-10T12:00:00Z`n`n## Execution Summary`n`nDone.`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $iter 'review.md'), "# Review: Iteration $closed`n`n**Overall Verdict**: accepted`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $iter 'retro.md'), "# Retro: Iteration $closed`n`nWhat went well.`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $iter 'dashboard.md'), "# Dashboard`n`nCaptured At: arrival`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $iter 'quality/hardening-gate.md'), "# Hardening Gate: $closed`n", $utf8)
        $head = Save-FixtureCommit $root "closed iteration $closed"
        $ctx = [ordered]@{
            schema = 'v2'; feature_path = (Join-Path $root "specs/$feature")
            session_state = [ordered]@{ active = $true; boundary_type = 'iteration-closeout'; feature_ref = $feature; iteration_number = $closed; auth_commit_hash = $head; recorded_at = '2026-12-22T08:00:00Z' }
            boundary_enforcement = [ordered]@{ enabled = $true; last_authorized_boundary = 'retro'; pending_next_boundary = 'iteration-closeout'; verdict_history = @(); bypass_history = @() }
        }
        [IO.File]::WriteAllText((Join-Path $root '.specrew/start-context.json'), ($ctx | ConvertTo-Json -Depth 8), $utf8)
        [IO.File]::AppendAllText((Join-Path $root '.squad/decisions.md'), "`n## 2026-12-22T08:00:00Z - Boundary sync: iteration-closeout`n`n- **Boundary Type**: iteration-closeout`n- **Feature Ref**: $feature`n- **Iteration Number**: $closed`n- **Task ID**: (none)`n- **Auth Commit Hash**: $head`n- **Recorded At**: 2026-12-22T08:00:00Z`n", $utf8)
        $plan = [pscustomobject][ordered]@{ schema_version = '1.0'; plan_id = 'verification.probe.fixture.v1'; commands = @([pscustomobject][ordered]@{
                    command_id = 'probe-noop'; executable = 'pwsh'; arguments = @('-NoProfile', '-Command', 'exit 0'); timeout_seconds = 60
                    env_refs = @('PATH', 'PATHEXT', 'SYSTEMROOT', 'COMSPEC', 'TEMP', 'TMP', 'TMPDIR', 'HOME', 'USERPROFILE', 'APPDATA', 'LOCALAPPDATA', 'PROGRAMFILES', 'PROGRAMFILES(X86)', 'PROGRAMDATA')
                    provenance = [pscustomobject][ordered]@{ kind = 'project-config'; source = '.specrew/verification-plan.json' }; label = 'Fixture fixture check.' }) }
        [IO.File]::WriteAllText((Join-Path $root '.specrew/verification-plan.json'), ($plan | ConvertTo-Json -Depth 8), $utf8)
        $null = Save-FixtureCommit $root 'cursor at iteration-closeout'
        # The next iteration's plan, through the scaffolder.
        $so = (& pwsh -NoProfile -ExecutionPolicy Bypass -File $scaffolder -SpecPath (Join-Path $root "specs/$feature/spec.md") -IterationNumber $next 2>&1 | ForEach-Object { [string]$_ }) -join ' '
        if ($LASTEXITCODE -ne 0) { throw "scaffold failed: $so" }
        $oldHead = Save-FixtureCommit $root "scaffold $next"
        $ctxPath = Join-Path $root '.specrew/start-context.json'
        # closeout approval, then beta43's shape: the crossing kept at working boundary iteration-closeout, at the closed commit.
        $cite = New-SpecrewCitedVerdictTurn -Text 'approved for iteration-closeout' -ProjectRoot $root
        $null = Add-SpecrewBoundaryAuthorization -ProjectRoot $root -CurrentBoundary 'retro' -AuthorizedBoundary 'iteration-closeout' -AuthorizingHuman 'Fixture Human' -VerdictText 'approved for iteration-closeout' -EvidenceSource 'hook-captured-from-transcript' @cite 2>$null
        $c = Read-FixtureContext $root; $pc = $c['boundary_enforcement']['pending_crossing']
        if ($null -eq $pc) { throw 'the closeout verdict opened no crossing' }
        $staleArgs = @{ FromBoundary = [string]$pc['from_boundary']; ToBoundary = [string]$pc['to_boundary']; WorkingBoundary = 'iteration-closeout'; BoundaryCommitHash = $oldHead; ArtifactStateId = (Get-SpecrewGitArtifactStateId -ProjectRoot $root -BoundaryCommitHash $oldHead); RecordedAt = [string]$pc['recorded_at']; Owner = [string]$pc['owner'] }
        $staleArgs += Get-SpecrewCrossingIdentityFeatureArgs -Map $pc
        $c['boundary_enforcement']['pending_crossing'] = New-SpecrewBoundaryCrossingIdentity @staleArgs
        [IO.File]::WriteAllText($ctxPath, ($c | ConvertTo-Json -Depth 32), $utf8)
        $null = Save-FixtureCommit $root 'closeout authorized (stale crossing, as beta43 left it)'
        foreach ($step in @(@('iteration-closeout', 'plan'), @('plan', 'tasks'))) {
            $cite = New-SpecrewCitedVerdictTurn -Text ('approved for ' + $step[1]) -ProjectRoot $root
            $null = Add-SpecrewBoundaryAuthorization -ProjectRoot $root -CurrentBoundary $step[0] -AuthorizedBoundary $step[1] -AuthorizingHuman 'Fixture Human' -VerdictText ('approved for ' + $step[1]) -EvidenceSource 'hook-captured-from-transcript' @cite 2>$null
            $null = Save-FixtureCommit $root ($step[1] + ' authorized')
        }
        New-Item -ItemType Directory -Force -Path (Join-Path $root "specs/$feature/iterations/$next/quality") | Out-Null
        [IO.File]::WriteAllText((Join-Path $root "specs/$feature/iterations/$next/quality/hardening-gate.md"), "# Hardening Gate: $next`n", $utf8)
        $null = Save-FixtureCommit $root "hardening gate $next"
        $cite = New-SpecrewCitedVerdictTurn -Text 'approved for before-implement' -ProjectRoot $root
        $bi = $null; $biError = ''
        try { $bi = Add-SpecrewBoundaryAuthorization -ProjectRoot $root -CurrentBoundary 'tasks' -AuthorizedBoundary 'before-implement' -AuthorizingHuman 'Fixture Human' -VerdictText 'approved for before-implement' -EvidenceSource 'hook-captured-from-transcript' @cite 2>$null } catch { $biError = $_.Exception.Message }
        $c = Read-FixtureContext $root
        $recorded = ([string]$c['boundary_enforcement']['last_authorized_boundary'] -eq 'before-implement')
        if (-not [string]::IsNullOrWhiteSpace($biError)) { Write-Host "  fixture: the before-implement approval writer said: $biError" }
        if (-not $recorded) { throw 'fixture: before-implement approval not recorded' }
        # The downstream shape (the same forcing as the product's own test (d)): the crossing before-implement -> review-signoff
        # still at working boundary iteration-closeout and the closed commit; the session untouched since the closeout.
        $basis = if ($null -ne $c['boundary_enforcement']['pending_crossing']) { $c['boundary_enforcement']['pending_crossing'] } else { $pc }
        $sd = @{ FromBoundary = 'before-implement'; ToBoundary = 'review-signoff'; WorkingBoundary = 'iteration-closeout'; BoundaryCommitHash = $oldHead; ArtifactStateId = (Get-SpecrewGitArtifactStateId -ProjectRoot $root -BoundaryCommitHash $oldHead); RecordedAt = [string]$basis['recorded_at']; Owner = [string]$basis['owner'] }
        $sd += Get-SpecrewCrossingIdentityFeatureArgs -Map $basis
        $c['boundary_enforcement']['pending_crossing'] = New-SpecrewBoundaryCrossingIdentity @sd
        $c['session_state']['boundary_type'] = 'iteration-closeout'; $c['session_state']['iteration_number'] = $closed; $c['session_state']['auth_commit_hash'] = $oldHead
        [IO.File]::WriteAllText($ctxPath, ($c | ConvertTo-Json -Depth 32), $utf8)
        $preImpl = Save-FixtureCommit $root 'before-implement authorized (the downstream stale shape)'
        # Iteration 005 implemented and committed, with no review.md.
        [IO.File]::WriteAllText((Join-Path $root 'src/feature.ps1'), "function Get-Next { 1 }`n", $utf8)
        $null = Save-FixtureCommit $root "implement $next, part 1"
        [IO.File]::WriteAllText((Join-Path $root 'src/feature.ps1'), "function Get-Next { 2 }`nfunction Get-Other { 3 }`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root "specs/$feature/iterations/$next/state.md"), "# State: $next`n`n**Current Phase**: before-implement`n**Iteration Status**: in-progress`n**Last Completed Task**: T001`n**Tasks Remaining**: none`n**In Progress**: none`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root "specs/$feature/iterations/$next/tasks.md"), "# Tasks`n`n- [x] T001 Do the next thing`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root "specs/$feature/iterations/$next/tasks-progress.yml"), "feature: $feature`niteration: `"$next`"`ntasks:`n  T001:`n    title: Do the next thing`n    status: done`n    started_at: `"2026-12-22T10:00:00Z`"`n    completed_at: `"2026-12-22T11:00:00Z`"`n    blocked_reason: `"`"`n", $utf8)
        $implHead = Save-FixtureCommit $root "implement $next, part 2"
        [pscustomobject]@{ root = $root; oldHead = $oldHead; preImpl = $preImpl; implHead = $implHead; trunk = (@(& git -C $root rev-parse main))[0] }
    }
    function Copy-FixtureProject($P, [string]$Name) {
        $dest = Join-Path $Work $Name
        Copy-Item -LiteralPath $P.root -Destination $dest -Recurse -Force
        # The verdict turns' ledger rows live under the project; the transcripts they point at are under the private temp.
        [pscustomobject]@{ root = $dest; oldHead = $P.oldHead; preImpl = $P.preImpl; implHead = $P.implHead; trunk = $P.trunk }
    }

    function Get-FixtureFileHash([string]$Path) { if (Test-Path -LiteralPath $Path -PathType Leaf) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash } else { '(absent)' } }
    function Get-FixtureStatus([string]$Root) { (@(& git -C $Root status --short 2>&1) | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ }) -join ' ; ' }
    function Get-FixtureGrants([string]$Root) {
        # campaign id -> the approvals its budget grants cite
        $found = @{}
        $base = Join-Path $Root '.specrew/review/authority/campaigns'
        if (-not (Test-Path -LiteralPath $base -PathType Container)) { return $found }
        foreach ($file in @(Get-ChildItem -LiteralPath $base -Recurse -File -Filter '*.json' | Where-Object { $_.FullName -match 'budget-grants' })) {
            $grant = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json -DateKind String
            $id = [string]$grant.campaign_id
            if (-not $found.ContainsKey($id)) { $found[$id] = @() }
            $found[$id] = @($found[$id]) + [string]$grant.verdict_entry
        }
        return $found
    }
    function Invoke-FixtureSync([string]$Root, [string]$Boundary, [string[]]$Extra = @()) {
        $full = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $syncWrapper, '-ProjectPath', $Root, '-BoundaryType', $Boundary, '-FeatureRef', $feature) + $Extra
        $out = (& pwsh @full 2>&1 | ForEach-Object { [string]$_ }) -join "`n"
        [pscustomobject]@{ ExitCode = $LASTEXITCODE; Text = ($out -replace '\x1b\[[0-9;]*m', '') }
    }
    function Get-FixturePathWithoutLintTool {
        # The PATH with every directory that holds npx taken out, so a sync run with it cannot find its lint step and
        # warns that it goes on without it. Where git or pwsh sat in such a directory they are linked into a folder
        # of their own.
        $separator = [string][IO.Path]::PathSeparator
        $kept = [Collections.Generic.List[string]]::new()
        foreach ($directory in @($env:PATH -split [regex]::Escape($separator) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })) {
            $holds = $false
            foreach ($name in 'npx', 'npx.cmd', 'npx.ps1', 'npx.exe') { try { if (Test-Path -LiteralPath (Join-Path $directory $name)) { $holds = $true } } catch { $null = $_ } }
            if (-not $holds) { $kept.Add($directory) }
        }
        if (-not $IsWindows) {
            $links = Join-Path $Work 'bin-without-lint'
            New-Item -ItemType Directory -Path $links -Force | Out-Null
            foreach ($tool in 'git', 'pwsh') {
                $found = Get-Command $tool -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
                $link = Join-Path $links $tool
                if ($null -ne $found -and -not (Test-Path -LiteralPath $link)) { $null = New-Item -ItemType SymbolicLink -Path $link -Target $found.Source }
            }
            $kept.Insert(0, $links)
        }
        return ($kept -join $separator)
    }
    function Invoke-FixtureReviewCli([string]$Root, [string[]]$CliArgs, [string]$Tag, [string]$BasePath = $env:PATH) {
        # The review command, in its own process, able to find only reviewer stubs.
        $out = Join-Path $Work ('cli-' + $Tag)
        [IO.File]::WriteAllText("$out.in", '')
        $stubDir = "$out-stub"; $marker = "$out-reviewer-started.txt"
        $commands = @('claude', 'codex', 'copilot', 'cursor-agent', 'agy')
        $null = New-SpecrewTestReviewerStub -Directory $stubDir -Marker $marker -CommandName $commands
        $safePath = Get-SpecrewTestReviewerSafePath -StubDirectory $stubDir -BasePath $BasePath
        Assert-SpecrewTestReviewerStubResolves -StubDirectory $stubDir -Path $safePath -CommandName $commands -RepoRoot $repoRoot
        $argumentList = @('-NoProfile', '-NonInteractive', '-File', $reviewCli, '-ProjectPath', $Root) + $CliArgs
        $pathBefore = $env:PATH
        try { $env:PATH = $safePath; $process = Start-Process -FilePath 'pwsh' -ArgumentList $argumentList -RedirectStandardInput "$out.in" -RedirectStandardOutput "$out.out" -RedirectStandardError "$out.err" -NoNewWindow -PassThru -Wait }
        finally { $env:PATH = $pathBefore }
        $text = (@("$out.out", "$out.err") | Where-Object { Test-Path -LiteralPath $_ } | ForEach-Object { Get-Content -LiteralPath $_ -Raw }) -join "`n"
        [pscustomobject]@{ ExitCode = $process.ExitCode; Text = (([string]$text) -replace '\x1b\[[0-9;]*m', ''); ReviewerStarted = (Test-Path -LiteralPath $marker) }
    }
    function Get-FixtureLaunchAuthority([string]$Root, [string]$Iteration) {
        $store = Join-Path $Root '.specrew/review/authority'
        $campaign = Get-ReviewCampaignIdForIteration -FeatureId $feature -IterationNumber $Iteration
        $all = Resolve-ReviewCampaignLaunchAuthority -RepoRoot $Root -StoreRoot $store -CampaignId $campaign -FeatureId $feature -IterationNumber $Iteration 2>&1
        @($all | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }) | Select-Object -Last 1
    }
    function Get-FixtureStepRecord([string]$Root) {
        $context = Read-FixtureContext $Root
        [pscustomobject]@{
            Boundary  = [string]$context['session_state']['boundary_type']
            Iteration = [string]$context['session_state']['iteration_number']
            Approvals = @($context['boundary_enforcement']['verdict_history']).Count
        }
    }

    # ---- the fixture ----------------------------------------------------------------------------------------------
    $p = New-FixtureDownstreamShape 'proj'
    $planRelative = "specs/$feature/iterations/$next/plan.md"
    $stateRelative = "specs/$feature/iterations/$next/state.md"
    $start = Get-FixtureStepRecord $p.root
    Assert-True ($start.Boundary -ceq 'iteration-closeout' -and $start.Iteration -ceq $closed -and $start.Approvals -eq 4) ("the fixture: the step record names iteration $closed at its closeout, with four typed approvals on record (found '$($start.Boundary)' / '$($start.Iteration)' / $($start.Approvals))")
    $approvalId = [string](@((Read-FixtureContext $p.root)['boundary_enforcement']['verdict_history']) | Where-Object { [string]$_['to_boundary'] -ceq 'before-implement' } | Select-Object -Last 1)['authorization_id']

    Write-Host ''
    Write-Host "  group 3: the before-implement approval's review budget, typed while the step record names iteration $closed"
    $grants = Get-FixtureGrants $p.root
    Assert-True ($grants.ContainsKey($nextCampaign) -and @($grants[$nextCampaign]) -contains $approvalId) ("the budget grant citing the approval is on iteration $next's campaign ($nextCampaign); campaigns holding a grant: " + $(if ($grants.Count -eq 0) { '(none)' } else { (@($grants.Keys) | Sort-Object) -join ', ' }))
    Assert-True (-not $grants.ContainsKey($closedCampaign)) ("no budget grant was written on the closed iteration's campaign ($closedCampaign)")

    # The state a project carried over from beta44: that version wrote the grant on the closed iteration's campaign and
    # none on the next one's. Made the same way whatever this version's writer does, so groups 1, 2 and 4 start from it.
    $carried = Copy-FixtureProject $p 'carried'
    $carriedStore = Join-Path $carried.root '.specrew/review/authority/campaigns'
    $carriedNext = Join-Path $carriedStore $nextCampaign
    if (Test-Path -LiteralPath $carriedNext -PathType Container) { [IO.Directory]::Delete($carriedNext, $true) }
    if (-not (Test-Path -LiteralPath (Join-Path $carriedStore $closedCampaign) -PathType Container)) {
        $approval = @((Read-FixtureContext $carried.root)['boundary_enforcement']['verdict_history']) | Where-Object { [string]$_['authorization_id'] -ceq $approvalId } | Select-Object -Last 1
        $recordedAt = $approval['recorded_at']; if ($recordedAt -is [datetime]) { $recordedAt = ([DateTimeOffset]$recordedAt).ToUniversalTime().ToString('o') }
        $null = Invoke-SpecrewReviewBudgetSnapshot -ProjectRoot $carried.root -FeatureRef $feature -IterationNumber $closed -VerdictEntry $approvalId -ObservedAt ([string]$recordedAt) -TurnIdentity ([string]$approval['turn_identity'])
    }
    $carriedGrants = Get-FixtureGrants $carried.root
    Assert-True ($carriedGrants.ContainsKey($closedCampaign) -and -not $carriedGrants.ContainsKey($nextCampaign)) "the carried-over state: the grant is on $closedCampaign and none is on $nextCampaign"

    Write-Host ''
    Write-Host '  group 1: the refusal a caller of the launch check gets, and the step it names'
    $refusal = Get-FixtureLaunchAuthority $carried.root $next
    $detail = [string]$refusal.detail
    Assert-True (-not [bool]$refusal.ok) 'the launch check refuses in the carried-over state (nothing has repaired the step record yet)'
    Assert-True ([string]$refusal.reason -ceq 'review-budget-step-record-names-another-iteration') ("the reason names the cause (found '$([string]$refusal.reason)')")
    Assert-True ($detail -match "iteration $closed" -and $detail -match "iteration $next") "the message names both iterations: the one the step record names ($closed) and the one asked for ($next)"
    Assert-True ($detail -notmatch 'approved for before-implement') 'the message does not tell the human to type an approval that is already on record'
    Assert-True ($detail -match 'Nothing was launched, recorded or spent' -and $detail -match 'approval') 'the message says the approval stands and nothing was launched, recorded or spent'
    $namesStep = ($detail -match '-BoundaryType before-implement') -and ($detail -match [regex]::Escape("-FeatureRef $feature")) -and ($detail -match "-IterationNumber $next")
    Assert-True $namesStep "the message names one step: the before-implement sync for $feature iteration $next"
    # The walk case (002 T013) for this refusal: from the refused state, do what the message says, reach the next step.
    $route = Copy-FixtureProject $carried 'route'
    $routeSync = Invoke-FixtureSync $route.root 'before-implement' @('-IterationNumber', $next)
    Assert-True ($routeSync.ExitCode -eq 0) ("the named step runs: the before-implement sync for iteration $next exits 0 (exit $($routeSync.ExitCode))")
    $routeAuthority = Get-FixtureLaunchAuthority $route.root $next
    Assert-True ([bool]$routeAuthority.ok) ("after the named step the launch check passes (reason '$([string]$routeAuthority.reason)')")
    $routeRecord = Get-FixtureStepRecord $route.root
    Assert-True ($routeRecord.Approvals -eq 4) "the named step added and removed no approval ($($routeRecord.Approvals) on record)"

    Write-Host ''
    Write-Host '  group 2: the review command, in the carried-over state'
    $named = Copy-FixtureProject $carried 'cli-named'
    $namedRun = Invoke-FixtureReviewCli $named.root @('--live', '--feature', $feature, '--iteration', $next) 'named'
    Assert-True ($namedRun.Text -notmatch 'review-budget-no-verdict' -and $namedRun.Text -notmatch 'no before-implement approval is recorded') "the command naming iteration $next is not refused for a missing approval"
    Assert-True ($namedRun.Text -match 'Specrew repaired an out-of-date step record') 'the command says, in one line, that it brought the step record up to date'
    Assert-True ($namedRun.Text -match [regex]::Escape("Campaign: $nextCampaign") -and $namedRun.Text -match 'No reviewer has been chosen') "the command passes the budget check and reaches reviewer setup on iteration $next's campaign"
    $namedRecord = Get-FixtureStepRecord $named.root
    Assert-True ($namedRecord.Boundary -ceq 'before-implement' -and $namedRecord.Iteration -ceq $next) ("afterwards the step record names before-implement in iteration $next (found '$($namedRecord.Boundary)' / '$($namedRecord.Iteration)')")
    Assert-True ($namedRecord.Approvals -eq 4) "the command added and removed no approval ($($namedRecord.Approvals) on record)"
    $unnamed = Copy-FixtureProject $carried 'cli-unnamed'
    $unnamedRun = Invoke-FixtureReviewCli $unnamed.root @('--live', '--feature', $feature) 'unnamed'
    Assert-True ($unnamedRun.Text -match [regex]::Escape("Campaign: $nextCampaign") -and $unnamedRun.Text -notmatch [regex]::Escape($closedCampaign) -and $unnamedRun.Text -match 'No reviewer has been chosen') "the command with no iteration named goes at iteration $next, never at the closed iteration $closed, and reaches reviewer setup"
    Assert-True (-not $namedRun.ReviewerStarted -and -not $unnamedRun.ReviewerStarted) 'no reviewer was started by either command (none is set up in the fixture)'
    # The sync the command runs for the human can warn. Here its lint step cannot be found, so it goes on without it and
    # says so; the human must see that line, because the command ran the sync in their place.
    $pathWithoutLint = Get-FixturePathWithoutLintTool
    $pathBeforeCheck = $env:PATH
    try { $env:PATH = $pathWithoutLint; $lintToolSeen = (@(& pwsh -NoProfile -NonInteractive -Command "if (Get-Command npx -ErrorAction SilentlyContinue) { 'found' } else { 'hidden' }") -join '').Trim() }
    finally { $env:PATH = $pathBeforeCheck }
    Assert-True ($lintToolSeen -ceq 'hidden') "the fixture: a process started with the reduced PATH cannot find the lint tool (it reads: $lintToolSeen)"
    $warned = Copy-FixtureProject $carried 'cli-warned'
    # The sync lints the Markdown files that changed. An uncommitted record of the iteration gives it one to lint, and
    # is a file the sync's working-tree check lets through.
    [IO.File]::WriteAllText((Join-Path $warned.root "specs/$feature/iterations/$next/drift-log.md"), "# Drift Log`n`nA record the crew has not committed yet.`n", $utf8)
    $warnedRun = Invoke-FixtureReviewCli $warned.root @('--live', '--feature', $feature, '--iteration', $next) 'warned' $pathWithoutLint
    Assert-True ($warnedRun.Text -match 'Specrew repaired an out-of-date step record' -and $warnedRun.Text -match [regex]::Escape("Campaign: $nextCampaign")) 'with no lint tool to find, the command still brings the step record up to date and goes on to the review'
    Assert-True ($warnedRun.Text -match 'markdownlint-cli unavailable') 'a warning of the sync the command ran is shown to the human (here: the lint step was not found and the sync went on without it)'
    Assert-True (-not $warnedRun.ReviewerStarted) 'no reviewer was started by that command'
    # The same when that sync is then refused: here an uncommitted change to a product file stops it after its lint step
    # has warned. The refusal's reason and the warning are both shown, and the launch check names the step.
    $warnedRefused = Copy-FixtureProject $carried 'cli-warned-refused'
    [IO.File]::AppendAllText((Join-Path $warnedRefused.root 'README.md'), "`nA line the crew has not committed yet.`n", $utf8)
    $warnedRefusedRun = Invoke-FixtureReviewCli $warnedRefused.root @('--live', '--feature', $feature, '--iteration', $next) 'warned-refused' $pathWithoutLint
    Assert-True ($warnedRefusedRun.Text -match 'did not go through' -and $warnedRefusedRun.Text -match 'review-budget-step-record-names-another-iteration') 'the fixture: with an uncommitted product file that sync is refused, its reason is shown and the launch check names the step'
    Assert-True ($warnedRefusedRun.Text -match 'markdownlint-cli unavailable') 'the warning that sync raised before it was refused is shown to the human as well'

    Write-Host ''
    Write-Host '  group 4: a refused sync changes no file'
    $refused = Copy-FixtureProject $carried 'refused'
    $planPath = Join-Path $refused.root $planRelative; $statePath = Join-Path $refused.root $stateRelative
    $planBefore = Get-FixtureFileHash $planPath; $stateBefore = Get-FixtureFileHash $statePath
    $owed = Invoke-FixtureSync $refused.root 'review-signoff' @('-IterationNumber', $next)
    Assert-True ($owed.ExitCode -ne 0) "the review-signoff sync naming iteration $next is refused (review.md is owed; exit $($owed.ExitCode))"
    $noResult = Invoke-FixtureSync $refused.root 'review-signoff'
    Assert-True ($noResult.ExitCode -ne 0) "the review-signoff sync with no iteration named is refused (no review covers the files; exit $($noResult.ExitCode))"
    Assert-True ((Get-FixtureFileHash $planPath) -ceq $planBefore) "after the two refused syncs iteration $next's plan.md is unchanged"
    Assert-True ((Get-FixtureFileHash $statePath) -ceq $stateBefore) "after the two refused syncs iteration $next's state.md is unchanged"
    $statusAfter = Get-FixtureStatus $refused.root
    Assert-True ([string]::IsNullOrWhiteSpace($statusAfter)) ("after the two refused syncs git reports no changed file (found: '$statusAfter')")
    $staleCommit = Copy-FixtureProject $carried 'refused-commit'
    $planPath2 = Join-Path $staleCommit.root $planRelative
    $planBefore2 = Get-FixtureFileHash $planPath2
    $old = Invoke-FixtureSync $staleCommit.root 'before-implement' @('-IterationNumber', $next, '-AuthCommitHash', $staleCommit.preImpl)
    Assert-True ($old.ExitCode -ne 0 -and $old.Text -match 'is stale') "the before-implement sync naming an earlier commit is refused (exit $($old.ExitCode))"
    $statusAfter2 = Get-FixtureStatus $staleCommit.root
    Assert-True ((Get-FixtureFileHash $planPath2) -ceq $planBefore2 -and [string]::IsNullOrWhiteSpace($statusAfter2)) ("after that refused sync plan.md is unchanged and git reports no changed file (found: '$statusAfter2')")

    Write-Host ''
    Write-Host '  group 5: a refused sync keeps an edit made while it ran (review round 1, finding-c29032ccadd66368)'
    # T002 put both copy files back whenever their bytes differed from what the sync read at its start. That also put back
    # a file the sync never wrote, and one that somebody edited after the sync wrote it: the human's saved edit was lost on
    # a refused command, and reported as a restored copy. The sequence below is the put-back's own, in a child process (the
    # sync library sets strict mode in whatever scope loads it): a write of the sync or none, reported the way the write
    # forward reports it (the file, the bytes the write was based on, the bytes it wrote), an edit by somebody else, the
    # refusal's put-back. Group 6 runs the write forward itself.
    $restoreDriver = Join-Path $Work 'restore-driver.ps1'
    [IO.File]::WriteAllText($restoreDriver, @'
param([string]$RepoRoot, [string]$Root, [string]$Feature, [string]$Iteration, [string]$SyncWrites, [string]$EditedAfter, [string]$Between)
. (Join-Path $RepoRoot 'scripts/internal/sync-boundary-state.ps1')
$ErrorActionPreference = 'Stop'
$utf8 = [Text.UTF8Encoding]::new($false)
$iterationRoot = Join-Path $Root "specs/$Feature/iterations/$Iteration"
$toPutBack = New-Object System.Collections.Generic.List[object]
$firstBytes = $null
# One write of the sync: the file is read once, written once, and both are noted, as the product's line writer does.
$writeForward = {
    param([string]$text)
    $path = Join-Path $iterationRoot $SyncWrites
    $basedOn = [IO.File]::ReadAllBytes($path)
    $wrote = [byte[]]($basedOn + $utf8.GetBytes($text))
    [IO.File]::WriteAllBytes($path, $wrote)
    $toPutBack.Add([pscustomobject]@{ Path = $path; Bytes = $basedOn; Written = $wrote }) | Out-Null
}
if ($SyncWrites) {
    $firstBytes = [IO.File]::ReadAllBytes((Join-Path $iterationRoot $SyncWrites))
    & $writeForward "<!-- written forward by the sync -->`n"
    if ($Between) {
        # A second write of the sync to the same file, as a closeout makes (the status line, then the completed date).
        if ($Between -ceq 'edited') { $path = Join-Path $iterationRoot $SyncWrites; [IO.File]::WriteAllText($path, ([IO.File]::ReadAllText($path) + "A line the human saved while the sync ran.`n"), $utf8) }
        & $writeForward "<!-- a second line written forward by the sync -->`n"
    }
}
if ($EditedAfter -ceq 'by-hand-back') { $path = Join-Path $iterationRoot $SyncWrites; [IO.File]::WriteAllBytes($path, [byte[]]$firstBytes) }
elseif ($EditedAfter) { $path = Join-Path $iterationRoot $EditedAfter; [IO.File]::WriteAllText($path, ([IO.File]::ReadAllText($path) + "A line the human saved while the sync ran.`n"), $utf8) }
$kept = @(Restore-SpecrewSyncCopySnapshot -ProjectRoot $Root -Snapshot $toPutBack.ToArray() -BoundaryType 'review-signoff' 3>$null | ForEach-Object { [string]$_ })
[pscustomobject]@{ kept = @($kept) } | ConvertTo-Json -Compress
'@, $utf8)
    function Invoke-FixtureRestore($Project, [string]$SyncWrites = '', [string]$EditedAfter = '', [string]$Between = '') {
        $out = @(& pwsh -NoProfile -NonInteractive -File $restoreDriver -RepoRoot $repoRoot -Root $Project.root -Feature $feature -Iteration $next -SyncWrites $SyncWrites -EditedAfter $EditedAfter -Between $Between 2>&1 | ForEach-Object { [string]$_ })
        if ($LASTEXITCODE -ne 0) { throw ('the restore driver failed: ' + ($out -join ' ')) }
        $kept = @(($out | Where-Object { $_ -match '^\{' } | Select-Object -Last 1 | ConvertFrom-Json).kept | Where-Object { $_ })
        [pscustomobject]@{
            kept = $kept
            plan = [IO.File]::ReadAllText((Join-Path $Project.root $planRelative)); state = [IO.File]::ReadAllText((Join-Path $Project.root $stateRelative))
            planHash = Get-FixtureFileHash (Join-Path $Project.root $planRelative); stateHash = Get-FixtureFileHash (Join-Path $Project.root $stateRelative)
        }
    }
    $humanLine = 'A line the human saved while the sync ran.'; $syncLine = 'written forward by the sync'

    $unwritten = Copy-FixtureProject $carried 'kept-unwritten'
    $unwrittenResult = Invoke-FixtureRestore $unwritten -EditedAfter 'state.md'
    Assert-True ($unwrittenResult.state.Contains($humanLine)) 'a file the sync did not write and somebody edited meanwhile keeps the edit (state.md)'

    $editedPlan = Copy-FixtureProject $carried 'kept-written-edited'
    $editedPlanBefore = Get-FixtureFileHash (Join-Path $editedPlan.root $stateRelative)
    $editedResult = Invoke-FixtureRestore $editedPlan -SyncWrites 'plan.md' -EditedAfter 'plan.md'
    Assert-True ($editedResult.plan.Contains($humanLine)) 'a file the sync wrote and somebody edited afterwards keeps the edit (plan.md)'
    Assert-True ($editedResult.plan.Contains($syncLine)) 'it is left exactly as it is, the line the sync wrote included: nothing is taken out of an edited file'
    Assert-True ((@($editedResult.kept) -join ',') -ceq 'plan.md') ("the put-back says which file it kept (found '{0}')" -f (@($editedResult.kept) -join ','))
    Assert-True ($editedResult.stateHash -ceq $editedPlanBefore) 'the other file, which nobody touched, is unchanged'

    $untouched = Copy-FixtureProject $carried 'kept-written-untouched'
    $untouchedBefore = Get-FixtureFileHash (Join-Path $untouched.root $planRelative)
    $untouchedResult = Invoke-FixtureRestore $untouched -SyncWrites 'plan.md'
    Assert-True ($untouchedResult.planHash -ceq $untouchedBefore -and @($untouchedResult.kept).Count -eq 0) 'pinned: a file the sync wrote and nobody touched is put back as it was, byte for byte, and nothing is reported kept'

    $sentence = (@(& pwsh -NoProfile -NonInteractive -Command ". '$($repoRoot -replace "'", "''")/scripts/internal/sync-boundary-state.ps1'; Get-SpecrewSyncKeptEditSentence -Names @('plan.md')" 2>&1 | ForEach-Object { [string]$_ }) -join ' ')
    Assert-True ($sentence -ceq 'plan.md was changed by something else while this sync ran, so it was left as it is: that change is kept, and so is the line this sync wrote into it.') ("the refusal's added sentence names the file and says what was kept (found '{0}')" -f $sentence)

    $byHand = Copy-FixtureProject $carried 'kept-by-hand-back'
    $byHandBefore = Get-FixtureFileHash (Join-Path $byHand.root $planRelative)
    $byHandResult = Invoke-FixtureRestore $byHand -SyncWrites 'plan.md' -EditedAfter 'by-hand-back'
    Assert-True ($byHandResult.planHash -ceq $byHandBefore -and @($byHandResult.kept).Count -eq 0) 'pinned: a file somebody already put back to what it was is left alone and not reported'

    # Two writes of the sync to one file (review round 2).
    $twoWrites = Copy-FixtureProject $carried 'kept-two-writes'
    $twoWritesBefore = Get-FixtureFileHash (Join-Path $twoWrites.root $planRelative)
    $twoWritesResult = Invoke-FixtureRestore $twoWrites -SyncWrites 'plan.md' -Between 'untouched'
    Assert-True ($twoWritesResult.planHash -ceq $twoWritesBefore -and @($twoWritesResult.kept).Count -eq 0) 'a file the sync wrote twice and nobody touched is put back to what it held before the first write, byte for byte'
    $twoWritesEdited = Copy-FixtureProject $carried 'kept-two-writes-edited'
    $twoWritesEditedResult = Invoke-FixtureRestore $twoWritesEdited -SyncWrites 'plan.md' -Between 'edited'
    Assert-True ($twoWritesEditedResult.plan.Contains($humanLine) -and $twoWritesEditedResult.plan.Contains($syncLine) -and $twoWritesEditedResult.plan.Contains('a second line written forward by the sync')) 'a file somebody saved between two writes of the sync keeps the edit and is left exactly as it is, both lines of the sync included'
    Assert-True ((@($twoWritesEditedResult.kept) -join ',') -ceq 'plan.md') ("and the put-back names it once as kept (found '{0}')" -f (@($twoWritesEditedResult.kept) -join ','))

    Write-Host ''
    Write-Host '  group 6: an edit saved while the sync writes the copies forward is kept too (review round 2, finding-c29032ccadd66368 still open)'
    # Round 1's fix learned what the sync wrote by reading both copies before the write and again after it, and took every
    # difference for the sync's own write. A save by somebody else that landed between those two reads was therefore taken
    # for a write of the sync, and the refusal put the old bytes back over it. Group 5 could not see that: it edits only
    # after the second read. Here the product's own steps run, the truth gate with its write forward and then the
    # put-back, and the save lands inside the write forward: the product's line writer is wrapped, with its own parameters
    # passed through unchanged, and the first time it is called for plan.md the other file gains a line first.
    $gateDriver = Join-Path $Work 'gate-driver.ps1'
    [IO.File]::WriteAllText($gateDriver, @'
param([string]$RepoRoot, [string]$Root, [string]$Feature, [string]$Iteration, [string]$SaveInto, [string]$SaveWhen)
. (Join-Path $RepoRoot 'scripts/internal/sync-boundary-state.ps1')
$ErrorActionPreference = 'Stop'
$utf8 = [Text.UTF8Encoding]::new($false)
$iterationRoot = Join-Path $Root "specs/$Feature/iterations/$Iteration"
$script:saveWhen = $SaveWhen
$script:lineWriter = ${function:Set-SpecrewMarkdownMetadataLine}
$script:saveInto = $SaveInto
$script:saved = $false
$script:lineWriterCalls = New-Object System.Collections.Generic.List[string]
function Set-SpecrewMarkdownMetadataLine {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Label,
        [Parameter(Mandatory = $true)][string]$Value
    )
    $script:lineWriterCalls.Add(((Split-Path -Leaf $Path) + ':' + $Label)) | Out-Null
    $saveNow = { $script:saved = $true; $target = Join-Path (Split-Path -Parent $Path) $script:saveInto; [IO.File]::WriteAllText($target, ([IO.File]::ReadAllText($target) + "A line the human saved while the sync ran.`n"), [Text.UTF8Encoding]::new($false)) }
    $isPlan = ((Split-Path -Leaf $Path) -ceq 'plan.md')
    if ($script:saveInto -and -not $script:saved -and $isPlan -and $script:saveWhen -cne 'after-the-write') { & $saveNow }
    $written = & $script:lineWriter @PSBoundParameters
    if ($script:saveInto -and -not $script:saved -and $isPlan -and $script:saveWhen -ceq 'after-the-write') { & $saveNow }
    $written
}
$writes = New-Object System.Collections.Generic.List[object]
$refusal = ''
try { Invoke-SpecrewIterationStateTruthGate -ProjectRoot $Root -BoundaryType 'review-signoff' -FeatureRef $Feature -IterationNumber $Iteration -CopyWrites $writes 3>$null | Out-Null }
catch { $refusal = [string]$_.Exception.Message }
$afterGate = @{}
foreach ($name in @('state.md', 'plan.md')) { $afterGate[$name] = [IO.File]::ReadAllText((Join-Path $iterationRoot $name)) }
$kept = @(Restore-SpecrewSyncCopySnapshot -ProjectRoot $Root -Snapshot $writes.ToArray() -BoundaryType 'review-signoff' 3>$null | ForEach-Object { [string]$_ })
[pscustomobject]@{
    kept = @($kept); saved = [bool]$script:saved; refused = (-not [string]::IsNullOrWhiteSpace($refusal))
    calls = @($script:lineWriterCalls)
    stateAfterGate = [string]$afterGate['state.md']; planAfterGate = [string]$afterGate['plan.md']
} | ConvertTo-Json -Compress
'@, $utf8)
    function Invoke-FixtureGate($Project, [string]$SaveInto = '', [string]$SaveWhen = '') {
        $out = @(& pwsh -NoProfile -NonInteractive -File $gateDriver -RepoRoot $repoRoot -Root $Project.root -Feature $feature -Iteration $next -SaveInto $SaveInto -SaveWhen $SaveWhen 2>&1 | ForEach-Object { [string]$_ })
        if ($LASTEXITCODE -ne 0) { throw ('the gate driver failed: ' + ($out -join ' ')) }
        $json = $out | Where-Object { $_ -match '^\{' } | Select-Object -Last 1 | ConvertFrom-Json
        [pscustomobject]@{
            kept = @($json.kept | Where-Object { $_ }); saved = [bool]$json.saved; refused = [bool]$json.refused; calls = @($json.calls | Where-Object { $_ })
            stateAfterGate = [string]$json.stateAfterGate; planAfterGate = [string]$json.planAfterGate
            plan = [IO.File]::ReadAllText((Join-Path $Project.root $planRelative)); state = [IO.File]::ReadAllText((Join-Path $Project.root $stateRelative))
            planHash = Get-FixtureFileHash (Join-Path $Project.root $planRelative); stateHash = Get-FixtureFileHash (Join-Path $Project.root $stateRelative)
        }
    }

    # The control: the same steps with no save. It shows what the sync writes in this fixture, and that the wrapped line
    # writer changes nothing by itself.
    $gateControl = Copy-FixtureProject $carried 'gate-control'
    $controlPlanBefore = Get-FixtureFileHash (Join-Path $gateControl.root $planRelative); $controlStateBefore = Get-FixtureFileHash (Join-Path $gateControl.root $stateRelative)
    $controlPlanTextBefore = [IO.File]::ReadAllText((Join-Path $gateControl.root $planRelative)); $controlStateTextBefore = [IO.File]::ReadAllText((Join-Path $gateControl.root $stateRelative))
    $controlResult = Invoke-FixtureGate $gateControl
    Assert-True ($controlResult.planAfterGate -cne $controlPlanTextBefore -and $controlResult.stateAfterGate -ceq $controlStateTextBefore) ("the fixture: the write forward changes plan.md and leaves state.md as it is (line writer calls: {0})" -f ($controlResult.calls -join ', '))
    Assert-True ($controlResult.planHash -ceq $controlPlanBefore -and $controlResult.stateHash -ceq $controlStateBefore -and @($controlResult.kept).Count -eq 0 -and -not $controlResult.saved) 'the control: with no save, the put-back leaves both files as they were, byte for byte, and reports nothing kept'

    $savedDuring = Copy-FixtureProject $carried 'gate-saved-during'
    $savedPlanBefore = Get-FixtureFileHash (Join-Path $savedDuring.root $planRelative)
    $savedResult = Invoke-FixtureGate $savedDuring -SaveInto 'state.md'
    Assert-True ($savedResult.saved -and $savedResult.stateAfterGate.Contains($humanLine)) 'the fixture: the save landed in state.md while the sync was writing the copies forward'
    Assert-True ($savedResult.state.Contains($humanLine)) 'a file the sync did not write, saved by somebody while the sync wrote the other one, keeps the edit after the put-back (state.md)'
    Assert-True ($savedResult.state -ceq $savedResult.stateAfterGate) 'the put-back does not touch that file at all: it holds what it held before the put-back'
    Assert-True (@($savedResult.kept).Count -eq 0) ("the put-back does not name it: it was never the sync's to put back (found '{0}')" -f (@($savedResult.kept) -join ','))
    Assert-True ($savedResult.planHash -ceq $savedPlanBefore) 'the file the sync did write, which nobody touched, is put back as it was, byte for byte (plan.md)'

    # The same for the file the sync does write: a save that lands right after the sync's own write of it, still inside
    # the write forward. It was taken for part of the sync's write, and the put-back took it out with the sync's line.
    $savedAfterWrite = Copy-FixtureProject $carried 'gate-saved-after-write'
    $afterWriteStateBefore = Get-FixtureFileHash (Join-Path $savedAfterWrite.root $stateRelative)
    $afterWriteResult = Invoke-FixtureGate $savedAfterWrite -SaveInto 'plan.md' -SaveWhen 'after-the-write'
    Assert-True ($afterWriteResult.saved -and $afterWriteResult.planAfterGate.Contains($humanLine)) 'the fixture: the save landed in plan.md right after the sync wrote it, while the sync was still writing the copies forward'
    Assert-True ($afterWriteResult.plan.Contains($humanLine)) 'a file the sync wrote, saved by somebody right after that write, keeps the edit after the put-back (plan.md)'
    Assert-True ($afterWriteResult.plan -ceq $afterWriteResult.planAfterGate) 'it is left exactly as it is, the line the sync wrote included'
    Assert-True ((@($afterWriteResult.kept) -join ',') -ceq 'plan.md') ("the put-back says which file it kept (found '{0}')" -f (@($afterWriteResult.kept) -join ','))
    Assert-True ($afterWriteResult.stateHash -ceq $afterWriteStateBefore) 'the other file, which nobody touched, is unchanged'
}
finally {
    Exit-SpecrewPrivateTestHome -State $homeState
    foreach ($name in $envBefore.Keys) { [Environment]::SetEnvironmentVariable($name, $envBefore[$name]) }
    try { if ([IO.Directory]::Exists($Work)) { Get-ChildItem -LiteralPath $Work -Recurse -Force -File | ForEach-Object { $_.Attributes = 'Normal' }; [IO.Directory]::Delete($Work, $true) } }
    catch { Write-Warning ("temporary folder not removed: {0}: {1}" -f $Work, $_.Exception.Message) }
}

Write-Host ''
if ($script:Failures -gt 0) { Write-Host ("review-launch-stale-step-record: {0} of {1} assertions FAILED" -f $script:Failures, $script:Checks); exit 1 }
Write-Host ("review-launch-stale-step-record: all {0} assertions pass" -f $script:Checks)
exit 0
