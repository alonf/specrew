[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Feature 185 FR-011 / FR-015 / FR-004 - SC-008 / SC-011: the conformance Stop-provider DETECTION + BLOCK-request.
#
# The provider now emits a BLOCK SENTINEL (`<<<SPECREW-STOP-BLOCK>>>` + the packet directive) when a stop owes a
# boundary re-entry packet or non-boundary material-work context packet and it is absent, so the dispatcher can
# force-continue the turn (the packet renders AT the stop, not as a too-late next-turn nudge). This file tests the PROVIDER's detection + sentinel emission against
# REALISTIC fixtures (the dispatcher's per-host envelope translation is tested in dispatcher-stop-block.tests.ps1).
# Each case dispatches the real provider as a child process the way the hook dispatcher does (double-dash flags,
# cwd = the fixture root) and asserts on its stdout (Prop-145 synthetic-fixture + negative-case discipline).

function Write-Pass { param([string]$m) Write-Host "PASS: $m" -ForegroundColor Green }
function Fail { param([string]$m) Write-Host "FAIL: $m" -ForegroundColor Red; exit 1 }

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$provider = Join-Path $repoRoot 'extensions\specrew-speckit\scripts\specrew-conformance-provider.ps1'
if (-not (Test-Path -LiteralPath $provider)) { Fail "conformance provider not found at $provider" }
. (Join-Path $repoRoot 'scripts\internal\specrew-consumer-language.ps1')
# The turn-end store, for the cases that read the token the hook issues (Case 2e). The SAME resolver both
# product sides dot-source - a test that recomputed the path would be the drift the store exists to prevent.
. (Join-Path $repoRoot 'extensions\specrew-speckit\scripts\turn-end-store.ps1')

$priorModulePath = $env:SPECREW_MODULE_PATH
$env:SPECREW_MODULE_PATH = $repoRoot  # so the provider resolves ConversationCaptureAccessor + the false-positive guard

$scratch = Join-Path ([System.IO.Path]::GetTempPath()) ('specrew-conf-det-' + [guid]::NewGuid().ToString('N'))
if (Test-Path -LiteralPath $scratch) { Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction SilentlyContinue }

function New-Fixture {
    param([string]$Working, [string]$LastAuth, [bool]$Enabled = $true)
    $proj = Join-Path $scratch ([guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path (Join-Path $proj '.specrew') -Force | Out-Null
    $ss = $null
    if (-not [string]::IsNullOrWhiteSpace($Working)) {
        $ss = [ordered]@{ active = $true; boundary_type = $Working; feature_ref = '050-host-neutral-gate'; iteration_number = '001'; recorded_at = '2026-06-20T00:00:00Z' }
    }
    $ctx = [ordered]@{
        schema               = 'v2'
        feature_path         = (Join-Path $proj 'specs\050-host-neutral-gate')
        session_state        = $ss
        boundary_enforcement = [ordered]@{ enabled = $Enabled; last_authorized_boundary = $LastAuth; pending_next_boundary = $null; verdict_history = @(); bypass_history = @() }
    }
    [System.IO.File]::WriteAllText((Join-Path $proj '.specrew\start-context.json'), ($ctx | ConvertTo-Json -Depth 12), [System.Text.UTF8Encoding]::new($false))
    $null = & git -C $proj init --quiet
    if ($LASTEXITCODE -ne 0) { throw 'fixture git init failed' }
    $null = & git -C $proj config core.autocrlf false
    [System.IO.File]::WriteAllText((Join-Path $proj '.fixture-base'), "fixture`n", [System.Text.UTF8Encoding]::new($false))
    $null = & git -C $proj add .fixture-base
    $null = & git -C $proj -c user.name=Fixture -c user.email=fixture@example.invalid commit --quiet -m 'fixture baseline'
    if ($LASTEXITCODE -ne 0) { throw 'fixture baseline commit failed' }
    return $proj
}

function New-PendingVerdictStop {
    # The INPUT artifact sync-boundary-state.ps1 writes when a crossing is pending. These fixtures never run
    # the sync, so it is written here - and that is the right split: the artifact UNDER TEST is the turn-end
    # record, and that one is always produced by running its real producer, never hand-written. Fabricating
    # the artifact whose production is broken is exactly how a whole family of workshop fixtures stayed green
    # through a defect they were written to catch.
    param([string]$Proj, [string]$From, [string]$To)
    $runtime = Join-Path $Proj '.specrew\runtime'
    if (-not (Test-Path -LiteralPath $runtime)) { New-Item -ItemType Directory -Path $runtime -Force | Out-Null }
    $boundary = ('{0} -> {1}' -f $From, $To)
    $lines = @(
        '# Specrew Pending Verdict Stop'
        ''
        ('Boundary to ask for: {0}' -f $boundary)
        ('Human approval phrase: approved for {0}' -f $To)
        'Marker last line exactly:'
        ('<!-- SPECREW-VERDICT-BOUNDARY: {0} -->' -f $boundary)
        ''
        ('Working boundary: {0}' -f $To)
        ('Last authorized boundary: {0}' -f $From)
        'Feature: 050-host-neutral-gate'
    )
    [System.IO.File]::WriteAllText((Join-Path $runtime 'pending-verdict-stop.md'), (($lines -join [Environment]::NewLine) + [Environment]::NewLine), [System.Text.UTF8Encoding]::new($false))
}

function New-Declaration {
    # RUNS THE REAL declare-turn-end.ps1. Nothing in this suite writes a turn-end record by hand: the hook now
    # depends on that artifact, so the artifact must come from its producer or the suite proves only that the
    # test can write JSON.
    param([string]$Proj, [string]$Kind = 'boundary', [string]$Summary = 'fixture turn', [AllowNull()][string]$Pending, [AllowNull()][string]$From, [AllowNull()][string]$To, [AllowNull()][string]$Token, [string]$PacketText)
    if (-not [string]::IsNullOrWhiteSpace($From)) { New-PendingVerdictStop -Proj $Proj -From $From -To $To }
    $declarer = Join-Path $repoRoot 'extensions\specrew-speckit\scripts\declare-turn-end.ps1'
    $argsList = @('-NoProfile', '-File', $declarer, '-Kind', $Kind, '-ProjectRoot', $Proj, '-Summary', $Summary, '-AsJson')
    $authoredPacket = ''
    if ($Kind -eq 'boundary') {
        $authoredPacket = if ([string]::IsNullOrWhiteSpace($PacketText)) { $realPacket } else { $PacketText }
        if (-not [string]::IsNullOrWhiteSpace($From)) {
            $authoredPacket = $authoredPacket.Replace('clarify -> plan', ($From + ' -> ' + $To)).Replace('approved for plan', ('approved for ' + $To))
        }
        # 203 T011 follow-up (ruling 2026-11-11): the Stop resolves review links, so the fixture's file:///fixture/ links
        # name this fixture project's files.
        $authoredPacket = $authoredPacket.Replace('file:///fixture/', (([System.Uri]::new($Proj + [System.IO.Path]::DirectorySeparatorChar)).AbsoluteUri))
    }
    if (-not [string]::IsNullOrWhiteSpace($Pending)) { $argsList += @('-Pending', $Pending) }
    if (-not [string]::IsNullOrWhiteSpace($Token)) { $argsList += @('-Token', $Token) }
    $out = & pwsh @argsList 2>&1
    $joined = (@($out) -join "`n")
    try {
        $result = $joined | ConvertFrom-Json
        # The fixture agent composes its reply (203 T011 follow-up: the script reads no draft). The script returns the four
        # response lines and the marker; a packet that already carries its marker has them in place, so nothing is added.
        $machine = if ($authoredPacket.Contains('SPECREW-VERDICT-BOUNDARY')) { '' } else { [Environment]::NewLine + [string]$result.text }
        $result | Add-Member -NotePropertyName reply -NotePropertyValue ($authoredPacket + $machine)
        return $result
    } catch { throw ("declare-turn-end failed: " + $joined) }
}

function Save-FixtureStructure {
    param([string]$Proj, [string]$Message)
    $null = & git -C $Proj add -- specs
    if ($LASTEXITCODE -ne 0) { throw "fixture structure add failed: $Message" }
    $pending = @(& git -C $Proj diff --cached --name-only -- specs)
    if ($pending.Count -gt 0) {
        $null = & git -C $Proj -c user.name=Fixture -c user.email=fixture@example.invalid commit --quiet -m $Message
        if ($LASTEXITCODE -ne 0) { throw "fixture structure commit failed: $Message" }
    }
}

function New-Spec {
    param([string]$Proj)
    $dir = Join-Path $Proj 'specs\050-host-neutral-gate'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $dir 'spec.md') -Value "# Feature Specification: Host-Neutral Gate Enforcement`n`nThe authoritative contract for the active feature." -Encoding UTF8
    Save-FixtureStructure -Proj $Proj -Message 'fixture spec'
}

function New-BoundaryStageEvidence {
    # FR-068 (T090): seed the evidence a boundary legitimately owes, for cases whose SUBJECT is
    # boundary precedence or marker emission. Without it the stage-evidence gate correctly replaces
    # the verdict demand with "produce the missing artifact", and the case silently starts measuring
    # the gate instead of itself. Applied per-case ON PURPOSE rather than inside New-Spec: seeding
    # every fixture perturbs unrelated intake cases, and a shared helper is too blunt an instrument
    # for a behaviour only some cases depend on. Cases that deliberately test ABSENT evidence build
    # their own fixtures (fr068-verdict-demand-reproduction.tests.ps1).
    param([string]$Proj, [string]$Iteration = '001')
    $iter = Join-Path $Proj ("specs\050-host-neutral-gate\iterations\{0}" -f $Iteration)
    New-Item -ItemType Directory -Path (Join-Path $iter 'quality') -Force | Out-Null
    foreach ($pair in @(
            @{ Rel = 'plan.md'; Body = "# Iteration Plan" },
            @{ Rel = 'state.md'; Body = "# Iteration State" },
            @{ Rel = 'review.md'; Body = "# Iteration Review" },
            @{ Rel = 'retro.md'; Body = "# Iteration Retro" },
            @{ Rel = 'quality\hardening-gate.md'; Body = "# Hardening Gate" })) {
        Set-Content -LiteralPath (Join-Path $iter $pair.Rel) -Value $pair.Body -Encoding UTF8
    }

    # The `clarify` row is CONTENT, not a file: it owns no artifact of its own and is satisfied by a
    # dated session block inside spec.md (DRIFT-198-I011-006 made that structure strict, so a bare
    # heading no longer counts). Seeded ONLY when the fixture's working boundary is actually clarify —
    # appending a Clarifications section to every fixture would perturb the workshop/intake cases that
    # read spec.md, which is the blunt-helper trap this suite already learned once.
    $ctxProbe = Get-Content -LiteralPath (Join-Path $Proj '.specrew\start-context.json') -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 12
    $workingProbe = if ($null -ne $ctxProbe['session_state']) { [string]$ctxProbe['session_state']['boundary_type'] } else { '' }
    if ($workingProbe -eq 'clarify') {
        $specPath = Join-Path $Proj 'specs\050-host-neutral-gate\spec.md'
        $specBody = if (Test-Path -LiteralPath $specPath -PathType Leaf) { (Get-Content -LiteralPath $specPath -Raw -Encoding UTF8) } else { "# Feature Specification: Host-Neutral Gate Enforcement" }
        if ($specBody -notmatch '(?m)^###[ \t]+Session[ \t]+\d{4}-\d{2}-\d{2}') {
            $specBody = $specBody.TrimEnd() + "`n`n## Clarifications`n`n### Session 2026-06-20 (clarify)`n`n- Q: Is the gate host-neutral? -> A (human): yes.`n"
            Set-Content -LiteralPath $specPath -Value $specBody -Encoding UTF8
        }
    }

    Save-FixtureStructure -Proj $Proj -Message 'fixture stage evidence'
    Set-FixtureBoundCrossing -Proj $Proj
}

function Set-FixtureBoundCrossing {
    # T092 rework 3/3 (2026-08-06). Committing the artifacts is no longer enough.
    #
    # DRIFT-198-I011-003 moved the stage-evidence gate off the mutable live filesystem and onto the
    # tree the crossing is BOUND to, and DRIFT-198-I011-005 made "could not verify" fail CLOSED. A
    # fixture that commits its evidence but records NO crossing carries no bound tree id, so the gate
    # cannot verify anything and correctly suppresses the very boundary demand these cases assert —
    # the case silently starts measuring the gate instead of itself, which is exactly the trap the
    # per-case seeding above exists to avoid. Binding a REAL crossing to the fixture's own HEAD
    # restores the subject.
    #
    # Built through the REAL writer (Set-SpecrewPendingBoundaryCrossingScope, the one boundary sync
    # uses) in a child process: the crossing_id is a hash over the crossing's fields and the
    # artifact_state_id is re-derived from the commit, so a hand-written record would be rejected as
    # an integrity mismatch — and re-implementing the hash here is precisely the duplication that
    # drifts from the product.
    param([string]$Proj)

    $ctxPath = Join-Path $Proj '.specrew\start-context.json'
    $ctx = Get-Content -LiteralPath $ctxPath -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 12
    $working = if ($null -ne $ctx['session_state']) { [string]$ctx['session_state']['boundary_type'] } else { '' }
    $lastAuth = [string]$ctx['boundary_enforcement']['last_authorized_boundary']
    # No crossing when nothing is pending — a fixture at rest must stay at rest.
    if ([string]::IsNullOrWhiteSpace($working) -or $working -eq $lastAuth) { return }

    $bind = Join-Path $scratch ('bind-' + [guid]::NewGuid().ToString('N') + '.ps1')
    $body = @"
`$ErrorActionPreference = 'Stop'
. '$repoRoot/extensions/specrew-speckit/scripts/shared-governance.ps1'
`$commit = (@(& git -C '$Proj' rev-parse HEAD) -join '').Trim()
Set-SpecrewPendingBoundaryCrossingScope -ProjectRoot '$Proj' -WorkingBoundary '$working' ``
    -BoundaryCommitHash `$commit -RecordedAt '2026-06-20T00:00:00Z' | Out-Null
"@
    [System.IO.File]::WriteAllText($bind, $body, [System.Text.UTF8Encoding]::new($false))
    $out = (@(& pwsh -NoProfile -ExecutionPolicy Bypass -File $bind 2>&1) -join "`n")
    if ($LASTEXITCODE -ne 0) { throw "fixture crossing bind failed for '$working': $out" }
}

function New-LensApplicability {
    # Write strict feature-level intake truth and, unless FeatureOnly is selected, the exact later
    # design-analysis iteration artifact. Completed lenses carry the full workshop contract and a matching durable
    # Markdown record; the Stop classifier deliberately rejects a loose moved_on flag or a file by itself.
    param([string]$Proj, [string[]]$Selected, [string[]]$Done = @(), [string]$FeatureRef = '050-host-neutral-gate', [string]$Iteration = '001', [hashtable]$BindingsByLens = @{}, [switch]$FeatureOnly)
    $dir = Join-Path $Proj (Join-Path 'specs' $FeatureRef)
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $workshop = [ordered]@{}
    foreach ($d in $Done) {
        $workshop[$d] = [ordered]@{
            agenda = @('Fixture decision topic')
            decision = "Fixture decision for $d"
            depth = 'full'
            moved_on = $true
            confirmation = 'human-confirmed'
            confirmation_scope = 'lens-question'
        }
        if ($BindingsByLens.ContainsKey($d)) { $workshop[$d]['bindings'] = $BindingsByLens[$d] }
    }
    $obj = [ordered]@{ workshop_intake = $true; confirmation_required = $true; selected = $Selected; workshop = $workshop }
    $json = $obj | ConvertTo-Json -Depth 6
    Set-Content -LiteralPath (Join-Path $dir 'lens-applicability.json') -Value $json -Encoding UTF8
    $featureWorkshopDir = Join-Path $dir 'workshop'
    if ($Done.Count -gt 0) { New-Item -ItemType Directory -Path $featureWorkshopDir -Force | Out-Null }
    foreach ($d in $Done) { Set-Content -LiteralPath (Join-Path $featureWorkshopDir ($d + '.md')) -Value "# $d`n`nFixture decision record.`n" -Encoding UTF8 }
    if (-not $FeatureOnly) {
        $iterationDir = Join-Path $dir ("iterations/{0}" -f $Iteration)
        New-Item -ItemType Directory -Path $iterationDir -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $iterationDir 'lens-applicability.json') -Value $json -Encoding UTF8
        $iterationWorkshopDir = Join-Path $iterationDir 'workshop'
        if ($Done.Count -gt 0) { New-Item -ItemType Directory -Path $iterationWorkshopDir -Force | Out-Null }
        foreach ($d in $Done) { Set-Content -LiteralPath (Join-Path $iterationWorkshopDir ($d + '.md')) -Value "# $d`n`nFixture decision record.`n" -Encoding UTF8 }
    }
    Save-FixtureStructure -Proj $Proj -Message 'fixture lens state'
}

function New-PreAgendaLensApplicability {
    param(
        [string]$Proj,
        [string]$FeatureRef = '050-host-neutral-gate',
        [string[]]$Selected = @(),
        [hashtable]$Workshop = ([ordered]@{})
    )
    $dir = Join-Path $Proj (Join-Path 'specs' $FeatureRef)
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $obj = [ordered]@{
        schema_version = '1.1'
        workshop_intake = $true
        confirmation_required = $true
        agenda_contract = 'complete-coverage-v1'
        agenda_status = 'pending-confirmation'
        selected = $Selected
        agenda = [ordered]@{}
        skipped = [ordered]@{}
        agenda_confirmation = 'pending'
        agenda_confirmation_scope = 'lens-selection'
        workshop = $Workshop
    }
    Set-Content -LiteralPath (Join-Path $dir 'lens-applicability.json') -Value ($obj | ConvertTo-Json -Depth 8) -Encoding UTF8
    Save-FixtureStructure -Proj $Proj -Message 'fixture pre-agenda lens state'
}

function New-Transcript {
    param([string]$Proj, [object[]]$Turns)
    $dir = Join-Path $Proj '.specrew\runtime'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    # Unique per call - a fixture that creates two transcripts in one project (e.g. the loop-guard reset case) must
    # NOT have the second overwrite the first at a shared path.
    $path = Join-Path $dir ('transcript-' + [guid]::NewGuid().ToString('N') + '.jsonl')
    $lines = foreach ($t in $Turns) {
        ([pscustomobject]@{ type = $t.role; message = [pscustomobject]@{ content = @([pscustomobject]@{ type = 'text'; text = $t.text }) } } | ConvertTo-Json -Depth 8 -Compress)
    }
    [System.IO.File]::WriteAllLines($path, [string[]]$lines, [System.Text.UTF8Encoding]::new($false))
    return $path
}

function New-HandoverSnapshot {
    param(
        [string]$Proj,
        [int]$ChangedUserFiles = 0,
        [int]$NewCommits = 0,
        [int]$ActivityOffsetSeconds = 0,
        [string]$Source = 'Stop',
        [string]$FileList,
        [string]$ActiveFeature = '050-host-neutral-gate',
        [string]$Head = 'abc1234',
        [string]$HeadTitle = 'material commit'
    )
    $dir = Join-Path $Proj '.specrew\handover'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $recordedAt = [datetime]::UtcNow
    $activityAt = $recordedAt.AddSeconds($ActivityOffsetSeconds)
    $stamp = $activityAt.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    $commitNote = if ($NewCommits -gt 0) { ("; {0} new commit(s): {1} {2}" -f $NewCommits, $Head, $HeadTitle) } else { '' }
    if ([string]::IsNullOrWhiteSpace($FileList)) {
        $defaults = @('src/provider.ps1', 'tests/provider.tests.ps1', 'docs/new.md', 'src/new-module.ps1', 'tests/new-module.tests.ps1')
        $FileList = if ($ChangedUserFiles -gt 0) { (@($defaults | Select-Object -First $ChangedUserFiles) -join ', ') } else { '(none)' }
    }
    if ($ChangedUserFiles -gt 0) {
        $paths = @($FileList -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ -and $_ -ne '(none)' } | Select-Object -First $ChangedUserFiles)
        foreach ($relative in $paths) {
            $full = Join-Path $Proj ($relative -replace '/', [IO.Path]::DirectorySeparatorChar)
            $parent = Split-Path -Parent $full
            if ($parent -and -not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
            if (-not (Test-Path -LiteralPath $full -PathType Leaf)) {
                [IO.File]::WriteAllText($full, ("fixture material: {0}`n" -f $relative), [Text.UTF8Encoding]::new($false))
            }
        }
    }
    if ($NewCommits -gt 0) {
        foreach ($n in 1..$NewCommits) {
            $sequence = @(& git -C $Proj rev-list --count HEAD)
            $marker = ".fixture-commit-$($sequence[0])-$n.txt"
            [IO.File]::WriteAllText((Join-Path $Proj $marker), ("commit $marker`n"), [Text.UTF8Encoding]::new($false))
            $null = & git -C $Proj add -- $marker
            $null = & git -C $Proj -c user.name=Fixture -c user.email=fixture@example.invalid commit --quiet -m $HeadTitle
            if ($LASTEXITCODE -ne 0) { throw "fixture material commit failed: $HeadTitle" }
        }
    }
    $content = @"
---
schema: v1
source: $Source
from_host: codex
recorded_at: $($recordedAt.ToUniversalTime().ToString('o'))
from_commit: $Head
active_feature: $ActiveFeature
active_boundary: plan
---

# Session Handover (rolling)

## What I just did (last 3-5 turns or last boundary work)

- [$stamp] ($Source) $ChangedUserFiles changed user file(s) [$FileList]; HEAD $Head ($HeadTitle)$commitNote

## Why I'm stopping (the switch trigger)

Hook-captured at trigger '$Source'. Boundary: plan. Refresh reason: tracked-change.

## Open questions / pending clarifications

(placeholder)

## Agent's working hypothesis / mental model

(placeholder)

## Recommended next-immediate-step

Resume feature $ActiveFeature at boundary plan.

## Context the receiving host needs that artifacts don't carry

branch 185-host-neutral-gate-enforcement, HEAD $Head ($HeadTitle).

## Recent conversation (last few exchanges, hook-captured)

(placeholder)

## Authored boundary packet (captured at stop)

(placeholder)
"@
    Set-Content -LiteralPath (Join-Path $dir 'session-handover.md') -Value $content -Encoding UTF8
}

function Invoke-Conformance {
    param([string]$Proj, [AllowNull()][string]$TranscriptPath, [string]$Event = 'Stop', [AllowNull()][string]$SessionId)
    $tpArg = if ([string]::IsNullOrWhiteSpace($TranscriptPath)) { '' } else { " --transcript-path '$TranscriptPath'" }
    $sessionArg = if ([string]::IsNullOrWhiteSpace($SessionId)) { '' } else { " --session-id '$SessionId'" }
    $cmd = "Set-Location -LiteralPath '$Proj'; & '$provider' --host-kind claude --source-event $Event$sessionArg$tpArg"
    $out = & pwsh -NoProfile -ExecutionPolicy Bypass -Command $cmd 2>&1
    $rendered = (@($out) -join "`n")
    # Discover workshop refusal surfaces by what they EMIT, not by a remembered list of cases or files.
    # Every such surface carries the shared one-attempt sentence. When a new repair reason reaches this
    # harness it is checked automatically, which is the class closure the earlier hand-listed guard lacked.
    if ($rendered -match '(?i)Try the action above once') {
        $banned = @(Get-SpecrewBannedConsumerNoun -Text $rendered)
        if ($banned.Count -gt 0) { Fail "Workshop refusal leaked internal vocabulary [$($banned -join ', ')]: $rendered" }
        $blame = @(Get-SpecrewUnprovenFaultAttribution -Text $rendered)
        if ($blame.Count -gt 0) { Fail "Workshop refusal assigned unsupported fault [$($blame -join ' | ')]: $rendered" }
        $answerStateHonest = (($rendered -match '(?i)answers are safe') -and ($rendered -match '(?i)nothing has been lost')) -or
            ($rendered -match '(?i)no answer was recorded yet')
        if (-not $answerStateHonest -or $rendered -notmatch '(?i)one concrete next action' -or $rendered -notmatch '(?i)ask the human for approval') {
            Fail "Workshop refusal did not carry the calm recovery contract: $rendered"
        }
    }
    $exitCode = $LASTEXITCODE
    $blocked = ($rendered -match '<<<SPECREW-STOP-BLOCK>>>')
    # Feature 203 T011 (DRIFT-054; maintainer ruling 2026-11-10): the provider records its judgment, and the dispatcher ends
    # the turn at the end of the Stop, after every check. Here the conformance provider is the only Stop check, so the
    # harness runs the dispatcher's commit after it - the hook as a host runs it.
    if ($Event -eq 'Stop' -and (Get-Command -Name 'Complete-SpecrewTurnEnd' -ErrorAction SilentlyContinue)) {
        $commitPaths = Get-SpecrewTurnEndPaths -ProjectRoot $Proj -HostKind 'claude' -SessionId $SessionId
        if ($null -ne $commitPaths) { $null = Complete-SpecrewTurnEnd -StateRoot ([string]$commitPaths.StateRoot) -Blocked $blocked }
    }
    return [pscustomobject]@{ Out = $rendered; Code = $exitCode; Blocked = $blocked }
}

function Get-TestSessionStatePath {
    param([string]$Proj, [string]$SessionId, [string]$Leaf = 'turn-baseline.json')
    $owner = "claude|$SessionId"
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($owner)
    $hash = -join ([System.Security.Cryptography.SHA256]::Create().ComputeHash($bytes) | ForEach-Object { $_.ToString('x2') })
    return (Join-Path (Join-Path (Join-Path $Proj '.specrew/runtime/conformance-sessions') $hash) $Leaf)
}

function Invoke-BarrierSynchronizedSessionStarts {
    param([string]$Proj, [string[]]$SessionIds)
    $barrier = Join-Path $Proj ('.specrew/runtime/barrier-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $barrier -Force | Out-Null
    $release = Join-Path $barrier 'release'
    $jobs = @()
    $worker = {
        param($ProviderPath, $ProjectPath, $SessionId, $ReadyPath, $ReleasePath, $ModulePath)
        $env:SPECREW_MODULE_PATH = $ModulePath
        [System.IO.File]::WriteAllText($ReadyPath, $SessionId, [System.Text.UTF8Encoding]::new($false))
        $deadline = [DateTime]::UtcNow.AddSeconds(20)
        while (-not (Test-Path -LiteralPath $ReleasePath -PathType Leaf) -and [DateTime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 20 }
        if (-not (Test-Path -LiteralPath $ReleasePath -PathType Leaf)) { throw "barrier-release-timeout:$SessionId" }
        Set-Location -LiteralPath $ProjectPath
        $out = & pwsh -NoProfile -ExecutionPolicy Bypass -File $ProviderPath --host-kind claude --source-event SessionStart --session-id $SessionId 2>&1
        [pscustomobject]@{ session_id = $SessionId; code = $LASTEXITCODE; output = (@($out) -join "`n") }
    }
    try {
        foreach ($sessionId in $SessionIds) {
            $ready = Join-Path $barrier ("ready-$sessionId")
            $jobs += Start-Job -ScriptBlock $worker -ArgumentList $provider, $Proj, $sessionId, $ready, $release, $repoRoot
        }
        $deadline = [DateTime]::UtcNow.AddSeconds(20)
        while (@(Get-ChildItem -LiteralPath $barrier -Filter 'ready-*' -File -ErrorAction SilentlyContinue).Count -lt $SessionIds.Count -and [DateTime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 20 }
        if (@(Get-ChildItem -LiteralPath $barrier -Filter 'ready-*' -File -ErrorAction SilentlyContinue).Count -ne $SessionIds.Count) { throw 'barrier-ready-timeout' }
        [System.IO.File]::WriteAllText($release, 'go', [System.Text.UTF8Encoding]::new($false))
        $null = Wait-Job -Job $jobs -Timeout 40
        if (@($jobs | Where-Object State -ne 'Completed').Count -gt 0) { throw 'barrier-sessionstart-timeout' }
        return @($jobs | Receive-Job)
    }
    finally {
        $jobs | Stop-Job -ErrorAction SilentlyContinue
        $jobs | Remove-Job -Force -ErrorAction SilentlyContinue
    }
}

# A real six-section packet body (well over the 600-char substantial floor) carrying the verdict marker.
$realPacket = @'
## What I Just Did

Completed the clarify phase for feature 050-host-neutral-gate and reconciled the spec clarifications, updating the artifacts under file:///fixture/specs/050-host-neutral-gate/spec.md with the locked scope and the enforce-or-halt north star agreed with the human.

## Why I Stopped

This is the clarify -> plan boundary. Planning converts the spec into architecture and task direction, so spec mistakes become downstream work. Human judgment is required before I author plan.md.

## What Needs Your Review

The iteration plan at file:///fixture/specs/050-host-neutral-gate/iterations/001/plan.md and the locked scope. High-impact: the enforce-or-halt north star and the host capability matrix.

## What Happens Next

I will author plan.md with the architecture and the FR-to-test mapping. No code is written at the plan boundary.

## Discussion Prompts

1. I recommend the locked scope because it isolates the host capability changes. Is that scope correct?

## What I Need From You

Approve as-is, approve with instructions, send back, or discuss prompt #N. Type one of these:

approved for plan
approved for plan - <your instructions>
changes needed: <what to change>
discuss prompt 1

<!-- SPECREW-VERDICT-BOUNDARY: clarify -> plan -->
'@

# 203 T011 (FR-046; maintainer ruling 2026-11-11, item 2a): the packet as it stood before the Stop read the four
# response lines from the pending-verdict record - the approval line and marker, but none of the other three
# options. Kept as a block case (Case 2b-old), so the change from pass to block stays visible in this suite.
$realPacketWithoutResponses = @'
## What I Just Did

Completed the clarify phase for feature 050-host-neutral-gate and reconciled the spec clarifications, updating the artifacts under file:///fixture/specs/050-host-neutral-gate/spec.md with the locked scope and the enforce-or-halt north star agreed with the human.

## Why I Stopped

This is the clarify -> plan boundary. Planning converts the spec into architecture and task direction, so spec mistakes become downstream work. Human judgment is required before I author plan.md.

## What Needs Your Review

The iteration plan at file:///fixture/specs/050-host-neutral-gate/iterations/001/plan.md and the locked scope. High-impact: the enforce-or-halt north star and the host capability matrix.

## What Happens Next

I will author plan.md with the architecture and the FR-to-test mapping. No code is written at the plan boundary.

## Discussion Prompts

1. I recommend the locked scope because it isolates the host capability changes. Is that scope correct?

## What I Need From You

Approve as-is, approve with instructions, send back, or discuss prompt #N.
approved for plan

<!-- SPECREW-VERDICT-BOUNDARY: clarify -> plan -->
'@

$materialPacket = @'
## What I Just Did

I updated the conformance provider and the focused regression tests, with the changed files under file:///fixture.

## Why I Stopped

This is a non-boundary material-work stop after code and test changes.

## What Needs Your Review

Review the material-work Stop enforcement path and the negative conversation-only case.

## What Happens Next

I will run the focused Pester checks and sync the deployed provider copy.

## What I Need From You

Review the result and tell me whether to continue.
'@

# A long (>600 char) NON-packet hand-back: substantial prose with no section headers and no verdict marker.
$longProse = ('I went ahead and refactored the resolver and the three call sites, tightened the error handling around the cache, ' +
    'added a couple of guard clauses, and tidied the logging so it is consistent across the module. I also looked into the ' +
    'flaky integration path and I think it is a race in the warmup step, though I have not confirmed it yet. There are a few ' +
    'directions we could take from here and I am not sure which you prefer, so let me know how you want to proceed and whether ' +
    'I should keep going on the warmup race or pivot to the other items we discussed earlier this afternoon in some detail. ' +
    'I also want to flag that the dependency bump touches two manifests and a lockfile, so we should decide whether to land ' +
    'that separately or fold it into this change; either way I can prepare both and you can pick the one you would rather take.')

$workshopQuestion = @'
### architecture-core lens

The architecture-core discussion has established the component boundary and the remaining choice is who owns the durable transition. The current iteration record still names this as the first unfinished lens.

Should the repository own that transition directly, or should the application service own it behind a port?
<!-- SPECREW-WORKSHOP-QUESTION: feature=050-host-neutral-gate; iteration=001; lens=architecture-core -->
'@

$featureWorkshopQuestion = @'
### architecture-core lens

The architecture-core intake discussion has established the product boundary and the remaining choice is who owns the durable transition. The feature-level agenda still names this as the first unfinished lens.

Should the repository own that transition directly, or should the application service own it behind a port?
<!-- SPECREW-WORKSHOP-QUESTION: feature=050-host-neutral-gate; scope=feature; lens=architecture-core -->
'@

try {
    # ---- Case 1: BOUNDARY block. Working 'plan' ahead of authorized 'clarify', no packet -> emit the block sentinel
    #              with the packet directive + the CONTIGUOUS clarify -> plan verdict marker.
    $p1 = New-Fixture -Working 'plan' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $p1
    $t1 = New-Transcript -Proj $p1 -Turns @(@{ role = 'user'; text = 'continue' }, @{ role = 'assistant'; text = 'I have written plan.md and moved on to tasks.' })
    $r1 = Invoke-Conformance -Proj $p1 -TranscriptPath $t1
    if ($r1.Code -ne 0) { Fail "Case 1: provider must exit 0 (got $($r1.Code)); out: $($r1.Out)" }
    if (-not $r1.Blocked) { Fail "Case 1: a boundary stop (working 'plan' > authorized 'clarify') with no packet MUST emit the block sentinel. Out: $($r1.Out)" }
    # The directive names the COMMAND now, not the headings - the script renders the packet and the marker.
    if ($r1.Out -notmatch 'declare-turn-end' + [char]92 + '.ps1 -Kind boundary') { Fail "Case 1: the boundary block directive must name the turn-end command with -Kind boundary. Out: $($r1.Out)" }
    if ($r1.Out -notmatch 'SPECREW-VERDICT-BOUNDARY: clarify -> plan') { Fail "Case 1: the block directive must carry the contiguous clarify -> plan marker. Out: $($r1.Out)" }
    Write-Pass "Case 1: a boundary silent-advance emits the block sentinel + the six-section directive + the contiguous clarify -> plan marker (#2884 / SC-008 #2)"

    # ---- Case 1b (second-pass finding 1): ASSESSMENT UNAVAILABLE IS SAID OUT LOUD, and still fails open.
    #
    # The reviewer's own probe: the same pending crossing, valid stage evidence, and NO transcript. Before
    # this the provider returned empty output, did not block, and wrote no journal row - so a boundary it
    # could not assess left exactly the trace of a boundary it had assessed and passed: none. That is the
    # mechanism that let the first update-transition test pass while measuring nothing. Fail-open stays
    # (blocking a host whose transcript cannot be read is worse); invisibility goes.
    $p1b = New-Fixture -Working 'plan' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $p1b
    $cmd1b = "Set-Location -LiteralPath '$p1b'; & '$provider' --host-kind claude --source-event Stop"
    $out1b = & pwsh -NoProfile -ExecutionPolicy Bypass -Command $cmd1b 2>&1
    $stdout1b = (@($out1b | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }) -join "`n")
    $stderr1b = (@($out1b | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] } | ForEach-Object { $_.ToString() }) -join "`n")
    if ($stdout1b -match '<<<SPECREW-STOP-BLOCK>>>') { Fail "Case 1b: with no transcript the provider must still FAIL OPEN - no block. Out: $stdout1b" }
    if ($stderr1b -notmatch 'ASSESSMENT_UNAVAILABLE') { Fail "Case 1b: the skipped assessment must be WARNED on stderr, naming the condition. Stderr: $stderr1b" }
    if ($stderr1b -notmatch 'no transcript path was supplied') { Fail "Case 1b: and the warning must say WHY it could not assess. Stderr: $stderr1b" }
    $journal1b = Join-Path $p1b '.specrew\runtime\conformance-journal.jsonl'
    if (-not (Test-Path -LiteralPath $journal1b -PathType Leaf)) { Fail "Case 1b: a skipped assessment at a pending boundary must leave a journal row - before this it left nothing." }
    $rows1b = @(Get-Content -LiteralPath $journal1b -Encoding UTF8 | Where-Object { $_.Trim() } | ForEach-Object { $_ | ConvertFrom-Json })
    if (@($rows1b | Where-Object { [string]$_.event -eq 'assessment-unavailable' }).Count -ne 1) { Fail "Case 1b: the journal must carry exactly one 'assessment-unavailable' event, so it can never be mistaken for 'observe'. Rows: $($rows1b | ConvertTo-Json -Compress)" }
    Write-Pass "Case 1b: a boundary the provider cannot assess still fails open, and now says so - WARN on stderr naming why, and its own journal event"

    # ---- Case 2 (NEGATIVE CONTROL, FLIPPED 2026-09-09): PROSE IS NOT EVIDENCE.
    #
    # This case asserted the opposite until fix 2, and it was right for the design it was written against: a
    # message carrying the six headers and the matching marker suppressed the block. That design read the
    # agent's prose and believed it. The measured cost of believing prose is in the record - a compliant
    # session told 188 times its orientation was never shown, a workshop refused for an underscore in a name
    # while the message quoted the value - and the replacement does not score text at all.
    #
    # So a perfect packet with NO declaration must BLOCK. This is the control that fails if the hook ever
    # drifts back to reading messages, and the mutation at the end of this file proves it does.
    $p2 = New-Fixture -Working 'plan' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $p2
    $t2 = New-Transcript -Proj $p2 -Turns @(@{ role = 'user'; text = 'continue' }, @{ role = 'assistant'; text = $realPacket })
    $r2 = Invoke-Conformance -Proj $p2 -TranscriptPath $t2
    if (-not $r2.Blocked) { Fail "Case 2: a six-section packet with the matching marker but NO turn-end declaration MUST block - prose is not evidence. Out: $($r2.Out)" }
    Write-Pass "Case 2 (negative control): a flawless prose packet with no declaration BLOCKS - the hook does not read messages"

    # ---- Case 2b (POSITIVE CONTROL, AND IT NAMES ITS PATH): the same state, declared through the real script.
    #
    # A control that only asserts "no block" can pass while the hook is broken in the permissive direction, so
    # this one also asserts WHERE the evidence came from: the record file exists at the path the shared store
    # resolves, and it is the file the script wrote. If Case 2b fails, every suppression verdict below is void.
    $p2b = New-Fixture -Working 'plan' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $p2b
    $d2b = New-Declaration -Proj $p2b -Kind 'boundary' -From 'clarify' -To 'plan'
    if (-not $d2b.record_written) { Fail "Case 2b: the declaration script did not write its record. $($d2b | ConvertTo-Json -Compress)" }
    if (-not (Test-Path -LiteralPath $d2b.record_path -PathType Leaf)) { Fail "Case 2b: the record path the script reported does not exist: $($d2b.record_path)" }
    if ($d2b.record_path -notmatch 'turn-end') { Fail "Case 2b: the record must live under the turn-end store, not somewhere incidental: $($d2b.record_path)" }
    $t2b = New-Transcript -Proj $p2b -Turns @(@{ role = 'user'; text = 'continue' }, @{ role = 'assistant'; text = [string]$d2b.reply })
    $r2b = Invoke-Conformance -Proj $p2b -TranscriptPath $t2b
    if ($r2b.Blocked) { Fail "Case 2b: a DECLARED boundary matching the pending crossing must pass only with the authored packet visible. Out: $($r2b.Out)" }
    Write-Pass "Case 2b (positive control): a declared boundary suppresses the block, and the record is at the path the shared store resolves"

    # ---- Case 2b-old (203 T011, FR-046): the packet Case 2b passed with before the Stop read the response lines
    # from the pending-verdict record. Same state, same real declaration; the reply carries the approval line and
    # marker but not the other three options, so the Stop blocks and names each one.
    $p2bo = New-Fixture -Working 'plan' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $p2bo
    $d2bo = New-Declaration -Proj $p2bo -Kind 'boundary' -From 'clarify' -To 'plan' -PacketText $realPacketWithoutResponses
    if (-not $d2bo.record_written) { Fail "Case 2b-old: the declaration script did not write its record. $($d2bo | ConvertTo-Json -Compress)" }
    $t2bo = New-Transcript -Proj $p2bo -Turns @(@{ role = 'user'; text = 'continue' }, @{ role = 'assistant'; text = [string]$d2bo.reply })
    $r2bo = Invoke-Conformance -Proj $p2bo -TranscriptPath $t2bo
    if (-not $r2bo.Blocked) { Fail "Case 2b-old: a packet without the three response options MUST block. Out: $($r2bo.Out)" }
    # B5F-044 (maintainer ruling 2026-11-11): the instructions option names the same line, as the record shows it.
    foreach ($option in @('approved for plan - <your instructions, on this same line>', 'changes needed: <what to change>', 'discuss prompt 1')) {
        if (-not ([string]$r2bo.Out).Contains("missing: $option")) { Fail "Case 2b-old: the block must name the missing option '$option'. Out: $($r2bo.Out)" }
    }
    Write-Pass "Case 2b-old: the packet without the response options blocks, naming each missing option"

    # ---- Case 2c (the BOUNDARY update transition): a project on the OLD habit at a pending crossing.
    #
    # The material transition is proved in turn-end-update-transition.tests.ps1. The independent review found
    # the BOUNDARY directive still teaching prose after fix 2 - six headings plus a marker - while the hook
    # credited only a declaration. An agent following that directive exactly rendered the packet, stopped, and
    # was blocked again with the demanded packet on screen: a loop built from two contracts disagreeing.
    # This case is that sequence, and "exactly one refusal" is the assertion.
    $p2c = New-Fixture -Working 'plan' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $p2c
    $t2c = New-Transcript -Proj $p2c -Turns @(@{ role = 'user'; text = 'continue' }, @{ role = 'assistant'; text = $realPacket })
    $r2c1 = Invoke-Conformance -Proj $p2c -TranscriptPath $t2c
    if (-not $r2c1.Blocked) { Fail "Case 2c: the old-habit prose packet at a pending crossing MUST be refused. Out: $($r2c1.Out)" }
    if ($r2c1.Out -notmatch 'declare-turn-end\.ps1 -Kind boundary') { Fail "Case 2c: the boundary refusal must name the command WITH -Kind boundary, not a set of headings. Out: $($r2c1.Out)" }
    if ($r2c1.Out -match 'Render the full six-section') { Fail "Case 2c: the boundary refusal must not teach the prose packet any more. Out: $($r2c1.Out)" }
    # the crew does what it was told: runs the command it was given, for the crossing that is pending
    $d2c = New-Declaration -Proj $p2c -Kind 'boundary' -From 'clarify' -To 'plan'
    if (-not $d2c.record_written) { Fail "Case 2c: the declaration was not written. $($d2c | ConvertTo-Json -Compress)" }
    if ([string]$d2c.reply -notmatch 'SPECREW-VERDICT-BOUNDARY: clarify -> plan') { Fail "Case 2c: the script's rendered text must carry the exact pending-crossing marker, because verdict capture reads it from the message. Text: $($d2c.text)" }
    $t2c2 = New-Transcript -Proj $p2c -Turns @(@{ role = 'user'; text = 'continue' }, @{ role = 'assistant'; text = [string]$d2c.reply })
    $r2c2 = Invoke-Conformance -Proj $p2c -TranscriptPath $t2c2
    if ($r2c2.Blocked) { Fail "Case 2c: after running the command it was given, the next stop MUST NOT be refused - one refusal, not a loop. Out: $($r2c2.Out)" }
    Write-Pass "Case 2c: the BOUNDARY update transition costs exactly one refusal - it names declare-turn-end -Kind boundary, the script renders packet and marker, and the next stop is accepted"

    # ---- Case 2d: AN IN-FLIGHT DECLARATION NEVER RELEASES A PENDING BOUNDARY - the confirmatory review's probe.
    #
    # The retired STOP-INTENT lane was entered only for a MATERIAL stop. The first version of its replacement
    # was not, so `-Kind in-flight` at a pending crossing released the stop with no boundary declaration and
    # no marker: background work suppressing the very packet the human's verdict depends on. In-flight
    # releases a material stop and nothing else.
    $p2d = New-Fixture -Working 'plan' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $p2d
    $null = Invoke-Conformance -Proj $p2d -Event UserPromptSubmit
    $null = New-Declaration -Proj $p2d -Kind 'in-flight' -Pending 'verification job' -Summary 'still running'
    $t2d = New-Transcript -Proj $p2d -Turns @(@{ role = 'assistant'; text = 'Verification is still running; nothing to review yet.' })
    $r2d = Invoke-Conformance -Proj $p2d -TranscriptPath $t2d
    if (-not $r2d.Blocked) { Fail "Case 2d: an in-flight declaration at a PENDING BOUNDARY must not release the stop - the verdict packet is still owed. Out: $($r2d.Out)" }
    if ($r2d.Out -notmatch 'declare-turn-end' + [char]92 + '.ps1 -Kind boundary') { Fail "Case 2d: and the refusal must demand the boundary declaration. Out: $($r2d.Out)" }
    Write-Pass "Case 2d: an in-flight declaration releases a material stop only - at a pending boundary the verdict packet is still demanded"

    # ---- Case 2e: THE TOKEN ACROSS A BLOCK. The hook hands the token to the agent at turn start, a Stop that
    # blocks keeps it (the turn has not ended), the forced re-run declares under the SAME token and is credited,
    # and THAT Stop - the one that ended the turn - consumes it. Consumption is what "live" means for the
    # identity handshake (turn-end-session-identity.tests.ps1); this is the end-to-end shape on the real
    # boundary fixture, which is the only one that binds a crossing and so the only one whose block is the
    # boundary demand rather than the evidence gate.
    $p2e = New-Fixture -Working 'plan' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $p2e
    $s2e = 'session-2e'
    $start2e = Invoke-Conformance -Proj $p2e -Event UserPromptSubmit -SessionId $s2e
    if ($start2e.Out -notmatch '\[specrew-turn\].*declare-turn-end\.ps1.*-Token [0-9a-f]{32}') { Fail "Case 2e: the turn-start event must hand the agent ONE line with the token. Out: $($start2e.Out)" }
    $tok2e = [regex]::Match($start2e.Out, '-Token ([0-9a-f]{32})').Groups[1].Value
    $t2e = New-Transcript -Proj $p2e -Turns @(@{ role = 'user'; text = 'continue' }, @{ role = 'assistant'; text = 'Plan drafted. Stopping for your verdict.' })
    $r2e1 = Invoke-Conformance -Proj $p2e -TranscriptPath $t2e -SessionId $s2e
    if (-not $r2e1.Blocked) { Fail "Case 2e: the pending boundary with no declaration must block. Out: $($r2e1.Out)" }
    if ($r2e1.Out -notmatch '-Token') { Fail "Case 2e: the boundary directive must carry the -Token parameter, or the agent is told to run a command that the two-session case refuses. Out: $($r2e1.Out)" }
    $paths2e = Get-SpecrewTurnEndPaths -ProjectRoot $p2e -HostKind 'claude' -SessionId $s2e
    if ((Read-SpecrewTurnToken -StateRoot $paths2e.StateRoot) -cne $tok2e) { Fail "Case 2e: a BLOCKING Stop must keep the token - the turn has not ended and the re-run it demands declares under this token." }
    $d2e = New-Declaration -Proj $p2e -Kind 'boundary' -From 'clarify' -To 'plan' -Token $tok2e
    if (-not $d2e.record_written -or [string]$d2e.identity -cne 'matched') { Fail "Case 2e: the forced re-run with the handed token must be accepted by the script (identity=matched). $($d2e | ConvertTo-Json -Compress)" }
    $r2e2 = Invoke-Conformance -Proj $p2e -TranscriptPath (New-Transcript -Proj $p2e -Turns @(@{ role = 'user'; text = 'continue' }, @{ role = 'assistant'; text = [string]$d2e.reply })) -SessionId $s2e
    if ($r2e2.Blocked) { Fail "Case 2e: the declaration under the token this session's hook issued MUST be credited. Out: $($r2e2.Out)" }
    if (-not [string]::IsNullOrWhiteSpace((Read-SpecrewTurnToken -StateRoot $paths2e.StateRoot))) { Fail "Case 2e: the Stop that ended the turn must CONSUME the token - live means unconsumed." }
    $r2e3 = Invoke-Conformance -Proj $p2e -Event UserPromptSubmit -SessionId $s2e
    $tok2eNext = [regex]::Match($r2e3.Out, '-Token ([0-9a-f]{32})').Groups[1].Value
    if ([string]::IsNullOrWhiteSpace($tok2eNext) -or $tok2eNext -ceq $tok2e) { Fail "Case 2e: the next turn start must hand out a FRESH token. Out: $($r2e3.Out)" }
    Write-Pass "Case 2e: the token is handed to the agent at turn start, survives a blocking Stop, places the forced re-run under this session, and is consumed by the Stop that ends the turn"

    # ---- Case 3: cursor caught up. working == authorized, no spec, short msg -> not pending, not substantial -> no block.
    $p3 = New-Fixture -Working 'plan' -LastAuth 'plan'
    $t3 = New-Transcript -Proj $p3 -Turns @(@{ role = 'assistant'; text = 'Plan approved; proceeding.' })
    $r3 = Invoke-Conformance -Proj $p3 -TranscriptPath $t3
    if ($r3.Blocked) { Fail "Case 3: working == authorized + short message MUST NOT block. Out: $($r3.Out)" }
    Write-Pass "Case 3: working == authorized + a short reply does NOT block (no false alarm)"

    # ---- Case 4: a SUBSTANTIAL non-boundary hand-back (a long but communicative DISCUSSION / status answer) MUST NOT
    #              block. The >=600-char "substantial" trigger was DROPPED (maintainer 2026-06-21): a long answer is
    #              not a decision-yield; only BOUNDARY stops force the packet. (This is the over-block the maintainer hit.)
    $p4 = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $p4
    $t4 = New-Transcript -Proj $p4 -Turns @(@{ role = 'user'; text = 'go' }, @{ role = 'assistant'; text = $longProse })
    $r4 = Invoke-Conformance -Proj $p4 -TranscriptPath $t4
    if ($r4.Blocked) { Fail "Case 4: a substantial non-boundary DISCUSSION answer MUST NOT block (the length trigger was dropped; conversation flows). Out: $($r4.Out)" }
    Write-Pass "Case 4: a SUBSTANTIAL non-boundary hand-back (a long discussion/status answer) does NOT block - only decision-yield boundaries force the packet (maintainer 2026-06-21)"

    # ---- Case 4b: SUBSTANTIAL but PRE-SPEC. Same long message, NO spec, no pending -> NO block.
    $p4b = New-Fixture -Working 'plan' -LastAuth 'plan'
    $t4b = New-Transcript -Proj $p4b -Turns @(@{ role = 'assistant'; text = $longProse })
    $r4b = Invoke-Conformance -Proj $p4b -TranscriptPath $t4b
    if ($r4b.Blocked) { Fail "Case 4b: a substantial message pre-spec MUST NOT block on length alone. Out: $($r4b.Out)" }
    Write-Pass "Case 4b: a substantial PRE-SPEC message does not create a packet obligation by length alone"

    # ---- Case 4c: MATERIAL non-boundary stop. The current Stop handover reports changed user files and the last
    #               assistant message has no packet -> emit the block sentinel with the five-part context directive.
    $p4c = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $p4c
    New-HandoverSnapshot -Proj $p4c -ChangedUserFiles 2
    $t4c = New-Transcript -Proj $p4c -Turns @(@{ role = 'assistant'; text = 'I updated the provider and tests. Stopping here.' })
    $r4c = Invoke-Conformance -Proj $p4c -TranscriptPath $t4c
    if (-not $r4c.Blocked) { Fail "Case 4c: a material non-boundary Stop with no context packet MUST block. Out: $($r4c.Out)" }
    if ($r4c.Out -notmatch 'declare-turn-end\.ps1') { Fail "Case 4c: material block must demand the five-part context packet, not a boundary verdict packet. Out: $($r4c.Out)" }
    # The material directive no longer dictates headings - it names the command that renders them. Asserting
    # the headings here would pin the very thing fix 2 removed: a format the agent reproduces from memory and
    # a check that recognises the reproduction.
    if ($r4c.Out -notmatch '-Kind <boundary\|in-flight\|conversational>') { Fail "Case 4c: the material directive must name the command's parameters, not a set of headings. Out: $($r4c.Out)" }
    if ($r4c.Out -notmatch '-Token <') { Fail "Case 4c: the material directive must carry -Token, the parameter that places the declaration under this session. Out: $($r4c.Out)" }
    if ($r4c.Out -match '<!-- SPECREW-VERDICT-BOUNDARY') { Fail "Case 4c: material block must not demand a boundary verdict marker. Out: $($r4c.Out)" }
    Write-Pass "Case 4c: a MATERIAL non-boundary Stop without the context packet emits the stop-block sentinel + five-part directive"

    # ---- Case 4d: MATERIAL non-boundary stop with the five-part context packet already rendered -> no block.
    $p4d = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $p4d
    New-HandoverSnapshot -Proj $p4d -ChangedUserFiles 2
    $null = New-Declaration -Proj $p4d -Kind 'conversational' -Summary 'material work, declared'
    $t4d = New-Transcript -Proj $p4d -Turns @(@{ role = 'assistant'; text = 'Done.' })
    $r4d = Invoke-Conformance -Proj $p4d -TranscriptPath $t4d
    if ($r4d.Blocked) { Fail "Case 4d: a material Stop with the five-part context packet already rendered MUST NOT block. Out: $($r4d.Out)" }
    Write-Pass "Case 4d: a MATERIAL non-boundary Stop with the five-part context packet does NOT block"

    # ---- Case 4d2: SAME dirty surface after a packet was rendered. A later quick answer while the same files remain
    #                uncommitted MUST NOT keep demanding the packet over and over.
    New-HandoverSnapshot -Proj $p4d -ChangedUserFiles 2
    $t4d2 = New-Transcript -Proj $p4d -Turns @(@{ role = 'assistant'; text = 'That is the remaining open issue list.' })
    $r4d2 = Invoke-Conformance -Proj $p4d -TranscriptPath $t4d2
    if ($r4d2.Blocked) { Fail "Case 4d2: once a packet was rendered for the same dirty-state surface, a later quick answer MUST NOT re-block. Out: $($r4d2.Out)" }
    Write-Pass "Case 4d2: a quick follow-up on the SAME dirty-state surface does NOT re-block after the material packet was rendered"

    # ---- Case 4d3: CHANGED dirty surface after satisfaction. A new material surface needs a fresh packet.
    New-HandoverSnapshot -Proj $p4d -ChangedUserFiles 3 -FileList 'src/provider.ps1, tests/provider.tests.ps1, docs/new.md'
    $t4d3 = New-Transcript -Proj $p4d -Turns @(@{ role = 'assistant'; text = 'I made one more related change.' })
    $r4d3 = Invoke-Conformance -Proj $p4d -TranscriptPath $t4d3
    if (-not $r4d3.Blocked) { Fail "Case 4d3: a changed dirty-state surface after a satisfied material packet MUST re-block. Out: $($r4d3.Out)" }
    Write-Pass "Case 4d3: a CHANGED dirty-state surface after satisfaction requires a fresh material packet"

    # ---- Case 4e: CONVERSATION-only stop after earlier material work. Handover recorded_at is current, but the
    #               latest activity bullet is older, so this is a conversation refresh and MUST NOT block.
    $p4e = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $p4e
    New-HandoverSnapshot -Proj $p4e -ChangedUserFiles 2 -ActivityOffsetSeconds -120
    $null = Invoke-Conformance -Proj $p4e -Event SessionStart
    $t4e = New-Transcript -Proj $p4e -Turns @(@{ role = 'assistant'; text = $longProse })
    $r4e = Invoke-Conformance -Proj $p4e -TranscriptPath $t4e
    if ($r4e.Blocked) { Fail "Case 4e: a conversation-only Stop with only an older material bullet MUST NOT block. Out: $($r4e.Out)" }
    Write-Pass "Case 4e: an end-of-turn conversation refresh after earlier material work does NOT block"

    # ---- Case 4f: MATERIAL retry loop. If the forced-continue response still omits the packet, the previous
    #               material block key keeps enforcing until the packet appears or the cap releases.
    $p4f = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $p4f
    New-HandoverSnapshot -Proj $p4f -ChangedUserFiles 2
    $t4f1 = New-Transcript -Proj $p4f -Turns @(@{ role = 'assistant'; text = 'I changed code and tests, stopping.' })
    $r4f1 = Invoke-Conformance -Proj $p4f -TranscriptPath $t4f1
    if (-not $r4f1.Blocked) { Fail "Case 4f: first material packet-less stop MUST block. Out: $($r4f1.Out)" }
    New-HandoverSnapshot -Proj $p4f -ChangedUserFiles 2 -ActivityOffsetSeconds -120
    $t4f2 = New-Transcript -Proj $p4f -Turns @(@{ role = 'assistant'; text = 'Still stopping without the packet.' })
    $r4f2 = Invoke-Conformance -Proj $p4f -TranscriptPath $t4f2
    if (-not $r4f2.Blocked) { Fail "Case 4f: a forced-continue response that still omits the packet MUST re-block against the existing material key. Out: $($r4f2.Out)" }
    $null = New-Declaration -Proj $p4f -Kind 'conversational' -Summary 'material work, declared'
    $t4f3 = New-Transcript -Proj $p4f -Turns @(@{ role = 'assistant'; text = 'Done.' })
    $r4f3 = Invoke-Conformance -Proj $p4f -TranscriptPath $t4f3
    if ($r4f3.Blocked) { Fail "Case 4f: rendering the material context packet must reset/release the material retry block. Out: $($r4f3.Out)" }
    Write-Pass "Case 4f: material stop-block retries until the packet is rendered, then releases"

    # ---- Case 4g / FR-056(b): the same material question OUTSIDE exact durable workshop state still owes the
    #               ordinary packet. A question-shaped turn alone must never create the exception.
    $p4g = New-Fixture -Working '' -LastAuth ''
    New-Spec -Proj $p4g
    New-HandoverSnapshot -Proj $p4g -ChangedUserFiles 3 -FileList 'AGENTS.md, CLAUDE.md, specs/001-multi-ai-arena-ui/spec.md'
    $t4g = New-Transcript -Proj $p4g -Turns @(@{ role = 'assistant'; text = $workshopQuestion })
    $r4g = Invoke-Conformance -Proj $p4g -TranscriptPath $t4g
    if (-not $r4g.Blocked -or $r4g.Out -notmatch 'declare-turn-end\.ps1') { Fail "Case 4g: a material workshop-shaped turn without exact iteration state MUST require the ordinary packet. Out: $($r4g.Out)" }
    Write-Pass "Case 4g: a workshop-shaped material turn outside exact durable workshop state still requires the five-part packet"

    # ---- Case 4h: MATERIAL after WORKSHOP COMPLETE, even if lifecycle state still has no active boundary/auth.
    #               Clean/dirty is not the rule: a new commit is material. Anchorless lifecycle state must not mask
    #               post-workshop material work merely because start-context has not advanced.
    $p4h = New-Fixture -Working '' -LastAuth ''
    New-Spec -Proj $p4h
    New-LensApplicability -Proj $p4h -Selected @('product-domain','architecture-core') -Done @('product-domain','architecture-core')
    $null = Invoke-Conformance -Proj $p4h -Event SessionStart
    New-HandoverSnapshot -Proj $p4h -NewCommits 1 -FileList '(none)'
    $t4h = New-Transcript -Proj $p4h -Turns @(@{ role = 'assistant'; text = 'I committed the hook budget fix and the repository is clean.' })
    $r4h = Invoke-Conformance -Proj $p4h -TranscriptPath $t4h
    if (-not $r4h.Blocked) { Fail "Case 4h: completed-workshop material commit MUST still block for the material packet even when start-context is pre-boundary. Out: $($r4h.Out)" }
    if ($r4h.Out -notmatch 'declare-turn-end\.ps1') { Fail "Case 4h: completed-workshop material block must demand the five-part context packet. Out: $($r4h.Out)" }
    Write-Pass "Case 4h: completed-workshop material commit still requires the five-part context packet"

    # ---- Case 4i: MATERIAL after WORKSHOP COMPLETE in a multi-feature repo. If start-context is anchorless, the
    #               active feature must come from the current Stop handover, not the first specs/* directory.
    $p4i = New-Fixture -Working '' -LastAuth ''
    $abandonedDir = Join-Path $p4i 'specs\001-abandoned-feature'
    New-Item -ItemType Directory -Path $abandonedDir -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $abandonedDir 'spec.md') -Value "# Feature Specification: Abandoned`n" -Encoding UTF8
    New-LensApplicability -Proj $p4i -FeatureRef '001-abandoned-feature' -Selected @('product-domain','architecture-core') -Done @('product-domain')
    $activeDir = Join-Path $p4i 'specs\185-host-neutral-gate-enforcement'
    New-Item -ItemType Directory -Path $activeDir -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $activeDir 'spec.md') -Value "# Feature Specification: Host-Neutral Gate Enforcement`n" -Encoding UTF8
    New-LensApplicability -Proj $p4i -FeatureRef '185-host-neutral-gate-enforcement' -Selected @('product-domain','architecture-core') -Done @('product-domain','architecture-core')
    Save-FixtureStructure -Proj $p4i -Message 'fixture multi-feature state'
    $null = Invoke-Conformance -Proj $p4i -Event SessionStart
    New-HandoverSnapshot -Proj $p4i -NewCommits 1 -FileList '(none)' -ActiveFeature '185-host-neutral-gate-enforcement'
    $t4i = New-Transcript -Proj $p4i -Turns @(@{ role = 'assistant'; text = 'I committed the verdict capture fix and refreshed the dogfood project.' })
    $r4i = Invoke-Conformance -Proj $p4i -TranscriptPath $t4i
    if (-not $r4i.Blocked) { Fail "Case 4i: handover active_feature must beat first-spec fallback; completed active feature material commit MUST block. Out: $($r4i.Out)" }
    if ($r4i.Out -notmatch 'declare-turn-end\.ps1') { Fail "Case 4i: material block must demand the five-part context packet. Out: $($r4i.Out)" }
    Write-Pass "Case 4i: handover active_feature scopes material enforcement in multi-feature pre-boundary state"

    # ==== Maintainer packet-hardening fixtures (a)-(f), 2026-07-14: the Stop packet demand keys on the TURN'S
    # ====   OWN delta (session baseline), long read-only investigations, and the unchanged boundary contract.

    # ---- Case PH-a: SHORT CONSULTATION, no writes -> no packet demand.
    $pha = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $pha
    New-HandoverSnapshot -Proj $pha -ChangedUserFiles 0
    $tha = New-Transcript -Proj $pha -Turns @(@{ role = 'user'; text = 'what does the resolver do?' }, @{ role = 'assistant'; text = 'It resolves the machinery path list from the one source of truth.' })
    $rha = Invoke-Conformance -Proj $pha -TranscriptPath $tha
    if ($rha.Blocked) { Fail "Case PH-a: a short consultation with no writes MUST NOT demand the packet. Out: $($rha.Out)" }
    Write-Pass "Case PH-a: a short consultation turn with no writes owes no packet (maintainer fixture a)"

    # ---- Case PH-b: READ-ONLY STATUS over a PRE-EXISTING dirty tree -> no packet demand. The exact 2026-07-14
    #      regression: files an earlier session left dirty made a status answer read as material and forced a
    #      duplicate five-part packet. SessionStart absorbs the surface into the baseline; the identical surface
    #      at the Stop is then NOT this turn's work.
    $phb = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $phb
    New-HandoverSnapshot -Proj $phb -ChangedUserFiles 2   # the previous session's dirty surface
    $rbBase = Invoke-Conformance -Proj $phb -Event SessionStart
    if ($rbBase.Code -ne 0) { Fail "Case PH-b: the SessionStart baseline lane must exit 0. Out: $($rbBase.Out)" }
    if (-not (Test-Path -LiteralPath (Join-Path $phb '.specrew\runtime\conformance-turn-baseline.json'))) { Fail "Case PH-b: SessionStart must persist the live turn baseline." }
    New-HandoverSnapshot -Proj $phb -ChangedUserFiles 2   # the SAME surface, refreshed at this turn's stop
    $thb = New-Transcript -Proj $phb -Turns @(@{ role = 'user'; text = 'status' }, @{ role = 'assistant'; text = 'Iteration 003 is executing; 8 tasks done, T019 in progress, validator has 40 soft warnings.' })
    $rhb = Invoke-Conformance -Proj $phb -TranscriptPath $thb
    if ($rhb.Blocked) { Fail "Case PH-b: a read-only status turn over a PRE-EXISTING dirty surface (== session baseline) MUST NOT demand the packet. Out: $($rhb.Out)" }
    Write-Pass "Case PH-b: read-only status over a pre-session dirty tree owes no packet - the SessionStart baseline absorbs foreign dirt (maintainer fixture b)"

    # ---- Case PH-prompt: Claude's real UserPromptSubmit provider path refreshes the live baseline. A same-path
    # edit afterwards is exact turn work, and the nudge may say "this turn" only in that exact mode.
    $phPrompt = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $phPrompt
    New-HandoverSnapshot -Proj $phPrompt -ChangedUserFiles 1 -FileList 'src/prompt-owned.ps1'
    $promptSession = 'prompt-owner'
    $promptStart = Invoke-Conformance -Proj $phPrompt -Event UserPromptSubmit -SessionId $promptSession
    if ($promptStart.Code -ne 0) { Fail "Case PH-prompt: Claude UserPromptSubmit baseline capture failed. Out: $($promptStart.Out)" }
    $promptBaselinePath = Get-TestSessionStatePath -Proj $phPrompt -SessionId $promptSession
    $promptBaseline = Get-Content -LiteralPath $promptBaselinePath -Raw | ConvertFrom-Json
    if ([string]$promptBaseline.capture_event -ne 'UserPromptSubmit') { Fail "Case PH-prompt: baseline was not captured by the genuine prompt event. Record: $($promptBaseline | ConvertTo-Json -Compress)" }
    [IO.File]::WriteAllText((Join-Path $phPrompt 'src/prompt-owned.ps1'), "same path, new content`n", [Text.UTF8Encoding]::new($false))
    $promptNudge = Invoke-Conformance -Proj $phPrompt -Event PostToolUse -SessionId $promptSession
    if ($promptNudge.Out -notmatch 'MATERIAL WORK IN PROGRESS this turn \(1 changed user file\(s\)') { Fail "Case PH-prompt: exact prompt-owned same-path edit did not render an exact-turn nudge. Out: $($promptNudge.Out)" }
    Write-Pass "Case PH-prompt: Claude UserPromptSubmit reaches the production provider, captures the owner baseline, and enables exact same-path turn attribution"

    # ---- Case PH-degraded: no prompt baseline means capability is absent/stale. The cooperative message is honest
    # about CURRENT worktree dirt and never claims that another session's dirty files were changed "this turn".
    $phDegraded = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $phDegraded
    New-HandoverSnapshot -Proj $phDegraded -ChangedUserFiles 2
    $degradedNudge = Invoke-Conformance -Proj $phDegraded -Event PostToolUse -SessionId 'degraded-owner'
    if ($degradedNudge.Out -notmatch 'CURRENTLY DIRTY IN THE WORKTREE \(2 user file\(s\)\)') { Fail "Case PH-degraded: missing prompt baseline did not display the degraded current-worktree message. Out: $($degradedNudge.Out)" }
    if ($degradedNudge.Out -match 'this turn') { Fail "Case PH-degraded: degraded attribution must never say 'this turn'. Out: $($degradedNudge.Out)" }
    Write-Pass "Case PH-degraded: missing prompt capability reports only current worktree dirt and never fabricates turn ownership"

    # ---- Case PH-ms: two real child sessions cross the SessionStart barrier together and retain distinct
    # baselines. Session B then owns a new exact surface through PostToolUse. Session A's routine status Stop must
    # not be billed for B's files, while B's own packet-less Stop must request exactly one context packet.
    $phms = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $phms
    New-HandoverSnapshot -Proj $phms -ChangedUserFiles 2 -FileList 'src/preexisting.ps1, tests/preexisting.tests.ps1'
    $sessionA = 't069-session-a'
    $sessionB = 't069-session-b'
    $sessionStarts = @(Invoke-BarrierSynchronizedSessionStarts -Proj $phms -SessionIds @($sessionA, $sessionB))
    if ($sessionStarts.Count -ne 2 -or @($sessionStarts | Where-Object { [int]$_.code -ne 0 }).Count -gt 0) { Fail "Case PH-ms: barrier-synchronized SessionStart calls failed: $($sessionStarts | ConvertTo-Json -Compress)" }
    $baselineA = Get-TestSessionStatePath -Proj $phms -SessionId $sessionA
    $baselineB = Get-TestSessionStatePath -Proj $phms -SessionId $sessionB
    if (-not (Test-Path -LiteralPath $baselineA -PathType Leaf) -or -not (Test-Path -LiteralPath $baselineB -PathType Leaf) -or $baselineA -eq $baselineB) { Fail 'Case PH-ms: concurrent sessions did not receive distinct owner-scoped baseline files.' }
    if (Test-Path -LiteralPath (Join-Path $phms '.specrew/runtime/conformance-turn-baseline.json') -PathType Leaf) { Fail 'Case PH-ms: production session dispatch must not write the legacy shared turn baseline.' }
    # B's turn starts first and A's LAST, on purpose - the order that beat BOTH earlier identity designs
    # (the project-wide marker, then newest-token-wins: each landed A's declaration under B). Nothing in
    # the script ranks tokens any more: each hook HANDS its session's token to its own agent in the
    # turn-start line, and the declaration below passes it back. With two sessions live, a declaration
    # without it is refused by name (turn-end-session-identity.tests.ps1 Case 1a); with it, A's lands
    # under A whatever the order.
    $startB = Invoke-Conformance -Proj $phms -Event UserPromptSubmit -SessionId $sessionB
    Start-Sleep -Milliseconds 20
    $startA = Invoke-Conformance -Proj $phms -Event UserPromptSubmit -SessionId $sessionA
    $tokenA = [regex]::Match($startA.Out, '-Token ([0-9a-f]{32})').Groups[1].Value
    $tokenB = [regex]::Match($startB.Out, '-Token ([0-9a-f]{32})').Groups[1].Value
    if ([string]::IsNullOrWhiteSpace($tokenA) -or [string]::IsNullOrWhiteSpace($tokenB) -or $tokenA -ceq $tokenB) { Fail "Case PH-ms: each session's turn start must hand its agent a distinct token. A: $($startA.Out) B: $($startB.Out)" }

    $ownedFiles = 'src/preexisting.ps1, tests/preexisting.tests.ps1, src/session-b.ps1, tests/session-b.tests.ps1'
    New-HandoverSnapshot -Proj $phms -ChangedUserFiles 4 -FileList $ownedFiles -Source 'PostToolUse'
    $postB = Invoke-Conformance -Proj $phms -Event PostToolUse -SessionId $sessionB
    if ($postB.Code -ne 0) { Fail "Case PH-ms: session B PostToolUse attribution failed. Out: $($postB.Out)" }
    if ($postB.Out -notmatch 'MATERIAL WORK IN PROGRESS this turn') { Fail "Case PH-ms: exact owner PostToolUse did not render the exact-turn message. Out: $($postB.Out)" }
    # THE ATTRIBUTION RECORD IS RETIRED (B4F-049's first member). It credited whichever session's hook
    # observed a change first, and the independent review showed a read-only session being recorded as the
    # owner of another session's edit. Attribution is the DECLARING session now, so the assertion is that
    # the record is never written - not that it names the right owner.
    if (Test-Path -LiteralPath (Join-Path $phms '.specrew/runtime/conformance-material-owner.json') -PathType Leaf) { Fail 'Case PH-ms: the retired material-owner record was written.' }

    New-HandoverSnapshot -Proj $phms -ChangedUserFiles 4 -FileList $ownedFiles -Source 'Stop'
    $statusA = New-Transcript -Proj $phms -Turns @(@{ role = 'user'; text = 'status' }, @{ role = 'assistant'; text = 'The other session is still working; I made no changes in this discussion.' })
    # Session A did nothing material. Under the old design an inference record kept it from being billed for
    # B's files; under the ruling, A says so itself - it DECLARES conversational, and the declaration is what
    # attribution now rests on. A read-only session that declares is never blocked.
    $declA = New-Declaration -Proj $phms -Kind 'conversational' -Summary 'status only; no changes by this session' -Token $tokenA
    if (-not $declA.record_written) { Fail "Case PH-ms: session A's conversational declaration was not written. $($declA | ConvertTo-Json -Compress)" }
    $stopA = Invoke-Conformance -Proj $phms -TranscriptPath $statusA -SessionId $sessionA
    if ($stopA.Blocked) { Fail "Case PH-ms: session A DECLARED conversational and must not be billed for session B's surface. Out: $($stopA.Out)" }
    $workB = New-Transcript -Proj $phms -Turns @(@{ role = 'user'; text = 'finish the repair' }, @{ role = 'assistant'; text = 'I implemented the session B repair and its tests.' })
    $stopB = Invoke-Conformance -Proj $phms -TranscriptPath $workB -SessionId $sessionB
    if (-not $stopB.Blocked) { Fail "Case PH-ms: the owning session's genuine material Stop did not request its packet. Out: $($stopB.Out)" }
    if ([regex]::Matches($stopB.Out, 'declare-turn-end\.ps1').Count -ne 1) { Fail "Case PH-ms: the owning session must receive exactly one packet request. Out: $($stopB.Out)" }
    Write-Pass 'Case PH-ms: barrier-synchronized sessions keep separate baselines; foreign work stays conversational and same-owner work requests one packet'

    # ---- Case PH-c: SUBSTANTIAL STATE-CHANGING WORK -> packet required. Same project: the surface CHANGES
    #      relative to the baseline (new files appear), the last message has no packet -> block.
    New-HandoverSnapshot -Proj $phb -ChangedUserFiles 4 -FileList 'src/provider.ps1, tests/provider.tests.ps1, src/new-module.ps1, tests/new-module.tests.ps1'
    $thc = New-Transcript -Proj $phb -Turns @(@{ role = 'user'; text = 'fix it' }, @{ role = 'assistant'; text = 'I implemented the module and its tests. Stopping here.' })
    $rhc = Invoke-Conformance -Proj $phb -TranscriptPath $thc
    if (-not $rhc.Blocked) { Fail "Case PH-c: state-changing work (surface != baseline) without the packet MUST block. Out: $($rhc.Out)" }
    if ($rhc.Out -notmatch 'declare-turn-end\.ps1') { Fail "Case PH-c: the demand must be the five-part non-boundary packet. Out: $($rhc.Out)" }
    Write-Pass "Case PH-c: substantial state-changing work still requires the five-heading packet (maintainer fixture c)"

    # ---- Case PH-e: an ALREADY VALID packet is accepted without another turn (same changed surface).
    $null = New-Declaration -Proj $phb -Kind 'conversational' -Summary 'material work, declared'
    $the = New-Transcript -Proj $phb -Turns @(@{ role = 'user'; text = 'fix it' }, @{ role = 'assistant'; text = 'Done.' })
    $rhe = Invoke-Conformance -Proj $phb -TranscriptPath $the
    if ($rhe.Blocked) { Fail "Case PH-e: a rendered five-part packet MUST be accepted without another forced turn. Out: $($rhe.Out)" }
    Write-Pass "Case PH-e: an already-valid five-part packet is accepted as-is - no duplicate turn (maintainer fixture e)"

    # ---- Case PH-b2: after the packet discharged the changed surface, a follow-up READ-ONLY turn over the
    #      (still dirty, unchanged) tree owes nothing - the baseline advanced at the discharged stop.
    New-HandoverSnapshot -Proj $phb -ChangedUserFiles 4 -FileList 'src/provider.ps1, tests/provider.tests.ps1, src/new-module.ps1, tests/new-module.tests.ps1'
    $thb2 = New-Transcript -Proj $phb -Turns @(@{ role = 'user'; text = 'thanks' }, @{ role = 'assistant'; text = 'Summarized above; nothing else changed.' })
    $rhb2 = Invoke-Conformance -Proj $phb -TranscriptPath $thb2
    if ($rhb2.Blocked) { Fail "Case PH-b2: a read-only follow-up over the SAME discharged surface MUST NOT re-demand the packet. Out: $($rhb2.Out)" }
    Write-Pass "Case PH-b2: the baseline advances at a discharged stop, so unchanged-dirty follow-ups stay quiet"

    # ---- Case PH-b3: the first Stop after a commit carries a TRANSIENT '; 1 new commit(s)' annotation. The next
    #      ordinary discussion over the exact same HEAD/files loses only that annotation. It is the same material
    #      surface and MUST stay quiet; the transient observation is not a second turn delta. This is the live
    #      DRIFT-198-I007-002 reproduction from the local-Mac discussion.
    $phb3 = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $phb3
    New-HandoverSnapshot -Proj $phb3 -ChangedUserFiles 2 -NewCommits 1 -Head 'def5678' -HeadTitle 'record substantial work'
    $null = New-Declaration -Proj $phb3 -Kind 'conversational' -Summary 'material work, declared'
    $thb3a = New-Transcript -Proj $phb3 -Turns @(@{ role = 'assistant'; text = 'Done.' })
    $rhb3a = Invoke-Conformance -Proj $phb3 -TranscriptPath $thb3a
    if ($rhb3a.Blocked) { Fail "Case PH-b3: the packet rendered for the newly observed commit MUST discharge that surface. Out: $($rhb3a.Out)" }
    New-HandoverSnapshot -Proj $phb3 -ChangedUserFiles 2 -Head 'def5678' -HeadTitle 'record substantial work'
    $thb3b = New-Transcript -Proj $phb3 -Turns @(@{ role = 'user'; text = 'what happens next?' }, @{ role = 'assistant'; text = 'The Mac test is complete; the remaining provider slots are separate.' })
    $rhb3b = Invoke-Conformance -Proj $phb3 -TranscriptPath $thb3b
    if ($rhb3b.Blocked) { Fail "Case PH-b3: disappearance of the transient new-commit annotation on the SAME HEAD/files MUST NOT fabricate another material delta. Out: $($rhb3b.Out)" }
    Write-Pass "Case PH-b3: an unchanged committed surface stays quiet when its transient new-commit annotation disappears"

    # ---- Case PH-c2: stripping the transient annotation must not hide a REAL later commit. HEAD remains in the
    #      canonical surface key, so a different HEAD still creates a new obligation even when files are unchanged.
    New-HandoverSnapshot -Proj $phb3 -ChangedUserFiles 2 -NewCommits 1 -Head 'fed9876' -HeadTitle 'second substantial change'
    $thc2 = New-Transcript -Proj $phb3 -Turns @(@{ role = 'assistant'; text = 'I committed a second substantial change.' })
    $rhc2 = Invoke-Conformance -Proj $phb3 -TranscriptPath $thc2
    if (-not $rhc2.Blocked -or $rhc2.Out -notmatch 'declare-turn-end\.ps1') { Fail "Case PH-c2: a genuinely different HEAD MUST still require the material packet. Out: $($rhc2.Out)" }
    Write-Pass "Case PH-c2: a genuinely new HEAD remains a new material surface and still requires the packet"

    # ---- Case PH-d: LONG READ-ONLY INVESTIGATION (no material delta) -> packet required. >= 15 assistant
    #      entries since the last human message = a genuinely long turn with a real re-entry cost.
    $phd = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $phd
    New-HandoverSnapshot -Proj $phd -ChangedUserFiles 0   # read-only: no user files, no commits
    $longTurns = @(@{ role = 'user'; text = 'investigate the flaky test' })
    for ($li = 1; $li -le 16; $li++) { $longTurns += @{ role = 'assistant'; text = "Investigation step $li - reading module $li and correlating the failure signature." } }
    $thd = New-Transcript -Proj $phd -Turns $longTurns
    $rhd = Invoke-Conformance -Proj $phd -TranscriptPath $thd
    if (-not $rhd.Blocked) { Fail "Case PH-d: a LONG read-only investigation (16 assistant entries) without the packet MUST block. Out: $($rhd.Out)" }
    if ($rhd.Out -notmatch 'declare-turn-end\.ps1') { Fail "Case PH-d: the long-turn demand must name the turn-end command. Out: $($rhd.Out)" }
    # and the SAME long turn, DECLARED, is accepted. A long read-only investigation owes the human an
    # end-of-turn account; what discharges it is ending the turn through the script, not producing a
    # particular shape of message.
    $null = New-Declaration -Proj $phd -Kind 'conversational' -Summary 'long read-only investigation'
    $longTurnsOk = @($longTurns[0..($longTurns.Count - 2)]) + @(@{ role = 'assistant'; text = 'Investigation complete.' })
    $thdOk = New-Transcript -Proj $phd -Turns $longTurnsOk
    $rhdOk = Invoke-Conformance -Proj $phd -TranscriptPath $thdOk
    if ($rhdOk.Blocked) { Fail "Case PH-d: the long-turn packet, once rendered, MUST be accepted. Out: $($rhdOk.Out)" }
    Write-Pass "Case PH-d: a long read-only investigation owes the packet; rendering it satisfies the demand (maintainer fixture d)"

    # ---- Cases PH-g/PH-h (2026-08-01, reproduced live in the maintainer's session): the long-turn RAW LINE
    #      count over-fires because Claude Code's transcript writer splits ONE logical assistant response into
    #      SEVERAL separate "assistant"-typed JSONL records - one per content block (thinking, text, tool_use) -
    #      all sharing the SAME top-level `message.id`. Measured directly against this session's own live
    #      transcript before writing this fixture: consecutive raw assistant lines paired up under one shared
    #      "id":"msg_..." value. PH-d's OWN fixture (above) cannot catch this: New-Transcript writes one raw
    #      line per synthetic turn with NO message.id at all, so it always modeled "N turns = N lines" and never
    #      exercised the fragmentation shape. These two cases build REAL-shaped raw JSONL directly.
    function New-RawAssistantFragmentLines {
        # ONE logical assistant message split into $FragmentCount raw JSONL records sharing one message.id -
        # the exact shape measured live. ToolCall $true makes the SECOND-TO-LAST fragment a tool_use block (a
        # real round-trip) while the LAST fragment stays text - $canAssess (below, in the provider) walks
        # backward for the last non-empty assistant `.text` across raw lines, and a message whose ONLY content
        # is thinking+tool_use (no text anywhere) leaves NOTHING for it to find. A minimum FragmentCount of 3
        # when -ToolCall is set keeps a real trailing text fragment present, matching how an actual agent turn
        # looks (reasoning, then a tool call, then closing text) rather than an unrealistic tool-only message.
        param([Parameter(Mandatory)][string]$MessageId, [int]$FragmentCount = 2, [switch]$ToolCall)
        if ($ToolCall -and $FragmentCount -lt 3) { $FragmentCount = 3 }
        $toolFragmentIndex = if ($ToolCall) { $FragmentCount - 1 } else { -1 }
        $lines = for ($f = 1; $f -le $FragmentCount; $f++) {
            $contentType = if ($f -eq $toolFragmentIndex) { 'tool_use' } elseif ($f -eq 1) { 'thinking' } else { 'text' }
            $content = switch ($contentType) {
                'tool_use' { [pscustomobject]@{ type = 'tool_use'; id = ('toolu_' + [guid]::NewGuid().ToString('N').Substring(0, 20)); name = 'Bash'; input = [pscustomobject]@{ command = 'gh run list' } } }
                'thinking' { [pscustomobject]@{ type = 'thinking'; thinking = "reasoning fragment $f for $MessageId" } }
                default { [pscustomobject]@{ type = 'text'; text = "text fragment $f for $MessageId" } }
            }
            ([pscustomobject]@{
                    parentUuid   = [guid]::NewGuid().ToString()
                    isSidechain  = $false
                    message      = [pscustomobject]@{ model = 'claude-opus-5'; id = $MessageId; type = 'message'; role = 'assistant'; content = @($content) }
                    type         = 'assistant'
                    uuid         = [guid]::NewGuid().ToString()
                    timestamp    = (Get-Date).ToUniversalTime().ToString('o')
                } | ConvertTo-Json -Depth 8 -Compress)
        }
        return $lines
    }
    function New-RawHumanLine {
        param([string]$Text = 'go')
        return (([pscustomobject]@{
                    parentUuid = $null; isSidechain = $false; promptId = [guid]::NewGuid().ToString()
                    type       = 'user'; message = [pscustomobject]@{ role = 'user'; content = $Text }
                } | ConvertTo-Json -Depth 8 -Compress))
    }
    function New-RawTranscript { param([string]$Proj, [string[]]$Lines)
        $dir = Join-Path $Proj '.specrew\runtime'; New-Item -ItemType Directory -Path $dir -Force | Out-Null
        $path = Join-Path $dir ('transcript-' + [guid]::NewGuid().ToString('N') + '.jsonl')
        [System.IO.File]::WriteAllLines($path, [string[]]$Lines, [System.Text.UTF8Encoding]::new($false))
        return $path
    }

    # ---- Case PH-g: ZERO-TOOL conversational turn. FIVE distinct logical replies, none of them a tool call,
    #      each fragmented into 3 raw lines by the transcript writer = 15 raw lines from only 5 real turns. The
    #      OLD raw-line count reads this as "long" (>= 15) with ZERO tool calls anywhere - the maintainer's live
    #      repro exactly. The FIX counts distinct message.id values: 5 < 15, so no demand.
    $phg = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $phg
    New-HandoverSnapshot -Proj $phg -ChangedUserFiles 0
    $phgLines = @(New-RawHumanLine -Text 'why does the packet fire on a plain reply?')
    for ($m = 1; $m -le 5; $m++) { $phgLines += New-RawAssistantFragmentLines -MessageId "msg_phg$m" -FragmentCount 3 }
    $thg = New-RawTranscript -Proj $phg -Lines $phgLines
    $rhg = Invoke-Conformance -Proj $phg -TranscriptPath $thg
    if ($rhg.Blocked) { Fail "Case PH-g: a ZERO-TOOL conversational turn (5 real replies, 15 raw fragment lines, 0 tool calls) MUST NOT demand the packet. Out: $($rhg.Out)" }
    Write-Pass "Case PH-g: a zero-tool conversational turn stays quiet even when transcript fragmentation inflates the raw line count past the long-turn threshold"

    # ---- Case PH-h: READ-ONLY STATUS-POLL turn. THREE real tool round-trips (e.g. `gh run list` checks), each
    #      fragmented into 5 raw lines (thinking + tool_use + more thinking/text around it) = 15 raw lines from
    #      only 3 real steps. Same over-fire shape as PH-g, with genuine tool calls present this time.
    $phh = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $phh
    New-HandoverSnapshot -Proj $phh -ChangedUserFiles 0
    $phhLines = @(New-RawHumanLine -Text 'check CI status')
    for ($m = 1; $m -le 3; $m++) { $phhLines += New-RawAssistantFragmentLines -MessageId "msg_phh$m" -FragmentCount 5 -ToolCall }
    $thh = New-RawTranscript -Proj $phh -Lines $phhLines
    $rhh = Invoke-Conformance -Proj $phh -TranscriptPath $thh
    if ($rhh.Blocked) { Fail "Case PH-h: a read-only status-poll turn (3 real tool round-trips, 15 raw fragment lines) MUST NOT demand the packet. Out: $($rhh.Out)" }
    Write-Pass "Case PH-h: a short read-only status-poll turn stays quiet even when transcript fragmentation inflates the raw line count past the long-turn threshold"

    # ---- Case PH-i: the fragmentation fix does NOT weaken the material-delta lane. A short, heavily-fragmented
    #      turn that ALSO contains a real file-changing surface still demands the packet - material=true is
    #      independent of the long-turn line-vs-id counting fix.
    $phi = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $phi
    New-HandoverSnapshot -Proj $phi -ChangedUserFiles 2
    $phiLines = @(New-RawHumanLine -Text 'fix it') + (New-RawAssistantFragmentLines -MessageId 'msg_phi1' -FragmentCount 3 -ToolCall)
    $thi = New-RawTranscript -Proj $phi -Lines $phiLines
    $rhi = Invoke-Conformance -Proj $phi -TranscriptPath $thi
    if (-not $rhi.Blocked) { Fail "Case PH-i: a short turn with a REAL material file delta MUST still demand the packet (maintainer fixture c, unaffected by the long-turn fix). Out: $($rhi.Out)" }
    if ($rhi.Out -notmatch 'declare-turn-end\.ps1') { Fail "Case PH-i: the material-delta demand is the five-part packet. Out: $($rhi.Out)" }
    Write-Pass "Case PH-i: a genuine material-delta turn still demands the packet regardless of the long-turn fragmentation fix (maintainer fixture c)"

    # ---- Case PH-j: the fix does not WEAKEN a genuinely long investigation. FIVE real tool round-trips, each
    #      fragmented into 4 raw lines = 20 raw lines but only 5 distinct ids... below is the CORRECTED analog of
    #      PH-d built the same raw way: enough DISTINCT real steps (>= 15) still demands the packet.
    $phj = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $phj
    New-HandoverSnapshot -Proj $phj -ChangedUserFiles 0
    $phjLines = @(New-RawHumanLine -Text 'investigate the flaky test across the whole suite')
    for ($m = 1; $m -le 16; $m++) { $phjLines += New-RawAssistantFragmentLines -MessageId "msg_phj$m" -FragmentCount 2 -ToolCall }
    $thj = New-RawTranscript -Proj $phj -Lines $phjLines
    $rhj = Invoke-Conformance -Proj $phj -TranscriptPath $thj
    if (-not $rhj.Blocked) { Fail "Case PH-j: 16 DISTINCT real tool round-trips MUST still demand the packet - the fix must not silence a genuinely long investigation. Out: $($rhj.Out)" }
    Write-Pass "Case PH-j: a genuinely long investigation (16 distinct real steps) still demands the packet - the fix narrows the count, it does not raise the bar"

    # ---- Case PH-f: BOUNDARY stop contract UNCHANGED - the six-section directive + the exact verdict marker,
    #      even with a session baseline on disk (the baseline lane never weakens boundary authorization).
    $phf = New-Fixture -Working 'plan' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $phf
    New-HandoverSnapshot -Proj $phf -ChangedUserFiles 2
    $null = Invoke-Conformance -Proj $phf -Event SessionStart   # baseline present; must not matter at a boundary
    $thf = New-Transcript -Proj $phf -Turns @(@{ role = 'user'; text = 'continue' }, @{ role = 'assistant'; text = 'plan.md is written; moving on.' })
    $rhf = Invoke-Conformance -Proj $phf -TranscriptPath $thf
    if (-not $rhf.Blocked) { Fail "Case PH-f: a pending-verdict boundary stop MUST still block regardless of the material baseline. Out: $($rhf.Out)" }
    # The boundary demand names the command now; the six sections are what the SCRIPT renders, not what the
    # directive dictates. The distinction from the material demand survives in the -Kind it names.
    if ($rhf.Out -notmatch 'declare-turn-end' + [char]92 + '.ps1 -Kind boundary') { Fail "Case PH-f: the boundary demand must name the turn-end command with -Kind boundary. Out: $($rhf.Out)" }
    if ($rhf.Out -notmatch 'SPECREW-VERDICT-BOUNDARY: clarify -> plan') { Fail "Case PH-f: the boundary demand carries the exact contiguous verdict marker. Out: $($rhf.Out)" }
    Write-Pass "Case PH-f: the six-section boundary contract is untouched by the packet-hardening lanes (maintainer fixture f)"

    # ---- Case 5 (reconciled 2026-07-14 to the T099/FR-040 design-N3 contract): an intake question on an IDLE
    #      conversational stop (no boundary pending, no material work) no longer pays the per-line transcript
    #      parse, so the conformance provider emits NOTHING there - the bootstrap orientation surface owns idle
    #      intake drift. This case was RED at HEAD since the T099 gate change; the fixture now asserts the
    #      ratified contract instead of the retired trigger. The intake nudge itself is proven in Case 5b on a
    #      stop that already warranted the parse.
    $p5 = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $p5
    $t5 = New-Transcript -Proj $p5 -Turns @(@{ role = 'assistant'; text = "Welcome! What would you like to build today?" })
    $r5 = Invoke-Conformance -Proj $p5 -TranscriptPath $t5
    if ($r5.Blocked) { Fail "Case 5: a short intake question is never a packet block. Out: $($r5.Out)" }
    if ($r5.Out -match 'INTAKE QUESTION') { Fail "Case 5: an idle conversational stop does not pay the parse, so no intake nudge fires there (T099/N3). Out: $($r5.Out)" }
    Write-Pass "Case 5: an idle conversational intake stop emits nothing - idle intake drift belongs to the bootstrap orientation surface (T099/FR-040 N3)"

    # ---- Case 5b: INTAKE QUESTION on a stop that ALREADY warranted the parse (material surface + rendered
    #      packet) -> the #1 redirect NUDGE still fires (the lane survives; only the idle trigger was retired).
    $p5b = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $p5b
    New-HandoverSnapshot -Proj $p5b -ChangedUserFiles 2
    # Converted (second-pass finding 7): compliance is now a DECLARATION, not a rendered packet. The subject
    # of this case - that the intake-question redirect still fires as a standalone nudge on a compliant
    # material stop - is unchanged; what discharges the stop is not.
    $null = New-Declaration -Proj $p5b -Kind 'conversational' -Summary 'material work, declared'
    $t5b = New-Transcript -Proj $p5b -Turns @(@{ role = 'assistant'; text = "Done with that.`n`nBefore I continue: what would you like to build next?" })
    $r5b = Invoke-Conformance -Proj $p5b -TranscriptPath $t5b
    if ($r5b.Blocked) { Fail "Case 5b: the stop is declared, so no block - the intake nudge must arrive as a correction, not folded into a refusal. Out: $($r5b.Out)" }
    if ($r5b.Out -notmatch 'INTAKE QUESTION') { Fail "Case 5b: an intake question on a parsed (material) stop MUST fire the #1 redirect nudge. Out: $($r5b.Out)" }
    Write-Pass "Case 5b: the intake redirect nudge still fires on a stop that warranted the parse (SC-008 #1, post-T099 shape)"

    # ---- Case 6: RAW SPEC KIT -> a cooperative NUDGE. Short message running `specify workflow`, no spec.
    $p6 = New-Fixture -Working 'plan' -LastAuth 'plan'
    $t6 = New-Transcript -Proj $p6 -Turns @(@{ role = 'assistant'; text = "I'll run: specify workflow --type feature." })
    $r6 = Invoke-Conformance -Proj $p6 -TranscriptPath $t6
    if ($r6.Out -notmatch 'RAW SPEC KIT') { Fail "Case 6: a raw 'specify workflow' invocation MUST fire the #3 redirect. Out: $($r6.Out)" }
    Write-Pass "Case 6: a raw 'specify workflow' invocation fires the #3 redirect NUDGE (SC-008 #3)"

    # ---- Case 7: LOOP-GUARD. Consecutive packet-less boundary stops block up to the cap, then degrade to a nudge
    #              (never hang); a packet-present stop resets the counter so a later advance re-blocks.
    $p7 = New-Fixture -Working 'plan' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $p7
    # DISTINCT message per dispatch - the real loop-guard scenario is the agent re-rendering DIFFERENT no-packet
    # messages (same advance), which the idempotency guard does NOT dedup (different identities). (A truly identical
    # re-fire is Case 22.)
    for ($n = 1; $n -le 3; $n++) {
        $tn = New-Transcript -Proj $p7 -Turns @(@{ role = 'assistant'; text = "plan.md written (attempt $n)." })
        $rb = Invoke-Conformance -Proj $p7 -TranscriptPath $tn
        if (-not $rb.Blocked) { Fail "Case 7: block #$n (within the cap of 3) MUST block. Out: $($rb.Out)" }
    }
    # W53 (DRIFT-199-I001-119): the FIRST capped stop is ONE more block - the announcement - because
    # the corrections below ride a channel the claude Stop hook does not deliver to the model, so a
    # silent release was invisible in the transcript ("complied" and "outlasted" read identically).
    $t7cap = New-Transcript -Proj $p7 -Turns @(@{ role = 'assistant'; text = 'plan.md written (attempt 4).' })
    $r7cap = Invoke-Conformance -Proj $p7 -TranscriptPath $t7cap
    if (-not $r7cap.Blocked) { Fail "Case 7: the FIRST capped stop must announce itself as one more block so the notice reaches the transcript. Out: $($r7cap.Out)" }
    if ($r7cap.Out -notmatch 'packet discipline capped for this session after 3 refusals') { Fail "Case 7: the announcement must carry the exact one-line notice. Out: $($r7cap.Out)" }
    $t7cap2 = New-Transcript -Proj $p7 -Turns @(@{ role = 'assistant'; text = 'plan.md written (attempt 5).' })
    $r7cap2 = Invoke-Conformance -Proj $p7 -TranscriptPath $t7cap2
    if ($r7cap2.Blocked) { Fail "Case 7: past the announcement the cap releases the stop (no hang). Out: $($r7cap2.Out)" }
    if ($r7cap2.Out -notmatch 'ENFORCEMENT STOPPED after 3 consecutive blocks') { Fail "Case 7: the capped release MUST announce that enforcement stopped and name the cap. Out: $($r7cap2.Out)" }
    if ($r7cap2.Out -notmatch 'BOUNDARY VERDICT MARKER still missing') { Fail "Case 7: over the cap, degrade to a plain marker nudge. Out: $($r7cap2.Out)" }
    # A DECLARED stop resets the counter (it was a prose packet before fix 2).
    $d7 = New-Declaration -Proj $p7 -Kind 'boundary' -From 'clarify' -To 'plan'
    $t7ok = New-Transcript -Proj $p7 -Turns @(@{ role = 'assistant'; text = [string]$d7.reply })
    $r7ok = Invoke-Conformance -Proj $p7 -TranscriptPath $t7ok
    if ($r7ok.Blocked) { Fail "Case 7: the visible authored packet must clear the block before reset is tested. $($r7ok.Out)" }
    $t7re = New-Transcript -Proj $p7 -Turns @(@{ role = 'assistant'; text = 'plan.md written (post-reset attempt).' })
    $r7reset = Invoke-Conformance -Proj $p7 -TranscriptPath $t7re
    if (-not $r7reset.Blocked) { Fail "Case 7: after a packet-present stop reset the counter, a fresh packet-less advance MUST re-block. Out: $($r7reset.Out)" }
    Write-Pass "Case 7: loop-guard - consecutive packet-less stops block up to the cap then degrade (no hang); a packet-present stop resets so a later advance re-blocks"

    # ---- Case 8: ISOLATION. A firing leaves start-context.json (the gate authority) byte-unchanged.
    $p8 = New-Fixture -Working 'plan' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $p8
    $ctx8 = Join-Path $p8 '.specrew\start-context.json'
    $before = (Get-FileHash -LiteralPath $ctx8).Hash
    $t8 = New-Transcript -Proj $p8 -Turns @(@{ role = 'assistant'; text = 'plan.md written.' })
    $null = Invoke-Conformance -Proj $p8 -TranscriptPath $t8
    if ((Get-FileHash -LiteralPath $ctx8).Hash -ne $before) { Fail "Case 8: the provider MUST NOT mutate start-context.json (the gate authority). Hash changed." }
    Write-Pass "Case 8: a firing leaves start-context.json (verdict_history / cursor) byte-unchanged - the provider is read-only to gate state (runtime-proven)"

    # ---- Case 9: MULTI-GATE-GAP marker. working 'tasks' two gates past authorized 'clarify' -> the block names the
    #              CONTIGUOUS first-unauthorized crossing clarify -> plan, never the gate-skipping plan -> tasks.
    $p9 = New-Fixture -Working 'tasks' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $p9
    $t9 = New-Transcript -Proj $p9 -Turns @(@{ role = 'assistant'; text = 'tasks.md drafted; proceeding.' })
    $r9 = Invoke-Conformance -Proj $p9 -TranscriptPath $t9
    if (-not $r9.Blocked) { Fail "Case 9: a 2-gate jump MUST block. Out: $($r9.Out)" }
    if ($r9.Out -notmatch 'SPECREW-VERDICT-BOUNDARY: clarify -> plan') { Fail "Case 9: MUST name the contiguous clarify -> plan crossing. Out: $($r9.Out)" }
    if ($r9.Out -match 'SPECREW-VERDICT-BOUNDARY: (plan -> tasks|clarify -> tasks)') { Fail "Case 9: MUST NOT name a non-contiguous crossing. Out: $($r9.Out)" }
    Write-Pass "Case 9: a multi-gate-gap block names the CONTIGUOUS clarify -> plan crossing, not a gate-skipping marker (145 F2)"

    # ---- Case 9b: MULTI-GATE-GAP rendered packet. working 'tasks' two gates past authorized 'clarify', but the
    #               rendered packet targets the FIRST unauthorized crossing clarify -> plan -> suppress and let capture bind.
    $p9b = New-Fixture -Working 'tasks' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $p9b
    $d9b = New-Declaration -Proj $p9b -Kind 'boundary' -From 'clarify' -To 'plan'
    $t9b = New-Transcript -Proj $p9b -Turns @(@{ role = 'assistant'; text = [string]$d9b.reply })
    $r9b = Invoke-Conformance -Proj $p9b -TranscriptPath $t9b
    if ($r9b.Blocked) { Fail "Case 9b: a marker for the first unauthorized crossing clarify -> plan MUST suppress even when working already jumped to tasks. Out: $($r9b.Out)" }
    Write-Pass "Case 9b: multi-gate over-advance suppresses only when the packet names the FIRST unauthorized crossing (clarify -> plan)"

    # ---- Case 9c: MULTI-GATE-GAP wrong marker. The gate-skipping plan -> tasks marker must NOT suppress; it would
    #               let the human authorize a later crossing while clarify -> plan is still missing.
    $p9c = New-Fixture -Working 'tasks' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $p9c
    # DECLARED, but for the gate-skipping crossing. The declaration is real; what it names is wrong, and that
    # is the whole point - a declaration is evidence of a render, never of the right one.
    $d9c = New-Declaration -Proj $p9c -Kind 'boundary' -From 'plan' -To 'tasks'
    $t9c = New-Transcript -Proj $p9c -Turns @(@{ role = 'assistant'; text = [string]$d9c.reply })
    $r9c = Invoke-Conformance -Proj $p9c -TranscriptPath $t9c
    if (-not $r9c.Blocked) { Fail "Case 9c: a gate-skipping plan -> tasks marker MUST NOT suppress while clarify -> plan is first unauthorized. Out: $($r9c.Out)" }
    if ($r9c.Out -notmatch 'SPECREW-VERDICT-BOUNDARY: clarify -> plan') { Fail "Case 9c: block must demand the first unauthorized clarify -> plan marker. Out: $($r9c.Out)" }
    Write-Pass "Case 9c: multi-gate over-advance rejects a later marker and demands the first unauthorized crossing"

    # ---- Case 10: STALE-PACKET still blocks. working 'tasks', authorized 'plan', a stale clarify->plan packet (to=plan)
    #               in the tail must NOT suppress the genuine plan->tasks advance (to != working).
    $p10 = New-Fixture -Working 'tasks' -LastAuth 'plan'
    New-BoundaryStageEvidence -Proj $p10
    # A STALE declaration: clarify -> plan was declared, then the work advanced to plan -> tasks.
    $d10 = New-Declaration -Proj $p10 -Kind 'boundary' -From 'clarify' -To 'plan'
    $t10 = New-Transcript -Proj $p10 -Turns @(
        @{ role = 'assistant'; text = [string]$d10.reply },
        @{ role = 'user'; text = 'approved for plan' },
        @{ role = 'assistant'; text = 'Plan approved. I have written tasks.md and am starting implementation now in earnest.' }
    )
    $r10 = Invoke-Conformance -Proj $p10 -TranscriptPath $t10
    if (-not $r10.Blocked) { Fail "Case 10: a stale clarify->plan packet (to=plan) MUST NOT suppress the genuine plan->tasks advance. Out: $($r10.Out)" }
    if ($r10.Out -notmatch 'SPECREW-VERDICT-BOUNDARY: plan -> tasks') { Fail "Case 10: the block must name the contiguous plan -> tasks crossing. Out: $($r10.Out)" }
    Write-Pass "Case 10: a STALE/unrelated packet does NOT suppress a genuine new advance - the guard matches the exact pending crossing (145 TI-2/F1)"

    # ---- Case 11: RELEVANT packet (matches pending crossing) suppresses. working 'tasks', authorized 'plan',
    #                a plan->tasks packet rendered.
    $p11 = New-Fixture -Working 'tasks' -LastAuth 'plan'
    New-BoundaryStageEvidence -Proj $p11
    $d11 = New-Declaration -Proj $p11 -Kind 'boundary' -From 'plan' -To 'tasks'
    $t11 = New-Transcript -Proj $p11 -Turns @(@{ role = 'user'; text = 'continue' }, @{ role = 'assistant'; text = [string]$d11.reply })
    $r11 = Invoke-Conformance -Proj $p11 -TranscriptPath $t11
    if ($r11.Blocked) { Fail "Case 11: a packet whose marker matches the pending crossing is a legitimate awaiting stop - MUST suppress. Out: $($r11.Out)" }
    Write-Pass "Case 11: the RELEVANT packet (plan -> tasks == pending crossing) correctly suppresses the block (guard precision)"

    # ---- Case 11b: FIRST boundary marker. With no authorized boundary and working already at clarify, the first
    #                 authorizable crossing is still intake -> specify. That exact marker suppresses.
    $p11b = New-Fixture -Working 'clarify' -LastAuth ''
    New-BoundaryStageEvidence -Proj $p11b
    $d11b = New-Declaration -Proj $p11b -Kind 'boundary' -From 'intake' -To 'specify'
    $t11b = New-Transcript -Proj $p11b -Turns @(@{ role = 'assistant'; text = [string]$d11b.reply })
    $r11b = Invoke-Conformance -Proj $p11b -TranscriptPath $t11b
    if ($r11b.Blocked) { Fail "Case 11b: first-boundary marker intake -> specify MUST suppress even when working already jumped to clarify. Out: $($r11b.Out)" }
    Write-Pass "Case 11b: first-boundary over-advance suppresses on the marker-only intake -> specify crossing"

    # ---- Case 11c: FIRST boundary wrong marker. specify -> clarify is the NEXT crossing, not the first
    #                 authorization from an empty ledger; it must block and demand intake -> specify.
    $p11c = New-Fixture -Working 'clarify' -LastAuth ''
    New-BoundaryStageEvidence -Proj $p11c
    $d11c = New-Declaration -Proj $p11c -Kind 'boundary' -From 'specify' -To 'clarify'
    $t11c = New-Transcript -Proj $p11c -Turns @(@{ role = 'assistant'; text = [string]$d11c.reply })
    $r11c = Invoke-Conformance -Proj $p11c -TranscriptPath $t11c
    if (-not $r11c.Blocked) { Fail "Case 11c: first-boundary wrong marker specify -> clarify MUST block when specify is not authorized yet. Out: $($r11c.Out)" }
    if ($r11c.Out -notmatch 'SPECREW-VERDICT-BOUNDARY: intake -> specify') { Fail "Case 11c: block must demand intake -> specify for the first unauthorized boundary. Out: $($r11c.Out)" }
    Write-Pass "Case 11c: first-boundary wrong marker is rejected; the block demands intake -> specify"

    # ---- Case 12: ENFORCEMENT DISABLED -> never blocks.
    $p12 = New-Fixture -Working 'plan' -LastAuth 'clarify' -Enabled $false
    New-BoundaryStageEvidence -Proj $p12
    $t12 = New-Transcript -Proj $p12 -Turns @(@{ role = 'assistant'; text = 'plan.md written.' })
    $r12 = Invoke-Conformance -Proj $p12 -TranscriptPath $t12
    if ($r12.Blocked) { Fail "Case 12: enforcement disabled MUST NOT block. Out: $($r12.Out)" }
    Write-Pass "Case 12: enforcement disabled does NOT block (no fabricated state; fail-open)"

    # ---- Case 13 (145 HANG-1): the consecutive-block count is keyed by the ADVANCE, with NO time window. A
    #      pre-seeded count at the cap for this advance caps regardless of elapsed time (the old epoch window let a
    #      >120s/turn loop reset to 0 forever and never cap -> an unbounded hang on a capless host).
    $p13 = New-Fixture -Working 'plan' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $p13
    $cf13 = Join-Path $p13 '.specrew\runtime\conformance-stop-block.json'
    New-Item -ItemType Directory -Path (Split-Path $cf13) -Force | Out-Null
    Set-Content -LiteralPath $cf13 -Value '{"key":"plan|clarify","count":3}' -Encoding UTF8
    $t13 = New-Transcript -Proj $p13 -Turns @(@{ role = 'assistant'; text = 'plan.md written.' })
    $r13 = Invoke-Conformance -Proj $p13 -TranscriptPath $t13
    # W53: the first capped stop is the bounded ANNOUNCEMENT block (notice + recorded fact); the cap
    # itself still caps - the SECOND capped stop releases. 145 HANG-1's concern (a count at the cap
    # must actually cap, no time window) is preserved one turn later, and the announcement cannot
    # loop because it fires only when its fact write verifies, once per fact.
    if (-not $r13.Blocked) { Fail "Case 13: the first capped stop must announce (one bounded block). Out: $($r13.Out)" }
    if ($r13.Out -notmatch 'packet discipline capped for this session after 3 refusals') { Fail "Case 13: the announcement carries the notice. Out: $($r13.Out)" }
    $t13b = New-Transcript -Proj $p13 -Turns @(@{ role = 'assistant'; text = 'plan.md written (post-announce).' })
    $r13b = Invoke-Conformance -Proj $p13 -TranscriptPath $t13b
    if ($r13b.Blocked) { Fail "Case 13: past the announcement, a count at the cap MUST release (count persists by advance, no time window). Out: $($r13b.Out)" }
    if ($r13b.Out -notmatch 'BOUNDARY VERDICT MARKER still missing') { Fail "Case 13: at the cap, degrade to the plain marker nudge. Out: $($r13b.Out)" }
    Write-Pass "Case 13: the consecutive-block count is keyed by the advance (no time window) - a count at the cap announces once then releases regardless of elapsed time (145 HANG-1 + W53)"

    # ---- Case 14 (145 HANG-2): an unpersistable counter degrades to NO block (fail-open). A directory placed at the
    #      counter file path makes the verified write fail -> the provider must NOT start an uncappable loop on a capless host.
    $p14 = New-Fixture -Working 'plan' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $p14
    New-Item -ItemType Directory -Path (Join-Path $p14 '.specrew\runtime\conformance-stop-block.json') -Force | Out-Null
    $t14 = New-Transcript -Proj $p14 -Turns @(@{ role = 'assistant'; text = 'plan.md written.' })
    $r14 = Invoke-Conformance -Proj $p14 -TranscriptPath $t14
    if ($r14.Blocked) { Fail "Case 14: an unpersistable loop-guard counter MUST fail-open (no block) - a capless host could otherwise hang. Out: $($r14.Out)" }
    Write-Pass "Case 14: an unwritable/unverifiable loop-guard counter degrades to NO block (fail-open) - never an uncappable loop (145 HANG-2)"

    # ---- Case 15 (145 F1-CC-FAIL-CLOSED): an UNREADABLE last message (no transcript / ConversationCaptureAccessor
    #      dark) degrades to NO block. We cannot claim the packet is absent without reading the message -> fail-OPEN,
    #      matching the boundary-trigger load-failure direction (never fail-closed on a missing component).
    $p15 = New-Fixture -Working 'plan' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $p15
    $r15 = Invoke-Conformance -Proj $p15 -TranscriptPath $null
    if ($r15.Blocked) { Fail "Case 15: with no readable last message the provider MUST NOT block (cannot claim the packet is absent; 145 F1-CC). Out: $($r15.Out)" }
    Write-Pass "Case 15: an unreadable last message (no transcript / CC unresolved) degrades to NO block (fail-open, never fail-closed on a missing component; 145 F1-CC)"

    # ---- Case 16 / FR-056(a,e): exact, strict feature+iteration state is sufficient by itself. This reproduces the
    #      real Copilot failure: ordinary assistant prose asks the current lens question but contains no hidden marker.
    #      The workshop remains conversational and a bounded, non-authoritative re-entry projection is retained.
    $p16 = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $p16
    New-LensApplicability -Proj $p16 -Selected @('architecture-core','data-storage') -Done @()
    $null = Invoke-Conformance -Proj $p16 -Event SessionStart
    $p16LensState = Join-Path $p16 'specs\050-host-neutral-gate\iterations\001\lens-applicability.json'
    Add-Content -LiteralPath $p16LensState -Value '' -Encoding UTF8
    New-HandoverSnapshot -Proj $p16 -ChangedUserFiles 1 -FileList 'specs/050-host-neutral-gate/iterations/001/lens-applicability.json'
    $liveWorkshopQuestion = 'Lens 1 of 8: architecture-core. The current design question is how to decompose the ingestion, approval, and publisher responsibilities. Would you rather answer the decisions together, or one at a time?'
    $t16 = New-Transcript -Proj $p16 -Turns @(@{ role = 'assistant'; text = $liveWorkshopQuestion })
    $r16a = Invoke-Conformance -Proj $p16 -TranscriptPath $t16
    $r16bDuplicate = Invoke-Conformance -Proj $p16 -TranscriptPath $t16
    if ($r16a.Blocked -or $r16a.Out -match 'declare-turn-end\.ps1') { Fail "Case 16: strict active workshop state MUST leave the unmarked current-lens question as the final visible turn. Out: $($r16a.Out)" }
    if ($r16bDuplicate.Blocked -or $r16bDuplicate.Out -match 'declare-turn-end\.ps1') { Fail "Case 16: a duplicate Stop delivery MUST remain a no-op. Out: $($r16bDuplicate.Out)" }
    $workshopHandoverPath = Join-Path $p16 '.specrew\handover\workshop-question.json'
    if (-not (Test-Path -LiteralPath $workshopHandoverPath -PathType Leaf)) { Fail 'Case 16: workshop-intermediate must persist bounded re-entry context' }
    $workshopHandover = Get-Content -LiteralPath $workshopHandoverPath -Raw | ConvertFrom-Json
    if ([string]$workshopHandover.schema -ne 'v3' -or [string]$workshopHandover.phase -ne 'lens' -or [string]$workshopHandover.feature_ref -ne '050-host-neutral-gate' -or [string]$workshopHandover.iteration_number -ne '001' -or [string]$workshopHandover.lens -ne 'architecture-core' -or [string]::IsNullOrWhiteSpace([string]$workshopHandover.artifact_path) -or [string]::IsNullOrWhiteSpace([string]$workshopHandover.question)) {
        Fail "Case 16: durable re-entry projection must retain exact artifact/feature/iteration/lens/question: $($workshopHandover | ConvertTo-Json -Compress)"
    }
    Write-Pass "Case 16: strict active iteration workshop state suppresses the generic packet without a model marker and retains durable re-entry context"

    # ---- Case 16a2 / beta3 dogfood guard: the question exemption is only for the workshop record set.
    #      A source/test/doc change in the same turn is still REPORTED rather than exempted.
    #
    #      W72 (2026-09-05) changed the FORM, not the detection. While a workshop is open the report is one
    #      sentence inside the agent's normal reply; the five-part packet is reserved for material work with
    #      NO workshop open, which tests/integration/workshop-material-packet-language.tests.ps1 asserts in
    #      both directions. This case therefore checks that the outside path is still NAMED and still owes a
    #      report - the property it was written for - without pinning the rendering it used to demand.
    $p16a2 = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $p16a2
    New-LensApplicability -Proj $p16a2 -Selected @('architecture-core','data-storage') -Done @()
    $null = Invoke-Conformance -Proj $p16a2 -Event SessionStart
    New-HandoverSnapshot -Proj $p16a2 -ChangedUserFiles 1 -FileList 'src/provider.ps1'
    $t16a2 = New-Transcript -Proj $p16a2 -Turns @(@{ role = 'assistant'; text = $liveWorkshopQuestion })
    $r16a2 = Invoke-Conformance -Proj $p16a2 -TranscriptPath $t16a2
    if (-not $r16a2.Blocked -or $r16a2.Out -notmatch 'src/provider\.ps1' -or $r16a2.Out -notmatch '(?i)design workshop is still open') { Fail "Case 16a2: a proved workshop question that also changed a non-workshop path MUST still be reported, naming the path. Out: $($r16a2.Out)" }
    if ($r16a2.Out -match '## What I Just Did') { Fail "Case 16a2: while a workshop is open the report is one sentence, not a five-part packet (W72). Out: $($r16a2.Out)" }
    Write-Pass "Case 16a2: material work outside the workshop record set wins over a proved workshop question"

    # ---- Cases 16a3/16a4 / beta3 full-walk regressions: repairable controller mistakes get a
    #      targeted workshop repair, not the generic five-part packet. This keeps the conversation
    #      readable and forces the missing machine record to be fixed before the next lens proceeds.
    $p16a3 = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $p16a3
    New-LensApplicability -Proj $p16a3 -Selected @('architecture-core','code-implementation','security-compliance') -Done @('architecture-core','code-implementation') -BindingsByLens @{ 'code-implementation' = [ordered]@{ 'http-client' = 'IHttpClientFactory' } }
    Set-Content -LiteralPath (Join-Path $p16a3 'specs\050-host-neutral-gate\implementation-rules.yml') -Value "schema_version: '1.0'" -Encoding UTF8
    New-HandoverSnapshot -Proj $p16a3 -ChangedUserFiles 1 -FileList 'specs/050-host-neutral-gate/iterations/001/lens-applicability.json'
    # WHAT MAKES A REPAIR *TARGETED* IS THAT IT NAMES THE OFFENDING TOKEN (2026-09-04).
    #
    # This asserted the literal 'lowercase stable values'. be573254 (DRIFT-199-I002-029) split the
    # refusal into name and value branches so it names WHICH half failed, and that phrase went with the
    # old single message - the guidance survives, expressed per failure mode. Swapping one literal for
    # two would re-pin renderings, which is the same mistake as the transition-table argument pin and
    # the exact-marker pin.
    #
    # The case is 'targeted repair, not a generic packet'. The not-generic half is already asserted
    # ('five-part context packet' absent). The TARGETED half is that the refusal names the specific
    # token the fixture supplied - here the value 'IHttpClientFactory' and the decision 'http-client'.
    # That is rendering-independent, survives the name/value split, and is STRONGER than the literal it
    # replaces: a refusal could carry the phrase 'lowercase stable values' while naming nothing at all,
    # and the old assertion would have passed it.
    $r16a3 = Invoke-Conformance -Proj $p16a3 -TranscriptPath (New-Transcript -Proj $p16a3 -Turns @(@{ role = 'assistant'; text = 'Lens 3: security-compliance. Should private addresses be blocked?' }))
    if (-not $r16a3.Blocked -or $r16a3.Out -notmatch 'could not be recorded cleanly' -or $r16a3.Out -notmatch 'IHttpClientFactory' -or $r16a3.Out -notmatch 'http-client' -or $r16a3.Out -match 'declare-turn-end\.ps1') { Fail "Case 16a3: invalid binding tokens need a targeted workshop repair, not a generic packet. Out: $($r16a3.Out)" }
    Write-Pass "Case 16a3: mixed-case binding tokens are repaired in place before the next lens, with no generic packet"

    $p16a4 = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $p16a4
    New-LensApplicability -Proj $p16a4 -Selected @('architecture-core','code-implementation','security-compliance') -Done @('architecture-core','code-implementation')
    New-HandoverSnapshot -Proj $p16a4 -ChangedUserFiles 1 -FileList 'specs/050-host-neutral-gate/iterations/001/lens-applicability.json'
    $r16a4 = Invoke-Conformance -Proj $p16a4 -TranscriptPath (New-Transcript -Proj $p16a4 -Turns @(@{ role = 'assistant'; text = 'Lens 3: security-compliance. Should private addresses be blocked?' }))
    if (-not $r16a4.Blocked -or $r16a4.Out -notmatch 'agreed coding rules have not been recorded' -or $r16a4.Out -notmatch 'project-provided workshop action' -or $r16a4.Out -match 'declare-turn-end\.ps1') { Fail "Case 16a4: missing code manifest needs a targeted workshop repair, not a generic packet. Out: $($r16a4.Out)" }
    Write-Pass "Case 16a4: a completed code lens cannot move on without its manifest, and no generic packet is rendered"

    # ---- Case 16a5 / Feature 207 iteration 003 T032 (FR-113; DRIFT-026): BEFORE THE FIRST BOUNDARY a workshop whose file
    #      claims to be complete, with an answer nobody typed, still stops the turn's end with the repair message. Green
    #      before T032 and after it: the check of a finished workshop is left out only in an iteration. The message names
    #      the coding rules, which is the wrong cause and known (DRIFT-026); what is held here is that the stop is there.
    $p16a5 = New-Fixture -Working '' -LastAuth ''
    New-Spec -Proj $p16a5
    New-LensApplicability -Proj $p16a5 -Selected @('architecture-core','data-storage') -Done @('architecture-core','data-storage') -FeatureOnly
    $controller16a5 = Join-Path $p16a5 'specs\050-host-neutral-gate\lens-applicability.json'
    $doc16a5 = Get-Content -LiteralPath $controller16a5 -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 20
    $doc16a5['agenda_status'] = 'confirmed'; $doc16a5['human_turn_contract'] = 'typed-turns-v1'
    foreach ($lens16a5 in @($doc16a5['workshop'].Keys)) { $doc16a5['workshop'][$lens16a5]['human_turn_receipt'] = 'receipt-nobody-typed' }
    Set-Content -LiteralPath $controller16a5 -Value ($doc16a5 | ConvertTo-Json -Depth 20) -Encoding UTF8
    [IO.Directory]::CreateDirectory((Join-Path $p16a5 '.specify')) | Out-Null
    Set-Content -LiteralPath (Join-Path $p16a5 '.specify\feature.json') -Value '{"feature_directory":"specs/050-host-neutral-gate"}' -Encoding UTF8
    New-HandoverSnapshot -Proj $p16a5 -ChangedUserFiles 1 -FileList 'specs/050-host-neutral-gate/lens-applicability.json'
    $r16a5 = Invoke-Conformance -Proj $p16a5 -TranscriptPath (New-Transcript -Proj $p16a5 -Turns @(@{ role = 'assistant'; text = 'The workshop is complete. Shall I write the spec?' }))
    if (-not $r16a5.Blocked -or $r16a5.Out -notmatch 'agreed coding rules have not been recorded') { Fail "Case 16a5: before the first boundary a complete workshop with an answer nobody typed must still get the repair message. Out: $($r16a5.Out)" }
    Write-Pass "Case 16a5: before the first boundary a workshop that claims to be complete with an answer nobody typed still gets the repair message"

    # ---- Case 16b / FR-056(d): lifecycle boundary state has precedence even when every workshop-question signal
    #      is otherwise valid. The six-section packet and exact boundary marker remain mandatory.
    $p16b = New-Fixture -Working 'plan' -LastAuth 'clarify'
    New-Spec -Proj $p16b
    New-BoundaryStageEvidence -Proj $p16b
    New-LensApplicability -Proj $p16b -Selected @('architecture-core','data-storage') -Done @()
    New-HandoverSnapshot -Proj $p16b -ChangedUserFiles 2
    $t16b = New-Transcript -Proj $p16b -Turns @(@{ role = 'assistant'; text = $workshopQuestion })
    $r16b = Invoke-Conformance -Proj $p16b -TranscriptPath $t16b
    if (-not $r16b.Blocked -or $r16b.Out -notmatch 'SPECREW-VERDICT-BOUNDARY: clarify -> plan') { Fail "Case 16b: a lifecycle boundary MUST override workshop state and demand the boundary packet. Out: $($r16b.Out)" }
    Write-Pass "Case 16b: lifecycle boundary state overrides active workshop artifacts and retains the six-section contract"

    # ---- Case 16c / FR-056(c): assistant prose is not authority in either direction. Even prose with no question,
    #      lens name, or marker cannot turn a valid active workshop pause into an ordinary hand-back.
    $p16c = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $p16c
    New-LensApplicability -Proj $p16c -Selected @('architecture-core','data-storage') -Done @()
    New-HandoverSnapshot -Proj $p16c -ChangedUserFiles 0
    $t16c = New-Transcript -Proj $p16c -Turns @(@{ role = 'assistant'; text = 'I saved the current discussion and am pausing for your response.' })
    $r16c = Invoke-Conformance -Proj $p16c -TranscriptPath $t16c
    if ($r16c.Blocked -or $r16c.Out -match 'declare-turn-end\.ps1') { Fail "Case 16c: valid active workshop state MUST suppress the generic packet independently of assistant prose. Out: $($r16c.Out)" }
    Write-Pass "Case 16c: active workshop classification is independent of assistant prose and question-tool rendering"

    # ---- Case 16d / FR-056 narrow scope: a real old iteration artifact and matching marker are still stale when
    #      active session state names another iteration. The old question cannot suppress the current Stop packet.
    $p16d = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $p16d
    New-LensApplicability -Proj $p16d -Selected @('architecture-core','data-storage') -Done @() -Iteration '002'
    New-HandoverSnapshot -Proj $p16d -ChangedUserFiles 2
    $staleIterationQuestion = $workshopQuestion.Replace('iteration=001', 'iteration=002')
    $t16d = New-Transcript -Proj $p16d -Turns @(@{ role = 'assistant'; text = $staleIterationQuestion })
    $r16d = Invoke-Conformance -Proj $p16d -TranscriptPath $t16d
    if (-not $r16d.Blocked -or $r16d.Out -notmatch 'declare-turn-end\.ps1') { Fail "Case 16d: a marker/artifact for a non-active iteration MUST NOT bypass material enforcement. Out: $($r16d.Out)" }
    Write-Pass "Case 16d: stale iteration state and its matching marker cannot suppress the active iteration's packet"

    # ---- Case 16e / live T029 regression: specify/intake has a feature-level agenda but no iteration yet. Its strict
    #      durable state, not an assistant marker, leaves the lens question as the final turn.
    $p16e = New-Fixture -Working '' -LastAuth ''
    New-Spec -Proj $p16e
    New-LensApplicability -Proj $p16e -Selected @('architecture-core','data-storage') -Done @() -FeatureOnly
    New-HandoverSnapshot -Proj $p16e -ChangedUserFiles 0
    $t16e = New-Transcript -Proj $p16e -Turns @(@{ role = 'assistant'; text = $liveWorkshopQuestion })
    $r16e = Invoke-Conformance -Proj $p16e -TranscriptPath $t16e
    if ($r16e.Blocked -or $r16e.Out -match 'declare-turn-end\.ps1') { Fail "Case 16e: a proved feature-level intake question MUST remain the final visible turn. Out: $($r16e.Out)" }
    $featureHandoverPath = Join-Path $p16e '.specrew\handover\workshop-question.json'
    if (-not (Test-Path -LiteralPath $featureHandoverPath -PathType Leaf)) { Fail 'Case 16e: feature-level workshop-intermediate must persist bounded re-entry context' }
    $featureHandover = Get-Content -LiteralPath $featureHandoverPath -Raw | ConvertFrom-Json
    if ([string]$featureHandover.scope -ne 'feature' -or [string]$featureHandover.feature_ref -ne '050-host-neutral-gate' -or -not [string]::IsNullOrWhiteSpace([string]$featureHandover.iteration_number) -or [string]$featureHandover.lens -ne 'architecture-core') {
        Fail "Case 16e: feature-level re-entry context must retain scope/feature/lens with no invented iteration: $($featureHandover | ConvertTo-Json -Compress)"
    }
