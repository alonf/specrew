# specrew-test-home: not-a-writer - builds its fixture projects under the system temporary directory and reads the repository.
#
# Feature 207 E84b (F4): once the agenda is confirmed, the workshop repair refused every case. So a record of an open question
# that names a lens already closed, or one that is not on the agenda, could not be cleared: every reply went to it, and the next
# lens was never asked. The repair now takes such a record away and says which lens is next. The next lens comes from the
# workshop's own file and the human's receipts, never from the stale record, and no question is recorded by the repair.
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$script:failures = 0; $script:checks = 0
function Check([bool]$Condition, [string]$Label) {
    $script:checks++
    if ($Condition) { Write-Host "PASS: $Label" } else { $script:failures++; Write-Host "FAIL: $Label" }
}
. (Join-Path $repoRoot 'tests/support/cited-typed-turn.ps1')
. (Join-Path $repoRoot 'tests/support/workshop-shown-question.ps1')
. (Join-Path $repoRoot 'scripts/internal/bootstrap/ConversationCaptureAccessor.ps1')
. (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/workshop-authority-store.ps1')
$scriptsSource = Join-Path $repoRoot 'extensions/specrew-speckit/scripts'
$utf8 = [Text.UTF8Encoding]::new($false)
$feature = '001-repair-fixture'
$base = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('f4-repair-' + [guid]::NewGuid().ToString('N').Substring(0, 10))))
$priorModule = $env:SPECREW_MODULE_PATH
$env:SPECREW_MODULE_PATH = $repoRoot
$script:made = 0

function Set-Question([string]$Root, [string]$Lens, [string]$FeatureRef = $feature) {
    $question = [ordered]@{ schema = 'v3'; status = 'workshop-active'; scope = 'feature'; feature_ref = $FeatureRef; iteration_number = ''; lens = $Lens; phase = 'lens'; agenda_status = 'confirmed'
        question = 'How should we approach it?'; message_hash = ('b' * 64); artifact_path = ''; presentation = 'marker-v1'; presented_record = '' }
    [IO.File]::WriteAllText((Join-Path $Root '.specrew/handover/workshop-question.json'), ($question | ConvertTo-Json -Depth 8), $utf8)
}
function New-Project([string[]]$Answered, [string[]]$ClosedWithoutAnswer = @(), [string]$QuestionLens) {
    # A confirmed agenda of three lenses. An answered lens is closed on the receipt of a typed reply, as the real close leaves it.
    $script:made++
    $root = Join-Path $base "p$($script:made)"
    foreach ($d in @('.specrew/handover', '.specrew/runtime', "specs/$feature/workshop")) { [IO.Directory]::CreateDirectory((Join-Path $root $d)) | Out-Null }
    [IO.File]::WriteAllText((Join-Path $root '.specrew/config.yml'), 'version: 1', $utf8)
    $workshop = [ordered]@{}
    $controller = [ordered]@{
        schema_version = '1.1'; workshop_intake = $true; confirmation_required = $true; human_turn_contract = 'typed-turns-v1'
        agenda_contract = 'complete-coverage-v1'; agenda_status = 'confirmed'; selected = @('architecture-core', 'ui-ux', 'code-implementation')
        agenda = [ordered]@{}; skipped = [ordered]@{}; agenda_confirmation = 'human-confirmed'; agenda_confirmation_scope = 'lens-selection'; agenda_turn_receipt = 'receipt-fixture'; workshop = $workshop
    }
    $controllerPath = Join-Path $root "specs/$feature/lens-applicability.json"
    [IO.File]::WriteAllText($controllerPath, ($controller | ConvertTo-Json -Depth 12), $utf8)
    foreach ($lens in $Answered) {
        Set-Question $root $lens
        $text = "We agreed on $lens."
        $transcript = Add-SpecrewTestShownQuestion -ProjectRoot $root -TranscriptPath (Join-Path $root '.specrew/runtime/conversation.jsonl')
        $turn = New-SpecrewTypedTurnFixture -ProjectRoot $root -Text $text -TranscriptPath $transcript
        $receipt = Write-SpecrewWorkshopAuthorityReceipt -ProjectRoot $root -Response $text -HostKind 'claude' -SourceEvent 'UserPromptSubmit' -MessageId $turn.MessageId -TurnIdentity $turn.TurnIdentity -TranscriptPath $transcript
        if ($null -eq $receipt) { throw "fixture: no receipt for $lens" }
        $workshop[$lens] = [ordered]@{ agenda = @(); decision = 'agreed'; depth = 'light'; moved_on = $true; confirmation = [string]$receipt.confirmation; confirmation_scope = [string]$receipt.confirmation_scope; human_turn_receipt = [string]$receipt.receipt_id }
    }
    foreach ($lens in $ClosedWithoutAnswer) { $workshop[$lens] = [ordered]@{ agenda = @(); decision = 'written by hand'; depth = 'light'; moved_on = $true; confirmation = 'human-confirmed'; confirmation_scope = 'lens-question'; human_turn_receipt = 'receipt-that-does-not-exist' } }
    [IO.File]::WriteAllText($controllerPath, ($controller | ConvertTo-Json -Depth 12), $utf8)
    if ($QuestionLens) { Set-Question $root $QuestionLens } else { Remove-Item -LiteralPath (Join-Path $root '.specrew/handover/workshop-question.json') -ErrorAction SilentlyContinue }
    return $root
}
function Repair([string]$Root, [string]$Mode = '-Apply') {
    $out = & pwsh -NoProfile -File (Join-Path $scriptsSource 'repair-workshop-controller-state.ps1') -ProjectRoot $Root -FeatureRef $feature $Mode 2>&1 | ForEach-Object { [string]$_ }
    return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = ($out -join "`n") }
}
function Test-Question([string]$Root) { return (Test-Path -LiteralPath (Join-Path $Root '.specrew/handover/workshop-question.json') -PathType Leaf) }
function Test-NextIs([string]$Output, [string]$Lens) { return ($Output.Contains("Workshop question: lens / $Lens") -and $Output.Contains("<!-- SPECREW-WORKSHOP-QUESTION: $feature lens/$Lens -->")) }

