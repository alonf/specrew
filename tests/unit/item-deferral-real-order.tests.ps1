#requires -Version 7.0
# Feature 207 iteration 002 T001 (E221, FR-059). A typed deferral of a task, a requirement or a hardening concern MUST be
# recorded by the end of the turn in which it was typed, on Claude Code and on Codex, in every time zone.
#
# Measured on the published 0.40.0-beta44 on 2026-12-26, on a machine at UTC+2: the line was refused at the prompt hook, in
# the same instant, with "the human did not type this line", and the capture was renamed .refused, so nothing later could
# land it. At UTC and west of it the same line was recorded at the turn end.
#
# The hosts' real order is: the prompt hook runs BEFORE the host writes the message into its conversation file; the turn-end
# hook runs after. The landing is built to wait for the message (up to 30 minutes). The wait was lost because the landing
# read the capture's time back as a date object, rendered it as text with no zone and parsed that text as local time: at
# UTC+2 a capture written this second looked 120 minutes old.
#
# Why no earlier test saw it: the item-deferral cases of tests/unit/review-stop-answers.Tests.ps1 write the message before
# the capture and give the clock as "+00:00" text, and CI runs at UTC. This suite runs the product's own hook program, as
# the hosts run it, in the real order, with each host's record shape, in a zone east of UTC.
#
# The zone: where the platform takes it from the environment (Linux, macOS) the suite runs itself again in a child process
# with TZ=Etc/GMT-2 (UTC+2, no daylight saving) and then in one with TZ=Etc/GMT+5 (UTC-5; 002 T019, FR-070), and fails when
# a child did not take its zone. On Windows the zone is the machine's; the suite prints the machine's offset, and when the
# machine is not 30 minutes or more east of UTC it says that this run does not show the east-of-UTC behaviour. The
# assertions are the same in every zone.
#
# Feature 207 iteration 003 T023 (FR-102). On the published 0.40.0-beta45 the prompt hook said nothing about a line it had
# captured, so the agent could not tell a captured line from a lost one and went to look for it in the store; the line is
# written only at the turn's end, so the search found nothing and the agent searched again. The prompt hook now tells the
# agent in one sentence that the line was captured, when it is written, and that there is nothing to look for. The cases
# read that sentence by its words. It is for the agent, so it is not marked as a line the human must be shown, and it
# does not say the line is recorded, because at the prompt it is not. It follows the host: where the host shows Specrew's
# lines to the human, Specrew tells them the outcome itself; where it does not, the outcome is given to the agent, who
# tells them. The dispatcher says which (--human-line shown | carried), from the host's binding.
#
# Feature 207 iteration 003 T027 (FR-108), the addition ruled on 2026-12-31. The message's own step does not try to land the
# capture it has just made: the host has not written that message, so nothing in the conversation file can be it. Found on a
# 525 MB conversation file: the attempt read the whole file, the host cancelled the hook, the hook's output for the message
# was lost with it, and from then on the line could be proven only from the whole file again, at every hook run. The last
# case shows the attempt by what it could do: in a conversation longer than the tail, an older message with the same words
# stood in for the new one, and the line was written to the ledger at its own message, before the host had recorded it.
#
# Feature 207 iteration 003 T028 (FR-109; the reviewer session's rulings of 2027-01-01). The landing looks the typed line's
# message up inside one time slice of its own. A look-up that runs out is not finished, a third answer: it is never an
# acceptance, never a refusal and never 'turn not found' (so the 30 minutes a missing record is waited for cannot turn it
# into a refusal), nothing is remembered from it and no proof is stored from it; the journal gets a row for the run, and
# the human is told once, as a note. The last case cuts the look-up with a slice of zero, in a process of its own that
# loads the store as the hook program does, and then lands the same capture with the named slice.
#
# Feature 207 iteration 003 T029 (FR-110; the reviewer session's rulings of 2027-01-01). A capture whose look-up ran out of
# the slice in three hook runs is set aside as a refused capture is, and the human is told once, in an ordinary line, how
# to defer the item after all. The runs are counted from the journal's rows for that capture, and only runs in which its
# own look-up ran out count: not a run that left it for another reason, and not a run in which an earlier capture had
# used the slice before this one was reached.
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not $IsWindows -and [string]::IsNullOrEmpty($env:SPECREW_E221_ZONE_PASS)) {
    $previousTz = $env:TZ
    $childExit = 0
    try {
        foreach ($zonePass in @(@{ Tz = 'Etc/GMT-2'; Pass = 'east' }, @{ Tz = 'Etc/GMT+5'; Pass = 'west' })) {
            Write-Host ("item deferral in real order: running in a child process with TZ={0}" -f $zonePass.Tz)
            $env:SPECREW_E221_ZONE_PASS = $zonePass.Pass; $env:TZ = $zonePass.Tz
            & pwsh -NoProfile -NonInteractive -File $PSCommandPath
            if ($LASTEXITCODE -ne 0) { $childExit = $LASTEXITCODE }
        }
    }
    finally { $env:TZ = $previousTz; Remove-Item Env:SPECREW_E221_ZONE_PASS -ErrorAction SilentlyContinue }
    exit $childExit
}

$script:AssertionCount = 0
$script:Failures = [Collections.Generic.List[string]]::new()
function Assert-True {
    param([bool] $Condition, [string] $Message)
    $script:AssertionCount++
    if (-not $Condition) { $script:Failures.Add($Message); Write-Host "FAIL: $Message" -ForegroundColor Red; return }
    Write-Host "PASS: $Message" -ForegroundColor Green
}

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..')).Path
. (Join-Path $repoRoot 'tests/support/private-test-home.ps1')
$provider = Join-Path $repoRoot 'scripts/internal/specrew-handover-provider.ps1'
$utf8 = [Text.UTF8Encoding]::new($false)

