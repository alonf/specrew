# Feature 207 E79 part A9b (the reviewer session's rulings, 18:12 and 18:3x, 12 Dec): THE TURN END'S TYPED-ACT READ GOES
# THROUGH THE SAME PROOF, AND ONE PROVIDER'S PROOF SERVES THE OTHER.
#
# At every Stop the handover's turn end re-reads the newest typed turn to recover an act the prompt hook missed
# (Write-SpecrewTypedAct -> Resolve-SpecrewCitedTypedAct -> Read-SpecrewCitedTypedTurn): the transcript's 2 MiB tail, parsed
# record by record, and then the same turn read again for its message ID. It cites the turn by its record
# ('entry:<uuid>'); the conformance provider's sender check (A8) cites the same turn by its act identity. A8's proof was
# kept per citation, so neither could use the other's.
#
# After this change the typed-act read takes a proof that still holds (Test-SpecrewCitedTurnProof, every claim re-derived
# from the bytes), only when the chosen record lies inside the window today's read would read (the last 2 MiB, the last
# 4000 lines) and the citation names it in a declared identity. A proof row serves any citation of its record ('entry:'
# plus its uuid, or its act identity); everything in it is recomputed for the citation asked. A full read that accepts
# such a turn keeps its proof, as A8's sender check does, with the same eligibility, blocks, resolver version and append.
#
# Each case compares the turn the classifier is handed and the act it returns, with the proofs in place, against today's
# read with the proof file held aside, after the change it makes. A8's twenty shapes are replayed through this path, with
# both citation forms; the window, line-limit and identity-kind cases are this path's own.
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

$script:windowReads = 0
$script:readWindow = ${function:Get-SpecrewCitedTurnParsedWindow}
function Get-SpecrewCitedTurnParsedWindow {
    param([Parameter(Mandatory)][string]$TranscriptPath, [int]$MaxLines, [int]$MaxBytes)
    $script:windowReads++
    & $script:readWindow -TranscriptPath $TranscriptPath -MaxLines $MaxLines -MaxBytes $MaxBytes
}
# The turn the classifier is handed, as each path decides it.
$script:handed = $null
$script:classify = ${function:Resolve-SpecrewTypedAct}
function Resolve-SpecrewTypedAct {
    param($Turn, $Pending, $RecordedIdentities)
    $script:handed = $Turn
    & $script:classify -Turn $Turn -Pending $Pending -RecordedIdentities $RecordedIdentities
}

