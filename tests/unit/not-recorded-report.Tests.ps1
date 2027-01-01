# specrew-test-home: not-a-writer - reads the deployer's text; runs the handover provider and a copied dispatcher only (census 2026-11-11, docs/beta5-findings.md B5F-039)
# Feature 203 T006 (FR-026, FR-027; B4F-151): A TYPED APPROVAL THAT RECORDS NOTHING SAYS SO, IN THE SAME TURN, WHERE THE HUMAN READS.
#
# B4F-151: a message whose approval form could not be read recorded nothing and said nothing. The classifier already
# names each reason a standalone phrase records nothing (Resolve-SpecrewTypedAct's Report flag), but the prompt hook read
# that flag nowhere: a stop answer with no review stop waiting, a `defer` with no destination and a phrase no writer
# takes were all dropped without a word. And what was said went to the model only (additionalContext): Claude shows the
# human a hook's `systemMessage`, not its context (research.md R3), and no adapter emitted one.
#
# Now every reason but `already-recorded` and `not-standalone` (which has its own one-line refusal) is reported with its
# own words at the prompt event that saw it; the report checks the store as it speaks and stays silent for a message
# recorded since; and the handover provider marks each human-facing line, which the dispatcher shows as `systemMessage`
# on a host whose binding names that field and turns into the turn end's one stop on a host that has none (FR-027).
#
# Mutations that turn this file red: drop the router's report (cases 1 to 4); drop a reason's own words (cases 1 to 4);
# drop the store check (case 5); report `already-recorded` (case 6); stop marking the visible lines (case 7); drop the
# dispatcher's visible field (case 8); keep the line as context only on a host with no visible field (case 9); block more
# than once for one line (case 9); stop the turn's end for a line that was written, or lose it (cases 9b to 9g); let a line
# that was not written pass without a stop (case 9c); tell a boundary already approved to send it again (case 10); write the old confirmation or
# accept the new one without its turn (case 11); say "the reason you gave" (case 11); throw a launcher refusal (case 12);
# quote the typed phrase in a sentence any other way than in single quotes, or add a sentence the list does not hold (case 13);
# say the not-yet-checked note again at a later hook run (case 13b).
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
. (Join-Path $repoRoot 'extensions\specrew-speckit\scripts\shared-governance.ps1')
Get-ChildItem (Join-Path $repoRoot 'scripts\internal\bootstrap\*.ps1') | ForEach-Object { . $_.FullName }
$provider = Join-Path $repoRoot 'scripts\internal\specrew-handover-provider.ps1'
$dispatcherSource = Join-Path $repoRoot 'extensions\specrew-speckit\scripts\specrew-hook-dispatcher.ps1'
$savedModulePath = $env:SPECREW_MODULE_PATH
$env:SPECREW_MODULE_PATH = $repoRoot
$script:failCount = 0
$script:roots = @()
function Write-Pass { param([string]$Message) Write-Host "PASS: $Message" -ForegroundColor Green }
function Write-Fail { param([string]$Message) Write-Host "FAIL: $Message" -ForegroundColor Red; $script:failCount++ }
function Assert-True { param([bool]$Condition, [string]$Message) if ($Condition) { Write-Pass $Message } else { Write-Fail $Message } }

