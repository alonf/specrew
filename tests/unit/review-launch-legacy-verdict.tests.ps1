# specrew-test-home: not-a-writer - every case runs in a project folder it creates under the system temporary directory;
# nothing is read from or written to a home folder.
#
# Feature 207 E93 (the reviewer session's rulings, 13 Dec): A BEFORE-IMPLEMENT APPROVAL RECORDED BEFORE SPECREW KEPT ITS
# SENDER STILL PAYS FOR THE REVIEW FLOOR, AND NOTHING ELSE. Measured on two downstream projects (13 Dec): the review launch was
# refused as "not confirmed" on each, because their before-implement verdicts were written by an install older than feature
# 203's writer and carry no turn identity, so the sender check had no turn to look up. The refusal named "your Claude
# conversation" on a Codex project and told the human to type the approval again, which records nothing mid-implementation.
# The allowance reset one of them approved was filed under the next iteration's campaign.
#
#   (b) A hook-captured verdict entry with no turn identity and no host kind is accepted ONLY by the review launch's floor
#       path, journaled as unverified (reason legacy-record-no-sender-fields). b1/b2: the floor launch passes for the entry
#       as each capture route left it, in a project whose turn ledger names its host (Claude, Codex). b3: a later
#       before-implement verdict that carries a turn identity is the one the launch uses; the legacy entry does not stand in
#       for it. b4: a planned budget grant citing the legacy entry is refused. b5: the shared sender check that the boundary
#       matcher and stop lines call still refuses the legacy entry, and journals no legacy acceptance.
#   Fix 2: the campaign a review command names without --iteration is the session's iteration when the session names this
#       feature, never the highest iterations folder (f2a); with no session naming the feature, the highest folder (f2b).
#   Fix 3: the verdict writer stores the host kind on a new entry (f3a, f3b), and a verdict entry with a turn identity but no
#       host kind is looked up on the host its turn ledger row names (f3c: a Codex verdict read as a Claude turn).
#   Fix 1: the refusal names the host (or says "your conversation"), and with no crossing pending says that typing the
#       approval again would not help, instead of asking for it (f1a); with a crossing pending it still asks (f1b).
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
$legacyPhrase = 'approved for before-implement'

