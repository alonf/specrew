<#
.SYNOPSIS
  F-174 iteration 010 (T002): best-effort conversation capture for the rolling handover (FR-022).
.DESCRIPTION
  Resource accessor (IDesign). Reads a host session transcript - the path the Stop-hook payload hands us
  (Claude/Codex/Cursor `transcript_path`, Copilot `transcriptPath`, Cursor `CURSOR_TRANSCRIPT_PATH` env) -
  and renders a BOUNDED "Recent conversation" tail so a resuming agent on ANY hook-capable host sees recent
  dialogue, not just the git delta. The hook is otherwise transcript-blind by design; this is the additive,
  best-effort enrichment.

  FORMAT-RESILIENT 4-tier ladder (the providers explicitly warn their transcript format "is not a stable
  interface"; a schema change must DEGRADE gracefully, never break):
    Tier 1  structured per-host parse of the transcript tail (claude/codex/copilot/cursor schemas).
    Tier 2  raw bounded tail when the file is present but its schema is unrecognized (drift) - with a
            VISIBLE note so degradation is detectable, not silent.
    Tier 3  the event payload's last_assistant_message (a documented Codex payload field, immune to
            file-format drift) when the file itself is unreadable.
    Floor   an honest placeholder naming the host (no transcript exposed / antigravity has no hooks).

  Bounded by turn-count AND a HARD char cap, INDEPENDENT of session length (the handover is one file
  overwritten in place, so this never grows with the session - the cap is per-snapshot). The captured text
  is RAW dialogue for an LLM consumer, not parsed into a durable schema, so it survives format drift.

  Pure I/O + string building. StrictMode-safe property access throughout; fail-open (never throws).
#>

Set-StrictMode -Version Latest

function Get-SpecrewConditionalConjunctionPattern {
    # W73 / round-30 finding, graded BLOCKING: THE WORDS A PERSON ACTUALLY HEDGES WITH.
    #
    # The set (later|after|once|when|unless|if) lived inline in FIVE places across three files, and
    # exactly one of them - the post-delimiter branch below - also knew provided|assuming|contingent|
    # subject to. So `approved for review round, provided the tests pass` reached none of the branches
    # that would have caught it and was returned as an unconditional approval: the human said "if", the
    # ledger said "yes", and an agent could spend a round, cross a boundary, stop a campaign or reset
    # the allowance before the stated condition held.
    #
    # One pattern, one place. Adding a word here reaches every recognizer at once, which is the whole
    # reason it is a function and not a string repeated where each author happened to need it.
    return '(?:later|after|once|when|unless|if|provided|providing|assuming|contingent|subject\s+to|as\s+long\s+as|so\s+long\s+as|pending)'
}

function Test-SpecrewConditionalDeferralClause {
    # Does this clause carry a condition? -AnchoredAtStart for a delimited tail, where only the OPENING
    # of the clause can qualify the phrase; unanchored for a same-clause tail, which the callers have
    # already scoped to the approval LINE - so an instruction block on later lines is untouched and the
    # W56 shape (approval, then instructions) still mints.
    #
    # CONSERVATIVE FLOOR, and the reason is recorded at the round-approval site: this guards SPEND
    # authority, so a false negative costs the human one plain retype while a false positive spends a
    # round they conditioned. The floor is the documented posture, not an accident of this fix.
    [CmdletBinding()]
    param(
        [AllowEmptyString()][AllowNull()][string]$Text,
        [switch]$AnchoredAtStart
    )
    if ([string]::IsNullOrWhiteSpace($Text)) { return $false }
    $pattern = Get-SpecrewConditionalConjunctionPattern
    if ($AnchoredAtStart) { return [bool]($Text -match ('^\s*' + $pattern + '\b')) }
    return [bool]($Text -match ('\b' + $pattern + '\b'))
}
function Get-SpecrewConversationProp {
    # StrictMode-safe property read: the value if present on the object, else $null.
    param([AllowNull()]$Object, [Parameter(Mandatory)][string]$Name)
    if ($null -eq $Object) { return $null }
    $m = $Object.PSObject.Properties.Match($Name)
    if ($m.Count -gt 0) { return $m[0].Value }
    return $null
}

function Get-SpecrewConversationContentText {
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
    # Feature 207 E79 part A7: the part's text is read directly (Get-SpecrewConversationProp's reading, without a call a part).
    foreach ($c in @($Content)) {
        if ($null -eq $c) { continue }
        if ($c -is [string]) { if (-not [string]::IsNullOrWhiteSpace($c)) { [void]$parts.Add([string]$c) }; continue }
        $textProperty = $c.PSObject.Properties['text']
        $t = if ($null -ne $textProperty) { $textProperty.Value } else { $null }
        if (-not [string]::IsNullOrWhiteSpace([string]$t)) { [void]$parts.Add([string]$t) }
    }
    return , $parts.ToArray()
}

function Test-SpecrewConversationMetaFlag {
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
    # Feature 207 E79 part A7: read directly (Get-SpecrewConversationProp's reading, without a call a name).
    $properties = $Object.PSObject.Properties
    foreach ($name in @('isMeta', 'is_meta', 'isCompactSummary', 'is_compact_summary')) {
        $property = $properties[$name]
        $value = if ($null -ne $property) { $property.Value } else { $null }
        if ($value -is [bool] -and [bool]$value) { return $true }
        if ([string]$value -match '(?i)^\s*(?:true|1)\s*$') { return $true }
    }
    return $false
}

