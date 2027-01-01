# specrew-test-home: not-a-writer - builds its fixture projects under the system temporary directory and reads the repository.
#
# Feature 207 E127: the specify gate asks what the human typed, whatever the workshop file says about its own age. A workshop is
# shown by the receipts of the typed answers, or by the receipt of one typed phrase that skips it. Every workshop here is held
# through the shipped scripts, so the file is the one they write.
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:failures = 0; $script:checks = 0
function Check([bool]$Condition, [string]$Label) {
    $script:checks++
    if ($Condition) { Write-Host "PASS: $Label" } else { $script:failures++; Write-Host "FAIL: $Label" }
}
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$scripts = Join-Path $repoRoot 'extensions/specrew-speckit/scripts'
$provider = Join-Path $repoRoot 'scripts/internal/specrew-handover-provider.ps1'
foreach ($file in @('scripts/internal/bootstrap/ConversationCaptureAccessor.ps1', 'scripts/internal/bootstrap/ProjectMetadataAccessor.ps1', 'extensions/specrew-speckit/scripts/shared-governance.ps1',
        'extensions/specrew-speckit/scripts/workshop-authority-store.ps1', 'scripts/internal/design-analysis-gate.ps1', 'scripts/internal/code-implementation-lens.ps1', 'scripts/internal/product-domain-lens.ps1',
        'tests/support/cited-typed-turn.ps1', 'tests/support/workshop-shown-question.ps1')) { . (Join-Path $repoRoot $file) }
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$utf8 = [Text.UTF8Encoding]::new($false)
$phrase = 'skip the design workshop'
$base = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('e127-' + [guid]::NewGuid().ToString('N').Substring(0, 10))))
$script:made = 0
$script:lead = ''; $script:trail = ''
$savedCopilot = $env:COPILOT_HOME
$productYaml = [IO.File]::ReadAllText((Join-Path $repoRoot 'tests/fixtures/beta4-agenda-clearing/001-mdlink-checker/workshop/product-domain.yml'))

function New-Project([string[]]$Features = @('001-mdlink-checker')) {
    $script:made++
    $root = Join-Path $base "p$($script:made)"
    foreach ($d in @('.specrew/handover', '.specrew/runtime', '.specify/extensions/specrew-speckit')) { [IO.Directory]::CreateDirectory((Join-Path $root $d)) | Out-Null }
    Copy-Item -LiteralPath $scripts -Destination (Join-Path $root '.specify/extensions/specrew-speckit/scripts') -Recurse
    Copy-Item -LiteralPath (Join-Path $repoRoot 'extensions/specrew-speckit/knowledge') -Destination (Join-Path $root '.specify/extensions/specrew-speckit/knowledge') -Recurse
    [IO.File]::WriteAllText((Join-Path $root '.specrew/config.yml'), 'version: 1', $utf8)
    foreach ($f in $Features) {
        $fd = Join-Path $root "specs/$f"
        [IO.Directory]::CreateDirectory((Join-Path $fd 'workshop')) | Out-Null
        [IO.File]::WriteAllText((Join-Path $fd 'spec.md'), "# Feature Specification: $f`n`nThis feature adds a validation helper with architecture and integration decisions.", $utf8)
        & (Join-Path $scripts 'initialize-workshop-controller-state.ps1') -ProjectRoot $root -FeatureRef $f | Out-Null
    }
    return [pscustomobject]@{ Root = $root; Ref = $Features[0]; Dir = (Join-Path $root "specs/$($Features[0])"); File = (Join-Path $root "specs/$($Features[0])/lens-applicability.json"); Transcript = (Join-Path $root 'conversation.jsonl') }
}
function Show-Question($P, [string]$Phase, [string]$Lens = 'product-domain', [switch]$WithAgenda, [switch]$Unmarked, [string]$Feature = $P.Ref) {
    # The open question, as the turn's end records it, and as the human saw it in the conversation.
    $question = [ordered]@{ schema = 'v3'; status = 'workshop-active'; scope = 'feature'; feature_ref = $Feature; iteration_number = ''; lens = $Lens; phase = $Phase; agenda_status = $(if ($Phase -eq 'lens') { 'confirmed' } else { 'pending-confirmation' })
        question = 'The question that is open now?'; message_hash = (Get-SpecrewWorkshopAuthorityHash -Text ([guid]::NewGuid().ToString())); artifact_path = ''; presentation = $(if ($Unmarked) { 'marker-missing' } else { 'marker-v1' }); presented_record = '' }
    if ($WithAgenda) {
        $proposal = Get-Content -LiteralPath (Join-Path $P.Root '.specrew/handover/workshop-agenda-proposal.json') -Raw | ConvertFrom-Json -Depth 12
        $question['agenda_digest'] = [string]$proposal.agenda_digest; $question['agenda_binding'] = $proposal.agenda_binding; $question['agenda_visibility'] = 'visible'
    }
    $record = Join-Path $P.Root '.specrew/handover/workshop-question.json'
    if ($Unmarked) {
        Remove-Item -LiteralPath $record -Force -ErrorAction SilentlyContinue
        $null = Add-SpecrewTestShownQuestion -ProjectRoot $P.Root -TranscriptPath $P.Transcript -Text 'Here is what I changed.'
    }
    [IO.File]::WriteAllText($record, ($question | ConvertTo-Json -Depth 12), $utf8)
    if (-not $Unmarked) { $null = Add-SpecrewTestShownQuestion -ProjectRoot $P.Root -TranscriptPath $P.Transcript }
}
function Send-Reply($P, [string]$Text) {
    # A message the human typed, in this process.
    # 003 T033: the blanks or line breaks a case puts around every reply it sends.
    $Text = $script:lead + $Text + $script:trail
    $turn = New-SpecrewTypedTurnFixture -ProjectRoot $P.Root -Text $Text -TranscriptPath $P.Transcript
    return (Write-SpecrewWorkshopAuthorityReceipt -ProjectRoot $P.Root -Response $Text -HostKind 'claude' -SourceEvent 'UserPromptSubmit' -TurnOrigin 'typed-user' -MessageId $turn.MessageId -TurnIdentity ([string]$turn.TurnIdentity) -TranscriptPath $P.Transcript)
}
function Send-ThroughHook($P, [string]$Text, [string]$Origin = 'typed-user', [int]$Times = 1) {
    # The same, through the real prompt hook.
    $turn = Add-SpecrewTestTypedTranscriptRecord -Text $Text -TranscriptPath $P.Transcript
    $out = ''
    for ($i = 0; $i -lt $Times; $i++) {
        $out += ((& pwsh -NoProfile -File $provider --project-root $P.Root --host-kind claude --source-event UserPromptSubmit --last-user-message $Text --turn-origin $Origin --transcript-path $P.Transcript --message-identity declared --message-id $turn.MessageId 2>&1 | ForEach-Object { [string]$_ }) -join "`n")
    }
    return $out
}
function Get-Receipts($P, [string]$Phase) {
    $path = Join-Path $P.Root '.specrew/runtime/workshop-authority.jsonl'
    if (-not (Test-Path -LiteralPath $path)) { return , @() }
    return , @([IO.File]::ReadAllLines($path) | Where-Object { $_.Trim() } | ForEach-Object { $_ | ConvertFrom-Json -Depth 12 } | Where-Object { [string]$_.phase -ceq $Phase })
}
function Save-Product($P) {
    [IO.File]::WriteAllText((Join-Path $P.Dir 'workshop/product-domain.yml'), $productYaml, $utf8)
    [IO.File]::WriteAllText((Join-Path $P.Dir 'workshop/product-domain.md'), "# Product domain`n`nA link checker for one person.", $utf8)
}
function Complete-Product($P) { Show-Question $P 'product-domain'; $null = Send-Reply $P 'A link checker for me, command line only.'; Save-Product $P }
$agendaJson = '{"selected":[{"lens":"architecture-core","depth":"light","decision":"One script or a module?"},{"lens":"code-implementation","depth":"light","decision":"Which coding rules apply?"}],"skipped":[' +
    ((@('requirements-nfr', 'ui-ux', 'security-compliance', 'data-storage', 'integration-api', 'devops-operations', 'component-design', 'observability-resilience') | ForEach-Object { '{"lens":"' + $_ + '","reason":"Nothing to decide here."}' }) -join ',') + ']}'
