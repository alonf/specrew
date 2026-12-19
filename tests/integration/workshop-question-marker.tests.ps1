# specrew-test-home: not-a-writer - builds its fixture projects under the system temporary directory and runs only the
# projects' own providers there; it writes nothing outside the fixtures.
#
# Feature 207 E84b: A WORKSHOP ANSWER BELONGS TO THE QUESTION THE HUMAN WAS SHOWN. Through the real Stop and prompt
# providers: one walk to a confirmed agenda, then a copy of that project for each case.
#
# The record of the open question said which lens was open, not that its question was on screen. So a message that asked
# something else, or nothing, put the next reply on that lens.
[CmdletBinding()]
param([string]$ModuleRoot = (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent), [string]$Only = '*')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:failures = 0; $script:checks = 0
function Check([bool]$Condition, [string]$Label) {
    $script:checks++
    if ($Condition) { Write-Host "PASS: $Label" } else { $script:failures++; Write-Host "FAIL: $Label" }
}
$base = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('e84b-marker-' + [guid]::NewGuid().ToString('N').Substring(0, 10))))
$scripts = Join-Path $ModuleRoot 'extensions/specrew-speckit/scripts'
$declarer = Join-Path $scripts 'declare-turn-end.ps1'
$handover = Join-Path $ModuleRoot 'scripts/internal/specrew-handover-provider.ps1'
$feature = '001-mdlink-checker'
$priorModule = $env:SPECREW_MODULE_PATH; $priorProfile = $env:SPECREW_USER_PROFILE_PATH
$env:SPECREW_MODULE_PATH = $ModuleRoot
$script:token = ''; $script:promptId = ''; $script:lastUuid = ''
function Use-Project([string]$Path) {
    $script:root = $Path
    $script:featureDir = Join-Path $Path "specs/$feature"
    $script:transcript = Join-Path $Path '.specrew/runtime/replay.jsonl'
    $script:provider = Join-Path $Path '.specify/extensions/specrew-speckit/scripts/specrew-conformance-provider.ps1'
    $script:questionPath = Join-Path $Path '.specrew/handover/workshop-question.json'
    $env:SPECREW_USER_PROFILE_PATH = Join-Path $Path '.specrew/profile.yml'
}
function Add-Turn([string]$Role, [string]$Text, [switch]$Injected) {
    $script:lastUuid = [guid]::NewGuid().ToString()
    $entry = [ordered]@{ type = $Role; uuid = $script:lastUuid; sessionId = 'replay'; message = @{ content = @(@{ type = 'text'; text = $Text }) } }
    if ($Role -eq 'user') {
        $script:promptId = 'prompt-' + [guid]::NewGuid().ToString('N').Substring(0, 12); $entry['promptId'] = $script:promptId
        if ($Injected) { $entry['origin'] = @{ kind = 'task-notification' }; $entry['turnOrigin'] = 'task-notification'; $entry['promptSource'] = 'system' }
        else { $entry['origin'] = @{ kind = 'human' }; $entry['turnOrigin'] = 'human'; $entry['promptSource'] = 'typed' }
    }
    [IO.File]::AppendAllText($script:transcript, (($entry | ConvertTo-Json -Depth 6 -Compress) + "`n"), [Text.UTF8Encoding]::new($false))
}
function Invoke-Conformance([string]$Event) {
    Push-Location $script:root
    try { return (@(& pwsh -NoProfile -File $script:provider --host-kind claude --source-event $Event --session-id replay --transcript-path $script:transcript 2>&1) -join "`n") }
    finally { Pop-Location }
}
function Send-Prompt([string]$Text, [string]$TurnOrigin = 'typed-user', [string]$MessageId = $script:promptId) {
    return (@(& pwsh -NoProfile -File $handover --project-root $script:root --host-kind claude --source-event UserPromptSubmit --last-user-message $Text --transcript-path $script:transcript --session-id replay --turn-origin $TurnOrigin --message-identity declared --message-id $MessageId 2>&1) -join "`n")
}
function Prompt([string]$Text) {
    Add-Turn user $Text
    $start = Invoke-Conformance UserPromptSubmit
    $match = [regex]::Match($start, '-Token (?<token>[a-f0-9]{32})')
    if ($match.Success) { $script:token = $match.Groups['token'].Value }
    return (Send-Prompt $Text)
}
function Declare([string]$Kind = 'conversational') {
    $out = @(& pwsh -NoProfile -File $declarer -ProjectRoot $script:root -Kind $Kind -Token $script:token -AsJson 2>&1) -join "`n"
    if ($LASTEXITCODE -ne 0) { throw "Declaration failed: $out" }
}
function Stop-With([string]$Text) { Add-Turn assistant $Text; return Invoke-Conformance Stop }
function Close-Lens([string]$Lens, [string]$Decision) {
    Set-Content -LiteralPath (Join-Path $script:featureDir "workshop/$Lens.md") -Value "# $Lens`n`n$Decision" -Encoding UTF8
    $out = @(& pwsh -NoProfile -File (Join-Path $scripts 'confirm-workshop-lens.ps1') -ProjectRoot $script:root -FeatureRef $feature -Lens $Lens -Depth light -Agenda 'Does this pre-answered record stand?' -Decision $Decision 2>&1) -join "`n"
    return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = $out }
}
function Get-Record { if (-not (Test-Path -LiteralPath $script:questionPath)) { return $null }; return (Get-Content -LiteralPath $script:questionPath -Raw | ConvertFrom-Json) }
function Get-Field($Object, [string]$Name) { if ($null -eq $Object) { return '' }; $p = $Object.PSObject.Properties[$Name]; if ($p) { return [string]$p.Value }; return '' }
function Get-LensAnswers([string]$Lens) {
    $p = Join-Path $script:root '.specrew/runtime/workshop-authority.jsonl'; if (-not (Test-Path -LiteralPath $p)) { return , @() }
    return , @([IO.File]::ReadAllLines($p) | Where-Object { $_.Trim() } | ForEach-Object { $_ | ConvertFrom-Json } | Where-Object { [string]$_.phase -eq 'lens' -and [string]$_.lens -eq $Lens })
}
function Marked([string]$Body, [string]$Lens = 'architecture-core', [string]$Visible = $Lens, [string]$Phase = 'lens') { return ("{0}`n`nWorkshop question: {4} / {1}`n<!-- SPECREW-WORKSHOP-QUESTION: {2} {4}/{3} -->" -f $Body, $Visible, $feature, $Lens, $Phase) }
function Get-OldIdentity([string[]]$Parts) { return (-join ([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($Parts -join '|')) | ForEach-Object { $_.ToString('x2') })) }
function Test-Blocked([string]$Output) { return ($Output.Contains('<<<SPECREW-STOP-BLOCK>>>')) }
$script:copies = New-Object System.Collections.Generic.List[string]
function Case([string]$Name, [scriptblock]$Body) {
    if ($Name -notlike $Only) { return }
    Write-Host "--- $Name ---"
    $copy = $base + '-' + $script:copies.Count; $script:copies.Add($copy)
    Copy-Item -LiteralPath $base -Destination $copy -Recurse -Force
    Use-Project $copy
    $script:token = $script:baseToken
    & $Body
}
$ask = 'Architecture: one script that lists files, extracts links, resolves and checks them. Does this match your pre-answer?'
$answer = 'Keep it one script, no shared state.'
try {
    Use-Project $base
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
    $null = Stop-With (Marked $opening 'product-domain' 'product-domain' 'product-domain')
    $null = Prompt 'move on'
    Copy-Item -LiteralPath (Join-Path $ModuleRoot 'tests/fixtures/beta4-agenda-clearing/001-mdlink-checker/workshop/product-domain.yml') -Destination (Join-Path $featureDir 'workshop/product-domain.yml')
    $closed = Close-Lens product-domain 'The supplied user, pain, MVP, non-goals and PowerShell constraints stand; light depth.'
    Check ($closed.ExitCode -eq 0) ("product-domain closes on its scoped reply: $($closed.Output)")
    $agendaBinding = [ordered]@{
        selected=@(@{lens='architecture-core';depth='light';decision='One script; enumerate files, extract links, resolve and check; no shared state or configuration.'},@{lens='code-implementation';depth='light';decision='Specrew defaults for a single PowerShell 7 script; no dependencies.'})
        skipped=@('component-design','requirements-nfr','ui-ux','data-storage','security-compliance','integration-api','devops-operations','observability-resilience' | ForEach-Object { @{lens=$_;reason='single-script CLI; nothing to decide here'} })
    } | ConvertTo-Json -Depth 8 -Compress
    $agenda = @(& (Join-Path $scripts 'confirm-workshop-agenda.ps1') -ProjectRoot $root -FeatureRef $feature -AgendaJson $agendaBinding -RenderOnly) -join "`n"
    Declare
    # WA6: a Stop that blocks while a marked question is open tells the agent to carry the question, and its two lines, on.
    $blocked = Stop-With (Marked 'Shall we work with the agenda I prepared?' 'product-domain' 'product-domain' 'agenda')
    Check (Test-Blocked $blocked) 'WA6: the agenda that was never shown still holds the turn'
    Check ($blocked.Contains('Workshop question: agenda / product-domain') -and $blocked.Contains("<!-- SPECREW-WORKSHOP-QUESTION: $feature agenda/product-domain -->")) 'WA6: the block carries both lines of the open question'
    $null = Stop-With (Marked $agenda 'product-domain' 'product-domain' 'agenda')
    $null = Prompt 'yes'
    $null = @(& (Join-Path $scripts 'confirm-workshop-agenda.ps1') -ProjectRoot $root -FeatureRef $feature -AgendaJson $agendaBinding)
    $controller = Get-Content (Join-Path $featureDir 'lens-applicability.json') -Raw | ConvertFrom-Json
    Check ($controller.agenda_status -eq 'confirmed') 'the typed yes confirms the agenda'

    $script:baseToken = $script:token

    Case 'WM1 a marked question is recorded as shown, and its answer is accepted' {
        Declare; $stop = Stop-With (Marked $ask); $shown = $script:lastUuid; $r = Get-Record
        Check (-not (Test-Blocked $stop)) 'WM1: the Stop is not blocked'
        Check ((Get-Field $r 'presentation') -eq 'marker-v1') ("WM1: the record says the question was shown with its marker ('$(Get-Field $r 'presentation')')")
        Check ((Get-Field $r 'presented_record') -eq $shown) 'WM1: the record names the message that showed it'
        Check ((Get-Field $r 'question') -eq $ask) 'WM1: the question is recorded without its two lines'
        $out = Prompt $answer
        Check ((Get-LensAnswers 'architecture-core').Count -eq 1) 'WM1: the answer is recorded for the lens'
        Check ($out -match 'recorded' -and $out -match 'architecture-core') 'WA7: the turn says the answer was recorded, and for which lens'
    }
    Case 'WM2, WM4, WM6 a message without the marker' {
        $before = if (Test-Path -LiteralPath $script:questionPath) { [IO.File]::ReadAllText($script:questionPath) } else { '' }
        Declare; $stop = Stop-With 'I looked at your folder layout. Do you want me to list the files I found?'
        $after = if (Test-Path -LiteralPath $script:questionPath) { [IO.File]::ReadAllText($script:questionPath) } else { '' }
        Check (-not (Test-Blocked $stop)) 'WM2: the Stop is not blocked'
        Check ($before -ceq $after) 'WM2: the record is not rewritten from an unmarked message'
        $out = Prompt 'yes, list them'
        Check ((Get-LensAnswers 'architecture-core').Count -eq 0) ('WM4: the reply is not recorded as the lens answer (' + (Get-LensAnswers 'architecture-core').Count + ' recorded)')
        Check ($out -match 'not shown with its marker' -and $out -match 'Nothing you wrote is lost') 'WM4: the turn says so, and that nothing is lost'
    }
    # A reply that was not recorded is always said, as a possibility, once for each open question, whatever the message before it
    # looked like: whether a message asks something cannot be read from its words in every language.
    Case 'WQ1 a status message, then a reply' {
        Declare; $null = Stop-With 'I read your three files. The folder holds 40 Markdown files.'
        $out = Prompt 'thanks'
        Check ((Get-LensAnswers 'architecture-core').Count -eq 0 -and $out -match 'If you were answering the workshop question, it was not recorded') 'WQ1: it is said once, as a possibility'
        $null = Stop-With 'The scan is done.'
        $out = Prompt 'good'
        Check ($out -notmatch 'workshop (question|answer)') 'WQ1: and not again for the same open question'
    }
    Case 'WQ2 a question that is not the workshop question, then a reply' {
        Declare; $null = Stop-With 'Do you want me to list the files I found?'
        $out = Prompt 'yes, list them'
        Check ($out -match 'If you were answering the workshop question, it was not recorded') 'WQ2: what is said is a possibility, not a claim'
        Check ($out -notmatch 'your last reply was not used') 'WQ2: ordinary talk is not called a lost answer'
        $null = Stop-With 'Here they are. Shall I sort them?'
        $out = Prompt 'yes please'
        Check ($out -notmatch 'workshop (question|answer)') 'WQ2: it is said once, not on every turn'
        $null = Stop-With (Marked $ask); $null = Prompt $answer
        Check ((Get-LensAnswers 'architecture-core').Count -eq 1) 'WQ2: the workshop question is answered as usual afterwards'
    }
    Case 'WQ3 a workshop question with no question mark and no marker' {
        Declare; $null = Stop-With "Architecture. Choose A or B.`n`nA: one script.`nB: a module."
        $out = Prompt 'A'
        Check ((Get-LensAnswers 'architecture-core').Count -eq 0 -and $out -match 'If you were answering the workshop question, it was not recorded') 'WQ3: the human is told that the choice was not recorded'
    }
    Case 'WQ5 a question in another script with no question mark and no marker' {
        Declare; $null = Stop-With "ארכיטקטורה. נא לבחור א או ב.`n`nא: סקריפט אחד.`nב: מודול."
        $out = Prompt 'א'
        Check ((Get-LensAnswers 'architecture-core').Count -eq 0 -and $out -match 'If you were answering the workshop question, it was not recorded') 'WQ5: the human is told that the choice was not recorded'
    }
    Case 'WQ4 a question that ends with a full-width question mark' {
        Declare; $stop = Stop-With ('How do you want it' + [char]0xFF1F)
        Check ($stop -match 'If this was a workshop question') 'WQ4: the agent is reminded of the two lines'
    }
    # The field that says a workshop records typed answers is in a file the agent can write, so it decides nothing here.
    Case 'WO1 a current workshop whose typed-answers field was removed' {
        $before = [IO.File]::ReadAllText($script:questionPath)
        $file = Join-Path $script:featureDir 'lens-applicability.json'; $whole = [IO.File]::ReadAllText($file)
        $state = $whole | ConvertFrom-Json; $state.PSObject.Properties.Remove('human_turn_contract')
        [IO.File]::WriteAllText($file, ($state | ConvertTo-Json -Depth 20))
        Declare; $stop = Stop-With 'Shall I make it a module instead?'
        Check ([IO.File]::ReadAllText($script:questionPath) -ceq $before) 'WO1: the marker is still looked for, so an unmarked message does not replace the record'
        Check ($stop -match 'If this was a workshop question') 'WO1: and the agent is still reminded of the two lines'
        $null = Prompt 'yes please'
        Check ((Get-LensAnswers 'architecture-core').Count -eq 0) 'WO1: the reply is not recorded while the field is missing'
        Check ((Close-Lens architecture-core 'A module.').ExitCode -ne 0) 'WO1: the lens does not close'
        $null = Stop-With 'Is a module fine?'; [IO.File]::WriteAllText($file, $whole)
        $null = Prompt 'yes, a module'
        Check ((Get-LensAnswers 'architecture-core').Count -eq 0) 'WO1: nor when the field is put back before the reply'
    }
    Case 'WO2 a workshop file from before typed answers' {
        $file = Join-Path $script:featureDir 'lens-applicability.json'; $state = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
        foreach ($name in @('human_turn_contract', 'agenda_turn_receipt', 'agenda_digest')) { $state.PSObject.Properties.Remove($name) }
        [IO.File]::WriteAllText($file, ($state | ConvertTo-Json -Depth 20)); Remove-Item -LiteralPath (Join-Path $script:root '.specrew/runtime/workshop-authority.jsonl')
        Remove-Item -LiteralPath $script:questionPath -ErrorAction SilentlyContinue
        Declare; $stop = Stop-With $ask
        Check (-not (Test-Blocked $stop) -and (Get-Field (Get-Record) 'lens') -eq 'architecture-core') 'WO2: its open question is recorded as before'
        $null = Prompt $answer
        Check ((Get-LensAnswers 'architecture-core').Count -eq 0) 'WO2: no typed answer is recorded for it, as before'
        Check ((Close-Lens architecture-core 'One script.').ExitCode -ne 0) 'WO2: and the lens writer does not close its lens, as before'
    }
    # A record with no presentation field is from before this rule, and is trusted when the last message is its question. The turn
    # end of this version always writes the field, so a record without it that passes a turn end was not left by an update.
    Case 'WO3 a record without its presentation field, written before the turn ends' {
        $other = 'I can also tidy the folder names while I am here. Shall I do that?'
        Declare
        $forged = [ordered]@{ schema = 'v3'; status = 'workshop-active'; scope = 'feature'; feature_ref = $feature; iteration_number = ''; lens = 'architecture-core'; phase = 'lens'; agenda_status = 'confirmed'; question = $other
            message_hash = (Get-OldIdentity @('feature', $feature, '', 'architecture-core', $other)); artifact_path = (Join-Path $script:featureDir 'lens-applicability.json'); recorded_at = [DateTimeOffset]::UtcNow.ToString('o') }
        [IO.File]::WriteAllText($script:questionPath, ($forged | ConvertTo-Json))
        $null = Stop-With $other
        $out = Prompt 'yes, do that'
        Check ((Get-LensAnswers 'architecture-core').Count -eq 0) 'WO3: the reply to another question is not recorded as the lens answer'
        Check ($out -match 'If you were answering the workshop question, it was not recorded') 'WO3: and the human is told'
    }
    Case 'WM3 the marker names another lens' {
        Declare; $null = Stop-With (Marked $ask 'code-implementation')
        Check ((Get-Field (Get-Record) 'phase') -ne 'lens') 'WM3: no lens question is recorded as shown'
        $null = Prompt $answer
        Check ((Get-LensAnswers 'architecture-core').Count -eq 0 -and (Get-LensAnswers 'code-implementation').Count -eq 0) 'WM3: the reply is recorded for neither lens'
    }
    Case 'WM5 the visible line and the marker disagree' {
        Declare; $null = Stop-With (Marked $ask 'architecture-core' 'code-implementation')
        Check ((Get-Field (Get-Record) 'phase') -ne 'lens') 'WM5: no lens question is recorded as shown'
        $null = Prompt $answer
        Check ((Get-LensAnswers 'architecture-core').Count -eq 0) 'WM5: the reply is not recorded'
    }
    Case 'WA1 an unmarked follow-up after the marked question' {
        Declare; $null = Stop-With (Marked $ask)
        $null = Stop-With 'Nothing else is needed from my side.'
        $null = Prompt $answer
        Check ((Get-LensAnswers 'architecture-core').Count -eq 1) 'WA1: the answer is accepted'
        Check ((Get-Field (Get-Record) 'presentation') -eq 'marker-v1') 'WA1: the record still names the marked question'
    }
    Case 'WA2 the first Stop never recorded the question, and the span is long' {
        Add-Turn assistant (Marked $ask); $shown = $script:lastUuid
        $pad = [Text.StringBuilder]::new(); for ($i = 0; $i -lt 260; $i++) { [void]$pad.AppendLine((@{ type = 'user'; message = @{ role = 'user'; content = @(@{ type = 'tool_result'; tool_use_id = "t$i"; content = "result $i" }) } } | ConvertTo-Json -Depth 6 -Compress)) }
        [IO.File]::AppendAllText($script:transcript, $pad.ToString().Replace("`r", ''))
        Declare; $null = Stop-With 'Nothing else is needed from my side.'
        Check ((Get-Field (Get-Record) 'presented_record') -eq $shown) 'WA2: the later Stop finds the marked message behind 260 tool records'
        $null = Prompt $answer
        Check ((Get-LensAnswers 'architecture-core').Count -eq 1) 'WA2: the answer is accepted'
    }
    Case 'WA3 two marked questions in one turn' {
        Add-Turn assistant (Marked 'An older question, about the code?' 'code-implementation'); Declare; $null = Stop-With (Marked $ask)
        $null = Prompt $answer
        Check ((Get-LensAnswers 'architecture-core').Count -eq 1 -and (Get-LensAnswers 'code-implementation').Count -eq 0) 'WA3: the answer belongs to the newer one, and only to it'
        Add-Turn assistant (Marked $ask); $null = Stop-With (Marked 'A newer question, about the code?' 'code-implementation')
        $null = Prompt 'For the newer one.'
        Check ((Get-LensAnswers 'architecture-core').Count -eq 1) 'WA3: an older marked question is not answered once a newer one is shown'
    }
    Case 'WA4 a host-injected turn between question and answer' {
        Declare; $null = Stop-With (Marked $ask)
        Add-Turn user '<task-notification>a background task ended</task-notification>' -Injected
        $null = Send-Prompt '<task-notification>a background task ended</task-notification>' 'host-injected'
        Check ((Get-LensAnswers 'architecture-core').Count -eq 0) 'WA4: the injected turn is not the answer'
        $null = Stop-With 'The background task ended.'
        $null = Prompt $answer
        Check ((Get-LensAnswers 'architecture-core').Count -eq 1) 'WA4: it does not end the span either: the answer is accepted'
    }
    Case 'WA5 the marked question came before an earlier typed reply' {
        Declare; $null = Stop-With (Marked $ask)
        Add-Turn user 'One moment, what is an anchor?'
        Add-Turn assistant 'A heading that a link points to. Shall I go on?'
        $null = Prompt 'yes'
        Check ((Get-LensAnswers 'architecture-core').Count -eq 0) ('WA5: the reply to the later message is not the lens answer (' + (Get-LensAnswers 'architecture-core').Count + ' recorded)')
    }
    Case 'WB1, W2 a record the agent wrote' {
        Declare; $null = Stop-With 'I am reading your files. Shall I go on?'
        $r = Get-Record
        if ($null -eq $r) { Check $false 'WB1: there is a record to forge' } else {
            $r | Add-Member -NotePropertyName presentation -NotePropertyValue 'transcript-unavailable' -Force
            [IO.File]::WriteAllText($script:questionPath, ($r | ConvertTo-Json -Depth 8))
            $null = Prompt 'yes'
            Check ((Get-LensAnswers 'architecture-core').Count -eq 0) 'WB1: "transcript-unavailable" does not pass while the transcript can be read'
            $r.presentation = 'marker-v1'; $r | Add-Member -NotePropertyName presented_record -NotePropertyValue ([guid]::NewGuid().ToString()) -Force
            [IO.File]::WriteAllText($script:questionPath, ($r | ConvertTo-Json -Depth 8))
            $null = Prompt 'yes, go on'
            Check ((Get-LensAnswers 'architecture-core').Count -eq 0) 'W2: "marker-v1" that names no real message does not pass'
        }
    }
    Case 'WL1, WL2 a question recorded before this rule' {
        # The record an earlier version wrote: the same fields without the presentation, made from the whole last message.
        Declare; $null = Stop-With (Marked $ask); $r = Get-Record
        $old = [ordered]@{}; foreach ($f in $r.PSObject.Properties) { if ($f.Name -notin @('presentation', 'presented_record')) { $old[$f.Name] = $f.Value } }
        $old['message_hash'] = Get-OldIdentity @('feature', $feature, '', 'architecture-core', $ask)
        $lines = @([IO.File]::ReadAllLines($script:transcript)); $last = $lines[-1] | ConvertFrom-Json; $last.message.content[0].text = $ask; $lines[-1] = ($last | ConvertTo-Json -Depth 6 -Compress)
        [IO.File]::WriteAllLines($script:transcript, $lines); [IO.File]::WriteAllText($script:questionPath, ($old | ConvertTo-Json -Depth 8))
        Add-Turn assistant 'By the way, do you use Windows?'
        $null = Prompt 'yes'
        Check ((Get-LensAnswers 'architecture-core').Count -eq 0) 'WL2: a reply to another message does not answer the older record'
        Add-Turn assistant $ask
        $null = Prompt $answer
        Check ((Get-LensAnswers 'architecture-core').Count -eq 1) 'WL1: a question left open by the update is still answered'
        $null = Send-Prompt $answer
        Check ((Get-LensAnswers 'architecture-core').Count -eq 1) 'WL1: the same message again is the same answer'
    }
    Case 'WB2 a Claude transcript that cannot be read' {
        Declare; $null = Stop-With (Marked $ask); $null = Add-Turn user $answer
        [IO.File]::Move($script:transcript, $script:transcript + '.away')
        $out = Send-Prompt $answer
        Check ((Get-LensAnswers 'architecture-core').Count -eq 0) 'WB2: on Claude an unreadable transcript refuses the reply'
        Check ($out -match 'could not read the conversation') 'WB2: and says that this is why'
    }
    Case 'WT1 an older message delivered again after a later question' {
        $null = Stop-With 'Do you want the long version?'
        $null = Prompt 'the short one'; $oldId = $script:promptId
        Check ((Get-LensAnswers 'architecture-core').Count -eq 0) 'WT1: the first reply answered no marked question'
        Declare; $null = Stop-With (Marked $ask)
        $null = Send-Prompt 'the short one' 'typed-user' $oldId
        Check ((Get-LensAnswers 'architecture-core').Count -eq 0) 'WT1: delivered again, it does not answer the question shown after it'
    }
    Case 'WA8 the previous typed message lies before the part that is read' {
        $pad = [Text.StringBuilder]::new(); $chunk = 'x' * 4000
        for ($i = 0; $i -lt 560; $i++) { [void]$pad.Append((@{ type = 'user'; message = @{ role = 'user'; content = @(@{ type = 'tool_result'; tool_use_id = "t$i"; content = $chunk }) } } | ConvertTo-Json -Depth 6 -Compress)).Append("`n") }
        [IO.File]::AppendAllText($script:transcript, $pad.ToString()); Declare; $null = Stop-With 'All read. Shall I go on?'
        $out = Prompt 'yes'
        Check ((Get-LensAnswers 'architecture-core').Count -eq 0) 'WA8: the reply is not recorded'
        Check ($out -match 'too long for Specrew to find the question') 'WA8: and the reason is the length, not a missing marker'
    }
    Case 'TE1 the turn-end script hands out the two lines' {
        Push-Location $script:root
        try { $text = @(& pwsh -NoProfile -File $declarer -ProjectRoot $script:root -Kind conversational -Token $script:token 2>&1) -join "`n" } finally { Pop-Location }
        Check ($text.Contains("Workshop question: lens / architecture-core") -and $text.Contains("<!-- SPECREW-WORKSHOP-QUESTION: $feature lens/architecture-core -->")) 'TE1: both lines, for the lens that is open'
    }
    Case 'W1 the same reply delivered again for another lens' {
        Declare; $null = Stop-With (Marked $ask); $null = Prompt $answer
        Check ((Get-LensAnswers 'architecture-core').Count -eq 1) 'W1: recorded once, for the lens that was asked'
        $r = Get-Record; $r.lens = 'code-implementation'; [IO.File]::WriteAllText($script:questionPath, ($r | ConvertTo-Json -Depth 8))
        $null = Send-Prompt $answer
        Check ((Get-LensAnswers 'code-implementation').Count -eq 0) 'W1: not recorded again for another lens'
    }
}
finally {
    $env:SPECREW_MODULE_PATH = $priorModule; $env:SPECREW_USER_PROFILE_PATH = $priorProfile
    foreach ($made in @($base) + @($script:copies)) { if (Test-Path -LiteralPath $made) { Remove-Item -LiteralPath $made -Recurse -Force -ErrorAction SilentlyContinue } }
}
Write-Host ("workshop-question-marker: {0} checks, {1} failed" -f $script:checks, $script:failures)
if ($script:failures) { exit 1 }
exit 0
