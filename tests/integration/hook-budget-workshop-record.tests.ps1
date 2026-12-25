# specrew-test-home: not-a-writer - builds its fixture project under the system temporary directory and runs only the
# project's own conformance provider there; it reads the repository's host manifests and writes nothing outside the fixture.
#
# Feature 207 E94 (the user's word, relayed by the reviewer session: "Yes, and do it quick, I am blocked", 18:03, 13 Dec):
# THE WORKSHOP RECORD IS WRITTEN AS EARLY AS THE STRICT DECISION ALLOWS, AND THE HANG GUARD SITS UNDER EVERY HOST'S KILL.
# Measured on a downstream project (Claude, a fresh session behind a 3.3 MB earlier one): the conformance provider was
# stopped at the dispatcher's shared 20 s budget on two Stops in a row (20,273 ms and 20,872 ms). It wrote
# .specrew/handover/workshop-question.json last, after the receipt lookups, the presented-crossing work and the fire dedupe,
# so the record stayed on the closed lens and the owner's answer to the lens just shown was refused as lens-already-closed.
#
#   Case 1: conformance stopped at its fire dedupe - after the workshop decision, before the end of its Stop work - still
#           leaves the record on the newly presented lens. The stop is a line breakpoint whose action ends the process,
#           which is what the dispatcher's kill does. The time from the provider's start to that point is printed: it is
#           the cost the budget has to cover for the record, on the 3.3 MB fixture with no cited-turn proofs kept.
#   Case 2: the hang guard is one number: the dispatcher's default provider budget and the launcher's default are equal and
#           raised; every host manifest registration that runs the dispatcher sets the host's kill timeout at least 15 s
#           above it, so a provider that hangs ends in the dispatcher's skip marker, never in a host kill. Cursor is named
#           as not checked: its hook documentation no longer resolves, so neither its timeout unit nor its default is known,
#           and its manifest sets none.
[CmdletBinding()]
param([string]$ModuleRoot = (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent))
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:failures = 0
function Check([bool]$Condition, [string]$Label) {
    if ($Condition) { Write-Host "PASS: $Label" }
    else { $script:failures++; Write-Host "FAIL: $Label" }
}

# --- Case 2 first: it is structural and fast. ---
$script:MinimumBudget = 45
$script:KillMargin = 15
$dispatcherPath = Join-Path $ModuleRoot 'scripts/internal/specrew-hook-dispatcher.ps1'
$deployerPath = Join-Path $ModuleRoot 'scripts/internal/deploy-refocus-hooks.ps1'
$dispatcherAst = [System.Management.Automation.Language.Parser]::ParseFile($dispatcherPath, [ref]$null, [ref]$null)
$budgetParam = @($dispatcherAst.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq 'ProviderTimeoutSeconds' })
$dispatcherBudget = if ($budgetParam.Count -eq 1 -and $null -ne $budgetParam[0].DefaultValue) { [int]$budgetParam[0].DefaultValue.SafeGetValue() } else { -1 }
$launcherDefaults = @([regex]::Matches([IO.File]::ReadAllText($deployerPath), '\[int\]\$ProviderTimeoutSeconds\s*=\s*(\d+)') | ForEach-Object { [int]$_.Groups[1].Value })
Check ($launcherDefaults.Count -ge 1 -and @($launcherDefaults | Where-Object { $_ -ne $dispatcherBudget }).Count -eq 0) ("the launcher's default provider budget equals the dispatcher's (dispatcher $dispatcherBudget s, launcher $($launcherDefaults -join ', ') s)")
Check ($dispatcherBudget -ge $script:MinimumBudget) ("the shared provider budget is raised to at least $($script:MinimumBudget) s (measured: $dispatcherBudget s)")
$notChecked = @{ cursor = 'its hook documentation no longer resolves, so its timeout unit and default are not known; its manifest sets no timeout' }
foreach ($manifestPath in @(Get-ChildItem -Path (Join-Path $ModuleRoot 'hosts/*/host.psd1') -File | Sort-Object FullName)) {
    $hostName = Split-Path -Leaf (Split-Path -Parent $manifestPath.FullName)
    if ($notChecked.ContainsKey($hostName)) { Write-Host ("NOTE: {0} is not checked: {1}" -f $hostName, $notChecked[$hostName]); continue }
    $manifest = Import-PowerShellDataFile -LiteralPath $manifestPath.FullName
    $registrations = @()
    if ($manifest.ContainsKey('RefocusHookBindings') -and $manifest.RefocusHookBindings.ContainsKey('Registrations')) { $registrations = @($manifest.RefocusHookBindings.Registrations) }
    Check ($registrations.Count -gt 0) ("$hostName registers hooks")
    foreach ($registration in $registrations) {
        if (-not $registration.ContainsKey('DispatcherEvent')) { continue }
        $kill = if ($registration.ContainsKey('Timeout')) { [int]$registration.Timeout } elseif ($registration.ContainsKey('TimeoutSec')) { [int]$registration.TimeoutSec } else { -1 }
        Check ($kill -ge ($dispatcherBudget + $script:KillMargin)) ("{0} {1}: the host kills the hook at {2} s, at least {3} s above the {4} s budget" -f $hostName, $registration.Event, $(if ($kill -lt 0) { 'its default (no timeout set)' } else { $kill }), $script:KillMargin, $dispatcherBudget)
    }
}

