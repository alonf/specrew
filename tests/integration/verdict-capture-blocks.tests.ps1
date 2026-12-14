[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# F-174 iteration 011 (T004 building blocks): the conservative human-verdict recognizer
# (Test-SpecrewHumanVerdictToken) + the evidence-source tag on Add-SpecrewBoundaryAuthorization. SAFETY RULE
# (the maintainer's): only a CLEAR approval counts; anything negated / send-back / discuss / ambiguous / a bare
# question falls to NOT-approval so the caller records the crossing un-authorized rather than inventing one.

function Write-Pass { param([string]$m) Write-Host "PASS: $m" -ForegroundColor Green }
function Fail { param([string]$m) Write-Host "FAIL: $m" -ForegroundColor Red; exit 1 }

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
. (Join-Path $repoRoot 'scripts\internal\bootstrap\ConversationCaptureAccessor.ps1')
. (Join-Path $repoRoot 'extensions\specrew-speckit\scripts\shared-governance.ps1')
. (Join-Path $PSScriptRoot '..\support\cited-typed-turn.ps1')
. (Join-Path $repoRoot 'scripts\internal\bootstrap\HandoverStore.ps1')
. (Join-Path $repoRoot 'scripts\internal\bootstrap\HumanAuthorityStore.ps1')

$scratch = Join-Path $repoRoot '.scratch\verdict-capture-blocks'
if (Test-Path -LiteralPath $scratch) { Remove-Item -LiteralPath $scratch -Recurse -Force }
New-Item -ItemType Directory -Path $scratch -Force | Out-Null

try {
    # ---- Part A: the recognizer (conservative classification) ----------------------------------------------
    $approvals = @(
        'Approve as-is',
        'Approve with instructions: keep FR-022 as an amendment',
        'approve plan -> tasks with instructions',
        'Approved for tasks',
        'I approve for tasks',
        'Yes - approved for tasks',
        '2. Approve with instructions: retain the drift note',
        # review-signoff P7-1: a NEGATED change clause is an approval, not a send-back (the changes-clause must not misfire).
        'approved, no changes needed',
        'approved, no further changes required'
    )
    foreach ($s in $approvals) {
        $v = Test-SpecrewHumanVerdictToken -Text $s
        if (-not $v.IsApproval) { Fail "expected APPROVE for: '$s' (got Action=$($v.Action))" }
    }
    Write-Pass "recognizer: clear leading verdict utterances classified as approve ($($approvals.Count) phrasings)"

    $notApprovals = @(
        @{ t = 'Send back: the spec needs a non-functional section'; a = 'send-back' },
        @{ t = '3'; a = 'none' },
        @{ t = "Approve the idea, but send back the diagram"; a = 'send-back' },   # contradictory -> safe = send-back, NOT approve
        @{ t = "Let's discuss prompt #2 before I decide"; a = 'discuss' },
        @{ t = '4'; a = 'none' },
        @{ t = 'do not approve yet'; a = 'none' },
        @{ t = "don't approve until the tests pass"; a = 'none' },
        @{ t = 'approve later, once you fix the clobber'; a = 'none' },
        @{ t = 'what about the antigravity case?'; a = 'none' },
        @{ t = 'I have 1 concern about the plan'; a = 'none' },                    # '1' not the whole turn
        @{ t = '1'; a = 'none' },                                                  # numeric aliases are not authority
        @{ t = 'option 1'; a = 'none' },
        @{ t = '2.'; a = 'none' },
        @{ t = 'if you already approved, please re-confirm'; a = 'none' },          # mention, not a verdict
        @{ t = 'please reply with approved for tasks'; a = 'none' },                # teaching text
        @{ t = 'the approval phrase is approved for tasks'; a = 'none' },           # phrase definition
        @{ t = '"approved for tasks"'; a = 'none' },                               # quoted text
        @{ t = 'start'; a = 'none' },                                             # too ambiguous -> pending
        # review-signoff P3-1: an approve-bearing QUESTION is deliberation, NOT authorization (the false-approval hole).
        @{ t = 'approve?'; a = 'none' },
        @{ t = 'is this ready to approve?'; a = 'none' },
        @{ t = 'should I approve this or not?'; a = 'none' },
        @{ t = 'can you explain before I approve?'; a = 'none' },
        @{ t = ''; a = 'none' }
    )
    foreach ($c in $notApprovals) {
        $v = Test-SpecrewHumanVerdictToken -Text $c.t
        if ($v.IsApproval) { Fail "expected NOT-approve for: '$($c.t)' (it was classified approve)" }
        if ($v.Action -ne $c.a) { Fail "expected Action '$($c.a)' for: '$($c.t)', got '$($v.Action)'" }
    }
    Write-Pass "recognizer: send-back / discuss / negated / deferred / question / ambiguous -> NOT approve ($($notApprovals.Count) cases)"

    $named = Test-SpecrewHumanVerdictToken -Text 'approve plan -> tasks'
    if (($named.NamedBoundaries -notcontains 'plan') -or ($named.NamedBoundaries -notcontains 'tasks')) { Fail "named-boundary extraction must find plan + tasks" }
    Write-Pass "recognizer: named boundaries extracted for the contradiction cross-check (plan, tasks)"

    # ---- Part B: the evidence-source tag on Add-SpecrewBoundaryAuthorization --------------------------------
    function New-EnfProj {
        $proj = Join-Path $scratch ([guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path (Join-Path $proj '.specrew') -Force | Out-Null
        $ctx = [ordered]@{
            schema               = 'v2'
            feature_path         = (Join-Path $proj 'specs\046-test')
            # Feature 203 T004 (FR-019, FR-022): working at tasks, so plan -> tasks is the crossing a cited verdict answers.
            session_state        = [ordered]@{ active = $true; boundary_type = 'tasks'; feature_ref = '046-test'; iteration_number = '001'; recorded_at = '2026-01-01T00:00:00Z' }
            boundary_enforcement = [ordered]@{ enabled = $true; last_authorized_boundary = 'plan'; pending_next_boundary = $null; verdict_history = @(); bypass_history = @() }
        }
        [System.IO.File]::WriteAllText((Join-Path $proj '.specrew\start-context.json'), ($ctx | ConvertTo-Json -Depth 12), [System.Text.UTF8Encoding]::new($false))
        return $proj
    }

    $pA = New-EnfProj
    $cite = New-SpecrewCitedVerdictTurn -Text 'approved for tasks'
    Add-SpecrewBoundaryAuthorization -ProjectRoot $pA -CurrentBoundary 'plan' -AuthorizedBoundary 'tasks' -AuthorizingHuman 'Alon' -VerdictText 'approved for tasks' -AuthCommitHash 'TESTHASH' -RecordedAt '2026-01-01T00:00:00Z' -EvidenceSource 'hook-captured-from-transcript' @cite | Out-Null
    $ctxA = Get-Content -LiteralPath (Join-Path $pA '.specrew\start-context.json') -Raw | ConvertFrom-Json -Depth 12
    $vA = @($ctxA.boundary_enforcement.verdict_history)[-1]
    if ($vA.evidence_source -ne 'hook-captured-from-transcript') { Fail "evidence_source expected 'hook-captured-from-transcript', got '$($vA.evidence_source)'" }
    Write-Pass "evidence tag: a hook-captured authorization records evidence_source='hook-captured-from-transcript'"

    $pFallbackEvidence = New-EnfProj
    $cite = New-SpecrewCitedVerdictTurn -Text 'approved for tasks'
    Add-SpecrewBoundaryAuthorization -ProjectRoot $pFallbackEvidence -CurrentBoundary 'plan' -AuthorizedBoundary 'tasks' -AuthorizingHuman 'Alon' -VerdictText 'approved for tasks' -AuthCommitHash 'TESTHASH' -RecordedAt '2026-01-01T00:00:00Z' -EvidenceSource 'hook-captured-from-transcript-pending-artifact' @cite | Out-Null
    $ctxFallbackEvidence = Get-Content -LiteralPath (Join-Path $pFallbackEvidence '.specrew\start-context.json') -Raw | ConvertFrom-Json -Depth 12
    $vFallbackEvidence = @($ctxFallbackEvidence.boundary_enforcement.verdict_history)[-1]
    if ($vFallbackEvidence.evidence_source -ne 'hook-captured-from-transcript-pending-artifact') { Fail "fallback evidence_source expected 'hook-captured-from-transcript-pending-artifact', got '$($vFallbackEvidence.evidence_source)'" }
    Write-Pass "evidence tag: pending-artifact fallback authorizations can be audited distinctly"

    $pB = New-EnfProj
    $missingEvidenceFailure = $null
    try { Add-SpecrewBoundaryAuthorization -ProjectRoot $pB -CurrentBoundary 'plan' -AuthorizedBoundary 'tasks' -AuthorizingHuman 'Alon' -VerdictText 'approved for tasks' -AuthCommitHash 'TESTHASH' -RecordedAt '2026-01-01T00:00:00Z' | Out-Null }
    catch { $missingEvidenceFailure = $_.Exception.Message }
    $ctxB = Get-Content -LiteralPath (Join-Path $pB '.specrew\start-context.json') -Raw | ConvertFrom-Json -Depth 12
    if ($missingEvidenceFailure -notmatch 'not recorded by Specrew''s verdict capture' -or @($ctxB.boundary_enforcement.verdict_history).Count -ne 0) { Fail "omitted EvidenceSource must refuse without writing authority, got '$missingEvidenceFailure'" }
    Write-Pass 'evidence tag: omitted provenance refuses authorization instead of fabricating an unspecified source'

    # ---- Part C: the transcript reader (Get-SpecrewCapturedBoundaryVerdict) ---------------------------------
    function New-Transcript {
        param([object[]]$Turns)   # each: @{ role='assistant'|'user'; text='...'; is_meta=$true? } in chronological order
        $path = Join-Path $scratch ("tx-" + [guid]::NewGuid().ToString('N') + ".jsonl")
        $lines = foreach ($t in $Turns) {
            $record = [ordered]@{ type = $t.role; message = @{ role = $t.role; content = @(@{ type = 'text'; text = $t.text }) } }
            if (($t -is [System.Collections.IDictionary] -and $t.Contains('is_meta')) -or $null -ne $t.PSObject.Properties['is_meta']) {
                $record.isMeta = [bool]$t.is_meta
            }
            ($record | ConvertTo-Json -Depth 8 -Compress)
        }
        [System.IO.File]::WriteAllText($path, ($lines -join "`n"), [System.Text.UTF8Encoding]::new($false))
        return $path
    }
    function Read-TranscriptTurns {
        param([string]$Path)
        $turns = New-Object System.Collections.Generic.List[object]
        foreach ($rp in @(Get-SpecrewTranscriptParsedTurns -TranscriptPath $Path)) {
            $turn = Format-SpecrewConversationTurnText -Turn $rp -Raw
            if ($null -ne $turn) { $turns.Add($turn) | Out-Null }
        }
        return , $turns.ToArray()
    }
    function New-AntigravityTranscript {
        param([object[]]$Turns)   # each: @{ source='MODEL'|'USER_EXPLICIT'; type='...'; content='...' }
        $path = Join-Path $scratch ("ag-" + [guid]::NewGuid().ToString('N') + ".jsonl")
        $lines = foreach ($t in $Turns) {
            (@{ source = $t.source; type = $t.type; content = $t.content } | ConvertTo-Json -Depth 8 -Compress)
        }
        [System.IO.File]::WriteAllText($path, ($lines -join "`n"), [System.Text.UTF8Encoding]::new($false))
        return $path
    }
    function New-PendingProject {
        param(
            [AllowNull()][string]$LastAuthorizedBoundary = 'plan',
            [AllowNull()][string]$WorkingBoundary = 'tasks'
        )
        $proj = Join-Path $scratch ("pending-" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path (Join-Path $proj '.specrew') -Force | Out-Null
        $ctx = [ordered]@{
            schema               = 'v2'
            feature_path         = (Join-Path $proj 'specs\046-test')
            session_state        = [ordered]@{ active = $true; boundary_type = $WorkingBoundary; feature_ref = '046-test'; iteration_number = '001'; recorded_at = '2026-01-01T00:00:00Z' }
            boundary_enforcement = [ordered]@{ enabled = $true; last_authorized_boundary = $LastAuthorizedBoundary; pending_next_boundary = $null; verdict_history = @(); bypass_history = @() }
        }
        [System.IO.File]::WriteAllText((Join-Path $proj '.specrew\start-context.json'), ($ctx | ConvertTo-Json -Depth 12), [System.Text.UTF8Encoding]::new($false))
        return $proj
    }
    function Write-FabricationPendingArtifact {
        param(
            [string]$ProjectRoot,
            [string]$Boundary,
            [string]$ApprovalPhrase,
            [string]$Sentinel
        )
        $path = Join-Path $ProjectRoot '.specrew\runtime\pending-verdict-stop.md'
        New-Item -ItemType Directory -Path (Split-Path -Parent $path) -Force | Out-Null
        $content = @(
            '# Specrew Pending Verdict Stop',
            '',
            "Boundary to ask for: $Boundary",
            "Human approval phrase: $ApprovalPhrase",
            "Fixture sentinel: $Sentinel"
        ) -join "`n"
        [System.IO.File]::WriteAllText($path, $content, [System.Text.UTF8Encoding]::new($false))
        return $path
    }
    function Assert-FabricationFixtureDoesNotAuthorize {
        param(
            [string]$FixtureName,
            [string]$LastAuthorizedBoundary,
            [string]$WorkingBoundary,
            [string]$ExpectedBoundary,
            [string]$ExpectedApprovalPhrase
        )
        $fixturePath = Join-Path $repoRoot "tests\integration\fixtures\verdict-capture-fabrication\$FixtureName"
        if (-not (Test-Path -LiteralPath $fixturePath -PathType Leaf)) { Fail "fabrication fixture missing: $FixtureName" }

        $project = New-PendingProject -LastAuthorizedBoundary $LastAuthorizedBoundary -WorkingBoundary $WorkingBoundary
        $artifactPath = Write-FabricationPendingArtifact -ProjectRoot $project -Boundary $ExpectedBoundary -ApprovalPhrase $ExpectedApprovalPhrase -Sentinel $FixtureName
        $contextPath = Join-Path $project '.specrew\start-context.json'
        $contextBefore = [System.IO.File]::ReadAllBytes($contextPath)
        $artifactBefore = [System.IO.File]::ReadAllBytes($artifactPath)

        $capture = Invoke-SpecrewBoundaryVerdictCapture `
            -ProjectRoot $project `
            -TranscriptPath $fixturePath `
            -LastAuthorizedBoundary $LastAuthorizedBoundary `
            -Source 'stop' `
            -NowUtc '2026-07-11T12:12:30Z'

        if ($capture.captured -or $capture.authorized) { Fail "${FixtureName}: machinery-only transcript authorized a boundary" }
        if ($capture.reason -ne 'fallback-capture-disabled-interim') { Fail "${FixtureName}: expected disabled fallback, got '$($capture.reason)'" }
        if (-not (Test-Path -LiteralPath $artifactPath -PathType Leaf)) { Fail "${FixtureName}: pending artifact was consumed" }
        if (-not [System.Linq.Enumerable]::SequenceEqual([byte[]]$contextBefore, [byte[]][System.IO.File]::ReadAllBytes($contextPath))) { Fail "${FixtureName}: authorization ledger/context changed" }
        if (-not [System.Linq.Enumerable]::SequenceEqual([byte[]]$artifactBefore, [byte[]][System.IO.File]::ReadAllBytes($artifactPath))) { Fail "${FixtureName}: pending artifact content changed" }

        $enforcement = (Get-Content -LiteralPath $contextPath -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 12).boundary_enforcement
        if (@($enforcement.verdict_history).Count -ne 0 -or [string]$enforcement.last_authorized_boundary -ne $LastAuthorizedBoundary) { Fail "${FixtureName}: effective authorization state changed" }
    }
    $marker = '<!-- SPECREW-VERDICT-BOUNDARY: tasks -> before-implement -->'

    # C1: marker packet + a clear approval -> captured, tied to the marker's boundary.
    $c1 = Get-SpecrewCapturedBoundaryVerdict -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'user'; text = 'do the tasks work' },
            @{ role = 'assistant'; text = "Here is the tasks boundary packet. $marker What's your verdict?" },
            @{ role = 'user'; text = 'Approve with instructions: fold T008 in' }))
    if (-not $c1.Found) { Fail "C1: marker + approval must capture (reason=$($c1.Reason))" }
    if ($c1.ToBoundary -ne 'before-implement') { Fail "C1: ToBoundary expected before-implement, got '$($c1.ToBoundary)'" }
    $expectedInstructionVerdict = 'approved for before-implement — with instructions: fold T008 in'
    if ($c1.VerdictText -ne $expectedInstructionVerdict) { Fail "C1: instruction-bearing VerdictText was not retained; expected '$expectedInstructionVerdict', got '$($c1.VerdictText)'" }
    $parsedInstructionVerdict = Parse-SpecrewBoundaryVerdict -VerdictText $c1.VerdictText
    if (-not $parsedInstructionVerdict.Authorized -or @($parsedInstructionVerdict.Boundaries) -notcontains 'before-implement') { Fail 'C1: retained instructions must not weaken canonical boundary parsing' }
    Write-Pass "reader: marker packet + human approval retains its complete instruction behind the exact canonical boundary"

    # C2: NO marker -> NO capture (the human re-confirms via the pending surface).
    $c2 = Get-SpecrewCapturedBoundaryVerdict -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'assistant'; text = 'Here is a packet with no marker. Verdict?' },
            @{ role = 'user'; text = 'Approve' }))
    if ($c2.Found) { Fail "C2: no marker must NOT capture" }
    if ($c2.Reason -ne 'no-marker') { Fail "C2: reason expected no-marker, got '$($c2.Reason)'" }
    Write-Pass "reader: no packet marker -> no capture (Reason=no-marker)"

    # C3: marker but the human has not responded yet -> awaiting (not captured).
    $c3 = Get-SpecrewCapturedBoundaryVerdict -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'user'; text = 'do the work' },
            @{ role = 'assistant'; text = "packet $marker verdict?" }))
    if ($c3.Found) { Fail "C3: no human response yet must NOT capture" }
    if ($c3.Reason -ne 'awaiting-response') { Fail "C3: reason expected awaiting-response, got '$($c3.Reason)'" }
    Write-Pass "reader: packet rendered, no human turn yet -> awaiting-response (not captured)"

    # C4: marker + send-back -> NOT captured (un-authorized).
    $c4 = Get-SpecrewCapturedBoundaryVerdict -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'assistant'; text = "packet $marker verdict?" },
            @{ role = 'user'; text = 'Send back: needs a non-functional section' }))
    if ($c4.Found) { Fail "C4: send-back must NOT capture" }
    Write-Pass "reader: marker + send-back -> not captured (un-authorized)"

    # C5: marker + an approval that NAMES a contradicting boundary -> NOT captured (ambiguous tie).
    $c5 = Get-SpecrewCapturedBoundaryVerdict -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'assistant'; text = "packet $marker verdict?" },
            @{ role = 'user'; text = 'Approve for plan' }))
    if ($c5.Found) { Fail "C5: approval naming a contradicting boundary (plan vs marker tasks->before-implement) must NOT capture" }
    if ($c5.Reason -ne 'named-boundary-contradicts-marker') { Fail "C5: reason expected named-boundary-contradicts-marker, got '$($c5.Reason)'" }
    Write-Pass "reader: approval naming a boundary that contradicts the marker -> not captured (ambiguous)"

    # C6: TWO packets -> the MOST RECENT marker + its response wins.
    $c6 = Get-SpecrewCapturedBoundaryVerdict -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'assistant'; text = "first packet <!-- SPECREW-VERDICT-BOUNDARY: plan -> tasks --> verdict?" },
            @{ role = 'user'; text = 'Approve' },
            @{ role = 'assistant'; text = "second packet $marker verdict?" },
            @{ role = 'user'; text = 'Approve with instructions' }))
    if (-not $c6.Found) { Fail "C6: must capture the latest" }
    if ($c6.ToBoundary -ne 'before-implement') { Fail "C6: latest packet's boundary (before-implement) must win, got '$($c6.ToBoundary)'" }
    Write-Pass "reader: the MOST RECENT marker packet + its response wins (before-implement, not the earlier plan->tasks)"

    # C7: A later unanswered marker must NOT hide an earlier approved marker. This is the Stop-hook timing gap:
    # the hook records approval only at end-of-turn, so an agent can render the next boundary before the previous
    # approval is persisted. Capture the newest marker that actually has a clear human approval.
    $c7 = Get-SpecrewCapturedBoundaryVerdict -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'assistant'; text = "first packet <!-- SPECREW-VERDICT-BOUNDARY: intake -> specify --> verdict?" },
            @{ role = 'user'; text = 'approved for specify' },
            @{ role = 'assistant'; text = "second packet <!-- SPECREW-VERDICT-BOUNDARY: clarify -> plan --> verdict?" }))
    if (-not $c7.Found) { Fail "C7: earlier approved marker must still capture when a later marker is awaiting response (reason=$($c7.Reason))" }
    if ($c7.FromBoundary -ne 'intake' -or $c7.ToBoundary -ne 'specify') { Fail "C7: expected intake->specify capture, got '$($c7.FromBoundary)->$($c7.ToBoundary)'" }
    Write-Pass "reader: later unanswered marker does NOT hide an earlier approved marker (Stop timing gap)"

    # C8: Claude records hook feedback as role=user but isMeta=true. The IDENTICAL approval text captures as a
    # genuine human turn and does not capture as machinery. Codex's <hook_prompt> envelope is likewise machinery.
    $pairedVerdictText = 'approved for clarify'
    $c8a = Get-SpecrewCapturedBoundaryVerdict -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'assistant'; text = "packet <!-- SPECREW-VERDICT-BOUNDARY: specify -> clarify --> verdict?" },
            @{ role = 'user'; text = $pairedVerdictText }))
    if (-not $c8a.Found) { Fail "C8a: genuine human approval text must capture (reason=$($c8a.Reason))" }
    $c8b = Get-SpecrewCapturedBoundaryVerdict -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'assistant'; text = "packet <!-- SPECREW-VERDICT-BOUNDARY: specify -> clarify --> verdict?" },
            @{ role = 'user'; text = $pairedVerdictText; is_meta = $true }))
    if ($c8b.Found) { Fail "C8b: identical isMeta hook feedback must not be treated as a human approval" }
    if ($c8b.Reason -ne 'awaiting-response') { Fail "C8b: expected awaiting-response after excluding isMeta feedback, got '$($c8b.Reason)'" }
    $c8d = Get-SpecrewCapturedBoundaryVerdict -LastUserMessage $pairedVerdictText -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'assistant'; text = "packet <!-- SPECREW-VERDICT-BOUNDARY: specify -> clarify --> verdict?" },
            @{ role = 'user'; text = $pairedVerdictText; is_meta = $true }))
    if (-not $c8d.Found) { Fail "C8d: a genuine prompt-submit approval identical to prior isMeta text must capture (reason=$($c8d.Reason))" }
    $c8c = Get-SpecrewCapturedBoundaryVerdict -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'assistant'; text = "packet <!-- SPECREW-VERDICT-BOUNDARY: specify -> clarify --> verdict?" },
            @{ role = 'user'; text = '<hook_prompt hook_run_id="stop:2:C:\Users\alon.HOME\.codex\hooks.json">Please reply with: approved for clarify</hook_prompt>' }))
    if ($c8c.Found) { Fail "C8c: hook_prompt must not be treated as a human approval" }
    if ($c8c.Reason -ne 'awaiting-response') { Fail "C8c: expected awaiting-response after ignoring hook_prompt, got '$($c8c.Reason)'" }
    $instructionVerdict = 'approved for clarify — retain the complete T061 attempt-and-slot ledger'
    $c8e = Get-SpecrewCapturedBoundaryVerdict -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'assistant'; text = "packet <!-- SPECREW-VERDICT-BOUNDARY: specify -> clarify --> verdict?" },
            @{ role = 'user'; text = '<environment_context><cwd>C:\stale\injected</cwd><current_date>2026-07-18</current_date></environment_context>' },
            @{ role = 'user'; text = $instructionVerdict }))
    if (-not $c8e.Found -or $c8e.VerdictText -ne $instructionVerdict) { Fail "C8e: injected environment context hid or altered the genuine instruction-bearing verdict (reason=$($c8e.Reason), verdict='$($c8e.VerdictText)')" }
    $c8f = Get-SpecrewCapturedBoundaryVerdict -LastUserMessage '<environment_context><cwd>C:\stale\injected</cwd></environment_context>' -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'assistant'; text = "packet <!-- SPECREW-VERDICT-BOUNDARY: specify -> clarify --> verdict?" }))
    if ($c8f.Found -or $c8f.Reason -ne 'awaiting-response') { Fail "C8f: injected prompt context must be ineligible for verdict evidence (reason=$($c8f.Reason))" }
    Write-Pass "reader: isMeta/hook/environment machinery is provenance-excluded while the genuine full instruction-bearing approval remains authoritative"

    # C9: Antigravity transcript roles parse as real assistant/user turns, including USER_REQUEST wrapper removal.
    $c9 = Get-SpecrewCapturedBoundaryVerdict -TranscriptPath (New-AntigravityTranscript -Turns @(
            @{ source = 'MODEL'; type = 'PLANNER_RESPONSE'; content = "packet <!-- SPECREW-VERDICT-BOUNDARY: plan -> tasks --> verdict?" },
            @{ source = 'USER_EXPLICIT'; type = 'USER_INPUT'; content = "<USER_REQUEST>`napproved for tasks`n</USER_REQUEST>" }))
    if (-not $c9.Found) { Fail "C9: Antigravity MODEL/USER_EXPLICIT transcript must capture marker + approval (reason=$($c9.Reason))" }
    if ($c9.FromBoundary -ne 'plan' -or $c9.ToBoundary -ne 'tasks') { Fail "C9: expected plan->tasks capture, got '$($c9.FromBoundary)->$($c9.ToBoundary)'" }
    Write-Pass "reader: Antigravity MODEL/USER_EXPLICIT transcript format is parsed for verdict capture"

    $markerlessPacket = @"
## What I Just Did
Generated the tasks artifact.

## Why I Stopped
This is the plan -> tasks boundary.

## What Needs Your Review
Review the tasks file.

## What Happens Next
Implementation preparation follows after approval.

## Discussion Prompts
No open prompts.

## What I Need From You
• Option 1: approved for tasks
• Option 2: Rejections or specific adjustment instructions.
"@
    $pendingPlanTasks = New-PendingProject -LastAuthorizedBoundary 'plan' -WorkingBoundary 'tasks'
    $pendingPlanTasksState = Get-SpecrewPendingVerdictState -ProjectRoot $pendingPlanTasks

    # The fallback remains publicly disabled until T032/T033 complete, but its pure candidate evaluator must
    # already prove temporal ordering and cursor binding. Option numbers are labels only; explicit words decide.
    $coreAccepted = Find-SpecrewPendingVerdictFallbackCandidate -Pending $pendingPlanTasksState -Turns (Read-TranscriptTurns -Path (New-Transcript -Turns @(
                @{ role = 'assistant'; text = $markerlessPacket },
                @{ role = 'user'; text = '2. Approve with instructions: keep the drift note' })))
    if (-not $coreAccepted.Found -or $coreAccepted.ToBoundary -ne 'tasks') { Fail "fallback core: explicit approval after current-cursor packet must capture" }

    $wrongCursorPacket = $markerlessPacket -replace 'approved for tasks', 'approved for clarify'
    $coreWrongCursor = Find-SpecrewPendingVerdictFallbackCandidate -Pending $pendingPlanTasksState -Turns (Read-TranscriptTurns -Path (New-Transcript -Turns @(
                @{ role = 'assistant'; text = $wrongCursorPacket },
                @{ role = 'user'; text = 'Approve as-is' })))
    if ($coreWrongCursor.Found -or $coreWrongCursor.Reason -ne 'packet-cursor-mismatch') { Fail "fallback core: packet for another cursor must fail with packet-cursor-mismatch" }

    $corePredates = Find-SpecrewPendingVerdictFallbackCandidate -Pending $pendingPlanTasksState -Turns (Read-TranscriptTurns -Path (New-Transcript -Turns @(
                @{ role = 'user'; text = 'approved for tasks' },
                @{ role = 'assistant'; text = $markerlessPacket })))
    if ($corePredates.Found -or $corePredates.Reason -ne 'candidate-predates-packet') { Fail "fallback core: candidate before packet must fail temporal ordering" }

    $coreBareNumber = Find-SpecrewPendingVerdictFallbackCandidate -Pending $pendingPlanTasksState -Turns (Read-TranscriptTurns -Path (New-Transcript -Turns @(
                @{ role = 'assistant'; text = $markerlessPacket },
                @{ role = 'user'; text = '1' })))
    if ($coreBareNumber.Found -or $coreBareNumber.Reason -ne 'no-clear-human-approval') { Fail "fallback core: bare number must remain non-authoritative" }
    Write-Pass "fallback core: human-after-packet ordering, exact pending cursor, explicit words, and number-as-label semantics pass"

    # C10-C14/C16 (REWRITTEN for the DEC-198-GOV-003 interim mitigation, maintainer-instructed
    # at the iteration-002 closeout): the pending-artifact fallback is DISABLED after fabricating
    # two authorizations in one day. EVERY markerless path - including the previously-legitimate
    # option-1 binds (old C10/C11/C16) - now refuses with 'fallback-capture-disabled-interim'.
    # The old expectations are the iteration-003 re-enable acceptance surface (T030-T033): the
    # redesigned fallback must restore them WITH machinery-turn exclusion, tokenizer tightening,
    # and the temporal-ordering guard.

    # C10: markerless packet + genuine option 1 does NOT authorize while the mitigation is active.
    $c10 = Get-SpecrewCapturedBoundaryVerdict -ProjectRoot $pendingPlanTasks -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'assistant'; text = $markerlessPacket },
            @{ role = 'user'; text = 'option 1' }))
    if ($c10.Found) { Fail "C10: the disabled fallback authorized a markerless option 1" }
    if ($c10.Reason -ne 'fallback-capture-disabled-interim') { Fail "C10: expected fallback-capture-disabled-interim, got '$($c10.Reason)'" }
    Write-Pass "reader (interim): markerless option 1 refuses - one re-confirm keystroke beats a fabricated authorization"

    # C11: bare '1' likewise refuses while disabled.
    $c11 = Get-SpecrewCapturedBoundaryVerdict -ProjectRoot $pendingPlanTasks -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'assistant'; text = $markerlessPacket },
            @{ role = 'user'; text = '1' }))
    if ($c11.Found) { Fail "C11: the disabled fallback authorized a markerless bare 1" }
    Write-Pass "reader (interim): markerless bare 1 refuses while the mitigation is active"

    # C12/C13/C14: the abuse paths stay refused (now via the disable, previously via per-path guards).
    $c12 = Get-SpecrewCapturedBoundaryVerdict -ProjectRoot $pendingPlanTasks -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'assistant'; text = $markerlessPacket },
            @{ role = 'user'; text = 'option 2' }))
    if ($c12.Found) { Fail "C12: markerless fallback must not authorize option 2" }
    Write-Pass "reader (interim): markerless option 2 stays refused"
    $noPending = New-PendingProject -LastAuthorizedBoundary 'tasks' -WorkingBoundary 'tasks'
    $c13 = Get-SpecrewCapturedBoundaryVerdict -ProjectRoot $noPending -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'assistant'; text = $markerlessPacket },
            @{ role = 'user'; text = 'approved for tasks' }))
    if ($c13.Found) { Fail "C13: markerless fallback must not authorize without a pending verdict state" }
    Write-Pass "reader (interim): markerless approval without pending state stays refused"
    $c14 = Get-SpecrewCapturedBoundaryVerdict -ProjectRoot $pendingPlanTasks -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'assistant'; text = $markerlessPacket },
            @{ role = 'user'; text = 'approved for clarify' }))
    if ($c14.Found) { Fail "C14: approval naming a different boundary must not fall back to pending" }
    Write-Pass "reader (interim): markerless contradicting-boundary approval stays refused"

    # C15: MARKER-BOUND capture is UNAFFECTED by the mitigation - the exact path that records
    # genuine verdicts (incl. instruction-carrying ones) keeps working.
    $c15 = Get-SpecrewCapturedBoundaryVerdict -LastUserMessage 'approved for tasks' -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'assistant'; text = "packet <!-- SPECREW-VERDICT-BOUNDARY: plan -> tasks --> verdict?" }))
    if (-not $c15.Found) { Fail "C15: prompt-submit supplied user approval should capture against the prior marker (reason=$($c15.Reason))" }
    if ($c15.FromBoundary -ne 'plan' -or $c15.ToBoundary -ne 'tasks') { Fail "C15: expected plan->tasks capture, got '$($c15.FromBoundary)->$($c15.ToBoundary)'" }
    Write-Pass "reader: marker-bound capture stays fully active under the mitigation"

    # C15a-numeric: even with a marker, a bare option number is not an authorization token. The packet text may
    # use numbered labels for readability, but only an explicit verdict utterance can cross the boundary.
    $c15Numeric = Get-SpecrewCapturedBoundaryVerdict -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'assistant'; text = "packet <!-- SPECREW-VERDICT-BOUNDARY: plan -> tasks --> 1. approved for tasks" },
            @{ role = 'user'; text = '1' }))
    if ($c15Numeric.Found) { Fail "C15a-numeric: bare 1 must not authorize a marker-bound packet" }
    Write-Pass "reader: bare numeric reply never authorizes, even against a numbered marker-bound packet"

    # C15b: the prompt-submit seam must not reintroduce machinery that the structured transcript parser rejects.
    $c15b = Get-SpecrewCapturedBoundaryVerdict -LastUserMessage '<hook_prompt hook_run_id="stop:test">approved for tasks</hook_prompt>' -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'assistant'; text = "packet <!-- SPECREW-VERDICT-BOUNDARY: plan -> tasks --> verdict?" }))
    if ($c15b.Found) { Fail "C15b: synthetic hook_prompt text must not authorize the prior marker" }
    if ($c15b.Reason -ne 'awaiting-response') { Fail "C15b: expected awaiting-response after excluding synthetic hook_prompt, got '$($c15b.Reason)'" }
    Write-Pass "reader: synthetic prompt-submit seam excludes hook machinery"

    # C16: prompt-submit markerless fallback likewise refuses while disabled.
    $c16 = Get-SpecrewCapturedBoundaryVerdict -ProjectRoot $pendingPlanTasks -LastUserMessage '1' -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'assistant'; text = $markerlessPacket }))
    if ($c16.Found) { Fail "C16: the disabled fallback authorized a prompt-submit bare 1" }
    if ($c16.Reason -ne 'fallback-capture-disabled-interim') { Fail "C16: expected fallback-capture-disabled-interim, got '$($c16.Reason)'" }
    Write-Pass "reader (interim): prompt-submit markerless path refuses while the mitigation is active"

    # C17 (DEC-198-GOV-003 regression, maintainer-instructed): the tokenizer-level form of the exact sequence.
    $hookFeedbackTurn = 'Stop hook feedback: Specrew: boundary state is pending. AWAITING YOUR VERDICT: if you already approved, please re-confirm. Give the boundary verdict to authorize it.'
    $c17a = Get-SpecrewCapturedBoundaryVerdict -ProjectRoot $pendingPlanTasks -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'assistant'; text = $markerlessPacket },
            @{ role = 'user'; text = $hookFeedbackTurn }))
    if ($c17a.Found) { Fail "C17a: hook-injected approval-shaped machinery text produced a fallback authorization (the GOV-001/GOV-003 fabrication)" }
    Write-Pass "regression: hook-injected user-role machinery text cannot produce fallback authorization"
    $c17b = Get-SpecrewCapturedBoundaryVerdict -ProjectRoot $pendingPlanTasks -TranscriptPath (New-Transcript -Turns @(
            @{ role = 'assistant'; text = $markerlessPacket },
            @{ role = 'assistant'; text = 'approved for tasks - proceeding.' }))
    if ($c17b.Found) { Fail "C17b: agent-authored approval text produced a fallback authorization" }
    Write-Pass "regression: agent-authored approval text cannot produce fallback authorization"

    # C18 (T032/FR-043): replay BOTH July 11 field incidents as immutable transcript fixtures through the actual
    # authority writer. Each fixture contains a rendered markerless packet, hook feedback persisted as a user-role
    # turn, and no human reply. Capture must leave the context/ledger and pending artifact byte-identical.
    Assert-FabricationFixtureDoesNotAuthorize `
        -FixtureName 'dec-198-gov-001.jsonl' `
        -LastAuthorizedBoundary 'review-signoff' `
        -WorkingBoundary 'retro' `
        -ExpectedBoundary 'review-signoff -> retro' `
        -ExpectedApprovalPhrase 'approved for retro'
    Assert-FabricationFixtureDoesNotAuthorize `
        -FixtureName 'dec-198-gov-003.jsonl' `
        -LastAuthorizedBoundary 'retro' `
        -WorkingBoundary 'iteration-closeout' `
        -ExpectedBoundary 'retro -> iteration-closeout' `
        -ExpectedApprovalPhrase 'approved for iteration-closeout'
    Write-Pass "T032 exact fabrication fixtures: no ledger entry and no pending-artifact consumption"

    # ---- T004 part 3: BOTH capture paths, ONE authorization ------------------------------------------------
    # One human verdict reaches the write path TWICE by design - the UserPromptSubmit/PreInvocation hook and
    # again Stop at end-of-turn, both reading the same transcript. Two failure directions, both pinned here:
    #
    #   DOUBLE-capture: one verdict becomes two authorizations. The FABRICATION direction, and the
    #                   unrecoverable one - two ledger entries are indistinguishable from two real approvals.
    #   ZERO-capture:   neither path fires and the verdict is lost. Recoverable, because the human re-states.
    #
    # These drive the REAL entry point (Invoke-SpecrewBoundaryVerdictCapture) against a real project, not the
    # classifier in isolation - the wiring is what drifts, so the wiring is what is measured.
    # Feature 203 T004 (FR-022): the human entry carries the host's message id and origin, as the hosts record them, so the
    # writer can cite the turn and read it back; a capture with no citation records nothing.
    function New-CaptureTranscript {
        param([string]$Path, [string]$HumanText, [string]$MessageId = ('prompt-' + [guid]::NewGuid().ToString('N').Substring(0, 12)))
        # Feature 207 E84a C: each record carries the uuid and timestamp a real Claude record always has (the host-order check
        # finds the cited record by its uuid); the packet is written before the reply.
        $packetAt = ([DateTimeOffset]::UtcNow.AddSeconds(-1).ToString('o') | ConvertTo-Json); $replyAt = ([DateTimeOffset]::UtcNow.ToString('o') | ConvertTo-Json)
        $lines = @(
            ('{"role":"assistant","uuid":' + ([guid]::NewGuid().ToString() | ConvertTo-Json) + ',"timestamp":' + $packetAt + ',"message":{"content":[{"type":"text","text":' + (("Packet body.`n`n<!-- SPECREW-VERDICT-BOUNDARY: tasks -> before-implement -->") | ConvertTo-Json) + '}]}}')
            # Feature 203 T013: the shape Claude Code writes for a typed message (turnOrigin human, promptSource typed).
            ('{"role":"user","uuid":' + ([guid]::NewGuid().ToString() | ConvertTo-Json) + ',"timestamp":' + $replyAt + ',"promptId":' + ($MessageId | ConvertTo-Json) + ',"turnOrigin":"human","promptSource":"typed","origin":{"kind":"human"},"message":{"content":[{"type":"text","text":' + ($HumanText | ConvertTo-Json) + '}]}}')
        )
        Set-Content -LiteralPath $Path -Value $lines -Encoding UTF8
        return $Path
    }
    # The prompt path as the hook runs it: the router reserves the message the host handed over (its id, content hash and
    # the dispatcher's origin), then the verdict capture cites that message by id.
    function Invoke-PromptCapture {
        param([string]$ProjectRoot, [string]$Text, [string]$HostKind = '', [string]$TurnOrigin = 'typed-user', [string]$TranscriptPath = $null,
            [string]$NowUtc = '2026-08-22T12:00:00Z', [string]$LastAuthorizedBoundary = 'tasks', [string]$MessageId = ('prompt-' + [guid]::NewGuid().ToString('N').Substring(0, 12)))
        Invoke-SpecrewTypedAuthorityCapture -ProjectRoot $ProjectRoot -Response $Text -HostKind $HostKind -SourceEvent 'UserPromptSubmit' -NowUtc $NowUtc `
            -TurnPosition 'prompt-entry' -TurnArrival $NowUtc -MessageId $MessageId -SessionId 'vcb' -TurnOrigin $TurnOrigin
        return (Invoke-SpecrewBoundaryVerdictCapture -ProjectRoot $ProjectRoot -TranscriptPath $TranscriptPath -HostKind $HostKind `
                -LastUserMessage $Text -LastAuthorizedBoundary $LastAuthorizedBoundary -Source 'UserPromptSubmit' -NowUtc $NowUtc -TurnOrigin $TurnOrigin -MessageId $MessageId)
    }
    function Get-CaptureLedger {
        param([string]$ProjectRoot)
        $ctx = Get-Content -LiteralPath (Join-Path $ProjectRoot '.specrew\start-context.json') -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 12
        return @($ctx.boundary_enforcement.verdict_history)
    }

    $captureVerdictText = 'approved for before-implement'

    # (1) Prompt-submit is PRIMARY: it fires, and the Stop re-fire does NOT double-write.
    $p1 = New-PendingProject -LastAuthorizedBoundary 'tasks' -WorkingBoundary 'before-implement'
    $t1 = New-CaptureTranscript -Path (Join-Path $scratch 'cap-primary.jsonl') -HumanText $captureVerdictText
    $promptCapture = Invoke-SpecrewBoundaryVerdictCapture -ProjectRoot $p1 -TranscriptPath $t1 `
        -LastAuthorizedBoundary 'tasks' -Source 'UserPromptSubmit' -NowUtc '2026-08-10T12:00:00Z'
    if (-not $promptCapture.authorized) { Fail "prompt-submit primary did not authorize (reason=$($promptCapture.reason))" }
    if (@(Get-CaptureLedger -ProjectRoot $p1).Count -ne 1) { Fail "prompt-submit primary wrote $(@(Get-CaptureLedger -ProjectRoot $p1).Count) entries, expected 1" }
    Write-Pass 'T004 part 3 (1): prompt-submit is primary and authorizes on the human turn'

    # The SAME verdict, re-read at Stop. recorded_at differs, so any id-based dedup would miss it.
    $stopRefire = Invoke-SpecrewBoundaryVerdictCapture -ProjectRoot $p1 -TranscriptPath $t1 `
        -LastAuthorizedBoundary 'before-implement' -Source 'stop' -NowUtc '2026-08-10T12:05:00Z'
    $ledger1 = @(Get-CaptureLedger -ProjectRoot $p1)
    if ($ledger1.Count -ne 1) { Fail "DOUBLE-CAPTURE: the Stop re-fire produced $($ledger1.Count) authorizations for ONE verdict" }
    Write-Pass "T004 part 3 (1): the Stop re-fire does NOT double-write (still 1 entry; refire reason=$($stopRefire.reason))"

    # (2) Prompt-submit ABSENT - the real stale-wiring condition, not a hypothetical. Stop still captures.
    $p2 = New-PendingProject -LastAuthorizedBoundary 'tasks' -WorkingBoundary 'before-implement'
    $t2 = New-CaptureTranscript -Path (Join-Path $scratch 'cap-fallback.jsonl') -HumanText $captureVerdictText
    $stopOnly = Invoke-SpecrewBoundaryVerdictCapture -ProjectRoot $p2 -TranscriptPath $t2 `
        -LastAuthorizedBoundary 'tasks' -Source 'stop' -NowUtc '2026-08-10T12:00:00Z'
    if (-not $stopOnly.authorized) { Fail "ZERO-CAPTURE: with prompt-submit unwired, Stop did not capture (reason=$($stopOnly.reason))" }
    if (@(Get-CaptureLedger -ProjectRoot $p2).Count -ne 1) { Fail "Stop fallback wrote the wrong number of entries" }
    Write-Pass 'T004 part 3 (2): with prompt-submit ABSENT, the Stop fallback still captures'
    # Feature 203 T013 (B5F-066, triage gap 2): the verdict the Stop fallback recorded is used: its turn is registered on the
    # ledger with the transcript it was read from, so the sender check can find it.
    $fallbackEntry = @(Get-CaptureLedger -ProjectRoot $p2)[-1]
    $covers = Find-SpecrewCycleScopedAuthorization -ProjectRoot $p2 -History @($fallbackEntry) -ToBoundary 'before-implement' -FromBoundary 'tasks' -LastAuthorizedBoundary 'tasks' 2>$null
    if ($null -eq $covers) { Fail "the verdict the Stop fallback recorded covers nothing: its turn is not on the ledger (turn_identity=$($fallbackEntry.turn_identity))" }
    Write-Pass 'T013 (gap 2): the verdict the Stop fallback recorded is found and used'

    # (3) Both wired: exactly ONE authorization fact exists for one verdict.
    $p3 = New-PendingProject -LastAuthorizedBoundary 'tasks' -WorkingBoundary 'before-implement'
    $t3 = New-CaptureTranscript -Path (Join-Path $scratch 'cap-both.jsonl') -HumanText $captureVerdictText
    $null = Invoke-SpecrewBoundaryVerdictCapture -ProjectRoot $p3 -TranscriptPath $t3 -LastAuthorizedBoundary 'tasks' -Source 'PreInvocation' -NowUtc '2026-08-10T12:00:00Z'
    $null = Invoke-SpecrewBoundaryVerdictCapture -ProjectRoot $p3 -TranscriptPath $t3 -LastAuthorizedBoundary 'before-implement' -Source 'stop' -NowUtc '2026-08-10T12:00:30Z'
    $null = Invoke-SpecrewBoundaryVerdictCapture -ProjectRoot $p3 -TranscriptPath $t3 -LastAuthorizedBoundary 'before-implement' -Source 'stop' -NowUtc '2026-08-10T12:01:00Z'
    $ledger3 = @(Get-CaptureLedger -ProjectRoot $p3)
    if ($ledger3.Count -ne 1) { Fail "DOUBLE-CAPTURE: both paths wired produced $($ledger3.Count) authorizations for ONE verdict" }
    if ([string]$ledger3[0].to_boundary -ne 'before-implement') { Fail "the single entry names the wrong boundary: $($ledger3[0].to_boundary)" }
    Write-Pass 'T004 part 3 (3): both paths wired, and three write attempts leave exactly ONE authorization fact'

    # Feature 203 T004 (FR-019, FR-022): the key is the cited turn, and a verdict answers only a waiting crossing. The same
    # turn arriving again (the prompt write and the Stop write of one message) is one authorization; a different turn
    # typed after the crossing was paid has nothing to answer and records nothing. The text-keyed guard this replaced let
    # a second verdict for a boundary already crossed append to the ledger as a second approval.
    $p4 = New-PendingProject -LastAuthorizedBoundary 'tasks' -WorkingBoundary 'before-implement'
    $cite = New-SpecrewCitedVerdictTurn -Text 'approved for before-implement'
    $null = Add-SpecrewBoundaryAuthorization -ProjectRoot $p4 -CurrentBoundary 'tasks' -AuthorizedBoundary 'before-implement' `
        -AuthorizingHuman 'unattributed' -VerdictText 'approved for before-implement' -RecordedAt '2026-08-10T12:00:00Z' -EvidenceSource 'hook-captured-from-transcript' @cite
    $null = Add-SpecrewBoundaryAuthorization -ProjectRoot $p4 -CurrentBoundary 'before-implement' -AuthorizedBoundary 'before-implement' `
        -AuthorizingHuman 'unattributed' -VerdictText 'approved for before-implement' -RecordedAt '2026-08-10T12:00:30Z' -EvidenceSource 'hook-captured-from-transcript' @cite
    if (@(Get-CaptureLedger -ProjectRoot $p4).Count -ne 1) { Fail 'the writer is not idempotent on the same cited turn' }
    $cite = New-SpecrewCitedVerdictTurn -Text 'approved for before-implement - and also raise the codex window'
    $lateRefusal = $null
    try {
        $null = Add-SpecrewBoundaryAuthorization -ProjectRoot $p4 -CurrentBoundary 'before-implement' -AuthorizedBoundary 'before-implement' `
            -AuthorizingHuman 'unattributed' -VerdictText 'approved for before-implement - and also raise the codex window' -RecordedAt '2026-08-10T12:01:00Z' -EvidenceSource 'hook-captured-from-transcript' @cite
    }
    catch { $lateRefusal = $_.Exception.Message }
    if (@(Get-CaptureLedger -ProjectRoot $p4).Count -ne 1 -or [string]$lateRefusal -notmatch 'no-pending-crossing') { Fail "a verdict typed after its crossing was paid must record nothing (refusal: '$lateRefusal')" }
    Write-Pass 'T004 part 3: the writer is idempotent on the cited turn, and a later verdict with nothing waiting records nothing'

    # ---- W45 (2026-08-22): PROMPT-ENTRY CAPTURE WITH NO TRANSCRIPT ----------------------------------------
    # Verdict capture required a transcript, and on hosts whose prompt event carries none (Copilot's
    # userPromptSubmitted) the prompt-entry call bailed 'no-transcript' - capture landed only at Stop,
    # AFTER the turn processing the verdict. Observed: the human typed the phrase, the session read
    # start-context mid-turn, saw unauthorized, and asked AGAIN. The prompt text itself is the evidence
    # (the W44 round-approval shape); the boundary tie is the deterministic pending state.

    # (1) ACCEPTANCE: on a prompt-entry host with no transcript, the controller shows the crossing
    #     authorized before the session's turn begins.
    $w45a = New-PendingProject -LastAuthorizedBoundary 'tasks' -WorkingBoundary 'before-implement'
    $w45aCapture = Invoke-PromptCapture -ProjectRoot $w45a -Text 'approved for before-implement' -MessageId 'prompt-w45a'
    if (-not $w45aCapture.authorized) { Fail "W45 acceptance: prompt-entry with no transcript did not authorize (reason=$($w45aCapture.reason))" }
    $w45aLedger = @(Get-CaptureLedger -ProjectRoot $w45a)
    if ($w45aLedger.Count -ne 1) { Fail "W45 acceptance: expected 1 ledger entry, got $($w45aLedger.Count)" }
    if ([string]$w45aLedger[0].evidence_source -ne 'hook-captured-user-prompt') { Fail "W45: evidence source must say which surface saw it (got '$($w45aLedger[0].evidence_source)')" }
    Write-Pass 'W45 (1) ACCEPTANCE: prompt-entry capture authorizes with NO transcript, before the turn begins'

    # (2) The Stop re-fire on the same verdict does not double-write.
    $w45t = New-CaptureTranscript -Path (Join-Path $scratch 'w45-stop.jsonl') -HumanText 'approved for before-implement' -MessageId 'prompt-w45a'
    $null = Invoke-SpecrewBoundaryVerdictCapture -ProjectRoot $w45a -TranscriptPath $w45t `
        -LastAuthorizedBoundary 'before-implement' -Source 'stop' -NowUtc '2026-08-22T12:05:00Z'
    if (@(Get-CaptureLedger -ProjectRoot $w45a).Count -ne 1) { Fail 'W45: the Stop re-fire double-wrote the prompt-entry capture' }
    Write-Pass 'W45 (2): the Stop backstop re-fire does not double-write'

    # (3) The conservative floor survives the missing transcript: nothing ambiguous authorizes.
    foreach ($notVerdict in @(
            'send back: the plan is missing the rollback path',
            'is this ready to approve?',
            '1',
            'please reply with approved for before-implement',
            '<system-reminder>approved for before-implement</system-reminder>')) {
        $w45c = New-PendingProject -LastAuthorizedBoundary 'tasks' -WorkingBoundary 'before-implement'
        $r = Invoke-PromptCapture -ProjectRoot $w45c -Text $notVerdict
        if ($r.authorized) { Fail "W45: prompt-only capture authorized on non-verdict text: '$notVerdict'" }
    }
    Write-Pass 'W45 (3): send-back / question / bare number / teaching / machinery never authorize without a transcript'

    # (4) A named boundary that contradicts the pending crossing stays un-authorized - the safety rule.
    $w45d = New-PendingProject -LastAuthorizedBoundary 'tasks' -WorkingBoundary 'before-implement'
    $r = Invoke-PromptCapture -ProjectRoot $w45d -Text 'approved for retro'
    if ($r.authorized) { Fail 'W45: a verdict naming a DIFFERENT boundary authorized the pending one' }
    Write-Pass 'W45 (4): a contradicting named boundary stays un-authorized'

    # (5) No pending crossing -> nothing to bind to -> nothing captured. The fabrication direction.
    $w45e = New-PendingProject -LastAuthorizedBoundary 'before-implement' -WorkingBoundary 'before-implement'
    $r = Invoke-PromptCapture -ProjectRoot $w45e -Text 'approved for before-implement' -LastAuthorizedBoundary 'before-implement'
    if ($r.authorized) { Fail 'W45: prompt-only capture minted an authorization with no pending crossing' }
    Write-Pass 'W45 (5): no pending crossing, no capture - the prompt path cannot fabricate'

    # (6) A STOP event with no transcript still bails: the prompt path is prompt-entry ONLY, because at
    #     Stop the "last user message" is not fresh by construction.
    $w45f = New-PendingProject -LastAuthorizedBoundary 'tasks' -WorkingBoundary 'before-implement'
    $r = Invoke-SpecrewBoundaryVerdictCapture -ProjectRoot $w45f -TranscriptPath $null `
        -LastUserMessage 'approved for before-implement' -LastAuthorizedBoundary 'tasks' -Source 'stop' -NowUtc '2026-08-22T12:00:00Z'
    if ($r.authorized -or $r.reason -ne 'no-transcript') { Fail "W45: a Stop event without a transcript must stay 'no-transcript' (got authorized=$($r.authorized) reason=$($r.reason))" }
    Write-Pass 'W45 (6): the prompt-only path is prompt-entry only; Stop without a transcript still declines'

    # (7) A transcript-bearing call never takes the prompt-only branch: the send-back-first window rule
    #     survives. Transcript holds the packet and a send-back; the live prompt approves. The forward
    #     scan must still hit the send-back and refuse - prompt-only must not rescue what the transcript
    #     path deliberately blocks.
    $w45g = New-PendingProject -LastAuthorizedBoundary 'tasks' -WorkingBoundary 'before-implement'
    $w45gt = Join-Path $scratch 'w45-sendback.jsonl'
    $sbLines = @(
        ('{"role":"assistant","message":{"content":[{"type":"text","text":' + (("Packet body.`n`n<!-- SPECREW-VERDICT-BOUNDARY: tasks -> before-implement -->") | ConvertTo-Json) + '}]}}')
        ('{"role":"user","message":{"content":[{"type":"text","text":' + ('send back: the hardening gate is still tbd' | ConvertTo-Json) + '}]}}')
    )
    Set-Content -LiteralPath $w45gt -Value $sbLines -Encoding UTF8
    $r = Invoke-PromptCapture -ProjectRoot $w45g -Text 'approved for before-implement' -TranscriptPath $w45gt
    if ($r.authorized) { Fail 'W45: with a transcript present, the prompt-only path rescued an approval past a send-back' }
    Write-Pass 'W45 (7): a transcript-bearing call keeps every transcript conservatism - no rescue past a send-back'

    # (8) Co-review round 6 (iteration 002): a prompt the dispatcher did not find typed by the human authorizes nothing,
    #     with or without a transcript; the same prompt typed by the human still does.
    foreach ($origin in @('host-injected', 'unknown')) {
        $w45h = New-PendingProject -LastAuthorizedBoundary 'tasks' -WorkingBoundary 'before-implement'
        $r = Invoke-PromptCapture -ProjectRoot $w45h -Text 'approved for before-implement' -TurnOrigin $origin
        if ($r.authorized -or @(Get-CaptureLedger -ProjectRoot $w45h).Count -ne 0) { Fail "W45: a prompt whose origin is '$origin' authorized the pending crossing" }
        $w45ht = New-CaptureTranscript -Path (Join-Path $scratch "w45h-$origin.jsonl") -HumanText 'approved for before-implement'
        $r = Invoke-PromptCapture -ProjectRoot $w45h -Text 'approved for before-implement' -TurnOrigin $origin -TranscriptPath $w45ht
        if ($r.authorized -or @(Get-CaptureLedger -ProjectRoot $w45h).Count -ne 0) { Fail "W45: a prompt whose origin is '$origin' authorized the pending crossing from its transcript" }
    }
    $w45i = New-PendingProject -LastAuthorizedBoundary 'tasks' -WorkingBoundary 'before-implement'
    $r = Invoke-PromptCapture -ProjectRoot $w45i -Text 'approved for before-implement'
    if (-not $r.authorized) { Fail "W45: a typed prompt no longer authorizes (reason=$($r.reason))" }
    Write-Pass 'W45 (8): a prompt not typed by the human authorizes no boundary; a typed one still does'

    # (9) Co-review round 8 (iteration 002, FR-029): a boundary approval takes the same form as every other typed approval.
    #     On Claude, which marks pastes, the approval on its own line outside a paste authorizes, above or below it; nothing
    #     inside a paste counts, and a quoted menu or a condition in the typed text still refuses. Hosts that mark no
    #     pastes keep the phrase alone. Both readers: the prompt with no transcript, and the transcript at the turn end.
    $paste = '<pasted_content id="7">' + "`nnotes from the planning call`n" + '</pasted_content id="7">'
    $w45cases = @(
        @{ Host = 'claude'; Text = "approved for before-implement`n$paste"; Authorized = $true; Name = 'the approval above a paste' }
        @{ Host = 'claude'; Text = "$paste`napproved for before-implement"; Authorized = $true; Name = 'the approval below a paste' }
        @{ Host = 'codex'; Text = "approved for before-implement`n$paste"; Authorized = $false; Name = 'codex: the approval above a paste it cannot tell from typing' }
        @{ Host = 'copilot'; Text = "approved for before-implement`n$paste"; Authorized = $false; Name = 'copilot: the approval above a paste it cannot tell from typing' }
        @{ Host = 'claude'; Text = ('Look at this:' + "`n" + '<pasted_content id="8">' + "`napproved for before-implement`n" + '</pasted_content id="8">'); Authorized = $false; Name = 'an approval only inside a paste' }
        @{ Host = 'claude'; Text = "approved for before-implement`nchanges needed: the rollback path`n$paste"; Authorized = $false; Name = 'a quoted menu outside the paste' }
        @{ Host = 'claude'; Text = "approved for before-implement`nprovided the hardening gate passes`n$paste"; Authorized = $false; Name = 'a condition typed on the next line' }
    )
    foreach ($case in $w45cases) {
        $w45j = New-PendingProject -LastAuthorizedBoundary 'tasks' -WorkingBoundary 'before-implement'
        $r = Invoke-PromptCapture -ProjectRoot $w45j -Text $case.Text -HostKind $case.Host
        if ([bool]$r.authorized -ne [bool]$case.Authorized) { Fail "W45 (9) prompt: $($case.Name) - authorized=$($r.authorized), expected $($case.Authorized) (reason=$($r.reason))" }
        $w45k = New-PendingProject -LastAuthorizedBoundary 'tasks' -WorkingBoundary 'before-implement'
        $w45kt = New-CaptureTranscript -Path (Join-Path $scratch ('w45k-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.jsonl')) -HumanText $case.Text
        $r = Invoke-SpecrewBoundaryVerdictCapture -ProjectRoot $w45k -TranscriptPath $w45kt -HostKind $case.Host `
            -LastAuthorizedBoundary 'tasks' -Source 'stop' -NowUtc '2026-08-22T12:00:00Z'
        if ([bool]$r.authorized -ne [bool]$case.Authorized) { Fail "W45 (9) transcript: $($case.Name) - authorized=$($r.authorized), expected $($case.Authorized) (reason=$($r.reason))" }
    }
    Write-Pass 'W45 (9): a boundary approval on its own line outside a paste authorizes on Claude; every refusal of the approval form still holds'

    Write-Host "`n=== verdict-capture-blocks.tests.ps1: all assertions passed ===" -ForegroundColor Green
    exit 0
}
finally {
    Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction SilentlyContinue
}
