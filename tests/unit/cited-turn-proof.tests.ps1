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
#
# Case 25 (feature 207 iteration 003 T027, FR-108): A MISS IN THE TAIL READS THE WHOLE FILE ONLY WHEN THE MESSAGE COULD LIE
# BEFORE THE TAIL. The prompt hook runs before the host writes the message, so a look-up at the message's own step always
# misses the tail, and it then read the whole conversation file: on a 525 MB file about a minute per read, past the hook's
# time, for a message that could not be there. The rule: the whole file is read after a miss only when the time the
# message was reserved at is not later than the time of the first record in the tail (UTC, from the records' own
# timestamps; equal counts as older). The whole file is read as before when no time can be read from the tail, when the
# ledger row was written at a turn's end (its time is not the message's), and when the tail does hold the message but
# cannot accept it from a part of the file. Case 27: a message typed while a turn runs, with the hook's output under its
# record, is found as typed by the human. Case 26 (the addition ruled on 2026-12-31): the landing of a typed item deferral
# does not look up the capture made in the same message step.
#
# Cases 24b and 30 (feature 207 iteration 003 T025, FR-105): A LINE CANCELS A PROOF ONLY WHEN THE FULL READER COULD TAKE A
# HOOK'S RECORD FROM IT. Claude Code writes lines that repeat a message's hook text, and the proof was refused for each of
# them, so no proof held in a real session. Case 24b: the lines that must no longer cancel a proof, and the two that still
# must (a line that cannot be parsed; a hook record). Case 30: the seven shapes in which the proof and the full reader read
# a message's hook chain differently, each as a generated fixture, under the property that the proof's answer equals the
# whole-file full reader's answer or the proof is refused.
#
# Case 31 (feature 207 iteration 003 T025, FR-106): WITHIN ONE PROCESS THE CONVERSATION FILE IS READ ONCE. A turn end checks
# every typed answer that binds the workshop state, each against the same file; each check read the whole file, turned it
# to text and scanned it twice for escaped characters. The bytes, the text and the escaped characters are now one object,
# used while the file's length and write time are unchanged. Nothing is kept on disk, and nothing about the bytes before
# a proof is believed: a file that changed is read whole again.
#
# Case 32 (feature 207 iteration 003 T026, FR-107): THE WALK OVER A WHOLE FILE PAYS FOR NO BOOKKEEPING NO DECISION READS.
# The entries of a parsed window are kept once per window, host and identity kind, each read still making its own turn
# objects; no memo is keyed by a whole line for a window larger than that memo's limit; the blank-line check is made by
# the line's own methods. What makes an entry is not touched.
#
# Case 33 (feature 207 iteration 003 T024 part 1, FR-104): WITHIN ONE PROCESS THE TURN LEDGER IS READ AND PARSED ONCE. Each
# check of a typed answer read the whole ledger and parsed its rows again. Its text, its lines and its parsed rows are
# now one object, used while the ledger's length and write time are unchanged; nothing is kept on disk.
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
$script:wholeReads = 0
$script:readWindow = ${function:Get-SpecrewCitedTurnParsedWindow}
function Get-SpecrewCitedTurnParsedWindow {
    param([Parameter(Mandatory)][string]$TranscriptPath, [int]$MaxLines, [int]$MaxBytes)
    $script:windowReads++
    # 003 T027: a read of more than the tail is a read of the whole file.
    if ($MaxBytes -gt 2097152) { $script:wholeReads++ }
    & $script:readWindow -TranscriptPath $TranscriptPath -MaxLines $MaxLines -MaxBytes $MaxBytes
}

# 003 T025 (FR-106): every scan of a text of the counted length for escaped characters is counted (the conversation file
# under test; the ledger's text is shorter). The product function is called with the arguments it was given.
$script:escapeScans = 0
$script:countedTextLength = [long]-1
$script:scanEscapes = ${function:Test-SpecrewCitedTurnProofEscapedAscii}
function Test-SpecrewCitedTurnProofEscapedAscii {
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text, [Parameter(Mandatory)][string]$Characters)
    if ([long]$Text.Length -eq $script:countedTextLength) { $script:escapeScans++ }
    & $script:scanEscapes @PSBoundParameters
}
# The one-pass form of the same scan (FR-106), counted the same way where the product has it.
$script:scanAllEscapes = if (Test-Path -LiteralPath 'function:Get-SpecrewCitedTurnProofEscapedCharacters') { ${function:Get-SpecrewCitedTurnProofEscapedCharacters} } else { $null }
if ($null -ne $script:scanAllEscapes) {
    function Get-SpecrewCitedTurnProofEscapedCharacters {
        param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
        if ([long]$Text.Length -eq $script:countedTextLength) { $script:escapeScans++ }
        return , (& $script:scanAllEscapes @PSBoundParameters)
    }
}

