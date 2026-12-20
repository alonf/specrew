# Feature 207 E98: A TURN TOKEN ALREADY USED IS NEVER HANDED OUT AGAIN.
#
# Proven on a desktop session from the hook timings: the next prompt's [specrew-turn] line was printed 3.2 s BEFORE the
# previous turn's Stop used up its token, and it named the same token. The prompt hook reused any token still on disk
# (-ReuseUnconsumed), and the Stop then deleted whatever token was on disk. So the line the agent had just been handed
# named a token that was gone, and its declaration was refused: "matches no live session".
#
# The accepted rule:
#   R-a  a new prompt gets a new token. Reuse is kept only for a SessionStart in the middle of a turn (compaction) and for
#        a second delivery of the SAME prompt.
#   R-b  consumption is compare-and-delete: the pending judgment records the token it judged, and the Stop removes the
#        file only if it still holds that token.
#   R-c  a used token is never issued again: the Stop writes the used token into turn-history.jsonl, and the prompt hook
#        will not reuse a token named there. That file is agent-writable, so it can only cause a refusal or a fresh token,
#        never an acceptance.
#   R-d  a declaration with a used token is refused in plain words: it ended an earlier turn at <time>, and the token for
#        this turn is in the newest [specrew-turn] line. A token never issued keeps today's text.
#
# T1 replays the desktop steps; T2 is the late Stop; T3 the used token; T4 the reuse that stays; T5 the refusal text;
# T7 the same rule through the real dispatcher, the way a host calls it. T6 (which turn id N+1 declared under) was
# measured first: the counter had already stepped when N+1 declared, and N+1's Stop reads the same id, so it is not a
# defect of its own; T1 asserts it (N+1's record is the one its Stop judges).

$ErrorActionPreference = 'Stop'
$script:Failures = 0
function Assert-True {
    param([bool]$Condition, [string]$Message)
    if ($Condition) { Write-Host ("  PASS: {0}" -f $Message) }
    else { Write-Host ("  FAIL: {0}" -f $Message); $script:Failures++ }
}

$repoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
# The provider finds the conversation accessor through SPECREW_MODULE_PATH; the repo root is the module tree. No user
# profile, so the once-per-session dials line does not appear on one machine and not another.
$priorModulePath = $env:SPECREW_MODULE_PATH
$env:SPECREW_MODULE_PATH = $repoRoot
$priorProfilePath = $env:SPECREW_USER_PROFILE_PATH
$env:SPECREW_USER_PROFILE_PATH = Join-Path ([IO.Path]::GetTempPath()) ('no-profile-' + [guid]::NewGuid().ToString('N') + '.yml')
$store = Join-Path $repoRoot 'extensions/specrew-speckit/scripts/turn-end-store.ps1'
$declarer = Join-Path $repoRoot 'extensions/specrew-speckit/scripts/declare-turn-end.ps1'
$provider = Join-Path $repoRoot 'extensions/specrew-speckit/scripts/specrew-conformance-provider.ps1'
$registry = Join-Path $repoRoot 'extensions/specrew-speckit/refocus-scopes.json'
. $store

Write-Host 'turn-token-reissue'

function Invoke-Declare {
    param([string[]]$Arguments)
    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = 'pwsh'
    foreach ($a in @('-NoProfile', '-File', $declarer) + $Arguments) { $psi.ArgumentList.Add($a) }
    $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.UseShellExecute = $false
    $proc = [System.Diagnostics.Process]::Start($psi)
    $out = $proc.StandardOutput.ReadToEnd(); $err = $proc.StandardError.ReadToEnd(); $proc.WaitForExit()
    return [pscustomobject]@{ Code = $proc.ExitCode; Out = $out; Err = $err }
}

function Invoke-Provider {
    # The conformance provider, called the way the dispatcher calls it: on a prompt event with the typed text and its origin,
    # on a Stop with a transcript whose last reply is -Reply. Two Stops of different turns carry different replies, as they
    # do on a host; with none, the second would be the same observable state as the first and skipped as a repeat.
    # E154: -MessageId and -MessageIdentity are what the dispatcher's turn record carries for a prompt event (Claude
    # prompt_id and Codex turn_id 'declared', Copilot's 'stand-in').
    param([string]$ProjectRoot, [string]$Event, [string]$SessionId, [string]$Prompt, [string]$Reply, [string]$HostKind = 'claude',
        [string]$MessageId, [string]$MessageIdentity)
    Push-Location $ProjectRoot
    try {
        $argList = @('-NoProfile', '-File', $provider, '--host-kind', $HostKind, '--source-event', $Event, '--session-id', $SessionId)
        if (-not [string]::IsNullOrWhiteSpace($MessageId)) { $argList += @('--message-id', $MessageId) }
        if (-not [string]::IsNullOrWhiteSpace($MessageIdentity)) { $argList += @('--message-identity', $MessageIdentity) }
        if (-not [string]::IsNullOrWhiteSpace($Reply)) {
            $tx = Join-Path $ProjectRoot ('transcript-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.jsonl')
            $entry = [ordered]@{ type = 'assistant'; uuid = [guid]::NewGuid().ToString(); timestamp = [DateTimeOffset]::UtcNow.ToString('o'); message = [ordered]@{ role = 'assistant'; content = @([ordered]@{ type = 'text'; text = $Reply }) } }
            [IO.File]::WriteAllText($tx, ($entry | ConvertTo-Json -Depth 8 -Compress), [Text.UTF8Encoding]::new($false))
            $argList += @('--transcript-path', $tx)
        }
        if ($Event -in @('UserPromptSubmit', 'PreInvocation')) {
            if (-not [string]::IsNullOrWhiteSpace($Prompt)) { $argList += @('--last-user-message', $Prompt) }
            $argList += @('--turn-origin', 'typed-user')
        }
        $out = & pwsh @argList 2>&1 | Out-String
        return [pscustomobject]@{ Code = $LASTEXITCODE; Out = $out }
    }
    finally { Pop-Location }
}