function Reset-ProcessMemo {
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
$tempRoot = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('cited-act-proof-' + [guid]::NewGuid().ToString('N'))))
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
    return [pscustomobject]@{ Root = $root; Transcript = $transcript; Cited = $cited; Identity = $cited.Base; Entry = ('entry:' + $cited.Uuid) }
}
function New-MissedScenario([string]$Text = 'architecture: one service') {
    $root = New-Root
    $transcript = Join-Path $root 'session-a.jsonl'
    [IO.File]::WriteAllText($transcript, '', $utf8)
    $null = Add-TypedTurn -Root $root -Transcript $transcript -Text 'start the workshop'
    $cited = Add-TypedTurn -Root $root -Transcript $transcript -Text $Text -NoHook
    $identity = Get-MissedIdentity $cited.PromptId $Text $cited.Uuid
    Register-Row -Root $root -TurnId $identity -Text $Text -Transcript $transcript -PromptId $cited.PromptId -SourceEvent 'stop-transcript'
    $null = Add-TypedTurn -Root $root -Transcript $transcript -Text 'continue'
    return [pscustomobject]@{ Root = $root; Transcript = $transcript; Cited = $cited; Identity = $identity; Entry = ('entry:' + $cited.Uuid) }
}
function Get-ProofPath([string]$Root) { return (Join-Path $Root '.specrew/authority/turn-proofs.jsonl') }
function Get-ProofCount([string]$Root) {
    $p = Get-ProofPath $Root
    if (-not [IO.File]::Exists($p)) { return 0 }
    return @([IO.File]::ReadAllLines($p) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }).Count
}
function Invoke-TypedActRead([string]$Root, [string]$Transcript, [string]$Citation, [string]$MessageIdentity = '', [switch]$Record) {
    # A new provider process: the turn end's read of one citation.
    Reset-ProcessMemo
    $script:handed = $null
    $before = $script:windowReads
    $params = @{ ProjectRoot = $Root; HostKind = 'claude'; TurnIdentity = $Citation; TranscriptPath = $Transcript; MessageIdentity = $MessageIdentity
        Pending = ([pscustomobject]@{ Crossing = $null; Pause = $null; WorkshopQuestion = $null }) }
    # The writer's switch exists only once the turn end keeps proofs; before, a recording read is an ordinary read.
    if ($Record -and (Get-Command Resolve-SpecrewCitedTypedAct).Parameters.ContainsKey('RecordProof')) { $params['RecordProof'] = $true }
    $act = Resolve-SpecrewCitedTypedAct @params
    return [pscustomobject]@{ Act = $act; Turn = $script:handed; Reads = ($script:windowReads - $before) }
}
function Invoke-SenderCheck([string]$Root, [string]$Citation) {
    Reset-ProcessMemo
    $before = $script:windowReads
    $r = Resolve-SpecrewAuthorizationSender -ProjectRoot $Root -TurnIdentity $Citation -Purpose 'workshop answer' -HostKind 'claude'
    return [pscustomobject]@{ Result = $r; Reads = ($script:windowReads - $before) }
}
function Format-Outcome($Read) {
    $t = $Read.Turn
    $get = { param($o, $n) if ($null -ne $o -and $o.PSObject.Properties[$n]) { [string]$o.$n } else { '' } }
    $a = $Read.Act
    return ('turn={0}|{1}|{2}|{3}|{4} act={5}|{6}|{7}|{8}|{9}|{10}' -f (& $get $t 'record_uuid'), (& $get $t 'act_identity'), (& $get $t 'act_identity_source'), (& $get $t 'origin'), (& $get $t 'text'),
        (& $get $a 'Kind'), (& $get $a 'Reason'), (& $get $a 'TurnIdentity'), (& $get $a 'IdentityKind'), (& $get $a 'Text'), (& $get $a 'VerdictText'))
}
function Compare-WithToday([string]$Root, [string]$Transcript, [string]$Citation, [string]$Label, [string]$MessageIdentity = '') {
    $proof = Get-ProofPath $Root
    $withProof = Invoke-TypedActRead -Root $Root -Transcript $Transcript -Citation $Citation -MessageIdentity $MessageIdentity
    $held = $proof + '.held'
    $hadProof = [IO.File]::Exists($proof)
    if ($hadProof) { [IO.File]::Move($proof, $held) }
    $today = Invoke-TypedActRead -Root $Root -Transcript $Transcript -Citation $Citation -MessageIdentity $MessageIdentity
    if ([IO.File]::Exists($proof)) { [IO.File]::Delete($proof) }
    if ($hadProof) { [IO.File]::Move($held, $proof) }
    $a = Format-Outcome $withProof; $b = Format-Outcome $today
    Check ($a -ceq $b) ("{0}: the same turn and act as today's read (with the proof: {1}; today: {2})" -f $Label, $a, $b)
    return $withProof
}
function Get-ProofRows([string]$Root) {
    $proof = Get-ProofPath $Root
    if (-not [IO.File]::Exists($proof)) { return @() }
    return @([IO.File]::ReadAllLines($proof) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object { $_ | ConvertFrom-Json })
}
function Set-FileBytesAt([string]$Path, [long]$Offset, [byte[]]$Bytes) {
    $fs = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    try { $fs.Position = $Offset; $fs.Write($Bytes, 0, $Bytes.Length) } finally { $fs.Dispose() }
}
function Find-ByteOffset([string]$Path, [string]$Ascii) {
    $text = [Text.Encoding]::Latin1.GetString([IO.File]::ReadAllBytes($Path))
    return [long]$text.IndexOf($Ascii, [StringComparison]::Ordinal)
}
# Each change case: prime proofs for the record through both paths, make the change, then compare both citation forms.
function Invoke-Shape([string]$Label, [scriptblock]$Change, [switch]$Missed, [string]$Text = '') {
    $s = if ($Missed) { if ($Text) { New-MissedScenario -Text $Text } else { New-MissedScenario } } else { if ($Text) { New-BoundScenario -Text $Text } else { New-BoundScenario } }
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Identity
    $null = Invoke-TypedActRead -Root $s.Root -Transcript $s.Transcript -Citation $s.Entry -Record
    $primed = Get-ProofCount $s.Root
    & $Change $s
    foreach ($citation in @($s.Entry, $s.Identity)) {
        $form = if ($citation.StartsWith('entry:')) { 'entry citation' } else { 'identity citation' }
        $null = Compare-WithToday -Root $s.Root -Transcript $s.Transcript -Citation $citation -Label ("{0} ({1}; {2} proof row(s) primed)" -f $Label, $form, $primed)
    }
    return $s
}