function New-Project([string[]]$Iterations = @('004'), [string]$SessionIteration = '004', [string]$SessionFeature = '001-demo') {
    $root = Join-Path ([IO.Path]::GetTempPath()) ('e93-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
    $script:roots.Add($root)
    New-Item -ItemType Directory -Path (Join-Path $root '.specrew/authority') -Force | Out-Null
    foreach ($i in $Iterations) { New-Item -ItemType Directory -Path (Join-Path $root "specs/$feature/iterations/$i") -Force | Out-Null }
    $session = [ordered]@{ active = $true; boundary_type = 'implement'; feature_ref = $SessionFeature; iteration_number = $SessionIteration }
    Set-Context -Root $root -Session $session -History @()
    return $root
}
function Set-Context([string]$Root, $Session, [object[]]$History) {
    $context = [ordered]@{ session_state = $Session; boundary_enforcement = [ordered]@{ enabled = $true; last_authorized_boundary = 'before-implement'; pending_next_boundary = $null; verdict_history = @($History); bypass_history = @() } }
    [IO.File]::WriteAllText((Join-Path $Root '.specrew/start-context.json'), ($context | ConvertTo-Json -Depth 10), $script:utf8)
}
function New-LegacyEntry([string]$Evidence = 'hook-captured-from-transcript', [string]$Id = 'auth-legacy-0001') {
    # The fields the pre-203 writer recorded, and nothing else.
    return [ordered]@{ from_boundary = 'tasks'; to_boundary = 'before-implement'; verdict_text = $script:legacyPhrase; authorizing_human = 'unattributed'
        recorded_at = '2026-11-17T21:38:05Z'; auth_commit_hash = ('0' * 40); evidence_source = $Evidence; kind = 'standard'; out_of_band = $false
        authorization_id = $Id; feature_ref = $script:feature }
}
function Add-LedgerTurn([string]$Root, [string]$HostKind) {
    # An unrelated typed turn, so the project's turn ledger names its host as a live project's does.
    $t = Join-Path $Root ('session-' + [guid]::NewGuid().ToString('N').Substring(0, 6) + '.jsonl')
    [IO.File]::WriteAllText($t, '', $script:utf8)
    $null = Register-SpecrewExhaustedTurn -ProjectRoot $Root -TurnId ('turn-' + [guid]::NewGuid().ToString('N').Substring(0, 12)) -HostKind $HostKind -SourceEvent 'UserPromptSubmit' -MintedWriters '' `
        -ContentHash (Get-SpecrewHumanAuthorityHash -Text 'move on') -SessionId 's' -Identity 'typed-act' -TurnOrigin 'typed-user' -TranscriptPath $t -MessageId 'm-unrelated'
}
function Resolve-Launch([string]$Root, [string]$Iteration = '004') {
    $cid = Get-ReviewCampaignIdForIteration -FeatureId $script:feature -IterationNumber $Iteration
    return (Resolve-ReviewCampaignLaunchAuthority -RepoRoot $Root -StoreRoot (Join-Path $Root '.specrew/review/authority') -CampaignId $cid -FeatureId $script:feature -IterationNumber $Iteration 2>$null)
}
function Get-UnverifiedRows([string]$Root) {
    $p = Join-Path $Root '.specrew/runtime/authorization-sender-unverified.jsonl'
    if (-not (Test-Path -LiteralPath $p)) { return @() }
    return @(Get-Content -LiteralPath $p | Where-Object { $_.Trim() } | ForEach-Object { $_ | ConvertFrom-Json })
}
function Invoke-WithStderr([scriptblock]$Script) {
    $writer = [IO.StringWriter]::new(); $prior = [Console]::Error
    [Console]::SetError($writer)
    try { $value = & $Script } finally { [Console]::SetError($prior) }
    return [pscustomobject]@{ Value = $value; Stderr = $writer.ToString() }
}
function Add-RawRecord([string]$Transcript, $Record) { [IO.File]::AppendAllText($Transcript, (($Record | ConvertTo-Json -Depth 8 -Compress) + "`n"), $script:utf8) }
function New-CodexVerdictTurn([string]$Root, [string]$Text = 'approved for before-implement', [switch]$NotInTranscript) {
    # Codex's record of a typed turn (a turn_context naming the turn, then the user's response_item), as the consumers suite pins it.
    $t = Join-Path $Root ('rollout-' + [guid]::NewGuid().ToString('N').Substring(0, 6) + '.jsonl')
    [IO.File]::WriteAllText($t, '', $script:utf8)
    $codexTurn = 'turn-' + [guid]::NewGuid().ToString('N').Substring(0, 12)
    if (-not $NotInTranscript) {
        Add-RawRecord -Transcript $t -Record ([ordered]@{ timestamp = '2026-12-12T19:00:00Z'; type = 'turn_context'; payload = [ordered]@{ turn_id = $codexTurn } })
        Add-RawRecord -Transcript $t -Record ([ordered]@{ timestamp = '2026-12-12T19:00:01Z'; type = 'response_item'; payload = [ordered]@{ type = 'message'; role = 'user'; content = @([ordered]@{ type = 'input_text'; text = $Text }) } })
    }
    $turnId = [string](Get-SpecrewTypedActIdentity -Turn ([pscustomobject]@{ host = 'codex'; message_id = $codexTurn; text = $Text })).Identity
    $null = Register-SpecrewExhaustedTurn -ProjectRoot $Root -TurnId $turnId -HostKind 'codex' -SourceEvent 'UserPromptSubmit' -MintedWriters '' `
        -ContentHash (Get-SpecrewHumanAuthorityHash -Text $Text) -SessionId 's' -Identity 'typed-act' -TurnOrigin 'typed-user' -TranscriptPath $t -MessageId $codexTurn
    return [pscustomobject]@{ TurnId = $turnId; Transcript = $t; CodexTurn = $codexTurn }
}

function New-WaitingProject {
    # A project waiting at tasks -> before-implement, as the typed-act writer suite builds one, so a typed verdict has a crossing.
    $root = New-Project
    & git -C $root init -q -b main; & git -C $root config user.email 't@t'; & git -C $root config user.name 't'
    Set-Content -LiteralPath (Join-Path $root "specs/$feature/spec.md") -Value "# Feature Specification: Demo`n`nBody." -Encoding UTF8
    foreach ($rel in 'plan.md', 'state.md') { Set-Content -LiteralPath (Join-Path $root "specs/$feature/iterations/004/$rel") -Value "# $rel`n`n**Status**: fixture" -Encoding UTF8 }
    New-Item -ItemType Directory -Path (Join-Path $root "specs/$feature/iterations/004/quality") -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $root "specs/$feature/iterations/004/quality/hardening-gate.md") -Value "# gate`n`n**Status**: fixture" -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $root "specs/$feature/tasks.md") -Value "# Tasks`n`n- [ ] T001 fixture" -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $root '.gitignore') -Value ".specrew/`n" -Encoding UTF8
    & git -C $root -c core.autocrlf=false add -A; & git -C $root commit -q -m fixture
    $head = ([string](& git -C $root rev-parse HEAD)).Trim()
    $policy = [ordered]@{ specify = 'human-judgment-required'; clarify = 'human-judgment-required'; plan = 'human-judgment-required'; tasks = 'human-judgment-required'; 'before-implement' = 'human-judgment-required'
        'review-signoff' = 'human-judgment-required'; retro = 'human-judgment-required'; 'iteration-closeout' = 'human-judgment-required'; 'feature-closeout' = 'human-judgment-required' }
    $writerContext = [ordered]@{ schema = 'v2'
        boundary_enforcement = [ordered]@{ enabled = $true; last_authorized_boundary = 'tasks'; pending_next_boundary = $null; policy_classes = $policy; verdict_history = @(); bypass_history = @() }
        generated_at_utc = '2026-12-12T00:00:00Z'
        session_state = [ordered]@{ active = $true; boundary_type = 'before-implement'; feature_ref = $feature; feature_path = (Join-Path $root "specs/$feature"); iteration_number = '004'; auth_commit_hash = $head; recorded_at = '2026-12-12T00:00:00Z' } }
    [IO.File]::WriteAllText((Join-Path $root '.specrew/start-context.json'), ($writerContext | ConvertTo-Json -Depth 12), $utf8)
    $null = Set-SpecrewPendingBoundaryCrossingScope -ProjectRoot $root -WorkingBoundary 'before-implement' -BoundaryCommitHash $head -RecordedAt '2026-12-12T00:00:01Z' 2>$null
    return [pscustomobject]@{ Root = $root; Head = $head }
}

try {
    # ---------------------------------------------------------------- (b)
    foreach ($case in @(@{ id = 'b1'; evidence = 'hook-captured-from-transcript'; hostKind = 'claude' }, @{ id = 'b2'; evidence = 'hook-captured-user-prompt'; hostKind = 'codex' })) {
        $root = New-Project
        Add-LedgerTurn -Root $root -HostKind $case.hostKind
        Set-Context -Root $root -Session ([ordered]@{ active = $true; boundary_type = 'implement'; feature_ref = $feature; iteration_number = '004' }) -History @((New-LegacyEntry -Evidence $case.evidence))
        $got = Resolve-Launch -Root $root
        Check ([bool]$got.ok -and [string]$got.reason -ceq 'budget-floor') ("{0}: a legacy before-implement verdict ({1}, {2} project) pays for the review floor (got ok={3}, reason={4})" -f $case.id, $case.evidence, $case.hostKind, $got.ok, $got.reason)
        $rows = @(Get-UnverifiedRows -Root $root | Where-Object { [string]$_.reason -ceq 'legacy-record-no-sender-fields' })
        Check ($rows.Count -eq 1 -and [bool]$rows[0].accepted -and [string]$rows[0].sender -ceq 'unverified') ("{0}: the acceptance is journaled once as unverified, reason legacy-record-no-sender-fields (rows: {1})" -f $case.id, $rows.Count)
    }

    $root = New-Project
    $later = [ordered]@{} + (New-LegacyEntry -Id 'auth-later-0002'); $later['recorded_at'] = '2026-12-01T10:00:00Z'; $later['turn_identity'] = 'turn-that-is-not-in-any-record'; $later['host_kind'] = 'claude'
    Set-Context -Root $root -Session ([ordered]@{ active = $true; boundary_type = 'implement'; feature_ref = $feature; iteration_number = '004' }) -History @((New-LegacyEntry), $later)
    $got = Resolve-Launch -Root $root
    Check (-not [bool]$got.ok -and [string]$got.reason -ceq 'review-budget-verdict-not-confirmed') ("b3: a later verdict that carries a turn identity is the one checked; the legacy entry does not stand in for it (got ok={0}, reason={1})" -f $got.ok, $got.reason)
    Check (@(Get-UnverifiedRows -Root $root | Where-Object { [string]$_.reason -ceq 'legacy-record-no-sender-fields' }).Count -eq 0) 'b3: no legacy acceptance is journaled'

    $root = New-Project
    Set-Context -Root $root -Session ([ordered]@{ active = $true; boundary_type = 'implement'; feature_ref = $feature; iteration_number = '004' }) -History @((New-LegacyEntry))
    $cid = Get-ReviewCampaignIdForIteration -FeatureId $feature -IterationNumber '004'
    $resolution = [pscustomobject]@{ budget_total = 4; host_order = @(); host_order_stated = $false; infra_failure_cap = 2; budget_source = 'plan'; ceiling = 10; plan_path = "specs/$feature/plan.md"; plan_hash = ('a' * 64) }
    $null = Add-ReviewCampaignBudgetGrantFact -StoreRoot (Join-Path $root '.specrew/review/authority') -Fact (New-ReviewBudgetGrantFact -CampaignId $cid -Resolution $resolution -VerdictEntry 'auth-legacy-0001' -ObservedAt '2026-11-17T21:38:06.0000000+00:00')
    $got = Resolve-Launch -Root $root
    Check (-not [bool]$got.ok -and [string]$got.reason -ceq 'review-budget-verdict-not-confirmed') ("b4: a planned budget grant citing the legacy verdict is refused (got ok={0}, reason={1})" -f $got.ok, $got.reason)

    $root = New-Project
    $shared = Invoke-WithStderr { Test-SpecrewAuthorizationRecordSender -ProjectRoot $root -Record (New-LegacyEntry) -Purpose 'approval for before-implement' }
    Check (-not [bool]$shared.Value) 'b5: the shared sender check the boundary matcher and stop lines call still refuses the legacy entry'
    Check (@(Get-UnverifiedRows -Root $root | Where-Object { [string]$_.reason -ceq 'legacy-record-no-sender-fields' }).Count -eq 0) 'b5: the shared check journals no legacy acceptance'

    # ---------------------------------------------------------------- Fix 2
    $root = New-Project -Iterations @('004', '005') -SessionIteration '004'
    $identity = Resolve-ReviewCampaignPublicIdentity -RepoRoot $root -FeatureId $feature
    Check ([string]$identity.campaign_id -ceq (Get-ReviewCampaignIdForIteration -FeatureId $feature -IterationNumber '004')) ("f2a: with the session on 004 and a 005 folder present, the campaign is 004's (got {0})" -f $identity.campaign_id)
    $root = New-Project -Iterations @('004', '005') -SessionIteration '002' -SessionFeature '009-other'
    $identity = Resolve-ReviewCampaignPublicIdentity -RepoRoot $root -FeatureId $feature
    Check ([string]$identity.campaign_id -ceq (Get-ReviewCampaignIdForIteration -FeatureId $feature -IterationNumber '005')) ("f2b: with no session naming this feature, the highest folder (got {0})" -f $identity.campaign_id)

    # ---------------------------------------------------------------- Fix 3
    $waiting = New-WaitingProject; $writerRoot = $waiting.Root; $head = $waiting.Head
    $codexVerdict = New-CodexVerdictTurn -Root $writerRoot
    $written = Write-SpecrewTypedAct -ProjectRoot $writerRoot -HostKind 'codex' -TurnIdentity $codexVerdict.CodexTurn -TranscriptPath $codexVerdict.Transcript
    $history = @((Get-Content -LiteralPath (Join-Path $writerRoot '.specrew/start-context.json') -Raw | ConvertFrom-Json -Depth 12).boundary_enforcement.verdict_history | Where-Object { $null -ne $_ })
    Check ([bool]$written.Written -and $history.Count -eq 1) ("f3a: a typed Codex before-implement verdict is recorded (written={0}, reason={1}, entries={2})" -f $written.Written, $written.Act.Reason, $history.Count)
    Check ($history.Count -eq 1 -and $history[0].PSObject.Properties['host_kind'] -and [string]$history[0].host_kind -ceq 'codex') ("f3b: the new entry names its host (host_kind: {0})" -f $(if ($history.Count -eq 1 -and $history[0].PSObject.Properties['host_kind']) { $history[0].host_kind } else { '(absent)' }))

    $root = New-Project
    $gap = New-CodexVerdictTurn -Root $root
    $postEntry = [ordered]@{} + (New-LegacyEntry -Id 'auth-post-0003'); $postEntry['turn_identity'] = $gap.TurnId
    $checked = Invoke-WithStderr { Test-SpecrewAuthorizationRecordSender -ProjectRoot $root -Record $postEntry -Purpose 'before-implement approval this review budget comes from' }
    Check ([bool]$checked.Value) ("f3c: a Codex verdict entry with a turn identity and no host kind is looked up on Codex, the host its ledger row names, and accepted (stderr: {0})" -f $checked.Stderr.Trim())

    # ---------------------------------------------------------------- Fix 1
    $root = New-Project
    $missing = New-CodexVerdictTurn -Root $root -NotInTranscript
    $missingEntry = [ordered]@{} + (New-LegacyEntry -Id 'auth-missing-0004'); $missingEntry['turn_identity'] = $missing.TurnId; $missingEntry['host_kind'] = 'codex'
    $refused = Invoke-WithStderr { Test-SpecrewAuthorizationRecordSender -ProjectRoot $root -Record $missingEntry -Purpose 'before-implement approval this review budget comes from' }
    $text = $refused.Stderr
    Check (-not [bool]$refused.Value) 'f1a: a Codex verdict whose message cannot be found is refused'
    Check ($text -notmatch 'Claude' -and $text -match 'Codex conversation') ("f1a: the refusal names the Codex conversation, never Claude: {0}" -f $text.Trim())
    Check ($text -notmatch '(?i)type the line again' -and $text -match 'would not help' -and $text -match 'answers are safe' -and $text -match 'maintainers') ("f1a: with nothing pending, it does not ask for the approval again and gives the recovery: {0}" -f $text.Trim())
    $pendingRoot = (New-WaitingProject).Root
    $pendingMissing = New-CodexVerdictTurn -Root $pendingRoot -NotInTranscript
    $pendingEntry = [ordered]@{} + (New-LegacyEntry -Id 'auth-pending-0005'); $pendingEntry['turn_identity'] = $pendingMissing.TurnId; $pendingEntry['host_kind'] = 'codex'
    $pendingRefusal = Invoke-WithStderr { Test-SpecrewAuthorizationRecordSender -ProjectRoot $pendingRoot -Record $pendingEntry -Purpose 'approval' }
    Check ($pendingRefusal.Stderr -match '(?i)type the line again' -and $pendingRefusal.Stderr -notmatch 'Claude') ("f1b: with a crossing pending, the refusal still asks for the line, naming the host: {0}" -f $pendingRefusal.Stderr.Trim())
}
finally {
    $tempPrefix = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    foreach ($r in $script:roots) { if ($r.StartsWith($tempPrefix, [StringComparison]::OrdinalIgnoreCase)) { Remove-Item -LiteralPath $r -Recurse -Force -ErrorAction SilentlyContinue } }
}
if ($script:failures) { throw "review-launch-legacy-verdict: $script:failures failures" }
Write-Host 'review-launch-legacy-verdict: all assertions passed'