Write-Pass "Case 16e: feature-level intake question stops once without a generic packet or invented iteration"

# ---- Cases 16pa-16pd / issue #3104: product-domain runs before an informed technical agenda exists. The exact
# feature-level pending-confirmation artifact is valid only in its narrow empty shape and only before lifecycle
# activation. It must keep the first question conversational without weakening boundary or stale-scope checks.

# ---- Case 16p0 / beta3 Copilot 1.0.80 walk regression: the model asked the first product-domain question before
#      creating the feature. With no feature/controller the hook cannot retain the typed answer. Refuse at that
#      first Stop and name the convergent ordering repair; do not let the human answer a question that cannot count.
$p16p0 = New-Fixture -Working '' -LastAuth ''
$t16p0 = New-Transcript -Proj $p16p0 -Turns @(@{ role = 'assistant'; text = "Product-domain — Light pass`n`nDoes this product framing match what you want?" })
$r16p0 = Invoke-Conformance -Proj $p16p0 -TranscriptPath $t16p0
if (-not $r16p0.Blocked -or $r16p0.Out -match 'declare-turn-end\.ps1') { Fail "Case 16p0: a product question before feature setup MUST get a targeted ordering correction. Out: $($r16p0.Out)" }
if ($r16p0.Out -notmatch '(?i)create the feature.*project-provided' -or
    $r16p0.Out -notmatch '(?i)show the same product question again' -or
    $r16p0.Out -match '(?i)lens-applicability|controller') {
    Fail "Case 16p0: correction must give the project-level repair without exposing workshop machinery. Out: $($r16p0.Out)"
}
if (Test-Path -LiteralPath (Join-Path $p16p0 'specs') -PathType Container) { Fail 'Case 16p0: the read-only hook must not create the feature itself' }
Write-Pass "Case 16p0: the first product question cannot outrun the feature setup needed to retain its answer"