function Reset-ProcessMemo {
    # A new provider process: nothing this process remembered survives.
    foreach ($name in @('SpecrewSenderLookupMemo', 'SpecrewCitedTurnParseCache', 'SpecrewCitedTurnLineParseMemo', 'SpecrewCitedTurnEntryMemo',
            'SpecrewApprovalFormMemo', 'SpecrewCitedTurnProofMemo', 'SpecrewExhaustedTurnLedgerMemo', 'SpecrewCitedTurnProofFileMemo')) {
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

function Format-ProofTurn($Turn) {
    if ($null -eq $Turn) { return 'none' }
    $get = { param($n) if ($Turn.PSObject.Properties[$n]) { [string]$Turn.$n } else { '' } }
    return ('{0}|{1}|{2}|{3}' -f (& $get 'record_uuid'), (& $get 'act_identity'), (& $get 'act_identity_source'), (& $get 'text'))
}
function Add-ShapeTyped($Cited) { Add-Line $Cited.Transcript (ConvertTo-Line (New-TypedRecord -Uuid $Cited.Uuid -PromptId $Cited.PromptId -Text $Cited.Text)) }
function Add-ShapeAttachment($Cited, [string]$Uuid, [string]$Parent, [switch]$HoldsAssistantLiteral) {
    $record = [ordered]@{ type = 'attachment'; uuid = $Uuid; parentUuid = $Parent; sessionId = 's'; timestamp = '2026-12-12T10:00:00.050Z'; attachment = [ordered]@{ type = 'skill_listing'; content = 'x' } }
    if ($HoldsAssistantLiteral) { $record['relay'] = [ordered]@{ type = 'assistant'; uuid = 'x' } }
    Add-Line $Cited.Transcript (ConvertTo-Line $record)
}
function New-ShapeScenario([scriptblock]$Build, [string]$RowSession = 's', [switch]$RowUnderAnotherKey) {
    # One typed message whose hook chain has the shape Build writes, between two ordinary turns; its ledger row is the one
    # the prompt step would have written (the first row for its prompt event, under the id-and-text key). With
    # -RowUnderAnotherKey the row is under a key of its own, as the prompt step keys a second message with the same text
    # under one prompt ID, and that key is the citation.
    $root = New-Root
    $transcript = Join-Path $root 'session-a.jsonl'
    [IO.File]::WriteAllText($transcript, '', $utf8)
    $null = Add-TypedTurn -Root $root -Transcript $transcript -Text 'start the workshop'
    $cited = [pscustomobject]@{ Root = $root; Transcript = $transcript; Uuid = (New-Id); PromptId = (New-PromptId); PromptEvent = (New-PromptEvent); Text = 'approved, the agenda is right' }
    & $Build $cited
    $citation = if ($RowUnderAnotherKey) { 'key-' + (New-Id) } else { Get-BaseIdentity $cited.PromptId $cited.Text }
    Register-Row -Root $root -TurnId $citation -Text $cited.Text -Transcript $transcript -PromptId $cited.PromptId -PromptEvent $cited.PromptEvent -Session $RowSession
    $null = Add-TypedTurn -Root $root -Transcript $transcript -Text 'continue'
    return [pscustomobject]@{ Root = $root; Transcript = $transcript; Uuid = $cited.Uuid; Citation = $citation }
}
function Test-ProofAgainstWholeFile($Scenario, [string]$Citation) {
    # The whole-file full reader's answer for Citation, and the answer of a proof row for the cited record written by hand
    # against the current bytes, as anyone could write one (every value re-derived by the proof's own context function).
    Reset-ProcessMemo
    $length = [long]([IO.FileInfo]::new($Scenario.Transcript)).Length
    $full = Read-SpecrewCitedTypedTurn -ProjectRoot $Scenario.Root -HostKind 'claude' -TurnIdentity $Citation -TranscriptPath $Scenario.Transcript -MaxLines 100000000 -MaxBytes ([int][Math]::Max([long]2097152, $length))
    $fullTurn = if ($null -ne $full) { $full.Turn } else { $null }
    $bytes = [IO.File]::ReadAllBytes($Scenario.Transcript)
    $text = [Text.Encoding]::Latin1.GetString($bytes)
    $at = $text.IndexOf(('"type":"user","uuid":"' + $Scenario.Uuid + '"'), [StringComparison]::Ordinal)
    $start = if ($at -le 0) { 0 } else { $text.LastIndexOf([char]10, $at) + 1 }
    $context = Get-SpecrewCitedTurnProofContext -ProjectRoot $Scenario.Root -HostKey 'claude' -Citation $Citation -Bytes $bytes -Text $text -ChosenOffset ([long]$start) -RecordUuid $Scenario.Uuid
    $proofPath = Get-ProofPath $Scenario.Root
    if ([IO.File]::Exists($proofPath)) { [IO.File]::Delete($proofPath) }
    $proofTurn = $null
    $how = ''
    if ([bool]$context.Ok) {
        $row = [ordered]@{ schema_version = '1'; fact_type = 'cited-turn-proof'; resolver = (Get-SpecrewCitedTurnProofResolverVersion); host = 'claude'; citation = $Citation
            transcript_path = [IO.Path]::GetFullPath($Scenario.Transcript); record_uuid = $Scenario.Uuid; message_id = $context.MessageId; source = $context.Source; act_identity = $context.Identity
            match = $context.Match; chosen_offset = $context.ChosenOffset; chosen_length = $context.ChosenLength; chosen_sha256 = $context.ChosenSha
            occurrences = [string[]]$context.Occurrences; ledger_rows = [string[]]$context.LedgerRows; written_at = [DateTimeOffset]::UtcNow.ToString('o') }
        Add-Line $proofPath ($row | ConvertTo-Json -Depth 6 -Compress)
        Reset-ProcessMemo
        $proofTurn = Test-SpecrewCitedTurnProof -ProjectRoot $Scenario.Root -HostKind 'claude' -Citation $Citation -TranscriptPath $Scenario.Transcript
        $how = if ($null -eq $proofTurn) { 'the hand-written row was refused at the check' } else { 'answered' }
    }
    else { $how = "refused ('" + [string]$context.Reason + "')" }
    return [pscustomobject]@{ Full = (Format-ProofTurn $fullTurn); Proof = (Format-ProofTurn $proofTurn); Refused = ($null -eq $proofTurn); How = $how }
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

    # --- 25. 003 T027 (FR-108): a miss in the tail and the whole file. ---
    # THE PROPERTY THESE CASES HOLD: the look-up's answer is the answer of the look-up before T027, or "not found"; never
    # another record. 25g holds the first half; 25h the second. The rule that spares the whole file applies only to a first
    # ledger row that the message's own prompt step wrote (25i to 25k), and case 29 holds that no other code writes such a row.
    function Add-Filler([string]$Transcript, [int]$Bytes = 2621440) {
        # More than the tail's 2 MiB of assistant records: the look-up never parses them, and these carry no time.
        $line = ConvertTo-Line (New-AssistantRecord -Parent '' -Text ('x' * 65000))
        $sb = [Text.StringBuilder]::new()
        for ($written = 0; $written -lt $Bytes; $written += ($line.Length + 1)) { [void]$sb.Append($line).Append("`n") }
        [IO.File]::AppendAllText($Transcript, $sb.ToString(), $utf8)
    }
    function Add-TimedRecord([string]$Transcript, [string]$Uuid, [string]$PromptId, [string]$Text, [string]$At) {
        $record = New-TypedRecord -Uuid $Uuid -PromptId $PromptId -Text $Text
        $record['timestamp'] = $At
        Add-Line $Transcript (ConvertTo-Line $record)
    }
    function Add-TimedHook([string]$Transcript, [string]$Parent, [string]$PromptEvent, [string]$At) {
        $record = New-HookRecord -Uuid (New-Id) -Parent $Parent -PromptEvent $PromptEvent
        $record['timestamp'] = $At
        Add-Line $Transcript (ConvertTo-Line $record)
    }
    function Register-TimedRow([string]$Root, [string]$TurnId, [string]$Text, [string]$Transcript, [string]$PromptId, [string]$PromptEvent, [string]$At, [string]$SourceEvent = 'UserPromptSubmit') {
        $null = Register-SpecrewExhaustedTurn -ProjectRoot $Root -TurnId $TurnId -HostKind 'claude' -SourceEvent $SourceEvent -MintedWriters '' `
            -ContentHash (Get-SpecrewHumanAuthorityHash -Text $Text) -SessionId 's' -Identity 'typed-act' -TurnOrigin 'typed-user' -PromptEvent $PromptEvent `
            -TranscriptPath $Transcript -MessageId $PromptId -NowUtc $At
    }
    function Invoke-TimedCheck([string]$Root, [string]$Citation) {
        $wholeBefore = $script:wholeReads
        $check = Invoke-SenderCheck -Root $Root -Citation $Citation
        $turn = $check.Result.turn
        return [pscustomobject]@{ Result = $check.Result; Whole = ($script:wholeReads - $wholeBefore)
            Source = $(if ($null -ne $turn -and $turn.PSObject.Properties['act_identity_source']) { [string]$turn.act_identity_source } else { '' }) }
    }
    function New-LongScenario([switch]$NoTailRecord) {
        # An old bound turn at 09:00, then more than the tail's size of records nothing reads, then (unless -NoTailRecord) one
        # bound turn at 12:00: its record is the first one in the tail that a time can be read from.
        $root = New-Root
        $transcript = Join-Path $root 'session-long.jsonl'
        [IO.File]::WriteAllText($transcript, '', $utf8)
        $old = [pscustomobject]@{ Uuid = (New-Id); PromptId = (New-PromptId); PromptEvent = (New-PromptEvent); Text = 'approved, the agenda is right' }
        Add-TimedRecord $transcript $old.Uuid $old.PromptId $old.Text '2026-12-12T09:00:00.000Z'
        Add-TimedHook $transcript $old.Uuid $old.PromptEvent '2026-12-12T09:00:01.000Z'
        $oldCitation = Get-BaseIdentity $old.PromptId $old.Text
        Register-TimedRow $root $oldCitation $old.Text $transcript $old.PromptId $old.PromptEvent '2026-12-12T09:00:02.0000000Z'
        Add-Filler $transcript
        if (-not $NoTailRecord) {
            $first = [pscustomobject]@{ Uuid = (New-Id); PromptId = (New-PromptId); PromptEvent = (New-PromptEvent); Text = 'continue' }
            Add-TimedRecord $transcript $first.Uuid $first.PromptId $first.Text '2026-12-12T12:00:00.000Z'
            Add-TimedHook $transcript $first.Uuid $first.PromptEvent '2026-12-12T12:00:01.000Z'
            Register-TimedRow $root (Get-BaseIdentity $first.PromptId $first.Text) $first.Text $transcript $first.PromptId $first.PromptEvent '2026-12-12T12:00:02.0000000Z'
        }
        return [pscustomobject]@{ Root = $root; Transcript = $transcript; Old = $old; OldCitation = $oldCitation }
    }

    # 25a. An approval from before the tail is still found: its reservation is older than the tail's first record.
    $s = New-LongScenario
    Check (([IO.FileInfo]::new($s.Transcript)).Length -gt 2097152) '25: the fixture conversation file is longer than the tail'
    $c25a = Invoke-TimedCheck -Root $s.Root -Citation $s.OldCitation
    Check ([bool]$c25a.Result.accepted -and $c25a.Source -ceq 'bound') ("25a: an approval that lies before the tail is still found (accepted {0}, reason '{1}', source '{2}')" -f $c25a.Result.accepted, $c25a.Result.reason, $c25a.Source)
    Check ($c25a.Whole -ge 1) ("25a: the whole file was read for it (whole-file reads: {0})" -f $c25a.Whole)

    # 25b. A line just typed: reserved at 12:30:02, the host has not written its record. It cannot lie before a tail whose
    # first record is from 12:00, so the whole file is not read. One run later the record is there and is found in the tail.
    $new = [pscustomobject]@{ Uuid = (New-Id); PromptId = (New-PromptId); PromptEvent = (New-PromptEvent); Text = 'defer task T002 to beta47' }
    $newCitation = Get-BaseIdentity $new.PromptId $new.Text
    Register-TimedRow $s.Root $newCitation $new.Text $s.Transcript $new.PromptId $new.PromptEvent '2026-12-12T12:30:02.0000000Z'
    $c25b = Invoke-TimedCheck -Root $s.Root -Citation $newCitation
    Check (-not [bool]$c25b.Result.accepted -and [string]$c25b.Result.reason -ceq 'turn-not-found') ("25b: a line whose record the host has not written yet is not found (accepted {0}, reason '{1}')" -f $c25b.Result.accepted, $c25b.Result.reason)
    Check ($c25b.Whole -eq 0) ("25b: the whole file is not read for a line reserved after the tail's first record (whole-file reads: {0})" -f $c25b.Whole)
    Add-TimedRecord $s.Transcript $new.Uuid $new.PromptId $new.Text '2026-12-12T12:30:00.000Z'
    Add-TimedHook $s.Transcript $new.Uuid $new.PromptEvent '2026-12-12T12:30:03.000Z'
    $c25b2 = Invoke-TimedCheck -Root $s.Root -Citation $newCitation
    Check ([bool]$c25b2.Result.accepted -and $c25b2.Source -ceq 'bound') ("25b: one run later its record is there and it is found (accepted {0}, reason '{1}', source '{2}')" -f $c25b2.Result.accepted, $c25b2.Result.reason, $c25b2.Source)
    Check ($c25b2.Whole -eq 0) ("25b: it is found in the tail; the whole file was not read (whole-file reads: {0})" -f $c25b2.Whole)

    # 25c. Equal times count as older: a reservation at the very time of the tail's first record still reads the whole file.
    $s = New-LongScenario
    $absent = [pscustomobject]@{ PromptId = (New-PromptId); PromptEvent = (New-PromptEvent); Text = 'approved for plan' }
    $absentCitation = Get-BaseIdentity $absent.PromptId $absent.Text
    Register-TimedRow $s.Root $absentCitation $absent.Text $s.Transcript $absent.PromptId $absent.PromptEvent '2026-12-12T12:00:00.0000000Z'
    $c25c = Invoke-TimedCheck -Root $s.Root -Citation $absentCitation
    Check ($c25c.Whole -ge 1) ("25c: a reservation at the same time as the tail's first record counts as older, and the whole file is read (whole-file reads: {0})" -f $c25c.Whole)

    # 25d. No time can be read from the tail: the whole file is read, as before.
    $s = New-LongScenario -NoTailRecord
    $absent = [pscustomobject]@{ PromptId = (New-PromptId); PromptEvent = (New-PromptEvent); Text = 'approved for plan' }
    $absentCitation = Get-BaseIdentity $absent.PromptId $absent.Text
    Register-TimedRow $s.Root $absentCitation $absent.Text $s.Transcript $absent.PromptId $absent.PromptEvent '2026-12-12T12:30:02.0000000Z'
    $c25d = Invoke-TimedCheck -Root $s.Root -Citation $absentCitation
    Check ($c25d.Whole -ge 1) ("25d: with no time readable in the tail the whole file is read as before (whole-file reads: {0})" -f $c25d.Whole)

    # 25e. A ledger row written at a turn's end carries the turn end's time, not the message's: a message from before the
    # tail, recorded by a turn end after the tail began, is still found.
    $s = New-LongScenario
    $missed = [pscustomobject]@{ Uuid = (New-Id); PromptId = (New-PromptId); Text = 'architecture: one service' }
    $text0 = [IO.File]::ReadAllText($s.Transcript, $utf8)
    $record = New-TypedRecord -Uuid $missed.Uuid -PromptId $missed.PromptId -Text $missed.Text
    $record['timestamp'] = '2026-12-12T08:00:00.000Z'
    [IO.File]::WriteAllText($s.Transcript, ((ConvertTo-Line $record) + "`n" + $text0), $utf8)
    $missedCitation = Get-MissedIdentity $missed.PromptId $missed.Text $missed.Uuid
    Register-TimedRow $s.Root $missedCitation $missed.Text $s.Transcript $missed.PromptId '' '2026-12-12T12:45:00.0000000Z' 'stop-transcript'
    $c25e = Invoke-TimedCheck -Root $s.Root -Citation $missedCitation
    Check ([bool]$c25e.Result.accepted -and $c25e.Source -ceq 'missed') ("25e: a message from before the tail whose row a turn end wrote later is still found (accepted {0}, reason '{1}', source '{2}')" -f $c25e.Result.accepted, $c25e.Result.reason, $c25e.Source)
    Check ($c25e.Whole -ge 1) ("25e: the whole file was read for it (whole-file reads: {0})" -f $c25e.Whole)

    # 25f. The tail holds the message but only through its reservation (the hook's output was lost): a part of the file
    # cannot accept that, so the whole file is read as before, and accepts it.
    $s = New-LongScenario
    $lost = [pscustomobject]@{ Uuid = (New-Id); PromptId = (New-PromptId); PromptEvent = (New-PromptEvent); Text = 'defer task T002 to beta47' }
    $lostCitation = Get-BaseIdentity $lost.PromptId $lost.Text
    Register-TimedRow $s.Root $lostCitation $lost.Text $s.Transcript $lost.PromptId $lost.PromptEvent '2026-12-12T12:30:02.0000000Z'
    Add-TimedRecord $s.Transcript $lost.Uuid $lost.PromptId $lost.Text '2026-12-12T12:30:00.000Z'
    $c25f = Invoke-TimedCheck -Root $s.Root -Citation $lostCitation
    Check ([bool]$c25f.Result.accepted -and $c25f.Source -ceq 'pending') ("25f: a message in the tail whose hook output was lost is still accepted (accepted {0}, reason '{1}', source '{2}')" -f $c25f.Result.accepted, $c25f.Result.reason, $c25f.Source)
    Check ($c25f.Whole -ge 1) ("25f: from the whole file, as before (whole-file reads: {0})" -f $c25f.Whole)

    # 25g. The rule never lets a record found through the message ID stand in for the cited message (feature 203 T020: the
    # exact cited message is looked for in the whole file first). Here the two times disagree, as no real conversation has
    # them: the approval lies before the tail and its row carries a time after the tail's first record. A later message
    # typed under the same prompt ID is in the tail. The whole file is read, and the approval is the turn.
    $s = New-LongScenario
    $late = [pscustomobject]@{ Uuid = (New-Id); PromptId = (New-PromptId); PromptEvent = (New-PromptEvent); Text = 'approved for tasks' }
    $lateCitation = Get-BaseIdentity $late.PromptId $late.Text
    $text0 = [IO.File]::ReadAllText($s.Transcript, $utf8)
    $record = New-TypedRecord -Uuid $late.Uuid -PromptId $late.PromptId -Text $late.Text
    $record['timestamp'] = '2026-12-12T08:00:00.000Z'
    $hook = New-HookRecord -Uuid (New-Id) -Parent $late.Uuid -PromptEvent $late.PromptEvent
    $hook['timestamp'] = '2026-12-12T08:00:01.000Z'
    [IO.File]::WriteAllText($s.Transcript, ((ConvertTo-Line $record) + "`n" + (ConvertTo-Line $hook) + "`n" + $text0), $utf8)
    Register-TimedRow $s.Root $lateCitation $late.Text $s.Transcript $late.PromptId $late.PromptEvent '2026-12-12T12:30:00.0000000Z'
    Add-TimedRecord $s.Transcript (New-Id) $late.PromptId 'and please keep the notes short' '2026-12-12T12:10:00.000Z'
    $c25g = Invoke-TimedCheck -Root $s.Root -Citation $lateCitation
    $text25g = if ($null -ne $c25g.Result.turn) { [string]$c25g.Result.turn.text } else { '' }
    Check ($text25g -ceq $late.Text -and [string]$c25g.Result.record_uuid -ceq $late.Uuid) ("25g: a later message under the same prompt ID in the tail does not stand in for the cited message (the turn's text: '{0}')" -f $text25g)
    Check ($c25g.Whole -ge 1) ("25g: the whole file was read for the cited message before a record found through the message ID was taken (whole-file reads: {0})" -f $c25g.Whole)

    # 25h. The limit of the rule, on the safe side: the same disagreeing times with nothing under the message's prompt ID in
    # the tail. The whole file is not read and the message is not found; nothing else is taken for it. In a real
    # conversation this needs the tail to begin in the seconds between the host's stamp on the message and the hook's
    # reservation of it; the line then waits, and is refused with the words that ask the human to type it again.
    $s = New-LongScenario
    $late = [pscustomobject]@{ Uuid = (New-Id); PromptId = (New-PromptId); PromptEvent = (New-PromptEvent); Text = 'approved for tasks' }
    $lateCitation = Get-BaseIdentity $late.PromptId $late.Text
    $text0 = [IO.File]::ReadAllText($s.Transcript, $utf8)
    $record = New-TypedRecord -Uuid $late.Uuid -PromptId $late.PromptId -Text $late.Text
    $record['timestamp'] = '2026-12-12T08:00:00.000Z'
    [IO.File]::WriteAllText($s.Transcript, ((ConvertTo-Line $record) + "`n" + $text0), $utf8)
    Register-TimedRow $s.Root $lateCitation $late.Text $s.Transcript $late.PromptId $late.PromptEvent '2026-12-12T12:30:00.0000000Z'
    $c25h = Invoke-TimedCheck -Root $s.Root -Citation $lateCitation
    Check (-not [bool]$c25h.Result.accepted -and [string]$c25h.Result.reason -ceq 'turn-not-found' -and $null -eq $c25h.Result.turn) ("25h: with nothing under its prompt ID in the tail the message is not found, and nothing is taken for it (accepted {0}, reason '{1}')" -f $c25h.Result.accepted, $c25h.Result.reason)
    Check ($c25h.Whole -eq 0) ("25h: the whole file is not read (whole-file reads: {0})" -f $c25h.Whole)

    # 25i to 25k. THE RULE APPLIES ONLY TO A ROW THE MESSAGE'S OWN PROMPT STEP WROTE: one of the prompt-step event names AND
    # a prompt event id on the row. The id is made in the hook run of the message being submitted, so only a row that
    # carries it is known to have been written in the message's own step. In each case the approval lies before the tail
    # and its first row carries a time after the tail's first record, as in 25h; here the whole file must be read.
    function New-LateRowScenario([string]$SourceEvent, [switch]$NoPromptEvent) {
        $s = New-LongScenario
        $m = [pscustomobject]@{ Uuid = (New-Id); PromptId = (New-PromptId); PromptEvent = (New-PromptEvent); Text = 'approved for tasks' }
        $citation = Get-BaseIdentity $m.PromptId $m.Text
        $text0 = [IO.File]::ReadAllText($s.Transcript, $utf8)
        $record = New-TypedRecord -Uuid $m.Uuid -PromptId $m.PromptId -Text $m.Text
        $record['timestamp'] = '2026-12-12T08:00:00.000Z'
        $head = (ConvertTo-Line $record) + "`n"
        if (-not $NoPromptEvent) {
            $hook = New-HookRecord -Uuid (New-Id) -Parent $m.Uuid -PromptEvent $m.PromptEvent
            $hook['timestamp'] = '2026-12-12T08:00:01.000Z'
            $head += (ConvertTo-Line $hook) + "`n"
        }
        [IO.File]::WriteAllText($s.Transcript, ($head + $text0), $utf8)
        $rowPromptEvent = if ($NoPromptEvent) { '' } else { $m.PromptEvent }
        Register-TimedRow $s.Root $citation $m.Text $s.Transcript $m.PromptId $rowPromptEvent '2026-12-12T12:30:00.0000000Z' $SourceEvent
        $check = Invoke-TimedCheck -Root $s.Root -Citation $citation
        return [pscustomobject]@{ Check = $check; Message = $m
            Found = ([bool]$check.Result.accepted -and [string]$check.Result.record_uuid -ceq $m.Uuid) }
    }
    # 25i. A first row with an event name nobody knows: not on the list, so the whole file is read.
    $c25i = New-LateRowScenario -SourceEvent 'SomeLaterEvent'
    Check ($c25i.Found -and $c25i.Check.Whole -ge 1) ("25i: a first row with an unknown event reads the whole file and the approval is found (accepted {0}, reason '{1}', whole-file reads: {2})" -f $c25i.Check.Result.accepted, $c25i.Check.Result.reason, $c25i.Check.Whole)
    # 25j. A row written later for an older message: a prompt-step event and no prompt event id (the boundary verdict capture
    # registers a verdict it read from a transcript entry under the event of the hook run that read it).
    $c25j = New-LateRowScenario -SourceEvent 'UserPromptSubmit' -NoPromptEvent
    Check ($c25j.Found -and $c25j.Check.Whole -ge 1) ("25j: a first row with a prompt-step event and no prompt event id reads the whole file and the approval is found (accepted {0}, reason '{1}', whole-file reads: {2})" -f $c25j.Check.Result.accepted, $c25j.Check.Result.reason, $c25j.Check.Whole)
    # 25k. A first row that carries the id and a turn-end event: not a prompt step's row, so the whole file is read.
    $c25k = New-LateRowScenario -SourceEvent 'Stop'
    Check ($c25k.Found -and $c25k.Check.Whole -ge 1) ("25k: a first row with the id and a turn-end event reads the whole file and the approval is found (accepted {0}, reason '{1}', whole-file reads: {2})" -f $c25k.Check.Result.accepted, $c25k.Check.Result.reason, $c25k.Check.Whole)

    # --- 26. 003 T027, the addition ruled on 2026-12-31: the landing does not look up the capture made in this same message
    # step. The host has not written that message yet, so the look-up can only cost. Another capture is looked up as before. ---
    $script:senderCalls = [System.Collections.Generic.List[string]]::new()
    $script:resolveSender = ${function:Resolve-SpecrewAuthorizationSender}
    function Resolve-SpecrewAuthorizationSender {
        param([Parameter(Mandatory)][string]$ProjectRoot, [AllowNull()][AllowEmptyString()][string]$TurnIdentity, [AllowNull()][AllowEmptyString()][string]$Purpose,
            [AllowNull()][AllowEmptyString()][string]$HostKind = 'claude', [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o')), [switch]$NoRecord)
        $script:senderCalls.Add([string]$TurnIdentity)
        & $script:resolveSender @PSBoundParameters
    }
    $root26 = New-Root
    $store26 = Join-Path $root26 '.specrew/authority/item-deferrals'
    [IO.Directory]::CreateDirectory($store26) | Out-Null
    $now26 = [DateTimeOffset]::UtcNow.ToString('o')
    $own = 'a' * 64; $other = 'b' * 64
    foreach ($capture in @(@{ Name = '1111111111111111.json'; Turn = $own }, @{ Name = '2222222222222222.json'; Turn = $other })) {
        $fact = [ordered]@{ schema_version = '1.0'; fact_type = 'item-deferral'; feature = '001-fixture'; iteration = '003'; item_kind = 'task'; item = 'T002'; destination = 'beta47'
            verdict_text = 'defer task T002 to beta47'; turn_identity = $capture.Turn; host_kind = 'claude'; session_id = 's'; observed_at = $now26 }
        [IO.File]::WriteAllText((Join-Path $store26 $capture.Name), ($fact | ConvertTo-Json -Compress), $utf8)
    }
    $outcomes26 = $null; $threw26 = ''
    try { $outcomes26 = @(Invoke-SpecrewItemDeferralLanding -ProjectRoot $root26 -NowUtc $now26 -JustCapturedTurnIdentity $own) } catch { $threw26 = $_.Exception.Message }
    Check ([string]::IsNullOrEmpty($threw26)) ("26: the landing takes the turn identity of the capture made in this step (it threw: {0})" -f $threw26)
    $ownOutcome = @(@($outcomes26) | Where-Object { $null -ne $_ -and [string]$_.fact -ceq '1111111111111111.json' })
    Check ($ownOutcome.Count -eq 1 -and [string]$ownOutcome[0].outcome -ceq 'pending') ("26: the capture made in this step is left waiting (outcome: {0})" -f $(if ($ownOutcome.Count -eq 1) { [string]$ownOutcome[0].outcome } else { 'none' }))
    Check (@($script:senderCalls | Where-Object { $_ -ceq $own }).Count -eq 0 -and [string]::IsNullOrEmpty($threw26)) ("26: it is not looked up in this step (look-ups for it: {0})" -f @($script:senderCalls | Where-Object { $_ -ceq $own }).Count)
    Check (@($script:senderCalls | Where-Object { $_ -ceq $other }).Count -eq 1) ("26: a capture of an earlier message is looked up as before (look-ups for it: {0})" -f @($script:senderCalls | Where-Object { $_ -ceq $other }).Count)
    Check ([IO.File]::Exists((Join-Path $store26 '1111111111111111.json')) -and -not [IO.File]::Exists((Join-Path $store26 'landings.jsonl'))) '26: nothing is landed or refused for either in this step (both waited: no record of theirs is in a conversation file)'
    Set-Item -Path function:Resolve-SpecrewAuthorizationSender -Value $script:resolveSender

    # --- 27. A message typed while a turn runs has no user record: its record is a queued_command attachment, and the hook's
    # output sits under that. With the output there it is found, in the tail, as typed by the human. (When the output was
    # lost it is not: found on 2026-12-31 in a 525 MB session, listed as a bug of its own.) ---
    $s = New-LongScenario
    $queued = [pscustomobject]@{ Uuid = (New-Id); RunningPromptId = (New-PromptId); PromptEvent = (New-PromptEvent); Text = 'defer task T002 to beta47' }
    $queuedCitation = Get-BaseIdentity $queued.RunningPromptId $queued.Text
    Register-TimedRow $s.Root $queuedCitation $queued.Text $s.Transcript $queued.RunningPromptId $queued.PromptEvent '2026-12-12T12:40:03.0000000Z'
    Add-Line $s.Transcript (ConvertTo-Line ([ordered]@{ type = 'attachment'; uuid = $queued.Uuid; parentUuid = (New-Id); sessionId = 's'; timestamp = '2026-12-12T12:40:00.000Z'
                attachment = [ordered]@{ type = 'queued_command'; prompt = $queued.Text; commandMode = 'prompt'; origin = [ordered]@{ kind = 'human' }; humanTurn = $true; timestamp = '2026-12-12T12:40:00.000Z' } }))
    Add-TimedHook $s.Transcript $queued.Uuid $queued.PromptEvent '2026-12-12T12:40:04.000Z'
    $c27 = Invoke-TimedCheck -Root $s.Root -Citation $queuedCitation
    Check ([bool]$c27.Result.accepted -and [string]$c27.Result.reason -ceq 'typed-by-human' -and $c27.Source -ceq 'bound') ("27: a message typed while a turn runs, with the hook's output under its record, is found as typed by the human (accepted {0}, reason '{1}', source '{2}')" -f $c27.Result.accepted, $c27.Result.reason, $c27.Source)
    Check ([string]$c27.Result.record_uuid -ceq $queued.Uuid) '27: the record it is found by is the queued message''s own'
    Check ($c27.Whole -eq 0) ("27: in the tail; the whole file was not read (whole-file reads: {0})" -f $c27.Whole)

    # --- 28. 003 T027: the stored proof's resolver version covers the code that decides whether the whole file is read. A
    # proof made by other code is never used, so a later change to that code must move the version. ---
    function Get-FreshResolverVersion {
        Remove-Variable -Name SpecrewCitedTurnProofResolverVersion -Scope Script -ErrorAction SilentlyContinue
        return [string](Get-SpecrewCitedTurnProofResolverVersion)
    }
    $version0 = Get-FreshResolverVersion
    foreach ($name in 'Test-SpecrewCitedMessageMayPrecedeTail', 'ConvertTo-SpecrewAuthorityInstant') {
        $kept = (Get-Item -LiteralPath ('function:' + $name)).ScriptBlock
        Set-Item -Path ('function:' + $name) -Value ([scriptblock]::Create($kept.ToString() + "`n# changed"))
        $version1 = Get-FreshResolverVersion
        Set-Item -Path ('function:' + $name) -Value $kept
        Check ($version1 -cne $version0) ("28: a change to {0} moves the stored proof's resolver version" -f $name)
    }
    Check ((Get-FreshResolverVersion) -ceq $version0) '28: with the functions put back the version is the first one again'

    # --- 29. 003 T027, THE GUARD THE RULE RESTS ON: a prompt event id reaches the turn ledger only from the prompt step's own
    # reservation of the message being submitted. Read from the product's code, not run: if someone copies the id into a
    # row written at another time, the rule of case 25 would trust that row's time, and this case must go red first.
    # WHAT IT CANNOT SEE: a row appended to the ledger by code that names neither the ledger's path function nor the
    # file. Such code is outside every list below and would pass unnoticed. ---
    $ledgerWords = 'Register-SpecrewExhaustedTurn', 'Invoke-SpecrewTypedAuthorityCapture', 'exhausted-turns.jsonl', 'Get-SpecrewExhaustedTurnLedgerPath'
    $productFiles = @(Get-ChildItem -Path (Join-Path $ModuleRoot 'scripts'), (Join-Path $ModuleRoot 'extensions'), (Join-Path $ModuleRoot 'hosts') -Recurse -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Extension -in '.ps1', '.psm1' }) + @(Get-Item -LiteralPath (Join-Path $ModuleRoot 'Specrew.psm1') -ErrorAction SilentlyContinue)
    $registerCalls = [System.Collections.Generic.List[object]]::new()
    $captureCalls = [System.Collections.Generic.List[object]]::new()
    $ledgerWriters = [System.Collections.Generic.List[string]]::new()
    $idWriters = [System.Collections.Generic.List[string]]::new()
    foreach ($file in $productFiles) {
        $text = [IO.File]::ReadAllText($file.FullName)
        if (-not @($ledgerWords | Where-Object { $text.Contains($_) }).Count) { continue }
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($text, [ref]$null, [ref]$null)
        foreach ($fn in @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))) {
            $body = $fn.Extent.Text
            if ($body -notmatch 'Get-SpecrewExhaustedTurnLedgerPath|exhausted-turns\.jsonl') { continue }
            if ($body -match 'Add-Content|AppendAllText|WriteAllText|WriteAllLines|Set-Content|Out-File') { $ledgerWriters.Add($fn.Name) }
            if ($body -match 'NotePropertyName\s+prompt_event|prompt_event\s*=') { $idWriters.Add($fn.Name) }
        }
        foreach ($cmd in @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true))) {
            $name = $cmd.GetCommandName()
            if ($name -cnotin 'Register-SpecrewExhaustedTurn', 'Invoke-SpecrewTypedAuthorityCapture') { continue }
            $owner = $cmd.Parent
            while ($null -ne $owner -and $owner -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $owner = $owner.Parent }
            $elements = @($cmd.CommandElements)
            $arguments = @{}
            for ($e = 0; $e -lt $elements.Count; $e++) {
                if ($elements[$e] -is [System.Management.Automation.Language.CommandParameterAst]) {
                    $arguments[[string]$elements[$e].ParameterName] = if ($e + 1 -lt $elements.Count) { [string]$elements[$e + 1].Extent.Text } else { '' }
                }
            }
            $call = [pscustomobject]@{ Function = $(if ($null -ne $owner) { [string]$owner.Name } else { '' }); Arguments = $arguments
                Splatted = [bool](@($elements | Where-Object { $_ -is [System.Management.Automation.Language.VariableExpressionAst] -and $_.Splatted }).Count) }
            if ($name -ceq 'Register-SpecrewExhaustedTurn') { $registerCalls.Add($call) } else { $captureCalls.Add($call) }
        }
    }
    $knownWriters = 'Add-SpecrewLegacyAuthorizationAcceptance', 'Register-SpecrewExhaustedTurn', 'Resolve-SpecrewAuthorizationSender', 'Write-SpecrewAuthorityLedgerDamageObservation', 'Write-SpecrewCrossChannelMintObservation'
    Check ($registerCalls.Count -ge 5 -and $captureCalls.Count -ge 2) ("29: the product's calls were read (the ledger writer {0}, the capture {1})" -f $registerCalls.Count, $captureCalls.Count)
    Check ((@($ledgerWriters | Sort-Object -Unique) -join ',') -ceq ($knownWriters -join ',')) ("29: the functions that name the turn ledger and write a file are the known ones; a new one is read before it joins this list (found: {0})" -f (@($ledgerWriters | Sort-Object -Unique) -join ', '))
    Check ((@($idWriters | Sort-Object -Unique) -join ',') -ceq 'Register-SpecrewExhaustedTurn') ("29: of the functions that name the turn ledger only its one row writer writes a prompt_event field (found: {0})" -f (@($idWriters | Sort-Object -Unique) -join ', '))
    Check (@(@($registerCalls) + @($captureCalls) | Where-Object { $_.Splatted }).Count -eq 0) '29: no product call of the ledger writer or of the capture passes its arguments in a way this case cannot read'
    $withId = @($registerCalls | Where-Object { $_.Arguments.ContainsKey('PromptEvent') })
    Check ($withId.Count -eq 2 -and @($withId | Where-Object { $_.Function -cne 'Invoke-SpecrewTypedAuthorityCapture' -or $_.Arguments['PromptEvent'] -cne '$PromptEvent' }).Count -eq 0) ("29: the ledger writer is handed a prompt event id only by the typed-authority capture, its reservation and its row of what minted, and only the id the capture was itself given (calls with the id: {0}, in: {1})" -f $withId.Count, (@($withId | ForEach-Object { $_.Function } | Sort-Object -Unique) -join ', '))
    $captureWithId = @($captureCalls | Where-Object { $_.Arguments.ContainsKey('PromptEvent') })
    Check ($captureWithId.Count -eq 1 -and $captureWithId[0].Arguments['TurnPosition'] -ceq "'prompt-entry'" -and $captureWithId[0].Arguments['PromptEvent'] -ceq '$PromptEvent') ("29: the capture is handed a prompt event id by one call only, the prompt step's (calls with the id: {0})" -f $captureWithId.Count)
    # --- 24b. 003 T025 (FR-105): THE LINE RULE. A line cancels a proof only when the full reader could take a hook's record
    # from it. Claude Code writes lines that repeat a message's hook text (the request it sends, a reply or a tool result
    # that quotes it), and the proof was refused for every one of them, so no proof held in a real session. Four rows that
    # must hold (the proof is used, the conversation file is not read), and two that must go on cancelling it. ---
    $citedMarker = { param($s) '<!-- specrew-prompt-event: ' + [string]$s.Cited.PromptEvent + ' -->' }
    $requestLine = { param($s) ConvertTo-Line ([ordered]@{ type = 'api-request-blob'; sessionId = 's'; hash = (New-Id); message = [ordered]@{ role = 'user'; content = @([ordered]@{ type = 'text'; text = (& $citedMarker $s) }) } }) }
    $heldRows = @(
        @{ Name = 'a later line of a kind no reader takes a hook record from repeats the hook text'; Add = { param($s) Add-Line $s.Transcript (& $requestLine $s) } }
        @{ Name = 'a later assistant record quotes the hook text'; Add = { param($s) Add-Line $s.Transcript (ConvertTo-Line (New-AssistantRecord -Parent (New-Id) -Text ('the hook printed ' + (& $citedMarker $s)))) } }
        @{ Name = 'a later tool result quotes the hook text'; Add = {
                param($s) Add-Line $s.Transcript (ConvertTo-Line ([ordered]@{ type = 'user'; uuid = (New-Id); parentUuid = (New-Id); sessionId = 's'; timestamp = '2026-12-12T10:00:02.000Z'
                            message = [ordered]@{ role = 'user'; content = @([ordered]@{ type = 'tool_result'; tool_use_id = 'toolu_1'; content = ('the file holds ' + (& $citedMarker $s)) }) } })) } }
    )
    foreach ($heldRow in $heldRows) {
        $s = New-BoundScenario -Text 'approved, the agenda is right'
        $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
        Check (@(Get-ProofRows -Root $s.Root -Citation $s.Citation).Count -ge 1) ('24b {0}: a proof row was kept before the line was added' -f $heldRow.Name)
        & $heldRow.Add $s
        $c24b = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label ('24b ' + $heldRow.Name)
        Check ($c24b.Reads -eq 0) ('24b {0}: the proof still holds and no transcript window is read (read {1})' -f $heldRow.Name, $c24b.Reads)
    }
    # The order a real session has: the host writes the request, with the hook text in it, before any check runs.
    $s = New-BoundScenario -Text 'approved, the agenda is right'
    Add-Line $s.Transcript (& $requestLine $s)
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
    Check (@(Get-ProofRows -Root $s.Root -Citation $s.Citation).Count -ge 1) '24b the request line is there before the first check: a proof row is kept all the same'
    $c24b = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label '24b the request line is there before the first check'
    Check ($c24b.Reads -eq 0) ('24b the request line is there before the first check: the next check reads no transcript window (read {0})' -f $c24b.Reads)
    $cancelRows = @(
        @{ Name = 'a line that cannot be parsed holds the prompt event'; Add = { param($s) Add-Line $s.Transcript ('{"type":"attachment","attachment":{"type":"hook_additional_context","content":["' + (& $citedMarker $s) + '"') } }
        @{ Name = 'a hook record that sits under no record of the message carries the prompt event'; Add = { param($s) Add-Line $s.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent (New-Id) -PromptEvent $s.Cited.PromptEvent)) } }
    )
    foreach ($cancelRow in $cancelRows) {
        $s = New-BoundScenario -Text 'approved, the agenda is right'
        $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Citation
        & $cancelRow.Add $s
        $c24b = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label ('24b ' + $cancelRow.Name)
        Check ($c24b.Reads -gt 0) ('24b {0}: the proof is cancelled and the conversation file is read (read {1})' -f $cancelRow.Name, $c24b.Reads)
    }

    # --- 30. 003 T025, THE PROPERTY ON THE SHAPES THE PROOF AND THE FULL READER READ DIFFERENTLY (the reviewer session's
    # ruling of 2027-01-01, after the reading of every reader of a conversation file). The property: a proof's answer equals
    # the whole-file full reader's answer, or the proof is refused. Seven shapes were found by reading the proof's chain scan
    # beside the full reader; each is one generated fixture here, cited by the message's act identity and by its record
    # ('entry:<uuid>'), with a proof row written by hand against the bytes. Where the proof took MORE than the full reader
    # (D1 to D4) it must refuse. Where it takes LESS (D5, D6) the ordinary fixture is refused already; the second fixture
    # of each, whose ledger row names another session, is refused too. The third, whose ledger row is also under a key
    # that is not the record's own, is where the proof answered 'not recorded by the hook' for a record the full reader
    # binds: built to see whether "takes less" could ever be a different answer, and it could, so D5 and D6 refuse as
    # well (the reviewer session's second ruling of that day). None of the shapes was found in three real conversation
    # files (counted on 2027-01-01). D7's reference is the whole file: the look-up's own tail window reads that shape
    # differently from the whole file with or without a proof, so the look-up is not compared there. The last two
    # fixtures are no difference in reading: a prompt event that is also an id the proof pins wherever its bytes occur
    # (a chain uuid, the message ID) is pinned by the line rule only where a hook output holds it, so it gets no proof. ---
    $shapes = @(
        @{ Name = 'D1 the hook record''s line holds the text of an assistant record'; Build = {
                param($c) Add-ShapeTyped $c
                $hook = New-HookRecord -Uuid (New-Id) -Parent $c.Uuid -PromptEvent $c.PromptEvent; $hook['relay'] = [ordered]@{ type = 'assistant'; uuid = 'x' }
                Add-Line $c.Transcript (ConvertTo-Line $hook) } }
        @{ Name = 'D1 a middle attachment''s line holds the text of an assistant record'; Build = {
                param($c) Add-ShapeTyped $c; $mid = New-Id
                Add-ShapeAttachment $c $mid $c.Uuid -HoldsAssistantLiteral
                Add-Line $c.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $mid -PromptEvent $c.PromptEvent)) } }
        @{ Name = 'D2 the hook record lies 33 attachments below the message'; Build = {
                param($c) Add-ShapeTyped $c; $parent = $c.Uuid
                foreach ($n in 1..33) { $next = New-Id; Add-ShapeAttachment $c $next $parent; $parent = $next }
                Add-Line $c.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $parent -PromptEvent $c.PromptEvent)) } }
        @{ Name = 'D2 the hook record lies 32 attachments below the message (the full reader''s limit)'; Build = {
                param($c) Add-ShapeTyped $c; $parent = $c.Uuid
                foreach ($n in 1..32) { $next = New-Id; Add-ShapeAttachment $c $next $parent; $parent = $next }
                Add-Line $c.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $parent -PromptEvent $c.PromptEvent)) } }
        @{ Name = 'D3 an attachment uuid is written twice, under the message and under a later one'; Build = {
                param($c) Add-ShapeTyped $c; $mid = New-Id; $later = New-Id
                Add-ShapeAttachment $c $mid $c.Uuid
                Add-Line $c.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $mid -PromptEvent $c.PromptEvent))
                Add-Line $c.Transcript (ConvertTo-Line (New-TypedRecord -Uuid $later -PromptId (New-PromptId) -Text 'no, change the agenda'))
                Add-ShapeAttachment $c $mid $later } }
        @{ Name = 'D4 an attachment uuid is also the uuid of a later typed record'; Build = {
                param($c) Add-ShapeTyped $c; $mid = New-Id
                Add-ShapeAttachment $c $mid $c.Uuid
                Add-Line $c.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $mid -PromptEvent $c.PromptEvent))
                Add-Line $c.Transcript (ConvertTo-Line (New-TypedRecord -Uuid $mid -PromptId (New-PromptId) -Text 'no, change the agenda')) } }
        @{ Name = 'D4 an attachment uuid is also the uuid of a later queued message'; Build = {
                param($c) Add-ShapeTyped $c; $mid = New-Id
                Add-ShapeAttachment $c $mid $c.Uuid
                Add-Line $c.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $mid -PromptEvent $c.PromptEvent))
                Add-Line $c.Transcript (ConvertTo-Line ([ordered]@{ type = 'attachment'; uuid = $mid; parentUuid = ''; sessionId = 's'; timestamp = '2026-12-12T11:00:00.000Z'
                            attachment = [ordered]@{ type = 'queued_command'; prompt = 'no, change the agenda'; commandMode = 'prompt'; humanTurn = $true; origin = [ordered]@{ kind = 'human' } } })) } }
        @{ Name = 'D5 the hook record has no uuid'; Build = {
                param($c) Add-ShapeTyped $c
                $hook = New-HookRecord -Uuid 'x' -Parent $c.Uuid -PromptEvent $c.PromptEvent; $hook.Remove('uuid')
                Add-Line $c.Transcript (ConvertTo-Line $hook) } }
        @{ Name = 'D5 the hook record has no uuid, and the ledger row names another session'; RowSession = 's2'; Build = {
                param($c) Add-ShapeTyped $c
                $hook = New-HookRecord -Uuid 'x' -Parent $c.Uuid -PromptEvent $c.PromptEvent; $hook.Remove('uuid')
                Add-Line $c.Transcript (ConvertTo-Line $hook) } }
        @{ Name = 'D6 the hook record is written before its parent attachment and names the message in another field'; Build = {
                param($c) Add-ShapeTyped $c; $mid = New-Id
                $hook = New-HookRecord -Uuid (New-Id) -Parent $mid -PromptEvent $c.PromptEvent; $hook['ref'] = $c.Uuid
                Add-Line $c.Transcript (ConvertTo-Line $hook)
                Add-ShapeAttachment $c $mid $c.Uuid } }
        @{ Name = 'D6 the same, and the ledger row names another session'; RowSession = 's2'; Build = {
                param($c) Add-ShapeTyped $c; $mid = New-Id
                $hook = New-HookRecord -Uuid (New-Id) -Parent $mid -PromptEvent $c.PromptEvent; $hook['ref'] = $c.Uuid
                Add-Line $c.Transcript (ConvertTo-Line $hook)
                Add-ShapeAttachment $c $mid $c.Uuid } }
        @{ Name = 'D5 the hook record has no uuid, and the ledger row is under another key and names another session'; RowSession = 's2'; OtherKey = $true; Build = {
                param($c) Add-ShapeTyped $c
                $hook = New-HookRecord -Uuid 'x' -Parent $c.Uuid -PromptEvent $c.PromptEvent; $hook.Remove('uuid')
                Add-Line $c.Transcript (ConvertTo-Line $hook) } }
        @{ Name = 'D6 the hook record is written before its parent attachment, and the ledger row is under another key and names another session'; RowSession = 's2'; OtherKey = $true; Build = {
                param($c) Add-ShapeTyped $c; $mid = New-Id
                $hook = New-HookRecord -Uuid (New-Id) -Parent $mid -PromptEvent $c.PromptEvent; $hook['ref'] = $c.Uuid
                Add-Line $c.Transcript (ConvertTo-Line $hook)
                Add-ShapeAttachment $c $mid $c.Uuid } }
        @{ Name = 'a prompt event that is also the uuid of its own hook record'; MustRefuse = $true; Build = {
                param($c) Add-ShapeTyped $c
                Add-Line $c.Transcript (ConvertTo-Line (New-HookRecord -Uuid $c.PromptEvent -Parent $c.Uuid -PromptEvent $c.PromptEvent)) } }
        @{ Name = 'a prompt event that is also the message ID'; MustRefuse = $true; Build = {
                param($c) $c.PromptId = $c.PromptEvent; Add-ShapeTyped $c
                Add-Line $c.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $c.Uuid -PromptEvent $c.PromptEvent)) } }
        @{ Name = 'D7 the hook record lies more than the tail window before its message'; WholeFileOnly = $true; Build = {
                param($c) Add-Line $c.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $c.Uuid -PromptEvent $c.PromptEvent))
                $filler = [Text.StringBuilder]::new()
                foreach ($n in 1..2300) { [void]$filler.Append((ConvertTo-Line (New-AssistantRecord -Parent (New-Id) -Text ('x' * 900)))).Append("`n") }
                [IO.File]::AppendAllText($c.Transcript, $filler.ToString(), $utf8)
                Add-ShapeTyped $c } }
    )
    foreach ($shape in $shapes) {
        $rowSession = if ($shape.ContainsKey('RowSession')) { [string]$shape.RowSession } else { 's' }
        $s = New-ShapeScenario -Build $shape.Build -RowSession $rowSession -RowUnderAnotherKey:($shape.ContainsKey('OtherKey'))
        $byIdentity = Test-ProofAgainstWholeFile -Scenario $s -Citation $s.Citation
        Check ($byIdentity.Refused -or $byIdentity.Proof -ceq $byIdentity.Full) ('30 {0}, cited by its act identity: the proof is refused or answers as the whole-file reader (proof {1}: {2}; reader: {3})' -f $shape.Name, $byIdentity.How, $byIdentity.Proof, $byIdentity.Full)
        if (-not $shape.ContainsKey('WholeFileOnly')) {
            # The hand-written row for the act identity is still in place: what the look-up's callers get with it and without.
            $null = Compare-WithToday -Root $s.Root -Citation $s.Citation -Label ('30 ' + $shape.Name + ', through the sender look-up')
        }
        $byRecord = Test-ProofAgainstWholeFile -Scenario $s -Citation ('entry:' + $s.Uuid)
        Check ($byRecord.Refused -or $byRecord.Proof -ceq $byRecord.Full) ('30 {0}, cited by its record: the proof is refused or answers as the whole-file reader (proof {1}: {2}; reader: {3})' -f $shape.Name, $byRecord.How, $byRecord.Proof, $byRecord.Full)
        if ($shape.ContainsKey('MustRefuse')) {
            Check ($byIdentity.Refused -and $byRecord.Refused) ('30 {0}: no proof is made for it under either citation (by its act identity {1}; by its record {2})' -f $shape.Name, $byIdentity.How, $byRecord.How)
        }
    }

    # --- 31. 003 T025 (FR-106): within one process the conversation file is read, turned to text and scanned for escaped
    # characters once, however many proofs are checked; and the object is used only while the file's length and write time
    # are unchanged. Two typed answers in one conversation file, each with its proof. ---
    function New-TwoAnswerScenario {
        $root = New-Root
        $transcript = Join-Path $root 'session-a.jsonl'
        [IO.File]::WriteAllText($transcript, '', $utf8)
        $null = Add-TypedTurn -Root $root -Transcript $transcript -Text 'start the workshop'
        $first = Add-TypedTurn -Root $root -Transcript $transcript -Text 'approved, the agenda is right'
        $second = Add-TypedTurn -Root $root -Transcript $transcript -Text 'yes, one service'
        $null = Add-TypedTurn -Root $root -Transcript $transcript -Text 'continue'
        $scenario = [pscustomobject]@{ Root = $root; Transcript = $transcript; First = $first; Second = $second }
        # Each answer's proof, kept by a process of its own.
        $null = Invoke-SenderCheck -Root $root -Citation $first.Base
        $null = Invoke-SenderCheck -Root $root -Citation $second.Base
        return $scenario
    }
    function Invoke-SenderCheckSameProcess([string]$Root, [string]$Citation) {
        # No reset: what the process has kept so far is used.
        $before = $script:windowReads
        $r = Resolve-SpecrewAuthorizationSender -ProjectRoot $Root -TurnIdentity $Citation -Purpose 'workshop answer' -HostKind 'claude'
        return [pscustomobject]@{ Result = $r; Reads = ($script:windowReads - $before) }
    }
    function Get-TodayOutcome([string]$Root, [string]$Citation) {
        # A new process on the full path: the proof file held aside, and put back as it was.
        $proof = Get-ProofPath $Root
        $held = $proof + '.held'
        $hadProof = [IO.File]::Exists($proof)
        if ($hadProof) { [IO.File]::Move($proof, $held) }
        $today = Invoke-SenderCheck -Root $Root -Citation $Citation
        if ([IO.File]::Exists($proof)) { [IO.File]::Delete($proof) }
        if ($hadProof) { [IO.File]::Move($held, $proof) }
        return (Format-Outcome $today)
    }

    $s = New-TwoAnswerScenario
    Check (@(Get-ProofRows -Root $s.Root -Citation $s.First.Base).Count -ge 1 -and @(Get-ProofRows -Root $s.Root -Citation $s.Second.Base).Count -ge 1) '31: both answers have a proof row before the process under test starts'
    Reset-ProcessMemo
    $script:countedTextLength = [long]([IO.FileInfo]::new($s.Transcript)).Length
    $script:escapeScans = 0
    $one = Invoke-SenderCheckSameProcess -Root $s.Root -Citation $s.First.Base
    $scansForOne = $script:escapeScans
    # Nobody else can open the conversation file while the second answer is checked.
    $lock = [IO.File]::Open($s.Transcript, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::None)
    try { $two = Invoke-SenderCheckSameProcess -Root $s.Root -Citation $s.Second.Base } finally { $lock.Dispose() }
    $scansForBoth = $script:escapeScans
    $script:countedTextLength = [long]-1
    Check ([bool]$one.Result.accepted -and $one.Reads -eq 0) ('31: the first answer is accepted through its proof (accepted {0}, windows read {1})' -f [bool]$one.Result.accepted, $one.Reads)
    Check ([bool]$two.Result.accepted -and $two.Reads -eq 0) ('31: the second answer of the same process is accepted through its proof while the conversation file cannot be opened: it was read once (accepted {0}, reason {1}, windows read {2})' -f [bool]$two.Result.accepted, [string]$two.Result.reason, $two.Reads)
    Check ($scansForBoth -le 1) ('31: the conversation file is scanned for escaped characters at most once for both answers (scans counted: {0} for the first answer, {1} for both)' -f $scansForOne, $scansForBoth)

    # The object is not used for a file that grew: a newer copy of the second answer's record, with other text, is seen.
    $s = New-TwoAnswerScenario
    Reset-ProcessMemo
    $null = Invoke-SenderCheckSameProcess -Root $s.Root -Citation $s.First.Base
    Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid $s.Second.Uuid -PromptId $s.Second.PromptId -Text 'no, two services'))
    $grown = Format-Outcome (Invoke-SenderCheckSameProcess -Root $s.Root -Citation $s.Second.Base)
    $grownToday = Get-TodayOutcome -Root $s.Root -Citation $s.Second.Base
    Check ($grown -ceq $grownToday -and $grown.Contains('no, two services')) ('31: a line added between two checks of one process is read: the same outcome as a new process on the full path (same process: {0}; new process: {1})' -f $grown, $grownToday)

    # Nor for a file rewritten in place with the same length: the second answer's text changed where it stands.
    $s = New-TwoAnswerScenario
    Reset-ProcessMemo
    $null = Invoke-SenderCheckSameProcess -Root $s.Root -Citation $s.First.Base
    $at = Find-ByteOffset -Path $s.Transcript -Ascii 'yes, one service'
    Set-FileBytesAt -Path $s.Transcript -Offset $at -Bytes ([Text.Encoding]::ASCII.GetBytes('YES'))
    $rewritten = Format-Outcome (Invoke-SenderCheckSameProcess -Root $s.Root -Citation $s.Second.Base)
    $rewrittenToday = Get-TodayOutcome -Root $s.Root -Citation $s.Second.Base
    Check ($rewritten -ceq $rewrittenToday) ('31: a rewrite in place between two checks of one process is read: the same outcome as a new process on the full path (same process: {0}; new process: {1})' -f $rewritten, $rewrittenToday)

    # --- 32. 003 T026 (FR-107): the walk over the lines of a whole conversation file pays for no bookkeeping that no
    # decision reads. Three pieces. What makes an entry is not touched, and every answer stays as it is. ---
    function Read-Whole([string]$Root, [string]$Transcript, [string]$Citation, [string]$MessageIdentity = '') {
        return (Read-SpecrewCitedTypedTurn -ProjectRoot $Root -HostKind 'claude' -TurnIdentity $Citation -TranscriptPath $Transcript -MessageIdentity $MessageIdentity `
                -MaxLines 100000000 -MaxBytes 4194304)
    }
    function Format-Read($Read) {
        $t = $Read.Turn
        if ($null -eq $t) { return ('none|' + [string]$Read.Reason) }
        $get = { param($n) if ($t.PSObject.Properties[$n]) { [string]$t.$n } else { '' } }
        return ('{0}|{1}|{2}|{3}|{4}' -f (& $get 'record_uuid'), (& $get 'act_identity'), (& $get 'act_identity_source'), (& $get 'message_id'), (& $get 'text'))
    }
    function New-SixAnswerScenario {
        $root = New-Root
        $transcript = Join-Path $root 'session-a.jsonl'
        [IO.File]::WriteAllText($transcript, '', $utf8)
        $turns = foreach ($text in @('start the workshop', 'approved, the agenda is right', 'yes, one service', 'no, two services', 'defer it', 'continue')) {
            Add-TypedTurn -Root $root -Transcript $transcript -Text $text
        }
        return [pscustomobject]@{ Root = $root; Transcript = $transcript; Turns = @($turns) }
    }

    # 32a. THE ENTRIES OF A PARSED WINDOW ARE KEPT ONCE PER WINDOW, HOST AND IDENTITY KIND. The memo keyed by a record's
    # whole line forgets everything when it is full, which on a file larger than its limit is in the middle of every
    # walk: each answer of a turn end then built the entry of every user record of the file again (measured on a built
    # file of 75 MB: about 2000 entries and 2.9 s for every answer after the first). Here the memo is brought to the
    # point where the walk's second entry empties it, as the 64 millionth character of a large file does.
    $script:templateBuilds = 0
    $script:buildTemplate = ${function:New-SpecrewCitedTurnEntryTemplate}
    $s = New-SixAnswerScenario
    Reset-ProcessMemo
    $plain = Format-Read (Read-Whole $s.Root $s.Transcript $s.Turns[2].Base)
    function New-SpecrewCitedTurnEntryTemplate {
        param([Parameter(Mandatory)]$Object, [AllowEmptyString()][string]$EntryType, [AllowEmptyString()][string]$Uuid,
            [AllowEmptyString()][string]$HostKey, [AllowEmptyString()][string]$IdentityKind, [AllowEmptyString()][string]$CodexTurnId)
        $script:templateBuilds++
        & $script:buildTemplate @PSBoundParameters
    }
    try {
        $firstUserLine = [string]@([IO.File]::ReadAllLines($s.Transcript) | Where-Object { $_.Contains('"type":"user"') })[0]
        Reset-ProcessMemo
        $script:SpecrewCitedTurnEntryMemoChars = [long]67108864 - $firstUserLine.Length - 64
        $script:SpecrewCitedTurnLineParseMemoChars = [long]67108864 - $firstUserLine.Length - 64
        $first = Read-Whole $s.Root $s.Transcript $s.Turns[2].Base
        $buildsFirst = $script:templateBuilds
        Check ((Format-Read $first) -ceq $plain -and $plain.StartsWith($s.Turns[2].Uuid + '|') -and $buildsFirst -eq 6) ('32a: the counted reader answers as the uncounted one, and the first read builds the six entries (same answer {0}; entries built {1})' -f ((Format-Read $first) -ceq $plain), $buildsFirst)
        $second = Read-Whole $s.Root $s.Transcript $s.Turns[4].Base
        $buildsSecond = $script:templateBuilds - $buildsFirst
        Check ((Format-Read $second).StartsWith($s.Turns[4].Uuid + '|') -and $buildsSecond -eq 0) ('32a: a second answer read from the same window builds no entry again (entries built for it: {0})' -f $buildsSecond)
        $again = Read-Whole $s.Root $s.Transcript $s.Turns[2].Base
        Check ((Format-Read $again) -ceq $plain -and -not [object]::ReferenceEquals($again.Turn, $first.Turn)) ('32a: each read makes its own turn object, with the same answer (same answer {0}; the same object {1})' -f ((Format-Read $again) -ceq $plain), [object]::ReferenceEquals($again.Turn, $first.Turn))
        # What is kept is kept for one window, host and identity kind: another identity kind, and a file with one line more,
        # answer as a new process does.
        $standIn = Format-Read (Read-Whole $s.Root $s.Transcript $s.Turns[2].Base 'stand-in')
        $added = Add-TypedTurn -Root $s.Root -Transcript $s.Transcript -Text 'one more answer'
        $grown = Format-Read (Read-Whole $s.Root $s.Transcript $added.Base)
        $oldAfterGrowth = Format-Read (Read-Whole $s.Root $s.Transcript $s.Turns[2].Base)
        Reset-ProcessMemo
        $grownNew = Format-Read (Read-Whole $s.Root $s.Transcript $added.Base)
        $standInNew = Format-Read (Read-Whole $s.Root $s.Transcript $s.Turns[2].Base 'stand-in')
        Check ($standIn -ceq $standInNew -and -not $standIn.StartsWith('none|')) ('32a: another identity kind on the same window answers as a new process does (same process: {0}; new process: {1})' -f $standIn, $standInNew)
        Check ($grown -ceq $grownNew -and $grown.StartsWith($added.Uuid + '|') -and $oldAfterGrowth -ceq $plain) ('32a: a line added between two reads of one process is read: the new message is found as a new process finds it, and the older answer is unchanged (same process: {0}; new process: {1})' -f $grown, $grownNew)
    }
    finally { Set-Item -Path function:New-SpecrewCitedTurnEntryTemplate -Value $script:buildTemplate }

    # 32b. NO MEMO IS KEYED BY A WHOLE LINE FOR A WINDOW LARGER THAN THE MEMO'S LIMIT. Such a memo is emptied while the
    # window is walked, so it saves nothing there and still hashes every line of the file twice. The limit is lowered
    # under this file's size; the window is then walked with no whole-line key, and answers as it did.
    $s = New-SixAnswerScenario
    Reset-ProcessMemo
    $within = Format-Read (Read-Whole $s.Root $s.Transcript $s.Turns[3].Base)
    $keysWithin = $script:SpecrewCitedTurnLineParseMemo.Count + $script:SpecrewCitedTurnEntryMemo.Count
    Check ($within.StartsWith($s.Turns[3].Uuid + '|') -and $keysWithin -gt 0) ('32b: a window within the limit keeps its lines in the two memos, as before (keys held: {0})' -f $keysWithin)
    $limitVariable = Get-Variable -Name SpecrewCitedTurnLineKeyLimit -Scope Script -ErrorAction SilentlyContinue
    $limitBefore = if ($null -ne $limitVariable) { [long]$limitVariable.Value } else { [long]67108864 }
    try {
        Reset-ProcessMemo
        $script:SpecrewCitedTurnLineKeyLimit = [long]256
        $large = Format-Read (Read-Whole $s.Root $s.Transcript $s.Turns[3].Base)
        $largeOther = Format-Read (Read-Whole $s.Root $s.Transcript $s.Turns[1].Base)
        $keysLarge = $script:SpecrewCitedTurnLineParseMemo.Count + $script:SpecrewCitedTurnEntryMemo.Count
        Check ($keysLarge -eq 0) ('32b: a window larger than the limit is walked with no whole-line key (keys held after two answers: {0})' -f $keysLarge)
        Check ($large -ceq $within -and $largeOther.StartsWith($s.Turns[1].Uuid + '|')) ('32b: and it answers as the window within the limit does (larger: {0}; within: {1})' -f $large, $within)
    }
    finally { $script:SpecrewCitedTurnLineKeyLimit = $limitBefore; Reset-ProcessMemo }

    # 32c. THE BLANK-LINE CHECK IS MADE BY THE LINE'S OWN METHODS. A static method asked once for every line of the file
    # costs PowerShell about five times what the line's own length and Trim cost (200000 lines: 1.2 s against 0.24 s).
    $staticBlankChecks = @($script:readWindow.Ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and $node.Static -and
                ([string]$node.Member.Extent.Text) -ceq 'IsNullOrWhiteSpace' }, $true)).Count
    Check ($staticBlankChecks -eq 0) ('32c: the walk over a window''s lines asks no static method whether a line is blank (static IsNullOrWhiteSpace calls in the window reader: {0})' -f $staticBlankChecks)
    $s = New-SixAnswerScenario
    $fileLines = [IO.File]::ReadAllLines($s.Transcript)
    $withBlanks = [Text.StringBuilder]::new()
    foreach ($fileLine in $fileLines) { [void]$withBlanks.Append($fileLine).Append("`n").Append("`n").Append("   `n").Append("`t`n").Append([string][char]0x00A0).Append("`n") }
    [IO.File]::WriteAllText($s.Transcript, $withBlanks.ToString(), $utf8)
    Reset-ProcessMemo
    $blankWindow = & $script:readWindow -TranscriptPath $s.Transcript -MaxLines 100000000 -MaxBytes 4194304
    $expectedRecords = @($fileLines | Where-Object { -not $_.Contains('"type":"assistant","uuid":"') }).Count
    Check (@($blankWindow.Records).Count -eq $expectedRecords -and @($blankWindow.Lines).Count -eq $expectedRecords -and $expectedRecords -eq 12) ('32c: empty lines and lines of spaces, a tab or a no-break space are passed over as before (records read: {0}; lines that are no assistant record: {1})' -f @($blankWindow.Records).Count, $expectedRecords)
    $blankRead = Format-Read (Read-Whole $s.Root $s.Transcript $s.Turns[2].Base)
    Check ($blankRead.StartsWith($s.Turns[2].Uuid + '|')) ('32c: and the answer in that file is still found ({0})' -f ($blankRead -replace '\|.*$', ''))

    # --- 33. 003 T024 part 1 (FR-104): within one process the turn ledger is read and parsed once, however many typed
    # answers are checked against it. Each check read the whole ledger and parsed its rows again (the sender look-up,
    # the identity resolver of the full reader, the proof's own context), so the cost was answers times ledger lines. ---
    # Every parse of a ledger row is counted; the counted cmdlet answers as the uncounted one.
    $script:ledgerRowParses = 0
    function Get-LedgerPath([string]$Root) { return (Join-Path $Root '.specrew/authority/exhausted-turns.jsonl') }
    function Get-LedgerRowCount([string]$Root) { return @([IO.File]::ReadAllLines((Get-LedgerPath $Root)) | Where-Object { $_.Contains('"fact_type":"typed-turn-exhausted"') }).Count }
    function Invoke-WithLedgerHeld([string]$Root, [scriptblock]$Action) {
        # Nobody else can open the ledger while the action runs. A check that throws is a check that did not answer.
        $lock = [IO.File]::Open((Get-LedgerPath $Root), [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::None)
        try { return (& $Action) } catch { return [pscustomobject]@{ Result = [pscustomobject]@{ accepted = $false; reason = ('threw: ' + $_.Exception.GetType().Name); sender = ''; record_uuid = ''; turn = $null }; Reads = -1 } }
        finally { $lock.Dispose() }
    }
    $s = New-TwoAnswerScenario
    Reset-ProcessMemo
    $uncounted = Format-Outcome (Invoke-SenderCheckSameProcess -Root $s.Root -Citation $s.First.Base)
    function ConvertFrom-Json {
        [CmdletBinding()]
        param([Parameter(ValueFromPipeline)][AllowNull()][AllowEmptyString()][string]$InputObject, [int]$Depth = 1024, [switch]$AsHashtable, [switch]$NoEnumerate)
        begin { $items = [System.Collections.Generic.List[string]]::new() }
        process { $items.Add($InputObject) }
        end {
            foreach ($item in $items) { if ($null -ne $item -and $item.Contains('"fact_type":"typed-turn-exhausted"')) { $script:ledgerRowParses++ } }
            $items | Microsoft.PowerShell.Utility\ConvertFrom-Json -Depth $Depth -AsHashtable:$AsHashtable -NoEnumerate:$NoEnumerate
        }
    }
    try {
        # 33a. Two answers with their proofs, one process: the second is checked while the ledger cannot be opened.
        $rowCount = Get-LedgerRowCount $s.Root
        Reset-ProcessMemo
        $script:ledgerRowParses = 0
        $one = Invoke-SenderCheckSameProcess -Root $s.Root -Citation $s.First.Base
        $parsesForOne = $script:ledgerRowParses
        $two = Invoke-WithLedgerHeld $s.Root { Invoke-SenderCheckSameProcess -Root $s.Root -Citation $s.Second.Base }
        $parsesForBoth = $script:ledgerRowParses
        Check ((Format-Outcome $one) -ceq $uncounted -and [bool]$one.Result.accepted -and $one.Reads -eq 0) ('33a: the counted check answers as the uncounted one, through its proof (same answer {0}; windows read {1})' -f ((Format-Outcome $one) -ceq $uncounted), $one.Reads)
        Check ([bool]$two.Result.accepted -and $two.Reads -eq 0) ('33a: the second answer of the same process is accepted through its proof while the ledger cannot be opened: it was read once (accepted {0}, reason {1}, windows read {2})' -f [bool]$two.Result.accepted, [string]$two.Result.reason, $two.Reads)
        Check ($parsesForBoth -le $rowCount) ('33a: each row of the ledger is parsed at most once for both answers (rows {0}; rows parsed for the first answer {1}, for both {2})' -f $rowCount, $parsesForOne, $parsesForBoth)

        # 33b. The same on the full path: six answers with no proof yet; the second is read while the ledger cannot be opened.
        $s = New-SixAnswerScenario
        $rowCount = Get-LedgerRowCount $s.Root
        Reset-ProcessMemo
        $script:ledgerRowParses = 0
        $one = Invoke-SenderCheckSameProcess -Root $s.Root -Citation $s.Turns[1].Base
        $parsesForOne = $script:ledgerRowParses
        $two = Invoke-WithLedgerHeld $s.Root { Invoke-SenderCheckSameProcess -Root $s.Root -Citation $s.Turns[3].Base }
        $parsesForBoth = $script:ledgerRowParses
        Check ([bool]$one.Result.accepted -and $one.Reads -ge 1 -and [bool]$two.Result.accepted -and [string]$two.Result.record_uuid -ceq $s.Turns[3].Uuid) ('33b: two answers with no proof yet are both accepted on the full path, the second while the ledger cannot be opened (first accepted {0}; second accepted {1}, reason {2})' -f [bool]$one.Result.accepted, [bool]$two.Result.accepted, [string]$two.Result.reason)
        Check ($parsesForBoth -le $rowCount) ('33b: each row of the ledger is parsed at most once for both answers (rows {0}; rows parsed for the first answer {1}, for both {2})' -f $rowCount, $parsesForOne, $parsesForBoth)

        # 33c. What is kept is used only while the ledger's length and write time are unchanged. A row added between two
        # checks of one process is read: the new message is found as a new process finds it.
        $added = Add-TypedTurn -Root $s.Root -Transcript $s.Transcript -Text 'one more answer'
        $grown = Format-Outcome (Invoke-SenderCheckSameProcess -Root $s.Root -Citation $added.Base)
        $grownToday = Get-TodayOutcome -Root $s.Root -Citation $added.Base
        Check ($grown -ceq $grownToday -and $grown.StartsWith('True|human|')) ('33c: a row added to the ledger between two checks of one process is read: the same outcome as a new process on the full path (same process: {0}; new process: {1})' -f $grown, $grownToday)
        # Nor is it used for a ledger rewritten in place with the same length: the row of an answer not yet checked loses its
        # prompt event, and the answer is then read as a new process reads it.
        $s = New-SixAnswerScenario
        Reset-ProcessMemo
        $null = Invoke-SenderCheckSameProcess -Root $s.Root -Citation $s.Turns[1].Base
        $at = Find-ByteOffset -Path (Get-LedgerPath $s.Root) -Ascii $s.Turns[4].PromptEvent
        $other = if ($s.Turns[4].PromptEvent.StartsWith('0')) { '1' } else { '0' }
        Set-FileBytesAt -Path (Get-LedgerPath $s.Root) -Offset $at -Bytes ([Text.Encoding]::ASCII.GetBytes($other))
        $rewritten = Format-Outcome (Invoke-SenderCheckSameProcess -Root $s.Root -Citation $s.Turns[4].Base)
        $rewrittenToday = Get-TodayOutcome -Root $s.Root -Citation $s.Turns[4].Base
        Check ($rewritten -ceq $rewrittenToday) ('33c: a rewrite of the ledger in place between two checks of one process is read: the same outcome as a new process on the full path (same process: {0}; new process: {1})' -f $rewritten, $rewrittenToday)
    }
    finally { Remove-Item -Path function:ConvertFrom-Json -ErrorAction SilentlyContinue }
}
finally {
    if ($tempRoot.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()), [StringComparison]::OrdinalIgnoreCase)) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if ($script:failures -gt 0) { throw ('cited-turn-proof: {0} assertion(s) failed' -f $script:failures) }
Write-Host 'cited-turn-proof: all assertions passed' -ForegroundColor Green
