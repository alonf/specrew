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
