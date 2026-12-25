# specrew-test-home: not-a-writer - every case runs in a project folder it creates under the system temporary directory;
# nothing is read from or written to a home folder.
#
# Feature 207 E99 (the reviewer session's rulings, 14 Dec): A BEFORE-IMPLEMENT APPROVAL RECORDED BEFORE SPECREW KEPT ITS
# SENDER PAYS FOR THE FLOOR AND THE HUMAN'S OWN TYPED RESETS, ON EVERY LAUNCH - NOT ONLY THE FIRST. Measured on a downstream
# project (13 Dec): E93 (b) let the first launch take the floor for a legacy verdict, and that launch wrote the campaign's
# floor grant citing it. Every later launch then took the grant path, which checks the cited verdict with the strict sender
# check and has no legacy branch, so the review was refused as "not confirmed" after the human's allowance reset, and the
# refusal asked them to type the line again although nothing was waiting for it.
#
#   G0: the first launch, no grant yet: the floor path accepts the legacy verdict (as E93 b1, in a launch-shaped process).
#   G1: the downstream shape - a floor grant written by an earlier launch, then an allowance reset typed by the human and
#       accepted by its own sender rule: the launch is allowed, journaled once as legacy-record-no-sender-fields.
#   G2: the same, but the reset's own turn fails its sender check: refused, and no legacy acceptance is journaled.
#   G10: two old resets with no turn (recorded before resets kept one) and a newest reset the human typed: only the reset
#       that opens the current window counts, so it launches. G10b: the newest reset has no turn: refused.
#   G3: a verdict with a turn identity (not legacy) that fails the sender check, under a floor grant: still refused.
#   G4: a floor grant written by an earlier launch, no reset, the second launch within budget: allowed.
#   G5: the cap - a floor grant whose allowance was raised above the floor with no reset: refused, as an edited store.
#   G5b: a planned (snapshotted) grant of exactly the floor citing a legacy verdict: refused, as an edited store.
#   G6: the refusal on the grant path with nothing waiting, in a launch-shaped process (shared-governance at script scope,
#       the authority store loaded as the engine's module): it does not ask for the line again; it says typing it would not
#       help.
#   G7: the same refusal when only a review stop waits (no crossing): typing the approval again would not help; it points to
#       the open review stop.
#   A planned (snapshotted) budget grant citing a legacy verdict stays refused: review-launch-legacy-verdict.tests.ps1 b4.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$script:failures = 0
function Check([bool]$Condition, [string]$Label) { if ($Condition) { Write-Host "PASS: $Label" } else { $script:failures++; Write-Host "FAIL: $Label" } }

foreach ($entry in @(Get-ChildItem Env: | Where-Object { $_.Name -match '^\w+_PROJECT_DIR$' })) { Remove-Item -LiteralPath ('Env:' + $entry.Name) -ErrorAction SilentlyContinue }
. (Join-Path $repoRoot 'scripts/internal/continuous-co-review/_load.ps1')
. (Join-Path $repoRoot 'scripts/internal/bootstrap/ConversationCaptureAccessor.ps1')
. (Join-Path $repoRoot 'scripts/internal/bootstrap/HumanAuthorityStore.ps1')
. (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')

$script:roots = [System.Collections.Generic.List[string]]::new()
$utf8 = [Text.UTF8Encoding]::new($false)
$feature = '001-demo'
$iteration = '004'
$campaign = Get-ReviewCampaignIdForIteration -FeatureId $feature -IterationNumber $iteration

# The launch runs as `specrew review` runs it: shared-governance and the review engine dot-sourced at script scope, and the
# human authority store NOT dot-sourced, so the engine loads it as its own module (Import-ReviewCampaignHumanAuthorityStore).
$launcher = Join-Path ([IO.Path]::GetTempPath()) ('e99-launch-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.ps1')
$script:roots.Add($launcher)
[IO.File]::WriteAllText($launcher, @'
param([string]$Repo, [string]$Root, [string]$Feature, [string]$Iteration)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $Repo 'extensions/specrew-speckit/scripts/shared-governance.ps1')
. (Join-Path $Repo 'scripts/internal/continuous-co-review/_load.ps1')
$cid = Get-ReviewCampaignIdForIteration -FeatureId $Feature -IterationNumber $Iteration
$writer = [IO.StringWriter]::new(); $prior = [Console]::Error; [Console]::SetError($writer)
$got = $null; $err = ''
try { $got = Resolve-ReviewCampaignLaunchAuthority -RepoRoot $Root -StoreRoot (Join-Path $Root '.specrew/review/authority') -CampaignId $cid -FeatureId $Feature -IterationNumber $Iteration 2>&1 | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] } | Select-Object -Last 1 }
catch { $err = $_.Exception.Message }
finally { [Console]::SetError($prior) }
$out = [ordered]@{ ok = $(if ($null -ne $got) { [bool]$got.ok } else { $false }); reason = $(if ($null -ne $got) { [string]$got.reason } else { 'threw' }); detail = $(if ($null -ne $got) { [string]$got.detail } else { $err }); stderr = $writer.ToString() }
Write-Output ('E99-RESULT ' + ($out | ConvertTo-Json -Compress))
'@, $utf8)

