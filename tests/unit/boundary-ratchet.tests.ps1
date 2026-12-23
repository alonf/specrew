# Paired honesty tests for the F-198 iteration-002 governance core (FR-001..FR-005,
# NFR-007): the ratchet refuses abuse AND permits the legitimate paths; the cycle-reset
# pending crossing works; retroactive authorizations are recorded distinctly and are
# idempotent on re-fire. Fixtures use TEMP project roots only (hardening-gate
# condition-b: never this session's live .specrew state).
#
# The FR-003 validator checks (state-advance-without-verdict WARN + the
# skipped-boundary-unreconciled FAIL discriminator) consume Get-SpecrewUnreconciledBoundary
# and Get-SpecrewPendingBoundaryCrossing directly (run-2594b7b5 review catches: the earlier
# inline field copies were cycle-blind); this file proves those shared primitives, incl. the
# cycle-scoped matcher every authorization read routes through.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
. (Join-Path $repoRoot 'extensions\specrew-speckit\scripts\shared-governance.ps1')
. (Join-Path $repoRoot 'tests\support\cited-typed-turn.ps1')
$script:failCount = 0

function Write-Pass { param([string]$Message) Write-Host "PASS: $Message" -ForegroundColor Green }
function Write-Fail { param([string]$Message) Write-Host "FAIL: $Message" -ForegroundColor Red; $script:failCount++ }