function Complete-Agenda($P) {
    $command = "& '$(Join-Path $scripts 'confirm-workshop-agenda.ps1')' -ProjectRoot '$($P.Root)' -FeatureRef '$($P.Ref)' -AgendaJson '$agendaJson' -RenderOnly"
    $null = & pwsh -NoProfile -Command $command
    Show-Question $P 'agenda' -WithAgenda
    $null = Send-Reply $P 'confirm'
    $out = & pwsh -NoProfile -Command ($command -replace ' -RenderOnly$', '') 2>&1
    if ($LASTEXITCODE -ne 0) { throw "fixture: the agenda was not confirmed: $out" }
}
function Complete-Lens($P, [string]$Lens) {
    if ($Lens -eq 'code-implementation') {
        $manifest = [ordered]@{ schema_version = '1.0'; context_scope = 'feature_standalone'; resolved_stack = 'csharp-dotnet'; selections = @(); custom_rules = @(); dependency_policy = [ordered]@{ stance = 'use-existing-no-new-dependency' }
            reviewer_preference = [ordered]@{ mode = 'human-selected'; host = 'codex'; model = $null; effort = $null; source = 'code-implementation-workshop'; authorization_ref = 'workshop-001'; rationale = 'chosen' }
            provenance = [ordered]@{ confirmation = 'human-confirmed'; confirmation_scope = 'lens-question' } }
        [IO.File]::WriteAllText((Get-SpecrewCodeManifestPath -FeatureDir $P.Dir), (ConvertTo-SpecrewImplementationRulesYaml -Manifest $manifest), $utf8)
        [IO.File]::WriteAllText((Join-Path $P.Root '.specrew/reviewer-hosts.json'), '{"schema_version":"1.0","hosts":[{"host":"codex","model":null,"adapter_id":"reviewer-host-adapter-codex-prompt","allowed":true,"installed":true,"review_class_rank":100,"model_source":"human-entered","cost_class":"non-default","authorization_ref":"workshop-001"}]}', $utf8)
    }
    Show-Question $P 'lens' $Lens
    $null = Send-Reply $P "For $Lens, keep it small."
    [IO.File]::WriteAllText((Join-Path $P.Dir "workshop/$Lens.md"), "# $Lens`n`nKeep it small.", $utf8)
    $out = & pwsh -NoProfile -File (Join-Path $scripts 'confirm-workshop-lens.ps1') -ProjectRoot $P.Root -FeatureRef $P.Ref -Lens $Lens -Decision 'Keep it small.' -Depth 'light' -Agenda 'One script or a module?' -Confirmation 'human-confirmed' 2>&1
    if ($LASTEXITCODE -ne 0) { throw "fixture: $Lens was not closed: $out" }
}
function New-HeldWorkshop { $p = New-Project; Complete-Product $p; Complete-Agenda $p; Complete-Lens $p 'architecture-core'; Complete-Lens $p 'code-implementation'; return $p }
function Get-Gate($P, [string]$Feature = $P.Ref) {
    # '' when the gate passes, else what it says.
    try { $null = Invoke-SpecrewSpecifyBoundaryLensGate -ProjectRoot $P.Root -FeatureRef $Feature 2>$null; return '' } catch { return [string]$_.Exception.Message }
}
function Edit-File($P, [scriptblock]$Change) {
    # A change to a copy of the held workshop's file; the original is put back by Restore-File.
    $script:original = [IO.File]::ReadAllText($P.File)
    $x = $script:original | ConvertFrom-Json -Depth 20
    . $Change
    [IO.File]::WriteAllText($P.File, ($x | ConvertTo-Json -Depth 20), $utf8)
}
function Restore-File($P) { [IO.File]::WriteAllText($P.File, $script:original, $utf8) }
function Set-Approval($P, [string]$Feature, [string]$Source = 'hook-captured-from-transcript', [string]$To = 'plan', [switch]$Uncited) {
    # An approval in the start context, in the shape the capture writes it.
    $turn = New-SpecrewTypedTurnFixture -ProjectRoot $P.Root -Text "approved for $To"
    $entry = [ordered]@{ from_boundary = $(if ($To -eq 'specify') { $null } elseif ($To -eq 'clarify') { 'specify' } else { 'clarify' }); to_boundary = $To; authorizing_human = 'Test Human'; verdict_text = "approved for $To"; recorded_at = [DateTimeOffset]::UtcNow.ToString('o'); auth_commit_hash = ('a' * 40)
        evidence_source = $Source; kind = 'standard'; turn_identity = [string]$turn.TurnIdentity; host_kind = 'claude'; feature_ref = $Feature }
    if ($Uncited) { $entry.Remove('turn_identity'); $entry.Remove('host_kind') }
    $context = [ordered]@{ schema = 'v2'; session_state = [ordered]@{ active = $true; boundary_type = $To; feature_ref = $Feature }; boundary_enforcement = [ordered]@{ enabled = $true; last_authorized_boundary = $To; pending_next_boundary = $null; pending_crossing = $null; verdict_history = @($entry); correction_history = @(); bypass_history = @() } }
    [IO.File]::WriteAllText((Join-Path $P.Root '.specrew/start-context.json'), ($context | ConvertTo-Json -Depth 12), $utf8)
}

