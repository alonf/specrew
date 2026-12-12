# Feature 207 E79 part A7 (the reviewer session's ruling, 13:22 local, 12 Dec, item 3): THE ROLE/PARTS READER READS ITS
# PROPERTIES DIRECTLY. Get-SpecrewConversationTurnRolePartsFromObject runs on every transcript record a Stop reads (handover's
# conversation tail, the sender check's entry build): about 1.1 ms a record on 2.5 MB, most of it one Get-SpecrewConversationProp
# call per property read, in the reader, in the content-text reader and in the meta-flag reader it calls.
#
# For every host shape (Claude typed, tool result, assistant, meta and compaction-summary records in every spelling; Cursor;
# Codex response_item messages and non-messages, turn_context, event_msg; Copilot user and assistant messages; Antigravity
# input and planner response; hook prompts and system reminders; hook-context and queued-command attachments; missing, null,
# empty and wrong-typed properties; upper-case keys; non-object JSON; a hashtable) and for a 2.5 MB Claude transcript:
#   - the role/parts reader's output equals today's, serialised and compared record by record;
#   - the meta flag and the content text equal today's;
#   - reading every record makes no Get-SpecrewConversationProp call from the three readers.
# Today's readers are kept below, verbatim from 6ce38513d and renamed (their calls to each other renamed too), as the reference.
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