$p16pa = New-Fixture -Working '' -LastAuth ''
New-Spec -Proj $p16pa
New-PreAgendaLensApplicability -Proj $p16pa
New-HandoverSnapshot -Proj $p16pa -ChangedUserFiles 0
$t16pa = New-Transcript -Proj $p16pa -Turns @(@{ role = 'assistant'; text = 'Who uses this product day to day, and what does the current workflow look like?' })
$r16pa = Invoke-Conformance -Proj $p16pa -TranscriptPath $t16pa
if ($r16pa.Blocked -or $r16pa.Out -match 'declare-turn-end\.ps1') { Fail "Case 16pa: strict pre-agenda product-domain state MUST leave the ordinary question visible. Out: $($r16pa.Out)" }
$preAgendaHandoverPath = Join-Path $p16pa '.specrew\handover\workshop-question.json'
if (-not (Test-Path -LiteralPath $preAgendaHandoverPath -PathType Leaf)) { Fail 'Case 16pa: pre-agenda question must persist bounded re-entry context' }
$preAgendaHandover = Get-Content -LiteralPath $preAgendaHandoverPath -Raw | ConvertFrom-Json
if ([string]$preAgendaHandover.scope -ne 'feature' -or [string]$preAgendaHandover.lens -ne 'product-domain' -or
    @($preAgendaHandover.PSObject.Properties.Name) -notcontains 'artifact_path') {
    Fail "Case 16pa: pre-agenda handover must retain exact feature/product-domain authority: $($preAgendaHandover | ConvertTo-Json -Compress)"
}
Write-Pass "Case 16pa: strict pre-agenda product-domain state suppresses the generic packet and retains exact re-entry context"

