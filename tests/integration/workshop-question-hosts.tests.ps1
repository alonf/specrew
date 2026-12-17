# specrew-test-home: not-a-writer - builds its fixture projects under the system temporary directory, gives the hook a
# Copilot folder of its own there, and reads the repository.
#
# Feature 207 E84b: a workshop answer belongs to the question the human was shown - on hosts that do not always name their
# transcript, and for a message that is delivered twice. Through the real prompt provider. The Claude flow, with the real Stop,
# is in workshop-question-marker.tests.ps1.
#
# Copilot names the transcript when its turn ends and not on a prompt, so it is found from the session id. Where no transcript
# can be read, the answer is still used, and the turn says it could not be checked. Never on Claude.
[CmdletBinding()]
param([string]$ModuleRoot = (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent))
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:failures = 0; $script:checks = 0
function Check([bool]$Condition, [string]$Label) {
    $script:checks++
    if ($Condition) { Write-Host "PASS: $Label" } else { $script:failures++; Write-Host "FAIL: $Label" }
}
$provider = Join-Path $ModuleRoot 'scripts/internal/specrew-handover-provider.ps1'
$storeSource = Join-Path $ModuleRoot 'extensions/specrew-speckit/scripts/workshop-authority-store.ps1'
. (Join-Path $ModuleRoot 'scripts/internal/bootstrap/ConversationCaptureAccessor.ps1')
. $storeSource
. (Join-Path $ModuleRoot 'scripts/internal/specrew-consumer-language.ps1')
$utf8 = [Text.UTF8Encoding]::new($false)
$feature = '001-mail-summary'
$base = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('e84b-hosts-' + [guid]::NewGuid().ToString('N').Substring(0, 10))))
$script:made = 0

function New-Project([string]$Lens = 'architecture-core') {
    $script:made++
    $root = Join-Path $base "p$($script:made)"
    foreach ($d in @('.specrew/handover', '.specrew/runtime', '.specify/extensions/specrew-speckit/scripts', "specs/$feature/workshop")) { [IO.Directory]::CreateDirectory((Join-Path $root $d)) | Out-Null }
    Copy-Item -LiteralPath $storeSource -Destination (Join-Path $root '.specify/extensions/specrew-speckit/scripts/workshop-authority-store.ps1')
    [IO.File]::WriteAllText((Join-Path $root '.specrew/config.yml'), 'version: 1', $utf8)
    [IO.File]::WriteAllText((Join-Path $root "specs/$feature/spec.md"), '# Feature Specification: Mail Summary', $utf8)
    $controller = [ordered]@{
        schema_version = '1.1'; workshop_intake = $true; confirmation_required = $true; human_turn_contract = 'typed-turns-v1'
        agenda_contract = 'complete-coverage-v1'; agenda_status = 'confirmed'; selected = @('architecture-core', 'ui-ux', 'code-implementation')
        agenda = [ordered]@{}; skipped = [ordered]@{}; agenda_confirmation = 'human-confirmed'; agenda_confirmation_scope = 'lens-selection'; agenda_turn_receipt = 'receipt-fixture'; workshop = [ordered]@{}
    }
    [IO.File]::WriteAllText((Join-Path $root "specs/$feature/lens-applicability.json"), ($controller | ConvertTo-Json -Depth 12), $utf8)
    Set-OpenQuestion -Root $root -Lens $Lens
    [IO.File]::WriteAllText((Join-Path $root '.specrew/start-context.json'), ([ordered]@{ schema = 'v2'; session_state = [ordered]@{ active = $true; feature_ref = $feature; boundary_type = 'specify' } } | ConvertTo-Json -Depth 8), $utf8)
    return $root
}
function Set-OpenQuestion([string]$Root, [string]$Lens, [string]$Presentation = 'marker-v1') {
    $question = [ordered]@{ schema = 'v3'; status = 'workshop-active'; scope = 'feature'; feature_ref = $feature; iteration_number = ''; lens = $Lens; phase = 'lens'; agenda_status = 'confirmed'
        question = 'How should we approach it?'; message_hash = ('b' * 64); artifact_path = ''; presentation = $Presentation; presented_record = '' }
    [IO.File]::WriteAllText((Join-Path $Root '.specrew/handover/workshop-question.json'), ($question | ConvertTo-Json -Depth 8), $utf8)
}
function Marked([string]$Lens = 'architecture-core') { return "How should we approach it?`n`nWorkshop question: lens / $Lens`n<!-- SPECREW-WORKSHOP-QUESTION: $feature lens/$Lens -->" }
function Write-Lines([string]$Path, [object[]]$Records) {
    [IO.Directory]::CreateDirectory((Split-Path -Parent $Path)) | Out-Null
    [IO.File]::WriteAllText($Path, ((@($Records | ForEach-Object { $_ | ConvertTo-Json -Depth 8 -Compress }) -join "`n") + "`n"), $utf8)
    return $Path
}
# The records each host writes, in the shape it writes them.
function Copilot-Start([string]$Session) { return [ordered]@{ type = 'session.start'; id = [guid]::NewGuid().ToString(); data = [ordered]@{ sessionId = $Session; version = 1 } } }
function Copilot-Says([string]$Text) { return [ordered]@{ type = 'assistant.message'; id = [guid]::NewGuid().ToString(); data = [ordered]@{ messageId = [guid]::NewGuid().ToString(); content = $Text } } }
function Copilot-Typed([string]$Text) { return [ordered]@{ type = 'user.message'; id = [guid]::NewGuid().ToString(); data = [ordered]@{ content = $Text } } }
function Codex-Item([string]$Role, [string]$Text) { return [ordered]@{ type = 'response_item'; payload = [ordered]@{ type = 'message'; role = $Role; content = @([ordered]@{ type = $(if ($Role -eq 'user') { 'input_text' } else { 'output_text' }); text = $Text }) } } }
function Claude-Says([string]$Text) { return [ordered]@{ type = 'assistant'; uuid = [guid]::NewGuid().ToString(); message = [ordered]@{ role = 'assistant'; content = @([ordered]@{ type = 'text'; text = $Text }) } } }
function Claude-User([string]$Text, [hashtable]$Extra = @{ origin = @{ kind = 'human' }; turnOrigin = 'human'; promptSource = 'typed' }) { $r = [ordered]@{ type = 'user'; uuid = [guid]::NewGuid().ToString(); promptId = [guid]::NewGuid().ToString(); message = [ordered]@{ role = 'user'; content = $Text } }; foreach ($k in $Extra.Keys) { $r[$k] = $Extra[$k] }; return $r }

