$ErrorActionPreference = 'Stop'

# F-174 iteration 011 (T004, FR-026 / decision f174-i011-verdict-authority-stop-hook): END-TO-END proof that
# THE STOP HOOK IS THE VERDICT AUTHORITY — and that it advances the gate ONE BOUNDARY AT A TIME. Invokes the
# real handover Stop-hook provider with a transcript carrying a boundary packet MARKER + a human approval, and
# asserts the hook captured the verdict and advanced boundary_enforcement.last_authorized_boundary ONLY when the
# capture is CONTIGUOUS with the authorized cursor (marker FROM == cursor, marker TO == FROM's immediate
# successor). The GATE-CONTIGUITY cases (4-6) are the falsification the maintainer found: forward-only is not
# enough — a real approval for 'tasks -> before-implement' must NOT be applied when 'plan -> tasks' was never
# authorized (it would skip a gate). Case 7 pins idempotence.

function Assert-True { param([bool]$Condition, [string]$Message) if (-not $Condition) { throw "FAIL: $Message" } ; Write-Host "PASS: $Message" -ForegroundColor Green }

$provider = (Resolve-Path "$PSScriptRoot/../../scripts/internal/specrew-handover-provider.ps1").Path

function New-CaptureProject {
    param([string]$LastAuth = 'tasks', [string]$WorkingBoundary = 'before-implement', [object[]]$Turns)
    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("specrew-vcap-" + [guid]::NewGuid().ToString('N'))
    $proj = Join-Path $tmp 'proj'
    New-Item -ItemType Directory -Path (Join-Path $proj 'specs/001-feat/iterations/001/quality') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $proj '.specrew') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $proj '.gitignore') -Value ".specrew/`n" -Encoding UTF8
    # Pre-tag slice #4: verdict capture now REFUSES a crossing whose stage evidence is
    # checked-and-absent (stale-marker-captures-before-refusal). These cases assert the CONTIGUITY
    # contract on LEGITIMATE crossings, so each crossing carries its stage's contract evidence —
    # spec.md for specify, plan.md + quality/hardening-gate.md for before-implement (the
    # evidence-less shapes are pinned separately in pretag-slice4-capture-containment).
    Set-Content -LiteralPath (Join-Path $proj 'specs/001-feat/spec.md') -Value "# Feature Specification: Feat`n`nBody." -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $proj 'specs/001-feat/iterations/001/plan.md') -Value "# Iteration Plan: 001`n`n**Status**: implementing" -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $proj 'specs/001-feat/iterations/001/quality/hardening-gate.md') -Value "# Hardening Gate`n`n**Overall Verdict**: ready" -Encoding UTF8
    git -C $proj init -q -b main 2>$null; git -C $proj config user.email 't@t' 2>$null; git -C $proj config user.name 't' 2>$null
    git -C $proj add -A 2>$null; git -C $proj commit -q -m init 2>$null
    git -C $proj checkout -q -b '001-feat' 2>$null
    $ctx = [ordered]@{
        schema               = 'v2'
        session_state        = [ordered]@{ active = $true; boundary_type = $WorkingBoundary; feature_ref = '001-feat'; host = 'claude'; iteration_number = '001'; recorded_at = '2026-01-01T00:00:00Z' }
        boundary_enforcement = [ordered]@{ enabled = $true; last_authorized_boundary = $LastAuth; pending_next_boundary = $null; verdict_history = @(); bypass_history = @() }
    }
    [System.IO.File]::WriteAllText((Join-Path $proj '.specrew/start-context.json'), ($ctx | ConvertTo-Json -Depth 12), [System.Text.UTF8Encoding]::new($false))
    $tx = Join-Path $tmp 'transcript.jsonl'
    # Feature 203 T004 (FR-022): a human entry carries the host's message id and origin as Claude records them, so the writer can cite and re-read it.
    # Feature 207 E84a C: every record carries the uuid and timestamp a real Claude record always has; the host-order
    # check finds the cited record by its uuid. Records are written a second apart, in order.
    $at = [DateTimeOffset]::UtcNow.AddSeconds(-1 - @($Turns).Count)
    $lines = foreach ($t in $Turns) {
        $at = $at.AddSeconds(1)
        $entry = @{ type = $t.role; uuid = [guid]::NewGuid().ToString(); timestamp = $at.ToString('o'); message = @{ role = $t.role; content = @(@{ type = 'text'; text = $t.text }) } }
        if ($t.role -eq 'user') { $entry['promptId'] = 'prompt-' + [guid]::NewGuid().ToString('N').Substring(0, 12); $entry['origin'] = @{ kind = 'human' }; $entry['turnOrigin'] = 'human'; $entry['promptSource'] = 'typed' }
        ($entry | ConvertTo-Json -Depth 8 -Compress)
    }
    [System.IO.File]::WriteAllText($tx, ($lines -join "`n"), [System.Text.UTF8Encoding]::new($false))
    return [pscustomobject]@{ Tmp = $tmp; Proj = $proj; Transcript = $tx }
}
function Invoke-StopHook { param([string]$Proj, [string]$Tx) & pwsh -NoProfile -File $provider --event-json '{"hook_event_name":"Stop"}' --project-root $Proj --host-kind claude --transcript-path $Tx 2>$null | Out-Null }
function Invoke-PromptHook { param([string]$Proj, [string]$Tx, [string]$Prompt) & pwsh -NoProfile -File $provider --project-root $Proj --host-kind claude --source-event UserPromptSubmit --transcript-path $Tx --last-user-message $Prompt --turn-origin typed-user --message-identity declared --message-id ('prompt-' + [guid]::NewGuid().ToString('N').Substring(0, 12)) 2>$null | Out-Null }
function Invoke-PreInvocationHook { param([string]$Proj, [string]$Tx, [string]$Prompt) & pwsh -NoProfile -File $provider --project-root $Proj --host-kind antigravity --source-event PreInvocation --transcript-path $Tx --last-user-message $Prompt --turn-origin typed-user --message-identity position-key 2>$null | Out-Null }
function Read-Enforcement { param([string]$Proj) return (Get-Content -LiteralPath (Join-Path $Proj '.specrew/start-context.json') -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 12).boundary_enforcement }
function Packet { param([string]$From, [string]$To, [string]$Resp) return @(
        @{ role = 'assistant'; text = "boundary packet. <!-- SPECREW-VERDICT-BOUNDARY: $From -> $To --> What's your verdict?" },
        @{ role = 'user'; text = $Resp }) }