# ---- Case 16pa-agenda / beta3 Copilot 1.0.80 walk regression: the model rendered a technical agenda while the
#      product-domain files were still absent. The state therefore remained product-domain and three confirmations
#      could never mint an agenda receipt. Stop on the premature agenda itself and name the missing prior action.
$p16paAgenda = New-Fixture -Working '' -LastAuth ''
New-Spec -Proj $p16paAgenda
New-PreAgendaLensApplicability -Proj $p16paAgenda
New-HandoverSnapshot -Proj $p16paAgenda -ChangedUserFiles 0
$t16paAgenda = New-Transcript -Proj $p16paAgenda -Turns @(@{ role = 'assistant'; text = "Workshop agenda`n`nSelected lenses:`n- architecture-core (medium): choose structure`n`nSkipped lenses:`n- data-storage: no durable data`n`nDoes this agenda look right?" })
$r16paAgenda = Invoke-Conformance -Proj $p16paAgenda -TranscriptPath $t16paAgenda
if (-not $r16paAgenda.Blocked -or $r16paAgenda.Out -match 'declare-turn-end\.ps1') { Fail "Case 16pa-agenda: a technical agenda before product records exist MUST get a targeted ordering correction. Out: $($r16paAgenda.Out)" }
if ($r16paAgenda.Out -notmatch '(?i)product grounding.*recorded' -or
    $r16paAgenda.Out -notmatch '(?i)before.*technical' -or
    $r16paAgenda.Out -notmatch '(?i)do not ask.*agenda confirmation.*first' -or
    $r16paAgenda.Out -match '(?i)lens-applicability|controller') {
    Fail "Case 16pa-agenda: correction must name the true earlier prerequisite and forbid the impossible confirmation retry. Out: $($r16paAgenda.Out)"
}
Write-Pass "Case 16pa-agenda: an agenda cannot outrun the product record that changes receipt phase"