function New-ReportFixture {
    # A governed project at tasks, nothing pending.
    $root = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ("nrr-{0}" -f [guid]::NewGuid().ToString('N').Substring(0, 10))))
    $script:roots += $root
    $feature = Join-Path $root 'specs\001-feat'
    New-Item -ItemType Directory -Force -Path (Join-Path $root '.specrew\runtime'), (Join-Path $feature 'iterations\001') | Out-Null
    Set-Content -LiteralPath (Join-Path $feature 'spec.md') -Value "# Feature Specification: Feat`n`nBody." -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $root '.gitignore') -Value ".specrew/`n" -Encoding UTF8
    & git -C $root init -q -b main
    & git -C $root config user.email 't@t'
    & git -C $root config user.name 't'
    & git -C $root add -A
    & git -C $root commit -q -m fixture
    $ctx = [ordered]@{
        schema = 'v2'; feature_path = $feature
        session_state = [ordered]@{ active = $true; boundary_type = 'tasks'; feature_ref = '001-feat'; host = 'claude'; iteration_number = '001'; recorded_at = '2026-08-29T00:00:00Z' }
        boundary_enforcement = [ordered]@{ enabled = $true; last_authorized_boundary = 'tasks'; pending_next_boundary = $null; verdict_history = @(); bypass_history = @() }
    }
    [IO.File]::WriteAllText((Join-Path $root '.specrew\start-context.json'), ($ctx | ConvertTo-Json -Depth 12), [Text.UTF8Encoding]::new($false))
    return $root
}
function Send-Prompt {
    # One prompt event, in this process, so a test can make a reader fail. Returns the handover's result.
    param([string]$Root, [string]$Text, [string]$Session = 'nrr-session', [string]$HostKind = 'claude')
    return (Update-SpecrewRollingHandover -ProjectRoot $Root -HostKind $HostKind -Source 'UserPromptSubmit' -LastUserMessage $Text -TurnOrigin 'typed-user' `
            -SessionId $Session -MessageId ('prompt-' + [guid]::NewGuid().ToString('N').Substring(0, 12)) -MessageIdentity 'declared' -NowUtc ([DateTimeOffset]::UtcNow.ToString('o')))
}
function Get-Visible { param($Result) if ($null -ne $Result -and $Result.PSObject.Properties['visible']) { return [string]$Result.visible } return '' }
function Test-Says { param([string]$Line, [string]$Phrase, [string]$Because) return ($Line -match '(?i)not recorded' -and $Line.Contains("'$Phrase'") -and $Line -match $Because) }
function Get-DropRows { param([string]$Root)
    $j = Join-Path $Root '.specrew\runtime\authority-capture-drops.jsonl'
    if (-not (Test-Path -LiteralPath $j)) { return @() }
    return @(Get-Content -LiteralPath $j | ForEach-Object { $_ | ConvertFrom-Json } | Where-Object { [string]$_.event -ceq 'authority-phrase-not-recorded' })
}

$originalForm = ${function:Resolve-SpecrewApprovalForm}
$originalPending = ${function:Get-SpecrewTypedActPendingState}
try {
    Write-Host 'Case 1 (B4F-151): a message whose approval form cannot be read records nothing and says so at its own prompt event'
    $r1 = New-ReportFixture
    ${function:Resolve-SpecrewApprovalForm} = { param([string]$Text, [string]$HostKind) throw 'the form reader failed' }
    try { $o1 = Send-Prompt -Root $r1 -Text 'approved for review round' } finally { ${function:Resolve-SpecrewApprovalForm} = $originalForm }
    $v1 = Get-Visible $o1
    Assert-True (Test-Says $v1 'approved for review round' 'could not read') "the human is told it could not be read (got '$v1')"
    Assert-True (@(Get-DropRows $r1 | Where-Object { [string]$_.reason -ceq 'form-unreadable' }).Count -eq 1) 'and the journal row names the reason'

    Write-Host 'Case 2: a stop answer with no review stop waiting records nothing and says what it looked for'
    $r2 = New-ReportFixture
    $v2 = Get-Visible (Send-Prompt -Root $r2 -Text 'drop finding F1')
    Assert-True (Test-Says $v2 'drop finding F1' 'no review stop is waiting') "it says no review stop waits (got '$v2')"

    Write-Host 'Case 3: `defer finding <id>` with no destination says the form to type'
    $r3 = New-ReportFixture
    ${function:Get-SpecrewTypedActPendingState} = { param([string]$ProjectRoot) [pscustomobject]@{ Crossing = $null; Pause = [pscustomobject]@{ Kind = 'b-dispute-or-defer'; Id = 'run-1' }; WorkshopQuestion = $null; PreBudgetReviewActs = $true } }
    try { $v3 = Get-Visible (Send-Prompt -Root $r3 -Text 'defer finding F1') } finally { ${function:Get-SpecrewTypedActPendingState} = $originalPending }
    Assert-True (Test-Says $v3 'defer finding F1' 'destination' -and $v3.Contains('defer finding F1 to <')) "it names the missing destination and the form (got '$v3')"

    # Feature 203 T008 step (iii) gave every stop line a writer (Write-SpecrewStopAnswerAuthorization), so no stop answer is
    # left that "this version cannot record". What stays: a stop line routed to a stop that has no pause fact to bind to
    # records nothing, and says so - never silence.
    Write-Host 'Case 4: a stop answer whose stop cannot be found to bind it to records nothing and says so, never silence'
    $r4 = New-ReportFixture
    ${function:Get-SpecrewTypedActPendingState} = { param([string]$ProjectRoot) [pscustomobject]@{ Crossing = $null; Pause = [pscustomobject]@{ Kind = 'b-dispute-or-defer'; Id = 'run-1' }; WorkshopQuestion = $null; PreBudgetReviewActs = $true } }
    try { $v4 = Get-Visible (Send-Prompt -Root $r4 -Text 'drop finding F1') } finally { ${function:Get-SpecrewTypedActPendingState} = $originalPending }
    Assert-True (Test-Says $v4 'drop finding F1' 'not recorded') "it says the answer was not recorded (got '$v4')"

    Write-Host 'Case 5: the report checks the store when it speaks: a message recorded since its report is not reported'
    $r5 = New-ReportFixture
    $shape5 = [pscustomobject]@{ Kind = 'review-round-approval'; Retype = 'approved for review round' }
    $null = Write-SpecrewAuthorityNotRecordedReport -ProjectRoot $r5 -Shape $shape5 -EntryKey 'turn-5' -HostKind claude -SessionId 'nrr-session' -Reason 'message-hook-did-not-record'
    $null = Register-SpecrewExhaustedTurn -ProjectRoot $r5 -TurnId 'turn-5' -HostKind claude -SourceEvent 'stop-transcript' -MintedWriters 'round-approval' -ContentHash 'h' -SessionId 'nrr-session' -Identity 'typed-act'
    $d5 = Get-SpecrewAuthorityNotRecordedDisclosure -ProjectRoot $r5 -HostKind claude -SessionId 'nrr-session'
    Assert-True ([string]::IsNullOrWhiteSpace([string]$d5)) "a recorded approval never gets the line (got '$d5')"

    Write-Host 'Case 6: an approval this message already recorded reports nothing'
    $r6 = New-ReportFixture
    $o6a = Send-Prompt -Root $r6 -Text 'approved for allowance reset'
    $o6b = Send-Prompt -Root $r6 -Text 'approved for allowance reset'
    Assert-True ([string]::IsNullOrWhiteSpace((Get-Visible $o6a)) -and [string]::IsNullOrWhiteSpace((Get-Visible $o6b))) "two recorded allowance resets, no line (got '$(Get-Visible $o6a)' / '$(Get-Visible $o6b)')"

    Write-Host 'Case 6b (feature 203 T008): the retired round approval records nothing and says, in this turn, that it changed nothing'
    $r6b = New-ReportFixture
    $v6b = Get-Visible (Send-Prompt -Root $r6b -Text 'approved for review round')
    Assert-True ($v6b.Contains("'approved for review round'") -and $v6b -match 'changed nothing' -and $v6b -match 'no longer need an approval') "it says the phrase changed nothing, and why (got '$v6b')"
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $r6b '.specrew/review/round-approval/pending-round-approval.json'))) 'and records no round approval'

    Write-Host 'Case 7: the provider marks each human-facing line for the visible channel'
    $r7 = New-ReportFixture
    $out7 = (& pwsh -NoProfile -File $provider --project-root $r7 --host-kind claude --session-id 'nrr-session' --source-event UserPromptSubmit --last-user-message 'drop finding F1' `
            --turn-origin typed-user --message-identity declared --message-id 'prompt-7' 2>$null) -join "`n"
    Assert-True ($out7 -match '(?m)^<<<SPECREW-VISIBLE-LINE>>>.*drop finding F1') "a marked line (got '$out7')"

    # The dispatcher, with stub providers, as hook-output-journal runs it.
    function New-DispatcherProject {
        $root = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('nrd-' + [guid]::NewGuid().ToString('N').Substring(0, 8))))
        $script:roots += $root
        $scripts = Join-Path $root '.specify\extensions\specrew-speckit\scripts'
        New-Item -ItemType Directory -Force -Path (Join-Path $root '.specrew\runtime'), $scripts | Out-Null
        Copy-Item -LiteralPath $dispatcherSource -Destination (Join-Path $scripts 'specrew-hook-dispatcher.ps1')
        [IO.File]::WriteAllText((Join-Path $scripts 'stub-inject.ps1'), "if (`$env:NRD_LINE) { Write-Output ('<<<SPECREW-VISIBLE-LINE>>>' + `$env:NRD_LINE) }`nWrite-Output 'context for the model'`nexit 0", [Text.UTF8Encoding]::new($false))
        # Feature 207 iteration 003 T023: the turn end's stub says a note (a line that was written) and a line (one that was not) when asked.
        [IO.File]::WriteAllText((Join-Path $scripts 'stub-quiet.ps1'), "if (`$env:NRD_NOTE) { Write-Output ('<<<SPECREW-VISIBLE-NOTE>>>' + `$env:NRD_NOTE) }`nif (`$env:NRD_STOP_LINE) { Write-Output ('<<<SPECREW-VISIBLE-LINE>>>' + `$env:NRD_STOP_LINE) }`nexit 0", [Text.UTF8Encoding]::new($false))
        $catalog = [ordered]@{ schema_version = '1'; providers = @(
                [ordered]@{ id = 'stub-inject'; kind = 'inject'; events = @('UserPromptSubmit'); order = 40; budget_share = 1.0; command = 'stub-inject.ps1' },
                [ordered]@{ id = 'stub-quiet'; kind = 'inject'; events = @('Stop', 'agentStop'); order = 40; budget_share = 1.0; command = 'stub-quiet.ps1' }) }
        [IO.File]::WriteAllText((Join-Path $root '.specify\extensions\specrew-speckit\refocus-scopes.json'), ($catalog | ConvertTo-Json -Depth 5), [Text.UTF8Encoding]::new($false))
        return $root
    }
    function Invoke-Dispatcher {
        param([string]$Root, [string]$Event, [string]$HostKind, [string]$Payload, [string]$Line = '', [string]$Note = '', [string]$StopLine = '')
        $psi = [Diagnostics.ProcessStartInfo]::new('pwsh')
        foreach ($a in '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $Root '.specify\extensions\specrew-speckit\scripts\specrew-hook-dispatcher.ps1'), '-Event', $Event, '-HostKind', $HostKind) { $psi.ArgumentList.Add($a) }
        $psi.WorkingDirectory = $Root; $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
        $psi.RedirectStandardInput = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
        $psi.Environment['SPECREW_MODULE_PATH'] = $repoRoot
        if ($Line) { $psi.Environment['NRD_LINE'] = $Line } else { $psi.Environment.Remove('NRD_LINE') | Out-Null }
        if ($Note) { $psi.Environment['NRD_NOTE'] = $Note } else { $psi.Environment.Remove('NRD_NOTE') | Out-Null }
        if ($StopLine) { $psi.Environment['NRD_STOP_LINE'] = $StopLine } else { $psi.Environment.Remove('NRD_STOP_LINE') | Out-Null }
        foreach ($var in 'CLAUDE_PROJECT_DIR', 'COPILOT_PROJECT_DIR', 'CURSOR_PROJECT_DIR') { $psi.Environment[$var] = $Root }
        $p = [Diagnostics.Process]::Start($psi)
        $o = $p.StandardOutput.ReadToEndAsync(); $e = $p.StandardError.ReadToEndAsync()
        $p.StandardInput.Write($Payload); $p.StandardInput.Close()
        if (-not $p.WaitForExit(60000)) { $p.Kill($true); throw 'dispatcher timed out' }
        return [string]$o.Result
    }
    $line = "Specrew: your 'drop finding F1' was received but not recorded - no review stop is waiting for it."

    Write-Host 'Case 8: on Claude the marked line is the systemMessage the human sees, and the model still gets it as context'
    $r8 = New-DispatcherProject
    $o8 = Invoke-Dispatcher -Root $r8 -Event 'UserPromptSubmit' -HostKind 'claude' -Line $line -Payload '{"session_id":"nrd-s","prompt":"drop finding F1","prompt_id":"p8","hook_event_name":"UserPromptSubmit"}'
    $j8 = $null; try { $j8 = $o8 | ConvertFrom-Json } catch { $j8 = $null }
    $sys8 = if ($null -ne $j8 -and $j8.PSObject.Properties['systemMessage']) { [string]$j8.systemMessage } else { '' }
    $ctx8 = if ($null -ne $j8 -and $j8.PSObject.Properties['hookSpecificOutput']) { [string]$j8.hookSpecificOutput.additionalContext } else { '' }
    Assert-True ($sys8 -ceq $line) "systemMessage is the line (got '$o8')"
    Assert-True ($ctx8.Contains($line) -and $ctx8.Contains('context for the model') -and -not $ctx8.Contains('<<<SPECREW-VISIBLE-LINE>>>')) "and the context keeps it, without the marker (got '$ctx8')"

    Write-Host 'Case 9: on a host with no visible field the line is the turn end''s stop, once'
    $r9 = New-DispatcherProject
    $o9 = Invoke-Dispatcher -Root $r9 -Event 'UserPromptSubmit' -HostKind 'codex' -Line $line -Payload '{"session_id":"nrd-s","turn_id":"t9","prompt":"drop finding F1","hook_event_name":"UserPromptSubmit","permission_mode":"default","cwd":"x","model":"m","transcript_path":null}'
    Assert-True (-not $o9.Contains('systemMessage') -and $o9.Contains($line)) "the prompt event gives the model the line (got '$o9')"
    $s9a = Invoke-Dispatcher -Root $r9 -Event 'Stop' -HostKind 'codex' -Payload '{"session_id":"nrd-s","turn_id":"t9","hook_event_name":"Stop","stop_hook_active":false,"permission_mode":"default","cwd":"x","model":"m","transcript_path":null,"last_assistant_message":"done"}'
    $s9b = Invoke-Dispatcher -Root $r9 -Event 'Stop' -HostKind 'codex' -Payload '{"session_id":"nrd-s","turn_id":"t10","hook_event_name":"Stop","stop_hook_active":false,"permission_mode":"default","cwd":"x","model":"m","transcript_path":null,"last_assistant_message":"done"}'
    Assert-True ($s9a -match '"decision"\s*:\s*"block"' -and $s9a.Contains('drop finding F1')) "the turn end stops with the line (got '$s9a')"
    Assert-True ($s9b -notmatch '"decision"\s*:\s*"block"') "and only once (got '$s9b')"

    Write-Host 'Case 9a (003 T023): the dispatcher tells the handover provider, at a message, whether the host shows Specrew''s lines to the human'
    # The sentence the prompt step gives the agent for a captured line follows the host, and only the dispatcher holds the
    # host's binding. A stub in the handover provider's place prints the arguments it was given.
    $argsOf = { param([string]$HostKind, [string]$Payload)
        $r = New-DispatcherProject
        $scriptsDir = Join-Path $r '.specify\extensions\specrew-speckit\scripts'
        [IO.File]::WriteAllText((Join-Path $scriptsDir 'stub-args.ps1'), "Write-Output ('ARGS ' + (`$args -join ' '))`nexit 0", [Text.UTF8Encoding]::new($false))
        $only = [ordered]@{ schema_version = '1'; providers = @([ordered]@{ id = 'handover'; kind = 'inject'; events = @('UserPromptSubmit'); order = 40; budget_share = 1.0; command = 'stub-args.ps1' }) }
        [IO.File]::WriteAllText((Join-Path $r '.specify\extensions\specrew-speckit\refocus-scopes.json'), ($only | ConvertTo-Json -Depth 5), [Text.UTF8Encoding]::new($false))
        return (Invoke-Dispatcher -Root $r -Event 'UserPromptSubmit' -HostKind $HostKind -Payload $Payload)
    }
    $a9claude = & $argsOf 'claude' '{"session_id":"nrd-s","prompt":"carry on","prompt_id":"p9a","hook_event_name":"UserPromptSubmit"}'
    $a9codex = & $argsOf 'codex' '{"session_id":"nrd-s","turn_id":"t9a","prompt":"carry on","hook_event_name":"UserPromptSubmit","permission_mode":"default","cwd":"x","model":"m","transcript_path":null}'
    Assert-True ($a9claude -match 'ARGS .*--human-line shown') "on Claude, whose binding names a field shown to the human: shown (got '$a9claude')"
    Assert-True ($a9codex -match 'ARGS .*--human-line carried') "on Codex, whose binding names none: carried (got '$a9codex')"

    Write-Host 'Case 9a2 (003 T023): the sentence for a captured line says nothing about the host that is not so'
    $fact9 = [pscustomobject]@{ fact_type = 'item-deferral'; verdict_text = 'defer task T002 to beta45' }
    $waiting9 = @([pscustomobject]@{ fact = 'a.json'; outcome = 'pending'; reason = 'the message is not recorded yet' })
    $say9 = { param([string]$HumanLine, $Outcomes = $waiting9, $Fact = $fact9)
        try { return [string](Get-SpecrewTypedLineCapturedSentence -Fact $Fact -LandingOutcomes $Outcomes -HumanLine $HumanLine) } catch { return 'THREW: ' + $_.Exception.Message } }
    $shown9 = & $say9 'shown'; $carried9 = & $say9 'carried'; $unknown9 = & $say9 ''
    Assert-True ($shown9 -match 'was captured' -and $shown9 -match 'tells the human the outcome itself' -and $shown9 -notmatch 'given to you') "shown: Specrew tells the human itself (got '$shown9')"
    Assert-True ($carried9 -match 'was captured' -and $carried9 -match 'given to you' -and $carried9 -match 'Tell the human then' -and $carried9 -notmatch 'tells the human the outcome itself') "carried: the outcome is given to the agent, who tells the human (got '$carried9')"
    Assert-True ($unknown9 -match 'was captured' -and $unknown9 -notmatch 'tells the human the outcome itself' -and $unknown9 -notmatch 'given to you') "not told which: neither is claimed (got '$unknown9')"
    Assert-True (@($shown9, $carried9, $unknown9 | Where-Object { $_ -match 'do not need to look for it' -and $_ -match 'check the store' -and $_ -match 'at the end of this turn' }).Count -eq 3) 'all three say when the line is written and that there is nothing to look for'
    Assert-True ((& $say9 'shown' @([pscustomobject]@{ fact = 'a.json'; outcome = 'landed'; reason = '' })) -ceq '') 'a line the same prompt step already landed gets no such sentence: its own line speaks'
    Assert-True ((& $say9 'shown' $waiting9 ([pscustomobject]@{ fact_type = 'review-stop-answer'; answer = 'fix'; verdict_text = 'fix finding F1' })) -ceq '') 'a fix line for a finding gets none'
    $drop9 = & $say9 'carried' @() ([pscustomobject]@{ fact_type = 'review-stop-answer'; answer = 'drop'; verdict_text = 'drop finding F1' })
    Assert-True ($drop9 -match "'drop finding F1' was captured" -and $drop9 -match 'when the review command next runs' -and $drop9 -match 'do not need to look for it') "a drop line for a finding gets it, with its own time (got '$drop9')"

    # Feature 207 iteration 003 T023 (FR-102). On the published 0.40.0-beta45 every line for the human, the good news with the
    # bad, became the turn end's stop on a host with no visible field: the agent was stopped to repeat "your line is recorded".
    # READ THIS BEFORE TRUSTING A GREEN RUN ON AN OLDER TREE: before this fix the "turn end is not stopped" assertions of
    # cases 9b and 9d pass, because that tree does not know the note marker and treats the line as plain text. What shows
    # the old behaviour is tests/unit/item-deferral-real-order.tests.ps1 (there the recorded line carries the marker that
    # stops) together with case 9 above (that marker stops the turn end).
    $note = "Specrew: your 'defer task T002 to beta45' is recorded: task T002 of iteration 003 is deferred to beta45, by decision D-1 in .squad/decisions.md."
    $codexStop = { param([string]$Turn) '{"session_id":"nrd-s","turn_id":"' + $Turn + '","hook_event_name":"Stop","stop_hook_active":false,"permission_mode":"default","cwd":"x","model":"m","transcript_path":null,"last_assistant_message":"done"}' }
    $codexPrompt = { param([string]$Turn) '{"session_id":"nrd-s","turn_id":"' + $Turn + '","prompt":"carry on","hook_event_name":"UserPromptSubmit","permission_mode":"default","cwd":"x","model":"m","transcript_path":null}' }

    Write-Host 'Case 9b (003 T023): on a host with no visible field a line that was written does not stop the turn''s end; the next message carries it, once'
    $r9b = New-DispatcherProject
    $s9b1 = Invoke-Dispatcher -Root $r9b -Event 'Stop' -HostKind 'codex' -Note $note -Payload (& $codexStop 'n1')
    Assert-True ($s9b1 -notmatch '"decision"\s*:\s*"block"' -and -not $s9b1.Contains('cannot show it to them directly')) "the turn end is not stopped for a line that was written (got '$s9b1')"
    Assert-True (-not $s9b1.Contains('<<<SPECREW-VISIBLE-NOTE>>>')) "and the marker reaches nobody (got '$s9b1')"
    $p9b1 = Invoke-Dispatcher -Root $r9b -Event 'UserPromptSubmit' -HostKind 'codex' -Payload (& $codexPrompt 'n2')
    Assert-True ($p9b1.Contains("your 'defer task T002 to beta45' is recorded") -and -not $p9b1.Contains('<<<SPECREW-VISIBLE-NOTE>>>')) "the next message's context carries the line, without the marker (got '$p9b1')"
    Assert-True ($p9b1.Contains('Tell them in your reply')) "and asks the agent to tell the human, since this host cannot (got '$p9b1')"
    $p9b2 = Invoke-Dispatcher -Root $r9b -Event 'UserPromptSubmit' -HostKind 'codex' -Payload (& $codexPrompt 'n3')
    Assert-True (-not $p9b2.Contains('is recorded')) "and only once (got '$p9b2')"
    $s9b2 = Invoke-Dispatcher -Root $r9b -Event 'Stop' -HostKind 'codex' -Payload (& $codexStop 'n3')
    Assert-True ($s9b2 -notmatch '"decision"\s*:\s*"block"') "and no later turn end is stopped for it (got '$s9b2')"

    Write-Host 'Case 9g (003 T023): a line that was written is not lost when the next message comes in a new session of that host'
    $r9g = New-DispatcherProject
    $null = Invoke-Dispatcher -Root $r9g -Event 'Stop' -HostKind 'codex' -Note $note -Payload (& $codexStop 'g1')
    $p9g1 = Invoke-Dispatcher -Root $r9g -Event 'UserPromptSubmit' -HostKind 'codex' -Payload ((& $codexPrompt 'g2') -replace '"session_id":"nrd-s"', '"session_id":"nrd-new-session"')
    Assert-True ($p9g1.Contains("your 'defer task T002 to beta45' is recorded")) "the new session's first message carries it (got '$p9g1')"
    $p9g2 = Invoke-Dispatcher -Root $r9g -Event 'UserPromptSubmit' -HostKind 'codex' -Payload (& $codexPrompt 'g3')
    Assert-True (-not $p9g2.Contains('is recorded')) "and the old session does not get it a second time (got '$p9g2')"
    $p9g3 = Invoke-Dispatcher -Root $r9g -Event 'UserPromptSubmit' -HostKind 'claude' -Payload '{"session_id":"nrd-s","prompt":"carry on","prompt_id":"p9g","hook_event_name":"UserPromptSubmit"}'
    $r9g2 = New-DispatcherProject
    $null = Invoke-Dispatcher -Root $r9g2 -Event 'Stop' -HostKind 'codex' -Note $note -Payload (& $codexStop 'g4')
    $p9g4 = Invoke-Dispatcher -Root $r9g2 -Event 'UserPromptSubmit' -HostKind 'claude' -Payload '{"session_id":"nrd-s","prompt":"carry on","prompt_id":"p9g4","hook_event_name":"UserPromptSubmit"}'
    Assert-True (-not $p9g3.Contains('is recorded') -and -not $p9g4.Contains('is recorded')) "another host's message never takes it (got '$p9g4')"

    Write-Host 'Case 9c (003 T023): a line that was not written still stops the turn''s end, alone or beside one that was written'
    $refused = "Specrew: your 'defer task T009 to beta45' was not recorded - Specrew could not confirm the line, so nothing was deferred."
    $r9c = New-DispatcherProject
    $s9c1 = Invoke-Dispatcher -Root $r9c -Event 'Stop' -HostKind 'codex' -StopLine $refused -Payload (& $codexStop 'c1')
    Assert-True ($s9c1 -match '"decision"\s*:\s*"block"' -and $s9c1.Contains('defer task T009 to beta45') -and $s9c1.Contains('cannot show it to them directly')) "a line that was not written stops the turn end (got '$s9c1')"
    $r9c2 = New-DispatcherProject
    $s9c2 = Invoke-Dispatcher -Root $r9c2 -Event 'Stop' -HostKind 'codex' -StopLine $refused -Note $note -Payload (& $codexStop 'c2')
    $reason9c2 = ''; try { $reason9c2 = [string](($s9c2 | ConvertFrom-Json).reason) } catch { $reason9c2 = '' }
    Assert-True ($s9c2 -match '"decision"\s*:\s*"block"' -and $reason9c2.Contains('defer task T009 to beta45')) "beside a line that was written, the one that was not still stops the turn end (got '$s9c2')"
    Assert-True ($reason9c2.Length -gt 0 -and -not $reason9c2.Contains('defer task T002 to beta45')) "and the agent is not told to repeat the line that was written (reason: '$reason9c2')"
    $p9c2 = Invoke-Dispatcher -Root $r9c2 -Event 'UserPromptSubmit' -HostKind 'codex' -Payload (& $codexPrompt 'c3')
    Assert-True ($p9c2.Contains("your 'defer task T002 to beta45' is recorded")) "which the next message's context carries (got '$p9c2')"

    Write-Host 'Case 9d (003 T023): a line that was written, said at a message, is context there and owes the turn end nothing'
    $r9d = New-DispatcherProject
    [IO.File]::WriteAllText((Join-Path $r9d '.specify\extensions\specrew-speckit\scripts\stub-inject.ps1'), "if (`$env:NRD_NOTE) { Write-Output ('<<<SPECREW-VISIBLE-NOTE>>>' + `$env:NRD_NOTE) }`nWrite-Output 'context for the model'`nexit 0", [Text.UTF8Encoding]::new($false))
    $p9d = Invoke-Dispatcher -Root $r9d -Event 'UserPromptSubmit' -HostKind 'codex' -Note $note -Payload (& $codexPrompt 'd1')
    Assert-True ($p9d.Contains("your 'defer task T002 to beta45' is recorded") -and -not $p9d.Contains('<<<SPECREW-VISIBLE-NOTE>>>')) "the message's context carries the line, without the marker (got '$p9d')"
    $s9d = Invoke-Dispatcher -Root $r9d -Event 'Stop' -HostKind 'codex' -Payload (& $codexStop 'd1')
    Assert-True ($s9d -notmatch '"decision"\s*:\s*"block"') "and the turn end is not stopped for it (got '$s9d')"

    Write-Host 'Case 9e (003 T023): on Claude a line that was written is the systemMessage at the turn end, with no stop'
    $r9e = New-DispatcherProject
    $s9e = Invoke-Dispatcher -Root $r9e -Event 'Stop' -HostKind 'claude' -Note $note -Payload '{"session_id":"nrd-s","hook_event_name":"Stop","stop_hook_active":false}'
    $j9e = $null; try { $j9e = $s9e | ConvertFrom-Json } catch { $j9e = $null }
    $sys9e = if ($null -ne $j9e -and $j9e.PSObject.Properties['systemMessage']) { [string]$j9e.systemMessage } else { '' }
    Assert-True ($sys9e -ceq $note) "systemMessage is the line, word for word (got '$s9e')"
    Assert-True ($null -ne $j9e -and -not $j9e.PSObject.Properties['decision']) "and the turn end is not stopped (got '$s9e')"

    Write-Host 'Case 9f (003 T023): the store names which of its lines report something written'
    $r9f = New-ReportFixture
    $null = Write-SpecrewAuthorityNotRecordedReport -ProjectRoot $r9f -Shape ([pscustomobject]@{ Kind = 'item-deferral'; Retype = 'defer task T002 to beta45' }) -EntryKey 'item-deferral:a.json' -HostKind claude -SessionId 'nrr-session' `
        -Reason 'item-deferral-recorded' -Typed 'defer task T002 to beta45' -Detail 'task T002 of iteration 003 is deferred to beta45, by decision D-1 in .squad/decisions.md.'
    $null = Write-SpecrewAuthorityNotRecordedReport -ProjectRoot $r9f -Shape ([pscustomobject]@{ Kind = 'item-deferral'; Retype = 'defer task T009 to beta45' }) -EntryKey 'item-deferral:b.json' -HostKind claude -SessionId 'nrr-session' `
        -Reason 'item-deferral-refused' -Typed 'defer task T009 to beta45' -Detail 'Specrew could not confirm the line (x), so nothing was deferred.'
    $written9f = [System.Collections.Generic.List[string]]::new()
    $d9f = ''
    try { $d9f = [string](Get-SpecrewAuthorityNotRecordedDisclosure -ProjectRoot $r9f -HostKind claude -SessionId 'nrr-session' -RecordedLines $written9f) } catch { $d9f = 'THREW: ' + $_.Exception.Message }
    Assert-True ($d9f.Contains("your 'defer task T002 to beta45' is recorded") -and $d9f.Contains("your 'defer task T009 to beta45' was not recorded")) "both lines are said (got '$d9f')"
    Assert-True ($written9f.Count -eq 1 -and $written9f[0].Contains("'defer task T002 to beta45' is recorded")) ("and only the recorded one is named as written (named: {0})" -f ($written9f -join ' / '))

    Write-Host 'Case 9h (003 T023): on Claude a line that was not written and first arises at the turn end is shown and stops it once'
    $claudeStop = { param([bool]$Continuing) '{"session_id":"nrd-s","hook_event_name":"Stop","stop_hook_active":' + $(if ($Continuing) { 'true' } else { 'false' }) + '}' }
    $refused9h = "Specrew: your 'defer task T009 to beta45' was not recorded - task T009 is done, so there is nothing to defer."
    $r9h = New-DispatcherProject
    $s9h = Invoke-Dispatcher -Root $r9h -Event 'Stop' -HostKind 'claude' -StopLine $refused9h -Payload (& $claudeStop $false)
    $j9h = $null; try { $j9h = $s9h | ConvertFrom-Json } catch { $j9h = $null }
    $reason9h = if ($null -ne $j9h -and $j9h.PSObject.Properties['reason']) { [string]$j9h.reason } else { '' }
    Assert-True ($null -ne $j9h -and $j9h.PSObject.Properties['decision'] -and [string]$j9h.decision -ceq 'block') "the turn end is stopped (got '$s9h')"
    Assert-True ($reason9h.Contains($refused9h) -and $reason9h.Contains('this host has shown it to them') -and $reason9h.Contains('It recorded nothing') -and -not $reason9h.Contains('cannot show it to them directly')) "the stop gives the agent the line and claims nothing false about the host (reason: '$reason9h')"
    Assert-True ($null -ne $j9h -and $j9h.PSObject.Properties['systemMessage'] -and [string]$j9h.systemMessage -ceq $refused9h) "and the human is shown the line in the same output (got '$s9h')"
    $s9h2 = Invoke-Dispatcher -Root $r9h -Event 'Stop' -HostKind 'claude' -Payload (& $claudeStop $true)
    Assert-True ($s9h2 -notmatch '"decision"\s*:\s*"block"' -and -not $s9h2.Contains('was not recorded')) "once: the turn end that follows the stop is not stopped again (got '$s9h2')"

    Write-Host 'Case 9i (003 T023): on Claude a line said at a message owes the turn end nothing; one that arises while the turn end already continues is kept for the next'
    $r9i = New-DispatcherProject
    $p9i = Invoke-Dispatcher -Root $r9i -Event 'UserPromptSubmit' -HostKind 'claude' -Line $refused9h -Payload '{"session_id":"nrd-s","prompt":"defer task T009 to beta45","prompt_id":"p9i","hook_event_name":"UserPromptSubmit"}'
    Assert-True ($p9i.Contains('systemMessage') -and $p9i.Contains('additionalContext')) "at the message the line is in the field and in the model's context (got '$p9i')"
    $s9i = Invoke-Dispatcher -Root $r9i -Event 'Stop' -HostKind 'claude' -Payload (& $claudeStop $false)
    Assert-True ($s9i -notmatch '"decision"\s*:\s*"block"') "so that turn's end is not stopped for it (got '$s9i')"
    $r9i2 = New-DispatcherProject
    $s9i2 = Invoke-Dispatcher -Root $r9i2 -Event 'Stop' -HostKind 'claude' -StopLine $refused9h -Payload (& $claudeStop $true)
    Assert-True ($s9i2 -notmatch '"decision"\s*:\s*"block"' -and $s9i2.Contains('systemMessage') -and $s9i2.Contains('was not recorded')) "a turn end that already continues from a stop is not stopped again; the human is shown the line (got '$s9i2')"
    $s9i3 = Invoke-Dispatcher -Root $r9i2 -Event 'Stop' -HostKind 'claude' -Payload (& $claudeStop $false)
    Assert-True ($s9i3 -match '"decision"\s*:\s*"block"' -and $s9i3.Contains('was not recorded') -and $s9i3.Contains('this host has shown it to them')) "and the next turn end gives it to the agent (got '$s9i3')"
    $s9i4 = Invoke-Dispatcher -Root $r9i2 -Event 'Stop' -HostKind 'claude' -Payload (& $claudeStop $false)
    Assert-True ($s9i4 -notmatch '"decision"\s*:\s*"block"') "once (got '$s9i4')"

    Write-Host 'Case 10 (DRIFT-039 a): a phrase for the boundary already approved is told so, never to send it again later'
    $r10 = New-ReportFixture
    $v10 = Get-Visible (Send-Prompt -Root $r10 -Text 'approved for tasks')
    Assert-True ($v10 -match 'already approved' -and $v10 -notmatch '(?i)send the phrase again|when the .* crossing is presented') "already approved, nothing needed (got '$v10')"

    Write-Host 'Case 11 (DRIFT-039 b, DRIFT-041 c): a design decision names its evidence, and the rationale is not called the human''s'
    $store = Join-Path $repoRoot 'extensions\specrew-speckit\scripts\design-decision-store.ps1'
    . $store
    $base = [ordered]@{ question = 'q'; options = @([pscustomobject]@{ id = '1'; summary = 'a' }, [pscustomobject]@{ id = '2'; summary = 'b' }); chosen = '1'; rationale = 'r'
        confirmation_scope = 'design-decision'; human_turn = 'design decision: option 1'; recorded_at = '2026-11-07T00:00:00Z' }
    function New-Decision { param([hashtable]$Extra) $h = [ordered]@{}; foreach ($k in $base.Keys) { $h[$k] = $base[$k] }; foreach ($k in $Extra.Keys) { $h[$k] = $Extra[$k] }; return [pscustomobject]$h }
    $verified = New-Decision @{ confirmation = 'typed-turn-verified'; turn_identity = 'turn-1' }
    $unverified = New-Decision @{ confirmation = 'typed-turn-verified' }
    $legacy = New-Decision @{ confirmation = 'crew-declared-human-reply' }
    Assert-True ([bool](Test-SpecrewDesignDecisionRecord -Record $verified).valid -and -not [bool](Test-SpecrewDesignDecisionRecord -Record $unverified).valid) 'typed-turn-verified is valid only with the turn it rests on'
    Assert-True ([bool](Test-SpecrewDesignDecisionRecord -Record $legacy).valid) 'a record written before T004 stays valid'
    $writer = Get-Content -LiteralPath (Join-Path $repoRoot 'extensions\specrew-speckit\scripts\record-design-decision.ps1') -Raw
    Assert-True ($writer -notmatch 'reason you gave' -and $writer -match 'confirmation\s*=\s*\$script:SpecrewDesignDecisionConfirmation') 'the writer records the new value and never calls the rationale the human''s'

    Write-Host 'Case 12 (DRIFT-018): the launcher''s refusals are plain text, not a thrown error'
    $deploy = Get-Content -LiteralPath (Join-Path $repoRoot 'scripts\internal\deploy-refocus-hooks.ps1') -Raw
    $pinText = [regex]::Match($deploy, '(?s)function Get-LiveEnginePinLauncherText \{.*?\n\}').Value
    $launcher = [regex]::Match($deploy, '(?s)function Install-ProjectHookLauncher \{.*?\n\}').Value
    Assert-True ($pinText -match '__REFUSAL__' -and $pinText -notmatch 'throw ''__' -and $pinText -match '\[Console\]::Error\.WriteLine\(''__REFUSAL__''\); exit 1') 'the pin refusals write plain text and exit 1'
    Assert-True ($launcher -match 'could not find its hook dispatcher' -and $launcher -notmatch 'throw "Specrew dispatcher not found') 'the project launcher''s missing-dispatcher refusal too'

    Write-Host 'Case 13 (003 T028, DRIFT-024): every sentence of the not-recorded journal is one the dispatcher takes as delivered'
    # The store marks a line as said when it composes it. The dispatcher then decides whether the line reached the human by
    # looking, in what it delivered, for the typed phrase in single quotes; a line it does not find is put back and said again
    # at the next message and the next turn end. A sentence that quotes the phrase any other way is therefore said for ever.
    # A census: the list below is held against the store's own function, so a sentence added there is held by this case too.
    $storeAst13 = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $repoRoot 'scripts\internal\bootstrap\HumanAuthorityStore.ps1'), [ref]$null, [ref]$null)
    $disclosure13 = @($storeAst13.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq 'Get-SpecrewAuthorityNotRecordedDisclosure' }, $true))[0]
    $chain13 = @($disclosure13.FindAll({ param($n) $n -is [System.Management.Automation.Language.IfStatementAst] }, $true) | Sort-Object { $_.Clauses.Count } -Descending)[0]
    $branches13 = $chain13.Clauses.Count + $(if ($null -ne $chain13.ElseClause) { 1 } else { 0 })
    $named13 = @($chain13.FindAll({ param($n) $n -is [System.Management.Automation.Language.BinaryExpressionAst] -and $n.Operator -eq 'Ceq' -and $n.Left.Extent.Text -match '(?i)(\$reason|\$row\.reason)$' -and $n.Right -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true) |
            ForEach-Object { [string]$_.Right.Value } | Sort-Object -Unique)
    $dispatcherAst13 = [System.Management.Automation.Language.Parser]::ParseFile($dispatcherSource, [ref]$null, [ref]$null)
    foreach ($fn13 in $dispatcherAst13.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -in @('Restore-DispatcherUndeliveredNotRecordedLine', 'ConvertTo-DispatcherInstant', 'Write-DispatcherWarn') }, $true)) {
        . ([scriptblock]::Create($fn13.Extent.Text))
    }
    $script:Banner = '[nrr]'
    $item13 = 'defer task T002 to beta45'
    $sentences13 = @(
        @{ Kind = 'item-deferral'; Reason = 'item-deferral-not-yet-checked'; Retype = $item13; Typed = $item13; Detail = '' }
        @{ Kind = 'item-deferral'; Reason = 'item-deferral-recorded'; Retype = 'defer task T003 to beta45'; Typed = 'defer task T003 to beta45'; Detail = 'task T003 of iteration 003 is deferred to beta45, by decision D-1 in .squad/decisions.md.' }
        @{ Kind = 'item-deferral'; Reason = 'missing-destination'; Retype = 'defer task T004 to <destination>'; Typed = 'defer task T004'; Detail = '' }
        @{ Kind = 'item-deferral'; Reason = 'item-deferral-refused'; Retype = 'defer task T005 to beta45'; Typed = 'defer task T005 to beta45'; Detail = 'Specrew could not confirm the line (x), so nothing was deferred.' }
        @{ Kind = 'item-deferral'; Reason = 'item-deferral-set-aside'; Retype = 'defer task T006 to beta45'; Typed = 'defer task T006 to beta45'; Detail = 'the check did not finish in 3 hook runs' }
        @{ Kind = 'stop-answer'; Reason = 'form-unreadable'; Retype = 'approved for plan'; Typed = 'approved for plan'; Detail = '' }
        @{ Kind = 'stop-answer'; Reason = 'no-stop-waiting'; Retype = 'stop the review here'; Typed = 'stop the review here'; Detail = '' }
        @{ Kind = 'allowance-reset'; Reason = 'no-pending-crossing'; Retype = 'approved for allowance reset'; Typed = 'approved for allowance reset'; Detail = '' }
        @{ Kind = 'stop-answer'; Reason = 'retired-act'; Retype = 'abandon this review campaign'; Typed = 'abandon this review campaign'; Detail = '' }
        @{ Kind = 'stop-answer'; Reason = 'retired-act'; Retype = 'approved for review round'; Typed = 'approved for review round'; Detail = '' }
        @{ Kind = 'stop-answer'; Reason = 'missing-destination'; Retype = 'defer finding finding-1 to <destination>'; Typed = 'defer finding finding-1'; Detail = '' }
        @{ Kind = 'stop-answer'; Reason = 'no-writer'; Retype = 'accept the residual risk'; Typed = 'accept the residual risk'; Detail = '' }
        @{ Kind = 'stop-answer'; Reason = 'no-identity'; Retype = 'approved for tasks'; Typed = 'approved for tasks'; Detail = '' }
        @{ Kind = 'stop-answer'; Reason = 'not-saved'; Retype = 'approved for review-signoff'; Typed = ''; Detail = '' }
        @{ Kind = 'stop-answer'; Reason = 'not-taken'; Retype = 'approved for retro'; Typed = ''; Detail = '' }
        @{ Kind = 'stop-answer'; Reason = 'origin-unconfirmed'; Retype = 'approved for before-implement'; Typed = ''; Detail = '' }
        @{ Kind = 'stop-answer'; Reason = 'message-hook-did-not-record'; Retype = 'approved for iteration-closeout'; Typed = ''; Detail = '' }
    )
    $listed13 = @($sentences13 | ForEach-Object { [string]$_.Reason } | Sort-Object -Unique)
    $unlisted13 = @($named13 | Where-Object { $_ -cnotin $listed13 })
    Assert-True ($named13.Count -ge 12 -and $unlisted13.Count -eq 0) ("every reason the store's function names has a sentence in the list (named: {0}; not listed: {1})" -f $named13.Count, $(if ($unlisted13.Count) { $unlisted13 -join ', ' } else { 'none' }))
    Assert-True ($branches13 -eq $sentences13.Count) ("the list has one sentence for each branch of the store's function (branches: {0}; listed: {1})" -f $branches13, $sentences13.Count)
    $r13 = New-ReportFixture
    $journal13 = Join-Path $r13 '.specrew\runtime\authority-capture-drops.jsonl'
    $base13 = [DateTimeOffset]::UtcNow.AddMinutes(-10)
    for ($i13 = 0; $i13 -lt $sentences13.Count; $i13++) {
        $s13 = $sentences13[$i13]
        $null = Write-SpecrewAuthorityNotRecordedReport -ProjectRoot $r13 -Shape ([pscustomobject]@{ Kind = [string]$s13.Kind; Retype = [string]$s13.Retype }) -EntryKey ('census-{0:d2}' -f $i13) -HostKind claude -SessionId 'nrr-census' `
            -Reason ([string]$s13.Reason) -Typed ([string]$s13.Typed) -Detail ([string]$s13.Detail) -NowUtc $base13.ToString('o') 2>$null
    }
    $said13 = ''
    try { $said13 = [string](Get-SpecrewAuthorityNotRecordedDisclosure -ProjectRoot $r13 -HostKind claude -SessionId 'nrr-census' -NowUtc $base13.AddSeconds(2).ToString('o')) } catch { $said13 = 'THREW: ' + $_.Exception.Message }
    $lines13 = @($said13 -split "`n" | Where-Object { $_.Trim() })
    Assert-True ($lines13.Count -eq $sentences13.Count -and @($lines13 | Sort-Object -Unique).Count -eq $sentences13.Count) ("each is said, in words of its own (lines: {0} of {1}; different: {2})" -f $lines13.Count, $sentences13.Count, @($lines13 | Sort-Object -Unique).Count)
    $script:DispatcherStartedUtc = $base13.AddSeconds(1)
    $script:DispatcherNotRecordedReconciled = $false
    $script:DispatcherOutputWithheldThisFire = $false
    Restore-DispatcherUndeliveredNotRecordedLine -ProjectRoot $r13 -SessionId 'nrr-census' -DeliveredPayload $said13 2>$null
    $putBack13 = @([IO.File]::ReadAllLines($journal13) | Where-Object { $_ -match 'not-recorded-undelivered' } | ForEach-Object { [string]($_ | ConvertFrom-Json).entry_key } | Sort-Object)
    $putBackWhat13 = @($putBack13 | ForEach-Object { $n13 = [int]($_ -replace '^census-', ''); '{0}/{1}' -f [string]$sentences13[$n13].Kind, [string]$sentences13[$n13].Reason })
    Assert-True ($putBack13.Count -eq 0) ("delivered as composed, none is taken for undelivered and put back (put back: {0})" -f $(if ($putBack13.Count) { $putBackWhat13 -join ', ' } else { 'none' }))
    $script:DispatcherStartedUtc = $base13.AddSeconds(1)
    $script:DispatcherNotRecordedReconciled = $false
    $r13w = New-ReportFixture
    $journal13w = Join-Path $r13w '.specrew\runtime\authority-capture-drops.jsonl'
    foreach ($s13 in $sentences13) {
        $null = Write-SpecrewAuthorityNotRecordedReport -ProjectRoot $r13w -Shape ([pscustomobject]@{ Kind = [string]$s13.Kind; Retype = [string]$s13.Retype }) -EntryKey ('withheld-' + [string]$s13.Reason + '-' + [string]$s13.Retype) -HostKind claude -SessionId 'nrr-census' `
            -Reason ([string]$s13.Reason) -Typed ([string]$s13.Typed) -Detail ([string]$s13.Detail) -NowUtc $base13.ToString('o') 2>$null
    }
    $null = Get-SpecrewAuthorityNotRecordedDisclosure -ProjectRoot $r13w -HostKind claude -SessionId 'nrr-census' -NowUtc $base13.AddSeconds(2).ToString('o')
    Restore-DispatcherUndeliveredNotRecordedLine -ProjectRoot $r13w -SessionId 'nrr-census' -DeliveredPayload '' 2>$null
    $putBack13w = @([IO.File]::ReadAllLines($journal13w) | Where-Object { $_ -match 'not-recorded-undelivered' })
    Assert-True ($putBack13w.Count -eq $sentences13.Count) ("and the same test does put every one of them back when nothing was delivered (put back: {0} of {1})" -f $putBack13w.Count, $sentences13.Count)

    Write-Host 'Case 13b (003 T028, DRIFT-024): the not-yet-checked note is said once across a turn end, the next message and the next turn end'
    $r13b = New-ReportFixture
    $null = Write-SpecrewAuthorityNotRecordedReport -ProjectRoot $r13b -Shape ([pscustomobject]@{ Kind = 'item-deferral'; Retype = $item13 }) -EntryKey 'item-deferral-waiting:a.json' -HostKind claude -SessionId 'nrr-census' `
        -Reason 'item-deferral-not-yet-checked' -Typed $item13 -NowUtc $base13.ToString('o') 2>$null
    $shown13b = @(foreach ($fire13b in 1..3) {
            # One hook run: it starts, the store composes what it has to say and marks it said, the dispatcher delivers that
            # and then puts back whatever it does not find in what it delivered.
            $script:DispatcherStartedUtc = $base13.AddSeconds(10 * $fire13b)
            $script:DispatcherNotRecordedReconciled = $false
            $script:DispatcherOutputWithheldThisFire = $false
            $line13b = ''
            try { $line13b = [string](Get-SpecrewAuthorityNotRecordedDisclosure -ProjectRoot $r13b -HostKind claude -SessionId 'nrr-census' -NowUtc $base13.AddSeconds(10 * $fire13b + 1).ToString('o')) } catch { $line13b = 'THREW: ' + $_.Exception.Message }
            Restore-DispatcherUndeliveredNotRecordedLine -ProjectRoot $r13b -SessionId 'nrr-census' -DeliveredPayload $line13b 2>$null
            $line13b
        })
    $notYet13b = "Specrew has not yet checked your line '" + $item13 + "': this conversation is long and the check did not finish in time. Nothing is deferred yet, and nothing you wrote is lost. Specrew tries again by itself; there is nothing for you to do now."
    Assert-True ($shown13b[0] -ceq $notYet13b) ("the first of the three runs says it, in the sentence as ruled (said: '{0}')" -f $shown13b[0])
    Assert-True ([string]::IsNullOrEmpty($shown13b[1]) -and [string]::IsNullOrEmpty($shown13b[2])) ("and the two runs after it say nothing (second: '{0}'; third: '{1}')" -f $shown13b[1], $shown13b[2])
}
finally {
    ${function:Resolve-SpecrewApprovalForm} = $originalForm
    ${function:Get-SpecrewTypedActPendingState} = $originalPending
    $env:SPECREW_MODULE_PATH = $savedModulePath
    foreach ($r in $script:roots) { if (Test-Path -LiteralPath $r) { Remove-Item -LiteralPath $r -Recurse -Force -ErrorAction SilentlyContinue } }
}
Write-Host ''
if ($script:failCount -gt 0) { Write-Host "not-recorded-report: $($script:failCount) failure(s)" -ForegroundColor Red; exit 1 }
Write-Host 'not-recorded-report: all pass' -ForegroundColor Green
exit 0
