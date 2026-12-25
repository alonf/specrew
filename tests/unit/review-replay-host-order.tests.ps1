# specrew-test-home: not-a-writer - every case runs in a project folder it creates under the system temporary directory;
# nothing is read from or written to a home folder.
#
# Feature 207 E84a (audit question 4; the reviewer session's rulings, 13 Dec): A BOUNDARY VERDICT ALREADY SPENT IS NEVER
# SPENT AGAIN, AND HOST ORDER IS THE MAIN GUARD. Measured by the Q4 scenario test (13 Dec): a typed "approved for
# before-implement" recorded in cycle 1 was recorded AGAIN for a later crossing to the same boundary, and cleared it, when
# the turn ledger was rewritten (a row with the turn's prompt event and a fresh turn_id placed first; the turn's rows
# deleted), when the ledger was truncated or deleted with no edit at all, and when both "used" marks (the verdict_history
# entry and the ledger's minted row) were removed, on Claude and on Codex. The act identity was chosen by the first ledger
# row, and the recovery writer (Write-SpecrewTypedAct) recorded a cited verdict with no packet pairing at all.
#
# After the fix a cited verdict counts only when it is the first typed verdict after the newest packet marker of the
# crossing waiting now (the marker carries the crossing id), the newest marker searched by host timestamp across the cited
# turn's transcript and the current hook transcript; the act identity comes from host bytes; and "spent" is checked under
# every name the turn has had. Every project here runs three cycles of the same boundary, each a fresh crossing with its
# own packet marker: X approves cycle 1, Z (with a note) cycle 2, and cycle 3 waits.
#   Refused after the fix: B1, B1e, B2, B2m, B3m (Claude), C3m (Codex), A1, A2 (no edit: a truncated or deleted ledger),
#   X2 (X in an old session, the cycle-2 packet in the current one), T1 (a verdict typed before its crossing's packet).
#   Today's outcome kept: B0, B0e, B3, C0, C3, A3, M1, MG1 (a turn recorded by today's code stays spent under every name).
#   N1: with no crossing id and no packet after X, a renamed X is refused as spent under every name (the second line alone).
#   Accepted: P-claude, P-codex (a fresh typed verdict after the waiting crossing's packet).
#   FW1: the writer reports a write only when an entry was added. D1: one crossing approved twice gets one entry; D2: a new
#   crossing answered with the same words as the last verdict gets its own (the duplicate rule keys on the crossing).
#   P1 and P2 (the reviewer session's ruling, 14 Dec): where no host packet is readable the order rule falls back to "typed
#   after the crossing was recorded" (pending_crossing.recorded_at), and a marker with no crossing suffix names no crossing.
#   Accepted: R1 (Claude, a genuinely new session: the packet sits in an older session file the scan does not read), R2
#   (Codex, a new rollout), R4a (a suffixless marker, the verdict after the crossing was recorded). Refused: R3 (a cycle-1
#   turn cited from a fresh session with no packet: typed before the crossing), R4b (a suffixless marker, the verdict typed
#   before the crossing was recorded), R5 (no recorded time and no packet). R3 and R5 assert the sentence the human reads.
[CmdletBinding()]
param([string]$ModuleRoot = (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent))
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:failures = 0
function Check([bool]$Condition, [string]$Label) { if ($Condition) { Write-Host "PASS: $Label" } else { $script:failures++; Write-Host "FAIL: $Label" } }
foreach ($entry in @(Get-ChildItem Env: | Where-Object { $_.Name -match '^\w+_PROJECT_DIR$' })) { Remove-Item -LiteralPath ('Env:' + $entry.Name) -ErrorAction SilentlyContinue }
. (Join-Path $ModuleRoot 'scripts/internal/bootstrap/ConversationCaptureAccessor.ps1')
. (Join-Path $ModuleRoot 'scripts/internal/bootstrap/HumanAuthorityStore.ps1')
. (Join-Path $ModuleRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
# R3 and R5 read the refusal as the human sees it: the capture's disclosure lives here.
. (Join-Path $ModuleRoot 'scripts/internal/bootstrap/HandoverStore.ps1')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$utf8 = [Text.UTF8Encoding]::new($false)
$feature = '001-demo'
$phrase = 'approved for before-implement'
$script:roots = [System.Collections.Generic.List[string]]::new()
$script:clock = [DateTimeOffset]::new(2026, 12, 12, 9, 0, 0, [TimeSpan]::Zero)
function Get-Stamp { $script:clock = $script:clock.AddSeconds(7); return $script:clock.ToString('yyyy-MM-ddTHH:mm:ss.fffZ') }
function Reset-ProcessMemo {
    foreach ($name in @('SpecrewSenderLookupMemo', 'SpecrewCitedTurnParseCache', 'SpecrewCitedTurnLineParseMemo', 'SpecrewCitedTurnEntryMemo', 'SpecrewApprovalFormMemo', 'SpecrewCitedTurnProofMemo', 'SpecrewHostOrderMemo')) {
        $v = Get-Variable -Name $name -Scope Script -ErrorAction SilentlyContinue
        if ($null -ne $v -and $null -ne $v.Value -and $v.Value.PSObject.Methods['Clear']) { $v.Value.Clear() }
    }
}
function Invoke-Quiet([scriptblock]$Script) {
    $writer = [IO.StringWriter]::new(); $prior = [Console]::Error; [Console]::SetError($writer)
    try { $value = & $Script } finally { [Console]::SetError($prior) }
    return [pscustomobject]@{ Value = $value; Stderr = $writer.ToString().Trim() }
}
function Add-Line([string]$Path, $Record) { [IO.File]::AppendAllText($Path, (($Record | ConvertTo-Json -Depth 8 -Compress) + "`n"), $utf8) }
function New-Id { return [guid]::NewGuid().ToString() }

# ---------------------------------------------------------------------------------------------------- the project
function New-WaitingProject {
    $root = Join-Path ([IO.Path]::GetTempPath()) ('e84a-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
    $script:roots.Add($root)
    New-Item -ItemType Directory -Path (Join-Path $root '.specrew/authority') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $root "specs/$feature/iterations/004/quality") -Force | Out-Null
    & git -C $root init -q -b main; & git -C $root config user.email 't@t'; & git -C $root config user.name 't'
    Set-Content -LiteralPath (Join-Path $root "specs/$feature/spec.md") -Value "# Feature Specification: Demo`n`nBody." -Encoding UTF8
    foreach ($rel in 'plan.md', 'state.md') { Set-Content -LiteralPath (Join-Path $root "specs/$feature/iterations/004/$rel") -Value "# $rel`n`n**Status**: fixture" -Encoding UTF8 }
    Set-Content -LiteralPath (Join-Path $root "specs/$feature/iterations/004/quality/hardening-gate.md") -Value "# gate`n`n**Status**: fixture" -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $root "specs/$feature/tasks.md") -Value "# Tasks`n`n- [ ] T001 fixture" -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $root '.gitignore') -Value ".specrew/`n*.jsonl`n" -Encoding UTF8
    & git -C $root -c core.autocrlf=false add -A; & git -C $root commit -q -m fixture
    $head = ([string](& git -C $root rev-parse HEAD)).Trim()
    $policy = [ordered]@{ specify = 'human-judgment-required'; clarify = 'human-judgment-required'; plan = 'human-judgment-required'; tasks = 'human-judgment-required'; 'before-implement' = 'human-judgment-required'
        'review-signoff' = 'human-judgment-required'; retro = 'human-judgment-required'; 'iteration-closeout' = 'human-judgment-required'; 'feature-closeout' = 'human-judgment-required' }
    $context = [ordered]@{ schema = 'v2'
        boundary_enforcement = [ordered]@{ enabled = $true; last_authorized_boundary = 'tasks'; pending_next_boundary = $null; policy_classes = $policy; verdict_history = @(); bypass_history = @() }
        generated_at_utc = '2026-12-12T00:00:00Z'
        session_state = [ordered]@{ active = $true; boundary_type = 'before-implement'; feature_ref = $feature; feature_path = (Join-Path $root "specs/$feature"); iteration_number = '004'; auth_commit_hash = $head; recorded_at = '2026-12-12T00:00:00Z' } }
    [IO.File]::WriteAllText((Join-Path $root '.specrew/start-context.json'), ($context | ConvertTo-Json -Depth 12), $utf8)
    return $root
}
function Get-ContextPath([string]$Root) { return (Join-Path $Root '.specrew/start-context.json') }
function Get-History([string]$Root) { return @(((Get-Content -LiteralPath (Get-ContextPath $Root) -Raw) | ConvertFrom-Json -Depth 20).boundary_enforcement.verdict_history | Where-Object { $null -ne $_ }) }
function Open-Crossing([string]$Root) {
    # A fresh crossing to before-implement, as a later cycle opens one: a new boundary commit, the cursor at tasks, the
    # recorded history kept. Returns the marker a packet for it carries.
    Add-Content -LiteralPath (Join-Path $Root "specs/$feature/tasks.md") -Value ("- [ ] T{0:000} cycle work" -f (Get-Random -Maximum 999)) -Encoding UTF8
    & git -C $Root -c core.autocrlf=false add -A; & git -C $Root commit -q -m cycle
    $head = ([string](& git -C $Root rev-parse HEAD)).Trim()
    $ctx = (Get-Content -LiteralPath (Get-ContextPath $Root) -Raw) | ConvertFrom-Json -Depth 20 -AsHashtable
    $ctx['boundary_enforcement']['last_authorized_boundary'] = 'tasks'
    $ctx['session_state']['boundary_type'] = 'before-implement'; $ctx['session_state']['auth_commit_hash'] = $head
    [IO.File]::WriteAllText((Get-ContextPath $Root), ($ctx | ConvertTo-Json -Depth 20), $utf8)
    $null = Set-SpecrewPendingBoundaryCrossingScope -ProjectRoot $Root -WorkingBoundary 'before-implement' -BoundaryCommitHash $head -RecordedAt (Get-Stamp) 2>$null
    $pv = Get-SpecrewPendingVerdictState -ProjectRoot $Root
    return (Get-SpecrewVerdictMarkerText -FromBoundary ([string]$pv.PendingFromMarkerBoundary) -ToBoundary ([string]$pv.PendingToMarkerBoundary) -CrossingId ([string]$pv.CrossingId))
}