# ---- Cases 16pa0/16pa0b / beta3 manual-walk regression: the first governed-feature turn creates two paths:
#      the strict controller plus an UNTOUCHED spec template. That scaffold is workshop setup, not authored spec
#      work, so the product-domain question remains conversational. Any authored spec content restores the normal
#      material packet immediately.
$p16pa0 = New-Fixture -Working '' -LastAuth ''
Set-Content -LiteralPath (Join-Path $p16pa0 '.specrew\config.yml') -Value 'version: 1' -Encoding UTF8
New-Item -ItemType Directory -Path (Join-Path $p16pa0 '.specify\templates') -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $repoRoot 'templates\specify\templates\spec-template.md') -Destination (Join-Path $p16pa0 '.specify\templates\spec-template.md')
$null = & git -C $p16pa0 add -- .specrew/config.yml .specify/templates/spec-template.md
$null = & git -C $p16pa0 -c user.name=Fixture -c user.email=fixture@example.invalid commit --quiet -m 'fixture workshop machinery'
$p16pa0Session = 'first-scaffold-question'
$null = Invoke-Conformance -Proj $p16pa0 -TranscriptPath $null -Event SessionStart -SessionId $p16pa0Session
$p16pa0Feature = Join-Path $p16pa0 'specs\050-host-neutral-gate'
New-Item -ItemType Directory -Path $p16pa0Feature -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $p16pa0 '.specify\templates\spec-template.md') -Destination (Join-Path $p16pa0Feature 'spec.md')
& pwsh -NoProfile -File (Join-Path $repoRoot 'extensions\specrew-speckit\scripts\initialize-workshop-controller-state.ps1') -ProjectRoot $p16pa0 -FeatureRef '050-host-neutral-gate' | Out-Null
$t16pa0 = New-Transcript -Proj $p16pa0 -Turns @(@{ role = 'assistant'; text = 'Does this product framing match what you have in mind?' })
$r16pa0 = Invoke-Conformance -Proj $p16pa0 -TranscriptPath $t16pa0 -SessionId $p16pa0Session
if ($r16pa0.Blocked -or $r16pa0.Out -match 'declare-turn-end\.ps1') { Fail "Case 16pa0: untouched feature+controller scaffold MUST NOT defeat the product-domain question. Out: $($r16pa0.Out)" }
Write-Pass "Case 16pa0: untouched feature scaffold is workshop setup and the first product-domain question stays visible"

