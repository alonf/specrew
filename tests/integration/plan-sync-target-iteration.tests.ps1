# FIX 6 (B4F-066, PRED-BETA4-023): ONE DERIVATION OF THE PLAN SYNC'S TARGET ITERATION.
#
# Verbatim from the router-skill project: the plan-boundary sync run as `-BoundaryType plan -IterationNumber
# 002` reported the boundary record established for 002 and, in the same invocation, WARNed
# CROSSING_NOT_MINTED_OWED_ARTIFACTS_ABSENT - "'plan' owes plan.md for iteration 003". The sync wrote the
# cursor at 002, the gated crossing constructor read it back, and the owed-artifact check added one because
# "iteration-closeout -> plan opens the NEXT iteration" - a rule written for the closeout AUTHORIZATION's
# rebind, where the cursor still names the closed iteration. Two callers, one check, one guess.
#
# The rule now: the check derives nothing; New-SpecrewPendingCrossingScope resolves the target ONCE, from
# the crossing's WORKING boundary - cursor + 1 only while the working boundary is still iteration-closeout;
# the cursor itself once the plan sync has moved it. The sync derives nothing of its own.
#
# Two fixtures, both through the REAL sync wrapper the product resolves through the module:
#   (a) 001 closed and sealed by its verdict, 002 scaffolded through scaffold-iteration-plan.ps1 in the
#       product's own order, then the plan sync for 002 - the check targeted 003 here too, before the fix:
#       the defect is universal, not a consequence of a pre-scaffold.
#   (b) the router-skill shape: 002 scaffolded BEFORE the closeout verdict, so the authorization's rebind
#       mints the closeout -> plan crossing; the plan sync for 002 then refused on 003 and OVERWROTE that
#       crossing with null - the sync destroyed what the verdict opened.
# -MutateIndependentDerivation restores the +1 inside the check, in a temp copy of the module tree that
# both this process and the sync wrapper resolve through: (a) and (b) go red on 003.

param([switch] $MutateIndependentDerivation)

$ErrorActionPreference = 'Stop'
$script:Failures = 0
function Assert-True {
    param([bool]$Condition, [string]$Message)
    if ($Condition) { Write-Host ('  PASS: ' + $Message) } else { Write-Host ('  FAIL: ' + $Message); $script:Failures++ }
}

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$moduleTree = $repoRoot
$mutantTree = $null
if ($MutateIndependentDerivation) {
    # THE MUTATION, at the SITE, in a tree of its own: the module tree copied, and the +1 put back into
    # Test-SpecrewBoundaryOwedArtifactsOnDisk exactly where it stood. The sync wrapper resolves through
    # SPECREW_MODULE_PATH, so pointing it at the copy runs the real sync against the mutant.
    $mutantTree = Join-Path ([IO.Path]::GetTempPath()) ('psti-mutant-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    foreach ($part in @('scripts', 'extensions', 'templates')) {
        $null = & robocopy (Join-Path $repoRoot $part) (Join-Path $mutantTree $part) /E /NFL /NDL /NJH /NJS /NP /XD .scratch 2>&1
    }
    foreach ($file in @('Specrew.psd1', 'Specrew.psm1')) { Copy-Item -LiteralPath (Join-Path $repoRoot $file) -Destination (Join-Path $mutantTree $file) -Force }
    $mutantGovernance = Join-Path $mutantTree 'extensions/specrew-speckit/scripts/shared-governance.ps1'
    $govText = Get-Content -LiteralPath $mutantGovernance -Raw -Encoding UTF8
    $site = "    if (`$result.Kind -eq 'iteration-file') {"
    if (([regex]::Matches($govText, [regex]::Escape($site))).Count -ne 1) { Write-Host '  FAIL: the mutation site is not unique'; exit 1 }
    $restored = $site + "`n        `$fromCanonical = Normalize-SpecrewCanonicalBoundaryType -Boundary `$FromBoundary`n        if (`$canonical -eq 'plan' -and `$fromCanonical -eq 'iteration-closeout' -and `$iteration -match '^\d+`$') { `$iteration = ('{0:000}' -f ([int]`$iteration + 1)) }"
    [IO.File]::WriteAllText($mutantGovernance, $govText.Replace($site, $restored), [Text.UTF8Encoding]::new($false))
    $moduleTree = $mutantTree
    Write-Host '  (MUTATION ACTIVE: the +1 is back inside the owed-artifact check, in a temp module tree)'
}
$priorModulePath = $env:SPECREW_MODULE_PATH
$env:SPECREW_MODULE_PATH = $moduleTree
$governance = Join-Path $moduleTree 'extensions/specrew-speckit/scripts/shared-governance.ps1'
$scaffolder = Join-Path $moduleTree 'extensions/specrew-speckit/scripts/scaffold-iteration-plan.ps1'
$syncWrapper = Join-Path $repoRoot '.specify/extensions/specrew-speckit/scripts/sync-boundary-state.ps1'

Write-Host 'plan-sync-target-iteration'
Write-Host '  --- preconditions ---'
foreach ($f in @($governance, $scaffolder, $syncWrapper)) { Assert-True (Test-Path -LiteralPath $f -PathType Leaf) ('present: ' + (Split-Path -Leaf $f)) }
if ($script:Failures -gt 0) { Write-Host 'INCONCLUSIVE'; exit 1 }
. $governance
. (Join-Path $PSScriptRoot '..\support\cited-typed-turn.ps1')

