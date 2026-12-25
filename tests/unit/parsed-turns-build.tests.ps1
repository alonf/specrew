# Feature 207 E79 part A4 (the reviewer session's ruling, 11:39 local, 12 Dec, item 3): HANDOVER'S TURNS ARE BUILT IN ONE STEP.
# Get-SpecrewTranscriptParsedTurns (behind Get-SpecrewConversationTail and the W44 backstop, once per handover Stop) gave each
# of up to 500 transcript turns its message id, entry id and time with three Add-Member calls: 1,500 a Stop, about a quarter
# of a second of handover's share of the shared Stop budget. Each turn is now built once, its fields in the same order.
#
# On a 2.5 MB Claude transcript and on small Codex and Copilot ones (the turn_context id, response_item, data.messageId, uuid
# and id branches):
#   - the turns equal today's reader's, serialised and compared in order, and the conversation tail handover writes is the
#     same text whichever reader built its turns;
#   - building the turns makes no Add-Member call.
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
. (Join-Path $ModuleRoot 'scripts/internal/bootstrap/ConversationCaptureAccessor.ps1')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ---- Today's reader, verbatim from 94761dee2 (ConversationCaptureAccessor.ps1), renamed: the reference. ----
function Get-SpecrewTranscriptParsedTurnsToday {
    # F-197 iter-004 (T070, #2885): read the transcript tail + ConvertFrom-Json + role/parts EXTRACT exactly ONCE
    # per (TranscriptPath, file-mtime, MaxLines), MEMOIZED to a SINGLE entry. The three Stop-hook consumers call
    # this with the same key in one process, so the expensive parse runs once and the other two are cache hits.
    # Returns a FRESH array of the shared {role; parts} turns (a COPY of the outer list) so a consumer's own
    # transform - the verdict reader's synthetic-user append, or any list mutation - can NEVER leak into the cache
    # or another consumer. The {role; parts} entries are read-only on the finalize path (Format-... only reads),
    # so a shallow array copy is sufficient; no deep clone needed. Single entry keyed by mtime => unbounded growth
    # is impossible and a rewritten transcript invalidates correctly. Fail-open: an unreadable file -> empty array.
    # mtime-resolution assumption (145 T070): the key trusts the filesystem last-write tick to advance on a real
    # rewrite. A stale hit needs DIFFERENT content at the SAME path with an IDENTICAL tick - which the hot path
    # cannot produce: the three intended hits are one in-process burst (ms apart, identical content), and two
    # distinct Stop crossings are a full agent turn apart (seconds), so the tick always advances between contents.
    # A same-tick rewrite only occurs if a writer deliberately pins the prior timestamp - not a real Stop pattern.
    [OutputType([pscustomobject[]])]
    param([Parameter()][AllowNull()][string]$TranscriptPath, [int]$MaxLines = 500)
    if ([string]::IsNullOrWhiteSpace($TranscriptPath) -or -not (Test-Path -LiteralPath $TranscriptPath -PathType Leaf)) { return @() }

    $mtime = $null
    try { $mtime = ([System.IO.File]::GetLastWriteTimeUtc($TranscriptPath)).Ticks } catch { $mtime = $null }
    $key = ('{0}|{1}|{2}' -f $TranscriptPath, [string]$mtime, [int]$MaxLines)

    $memo = $script:SpecrewTranscriptParseMemo
    if ($null -ne $memo -and [string]$memo.Key -eq $key) {
        # Cache HIT - hand back a fresh outer array so the caller can append/mutate its own list safely.
        return @($memo.Turns)
    }

    # Cache MISS - the one true parse for this key.
    $lines = @(Get-SpecrewTranscriptTailLines -Path $TranscriptPath -MaxLines $MaxLines)
    $turns = New-Object System.Collections.Generic.List[object]
    # Feature 202 iteration 002, T017 (FR-027, DA-2): each turn carries the host's own message identity, read from
    # the transcript entry itself. Claude: the entry's `promptId` - the same value the message hook receives as
    # `prompt_id` - and never the entry's own `uuid`, which is a different value. Codex: the `turn_id` of the
    # `turn_context` line that opens the turn. Copilot's entry ID is kept only as a de-duplication key for a
    # report; it is not a message identity, because Copilot's message hook never receives it.
    $codexTurnId = ''
    foreach ($l in $lines) {
        if ([string]::IsNullOrWhiteSpace($l)) { continue }
        $o = $null
        try { $o = $l | ConvertFrom-Json -Depth 40 -ErrorAction Stop } catch { $o = $null }
        $script:SpecrewTranscriptParseCount = [int]$script:SpecrewTranscriptParseCount + 1   # parse-once witness (one count per ConvertFrom-Json)
        if ($null -eq $o) { continue }
        if ([string](Get-SpecrewConversationProp $o 'type') -eq 'turn_context') {
            $tcPayload = Get-SpecrewConversationProp $o 'payload'
            $codexTurnId = if ($null -ne $tcPayload) { [string](Get-SpecrewConversationProp $tcPayload 'turn_id') } else { '' }
            continue
        }
        $rp = Get-SpecrewConversationTurnRolePartsFromObject -Object $o
        if ($null -ne $rp) {
            $messageId = [string](Get-SpecrewConversationProp $o 'promptId')
            if ([string]::IsNullOrWhiteSpace($messageId) -and [string](Get-SpecrewConversationProp $o 'type') -eq 'response_item') { $messageId = $codexTurnId }
            $entryId = ''
            $copilotData = Get-SpecrewConversationProp $o 'data'
            if ($null -ne $copilotData) { $entryId = [string](Get-SpecrewConversationProp $copilotData 'messageId') }
            if ([string]::IsNullOrWhiteSpace($entryId)) { $entryId = [string](Get-SpecrewConversationProp $o 'uuid') }
            if ([string]::IsNullOrWhiteSpace($entryId)) { $entryId = [string](Get-SpecrewConversationProp $o 'id') }
            $rp | Add-Member -NotePropertyName message_id -NotePropertyValue $messageId -Force
            $rp | Add-Member -NotePropertyName entry_id -NotePropertyValue $entryId -Force
            # ConvertFrom-Json turns an ISO timestamp into a local DateTime; keep it as UTC ISO text.
            $entryTime = Get-SpecrewConversationProp $o 'timestamp'
            $entryTimeText = if ($entryTime -is [datetime]) { $entryTime.ToUniversalTime().ToString('o') } else { [string]$entryTime }
            $rp | Add-Member -NotePropertyName timestamp -NotePropertyValue $entryTimeText -Force
            $turns.Add($rp) | Out-Null
        }
    }
    $arr = @($turns.ToArray())
    $script:SpecrewTranscriptParseMemo = [pscustomobject]@{ Key = $key; Turns = $arr }
    return @($arr)
}
# ---- End of today's reader. ----