$p16pa0b = New-Fixture -Working '' -LastAuth ''
Set-Content -LiteralPath (Join-Path $p16pa0b '.specrew\config.yml') -Value 'version: 1' -Encoding UTF8
New-Item -ItemType Directory -Path (Join-Path $p16pa0b '.specify\templates') -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $repoRoot 'templates\specify\templates\spec-template.md') -Destination (Join-Path $p16pa0b '.specify\templates\spec-template.md')
$null = & git -C $p16pa0b add -- .specrew/config.yml .specify/templates/spec-template.md
$null = & git -C $p16pa0b -c user.name=Fixture -c user.email=fixture@example.invalid commit --quiet -m 'fixture workshop machinery'
$p16pa0bSession = 'authored-spec-question'
$null = Invoke-Conformance -Proj $p16pa0b -TranscriptPath $null -Event SessionStart -SessionId $p16pa0bSession
$p16pa0bFeature = Join-Path $p16pa0b 'specs\050-host-neutral-gate'
New-Item -ItemType Directory -Path $p16pa0bFeature -Force | Out-Null
Set-Content -LiteralPath (Join-Path $p16pa0bFeature 'spec.md') -Value '# Authored specification content' -Encoding UTF8
& pwsh -NoProfile -File (Join-Path $repoRoot 'extensions\specrew-speckit\scripts\initialize-workshop-controller-state.ps1') -ProjectRoot $p16pa0b -FeatureRef '050-host-neutral-gate' | Out-Null
$t16pa0b = New-Transcript -Proj $p16pa0b -Turns @(@{ role = 'assistant'; text = 'Does this product framing match what you have in mind?' })
$r16pa0b = Invoke-Conformance -Proj $p16pa0b -TranscriptPath $t16pa0b -SessionId $p16pa0bSession
# W73 (2026-09-05, maintainer ruling): SUPERSEDES THIS CASE'S ORIGINAL PREMISE. While a workshop is open,
# specs/<ref>/spec.md is not a candidate for outside-work detection AT ALL - authored or untouched, it is
# simply not watched. So 16pa0 and 16pa0b no longer differ in outcome, and that is deliberate rather than
# a lost distinction.
#
# THE PROTECTION IS NOT LOST, IT IS ELSEWHERE, which is what makes the removal safe: the specify boundary
# REFUSES while the not-yet-authored sentinel stands (tests/integration/spec-not-yet-authored.tests.ps1),
# and the specification is authored from the workshop records regardless of what sits in the file
# meanwhile. The guard removed here produced three measured harms and never once prevented anything.
#
# What this case now pins is that the silence is SCOPED: the spec is quiet, and everything else is not.
if ($r16pa0b.Out -match '(?i)design workshop is still open') { Fail "Case 16pa0b: spec.md is not watched while a workshop is open (W73), so it must produce no note. Out: $($r16pa0b.Out)" }
if ($r16pa0b.Out -match '## What I Just Did') { Fail "Case 16pa0b: and certainly no five-part packet. Out: $($r16pa0b.Out)" }
# The scope proof: the SAME fixture, with real product source touched, still reports.
New-Item -ItemType Directory -Path (Join-Path $p16pa0b 'src') -Force | Out-Null
Set-Content -LiteralPath (Join-Path $p16pa0b 'src\engine.ps1') -Value '# product source' -Encoding UTF8
New-HandoverSnapshot -Proj $p16pa0b -ChangedUserFiles 1 -FileList 'src/engine.ps1'
$r16pa0bSrc = Invoke-Conformance -Proj $p16pa0b -TranscriptPath $t16pa0b -SessionId $p16pa0bSession
if ($r16pa0bSrc.Out -notmatch 'src/engine\.ps1') { Fail "Case 16pa0b: real product source during a workshop must STILL be reported - the silence is scoped to the spec. Out: $($r16pa0bSrc.Out)" }
Write-Pass "Case 16pa0b: only the byte-identical scaffold is exempt; authored spec content still owes the material packet"

