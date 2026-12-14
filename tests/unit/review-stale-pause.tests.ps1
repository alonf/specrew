# specrew-test-home: not-a-writer - temp projects only; runs the bootstrap readers, the classifier and the prompt-event router in this process (no hook deployer, no specrew-update)
# Feature 207 E100 (the reviewer session's rulings, 14 Dec): A REVIEW STOP THAT IS HISTORY DOES NOT WAIT FOR AN ANSWER.
#
# The bootstrap reader of "which review stop waits" (Get-SpecrewPendingPauseIdentity) took the newest unanswered
# pending-pause.json across every campaign of the branch's feature, and counted a pause answered only by a
# pause-decision.json beside it, or for kinds a and d by a later reset or allowed reviewer. On a downstream project 31 old
# pauses with no stop_kind (written before Specrew kept one) therefore read as waiting: a typed stop line bound to a
# review run that ended a week earlier, and the E99 refusal told the human an open review stop was waiting.
#
# The rule now, in the bootstrap reader:
#   1. Only the active campaign: start-context session_state feature_ref plus iteration_number, the iteration matched by
#      number ("004", "4" and "i004" all find -i004; "4" never finds -i014). With no session iteration, the feature's
#      highest-iteration campaign. An explicit -CampaignId still wins.
#   2. Only the newest pause in that campaign, and only when no later run exists in it (a run folder whose earliest fact
#      is after the pause).
#   3. Closed, for every stop kind and for a pause with no kind, by a pause-decision.json beside it or by any reset in the
#      campaign observed after it; kind d also by a later allowed reviewer.
# "Not waiting" only narrows: a stop line with no stop waiting is refused with reason no-stop-waiting and records nothing;
# `stop the review here` keeps the maintainer's 2026-11-09 halt (recorded unbound, landed on the active campaign); a
# boundary verdict reaches the waiting crossing exactly as before; free text stays not-an-act and silent.
#
# Mutations that turn this file red: drop the reset-closes rule (P1, P2, P6, P7, P9, P9b); drop the later-run check (P3);
# drop the iteration scope (P4, P4c-14); fall back feature-wide (P4d, P5b); bind across features (P4e); let a reset resolve the ambiguity across features (P4f); let a later run resolve it (P4g); match the iteration as a substring (P4c-14); take the newest pause instead of the
# highest iteration with no session iteration (P5b); keep no-pending-crossing for a stop line (P6r, P6, P9); drop the
# "what is waiting" clause (P9b).
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
. (Join-Path $repoRoot 'extensions\specrew-speckit\scripts\shared-governance.ps1')
Get-ChildItem (Join-Path $repoRoot 'scripts\internal\bootstrap\*.ps1') | ForEach-Object { . $_.FullName }
$savedModulePath = $env:SPECREW_MODULE_PATH
$env:SPECREW_MODULE_PATH = $repoRoot
$script:failCount = 0
$script:roots = @()
$script:Utf8 = [Text.UTF8Encoding]::new($false)
$script:T0 = [DateTimeOffset]::UtcNow.AddDays(-1)
$script:Finding = 'finding-0123456789abcdef'
function Write-Pass { param([string]$Message) Write-Host "PASS: $Message" -ForegroundColor Green }
function Write-Fail { param([string]$Message) Write-Host "FAIL: $Message" -ForegroundColor Red; $script:failCount++ }
function Assert-True { param([bool]$Condition, [string]$Message) if ($Condition) { Write-Pass $Message } else { Write-Fail $Message } }
function At { param([double]$Hours) return $script:T0.AddHours($Hours).ToString('o') }