function Add-SyncFiles($P) {
    # What the boundary sync needs beside the workshop: the team files and a commit.
    foreach ($f in @{ '.specrew/config.yml' = "project_name: sample`nspecrew_version: `"0.0.0`"`nbootstrap_date: `"2026-01-01`"`n"; '.specify/feature.json' = "{`n  `"feature_directory`": `"`"`n}"; '.squad/team.md' = "# Team`n"; '.squad/config.json' = "{}`n"
            '.squad/decisions.md' = "# Decisions`n"; '.github/agents/squad.agent.md' = "# Squad Agent`n"; 'README.md' = "# Test`n"; '.gitignore' = ".specrew/runtime/`n.specrew/start-context.json`n" }.GetEnumerator()) {
        [IO.Directory]::CreateDirectory((Split-Path -Parent (Join-Path $P.Root $f.Key))) | Out-Null; [IO.File]::WriteAllText((Join-Path $P.Root $f.Key), $f.Value, $utf8)
    }
    & git -C $P.Root init -q -b main; & git -C $P.Root config core.autocrlf false; & git -C $P.Root add -A; & git -C $P.Root -c user.email=t@t -c user.name=t commit -q -m seed; & git -C $P.Root checkout -q -b work
}
function Invoke-Sync($P, [string]$Boundary, [string]$Feature) {
    $saved = $env:SPECREW_MODULE_PATH; $env:SPECREW_MODULE_PATH = $repoRoot
    try { $out = @(& pwsh -NoProfile -File (Join-Path $P.Root '.specify/extensions/specrew-speckit/scripts/sync-boundary-state.ps1') -ProjectPath $P.Root -BoundaryType $Boundary -FeatureRef $Feature -IterationNumber '001' -AuthCommitHash HEAD 2>&1); $code = $LASTEXITCODE }
    finally { $env:SPECREW_MODULE_PATH = $saved }
    $text = [regex]::Replace((($out | ForEach-Object { [string]$_ }) -join ' '), "`e\[[0-9;]*m", '') -replace '\|', ' ' -replace '\s+', ' '
    return [pscustomobject]@{ Code = $code; Text = $text }
}
function Get-PacketLines($P) {
    # What the turn-end script gives for the specify approval.
    $savedModule = $env:SPECREW_MODULE_PATH; $env:SPECREW_MODULE_PATH = $repoRoot
    Push-Location $P.Root
    try { return (@(& pwsh -NoProfile -File (Join-Path $P.Root '.specify/extensions/specrew-speckit/scripts/declare-turn-end.ps1') -Kind boundary -Summary 'Wrote the specification.' 2>&1) | ForEach-Object { [string]$_ }) -join "`n" }
    finally { Pop-Location; $env:SPECREW_MODULE_PATH = $savedModule }
}
function Get-TreeHash($P) {
    return (@(Get-ChildItem -LiteralPath $P.Root -Recurse -File -Force | Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' } | Sort-Object FullName | ForEach-Object { '{0} {1}' -f $_.FullName, (Get-FileHash -LiteralPath $_.FullName).Hash }) -join "`n")
}
function Get-State($P) { return [string](Get-SpecrewWorkshopLifecycleState -ProjectRoot $P.Root -FeatureRef $P.Ref).status }
function Show-AgendaOnly($P) { $null = & pwsh -NoProfile -Command "& '$(Join-Path $scripts 'confirm-workshop-agenda.ps1')' -ProjectRoot '$($P.Root)' -FeatureRef '$($P.Ref)' -AgendaJson '$agendaJson' -RenderOnly" }

try {
    [IO.Directory]::CreateDirectory($base) | Out-Null

    Write-Host '--- A held workshop, and one change to its file ---'
    $held = New-HeldWorkshop
    $said = Get-Gate $held
    Check ($said -eq '') "[held] a workshop held through the shipped scripts passes $said"
    $changes = [ordered]@{
        'the typed-answers field removed'    = { $x.PSObject.Properties.Remove('human_turn_contract') }
        'the typed-answers field emptied'    = { $x.human_turn_contract = '' }
        'a lens confirmation removed'        = { $x.workshop.'architecture-core'.PSObject.Properties.Remove('confirmation') }
        'the selected lenses emptied'        = { $x.selected = @() }
        'a lens taken off the list only'     = { $x.selected = @('architecture-core') }
        'the code lens taken off the agenda' = { $x.selected = @('architecture-core'); $x.agenda.PSObject.Properties.Remove('code-implementation'); $x.workshop.PSObject.Properties.Remove('code-implementation') }
        'the code lens moved to skipped'     = { $x.selected = @('architecture-core'); $x.agenda.PSObject.Properties.Remove('code-implementation'); $x.workshop.PSObject.Properties.Remove('code-implementation'); $x.skipped | Add-Member -NotePropertyName 'code-implementation' -NotePropertyValue 'Not needed.' }
    }
    foreach ($name in $changes.Keys) {
        Edit-File $held $changes[$name]
        $said = Get-Gate $held
        Check ($said -ne '') "[$name] the gate refuses"
        Check ($said -match '(?i)nothing written is lost') "[$name] it says nothing written is lost"
        Restore-File $held
    }
    Edit-File $held { $x.PSObject.Properties.Remove('human_turn_contract'); $x.PSObject.Properties.Remove('workshop_intake'); $x | Add-Member -NotePropertyName 'fr026_grandfathered' -NotePropertyValue $true; $x.selected = @() }
    Check ((Get-Gate $held) -ne '') '[all of them together] the gate refuses'
    Restore-File $held
    [IO.File]::WriteAllText($held.File, '{ "selected": [', $utf8)
    Check ((Get-Gate $held) -match 'First copy it to lens-applicability\.unreadable\.json beside it, then restore it') '[the file cannot be read] the gate refuses, and says to copy it aside first'
    [IO.File]::WriteAllText((Join-Path $held.Dir 'lens-applicability.unreadable.json'), '{', $utf8)
    Check ((Get-Gate $held) -match 'lens-applicability\.unreadable-2\.json') '[the file cannot be read, a second time] it names a copy that does not exist yet'
    Remove-Item -LiteralPath (Join-Path $held.Dir 'lens-applicability.unreadable.json')
    Restore-File $held
    Check ((Get-Gate $held) -eq '') '[the file put back] the gate passes again'
    $receipts = Join-Path $held.Root '.specrew/runtime/workshop-authority.jsonl'
    $kept = [IO.File]::ReadAllText($receipts); Remove-Item -LiteralPath $receipts
    Check ((Get-Gate $held) -ne '') '[the receipts deleted] the gate refuses'
    foreach ($change in @(@{ Name = 'and workshop_intake removed'; Do = { $x.PSObject.Properties.Remove('workshop_intake') } }, @{ Name = 'and the older-file exemption added'; Do = { $x | Add-Member -NotePropertyName 'fr026_grandfathered' -NotePropertyValue $true } })) {
        Edit-File $held $change.Do
        Check ((Get-Gate $held) -match '(?i)nothing written is lost') "[the receipts deleted, $($change.Name)] the gate refuses and says nothing written is lost"
        Restore-File $held
    }
    [IO.File]::WriteAllText($receipts, $kept, $utf8)

    Write-Host '--- In the middle of a workshop ---'
    $p = New-Project; Complete-Product $p; Complete-Agenda $p
    $committed = [IO.File]::ReadAllText($p.File) | ConvertFrom-Json -Depth 20
    $said = Get-Gate $p
    Check ($said -match "'architecture-core'" -and $said -match "'code-implementation'") '[after the agenda] refuses and names both open lenses'
    Complete-Lens $p 'architecture-core'
    $said = Get-Gate $p
    Check ($said -notmatch "'architecture-core'" -and $said -match "'code-implementation'") '[after one lens] refuses and names only the open lens'
    Complete-Lens $p 'code-implementation'
    Check ((Get-Gate $p) -eq '') '[after all lenses] passes'
    # The agenda is lost while the lens answers are newer than the last commit; the way on keeps them.
    $answers = ([IO.File]::ReadAllText($p.File) | ConvertFrom-Json -Depth 20).workshop | ConvertTo-Json -Depth 20
    Edit-File $p { $x.selected = @(); $x.agenda = [pscustomobject]@{} }
    Check ((Get-Gate $p) -match "Restore only its 'agenda', 'selected' and 'skipped' from the last commit") '[the agenda lost] it says to restore the agenda only'
    Edit-File $p { foreach ($field in @('agenda', 'selected', 'skipped')) { $x.$field = $committed.$field } }
    Check ((Get-Gate $p) -eq '' -and (([IO.File]::ReadAllText($p.File) | ConvertFrom-Json -Depth 20).workshop | ConvertTo-Json -Depth 20) -ceq $answers) '[the agenda restored that way] passes, and the newer lens answers are still there'

    Write-Host '--- A file from before typed answers were kept ---'
    $p = New-Project; Save-Product $p
    [IO.File]::WriteAllText($p.File, '{"schema_version":"1.0","workshop_intake":true,"confirmation_required":true,"selected":["architecture-core"],"workshop":{"architecture-core":{"agenda":["One script or a module?"],"decision":"One script.","depth":"light","moved_on":true,"confirmation":"human-confirmed","confirmation_scope":"lens-question"}}}', $utf8)
    $said = Get-Gate $p
    Check ($said -match '(?i)agenda' -and $said -match '(?i)product-domain' -and $said -match 'architecture-core') '[older file] refuses and names what to confirm again'
    Check ($said -match 'initialize-workshop-controller-state\.ps1' -and $said -match 'workshop-earlier') '[older file] it gives the way on'
    $earlierFirst = [IO.File]::ReadAllText($p.File)
    # That way on, as the refusal gives it.
    [IO.Directory]::CreateDirectory((Join-Path $p.Dir 'workshop-earlier')) | Out-Null
    Move-Item -LiteralPath $p.File -Destination (Join-Path $p.Dir 'workshop-earlier')
    Get-ChildItem -LiteralPath (Join-Path $p.Dir 'workshop') -File | Move-Item -Destination (Join-Path $p.Dir 'workshop-earlier')
    & (Join-Path $scripts 'initialize-workshop-controller-state.ps1') -ProjectRoot $p.Root -FeatureRef $p.Ref | Out-Null
    Complete-Product $p; Complete-Agenda $p; Complete-Lens $p 'architecture-core'; Complete-Lens $p 'code-implementation'
    Check ((Get-Gate $p) -eq '') '[older file] confirmed again that way, it passes'
    Edit-File $p { $x.PSObject.Properties.Remove('human_turn_contract') }
    $said = Get-Gate $p
    Check ($said -match 'workshop-earlier-2/') '[older file, a second time] it names a folder that does not exist yet'
    Restore-File $p
    Check ([IO.File]::ReadAllText((Join-Path $p.Dir 'workshop-earlier/lens-applicability.json')) -ceq $earlierFirst) '[older file] the first copy is as it was'

    Write-Host '--- A feature already past specify ---'
    $p = New-Project -Features @('206-bug-bash', '207-next'); Save-Product $p
    $said = Get-Gate $p
    Check ($said -match '(?i)no design workshop is recorded' -and $said.Contains($phrase)) '[agenda never confirmed] refuses, and names the phrase that skips it'
    Check ($said -notmatch '(?i)recommend|suggest') '[agenda never confirmed] it does not recommend the skip'
    # Feature 207 E153 (round 8, finding-ee3563f12f35a484; the reviewer session's ruling, 19 Dec): NO APPROVAL ON RECORD ENDS THIS
    # REFUSAL. The exception that let a feature approved past specify through rested on the history entry's feature_ref and
    # to_boundary, which an agent can write and nothing checks; it is removed. Only the typed workshop answers or the skip line do.
    Set-Approval $p -Feature '206-bug-bash'
    $said = Get-Gate $p
    Check ($said -match '(?i)nothing written is lost' -and $said.Contains($phrase)) "[approved past specify, E153] a later specify sync of the same feature is refused; it says nothing is lost and names the line to type: $said"
    # The reviewer's scenario: a typed approval recorded for another feature, its feature_ref then edited to this one.
    Set-Approval $p -Feature '207-next'
    $contextFile = Join-Path $p.Root '.specrew/start-context.json'
    $context = [IO.File]::ReadAllText($contextFile) | ConvertFrom-Json -AsHashtable -Depth 20
    $context['boundary_enforcement']['verdict_history'][0]['feature_ref'] = '206-bug-bash'
    [IO.File]::WriteAllText($contextFile, ($context | ConvertTo-Json -Depth 20), $utf8)
    Check ((Get-Gate $p) -ne '') '[E153] an approval of another feature, relabelled to this one, does not let the specify sync through'
    # The sweep's route: a typed approval for specify itself, its entry's boundaries then edited to plan.
    Set-Approval $p -Feature '206-bug-bash' -To 'specify'
    $context = [IO.File]::ReadAllText($contextFile) | ConvertFrom-Json -AsHashtable -Depth 20
    $context['boundary_enforcement']['verdict_history'][0]['from_boundary'] = 'clarify'
    $context['boundary_enforcement']['verdict_history'][0]['to_boundary'] = 'plan'
    [IO.File]::WriteAllText($contextFile, ($context | ConvertTo-Json -Depth 20), $utf8)
    Check ((Get-Gate $p) -ne '') '[E153] a typed approval for specify, its entry relabelled to plan, does not let the specify sync through'
    Set-Approval $p -Feature '207-next'
    Check ((Get-Gate $p) -ne '') '[approved past specify] an approval of another feature does not count'
    Set-Approval $p -Feature '206-bug-bash' -Source 'human-confirmed-at-resume'
    Check ((Get-Gate $p) -ne '') '[approved past specify] an approval that was not captured from a typed message does not count'
    Set-Approval $p -Feature '206-bug-bash' -Uncited
    Check ((Get-Gate $p) -ne '') '[approved past specify] an approval that names no typed message does not count'
    # One that names a typed message which says something else: it does not count, and looking at it leaves no trace.
    Set-Approval $p -Feature '206-bug-bash'
    $context = [IO.File]::ReadAllText($contextFile) | ConvertFrom-Json -AsHashtable -Depth 20
    $context['boundary_enforcement']['verdict_history'][0]['turn_identity'] = [string](New-SpecrewTypedTurnFixture -ProjectRoot $p.Root -Text 'Looks good so far.').TurnIdentity
    [IO.File]::WriteAllText($contextFile, ($context | ConvertTo-Json -Depth 20), $utf8)
    $before = Get-TreeHash $p; $savedError = [Console]::Error; $printed = [IO.StringWriter]::new()
    try { [Console]::SetError($printed); $said = Get-Gate $p } finally { [Console]::SetError($savedError) }
    Check ($said -ne '') '[approved past specify] an approval that names a message with other words does not count'
    Check ($printed.ToString() -eq '' -and (Get-TreeHash $p) -ceq $before) "[approved past specify] looking at it prints nothing and changes no file $($printed.ToString())"
    Set-Approval $p -Feature '206-bug-bash' -To 'specify'
    Check ((Get-Gate $p) -ne '') '[approved for specify only] refuses'

    $kept = New-HeldWorkshop
    Edit-File $kept { $x.PSObject.Properties.Remove('human_turn_contract') }
    Set-Approval $kept -Feature $kept.Ref
    $said = Get-Gate $kept
    Check ($said -match '(?i)nothing written is lost' -and $said -match 'initialize-workshop-controller-state\.ps1') "[older workshop file, approved past specify, E153] a later specify sync is refused, says nothing is lost and gives the way on: $said"

    Write-Host '--- The same, through the boundary sync ---'
    $p = New-Project -Features @('206-bug-bash', '207-next'); Save-Product $p; Add-SyncFiles $p
    Set-Approval $p -Feature '206-bug-bash'
    $other = Invoke-Sync $p 'clarify' '207-next'
    $active = Get-Content -LiteralPath (Join-Path $p.Root '.specrew/start-context.json') -Raw | ConvertFrom-Json -Depth 20
    Check ($other.Code -eq 0 -and [string]$active.session_state.feature_ref -ceq '207-next') "[another feature became active] $($other.Text)"
    $back = Invoke-Sync $p 'specify' '206-bug-bash'
    Check ($back.Code -ne 0 -and $back.Text -match '(?i)nothing written is lost') "[and back, E153] the first feature's approval on record does not let its repeated specify sync through $($back.Text)"
    Set-Approval $p -Feature '206-bug-bash' -Uncited
    $before = Get-TreeHash $p
    $refused = Invoke-Sync $p 'specify' '206-bug-bash'
    Check ($refused.Code -ne 0 -and $refused.Text -match '(?i)nothing written is lost') '[no approval on record] the repeated specify sync refuses and says nothing is lost'
    Check ((Get-TreeHash $p) -ceq $before) '[no approval on record] the refusal changes no file, and the recorded boundary stays'
    $later = Invoke-Sync $p 'plan' '206-bug-bash'
    Check ($later.Code -eq 0) "[no approval on record] a later boundary of that feature is not blocked $($later.Text)"

    # The same feature, whose approvals come from an older version. E153: the refusal no longer says that the next approval ends it,
    # because none does; a later approval typed now leaves it as it was.
    Set-Approval $p -Feature '206-bug-bash' -Uncited -To 'clarify'
    $refused = Invoke-Sync $p 'specify' '206-bug-bash'
    Check ($refused.Code -ne 0 -and $refused.Text -match '(?i)nothing written is lost' -and $refused.Text -notmatch '(?i)ends this refusal|next boundary approval') "[approvals of an older version, E153] the refusal says nothing is lost and promises no approval will end it $($refused.Text)"
    foreach ($f in @('plan.md', 'iterations/001/plan.md')) { [IO.Directory]::CreateDirectory((Split-Path -Parent (Join-Path $p.Dir $f))) | Out-Null; [IO.File]::WriteAllText((Join-Path $p.Dir $f), "# Plan`n", $utf8) }
    & git -C $p.Root add -A; & git -C $p.Root -c user.email=t@t -c user.name=t commit -q -m plan
    $later = Invoke-Sync $p 'plan' '206-bug-bash'
    $stop = [IO.File]::ReadAllText((Join-Path $p.Root '.specrew/runtime/pending-verdict-stop.md'))
    $marker = [regex]::Match($stop, '<!--\s*SPECREW-VERDICT-BOUNDARY:[^\r\n]*-->').Value
    $packet = "## What I Just Did`n`nWrote the plan.`n`n## Why I Stopped`n`nThe plan boundary needs your verdict. My recommendation: approve.`n`n## What Needs Your Review`n`nThe plan: file:///$($p.Root.Replace('\', '/'))/specs/206-bug-bash/plan.md`n`n## What Happens Next`n`nThe tasks.`n`n## Discussion Prompts`n`n1. Is the plan small enough?`n`n## What I Need From You`n`napproved for plan`n`n$marker"
    $null = Add-SpecrewTestShownQuestion -ProjectRoot (Join-Path $base 'no-question') -TranscriptPath $p.Transcript -Text $packet
    $null = Send-ThroughHook $p 'approved for plan'
    $newest = @((Get-Content -LiteralPath (Join-Path $p.Root '.specrew/start-context.json') -Raw | ConvertFrom-Json -Depth 20).boundary_enforcement.verdict_history)[-1]
    Check ([string]$newest.to_boundary -ceq 'plan' -and $newest.PSObject.Properties['turn_identity'] -and [string]$newest.turn_identity) "[approvals of an older version] the next approval, typed now, names its message $($later.Text)"
    $again = Invoke-Sync $p 'specify' '206-bug-bash'
    Check ($again.Code -ne 0 -and $again.Text -match '(?i)nothing written is lost') "[approvals of an older version, E153] after it, the specify sync is still refused: only the workshop answers or the skip line end it $($again.Text)"

    Write-Host '--- The phrase that skips the workshop ---'
    $p = New-Project -Features @('001-mdlink-checker', '002-next')
    Show-Question $p 'product-domain'
    $out = Send-ThroughHook $p $phrase -Times 2
    $skips = Get-Receipts $p 'workshop-skip'
    Check ($skips.Count -eq 1) "[typed at product-domain] one skip is recorded, also when the message arrives twice (got $($skips.Count))"
    Check ((Get-Receipts $p 'product-domain').Count -eq 0) '[typed at product-domain] it is not recorded as the product-domain answer'
    Check ($out -match '(?i)skip' -and $out.Contains('001-mdlink-checker') -and $out -match '(?i)product-domain[^\n]*still') '[typed at product-domain] the turn says what was recorded, for which feature, and that product-domain is still needed'
    $said = Get-Gate $p
    Check ($said -match '(?i)product-domain' -and $said -notmatch '(?i)no design workshop is recorded') '[skipped, product-domain open] the gate asks for product-domain only'
    Complete-Product $p
    $said = Get-Gate $p
    Check ($said -eq '') "[skipped, product-domain answered] the gate passes $said"
    $p2 = [pscustomobject]@{ Root = $p.Root; Ref = '002-next'; Dir = (Join-Path $p.Root 'specs/002-next') }
    Save-Product $p2
    Check ((Get-Gate $p2) -match '(?i)no design workshop is recorded') '[skipped for one feature] the next feature is refused'
    $state = Get-SpecrewWorkshopLifecycleState -ProjectRoot $p.Root -FeatureRef $p.Ref
    Check ([string]$state.status -ceq 'complete') "[skipped] the workshop no longer reads as open ($($state.status): $($state.reason))"
    $topic = Get-SpecrewWorkshopOpenTopic -ProjectRoot $p.Root
    Check ($null -ne $topic -and [string]$topic.feature_ref -ceq '002-next') '[skipped] the open topic is the other feature'

    Write-Host '--- Holding the workshop after the skip ---'
    Check ((Get-Gate $p) -eq '' -and (Get-State $p) -ceq 'complete') '[skipped] the gate and the state reader agree: done'
    Show-AgendaOnly $p
    Check ((Get-Gate $p) -match '(?i)opened again' -and (Get-State $p) -ceq 'active') '[agenda shown after the skip] the gate and the state reader agree: open'
    $state = Get-SpecrewWorkshopLifecycleState -ProjectRoot $p.Root -FeatureRef $p.Ref
    Check ([string]$state.status -ceq 'active') "[agenda shown after the skip] the workshop is open again ($($state.status): $($state.reason))"
    Complete-Agenda $p
    Check ((Get-Gate $p) -ne '' -and (Get-State $p) -ceq 'active') '[agenda confirmed after the skip] the gate and the state reader agree: open'
    Check ((Get-Gate $p) -match "'architecture-core'") '[agenda confirmed after the skip] the skip no longer counts: its lenses are asked for'
    Edit-File $p { $x.selected = @() }
    Check ((Get-Gate $p) -ne '') '[agenda confirmed after the skip] an emptied agenda is refused'
    Restore-File $p
    Complete-Lens $p 'architecture-core'; Complete-Lens $p 'code-implementation'
    Check ((Get-Gate $p) -eq '' -and (Get-State $p) -ceq 'complete') '[held after the skip] the gate and the state reader agree: done'

    Write-Host '--- Where the phrase does not count ---'
    $p = New-Project; Complete-Product $p; Show-Question $p 'agenda'
    $null = Send-Reply $p 'Skip the design workshop.'
    Check ((Get-Receipts $p 'workshop-skip').Count -eq 1 -and (Get-Gate $p) -eq '') '[typed at the agenda question] recorded, and the gate passes'
    $long = "Please skip the design workshop and build it."
    $p = New-Project; Show-Question $p 'product-domain'
    $out = Send-ThroughHook $p $long
    Check ((Get-Receipts $p 'workshop-skip').Count -eq 0 -and (Get-Receipts $p 'product-domain').Count -eq 0) '[inside a longer message] nothing is recorded'
    Check ($out.Contains($phrase) -and $out -match '(?i)on its own|by itself|alone') '[inside a longer message] the turn says how to type it'
    Check ($out -match 'was not used as your workshop answer' -and $out -match 'The question is still open') '[inside a longer message] the turn says the reply was not used and the question is still open'
    $p = New-Project; Complete-Product $p; Show-Question $p 'agenda'; $null = Send-Reply $p $phrase; Show-AgendaOnly $p; Show-Question $p 'agenda' -WithAgenda; $null = Send-Reply $p $phrase
    Check ((Get-Gate $p) -eq '' -and (Get-State $p) -ceq 'complete') '[typed again after the agenda was shown] it counts again'
    $p = New-Project; Complete-Product $p
    Show-AgendaOnly $p
    Show-Question $p 'agenda' -WithAgenda
    $null = Send-Reply $p $long
    Check ((Get-Receipts $p 'agenda').Count -eq 0 -and (Get-Receipts $p 'workshop-skip').Count -eq 0) '[inside a longer message, at the agenda] it neither skips nor confirms the agenda'
    $p = New-Project; Show-Question $p 'product-domain'
    $null = Send-ThroughHook $p $phrase -Origin 'host-injected'
    Check ((Get-Receipts $p 'workshop-skip').Count -eq 0) '[added by the host, or sent by another session] nothing is recorded'
    $p = New-Project; Show-Question $p 'product-domain' -Unmarked
    $null = Send-ThroughHook $p $phrase
    Check ((Get-Receipts $p 'workshop-skip').Count -eq 0) '[no marked question on screen] nothing is recorded'
    $p = New-Project; Complete-Product $p; Complete-Agenda $p; Show-Question $p 'lens' 'architecture-core'
    $out = Send-ThroughHook $p $phrase
    Check ((Get-Receipts $p 'workshop-skip').Count -eq 0 -and (Get-Receipts $p 'lens').Count -eq 0) '[typed at a lens question] neither a skip nor the lens answer is recorded'
    Check ($out -match 'you decide the remaining lenses') '[typed at a lens question] the turn says what closes the rest there'
    # 003 T033 (FR-114): a typed answer with blanks or line breaks at its two ends was recorded, and refused when it was used:
    # the receipt held the hash of the reply as the hook received it, and the cited message is read without them.
    Write-Host '--- Blanks and line breaks at the two ends of an answer ---'
    function Get-ProductReceipt($P) { return (Get-SpecrewWorkshopAuthorityReceipt -ProjectRoot $P.Root -FeatureRef $P.Ref -Phase 'product-domain' 2>$null) }
    function Set-StoredHash($P, [string]$Text) {
        # The receipt as a version before this one stored it: the hash of this text, not trimmed.
        $path = Join-Path $P.Root '.specrew/runtime/workshop-authority.jsonl'
        $row = [IO.File]::ReadAllText($path).Trim() | ConvertFrom-Json -Depth 12
        $row.response_hash = Get-SpecrewWorkshopAuthorityHash -Text $Text
        [IO.File]::WriteAllText($path, (($row | ConvertTo-Json -Depth 12 -Compress) + "`n"), $utf8)
    }
    $answer = "For one person.`n`nCommand line  only."
    foreach ($ends in @(
            @{ name = 'a blank before'; before = ' '; after = '' }, @{ name = 'a blank after'; before = ''; after = ' ' }, @{ name = 'a blank before and after'; before = ' '; after = ' ' }
            @{ name = 'a line break before'; before = "`n"; after = '' }, @{ name = 'a line break after'; before = ''; after = "`n" }, @{ name = 'a line break before and after'; before = "`r`n"; after = " `r`n" })) {
        $script:lead = $ends.before; $script:trail = $ends.after
        $p = New-Project; Show-Question $p 'product-domain'; $null = Send-Reply $p $answer
        Check ($null -ne (Get-ProductReceipt $p)) "[$($ends.name)] the answer is used"
        $typed = $ends.before + $answer + $ends.after
        $p = New-Project; Show-Question $p 'product-domain'; $null = Send-Reply $p $answer; Set-StoredHash $p $typed
        Check ($null -ne (Get-ProductReceipt $p)) "[$($ends.name), stored before this version] the answer is used, from the words its transcript holds"
    }
    $script:lead = ''; $script:trail = "`n"
    foreach ($other in ([ordered]@{ 'another text' = 'For a whole team.'; 'a line break inside taken out' = "For one person.`nCommand line  only."; 'a blank inside taken out' = "For one person.`n`nCommand line only." }).GetEnumerator()) {
        foreach ($tail in @('', "`n")) {
            $p = New-Project; Show-Question $p 'product-domain'; $null = Send-Reply $p $answer; Set-StoredHash $p ($other.Value + $tail)
            Check ($null -eq (Get-ProductReceipt $p)) "[$($other.Key)$(if ($tail) { ', with a line break after it' })] the receipt is refused"
        }
    }
    $p = New-Project; Show-Question $p 'product-domain'; $null = Send-Reply $p $answer; Set-StoredHash $p ($answer + ' ')
    Check ($null -eq (Get-ProductReceipt $p)) '[stored with other blanks at the end than the transcript holds] the receipt is refused'
    $p = New-Project; Show-Question $p 'product-domain'; $null = Send-Reply $p $answer; Set-StoredHash $p ($answer + "`n")
    [IO.File]::WriteAllText($p.Transcript, [IO.File]::ReadAllText($p.Transcript).Replace('For one person.', 'For two persons.'), $utf8)
    Check ($null -eq (Get-ProductReceipt $p)) '[stored before this version, the transcript holds another text] the receipt is refused'
    $p = New-Project; Show-Question $p 'product-domain'; $null = Send-Reply $p $answer; Set-StoredHash $p ($answer + "`n")
    Remove-Item -LiteralPath $p.Transcript -Force
    Check ($null -eq (Get-ProductReceipt $p)) '[stored before this version, the transcript is missing] the receipt is refused'
    $script:lead = " `n"; $script:trail = " `n"
    $held2 = $null; $why = ''
    try { $held2 = New-HeldWorkshop } catch { $why = [string]$_.Exception.Message }
    Check ($null -ne $held2 -and (Get-Gate $held2) -eq '') "[every answer of a workshop] the agenda is confirmed, each lens closes and the gate passes $why"
    $p = New-Project; Show-Question $p 'product-domain'; $null = Send-Reply $p $phrase
    $skip = Get-SpecrewWorkshopSkipReceipt -ProjectRoot $p.Root -FeatureRef $p.Ref 2>$null
    Check ($null -ne $skip -and [string]$skip.response_text -ceq $phrase) '[the phrase that skips the workshop] it is used, and stored without them'
    $script:lead = ''; $script:trail = ''
    $p = New-Project; Complete-Product $p; Complete-Agenda $p; Show-Question $p 'lens' 'architecture-core'
    $script:lead = ' '; $script:trail = "`n"
    $null = Send-Reply $p 'you decide the remaining lenses'
    $script:lead = ''; $script:trail = ''
    foreach ($lens in @('architecture-core', 'code-implementation')) {
        $got = Get-SpecrewWorkshopAuthorityReceipt -ProjectRoot $p.Root -FeatureRef $p.Ref -Phase 'lens' -Lens $lens 2>$null
        Check ($null -ne $got -and [string]$got.confirmation -ceq 'human-delegated') "[a delegation of all remaining lenses] it is used for $lens"
    }

    # The plain case, as a desktop app sends it: every reply is one line and one line feed.
    $script:lead = ''; $script:trail = "`n"
    $plain = $null; $why = ''
    try { $plain = New-HeldWorkshop } catch { $why = [string]$_.Exception.Message }
    Check ($null -ne $plain -and $null -ne (Get-ProductReceipt $plain)) "[one line and one line feed] the product-domain answer is used $why"
    Check ($null -ne $plain -and (Get-Receipts $plain 'agenda').Count -eq 1 -and [string]([IO.File]::ReadAllText($plain.File) | ConvertFrom-Json -Depth 20).agenda_status -ceq 'confirmed') '[one line and one line feed] the agenda step takes the confirmation'
    Check ($null -ne $plain -and (Get-Receipts $plain 'lens').Count -eq 2 -and (Get-Gate $plain) -eq '') '[one line and one line feed] each lens closes and the gate passes'
    $script:lead = ''; $script:trail = ''
    # One typed message answers one question, also when its first receipt was stored before this version. On a host whose
    # conversation cannot be read, where the question-on-screen check decides nothing.
    $env:COPILOT_HOME = Join-Path $base 'no-copilot'
    $p = New-Project; Complete-Product $p; Complete-Agenda $p; Show-Question $p 'lens' 'architecture-core'
    $reply = "Keep it in one script.`n"
    $send = @{ ProjectRoot = $p.Root; Response = $reply; HostKind = 'copilot'; SourceEvent = 'UserPromptSubmit'; TurnOrigin = 'typed-user'; MessageId = 'prompt-t033-one' }
    $send.TurnIdentity = Register-SpecrewTestNoTranscriptHostTurn -ProjectRoot $p.Root -Text $reply -MessageId $send.MessageId
    $first = Write-SpecrewWorkshopAuthorityReceipt @send
    $path = Join-Path $p.Root '.specrew/runtime/workshop-authority.jsonl'
    [IO.File]::WriteAllText($path, [IO.File]::ReadAllText($path).Replace([string]$first.response_hash, (Get-SpecrewWorkshopAuthorityHash -Text $reply)), $utf8)
    $again = Write-SpecrewWorkshopAuthorityReceipt @send
    Check ($null -ne $again -and [string]$again.receipt_id -ceq [string]$first.receipt_id -and (Get-Receipts $p 'lens').Count -eq 1) "[the same message delivered again for the same lens, its receipt stored before this version] one record, and no refusal ($((Get-Receipts $p 'lens').Count) receipts)"
    $record = Join-Path $p.Root '.specrew/handover/workshop-question.json'
    [IO.File]::WriteAllText($record, [IO.File]::ReadAllText($record).Replace('"architecture-core"', '"code-implementation"'), $utf8)
    $second = Write-SpecrewWorkshopAuthorityReceipt @send
    $reason = [string]$script:SpecrewWorkshopLastReceiptOutcome.reason
    Check ($null -ne $first -and $null -eq $second -and $reason -clike 'reply-already-used:*' -and (Get-Receipts $p 'lens').Count -eq 1) "[one message, its first receipt stored before this version, the next lens open] it is not recorded for the next lens ($((Get-Receipts $p 'lens').Count) receipts; $reason)"
    $send.MessageId = 'prompt-t033-two'; $send.TurnIdentity = Register-SpecrewTestNoTranscriptHostTurn -ProjectRoot $p.Root -Text $reply -MessageId $send.MessageId
    $third = Write-SpecrewWorkshopAuthorityReceipt @send
    Check ($null -ne $third -and [string]$third.lens -ceq 'code-implementation' -and (Get-Receipts $p 'lens').Count -eq 2) '[another message with the same words, the next lens open] it is that lens''s answer, as before'
    $env:COPILOT_HOME = $savedCopilot

    Write-Host '--- A host whose conversation cannot be read ---'
    foreach ($readable in @($false, $true)) {
        $name = if ($readable) { 'question checked' } else { 'question not checked' }
        $p = New-Project; Show-Question $p 'product-domain'
        if ($readable) { $null = Send-ThroughHook $p $phrase }
        else { $env:COPILOT_HOME = Join-Path $base 'no-copilot'; $null = & pwsh -NoProfile -File $provider --project-root $p.Root --host-kind copilot --source-event UserPromptSubmit --last-user-message $phrase --turn-origin typed-user 2>&1 }
        Check ((Get-Receipts $p 'workshop-skip').Count -eq 1) "[$name] the skip is recorded"
        Copy-Item -LiteralPath (Join-Path $scripts 'declare-turn-end.ps1') -Destination (Join-Path $p.Root '.specify/extensions/specrew-speckit/scripts') -Force
        [IO.File]::WriteAllText((Join-Path $p.Root '.specrew/runtime/pending-verdict-stop.md'), "# Pending Verdict Stop`n`nBoundary to ask for: none -> specify`n`nHuman approval phrase: approved for specify`n`nMarker last line exactly:`n<!-- SPECREW-VERDICT-BOUNDARY: none -> specify -->`n`nFeature: $($p.Ref)`n", $utf8)
        $lines = Get-PacketLines $p
        Check ($lines -match 'approved for specify') "[$name] the approval lines are given $(if ($lines -notmatch 'approved for specify') { $lines })"
        Check (($lines -match '(?i)could not check that the workshop question was on your screen') -eq (-not $readable)) "[$name] the approval packet says so only when it could not be checked"
        Check ($lines -notmatch 'could not check whether the design workshop') "[$name] it does not say that the skip could not be looked up"
        # The same packet when the recorded answers cannot be read: the approval lines stay, and the human is told.
        $store = Join-Path $p.Root '.specrew/runtime/workshop-authority.jsonl'; $storeText = [IO.File]::ReadAllText($store)
        [IO.File]::AppendAllText($store, "{ not a record`n", $utf8)
        $lines = Get-PacketLines $p
        Check ($lines -match 'approved for specify' -and $lines.Contains("Specrew could not check whether the design workshop of feature $($p.Ref) was skipped.")) "[$name, the recorded answers unreadable] the approval lines are given, and the packet says the skip could not be looked up"
        [IO.File]::WriteAllText($store, $storeText, $utf8)
        Complete-Product $p
        Check ((Get-Gate $p) -eq '') "[$name] with the product-domain answer, the gate passes"
    }
    $p = New-Project; Complete-Product $p
    $forged = [ordered]@{ schema_version = '1'; receipt_id = ('f' * 64); feature_ref = $p.Ref; iteration_number = ''; phase = 'workshop-skip'; lens = ''; question_hash = 'q'; response_hash = (Get-SpecrewWorkshopAuthorityHash -Text $phrase); response_text = $phrase
        confirmation = 'human-skipped'; confirmation_scope = 'explicit-workshop-skip'; source_event = 'UserPromptSubmit'; host_kind = 'claude'; recorded_at = [DateTimeOffset]::UtcNow.ToString('o') }
    [IO.File]::AppendAllText((Join-Path $p.Root '.specrew/runtime/workshop-authority.jsonl'), (($forged | ConvertTo-Json -Compress) + "`n"), $utf8)
    Check ((Get-Gate $p) -ne '') '[a receipt that names no typed message] the gate refuses'
    # The same receipt naming a message the human did type, with other words.
    $p = New-Project; Complete-Product $p
    $words = 'Go on with the specification.'
    $turn = New-SpecrewTypedTurnFixture -ProjectRoot $p.Root -Text $words
    $forged['feature_ref'] = $p.Ref; $forged['response_text'] = $words; $forged['response_hash'] = (Get-SpecrewWorkshopAuthorityHash -Text $words); $forged['turn_identity'] = [string]$turn.TurnIdentity
    [IO.File]::AppendAllText((Join-Path $p.Root '.specrew/runtime/workshop-authority.jsonl'), (($forged | ConvertTo-Json -Compress) + "`n"), $utf8)
    Check ((Get-Gate $p) -ne '') '[a receipt that names a typed message with other words] the gate refuses'
    # The phrase typed, and the product-domain files written without the human's answer.
    $p = New-Project; Show-Question $p 'product-domain'; $null = Send-Reply $p $phrase; Save-Product $p
    Check ((Get-Receipts $p 'workshop-skip').Count -eq 1 -and (Get-State $p) -eq 'active') "[skipped, the product-domain answer missing] the workshop still reads as open ($(Get-State $p))"
    Check ((Get-Gate $p) -match 'product-domain') '[skipped, the product-domain answer missing] the gate refuses and names it'
}
finally {
    $env:COPILOT_HOME = $savedCopilot
    if (Test-Path -LiteralPath $base) { Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue }
}
Write-Host "$($script:checks) checks, $($script:failures) failed"
if ($script:failures -gt 0) { exit 1 }
exit 0