function Reply([string]$Root, [string]$HostKind, [string]$Text = 'Keep one pipeline with bounded concurrency.', [string]$Session = '', [string]$Transcript = '', [string]$MessageId = '', [hashtable]$Environment = @{}) {
    $arguments = @('-NoProfile', '-File', $provider, '--project-root', $Root, '--host-kind', $HostKind, '--source-event', 'UserPromptSubmit', '--last-user-message', $Text, '--turn-origin', 'typed-user')
    if ($Session) { $arguments += @('--session-id', $Session) }
    if ($Transcript) { $arguments += @('--transcript-path', $Transcript) }
    if ($MessageId) { $arguments += @('--message-identity', 'declared', '--message-id', $MessageId) }
    $psi = [Diagnostics.ProcessStartInfo]::new('pwsh'); foreach ($a in $arguments) { $psi.ArgumentList.Add($a) }
    $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.WorkingDirectory = $Root
    $psi.Environment['COPILOT_HOME'] = $script:copilotHome
    foreach ($k in $Environment.Keys) { $psi.Environment[$k] = $Environment[$k] }
    $p = [Diagnostics.Process]::Start($psi); $out = $p.StandardOutput.ReadToEndAsync(); $err = $p.StandardError.ReadToEndAsync(); $p.WaitForExit()
    return ($out.Result + $err.Result)
}
function Get-Answers([string]$Root, [string]$Lens = 'architecture-core') {
    $p = Join-Path $Root '.specrew/runtime/workshop-authority.jsonl'; if (-not (Test-Path -LiteralPath $p)) { return , @() }
    return , @([IO.File]::ReadAllLines($p) | Where-Object { $_.Trim() } | ForEach-Object { $_ | ConvertFrom-Json } | Where-Object { [string]$_.lens -eq $Lens })
}
function Get-Unchecked([string]$Root) { $a = Get-Answers $Root; if ($a.Count -and $a[-1].PSObject.Properties['question_check']) { return [string]$a[-1].question_check }; return '' }

