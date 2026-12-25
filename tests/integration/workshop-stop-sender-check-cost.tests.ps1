# Feature 207 E79 (the reviewer session's ruling, 04:17 local, 12 Dec): A WORKSHOP STOP READS THE TRANSCRIPT ONCE.
# Measured on a downstream project: once the agenda was confirmed, every Stop's conformance provider was killed by the hook
# dispatcher's shared 20 s budget (handover runs first), so the workshop question record stayed at the agenda phase and the
# owner's lens answer was refused as agenda-already-confirmed for forty minutes. The time went to the typed-sender check:
# each workshop state read checks the agenda receipt twice, a Stop reads the state four times, and every check parsed the
# transcript tail again (8 parses of the same 2 MiB per Stop, and 4 more for every closed lens).
#
# The walk is the agent-led replay's, with about 2.5 MB of earlier turns in the transcript before the agenda is shown.
#   Case 1: four state reads in one process (the Stop's pattern) parse each transcript window once and keep one verdict.
#   Case 2: a transcript or turn ledger changed between two reads of one process is read again: the verdict follows it.
#   Case 3: the question-only Stop after the confirmation, through the real dispatcher, completes and moves the question
#           record to the first lens; the typed lens answer then binds to that lens.
#   Case 4: with a lens closed, one state read checks two different receipts and still parses each window once.
#   Part A5 (the reviewer session's ruling, 11:39 local, 12 Dec, item 4): in Case 1, each record-to-turn binding check (the
#           record says what the turn it cites said) is made once per distinct record and turn in the process, not on every
#           receipt check (8 a Stop, about 0.45 s each).
#   Part A6 (the reviewer session's ruling, 13:22 local, 12 Dec, item 2): in Case 1, the approval form of each distinct typed
#           text (Resolve-SpecrewApprovalForm, about 0.3 s on a long answer) is read once in the process.
[CmdletBinding()]
param([string]$ModuleRoot = (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent))
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:failures = 0
function Check([bool]$Condition, [string]$Label) {
    if ($Condition) { Write-Host "PASS: $Label" }
    else { $script:failures++; Write-Host "FAIL: $Label" }
}
$root = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('stop-cost-' + [guid]::NewGuid().ToString('N'))))
$scripts = Join-Path $ModuleRoot 'extensions/specrew-speckit/scripts'
$declarer = Join-Path $scripts 'declare-turn-end.ps1'
$handover = Join-Path $ModuleRoot 'scripts/internal/specrew-handover-provider.ps1'
$bootstrap = Join-Path $ModuleRoot 'scripts/internal/bootstrap'
$feature = '001-mdlink-checker'
$featureDir = Join-Path $root "specs/$feature"
$transcript = Join-Path $root '.specrew/runtime/replay.jsonl'
$priorModule = $env:SPECREW_MODULE_PATH
$priorProfile = $env:SPECREW_USER_PROFILE_PATH
$env:SPECREW_MODULE_PATH = $ModuleRoot
$script:token = ''
$script:promptId = ''
function Add-Turn([string]$Role, [string]$Text) {
    $entry = @{ type=$Role; message=@{content=@(@{type='text';text=$Text})} }
    if ($Role -eq 'user') { $script:promptId = 'prompt-' + [guid]::NewGuid().ToString('N').Substring(0, 12); $entry['promptId'] = $script:promptId; $entry['origin'] = @{ kind = 'human' }; $entry['turnOrigin'] = 'human'; $entry['promptSource'] = 'typed' }
    $entry | ConvertTo-Json -Depth 6 -Compress | Add-Content -LiteralPath $transcript
}
function Invoke-Conformance([string]$Event) {
    Push-Location $root
    try { return (@(& pwsh -NoProfile -File $provider --host-kind claude --source-event $Event --session-id replay --transcript-path $transcript 2>&1) -join "`n") }
    finally { Pop-Location }
}
function Prompt([string]$Text) {
    Add-Turn user $Text
    $start = Invoke-Conformance UserPromptSubmit
    $match = [regex]::Match($start, '-Token (?<token>[a-f0-9]{32})')
    if ($match.Success) { $script:token = $match.Groups['token'].Value }
    return (@(& pwsh -NoProfile -File $handover --project-root $root --host-kind claude --source-event UserPromptSubmit --last-user-message $Text --transcript-path $transcript --session-id replay --turn-origin typed-user --message-identity declared --message-id $script:promptId 2>&1) -join "`n")
}
function Declare([string]$Kind = 'conversational') {
    $out = @(& pwsh -NoProfile -File $declarer -ProjectRoot $root -Kind $Kind -Token $script:token -AsJson 2>&1) -join "`n"
    if ($LASTEXITCODE -ne 0) { throw "Declaration failed: $out" }
}
function Marked([string]$Body, [string]$Phase, [string]$Lens = 'product-domain') { return ("{0}`n`nWorkshop question: {1} / {2}`n<!-- SPECREW-WORKSHOP-QUESTION: {3} {1}/{2} -->" -f $Body, $Phase, $Lens, $feature) }
function Stop-With([string]$Text) { Add-Turn assistant $Text; return Invoke-Conformance Stop }
function Close-Lens([string]$Lens, [string]$Decision) {
    Set-Content -LiteralPath (Join-Path $featureDir "workshop/$Lens.md") -Value "# $Lens`n`n$Decision" -Encoding UTF8
    $out = @(& pwsh -NoProfile -File (Join-Path $scripts 'confirm-workshop-lens.ps1') -ProjectRoot $root -FeatureRef $feature -Lens $Lens -Depth light -Agenda 'Does this pre-answered record stand?' -Decision $Decision 2>&1) -join "`n"
    return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = $out }
}
# The state reads a Stop makes, in a process of their own, with every transcript tail read counted. The stores are loaded
# at this script's scope first, so the providers' own conditional loads find them and the counting wrapper is the reader.
$probe = Join-Path $root '.specrew/runtime/state-read-probe.ps1'
$probeText = @'
param([string]$ModuleRoot, [string]$ProjectRoot, [string]$FeatureRef, [int]$Reads, [string]$BetweenScript)
$ErrorActionPreference = 'Stop'
$env:SPECREW_MODULE_PATH = $ModuleRoot
$bootstrap = Join-Path $ModuleRoot 'scripts/internal/bootstrap'
. (Join-Path $bootstrap 'ConversationCaptureAccessor.ps1')
. (Join-Path $bootstrap 'HumanAuthorityStore.ps1')
. (Join-Path $ProjectRoot '.specify/extensions/specrew-speckit/scripts/workshop-authority-store.ps1')
. (Join-Path $bootstrap 'ProjectMetadataAccessor.ps1')
$script:tailReads = 0
$script:windows = [System.Collections.Generic.List[string]]::new()
$tailReader = ${function:Get-SpecrewTranscriptTailLines}
function Get-SpecrewTranscriptTailLines {
    $script:tailReads++
    $window = ''
    for ($j = 0; $j -lt $args.Count - 1; $j++) { if ([string]$args[$j] -ceq '-MaxBytes') { $window = [string]$args[$j + 1] } }
    $script:windows.Add($window)
    & $tailReader @args
}
$script:bindings = 0
$script:bindingInputs = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$bindingCheck = ${function:Test-SpecrewAuthorizationRecordMatchesTurn}
function Test-SpecrewAuthorizationRecordMatchesTurn {
    param($Record, $Turn)
    $script:bindings++
    [void]$script:bindingInputs.Add((($Record | ConvertTo-Json -Compress -Depth 8) + [char]0 + [string]$Turn.host + [char]0 + [string]$Turn.text))
    & $bindingCheck -Record $Record -Turn $Turn
}
# A form reading is counted where the reader removes the pastes (the walk is on Claude, a host that marks them).
$script:formReadings = 0
$script:formTexts = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$pasteRemover = ${function:Remove-SpecrewPairedPastes}
function Remove-SpecrewPairedPastes {
    param([AllowNull()][AllowEmptyString()][string]$Text)
    if ([string]@(Get-PSCallStack)[1].FunctionName -like 'Resolve-SpecrewApprovalForm*') { $script:formReadings++; [void]$script:formTexts.Add([string]$Text) }
    & $pasteRemover -Text $Text
}
$statuses = @()
$perRead = @()
for ($i = 0; $i -lt $Reads; $i++) {
    # A change made between two reads of the same process: the second read must see it.
    if ($i -eq 1 -and -not [string]::IsNullOrWhiteSpace($BetweenScript)) { & $BetweenScript }
    $readsBefore = $script:tailReads
    $state = Get-SpecrewWorkshopLifecycleState -ProjectRoot $ProjectRoot -FeatureRef $FeatureRef
    $statuses += ('{0}/{1}' -f [string]$state.status, [string]$state.reason)
    $perRead += ($script:tailReads - $readsBefore)
}
[pscustomobject]@{ tail_reads = $script:tailReads; windows = @($script:windows | Select-Object -Unique).Count; per_read = $perRead; statuses = $statuses; bindings = $script:bindings; binding_inputs = $script:bindingInputs.Count; form_readings = $script:formReadings; form_texts = $script:formTexts.Count } | ConvertTo-Json -Compress
'@
function Read-State([int]$Reads, [string]$BetweenScript = '') {
    $out = @(& pwsh -NoProfile -File $probe -ModuleRoot $ModuleRoot -ProjectRoot $root -FeatureRef $feature -Reads $Reads -BetweenScript $BetweenScript 2>$null)
    $json = @($out | Where-Object { ([string]$_).StartsWith('{') }) | Select-Object -Last 1
    if ([string]::IsNullOrWhiteSpace([string]$json)) { throw "state read probe returned nothing: $($out -join ' ')" }
    return ($json | ConvertFrom-Json)
}
try {
    foreach ($dir in @('.specrew/runtime','.specrew/handover',"specs/$feature/workshop",'.specify/extensions/specrew-speckit')) {
        New-Item -ItemType Directory -Path (Join-Path $root $dir) -Force | Out-Null
    }
    Copy-Item -LiteralPath $scripts -Destination (Join-Path $root '.specify/extensions/specrew-speckit/scripts') -Recurse
    Copy-Item -LiteralPath (Join-Path $ModuleRoot 'extensions/specrew-speckit/knowledge') -Destination (Join-Path $root '.specify/extensions/specrew-speckit/knowledge') -Recurse
    Copy-Item -LiteralPath (Join-Path $ModuleRoot 'extensions/specrew-speckit/refocus-scopes.json') -Destination (Join-Path $root '.specify/extensions/specrew-speckit/refocus-scopes.json')
    Set-Content -LiteralPath $probe -Value $probeText -Encoding UTF8
    $profile = Join-Path $root '.specrew/profile.yml'
    Set-Content $profile "expertise:`n  software_architecture: 10`n  ui_ux: 10`n  product_management: 7`n  ai_research_project_management: 10"
    $provider = Join-Path $root '.specify/extensions/specrew-speckit/scripts/specrew-conformance-provider.ps1'
    $dispatcher = Join-Path $root '.specify/extensions/specrew-speckit/scripts/specrew-hook-dispatcher.ps1'
    $env:SPECREW_USER_PROFILE_PATH = $profile
    Set-Content (Join-Path $root '.specrew/config.yml') 'version: 1'
    Set-Content (Join-Path $featureDir 'spec.md') "<!-- specrew:spec-not-yet-authored -->`n# Markdown link checker"
    Set-Content (Join-Path $root '.gitignore') ".specrew/`n.specify/"
    & git -C $root init -q -b main
    & git -C $root -c user.name=Test -c user.email=t@example.invalid add -A
    & git -C $root -c user.name=Test -c user.email=t@example.invalid commit -qm baseline
    & (Join-Path $scripts 'initialize-workshop-controller-state.ps1') -ProjectRoot $root -FeatureRef $feature | Out-Null
    Set-Content (Join-Path $root '.specrew/runtime/hook-bootstrap-render-replay-startup.json') '{"source":"startup"}'
    $null = Prompt 'Feature 1: Markdown link checker. Apply my pre-answers, light depth, one question per turn.'
    $opening = @'
Specrew 0.40.0-beta4 is active on Claude. This is new feature intake; artifacts live under specs/001-mdlink-checker.
What I know about you: expert on architecture and UX; mid-level on product strategy. Each boundary needs your typed verdict.
Product-domain, light: solo developer; moved files break Markdown relative links and anchors; manual checking is unreliable.
MVP: recursively scan .md files, check local links and headings, print path/line/target and exit 1 on a broken link.
HTTP, auto-fix, CI and UI are out of scope. PowerShell 7, one script, no dependencies, no false positives.
This familiar tiny utility needs no deeper discovery. Does this record stand? Type move on or a correction.
'@
    Declare
    $null = Stop-With (Marked $opening 'product-domain')
    $null = Prompt 'move on'
    Copy-Item -LiteralPath (Join-Path $ModuleRoot 'tests/fixtures/beta4-agenda-clearing/001-mdlink-checker/workshop/product-domain.yml') -Destination (Join-Path $featureDir 'workshop/product-domain.yml')
    $closed = Close-Lens product-domain 'The supplied user, pain, MVP, non-goals and PowerShell constraints stand; light depth.'
    Check ($closed.ExitCode -eq 0) ("product-domain closes on its scoped reply: $($closed.Output)")
    # About 2.5 MB of earlier work (tool results and working notes), as a long session holds before its agenda. It sits
    # ahead of the agenda turns, so the typed confirmation is inside the 2 MiB tail the sender check reads first.
    $earlier = [Text.StringBuilder]::new(); $pad = ('x' * 1800)
    for ($i = 0; $i -lt 650; $i++) {
        [void]$earlier.AppendLine((@{ type='user'; message=@{ role='user'; content=@(@{ type='tool_result'; tool_use_id=("toolu_$i"); content=("result $i " + $pad) }) } } | ConvertTo-Json -Depth 6 -Compress))
        [void]$earlier.AppendLine((@{ type='assistant'; message=@{ role='assistant'; content=@(@{ type='text'; text=("working note $i " + $pad) }) } } | ConvertTo-Json -Depth 6 -Compress))
    }
    [IO.File]::AppendAllText($transcript, $earlier.ToString())
    Write-Host ("transcript bytes before the agenda: {0}" -f (Get-Item -LiteralPath $transcript).Length)
    $agendaBinding = [ordered]@{
        selected=@(@{lens='architecture-core';depth='light';decision='One script; enumerate files, extract links, resolve and check; no shared state or configuration.'},@{lens='code-implementation';depth='light';decision='Specrew defaults; PowerShell 7; local fixture checks; no dependencies; Codex reviewer with default authorization.'})
        skipped=@('component-design','requirements-nfr','ui-ux','data-storage','security-compliance','integration-api','devops-operations','observability-resilience' | ForEach-Object { @{lens=$_;reason='single-script CLI; nothing to decide at this size.'} })
    } | ConvertTo-Json -Depth 8 -Compress
    $agenda = @(& (Join-Path $scripts 'confirm-workshop-agenda.ps1') -ProjectRoot $root -FeatureRef $feature -AgendaJson $agendaBinding -RenderOnly) -join "`n"
    Declare
    $null = Stop-With (Marked $agenda 'agenda')
    $null = Prompt 'yes'
    $null = @(& (Join-Path $scripts 'confirm-workshop-agenda.ps1') -ProjectRoot $root -FeatureRef $feature -AgendaJson $agendaBinding)
    $controller = Get-Content (Join-Path $featureDir 'lens-applicability.json') -Raw | ConvertFrom-Json
    Check ($controller.agenda_status -eq 'confirmed') 'the typed yes confirms the agenda'

    # Case 1: the Stop's four state reads, in one process.
    $four = Read-State 4
    Check (@($four.statuses | Select-Object -Unique).Count -eq 1 -and [string]$four.statuses[0] -like 'active/*') ("four state reads give one verdict, active: $($four.statuses -join ', ')")
    # The sender check reads up to two windows of the transcript (the 2 MiB tail, then the whole file when the cited turn is
    # not proven inside the tail); each window is parsed once in a process, however many receipts are checked.
    Check ([int]$four.tail_reads -ge 1 -and [int]$four.tail_reads -eq [int]$four.windows) ("four state reads after the confirmation parse each transcript window once (measured: $($four.tail_reads) reads of $($four.windows) windows)")
    Check ([int]$four.binding_inputs -ge 1 -and [int]$four.bindings -eq [int]$four.binding_inputs) ("four state reads make each record-to-turn binding check once (measured: $($four.bindings) checks of $($four.binding_inputs) distinct record and turn)")
    Check ([int]$four.form_texts -ge 1 -and [int]$four.form_readings -eq [int]$four.form_texts) ("four state reads read the approval form of each distinct text once (measured: $($four.form_readings) readings of $($four.form_texts) distinct texts)")

    # Case 2: a change between two reads of ONE process is seen by the second read. Without the typed confirmation in the
    # transcript, the agenda receipt has no typed reply behind it; with the turn ledger pointing at no transcript, the
    # receipt's turn is not found. Either way the second read says so, and the restored files are active again.
    $transcriptBytes = [IO.File]::ReadAllBytes($transcript)
    $withoutReplyPath = Join-Path $root '.specrew/runtime/transcript-without-reply.jsonl'
    [IO.File]::WriteAllLines($withoutReplyPath, [string[]]@([IO.File]::ReadAllLines($transcript) | Where-Object { -not ($_.Contains('"promptSource":"typed"') -and $_.Contains('"text":"yes"')) }))
    $dropReply = Join-Path $root '.specrew/runtime/between-drop-reply.ps1'
    Set-Content -LiteralPath $dropReply -Encoding UTF8 -Value ("[IO.File]::Copy('{0}', '{1}', `$true)" -f $withoutReplyPath.Replace("'", "''"), $transcript.Replace("'", "''"))
    $changed = Read-State 2 $dropReply
    Check ([string]$changed.statuses[0] -like 'active/*' -and [string]$changed.statuses[1] -notlike 'active/*') ("a transcript changed between two reads of one process is read again: $($changed.statuses -join ', ')")
    Check ([int]$changed.per_read[1] -ge 1) ("the changed transcript is parsed again (reads per state read: $($changed.per_read -join ', '))")
    [IO.File]::WriteAllBytes($transcript, $transcriptBytes)
    $restored = Read-State 1
    Check ([string]$restored.statuses[0] -like 'active/*') ("the restored transcript is active again: $($restored.statuses -join ', ')")
    # (Get-SpecrewExhaustedTurnLedgerPath: .specrew/authority/exhausted-turns.jsonl.)
    $ledger = Join-Path $root '.specrew/authority/exhausted-turns.jsonl'
    $escapedTranscript = ($transcript | ConvertTo-Json).Trim('"')
    $ledgerText = if (Test-Path -LiteralPath $ledger) { [IO.File]::ReadAllText($ledger) } else { '' }
    Check ($ledgerText.Contains($escapedTranscript)) 'the turn ledger names the transcript of the typed turns'
    if ($ledgerText.Contains($escapedTranscript)) {
        $ledgerBytes = [IO.File]::ReadAllBytes($ledger)
        $movedLedgerPath = Join-Path $root '.specrew/runtime/ledger-moved.jsonl'
        [IO.File]::WriteAllText($movedLedgerPath, $ledgerText.Replace($escapedTranscript, $escapedTranscript + '.moved'))
        $moveLedger = Join-Path $root '.specrew/runtime/between-move-ledger.ps1'
        Set-Content -LiteralPath $moveLedger -Encoding UTF8 -Value ("[IO.File]::Copy('{0}', '{1}', `$true)" -f $movedLedgerPath.Replace("'", "''"), $ledger.Replace("'", "''"))
        $movedLedger = Read-State 2 $moveLedger
        Check ([string]$movedLedger.statuses[0] -like 'active/*' -and [string]$movedLedger.statuses[1] -notlike 'active/*') ("a turn ledger changed between two reads of one process is read again: $($movedLedger.statuses -join ', ')")
        [IO.File]::WriteAllBytes($ledger, $ledgerBytes)
        $ledgerRestored = Read-State 1
        Check ([string]$ledgerRestored.statuses[0] -like 'active/*') ("the restored ledger is active again: $($ledgerRestored.statuses -join ', ')")
    }
    # Case 3: the question-only Stop after the confirmation, through the real dispatcher.
    $questionPath = Join-Path $root '.specrew/handover/workshop-question.json'
    $architecture = 'Architecture-core, light: one script with enumerate files -> extract links -> resolve and check. No shared state or configuration. Does this match your pre-answer? Type move on.'
    Declare
    Add-Turn assistant (Marked $architecture 'lens' 'architecture-core')
    $stderrPath = Join-Path $root '.specrew/runtime/dispatcher-stop-stderr.txt'
    $stopEvent = @{ session_id = 'replay'; transcript_path = $transcript; hook_event_name = 'Stop'; cwd = $root; stop_hook_active = $false } | ConvertTo-Json -Compress
    $clock = [Diagnostics.Stopwatch]::StartNew()
    Push-Location $root
    try { $null = @($stopEvent | & pwsh -NoProfile -File $dispatcher -Event Stop -HostKind claude -ProjectRoot $root 2> $stderrPath) }
    finally { Pop-Location }
    $clock.Stop()
    $stopStderr = if (Test-Path -LiteralPath $stderrPath) { [IO.File]::ReadAllText($stderrPath) } else { '' }
    Write-Host ("dispatcher Stop after the confirmation: {0} ms" -f [int]$clock.Elapsed.TotalMilliseconds)
    Check ($stopStderr -notmatch "provider 'conformance' (timed out|exited)") ("the conformance provider completes on the Stop after the confirmation: $($stopStderr.Trim())")
    $question = if (Test-Path -LiteralPath $questionPath) { Get-Content -LiteralPath $questionPath -Raw | ConvertFrom-Json } else { $null }
    Check ($null -ne $question -and [string]$question.phase -eq 'lens' -and [string]$question.lens -eq 'architecture-core') ("the question record moves to the first lens: $(if ($null -ne $question) { "$($question.phase)/$($question.lens)" } else { 'absent' })")
    $null = Prompt 'move on'
    $closedArchitecture = Close-Lens architecture-core 'One script: enumerate files, extract links, resolve and check. No shared state or configuration.'
    Check ($closedArchitecture.ExitCode -eq 0) ("the typed lens answer binds to architecture-core: $($closedArchitecture.Output)")

    # Case 4: two different receipts in one state read share one parse.
    $controller = Get-Content (Join-Path $featureDir 'lens-applicability.json') -Raw | ConvertFrom-Json
    Check ($null -ne $controller.workshop.PSObject.Properties['architecture-core']) 'architecture-core is closed in the controller, so the next state read checks its receipt as well as the agenda''s'
    $two = Read-State 1
    Check ([string]$two.statuses[0] -like 'active/*') ("with architecture-core closed the workshop is still active: $($two.statuses -join ', ')")
    Check ([int]$two.tail_reads -ge 1 -and [int]$two.tail_reads -eq [int]$two.windows) ("one state read checking the agenda and the architecture-core receipts parses each transcript window once (measured: $($two.tail_reads) reads of $($two.windows) windows)")
}
finally {
    $env:SPECREW_MODULE_PATH = $priorModule
    $env:SPECREW_USER_PROFILE_PATH = $priorProfile
    # Delete only this uniquely allocated fixture beneath the resolved system temporary directory.
    $tempPrefix = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    if (-not $root.StartsWith($tempPrefix, [StringComparison]::OrdinalIgnoreCase)) { throw 'Fixture cleanup escaped the temporary directory.' }
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}
if ($script:failures) { throw "workshop-stop-sender-check-cost: $script:failures failures" }
Write-Host 'workshop-stop-sender-check-cost: all assertions passed'