$work = Join-Path ([IO.Path]::GetTempPath()) ('f207-i002-t001-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
[IO.Directory]::CreateDirectory($work) | Out-Null
$work = (Resolve-Path -LiteralPath $work).Path

# A private home and temp for the hook program's child processes; every value is put back in the finally block.
$savedEnvironment = @{}
foreach ($name in 'USERPROFILE', 'HOME', 'TEMP', 'TMP', 'TMPDIR') { $savedEnvironment[$name] = [Environment]::GetEnvironmentVariable($name) }
$privateHome = $null

function Add-HostRecord {
    # What the HOST writes into its conversation file: Claude Code a `user` record with promptId; Codex a turn_context line
    # with turn_id, then a response_item (the shapes of tests/integration/codex-capture-line-agrees-with-record.tests.ps1).
    param($Conversation, [string]$MessageId, [string]$Role, [string]$Text)
    $stamp = [DateTimeOffset]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ss.fffZ')
    $records = switch ($Conversation.HostKind) {
        'codex' {
            if ($Role -eq 'user') { [ordered]@{ timestamp = $stamp; type = 'turn_context'; payload = [ordered]@{ turn_id = $MessageId } } }
            [ordered]@{ timestamp = $stamp; type = 'response_item'; payload = [ordered]@{ type = 'message'; role = $Role
                    content = @([ordered]@{ type = $(if ($Role -eq 'user') { 'input_text' } else { 'output_text' }); text = $Text })
                }
            }
        }
        'claude' {
            if ($Role -eq 'user') {
                [ordered]@{ type = 'user'; uuid = [guid]::NewGuid().ToString(); promptId = $MessageId; sessionId = $Conversation.Session; timestamp = $stamp
                    origin = [ordered]@{ kind = 'human' }; turnOrigin = 'human'; promptSource = 'typed'; message = [ordered]@{ role = 'user'; content = $Text }
                }
            }
            else {
                [ordered]@{ type = 'assistant'; uuid = [guid]::NewGuid().ToString(); sessionId = $Conversation.Session; timestamp = $stamp
                    message = [ordered]@{ role = 'assistant'; content = @([ordered]@{ type = 'text'; text = $Text }) }
                }
            }
        }
    }
    foreach ($record in @($records)) { [IO.File]::AppendAllText($Conversation.Transcript, (($record | ConvertTo-Json -Compress -Depth 10) + "`n"), $utf8) }
}

function New-FixtureProject {
    # One iteration with a pending task, a second requirement and a pending hardening concern: one item for each line.
    param([string]$Name)
    $root = Join-Path $work $Name
    foreach ($directory in '.specrew', '.squad', 'specs/001-fixture/iterations/003/quality') { [IO.Directory]::CreateDirectory((Join-Path $root $directory)) | Out-Null }
    $write = { param([string]$Relative, [string[]]$Lines) [IO.File]::WriteAllText((Join-Path $root $Relative), (($Lines -join "`n") + "`n"), $utf8) }
    & $write '.specrew/config.yml' @('specrew_version: "0.40.0"', 'bootstrap_mode: "fixture"')
    & $write '.squad/decisions.md' @('# Decisions Ledger')
    & $write 'specs/001-fixture/spec.md' @('# Spec', '', '- **FR-001**: one', '- **FR-002**: two')
    & $write 'specs/001-fixture/iterations/003/plan.md' @('# Plan', '', '## Tasks', '', '| Task | Title | Requirement | Status |', '| ---- | ----- | ----------- | ------ |',
        '| T001 | First | FR-001 | done |', '| T002 | Second | FR-002 | pending |')
    & $write 'specs/001-fixture/iterations/003/state.md' @('# State', '', '**Iteration Status**: in-progress')
    & $write 'specs/001-fixture/iterations/003/quality/hardening-gate.md' @('# Hardening Gate', '', '## Concern Review', '',
        '| Concern | Category | Status | Evidence Basis | Runtime Evidence Status | Expected Controls | Blocking | Rationale | Approval |',
        '| ------- | -------- | ------ | -------------- | ----------------------- | ----------------- | -------- | --------- | -------- |',
        '| Rate limiting | operational | pending | planning-time-analysis | pending-post-implementation | Quotas per caller. | true | Not built yet. | none |',
        '| Audit trail | operational | addressed | planning-time-analysis | not-needed | Log every write. | true | Built. | none |')
    $null = & git init -q -b 001-fixture $root 2>&1
    $null = & git -C $root -c user.name=fixture -c user.email=fixture@example.invalid add -A 2>&1
    $null = & git -C $root -c user.name=fixture -c user.email=fixture@example.invalid commit -q -m init 2>&1
    if ($LASTEXITCODE -ne 0) { throw "the fixture project's first commit failed in $root" }
    return $root
}

function Invoke-Hook {
    # The product's hook program with the arguments the dispatcher gives it; returns its lines without colour codes.
    param([string]$Root, $Conversation, [string]$Kind, [string]$MessageId = '', [string]$Text = '')
    $out = if ($Kind -eq 'prompt') {
        # 003 T023: as the dispatcher gives it from each host's binding - Claude Code's names a field shown to the human, Codex's none.
        $humanLine = if ($Conversation.HostKind -eq 'claude') { 'shown' } else { 'carried' }
        & pwsh -NoProfile -NonInteractive -File $provider --project-root $Root --host-kind $Conversation.HostKind --source-event UserPromptSubmit --transcript-path $Conversation.Transcript `
            --last-user-message $Text --turn-origin typed-user --message-identity declared --message-id $MessageId --session-id $Conversation.Session --human-line $humanLine 2>&1
    }
    else {
        & pwsh -NoProfile -NonInteractive -File $provider --event-json '{"hook_event_name":"Stop"}' --project-root $Root --host-kind $Conversation.HostKind --transcript-path $Conversation.Transcript `
            --message-identity declared --session-id $Conversation.Session 2>&1
    }
    return @($out | ForEach-Object { ([string]$_) -replace '\x1b\[[0-9;]*m', '' })
}

function Get-DeferralStore {
    param([string]$Root)
    $store = Join-Path $Root '.specrew/authority/item-deferrals'
    $files = @(if (Test-Path -LiteralPath $store) { Get-ChildItem -LiteralPath $store -File | ForEach-Object Name })
    $journal = Join-Path $store 'landings.jsonl'
    $rows = @(if (Test-Path -LiteralPath $journal) { Get-Content -LiteralPath $journal | Where-Object { $_.Trim() } | ForEach-Object { $_ | ConvertFrom-Json } })
    $ledger = [IO.File]::ReadAllText((Join-Path $Root '.squad/decisions.md'))
    return [pscustomobject]@{
        Captures     = @($files | Where-Object { $_ -match '\.json$' })
        Refused      = @($files | Where-Object { $_ -match '\.refused$' })
        Rows         = $rows
        DeferEntries = @([regex]::Matches($ledger, '(?m)^- \*\*Type\*\*:\s*defer\s*$')).Count
    }
}

try {
    $privateHome = Enter-SpecrewPrivateTestHome -Label 'f207-i002-t001'
    $env:USERPROFILE = $privateHome.Path; $env:HOME = $privateHome.Path
    $privateTemp = Join-Path $work 'tmp'; [IO.Directory]::CreateDirectory($privateTemp) | Out-Null
    $env:TEMP = $privateTemp; $env:TMP = $privateTemp; $env:TMPDIR = $privateTemp

    $offset = [TimeZoneInfo]::Local.GetUtcOffset([DateTime]::UtcNow)
    $east = ($offset.TotalMinutes -ge 30)
    Write-Host ("zone of this run: {0}, {1:+00;-00}:{2:00} from UTC" -f [TimeZoneInfo]::Local.Id, [int][Math]::Truncate($offset.TotalHours), [Math]::Abs($offset.Minutes))
    if ($IsWindows) {
        if (-not $east) { Write-Host 'NOTE: this machine is not 30 minutes or more east of UTC, so this run does not show the east-of-UTC behaviour. The runs on Linux and macOS force the zone.' -ForegroundColor Yellow }
    }
    elseif ($env:SPECREW_E221_ZONE_PASS -eq 'west') { Assert-True ($offset.TotalMinutes -le -30) ("the child process took the forced zone west of UTC (offset {0})" -f $offset) }
    else { Assert-True $east ("the child process took the forced zone east of UTC (offset {0})" -f $offset) }

    $lines = [ordered]@{
        'hardening'   = 'defer hardening Rate limiting to beta45'
        'task'        = 'defer task T002 to beta45'
        'requirement' = 'defer requirement FR-002 to beta45'
    }
    foreach ($hostKind in 'claude', 'codex') {
        foreach ($itemKind in $lines.Keys) {
            $line = [string]$lines[$itemKind]
            $label = "[$hostKind, $itemKind]"
            Write-Host "Case $label '$line' in real order: the prompt hook, then the host's record, then the turn end"
            $root = New-FixtureProject -Name "$hostKind-$itemKind"
            $conversation = [pscustomobject]@{ HostKind = $hostKind; Transcript = (Join-Path $work "tx-$hostKind-$itemKind.jsonl"); Session = "session-$hostKind-$itemKind" }
            [IO.File]::WriteAllText($conversation.Transcript, '', $utf8)
            # An earlier exchange, so the conversation file holds records before the typed line.
            Add-HostRecord $conversation ('msg-' + [guid]::NewGuid().ToString('N').Substring(0, 12)) 'user' 'hello'
            Add-HostRecord $conversation '' 'assistant' 'Hello.'

            $messageId = 'msg-' + [guid]::NewGuid().ToString('N').Substring(0, 12)
            $promptOut = Invoke-Hook -Root $root -Conversation $conversation -Kind prompt -MessageId $messageId -Text $line
            $afterPrompt = Get-DeferralStore -Root $root
            Assert-True ($afterPrompt.Captures.Count -eq 1 -and $afterPrompt.Refused.Count -eq 0) ("$label after the prompt hook the capture waits for the host's record (captures: {0}; refused: {1})" -f $afterPrompt.Captures.Count, $afterPrompt.Refused.Count)
            $refusedRows = @($afterPrompt.Rows | Where-Object { [string]$_.outcome -ceq 'refused' })
            $saidNotRecorded = @($promptOut | Where-Object { $_ -match 'WAS NOT RECORDED|was not recorded' })
            Assert-True ($refusedRows.Count -eq 0 -and $saidNotRecorded.Count -eq 0) ("$label the prompt hook refuses nothing and tells the human nothing was refused (refused rows: {0}; said: {1})" -f $refusedRows.Count, (($saidNotRecorded | Select-Object -First 1) -replace '^(.{0,160}).*$', '$1'))

            # 003 T023 (FR-102): the one sentence for the agent, read by its words.
            $captured = @($promptOut | Where-Object { $_ -match 'was captured' })
            $sentence = if ($captured.Count -eq 1) { [string]$captured[0] } else { '' }
            Assert-True ($captured.Count -eq 1) ("$label the prompt hook tells the agent once that the line was captured (lines that say so: {0})" -f $captured.Count)
            Assert-True ($sentence.Contains("'$line'")) "$label the sentence names the line as the human typed it"
            Assert-True ($sentence -match 'at the end of this turn') "$label the sentence says when the line is written: at the end of this turn"
            Assert-True ($sentence -match 'do not need to look for it' -and $sentence -match 'check the store') "$label the sentence tells the agent that it need not look for the line or check the store"
            Assert-True ($captured.Count -eq 1 -and -not $sentence.StartsWith('<<<SPECREW-VISIBLE-LINE>>>')) "$label the sentence is for the agent: it is not marked as a line the human must be shown"
            Assert-True ($captured.Count -eq 1 -and $sentence -notmatch 'is recorded') "$label the sentence does not say the line is recorded, because at the prompt it is not"
            if ($hostKind -eq 'claude') {
                Assert-True ($sentence -match 'tells the human the outcome itself' -and $sentence -notmatch 'given to you') "$label on a host that shows Specrew's lines, the sentence says Specrew tells the human the outcome itself"
            }
            else {
                Assert-True ($sentence -match 'given to you' -and $sentence -match 'Tell the human then' -and $sentence -notmatch 'tells the human the outcome itself') "$label on a host that does not show Specrew's lines, the sentence says the outcome is given to the agent, who tells the human"
            }

            Add-HostRecord $conversation $messageId 'user' $line
            Add-HostRecord $conversation '' 'assistant' 'Noted.'
            $stopOut = Invoke-Hook -Root $root -Conversation $conversation -Kind stop
            $afterStop = Get-DeferralStore -Root $root
            $landedRows = @($afterStop.Rows | Where-Object { [string]$_.outcome -ceq 'landed' -and -not [string]::IsNullOrWhiteSpace([string]$_.decision_id) })
            Assert-True ($landedRows.Count -eq 1 -and @($afterStop.Rows).Count -eq 1) ("$label the turn end lands the deferral once (landed rows: {0} of {1})" -f $landedRows.Count, @($afterStop.Rows).Count)
            Assert-True ($afterStop.DeferEntries -eq 1) ("$label the decisions ledger holds one defer entry (found: {0})" -f $afterStop.DeferEntries)
            $saidRecorded = @($stopOut | Where-Object { $_ -match [regex]::Escape("your '$line' is recorded") })
            Assert-True ($saidRecorded.Count -ge 1) "$label the turn end tells the human the line is recorded"
            # 003 T023 (FR-102): the recorded line is marked as a note, which never stops a turn's end, and not as a line
            # that reports something lost.
            Assert-True ($saidRecorded.Count -ge 1 -and ([string]$saidRecorded[0]).StartsWith('<<<SPECREW-VISIBLE-NOTE>>>')) ("$label the recorded line is marked as a note (it starts: {0})" -f $(if ($saidRecorded.Count -ge 1) { ([string]$saidRecorded[0]).Substring(0, [Math]::Min(30, ([string]$saidRecorded[0]).Length)) } else { 'nothing' }))
            Assert-True (@($stopOut | Where-Object { $_ -match 'was captured' }).Count -eq 0) "$label the turn end does not say again that the line was captured"
            # Control: a later message that is no such line gets no such sentence.
            $laterOut = Invoke-Hook -Root $root -Conversation $conversation -Kind prompt -MessageId ('msg-' + [guid]::NewGuid().ToString('N').Substring(0, 12)) -Text 'thank you'
            Assert-True (@($laterOut | Where-Object { $_ -match 'was captured' }).Count -eq 0) "$label a later message that is no such line gets no such sentence"
        }
    }

    # 003 T027, the addition: the same words typed again in a conversation longer than the tail.
    $label = '[claude, the same words again in a long conversation]'
    $line = 'defer task T002 to beta45'
    Write-Host "Case $label '$line': an older message with the same words lies before the tail"
    $root = New-FixtureProject -Name 'claude-again'
    $conversation = [pscustomobject]@{ HostKind = 'claude'; Transcript = (Join-Path $work 'tx-claude-again.jsonl'); Session = 'session-claude-again' }
    [IO.File]::WriteAllText($conversation.Transcript, '', $utf8)
    # The older message: the human typed these words once before, and that message's hook left no output (its turn recorded nothing).
    Add-HostRecord $conversation ('msg-' + [guid]::NewGuid().ToString('N').Substring(0, 12)) 'user' $line
    Add-HostRecord $conversation '' 'assistant' 'Noted.'
    # More than the tail's 2 MiB of the agent's own records, which the look-up does not read.
    $fillerLine = ([ordered]@{ type = 'assistant'; uuid = [guid]::NewGuid().ToString(); sessionId = $conversation.Session
            message = [ordered]@{ role = 'assistant'; content = @([ordered]@{ type = 'text'; text = ('x' * 65000) }) } } | ConvertTo-Json -Compress -Depth 10)
    $filler = [Text.StringBuilder]::new()
    for ($written = 0; $written -lt 2621440; $written += ($fillerLine.Length + 1)) { [void]$filler.Append($fillerLine).Append("`n") }
    [IO.File]::AppendAllText($conversation.Transcript, $filler.ToString(), $utf8)
    Assert-True (([IO.FileInfo]::new($conversation.Transcript)).Length -gt 2097152) "$label the conversation file is longer than the tail"

    $messageId = 'msg-' + [guid]::NewGuid().ToString('N').Substring(0, 12)
    $promptOut = Invoke-Hook -Root $root -Conversation $conversation -Kind prompt -MessageId $messageId -Text $line
    $afterPrompt = Get-DeferralStore -Root $root
    Assert-True (@($afterPrompt.Rows).Count -eq 0 -and $afterPrompt.DeferEntries -eq 0) ("$label the message's own step writes nothing to the ledger: the host has not recorded the message yet (landing rows: {0}; defer entries: {1})" -f @($afterPrompt.Rows).Count, $afterPrompt.DeferEntries)
    Assert-True ($afterPrompt.Captures.Count -eq 1 -and $afterPrompt.Refused.Count -eq 0) ("$label the capture waits for the host's record (captures: {0}; refused: {1})" -f $afterPrompt.Captures.Count, $afterPrompt.Refused.Count)
    $captured = @($promptOut | Where-Object { $_ -match 'was captured' })
    Assert-True ($captured.Count -eq 1 -and ([string]$captured[0]) -match 'at the end of this turn') ("$label the agent is told the line is written at the end of this turn (lines that say so: {0})" -f $captured.Count)
    Assert-True (@($promptOut | Where-Object { $_ -match 'is recorded' }).Count -eq 0) "$label the message's own step does not say the line is recorded"

    Add-HostRecord $conversation $messageId 'user' $line
    Add-HostRecord $conversation '' 'assistant' 'Noted.'
    $stopOut = Invoke-Hook -Root $root -Conversation $conversation -Kind stop
    $afterStop = Get-DeferralStore -Root $root
    $landedRows = @($afterStop.Rows | Where-Object { [string]$_.outcome -ceq 'landed' -and -not [string]::IsNullOrWhiteSpace([string]$_.decision_id) })
    Assert-True ($landedRows.Count -eq 1 -and @($afterStop.Rows).Count -eq 1 -and $afterStop.DeferEntries -eq 1) ("$label the turn end lands the deferral once (landed rows: {0} of {1}; defer entries: {2})" -f $landedRows.Count, @($afterStop.Rows).Count, $afterStop.DeferEntries)
    Assert-True (@($stopOut | Where-Object { $_ -match [regex]::Escape("your '$line' is recorded") }).Count -ge 1) "$label the turn end tells the human the line is recorded"

    # 003 T028 (FR-109): the landing's look-up inside its own time slice. The product's store is loaded in a process of
    # its own, as the hook program loads it, and a look-up is cut with a slice of zero, so no case depends on a clock.
    $label = '[claude, a look-up that runs out of its slice]'
    $line = 'defer task T002 to beta45'
    Write-Host "Case $label '$line': not finished is a third answer"
    $root = New-FixtureProject -Name 'claude-bounded'
    $conversation = [pscustomobject]@{ HostKind = 'claude'; Transcript = (Join-Path $work 'tx-claude-bounded.jsonl'); Session = 'session-claude-bounded' }
    [IO.File]::WriteAllText($conversation.Transcript, '', $utf8)
    Add-HostRecord $conversation ('msg-' + [guid]::NewGuid().ToString('N').Substring(0, 12)) 'user' 'hello'
    Add-HostRecord $conversation '' 'assistant' 'Hello.'
    $messageId = 'msg-' + [guid]::NewGuid().ToString('N').Substring(0, 12)
    $null = Invoke-Hook -Root $root -Conversation $conversation -Kind prompt -MessageId $messageId -Text $line
    Add-HostRecord $conversation $messageId 'user' $line
    Add-HostRecord $conversation '' 'assistant' 'Noted.'
    $beforeProbe = Get-DeferralStore -Root $root
    Assert-True ($beforeProbe.Captures.Count -eq 1 -and @($beforeProbe.Rows).Count -eq 0) ("$label the capture waits and the host has recorded the message (captures: {0}; landing rows: {1})" -f $beforeProbe.Captures.Count, @($beforeProbe.Rows).Count)
    $probe = Join-Path $work 'bounded-probe.ps1'
    [IO.File]::WriteAllText($probe, @'
param([string]$Repo, [string]$Root, [string]$Transcript, [string]$Session)
$ErrorActionPreference = 'Stop'
$bootstrap = Join-Path $Repo 'scripts/internal/bootstrap'
. (Join-Path $bootstrap 'ConversationCaptureAccessor.ps1')
. (Join-Path $bootstrap 'HumanAuthorityStore.ps1')
$ErrorActionPreference = 'Stop'
function Say([string]$Key, $Value) { [Console]::Out.WriteLine(('{0}={1}' -f $Key, [string]$Value)) }
# The step's label has its own name: a parameter called Name would hide the capture's name from the step's body.
function Step([string]$StepLabel, [scriptblock]$Body) { try { & $Body } catch { Say ($StepLabel + '-error') $_.Exception.Message } }
$store = Join-Path $Root '.specrew/authority/item-deferrals'
$journal = Join-Path $store 'landings.jsonl'
$capture = @([IO.Directory]::GetFiles($store, '*.json'))[0]
$name = [IO.Path]::GetFileName($capture)
$turn = [string]([IO.File]::ReadAllText($capture) | ConvertFrom-Json).turn_identity
$rowOutcomes = { (@(if ([IO.File]::Exists($journal)) { [IO.File]::ReadAllLines($journal) | Where-Object { $_.Trim() } | ForEach-Object { [string]($_ | ConvertFrom-Json).outcome } }) -join ',') }
$deferEntries = { @([regex]::Matches([IO.File]::ReadAllText((Join-Path $Root '.squad/decisions.md')), '(?m)^- \*\*Type\*\*:\s*defer\s*$')).Count }
$outcomeOf = { param($Outcomes) $mine = @(@($Outcomes) | Where-Object { $null -ne $_ -and [string]$_.fact -ceq $name }); if ($mine.Count -eq 1) { [string]$mine[0].outcome + '|' + [string]$mine[0].reason } else { 'outcomes for the capture: ' + $mine.Count } }
$zeroClock = { [pscustomobject]@{ Watch = [Diagnostics.Stopwatch]::StartNew(); LimitMs = [long]0; Cuts = 0 } }
# 003 T029 sets a capture aside after three runs in which its look-up ran out. This case cuts the same capture in three
# runs, each for a point of its own, so it lifts that number in this process; the case after it holds the number itself.
$script:SpecrewItemDeferralLookupRunsBeforeSetAside = 100

Step 'slice' { Say 'slice' $script:SpecrewItemDeferralLookupSliceMilliseconds }
Step 'parse' {
    # A pass cut between the lines of the parse keeps nothing; the same pass with no clock keeps its window.
    $script:SpecrewBoundedLookup = & $zeroClock
    $threw = ''
    try { $null = Get-SpecrewCitedTurnParsedWindow -TranscriptPath $Transcript -MaxLines 100000000 -MaxBytes 2097152 } catch { $threw = $_.Exception.GetType().Name + ':' + $_.Exception.Message }
    $script:SpecrewBoundedLookup = $null
    Say 'parse-cut' $threw
    Say 'parse-kept-after-cut' $script:SpecrewCitedTurnParseCache.Count
    $window = Get-SpecrewCitedTurnParsedWindow -TranscriptPath $Transcript -MaxLines 100000000 -MaxBytes 2097152
    Say 'parse-kept-after-full' $script:SpecrewCitedTurnParseCache.Count
    # A pass cut between the records of the walk keeps no walk with the window.
    $script:SpecrewBoundedLookup = & $zeroClock
    $threw = ''
    try { $null = Read-SpecrewCitedTypedTurn -ProjectRoot $Root -HostKind 'claude' -TurnIdentity $turn -TranscriptPath $Transcript -MaxLines 100000000 -MaxBytes 2097152 } catch { $threw = $_.Exception.GetType().Name + ':' + $_.Exception.Message }
    $script:SpecrewBoundedLookup = $null
    Say 'walk-cut' $threw
    Say 'walks-kept-after-cut' $window.Walks.Count
}
$script:SpecrewBoundedLookup = $null
Step 'sender' {
    $script:SpecrewBoundedLookup = & $zeroClock
    $sender = Resolve-SpecrewAuthorizationSender -ProjectRoot $Root -TurnIdentity $turn -Purpose 'item deferral' -HostKind 'claude' -NoRecord
    $script:SpecrewBoundedLookup = $null
    Say 'cut-sender' ('{0}|{1}|{2}' -f [bool]$sender.accepted, [string]$sender.sender, [string]$sender.reason)
}
$script:SpecrewBoundedLookup = $null
Step 'cut' {
    $outcomes = @(Invoke-SpecrewItemDeferralLanding -ProjectRoot $Root -LookupSliceMilliseconds 0)
    Say 'cut-outcome' (& $outcomeOf $outcomes)
    Say 'cut-capture-kept' ([IO.File]::Exists($capture) -and -not [IO.File]::Exists($capture + '.refused'))
    Say 'cut-rows' (& $rowOutcomes)
    Say 'cut-defer-entries' (& $deferEntries)
    Say 'cut-proof-stored' ([IO.File]::Exists((Join-Path $Root '.specrew/authority/turn-proofs.jsonl')))
    Say 'cut-clock-cleared' ($null -eq $script:SpecrewBoundedLookup)
}
Step 'late' {
    # Two hours later the capture is older than the 30 minutes a missing record is waited for. A cut look-up is not a missing record.
    $outcomes = @(Invoke-SpecrewItemDeferralLanding -ProjectRoot $Root -NowUtc ([DateTimeOffset]::UtcNow.AddHours(2).ToString('o')) -LookupSliceMilliseconds 0)
    Say 'late-outcome' (& $outcomeOf $outcomes)
    Say 'late-capture-kept' ([IO.File]::Exists($capture) -and -not [IO.File]::Exists($capture + '.refused'))
    Say 'late-rows' (& $rowOutcomes)
}
Step 'remembered' {
    # The same process, no clock: nothing of the cut look-ups stands in for the answer.
    $sender = Resolve-SpecrewAuthorizationSender -ProjectRoot $Root -TurnIdentity $turn -Purpose 'item deferral' -HostKind 'claude' -NoRecord
    Say 'after-cut-sender' ('{0}|{1}' -f [bool]$sender.accepted, [string]$sender.reason)
}
Step 'note' {
    $recorded = [System.Collections.Generic.List[string]]::new()
    $said = [string](Get-SpecrewAuthorityNotRecordedDisclosure -ProjectRoot $Root -HostKind 'claude' -SessionId $Session -RecordedLines $recorded)
    Say 'note' $said
    Say 'note-is-a-note' ($recorded.Count -eq 1 -and [string]$recorded[0] -ceq $said)
    Say 'note-said-again' (-not [string]::IsNullOrEmpty([string](Get-SpecrewAuthorityNotRecordedDisclosure -ProjectRoot $Root -HostKind 'claude' -SessionId $Session)))
}
Step 'writer-cut' {
    # The landing's own look-up finishes; the slice runs out before the writer checks the sender again. Nothing is written.
    # The wrapper clears the sender memo, and that is this test's doing, not the product's. Left alone, the writer's check is
    # answered from the landing's own finished look-up and the entry is written, rightly, since a look-up did finish (run once
    # without the clearing on 2027-01-01: landed, one defer entry). The clearing makes the writer read again, so that the cut
    # can reach it; what the case holds is that a cut there writes nothing.
    $realWriter = ${function:Write-SpecrewDeferDecisionEntry}
    function Write-SpecrewDeferDecisionEntry {
        [CmdletBinding()]
        param([Parameter(Mandatory)][string]$ProjectRoot, [Parameter(Mandatory)][string]$CapturePath, [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o')))
        if ($null -ne $script:SpecrewBoundedLookup) { $script:SpecrewBoundedLookup.LimitMs = [long]0 }
        $script:SpecrewSenderLookupMemo.Clear()
        & $realWriter @PSBoundParameters
    }
    $outcomes = @(Invoke-SpecrewItemDeferralLanding -ProjectRoot $Root)
    Say 'writer-cut-outcome' (& $outcomeOf $outcomes)
    Say 'writer-cut-capture-kept' ([IO.File]::Exists($capture) -and -not [IO.File]::Exists($capture + '.refused'))
    Say 'writer-cut-rows' (& $rowOutcomes)
    Say 'writer-cut-defer-entries' (& $deferEntries)
}
Step 'full' {
    # The named slice on this short file: the deferral lands as it does today.
    $outcomes = @(Invoke-SpecrewItemDeferralLanding -ProjectRoot $Root)
    Say 'full-outcome' ((& $outcomeOf $outcomes) -replace '\|.*$', '')
    Say 'full-last-row' (((& $rowOutcomes) -split ',')[-1])
    Say 'full-defer-entries' (& $deferEntries)
}
Step 'refusal' {
    # A refusal with no cut: a capture whose text does not match its recorded hash.
    $copy = Join-Path $store 'ffffffffffffffff.json'
    $changed = [IO.File]::ReadAllText($capture) | ConvertFrom-Json
    $changed.response_hash = '0' * 64
    [IO.File]::WriteAllText($copy, ($changed | ConvertTo-Json -Compress -Depth 8), [Text.UTF8Encoding]::new($false))
    $outcomes = @(Invoke-SpecrewItemDeferralLanding -ProjectRoot $Root)
    $mine = @(@($outcomes) | Where-Object { $null -ne $_ -and [string]$_.fact -ceq 'ffffffffffffffff.json' })
    Say 'refusal-outcome' $(if ($mine.Count -eq 1) { [string]$mine[0].outcome } else { 'outcomes for the copy: ' + $mine.Count })
    Say 'refusal-set-aside' ([IO.File]::Exists($copy + '.refused') -and -not [IO.File]::Exists($copy))
    Say 'refusal-last-row' (((& $rowOutcomes) -split ',')[-1])
    Say 'refusal-defer-entries' (& $deferEntries)
    Say 'refusal-said' ([string](Get-SpecrewAuthorityNotRecordedDisclosure -ProjectRoot $Root -HostKind 'claude' -SessionId $Session) -match 'was not recorded')
}
'@, $utf8)
    $probeOut = @(& pwsh -NoProfile -NonInteractive -File $probe -Repo $repoRoot -Root $root -Transcript $conversation.Transcript -Session $conversation.Session 2>&1 | ForEach-Object { [string]$_ })
    $probeSaid = @{}
    foreach ($probeLine in $probeOut) { if ($probeLine -match '^([a-z0-9-]+)=(.*)$') { $probeSaid[[string]$Matches[1]] = [string]$Matches[2] } }
    $said = { param([string]$Key) if ($probeSaid.ContainsKey($Key)) { [string]$probeSaid[$Key] } else { '(not said)' } }
    $errors = @($probeSaid.Keys | Where-Object { $_ -match '-error$' } | Sort-Object | ForEach-Object { $_ + ': ' + $probeSaid[$_] })
    Assert-True ($errors.Count -eq 0) ("$label every step of the probe ran ({0})" -f $(if ($errors.Count) { $errors -join '; ' } else { 'no step failed' }))
    Assert-True ((& $said 'slice') -ceq '15000') ("$label the slice is one named value of 15 seconds (it is: {0} ms)" -f (& $said 'slice'))
    Assert-True ((& $said 'cut-sender') -ceq 'False|not-checked|lookup-not-finished') ("$label a cut look-up is not accepted, and its answer is 'not finished', never 'turn not found' (accepted|sender|reason: {0})" -f (& $said 'cut-sender'))
    Assert-True ((& $said 'cut-outcome') -ceq 'pending|the check did not finish in time') ("$label the landing leaves the capture waiting and says why (outcome|reason: {0})" -f (& $said 'cut-outcome'))
    Assert-True ((& $said 'cut-capture-kept') -ceq 'True' -and (& $said 'cut-defer-entries') -ceq '0') ("$label nothing is deferred and nothing is refused: the capture is as it was (kept: {0}; defer entries: {1})" -f (& $said 'cut-capture-kept'), (& $said 'cut-defer-entries'))
    Assert-True ((& $said 'cut-rows') -ceq 'not-finished') ("$label the journal has one row for the run that ran out (rows: {0})" -f (& $said 'cut-rows'))
    Assert-True ((& $said 'cut-proof-stored') -ceq 'False') ("$label no proof is stored from a cut look-up (a proof file exists: {0})" -f (& $said 'cut-proof-stored'))
    Assert-True ((& $said 'cut-clock-cleared') -ceq 'True') ("$label the clock is the landing's own: none is left set after it (cleared: {0})" -f (& $said 'cut-clock-cleared'))
    Assert-True ((& $said 'late-outcome') -ceq 'pending|the check did not finish in time' -and (& $said 'late-capture-kept') -ceq 'True' -and (& $said 'late-rows') -ceq 'not-finished,not-finished') ("$label a capture older than 30 minutes is still not refused by a look-up that ran out (outcome|reason: {0}; kept: {1}; rows: {2})" -f (& $said 'late-outcome'), (& $said 'late-capture-kept'), (& $said 'late-rows'))
    Assert-True ((& $said 'after-cut-sender') -clike 'True|*') ("$label a cut look-up is not remembered: the next look-up in the same process finds the message (accepted|reason: {0})" -f (& $said 'after-cut-sender'))
    Assert-True ((& $said 'parse-cut') -ceq 'TimeoutException:specrew-lookup-not-finished' -and (& $said 'parse-kept-after-cut') -ceq '0' -and (& $said 'parse-kept-after-full') -ceq '1') ("$label a parse cut between lines keeps no window; a full parse keeps one (cut: {0}; kept after the cut: {1}; after a full pass: {2})" -f (& $said 'parse-cut'), (& $said 'parse-kept-after-cut'), (& $said 'parse-kept-after-full'))
    Assert-True ((& $said 'walk-cut') -ceq 'TimeoutException:specrew-lookup-not-finished' -and (& $said 'walks-kept-after-cut') -ceq '0') ("$label a walk cut between records is not kept with its window (cut: {0}; walks kept: {1})" -f (& $said 'walk-cut'), (& $said 'walks-kept-after-cut'))
    $notYet = "Specrew has not yet checked your line '" + $line + "': this conversation is long and the check did not finish in time. Nothing is deferred yet, and nothing you wrote is lost. Specrew tries again by itself; there is nothing for you to do now."
    Assert-True ((& $said 'note') -ceq $notYet) ("$label the human is told in the sentence as ruled (said: {0})" -f (& $said 'note'))
    Assert-True ((& $said 'note-is-a-note') -ceq 'True' -and (& $said 'note-said-again') -ceq 'False') ("$label it is a note, and it is said once for the capture though two runs ran out (a note: {0}; said again: {1})" -f (& $said 'note-is-a-note'), (& $said 'note-said-again'))
    Assert-True ((& $said 'writer-cut-outcome') -ceq 'pending|the check did not finish in time' -and (& $said 'writer-cut-defer-entries') -ceq '0' -and (& $said 'writer-cut-capture-kept') -ceq 'True' -and (& $said 'writer-cut-rows') -ceq 'not-finished,not-finished,not-finished') ("$label when the writer's own check of the sender is cut, the writer writes nothing and the capture waits (outcome|reason: {0}; defer entries: {1}; kept: {2}; rows: {3})" -f (& $said 'writer-cut-outcome'), (& $said 'writer-cut-defer-entries'), (& $said 'writer-cut-capture-kept'), (& $said 'writer-cut-rows'))
    Assert-True ((& $said 'refusal-outcome') -ceq 'refused' -and (& $said 'refusal-set-aside') -ceq 'True' -and (& $said 'refusal-last-row') -ceq 'refused' -and (& $said 'refusal-defer-entries') -ceq '1' -and (& $said 'refusal-said') -ceq 'True') ("$label a refusal by the writer in a run with no cut is still a refusal, set aside and told as today (outcome: {0}; set aside: {1}; last row: {2}; defer entries: {3}; told: {4})" -f (& $said 'refusal-outcome'), (& $said 'refusal-set-aside'), (& $said 'refusal-last-row'), (& $said 'refusal-defer-entries'), (& $said 'refusal-said'))
    Assert-True ((& $said 'full-outcome') -ceq 'landed' -and (& $said 'full-last-row') -ceq 'landed' -and (& $said 'full-defer-entries') -ceq '1') ("$label with the named slice the deferral on this short file lands as today (outcome: {0}; last row: {1}; defer entries: {2})" -f (& $said 'full-outcome'), (& $said 'full-last-row'), (& $said 'full-defer-entries'))

    # 003 T029 (FR-110): a capture whose look-up ran out of the slice in three hook runs is set aside. As in the case above,
    # the store is loaded in a process of its own and a look-up is cut with a slice of zero.
    $label = '[claude, a capture that can never be checked]'
    $line = 'defer task T002 to beta45'
    Write-Host "Case $label '$line': set aside after three runs that ran out"
    $root = New-FixtureProject -Name 'claude-set-aside'
    $conversation = [pscustomobject]@{ HostKind = 'claude'; Transcript = (Join-Path $work 'tx-claude-set-aside.jsonl'); Session = 'session-claude-set-aside' }
    [IO.File]::WriteAllText($conversation.Transcript, '', $utf8)
    Add-HostRecord $conversation ('msg-' + [guid]::NewGuid().ToString('N').Substring(0, 12)) 'user' 'hello'
    Add-HostRecord $conversation '' 'assistant' 'Hello.'
    $messageId = 'msg-' + [guid]::NewGuid().ToString('N').Substring(0, 12)
    $null = Invoke-Hook -Root $root -Conversation $conversation -Kind prompt -MessageId $messageId -Text $line
    Add-HostRecord $conversation $messageId 'user' $line
    Add-HostRecord $conversation '' 'assistant' 'Noted.'
    $beforeProbe = Get-DeferralStore -Root $root
    Assert-True ($beforeProbe.Captures.Count -eq 1 -and @($beforeProbe.Rows).Count -eq 0) ("$label the capture waits and the host has recorded the message (captures: {0}; landing rows: {1})" -f $beforeProbe.Captures.Count, @($beforeProbe.Rows).Count)
    $probe = Join-Path $work 'set-aside-probe.ps1'
    [IO.File]::WriteAllText($probe, @'
param([string]$Repo, [string]$Root, [string]$Session)
$ErrorActionPreference = 'Stop'
$bootstrap = Join-Path $Repo 'scripts/internal/bootstrap'
. (Join-Path $bootstrap 'ConversationCaptureAccessor.ps1')
. (Join-Path $bootstrap 'HumanAuthorityStore.ps1')
$ErrorActionPreference = 'Stop'
function Say([string]$Key, $Value) { [Console]::Out.WriteLine(('{0}={1}' -f $Key, [string]$Value)) }
# The step's label has its own name: a parameter called Name would hide the capture's name from the step's body.
function Step([string]$StepLabel, [scriptblock]$Body) { try { & $Body } catch { Say ($StepLabel + '-error') $_.Exception.Message } }
$store = Join-Path $Root '.specrew/authority/item-deferrals'
$journal = Join-Path $store 'landings.jsonl'
$capture = @([IO.Directory]::GetFiles($store, '*.json'))[0]
$name = [IO.Path]::GetFileName($capture)
$turn = [string]([IO.File]::ReadAllText($capture) | ConvertFrom-Json).turn_identity
$rows = { (@(if ([IO.File]::Exists($journal)) { [IO.File]::ReadAllLines($journal) | Where-Object { $_.Trim() } | ForEach-Object { $r = $_ | ConvertFrom-Json; $(if ([string]$r.fact -ceq $name) { '' } else { 'other:' }) + [string]$r.outcome } }) -join ',') }
$deferEntries = { @([regex]::Matches([IO.File]::ReadAllText((Join-Path $Root '.squad/decisions.md')), '(?m)^- \*\*Type\*\*:\s*defer\s*$')).Count }
$outcomeOf = { param($Outcomes, [string]$Fact = $name) $mine = @(@($Outcomes) | Where-Object { $null -ne $_ -and [string]$_.fact -ceq $Fact }); if ($mine.Count -eq 1) { [string]$mine[0].outcome + '|' + [string]$mine[0].reason } else { 'outcomes for the capture: ' + $mine.Count } }
$kept = { [IO.File]::Exists($capture) -and -not [IO.File]::Exists($capture + '.refused') }
$told = { param($Recorded) [string](Get-SpecrewAuthorityNotRecordedDisclosure -ProjectRoot $Root -HostKind 'claude' -SessionId $Session -RecordedLines $Recorded) }

Step 'runs' { Say 'runs' $script:SpecrewItemDeferralLookupRunsBeforeSetAside }
Step 'first' {
    # Two captures wait, and the slice is used at the first: only that one ran out. The second was not reached.
    $second = Join-Path $store 'ffffffffffffffff.json'
    [IO.File]::Copy($capture, $second)
    $outcomes = @(Invoke-SpecrewItemDeferralLanding -ProjectRoot $Root -LookupSliceMilliseconds 0)
    Say 'first-outcome' (& $outcomeOf $outcomes)
    Say 'first-second-outcome' (& $outcomeOf $outcomes 'ffffffffffffffff.json')
    Say 'first-rows' (& $rows)
    Say 'first-second-kept' ([IO.File]::Exists($second))
    [IO.File]::Delete($second)
    $notes = [System.Collections.Generic.List[string]]::new()
    $null = & $told $notes
    Say 'first-notes' $notes.Count
}
Step 'skipped' {
    # A run in which the landing leaves the capture for another reason (its message was typed in this very step) does not count.
    $outcomes = @(Invoke-SpecrewItemDeferralLanding -ProjectRoot $Root -LookupSliceMilliseconds 0 -JustCapturedTurnIdentity $turn)
    Say 'skipped-outcome' (& $outcomeOf $outcomes)
    Say 'skipped-rows' (& $rows)
}
Step 'second' {
    $outcomes = @(Invoke-SpecrewItemDeferralLanding -ProjectRoot $Root -LookupSliceMilliseconds 0)
    Say 'second-outcome' (& $outcomeOf $outcomes)
    Say 'second-rows' (& $rows)
    Say 'second-kept' (& $kept)
    Say 'second-told' (& $told $null)
}
Step 'third' {
    $outcomes = @(Invoke-SpecrewItemDeferralLanding -ProjectRoot $Root -LookupSliceMilliseconds 0)
    Say 'third-outcome' ((& $outcomeOf $outcomes) -replace '\|.*$', '')
    Say 'third-rows' (& $rows)
    Say 'third-set-aside' ([IO.File]::Exists($capture + '.refused') -and -not [IO.File]::Exists($capture))
    Say 'third-defer-entries' (& $deferEntries)
    $notes = [System.Collections.Generic.List[string]]::new()
    Say 'third-told' (& $told $notes)
    Say 'third-notes' $notes.Count
    Say 'third-told-again' (& $told $null)
}
Step 'fourth' {
    $outcomes = @(Invoke-SpecrewItemDeferralLanding -ProjectRoot $Root -LookupSliceMilliseconds 0)
    Say 'fourth-outcomes' @($outcomes).Count
    Say 'fourth-rows' (& $rows)
}
'@, $utf8)
    $probeOut = @(& pwsh -NoProfile -NonInteractive -File $probe -Repo $repoRoot -Root $root -Session $conversation.Session 2>&1 | ForEach-Object { [string]$_ })
    $probeSaid = @{}
    foreach ($probeLine in $probeOut) { if ($probeLine -match '^([a-z0-9-]+)=(.*)$') { $probeSaid[[string]$Matches[1]] = [string]$Matches[2] } }
    $said = { param([string]$Key) if ($probeSaid.ContainsKey($Key)) { [string]$probeSaid[$Key] } else { '(not said)' } }
    $errors = @($probeSaid.Keys | Where-Object { $_ -match '-error$' } | Sort-Object | ForEach-Object { $_ + ': ' + $probeSaid[$_] })
    Assert-True ($errors.Count -eq 0) ("$label every step of the probe ran ({0})" -f $(if ($errors.Count) { $errors -join '; ' } else { 'no step failed' }))
    Assert-True ((& $said 'runs') -ceq '3') ("$label the number of runs is one named value of three (it is: {0})" -f (& $said 'runs'))
    Assert-True ((& $said 'first-outcome') -ceq 'pending|the check did not finish in time' -and (& $said 'first-second-outcome') -ceq 'pending|the check did not finish in time' -and (& $said 'first-rows') -ceq 'not-finished' -and (& $said 'first-second-kept') -ceq 'True') ("$label of two waiting captures only the one whose look-up used the slice has a run counted; the one not reached waits with no row (first: {0}; second: {1}; rows: {2}; second kept: {3})" -f (& $said 'first-outcome'), (& $said 'first-second-outcome'), (& $said 'first-rows'), (& $said 'first-second-kept'))
    Assert-True ((& $said 'first-notes') -ceq '2') ("$label both are told, as a note each, that their line is not yet checked (notes: {0})" -f (& $said 'first-notes'))
    Assert-True ((& $said 'skipped-outcome') -ceq 'pending|the message is not recorded yet' -and (& $said 'skipped-rows') -ceq 'not-finished') ("$label a run that leaves the capture for another reason is not counted (outcome|reason: {0}; rows: {1})" -f (& $said 'skipped-outcome'), (& $said 'skipped-rows'))
    Assert-True ((& $said 'second-outcome') -ceq 'pending|the check did not finish in time' -and (& $said 'second-rows') -ceq 'not-finished,not-finished' -and (& $said 'second-kept') -ceq 'True' -and (& $said 'second-told') -ceq '') ("$label after two runs that ran out the capture still waits and nothing more is said (outcome|reason: {0}; rows: {1}; kept: {2}; said: '{3}')" -f (& $said 'second-outcome'), (& $said 'second-rows'), (& $said 'second-kept'), (& $said 'second-told'))
    Assert-True ((& $said 'third-outcome') -ceq 'refused' -and (& $said 'third-rows') -ceq 'not-finished,not-finished,not-finished,refused' -and (& $said 'third-set-aside') -ceq 'True' -and (& $said 'third-defer-entries') -ceq '0') ("$label the third run that ran out sets the capture aside as a refused one is, and nothing is deferred (outcome: {0}; rows: {1}; set aside: {2}; defer entries: {3})" -f (& $said 'third-outcome'), (& $said 'third-rows'), (& $said 'third-set-aside'), (& $said 'third-defer-entries'))
    $setAside = "Specrew could not check your line '" + $line + "' in this long conversation, so nothing was deferred. Nothing you wrote is lost. To defer it, type the line again; if that also fails, start a fresh session in this project (not a resumed one) and type it there."
    Assert-True ((& $said 'third-told') -ceq $setAside) ("$label the human is told in the sentence as ruled (said: {0})" -f (& $said 'third-told'))
    Assert-True ((& $said 'third-notes') -ceq '0' -and (& $said 'third-told-again') -ceq '') ("$label it is an ordinary line, not a note, and it is said once (notes: {0}; said again: '{1}')" -f (& $said 'third-notes'), (& $said 'third-told-again'))
    Assert-True ((& $said 'fourth-outcomes') -ceq '0' -and (& $said 'fourth-rows') -ceq 'not-finished,not-finished,not-finished,refused') ("$label a capture set aside is not tried again (outcomes: {0}; rows: {1})" -f (& $said 'fourth-outcomes'), (& $said 'fourth-rows'))
}
finally {
    Exit-SpecrewPrivateTestHome $privateHome
    foreach ($name in $savedEnvironment.Keys) {
        if ($null -eq $savedEnvironment[$name]) { Remove-Item "Env:$name" -ErrorAction SilentlyContinue } else { [Environment]::SetEnvironmentVariable($name, [string]$savedEnvironment[$name]) }
    }
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($script:Failures.Count -gt 0) {
    Write-Host ("item deferral in real order: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
Write-Host ("item deferral in real order: all {0} assertions pass" -f $script:AssertionCount) -ForegroundColor Green
exit 0
