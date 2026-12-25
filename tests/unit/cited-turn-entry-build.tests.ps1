# Feature 207 E79 new part A3 (the reviewer session's ruling, 11:39 local, 12 Dec): A TRANSCRIPT RECORD'S ENTRY IS BUILT ONCE.
# After parts A and A2 the sender check parsed each line once per process, but Read-SpecrewCitedTypedTurn still turned every
# parsed record of every window into an entry on every call (the role and parts reader, the formatter, the meta flag, the
# act identities and the author): about 3.5 ms a record, so the 2 MiB tail and the whole file of a 2.5 MB transcript cost
# about 4 s and 3 s of a workshop Stop. The part of an entry that no neighbouring record decides is built once per process.
#
# For each transcript (the five A2 shapes) and both windows (the 2 MiB tail and the whole file), with a ledger that binds one
# message through its hook output, reserves another (pending), names a third by its old key (history), and leaves the rest
# missed, and with a compaction summary, a sub-agent record, a peer's record, a queued message and two messages under one
# message id:
#   - every citation shape on the 2.5 MB case, and one of each resolution on the others (an exact act identity, entry:<uuid>, the base key, the as-cited key, a message id, an ambiguous
#     message id, a citation of nothing, a summary cited directly) returns the Turn and Reason today's reader returns,
#     serialised and compared, for the hosts claude, none and codex;
#   - the whole-file window read after the tail turns only the records the tail did not hold into entries, and a second
#     check of the same window turns none.
# Today's reader is kept below, verbatim from 94761dee2 and renamed, as the reference.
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