try {
    [IO.Directory]::CreateDirectory($base) | Out-Null

    $p = New-Project -Answered @('architecture-core') -QuestionLens 'architecture-core'
    $files = @("specs/$feature/lens-applicability.json", '.specrew/runtime/workshop-authority.jsonl' | ForEach-Object { Join-Path $p $_ }); $before = @($files | ForEach-Object { (Get-FileHash -LiteralPath $_).Hash })
    $r = Repair $p '-Request'
    Check ($r.ExitCode -eq 0 -and $r.Output -match 'architecture-core' -and (Test-Question $p)) 'F4a: asked first, it says which record is stale and changes nothing'
    $r = Repair $p
    Check ($r.ExitCode -eq 0 -and -not (Test-Question $p)) 'F4a: the record on a closed lens is taken away, and no other is written'
    $history = Join-Path $p '.specrew/runtime/workshop-controller-repair-history.jsonl'
    $kept = if (Test-Path -LiteralPath $history) { @([IO.File]::ReadAllLines($history))[-1] | ConvertFrom-Json } else { $null }
    Check ($r.Output.Contains('How should we approach it?') -and $null -ne $kept -and $kept.PSObject.Properties['cleared_question'] -and [string]$kept.cleared_question.message_hash -ceq ('b' * 64)) 'F4a: the question taken away is printed, and its record is kept'
    Check (Test-NextIs $r.Output 'ui-ux') 'F4a: the next lens is named, with the two lines its question ends with'
    Check ((@($files | ForEach-Object { (Get-FileHash -LiteralPath $_).Hash }) -join ',') -ceq ($before -join ',')) 'F4a: the agenda, the decisions and the recorded answers are unchanged'

    $p = New-Project -Answered @('architecture-core') -QuestionLens 'security-compliance'
    $r = Repair $p
    Check ($r.ExitCode -eq 0 -and -not (Test-Question $p) -and (Test-NextIs $r.Output 'ui-ux')) 'F4b: a lens that is not on the agenda is taken away; the next lens comes from the agenda'
    Check (-not (Test-NextIs $r.Output 'security-compliance')) 'F4b: the stale record does not choose the next lens'

    $p = New-Project -Answered @('architecture-core') -ClosedWithoutAnswer @('ui-ux') -QuestionLens 'architecture-core'
    $r = Repair $p
    Check ($r.ExitCode -eq 0 -and (Test-NextIs $r.Output 'ui-ux')) 'F4c: a lens marked closed with no answer of the human''s behind it is still the next one'

    $p = New-Project -Answered @('architecture-core') -QuestionLens 'ui-ux'
    $r = Repair $p
    Check ($r.ExitCode -ne 0 -and (Test-Question $p) -and $r.Output -match 'nothing to repair') 'F4d: the question of an open lens is not touched, and the refusal is in plain words'

    $p = New-Project -Answered @('architecture-core', 'ui-ux', 'code-implementation') -QuestionLens 'code-implementation'
    $r = Repair $p
    Check ($r.ExitCode -eq 0 -and -not (Test-Question $p) -and $r.Output -match 'Every topic' -and $r.Output -notmatch 'SPECREW-WORKSHOP-QUESTION') 'F4e: with every lens closed there is no next question'

    $p = New-Project -Answered @('architecture-core') -QuestionLens 'architecture-core'; Set-Question $p 'architecture-core' '002-another-feature'
    $r = Repair $p
    Check ($r.ExitCode -ne 0 -and (Test-Question $p)) 'F4f: another feature''s question is not touched'
}
finally {
    $env:SPECREW_MODULE_PATH = $priorModule
    if (Test-Path -LiteralPath $base) { Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue }
}
Write-Host ("workshop-repair-stale-question: {0} checks, {1} failed" -f $script:checks, $script:failures)
if ($script:failures) { exit 1 }
exit 0
