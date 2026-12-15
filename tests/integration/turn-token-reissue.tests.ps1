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
    param([string]$ProjectRoot, [string]$Event, [string]$SessionId, [string]$Prompt, [string]$Reply)
    Push-Location $ProjectRoot
    try {
        $argList = @('-NoProfile', '-File', $provider, '--host-kind', 'claude', '--source-event', $Event, '--session-id', $SessionId)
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
}
finally {
    foreach ($r in $roots) { if (Test-Path -LiteralPath $r) { Remove-Item -LiteralPath $r -Recurse -Force -ErrorAction SilentlyContinue } }
    if ($null -eq $priorModulePath) { Remove-Item Env:\SPECREW_MODULE_PATH -ErrorAction SilentlyContinue } else { $env:SPECREW_MODULE_PATH = $priorModulePath }
    if ($null -eq $priorProfilePath) { Remove-Item Env:\SPECREW_USER_PROFILE_PATH -ErrorAction SilentlyContinue } else { $env:SPECREW_USER_PROFILE_PATH = $priorProfilePath }
}

if ($script:Failures -gt 0) { Write-Host ("turn-token-reissue: {0} FAILED" -f $script:Failures); exit 1 }
Write-Host 'turn-token-reissue: all cases passed'
exit 0