try {
    # --- 1. Cost: the typed-act read of an unchanged turn reads no window once a proof for it holds. ---
    $s = New-BoundScenario
    $first = Invoke-TypedActRead -Root $s.Root -Transcript $s.Transcript -Citation $s.Entry -Record
    Check ([string]$first.Turn.record_uuid -ceq $s.Cited.Uuid) ('1: the turn end''s read finds the cited record (source {0})' -f [string]$first.Turn.act_identity_source)
    Check ((Get-ProofCount $s.Root) -ge 1) '1: the turn end''s full read that finds a provable turn keeps its proof'
    $c1 = Compare-WithToday -Root $s.Root -Transcript $s.Transcript -Citation $s.Entry -Label '1 bound, entry citation, unchanged'
    Check ($c1.Reads -eq 0) ("1: a later turn end's read of the unchanged turn reads no window (read {0})" -f $c1.Reads)
    $before = Get-ProofCount $s.Root
    $null = Invoke-TypedActRead -Root $s.Root -Transcript $s.Transcript -Citation $s.Entry
    Check ((Get-ProofCount $s.Root) -eq $before) '1: a read without -RecordProof writes nothing (the reader stays pure for its other callers)'

    # --- 2. One provider pays, the other reuses: the sender check's proof serves the turn end's entry citation. ---
    $s = New-BoundScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Identity
    $c2 = Compare-WithToday -Root $s.Root -Transcript $s.Transcript -Citation $s.Entry -Label '2 sender check''s proof, entry citation'
    Check ($c2.Reads -eq 0) ("2: the turn end reuses the proof the sender check kept (read {0})" -f $c2.Reads)
    # --- 3. ...and the turn end's proof serves the sender check's identity citation. ---
    $s = New-BoundScenario
    $null = Invoke-TypedActRead -Root $s.Root -Transcript $s.Transcript -Citation $s.Entry -Record
    $c3 = Invoke-SenderCheck -Root $s.Root -Citation $s.Identity
    Check ([bool]$c3.Result.accepted -and $c3.Reads -eq 0) ("3: the sender check reuses the proof the turn end kept (accepted {0}, read {1})" -f [bool]$c3.Result.accepted, $c3.Reads)
    # --- 3b. Missed turns, both ways. ---
    $s = New-MissedScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Identity
    $c3b = Compare-WithToday -Root $s.Root -Transcript $s.Transcript -Citation $s.Entry -Label '3b missed, sender check''s proof, entry citation'
    Check ($c3b.Reads -eq 0) ("3b: the turn end reuses a missed turn's proof (read {0})" -f $c3b.Reads)

    # --- A8's shapes through the turn-end path, both citation forms. ---
    $null = Invoke-Shape '4 chosen line tampered' { param($s) $at = Find-ByteOffset -Path $s.Transcript -Ascii $s.Cited.Text; Set-FileBytesAt -Path $s.Transcript -Offset $at -Bytes ([Text.Encoding]::ASCII.GetBytes('YES')) }
    $null = Invoke-Shape '5 transcript truncated' { param($s) $at = Find-ByteOffset -Path $s.Transcript -Ascii ('"uuid":"' + $s.Cited.Uuid + '"'); $fs = [IO.File]::Open($s.Transcript, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None); try { $fs.SetLength($at + 10) } finally { $fs.Dispose() } }
    $null = Invoke-Shape '6 another session''s transcript' { param($s) $other = Join-Path $s.Root 'session-b.jsonl'; $pe = New-PromptEvent; Add-Line $other (ConvertTo-Line (New-TypedRecord -Uuid $s.Cited.Uuid -PromptId $s.Cited.PromptId -Text $s.Cited.Text -Session 's2')); Add-Line $other (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $s.Cited.Uuid -PromptEvent $pe)); Register-Row -Root $s.Root -TurnId $s.Identity -Text $s.Cited.Text -Transcript $other -PromptId $s.Cited.PromptId -PromptEvent $pe -Session 's2' }
    $null = Invoke-Shape '7 host-added record' { param($s) Add-Line $s.Transcript (ConvertTo-Line (New-SummaryRecord -PromptId $s.Cited.PromptId -Text $s.Cited.Text)) }
    $null = Invoke-Shape '8 queued command' { param($s) Add-Line $s.Transcript (ConvertTo-Line (New-QueuedRecord -Text $s.Cited.Text)) }
    $null = Invoke-Shape '9 appended competitor, same prompt ID' { param($s) Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid (New-Id) -PromptId $s.Cited.PromptId -Text $s.Cited.Text)) }
    $null = Invoke-Shape '10 escaped competitor' -Text 'כן, הסדר נכון' { param($s) Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid (New-Id) -PromptId $s.Cited.PromptId -Text $s.Cited.Text) -EscapeNonAscii) }
    $null = Invoke-Shape '11 appended ledger row naming the identity' { param($s) $newer = New-Id; $pe = New-PromptEvent; $pid9 = New-PromptId; Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid $newer -PromptId $pid9 -Text $s.Cited.Text)); Add-Line $s.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $newer -PromptEvent $pe)); Register-Row -Root $s.Root -TurnId $s.Identity -Text $s.Cited.Text -Transcript $s.Transcript -PromptId $pid9 -PromptEvent $pe }
    $null = Invoke-Shape '12 resolver version differs' { param($s) $p = Get-ProofPath $s.Root; if ([IO.File]::Exists($p)) { $rows = @([IO.File]::ReadAllLines($p) | Where-Object { $_ } | ForEach-Object { $o = $_ | ConvertFrom-Json; $o.resolver = 'resolver-of-another-version'; $o | ConvertTo-Json -Depth 8 -Compress }); [IO.File]::WriteAllLines($p, [string[]]$rows, $utf8) } }
    $null = Invoke-Shape '13 appended pending reservation, same text' -Missed { param($s) Register-Row -Root $s.Root -TurnId ('reserved-' + (New-PromptEvent)) -Text $s.Cited.Text -Transcript $s.Transcript -PromptId (New-PromptId) -PromptEvent (New-PromptEvent) }
    $null = Invoke-Shape '14 appended history row equal to the base key' -Missed { param($s) Register-Row -Root $s.Root -TurnId $s.Cited.Base -Text $s.Cited.Text -Transcript $s.Transcript -PromptId $s.Cited.PromptId -SourceEvent 'stop-transcript' }
    $null = Invoke-Shape '15 appended hook output under the record' { param($s) Add-Line $s.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $s.Cited.Uuid -PromptEvent (New-PromptEvent))) }
    $null = Invoke-Shape '16 new attachment in the hook chain' { param($s) $pe = New-PromptEvent; Add-Line $s.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $s.Cited.HookUuid -PromptEvent $pe)); Register-Row -Root $s.Root -TurnId ('other-' + (New-PromptEvent)) -Text $s.Cited.Text -Transcript $s.Transcript -PromptId $s.Cited.PromptId -PromptEvent $pe }
    $null = Invoke-Shape '17 ledger rewritten, first row for the prompt event moved' { param($s) $ledger = Get-SpecrewExhaustedTurnLedgerPath -ProjectRoot $s.Root; $front = ([pscustomobject][ordered]@{ schema_version = '1.0'; fact_type = 'typed-turn-exhausted'; turn_id = ('moved-' + (New-PromptEvent)); content_hash = (Get-SpecrewHumanAuthorityHash -Text $s.Cited.Text); source_event = 'UserPromptSubmit'; session_id = 's'; prompt_event = $s.Cited.PromptEvent; observed_at = '2026-12-12T09:00:00Z' } | ConvertTo-Json -Compress); [IO.File]::WriteAllText($ledger, $front + "`n" + [IO.File]::ReadAllText($ledger), $utf8) }
    $null = Invoke-Shape '18 second row for the prompt event' { param($s) Register-Row -Root $s.Root -TurnId ('second-' + (New-PromptEvent)) -Text $s.Cited.Text -Transcript $s.Transcript -PromptId $s.Cited.PromptId -PromptEvent $s.Cited.PromptEvent }
    $null = Invoke-Shape '19 the prompt event under a newer typed record' { param($s) $newer = New-Id; Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid $newer -PromptId (New-PromptId) -Text 'something else')); Add-Line $s.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $newer -PromptEvent $s.Cited.PromptEvent)) }
    $null = Invoke-Shape '20 duplicate record line' { param($s) Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid $s.Cited.Uuid -PromptId $s.Cited.PromptId -Text $s.Cited.Text)) }
    $null = Invoke-Shape '21 newer copy, escaped uuid and prompt ID, other text' { param($s) $copy = ConvertTo-Line (New-TypedRecord -Uuid $s.Cited.Uuid -PromptId $s.Cited.PromptId -Text 'no, change the agenda'); $eu = $s.Cited.Uuid.Substring(0, 8) + ('\' + 'u002d') + $s.Cited.Uuid.Substring(9); $ep = ('\' + 'u0070') + $s.Cited.PromptId.Substring(1); Add-Line $s.Transcript ($copy.Replace(('"uuid":"' + $s.Cited.Uuid + '"'), ('"uuid":"' + $eu + '"')).Replace(('"promptId":"' + $s.Cited.PromptId + '"'), ('"promptId":"' + $ep + '"'))) }
    $null = Invoke-Shape '22 competitor with an escaped letter in a key name' { param($s) Add-Line $s.Transcript ((ConvertTo-Line (New-TypedRecord -Uuid (New-Id) -PromptId $s.Cited.PromptId -Text $s.Cited.Text)).Replace('"type":', ('"t' + ('\' + 'u0079') + 'pe":'))) }

    # --- 23. A forged proof row: a genuine row copied under an injected record's citations must not change the act. ---
    $s = New-BoundScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Identity
    $inj = New-Id; $injPrompt = New-PromptId; $injEvent = New-PromptEvent
    Add-Line $s.Transcript (ConvertTo-Line (New-InjectedRecord -Uuid $inj -PromptId $injPrompt -Text $s.Cited.Text))
    Add-Line $s.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $inj -PromptEvent $injEvent))
    $injIdentity = Get-BaseIdentity $injPrompt $s.Cited.Text
    Register-Row -Root $s.Root -TurnId $injIdentity -Text $s.Cited.Text -Transcript $s.Transcript -PromptId $injPrompt -PromptEvent $injEvent
    foreach ($forge in @(@{ citation = ('entry:' + $inj); act_identity = $injIdentity; record_uuid = $inj }, @{ citation = $injIdentity; act_identity = $injIdentity; record_uuid = $s.Cited.Uuid })) {
        $row = @(Get-ProofRows -Root $s.Root)[0]
        foreach ($k in $forge.Keys) { $row.$k = $forge[$k] }
        Add-Line (Get-ProofPath $s.Root) ($row | ConvertTo-Json -Depth 8 -Compress)
    }
    $c23a = Compare-WithToday -Root $s.Root -Transcript $s.Transcript -Citation ('entry:' + $inj) -Label '23a forged row, injected record''s entry citation'
    Check ([string]$c23a.Turn.origin -cne 'typed-user') ('23a: the injected record is never handed over as typed (origin {0})' -f [string]$c23a.Turn.origin)
    $null = Compare-WithToday -Root $s.Root -Transcript $s.Transcript -Citation $injIdentity -Label '23b forged row, injected record''s identity citation'

    # --- 24. The chosen record outside today's 2 MiB tail window: today's read does not find it there; nor may the proof. ---
    $s = New-BoundScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Identity
    $fill = [Text.StringBuilder]::new()
    for ($i = 0; $i -lt 1250; $i++) { [void]$fill.Append((ConvertTo-Line (New-AssistantRecord -Parent $s.Cited.Uuid -Text ('filler ' + $i + ' ' + ('z' * 1700))))).Append("`n") }
    [IO.File]::AppendAllText($s.Transcript, $fill.ToString(), $utf8)
    $c24 = Compare-WithToday -Root $s.Root -Transcript $s.Transcript -Citation $s.Entry -Label '24 chosen record outside the tail window'
    Check ($c24.Reads -gt 0) ("24: a proof is not used for a record the window would not read (read {0})" -f $c24.Reads)

    # --- 25. The chosen record beyond the last 4000 lines: the same. ---
    $s = New-BoundScenario
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Identity
    $fill = [Text.StringBuilder]::new()
    for ($i = 0; $i -lt 4100; $i++) { [void]$fill.Append('{"type":"progress","n":' + $i + '}').Append("`n") }
    [IO.File]::AppendAllText($s.Transcript, $fill.ToString(), $utf8)
    $c25 = Compare-WithToday -Root $s.Root -Transcript $s.Transcript -Citation $s.Entry -Label '25 chosen record beyond the line limit'
    Check ($c25.Reads -gt 0) ("25: a proof is not used for a record beyond the line limit (read {0})" -f $c25.Reads)

    # --- 26. A stand-in or position-key identity: the read's turn carries that kind, never the proof's declared one. ---
    foreach ($kind in @('stand-in', 'position-key')) {
        $s = New-BoundScenario
        $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Identity
        $c26 = Compare-WithToday -Root $s.Root -Transcript $s.Transcript -Citation $s.Entry -MessageIdentity $kind -Label ("26 {0} identity" -f $kind)
        Check ($c26.Reads -gt 0) ("26: a {0} read does not take a proof (read {1})" -f $kind, $c26.Reads)
    }

    # --- 28. A competitor that exists only for the other citation form (the reviewer's condition 1): the competitor check
    #     runs live for the citation in hand. A record whose prompt ID is the act identity competes for the identity
    #     citation only; one whose prompt ID is 'entry:<uuid>' competes for the entry citation only. ---
    foreach ($direction in @('entry-then-identity', 'identity-then-entry')) {
        $s = New-BoundScenario
        if ($direction -ceq 'entry-then-identity') {
            $null = Invoke-TypedActRead -Root $s.Root -Transcript $s.Transcript -Citation $s.Entry -Record
            $formY = $s.Identity
        }
        else {
            $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Identity
            $formY = $s.Entry
        }
        Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid (New-Id) -PromptId $formY -Text $s.Cited.Text))
        $null = Compare-WithToday -Root $s.Root -Transcript $s.Transcript -Citation $formY -Label ("28 {0}: a competitor only for the citation read" -f $direction)
        Reset-ProcessMemo
        $ctx = Get-SpecrewCitedTurnProofContext -ProjectRoot $s.Root -HostKey 'claude' -Citation $formY -Bytes ([IO.File]::ReadAllBytes($s.Transcript)) `
            -Text ([Text.Encoding]::Latin1.GetString([IO.File]::ReadAllBytes($s.Transcript))) -ChosenOffset (Find-ByteOffset -Path $s.Transcript -Ascii ('{"type":"user","uuid":"' + $s.Cited.Uuid + '"')) -RecordUuid $s.Cited.Uuid
        Check (-not [bool]$ctx.Ok -and [string]$ctx.Reason -ceq 'competitor') ("28 {0}: the context refuses for the citation in hand (reason {1})" -f $direction, [string]$ctx.Reason)
    }

    # --- 29. A ledger row that claims a stop event and names the citation with another record's prompt event (the
    #     reviewer's condition 2). The source event is a field anyone who can write the ledger can write, and the binding
    #     (the first row for a prompt event) does not read it, so such a row can give the other record this identity. Its
    #     record, typed later with no reservation of its own; the proof was kept before either. Then the cited record falls
    #     out of the tail window, where today's read finds only the other one. ---
    $s = New-BoundScenario
    $other = New-Id; $otherEvent = New-PromptEvent
    Add-Line $s.Transcript (ConvertTo-Line (New-TypedRecord -Uuid $other -PromptId (New-PromptId) -Text $s.Cited.Text))
    Add-Line $s.Transcript (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $other -PromptEvent $otherEvent))
    Register-Row -Root $s.Root -TurnId $s.Identity -Text $s.Cited.Text -Transcript $s.Transcript -PromptId $s.Cited.PromptId -PromptEvent $otherEvent -SourceEvent 'stop-transcript'
    $null = Invoke-SenderCheck -Root $s.Root -Citation $s.Identity
    $null = Invoke-TypedActRead -Root $s.Root -Transcript $s.Transcript -Citation $s.Entry -Record
    Check ((Get-ProofCount $s.Root) -eq 0) ("29: no proof is kept while a stop-labelled row names the identity with another record's prompt event ({0} kept)" -f (Get-ProofCount $s.Root))
    $fill = [Text.StringBuilder]::new()
    for ($i = 0; $i -lt 1250; $i++) { [void]$fill.Append((ConvertTo-Line (New-AssistantRecord -Parent $other -Text ('filler ' + $i + ' ' + ('z' * 1700))))).Append("`n") }
    $headBytes = [IO.File]::ReadAllBytes($s.Transcript)
    $tailAt = (Find-ByteOffset -Path $s.Transcript -Ascii ('{"type":"user","uuid":"' + $other + '"'))
    $rewritten = [Text.Encoding]::UTF8.GetString($headBytes, 0, [int]$tailAt) + $fill.ToString() + [Text.Encoding]::UTF8.GetString($headBytes, [int]$tailAt, $headBytes.Length - [int]$tailAt)
    [IO.File]::WriteAllText($s.Transcript, $rewritten, $utf8)
    foreach ($citation in @($s.Identity, $s.Entry)) {
        $null = Compare-WithToday -Root $s.Root -Transcript $s.Transcript -Citation $citation -Label ('29 stop-labelled row with a foreign prompt event, ' + $citation.Substring(0, 6))
    }
    $c29 = Invoke-SenderCheck -Root $s.Root -Citation $s.Identity
    $proofFile = Get-ProofPath $s.Root
    $held = $proofFile + '.held'; if ([IO.File]::Exists($proofFile)) { [IO.File]::Move($proofFile, $held) }
    $t29 = Invoke-SenderCheck -Root $s.Root -Citation $s.Identity
    if ([IO.File]::Exists($proofFile)) { [IO.File]::Delete($proofFile) }; if ([IO.File]::Exists($held)) { [IO.File]::Move($held, $proofFile) }
    Check (([string]$c29.Result.accepted + '|' + [string]$c29.Result.reason) -ceq ([string]$t29.Result.accepted + '|' + [string]$t29.Result.reason)) ("29: the sender check decides as today's (with proofs {0}|{1}; today {2}|{3})" -f [string]$c29.Result.accepted, [string]$c29.Result.reason, [string]$t29.Result.accepted, [string]$t29.Result.reason)

    # --- 29b. The same row, with the other record typed BEFORE the cited one: the full read takes the newest exact match
    #      (the cited record), so this is the order in which a proof could be kept with the row in place. Then the cited
    #      record falls out of the window first. ---
    $s = New-BoundScenario
    $root29 = $s.Root
    $other = New-Id; $otherEvent = New-PromptEvent
    $lines = [IO.File]::ReadAllLines($s.Transcript)
    $yLines = @((ConvertTo-Line (New-TypedRecord -Uuid $other -PromptId (New-PromptId) -Text $s.Cited.Text)), (ConvertTo-Line (New-HookRecord -Uuid (New-Id) -Parent $other -PromptEvent $otherEvent)))
    [IO.File]::WriteAllText($s.Transcript, (($yLines + $lines) -join "`n") + "`n", $utf8)
    Register-Row -Root $root29 -TurnId $s.Identity -Text $s.Cited.Text -Transcript $s.Transcript -PromptId $s.Cited.PromptId -PromptEvent $otherEvent -SourceEvent 'stop-transcript'
    $null = Invoke-SenderCheck -Root $root29 -Citation $s.Identity
    $null = Invoke-TypedActRead -Root $root29 -Transcript $s.Transcript -Citation $s.Entry -Record
    Check ((Get-ProofCount $root29) -eq 0) ("29b: no proof is kept while a stop-labelled row names the identity with an older record's prompt event ({0} kept)" -f (Get-ProofCount $root29))
    $fill = [Text.StringBuilder]::new()
    for ($i = 0; $i -lt 1250; $i++) { [void]$fill.Append((ConvertTo-Line (New-AssistantRecord -Parent $other -Text ('filler ' + $i + ' ' + ('z' * 1700))))).Append("`n") }
    [IO.File]::AppendAllText($s.Transcript, $fill.ToString(), $utf8)
    foreach ($citation in @($s.Identity, $s.Entry)) {
        $null = Compare-WithToday -Root $root29 -Transcript $s.Transcript -Citation $citation -Label ('29b older record, row labelled stop, ' + $citation.Substring(0, 6))
    }
    # The sender check reads the tail window and then the whole file: which record it hands over, with the proof and today.
    $c29b = Invoke-SenderCheck -Root $root29 -Citation $s.Identity
    $proofFile = Get-ProofPath $root29
    $held = $proofFile + '.held'; if ([IO.File]::Exists($proofFile)) { [IO.File]::Move($proofFile, $held) }
    $t29b = Invoke-SenderCheck -Root $root29 -Citation $s.Identity
    if ([IO.File]::Exists($proofFile)) { [IO.File]::Delete($proofFile) }; if ([IO.File]::Exists($held)) { [IO.File]::Move($held, $proofFile) }
    $fmt = { param($r) $res = $r.Result; '{0}|{1}|{2}' -f [string]$res.accepted, [string]$res.reason, [string]$res.record_uuid }
    Check ((& $fmt $c29b) -ceq (& $fmt $t29b)) ("29b: the sender check decides as today's, on the same record (with proofs {0}; today {1}; cited {2}, older {3})" -f (& $fmt $c29b), (& $fmt $t29b), $s.Cited.Uuid, $other)

    # --- 27. Not found and refused stay as today, and keep no proof. ---
    $s = New-BoundScenario
    $c27 = Compare-WithToday -Root $s.Root -Transcript $s.Transcript -Citation ('entry:' + (New-Id)) -Label '27 citation of no record'
    $inj = New-Id
    Add-Line $s.Transcript (ConvertTo-Line (New-InjectedRecord -Uuid $inj -PromptId (New-PromptId) -Text 'approved'))
    $null = Invoke-TypedActRead -Root $s.Root -Transcript $s.Transcript -Citation ('entry:' + $inj) -Record
    Check (@(Get-ProofRows -Root $s.Root | Where-Object { [string]$_.record_uuid -ceq $inj }).Count -eq 0) '27: an injected record''s read keeps no proof'
}
finally {
    if ($tempRoot.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()), [StringComparison]::OrdinalIgnoreCase)) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if ($script:failures -gt 0) { throw ('cited-typed-act-proof: {0} assertion(s) failed' -f $script:failures) }
Write-Host 'cited-typed-act-proof: all assertions passed' -ForegroundColor Green