try {
    [IO.Directory]::CreateDirectory($base) | Out-Null
    $script:copilotHome = Join-Path $base 'copilot'
    $state = Join-Path $script:copilotHome 'session-state'

    Write-Host '--- Copilot: the transcript is found from the session id ---'
    $s = [guid]::NewGuid().ToString(); $null = Write-Lines (Join-Path $state "$s/events.jsonl") @((Copilot-Start $s), (Copilot-Typed 'hello'), (Copilot-Says (Marked)))
    $p = New-Project; $out = Reply $p 'copilot' -Session $s
    Check ((Get-Answers $p).Count -eq 1 -and (Get-Unchecked $p) -eq '' -and $out -notmatch 'could not check') 'HC1: a marked question in the session''s own transcript: accepted, and checked'
    Check ($out -match 'recorded for lens / architecture-core') 'HC1: the turn names the question it was recorded for'

    $s = [guid]::NewGuid().ToString(); $null = Write-Lines (Join-Path $state "$s/events.jsonl") @((Copilot-Start $s), (Copilot-Says 'I read your files. Shall I go on?'))
    $p = New-Project; $out = Reply $p 'copilot' -Text 'yes' -Session $s
    Check ((Get-Answers $p).Count -eq 0) 'WC2: the transcript shows another question, so a record that says "shown" does not pass'
    Set-OpenQuestion $p 'architecture-core' 'transcript-unavailable'; $null = Reply $p 'copilot' -Text 'yes' -Session $s
    Check ((Get-Answers $p).Count -eq 0) 'WC2: nor one that says the transcript was unavailable'

    $s = [guid]::NewGuid().ToString(); $null = Write-Lines (Join-Path $state "$s/events.jsonl") @((Copilot-Start $s), (Copilot-Says (Marked)), (Copilot-Typed 'an earlier message'), (Copilot-Says 'Shall I go on?'), (Copilot-Typed 'yes'))
    $p = New-Project; $null = Reply $p 'copilot' -Text 'yes' -Session $s
    Check ((Get-Answers $p).Count -eq 0) 'HC2: the reply is already the last record: it does not end the search, and the one before it does'
    $s = [guid]::NewGuid().ToString(); $null = Write-Lines (Join-Path $state "$s/events.jsonl") @((Copilot-Start $s), (Copilot-Typed 'an earlier message'), (Copilot-Says (Marked)), (Copilot-Typed 'yes'))
    $p = New-Project; $null = Reply $p 'copilot' -Text 'yes' -Session $s
    Check ((Get-Answers $p).Count -eq 1 -and (Get-Unchecked $p) -eq '') 'HC2: so the question just before it is found, and the answer is accepted and checked'

    Write-Host '--- Copilot: a transcript that is not this session''s is not read ---'
    # Each of these files would refuse the reply if it were read: it shows no marked question.
    $null = Write-Lines (Join-Path $base 'copilot/outside/events.jsonl') @((Copilot-Says 'Not a workshop question.'))
    $p = New-Project; $null = Reply $p 'copilot' -Session '../outside'
    Check ((Get-Unchecked $p) -eq 'transcript-not-found') 'WC1: an id that walks out of the folder is not looked up'
    $null = Write-Lines (Join-Path $state 'named/events.jsonl') @((Copilot-Says 'Not a workshop question.'))
    $p = New-Project; $null = Reply $p 'copilot' -Session 'named'
    Check ((Get-Unchecked $p) -eq 'transcript-not-found') 'WC1: an id of another form is not looked up'
    $s = [guid]::NewGuid().ToString(); $null = New-Item -ItemType $(if ($IsWindows) { 'Junction' } else { 'SymbolicLink' }) -Path (Join-Path $state $s) -Target (Join-Path $base 'copilot/outside')
    $p = New-Project; $null = Reply $p 'copilot' -Session $s
    Check ((Get-Unchecked $p) -eq 'transcript-not-found') 'WC1: a session folder that is a link to another place is not read'
    $s = [guid]::NewGuid().ToString(); $null = Write-Lines (Join-Path $state "$s/events.jsonl") @((Copilot-Start ([guid]::NewGuid().ToString())), (Copilot-Says 'Not a workshop question.'))
    $p = New-Project; $null = Reply $p 'copilot' -Session $s
    Check ((Get-Unchecked $p) -eq 'transcript-not-found') 'WC3: a file that names another session is not read'
    $s = [guid]::NewGuid().ToString(); $userHome = Join-Path $base 'home'; $null = Write-Lines (Join-Path $userHome ".copilot/session-state/$s/events.jsonl") @((Copilot-Start $s), (Copilot-Says (Marked)))
    $p = New-Project; $null = Reply $p 'copilot' -Session $s -Environment @{ COPILOT_HOME = ''; HOME = $userHome; USERPROFILE = $userHome }
    Check ((Get-Answers $p).Count -eq 1 -and (Get-Unchecked $p) -eq '') 'WC4: without COPILOT_HOME, the folder is .copilot in the home folder'

    Write-Host '--- no transcript to read ---'
    $p = New-Project; $out = Reply $p 'copilot' -Session ([guid]::NewGuid().ToString())
    Check ((Get-Answers $p).Count -eq 1 -and $out -match 'could not check that this question was on your screen' -and $out -match 'was not found') 'WB4: the answer is used, and the turn says it could not be checked, and why'
    $found = @(Get-SpecrewBannedConsumerNoun -Text $out); Check ($found.Count -eq 0) ('WB4: no internal noun reaches the human (' + ($found -join ',') + ')')
    $s = [guid]::NewGuid().ToString(); $null = Write-Lines (Join-Path $state "$s/events.jsonl") @((Copilot-Start $s))
    $p = New-Project; $out = Reply $p 'copilot' -Session $s
    Check ((Get-Unchecked $p) -eq 'transcript-no-assistant-message' -and $out -match 'had no message it could read') 'WB3: a transcript with no readable message is its own reason'
    $p = New-Project; Set-OpenQuestion $p 'architecture-core' 'marker-missing'; $null = Reply $p 'copilot' -Session ([guid]::NewGuid().ToString())
    Check ((Get-Answers $p).Count -eq 0) 'WB6: the turn end saw the question without its marker: refused, also when the prompt cannot check'
    $p = New-Project; $out = Reply $p 'claude'
    Check ((Get-Answers $p).Count -eq 0 -and $out -match 'could not read the conversation') 'WB2: on Claude the answer is not used without the transcript'

    # A caller that names no transcript is a caller with none, never one that skips the check.
    $direct = @{ Response = 'Keep one pipeline.'; SourceEvent = 'UserPromptSubmit' }
    $p = New-Project; $null = Write-SpecrewWorkshopAuthorityReceipt -ProjectRoot $p -HostKind 'claude' @direct
    Check ((Get-Answers $p).Count -eq 0) 'WB7: a call that leaves the transcript out is refused on Claude'
    $p = New-Project; $null = Write-SpecrewWorkshopAuthorityReceipt -ProjectRoot $p -HostKind 'codex' @direct
    Check ((Get-Answers $p).Count -eq 1 -and (Get-Unchecked $p) -eq 'transcript-not-found') 'WB7: on another host it is used as an answer that could not be checked'

    Write-Host '--- Codex: strict whenever its transcript can be read ---'
    $file = Write-Lines (Join-Path $base 'codex1.jsonl') @((Codex-Item 'user' 'hello'), (Codex-Item 'assistant' (Marked)))
    $p = New-Project; $null = Reply $p 'codex' -Transcript $file -MessageId 'turn-1'
    Check ((Get-Answers $p).Count -eq 1 -and (Get-Unchecked $p) -eq '') 'HX1: a marked question is accepted, and checked'
    $file = Write-Lines (Join-Path $base 'codex2.jsonl') @((Codex-Item 'assistant' 'Shall I go on?'))
    $p = New-Project; $null = Reply $p 'codex' -Transcript $file -MessageId 'turn-2'
    Check ((Get-Answers $p).Count -eq 0) 'WB5: no marker: refused'
    $file = Write-Lines (Join-Path $base 'codex3.jsonl') @((Codex-Item 'assistant' (Marked 'ui-ux')))
    $p = New-Project; $out = Reply $p 'codex' -Transcript $file -MessageId 'turn-3'
    Check ((Get-Answers $p).Count -eq 0 -and $out -match 'not the one that is open') 'WB5: a marker for another lens: refused, and said'

    Write-Host '--- one typed message answers one question ---'
    # Codex without a transcript: nothing but this rule stands between the second delivery and the next lens.
    $p = New-Project; $null = Reply $p 'codex' -MessageId 'msg-1'; Set-OpenQuestion $p 'ui-ux'; $out = Reply $p 'codex' -MessageId 'msg-1'
    Check ((Get-Answers $p).Count -eq 1 -and (Get-Answers $p 'ui-ux').Count -eq 0) ('W1: the same message is not used for a second lens (' + (Get-Answers $p 'ui-ux').Count + ' recorded)')
    Check ($out -match 'already used for architecture-core') 'W1: the turn says what it was used for'
    Check ($out -match 'To answer ui-ux, send a new message that names it') 'W1: and how to answer the open question'
    $null = Reply $p 'codex' -MessageId 'msg-2'
    Check ((Get-Answers $p 'ui-ux').Count -eq 1) 'W1: the same words in a new message answer the next lens'
    Set-OpenQuestion $p 'code-implementation'; $null = Reply $p 'codex' -Text 'Use the project''s own tools.' -MessageId 'msg-2'
    Check ((Get-Answers $p 'code-implementation').Count -eq 1) 'W1: another message under the same turn id (Codex) is another message'
    $p = New-Project; $null = Reply $p 'codex' -Text 'you decide' -MessageId 'msg-3'; Set-OpenQuestion $p 'ui-ux'; $null = Reply $p 'codex' -Text 'you decide' -MessageId 'msg-3'
    Check ((Get-Answers $p 'ui-ux').Count -eq 0) 'WD2: "you decide" delivered twice delegates one lens'
    $p = New-Project; $null = Reply $p 'codex' -Text 'You decide the remaining lenses.' -MessageId 'msg-4'; Set-OpenQuestion $p 'ui-ux'; $out = Reply $p 'codex' -Text 'You decide the remaining lenses.' -MessageId 'msg-4'
    Check ((Get-Answers $p).Count -eq 1 -and (Get-Answers $p 'ui-ux').Count -eq 1 -and (Get-Answers $p 'code-implementation').Count -eq 1) 'WD1: a delegation of all remaining lenses covers each of them, once'
    Check ($out -notmatch 'already used' -and $out -match 'recorded for lens / ui-ux') 'WD1: delivered again for a lens it covers, it is the same answer, not a message used twice'

    Write-Host '--- what ends the search ---'
    if (Get-Command Find-SpecrewWorkshopShownQuestion -ErrorAction SilentlyContinue) {
        # What Claude writes as a user record without the human typing a message to the agent, as found in real transcripts.
        $hostRecords = [ordered]@{
            'an interrupt'              = (Claude-User '[Request interrupted by user]' @{})
            'a ! command'               = (Claude-User '<bash-input>git status</bash-input>' @{})
            'a ! command''s output'     = (Claude-User '<bash-stdout>clean</bash-stdout><bash-stderr></bash-stderr>' @{ turnOrigin = 'human' })
            'a slash command''s output' = (Claude-User '<local-command-stdout>done</local-command-stdout>' @{})
            'another session''s message' = (Claude-User 'Another Claude session sent a message: hello' @{ origin = @{ kind = 'peer' }; isMeta = $true })
            'a background task''s end'  = (Claude-User '<task-notification>ended</task-notification>' @{ origin = @{ kind = 'task-notification' } })
            'a record that only its origin tells apart' = (Claude-User 'The scheduled check is due.' @{ origin = @{ kind = 'scheduled' } })
            'a compaction summary'      = (Claude-User 'This session is being continued from a previous conversation.' @{ isCompactSummary = $true })
        }
        foreach ($name in $hostRecords.Keys) {
            $file = Write-Lines (Join-Path $base ('t-' + [guid]::NewGuid().ToString('N') + '.jsonl')) @((Claude-Says (Marked)), $hostRecords[$name])
            Check ((Find-SpecrewWorkshopShownQuestion -TranscriptPath $file).status -eq 'marked') "TY1: $name does not end it"
        }
        $file = Write-Lines (Join-Path $base 'typed.jsonl') @((Claude-Says (Marked)), (Claude-User 'one moment'))
        Check ((Find-SpecrewWorkshopShownQuestion -TranscriptPath $file).status -eq 'unmarked') 'TY2: a message the human typed does'
        $file = Write-Lines (Join-Path $base 'quoted.jsonl') @((Claude-Says ((Marked) + "`n`nThat is how a question ends.")))
        Check ((Find-SpecrewWorkshopShownQuestion -TranscriptPath $file).status -eq 'unmarked') 'TY3: a marker that is not the last line asks nothing'
    }
    else { Check $false 'TY1: there is a search' }
}
finally { if (Test-Path -LiteralPath $base) { Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue } }
Write-Host ("workshop-question-hosts: {0} checks, {1} failed" -f $script:checks, $script:failures)
if ($script:failures) { exit 1 }
exit 0