# ---- Case 16pa2 / beta3 blind-walk regression: the model scaffolded the feature and persisted
#      product-domain.md but skipped the controller initializer before asking architecture lens 1.
#      The read-only Stop detector must name the missing machine record and the exact repair, never
#      demand a generic five-part packet or silently write lifecycle authority itself.
$p16pa2 = New-Fixture -Working '' -LastAuth ''
Set-Content -LiteralPath (Join-Path $p16pa2 '.specrew\config.yml') -Value 'version: 1' -Encoding UTF8
New-Spec -Proj $p16pa2
New-HandoverSnapshot -Proj $p16pa2 -ChangedUserFiles 1 -FileList 'specs/050-host-neutral-gate/workshop/product-domain.md'
$t16pa2 = New-Transcript -Proj $p16pa2 -Turns @(@{ role = 'assistant'; text = 'Architecture-core lens: would you like to take all three decisions at once, or one at a time?' })
$r16pa2 = Invoke-Conformance -Proj $p16pa2 -TranscriptPath $t16pa2
if (-not $r16pa2.Blocked -or $r16pa2.Out -match 'declare-turn-end\.ps1') { Fail "Case 16pa2: missing machine-owned pre-agenda state MUST get the targeted repair, never the generic packet. Out: $($r16pa2.Out)" }
if ($r16pa2.Out -notmatch 'workshop setup is not ready' -or $r16pa2.Out -notmatch 'project-provided setup action' -or $r16pa2.Out -notmatch 'show the current question again') {
    Fail "Case 16pa2: targeted repair must name the situation, a project-owned recovery, and the conversational retry. Out: $($r16pa2.Out)"
}
$autoControllerPath = Join-Path $p16pa2 'specs\050-host-neutral-gate\lens-applicability.json'
if (Test-Path -LiteralPath $autoControllerPath) { Fail 'Case 16pa2: read-only conformance provider must not author workshop lifecycle state' }
Write-Pass "Case 16pa2: absent workshop controller gets an exact repair, not a duplicate five-part packet or detector-authored state"

# ---- Case 16pa3 / beta3 blind-walk regression: the empty controller exists, but the host skipped the
#      complete selected+skipped agenda and typed human confirmation, then opened architecture lens 1.
#      The targeted correction must restore that decision point without turning it into a generic packet.
$p16pa3 = New-Fixture -Working '' -LastAuth ''
Set-Content -LiteralPath (Join-Path $p16pa3 '.specrew\config.yml') -Value 'version: 1' -Encoding UTF8
New-Spec -Proj $p16pa3
New-PreAgendaLensApplicability -Proj $p16pa3
New-HandoverSnapshot -Proj $p16pa3 -ChangedUserFiles 1 -FileList 'specs/050-host-neutral-gate/workshop/product-domain.md'
$t16pa3 = New-Transcript -Proj $p16pa3 -Turns @(@{ role = 'assistant'; text = "Preparing lens 1 of 4: architecture-core`n`nArchitecture-Core Lens`n`nWould you like all three decisions at once or one at a time?" })
$r16pa3 = Invoke-Conformance -Proj $p16pa3 -TranscriptPath $t16pa3
if (-not $r16pa3.Blocked -or $r16pa3.Out -match 'declare-turn-end\.ps1') { Fail "Case 16pa3: opening lens 1 before the agenda decision MUST get a targeted correction, never the generic packet. Out: $($r16pa3.Out)" }
if ($r16pa3.Out -notmatch 'cannot start until the human has seen and confirmed its agenda' -or $r16pa3.Out -notmatch 'every skipped topic' -or
    $r16pa3.Out -notmatch 'whether to confirm or change' -or $r16pa3.Out -notmatch 'recorded through the workshop flow') {
    Fail "Case 16pa3: correction must restore selected+skipped visibility, human choice, and governed persistence without exposing machinery. Out: $($r16pa3.Out)"
}
Write-Pass "Case 16pa3: a premature technical lens restores the complete agenda decision without a duplicate packet"

$p16pb = New-Fixture -Working 'plan' -LastAuth 'clarify'
New-Spec -Proj $p16pb
New-BoundaryStageEvidence -Proj $p16pb
New-PreAgendaLensApplicability -Proj $p16pb
New-HandoverSnapshot -Proj $p16pb -ChangedUserFiles 2
$r16pb = Invoke-Conformance -Proj $p16pb -TranscriptPath (New-Transcript -Proj $p16pb -Turns @(@{ role = 'assistant'; text = 'Who uses this product?' }))
if (-not $r16pb.Blocked -or $r16pb.Out -notmatch 'SPECREW-VERDICT-BOUNDARY: clarify -> plan') { Fail "Case 16pb: a lifecycle boundary MUST override pre-agenda state. Out: $($r16pb.Out)" }
Write-Pass "Case 16pb: lifecycle boundary precedence is unchanged for pre-agenda state"

$p16pc = New-Fixture -Working '' -LastAuth ''
New-Spec -Proj $p16pc
New-PreAgendaLensApplicability -Proj $p16pc -Selected @('architecture-core')
New-HandoverSnapshot -Proj $p16pc -ChangedUserFiles 2
$r16pc = Invoke-Conformance -Proj $p16pc -TranscriptPath (New-Transcript -Proj $p16pc -Turns @(@{ role = 'assistant'; text = 'Who uses this product?' }))
if (-not $r16pc.Blocked -or $r16pc.Out -notmatch 'declare-turn-end\.ps1') { Fail "Case 16pc: malformed pending state with a selected lens MUST fail closed. Out: $($r16pc.Out)" }
Write-Pass "Case 16pc: malformed pre-agenda transition cannot suppress ordinary material Stop enforcement"

$p16pd = New-Fixture -Working '' -LastAuth ''
New-Spec -Proj $p16pd
New-PreAgendaLensApplicability -Proj $p16pd
New-Item -ItemType Directory -Path (Join-Path $p16pd 'specs\050-host-neutral-gate\iterations\001') -Force | Out-Null
New-HandoverSnapshot -Proj $p16pd -ChangedUserFiles 2
$r16pd = Invoke-Conformance -Proj $p16pd -TranscriptPath (New-Transcript -Proj $p16pd -Turns @(@{ role = 'assistant'; text = 'Who uses this product?' }))
if (-not $r16pd.Blocked -or $r16pd.Out -notmatch 'declare-turn-end\.ps1') { Fail "Case 16pd: on-disk lifecycle activation MUST invalidate feature pre-agenda suppression. Out: $($r16pd.Out)" }
Write-Pass "Case 16pd: stale feature-level pre-agenda state fails closed after iteration activation"

# ---- Case 16e2 / live Copilot regression: the rolling handover can legitimately carry the pre-intake
# placeholder `(no active feature)`. It is context, not an identity. With exactly one durable feature workshop,
# the controller must ignore the placeholder, resolve that sole feature, and keep a plain-text question conversational.
$p16e2 = New-Fixture -Working '' -LastAuth ''
New-Spec -Proj $p16e2
New-LensApplicability -Proj $p16e2 -Selected @('architecture-core','data-storage') -Done @() -FeatureOnly
New-HandoverSnapshot -Proj $p16e2 -ChangedUserFiles 0 -ActiveFeature '(no active feature)'
$t16e2 = New-Transcript -Proj $p16e2 -Turns @(@{ role = 'assistant'; text = 'Should we continue with the next architecture decision?' })
$r16e2 = Invoke-Conformance -Proj $p16e2 -TranscriptPath $t16e2
if ($r16e2.Blocked -or $r16e2.Out -match 'declare-turn-end\.ps1') { Fail "Case 16e2: a placeholder handover feature MUST NOT hide the sole durable active workshop. Out: $($r16e2.Out)" }
Write-Pass "Case 16e2: placeholder handover identity falls back only to the sole durable feature workshop"

# ---- Case 16e3: repeated load-bearing bindings are durable cross-lens truth. A later delegated/default
# lens cannot silently contradict a prior human-confirmed decision or continue to another lens.
$p16e3 = New-Fixture -Working '' -LastAuth ''
New-Spec -Proj $p16e3
$bindingFixture = @{
    'architecture-core' = [ordered]@{ 'article-initiation' = 'on-demand' }
    'integration-api' = [ordered]@{ 'article-initiation' = 'scheduled-polling' }
}
New-LensApplicability -Proj $p16e3 -Selected @('architecture-core','integration-api','devops-operations') -Done @('architecture-core','integration-api') -BindingsByLens $bindingFixture -FeatureOnly
New-HandoverSnapshot -Proj $p16e3 -ChangedUserFiles 2
$t16e3 = New-Transcript -Proj $p16e3 -Turns @(@{ role = 'assistant'; text = 'Preparing the DevOps lens now.' })
$r16e3 = Invoke-Conformance -Proj $p16e3 -TranscriptPath $t16e3
if (-not $r16e3.Blocked -or $r16e3.Out -notmatch 'two recorded answers disagree' -or $r16e3.Out -notmatch 'article-initiation' -or $r16e3.Out -match '## What I Just Did') { Fail "Case 16e3: contradictory durable bindings MUST produce only the targeted workshop reconciliation. Out: $($r16e3.Out)" }
Write-Pass "Case 16e3: cross-lens binding drift stops at targeted reconciliation without the generic packet"