# ---- Today's reader, verbatim from 94761dee2 (HumanAuthorityStore.ps1), renamed: the reference every result is compared with. ----
function Resolve-SpecrewTranscriptEntryActIdentityToday {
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
    $rows = [System.Collections.Generic.List[object]]::new()
    $path = Get-SpecrewExhaustedTurnLedgerPath -ProjectRoot $ProjectRoot
    if ([IO.File]::Exists($path)) {
        $index = 0
        foreach ($line in [IO.File]::ReadAllLines($path)) {
            $index++
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            $row = $null
            try { $row = $line | ConvertFrom-Json -Depth 6 -ErrorAction Stop } catch { continue }
            if ($null -eq $row -or -not $row.PSObject.Properties['turn_id']) { continue }
            $get = { param($n) if ($row.PSObject.Properties[$n]) { [string]$row.$n } else { '' } }
            $rows.Add([pscustomobject]@{ Index = $index; TurnId = [string]$row.turn_id; PromptEvent = (& $get 'prompt_event'); ContentHash = (& $get 'content_hash')
                    Session = (& $get 'session_id'); Event = (& $get 'source_event').Trim().ToLowerInvariant() }) | Out-Null
        }
    }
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
    $isHostEntry = { param($Entry) return (-not [bool](Get-SpecrewTranscriptTurnAuthor -Turn $Entry.Turn).could_be_typed) }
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

function Read-SpecrewCitedTypedTurnToday {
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
        # Feature 207 E79: the window's records come parsed once per process (Get-SpecrewCitedTurnParsedRecords, which skips
        # blank lines and assistant records as this loop did); the entries below are built from them on every call.
        foreach ($o in @(Get-SpecrewCitedTurnParsedRecords -TranscriptPath $TranscriptPath -MaxLines $MaxLines -MaxBytes $MaxBytes)) {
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
                        $queuedTurn = [pscustomobject]@{ host = 'claude'; message_id = ('queued:' + $uuid); message_identity = $identityKind
                            origin = $(if ([bool]$queuedSender.accepted) { 'typed-user' } else { 'host-injected' }); text = $queuedText; record_uuid = $uuid
                            observed_at = $(if ($queuedAt -is [datetime]) { $queuedAt.ToUniversalTime().ToString('o') } else { [string]$queuedAt })
                            record_kind = 'queued_command'; record_origin_kind = [string](& $prop $queuedOrigin 'kind'); record_human_turn = (& $prop $attachment 'humanTurn')
                            record_command_mode = [string](& $prop $attachment 'commandMode'); record_turn_origin = ''; record_prompt_source = ''; record_is_meta = $null }
                        $queuedAsCited = [string](Get-SpecrewTypedActIdentity -Turn ([pscustomobject]@{ host = $hostKey; message_id = ('queued:' + $uuid); text = $queuedText })).Identity
                        $entries.Add([pscustomobject]@{ Turn = $queuedTurn; Base = [string](Get-SpecrewTypedActIdentity -Turn $queuedTurn).Identity; AsCited = $queuedAsCited; Session = [string](& $prop $o 'sessionId') }) | Out-Null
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
            $rp = Get-SpecrewConversationTurnRolePartsFromObject -Object $o
            if ($null -eq $rp -or [string]$rp.role -cne 'user') { continue }
            $formatted = Format-SpecrewConversationTurnText -Turn $rp -Raw
            if ($null -eq $formatted) { continue }
            $messageId = [string](& $prop $o 'promptId')
            if ([string]::IsNullOrWhiteSpace($messageId) -and $entryType -ceq 'response_item') { $messageId = $codexTurnId }
            if ([string]::IsNullOrWhiteSpace($messageId)) { continue }
            # Co-review round 11 (finding 1): THE ENTRY'S HOST IS THE RECORD'S, NOT THE CALLER'S. The host is part of the act
            # identity, and the reader labelled each entry with the host it was told, so one Claude approval cited again as
            # codex (or with no host) had a second identity, and once spent it was recorded again. The entry's own shape
            # names its host (a Codex rollout's response_item, a Claude entry's promptId); an entry whose shape is the other
            # of those two hosts than the caller names is not this caller's message. A caller naming neither (no host, or the
            # handover's 'host' when nothing named one) reads every entry under its own host.
            $entryHost = if ($entryType -ceq 'response_item') { 'codex' } else { 'claude' }
            if ($hostKey -cin @('claude', 'codex') -and $hostKey -cne $entryHost) { continue }
            # Who wrote it, from the entry itself: Claude records origin.kind ('human', 'task-notification', ...) and marks
            # a sub-agent's entries isSidechain; the role/parts reader marks metadata and host envelopes as machinery.
            $origin = 'typed-user'
            if ([string]$rp.verdict_evidence -cne 'human') { $origin = 'host-injected' }
            $side = & $prop $o 'isSidechain'
            if ($side -eq $true -or [string]$side -match '(?i)^\s*true\s*$') { $origin = 'host-injected' }
            $entryOrigin = & $prop $o 'origin'
            if ($null -ne $entryOrigin -and $null -ne (& $prop $entryOrigin 'kind') -and [string](& $prop $entryOrigin 'kind') -cne 'human') { $origin = 'host-injected' }
            # When the human typed it, as the host recorded it: the act is ordered by this, never by when a recovery ran.
            $entryTime = & $prop $o 'timestamp'
            $observedAt = if ($entryTime -is [datetime]) { $entryTime.ToUniversalTime().ToString('o') } elseif ($null -ne $entryTime) { [string]$entryTime } else { '' }
            $turn = [pscustomobject]@{ host = $entryHost; message_id = $messageId; message_identity = $identityKind; origin = $origin; text = [string]$formatted.text; record_uuid = $uuid; observed_at = $observedAt }
            if (Test-SpecrewConversationMetaFlag -Object $o) { $turn | Add-Member -NotePropertyName is_compact_summary -NotePropertyValue $true }
            # Round 3 of 203 iteration 002's review (finding-be18f96e95952c83): the sender check reads this; a sub-agent's
            # record is never the human's.
            if ($side -eq $true -or [string]$side -match '(?i)^\s*true\s*$') { $turn | Add-Member -NotePropertyName record_is_sidechain -NotePropertyValue $true }
            # Feature 203 T013 (maintainer ruling 2026-11-12): the record's own word on who wrote it, for the classifier's
            # positive rule (turnOrigin human with promptSource typed or queued). Absent on older hosts.
            # Every field Get-SpecrewTranscriptRecordSender reads, each where the record has it (an older host has some or none).
            $recordOriginKind = [string](& $prop $entryOrigin 'kind')
            $recordMeta = & $prop $o 'isMeta'
            $turn | Add-Member -NotePropertyName record_turn_origin -NotePropertyValue ([string](& $prop $o 'turnOrigin'))
            $turn | Add-Member -NotePropertyName record_prompt_source -NotePropertyValue ([string](& $prop $o 'promptSource'))
            $turn | Add-Member -NotePropertyName record_origin_kind -NotePropertyValue $recordOriginKind
            $turn | Add-Member -NotePropertyName record_is_meta -NotePropertyValue $recordMeta
            if ($recordOriginKind -ceq 'peer') {
                $turn | Add-Member -NotePropertyName record_peer_name -NotePropertyValue ([string](& $prop $entryOrigin 'name'))
                $turn | Add-Member -NotePropertyName record_peer_address -NotePropertyValue ([string](& $prop $entryOrigin 'from'))
            }
            # The id-and-text key a caller with no host label computed, so its citation still finds the entry; the turn and
            # its identity keep the entry's own host.
            $asCited = [string](Get-SpecrewTypedActIdentity -Turn ([pscustomobject]@{ host = $hostKey; message_id = $messageId; text = [string]$formatted.text })).Identity
            $entries.Add([pscustomobject]@{ Turn = $turn; Base = [string](Get-SpecrewTypedActIdentity -Turn $turn).Identity; AsCited = $asCited; Session = [string](& $prop $o 'sessionId') }) | Out-Null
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
            if (-not [bool](Get-SpecrewTranscriptTurnAuthor -Turn $candidate.Turn).unnamed_host_text) { $candidates.Add($candidate) | Out-Null }
        }
        Resolve-SpecrewTranscriptEntryActIdentityToday -ProjectRoot $ProjectRoot -Entries $candidates -ParentOf $parentOf -Records $records -HookEvents $hookEvents
        # The citation names an entry by the act identity it resolved to, or by its record ('entry:<uuid>'). A message id,
        # or the id-and-text key from before the record resolved it, still names the newest entry it fits; a message id
        # fitting entries with different texts is ambiguous.
        # A host record that names its sender (a scheduled prompt, Stop feedback with fields) stays a candidate, so it is
        # refused with its own sentence when it is the one cited, but it never displaces a record a person could have
        # typed: in every branch the newest such record wins, and a host record is returned only when nothing else matches.
        # Round 4 (finding-d4b2f612fa8ffcf1): "a record a person could have typed" is the one answer
        # (Get-SpecrewTranscriptTurnAuthor), not the two host flags: an sdk program's newer record under the same key won.
        $isHostRecord = { param($e) [bool](Get-SpecrewTranscriptTurnAuthor -Turn $e.Turn).host_record }
        $pickNewest = {
            param([object[]]$Matched)
            $person = @($Matched | Where-Object { [bool](Get-SpecrewTranscriptTurnAuthor -Turn $_.Turn).could_be_typed })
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
        if ([IO.File]::Exists($path)) {
            foreach ($line in [IO.File]::ReadAllLines($path)) {
                if ([string]::IsNullOrWhiteSpace($line)) { continue }
                $entry = $null
                try { $entry = $line | ConvertFrom-Json -Depth 6 -ErrorAction Stop } catch { continue }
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
# ---- End of today's reader. ----

# Every record the readers turn toward an entry passes the role and parts reader once; this stands in front of it and counts.
$script:built = 0
$script:roleParts = ${function:Get-SpecrewConversationTurnRolePartsFromObject}
function Get-SpecrewConversationTurnRolePartsFromObject {
    param([Parameter()][AllowNull()]$Object)
    $script:built++
    & $script:roleParts -Object $Object
}
function ConvertTo-Comparable($Result) {
    if ($null -eq $Result) { return 'null' }
    return ($Result | ConvertTo-Json -Compress -Depth 20)
}

$utf8 = [Text.UTF8Encoding]::new($false)
$window = 2097152
$tempRoot = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('cited-entry-' + [guid]::NewGuid().ToString('N'))))
[IO.Directory]::CreateDirectory($tempRoot) | Out-Null

function New-Record([string]$Uuid, [string]$PromptId, [string]$Text, [hashtable]$Extra = @{}) {
    $r = [ordered]@{ parentUuid = $null; isSidechain = $false; type = 'user'; uuid = $Uuid; promptId = $PromptId; sessionId = 's1'
        timestamp = '2026-12-12T08:00:00.000Z'; origin = [ordered]@{ kind = 'human' }; turnOrigin = 'human'; promptSource = 'typed'
        message = [ordered]@{ role = 'user'; content = @([ordered]@{ type = 'text'; text = $Text }) } }
    foreach ($k in $Extra.Keys) { if ($null -eq $Extra[$k]) { $r.Remove($k) } else { $r[$k] = $Extra[$k] } }
    return ($r | ConvertTo-Json -Compress -Depth 8)
}
# The special records of one block, tagged so every block's lines are its own; returns the lines and the ledger rows.
function New-SpecialBlock([string]$Tag) {
    $lines = [System.Collections.Generic.List[string]]::new()
    $rows = [System.Collections.Generic.List[string]]::new()
    $bound = ([BitConverter]::ToString([Security.Cryptography.SHA256]::HashData($utf8.GetBytes("bound-$Tag"))) -replace '-', '').ToLowerInvariant().Substring(0, 32)
    $pendingEvent = ([BitConverter]::ToString([Security.Cryptography.SHA256]::HashData($utf8.GetBytes("pending-$Tag"))) -replace '-', '').ToLowerInvariant().Substring(0, 32)
    $lines.Add((New-Record "$Tag-bound" "$Tag-P1" 'approved for plan'))
    $lines.Add(([ordered]@{ parentUuid = "$Tag-bound"; type = 'attachment'; uuid = "$Tag-hook"; attachment = [ordered]@{ type = 'hook_additional_context'; hookEvent = 'UserPromptSubmit'; content = @("<!-- specrew-prompt-event: $bound -->") } } | ConvertTo-Json -Compress -Depth 8))
    $rows.Add(([ordered]@{ turn_id = "tid-$Tag-bound"; prompt_event = $bound; content_hash = (Get-SpecrewHumanAuthorityHash -Text 'approved for plan'); session_id = 's1'; source_event = 'userpromptsubmit' } | ConvertTo-Json -Compress))
    $lines.Add((New-Record "$Tag-pending" "$Tag-P2" "yes $Tag"))
    $lines.Add((New-Record "$Tag-summary" "$Tag-P3" "summary: approved for plan $Tag" @{ isCompactSummary = $true; origin = $null; turnOrigin = $null; promptSource = $null }))
    $lines.Add((New-Record "$Tag-side" "$Tag-P4" "sidechain $Tag" @{ isSidechain = $true }))
    $lines.Add((New-Record "$Tag-peer" "$Tag-P5" "peer note $Tag" @{ origin = [ordered]@{ kind = 'peer'; name = 'another-session'; from = 'uds:peer' }; turnOrigin = $null; promptSource = $null }))
    $lines.Add((New-Record "$Tag-dup1" "$Tag-P6" "first text $Tag"))
    $lines.Add((New-Record "$Tag-dup2" "$Tag-P6" "second text $Tag"))
    $lines.Add(([ordered]@{ parentUuid = $null; type = 'attachment'; uuid = "$Tag-queued"; sessionId = 's1'; attachment = [ordered]@{ type = 'queued_command'; prompt = "queued $Tag"; origin = [ordered]@{ kind = 'human' }; humanTurn = $true; commandMode = 'prompt'; timestamp = '2026-12-12T08:00:01.000Z' } } | ConvertTo-Json -Compress -Depth 8))
    $lines.Add((New-Record "$Tag-hist" "$Tag-P7" "history $Tag"))
    $histKey = [string](Get-SpecrewTypedActIdentity -Turn ([pscustomobject]@{ host = 'claude'; message_id = "$Tag-P7"; text = "history $Tag" })).Identity
    $rows.Add(([ordered]@{ turn_id = $histKey; content_hash = (Get-SpecrewHumanAuthorityHash -Text "history $Tag"); session_id = 's1'; source_event = 'userpromptsubmit' } | ConvertTo-Json -Compress))
    $rows.Add(([ordered]@{ turn_id = "tid-$Tag-pending"; prompt_event = $pendingEvent; content_hash = (Get-SpecrewHumanAuthorityHash -Text "yes $Tag"); session_id = 's1'; source_event = 'userpromptsubmit' } | ConvertTo-Json -Compress))
    return [pscustomobject]@{ Lines = $lines; Rows = $rows }
}
function New-FillerLines([string]$Tag, [int]$Count, [string]$Filler = 'x') {
    $lines = [System.Collections.Generic.List[string]]::new()
    for ($i = 0; $i -lt $Count; $i++) {
        $pad = ($Filler * (1700 + ($i % 37)))
        switch ($i % 3) {
            0 { if ($i % 30 -eq 0) { $lines.Add((New-Record "$Tag-u$i" "$Tag-prompt-$i" "typed $Tag $i $pad")) } else { $lines.Add(([ordered]@{ type = 'user'; uuid = "$Tag-r$i"; promptId = "$Tag-prompt-$i"; message = [ordered]@{ role = 'user'; content = @([ordered]@{ type = 'tool_result'; tool_use_id = "toolr_$Tag$i"; content = "result $Tag $i $pad" }) } } | ConvertTo-Json -Compress -Depth 8)) } }
            1 { $lines.Add(([ordered]@{ type = 'user'; uuid = "$Tag-t$i"; promptId = "$Tag-prompt-$($i - 1)"; message = [ordered]@{ role = 'user'; content = @([ordered]@{ type = 'tool_result'; tool_use_id = "toolu_$Tag$i"; content = "result $Tag $i $pad" }) } } | ConvertTo-Json -Compress -Depth 8)) }
            2 { $lines.Add(([ordered]@{ type = 'assistant'; uuid = "$Tag-a$i"; message = [ordered]@{ role = 'assistant'; content = @([ordered]@{ type = 'text'; text = "note $Tag $i $pad" }) } } | ConvertTo-Json -Compress -Depth 8)) }
        }
    }
    return , $lines
}
# One transcript: a special block near the start (outside the tail when the file is over the window), filler, and a special
# block near the end; padding of the first or last filler record puts the window start where the case needs it.
function New-Case([string]$Name, [string]$Tag, [int]$Count, [string]$Filler, [string]$Shape) {
    $dir = Join-Path $tempRoot $Tag
    [IO.Directory]::CreateDirectory((Join-Path $dir '.specrew/authority')) | Out-Null
    $early = New-SpecialBlock "$Tag-early"; $late = New-SpecialBlock "$Tag-late"
    $fillLines = New-FillerLines $Tag $Count $Filler
    $path = Join-Path $dir 'transcript.jsonl'
    $write = {
        $all = [System.Collections.Generic.List[string]]::new()
        foreach ($part in @($early.Lines), @($fillLines), @($late.Lines)) { foreach ($l in $part) { $all.Add([string]$l) } }
        [IO.File]::WriteAllText($path, (($all -join "`n") + "`n"), $utf8)
        return [IO.FileInfo]::new($path).Length
    }
    $pad = { param([int]$Index, [int]$Count) if ($Count -gt 0) { $fillLines[$Index] = [regex]::new([regex]::Escape(" $Tag ")).Replace($fillLines[$Index], (" $Tag " + ('p' * $Count)), 1) } }
    $len = & $write
    switch ($Shape) {
        'under' { & $pad 0 ([int]($window - 200 - $len)); $len = & $write }
        'over' { & $pad 0 ([int]($window + 200 - $len)); $len = & $write }
        'multibyte' {
            $bytes = [IO.File]::ReadAllBytes($path); $start = $len - $window; $p = $start
            while ($p -lt $bytes.Length -and (($bytes[$p] -band 0xC0) -ne 0x80)) { $p++ }
            & $pad ($fillLines.Count - 3) ([int]($p - $start)); $len = & $write
        }
        'line-start' {
            $bytes = [IO.File]::ReadAllBytes($path); $start = $len - $window
            $next = [Array]::IndexOf($bytes, [byte]10, [int]($start - 1)) + 1
            & $pad ($fillLines.Count - 3) ([int]($next - $start)); $len = & $write
        }
    }
    $rows = @($early.Rows) + @($late.Rows)
    [IO.File]::WriteAllText((Join-Path $dir '.specrew/authority/exhausted-turns.jsonl'), (($rows -join "`n") + "`n"), $utf8)
    return [pscustomobject]@{ Name = $Name; Tag = $Tag; Path = $path; Root = $dir; Length = $len }
}

try {
    $cases = @(
        (New-Case 'just under 2 MiB' 'under' 1000 'x' 'under')
        (New-Case 'just over 2 MiB' 'over' 1000 'x' 'over')
        (New-Case 'window starting inside a multi-byte character' 'multi' 700 ([string][char]0x05E9) 'multibyte')
        (New-Case 'window starting exactly at a line start' 'exact' 1300 'x' 'line-start')
        (New-Case '2.5 MB' 'large' 1300 'x' 'none')
    )
    foreach ($case in $cases) {
        $name = $case.Name; $tag = $case.Tag; $whole = [int]$case.Length
        if ($tag -eq 'under') { Check ($case.Length -lt $window) "${name}: the file is under the window ($($case.Length) bytes)" }
        else { Check ($case.Length -gt $window) "${name}: the file is over the window ($($case.Length) bytes)" }
        foreach ($w in @(@{ Label = 'tail'; Bytes = $window }, @{ Label = 'whole file'; Bytes = $whole })) {
            $cites = [System.Collections.Generic.List[object]]::new()
            foreach ($b in "$tag-early", "$tag-late") {
                foreach ($u in 'bound', 'pending', 'hist', 'peer', 'side', 'dup2', 'queued', 'summary') { $cites.Add(@{ Host = 'claude'; Cite = "entry:$b-$u" }) }
                $cites.Add(@{ Host = 'claude'; Cite = "tid-$b-bound" })
                $cites.Add(@{ Host = 'claude'; Cite = "tid-$b-pending" })
                $cites.Add(@{ Host = 'claude'; Cite = "$b-P2" })
                $cites.Add(@{ Host = 'claude'; Cite = "$b-P6" })
                $cites.Add(@{ Host = 'claude'; Cite = [string](Get-SpecrewTypedActIdentity -Turn ([pscustomobject]@{ host = 'claude'; message_id = "$b-P5"; text = "peer note $b" })).Identity })
                $cites.Add(@{ Host = ''; Cite = [string](Get-SpecrewTypedActIdentity -Turn ([pscustomobject]@{ host = ''; message_id = "$b-P4"; text = "sidechain $b" })).Identity })
                $cites.Add(@{ Host = ''; Cite = "entry:$b-bound" })
                $cites.Add(@{ Host = 'codex'; Cite = "entry:$b-bound" })
                $cites.Add(@{ Host = 'claude'; Cite = "$b-P1"; Kind = 'stand-in' })
            }
            # The full set of citation shapes on the 2.5 MB case; on the four window-edge cases a set that keeps one of each
            # resolution (bound, pending, history, missed), an ambiguous id across the window edge and an as-cited key.
            if ($tag -ne 'large') {
                $keep = @("entry:$tag-late-bound", "tid-$tag-late-pending", "entry:$tag-early-hist", "$tag-early-P6", "entry:$tag-early-summary")
                $asCitedLate = [string](Get-SpecrewTypedActIdentity -Turn ([pscustomobject]@{ host = ''; message_id = "$tag-late-P4"; text = "sidechain $tag-late" })).Identity
                $cites = [System.Collections.Generic.List[object]]@(@($cites | Where-Object { $_.Host -eq 'claude' -and -not $_.ContainsKey('Kind') -and $keep -contains $_.Cite }) + @(@{ Host = ''; Cite = $asCitedLate }))
            }            $cites.Add(@{ Host = 'claude'; Cite = "$tag-prompt-0" })
            $cites.Add(@{ Host = 'claude'; Cite = 'nothing-cites-this' })
            $cites.Add(@{ Host = 'claude'; Cite = '' })
            # The exact act identity a 'missed' entry resolved to, read from today's reader, cited back.
            $own = Read-SpecrewCitedTypedTurnToday -ProjectRoot $case.Root -HostKind claude -TurnIdentity "entry:$tag-late-dup1" -TranscriptPath $case.Path -MaxLines 100000000 -MaxBytes $w.Bytes
            if ($null -ne $own.Turn) { $cites.Add(@{ Host = 'claude'; Cite = [string]$own.Turn.act_identity }) }
            $same = 0; $differs = [System.Collections.Generic.List[string]]::new()
            foreach ($c in $cites) {
                $kind = if ($c.ContainsKey('Kind')) { $c.Kind } else { '' }
                $today = Read-SpecrewCitedTypedTurnToday -ProjectRoot $case.Root -HostKind $c.Host -TurnIdentity $c.Cite -TranscriptPath $case.Path -MessageIdentity $kind -MaxLines 100000000 -MaxBytes $w.Bytes
                $now = Read-SpecrewCitedTypedTurn -ProjectRoot $case.Root -HostKind $c.Host -TurnIdentity $c.Cite -TranscriptPath $case.Path -MessageIdentity $kind -MaxLines 100000000 -MaxBytes $w.Bytes
                if ((ConvertTo-Comparable $today) -ceq (ConvertTo-Comparable $now)) { $same++ } else { $differs.Add("$($c.Host)|$($c.Cite)") }
            }
            Check ($differs.Count -eq 0) "${name}, $($w.Label): every citation returns today's Turn and Reason ($same of $($cites.Count); differing: $($differs -join ', '))"
        }
    }
    # The entries: a fresh transcript per case, so nothing above has built them in this process.
    foreach ($case in $cases) {
        $name = $case.Name; $whole = [int]$case.Length
        $copy = Join-Path $case.Root 'transcript-entries.jsonl'
        [IO.File]::WriteAllText($copy, ([IO.File]::ReadAllText($case.Path, $utf8) -replace [regex]::Escape($case.Tag + '-'), ($case.Tag + 'E-')), $utf8)
        $script:built = 0; $null = Read-SpecrewCitedTypedTurnToday -ProjectRoot $case.Root -HostKind claude -TurnIdentity 'nothing-cites-this' -TranscriptPath $copy -MaxLines 100000000 -MaxBytes $window; $todayTail = $script:built
        $script:built = 0; $null = Read-SpecrewCitedTypedTurnToday -ProjectRoot $case.Root -HostKind claude -TurnIdentity 'nothing-cites-this' -TranscriptPath $copy -MaxLines 100000000 -MaxBytes $whole; $todayWhole = $script:built
        $script:built = 0; $null = Read-SpecrewCitedTypedTurn -ProjectRoot $case.Root -HostKind claude -TurnIdentity 'nothing-cites-this' -TranscriptPath $copy -MaxLines 100000000 -MaxBytes $window; $tailBuilt = $script:built
        $script:built = 0; $null = Read-SpecrewCitedTypedTurn -ProjectRoot $case.Root -HostKind claude -TurnIdentity 'nothing-cites-this' -TranscriptPath $copy -MaxLines 100000000 -MaxBytes $whole; $wholeBuilt = $script:built
        $script:built = 0; $null = Read-SpecrewCitedTypedTurn -ProjectRoot $case.Root -HostKind claude -TurnIdentity "entry:$($case.Tag)E-late-bound" -TranscriptPath $copy -MaxLines 100000000 -MaxBytes $whole; $againBuilt = $script:built
        Check ($tailBuilt -eq $todayTail) "${name}: the first check builds the tail's entries ($tailBuilt; today $todayTail)"
        Check ($wholeBuilt -eq ($todayWhole - $todayTail)) "${name}: the whole-file window after the tail builds only the records the tail did not hold (expected $($todayWhole - $todayTail), measured $wholeBuilt)"
        Check ($againBuilt -eq 0) "${name}: a second check of the same window builds no entry (measured $againBuilt)"
    }
}
finally {
    $tempPrefix = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    if (-not $tempRoot.StartsWith($tempPrefix, [StringComparison]::Ordinal)) { throw 'Fixture cleanup escaped the temporary directory.' }
    Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
}
if ($script:failures) { throw "cited-turn-entry-build: $script:failures failures" }
Write-Host 'cited-turn-entry-build: all assertions passed'