function Get-PendingArtifactPath { param([string]$Proj) return (Join-Path $Proj '.specrew/runtime/pending-verdict-stop.md') }
function Write-PendingArtifact {
    param(
        [string]$Proj,
        [string]$Boundary,
        [string]$Approval
    )
    $path = Get-PendingArtifactPath -Proj $Proj
    New-Item -ItemType Directory -Path (Split-Path -Parent $path) -Force | Out-Null
    [System.IO.File]::WriteAllText($path, @(
            '# Specrew Pending Verdict Stop',
            '',
            "Boundary to ask for: $Boundary",
            "Human approval phrase: $Approval",
            "Approval choice: $Approval",
            'Numeric labels are non-authoritative; reply with the full human approval phrase.'
        ) -join "`n", [System.Text.UTF8Encoding]::new($false))
}

$cases = @()
try {
    # === Case 1 (maintainer test 1) — CONTIGUOUS: lastAuth=tasks + marker tasks->before-implement + approval -> AUTHORIZES. ===
    $c1 = New-CaptureProject -LastAuth 'tasks' -Turns (Packet 'tasks' 'before-implement' 'Approve as-is'); $cases += $c1.Tmp
    Invoke-StopHook -Proj $c1.Proj -Tx $c1.Transcript
    $e1 = Read-Enforcement -Proj $c1.Proj
    Assert-True ([string]$e1.last_authorized_boundary -eq 'before-implement') "1 CONTIGUOUS: tasks + (tasks->before-implement) + approve -> gate ADVANCES to before-implement (got '$($e1.last_authorized_boundary)')"
    $v1 = @($e1.verdict_history)[-1]
    Assert-True ([string]$v1.evidence_source -eq 'hook-captured-from-transcript' -and [string]$v1.authorizing_human -eq 'unattributed') "1: recorded with evidence_source=hook-captured-from-transcript + authorizing_human=unattributed"

    # === Case 2 — capture mechanics: NO marker -> no advance. ===
    $c2 = New-CaptureProject -LastAuth 'tasks' -Turns @(@{ role = 'assistant'; text = 'packet with no marker. verdict?' }, @{ role = 'user'; text = 'Approve' }); $cases += $c2.Tmp
    Invoke-StopHook -Proj $c2.Proj -Tx $c2.Transcript
    Assert-True ([string](Read-Enforcement -Proj $c2.Proj).last_authorized_boundary -eq 'tasks') "2: no marker -> gate stays at tasks (resume surfaces pending)"

    # === Case 3 — capture mechanics: send-back -> no advance. ===
    $c3 = New-CaptureProject -LastAuth 'tasks' -Turns (Packet 'tasks' 'before-implement' 'Send back: needs a rollback path'); $cases += $c3.Tmp
    Invoke-StopHook -Proj $c3.Proj -Tx $c3.Transcript
    Assert-True ([string](Read-Enforcement -Proj $c3.Proj).last_authorized_boundary -eq 'tasks') "3: marker + send-back -> gate stays at tasks (un-authorized)"

    # === Case 4 (maintainer test 2) — THE BUG: lastAuth=plan + marker tasks->before-implement + approval -> does NOT authorize (would skip plan->tasks). ===
    $c4 = New-CaptureProject -LastAuth 'plan' -Turns (Packet 'tasks' 'before-implement' 'Approve as-is'); $cases += $c4.Tmp
    Invoke-StopHook -Proj $c4.Proj -Tx $c4.Transcript
    $e4 = Read-Enforcement -Proj $c4.Proj
    Assert-True ([string]$e4.last_authorized_boundary -eq 'plan') "4 FROM-SKIP (the bug): plan + (tasks->before-implement) + approve -> gate STAYS at plan; the real approval is NOT applied to a skipped gate (got '$($e4.last_authorized_boundary)')"
    Assert-True (@($e4.verdict_history).Count -eq 0) "4: no verdict_history entry written for the non-contiguous capture"

    # === Case 5 (maintainer test 3) — FROM-MISMATCH: lastAuth=tasks + marker plan->before-implement + approval -> does NOT authorize. ===
    $c5 = New-CaptureProject -LastAuth 'tasks' -Turns (Packet 'plan' 'before-implement' 'Approve as-is'); $cases += $c5.Tmp
    Invoke-StopHook -Proj $c5.Proj -Tx $c5.Transcript
    Assert-True ([string](Read-Enforcement -Proj $c5.Proj).last_authorized_boundary -eq 'tasks') "5 FROM-MISMATCH: tasks + (plan->before-implement) marker -> gate STAYS at tasks (marker FROM != cursor)"

    # === Case 6 (maintainer test 4) — TO-JUMP: lastAuth=tasks + marker tasks->review-signoff + approval -> does NOT authorize (skips before-implement). ===
    $c6 = New-CaptureProject -LastAuth 'tasks' -Turns (Packet 'tasks' 'review-signoff' 'Approve as-is'); $cases += $c6.Tmp
    Invoke-StopHook -Proj $c6.Proj -Tx $c6.Transcript
    Assert-True ([string](Read-Enforcement -Proj $c6.Proj).last_authorized_boundary -eq 'tasks') "6 TO-JUMP: tasks + (tasks->review-signoff) marker -> gate STAYS at tasks (TO is not FROM's immediate successor)"

    # === Case 7 — REAL WRITER PATH: injected environment context is skipped, the complete instruction-bearing
    # verdict is stored, and a duplicate Stop does not re-record it. This reproduces DRIFT-198-I007-025. ===
    $instructionVerdict7 = 'approved for before-implement — authorize the bounded correction; do not spend a provider slot'
    $c7 = New-CaptureProject -LastAuth 'tasks' -Turns @(
        @{ role = 'assistant'; text = "boundary packet. <!-- SPECREW-VERDICT-BOUNDARY: tasks -> before-implement --> What's your verdict?" },
        @{ role = 'user'; text = '<environment_context><cwd>C:\stale\injected</cwd><current_date>2026-07-18</current_date></environment_context>' },
        @{ role = 'user'; text = $instructionVerdict7 }
    ); $cases += $c7.Tmp
    Invoke-StopHook -Proj $c7.Proj -Tx $c7.Transcript
    Invoke-StopHook -Proj $c7.Proj -Tx $c7.Transcript   # fire again
    $e7 = Read-Enforcement -Proj $c7.Proj
    Assert-True ([string]$e7.last_authorized_boundary -eq 'before-implement') "7 IDEMPOTENT: gate at before-implement after two stops"
    Assert-True (@($e7.verdict_history).Count -eq 1) "7 IDEMPOTENT: exactly ONE verdict_history entry (the re-fired Stop's marker FROM no longer matches the advanced cursor) (got $(@($e7.verdict_history).Count))"
    Assert-True ([string](@($e7.verdict_history)[-1].verdict_text) -eq $instructionVerdict7) '7 INSTRUCTION INTEGRITY: the real hook/writer path stores the complete instruction-bearing human verdict'

    # === Case 8 — FIRST BOUNDARY: no lastAuth + marker intake->specify + approval -> AUTHORIZES specify. ===
    $c8 = New-CaptureProject -LastAuth '' -Turns (Packet 'intake' 'specify' 'approved for specify'); $cases += $c8.Tmp
    Invoke-StopHook -Proj $c8.Proj -Tx $c8.Transcript
    $e8 = Read-Enforcement -Proj $c8.Proj
    Assert-True ([string]$e8.last_authorized_boundary -eq 'specify') "8 FIRST: none + (intake->specify) + approve -> gate ADVANCES to specify (got '$($e8.last_authorized_boundary)')"
    $v8 = @($e8.verdict_history)[-1]
    Assert-True ([string]$v8.to_boundary -eq 'specify') "8: first verdict_history to_boundary=specify"
    Assert-True ([string]::IsNullOrWhiteSpace([string]$v8.from_boundary)) "8: first verdict_history from_boundary is empty/null (intake is marker-only, not a canonical persisted boundary)"

    # === Case 9 — FIRST BOUNDARY WRONG MARKER: no lastAuth + marker specify->clarify + approval -> does NOT authorize. ===
    $c9 = New-CaptureProject -LastAuth '' -Turns (Packet 'specify' 'clarify' 'approved for clarify'); $cases += $c9.Tmp
    Invoke-StopHook -Proj $c9.Proj -Tx $c9.Transcript
    $e9 = Read-Enforcement -Proj $c9.Proj
    Assert-True ([string]::IsNullOrWhiteSpace([string]$e9.last_authorized_boundary)) "9 FIRST-WRONG: none + (specify->clarify) + approve -> gate STAYS unauthorized until intake->specify is captured (got '$($e9.last_authorized_boundary)')"
    Assert-True (@($e9.verdict_history).Count -eq 0) "9: no verdict_history entry written for the non-contiguous first-boundary marker"

    # === Case 10 — PROMPT-SUBMIT: capture the human verdict immediately from the current prompt, before Stop. ===
    $c10 = New-CaptureProject -LastAuth 'plan' -WorkingBoundary 'tasks' -Turns @(
        @{ role = 'assistant'; text = "boundary packet. <!-- SPECREW-VERDICT-BOUNDARY: plan -> tasks --> What's your verdict?" }
    ); $cases += $c10.Tmp
    Invoke-PromptHook -Proj $c10.Proj -Tx $c10.Transcript -Prompt 'approved for tasks'
    $e10 = Read-Enforcement -Proj $c10.Proj
    Assert-True ([string]$e10.last_authorized_boundary -eq 'tasks') "10 PROMPT-SUBMIT: plan + current prompt approval -> gate ADVANCES to tasks before the next Stop (got '$($e10.last_authorized_boundary)')"
    $v10 = @($e10.verdict_history)[-1]
    Assert-True ([string]$v10.to_boundary -eq 'tasks' -and [string]$v10.evidence_source -eq 'hook-captured-from-transcript') "10: prompt-submit verdict records the normal transcript evidence source"

    # === Case 11 — PRE-INVOCATION: Antigravity's early hook captures the same prompt before model work starts. ===
    $c11 = New-CaptureProject -LastAuth 'plan' -WorkingBoundary 'tasks' -Turns @(
        @{ role = 'assistant'; text = "boundary packet. <!-- SPECREW-VERDICT-BOUNDARY: plan -> tasks --> What's your verdict?" }
    ); $cases += $c11.Tmp
    Invoke-PreInvocationHook -Proj $c11.Proj -Tx $c11.Transcript -Prompt 'approved for tasks'
    $e11 = Read-Enforcement -Proj $c11.Proj
    Assert-True ([string]$e11.last_authorized_boundary -eq 'tasks') "11 PRE-INVOCATION: plan + current prompt approval -> gate ADVANCES to tasks before Antigravity model work (got '$($e11.last_authorized_boundary)')"

    # === Case 12 — PROMPT-SUBMIT: after authorizing the only pending crossing, remove the stale stop artifact. ===
    $c12 = New-CaptureProject -LastAuth 'plan' -WorkingBoundary 'tasks' -Turns @(
        @{ role = 'assistant'; text = "boundary packet. <!-- SPECREW-VERDICT-BOUNDARY: plan -> tasks --> What's your verdict?" }
    ); $cases += $c12.Tmp
    Write-PendingArtifact -Proj $c12.Proj -Boundary 'plan -> tasks' -Approval 'approved for tasks'
    Invoke-PromptHook -Proj $c12.Proj -Tx $c12.Transcript -Prompt 'approved for tasks'
    $e12 = Read-Enforcement -Proj $c12.Proj
    $artifact12 = Get-PendingArtifactPath -Proj $c12.Proj
    Assert-True ([string]$e12.last_authorized_boundary -eq 'tasks') "12 PROMPT-SUBMIT: stale-artifact fixture authorized plan -> tasks"
    Assert-True (-not (Test-Path -LiteralPath $artifact12 -PathType Leaf)) "12 PROMPT-SUBMIT: stale pending-verdict stop artifact removed after no verdict remains"

    # === Case 13 — PROMPT-SUBMIT: in a multi-boundary gap, refresh the artifact to the next unpaid crossing. ===
    $c13 = New-CaptureProject -LastAuth 'plan' -WorkingBoundary 'before-implement' -Turns @(
        @{ role = 'assistant'; text = "boundary packet. <!-- SPECREW-VERDICT-BOUNDARY: plan -> tasks --> What's your verdict?" }
    ); $cases += $c13.Tmp
    Write-PendingArtifact -Proj $c13.Proj -Boundary 'plan -> tasks' -Approval 'approved for tasks'
    Invoke-PromptHook -Proj $c13.Proj -Tx $c13.Transcript -Prompt 'approved for tasks'
    $e13 = Read-Enforcement -Proj $c13.Proj
    $artifact13 = Get-PendingArtifactPath -Proj $c13.Proj
    Assert-True ([string]$e13.last_authorized_boundary -eq 'tasks') "13 PROMPT-SUBMIT: multi-boundary fixture authorized only the first unpaid crossing"
    Assert-True (Test-Path -LiteralPath $artifact13 -PathType Leaf) "13 PROMPT-SUBMIT: pending-verdict stop artifact remains for the next unpaid crossing"
    $artifact13Content = Get-Content -LiteralPath $artifact13 -Raw -Encoding UTF8
    Assert-True ($artifact13Content -match [regex]::Escape('Boundary to ask for: tasks -> before-implement')) "13 PROMPT-SUBMIT: artifact refreshed to tasks -> before-implement"
    Assert-True ($artifact13Content -match [regex]::Escape('Human approval phrase: approved for before-implement')) "13 PROMPT-SUBMIT: refreshed artifact uses approval phrase for the next boundary"
    Assert-True ($artifact13Content -notmatch [regex]::Escape('Boundary to ask for: plan -> tasks')) "13 PROMPT-SUBMIT: artifact no longer shows the already-authorized crossing"

    # === Case 14 — PROMPT-SUBMIT (203 T004, DA-3): the phrase starts the message, or it is no verdict at all. ===
    # The classifier and the boundary writer already refuse 'I approved for tasks yesterday'; the prompt-entry reader
    # still lifted 'approved for tasks yesterday' out of it as a verdict, so the capture was attempted and failed with a
    # warning about a verdict the human never gave.
    $c14 = New-CaptureProject -LastAuth 'plan' -WorkingBoundary 'tasks' -Turns @(
        @{ role = 'assistant'; text = "boundary packet. <!-- SPECREW-VERDICT-BOUNDARY: plan -> tasks --> What's your verdict?" }
    ); $cases += $c14.Tmp
    $out14 = (& pwsh -NoProfile -File $provider --project-root $c14.Proj --host-kind claude --source-event UserPromptSubmit --transcript-path $c14.Transcript `
            --last-user-message 'I approved for tasks yesterday' --turn-origin typed-user --message-identity declared --message-id 'prompt-c14' 2>&1) -join "`n"
    $e14 = Read-Enforcement -Proj $c14.Proj
    Assert-True ([string]$e14.last_authorized_boundary -eq 'plan') "14 PROMPT-SUBMIT: 'I approved for tasks yesterday' authorizes nothing (got '$($e14.last_authorized_boundary)')"
    Assert-True ($out14 -notmatch 'VERDICT_CAPTURE_FAILED') "14 PROMPT-SUBMIT: and it is not read as a verdict that failed to record"

    # === Case 15 — STOP (203 T004 round 12): a mention that is not a verdict does not take the packet's window. ===
    # The transcript reader chose the first turn its token reader called an approval and applied the standalone rule only
    # after, so 'I approved for tasks yesterday' took the window and the human's real approval two turns later was never read.
    $c15 = New-CaptureProject -LastAuth 'tasks' -Turns @(
        @{ role = 'assistant'; text = "boundary packet. <!-- SPECREW-VERDICT-BOUNDARY: tasks -> before-implement --> What's your verdict?" },
        @{ role = 'user'; text = 'I approved for tasks yesterday' },
        @{ role = 'assistant'; text = 'Yes, tasks was approved yesterday; this packet asks about before-implement.' },
        @{ role = 'user'; text = 'approved for before-implement' }
    ); $cases += $c15.Tmp
    Invoke-StopHook -Proj $c15.Proj -Tx $c15.Transcript
    $e15 = Read-Enforcement -Proj $c15.Proj
    Assert-True ([string]$e15.last_authorized_boundary -eq 'before-implement') "15 STOP: a mention before the real approval is scanned past (got '$($e15.last_authorized_boundary)')"
    # A send-back that is not standalone is still a verdict, and still blocks the approval behind it.
    $c15b = New-CaptureProject -LastAuth 'tasks' -Turns @(
        @{ role = 'assistant'; text = "boundary packet. <!-- SPECREW-VERDICT-BOUNDARY: tasks -> before-implement --> What's your verdict?" },
        @{ role = 'user'; text = 'Send back: needs a rollback path' },
        @{ role = 'assistant'; text = 'Understood.' },
        @{ role = 'user'; text = 'approved for before-implement' }
    ); $cases += $c15b.Tmp
    Invoke-StopHook -Proj $c15b.Proj -Tx $c15b.Transcript
    Assert-True ([string](Read-Enforcement -Proj $c15b.Proj).last_authorized_boundary -eq 'tasks') "15 STOP: a send-back still wins the window over a later approval"

    # === Case 16 — STOP (203 T004, B5F-029 finding 1): another authority family's phrase does not take the window. ===
    # Round 12's fix passed over an approval that does not start the message, but `approved for allowance reset` and
    # `approved for review round` do start it: the reset took the packet's window, the boundary writer rejected it, and the
    # human's real `approved for before-implement` after it was never read.
    foreach ($other in @('approved for allowance reset', 'approved for review round')) {
        $c16 = New-CaptureProject -LastAuth 'tasks' -Turns @(
            @{ role = 'assistant'; text = "boundary packet. <!-- SPECREW-VERDICT-BOUNDARY: tasks -> before-implement --> What's your verdict?" },
            @{ role = 'user'; text = $other },
            @{ role = 'assistant'; text = 'That is a review act; this packet asks about before-implement.' },
            @{ role = 'user'; text = 'approved for before-implement' }
        ); $cases += $c16.Tmp
        Invoke-StopHook -Proj $c16.Proj -Tx $c16.Transcript
        $e16 = Read-Enforcement -Proj $c16.Proj
        Assert-True ([string]$e16.last_authorized_boundary -eq 'before-implement') "16 STOP: '$other' before the real approval is scanned past (got '$($e16.last_authorized_boundary)')"
    }
    # The other family alone answers nothing: the crossing stays unauthorized.
    $c16b = New-CaptureProject -LastAuth 'tasks' -Turns @(
        @{ role = 'assistant'; text = "boundary packet. <!-- SPECREW-VERDICT-BOUNDARY: tasks -> before-implement --> What's your verdict?" },
        @{ role = 'user'; text = 'approved for allowance reset' }
    ); $cases += $c16b.Tmp
    Invoke-StopHook -Proj $c16b.Proj -Tx $c16b.Transcript
    Assert-True ([string](Read-Enforcement -Proj $c16b.Proj).last_authorized_boundary -eq 'tasks') "16 STOP: another family's phrase alone authorizes no boundary"

    Write-Host "`n=== HookVerdictCapture.Tests.ps1: all assertions passed (the hook is the verdict authority AND advances one boundary at a time) ===" -ForegroundColor Green
}
finally {
    foreach ($t in $cases) { Remove-Item -LiteralPath $t -Recurse -Force -ErrorAction SilentlyContinue }
}