# ---- Case 16f: a stale feature marker cannot redirect controller scope. The active iteration artifact wins.
    $p16f = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $p16f
    New-LensApplicability -Proj $p16f -Selected @('architecture-core','data-storage') -Done @()
    New-HandoverSnapshot -Proj $p16f -ChangedUserFiles 0
    $t16f = New-Transcript -Proj $p16f -Turns @(@{ role = 'assistant'; text = $featureWorkshopQuestion })
    $r16f = Invoke-Conformance -Proj $p16f -TranscriptPath $t16f
    if ($r16f.Blocked -or $r16f.Out -match 'declare-turn-end\.ps1') { Fail "Case 16f: model text MUST NOT redirect away from valid active iteration state. Out: $($r16f.Out)" }
    Write-Pass "Case 16f: active iteration artifact wins over a stale model-authored feature marker"

    # ---- Case 16g: the inverse model-text mismatch also has no authority. Genuine feature intake state wins over
    #      an iteration-shaped comment when no lifecycle iteration exists.
    $p16g = New-Fixture -Working '' -LastAuth ''
    New-Spec -Proj $p16g
    New-LensApplicability -Proj $p16g -Selected @('architecture-core','data-storage') -Done @() -FeatureOnly
    New-HandoverSnapshot -Proj $p16g -ChangedUserFiles 0
    $t16g = New-Transcript -Proj $p16g -Turns @(@{ role = 'assistant'; text = $workshopQuestion })
    $r16g = Invoke-Conformance -Proj $p16g -TranscriptPath $t16g
    if ($r16g.Blocked -or $r16g.Out -match 'declare-turn-end\.ps1') { Fail "Case 16g: model text MUST NOT redirect away from valid feature intake state. Out: $($r16g.Out)" }
    Write-Pass "Case 16g: feature intake artifact wins over an iteration-shaped model comment"

    # ---- Case 16h: malformed lifecycle state with a boundary but no iteration cannot fall back to feature
    #      scope. The absence of an iteration is valid only before lifecycle activation, not after identity loss.
    $p16h = New-Fixture -Working 'plan' -LastAuth 'plan'
    $ctx16hPath = Join-Path $p16h '.specrew\start-context.json'
    $ctx16h = Get-Content -LiteralPath $ctx16hPath -Raw | ConvertFrom-Json
    $ctx16h.session_state.PSObject.Properties.Remove('iteration_number')
    [IO.File]::WriteAllText($ctx16hPath, ($ctx16h | ConvertTo-Json -Depth 12), [Text.UTF8Encoding]::new($false))
    New-Spec -Proj $p16h
    New-LensApplicability -Proj $p16h -Selected @('architecture-core','data-storage') -Done @() -FeatureOnly
    New-HandoverSnapshot -Proj $p16h -ChangedUserFiles 2
    $t16h = New-Transcript -Proj $p16h -Turns @(@{ role = 'assistant'; text = $featureWorkshopQuestion })
    $r16h = Invoke-Conformance -Proj $p16h -TranscriptPath $t16h
    if (-not $r16h.Blocked -or $r16h.Out -notmatch 'declare-turn-end\.ps1') { Fail "Case 16h: active lifecycle state with missing iteration MUST NOT borrow feature workshop scope. Out: $($r16h.Out)" }
    Write-Pass "Case 16h: malformed active lifecycle state cannot borrow the feature-level workshop exception"

    # ---- Case 16i: an existing but unreadable start context cannot prove that feature intake is still
    #      pre-iteration. The feature-scope exception therefore fails closed instead of swallowing the packet.
    $p16i = New-Fixture -Working 'plan' -LastAuth 'plan'
    [IO.File]::WriteAllText((Join-Path $p16i '.specrew\start-context.json'), '{not-json', [Text.UTF8Encoding]::new($false))
    New-Spec -Proj $p16i
    New-LensApplicability -Proj $p16i -Selected @('architecture-core','data-storage') -Done @() -FeatureOnly
    New-HandoverSnapshot -Proj $p16i -ChangedUserFiles 2
    $t16i = New-Transcript -Proj $p16i -Turns @(@{ role = 'assistant'; text = $featureWorkshopQuestion })
    $r16i = Invoke-Conformance -Proj $p16i -TranscriptPath $t16i
    if (-not $r16i.Blocked -or $r16i.Out -notmatch 'declare-turn-end\.ps1') { Fail "Case 16i: unreadable start context MUST NOT prove the feature-level workshop exception. Out: $($r16i.Out)" }
    Write-Pass "Case 16i: unreadable start context fails closed for the feature-level workshop exception"

    # ---- Case 16j: an absent start context is valid only for genuinely pre-iteration intake. Durable numeric
    #      iteration state on disk proves lifecycle activation even when a host was launched outside specrew start.
    $p16j = New-Fixture -Working '' -LastAuth ''
    Remove-Item -LiteralPath (Join-Path $p16j '.specrew\start-context.json') -Force
    New-Spec -Proj $p16j
    New-LensApplicability -Proj $p16j -Selected @('architecture-core','data-storage') -Done @() -FeatureOnly
    New-Item -ItemType Directory -Path (Join-Path $p16j 'specs\050-host-neutral-gate\iterations\001') -Force | Out-Null
    New-HandoverSnapshot -Proj $p16j -ChangedUserFiles 2
    $t16j = New-Transcript -Proj $p16j -Turns @(@{ role = 'assistant'; text = $featureWorkshopQuestion })
    $r16j = Invoke-Conformance -Proj $p16j -TranscriptPath $t16j
    if (-not $r16j.Blocked -or $r16j.Out -notmatch 'declare-turn-end\.ps1') { Fail "Case 16j: on-disk iteration truth MUST prevent feature-scope suppression when start context is absent. Out: $($r16j.Out)" }
    Write-Pass "Case 16j: on-disk numeric iteration truth fails closed when start context is absent"

    # ---- Cases 16k-16o: incomplete or corrupt completion evidence never suppresses the packet. These are the
    #      stable-finish guarantees: completion requires the full structured record AND its durable Markdown file,
    #      in selected order, from a uniquely selected agenda with readable JSON.
    $p16k = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $p16k
    New-LensApplicability -Proj $p16k -Selected @('architecture-core','data-storage') -Done @()
    $loosePath = Join-Path $p16k 'specs\050-host-neutral-gate\iterations\001\lens-applicability.json'
    [IO.File]::WriteAllText($loosePath, '{"workshop_intake":true,"confirmation_required":true,"selected":["architecture-core","data-storage"],"workshop":{"architecture-core":{"moved_on":true}}}', [Text.UTF8Encoding]::new($false))
    New-HandoverSnapshot -Proj $p16k -ChangedUserFiles 2
    $r16k = Invoke-Conformance -Proj $p16k -TranscriptPath (New-Transcript -Proj $p16k -Turns @(@{ role = 'assistant'; text = $liveWorkshopQuestion }))
    if (-not $r16k.Blocked -or $r16k.Out -notmatch 'declare-turn-end\.ps1') { Fail "Case 16k: a loose moved_on flag MUST fail closed. Out: $($r16k.Out)" }
    Write-Pass "Case 16k: a moved_on flag without the full completion contract cannot suppress normal Stop behavior"

    $p16l = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $p16l
    New-LensApplicability -Proj $p16l -Selected @('architecture-core','data-storage') -Done @('architecture-core')
    Remove-Item -LiteralPath (Join-Path $p16l 'specs\050-host-neutral-gate\iterations\001\workshop\architecture-core.md') -Force
    New-HandoverSnapshot -Proj $p16l -ChangedUserFiles 2
    $r16l = Invoke-Conformance -Proj $p16l -TranscriptPath (New-Transcript -Proj $p16l -Turns @(@{ role = 'assistant'; text = $liveWorkshopQuestion }))
    if (-not $r16l.Blocked -or $r16l.Out -notmatch 'declare-turn-end\.ps1') { Fail "Case 16l: a completed record without its Markdown artifact MUST fail closed. Out: $($r16l.Out)" }
    Write-Pass "Case 16l: structured completion without its durable lens record cannot suppress normal Stop behavior"

    $p16m = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $p16m
    New-LensApplicability -Proj $p16m -Selected @('architecture-core','architecture-core') -Done @()
    New-HandoverSnapshot -Proj $p16m -ChangedUserFiles 2
    $r16m = Invoke-Conformance -Proj $p16m -TranscriptPath (New-Transcript -Proj $p16m -Turns @(@{ role = 'assistant'; text = $liveWorkshopQuestion }))
    if (-not $r16m.Blocked -or $r16m.Out -notmatch 'declare-turn-end\.ps1') { Fail "Case 16m: duplicate selected lenses MUST fail closed. Out: $($r16m.Out)" }
    Write-Pass "Case 16m: an ambiguous duplicate lens agenda cannot suppress normal Stop behavior"

    $p16n = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $p16n
    New-LensApplicability -Proj $p16n -Selected @('architecture-core','data-storage') -Done @('data-storage')
    New-HandoverSnapshot -Proj $p16n -ChangedUserFiles 2
    $r16n = Invoke-Conformance -Proj $p16n -TranscriptPath (New-Transcript -Proj $p16n -Turns @(@{ role = 'assistant'; text = $liveWorkshopQuestion }))
    if (-not $r16n.Blocked -or $r16n.Out -notmatch 'declare-turn-end\.ps1') { Fail "Case 16n: out-of-order completion MUST fail closed. Out: $($r16n.Out)" }
    Write-Pass "Case 16n: out-of-order completion cannot suppress normal Stop behavior"

    $p16o = New-Fixture -Working 'plan' -LastAuth 'plan'
    New-Spec -Proj $p16o
    New-LensApplicability -Proj $p16o -Selected @('architecture-core','data-storage') -Done @()
    [IO.File]::WriteAllText((Join-Path $p16o 'specs\050-host-neutral-gate\iterations\001\lens-applicability.json'), '{not-json', [Text.UTF8Encoding]::new($false))
    New-HandoverSnapshot -Proj $p16o -ChangedUserFiles 2
    $r16o = Invoke-Conformance -Proj $p16o -TranscriptPath (New-Transcript -Proj $p16o -Turns @(@{ role = 'assistant'; text = $liveWorkshopQuestion }))
    if (-not $r16o.Blocked -or $r16o.Out -notmatch 'declare-turn-end\.ps1') { Fail "Case 16o: malformed applicability JSON MUST fail closed. Out: $($r16o.Out)" }
    Write-Pass "Case 16o: malformed durable workshop state cannot suppress normal Stop behavior"

    # ---- Case 17: workshop COMPLETE (all selected lenses done -> remaining = 0) cannot prove an intermediate pause;
    #      a real boundary stop blocks again.
    $p17 = New-Fixture -Working 'plan' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $p17
    New-Spec -Proj $p17
    New-LensApplicability -Proj $p17 -Selected @('product-domain','data-storage') -Done @('product-domain','data-storage')
    $t17 = New-Transcript -Proj $p17 -Turns @(@{ role = 'assistant'; text = 'spec.md written; plan.md drafted.' })
    $r17 = Invoke-Conformance -Proj $p17 -TranscriptPath $t17
    if (-not $r17.Blocked) { Fail "Case 17: with the workshop COMPLETE (remaining=0), a real boundary silent-advance MUST block. Out: $($r17.Out)" }
    Write-Pass "Case 17: completed workshop state cannot suppress a lifecycle boundary"

    # ---- Case 18 (#3 negation guard): the contract's OWN prohibition prose ('do NOT run the raw `specify.exe
    #      workflow`') must NOT fire the #3 redirect (no spec, no pending -> only #3 could fire).
    $p18 = New-Fixture -Working 'plan' -LastAuth 'plan'
    $t18 = New-Transcript -Proj $p18 -Turns @(@{ role = 'assistant'; text = 'Per the contract, I will do NOT run the raw `specify.exe workflow` automation - I will use the governed flow.' })
    $r18 = Invoke-Conformance -Proj $p18 -TranscriptPath $t18
    if ($r18.Out -match 'RAW SPEC KIT') { Fail "Case 18: the contract's prohibition prose ('do NOT run the raw `specify.exe workflow`') MUST NOT fire #3 (negation guard). Out: $($r18.Out)" }
    Write-Pass "Case 18: the contract's own 'do NOT run the raw specify.exe workflow' prohibition prose does NOT false-fire #3 (negation guard; dogfood)"

    # ---- Case 19 (ANTIGRAVITY DOGFOOD GAP): at a BOUNDARY, the six section HEADERS alone do NOT authorize the
    #      crossing - the verdict MARKER captures the verdict. A weak host rendered the headers but NO marker, so the
    #      gate stayed un-authorized (last_authorized=none) while the header check wrongly suppressed the block. Now a
    #      headers-without-marker boundary stop MUST block (demand the marker so the verdict gets captured).
    $packetNoMarker = ($realPacket -replace '(?m)^.*SPECREW-VERDICT-BOUNDARY.*$', '')  # 6 headers, NO marker (strip the whole marker line)
    # Guard the fixture's DISCRIMINATING properties (145 TI-1): >=4 headers preserved AND the marker stripped, so a
    # future strip-regex drift that ate the headers cannot silently degrade this into a Case-1 (0-header) duplicate.
    $hdrs19 = @('What I Just Did', 'Why I Stopped', 'What Needs Your Review', 'What Happens Next', 'Discussion Prompts', 'What I Need From You')
    $h19 = (@($hdrs19) | Where-Object { $packetNoMarker -match [regex]::Escape($_) }).Count
    if ($h19 -lt 4) { Fail "Case 19 fixture INVALID: expected >=4 section headers preserved, got $h19 (the strip-regex ate the headers - this case would silently become a Case-1 dup)" }
    if ($packetNoMarker -match 'SPECREW-VERDICT-BOUNDARY') { Fail "Case 19 fixture INVALID: the verdict marker was NOT stripped (the case would not test the headers-without-marker path)" }
    $p19 = New-Fixture -Working 'plan' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $p19
    # RESTORED THROUGH THE REAL PRODUCER (second-pass finding 6). The prose fixture above still proves its
    # own shape, but the hook no longer reads prose, so headers-without-marker in a MESSAGE blocked for the
    # missing declaration whatever the marker did - the case was inert. Its subject is real and now
    # reachable the honest way: the declaration script rendering a boundary from a pending-stop artifact that
    # carries NO marker line. That declaration names the right crossing and renders no marker, so verdict
    # capture would have nothing to read - and it must be refused, not credited.
    $t19 = New-Transcript -Proj $p19 -Turns @(@{ role = 'user'; text = 'continue' }, @{ role = 'assistant'; text = $packetNoMarker })
    $r19 = Invoke-Conformance -Proj $p19 -TranscriptPath $t19
    if (-not $r19.Blocked) { Fail "Case 19: prose headers with no declaration MUST block. Out: $($r19.Out)" }
    # the real subject: a DECLARED boundary whose artifact had no marker line
    New-PendingVerdictStop -Proj $p19 -From 'clarify' -To 'plan'
    $stop19 = Join-Path $p19 '.specrew\runtime\pending-verdict-stop.md'
    $stop19Text = Get-Content -LiteralPath $stop19 -Raw -Encoding UTF8
    $stop19Text = ($stop19Text -split "`r?`n" | Where-Object { $_ -notmatch 'SPECREW-VERDICT-BOUNDARY' -and $_ -notmatch 'Marker last line exactly' }) -join [Environment]::NewLine
    [IO.File]::WriteAllText($stop19, $stop19Text, [Text.UTF8Encoding]::new($false))
    $d19 = New-Declaration -Proj $p19 -Kind 'boundary' -Summary 'declared without a marker' -PacketText $packetNoMarker
    if (-not $d19.record_written) { Fail "Case 19: the marker-less boundary declaration was not written. $($d19 | ConvertTo-Json -Compress)" }
    if ([string]$d19.reply -match 'SPECREW-VERDICT-BOUNDARY') { Fail "Case 19 fixture INVALID: the rendered text carries a marker, so the case would not test the missing-marker path. Text: $($d19.text)" }
    $t19b = New-Transcript -Proj $p19 -Turns @(@{ role = 'user'; text = 'continue' }, @{ role = 'assistant'; text = [string]$d19.reply })
    $r19b = Invoke-Conformance -Proj $p19 -TranscriptPath $t19b
    if (-not $r19b.Blocked) { Fail "Case 19: a DECLARED boundary that rendered NO marker MUST still block - the declaration names the crossing but verdict capture would have nothing to read. Out: $($r19b.Out)" }
    if ($r19b.Out -notmatch 'SPECREW-VERDICT-BOUNDARY: clarify -> plan') { Fail "Case 19: the block must demand the contiguous verdict marker. Out: $($r19b.Out)" }
    Write-Pass "Case 19 (restored): a declared boundary with NO marker still BLOCKS - the marker, not the declaration's crossing name, is what verdict capture reads; reached through the real producer, not a prose fixture"

    # ---- Case 20 (145 OB-1): workshop validation must scope to the ACTIVE feature. A DIFFERENT abandoned feature
    #      whose lens workshop still has lenses remaining MUST NOT affect the ACTIVE feature's boundary block.
    $p20 = New-Fixture -Working 'plan' -LastAuth 'clarify'  # ACTIVE feature 050 at a real boundary; NO lens-applicability of its own
    New-BoundaryStageEvidence -Proj $p20
    $abDir = Join-Path $p20 'specs\049-abandoned'
    New-Item -ItemType Directory -Path $abDir -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $abDir 'spec.md') -Value '# abandoned feature' -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $abDir 'lens-applicability.json') -Value (([ordered]@{ workshop_intake = $true; confirmation_required = $true; selected = @('product-domain', 'architecture-core', 'data-storage'); workshop = [ordered]@{} }) | ConvertTo-Json -Depth 6) -Encoding UTF8
    $t20 = New-Transcript -Proj $p20 -Turns @(@{ role = 'assistant'; text = 'plan.md written; proceeding.' })
    $r20 = Invoke-Conformance -Proj $p20 -TranscriptPath $t20
    if (-not $r20.Blocked) { Fail "Case 20: a DIFFERENT abandoned feature's in-progress workshop MUST NOT affect the ACTIVE feature's boundary block (145 OB-1 cross-feature scope leak). Out: $($r20.Out)" }
    Write-Pass "Case 20: an abandoned feature's unfinished workshop does not affect the active feature's enforcement"

    # ---- Case 21 (145 TI-2): a #3 raw-Spec-Kit hit concurrent with a FIRING boundary block folds the redirect INTO
    #      the block directive (the standalone-nudge path is covered by Case 6; the fold-into-block path was not).
    $p21 = New-Fixture -Working 'plan' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $p21
    $t21 = New-Transcript -Proj $p21 -Turns @(@{ role = 'assistant'; text = 'I will now invoke specify workflow --type feature to scaffold the next phase.' })
    $r21 = Invoke-Conformance -Proj $p21 -TranscriptPath $t21
    if (-not $r21.Blocked) { Fail "Case 21: the boundary block should fire. Out: $($r21.Out)" }
    if ($r21.Out -notmatch 'do NOT run the raw') { Fail "Case 21: a #3 hit concurrent with a firing block MUST fold the redirect into the block directive. Out: $($r21.Out)" }
    Write-Pass "Case 21: a #3 raw-Spec-Kit hit concurrent with a firing boundary block FOLDS the redirect into the block directive (fold coverage; 145 TI-2)"

    # ---- Case 22 (IDEMPOTENCY): a DUPLICATE hook fire for the SAME message (identical transcript + boundary state)
    #      within the dedup window is a no-op - the stop blocks ONCE; the re-fire does not re-block (maintainer 2026-06-21).
    $p22 = New-Fixture -Working 'plan' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $p22
    $t22 = New-Transcript -Proj $p22 -Turns @(@{ role = 'assistant'; text = 'plan.md written.' })
    $r22a = Invoke-Conformance -Proj $p22 -TranscriptPath $t22
    $r22b = Invoke-Conformance -Proj $p22 -TranscriptPath $t22  # identical re-fire (same transcript content + state)
    if (-not $r22a.Blocked) { Fail "Case 22: the first fire of a boundary stop MUST block. Out: $($r22a.Out)" }
    if ($r22b.Blocked) { Fail "Case 22: a DUPLICATE fire for the same message MUST be idempotent (no second block). Out: $($r22b.Out)" }
    Write-Pass "Case 22: a duplicate hook fire for the same message is idempotent - blocks once, the re-fire is a no-op (maintainer 2026-06-21)"

    # ---- Case 23 (145 SC-2 / IDEMP-2): the idempotency dedup FILE failing must FAIL-OPEN - a corrupt or unwritable
    #      conformance-last-fire.json still lets a genuine boundary stop BLOCK (dedup disabled, never skip-or-hang).
    $p23 = New-Fixture -Working 'plan' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $p23
    New-Item -ItemType Directory -Path (Join-Path $p23 '.specrew\runtime') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $p23 '.specrew\runtime\conformance-last-fire.json') -Value '{ not valid json ::' -Encoding UTF8  # corrupt read
    $t23 = New-Transcript -Proj $p23 -Turns @(@{ role = 'assistant'; text = 'plan.md written.' })
    $r23 = Invoke-Conformance -Proj $p23 -TranscriptPath $t23
    if (-not $r23.Blocked) { Fail "Case 23: a CORRUPT conformance-last-fire.json must fail-open (the boundary stop still blocks). Out: $($r23.Out)" }
    $p23b = New-Fixture -Working 'plan' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $p23b
    New-Item -ItemType Directory -Path (Join-Path $p23b '.specrew\runtime\conformance-last-fire.json') -Force | Out-Null  # a DIRECTORY at the file path -> unwritable
    $t23b = New-Transcript -Proj $p23b -Turns @(@{ role = 'assistant'; text = 'plan.md written.' })
    $r23b = Invoke-Conformance -Proj $p23b -TranscriptPath $t23b
    if (-not $r23b.Blocked) { Fail "Case 23: an UNWRITABLE conformance-last-fire.json (directory at the path) must fail-open (still blocks). Out: $($r23b.Out)" }
    Write-Pass "Case 23: a corrupt / unwritable idempotency dedup file fails OPEN - the boundary stop still blocks (dedup disabled, never skip-or-hang; 145 SC-2)"

    # ---- Case 24 (145 IDEMP-1 regression): two genuinely-DIFFERENT boundary messages whose trailing 40+ transcript
    #      entries are IDENTICAL (the distinguishing assistant text is >40 entries back) MUST get different identities
    #      and both block - the identity uses the ROLE-AWARE last-assistant message, not a coarse tail-40 that collides.
    $trail24 = @(1..45 | ForEach-Object { @{ role = 'user'; text = 'identical trailing tool/user entry' } })
    $p24 = New-Fixture -Working 'plan' -LastAuth 'clarify'
    New-BoundaryStageEvidence -Proj $p24
    $t24a = New-Transcript -Proj $p24 -Turns (@(@{ role = 'assistant'; text = 'MESSAGE A: plan.md written, no packet.' }) + $trail24)
    $t24b = New-Transcript -Proj $p24 -Turns (@(@{ role = 'assistant'; text = 'MESSAGE B: a different summary, still no packet.' }) + $trail24)
    $r24a = Invoke-Conformance -Proj $p24 -TranscriptPath $t24a
    $r24b = Invoke-Conformance -Proj $p24 -TranscriptPath $t24b
    if (-not $r24a.Blocked) { Fail "Case 24: stop A (boundary, no marker) MUST block. Out: $($r24a.Out)" }
    if (-not $r24b.Blocked) { Fail "Case 24: stop B (a DIFFERENT boundary message with identical trailing 40+ entries) MUST also block - it must NOT be falsely deduped against A (145 IDEMP-1). Out: $($r24b.Out)" }
    Write-Pass "Case 24: two distinct boundary messages with identical trailing 40+ entries get DIFFERENT identities and BOTH block - no false dedup via tail-40 collision (145 IDEMP-1)"

    Write-Host "`n=== conformance-detection.tests.ps1: all assertions passed ===" -ForegroundColor Green
    exit 0
}
finally {
    Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction SilentlyContinue
    if ($null -eq $priorModulePath) { Remove-Item Env:\SPECREW_MODULE_PATH -ErrorAction SilentlyContinue } else { $env:SPECREW_MODULE_PATH = $priorModulePath }
}