function New-RatchetFixture {
    param(
        [string]$WorkingBoundary,
        [string]$LastAuthorized,
        [object[]]$History = @(),
        # Feature 207 E201: the commit the session record was written at (the staleness rule reads it).
        [string]$SessionCommit = 'aaaaaaaa'
    )
    $root = Join-Path ([System.IO.Path]::GetTempPath()) ("ratchet-fixture-{0}" -f [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Force -Path (Join-Path $root '.specrew') | Out-Null
    # Feature 203 T013 (B5F-066): a verdict the hook captured from the transcript is used only when the human typed it. Each
    # such entry gets its own typed turn in this fixture project - a real-shaped transcript record and the turn's ledger row -
    # and cites it by turn_identity. Entries are copied, because one history list feeds several fixtures.
    $History = @(foreach ($h in @($History)) {
            if ($h -is [System.Collections.IDictionary] -and [string]$h['evidence_source'] -ceq 'hook-captured-from-transcript') {
                $copy = [ordered]@{}
                foreach ($key in $h.Keys) { $copy[$key] = $h[$key] }
                $copy['turn_identity'] = [string](New-SpecrewTypedTurnFixture -ProjectRoot $root -Text ([string]$h['verdict_text'])).TurnIdentity
                $copy
            }
            else { $h }
        })
    $context = [ordered]@{
        schema = 'v2'
        boundary_enforcement = [ordered]@{
            enabled = $true
            last_authorized_boundary = $LastAuthorized
            pending_next_boundary = $null
            policy_classes = [ordered]@{
                specify = 'human-judgment-required'; clarify = 'human-judgment-required'
                plan = 'human-judgment-required'; tasks = 'human-judgment-required'
                'before-implement' = 'human-judgment-required'; 'review-signoff' = 'human-judgment-required'
                retro = 'human-judgment-required'; 'iteration-closeout' = 'human-judgment-required'
                'feature-closeout' = 'human-judgment-required'
            }
            verdict_history = @($History)
            bypass_history = @()
        }
        generated_at_utc = '2026-07-11T00:00:00Z'
        session_state = [ordered]@{
            active = $true
            boundary_type = $WorkingBoundary
            feature_ref = 'fixture-feature'
            iteration_number = '001'
            auth_commit_hash = $SessionCommit
            recorded_at = '2026-07-11T00:00:00Z'
        }
    }
    $context | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $root '.specrew\start-context.json') -Encoding UTF8
    $root
}

function New-HistoryEntry {
    param([string]$From, [string]$To, [string]$Hash = 'bbbbbbbb1234')
    [ordered]@{
        from_boundary = $From; to_boundary = $To
        verdict_text = "approved for $To"; authorizing_human = 'unattributed'
        recorded_at = '2026-07-11T00:00:00Z'; auth_commit_hash = $Hash
        evidence_source = 'hook-captured-from-transcript'; kind = 'standard'
    }
}

Write-Host "Test 1: authorized working boundary -> clean (no unreconciled state)"
$fx = New-RatchetFixture -WorkingBoundary 'plan' -LastAuthorized 'plan' -History @(New-HistoryEntry -From 'clarify' -To 'plan')
$un = Get-SpecrewUnreconciledBoundary -ProjectRoot $fx
if ($null -ne $un) { Write-Fail "expected clean, got unreconciled '$($un.Boundary)'" } else { Write-Pass "authorized crossing reads clean" }
$gate = Invoke-SpecrewBoundaryRatchetGate -ProjectRoot $fx -RequestedBoundary 'tasks'
if ($gate -ne $true) { Write-Fail "gate should pass on a clean state" } else { Write-Pass "gate passes the next advance on a clean state" }
Remove-Item -Recurse -Force $fx

Write-Host "Test 2: unauthorized crossing detected with the revert anchor"
$fx = New-RatchetFixture -WorkingBoundary 'tasks' -LastAuthorized 'plan' -History @(New-HistoryEntry -From 'clarify' -To 'plan' -Hash 'cafecafe9999')
$un = Get-SpecrewUnreconciledBoundary -ProjectRoot $fx
if ($null -eq $un -or $un.Boundary -ne 'tasks' -or $un.RevertAnchor -ne 'cafecafe9999') { Write-Fail "expected unreconciled 'tasks' with anchor cafecafe9999, got: $($un | ConvertTo-Json -Compress)" }
else { Write-Pass "unauthorized 'tasks' detected; revert anchor is the newest authorized commit" }

Write-Host "Test 3: re-sync of the SAME unauthorized boundary passes (idempotent re-record, F-174)"
$gate = Invoke-SpecrewBoundaryRatchetGate -ProjectRoot $fx -RequestedBoundary 'tasks'
if ($gate -ne $true) { Write-Fail "same-boundary re-sync must pass" } else { Write-Pass "same-boundary re-sync passes" }

Write-Host "Test 3b: recognized v1 pre-bootstrap state reaches first-arrival recordability path"
$legacy = Join-Path ([System.IO.Path]::GetTempPath()) ('ratchet-legacy-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path (Join-Path $legacy '.specrew') -Force | Out-Null
[System.IO.File]::WriteAllText(
    (Join-Path $legacy '.specrew\start-context.json'),
    ([ordered]@{ schema = 'v1'; session_state = [ordered]@{ active = $true; boundary_type = 'specify' } } | ConvertTo-Json -Depth 8),
    [System.Text.UTF8Encoding]::new($false))
$gate = Invoke-SpecrewBoundaryRatchetGate -ProjectRoot $legacy -RequestedBoundary 'specify'
if ($gate -ne $true) { Write-Fail 'recognized v1 pre-bootstrap state must reach the first-arrival recordability path' } else { Write-Pass 'recognized v1 pre-bootstrap state is distinct from a malformed authorization ledger' }
Remove-Item -Recurse -Force $legacy

Write-Host "Test 4: a SECOND advance refuses loudly, consumer-legible (paired: abuse fails)"
$threw = $false
try { Invoke-SpecrewBoundaryRatchetGate -ProjectRoot $fx -RequestedBoundary 'before-implement' | Out-Null }
catch {
    $threw = $true
    $msg = $_.Exception.Message
    if ($msg -notmatch "'tasks'" -or $msg -notmatch "'before-implement'") { Write-Fail "refusal must name both boundaries: $msg" }
    elseif ($msg -notmatch 'approve or decline' -or $msg -notmatch 'roll back' -or $msg -notmatch 'cafecafe') { Write-Fail "refusal must teach both doors + the anchor: $msg" }
    elseif ($msg -match 'T0\d\d|F-19\d|proposal|FR-\d|D-19|SPECREW-VERDICT') { Write-Fail "refusal leaks internal identifiers: $msg" }
    else { Write-Pass "second advance refused; message names both boundaries, both doors, the anchor, zero internal identifiers" }
}
if (-not $threw) { Write-Fail "second advance did not throw" }
Remove-Item -Recurse -Force $fx

Write-Host "Test 5: non-canonical and non-judgment working boundaries never latch"
$fx = New-RatchetFixture -WorkingBoundary 'implement' -LastAuthorized 'before-implement' -History @(New-HistoryEntry -From 'tasks' -To 'before-implement')
$un = Get-SpecrewUnreconciledBoundary -ProjectRoot $fx
if ($null -ne $un) { Write-Fail "a non-canonical alias (implement) must not latch" } else { Write-Pass "non-canonical alias (implement) does not latch or crash the ratchet" }
Remove-Item -Recurse -Force $fx
$fx = New-RatchetFixture -WorkingBoundary 'clarify' -LastAuthorized 'specify' -History @(New-HistoryEntry -From $null -To 'specify')
@(
    'boundary_enforcement:'
    '  policy_classes:'
    '    clarify: future-policy'
) | Set-Content (Join-Path $fx '.specrew\config.yml') -Encoding UTF8
$un = Get-SpecrewUnreconciledBoundary -ProjectRoot $fx
if ($null -ne $un) { Write-Fail "a non-human-judgment-classed boundary must not latch, got: $($un | ConvertTo-Json -Compress)" } else { Write-Pass "non-human-judgment-classed boundary (clarify, future-policy via config.yml - the real policy seam) does not latch the ratchet" }
Remove-Item -Recurse -Force $fx

Write-Host "Test 6: cycle reset - pending crossing for a new iteration (field bug, 2026-07-11)"
$pc = Get-SpecrewPendingBoundaryCrossing -LastAuthorizedBoundary 'iteration-closeout' -WorkingBoundary 'plan'
if (-not $pc.HasPendingVerdict -or $pc.PendingFromBoundary -ne 'iteration-closeout' -or $pc.PendingToBoundary -ne 'plan') { Write-Fail "cycle reset must yield iteration-closeout -> plan, got: $($pc | ConvertTo-Json -Compress)" }
else { Write-Pass "iteration-closeout -> plan pending crossing exists for the new cycle" }
$pc2 = Get-SpecrewPendingBoundaryCrossing -LastAuthorizedBoundary 'iteration-closeout' -WorkingBoundary 'before-implement'
if (-not $pc2.HasPendingVerdict -or $pc2.PendingToBoundary -ne 'plan' -or -not $pc2.IsMultiBoundaryGap) { Write-Fail "deep new-cycle working boundary must ask plan first with a multi-gap flag, got: $($pc2 | ConvertTo-Json -Compress)" }
else { Write-Pass "deep new-cycle crossing asks the earliest cycle boundary first (multi-gap flagged)" }

Write-Host "Test 7: cycle-reset authorization does not throw backward + records kind"
$fx = New-RatchetFixture -WorkingBoundary 'plan' -LastAuthorized 'iteration-closeout' -History @(New-HistoryEntry -From 'retro' -To 'iteration-closeout')
Add-SpecrewBoundaryAuthorization -ProjectRoot $fx -CurrentBoundary 'iteration-closeout' -AuthorizedBoundary 'plan' -AuthorizingHuman 'fixture-human' -VerdictText 'approved for plan' -AuthCommitHash 'dddddddd' -EvidenceSource 'human-confirmed-at-resume' -OutOfBandReason 'fixture directly exercises the cycle-reset writer outside hook capture' -Kind 'retroactive' | Out-Null
$state = Get-Content (Join-Path $fx '.specrew\start-context.json') -Raw | ConvertFrom-Json
$newest = @($state.boundary_enforcement.verdict_history)[-1]
if ($newest.to_boundary -ne 'plan' -or $newest.kind -ne 'retroactive') { Write-Fail "cycle-reset authorization must record to=plan kind=retroactive, got: $($newest | ConvertTo-Json -Compress)" }
else { Write-Pass "iteration-closeout -> plan authorization recorded with kind=retroactive (no backward throw)" }

Write-Host "Test 8: re-fired authorization for the cursor boundary is a no-op (no duplicate entry)"
$countBefore = @((Get-Content (Join-Path $fx '.specrew\start-context.json') -Raw | ConvertFrom-Json).boundary_enforcement.verdict_history).Count
Add-SpecrewBoundaryAuthorization -ProjectRoot $fx -CurrentBoundary 'iteration-closeout' -AuthorizedBoundary 'plan' -AuthorizingHuman 'fixture-human' -VerdictText 'approved for plan' -EvidenceSource 'human-confirmed-at-resume' -OutOfBandReason 'fixture replays the same direct cycle-reset authorization' -Kind 'retroactive' | Out-Null
$countAfter = @((Get-Content (Join-Path $fx '.specrew\start-context.json') -Raw | ConvertFrom-Json).boundary_enforcement.verdict_history).Count
if ($countAfter -ne $countBefore) { Write-Fail "re-fired authorization appended a duplicate ($countBefore -> $countAfter)" } else { Write-Pass "re-fired authorization is a no-op" }
Remove-Item -Recurse -Force $fx

Write-Host "Test 9: primitive purity - same inputs, same answer"
$fx = New-RatchetFixture -WorkingBoundary 'tasks' -LastAuthorized 'plan' -History @(New-HistoryEntry -From 'clarify' -To 'plan')
$a = Get-SpecrewUnreconciledBoundary -ProjectRoot $fx
$b = Get-SpecrewUnreconciledBoundary -ProjectRoot $fx
if (($a | ConvertTo-Json -Compress) -ne ($b | ConvertTo-Json -Compress)) { Write-Fail "primitive is not pure" } else { Write-Pass "primitive returns identical results on identical state" }
Remove-Item -Recurse -Force $fx

Write-Host "Test 10: DEC-198-GOV-002 regression - a PRIOR cycle's same-named approval must not reconcile this cycle's crossing"
# The exact field shape (2026-07-11): iteration 001 closed with an authorized retro,
# the cycle reset into 002, 002 advanced to review-signoff, and its retro crossing was
# recorded but NOT yet human-authorized. The name-matching scan let 001's retro entry
# satisfy 002's retro, and the closeout sync passed a gate that had to refuse.
$fieldHistory = @(
    (New-HistoryEntry -From 'before-implement' -To 'review-signoff' -Hash 'c0c0c0c00001'),
    (New-HistoryEntry -From 'review-signoff' -To 'retro' -Hash 'c0c0c0c00002'),
    (New-HistoryEntry -From 'retro' -To 'iteration-closeout' -Hash 'c0c0c0c00003'),
    (New-HistoryEntry -From 'iteration-closeout' -To 'plan' -Hash 'c0c0c0c00004'),
    (New-HistoryEntry -From 'plan' -To 'tasks' -Hash 'c0c0c0c00005'),
    (New-HistoryEntry -From 'tasks' -To 'before-implement' -Hash 'c0c0c0c00006'),
    (New-HistoryEntry -From 'before-implement' -To 'review-signoff' -Hash 'c0c0c0c00007')
)
$fx = New-RatchetFixture -WorkingBoundary 'retro' -LastAuthorized 'review-signoff' -History $fieldHistory
$un = Get-SpecrewUnreconciledBoundary -ProjectRoot $fx
if ($null -eq $un -or $un.Boundary -ne 'retro') { Write-Fail "prior-cycle retro entry reconciled the current crossing (cycle-blind), got: $($un | ConvertTo-Json -Compress)" }
else { Write-Pass "current-cycle retro stays unreconciled despite the prior cycle's same-named approval" }
$threw = $false
try { Invoke-SpecrewBoundaryRatchetGate -ProjectRoot $fx -RequestedBoundary 'iteration-closeout' | Out-Null }
catch { $threw = $true; if ($_.Exception.Message -notmatch "'retro'" -or $_.Exception.Message -notmatch "'iteration-closeout'") { Write-Fail "refusal must name both boundaries: $($_.Exception.Message)" } else { Write-Pass "the closeout advance refuses while the current-cycle retro awaits its verdict (the field sequence, now caught)" } }
if (-not $threw) { Write-Fail "the closeout advance passed over an unreconciled current-cycle retro (the field failure reproduced)" }
Remove-Item -Recurse -Force $fx

Write-Host "Test 11: same-cycle reconciliation still works, incl. a lagging cursor (paired: legitimate path passes)"
$sameCycle = $fieldHistory + @(New-HistoryEntry -From 'review-signoff' -To 'retro' -Hash 'c0c0c0c00008')
$fx = New-RatchetFixture -WorkingBoundary 'retro' -LastAuthorized 'review-signoff' -History $sameCycle
$un = Get-SpecrewUnreconciledBoundary -ProjectRoot $fx
if ($null -ne $un) { Write-Fail "a same-cycle retro authorization (after the cycle-reset edge) must reconcile even with a lagging cursor, got: $($un | ConvertTo-Json -Compress)" }
else { Write-Pass "same-cycle authorization reconciles; lagging-cursor defensive read preserved" }
$gate = Invoke-SpecrewBoundaryRatchetGate -ProjectRoot $fx -RequestedBoundary 'iteration-closeout'
if ($gate -ne $true) { Write-Fail "gate should pass once the current-cycle crossing is reconciled" } else { Write-Pass "gate passes the closeout advance after same-cycle reconciliation" }
Remove-Item -Recurse -Force $fx

Write-Host "Test 12: unreadable ledger identity fails CLOSED - loud hard fail, never silent-clean (paired: abuse cannot fail open)"
$corrupt = $fieldHistory + @(New-HistoryEntry -From 'review-signoff' -To 'not-a-boundary' -Hash 'c0c0c0c00009')
$fx = New-RatchetFixture -WorkingBoundary 'retro' -LastAuthorized 'review-signoff' -History $corrupt
$threw = $false
try { Get-SpecrewUnreconciledBoundary -ProjectRoot $fx | Out-Null }
catch {
    $threw = $true
    if ($_.Exception.Message -notmatch 'ledger' -or $_.Exception.Message -notmatch 'not-a-boundary') { Write-Fail "the hard fail must name the ledger and the offending value: $($_.Exception.Message)" }
    elseif ($_.Exception.Message -match 'T0\d\d|F-19\d|proposal|FR-\d') { Write-Fail "the hard fail leaks internal identifiers: $($_.Exception.Message)" }
    else { Write-Pass "unreadable ledger identity hard-fails loud, naming the offending value, zero internal identifiers" }
}
if (-not $threw) { Write-Fail "unreadable ledger identity was read as clean (fail open) - the pre-fix behavior" }
$threw = $false
try { Invoke-SpecrewBoundaryRatchetGate -ProjectRoot $fx -RequestedBoundary 'iteration-closeout' | Out-Null }
catch { $threw = $true }
if (-not $threw) { Write-Fail "the ratchet gate passed on an unreadable ledger (fail open)" } else { Write-Pass "the ratchet gate refuses to advance over an unreadable ledger" }
Remove-Item -Recurse -Force $fx

Write-Host "Test 13: live gate (Test-SpecrewBoundaryAuthorization) is cycle-scoped - the run-2594b7b5 reviewer repro"
# The reviewer's exact live repro: cursor=iteration-closeout (cycle closed, nothing since),
# a single prior-cycle clarify->plan entry with a human. The gate authorized it (name match
# across unscoped history). It must BLOCK: a closed cycle authorizes nothing further.
$fx = New-RatchetFixture -WorkingBoundary 'plan' -LastAuthorized 'iteration-closeout' -History @(New-HistoryEntry -From 'clarify' -To 'plan' -Hash 'a1a1a1a10001')
$auth = Test-SpecrewBoundaryAuthorization -ProjectRoot $fx -CurrentBoundary 'clarify' -RequestedBoundary 'plan'
if ([bool]$auth.Authorized) { Write-Fail "prior-cycle clarify->plan entry authorized the new cycle's crossing (the reviewer's live repro, cycle-blind)" }
else { Write-Pass "closed-cycle cursor blocks the prior-cycle name match (Decision: $($auth.Decision))" }
Remove-Item -Recurse -Force $fx
# Paired legitimate path: the same-cycle authorization (the cycle-reset edge itself) authorizes.
$fx = New-RatchetFixture -WorkingBoundary 'plan' -LastAuthorized 'plan' -History @(
    (New-HistoryEntry -From 'retro' -To 'iteration-closeout' -Hash 'a1a1a1a10002'),
    (New-HistoryEntry -From 'iteration-closeout' -To 'plan' -Hash 'a1a1a1a10003')
)
$auth = Test-SpecrewBoundaryAuthorization -ProjectRoot $fx -CurrentBoundary 'iteration-closeout' -RequestedBoundary 'plan'
if (-not [bool]$auth.Authorized) { Write-Fail "the current cycle's own reset-edge authorization must authorize, got Decision: $($auth.Decision)" }
else { Write-Pass "the same-cycle reset-edge authorization authorizes the gate" }
Remove-Item -Recurse -Force $fx

Write-Host "Test 14: first crossing of a NEW cycle - no reset edge recorded yet, prior cycle cannot leak forward"
# History ends at the prior cycle's closeout (no iteration-closeout->plan edge exists yet).
# The primitive must report the new cycle's plan crossing unreconciled even though a
# prior-cycle plan entry exists further back.
$fx = New-RatchetFixture -WorkingBoundary 'plan' -LastAuthorized 'iteration-closeout' -History @(
    (New-HistoryEntry -From 'clarify' -To 'plan' -Hash 'b2b2b2b20001'),
    (New-HistoryEntry -From 'plan' -To 'tasks' -Hash 'b2b2b2b20002'),
    (New-HistoryEntry -From 'retro' -To 'iteration-closeout' -Hash 'b2b2b2b20003')
)
$un = Get-SpecrewUnreconciledBoundary -ProjectRoot $fx
if ($null -eq $un -or $un.Boundary -ne 'plan') { Write-Fail "first-crossing-of-new-cycle must stay unreconciled, got: $($un | ConvertTo-Json -Compress)" }
else { Write-Pass "new-cycle first crossing stays unreconciled; the prior cycle's plan entry cannot leak forward" }
Remove-Item -Recurse -Force $fx

Write-Host "Test 15: prior cycle's closeout entry cannot reconcile the current cycle's closeout crossing"
# Mid-cycle entries exist for the current cycle, its closeout is unauthorized; the prior
# cycle's retro->iteration-closeout entry sits further back. The closeout-terminator rule
# must stop the walk instead of matching across the cycle edge.
$fx = New-RatchetFixture -WorkingBoundary 'iteration-closeout' -LastAuthorized 'retro' -History @(
    (New-HistoryEntry -From 'retro' -To 'iteration-closeout' -Hash 'c3c3c3c30001'),
    (New-HistoryEntry -From 'iteration-closeout' -To 'plan' -Hash 'c3c3c3c30002'),
    (New-HistoryEntry -From 'plan' -To 'tasks' -Hash 'c3c3c3c30003'),
    (New-HistoryEntry -From 'review-signoff' -To 'retro' -Hash 'c3c3c3c30004')
)
$un = Get-SpecrewUnreconciledBoundary -ProjectRoot $fx
if ($null -eq $un -or $un.Boundary -ne 'iteration-closeout') { Write-Fail "the prior cycle's closeout entry reconciled the current closeout crossing, got: $($un | ConvertTo-Json -Compress)" }
else { Write-Pass "current-cycle closeout stays unreconciled; the prior cycle's closeout entry stops the walk" }
# Paired legitimate path: the current cycle's own closeout authorization reconciles.
$fx2 = New-RatchetFixture -WorkingBoundary 'iteration-closeout' -LastAuthorized 'iteration-closeout' -History @(
    (New-HistoryEntry -From 'iteration-closeout' -To 'plan' -Hash 'c3c3c3c30005'),
    (New-HistoryEntry -From 'plan' -To 'tasks' -Hash 'c3c3c3c30006'),
    (New-HistoryEntry -From 'retro' -To 'iteration-closeout' -Hash 'c3c3c3c30007')
)
$un2 = Get-SpecrewUnreconciledBoundary -ProjectRoot $fx2
if ($null -ne $un2) { Write-Fail "the current cycle's own closeout authorization must reconcile, got: $($un2 | ConvertTo-Json -Compress)" }
else { Write-Pass "the current cycle's own closeout authorization reconciles" }
Remove-Item -Recurse -Force $fx, $fx2

Write-Host "Test 16: post-closeout sync lag - cursor at the new cycle's plan, working record still at iteration-closeout"
# The field shape after a cycle turns over: the capture moved the cursor to plan (new cycle)
# while session_state still says iteration-closeout (mechanical sync lags the capture). The
# closing cycle's closeout IS authorized (the entry just below the reset edge); the primitive
# must read this as CLEAN, not refuse the plan sync as a skipped closeout.
$fx = New-RatchetFixture -WorkingBoundary 'iteration-closeout' -LastAuthorized 'plan' -History @(
    (New-HistoryEntry -From 'review-signoff' -To 'retro' -Hash 'd4d4d4d40001'),
    (New-HistoryEntry -From 'retro' -To 'iteration-closeout' -Hash 'd4d4d4d40002'),
    (New-HistoryEntry -From 'iteration-closeout' -To 'plan' -Hash 'd4d4d4d40003')
)
$un = Get-SpecrewUnreconciledBoundary -ProjectRoot $fx
if ($null -ne $un) { Write-Fail "authorized closeout below its own exit edge must read clean, got: $($un | ConvertTo-Json -Compress)" }
else { Write-Pass "post-closeout sync lag reads clean; the plan sync is not falsely refused" }
$gate = Invoke-SpecrewBoundaryRatchetGate -ProjectRoot $fx -RequestedBoundary 'plan'
if ($gate -ne $true) { Write-Fail "the plan sync must pass on the lag shape" } else { Write-Pass "ratchet passes the new cycle's plan sync on the lag shape" }
Remove-Item -Recurse -Force $fx
# Paired abuse: the same lag shape but the closing cycle's closeout was NEVER authorized -
# only a prior cycle's closeout entry exists further back. Must stay unreconciled.
$fx = New-RatchetFixture -WorkingBoundary 'iteration-closeout' -LastAuthorized 'plan' -History @(
    (New-HistoryEntry -From 'retro' -To 'iteration-closeout' -Hash 'd4d4d4d40004'),
    (New-HistoryEntry -From 'iteration-closeout' -To 'plan' -Hash 'd4d4d4d40005'),
    (New-HistoryEntry -From 'plan' -To 'tasks' -Hash 'd4d4d4d40006'),
    (New-HistoryEntry -From 'iteration-closeout' -To 'plan' -Hash 'd4d4d4d40007')
)
$un = Get-SpecrewUnreconciledBoundary -ProjectRoot $fx
if ($null -eq $un -or $un.Boundary -ne 'iteration-closeout') { Write-Fail "an unauthorized closeout must stay unreconciled across the lag shape, got: $($un | ConvertTo-Json -Compress)" }
else { Write-Pass "unauthorized closeout stays unreconciled: the prior cycle's closeout cannot leak through the exit edge" }
Remove-Item -Recurse -Force $fx

Write-Host "Test 18: E201 - a working boundary left at a closed cycle's closeout is stale, not waiting, however far the new cycle went"
# The downstream shape (beta43): after the closeout approval the authorization writer's rebind carried the crossing's
# working boundary iteration-closeout through every later approval. Test 16 holds the one-approval case; two or more
# approvals past the closeout lost the match, and every sync was refused as a waiting closeout although it was approved.
$fx = New-RatchetFixture -WorkingBoundary 'iteration-closeout' -LastAuthorized 'before-implement' -SessionCommit 'e2e2e2e20002' -History @(
    (New-HistoryEntry -From 'review-signoff' -To 'retro' -Hash 'e2e2e2e20001'),
    (New-HistoryEntry -From 'retro' -To 'iteration-closeout' -Hash 'e2e2e2e20002'),
    (New-HistoryEntry -From 'iteration-closeout' -To 'plan' -Hash 'e2e2e2e20003'),
    (New-HistoryEntry -From 'plan' -To 'tasks' -Hash 'e2e2e2e20004'),
    (New-HistoryEntry -From 'tasks' -To 'before-implement' -Hash 'e2e2e2e20005')
)
$un = Get-SpecrewUnreconciledBoundary -ProjectRoot $fx
if ($null -ne $un) { Write-Fail "a closeout approved and passed by three approvals of the next cycle must read stale, not waiting, got: $($un | ConvertTo-Json -Compress)" }
else { Write-Pass "the closed cycle's closeout, passed by the next cycle's approvals, is not a waiting step" }
$gateOk = $false
try { $gateOk = (Invoke-SpecrewBoundaryRatchetGate -ProjectRoot $fx -RequestedBoundary 'review-signoff') -eq $true } catch { Write-Host "  refused: $($_.Exception.Message)" }
if (-not $gateOk) { Write-Fail "the review-signoff sync must pass on the stale shape" } else { Write-Pass "the ratchet lets the review-signoff sync through on the stale shape" }
Remove-Item -Recurse -Force $fx
# Control (the reviewer session's counterexample): a fresh cycle's plan crossing right after a closeout approval. Plan's
# newest approval is the previous cycle's, followed only by that cycle's own closeout - nothing of a later cycle - so the
# crossing is waiting and a further advance is refused.
$fx = New-RatchetFixture -WorkingBoundary 'plan' -LastAuthorized 'iteration-closeout' -SessionCommit 'e2e2e2e20011' -History @(
    (New-HistoryEntry -From 'iteration-closeout' -To 'plan' -Hash 'e2e2e2e20011'),
    (New-HistoryEntry -From 'plan' -To 'tasks' -Hash 'e2e2e2e20012'),
    (New-HistoryEntry -From 'review-signoff' -To 'retro' -Hash 'e2e2e2e20013'),
    (New-HistoryEntry -From 'retro' -To 'iteration-closeout' -Hash 'e2e2e2e20014')
)
$un = Get-SpecrewUnreconciledBoundary -ProjectRoot $fx
if ($null -eq $un -or $un.Boundary -ne 'plan') { Write-Fail "a new cycle's plan crossing must stay waiting, got: $($un | ConvertTo-Json -Compress)" }
else { Write-Pass "the new cycle's plan crossing is waiting: the previous cycle's plan approval does not cover it" }
$refused = $false
try { Invoke-SpecrewBoundaryRatchetGate -ProjectRoot $fx -RequestedBoundary 'tasks' | Out-Null } catch { $refused = $true }
if (-not $refused) { Write-Fail "advancing past the waiting plan must be refused" } else { Write-Pass "advancing past the waiting plan is refused" }
Remove-Item -Recurse -Force $fx
# Control: the same downstream shape, but this cycle's closeout was never approved (no closeout entry at all).
$fx = New-RatchetFixture -WorkingBoundary 'iteration-closeout' -LastAuthorized 'before-implement' -History @(
    (New-HistoryEntry -From 'review-signoff' -To 'retro' -Hash 'e2e2e2e20021'),
    (New-HistoryEntry -From 'iteration-closeout' -To 'plan' -Hash 'e2e2e2e20022'),
    (New-HistoryEntry -From 'plan' -To 'tasks' -Hash 'e2e2e2e20023'),
    (New-HistoryEntry -From 'tasks' -To 'before-implement' -Hash 'e2e2e2e20024')
)
$un = Get-SpecrewUnreconciledBoundary -ProjectRoot $fx
if ($null -eq $un -or $un.Boundary -ne 'iteration-closeout') { Write-Fail "a closeout never approved must stay waiting, got: $($un | ConvertTo-Json -Compress)" }
else { Write-Pass "a closeout never approved stays waiting on the same shape" }
Remove-Item -Recurse -Force $fx
# Control: an approved closeout, then a cycle that started, and then a SECOND cycle start with no closeout approved in
# between. The second start implies a closeout nobody approved, so the crossing is waiting (Test 16's paired abuse,
# carried two approvals further).
$fx = New-RatchetFixture -WorkingBoundary 'iteration-closeout' -LastAuthorized 'tasks' -SessionCommit 'e2e2e2e20031' -History @(
    (New-HistoryEntry -From 'retro' -To 'iteration-closeout' -Hash 'e2e2e2e20031'),
    (New-HistoryEntry -From 'iteration-closeout' -To 'plan' -Hash 'e2e2e2e20032'),
    (New-HistoryEntry -From 'plan' -To 'tasks' -Hash 'e2e2e2e20033'),
    (New-HistoryEntry -From 'iteration-closeout' -To 'plan' -Hash 'e2e2e2e20034'),
    (New-HistoryEntry -From 'plan' -To 'tasks' -Hash 'e2e2e2e20035')
)
$un = Get-SpecrewUnreconciledBoundary -ProjectRoot $fx
if ($null -eq $un -or $un.Boundary -ne 'iteration-closeout') { Write-Fail "a second cycle start with no closeout approved since the first must stay waiting, got: $($un | ConvertTo-Json -Compress)" }
else { Write-Pass "a second cycle start without an approved closeout keeps the closeout waiting" }
Remove-Item -Recurse -Force $fx

Write-Host "Test 19: E213 - a stale reading opens no more than the one step past the newest human-approved arrival"
# Round 10's finding-19c9a53186ac28cb: the stale reading rested on the record's commit, which the agent can write. A record
# rewritten to an exact copy of a genuinely approved occurrence (its commit, its re-derived crossing id) passes every
# check against that occurrence's authority facts, so the stale reading itself cannot be made unforgeable. What it opens
# is limited instead: under a stale reading the ratchet allows only the newest human-approved arrival in the ledger's
# history (P) and the step after it.
function Get-RatchetAnswer([string]$Root, [string]$Requested) {
    try { if ((Invoke-SpecrewBoundaryRatchetGate -ProjectRoot $Root -RequestedBoundary $Requested) -eq $true) { return 'allowed' } ; return 'not-true' }
    catch { return ('refused: ' + $_.Exception.Message) }
}
# (a) The finding's scenario: iteration 2 waits at its unapproved retro (review-signoff approved), and the record has been
# rewritten to iteration 1's approved retro, at that approval's commit. P = review-signoff, so only retro may be recorded.
$fx = New-RatchetFixture -WorkingBoundary 'retro' -LastAuthorized 'review-signoff' -SessionCommit 'f3f3f3f30001' -History @(
    (New-HistoryEntry -From 'review-signoff' -To 'retro' -Hash 'f3f3f3f30001'),
    (New-HistoryEntry -From 'retro' -To 'iteration-closeout' -Hash 'f3f3f3f30002'),
    (New-HistoryEntry -From 'iteration-closeout' -To 'plan' -Hash 'f3f3f3f30003'),
    (New-HistoryEntry -From 'plan' -To 'tasks' -Hash 'f3f3f3f30004'),
    (New-HistoryEntry -From 'tasks' -To 'before-implement' -Hash 'f3f3f3f30005'),
    (New-HistoryEntry -From 'before-implement' -To 'review-signoff' -Hash 'f3f3f3f30006')
)
foreach ($skip in 'iteration-closeout', 'feature-closeout') {
    $answer = Get-RatchetAnswer -Root $fx -Requested $skip
    if ($answer -notmatch "^refused: .*the earlier 'retro' step is still waiting for your approval") { Write-Fail "(a) a $skip sync from the copied record must be refused with the waiting-step message, got: $answer" }
    else { Write-Pass "(a) the copied record does not open ${skip}: retro is still waiting" }
}
$answer = Get-RatchetAnswer -Root $fx -Requested 'retro'
if ($answer -ne 'allowed') { Write-Fail "(a) the retro sync (the step after P) must be allowed, got: $answer" } else { Write-Pass "(a) the retro sync, the one step after the newest approval, is allowed" }
Remove-Item -Recurse -Force $fx
# (b) The downstream project's shape (synthetic hashes): the crossing carried working boundary iteration-closeout at the
# closed iteration's commit (B) through the next cycle's plan, tasks and before-implement approvals. P = before-implement,
# so review-signoff - the step it needs - goes through, and nothing past it does.
$fx = New-RatchetFixture -WorkingBoundary 'iteration-closeout' -LastAuthorized 'before-implement' -SessionCommit 'f4f4f4f4000b' -History @(
    (New-HistoryEntry -From 'review-signoff' -To 'retro' -Hash 'f4f4f4f4000a'),
    (New-HistoryEntry -From 'retro' -To 'iteration-closeout' -Hash 'f4f4f4f4000b'),
    (New-HistoryEntry -From 'iteration-closeout' -To 'plan' -Hash 'f4f4f4f4000b'),
    (New-HistoryEntry -From 'plan' -To 'tasks' -Hash 'f4f4f4f4000c'),
    (New-HistoryEntry -From 'tasks' -To 'before-implement' -Hash 'f4f4f4f4000d')
)
$answer = Get-RatchetAnswer -Root $fx -Requested 'review-signoff'
if ($answer -ne 'allowed') { Write-Fail "(b) the review-signoff sync must go through on the downstream shape, got: $answer" } else { Write-Pass "(b) the review-signoff sync goes through on the downstream shape" }
foreach ($skip in 'retro', 'iteration-closeout', 'feature-closeout') {
    $answer = Get-RatchetAnswer -Root $fx -Requested $skip
    if ($answer -notmatch "^refused: .*the earlier 'review-signoff' step is still waiting for your approval") { Write-Fail "(b) a $skip sync must be refused with the waiting-step message, got: $answer" }
    else { Write-Pass "(b) a $skip sync is refused: review-signoff is still waiting" }
}
Remove-Item -Recurse -Force $fx

Write-Host "Test 17: a hand-edited self-authorization is malformed state, not human authority"
# Exact dogfood shape: prompt-submit capture failed, then the agent edited start-context.json itself,
# writing specify -> specify and a boolean `authorizing_human`. Before this guard the shape reader
# accepted it, the cursor advanced, and later packets claimed the human had authorized the crossing.
$forged = [ordered]@{
    from_boundary = 'specify'; to_boundary = 'specify'
    verdict_text = 'approved for specify'; authorizing_human = $true
    recorded_at = '2026-08-13T13:05:00Z'; auth_commit_hash = 'b506a09'
}
$fx = New-RatchetFixture -WorkingBoundary 'clarify' -LastAuthorized 'specify' -History @($forged)
$forgedState = Get-SpecrewBoundaryEnforcementState -ProjectRoot $fx
$forgedIssues = @($forgedState.Issues)
if (@($forgedIssues | Where-Object { $_ -match 'self-edge' }).Count -eq 0) { Write-Fail "a self-edge authorization was accepted: $($forgedIssues -join '; ')" }
else { Write-Pass "self-edge authorization is rejected" }
if (@($forgedIssues | Where-Object { $_ -match 'authorizing_human.*non-empty string' }).Count -eq 0) { Write-Fail "a boolean authorizing_human was accepted: $($forgedIssues -join '; ')" }
else { Write-Pass "non-string authorizing_human is rejected" }
$forgedGateThrew = $false
try { Invoke-SpecrewBoundaryRatchetGate -ProjectRoot $fx -RequestedBoundary 'plan' | Out-Null }
catch { $forgedGateThrew = ($_.Exception.Message -match 'malformed') }
if (-not $forgedGateThrew) { Write-Fail 'ratchet did not fail closed on the forged authorization state' }
else { Write-Pass 'ratchet fails closed before consuming a hand-edited authorization' }
Remove-Item -Recurse -Force $fx

Write-Host ""
if ($script:failCount -gt 0) { Write-Host "$script:failCount test(s) FAILED" -ForegroundColor Red; exit 1 }
Write-Host "All boundary-ratchet paired tests passed." -ForegroundColor Green
exit 0