# --- Case 1: the record survives a stop after the decision. The fixture is the workshop Stop cost harness's walk. ---
$root = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('e94-record-' + [guid]::NewGuid().ToString('N'))))
$scripts = Join-Path $ModuleRoot 'extensions/specrew-speckit/scripts'
$declarer = Join-Path $scripts 'declare-turn-end.ps1'
$handover = Join-Path $ModuleRoot 'scripts/internal/specrew-handover-provider.ps1'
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
try {
    foreach ($dir in @('.specrew/runtime','.specrew/handover',"specs/$feature/workshop",'.specify/extensions/specrew-speckit')) {
        New-Item -ItemType Directory -Path (Join-Path $root $dir) -Force | Out-Null
    }
    Copy-Item -LiteralPath $scripts -Destination (Join-Path $root '.specify/extensions/specrew-speckit/scripts') -Recurse
    Copy-Item -LiteralPath (Join-Path $ModuleRoot 'extensions/specrew-speckit/knowledge') -Destination (Join-Path $root '.specify/extensions/specrew-speckit/knowledge') -Recurse
    Copy-Item -LiteralPath (Join-Path $ModuleRoot 'extensions/specrew-speckit/refocus-scopes.json') -Destination (Join-Path $root '.specify/extensions/specrew-speckit/refocus-scopes.json')
    $profile = Join-Path $root '.specrew/profile.yml'
    Set-Content $profile "expertise:`n  software_architecture: 10`n  ui_ux: 10`n  product_management: 7`n  ai_research_project_management: 10"
    $provider = Join-Path $root '.specify/extensions/specrew-speckit/scripts/specrew-conformance-provider.ps1'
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
    # About 3.3 MB of earlier work, as the downstream session held before its agenda.
    $earlier = [Text.StringBuilder]::new(); $pad = ('x' * 1800)
    for ($i = 0; $i -lt 870; $i++) {
        [void]$earlier.AppendLine((@{ type='user'; message=@{ role='user'; content=@(@{ type='tool_result'; tool_use_id=("toolu_$i"); content=("result $i " + $pad) }) } } | ConvertTo-Json -Depth 6 -Compress))
        [void]$earlier.AppendLine((@{ type='assistant'; message=@{ role='assistant'; content=@(@{ type='text'; text=("working note $i " + $pad) }) } } | ConvertTo-Json -Depth 6 -Compress))
    }
    [IO.File]::AppendAllText($transcript, $earlier.ToString())
    Write-Host ("transcript bytes before the agenda: {0}" -f (Get-Item -LiteralPath $transcript).Length)
    $agendaBinding = [ordered]@{
        selected=@(@{lens='architecture-core';depth='light';decision='One script; enumerate files, extract links, resolve and check; no shared state or configuration.'},@{lens='code-implementation';depth='light';decision='Specrew defaults for a single PowerShell 7 script; no dependencies.'})
        skipped=@('component-design','requirements-nfr','ui-ux','data-storage','security-compliance','integration-api','devops-operations','observability-resilience' | ForEach-Object { @{lens=$_;reason='single-script CLI; nothing to decide here'} })
    } | ConvertTo-Json -Depth 8 -Compress
    $agenda = @(& (Join-Path $scripts 'confirm-workshop-agenda.ps1') -ProjectRoot $root -FeatureRef $feature -AgendaJson $agendaBinding -RenderOnly) -join "`n"
    Declare
    $null = Stop-With (Marked $agenda 'agenda')
    $null = Prompt 'yes'
    $null = @(& (Join-Path $scripts 'confirm-workshop-agenda.ps1') -ProjectRoot $root -FeatureRef $feature -AgendaJson $agendaBinding)
    $controller = Get-Content (Join-Path $featureDir 'lens-applicability.json') -Raw | ConvertFrom-Json
    Check ($controller.agenda_status -eq 'confirmed') 'the typed yes confirms the agenda'

    $questionPath = Join-Path $root '.specrew/handover/workshop-question.json'
    $before = if (Test-Path -LiteralPath $questionPath) { Get-Content -LiteralPath $questionPath -Raw | ConvertFrom-Json } else { $null }
    $beforeAt = if ($null -ne $before) { "$($before.phase)/$($before.lens)" } else { '(none)' }
    Check ($beforeAt -ne 'lens/architecture-core') ("before the Stop, the record is not yet on the first lens: $beforeAt")

    # The Stop that shows the first lens. No cited-turn proofs are kept, as on the downstream project's first Stop.
    Remove-Item -LiteralPath (Join-Path $root '.specrew/authority/turn-proofs.jsonl') -Force -ErrorAction SilentlyContinue
    $architecture = 'Architecture-core, light: one script with enumerate files -> extract links -> resolve and check. No shared state or configuration. Does this match your pre-answer? Type move on.'
    Declare
    Add-Turn assistant (Marked $architecture 'lens' 'architecture-core')
    $providerLines = [IO.File]::ReadAllLines($provider)
    $stopLine = 0
    for ($n = 0; $n -lt $providerLines.Length; $n++) { if ($providerLines[$n] -match '^\s*\$fireIdentity = Get-SpecrewFireIdentity -Parts @\(\[string\]\$lastAssistantText') { $stopLine = $n + 1; break } }
    Check ($stopLine -gt 0) "the conformance provider's fire dedupe is found (line $stopLine)"
    $killer = Join-Path $root '.specrew/runtime/stop-at-line.ps1'
    $timeFile = Join-Path $root '.specrew/runtime/stop-at-line-ms.txt'
    Set-Content -LiteralPath $killer -Encoding UTF8 -Value @'
param([string]$Provider, [int]$Line, [string]$Root, [string]$Transcript, [string]$TimeFile)
$global:E94Clock = [Diagnostics.Stopwatch]::StartNew()
$global:E94TimeFile = $TimeFile
$null = Set-PSBreakpoint -Script $Provider -Line $Line -Action { [IO.File]::WriteAllText($global:E94TimeFile, [string]$global:E94Clock.ElapsedMilliseconds); [Environment]::Exit(137) }
Set-Location -LiteralPath $Root
& $Provider --host-kind claude --source-event Stop --session-id replay --transcript-path $Transcript
exit 0
'@
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $null = @(& pwsh -NoProfile -File $killer -Provider $provider -Line $stopLine -Root $root -Transcript $transcript -TimeFile $timeFile 2>&1)
    $exit = $LASTEXITCODE
    $clock.Stop()
    Check ($exit -eq 137) ("the provider was stopped at its fire dedupe, as the dispatcher's kill stops it (exit $exit)")
    $reachedMs = if (Test-Path -LiteralPath $timeFile) { [int](Get-Content -LiteralPath $timeFile -Raw) } else { -1 }
    Write-Host ("time from the provider's start to its fire dedupe, 3.3 MB fixture, no proofs kept: {0} ms (whole process {1} ms)" -f $reachedMs, [int]$clock.Elapsed.TotalMilliseconds)
    $after = if (Test-Path -LiteralPath $questionPath) { Get-Content -LiteralPath $questionPath -Raw | ConvertFrom-Json } else { $null }
    $afterAt = if ($null -ne $after) { "$($after.phase)/$($after.lens)" } else { '(none)' }
    Check ($afterAt -eq 'lens/architecture-core') ("a Stop stopped after the workshop decision still leaves the record on the lens it presented: $afterAt")
    if ($null -ne $after) {
        Check (-not $after.PSObject.Properties['answer'] -and -not $after.PSObject.Properties['receipt_id']) 'the record holds the open question only, never an answer'
    }

    # The same decision a second time (a duplicate delivery) does not rewrite the record.
    if ($afterAt -eq 'lens/architecture-core') {
        $firstAt = [string]$after.recorded_at
        $null = Invoke-Conformance Stop
        $again = Get-Content -LiteralPath $questionPath -Raw | ConvertFrom-Json
        Check ([string]$again.recorded_at -ceq $firstAt -and [string]$again.lens -eq 'architecture-core') ("the same decision again leaves the record as it was (recorded_at $firstAt, now $($again.recorded_at))")
    }
}
finally {
    $env:SPECREW_MODULE_PATH = $priorModule
    $env:SPECREW_USER_PROFILE_PATH = $priorProfile
    # Delete only this uniquely allocated fixture beneath the resolved system temporary directory.
    $tempPrefix = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    if (-not $root.StartsWith($tempPrefix, [StringComparison]::OrdinalIgnoreCase)) { throw 'Fixture cleanup escaped the temporary directory.' }
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}
if ($script:failures) { throw "hook-budget-workshop-record: $script:failures failures" }
Write-Host 'hook-budget-workshop-record: all assertions passed'