function New-ClosedFirstIterationRepo {
    # A git project with one feature whose iteration 001 has ARRIVED at iteration-closeout (the cursor on
    # 001 at iteration-closeout, retro authorized), everything the sync's gates read present and committed.
    $root = Join-Path ([IO.Path]::GetTempPath()) ('psti-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
    $utf8 = [Text.UTF8Encoding]::new($false)
    foreach ($d in @('.specrew/runtime', '.specify', '.squad', '.github/agents', 'specs/001-fixture/iterations/001')) { New-Item -ItemType Directory -Path (Join-Path $root $d) -Force | Out-Null }
    [IO.File]::WriteAllText((Join-Path $root '.specrew/config.yml'), "project_name: fixture`nspecrew_version: `"0.40.0`"`nbootstrap_date: `"2026-09-01`"`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $root '.specify/feature.json'), "{`n  `"feature_directory`": `"specs/001-fixture`"`n}`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $root '.squad/team.md'), "# Team`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $root '.squad/config.json'), "{}`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $root '.squad/decisions.md'), "# Decisions`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $root '.github/agents/squad.agent.md'), "# Squad Agent`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $root 'README.md'), "# Fixture`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $root '.gitignore'), ".specrew/runtime/`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $root 'specs/001-fixture/spec.md'), "# Feature Specification: Fixture`n`n## Requirements`n`n- **FR-001**: Do the thing.`n", $utf8)
    $iter = Join-Path $root 'specs/001-fixture/iterations/001'
    [IO.File]::WriteAllText((Join-Path $iter 'plan.md'), "# Iteration Plan: 001`n`n**Status**: retro`n`n## Tasks`n`n| Task | Requirement | Title | Story | Effort |`n| ---- | ----------- | ----- | ----- | ------ |`n| T-001 | FR-001 | Do the thing | S-1 | 2 |`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $iter 'tasks.md'), "# Tasks`n`n- [x] T-001 Do the thing`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $iter 'tasks-progress.yml'), "feature: 001-fixture`niteration: `"001`"`ntasks:`n  T-001:`n    title: Do the thing`n    status: done`n    started_at: `"2026-09-10T10:00:00Z`"`n    completed_at: `"2026-09-10T11:00:00Z`"`n    blocked_reason: `"`"`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $iter 'state.md'), "# Iteration State: 001`n`n**Schema**: v2`n**Current Phase**: retro`n**Iteration Status**: retro`n**Last Completed Task**: T-001`n**Tasks Remaining**: 0`n**In Progress**: none`n**Baseline Ref**: abc1234`n**Updated**: 2026-09-10T12:00:00Z`n`n## Execution Summary`n`nDone.`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $iter 'review.md'), "# Review: Iteration 001`n`n**Overall Verdict**: accepted`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $iter 'retro.md'), "# Retro: Iteration 001`n`nWhat went well.`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $iter 'dashboard.md'), "# Dashboard`n`nCaptured At: arrival`n", $utf8)
    # No closed-iterations entry at arrival: the closeout approval's capture writes it (202 T031, B4F-146).
    $null = & git -C $root init -q -b 001-fixture 2>&1
    $null = & git -C $root config user.email 'fixture@specrew.local' 2>&1
    $null = & git -C $root config user.name 'Fixture' 2>&1
    $null = & git -C $root add -A 2>&1
    $null = & git -C $root commit -q -m 'closed iteration 001' 2>&1
    $head = (@(& git -C $root rev-parse HEAD 2>&1))[0].ToString().Trim()
    $ctx = [ordered]@{
        schema = 'v2'
        feature_path = (Join-Path $root 'specs/001-fixture')
        session_state = [ordered]@{ active = $true; boundary_type = 'iteration-closeout'; feature_ref = '001-fixture'; iteration_number = '001'; auth_commit_hash = $head; recorded_at = '2026-09-10T12:30:00Z' }
        boundary_enforcement = [ordered]@{ enabled = $true; last_authorized_boundary = 'retro'; pending_next_boundary = 'iteration-closeout'; verdict_history = @(); bypass_history = @() }
    }
    [IO.File]::WriteAllText((Join-Path $root '.specrew/start-context.json'), ($ctx | ConvertTo-Json -Depth 8), $utf8)
    $null = & git -C $root add -A 2>&1
    $null = & git -C $root commit -q -m 'cursor at iteration-closeout' 2>&1
    return $root
}
function Read-Enforcement { param([string]$Root) return (Get-Content -LiteralPath (Join-Path $Root '.specrew/start-context.json') -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 12).boundary_enforcement }
function Read-RefusedIterations {
    param([string]$Root)
    $p = Join-Path $Root '.specrew/runtime/handover-journal.jsonl'
    if (-not (Test-Path -LiteralPath $p)) { return @() }
    return @(Get-Content -LiteralPath $p -Encoding UTF8 | Where-Object { $_ -match 'crossing-not-minted-owed-artifacts-absent' } | ForEach-Object { [string](($_ | ConvertFrom-Json).iteration) })
}
function Read-PlanStop { param([string]$Root) $p = Join-Path $Root '.specrew/runtime/pending-verdict-stop.md'; if (Test-Path -LiteralPath $p) { return [IO.File]::ReadAllText($p) }; return '' }
function ConvertTo-FlatText {
    # PowerShell prints an error inside the width of its console and cuts a long line, each further piece behind a '|'.
    # The width differs by system (80 columns on Linux without a terminal), so a message is read here as one line.
    param([AllowEmptyString()][string]$Text)
    $plain = [regex]::Replace($Text, '\x1b\[[0-9;]*m', '')
    return [regex]::Replace([regex]::Replace($plain, '\r?\n\s*\|\s?', ' '), '\s+', ' ')
}
function Invoke-PlanSync {
    # -Iteration '' leaves the number out, as the sync-plan command does.
    param([string]$Root, [string]$Iteration = '002', [string]$Boundary = 'plan')
    $head = (@(& git -C $Root rev-parse HEAD 2>&1))[0].ToString().Trim()
    $number = @(if ($Iteration) { '-IterationNumber'; $Iteration })
    $out = (& pwsh -NoProfile -ExecutionPolicy Bypass -File $syncWrapper -ProjectPath $Root -BoundaryType $Boundary -FeatureRef 001-fixture @number -AuthCommitHash $head 2>&1 | ForEach-Object { [string]$_ }) -join "`n"
    return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = $out; Flat = (ConvertTo-FlatText -Text $out) }
}
function Read-SessionIteration { param([string]$Root) return [string](Get-Content -LiteralPath (Join-Path $Root '.specrew/start-context.json') -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 12).session_state.iteration_number }
function Get-IterationBytes {
    # Every file of one iteration folder by its content, to show that a sync left the folder alone.
    param([string]$Root, [string]$Iteration)
    $folder = Join-Path $Root ('specs/001-fixture/iterations/' + $Iteration)
    return (@(Get-ChildItem -LiteralPath $folder -Recurse -File | Sort-Object FullName | ForEach-Object { $_.Name + '=' + (Get-FileHash -LiteralPath $_.FullName).Hash }) -join ';')
}
function Copy-FixtureRepo {
    # A project that was built once, for another case: its stored absolute paths are moved to the copy.
    param([string]$Root)
    $copy = Join-Path ([IO.Path]::GetTempPath()) ('psti-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
    Copy-Item -LiteralPath $Root -Destination $copy -Recurse -Force
    $context = Join-Path $copy '.specrew/start-context.json'
    $quote = { param([string]$Path) (ConvertTo-Json -InputObject $Path -Compress).Trim('"') }
    $text = [IO.File]::ReadAllText($context).Replace((& $quote $Root), (& $quote $copy))
    if ($text.Contains((Split-Path -Leaf $Root))) { throw 'the copied project still names the one it was copied from' }
    [IO.File]::WriteAllText($context, $text, [Text.UTF8Encoding]::new($false))
    $null = & git -C $copy add -A 2>&1; $null = & git -C $copy commit -q -m 'copied for a case' 2>&1
    return $copy
}
function Approve-FixtureBoundary {
    param([string]$Root, [string]$From, [string]$To)
    $cite = New-SpecrewCitedVerdictTurn -Text ('approved for ' + $To) -ProjectRoot $Root
    $null = Add-SpecrewBoundaryAuthorization -ProjectRoot $Root -CurrentBoundary $From -AuthorizedBoundary $To -AuthorizingHuman 'Fixture Human' -VerdictText ('approved for ' + $To) -EvidenceSource 'hook-captured-from-transcript' @cite 2>$null
    $null = & git -C $Root add -A 2>&1; $null = & git -C $Root commit -q -m ($To + ' authorized') 2>&1
}
function Invoke-Scaffold002 {
    param([string]$Root)
    $out = (& pwsh -NoProfile -ExecutionPolicy Bypass -File $scaffolder -SpecPath (Join-Path $Root 'specs/001-fixture/spec.md') -IterationNumber 002 2>&1 | ForEach-Object { [string]$_ }) -join "`n"
    if ($LASTEXITCODE -ne 0) { Write-Host ('  scaffold output: ' + $out) }
    Assert-True ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath (Join-Path $Root 'specs/001-fixture/iterations/002/plan.md'))) 'scaffold-iteration-plan.ps1 wrote 002/plan.md'
    $null = & git -C $Root add -A 2>&1
    $null = & git -C $Root commit -q -m 'scaffold 002' 2>&1
}

$roots = New-Object System.Collections.Generic.List[string]
try {
    # ============ (a) the product's own order: verdict, scaffold, plan sync ============================
    Write-Host '  --- (a) 001 closed by its verdict, 002 scaffolded through the scaffolder, then the plan sync for 002 ---'
    $rootA = New-ClosedFirstIterationRepo; $roots.Add($rootA) | Out-Null
    $cite = New-SpecrewCitedVerdictTurn -Text 'approved for iteration-closeout'
    $verdictA = Add-SpecrewBoundaryAuthorization -ProjectRoot $rootA -CurrentBoundary 'retro' -AuthorizedBoundary 'iteration-closeout' -AuthorizingHuman 'Fixture Human' -VerdictText 'approved for iteration-closeout' -EvidenceSource 'hook-captured-from-transcript' @cite 2>$null
    Assert-True ($null -ne $verdictA -and [string]$verdictA.AuthorizedBoundary -ceq 'iteration-closeout') '(a) the closeout verdict is recorded'
    Assert-True (Test-SpecrewIterationSealed -IterationDirectory (Join-Path $rootA 'specs/001-fixture/iterations/001')) '(a) and 001 is sealed by it'
    $refusedAtVerdictA = @(Read-RefusedIterations -Root $rootA)
    Assert-True ($refusedAtVerdictA.Count -eq 1 -and $refusedAtVerdictA[0] -eq '002') ('(a) the rebind at authorization refuses naming 002 - the correct target, plan.md not yet scaffolded (named: {0})' -f ($refusedAtVerdictA -join ','))
    Assert-True ($null -eq (Read-Enforcement -Root $rootA).pending_crossing) '(a) so no crossing is open yet'
    $null = & git -C $rootA add -A 2>&1; $null = & git -C $rootA commit -q -m 'closeout authorized' 2>&1
    Invoke-Scaffold002 -Root $rootA
    $syncA = Invoke-PlanSync -Root $rootA
    if ($syncA.ExitCode -ne 0) { Write-Host ('  sync output: ' + $syncA.Output) }
    Assert-True ($syncA.ExitCode -eq 0) '(a) the plan sync for 002 exits 0'
    Assert-True ($syncA.Output -match 'iteration_number\s*[:=]\s*"?002' -or ((Get-Content -LiteralPath (Join-Path $rootA '.specrew/start-context.json') -Raw) -match '"iteration_number":\s*"002"')) '(a) the record says 002'
    Assert-True ($syncA.Output -notmatch 'iteration 003') '(a) and the same invocation does NOT ask for iteration 003'
    $refusedA = @(Read-RefusedIterations -Root $rootA)
    Assert-True (@($refusedA | Where-Object { $_ -eq '003' }).Count -eq 0) ('(a) the journal carries no refusal naming 003 (refusals: {0})' -f ($refusedA -join ','))
    $crossingA = (Read-Enforcement -Root $rootA).pending_crossing
    Assert-True ($null -ne $crossingA -and [string]$crossingA.from_boundary -eq 'iteration-closeout' -and [string]$crossingA.to_boundary -eq 'plan') '(a) the crossing for 002 is MINTED: iteration-closeout -> plan'
    Assert-True ($null -ne $crossingA -and [string]$crossingA.working_boundary -eq 'plan') '(a) with the working boundary at plan'
    # Feature 207 iteration 003 T011 (FR-082): the plan approval shows what the plan says about a release.
    Assert-True ((Read-PlanStop -Root $rootA).Contains("Before a release line (include it verbatim in the packet's What Needs Your Review): Iteration 002 is before a release: ")) '(a) the plan stop says that iteration 002 is before a release, as its plan does'
    # R2 (PRED-BETA4-029), the reviewer's product-order probe on this very fixture: closeout 001 -> scaffold 002
    # -> plan sync 002 -> readiness. The ledger's last authorization is 001's iteration-closeout, which sorts
    # after before-implement; readiness for 002 must not borrow it.
    $readinessA = (& pwsh -NoProfile -File (Join-Path $moduleTree 'extensions/specrew-speckit/scripts/readiness-verdict.ps1') -ProjectPath $rootA -AsJson 2>&1 | ForEach-Object { [string]$_ }) -join "`n"
    $readinessObj = $null; try { $readinessObj = $readinessA | ConvertFrom-Json } catch { $readinessObj = $null }
    Assert-True ($null -ne $readinessObj -and -not [bool]$readinessObj.authorized -and [string]$readinessObj.last_authorized_boundary -eq 'iteration-closeout') ('(a) R2: readiness after the next iteration''s plan sync is BLOCKED - 001''s closeout is not 002''s implementation approval (got: {0})' -f ($readinessA -replace '\s+', ' ').Substring(0, [Math]::Min(160, ($readinessA -replace '\s+', ' ').Length)))

    # ============ (b) the router-skill shape: scaffold, verdict, plan sync ============================
    Write-Host '  --- (b) the router-skill shape: 002 scaffolded BEFORE the closeout verdict, then the plan sync for 002 ---'
    $rootB = New-ClosedFirstIterationRepo; $roots.Add($rootB) | Out-Null
    Invoke-Scaffold002 -Root $rootB
    $planB = Join-Path $rootB 'specs/001-fixture/iterations/002/plan.md'
    [IO.File]::WriteAllText($planB, [IO.File]::ReadAllText($planB).Replace('**Before a Release**: yes', '**Before a Release**: no'), [Text.UTF8Encoding]::new($false))
    $null = & git -C $rootB add -A 2>&1; $null = & git -C $rootB commit -q -m 'plan: not before a release' 2>&1
    $cite = New-SpecrewCitedVerdictTurn -Text 'approved for iteration-closeout'
    $verdictB = Add-SpecrewBoundaryAuthorization -ProjectRoot $rootB -CurrentBoundary 'retro' -AuthorizedBoundary 'iteration-closeout' -AuthorizingHuman 'Fixture Human' -VerdictText 'approved for iteration-closeout' -EvidenceSource 'hook-captured-from-transcript' @cite 2>$null
    Assert-True ($null -ne $verdictB) '(b) the closeout verdict is recorded'
    $crossingB0 = (Read-Enforcement -Root $rootB).pending_crossing
    # Feature 207 E201: the rebind used to keep the closed crossing's working boundary (iteration-closeout) and its commit;
    # every later approval then carried them, and the ratchet read the closeout as waiting. The crossing it mints names its
    # own to-boundary as the working boundary, as the sync does, at the approval's own commit.
    $headB0 = (@(& git -C $rootB rev-parse HEAD 2>&1))[0].ToString().Trim()
    Assert-True ($null -ne $crossingB0 -and [string]$crossingB0.to_boundary -eq 'plan' -and [string]$crossingB0.working_boundary -eq 'plan') ('(b) the rebind at authorization MINTS iteration-closeout -> plan (002/plan.md exists) with the working boundary plan (got: {0})' -f $(if ($null -ne $crossingB0) { [string]$crossingB0.working_boundary } else { 'none' }))
    Assert-True ($null -ne $crossingB0 -and [string]$crossingB0.boundary_commit_hash -eq $headB0) '(b) at the approval''s own commit'
    Assert-True (@(Read-RefusedIterations -Root $rootB).Count -eq 0) '(b) and refuses nothing'
    $null = & git -C $rootB add -A 2>&1; $null = & git -C $rootB commit -q -m 'closeout authorized' 2>&1
    $syncB = Invoke-PlanSync -Root $rootB
    if ($syncB.ExitCode -ne 0) { Write-Host ('  sync output: ' + $syncB.Output) }
    Assert-True ($syncB.ExitCode -eq 0) '(b) the plan sync for 002 exits 0'
    Assert-True ($syncB.Output -notmatch 'iteration 003') '(b) and does NOT ask for iteration 003'
    $refusedB = @(Read-RefusedIterations -Root $rootB)
    Assert-True (@($refusedB | Where-Object { $_ -eq '003' }).Count -eq 0) ('(b) the journal carries no refusal naming 003 (refusals: {0})' -f ($refusedB -join ','))
    $crossingB = (Read-Enforcement -Root $rootB).pending_crossing
    Assert-True ($null -ne $crossingB -and [string]$crossingB.from_boundary -eq 'iteration-closeout' -and [string]$crossingB.to_boundary -eq 'plan') '(b) the crossing the verdict opened SURVIVES the sync - the sync did not overwrite it with null'
    Assert-True ($null -ne $crossingB -and [string]$crossingB.working_boundary -eq 'plan') '(b) and now carries the working boundary plan'
    Assert-True ((Read-PlanStop -Root $rootB).Contains('Iteration 002 is not before a release: ')) '(b) the plan stop says that iteration 002 is not before a release, as its plan does'

    # ============ (c) E201: a project already holding beta43's stale crossing ===========================
    # The downstream shape: the closeout approval's rebind left the crossing at working boundary iteration-closeout, at the
    # closed iteration's commit, and the plan and tasks approvals carried it. Every sync was then refused as a waiting
    # closeout. The sync must repair it: re-mint at HEAD, record the session's real iteration, journal the repair, and add
    # or remove no approval.
    Write-Host '  --- (c) E201: a stale crossing carried past two approvals of the next iteration, then the next sync ---'
    $rootC = New-ClosedFirstIterationRepo; $roots.Add($rootC) | Out-Null
    Invoke-Scaffold002 -Root $rootC
    # The closed iteration has its hardening gate, as a real one does, so the tasks approval's rebind can carry the
    # crossing (it checks the owed gate in the session's iteration, which still names 001).
    New-Item -ItemType Directory -Force -Path (Join-Path $rootC 'specs/001-fixture/iterations/001/quality') | Out-Null
    [IO.File]::WriteAllText((Join-Path $rootC 'specs/001-fixture/iterations/001/quality/hardening-gate.md'), "# Hardening Gate: 001`n", [Text.UTF8Encoding]::new($false))
    $null = & git -C $rootC add -A 2>&1; $null = & git -C $rootC commit -q -m 'hardening gate 001' 2>&1
    $oldHeadC = (@(& git -C $rootC rev-parse HEAD 2>&1))[0].ToString().Trim()
    $citeC = New-SpecrewCitedVerdictTurn -Text 'approved for iteration-closeout' -ProjectRoot $rootC
    $null = Add-SpecrewBoundaryAuthorization -ProjectRoot $rootC -CurrentBoundary 'retro' -AuthorizedBoundary 'iteration-closeout' -AuthorizingHuman 'Fixture Human' -VerdictText 'approved for iteration-closeout' -EvidenceSource 'hook-captured-from-transcript' @citeC 2>$null
    # Put beta43's shape in place (a no-op before the fix, which minted exactly this).
    $ctxPathC = Join-Path $rootC '.specrew/start-context.json'
    $ctxC = Get-Content -LiteralPath $ctxPathC -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 32
    $pcC = $ctxC['boundary_enforcement']['pending_crossing']
    Assert-True ($null -ne $pcC -and [string]$pcC['to_boundary'] -eq 'plan') '(c) the closeout verdict opened iteration-closeout -> plan'
    $staleArgs = @{ FromBoundary = [string]$pcC['from_boundary']; ToBoundary = [string]$pcC['to_boundary']; WorkingBoundary = 'iteration-closeout'; BoundaryCommitHash = $oldHeadC; ArtifactStateId = (Get-SpecrewGitArtifactStateId -ProjectRoot $rootC -BoundaryCommitHash $oldHeadC); RecordedAt = [string]$pcC['recorded_at']; Owner = [string]$pcC['owner'] }
    $staleArgs += Get-SpecrewCrossingIdentityFeatureArgs -Map $pcC
    $staleC = New-SpecrewBoundaryCrossingIdentity @staleArgs
    $ctxC['boundary_enforcement']['pending_crossing'] = $staleC
    [IO.File]::WriteAllText($ctxPathC, ($ctxC | ConvertTo-Json -Depth 32), [Text.UTF8Encoding]::new($false))
    $null = & git -C $rootC add -A 2>&1; $null = & git -C $rootC commit -q -m 'closeout authorized (stale crossing)' 2>&1
    $citeP = New-SpecrewCitedVerdictTurn -Text 'approved for plan' -ProjectRoot $rootC
    $null = Add-SpecrewBoundaryAuthorization -ProjectRoot $rootC -CurrentBoundary 'iteration-closeout' -AuthorizedBoundary 'plan' -AuthorizingHuman 'Fixture Human' -VerdictText 'approved for plan' -EvidenceSource 'hook-captured-from-transcript' @citeP 2>$null
    $null = & git -C $rootC add -A 2>&1; $null = & git -C $rootC commit -q -m 'plan authorized' 2>&1
    $citeT = New-SpecrewCitedVerdictTurn -Text 'approved for tasks' -ProjectRoot $rootC
    $null = Add-SpecrewBoundaryAuthorization -ProjectRoot $rootC -CurrentBoundary 'plan' -AuthorizedBoundary 'tasks' -AuthorizingHuman 'Fixture Human' -VerdictText 'approved for tasks' -EvidenceSource 'hook-captured-from-transcript' @citeT 2>$null
    $null = & git -C $rootC add -A 2>&1; $null = & git -C $rootC commit -q -m 'tasks authorized' 2>&1
    $enfC = Read-Enforcement -Root $rootC
    Assert-True ([string]$enfC.last_authorized_boundary -eq 'tasks') ('(c) the ledger holds the plan and tasks approvals (cursor: {0})' -f [string]$enfC.last_authorized_boundary)
    $approvalsC = @($enfC.verdict_history).Count
    # 002's own hardening gate, which the before-implement crossing owes in the iteration the work is in.
    New-Item -ItemType Directory -Force -Path (Join-Path $rootC 'specs/001-fixture/iterations/002/quality') | Out-Null
    [IO.File]::WriteAllText((Join-Path $rootC 'specs/001-fixture/iterations/002/quality/hardening-gate.md'), "# Hardening Gate: 002`n", [Text.UTF8Encoding]::new($false))
    $null = & git -C $rootC add -A 2>&1; $null = & git -C $rootC commit -q -m 'hardening gate 002' 2>&1
    $unC = Get-SpecrewUnreconciledBoundary -ProjectRoot $rootC
    Assert-True ($null -eq $unC) ('(c) the carried closeout is stale, not waiting (got: {0})' -f $(if ($null -ne $unC) { $unC | ConvertTo-Json -Compress } else { 'none' }))
    $headC = (@(& git -C $rootC rev-parse HEAD 2>&1))[0].ToString().Trim()
    $syncC = (& pwsh -NoProfile -ExecutionPolicy Bypass -File $syncWrapper -ProjectPath $rootC -BoundaryType before-implement -FeatureRef 001-fixture -AuthCommitHash $headC 2>&1 | ForEach-Object { [string]$_ }) -join "`n"
    $syncCode = $LASTEXITCODE
    if ($syncCode -ne 0) { Write-Host ('  sync output: ' + $syncC) }
    Assert-True ($syncCode -eq 0) '(c) the next sync (before-implement) is not refused as a waiting closeout'
    $afterC = Get-Content -LiteralPath $ctxPathC -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 32
    Assert-True ([string]$afterC.session_state.boundary_type -eq 'before-implement' -and [string]$afterC.session_state.iteration_number -eq '002') ('(c) the session now names before-implement in iteration 002 (got: {0} / {1})' -f [string]$afterC.session_state.boundary_type, [string]$afterC.session_state.iteration_number)
    $pcAfter = $afterC.boundary_enforcement.pending_crossing
    Assert-True ($null -ne $pcAfter -and [string]$pcAfter.working_boundary -eq 'before-implement' -and [string]$pcAfter.boundary_commit_hash -eq $headC) ('(c) the crossing is re-minted at HEAD for before-implement (got: {0} at {1})' -f $(if ($null -ne $pcAfter) { [string]$pcAfter.working_boundary } else { 'none' }), $(if ($null -ne $pcAfter) { [string]$pcAfter.boundary_commit_hash } else { '' }))
    Assert-True (@($afterC.boundary_enforcement.verdict_history).Count -eq $approvalsC) '(c) and the sync added or removed no approval'
    $journalC = Join-Path $rootC '.specrew/runtime/handover-journal.jsonl'
    $repairs = @(if (Test-Path -LiteralPath $journalC) { Get-Content -LiteralPath $journalC -Encoding UTF8 | Where-Object { $_ -match 'stale-pending-crossing-repaired' } | ForEach-Object { $_ | ConvertFrom-Json } })
    $plainLine = 'Specrew repaired an out-of-date step record. It still pointed at ''iteration-closeout'' (commit {0})' -f $oldHeadC.Substring(0, 9)
    Assert-True ($syncC.Contains($plainLine) -and $syncC.Contains(('It now points at ''before-implement'' in iteration 002 (commit {0})' -f $headC.Substring(0, 9)))) '(c) the sync''s own output tells the human, in plain words, that the record was repaired, naming the old and new commits'
    Assert-True ($repairs.Count -eq 1 -and [string]$repairs[0].old_working_boundary -eq 'iteration-closeout' -and [string]$repairs[0].old_boundary_commit_hash -eq $oldHeadC -and [string]$repairs[0].new_boundary_commit_hash -eq $headC) ('(c) the repair is journaled once, naming the old and new crossing (entries: {0})' -f $repairs.Count)

    # ============ (d) E213: the downstream shape one approval later =====================================
    # Round 10's finding-19c9a53186ac28cb: the stale reading rests on a commit the agent can write, so under it the ratchet
    # opens only the step after the newest human-approved arrival. The downstream project's real state (read by the reviewer
    # session, carried here as a shape): before-implement approved in the new iteration, and the crossing before-implement ->
    # review-signoff still naming working boundary iteration-closeout at the closed iteration's commit. The review-signoff
    # sync goes through and the human's typed approval of it lands; a sync past it is refused with the waiting-step message.
    Write-Host '  --- (d) E213: the stale crossing one approval later, then syncs past and to review-signoff ---'
    $null = & git -C $rootC add -A 2>&1; $null = & git -C $rootC commit -q -m 'before-implement synced' 2>&1
    $citeBI = New-SpecrewCitedVerdictTurn -Text 'approved for before-implement' -ProjectRoot $rootC
    $null = Add-SpecrewBoundaryAuthorization -ProjectRoot $rootC -CurrentBoundary 'tasks' -AuthorizedBoundary 'before-implement' -AuthorizingHuman 'Fixture Human' -VerdictText 'approved for before-implement' -EvidenceSource 'hook-captured-from-transcript' @citeBI 2>$null
    $null = & git -C $rootC add -A 2>&1; $null = & git -C $rootC commit -q -m 'before-implement authorized' 2>&1
    Assert-True ([string](Read-Enforcement -Root $rootC).last_authorized_boundary -eq 'before-implement') '(d) the ledger holds the before-implement approval'
    $ctxD = Get-Content -LiteralPath $ctxPathC -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 32
    $pcD = $ctxD['boundary_enforcement']['pending_crossing']
    $basisD = if ($null -ne $pcD) { $pcD } else { $pcC }
    $staleArgsD = @{ FromBoundary = 'before-implement'; ToBoundary = 'review-signoff'; WorkingBoundary = 'iteration-closeout'; BoundaryCommitHash = $oldHeadC; ArtifactStateId = (Get-SpecrewGitArtifactStateId -ProjectRoot $rootC -BoundaryCommitHash $oldHeadC); RecordedAt = [string]$basisD['recorded_at']; Owner = [string]$basisD['owner'] }
    $staleArgsD += Get-SpecrewCrossingIdentityFeatureArgs -Map $basisD
    $ctxD['boundary_enforcement']['pending_crossing'] = New-SpecrewBoundaryCrossingIdentity @staleArgsD
    $ctxD['session_state']['boundary_type'] = 'iteration-closeout'
    $ctxD['session_state']['auth_commit_hash'] = $oldHeadC
    [IO.File]::WriteAllText($ctxPathC, ($ctxD | ConvertTo-Json -Depth 32), [Text.UTF8Encoding]::new($false))
    $null = & git -C $rootC add -A 2>&1; $null = & git -C $rootC commit -q -m 'the downstream stale shape' 2>&1
    $unD = Get-SpecrewUnreconciledBoundary -ProjectRoot $rootC
    Assert-True ($null -eq $unD) ('(d) the carried closeout still reads stale, not waiting (got: {0})' -f $(if ($null -ne $unD) { $unD | ConvertTo-Json -Compress } else { 'none' }))
    # The review-signoff stage's own evidence, as a real iteration has it before its sign-off.
    [IO.File]::WriteAllText((Join-Path $rootC 'specs/001-fixture/iterations/002/review.md'), "# Review: 002`n", [Text.UTF8Encoding]::new($false))
    [IO.File]::WriteAllText((Join-Path $rootC 'specs/001-fixture/iterations/002/state.md'), "# State: 002`n`n**Current Phase**: before-implement`n**Iteration Status**: in-progress`n**Last Completed Task**: T001`n**Tasks Remaining**: none`n**In Progress**: none`n", [Text.UTF8Encoding]::new($false))
    $null = & git -C $rootC add -A 2>&1; $null = & git -C $rootC commit -q -m 'review 002' 2>&1
    # Each sync past review-signoff runs in its own copy of the project, so nothing it might write reaches the path below.
    foreach ($skip in 'retro', 'iteration-closeout') {
        $probe = Join-Path ([IO.Path]::GetTempPath()) ('psti-probe-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); $roots.Add($probe) | Out-Null
        Copy-Item -LiteralPath $rootC -Destination $probe -Recurse -Force
        $headD = (@(& git -C $probe rev-parse HEAD 2>&1))[0].ToString().Trim()
        $skipOut = (& pwsh -NoProfile -ExecutionPolicy Bypass -File $syncWrapper -ProjectPath $probe -BoundaryType $skip -FeatureRef 001-fixture -AuthCommitHash $headD 2>&1 | ForEach-Object { [string]$_ }) -join "`n"
        $skipCode = $LASTEXITCODE
        $skipOut = ConvertTo-FlatText -Text $skipOut
        Assert-True ($skipCode -ne 0 -and $skipOut.Contains("the earlier 'review-signoff' step is still waiting for your approval")) ('(d) a {0} sync is refused with the waiting-step message naming review-signoff (exit {1}): {2}' -f $skip, $skipCode, $(if ($skipCode -ne 0 -and $skipOut.Contains('still waiting')) { '' } else { $skipOut.Substring(0, [Math]::Min(400, $skipOut.Length)) }))
    }
    # A completed, clean review round of this tree, as the human's review round leaves it (the sign-off gate reads it).
    $seed = Join-Path ([IO.Path]::GetTempPath()) ('psti-seed-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.ps1'); $roots.Add($seed) | Out-Null
    [IO.File]::WriteAllText($seed, @'
param([string]$RepoRoot, [string]$Root)
$ErrorActionPreference = 'Stop'
. (Join-Path $RepoRoot 'scripts/internal/continuous-co-review/_load.ps1')
$store = Join-Path $Root '.specrew/review/authority'
$campaign = Get-ReviewCampaignIdForIteration -FeatureId '001-fixture' -IterationNumber '002'
$digest = [string](Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $Root).tree_id
$result = [pscustomobject][ordered]@{
    schema_version = '1.0'; campaign_id = $campaign; run_id = 'run-e213-clean'; target_digest = $digest; harness_id = 'fixture'
    completion = 'complete'; verdict = 'pass'; runtime_outcome = 'completed'; termination_verified = $true; containment = 'verified'
    currentness = 'current'; validation = 'valid'; can_approve_current = $true; failure_reason = $null; summary = 'clean'; findings = @()
    started_at = '2026-12-24T00:00:00Z'; ended_at = '2026-12-24T00:01:00Z'; duration_ms = 60000
}
Request-ReviewAuthorityClaim -StoreRoot $store -CampaignId $campaign -RunId 'run-e213-clean' -TargetLineage 'lin-001-fixture' -ObservedAt '2026-12-24T00:00:00Z' | Out-Null
Publish-ReviewRunResultFact -StoreRoot $store -CampaignId $campaign -RunId 'run-e213-clean' -Fact $result | Out-Null
Complete-ReviewAuthorityClaim -StoreRoot $store -CampaignId $campaign -RunId 'run-e213-clean' -TargetLineage 'lin-001-fixture' -Disposition released -ObservedAt '2026-12-24T00:01:00Z' | Out-Null
'@, [Text.UTF8Encoding]::new($false))
    $seedOut = & pwsh -NoProfile -NonInteractive -File $seed -RepoRoot $repoRoot -Root $rootC 2>&1
    if ($LASTEXITCODE -ne 0) { Write-Host ('  seed output: ' + ($seedOut -join ' ')) }
    $headD = (@(& git -C $rootC rev-parse HEAD 2>&1))[0].ToString().Trim()
    $syncD = (& pwsh -NoProfile -ExecutionPolicy Bypass -File $syncWrapper -ProjectPath $rootC -BoundaryType review-signoff -FeatureRef 001-fixture -AuthCommitHash $headD 2>&1 | ForEach-Object { [string]$_ }) -join "`n"
    $syncDCode = $LASTEXITCODE
    if ($syncDCode -ne 0) { Write-Host ('  sync output: ' + $syncD) }
    Assert-True ($syncDCode -eq 0) '(d) the review-signoff sync goes through: neither the stale working boundary nor its commit blocks it'
    $null = & git -C $rootC add -A 2>&1; $null = & git -C $rootC commit -q -m 'review-signoff synced' 2>&1
    $citeRS = New-SpecrewCitedVerdictTurn -Text 'approved for review-signoff' -ProjectRoot $rootC
    $landed = Add-SpecrewBoundaryAuthorization -ProjectRoot $rootC -CurrentBoundary 'before-implement' -AuthorizedBoundary 'review-signoff' -AuthorizingHuman 'Fixture Human' -VerdictText 'approved for review-signoff' -EvidenceSource 'hook-captured-from-transcript' @citeRS 2>$null
    $enfD = Read-Enforcement -Root $rootC
    Assert-True ($null -ne $landed -and [string]$enfD.last_authorized_boundary -eq 'review-signoff') ('(d) the human''s typed review-signoff approval lands (cursor: {0})' -f [string]$enfD.last_authorized_boundary)
    Assert-True ($null -eq (Get-SpecrewUnreconciledBoundary -ProjectRoot $rootC)) '(d) and nothing is left waiting'

    # ============ (e) feature 207 iteration 003 T034 (FR-115): the number left out =====================
    # Seen on a downstream project: the plan command gives no number, so the sync for 002 read the copies of the iteration
    # its session still named, the closed 001, and refused. One sync works in one iteration: the one given, else the
    # newest folder.
    Write-Host '  --- (e) the number left out: the sync works in the newest iteration, in every one of its steps ---'
    # 001 closed by its approval, built once; most cases below work in a copy of it.
    $closedFirst = New-ClosedFirstIterationRepo; $roots.Add($closedFirst) | Out-Null
    Approve-FixtureBoundary -Root $closedFirst -From 'retro' -To 'iteration-closeout'
    $rootE = Copy-FixtureRepo -Root $closedFirst; $roots.Add($rootE) | Out-Null
    Invoke-Scaffold002 -Root $rootE
    $closedE = Get-IterationBytes -Root $rootE -Iteration '001'
    Assert-True ((Read-SessionIteration -Root $rootE) -eq '001') '(e) before the sync the session still names the closed 001'
    # A later step: 002's plan was approved on the crossing the closeout approval opened, so the session names 001 still.
    $rootE2 = New-ClosedFirstIterationRepo; $roots.Add($rootE2) | Out-Null
    Invoke-Scaffold002 -Root $rootE2
    Approve-FixtureBoundary -Root $rootE2 -From 'retro' -To 'iteration-closeout'
    Approve-FixtureBoundary -Root $rootE2 -From 'iteration-closeout' -To 'plan'
    [IO.File]::WriteAllText((Join-Path $rootE2 'specs/001-fixture/iterations/002/tasks.md'), "# Tasks`n`n- [ ] T-001 Do the thing`n", [Text.UTF8Encoding]::new($false))
    [IO.File]::WriteAllText((Join-Path $rootE2 'specs/001-fixture/tasks.md'), "# Tasks`n`n- [ ] T-001 Do the thing`n", [Text.UTF8Encoding]::new($false))
    $null = & git -C $rootE2 add -A 2>&1; $null = & git -C $rootE2 commit -q -m 'tasks 002' 2>&1
    Assert-True ([string](Read-Enforcement -Root $rootE2).last_authorized_boundary -eq 'plan' -and (Read-SessionIteration -Root $rootE2) -eq '001') '(e2) the plan of 002 is approved and the session still names 001'
    $closedE2 = Get-IterationBytes -Root $rootE2 -Iteration '001'
    # A feature's first iteration: the same with the number and without it.
    $rootE3 = New-ClosedFirstIterationRepo; $roots.Add($rootE3) | Out-Null
    $iterE3 = Join-Path $rootE3 'specs/001-fixture/iterations/001'
    foreach ($name in 'review.md', 'retro.md', 'dashboard.md', 'tasks.md', 'tasks-progress.yml') { [IO.File]::Delete((Join-Path $iterE3 $name)) }
    foreach ($name in 'plan.md', 'state.md') {
        $pathE3 = Join-Path $iterE3 $name
        $textE3 = [IO.File]::ReadAllText($pathE3).Replace('**Status**: retro', '**Status**: planning').Replace('**Current Phase**: retro', '**Current Phase**: plan').Replace('**Iteration Status**: retro', '**Iteration Status**: planning').Replace('**Last Completed Task**: T-001', '**Last Completed Task**: (none)')
        [IO.File]::WriteAllText($pathE3, $textE3, [Text.UTF8Encoding]::new($false))
    }
    # No version in the config: the design-analysis gate, which a first plan also meets, is not what this case is about.
    [IO.File]::WriteAllText((Join-Path $rootE3 '.specrew/config.yml'), "project_name: fixture`nbootstrap_date: `"2026-09-01`"`n", [Text.UTF8Encoding]::new($false))
    $ctxPathE3 = Join-Path $rootE3 '.specrew/start-context.json'
    $ctxE3 = Get-Content -LiteralPath $ctxPathE3 -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 12
    $ctxE3['session_state']['boundary_type'] = 'plan'; $ctxE3['session_state']['iteration_number'] = $null
    $ctxE3['boundary_enforcement']['last_authorized_boundary'] = 'clarify'; $ctxE3['boundary_enforcement']['pending_next_boundary'] = 'plan'
    [IO.File]::WriteAllText($ctxPathE3, ($ctxE3 | ConvertTo-Json -Depth 12), [Text.UTF8Encoding]::new($false))
    $null = & git -C $rootE3 add -A 2>&1; $null = & git -C $rootE3 commit -q -m 'first iteration planned' 2>&1
    $rootE3n = Join-Path ([IO.Path]::GetTempPath()) ('psti-first-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); $roots.Add($rootE3n) | Out-Null
    Copy-Item -LiteralPath $rootE3 -Destination $rootE3n -Recurse -Force
    # A number that is given wins, also for an older iteration; the refusal names that iteration and the record's real step.
    $rootE4 = Copy-FixtureRepo -Root $rootE; $roots.Add($rootE4) | Out-Null
    $newestE4 = Get-IterationBytes -Root $rootE4 -Iteration '002'
    # The newest folder exists and has no plan.md yet: what is missing is named, and the closed iteration is not judged.
    $rootE5 = Copy-FixtureRepo -Root $closedFirst; $roots.Add($rootE5) | Out-Null
    $null = New-Item -ItemType Directory -Force -Path (Join-Path $rootE5 'specs/001-fixture/iterations/002')
    [IO.File]::WriteAllText((Join-Path $rootE5 'specs/001-fixture/iterations/002/notes.md'), "# Notes`n", [Text.UTF8Encoding]::new($false))
    $null = & git -C $rootE5 add -A 2>&1; $null = & git -C $rootE5 commit -q -m '002 without a plan' 2>&1
    $closedE5 = Get-IterationBytes -Root $rootE5 -Iteration '001'
    # No folder for the next iteration yet, so the newest one is the closed 001: the refusal must not send anyone to edit it.
    $rootE6 = Copy-FixtureRepo -Root $closedFirst; $roots.Add($rootE6) | Out-Null
    $closedE6 = Get-IterationBytes -Root $rootE6 -Iteration '001'
    # A closed iteration whose copies do not match its closeout: that is a record to repair, so each copy is still named.
    $rootE7 = Copy-FixtureRepo -Root $closedFirst; $roots.Add($rootE7) | Out-Null
    $stateE7 = Join-Path $rootE7 'specs/001-fixture/iterations/001/state.md'
    [IO.File]::WriteAllText($stateE7, [IO.File]::ReadAllText($stateE7).Replace('**Current Phase**: iteration-closeout', '**Current Phase**: retro'), [Text.UTF8Encoding]::new($false))
    $null = & git -C $rootE7 add -A 2>&1; $null = & git -C $rootE7 commit -q -m 'a copy of the closed 001 changed' 2>&1

    # The eight syncs are of eight projects, so they run side by side.
    $jobsE = @(
        @{ Name = 'E'; Root = $rootE; Iteration = ''; Boundary = 'plan' }, @{ Name = 'E2'; Root = $rootE2; Iteration = ''; Boundary = 'tasks' }
        @{ Name = 'E3'; Root = $rootE3; Iteration = ''; Boundary = 'plan' }, @{ Name = 'E3n'; Root = $rootE3n; Iteration = '001'; Boundary = 'plan' }
        @{ Name = 'E4'; Root = $rootE4; Iteration = '001'; Boundary = 'plan' }, @{ Name = 'E5'; Root = $rootE5; Iteration = ''; Boundary = 'plan' }
        @{ Name = 'E6'; Root = $rootE6; Iteration = ''; Boundary = 'plan' }, @{ Name = 'E7'; Root = $rootE7; Iteration = ''; Boundary = 'plan' })
    $flatten = ${function:ConvertTo-FlatText}.ToString(); $sync = ${function:Invoke-PlanSync}.ToString()
    $resultsE = @{}
    $jobsE | ForEach-Object -ThrottleLimit 4 -Parallel {
        $syncWrapper = $using:syncWrapper
        ${function:ConvertTo-FlatText} = $using:flatten; ${function:Invoke-PlanSync} = $using:sync
        [pscustomobject]@{ Name = $_.Name; Result = (Invoke-PlanSync -Root $_.Root -Iteration $_.Iteration -Boundary $_.Boundary) }
    } | ForEach-Object { $resultsE[$_.Name] = $_.Result }
    $syncE = $resultsE['E']; $syncE2 = $resultsE['E2']; $syncE3 = $resultsE['E3']; $syncE3n = $resultsE['E3n']; $syncE4 = $resultsE['E4']; $syncE5 = $resultsE['E5']; $syncE6 = $resultsE['E6']; $syncE7 = $resultsE['E7']
    Assert-True ($syncE.ExitCode -eq 0) ('(e1) the plan sync without a number goes through while 001 is closed (exit {0}): {1}' -f $syncE.ExitCode, $(if ($syncE.ExitCode -eq 0) { '' } else { $syncE.Flat.Substring(0, [Math]::Min(700, $syncE.Flat.Length)) }))
    Assert-True ((Read-SessionIteration -Root $rootE) -eq '002') '(e1) and the record says 002'
    Assert-True ((Get-IterationBytes -Root $rootE -Iteration '001') -ceq $closedE) '(e1) and no file of the closed 001 changed'
    Assert-True ($syncE2.ExitCode -eq 0) ('(e2) the tasks sync without a number goes through too (exit {0}): {1}' -f $syncE2.ExitCode, $(if ($syncE2.ExitCode -eq 0) { '' } else { $syncE2.Flat.Substring(0, [Math]::Min(700, $syncE2.Flat.Length)) }))
    Assert-True ((Read-SessionIteration -Root $rootE2) -eq '002' -and (Get-IterationBytes -Root $rootE2 -Iteration '001') -ceq $closedE2) '(e2) the record says 002 and no file of 001 changed'
    Assert-True ($syncE3.ExitCode -eq 0 -and $syncE3n.ExitCode -eq 0) ('(e3) a first iteration syncs without a number as with it (exits {0} and {1}): {2}' -f $syncE3.ExitCode, $syncE3n.ExitCode, $(if ($syncE3.ExitCode -eq 0) { '' } else { $syncE3.Flat.Substring(0, [Math]::Min(700, $syncE3.Flat.Length)) }))
    Assert-True ((Read-SessionIteration -Root $rootE3) -eq '001' -and (Read-SessionIteration -Root $rootE3n) -eq '001' -and (Get-IterationBytes -Root $rootE3 -Iteration '001') -ceq (Get-IterationBytes -Root $rootE3n -Iteration '001')) '(e3) both records say 001 and both leave the same files'
    Assert-True ($syncE4.ExitCode -ne 0 -and $syncE4.Flat.Contains('iteration 001 is closed, and its files stay as they are.')) ('(e4) a plan sync that names the closed 001 is judged on 001 (exit {0})' -f $syncE4.ExitCode)
    Assert-True ((Get-IterationBytes -Root $rootE4 -Iteration '002') -ceq $newestE4 -and (Read-SessionIteration -Root $rootE4) -eq '001') '(e4) and neither 002 nor the record is touched'
    Assert-True ($syncE4.Flat.Contains("Boundary sync 'plan' for iteration 001 refused")) '(e4) the heading names the iteration'
    Assert-True ($syncE4.Flat.Contains('The newest iteration is 002') -and -not $syncE4.Flat.Contains('by hand')) '(e4) the message names the newest iteration, and sends nobody to edit the closed one'
    Assert-True ($syncE5.Flat -match "plan\.md.{0,40}iteration 002") ('(e5) with no plan.md in 002 the message says that plan.md of iteration 002 is missing (exit {0}): {1}' -f $syncE5.ExitCode, $syncE5.Flat.Substring(0, [Math]::Min(900, $syncE5.Flat.Length)))
    Assert-True (-not $syncE5.Flat.Contains('for iteration 001') -and (Get-IterationBytes -Root $rootE5 -Iteration '001') -ceq $closedE5) '(e5) and the closed 001 is neither judged nor changed'
    Assert-True ($null -eq (Read-Enforcement -Root $rootE5).pending_crossing) '(e5) and no approval is asked for a plan that does not exist'
    Assert-True ($syncE6.ExitCode -ne 0 -and $syncE6.Flat.Contains('iteration 001 is closed, and its files stay as they are.') -and (Get-IterationBytes -Root $rootE6 -Iteration '001') -ceq $closedE6) ('(e6) with no folder for the next iteration the sync is refused, and the message says first that the closed 001 stays as it is (exit {0})' -f $syncE6.ExitCode)
    Assert-True ($syncE6.Flat.Contains('scaffold-iteration-plan.ps1 -SpecPath specs/001-fixture/spec.md -IterationNumber <NNN>') -and -not $syncE6.Flat.Contains('iteration 002')) '(e6) it gives the command that creates the next iteration, and invents no number'
    Assert-True (-not $syncE6.Flat.Contains('by hand') -and -not $syncE6.Flat.Contains('says Current Phase')) '(e6) and it sends nobody to edit the closed iteration'
    Assert-True ($syncE7.ExitCode -ne 0 -and $syncE7.Flat.Contains("state.md for iteration 001 says Current Phase 'retro'") -and -not $syncE7.Flat.Contains('its files stay as they are')) ('(e7) a closed iteration whose copies do not match its closeout still has each copy named (exit {0})' -f $syncE7.ExitCode)
    Assert-True ($syncE7.Flat.Contains("the last authorized boundary is 'iteration-closeout'") -and -not $syncE7.Flat.Contains("the last authorized boundary is 'plan'") -and $syncE7.Flat.Contains("compared only up to 'plan'")) '(e7) with the real last boundary of the record, and how far the copies were compared'
    Assert-True (-not $syncE7.Flat.Contains('complete only when its closeout is authorized')) '(e7) and the Iteration Status line does not ask for a closeout that is authorized'

    # ============ the check itself, both callers' shapes ==============================================
    Write-Host '  --- the check derives nothing; the constructor resolves the target from the working boundary ---'
    $owedClosed = Test-SpecrewBoundaryOwedArtifactsOnDisk -ProjectRoot $rootA -Boundary 'plan' -FromBoundary 'iteration-closeout' -FeatureRef '001-fixture' -IterationNumber '002'
    Assert-True ([string]$owedClosed.Iteration -eq '002' -and -not [bool]$owedClosed.Absent) 'handed 002 for iteration-closeout -> plan, the check looks at 002 - not 003'
    $owedMissing = Test-SpecrewBoundaryOwedArtifactsOnDisk -ProjectRoot $rootA -Boundary 'plan' -FromBoundary 'iteration-closeout' -FeatureRef '001-fixture' -IterationNumber '003'
    Assert-True ([string]$owedMissing.Iteration -eq '003' -and [bool]$owedMissing.Absent) 'handed 003, it looks at 003 and finds nothing - the value in is the value read'
}
finally {
    foreach ($r in $roots) { if (Test-Path -LiteralPath $r) { Remove-Item -LiteralPath $r -Recurse -Force -ErrorAction SilentlyContinue } }
    if ($null -ne $mutantTree -and (Test-Path -LiteralPath $mutantTree)) { Remove-Item -LiteralPath $mutantTree -Recurse -Force -ErrorAction SilentlyContinue }
    if ($null -eq $priorModulePath) { Remove-Item Env:\SPECREW_MODULE_PATH -ErrorAction SilentlyContinue } else { $env:SPECREW_MODULE_PATH = $priorModulePath }
}

if ($script:Failures -gt 0) {
    Write-Host ("plan-sync-target-iteration: {0} FAILED" -f $script:Failures)
    exit 1
}
Write-Host 'plan-sync-target-iteration: all cases passed'
exit 0