function Test-SpecrewConversationMachineryEnvelope {
    # Envelope-only fallback for hosts such as Codex whose hook output may be surfaced as a user-shaped text item.
    # Match the complete injected wrapper, never its inner wording: the identical inner text remains valid when a
    # human actually types it. Other system-only wrappers are excluded for the same provenance reason.
    [OutputType([bool])]
    param([Parameter()][AllowNull()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $false }
    return [bool]($Text -match '(?is)^\s*<(?:hook_prompt\b|task-notification\b|turn_aborted\b|system-reminder\b|environment_context\b)[\s\S]*</(?:hook_prompt|task-notification|turn_aborted|system-reminder|environment_context)>\s*$')
}

function Test-SpecrewTurnIsHumanVerdictEvidence {
    # Verdict readers call this instead of trusting role=user. Parsed turns carry an explicit provenance label;
    # legacy/ad-hoc turns without the label remain compatible only when they are not a known machinery envelope.
    [OutputType([bool])]
    param([Parameter()][AllowNull()]$Turn)
    if ($null -eq $Turn -or [string](Get-SpecrewConversationProp $Turn 'role') -ne 'user') { return $false }
    $evidence = [string](Get-SpecrewConversationProp $Turn 'verdict_evidence')
    if (-not [string]::IsNullOrWhiteSpace($evidence)) { return $evidence -eq 'human' }
    return -not (Test-SpecrewConversationMachineryEnvelope -Text ([string](Get-SpecrewConversationProp $Turn 'text')))
}

function Get-SpecrewHookTranscriptTailLines {
    # Feature 203 T025 (DRIFT-073): the transcript tail the hook dispatcher read once for this hook run, found through
    # SPECREW_HOOK_TRANSCRIPT_TAIL; $null whenever it cannot answer exactly what reading $Path now would, and the caller
    # reads the file itself as before: another transcript, a transcript that has grown since (a host still flushing the
    # turn), a wider byte window than was handed over, an unknown schema, or anything unreadable.
    #   -MaxBytes: the backward byte window Get-SpecrewTranscriptTailLines reads (the same clamp, the same dropped partial
    #              first line when the window starts mid-file); the lines come back as that reader returns them.
    #   -MinLines: Get-Content -Tail semantics instead - the last MinLines complete lines, answered only when the window
    #              holds that many complete lines or the whole file.
    # Feature 207 E91 (the reviewer session's ruling, 13 Dec): the hand-off is used only when its bytes are the bytes the
    # dispatcher wrote. The dispatcher puts the SHA-256 of the record and of the window into this process's environment
    # (SPECREW_HOOK_TRANSCRIPT_TAIL_META_SHA256, SPECREW_HOOK_TRANSCRIPT_TAIL_SHA256); both files sit in a shared temp
    # folder, and a same-length rewrite of the window turned a typed send-back into a captured approval. The window's
    # path and the transcript's path come only from a record whose bytes matched. A missing hash (an older dispatcher), a
    # mismatch or an unreadable file: the transcript is read directly, and the first such fallback in this process is said
    # once on standard error, where the dispatcher records it in .specrew/runtime/hook-handoff-fallbacks.jsonl.
    # The same reader lives in scripts/internal/bootstrap/ConversationCaptureAccessor.ps1 for the bootstrap side; a test
    # keeps the two identical.
    [OutputType([string[]])]
    param([AllowNull()][string]$Path, [int]$MaxBytes = 2097152, [int]$MinLines = 0)
    $metaPath = [string]$env:SPECREW_HOOK_TRANSCRIPT_TAIL
    if ([string]::IsNullOrWhiteSpace($metaPath) -or [string]::IsNullOrWhiteSpace($Path)) { return $null }
    $sha256 = { param([byte[]]$Bytes) ([Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData($Bytes))).ToLowerInvariant() }
    $unverified = {
        param([string]$Reason)
        $key = 'SpecrewHookHandoffUnverified.transcript-tail'
        if ($null -ne [System.AppDomain]::CurrentDomain.GetData($key)) { return }
        [System.AppDomain]::CurrentDomain.SetData($key, $Reason)
        [Console]::Error.WriteLine(('WARN HOOK_HANDOFF_UNVERIFIED kind=transcript-tail reason={0}: the transcript tail handed over for this hook run was not used; the transcript was read directly.' -f $Reason))
    }
    $handOver = $null
    try {
        $cached = Get-Variable -Name 'SpecrewHookTranscriptTailCache' -Scope Script -ValueOnly -ErrorAction SilentlyContinue
        $handOver = if ($null -ne $cached -and [string]$cached.meta_path -ceq $metaPath) { $cached } else { $null }
        if ($null -eq $handOver) {
            $wantMeta = ([string]$env:SPECREW_HOOK_TRANSCRIPT_TAIL_META_SHA256).Trim().ToLowerInvariant()
            $wantTail = ([string]$env:SPECREW_HOOK_TRANSCRIPT_TAIL_SHA256).Trim().ToLowerInvariant()
            $failure = $null
            $meta = $null
            $bytes = $null
            if ($wantMeta -cnotmatch '^[0-9a-f]{64}$' -or $wantTail -cnotmatch '^[0-9a-f]{64}$') { $failure = 'hash-missing' }
            elseif (-not [System.IO.File]::Exists($metaPath)) { $failure = 'unreadable' }
            else {
                $metaBytes = [System.IO.File]::ReadAllBytes($metaPath)
                if ((& $sha256 $metaBytes) -cne $wantMeta) { $failure = 'meta-mismatch' }
                else {
                    $meta = [System.Text.UTF8Encoding]::new($false).GetString($metaBytes) | ConvertFrom-Json -ErrorAction Stop
                    if ([string]$meta.schema -cne '1' -or -not [System.IO.File]::Exists([string]$meta.tail_path)) { $failure = 'unreadable' }
                    else {
                        $bytes = [System.IO.File]::ReadAllBytes([string]$meta.tail_path)
                        if ((& $sha256 $bytes) -cne $wantTail) { $failure = 'hash-mismatch' }
                    }
                }
            }
            $handOver = [pscustomobject]@{ meta_path = $metaPath; meta = $meta; bytes = $bytes; failure = $failure }
            Set-Variable -Name 'SpecrewHookTranscriptTailCache' -Scope Script -Value $handOver
        }
        if ($null -ne $handOver.failure) { & $unverified ([string]$handOver.failure); return $null }
        $meta = $handOver.meta
        if ([string]$meta.source_path -cne [System.IO.Path]::GetFullPath($Path)) { return $null }
        $sourceLength = [int64]$meta.source_length
        if (-not [System.IO.File]::Exists($Path) -or [System.IO.FileInfo]::new($Path).Length -ne $sourceLength) { return $null }
        $window = [int64]$handOver.bytes.Length
        if ($window -ne [int64]$meta.window_bytes -or $window -gt $sourceLength) { return $null }
        $bytesToRead = if ($MinLines -gt 0) { $window } else { [int64][Math]::Min($sourceLength, [int64][Math]::Max(4096, $MaxBytes)) }
        if ($bytesToRead -gt $window -or $bytesToRead -le 0) { return $null }
        $text = [System.Text.Encoding]::UTF8.GetString($handOver.bytes, [int]($window - $bytesToRead), [int]$bytesToRead)
        $parts = @($text -split "`r?`n")
        $wholeFile = ($bytesToRead -ge $sourceLength)
        if (-not $wholeFile -and $parts.Count -gt 1) { $parts = @($parts | Select-Object -Skip 1) }
        if ($MinLines -le 0) { return , @($parts) }
        if ($parts.Count -gt 0 -and $parts[-1] -eq '') { $parts = @($parts | Select-Object -First ($parts.Count - 1)) }
        if (-not $wholeFile -and $parts.Count -lt $MinLines) { return $null }
        return , @($parts | Select-Object -Last $MinLines)
    }
    catch {
        # A hand-off that could not be read is not used; a failure after it was verified is the caller's, as before.
        if ($null -eq $handOver) { & $unverified 'unreadable' }
        return $null
    }
}

function Get-SpecrewTranscriptTailLines {
    # Fast bounded tail reader for hook hot paths. Get-Content -Tail is seconds-scale on large Codex JSONL
    # transcripts on Windows; Stop hooks call this several times, so use a backward byte window and drop the
    # partial leading line when the window starts mid-file. Fail-open to the old reader if anything unexpected
    # happens.
    [OutputType([string[]])]
    param(
        [Parameter()][AllowNull()][string]$Path,
        [int]$MaxLines = 500,
        [int]$MaxBytes = 2097152
    )
    if ([string]::IsNullOrWhiteSpace($Path) -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { return @() }
    # Feature 203 T025: the tail the hook dispatcher read once for this hook run answers when it is exactly this read.
    $handedOver = Get-SpecrewHookTranscriptTailLines -Path $Path -MaxBytes $MaxBytes
    if ($null -ne $handedOver) { return @($handedOver | Select-Object -Last $MaxLines) }
    try {
        $fs = [System.IO.File]::Open($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, ([System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete))
        try {
            $length = $fs.Length
            if ($length -le 0) { return @() }
            $bytesToRead = [int64][Math]::Min($length, [int64][Math]::Max(4096, $MaxBytes))
            [void]$fs.Seek(-$bytesToRead, [System.IO.SeekOrigin]::End)
            $bytes = New-Object byte[] ([int]$bytesToRead)
            $offset = 0
            while ($offset -lt $bytesToRead) {
                $read = $fs.Read($bytes, $offset, ([int]$bytesToRead - $offset))
                if ($read -le 0) { break }
                $offset += $read
            }
            $text = [System.Text.Encoding]::UTF8.GetString($bytes, 0, $offset)
            $parts = @($text -split "`r?`n")
            if ($bytesToRead -lt $length -and $parts.Count -gt 1) {
                $parts = @($parts | Select-Object -Skip 1)
            }
            return @($parts | Select-Object -Last $MaxLines)
        }
        finally { $fs.Dispose() }
    }
    catch {
        try { return @(Get-Content -LiteralPath $Path -Tail $MaxLines -Encoding UTF8 -ErrorAction Stop) }
        catch { return @() }
    }
}

function Test-SpecrewHumanVerdictToken {
    # F-174 iteration 011 (T004, FR-026): classify a HUMAN turn's response to a boundary VERDICT packet —
    # CONSERVATIVELY. The gate-stop packet may number its choices for readability, but a bare number is never a
    # verdict: the human must type an actual "approve [X -> Y] [with instructions]" utterance, a send-back, a
    # discuss request, or a question. SAFETY RULE (the maintainer's): only IsApproval
    # when the turn CLEARLY approves; anything negated / send-back / discuss / ambiguous / a bare question -> NOT
    # an approval, so the caller records the crossing un-authorized rather than inventing one. Pure string logic;
    # never throws.
    [OutputType([pscustomobject])]
    param([Parameter()][AllowNull()][string]$Text)

    $r = [pscustomobject]@{ Action = 'none'; IsApproval = $false; IsSendBack = $false; IsDiscuss = $false; NamedBoundaries = @(); ApprovalOption = $null }
    if ([string]::IsNullOrWhiteSpace($Text)) { return $r }
    # W75 / round-31 finding, FR-010: LINE BREAKS SURVIVE, because they end the approval clause.
    #
    # Collapsing them made `approved for tasks` + newline + `Run the cleanup when the review finishes.`
    # one clause, so `when` read as a condition ON the approval and a valid boundary verdict was
    # erased - the lifecycle then waits until the human discovers they must retype it. FR-010 says a
    # leading recognized approval wins over following instruction wording, and the sibling
    # round-approval recognizer has always scoped itself to the approval LINE for exactly this reason.
    # Method rule 10's case, fourth instance: the fix existed, one reader had it, this one did not.
    #
    # Horizontal whitespace still collapses; only the line structure is kept.
    $t = ($Text -replace '[^\S\r\n]+', ' ').Trim()
    $lower = $t.ToLowerInvariant()

    $boundaryAlternation = '(?:specify|clarify|plan|tasks|before-implement|implement|review-signoff|review|retro|iteration-closeout|iteration|closeout|feature-closeout|feature)'

    # Extract any boundary the human NAMED ("X -> Y", "X → Y", "approve for <b>", "approve <b>"). Used by the
    # caller only as a cross-check AGAINST the packet marker: a named boundary that contradicts the marker makes
    # the verdict ambiguous (-> un-authorized). The marker, not this, is the primary tie.
    $named = New-Object System.Collections.Generic.List[string]
    foreach ($m in [regex]::Matches($lower, ('\b' + $boundaryAlternation + '\b'))) {
        if ($named -notcontains $m.Value) { $named.Add($m.Value) | Out-Null }
    }
    $r.NamedBoundaries = $named.ToArray()

    # T004 / FR-010 - A LEADING RECOGNIZED APPROVAL PHRASE WINS OVER ANY INSTRUCTION WORDING THAT FOLLOWS,
    # so this is tested BEFORE the send-back / discuss / question clauses below.
    #
    # Those clauses scan the WHOLE utterance, which is right when there is no clear approval to anchor on and
    # wrong the moment there is: "approved for before-implement - then discuss prompt 2 with me" classified as
    # DISCUSS, "approved for tasks, and send back the draft doc" as SEND-BACK. Each recorded the crossing
    # un-authorized, and the human then had to re-approve while avoiding a vocabulary nobody had told them
    # about - the iteration-011 reproductions this ordering exists to close.
    #
    # This is a rule about what FOLLOWS a clear approval, NEVER a relaxation of what counts as one. The
    # anchoring below is unchanged and remains the mention/quote/teaching firewall ("reply with approved...",
    # quoted examples, bare numbers, bare "yes" all still fall through), and two guards still apply - but to
    # the APPROVAL CLAUSE rather than to the trailing instructions:
    #   - an interrogative approval clause ("approve?") is deliberation, not authorization (FR-026 / SC-013),
    #     while a trailing question after a declarative approval is an ordinary follow-up;
    #   - a DEFERRED approval clause ("approve once the tests pass") is still not an approval.
    # "RECOGNIZED APPROVAL PHRASE" is narrower than "a sentence starting with the word approve", and the
    # difference is the whole safety margin. What may follow the approval verb is a CLOSED set: nothing, a
    # clause delimiter, `for <boundary>` / `<boundary>`, or `with instructions` / `as-is`. An arbitrary object
    # after the verb - "Approve the idea, but send back the diagram" - is NOT the phrase the packet asks for;
    # it approves some THING while disposing of the verdict differently, so it falls through to the
    # whole-utterance clauses and lands on send-back exactly as before. `?` is deliberately absent from the
    # delimiters, so "approve?" is still deliberation rather than authorization.
    $approvalAnchor = '^\s*(?:(?:option\s*)?([12])\s*[.):\-–—]\s*)?(?:(?:yes|confirmed)\s*[,;:\-–—]\s*)?(?:(?:i|we)\s+)?approv(?:e|ed|es)\b'
    $leadingApproval = [regex]::Match($lower, $approvalAnchor)
    $lineParts = [regex]::new('\r\n|\n|\r').Split($t, 2)
    if ($leadingApproval.Success -and $lineParts.Count -ge 2 -and -not [string]::IsNullOrWhiteSpace([string]$lineParts[1])) {
        # A VERDICT IS ONE LINE (PRED-BETA4-022). The leading clause of this message is an approval and the
        # message continues past its first line into content - a pasted transcript, a block of prose,
        # anything. The clause was never the whole act. Refused by reason, so the capture can disclose it
        # and the human retypes one line; never minted on the strength of its first line.
        $r.Action = 'refused-multi-line'
        return $r
    }
    if ($leadingApproval.Success) {
        $afterApproval = $lower.Substring($leadingApproval.Length)
        # Round-12 finding (DRIFT-199-I001-120): the interrogative rule binds BEFORE EITHER approval
        # return, not only in the fallback. "Approve plan? I am still deciding." satisfied the
        # recognized closed set through the boundary name and returned approval without ever meeting
        # the round-11 guard below.
        #
        # Round-13 finding (DRIFT-199-I001-122): and the test is scoped to the APPROVAL CLAUSE by the
        # SAME instruction-delimiter split the boundary extraction uses below - the round-12 version
        # scanned to the first sentence punctuation, straight past a spaced dash, so "approved for
        # tasks — can you also update the changelog?" read as interrogative and a valid approval was
        # erased. The clause is what can be a question; what follows a delimiter is instruction
        # wording, and a question there is an ordinary follow-up ("approved for implement. should I
        # also update the changelog?" was already safe via the period for the same reason).
        $interrogativeApprovalClause = ([regex]::Split($afterApproval, '[,.;:]|\s[-–—]\s|\r?\n', 2))[0].Contains('?')
        $isRecognizedPhrase = (-not $interrogativeApprovalClause) -and (
            [string]::IsNullOrWhiteSpace($afterApproval) -or
            $afterApproval -match '^\s*[,.;:]' -or
            $afterApproval -match '^\s+[-–—]\s' -or
            $afterApproval -match ('^\s+(?:for\s+)?' + $boundaryAlternation + '\b') -or
            $afterApproval -match '^\s+(?:with\s+instructions?\b|as[-\s]is\b)'
        )

        # The APPROVAL CLAUSE is everything up to the first instruction delimiter. Boundary names are read from
        # it and from nowhere else: scanning the whole utterance let ordinary prose - "approved for tasks - the
        # plan looks good and the review list is fine" - name three boundaries, contradict the packet marker,
        # and turn a clear verdict ambiguous, which the caller records as un-authorized. A hyphen counts as a
        # delimiter only when SPACED, or `before-implement` and `review-signoff` would be cut in half; `->` is
        # not one either, so "approve plan -> tasks" still names the crossing's BOTH ends.
        $clause = ([regex]::Split($afterApproval, '[,.;:]|\s[-–—]\s|\r?\n', 2))[0]

        # A deferral inside the CLAUSE still defers ("approve once the tests pass") - the conservative floor is
        # unchanged. After a delimiter the same word is ordinary instruction wording and no longer blocks.
        # Round-20 finding (DRIFT-199-I001-131): if belongs to the deferral set here too. The SPEND
        # recognizers were taught the full set in round 14; this recognizer - the one that authorizes
        # BOUNDARY CROSSINGS, the highest-stakes authority in the system - kept the five-word list, so
        # "approved for tasks if the tests pass" crossed immediately on a condition the human attached.
        # Method rule 6's own demand, missed in the file that mattered most.
        $deferred = Test-SpecrewConditionalDeferralClause -Text $clause
        # Round-20 (DRIFT-199-I001-131), the second half: a condition can sit just PAST the
        # delimiter - "approved for plan, if you have time" - where the clause scan cannot see it,
        # while an instruction that merely CONTAINS a deferral word - "approved for tasks, and send
        # back the draft doc when you are done" - must still approve. The distinguishing feature is
        # grammatical, not positional: a conditional CONJUNCTION opening the trailing clause governs
        # the approval, whereas a deferral word buried inside an instruction does not.
        $tailParts = [regex]::Split($afterApproval, '[,.;:]|\s[-–—]\s', 2)
        if (@($tailParts).Count -gt 1) {
            # Round-21 finding (DRIFT-199-I001-132): MODIFIERS DO NOT DISARM A CONDITION. The
            # round-20 check matched a conditional only at the very START of the trailing clause, so
            # the commonest English forms - "only if", "but only if", "and only after" - passed with
            # a clean pre-delimiter clause. Leading modifiers are stripped before the test; the
            # conjunction still has to OPEN what remains, which is what keeps an instruction that
            # merely contains a deferral word ("and send back the draft doc when you are done") an
            # approval.
            $trailingClause = ([string]$tailParts[1]).TrimStart()
            while ($trailingClause -match '^(?:but|only|just|and|then|also|please|strictly)\s+') {
                $trailingClause = ($trailingClause -replace '^(?:but|only|just|and|then|also|please|strictly)\s+', '').TrimStart()
            }
            if (Test-SpecrewConditionalDeferralClause -Text $trailingClause -AnchoredAtStart) {
                $deferred = $true
            }
        }

        if ($isRecognizedPhrase -and -not $deferred) {
            $clauseBoundaries = New-Object System.Collections.Generic.List[string]
            foreach ($m in [regex]::Matches($clause, ('\b' + $boundaryAlternation + '\b'))) {
                if ($clauseBoundaries -notcontains $m.Value) { $clauseBoundaries.Add($m.Value) | Out-Null }
            }
            # Assigned through if/else STATEMENTS, never `$(... else { @() })`: a subexpression enumerates an
            # empty array to NOTHING, so that form assigns $null and a caller counting @($null) sees ONE
            # element - a phantom named boundary that would contradict the marker and make a clean verdict
            # ambiguous. The bug this comment describes was caught by its own fixture, not by review.
            if ($clauseBoundaries.Count -gt 0) { $r.NamedBoundaries = $clauseBoundaries.ToArray() }
            else { $r.NamedBoundaries = @() }

            if ($leadingApproval.Groups[1].Success) { $r.ApprovalOption = [int]$leadingApproval.Groups[1].Value }
            $r.IsApproval = $true; $r.Action = 'approve'; return $r
        }
        # Round-20 (DRIFT-199-I001-131): a RECOGNIZED phrase whose clause is DEFERRED returns here
        # rather than falling through to the generic fallback below. That fallback's own deferral
        # window reaches only 16 characters past the verb, so a longer boundary name - "approved for
        # before-implement if the lanes are green" - pushed the condition out of range and the
        # utterance was approved after this branch had already judged it conditional. The
        # conservative floor belongs to whichever branch recognized the phrase.
        if ($deferred) { return $r }
    }

    # Send-back / reject FIRST: a turn that says "send back" (even alongside praise) is NOT an approval.
    # F-174 iter-11 (review-signoff P7-1): the "changes needed/required/requested" clause must NOT fire on a
    # NEGATED change clause - "approved, no changes needed" / "no further changes required" are APPROVALS, not
    # send-backs. The negative lookbehind (variable-length, .NET-supported) rejects the clause when a negation
    # word precedes "changes" within the same sentence; an affirmative "changes needed" still trips send-back.
    if ($lower -match '\bsend\s*back\b' -or $lower -match '\breject(ed|ing)?\b' -or $lower -match '(?<!\b(?:no|zero|without|nothing|none|not)\b[^.!?]{0,20})\bchanges?\s+(needed|required|requested)\b') {
        $r.IsSendBack = $true; $r.Action = 'send-back'; return $r
    }
    # Discuss a specific prompt — NOT an authorization (discussion is not approval).
    if ($lower -match '\bdiscuss\b' -or $lower -match '\bprompt\s*#?\d') {
        $r.IsDiscuss = $true; $r.Action = 'discuss'; return $r
    }
    # Negated / deferred approval -> NOT an approval (defends "do not approve", "not yet", "hold off ... approve").
    if ($lower -match "\b(do\s*not|don'?t|never|not\s+yet|hold\s+off|wait|stop)\b[^.!?]{0,24}\bapprov") { return $r }
    if ($lower -match ("\bapprov\w*\b[^.!?]{0,16}\b" + (Get-SpecrewConditionalConjunctionPattern) + "\b")) { return $r }
    # F-174 iter-11 (review-signoff P3-1, INTEGRITY): a verdict approval is imperative/declarative, NEVER a
    # question. An approve-bearing INTERROGATIVE ("approve?", "is this ready to approve?", "can you explain
    # before I approve?", "should I approve this or not?") is deliberation, not authorization - reject it so the
    # Stop-hook capture can NEVER fabricate an approval the human did not actually give (FR-026 / SC-013).
    if ($t.EndsWith('?')) { return $r }
    # CLEAR approval: the utterance itself STARTS with approve/approved (optionally "I/we", a confirming "yes -",
    # or a numbered LABEL followed by the explicit words). Anchoring is the mention/quote/teaching firewall:
    # "if you already approved", "reply with approved...", quoted examples, and bare numbers do not match.
    # "start"/"proceed"/"continue"/"ok"/bare "yes" remain too ambiguous and fall to pending.
    $approvalUtterance = [regex]::Match(
        $lower,
        '^\s*(?:(?:option\s*)?([12])\s*[.):\-\u2013\u2014]\s*)?(?:(?:yes|confirmed)\s*[,;:\-\u2013\u2014]\s*)?(?:(?:i|we)\s+)?approv(?:e|ed|es)\b'
    )
    if ($approvalUtterance.Success) {
        # Round-11 finding (DRIFT-199-I001-118): the interrogative rule binds to the CLAUSE the
        # approval verb sits in, not just to the utterance's last character. "Approve? I am still
        # deciding." sailed past the ends-with-? guard above - the question mark closed the approval
        # clause, not the utterance - and this fallback then converted the human's explicit
        # uncertainty into authorization. Round-13 (DRIFT-199-I001-122) scoped the test to the same
        # instruction-delimiter split the recognized branch uses: the round-12 form scanned to the
        # first sentence punctuation, straight past a spaced dash or comma, so a trailing question
        # after a delimited approval ("approved, and could you rerun the lanes after?") erased the
        # approval. What can be a question is the clause; after a delimiter it is a follow-up.
        $afterAnchor = $lower.Substring($approvalUtterance.Length)
        if (([regex]::Split($afterAnchor, '[,.;:]|\s[-–—]\s', 2))[0].Contains('?')) { return $r }
        if ($approvalUtterance.Groups[1].Success) { $r.ApprovalOption = [int]$approvalUtterance.Groups[1].Value }
        $r.IsApproval = $true; $r.Action = 'approve'; return $r
    }
    return $r
}

function Get-SpecrewCapturedVerdictText {
    # Keep the canonical boundary prefix that the authorization writer validates, but do not discard binding
    # instructions from the human's verdict. A direct "approved for <boundary>" keeps its suffix byte-for-byte;
    # other clear instruction-bearing approval forms are normalized behind an explicit delimiter. Non-instruction
    # variants retain the historical canonical-only representation.
    [OutputType([string])]
    param(
        [Parameter()][AllowNull()][string]$HumanText,
        [Parameter(Mandatory = $true)][string]$ToBoundary
    )

    $canonical = "approved for $ToBoundary"
    if ([string]::IsNullOrWhiteSpace($HumanText)) { return $canonical }
    $text = $HumanText.Trim()
    $approval = [regex]::Match(
        $text,
        '(?is)^\s*(?:(?:option\s*)?[12]\s*[.):\-\u2013\u2014]\s*)?(?:(?:yes|confirmed)\s*[,;:\-\u2013\u2014]\s*)?(?:(?:i|we)\s+)?approv(?:e|ed|es)\b(?<tail>[\s\S]*)$'
    )
    if (-not $approval.Success) { return $canonical }

    $tail = [string]$approval.Groups['tail'].Value
    $forBoundary = [regex]::Match(
        $tail,
        ('(?is)^\s+for\s+' + [regex]::Escape($ToBoundary) + '\b(?<suffix>[\s\S]*)$')
    )
    if ($forBoundary.Success) {
        $suffix = [string]$forBoundary.Groups['suffix'].Value
        return $(if ([string]::IsNullOrWhiteSpace($suffix)) { $canonical } else { $canonical + $suffix })
    }

    if ($tail -match '(?is)\bwith\s+instructions?\b|[,;:\-\u2013\u2014]\s*\S') {
        return ($canonical + ' — ' + $tail.Trim())
    }
    return $canonical
}

function Test-SpecrewBoundaryPacketLikeText {
    # Markerless fallback is allowed only when the preceding assistant turn looks like the re-entry packet the
    # human was approving. This is intentionally structural and bounded, not a full prose validator.
    [OutputType([bool])]
    param(
        [Parameter()][AllowNull()][string]$Text,
        [Parameter()][AllowNull()][string]$ApprovalPhrase
    )
    if ([string]::IsNullOrWhiteSpace($Text)) { return $false }
    $headers = @(
        'What I Just Did',
        'Why I Stopped',
        'What Needs Your Review',
        'What Happens Next',
        'Discussion Prompts',
        'What I Need From You'
    )
    $score = 0
    foreach ($h in $headers) {
        if ($Text -match ('(?im)^\s*#{1,6}\s*' + [regex]::Escape($h) + '\b')) { $score++ }
    }
    if ($score -ge 4) { return $true }
    if (-not [string]::IsNullOrWhiteSpace($ApprovalPhrase) -and
        $Text -match '(?i)\bWhat\s+I\s+Need\s+From\s+You\b' -and
        $Text -match [regex]::Escape($ApprovalPhrase)) {
        return $true
    }
    return $false
}

function Find-SpecrewPendingVerdictFallbackCandidate {
    # Pure candidate evaluator for the currently-disabled markerless fallback. Keeping this separate lets the
    # machinery/tokenizer/order/cursor contract be proved before re-enable: the pending cursor, an earlier packet
    # that explicitly names that cursor's approval phrase, and a later genuine human verdict must all agree.
    [OutputType([pscustomobject])]
    param(
        [Parameter()][AllowNull()][object[]]$Turns,
        [Parameter()][AllowNull()]$Pending
    )

    $result = [pscustomobject]@{ Found = $false; FromBoundary = $null; ToBoundary = $null; VerdictText = $null; HumanText = $null; Reason = 'no-pending-state' }
    if ($null -eq $Turns -or @($Turns).Count -eq 0) { $result.Reason = 'no-turns'; return $result }
    if ($null -eq $Pending -or -not [bool]$Pending.HasPendingVerdict) { return $result }

    $pendingFromMarker = [string]$Pending.PendingFromMarkerBoundary
    $pendingToMarker = [string]$Pending.PendingToMarkerBoundary
    $pendingFrom = [string]$Pending.PendingFromBoundary
    $pendingTo = [string]$Pending.PendingToBoundary
    if ([string]::IsNullOrWhiteSpace($pendingFromMarker) -or [string]::IsNullOrWhiteSpace($pendingToMarker) -or [string]::IsNullOrWhiteSpace($pendingTo)) {
        $result.Reason = 'pending-state-incomplete'
        return $result
    }

    $approvalPhrase = ('approved for {0}' -f $pendingToMarker)
    $pendingSet = @($pendingFromMarker, $pendingToMarker, $pendingFrom, $pendingTo) | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | Select-Object -Unique

    for ($i = @($Turns).Count - 1; $i -ge 0; $i--) {
        $turn = $Turns[$i]
        if (-not (Test-SpecrewTurnIsHumanVerdictEvidence -Turn $turn)) { continue }
        $humanText = [string]$turn.text
        $verdict = Test-SpecrewHumanVerdictToken -Text $humanText
        if (-not $verdict.IsApproval) {
            if ($verdict.IsSendBack) { $result.Reason = 'not-approval:send-back'; return $result }
            if ($verdict.IsDiscuss) { $result.Reason = 'not-approval:discuss'; return $result }
            continue
        }

        $named = @($verdict.NamedBoundaries)
        $approveForMatches = @([regex]::Matches($humanText.ToLowerInvariant(), '\bapprov\w*\s+for\s+(specify|clarify|plan|tasks|before-implement|implement|review-signoff|review|retro|iteration-closeout|feature-closeout)\b') | ForEach-Object {
                Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$_.Groups[1].Value)
            } | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
        if ($approveForMatches.Count -gt 0 -and ($approveForMatches -notcontains $pendingToMarker)) {
            $result.Reason = 'named-boundary-contradicts-pending'
            return $result
        }
        if ($named.Count -gt 0 -and @($named | Where-Object { $pendingSet -contains $_ }).Count -eq 0) {
            $result.Reason = 'named-boundary-contradicts-pending'
            return $result
        }

        $priorAssistant = $null
        for ($j = $i - 1; $j -ge 0; $j--) {
            if ([string]$Turns[$j].role -eq 'assistant') { $priorAssistant = [string]$Turns[$j].text; break }
        }
        if ([string]::IsNullOrWhiteSpace($priorAssistant)) {
            $result.Reason = 'candidate-predates-packet'
            return $result
        }

        $packetLike = Test-SpecrewBoundaryPacketLikeText -Text $priorAssistant -ApprovalPhrase $approvalPhrase
        $packetNamesPending = $priorAssistant -match [regex]::Escape($approvalPhrase)
        if (-not $packetLike -or -not $packetNamesPending) {
            $result.Reason = 'packet-cursor-mismatch'
            return $result
        }

        $result.Found = $true
        $result.FromBoundary = $pendingFromMarker
        $result.ToBoundary = $pendingToMarker
        $result.VerdictText = Get-SpecrewCapturedVerdictText -HumanText $humanText -ToBoundary $pendingToMarker
        $result.HumanText = $humanText
        $result.Reason = 'captured-pending-artifact-fallback'
        return $result
    }

    $result.Reason = 'no-clear-human-approval'
    return $result
}

function Get-SpecrewPendingVerdictFallbackCapture {
    # Preferred capture is marker-bound. This fallback covers weak hosts/models that rendered a boundary packet but
    # dropped/mis-targeted the invisible marker. It still requires a real human approval and binds only to the single
    # pending crossing computed from start-context.json; the agent never supplies the boundary being authorized.
    [OutputType([pscustomobject])]
    param(
        [Parameter()][AllowNull()][object[]]$Turns,
        [Parameter()][AllowNull()][string]$ProjectRoot
    )

    $result = [pscustomobject]@{ Found = $false; FromBoundary = $null; ToBoundary = $null; VerdictText = $null; HumanText = $null; Reason = 'no-pending-state' }
    if ($null -eq $Turns -or @($Turns).Count -eq 0) { $result.Reason = 'no-turns'; return $result }
    if ([string]::IsNullOrWhiteSpace($ProjectRoot) -or -not (Get-Command Get-SpecrewPendingVerdictState -ErrorAction SilentlyContinue)) { return $result }

    $pending = $null
    try { $pending = Get-SpecrewPendingVerdictState -ProjectRoot $ProjectRoot } catch { $pending = $null }
    if ($null -eq $pending -or -not [bool]$pending.HasPendingVerdict) { return $result }

    # INTERIM MITIGATION (maintainer instruction at the iteration-002 closeout verdict,
    # 2026-07-11, DEC-198-GOV-003): the pending-artifact fallback is DISABLED. It fabricated
    # two authorizations in one day - both ~37s after a packet render, during the agent's own
    # stop cycle, pairing a machinery/stale turn with the pending artifact's synthesized
    # approval phrase - while the human's actual replies were send-backs. Marker-bound capture
    # stays active: an uncaptured verdict now costs one re-confirm keystroke instead of a
    # fabricated authorization. This return sits AFTER the cheap guards so the reason taxonomy
    # stays honest: 'disabled' is reported only when a live pending crossing was actually
    # declined. Re-enable ONLY when the fallback redesign passes its acceptance criteria
    # (machinery-turn exclusion, tokenizer tightening, temporal-ordering guard, and the
    # exact-sequence regression fixtures - the iteration-003 capture-integrity tasks).
    # The pure evaluator below is exercised directly until the remaining fixture/correction-door gate is complete.
    $result.Reason = 'fallback-capture-disabled-interim'
    return $result

    return (Find-SpecrewPendingVerdictFallbackCandidate -Turns $Turns -Pending $pending)
}

function Resolve-SpecrewBoundaryVerdictText {
    # Co-review round 8 (iteration 002, FR-029): a boundary approval takes the form every other typed approval takes. On a
    # host that marks pastes, the human's own text is what lies outside every paste, so 'approved for before-implement' on
    # its own line above or below a paste is the approval, as it is for a review round. When the approval form names a
    # reason to refuse (a quoted menu, a qualified message, a host envelope), or cannot be read, the message is left as it
    # came, and the verdict reader's own rules refuse it as before. Hosts that mark no pastes get the message unchanged.
    [OutputType([string])]
    param([AllowNull()][AllowEmptyString()][string]$Text, [AllowNull()][string]$HostKind)
    if ([string]::IsNullOrWhiteSpace($Text) -or [string]::IsNullOrWhiteSpace($HostKind) -or
        -not (Get-Command Resolve-SpecrewApprovalForm -ErrorAction SilentlyContinue)) { return [string]$Text }
    $form = $null
    try { $form = Resolve-SpecrewApprovalForm -Text $Text -HostKind $HostKind } catch { $form = $null }
    if ($null -eq $form -or -not [string]::IsNullOrWhiteSpace([string]$form.Reason)) { return [string]$Text }
    return [string]$form.Text
}

function Test-SpecrewVerdictNamesBoundary {
    # Feature 203 T005 (FR-020): does a verdict's named boundary list include this boundary, reading aliases as one
    # boundary (`review` is `review-signoff`)? A verdict approves the boundary it is going TO. Accepting the "from" end
    # too let `approved for tasks`, retyped while tasks -> before-implement waits, cross before-implement.
    [OutputType([bool])]
    param([AllowNull()][string[]]$Named, [AllowNull()][string[]]$Boundary)
    $canon = {
        param([string]$b)
        $v = ([string]$b).Trim().ToLowerInvariant()
        if (Get-Command Normalize-SpecrewCanonicalBoundaryType -ErrorAction SilentlyContinue) {
            try { $v = [string](Normalize-SpecrewCanonicalBoundaryType -Boundary $v) } catch { $null = $_ }
        }
        $v
    }
    $targets = @(@($Boundary) | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | ForEach-Object { & $canon ([string]$_) })
    foreach ($name in @($Named)) {
        if ([string]::IsNullOrWhiteSpace([string]$name)) { continue }
        if ($targets -ccontains (& $canon ([string]$name))) { return $true }
    }
    return $false
}

function Get-SpecrewPromptEntryBoundaryVerdict {
    # W45 (2026-08-22): CAPTURE THE VERDICT BEFORE THE TURN STARTS, EVEN WITH NO TRANSCRIPT.
    #
    # Verdict capture required a transcript, and on hosts whose prompt event carries no transcript path
    # (Copilot's userPromptSubmitted) the prompt-entry call bailed 'no-transcript' - so capture landed
    # only at Stop, AFTER the turn that was processing the verdict. Observed cost on Copilot: the human
    # typed the phrase, the session read start-context mid-turn, saw the crossing unauthorized, and
    # asked AGAIN - one wasted approval cycle and a confused human, at every boundary.
    #
    # This is the W44 round-approval shape applied to verdicts: the prompt event's own text is the
    # evidence. The prompt IS the human's typed turn, delivered by the host at the moment they typed it
    # - the same trust the partial-signoff, workshop-repair and round-approval writers already extend to
    # exactly this channel. The boundary tie comes from the DETERMINISTIC pending-crossing state on
    # disk, not from a transcript packet marker.
    #
    # THIS IS NOT THE DISABLED PENDING-ARTIFACT FALLBACK (DEC-198-GOV-003). That fallback paired STALE
    # TRANSCRIPT turns with the pending artifact during the agent's own stop cycle - the two
    # fabrications it produced both fired ~37s after a packet render, on machinery turns. Here the text
    # is the live prompt: it cannot be stale, cannot be the agent's, and cannot be a re-read of an
    # earlier turn, because the host hands it over exactly once, when the human submits it. Every
    # conservatism the tokenizer enforces still applies. A transcript-bearing host reaches this path only
    # when the waiting crossing's packet has left the tail (Feature 203 T005, Get-SpecrewOutOfTailPromptVerdict),
    # and then with -RequireNamedTarget and only for a packet this session verifiably showed.
    [OutputType([pscustomobject])]
    param(
        [Parameter()][AllowNull()][string]$ProjectRoot,
        [Parameter()][AllowNull()][string]$LastUserMessage,
        [Parameter()][AllowNull()][string]$HostKind,
        # Feature 203 T005 (FR-019): the reply must name the crossing's target boundary, because no packet is in view.
        [switch]$RequireNamedTarget
    )

    $result = [pscustomobject]@{ Found = $false; FromBoundary = $null; ToBoundary = $null; VerdictText = $null; HumanText = $null; Reason = 'no-prompt' }
    if ([string]::IsNullOrWhiteSpace($LastUserMessage)) { return $result }
    $text = ([string]$LastUserMessage).Trim()
    $text = $text -replace '(?is)^\s*<USER_REQUEST>\s*', '' -replace '(?is)\s*</USER_REQUEST>\s*$', ''
    $text = $text.Trim()
    if (Test-SpecrewConversationMachineryEnvelope -Text $text) { $result.Reason = 'machinery-envelope'; return $result }
    $text = Resolve-SpecrewBoundaryVerdictText -Text $text -HostKind $HostKind

    if ([string]::IsNullOrWhiteSpace($ProjectRoot) -or -not (Get-Command Get-SpecrewPendingVerdictState -ErrorAction SilentlyContinue)) {
        $result.Reason = 'no-pending-state'
        return $result
    }
    $pending = $null
    try { $pending = Get-SpecrewPendingVerdictState -ProjectRoot $ProjectRoot } catch { $pending = $null }
    if ($null -eq $pending -or -not [bool]$pending.HasPendingVerdict) { $result.Reason = 'no-pending-state'; return $result }
    $pendingFromMarker = [string]$pending.PendingFromMarkerBoundary
    $pendingToMarker = [string]$pending.PendingToMarkerBoundary
    if ([string]::IsNullOrWhiteSpace($pendingFromMarker) -or [string]::IsNullOrWhiteSpace($pendingToMarker)) {
        $result.Reason = 'pending-state-incomplete'
        return $result
    }

    $verdict = Test-SpecrewHumanVerdictToken -Text $text
    if (-not $verdict.IsApproval) {
        # The conservative floor is unchanged: send-back, discuss, negation, deferral, question and
        # ambiguity all fall to NOT-approval, and the crossing stays un-authorized until re-asked.
        $result.Reason = ("not-approval:{0}" -f $verdict.Action)
        return $result
    }
    # Feature 203 T004 (DA-3): the phrase starts the message, as Resolve-SpecrewTypedAct requires. The token reader alone
    # took 'I approved for tasks yesterday' as an approval of the waiting crossing; the boundary writer refused it, and
    # the human was then told a verdict they never gave had failed to record.
    if ($text.TrimStart() -notmatch '^(?i)approv(?:e|ed)\b') {
        $result.Reason = 'not-standalone'
        return $result
    }

    # Feature 203 T005 (FR-020): another authority family's act answers its own writer, not this crossing: `approved for
    # review round` reads the boundary `review`, and `approved for allowance reset` names none.
    if (Get-Command Get-SpecrewTypedAuthorityShape -ErrorAction SilentlyContinue) {
        $otherFamily = $null
        try { $otherFamily = Get-SpecrewTypedAuthorityShape -Text $text } catch { $otherFamily = $null }
        if ($null -ne $otherFamily) {
            $result.Reason = 'other-authority-family'
            return $result
        }
    }

    # Contradiction cross-check against the ONE pending crossing - the same rule the marker path
    # applies. A human who named a different boundary makes the tie ambiguous -> un-authorized.
    $named = @($verdict.NamedBoundaries)
    if ($named.Count -gt 0) {
        if (-not (Test-SpecrewVerdictNamesBoundary -Named $named -Boundary @($pendingToMarker, [string]$pending.PendingToBoundary))) {
            $result.Reason = 'named-boundary-contradicts-pending'
            return $result
        }
    }
    elseif ($RequireNamedTarget) {
        $result.Reason = 'no-named-target'
        return $result
    }

    $result.Found = $true
    $result.FromBoundary = $pendingFromMarker
    $result.ToBoundary = $pendingToMarker
    $result.VerdictText = Get-SpecrewCapturedVerdictText -HumanText $text -ToBoundary $pendingToMarker
    $result.HumanText = $text
    $result.Reason = 'captured-prompt-entry'
    return $result
}

function Get-SpecrewBoundaryLineDisagreement {
    # Feature 207 E103: THE MARKER IS INVISIBLE, THE LINE ABOVE IT IS WHAT THE HUMAN READ. A packet ends with
    # `Boundary: <from> -> <to>`, then its marker. Returns the visible `<from> -> <to>` when that line names another
    # boundary than the marker, else $null - also when the packet has no such line, as packets from before this rule.
    [OutputType([string])]
    param([AllowNull()][AllowEmptyString()][string]$Text, [int]$MarkerIndex, [string]$FromBoundary, [string]$ToBoundary)
    if ([string]::IsNullOrEmpty($Text) -or $MarkerIndex -le 0 -or $MarkerIndex -gt $Text.Length) { return $null }
    $above = @($Text.Substring(0, $MarkerIndex) -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -and $_ -cne '<!--' })
    if ($above.Count -eq 0) { return $null }
    $line = [regex]::Match($above[-1].Trim('*', '_', '`', ' '), '^Boundary:[*_]*\s*([a-z-]+)\s*(?:->|→|to)\s*([a-z-]+)$', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
    if (-not $line.Success) { return $null }
    $canonical = { param([string]$Name) $v = $Name.Trim().ToLowerInvariant(); if (Get-Command Normalize-SpecrewCanonicalBoundaryType -ErrorAction SilentlyContinue) { try { $v = [string](Normalize-SpecrewCanonicalBoundaryType -Boundary $v) } catch { $null = $_ } }; $v }
    if ((& $canonical $line.Groups[1].Value) -ceq (& $canonical $FromBoundary) -and (& $canonical $line.Groups[2].Value) -ceq (& $canonical $ToBoundary)) { return $null }
    return ('{0} -> {1}' -f $line.Groups[1].Value.ToLowerInvariant(), $line.Groups[2].Value.ToLowerInvariant())
}

function Get-SpecrewCapturedBoundaryVerdict {
    # F-174 iteration 011 (T004, FR-026): read the host transcript for the human's verdict on a rendered boundary
    # VERDICT packet. The verdict is tied to a boundary ONLY via the packet's stable machine marker
    # <!-- SPECREW-VERDICT-BOUNDARY: <from> -> <to> --> (T002 / the gate-stop skill emits it; it is an HTML
    # comment, invisible in the rendered markdown, present in the transcript). NO marker -> NO capture (the human
    # re-confirms via the pending surface). Newer marker/response pairs normally win, but a newer packet with no
    # response yet must NOT hide an earlier approved packet: the Stop hook records approvals only at end-of-turn,
    # so an agent can mistakenly render the next boundary before the previous approval is persisted. Scan backward
    # for the newest marker that has a subsequent CLEAR approval. Pure read; fail-open (never throws).
    [OutputType([pscustomobject])]
    param(
        [Parameter()][AllowNull()][string]$TranscriptPath,
        [Parameter()][AllowNull()][string]$ProjectRoot,
        [Parameter()][AllowNull()][string]$LastUserMessage,
        [int]$MaxTailLines = 500,
        [Parameter()][AllowNull()][string]$HostKind
    )
    # Feature 203 T004 (FR-022): the captured human turn's own message id and text travel with the verdict, so the writer
    # can cite that turn and re-read it; both are empty when the verdict came from the prompt this hook was handed.
    # Feature 203 T005 (FR-019): WaitingMarkerInTail says whether the waiting crossing's own packet marker is in the tail
    # this reader read; $null when no crossing waits or it could not tell.
    $result = [pscustomobject]@{ Found = $false; FromBoundary = $null; ToBoundary = $null; VerdictText = $null; HumanText = $null; Reason = 'no-transcript'; MarkerCrossingId = $null; MessageId = ''; TurnText = ''; EntryId = ''; WaitingMarkerInTail = $null; Detail = '' }
    if ([string]::IsNullOrWhiteSpace($TranscriptPath) -or -not (Test-Path -LiteralPath $TranscriptPath -PathType Leaf)) { return $result }
    # F-197 iter-004 (T070, #2885): one shared memoized parse (path,mtime,MaxLines); finalize with -Raw here.
    # The shared extract holds only user/assistant message turns; a tail with no message turns falls through to
    # the existing $turns.Count==0 -> 'no-turns' guard below. (Diagnostic-only delta vs the pre-refactor path: a
    # ZERO-BYTE file now reports Reason='no-turns' where the old per-line path reported 'empty'; both give
    # Found=$false and 'empty' is consumed by no branch, so capture/authorization behavior is unchanged. 145 T070.)
    $shared = $null
    try { $shared = @(Get-SpecrewTranscriptParsedTurns -TranscriptPath $TranscriptPath -MaxLines $MaxTailLines) } catch { $result.Reason = 'unreadable'; return $result }

    $turns = New-Object System.Collections.Generic.List[object]
    foreach ($rp in $shared) { $tn = Format-SpecrewConversationTurnText -Turn $rp -Raw; if ($null -ne $tn) { $turns.Add($tn) | Out-Null } }
    if (-not [string]::IsNullOrWhiteSpace($LastUserMessage)) {
        $syntheticUser = ([string]$LastUserMessage).Trim()
        $syntheticUser = $syntheticUser -replace '(?is)^\s*<USER_REQUEST>\s*', '' -replace '(?is)\s*</USER_REQUEST>\s*$', ''
        $syntheticUser = $syntheticUser.Trim()
        $lastTurn = if ($turns.Count -gt 0) { $turns[$turns.Count - 1] } else { $null }
        $lastIsSameUser = ($null -ne $lastTurn -and (Test-SpecrewTurnIsHumanVerdictEvidence -Turn $lastTurn) -and [string]$lastTurn.text -eq $syntheticUser)
        $syntheticIsMachinery = Test-SpecrewConversationMachineryEnvelope -Text $syntheticUser
        if (-not $lastIsSameUser -and -not $syntheticIsMachinery) {
            $turns.Add([pscustomobject]@{ role = 'user'; text = $syntheticUser; verdict_evidence = 'human' }) | Out-Null
        }
    }
    if ($turns.Count -eq 0) { $result.Reason = 'no-turns'; return $result }

    # The packet marker: case-insensitive, tolerate '->' / unicode arrow / 'to' and flexible spacing.
    # FR-024 (T014): the marker may carry the crossing identity (`<from> -> <to> @ crossing-<hex>`); the
    # capture reads it so a marker rendered against one crossing cannot capture against a successor.
    $markerRx = [regex]::new('SPECREW-VERDICT-BOUNDARY:\s*([a-z-]+)\s*(?:->|→|to)\s*([a-z-]+)(?:\s*@\s*(crossing-[0-9a-f]{8,}))?', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)

    # Feature 203 T005 (FR-019): the crossing that waits, read once. Only its own marker can pair a reply here.
    $waitingFrom = ''; $waitingTo = ''
    if (-not [string]::IsNullOrWhiteSpace($ProjectRoot) -and (Get-Command Get-SpecrewPendingVerdictState -ErrorAction SilentlyContinue)) {
        $waiting = $null
        try { $waiting = Get-SpecrewPendingVerdictState -ProjectRoot $ProjectRoot } catch { $waiting = $null }
        if ($null -ne $waiting -and [bool]$waiting.HasPendingVerdict) {
            $waitingFrom = ([string]$waiting.PendingFromMarkerBoundary).ToLowerInvariant()
            $waitingTo = ([string]$waiting.PendingToMarkerBoundary).ToLowerInvariant()
            $result.WaitingMarkerInTail = $false
            foreach ($turn in $turns) {
                if ([string]$turn.role -ne 'assistant') { continue }
                foreach ($found in $markerRx.Matches([string]$turn.text)) {
                    if ($found.Groups[1].Value.ToLowerInvariant() -ceq $waitingFrom -and $found.Groups[2].Value.ToLowerInvariant() -ceq $waitingTo) { $result.WaitingMarkerInTail = $true }
                }
            }
        }
    }

    # Newest marker/response pair with a CLEAR approval wins. A newer marker with no response yet is just awaiting
    # the next user turn and must not mask an earlier approved marker that the hook has not had a chance to record.
    $sawMarker = $false
    $sawAwaiting = $false
    for ($i = 0; $i -lt $turns.Count; $i++) {
        # Loop retained for no-marker detection only; the actual selection scans backward below.
        if ([string]$turns[$i].role -ne 'assistant') { continue }
        $mm = $markerRx.Match([string]$turns[$i].text)
        if ($mm.Success) { $sawMarker = $true; break }
    }
    if (-not $sawMarker) {
        $fallback = Get-SpecrewPendingVerdictFallbackCapture -Turns ($turns.ToArray()) -ProjectRoot $ProjectRoot
        if ($fallback.Found) { return $fallback }
        $result.Reason = if ($fallback.Reason -ne 'no-pending-state') { $fallback.Reason } else { 'no-marker' }
        return $result
    }

    for ($i = $turns.Count - 1; $i -ge 0; $i--) {
        if ([string]$turns[$i].role -ne 'assistant') { continue }
        $mm = $markerRx.Match([string]$turns[$i].text)
        if (-not $mm.Success) { continue }

        $mFrom = $mm.Groups[1].Value.ToLowerInvariant()
        $mTo = $mm.Groups[2].Value.ToLowerInvariant()
        # Feature 203 T005 (FR-019): the packet that was answered is the answer. A marker that is not the waiting crossing's
        # is passed over; this one's refusal ends the read, where it used to walk back to an older answered pair.
        $markerIsWaiting = ([string]::IsNullOrEmpty($waitingTo) -or ($mFrom -ceq $waitingFrom -and $mTo -ceq $waitingTo))

        # T004 / FR-010: the first VERDICT-BEARING human turn after that packet wins, and non-verdict turns in
        # between are scanned PAST rather than treated as the answer.
        #
        # Taking the first human turn whatever it said was wrong for the commonest real shape there is: packet
        # rendered -> human asks a clarifying question -> agent answers -> human approves. The question
        # classified as 'none', the capture abandoned this marker, and a genuine approval two turns later was
        # never read. The human's verdict was in the transcript and the ledger recorded the crossing
        # un-authorized.
        #
        # SKIPPING IS ONLY FOR TURNS THAT CARRY NO VERDICT AT ALL. A send-back or a discuss request IS
        # verdict-bearing, so it wins the window and blocks exactly as before - this can never scan PAST a
        # refusal to find an approval behind it.
        #
        # The window is bounded by the NEXT packet: once another marker is rendered, later turns are answering
        # that packet, not this one. Without the bound a forward scan could attribute a newer packet's approval
        # to an older crossing, which is the fabrication direction.
        $humanText = $null
        $humanTurn = $null
        for ($j = $i + 1; $j -lt $turns.Count; $j++) {
            if ([string]$turns[$j].role -eq 'assistant' -and $markerRx.IsMatch([string]$turns[$j].text)) { break }
            if (-not (Test-SpecrewTurnIsHumanVerdictEvidence -Turn $turns[$j])) { continue }
            $candidateText = Resolve-SpecrewBoundaryVerdictText -Text ([string]$turns[$j].text) -HostKind $HostKind
            $candidate = Test-SpecrewHumanVerdictToken -Text $candidateText
            if (-not $candidate.IsApproval -and -not $candidate.IsSendBack -and -not $candidate.IsDiscuss) { continue }
            # Feature 203 T004 (round 12): an approval that does not start the message is a mention, not a verdict, so it
            # is scanned past here like any other non-verdict turn; a send-back or discuss request still wins the window.
            if ($candidate.IsApproval -and -not $candidate.IsSendBack -and -not $candidate.IsDiscuss -and
                $candidateText.TrimStart() -notmatch '^(?i)approv(?:e|ed)\b') { continue }
            # Feature 203 T004 (B5F-029 finding 1): another authority family's act (`approved for allowance reset`,
            # `approved for review round`, a partial sign-off) does start the message, but it answers its own writer, not
            # this packet, so it is scanned past too; the shared shape table is the one that says which family a text is.
            if ($candidate.IsApproval -and -not $candidate.IsSendBack -and -not $candidate.IsDiscuss -and
                (Get-Command Get-SpecrewTypedAuthorityShape -ErrorAction SilentlyContinue)) {
                $otherFamily = $null
                try { $otherFamily = Get-SpecrewTypedAuthorityShape -Text $candidateText } catch { $otherFamily = $null }
                if ($null -ne $otherFamily) { continue }
            }
            $humanText = $candidateText
            $humanTurn = $turns[$j]
            break
        }
        if ([string]::IsNullOrWhiteSpace($humanText)) { $sawAwaiting = $true; continue }

        $verdict = Test-SpecrewHumanVerdictToken -Text $humanText
        if (-not $verdict.IsApproval) {
            if ([string]::IsNullOrWhiteSpace($result.Reason) -or $result.Reason -eq 'no-transcript') { $result.Reason = ("not-approval:{0}" -f $verdict.Action) }
            if ($markerIsWaiting) { return $result }
            continue
        }
        # Feature 203 T004 (DA-3): the phrase starts the message, as Resolve-SpecrewTypedAct and the prompt-entry reader
        # require; 'I approved for tasks yesterday' is no verdict, not a verdict that failed to record.
        if ($humanText.TrimStart() -notmatch '^(?i)approv(?:e|ed)\b') {
            if ([string]::IsNullOrWhiteSpace($result.Reason) -or $result.Reason -eq 'no-transcript') { $result.Reason = 'not-standalone' }
            continue
        }

        # Contradiction cross-check: if the human NAMED boundaries, one must be the marker's target (FR-020, T005);
        # a human who named a DIFFERENT boundary makes the tie ambiguous -> un-authorized (safety rule).
        $named = @($verdict.NamedBoundaries)
        if ($named.Count -gt 0) {
            if (-not (Test-SpecrewVerdictNamesBoundary -Named $named -Boundary @($mTo))) {
                if ([string]::IsNullOrWhiteSpace($result.Reason) -or $result.Reason -eq 'no-transcript') { $result.Reason = 'named-boundary-contradicts-marker' }
                if ($markerIsWaiting) { return $result }
                continue
            }
        }

        if (-not [string]::IsNullOrWhiteSpace($ProjectRoot) -and (Get-Command Get-SpecrewPendingVerdictState -ErrorAction SilentlyContinue)) {
            $pendingForMarker = $null
            try { $pendingForMarker = Get-SpecrewPendingVerdictState -ProjectRoot $ProjectRoot } catch { $pendingForMarker = $null }
            if ($null -ne $pendingForMarker -and [bool]$pendingForMarker.HasPendingVerdict) {
                $expectedFrom = [string]$pendingForMarker.PendingFromMarkerBoundary
                $expectedTo = [string]$pendingForMarker.PendingToMarkerBoundary
                if ($mFrom -ne $expectedFrom -or $mTo -ne $expectedTo) {
                    if ([string]::IsNullOrWhiteSpace($result.Reason) -or $result.Reason -eq 'no-transcript') { $result.Reason = 'marker-pending-mismatch' }
                    continue
                }
            }
        }

        # Feature 207 E103: the human approved the boundary they read, not the one in the marker they could not see.
        $visibleBoundary = Get-SpecrewBoundaryLineDisagreement -Text ([string]$turns[$i].text) -MarkerIndex $mm.Index -FromBoundary $mFrom -ToBoundary $mTo
        if (-not [string]::IsNullOrWhiteSpace($visibleBoundary)) {
            $result.Reason = 'boundary-line-contradicts-marker'
            $result.Detail = ("Specrew: your approval was not recorded: the message you were shown said '{0}', but it was prepared for '{1} -> {2}'. Nothing you wrote is lost and no approval was changed. The crew will show the decision again; after reading it, to approve it, send: approved for {2}" -f $visibleBoundary, $mFrom, $mTo) +
                "`nTell the human this. Show the packet again in this reply, ending with the boundary line and the marker exactly as the turn-end script prints them."
            return $result
        }

        $result.Found = $true
        $result.FromBoundary = $mFrom
        $result.ToBoundary = $mTo
        $result.MarkerCrossingId = if ($mm.Groups[3].Success) { $mm.Groups[3].Value.ToLowerInvariant() } else { $null }
        $result.VerdictText = Get-SpecrewCapturedVerdictText -HumanText $humanText -ToBoundary $mTo
        $result.HumanText = $humanText
        if ($null -ne $humanTurn -and $humanTurn.PSObject.Properties['message_id']) {
            $result.MessageId = [string]$humanTurn.message_id
            $result.TurnText = [string]$humanTurn.text
            # Co-review round 8 (T004): the entry's own record, by which the writer tells it from another message with
            # the same id and text.
            if ($humanTurn.PSObject.Properties['entry_id']) { $result.EntryId = [string]$humanTurn.entry_id }
        }
        $result.Reason = 'captured'
        return $result
    }

    if (-not [string]::IsNullOrWhiteSpace($ProjectRoot)) {
        $fallback = Get-SpecrewPendingVerdictFallbackCapture -Turns ($turns.ToArray()) -ProjectRoot $ProjectRoot
        if ($fallback.Found) { return $fallback }
        if ($result.Reason -eq 'no-transcript') { $result.Reason = $fallback.Reason }
    }
    if ($sawAwaiting -and ($result.Reason -eq 'no-transcript')) { $result.Reason = 'awaiting-response' }
    return $result
}

function Get-SpecrewCapturedBoundaryPacket {
    # F-174 iteration 011 (T002, FR-022 / DF-3): read the host transcript for the VERBATIM boundary VERDICT packet
    # the agent ACTUALLY RENDERED at the most recent gate stop - NOT a synthesized replacement (the maintainer's
    # load-bearing constraint). Tied to a boundary via the SAME stable marker as the verdict reader
    # <!-- SPECREW-VERDICT-BOUNDARY: <from> -> <to> --> (the gate-stop skill emits it). Returns the packet body RAW
    # (read with -Raw so the six '## ' headers + newline structure survive), so a resume inherits the AUTHORED
    # packet instead of placeholders. CONSERVATIVE capture: the marker MUST be present (no marker -> no capture) AND
    # the turn MUST carry substantive content (a MINIMAL structural floor - a char count, NOT six exact '## '
    # headers; demanding the exact form would be a form-without-runtime-compliance trap that a slightly-reworded but
    # genuine packet would fail). No marker / no substance -> Found=$false; the caller degrades to the placeholder.
    # Pure read; fail-open (never throws).
    [OutputType([pscustomobject])]
    param(
        [Parameter()][AllowNull()][string]$TranscriptPath,
        [int]$MaxTailLines = 500,
        # substantive-content floor: a real six-section packet is well over this; a bare marker comment (~60 chars)
        # with no packet body is below it -> not captured (we do not persist an empty "packet").
        [int]$MinPacketChars = 200
    )
    $result = [pscustomobject]@{ Found = $false; FromBoundary = $null; ToBoundary = $null; PacketBody = $null; Reason = 'no-transcript' }
    if ([string]::IsNullOrWhiteSpace($TranscriptPath) -or -not (Test-Path -LiteralPath $TranscriptPath -PathType Leaf)) { return $result }
    # F-197 iter-004 (T070, #2885): the SAME shared memoized parse the verdict reader used (cache hit here);
    # finalize with -Raw so the six '## ' headers + newline structure round-trip verbatim.
    $shared = $null
    try { $shared = @(Get-SpecrewTranscriptParsedTurns -TranscriptPath $TranscriptPath -MaxLines $MaxTailLines) } catch { $result.Reason = 'unreadable'; return $result }

    # Same marker grammar as the verdict reader: case-insensitive, '->' / unicode arrow / 'to', flexible spacing.
    # FR-024 (T014): the marker may carry the crossing identity (`<from> -> <to> @ crossing-<hex>`); the
    # capture reads it so a marker rendered against one crossing cannot capture against a successor.
    $markerRx = [regex]::new('SPECREW-VERDICT-BOUNDARY:\s*([a-z-]+)\s*(?:->|→|to)\s*([a-z-]+)(?:\s*@\s*(crossing-[0-9a-f]{8,}))?', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)

    # The LAST assistant turn carrying a marker (the most recently rendered packet), read VERBATIM (-Raw).
    $found = $null
    foreach ($rp in $shared) {
        $tn = Format-SpecrewConversationTurnText -Turn $rp -Raw
        if ($null -eq $tn -or [string]$tn.role -ne 'assistant') { continue }
        $mm = $markerRx.Match([string]$tn.text)
        if ($mm.Success) {
            $found = [pscustomobject]@{ From = $mm.Groups[1].Value.ToLowerInvariant(); To = $mm.Groups[2].Value.ToLowerInvariant(); Body = [string]$tn.text }
        }
    }
    if ($null -eq $found) { $result.Reason = 'no-marker'; return $result }

    $body = [string]$found.Body
    if ($body.Trim().Length -lt $MinPacketChars) { $result.Reason = 'marker-without-substance'; return $result }

    $result.Found = $true
    $result.FromBoundary = $found.From
    $result.ToBoundary = $found.To
    $result.PacketBody = $body
    $result.Reason = 'captured'
    return $result
}

# F-197 iter-004 (T070, #2885): single-entry transcript-parse memo + a parse counter.
# THE LATENCY FIX. Pre-refactor, the three Stop-hook consumers (verdict / packet / conversation-tail) each
# read the transcript tail AND ran `ConvertFrom-Json -Depth 40` + role/parts extraction over EVERY line
# INDEPENDENTLY - three full parses of the same tail per stop (the ~11s of #2885's ~16s). They all run in
# ONE process inside Update-SpecrewRollingHandover, so a single-entry memo keyed by (path, mtime, MaxLines)
# collapses the three parses to one; the per-consumer -Raw/flatten join + the verdict's synthetic-user append
# stay per-consumer (they operate on a COPY of the shared {role; parts} extract, never on the cache).
$script:SpecrewTranscriptParseMemo = $null         # single entry: @{ Key; Turns = {role;parts}[] }
$script:SpecrewTranscriptParseCount = 0            # number of lines ConvertFrom-Json'd on cache MISSES (parse-once witness)

function Reset-SpecrewTranscriptParseCount {
    # Test/diagnostic seam (T072): zero the parse-once witness so a single "stop" can be measured in isolation.
    $script:SpecrewTranscriptParseCount = 0
}

function Clear-SpecrewTranscriptParseMemo {
    # Test/diagnostic seam (T072): drop the single memo entry so the NEXT parse is a guaranteed cache MISS. Used
    # only to measure a single stop COLD in isolation; the production hot path never needs to clear (mtime keys it).
    $script:SpecrewTranscriptParseMemo = $null
}

function Get-SpecrewTranscriptParseCount {
    # Test/diagnostic seam (T072): the number of transcript lines parsed since the last reset. One stop that
    # shares the memo across all three consumers must equal a SINGLE consumer's count (parse-once), not 3x.
    [OutputType([int])]
    param()
    return [int]$script:SpecrewTranscriptParseCount
}

function Get-SpecrewConversationTurnRolePartsFromObject {
    # The pure role/parts EXTRACTION across the host schemas - the part of the per-line parse that is IDENTICAL
    # regardless of -Raw (only the later text-join differs). Takes the already-deserialized JSON object; returns
    # @{ role; parts = string[] } for a user/assistant message line, or $null for a non-message line (session
    # meta / tool / system / developer / unrecognized). No ConvertFrom-Json here - the cost is paid once upstream.
    [OutputType([pscustomobject])]
    param([Parameter()][AllowNull()]$Object)
    if ($null -eq $Object) { return $null }
    $o = $Object

    $role = $null; $parts = @()
    # Feature 207 E79 part A7 (the reviewer session's ruling, 13:22 local, 12 Dec): every property is read directly, as
    # Get-SpecrewConversationProp reads it (the value when the object has the property, else null), without a function
    # call a read: this runs on every transcript record a Stop reads.
    $props = $o.PSObject.Properties
    $p = $props['type']; $typeVal = if ($null -ne $p) { [string]$p.Value } else { '' }
    $p = $props['role']; $topRole = if ($null -ne $p) { $p.Value } else { $null }
    $p = $props['message']; $msg = if ($null -ne $p) { $p.Value } else { $null }
    $p = $props['payload']; $payload = if ($null -ne $p) { $p.Value } else { $null }
    $p = $props['data']; $data = if ($null -ne $p) { $p.Value } else { $null }
    $p = $props['source']; $sourceVal = if ($null -ne $p) { [string]$p.Value } else { '' }
    $payloadType = ''
    if ($null -ne $payload) { $p = $payload.PSObject.Properties['type']; if ($null -ne $p) { $payloadType = [string]$p.Value } }

    if (-not [string]::IsNullOrWhiteSpace([string]$topRole) -and $null -ne $msg) {
        # Cursor: top-level role + message.content[]
        $role = [string]$topRole
        $p = $msg.PSObject.Properties['content']
        $parts = Get-SpecrewConversationContentText $(if ($null -ne $p) { $p.Value } else { $null })
    }
    elseif ($typeVal -in @('user', 'assistant') -and $null -ne $msg) {
        # Claude: type in {user,assistant} + message.content[]
        $role = $typeVal
        $p = $msg.PSObject.Properties['content']
        $parts = Get-SpecrewConversationContentText $(if ($null -ne $p) { $p.Value } else { $null })
    }
    elseif ($typeVal -eq 'response_item' -and $null -ne $payload -and $payloadType -eq 'message') {
        # Codex: response_item -> payload.role + payload.content[] (input_text/output_text/text)
        $p = $payload.PSObject.Properties['role']; $role = if ($null -ne $p) { [string]$p.Value } else { '' }
        $p = $payload.PSObject.Properties['content']
        $parts = Get-SpecrewConversationContentText $(if ($null -ne $p) { $p.Value } else { $null })
    }
    elseif ($typeVal -match '^(user|assistant)\.message$' -and $null -ne $data) {
        # Copilot: the TYPE prefix carries the role (data has no role field); data.content is the text string
        $role = $matches[1]
        $p = $data.PSObject.Properties['content']
        $parts = Get-SpecrewConversationContentText $(if ($null -ne $p) { $p.Value } else { $null })
    }
    elseif ($sourceVal -eq 'USER_EXPLICIT' -and $typeVal -eq 'USER_INPUT') {
        # Antigravity: explicit human turns are top-level content wrapped in <USER_REQUEST>...</USER_REQUEST>.
        $role = 'user'
        $p = $props['content']; $content = if ($null -ne $p) { [string]$p.Value } else { '' }
        $m = [regex]::Match($content, '<USER_REQUEST>\s*([\s\S]*?)\s*</USER_REQUEST>', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
        if ($m.Success) { $content = [string]$m.Groups[1].Value }
        $parts = Get-SpecrewConversationContentText $content
    }
    elseif ($sourceVal -eq 'MODEL' -and $typeVal -eq 'PLANNER_RESPONSE') {
        # Antigravity: assistant planner response is top-level content.
        $role = 'assistant'
        $p = $props['content']
        $parts = Get-SpecrewConversationContentText $(if ($null -ne $p) { $p.Value } else { $null })
    }
    else { return $null }

    if ($role -notin @('user', 'assistant')) { return $null }   # drop developer/system/tool roles
    $joinedParts = @($parts) -join "`n"
    $isMachinery = $role -eq 'user' -and ((Test-SpecrewConversationMetaFlag -Object $o) -or (Test-SpecrewConversationMachineryEnvelope -Text $joinedParts))
    $verdictEvidence = if ($role -ne 'user') { 'not-user' } elseif ($isMachinery) { 'machinery' } else { 'human' }
    return [pscustomobject]@{ role = $role; parts = @($parts); verdict_evidence = $verdictEvidence }
}

function ConvertTo-SpecrewTypedActText {
    # The wrappers a host or a redaction leaves in a message (query and environment wrappers, '[REDACTED]', a task
    # notification, an aborted-turn marker), removed. Feature 203 T004 (co-review round 9, finding 1): ONE TEXT FORM FOR
    # BOTH RECORDING PATHS. The transcript reader removed these and the prompt hook keyed the text as received, so a message
    # carrying one had two keys and, once spent, was recorded again by the turn end. The prompt router and the act identity
    # read the message through this too. Not trimmed: the caller trims, as each path did.
    [OutputType([string])]
    param([AllowNull()][AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return '' }
    $text = $Text -replace '</?user_query>', '' -replace '</?environment_details>', '' -replace '\[REDACTED\]', ''
    $text = $text -replace '<task-notification>[\s\S]*?</task-notification>', '[task-notification]'
    return ($text -replace '<turn_aborted>[\s\S]*?</turn_aborted>', '[turn aborted]')
}

function Format-SpecrewConversationTurnText {
    # The FINALIZE step: turn a shared {role; parts} extract into the final {role; text} a consumer needs, with
    # its OWN -Raw flag. -Raw (T002) preserves the message text VERBATIM (newlines + '## ' structure intact) for
    # the boundary-packet capture, which must round-trip the six-section markdown. The DEFAULT (no -Raw) collapses
    # all whitespace to single spaces for the bounded conversation TAIL, where structure is noise. Both paths strip
    # the system-injected wrappers (targeted removals that do not touch packet structure). Returns $null for a
    # whitespace-only result or a pure hook-prompt user turn (dropped by the caller). Does NOT mutate the input.
    [OutputType([pscustomobject])]
    param([Parameter()][AllowNull()]$Turn, [switch]$Raw)
    if ($null -eq $Turn) { return $null }
    $role = [string]$Turn.role
    $parts = @($Turn.parts)
    if ($role -notin @('user', 'assistant')) { return $null }
    # -Raw (T002): join parts with a newline to keep block boundaries; DEFAULT joins with a space for the flat tail.
    $text = if ($Raw) { (@($parts) -join "`n") } else { (@($parts) -join ' ') }
    $verdictEvidence = [string](Get-SpecrewConversationProp $Turn 'verdict_evidence')
    if ([string]::IsNullOrWhiteSpace($verdictEvidence)) {
        $verdictEvidence = if ($role -ne 'user') { 'not-user' } elseif (Test-SpecrewConversationMachineryEnvelope -Text $text) { 'machinery' } else { 'human' }
    }
    # strip query/redaction wrappers + the most obvious system-injected blocks (keep a short marker so the
    # signal survives without the bulk). These are targeted removals; they do not touch '## ' packet structure.
    $text = ConvertTo-SpecrewTypedActText -Text $text
    # -Raw preserves internal whitespace (newlines + the markdown structure the packet round-trip needs); the
    # default flattens it for the bounded tail. Both trim the outer edges.
    $text = if ($Raw) { $text.Trim() } else { ($text -replace '\s+', ' ').Trim() }
    if ($role -eq 'user' -and $text -match '^\s*<hook_prompt\b[\s\S]*</hook_prompt>\s*$') { return $null }
    if ([string]::IsNullOrWhiteSpace($text)) { return $null }
    # Feature 202 iteration 002, T017 (FR-027): the message's identity travels with its text, so the turn-end
    # path keys an approval exactly as the message hook did.
    return [pscustomobject]@{
        role             = $role
        text             = $text
        verdict_evidence = $verdictEvidence
        message_id       = [string](Get-SpecrewConversationProp $Turn 'message_id')
        entry_id         = [string](Get-SpecrewConversationProp $Turn 'entry_id')
        timestamp        = [string](Get-SpecrewConversationProp $Turn 'timestamp')
    }
}

function Get-SpecrewTranscriptParsedTurns {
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
            # ConvertFrom-Json turns an ISO timestamp into a local DateTime; keep it as UTC ISO text.
            $entryTime = Get-SpecrewConversationProp $o 'timestamp'
            $entryTimeText = if ($entryTime -is [datetime]) { $entryTime.ToUniversalTime().ToString('o') } else { [string]$entryTime }
            # Feature 207 E79 part A4: the turn is built once - the role/parts fields in their order, then its message id,
            # entry id and time - instead of three Add-Member calls on each of up to 500 turns per Stop.
            $fields = [ordered]@{}
            foreach ($field in $rp.PSObject.Properties) { $fields[$field.Name] = $field.Value }
            $fields['message_id'] = $messageId
            $fields['entry_id'] = $entryId
            $fields['timestamp'] = $entryTimeText
            $turns.Add([pscustomobject]$fields) | Out-Null
        }
    }
    $arr = @($turns.ToArray())
    $script:SpecrewTranscriptParseMemo = [pscustomobject]@{ Key = $key; Turns = $arr }
    return @($arr)
}

function Get-SpecrewConversationTurnFromLine {
    # Best-effort (role,text) from one transcript JSONL line across the 4 host schemas. Returns $null for a
    # non-message line (session meta / tool / system / developer / parse failure) -> skipped by the caller.
    # F-197 iter-004 (T070): now COMPOSES the split helpers - ConvertFrom-Json -> role/parts extract -> finalize -
    # so other callers that parse a single line ad hoc keep working with IDENTICAL behavior to the pre-refactor
    # monolith. (The Stop-hook hot path goes through the memoized Get-SpecrewTranscriptParsedTurns instead.)
    [OutputType([pscustomobject])]
    param([Parameter()][AllowNull()][string]$Line, [switch]$Raw)
    if ([string]::IsNullOrWhiteSpace($Line)) { return $null }
    $o = $null
    try { $o = $Line | ConvertFrom-Json -Depth 40 -ErrorAction Stop } catch { return $null }
    if ($null -eq $o) { return $null }
    $rp = Get-SpecrewConversationTurnRolePartsFromObject -Object $o
    if ($null -eq $rp) { return $null }
    return (Format-SpecrewConversationTurnText -Turn $rp -Raw:$Raw)
}

function Format-SpecrewConversationBullets {
    # Render the last $MaxTurns turns as `- **role:** text` bullets, per-turn truncated, then drop OLDEST
    # bullets until the whole block is under the HARD char cap (keep the newest).
    param([Parameter()][AllowNull()][object[]]$Turns, [int]$MaxTurns = 8, [int]$MaxChars = 4000, [int]$PerTurn = 240)
    $tail = @(@($Turns) | Select-Object -Last $MaxTurns)
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($t in $tail) {
        $s = [string]$t.text
        if ($s.Length -gt $PerTurn) { $s = $s.Substring(0, $PerTurn) + '...' }
        $out.Add(('- **{0}:** {1}' -f $t.role, $s)) | Out-Null
    }
    while ((($out -join "`n").Length) -gt $MaxChars -and $out.Count -gt 1) { $out.RemoveAt(0) }
    return , $out.ToArray()
}

function Get-SpecrewConversationTail {
    # The "Recent conversation" handover section body, via the 4-tier resilience ladder. ALWAYS returns a
    # string (a real tail, a raw-tail-with-note, the payload last message, or an honest floor); never throws.
    [OutputType([string])]
    param(
        [Parameter()][AllowNull()][string]$HostKind,
        [Parameter()][AllowNull()][string]$TranscriptPath,
        [Parameter()][AllowNull()][string]$LastAssistantMessage,
        [int]$MaxTurns = 8,
        [int]$MaxChars = 4000,
        [int]$PerTurn = 240,
        # F-174 iter-10 (T002 fix F3): bound the transcript read to the TAIL. The handover refreshes on Claude
        # PostToolUse (every tool call); a long session's transcript is tens of thousands of JSONL lines, so a
        # whole-file read per tool call is an O(session) overhead trap. 500 lines comfortably covers the last
        # $MaxTurns user/assistant turns even on chatty hosts (many tool/system lines per turn).
        [int]$MaxTailLines = 500
    )
    $hostLabel = if ([string]::IsNullOrWhiteSpace($HostKind)) { 'this host' } else { $HostKind }
    $pointer = if (-not [string]::IsNullOrWhiteSpace($TranscriptPath)) { ('Full transcript (read on-demand for depth): {0}' -f $TranscriptPath) } else { $null }

    $join = {
        param($Bullets, $Note)
        $sb = New-Object System.Collections.Generic.List[string]
        if (-not [string]::IsNullOrWhiteSpace([string]$Note)) { $sb.Add([string]$Note) | Out-Null; $sb.Add('') | Out-Null }
        foreach ($b in @($Bullets)) { $sb.Add([string]$b) | Out-Null }
        if (-not [string]::IsNullOrWhiteSpace([string]$pointer)) { $sb.Add('') | Out-Null; $sb.Add([string]$pointer) | Out-Null }
        return (($sb -join "`n").Trim())
    }

    # Tier 1: structured per-host parse. F-197 iter-004 (T070, #2885): the EXPENSIVE ConvertFrom-Json + role/parts
    # extract comes from the SHARED memoized parse (a cache hit when the verdict/packet readers ran first this
    # stop; the one true parse if this consumer runs first). It reads the tail + parses internally, so on the
    # common Tier-1 path this consumer does NOT separately byte-read the tail; the raw $fileLines below is read
    # LAZILY only when the structured parse yields nothing (the Tier-2 drift fallback). Finalize with DEFAULT
    # (non-Raw) flatten.
    if (-not [string]::IsNullOrWhiteSpace($TranscriptPath)) {
        $shared = @(Get-SpecrewTranscriptParsedTurns -TranscriptPath $TranscriptPath -MaxLines $MaxTailLines)
        if ($shared.Count -gt 0) {
            $turns = New-Object System.Collections.Generic.List[object]
            foreach ($rp in $shared) { $t = Format-SpecrewConversationTurnText -Turn $rp; if ($null -ne $t) { $turns.Add($t) | Out-Null } }
            if ($turns.Count -gt 0) {
                $bullets = Format-SpecrewConversationBullets -Turns ($turns.ToArray()) -MaxTurns $MaxTurns -MaxChars $MaxChars -PerTurn $PerTurn
                return (& $join $bullets $null)
            }
        }

        # No structured turns -> read the raw byte tail to decide Tier 2 (present-but-unrecognized schema) vs
        # fall through to Tier 3 / Floor (absent or empty file). This byte read only happens off the happy path.
        $fileLines = $null
        try {
            if (Test-Path -LiteralPath $TranscriptPath -PathType Leaf) {
                # Read only the TAIL (not the whole file) - see $MaxTailLines. On Codex this also naturally
                # skips the giant line-1 session_meta header.
                $fileLines = @(Get-SpecrewTranscriptTailLines -Path $TranscriptPath -MaxLines $MaxTailLines)
            }
        }
        catch { $fileLines = $null }

        if ($null -ne $fileLines -and $fileLines.Count -gt 0) {
            # Tier 2: present but unrecognized schema -> raw bounded tail + VISIBLE degradation note.
            $nonEmpty = @($fileLines | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
            if ($nonEmpty.Count -gt 0) {
                $rawTurns = @($nonEmpty | Select-Object -Last $MaxTurns | ForEach-Object { [pscustomobject]@{ role = 'raw'; text = (([string]$_ -replace '\s+', ' ').Trim()) } })
                $bullets = @(Format-SpecrewConversationBullets -Turns $rawTurns -MaxTurns $MaxTurns -MaxChars $MaxChars -PerTurn $PerTurn) | ForEach-Object { $_ -replace '^\- \*\*raw:\*\* ', '- ' }
                $note = ('(transcript present but its format was not recognized - showing a raw tail; the structured parser for {0} may need updating)' -f $hostLabel)
                return (& $join $bullets $note)
            }
        }
    }

    # Tier 3: no readable file, but the event payload handed us the last assistant message (Codex).
    if (-not [string]::IsNullOrWhiteSpace($LastAssistantMessage)) {
        $s = ([string]$LastAssistantMessage -replace '\s+', ' ').Trim()
        if ($s.Length -gt $PerTurn) { $s = $s.Substring(0, $PerTurn) + '...' }
        $note = '(transcript file unavailable this stop - showing the last assistant message from the event payload)'
        return (& $join @(('- **assistant:** {0}' -f $s)) $note)
    }

    # Floor.
    return ('(no conversation transcript exposed by {0} this stop - the next session relies on the git delta, the artifact-derived orientation, and the agent-authored sections above.)' -f $hostLabel)
}