function New-StaleFixture {
    # A governed project at tasks on branch main (so the branch names no feature), feature 001-feat.
    param([AllowEmptyString()][string]$Iteration = '001', [switch]$NoSession)
    $root = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ("rsp-{0}" -f [guid]::NewGuid().ToString('N').Substring(0, 10))))
    $script:roots += $root
    $feature = Join-Path $root 'specs\001-feat'
    New-Item -ItemType Directory -Force -Path (Join-Path $root '.specrew\runtime'), (Join-Path $feature 'iterations\001\quality') | Out-Null
    Set-Content -LiteralPath (Join-Path $feature 'spec.md') -Value "# Feature Specification: Feat`n`nBody." -Encoding UTF8
    foreach ($rel in @('plan.md', 'state.md', 'quality\hardening-gate.md')) {
        Set-Content -LiteralPath (Join-Path $feature ('iterations\001\' + $rel)) -Value ("# {0}`n`n**Status**: fixture" -f $rel) -Encoding UTF8
    }
    Set-Content -LiteralPath (Join-Path $feature 'tasks.md') -Value "# Tasks`n`n- [ ] T001 fixture" -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $root '.gitignore') -Value ".specrew/`n" -Encoding UTF8
    & git -C $root init -q -b main
    & git -C $root config user.email 't@t'
    & git -C $root config user.name 't'
    & git -C $root add -A
    & git -C $root commit -q -m fixture
    $head = ([string](& git -C $root rev-parse HEAD)).Trim()
    $session = [ordered]@{ active = $true; boundary_type = 'tasks'; feature_ref = '001-feat'; feature_path = $feature; host = 'claude'; auth_commit_hash = $head; recorded_at = '2026-08-29T00:00:00Z' }
    if (-not [string]::IsNullOrWhiteSpace($Iteration)) { $session['iteration_number'] = $Iteration }
    $ctx = [ordered]@{
        schema = 'v2'; feature_path = $feature
        session_state = $session
        boundary_enforcement = [ordered]@{
            enabled = $true; last_authorized_boundary = 'tasks'; pending_next_boundary = $null
            policy_classes = [ordered]@{
                specify = 'human-judgment-required'; clarify = 'human-judgment-required'; plan = 'human-judgment-required'; tasks = 'human-judgment-required'
                'before-implement' = 'human-judgment-required'; 'review-signoff' = 'human-judgment-required'; retro = 'human-judgment-required'
                'iteration-closeout' = 'human-judgment-required'; 'feature-closeout' = 'human-judgment-required'
            }
            verdict_history = @(); bypass_history = @()
        }
        generated_at_utc = '2026-08-29T00:00:00Z'
    }
    if ($NoSession) { $ctx.Remove('session_state') }
    [IO.File]::WriteAllText((Join-Path $root '.specrew\start-context.json'), ($ctx | ConvertTo-Json -Depth 12), $script:Utf8)
    return [pscustomobject]@{ Root = $root; Head = $head }
}
function Get-CampaignDir { param([string]$Root, [string]$Suffix, [string]$Feature = '001-feat') return (Join-Path $Root ('.specrew\review\authority\campaigns\cmp-' + $Feature + '-i' + $Suffix)) }
function Write-Json { param([string]$Path, $Object) [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path)) | Out-Null; [IO.File]::WriteAllText($Path, ($Object | ConvertTo-Json -Depth 8), $script:Utf8) }
function Add-Pause {
    param([string]$Root, [string]$Suffix = '001', [string]$Run, [string]$At, [AllowEmptyString()][string]$Kind = 'b-dispute-or-defer', [string]$Feature = '001-feat')
    $fact = [ordered]@{ schema_version = '1.0'; fact_type = 'review-pending-pause'; campaign_id = ('cmp-' + $Feature + '-i' + $Suffix); run_id = $Run; target_digest = ('sha256:' + ('a' * 64)); observed_at = $At }
    if (-not [string]::IsNullOrWhiteSpace($Kind)) { $fact['stop_kind'] = $Kind }
    Write-Json (Join-Path (Get-CampaignDir $Root $Suffix $Feature) ('runs\' + $Run + '\pending-pause.json')) $fact
}
function Add-RunFact { param([string]$Root, [string]$Suffix = '001', [string]$Run, [string]$At, [string]$Feature = '001-feat')
    Write-Json (Join-Path (Get-CampaignDir $Root $Suffix $Feature) ('runs\' + $Run + '\requested.json')) ([ordered]@{ schema_version = '1.0'; fact_type = 'review-run-requested'; run_id = $Run; observed_at = $At })
}
function Add-Reset { param([string]$Root, [string]$Suffix = '001', [string]$At, [switch]$NoTurn, [string]$Feature = '001-feat')
    $id = 'reset-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
    $fact = [ordered]@{ schema_version = '1.0'; fact_type = 'round-budget-reset'; campaign_id = ('cmp-' + $Feature + '-i' + $Suffix); reset_id = $id; authority_kind = 'human'; authorized_by = 'maintainer'; reason = ''; observed_at = $At }
    if (-not $NoTurn) { $fact['turn_identity'] = 'turn-' + [guid]::NewGuid().ToString('N').Substring(0, 8) }
    Write-Json (Join-Path (Get-CampaignDir $Root $Suffix $Feature) ('budget-resets\' + $id + '.json')) $fact
}
function Get-Waiting { param([string]$Root) return (Get-SpecrewPendingPauseIdentity -ProjectRoot $Root) }
function Send-Prompt { param([string]$Root, [string]$Text)
    return (Update-SpecrewRollingHandover -ProjectRoot $Root -HostKind 'claude' -Source 'UserPromptSubmit' -LastUserMessage $Text -TurnOrigin 'typed-user' `
            -SessionId 'rsp-session' -MessageId ('prompt-' + [guid]::NewGuid().ToString('N').Substring(0, 12)) -MessageIdentity 'declared' -NowUtc ([DateTimeOffset]::UtcNow.ToString('o')))
}
function Get-Visible { param($Result) if ($null -ne $Result -and $Result.PSObject.Properties['visible']) { return [string]$Result.visible } return '' }
function Get-DropRows { param([string]$Root)
    $j = Join-Path $Root '.specrew\runtime\authority-capture-drops.jsonl'
    if (-not (Test-Path -LiteralPath $j)) { return @() }
    return @(Get-Content -LiteralPath $j | ForEach-Object { $_ | ConvertFrom-Json } | Where-Object { [string]$_.event -ceq 'authority-phrase-not-recorded' })
}
function Get-StopAnswerFiles { param([string]$Root)
    $d = Join-Path $Root '.specrew\review\stop-answer'
    if (-not (Test-Path -LiteralPath $d)) { return @() }
    return @(Get-ChildItem -LiteralPath $d -Recurse -File -Filter '*.json')
}
function Read-Enforcement { param([string]$Root) return (Get-Content -LiteralPath (Join-Path $Root '.specrew\start-context.json') -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 12).boundary_enforcement }
function New-Turn { param([string]$Text) return [pscustomobject]@{ host = 'claude'; message_id = ('m-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); message_identity = 'declared'; origin = 'typed-user'; text = $Text } }
$noStopLine = 'no review stop is waiting for an answer now'

try {
    Write-Host 'P1 (the 7 Dec shape): a pause with no stop_kind, resets before and after it, no later run: not waiting'
    $p1 = New-StaleFixture
    Add-Reset $p1.Root -At (At -1)
    Add-Pause $p1.Root -Run 'run-dec7' -At (At 0) -Kind ''
    Add-Reset $p1.Root -At (At 1)
    Add-Reset $p1.Root -At (At 2)
    Assert-True ($null -eq (Get-Waiting $p1.Root)) 'the reader returns no waiting pause'
    Assert-True ($null -eq (Get-SpecrewTypedActPendingState -ProjectRoot $p1.Root).Pause) 'and the classifier''s pending state holds no Pause'

    foreach ($kind in @('b-dispute-or-defer', 'c-judgment', '')) {
        $label = if ($kind) { $kind } else { 'no stop_kind' }
        Write-Host "P2 ($label): a pause, then a reset in its campaign: not waiting"
        $p2 = New-StaleFixture
        Add-Pause $p2.Root -Run 'run-p2' -At (At 0) -Kind $kind
        Add-Reset $p2.Root -At (At 1)
        Assert-True ($null -eq (Get-Waiting $p2.Root)) "a later reset closes the $label stop"
    }

    Write-Host 'P3: a later run in the campaign supersedes the pause'
    $p3 = New-StaleFixture
    Add-RunFact $p3.Root -Run 'run-p3a' -At (At -1)
    Add-Pause $p3.Root -Run 'run-p3a' -At (At 0)
    Add-RunFact $p3.Root -Run 'run-p3b' -At (At 1)
    Assert-True ($null -eq (Get-Waiting $p3.Root)) 'a run started after the pause means the pause is history'

    Write-Host 'P4: an older iteration''s campaign with an unanswered pause, the session on a newer iteration: not waiting'
    $p4 = New-StaleFixture -Iteration '002'
    Add-Pause $p4.Root -Suffix '001' -Run 'run-p4' -At (At 0)
    [IO.Directory]::CreateDirectory((Get-CampaignDir $p4.Root '002')) | Out-Null
    Assert-True ($null -eq (Get-Waiting $p4.Root)) 'the i001 pause does not wait while the session is on iteration 002'

    Write-Host 'P4b: session iteration 004, a newer i005 campaign holding only a reset: the reader uses i004'
    $p4b = New-StaleFixture -Iteration '004'
    Add-Pause $p4b.Root -Suffix '004' -Run 'run-p4b' -At (At 0)
    Add-Reset $p4b.Root -Suffix '005' -At (At 2)
    $w4b = Get-Waiting $p4b.Root
    Assert-True ($null -ne $w4b -and [string]$w4b.run_id -ceq 'run-p4b' -and [string]$w4b.campaign_id -ceq 'cmp-001-feat-i004') 'the i004 pause waits; the i005 reset does not close it'

    foreach ($form in @('4', 'i004', '004')) {
        Write-Host "P4c: session iteration '$form' finds the -i004 campaign"
        $p4c = New-StaleFixture -Iteration $form
        Add-Pause $p4c.Root -Suffix '004' -Run 'run-p4c' -At (At 0)
        $w4c = Get-Waiting $p4c.Root
        Assert-True ($null -ne $w4c -and [string]$w4c.run_id -ceq 'run-p4c') "'$form' matches -i004 by number"
    }
    Write-Host 'P4c-14: session iteration 4 never finds the -i014 campaign'
    $p4d = New-StaleFixture -Iteration '4'
    Add-Pause $p4d.Root -Suffix '014' -Run 'run-p4d' -At (At 0)
    Assert-True ($null -eq (Get-Waiting $p4d.Root)) '"4" does not match -i014'
    $p4e = New-StaleFixture -Iteration '14'
    Add-Pause $p4e.Root -Suffix '014' -Run 'run-p4e' -At (At 0)
    $w4e = Get-Waiting $p4e.Root
    Assert-True ($null -ne $w4e -and [string]$w4e.run_id -ceq 'run-p4e') 'and "14" does'

    Write-Host 'P4d (guard): no session, two campaigns of the feature each with an unanswered pause: only the highest iteration''s'
    $p4f = New-StaleFixture -NoSession
    Add-Pause $p4f.Root -Suffix '002' -Run 'run-p4d-i002' -At (At 0)
    Add-Pause $p4f.Root -Suffix '001' -Run 'run-p4d-i001' -At (At 1)
    $w4f = Get-Waiting $p4f.Root
    Assert-True ($null -eq $w4f -or [string]$w4f.run_id -ceq 'run-p4d-i002') "never the older campaign's pause (got '$(if ($w4f) { $w4f.run_id })')"

    Write-Host 'P4e: no feature resolves, two features'' campaigns at one iteration each hold an unanswered pause: nothing waits'
    $p4g = New-StaleFixture -NoSession
    Add-Pause $p4g.Root -Suffix '001' -Run 'run-p4e-x' -At (At 0)
    Add-Pause $p4g.Root -Suffix '001' -Run 'run-p4e-y' -At (At 1) -Feature '002-other'
    Assert-True ($null -eq (Get-Waiting $p4g.Root)) 'two features'' stops are ambiguous: nothing waits'
    $null = Send-Prompt $p4g.Root "drop finding $script:Finding"
    $r4g = @(Get-DropRows $p4g.Root)
    Assert-True (@(Get-StopAnswerFiles $p4g.Root).Count -eq 0 -and $r4g.Count -eq 1 -and [string]$r4g[0].reason -ceq 'no-stop-waiting') "a stop line binds to neither and is refused with no-stop-waiting (got $(@($r4g | ForEach-Object { $_.reason }) -join ','))"

    Write-Host 'P4f: no feature, X has an open stop, Y''s newer stop is closed only by a turn-less reset: nothing waits'
    $p4h = New-StaleFixture -NoSession
    Add-Pause $p4h.Root -Suffix '001' -Run 'run-p4f-x' -At (At 0)
    Add-Pause $p4h.Root -Suffix '001' -Run 'run-p4f-y' -At (At 1) -Feature '002-other'
    Add-Reset $p4h.Root -Suffix '001' -At (At 2) -NoTurn -Feature '002-other'
    Assert-True ($null -eq (Get-Waiting $p4h.Root)) 'a reset alone does not resolve the ambiguity across features'
    $null = Send-Prompt $p4h.Root "drop finding $script:Finding"
    $r4h = @(Get-DropRows $p4h.Root)
    Assert-True (@(Get-StopAnswerFiles $p4h.Root).Count -eq 0 -and $r4h.Count -eq 1 -and [string]$r4h[0].reason -ceq 'no-stop-waiting') "a stop line is refused with no-stop-waiting, never bound to X (got $(@($r4h | ForEach-Object { $_.reason }) -join ','))"
    Write-Host 'P4g: no feature, X has an open stop, Y''s stop is superseded only by a later run folder: nothing waits'
    $p4i = New-StaleFixture -NoSession
    Add-Pause $p4i.Root -Suffix '001' -Run 'run-p4g-x' -At (At 0)
    Add-Pause $p4i.Root -Suffix '001' -Run 'run-p4g-y' -At (At 1) -Feature '002-other'
    Add-RunFact $p4i.Root -Suffix '001' -Run 'run-p4g-y2' -At (At 2) -Feature '002-other'
    Assert-True ($null -eq (Get-Waiting $p4i.Root)) 'a later run alone does not resolve the ambiguity across features'
    $null = Send-Prompt $p4i.Root "drop finding $script:Finding"
    $r4i = @(Get-DropRows $p4i.Root)
    Assert-True (@(Get-StopAnswerFiles $p4i.Root).Count -eq 0 -and $r4i.Count -eq 1 -and [string]$r4i[0].reason -ceq 'no-stop-waiting') "a stop line is refused with no-stop-waiting, never bound to X (got $(@($r4i | ForEach-Object { $_.reason }) -join ','))"
    Write-Host 'P5 (guard): a genuinely waiting pause - newest run, active campaign, nothing later - waits, with its kind'
    $p5 = New-StaleFixture
    Add-Reset $p5.Root -At (At -2)
    Add-RunFact $p5.Root -Run 'run-p5' -At (At -1)
    Add-Pause $p5.Root -Run 'run-p5' -At (At 0) -Kind 'c-judgment'
    $w5 = Get-Waiting $p5.Root
    Assert-True ($null -ne $w5 -and [string]$w5.run_id -ceq 'run-p5' -and [string]$w5.stop_kind -ceq 'c-judgment') 'the reader returns it'
    $s5 = Get-SpecrewTypedActPendingState -ProjectRoot $p5.Root
    Assert-True ($null -ne $s5.Pause -and [string]$s5.Pause.Kind -ceq 'c-judgment' -and [string]$s5.Pause.Id -ceq 'run-p5') 'and the classifier''s pending state carries it'

    Write-Host 'P5b: with no session iteration, the feature''s highest-iteration campaign is the one read'
    $p5b = New-StaleFixture -Iteration ''
    Add-Pause $p5b.Root -Suffix '002' -Run 'run-p5b-new-iteration' -At (At 0)
    Add-Pause $p5b.Root -Suffix '001' -Run 'run-p5b-old-iteration' -At (At 1)
    $w5b = Get-Waiting $p5b.Root
    Assert-True ($null -ne $w5b -and [string]$w5b.run_id -ceq 'run-p5b-new-iteration') 'the i002 pause, not the newer pause of the older iteration'

    Write-Host 'P6r: the classifier names a stop line with no stop waiting no-stop-waiting; free text stays silent'
    $nothing = [pscustomobject]@{ Crossing = $null; Pause = $null; WorkshopQuestion = $null; PreBudgetReviewActs = $true }
    foreach ($line in @("drop finding $script:Finding", "fix finding $script:Finding", "defer finding $script:Finding to iteration 005", 'allow reviewer codex')) {
        $a = Resolve-SpecrewTypedAct -Turn (New-Turn $line) -Pending $nothing -RecordedIdentities @()
        Assert-True ([string]$a.Kind -ceq 'none' -and [string]$a.Reason -ceq 'no-stop-waiting' -and [bool]$a.Report) "'$line': none, no-stop-waiting, reported (got $($a.Kind)/$($a.Reason)/$($a.Report))"
    }
    $free = Resolve-SpecrewTypedAct -Turn (New-Turn 'I think the second option reads better') -Pending $nothing -RecordedIdentities @()
    Assert-True ([string]$free.Kind -ceq 'none' -and [string]$free.Reason -ceq 'not-an-act' -and -not [bool]$free.Report) "free text: not-an-act, not reported (got $($free.Kind)/$($free.Reason)/$($free.Report))"

    Write-Host 'P6: a stop line typed while only a closed stop exists records nothing and says no review stop is waiting'
    $p6 = New-StaleFixture
    Add-Pause $p6.Root -Run 'run-p6' -At (At 0)
    Add-Reset $p6.Root -At (At 1)
    $v6 = Get-Visible (Send-Prompt $p6.Root "drop finding $script:Finding")
    Assert-True (@(Get-StopAnswerFiles $p6.Root).Count -eq 0) 'no stop answer is written (not bound to the closed run)'
    $r6 = @(Get-DropRows $p6.Root)
    Assert-True ($r6.Count -eq 1 -and [string]$r6[0].reason -ceq 'no-stop-waiting') "one not-recorded row, reason no-stop-waiting (got $(@($r6 | ForEach-Object { $_.reason }) -join ','))"
    Assert-True ($v6.Contains($noStopLine) -and $v6.Contains("'drop finding $script:Finding'") -and $v6 -match 'not recorded' -and $v6.Contains('Nothing you wrote is lost.') -and -not $v6.Contains('what is waiting')) "the human reads the plain line (got '$v6')"

    Write-Host 'P7: "stop the review here" with only the 7 Dec stale pause keeps the 2026-11-09 halt, never bound to the stale run'
    $p7 = New-StaleFixture
    Add-Pause $p7.Root -Run 'run-dec7' -At (At 0) -Kind ''
    Add-Reset $p7.Root -At (At 1)
    $null = Send-Prompt $p7.Root 'stop the review here'
    $here = Join-Path $p7.Root '.specrew\review\pause-decision\stop-here.json'
    $f7 = if (Test-Path -LiteralPath $here) { Get-Content -LiteralPath $here -Raw | ConvertFrom-Json } else { $null }
    Assert-True ($null -ne $f7) 'the halt is recorded (maintainer ruling 2026-11-09 unchanged)'
    Assert-True ($null -ne $f7 -and [string]$f7.run_id -ceq '' -and [string]$f7.campaign_id -ceq '') "unbound, as with no stop open (got run '$(if ($f7) { $f7.run_id })', campaign '$(if ($f7) { $f7.campaign_id })')"
    Assert-True (@(Get-DropRows $p7.Root).Count -eq 0) 'and no not-recorded report'

    Write-Host 'P8 (guard): a stop answer to a genuinely waiting stop binds as today'
    $p8 = New-StaleFixture
    Add-Reset $p8.Root -At (At -1)
    Add-Pause $p8.Root -Run 'run-p8' -At (At 0)
    $null = Send-Prompt $p8.Root "drop finding $script:Finding"
    $s8 = @(Get-StopAnswerFiles $p8.Root | Where-Object { $_.Name -ne 'captures.jsonl' })
    $f8 = if ($s8.Count -eq 1) { Get-Content -LiteralPath $s8[0].FullName -Raw | ConvertFrom-Json } else { $null }
    Assert-True ($null -ne $f8 -and [string]$f8.run_id -ceq 'run-p8' -and [string]$f8.answer -ceq 'drop') "bound to run-p8 (files: $($s8.Count))"
    Assert-True (@(Get-DropRows $p8.Root).Count -eq 0) 'and nothing is reported'

    Write-Host 'P9: a reset with no turn_identity closes a stop; the typed line is refused, never bound elsewhere'
    $p9 = New-StaleFixture
    Add-Pause $p9.Root -Run 'run-p9' -At (At 0)
    Add-Reset $p9.Root -At (At 1) -NoTurn
    $null = Send-Prompt $p9.Root "fix finding $script:Finding"
    Assert-True (@(Get-StopAnswerFiles $p9.Root).Count -eq 0) 'no stop answer'
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $p9.Root '.specrew\review\pause-decision'))) 'no pause decision'
    $e9 = Read-Enforcement $p9.Root
    Assert-True (@($e9.verdict_history).Count -eq 0 -and [string]$e9.last_authorized_boundary -ceq 'tasks') 'no verdict, the boundary unchanged'
    $r9 = @(Get-DropRows $p9.Root)
    Assert-True ($r9.Count -eq 1 -and [string]$r9[0].reason -ceq 'no-stop-waiting') "refused with no-stop-waiting (got $(@($r9 | ForEach-Object { $_.reason }) -join ','))"

    Write-Host 'P9b: a crossing waits and the stale stop is closed: a stop line never lands on the crossing, and the refusal names what waits'
    $p9b = New-StaleFixture
    $scope = Set-SpecrewPendingBoundaryCrossingScope -ProjectRoot $p9b.Root -WorkingBoundary 'tasks' -BoundaryCommitHash $p9b.Head -RecordedAt (At -3) -OpenNextCrossingWhenBoundaryAuthorized 2>$null
    $to9 = [string](Read-Enforcement $p9b.Root).pending_next_boundary
    Assert-True ($null -ne $scope -and -not [string]::IsNullOrWhiteSpace($to9)) "fixture: a crossing from tasks waits (to '$to9')"
    Add-Pause $p9b.Root -Run 'run-p9b' -At (At 0)
    Add-Reset $p9b.Root -At (At 1) -NoTurn
    $v9b = Get-Visible (Send-Prompt $p9b.Root "drop finding $script:Finding")
    $e9b = Read-Enforcement $p9b.Root
    Assert-True ([string]$e9b.pending_next_boundary -ceq $to9 -and @($e9b.verdict_history).Count -eq 0 -and [string]$e9b.last_authorized_boundary -ceq 'tasks') 'the crossing still waits, unanswered'
    Assert-True (@(Get-StopAnswerFiles $p9b.Root).Count -eq 0) 'no stop answer'
    $r9b = @(Get-DropRows $p9b.Root)
    Assert-True ($r9b.Count -eq 1 -and [string]$r9b[0].reason -ceq 'no-stop-waiting') "refused with no-stop-waiting (got $(@($r9b | ForEach-Object { $_.reason }) -join ','))"
    $clause = "what is waiting is the boundary crossing for tasks -> $to9."
    Assert-True ($v9b.Contains($noStopLine) -and $v9b.Contains($clause) -and $v9b.IndexOf($clause) -lt $v9b.IndexOf('Nothing you wrote is lost.')) "the line names the waiting crossing before 'Nothing you wrote is lost.' (got '$v9b')"

    Write-Host 'P9c: a crossing waits and the stale stop is closed: the verdict line still binds the crossing'
    $verdictLine = "approved for $to9"
    $a9c = Resolve-SpecrewTypedAct -Turn (New-Turn $verdictLine) -Pending (Get-SpecrewTypedActPendingState -ProjectRoot $p9b.Root) -RecordedIdentities @()
    Assert-True ([string]$a9c.Kind -ceq 'boundary-verdict' -and [string]$a9c.Target -ceq "tasks->$to9") "'$verdictLine' binds tasks->$to9 on the real stores (got $($a9c.Kind) '$($a9c.Target)')"
    Add-Pause $p9b.Root -Run 'run-p9c-live' -At (At 3)
    $a9c2 = Resolve-SpecrewTypedAct -Turn (New-Turn $verdictLine) -Pending (Get-SpecrewTypedActPendingState -ProjectRoot $p9b.Root) -RecordedIdentities @()
    Assert-True ([string]$a9c2.Kind -ceq 'boundary-verdict' -and [string]$a9c2.Target -ceq "tasks->$to9") 'and the same with a live stop waiting beside the crossing'
}
finally {
    $env:SPECREW_MODULE_PATH = $savedModulePath
    foreach ($r in $script:roots) { if (Test-Path -LiteralPath $r) { Remove-Item -LiteralPath $r -Recurse -Force -ErrorAction SilentlyContinue } }
}
Write-Host ''
if ($script:failCount -gt 0) { Write-Host "review-stale-pause: $($script:failCount) failure(s)" -ForegroundColor Red; exit 1 }
Write-Host 'review-stale-pause: all pass' -ForegroundColor Green
exit 0
