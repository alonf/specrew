# Feature 207 E79 part A8 (the reviewer session's rulings, 12 Dec): A CITED TURN ALREADY VERIFIED IS NOT RE-READ ON EVERY
# STOP, AND NOTHING ABOUT IT IS TAKEN ON TRUST.
#
# Every handover and conformance process re-verifies each typed answer that binds the workshop state against the transcript
# it was typed in (Resolve-SpecrewAuthorizationSender -> Read-SpecrewCitedTypedTurn): a 2 MiB tail, then the whole file,
# parsed record by record. On the slowest supported machine that alone pushed a confirmed Stop past the hook budget.
#
# After the full path accepts a turn whose decision its own record and its own hook output fix (act identity source
# 'missed' or 'bound', matched exactly), a proof row is kept in .specrew/authority/turn-proofs.jsonl. A later check re-derives
# every claim from the real bytes instead of parsing the transcript: the chosen line read back at its offset, every
# occurrence of its uuid, its prompt ID, its hook-chain uuids and the prompt events of the ledger rows that could name it,
# the whole ledger re-read, the chosen record's act identity rebuilt alone. Any difference sends the check to the full path.
# The proof row itself carries no authority: a forged one can only point, and a pointer that does not hold falls back.
#
# Each case below compares the outcome with a proof against today's full path (the proof file held aside) after the change
# it makes, so every citation shape keeps today's answer. The cost: a rechecked Stop over an unchanged transcript reads no
# transcript window. Case 21 (added with the fix): JSON may write any character as a \u escape, and an id written that way
# is invisible to a byte scan, so a file escaping a character of those ids is never proved. Case 22 (added with the fix, the
# reviewer session's ruling 18:12 12 Dec): nor one escaping a character of the literal patterns and fields the scans and
# the decision read (a key name with an escaped letter); the escape guard, not the competitor check, is what refuses it.
[CmdletBinding()]
param([string]$ModuleRoot = (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent))
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:failures = 0
function Check([bool]$Condition, [string]$Label) {
    if ($Condition) { Write-Host "PASS: $Label" }
    else { $script:failures++; Write-Host "FAIL: $Label" }
}
$bootstrap = Join-Path $ModuleRoot 'scripts/internal/bootstrap'
. (Join-Path $bootstrap 'ConversationCaptureAccessor.ps1')
. (Join-Path $bootstrap 'HumanAuthorityStore.ps1')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Every transcript window the lookup reads is counted.
$script:windowReads = 0
$script:readWindow = ${function:Get-SpecrewCitedTurnParsedWindow}
function Get-SpecrewCitedTurnParsedWindow {
    param([Parameter(Mandatory)][string]$TranscriptPath, [int]$MaxLines, [int]$MaxBytes)
    $script:windowReads++
    & $script:readWindow -TranscriptPath $TranscriptPath -MaxLines $MaxLines -MaxBytes $MaxBytes
}

function Reset-ProcessMemo {
    # A new provider process: nothing this process remembered survives.
    foreach ($name in @('SpecrewSenderLookupMemo', 'SpecrewCitedTurnParseCache', 'SpecrewCitedTurnLineParseMemo', 'SpecrewCitedTurnEntryMemo',
            'SpecrewApprovalFormMemo', 'SpecrewCitedTurnProofMemo')) {
        $v = Get-Variable -Name $name -Scope Script -ErrorAction SilentlyContinue
        if ($null -ne $v -and $null -ne $v.Value -and $v.Value.PSObject.Methods['Clear']) { $v.Value.Clear() }
    }
    foreach ($name in @('SpecrewCitedTurnLineParseMemoChars', 'SpecrewCitedTurnEntryMemoChars', 'SpecrewApprovalFormMemoChars')) {
        if (Get-Variable -Name $name -Scope Script -ErrorAction SilentlyContinue) { Set-Variable -Name $name -Scope Script -Value ([long]0) }
    }
}

$utf8 = [Text.UTF8Encoding]::new($false)
$tempRoot = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('cited-proof-' + [guid]::NewGuid().ToString('N'))))
[IO.Directory]::CreateDirectory($tempRoot) | Out-Null

