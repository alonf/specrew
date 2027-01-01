# Feature 207 E79 part B (the reviewer session's rulings, 12 Dec): A SKIPPED CHECK IS SAID, NOT HIDDEN.
# Measured on a downstream project: the hook dispatcher's shared 20 s budget killed the conformance check on every Stop once
# the agenda was confirmed, so the open workshop question was never moved on, and the owner's typed lens answer was refused as
# "the agenda is already confirmed" for forty minutes - a cause that was not true. The budget and the order stay as they are;
# what changes is that a check the dispatcher skipped or stopped leaves a record, and the next typed answer is told the truth.
#
# Part 1, through the real dispatcher with stub providers:
#   - a provider stopped at the budget, or skipped because the budget was spent before it, leaves a marker under
#     .specrew/runtime/skipped-providers/<provider>.json with the event, the session, the time, the reason, the budget and the
#     elapsed milliseconds;
#   - only a completed Stop of that same provider removes it: a completed prompt-time run of the same provider, or a completed
#     Stop of another provider, leaves it.
# Part 2, through the real handover provider at prompt time (the receipt-disclosure harness):
#   - with conformance's marker from this session, newer than the open question's record, a typed answer is not used, and the
#     turn says why in the refusal standard's form: what could not be done, that the human's answers are safe, one recovery
#     (ask the question again), asked before it is taken; no internal noun reaches the human;
#   - a marker from another session, one older than the question's record, or another provider's marker changes nothing: the
#     answer is recorded.
# Part 3 (feature 207 iteration 003 T022, FR-103), through the real dispatcher with stub providers of known duration:
#   - every hook run appends one line to .specrew/runtime/hook-timings.jsonl: the event, the host, the session, the whole
#     run's time, the time before the providers, each provider's id with its time and how it ended, the budget and whether
#     it was used up; ids, event names and numbers only; the file keeps its last 300 lines; a write that fails is one
#     warning and never fails the hook.
# Part 4 (feature 207 iteration 003 T030, FR-111), through the real dispatcher with stub providers, and the real handover
# provider at the message step:
#   - a provider stopped after printing the message's marker: the marker reaches the host and nothing else it wrote does;
#     a line that is not exactly the marker, and two different markers, are dropped with the rest; a provider that ends
#     with an exit code or completes is treated as before;
#   - the real provider prints the marker as its first line, ahead of what its long work has to say.
$ErrorActionPreference = 'Stop'
$script:Failures = 0
function Assert-True { param([bool]$Condition, [string]$Message) if ($Condition) { Write-Host ('  PASS: ' + $Message) } else { Write-Host ('  FAIL: ' + $Message); $script:Failures++ } }

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$dispatcher = Join-Path $repoRoot 'scripts/internal/specrew-hook-dispatcher.ps1'
$handoverProvider = Join-Path $repoRoot 'scripts/internal/specrew-handover-provider.ps1'
$storeSource = Join-Path $repoRoot 'extensions/specrew-speckit/scripts/workshop-authority-store.ps1'
. $storeSource
. (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
. (Join-Path $repoRoot 'scripts/internal/specrew-consumer-language.ps1')
$utf8 = [Text.UTF8Encoding]::new($false)
$tempPrefix = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
$roots = New-Object System.Collections.Generic.List[string]

# --- Part 1 helpers: one project, a catalog of stub providers, the real dispatcher ---
function New-DispatchProject {
    $proj = Join-Path ([IO.Path]::GetTempPath()) ('spm-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Path (Join-Path $proj '.specrew/runtime') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $proj '.specify/extensions/specrew-speckit/scripts') -Force | Out-Null
    $script:roots.Add($proj)
    return $proj
}
function Set-Providers {
    # $Rows: @(@{ id; speed = 'slow' | 'fast' }); each stub runs on Stop and UserPromptSubmit, in the order given.
    param([string]$Project, [object[]]$Rows)
    $order = 30
    $catalogRows = foreach ($row in $Rows) {
        $command = "stub-$($row.id).ps1"
        $body = if ($row.speed -eq 'slow') { 'Start-Sleep -Seconds 30; exit 0' } else { 'exit 0' }
        [IO.File]::WriteAllText((Join-Path $Project ".specify/extensions/specrew-speckit/scripts/$command"), $body, $script:utf8)
        @{ id = $row.id; kind = 'inject'; events = @('Stop', 'UserPromptSubmit'); order = $order; budget_share = 1.0; command = $command }
        $order += 10
    }
    [IO.File]::WriteAllText((Join-Path $Project '.specify/extensions/specrew-speckit/refocus-scopes.json'), (@{ schema_version = '1'; providers = @($catalogRows) } | ConvertTo-Json -Depth 6), $script:utf8)
}
function Invoke-Dispatch {
    param([string]$Project, [string]$Event, [int]$TimeoutSeconds = 0)
    $evt = @{ session_id = 'spm-session-1'; hook_event_name = $Event; cwd = $Project }
    if ($Event -eq 'UserPromptSubmit') { $evt['prompt'] = 'a typed line' }
    $eventFile = Join-Path $Project 'event.json'
    [IO.File]::WriteAllText($eventFile, ($evt | ConvertTo-Json -Compress), $script:utf8)
    $dispatcherArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $script:dispatcher, '-Event', $Event, '-HostKind', 'claude')
    if ($TimeoutSeconds -gt 0) { $dispatcherArgs += @('-ProviderTimeoutSeconds', [string]$TimeoutSeconds) }
    $p = Start-Process -FilePath 'pwsh' -ArgumentList $dispatcherArgs -WorkingDirectory $Project -NoNewWindow -PassThru -Wait `
        -RedirectStandardInput $eventFile -RedirectStandardOutput (Join-Path $Project 'd.out') -RedirectStandardError (Join-Path $Project 'd.err')
    return $p.ExitCode
}
function Get-Marker {
    param([string]$Project, [string]$Provider)
    $path = Join-Path $Project ".specrew/runtime/skipped-providers/$Provider.json"
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
    return (Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json)
}
function Test-MarkerShape {
    param($Marker, [string]$Provider, [string]$Event, [string]$Reason, [int]$BudgetMs)
    if ($null -eq $Marker) { return $false }
    foreach ($field in 'provider', 'event', 'session_id', 'time', 'reason', 'budget_ms', 'elapsed_ms') { if (-not $Marker.PSObject.Properties[$field]) { return $false } }
    $when = [DateTimeOffset]::MinValue
    $timeOk = ($Marker.time -is [datetime]) -or [DateTimeOffset]::TryParse([string]$Marker.time, [ref]$when)
    return ([string]$Marker.provider -ceq $Provider -and [string]$Marker.event -ceq $Event -and -not [string]::IsNullOrWhiteSpace([string]$Marker.session_id) -and
        $timeOk -and [string]$Marker.reason -ceq $Reason -and [int]$Marker.budget_ms -eq $BudgetMs -and [int]$Marker.elapsed_ms -ge 0)
}

# --- Part 2 helpers: the receipt-disclosure fixture, with the question's record time ---
function New-WorkshopFixture {
    param([datetime]$QuestionRecordedAt)
    $root = Join-Path ([IO.Path]::GetTempPath()) ('spr-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $feature = '001-mail-summary'
    foreach ($d in @('.specrew/handover', '.specrew/runtime/skipped-providers', '.specify/extensions/specrew-speckit/scripts', "specs/$feature/workshop")) {
        New-Item -ItemType Directory -Path (Join-Path $root $d) -Force | Out-Null
    }
    Copy-Item -LiteralPath $script:storeSource -Destination (Join-Path $root '.specify/extensions/specrew-speckit/scripts/workshop-authority-store.ps1') -Force
    Set-Content -LiteralPath (Join-Path $root '.specrew/config.yml') -Value 'version: 1' -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $root "specs/$feature/spec.md") -Value '# Mail Summary' -Encoding UTF8
    $controller = [ordered]@{ human_turn_contract = 'typed-turns-v1'; agenda_contract = 'complete-coverage-v1'; agenda_status = 'pending-confirmation'; selected = @('architecture-core'); workshop = @{} }
    [IO.File]::WriteAllText((Join-Path $root "specs/$feature/lens-applicability.json"), ($controller | ConvertTo-Json -Depth 8), $script:utf8)
    $question = [ordered]@{ schema = 'v3'; status = 'workshop-active'; scope = 'feature'; feature_ref = $feature; iteration_number = ''; lens = ''
        phase = 'product-domain'; agenda_status = 'pending-confirmation'; question = 'Who is this for?'; message_hash = ('a' * 64); artifact_path = ''
        recorded_at = $QuestionRecordedAt.ToUniversalTime().ToString('o') }
    [IO.File]::WriteAllText((Join-Path $root '.specrew/handover/workshop-question.json'), ($question | ConvertTo-Json -Depth 8), $script:utf8)
    $ctx = [ordered]@{ schema = 'v2'; session_state = [ordered]@{ active = $true; feature_ref = $feature; boundary_type = 'specify'; host = 'claude' } }
    [IO.File]::WriteAllText((Join-Path $root '.specrew/start-context.json'), ($ctx | ConvertTo-Json -Depth 8), $script:utf8)
    $script:roots.Add($root)
    return $root
}
function Set-Marker {
    param([string]$Root, [string]$Provider, [string]$Session, [datetime]$Time)
    $marker = [ordered]@{ provider = $Provider; event = 'Stop'; session_id = $Session; time = $Time.ToUniversalTime().ToString('o'); reason = 'timed-out'; budget_ms = 20000; elapsed_ms = 20000 }
    [IO.File]::WriteAllText((Join-Path $Root ".specrew/runtime/skipped-providers/$Provider.json"), ($marker | ConvertTo-Json -Compress), $script:utf8)
}
. (Join-Path $PSScriptRoot '../support/workshop-shown-question.ps1')
function Invoke-Handover { param([string]$Root, [string]$Reply, [string]$Session) $shown = Add-SpecrewTestShownQuestion -ProjectRoot $Root; return ((& pwsh -NoProfile -File $script:handoverProvider --project-root $Root --host-kind claude --source-event UserPromptSubmit --last-user-message $Reply --session-id $Session --transcript-path $shown 2>&1 | ForEach-Object { [string]$_ }) -join "`n") }
function Read-LastOutcome { param([string]$Root, [string]$Session) $p = Get-SpecrewWorkshopReceiptOutcomePath -ProjectRoot $Root -HostKind 'claude' -SessionId $Session; if (-not (Test-Path -LiteralPath $p)) { return $null }; return (Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json).last }
function Get-ReceiptCount { param([string]$Root) $p = Join-Path $Root '.specrew/runtime/workshop-authority.jsonl'; if (-not (Test-Path -LiteralPath $p)) { return 0 }; return @(Get-Content -LiteralPath $p | Where-Object { $_.Trim() }).Count }

Write-Host 'skipped-provider-marker'
try {
    Write-Host '  --- part 1: the dispatcher leaves a marker for a check it stopped or skipped ---'
    $p1 = New-DispatchProject
    Set-Providers -Project $p1 -Rows @(@{ id = 'conformance'; speed = 'slow' })
    $null = Invoke-Dispatch -Project $p1 -Event 'Stop' -TimeoutSeconds 1
    $m = Get-Marker $p1 'conformance'
    Assert-True (Test-MarkerShape -Marker $m -Provider 'conformance' -Event 'Stop' -Reason 'timed-out' -BudgetMs 1000) ("a check stopped at the budget leaves a marker with its event, session, time, reason, budget and elapsed time ($(if ($m) { $m | ConvertTo-Json -Compress } else { 'no marker' }))")

    $p2 = New-DispatchProject
    Set-Providers -Project $p2 -Rows @(@{ id = 'handover'; speed = 'slow' }, @{ id = 'conformance'; speed = 'fast' })
    $null = Invoke-Dispatch -Project $p2 -Event 'Stop' -TimeoutSeconds 1
    $mh = Get-Marker $p2 'handover'; $mc = Get-Marker $p2 'conformance'
    Assert-True ((Test-MarkerShape -Marker $mh -Provider 'handover' -Event 'Stop' -Reason 'timed-out' -BudgetMs 1000) -and (Test-MarkerShape -Marker $mc -Provider 'conformance' -Event 'Stop' -Reason 'budget-exhausted' -BudgetMs 1000)) ("a check skipped because the budget was spent before it leaves its own marker (handover: $(if ($mh) { $mh.reason } else { 'none' }); conformance: $(if ($mc) { $mc.reason } else { 'none' }))")

    Set-Providers -Project $p2 -Rows @(@{ id = 'conformance'; speed = 'fast' })
    $null = Invoke-Dispatch -Project $p2 -Event 'UserPromptSubmit'
    Assert-True ($null -ne (Get-Marker $p2 'conformance')) 'a completed prompt-time run of the same check leaves its marker'
    Set-Providers -Project $p2 -Rows @(@{ id = 'handover'; speed = 'fast' })
    $null = Invoke-Dispatch -Project $p2 -Event 'Stop'
    Assert-True ($null -ne (Get-Marker $p2 'conformance') -and $null -eq (Get-Marker $p2 'handover')) 'a completed Stop of another check leaves the marker, and removes that check''s own'
    Set-Providers -Project $p2 -Rows @(@{ id = 'conformance'; speed = 'fast' })
    $null = Invoke-Dispatch -Project $p2 -Event 'Stop'
    Assert-True ($null -eq (Get-Marker $p2 'conformance')) 'a completed Stop of the same check removes its marker'

    Write-Host '  --- part 2: a typed answer after a skipped check is told the truth ---'
    $asked = [datetime]::UtcNow.AddMinutes(-10)
    $reply = 'It is for support staff who read the shared inbox.'
    $r1 = New-WorkshopFixture -QuestionRecordedAt $asked
    Set-Marker -Root $r1 -Provider 'conformance' -Session 's-one' -Time $asked.AddMinutes(5)
    $out = Invoke-Handover -Root $r1 -Reply $reply -Session 's-one'
    $outcome = Read-LastOutcome $r1 's-one'
    Assert-True ((Get-ReceiptCount $r1) -eq 0 -and $null -ne $outcome -and [string]$outcome.reason -ceq 'question-check-skipped' -and [string]$outcome.status -ceq 'degraded' -and -not [bool]$outcome.consumed) ("after a skipped check, the typed answer is not used, and the cause is recorded as the skipped check (outcome: $(if ($outcome) { $outcome | ConvertTo-Json -Compress } else { 'none' }))")
    Assert-True ($out -match 'your last reply was not used as your workshop answer, because Specrew''s check of the last question did not finish in time, so the question was not recorded') 'the turn says what could not be done, and why'
    Assert-True ($out -match 'your earlier answers are unchanged' -and $out -match '(?i)your answer is safe' -and $out -match '(?i)offer to ask the question again' -and $out -match '(?i)only after they agree') 'it says the answers are safe, proposes one recovery, and asks before taking it'
    Assert-True ($out -notmatch '(?i)agenda is already confirmed|Specrew is broken|Specrew failed|bug') 'it gives no untrue cause and does not say Specrew is broken'
    $found = @(Get-SpecrewBannedConsumerNoun -Text $out)
    Assert-True ($found.Count -eq 0) ("no internal noun reaches the human ($($found -join ','))")

    $r2 = New-WorkshopFixture -QuestionRecordedAt $asked
    Set-Marker -Root $r2 -Provider 'conformance' -Session 's-other' -Time $asked.AddMinutes(5)
    $null = Invoke-Handover -Root $r2 -Reply $reply -Session 's-one'
    $r3 = New-WorkshopFixture -QuestionRecordedAt $asked
    Set-Marker -Root $r3 -Provider 'conformance' -Session 's-one' -Time $asked.AddMinutes(-5)
    $null = Invoke-Handover -Root $r3 -Reply $reply -Session 's-one'
    $r4 = New-WorkshopFixture -QuestionRecordedAt $asked
    Set-Marker -Root $r4 -Provider 'handover' -Session 's-one' -Time $asked.AddMinutes(5)
    $null = Invoke-Handover -Root $r4 -Reply $reply -Session 's-one'
    Assert-True ((Get-ReceiptCount $r2) -eq 1 -and (Get-ReceiptCount $r3) -eq 1 -and (Get-ReceiptCount $r4) -eq 1) ("a marker from another session, one older than the question, or another check's marker changes nothing: the answer is recorded (receipts: $(Get-ReceiptCount $r2), $(Get-ReceiptCount $r3), $(Get-ReceiptCount $r4))")
    Write-Host '  --- part 3 (iteration 003 T022, FR-103): every hook run records how long each part took ---'
    # Stub providers with a known duration or exit code, on Stop and UserPromptSubmit, in the order given.
    function Set-TimedProviders {
        param([string]$Project, [object[]]$Rows)
        $order = 30
        $catalogRows = foreach ($row in $Rows) {
            $command = "stub-$($row.id).ps1"
            [IO.File]::WriteAllText((Join-Path $Project ".specify/extensions/specrew-speckit/scripts/$command"), [string]$row.body, $script:utf8)
            @{ id = $row.id; kind = 'inject'; events = @('Stop', 'UserPromptSubmit'); order = $order; budget_share = 1.0; command = $command }
            $order += 10
        }
        [IO.File]::WriteAllText((Join-Path $Project '.specify/extensions/specrew-speckit/refocus-scopes.json'), (@{ schema_version = '1'; providers = @($catalogRows) } | ConvertTo-Json -Depth 6), $script:utf8)
    }
    function Get-TimingLines {
        param([string]$Project)
        $path = Join-Path $Project '.specrew/runtime/hook-timings.jsonl'
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return @() }
        return @([IO.File]::ReadAllLines($path) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    }
    function Get-LastTiming {
        param([string]$Project)
        $lines = @(Get-TimingLines $Project)
        if ($lines.Count -eq 0) { return $null }
        try { return ($lines[-1] | ConvertFrom-Json -ErrorAction Stop) } catch { return $null }
    }
    function Get-TimingProvider { param($Record, [string]$Id) if ($null -eq $Record) { return $null }; return (@($Record.providers) | Where-Object { [string]$_.id -ceq $Id } | Select-Object -First 1) }

    # 1. A turn end with two providers of known duration: one line, with each provider's time and how it ended.
    $t1 = New-DispatchProject
    Set-TimedProviders -Project $t1 -Rows @(@{ id = 'handover'; body = 'exit 0' }, @{ id = 'conformance'; body = 'Start-Sleep -Seconds 2; exit 0' })
    $exit1 = Invoke-Dispatch -Project $t1 -Event 'Stop'
    $rec1 = Get-LastTiming $t1
    $h1 = Get-TimingProvider $rec1 'handover'; $c1 = Get-TimingProvider $rec1 'conformance'
    Assert-True ($exit1 -eq 0 -and @(Get-TimingLines $t1).Count -eq 1 -and $null -ne $rec1) ("a turn end leaves one line in the hook's record of its times (lines $(@(Get-TimingLines $t1).Count))")
    Assert-True ($null -ne $rec1 -and [string]$rec1.event -ceq 'Stop' -and [string]$rec1.host -ceq 'claude' -and [string]$rec1.session_id -ceq 'spm-session-1' -and
        [int]$rec1.budget_ms -eq 45000 -and $rec1.budget_exhausted -is [bool] -and -not [bool]$rec1.budget_exhausted) 'the line names the event, the host, the session and the budget, and says the budget was not used up'
    Assert-True ($null -ne $h1 -and $null -ne $c1 -and @($rec1.providers).Count -eq 2 -and [string]@($rec1.providers)[0].id -ceq 'handover' -and
        [string]$h1.outcome -ceq 'completed' -and [string]$c1.outcome -ceq 'completed') 'it lists each provider in the order it ran, with how it ended'
    Assert-True ($null -ne $c1 -and $null -ne $h1 -and [int]$c1.ms -ge 2000 -and [int]$c1.ms -lt 30000 -and [int]$h1.ms -ge 0 -and [int]$h1.ms -lt [int]$c1.ms) ("the provider that takes two seconds is recorded with at least two seconds, and the quick one with less ($(if ($h1) { $h1.ms }) and $(if ($c1) { $c1.ms }) ms)")
    Assert-True ($null -ne $rec1 -and $null -ne $h1 -and $null -ne $c1 -and [int]$rec1.before_providers_ms -ge 0 -and
        [int]$rec1.total_ms -ge ([int]$rec1.before_providers_ms + [int]$h1.ms + [int]$c1.ms)) ("the whole run's time is at least the time before the providers plus the providers' times ($(if ($rec1) { $rec1.total_ms }) ms)")
    $when1 = [DateTimeOffset]::MinValue
    Assert-True ($null -ne $rec1 -and (($rec1.time -is [datetime]) -or [DateTimeOffset]::TryParse([string]$rec1.time, [ref]$when1))) 'the line carries the time of the run'

    # 2. Ids, event names and numbers only: no path and no text from the conversation.
    $raw1 = if (@(Get-TimingLines $t1).Count -gt 0) { [string]@(Get-TimingLines $t1)[-1] } else { '' }
    $allowedKeys = @('time', 'event', 'host', 'session_id', 'total_ms', 'before_providers_ms', 'budget_ms', 'budget_exhausted', 'providers')
    $keys1 = @(if ($null -ne $rec1) { $rec1.PSObject.Properties | ForEach-Object { [string]$_.Name } })
    $providerKeys1 = @(if ($null -ne $c1) { $c1.PSObject.Properties | ForEach-Object { [string]$_.Name } })
    Assert-True ($keys1.Count -eq $allowedKeys.Count -and @($keys1 | Where-Object { $_ -cnotin $allowedKeys }).Count -eq 0 -and
        (($providerKeys1 | Sort-Object) -join ',') -ceq 'id,ms,outcome') ("the line holds the named fields and no other ($($keys1 -join ','))")
    Assert-True ($raw1.Length -gt 0 -and -not $raw1.Contains((Split-Path -Leaf $t1)) -and $raw1 -notmatch '[\\/]') 'the line holds no path'

    # 3. Every event: the prompt step writes its line too, and the typed text is not in it.
    $exit3 = Invoke-Dispatch -Project $t1 -Event 'UserPromptSubmit'
    $lines3 = @(Get-TimingLines $t1); $rec3 = Get-LastTiming $t1
    Assert-True ($exit3 -eq 0 -and $lines3.Count -eq 2 -and $null -ne $rec3 -and [string]$rec3.event -ceq 'UserPromptSubmit' -and @($rec3.providers).Count -eq 2) ("the prompt step adds its own line (lines $($lines3.Count))")
    Assert-True ($lines3.Count -eq 2 -and -not ([string]$lines3[-1]).Contains('a typed line')) 'the line holds no text from the conversation'

    # 4. A provider stopped at the budget and one skipped for it: both are named, and the line says the budget was used up.
    $t4 = New-DispatchProject
    Set-TimedProviders -Project $t4 -Rows @(@{ id = 'handover'; body = 'Start-Sleep -Seconds 30; exit 0' }, @{ id = 'conformance'; body = 'exit 0' })
    $exit4 = Invoke-Dispatch -Project $t4 -Event 'Stop' -TimeoutSeconds 1
    $rec4 = Get-LastTiming $t4
    $h4 = Get-TimingProvider $rec4 'handover'; $c4 = Get-TimingProvider $rec4 'conformance'
    Assert-True ($exit4 -eq 0 -and $null -ne $h4 -and $null -ne $c4 -and [string]$h4.outcome -ceq 'timed-out' -and [int]$h4.ms -ge 900 -and
        [string]$c4.outcome -ceq 'budget-exhausted' -and [int]$c4.ms -eq 0) ("a provider stopped at the budget is recorded as timed out, and the one after it as skipped for the budget ($(if ($h4) { $h4.outcome }), $(if ($c4) { $c4.outcome }))")
    Assert-True ($null -ne $rec4 -and [int]$rec4.budget_ms -eq 1000 -and $rec4.budget_exhausted -is [bool] -and [bool]$rec4.budget_exhausted) 'the line carries the budget of that run and says it was used up'
    Assert-True ($null -ne (Get-Marker $t4 'handover') -and $null -ne (Get-Marker $t4 'conformance')) 'the record of a skipped provider is written as before'

    # 5. A provider that ends with an exit code is recorded with it.
    $t5 = New-DispatchProject
    Set-TimedProviders -Project $t5 -Rows @(@{ id = 'conformance'; body = 'exit 3' })
    $null = Invoke-Dispatch -Project $t5 -Event 'Stop'
    $c5 = Get-TimingProvider (Get-LastTiming $t5) 'conformance'
    Assert-True ($null -ne $c5 -and [string]$c5.outcome -ceq 'exited-3') ("a provider that ends with exit code 3 is recorded as such ($(if ($c5) { $c5.outcome }))")

    # 6. The file is bounded: it keeps its last 300 lines.
    $t6 = New-DispatchProject
    Set-TimedProviders -Project $t6 -Rows @(@{ id = 'conformance'; body = 'exit 0' })
    $old = 1..400 | ForEach-Object { '{"time":"2026-01-01T00:00:00.0000000+00:00","event":"Stop","host":"claude","session_id":"old-' + $_ + '","total_ms":1,"before_providers_ms":1,"budget_ms":45000,"budget_exhausted":false,"providers":[]}' }
    [IO.File]::WriteAllLines((Join-Path $t6 '.specrew/runtime/hook-timings.jsonl'), [string[]]$old, $utf8)
    $null = Invoke-Dispatch -Project $t6 -Event 'Stop'
    $lines6 = @(Get-TimingLines $t6); $rec6 = Get-LastTiming $t6
    Assert-True ($lines6.Count -eq 300 -and $null -ne $rec6 -and [string]$rec6.session_id -ceq 'spm-session-1' -and ([string]$lines6[0]).Contains('"old-102"')) ("the file keeps its last 300 lines, the new one last (lines $($lines6.Count))")

    # 7. A write that fails is one warning and never fails the hook.
    $t7 = New-DispatchProject
    Set-TimedProviders -Project $t7 -Rows @(@{ id = 'conformance'; body = 'exit 0' })
    New-Item -ItemType Directory -Path (Join-Path $t7 '.specrew/runtime/hook-timings.jsonl') -Force | Out-Null
    $exit7 = Invoke-Dispatch -Project $t7 -Event 'Stop'
    $err7 = if (Test-Path -LiteralPath (Join-Path $t7 'd.err') -PathType Leaf) { [string](Get-Content -LiteralPath (Join-Path $t7 'd.err') -Raw -Encoding UTF8) } else { '' }
    Assert-True ($exit7 -eq 0 -and @([regex]::Matches($err7, 'HOOK_TIMING')).Count -eq 1) ("a record that cannot be written is one warning, and the hook still ends with exit code 0 (exit $exit7, warnings $(@([regex]::Matches($err7, 'HOOK_TIMING')).Count))")

    Write-Host '  --- part 4: the message''s marker comes first, and it survives a provider that is stopped after printing it ---'
    # Feature 207 iteration 003 T030 (FR-111). The marker is the line by which the turn's end finds which message a typed
    # line belongs to. It was the provider's last line, printed after its long work, and a provider the dispatcher stopped
    # had all of its output dropped: on a very large conversation file the marker never reached the host, and the look-up
    # for the line then read the whole file at every later step.
    function Get-DispatchText {
        # Every string the dispatcher handed the host on stdout, whatever field the host's form puts it in.
        param([string]$Project)
        $path = Join-Path $Project 'd.out'
        $raw = if (Test-Path -LiteralPath $path -PathType Leaf) { [string](Get-Content -LiteralPath $path -Raw -Encoding UTF8) } else { '' }
        if ([string]::IsNullOrWhiteSpace($raw)) { return '' }
        $found = [System.Collections.Generic.List[string]]::new()
        $walk = {
            param($Node)
            if ($Node -is [string]) { $found.Add($Node) | Out-Null; return }
            if ($null -eq $Node -or $Node -is [ValueType]) { return }
            if ($Node -is [System.Collections.IEnumerable]) { foreach ($item in $Node) { & $walk $item }; return }
            foreach ($property in $Node.PSObject.Properties) { & $walk $property.Value }
        }
        try { & $walk ($raw | ConvertFrom-Json -ErrorAction Stop) } catch { $found.Add($raw) | Out-Null }
        return ($found -join "`n")
    }
    $eventId = '0123456789abcdef0123456789abcdef'
    $markerLine = "<!-- specrew-prompt-event: $eventId -->"
    $hang = 'Start-Sleep -Seconds 60; exit 0'

    # 4a. A provider prints its marker and one more line, and then hangs. The dispatcher stops it at the budget.
    $m1 = New-DispatchProject
    Set-TimedProviders -Project $m1 -Rows @(@{ id = 'handover'; body = "Write-Output '$markerLine'; Write-Output 'a line the stopped provider also wrote'; $hang" })
    $exitM1 = Invoke-Dispatch -Project $m1 -Event 'UserPromptSubmit' -TimeoutSeconds 6
    $textM1 = Get-DispatchText $m1
    Assert-True ($exitM1 -eq 0 -and @($textM1 -split '\r?\n') -ccontains $markerLine) 'a provider stopped after printing the marker: the marker reaches the host'
    Assert-True (-not $textM1.Contains('a line the stopped provider also wrote')) 'nothing else that provider wrote reaches the host'
    Assert-True (Test-MarkerShape -Marker (Get-Marker $m1 'handover') -Provider 'handover' -Event 'UserPromptSubmit' -Reason 'timed-out' -BudgetMs 6000) 'the provider is still recorded as stopped'

    # 4b. Only a line that is exactly the marker: a short id, upper-case hex, text before it or after it, and a marker
    # inside a longer line are not passed on.
    $m2 = New-DispatchProject
    $near = @("<!-- specrew-prompt-event: $($eventId.Substring(0, 31)) -->", "<!-- specrew-prompt-event: $($eventId.ToUpperInvariant()) -->", " $markerLine", "$markerLine and more", "said first $markerLine")
    Set-TimedProviders -Project $m2 -Rows @(@{ id = 'handover'; body = ((@($near | ForEach-Object { "Write-Output '$_'" }) -join '; ') + "; $hang") })
    $exitM2 = Invoke-Dispatch -Project $m2 -Event 'UserPromptSubmit' -TimeoutSeconds 6
    $textM2 = Get-DispatchText $m2
    Assert-True ($exitM2 -eq 0 -and -not $textM2.Contains('specrew-prompt-event')) 'a line that is not exactly the marker is dropped with the rest'

    # 4c. Two different markers from one stopped provider: neither is passed on, since no one message can own both.
    $m3 = New-DispatchProject
    $otherLine = "<!-- specrew-prompt-event: $('f' * 32) -->"
    Set-TimedProviders -Project $m3 -Rows @(@{ id = 'handover'; body = "Write-Output '$markerLine'; Write-Output '$otherLine'; $hang" })
    $exitM3 = Invoke-Dispatch -Project $m3 -Event 'UserPromptSubmit' -TimeoutSeconds 6
    Assert-True ($exitM3 -eq 0 -and -not (Get-DispatchText $m3).Contains('specrew-prompt-event')) 'two different markers from one stopped provider: neither is passed on'

    # 4d. Unchanged: a provider that ends with an exit code has all of its output dropped, and one that completes has all
    # of it passed on.
    $m4 = New-DispatchProject
    Set-TimedProviders -Project $m4 -Rows @(@{ id = 'handover'; body = "Write-Output '$markerLine'; exit 3" })
    $null = Invoke-Dispatch -Project $m4 -Event 'UserPromptSubmit'
    Assert-True (-not (Get-DispatchText $m4).Contains('specrew-prompt-event')) 'a provider that ends with an exit code has its output dropped, as before'
    $m5 = New-DispatchProject
    Set-TimedProviders -Project $m5 -Rows @(@{ id = 'handover'; body = "Write-Output '$markerLine'; Write-Output 'a line of a provider that completed'; exit 0" })
    $null = Invoke-Dispatch -Project $m5 -Event 'UserPromptSubmit'
    $textM5 = Get-DispatchText $m5
    Assert-True (@($textM5 -split '\r?\n') -ccontains $markerLine -and $textM5.Contains('a line of a provider that completed')) 'a provider that completes has all of its output passed on, as before'

    # 4e. The real provider at the message step: the marker is its first line, ahead of what its long work has to say.
    $r5 = New-WorkshopFixture -QuestionRecordedAt $asked
    Set-Marker -Root $r5 -Provider 'conformance' -Session 's-five' -Time $asked.AddMinutes(5)
    $shown5 = Add-SpecrewTestShownQuestion -ProjectRoot $r5
    $lines5 = @(& pwsh -NoProfile -File $script:handoverProvider --project-root $r5 --host-kind claude --source-event UserPromptSubmit --last-user-message $reply --session-id 's-five' --transcript-path $shown5 --message-id 'message-five' 2>$null |
            ForEach-Object { [string]$_ } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    $markerAt = @(0..([Math]::Max(0, $lines5.Count - 1)) | Where-Object { $lines5.Count -gt 0 -and $lines5[$_] -cmatch '^<!-- specrew-prompt-event: [0-9a-f]{32} -->$' })
    Assert-True ($lines5.Count -ge 2 -and $markerAt.Count -eq 1) ("the real provider prints one marker and has more to say (lines $($lines5.Count), markers $($markerAt.Count))")
    Assert-True ($markerAt.Count -eq 1 -and $markerAt[0] -eq 0) ("the marker is the provider's first line (it is line $(if ($markerAt.Count -eq 1) { $markerAt[0] + 1 } else { 'none' }) of $($lines5.Count))")
}
finally {
    foreach ($r in $roots) {
        if ([IO.Path]::GetFullPath($r).StartsWith($tempPrefix, [StringComparison]::OrdinalIgnoreCase)) { Remove-Item -LiteralPath $r -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
if ($script:Failures) { throw "skipped-provider-marker: $script:Failures failures" }
Write-Host 'skipped-provider-marker: all assertions passed'
