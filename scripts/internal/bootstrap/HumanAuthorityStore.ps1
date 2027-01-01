$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# W73: the conditional-clause rule lives in the capture accessor, which loads ahead of this module in
# every production path. Tests and tools that load this module alone still get it, because a recognizer
# missing its deferral guard would mint conditional approvals - the failure this fix exists to end.
if (-not (Get-Command Test-SpecrewConditionalDeferralClause -ErrorAction SilentlyContinue)) {
    $specrewCaptureAccessor = Join-Path $PSScriptRoot 'ConversationCaptureAccessor.ps1'
    if (Test-Path -LiteralPath $specrewCaptureAccessor -PathType Leaf) { . $specrewCaptureAccessor }
}
# Feature 207 E79 (the reviewer session's ruling, 12 Dec): this process's memory of transcript windows already parsed and of
# sender lookups already made. In memory only: never written to disk, and gone when the hook's process ends, so it never
# carries from one Stop or event to the next. Every key holds the length and last-write time of the files it was read from.
# Kept when this file is loaded again in the same process, so a second load does not throw away what the first one read.
if (-not (Get-Variable -Name SpecrewCitedTurnParseCache -Scope Script -ErrorAction SilentlyContinue)) {
    $script:SpecrewCitedTurnParseCache = [System.Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
}
if (-not (Get-Variable -Name SpecrewSenderLookupMemo -Scope Script -ErrorAction SilentlyContinue)) {
    $script:SpecrewSenderLookupMemo = [System.Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
}
# Feature 207 E79 part A2: a record is the parse of its line's text, so a line this process has already parsed is not parsed
# again - the whole-file window after the 2 MiB tail parses only the lines the tail did not hold. Keyed by the exact text
# (ordinal); a line that does not parse is remembered as such. Bounded by the characters it holds.
if (-not (Get-Variable -Name SpecrewCitedTurnLineParseMemo -Scope Script -ErrorAction SilentlyContinue)) {
    $script:SpecrewCitedTurnLineParseMemo = [System.Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
    $script:SpecrewCitedTurnLineParseMemoChars = [long]0
    $script:SpecrewCitedTurnUnparsedLine = [object]::new()
}
# Feature 207 E79 part A3 (the reviewer session's ruling, 11:39 local, 12 Dec): the part of a cited-turn entry that no
# neighbouring record decides (its turn's fields, its base and as-cited keys, its session and its author) is built once per
# process for each record line, caller host and identity kind; a record that makes no entry is remembered as such. Each call
# makes its own turn object from what is kept, because the act identity is set on it per window. Bounded by the characters
# of its keys.
if (-not (Get-Variable -Name SpecrewCitedTurnEntryMemo -Scope Script -ErrorAction SilentlyContinue)) {
    $script:SpecrewCitedTurnEntryMemo = [System.Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
    $script:SpecrewCitedTurnEntryMemoChars = [long]0
    $script:SpecrewCitedTurnNoEntry = [object]::new()
}
# Feature 207 iteration 003 T026 (FR-107): the limit, in characters, of each of the two memos keyed by a whole line. A
# window that reads more than this is walked with no whole-line key: such a memo is emptied in the middle of the walk,
# so it saves nothing there and still hashes every line of the file. The entries of a window are kept with the window
# instead (Read-SpecrewCitedTypedTurn), whatever its size.
if (-not (Get-Variable -Name SpecrewCitedTurnLineKeyLimit -Scope Script -ErrorAction SilentlyContinue)) {
    $script:SpecrewCitedTurnLineKeyLimit = [long]67108864
}

function Add-SpecrewSenderLookupMemo {
    param([Parameter(Mandatory)][string]$Key, [AllowNull()]$Value)
    # Bounded: a process that checks many turns keeps the newest few hundred, never an unbounded store.
    if ($script:SpecrewSenderLookupMemo.Count -ge 256) { $script:SpecrewSenderLookupMemo.Clear() }
    $script:SpecrewSenderLookupMemo[$Key] = $Value
}

function Get-SpecrewCitedTurnParsedRecords {
    # Feature 207 E79: THE TRANSCRIPT WINDOW IS PARSED ONCE IN A PROCESS. The parse (one ConvertFrom-Json per record) is the
    # cost of a sender check, and a workshop Stop made eight to sixteen of them over the same 2 MiB, each a second or more.
    # The parsed records of one window are kept for this process, keyed by the transcript's full path, length and last-write
    # time and the window, so an appended or rewritten transcript is parsed again. The records are only read by the caller,
    # which builds its own entries from them on every call, so each lookup's verdict is the one it always was.
    [OutputType([object])]
    param([Parameter(Mandatory)][string]$TranscriptPath, [int]$MaxLines, [int]$MaxBytes)
    return (Get-SpecrewCitedTurnParsedWindow -TranscriptPath $TranscriptPath -MaxLines $MaxLines -MaxBytes $MaxBytes).Records
}

# Feature 207 E79 part A8 (the reviewer session's ruling, 18:12 12 Dec): THE LITERAL PATTERNS THE CITED-TURN SCANS MATCH ON,
# and the record fields the decision reads. The proof's escape guard covers every character of these as well as of the
# ids, so a line a JSON parser reads one way cannot slip past a raw byte search written the other way.
$script:SpecrewCitedTurnAssistantRecordLiteral = '"type":"assistant","uuid":"'
$script:SpecrewCitedTurnUuidKeyLiteral = '"uuid":"'
$script:SpecrewCitedTurnProofLiterals = @($script:SpecrewCitedTurnAssistantRecordLiteral, $script:SpecrewCitedTurnUuidKeyLiteral, '"parentUuid":"', '"promptId":"',
    '"sessionId":"', '"type":"user"', '"type":"attachment"', '"message"', '"role"', '"content"', '"text"', '"origin"', '"kind"', '"turnOrigin"', '"promptSource"',
    '"isMeta"', '"isSidechain"', '"attachment"', '"hookEvent":"UserPromptSubmit"', '"type":"hook_additional_context"', '"type":"queued_command"', '"prompt"',
    'specrew-prompt-event:', '"turn_id":"', '"prompt_event":"', '"content_hash":"', '"source_event":"', '"session_id":"', '"transcript_path":"', '"message_id":"')

# Feature 207 iteration 003 T028 (FR-109; the reviewer session's rulings of 2027-01-01): THE LANDING'S LOOK-UP HAS ITS OWN
# TIME SLICE. A typed item deferral is landed by looking its message up in the conversation file. Where the message has no
# hook record the look-up reads the whole file, and on a very long conversation that alone used the hook run's budget:
# the run was stopped, nothing was said, and the next run did the same. The landing now starts one clock for all its
# captures (Invoke-SpecrewItemDeferralLanding), and the look-up asks it before a window is read, between the lines of
# a window's parse and between the records of its walk. A look-up that runs out is NOT FINISHED, a third answer: it is
# not an acceptance, not a refusal and not 'turn-not-found'; nothing is remembered from it and no proof is stored.
# One named value, fixed, not derived from the budget. The one thing the clock cannot interrupt is the read of the
# file's lines itself. Only the landing sets the clock: the turn-end check's own reading of a long file is not bounded.
$script:SpecrewItemDeferralLookupSliceMilliseconds = 15000
# Feature 207 iteration 003 T029 (FR-110; the reviewer session's rulings of 2027-01-01): A CAPTURE THAT CAN NEVER BE CHECKED
# IS SET ASIDE. A capture whose look-up ran out of the slice in this many hook runs is set aside as a refused capture is
# (renamed .refused, a 'refused' row in the landing's journal), and the human is told once, in an ordinary line. The runs
# are counted from the journal's 'not-finished' rows for that capture, and only such runs count: a run that left the
# capture for another reason (its message typed in that very step, its record not found yet, a busy ledger), and a run in
# which the slice was used by an earlier capture before this one was reached, write no such row. One named value.
$script:SpecrewItemDeferralLookupRunsBeforeSetAside = 3
$script:SpecrewBoundedLookup = $null
$script:SpecrewLookupNotFinishedMessage = 'specrew-lookup-not-finished'

function Get-SpecrewItemDeferralSetAsideLine {
    # 003 T029 (FR-110): the reviewer session's sentence for a capture set aside, word for word (wording ruled 2027-01-01). The
    # typed line is in single quotes, as the dispatcher's delivery test looks for it (DRIFT-024).
    [OutputType([string])]
    param([AllowNull()][AllowEmptyString()][string]$Typed)
    return ('Specrew could not check your line ''{0}'' in this long conversation, so nothing was deferred. Nothing you wrote is lost. To defer it, type the line again; if that also fails, start a fresh session in this project (not a resumed one) and type it there.' -f [string]$Typed)
}

function Assert-SpecrewBoundedLookupTime {
    # Throws when a bounded look-up is running and its slice is used; counts the cut, so that a caller can tell that one
    # happened below it even where the error was caught on the way up. Does nothing when no clock is set.
    $bounded = $script:SpecrewBoundedLookup
    if ($null -eq $bounded) { return }
    if ($bounded.Watch.ElapsedMilliseconds -ge $bounded.LimitMs) {
        $bounded.Cuts++
        throw [System.TimeoutException]::new($script:SpecrewLookupNotFinishedMessage)
    }
}

function Get-SpecrewBoundedLookupCuts {
    # How many times the running bounded look-up was cut so far; 0 when no clock is set.
    [OutputType([int])]
    param()
    $bounded = $script:SpecrewBoundedLookup
    if ($null -eq $bounded) { return 0 }
    return [int]$bounded.Cuts
}

function Get-SpecrewCitedTurnParsedWindow {
    # The window's parsed records and, beside each, the line it was parsed from (E79 part A3 keys an entry by that line).
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string]$TranscriptPath, [int]$MaxLines, [int]$MaxBytes)
    $info = [IO.FileInfo]::new($TranscriptPath)
    $key = '{0}|{1}|{2}|{3}|{4}' -f $info.FullName, $info.Length, $info.LastWriteTimeUtc.Ticks, $MaxLines, $MaxBytes
    if ($script:SpecrewCitedTurnParseCache.ContainsKey($key)) { return $script:SpecrewCitedTurnParseCache[$key] }
    $parsed = [System.Collections.Generic.List[object]]::new()
    $parsedLines = [System.Collections.Generic.List[string]]::new()
    # 003 T026 (FR-107): the bytes this window reads (as Get-SpecrewTranscriptTailLines takes them), against the limit of
    # the memos keyed by a whole line.
    $lineKeyed = ([long][Math]::Min([long]$info.Length, [long][Math]::Max(4096, $MaxBytes)) -le [long]$script:SpecrewCitedTurnLineKeyLimit)
    # 003 T028 (FR-109): the deadline of a bounded look-up is asked between lines. A cut pass leaves nothing behind: the
    # window is put in the cache only after the loop.
    $bounded = $script:SpecrewBoundedLookup
    foreach ($line in @(Get-SpecrewTranscriptTailLines -Path $TranscriptPath -MaxLines $MaxLines -MaxBytes $MaxBytes)) {
        if ($null -ne $bounded -and $bounded.Watch.ElapsedMilliseconds -ge $bounded.LimitMs) { Assert-SpecrewBoundedLookupTime }
        # 003 T026: blank by the line's own length and Trim, which is what the static IsNullOrWhiteSpace of the string
        # type answers for a string; asked once for every line of the file, the static call cost five times as much.
        if ($null -eq $line -or $line.Length -eq 0 -or $line.Trim().Length -eq 0) { continue }
        # Round D finding 1: an assistant record is never a cited turn and nothing reads it, so it is not parsed (the
        # substring is the record's own top-level type; inside a JSON string it would be escaped). On this project's 53 MB
        # transcript that is a third of the bytes.
        if ($line.Contains($script:SpecrewCitedTurnAssistantRecordLiteral)) { continue }
        $o = $null
        if (-not $lineKeyed) {
            try { $o = $line | ConvertFrom-Json -Depth 40 -ErrorAction Stop } catch { $o = $null }
            if ($null -eq $o) { continue }
        }
        elseif ($script:SpecrewCitedTurnLineParseMemo.TryGetValue($line, [ref]$o)) {
            if ([object]::ReferenceEquals($o, $script:SpecrewCitedTurnUnparsedLine)) { continue }
        }
        else {
            try { $o = $line | ConvertFrom-Json -Depth 40 -ErrorAction Stop } catch { $o = $null }
            if ($null -eq $o) { $o = $script:SpecrewCitedTurnUnparsedLine }
            if ($script:SpecrewCitedTurnLineParseMemoChars + $line.Length -gt $script:SpecrewCitedTurnLineKeyLimit) {
                $script:SpecrewCitedTurnLineParseMemo.Clear(); $script:SpecrewCitedTurnLineParseMemoChars = [long]0
            }
            $script:SpecrewCitedTurnLineParseMemo[$line] = $o
            $script:SpecrewCitedTurnLineParseMemoChars += $line.Length
            if ([object]::ReferenceEquals($o, $script:SpecrewCitedTurnUnparsedLine)) { continue }
        }
        $parsed.Add($o)
        $parsedLines.Add($line)
    }
    # 003 T026: LineKeyed says whether this window's lines are keys of the two memos; Walks holds what one walk over its
    # records built, for each caller host and identity kind (Read-SpecrewCitedTypedTurn), and lives as long as the window.
    $window = [pscustomobject]@{ Records = $parsed.ToArray(); Lines = $parsedLines.ToArray(); LineKeyed = $lineKeyed
        Walks = [System.Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal) }
    # Two windows (the tail and the whole file) of one transcript are the most a check needs; four leave room for a second.
    if ($script:SpecrewCitedTurnParseCache.Count -ge 4) { $script:SpecrewCitedTurnParseCache.Clear() }
    $script:SpecrewCitedTurnParseCache[$key] = $window
    return $window
}

function New-SpecrewCitedTurnEntryTemplate {
    # Feature 207 E79 part A3: the context-free part of one record's cited-turn entry, as Read-SpecrewCitedTypedTurn built it
    # inline before, or $null when the record makes no entry. The message ID of a Codex response_item comes from the window
    # (the turn_context before it) and is handed in. Returns { Props (the turn's fields, in order); Base; AsCited; Session;
    # Author }; the caller makes the turn object from Props.
    [OutputType([object])]
    param([Parameter(Mandatory)]$Object, [AllowEmptyString()][string]$EntryType, [AllowEmptyString()][string]$Uuid,
        [AllowEmptyString()][string]$HostKey, [AllowEmptyString()][string]$IdentityKind, [AllowEmptyString()][string]$CodexTurnId)
    $o = $Object
    $prop = { param($p, $n) if ($null -ne $p -and $p.PSObject.Properties[$n]) { $p.$n } else { $null } }
    $rp = Get-SpecrewConversationTurnRolePartsFromObject -Object $o
    if ($null -eq $rp -or [string]$rp.role -cne 'user') { return $null }
    $formatted = Format-SpecrewConversationTurnText -Turn $rp -Raw
    if ($null -eq $formatted) { return $null }
    $messageId = [string](& $prop $o 'promptId')
    if ([string]::IsNullOrWhiteSpace($messageId) -and $EntryType -ceq 'response_item') { $messageId = $CodexTurnId }
    if ([string]::IsNullOrWhiteSpace($messageId)) { return $null }
    # Co-review round 11 (finding 1): THE ENTRY'S HOST IS THE RECORD'S, NOT THE CALLER'S. The host is part of the act
    # identity, and the reader labelled each entry with the host it was told, so one Claude approval cited again as
    # codex (or with no host) had a second identity, and once spent it was recorded again. The entry's own shape
    # names its host (a Codex rollout's response_item, a Claude entry's promptId); an entry whose shape is the other
    # of those two hosts than the caller names is not this caller's message. A caller naming neither (no host, or the
    # handover's 'host' when nothing named one) reads every entry under its own host.
    $entryHost = if ($EntryType -ceq 'response_item') { 'codex' } else { 'claude' }
    if ($HostKey -cin @('claude', 'codex') -and $HostKey -cne $entryHost) { return $null }
    # Who wrote it, from the entry itself: Claude records origin.kind ('human', 'task-notification', ...) and marks
    # a sub-agent's entries isSidechain; the role/parts reader marks metadata and host envelopes as machinery.
    $origin = 'typed-user'
    if ([string]$rp.verdict_evidence -cne 'human') { $origin = 'host-injected' }
    $side = & $prop $o 'isSidechain'
    $sidechain = ($side -eq $true -or [string]$side -match '(?i)^\s*true\s*$')
    if ($sidechain) { $origin = 'host-injected' }
    $entryOrigin = & $prop $o 'origin'
    if ($null -ne $entryOrigin -and $null -ne (& $prop $entryOrigin 'kind') -and [string](& $prop $entryOrigin 'kind') -cne 'human') { $origin = 'host-injected' }
    # When the human typed it, as the host recorded it: the act is ordered by this, never by when a recovery ran.
    $entryTime = & $prop $o 'timestamp'
    $observedAt = if ($entryTime -is [datetime]) { $entryTime.ToUniversalTime().ToString('o') } elseif ($null -ne $entryTime) { [string]$entryTime } else { '' }
    # The turn's fields in the order they always had, each part written as the reader's own hashtable (the turn-author
    # guard reads a hashtable key as the reader's write), joined once rather than added member by member.
    $recordOriginKind = [string](& $prop $entryOrigin 'kind')
    $parts = @(
        [ordered]@{ host = $entryHost; message_id = $messageId; message_identity = $IdentityKind; origin = $origin; text = [string]$formatted.text; record_uuid = $Uuid; observed_at = $observedAt }
        $(if (Test-SpecrewConversationMetaFlag -Object $o) { [ordered]@{ is_compact_summary = $true } })
        # Round 3 of 203 iteration 002's review (finding-be18f96e95952c83): the sender check reads this; a sub-agent's
        # record is never the human's.
        $(if ($sidechain) { [ordered]@{ record_is_sidechain = $true } })
        # Feature 203 T013 (maintainer ruling 2026-11-12): the record's own word on who wrote it, for the classifier's
        # positive rule (turnOrigin human with promptSource typed or queued). Absent on older hosts.
        # Every field Get-SpecrewTranscriptRecordSender reads, each where the record has it (an older host has some or none).
        [ordered]@{ record_turn_origin = [string](& $prop $o 'turnOrigin'); record_prompt_source = [string](& $prop $o 'promptSource')
            record_origin_kind = $recordOriginKind; record_is_meta = (& $prop $o 'isMeta') }
        $(if ($recordOriginKind -ceq 'peer') { [ordered]@{ record_peer_name = [string](& $prop $entryOrigin 'name'); record_peer_address = [string](& $prop $entryOrigin 'from') } })
    )
    # Feature 207 iteration 003 T033 (FR-114): the text as the transcript holds it, kept only when it differs from the turn's
    # text by blanks or line breaks at its two ends and by nothing else. A workshop receipt written before T033 has its hash.
    $textAsHeld = @($rp.parts) -join "`n"
    if ($textAsHeld -cne [string]$formatted.text -and $textAsHeld.Trim() -ceq [string]$formatted.text) { $parts += [ordered]@{ text_as_held = $textAsHeld } }
    $props = [ordered]@{}
    foreach ($part in $parts) { if ($null -ne $part) { foreach ($field in $part.GetEnumerator()) { $props[$field.Key] = $field.Value } } }
    $turn = [pscustomobject]$props
    # The id-and-text key a caller with no host label computed, so its citation still finds the entry; the turn and
    # its identity keep the entry's own host.
    $asCited = [string](Get-SpecrewTypedActIdentity -Turn ([pscustomobject]@{ host = $HostKey; message_id = $messageId; text = [string]$formatted.text })).Identity
    return [pscustomobject]@{ Props = $props; Base = [string](Get-SpecrewTypedActIdentity -Turn $turn).Identity; AsCited = $asCited
        Session = [string](& $prop $o 'sessionId'); Author = (Get-SpecrewTranscriptTurnAuthor -Turn $turn) }
}

function Get-SpecrewReviewSignoffOverrideRoot {
    param([Parameter(Mandatory)][string]$ProjectRoot)
    return Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) '.specrew/review/signoff-gate'
}

function Get-SpecrewHumanAuthorityHash {
    param([AllowEmptyString()][string]$Text)
    return ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes([string]$Text)))).ToLowerInvariant()
}

function Get-SpecrewItemDeferralOccurrence {
    # Feature 207 E212: THE IDENTITY OF ONE TYPED ITEM DEFERRAL - the feature, the iteration, the item kind and id, the typed
    # turn and the text, hashed. The capture's file name, the landing journal's key, the Authorization Ref and the Decision ID
    # all come from it, so the same line typed for another feature or iteration is its own deferral, and one turn captured
    # twice is the same one. Before it they came from the text's hash alone, and the second feature's line overwrote the
    # landed capture and was skipped as landed. shared-governance.ps1 computes the same value
    # (Get-SpecrewItemDeferralOccurrenceHash), since the capture writer there may run beside an older copy of this module.
    param([AllowEmptyString()][string]$Feature, [AllowEmptyString()][string]$Iteration, [AllowEmptyString()][string]$ItemKind,
        [AllowEmptyString()][string]$Item, [AllowEmptyString()][string]$TurnIdentity, [AllowEmptyString()][string]$ResponseHash)
    return (Get-SpecrewHumanAuthorityHash -Text (@('item-deferral', $Feature, $Iteration, $ItemKind, $Item, $TurnIdentity, $ResponseHash) -join "`n"))
}

function ConvertTo-SpecrewHumanAuthoritySourceEvent {
    param([AllowNull()][string]$SourceEvent)
    $key = ([string]$SourceEvent).Trim().ToLowerInvariant() -replace '[-_]', ''
    switch ($key) {
        'userpromptsubmit' { return 'UserPromptSubmit' }
        'userpromptsubmitted' { return 'UserPromptSubmit' }
        'preinvocation' { return 'PreInvocation' }
        default { return $null }
    }
}

function Write-SpecrewReviewSignoffOverrideRequest {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][string]$TargetTreeId,
        [Parameter(Mandatory)][string]$CampaignId,
        [AllowNull()][string]$RunId,
        [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o'))
    )
    if ($TargetTreeId -cnotmatch '^[a-f0-9]{40,64}$') { throw 'review-signoff-override-request-tree-invalid' }
    if ($CampaignId -cnotmatch '^cmp-[a-z0-9][a-z0-9-]{1,190}$') { throw 'review-signoff-override-request-campaign-invalid' }
    $requestId = 'override-' + (Get-SpecrewHumanAuthorityHash -Text ($TargetTreeId + '|' + $CampaignId)).Substring(0, 24)
    $request = [pscustomobject][ordered]@{
        schema_version = '1.0'
        request_id = $requestId
        target_tree_id = $TargetTreeId
        campaign_id = $CampaignId
        run_id = [string]$RunId
        required_phrase = 'approved for partial review signoff - <why accepting partial coverage is safe>'
        created_at = $NowUtc
    }
    $root = Get-SpecrewReviewSignoffOverrideRoot -ProjectRoot $ProjectRoot
    [IO.Directory]::CreateDirectory($root) | Out-Null
    $path = Join-Path $root 'pending-override.json'
    $json = $request | ConvertTo-Json -Depth 8
    if (Get-Command Write-SpecrewFileAtomic -ErrorAction SilentlyContinue) { Write-SpecrewFileAtomic -Path $path -Content $json }
    else { [IO.File]::WriteAllText($path, $json, [Text.UTF8Encoding]::new($false)) }
    return $request
}

function Read-SpecrewReviewSignoffOverrideRequest {
    param([Parameter(Mandatory)][string]$ProjectRoot)
    $path = Join-Path (Get-SpecrewReviewSignoffOverrideRoot -ProjectRoot $ProjectRoot) 'pending-override.json'
    if (-not [IO.File]::Exists($path)) { return $null }
    $item = Get-Item -LiteralPath $path -ErrorAction Stop
    if ($item.Length -le 0 -or $item.Length -gt 65536) { throw 'review-signoff-override-request-size-invalid' }
    try { $request = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 8 -ErrorAction Stop }
    catch { throw 'review-signoff-override-request-json-invalid' }
    foreach ($name in @('schema_version', 'request_id', 'target_tree_id', 'campaign_id', 'required_phrase', 'created_at')) {
        $property = $request.PSObject.Properties[$name]
        if (-not $property -or [string]::IsNullOrWhiteSpace([string]$property.Value)) { throw "review-signoff-override-request-field-missing:$name" }
    }
    if ([string]$request.schema_version -cne '1.0') { throw 'review-signoff-override-request-schema-invalid' }
    if ([string]$request.target_tree_id -cnotmatch '^[a-f0-9]{40,64}$' -or
        [string]$request.campaign_id -cnotmatch '^cmp-[a-z0-9][a-z0-9-]{1,190}$') {
        throw 'review-signoff-override-request-identity-invalid'
    }
    $expectedRequestId = 'override-' + (Get-SpecrewHumanAuthorityHash -Text ([string]$request.target_tree_id + '|' + [string]$request.campaign_id)).Substring(0, 24)
    if ([string]$request.request_id -cne $expectedRequestId -or
        [string]$request.required_phrase -cne 'approved for partial review signoff - <why accepting partial coverage is safe>') {
        throw 'review-signoff-override-request-binding-invalid'
    }
    $createdAt = [DateTimeOffset]::MinValue
    if (-not [DateTimeOffset]::TryParse([string]$request.created_at, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind, [ref]$createdAt)) {
        throw 'review-signoff-override-request-time-invalid'
    }
    return $request
}

function Write-SpecrewReviewSignoffOverrideAuthorization {
    # SPECREW-AUTHORITY-CONTROL: partial-review-signoff
    <# Capture only from a genuine prompt-entry event and only while a tree-bound request exists. #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][string]$Response,
        [AllowNull()][string]$HostKind,
        [AllowNull()][string]$SourceEvent,
        # 203 T004 (FR-021): the typed act's identity; a later sign-off for the same request supersedes, never conflicts.
        [AllowNull()][string]$TurnIdentity,
        [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o'))
    )
    $event = ConvertTo-SpecrewHumanAuthoritySourceEvent -SourceEvent $SourceEvent
    if ($null -eq $event) { return $null }
    $trimmed = $Response.Trim()
    if ($trimmed -match '(?is)^\s*<(?:hook_prompt\b|task-notification\b|turn_aborted\b|system-reminder\b|environment_context\b)') { return $null }
    $match = [regex]::Match($trimmed, '(?is)^approved\s+for\s+partial\s+review\s+signoff\s*[-:]\s*(?<rationale>.+?)\s*$')
    if (-not $match.Success) { return $null }
    # Feature 203 T013 (maintainer ruling 2026-11-12; PRED-BETA4-022's class): THE REASON IS THE PHRASE'S OWN LINE, on every
    # host. DRIFT-199-I002-034 below left bounding it as a contract change; a pasted transcript that starts with the phrase,
    # on a host that cannot mark pastes, had every line after the dash read as the reason and was recorded. A message that
    # goes on past the phrase's line records nothing, and the human is told to send the one line again.
    if (Test-SpecrewAuthorityMessageContinues -Text $trimmed) {
        [Console]::Error.WriteLine("[specrew-authority] YOUR APPROVAL WAS NOT RECORDED. The phrase matched, but your message goes on past the phrase's line, and the reason must be on that same line. Nothing is wrong with your decision and nothing else has changed. Send the approval again as the WHOLE message, on one line: 'approved for partial review signoff - <why accepting it is safe>'.")
        try {
            $dropJournal = Join-Path $ProjectRoot '.specrew/runtime/authority-capture-drops.jsonl'
            $dropDir = Split-Path -Parent $dropJournal
            if ($dropDir -and -not (Test-Path -LiteralPath $dropDir)) { New-Item -ItemType Directory -Path $dropDir -Force | Out-Null }
            (([pscustomobject][ordered]@{ event = 'authority-phrase-matched-but-rejected'; phrase = 'review-signoff-partial-override'; reason = 'rationale-not-one-line'
                        line_count = (Get-SpecrewAuthorityMessageLineCount -Text $trimmed); recorded_at = $NowUtc
                        # Feature 203 T012 (FR-041): the refusal names the typed turn it refused.
                        turn_identity = [string]$TurnIdentity; turn_identity_source = $(if ([string]::IsNullOrWhiteSpace($TurnIdentity)) { '' } else { 'refused-message' }) }) | ConvertTo-Json -Compress) | Add-Content -LiteralPath $dropJournal -Encoding UTF8
        }
        catch { $null = $_ }
        return $null
    }
    # ONCE THE PHRASE HAS MATCHED, A REJECTION MUST SPEAK. (DRIFT-199-I002-034.)
    #
    # This is where a maintainer's valid approval was discarded in silence: the rationale group is read
    # with `(?is)` and no `m`, so it is EVERYTHING from the dash to the end of the message rather than the
    # sentence attached to the phrase. An approval followed by two further instruction paragraphs measured
    # 2193 characters, exceeded the cap, and `return $null` said nothing. The gate then refused with
    # `latest-result-not-current` - true, and about something else entirely - so the human retyped a phrase
    # that had never been wrong, twice.
    #
    # A phrase that did NOT match stays silent: that is ordinary conversation and announcing it would make
    # every message a diagnostic. A phrase that DID match and was then rejected is a human trying to
    # authorize something, and their attempt must never vanish. The message says what to do, not only what
    # happened - the standard that found this defect applies to its replacement.
    #
    # Bounding the rationale to its own paragraph is the better fix and is a change to what COUNTS as a
    # rationale, i.e. a contract change; it is beta4's, by the same rule that declined to widen the
    # binding-name pattern mid-batch (DRIFT-199-I002-029).
    $rationale = $match.Groups['rationale'].Value.Trim()
    if ($rationale.Length -lt 10 -or $rationale.Length -gt 2000) {
        $why = if ($rationale.Length -gt 2000) {
            ("the reason attached to it is too long ({0} characters; the limit is 2000). Note that everything after the dash counts, including anything you wrote further down the same message" -f $rationale.Length)
        }
        else {
            ("the reason attached to it is too short ({0} characters; at least 10 are needed)" -f $rationale.Length)
        }
        $line = ("[specrew-authority] YOUR APPROVAL WAS NOT RECORDED. The phrase matched, but {0}. Nothing is wrong with your decision and nothing else has changed. Send the approval again as the WHOLE message, with a short reason and nothing after it: 'approved for partial review signoff - <why accepting it is safe>'." -f $why)
        [Console]::Error.WriteLine($line)
        try {
            $dropJournal = Join-Path $ProjectRoot '.specrew/runtime/authority-capture-drops.jsonl'
            $dropDir = Split-Path -Parent $dropJournal
            if ($dropDir -and -not (Test-Path -LiteralPath $dropDir)) { New-Item -ItemType Directory -Path $dropDir -Force | Out-Null }
            (([pscustomobject][ordered]@{ event = 'authority-phrase-matched-but-rejected'; phrase = 'review-signoff-partial-override'; reason = $(if ($rationale.Length -gt 2000) { 'rationale-too-long' } else { 'rationale-too-short' }); rationale_length = $rationale.Length; recorded_at = $NowUtc
                        # Feature 203 T012 (FR-041): the refusal names the typed turn it refused.
                        turn_identity = [string]$TurnIdentity; turn_identity_source = $(if ([string]::IsNullOrWhiteSpace($TurnIdentity)) { '' } else { 'refused-message' }) }) | ConvertTo-Json -Compress) | Add-Content -LiteralPath $dropJournal -Encoding UTF8
        }
        catch { $null = $_ }
        return $null
    }
    $request = Read-SpecrewReviewSignoffOverrideRequest -ProjectRoot $ProjectRoot
    if ($null -eq $request) {
        # The phrase matched and there is nothing outstanding to authorize. Silence here would read to the
        # human exactly like the over-length drop did: an approval that vanished.
        [Console]::Error.WriteLine("[specrew-authority] YOUR APPROVAL WAS NOT RECORDED. The phrase matched, but no partial-coverage approval is currently outstanding for this project, so there was nothing for it to authorize. Nothing is wrong with your decision. Run the review command once to see whether it still refuses - if it does, it will name the approval it wants, and sending the phrase again straight afterwards will be recorded against it.")
        return $null
    }

    $fact = [pscustomobject][ordered]@{
        schema_version = '1.0'
        fact_type = 'review-signoff-partial-override'
        request_id = [string]$request.request_id
        target_tree_id = [string]$request.target_tree_id
        campaign_id = [string]$request.campaign_id
        run_id = [string]$request.run_id
        authority_kind = 'human'
        authorized_by = 'unattributed-human'
        verdict_text = $trimmed
        rationale = $rationale
        response_hash = Get-SpecrewHumanAuthorityHash -Text $trimmed
        evidence_source = 'hook-captured-user-prompt'
        source_event = $event
        host_kind = [string]$HostKind
        observed_at = $NowUtc
        turn_identity = [string]$TurnIdentity
    }
    $root = Get-SpecrewReviewSignoffOverrideRoot -ProjectRoot $ProjectRoot
    $factsRoot = Join-Path $root 'override-authorizations'
    [IO.Directory]::CreateDirectory($factsRoot) | Out-Null
    $path = Join-Path $factsRoot (([string]$request.request_id) + '.json')
    $json = $fact | ConvertTo-Json -Depth 8
    if ([IO.File]::Exists($path)) {
        try { $existing = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 8 -ErrorAction Stop }
        catch { throw 'review-signoff-override-authorization-json-invalid' }
        # 203 T004 (FR-021): a later typed sign-off for the same request is the human's newer reason. It replaces the
        # record, with the fact naming what it retired journalled first; the conflict below is for a writer with no
        # turn identity to tell the two apart.
        $succession = Resolve-SpecrewTypedActSupersession -Existing $existing -TurnIdentity $TurnIdentity -NowUtc $NowUtc `
            -JournalPath (Join-Path $root 'supersessions.jsonl') -FactType 'review-signoff-partial-override'
        if ($succession -cin @('same-act', 'keep-newer')) { return $existing }
        if ($succession -ceq 'refused') { return $null }
        if ($succession -ceq 'superseded') {
            if (Get-Command Write-SpecrewFileAtomic -ErrorAction SilentlyContinue) { Write-SpecrewFileAtomic -Path $path -Content $json }
            else { [IO.File]::WriteAllText($path, $json, [Text.UTF8Encoding]::new($false)) }
            return $fact
        }
        $sameAuthority =
            [string]$existing.schema_version -ceq [string]$fact.schema_version -and
            [string]$existing.fact_type -ceq [string]$fact.fact_type -and
            [string]$existing.request_id -ceq [string]$fact.request_id -and
            [string]$existing.target_tree_id -ceq [string]$fact.target_tree_id -and
            [string]$existing.campaign_id -ceq [string]$fact.campaign_id -and
            [string]$existing.authority_kind -ceq 'human' -and
            [string]$existing.verdict_text -ceq [string]$fact.verdict_text -and
            [string]$existing.rationale -ceq [string]$fact.rationale -and
            [string]$existing.response_hash -ceq [string]$fact.response_hash -and
            [string]$existing.evidence_source -ceq [string]$fact.evidence_source -and
            [string]$existing.source_event -ceq [string]$fact.source_event
        if (-not $sameAuthority) {
            throw 'review-signoff-override-authorization-conflict'
        }
        return $existing
    }
    else {
        $stream = [IO.File]::Open($path, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::Read)
        try {
            $bytes = [Text.UTF8Encoding]::new($false).GetBytes($json)
            $stream.Write($bytes, 0, $bytes.Length)
            $stream.Flush($true)
        }
        finally { $stream.Dispose() }
    }
    return $fact
}

function Get-SpecrewReviewSignoffOverrideAuthorization {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][string]$ExpectedTargetTreeId,
        [Parameter(Mandatory)][string]$ExpectedCampaignId
    )
    $request = Read-SpecrewReviewSignoffOverrideRequest -ProjectRoot $ProjectRoot
    if ($null -eq $request -or [string]$request.target_tree_id -cne $ExpectedTargetTreeId -or [string]$request.campaign_id -cne $ExpectedCampaignId) { return $null }
    $path = Join-Path (Join-Path (Get-SpecrewReviewSignoffOverrideRoot -ProjectRoot $ProjectRoot) 'override-authorizations') (([string]$request.request_id) + '.json')
    if (-not [IO.File]::Exists($path)) { return $null }
    $item = Get-Item -LiteralPath $path -ErrorAction Stop
    if ($item.Length -le 0 -or $item.Length -gt 65536) { throw 'review-signoff-override-authorization-size-invalid' }
    try { $fact = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 8 -ErrorAction Stop }
    catch { throw 'review-signoff-override-authorization-json-invalid' }
    foreach ($name in @('schema_version', 'fact_type', 'request_id', 'target_tree_id', 'campaign_id', 'authority_kind', 'authorized_by', 'verdict_text', 'rationale', 'response_hash', 'evidence_source', 'source_event', 'observed_at')) {
        $property = $fact.PSObject.Properties[$name]
        if (-not $property -or [string]::IsNullOrWhiteSpace([string]$property.Value)) { throw "review-signoff-override-authorization-field-missing:$name" }
    }
    if ([string]$fact.schema_version -cne '1.0' -or [string]$fact.fact_type -cne 'review-signoff-partial-override' -or
        [string]$fact.request_id -cne [string]$request.request_id -or [string]$fact.target_tree_id -cne $ExpectedTargetTreeId -or
        [string]$fact.campaign_id -cne $ExpectedCampaignId -or [string]$fact.authority_kind -cne 'human' -or
        [string]$fact.evidence_source -cne 'hook-captured-user-prompt' -or
        [string]$fact.source_event -cnotin @('UserPromptSubmit', 'PreInvocation')) { return $null }
    $storedRationale = [string]$fact.rationale
    $storedVerdict = [string]$fact.verdict_text
    $storedMatch = [regex]::Match($storedVerdict, '(?is)^approved\s+for\s+partial\s+review\s+signoff\s*[-:]\s*(?<rationale>.+?)\s*$')
    if (-not $storedMatch.Success -or $storedMatch.Groups['rationale'].Value.Trim() -cne $storedRationale -or
        [string]$fact.response_hash -cne (Get-SpecrewHumanAuthorityHash -Text $storedVerdict) -or
        $storedRationale.Length -lt 10 -or $storedRationale.Length -gt 2000) {
        throw 'review-signoff-override-authorization-content-invalid'
    }
    $observedAt = [DateTimeOffset]::MinValue
    if (-not [DateTimeOffset]::TryParse([string]$fact.observed_at, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind, [ref]$observedAt)) {
        throw 'review-signoff-override-authorization-time-invalid'
    }
    # Feature 203 T013 (B5F-066): used only when the human typed it.
    if (-not (Test-SpecrewAuthorizationRecordSender -ProjectRoot $ProjectRoot -Record $fact -Purpose 'partial sign-off')) { return $null }
    return $fact
}

# ===================================================================================================
# W44 (2026-08-22, maintainer ruling): ROUND APPROVAL IS A TYPED PHRASE, LIKE EVERY OTHER AUTHORITY.
#
# The human's role in this system is authorization, not operation. Boundary verdicts, partial signoff
# and workshop repair are all typed phrases captured from the conversation, with the agent operating
# the machinery afterwards. Round approval alone demanded the human execute a CLI command - the W36
# split, now ruled wrong: telling a human in a conversation to go run `specrew review --live
# --approve-round` is inconsistent with the system's own model, and it failed as UX the first day
# (the bash-PATH seam).
#
# So: the human types `approved for review round`; the hook captures it here, from the human's own
# prompt entry, exactly as the partial-signoff override above is captured; and the agent then runs the
# command carrying that captured phrase as its authority. An agent invoking --approve-round with no
# captured phrase is refused. A human invoking it from their own terminal - outside any agent session -
# is still self-evidently authorized: the invocation IS the approving act, performed by the human.
# ===================================================================================================

function Get-SpecrewAuthorityApprovalLine {
    # W56 / round-15 finding (DRIFT-199-I001-125): THE APPROVAL LIVES ON ITS OWN LINE.
    #
    # Every authority recognizer used to collapse all whitespace BEFORE deciding, so a paragraph
    # break became an ordinary space and a real approval followed by an instruction block read as
    # arbitrary prose after the phrase - refused, forcing the human to type a second bare message.
    # Measured live: the maintainer's approval, refused, with the round it authorized never run.
    #
    # This returns the approval's own line, whitespace-normalized: everything before the first line
    # break. Within it, the closed tail, the deferral scan and the interrogative test apply exactly
    # as before - a same-line condition ("..., once the tests pass") still defers, which is round
    # 14's guarantee. What follows a line break is an instruction BLOCK and is not scanned, the same
    # doctrine the boundary-verdict recognizer already applies across a sentence break.
    [OutputType([string])]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return '' }
    $firstLine = ([regex]::Split($Text, '\r\n|\n|\r', 2))[0]
    return (($firstLine -replace '\s+', ' ').Trim())
}

function Test-SpecrewAuthorityMessageContinues {
    # A VERDICT IS ONE LINE (PRED-BETA4-022, the sharpest authority-corruption case in the beta4 record):
    # the phrase, plus at most the documented same-line instruction form. W56 made every recognizer decide
    # on the phrase's own line so an instruction BLOCK below it would not refuse the approval - and that
    # is exactly how a 136-line Copilot transcript from ANOTHER project, pasted into a reviewer session
    # with the human's typed phrase still at its top, was minted here as a live review-round approval,
    # twice, under two encodings. The first line matched; the other 135 were never looked at. A message
    # that continues past its first line into non-empty content is not a verdict, whatever its first
    # line says; it is refused, and the refusal is disclosed so the human retypes ONE line.
    [OutputType([bool])]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $false }
    # The INSTANCE Split takes a count; the static three-argument form reads a RegexOptions there and
    # splits everything, which made "the rest" mean line two alone (found by W56's own blank-line case).
    $parts = [regex]::new('\r\n|\n|\r').Split($Text.Trim(), 2)
    if ($parts.Count -lt 2) { return $false }
    return (-not [string]::IsNullOrWhiteSpace([string]$parts[1]))
}

function Get-SpecrewAuthorityMessageLineCount {
    [OutputType([int])]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return 0 }
    return @([regex]::Split($Text.Trim(), '\r\n|\n|\r')).Count
}

# Feature 202 iteration 002, T018 (FR-029, DA-3; B4F-125): THE FORM A TYPED APPROVAL MAY TAKE.
#
# The one-line rule (PRED-BETA4-022) exists because a pasted transcript with the phrase at its top was once recorded as an
# approval, and on a host that cannot tell a paste from typing it is the only safe rule. It also refused the maintainer's
# own `approved for allowance reset`, typed on its own line below a paste of their own notes (B4F-125 a). Claude marks a
# paste in the message itself, so there the rule is exact: nothing inside a paste counts, and a phrase leading its own
# line outside every paste is an approval, whatever typed text surrounds it. A paste is marked only by an opening and a
# closing tag carrying the same ID, so a closing tag quoted inside a paste never ends it, and an opening tag that is never
# closed makes everything after it pasted. On every host, a message carrying more than one verdict option is a quoted
# menu - the crew's own options, copied back - and never an approval.
$script:SpecrewMachineryEnvelopeLinePattern = '(?im)^\s*</?(?:hook_prompt|task-notification|turn_aborted|system-reminder|environment_context|command-name|local-command|bash-stdout)\b'
$script:SpecrewVerdictOptionLinePattern = '^(?:approv(?:e|ed)\s+for\b|changes\s+needed\s*:|discuss\s+prompt\b|stop\s+the\s+review\s+here\b|abandon\s+this\s+review\s+campaign\b|continue\s+without\s+coverage\b|hold\s+implementation\s+here\b|withdraw\s+the\s+approval\b)'

# THE OBSERVED PASTE-SIZE BOUNDARY (T018). Claude tags a paste only above a size, so untagged text is typing only while it
# is small. Measured on this project's Claude transcripts (2026-10-18): the smallest of 26 tagged pastes was 675 characters
# over 9 lines, and no untagged multi-line human message appears at all. Untagged text past either limit cannot be told
# from an untagged paste, so the one-line rule decides it - which is what keeps a large pasted transcript with the phrase
# at its top refused on Claude as well (PRED-BETA4-022).
$script:SpecrewTypedTextMaxLines = 8

# Feature 203 T013 (B5F-064): the wrapper Claude Code puts around another session's message when it delivers it as a prompt
# (tests/fixtures/hook-payloads/claude/peer-message). The same text rule is in Claude's host binding and the dispatcher's
# defaults, so the prompt hook gives such a prompt origin host-injected.
$script:SpecrewPeerMessagePattern = '(?s)^\s*(?:Another Claude session sent a message:\s*)?<cross-session-message\b'
$script:SpecrewTypedTextMaxChars = 674

function Test-SpecrewHostMarksPastes {
    # The hosts whose recorded payloads mark a paste in the message (Claude's `<pasted_content id="N">`). Every other
    # host keeps "the phrase alone" until a recorded payload shows how it marks one.
    [OutputType([bool])]
    param([AllowNull()][string]$HostKind)
    return ((([string]$HostKind).Trim().ToLowerInvariant()) -ceq 'claude')
}

function Remove-SpecrewPairedPastes {
    # The human's own text: every paste removed. A paste runs from `<pasted_content id="N">` to the first
    # `</pasted_content id="N">` with the SAME ID after it; an opening tag never closed runs to the end of the message.
    [OutputType([string])]
    param([AllowNull()][AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return '' }
    $rest = $Text
    $kept = New-Object System.Text.StringBuilder
    while ($true) {
        $open = [regex]::Match($rest, '<pasted_content\s+id="(?<id>[^"]+)"\s*>')
        if (-not $open.Success) { [void]$kept.Append($rest); break }
        [void]$kept.Append($rest.Substring(0, $open.Index))
        $closeTag = '</pasted_content id="' + $open.Groups['id'].Value + '">'
        $close = $rest.IndexOf($closeTag, $open.Index + $open.Length, [StringComparison]::Ordinal)
        if ($close -lt 0) { break }
        [void]$kept.Append([Environment]::NewLine)
        $rest = $rest.Substring($close + $closeTag.Length)
    }
    return $kept.ToString()
}

# Feature 207 E79 part A6 (the reviewer session's ruling, 13:22 local, 12 Dec): THE APPROVAL FORM OF ONE TEXT IS READ ONCE A
# PROCESS. The reading is pure: it depends on the text, on whether the host marks pastes, on the patterns and limits below,
# and on which recognizer functions are loaded. All of those are the key, so a recognizer loaded, removed or replaced
# between two readings gives a new reading. Each call gets its own copy, so a caller that changes its form cannot change
# the next caller's. Bounded at 16M key characters; the memory is cleared when it would pass that.
if (-not (Get-Variable -Name SpecrewApprovalFormMemo -Scope Script -ErrorAction SilentlyContinue)) {
    $script:SpecrewApprovalFormMemo = [System.Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
    $script:SpecrewApprovalFormMemoChars = 0
}

function Resolve-SpecrewApprovalForm {
    # The remembered reading of Resolve-SpecrewApprovalFormReading (below), keyed by everything that reading reads.
    [OutputType([pscustomobject])]
    param([AllowNull()][AllowEmptyString()][string]$Text, [AllowNull()][string]$HostKind)
    if ([string]::IsNullOrWhiteSpace($Text)) { return (Resolve-SpecrewApprovalFormReading -Text $Text -HostKind $HostKind) }
    $id = { param($fn) [string][System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($fn) }
    $key = (@(
            ([string]$HostKind).Trim().ToLowerInvariant(), [string][bool](Test-SpecrewHostMarksPastes -HostKind $HostKind),
            [string]$script:SpecrewMachineryEnvelopeLinePattern, [string]$script:SpecrewVerdictOptionLinePattern,
            [string]$script:SpecrewTypedTextMaxLines, [string]$script:SpecrewTypedTextMaxChars, [string]$script:SpecrewAuthorityContextReversalPattern,
            (& $id ${function:Resolve-SpecrewApprovalFormReading}), (& $id ${function:Remove-SpecrewPairedPastes}), (& $id ${function:ConvertTo-SpecrewVerdictOptionText}),
            (& $id ${function:Get-SpecrewTypedAuthorityShape}), (& $id ${function:Test-SpecrewApprovalWithdrawalPhrase}), (& $id ${function:Test-SpecrewReviewRoundApprovalPhrase}),
            (& $id ${function:Test-SpecrewPauseDecisionPhrase}), (& $id ${function:Test-SpecrewAllowanceResetPhrase}), (& $id ${function:Test-SpecrewCoverageDeferralPhrase}),
            (& $id ${function:Test-SpecrewAuthorityContextQualifies}), (& $id ${function:Test-SpecrewConditionalDeferralClause})) -join [char]0) + [char]0 + $Text
    $kept = $null
    if (-not $script:SpecrewApprovalFormMemo.TryGetValue($key, [ref]$kept)) {
        $kept = Resolve-SpecrewApprovalFormReading -Text $Text -HostKind $HostKind
        if ($null -eq $kept) { return $null }
        if ($script:SpecrewApprovalFormMemoChars + $key.Length -gt 16MB) { $script:SpecrewApprovalFormMemo.Clear(); $script:SpecrewApprovalFormMemoChars = 0 }
        $script:SpecrewApprovalFormMemo[$key] = [pscustomobject]@{ Text = [string]$kept.Text; Reason = [string]$kept.Reason; Options = [string[]]@($kept.Options) }
        $script:SpecrewApprovalFormMemoChars += $key.Length
        $kept = $script:SpecrewApprovalFormMemo[$key]
    }
    return [pscustomobject]@{ Text = [string]$kept.Text; Reason = [string]$kept.Reason; Options = @($kept.Options) }
}

function Resolve-SpecrewApprovalFormReading {
    # What the recognizers decide on. { Text; Reason; Options }: Reason 'quoted-menu' when the human's own text carries
    # more than one verdict option and one of them is a typed authority phrase (Text unchanged, so nothing mints); on a
    # host that marks pastes, Text is the one authority line outside every paste, or the text with its pastes removed.
    # Reason 'machinery-envelope' when the human's own text is wrapped in a host envelope, and 'qualified' when the typed
    # text beside the one authority line carries a condition or a reversal (Text is then left multi-line, so it refuses).
    # Anywhere else Text is the message unchanged, and the one-line rule decides.
    [OutputType([pscustomobject])]
    param([AllowNull()][AllowEmptyString()][string]$Text, [AllowNull()][string]$HostKind)
    $result = [pscustomobject]@{ Text = [string]$Text; Reason = ''; Options = @() }
    if ([string]::IsNullOrWhiteSpace($Text)) { return $result }
    $marks = Test-SpecrewHostMarksPastes -HostKind $HostKind
    $outside = if ($marks) { Remove-SpecrewPairedPastes -Text $Text } else { [string]$Text }
    # Co-review round 5 (iteration 002): text the host or the machinery wrapped in one of its envelopes is never reduced to
    # the authority line inside it. Every writer refuses an envelope at the start of the message; reduced, the envelope was
    # gone before any writer saw it, and '<hook_prompt>' around 'approved for review round' recorded a human approval.
    # Co-review round 6: looked for in the human's own text, outside every paste. A pasted log that quoted a
    # '<system-reminder>' line hid the approval typed below it, and no refusal said so.
    if ($outside -match $script:SpecrewMachineryEnvelopeLinePattern) { $result.Reason = 'machinery-envelope'; return $result }
    $lines = @([regex]::Split($outside, '\r\n|\n|\r') | ForEach-Object { (($_ -replace '\s+', ' ').Trim()) } | Where-Object { $_ })
    $shapeOf = { param([string]$Line) if (Get-Command Get-SpecrewTypedAuthorityShape -ErrorAction SilentlyContinue) { Get-SpecrewTypedAuthorityShape -Text $Line } else { $null } }
    # Co-review round 6: an option is an option whatever it is wrapped in. A menu copied with its bullets, quote marks,
    # numbers or inline code had one counted option, so it was not a quoted menu and its approval line was recorded.
    $options = @($lines | ForEach-Object { ConvertTo-SpecrewVerdictOptionText -Line $_ } | Where-Object { $_ -match $script:SpecrewVerdictOptionLinePattern } | Select-Object -Unique)
    $authorityLines = @($lines | Where-Object { $null -ne (& $shapeOf $_) })
    if ($options.Count -ge 2 -and $authorityLines.Count -ge 1) {
        $result.Reason = 'quoted-menu'; $result.Options = $options
        return $result
    }
    # Co-review round 6: THE OTHER TYPED LINES CAN QUALIFY THE APPROVAL. Reduced to its line, 'approved for review round'
    # above 'provided the security checks pass' reached the writer with nothing after it, so the condition every writer
    # refuses on the same line was never seen and the round was spendable at once. When the typed text beside the line
    # carries a condition or a reversal, the message is not reduced, and the one-line rule refuses it by name.
    # Co-review round 8: on every host. Looked for only where the host marks pastes, the condition reached the partial
    # sign-off writer unrefused on Codex and Copilot, and that writer reads every line after its dash as the reason.
    $others = @($lines | Where-Object { $null -eq (& $shapeOf $_) })
    $qualified = ($authorityLines.Count -eq 1 -and $others.Count -gt 0 -and (Test-SpecrewAuthorityContextQualifies -Text ($others -join ' ')))
    # Feature 203 T013 (maintainer ruling 2026-11-12; PRED-BETA4-022's class): a partial sign-off is the human's whole typed text,
    # on every host. Its reason is the phrase's own line, so any other typed line beside it - text typed on after it, or a
    # paste Copilot and Codex cannot mark - is never reduced away: the message is refused by name and the human retypes it.
    if (-not $qualified -and $authorityLines.Count -eq 1 -and $others.Count -gt 0) {
        $authorityShape = & $shapeOf ([string]$authorityLines[0])
        if ($null -ne $authorityShape -and [string]$authorityShape.Kind -ceq 'partial-review-signoff') { $qualified = $true }
    }
    if ($marks) {
        $typedSized = ($lines.Count -le $script:SpecrewTypedTextMaxLines -and $outside.Trim().Length -le $script:SpecrewTypedTextMaxChars)
        if ($typedSized -and $authorityLines.Count -eq 1 -and -not $qualified) { $result.Text = [string]$authorityLines[0] }
        elseif ($typedSized -and $qualified) { $result.Text = $outside.Trim(); $result.Reason = 'qualified' }
        elseif ($outside -cne [string]$Text) { $result.Text = $outside.Trim() }
    }
    elseif ($qualified) { $result.Reason = 'qualified' }
    return $result
}

function ConvertTo-SpecrewVerdictOptionText {
    # One line as an option reads: lower-cased, its list, quote and number markers and its inline emphasis or code marks
    # removed, as the turn's meaning lines are read.
    [OutputType([string])]
    param([AllowNull()][AllowEmptyString()][string]$Line)
    $text = ([string]$Line).Trim().ToLowerInvariant()
    $previous = $null
    while ($text -cne $previous) {
        $previous = $text
        $text = ($text -replace '^(?:[-*+>]\s+|>|\d+[.)]\s+|[`*_~"''“”]+)', '').TrimStart()
    }
    return $text
}

# A condition or reversal in the typed text beside an approval line: the clauses the writers refuse after the phrase on its
# own line (Test-SpecrewConditionalDeferralClause, and the reversals the round writer names).
$script:SpecrewAuthorityContextReversalPattern = '\b(?:do\s*not|don''t|dont|never|not\s+yet|no\s+longer|cancel|withdraw|revoke|rescind|retract|hold\s+off|stand\s+down|stop|abort|wait|scratch\s+that|never\s+mind|nevermind|actually\s+(?:stop|no|not)|disregard|ignore\s+that|only)\b'

function Test-SpecrewAuthorityContextQualifies {
    [OutputType([bool])]
    param([AllowNull()][AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $false }
    $lower = $Text.ToLowerInvariant()
    if (Test-SpecrewConditionalDeferralClause -Text $lower) { return $true }
    return [bool]($lower -match $script:SpecrewAuthorityContextReversalPattern)
}

function Get-SpecrewAuthorityMultiLineRefusal {
    # THE SWEEP BEHIND THE DISCLOSURE. Runs the minting recognizers that carry the one-line rule and
    # names the first that refused THIS text for continuing past its line - so the drop writer below
    # and the prompt-entry disclosure read one answer, in one place, and a recognizer added later
    # joins the table here rather than growing its own copy (the W66 lesson, again).
    #
    # The WITHDRAWAL is deliberately absent: it REMOVES authority, and its recognizer's own doctrine
    # is that a false negative runs a review the human said to stop. The one-line rule bounds what
    # MINTS; refusing a multi-line withdrawal would fail open.
    #
    # T018 (FR-029, DA-3): decided on the approval form - a quoted menu is refused as one, on every host, and on a host
    # that marks pastes the one-line rule applies to the human's own text, outside every paste.
    [OutputType([pscustomobject])]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Text, [AllowNull()][string]$HostKind)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    $form = Resolve-SpecrewApprovalForm -Text $Text -HostKind $HostKind
    if ([string]$form.Reason -ceq 'quoted-menu') {
        $menuShape = $null
        foreach ($option in @($form.Options)) { if (Get-Command Get-SpecrewTypedAuthorityShape -ErrorAction SilentlyContinue) { $menuShape = Get-SpecrewTypedAuthorityShape -Text $option }; if ($null -ne $menuShape) { break } }
        return [pscustomobject]@{
            Kind      = if ($null -ne $menuShape) { [string]$menuShape.Kind } else { 'approval' }
            FirstLine = (Get-SpecrewAuthorityApprovalLine -Text $Text)
            LineCount = (Get-SpecrewAuthorityMessageLineCount -Text $Text)
            Retype    = if ($null -ne $menuShape) { [string]$menuShape.Retype } else { [string]@($form.Options)[0] }
            Reason    = 'quoted-menu'
            Options   = @($form.Options)
            HostKind  = [string]$HostKind
        }
    }
    $Text = [string]$form.Text
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    $table = @(
        @{ Kind = 'review-round-approval'; Fn = 'Test-SpecrewReviewRoundApprovalPhrase'; Retype = 'approved for review round' }
        @{ Kind = 'pause-decision'; Fn = 'Test-SpecrewPauseDecisionPhrase'; Retype = 'stop the review here (or: abandon this review campaign)' }
        @{ Kind = 'allowance-reset'; Fn = 'Test-SpecrewAllowanceResetPhrase'; Retype = 'approved for allowance reset' }
        @{ Kind = 'coverage-deferral'; Fn = 'Test-SpecrewCoverageDeferralPhrase'; Retype = 'continue without coverage until the review phase' }
    )
    foreach ($row in $table) {
        if (-not (Get-Command ([string]$row.Fn) -ErrorAction SilentlyContinue)) { continue }
        $r = $null
        try { $r = & ([string]$row.Fn) -Text $Text } catch { $r = $null }
        if ($null -eq $r -or [bool]$r.Matched) { continue }
        if (-not $r.PSObject.Properties['Reason'] -or [string]$r.Reason -cne 'multi-line-refused') { continue }
        return [pscustomobject]@{
            Kind      = [string]$row.Kind
            FirstLine = (Get-SpecrewAuthorityApprovalLine -Text $Text)
            LineCount = (Get-SpecrewAuthorityMessageLineCount -Text $Text)
            Retype    = [string]$row.Retype
            Reason    = 'multi-line'
            Options   = @()
            HostKind  = [string]$HostKind
        }
    }
    # Feature 207 round 16 (the reviewer session's ruling, 07:2x local, 25 Dec): A LINE COUNTS ONLY ALONE IN ITS OWN MESSAGE, AND
    # A REFUSAL IS ALWAYS SAID. The review-stop lines and the item deferral had the one-line rule and no voice: a reply that
    # went on past such a line recorded nothing at a budget, dispute or host stop and nobody was told, and at a judgment stop
    # it was taken for the stop's answer. They join this sweep, so the classifier refuses the reply at every stop
    # (not-standalone, reported) and the turn says so. One recognizer: the first line of the human's own text is asked of
    # the two shape functions, and the line breaks are the ones they refuse.
    $ownLines = @([regex]::Split($Text.Trim(), '\r\n|[\r\n\v\f\u0085\u2028\u2029]'))
    if ($ownLines.Count -gt 1 -and -not [string]::IsNullOrWhiteSpace((@($ownLines | Select-Object -Skip 1) -join ''))) {
        $ownFirst = (([string]$ownLines[0]) -replace '\s+', ' ').Trim()
        $ownKind = ''
        if ((Get-Command Get-SpecrewStopAnswerShape -ErrorAction SilentlyContinue) -and $null -ne (Get-SpecrewStopAnswerShape -Text $ownFirst)) { $ownKind = 'stop-answer' }
        elseif ((Get-Command Get-SpecrewItemDeferralShape -ErrorAction SilentlyContinue) -and $null -ne (Get-SpecrewItemDeferralShape -Text $ownFirst)) { $ownKind = 'item-deferral' }
        if ($ownKind -cne '') {
            return [pscustomobject]@{
                Kind      = $ownKind
                FirstLine = $ownFirst
                LineCount = 1 + @($ownLines | Select-Object -Skip 1 | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }).Count
                Retype    = $ownFirst
                Reason    = 'multi-line'
                Options   = @()
                HostKind  = [string]$HostKind
            }
        }
    }
    # T018 (FR-029): on a host that marks no pastes the phrase must stand alone, wherever it sits in the message. A phrase
    # on a later line - typed below a paste the host cannot mark, as in B4F-125 - is refused with that reason, not
    # passed over in silence because the first line was something else. Co-review round 6: the same on a host that marks
    # pastes when the typed text beside the phrase qualifies it, so a condition typed above the phrase is refused by name too.
    if (((-not (Test-SpecrewHostMarksPastes -HostKind $HostKind)) -or [string]$form.Reason -ceq 'qualified') -and (Get-SpecrewAuthorityMessageLineCount -Text $Text) -gt 1 -and
        (Get-Command Get-SpecrewTypedAuthorityShape -ErrorAction SilentlyContinue)) {
        foreach ($line in @([regex]::Split($Text, '\r\n|\n|\r') | ForEach-Object { (($_ -replace '\s+', ' ').Trim()) } | Where-Object { $_ })) {
            $lineShape = Get-SpecrewTypedAuthorityShape -Text $line
            if ($null -eq $lineShape -or [string]$lineShape.Kind -ceq 'approval-withdrawal') { continue }
            return [pscustomobject]@{
                Kind      = [string]$lineShape.Kind
                FirstLine = $line
                LineCount = (Get-SpecrewAuthorityMessageLineCount -Text $Text)
                Retype    = [string]$lineShape.Retype
                Reason    = 'multi-line'
                Options   = @()
                HostKind  = [string]$HostKind
            }
        }
    }
    return $null
}

function Get-SpecrewAuthorityMultiLineDisclosure {
    # The sentence the human reads. It names what was refused, why, and the ONE move that clears it,
    # in the words the docs use - the refusal standard (B4F-009 family, B4F-064), not a code word.
    [OutputType([string])]
    param([Parameter(Mandatory)][pscustomobject]$Refusal)
    $reason = if ($Refusal.PSObject.Properties['Reason']) { [string]$Refusal.Reason } else { 'multi-line' }
    if ($reason -ceq 'quoted-menu') {
        $quoted = (@($Refusal.Options) | Select-Object -First 3 | ForEach-Object { "'" + $(if ($_.Length -gt 60) { $_.Substring(0, 57) + '...' } else { $_ }) + "'" }) -join ', '
        return ("Specrew: your reply was received but NOT recorded as a {0}. It carries more than one verdict option ({1}), so it reads as a quoted menu, not a choice. Nothing you wrote is lost and no authority was changed. To record your choice, send it on its own line: '{2}'." -f $Refusal.Kind, $quoted, $Refusal.Retype)
    }
    $shown = [string]$Refusal.FirstLine
    if ($shown.Length -gt 80) { $shown = $shown.Substring(0, 77) + '...' }
    # Feature 207 round 16: a line that answers a review stop, and an item deferral, in the human's words (the wording is the
    # reviewer session's, 07:2x local, 25 Dec). No same-line instruction form exists for these, so none is offered.
    if ([string]$Refusal.Kind -cin @('stop-answer', 'item-deferral')) {
        $reads = if ([string]$Refusal.Kind -ceq 'item-deferral') { 'a deferral of a task, requirement or hardening concern' } else { 'an answer to the review stop' }
        $nothing = if ([string]$Refusal.Kind -ceq 'item-deferral') { 'deferred' } else { 'deferred, dropped, fixed or allowed' }
        return ("Specrew: your reply was received but NOT recorded. Its first line reads as {0} ('{1}'), but the message has {2} more line(s), and such a line counts only when it is alone in its own message. Nothing was {3}, and nothing else changed. To use the line, send it alone. To answer in your own words, send your answer without that line at the top." -f $reads, $shown, ([int]$Refusal.LineCount - 1), $nothing)
    }
    $refusalHost = if ($Refusal.PSObject.Properties['HostKind']) { [string]$Refusal.HostKind } else { '' }
    if (-not [string]::IsNullOrWhiteSpace($refusalHost) -and -not (Test-SpecrewHostMarksPastes -HostKind $refusalHost)) {
        return ("Specrew: your reply was received but NOT recorded as a {0}. Its first line is '{1}', but the message continues for {2} more line(s), and on this host Specrew cannot tell a paste from typing, so a verdict is ONE line - the phrase alone, or the phrase with a same-line instruction after a dash. Nothing you wrote is lost and no authority was changed. To record it, send a message that is exactly one line: '{3}' or '{3} - <your instructions>'." -f $Refusal.Kind, $shown, ([int]$Refusal.LineCount - 1), $Refusal.Retype)
    }
    return ("Specrew: your reply was received but NOT recorded as a {0}. Its first line is '{1}', but the message continues for {2} more line(s), and a verdict is ONE line - the phrase alone, or the phrase with a same-line instruction after a dash. A pasted transcript or a block of notes under the phrase is not a verdict. Nothing you wrote is lost and no authority was changed. To record it, send a message that is exactly one line: '{3}' or '{3} - <your instructions>'." -f $Refusal.Kind, $shown, ([int]$Refusal.LineCount - 1), $Refusal.Retype)
}

function Write-SpecrewAuthorityMultiLineDrop {
    # The disclosure half of the one-line rule: a refusal nobody can see is B4F-043's silence again.
    # Same journal and event the partial-signoff override uses for "the phrase matched and was then
    # rejected" (DRIFT-199-I002-034), because that is exactly what this is; plus the stderr line for
    # hosts that surface it. Returns the disclosure sentence so the prompt-entry provider can put it
    # in the turn, where the human actually reads. Fail-open: never breaks the end of a turn.
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][pscustomobject]$Refusal,
        [AllowNull()][string]$HostKind,
        [AllowNull()][string]$SourceEvent,
        # Feature 203 T012 (FR-041): the typed turn whose message was refused.
        [AllowNull()][AllowEmptyString()][string]$TurnIdentity = '',
        [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o'))
    )
    $message = Get-SpecrewAuthorityMultiLineDisclosure -Refusal $Refusal
    try {
        $dropJournal = Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) '.specrew/runtime/authority-capture-drops.jsonl'
        $dropDir = Split-Path -Parent $dropJournal
        if ($dropDir -and -not (Test-Path -LiteralPath $dropDir)) { New-Item -ItemType Directory -Path $dropDir -Force | Out-Null }
        $shown = [string]$Refusal.FirstLine
        if ($shown.Length -gt 80) { $shown = $shown.Substring(0, 77) + '...' }
        (([pscustomobject][ordered]@{
                event = 'authority-phrase-matched-but-rejected'; phrase = [string]$Refusal.Kind
                reason = $(if ($Refusal.PSObject.Properties['Reason'] -and -not [string]::IsNullOrWhiteSpace([string]$Refusal.Reason)) { [string]$Refusal.Reason } else { 'multi-line' })
                first_line = $shown; line_count = [int]$Refusal.LineCount
                host_kind = [string]$HostKind; source_event = [string]$SourceEvent; recorded_at = $NowUtc
                turn_identity = [string]$TurnIdentity; turn_identity_source = $(if ([string]::IsNullOrWhiteSpace($TurnIdentity)) { '' } else { 'refused-message' })
                fix = $(if ([string]$Refusal.Kind -cin @('stop-answer', 'item-deferral')) { "send the line alone in its own message: '{0}'" -f [string]$Refusal.Retype }
                    else { "send exactly one line: '{0}' or '{0} - <your instructions>'" -f [string]$Refusal.Retype })
            }) | ConvertTo-Json -Compress) | Add-Content -LiteralPath $dropJournal -Encoding UTF8
        [Console]::Error.WriteLine(("[specrew-authority] YOUR {0} WAS NOT RECORDED. {1}" -f ([string]$Refusal.Kind).ToUpperInvariant().Replace('-', ' '), $message))
    }
    catch { $null = $_ }
    return $message
}

function Get-SpecrewReviewRoundApprovalRoot {
    # Feature 203 T008: the per-round approval is gone; the folder keeps the question-UI observation (W54) beside it.
    param([Parameter(Mandatory)][string]$ProjectRoot)
    return Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) '.specrew/review/round-approval'
}

function Get-SpecrewQuestionUiObservationPath {
    # W54: lives BESIDE the round-approval store because it is that family's diagnostic - never
    # authority. The directory is already review runtime evidence (untracked by ruling).
    param([Parameter(Mandatory)][string]$ProjectRoot)
    return Join-Path (Get-SpecrewReviewRoundApprovalRoot -ProjectRoot $ProjectRoot) 'question-ui-observation.json'
}

function Write-SpecrewQuestionUiPhraseObservation {
    # W54 (maintainer ruling, 2026-08-24): an authority phrase that arrived through a question-UI
    # tool is visible in the transcript only as a tool result, and capture rightly refuses it by
    # typed-turns doctrine - but silently, so the agent re-asks through the same tool and the human
    # answers the same question again (measured: three asks for one decision on the KeyContextAI
    # walk). This records the OBSERVATION so the refusal downstream can name the actual cause and
    # remedy. It is a diagnostic fact: nothing reads it as approval, and a genuine typed capture
    # clears it.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][ValidateSet('review-round-approval', 'allowance-reset', 'coverage-deferral')][string]$PhraseKind,
        [AllowNull()][string]$HostKind,
        [AllowNull()][string]$SourceEvent,
        [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o'))
    )
    $path = Get-SpecrewQuestionUiObservationPath -ProjectRoot $ProjectRoot
    $dir = Split-Path -Parent $path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $fact = [pscustomobject][ordered]@{
        schema_version = '1.0'; fact_type = 'question-ui-phrase-observation'
        phrase_kind = $PhraseKind; host_kind = [string]$HostKind; source_event = [string]$SourceEvent
        observed_at = $NowUtc
    }
    $json = $fact | ConvertTo-Json -Depth 4
    try {
        if (Get-Command Write-SpecrewFileAtomic -ErrorAction SilentlyContinue) { Write-SpecrewFileAtomic -Path $path -Content $json }
        else { [IO.File]::WriteAllText($path, $json, [Text.UTF8Encoding]::new($false)) }
    }
    catch { return $null }
    return $fact
}

function Get-SpecrewQuestionUiPhraseObservation {
    # The standing observation, or $null. Shape-validated the way every store reader here is; an
    # unreadable file is treated as absent, and absent just means the refusal names no picker cause.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ProjectRoot)
    $path = Get-SpecrewQuestionUiObservationPath -ProjectRoot $ProjectRoot
    if (-not [IO.File]::Exists($path)) { return $null }
    $fact = $null
    try { $fact = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 4 -ErrorAction Stop } catch { return $null }
    foreach ($name in @('fact_type', 'phrase_kind', 'observed_at')) {
        $property = $fact.PSObject.Properties[$name]
        if (-not $property -or [string]::IsNullOrWhiteSpace([string]$property.Value)) { return $null }
    }
    if ([string]$fact.fact_type -cne 'question-ui-phrase-observation') { return $null }
    return $fact
}

function Clear-SpecrewQuestionUiPhraseObservation {
    # Called by the authority writers on a successful mint: once the human typed the phrase in the
    # chat, the picker diagnosis is history, not standing state.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ProjectRoot)
    $path = Get-SpecrewQuestionUiObservationPath -ProjectRoot $ProjectRoot
    try { if ([IO.File]::Exists($path)) { [IO.File]::Delete($path) } } catch { $null = $_ }
}

function Get-SpecrewAgentSessionSignalNames {
    # The env signals that mean "this process is running inside an agent session". MIRRORS the per-host
    # sets in HandoverStore's Get-SpecrewRuntimeHostFromEnv - a parity test pins the two together, so a
    # host added there without being added here fails a guard instead of silently bypassing this check.
    # Credential-only vars are excluded for the same reason they are excluded there.
    return @(
        'CODEX_SESSION_ID', 'OPENAI_CODEX_CLI',
        'CLAUDECODE', 'CLAUDE_CODE_SESSION_ID', 'CLAUDE_PROJECT_DIR',
        'COPILOT_AGENT_SESSION_ID', 'COPILOT_CLI', 'COPILOT_CLI_BINARY_VERSION',
        'CURSOR_AGENT', 'CURSOR_TRACE_ID',
        'ANTIGRAVITY_SESSION_ID'
    )
}

function Test-SpecrewInsideAgentSession {
    # $true when any live host session variable is present. This is a GOVERNANCE discriminator, not a
    # security boundary: it tells an honestly-behaving invocation which authority rules apply. The
    # !-prefix case - the human running the command inside a session - shares this environment; it is
    # handled by the capture recognizing the human's own typed invocation as the approving act.
    [OutputType([bool])]
    param()
    foreach ($name in (Get-SpecrewAgentSessionSignalNames)) {
        if (-not [string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($name))) { return $true }
    }
    return $false
}

function Test-SpecrewReviewRoundApprovalPhrase {
    # Conservative, in the verdict-token tradition: only a CLEAR approving act matches, and anything
    # ambiguous falls through to "not an approval" so the caller asks rather than invents.
    #
    # Two shapes qualify:
    #   1. The typed phrase: "approved for review round" (leading-anchored; "a"/"one"/"another"/"a
    #      fresh" allowed; instructions may FOLLOW a delimiter). Interrogatives and deferrals are not
    #      approvals.
    #   2. The human's own invocation: a message that IS the approve-round command ("! specrew review
    #      --live --approve-round"). A human typing the command with the flag is performing the act the
    #      flag names - this is what keeps the !-prefix path working from inside a session. It must be
    #      essentially the whole message: a QUESTION about the command, or prose around it, is not it.
    [OutputType([pscustomobject])]
    param([AllowNull()][AllowEmptyString()][string]$Text)

    $r = [pscustomobject]@{ Matched = $false; Kind = $null; Phrase = $null; Reason = $null }
    if ([string]::IsNullOrWhiteSpace($Text)) { return $r }
    $trimmed = $Text.Trim()
    # Machinery envelopes are not human turns, whatever they contain.
    if ($trimmed -match '(?is)^\s*<(?:hook_prompt\b|task-notification\b|turn_aborted\b|system-reminder\b|environment_context\b|command-name\b|local-command\b|bash-stdout\b)') { return $r }

    # W56 decided on the approval's OWN LINE so that "approved for review round?" is still deliberation
    # while a question in a FOLLOWING block is a follow-up. PRED-BETA4-022 narrows what a following block
    # may be: nothing. A verdict is one line; a message that continues is refused, by reason, below.
    $lower = (Get-SpecrewAuthorityApprovalLine -Text $trimmed).ToLowerInvariant()
    if ([string]::IsNullOrWhiteSpace($lower)) { return $r }
    if ($lower.EndsWith('?')) { return $r }

    # Shape 1: the typed phrase, leading-anchored so mentions and teaching ("reply with approved for
    # review round") never match.
    $anchor = [regex]::Match($lower, '^\s*(?:(?:yes|confirmed)\s*[,;:\-]\s*)?(?:(?:i|we)\s+)?approv(?:e|ed)\s+(?:for\s+)?(?:a\s+|one\s+|another\s+|a\s+fresh\s+)?review\s+round\b')
    if ($anchor.Success) {
        if (Test-SpecrewAuthorityMessageContinues -Text $trimmed) { $r.Reason = 'multi-line-refused'; return $r }
        $tail = $lower.Substring($anchor.Length)
        # Closed tail: nothing, or a delimiter followed by instructions. Arbitrary prose directly after
        # the phrase ("...review round seems premature") is not the phrase.
        if ([string]::IsNullOrWhiteSpace($tail) -or $tail -match '^\s*[-,.;:]') {
            # A deferral or negation anywhere in the TAIL still defers. Round-14 finding
            # (DRIFT-199-I001-123): the first cut split the tail on the delimiter and inspected
            # element ZERO - empty by construction for a delimited tail - so "approved for review
            # round, once the tests pass" minted immediately and could spend a round before the
            # stated condition held. This is SPEND authority: the conservative floor scans the whole
            # tail, and a false negative costs the human one plain retype, never a spent round.
            $negated = ($lower -match '^\s*(?:do\s*not|do\s+not|never|not\s+yet|hold\s+off|wait|stop)\b') -or
                ($tail -match '\b(?:do\s*not|don''t|dont|never|not\s+yet|no\s+longer|cancel|withdraw|revoke|rescind|retract|hold\s+off|stand\s+down|stop|abort|scratch\s+that|never\s+mind|nevermind|actually\s+(?:stop|no|not)|disregard|ignore\s+that)\b')
            if (-not (Test-SpecrewConditionalDeferralClause -Text $tail) -and -not $negated) {
                $r.Matched = $true; $r.Kind = 'typed-phrase'; $r.Phrase = $trimmed
                return $r
            }
        }
        return $r
    }

    # Shape 2: the human's own invocation. Single-line, the whole message, carrying the flag.
    if ($trimmed -notmatch '[\r\n]' -and
        $lower -match '^!?\s*(?:pwsh\s+[^|;&]*)?specrew(?:\.ps1)?\s+review\b[^|;&]*--approve-round\b[^|;&]*$') {
        $r.Matched = $true; $r.Kind = 'self-invocation'; $r.Phrase = $trimmed
        return $r
    }
    return $r
}

function Test-SpecrewTypedActReplacesRecord {
    # B4F-137 (202 iteration 002): AN APPROVAL THE HUMAN TYPES IS NEVER FOLDED INTO AN OLDER TURN-END RECORD.
    #
    # The writers below return an unspent record with the same text as "the same act", so a duplicate never mints twice.
    # But a record the turn-end path recovered from the transcript is not this typed message: with message identity
    # (T017) the turn-end path never re-offers a message the message hook recorded, so a typed approval reaching a writer
    # that already holds a turn-end record is a NEWER act. Returning the old record kept its provenance - an approval
    # left from an earlier double record, observed 43 hours old, then authorized the step the human had just typed. The
    # typed act replaces it, so the stored approval carries the evidence of the act that authorizes it.
    [OutputType([bool])]
    param([AllowNull()]$Existing, [AllowNull()]$Fact)
    if ($null -eq $Existing -or $null -eq $Fact) { return $false }
    # A record that has already become a grant keeps it: its minted_ref is how ownership is joined (W61), and an
    # undelivered attempt keeps the entitlement it carries.
    if ($Existing.PSObject.Properties['minted_ref'] -and -not [string]::IsNullOrWhiteSpace([string]$Existing.minted_ref)) { return $false }
    $existingSource = if ($Existing.PSObject.Properties['evidence_source']) { [string]$Existing.evidence_source } else { '' }
    return ([string]$Fact.evidence_source -ceq 'hook-captured-user-prompt' -and $existingSource -cne 'hook-captured-user-prompt')
}

function Resolve-SpecrewTypedActSupersession {
    # 203 T004 (FR-021; tasks.md: "the same rule covers the top-up, the coverage deferral and the partial sign-off"): A
    # NEWER TYPED ACT SUPERSEDES; IT NEVER FOLDS. The round approval's rule, for a writer that holds one record of its
    # kind. Given the held record and the new act's turn identity:
    #   legacy     - nothing to compare (no record, no identity, or the record is spent): the writer's own rule applies;
    #   same-act   - the same message re-offered: return the held record;
    #   keep-newer - an older message reaching the writer late (a recovery path): return the held record;
    #   superseded - a different, later message: the fact naming what it retires is journalled; write the new record;
    #   refused    - the fact could not be journalled, so the held record must not vanish unexplained: write nothing.
    [OutputType([string])]
    param(
        [AllowNull()]$Existing,
        [AllowNull()][AllowEmptyString()][string]$TurnIdentity,
        [Parameter(Mandatory)][string]$NowUtc,
        [Parameter(Mandatory)][string]$JournalPath,
        [Parameter(Mandatory)][string]$FactType
    )
    if ($null -eq $Existing -or [string]::IsNullOrWhiteSpace($TurnIdentity)) { return 'legacy' }
    $existingTurn = if ($Existing.PSObject.Properties['turn_identity']) { [string]$Existing.turn_identity } else { '' }
    $existingAt = if ($Existing.PSObject.Properties['observed_at']) { ConvertTo-SpecrewAuthorityInstant -Value $Existing.observed_at } else { $null }
    $newAt = ConvertTo-SpecrewAuthorityInstant -Value $NowUtc
    $olderThanHeld = ($existingTurn -cne $TurnIdentity -and $null -ne $existingAt -and $null -ne $newAt -and $newAt -lt $existingAt)
    # Co-review round 9 (finding 2): THE ORDER HOLDS WHATEVER THE HELD RECORD'S STATE. Checked only for an unspent record,
    # an older message recovered after the newer one was spent replaced it as a fresh, unspent approval.
    if ($Existing.PSObject.Properties['spent_at'] -and -not [string]::IsNullOrWhiteSpace([string]$Existing.spent_at)) {
        if ($olderThanHeld) { return 'keep-newer' }
        return 'legacy'
    }
    if ($existingTurn -ceq $TurnIdentity) { return 'same-act' }
    if ($olderThanHeld) { return 'keep-newer' }
    $fact = [pscustomobject][ordered]@{
        schema_version = '1.0'; fact_type = ($FactType + '-superseded'); authority_kind = 'human'
        # The instant, rendered round-trip: a [string] cast of a parsed date drops its offset (W60).
        superseded_observed_at = if ($null -ne $existingAt) { ([DateTimeOffset]$existingAt).ToUniversalTime().ToString('o') } else { '' }
        superseded_turn_identity = $existingTurn
        superseded_by_observed_at = $NowUtc
        superseded_by_turn_identity = [string]$TurnIdentity
        observed_at = $NowUtc
    }
    try {
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($JournalPath)) | Out-Null
        Add-Content -LiteralPath $JournalPath -Value ($fact | ConvertTo-Json -Compress -Depth 8) -Encoding UTF8 -ErrorAction Stop
    }
    catch { return 'refused' }
    return 'superseded'
}

function Get-SpecrewAuthorityFlagPhraseMap {
    # W76 (maintainer finding, 2026-08-27): ONE TABLE PAIRING EACH AUTHORITY FLAG WITH THE PHRASE THAT
    # ACTUALLY AUTHORIZES IT - read by the advisories that print them AND by the audit that checks them.
    #
    # This exists because the audit could not see a surface it was written to police. W44 swept
    # `--approve-round`; W49 extended the sweep to `--pause-choice`; the exhaustion advisory naming
    # `--remediate allowance-reset` was written afterwards and nobody added it to the sweep's hand-kept
    # list. **So the standing check PASSED while the surface violated the rule that check enforces**,
    # and it reached a human: a downstream agent read the advisory and relayed the flag, correctly,
    # because that is what Specrew told it to say.
    #
    # A LIST THE AUDITOR KEEPS CAN ONLY CATCH WHAT ITS AUTHOR REMEMBERED. The audit now derives its
    # flags from the surfaces themselves and resolves each against this table; a flag with no entry is
    # a decision someone must make, not a gap that passes quietly. Adding a flag here is the one step
    # that makes both the advisory and its audit correct at once - the enumerated-versus-derived lesson
    # from the self-leak firewall, arriving in the surface sweep.
    #
    # A flag is IN THIS TABLE when running it carries a human's typed authority. Flags that carry no
    # authority - `--live`, `--run-id`, `--ack-reason`, `--host` - are listed as exempt below, with the
    # reason, so "not authority-bearing" is also a recorded decision rather than an omission.
    [OutputType([hashtable])]
    param()
    return @{
        '--pause-choice'              = 'stop the review here'
        '--remediate allowance-reset' = 'approved for allowance reset'
    }
}

function Get-SpecrewNonAuthorityFlagExemptions {
    # Flags that appear in reader-facing text and carry NO human authority, each with the reason it is
    # exempt. Kept beside the authority table so the audit can tell "not authority" from "forgotten",
    # which is the distinction the sweep could not previously make.
    [OutputType([hashtable])]
    param()
    return @{
        '--live'            = 'selects the live engine; authorizes nothing'
        '--run-id'          = 'names an existing run; authorizes nothing'
        '--ack-reason'      = 'carries the human''s stated reason, and is refused without the typed phrase that authorizes the act'
        '--host'            = 'selects the reviewer harness; authorizes nothing'
        '--project-path'    = 'locates the project; authorizes nothing'
        '--json'            = 'output shape; authorizes nothing'
        '--remediate'       = 'the bare flag names a remediation FAMILY; each authority-bearing member is listed in the authority table by its full form'
        '--feature'         = 'selects which feature to act on; authorizes nothing'
        '--iteration'       = 'selects which iteration to act on; authorizes nothing'
        '--quiet'           = 'suppresses output; authorizes nothing'
        '--open'            = 'opens a rendered artifact for reading; authorizes nothing'
        '--baseline-ref'    = 'names a comparison point; authorizes nothing'
        '--checkpoint-id'   = 'names an existing checkpoint; authorizes nothing'
        '--reconcile-run'   = 'repairs bookkeeping for a run that already happened; grants no new round'
        '--reconcile'       = 'repairs bookkeeping; grants nothing'
        '--timeout-seconds' = 'bounds how long a reviewer may run; authorizes nothing'
        '--scope'           = 'narrows what is examined; authorizes nothing'
        '--list-hosts'      = 'prints the reviewer catalogue; authorizes nothing'
        '--ack-degraded'    = 'acknowledges a degraded runtime so the reason is recorded; it does not authorize a review, and the typed phrase is still required to run one'
        '--flag'            = 'appears only as prose about flags in general, never as a command to run'
        '--dispute'         = 'the crew raises a review stop for the human to decide; it decides and authorizes nothing itself'
        '--reason'          = 'carries the crew''s reason for a dispute, shown to the human at the stop; authorizes nothing'
        '--propose-defer'   = 'the crew raises a review stop proposing a deferral; only the human''s typed defer line moves the finding'
        '--to'              = 'names where a proposed deferral would go; authorizes nothing'
        '--ask'             = 'the crew raises a review stop asking the human a question; authorizes nothing'
        '--record-fix'      = 'the crew records which commit fixed a finding; the finding stays unreviewed, and only a round or the human''s typed line decides it'
        '--commit'          = 'names the commit that fixed a finding; authorizes nothing'
        '--authorization-ref' = 'LABELS where an approval came from; it records provenance and explicitly does not stand in for one. Its own advisory says so, and the gate says command-line identity fields are not authority.'
    }
}

function Get-SpecrewTypedTurnIdentity {
    # W69 (maintainer ruling, 2026-08-26): THE TURN IS THE ACT; THE PHRASE IS ONLY ITS CONTENT.
    #
    # typed-turns-v1 is not changed by this, it is COMPLETED. Its stated rule is that only a real human
    # turn mints authority; the unstated half - never needed until the Stop backstop began re-offering
    # turns - is that each turn mints AT MOST ONCE, EVER. Content was always a proxy for identity, and
    # the backstop is exactly where the proxy fails: the same turn arrives again at the end of every
    # assistant turn, identical in every byte, and nothing about the phrase can tell that apart from a
    # human typing it a second time.
    #
    # Identity is POSITION + CONTENT + ARRIVAL, hashed to one stable id per host. Position and arrival
    # come from the turn as the host delivered it; a genuine retype lands at a different position with
    # a different arrival and is therefore a different act, which is the property that keeps the rule
    # from wedging anyone.
    #
    # Feature 202 iteration 002, T017 (FR-027, DA-2; B4F-127): ONE MESSAGE, ONE KEY. When the host gives the
    # message its own ID - Claude's `prompt_id`, which its transcript entry carries as `promptId`, and Codex's
    # `turn_id` - that ID IS the identity, and the path that saw the message is not part of it. W71 accepted "at
    # most two mints per utterance" because the hosts shared no per-turn id; Claude and Codex do, so the message
    # hook and every later turn end now compute the same key, and the exhausted-turn check below admits only the
    # first. Position and arrival stay as the identity for a host that sends no message ID.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Response,
        [AllowEmptyString()][AllowNull()][string]$HostKind,
        [AllowEmptyString()][AllowNull()][string]$SourceEvent,
        [AllowEmptyString()][AllowNull()][string]$TurnPosition,
        [AllowEmptyString()][AllowNull()][string]$TurnArrival,
        [AllowEmptyString()][AllowNull()][string]$MessageId
    )
    if ([string]::IsNullOrWhiteSpace($Response)) { return '' }
    if (-not [string]::IsNullOrWhiteSpace($MessageId)) {
        return (Get-SpecrewHumanAuthorityHash -Text (@('message-id', [string]$HostKind, ([string]$MessageId).Trim()) -join '|'))
    }
    $parts = @(
        [string]$HostKind
        [string]$SourceEvent
        [string]$TurnPosition
        [string]$TurnArrival
        (Get-SpecrewHumanAuthorityHash -Text ([string]$Response))
    ) -join '|'
    return (Get-SpecrewHumanAuthorityHash -Text $parts)
}

function Get-SpecrewExhaustedTurnLedgerPath {
    param([Parameter(Mandatory)][string]$ProjectRoot)
    return (Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) '.specrew/authority/exhausted-turns.jsonl')
}

function Test-SpecrewTypedTurnExhausted {
    # Has this turn already minted? Append-only ledger, read as a set.
    #
    # FAILS CLOSED on an unreadable ledger, and that direction is deliberate: the cost of a false
    # "exhausted" is that the human types the phrase again, while the cost of a false "fresh" is a
    # forged authority. This is the same call made for the withdrawal journal in W68, for the same
    # reason.
    #
    # W70 / round-27 finding: A TORN LINE IS NOT A LINE TO SKIP. The reader used to `continue` past
    # anything it could not parse, so an interrupted append - the exact failure the two-phase write
    # below exists to survive - produced the false-fresh answer this ledger exists to prevent. A record
    # it cannot read is a turn it cannot rule out.
    #
    # W71 (maintainer ruling, 2026-08-26): SAME CHANNEL ONLY. THE SECOND CHANNEL IS OBSERVED, NOT
    # BLOCKED.
    #
    # W70 tried to make one utterance exhaust BOTH channels by matching content + host. Round 28
    # returned two findings against it that contradict each other - one that it suppressed a genuinely
    # later retype forever (a WEDGE, with no recovery, exactly when the backstop is needed), one that
    # it still let a double mint through when the ledger write failed. The ruling names what that
    # contradiction actually is: **not two defects, but the guess failing to be an identity, stated
    # twice.** These hosts share no per-turn id; prompt-entry has an event clock, Stop has a transcript
    # index. Everything built on top of that was a heuristic wearing an identity's clothes.
    #
    # THE RESIDUAL, WITH ITS SIZE STATED, because the size is what makes it acceptable: same-channel
    # exhaustion means each channel mints AT MOST ONCE per utterance, so a dual-event host yields AT
    # MOST TWO mints from one typed act. Bounded. The pre-W69 hole was unlimited. And it is a
    # SPEND-ACCOUNTING cost rather than a forgery - the human did approve a round; the machinery may
    # grant a second one.
    #
    # The double mint is RECORDED as an observation by the router, so beta4 gets field data on how
    # often two channels carry one utterance rather than speculation. Visibility was the right answer
    # to the exhaustion gap and to the picker gap; it is the right answer here.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][AllowEmptyString()][string]$TurnId,
        [AllowEmptyString()][AllowNull()][string]$ContentHash,
        [AllowEmptyString()][AllowNull()][string]$HostKind,
        [AllowEmptyString()][AllowNull()][string]$SourceEvent
    )
    if ([string]::IsNullOrWhiteSpace($TurnId)) { return $false }
    $path = Get-SpecrewExhaustedTurnLedgerPath -ProjectRoot $ProjectRoot
    if (-not [IO.File]::Exists($path)) { return $false }
    try {
        foreach ($line in [IO.File]::ReadAllLines($path)) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            $entry = $null
            try { $entry = $line | ConvertFrom-Json -Depth 6 -ErrorAction Stop } catch { $entry = $null }
            # W75 / round-31 finding: A TORN LINE IS SKIPPED, AND RECORDED. NOT "every turn is exhausted".
            #
            # THE DISTINCTION I MISSED IN W70 AND REPEATED IN W72, and it is the sharpest form of the
            # wedge-versus-spend trade in this project:
            #
            #   Failing closed on "should this ACT be authorized" is SAFETY.
            #   Failing closed on "can this PROJECT ever be authorized again" is an OUTAGE.
            #
            # Returning $true here answered the second question. One interrupted append and the project
            # accepted no further approval, pause, reset or withdrawal - permanently, with retyping
            # powerless and the refusal contract forbidding a hand-edit of the store. The trigger is a
            # Ctrl+C at the wrong moment.
            #
            # An unreadable line's turn_id is unknowable, so it can neither confirm nor deny exhaustion
            # of the turn being asked about. The bounded cost of skipping it is one possible re-mint of
            # whatever it recorded; the cost of the alternative is an ungovernable project.
            if ($null -eq $entry -or -not $entry.PSObject.Properties['turn_id']) {
                if (Get-Command Write-SpecrewAuthorityLedgerDamageObservation -ErrorAction SilentlyContinue) {
                    Write-SpecrewAuthorityLedgerDamageObservation -ProjectRoot $ProjectRoot -Journal 'exhausted-turns.jsonl' | Out-Null
                }
                continue
            }
            if ([string]$entry.turn_id -ceq [string]$TurnId) { return $true }
        }
    }
    catch { return $true }
    return $false
}

function Get-SpecrewCrossChannelMint {
    # Did ANOTHER channel already mint this content on this host? Returns the earlier ledger entry, or
    # $null. This ANSWERS A QUESTION; it does not gate anything - W71 removed the gate because the
    # match is not an identity. It exists so the router can record what it saw.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][AllowEmptyString()][string]$ContentHash,
        [AllowEmptyString()][AllowNull()][string]$HostKind,
        [AllowEmptyString()][AllowNull()][string]$SourceEvent
    )
    if ([string]::IsNullOrWhiteSpace($ContentHash)) { return $null }
    $path = Get-SpecrewExhaustedTurnLedgerPath -ProjectRoot $ProjectRoot
    if (-not [IO.File]::Exists($path)) { return $null }
    $thisChannel = if ((([string]$SourceEvent).Trim().ToLowerInvariant()) -in @('stop', 'stop-transcript')) { 'stop' } else { 'prompt-entry' }
    try {
        foreach ($line in [IO.File]::ReadAllLines($path)) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            $entry = $null
            try { $entry = $line | ConvertFrom-Json -Depth 6 -ErrorAction Stop } catch { continue }
            if ($null -eq $entry -or -not $entry.PSObject.Properties['content_hash']) { continue }
            if ([string]$entry.fact_type -cne 'typed-turn-exhausted') { continue }
            if ([string]$entry.content_hash -cne [string]$ContentHash) { continue }
            if (-not $entry.PSObject.Properties['minted'] -or [string]::IsNullOrWhiteSpace([string]$entry.minted)) { continue }
            $entryHost = if ($entry.PSObject.Properties['host_kind']) { [string]$entry.host_kind } else { '' }
            if ($entryHost -cne [string]$HostKind) { continue }
            $entrySource = if ($entry.PSObject.Properties['source_event']) { [string]$entry.source_event } else { '' }
            $entryChannel = if (($entrySource.Trim().ToLowerInvariant()) -in @('stop', 'stop-transcript')) { 'stop' } else { 'prompt-entry' }
            if ($entryChannel -ceq $thisChannel) { continue }
            return $entry
        }
    }
    catch { return $null }
    return $null
}

function Write-SpecrewCrossChannelMintObservation {
    # A DIAGNOSTIC FACT, never authority - the same standing as the W54 picker observation. It records
    # that one typed utterance was minted by both channels, which is the bounded residual W71 accepts,
    # so its real-world rate can be measured instead of argued about.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][AllowEmptyString()][string]$TurnId,
        [Parameter(Mandatory)][AllowEmptyString()][string]$ContentHash,
        [AllowEmptyString()][AllowNull()][string]$HostKind,
        [AllowEmptyString()][AllowNull()][string]$SourceEvent,
        [AllowEmptyString()][AllowNull()][string]$PriorTurnId,
        [AllowEmptyString()][AllowNull()][string]$PriorSourceEvent,
        [AllowEmptyString()][AllowNull()][string]$MintedWriters,
        [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o'))
    )
    $path = Get-SpecrewExhaustedTurnLedgerPath -ProjectRoot $ProjectRoot
    try {
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path)) | Out-Null
        $entry = [pscustomobject][ordered]@{
            schema_version = '1.0'; fact_type = 'cross-channel-double-mint'; authority_kind = 'none'
            turn_id = [string]$TurnId; content_hash = [string]$ContentHash
            host_kind = [string]$HostKind; source_event = [string]$SourceEvent
            prior_turn_id = [string]$PriorTurnId; prior_source_event = [string]$PriorSourceEvent
            minted = [string]$MintedWriters; observed_at = $NowUtc
        }
        Add-Content -LiteralPath $path -Value ($entry | ConvertTo-Json -Compress -Depth 6) -Encoding UTF8 -ErrorAction Stop
        return $true
    }
    catch { return $false }
}

function Write-SpecrewAuthorityLedgerDamageObservation {
    # W75 / round-31 finding: a DIAGNOSTIC fact, never authority - the same standing as the W54 picker
    # observation and the W71 double-mint one. It records that a journal lost a record, so that
    # skipping the torn line does not trade an outage for an invisible hole.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Journal,
        [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o'))
    )
    $path = Get-SpecrewExhaustedTurnLedgerPath -ProjectRoot $ProjectRoot
    try {
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path)) | Out-Null
        # Once per journal, not once per read: this is consulted on every turn, and a damaged file
        # would otherwise append forever.
        if ([IO.File]::Exists($path)) {
            foreach ($existing in [IO.File]::ReadAllLines($path)) {
                if ([string]$existing -match 'authority-ledger-damaged' -and [string]$existing -match [regex]::Escape($Journal)) { return $true }
            }
        }
        $entry = [pscustomobject][ordered]@{
            schema_version = '1.0'; fact_type = 'authority-ledger-damaged'; authority_kind = 'none'
            journal = [string]$Journal; observed_at = $NowUtc
            detail = 'A record in this journal could not be read - almost always an append interrupted mid-write. It is skipped rather than treated as every future act, because refusing everything would leave a project that can never be authorized again.'
        }
        Add-Content -LiteralPath $path -Value ($entry | ConvertTo-Json -Compress -Depth 6) -Encoding UTF8 -ErrorAction Stop
        return $true
    }
    catch { return $false }
}

function Get-SpecrewTypedAuthorityShape {
    # Feature 202 iteration 002, T017 (FR-027): which typed authority, if any, this text IS - the minting
    # recognizers, matched as their writers would match them. Used only to REPORT a message a host's single
    # recording path did not record; it never mints.
    #
    # Co-review round 1 (iteration 002): EVERY act the router's writers mint is shaped here, and the retype is the act
    # the human typed - a missed `abandon this review campaign` is never answered with `stop the review here`, whose
    # consequence is different. A withdrawal is shaped too, because it is the one act whose loss fails OPEN.
    [OutputType([pscustomobject])]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    $trimmed = $Text.Trim()
    if (Get-Command Test-SpecrewApprovalWithdrawalPhrase -ErrorAction SilentlyContinue) {
        $w = $null
        try { $w = Test-SpecrewApprovalWithdrawalPhrase -Text $Text } catch { $w = $null }
        if ($null -ne $w -and [bool]$w.Matched) { return [pscustomobject]@{ Kind = 'approval-withdrawal'; Retype = 'withdraw the approval'; Choice = '' } }
    }
    $table = @(
        @{ Kind = 'review-round-approval'; Fn = 'Test-SpecrewReviewRoundApprovalPhrase'; Retype = 'approved for review round' }
        @{ Kind = 'pause-decision'; Fn = 'Test-SpecrewPauseDecisionPhrase'; Retype = '' }
        @{ Kind = 'allowance-reset'; Fn = 'Test-SpecrewAllowanceResetPhrase'; Retype = 'approved for allowance reset' }
        @{ Kind = 'coverage-deferral'; Fn = 'Test-SpecrewCoverageDeferralPhrase'; Retype = 'continue without coverage until the review phase' }
    )
    foreach ($row in $table) {
        if (-not (Get-Command ([string]$row.Fn) -ErrorAction SilentlyContinue)) { continue }
        $r = $null
        try { $r = & ([string]$row.Fn) -Text $Text } catch { $r = $null }
        if ($null -eq $r -or -not [bool]$r.Matched) { continue }
        $choice = if ($r.PSObject.Properties['Choice']) { [string]$r.Choice } else { '' }
        $retype = [string]$row.Retype
        if ([string]$row.Kind -ceq 'pause-decision') {
            $retype = if ($choice -ceq 'abandon') { 'abandon this review campaign' } else { 'stop the review here' }
        }
        return [pscustomobject]@{ Kind = [string]$row.Kind; Retype = $retype; Choice = $choice }
    }
    # The two writers with no separate recognizer, matched as their writers match them.
    # Feature 203 T013 (maintainer ruling 2026-11-12): the reason is the phrase's own line, so the shape is one line. A message
    # that goes on past it is no partial sign-off; the one-line rule refuses it by name (Get-SpecrewAuthorityMultiLineRefusal).
    if ($trimmed -match '(?i)^approved\s+for\s+partial\s+review\s+signoff\s*[-:]\s*\S[^\r\n]*$') {
        return [pscustomobject]@{ Kind = 'partial-review-signoff'; Retype = 'approved for partial review signoff - <your reason>'; Choice = '' }
    }
    if ($trimmed -ceq 'approved for workshop repair') {
        return [pscustomobject]@{ Kind = 'workshop-repair'; Retype = 'approved for workshop repair'; Choice = '' }
    }
    return $null
}

# Feature 203 T003 (FR-014 to FR-023; DA-1 option B, DA-2, DA-3): ONE CLASSIFIER, ONE ACT PER TYPED TURN.
#
# Today a typed turn is read by the prompt router, the turn end, the transcript backstop and the writer CLIs, each with
# its own reading rules, and the spread is the root of B4F-112, B4F-116/150, B4F-117 and B4F-137/140. Resolve-SpecrewTypedAct
# is the one reading: a turn record and the pending state in, exactly one act or none with a reason out. It is pure: it
# reads no store and writes none. T004 rewires the paths to it and removes their own rules; until then nothing calls it.
#
# The reasons a turn records nothing, and whether the human must be told (FR-026; data-model.md):
#   not-an-act           the text is no act and nothing waits for a reply                     not reported
#   not-human            host-injected text or a compaction summary (FR-015, FR-019; R4)       not reported
#   not-standalone       quoted, in backticks, inside a paste, or a quoted menu (FR-015)       not reported
#   not-standalone       the human's own text carries the phrase but goes on, or qualifies it  reported: retype one line
#   origin-unconfirmed   the dispatcher could not tell who wrote it                            reported
#   no-identity          the host gave the turn no identity (FR-015)                           reported
#   already-recorded     this identity has an act already (FR-015, FR-022)                     not reported
#   form-unreadable      the form or verdict reader failed or is missing                       reported
#   no-pending-crossing  an act with nothing waiting for it                                    reported
#   no-stop-waiting      a review stop line with no review stop waiting (207 E100)             reported
#   boundary-mismatch    a verdict naming another boundary than the waiting one (FR-020)       reported
#   stage-evidence-absent the waiting crossing's stage owes its artifacts                       reported
#   missing-destination  `defer finding <id>` without `to <destination>` (FR-011)              reported
# Set after the classifier, by Resolve-SpecrewCitedTypedAct (207 E84a), for a cited boundary verdict:
#   verdict-not-after-packet:<why>  not this crossing's answer by host order                  not reported (a replay)
#   ...:typed-before-crossing        no packet readable; typed before the crossing was recorded  reported (E84a P1)
#   ...:crossing-time-unknown        no packet readable; the order cannot be told                reported (E84a P1)
#
# Kinds: the four FR-018 names, plus the acts today's router writes that FR-018 does not name, routed here so T004's
# rewiring loses none of them: partial-signoff, workshop-repair and coverage-deferral. T008 removed the per-round
# approval and its withdrawal (FR-010); their phrases are still recognised, so 'approved for review round' is never read
# as a verdict for the 'review' boundary (B4F-116/150, DRIFT-006), and record nothing:
#   retired-act          the per-round approval, or its withdrawal, which no longer exist           reported
#
# Deliberately NOT here (T003 notes): a re-typed approval dropped while an older one is unspent (02:44 and 14:45 local,
# 2026-11-02; DRIFT-019, DRIFT-023) is supersession, T004 (FR-021); the human-facing notice for it is T006.

function Get-SpecrewTypedActIdentity {
    # One key per typed message, from the turn record alone (FR-016, DA-2). The host's message id, or the binding's
    # declared stand-in (Copilot), together with the text. The text is part of the key because Claude reuses a
    # message id: a message queued while a turn runs reaches the prompt hook with that RUNNING turn's prompt_id
    # (measured on Claude Code 2.1.314, 2026-11-02, a scratch-folder probe). Keyed on the id alone, the queued
    # approval was the previous turn, already recorded, and it was dropped without a word (DRIFT-006, DRIFT-012).
    [OutputType([pscustomobject])]
    param([Parameter()][AllowNull()]$Turn)
    $none = [pscustomobject]@{ Identity = ''; Kind = 'none' }
    if ($null -eq $Turn) { return $none }
    $prop = { param($name) if ($Turn.PSObject.Properties[$name]) { [string]$Turn.$name } else { '' } }
    $messageId = (& $prop 'message_id').Trim()
    $text = (& $prop 'text').Trim()
    # Co-review round 9: the text in the one form both recording paths read (ConvertTo-SpecrewTypedActText); a message that
    # is nothing but a wrapper keeps its own text, so it still has a key.
    $cleaned = (ConvertTo-SpecrewTypedActText -Text $text).Trim()
    if (-not [string]::IsNullOrWhiteSpace($cleaned)) { $text = $cleaned }
    if ([string]::IsNullOrWhiteSpace($messageId) -or [string]::IsNullOrWhiteSpace($text)) { return $none }
    $hostKind = (& $prop 'host').Trim().ToLowerInvariant()
    # Feature 203 T004 (option 1): Cursor and Antigravity send no id; their substitute is the prompt event's position key.
    $kind = switch -CaseSensitive ((& $prop 'message_identity').Trim()) { 'stand-in' { 'stand-in' } 'position-key' { 'position-key' } default { 'host-message-id' } }
    # Co-review round 8 (T004): the id and the text are not one key per message either. Two messages with the same text
    # can reach the hook under one running prompt_id (the human retypes the approval while the turn ends), so a reader
    # that has told them apart by the host's own record of each one (Read-SpecrewCitedTypedTurn) hands the key it
    # resolved as act_identity, and the prompt hook keys a second such message by its own prompt event (occurrence).
    $resolved = (& $prop 'act_identity').Trim()
    if (-not [string]::IsNullOrWhiteSpace($resolved)) { return [pscustomobject]@{ Identity = $resolved; Kind = $kind } }
    $parts = @('typed-act', $hostKind, $messageId, (Get-SpecrewHumanAuthorityHash -Text $text))
    $occurrence = (& $prop 'occurrence').Trim()
    if (-not [string]::IsNullOrWhiteSpace($occurrence)) { $parts += $occurrence }
    $identity = Get-SpecrewHumanAuthorityHash -Text ($parts -join '|')
    return [pscustomobject]@{ Identity = $identity; Kind = $kind }
}

function Get-SpecrewStopAnswerShape {
    # The review-stop lines of FR-011 that no older recognizer reads. One line, the phrase alone. $null when none.
    # Feature 207 round 16: ONE LINE, DECIDED HERE. The patterns fold runs of whitespace, and a line break is whitespace, so a
    # reply that went on past its first line read as one stop line whose destination swallowed the rest. The classifier
    # refused such a reply before asking; the writer, the read-back of the stored fields and the read-time check asked
    # without refusing. The rule now lives in the one recognizer they all ask: text with any line break inside it is no stop
    # line (blank lines after the line are trimmed first). Get-SpecrewItemDeferralShape reads the same way.
    [OutputType([pscustomobject])]
    param([AllowNull()][AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    if ($Text.Trim() -match '[\r\n\v\f\u0085\u2028\u2029]') { return $null }
    $line = ($Text.Trim() -replace '\s+', ' ')
    if ($line -match '(?i)^defer\s+finding\s+(?<id>\S+)\s+to\s+(?<to>\S.*?)\s*\.?$') { return [pscustomobject]@{ Answer = 'defer'; Finding = $Matches['id']; Argument = $Matches['to'] } }
    if ($line -match '(?i)^defer\s+finding\s+(?<id>\S+)\s*\.?$') { return [pscustomobject]@{ Answer = 'defer'; Finding = $Matches['id']; Argument = '' } }
    if ($line -match '(?i)^drop\s+finding\s+(?<id>\S+)\s*\.?$') { return [pscustomobject]@{ Answer = 'drop'; Finding = $Matches['id']; Argument = '' } }
    if ($line -match '(?i)^fix\s+finding\s+(?<id>\S+)\s*\.?$') { return [pscustomobject]@{ Answer = 'fix'; Finding = $Matches['id']; Argument = '' } }
    if ($line -match '(?i)^allow\s+reviewer\s+(?<host>[a-z][a-z0-9-]*)\s*\.?$') { return [pscustomobject]@{ Answer = 'allow-reviewer'; Finding = ''; Argument = $Matches['host'].ToLowerInvariant() } }
    return $null
}

function Get-SpecrewItemDeferralShape {
    # Feature 207 E187c (the user's decision, relayed by the reviewer session at 23:08 local, 22 Dec; the three forms approved by
    # the user word for word, relayed 00:2x local, 23 Dec): the human's typed deferral of an item of the plan. One line, the
    # phrase alone: `defer task <id> to <destination>`, `defer requirement <id> to <destination>`, `defer hardening <concern> to
    # <destination>`. $null when the line is none of them; Destination '' when it names none. A concern may hold spaces and the
    # word 'to', so a hardening line keeps everything after its kind as Rest, and the writer splits Rest against the concern
    # rows (Item is the text before the first ' to ', for messages only).
    [OutputType([pscustomobject])]
    param([AllowNull()][AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    if ($Text.Trim() -match '[\r\n\v\f\u0085\u2028\u2029]') { return $null }
    $line = (($Text.Trim() -replace '\s+', ' ').TrimEnd('.')).Trim()
    if ($line -match '(?i)^defer (?<kind>task|requirement) (?<id>\S+) to (?<to>\S.*)$') {
        return [pscustomobject]@{ ItemKind = $Matches['kind'].ToLowerInvariant(); Item = $Matches['id']; Destination = $Matches['to']; Rest = ('{0} to {1}' -f $Matches['id'], $Matches['to']) }
    }
    if ($line -match '(?i)^defer (?<kind>task|requirement) (?<id>\S+)(?: to)?$') {
        return [pscustomobject]@{ ItemKind = $Matches['kind'].ToLowerInvariant(); Item = $Matches['id']; Destination = ''; Rest = $Matches['id'] }
    }
    if ($line -match '(?i)^defer hardening (?<rest>\S.*)$') {
        $rest = $Matches['rest']
        $split = [regex]::Match($rest, '(?i)^(?<item>\S.*?) to (?<to>\S.*)$')
        if ($split.Success) { return [pscustomobject]@{ ItemKind = 'hardening'; Item = $split.Groups['item'].Value; Destination = $split.Groups['to'].Value; Rest = $rest } }
        return [pscustomobject]@{ ItemKind = 'hardening'; Item = ($rest -replace '(?i) to$', ''); Destination = ''; Rest = $rest }
    }
    return $null
}

function Resolve-SpecrewTypedAct {
    # Turn: host, message_id, message_identity ('declared' | 'stand-in' | 'position-key' | 'none'), origin ('typed-user' | 'host-injected'
    # | 'unknown'), text, and is_compact_summary when a transcript reader built it. Pending: Crossing { From; To;
    # StageEvidenceAbsent }, Pause { Kind ('a-budget-spent' | 'b-dispute-or-defer' | 'c-judgment' |
    # 'd-host-outside-order'); Id }, WorkshopQuestion { Id }, each $null when nothing waits. RecordedIdentities: the
    # identities that already have an act. Returns { Kind; Reason; Report; TurnIdentity; IdentityKind; Target; Answer;
    # Argument; Shape }.
    [OutputType([pscustomobject])]
    param(
        [Parameter()][AllowNull()]$Turn,
        [Parameter()][AllowNull()]$Pending,
        [Parameter()][AllowNull()][string[]]$RecordedIdentities = @()
    )
    $act = [pscustomobject]@{ Kind = 'none'; Reason = 'not-an-act'; Report = $false; TurnIdentity = ''; IdentityKind = 'none'; Target = ''; Answer = ''; Argument = ''; Shape = '' }
    $none = { param([string]$Reason, [bool]$Report) $act.Kind = 'none'; $act.Reason = $Reason; $act.Report = $Report; return $act }
    if ($null -eq $Turn) { return (& $none 'not-an-act' $false) }
    $prop = { param($Object, $name) if ($null -ne $Object -and $Object.PSObject.Properties[$name]) { $Object.$name } else { $null } }
    $text = [string](& $prop $Turn 'text')
    $hostKind = ([string](& $prop $Turn 'host')).Trim().ToLowerInvariant()
    if ([string]::IsNullOrWhiteSpace($text)) { return (& $none 'not-an-act' $false) }
    $crossing = & $prop $Pending 'Crossing'
    $pause = & $prop $Pending 'Pause'
    $question = & $prop $Pending 'WorkshopQuestion'

    # What act, if any, the human's own standalone text is. A reader that throws is a form that cannot be read.
    $form = $null; $shape = $null; $verdict = $null; $stop = $null; $itemDeferral = $null
    try {
        $form = Resolve-SpecrewApprovalForm -Text $text -HostKind $hostKind
        $own = [string]$form.Text
        if ([string]::IsNullOrWhiteSpace([string]$form.Reason) -and -not [string]::IsNullOrWhiteSpace($own)) {
            $shape = Get-SpecrewTypedAuthorityShape -Text $own
            if ($null -eq $shape -and -not (Test-SpecrewAuthorityMessageContinues -Text $own)) { $stop = Get-SpecrewStopAnswerShape -Text $own }
            # Feature 207 E187c: the human's typed deferral of a task, requirement or hardening concern.
            if ($null -eq $shape -and $null -eq $stop -and -not (Test-SpecrewAuthorityMessageContinues -Text $own)) { $itemDeferral = Get-SpecrewItemDeferralShape -Text $own }
            if ($null -eq $shape -and $null -eq $stop -and $null -eq $itemDeferral) {
                if (-not (Get-Command Test-SpecrewHumanVerdictToken -ErrorAction SilentlyContinue)) { throw 'the boundary verdict reader is not loaded' }
                # DA-3: the phrase starts the message. The verdict reader alone took 'I approved for tasks yesterday' as an
                # approval of the waiting crossing, as the prompt-entry verdict path still does until T004.
                $token = Test-SpecrewHumanVerdictToken -Text $own
                if ([bool]$token.IsApproval -and $own.TrimStart() -match '^(?i)approv(?:e|ed)\b') { $verdict = $token }
            }
        }
    }
    catch {
        $act.Shape = 'unreadable'
        return (& $none 'form-unreadable' $true)
    }
    $isAct = ($null -ne $shape -or $null -ne $stop -or $null -ne $itemDeferral -or $null -ne $verdict)
    $act.Shape = if ($null -ne $shape) { [string]$shape.Kind } elseif ($null -ne $stop) { 'stop-answer' } elseif ($null -ne $itemDeferral) { 'item-deferral' } elseif ($null -ne $verdict) { 'boundary-verdict' } else { '' }

    # Who wrote it (FR-015, FR-019). Never reported: the human did not type it, so telling them it was "not recorded"
    # would be false (measure c). A compaction summary quotes the human's earlier approvals (R4, Claude 2.1.312).
    # Round 4 of 203 iteration 002's review (finding-d4b2f612fa8ffcf1): person or host is the one answer of
    # Get-SpecrewTranscriptTurnAuthor; this classifier keeps its own order and its peer-wrapper and origin text rules.
    $author = Get-SpecrewTranscriptTurnAuthor -Turn $Turn
    if ([string]$author.kind -ceq 'host-text') { return (& $none 'not-human' $false) }
    $origin = ([string](& $prop $Turn 'origin')).Trim()
    # Feature 203 T013 (maintainer ruling 2026-11-12; B5F-064, B5F-066): THE TRANSCRIPT RECORD DECIDES WHO TYPED IT, where
    # there is one. Claude records a typed message as turnOrigin human with promptSource typed or queued; a peer message is
    # peer, a scheduled prompt scheduled, a task notification task_notification, and "!" command output human with no
    # promptSource. A scheduled prompt is raw text with no wrapper, so no text rule can see it. A turn whose record carries
    # these fields is the human's only when they say so; a record without them (an older host) leaves the text rules to
    # decide, as before.
    if ([bool]$author.fields_present) {
        if ([bool]$author.could_be_typed) { $origin = 'typed-user' }
        else { return (& $none 'not-human' $false) }
    }
    # Feature 203 T013 (B5F-064): another Claude session's message, in the wrapper the host puts around it, is never the
    # human's turn, whatever origin the prompt hook could give it (the hook runs before the host writes the record).
    if ($text -match $script:SpecrewPeerMessagePattern) { return (& $none 'not-human' $false) }
    if ($origin -ceq 'host-injected') { return (& $none 'not-human' $false) }
    if ($origin -cne 'typed-user') { return (& $none $(if ($isAct) { 'origin-unconfirmed' } else { 'not-an-act' }) $isAct) }

    $identity = Get-SpecrewTypedActIdentity -Turn $Turn
    $act.TurnIdentity = [string]$identity.Identity; $act.IdentityKind = [string]$identity.Kind
    if ([string]::IsNullOrWhiteSpace($act.TurnIdentity)) { return (& $none $(if ($isAct) { 'no-identity' } else { 'not-an-act' }) $isAct) }
    if (@($RecordedIdentities) -contains $act.TurnIdentity) { return (& $none 'already-recorded' $false) }

    if (-not $isAct) {
        # The form named a reason, or reduced the message to nothing: the phrase is not the human's own standalone line.
        $refusal = $null
        try { $refusal = Get-SpecrewAuthorityMultiLineRefusal -Text $text -HostKind $hostKind } catch { $refusal = $null }
        if ($null -ne $refusal) { $act.Shape = [string]$refusal.Kind; return (& $none 'not-standalone' $true) }
        $unwrapped = @([regex]::Split((Remove-SpecrewPairedPastes -Text $text), '\r\n|\n|\r') + @([regex]::Split($text, '\r\n|\n|\r')) |
                ForEach-Object { ConvertTo-SpecrewVerdictOptionText -Line (($_ -replace '[`"''“”]', ' ') -replace '\s+', ' ').Trim() } | Where-Object { $_ })
        foreach ($line in $unwrapped) {
            if ($null -ne (Get-SpecrewTypedAuthorityShape -Text $line) -or $line -match $script:SpecrewVerdictOptionLinePattern) { return (& $none 'not-standalone' $false) }
        }
        # Any other typed reply answers what waits for one: a judgment call at a review stop, then a workshop question.
        if ($null -ne $pause -and [string](& $prop $pause 'Kind') -ceq 'c-judgment') {
            $act.Kind = 'stop-answer'; $act.Reason = ''; $act.Answer = 'judgment'; $act.Target = [string](& $prop $pause 'Id')
            return $act
        }
        if ($null -ne $question) {
            $act.Kind = 'workshop-reply'; $act.Reason = ''; $act.Target = [string](& $prop $question 'Id')
            return $act
        }
        return (& $none 'not-an-act' $false)
    }

    $route = { param([string]$Kind, [string]$Target, [string]$Answer, [string]$Argument)
        $act.Kind = $Kind; $act.Reason = ''; $act.Report = $false; $act.Target = $Target; $act.Answer = $Answer; $act.Argument = $Argument
        return $act }
    $pauseId = [string](& $prop $pause 'Id')
    if ($null -ne $shape) {
        switch ([string]$shape.Kind) {
            # Feature 203 T008 (FR-010; DRIFT-052): the per-round approval is removed, and with it the withdrawal of one.
            # Both phrases are still recognised, so `approved for review round` is never read as the `review` boundary
            # verdict (B4F-116/150), but they record nothing, and the human is told why (retired-act).
            'approval-withdrawal' { return (& $none 'retired-act' $true) }
            'review-round-approval' { return (& $none 'retired-act' $true) }
            'partial-review-signoff' { return (& $route 'partial-signoff' '' '' '') }
            'workshop-repair' { return (& $route 'workshop-repair' '' '' '') }
            'coverage-deferral' { return (& $route 'coverage-deferral' '' '' '') }
            'allowance-reset' {
                # Feature 203 T004 (DRIFT-027): until T007's budget pause exists, today's reset is captured with no pause
                # waiting and checked by the review CLI when it is spent; the pending state says so (PreBudgetReviewActs).
                $preBudget = (& $prop $Pending 'PreBudgetReviewActs') -eq $true
                if (($null -eq $pause -or [string](& $prop $pause 'Kind') -cne 'a-budget-spent') -and -not $preBudget) { return (& $none 'no-pending-crossing' $true) }
                return (& $route 'top-up' $pauseId '' '')
            }
            'pause-decision' {
                # Feature 203 T008 step (iii) (FR-011; maintainer ruling 2026-11-09): abandoning a review campaign is retired, the
                # way the per-round approval is: still recognised, so it is never read as anything else, and it records nothing.
                # The human is told it changed nothing and that `stop the review here` is what to type instead.
                if ([string]$shape.Choice -ceq 'abandon') { return (& $none 'retired-act' $true) }
                # Feature 203 T004 (DRIFT-027): today's pause decision is recorded even with no pause waiting, bound to none,
                # and the review CLI refuses it for a run it does not answer; T008's stop answers replace it.
                if ($null -eq $pause -and (& $prop $Pending 'PreBudgetReviewActs') -eq $true) { return (& $route 'stop-answer' '' $(if ([string]$shape.Choice -ceq 'abandon') { 'abandon' } else { 'stop-review' }) '') }
                if ($null -eq $pause) { return (& $none 'no-pending-crossing' $true) }
                return (& $route 'stop-answer' $pauseId $(if ([string]$shape.Choice -ceq 'abandon') { 'abandon' } else { 'stop-review' }) '')
            }
        }
        return (& $none 'not-an-act' $false)
    }
    if ($null -ne $stop) {
        # Feature 207 E100: a stop line with no review stop waiting says so in its own words (no-stop-waiting), not as a
        # boundary crossing nobody asked about.
        if ($null -eq $pause) { return (& $none 'no-stop-waiting' $true) }
        if ([string]$stop.Answer -ceq 'defer' -and [string]::IsNullOrWhiteSpace([string]$stop.Argument)) { return (& $none 'missing-destination' $true) }
        $routed = & $route 'stop-answer' $pauseId ([string]$stop.Answer) ([string]$stop.Argument)
        if (-not [string]::IsNullOrWhiteSpace([string]$stop.Finding)) { $routed.Target = ('{0}#{1}' -f $pauseId, [string]$stop.Finding) }
        return $routed
    }
    if ($null -ne $itemDeferral) {
        # Feature 207 E187c: an item deferral answers nothing that waits; its writer checks the item against the plan. Without a
        # destination it records nothing and the human is told the line to type.
        if ([string]::IsNullOrWhiteSpace([string]$itemDeferral.Destination)) { return (& $none 'missing-destination' $true) }
        return (& $route 'item-deferral' ('{0} {1}' -f [string]$itemDeferral.ItemKind, [string]$itemDeferral.Item) ([string]$itemDeferral.ItemKind) ([string]$itemDeferral.Rest))
    }
    # A boundary verdict pairs with the durable pending crossing, never with a marker (FR-019).
    if ($null -eq $crossing) { return (& $none 'no-pending-crossing' $true) }
    $canon = { param([string]$b) $v = $b.Trim().ToLowerInvariant(); if (Get-Command Normalize-SpecrewCanonicalBoundaryType -ErrorAction SilentlyContinue) { try { $v = [string](Normalize-SpecrewCanonicalBoundaryType -Boundary $v) } catch { $null = $_ } }; $v }
    $from = & $canon ([string](& $prop $crossing 'From'))
    $to = & $canon ([string](& $prop $crossing 'To'))
    $named = @(@($verdict.NamedBoundaries) | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | ForEach-Object { & $canon ([string]$_) })
    # Feature 203 T005 (FR-020): a verdict approves the boundary it goes TO; naming the "from" end is the approval already given.
    if ($named.Count -gt 0 -and @($named | Where-Object { $_ -ceq $to }).Count -eq 0) { return (& $none 'boundary-mismatch' $true) }
    $absent = & $prop $crossing 'StageEvidenceAbsent'
    if ($absent -eq $true) { return (& $none 'stage-evidence-absent' $true) }
    return (& $route 'boundary-verdict' ('{0}->{1}' -f $from, $to) '' '')
}

# Feature 203 T004 (FR-022): THE CITED TURN IS RE-READ, NEVER TAKEN ON THE CALLER'S WORD.
#
# A writer used to take a captured evidence label from whoever called it, so an agent that cited the maintainer's real
# `confirm` turn got a verdict recorded (spec US2 scenario 5). Now a citation is a turn identity: the host's id for the
# message (Claude's promptId, Codex's turn_id, Copilot's stand-in) or the act identity Resolve-SpecrewTypedAct returned.
# The turn is read back from the host's record and classified again, and only the act the classifier derives is written.
# The host's record is the transcript; for a prompt the host delivers with no transcript (or before the transcript holds
# it), it is the reservation the prompt hook made for that message when the host handed it over, which carries the
# message's content hash and the dispatcher's origin. A caller-supplied text that no reservation vouches for is no record.
#
# Reasons a citation yields no turn, added to the classifier's (data-model.md):
#   no-citation              no turn identity was given
#   no-host-record           neither a transcript nor a prompt to check against the hook's reservation
#   turn-not-in-host-record  the host's record holds no turn with that identity
#   ambiguous-citation       a message id that names more than one message (Claude reuses a running turn's promptId for a
#                            queued message); the act identity names one

function Get-SpecrewTypedActRecordedIdentities {
    # The act identities that already have an act: the boundary ledger's turn identities, and the typed-act entries of the
    # turn ledger that minted something. The prompt hook's reservation of a message (nothing minted yet) is not an act:
    # the router classifies the message after reserving it.
    [OutputType([string[]])]
    param([Parameter(Mandatory)][string]$ProjectRoot)
    $ids = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $path = Get-SpecrewExhaustedTurnLedgerPath -ProjectRoot $ProjectRoot
    if ([IO.File]::Exists($path)) {
        foreach ($line in [IO.File]::ReadAllLines($path)) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            $entry = $null
            try { $entry = $line | ConvertFrom-Json -Depth 6 -ErrorAction Stop } catch { continue }
            if ($null -ne $entry -and $entry.PSObject.Properties['identity'] -and [string]$entry.identity -ceq 'typed-act' -and $entry.PSObject.Properties['turn_id'] -and
                $entry.PSObject.Properties['minted'] -and -not [string]::IsNullOrWhiteSpace([string]$entry.minted)) {
                [void]$ids.Add([string]$entry.turn_id)
            }
        }
    }
    $contextPath = Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) '.specrew/start-context.json'
    if ([IO.File]::Exists($contextPath)) {
        $context = $null
        try { $context = [IO.File]::ReadAllText($contextPath) | ConvertFrom-Json -Depth 20 -ErrorAction Stop } catch { $context = $null }
        $enforcement = if ($null -ne $context -and $context.PSObject.Properties['boundary_enforcement']) { $context.boundary_enforcement } else { $null }
        if ($null -ne $enforcement -and $enforcement.PSObject.Properties['verdict_history']) {
            foreach ($entry in @($enforcement.verdict_history)) {
                if ($null -ne $entry -and $entry.PSObject.Properties['turn_identity'] -and -not [string]::IsNullOrWhiteSpace([string]$entry.turn_identity)) {
                    [void]$ids.Add([string]$entry.turn_identity)
                }
            }
        }
    }
    return [string[]]@($ids)
}

function Test-SpecrewMessageKeyRecorded {
    # Feature 203 T004 (the update from 202): is this message recorded under the 202 key, the host's message id alone?
    # Only with the same content hash: Claude gives a message queued while a turn runs that turn's prompt_id, so the 202
    # key alone names both, and the queued one (whose text differs) is not the one recorded. Fails closed on an unreadable
    # ledger, as the exhausted-turn check does.
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [AllowNull()][AllowEmptyString()][string]$MessageKey,
        [AllowNull()][AllowEmptyString()][string]$ContentHash
    )
    if ([string]::IsNullOrWhiteSpace($MessageKey) -or [string]::IsNullOrWhiteSpace($ContentHash)) { return $false }
    $path = Get-SpecrewExhaustedTurnLedgerPath -ProjectRoot $ProjectRoot
    if (-not [IO.File]::Exists($path)) { return $false }
    try {
        foreach ($line in [IO.File]::ReadAllLines($path)) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            $entry = $null
            try { $entry = $line | ConvertFrom-Json -Depth 6 -ErrorAction Stop } catch { continue }
            if ($null -ne $entry -and $entry.PSObject.Properties['turn_id'] -and [string]$entry.turn_id -ceq $MessageKey -and
                $entry.PSObject.Properties['content_hash'] -and [string]$entry.content_hash -ceq $ContentHash) { return $true }
        }
    }
    catch { return $true }
    return $false
}

function Request-SpecrewPromptRepeatClaim {
    # Feature 203 T004 (FR-016; option 1, 2026-11-04): is this prompt event the first for its message, on a host whose
    # binding declares the position key (Cursor, Antigravity)? That key carries the time the hook ran, so one message
    # whose prompt hook fires twice would be two keys and two acts. "One prompt event per message" is an unverified
    # assumption on those hosts (T001 probed neither, and Cursor can also run Claude Code hooks, the shape that doubled
    # every Copilot hook), so a second event with the same session and the same text within the window is the same
    # message. Returns $true for the first event (record it), $false for a repeat (record nothing).
    #
    # The ledger cannot answer it: two hooks fired for one message start together, and the second asks before the first
    # has reserved anything (Copilot's two channels ran 727 ms apart, less than a hook's start-up). So the claim is a
    # file per (session, text), read and rewritten under an exclusive handle: the hooks queue on it, and each reads
    # the time the previous one claimed. A claim older than the window is a human typing the line again.
    #
    # FAILS OPEN, to "first": a false repeat drops the human's message without a word, while a false first leaves the
    # position key's own once-per-key checks in force.
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [AllowNull()][AllowEmptyString()][string]$SessionId,
        [AllowNull()][AllowEmptyString()][string]$Text,
        [Parameter(Mandatory)][string]$NowUtc,
        [int]$WindowSeconds = 5
    )
    if ([string]::IsNullOrWhiteSpace($Text)) { return $true }
    $fs = $null
    try {
        $now = [DateTimeOffset]::Parse($NowUtc, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AssumeUniversal)
        $key = Get-SpecrewHumanAuthorityHash -Text (@('prompt-claim', ([string]$SessionId).Trim(), (Get-SpecrewHumanAuthorityHash -Text $Text.Trim())) -join '|')
        $dir = Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) '.specrew/runtime/prompt-claims'
        [IO.Directory]::CreateDirectory($dir) | Out-Null
        $path = Join-Path $dir ($key + '.json')
        $deadline = [DateTime]::UtcNow.AddSeconds(3)
        while ($null -eq $fs) {
            try { $fs = [IO.File]::Open($path, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None) }
            catch [IO.IOException] {
                if ([DateTime]::UtcNow -gt $deadline) { return $true }
                Start-Sleep -Milliseconds 25
            }
        }
        $previous = $null
        if ($fs.Length -gt 0) {
            $buffer = [byte[]]::new([int]$fs.Length)
            [void]$fs.Read($buffer, 0, $buffer.Length)
            # Epoch milliseconds, not an ISO string: ConvertFrom-Json turns an ISO time into a local DateTime, whose
            # string form drops the offset and read back as UTC was hours away, so no second event was ever a repeat.
            try {
                $claimed = [Text.Encoding]::UTF8.GetString($buffer) | ConvertFrom-Json -ErrorAction Stop
                $previous = [DateTimeOffset]::FromUnixTimeMilliseconds([int64]$claimed.claimed_epoch_ms)
            }
            catch { $previous = $null }
        }
        if ($null -ne $previous -and [Math]::Abs(($now - $previous).TotalSeconds) -le $WindowSeconds) { return $false }
        $bytes = [Text.UTF8Encoding]::new($false).GetBytes(([pscustomobject]@{ claimed_epoch_ms = $now.ToUnixTimeMilliseconds(); session_id = [string]$SessionId } | ConvertTo-Json -Compress))
        $fs.SetLength(0); $fs.Position = 0
        $fs.Write($bytes, 0, $bytes.Length)
        return $true
    }
    catch { return $true }
    finally { if ($null -ne $fs) { $fs.Dispose() } }
}

function Get-SpecrewTypedActPendingState {
    # What waits for a reply, in the classifier's shape, read from the stores: the waiting crossing, and the review pause
    # the navigator published (unanswered, scoped to the active feature). No workshop question: a workshop reply is the
    # prompt hook's receipt, never a recovery path's act. PreBudgetReviewActs: today's review acts (the round approval,
    # the allowance reset, the pause decision) are captured with nothing waiting and checked when the review CLI spends
    # them; T007 and T008 replace them with the budget pause and the stop answers, and this flag goes with them.
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string]$ProjectRoot)
    $pause = $null
    try {
        $published = Get-SpecrewPendingPauseIdentity -ProjectRoot $ProjectRoot
        # Feature 203 T008 step (iii): the stop's own kind; a pause written before step (iii) has none and reads as before.
        if ($null -ne $published -and -not [string]::IsNullOrWhiteSpace([string]$published.run_id)) {
            $kind = if (-not [string]::IsNullOrWhiteSpace([string]$published.stop_kind)) { [string]$published.stop_kind } else { 'b-dispute-or-defer' }
            $pause = [pscustomobject]@{ Kind = $kind; Id = [string]$published.run_id }
        }
    }
    catch { $pause = $null }
    $crossing = $null
    if (Get-Command Get-SpecrewPendingVerdictState -ErrorAction SilentlyContinue) {
        $pv = $null
        try { $pv = Get-SpecrewPendingVerdictState -ProjectRoot $ProjectRoot } catch { $pv = $null }
        if ($null -ne $pv -and [bool]$pv.HasPendingVerdict -and -not [string]::IsNullOrWhiteSpace([string]$pv.PendingToBoundary)) {
            # Checked and absent only: an unverifiable read is not a refusal, as at the capture.
            $absent = ([bool]$pv.StageEvidenceAbsent -and -not [bool]$pv.StageEvidenceUnverifiable)
            # Feature 207 E84a: with the crossing's id and the boundaries its packet marker names, for the host-order check.
            $crossing = [pscustomobject]@{ From = [string]$pv.PendingFromBoundary; To = [string]$pv.PendingToBoundary; StageEvidenceAbsent = $absent
                CrossingId = [string]$pv.CrossingId; FromMarker = [string]$pv.PendingFromMarkerBoundary; ToMarker = [string]$pv.PendingToMarkerBoundary }
        }
    }
    return [pscustomobject]@{ Crossing = $crossing; Pause = $pause; WorkshopQuestion = $null; PreBudgetReviewActs = $true }
}

function Get-SpecrewTypedActWriterName {
    # The one writer that records an act of this kind; '' when no writer records it yet (a workshop reply is the prompt
    # hook's receipt; the stop answers other than stop-review and abandon are T008's).
    [OutputType([string])]
    param([Parameter(Mandatory)]$Act)
    switch ([string]$Act.Kind) {
        'top-up' { return 'Write-SpecrewAllowanceResetAuthorization' }
        'coverage-deferral' { return 'Write-SpecrewCoverageDeferralAuthorization' }
        'item-deferral' { return 'Write-SpecrewItemDeferralAuthorization' }
        'partial-signoff' { return 'Write-SpecrewReviewSignoffOverrideAuthorization' }
        'workshop-repair' { return 'Write-SpecrewWorkshopRepairAuthorization' }
        'stop-answer' {
            if ([string]$Act.Answer -ceq 'stop-review') { return 'Write-SpecrewPauseDecisionAuthorization' }
            # Feature 203 T008 step (iii) (FR-011): the other stop lines, captured bound to the open stop for the next launch.
            if ([string]$Act.Answer -cin @('defer', 'drop', 'fix', 'allow-reviewer', 'judgment')) { return 'Write-SpecrewStopAnswerAuthorization' }
        }
    }
    return ''
}

function Invoke-SpecrewTypedActSink {
    # Records a derived act (not a boundary verdict) through the one writer for its kind, with the human's own text, and
    # returns what that writer returned ($null when it recorded nothing). Throws when the writer throws, so the caller can
    # tell a failure from an act no writer takes.
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)]$Act,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Text,
        [AllowNull()][AllowEmptyString()][string]$HostKind,
        [AllowNull()][AllowEmptyString()][string]$SourceEvent,
        [AllowNull()][AllowEmptyString()][string]$NowUtc
    )
    $writerName = Get-SpecrewTypedActWriterName -Act $Act
    if ([string]::IsNullOrWhiteSpace($writerName)) { return $null }
    $writer = Get-Command $writerName -ErrorAction SilentlyContinue
    if ($null -eq $writer) { throw "the writer for '$([string]$Act.Kind)' is not loaded" }
    $splat = @{ ProjectRoot = $ProjectRoot; Response = $Text; HostKind = $HostKind; SourceEvent = $SourceEvent }
    if ($writer.Parameters.ContainsKey('NowUtc') -and -not [string]::IsNullOrWhiteSpace($NowUtc)) { $splat['NowUtc'] = $NowUtc }
    if ($writer.Parameters.ContainsKey('TurnIdentity') -and -not [string]::IsNullOrWhiteSpace([string]$Act.TurnIdentity)) { $splat['TurnIdentity'] = [string]$Act.TurnIdentity }
    # A writer that records what the classifier derived (the stop lines: answer, finding, argument) takes the act itself.
    if ($writer.Parameters.ContainsKey('Act')) { $splat['Act'] = $Act }
    return (& $writer @splat)
}

function Test-SpecrewPromptEventKeyTaken {
    # Co-review round 8 (T004): has a prompt event already reserved this key? On a host that fires one prompt event per
    # message (Claude, measured by T001), such a row is ANOTHER message with the same id and text (a reply retyped while the
    # turn ends, which Claude hands the running turn's prompt_id), never this one again. A turn end's row is not one.
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$ProjectRoot, [AllowNull()][AllowEmptyString()][string]$TurnId)
    if ([string]::IsNullOrWhiteSpace($TurnId)) { return $false }
    $path = Get-SpecrewExhaustedTurnLedgerPath -ProjectRoot $ProjectRoot
    if (-not [IO.File]::Exists($path)) { return $false }
    foreach ($line in [IO.File]::ReadAllLines($path)) {
        if ([string]::IsNullOrWhiteSpace($line) -or -not $line.Contains($TurnId)) { continue }
        $row = $null
        try { $row = $line | ConvertFrom-Json -Depth 6 -ErrorAction Stop } catch { continue }
        if ($null -eq $row -or -not $row.PSObject.Properties['turn_id'] -or [string]$row.turn_id -cne $TurnId) { continue }
        $event = if ($row.PSObject.Properties['source_event']) { ([string]$row.source_event).Trim().ToLowerInvariant() } else { '' }
        if ($event -notin @('', 'stop', 'stop-transcript', 'agentstop')) { return $true }
    }
    return $false
}

function Get-SpecrewExhaustedTurnLedgerFile {
    # Feature 207 iteration 003 T024 part 1 (FR-104): THE TURN LEDGER IS READ AND PARSED ONCE IN A PROCESS. A turn end
    # checks every typed answer that binds the workshop state, and each check read the whole ledger and parsed its rows
    # again: the sender look-up, the identity resolver of the full reader (twice for an answer with no proof yet) and the
    # proof's own context. The ledger's text, its lines and its parsed rows are one object here, held for the process,
    # one ledger at a time, and used only while the file's full path, length and write time are what they were when it
    # was read; it is kept only when the bytes read have the length the key names. Nothing is kept on disk. The readers
    # only read it: a row object is shared between them, so none of them may change one.
    #   Text        the file as [IO.File]::ReadAllText gives it
    #   Lines       its lines as [IO.File]::ReadAllLines gives them
    #   Entries     beside each line its parse (ConvertFrom-Json -Depth 6), or $null for a blank or unparseable line
    #   ByTurnId    the parsed rows that have a turn_id, by that id, in file order
    #   Rows        the identity resolver's view of every row that has a turn_id, in file order
    #   SplitLines  the text split as the proof's context splits it (on a line feed with or without a carriage return
    #               before it), and SplitStarts, where each of those lines starts in Text
    # Returns $null when there is no ledger.
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string]$ProjectRoot)
    $path = Get-SpecrewExhaustedTurnLedgerPath -ProjectRoot $ProjectRoot
    if (-not [IO.File]::Exists($path)) { return $null }
    if (-not (Get-Variable -Name SpecrewExhaustedTurnLedgerMemo -Scope Script -ErrorAction SilentlyContinue)) {
        $script:SpecrewExhaustedTurnLedgerMemo = [System.Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
    }
    $info = [IO.FileInfo]::new($path)
    $key = '{0}|{1}|{2}' -f $info.FullName, $info.Length, $info.LastWriteTimeUtc.Ticks
    $held = $null
    if ($script:SpecrewExhaustedTurnLedgerMemo.TryGetValue($key, [ref]$held)) { return $held }
    $script:SpecrewExhaustedTurnLedgerMemo.Clear()
    $bytes = [IO.File]::ReadAllBytes($path)
    $reader = [IO.StreamReader]::new([IO.MemoryStream]::new($bytes, $false), [Text.Encoding]::UTF8, $true)
    try { $text = $reader.ReadToEnd() } finally { $reader.Dispose() }
    $lines = [System.Collections.Generic.List[string]]::new()
    $lineReader = [IO.StringReader]::new($text)
    while ($true) { $line = $lineReader.ReadLine(); if ($null -eq $line) { break }; $lines.Add($line) }
    $entries = [object[]]::new($lines.Count)
    $byTurnId = [System.Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
    $rows = [System.Collections.Generic.List[object]]::new()
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        if ($line.Length -eq 0 -or $line.Trim().Length -eq 0) { continue }
        $row = $null
        try { $row = $line | ConvertFrom-Json -Depth 6 -ErrorAction Stop } catch { $row = $null }
        $entries[$i] = $row
        if ($null -eq $row -or -not $row.PSObject.Properties['turn_id']) { continue }
        $turnId = [string]$row.turn_id
        $sameId = $null
        if (-not $byTurnId.TryGetValue($turnId, [ref]$sameId)) { $sameId = [System.Collections.Generic.List[object]]::new(); $byTurnId[$turnId] = $sameId }
        $sameId.Add($row)
        $get = { param($n) if ($row.PSObject.Properties[$n]) { [string]$row.$n } else { '' } }
        $rows.Add([pscustomobject]@{ Index = ($i + 1); TurnId = $turnId; PromptEvent = (& $get 'prompt_event'); ContentHash = (& $get 'content_hash')
                Session = (& $get 'session_id'); Event = (& $get 'source_event').Trim().ToLowerInvariant() }) | Out-Null
    }
    $splitLines = [string[]]@($text -split "`r?`n")
    $splitStarts = [int[]]::new($splitLines.Count)
    $at = 0
    for ($i = 0; $i -lt $splitLines.Count; $i++) {
        $splitStarts[$i] = $at
        $at += $splitLines[$i].Length
        if ($at -lt $text.Length -and $text[$at] -eq [char]13) { $at++ }
        $at++
    }
    $file = [pscustomobject]@{ Path = $path; Text = $text; Lines = $lines.ToArray(); Entries = $entries; ByTurnId = $byTurnId; Rows = $rows
        SplitLines = $splitLines; SplitStarts = $splitStarts }
    if ([long]$bytes.Length -eq [long]$info.Length) { $script:SpecrewExhaustedTurnLedgerMemo[$key] = $file }
    return $file
}

function Resolve-SpecrewTranscriptEntryActIdentity {
    # Co-review round 8 (T004): each transcript entry's act identity, set on its turn as act_identity, from the host's own
    # record of that message. Entries: { Turn (record_uuid, text); Base (the id-and-text key); Session }, oldest first.
    #   1 bound   - the hook's output for this prompt event sits under the entry's own record: the key the hook recorded;
    #   2 pending - the hook has reserved a message with this text whose output is under no record yet (it is still being
    #               written): that reservation. Each one stands for one entry, newest first. Only rows after the newest row
    #               that IS under a record can be pending, so an older message's row never stands in for a newer one;
    #   3 history - a row under the id-and-text key from before the hook printed its prompt event: that key;
    #   4 missed  - the hook did not record it: the key of its own record ('record:<uuid>'), which no other message has.
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.Generic.List[object]]$Entries,
        [Parameter(Mandatory)][hashtable]$ParentOf,
        [Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.Generic.HashSet[string]]$Records,
        [Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.Generic.List[object]]$HookEvents
    )
    if ($Entries.Count -eq 0) { return }
    # Which prompt events sit under which record: an attachment's parent may be another attachment of the same message.
    $boundTo = @{}
    $boundEvents = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($hookEvent in $HookEvents) {
        $node = [string]$hookEvent.Parent
        for ($step = 0; $step -lt 32 -and -not [string]::IsNullOrWhiteSpace($node) -and -not $Records.Contains($node) -and $ParentOf.ContainsKey($node); $step++) { $node = [string]$ParentOf[$node] }
        if ([string]::IsNullOrWhiteSpace($node) -or -not $Records.Contains($node)) { continue }
        if (-not $boundTo.ContainsKey($node)) { $boundTo[$node] = [System.Collections.Generic.List[string]]::new() }
        $boundTo[$node].Add([string]$hookEvent.PromptEvent) | Out-Null
        [void]$boundEvents.Add([string]$hookEvent.PromptEvent)
    }
    # 003 T024 part 1 (FR-104): the ledger's rows as this function always read them (each row that has a turn_id, with its
    # line number), read and parsed once in a process (Get-SpecrewExhaustedTurnLedgerFile). They are only read here.
    $rows = [System.Collections.Generic.List[object]]::new()
    $ledgerFile = Get-SpecrewExhaustedTurnLedgerFile -ProjectRoot $ProjectRoot
    if ($null -ne $ledgerFile) { $rows = $ledgerFile.Rows }
    $byEvent = @{}
    foreach ($row in $rows) { if (-not [string]::IsNullOrWhiteSpace($row.PromptEvent) -and -not $byEvent.ContainsKey($row.PromptEvent)) { $byEvent[$row.PromptEvent] = $row } }
    $lastBound = 0
    foreach ($row in $rows) { if (-not [string]::IsNullOrWhiteSpace($row.PromptEvent) -and $boundEvents.Contains($row.PromptEvent) -and $row.Index -gt $lastBound) { $lastBound = $row.Index } }
    $pending = [System.Collections.Generic.List[object]]::new()
    $pendingSeen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($row in $rows) {
        if ([string]::IsNullOrWhiteSpace($row.PromptEvent) -or $boundEvents.Contains($row.PromptEvent) -or $row.Index -le $lastBound) { continue }
        if ($row.Event -in @('', 'stop', 'stop-transcript', 'agentstop')) { continue }
        if ($pendingSeen.Add($row.PromptEvent)) { $pending.Add($row) | Out-Null }
    }
    $history = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($row in $rows) { if ([string]::IsNullOrWhiteSpace($row.PromptEvent)) { [void]$history.Add($row.TurnId) } }
    # A pending reservation goes to the entry its text and session fit, newest entry first. Round 3 of 203 iteration 002's
    # review (the reviewer session's ruling on finding-be18f96e95952c83): in two passes, so a record a person could have
    # typed claims first and a host record (meta-flagged or sidechain, still a candidate because it names its sender) claims
    # only what is left. Walking all entries newest first let a newer host record with the same text take the reservation
    # of the real message when its hook output was in no part of the transcript, and the approval was refused.
    $claimPending = {
        param($Entry)
        $text = ([string]$Entry.Turn.text).Trim()
        $hashes = @((Get-SpecrewHumanAuthorityHash -Text $text))
        try {
            $form = Resolve-SpecrewApprovalForm -Text $text -HostKind ([string]$Entry.Turn.host)
            if ($null -ne $form -and -not [string]::IsNullOrWhiteSpace([string]$form.Text)) { $hashes += Get-SpecrewHumanAuthorityHash -Text ([string]$form.Text).Trim() }
        }
        catch { $null = $_ }
        for ($p = $pending.Count - 1; $p -ge 0; $p--) {
            $row = $pending[$p]
            if ($hashes -cnotcontains $row.ContentHash) { continue }
            if (-not [string]::IsNullOrWhiteSpace($row.Session) -and -not [string]::IsNullOrWhiteSpace([string]$Entry.Session) -and $row.Session -cne [string]$Entry.Session) { continue }
            $pending.RemoveAt($p)
            return [string]$row.TurnId
        }
        return ''
    }
    $isUnbound = { param($Entry) $u = [string]$Entry.Turn.record_uuid; return ([string]::IsNullOrWhiteSpace($u) -or -not $boundTo.ContainsKey($u)) }
    # Round 4 (finding-d4b2f612fa8ffcf1): the first pass is every record a person could have typed, by the one answer
    # (Get-SpecrewTranscriptTurnAuthor); before, only the two host flags were read, and an sdk program's record claimed first.
    # Feature 207 E79 part A3: the reader hands each entry's author, computed once; a caller without one gets it computed here.
    $isHostEntry = { param($Entry) $author = if ($Entry.PSObject.Properties['Author'] -and $null -ne $Entry.Author) { $Entry.Author } else { Get-SpecrewTranscriptTurnAuthor -Turn $Entry.Turn }; return (-not [bool]$author.could_be_typed) }
    $claimed = @{}
    foreach ($hostPass in @($false, $true)) {
        for ($i = $Entries.Count - 1; $i -ge 0 -and $pending.Count -gt 0; $i--) {
            $candidate = $Entries[$i]
            if (-not (& $isUnbound $candidate) -or (& $isHostEntry $candidate) -ne $hostPass) { continue }
            $claim = & $claimPending $candidate
            if (-not [string]::IsNullOrWhiteSpace($claim)) { $claimed[$i] = $claim }
        }
    }
    for ($i = $Entries.Count - 1; $i -ge 0; $i--) {
        $entry = $Entries[$i]
        $turn = $entry.Turn
        $uuid = [string]$turn.record_uuid
        $resolved = ''
        # How the identity was found (bound, pending, history or missed, as numbered above). Round 1 of 203 iteration
        # 002's review (finding-80a86c770ffb9e76): 'pending' is an inference from the ledger, and a partial window can make
        # an old reservation look pending because its hook output lies outside the window, so a caller reading a partial
        # window must not take a pending identity as an exact match.
        $source = ''
        if (-not [string]::IsNullOrWhiteSpace($uuid) -and $boundTo.ContainsKey($uuid)) {
            foreach ($promptEvent in $boundTo[$uuid]) { if ($byEvent.ContainsKey($promptEvent)) { $resolved = [string]$byEvent[$promptEvent].TurnId; $source = 'bound'; break } }
        }
        elseif ($claimed.ContainsKey($i)) {
            $resolved = [string]$claimed[$i]
            $source = 'pending'
        }
        if ([string]::IsNullOrWhiteSpace($resolved) -and $history.Contains([string]$entry.Base)) { $resolved = [string]$entry.Base; $source = 'history' }
        if ([string]::IsNullOrWhiteSpace($resolved)) {
            $source = 'missed'
            $resolved = if ([string]::IsNullOrWhiteSpace($uuid)) { [string]$entry.Base }
            else {
                $own = [pscustomobject]@{ host = $turn.host; message_id = $turn.message_id; text = $turn.text; occurrence = ('record:' + $uuid) }
                [string](Get-SpecrewTypedActIdentity -Turn $own).Identity
            }
        }
        $turn | Add-Member -NotePropertyName act_identity -NotePropertyValue $resolved -Force
        $turn | Add-Member -NotePropertyName act_identity_source -NotePropertyValue $source -Force
    }
}

function Read-SpecrewCitedTypedTurn {
    # The cited turn from the host's record, in the classifier's turn shape. Returns { Turn; Reason } with Turn $null when
    # the record holds no such turn.
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [AllowNull()][AllowEmptyString()][string]$HostKind,
        [AllowNull()][AllowEmptyString()][string]$TurnIdentity,
        [AllowNull()][AllowEmptyString()][string]$TranscriptPath,
        # The prompt as the host handed it to the hook, checked against the hook's own reservation of that message.
        [AllowNull()][AllowEmptyString()][string]$PromptText,
        [AllowNull()][AllowEmptyString()][string]$MessageIdentity,
        [int]$MaxLines = 4000,
        # The backward window read from the transcript, in bytes (the tail reader's own default when not given).
        [int]$MaxBytes = 2097152
    )
    $hostKey = ([string]$HostKind).Trim().ToLowerInvariant()
    $cited = ([string]$TurnIdentity).Trim()
    if ([string]::IsNullOrWhiteSpace($cited)) { return [pscustomobject]@{ Turn = $null; Reason = 'no-citation' } }
    $identityKind = if (([string]$MessageIdentity).Trim() -cin @('stand-in', 'position-key')) { ([string]$MessageIdentity).Trim() } else { 'declared' }
    $hadRecord = $false

    if (-not [string]::IsNullOrWhiteSpace($TranscriptPath) -and [IO.File]::Exists($TranscriptPath)) {
        $hadRecord = $true
        $prop = { param($o, $n) if ($null -ne $o -and $o.PSObject.Properties[$n]) { $o.$n } else { $null } }
        $entries = [System.Collections.Generic.List[object]]::new()
        # Co-review round 8 (T004): THE HOST'S OWN RECORD TELLS TWO MESSAGES APART, never a time window. Claude can hand two
        # messages with the same text to the prompt hook under one running prompt_id, so neither the id nor the text says
        # which message a ledger row is. What does: Claude stores the hook's output for each message as an attachment
        # under that message's own record (the user entry, or the queued_command attachment of a message absorbed into a
        # running turn; measured on this project's transcript, Claude Code 2.1.31x: all 132 prompt-hook outputs). The hook
        # prints its prompt event's id there and keeps it on its reservation (Register-SpecrewExhaustedTurn -PromptEvent),
        # so each entry resolves, by its own uuid, to the key the hook recorded it under.
        $parentOf = @{}
        $records = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $hookEvents = [System.Collections.Generic.List[object]]::new()
        $codexTurnId = ''
        # Feature 207 E79: the window's records come parsed once per process (Get-SpecrewCitedTurnParsedWindow, which skips
        # blank lines and assistant records as this loop did). Part A3: what a record's entry takes from no other record is
        # built once per process (New-SpecrewCitedTurnEntryTemplate); what the window decides is read here on every call -
        # the Codex turn_context, the attachments (hook outputs and their parents, queued messages) and the record set.
        $parsedWindow = Get-SpecrewCitedTurnParsedWindow -TranscriptPath $TranscriptPath -MaxLines $MaxLines -MaxBytes $MaxBytes
        # Feature 207 iteration 003 T026 (FR-107): ONE WALK PER WINDOW, CALLER HOST AND IDENTITY KIND. What the walk over the
        # window's records builds (an entry's fields and keys for each record that makes one, the attachments' parents, the
        # record set, the hook outputs) depends on nothing else, so it is kept with the window and lives as long as it. A
        # turn end checks every typed answer against the same window; on a file larger than the entry memo's limit each of
        # them walked every record and built every entry again. Each read still makes its own entry and turn objects below,
        # because the act identity is set on a turn per read; the maps are only read (Resolve-SpecrewTranscriptEntryActIdentity).
        $walks = if ($parsedWindow.PSObject.Properties['Walks']) { $parsedWindow.Walks } else { $null }
        $lineKeyed = (-not $parsedWindow.PSObject.Properties['LineKeyed']) -or [bool]$parsedWindow.LineKeyed
        $walkKey = $hostKey + [char]0 + $identityKind
        $walk = $null
        if ($null -eq $walks -or -not $walks.TryGetValue($walkKey, [ref]$walk)) {
            $slots = [System.Collections.Generic.List[object]]::new()
            $windowRecords = @($parsedWindow.Records)
            $windowLines = @($parsedWindow.Lines)
            # 003 T028 (FR-109): the deadline of a bounded look-up is asked between records; a cut walk is not kept.
            $bounded = $script:SpecrewBoundedLookup
            for ($recordIndex = 0; $recordIndex -lt $windowRecords.Count; $recordIndex++) {
                if ($null -ne $bounded -and $bounded.Watch.ElapsedMilliseconds -ge $bounded.LimitMs) { Assert-SpecrewBoundedLookupTime }
                $o = $windowRecords[$recordIndex]
                $entryType = [string](& $prop $o 'type')
                if ($entryType -ceq 'turn_context') { $codexTurnId = [string](& $prop (& $prop $o 'payload') 'turn_id'); continue }
                $uuid = [string](& $prop $o 'uuid')
                if ($entryType -ceq 'attachment') {
                    $attachment = & $prop $o 'attachment'
                    $attachmentType = [string](& $prop $attachment 'type')
                    if ($attachmentType -ceq 'queued_command') {
                        if (-not [string]::IsNullOrWhiteSpace($uuid)) { [void]$records.Add($uuid) }
                        # B5F-070 (maintainer ruling 2026-11-13): a message typed while the crew is working has no user record; its
                        # turn is this attachment, its act identity resolved through the hook output under it.
                        $queuedText = [string](& $prop $attachment 'prompt')
                        if (-not [string]::IsNullOrWhiteSpace($uuid) -and -not [string]::IsNullOrWhiteSpace($queuedText) -and -not ($hostKey -cin @('codex'))) {
                            $queuedOrigin = & $prop $attachment 'origin'
                            $queuedSender = Get-SpecrewTranscriptRecordSender -RecordKind 'queued_command' -OriginKind ([string](& $prop $queuedOrigin 'kind')) `
                                -HumanTurn (& $prop $attachment 'humanTurn') -CommandMode ([string](& $prop $attachment 'commandMode'))
                            $queuedAt = & $prop $attachment 'timestamp'
                            $queuedProps = [ordered]@{ host = 'claude'; message_id = ('queued:' + $uuid); message_identity = $identityKind
                                origin = $(if ([bool]$queuedSender.accepted) { 'typed-user' } else { 'host-injected' }); text = $queuedText; record_uuid = $uuid
                                observed_at = $(if ($queuedAt -is [datetime]) { $queuedAt.ToUniversalTime().ToString('o') } else { [string]$queuedAt })
                                record_kind = 'queued_command'; record_origin_kind = [string](& $prop $queuedOrigin 'kind'); record_human_turn = (& $prop $attachment 'humanTurn')
                                record_command_mode = [string](& $prop $attachment 'commandMode'); record_turn_origin = ''; record_prompt_source = ''; record_is_meta = $null }
                            $queuedTurn = [pscustomobject]$queuedProps
                            $queuedAsCited = [string](Get-SpecrewTypedActIdentity -Turn ([pscustomobject]@{ host = $hostKey; message_id = ('queued:' + $uuid); text = $queuedText })).Identity
                            $slots.Add([pscustomobject]@{ Props = $queuedProps; Base = [string](Get-SpecrewTypedActIdentity -Turn $queuedTurn).Identity; AsCited = $queuedAsCited; Session = [string](& $prop $o 'sessionId')
                                    Author = (Get-SpecrewTranscriptTurnAuthor -Turn $queuedTurn) }) | Out-Null
                        }
                    }
                    elseif (-not [string]::IsNullOrWhiteSpace($uuid)) { $parentOf[$uuid] = [string](& $prop $o 'parentUuid') }
                    if ($attachmentType -ceq 'hook_additional_context' -and [string](& $prop $attachment 'hookEvent') -ceq 'UserPromptSubmit') {
                        $content = (@(& $prop $attachment 'content') | ForEach-Object { [string]$_ }) -join "`n"
                        foreach ($m in [regex]::Matches($content, 'specrew-prompt-event:\s*([0-9a-f]{32})')) {
                            $hookEvents.Add([pscustomobject]@{ Parent = [string](& $prop $o 'parentUuid'); PromptEvent = $m.Groups[1].Value }) | Out-Null
                        }
                    }
                    continue
                }
                if ($entryType -ceq 'user' -and -not [string]::IsNullOrWhiteSpace($uuid)) { [void]$records.Add($uuid) }
                # The record's line, caller host and identity kind decide the rest, and a Codex response_item's message ID from the
                # turn_context before it, so that is part of its key.
                $codexContext = if ($entryType -ceq 'response_item') { $codexTurnId } else { '' }
                $template = $null
                if (-not $lineKeyed) {
                    # 003 T026 (FR-107): a window larger than the memo's limit has no whole-line key.
                    $template = New-SpecrewCitedTurnEntryTemplate -Object $o -EntryType $entryType -Uuid $uuid -HostKey $hostKey -IdentityKind $identityKind -CodexTurnId $codexTurnId
                    if ($null -eq $template) { $template = $script:SpecrewCitedTurnNoEntry }
                }
                else {
                    $entryKey = $hostKey + [char]0 + $identityKind + [char]0 + $codexContext + [char]0 + [string]$windowLines[$recordIndex]
                    if (-not $script:SpecrewCitedTurnEntryMemo.TryGetValue($entryKey, [ref]$template)) {
                        $template = New-SpecrewCitedTurnEntryTemplate -Object $o -EntryType $entryType -Uuid $uuid -HostKey $hostKey -IdentityKind $identityKind -CodexTurnId $codexTurnId
                        if ($null -eq $template) { $template = $script:SpecrewCitedTurnNoEntry }
                        if ($script:SpecrewCitedTurnEntryMemoChars + $entryKey.Length -gt $script:SpecrewCitedTurnLineKeyLimit) {
                            $script:SpecrewCitedTurnEntryMemo.Clear(); $script:SpecrewCitedTurnEntryMemoChars = [long]0
                        }
                        $script:SpecrewCitedTurnEntryMemo[$entryKey] = $template
                        $script:SpecrewCitedTurnEntryMemoChars += $entryKey.Length
                    }
                }
                if ([object]::ReferenceEquals($template, $script:SpecrewCitedTurnNoEntry)) { continue }
                $slots.Add($template) | Out-Null
            }
            $walk = [pscustomobject]@{ Slots = $slots.ToArray(); ParentOf = $parentOf; Records = $records; HookEvents = $hookEvents }
            if ($null -ne $walks) { $walks[$walkKey] = $walk }
        }
        $parentOf = $walk.ParentOf
        $records = $walk.Records
        $hookEvents = $walk.HookEvents
        # An entry and a turn object of this call's own: the act identity is set on the turn below, for this read.
        foreach ($slot in $walk.Slots) {
            $entries.Add([pscustomobject]@{ Turn = [pscustomobject]$slot.Props; Base = $slot.Base; AsCited = $slot.AsCited; Session = $slot.Session; Author = $slot.Author }) | Out-Null
        }
        # Round 3 of 203 iteration 002's review (finding-be18f96e95952c83; the reviewer session's ruling, closing the class
        # T020 began for round E's finding-cf1fe81e0398f883): THE HOST'S OWN RECORDS ARE NO CITATION CANDIDATE. A compaction
        # summary (or a Stop-feedback record, the other host record Claude files under a running prompt ID) is the host's
        # text, never the message a citation names. They are left out once, here, before identities are resolved (so a
        # summary cannot take the reservation of the message it repeats) and before any branch reads the set, so every
        # branch - exact, by key, by message ID, and any added later - reads the same candidates. Intended: a citation that
        # names a summary directly ('entry:<uuid>') comes back not found and is refused.
        # The host's own text is a record the meta flag marks (a summary, Stop feedback) that names no sender in any field;
        # a record that names its sender (a scheduled prompt's turnOrigin) stays a candidate, so the sender check refuses it
        # with its own sentence.
        $candidates = [System.Collections.Generic.List[object]]::new()
        foreach ($candidate in $entries) {
            if (-not [bool]$candidate.Author.unnamed_host_text) { $candidates.Add($candidate) | Out-Null }
        }
        Resolve-SpecrewTranscriptEntryActIdentity -ProjectRoot $ProjectRoot -Entries $candidates -ParentOf $parentOf -Records $records -HookEvents $hookEvents
        # The citation names an entry by the act identity it resolved to, or by its record ('entry:<uuid>'). A message id,
        # or the id-and-text key from before the record resolved it, still names the newest entry it fits; a message id
        # fitting entries with different texts is ambiguous.
        # A host record that names its sender (a scheduled prompt, Stop feedback with fields) stays a candidate, so it is
        # refused with its own sentence when it is the one cited, but it never displaces a record a person could have
        # typed: in every branch the newest such record wins, and a host record is returned only when nothing else matches.
        # Round 4 (finding-d4b2f612fa8ffcf1): "a record a person could have typed" is the one answer
        # (Get-SpecrewTranscriptTurnAuthor), not the two host flags: an sdk program's newer record under the same key won.
        # Part A3: each entry's author is computed once, when the entry is built (it reads no field the resolver sets).
        $isHostRecord = { param($e) [bool]$e.Author.host_record }
        $pickNewest = {
            param([object[]]$Matched)
            $person = @($Matched | Where-Object { [bool]$_.Author.could_be_typed })
            if ($person.Count -ge 1) { return $person[$person.Count - 1] }
            if (@($Matched).Count -ge 1) { return @($Matched)[@($Matched).Count - 1] }
            return $null
        }
        $exactHit = & $pickNewest @($candidates | Where-Object { [string]$_.Turn.act_identity -ceq $cited -or ('entry:' + [string]$_.Turn.record_uuid) -ceq $cited })
        if ($null -ne $exactHit) { return [pscustomobject]@{ Turn = $exactHit.Turn; Reason = '' } }
        $keyHit = & $pickNewest @($candidates | Where-Object { [string]$_.Base -ceq $cited -or [string]$_.AsCited -ceq $cited })
        if ($null -ne $keyHit) { return [pscustomobject]@{ Turn = $keyHit.Turn; Reason = '' } }
        # The message-ID fallback keeps T020's exclusion whole: no meta-flagged or sidechain record, with fields or without.
        $byId = @($candidates | Where-Object { [string]$_.Turn.message_id -ceq $cited -and -not (& $isHostRecord $_) })
        $distinct = @($byId | ForEach-Object { $_.Base } | Sort-Object -Unique)  # specrew-dedup-not-a-path: act identities are lowercase SHA-256 hex
        if ($distinct.Count -gt 1) { return [pscustomobject]@{ Turn = $null; Reason = 'ambiguous-citation' } }
        if ($byId.Count -ge 1) { return [pscustomobject]@{ Turn = $byId[$byId.Count - 1].Turn; Reason = '' } }
    }

    if (-not [string]::IsNullOrWhiteSpace($PromptText)) {
        $hadRecord = $true
        # Co-review round 9: the text in the form the prompt router keyed it (ConvertTo-SpecrewTypedActText, trimmed).
        $cleanedPrompt = (ConvertTo-SpecrewTypedActText -Text $PromptText).Trim()
        if (-not [string]::IsNullOrWhiteSpace($cleanedPrompt)) { $PromptText = $cleanedPrompt }
        # The reservation the prompt hook wrote for this message (Invoke-SpecrewTypedAuthorityCapture), under the key and
        # content hash it computes: the message id's key, and the hash of the approval form's text, trimmed.
        $formText = [string]$PromptText
        try {
            $form = Resolve-SpecrewApprovalForm -Text $PromptText -HostKind $hostKey
            if ($null -ne $form -and -not [string]::IsNullOrWhiteSpace([string]$form.Text)) { $formText = [string]$form.Text }
        }
        catch { $formText = [string]$PromptText }
        # The router keys a message with an id by its act identity; one reserved before 203 by the 202 key.
        # Co-review round 8: or the router's own key for this prompt event, cited as it is (a second message with the same
        # text under the same prompt id is keyed by its prompt event).
        $reservationKeys = @(
            $cited
            [string](Get-SpecrewTypedActIdentity -Turn ([pscustomobject]@{ host = $hostKey; message_id = $cited; text = [string]$PromptText })).Identity
            [string](Get-SpecrewTypedTurnIdentity -Response $formText -HostKind $hostKey -MessageId $cited)
        )
        $contentHash = Get-SpecrewHumanAuthorityHash -Text $formText.Trim()
        $path = Get-SpecrewExhaustedTurnLedgerPath -ProjectRoot $ProjectRoot
        $reservation = $null
        $reservationAt = ''
        # 003 T024 part 1 (FR-104): the ledger's lines and their parses, read once in a process.
        $ledgerFile = Get-SpecrewExhaustedTurnLedgerFile -ProjectRoot $ProjectRoot
        if ($null -ne $ledgerFile) {
            for ($ledgerIndex = 0; $ledgerIndex -lt $ledgerFile.Lines.Count; $ledgerIndex++) {
                $line = [string]$ledgerFile.Lines[$ledgerIndex]
                $entry = $ledgerFile.Entries[$ledgerIndex]
                if ($null -eq $entry -or -not $entry.PSObject.Properties['turn_id'] -or $reservationKeys -cnotcontains [string]$entry.turn_id) { continue }
                if (-not $entry.PSObject.Properties['content_hash'] -or [string]$entry.content_hash -cne $contentHash) { continue }
                $event = if ($entry.PSObject.Properties['source_event']) { ([string]$entry.source_event).Trim().ToLowerInvariant() } else { '' }
                if ($event -in @('', 'stop', 'stop-transcript', 'agentstop')) { continue }
                $reservation = $entry
                # The time as written: ConvertFrom-Json would hand it back as a local [datetime].
                $atMatch = [regex]::Match($line, '"observed_at"\s*:\s*"([^"]+)"')
                $reservationAt = if ($atMatch.Success) { $atMatch.Groups[1].Value } else { '' }
                break
            }
        }
        if ($null -ne $reservation) {
            $origin = if ($reservation.PSObject.Properties['turn_origin'] -and -not [string]::IsNullOrWhiteSpace([string]$reservation.turn_origin)) { [string]$reservation.turn_origin } else { 'unknown' }
            # The key the router recorded it under, unless that is the 202 key (history), which is no act identity.
            $actIdentity = if ([string]$reservation.turn_id -ceq $reservationKeys[2]) { '' } else { [string]$reservation.turn_id }
            $turn = [pscustomobject]@{ host = $hostKey; message_id = $cited; message_identity = $identityKind; origin = $origin; text = [string]$PromptText; act_identity = $actIdentity; observed_at = $reservationAt }
            return [pscustomobject]@{ Turn = $turn; Reason = '' }
        }
    }
    return [pscustomobject]@{ Turn = $null; Reason = $(if ($hadRecord) { 'turn-not-in-host-record' } else { 'no-host-record' }) }
}

function Read-SpecrewCitedTypedTurnThroughProof {
    # Feature 207 E79 part A9b (the reviewer session's ruling, 18:12 12 Dec): Read-SpecrewCitedTypedTurn's answer for the
    # turn end, from a proof that still holds when there is one (Test-SpecrewCitedTurnProof, within the read's own window
    # and only for a declared identity on Claude), else from the read itself, which then keeps its proof when RecordProof is
    # set (New-SpecrewCitedTurnProof: the same eligibility, blocks, resolver version and append as the sender check's).
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [AllowNull()][AllowEmptyString()][string]$HostKind,
        [AllowNull()][AllowEmptyString()][string]$TurnIdentity,
        [AllowNull()][AllowEmptyString()][string]$TranscriptPath,
        [AllowNull()][AllowEmptyString()][string]$PromptText,
        [AllowNull()][AllowEmptyString()][string]$MessageIdentity,
        [switch]$RecordProof
    )
    # Read-SpecrewCitedTypedTurn's own window when the turn end calls it.
    $maxBytes = 2097152; $maxLines = 4000
    $cited = ([string]$TurnIdentity).Trim()
    $declared = (([string]$MessageIdentity).Trim() -cnotin @('stand-in', 'position-key'))
    $provable = ($declared -and ([string]$HostKind).Trim().ToLowerInvariant() -ceq 'claude' -and -not [string]::IsNullOrWhiteSpace($cited) -and
        -not [string]::IsNullOrWhiteSpace($TranscriptPath) -and [IO.File]::Exists($TranscriptPath))
    if ($provable) {
        $proved = Test-SpecrewCitedTurnProof -ProjectRoot $ProjectRoot -HostKind $HostKind -Citation $cited -TranscriptPath $TranscriptPath -MaxBytes $maxBytes -MaxLines $maxLines
        if ($null -ne $proved) { return [pscustomobject]@{ Turn = $proved; Reason = '' } }
    }
    $read = Read-SpecrewCitedTypedTurn -ProjectRoot $ProjectRoot -HostKind $HostKind -TurnIdentity $TurnIdentity -TranscriptPath $TranscriptPath -PromptText $PromptText `
        -MessageIdentity $MessageIdentity -MaxLines $maxLines -MaxBytes $maxBytes
    if ($RecordProof -and $provable -and $null -ne $read -and $null -ne $read.Turn) {
        $null = New-SpecrewCitedTurnProof -ProjectRoot $ProjectRoot -HostKind $HostKind -Citation $cited -TranscriptPath $TranscriptPath -Turn $read.Turn
    }
    return $read
}

function Get-SpecrewTypedTurnNames {
    # Feature 207 E84a (ii) (the reviewer session's ruling, 13 Dec): EVERY NAME A TYPED TURN HAS HAD, from the host's record
    # alone: the key of its message id and text, the key of its own record ('record:<uuid>'), its record ('entry:<uuid>'),
    # and the identity the reader resolved. A ledger row can rename a turn; it can never make a spent turn look unspent,
    # because "spent" is checked under each of these names.
    [OutputType([string[]])]
    param([AllowNull()]$Turn, [AllowNull()][AllowEmptyString()][string]$ResolvedIdentity)
    $names = [System.Collections.Generic.List[string]]::new()
    if (-not [string]::IsNullOrWhiteSpace($ResolvedIdentity)) { $names.Add($ResolvedIdentity.Trim()) | Out-Null }
    if ($null -eq $Turn) { return [string[]]@($names) }
    $get = { param($n) if ($Turn.PSObject.Properties[$n]) { [string]$Turn.$n } else { '' } }
    $plain = [pscustomobject]@{ host = (& $get 'host'); message_id = (& $get 'message_id'); message_identity = (& $get 'message_identity'); text = (& $get 'text') }
    $base = [string](Get-SpecrewTypedActIdentity -Turn $plain).Identity
    if (-not [string]::IsNullOrWhiteSpace($base)) { $names.Add($base) | Out-Null }
    $uuid = (& $get 'record_uuid').Trim()
    if (-not [string]::IsNullOrWhiteSpace($uuid)) {
        $own = [pscustomobject]@{ host = $plain.host; message_id = $plain.message_id; message_identity = $plain.message_identity; text = $plain.text; occurrence = ('record:' + $uuid) }
        $missed = [string](Get-SpecrewTypedActIdentity -Turn $own).Identity
        if (-not [string]::IsNullOrWhiteSpace($missed)) { $names.Add($missed) | Out-Null }
        $names.Add('entry:' + $uuid) | Out-Null
    }
    return [string[]]@($names | Select-Object -Unique)
}

function Test-SpecrewHostOrderLineMayHold {
    # Feature 207 E169 P1 and E185 (the reviewer session's rulings, 21:25 and 21:40 on 20 Dec): WHETHER A RAW JSONL LINE CAN
    # HOLD THE TOKEN once a JSON parser has read it. True when the line holds it as written (any case with -IgnoreCase), or
    # when it holds a JSON unicode escape and the token matches with any of its characters written as one. JSON writes a
    # letter, digit or hyphen only raw or as an escape, so a false answer means no parser can find the token in the line.
    # Beta43's filter was a case-sensitive Contains in front of an IgnoreCase marker regex, and missed escaped tokens: a
    # skipped newest marker made an older one "newest", which can turn a refusal into an acceptance.
    [OutputType([bool])]
    param([AllowNull()][AllowEmptyString()][string]$Line, [AllowNull()][AllowEmptyString()][string]$Token, [switch]$IgnoreCase)
    if ([string]::IsNullOrEmpty($Line) -or [string]::IsNullOrEmpty($Token)) { return $false }
    $comparison = if ($IgnoreCase) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
    if ($Line.IndexOf($Token, $comparison) -ge 0) { return $true }
    $escapeStart = ([string][char]92) + 'u'
    if ($Line.IndexOf($escapeStart, [StringComparison]::Ordinal) -lt 0) { return $false }
    if ($null -eq (Get-Variable -Name 'SpecrewHostOrderTokenPatterns' -Scope Script -ErrorAction SilentlyContinue)) {
        $script:SpecrewHostOrderTokenPatterns = [System.Collections.Generic.Dictionary[string, regex]]::new([StringComparer]::Ordinal)
    }
    $patternKey = $(if ($IgnoreCase) { 'i|' } else { 'c|' }) + $Token
    $pattern = $null
    if (-not $script:SpecrewHostOrderTokenPatterns.TryGetValue($patternKey, [ref]$pattern)) {
        $escaped = [regex]::Escape([string][char]92) + 'u'
        $hexOf = {
            # Each hex digit of the escape in either case, as JSON allows.
            param([char]$C)
            return ((([int]$C).ToString('x4').ToCharArray() | ForEach-Object { if ([char]::IsLetter($_)) { '[' + [char]::ToLowerInvariant($_) + [char]::ToUpperInvariant($_) + ']' } else { [string]$_ } }) -join '')
        }
        $pieces = foreach ($character in $Token.ToCharArray()) {
            # With case ignored, a letter may be written as the escape of either of its cases (the reviewer session, 22:05 on
            # 20 Dec): the IgnoreCase option folds the raw letter, never the code point inside an escape.
            $lower = [char]::ToLowerInvariant($character); $upper = [char]::ToUpperInvariant($character)
            $forms = if ($IgnoreCase -and $lower -cne $upper) { @($lower, $upper) } else { @($character) }
            $escapes = @($forms | ForEach-Object { $escaped + (& $hexOf $_) })
            '(?:' + [regex]::Escape([string]$character) + '|' + ($escapes -join '|') + ')'
        }
        $options = [System.Text.RegularExpressions.RegexOptions]::CultureInvariant
        if ($IgnoreCase) { $options = $options -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase }
        $pattern = [regex]::new(($pieces -join ''), $options)
        $script:SpecrewHostOrderTokenPatterns[$patternKey] = $pattern
    }
    return $pattern.IsMatch($Line)
}

function Resolve-SpecrewRealPath {
    # Feature 207 E169 P3: WHERE A PATH REALLY IS - every link on the way followed, and on Windows each name as the disk
    # spells it (a short 8.3 alias or another case gives the long name). '..' is taken as the OS takes it: by the text on
    # Windows, on the disk after the links before it elsewhere. $null when any part does not exist or cannot be followed.
    [OutputType([string])]
    param([AllowNull()][AllowEmptyString()][string]$Path, [int]$Depth = 0)
    if ([string]::IsNullOrWhiteSpace($Path) -or $Depth -gt 16) { return $null }
    try {
        $start = if ($IsWindows) { [IO.Path]::GetFullPath($Path) } else { [IO.Path]::Combine([IO.Directory]::GetCurrentDirectory(), $Path) }
        $root = [IO.Path]::GetPathRoot($start)
        if ([string]::IsNullOrEmpty($root)) { return $null }
        $current = $root
        $separators = [char[]]@([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
        foreach ($segment in $start.Substring($root.Length).Split($separators, [StringSplitOptions]::RemoveEmptyEntries)) {
            if ($segment -ceq '.') { continue }
            if ($segment -ceq '..') { $parent = [IO.Path]::GetDirectoryName($current); if (-not [string]::IsNullOrEmpty($parent)) { $current = $parent }; continue }
            if ($segment.IndexOfAny([char[]]@('*', '?')) -ge 0) { return $null }
            $next = [IO.Path]::Combine($current, $segment)
            if ($IsWindows) {
                $spelled = @([IO.Directory]::EnumerateFileSystemEntries($current, $segment))
                if ($spelled.Count -ne 1) { return $null }
                $next = [string]$spelled[0]
            }
            $info = if ([IO.Directory]::Exists($next)) { [IO.FileSystemInfo][IO.DirectoryInfo]::new($next) } elseif ([IO.File]::Exists($next)) { [IO.FileSystemInfo][IO.FileInfo]::new($next) } else { return $null }
            if ($null -ne $info.LinkTarget) {
                $target = $info.ResolveLinkTarget($true)
                if ($null -eq $target) { return $null }
                $next = Resolve-SpecrewRealPath -Path $target.FullName -Depth ($Depth + 1)
                if ($null -eq $next) { return $null }
            }
            $current = $next
        }
        return $current
    }
    catch { return $null }
}

function Get-SpecrewHostSessionHome {
    # Feature 207 E169 P3: the host's own folder, where its session transcripts live: Claude CLAUDE_CONFIG_DIR, else
    # ~/.claude; Codex CODEX_HOME, else ~/.codex. $null for any other host.
    [OutputType([string])]
    param([AllowNull()][AllowEmptyString()][string]$HostKey)
    $variable = switch -CaseSensitive ($HostKey) { 'claude' { 'CLAUDE_CONFIG_DIR' } 'codex' { 'CODEX_HOME' } default { $null } }
    if ($null -eq $variable) { return $null }
    $set = [Environment]::GetEnvironmentVariable($variable)
    if (-not [string]::IsNullOrWhiteSpace($set)) { return [string]$set }
    $userHome = if ($IsWindows) { [string]$env:USERPROFILE } else { [string]$env:HOME }
    if ([string]::IsNullOrWhiteSpace($userHome)) { $userHome = [string]$HOME }
    if ([string]::IsNullOrWhiteSpace($userHome)) { return $null }
    return (Join-Path $userHome ('.' + $HostKey))
}

function Test-SpecrewStoredTranscriptLocation {
    # Feature 207 E169 P3 (the reviewer session's ruling, 21:25 on 20 Dec): A TRANSCRIPT PATH READ FROM A STORED RECORD IS
    # READ ONLY WHERE THE HOST KEEPS ITS SESSIONS. Claude: <CLAUDE_CONFIG_DIR or ~/.claude>/projects/<folder>/<session
    # id>.jsonl. Codex: <CODEX_HOME or ~/.codex>/sessions/**/rollout-*-<session id>.jsonl. Never inside the project, whatever
    # the host folder is set to. Judged on the real path (Resolve-SpecrewRealPath), so .. and links cannot move a file into
    # place. Without a recorded session id the name must still have a session id's shape. A path the host's hook handed in
    # during the hook is trusted as it is and does not come here. Returns { Ok; Reason; Path } - Path the real path.
    [OutputType([pscustomobject])]
    param(
        [AllowNull()][AllowEmptyString()][string]$HostKind,
        [AllowNull()][AllowEmptyString()][string]$TranscriptPath,
        [AllowNull()][AllowEmptyString()][string]$SessionId,
        [AllowNull()][AllowEmptyString()][string]$ProjectRoot
    )
    $refuse = { param([string]$Why) [pscustomobject]@{ Ok = $false; Reason = ('transcript-location:' + $Why); Path = $null } }
    $hostKey = ([string]$HostKind).Trim().ToLowerInvariant()
    $homePath = Get-SpecrewHostSessionHome -HostKey $hostKey
    if ($null -eq $homePath) { return (& $refuse 'host-keeps-no-sessions') }
    $real = Resolve-SpecrewRealPath -Path $TranscriptPath
    if ($null -eq $real) { return (& $refuse 'unresolvable') }
    $homeReal = Resolve-SpecrewRealPath -Path $homePath
    if ($null -eq $homeReal) { return (& $refuse 'host-folder-unresolvable') }
    if (-not (Get-Command -Name 'Get-ContinuousCoReviewPathComparison' -ErrorAction SilentlyContinue)) {
        $pathIdentityHelper = Join-Path (Split-Path -Parent $PSScriptRoot) 'continuous-co-review/path-identity.ps1'
        if (Test-Path -LiteralPath $pathIdentityHelper -PathType Leaf) { . $pathIdentityHelper }
    }
    $comparisonFor = {
        # Case from the volume, through the path-identity primitive; when it cannot tell, the direction that refuses more.
        param([string]$At, [string]$WhenUndetermined)
        $fallback = if ($WhenUndetermined -ceq 'same') { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
        if (-not (Get-Command -Name 'Get-ContinuousCoReviewPathComparison' -ErrorAction SilentlyContinue)) { return $fallback }
        try { return (Get-ContinuousCoReviewPathComparison -Path $At -WhenUndetermined $WhenUndetermined) } catch { return $fallback }
    }
    $isWithin = { param([string]$Child, [string]$Parent, [StringComparison]$How) $p = $Parent.TrimEnd([char[]]@([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)); return ([string]::Equals($Child, $p, $How) -or $Child.StartsWith($p + [IO.Path]::DirectorySeparatorChar, $How)) }
    if (-not [string]::IsNullOrWhiteSpace($ProjectRoot)) {
        $projectReal = Resolve-SpecrewRealPath -Path $ProjectRoot
        if ($null -eq $projectReal) { return (& $refuse 'project-unresolvable') }
        if (& $isWithin $real $projectReal (& $comparisonFor $projectReal 'same')) { return (& $refuse 'inside-project') }
    }
    $how = & $comparisonFor $homeReal 'distinct'
    $guidShape = '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
    $sid = ([string]$SessionId).Trim()
    if (-not [string]::IsNullOrEmpty($sid) -and $sid -cnotmatch ('^' + $guidShape + '$')) { return (& $refuse 'session-id-malformed') }
    $name = [IO.Path]::GetFileName($real)
    if ($hostKey -ceq 'claude') {
        $folder = [IO.Path]::GetDirectoryName($real)
        $projects = [IO.Path]::Combine($homeReal, 'projects')
        if ([string]::IsNullOrEmpty($folder) -or -not [string]::Equals([IO.Path]::GetDirectoryName($folder), $projects, $how)) { return (& $refuse 'outside-host-sessions') }
        $named = if ([string]::IsNullOrEmpty($sid)) { $name -cmatch ('^' + $guidShape + '\.jsonl$') } else { $name -ceq ($sid + '.jsonl') }
        if (-not $named) { return (& $refuse 'not-the-session-file') }
    }
    else {
        if (-not (& $isWithin $real ([IO.Path]::Combine($homeReal, 'sessions')) $how) -or [string]::Equals($real, [IO.Path]::Combine($homeReal, 'sessions'), $how)) { return (& $refuse 'outside-host-sessions') }
        $named = if ([string]::IsNullOrEmpty($sid)) { $name -cmatch ('^rollout-.+-' + $guidShape + '\.jsonl$') } else { $name.StartsWith('rollout-', [StringComparison]::Ordinal) -and $name.EndsWith(('-' + $sid + '.jsonl'), [StringComparison]::Ordinal) }
        if (-not $named) { return (& $refuse 'not-the-session-file') }
    }
    return [pscustomobject]@{ Ok = $true; Reason = 'located'; Path = $real }
}

function Get-SpecrewHostOrderMemoKey {
    # Feature 207 E169 P1 (ruling (b)): the key of the guard's shared result, from everything its decision reads: the mode,
    # the host, the turn's ids, the boundary and crossing, each transcript the scan can read (path, length, last write) and
    # the project's start-context (its bytes, which the time rule reads). $null when the call is not shared: a prompt-time
    # read (it reads the clock), or anything that cannot be read for the key. P3: the session id and the host's folder, which
    # the answered mode's location rule reads.
    [OutputType([string])]
    param([string]$HostKey, [string]$TranscriptPath, $Turn, [string]$ToBoundary, [string]$CrossingId, [string]$CurrentTranscriptPath, [string]$ProjectRoot, [string]$Mode, [bool]$PromptTime, [string]$SessionId)
    if ($PromptTime) { return $null }
    try {
        $stat = { param([string]$Path) if ([string]::IsNullOrWhiteSpace($Path) -or -not [IO.File]::Exists($Path)) { return '-' }; $i = [IO.FileInfo]::new([IO.Path]::GetFullPath($Path)); return ('{0}|{1}|{2}' -f $i.FullName, $i.Length, $i.LastWriteTimeUtc.Ticks) }
        $get = { param($n) if ($null -ne $Turn -and $Turn.PSObject.Properties[$n]) { [string]$Turn.$n } else { '' } }
        $parts = [System.Collections.Generic.List[string]]::new()
        foreach ($value in @($Mode, $HostKey, (& $get 'record_uuid').Trim(), (& $get 'message_id').Trim(), ([string]$ToBoundary).Trim().ToLowerInvariant(), ([string]$CrossingId).Trim().ToLowerInvariant(), ([string]$SessionId).Trim(), [string](Get-SpecrewHostSessionHome -HostKey $HostKey))) { $parts.Add([string]$value) | Out-Null }
        $parts.Add((& $stat $TranscriptPath)) | Out-Null
        $parts.Add((& $stat $CurrentTranscriptPath)) | Out-Null
        if ($HostKey -ceq 'claude' -and -not [string]::IsNullOrWhiteSpace($TranscriptPath) -and [IO.File]::Exists($TranscriptPath)) {
            $siblings = @([IO.Directory]::EnumerateFiles([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($TranscriptPath)), '*.jsonl') | Sort-Object -Property { $_ } -CaseSensitive)
            foreach ($sibling in $siblings) { $parts.Add((& $stat $sibling)) | Out-Null }
        }
        $context = '-'
        if (-not [string]::IsNullOrWhiteSpace($ProjectRoot)) {
            $contextFile = Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) '.specrew/start-context.json'
            $context = [IO.Path]::GetFullPath($ProjectRoot) + '|'
            if ([IO.File]::Exists($contextFile)) { $context += [Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData([IO.File]::ReadAllBytes($contextFile))) }
        }
        $parts.Add($context) | Out-Null
        return ($parts -join [string][char]31)
    }
    catch { return $null }
}

function Test-SpecrewCitedVerdictAfterPacket {
    # Feature 207 E169 P1 (the reviewer session's ruling (b), 21:25 on 20 Dec): THE HOST-ORDER GUARD, WITH ITS RESULT SHARED IN
    # THIS PROCESS. The readers of one boundary sync each ask the same question; the first call scans and the others reuse its
    # answer while nothing the decision reads has changed (Get-SpecrewHostOrderMemoKey). Process memory only, never written to
    # disk. The decision itself is Invoke-SpecrewCitedVerdictOrderScan's.
    [OutputType([pscustomobject])]
    param(
        [AllowNull()][AllowEmptyString()][string]$HostKind,
        [AllowNull()][AllowEmptyString()][string]$TranscriptPath,
        [AllowNull()]$Turn,
        [AllowNull()][AllowEmptyString()][string]$ToBoundary,
        [AllowNull()][AllowEmptyString()][string]$CrossingId,
        [AllowNull()][AllowEmptyString()][string]$CurrentTranscriptPath,
        [AllowNull()][AllowEmptyString()][string]$ProjectRoot,
        [switch]$PromptTime,
        # Feature 207 E169 P3: 'waiting' (the crossing waiting now, read during the hook) or 'answered' (which packet a stored
        # verdict's turn answered, for a later reader; its transcript path comes from a stored record, so its location is
        # checked). SessionId is the recorded session, which names the host's transcript file.
        [ValidateSet('waiting', 'answered')][string]$Mode = 'waiting',
        [AllowNull()][AllowEmptyString()][string]$SessionId
    )
    $hostKey = ([string]$HostKind).Trim().ToLowerInvariant()
    $readEveryLine = $null -ne (Get-Variable -Name 'SpecrewHostOrderReadEveryLine' -Scope Script -ErrorAction SilentlyContinue) -and [bool]$script:SpecrewHostOrderReadEveryLine
    $key = if ($readEveryLine) { $null } else { Get-SpecrewHostOrderMemoKey -HostKey $hostKey -TranscriptPath $TranscriptPath -Turn $Turn -ToBoundary $ToBoundary -CrossingId $CrossingId -CurrentTranscriptPath $CurrentTranscriptPath -ProjectRoot $ProjectRoot -Mode $Mode -PromptTime ([bool]$PromptTime -and $Mode -ceq 'waiting') -SessionId $SessionId }
    if ($null -eq (Get-Variable -Name 'SpecrewHostOrderMemo' -Scope Script -ErrorAction SilentlyContinue) -or $null -eq $script:SpecrewHostOrderMemo) {
        $script:SpecrewHostOrderMemo = [System.Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
    }
    $known = $null
    if ($null -ne $key -and $script:SpecrewHostOrderMemo.TryGetValue($key, [ref]$known)) {
        return [pscustomobject]@{ Ok = [bool]$known.Ok; Applies = [bool]$known.Applies; Reason = [string]$known.Reason }
    }
    $decided = Invoke-SpecrewCitedVerdictOrderScan @PSBoundParameters
    if ($null -ne $key) { $script:SpecrewHostOrderMemo[$key] = [pscustomobject]@{ Ok = [bool]$decided.Ok; Applies = [bool]$decided.Applies; Reason = [string]$decided.Reason } }
    return $decided
}

function Invoke-SpecrewCitedVerdictOrderScan {
    # Feature 207 E84a (i) (the reviewer session's rulings C1 and C2, 13 Dec): HOST ORDER IS THE MAIN GUARD FOR A CITED
    # BOUNDARY VERDICT. It counts only when the newest packet marker for its boundary - searched by the host's own record
    # time across the cited turn's transcript, the session files beside it, and the current transcript - names the
    # crossing waiting now (the marker carries the crossing id), and the cited record comes after that marker in the same
    # file. Everything is read from the host's transcripts; nothing under .specrew is consulted, so a lost or rewritten
    # ledger or history cannot make an old verdict answer a new crossing: a later crossing is only ever presented through a
    # packet whose marker comes after the old verdict, and it names another crossing. Claude and Codex, whose transcripts
    # carry the assistant records; other hosts are not judged here (Applies = $false). A turn read from the prompt at prompt
    # time has no record yet: it is placed at the end of the current transcript. Returns { Ok; Applies; Reason }.
    [OutputType([pscustomobject])]
    param(
        [AllowNull()][AllowEmptyString()][string]$HostKind,
        [AllowNull()][AllowEmptyString()][string]$TranscriptPath,
        [AllowNull()]$Turn,
        [AllowNull()][AllowEmptyString()][string]$ToBoundary,
        [AllowNull()][AllowEmptyString()][string]$CrossingId,
        [AllowNull()][AllowEmptyString()][string]$CurrentTranscriptPath,
        # Feature 207 E84a P1: where the waiting crossing's recorded time is read, when no packet can be.
        [AllowNull()][AllowEmptyString()][string]$ProjectRoot,
        [switch]$PromptTime,
        [ValidateSet('waiting', 'answered')][string]$Mode = 'waiting',
        [AllowNull()][AllowEmptyString()][string]$SessionId
    )
    $result = { param([bool]$Ok, [bool]$Applies, [string]$Reason) [pscustomobject]@{ Ok = $Ok; Applies = $Applies; Reason = $Reason } }
    $hostKey = ([string]$HostKind).Trim().ToLowerInvariant()
    if ($hostKey -cnotin @('claude', 'codex')) { return (& $result $true $false 'host-order-not-applicable') }
    $answered = $Mode -ceq 'answered'
    if ($answered) {
        # Feature 207 E169 P3: a stored record's path - nothing is read until it is shown to be the host's own session file,
        # and from then on its real path is the one read. A stored entry names its crossing; one that does not is refused.
        $PromptTime = $false
        if ([string]::IsNullOrWhiteSpace($TranscriptPath) -or -not [IO.File]::Exists($TranscriptPath)) { return (& $result $false $true 'no-transcript') }
        $located = Test-SpecrewStoredTranscriptLocation -HostKind $hostKey -TranscriptPath $TranscriptPath -SessionId $SessionId -ProjectRoot $ProjectRoot
        if (-not $located.Ok) { return (& $result $false $true ([string]$located.Reason)) }
        $TranscriptPath = [string]$located.Path
        if ([string]::IsNullOrWhiteSpace($CrossingId)) { return (& $result $false $true 'entry-names-no-crossing') }
    }
    if ([string]::IsNullOrWhiteSpace($TranscriptPath) -or -not [IO.File]::Exists($TranscriptPath)) {
        # A prompt-time read with no transcript names no record to place; a cited record must be in its transcript.
        if ($PromptTime) { return (& $result $true $false 'no-transcript-at-prompt') }
        return (& $result $false $true 'no-transcript')
    }
    $to = ([string]$ToBoundary).Trim().ToLowerInvariant()
    if ([string]::IsNullOrWhiteSpace($to)) { return (& $result $false $true 'no-crossing') }
    $citedFile = [IO.Path]::GetFullPath($TranscriptPath)
    # Ordinal: a file named twice in different case is read twice, and a tie keeps the cited file's marker.
    $samePath = { param([string]$Left, [string]$Right) [string]::Equals($Left, $Right, [StringComparison]::Ordinal) }
    $markerRx = [regex]::new('SPECREW-VERDICT-BOUNDARY:\s*([a-z-]+)\s*(?:->|→|to)\s*([a-z-]+)(?:\s*@\s*(crossing-[0-9a-f]{8,}))?', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
    $readTime = {
        param($o)
        $value = if ($null -ne $o -and $o.PSObject.Properties['timestamp']) { $o.timestamp } else { $null }
        # ConvertFrom-Json hands an ISO time back as a [datetime]; its instant is kept to the tick.
        if ($value -is [DateTimeOffset]) { return $value }
        if ($value -is [DateTime]) { return [DateTimeOffset]::new($value.ToUniversalTime()) }
        $raw = [string]$value
        $parsed = [DateTimeOffset]::MinValue
        if (-not [string]::IsNullOrWhiteSpace($raw) -and [DateTimeOffset]::TryParse($raw, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AssumeUniversal, [ref]$parsed)) { return $parsed }
        return $null
    }
    $get = { param($n) if ($null -ne $Turn -and $Turn.PSObject.Properties[$n]) { [string]$Turn.$n } else { '' } }
    $recordUuid = (& $get 'record_uuid').Trim()
    $messageId = (& $get 'message_id').Trim()

    # Where the cited record sits in its file: its line and its host time.
    $citedLine = -1; $citedTime = $null; $lineCount = 0
    $index = 0
    # Feature 207 E169 P1 and E185: each line is tested once, inline, before anything else - the token as written, or any JSON
    # unicode escape - and only a line that passes is checked exactly (Test-SpecrewHostOrderLineMayHold) and parsed. The test
    # holds for every line a parser can accept, so the scan decides as one that parses every line; the per-line statements
    # it skips were most of the guard's time (10.8 s on a 106,031-line transcript). The differential tests set
    # SpecrewHostOrderReadEveryLine to read every line, as their oracle.
    $readEveryLine = $null -ne (Get-Variable -Name 'SpecrewHostOrderReadEveryLine' -Scope Script -ErrorAction SilentlyContinue) -and [bool]$script:SpecrewHostOrderReadEveryLine
    $script:SpecrewHostOrderScanCount = 1 + $(if ($null -ne (Get-Variable -Name 'SpecrewHostOrderScanCount' -Scope Script -ErrorAction SilentlyContinue) -and $null -ne $script:SpecrewHostOrderScanCount) { [int]$script:SpecrewHostOrderScanCount } else { 0 })
    $escapeStart = ([string][char]92) + 'u'
    $needle = if ($hostKey -ceq 'claude') { $recordUuid } else { $messageId }
    if ([string]::IsNullOrEmpty($needle)) { $needle = $null }
    foreach ($line in [IO.File]::ReadLines($citedFile)) {
        $index++
        if ($null -eq $needle -or $citedLine -ge 0) { continue }
        if (-not $readEveryLine -and -not $line.Contains($needle) -and -not $line.Contains($escapeStart)) { continue }
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        if (-not $readEveryLine) {
            if (-not (Test-SpecrewHostOrderLineMayHold -Line $line -Token $needle)) { continue }
            if ($hostKey -ceq 'codex' -and -not (Test-SpecrewHostOrderLineMayHold -Line $line -Token 'turn_context')) { continue }
        }
        $o = $null
        try { $o = $line | ConvertFrom-Json -Depth 8 -ErrorAction Stop } catch { continue }
        $match = if ($hostKey -ceq 'claude') { $o.PSObject.Properties['uuid'] -and [string]$o.uuid -ceq $recordUuid }
        else { [string](Get-SpecrewConversationProp $o 'type') -ceq 'turn_context' -and $o.PSObject.Properties['payload'] -and $null -ne $o.payload -and $o.payload.PSObject.Properties['turn_id'] -and [string]$o.payload.turn_id -ceq $messageId }
        if ($match) { $citedLine = $index; $citedTime = & $readTime $o }
    }
    $lineCount = $index
    if ($citedLine -lt 0) {
        # At prompt time the host has not yet written the record: the turn is the newest thing in the current transcript.
        if (-not $PromptTime) { return (& $result $false $true 'turn-not-in-transcript') }
        $citedLine = $lineCount + 1
        $citedTime = [DateTimeOffset]::UtcNow
    }

    # A line's packet marker for this boundary, read as the host wrote it: { Time; Crossing }, or $null. An assistant record
    # only - a typed message quoting a marker presents nothing - and its content's last marker.
    $markerOf = {
        param([string]$Line)
        if ([string]::IsNullOrWhiteSpace($Line)) { return $null }
        if (-not $readEveryLine -and -not (Test-SpecrewHostOrderLineMayHold -Line $Line -Token 'SPECREW-VERDICT-BOUNDARY' -IgnoreCase)) { return $null }
        $o = $null
        try { $o = $Line | ConvertFrom-Json -Depth 8 -ErrorAction Stop } catch { return $null }
        $content = $null
        if ($hostKey -ceq 'claude') {
            if ([string](Get-SpecrewConversationProp $o 'type') -cne 'assistant' -or -not $o.PSObject.Properties['message'] -or $null -eq $o.message) { return $null }
            $content = Get-SpecrewConversationProp $o.message 'content'
        }
        else {
            $payload = Get-SpecrewConversationProp $o 'payload'
            if ([string](Get-SpecrewConversationProp $o 'type') -cne 'response_item' -or $null -eq $payload -or [string](Get-SpecrewConversationProp $payload 'role') -cne 'assistant') { return $null }
            $content = Get-SpecrewConversationProp $payload 'content'
        }
        $found = $markerRx.Matches(((Get-SpecrewConversationContentText -Content $content) -join "`n"))
        if ($found.Count -eq 0) { return $null }
        $marker = $found[$found.Count - 1]
        if ($marker.Groups[2].Value.Trim().ToLowerInvariant() -cne $to) { return $null }
        return [pscustomobject]@{ Time = (& $readTime $o); Crossing = $marker.Groups[3].Value.Trim().ToLowerInvariant() }
    }

    if ($answered) {
        # Feature 207 E169 P3 (the reviewer session's ruling, 21:25 on 20 Dec): WHICH PACKET THE TURN ANSWERED - the newest
        # marker for the boundary before the cited record. In its own file that is the last one above it; on Claude, a
        # session file beside it may hold a newer one written before the turn (an approval typed in a fresh session answers
        # the packet the previous session showed). Packets after the turn - the crossings that came next - do not matter.
        $answeredMarker = $null
        $index = 0
        foreach ($line in [IO.File]::ReadLines($citedFile)) {
            $index++
            if ($index -ge $citedLine) { break }
            if (-not $readEveryLine -and $line.IndexOf('SPECREW-VERDICT-BOUNDARY', [StringComparison]::OrdinalIgnoreCase) -lt 0 -and -not $line.Contains($escapeStart)) { continue }
            $read = & $markerOf $line
            if ($null -ne $read) { $answeredMarker = $read }
        }
        # A marker with no host time cannot be ordered against another file's; then the cited file's own order decides.
        if ($hostKey -ceq 'claude' -and $null -ne $citedTime -and ($null -eq $answeredMarker -or $null -ne $answeredMarker.Time)) {
            try {
                foreach ($sibling in [IO.Directory]::EnumerateFiles([IO.Path]::GetDirectoryName($citedFile), '*.jsonl')) {
                    $full = [IO.Path]::GetFullPath($sibling)
                    if (& $samePath $full $citedFile) { continue }
                    # A link in the host's folder is not one of its session files.
                    if ($null -ne [IO.FileInfo]::new($full).LinkTarget) { continue }
                    # A file last written before the newest marker so far cannot hold a newer one.
                    if ($null -ne $answeredMarker -and [IO.File]::GetLastWriteTimeUtc($full) -lt $answeredMarker.Time.UtcDateTime) { continue }
                    foreach ($line in [IO.File]::ReadLines($full)) {
                        if (-not $readEveryLine -and $line.IndexOf('SPECREW-VERDICT-BOUNDARY', [StringComparison]::OrdinalIgnoreCase) -lt 0 -and -not $line.Contains($escapeStart)) { continue }
                        $read = & $markerOf $line
                        if ($null -eq $read -or $null -eq $read.Time -or $read.Time -ge $citedTime) { continue }
                        if ($null -eq $answeredMarker -or $read.Time -gt $answeredMarker.Time) { $answeredMarker = $read }
                    }
                }
            }
            catch { $null = $_ }
        }
        if ($null -eq $answeredMarker) { return (& $result $false $true 'no-answered-packet') }
        if ([string]::IsNullOrWhiteSpace($answeredMarker.Crossing)) { return (& $result $false $true 'answered-packet-names-no-crossing') }
        if ($answeredMarker.Crossing -cne ([string]$CrossingId).Trim().ToLowerInvariant()) { return (& $result $false $true 'answered-another-crossing') }
        return (& $result $true $true 'answered-packet')
    }

    # Every packet marker for this boundary, in the cited file, the session files beside it written since the turn, and the
    # current transcript.
    $files = [System.Collections.Generic.List[string]]::new()
    $files.Add($citedFile) | Out-Null
    if (-not [string]::IsNullOrWhiteSpace($CurrentTranscriptPath) -and [IO.File]::Exists($CurrentTranscriptPath)) {
        $current = [IO.Path]::GetFullPath($CurrentTranscriptPath)
        if (-not (& $samePath $current $citedFile)) { $files.Add($current) | Out-Null }
    }
    if ($hostKey -ceq 'claude' -and $null -ne $citedTime) {
        try {
            foreach ($sibling in [IO.Directory]::EnumerateFiles([IO.Path]::GetDirectoryName($citedFile), '*.jsonl')) {
                $full = [IO.Path]::GetFullPath($sibling)
                if (@($files | Where-Object { & $samePath $_ $full }).Count -gt 0) { continue }
                if ([IO.File]::GetLastWriteTimeUtc($full) -lt $citedTime.UtcDateTime.AddMinutes(-1)) { continue }
                $files.Add($full) | Out-Null
            }
        }
        catch { $null = $_ }
    }
    $newest = $null
    foreach ($file in $files) {
        $isCited = & $samePath $file $citedFile
        $index = 0
        foreach ($line in [IO.File]::ReadLines($file)) {
            $index++
            # E169 P1 and E185: the marker in any case, as the marker regex reads it, or a line with a JSON unicode escape.
            if (-not $readEveryLine -and $line.IndexOf('SPECREW-VERDICT-BOUNDARY', [StringComparison]::OrdinalIgnoreCase) -lt 0 -and -not $line.Contains($escapeStart)) { continue }
            $read = & $markerOf $line
            if ($null -eq $read) { continue }
            $time = $read.Time
            # A marker with no host time is placed by its line in the cited file; in another file it cannot be placed.
            if ($null -eq $time -and -not $isCited) { continue }
            $candidate = [pscustomobject]@{ File = $file; Line = $index; Time = $time; Crossing = $read.Crossing; IsCited = $isCited }
            if ($null -eq $newest) { $newest = $candidate; continue }
            $later = if ($null -ne $candidate.Time -and $null -ne $newest.Time -and $candidate.Time -ne $newest.Time) { $candidate.Time -gt $newest.Time }
            elseif ((& $samePath $candidate.File $newest.File)) { $candidate.Line -gt $newest.Line }
            else { $false }
            if ($later) { $newest = $candidate }
        }
    }
    $waitingId = ([string]$CrossingId).Trim().ToLowerInvariant()
    # Feature 207 E84a P1 (the reviewer session's ruling, 14 Dec): WHERE NO HOST PACKET IS READABLE, THE ORDER RULE FALLS BACK
    # TO "TYPED AFTER THE CROSSING WAS RECORDED". A verdict typed in a genuinely new session (the packet sits in an older
    # session file, which the scan above does not read), or in a new Codex rollout, has no packet here; refusing it refused
    # the human's real approval. The waiting crossing's recorded_at is written by the sync when the crossing is recorded,
    # before any packet for it, so a turn typed before it cannot answer it: a cycle-1 turn cited for a later crossing is
    # still refused. That is no weaker than before E84a, which had no order rule at all. recorded_at is a Specrew-written
    # field, so a rewrite of start-context could move it: the same trust class as the ledger, and used only where no host
    # packet exists. With no recorded time, or no host time on the cited record, the order cannot be told: refused, named.
    $timeRule = {
        if ($null -eq $citedTime) { return (& $result $false $true 'crossing-time-unknown') }
        $recordedAt = $null
        try {
            if (-not [string]::IsNullOrWhiteSpace($ProjectRoot)) {
                $contextFile = Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) '.specrew/start-context.json'
                if ([IO.File]::Exists($contextFile)) {
                    $context = [IO.File]::ReadAllText($contextFile) | ConvertFrom-Json -Depth 32 -ErrorAction Stop
                    $enforcement = if ($context.PSObject.Properties['boundary_enforcement']) { $context.boundary_enforcement } else { $null }
                    $pendingCrossing = if ($null -ne $enforcement -and $enforcement.PSObject.Properties['pending_crossing']) { $enforcement.pending_crossing } else { $null }
                    if ($null -ne $pendingCrossing -and $pendingCrossing.PSObject.Properties['recorded_at']) {
                        $pendingId = if ($pendingCrossing.PSObject.Properties['crossing_id']) { ([string]$pendingCrossing.crossing_id).Trim().ToLowerInvariant() } else { '' }
                        if ([string]::IsNullOrWhiteSpace($waitingId) -or $pendingId -ceq $waitingId) {
                            $recordedAt = & $readTime ([pscustomobject]@{ timestamp = $pendingCrossing.recorded_at })
                        }
                    }
                    elseif ([string]::IsNullOrWhiteSpace($waitingId) -and $null -ne $enforcement -and -not $enforcement.PSObject.Properties['pending_crossing'] -and
                        $context.PSObject.Properties['session_state'] -and $null -ne $context.session_state -and $context.session_state.PSObject.Properties['recorded_at']) {
                        # LEGACY PENDING SHAPE (decided once, as WL1): a project whose state predates crossing-scoped pending
                        # has no pending_crossing field at all - only new code writes it - and its waiting crossing is the
                        # session_state's, whose recorded_at is that arrival's time. Used only when the field is absent.
                        $recordedAt = & $readTime ([pscustomobject]@{ timestamp = $context.session_state.recorded_at })
                    }
                }
            }
        }
        catch { $recordedAt = $null }
        if ($null -eq $recordedAt) { return (& $result $false $true 'crossing-time-unknown') }
        if ($citedTime -lt $recordedAt) { return (& $result $false $true 'typed-before-crossing') }
        return (& $result $true $true 'typed-after-crossing')
    }
    if ($null -eq $newest) { return (& $timeRule) }
    # Feature 207 E84a P2: a marker with no "@ crossing-" suffix was written before markers carried the crossing (FR-024),
    # or by a pending state with no crossing id. It names no crossing, so it is not "another crossing": a cited record
    # before it in the same file is still not after it, and otherwise the recorded time decides, as with no packet.
    if ([string]::IsNullOrWhiteSpace($newest.Crossing)) {
        if ($newest.IsCited -and $citedLine -le $newest.Line) { return (& $result $false $true 'not-after-packet') }
        return (& $timeRule)
    }
    if (-not [string]::IsNullOrWhiteSpace($waitingId) -and $newest.Crossing -cne $waitingId) { return (& $result $false $true 'packet-of-another-crossing') }
    if (-not $newest.IsCited) { return (& $result $false $true 'newer-packet-elsewhere') }
    if ($citedLine -le $newest.Line) { return (& $result $false $true 'not-after-packet') }
    return (& $result $true $true 'after-packet')
}

function Get-SpecrewVerdictOrderRefusalText {
    # Feature 207 E84a P1 (the reviewer session's ruling, 14 Dec): THE TWO ORDER REFUSALS A REAL APPROVAL CAN MEET, SAID
    # PLAINLY. Each says what was not recorded, why, that nothing is lost, and the one way on. Empty for any other reason.
    [OutputType([string])]
    param([AllowNull()][AllowEmptyString()][string]$Reason, [AllowNull()][AllowEmptyString()][string]$ToBoundary)
    $short = ([string]$Reason).Trim()
    if ($short.StartsWith('verdict-not-after-packet:', [StringComparison]::Ordinal)) { $short = $short.Substring('verdict-not-after-packet:'.Length) }
    $to = ([string]$ToBoundary).Trim()
    $phrase = if ([string]::IsNullOrWhiteSpace($to)) { 'the approval line' } else { "'approved for $to'" }
    if ($short -ceq 'typed-before-crossing') {
        return ("Specrew did not record this approval: it was typed before this boundary was waiting. Nothing you wrote is lost. Type {0} again now, as a normal chat message." -f $phrase)
    }
    if ($short -ceq 'crossing-time-unknown') {
        return ("Specrew did not record this approval: it could not tell whether it was typed after this boundary started waiting. Nothing you wrote is lost. Ask the crew to show the decision again, then type {0} as a normal chat message." -f $phrase)
    }
    return ''
}

function ConvertTo-SpecrewVerdictOrderCaptureRefusal {
    # Feature 207 E84a P1: the boundary writer refuses a cited turn by throwing, with the act's reason in the exception's
    # Data['specrew_reason']. The capture turns the two reported order refusals into its outcome: a reason of its own and
    # the sentence to show (Get-SpecrewVerdictCaptureDisclosure says it as written). $null for anything else.
    [OutputType([pscustomobject])]
    param([AllowNull()]$Exception, [AllowNull()][AllowEmptyString()][string]$ToBoundary)
    $failure = $Exception
    while ($null -ne $failure) {
        $reason = if ($null -ne $failure.Data) { [string]$failure.Data['specrew_reason'] } else { '' }
        $text = Get-SpecrewVerdictOrderRefusalText -Reason $reason -ToBoundary $ToBoundary
        if (-not [string]::IsNullOrWhiteSpace($text)) {
            return [pscustomobject]@{ Reason = ('verdict-' + $reason.Substring($reason.LastIndexOf(':') + 1)); Detail = $text }
        }
        $failure = $failure.InnerException
    }
    return $null
}

function Resolve-SpecrewCitedTypedAct {
    # The act a cited turn IS: re-read from the host's record and classified against what waits now. Pure apart from
    # reading the stores. Text is the human's own line (outside any paste the host marks), for the act's writer; a
    # boundary verdict also carries VerdictText, the verdict line the ledger records. Neither is stored by this.
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [AllowNull()][AllowEmptyString()][string]$HostKind,
        [AllowNull()][AllowEmptyString()][string]$TurnIdentity,
        [AllowNull()][AllowEmptyString()][string]$TranscriptPath,
        [AllowNull()][AllowEmptyString()][string]$PromptText,
        [AllowNull()][AllowEmptyString()][string]$MessageIdentity,
        [AllowNull()]$Pending,
        # Feature 207 E79 part A9b: the turn end keeps the proof of a turn its full read accepted; other readers stay pure.
        [switch]$RecordProof
    )
    $read = Read-SpecrewCitedTypedTurnThroughProof -ProjectRoot $ProjectRoot -HostKind $HostKind -TurnIdentity $TurnIdentity -TranscriptPath $TranscriptPath -PromptText $PromptText `
        -MessageIdentity $MessageIdentity -RecordProof:$RecordProof
    if ($null -eq $read.Turn) {
        $act = [pscustomobject]@{ Kind = 'none'; Reason = [string]$read.Reason; Report = $false; TurnIdentity = ''; IdentityKind = 'none'; Target = ''; Answer = ''; Argument = ''; Shape = '' }
        $act | Add-Member -NotePropertyName VerdictText -NotePropertyValue ''
        $act | Add-Member -NotePropertyName Text -NotePropertyValue ''
        return $act
    }
    if ($null -eq $Pending) { $Pending = Get-SpecrewTypedActPendingState -ProjectRoot $ProjectRoot }
    $recordedIdentities = @(Get-SpecrewTypedActRecordedIdentities -ProjectRoot $ProjectRoot)
    $act = Resolve-SpecrewTypedAct -Turn $read.Turn -Pending $Pending -RecordedIdentities $recordedIdentities
    # Feature 207 E84a (ii): spent under every name the turn's record gives it, so a renamed turn is still spent.
    if ([string]$act.Kind -cne 'none') {
        foreach ($name in @(Get-SpecrewTypedTurnNames -Turn $read.Turn -ResolvedIdentity ([string]$act.TurnIdentity))) {
            if ($recordedIdentities -ccontains $name) { $act.Kind = 'none'; $act.Reason = 'already-recorded'; $act.Report = $false; break }
        }
    }
    # Feature 207 E84a (i): a cited boundary verdict answers the waiting crossing's packet, by host order, or nothing.
    if ([string]$act.Kind -ceq 'boundary-verdict' -and $null -ne $Pending -and $Pending.PSObject.Properties['Crossing'] -and $null -ne $Pending.Crossing) {
        $crossing = $Pending.Crossing
        $toMarker = if ($crossing.PSObject.Properties['ToMarker'] -and -not [string]::IsNullOrWhiteSpace([string]$crossing.ToMarker)) { [string]$crossing.ToMarker } else { [string]$crossing.To }
        $crossingId = if ($crossing.PSObject.Properties['CrossingId']) { [string]$crossing.CrossingId } else { '' }
        $turnHost = if ($read.Turn.PSObject.Properties['host'] -and -not [string]::IsNullOrWhiteSpace([string]$read.Turn.host)) { [string]$read.Turn.host } else { [string]$HostKind }
        $order = Test-SpecrewCitedVerdictAfterPacket -HostKind $turnHost -TranscriptPath $TranscriptPath -Turn $read.Turn -ToBoundary $toMarker -CrossingId $crossingId `
            -ProjectRoot $ProjectRoot -PromptTime:(-not [string]::IsNullOrWhiteSpace($PromptText))
        if ([bool]$order.Applies -and -not [bool]$order.Ok) {
            # E84a P1: the two refusals a human can meet with a real approval are reported, each in one plain sentence
            # (Get-SpecrewVerdictOrderRefusalText); a replayed old turn is not a loss and stays unreported.
            $act.Kind = 'none'; $act.Reason = 'verdict-not-after-packet:' + [string]$order.Reason
            $act.Report = ([string]$order.Reason -cin @('typed-before-crossing', 'crossing-time-unknown'))
        }
    }
    $own = [string]$read.Turn.text
    try {
        $form = Resolve-SpecrewApprovalForm -Text $own -HostKind ([string]$read.Turn.host)
        if ($null -ne $form -and -not [string]::IsNullOrWhiteSpace([string]$form.Text)) { $own = [string]$form.Text }
    }
    catch { $own = [string]$read.Turn.text }
    $verdictText = ''
    if ([string]$act.Kind -ceq 'boundary-verdict') {
        $to = ([string]$act.Target -split '->', 2)[-1]
        $verdictText = Get-SpecrewCapturedVerdictText -HumanText $own -ToBoundary $to
    }
    $act | Add-Member -NotePropertyName VerdictText -NotePropertyValue $verdictText -Force
    $act | Add-Member -NotePropertyName Text -NotePropertyValue $(if ([string]$act.Kind -ceq 'none') { '' } else { $own }) -Force
    return $act
}

function Write-SpecrewTypedAct {
    # Feature 203 T004 (FR-022): THE ONLY WRITER FOR THE RECOVERY PATHS. Re-reads the cited turn, re-derives its act through
    # the classifier, and writes only that act, only if it is unrecorded. Returns { Act; Written }. A boundary verdict is
    # recorded through Add-SpecrewBoundaryAuthorization, which re-derives the same citation itself before it writes.
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [AllowNull()][AllowEmptyString()][string]$HostKind,
        [AllowNull()][AllowEmptyString()][string]$TurnIdentity,
        [AllowNull()][AllowEmptyString()][string]$TranscriptPath,
        [AllowNull()][AllowEmptyString()][string]$PromptText,
        [AllowNull()][AllowEmptyString()][string]$MessageIdentity,
        [AllowNull()][AllowEmptyString()][string]$SourceEvent,
        [AllowNull()][AllowEmptyString()][string]$SessionId,
        # A turn end citing a transcript entry passes the entry's position and arrival, so a message recorded before the
        # message-id key existed (Test-SpecrewLegacyTurnRecorded) is not recorded again on an upgraded project.
        [AllowNull()][AllowEmptyString()][string]$LegacyTurnPosition,
        [AllowNull()][AllowEmptyString()][string]$LegacyTurnArrival,
        # The turn end's verdict capture owns a boundary verdict at the same turn end (paired with the packet marker
        # until T005 pairs it with the pending crossing), so the backstop leaves one to it.
        [switch]$ExceptBoundaryVerdict,
        [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o'))
    )
    if ([string]::IsNullOrWhiteSpace($SourceEvent)) { $SourceEvent = if (-not [string]::IsNullOrWhiteSpace($TranscriptPath)) { 'stop-transcript' } else { 'UserPromptSubmit' } }
    $act = Resolve-SpecrewCitedTypedAct -ProjectRoot $ProjectRoot -HostKind $HostKind -TurnIdentity $TurnIdentity -TranscriptPath $TranscriptPath -PromptText $PromptText -MessageIdentity $MessageIdentity -RecordProof
    $result = [pscustomobject]@{ Act = $act; Written = $false }
    if ([string]$act.Kind -ceq 'none') { return $result }
    if ($ExceptBoundaryVerdict -and [string]$act.Kind -ceq 'boundary-verdict') { return $result }
    # The same message under the keys recorded before the act identity: the prompt hook's reservation under the 202
    # message-id key, matched with its content hash (Claude gives a queued message the running turn's promptId, so the id
    # alone would take the queued approval for the turn already recorded), and the pre-202 position key. Not for a boundary
    # verdict: the router reserves every message it sees but records no verdict (the verdict capture does, keyed on the
    # ledger's turn identity), so its reservation says nothing about one.
    $hostKey = ([string]$HostKind).Trim().ToLowerInvariant()
    $read = Read-SpecrewCitedTypedTurnThroughProof -ProjectRoot $ProjectRoot -HostKind $HostKind -TurnIdentity $TurnIdentity -TranscriptPath $TranscriptPath -PromptText $PromptText -MessageIdentity $MessageIdentity
    $contentHash = Get-SpecrewHumanAuthorityHash -Text ([string]$act.Text).Trim()
    $legacyKey = if ($null -ne $read.Turn) { Get-SpecrewTypedTurnIdentity -Response ([string]$act.Text) -HostKind $hostKey -MessageId ([string]$read.Turn.message_id) } else { '' }
    $alreadyRecorded = $false
    if ([string]$act.Kind -cne 'boundary-verdict') {
        # The prompt hook saw this message: it reserved it under the act identity (or, before 203, under the 202 key).
        # The turn end recovers only a message the hook missed (FR-014).
        $alreadyRecorded = (Test-SpecrewTypedTurnExhausted -ProjectRoot $ProjectRoot -TurnId ([string]$act.TurnIdentity)) -or
            (Test-SpecrewMessageKeyRecorded -ProjectRoot $ProjectRoot -MessageKey $legacyKey -ContentHash $contentHash)
    }
    if (-not $alreadyRecorded -and -not [string]::IsNullOrWhiteSpace($LegacyTurnPosition) -and [string]$act.Kind -cne 'boundary-verdict') {
        $positionKey = Get-SpecrewTypedTurnIdentity -Response ([string]$act.Text) -HostKind $HostKind -SourceEvent $SourceEvent -TurnPosition $LegacyTurnPosition -TurnArrival $LegacyTurnArrival
        $alreadyRecorded = $true
        try { $alreadyRecorded = [bool](Test-SpecrewLegacyTurnRecorded -ProjectRoot $ProjectRoot -LegacyTurnId $positionKey -ContentHash $contentHash -HostKind $HostKind -SinceUtc $LegacyTurnArrival -ExpectedWriter (Get-SpecrewTypedActWriterName -Act $act)) }
        catch { $alreadyRecorded = $true }
    }
    if ($alreadyRecorded) { $act.Kind = 'none'; $act.Reason = 'already-recorded'; $act.Report = $false; return $result }
    switch ([string]$act.Kind) {
        'boundary-verdict' {
            if (-not (Get-Command Add-SpecrewBoundaryAuthorization -ErrorAction SilentlyContinue)) { $act.Kind = 'none'; $act.Reason = 'form-unreadable'; $act.Report = $true; return $result }
            $pv = Get-SpecrewPendingVerdictState -ProjectRoot $ProjectRoot
            # F-198 FR-005: an authorization behind the working crossing is a reconciliation, recorded as retroactive.
            $kind = if ((Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$pv.PendingToBoundary)) -ne (Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$pv.WorkingBoundary))) { 'retroactive' } else { 'standard' }
            # Feature 207 E84a FW1: the writer reports what happened. The authorization writer returns the same shape for an
            # entry it added and for a duplicate it left alone, so the entries are counted before and after.
            $countEntries = {
                $contextFile = Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) '.specrew/start-context.json'
                try { return @((([IO.File]::ReadAllText($contextFile)) | ConvertFrom-Json -Depth 20 -ErrorAction Stop).boundary_enforcement.verdict_history | Where-Object { $null -ne $_ }).Count }
                catch { return -1 }
            }
            $entriesBefore = & $countEntries
            $evidence = if (-not [string]::IsNullOrWhiteSpace($TranscriptPath) -and [IO.File]::Exists($TranscriptPath)) { 'hook-captured-from-transcript' } else { 'hook-captured-user-prompt' }
            $null = Add-SpecrewBoundaryAuthorization -ProjectRoot $ProjectRoot -CurrentBoundary ([string]$pv.PendingFromBoundary) -AuthorizedBoundary ([string]$pv.PendingToBoundary) `
                -AuthorizingHuman 'unattributed' -VerdictText ([string]$act.VerdictText) -EvidenceSource $evidence -Kind $kind `
                -TurnIdentity $TurnIdentity -TranscriptPath $TranscriptPath -PromptText $PromptText -HostKind $HostKind -MessageIdentity $MessageIdentity
            if (Get-Command Sync-SpecrewPendingVerdictArtifactAfterAuthorization -ErrorAction SilentlyContinue) {
                try { Sync-SpecrewPendingVerdictArtifactAfterAuthorization -ProjectRoot $ProjectRoot -NowUtc $NowUtc } catch { $null = $_ }
            }
            $entriesAfter = & $countEntries
            if ($entriesBefore -ge 0 -and $entriesAfter -ge 0 -and $entriesAfter -le $entriesBefore) {
                $act.Kind = 'none'; $act.Reason = 'already-recorded-same-verdict'; $act.Report = $false
                return $result
            }
            $result.Written = $true
        }
        default {
            # Co-review round 8 (T004): RESERVE BEFORE MINTING, as the router does (W70). The turn used to be registered after
            # the writer, its result discarded, so a ledger that could not be appended left a spendable approval with no
            # record that its turn had minted, and once that approval was spent the next turn end recovered the same entry
            # into a fresh one. No reservation, no mint.
            $reserved = $false
            try {
                # Feature 203 T012 (FR-024): the classifier minted this act only after the transcript showed the human typed it
                # (origin typed-user, Resolve-SpecrewCitedTypedAct), so the row says so, and the authority audit can tell it from
                # a row nothing confirmed.
                $reserved = [bool](Register-SpecrewExhaustedTurn -ProjectRoot $ProjectRoot -TurnId ([string]$act.TurnIdentity) -HostKind $HostKind -SourceEvent $SourceEvent `
                        -MintedWriters '' -ContentHash $contentHash -SessionId $SessionId -Identity 'typed-act' -TurnOrigin 'typed-user' -TranscriptPath $TranscriptPath -NowUtc $NowUtc)
            }
            catch { $reserved = $false }
            if (-not $reserved) {
                # Iteration review round D finding 2 (FR-026): no reservation, no mint, and said at the next message as not saved,
                # as the catch below says a writer that threw. The caller reads only Written, so the report is made here.
                try {
                    $unreservedShape = Get-SpecrewTypedAuthorityShape -Text ([string]$act.Text)
                    # Feature 203 T021 (round E finding-a537d3f72672e5f5, DRIFT-084): a review-stop answer (allow reviewer,
                    # defer / drop / fix finding) is no authority shape, so it was dropped here in silence; the prompt path
                    # already reports it (HandoverStore's unreserved branch). Same fallback, same report.
                    if ($null -eq $unreservedShape -and $null -ne (Get-SpecrewStopAnswerShape -Text ([string]$act.Text))) {
                        $unreservedShape = [pscustomobject]@{ Kind = 'stop-answer'; Retype = ((([string]$act.Text).Trim()) -split '\r?\n')[0].Trim() }
                    }
                    if ($null -ne $unreservedShape -and [string]$unreservedShape.Kind -cne 'approval-withdrawal') {
                        $null = Write-SpecrewAuthorityNotRecordedReport -ProjectRoot $ProjectRoot -Shape $unreservedShape -EntryKey ([string]$act.TurnIdentity) -HostKind $HostKind -SessionId $SessionId -Reason 'not-saved' -NowUtc $NowUtc
                    }
                }
                catch { $null = $_ }
                $act.Kind = 'none'; $act.Reason = 'not-reserved'; $act.Report = $true; return $result
            }
            # Co-review round 8: the act is dated by when the human typed it, as the host recorded it, so supersession
            # orders recovered acts by that and not by when this recovery ran.
            $actAt = $NowUtc
            $typedAt = if ($null -ne $read.Turn -and $read.Turn.PSObject.Properties['observed_at']) { ConvertTo-SpecrewAuthorityInstant -Value $read.Turn.observed_at } else { $null }
            if ($null -ne $typedAt) { $actAt = ([DateTimeOffset]$typedAt).ToUniversalTime().ToString('o') }
            $written = $null
            try { $written = Invoke-SpecrewTypedActSink -ProjectRoot $ProjectRoot -Act $act -Text ([string]$act.Text) -HostKind $HostKind -SourceEvent $SourceEvent -NowUtc $actAt }
            catch {
                # Reserved and not saved: said at the human's next message, as the router says it (received is not saved).
                $shape = Get-SpecrewTypedAuthorityShape -Text ([string]$act.Text)
                if ($null -ne $shape) { $null = Write-SpecrewAuthorityNotRecordedReport -ProjectRoot $ProjectRoot -Shape $shape -EntryKey ([string]$act.TurnIdentity) -HostKind $HostKind -SessionId $SessionId -Reason 'not-saved' -NowUtc $NowUtc }
                $act.Kind = 'none'; $act.Reason = 'not-saved'; $act.Report = $true
                return $result
            }
            $result.Written = ($null -ne $written)
            # Co-review round 10 (finding 1): AN ACT NO WRITER TAKES IS SAID, NEVER DROPPED. The partial sign-off and the
            # workshop repair are recorded only as the human sends them (their writers take a prompt event alone), so one the
            # prompt hook missed was derived here, reserved, and recorded by nothing, without a word; the reservation then
            # made every later attempt already-recorded. Reserved and not recorded is reported, and said at the human's next
            # message with the phrase to type again, as a message the hook never received is.
            if (-not $result.Written) {
                $shape = Get-SpecrewTypedAuthorityShape -Text ([string]$act.Text)
                if ($null -ne $shape) { $null = Write-SpecrewAuthorityNotRecordedReport -ProjectRoot $ProjectRoot -Shape $shape -EntryKey ([string]$act.TurnIdentity) -HostKind $HostKind -SessionId $SessionId -Reason 'not-taken' -NowUtc $NowUtc }
                $act.Reason = 'not-taken'; $act.Report = $true
            }
        }
    }
    if ($result.Written) {
        $null = Register-SpecrewExhaustedTurn -ProjectRoot $ProjectRoot -TurnId ([string]$act.TurnIdentity) -HostKind $HostKind -SourceEvent $SourceEvent `
            -MintedWriters ([string]$act.Kind) -ContentHash $contentHash -SessionId $SessionId -Identity 'typed-act' -TurnOrigin 'typed-user' -TranscriptPath $TranscriptPath -NowUtc $NowUtc
    }
    return $result
}

function Test-SpecrewPromptChannelSawContent {
    # Did the message hook (any channel that is not the turn end) see EVERY message in this session with this
    # content? The reservation is written before any writer runs, for every message the hook receives, so it is
    # proof the hook saw a message whether or not anything minted.
    #
    # Co-review round 1 (iteration 002): one same-text reservation is NOT proof for THIS message. Approval A
    # recorded and spent, the same phrase typed again as B 30 seconds later, B missed - a "recent identical text"
    # test let A vouch for B and B vanished without a trace. So the answer is a COUNT within the session: the
    # transcript holds ExpectedCount human messages with this text, and the hook must have reserved at least that
    # many distinct turns in the same session, from the earliest of those messages on (SinceUtc - the transcript
    # is read as a window, so a message older than the window is neither counted nor allowed to vouch). A
    # reservation from another session never counts.
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][AllowEmptyString()][string]$ContentHash,
        [AllowEmptyString()][AllowNull()][string]$HostKind,
        [AllowEmptyString()][AllowNull()][string]$SinceUtc,
        [AllowEmptyString()][AllowNull()][string]$SessionId,
        [int]$ExpectedCount = 1,
        # Co-review round 2 (iteration 002): the arrival of every counted message, oldest first; the LAST is the one asked
        # about. When given, each message must be paired with a reservation of its own, made within 15 seconds of its
        # arrival (measured: Copilot's hook records 4-6 s before the transcript entry, Claude's about 4 s after). A
        # reservation from a message outside the transcript window is near THAT message's arrival, not this one's, so
        # it can no longer stand in for it - which the count from the earliest message allowed.
        [AllowNull()][string[]]$MessageTimesUtc
    )
    if ([string]::IsNullOrWhiteSpace($ContentHash)) { return $false }
    if ($ExpectedCount -lt 1) { $ExpectedCount = 1 }
    # 202 iteration 002, after review sign-off: every time here is read as an instant (ConvertTo-SpecrewAuthorityInstant),
    # never through a [string] cast. A ledger row's observed_at comes back from ConvertFrom-Json as a [datetime]; its
    # string drops the fraction and, for a `+00:00` row, prints local time, so a UTC re-parse shifted it by the zone.
    $messageTimes = @(@($MessageTimesUtc) | ForEach-Object { ConvertTo-SpecrewAuthorityInstant -Value $_ } | Where-Object { $null -ne $_ })
    $path = Get-SpecrewExhaustedTurnLedgerPath -ProjectRoot $ProjectRoot
    if (-not [IO.File]::Exists($path)) { return $false }
    $since = [DateTimeOffset]::MinValue
    $sinceInstant = ConvertTo-SpecrewAuthorityInstant -Value $SinceUtc
    if ($null -ne $sinceInstant) { $since = $sinceInstant.AddSeconds(-60) }
    $session = ([string]$SessionId).Trim()
    $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $candidates = [System.Collections.Generic.List[object]]::new()
    try {
        foreach ($line in [IO.File]::ReadAllLines($path)) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            $entry = $null
            try { $entry = $line | ConvertFrom-Json -Depth 6 -ErrorAction Stop } catch { continue }
            if ($null -eq $entry -or -not $entry.PSObject.Properties['content_hash']) { continue }
            if ([string]$entry.content_hash -cne [string]$ContentHash) { continue }
            if ([string]$entry.host_kind -cne [string]$HostKind) { continue }
            if ((([string]$entry.source_event).Trim().ToLowerInvariant()) -in @('stop', 'stop-transcript', 'agentstop')) { continue }
            $entrySession = if ($entry.PSObject.Properties['session_id']) { ([string]$entry.session_id).Trim() } else { '' }
            if (-not [string]::IsNullOrWhiteSpace($session) -and -not [string]::IsNullOrWhiteSpace($entrySession) -and $entrySession -cne $session) { continue }
            if ($messageTimes.Count -gt 0) {
                $when = if ($entry.PSObject.Properties['observed_at']) { ConvertTo-SpecrewAuthorityInstant -Value $entry.observed_at } else { $null }
                if ($null -ne $when -and $seen.Add([string]$entry.turn_id)) { $candidates.Add([pscustomobject]@{ At = $when; Used = $false }) | Out-Null }
                continue
            }
            $at = if ($entry.PSObject.Properties['observed_at']) { ConvertTo-SpecrewAuthorityInstant -Value $entry.observed_at } else { $null }
            if ($null -ne $at -and $at -lt $since) { continue }
            [void]$seen.Add([string]$entry.turn_id)
            if ($seen.Count -ge $ExpectedCount) { return $true }
        }
    }
    catch { return $false }
    if ($messageTimes.Count -eq 0) { return $false }
    # Oldest message first, each takes the nearest unused reservation within 15 seconds; the answer is the last one's.
    $matchedLast = $false
    for ($m = 0; $m -lt $messageTimes.Count; $m++) {
        $best = $null; $bestGap = [double]::MaxValue
        foreach ($c in $candidates) {
            if ($c.Used) { continue }
            $gap = [math]::Abs(($c.At - $messageTimes[$m]).TotalSeconds)
            if ($gap -le 15 -and $gap -lt $bestGap) { $best = $c; $bestGap = $gap }
        }
        if ($null -ne $best) { $best.Used = $true }
        if ($m -eq $messageTimes.Count - 1) { $matchedLast = ($null -ne $best) }
    }
    return $matchedLast
}

function Test-SpecrewLegacyTurnRecorded {
    # Co-review round 1 (iteration 002): THE KEY CHANGED, THE HISTORY DID NOT. A message recorded before the
    # message-ID key existed is in the ledger under the old key - the turn end's position key, or the message
    # hook's arrival key. After an update, the next turn end computes the NEW key for that same message, finds
    # nothing, and would record a spent approval again: B4F-127, one last time, on every upgraded project. So the
    # turn end also asks whether the OLD record of this message exists. Entries written under the new key carry
    # `identity`, and are never read here; this answers only for history.
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [AllowEmptyString()][AllowNull()][string]$LegacyTurnId,
        [AllowEmptyString()][AllowNull()][string]$ContentHash,
        [AllowEmptyString()][AllowNull()][string]$HostKind,
        [AllowEmptyString()][AllowNull()][string]$SinceUtc,
        # The writer that records this message's phrase (Write-SpecrewAllowanceResetAuthorization, ...). Empty
        # when the text is no recognized phrase.
        [AllowEmptyString()][AllowNull()][string]$ExpectedWriter
    )
    $path = Get-SpecrewExhaustedTurnLedgerPath -ProjectRoot $ProjectRoot
    if (-not [IO.File]::Exists($path)) { return $false }
    # Times read as instants, never through a [string] cast - see Test-SpecrewPromptChannelSawContent.
    $since = $null
    $sinceInstant = ConvertTo-SpecrewAuthorityInstant -Value $SinceUtc
    if ($null -ne $sinceInstant) { $since = $sinceInstant.AddSeconds(-60) }
    try {
        $lines = [IO.File]::ReadAllLines($path)
        # Co-review round 4 (iteration 002): what each old turn RECORDED, read from its second ledger line.
        $mintedByTurn = @{}
        foreach ($line in $lines) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            $entry = $null
            try { $entry = $line | ConvertFrom-Json -Depth 6 -ErrorAction Stop } catch { continue }
            if ($null -eq $entry -or -not $entry.PSObject.Properties['turn_id'] -or -not $entry.PSObject.Properties['minted']) { continue }
            foreach ($w in ([string]$entry.minted -split ',')) { if (-not [string]::IsNullOrWhiteSpace($w)) { $mintedByTurn[([string]$entry.turn_id + '|' + $w.Trim())] = $true } }
        }
        foreach ($line in $lines) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            $entry = $null
            try { $entry = $line | ConvertFrom-Json -Depth 6 -ErrorAction Stop } catch { continue }
            if ($null -eq $entry -or -not $entry.PSObject.Properties['turn_id']) { continue }
            if ($entry.PSObject.Properties['identity'] -and -not [string]::IsNullOrWhiteSpace([string]$entry.identity)) { continue }
            if (-not [string]::IsNullOrWhiteSpace($LegacyTurnId) -and [string]$entry.turn_id -ceq [string]$LegacyTurnId) { return $true }
            # The old keys cannot always be recomputed (the message hook's used its own clock), so the same text on
            # the same host, recorded by either path from just before this message arrived on, is this message.
            # Co-review round 2 (iteration 002): the old message hook hashed the UNTRIMMED text, so a typed approval with a
            # trailing space has no hash this path can compute. Its record is still the message hook's reservation made
            # within 15 seconds of this message's arrival (see Test-SpecrewPromptChannelSawContent for the measurement),
            # so that matches on time alone.
            # Co-review round 4: time alone is not this message. The old message hook reserved EVERY message, so an
            # ordinary reply, or an approval, typed seconds before a withdrawal the message hook then missed, matched it,
            # and the withdrawal was never recorded. A record on time alone is this message only when that old turn
            # recorded the same kind of act this message asks for.
            if ($null -ne $since -and -not [string]::IsNullOrWhiteSpace($ExpectedWriter) -and
                $mintedByTurn.ContainsKey([string]$entry.turn_id + '|' + $ExpectedWriter) -and [string]$entry.host_kind -ceq [string]$HostKind -and
                (([string]$entry.source_event).Trim().ToLowerInvariant()) -notin @('stop', 'stop-transcript', 'agentstop')) {
                $near = if ($entry.PSObject.Properties['observed_at']) { ConvertTo-SpecrewAuthorityInstant -Value $entry.observed_at } else { $null }
                if ($null -ne $near -and [math]::Abs(($near - $since.AddSeconds(60)).TotalSeconds) -le 15) { return $true }
            }
            # With no arrival to compare, any old record of the same text counts: this check fails closed.
            if ([string]::IsNullOrWhiteSpace($ContentHash)) { continue }
            if (-not $entry.PSObject.Properties['content_hash'] -or [string]$entry.content_hash -cne [string]$ContentHash) { continue }
            if ([string]$entry.host_kind -cne [string]$HostKind) { continue }
            $at = if ($entry.PSObject.Properties['observed_at']) { ConvertTo-SpecrewAuthorityInstant -Value $entry.observed_at } else { $null }
            if ($null -ne $at -and ($null -eq $since -or $at -ge $since)) { return $true }
            if ($null -eq $since) { return $true }
        }
    }
    catch { return $true }
    return $false
}

function Get-SpecrewAuthorityNotRecordedJournalPath {
    param([Parameter(Mandatory)][string]$ProjectRoot)
    return (Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) '.specrew/runtime/authority-capture-drops.jsonl')
}

function Write-SpecrewAuthorityNotRecordedReport {
    # Feature 202 iteration 002, T017 (FR-027, DA-2 condition 2): on a host whose message hook is the only
    # recording path, a typed approval that hook did not record is REPORTED, never dropped without a trace. One
    # row per message (keyed by the transcript entry), in the journal the one-line refusals already use, plus a
    # stderr line; the human reads it at the next message (Get-SpecrewAuthorityNotRecordedDisclosure).
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][pscustomobject]$Shape,
        [Parameter(Mandatory)][string]$EntryKey,
        [AllowNull()][string]$HostKind,
        [AllowNull()][string]$SessionId,
        # Co-review round 2 (iteration 002): 'not-saved' when the message hook received the act but its writer could not
        # store it; the default when the message never reached the hook.
        [string]$Reason = 'message-hook-did-not-record',
        # Feature 203 T006: what the human typed, when it is not the phrase to type again (`defer finding F1` is retyped with
        # its destination). Empty means the retype phrase is what they typed.
        [AllowEmptyString()][string]$Typed = '',
        # Feature 207 E100: what IS waiting for a reply when the act found nothing of its own kind waiting (the boundary
        # crossing, named), so the line can say where the human's answer is wanted. Empty when nothing waits.
        [AllowEmptyString()][string]$Waiting = '',
        # Feature 207 E187c: what the item deferral's writer found (why it refused, or what it recorded), in its own words.
        [AllowEmptyString()][string]$Detail = '',
        [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o'))
    )
    $journal = Get-SpecrewAuthorityNotRecordedJournalPath -ProjectRoot $ProjectRoot
    $shapeChoice = if ($Shape.PSObject.Properties['Choice']) { [string]$Shape.Choice } else { '' }
    try {
        if ([IO.File]::Exists($journal)) {
            foreach ($line in [IO.File]::ReadAllLines($journal)) {
                if ($line -notmatch 'authority-phrase-not-recorded') { continue }
                $row = $null
                try { $row = $line | ConvertFrom-Json -ErrorAction Stop } catch { continue }
                if ([string]$row.event -ceq 'authority-phrase-not-recorded' -and [string]$row.entry_key -ceq $EntryKey) { return $false }
            }
        }
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($journal)) | Out-Null
        (([pscustomobject][ordered]@{
                event = 'authority-phrase-not-recorded'; phrase = [string]$Shape.Kind; reason = $Reason
                retype = [string]$Shape.Retype; typed = [string]$Typed; choice = $shapeChoice; entry_key = $EntryKey; host_kind = [string]$HostKind
                session_id = [string]$SessionId; waiting = [string]$Waiting; detail = [string]$Detail; recorded_at = $NowUtc
            }) | ConvertTo-Json -Compress) | Add-Content -LiteralPath $journal -Encoding UTF8 -ErrorAction Stop
        if ([string]$Shape.Kind -ceq 'item-deferral') {
            $said = if ($Reason -ceq 'item-deferral-recorded') { 'RECORDED' } elseif ($Reason -ceq 'item-deferral-not-yet-checked') { 'IS NOT YET CHECKED' } else { 'WAS NOT RECORDED' }
            [Console]::Error.WriteLine(("[specrew-authority] '{0}' {1}: {2}" -f $(if ($Typed) { $Typed } else { [string]$Shape.Retype }), $said, $(if ($Detail) { $Detail } else { $Reason })))
        }
        elseif ($Reason -ceq 'no-stop-waiting') {
            [Console]::Error.WriteLine(("[specrew-authority] '{0}' WAS NOT RECORDED: no review stop is waiting for an answer now." -f [string]$Shape.Retype))
        }
        elseif ($Reason -ceq 'retired-act' -and $shapeChoice -ceq 'abandon') {
            [Console]::Error.WriteLine("[specrew-authority] 'abandon this review campaign' CHANGED NOTHING: abandoning a review campaign was retired. To end the review, type: 'stop the review here'.")
        }
        elseif ($Reason -ceq 'retired-act') {
            [Console]::Error.WriteLine(("[specrew-authority] '{0}' CHANGED NOTHING: review rounds no longer need an approval of their own; the review budget approved with the implementation pays for them." -f [string]$Shape.Retype))
        }
        else {
            [Console]::Error.WriteLine(("[specrew-authority] YOUR {0} WAS NOT RECORDED: the message reached the conversation but not Specrew. Type it again, alone: '{1}'." -f ([string]$Shape.Kind).ToUpperInvariant().Replace('-', ' '), [string]$Shape.Retype))
        }
        return $true
    }
    catch { return $false }
}

function Test-SpecrewNotRecordedReportSettled {
    # Feature 203 T006 (FR-026: the report checks the store when it speaks). A message another path recorded after its report
    # was written (the turn end recovering what the prompt hook could not, a host firing twice) is not reported: the line
    # would tell the human an approval they hold was lost. A typed act: its turn has a writer's mark in the turn ledger. A
    # boundary verdict: the crossing it was for no longer waits. Fails open to speaking: a line said in error costs a retype,
    # a line withheld in error costs an approval the human believes they gave.
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$ProjectRoot, [Parameter(Mandatory)]$Row)
    try {
        # Feature 207 E187c: an item deferral's line says what happened to it, recorded or refused, so it is never settled away.
        if ([string]$Row.phrase -ceq 'item-deferral') { return $false }
        if ([string]$Row.phrase -ceq 'boundary-verdict') {
            if (-not (Get-Command Get-SpecrewPendingVerdictState -ErrorAction SilentlyContinue)) { return $false }
            $pending = Get-SpecrewPendingVerdictState -ProjectRoot $ProjectRoot
            $target = ([string]$Row.retype -replace '^(?i)\s*approved\s+for\s+', '').Trim()
            return (-not [bool]$pending.HasPendingVerdict -or [string]$pending.PendingToMarkerBoundary -cne $target)
        }
        $ledger = Get-SpecrewExhaustedTurnLedgerPath -ProjectRoot $ProjectRoot
        if (-not [IO.File]::Exists($ledger)) { return $false }
        $key = [string]$Row.entry_key
        foreach ($line in [IO.File]::ReadAllLines($ledger)) {
            if (-not $line.Contains($key)) { continue }
            $entry = $null
            try { $entry = $line | ConvertFrom-Json -ErrorAction Stop } catch { continue }
            if ([string]$entry.turn_id -ceq $key -and $entry.PSObject.Properties['minted'] -and -not [string]::IsNullOrWhiteSpace([string]$entry.minted)) { return $true }
        }
    }
    catch { return $false }
    return $false
}

function Get-SpecrewTypedLineCapturedSentence {
    # Feature 207 iteration 003 T023 (FR-102): THE ONE SENTENCE THE PROMPT STEP GIVES THE AGENT FOR A CAPTURED LINE THAT IS
    # WRITTEN LATER. A typed deferral of a task, a requirement or a hardening concern is written at the turn's end, after the
    # check of who typed it; a defer or drop line for a finding is written by the next review launch or by the sign-off step.
    # The prompt step said nothing about either, so the agent could not tell a captured line from a lost one: it searched the
    # store, found nothing yet, and searched again. This is a message. Nothing is applied here, nothing is refused, and the
    # check of who sent the message stays where it is. Returns '' for any other capture, and for an item deferral that no
    # landing left waiting (this same prompt step landed or refused it, and its own line says so).
    #
    # THE SENTENCE FOLLOWS THE HOST (the reviewer session's ruling, 31 Dec): the agent is never told something about the host
    # that is not so. -HumanLine is what the dispatcher says of the host's binding: 'shown' when the host shows Specrew's
    # lines to the human, so Specrew tells them the outcome itself; 'carried' when it does not, so the outcome is given to
    # the agent (at the turn's end when the line could not be written, with the next message when it was) and the agent
    # tells them. A caller that does not say which gets a sentence that claims neither.
    [OutputType([string])]
    param([AllowNull()]$Fact, [AllowNull()][object[]]$LandingOutcomes = @(), [AllowNull()][AllowEmptyString()][string]$HumanLine = '')
    if ($null -eq $Fact) { return '' }
    $value = { param([string]$Name) if ($Fact.PSObject.Properties[$Name]) { [string]$Fact.$Name } else { '' } }
    $typed = (((& $value 'verdict_text')) -split '\r?\n')[0].Trim()
    if ([string]::IsNullOrWhiteSpace($typed)) { return '' }
    $when = ''; $then = ''
    $factType = & $value 'fact_type'
    if ($factType -ceq 'item-deferral') {
        if (@(@($LandingOutcomes) | Where-Object { $null -ne $_ -and $_.PSObject.Properties['outcome'] -and [string]$_.outcome -ceq 'pending' }).Count -gt 0) {
            $when = 'to .squad/decisions.md at the end of this turn, after the check of who typed it'
            $shows = ([string]$HumanLine).Trim()
            $then = if ($shows -ceq 'shown') { ', and Specrew then tells the human the outcome itself.' }
            elseif ($shows -ceq 'carried') { ". This host does not show Specrew's lines to the human, so the outcome is given to you: at this turn's end if the line could not be written, with the next message if it was. Tell the human then." }
            else { ', and Specrew reports the outcome when it is written.' }
        }
    }
    elseif ($factType -ceq 'review-stop-answer' -and (& $value 'answer') -cin @('defer', 'drop')) {
        $when = 'when the review command next runs or at the review sign-off step'
        $then = ', and that step says so.'
    }
    if ([string]::IsNullOrWhiteSpace($when)) { return '' }
    return ("Specrew: the human's line '{0}' was captured. It is written {1}{2} You do not need to look for it or check the store." -f $typed, $when, $then)
}

function Get-SpecrewAuthorityNotRecordedDisclosure {
    # The one visible line for a not-recorded approval, said once, at the human's next message on that host.
    # Co-review round 1 (iteration 002): in THE SESSION THAT MISSED IT. Another session on the same project never
    # hears about it and never marks it said, so the session the human typed into still gets its line.
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [AllowNull()][string]$HostKind,
        [AllowNull()][string]$SessionId,
        [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o')),
        # Feature 207 iteration 003 T023 (FR-102): filled with each returned line that reports something WRITTEN (the typed
        # line is recorded). The caller marks those as notes, which never stop a turn's end; every other line reports
        # something that was not recorded and keeps stopping it on a host that cannot show it to the human.
        # THE LIST STARTS WITH ONE SENTENCE: "your '<line>' is recorded", the landed item deferral. Adding another line to it
        # takes away a stop the human relies on to learn of that line, so each addition is a decision of its own (the
        # reviewer session's ruling, 31 Dec), never a tidy-up.
        # THE SECOND SENTENCE (the reviewer session's decision of 2027-01-01, 003 T028): "Specrew has not yet checked your
        # line" is a note. It reports no loss and asks nothing of the human, so it never stops a turn.
        [AllowNull()][System.Collections.Generic.List[string]]$RecordedLines
    )
    $session = ([string]$SessionId).Trim()
    $journal = Get-SpecrewAuthorityNotRecordedJournalPath -ProjectRoot $ProjectRoot
    if (-not [IO.File]::Exists($journal)) { return $null }
    try {
        $pending = [ordered]@{}
        $reports = @{}
        foreach ($line in [IO.File]::ReadAllLines($journal)) {
            if ($line -notmatch 'authority-phrase-not-recorded') { continue }
            $row = $null
            try { $row = $line | ConvertFrom-Json -ErrorAction Stop } catch { continue }
            if ([string]$row.host_kind -cne [string]$HostKind) { continue }
            $rowSession = if ($row.PSObject.Properties['session_id']) { ([string]$row.session_id).Trim() } else { '' }
            if (-not [string]::IsNullOrWhiteSpace($rowSession) -and $rowSession -cne $session) { continue }
            $key = [string]$row.entry_key
            if ([string]$row.event -ceq 'authority-phrase-not-recorded') { $pending[$key] = $row; $reports[$key] = $row }
            elseif ([string]$row.event -ceq 'authority-phrase-not-recorded-settled') { $pending.Remove($key) }
            elseif ([string]$row.event -ceq 'authority-phrase-not-recorded-disclosed') { $pending.Remove($key) }
            # Co-review round 2 (iteration 002): the dispatcher withheld the output that carried the line, so it was never
            # shown; it is pending again and the next message says it.
            elseif ([string]$row.event -ceq 'authority-phrase-not-recorded-undelivered' -and $reports.ContainsKey($key)) { $pending[$key] = $reports[$key] }
        }
        if ($pending.Count -eq 0) { return $null }
        $lines = foreach ($key in @($pending.Keys)) {
            $row = $pending[$key]
            if (Test-SpecrewNotRecordedReportSettled -ProjectRoot $ProjectRoot -Row $row) {
                (([pscustomobject][ordered]@{ event = 'authority-phrase-not-recorded-settled'; entry_key = $key; host_kind = [string]$HostKind; session_id = $session; recorded_at = $NowUtc }) | ConvertTo-Json -Compress) |
                    Add-Content -LiteralPath $journal -Encoding UTF8 -ErrorAction Stop
                continue
            }
            (([pscustomobject][ordered]@{ event = 'authority-phrase-not-recorded-disclosed'; entry_key = $key; host_kind = [string]$HostKind; session_id = $session; recorded_at = $NowUtc }) | ConvertTo-Json -Compress) |
                Add-Content -LiteralPath $journal -Encoding UTF8 -ErrorAction Stop
            $reason = if ($row.PSObject.Properties['reason']) { [string]$row.reason } else { '' }
            $typed = if ($row.PSObject.Properties['typed'] -and -not [string]::IsNullOrWhiteSpace([string]$row.typed)) { [string]$row.typed } else { [string]$row.retype }
            # Feature 203 T006 (FR-026): each reason in its own words - what Specrew looked for, and what it took the message for.
            $readsAs = if ([string]$row.phrase -ceq 'allowance-reset') { 'a reset of a spent review allowance, and no review is paused waiting for one' } else { 'an answer to a review stop, and no review stop is waiting for one' }
            $detail = if ($row.PSObject.Properties['detail']) { ([string]$row.detail).Trim() } else { '' }
            if ([string]$row.phrase -ceq 'item-deferral' -and $reason -ceq 'item-deferral-not-yet-checked') {
                # 003 T028 (FR-109): the reviewer session's sentence, word for word. The typed line is in single quotes, as in
                # every sentence of this function: the dispatcher decides whether a line reached the human by looking for the
                # phrase so quoted in what it delivered, and a line it does not find is said again at every hook run (DRIFT-024).
                $notYetLine = ('Specrew has not yet checked your line ''{0}'': this conversation is long and the check did not finish in time. Nothing is deferred yet, and nothing you wrote is lost. Specrew tries again by itself; there is nothing for you to do now.' -f $typed)
                if ($null -ne $RecordedLines) { $RecordedLines.Add($notYetLine) }
                $notYetLine
            }
            elseif ([string]$row.phrase -ceq 'item-deferral' -and $reason -ceq 'item-deferral-set-aside') {
                # 003 T029 (FR-110): the reviewer session's sentence, word for word. An ordinary line, not a note: the human has
                # something to do, so it is not added to the list of recorded lines.
                Get-SpecrewItemDeferralSetAsideLine -Typed $typed
            }
            elseif ([string]$row.phrase -ceq 'item-deferral' -and $reason -ceq 'item-deferral-recorded') {
                $recordedLine = ("Specrew: your '{0}' is recorded: {1}" -f $typed, $detail)
                if ($null -ne $RecordedLines) { $RecordedLines.Add($recordedLine) }
                $recordedLine
            }
            elseif ([string]$row.phrase -ceq 'item-deferral' -and $reason -ceq 'missing-destination') {
                $itemShape = Get-SpecrewItemDeferralShape -Text $typed
                $what = if ($null -eq $itemShape) { 'an item' } elseif ([string]$itemShape.ItemKind -ceq 'hardening') { 'a hardening concern' } else { 'a ' + [string]$itemShape.ItemKind }
                ("Specrew: your '{0}' was received but not recorded - deferring {1} needs a destination, so nothing was deferred. Nothing you wrote is lost. To defer it, type: '{2}'." -f $typed, $what, [string]$row.retype)
            }
            elseif ([string]$row.phrase -ceq 'item-deferral' -and -not [string]::IsNullOrWhiteSpace($detail)) {
                ("Specrew: your '{0}' was not recorded - {1}" -f $typed, $detail)
            }
            elseif ($reason -ceq 'form-unreadable') {
                ("Specrew: your '{0}' was received but not recorded - Specrew could not read the message to tell what it approves, so it approved nothing. Nothing you wrote is lost. To record it, type it again on its own: '{0}'." -f $typed)
            }
            elseif ($reason -ceq 'no-stop-waiting') {
                # Feature 207 E100 (the reviewer session's wording, 14 Dec): the stop line found no review stop waiting; when a
                # boundary crossing is what waits, the line names it, so the human knows where an answer is wanted.
                $waitingNow = if ($row.PSObject.Properties['waiting']) { ([string]$row.waiting).Trim() } else { '' }
                $clause = if ([string]::IsNullOrWhiteSpace($waitingNow)) { '' } else { '; what is waiting is ' + $waitingNow }
                ("Specrew: your '{0}' was not recorded: no review stop is waiting for an answer now{1}. Nothing you wrote is lost." -f $typed, $clause)
            }
            elseif ($reason -ceq 'no-pending-crossing') {
                ("Specrew: your '{0}' was received but not recorded - it reads as {1} now, so it changed nothing. Nothing you wrote is lost. Send it again when Specrew asks for it." -f $typed, $readsAs)
            }
            elseif ($reason -ceq 'retired-act' -and $typed -match '(?i)\babandon\b') {
                ("Specrew: your '{0}' changed nothing - abandoning a review campaign was retired, so nothing was recorded. Nothing you wrote is lost. To end the review, type, as a normal chat message: 'stop the review here'." -f $typed)
            }
            elseif ($reason -ceq 'retired-act') {
                ("Specrew: your '{0}' changed nothing - review rounds no longer need an approval of their own, because the review budget approved with the implementation pays for them, so there is no round approval to give or withdraw. Nothing you wrote is lost." -f $typed)
            }
            elseif ($reason -ceq 'missing-destination') {
                ("Specrew: your '{0}' was received but not recorded - deferring a finding needs a destination, so it changed nothing. Nothing you wrote is lost. To defer it, type: '{1}'." -f $typed, [string]$row.retype)
            }
            elseif ($reason -ceq 'no-writer') {
                ("Specrew: your '{0}' was received but not recorded - this version of Specrew cannot record that answer yet, so it changed nothing. Nothing you wrote is lost. Tell the crew in your own words what you want done, and they will carry it out." -f $typed)
            }
            elseif ($reason -ceq 'no-identity') {
                ("Specrew: your '{0}' was received but not recorded - Specrew could not tell which message it came from, so it approved nothing. Nothing you wrote is lost. To record it, type it again on its own: '{0}'." -f $typed)
            }
            elseif ($reason -ceq 'not-saved') {
                ("Specrew: your earlier '{0}' was received but could not be saved, so it approved nothing. Nothing you wrote is lost. To record it, type it again on its own: '{0}'." -f [string]$row.retype)
            }
            elseif ($row.PSObject.Properties['reason'] -and [string]$row.reason -ceq 'not-taken') {
                ("Specrew: your earlier '{0}' was not recorded - it is recorded only as you send it, and Specrew did not receive it then, so it approved nothing. Nothing you wrote is lost. To record it, type it again on its own: '{0}'." -f [string]$row.retype)
            }
            elseif ($row.PSObject.Properties['reason'] -and [string]$row.reason -ceq 'origin-unconfirmed') {
                ("Specrew: your '{0}' was received but not recorded - Specrew could not confirm it was typed in this conversation, so it approved nothing. Nothing you wrote is lost. To record it, type it again on its own: '{0}'." -f [string]$row.retype)
            }
            else {
                ("Specrew: your earlier '{0}' was not recorded - it reached the conversation, but Specrew did not receive it, so it approved nothing. Nothing you wrote is lost. To record it, type it again on its own: '{0}'." -f [string]$row.retype)
            }
        }
        return (@($lines) -join "`n")
    }
    catch { return $null }
}

function Get-SpecrewTranscriptRecordSender {
    # Feature 203 T013 (B5F-066; maintainer rulings 2026-11-12): WHO SENT A MESSAGE, from its transcript record's own fields.
    # Pure. The rule, field by field: isMeta not true; origin.kind human where present; turnOrigin human where present;
    # promptSource typed or queued, or sdk only when origin.kind is human (a human in the VS Code extension or the desktop
    # app; a program has no origin.kind). Any other combination is refused. A record with none of the fields (an older
    # host) is 'unverified': the text rules decided when it was captured.
    # These fields are not a documented host contract (B5F-068); every shape is pinned with its Claude version in
    # tests/fixtures/hook-payloads/claude/transcript-origins/record-shapes.json.
    [OutputType([pscustomobject])]
    param(
        [AllowNull()][AllowEmptyString()][string]$TurnOrigin,
        [AllowNull()][AllowEmptyString()][string]$PromptSource,
        [AllowNull()]$IsMeta,
        [AllowNull()][AllowEmptyString()][string]$OriginKind,
        [AllowNull()][AllowEmptyString()][string]$PeerName,
        [AllowNull()][AllowEmptyString()][string]$PeerAddress,
        # B5F-070 (maintainer ruling 2026-11-13): a message typed while the crew is working is a queued_command attachment,
        # not a user record. It is the human's only when origin.kind is human, humanTurn is true and commandMode is prompt.
        [AllowNull()][AllowEmptyString()][string]$RecordKind,
        [AllowNull()]$HumanTurn,
        [AllowNull()][AllowEmptyString()][string]$CommandMode
    )
    $to = ([string]$TurnOrigin).Trim(); $ps = ([string]$PromptSource).Trim(); $ok = ([string]$OriginKind).Trim()
    if (([string]$RecordKind).Trim() -ceq 'queued_command') {
        $humanTurn = ($HumanTurn -eq $true) -or ([string]$HumanTurn -match '(?i)^\s*true\s*$')
        $queuedHuman = ($ok -ceq 'human') -and $humanTurn -and (([string]$CommandMode).Trim() -ceq 'prompt')
        $queuedSender = if ($queuedHuman) { 'human' } elseif ($ok -ceq 'peer') { 'peer' } elseif ($ok -ceq 'task-notification') { 'task-notification' } else { 'other' }
        $queued = [pscustomobject][ordered]@{ sender = $queuedSender; accepted = [bool]$queuedHuman; fields_present = $true; peer_name = ''; peer_address = '' }
        if ($queuedSender -ceq 'peer') { $queued.peer_name = ([string]$PeerName).Trim(); $queued.peer_address = ([string]$PeerAddress).Trim() }
        return $queued
    }
    $meta = ($IsMeta -eq $true) -or ([string]$IsMeta -match '(?i)^\s*true\s*$')
    $result = [pscustomobject][ordered]@{ sender = 'unverified'; accepted = $true; fields_present = $false; peer_name = ''; peer_address = '' }
    if ([string]::IsNullOrWhiteSpace($to) -and [string]::IsNullOrWhiteSpace($ps) -and [string]::IsNullOrWhiteSpace($ok) -and -not $meta) { return $result }
    $result.fields_present = $true
    $human = (-not $meta) -and ([string]::IsNullOrWhiteSpace($ok) -or $ok -ceq 'human') -and ([string]::IsNullOrWhiteSpace($to) -or $to -ceq 'human') -and
        ((@('typed', 'queued') -ccontains $ps) -or ($ps -ceq 'sdk' -and $ok -ceq 'human'))
    $result.accepted = [bool]$human
    $result.sender = if ($human) { 'human' }
    elseif ($to -ceq 'peer' -or $ok -ceq 'peer') { 'peer' }
    elseif ($to -ceq 'scheduled') { 'scheduled' }
    elseif ($to -ceq 'task_notification' -or $ok -ceq 'task-notification') { 'task-notification' }
    elseif ($to -ceq 'human' -and [string]::IsNullOrWhiteSpace($ps)) { 'self-command' }
    else { 'other' }
    if ($result.sender -ceq 'peer') { $result.peer_name = ([string]$PeerName).Trim(); $result.peer_address = ([string]$PeerAddress).Trim() }
    return $result
}

function Get-SpecrewTranscriptTurnAuthor {
    # Round 4 of 203 iteration 002's review (finding-d4b2f612fa8ffcf1; the reviewer session's ruling): WHO COULD HAVE TYPED A
    # TRANSCRIPT RECORD, answered in one place. Ten places decided this, each from its own subset of the signals, and they
    # disagreed: the pending-claim order, the pick and the partial-window rule read only the two host flags, so an sdk
    # program's record (its own fields refuse it) was "a person" there and took the real message's reservation. Every
    # caller takes its answer from here and reads no host flag or sender field itself (guarded by
    # tests/unit/transcript-turn-author.Tests.ps1). Pure. Turn: as Read-SpecrewCitedTypedTurn builds it.
    # Returns:
    #   kind               'human' (its fields say a person typed it) | 'unverified-typed' (no sender fields; the reader's
    #                      origin is typed-user: an older host, Codex) | 'host-text' (a compaction summary or a sub-agent's
    #                      record whose fields do not refuse it) | the sender its fields name when they refuse it ('peer',
    #                      'scheduled', 'task-notification', 'self-command', 'other') | 'unverified-host' (no sender fields;
    #                      the reader's origin is not typed-user)
    #   could_be_typed     true only for 'human' and 'unverified-typed'
    #   sender             the sender the sender check reports ('human', 'unverified', or the refusing one; 'other' for
    #                      host text and unverified-host)
    #   fields_present     the record carries sender fields (Get-SpecrewTranscriptRecordSender)
    #   host_record        meta-flagged or sidechain
    #   unnamed_host_text  meta-flagged and naming no sender in turnOrigin, promptSource or origin.kind: the host's own
    #                      text (a summary, Stop feedback), which is no citation candidate
    #   peer_name, peer_address
    [OutputType([pscustomobject])]
    param([AllowNull()]$Turn)
    $prop = { param($n) if ($null -ne $Turn -and $Turn.PSObject.Properties[$n]) { $Turn.$n } else { $null } }
    $isTrue = { param($v) ($v -eq $true) -or ([string]$v -match '(?i)^\s*true\s*$') }
    $summary = & $isTrue (& $prop 'is_compact_summary')
    $sidechain = & $isTrue (& $prop 'record_is_sidechain')
    $turnOrigin = [string](& $prop 'record_turn_origin'); $promptSource = [string](& $prop 'record_prompt_source'); $originKind = [string](& $prop 'record_origin_kind')
    $s = Get-SpecrewTranscriptRecordSender -TurnOrigin $turnOrigin -PromptSource $promptSource -IsMeta (& $prop 'record_is_meta') -OriginKind $originKind `
        -PeerName ([string](& $prop 'record_peer_name')) -PeerAddress ([string](& $prop 'record_peer_address')) `
        -RecordKind ([string](& $prop 'record_kind')) -HumanTurn (& $prop 'record_human_turn') -CommandMode ([string](& $prop 'record_command_mode'))
    $hostRecord = ($summary -or $sidechain)
    $fields = [bool]$s.fields_present
    $kind = if ($fields -and -not [bool]$s.accepted) { [string]$s.sender }
    elseif ($hostRecord) { 'host-text' }
    elseif ($fields) { 'human' }
    elseif (([string](& $prop 'origin')).Trim() -ceq 'typed-user') { 'unverified-typed' }
    else { 'unverified-host' }
    $sender = switch -CaseSensitive ($kind) { 'human' { 'human' } 'unverified-typed' { 'unverified' } 'host-text' { 'other' } 'unverified-host' { 'other' } default { $kind } }
    $named = -not ([string]::IsNullOrWhiteSpace($turnOrigin) -and [string]::IsNullOrWhiteSpace($promptSource) -and [string]::IsNullOrWhiteSpace($originKind))
    return [pscustomobject][ordered]@{
        kind = $kind; could_be_typed = ($kind -cin @('human', 'unverified-typed')); sender = $sender; fields_present = $fields
        host_record = $hostRecord; unnamed_host_text = ($summary -and -not $named)
        peer_name = $(if ($sender -ceq 'peer') { [string]$s.peer_name } else { '' }); peer_address = $(if ($sender -ceq 'peer') { [string]$s.peer_address } else { '' })
    }
}

function Get-SpecrewAuthorizationSenderRefusal {
    # The sentence the human reads when an authorization is not used because of who sent it (maintainer ruling 2026-11-12:
    # it says what to do next).
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Sender, [AllowNull()][AllowEmptyString()][string]$Purpose, [AllowNull()][AllowEmptyString()][string]$PeerName,
        # Feature 207 E93 fix 1 (the reviewer session's ruling, 13 Dec): the host the message was looked for on, named in the
        # sentence ('' says "your conversation"), and whether anything waits for a typed reply. With nothing waiting, asking
        # the human to type the line again sends them to type a line that records nothing.
        [AllowNull()][AllowEmptyString()][string]$HostKind = 'claude', [switch]$NothingWaiting,
        # Feature 207 E99 (the reviewer session's ruling, 14 Dec): only a review stop waits (no crossing). Typing the approval
        # again records nothing there either; the reply the project waits for is the stop's answer.
        [switch]$StopWaiting)
    $what = if ([string]::IsNullOrWhiteSpace($Purpose)) { 'approval' } else { $Purpose.Trim() }
    if ($Sender -ceq 'not-found') {
        $hostName = ([string]$HostKind).Trim()
        $conversation = if ($hostName) { 'your {0}{1} conversation' -f $hostName.Substring(0, 1).ToUpperInvariant(), $hostName.Substring(1).ToLowerInvariant() } else { 'your conversation' }
        if ($StopWaiting -and -not $NothingWaiting) {
            return ("Specrew: this {0} was not used, because Specrew could not find the message it came from in {1}, so it cannot confirm you typed it. Your work and answers are safe. Typing the approval again would not help, because what is waiting now is the open review stop, not this approval. Answer that review stop instead." -f $what, $conversation)
        }
        if ($NothingWaiting) {
            return ("Specrew: this {0} was not used, because Specrew could not find the message it came from in {1}, so it cannot confirm you typed it. Your work and answers are safe. Typing the approval again would not help, because nothing is waiting for it. Ask your crew to report this to Specrew's maintainers." -f $what, $conversation)
        }
        return ("Specrew: this {0} was not used, because Specrew could not find the message it came from in {1}, so it cannot confirm you typed it. Nothing else changed. Type the line again yourself in the terminal session where the crew is working." -f $what, $conversation)
    }
    $from = switch -CaseSensitive ($Sender) {
        'peer' { if ([string]::IsNullOrWhiteSpace($PeerName)) { 'another Claude session' } else { "another Claude session ('$PeerName')" } }
        'scheduled' { 'a scheduled prompt the session wrote for itself' }
        'task-notification' { 'a background task notification' }
        'self-command' { 'command output the session produced' }
        default { 'a message Specrew cannot confirm you typed' }
    }
    return ("Specrew: this {0} was not used: it came from {1}, not from you typing it. Nothing else changed. To approve, type the line yourself in the terminal session; if you typed it in a Claude app, update Claude Code and type it again there." -f $what, $from)
}

# Feature 207 E79 part A8 (the reviewer session's rulings, 12 Dec): A CITED TURN ALREADY VERIFIED IS RECHECKED FROM THE
# TRANSCRIPT'S REAL BYTES, NOT PARSED AGAIN. Every handover and conformance process re-verified each typed answer that binds
# the workshop state by parsing the transcript it was typed in, record by record; on the slowest supported machine that alone
# pushed a confirmed Stop past the hook budget. After the full path accepts a turn whose decision its own record and its own
# hook output fix (act identity source 'missed' or 'bound', matched exactly or by entry:<uuid>), a proof row is kept in
# .specrew/authority/turn-proofs.jsonl. The row carries no authority, and an agent can write one: it only says where to
# look. A later check re-derives every claim from the real bytes - the chosen line read back at its offset and parsed alone;
# every occurrence of its uuid, its prompt ID, its hook-chain uuids and the prompt events of every ledger row that could name
# it (host ids, ASCII, never escaped by JSON); the whole ledger re-read and the chosen record's act identity rebuilt alone -
# and any difference sends the check to today's full path. Pending and history identities, refusals, other hosts and a
# decision the tail and the whole file disagree on are never proved.

function Get-SpecrewCitedTurnProofPath {
    param([Parameter(Mandatory)][string]$ProjectRoot)
    return (Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) '.specrew/authority/turn-proofs.jsonl')
}

function Get-SpecrewCitedTurnProofResolverVersion {
    # The deciding code's text, hashed once a process: a proof made by other code is never used, so a later fix to the
    # lookup never inherits an old decision. Read through the function drive, so an absent name costs no command search.
    if (Get-Variable -Name SpecrewCitedTurnProofResolverVersion -Scope Script -ErrorAction SilentlyContinue) { return $script:SpecrewCitedTurnProofResolverVersion }
    $names = @('Resolve-SpecrewAuthorizationSender', 'Read-SpecrewCitedTypedTurn', 'Get-SpecrewCitedTurnParsedWindow', 'Get-SpecrewTranscriptTailLines',
        'New-SpecrewCitedTurnEntryTemplate', 'Resolve-SpecrewTranscriptEntryActIdentity', 'Get-SpecrewTranscriptTurnAuthor', 'Get-SpecrewTranscriptRecordSender',
        'Get-SpecrewTypedActIdentity', 'ConvertTo-SpecrewTypedActText', 'Get-SpecrewConversationTurnRolePartsFromObject', 'Get-SpecrewConversationContentText',
        'Test-SpecrewConversationMetaFlag', 'Format-SpecrewConversationTurnText', 'Resolve-SpecrewApprovalForm', 'Resolve-SpecrewApprovalFormReading',
        'Get-SpecrewHumanAuthorityHash', 'Get-SpecrewCitedTurnProofContext', 'Find-SpecrewCitedTurnProofOccurrences', 'Get-SpecrewCitedTurnProofLine',
        'New-SpecrewCitedTurnProof', 'Test-SpecrewCitedTurnProof', 'Test-SpecrewCitedTurnProofEscapedAscii', 'Get-SpecrewExhaustedTurnLedgerPath', 'Get-SpecrewExhaustedTurnLedgerFile', 'Read-SpecrewCitedTypedTurnThroughProof',
        # Feature 207 iteration 003 T027 (FR-108): what decides whether a miss in the tail reads the whole file, and the time
        # reader it compares instants with.
        'Test-SpecrewCitedMessageMayPrecedeTail', 'ConvertTo-SpecrewAuthorityInstant',
        # Feature 207 iteration 003 T025 (FR-105): the rule for which lines count for a stored proof.
        'Get-SpecrewCitedTurnProofHookLine',
        # Feature 207 iteration 003 T025 (FR-106): the file as one object for a process, and its escaped characters.
        'Get-SpecrewCitedTurnProofFile', 'Get-SpecrewCitedTurnProofEscapedCharacters')
    $parts = foreach ($name in $names) {
        $item = Get-Item -LiteralPath ('function:' + $name) -ErrorAction SilentlyContinue
        $name + [char]10 + $(if ($null -ne $item) { $item.ScriptBlock.ToString() } else { '<absent>' })
    }
    $script:SpecrewCitedTurnProofResolverVersion = Get-SpecrewHumanAuthorityHash -Text ($parts -join ([string][char]0))
    return $script:SpecrewCitedTurnProofResolverVersion
}

function Find-SpecrewCitedTurnProofOccurrences {
    # Every byte offset of an ASCII key in the transcript, read as Latin-1 so a character is a byte: an ASCII key matches
    # only its own bytes, never part of a multi-byte UTF-8 character.
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text, [Parameter(Mandatory)][string]$Key)
    $found = [System.Collections.Generic.List[long]]::new()
    $at = $Text.IndexOf($Key, [StringComparison]::Ordinal)
    while ($at -ge 0) {
        $found.Add([long]$at)
        $at = $Text.IndexOf($Key, $at + 1, [StringComparison]::Ordinal)
    }
    return , $found.ToArray()
}

function Test-SpecrewCitedTurnProofEscapedAscii {
    # True when the JSON text writes one of Characters as a \u escape: \u00XX whose code point is one of them, after an even
    # run of backslashes (so the backslash starts an escape and is not itself escaped text). The two-character escapes
    # (\" \\ \/ \n \t \r \b \f) and escapes of other characters (control characters such as \u001b, other punctuation, any
    # non-ASCII character) never fire: none of them can spell a character of the ids the proof finds by their bytes.
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text, [Parameter(Mandatory)][string]$Characters)
    $at = $Text.IndexOf('\u00', [StringComparison]::Ordinal)
    while ($at -ge 0) {
        if ($at + 5 -lt $Text.Length) {
            $code = 0
            if ([int]::TryParse($Text.Substring($at + 4, 2), [Globalization.NumberStyles]::AllowHexSpecifier, [Globalization.CultureInfo]::InvariantCulture, [ref]$code) -and
                $Characters.IndexOf([char]$code) -ge 0) {
                $run = 0; $j = $at - 1
                while ($j -ge 0 -and $Text[$j] -eq [char]'\') { $run++; $j-- }
                if ($run % 2 -eq 0) { return $true }
            }
        }
        $at = $Text.IndexOf('\u00', $at + 1, [StringComparison]::Ordinal)
    }
    return $false
}
function Get-SpecrewCitedTurnProofEscapedCharacters {
    # Every character the JSON text writes as a \u00XX escape, after an even run of backslashes, found in one pass: what
    # Test-SpecrewCitedTurnProofEscapedAscii decides for any set of characters, without walking the text again for each set.
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    $found = [System.Collections.Generic.HashSet[char]]::new()
    $at = $Text.IndexOf('\u00', [StringComparison]::Ordinal)
    while ($at -ge 0) {
        if ($at + 5 -lt $Text.Length) {
            $code = 0
            if ([int]::TryParse($Text.Substring($at + 4, 2), [Globalization.NumberStyles]::AllowHexSpecifier, [Globalization.CultureInfo]::InvariantCulture, [ref]$code)) {
                $run = 0; $j = $at - 1
                while ($j -ge 0 -and $Text[$j] -eq [char]'\') { $run++; $j-- }
                if ($run % 2 -eq 0) { [void]$found.Add([char]$code) }
            }
        }
        $at = $Text.IndexOf('\u00', $at + 1, [StringComparison]::Ordinal)
    }
    return , $found
}

function Get-SpecrewCitedTurnProofFile {
    # Feature 207 iteration 003 T025 (FR-106): WITHIN ONE PROCESS THE CONVERSATION FILE IS READ ONCE. A turn end checks every
    # typed answer that binds the workshop state against the same file, and each check read the whole file, turned it to
    # text and walked it twice for escaped characters. The three results are one object here - the bytes, the text (one
    # character a byte) and the escaped characters - used only while the file's length and write time are what they were
    # when it was read. One file is held at a time. Nothing is kept on disk, and no proof is believed about bytes that were
    # there before: a file that changed in any way is read whole again.
    param([Parameter(Mandatory)][string]$FullPath)
    if (-not (Get-Variable -Name SpecrewCitedTurnProofFileMemo -Scope Script -ErrorAction SilentlyContinue)) {
        $script:SpecrewCitedTurnProofFileMemo = [System.Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
    }
    $info = [IO.FileInfo]::new($FullPath)
    if (-not $info.Exists) { return $null }
    $key = '{0}|{1}|{2}' -f $info.FullName, $info.Length, $info.LastWriteTimeUtc.Ticks
    $held = $null
    if ($script:SpecrewCitedTurnProofFileMemo.TryGetValue($key, [ref]$held)) { return $held }
    $script:SpecrewCitedTurnProofFileMemo.Clear()
    $bytes = [IO.File]::ReadAllBytes($FullPath)
    $text = [Text.Encoding]::Latin1.GetString($bytes)
    $file = [pscustomobject]@{ Bytes = $bytes; Text = $text; Escaped = (Get-SpecrewCitedTurnProofEscapedCharacters -Text $text) }
    # Kept only when what was read is the file the key names: one that grew between the two is read again next time.
    if ([long]$bytes.Length -eq [long]$info.Length) { $script:SpecrewCitedTurnProofFileMemo[$key] = $file }
    return $file
}

function Get-SpecrewCitedTurnProofLine {
    # The whole line holding a byte offset: its start, its length (without the newline) and the record it parses to.
    param([Parameter(Mandatory)][byte[]]$Bytes, [Parameter(Mandatory)][AllowEmptyString()][string]$Text, [Parameter(Mandatory)][long]$Offset)
    $start = if ($Offset -le 0) { 0 } else { $Text.LastIndexOf([char]10, [int]($Offset - 1)) + 1 }
    $end = $Text.IndexOf([char]10, [int]$Offset)
    if ($end -lt 0) { $end = $Text.Length }
    $length = $end - $start
    $raw = [Text.Encoding]::UTF8.GetString($Bytes, $start, $length).TrimEnd([char]13)
    $record = $null
    if (-not [string]::IsNullOrWhiteSpace($raw)) { try { $record = $raw | ConvertFrom-Json -Depth 40 -ErrorAction Stop } catch { $record = $null } }
    return [pscustomobject]@{ Start = [long]$start; Length = [long]$length; Raw = $raw; Record = $record }
}

function Get-SpecrewCitedTurnProofHookLine {
    # THE LINE RULE of the stored proof (feature 207 iteration 003 T025, FR-105): whether the full reader could take a hook's
    # output, and with it a prompt event, from one line of a conversation file. It is stated by what the full reader does,
    # never as a list of the kinds of line a host writes. Get-SpecrewCitedTurnParsedWindow drops a blank line and a line
    # holding the text of an assistant record before parsing, and skips a line that does not parse;
    # Read-SpecrewCitedTypedTurn then takes a prompt event only from a parsed attachment record of type
    # hook_additional_context whose hookEvent is UserPromptSubmit, by the marker in its content.
    #   Kind 'hook'        - such a line; Events holds its prompt events in the order the content has them;
    #   Kind 'none'        - any other line that parses: nothing can be taken from it;
    #   Kind 'unparseable' - a line that does not parse. The full reader skips it too, but nothing says what it holds, so
    #                        every caller treats it as a line that counts.
    # The proof's chain scan, its scan for a prompt event on another line and the positions it pins for a prompt event all
    # ask this one function. Every other reader of a conversation file in Specrew was read on 2027-01-01 (the iteration's
    # drift log): none takes a hook's output or a prompt event from the file.
    param([Parameter(Mandatory)]$Line)
    $none = [pscustomobject]@{ Kind = 'none'; Events = [string[]]@() }
    $raw = [string]$Line.Raw
    if ([string]::IsNullOrWhiteSpace($raw)) { return $none }
    $record = $Line.Record
    if ($null -eq $record) { return [pscustomobject]@{ Kind = 'unparseable'; Events = [string[]]@() } }
    if ($raw.Contains($script:SpecrewCitedTurnAssistantRecordLiteral)) { return $none }
    $prop = { param($o, $n) if ($null -ne $o -and $o.PSObject.Properties[$n]) { $o.$n } else { $null } }
    if ([string](& $prop $record 'type') -cne 'attachment') { return $none }
    $attachment = & $prop $record 'attachment'
    if ([string](& $prop $attachment 'type') -cne 'hook_additional_context' -or [string](& $prop $attachment 'hookEvent') -cne 'UserPromptSubmit') { return $none }
    $content = (@(& $prop $attachment 'content') | ForEach-Object { [string]$_ }) -join "`n"
    $events = [string[]]@([regex]::Matches($content, 'specrew-prompt-event:\s*([0-9a-f]{32})') | ForEach-Object { $_.Groups[1].Value })
    if ($events.Count -eq 0) { return $none }
    return [pscustomobject]@{ Kind = 'hook'; Events = $events }
}

function Get-SpecrewCitedTurnProofContext {
    # What the full path would decide about ONE record, re-derived from the bytes: the record at the line starting at
    # ChosenOffset, its hook chain and prompt events, every occurrence of the ids that could make another record compete,
    # the ledger rows that could name it, and its act identity rebuilt alone by Resolve-SpecrewTranscriptEntryActIdentity's
    # rules. Used to make a proof and to check one, so the two can never disagree about what is checked.
    #
    # The invariant (Feature 207 E152 and E167): a proof may only ever return what the full reader would return on the same
    # bytes, or be refused. A proof row carries no authority (anyone can write one, pinned to the current bytes), so every
    # way the full reader can give ANOTHER record this citation - after which it takes the newest match - must refuse here.
    # The routes, from Resolve-SpecrewTranscriptEntryActIdentity and the lookup, each with the rule that covers it:
    #   - bound through one of this record's prompt events (hook output under another record, at any depth): the prompt
    #     event on any line outside this record's line and hook chain refuses ('competitor', E152);
    #   - bound through another prompt event whose first ledger row names the citation, and pending (a reservation naming
    #     the citation, which carries some other prompt event): any row naming the citation, the identity or the record's
    #     keys with a prompt event not its own refuses ('ledger-elsewhere');
    #   - history (a ledger row without a prompt event under the record's base key) and the id-and-text key itself: the
    #     key carries the message ID, so the message-ID scan finds the record and refuses ('competitor');
    #   - the uuid: a newer user line with this record's uuid sits under the same hook output and is bound with it; any
    #     user line with the uuid after the chosen one refuses ('competitor', E167), and so does a queued message (a
    #     queued_command attachment) with the uuid after it ('competitor', E152 in round 9). An exact duplicate is refused by the
    #     message-ID scan as well, so a duplicated line is never proved (it costs a transcript read, never a wrong answer);
    #   - a key written with a \u escape, which a byte scan cannot see: the escape guards refuse ('escaped').
    #   - the hook chain itself read differently from the full reader (iteration 003 T025): the chain scan below reads it
    #     as the full reader does or refuses ('chain'); case 30 of the suite holds one fixture per shape.
    # Iteration 003 T025 (FR-105) narrowed the first route: the prompt event counts only on a line the full reader could
    # take a hook's output from (Get-SpecrewCitedTurnProofHookLine), or on a line that cannot be parsed; case 24b.
    # tests/unit/cited-turn-proof.tests.ps1 case 24 holds one row per route; a route found later is one more row there.
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][string]$HostKey,
        [Parameter(Mandatory)][string]$Citation,
        [Parameter(Mandatory)][byte[]]$Bytes,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Text,
        [Parameter(Mandatory)][long]$ChosenOffset,
        [Parameter(Mandatory)][string]$RecordUuid,
        # 003 T025 (FR-106): the characters Text writes as escapes (Get-SpecrewCitedTurnProofEscapedCharacters), when the
        # caller holds them with the bytes and the text; without them the text is walked here, as before.
        [AllowNull()][System.Collections.Generic.HashSet[char]]$EscapedCharacters = $null
    )
    $refuse = { param([string]$Why) return [pscustomobject]@{ Ok = $false; Reason = $Why } }
    $writesEscapeOf = {
        param([string]$Characters)
        if ($null -eq $EscapedCharacters) { return (Test-SpecrewCitedTurnProofEscapedAscii -Text $Text -Characters $Characters) }
        foreach ($character in $Characters.ToCharArray()) { if ($EscapedCharacters.Contains($character)) { return $true } }
        return $false
    }
    $prop = { param($o, $n) if ($null -ne $o -and $o.PSObject.Properties[$n]) { $o.$n } else { $null } }
    $isAscii = { param([string]$s) return (-not [string]::IsNullOrEmpty($s) -and $s -cmatch '^[\x21-\x7E]+$' -and -not $s.Contains('"') -and -not $s.Contains('\')) }
    if ($HostKey -cne 'claude') { return (& $refuse 'host') }
    if (-not (& $isAscii $RecordUuid)) { return (& $refuse 'uuid') }
    if ($ChosenOffset -lt 0 -or $ChosenOffset -ge $Bytes.Length) { return (& $refuse 'offset') }
    if ($ChosenOffset -gt 0 -and $Bytes[$ChosenOffset - 1] -ne 10) { return (& $refuse 'offset') }
    $chosen = Get-SpecrewCitedTurnProofLine -Bytes $Bytes -Text $Text -Offset $ChosenOffset
    if ($chosen.Start -ne $ChosenOffset -or $null -eq $chosen.Record) { return (& $refuse 'line') }
    # The window reader drops a line holding this text before parsing it, so such a line is never a candidate.
    if ($chosen.Raw.Contains($script:SpecrewCitedTurnAssistantRecordLiteral)) { return (& $refuse 'line') }
    $o = $chosen.Record
    if ([string](& $prop $o 'type') -cne 'user' -or [string](& $prop $o 'uuid') -cne $RecordUuid) { return (& $refuse 'line') }
    $template = New-SpecrewCitedTurnEntryTemplate -Object $o -EntryType 'user' -Uuid $RecordUuid -HostKey $HostKey -IdentityKind 'declared' -CodexTurnId ''
    if ($null -eq $template) { return (& $refuse 'entry') }
    if (-not [bool]$template.Author.could_be_typed -or [bool]$template.Author.unnamed_host_text) { return (& $refuse 'author') }
    $messageId = [string]$template.Props['message_id']
    if (-not (& $isAscii $messageId)) { return (& $refuse 'message-id') }
    # The escape guard (below, with every id the scans use) first runs here with what is known already - the literal patterns,
    # this record's own ids and the hex digits and hyphen every other id is written in - so nothing is read for a file it refuses.
    # The character sets are deduplicated by ordinal char equality (Enumerable.Distinct), never by Sort-Object -Unique: a
    # culture-aware dedup can treat two distinct characters as one and drop the one an escape would spell.
    $earlyCharacters = -join [Linq.Enumerable]::Distinct([char[]](-join @(@($script:SpecrewCitedTurnProofLiterals) + @($RecordUuid, $messageId, $Citation, '0123456789abcdef-') | ForEach-Object { [string]$_ })))
    if (& $writesEscapeOf $earlyCharacters) { return (& $refuse 'escaped') }
    $chosenBytes = [byte[]]::new([int]$chosen.Length); [Array]::Copy($Bytes, [long]$chosen.Start, $chosenBytes, [long]0, [long]$chosen.Length)
    $chosenSha = ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($chosenBytes))).ToLowerInvariant()

    # The hook chain: attachments (not queued commands) whose parent is the record or another attachment of the chain, and
    # the prompt events of the UserPromptSubmit hook output among them, in the order the transcript holds them.
    $chain = [System.Collections.Generic.List[string]]::new(); $chain.Add($RecordUuid)
    $inChain = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal); [void]$inChain.Add($RecordUuid)
    $hookEvents = [System.Collections.Generic.List[object]]::new()
    $seenLines = [System.Collections.Generic.HashSet[long]]::new()
    $chainLines = [System.Collections.Generic.HashSet[long]]::new()
    $chainHookLines = [System.Collections.Generic.HashSet[long]]::new()
    # Feature 207 iteration 003 T025 (FR-105; the reviewer session's rulings of 2027-01-01, after every reader of a
    # conversation file was read). THE CHAIN IS READ AS THE FULL READER READS IT, OR THE PROOF IS REFUSED. Six ways in
    # which this scan read a message's hook chain differently from the full reader, each closed here:
    #   - a line holding the text of an assistant record is dropped by the full reader before it is parsed
    #     (Get-SpecrewCitedTurnParsedWindow), so it is no part of the chain here either, as a hook output or as a link;
    #   - the full reader climbs at most 32 parents from a hook output to its message
    #     (Resolve-SpecrewTranscriptEntryActIdentity): a link whose parent lies deeper than that refuses ('chain');
    #   - the full reader keeps one parent for an attachment uuid, the last one written: an attachment uuid of the chain
    #     written under two different parents refuses ('chain');
    #   - the full reader's climb stops at the first uuid that is a message's own (a user record or a queued message):
    #     an attachment uuid of the chain that is also such a uuid refuses ('chain');
    #   - the full reader takes a hook output that has no uuid of its own; this scan cannot link one, so a hook output
    #     with no uuid under a uuid of the chain refuses ('chain');
    #   - the full reader collects every parent before it climbs; this scan reads a line once, so a line read before
    #     its parent joined the chain was never linked: such a line refuses ('chain').
    # All but the first two are decided after the scan, from every line it read: a line that carries a chain uuid is read
    # once, whichever uuid led to it, and what it says is kept before the line is passed over, so the order of the lines
    # in the file changes nothing. In the first four the proof took a hook output the full reader does not take for the
    # record; in the last two it took less, and with a ledger row keyed otherwise it answered 'not recorded by the hook'
    # for a record the full reader binds. tests/unit/cited-turn-proof.tests.ps1 case 30 holds one fixture per shape; a
    # shape found later is one more there.
    $depthOf = [System.Collections.Generic.Dictionary[string, int]]::new([StringComparer]::Ordinal); $depthOf[$RecordUuid] = 0
    $parentSeen = [System.Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
    $twoParents = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $messageUuids = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $notLinkedUnder = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    for ($n = 0; $n -lt $chain.Count; $n++) {
        if ($chain.Count -gt 64) { return (& $refuse 'chain') }
        foreach ($at in (Find-SpecrewCitedTurnProofOccurrences -Text $Text -Key $chain[$n])) {
            $line = Get-SpecrewCitedTurnProofLine -Bytes $Bytes -Text $Text -Offset $at
            if (-not $seenLines.Add($line.Start)) { continue }
            $r = $line.Record
            if ($null -eq $r) { continue }
            $recordType = [string](& $prop $r 'type')
            $childUuid = [string](& $prop $r 'uuid')
            if ($recordType -ceq 'user') {
                # E167: a newer user line with this record's uuid is bound through the same hook output, and the lookup takes it.
                if ($line.Start -gt $chosen.Start -and $childUuid -ceq $RecordUuid) { return (& $refuse 'competitor') }
                if (-not [string]::IsNullOrWhiteSpace($childUuid)) { [void]$messageUuids.Add($childUuid) }
                continue
            }
            if ($recordType -cne 'attachment') { continue }
            $attachment = & $prop $r 'attachment'
            $attachmentType = [string](& $prop $attachment 'type')
            if ($attachmentType -ceq 'queued_command') {
                # E152, round 9 (finding-cb095654c75dc451): a queued message is a candidate of the full reader under its own uuid,
                # whatever its sender fields say. A newer one with this record's uuid is bound through the same hook output, and the
                # lookup takes it, exactly as it takes a newer user line with the uuid above.
                if ($line.Start -gt $chosen.Start -and $childUuid -ceq $RecordUuid) { return (& $refuse 'competitor') }
                if (-not [string]::IsNullOrWhiteSpace($childUuid)) { [void]$messageUuids.Add($childUuid) }
                continue
            }
            # The line rule: the full reader drops this line before it is parsed (case 30, D1).
            if ($line.Raw.Contains($script:SpecrewCitedTurnAssistantRecordLiteral)) { continue }
            $parent = [string](& $prop $r 'parentUuid')
            if ([string]::IsNullOrWhiteSpace($childUuid)) {
                if ((Get-SpecrewCitedTurnProofHookLine -Line $line).Kind -ceq 'hook') { [void]$notLinkedUnder.Add($parent) }
                continue
            }
            $knownParent = ''
            if (-not $parentSeen.TryGetValue($childUuid, [ref]$knownParent)) { $parentSeen[$childUuid] = $parent }
            elseif ($knownParent -cne $parent) { [void]$twoParents.Add($childUuid) }
            if (-not $inChain.Contains($parent)) { [void]$notLinkedUnder.Add($parent); continue }
            if (-not (& $isAscii $childUuid)) { return (& $refuse 'chain') }
            if ($depthOf[$parent] -gt 32) { return (& $refuse 'chain') }
            [void]$chainLines.Add($line.Start)
            if ($inChain.Add($childUuid)) { $chain.Add($childUuid); $depthOf[$childUuid] = $depthOf[$parent] + 1 }
            $hookLine = Get-SpecrewCitedTurnProofHookLine -Line $line
            if ($hookLine.Kind -ceq 'hook') {
                [void]$chainHookLines.Add($line.Start)
                $k = 0
                foreach ($promptEvent in $hookLine.Events) { $hookEvents.Add([pscustomobject]@{ At = $line.Start; Order = $k; PromptEvent = [string]$promptEvent }); $k++ }
            }
        }
    }
    foreach ($link in $chain) {
        if ($link -cne $RecordUuid -and ($twoParents.Contains($link) -or $messageUuids.Contains($link))) { return (& $refuse 'chain') }
    }
    foreach ($parent in $notLinkedUnder) {
        if ($inChain.Contains($parent)) { return (& $refuse 'chain') }
    }
    $promptEvents = @($hookEvents | Sort-Object At, Order | ForEach-Object { [string]$_.PromptEvent })

    # No other record the lookup could take for this citation by its key or its message ID (Read-SpecrewCitedTypedTurn's
    # branches after the exact one): with none, the tail window and the whole file decide the same record, wherever the
    # chosen record lies, and a record added later that could compete carries the message ID, so its bytes move a pinned
    # occurrence.
    $competitorKeys = @($messageId, $Citation)
    $checkedLines = [System.Collections.Generic.HashSet[long]]::new(); [void]$checkedLines.Add($chosen.Start)
    foreach ($competitorKey in $competitorKeys) {
        foreach ($at in (Find-SpecrewCitedTurnProofOccurrences -Text $Text -Key $competitorKey)) {
            $line = Get-SpecrewCitedTurnProofLine -Bytes $Bytes -Text $Text -Offset $at
            if (-not $checkedLines.Add($line.Start) -or $null -eq $line.Record -or $line.Raw.Contains($script:SpecrewCitedTurnAssistantRecordLiteral)) { continue }
            $other = New-SpecrewCitedTurnEntryTemplate -Object $line.Record -EntryType ([string](& $prop $line.Record 'type')) -Uuid ([string](& $prop $line.Record 'uuid')) -HostKey $HostKey -IdentityKind 'declared' -CodexTurnId ''
            if ($null -eq $other) { continue }
            if ([string]$other.Base -ceq $Citation -or [string]$other.AsCited -ceq $Citation -or [string]$other.Props['message_id'] -ceq $Citation) { return (& $refuse 'competitor') }
        }
    }
    # Feature 207 E152 (round 8, finding-cb095654c75dc451): a record is also bound through any hook output that carries one of
    # this record's prompt events, whatever its message ID, and the first ledger row for that event gives it this record's
    # identity; the lookup then takes the newer of the two. So one of these prompt events on any line outside this record's
    # own line and hook chain means no proof, and the full path decides. (The events are hex, so the escape guard covers them.)
    #
    # Feature 207 iteration 003 T025 (FR-105): THE LINE RULE. "Any line" was too wide. Claude Code writes lines that repeat
    # a message's hook text (the request it sends, a reply or a tool result that quotes it); no reader in Specrew takes a
    # hook's output from them, and every proof was refused for them. So a line outside the chain counts only when the
    # full reader could take a hook's output from it, or when it cannot be parsed (Get-SpecrewCitedTurnProofHookLine).
    # The same rule gives the positions the proof pins for a prompt event ($eventPins, used where the occurrences are
    # listed): the event's bytes on the hook outputs of the chain, which is every line that counts once this scan has
    # passed. A line that comes to count later is found by this scan at the next check, whatever the pins say.
    $eventPins = [System.Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
    foreach ($pe in $promptEvents) {
        if ($eventPins.ContainsKey($pe)) { continue }
        # A prompt event that is also an id pinned wherever its bytes occur (a chain uuid, the message ID) would lose those
        # pins to the rule: no proof (case 30, its last two fixtures).
        if ($inChain.Contains($pe) -or $pe -ceq $messageId) { return (& $refuse 'chain') }
        $pinned = [System.Collections.Generic.List[long]]::new()
        foreach ($at in (Find-SpecrewCitedTurnProofOccurrences -Text $Text -Key $pe)) {
            $lineStart = if ($at -le 0) { [long]0 } else { [long]($Text.LastIndexOf([char]10, [int]($at - 1)) + 1) }
            if ($chainHookLines.Contains($lineStart)) { $pinned.Add([long]$at); continue }
            # The record's own line and the other lines of its chain parsed, and are no hook output.
            if ($lineStart -eq $chosen.Start -or $chainLines.Contains($lineStart)) { continue }
            $line = Get-SpecrewCitedTurnProofLine -Bytes $Bytes -Text $Text -Offset $at
            if ((Get-SpecrewCitedTurnProofHookLine -Line $line).Kind -cne 'none') { return (& $refuse 'competitor') }
        }
        $eventPins[$pe] = $pinned.ToArray()
    }

    # The ledger, as Resolve-SpecrewTranscriptEntryActIdentity reads it: every row that can bear on this record is parsed (it
    # carries one of the record's prompt events, keys or content hashes, as written, never escaped: see below).
    $missedIdentity = [string](Get-SpecrewTypedActIdentity -Turn ([pscustomobject]@{ host = $template.Props['host']; message_id = $messageId; text = $template.Props['text']; occurrence = ('record:' + $RecordUuid) })).Identity
    $entryText = ([string]$template.Props['text']).Trim()
    $hashes = @((Get-SpecrewHumanAuthorityHash -Text $entryText))
    try {
        $form = Resolve-SpecrewApprovalForm -Text $entryText -HostKind ([string]$template.Props['host'])
        if ($null -ne $form -and -not [string]::IsNullOrWhiteSpace([string]$form.Text)) { $hashes += Get-SpecrewHumanAuthorityHash -Text ([string]$form.Text).Trim() }
    }
    catch { $null = $_ }
    # 003 T024 part 1 (FR-104): the ledger's text and lines come read once in a process (Get-SpecrewExhaustedTurnLedgerFile),
    # and the rows that hold one of the needles are found by searching the text for each needle instead of asking every
    # line for every needle: a hit counts for the line it lies wholly inside, which is what a line's own Contains answers.
    $ledgerLines = @()
    $ledgerRaw = ''
    $ledgerStarts = [int[]]@()
    $ledgerFile = Get-SpecrewExhaustedTurnLedgerFile -ProjectRoot $ProjectRoot
    if ($null -ne $ledgerFile) {
        $ledgerRaw = [string]$ledgerFile.Text
        $ledgerLines = $ledgerFile.SplitLines
        $ledgerStarts = $ledgerFile.SplitStarts
    }
    $parsedRows = @{}
    $parseRows = {
        param([string[]]$Needles)
        $hitLines = [System.Collections.Generic.SortedSet[int]]::new()
        foreach ($needle in $Needles) {
            if ([string]::IsNullOrEmpty($needle) -or $ledgerLines.Count -eq 0) { continue }
            $at = $ledgerRaw.IndexOf($needle, [StringComparison]::Ordinal)
            while ($at -ge 0) {
                $lineIndex = [Array]::BinarySearch($ledgerStarts, $at)
                if ($lineIndex -lt 0) { $lineIndex = (-bnot $lineIndex) - 1 }
                if ($lineIndex -ge 0 -and ($at + $needle.Length) -le ($ledgerStarts[$lineIndex] + $ledgerLines[$lineIndex].Length)) { [void]$hitLines.Add($lineIndex) }
                if ($at + 1 -ge $ledgerRaw.Length) { break }
                $at = $ledgerRaw.IndexOf($needle, $at + 1, [StringComparison]::Ordinal)
            }
        }
        foreach ($i in $hitLines) {
            $rawRow = [string]$ledgerLines[$i]
            if ($parsedRows.ContainsKey($i) -or [string]::IsNullOrWhiteSpace($rawRow)) { continue }
            $row = $null
            # The parse the process already has, where this line is also a line of the file as ReadAllLines gives it.
            if ($i -lt $ledgerFile.Lines.Count -and [string]$ledgerFile.Lines[$i] -ceq $rawRow) { $row = $ledgerFile.Entries[$i] }
            else { try { $row = $rawRow | ConvertFrom-Json -Depth 6 -ErrorAction Stop } catch { $row = $null } }
            if ($null -eq $row -or -not $row.PSObject.Properties['turn_id']) { $parsedRows[$i] = $null; continue }
            $get = { param($f) if ($row.PSObject.Properties[$f]) { [string]$row.$f } else { '' } }
            $parsedRows[$i] = [pscustomobject]@{ Index = ($i + 1); Raw = $rawRow; TurnId = [string]$row.turn_id; PromptEvent = (& $get 'prompt_event'); ContentHash = (& $get 'content_hash')
                Session = (& $get 'session_id'); Event = (& $get 'source_event').Trim().ToLowerInvariant() }
        }
        return , @($parsedRows.Keys | Sort-Object | ForEach-Object { $parsedRows[$_] } | Where-Object { $null -ne $_ })
    }
    $rows = & $parseRows (@($promptEvents) + @($Citation, [string]$template.Base, [string]$template.AsCited, $missedIdentity) + @($hashes))
    $byEvent = @{}
    foreach ($row in $rows) { if (-not [string]::IsNullOrWhiteSpace($row.PromptEvent) -and -not $byEvent.ContainsKey($row.PromptEvent)) { $byEvent[$row.PromptEvent] = $row } }

    # The record's act identity, alone. Bound first (its own chain's prompt events, the first ledger row for each); a bound
    # record that resolves nothing skips pending, as today. Unbound: any reservation it could claim, or a history row under
    # its base key, means the identity is not one a proof may carry.
    $resolved = ''; $source = ''
    if ($promptEvents.Count -gt 0) {
        foreach ($pe in $promptEvents) { if ($byEvent.ContainsKey($pe)) { $resolved = [string]$byEvent[$pe].TurnId; $source = 'bound'; break } }
    }
    else {
        foreach ($row in $rows) {
            if ([string]::IsNullOrWhiteSpace($row.PromptEvent) -or $row.Event -in @('', 'stop', 'stop-transcript', 'agentstop')) { continue }
            if ($hashes -cnotcontains $row.ContentHash) { continue }
            if (-not [string]::IsNullOrWhiteSpace($row.Session) -and -not [string]::IsNullOrWhiteSpace([string]$template.Session) -and $row.Session -cne [string]$template.Session) { continue }
            return (& $refuse 'pending-possible')
        }
    }
    if ([string]::IsNullOrWhiteSpace($resolved)) {
        foreach ($row in $rows) { if ([string]::IsNullOrWhiteSpace($row.PromptEvent) -and $row.TurnId -ceq [string]$template.Base) { return (& $refuse 'history') } }
        $resolved = $missedIdentity
        $source = 'missed'
    }
    $match = if ($resolved -ceq $Citation) { 'exact' } elseif (('entry:' + $RecordUuid) -ceq $Citation) { 'entry' } else { '' }
    if ([string]::IsNullOrWhiteSpace($match)) { return (& $refuse 'match') }
    # A bound identity is a ledger row's turn ID: the rows naming it are read too.
    $rows = & $parseRows @($resolved)

    # The ledger rows that could name this record or give another record its identity: any row whose turn ID is the citation,
    # the identity, or the record's base or as-cited key, and any row carrying one of its prompt events. A row of that kind
    # whose prompt event is not this record's own could become pending or bound elsewhere, so it is never proved.
    $ownEvents = [System.Collections.Generic.HashSet[string]]::new([string[]]@($promptEvents), [StringComparer]::Ordinal)
    # Feature 207 E79 part A9b: the pins name the record, not the citation, so one row serves 'entry:<uuid>' and the act
    # identity alike; a row naming the citation itself is checked live below and never pinned.
    $names = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($v in @($resolved, [string]$template.Base, [string]$template.AsCited)) { if (-not [string]::IsNullOrWhiteSpace($v)) { [void]$names.Add($v) } }
    if (-not $names.Contains($Citation)) {
        foreach ($row in (& $parseRows @($Citation))) {
            if ($row.TurnId -cne $Citation -or [string]::IsNullOrWhiteSpace($row.PromptEvent)) { continue }
            if (-not $ownEvents.Contains($row.PromptEvent)) { return (& $refuse 'ledger-elsewhere') }
        }
    }
    $namingRows = [System.Collections.Generic.List[string]]::new()
    $keys = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($v in @($chain) + @($messageId) + @($promptEvents)) { [void]$keys.Add($v) }
    if (-not (& $isAscii $Citation)) { return (& $refuse 'citation') }
    foreach ($row in $rows) {
        $carriesOwn = (-not [string]::IsNullOrWhiteSpace($row.PromptEvent) -and $ownEvents.Contains($row.PromptEvent))
        if (-not $names.Contains($row.TurnId) -and -not $carriesOwn) { continue }
        if (-not [string]::IsNullOrWhiteSpace($row.PromptEvent)) {
            if (-not (& $isAscii $row.PromptEvent)) { return (& $refuse 'ledger') }
            # Feature 207 E79 part A9b: whatever event the row claims. The binding takes the first row for a prompt event
            # without reading source_event, so a row labelled stop gives the other record this identity all the same.
            if (-not $ownEvents.Contains($row.PromptEvent)) { return (& $refuse 'ledger-elsewhere') }
            [void]$keys.Add($row.PromptEvent)
        }
        $namingRows.Add((Get-SpecrewHumanAuthorityHash -Text $row.Raw))
    }
    # Every id above is found by its bytes, and JSON may write any character as a \u escape (no host or Specrew writer
    # does), so a file holding an escape of a character those ids, or the literal patterns and fields the scans and the
    # decision read ($script:SpecrewCitedTurnProofLiterals), use could hide a line from the scan: no proof.
    $idCharacters = -join [Linq.Enumerable]::Distinct([char[]](-join @(@($keys) + @($competitorKeys) + @($names) + @($hashes) + @($missedIdentity) + @($script:SpecrewCitedTurnProofLiterals) | ForEach-Object { [string]$_ })))
    if (& $writesEscapeOf $idCharacters) { return (& $refuse 'escaped') }
    if ($ledgerLines.Count -gt 0 -and (Test-SpecrewCitedTurnProofEscapedAscii -Text ($ledgerLines -join "`n") -Characters $idCharacters)) { return (& $refuse 'escaped') }
    $occurrences = foreach ($key in @($keys | Sort-Object -CaseSensitive)) {
        # 003 T025: a prompt event is pinned where the line rule says it counts; every other id wherever its bytes occur.
        $positions = $null
        if (-not $eventPins.TryGetValue($key, [ref]$positions)) { $positions = Find-SpecrewCitedTurnProofOccurrences -Text $Text -Key $key }
        $key + '=' + (@($positions) -join ',')
    }
    $turn = [pscustomobject]$template.Props
    $turn | Add-Member -NotePropertyName act_identity -NotePropertyValue $resolved -Force
    $turn | Add-Member -NotePropertyName act_identity_source -NotePropertyValue $source -Force
    return [pscustomobject]@{ Ok = $true; Reason = ''; Turn = $turn; Identity = $resolved; Source = $source; Match = $match; MessageId = $messageId
        ChosenOffset = [long]$chosen.Start; ChosenLength = [long]$chosen.Length; ChosenSha = $chosenSha
        Occurrences = [string[]]@($occurrences); LedgerRows = [string[]]$namingRows.ToArray() }
}

function New-SpecrewCitedTurnProof {
    # Called after the full path ACCEPTED Turn for Citation from the whole transcript's decision. Writes nothing unless the
    # bytes re-derive exactly the turn the full path chose. Never throws to its caller and never changes the decision.
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [AllowNull()][AllowEmptyString()][string]$HostKind,
        [Parameter(Mandatory)][string]$Citation,
        [Parameter(Mandatory)][string]$TranscriptPath,
        [Parameter(Mandatory)]$Turn
    )
    try {
        $hostKey = ([string]$HostKind).Trim().ToLowerInvariant()
        $source = if ($Turn.PSObject.Properties['act_identity_source']) { [string]$Turn.act_identity_source } else { '' }
        $uuid = if ($Turn.PSObject.Properties['record_uuid']) { [string]$Turn.record_uuid } else { '' }
        if ($source -cnotin @('missed', 'bound') -or [string]::IsNullOrWhiteSpace($uuid)) { return $false }
        $full = [IO.Path]::GetFullPath($TranscriptPath)
        $file = Get-SpecrewCitedTurnProofFile -FullPath $full
        if ($null -eq $file) { return $false }
        $bytes = $file.Bytes
        $text = $file.Text
        # The newest line holding the record (a host can copy a record): today's lookup takes the newest of equal matches.
        $chosenAt = -1
        foreach ($at in (Find-SpecrewCitedTurnProofOccurrences -Text $text -Key ($script:SpecrewCitedTurnUuidKeyLiteral + $uuid + '"'))) {
            $line = Get-SpecrewCitedTurnProofLine -Bytes $bytes -Text $text -Offset $at
            if ($null -ne $line.Record -and $line.Record.PSObject.Properties['type'] -and [string]$line.Record.type -ceq 'user' -and
                $line.Record.PSObject.Properties['uuid'] -and [string]$line.Record.uuid -ceq $uuid) { $chosenAt = $line.Start }
        }
        if ($chosenAt -lt 0) { return $false }
        $context = Get-SpecrewCitedTurnProofContext -ProjectRoot $ProjectRoot -HostKey $hostKey -Citation $Citation -Bytes $bytes -Text $text -ChosenOffset $chosenAt -RecordUuid $uuid -EscapedCharacters $file.Escaped
        if (-not [bool]$context.Ok) { return $false }
        $strip = { param($t) $c = [ordered]@{}; foreach ($p in $t.PSObject.Properties) { if ($p.Name -cnotin @('act_identity', 'act_identity_source')) { $c[$p.Name] = $p.Value } }; return ($c | ConvertTo-Json -Compress -Depth 8) }
        if ($context.Identity -cne [string]$Turn.act_identity -or $context.Source -cne $source -or (& $strip $context.Turn) -cne (& $strip $Turn)) { return $false }
        $row = [pscustomobject][ordered]@{
            schema_version = '1'; fact_type = 'cited-turn-proof'; resolver = (Get-SpecrewCitedTurnProofResolverVersion); host = $hostKey; citation = $Citation
            transcript_path = $full; record_uuid = $uuid; message_id = $context.MessageId; source = $context.Source; act_identity = $context.Identity; match = $context.Match
            chosen_offset = $context.ChosenOffset; chosen_length = $context.ChosenLength; chosen_sha256 = $context.ChosenSha
            occurrences = $context.Occurrences; ledger_rows = $context.LedgerRows; written_at = [DateTimeOffset]::UtcNow.ToString('o')
        }
        $path = Get-SpecrewCitedTurnProofPath -ProjectRoot $ProjectRoot
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path)) | Out-Null
        $line = $row | ConvertTo-Json -Compress -Depth 6
        # The ledger's own append: a sharing violation (two hooks at once) is retried for up to three seconds.
        $deadline = [DateTime]::UtcNow.AddSeconds(3)
        while ($true) {
            try { Add-Content -LiteralPath $path -Value $line -Encoding UTF8 -ErrorAction Stop; break }
            catch {
                if (-not ($_.Exception -is [IO.IOException]) -or [DateTime]::UtcNow -gt $deadline) { throw }
                Start-Sleep -Milliseconds 25
            }
        }
        return $true
    }
    catch { return $false }
}

function Test-SpecrewCitedTurnProof {
    # The turn the full path would choose for Citation, when a proof row for it still holds against the real bytes; else
    # $null and the caller takes the full path. Nothing in the row is trusted: every value it holds is re-derived and compared.
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [AllowNull()][AllowEmptyString()][string]$HostKind,
        [Parameter(Mandatory)][string]$Citation,
        [Parameter(Mandatory)][string]$TranscriptPath,
        # Feature 207 E79 part A9b: the window of the read the proof stands in for - its tail bytes and its last lines, as
        # Get-SpecrewTranscriptTailLines takes them (0: the whole file). A record that read would not reach is not proved.
        [long]$MaxBytes = 0,
        [int]$MaxLines = 0
    )
    try {
        $hostKey = ([string]$HostKind).Trim().ToLowerInvariant()
        if ($hostKey -cne 'claude') { return $null }
        $entryUuid = if ($Citation.StartsWith('entry:', [StringComparison]::Ordinal)) { $Citation.Substring(6) } else { '' }
        $path = Get-SpecrewCitedTurnProofPath -ProjectRoot $ProjectRoot
        if (-not [IO.File]::Exists($path)) { return $null }
        if (-not (Get-Variable -Name SpecrewCitedTurnProofMemo -Scope Script -ErrorAction SilentlyContinue)) {
            $script:SpecrewCitedTurnProofMemo = [System.Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
        }
        $info = [IO.FileInfo]::new($path)
        $memoKey = '{0}|{1}|{2}' -f $info.FullName, $info.Length, $info.LastWriteTimeUtc.Ticks
        $lines = $null
        if (-not $script:SpecrewCitedTurnProofMemo.TryGetValue($memoKey, [ref]$lines)) {
            $lines = [IO.File]::ReadAllLines($path)
            $script:SpecrewCitedTurnProofMemo.Clear()
            $script:SpecrewCitedTurnProofMemo[$memoKey] = $lines
        }
        $full = [IO.Path]::GetFullPath($TranscriptPath)
        $proof = $null
        foreach ($line in $lines) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            if (-not $line.Contains($Citation) -and ([string]::IsNullOrEmpty($entryUuid) -or -not $line.Contains($entryUuid))) { continue }
            $candidate = $null
            try { $candidate = $line | ConvertFrom-Json -Depth 6 -ErrorAction Stop } catch { continue }
            $get = { param($f) if ($null -ne $candidate -and $candidate.PSObject.Properties[$f]) { [string]$candidate.$f } else { '' } }
            if ((& $get 'fact_type') -cne 'cited-turn-proof' -or (& $get 'schema_version') -cne '1' -or (& $get 'host') -cne $hostKey -or (& $get 'transcript_path') -cne $full) { continue }
            # A row serves any citation of its record: the one it was kept for, its record ('entry:<uuid>') or its act identity.
            if ((& $get 'citation') -cne $Citation -and ('entry:' + (& $get 'record_uuid')) -cne $Citation -and (& $get 'act_identity') -cne $Citation) { continue }
            $proof = $candidate
        }
        if ($null -eq $proof) { return $null }
        if ([string]$proof.resolver -cne (Get-SpecrewCitedTurnProofResolverVersion)) { return $null }
        $file = Get-SpecrewCitedTurnProofFile -FullPath $full
        if ($null -eq $file) { return $null }
        $bytes = $file.Bytes
        $offset = [long]$proof.chosen_offset
        if ($offset -lt 0 -or $offset + [long]$proof.chosen_length -gt $bytes.Length) { return $null }
        $text = $file.Text
        $context = Get-SpecrewCitedTurnProofContext -ProjectRoot $ProjectRoot -HostKey $hostKey -Citation $Citation -Bytes $bytes -Text $text -ChosenOffset $offset -RecordUuid ([string]$proof.record_uuid) -EscapedCharacters $file.Escaped
        if (-not [bool]$context.Ok) { return $null }
        if ($context.ChosenLength -ne [long]$proof.chosen_length -or $context.ChosenSha -cne [string]$proof.chosen_sha256) { return $null }
        if ($context.Identity -cne [string]$proof.act_identity -or $context.Source -cne [string]$proof.source -or $context.MessageId -cne [string]$proof.message_id) { return $null }
        # The match form is recomputed for the citation asked (the context refuses any other than exact or entry); for the
        # citation the row was kept for it must be the one recorded.
        if ([string]$proof.citation -ceq $Citation -and $context.Match -cne [string]$proof.match) { return $null }
        if ((@($context.Occurrences) -join "`n") -cne (@($proof.occurrences | ForEach-Object { [string]$_ }) -join "`n")) { return $null }
        if ((@($context.LedgerRows) -join "`n") -cne (@($proof.ledger_rows | ForEach-Object { [string]$_ }) -join "`n")) { return $null }
        # The window: the tail reader keeps the lines that start after the first line break in its last MaxBytes (at least
        # 4096) bytes, then the last MaxLines of them, the empty piece after a final line break included.
        if ($MaxBytes -gt 0) {
            $span = [long][Math]::Min([long]$bytes.Length, [Math]::Max([long]4096, $MaxBytes))
            if ($span -lt $bytes.Length -and $offset -le ($bytes.Length - $span)) { return $null }
        }
        if ($MaxLines -gt 0) {
            $pieces = 1
            $at = $text.IndexOf([char]10, [int]$offset)
            while ($at -ge 0) {
                $pieces++
                if ($pieces -gt $MaxLines) { return $null }
                $at = $text.IndexOf([char]10, $at + 1)
            }
        }
        return $context.Turn
    }
    catch { return $null }
}

function Test-SpecrewCitedMessageMayPrecedeTail {
    # Feature 207 iteration 003 T027 (FR-108): AFTER A MISS IN THE TAIL, COULD THE MESSAGE LIE BEFORE THE TAIL? The prompt
    # hook runs before the host writes the message, so a look-up made at the message's own step always misses the tail, and
    # it then read the whole conversation file for a message that could not be in it (measured on 2026-12-31: about a
    # minute for each read of a 525 MB file, past the hook's time; the host cancelled the hook, the hook's output for the
    # message was lost with it, and from then on the line could be proven only from the whole file, at every hook run).
    #
    # The rule: the whole file is read only when the time the message was reserved at (the first ledger row of the turn,
    # written by the prompt hook) is not later than the time of the first record in the tail. Both are instants in UTC, the
    # second from the record's own timestamp; equal times count as older. A message reserved after the tail's first record
    # was written is in the tail or is not written yet.
    #
    # THE RULE APPLIES ONLY TO A FIRST ROW THAT THE MESSAGE'S OWN PROMPT STEP WROTE: one of the prompt-step event names AND a
    # prompt event id on the row. The id is made in the hook run of the message being submitted, so only a row that carries
    # it is known to have been written in the message's own step; a clock cannot say that, a field written only there can.
    # Every other first row, known or not, reads the whole file as before: a row a turn's end wrote, a row written later for
    # an older message (the boundary verdict capture registers a verdict it read from a transcript entry under the event of
    # the hook run that read it), a row from before the id existed, a row of a host whose hook is given no such id.
    # tests/unit/cited-turn-proof.tests.ps1 case 29 holds that nothing else writes the id into the ledger.
    #
    # Returns $true (read the whole file, as before this rule) whenever the rule cannot be applied: no ledger row; a row
    # that is not the prompt step's own; no time on the row; no record in the tail
    # that a time can be read from. The tail's first time is taken from the first record that is not an attachment: an
    # attachment carries the time of what it reports, which can be earlier than the records written before it (a queued
    # message is delivered later than it was typed), and an earlier time here would wrongly spare the whole file.
    [OutputType([bool])]
    param([AllowNull()]$FirstRow, [AllowNull()][AllowEmptyString()][string]$TranscriptPath, [int]$TailBytes = 2097152)
    try {
        if ($null -eq $FirstRow -or [string]::IsNullOrWhiteSpace($TranscriptPath)) { return $true }
        $rowEvent = if ($FirstRow.PSObject.Properties['source_event']) { ([string]$FirstRow.source_event).Trim() } else { '' }
        $rowPromptEvent = if ($FirstRow.PSObject.Properties['prompt_event']) { ([string]$FirstRow.prompt_event).Trim() } else { '' }
        if ($rowEvent -cnotin @('UserPromptSubmit', 'userPromptSubmit', 'user-prompt-submit', 'PreInvocation', 'preInvocation', 'pre-invocation') -or
            [string]::IsNullOrWhiteSpace($rowPromptEvent)) { return $true }
        $reserved = if ($FirstRow.PSObject.Properties['observed_at']) { ConvertTo-SpecrewAuthorityInstant -Value $FirstRow.observed_at } else { $null }
        if ($null -eq $reserved) { return $true }
        # The tail as the look-up has just read it: the same window, so this is its parsed copy and no second read.
        $tail = Get-SpecrewCitedTurnParsedWindow -TranscriptPath $TranscriptPath -MaxLines 100000000 -MaxBytes $TailBytes
        foreach ($record in @($tail.Records)) {
            if ($null -eq $record -or -not $record.PSObject.Properties['timestamp']) { continue }
            if ($record.PSObject.Properties['type'] -and [string]$record.type -ceq 'attachment') { continue }
            $tailStartsAt = ConvertTo-SpecrewAuthorityInstant -Value $record.timestamp
            if ($null -eq $tailStartsAt) { continue }
            return ([DateTimeOffset]$reserved -le [DateTimeOffset]$tailStartsAt)
        }
        return $true
    }
    catch { return $true }
}

function Resolve-SpecrewAuthorizationSender {
    # Feature 203 T013 (B5F-066; maintainer rulings 2026-11-12): THE CHECK WHEN AN AUTHORIZATION IS USED. The prompt hook runs
    # before the host writes the message's transcript record, so who sent it is read here, from the record the turn's ledger
    # row points at (Register-SpecrewExhaustedTurn -TranscriptPath -MessageId). Returns { accepted; sender; peer_name;
    # peer_address; reason; message }. The sender is stored against the turn (.specrew/authority/turn-senders.jsonl) for the
    # audit and for a later delegated grant; text the session wrote for itself is refused at every level.
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [AllowNull()][AllowEmptyString()][string]$TurnIdentity,
        [AllowNull()][AllowEmptyString()][string]$Purpose,
        [AllowNull()][AllowEmptyString()][string]$HostKind = 'claude',
        [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o')),
        # Iteration review round A finding 3: the authority audit reads the sender and stores nothing (it is read only).
        [switch]$NoRecord
    )
    $result = [pscustomobject][ordered]@{ accepted = $false; sender = 'not-found'; peer_name = ''; peer_address = ''; reason = 'turn-not-found'; message = ''; record_uuid = '' }
    $root = [IO.Path]::GetFullPath($ProjectRoot)
    $turn = $null
    # 003 T028 (FR-109): set when a bounded look-up ran out of its slice. Not a miss and not a failure of the record.
    $lookupNotFinished = $false
    $anyRow = $null
    $firstRow = $null
    if (-not [string]::IsNullOrWhiteSpace($TurnIdentity)) {
        $row = $null
        $ledger = Get-SpecrewExhaustedTurnLedgerPath -ProjectRoot $root
        # Feature 207 E79 (the reviewer session's ruling, 12 Dec): ONE LOOKUP PER TURN IN A PROCESS. A workshop Stop checks the
        # same receipt up to eight times (four state reads, two agenda checks each), and each check read the ledger and parsed
        # the transcript again, until the hook dispatcher's budget killed the provider. The lookup below is remembered for
        # this process only, never on disk, keyed by the ledger's and the transcript's length and last-write time, so a
        # changed file is read again. The verdict, the refusal text and the turn-senders row are made from it as before.
        $ledgerKey = $null
        if ([IO.File]::Exists($ledger)) {
            $ledgerInfo = [IO.FileInfo]::new($ledger)
            $ledgerKey = '{0}|{1}|{2}|{3}' -f $ledger, $ledgerInfo.Length, $ledgerInfo.LastWriteTimeUtc.Ticks, $TurnIdentity.Trim()
            if ($script:SpecrewSenderLookupMemo.ContainsKey('ledger|' + $ledgerKey)) {
                $remembered = $script:SpecrewSenderLookupMemo['ledger|' + $ledgerKey]
                $anyRow = $remembered.AnyRow; $row = $remembered.Row
                $firstRow = if ($remembered.PSObject.Properties['FirstRow']) { $remembered.FirstRow } else { $null }
            }
            else {
                # 003 T024 part 1 (FR-104): the rows with this turn ID, in file order, from the ledger as this process read
                # and parsed it once (Get-SpecrewExhaustedTurnLedgerFile).
                $ledgerFile = Get-SpecrewExhaustedTurnLedgerFile -ProjectRoot $root
                $sameTurn = $null
                if ($null -eq $ledgerFile -or -not $ledgerFile.ByTurnId.TryGetValue($TurnIdentity.Trim(), [ref]$sameTurn)) { $sameTurn = @() }
                foreach ($entry in $sameTurn) {
                    # 003 T027: the turn's first row is the one the prompt hook wrote when it reserved the message.
                    if ($null -eq $anyRow) { $firstRow = $entry }
                    $anyRow = $entry
                    if ($entry.PSObject.Properties['transcript_path'] -and -not [string]::IsNullOrWhiteSpace([string]$entry.transcript_path)) { $row = $entry }
                }
                Add-SpecrewSenderLookupMemo -Key ('ledger|' + $ledgerKey) -Value ([pscustomobject]@{ AnyRow = $anyRow; Row = $row; FirstRow = $firstRow })
            }
        }
        # Feature 207 E93 fix 3 (the reviewer session's ruling, 13 Dec): a caller that names no host (a verdict entry written
        # before the writer stored it) is looked up on the host the turn's ledger row names, never on Claude by default: a
        # Codex verdict was read as a Claude turn, not found, and refused.
        if ([string]::IsNullOrWhiteSpace($HostKind)) {
            $HostKind = if ($null -ne $anyRow -and $anyRow.PSObject.Properties['host_kind'] -and -not [string]::IsNullOrWhiteSpace([string]$anyRow.host_kind)) { ([string]$anyRow.host_kind).Trim().ToLowerInvariant() } else { 'claude' }
        }
        $turnKey = $null
        if ($null -ne $row -and [IO.File]::Exists([string]$row.transcript_path)) {
            $transcriptInfo = [IO.FileInfo]::new([string]$row.transcript_path)
            $turnKey = 'turn|{0}|{1}|{2}|{3}|{4}' -f $ledgerKey, ([string]$HostKind).Trim().ToLowerInvariant(), $transcriptInfo.FullName, $transcriptInfo.Length, $transcriptInfo.LastWriteTimeUtc.Ticks
            if ($script:SpecrewSenderLookupMemo.ContainsKey($turnKey)) { $turn = $script:SpecrewSenderLookupMemo[$turnKey].Turn }
        }
        if ($null -ne $turnKey -and -not $script:SpecrewSenderLookupMemo.ContainsKey($turnKey)) {
            $lookupFailed = $false
            # Iteration review round D finding 1: AN APPROVAL DOES NOT EXPIRE AS THE CONVERSATION GROWS. The hot-path tail
            # (2 MiB) is tried first; when the cited message is not in it and the transcript is longer, the whole transcript
            # is read once more. Only a lookup that misses the tail pays for the full read.
            $transcriptLength = [long](Get-Item -LiteralPath ([string]$row.transcript_path)).Length
            $windows = @([int]2097152)
            if ($transcriptLength -gt 2097152) { $windows += [int][Math]::Min([long][int]::MaxValue, $transcriptLength) }
            # Feature 203 T020 (round E finding-cf1fe81e0398f883): THE EXACT CITED MESSAGE IS LOOKED FOR IN EVERY WINDOW,
            # the whole transcript included, BEFORE the message-ID fallback in any window. Trying the fallback inside the
            # tail first let a later record under the same prompt ID (a compaction summary, or a message typed into the
            # running turn) stand in for an approval that lay beyond the tail, and its text then refused the approval.
            $citations = @($TurnIdentity.Trim())
            if ($row.PSObject.Properties['message_id'] -and -not [string]::IsNullOrWhiteSpace([string]$row.message_id)) { $citations += [string]$row.message_id }
            # Feature 207 E79 part A8 (the reviewer session's rulings, 12 Dec): a turn this lookup already accepted from its own
            # record and hook output is rechecked from the transcript's bytes (Test-SpecrewCitedTurnProof) and parsed again only
            # when anything that could change the answer moved. A full lookup that accepts such a turn keeps its proof.
            $proved = Test-SpecrewCitedTurnProof -ProjectRoot $root -HostKind $HostKind -Citation $TurnIdentity.Trim() -TranscriptPath ([string]$row.transcript_path)
            if ($null -ne $proved) { $turn = $proved; $citations = @() }
            $hitCitation = $null
            # Feature 207 iteration 003 T027 (FR-108): after a miss in the tail the whole file is read only when the message
            # could lie before the tail (Test-SpecrewCitedMessageMayPrecedeTail, asked once per look-up). A tail that does hold
            # a candidate but cannot accept it from a part of the file (the two rules below) still sends the look-up to the
            # whole file, as before: that is not a miss.
            #
            # FEATURE 203 T020 STAYS WHOLE: the exact cited message is looked for in the whole file before a record reached
            # through the message ID is taken. So when the rule spared the whole file for the exact citation and the message
            # ID then reached any record, the whole file is read for the exact citation after all, and its answer comes
            # first. The whole file stays unread only when the tail holds nothing under either citation: a message of this
            # turn's own step, which the host has not written yet.
            $mayPrecedeTail = $null
            $exactCitation = $TurnIdentity.Trim()
            $exactWholeSpared = $false
            $messageIdReachedRecord = $false
            $cutsBefore = Get-SpecrewBoundedLookupCuts
            try {
                foreach ($citation in $citations) {
                    $tailHeldCandidate = $false
                    foreach ($window in $windows) {
                        if ($windows.Count -gt 1 -and ([long]$window -ge $transcriptLength) -and -not $tailHeldCandidate) {
                            if ($null -eq $mayPrecedeTail) { $mayPrecedeTail = [bool](Test-SpecrewCitedMessageMayPrecedeTail -FirstRow $firstRow -TranscriptPath ([string]$row.transcript_path)) }
                            if (-not $mayPrecedeTail) {
                                if ($citation -ceq $exactCitation) { $exactWholeSpared = $true }
                                continue
                            }
                        }
                        # 003 T028 (FR-109): asked before a window is read, the whole file above all.
                        Assert-SpecrewBoundedLookupTime
                        $read = Read-SpecrewCitedTypedTurn -ProjectRoot $root -HostKind $HostKind -TurnIdentity $citation -TranscriptPath ([string]$row.transcript_path) -MaxLines 100000000 -MaxBytes $window
                        if ($citation -cne $exactCitation -and $null -ne $read -and $null -ne $read.Turn) { $messageIdReachedRecord = $true }
                        # Round 1 of 203 iteration 002's review (finding-80a86c770ffb9e76): in a window that does not hold the
                        # whole transcript, a turn matched only through a pending reservation is not proven to be the cited
                        # message (the cited message's hook output may lie outside the window), so the whole transcript is read.
                        $partialWindow = ([long]$window -lt $transcriptLength)
                        if ($partialWindow -and $null -ne $read -and $null -ne $read.Turn -and $read.Turn.PSObject.Properties['act_identity_source'] -and
                            [string]$read.Turn.act_identity_source -ceq 'pending') { $tailHeldCandidate = $true; continue }
                        # Round 3 (finding-be18f96e95952c83): nor is a record a person could not have typed, which the lookup
                        # returns only when nothing a person could have typed matched in this window. Round 4
                        # (finding-d4b2f612fa8ffcf1): any such record, not only a meta-flagged or sidechain one
                        # (Get-SpecrewTranscriptTurnAuthor): an sdk program's record in the tail sent the lookup no further.
                        if ($partialWindow -and $null -ne $read -and $null -ne $read.Turn -and
                            -not [bool](Get-SpecrewTranscriptTurnAuthor -Turn $read.Turn).could_be_typed) { $tailHeldCandidate = $true; continue }
                        if ($null -ne $read -and $null -ne $read.Turn) { $turn = $read.Turn; $hitCitation = $citation; break }
                    }
                    if ($null -ne $turn) { break }
                }
                if ($exactWholeSpared -and $messageIdReachedRecord) {
                    $exact = Read-SpecrewCitedTypedTurn -ProjectRoot $root -HostKind $HostKind -TurnIdentity $exactCitation -TranscriptPath ([string]$row.transcript_path) -MaxLines 100000000 -MaxBytes $windows[$windows.Count - 1]
                    if ($null -ne $exact -and $null -ne $exact.Turn) { $turn = $exact.Turn; $hitCitation = $exactCitation }
                }
            }
            catch { $turn = $null; $lookupFailed = $true }
            # 003 T028 (FR-109): a cut anywhere below leaves this look-up not finished, whatever it had found by then. Read
            # from the count of cuts, so that it holds even where the error was caught on its way up. Like a failure, it is
            # not remembered and stores no proof (the two tests of $lookupFailed below).
            if ((Get-SpecrewBoundedLookupCuts) -gt $cutsBefore) { $turn = $null; $lookupFailed = $true; $lookupNotFinished = $true }
            if ($null -eq $proved -and -not $lookupFailed -and -not $NoRecord -and $null -ne $turn -and $hitCitation -ceq $TurnIdentity.Trim()) {
                $null = New-SpecrewCitedTurnProof -ProjectRoot $root -HostKind $HostKind -Citation $TurnIdentity.Trim() -TranscriptPath ([string]$row.transcript_path) -Turn $turn
            }
            # A lookup that threw is not remembered: the next check in this process tries again.
            if (-not $lookupFailed) { Add-SpecrewSenderLookupMemo -Key $turnKey -Value ([pscustomobject]@{ Turn = $turn }) }
        }
    }
    $rowHost = if ($null -ne $anyRow -and $anyRow.PSObject.Properties['host_kind']) { ([string]$anyRow.host_kind).Trim().ToLowerInvariant() } else { '' }
    $result | Add-Member -NotePropertyName host_kind -NotePropertyValue $(if ($rowHost) { $rowHost } else { ([string]$HostKind).Trim().ToLowerInvariant() })
    $result | Add-Member -NotePropertyName turn -NotePropertyValue $turn
    if ($lookupNotFinished) {
        # 003 T028 (FR-109): THE THIRD ANSWER. Not accepted, not refused, not 'turn-not-found'; nothing is stored for it.
        $result.sender = 'not-checked'; $result.reason = 'lookup-not-finished'
        $result.message = 'Specrew has not finished checking who typed this line: the conversation is long and the check ran out of its time.'
        return $result
    }
    $noPathHost = ($null -eq $turn -and $null -ne $anyRow -and $null -eq $row -and -not [string]::IsNullOrWhiteSpace($rowHost) -and $rowHost -cne 'claude')
    if ($noPathHost) {
        # Maintainer ruling 2026-11-12: a host whose hook input carries no transcript path (Copilot) cannot be checked; the
        # approval is unverified, as on Codex, where the record carries no sender fields. The text rules decided at capture.
        $result.accepted = $true; $result.sender = 'unverified'; $result.reason = 'host-has-no-transcript'
    }
    elseif ($null -eq $turn) {
        # Feature 207 E93 fix 1: the refusal names the host the turn was looked for on (or none), and says whether typing the
        # line again could help: only when something is waiting for it (Get-SpecrewTypedActPendingState).
        $waitingNow = Get-SpecrewReplyWaitingState -ProjectRoot $root
        $refusalHost = if (-not [string]::IsNullOrWhiteSpace($rowHost)) { $rowHost } elseif (-not [string]::IsNullOrWhiteSpace($TurnIdentity)) { ([string]$HostKind).Trim().ToLowerInvariant() } else { '' }
        $result.message = Get-SpecrewAuthorizationSenderRefusal -Sender 'not-found' -Purpose $Purpose -HostKind $refusalHost -NothingWaiting:($waitingNow -ceq 'nothing') -StopWaiting:($waitingNow -ceq 'stop')
    }
    else {
        # Round 3 of 203 iteration 002's review (finding-be18f96e95952c83; the reviewer session's ruling): the text rules
        # behind 'fields-absent-text-rules' ran on the prompt's text at capture, not on the record this lookup landed on, so
        # a record's missing sender fields are not evidence that a human typed it. A compaction summary or a sub-agent's
        # (sidechain) record is never accepted; a record with no sender fields is accepted only when the reader's own origin
        # for it is typed-user; a record whose fields say who sent it stays decided by its fields, and keeps the sender they
        # name (a scheduled prompt is refused as one). Round 4 (finding-d4b2f612fa8ffcf1): all of it is the one answer of
        # Get-SpecrewTranscriptTurnAuthor.
        $author = Get-SpecrewTranscriptTurnAuthor -Turn $turn
        $result.accepted = [bool]$author.could_be_typed; $result.sender = [string]$author.sender; $result.peer_name = [string]$author.peer_name; $result.peer_address = [string]$author.peer_address
        $result.record_uuid = if ($turn.PSObject.Properties['record_uuid']) { [string]$turn.record_uuid } else { '' }
        $result.reason = if ($author.could_be_typed) { $(if ($author.fields_present) { 'typed-by-human' } else { 'fields-absent-text-rules' }) } else { 'not-typed-by-human' }
        if (-not $author.could_be_typed) { $result.message = Get-SpecrewAuthorizationSenderRefusal -Sender $result.sender -Purpose $Purpose -PeerName $result.peer_name }
    }
    if ($NoRecord) { return $result }
    try {
        $dir = Join-Path $root '.specrew/authority'
        [IO.Directory]::CreateDirectory($dir) | Out-Null
        $row = [pscustomobject][ordered]@{ turn_identity = [string]$TurnIdentity; sender = $result.sender; accepted = $result.accepted; reason = $result.reason
            peer_name = $result.peer_name; peer_address = $result.peer_address; record_uuid = $result.record_uuid; purpose = [string]$Purpose; host_kind = [string]$result.host_kind; checked_at = $NowUtc }
        Add-Content -LiteralPath (Join-Path $dir 'turn-senders.jsonl') -Value ($row | ConvertTo-Json -Compress) -Encoding UTF8 -ErrorAction Stop
        if ($result.sender -ceq 'unverified') {
            # The unprotected path (maintainer ruling 2026-11-12): journaled, and shown on the status health line.
            $runtime = Join-Path $root '.specrew/runtime'
            [IO.Directory]::CreateDirectory($runtime) | Out-Null
            Add-Content -LiteralPath (Join-Path $runtime 'authorization-sender-unverified.jsonl') -Value ($row | ConvertTo-Json -Compress) -Encoding UTF8 -ErrorAction Stop
        }
    }
    catch { $null = $_ }
    return $result
}

function Get-SpecrewReplyWaitingState {
    # Feature 207 E99: what waits for a typed reply, for the refusal's wording: 'crossing' (a pending boundary crossing),
    # 'stop' (only a published review stop), 'nothing', or 'unknown' when the crossing reader is not loaded or a read fails
    # (the refusal then keeps asking for the line, as before).
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$ProjectRoot)
    if (-not (Get-Command Get-SpecrewPendingVerdictState -ErrorAction SilentlyContinue)) { return 'unknown' }
    try {
        $pending = Get-SpecrewTypedActPendingState -ProjectRoot $ProjectRoot
        if ($null -ne $pending.Crossing) { return 'crossing' }
        if ($null -ne $pending.Pause) { return 'stop' }
        return 'nothing'
    }
    catch { return 'unknown' }
}

function Add-SpecrewLegacyAuthorizationAcceptance {
    # Feature 207 E93 (b) (the reviewer session's ruling, 13 Dec): the review launch's floor path accepted a before-implement
    # verdict the pre-203 writer captured, which carries no turn identity and no host, so no sender could be checked. That
    # is the unprotected path: journaled with the unverified approvals (.specrew/runtime/authorization-sender-unverified.jsonl),
    # which the status health line shows, under the host the project's turn ledger last names.
    param([Parameter(Mandatory)][string]$ProjectRoot, [Parameter(Mandatory)][string]$AuthorizationId, [AllowNull()][AllowEmptyString()][string]$Purpose,
        [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o')))
    $root = [IO.Path]::GetFullPath($ProjectRoot)
    $hostKind = ''
    try {
        $ledger = Get-SpecrewExhaustedTurnLedgerPath -ProjectRoot $root
        if ([IO.File]::Exists($ledger)) {
            foreach ($line in [IO.File]::ReadAllLines($ledger)) {
                if ([string]::IsNullOrWhiteSpace($line)) { continue }
                try { $entry = $line | ConvertFrom-Json -Depth 6 -ErrorAction Stop } catch { continue }
                if ($null -ne $entry -and $entry.PSObject.Properties['host_kind'] -and -not [string]::IsNullOrWhiteSpace([string]$entry.host_kind)) { $hostKind = ([string]$entry.host_kind).Trim().ToLowerInvariant() }
            }
        }
    }
    catch { $hostKind = '' }
    $row = [pscustomobject][ordered]@{ turn_identity = ''; sender = 'unverified'; accepted = $true; reason = 'legacy-record-no-sender-fields'
        authorization_id = $AuthorizationId; peer_name = ''; peer_address = ''; record_uuid = ''; purpose = [string]$Purpose; host_kind = $hostKind; checked_at = $NowUtc }
    $runtime = Join-Path $root '.specrew/runtime'
    [IO.Directory]::CreateDirectory($runtime) | Out-Null
    Add-Content -LiteralPath (Join-Path $runtime 'authorization-sender-unverified.jsonl') -Value ($row | ConvertTo-Json -Compress) -Encoding UTF8 -ErrorAction Stop
    return $row
}

function Get-SpecrewAuthorizationAbsentConversationRow {
    # Feature 207 iteration 002 T026 (FR-076; drift log DRIFT-036 and DRIFT-043): the ledger row of a typed turn whose
    # conversation file is NOT AT ITS PATH, or $null. The row is the one Resolve-SpecrewAuthorizationSender reads the sender
    # through: the turn's last row that names a conversation file. Not at its path means exactly that. A file that is there
    # and does not hold the message is not this case, and neither is a turn with no row or a row that names no file: each
    # of those is still answered by the full check. Only the review launch asks this (review-campaign-orchestrator.ps1,
    # Test-ReviewCampaignAbsentConversationBudgetSource); the boundary matcher and the stop lines never do. A ledger that
    # cannot be read answers $null, so the full check decides.
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string]$ProjectRoot, [AllowNull()][AllowEmptyString()][string]$TurnIdentity)
    if ([string]::IsNullOrWhiteSpace($TurnIdentity)) { return $null }
    $row = $null
    try {
        $ledger = Get-SpecrewExhaustedTurnLedgerPath -ProjectRoot ([IO.Path]::GetFullPath($ProjectRoot))
        if (-not [IO.File]::Exists($ledger)) { return $null }
        foreach ($line in [IO.File]::ReadAllLines($ledger)) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            $entry = $null
            try { $entry = $line | ConvertFrom-Json -Depth 6 -ErrorAction Stop } catch { continue }
            if ($null -eq $entry -or -not $entry.PSObject.Properties['turn_id'] -or [string]$entry.turn_id -cne $TurnIdentity.Trim()) { continue }
            if ($entry.PSObject.Properties['transcript_path'] -and -not [string]::IsNullOrWhiteSpace([string]$entry.transcript_path)) { $row = $entry }
        }
        if ($null -eq $row) { return $null }
        $path = [string]$row.transcript_path
        if ([IO.File]::Exists($path) -or [IO.Directory]::Exists($path)) { return $null }
    }
    catch { return $null }
    return $row
}

function Add-SpecrewAbsentConversationAcceptance {
    # Feature 207 iteration 002 T026 (FR-076): the review launch went on with a before-implement approval it could not
    # check, because the conversation file its turn's ledger row names is not at its path. That is an unprotected path:
    # journaled with the unverified approvals (.specrew/runtime/authorization-sender-unverified.jsonl), which the status
    # health line counts, under the turn, the authorization and the host the row names. A write that fails throws, and the
    # caller then does not accept.
    param([Parameter(Mandatory)][string]$ProjectRoot, [Parameter(Mandatory)][string]$TurnIdentity, [AllowNull()][AllowEmptyString()][string]$AuthorizationId,
        [AllowNull()][AllowEmptyString()][string]$Purpose, [AllowNull()][AllowEmptyString()][string]$HostKind, [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o')))
    $root = [IO.Path]::GetFullPath($ProjectRoot)
    $row = [pscustomobject][ordered]@{ turn_identity = $TurnIdentity.Trim(); sender = 'unverified'; accepted = $true; reason = 'conversation-file-absent'
        authorization_id = [string]$AuthorizationId; peer_name = ''; peer_address = ''; record_uuid = ''; purpose = [string]$Purpose
        host_kind = ([string]$HostKind).Trim().ToLowerInvariant(); checked_at = $NowUtc }
    $runtime = Join-Path $root '.specrew/runtime'
    [IO.Directory]::CreateDirectory($runtime) | Out-Null
    Add-Content -LiteralPath (Join-Path $runtime 'authorization-sender-unverified.jsonl') -Value ($row | ConvertTo-Json -Compress) -Encoding UTF8 -ErrorAction Stop
    return $row
}

function Test-SpecrewAuthorizationRecordSender {
    # Feature 203 T013 (B5F-066; maintainer ruling 2026-11-12): the check every store reader runs before it hands an
    # authorization to the place that uses it, so no place can skip it and a new reader gets it by calling this. $true when
    # the record's turn was typed by the human (or its record carries none of the sender fields, journaled); $false
    # otherwise, after telling the human what to do next.
    [OutputType([bool])]
    # -ReadOnly (feature 207 E127): the same answer, storing no sender and printing nothing, for a reader that only looks.
    param([Parameter(Mandatory)][string]$ProjectRoot, [AllowNull()]$Record, [AllowNull()][AllowEmptyString()][string]$Purpose, [switch]$ReadOnly)
    if ($null -eq $Record) { return $false }
    $turnIdentity = if ($Record -is [System.Collections.IDictionary]) { [string]$Record['turn_identity'] } elseif ($Record.PSObject.Properties['turn_identity']) { [string]$Record.turn_identity } else { '' }
    $hostKind = if ($Record -is [System.Collections.IDictionary]) { [string]$Record['host_kind'] } elseif ($Record.PSObject.Properties['host_kind']) { [string]$Record.host_kind } else { '' }
    # Feature 207 E93 fix 3: a record that names no host is looked up on the host its turn's ledger row names
    # (Resolve-SpecrewAuthorizationSender), never on Claude by default.
    $sender = Resolve-SpecrewAuthorizationSender -ProjectRoot $ProjectRoot -TurnIdentity $turnIdentity -Purpose $Purpose -HostKind $hostKind -NoRecord:$ReadOnly
    if ([bool]$sender.accepted -and $null -ne $sender.turn) {
        # Maintainer ruling 2026-11-12: the record is bound to what its turn said. Its kind must be that turn's act, and its
        # text must be what the turn said (the phrase, or the phrase with the same-line instruction the turn carried).
        # Feature 207 E79 part A5 (the reviewer session's ruling, 11:39 local, 12 Dec): the binding answer is remembered for
        # this process. It reads only the turn's host and text and the record's kind, text, hash and answer fields, so those
        # are its key; a workshop Stop asked it eight times for one record and turn, each reading the turn's approval form.
        $bindGet = { param($o, $n) if ($o -is [System.Collections.IDictionary]) { [string]$o[$n] } elseif ($o.PSObject.Properties[$n]) { [string]$o.$n } else { '' } }
        $bindingKey = 'binding|' + (@((& $bindGet $sender.turn 'host'), (& $bindGet $sender.turn 'text'), (& $bindGet $sender.turn 'text_as_held'), (& $bindGet $Record 'fact_type'), (& $bindGet $Record 'to_boundary'),
                (& $bindGet $Record 'proposal_id'), (& $bindGet $Record 'response_hash'), (& $bindGet $Record 'verdict_text'), (& $bindGet $Record 'answer')) -join [char]0)
        if ($script:SpecrewSenderLookupMemo.ContainsKey($bindingKey)) { $binding = [bool]$script:SpecrewSenderLookupMemo[$bindingKey] }
        else {
            $binding = Test-SpecrewAuthorizationRecordMatchesTurn -Record $Record -Turn $sender.turn
            Add-SpecrewSenderLookupMemo -Key $bindingKey -Value ([bool]$binding)
        }
        if (-not $binding) {
            if ($ReadOnly) { return $false }
            $what = if ([string]::IsNullOrWhiteSpace($Purpose)) { 'approval' } else { $Purpose }
            try { [Console]::Error.WriteLine(("Specrew: this {0} was not used: the message it cites does not say it. Nothing else changed. To approve, type the line yourself in the terminal session." -f $what)) } catch { $null = $_ }
            return $false
        }
    }
    if (-not [bool]$sender.accepted -and -not $ReadOnly) {
        try { [Console]::Error.WriteLine([string]$sender.message) } catch { $null = $_ }
    }
    return [bool]$sender.accepted
}

function Test-SpecrewAuthorizationRecordMatchesTurn {
    # Feature 203 T013 (maintainer ruling 2026-11-12): does the record say what the turn it cites said? $true when the
    # record's kind is the turn's act and its text is the turn's own line (whitespace normalized; the turn may carry a
    # same-line instruction after the phrase).
    [OutputType([bool])]
    param([AllowNull()]$Record, [AllowNull()]$Turn)
    if ($null -eq $Record -or $null -eq $Turn) { return $false }
    $get = { param($o, $n) if ($o -is [System.Collections.IDictionary]) { $o[$n] } elseif ($null -ne $o -and $o.PSObject.Properties[$n]) { $o.$n } else { $null } }
    # Feature 207 round 16 (finding-9b4c3d28f313a987): in a stop line, an item deferral and a free answer every letter is part of
    # what the line says. A finding's id is matched as typed, and a destination and an answer are kept as typed, so a capture
    # rewritten in other letter case says another line. These are compared as typed, runs of whitespace apart. A fixed phrase
    # names its target with no word of the human's own choosing, so its letter case is not part of what it says.
    $asTyped = ([string](& $get $Record 'fact_type')) -cin @('review-stop-answer', 'item-deferral')
    $norm = { param($t) $folded = (([string]$t) -replace '\s+', ' ').Trim(); if ($asTyped) { $folded } else { $folded.ToLowerInvariant() } }
    $turnText = [string](& $get $Turn 'text')
    $own = $turnText
    try { $form = Resolve-SpecrewApprovalForm -Text $turnText -HostKind ([string](& $get $Turn 'host')); if (-not [string]::IsNullOrWhiteSpace([string]$form.Text)) { $own = [string]$form.Text } } catch { $own = $turnText }
    # The turn's act, from its own line.
    $turnKind = ''
    $shape = $null
    try { $shape = Get-SpecrewTypedAuthorityShape -Text $own } catch { $shape = $null }
    if ($null -ne $shape) { $turnKind = [string]$shape.Kind }
    elseif ($null -ne (Get-SpecrewStopAnswerShape -Text $own)) { $turnKind = 'stop-answer' }
    elseif ($null -ne (Get-SpecrewItemDeferralShape -Text $own)) { $turnKind = 'item-deferral' }
    elseif ((Get-Command Test-SpecrewHumanVerdictToken -ErrorAction SilentlyContinue) -and [bool](Test-SpecrewHumanVerdictToken -Text $own).IsApproval) { $turnKind = 'boundary-verdict' }
    # The record's kind.
    $factType = [string](& $get $Record 'fact_type')
    $recordKinds = switch -CaseSensitive ($factType) {
        'allowance-reset-approval' { @('allowance-reset') }
        'review-pause-decision' { @('pause-decision') }
        'review-stop-answer' { @('stop-answer', 'pause-decision') }
        'review-signoff-partial-override' { @('partial-review-signoff') }
        'coverage-deferral' { @('coverage-deferral') }
        'item-deferral' { @('item-deferral') }
        'workshop-repair' { @('workshop-repair') }
        default {
            if (-not [string]::IsNullOrWhiteSpace([string](& $get $Record 'to_boundary'))) { @('boundary-verdict') }
            elseif (-not [string]::IsNullOrWhiteSpace([string](& $get $Record 'proposal_id'))) { @('workshop-repair') }
            else { @() }
        }
    }
    # A workshop record keeps the reply's hash, not its text (a workshop reply is any text, so it has no act kind to match).
    $recordHash = ([string](& $get $Record 'response_hash')).Trim().ToLowerInvariant()
    if ([string]::IsNullOrWhiteSpace([string](& $get $Record 'verdict_text')) -and -not [string]::IsNullOrWhiteSpace($recordHash) -and
        ($factType -ceq '' -or $factType -ceq 'workshop-repair')) {
        if (@($recordKinds).Count -gt 0 -and @($recordKinds) -cnotcontains $turnKind) { return $false }
        $sha = { param([string]$t) ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($t)))).ToLowerInvariant() }
        # T033 (FR-114): and the message as its own transcript record holds it, blanks at the two ends included.
        $asHeld = [string](& $get $Turn 'text_as_held')
        foreach ($candidate in @($turnText, $turnText.Trim(), $own, $own.Trim()) + @(if ($asHeld) { $asHeld })) { if ((& $sha $candidate) -ceq $recordHash) { return $true } }
        return $false
    }
    $answer = [string](& $get $Record 'answer')
    $recordText = & $norm (& $get $Record 'verdict_text')
    if ($asTyped) {
        # Feature 207 round 16 (finding-1bd7f6c402107dac): ONE READING. The act of the turn behind a stop line, a free answer or an
        # item deferral is the act the capture's own classifier reads in it (Resolve-SpecrewTypedAct, with a judgment stop
        # waiting, where every stop line and any other reply has an act). The chain above is a second reading: it took a reply
        # that opens with a first-person approval for a boundary verdict, so the answer the capture stored at a judgment stop was
        # refused here at every launch; and it read a quoted stop line as the line. With one reading, a line the capture took
        # is never refused here for its act, and a turn the capture took for something else backs no record of another act.
        # Round 15 (finding-9b4c3d28f313a987): a free answer is an act of the TURN, never of the record. A record of one that
        # names no text is matched by that act alone; one that holds a text must hold the turn's.
        $typed = Resolve-SpecrewTypedAct -Turn ([pscustomobject]@{ host = [string](& $get $Turn 'host'); message_id = 'record-check'; message_identity = 'declared'; origin = 'typed-user'; text = $turnText }) `
            -Pending ([pscustomobject]@{ Crossing = $null; Pause = [pscustomobject]@{ Kind = 'c-judgment'; Id = 'record-check' }; WorkshopQuestion = $null })
        $typedKind = [string]$typed.Kind
        $typedFree = ($typedKind -ceq 'stop-answer' -and [string]$typed.Answer -ceq 'judgment')
        if ($factType -ceq 'item-deferral') { if ($typedKind -cne 'item-deferral') { return $false } }
        elseif ($answer -ceq 'judgment') {
            if (-not $typedFree) { return $false }
            if ([string]::IsNullOrWhiteSpace($recordText)) { return $true }
        }
        elseif ($typedKind -cne 'stop-answer' -or $typedFree) { return $false }
    }
    elseif (@($recordKinds).Count -gt 0 -and @($recordKinds) -cnotcontains $turnKind) { return $false }
    if ([string]::IsNullOrWhiteSpace($recordText)) { return $false }
    foreach ($said in @((& $norm $own), (& $norm $turnText))) {
        if ($said -ceq $recordText) { return $true }
        # Every word of these two lines counts (a destination, a free answer), so a shorter text is another line.
        if ($factType -cin @('review-stop-answer', 'item-deferral')) { continue }
        if ($said.StartsWith($recordText + ' ') -or $said.StartsWith($recordText + '-')) { return $true }
    }
    return $false
}

function Register-SpecrewExhaustedTurn {
    # Record that this turn has minted. Append-only: the ledger is history, and history that can be
    # rewritten is not a control.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][AllowEmptyString()][string]$TurnId,
        [AllowEmptyString()][AllowNull()][string]$HostKind,
        [AllowEmptyString()][AllowNull()][string]$SourceEvent,
        [AllowEmptyString()][AllowNull()][string]$MintedWriters,
        [AllowEmptyString()][AllowNull()][string]$ContentHash,
        # Co-review round 1 (iteration 002): which session reserved it, and `message-id` when the key is the host's
        # message ID, so the turn end can tell history (no identity) from a record made under the current key.
        [AllowEmptyString()][AllowNull()][string]$SessionId,
        [AllowEmptyString()][AllowNull()][string]$Identity,
        # Feature 203 T004 (FR-022): the dispatcher's origin for a prompt (typed-user | host-injected | unknown), so the
        # reservation is the host's record of that message for Read-SpecrewCitedTypedTurn. Empty from the turn end.
        [AllowEmptyString()][AllowNull()][string]$TurnOrigin,
        # Co-review round 8 (T004): the id the prompt hook gave this prompt event and printed in its output, which Claude
        # records under the message's own transcript record. It is how the turn end finds which message this row is.
        [AllowEmptyString()][AllowNull()][string]$PromptEvent,
        # Feature 203 T013 (B5F-066; maintainer ruling 2026-11-12): where the message's transcript record will be. The prompt
        # hook runs before the host writes it, so the check of who sent the message runs when an authorization is used
        # (Resolve-SpecrewAuthorizationSender), and finds the record by these.
        [AllowEmptyString()][AllowNull()][string]$TranscriptPath,
        [AllowEmptyString()][AllowNull()][string]$MessageId,
        [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o'))
    )
    if ([string]::IsNullOrWhiteSpace($TurnId)) { return $false }
    $path = Get-SpecrewExhaustedTurnLedgerPath -ProjectRoot $ProjectRoot
    try {
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path)) | Out-Null
        $entry = [pscustomobject][ordered]@{
            schema_version = '1.0'; fact_type = 'typed-turn-exhausted'; turn_id = [string]$TurnId
            content_hash = [string]$ContentHash
            host_kind = [string]$HostKind; source_event = [string]$SourceEvent
            minted = [string]$MintedWriters; session_id = [string]$SessionId; identity = [string]$Identity; observed_at = $NowUtc
        }
        if (-not [string]::IsNullOrWhiteSpace($TurnOrigin)) { $entry | Add-Member -NotePropertyName turn_origin -NotePropertyValue ([string]$TurnOrigin).Trim() }
        if (-not [string]::IsNullOrWhiteSpace($PromptEvent)) { $entry | Add-Member -NotePropertyName prompt_event -NotePropertyValue ([string]$PromptEvent).Trim() }
        if (-not [string]::IsNullOrWhiteSpace($TranscriptPath)) { $entry | Add-Member -NotePropertyName transcript_path -NotePropertyValue ([string]$TranscriptPath).Trim() }
        if (-not [string]::IsNullOrWhiteSpace($MessageId)) { $entry | Add-Member -NotePropertyName message_id -NotePropertyValue ([string]$MessageId).Trim() }
        # -ErrorAction Stop, and it is load-bearing. Add-Content raises a NON-TERMINATING error, so a
        # plain try/catch around it never fires: the append failed, the catch was skipped, and this
        # returned $true. A reservation that reports success it did not achieve is precisely the
        # failure the reservation exists to prevent, and it was found by the case that locks the ledger.
        $line = ($entry | ConvertTo-Json -Compress -Depth 6)
        # Feature 203 T004 (measured 2026-11-04, tests/unit/position-key-identity.Tests.ps1): TWO HOOKS AT ONCE QUEUE, THEY
        # DO NOT FAIL. One message reaching two hook registrations together (Copilot's shape, and Cursor's if it also runs
        # the Claude Code hooks) appended to this ledger in the same instant; the second append or read-back met a sharing
        # violation, this returned $false, and that message recorded nothing without a word. A sharing violation is
        # retried for up to three seconds; any other failure still refuses, as before.
        $deadline = [DateTime]::UtcNow.AddSeconds(3)
        while ($true) {
            try { Add-Content -LiteralPath $path -Value $line -Encoding UTF8 -ErrorAction Stop; break }
            catch {
                if (-not ($_.Exception -is [IO.IOException]) -or [DateTime]::UtcNow -gt $deadline) { throw }
                Start-Sleep -Milliseconds 25
            }
        }
        # And READ IT BACK, because "the write did not throw" is not "the record is there" - the same
        # postcondition rule the round-approval and allowance-reset consumptions were corrected to.
        $written = $null
        while ($null -eq $written) {
            try { $written = [IO.File]::ReadAllLines($path) }
            catch [IO.IOException] {
                if ([DateTime]::UtcNow -gt $deadline.AddSeconds(2)) { throw }
                Start-Sleep -Milliseconds 25
            }
        }
        $confirmed = $false
        foreach ($writtenLine in $written) {
            if ([string]$writtenLine -ceq [string]$line) { $confirmed = $true; break }
        }
        return $confirmed
    }
    catch { return $false }
}

function ConvertTo-SpecrewAuthorityInstant {
    # W60 / round-19 walk (DRIFT-199-I001-129): AN INSTANT IS NOT A RENDERED STRING.
    #
    # Found by the round-18 double-spend block refusing the maintainer's own fresh approval. Both
    # timestamps come back from ConvertFrom-Json as [DateTime] objects, and PowerShell's [string]
    # cast renders a Kind=Utc value as a bare UTC clock while rendering a value parsed from a
    # `+00:00` offset in LOCAL time. Re-parsing both then assumed local, so the two instants were
    # compared in DIFFERENT FRAMES - skewed by the machine's offset, which on this machine turned
    # "the round ran 24 minutes BEFORE you approved" into "after". A units mismatch, in the
    # authority layer, reachable only outside UTC.
    #
    # Everything that compares stored times goes through this: objects keep their own instant, and
    # only genuine strings are parsed - offset-bearing or Z-suffixed round-trip exactly, and a
    # naive string is read as UTC rather than silently as local, because the store writes UTC.
    [OutputType([object])]
    [CmdletBinding()]
    param([AllowNull()][object]$Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [DateTimeOffset]) { return $Value }
    if ($Value -is [DateTime]) {
        $dt = [DateTime]$Value
        if ($dt.Kind -eq [DateTimeKind]::Unspecified) { $dt = [DateTime]::SpecifyKind($dt, [DateTimeKind]::Utc) }
        return [DateTimeOffset]::new($dt)
    }
    $text = ([string]$Value).Trim()
    if ([string]::IsNullOrWhiteSpace($text)) { return $null }
    $parsed = [DateTimeOffset]::MinValue
    if ([DateTimeOffset]::TryParse($text, [Globalization.CultureInfo]::InvariantCulture,
            ([Globalization.DateTimeStyles]::RoundtripKind -bor [Globalization.DateTimeStyles]::AssumeUniversal), [ref]$parsed)) {
        return $parsed
    }
    return $null
}

function Get-SpecrewPauseDecisionRoot {
    param([Parameter(Mandatory)][string]$ProjectRoot)
    return Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) '.specrew/review/pause-decision'
}

function Get-SpecrewPendingPauseIdentity {
    # W63 / round-21 finding (DRIFT-199-I001-132): which pause is waiting for an answer right now.
    # Read from the store's own published fact (campaigns/<id>/runs/<run>/pending-pause.json) so a
    # captured decision can be BOUND to the round it answers. Returns $null when nothing is pending -
    # which is itself the answer: a decision typed against no pause authorizes no pause.
    #
    # W70 / round-27 finding: SCOPED TO THE CAMPAIGN BEING ANSWERED. W68 excluded ANSWERED pauses,
    # which fixed the reported wedge and left the other half standing: with two campaigns each holding
    # an unanswered pause, the human answering the active feature was bound to whichever campaign
    # paused most recently, the CLI rejected it for the run actually waiting, and retyping repeated the
    # binding. I called scoping secondary hardening at the time; it was the same wedge through the door
    # left open. Fail-open on SCOPE ALONE - a caller with no campaign to name keeps the project-wide
    # behaviour, because refusing them would wedge every caller that cannot supply one.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [AllowEmptyString()][AllowNull()][string]$CampaignId
    )
    $campaignsRoot = Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) '.specrew/review/authority/campaigns'
    if (-not (Test-Path -LiteralPath $campaignsRoot -PathType Container)) { return $null }
    # Feature 207 E100 (the reviewer session's rulings, 14 Dec): A REVIEW STOP THAT IS HISTORY DOES NOT WAIT.
    #
    # This took the newest unanswered pause across every campaign of the branch's feature, and counted a pause answered only
    # by a decision beside it, or for kinds a and d by a later reset or allowed reviewer. A downstream project held 31 pauses
    # written before Specrew kept a stop_kind, and all of them read as waiting: a typed stop line bound to a run that ended a
    # week before, and the refusal for a not-found approval told the human a review stop was open. The engine's own reader
    # (Get-ReviewCampaignOpenStop) never treated them as open; now the two agree.
    #
    #   1. Only the active campaign: start-context session_state feature_ref plus iteration_number, the iteration matched by
    #      number ("004", "4" and "i004" find -i004; "4" never finds -i014). With no session iteration, the feature's highest-
    #      iteration campaign; with no campaign folder for the feature, nothing waits, and there is no feature-wide fallback.
    #      With no feature at all, one campaign per feature group is read the same way, and a stop waits only when exactly
    #      one stop is in play across the groups (a stop closed only by a reset or a later run still counts, so neither redirects a
    #      binding to another feature's stop). An explicit -CampaignId still wins. The campaign folder is matched by name:
    #      the bootstrap does not load the engine's slug.
    #   2. Only the newest pause in that campaign, and only when no later run exists in it (a run folder whose earliest fact
    #      is after the pause).
    #   3. Closed, for every stop kind and for a pause with no kind, by a pause-decision.json beside it or by any reset in the
    #      campaign observed after it; kind d also by a later allowed reviewer (Test-SpecrewStopClosedBySibling).
    # A reset counts by existing (the CLI writes one only after its capture's sender check). "Not waiting" only narrows what a
    # typed line can do: a stop line is refused, `stop the review here` keeps the 2026-11-09 halt with no stop open, and a
    # boundary verdict never reads the pause.
    $script:SpecrewPauseScopeFeature = ''
    $readInstant = { param($Fact) if ($null -ne $Fact -and $Fact.PSObject.Properties['observed_at']) { ConvertTo-SpecrewAuthorityInstant -Value $Fact.observed_at } else { $null } }
    $readJson = { param([string]$Path) try { Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 12 -ErrorAction Stop } catch { $null } }
    $campaignDirectories = @()
    $acrossFeatures = $false
    try {
        if (-not [string]::IsNullOrWhiteSpace($CampaignId)) {
            $explicit = Join-Path $campaignsRoot $CampaignId
            if ([IO.Directory]::Exists($explicit)) { $campaignDirectories = @($explicit) }
        }
        else {
            $feature = ''; $iterationText = ''
            $contextPath = Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) '.specrew/start-context.json'
            if ([IO.File]::Exists($contextPath)) {
                $context = & $readJson $contextPath
                $session = if ($null -ne $context -and $context.PSObject.Properties['session_state']) { $context.session_state } else { $null }
                if ($null -ne $session) {
                    if ($session.PSObject.Properties['feature_ref']) { $feature = Split-Path -Leaf ([string]$session.feature_ref).Trim() }
                    if ($session.PSObject.Properties['iteration_number']) { $iterationText = ([string]$session.iteration_number).Trim() }
                }
            }
            if ([string]::IsNullOrWhiteSpace($feature) -and (Get-Command Resolve-SpecrewBranchFeatureRef -ErrorAction SilentlyContinue)) {
                try { $feature = [string](Resolve-SpecrewBranchFeatureRef -ProjectRoot $ProjectRoot) } catch { $feature = '' }
            }
            $script:SpecrewPauseScopeFeature = $feature
            # The engine's slug (ConvertTo-ReviewCampaignSlug, 44 characters): lower case, runs of anything else one dash; a
            # longer slug is cut and given a hash, so only its cut prefix can be matched here.
            $slug = (([string]$feature).ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-')
            $wanted = $null
            if ($iterationText -match '^(?i)i?(\d+)$') { $wanted = [int]$Matches[1] }
            # A campaign folder is cmp-<slug>-i<n>; a name of any other shape (older fixtures only) is its own group with no
            # iteration. With a feature, only that feature's folders; with none, every group (fail-open on scope), and the
            # ambiguity rule below decides.
            $acrossFeatures = [string]::IsNullOrWhiteSpace($slug)
            $candidates = foreach ($directory in [IO.Directory]::EnumerateDirectories($campaignsRoot)) {
                $name = [IO.Path]::GetFileName($directory)
                $nameSlug = $name; $number = $null
                if ($name -match '^cmp-(.+)-i(\d+)$') { $nameSlug = $Matches[1]; $number = [int]$Matches[2] }
                if (-not $acrossFeatures) {
                    if ($null -eq $number) { continue }
                    $sameFeature = ($nameSlug -ceq $slug) -or ($slug.Length -gt 44 -and $nameSlug.StartsWith($slug.Substring(0, 31).TrimEnd('-') + '-', [StringComparison]::Ordinal))
                    if (-not $sameFeature) { continue }
                }
                [pscustomobject]@{ Path = $directory; Group = $nameSlug; Number = $number }
            }
            # One campaign per group: the session's iteration, or the group's highest. A group with no iteration keeps its
            # one folder only when the session names no iteration.
            $campaignDirectories = @(foreach ($group in @(@($candidates) | Group-Object -Property Group)) {
                    $members = @($group.Group)
                    $numbered = @($members | Where-Object { $null -ne $_.Number })
                    if ($null -ne $wanted) { $numbered | Where-Object { $_.Number -eq $wanted } | ForEach-Object { $_.Path } }
                    elseif ($numbered.Count -gt 0) {
                        $highest = ($numbered | Measure-Object -Property Number -Maximum).Maximum
                        $numbered | Where-Object { $_.Number -eq $highest } | ForEach-Object { $_.Path }
                    }
                    else { $members | ForEach-Object { $_.Path } }
                })
        }
    }
    catch { return $null }
    $open = [Collections.Generic.List[object]]::new()
    $closedInPlay = 0
    try {
        foreach ($campaignDirectory in $campaignDirectories) {
            $runsRoot = Join-Path $campaignDirectory 'runs'
            if (-not [IO.Directory]::Exists($runsRoot)) { continue }
            # The campaign's newest pause; an older pause behind it is history whatever it says.
            $last = $null; $lastAt = [DateTimeOffset]::MinValue; $lastDirectory = ''
            foreach ($runDirectory in [IO.Directory]::EnumerateDirectories($runsRoot)) {
                $pausePath = [IO.Path]::Combine($runDirectory, 'pending-pause.json')
                if (-not [IO.File]::Exists($pausePath)) { continue }
                $pause = & $readJson $pausePath
                if ($null -eq $pause -or -not $pause.PSObject.Properties['run_id']) { continue }
                $observed = & $readInstant $pause
                if ($null -eq $observed) { $observed = [DateTimeOffset]::MinValue }
                if ($null -eq $last -or $observed -gt $lastAt) { $last = $pause; $lastAt = $observed; $lastDirectory = $runDirectory }
            }
            if ($null -eq $last) { continue }
            # W68 / round-25 (DRIFT-199-I001-141): an answered pause is history.
            if ([IO.File]::Exists([IO.Path]::Combine($lastDirectory, 'pause-decision.json'))) { continue }
            $pausedAt = & $readInstant $last
            $resetClosed = $false
            if ($null -ne $pausedAt) {
                # A later run supersedes it: a run folder whose earliest fact is after the pause.
                $superseded = $false
                foreach ($runDirectory in [IO.Directory]::EnumerateDirectories($runsRoot)) {
                    if ([string]::Equals($runDirectory, $lastDirectory, [StringComparison]::Ordinal)) { continue }
                    $earliest = $null
                    foreach ($file in [IO.Directory]::EnumerateFiles($runDirectory, '*.json')) {
                        $at = & $readInstant (& $readJson $file)
                        if ($null -ne $at -and ($null -eq $earliest -or $at -lt $earliest)) { $earliest = $at }
                    }
                    if ($null -ne $earliest -and $earliest -gt $pausedAt) { $superseded = $true; break }
                }
                # The reviewer session's ruling (14 Dec): across features a later run is a file under .specrew like a reset, so it
                # never redirects a binding either - the superseded stop is never the target, but it is counted.
                if ($superseded) { $closedInPlay++; continue }
                # Any reset in the campaign after it closes it, for every stop kind and for a pause with no kind.
                $resetsRoot = Join-Path $campaignDirectory 'budget-resets'
                if ([IO.Directory]::Exists($resetsRoot)) {
                    foreach ($file in [IO.Directory]::EnumerateFiles($resetsRoot, '*.json')) {
                        $at = & $readInstant (& $readJson $file)
                        if ($null -ne $at -and $at -gt $pausedAt) { $resetClosed = $true; break }
                    }
                }
            }
            # Feature 203 T008 step (iii): kind d, after a reviewer was allowed (and kind a, already covered above).
            if (-not $resetClosed -and $last.PSObject.Properties['stop_kind'] -and (Test-SpecrewStopClosedBySibling -Pause $last -RunDirectory $lastDirectory)) { $resetClosed = $true }
            # The reviewer session's ruling (14 Dec): a stop closed only by a reset, an allowed reviewer or a later run is never the
            # target, but across features it still counts toward the ambiguity below - a reset alone must not turn
            # "two features each have a stop" into a binding to the other feature's stop.
            if ($resetClosed) { $closedInPlay++; continue }
            $open.Add([pscustomobject]@{ Pause = $last; At = $lastAt })
        }
    }
    catch { return $null }
    if ($open.Count -eq 0) { return $null }
    # With no feature to scope by, a binding is made only when exactly one stop is in play across the groups; two open
    # stops, or an open stop beside one a reset or a later run closed, is ambiguous and nothing waits
    # (a refusal beats a wrong target).
    if ($acrossFeatures -and ($open.Count + $closedInPlay) -gt 1) { return $null }
    $newest = @($open | Sort-Object -Property At -Descending)[0].Pause
    return [pscustomobject]@{
        campaign_id = $(if ($newest.PSObject.Properties['campaign_id']) { [string]$newest.campaign_id } else { '' })
        run_id = [string]$newest.run_id
        target_digest = $(if ($newest.PSObject.Properties['target_digest']) { [string]$newest.target_digest } else { '' })
        stop_kind = $(if ($newest.PSObject.Properties['stop_kind']) { [string]$newest.stop_kind } else { '' })
    }
}

function Test-SpecrewStopClosedBySibling {
    # Feature 203 T008 step (iii): whether the campaign closed this stop without a pause decision - stop (a) by an allowance
    # reset recorded after it, stop (d) by a reviewer allowed after it. The bootstrap module reads the campaign's files
    # directly rather than loading the review engine for one question (the same rule as the answered check above).
    [OutputType([bool])]
    param([Parameter(Mandatory)]$Pause, [Parameter(Mandatory)][string]$RunDirectory)
    $kind = [string]$Pause.stop_kind
    $folder = switch ($kind) { 'a-budget-spent' { 'budget-resets' } 'd-host-outside-order' { 'allowed-reviewers' } default { '' } }
    if ([string]::IsNullOrWhiteSpace($folder)) { return $false }
    $pausedAt = if ($Pause.PSObject.Properties['observed_at']) { ConvertTo-SpecrewAuthorityInstant -Value $Pause.observed_at } else { $null }
    if ($null -eq $pausedAt) { return $false }
    $campaignDirectory = [IO.Path]::GetDirectoryName([IO.Path]::GetDirectoryName($RunDirectory))
    $siblings = [IO.Path]::Combine($campaignDirectory, $folder)
    if (-not [IO.Directory]::Exists($siblings)) { return $false }
    foreach ($file in [IO.Directory]::EnumerateFiles($siblings, '*.json')) {
        try {
            $fact = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 8 -ErrorAction Stop
            $at = if ($fact.PSObject.Properties['observed_at']) { ConvertTo-SpecrewAuthorityInstant -Value $fact.observed_at } else { $null }
            if ($null -ne $at -and $at -gt $pausedAt) { return $true }
        }
        catch { continue }
    }
    return $false
}

function Get-SpecrewStopAnswerRoot {
    param([Parameter(Mandatory)][string]$ProjectRoot)
    return Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) '.specrew/review/stop-answer'
}

function Write-SpecrewStopAnswerAuthorization {
    # SPECREW-AUTHORITY-CONTROL: stop-answer
    # Feature 203 T008 step (iii) (FR-006, FR-011; DRIFT-052 item 5): the human's typed stop line - `allow reviewer <host>`,
    # `defer finding <id> to <destination>`, `drop finding <id>`, `fix finding <id>`, or free text at a judgment stop -
    # captured from the typed turn and bound to the stop that was open when they typed it. The next review launch lands it
    # as the campaign's own fact (Invoke-ReviewCampaignStopAnswerLanding) and spends it. A line typed with no stop open
    # binds to nothing and records nothing.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][string]$Response,
        [AllowNull()][string]$HostKind,
        [AllowNull()][string]$SourceEvent,
        [AllowNull()]$Act,
        [AllowNull()][string]$TurnIdentity,
        [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o'))
    )
    $event = ConvertTo-SpecrewHumanAuthoritySourceEvent -SourceEvent $SourceEvent
    $evidenceSource = 'hook-captured-user-prompt'
    if ($null -eq $event) {
        if (([string]$SourceEvent).Trim().ToLowerInvariant() -in @('stop', 'stop-transcript')) { $event = 'Stop'; $evidenceSource = 'hook-captured-from-transcript' }
        else { return $null }
    }
    $pending = Get-SpecrewPendingPauseIdentity -ProjectRoot $ProjectRoot
    if ($null -eq $pending -or [string]::IsNullOrWhiteSpace([string]$pending.run_id) -or [string]::IsNullOrWhiteSpace([string]$pending.stop_kind)) { return $null }
    $text = ([string]$Response).Trim()
    $answer = ''; $finding = ''; $argument = ''
    $shape = Get-SpecrewStopAnswerShape -Text $text
    if ($null -ne $shape) { $answer = [string]$shape.Answer; $finding = [string]$shape.Finding; $argument = [string]$shape.Argument }
    elseif ($null -ne $Act -and [string]$Act.Answer -ceq 'judgment' -and [string]$pending.stop_kind -ceq 'c-judgment') { $answer = 'judgment' }
    if ([string]::IsNullOrWhiteSpace($answer)) { return $null }
    if ($answer -ceq 'defer' -and [string]::IsNullOrWhiteSpace($argument)) { return $null }
    $hash = Get-SpecrewHumanAuthorityHash -Text $text
    $fact = [pscustomobject][ordered]@{
        schema_version = '1.0'; fact_type = 'review-stop-answer'; authority_kind = 'human'; authorized_by = 'unattributed-human'
        answer = $answer; finding = $finding; argument = $argument; verdict_text = $text; response_hash = $hash
        evidence_source = $evidenceSource; source_event = $event; host_kind = [string]$HostKind; turn_identity = [string]$TurnIdentity
        campaign_id = [string]$pending.campaign_id; run_id = [string]$pending.run_id; stop_kind = [string]$pending.stop_kind
        observed_at = $NowUtc; spent_at = $null; authorization_ref = $null
    }
    $directory = Join-Path (Get-SpecrewStopAnswerRoot -ProjectRoot $ProjectRoot) ([string]$pending.run_id)
    [IO.Directory]::CreateDirectory($directory) | Out-Null
    $path = Join-Path $directory ('{0}-{1}.json' -f $answer, $hash.Substring(0, 16))
    # Iteration review round A finding 2 (second defect): the record already stored for this text is returned only when it is
    # this same turn's, unspent (a retried capture of one message). Another turn's record - one refused because a scheduled
    # prompt sent it, one already spent, or another message - is not this line: this turn's line is recorded beside it.
    $readExisting = { param($p) try { Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 8 -ErrorAction Stop } catch { $null } }
    $isThisTurns = { param($e) $null -ne $e -and [string]$e.turn_identity -ceq [string]$TurnIdentity -and [string]::IsNullOrWhiteSpace([string]$e.spent_at) }
    if ([IO.File]::Exists($path)) {
        $existing = & $readExisting $path
        if (& $isThisTurns $existing) { return $existing }
        $turnTag = (Get-SpecrewHumanAuthorityHash -Text $(if ([string]::IsNullOrWhiteSpace($TurnIdentity)) { $NowUtc } else { [string]$TurnIdentity })).Substring(0, 12)
        $path = Join-Path $directory ('{0}-{1}-{2}.json' -f $answer, $hash.Substring(0, 16), $turnTag)
        if ([IO.File]::Exists($path)) {
            $existing = & $readExisting $path
            if (& $isThisTurns $existing) { return $existing }
        }
    }
    $json = $fact | ConvertTo-Json -Depth 8
    if (Get-Command Write-SpecrewFileAtomic -ErrorAction SilentlyContinue) { Write-SpecrewFileAtomic -Path $path -Content $json }
    else { [IO.File]::WriteAllText($path, $json, [Text.UTF8Encoding]::new($false)) }
    try { ($fact | ConvertTo-Json -Compress -Depth 8) | Add-Content -LiteralPath (Join-Path (Get-SpecrewStopAnswerRoot -ProjectRoot $ProjectRoot) 'captures.jsonl') -Encoding UTF8 } catch { $null = $_ }
    return $fact
}

function Set-SpecrewStopAnswerFieldsFromText {
    # Feature 207 round 14 (finding-9b4c3d28f313a987): the capture file is writable, and answer, finding and argument are only
    # a reading of the typed text. The text is what the hash and the sender check cover, so the three are read from it again,
    # by the recognizer the capture used, and the stored ones are never acted on. Text that is no stop line is an answer in
    # the human's own words, which only a judgment stop takes. $false when the record is neither. Run before the sender
    # check, which reads the answer.
    [OutputType([bool])]
    param([Parameter(Mandatory)]$Fact)
    $value = { param($name) if ($Fact.PSObject.Properties[$name]) { [string]$Fact.$name } else { '' } }
    $shape = Get-SpecrewStopAnswerShape -Text (& $value 'verdict_text')
    if ($null -ne $shape) { $answer = [string]$shape.Answer; $finding = [string]$shape.Finding; $argument = [string]$shape.Argument }
    elseif ((& $value 'answer') -ceq 'judgment' -and (& $value 'stop_kind') -ceq 'c-judgment') { $answer = 'judgment'; $finding = ''; $argument = '' }
    else { return $false }
    if ($answer -ceq 'defer' -and [string]::IsNullOrWhiteSpace($argument)) { return $false }
    $Fact | Add-Member -NotePropertyName answer -NotePropertyValue $answer -Force
    $Fact | Add-Member -NotePropertyName finding -NotePropertyValue $finding -Force
    $Fact | Add-Member -NotePropertyName argument -NotePropertyValue $argument -Force
    return $true
}

function Get-SpecrewStopAnswerAuthorizations {
    # The unspent typed stop lines bound to one stop, oldest first, each with its path. A record whose text does not hash to
    # its recorded hash, or that is not the human's, is not authority and is skipped. Given -CampaignId (iteration review
    # round B finding 4), a line bound to another campaign's stop on the same run ID is not returned.
    [CmdletBinding()]
    # -ReadOnly (feature 207 iteration 002 T028): the same lines, by the same checks, for a reader that only looks (the
    # preflight-only sign-off sync): the sender check stores nothing and prints nothing.
    param([Parameter(Mandatory)][string]$ProjectRoot, [Parameter(Mandatory)][string]$RunId, [AllowEmptyString()][string]$CampaignId = '', [switch]$ReadOnly)
    $directory = Join-Path (Get-SpecrewStopAnswerRoot -ProjectRoot $ProjectRoot) $RunId
    if (-not [IO.Directory]::Exists($directory)) { return @() }
    $answers = foreach ($file in [IO.Directory]::EnumerateFiles($directory, '*.json')) {
        $fact = $null
        try { $fact = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 8 -ErrorAction Stop } catch { continue }
        if ($null -eq $fact -or [string]$fact.fact_type -cne 'review-stop-answer' -or [string]$fact.authority_kind -cne 'human') { continue }
        if ([string]$fact.response_hash -cne (Get-SpecrewHumanAuthorityHash -Text ([string]$fact.verdict_text))) { continue }
        if (-not (Set-SpecrewStopAnswerFieldsFromText -Fact $fact)) { continue }
        if ([string]$fact.run_id -cne $RunId) { continue }
        if (-not [string]::IsNullOrWhiteSpace($CampaignId) -and [string]$fact.campaign_id -cne $CampaignId) { continue }
        if (-not [string]::IsNullOrWhiteSpace([string]$fact.spent_at)) { continue }
        # Feature 203 T013 (B5F-066): used only when the human typed it.
        if (-not (Test-SpecrewAuthorizationRecordSender -ProjectRoot $ProjectRoot -Record $fact -Purpose 'stop answer' -ReadOnly:$ReadOnly)) { continue }
        $fact | Add-Member -NotePropertyName path -NotePropertyValue $file -Force
        $fact
    }
    return @($answers | Sort-Object -Property { ConvertTo-SpecrewAuthorityInstant -Value $_.observed_at })
}

function Complete-SpecrewStopAnswerAuthorization {
    # One typed line, one landing: stamped spent with the fact it became, and read back.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$AuthorizationRef, [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o')))
    $fact = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 8 -ErrorAction Stop
    $fact.PSObject.Properties.Remove('path')
    $fact | Add-Member -NotePropertyName spent_at -NotePropertyValue $NowUtc -Force
    $fact | Add-Member -NotePropertyName authorization_ref -NotePropertyValue $AuthorizationRef -Force
    $json = $fact | ConvertTo-Json -Depth 8
    if (Get-Command Write-SpecrewFileAtomic -ErrorAction SilentlyContinue) { Write-SpecrewFileAtomic -Path $Path -Content $json }
    else { [IO.File]::WriteAllText($Path, $json, [Text.UTF8Encoding]::new($false)) }
    $verified = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 8 -ErrorAction Stop
    return (-not [string]::IsNullOrWhiteSpace([string]$verified.spent_at))
}

function Get-SpecrewItemDeferralRoot {
    # Feature 207 E187c: where the human's typed item deferrals are captured (gitignored, as the rest of .specrew/authority/).
    param([Parameter(Mandatory)][string]$ProjectRoot)
    return Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) '.specrew/authority/item-deferrals'
}

function Get-SpecrewIterationCampaignId {
    # The review campaign id an iteration's stops and claims carry: Get-ReviewCampaignIdForIteration's derivation, for the code
    # that reads campaign records without the review modules loaded (the hooks).
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$FeatureId, [Parameter(Mandatory)][string]$IterationNumber)
    $slug = ($FeatureId.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-')
    if ([string]::IsNullOrWhiteSpace($slug)) { $slug = 'review' }
    if ($slug.Length -gt 44) {
        $token = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($FeatureId))).ToLowerInvariant().Substring(0, 12)
        $slug = $slug.Substring(0, 31).TrimEnd('-') + '-' + $token
    }
    return ('cmp-{0}-i{1}' -f $slug, $IterationNumber)
}

function Invoke-SpecrewItemDeferralLanding {
    # Feature 207 E187c: writes the canonical defer entry for each captured item deferral once the human's message can be
    # checked. The prompt hook captures the line before the host writes the message's record, so the sender check cannot
    # run there; the turn end and the next message run this. Per capture: landed before (journaled) - nothing; the message's
    # record not found yet - left for the next run, for up to 30 minutes; otherwise the guarded writer writes the entry or
    # refuses it. A refused capture is set aside (renamed .refused), so no reader can take it for the human's deferral. The
    # human is told either way at their next message. Returns the outcomes; never throws.
    #
    # Feature 207 iteration 003 T027 (FR-108; the reviewer session's ruling of 2026-12-31): THE MESSAGE'S OWN STEP DOES NOT
    # TRY TO LAND THE CAPTURE IT HAS JUST MADE. The host has not written that message, so no record in the conversation file
    # can be it, and the look-up could only cost; worse, in a conversation longer than the tail an older message with the
    # same words could stand in for it, and the line was written before the host had recorded it. -JustCapturedTurnIdentity
    # is the turn identity of that capture (the prompt step gives it; a turn end gives none): it is left waiting here
    # without a look-up, and the turn end lands it. Every other capture is handled as before.
    #
    # Feature 207 iteration 003 T028 (FR-109; the reviewer session's rulings of 2027-01-01): THE LOOK-UP RUNS INSIDE ONE TIME
    # SLICE FOR THE WHOLE LANDING ($script:SpecrewItemDeferralLookupSliceMilliseconds; -LookupSliceMilliseconds is for the
    # tests, which cut a look-up with a slice of zero instead of a clock). A look-up that runs out is not finished: the
    # capture stays exactly as it is, neither landed nor refused, and the 30-minute clause is not reached; the journal gets
    # one row with the outcome 'not-finished', and the human is told once, as a note, that the line is not yet checked.
    # The writer's own check of the sender runs inside the same slice, and a cut there is not a refusal either.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ProjectRoot, [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o')),
        [AllowNull()][AllowEmptyString()][string]$JustCapturedTurnIdentity = '',
        [long]$LookupSliceMilliseconds = $script:SpecrewItemDeferralLookupSliceMilliseconds)
    $outcomes = [System.Collections.Generic.List[object]]::new()
    try {
        $root = [IO.Path]::GetFullPath($ProjectRoot)
        $store = Get-SpecrewItemDeferralRoot -ProjectRoot $root
        if (-not [IO.Directory]::Exists($store)) { return @() }
        $script:SpecrewBoundedLookup = [pscustomobject]@{ Watch = [Diagnostics.Stopwatch]::StartNew(); LimitMs = [long]$LookupSliceMilliseconds; Cuts = 0 }
        $notFinished = {
            # 003 T029 (FR-110): -OwnLookupRanOut says this capture's own look-up ran out of the slice in this run; that is the run the
            # journal counts. With it false the capture was not reached (an earlier capture used the slice): no row, no count.
            param([string]$Name, [string]$File, [string]$Typed, [string]$HostKind, [string]$SessionId, [bool]$OwnLookupRanOut = $true)
            if ($OwnLookupRanOut) {
                (([pscustomobject][ordered]@{ fact = $Name; outcome = 'not-finished'; reason = 'the look-up ran out of its time slice'; decision_id = ''; recorded_at = $NowUtc }) | ConvertTo-Json -Compress) |
                    Add-Content -LiteralPath $journal -Encoding UTF8
                $runsBefore = 0
                if ($ranOut.ContainsKey($Name)) { $runsBefore = [int]$ranOut[$Name] }
                $ranOut[$Name] = $runsBefore + 1
                $setAsideAfter = [int]$script:SpecrewItemDeferralLookupRunsBeforeSetAside
                if (($runsBefore + 1) -ge $setAsideAfter) {
                    $setAsideWhy = ('the check did not finish in {0} hook runs' -f $setAsideAfter)
                    (([pscustomobject][ordered]@{ fact = $Name; outcome = 'refused'; reason = $setAsideWhy; decision_id = ''; recorded_at = $NowUtc }) | ConvertTo-Json -Compress) |
                        Add-Content -LiteralPath $journal -Encoding UTF8
                    try { [IO.File]::Move($File, ($File + '.refused'), $true) } catch { $null = $_ }
                    $null = Write-SpecrewAuthorityNotRecordedReport -ProjectRoot $root -Shape ([pscustomobject]@{ Kind = 'item-deferral'; Retype = $Typed }) -EntryKey ('item-deferral:' + $Name) `
                        -HostKind $HostKind -SessionId $SessionId -Reason 'item-deferral-set-aside' -Typed $Typed -Detail (Get-SpecrewItemDeferralSetAsideLine -Typed $Typed) -NowUtc $NowUtc
                    $outcomes.Add([pscustomobject]@{ fact = $Name; outcome = 'refused'; reason = $setAsideWhy; decision_id = '' }) | Out-Null
                    return
                }
            }
            $null = Write-SpecrewAuthorityNotRecordedReport -ProjectRoot $root -Shape ([pscustomobject]@{ Kind = 'item-deferral'; Retype = $Typed }) -EntryKey ('item-deferral-waiting:' + $Name) `
                -HostKind $HostKind -SessionId $SessionId -Reason 'item-deferral-not-yet-checked' -Typed $Typed -NowUtc $NowUtc
            $outcomes.Add([pscustomobject]@{ fact = $Name; outcome = 'pending'; reason = 'the check did not finish in time' }) | Out-Null
        }
        $journal = Join-Path $store 'landings.jsonl'
        $landed = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $ranOut = [System.Collections.Generic.Dictionary[string, int]]::new([StringComparer]::Ordinal)
        if ([IO.File]::Exists($journal)) {
            foreach ($line in [IO.File]::ReadAllLines($journal)) {
                try { $row = $line | ConvertFrom-Json -ErrorAction Stop; if ([string]$row.outcome -ceq 'landed') { [void]$landed.Add([string]$row.fact) } elseif ([string]$row.outcome -ceq 'not-finished') { $ranOutFact = [string]$row.fact; $ranOutSoFar = 0; if ($ranOut.ContainsKey($ranOutFact)) { $ranOutSoFar = [int]$ranOut[$ranOutFact] }; $ranOut[$ranOutFact] = $ranOutSoFar + 1 } } catch { $null = $_ }
            }
        }
        $now = [DateTimeOffset]::Parse($NowUtc, [Globalization.CultureInfo]::InvariantCulture)
        foreach ($file in @([IO.Directory]::GetFiles($store, '*.json') | Where-Object { $_.EndsWith('.json', [StringComparison]::OrdinalIgnoreCase) } | Sort-Object)) {
            $name = [IO.Path]::GetFileName($file)
            if ($landed.Contains($name)) { continue }
            $fact = $null
            try { $fact = [IO.File]::ReadAllText($file) | ConvertFrom-Json -ErrorAction Stop } catch { $fact = $null }
            $field = { param([string]$Name) if ($null -ne $fact -and $fact.PSObject.Properties[$Name]) { [string]$fact.$Name } else { '' } }
            if (-not [string]::IsNullOrWhiteSpace($JustCapturedTurnIdentity) -and (& $field 'turn_identity') -ceq $JustCapturedTurnIdentity.Trim()) {
                $outcomes.Add([pscustomobject]@{ fact = $name; outcome = 'pending'; reason = 'the message is not recorded yet' }) | Out-Null
                continue
            }
            # 003 T029 (FR-110): the slice was used by an earlier capture of this run, so this one was not reached. It waits, the
            # human is told it is not yet checked, and the run is not counted against it: its own look-up did not run out.
            if ((Get-SpecrewBoundedLookupCuts) -gt 0) {
                & $notFinished $name $file (& $field 'verdict_text') (& $field 'host_kind') (& $field 'session_id') $false
                continue
            }
            $sender = Resolve-SpecrewAuthorizationSender -ProjectRoot $root -TurnIdentity (& $field 'turn_identity') -Purpose 'item deferral' -HostKind (& $field 'host_kind') -NoRecord
            if ([string]$sender.reason -ceq 'lookup-not-finished') {
                & $notFinished $name $file (& $field 'verdict_text') (& $field 'host_kind') (& $field 'session_id')
                continue
            }
            if (-not [bool]$sender.accepted -and [string]$sender.reason -ceq 'turn-not-found') {
                $observed = $null
                # Feature 207 E221: the capture's time is read as an instant. ConvertFrom-Json hands a "Z" time back as a date
                # object; cast to text it has no zone, and parsed again it was read as local time, so east of UTC a capture
                # written this second looked hours old and was refused instead of waiting for the host's record.
                try { $observed = if ($null -ne $fact -and $fact.PSObject.Properties['observed_at']) { ConvertTo-SpecrewAuthorityInstant -Value $fact.observed_at } else { $null } } catch { $observed = $null }
                if ($null -ne $observed -and ($now - $observed).TotalMinutes -lt 30) { $outcomes.Add([pscustomobject]@{ fact = $name; outcome = 'pending'; reason = 'the message is not recorded yet' }) | Out-Null; continue }
            }
            $outcome = 'landed'; $why = ''; $result = $null
            $cutsBeforeWriter = Get-SpecrewBoundedLookupCuts
            try { $result = Write-SpecrewDeferDecisionEntry -ProjectRoot $root -CapturePath $file -NowUtc $NowUtc }
            catch { $outcome = 'refused'; $why = (([string]$_.Exception.Message) -replace '^defer-entry-refused:', '') }
            # 003 T028 (FR-109): the writer checks the sender again. A refusal that came with a cut of that check is not a
            # refusal: the capture stays, and the next run tries again. Told apart by a count of cuts taken before and after
            # the writer runs, not by the writer's reason: its words for a sender it could not accept are the same whether
            # the check was cut or the human did not type the line. A refusal in a run with no cut stays a refusal.
            if ($outcome -ceq 'refused' -and (Get-SpecrewBoundedLookupCuts) -gt $cutsBeforeWriter) {
                & $notFinished $name $file (& $field 'verdict_text') (& $field 'host_kind') (& $field 'session_id')
                continue
            }
            # Feature 207 E211: a ledger another writer held past the writer's tries is not a refusal. The capture stays as it is,
            # unjournaled, for the next landing.
            if ($outcome -ceq 'refused' -and $why -clike 'defer-entry-busy:*') {
                $outcomes.Add([pscustomobject]@{ fact = $name; outcome = 'pending'; reason = 'the decisions ledger is busy' }) | Out-Null
                continue
            }
            $decisionId = if ($null -ne $result) { [string]$result.decision_id } else { '' }
            (([pscustomobject][ordered]@{ fact = $name; outcome = $outcome; reason = $why; decision_id = $decisionId; recorded_at = $NowUtc }) | ConvertTo-Json -Compress) |
                Add-Content -LiteralPath $journal -Encoding UTF8
            $typed = & $field 'verdict_text'
            $kindWord = switch (& $field 'item_kind') { 'task' { 'task' } 'requirement' { 'requirement' } 'hardening' { 'hardening concern' } default { 'item' } }
            if ($outcome -ceq 'landed') {
                $iteration = & $field 'iteration'
                $detail = ("{0} {1} of iteration {2} is deferred to {3}, by decision {4} in .squad/decisions.md." -f $kindWord, (& $field 'item'), $iteration, (& $field 'destination'), $decisionId)
                $iterationDirectory = Join-Path $root ('specs/{0}/iterations/{1}' -f (& $field 'feature'), $iteration)
                if ([IO.File]::Exists((Join-Path $iterationDirectory '.specrew-iteration-seal.json'))) {
                    $detail += (" Iteration {1} is sealed: record the deferral in its records, then run 'specrew reseal --feature {0} --iteration {1}', and note the reason in the drift log." -f (& $field 'feature'), $iteration)
                }
            }
            else {
                try { [IO.File]::Move($file, ($file + '.refused'), $true) } catch { $null = $_ }
                $detail = ("Specrew could not confirm the line ({0}), so nothing was deferred. Nothing you wrote is lost. To defer it, type the line again yourself in the terminal session." -f $why)
            }
            $null = Write-SpecrewAuthorityNotRecordedReport -ProjectRoot $root -Shape ([pscustomobject]@{ Kind = 'item-deferral'; Retype = $typed }) -EntryKey ('item-deferral:' + $name) `
                -HostKind (& $field 'host_kind') -SessionId (& $field 'session_id') -Reason $(if ($outcome -ceq 'landed') { 'item-deferral-recorded' } else { 'item-deferral-refused' }) -Typed $typed -Detail $detail -NowUtc $NowUtc
            $outcomes.Add([pscustomobject]@{ fact = $name; outcome = $outcome; reason = $why; decision_id = $decisionId }) | Out-Null
        }
    }
    catch { $null = $_ }
    finally { $script:SpecrewBoundedLookup = $null }
    return $outcomes.ToArray()
}

function Test-SpecrewDeferLedgerTextHasIgnorableCharacter {
    # Feature 207 E210 (reopened after round 12's unstored lead; the reviewer session's ruling, 18:1x local, 24 Dec): the same
    # rule as Test-SpecrewLedgerTextHasIgnorableCharacter in shared-governance.ps1, which this module cannot load - a Unicode
    # format character (category Cf) or another default-ignorable code point. PowerShell's culture comparison skips them, so
    # ('de' + U+00AD + 'fer') -ceq 'defer' is True. Keep the two patterns identical (review-stop-answers.Tests.ps1 checks both).
    [OutputType([bool])]
    param([AllowNull()][AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return $false }
    return [regex]::IsMatch($Text, '[\p{Cf}\u034F\u115F\u1160\u17B4\u17B5\u180B-\u180F\u3164\uFE00-\uFE0F\uFFA0\uFFF0-\uFFF8]|\uDB40[\uDC00-\uDFFF]|\uD82F[\uDCA0-\uDCA3]|\uD834[\uDD73-\uDD7A]')
}

function Complete-SpecrewDeferLedgerLockRelease {
    # Feature 207 E211 (reopened by round 11, finding-a8fcaa7bca639b53): the release step of the defer writer's decisions.md
    # lock, the same as Complete-SpecrewFileLockRelease in shared-governance.ps1 (which this module cannot load). Windows
    # refuses to delete a file another process holds, so the lock file is removed after closing it, as before. Off Windows
    # unlink ignores the advisory lock, so a later holder could lock a new file while another still holds the old one: there
    # the lock file is never unlinked. Known limit: an older engine still unlinks on release until every writer runs this.
    param(
        [AllowNull()][IO.FileStream]$LockStream,
        [Parameter(Mandatory)][string]$LockPath,
        [bool]$OnWindows = ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT)
    )
    if ($null -ne $LockStream) { $LockStream.Dispose() }
    if ($OnWindows) {
        try { [IO.File]::Delete($LockPath) } catch { $null = $_ }
    }
}

function Write-SpecrewDeferDecisionEntry {
    # SPECREW-AUTHORITY-CONTROL: defer-entry
    # SPECREW-AUTHORITY-CONSUMER: item-deferral
    # Feature 207 E187a (the reviewer session's ruling, 23:08 local, 22 Dec; the user decided the policy points): THE ONE
    # WRITER OF A CANONICAL `Type: defer` ENTRY in .squad/decisions.md, the entry the closure rules read (the Gap Ledger's
    # no-gap rule in validate-governance.ps1). Before it, the human's typed `defer finding <id> to <destination>` landed only
    # as a fact in the gitignored authority store, so the closure rule refused the very deferral the human made, and an agent
    # was left to hand-write an approval record in the human's name.
    # It takes the file of a captured typed line and nothing else: no approver, text, item or destination comes from the
    # caller. It re-reads the capture and writes only when the line is a deferral the human typed: a human fact inside this
    # project's capture store, its text hashing to the recorded hash, the text read again naming the same item and
    # destination, and the sender check accepting its turn. Anything else throws 'defer-entry-refused:<why>' and writes
    # nothing. The same capture written twice adds no second entry (keyed on its Authorization Ref).
    # Feature 207 E187c: the captures it takes are a typed stop line (`defer finding <id> to <destination>`, in the stop's
    # folder) and a typed item deferral (`defer task|requirement|hardening ... to <destination>`, in the item-deferral store).
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][string]$CapturePath,
        [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o'))
    )
    $refuse = { param([string]$Why) throw ('defer-entry-refused:' + $Why) }
    $root = [IO.Path]::GetFullPath($ProjectRoot)
    $capture = [IO.Path]::GetFullPath($CapturePath)
    if (-not [IO.File]::Exists($capture)) { & $refuse 'the captured line does not exist' }
    $fact = $null
    try { $fact = Get-Content -LiteralPath $capture -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 8 -ErrorAction Stop } catch { $fact = $null }
    if ($null -eq $fact) { & $refuse 'the captured line cannot be read' }
    $field = { param([string]$Name) if ($fact.PSObject.Properties[$Name]) { [string]$fact.$Name } else { '' } }
    $factType = & $field 'fact_type'
    if ($factType -cnotin @('review-stop-answer', 'item-deferral') -or (& $field 'authority_kind') -cne 'human') { & $refuse 'not a typed stop line of the human' }
    $text = & $field 'verdict_text'
    $hash = & $field 'response_hash'
    $specsRoot = Join-Path $root 'specs'
    $iterationRelative = $null
    if ($factType -ceq 'review-stop-answer') {
        if ((& $field 'answer') -cne 'defer') { & $refuse 'the typed line is not a deferral' }
        # Only a capture in this project's own store, in its stop's folder. Compared ordinally on every volume: a spelling that
        # differs only in case is refused, the safe direction for a writer of authority (this module cannot reach the
        # path-identity primitive).
        $runId = & $field 'run_id'
        if ([string]::IsNullOrWhiteSpace($runId) -or $runId -match '[\\/]' -or $runId -match '^\.+$') { & $refuse 'the captured line names no stop' }
        $expected = [IO.Path]::GetFullPath((Join-Path (Join-Path (Get-SpecrewStopAnswerRoot -ProjectRoot $root) $runId) ([IO.Path]::GetFileName($capture))))
        if (-not [string]::Equals($expected, $capture, [StringComparison]::Ordinal)) { & $refuse 'the captured line is not in this project''s capture store' }
        if ($hash -cne (Get-SpecrewHumanAuthorityHash -Text $text)) { & $refuse 'the captured text does not match its recorded hash' }
        $shape = Get-SpecrewStopAnswerShape -Text $text
        if ($null -eq $shape -or [string]$shape.Answer -cne 'defer' -or -not [string]::Equals([string]$shape.Finding, [string](& $field 'finding'), [StringComparison]::Ordinal) -or
            [string]::IsNullOrWhiteSpace([string]$shape.Argument) -or [string]$shape.Argument -cne (& $field 'argument')) {
            & $refuse 'the captured text does not name the recorded finding and destination'
        }
        if (-not (Test-SpecrewAuthorizationRecordSender -ProjectRoot $root -Record $fact -Purpose 'stop answer' -ReadOnly)) { & $refuse 'the human did not type this line' }
        # The iteration is the one the stop's campaign was opened for (Get-ReviewCampaignIdForIteration's derivation, read back).
        $campaignId = & $field 'campaign_id'
        if ([IO.Directory]::Exists($specsRoot)) {
            foreach ($featureDirectory in [IO.Directory]::EnumerateDirectories($specsRoot)) {
                $feature = [IO.Path]::GetFileName($featureDirectory)
                $iterationsRoot = Join-Path $featureDirectory 'iterations'
                if (-not [IO.Directory]::Exists($iterationsRoot)) { continue }
                foreach ($iterationDirectory in [IO.Directory]::EnumerateDirectories($iterationsRoot)) {
                    $iteration = [IO.Path]::GetFileName($iterationDirectory)
                    if ($iteration -match '^\d{3,}$' -and (Get-SpecrewIterationCampaignId -FeatureId $feature -IterationNumber $iteration) -ceq $campaignId) { $iterationRelative = 'specs\{0}\iterations\{1}' -f $feature, $iteration }
                }
            }
        }
        if ($null -eq $iterationRelative) { & $refuse ("no iteration of this project belongs to the stop's campaign '{0}'" -f $campaignId) }
        $itemKind = 'finding'
        $item = [string]$shape.Finding
        $destination = [string]$shape.Argument
        $authorizationRef = 'typed-stop-answer:' + $hash.Substring(0, 32)
        $title = 'Deferred finding {0} to {1} (typed at the review stop)' -f $item, $destination
        $rationale = 'the human typed this deferral at the review stop; Specrew wrote this entry from the captured line.'
    }
    else {
        $expected = [IO.Path]::GetFullPath((Join-Path (Get-SpecrewItemDeferralRoot -ProjectRoot $root) ([IO.Path]::GetFileName($capture))))
        if (-not [string]::Equals($expected, $capture, [StringComparison]::Ordinal)) { & $refuse 'the captured line is not in this project''s capture store' }
        if ($hash -cne (Get-SpecrewHumanAuthorityHash -Text $text)) { & $refuse 'the captured text does not match its recorded hash' }
        $itemKind = & $field 'item_kind'
        $item = & $field 'item'
        $destination = & $field 'destination'
        $shape = Get-SpecrewItemDeferralShape -Text $text
        $named = $false
        if ($null -ne $shape -and [string]$shape.ItemKind -ceq $itemKind -and -not [string]::IsNullOrWhiteSpace($item) -and -not [string]::IsNullOrWhiteSpace($destination)) {
            if ($itemKind -ceq 'hardening') {
                # The concern as its row names it, then ' to ', then the destination as typed.
                $rest = [string]$shape.Rest
                $named = ($rest.Length -gt $item.Length + 4 -and $rest.Substring(0, $item.Length).Equals($item, [StringComparison]::OrdinalIgnoreCase) -and
                    $rest.Substring($item.Length) -ceq (' to ' + $destination))
            }
            else { $named = ([string]$shape.Item -ceq $item -and [string]$shape.Destination -ceq $destination) }
        }
        if (-not $named) { & $refuse 'the captured text does not name the recorded item and destination' }
        if (-not (Test-SpecrewAuthorizationRecordSender -ProjectRoot $root -Record $fact -Purpose 'item deferral' -ReadOnly)) { & $refuse 'the human did not type this line' }
        $feature = & $field 'feature'
        $iteration = & $field 'iteration'
        if ($feature -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$' -or $iteration -notmatch '^\d{3,}$' -or
            -not [IO.Directory]::Exists((Join-Path $specsRoot ('{0}/iterations/{1}' -f $feature, $iteration)))) {
            & $refuse ("the captured line names no iteration of this project ('{0}', '{1}')" -f $feature, $iteration)
        }
        $iterationRelative = 'specs\{0}\iterations\{1}' -f $feature, $iteration
        # Feature 207 E212: this occurrence's identity, computed here from the capture's own fields, never taken from it.
        $hash = Get-SpecrewItemDeferralOccurrence -Feature $feature -Iteration $iteration -ItemKind $itemKind -Item $item -TurnIdentity (& $field 'turn_identity') -ResponseHash (& $field 'response_hash')
        $authorizationRef = 'typed-item-deferral:' + $hash.Substring(0, 32)
        $title = 'Deferred {0} {1} to {2} (typed by the human)' -f $itemKind, $item, $destination
        $rationale = 'the human typed this deferral; Specrew wrote this entry from the captured line.'
        # Feature 207 iteration 002 T030 (FR-080): a requirement deferred with its tasks done. The entry says so, so that it
        # and the plan's done tasks read together: what is deferred is a gap, not open work.
        if ($itemKind -ceq 'requirement' -and (& $field 'item_state') -ceq 'tasks-done') {
            $rationale = ('the human typed this deferral when every task that traces {0} was done, so what is deferred is a gap in the requirement and not open work; Specrew wrote this entry from the captured line.' -f $item)
        }
    }
    # Feature 207 E210 (reopened after round 12): no value with a character a reader may not see, as every ledger writer refuses.
    if ((Test-SpecrewDeferLedgerTextHasIgnorableCharacter -Text $item) -or (Test-SpecrewDeferLedgerTextHasIgnorableCharacter -Text $destination) -or
        (Test-SpecrewDeferLedgerTextHasIgnorableCharacter -Text $text)) {
        & $refuse 'the typed line holds an invisible formatting character, which reads as a different word to different readers; type the deferral again without it'
    }

    $ledgerDirectory = Join-Path $root '.squad'
    $ledgerPath = Join-Path $ledgerDirectory 'decisions.md'
    $decisionId = ('defer-{0}-{1}-{2}' -f $itemKind, (($item.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-')), $hash.Substring(0, 8))
    # Feature 207 E211: the read, the duplicate check and the replace run under decisions.md.lock, the lock every other ledger
    # writer takes (Invoke-WithFileLock in shared-governance.ps1, which this module cannot load: the same protocol here - an
    # exclusive open of '<ledger>.lock', 50 tries 100 ms apart, released by Complete-SpecrewDeferLedgerLockRelease, which removes
    # the lock file only on Windows: 207 E211 reopened by round 11). Without it, two writers each
    # replaced the file from their own read and the last replace dropped the other's entry. A ledger still locked after the
    # tries throws 'defer-entry-busy:', which is not a refusal: the capture is left for the next landing.
    [IO.Directory]::CreateDirectory($ledgerDirectory) | Out-Null
    $lockPath = $ledgerPath + '.lock'
    $lockStream = $null
    for ($attempt = 0; $attempt -lt 50 -and $null -eq $lockStream; $attempt++) {
        try { $lockStream = [IO.File]::Open($lockPath, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None) }
        catch [System.IO.IOException] { Start-Sleep -Milliseconds 100 }
    }
    if ($null -eq $lockStream) { throw 'defer-entry-busy:the decisions ledger stayed locked by another writer; the deferral is left for the next landing' }
    try {
        $existing = if ([IO.File]::Exists($ledgerPath)) { [IO.File]::ReadAllText($ledgerPath) } else { '' }
        if ($existing -match ('(?m)^- \*\*Authorization Ref\*\*: ' + [regex]::Escape($authorizationRef) + '\s*$')) {
            return [pscustomobject]@{ written = $false; decision_id = $decisionId; path = $ledgerPath; authorization_ref = $authorizationRef }
        }
        $recordedAt = ([DateTimeOffset]::Parse($NowUtc, [Globalization.CultureInfo]::InvariantCulture)).UtcDateTime.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)
        $relativeCapture = [IO.Path]::GetRelativePath($root, $capture) -replace '\\', '/'
        $newline = if ($existing.Contains("`r`n")) { "`r`n" } else { "`n" }
        $entry = @(
            ('## {0} {1} {2}' -f $recordedAt, [char]0x2014, $title)
            ''
            "- **Decision ID**: $decisionId"
            '- **Type**: defer'
            ('- **Affected Requirement**: {0}' -f $(if ($itemKind -ceq 'requirement') { $item } else { '(none)' }))
            "- **Affected Iteration**: $iterationRelative"
            '- **Approving Human**: the human, by typed line'
            "- **Recorded At**: $recordedAt"
            "- **Next Action**: deferred to $destination"
            "- **Rationale**: $rationale"
            "- **Deferred Item**: $itemKind $item"
            "- **Destination**: $destination"
            "- **Authorization Ref**: $authorizationRef"
            "- **Authorization Fact**: $relativeCapture"
            '- **Authorization Text**:'
            ('> ' + $text)
        ) -join $newline
        $content = if ([string]::IsNullOrWhiteSpace($existing)) { '# Decisions Ledger' + $newline } else { $existing.TrimEnd() + $newline }
        $content += $newline + $entry + $newline
        [IO.Directory]::CreateDirectory($ledgerDirectory) | Out-Null
        $temporary = $ledgerPath + '.' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.tmp'
        [IO.File]::WriteAllText($temporary, $content, [Text.UTF8Encoding]::new($false))
        [IO.File]::Move($temporary, $ledgerPath, $true)
        return [pscustomobject]@{ written = $true; decision_id = $decisionId; path = $ledgerPath; authorization_ref = $authorizationRef }
    }
    finally {
        Complete-SpecrewDeferLedgerLockRelease -LockStream $lockStream -LockPath $lockPath
    }
}

function Test-SpecrewPauseDecisionPhrase {
    # W62 / round-20 finding (DRIFT-199-I001-131): EVERY PAUSE CHOICE CARRIES THE HUMAN.
    #
    # Choices 2 and 3 were exempt from the captured-approval gate because they spend no round - but
    # stopping here passes `AuthorizedBy='human'` into the landing, writes an identity-bound human
    # disposition, and can COMPLETE SIGN-OFF. So an agent invoking `--pause-choice 2` manufactured
    # the human authorization for the most consequential act in the lifecycle: the W44 hole, one
    # door down, on the door that matters most. These are the two typed decisions the W49 menu
    # already shows the human; now they are authority, captured like every other.
    #
    # Same conservative shape as the round-approval recognizer: the decision lives on its own line,
    # a closed tail admits instructions but not prose, and questions, deferrals, reversals, mentions
    # and machinery envelopes are not acts.
    [OutputType([pscustomobject])]
    param([AllowNull()][AllowEmptyString()][string]$Text)

    $r = [pscustomobject]@{ Matched = $false; Choice = $null; Phrase = $null }
    if ([string]::IsNullOrWhiteSpace($Text)) { return $r }
    $trimmed = $Text.Trim()
    if ($trimmed -match '(?is)^\s*<(?:hook_prompt\b|task-notification\b|turn_aborted\b|system-reminder\b|environment_context\b|command-name\b|local-command\b|bash-stdout\b)') { return $r }
    $lower = (Get-SpecrewAuthorityApprovalLine -Text $trimmed).ToLowerInvariant()
    if ([string]::IsNullOrWhiteSpace($lower) -or $lower.EndsWith('?')) { return $r }

    $shapes = @(
        @{ Choice = 'stop-here'; Pattern = '^\s*(?:(?:yes|confirmed)\s*[,;:\-]\s*)?(?:(?:i|we)\s+)?(?:want\s+to\s+|would\s+like\s+to\s+)?stop\s+(?:the\s+)?review\s+here\b' }
        @{ Choice = 'abandon'; Pattern = '^\s*(?:(?:yes|confirmed)\s*[,;:\-]\s*)?(?:(?:i|we)\s+)?(?:want\s+to\s+|would\s+like\s+to\s+)?abandon\s+(?:this\s+)?review\s+campaign\b' }
    )
    foreach ($shape in $shapes) {
        $anchor = [regex]::Match($lower, [string]$shape.Pattern)
        if (-not $anchor.Success) { continue }
        if (Test-SpecrewAuthorityMessageContinues -Text $trimmed) { $r | Add-Member -NotePropertyName 'Reason' -NotePropertyValue 'multi-line-refused' -Force; return $r }
        $tail = $lower.Substring($anchor.Length)
        if (-not ([string]::IsNullOrWhiteSpace($tail) -or $tail -match '^\s*[-,.;:]')) { return $r }
        if (Test-SpecrewConditionalDeferralClause -Text $tail) { return $r }
        if ($lower -match '^\s*(?:do\s*not|never|not\s+yet|hold\s+off|wait)\b') { return $r }
        if ($tail -match "\b(?:do\s*not|don''t|dont|never|not\s+yet|no\s+longer|cancel|withdraw|revoke|rescind|retract|hold\s+off|stand\s+down|abort|scratch\s+that|never\s+mind|nevermind|actually\s+(?:stop|no|not)|disregard|ignore\s+that)\b") { return $r }
        $r.Matched = $true; $r.Choice = [string]$shape.Choice; $r.Phrase = $trimmed
        return $r
    }
    return $r
}

function Write-SpecrewPauseDecisionAuthorization {
    # SPECREW-AUTHORITY-CONTROL: pause-decision
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][string]$Response,
        [AllowNull()][string]$HostKind,
        [AllowNull()][string]$SourceEvent,
        # Feature 203 T012 (FR-024, FR-041): the typed turn of the `stop the review here` line. The typed-act sink passes it to
        # every writer that declares it.
        [AllowNull()][AllowEmptyString()][string]$TurnIdentity = '',
        [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o'))
    )
    $event = ConvertTo-SpecrewHumanAuthoritySourceEvent -SourceEvent $SourceEvent
    $evidenceSource = 'hook-captured-user-prompt'
    if ($null -eq $event) {
        if (([string]$SourceEvent).Trim().ToLowerInvariant() -in @('stop', 'stop-transcript')) { $event = 'Stop'; $evidenceSource = 'hook-captured-from-transcript' }
        else { return $null }
    }
    $recognized = Test-SpecrewPauseDecisionPhrase -Text $Response
    if (-not [bool]$recognized.Matched) { return $null }
    # Round-21 finding (DRIFT-199-I001-132): A DECISION ANSWERS ONE PAUSE.
    #
    # The first cut recorded only the choice, so a phrase typed in an unrelated conversation - or
    # against a campaign closed weeks ago - became a standing project-wide capability an agent could
    # apply to whatever pause happened to be current. The capture now binds to the pause that was
    # PENDING when the human typed, and a decision bound to nothing answers nothing.
    $pending = Get-SpecrewPendingPauseIdentity -ProjectRoot $ProjectRoot
    $root = Get-SpecrewPauseDecisionRoot -ProjectRoot $ProjectRoot
    [IO.Directory]::CreateDirectory($root) | Out-Null
    $path = Join-Path $root (([string]$recognized.Choice) + '.json')
    $fact = [pscustomobject][ordered]@{
        schema_version = '1.0'; fact_type = 'review-pause-decision'; authority_kind = 'human'
        authorized_by = 'unattributed-human'; choice = [string]$recognized.Choice
        verdict_text = [string]$recognized.Phrase
        response_hash = Get-SpecrewHumanAuthorityHash -Text ([string]$recognized.Phrase)
        evidence_source = $evidenceSource; source_event = $event; host_kind = [string]$HostKind
        campaign_id = $(if ($null -ne $pending) { [string]$pending.campaign_id } else { '' })
        run_id = $(if ($null -ne $pending) { [string]$pending.run_id } else { '' })
        target_digest = $(if ($null -ne $pending) { [string]$pending.target_digest } else { '' })
        turn_identity = $(if ([string]::IsNullOrWhiteSpace($TurnIdentity)) { '' } else { $TurnIdentity.Trim() })
        observed_at = $NowUtc; spent_at = $null; authorization_ref = $null
    }
    if ([IO.File]::Exists($path)) {
        $existing = $null
        try { $existing = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 8 -ErrorAction Stop } catch { $existing = $null }
        # Same act = same phrase AND same pause. Round-21: without the second half, a phrase typed
        # once while nothing was pending was returned forever - so the human re-typing it against a
        # REAL pause got their old unbound record back and the decision could never bind.
        if ($null -ne $existing -and $existing.PSObject.Properties['spent_at'] -and
            [string]::IsNullOrWhiteSpace([string]$existing.spent_at) -and
            [string]$existing.response_hash -ceq [string]$fact.response_hash -and
            [string]$(if ($existing.PSObject.Properties['run_id']) { $existing.run_id } else { '' }) -ceq [string]$fact.run_id -and
            -not (Test-SpecrewTypedActReplacesRecord -Existing $existing -Fact $fact)) { return $existing }
    }
    $json = $fact | ConvertTo-Json -Depth 8
    if (Get-Command Write-SpecrewFileAtomic -ErrorAction SilentlyContinue) { Write-SpecrewFileAtomic -Path $path -Content $json }
    else { [IO.File]::WriteAllText($path, $json, [Text.UTF8Encoding]::new($false)) }
    try { ($fact | ConvertTo-Json -Compress -Depth 8) | Add-Content -LiteralPath (Join-Path $root 'captures.jsonl') -Encoding UTF8 } catch { $null = $_ }
    return $fact
}

function Get-SpecrewPauseDecisionAuthorization {
    # The unspent captured decision for ONE choice, or $null. A decision for stopping here never
    # authorizes abandoning the campaign: they are different acts with different consequences.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][ValidateSet('stop-here', 'abandon')][string]$Choice,
        # Round-21 (DRIFT-199-I001-132): the run this decision must answer. A decision bound to a
        # different round - or to no pause at all - is not authority for THIS one. Omitted only by
        # readers that are reporting rather than authorizing.
        [AllowNull()][string]$RunId
    )
    $path = Join-Path (Get-SpecrewPauseDecisionRoot -ProjectRoot $ProjectRoot) ($Choice + '.json')
    if (-not [IO.File]::Exists($path)) { return $null }
    $item = Get-Item -LiteralPath $path -ErrorAction SilentlyContinue
    if ($null -eq $item -or $item.Length -le 0 -or $item.Length -gt 65536) { return $null }
    $fact = $null
    try { $fact = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 8 -ErrorAction Stop } catch { return $null }
    foreach ($name in @('schema_version', 'fact_type', 'authority_kind', 'choice', 'verdict_text', 'response_hash', 'observed_at')) {
        $property = $fact.PSObject.Properties[$name]
        if (-not $property -or [string]::IsNullOrWhiteSpace([string]$property.Value)) { return $null }
    }
    if ([string]$fact.fact_type -cne 'review-pause-decision' -or [string]$fact.authority_kind -cne 'human') { return $null }
    if ([string]$fact.choice -cne $Choice) { return $null }
    if ([string]$fact.response_hash -cne (Get-SpecrewHumanAuthorityHash -Text ([string]$fact.verdict_text))) { return $null }
    $recognized = Test-SpecrewPauseDecisionPhrase -Text ([string]$fact.verdict_text)
    if (-not [bool]$recognized.Matched -or [string]$recognized.Choice -cne $Choice) { return $null }
    if ($fact.PSObject.Properties['spent_at'] -and -not [string]::IsNullOrWhiteSpace([string]$fact.spent_at)) { return $null }
    if (-not [string]::IsNullOrWhiteSpace($RunId)) {
        $boundRun = if ($fact.PSObject.Properties['run_id']) { [string]$fact.run_id } else { '' }
        # Unbound (typed when no pause was pending) or bound elsewhere: not authority for this round.
        if ([string]::IsNullOrWhiteSpace($boundRun) -or $boundRun -cne $RunId) { return $null }
    }
    # Feature 203 T013 (B5F-066): used only when the human typed it.
    if (-not (Test-SpecrewAuthorizationRecordSender -ProjectRoot $ProjectRoot -Record $fact -Purpose 'decision to stop the review')) { return $null }
    return $fact
}

function Complete-SpecrewPauseDecisionAuthorization {
    # One decision, one landing - stamped spent with the reference it became, read back like every
    # other consumption in this store.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][ValidateSet('stop-here', 'abandon')][string]$Choice,
        [Parameter(Mandatory)][string]$AuthorizationRef,
        [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o'))
    )
    $path = Join-Path (Get-SpecrewPauseDecisionRoot -ProjectRoot $ProjectRoot) ($Choice + '.json')
    if (-not [IO.File]::Exists($path)) { return [pscustomobject]@{ consumed = $false; fact = $null; reason = 'no-pending-decision' } }
    $fact = $null
    try { $fact = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 8 -ErrorAction Stop }
    catch { return [pscustomobject]@{ consumed = $false; fact = $null; reason = 'pending-decision-unreadable' } }
    if ($null -eq $fact) { return [pscustomobject]@{ consumed = $false; fact = $null; reason = 'pending-decision-empty' } }
    $fact | Add-Member -NotePropertyName 'spent_at' -NotePropertyValue $NowUtc -Force
    $fact | Add-Member -NotePropertyName 'authorization_ref' -NotePropertyValue ([string]$AuthorizationRef) -Force
    $json = $fact | ConvertTo-Json -Depth 8
    try {
        if (Get-Command Write-SpecrewFileAtomic -ErrorAction SilentlyContinue) { Write-SpecrewFileAtomic -Path $path -Content $json }
        else { [IO.File]::WriteAllText($path, $json, [Text.UTF8Encoding]::new($false)) }
    }
    catch { return [pscustomobject]@{ consumed = $false; fact = $null; reason = ('write-failed:' + $_.Exception.Message) } }
    $verified = $null
    try { $verified = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 8 -ErrorAction Stop }
    catch { return [pscustomobject]@{ consumed = $false; fact = $null; reason = 'readback-failed' } }
    if ($null -eq $verified -or [string]::IsNullOrWhiteSpace([string]$verified.spent_at)) {
        return [pscustomobject]@{ consumed = $false; fact = $null; reason = 'stamp-not-durable' }
    }
    return [pscustomobject]@{ consumed = $true; fact = $verified; reason = 'consumed' }
}

function Test-SpecrewApprovalWithdrawalPhrase {
    # W57 / round-16 finding (DRIFT-199-I001-126): the CLI's undelivered-round refusal tells the
    # human they may "withdraw the approval (say so, and nothing further runs)" - and nothing
    # implemented it, so the next invocation loaded the same unspent capture and invoked another
    # reviewer. A promise made in a refusal is a contract; this is the recognizer that keeps it.
    #
    # Same conservative shape as every recognizer here - leading-anchored, so a mention or a
    # question is not an act - but the floor cuts the OTHER way for a withdrawal: it REMOVES
    # authority, so a false positive costs a retype while a false negative runs a review the human
    # said to stop. Hence the deliberately generous verb set and no closed-tail requirement.
    [OutputType([pscustomobject])]
    param([AllowNull()][AllowEmptyString()][string]$Text)
    $r = [pscustomobject]@{ Matched = $false; Phrase = $null }
    if ([string]::IsNullOrWhiteSpace($Text)) { return $r }
    $trimmed = $Text.Trim()
    if ($trimmed -match '(?is)^\s*<(?:hook_prompt\b|task-notification\b|turn_aborted\b|system-reminder\b|environment_context\b|command-name\b|local-command\b|bash-stdout\b)') { return $r }
    $lower = (Get-SpecrewAuthorityApprovalLine -Text $trimmed).ToLowerInvariant()
    if ([string]::IsNullOrWhiteSpace($lower) -or $lower.EndsWith('?')) { return $r }
    if ($lower -notmatch '^\s*(?:(?:i|we)\s+)?(?:want\s+to\s+|would\s+like\s+to\s+)?(?:withdraw|revoke|rescind|retract|cancel)\b') { return $r }
    if ($lower -notmatch '\b(approval|approve[d]?|round|authorization|authorisation)\b') { return $r }
    # PRED-BETA4-022's one-line rule is NOT applied here, on purpose: it bounds what MINTS. A withdrawal
    # removes authority, and this recognizer's floor cuts the other way - a false negative runs a review
    # the human said to stop - so a withdrawal typed above a block of notes still withdraws.
    $r.Matched = $true; $r.Phrase = $trimmed
    return $r
}

# ===================================================================================================
# W50 (2026-08-23, maintainer ruling): THE ALLOWANCE METERS ATTEMPTS; THE HUMAN AUTHORIZES DELIVERIES.
#
# A captured `approved for review round` is an ENTITLEMENT to one DELIVERED review, and it survives
# system failure:
#   - failure BEFORE invocation (crash, unresolvable feature, no slot): nothing is consumed - not the
#     capture, not a slot.
#   - INVOKED but NOT DELIVERED (infrastructure failure; a partial that examined nothing due to a
#     harness fault): the token cost is recorded as spent-without-delivery - the cost is real and must
#     stay visible - but the entitlement stands, and the system gets ONE bounded automatic retry
#     (different host or more time, its choice, recorded) before it may ask the human anything.
#   - DELIVERED (complete; or a partial the human explicitly accepts): the entitlement is consumed.
#     Only here.
#
# The bound matters: unlimited retry on "failure" is a token-burn hole. One automatic retry, then a
# plain-language ask naming what failed, what it cost, and what is requested - never a re-approval of
# the same decision.
# ===================================================================================================

# ===================================================================================================
# ALLOWANCE RESET IS AN AUTHORITY ACT (W50 rider): it replenishes spend authority, so a bare agent
# invocation is the W44 gap one door down. Same capture pattern: the human types
# `approved for allowance reset`; the hooks capture it; the agent runs the command carrying it.
# A human at their own terminal stays self-evident.
# ===================================================================================================

function Get-SpecrewAllowanceResetRoot {
    param([Parameter(Mandatory)][string]$ProjectRoot)
    return Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) '.specrew/review/allowance-reset'
}

function Test-SpecrewAllowanceResetPhrase {
    [OutputType([pscustomobject])]
    param([AllowNull()][AllowEmptyString()][string]$Text)
    $r = [pscustomobject]@{ Matched = $false; Phrase = $null }
    if ([string]::IsNullOrWhiteSpace($Text)) { return $r }
    $trimmed = $Text.Trim()
    if ($trimmed -match '(?is)^\s*<(?:hook_prompt\b|task-notification\b|turn_aborted\b|system-reminder\b|environment_context\b|command-name\b|local-command\b|bash-stdout\b)') { return $r }
    # W56 (DRIFT-199-I001-125): the approval's own line - the reviewer named this sibling site by
    # line number, and rule 6 requires the same treatment in every copy of the rule.
    $lower = (Get-SpecrewAuthorityApprovalLine -Text $trimmed).ToLowerInvariant()
    if ([string]::IsNullOrWhiteSpace($lower)) { return $r }
    if ($lower.EndsWith('?')) { return $r }
    $anchor = [regex]::Match($lower, '^\s*(?:(?:yes|confirmed)\s*[,;:\-]\s*)?(?:(?:i|we)\s+)?approv(?:e|ed)\s+(?:for\s+)?(?:an\s+|the\s+)?allowance\s+reset\b')
    if (-not $anchor.Success) { return $r }
    if (Test-SpecrewAuthorityMessageContinues -Text $trimmed) { $r | Add-Member -NotePropertyName 'Reason' -NotePropertyValue 'multi-line-refused' -Force; return $r }
    $tail = $lower.Substring($anchor.Length)
    if (-not ([string]::IsNullOrWhiteSpace($tail) -or $tail -match '^\s*[-,.;:]')) { return $r }
    # Round-14 finding (DRIFT-199-I001-123): the whole TAIL, not element zero of a delimiter split -
    # which is empty by construction - or "approved for allowance reset, after we verify the
    # failures" replenishes spend authority before the stated condition holds.
    if (Test-SpecrewConditionalDeferralClause -Text $tail) { return $r }
    if ($lower -match '^\s*(?:do\s*not|never|not\s+yet|hold\s+off|wait|stop)\b') { return $r }
    # Round-16 (DRIFT-199-I001-126): a reversal AFTER the anchor is the same refusal as one before it.
    if ($tail -match '\b(?:do\s*not|don''t|dont|never|not\s+yet|no\s+longer|cancel|withdraw|revoke|rescind|retract|hold\s+off|stand\s+down|stop|abort|scratch\s+that|never\s+mind|nevermind|actually\s+(?:stop|no|not)|disregard|ignore\s+that)\b') { return $r }
    $r.Matched = $true; $r.Phrase = $trimmed
    return $r
}

# Co-review round 12 (T004, finding 2): the round slot's rule, for the reset's slot. The capture and the consumption each
# read pending-allowance-reset.json, decide, and write it back; unserialized, a consumption that read reset A wrote its
# spent A over a newer B the prompt hook had just saved, and B's turn was already reserved, so nothing restored it.
$script:SpecrewAllowanceResetSlotLockDepth = 0

function Invoke-SpecrewAllowanceResetSlotLocked {
    # Runs Body holding the reset slot's lock file open exclusively; throws 'allowance-reset-slot-busy' when it cannot take it.
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][scriptblock]$Body,
        [int]$TimeoutSeconds = 15
    )
    if ($script:SpecrewAllowanceResetSlotLockDepth -gt 0) { return (& $Body) }
    $root = Get-SpecrewAllowanceResetRoot -ProjectRoot $ProjectRoot
    [IO.Directory]::CreateDirectory($root) | Out-Null
    $lockPath = Join-Path $root 'pending-allowance-reset.lock'
    $stream = $null
    $deadline = [DateTimeOffset]::UtcNow.AddSeconds($TimeoutSeconds)
    do {
        try { $stream = [IO.File]::Open($lockPath, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None) }
        catch {
            if ([DateTimeOffset]::UtcNow -ge $deadline) { throw 'allowance-reset-slot-busy' }
            Start-Sleep -Milliseconds 25
        }
    } until ($null -ne $stream)
    $script:SpecrewAllowanceResetSlotLockDepth++
    try { return (& $Body) }
    finally {
        $script:SpecrewAllowanceResetSlotLockDepth--
        $stream.Dispose()
    }
}

function Resolve-SpecrewActiveReviewCampaignId {
    # Feature 203 T012 (FR-041): the review campaign of the active iteration (start-context session_state), through the
    # review engine's one derivation (Get-ReviewCampaignIdForIteration), loaded the way the budget snapshot loads it when
    # the caller has not. '' when the session names no feature or iteration, or no engine can be loaded.
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$ProjectRoot)
    try {
        $contextPath = Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) '.specrew/start-context.json'
        if (-not (Test-Path -LiteralPath $contextPath -PathType Leaf)) { return '' }
        $context = Get-Content -LiteralPath $contextPath -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 16 -ErrorAction Stop
        $session = if ($context.PSObject.Properties['session_state']) { $context.session_state } else { $null }
        if ($null -eq $session) { return '' }
        $feature = if ($session.PSObject.Properties['feature_ref']) { [string]$session.feature_ref } else { '' }
        $iteration = if ($session.PSObject.Properties['iteration_number']) { ([string]$session.iteration_number).Trim() } else { '' }
        if ([string]::IsNullOrWhiteSpace($feature) -or $iteration -notmatch '^\d+$') { return '' }
        if (-not (Get-Command Get-ReviewCampaignIdForIteration -ErrorAction SilentlyContinue) -and (Get-Command Get-SpecrewReviewEngineLoadPath -ErrorAction SilentlyContinue)) {
            $engine = Get-SpecrewReviewEngineLoadPath -ProjectRoot $ProjectRoot
            if (-not [string]::IsNullOrWhiteSpace([string]$engine)) { . $engine }
        }
        if (-not (Get-Command Get-ReviewCampaignIdForIteration -ErrorAction SilentlyContinue)) { return '' }
        return [string](Get-ReviewCampaignIdForIteration -FeatureId (Split-Path -Leaf $feature.Trim()) -IterationNumber ('{0:000}' -f [int]$iteration))
    }
    catch { return '' }
}

function Write-SpecrewAllowanceResetAuthorization {
    # SPECREW-AUTHORITY-CONTROL: allowance-reset
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][string]$Response,
        [AllowNull()][string]$HostKind,
        [AllowNull()][string]$SourceEvent,
        # 203 T004 (FR-021): the typed act's identity; a different message supersedes an unspent reset, never folds.
        [AllowNull()][string]$TurnIdentity,
        [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o'))
    )
    # Co-review round 12: under the reset slot's lock (a busy slot throws, and the router reports the reset as not recorded).
    if ($script:SpecrewAllowanceResetSlotLockDepth -lt 1) {
        $bound = $PSBoundParameters
        return (Invoke-SpecrewAllowanceResetSlotLocked -ProjectRoot $ProjectRoot -Body { Write-SpecrewAllowanceResetAuthorization @bound })
    }
    $event = ConvertTo-SpecrewHumanAuthoritySourceEvent -SourceEvent $SourceEvent
    $evidenceSource = 'hook-captured-user-prompt'
    if ($null -eq $event) {
        if (([string]$SourceEvent).Trim().ToLowerInvariant() -in @('stop', 'stop-transcript')) { $event = 'Stop'; $evidenceSource = 'hook-captured-from-transcript' }
        else { return $null }
    }
    $recognized = Test-SpecrewAllowanceResetPhrase -Text $Response
    if (-not [bool]$recognized.Matched) { return $null }
    $root = Get-SpecrewAllowanceResetRoot -ProjectRoot $ProjectRoot
    [IO.Directory]::CreateDirectory($root) | Out-Null
    $path = Join-Path $root 'pending-allowance-reset.json'
    $fact = [pscustomobject][ordered]@{
        schema_version = '1.0'; fact_type = 'allowance-reset-approval'; authority_kind = 'human'
        authorized_by = 'unattributed-human'; verdict_text = [string]$recognized.Phrase
        response_hash = Get-SpecrewHumanAuthorityHash -Text ([string]$recognized.Phrase)
        evidence_source = $evidenceSource; source_event = $event; host_kind = [string]$HostKind
        observed_at = $NowUtc; spent_at = $null; turn_identity = [string]$TurnIdentity
        # Feature 203 T012 (FR-041): the review campaign whose budget the reset tops up.
        campaign_id = (Resolve-SpecrewActiveReviewCampaignId -ProjectRoot $ProjectRoot)
    }
    if ([IO.File]::Exists($path)) {
        $existing = $null
        try { $existing = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 8 -ErrorAction Stop } catch { $existing = $null }
        # 203 T004 (FR-021): with the act's identity, the same message is the same act and a later one supersedes.
        $succession = Resolve-SpecrewTypedActSupersession -Existing $existing -TurnIdentity $TurnIdentity -NowUtc $NowUtc `
            -JournalPath (Join-Path $root 'supersessions.jsonl') -FactType 'allowance-reset-approval'
        if ($succession -cin @('same-act', 'keep-newer')) { Clear-SpecrewQuestionUiPhraseObservation -ProjectRoot $ProjectRoot; return $existing }
        if ($succession -ceq 'refused') { return $null }
        if ($succession -ceq 'legacy' -and $null -ne $existing -and $existing.PSObject.Properties['spent_at'] -and
            [string]::IsNullOrWhiteSpace([string]$existing.spent_at) -and
            [string]$existing.response_hash -ceq [string]$fact.response_hash -and
            -not (Test-SpecrewTypedActReplacesRecord -Existing $existing -Fact $fact)) {
            Clear-SpecrewQuestionUiPhraseObservation -ProjectRoot $ProjectRoot
            return $existing
        }
    }
    $json = $fact | ConvertTo-Json -Depth 8
    if (Get-Command Write-SpecrewFileAtomic -ErrorAction SilentlyContinue) { Write-SpecrewFileAtomic -Path $path -Content $json }
    else { [IO.File]::WriteAllText($path, $json, [Text.UTF8Encoding]::new($false)) }
    # W54: the human typed it in the chat, so any standing picker diagnosis is now history.
    Clear-SpecrewQuestionUiPhraseObservation -ProjectRoot $ProjectRoot
    return $fact
}

function Get-SpecrewAllowanceResetAuthorization {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ProjectRoot)
    $path = Join-Path (Get-SpecrewAllowanceResetRoot -ProjectRoot $ProjectRoot) 'pending-allowance-reset.json'
    if (-not [IO.File]::Exists($path)) { return $null }
    $fact = $null
    try { $fact = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 8 -ErrorAction Stop } catch { return $null }
    foreach ($name in @('schema_version', 'fact_type', 'authority_kind', 'verdict_text', 'response_hash', 'observed_at')) {
        $property = $fact.PSObject.Properties[$name]
        if (-not $property -or [string]::IsNullOrWhiteSpace([string]$property.Value)) { return $null }
    }
    if ([string]$fact.fact_type -cne 'allowance-reset-approval' -or [string]$fact.authority_kind -cne 'human') { return $null }
    if ([string]$fact.response_hash -cne (Get-SpecrewHumanAuthorityHash -Text ([string]$fact.verdict_text))) { return $null }
    if (-not [bool](Test-SpecrewAllowanceResetPhrase -Text ([string]$fact.verdict_text)).Matched) { return $null }
    $spent = $fact.PSObject.Properties['spent_at']
    if ($spent -and -not [string]::IsNullOrWhiteSpace([string]$spent.Value)) { return $null }
    # Feature 203 T013 (B5F-066): used only when the human typed it.
    if (-not (Test-SpecrewAuthorizationRecordSender -ProjectRoot $ProjectRoot -Record $fact -Purpose 'allowance reset')) { return $null }
    return $fact
}

function Test-SpecrewAllowanceResetSameCapture {
    # Whether the held reset record is the capture the caller read: the same turn when both carry one, else the same text
    # observed at the same instant.
    [OutputType([bool])]
    param([AllowNull()]$Held, [AllowNull()]$Approval)
    if ($null -eq $Held -or $null -eq $Approval) { return $false }
    $heldTurn = if ($Held.PSObject.Properties['turn_identity']) { [string]$Held.turn_identity } else { '' }
    $approvalTurn = if ($Approval.PSObject.Properties['turn_identity']) { [string]$Approval.turn_identity } else { '' }
    if (-not [string]::IsNullOrWhiteSpace($heldTurn) -and -not [string]::IsNullOrWhiteSpace($approvalTurn)) { return ($heldTurn -ceq $approvalTurn) }
    $heldAt = if ($Held.PSObject.Properties['observed_at']) { ConvertTo-SpecrewAuthorityInstant -Value $Held.observed_at } else { $null }
    $approvalAt = if ($Approval.PSObject.Properties['observed_at']) { ConvertTo-SpecrewAuthorityInstant -Value $Approval.observed_at } else { $null }
    if ($null -eq $heldAt -or $null -eq $approvalAt) { return $false }
    return ([string]$Held.response_hash -ceq [string]$Approval.response_hash -and ([DateTimeOffset]$heldAt).UtcDateTime -eq ([DateTimeOffset]$approvalAt).UtcDateTime)
}

function Complete-SpecrewAllowanceResetAuthorization {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][string]$Reference,
        # Co-review round 12 (finding 2): the capture the reset was applied from. When the slot now holds a different, newer
        # act, that act is left waiting, and the reset is bound to the capture it used instead.
        [AllowNull()]$Approval,
        [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o'))
    )
    if ($script:SpecrewAllowanceResetSlotLockDepth -lt 1) {
        $bound = $PSBoundParameters
        try { return (Invoke-SpecrewAllowanceResetSlotLocked -ProjectRoot $ProjectRoot -Body { Complete-SpecrewAllowanceResetAuthorization @bound }) }
        catch { if ([string]$_.Exception.Message -ceq 'allowance-reset-slot-busy') { return [pscustomobject]@{ consumed = $false; fact = $null; reason = 'pending-capture-busy' } }; throw }
    }
    # W66 / round-24 finding (DRIFT-199-I001-138): SAY WHAT HAPPENED, AND VERIFY IT.
    #
    # The caller swallowed every error here, discarded the result, printed success and exited 0 - so a
    # transient failure writing the stamp left the human's `approved for allowance reset` unspent even
    # though the reset itself had landed, and a later agent invocation could replenish the allowance
    # again from that same one approval. Every exit now returns { consumed; fact; reason }, and
    # consumed=$true only when the stamp reads back durably: the identical rule the round-approval
    # consumption was corrected to in round 16, arrived at here eight rounds later because the two
    # paths were fixed one at a time instead of as one class.
    $path = Join-Path (Get-SpecrewAllowanceResetRoot -ProjectRoot $ProjectRoot) 'pending-allowance-reset.json'
    if (-not [IO.File]::Exists($path)) { return [pscustomobject]@{ consumed = $false; fact = $null; reason = 'no-pending-capture' } }
    $fact = $null
    try { $fact = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 8 -ErrorAction Stop }
    catch { return [pscustomobject]@{ consumed = $false; fact = $null; reason = 'pending-capture-unreadable' } }
    if ($null -eq $fact) { return [pscustomobject]@{ consumed = $false; fact = $null; reason = 'pending-capture-empty' } }
    if ($null -ne $Approval -and -not (Test-SpecrewAllowanceResetSameCapture -Held $fact -Approval $Approval)) {
        # A newer act took the slot after the reset read its capture. It stays waiting; the binding says which capture this
        # reset paid for, so the landed-reset guard does not take the newer act as already paid.
        $approvalAt = ConvertTo-SpecrewAuthorityInstant -Value $Approval.observed_at
        $binding = [pscustomobject][ordered]@{
            schema_version = '1.0'; fact_type = 'allowance-reset-binding'; reset_reference = [string]$Reference
            approval_turn_identity = if ($Approval.PSObject.Properties['turn_identity']) { [string]$Approval.turn_identity } else { '' }
            approval_observed_at = if ($null -ne $approvalAt) { ([DateTimeOffset]$approvalAt).ToUniversalTime().ToString('o') } else { [string]$Approval.observed_at }
            observed_at = $NowUtc
        }
        try { Add-Content -LiteralPath (Join-Path (Get-SpecrewAllowanceResetRoot -ProjectRoot $ProjectRoot) 'reset-bindings.jsonl') -Value ($binding | ConvertTo-Json -Compress -Depth 6) -Encoding UTF8 -ErrorAction Stop }
        catch { return [pscustomobject]@{ consumed = $false; fact = $null; reason = ('binding-write-failed:' + $_.Exception.Message) } }
        return [pscustomobject]@{ consumed = $true; fact = $Approval; reason = 'superseded-by-newer' }
    }
    $fact | Add-Member -NotePropertyName 'spent_at' -NotePropertyValue $NowUtc -Force
    $fact | Add-Member -NotePropertyName 'reset_reference' -NotePropertyValue ([string]$Reference) -Force
    $json = $fact | ConvertTo-Json -Depth 8
    try {
        if (Get-Command Write-SpecrewFileAtomic -ErrorAction SilentlyContinue) { Write-SpecrewFileAtomic -Path $path -Content $json }
        else { [IO.File]::WriteAllText($path, $json, [Text.UTF8Encoding]::new($false)) }
    }
    catch { return [pscustomobject]@{ consumed = $false; fact = $null; reason = ('write-failed:' + $_.Exception.Message) } }
    $verified = $null
    try { $verified = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 8 -ErrorAction Stop }
    catch { return [pscustomobject]@{ consumed = $false; fact = $null; reason = 'readback-failed' } }
    if ($null -eq $verified -or -not $verified.PSObject.Properties['spent_at'] -or
        [string]::IsNullOrWhiteSpace([string]$verified.spent_at) -or
        [string]$verified.reset_reference -cne [string]$Reference) {
        return [pscustomobject]@{ consumed = $false; fact = $null; reason = 'stamp-not-durable' }
    }
    return [pscustomobject]@{ consumed = $true; fact = $verified; reason = 'consumed' }
}

function Get-SpecrewLandedResetForAllowanceCapture {
    # THE DERIVED GUARD, mirroring W61's join: "has this approval already been spent?" is answered
    # from the facts the store published, never from a marker that can itself fail to be written. A
    # budget reset recorded at or after this capture was observed IS this capture's reset - nothing
    # else could have authorized it - so a lost stamp can no longer replenish the allowance twice.
    #
    # Returns the landed reset fact, or $null. A re-typed phrase is a NEW capture with a later
    # observed_at, so this leaves the human's recovery path open: refusing that was the round-19
    # wedge, and repeating it here would be the same mistake one door down. An unreadable store also
    # answers $null - a fabricated block locks a human out of a reset they own, which is worse.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][AllowEmptyString()][string]$CampaignId,
        # As stored: the capture's own [datetime] keeps its instant; a string is parsed (round 9, after DRIFT-004).
        [Parameter(Mandatory)][AllowNull()][AllowEmptyString()][object]$CaptureObservedAt,
        # Feature 207 round 14 (the reviewer session's ruling, 25 Dec): the capture's typed turn. ONE TYPED TURN BUYS ONE RESET.
        # The capture's observed_at is writable, so a later date slipped past the comparison below; a landed reset names the
        # turn that bought it, and is found by it in any campaign. A capture with no turn gets the comparison alone, though the
        # reset's reader refuses such a capture before this is asked.
        [AllowNull()][AllowEmptyString()][string]$TurnIdentity = ''
    )
    $turn = ([string]$TurnIdentity).Trim()
    $campaignsRoot = Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) '.specrew/review/authority/campaigns'
    if ($turn -and [IO.Directory]::Exists($campaignsRoot)) {
        foreach ($campaignDirectory in [IO.Directory]::EnumerateDirectories($campaignsRoot)) {
            $resetsDirectory = Join-Path $campaignDirectory 'budget-resets'
            if (-not [IO.Directory]::Exists($resetsDirectory)) { continue }
            foreach ($file in [IO.Directory]::EnumerateFiles($resetsDirectory, '*.json')) {
                $reset = $null
                try { $reset = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 8 -ErrorAction Stop } catch { continue }
                if ($null -ne $reset -and $reset.PSObject.Properties['turn_identity'] -and [string]::Equals(([string]$reset.turn_identity).Trim(), $turn, [StringComparison]::Ordinal)) { return $reset }
            }
        }
    }
    if ([string]::IsNullOrWhiteSpace($CampaignId) -or $null -eq $CaptureObservedAt -or [string]::IsNullOrWhiteSpace([string]$CaptureObservedAt)) { return $null }
    $root = Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) ('.specrew/review/authority/campaigns/' + $CampaignId + '/budget-resets')
    if (-not [IO.Directory]::Exists($root)) { return $null }
    $capturedAt = $null
    try { $capturedAt = ConvertTo-SpecrewAuthorityInstant -Value $CaptureObservedAt } catch { return $null }
    if ($null -eq $capturedAt) { return $null }
    # Co-review round 12 (finding 2): a reset bound to a capture observed before this one paid for that capture, not this.
    $paidForEarlier = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $bindingsPath = Join-Path (Get-SpecrewAllowanceResetRoot -ProjectRoot $ProjectRoot) 'reset-bindings.jsonl'
    if ([IO.File]::Exists($bindingsPath)) {
        foreach ($line in @(Get-Content -LiteralPath $bindingsPath -Encoding UTF8 -ErrorAction SilentlyContinue)) {
            if ([string]::IsNullOrWhiteSpace([string]$line)) { continue }
            $binding = $null
            try { $binding = $line | ConvertFrom-Json -Depth 6 -ErrorAction Stop } catch { continue }
            $boundAt = $null
            try { $boundAt = ConvertTo-SpecrewAuthorityInstant -Value $binding.approval_observed_at } catch { $boundAt = $null }
            if ($null -ne $boundAt -and $boundAt -lt $capturedAt) { [void]$paidForEarlier.Add([string]$binding.reset_reference) }
        }
    }
    $landed = $null
    $landedAt = $null
    try {
        foreach ($file in [IO.Directory]::EnumerateFiles($root, '*.json')) {
            $reset = $null
            try { $reset = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 8 -ErrorAction Stop } catch { continue }
            if ($null -eq $reset -or -not $reset.PSObject.Properties['observed_at']) { continue }
            if ($reset.PSObject.Properties['reset_id'] -and $paidForEarlier.Contains([string]$reset.reset_id)) { continue }
            $resetAt = $null
            try { $resetAt = ConvertTo-SpecrewAuthorityInstant -Value $reset.observed_at } catch { continue }
            if ($null -eq $resetAt -or $resetAt -lt $capturedAt) { continue }
            if ($null -eq $landedAt -or $resetAt -lt $landedAt) { $landed = $reset; $landedAt = $resetAt }
        }
    }
    catch { return $null }
    return $landed
}