function New-Root {
    $r = Join-Path $tempRoot ([guid]::NewGuid().ToString('N').Substring(0, 10))
    [IO.Directory]::CreateDirectory((Join-Path $r '.specrew/authority')) | Out-Null
    return $r
}
function ConvertTo-Line($Record, [switch]$EscapeNonAscii) {
    if ($EscapeNonAscii) { return ($Record | ConvertTo-Json -Depth 8 -Compress -EscapeHandling EscapeNonAscii) }
    return ($Record | ConvertTo-Json -Depth 8 -Compress)
}
function Add-Line([string]$Path, [string]$Line) { [IO.File]::AppendAllText($Path, $Line + "`n", $utf8) }
function New-Id { return [guid]::NewGuid().ToString() }
function New-PromptId { return 'prompt-' + [guid]::NewGuid().ToString('N').Substring(0, 12) }
function New-PromptEvent { return [guid]::NewGuid().ToString('N') }
function New-TypedRecord([string]$Uuid, [string]$PromptId, [string]$Text, [string]$Parent = '', [string]$Session = 's') {
    return [ordered]@{ type = 'user'; uuid = $Uuid; parentUuid = $Parent; promptId = $PromptId; sessionId = $Session; timestamp = '2026-12-12T10:00:00.000Z'
        turnOrigin = 'human'; promptSource = 'typed'; origin = [ordered]@{ kind = 'human' }; message = [ordered]@{ role = 'user'; content = $Text } }
}
function New-InjectedRecord([string]$Uuid, [string]$PromptId, [string]$Text, [string]$Parent = '') {
    return [ordered]@{ type = 'user'; uuid = $Uuid; parentUuid = $Parent; promptId = $PromptId; sessionId = 's'; timestamp = '2026-12-12T10:00:00.000Z'
        turnOrigin = 'task_notification'; promptSource = 'system'; origin = [ordered]@{ kind = 'task-notification' }; message = [ordered]@{ role = 'user'; content = $Text } }
}
function New-SummaryRecord([string]$PromptId, [string]$Text) {
    return [ordered]@{ type = 'user'; uuid = (New-Id); promptId = $PromptId; sessionId = 's'; timestamp = '2026-12-12T11:00:00.000Z'
        isVisibleInTranscriptOnly = $true; isCompactSummary = $true; message = [ordered]@{ role = 'user'; content = $Text } }
}
function New-HookRecord([string]$Uuid, [string]$Parent, [string]$PromptEvent) {
    return [ordered]@{ type = 'attachment'; uuid = $Uuid; parentUuid = $Parent; sessionId = 's'; timestamp = '2026-12-12T10:00:00.100Z'
        attachment = [ordered]@{ type = 'hook_additional_context'; hookEvent = 'UserPromptSubmit'; content = @("<!-- specrew-prompt-event: $PromptEvent -->") } }
}
function New-QueuedRecord([string]$Text) {
    return [ordered]@{ type = 'attachment'; uuid = (New-Id); parentUuid = ''; sessionId = 's'; timestamp = '2026-12-12T11:00:00.000Z'
        attachment = [ordered]@{ type = 'queued_command'; prompt = $Text; commandMode = 'prompt'; origin = [ordered]@{ kind = 'human' } } }
}
function New-AssistantRecord([string]$Parent, [string]$Text) {
    return [ordered]@{ type = 'assistant'; uuid = (New-Id); parentUuid = $Parent; sessionId = 's'; message = [ordered]@{ role = 'assistant'; content = @([ordered]@{ type = 'text'; text = $Text }) } }
}
function Get-BaseIdentity([string]$PromptId, [string]$Text) {
    return [string](Get-SpecrewTypedActIdentity -Turn ([pscustomobject]@{ host = 'claude'; message_id = $PromptId; text = $Text })).Identity
}
function Get-MissedIdentity([string]$PromptId, [string]$Text, [string]$Uuid) {
    return [string](Get-SpecrewTypedActIdentity -Turn ([pscustomobject]@{ host = 'claude'; message_id = $PromptId; text = $Text; occurrence = ('record:' + $Uuid) })).Identity
}
function Register-Row([string]$Root, [string]$TurnId, [string]$Text, [string]$Transcript, [string]$PromptId, [string]$PromptEvent = '', [string]$SourceEvent = 'UserPromptSubmit', [string]$Session = 's') {
    $null = Register-SpecrewExhaustedTurn -ProjectRoot $Root -TurnId $TurnId -HostKind 'claude' -SourceEvent $SourceEvent -MintedWriters '' `
        -ContentHash (Get-SpecrewHumanAuthorityHash -Text $Text) -SessionId $Session -Identity 'typed-act' -TurnOrigin 'typed-user' -PromptEvent $PromptEvent `
        -TranscriptPath $Transcript -MessageId $PromptId
}
function Add-TypedTurn([string]$Root, [string]$Transcript, [string]$Text, [switch]$NoHook) {
    # One typed prompt as Claude and the hook leave it: the user record, the hook's output under it, the ledger row, a reply.
    $uuid = New-Id; $promptId = New-PromptId; $promptEvent = New-PromptEvent; $hookUuid = New-Id
    Add-Line $Transcript (ConvertTo-Line (New-TypedRecord -Uuid $uuid -PromptId $promptId -Text $Text))
    if (-not $NoHook) {
        Add-Line $Transcript (ConvertTo-Line (New-HookRecord -Uuid $hookUuid -Parent $uuid -PromptEvent $promptEvent))
        Register-Row -Root $Root -TurnId (Get-BaseIdentity $promptId $Text) -Text $Text -Transcript $Transcript -PromptId $promptId -PromptEvent $promptEvent
    }
    Add-Line $Transcript (ConvertTo-Line (New-AssistantRecord -Parent $uuid -Text ('noted: ' + $Text)))
    return [pscustomobject]@{ Uuid = $uuid; PromptId = $promptId; PromptEvent = $promptEvent; HookUuid = $hookUuid; Text = $Text; Base = (Get-BaseIdentity $promptId $Text) }
}
function New-BoundScenario([string]$Text = 'yes, the agenda is right') {
    $root = New-Root
    $transcript = Join-Path $root 'session-a.jsonl'
    [IO.File]::WriteAllText($transcript, '', $utf8)
    $null = Add-TypedTurn -Root $root -Transcript $transcript -Text 'start the workshop'
    $cited = Add-TypedTurn -Root $root -Transcript $transcript -Text $Text
    $null = Add-TypedTurn -Root $root -Transcript $transcript -Text 'continue'
    return [pscustomobject]@{ Root = $root; Transcript = $transcript; Cited = $cited; Citation = $cited.Base }
}
function New-MissedScenario([string]$Text = 'architecture: one service') {
    # A turn the prompt hook did not record: no hook output under it; the turn end recorded its own record's key.
    $root = New-Root
    $transcript = Join-Path $root 'session-a.jsonl'
    [IO.File]::WriteAllText($transcript, '', $utf8)
    $null = Add-TypedTurn -Root $root -Transcript $transcript -Text 'start the workshop'
    $cited = Add-TypedTurn -Root $root -Transcript $transcript -Text $Text -NoHook
    $citation = Get-MissedIdentity $cited.PromptId $Text $cited.Uuid
    Register-Row -Root $root -TurnId $citation -Text $Text -Transcript $transcript -PromptId $cited.PromptId -SourceEvent 'stop-transcript'
    $null = Add-TypedTurn -Root $root -Transcript $transcript -Text 'continue'
    return [pscustomobject]@{ Root = $root; Transcript = $transcript; Cited = $cited; Citation = $citation }
}
function Get-ProofPath([string]$Root) { return (Join-Path $Root '.specrew/authority/turn-proofs.jsonl') }
function Invoke-SenderCheck([string]$Root, [string]$Citation) {
    Reset-ProcessMemo
    $before = $script:windowReads
    $r = Resolve-SpecrewAuthorizationSender -ProjectRoot $Root -TurnIdentity $Citation -Purpose 'workshop answer' -HostKind 'claude'
    return [pscustomobject]@{ Result = $r; Reads = ($script:windowReads - $before) }
}
function Format-Outcome($Check) {
    $r = $Check.Result
    $t = $r.turn
    $identity = if ($null -ne $t -and $t.PSObject.Properties['act_identity']) { [string]$t.act_identity } else { '' }
    $source = if ($null -ne $t -and $t.PSObject.Properties['act_identity_source']) { [string]$t.act_identity_source } else { '' }
    $text = if ($null -ne $t -and $t.PSObject.Properties['text']) { [string]$t.text } else { '' }
    return ('{0}|{1}|{2}|{3}|{4}|{5}|{6}' -f [bool]$r.accepted, [string]$r.sender, [string]$r.reason, [string]$r.record_uuid, $identity, $source, $text)
}
function Compare-WithToday([string]$Root, [string]$Citation, [string]$Label) {
    # The outcome with the proof file in place, then today's full path with it held aside; the proof file is put back as it was.
    $proof = Get-ProofPath $Root
    $withProof = Invoke-SenderCheck -Root $Root -Citation $Citation
    $held = $proof + '.held'
    $hadProof = [IO.File]::Exists($proof)
    if ($hadProof) { [IO.File]::Move($proof, $held) }
    $today = Invoke-SenderCheck -Root $Root -Citation $Citation
    if ([IO.File]::Exists($proof)) { [IO.File]::Delete($proof) }
    if ($hadProof) { [IO.File]::Move($held, $proof) }
    $a = Format-Outcome $withProof; $b = Format-Outcome $today
    Check ($a -ceq $b) ("{0}: the same outcome as today's full path (with the proof: {1}; today: {2})" -f $Label, $a, $b)
    return $withProof
}
function Get-ProofRows([string]$Root, [string]$Citation) {
    $proof = Get-ProofPath $Root
    if (-not [IO.File]::Exists($proof)) { return @() }
    return @([IO.File]::ReadAllLines($proof) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object { $_ | ConvertFrom-Json } |
        Where-Object { $_.PSObject.Properties['citation'] -and [string]$_.citation -ceq $Citation })
}
function Set-FileBytesAt([string]$Path, [long]$Offset, [byte[]]$Bytes) {
    $fs = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    try { $fs.Position = $Offset; $fs.Write($Bytes, 0, $Bytes.Length) } finally { $fs.Dispose() }
}
function Find-ByteOffset([string]$Path, [string]$Ascii) {
    $text = [Text.Encoding]::Latin1.GetString([IO.File]::ReadAllBytes($Path))
    return [long]$text.IndexOf($Ascii, [StringComparison]::Ordinal)
}