function Get-HandedToken {
    # The token the agent was handed: the one the [specrew-turn] line in this output names.
    param([string]$Output)
    $m = [regex]::Match([string]$Output, '\[specrew-turn\][^\r\n]*-Token ([0-9a-f]{32})')
    if ($m.Success) { return $m.Groups[1].Value }
    return ''
}

function Get-History {
    param([string]$StateRoot)
    $path = Join-Path $StateRoot 'turn-history.jsonl'
    if (-not (Test-Path -LiteralPath $path)) { return @() }
    return @(Get-Content -LiteralPath $path -Encoding UTF8 | Where-Object { $_.Trim() } | ForEach-Object { $_ | ConvertFrom-Json })
}

$roots = [System.Collections.Generic.List[string]]::new()
function New-ProjectRoot {
    $r = Join-Path ([IO.Path]::GetTempPath()) ('f207-e98-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
    New-Item -ItemType Directory -Path (Join-Path $r '.specrew/runtime') -Force | Out-Null
    $roots.Add($r) | Out-Null
    return $r
}

try {
    # ============ T1, T2, T5: the desktop steps ======================================================
    Write-Host '  --- T1: the next prompt arrives while the previous turn''s Stop is still running ---'
    $root1 = New-ProjectRoot
    $s1 = Get-SpecrewTurnEndPaths -ProjectRoot $root1 -HostKind 'claude' -SessionId 'E98-1'
    $p1 = Invoke-Provider -ProjectRoot $root1 -Event 'UserPromptSubmit' -SessionId 'E98-1' -Prompt 'first question'
    $tokN = Get-HandedToken $p1.Out
    Assert-True (-not [string]::IsNullOrWhiteSpace($tokN) -and $tokN -ceq (Read-SpecrewTurnToken -StateRoot $s1.StateRoot)) 'T1: turn N is handed its token'
    $r = Invoke-Declare @('-Kind', 'conversational', '-Summary', 'turn N', '-ProjectRoot', $root1, '-Token', $tokN, '-AsJson')
    Assert-True ($r.Code -eq 0) 'T1: turn N declares with it'
    # N's Stop: the provider judges, and the dispatcher's commit (Complete-SpecrewTurnEnd) has not run yet.
    $stopN = Invoke-Provider -ProjectRoot $root1 -Event 'Stop' -SessionId 'E98-1' -Reply 'the reply of turn N'
    Assert-True ($stopN.Out -notmatch 'SPECREW-STOP-BLOCK') 'T1: N''s Stop judges the declaration and does not block'
    # N+1's prompt lands before N's commit.
    $p2 = Invoke-Provider -ProjectRoot $root1 -Event 'UserPromptSubmit' -SessionId 'E98-1' -Prompt 'second question'
    $tokN1 = Get-HandedToken $p2.Out
    Assert-True (-not [string]::IsNullOrWhiteSpace($tokN1) -and $tokN1 -cne $tokN) ('T1: a new prompt is handed a NEW token, not the one N is still holding (N {0}, N+1 {1})' -f $tokN, $tokN1)
    # Then N's commit arrives, late.
    $null = Complete-SpecrewTurnEnd -StateRoot $s1.StateRoot -Blocked $false
    Write-Host '  --- T2: the late Stop does not use up the next turn''s token ---'
    Assert-True ((Read-SpecrewTurnToken -StateRoot $s1.StateRoot) -ceq $tokN1) 'T2: after N''s late commit the file still holds the token N+1 was handed'
    $h1 = @(Get-History -StateRoot $s1.StateRoot)
    Assert-True ($h1.Count -eq 1 -and $h1[0].PSObject.Properties['used_token'] -and [string]$h1[0].used_token -ceq $tokN) 'T2: and N''s history line names N''s token as used'
    $r = Invoke-Declare @('-Kind', 'conversational', '-Summary', 'turn N+1', '-ProjectRoot', $root1, '-Token', $tokN1, '-AsJson')
    Assert-True ($r.Code -eq 0) ('T1: N+1 declares with the token from its newest line, and it MATCHES (refusal: {0})' -f (($r.Err -replace '\s+', ' ').Trim()))
    $stopN1 = Invoke-Provider -ProjectRoot $root1 -Event 'Stop' -SessionId 'E98-1' -Reply 'the reply of turn N+1'
    $recordN1 = Read-SpecrewTurnEndRecord -Path (Get-SpecrewTurnEndPaths -ProjectRoot $root1 -HostKind 'claude' -SessionId 'E98-1').RecordPath
    Assert-True ($stopN1.Out -notmatch 'SPECREW-STOP-BLOCK' -and $null -ne $recordN1 -and [string]$recordN1.summary -ceq 'turn N+1') 'T1 (T6): N+1''s Stop judges N+1''s own record, under the turn id it was written with, and does not block'
    $null = Complete-SpecrewTurnEnd -StateRoot $s1.StateRoot -Blocked $false
    Assert-True ([string]::IsNullOrWhiteSpace((Read-SpecrewTurnToken -StateRoot $s1.StateRoot))) 'T1: N+1''s own Stop uses up N+1''s token'

    Write-Host '  --- T5: the refusal for a used token says so ---'
    $r = Invoke-Declare @('-Kind', 'conversational', '-Summary', 'late', '-ProjectRoot', $root1, '-Token', $tokN, '-AsJson')
    $err5 = ($r.Err -replace '\s+', ' ').Trim()
    Assert-True ($r.Code -ne 0 -and $err5 -match [regex]::Escape($tokN) -and $err5 -match 'was used: it ended an earlier turn at \d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2} UTC' -and $err5 -match 'the token for this turn is in the newest \[specrew-turn\] line') ('T5: a used token is refused as used, with the time and where the current token is (got: {0})' -f $err5)
    $never = [guid]::NewGuid().ToString('N')
    $r = Invoke-Declare @('-Kind', 'conversational', '-Summary', 'typo', '-ProjectRoot', $root1, '-Token', $never, '-AsJson')
    $errNever = ($r.Err -replace '\s+', ' ').Trim()
    Assert-True ($r.Code -ne 0 -and $errNever -match 'matches no live session' -and $errNever -notmatch 'was used') 'T5: a token never issued keeps today''s refusal'

    # ============ T3: a used token is never issued again ==============================================
    Write-Host '  --- T3: a used token left on disk is not handed out again ---'
    $root3 = New-ProjectRoot
    $s3 = Get-SpecrewTurnEndPaths -ProjectRoot $root3 -HostKind 'claude' -SessionId 'E98-3'
    $p = Invoke-Provider -ProjectRoot $root3 -Event 'UserPromptSubmit' -SessionId 'E98-3' -Prompt 'same words'
    $tok3 = Get-HandedToken $p.Out
    $tokenFile = Get-SpecrewTurnTokenPath -StateRoot $s3.StateRoot
    $saved = [IO.File]::ReadAllText($tokenFile)
    $null = Invoke-Declare @('-Kind', 'conversational', '-Summary', 'turn', '-ProjectRoot', $root3, '-Token', $tok3, '-AsJson')
    $null = Invoke-Provider -ProjectRoot $root3 -Event 'Stop' -SessionId 'E98-3' -Reply 'the reply'
    $null = Complete-SpecrewTurnEnd -StateRoot $s3.StateRoot -Blocked $false
    Assert-True ([string]::IsNullOrWhiteSpace((Read-SpecrewTurnToken -StateRoot $s3.StateRoot))) 'T3: the turn ends and its token is used up'
    # The used token's file comes back (a restored copy, a failed delete): neither turn-start event may hand it out.
    [IO.File]::WriteAllText($tokenFile, $saved, [Text.UTF8Encoding]::new($false))
    $ss = Invoke-Provider -ProjectRoot $root3 -Event 'SessionStart' -SessionId 'E98-3'
    $afterSs = Get-HandedToken $ss.Out
    Assert-True (-not [string]::IsNullOrWhiteSpace($afterSs) -and $afterSs -cne $tok3 -and (Read-SpecrewTurnToken -StateRoot $s3.StateRoot) -ceq $afterSs) 'T3: a SessionStart does not hand out the used token again; it issues a fresh one'
    [IO.File]::WriteAllText($tokenFile, $saved, [Text.UTF8Encoding]::new($false))
    $again = Invoke-Provider -ProjectRoot $root3 -Event 'UserPromptSubmit' -SessionId 'E98-3' -Prompt 'same words'
    $afterPrompt = Get-HandedToken $again.Out
    Assert-True (-not [string]::IsNullOrWhiteSpace($afterPrompt) -and $afterPrompt -cne $tok3) 'T3: nor does the same prompt text delivered again; it issues a fresh one'

    # ============ T4: the reuse that stays ============================================================
    Write-Host '  --- T4: a second delivery of the same prompt, and compaction, keep the open turn''s token ---'
    $root4 = New-ProjectRoot
    $s4 = Get-SpecrewTurnEndPaths -ProjectRoot $root4 -HostKind 'claude' -SessionId 'E98-4'
    $first = Invoke-Provider -ProjectRoot $root4 -Event 'UserPromptSubmit' -SessionId 'E98-4' -Prompt 'one prompt'
    $tok4 = Get-HandedToken $first.Out
    $second = Invoke-Provider -ProjectRoot $root4 -Event 'UserPromptSubmit' -SessionId 'E98-4' -Prompt 'one prompt'
    Assert-True (-not [string]::IsNullOrWhiteSpace($tok4) -and (Get-HandedToken $second.Out) -ceq $tok4) 'T4: the same prompt delivered twice (Claude and Copilot both firing) hands out the same token'
    $compact = Invoke-Provider -ProjectRoot $root4 -Event 'SessionStart' -SessionId 'E98-4'
    Assert-True ((Get-HandedToken $compact.Out) -ceq $tok4 -and (Read-SpecrewTurnToken -StateRoot $s4.StateRoot) -ceq $tok4) 'T4: a SessionStart in the middle of the turn (compaction) keeps it too'
    # The session's opening: a SessionStart issues a token before any prompt, and the first prompt takes it over.
    $root4b = New-ProjectRoot
    $open = Invoke-Provider -ProjectRoot $root4b -Event 'SessionStart' -SessionId 'E98-4b'
    $tokOpen = Get-HandedToken $open.Out
    $firstPrompt = Invoke-Provider -ProjectRoot $root4b -Event 'UserPromptSubmit' -SessionId 'E98-4b' -Prompt 'hello'
    Assert-True (-not [string]::IsNullOrWhiteSpace($tokOpen) -and (Get-HandedToken $firstPrompt.Out) -ceq $tokOpen) 'T4: the first prompt after the session opens keeps the token the opening handed out'
    $nextPrompt = Invoke-Provider -ProjectRoot $root4b -Event 'UserPromptSubmit' -SessionId 'E98-4b' -Prompt 'another thing'
    Assert-True ((Get-HandedToken $nextPrompt.Out) -cne $tokOpen) 'T4: and a different prompt after that is a new turn with a new token'

    # ============ T7: through the dispatcher =========================================================
    Write-Host '  --- T7: the same rule through the real dispatcher, the way a host calls it ---'
    $root7 = New-ProjectRoot
    $deployed = Join-Path $root7 '.specify/extensions/specrew-speckit'
    New-Item -ItemType Directory -Path $deployed -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $repoRoot 'extensions/specrew-speckit/scripts') -Destination (Join-Path $deployed 'scripts') -Recurse -Force
    Copy-Item -LiteralPath $registry -Destination (Join-Path $deployed 'refocus-scopes.json') -Force
    $deployedDispatcher = Join-Path $deployed 'scripts/specrew-hook-dispatcher.ps1'
    $s7 = Get-SpecrewTurnEndPaths -ProjectRoot $root7 -HostKind 'claude' -SessionId 'E98-7'
    $dispatch = {
        param([string]$Prompt)
        $evtJson = (@{ session_id = 'E98-7'; prompt = $Prompt } | ConvertTo-Json -Compress)
        Push-Location $root7
        try { return (& pwsh -NoProfile -File $deployedDispatcher -Event 'UserPromptSubmit' -HostKind 'claude' -EventJson $evtJson 2>&1 | Out-String) }
        finally { Pop-Location }
    }
    $d1 = & $dispatch 'alpha'
    $tokA = Get-HandedToken $d1
    $d2 = & $dispatch 'alpha'
    $d3 = & $dispatch 'beta'
    $tokB = Get-HandedToken $d3
    Assert-True (-not [string]::IsNullOrWhiteSpace($tokA) -and (Get-HandedToken $d2) -ceq $tokA) 'T7: through the dispatcher, the same prompt delivered twice keeps one token'
    Assert-True (-not [string]::IsNullOrWhiteSpace($tokB) -and $tokB -cne $tokA -and (Read-SpecrewTurnToken -StateRoot $s7.StateRoot) -ceq $tokB) ('T7: and a new prompt while the earlier token is still on disk is handed a new one (alpha {0}, beta {1})' -f $tokA, $tokB)

    # ============ E154: a prompt is told from a second delivery by the host's identity, not by its text ==============
    # Round 8 (finding-1614c3b5cefa8e7f): the prompt key was a hash of the trimmed text only. A second, separately typed
    # prompt with the same text, sent before the earlier turn's Stop committed, inherited that turn's token; the late
    # Stop then used it up and the new turn's declaration was refused. The identity per host, from its binding:
    #   Claude  prompt_id ('declared'). Claude fires one prompt event per message (feature 203 T001), and hands a message
    #           typed while the turn ends the running turn's prompt_id, so on Claude every prompt event is a new turn;
    #   Codex   turn_id ('declared'), one per turn;
    #   Copilot the stand-in (session, the prompt's instant, the text), the same on both of its channels for one prompt.
    # A host that gives no identity (Cursor, Antigravity: 'position-key', or none) keeps the text rule; T4 and T7 above.
    Write-Host '  --- E154: the same words typed again while the earlier Stop still runs get a new token ---'
    $root8 = New-ProjectRoot
    $s8 = Get-SpecrewTurnEndPaths -ProjectRoot $root8 -HostKind 'claude' -SessionId 'E154-1'
    $a = Invoke-Provider -ProjectRoot $root8 -Event 'UserPromptSubmit' -SessionId 'E154-1' -Prompt 'continue' -MessageId 'prompt-1' -MessageIdentity 'declared'
    $tokA8 = Get-HandedToken $a.Out
    $null = Invoke-Declare @('-Kind', 'conversational', '-Summary', 'turn A', '-ProjectRoot', $root8, '-Token', $tokA8, '-AsJson')
    $null = Invoke-Provider -ProjectRoot $root8 -Event 'Stop' -SessionId 'E154-1' -Reply 'the reply of turn A'
    # The same words typed again before A's commit; Claude hands it the running turn's prompt_id.
    $b = Invoke-Provider -ProjectRoot $root8 -Event 'UserPromptSubmit' -SessionId 'E154-1' -Prompt 'continue' -MessageId 'prompt-1' -MessageIdentity 'declared'
    $tokB8 = Get-HandedToken $b.Out
    Assert-True (-not [string]::IsNullOrWhiteSpace($tokA8) -and -not [string]::IsNullOrWhiteSpace($tokB8) -and $tokB8 -cne $tokA8) ('E154 Claude: a second message with the same words and the same prompt_id is handed a NEW token (A {0}, B {1})' -f $tokA8, $tokB8)
    $null = Complete-SpecrewTurnEnd -StateRoot $s8.StateRoot -Blocked $false
    $r = Invoke-Declare @('-Kind', 'conversational', '-Summary', 'turn B', '-ProjectRoot', $root8, '-Token', $tokB8, '-AsJson')
    Assert-True ($r.Code -eq 0 -and (Read-SpecrewTurnToken -StateRoot $s8.StateRoot) -ceq $tokB8) ('E154 Claude: after A''s late commit, B''s token is still live and B''s declaration is accepted (refusal: {0})' -f (($r.Err -replace '\s+', ' ').Trim()))

    $root9 = New-ProjectRoot
    $c1 = Invoke-Provider -ProjectRoot $root9 -Event 'UserPromptSubmit' -SessionId 'E154-2' -HostKind 'copilot' -Prompt 'continue' -MessageId 'standin-1' -MessageIdentity 'stand-in'
    $c1b = Invoke-Provider -ProjectRoot $root9 -Event 'UserPromptSubmit' -SessionId 'E154-2' -HostKind 'copilot' -Prompt 'continue' -MessageId 'standin-1' -MessageIdentity 'stand-in'
    $c2 = Invoke-Provider -ProjectRoot $root9 -Event 'UserPromptSubmit' -SessionId 'E154-2' -HostKind 'copilot' -Prompt 'continue' -MessageId 'standin-2' -MessageIdentity 'stand-in'
    $tokC1 = Get-HandedToken $c1.Out
    Assert-True (-not [string]::IsNullOrWhiteSpace($tokC1) -and (Get-HandedToken $c1b.Out) -ceq $tokC1) 'E154 Copilot: one prompt on its two channels (one stand-in id) keeps one token'
    Assert-True (-not [string]::IsNullOrWhiteSpace((Get-HandedToken $c2.Out)) -and (Get-HandedToken $c2.Out) -cne $tokC1) 'E154 Copilot: the same words typed again (another instant, another stand-in id) get a new token'

    $root10 = New-ProjectRoot
    $x1 = Invoke-Provider -ProjectRoot $root10 -Event 'UserPromptSubmit' -SessionId 'E154-3' -HostKind 'codex' -Prompt 'continue' -MessageId 'turn-1' -MessageIdentity 'declared'
    $x1b = Invoke-Provider -ProjectRoot $root10 -Event 'UserPromptSubmit' -SessionId 'E154-3' -HostKind 'codex' -Prompt 'continue' -MessageId 'turn-1' -MessageIdentity 'declared'
    $x2 = Invoke-Provider -ProjectRoot $root10 -Event 'UserPromptSubmit' -SessionId 'E154-3' -HostKind 'codex' -Prompt 'continue' -MessageId 'turn-2' -MessageIdentity 'declared'
    $tokX1 = Get-HandedToken $x1.Out
    Assert-True (-not [string]::IsNullOrWhiteSpace($tokX1) -and (Get-HandedToken $x1b.Out) -ceq $tokX1) 'E154 Codex: one turn_id delivered twice keeps one token'
    Assert-True (-not [string]::IsNullOrWhiteSpace((Get-HandedToken $x2.Out)) -and (Get-HandedToken $x2.Out) -cne $tokX1) 'E154 Codex: the same words in another turn (another turn_id) get a new token'

    Write-Host '  --- E154: the same through the real dispatcher, with the hosts'' own payloads ---'
    $dispatchHost = {
        param([string]$HostKind, [hashtable]$Payload)
        $evtJson = ($Payload | ConvertTo-Json -Compress)
        Push-Location $root7
        try { return (& pwsh -NoProfile -File $deployedDispatcher -Event 'UserPromptSubmit' -HostKind $HostKind -EventJson $evtJson 2>&1 | Out-String) }
        finally { Pop-Location }
    }
    $claudePayload = @{ hook_event_name = 'UserPromptSubmit'; session_id = 'E154-7'; prompt_id = 'p-77'; prompt = 'continue'; permission_mode = 'default' }
    $dc1 = Get-HandedToken (& $dispatchHost 'claude' $claudePayload)
    $dc2 = Get-HandedToken (& $dispatchHost 'claude' $claudePayload)
    Assert-True (-not [string]::IsNullOrWhiteSpace($dc1) -and -not [string]::IsNullOrWhiteSpace($dc2) -and $dc2 -cne $dc1) ('E154 dispatcher, Claude: two prompt events with the same words and prompt_id are two turns (first {0}, second {1})' -f $dc1, $dc2)
    $copilotFirst = @{ sessionId = 'E154-8'; timestamp = 1793629006802; prompt = 'continue' }
    $copilotAgain = @{ sessionId = 'E154-8'; timestamp = 1793629009115; prompt = 'continue' }
    $dp1 = Get-HandedToken (& $dispatchHost 'copilot' $copilotFirst)
    $dp1b = Get-HandedToken (& $dispatchHost 'copilot' $copilotFirst)
    $dp2 = Get-HandedToken (& $dispatchHost 'copilot' $copilotAgain)
    Assert-True (-not [string]::IsNullOrWhiteSpace($dp1) -and $dp1b -ceq $dp1) 'E154 dispatcher, Copilot: one prompt delivered twice (same instant) keeps one token'
    Assert-True (-not [string]::IsNullOrWhiteSpace($dp2) -and $dp2 -cne $dp1) ('E154 dispatcher, Copilot: the same words typed again at another instant get a new token (first {0}, again {1})' -f $dp1, $dp2)

    # ============ E155: the Stop's compare-and-delete and the prompt hook's write share one lock ======================
    # Round 8 (finding-0b6252889e9d4dd0): the Stop read the token, stepped the counter, then deleted the file without
    # looking again, and nothing it did was synchronised with the prompt hook's write. A new prompt's token written in
    # between was deleted, and the new turn's declaration was refused. Each case lets the real prompt hook's writer run in
    # another runspace at one point inside the Stop's window, waits up to 3 s for it, then lets the Stop go on. Without a
    # shared lock the writer finishes inside the window; with one it waits until the Stop has decided, and writes after.
    Write-Host '  --- E155: a prompt''s token written while the Stop uses up the previous one is kept ---'
    $realStep = ${function:Step-SpecrewTurnCounter}
    $realRemove = ${function:Remove-SpecrewTurnToken}
    # The control: both functions wrapped, nothing injected. The wrapped Stop must do exactly what the unwrapped one does.
    $rootC = New-ProjectRoot
    $stC = (Get-SpecrewTurnEndPaths -ProjectRoot $rootC -HostKind 'claude' -SessionId 'E155-control').StateRoot
    $tokC = Write-SpecrewTurnToken -StateRoot $stC -TurnId 'turn-1' -ReuseUnconsumed -PromptEvent -PromptKey 'only-prompt'
    $null = Write-SpecrewTurnCommitPending -StateRoot $stC -TurnId 'turn-1' -DeclarationKind 'conversational' -Passed $true -Token $tokC
    $noop = {}
    Set-Item -Path function:Step-SpecrewTurnCounter -Value ([scriptblock]::Create('param([Parameter(Mandatory)][string] $StateRoot) & $noop; & $realStep @PSBoundParameters').GetNewClosure())
    Set-Item -Path function:Remove-SpecrewTurnToken -Value ([scriptblock]::Create('param([Parameter(Mandatory)][string] $StateRoot, [AllowNull()][AllowEmptyString()][string] $ExpectedToken) & $noop; & $realRemove @PSBoundParameters').GetNewClosure())
    try { $lineC = Complete-SpecrewTurnEnd -StateRoot $stC -Blocked $false }
    finally {
        Set-Item -Path function:Step-SpecrewTurnCounter -Value $realStep
        Set-Item -Path function:Remove-SpecrewTurnToken -Value $realRemove
    }
    Assert-True ($null -ne $lineC -and [string]$lineC.token -ceq 'consumed' -and [bool]$lineC.counter_stepped -and [string]::IsNullOrWhiteSpace((Read-SpecrewTurnToken -StateRoot $stC))) 'E155 control: with the functions wrapped and nothing injected, the Stop uses up its token and steps the counter, as unwrapped'
    foreach ($point in @('Step-SpecrewTurnCounter', 'Remove-SpecrewTurnToken')) {
        $rootR = New-ProjectRoot
        $stR = (Get-SpecrewTurnEndPaths -ProjectRoot $rootR -HostKind 'claude' -SessionId ('E155-' + $point)).StateRoot
        $tok1 = Write-SpecrewTurnToken -StateRoot $stR -TurnId 'turn-1' -ReuseUnconsumed -PromptEvent -PromptKey 'first-prompt'
        $null = Write-SpecrewTurnCommitPending -StateRoot $stR -TurnId 'turn-1' -DeclarationKind 'conversational' -Passed $true -Token $tok1
        # One reference the injected closures share: they run in their own module scope, so $script: would not reach here.
        $race = @{ Writer = [powershell]::Create(); Async = $null }
        $null = $race.Writer.AddScript({
                param($StorePath, $StateRoot)
                . $StorePath
                Write-SpecrewTurnToken -StateRoot $StateRoot -TurnId 'turn-2' -ReuseUnconsumed -PromptEvent -PromptKey 'second-prompt'
            }).AddArgument($store).AddArgument($stR)
        $inject = {
            if ($null -eq $race.Async) {
                $race.Async = $race.Writer.BeginInvoke()
                $null = $race.Async.AsyncWaitHandle.WaitOne(3000)
            }
        }.GetNewClosure()
        if ($point -eq 'Step-SpecrewTurnCounter') {
            Set-Item -Path function:Step-SpecrewTurnCounter -Value ([scriptblock]::Create('param([Parameter(Mandatory)][string] $StateRoot) & $inject; & $realStep @PSBoundParameters').GetNewClosure())
        }
        else {
            Set-Item -Path function:Remove-SpecrewTurnToken -Value ([scriptblock]::Create('param([Parameter(Mandatory)][string] $StateRoot, [AllowNull()][AllowEmptyString()][string] $ExpectedToken) & $inject; & $realRemove @PSBoundParameters').GetNewClosure())
        }
        try { $null = Complete-SpecrewTurnEnd -StateRoot $stR -Blocked $false }
        finally {
            Set-Item -Path function:Step-SpecrewTurnCounter -Value $realStep
            Set-Item -Path function:Remove-SpecrewTurnToken -Value $realRemove
        }
        $tok2 = ''
        if ($null -ne $race.Async) { $tok2 = [string](@($race.Writer.EndInvoke($race.Async)) | Select-Object -Last 1) }
        $race.Writer.Dispose()
        $onDisk = Read-SpecrewTurnToken -StateRoot $stR
        Assert-True (-not [string]::IsNullOrWhiteSpace($tok2) -and $tok2 -cne $tok1 -and $onDisk -ceq $tok2) ('E155 ({0}): the next prompt''s token, written while the Stop uses up the previous one, is still on disk (previous {1}, next {2}, on disk "{3}")' -f $point, $tok1, $tok2, $onDisk)
        $hR = @(Get-History -StateRoot $stR)
        Assert-True ($hR.Count -eq 1 -and [string]$hR[0].used_token -ceq $tok1) ('E155 ({0}): and the history names the previous turn''s token as used' -f $point)
    }

    # ============ E155, the lock itself (the reviewer session's three questions, 19 Dec 23:58) =======================
    # The lock is an open handle on turn-token.lock with FileShare.None, never the file's presence: the system releases the
    # handle when its process ends, and a file left on disk locks nothing. Each side waits up to 10 s, then calls it busy.
    Write-Host '  --- E155 lock: a lock file left on disk, by nobody or by a process that was killed, blocks nothing ---'
    $rootL = New-ProjectRoot
    $stL = (Get-SpecrewTurnEndPaths -ProjectRoot $rootL -HostKind 'claude' -SessionId 'E155-leftover').StateRoot
    New-Item -ItemType Directory -Path $stL -Force | Out-Null
    $lockL = Join-Path $stL 'turn-token.lock'
    [IO.File]::WriteAllText($lockL, '')
    $swL = [Diagnostics.Stopwatch]::StartNew()
    $tokL = Write-SpecrewTurnToken -StateRoot $stL -TurnId 'turn-1' -ReuseUnconsumed -PromptEvent -PromptKey 'after-leftover'
    $msL = $swL.ElapsedMilliseconds
    Assert-True (-not [string]::IsNullOrWhiteSpace($tokL) -and $msL -lt 2000) ('E155 lock: with a lock file on disk and no process holding it, the prompt hook issues a token at once ({0} ms)' -f $msL)
    $null = Write-SpecrewTurnCommitPending -StateRoot $stL -TurnId 'turn-1' -DeclarationKind 'conversational' -Passed $true -Token $tokL
    $lineL = Complete-SpecrewTurnEnd -StateRoot $stL -Blocked $false
    Assert-True ([string]$lineL.token -ceq 'consumed' -and [string]::IsNullOrWhiteSpace((Read-SpecrewTurnToken -StateRoot $stL))) 'E155 lock: and the Stop uses that token up'
    # A process that held the lock and was killed: its handle goes with it, the file stays.
    $holderArgs = @{ FilePath = 'pwsh'; PassThru = $true; ArgumentList = @('-NoProfile', '-NonInteractive', '-Command', ("`$h = [IO.File]::Open('{0}', 'OpenOrCreate', 'ReadWrite', 'None'); Start-Sleep -Seconds 120" -f $lockL.Replace("'", "''"))) }
    if ($IsWindows) { $holderArgs['WindowStyle'] = 'Hidden' }  # Start-Process takes -WindowStyle on Windows only
    $holderProc = Start-Process @holderArgs
    $held = $false
    $swH = [Diagnostics.Stopwatch]::StartNew()
    while (-not $held -and $swH.Elapsed.TotalSeconds -lt 30) {
        try { $probe = [IO.File]::Open($lockL, 'OpenOrCreate', 'ReadWrite', 'None'); $probe.Dispose(); Start-Sleep -Milliseconds 100 } catch { $held = $true }
    }
    Assert-True $held 'E155 lock: (setup) another process holds the lock'
    $holderProc.Kill(); $holderProc.WaitForExit()
    Assert-True (Test-Path -LiteralPath $lockL -PathType Leaf) 'E155 lock: (setup) the killed process left the lock file on disk'
    $swK = [Diagnostics.Stopwatch]::StartNew()
    $tokK = Write-SpecrewTurnToken -StateRoot $stL -TurnId 'turn-2' -ReuseUnconsumed -PromptEvent -PromptKey 'after-kill'
    $msK = $swK.ElapsedMilliseconds
    Assert-True (-not [string]::IsNullOrWhiteSpace($tokK) -and $msK -lt 2000) ('E155 lock: after the holder is killed, the next prompt hook issues a token at once ({0} ms)' -f $msK)

    Write-Host '  --- E155 lock: a busy lock at the prompt hook gives no token line, and the next prompt recovers ---'
    $rootW = New-ProjectRoot
    $stW = (Get-SpecrewTurnEndPaths -ProjectRoot $rootW -HostKind 'claude' -SessionId 'E155-busy-writer').StateRoot
    New-Item -ItemType Directory -Path $stW -Force | Out-Null
    $holdW = [IO.File]::Open((Join-Path $stW 'turn-token.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
    try {
        $swW = [Diagnostics.Stopwatch]::StartNew()
        $busyPrompt = Invoke-Provider -ProjectRoot $rootW -Event 'UserPromptSubmit' -SessionId 'E155-busy-writer' -Prompt 'while busy' -MessageId 'pb-1' -MessageIdentity 'declared'
        $sW = [int]$swW.Elapsed.TotalSeconds
    }
    finally { $holdW.Dispose() }
    Assert-True ([string]::IsNullOrWhiteSpace((Get-HandedToken $busyPrompt.Out)) -and [string]::IsNullOrWhiteSpace((Read-SpecrewTurnToken -StateRoot $stW)) -and $sW -ge 9) ('E155 lock: a prompt hook that cannot take the lock in 10 s prints no token line and writes no token ({0} s)' -f $sW)
    $r = Invoke-Declare @('-Kind', 'conversational', '-Summary', 'no token this turn', '-ProjectRoot', $rootW, '-AsJson')
    $identityW = try { [string]($r.Out | ConvertFrom-Json).identity } catch { '' }
    Assert-True ($r.Code -eq 0 -and $identityW -ceq 'absent') ('E155 lock: the agent''s declaration without a token is the host-without-token case, written unanchored (exit {0}, identity "{1}")' -f $r.Code, $identityW)
    $stopW = Invoke-Provider -ProjectRoot $rootW -Event 'Stop' -SessionId 'E155-busy-writer' -Reply 'the reply of the busy turn'
    Assert-True (-not $stopW.Out.Contains('<<<SPECREW-STOP-BLOCK>>>')) 'E155 lock: and that turn''s Stop does not block'
    $null = Complete-SpecrewTurnEnd -StateRoot $stW -Blocked $false
    $nextW = Invoke-Provider -ProjectRoot $rootW -Event 'UserPromptSubmit' -SessionId 'E155-busy-writer' -Prompt 'lock free again' -MessageId 'pb-2' -MessageIdentity 'declared'
    $tokW = Get-HandedToken $nextW.Out
    $r = Invoke-Declare @('-Kind', 'conversational', '-Summary', 'next turn', '-ProjectRoot', $rootW, '-Token', $tokW, '-AsJson')
    Assert-True (-not [string]::IsNullOrWhiteSpace($tokW) -and $r.Code -eq 0) ('E155 lock: the next prompt, with the lock free, is handed a token by itself and its declaration is accepted (refusal: {0})' -f (($r.Err -replace '\s+', ' ').Trim()))

    Write-Host '  --- E155 lock: a busy lock at the Stop leaves the token, which is then refused as used and replaced ---'
    $rootS = New-ProjectRoot
    $stS = (Get-SpecrewTurnEndPaths -ProjectRoot $rootS -HostKind 'claude' -SessionId 'E155-busy-stop').StateRoot
    $pS = Invoke-Provider -ProjectRoot $rootS -Event 'UserPromptSubmit' -SessionId 'E155-busy-stop' -Prompt 'a turn' -MessageId 'ps-1' -MessageIdentity 'declared'
    $tokS = Get-HandedToken $pS.Out
    $null = Write-SpecrewTurnCommitPending -StateRoot $stS -TurnId 'turn-1' -DeclarationKind 'conversational' -Passed $true -Token $tokS
    $holdS = [IO.File]::Open((Join-Path $stS 'turn-token.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
    try { $lineS = Complete-SpecrewTurnEnd -StateRoot $stS -Blocked $false 2>$null }
    finally { $holdS.Dispose() }
    Assert-True (-not [string]::IsNullOrWhiteSpace($tokS) -and [string]$lineS.token -ceq 'kept' -and [string]$lineS.used_token -ceq $tokS -and (Read-SpecrewTurnToken -StateRoot $stS) -ceq $tokS) ('E155 lock: a Stop that cannot take the lock leaves the token on disk and its history line names it as used (token "{0}", used "{1}")' -f [string]$lineS.token, [string]$lineS.used_token)
    $r = Invoke-Declare @('-Kind', 'conversational', '-Summary', 'late', '-ProjectRoot', $rootS, '-Token', $tokS, '-AsJson')
    Assert-True ($r.Code -ne 0 -and (($r.Err -replace '\s+', ' ') -match 'was used: it ended an earlier turn')) ('E155 lock: a later declaration with that token is refused as used (got: {0})' -f (($r.Err -replace '\s+', ' ').Trim()))
    $nS = Invoke-Provider -ProjectRoot $rootS -Event 'UserPromptSubmit' -SessionId 'E155-busy-stop' -Prompt 'the next turn' -MessageId 'ps-2' -MessageIdentity 'declared'
    $tokS2 = Get-HandedToken $nS.Out
    Assert-True (-not [string]::IsNullOrWhiteSpace($tokS2) -and $tokS2 -cne $tokS -and (Read-SpecrewTurnToken -StateRoot $stS) -ceq $tokS2) 'E155 lock: and the next prompt''s writer replaces it with a new token'
}
finally {
    foreach ($r in $roots) { if (Test-Path -LiteralPath $r) { Remove-Item -LiteralPath $r -Recurse -Force -ErrorAction SilentlyContinue } }
    if ($null -eq $priorModulePath) { Remove-Item Env:\SPECREW_MODULE_PATH -ErrorAction SilentlyContinue } else { $env:SPECREW_MODULE_PATH = $priorModulePath }
    if ($null -eq $priorProfilePath) { Remove-Item Env:\SPECREW_USER_PROFILE_PATH -ErrorAction SilentlyContinue } else { $env:SPECREW_USER_PROFILE_PATH = $priorProfilePath }
}

if ($script:Failures -gt 0) { Write-Host ("turn-token-reissue: {0} FAILED" -f $script:Failures); exit 1 }
Write-Host 'turn-token-reissue: all cases passed'
exit 0