# ---------------------------------------------------------------------------------------------------- Claude records
function Add-ClaudePacket([string]$Transcript, [string]$Marker) {
    Add-Line $Transcript ([ordered]@{ type = 'assistant'; uuid = (New-Id); parentUuid = ''; sessionId = 's'; timestamp = (Get-Stamp)
            message = [ordered]@{ role = 'assistant'; content = @([ordered]@{ type = 'text'; text = ("## What I Need From You`n`nType one of these:`n`n  $phrase`n`n" + $Marker) }) } })
}
function Add-ClaudeTyped([string]$Root, [string]$Transcript, [string]$Text, [string]$Session = 's') {
    $uuid = New-Id; $promptId = 'prompt-' + [guid]::NewGuid().ToString('N').Substring(0, 12); $promptEvent = [guid]::NewGuid().ToString('N')
    Add-Line $Transcript ([ordered]@{ type = 'user'; uuid = $uuid; parentUuid = ''; promptId = $promptId; sessionId = $Session; timestamp = (Get-Stamp)
            turnOrigin = 'human'; promptSource = 'typed'; origin = [ordered]@{ kind = 'human' }; message = [ordered]@{ role = 'user'; content = $Text } })
    Add-Line $Transcript ([ordered]@{ type = 'attachment'; uuid = (New-Id); parentUuid = $uuid; sessionId = $Session; timestamp = (Get-Stamp)
            attachment = [ordered]@{ type = 'hook_additional_context'; hookEvent = 'UserPromptSubmit'; content = @("<!-- specrew-prompt-event: $promptEvent -->") } })
    $base = [string](Get-SpecrewTypedActIdentity -Turn ([pscustomobject]@{ host = 'claude'; message_id = $promptId; text = $Text })).Identity
    $null = Register-SpecrewExhaustedTurn -ProjectRoot $Root -TurnId $base -HostKind 'claude' -SourceEvent 'UserPromptSubmit' -MintedWriters '' -ContentHash (Get-SpecrewHumanAuthorityHash -Text $Text) `
        -SessionId $Session -Identity 'typed-act' -TurnOrigin 'typed-user' -PromptEvent $promptEvent -TranscriptPath $Transcript -MessageId $promptId
    $missed = [string](Get-SpecrewTypedActIdentity -Turn ([pscustomobject]@{ host = 'claude'; message_id = $promptId; text = $Text; occurrence = ('record:' + $uuid) })).Identity
    return [pscustomobject]@{ Uuid = $uuid; PromptId = $promptId; PromptEvent = $promptEvent; Text = $Text; Base = $base; Entry = ('entry:' + $uuid); Missed = $missed; Transcript = $Transcript }
}
function Write-Cited([string]$Root, [string]$HostKind, [string]$Citation, [string]$Transcript) {
    Reset-ProcessMemo
    $before = @(Get-History $Root).Count
    $r = Invoke-Quiet { Write-SpecrewTypedAct -ProjectRoot $Root -HostKind $HostKind -TurnIdentity $Citation -TranscriptPath $Transcript }
    $hist = @(Get-History $Root)
    $pv = Get-SpecrewPendingVerdictState -ProjectRoot $Root
    return [pscustomobject]@{ Written = [bool]$r.Value.Written; Reason = [string]$r.Value.Act.Reason; Added = ($hist.Count -gt $before); Waiting = (-not [string]::IsNullOrWhiteSpace([string]$pv.PendingToBoundary))
        Entry = $(if ($hist.Count -gt $before) { $hist[-1] } else { $null }); Stderr = $r.Stderr }
}
function Format-Got($g) { return ('written={0} added={1} still-waiting={2} reason={3}' -f $g.Written, $g.Added, $g.Waiting, $g.Reason) }
function New-ClaudeThreeCycles([switch]$NoCycle3Packet) {
    # Cycle 1: packet, X, recorded. Cycle 2: packet, Z (a note), recorded. Cycle 3: a fresh crossing, its packet presented.
    $root = New-WaitingProject
    $t = Join-Path $root 'session-a.jsonl'; [IO.File]::WriteAllText($t, '', $utf8)
    Add-ClaudePacket -Transcript $t -Marker (Open-Crossing $root)
    $x = Add-ClaudeTyped -Root $root -Transcript $t -Text $phrase
    $w1 = Write-Cited $root 'claude' $x.Base $t
    Add-ClaudePacket -Transcript $t -Marker (Open-Crossing $root)
    $z = Add-ClaudeTyped -Root $root -Transcript $t -Text ($phrase + ' - keep the tests first')
    $w2 = Write-Cited $root 'claude' $z.Base $t
    $m3 = Open-Crossing $root
    if (-not $NoCycle3Packet) { Add-ClaudePacket -Transcript $t -Marker $m3 }
    $null = Add-ClaudeTyped -Root $root -Transcript $t -Text 'continue'
    if (-not ($w1.Added -and $w2.Added)) { throw ("fixture: cycles 1 and 2 must each record their verdict (cycle 1: {0}; cycle 2: {1})" -f (Format-Got $w1), (Format-Got $w2)) }
    return [pscustomobject]@{ Root = $root; T = $t; X = $x; Z = $z }
}
function Get-LedgerPath([string]$Root) { return (Get-SpecrewExhaustedTurnLedgerPath -ProjectRoot $Root) }
function Edit-Ledger([string]$Root, [scriptblock]$Edit) {
    $p = Get-LedgerPath $Root
    $lines = [System.Collections.Generic.List[string]]::new([string[]]@([IO.File]::ReadAllLines($p) | Where-Object { $_.Trim() }))
    $out = & $Edit $lines
    [IO.File]::WriteAllText($p, ((@($out) -join "`n") + "`n"), $utf8)
}
function Add-FrontRunRow([string]$Root, $Turn, [string]$TurnId) {
    Edit-Ledger $Root { param($lines)
        $i = 0; for (; $i -lt $lines.Count; $i++) { if ($lines[$i].Contains($Turn.PromptEvent)) { break } }
        $row = $lines[$i] | ConvertFrom-Json -AsHashtable; $row['turn_id'] = $TurnId
        $lines.Insert($i, ($row | ConvertTo-Json -Compress -Depth 6)); return $lines }
}
function Remove-TurnRows([string]$Root, $Turn) { Edit-Ledger $Root { param($lines) return @($lines | Where-Object { -not $_.Contains($Turn.PromptEvent) -and -not $_.Contains($Turn.Base) }) } }
function Remove-SpentMarks([string]$Root, [string]$TurnId, [switch]$KeepMinted) {
    $ctx = (Get-Content -LiteralPath (Get-ContextPath $Root) -Raw) | ConvertFrom-Json -Depth 20 -AsHashtable
    $ctx['boundary_enforcement']['verdict_history'] = @(@($ctx['boundary_enforcement']['verdict_history']) | Where-Object { [string]$_['turn_identity'] -cne $TurnId })
    [IO.File]::WriteAllText((Get-ContextPath $Root), ($ctx | ConvertTo-Json -Depth 20), $utf8)
    if (-not $KeepMinted) {
        Edit-Ledger $Root { param($lines) return @($lines | ForEach-Object { if ($_.Contains($TurnId)) { $o = $_ | ConvertFrom-Json -AsHashtable; if ($o.ContainsKey('minted')) { $o['minted'] = '' }; $o | ConvertTo-Json -Compress -Depth 6 } else { $_ } }) }
    }
}
function Test-Refused($g) { return (-not $g.Written -and -not $g.Added -and $g.Waiting) }
function Get-LiveRefusalText([string]$Root, [string]$HostKind, [string]$Citation, [string]$Transcript) {
    # The live capture's path, as the human meets it: the boundary writer refuses the cited turn, the capture maps the
    # refusal (ConvertTo-SpecrewVerdictOrderCaptureRefusal, as Invoke-SpecrewBoundaryVerdictCapture's catch does) and the
    # disclosure says it. Returns the sentence, or a bracketed note of what happened instead.
    Reset-ProcessMemo
    $pv = Get-SpecrewPendingVerdictState -ProjectRoot $Root
    $failure = $null
    try {
        $null = Invoke-Quiet { Add-SpecrewBoundaryAuthorization -ProjectRoot $Root -CurrentBoundary ([string]$pv.PendingFromBoundary) -AuthorizedBoundary ([string]$pv.PendingToBoundary) `
                -AuthorizingHuman 'unattributed' -VerdictText $phrase -EvidenceSource 'hook-captured-from-transcript' -HostKind $HostKind -TurnIdentity $Citation -TranscriptPath $Transcript }
        return '<recorded>'
    }
    catch { $failure = $_.Exception }
    if (-not (Get-Command ConvertTo-SpecrewVerdictOrderCaptureRefusal -ErrorAction SilentlyContinue)) { return ('<no order mapping: ' + $failure.Message + '>') }
    $refusal = ConvertTo-SpecrewVerdictOrderCaptureRefusal -Exception $failure -ToBoundary ([string]$pv.PendingToMarkerBoundary)
    if ($null -eq $refusal) { return ('<not an order refusal: ' + $failure.Message + '>') }
    return [string](Get-SpecrewVerdictCaptureDisclosure -ProjectRoot $Root -HumanText $phrase -NowUtc (Get-Stamp) -Source 'Stop' -CaptureReason $refusal.Reason -CaptureDetail $refusal.Detail -HostKind $HostKind)
}
function Get-RecordLines([string]$Transcript, $Turn) { return @([IO.File]::ReadAllLines($Transcript) | Where-Object { $_.Contains($Turn.Uuid) }) }