try {
    # --- 1. The cost: an unchanged transcript is not read again, for a bound turn and for a missed one. ---
    $s1 = New-BoundScenario
    $prime = Invoke-SenderCheck -Root $s1.Root -Citation $s1.Citation
    Check ([bool]$prime.Result.accepted -and [string]$prime.Result.turn.act_identity_source -ceq 'bound') ('1: the bound fixture is accepted through its hook output (source {0}, reason {1})' -f [string]$prime.Result.turn.act_identity_source, [string]$prime.Result.reason)
    Check (@(Get-ProofRows -Root $s1.Root -Citation $s1.Citation).Count -ge 1) '1: the full path that accepts a bound turn keeps a proof row for it'
    $c1 = Compare-WithToday -Root $s1.Root -Citation $s1.Citation -Label '1 bound, unchanged'
    Check ($c1.Reads -eq 0) ("1: a later check of the unchanged bound turn reads no transcript window (read {0})" -f $c1.Reads)

    $s1b = New-MissedScenario
    $prime = Invoke-SenderCheck -Root $s1b.Root -Citation $s1b.Citation
    Check ([bool]$prime.Result.accepted -and [string]$prime.Result.turn.act_identity_source -ceq 'missed') ('1b: the missed fixture is accepted through its own record (source {0}, reason {1})' -f [string]$prime.Result.turn.act_identity_source, [string]$prime.Result.reason)
    Check (@(Get-ProofRows -Root $s1b.Root -Citation $s1b.Citation).Count -ge 1) '1b: the full path that accepts a missed turn keeps a proof row for it'
    $c1b = Compare-WithToday -Root $s1b.Root -Citation $s1b.Citation -Label '1b missed, unchanged'
    Check ($c1b.Reads -eq 0) ("1b: a later check of the unchanged missed turn reads no transcript window (read {0})" -f $c1b.Reads)

    # --- 2. The chosen line tampered with in place (same length). ---
    $s = New-BoundScenario -Text 'yes, the agenda is right'
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    $at = Find-ByteOffset -Path $s.Transcript -Ascii 'yes, the agenda is right'
    Set-FileBytesAt -Path $s.Transcript -Offset $at -Bytes ([Text.Encoding]::ASCII.GetBytes('YES'))
    $null = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '2 chosen line tampered'

    # --- 3. Truncation inside the chosen line. ---
    $s = New-BoundScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    $at = Find-ByteOffset -Path $s.Transcript -Ascii ('"uuid":"' + $s.Cited.Uuid + '"')
    $fs = [IO.File]::Open($s.Transcript, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    try { $fs.SetLength($at + 10) } finally { $fs.Dispose() }
    $null = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '3 transcript truncated'

    # --- 4. The turn's newest ledger row points at another session's transcript holding a copy of the record. ---
    $s = New-BoundScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    $other = Join-Path $s.Root 'session-b.jsonl'
    $pe = New-PromptEvent
    Add-Line $other (ConvertTo-Line (New-TypedRecord -Uuid $s.Cited.Uuid -PromptId $s.Cited.PromptId -Text $s.Cited.Text -Session 's2'))
    Add-Line $other (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $s.Cited.Uuid -PromptEvent $pe))
    Register-Row -Root $s.Root -TurnId $s.Citation -Text $s.Cited.Text -Transcript $other -PromptId $s.Cited.PromptId -PromptEvent $pe -Session 's2'
    $null = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '4 another session''s transcript'

    # --- 5. A host-added record (a compaction summary) with the same prompt ID and text. ---
    $s = New-BoundScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    Add-Line $s.Transcript (ConvertTo-Line (New-SummaryRecord -PromptId $s.Cited.PromptId -Text $s.Cited.Text))
    $null = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '5 host-added record'

    # --- 6. A queued command with the same text. ---
    $s = New-BoundScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    Add-Line $s.Transcript (ConvertTo-Line (New-QueuedRecord -Text $s.Cited.Text))
    $null = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '6 queued command'

    # --- 7. An appended typed competitor under the same prompt ID and text. ---
    $s = New-BoundScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid (New-Id) -PromptId $s.Cited.PromptId -Text $s.Cited.Text))
    $null = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '7 appended competitor, same prompt ID'

    # --- 8. A competitor whose text is in the file only in escaped form (Hebrew, \u escapes). ---
    $s = New-BoundScenario -Text 'כן, הסדר נכון'
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid (New-Id) -PromptId $s.Cited.PromptId -Text $s.Cited.Text) -EscapeNonAscii)
    $null = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '8 escaped competitor'

    # --- 9. An appended ledger row naming the citation, bound to a newer typed record. ---
    $s = New-BoundScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    $newer = New-Id; $pe = New-PromptEvent; $pid9 = New-PromptId
    Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid $newer -PromptId $pid9 -Text $s.Cited.Text))
    Add-Line $s.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $newer -PromptEvent $pe))
    Register-Row -Root $s.Root -TurnId $s.Citation -Text $s.Cited.Text -Transcript $s.Transcript -PromptId $pid9 -PromptEvent $pe
    $null = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '9 appended ledger row naming the citation'

    # --- 10. A key-branch hit in the tail that the whole file disagrees with: no proof, today's path each time. ---
    $root = New-Root
    $t10 = Join-Path $root 'session-a.jsonl'
    [IO.File]::WriteAllText($t10, '', $utf8)
    $old = Add-TypedTurn -Root $root -Transcript $t10 -Text 'approved, go on'
    $fill = [Text.StringBuilder]::new()
    for ($i = 0; $i -lt 1250; $i++) { [void]$fill.Append((ConvertTo-Line (New-AssistantRecord -Parent $old.Uuid -Text ('filler ' + $i + ' ' + ('z' * 1700))))).Append("`n") }
    [IO.File]::AppendAllText($t10, $fill.ToString(), $utf8)
    $copy = New-Id
    Add-Line $t10 (ConvertTo-Line (New-TypedRecord -Uuid $copy -PromptId $old.PromptId -Text $old.Text -Session 'resumed'))
    $first = Invoke-SenderCheck -Root $root -Citation $old.Base
    Check (@(Get-ProofRows -Root $root -Citation $old.Base).Count -eq 0) ('10: a key-branch tail hit that the whole file decides differently keeps no proof (chosen {0})' -f [string]$first.Result.record_uuid)
    $c10 = Compare-WithToday -Root $root -Citation $old.Base -Label '10 tail and whole file disagree'
    Check ($c10.Reads -gt 0) ("10: with no proof the check reads the transcript as today (read {0})" -f $c10.Reads)

    # --- 11. A forged proof row: a typed line's genuine proof copied under the citation of an injected record. ---
    $s = New-BoundScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    $inj = New-Id; $injPrompt = New-PromptId; $injEvent = New-PromptEvent; $injText = 'yes, the agenda is right'
    Add-Line $s.Transcript (ConvertTo-Line (New-InjectedRecord -Uuid $inj -PromptId $injPrompt -Text $injText))
    Add-Line $s.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $inj -PromptEvent $injEvent))
    $injCitation = Get-BaseIdentity $injPrompt $injText
    Register-Row -Root $s.Root -TurnId $injCitation -Text $injText -Transcript $s.Transcript -PromptId $injPrompt -PromptEvent $injEvent
    $genuine = @(Get-ProofRows -Root $s.Root -Citation $s.Citation)
    if ($genuine.Count -ge 1) {
        $forged = $genuine[$genuine.Count - 1]
        $forged.citation = $injCitation
        if ($forged.PSObject.Properties['act_identity']) { $forged.act_identity = $injCitation }
        Add-Line (Get-ProofPath $s.Root) ($forged | ConvertTo-Json -Depth 8 -Compress)
    }
    $c11 = Compare-WithToday -Root $s.Root -Citation $injCitation -Label '11 forged proof row'
    Check (-not [bool]$c11.Result.accepted) ('11: the injected record is refused with or without a forged proof (reason {0})' -f [string]$c11.Result.reason)

    # --- 12. A proof row from another resolver version. ---
    $s = New-BoundScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    $proofPath = Get-ProofPath $s.Root
    if ([IO.File]::Exists($proofPath)) {
        $rows = @([IO.File]::ReadAllLines($proofPath) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object {
                $o = $_ | ConvertFrom-Json; if ($o.PSObject.Properties['resolver']) { $o.resolver = 'resolver-of-another-version' }; $o | ConvertTo-Json -Depth 8 -Compress })
        [IO.File]::WriteAllLines($proofPath, [string[]]$rows, $utf8)
    }
    $c12 = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '12 resolver version differs'
    Check ($c12.Reads -gt 0) ("12: a proof from another resolver version is not used (read {0})" -f $c12.Reads)

    # --- 13. Missed: an appended pending reservation with the chosen text's hash, the transcript unchanged. ---
    $s = New-MissedScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    Register-Row -Root $s.Root -TurnId ('reserved-' + (New-PromptEvent)) -Text $s.Cited.Text -Transcript $s.Transcript -PromptId (New-PromptId) -PromptEvent (New-PromptEvent)
    $null = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '13 appended pending reservation, same text'

    # --- 14. Missed: an appended history row equal to the chosen record's base key. ---
    $s = New-MissedScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    Register-Row -Root $s.Root -TurnId $s.Cited.Base -Text $s.Cited.Text -Transcript $s.Transcript -PromptId $s.Cited.PromptId -SourceEvent 'stop-transcript'
    $null = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '14 appended history row equal to the base key'

    # --- 15. An appended hook output under the chosen record (missed and bound). ---
    $s = New-MissedScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    $pe = New-PromptEvent
    Add-Line $s.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $s.Cited.Uuid -PromptEvent $pe))
    Register-Row -Root $s.Root -TurnId ('other-' + (New-PromptEvent)) -Text $s.Cited.Text -Transcript $s.Transcript -PromptId $s.Cited.PromptId -PromptEvent $pe
    $null = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '15a appended hook output under a missed record'
    $s = New-BoundScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    Add-Line $s.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $s.Cited.Uuid -PromptEvent (New-PromptEvent)))
    $null = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '15b appended hook output under a bound record'

    # --- 16. A new attachment under an attachment of the chosen record's hook chain. ---
    $s = New-BoundScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    $pe = New-PromptEvent
    Add-Line $s.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $s.Cited.HookUuid -PromptEvent $pe))
    Register-Row -Root $s.Root -TurnId ('other-' + (New-PromptEvent)) -Text $s.Cited.Text -Transcript $s.Transcript -PromptId $s.Cited.PromptId -PromptEvent $pe
    $null = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '16 new attachment in the hook chain'

    # --- 17. The ledger rewritten so the first row for the chosen prompt event names another turn. ---
    $s = New-BoundScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    $ledger = Get-SpecrewExhaustedTurnLedgerPath -ProjectRoot $s.Root
    $front = ([pscustomobject][ordered]@{ schema_version = '1.0'; fact_type = 'typed-turn-exhausted'; turn_id = ('moved-' + (New-PromptEvent)); content_hash = (Get-SpecrewHumanAuthorityHash -Text $s.Cited.Text)
            source_event = 'UserPromptSubmit'; session_id = 's'; prompt_event = $s.Cited.PromptEvent; observed_at = '2026-12-12T09:00:00Z' } | ConvertTo-Json -Compress)
    [IO.File]::WriteAllText($ledger, $front + "`n" + [IO.File]::ReadAllText($ledger), $utf8)
    $null = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '17 ledger rewritten, first row for the prompt event moved'

    # --- 18. A second row with the chosen prompt event and another turn ID, appended after the first. ---
    $s = New-BoundScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    Register-Row -Root $s.Root -TurnId ('second-' + (New-PromptEvent)) -Text $s.Cited.Text -Transcript $s.Transcript -PromptId $s.Cited.PromptId -PromptEvent $s.Cited.PromptEvent
    $c18 = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '18 second row for the prompt event, appended after'
    Check ([bool]$c18.Result.accepted) '18: a later row for the same prompt event does not change the turn (the first row decides)'

    # --- 19. The chosen prompt event carried by a new attachment under a different, newer, typed record. ---
    $s = New-BoundScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    $newer = New-Id
    Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid $newer -PromptId (New-PromptId) -Text 'something else'))
    Add-Line $s.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $newer -PromptEvent $s.Cited.PromptEvent))
    $c19 = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '19 the prompt event under a newer typed record'
    Check ([string]$c19.Result.record_uuid -ceq $newer) ('19: as today, the newer record that now carries the prompt event is the match (chosen {0})' -f [string]$c19.Result.record_uuid)

    # --- 20. A duplicate of the chosen record's line (a host copying records on resume). ---
    $s = New-BoundScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid $s.Cited.Uuid -PromptId $s.Cited.PromptId -Text $s.Cited.Text))
    $null = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '20 duplicate record line'

    # --- 21. A newer copy of the chosen record with other text, its uuid written with a \u escape the byte scan cannot see. ---
    $s = New-BoundScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    $copyLine = ConvertTo-Line (New-TypedRecord -Uuid $s.Cited.Uuid -PromptId $s.Cited.PromptId -Text 'no, change the agenda')
    # The first hyphen escaped as backslash-u-002d (a digit's escape would end in the digit itself and leave the uuid in the line).
    $escapedUuid = $s.Cited.Uuid.Substring(0, 8) + ('\' + 'u002d') + $s.Cited.Uuid.Substring(9)
    $escapedPrompt = ('\u{0:x4}' -f [int]$s.Cited.PromptId[0]) + $s.Cited.PromptId.Substring(1)
    $copyLine = $copyLine.Replace(('"uuid":"' + $s.Cited.Uuid + '"'), ('"uuid":"' + $escapedUuid + '"')).Replace(('"promptId":"' + $s.Cited.PromptId + '"'), ('"promptId":"' + $escapedPrompt + '"'))
    Check (-not $copyLine.Contains($s.Cited.Uuid)) '21: the copy holds the uuid only in escaped form'
    Check (-not $copyLine.Contains($s.Cited.PromptId)) '21: the copy holds the prompt ID only in escaped form'
    Add-Line $s.Transcript $copyLine
    $null = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '21 newer copy with an escaped uuid and other text'

    # --- 22. A newer competitor whose key name carries an escaped printable letter ("type" with its y escaped). ---
    $s = New-BoundScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    $proofRow = @(Get-ProofRows -Root $s.Root -Citation $s.Citation)[0]
    $escapedKey = '"t' + ('\' + 'u0079') + 'pe":'
    $competitor = (ConvertTo-Line (New-TypedRecord -Uuid (New-Id) -PromptId $s.Cited.PromptId -Text $s.Cited.Text)).Replace('"type":', $escapedKey)
    Check ($competitor.Contains($escapedKey) -and -not $competitor.Contains('"type":')) '22: the competitor holds its type key only in escaped form'
    Add-Line $s.Transcript $competitor
    $c22 = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '22 competitor with an escaped letter in a key name'
    Check ($c22.Reads -gt 0) ("22: the proof is not used once such a line is present (read {0})" -f $c22.Reads)
    $bytes22 = [IO.File]::ReadAllBytes($s.Transcript)
    $context22 = Get-SpecrewCitedTurnProofContext -ProjectRoot $s.Root -HostKey 'claude' -Citation $s.Citation -Bytes $bytes22 -Text ([Text.Encoding]::Latin1.GetString($bytes22)) `
        -ChosenOffset ([long]$proofRow.chosen_offset) -RecordUuid ([string]$proofRow.record_uuid)
    Check (-not [bool]$context22.Ok -and [string]$context22.Reason -ceq 'escaped') ("22: the escape guard is what refuses it, ahead of the competitor check (reason {0})" -f [string]$context22.Reason)

    # --- 23. E152 (round 8, finding-cb095654c75dc451): a newer typed rejection bound through the same prompt event, and a proof
    # whose pins are refreshed to the transcript as it now is. The older typed approval A is cited (X, the ledger's identity
    # for prompt event P); a newer typed record B with other text gets a hook attachment carrying P. The full path resolves X
    # to the newer of the two records bound through P, which is B. A proof row carries no authority, so anyone can write one:
    # here it is written for A against the current bytes (New-SpecrewCitedTurnProof, which re-derives every pin), and the check
    # with that proof must still answer as the full path does. ---
    $s = New-BoundScenario -Text 'approved, the agenda is right'
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    $rejection = New-Id
    Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid $rejection -PromptId (New-PromptId) -Text 'no, change the agenda'))
    Add-Line $s.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $rejection -PromptEvent $s.Cited.PromptEvent))
    $proofA = @(Get-ProofRows -Root $s.Root -Citation $s.Citation)[0]
    $bytes23 = [IO.File]::ReadAllBytes($s.Transcript)
    $contextA = Get-SpecrewCitedTurnProofContext -ProjectRoot $s.Root -HostKey 'claude' -Citation $s.Citation -Bytes $bytes23 -Text ([Text.Encoding]::Latin1.GetString($bytes23)) `
        -ChosenOffset ([long]$proofA.chosen_offset) -RecordUuid $s.Cited.Uuid
    $wrote23 = $false
    if ([bool]$contextA.Ok) { $wrote23 = New-SpecrewCitedTurnProof -ProjectRoot $s.Root -HostKind 'claude' -Citation $s.Citation -TranscriptPath $s.Transcript -Turn $contextA.Turn }
    Write-Host ("INFO 23: a proof for A against the current bytes: context ok {0} (reason '{1}'), row written {2}" -f [bool]$contextA.Ok, [string]$contextA.Reason, $wrote23)
    Check (-not [bool]$contextA.Ok -and [string]$contextA.Reason -ceq 'competitor') ("23 (with the fix): the newer record bound through the same prompt event refuses a proof for A as a competitor (reason '{0}')" -f [string]$contextA.Reason)
    $c23 = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '23 a newer typed rejection bound through the cited prompt event, the proof refreshed'
    Check ([string]$c23.Result.record_uuid -ceq $rejection) ('23: the newer typed rejection is the match, as the full path decides (chosen {0}, the rejection {1})' -f [string]$c23.Result.record_uuid, $rejection)

    # --- 24. E167 (the reviewer session's ruling after E152): the differential table. The invariant: a proof may only return
    # what the full reader returns on the same bytes, or be refused. For every identity by which the full reader
    # (Resolve-SpecrewTranscriptEntryActIdentity, then the newest-match choice) can give another record the citation, a newer
    # competing user record is added by that route, and a proof row for the cited record is written by hand against the
    # current bytes, as anyone could (its occurrences and ledger rows re-derived; nothing else changes, since the cited line
    # did not move). The proof path must then refuse or answer exactly as the full path does. A route found later is one
    # more row. ---
    $routes = @(
        @{ Name = 'bound through the cited prompt event (E152)'; Fixture = 'bound'; Add = {
                param($s) $u = New-Id
                Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid $u -PromptId (New-PromptId) -Text 'no, change the agenda'))
                Add-Line $s.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $u -PromptEvent $s.Cited.PromptEvent)) } }
        @{ Name = 'bound through the cited prompt event, two attachments deep'; Fixture = 'bound'; Add = {
                param($s) $u = New-Id; $mid = New-Id
                Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid $u -PromptId (New-PromptId) -Text 'no, change the agenda'))
                Add-Line $s.Transcript (ConvertTo-Line ([ordered]@{ type = 'attachment'; uuid = $mid; parentUuid = $u; sessionId = 's'; timestamp = '2026-12-12T10:00:00.100Z'; attachment = [ordered]@{ type = 'skill_listing'; content = 'x' } }))
                Add-Line $s.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $mid -PromptEvent $s.Cited.PromptEvent)) } }
        @{ Name = 'bound through another prompt event whose first ledger row names the citation'; Fixture = 'bound'; Add = {
                param($s) $u = New-Id; $q = New-PromptEvent; $p = New-PromptId
                Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid $u -PromptId $p -Text 'no, change the agenda'))
                Add-Line $s.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $u -PromptEvent $q))
                Register-Row -Root $s.Root -TurnId $s.Citation -Text 'no, change the agenda' -Transcript $s.Transcript -PromptId $p -PromptEvent $q } }
        @{ Name = 'pending: an unbound record with the cited text claims a reservation naming the citation'; Fixture = 'bound'; Add = {
                param($s) $u = New-Id; $p = New-PromptId
                Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid $u -PromptId $p -Text $s.Cited.Text))
                Register-Row -Root $s.Root -TurnId $s.Citation -Text $s.Cited.Text -Transcript $s.Transcript -PromptId $p -PromptEvent (New-PromptEvent) } }
        @{ Name = 'history: a record with the cited base key and a ledger row under it without a prompt event'; Fixture = 'bound'; Add = {
                param($s)
                Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid (New-Id) -PromptId $s.Cited.PromptId -Text $s.Cited.Text))
                Register-Row -Root $s.Root -TurnId $s.Citation -Text $s.Cited.Text -Transcript $s.Transcript -PromptId $s.Cited.PromptId } }
        @{ Name = 'uuid: a newer copy of the cited record with other text and another prompt ID'; Fixture = 'bound'; Add = {
                param($s) Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid $s.Cited.Uuid -PromptId (New-PromptId) -Text 'no, change the agenda')) } }
        @{ Name = 'uuid: a newer copy of the cited record with other text and the same prompt ID'; Fixture = 'bound'; Add = {
                param($s) Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid $s.Cited.Uuid -PromptId $s.Cited.PromptId -Text 'no, change the agenda')) } }
        @{ Name = 'uuid: a newer copy of a missed record with other text'; Fixture = 'missed'; Add = {
                param($s) Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid $s.Cited.Uuid -PromptId $s.Cited.PromptId -Text 'no, one service is wrong')) } }
        @{ Name = 'uuid: a newer copy of the cited record, same text, another session'; Fixture = 'bound'; Add = {
                param($s) Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid $s.Cited.Uuid -PromptId $s.Cited.PromptId -Text $s.Cited.Text -Session 'other')) } }
        # Round 9 (E152 open again, finding-cb095654c75dc451): a message typed while the crew works is a queued_command
        # attachment, and the full reader takes it as a candidate under its own uuid. One with the cited record's uuid is bound
        # through the same hook output, so the lookup takes the newer of the two.
        @{ Name = 'uuid: a newer queued message (humanTurn true) with the cited record''s uuid and other text'; Fixture = 'bound'; Add = {
                param($s) Add-Line $s.Transcript (ConvertTo-Line ([ordered]@{ type = 'attachment'; uuid = $s.Cited.Uuid; parentUuid = ''; sessionId = 's'; timestamp = '2026-12-12T11:00:00.000Z'
                            attachment = [ordered]@{ type = 'queued_command'; prompt = 'no, change the agenda'; commandMode = 'prompt'; humanTurn = $true; origin = [ordered]@{ kind = 'human' } } })) } }
    )
    foreach ($route in $routes) {
        $s = if ($route.Fixture -eq 'missed') { New-MissedScenario } else { New-BoundScenario -Text 'approved, the agenda is right' }
        $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
        $honest = @(Get-ProofRows -Root $s.Root -Citation $s.Citation)
        & $route.Add $s
        $written = 'no proof row before the change'
        if ($honest.Count -gt 0) {
            $row0 = $honest[-1]
            $b = [IO.File]::ReadAllBytes($s.Transcript)
            $ctx = Get-SpecrewCitedTurnProofContext -ProjectRoot $s.Root -HostKey 'claude' -Citation $s.Citation -Bytes $b -Text ([Text.Encoding]::Latin1.GetString($b)) `
                -ChosenOffset ([long]$row0.chosen_offset) -RecordUuid ([string]$row0.record_uuid)
            if ([bool]$ctx.Ok) {
                $forged = [ordered]@{}
                foreach ($p in $row0.PSObject.Properties) { $forged[$p.Name] = $p.Value }
                $forged['occurrences'] = [string[]]$ctx.Occurrences; $forged['ledger_rows'] = [string[]]$ctx.LedgerRows
                Add-Line (Get-ProofPath $s.Root) ($forged | ConvertTo-Json -Depth 6 -Compress)
                $written = 'a re-pinned proof row written'
            }
            else { $written = "refused by the proof context ('" + [string]$ctx.Reason + "')" }
        }
        $c24 = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label ('24 ' + $route.Name + ' [' + $written + ']')
    }

    # The honest cases the table must leave alone. An exact duplicate of the cited line (case 20's shape) is NOT provable, and
    # never was: each copy carries the message ID and the cited base key, so the competitor scan refuses the other. It falls
    # back to the full path with the same outcome (the cost is filed for iteration 2). An untouched transcript is still not read.
    $s = New-BoundScenario
    Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid $s.Cited.Uuid -PromptId $s.Cited.PromptId -Text $s.Cited.Text))
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    $null = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '24 honest, not provable: an exact duplicate of the cited line falls back to the full path'
    $s = New-BoundScenario -Text 'approved, the agenda is right'
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    $c24u = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '24 honest: an untouched transcript after the table'
    Check ($c24u.Reads -eq 0) ("24 honest: an untouched transcript is still proved without a transcript read (read {0})" -f $c24u.Reads)
}
finally {
    if ($tempRoot.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()), [StringComparison]::OrdinalIgnoreCase)) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if ($script:failures -gt 0) { throw ('cited-turn-proof: {0} assertion(s) failed' -f $script:failures) }
Write-Host 'cited-turn-proof: all assertions passed' -ForegroundColor Green