# ---- Today's readers, verbatim from 6ce38513d (ConversationCaptureAccessor.ps1), renamed: the reference. ----
function Get-SpecrewConversationTurnRolePartsFromObjectToday {
    # The pure role/parts EXTRACTION across the host schemas - the part of the per-line parse that is IDENTICAL
    # regardless of -Raw (only the later text-join differs). Takes the already-deserialized JSON object; returns
    # @{ role; parts = string[] } for a user/assistant message line, or $null for a non-message line (session
    # meta / tool / system / developer / unrecognized). No ConvertFrom-Json here - the cost is paid once upstream.
    [OutputType([pscustomobject])]
    param([Parameter()][AllowNull()]$Object)
    if ($null -eq $Object) { return $null }
    $o = $Object

    $role = $null; $parts = @()
    $typeVal = [string](Get-SpecrewConversationProp $o 'type')
    $topRole = Get-SpecrewConversationProp $o 'role'
    $msg = Get-SpecrewConversationProp $o 'message'
    $payload = Get-SpecrewConversationProp $o 'payload'
    $data = Get-SpecrewConversationProp $o 'data'
    $sourceVal = [string](Get-SpecrewConversationProp $o 'source')

    if (-not [string]::IsNullOrWhiteSpace([string]$topRole) -and $null -ne $msg) {
        # Cursor: top-level role + message.content[]
        $role = [string]$topRole
        $parts = Get-SpecrewConversationContentTextToday (Get-SpecrewConversationProp $msg 'content')
    }
    elseif ($typeVal -in @('user', 'assistant') -and $null -ne $msg) {
        # Claude: type in {user,assistant} + message.content[]
        $role = $typeVal
        $parts = Get-SpecrewConversationContentTextToday (Get-SpecrewConversationProp $msg 'content')
    }
    elseif ($typeVal -eq 'response_item' -and $null -ne $payload -and [string](Get-SpecrewConversationProp $payload 'type') -eq 'message') {
        # Codex: response_item -> payload.role + payload.content[] (input_text/output_text/text)
        $role = [string](Get-SpecrewConversationProp $payload 'role')
        $parts = Get-SpecrewConversationContentTextToday (Get-SpecrewConversationProp $payload 'content')
    }
    elseif ($typeVal -match '^(user|assistant)\.message$' -and $null -ne $data) {
        # Copilot: the TYPE prefix carries the role (data has no role field); data.content is the text string
        $role = $matches[1]
        $parts = Get-SpecrewConversationContentTextToday (Get-SpecrewConversationProp $data 'content')
    }
    elseif ($sourceVal -eq 'USER_EXPLICIT' -and $typeVal -eq 'USER_INPUT') {
        # Antigravity: explicit human turns are top-level content wrapped in <USER_REQUEST>...</USER_REQUEST>.
        $role = 'user'
        $content = [string](Get-SpecrewConversationProp $o 'content')
        $m = [regex]::Match($content, '<USER_REQUEST>\s*([\s\S]*?)\s*</USER_REQUEST>', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
        if ($m.Success) { $content = [string]$m.Groups[1].Value }
        $parts = Get-SpecrewConversationContentTextToday $content
    }
    elseif ($sourceVal -eq 'MODEL' -and $typeVal -eq 'PLANNER_RESPONSE') {
        # Antigravity: assistant planner response is top-level content.
        $role = 'assistant'
        $parts = Get-SpecrewConversationContentTextToday (Get-SpecrewConversationProp $o 'content')
    }
    else { return $null }

    if ($role -notin @('user', 'assistant')) { return $null }   # drop developer/system/tool roles
    $joinedParts = @($parts) -join "`n"
    $isMachinery = $role -eq 'user' -and ((Test-SpecrewConversationMetaFlagToday -Object $o) -or (Test-SpecrewConversationMachineryEnvelope -Text $joinedParts))
    $verdictEvidence = if ($role -ne 'user') { 'not-user' } elseif ($isMachinery) { 'machinery' } else { 'human' }
    return [pscustomobject]@{ role = $role; parts = @($parts); verdict_evidence = $verdictEvidence }
}

function Get-SpecrewConversationContentTextToday {
    # Pull text from a content value that is EITHER a plain string (copilot data.content) OR an array of
    # {type,text} parts (claude/cursor/codex content[]). Parts without a `text` field (tool_use/tool_result)
    # are skipped, so tool noise never lands in the tail.
    param([AllowNull()]$Content)
    $parts = New-Object System.Collections.Generic.List[string]
    if ($null -eq $Content) { return , $parts.ToArray() }
    if ($Content -is [string]) {
        if (-not [string]::IsNullOrWhiteSpace($Content)) { $parts.Add([string]$Content) | Out-Null }
        return , $parts.ToArray()
    }
    foreach ($c in @($Content)) {
        if ($null -eq $c) { continue }
        if ($c -is [string]) { if (-not [string]::IsNullOrWhiteSpace($c)) { $parts.Add([string]$c) | Out-Null }; continue }
        $t = Get-SpecrewConversationProp $c 'text'
        if (-not [string]::IsNullOrWhiteSpace([string]$t)) { $parts.Add([string]$t) | Out-Null }
    }
    return , $parts.ToArray()
}

function Test-SpecrewConversationMetaFlagToday {
    # Claude persists Stop-hook feedback as type=user/message.role=user with isMeta=true. Role alone is therefore
    # not evidence of human authorship. Keep this pure and tolerant of both camel/snake spellings so host schema
    # drift fails closed for the known metadata bit without teaching on the feedback's approval-shaped text.
    [OutputType([bool])]
    param([Parameter()][AllowNull()]$Object)
    if ($null -eq $Object) { return $false }
    # Feature 202 iteration 002, T017 (DA-2): a compaction summary is written as type=user with no isMeta, under the
    # /compact entry's promptId. It is the host's text, never the human's, and it routinely quotes approval lines.
    # Today the one-line rule keeps it from minting; T018 lets a phrase on its own line count, so this flag is what
    # keeps a summary out of authority from here on.
    foreach ($name in @('isMeta', 'is_meta', 'isCompactSummary', 'is_compact_summary')) {
        $value = Get-SpecrewConversationProp $Object $name
        if ($value -is [bool] -and [bool]$value) { return $true }
        if ([string]$value -match '(?i)^\s*(?:true|1)\s*$') { return $true }
    }
    return $false
}
# ---- End of today's readers. ----

# A property-helper call is counted when one of the three readers makes it.
$script:readers = @('Get-SpecrewConversationTurnRolePartsFromObject', 'Get-SpecrewConversationContentText', 'Test-SpecrewConversationMetaFlag')
$script:propCalls = 0
$script:propHelper = ${function:Get-SpecrewConversationProp}
function Get-SpecrewConversationProp {
    param([AllowNull()]$Object, [Parameter(Mandatory)][string]$Name)
    if ($script:readers -ccontains [string]@(Get-PSCallStack)[1].FunctionName) { $script:propCalls++ }
    & $script:propHelper $Object $Name
}
function ConvertTo-Comparable($Value) { if ($null -eq $Value) { return 'null' }; return (ConvertTo-Json -InputObject $Value -Compress -Depth 12) }
function J($Value) { ConvertTo-Json -InputObject $Value -Compress -Depth 12 }

$shapes = [System.Collections.Generic.List[string]]::new()
foreach ($line in @(
        # Claude
        (J ([ordered]@{ type = 'user'; message = [ordered]@{ role = 'user'; content = 'approved for plan' } }))
        (J ([ordered]@{ type = 'user'; message = [ordered]@{ role = 'user'; content = @([ordered]@{ type = 'text'; text = 'first' }, [ordered]@{ type = 'text'; text = 'second' }) } }))
        (J ([ordered]@{ type = 'user'; message = [ordered]@{ role = 'user'; content = @([ordered]@{ type = 'tool_result'; tool_use_id = 't1'; content = 'result' }) } }))
        (J ([ordered]@{ type = 'assistant'; message = [ordered]@{ role = 'assistant'; content = @([ordered]@{ type = 'text'; text = 'note' }, [ordered]@{ type = 'tool_use'; id = 'x'; name = 'Bash' }) } }))
        (J ([ordered]@{ type = 'user'; isMeta = $true; message = [ordered]@{ role = 'user'; content = 'Stop hook feedback: approved for plan' } }))
        (J ([ordered]@{ type = 'user'; is_meta = 'true'; message = [ordered]@{ role = 'user'; content = 'meta as text' } }))
        (J ([ordered]@{ type = 'user'; isCompactSummary = $true; message = [ordered]@{ role = 'user'; content = 'This session is being continued: approved for plan' } }))
        (J ([ordered]@{ type = 'user'; is_compact_summary = 1; message = [ordered]@{ role = 'user'; content = 'summary as one' } }))
        (J ([ordered]@{ type = 'user'; isMeta = $false; isCompactSummary = 'false'; message = [ordered]@{ role = 'user'; content = 'not meta' } }))
        (J ([ordered]@{ type = 'user'; isMeta = ' TRUE '; message = [ordered]@{ role = 'user'; content = 'meta padded' } }))
        (J ([ordered]@{ type = 'user'; isMeta = 0; message = [ordered]@{ role = 'user'; content = 'meta zero' } }))
        (J ([ordered]@{ type = 'user'; message = [ordered]@{ role = 'user'; content = '<hook_prompt hook_run_id="1">approved for plan</hook_prompt>' } }))
        (J ([ordered]@{ type = 'user'; message = [ordered]@{ role = 'user'; content = "<system-reminder>`nsomething`n</system-reminder>" } }))
        (J ([ordered]@{ type = 'user'; message = [ordered]@{ role = 'user'; content = '<task-notification>done</task-notification>' } }))
        (J ([ordered]@{ type = 'attachment'; parentUuid = 'u1'; attachment = [ordered]@{ type = 'hook_additional_context'; content = @('ctx') } }))
        (J ([ordered]@{ type = 'attachment'; attachment = [ordered]@{ type = 'queued_command'; prompt = 'approved for plan'; commandMode = 'prompt' } }))
        (J ([ordered]@{ type = 'system'; subtype = 'informational'; content = 'system line' }))
        (J ([ordered]@{ type = 'summary'; summary = 'a title' }))
        # Cursor
        (J ([ordered]@{ role = 'user'; message = [ordered]@{ content = @([ordered]@{ type = 'text'; text = 'cursor typed' }) } }))
        (J ([ordered]@{ role = 'assistant'; message = [ordered]@{ content = 'cursor reply' } }))
        (J ([ordered]@{ role = 'system'; message = [ordered]@{ content = 'cursor system' } }))
        (J ([ordered]@{ role = ''; message = [ordered]@{ content = 'empty role' } }))
        # Codex
        (J ([ordered]@{ type = 'turn_context'; payload = [ordered]@{ turn_id = 'turn-1' } }))
        (J ([ordered]@{ type = 'response_item'; payload = [ordered]@{ type = 'message'; role = 'user'; content = @([ordered]@{ type = 'input_text'; text = 'approved for plan' }) } }))
        (J ([ordered]@{ type = 'response_item'; payload = [ordered]@{ type = 'message'; role = 'assistant'; content = @([ordered]@{ type = 'output_text'; text = 'Recorded.' }) } }))
        (J ([ordered]@{ type = 'response_item'; payload = [ordered]@{ type = 'message'; role = 'developer'; content = @([ordered]@{ type = 'input_text'; text = 'dev' }) } }))
        (J ([ordered]@{ type = 'response_item'; payload = [ordered]@{ type = 'message'; role = 'user'; content = @([ordered]@{ type = 'input_text'; text = '<environment_context>cwd</environment_context>' }) } }))
        (J ([ordered]@{ type = 'response_item'; payload = [ordered]@{ type = 'function_call'; name = 'shell'; arguments = '{}' } }))
        (J ([ordered]@{ type = 'response_item'; payload = $null }))
        (J ([ordered]@{ type = 'event_msg'; payload = [ordered]@{ type = 'user_message'; message = 'approved for plan' } }))
        # Copilot
        (J ([ordered]@{ type = 'user.message'; id = 'ev-1'; data = [ordered]@{ messageId = 'msg-1'; content = 'approved for plan' } }))
        (J ([ordered]@{ type = 'assistant.message'; id = 'ev-2'; data = [ordered]@{ content = 'Recorded.' } }))
        (J ([ordered]@{ type = 'user.message'; data = $null }))
        (J ([ordered]@{ type = 'user.message'; data = [ordered]@{ content = $null } }))
        (J ([ordered]@{ type = 'tool.execution_start'; data = [ordered]@{ toolName = 'bash' } }))
        # Antigravity
        (J ([ordered]@{ source = 'USER_EXPLICIT'; type = 'USER_INPUT'; content = '<USER_REQUEST> approved for plan </USER_REQUEST><ADDITIONAL_METADATA>x</ADDITIONAL_METADATA>' }))
        (J ([ordered]@{ source = 'USER_EXPLICIT'; type = 'USER_INPUT'; content = 'no wrapper' }))
        (J ([ordered]@{ source = 'MODEL'; type = 'PLANNER_RESPONSE'; content = 'planned' }))
        (J ([ordered]@{ source = 'MODEL'; type = 'PLANNER_RESPONSE' }))
        # Missing, null, empty and wrong-typed
        (J ([ordered]@{ type = 'user' }))
        (J ([ordered]@{ type = 'user'; message = $null }))
        (J ([ordered]@{ type = 'user'; message = [ordered]@{ role = 'user' } }))
        (J ([ordered]@{ type = 'user'; message = [ordered]@{ role = 'user'; content = $null } }))
        (J ([ordered]@{ type = 'user'; message = [ordered]@{ role = 'user'; content = @($null, 'plain part', [ordered]@{ type = 'text'; text = $null }, [ordered]@{ type = 'text'; text = '   ' }, [ordered]@{ type = 'text' }, 7) } }))
        (J ([ordered]@{ type = 'user'; message = [ordered]@{ role = 'user'; content = @() } }))
        (J ([ordered]@{ type = 'user'; message = [ordered]@{ role = 'user'; content = [ordered]@{ type = 'text'; text = 'content as one object' } } }))
        (J ([ordered]@{ type = 'user'; message = 'a string message' }))
        (J ([ordered]@{ type = 7; message = [ordered]@{ content = 'number type' } }))
        (J ([ordered]@{ type = $null; role = $null; message = $null; payload = $null; data = $null; source = $null }))
        (J ([ordered]@{ TYPE = 'user'; MESSAGE = [ordered]@{ CONTENT = @([ordered]@{ TEXT = 'upper-case keys' }) }; ISMETA = $true }))
        '{}'
        '"just a string"'
        '42'
        '[1,2]'
        'true'
    )) { $shapes.Add($line) }

# A 2.5 MB Claude transcript, the Stop-cost walk's mix.
$big = [System.Collections.Generic.List[string]]::new()
for ($i = 0; $i -lt 1300; $i++) {
    $pad = 'x' * (1700 + ($i % 37))
    switch ($i % 4) {
        0 { $big.Add((J ([ordered]@{ type = 'user'; uuid = "u$i"; promptId = "p$i"; message = [ordered]@{ role = 'user'; content = @([ordered]@{ type = 'text'; text = "typed $i $pad" }) } }))) }
        1 { $big.Add((J ([ordered]@{ type = 'user'; uuid = "t$i"; message = [ordered]@{ role = 'user'; content = @([ordered]@{ type = 'tool_result'; tool_use_id = "tu$i"; content = "result $i $pad" }) } }))) }
        2 { $big.Add((J ([ordered]@{ type = 'assistant'; uuid = "a$i"; message = [ordered]@{ role = 'assistant'; content = @([ordered]@{ type = 'text'; text = "note $i $pad" }, [ordered]@{ type = 'tool_use'; id = "tu$i"; name = 'Bash' }) } }))) }
        3 { $big.Add((J ([ordered]@{ type = 'attachment'; parentUuid = "u$($i - 3)"; attachment = [ordered]@{ type = 'hook_additional_context'; content = @("ctx $i") } }))) }
    }
}

foreach ($case in @(@{ Name = 'every host shape'; Lines = $shapes }, @{ Name = '2.5 MB Claude'; Lines = $big })) {
    $objects = [System.Collections.Generic.List[object]]::new()
    foreach ($l in $case.Lines) { $objects.Add(($l | ConvertFrom-Json -Depth 40)) }
    if ($case.Name -ceq 'every host shape') { $objects.Add(@{ type = 'user'; message = @{ role = 'user'; content = 'a hashtable' }; isMeta = $true }); $objects.Add($null) }
    $differs = [System.Collections.Generic.List[string]]::new(); $metaDiffers = [System.Collections.Generic.List[string]]::new(); $contentDiffers = [System.Collections.Generic.List[string]]::new()
    $script:propCalls = 0
    $nowOut = foreach ($o in $objects) { , (ConvertTo-Comparable (Get-SpecrewConversationTurnRolePartsFromObject -Object $o)) }
    $nowMeta = foreach ($o in $objects) { [bool](Test-SpecrewConversationMetaFlag -Object $o) }
    $contentValues = foreach ($o in $objects) {
        if ($null -eq $o -or $o -is [System.Collections.IDictionary] -or $o -is [ValueType] -or $o -is [string] -or $o -is [array]) { continue }
        foreach ($holder in @($o.PSObject.Properties['message'], $o.PSObject.Properties['payload'], $o.PSObject.Properties['data'])) {
            if ($null -ne $holder -and $null -ne $holder.Value -and $holder.Value -isnot [string] -and $holder.Value.PSObject.Properties['content']) { , $holder.Value.content }
        }
    }
    $nowContent = foreach ($c in @($contentValues)) { , (ConvertTo-Comparable (Get-SpecrewConversationContentText $c)) }
    $calls = $script:propCalls
    for ($k = 0; $k -lt $objects.Count; $k++) {
        $today = ConvertTo-Comparable (Get-SpecrewConversationTurnRolePartsFromObjectToday -Object $objects[$k])
        if ($today -cne [string]@($nowOut)[$k]) { $differs.Add("record $k") }
        if ([bool](Test-SpecrewConversationMetaFlagToday -Object $objects[$k]) -ne [bool]@($nowMeta)[$k]) { $metaDiffers.Add("record $k") }
    }
    for ($k = 0; $k -lt @($contentValues).Count; $k++) {
        if ((ConvertTo-Comparable (Get-SpecrewConversationContentTextToday @($contentValues)[$k])) -cne [string]@($nowContent)[$k]) { $contentDiffers.Add("content $k") }
    }
    $name = $case.Name
    Check ($differs.Count -eq 0) "${name}: the role/parts reader's output equals today's for every record ($($objects.Count) records; differing: $($differs -join ', '))"
    Check ($metaDiffers.Count -eq 0 -and $contentDiffers.Count -eq 0) "${name}: the meta flag and the content text equal today's ($(@($contentValues).Count) content values; differing: $(@($metaDiffers) + @($contentDiffers) -join ', '))"
    Check ($calls -eq 0) "${name}: reading every record makes no Get-SpecrewConversationProp call from the three readers (measured $calls)"
}

if ($script:failures) { throw "role-parts-direct-read: $script:failures failures" }
Write-Host 'role-parts-direct-read: all assertions passed'