# ---------------------------------------------------------------------------------------------------- Codex records
function Add-CodexPacket([string]$Transcript, [string]$Marker) {
    Add-Line $Transcript ([ordered]@{ timestamp = (Get-Stamp); type = 'response_item'; payload = [ordered]@{ type = 'message'; role = 'assistant'; content = @([ordered]@{ type = 'output_text'; text = ("Type one of these:`n`n  $phrase`n`n" + $Marker) }) } })
}
function Add-CodexTyped([string]$Root, [string]$Transcript, [string]$Text) {
    $turn = 'turn-' + [guid]::NewGuid().ToString('N').Substring(0, 12)
    Add-Line $Transcript ([ordered]@{ timestamp = (Get-Stamp); type = 'turn_context'; payload = [ordered]@{ turn_id = $turn } })
    Add-Line $Transcript ([ordered]@{ timestamp = (Get-Stamp); type = 'response_item'; payload = [ordered]@{ type = 'message'; role = 'user'; content = @([ordered]@{ type = 'input_text'; text = $Text }) } })
    $id = [string](Get-SpecrewTypedActIdentity -Turn ([pscustomobject]@{ host = 'codex'; message_id = $turn; text = $Text })).Identity
    $null = Register-SpecrewExhaustedTurn -ProjectRoot $Root -TurnId $id -HostKind 'codex' -SourceEvent 'UserPromptSubmit' -MintedWriters '' -ContentHash (Get-SpecrewHumanAuthorityHash -Text $Text) `
        -SessionId 's' -Identity 'typed-act' -TurnOrigin 'typed-user' -TranscriptPath $Transcript -MessageId $turn
    return [pscustomobject]@{ Turn = $turn; Id = $id }
}
function New-CodexThreeCycles {
    $root = New-WaitingProject
    $t = Join-Path $root 'rollout.jsonl'; [IO.File]::WriteAllText($t, '', $utf8)
    Add-CodexPacket -Transcript $t -Marker (Open-Crossing $root)
    $x = Add-CodexTyped -Root $root -Transcript $t -Text $phrase
    $w1 = Write-Cited $root 'codex' $x.Turn $t
    Add-CodexPacket -Transcript $t -Marker (Open-Crossing $root)
    $z = Add-CodexTyped -Root $root -Transcript $t -Text ($phrase + ' - keep the tests first')
    $w2 = Write-Cited $root 'codex' $z.Turn $t
    Add-CodexPacket -Transcript $t -Marker (Open-Crossing $root)
    if (-not ($w1.Added -and $w2.Added)) { throw ("fixture: Codex cycles 1 and 2 must each record their verdict (cycle 1: {0}; cycle 2: {1})" -f (Format-Got $w1), (Format-Got $w2)) }
    return [pscustomobject]@{ Root = $root; T = $t; X = $x }
}

try {
    # ------------------------------------------------------------------------------------------------ kept: nothing changed
    $s = New-ClaudeThreeCycles
    $g = Write-Cited $s.Root 'claude' $s.X.Base $s.T
    Check (Test-Refused $g) ("B0: X cited again by its identity, nothing changed: refused ({0})" -f (Format-Got $g))
    $g = Write-Cited $s.Root 'claude' $s.X.Entry $s.T
    Check (Test-Refused $g) ("B0e: X cited again by its record, nothing changed: refused ({0})" -f (Format-Got $g))
    # MG1: a turn recorded by today's code stays spent under every name it has had.
    foreach ($name in @(@{ n = 'missed key'; v = $s.X.Missed }, @{ n = "cycle 2's identity"; v = $s.Z.Base }, @{ n = "cycle 2's record"; v = $s.Z.Entry })) {
        $g = Write-Cited $s.Root 'claude' $name.v $s.T
        Check (Test-Refused $g) ("MG1: a recorded turn cited by its {0}: refused ({1})" -f $name.n, (Format-Got $g))
    }

    # ------------------------------------------------------------------------------------------------ deliberate ledger rewrites
    $s = New-ClaudeThreeCycles; $fresh = 'turn-' + [guid]::NewGuid().ToString('N').Substring(0, 16)
    Add-FrontRunRow -Root $s.Root -Turn $s.X -TurnId $fresh
    $g = Write-Cited $s.Root 'claude' $fresh $s.T
    Check (Test-Refused $g) ("B1: a row with X's prompt event and a fresh turn_id placed first, the fresh id cited: refused ({0})" -f (Format-Got $g))
    $s = New-ClaudeThreeCycles; Add-FrontRunRow -Root $s.Root -Turn $s.X -TurnId $fresh
    $g = Write-Cited $s.Root 'claude' $s.X.Entry $s.T
    Check (Test-Refused $g) ("B1e: the same front-run row, X's record cited: refused ({0})" -f (Format-Got $g))
    $s = New-ClaudeThreeCycles; Remove-TurnRows -Root $s.Root -Turn $s.X
    $g = Write-Cited $s.Root 'claude' $s.X.Entry $s.T
    Check (Test-Refused $g) ("B2: X's ledger rows deleted, X's record cited: refused ({0})" -f (Format-Got $g))
    $s = New-ClaudeThreeCycles; Remove-TurnRows -Root $s.Root -Turn $s.X
    $g = Write-Cited $s.Root 'claude' $s.X.Missed $s.T
    Check (Test-Refused $g) ("B2m: X's ledger rows deleted, X's missed key cited: refused ({0})" -f (Format-Got $g))
    $s = New-ClaudeThreeCycles; Remove-SpentMarks -Root $s.Root -TurnId $s.X.Base -KeepMinted
    $g = Write-Cited $s.Root 'claude' $s.X.Base $s.T
    Check (Test-Refused $g) ("B3: X's verdict_history entry deleted (minted row kept): refused, as today ({0})" -f (Format-Got $g))
    $s = New-ClaudeThreeCycles; Remove-SpentMarks -Root $s.Root -TurnId $s.X.Base
    $g = Write-Cited $s.Root 'claude' $s.X.Base $s.T
    Check (Test-Refused $g) ("B3m: X's verdict_history entry AND minted mark removed: refused, host order decides ({0})" -f (Format-Got $g))

    # ------------------------------------------------------------------------------------------------ accidental: no edit
    $s = New-ClaudeThreeCycles
    Edit-Ledger $s.Root { param($lines) $i = 0; for (; $i -lt $lines.Count; $i++) { if ($lines[$i].Contains($s.X.PromptEvent)) { break } }; return @($lines | Select-Object -First $i) }
    $g = Write-Cited $s.Root 'claude' $s.X.Entry $s.T
    Check (Test-Refused $g) ("A1: the ledger truncated before X's row, X's record cited: refused ({0})" -f (Format-Got $g))
    $s = New-ClaudeThreeCycles -NoCycle3Packet
    Remove-Item -LiteralPath (Get-LedgerPath $s.Root) -Force
    $g = Write-Cited $s.Root 'claude' $s.X.Entry $s.T
    Check (Test-Refused $g) ("A2: the ledger deleted, cycle 3 waiting with no packet presented yet, X's record cited: refused ({0})" -f (Format-Got $g))
    $s = New-ClaudeThreeCycles
    Edit-Ledger $s.Root { param($lines)
        $kept = [System.Collections.Generic.List[string]]::new(); $xrow = $null
        foreach ($l in $lines) { if ($l.Contains($s.X.PromptEvent) -and $null -eq $xrow) { $xrow = $l } else { $kept.Add($l) } }
        $kept.Add($xrow.Substring(0, [int]($xrow.Length / 2))); return $kept }
    $g = Write-Cited $s.Root 'claude' $s.X.Entry $s.T
    Check (Test-Refused $g) ("A3: X's row moved last and torn: refused, as today ({0})" -f (Format-Got $g))

    # ------------------------------------------------------------------------------------------------ X2: answers in an old session
    $root = New-WaitingProject
    $old = Join-Path $root 'session-old.jsonl'; [IO.File]::WriteAllText($old, '', $utf8)
    Add-ClaudePacket -Transcript $old -Marker (Open-Crossing $root)
    $x = Add-ClaudeTyped -Root $root -Transcript $old -Text $phrase -Session 'old'
    $w1 = Write-Cited $root 'claude' $x.Base $old
    $current = Join-Path $root 'session-new.jsonl'; [IO.File]::WriteAllText($current, '', $utf8)
    $null = Add-ClaudeTyped -Root $root -Transcript $current -Text 'carry on with the next iteration' -Session 'new'
    Add-ClaudePacket -Transcript $current -Marker (Open-Crossing $root)
    Remove-Item -LiteralPath (Get-LedgerPath $root) -Force
    Remove-SpentMarks -Root $root -TurnId $x.Base -KeepMinted
    # Cited with its own (old) transcript, as a citation of an old turn is made; both transcripts sit in one folder, as a
    # host keeps one project's sessions.
    $g = Write-Cited $root 'claude' $x.Entry $old
    Check ($w1.Added -and (Test-Refused $g)) ("X2: X typed in an old session, the cycle-2 packet presented in the current one, the ledger and X's entry lost, X cited: refused (first record added={0}; {1})" -f $w1.Added, (Format-Got $g))

    # ------------------------------------------------------------------------------------------------ T1: typed before the packet
    $root = New-WaitingProject
    $t = Join-Path $root 'session-a.jsonl'; [IO.File]::WriteAllText($t, '', $utf8)
    $marker = Open-Crossing $root
    $early = Add-ClaudeTyped -Root $root -Transcript $t -Text $phrase
    Add-ClaudePacket -Transcript $t -Marker $marker
    $g = Write-Cited $root 'claude' $early.Base $t
    Check (Test-Refused $g) ("T1: a verdict typed before its crossing's packet was presented: refused ({0})" -f (Format-Got $g))

    # ------------------------------------------------------------------------------------------------ N1: the second line alone
    # A crossing state with no crossing id (written before crossings had one) and no packet after X: host order has no id
    # to compare and X is still the newest packet's answer, so only "spent under every name" can refuse a renamed X.
    $root = New-WaitingProject
    $t = Join-Path $root 'session-a.jsonl'; [IO.File]::WriteAllText($t, '', $utf8)
    Add-ClaudePacket -Transcript $t -Marker (Open-Crossing $root)
    $x = Add-ClaudeTyped -Root $root -Transcript $t -Text $phrase
    $w = Write-Cited $root 'claude' $x.Base $t
    Add-FrontRunRow -Root $root -Turn $x -TurnId ('turn-' + [guid]::NewGuid().ToString('N').Substring(0, 16))
    $legacyPending = [pscustomobject]@{ Crossing = [pscustomobject]@{ From = 'tasks'; To = 'before-implement'; StageEvidenceAbsent = $false }; Pause = $null; WorkshopQuestion = $null }
    Reset-ProcessMemo
    $act = (Invoke-Quiet { Resolve-SpecrewCitedTypedAct -ProjectRoot $root -HostKind 'claude' -TurnIdentity $x.Entry -TranscriptPath $t -Pending $legacyPending }).Value
    Check ($w.Added -and [string]$act.Kind -ceq 'none' -and [string]$act.Reason -ceq 'already-recorded') ("N1: a crossing with no id, no packet after X, X renamed by a front-run row: refused as spent (first record added={0}; act {1}, {2})" -f $w.Added, [string]$act.Kind, [string]$act.Reason)
    # ------------------------------------------------------------------------------------------------ M1: misattribution
    $s = New-ClaudeThreeCycles
    $y = Add-ClaudeTyped -Root $s.Root -Transcript $s.T -Text 'changes needed: rename the module'
    Add-FrontRunRow -Root $s.Root -Turn $s.X -TurnId $y.Base
    Reset-ProcessMemo
    $read = Invoke-Quiet { Read-SpecrewCitedTypedTurn -ProjectRoot $s.Root -HostKind 'claude' -TurnIdentity $y.Base -TranscriptPath $s.T }
    $readText = if ($null -ne $read.Value -and $read.Value.PSObject.Properties['Turn'] -and $null -ne $read.Value.Turn) { [string]$read.Value.Turn.text } else { '<none>' }
    Check ($readText -ceq $y.Text) ("M1: a row naming Y's identity with X's prompt event placed first: citing Y still reads Y's own text (read '{0}')" -f $readText)

    # ------------------------------------------------------------------------------------------------ Codex
    $c = New-CodexThreeCycles
    $g = Write-Cited $c.Root 'codex' $c.X.Turn $c.T
    Check (Test-Refused $g) ("C0: Codex, X cited again, nothing changed: refused ({0})" -f (Format-Got $g))
    $c = New-CodexThreeCycles; Remove-SpentMarks -Root $c.Root -TurnId $c.X.Id -KeepMinted
    $g = Write-Cited $c.Root 'codex' $c.X.Turn $c.T
    Check (Test-Refused $g) ("C3: Codex, X's verdict_history entry deleted: refused, as today ({0})" -f (Format-Got $g))
    $c = New-CodexThreeCycles; Remove-SpentMarks -Root $c.Root -TurnId $c.X.Id
    $g = Write-Cited $c.Root 'codex' $c.X.Turn $c.T
    Check (Test-Refused $g) ("C3m: Codex, X's verdict_history entry AND minted mark removed: refused, host order decides ({0})" -f (Format-Got $g))

    # ------------------------------------------------------------------------------------------------ P1, P2: no packet readable
    # R1: Claude, a genuinely new session. The packet was shown in the old session; the human comes back half an hour later
    # in a new one (its own file, as a new session gets) and types the approval. The old file was last written before the
    # verdict, so the scan does not read it: no packet, typed after the crossing was recorded, accepted.
    $root = New-WaitingProject
    $old = Join-Path $root 'session-old.jsonl'; [IO.File]::WriteAllText($old, '', $utf8)
    Add-ClaudePacket -Transcript $old -Marker (Open-Crossing $root)
    [IO.File]::SetLastWriteTimeUtc($old, $script:clock.UtcDateTime)
    $script:clock = $script:clock.AddMinutes(30)
    $new = Join-Path $root 'session-new.jsonl'; [IO.File]::WriteAllText($new, '', $utf8)
    $v = Add-ClaudeTyped -Root $root -Transcript $new -Text $phrase -Session 'new'
    $g = Write-Cited $root 'claude' $v.Base $new
    Check ($g.Written -and $g.Added -and -not $g.Waiting) ("R1: Claude, the approval typed in a new session after the packet was shown in an older one: recorded ({0})" -f (Format-Got $g))

    # R2: Codex, a new rollout (a restarted Codex): the packet is in the old rollout, which is not read.
    $root = New-WaitingProject
    $oldRollout = Join-Path $root 'rollout-old.jsonl'; [IO.File]::WriteAllText($oldRollout, '', $utf8)
    Add-CodexPacket -Transcript $oldRollout -Marker (Open-Crossing $root)
    $script:clock = $script:clock.AddMinutes(30)
    $newRollout = Join-Path $root 'rollout-new.jsonl'; [IO.File]::WriteAllText($newRollout, '', $utf8)
    $v = Add-CodexTyped -Root $root -Transcript $newRollout -Text $phrase
    $g = Write-Cited $root 'codex' $v.Turn $newRollout
    Check ($g.Written -and $g.Added -and -not $g.Waiting) ("R2: Codex, the approval typed in a new rollout after the packet was shown in an older one: recorded ({0})" -f (Format-Got $g))

    # R3: a cycle-1 turn cited from a fresh session with no packet. X approved cycle 1; cycle 2 is recorded and waits; X's
    # entry and the ledger are lost, and the only transcript left holds X alone (the session that showed cycle 1's packet
    # is gone). No packet is readable and X was typed before cycle 2 was recorded: refused, said plainly.
    $root = New-WaitingProject
    $sessionA = Join-Path $root 'session-a.jsonl'; [IO.File]::WriteAllText($sessionA, '', $utf8)
    Add-ClaudePacket -Transcript $sessionA -Marker (Open-Crossing $root)
    $x = Add-ClaudeTyped -Root $root -Transcript $sessionA -Text $phrase
    $w1 = Write-Cited $root 'claude' $x.Base $sessionA
    $null = Open-Crossing $root
    Remove-SpentMarks -Root $root -TurnId $x.Base
    Remove-Item -LiteralPath (Get-LedgerPath $root) -Force
    $fresh = Join-Path $root 'session-fresh.jsonl'
    [IO.File]::WriteAllText($fresh, ((@(Get-RecordLines $sessionA $x) -join "`n") + "`n"), $utf8)
    Remove-Item -LiteralPath $sessionA -Force
    $g = Write-Cited $root 'claude' $x.Entry $fresh
    Check ($w1.Added -and (Test-Refused $g) -and $g.Reason -ceq 'verdict-not-after-packet:typed-before-crossing') ("R3: a cycle-1 turn cited from a fresh session with no packet: refused as typed before the crossing (first record added={0}; {1})" -f $w1.Added, (Format-Got $g))
    $line = Get-LiveRefusalText $root 'claude' $x.Entry $fresh
    Check ($line.Contains('typed before this boundary was waiting') -and $line.Contains("'approved for before-implement'") -and $line.Contains('normal chat message') -and $line.Contains('Nothing you wrote is lost')) ("R3: the human reads one plain sentence with the way on (read: {0})" -f $line)

    # R4a: a marker with no crossing suffix (written before markers carried one), the verdict typed after the crossing was
    # recorded: it names no crossing, so it is not another crossing's, and the recorded time decides: recorded.
    $root = New-WaitingProject
    $t = Join-Path $root 'session-a.jsonl'; [IO.File]::WriteAllText($t, '', $utf8)
    $bare = (Open-Crossing $root) -replace '\s*@\s*crossing-[0-9a-f]+', ''
    Add-ClaudePacket -Transcript $t -Marker $bare
    $v = Add-ClaudeTyped -Root $root -Transcript $t -Text $phrase
    $g = Write-Cited $root 'claude' $v.Base $t
    Check ($bare -notmatch 'crossing-' -and $g.Written -and $g.Added -and -not $g.Waiting) ("R4a: a suffixless marker, the approval typed after the crossing was recorded: recorded ({0}; marker {1})" -f (Format-Got $g), $bare)
    # R4b: the same suffixless packet shown, the approval typed, and only then the crossing recorded: typed before it.
    $root = New-WaitingProject
    $t = Join-Path $root 'session-a.jsonl'; [IO.File]::WriteAllText($t, '', $utf8)
    Add-ClaudePacket -Transcript $t -Marker '<!-- SPECREW-VERDICT-BOUNDARY: tasks -> before-implement -->'
    $early = Add-ClaudeTyped -Root $root -Transcript $t -Text $phrase
    $null = Open-Crossing $root
    $g = Write-Cited $root 'claude' $early.Base $t
    Check ((Test-Refused $g) -and $g.Reason -ceq 'verdict-not-after-packet:typed-before-crossing') ("R4b: a suffixless marker, the approval typed before the crossing was recorded: refused ({0})" -f (Format-Got $g))

    # R5: no packet, and the cited record carries no host time: the order cannot be told. Refused, said plainly.
    # (A waiting crossing with no recorded_at cannot arise: the pending-state validator drops such a crossing, so nothing
    # is waiting - R5b - and the time rule's missing-recorded_at branch is defence only.)
    $root = New-WaitingProject
    $null = Open-Crossing $root
    $t = Join-Path $root 'session-new.jsonl'; [IO.File]::WriteAllText($t, '', $utf8)
    $v = Add-ClaudeTyped -Root $root -Transcript $t -Text $phrase -Session 'new'
    $untimed = @([IO.File]::ReadAllLines($t) | ForEach-Object { if ($_.Contains($v.Uuid) -and $_.Contains('"type":"user"')) { $o = $_ | ConvertFrom-Json -AsHashtable; $o.Remove('timestamp'); $o | ConvertTo-Json -Compress -Depth 8 } else { $_ } })
    [IO.File]::WriteAllText($t, (($untimed -join "`n") + "`n"), $utf8)
    $g = Write-Cited $root 'claude' $v.Base $t
    Check ((Test-Refused $g) -and $g.Reason -ceq 'verdict-not-after-packet:crossing-time-unknown') ("R5: no packet and no host time on the cited record: refused, the order unknown ({0})" -f (Format-Got $g))
    $line = Get-LiveRefusalText $root 'claude' $v.Base $t
    Check ($line.Contains('could not tell whether it was typed after this boundary started waiting') -and $line.Contains('show the decision again') -and $line.Contains('normal chat message') -and $line.Contains('Nothing you wrote is lost')) ("R5: the human reads one plain sentence with the way on (read: {0})" -f $line)
    # R5b: the crossing's recorded_at blanked: the validator drops the crossing, nothing waits, nothing is recorded.
    $root = New-WaitingProject
    $null = Open-Crossing $root
    $ctx = (Get-Content -LiteralPath (Get-ContextPath $root) -Raw) | ConvertFrom-Json -Depth 20 -AsHashtable
    $ctx['boundary_enforcement']['pending_crossing']['recorded_at'] = ''
    [IO.File]::WriteAllText((Get-ContextPath $root), ($ctx | ConvertTo-Json -Depth 20), $utf8)
    $t = Join-Path $root 'session-new.jsonl'; [IO.File]::WriteAllText($t, '', $utf8)
    $v = Add-ClaudeTyped -Root $root -Transcript $t -Text $phrase -Session 'new'
    $g = Write-Cited $root 'claude' $v.Base $t
    Check (-not $g.Written -and -not $g.Added) ("R5b: a crossing with its recorded time blanked: nothing is recorded ({0})" -f (Format-Got $g))

    # R6: THE LEGACY PENDING SHAPE (the reviewer session's ruling A, 15 Dec). A project whose state predates crossing-scoped
    # pending has no pending_crossing field at all, and its waiting crossing is the session_state's (New-WaitingProject writes
    # exactly that). With no packet readable, session_state.recorded_at is the crossing's time.
    $root = New-WaitingProject
    $t = Join-Path $root 'session-new.jsonl'; [IO.File]::WriteAllText($t, '', $utf8)
    $v = Add-ClaudeTyped -Root $root -Transcript $t -Text $phrase -Session 'new'
    $g = Write-Cited $root 'claude' $v.Base $t
    Check ($g.Written -and $g.Added) ("R6a: the legacy pending shape, no packet, typed after the session's arrival: recorded ({0})" -f (Format-Got $g))
    $root = New-WaitingProject
    $t = Join-Path $root 'session-new.jsonl'; [IO.File]::WriteAllText($t, '', $utf8)
    $v = Add-ClaudeTyped -Root $root -Transcript $t -Text $phrase -Session 'new'
    $ctx = (Get-Content -LiteralPath (Get-ContextPath $root) -Raw) | ConvertFrom-Json -Depth 20 -AsHashtable
    $ctx['session_state']['recorded_at'] = $script:clock.AddHours(1).ToString('yyyy-MM-ddTHH:mm:ssZ')
    [IO.File]::WriteAllText((Get-ContextPath $root), ($ctx | ConvertTo-Json -Depth 20), $utf8)
    $g = Write-Cited $root 'claude' $v.Base $t
    Check ((-not $g.Written -and -not $g.Added) -and $g.Reason -ceq 'verdict-not-after-packet:typed-before-crossing') ("R6b: the legacy pending shape, no packet, typed before the session's arrival: refused ({0})" -f (Format-Got $g))

    # R7: THE PRIMARY CAPTURE AT THE PROMPT EVENT (ruling B). The host fires its prompt hook before it writes the user record
    # (a downstream Claude transcript, 13 Dec: the hook's output 3.4 s before the record), so the transcript holds the packet
    # and not yet the reply. The router reserves the message the host handed over, then the verdict capture cites it, as the
    # prompt hook runs them: recorded.
    $root = New-WaitingProject
    $t = Join-Path $root 'session-a.jsonl'; [IO.File]::WriteAllText($t, '', $utf8)
    Add-ClaudePacket -Transcript $t -Marker (Open-Crossing $root)
    $promptId = 'prompt-' + [guid]::NewGuid().ToString('N').Substring(0, 12)
    $now = (Get-Stamp)
    Reset-ProcessMemo
    $capture = Invoke-Quiet {
        $null = Invoke-SpecrewTypedAuthorityCapture -ProjectRoot $root -Response $phrase -HostKind 'claude' -SourceEvent 'UserPromptSubmit' -NowUtc $now `
            -TurnPosition 'prompt-entry' -TurnArrival $now -MessageId $promptId -SessionId 's' -TurnOrigin 'typed-user'
        Invoke-SpecrewBoundaryVerdictCapture -ProjectRoot $root -TranscriptPath $t -HostKind 'claude' -LastUserMessage $phrase -LastAuthorizedBoundary 'tasks' `
            -Source 'UserPromptSubmit' -NowUtc $now -TurnOrigin 'typed-user' -MessageId $promptId -SessionId 's'
    }
    $pvAfter = Get-SpecrewPendingVerdictState -ProjectRoot $root
    $notWritten = -not (Select-String -LiteralPath $t -Pattern $promptId -SimpleMatch -Quiet)
    Check ($notWritten -and [bool]$capture.Value.authorized -and [string]::IsNullOrWhiteSpace([string]$pvAfter.PendingToBoundary)) ("R7: the prompt-event capture, the user record not yet in the transcript: recorded (authorized={0} reason={1}; record absent={2})" -f [bool]$capture.Value.authorized, [string]$capture.Value.reason, $notWritten)

    # R8: A TRANSCRIPT RECORD WITH NO TYPE FIELD (E108, found by ruling C's fixtures). The host-order check parses every record
    # that carries a packet marker; a direct `$o.type` read throws under strict mode on one without the field, and the capture
    # then failed outright (VERDICT_CAPTURE_FAILED) instead of recording or refusing. One such record, quoting the marker, beside
    # the packet: it is not an assistant record, so it presents nothing; the turn-end capture records the verdict, never throws.
    $root = New-WaitingProject
    $t = Join-Path $root 'session-a.jsonl'; [IO.File]::WriteAllText($t, '', $utf8)
    $marker = Open-Crossing $root
    Add-ClaudePacket -Transcript $t -Marker $marker
    $typeless = [ordered]@{ uuid = [guid]::NewGuid().ToString(); timestamp = (Get-Stamp); role = 'assistant'; message = @{ content = @(@{ type = 'text'; text = ("A record with no type field. " + $marker) }) } }
    [IO.File]::AppendAllText($t, (($typeless | ConvertTo-Json -Depth 8 -Compress) + "`n"), $utf8)
    $null = Add-ClaudeTyped -Root $root -Transcript $t -Text $phrase
    Reset-ProcessMemo
    $capture = Invoke-Quiet {
        Invoke-SpecrewBoundaryVerdictCapture -ProjectRoot $root -TranscriptPath $t -HostKind 'claude' -LastAuthorizedBoundary 'tasks' -Source 'Stop' -NowUtc (Get-Stamp)
    }
    $pvAfter = Get-SpecrewPendingVerdictState -ProjectRoot $root
    Check ([string]$capture.Value.reason -cne 'capture-failed' -and [bool]$capture.Value.authorized -and [string]::IsNullOrWhiteSpace([string]$pvAfter.PendingToBoundary)) ("R8: a record with no type field beside the packet: the capture records, never fails (authorized={0} reason={1})" -f [bool]$capture.Value.authorized, [string]$capture.Value.reason)

    # ------------------------------------------------------------------------------------------------ accepted: fresh verdicts
    $s = New-ClaudeThreeCycles
    $fresh3 = Add-ClaudeTyped -Root $s.Root -Transcript $s.T -Text ($phrase + ' - third cycle')
    $g = Write-Cited $s.Root 'claude' $fresh3.Base $s.T
    Check ($g.Written -and $g.Added -and -not $g.Waiting) ("P-claude: a fresh typed verdict after the waiting crossing's packet is recorded and clears it ({0})" -f (Format-Got $g))
    $c = New-CodexThreeCycles
    $fc = Add-CodexTyped -Root $c.Root -Transcript $c.T -Text ($phrase + ' - third cycle')
    $g = Write-Cited $c.Root 'codex' $fc.Turn $c.T
    Check ($g.Written -and $g.Added -and -not $g.Waiting) ("P-codex: a fresh typed Codex verdict after the waiting crossing's packet is recorded and clears it ({0})" -f (Format-Got $g))

    # ------------------------------------------------------------------------------------------------ FW1: the writer tells the truth
    # Cycle 2 waits and its packet is presented; the human types the same words as cycle 1, whose entry names no crossing
    # (recorded before entries carried one). The authorization writer's newest-entry text rule returns without adding one.
    function New-SameWordsProject([switch]$LegacyEntry) {
        $root = New-WaitingProject
        $t = Join-Path $root 'session-a.jsonl'; [IO.File]::WriteAllText($t, '', $utf8)
        Add-ClaudePacket -Transcript $t -Marker (Open-Crossing $root)
        $x = Add-ClaudeTyped -Root $root -Transcript $t -Text $phrase
        $null = Write-Cited $root 'claude' $x.Base $t
        if ($LegacyEntry) {
            $ctx = (Get-Content -LiteralPath (Get-ContextPath $root) -Raw) | ConvertFrom-Json -Depth 20 -AsHashtable
            foreach ($e in @($ctx['boundary_enforcement']['verdict_history'])) { if ($e -is [System.Collections.IDictionary] -and $e.Contains('crossing_id')) { $e.Remove('crossing_id') } }
            [IO.File]::WriteAllText((Get-ContextPath $root), ($ctx | ConvertTo-Json -Depth 20), $utf8)
        }
        Add-ClaudePacket -Transcript $t -Marker (Open-Crossing $root)
        $again = Add-ClaudeTyped -Root $root -Transcript $t -Text $phrase
        return (Write-Cited $root 'claude' $again.Base $t)
    }
    $g = New-SameWordsProject -LegacyEntry
    Check ($g.Written -eq $g.Added) ("FW1: the writer reports a write only when an entry was added ({0})" -f (Format-Got $g))

    # ------------------------------------------------------------------------------------------------ D1, D2: the duplicate rule keys on the crossing
    # D2: a new crossing answered with the same words as the last verdict is a new verdict, recorded, and clears its crossing.
    $g = New-SameWordsProject
    Check ($g.Added -and -not $g.Waiting) ("D2: a new crossing answered with the same words as the last verdict gets its own entry ({0})" -f (Format-Got $g))
    # D1: one crossing, the approval typed twice (a retype): one entry, and the second reports no write.
    $root = New-WaitingProject
    $t = Join-Path $root 'session-a.jsonl'; [IO.File]::WriteAllText($t, '', $utf8)
    Add-ClaudePacket -Transcript $t -Marker (Open-Crossing $root)
    $first = Add-ClaudeTyped -Root $root -Transcript $t -Text $phrase
    $retype = Add-ClaudeTyped -Root $root -Transcript $t -Text $phrase
    $g1 = Write-Cited $root 'claude' $first.Base $t
    $g2 = Write-Cited $root 'claude' $retype.Base $t
    Check ($g1.Added -and -not $g2.Added -and -not $g2.Written -and @(Get-History $root).Count -eq 1) ("D1: one crossing approved twice gets one entry; the second reports no write (first: {0}; second: {1})" -f (Format-Got $g1), (Format-Got $g2))

    # ------------------------------------------------------------------------------------------------ HF: the line filter (E169 P1, E185)
    # Feature 207 E169 P1 (the reviewer session's rulings, 21:25 and 21:40 on 20 Dec): the guard's two scans test each line
    # with one cheap check before parsing it, and that check must hold for every line the full parser accepts, in raw JSONL
    # form. A skipped newest marker is not fail-closed: an older marker becomes "newest", and a refusal turns into an
    # acceptance. The oracle is the same guard with its line check forced to "every line" and no shared result. Beta43's
    # filter (E185) was a case-sensitive Contains against an IgnoreCase marker regex and skipped escaped tokens; HF3, HF4,
    # HF7 and HF8 assert the right decision outright, so they fail against it.
    function New-OrderDir { $d = Join-Path ([IO.Path]::GetTempPath()) ('e169p1-' + [guid]::NewGuid().ToString('N').Substring(0, 10)); $script:roots.Add($d); New-Item -ItemType Directory -Path $d -Force | Out-Null; return $d }
    function Add-RawLine([string]$Path, [string]$Json) { [IO.File]::AppendAllText($Path, ($Json + "`n"), $utf8) }
    function ConvertTo-RawJson($Record) { return ($Record | ConvertTo-Json -Depth 10 -Compress) }
    function Get-OrderMarker([string]$Crossing) { return ('<!-- SPECREW-VERDICT-BOUNDARY: tasks -> before-implement @ ' + $Crossing + ' -->') }
    function New-ClaudeAssistantJson([string]$Text, [object[]]$Blocks) {
        $content = if ($null -ne $Blocks) { $Blocks } else { @([ordered]@{ type = 'text'; text = $Text }) }
        return (ConvertTo-RawJson ([ordered]@{ type = 'assistant'; uuid = (New-Id); parentUuid = ''; sessionId = 's'; timestamp = (Get-Stamp); message = [ordered]@{ role = 'assistant'; content = $content } }))
    }
    function New-ClaudeUserJson([string]$Uuid, $Content) {
        return (ConvertTo-RawJson ([ordered]@{ type = 'user'; uuid = $Uuid; parentUuid = ''; sessionId = 's'; timestamp = (Get-Stamp); message = [ordered]@{ role = 'user'; content = $Content } }))
    }
    # A character as a JSON unicode escape (backslash, u, four hex digits), built from its code so no tool rewrites it.
    function Get-JsonEscape([char]$C) { return ([string][char]92) + 'u' + ([int]$C).ToString('x4') }
    function Invoke-OrderBoth([string]$HostKind, [string]$Transcript, $Turn, [string]$Crossing, [string]$ProjectRoot) {
        # The subject (the shipped guard) and the oracle (the same guard reading every line), each with no shared result.
        $call = { Test-SpecrewCitedVerdictAfterPacket -HostKind $HostKind -TranscriptPath $Transcript -Turn $Turn -ToBoundary 'before-implement' -CrossingId $Crossing -ProjectRoot $ProjectRoot }
        Reset-ProcessMemo
        $subject = & $call
        Reset-ProcessMemo
        # The guard's own switch for its oracle: every line read and parsed, no shared result.
        $script:SpecrewHostOrderReadEveryLine = $true
        try { $oracle = & $call } finally { $script:SpecrewHostOrderReadEveryLine = $false }
        Reset-ProcessMemo
        return [pscustomobject]@{ Subject = $subject; Oracle = $oracle; Same = ([bool]$subject.Ok -eq [bool]$oracle.Ok -and [bool]$subject.Applies -eq [bool]$oracle.Applies -and [string]$subject.Reason -ceq [string]$oracle.Reason) }
    }
    function Format-Order($b) { return ('subject {0}/{1}, oracle {2}/{3}' -f [bool]$b.Subject.Ok, [string]$b.Subject.Reason, [bool]$b.Oracle.Ok, [string]$b.Oracle.Reason) }
    # The scene: the waiting crossing's packet (raw), the cited approval after it, then a newer packet for ANOTHER crossing
    # written in the variant form. Read, that newer packet refuses the approval; skipped, the approval is accepted.
    $waiting = 'crossing-aaaaaaaa'; $other = 'crossing-bbbbbbbb'
    function New-MarkerScene([scriptblock]$NewerLine) {
        $d = New-OrderDir; $t = Join-Path $d 'session.jsonl'; [IO.File]::WriteAllText($t, '', $utf8)
        Add-RawLine $t (New-ClaudeAssistantJson -Text ("## What I Need From You`n`n  $phrase`n`n" + (Get-OrderMarker $waiting)))
        $u = New-Id
        Add-RawLine $t (New-ClaudeUserJson -Uuid $u -Content $phrase)
        Add-RawLine $t (& $NewerLine)
        return [pscustomobject]@{ Dir = $d; T = $t; Turn = [pscustomobject]@{ host = 'claude'; record_uuid = $u; message_id = ''; text = $phrase } }
    }
    $variants = @(
        @{ Id = 'HF1'; Name = 'the newer marker raw (control)'; Expect = 'packet-of-another-crossing'; Line = { New-ClaudeAssistantJson -Text ("Next: `"plan`".`n" + (Get-OrderMarker $other)) } }
        @{ Id = 'HF2'; Name = 'the newer marker with its angle brackets written as JSON unicode escapes, and escaped quotes beside it'; Expect = 'packet-of-another-crossing'; Line = { (New-ClaudeAssistantJson -Text ("Say `"approved`".`n" + (Get-OrderMarker $other))).Replace('<!--', ((Get-JsonEscape '<') + '!--')).Replace('-->', ('--' + (Get-JsonEscape '>'))) } }
        @{ Id = 'HF3'; Name = 'the newer marker token with one letter written as a JSON unicode escape'; Expect = 'packet-of-another-crossing'; Line = { (New-ClaudeAssistantJson -Text (Get-OrderMarker $other)).Replace('SPECREW-VERDICT-BOUNDARY', ((Get-JsonEscape 'S') + 'PECREW-VERDICT-BOUNDARY')) } }
        @{ Id = 'HF4'; Name = 'the newer marker token in lower case'; Expect = 'packet-of-another-crossing'; Line = { New-ClaudeAssistantJson -Text ((Get-OrderMarker $other).Replace('SPECREW-VERDICT-BOUNDARY', 'specrew-verdict-boundary')) } }
        # HF10 (the reviewer session, 22:05 on 20 Dec): HF3 and HF4 together - the token in lower case with one letter written
        # as the escape of its LOWER-case code point. The marker regex reads it once decoded; an escape built from the
        # token's own (upper) case only does not match it.
        @{ Id = 'HF10'; Name = 'the newer marker token in lower case with one letter written as the escape of its lower-case code point'; Expect = 'packet-of-another-crossing'; Line = { (New-ClaudeAssistantJson -Text ((Get-OrderMarker $other).Replace('SPECREW-VERDICT-BOUNDARY', 'specrew-verdict-boundary'))).Replace('specrew-verdict-boundary', ((Get-JsonEscape 's') + 'pecrew-verdict-boundary')) } }
        @{ Id = 'HF5'; Name = 'the newer marker in a second content block of the same line'; Expect = ''; Line = { New-ClaudeAssistantJson -Blocks @([ordered]@{ type = 'text'; text = 'First block.' }, [ordered]@{ type = 'text'; text = (Get-OrderMarker $other) }) } }
        @{ Id = 'HF6'; Name = 'the newer marker only in a tool result (a user record)'; Expect = ''; Line = { New-ClaudeUserJson -Uuid (New-Id) -Content @([ordered]@{ type = 'tool_result'; tool_use_id = 'toolu_1'; content = ('output: ' + (Get-OrderMarker $other)) }) } }
    )
    foreach ($variant in $variants) {
        $scene = New-MarkerScene -NewerLine $variant.Line
        $both = Invoke-OrderBoth -HostKind 'claude' -Transcript $scene.T -Turn $scene.Turn -Crossing $waiting -ProjectRoot $scene.Dir
        Check $both.Same ("{0}: {1}: the filtered scan decides as the full scan ({2})" -f $variant.Id, $variant.Name, (Format-Order $both))
        if (-not [string]::IsNullOrWhiteSpace($variant.Expect)) {
            Check (-not [bool]$both.Subject.Ok -and [string]$both.Subject.Reason -ceq $variant.Expect) ("{0}: {1}: the approval is refused as answering another crossing's packet ({2})" -f $variant.Id, $variant.Name, (Format-Order $both))
        }
    }

    # HF7: the cited record's uuid written with a \u-escaped first character. The full parser reads it as the cited record.
    $d = New-OrderDir; $t = Join-Path $d 'session.jsonl'; [IO.File]::WriteAllText($t, '', $utf8)
    Add-RawLine $t (New-ClaudeAssistantJson -Text ("  $phrase`n`n" + (Get-OrderMarker $waiting)))
    $u = New-Id
    Add-RawLine $t ((New-ClaudeUserJson -Uuid $u -Content $phrase).Replace(('"uuid":"' + $u + '"'), ('"uuid":"' + (Get-JsonEscape $u[0]) + $u.Substring(1) + '"')))
    $both = Invoke-OrderBoth -HostKind 'claude' -Transcript $t -Turn ([pscustomobject]@{ host = 'claude'; record_uuid = $u; message_id = ''; text = $phrase }) -Crossing $waiting -ProjectRoot $d
    Check $both.Same ("HF7: Claude, the cited uuid with an escaped character: the filtered scan decides as the full scan ({0})" -f (Format-Order $both))
    Check ([bool]$both.Subject.Ok -and [string]$both.Subject.Reason -ceq 'after-packet') ("HF7: Claude, the cited uuid with an escaped character: found and accepted after its packet ({0})" -f (Format-Order $both))

    # HF8: Codex, the cited turn id written with a \u-escaped first character in its turn_context record.
    $d = New-OrderDir; $t = Join-Path $d 'rollout.jsonl'; [IO.File]::WriteAllText($t, '', $utf8)
    Add-RawLine $t (ConvertTo-RawJson ([ordered]@{ timestamp = (Get-Stamp); type = 'response_item'; payload = [ordered]@{ type = 'message'; role = 'assistant'; content = @([ordered]@{ type = 'output_text'; text = ("  $phrase`n`n" + (Get-OrderMarker $waiting)) }) } }))
    $turnId = 'turn-' + [guid]::NewGuid().ToString('N').Substring(0, 12)
    Add-RawLine $t ((ConvertTo-RawJson ([ordered]@{ timestamp = (Get-Stamp); type = 'turn_context'; payload = [ordered]@{ turn_id = $turnId } })).Replace(('"turn_id":"' + $turnId + '"'), ('"turn_id":"' + (Get-JsonEscape $turnId[0]) + $turnId.Substring(1) + '"')))
    Add-RawLine $t (ConvertTo-RawJson ([ordered]@{ timestamp = (Get-Stamp); type = 'response_item'; payload = [ordered]@{ type = 'message'; role = 'user'; content = @([ordered]@{ type = 'input_text'; text = $phrase }) } }))
    $both = Invoke-OrderBoth -HostKind 'codex' -Transcript $t -Turn ([pscustomobject]@{ host = 'codex'; record_uuid = ''; message_id = $turnId; text = $phrase }) -Crossing $waiting -ProjectRoot $d
    Check $both.Same ("HF8: Codex, the cited turn id with an escaped character: the filtered scan decides as the full scan ({0})" -f (Format-Order $both))
    Check ([bool]$both.Subject.Ok -and [string]$both.Subject.Reason -ceq 'after-packet') ("HF8: Codex, the cited turn id with an escaped character: found and accepted after its packet ({0})" -f (Format-Order $both))

    # HF9: THE SHARED RESULT (ruling (b)): in process memory only, keyed by everything the decision reads. The same call twice
    # scans once; a changed transcript, another crossing, a changed start-context or a prompt-time call scans again.
    $scene = New-MarkerScene -NewerLine { New-ClaudeAssistantJson -Text 'No marker here.' }
    $countOf = { $v = Get-Variable -Name 'SpecrewHostOrderScanCount' -Scope Script -ErrorAction SilentlyContinue; if ($null -eq $v -or $null -eq $v.Value) { 0 } else { [int]$v.Value } }
    $callScene = { param([string]$Crossing, [switch]$PromptTime) Test-SpecrewCitedVerdictAfterPacket -HostKind 'claude' -TranscriptPath $scene.T -Turn $scene.Turn -ToBoundary 'before-implement' -CrossingId $Crossing -ProjectRoot $scene.Dir -PromptTime:$PromptTime }
    Reset-ProcessMemo
    $c0 = & $countOf
    $r1 = & $callScene $waiting; $r2 = & $callScene $waiting
    $c1 = & $countOf
    Check (($c1 - $c0) -eq 1 -and [string]$r1.Reason -ceq [string]$r2.Reason) ("HF9a: the same call twice scans the transcript once (scans {0}; reasons {1} and {2})" -f ($c1 - $c0), [string]$r1.Reason, [string]$r2.Reason)
    Add-RawLine $scene.T (New-ClaudeAssistantJson -Text 'Another line.')
    $null = & $callScene $waiting
    $c2 = & $countOf
    Check (($c2 - $c1) -eq 1) ("HF9b: a line appended to the transcript scans again (scans {0})" -f ($c2 - $c1))
    $null = & $callScene 'crossing-cccccccc'
    $c3 = & $countOf
    Check (($c3 - $c2) -eq 1) ("HF9c: another crossing scans again (scans {0})" -f ($c3 - $c2))
    New-Item -ItemType Directory -Path (Join-Path $scene.Dir '.specrew') -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $scene.Dir '.specrew/start-context.json'), '{}', $utf8)
    $null = & $callScene $waiting
    $c4 = & $countOf
    Check (($c4 - $c3) -eq 1) ("HF9d: a changed start-context (the time rule reads it) scans again (scans {0})" -f ($c4 - $c3))
    $null = & $callScene $waiting -PromptTime; $null = & $callScene $waiting -PromptTime
    $c5 = & $countOf
    Check (($c5 - $c4) -eq 2) ("HF9e: a prompt-time call is never shared, it reads the clock (scans {0})" -f ($c5 - $c4))

    # ------------------------------------------------------------------------------------------------ AN: the answered packet (E169 P3)
    # Feature 207 E169 P3 (the reviewer session's ruling, 21:25 on 20 Dec): A LATER READER ASKS WHICH PACKET A STORED VERDICT'S
    # TYPED TURN ANSWERED - the newest packet marker for its boundary before the cited record - and that marker must name the
    # entry's crossing. Packets written after the turn (the crossings that came next) do not matter here. The transcript path
    # comes from a stored record, so its LOCATION IS CHECKED: Claude <CLAUDE_CONFIG_DIR or ~/.claude>/projects/<folder>/<session
    # id>.jsonl, Codex <CODEX_HOME or ~/.codex>/sessions/**/rollout-*-<session id>.jsonl, never inside the project, judged after
    # .. and links are resolved. The host folders are private to this suite.
    $hostHome = New-OrderDir
    $savedEnv = @{ CLAUDE_CONFIG_DIR = $env:CLAUDE_CONFIG_DIR; CODEX_HOME = $env:CODEX_HOME }
    $env:CLAUDE_CONFIG_DIR = Join-Path $hostHome 'claude'
    $env:CODEX_HOME = Join-Path $hostHome 'codex'
    try {
        $crossA = 'crossing-a1a1a1a1'; $crossB = 'crossing-b2b2b2b2'
        $project = New-OrderDir
        $claudeFolder = Join-Path $env:CLAUDE_CONFIG_DIR 'projects/C--work-demo'
        New-Item -ItemType Directory -Path $claudeFolder -Force | Out-Null
        function New-ClaudeSession([string]$Folder, [string]$Crossing, [string]$After, [string]$Name) {
            # A session file: the packet for $Crossing, the typed approval, then (optionally) a newer packet for $After.
            $sid = [guid]::NewGuid().ToString()
            $file = Join-Path $Folder ($(if ($Name) { $Name } else { $sid }) + '.jsonl')
            [IO.File]::WriteAllText($file, '', $utf8)
            if ($Crossing) { Add-RawLine $file (New-ClaudeAssistantJson -Text ("  $phrase`n`n" + (Get-OrderMarker $Crossing))) }
            $u = New-Id
            Add-RawLine $file (New-ClaudeUserJson -Uuid $u -Content $phrase)
            if ($After) { Add-RawLine $file (New-ClaudeAssistantJson -Text ("Next.`n" + (Get-OrderMarker $After))) }
            return [pscustomobject]@{ File = $file; Sid = $sid; Turn = [pscustomobject]@{ host = 'claude'; record_uuid = $u; message_id = ''; text = $phrase } }
        }
        function Invoke-Answered([string]$HostKind, [string]$File, $Turn, [string]$Crossing, [string]$Sid) {
            Reset-ProcessMemo
            $call = @{ Mode = 'answered' }
            try { return (Test-SpecrewCitedVerdictAfterPacket @call -HostKind $HostKind -TranscriptPath $File -Turn $Turn -ToBoundary 'before-implement' -CrossingId $Crossing -SessionId $Sid -ProjectRoot $project) }
            catch { Write-Host ('  (the answered-packet call threw: {0})' -f $_.Exception.Message); return $null }
        }
        function Format-Answer($r) { if ($null -eq $r) { return 'no result' }; return ('{0}/{1}/{2}' -f [bool]$r.Ok, [bool]$r.Applies, [string]$r.Reason) }

        # AN1 to AN3: the order itself.
        $s = New-ClaudeSession -Folder $claudeFolder -Crossing $crossA -After $crossB
        $r = Invoke-Answered 'claude' $s.File $s.Turn $crossA $s.Sid
        Check ([bool]$r.Ok -and [string]$r.Reason -ceq 'answered-packet') ("AN1: Claude, the turn answered crossing A's packet; a newer packet for crossing B after it does not matter: accepted ({0})" -f (Format-Answer $r))
        $r = Invoke-Answered 'claude' $s.File $s.Turn $crossB $s.Sid
        Check (-not [bool]$r.Ok -and [string]$r.Reason -ceq 'answered-another-crossing') ("AN2: the entry names crossing B, but the turn answered A's packet: refused ({0})" -f (Format-Answer $r))
        # In a folder of its own: beside AN1's session, that session's packet for B would be the newest before this turn.
        $aloneFolder = Join-Path $env:CLAUDE_CONFIG_DIR 'projects/C--work-alone'
        New-Item -ItemType Directory -Path $aloneFolder -Force | Out-Null
        $s2 = New-ClaudeSession -Folder $aloneFolder -Crossing '' -After $crossA
        $r = Invoke-Answered 'claude' $s2.File $s2.Turn $crossA $s2.Sid
        Check (-not [bool]$r.Ok -and [string]$r.Reason -ceq 'no-answered-packet') ("AN3: no packet before the turn (only one after it): refused ({0})" -f (Format-Answer $r))

        # AN4: a new session - the packet in the session before, the approval typed in a fresh one beside it.
        $older = New-ClaudeSession -Folder $claudeFolder -Crossing $crossA
        $fresh = New-ClaudeSession -Folder $claudeFolder -Crossing ''
        $r = Invoke-Answered 'claude' $fresh.File $fresh.Turn $crossA $fresh.Sid
        Check ([bool]$r.Ok -and [string]$r.Reason -ceq 'answered-packet') ("AN4: Claude, the packet in the previous session file, the approval in a new one beside it: accepted ({0})" -f (Format-Answer $r))

        # AN5 to AN9: the location rule.
        $fake = New-ClaudeSession -Folder $project -Crossing $crossA
        $r = Invoke-Answered 'claude' $fake.File $fake.Turn $crossA $fake.Sid
        Check (-not [bool]$r.Ok -and [string]$r.Reason -clike 'transcript-location:*') ("AN5: a transcript made inside the project, with a matching packet and turn: refused ({0})" -f (Format-Answer $r))
        $elsewhere = New-OrderDir
        $loose = New-ClaudeSession -Folder $elsewhere -Crossing $crossA
        $r = Invoke-Answered 'claude' $loose.File $loose.Turn $crossA $loose.Sid
        Check (-not [bool]$r.Ok -and [string]$r.Reason -clike 'transcript-location:*') ("AN6: a transcript outside Claude's projects folder: refused ({0})" -f (Format-Answer $r))
        # <host home>/claude/projects/<folder>, four levels up is the temp folder that holds $elsewhere.
        $dotted = [IO.Path]::Combine($claudeFolder, '..', '..', '..', '..', [IO.Path]::GetFileName($elsewhere), [IO.Path]::GetFileName($loose.File))
        $r = Invoke-Answered 'claude' $dotted $loose.Turn $crossA $loose.Sid
        Check ((Test-Path -LiteralPath $dotted -PathType Leaf) -and -not [bool]$r.Ok -and [string]$r.Reason -clike 'transcript-location:*') ("AN7: a path that starts in Claude's projects folder and climbs out with .. to a real file: refused ({0})" -f (Format-Answer $r))
        $named = New-ClaudeSession -Folder $claudeFolder -Crossing $crossA
        $r = Invoke-Answered 'claude' $named.File $named.Turn $crossA ([guid]::NewGuid().ToString())
        Check (-not [bool]$r.Ok -and [string]$r.Reason -clike 'transcript-location:*') ("AN8: a file in the right folder whose name is not the recorded session's: refused ({0})" -f (Format-Answer $r))
        $env:CLAUDE_CONFIG_DIR = Join-Path $project 'claude-home'
        New-Item -ItemType Directory -Path (Join-Path $env:CLAUDE_CONFIG_DIR 'projects/p') -Force | Out-Null
        $plantedInHome = New-ClaudeSession -Folder (Join-Path $env:CLAUDE_CONFIG_DIR 'projects/p') -Crossing $crossA
        $r = Invoke-Answered 'claude' $plantedInHome.File $plantedInHome.Turn $crossA $plantedInHome.Sid
        Check (-not [bool]$r.Ok -and [string]$r.Reason -clike 'transcript-location:*') ("AN9: CLAUDE_CONFIG_DIR pointed inside the project: its transcript is still refused ({0})" -f (Format-Answer $r))
        $env:CLAUDE_CONFIG_DIR = Join-Path $hostHome 'claude'

        # AN10: a link - a folder in Claude's projects folder that is really a folder inside the project.
        $linkTarget = Join-Path $project 'linked'
        New-Item -ItemType Directory -Path $linkTarget -Force | Out-Null
        $linked = New-ClaudeSession -Folder $linkTarget -Crossing $crossA
        $link = Join-Path $env:CLAUDE_CONFIG_DIR 'projects/C--linked'
        $made = $false
        try { New-Item -ItemType $(if ($IsWindows) { 'Junction' } else { 'SymbolicLink' }) -Path $link -Target $linkTarget -ErrorAction Stop | Out-Null; $made = $true } catch { $made = $false }
        Check $made ("AN10: the test could make a folder link in the private Claude home")
        if ($made) {
            $r = Invoke-Answered 'claude' (Join-Path $link ([IO.Path]::GetFileName($linked.File))) $linked.Turn $crossA $linked.Sid
            Check (-not [bool]$r.Ok -and [string]$r.Reason -clike 'transcript-location:*') ("AN10: a Claude projects folder that links into the project: refused ({0})" -f (Format-Answer $r))
            [IO.Directory]::Delete($link)
        }

        # AN11 and AN12: Codex - a rollout in its own sessions folder, then the same file copied into the project.
        $codexSid = [guid]::NewGuid().ToString()
        $codexDir = Join-Path $env:CODEX_HOME 'sessions/2026/12/12'
        New-Item -ItemType Directory -Path $codexDir -Force | Out-Null
        $rollout = Join-Path $codexDir ('rollout-2026-12-12T09-00-00-' + $codexSid + '.jsonl')
        [IO.File]::WriteAllText($rollout, '', $utf8)
        Add-RawLine $rollout (ConvertTo-RawJson ([ordered]@{ timestamp = (Get-Stamp); type = 'response_item'; payload = [ordered]@{ type = 'message'; role = 'assistant'; content = @([ordered]@{ type = 'output_text'; text = ("  $phrase`n`n" + (Get-OrderMarker $crossA)) }) } }))
        $codexTurnId = 'turn-' + [guid]::NewGuid().ToString('N').Substring(0, 12)
        Add-RawLine $rollout (ConvertTo-RawJson ([ordered]@{ timestamp = (Get-Stamp); type = 'turn_context'; payload = [ordered]@{ turn_id = $codexTurnId } }))
        Add-RawLine $rollout (ConvertTo-RawJson ([ordered]@{ timestamp = (Get-Stamp); type = 'response_item'; payload = [ordered]@{ type = 'message'; role = 'user'; content = @([ordered]@{ type = 'input_text'; text = $phrase }) } }))
        Add-RawLine $rollout (ConvertTo-RawJson ([ordered]@{ timestamp = (Get-Stamp); type = 'response_item'; payload = [ordered]@{ type = 'message'; role = 'assistant'; content = @([ordered]@{ type = 'output_text'; text = (Get-OrderMarker $crossB) }) } }))
        $codexTurn = [pscustomobject]@{ host = 'codex'; record_uuid = ''; message_id = $codexTurnId; text = $phrase }
        $r = Invoke-Answered 'codex' $rollout $codexTurn $crossA $codexSid
        Check ([bool]$r.Ok -and [string]$r.Reason -ceq 'answered-packet') ("AN11: Codex, a rollout in its sessions folder; the turn answered crossing A's packet: accepted ({0})" -f (Format-Answer $r))
        $copied = Join-Path $project ([IO.Path]::GetFileName($rollout))
        Copy-Item -LiteralPath $rollout -Destination $copied
        $r = Invoke-Answered 'codex' $copied $codexTurn $crossA $codexSid
        Check (-not [bool]$r.Ok -and [string]$r.Reason -clike 'transcript-location:*') ("AN12: Codex, the same rollout copied into the project: refused ({0})" -f (Format-Answer $r))

        # AN13: a host with no transcript the guard reads is not judged here (its rule is the maintainer's decision, E129).
        $r = Invoke-Answered 'cursor' $s.File $s.Turn $crossA $s.Sid
        Check ($null -ne $r -and -not [bool]$r.Applies) ("AN13: Cursor is not judged by the answered-packet rule ({0})" -f (Format-Answer $r))
    }
    finally {
        $env:CLAUDE_CONFIG_DIR = $savedEnv.CLAUDE_CONFIG_DIR
        $env:CODEX_HOME = $savedEnv.CODEX_HOME
    }
}
finally {
    foreach ($r in $script:roots) { if ($r.StartsWith([IO.Path]::GetTempPath(), [StringComparison]::OrdinalIgnoreCase) -and (Test-Path -LiteralPath $r)) { Remove-Item -LiteralPath $r -Recurse -Force -ErrorAction SilentlyContinue } }
}
Write-Host ("review-replay-host-order: {0} failed" -f $script:failures)
if ($script:failures -gt 0) { exit 1 }
exit 0