$script:addMember = 0
function Add-Member {
    [CmdletBinding()]
    param([Parameter(ValueFromPipeline = $true)]$InputObject, [string]$NotePropertyName, $NotePropertyValue, [switch]$Force, [switch]$PassThru)
    process {
        $script:addMember++
        $InputObject | Microsoft.PowerShell.Utility\Add-Member -NotePropertyName $NotePropertyName -NotePropertyValue $NotePropertyValue -Force:$Force -PassThru:$PassThru
    }
}
$utf8 = [Text.UTF8Encoding]::new($false)
$tempRoot = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('parsed-turns-' + [guid]::NewGuid().ToString('N'))))
[IO.Directory]::CreateDirectory($tempRoot) | Out-Null
try {
    $claude = Join-Path $tempRoot 'claude.jsonl'
    $lines = [System.Collections.Generic.List[string]]::new()
    for ($i = 0; $i -lt 1300; $i++) {
        $pad = 'x' * (1700 + ($i % 37))
        switch ($i % 3) {
            0 { $lines.Add(([ordered]@{ type = 'user'; uuid = "u$i"; promptId = "p$i"; timestamp = '2026-12-12T08:00:00.000Z'; message = [ordered]@{ role = 'user'; content = @([ordered]@{ type = 'text'; text = "typed $i $pad" }) } } | ConvertTo-Json -Compress -Depth 8)) }
            1 { $lines.Add(([ordered]@{ type = 'user'; uuid = "t$i"; promptId = "p$($i - 1)"; message = [ordered]@{ role = 'user'; content = @([ordered]@{ type = 'tool_result'; tool_use_id = "tu$i"; content = "result $i $pad" }) } } | ConvertTo-Json -Compress -Depth 8)) }
            2 { $lines.Add(([ordered]@{ type = 'assistant'; uuid = "a$i"; timestamp = '2026-12-12T08:00:01.000Z'; message = [ordered]@{ role = 'assistant'; content = @([ordered]@{ type = 'text'; text = "note $i $pad" }) } } | ConvertTo-Json -Compress -Depth 8)) }
        }
    }
    $lines.Add(([ordered]@{ type = 'user'; uuid = 'meta1'; promptId = 'p-meta'; isMeta = $true; message = [ordered]@{ role = 'user'; content = 'Stop hook feedback: approved for plan' } } | ConvertTo-Json -Compress -Depth 8))
    $lines.Add(([ordered]@{ type = 'user'; uuid = 'last'; promptId = 'p-last'; timestamp = '2026-12-12T09:00:00.000Z'; message = [ordered]@{ role = 'user'; content = 'approved for plan' } } | ConvertTo-Json -Compress -Depth 8))
    [IO.File]::WriteAllText($claude, (($lines -join "`n") + "`n"), $utf8)
    $codex = Join-Path $tempRoot 'codex.jsonl'
    $codexLines = @(
        ([ordered]@{ type = 'turn_context'; payload = [ordered]@{ turn_id = 'turn-1' } } | ConvertTo-Json -Compress -Depth 8)
        ([ordered]@{ type = 'response_item'; timestamp = '2026-12-12T08:00:00Z'; payload = [ordered]@{ type = 'message'; role = 'user'; content = @([ordered]@{ type = 'input_text'; text = 'approved for plan' }) } } | ConvertTo-Json -Compress -Depth 8)
        ([ordered]@{ type = 'response_item'; payload = [ordered]@{ type = 'message'; role = 'assistant'; content = @([ordered]@{ type = 'output_text'; text = 'Recorded.' }) } } | ConvertTo-Json -Compress -Depth 8)
        ([ordered]@{ type = 'turn_context'; payload = [ordered]@{ turn_id = 'turn-2' } } | ConvertTo-Json -Compress -Depth 8)
        ([ordered]@{ type = 'response_item'; id = 'item-9'; payload = [ordered]@{ type = 'message'; role = 'user'; content = @([ordered]@{ type = 'input_text'; text = 'next' }) } } | ConvertTo-Json -Compress -Depth 8)
    )
    [IO.File]::WriteAllText($codex, (($codexLines -join "`n") + "`n"), $utf8)
    $copilot = Join-Path $tempRoot 'copilot.jsonl'
    $copilotLines = @(
        ([ordered]@{ type = 'user.message'; id = 'ev-1'; timestamp = '2026-12-12T08:00:00Z'; data = [ordered]@{ messageId = 'msg-1'; content = 'approved for plan' } } | ConvertTo-Json -Compress -Depth 8)
        ([ordered]@{ type = 'assistant.message'; id = 'ev-2'; data = [ordered]@{ content = 'Recorded.' } } | ConvertTo-Json -Compress -Depth 8)
        ([ordered]@{ type = 'user.message'; id = 'ev-3'; data = [ordered]@{ content = 'no message id here' } } | ConvertTo-Json -Compress -Depth 8)
    )
    [IO.File]::WriteAllText($copilot, (($copilotLines -join "`n") + "`n"), $utf8)

    foreach ($case in @(@{ Name = '2.5 MB Claude'; Path = $claude; HostKind = 'claude' }, @{ Name = 'Codex'; Path = $codex; HostKind = 'codex' }, @{ Name = 'Copilot'; Path = $copilot; HostKind = 'copilot' })) {
        $name = $case.Name
        Clear-SpecrewTranscriptParseMemo
        $today = @(Get-SpecrewTranscriptParsedTurnsToday -TranscriptPath $case.Path)
        Clear-SpecrewTranscriptParseMemo
        $script:addMember = 0
        $now = @(Get-SpecrewTranscriptParsedTurns -TranscriptPath $case.Path)
        $added = $script:addMember
        $todayJson = @($today | ForEach-Object { $_ | ConvertTo-Json -Compress -Depth 10 })
        $nowJson = @($now | ForEach-Object { $_ | ConvertTo-Json -Compress -Depth 10 })
        Check ($todayJson.Count -gt 0 -and $todayJson.Count -eq $nowJson.Count -and [Linq.Enumerable]::SequenceEqual([string[]]$todayJson, [string[]]$nowJson)) "${name}: the turns equal today's, in order ($($nowJson.Count) of $($todayJson.Count))"
        Check ($added -eq 0) "${name}: building the turns makes no Add-Member call (measured $added)"
        Clear-SpecrewTranscriptParseMemo
        $tailNow = Get-SpecrewConversationTail -HostKind $case.HostKind -TranscriptPath $case.Path
        $current = ${function:Get-SpecrewTranscriptParsedTurns}
        try {
            Set-Item -Path function:script:Get-SpecrewTranscriptParsedTurns -Value ${function:Get-SpecrewTranscriptParsedTurnsToday}
            Clear-SpecrewTranscriptParseMemo
            $tailToday = Get-SpecrewConversationTail -HostKind $case.HostKind -TranscriptPath $case.Path
        }
        finally { Set-Item -Path function:script:Get-SpecrewTranscriptParsedTurns -Value $current }
        Check (-not [string]::IsNullOrWhiteSpace($tailToday) -and $tailNow -ceq $tailToday) "${name}: the conversation tail is the same text whichever reader built its turns"
    }
}
finally {
    $tempPrefix = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    if (-not $tempRoot.StartsWith($tempPrefix, [StringComparison]::Ordinal)) { throw 'Fixture cleanup escaped the temporary directory.' }
    Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
}
if ($script:failures) { throw "parsed-turns-build: $script:failures failures" }
Write-Host 'parsed-turns-build: all assertions passed'
