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
}
finally {
    foreach ($r in $roots) {
        if ([IO.Path]::GetFullPath($r).StartsWith($tempPrefix, [StringComparison]::OrdinalIgnoreCase)) { Remove-Item -LiteralPath $r -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
if ($script:Failures) { throw "skipped-provider-marker: $script:Failures failures" }
Write-Host 'skipped-provider-marker: all assertions passed'