function Invoke-Launch([string]$Root) {
    $lines = @(& pwsh -NoProfile -File $script:launcher -Repo $script:repoRoot -Root $Root -Feature $script:feature -Iteration $script:iteration 2>&1 | ForEach-Object { [string]$_ })
    $hit = @($lines | Where-Object { $_.StartsWith('E99-RESULT ') }) | Select-Object -Last 1
    if ($null -eq $hit) { return [pscustomobject]@{ ok = $false; reason = 'no-result'; detail = ($lines -join ' | '); stderr = ($lines -join "`n") } }
    $parsed = $hit.Substring('E99-RESULT '.Length) | ConvertFrom-Json
    $other = @($lines | Where-Object { -not $_.StartsWith('E99-RESULT ') }) -join "`n"
    $parsed.stderr = ([string]$parsed.stderr + "`n" + $other).Trim()
    return $parsed
}
function New-Project {
    $root = Join-Path ([IO.Path]::GetTempPath()) ('e99-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
    $script:roots.Add($root)
    New-Item -ItemType Directory -Path (Join-Path $root '.specrew/authority') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $root "specs/$feature/iterations/$iteration") -Force | Out-Null
    return $root
}
function Set-Context([string]$Root, [object[]]$History) {
    $session = [ordered]@{ active = $true; boundary_type = 'implement'; feature_ref = $script:feature; iteration_number = $script:iteration }
    $context = [ordered]@{ session_state = $session; boundary_enforcement = [ordered]@{ enabled = $true; last_authorized_boundary = 'before-implement'; pending_next_boundary = $null; verdict_history = @($History); bypass_history = @() } }
    [IO.File]::WriteAllText((Join-Path $Root '.specrew/start-context.json'), ($context | ConvertTo-Json -Depth 10), $script:utf8)
}
function New-LegacyEntry([string]$Id = 'auth-legacy-0001') {
    # The fields the pre-203 writer recorded, and nothing else.
    return [ordered]@{ from_boundary = 'tasks'; to_boundary = 'before-implement'; verdict_text = 'approved for before-implement'; authorizing_human = 'unattributed'
        recorded_at = '2026-11-17T21:38:05Z'; auth_commit_hash = ('0' * 40); evidence_source = 'hook-captured-user-prompt'; kind = 'standard'; out_of_band = $false
        authorization_id = $Id; feature_ref = $script:feature }
}
function Add-RawRecord([string]$Transcript, $Record) { [IO.File]::AppendAllText($Transcript, (($Record | ConvertTo-Json -Depth 8 -Compress) + "`n"), $script:utf8) }
function New-CodexTurn([string]$Root, [string]$Text, [switch]$NotInTranscript) {
    # Codex's record of a typed turn (a turn_context naming the turn, then the user's response_item), and its ledger row.
    $t = Join-Path $Root ('rollout-' + [guid]::NewGuid().ToString('N').Substring(0, 6) + '.jsonl')
    [IO.File]::WriteAllText($t, '', $script:utf8)
    $codexTurn = 'turn-' + [guid]::NewGuid().ToString('N').Substring(0, 12)
    if (-not $NotInTranscript) {
        Add-RawRecord -Transcript $t -Record ([ordered]@{ timestamp = '2026-12-13T22:40:50Z'; type = 'turn_context'; payload = [ordered]@{ turn_id = $codexTurn } })
        Add-RawRecord -Transcript $t -Record ([ordered]@{ timestamp = '2026-12-13T22:40:51Z'; type = 'response_item'; payload = [ordered]@{ type = 'message'; role = 'user'; content = @([ordered]@{ type = 'input_text'; text = $Text }) } })
    }
    $turnId = [string](Get-SpecrewTypedActIdentity -Turn ([pscustomobject]@{ host = 'codex'; message_id = $codexTurn; text = $Text })).Identity
    $null = Register-SpecrewExhaustedTurn -ProjectRoot $Root -TurnId $turnId -HostKind 'codex' -SourceEvent 'UserPromptSubmit' -MintedWriters '' `
        -ContentHash (Get-SpecrewHumanAuthorityHash -Text $Text) -SessionId 's' -Identity 'typed-act' -TurnOrigin 'typed-user' -TranscriptPath $t -MessageId $codexTurn
    return [pscustomobject]@{ TurnId = $turnId; Transcript = $t; CodexTurn = $codexTurn }
}
function Add-FloorGrant([string]$Root, [string]$VerdictId = 'auth-legacy-0001', [int]$RaiseTo = 0) {
    # The floor grant an earlier launch wrote (New-ReviewCampaignFloorGrantFact), citing the verdict it resolved.
    $verdict = [pscustomobject]@{ authorization_id = $VerdictId; recorded_at = '2026-11-17T21:38:05Z' }
    $fact = New-ReviewCampaignFloorGrantFact -CampaignId $script:campaign -Verdict $verdict -ObservedAt '2026-12-13T22:26:01.0000000+00:00' -RepoRoot $Root
    if ($RaiseTo -gt 0) { $fact.budget_total = $RaiseTo }
    $null = Add-ReviewCampaignBudgetGrantFact -StoreRoot (Join-Path $Root '.specrew/review/authority') -Fact $fact
}
function Add-Reset([string]$Root, [string]$TurnIdentity = '', [string]$ObservedAt = '2026-12-13T22:40:57.0000000+00:00') {
    # A reset recorded before resets kept their turn has no turn_identity (TurnIdentity '').
    $fact = New-ReviewCampaignBudgetResetFact -CampaignId $script:campaign -AuthorizedBy 'human' -Reason 'more rounds' -ObservedAt $ObservedAt -TurnIdentity $TurnIdentity
    $null = Write-ReviewCampaignBudgetResetFact -StoreRoot (Join-Path $Root '.specrew/review/authority') -Fact $fact
}
function Get-LegacyRows([string]$Root) {
    $p = Join-Path $Root '.specrew/runtime/authorization-sender-unverified.jsonl'
    if (-not (Test-Path -LiteralPath $p)) { return @() }
    return @(Get-Content -LiteralPath $p | Where-Object { $_.Trim() } | ForEach-Object { $_ | ConvertFrom-Json } | Where-Object { [string]$_.reason -ceq 'legacy-record-no-sender-fields' })
}
function Format-Got($g) { return ('ok={0}, reason={1}' -f $g.ok, $g.reason) }

try {
    # ---------------------------------------------------------------- G0: the first launch, no grant yet
    $root = New-Project
    $null = New-CodexTurn -Root $root -Text 'move on'
    Set-Context -Root $root -History @((New-LegacyEntry))
    $g = Invoke-Launch $root
    Check ([bool]$g.ok -and [string]$g.reason -ceq 'budget-floor') ("G0: the first launch takes the floor for a legacy verdict ({0})" -f (Format-Got $g))

    # ---------------------------------------------------------------- G1: floor grant, then an accepted reset
    $root = New-Project
    $reset = New-CodexTurn -Root $root -Text 'approved for allowance reset'
    Set-Context -Root $root -History @((New-LegacyEntry))
    Add-FloorGrant -Root $root
    Add-Reset -Root $root -TurnIdentity $reset.TurnId
    $g = Invoke-Launch $root
    $rows = @(Get-LegacyRows $root)
    Check ([bool]$g.ok -and [string]$g.reason -ceq 'budget-grant') ("G1: a legacy verdict under the floor grant an earlier launch wrote, after a reset the human typed, launches ({0}; {1})" -f (Format-Got $g), $g.detail)
    Check ($rows.Count -eq 1) ("G1: the acceptance is journaled once as legacy-record-no-sender-fields (rows: {0})" -f $rows.Count)

    # ---------------------------------------------------------------- G2: the reset's own turn fails its sender check
    $root = New-Project
    $lost = New-CodexTurn -Root $root -Text 'approved for allowance reset' -NotInTranscript
    Set-Context -Root $root -History @((New-LegacyEntry))
    Add-FloorGrant -Root $root
    Add-Reset -Root $root -TurnIdentity $lost.TurnId
    $g = Invoke-Launch $root
    Check (-not [bool]$g.ok -and @(Get-LegacyRows $root).Count -eq 0) ("G2: a reset whose own message cannot be found leaves the legacy verdict refused, nothing journaled ({0}; rows {1})" -f (Format-Got $g), @(Get-LegacyRows $root).Count)

    # ---------------------------------------------------------------- G3: a non-legacy verdict that fails the sender check
    $root = New-Project
    $missing = New-CodexTurn -Root $root -Text 'approved for before-implement' -NotInTranscript
    $typed = [ordered]@{} + (New-LegacyEntry -Id 'auth-typed-0003'); $typed['turn_identity'] = $missing.TurnId; $typed['host_kind'] = 'codex'
    Set-Context -Root $root -History @($typed)
    Add-FloorGrant -Root $root -VerdictId 'auth-typed-0003'
    $g = Invoke-Launch $root
    Check (-not [bool]$g.ok -and [string]$g.reason -ceq 'review-budget-verdict-not-confirmed') ("G3: a verdict with a turn identity that fails the sender check stays refused under a floor grant ({0})" -f (Format-Got $g))

    # ---------------------------------------------------------------- G6: its refusal text, nothing waiting
    $text = [string]$g.stderr
    Check ($text -notmatch '(?i)type the line again' -and $text -match 'would not help') ("G6: on the grant path with nothing waiting, the refusal does not ask for the line again and says typing it would not help: {0}" -f $text.Trim())

    # ---------------------------------------------------------------- G4: second launch within budget, no reset
    $root = New-Project
    $null = New-CodexTurn -Root $root -Text 'move on'
    Set-Context -Root $root -History @((New-LegacyEntry))
    Add-FloorGrant -Root $root
    $g = Invoke-Launch $root
    Check ([bool]$g.ok -and [string]$g.reason -ceq 'budget-grant') ("G4: a legacy verdict under the floor grant an earlier launch wrote, no reset, launches again ({0}; {1})" -f (Format-Got $g), $g.detail)

    # ---------------------------------------------------------------- G5: the cap
    $root = New-Project
    $null = New-CodexTurn -Root $root -Text 'move on'
    Set-Context -Root $root -History @((New-LegacyEntry))
    Add-FloorGrant -Root $root -RaiseTo 4
    $g = Invoke-Launch $root
    Check (-not [bool]$g.ok -and @(Get-LegacyRows $root).Count -eq 0) ("G5: a floor grant raised above the floor with no reset is refused, nothing journaled ({0}; rows {1})" -f (Format-Got $g), @(Get-LegacyRows $root).Count)

    # ---------------------------------------------------------------- G5b: a planned grant of exactly the floor
    # A snapshotted (planned) grant is written only with a typed verdict, so one citing a legacy verdict is an edited store,
    # even when its allowance equals the floor (E93 b4's grant has 4 rounds, so the cap alone refuses it there).
    $root = New-Project
    $null = New-CodexTurn -Root $root -Text 'move on'
    Set-Context -Root $root -History @((New-LegacyEntry))
    $resolution = [pscustomobject]@{ budget_total = 2; host_order = @(); host_order_stated = $false; infra_failure_cap = 2; budget_source = 'plan'; ceiling = 10; plan_path = "specs/$feature/plan.md"; plan_hash = ('a' * 64) }
    $null = Add-ReviewCampaignBudgetGrantFact -StoreRoot (Join-Path $root '.specrew/review/authority') -Fact (New-ReviewBudgetGrantFact -CampaignId $campaign -Resolution $resolution -VerdictEntry 'auth-legacy-0001' -ObservedAt '2026-11-17T21:38:06.0000000+00:00')
    $g = Invoke-Launch $root
    Check (-not [bool]$g.ok -and @(Get-LegacyRows $root).Count -eq 0) ("G5b: a planned grant of exactly the floor citing a legacy verdict is refused, nothing journaled ({0}; rows {1})" -f (Format-Got $g), @(Get-LegacyRows $root).Count)

    # ---------------------------------------------------------------- G10, G10b: only the reset that opens the window counts
    # The downstream campaign's shape: two resets recorded before resets kept their turn (no turn_identity), then the newest
    # reset with a typed, accepted turn. Older resets opened windows that are spent; only the newest is checked.
    $root = New-Project
    $reset = New-CodexTurn -Root $root -Text 'approved for allowance reset'
    Set-Context -Root $root -History @((New-LegacyEntry))
    Add-FloorGrant -Root $root
    Add-Reset -Root $root -ObservedAt '2026-12-06T23:12:26.0000000+00:00'
    Add-Reset -Root $root -ObservedAt '2026-12-07T16:49:00.0000000+00:00'
    Add-Reset -Root $root -TurnIdentity $reset.TurnId -ObservedAt '2026-12-13T22:40:59.0000000+00:00'
    $g = Invoke-Launch $root
    Check ([bool]$g.ok -and [string]$g.reason -ceq 'budget-grant' -and @(Get-LegacyRows $root).Count -eq 1) ("G10: two old resets without a turn and a newest reset the human typed: launches, journaled once ({0}; rows {1}; {2})" -f (Format-Got $g), @(Get-LegacyRows $root).Count, $g.detail)
    $root = New-Project
    $reset = New-CodexTurn -Root $root -Text 'approved for allowance reset'
    Set-Context -Root $root -History @((New-LegacyEntry))
    Add-FloorGrant -Root $root
    Add-Reset -Root $root -TurnIdentity $reset.TurnId -ObservedAt '2026-12-06T23:12:26.0000000+00:00'
    Add-Reset -Root $root -ObservedAt '2026-12-13T22:40:59.0000000+00:00'
    $g = Invoke-Launch $root
    Check (-not [bool]$g.ok -and @(Get-LegacyRows $root).Count -eq 0) ("G10b: the newest reset has no turn: refused, nothing journaled ({0}; rows {1})" -f (Format-Got $g), @(Get-LegacyRows $root).Count)

    # ---------------------------------------------------------------- G7: the refusal with only a review stop waiting
    $root = New-Project
    $missing = New-CodexTurn -Root $root -Text 'approved for before-implement' -NotInTranscript
    $typed = [ordered]@{} + (New-LegacyEntry -Id 'auth-typed-0007'); $typed['turn_identity'] = $missing.TurnId; $typed['host_kind'] = 'codex'
    Set-Context -Root $root -History @($typed)
    Add-FloorGrant -Root $root -VerdictId 'auth-typed-0007'
    $runDir = Join-Path $root ".specrew/review/authority/campaigns/$campaign/runs/run-20261213-220000000-0a1b2c3d"
    New-Item -ItemType Directory -Path $runDir -Force | Out-Null
    $pause = [ordered]@{ schema_version = '1.0'; fact_type = 'pending-pause'; campaign_id = $campaign; run_id = 'run-20261213-220000000-0a1b2c3d'; observed_at = '2026-12-13T22:00:00Z'; stop_kind = 'b-dispute-or-defer'; target_digest = ('b' * 40) }
    [IO.File]::WriteAllText((Join-Path $runDir 'pending-pause.json'), ($pause | ConvertTo-Json -Depth 6), $utf8)
    $g = Invoke-Launch $root
    $text = [string]$g.stderr
    Check (-not [bool]$g.ok -and $text -match 'open review stop' -and $text -match 'would not help' -and $text -notmatch '(?i)type the line again') ("G7: with only a review stop waiting, the refusal says typing the approval again would not help and points to the stop ({0}): {1}" -f (Format-Got $g), $text.Trim())
}
finally {
    $tempPrefix = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    foreach ($r in $script:roots) { if ($r.StartsWith($tempPrefix, [StringComparison]::OrdinalIgnoreCase)) { Remove-Item -LiteralPath $r -Recurse -Force -ErrorAction SilentlyContinue } }
}
Write-Host ("review-launch-legacy-grant: {0} failed" -f $script:failures)
if ($script:failures) { exit 1 }
exit 0
