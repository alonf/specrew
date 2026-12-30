# specrew-test-home: not-a-writer - every case runs in a project folder it creates under the system temporary directory;
# nothing is read from or written to a home folder.
#
# Feature 207 iteration 002 T026 (FR-076): A REVIEW ROUND STILL STARTS WHEN THE CONVERSATION FILE OF THE BEFORE-IMPLEMENT
# APPROVAL IS GONE.
#
# The review launch checks who typed the before-implement approval its budget comes from, by reading the conversation
# file that the approval's row in the ledger of typed turns names. When that file is no longer at its path (the
# conversation was moved, cleaned away, or the project is opened on another machine) the launch refused, and typing the
# approval again recorded nothing because the boundary was already crossed: a project in the middle of an iteration
# could not be reviewed, signed off or closed (iteration 002's drift log, DRIFT-036 and DRIFT-043).
#
# The rule, on both of the launch's paths (a stored budget grant, and the floor with no grant yet):
#   (a) the approval was captured from a typed turn, the turn has its ledger row, and the file the row names is not at
#       its path: the launch goes on, and the approval is journaled as unverified with the reason
#       conversation-file-absent;
#   (b) the file is at its path and does not hold the message: refused, as before;
#   (c) the turn has no ledger row, or its row names no file: refused, as before;
#   (d) the file is at its path and holds the typed message: accepted by the full check, and nothing is journaled as
#       absent;
#   (e) the shared sender check, which the boundary matcher and the stop lines call, still refuses the approval of (a);
#   (h) the status health line says what happened in its own sentence: these approvals are not counted under the
#       sentence about a host that records no sender, which tells the person to update Claude Code.
#
# What (a) weakens, in plain words: an approval record forged together with a ledger row that names a missing file
# would get review rounds run. It crosses no step and starts no implementation.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$script:failures = 0
$script:checks = 0
function Check([bool]$Condition, [string]$Label) { $script:checks++; if ($Condition) { Write-Host "PASS: $Label" } else { $script:failures++; Write-Host "FAIL: $Label" } }

foreach ($entry in @(Get-ChildItem Env: | Where-Object { $_.Name -match '^\w+_PROJECT_DIR$' })) { Remove-Item -LiteralPath ('Env:' + $entry.Name) -ErrorAction SilentlyContinue }
. (Join-Path $repoRoot 'scripts/internal/continuous-co-review/_load.ps1')
. (Join-Path $repoRoot 'scripts/internal/bootstrap/ConversationCaptureAccessor.ps1')
. (Join-Path $repoRoot 'scripts/internal/bootstrap/HumanAuthorityStore.ps1')
. (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')

$script:roots = [System.Collections.Generic.List[string]]::new()
$utf8 = [Text.UTF8Encoding]::new($false)
$feature = '001-demo'
$phrase = 'approved for before-implement'
$authorizationId = 'auth-before-implement-0001'
$purpose = 'before-implement approval this review budget comes from'
$campaignId = Get-ReviewCampaignIdForIteration -FeatureId $feature -IterationNumber '001'
$typedShape = @((Get-Content -LiteralPath (Join-Path $repoRoot 'tests/fixtures/hook-payloads/claude/transcript-origins/record-shapes.json') -Raw | ConvertFrom-Json).shapes) | Where-Object kind -eq 'typed'

function New-Root {
    $root = Join-Path ([IO.Path]::GetTempPath()) ('t026-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
    $script:roots.Add($root)
    New-Item -ItemType Directory -Path (Join-Path $root '.specrew/authority') -Force | Out-Null
    return $root
}
function New-TypedRecord([string]$MessageId, [string]$Text) {
    # Claude Code's record of a typed message, in the shape the fixture of record shapes pins.
    $record = [ordered]@{ type = 'user'; uuid = [guid]::NewGuid().ToString(); promptId = $MessageId; sessionId = 's'; timestamp = '2026-12-28T02:00:00.000Z'; message = [ordered]@{ role = 'user'; content = $Text } }
    if ($script:typedShape.turnOrigin) { $record.turnOrigin = [string]$script:typedShape.turnOrigin }
    if ($script:typedShape.promptSource) { $record.promptSource = [string]$script:typedShape.promptSource }
    if ($script:typedShape.origin_kind) { $record.origin = [ordered]@{ kind = [string]$script:typedShape.origin_kind } }
    return (($record | ConvertTo-Json -Depth 6 -Compress) + "`n")
}
function New-ApprovalTurn {
    # The turn the prompt hook registered for the approval, and the conversation file the host wrote for it.
    # -NoRow: the ledger holds another turn's row and none for this one. -NoPath: the row names no conversation file.
    param([Parameter(Mandatory)][string]$Root, [switch]$NoRow, [switch]$NoPath)
    $transcript = Join-Path $Root ('session-' + [guid]::NewGuid().ToString('N').Substring(0, 6) + '.jsonl')
    $messageId = 'prompt-' + [guid]::NewGuid().ToString('N').Substring(0, 12)
    [IO.File]::WriteAllText($transcript, (New-TypedRecord -MessageId $messageId -Text $script:phrase), $script:utf8)
    $turnId = [string](Get-SpecrewTypedActIdentity -Turn ([pscustomobject]@{ host = 'claude'; message_id = $messageId; text = $script:phrase })).Identity
    $splat = @{ ProjectRoot = $Root; HostKind = 'claude'; SourceEvent = 'UserPromptSubmit'; MintedWriters = ''; SessionId = 's'; Identity = 'typed-act'; TurnOrigin = 'typed-user' }
    if ($NoRow) {
        $null = Register-SpecrewExhaustedTurn @splat -TurnId ('turn-' + [guid]::NewGuid().ToString('N')) -ContentHash (Get-SpecrewHumanAuthorityHash -Text 'move on') -TranscriptPath $transcript -MessageId 'm-unrelated'
    }
    elseif ($NoPath) { $null = Register-SpecrewExhaustedTurn @splat -TurnId $turnId -ContentHash (Get-SpecrewHumanAuthorityHash -Text $script:phrase) }
    else { $null = Register-SpecrewExhaustedTurn @splat -TurnId $turnId -ContentHash (Get-SpecrewHumanAuthorityHash -Text $script:phrase) -TranscriptPath $transcript -MessageId $messageId }
    return [pscustomobject]@{ TurnId = $turnId; Transcript = $transcript; MessageId = $messageId }
}
function New-Entry([string]$TurnIdentity) {
    return [ordered]@{ from_boundary = 'tasks'; to_boundary = 'before-implement'; verdict_text = $script:phrase; authorizing_human = 'unattributed'; feature_ref = $script:feature
        recorded_at = '2026-12-28T02:00:01Z'; authorization_id = $script:authorizationId; evidence_source = 'hook-captured-from-transcript'; turn_identity = $TurnIdentity; host_kind = 'claude' }
}
function Set-Ledger([string]$Root, $Entry) {
    # The lifecycle ledger with this iteration's before-implement approval, as the boundary sync records it.
    $context = [ordered]@{
        session_state = [ordered]@{ active = $true; boundary_type = 'before-implement'; feature_ref = $script:feature; iteration_number = '001' }
        boundary_enforcement = [ordered]@{ last_authorized_boundary = 'before-implement'; verdict_history = @($Entry) }
    }
    [IO.File]::WriteAllText((Join-Path $Root '.specrew/start-context.json'), ($context | ConvertTo-Json -Depth 8), $script:utf8)
}
function Add-Grant([string]$Root) {
    # The grant the budget snapshot writes when the approval is captured, citing that approval: a planned budget of four.
    $resolution = [pscustomobject]@{ budget_total = 4; host_order = @(); host_order_stated = $false; infra_failure_cap = 2
        budget_source = 'plan'; ceiling = 10; plan_path = "specs/$script:feature/plan.md"; plan_hash = ('a' * 64) }
    $fact = New-ReviewBudgetGrantFact -CampaignId $script:campaignId -Resolution $resolution -VerdictEntry $script:authorizationId -ObservedAt '2026-12-28T02:00:02.0000000+00:00'
    $null = Add-ReviewCampaignBudgetGrantFact -StoreRoot (Join-Path $Root '.specrew/review/authority') -Fact $fact
}
function Invoke-WithStderr([scriptblock]$Script) {
    $writer = [IO.StringWriter]::new(); $prior = [Console]::Error
    [Console]::SetError($writer)
    try { $value = & $Script } finally { [Console]::SetError($prior) }
    return [pscustomobject]@{ Value = $value; Stderr = $writer.ToString() }
}
function Resolve-Launch([string]$Root) {
    return (Invoke-WithStderr { Resolve-ReviewCampaignLaunchAuthority -RepoRoot $Root -StoreRoot (Join-Path $Root '.specrew/review/authority') -CampaignId $script:campaignId -FeatureId $script:feature -IterationNumber '001' 2>$null }).Value
}
function Get-AbsentRows([string]$Root) {
    $path = Join-Path $Root '.specrew/runtime/authorization-sender-unverified.jsonl'
    if (-not (Test-Path -LiteralPath $path)) { return @() }
    return @(Get-Content -LiteralPath $path | Where-Object { $_.Trim() } | ForEach-Object { $_ | ConvertFrom-Json } | Where-Object { [string]$_.reason -ceq 'conversation-file-absent' })
}
function New-Case([string]$Path, [switch]$NoRow, [switch]$NoPath) {
    $root = New-Root
    $turn = New-ApprovalTurn -Root $root -NoRow:$NoRow -NoPath:$NoPath
    $entry = New-Entry -TurnIdentity $turn.TurnId
    Set-Ledger -Root $root -Entry $entry
    if ($Path -ceq 'grant') { Add-Grant -Root $root }
    return [pscustomobject]@{ Root = $root; Turn = $turn; Entry = $entry }
}

try {
    foreach ($path in 'floor', 'grant') {
        $okReason = if ($path -ceq 'grant') { 'budget-grant' } else { 'budget-floor' }

        # (a) the conversation file is not at its path
        $case = New-Case -Path $path
        [IO.File]::Move($case.Turn.Transcript, ($case.Turn.Transcript + '.moved-away'))
        $got = Resolve-Launch -Root $case.Root
        Check ([bool]$got.ok -and [string]$got.reason -ceq $okReason) ("a ({0}): with the approval's ledger row on record and its conversation file not at its path, the launch goes on (ok={1}, reason={2})" -f $path, $got.ok, $got.reason)
        $rows = @(Get-AbsentRows -Root $case.Root)
        $row = if ($rows.Count -ge 1) { $rows[0] } else { $null }
        Check ($rows.Count -eq 1 -and [bool]$row.accepted -and [string]$row.sender -ceq 'unverified' -and [string]$row.turn_identity -ceq $case.Turn.TurnId -and [string]$row.authorization_id -ceq $authorizationId -and
            [string]$row.host_kind -ceq 'claude' -and [string]$row.purpose -ceq $purpose) (
            "a ({0}): the approval is journaled once as unverified, reason conversation-file-absent, with its turn, its authorization and its host (rows: {1})" -f $path, $rows.Count)
        Check ($got.PSObject.Properties['sender'] -and [string]$got.sender -ceq 'conversation-file-absent') ("a ({0}): the launch's answer says why the approval was not checked" -f $path)

        # (h) the status health line
        $line = [string](Get-SpecrewAuthorizationSenderHealthLine -ProjectRoot $case.Root)
        Check ($line -match '^Review approvals: 1 before-implement approval used for 1 review launch that Specrew ' -and $line -match 'is not on this machine' -and $line -match 'could not confirm you typed' -and
            $line -match 'still needs a line you type' -and $line -notmatch 'update Claude Code' -and $line -notmatch 'records no sender') ("h ({0}): the status health line has a sentence of its own for this approval: {1}" -f $path, $line)
        $null = Resolve-Launch -Root $case.Root
        $line = [string](Get-SpecrewAuthorizationSenderHealthLine -ProjectRoot $case.Root)
        Check ($line -match '^Review approvals: 1 before-implement approval used for 2 review launches that Specrew ') ("h ({0}): a second launch on the same approval is counted as a launch, not as an approval: {1}" -f $path, $line)

        # (e) the same approval, by the check the boundary matcher and the stop lines call
        $journaled = @(Get-AbsentRows -Root $case.Root).Count
        $strict = Invoke-WithStderr { Test-SpecrewAuthorizationRecordSender -ProjectRoot $case.Root -Record $case.Entry -Purpose 'approval' }
        Check (-not [bool]$strict.Value) ("e ({0}): the shared sender check still refuses that approval while its conversation file is not at its path" -f $path)
        $readOnly = Test-SpecrewAuthorizationRecordSender -ProjectRoot $case.Root -Record $case.Entry -Purpose 'approval' -ReadOnly
        Check (-not [bool]$readOnly -and @(Get-AbsentRows -Root $case.Root).Count -eq $journaled) ("e ({0}): so does its read-only form, and neither journals an acceptance" -f $path)

        # (a) again, and the file back at its path
        [IO.File]::Move(($case.Turn.Transcript + '.moved-away'), $case.Turn.Transcript)
        $got = Resolve-Launch -Root $case.Root
        Check ([bool]$got.ok -and [string]$got.reason -ceq $okReason -and @(Get-AbsentRows -Root $case.Root).Count -eq $journaled -and -not ($got.PSObject.Properties['sender'] -and [string]$got.sender -ceq 'conversation-file-absent')) (
            "d ({0}): with the file back at its path the full check accepts the typed approval, and nothing more is journaled as absent (ok={1}, reason={2})" -f $path, $got.ok, $got.reason)

        # (b) the file is at its path and does not hold the message
        $case = New-Case -Path $path
        [IO.File]::WriteAllText($case.Turn.Transcript, (New-TypedRecord -MessageId ('prompt-' + [guid]::NewGuid().ToString('N').Substring(0, 12)) -Text 'move on'), $utf8)
        $got = Resolve-Launch -Root $case.Root
        Check (-not [bool]$got.ok -and [string]$got.reason -ceq 'review-budget-verdict-not-confirmed' -and @(Get-AbsentRows -Root $case.Root).Count -eq 0) (
            "b ({0}): a conversation file that is at its path and does not hold the message stays refused, and nothing is journaled as absent (ok={1}, reason={2})" -f $path, $got.ok, $got.reason)
        [IO.File]::WriteAllText($case.Turn.Transcript, '', $utf8)
        $got = Resolve-Launch -Root $case.Root
        Check (-not [bool]$got.ok -and [string]$got.reason -ceq 'review-budget-verdict-not-confirmed' -and @(Get-AbsentRows -Root $case.Root).Count -eq 0) (
            "b ({0}): so does an empty file at that path (ok={1}, reason={2})" -f $path, $got.ok, $got.reason)

        # (c) no ledger row for the turn, or a row that names no file
        foreach ($shape in @(@{ label = 'the turn has no row in the ledger of typed turns'; noRow = $true; noPath = $false }, @{ label = "the turn's ledger row names no conversation file"; noRow = $false; noPath = $true })) {
            $case = New-Case -Path $path -NoRow:$shape.noRow -NoPath:$shape.noPath
            [IO.File]::Delete($case.Turn.Transcript)
            $got = Resolve-Launch -Root $case.Root
            Check (-not [bool]$got.ok -and [string]$got.reason -ceq 'review-budget-verdict-not-confirmed' -and @(Get-AbsentRows -Root $case.Root).Count -eq 0) (
                "c ({0}): {1}: refused, with the file gone too (ok={2}, reason={3})" -f $path, $shape.label, $got.ok, $got.reason)
        }

        # An approval that names no turn at all is not this rule's (nor the legacy rule's, which wants no host either).
        $case = New-Case -Path $path
        $noTurn = [ordered]@{} + $case.Entry; $noTurn['turn_identity'] = ''
        Set-Ledger -Root $case.Root -Entry $noTurn
        [IO.File]::Delete($case.Turn.Transcript)
        $got = Resolve-Launch -Root $case.Root
        Check (-not [bool]$got.ok -and @(Get-AbsentRows -Root $case.Root).Count -eq 0) ("c ({0}): an approval entry that names no turn is refused (ok={1}, reason={2})" -f $path, $got.ok, $got.reason)
    }

    # (h) both kinds of unverified approval in one project: each under its own sentence, on one line.
    $case = New-Case -Path 'floor'
    [IO.File]::Delete($case.Turn.Transcript)
    $null = Resolve-Launch -Root $case.Root
    $journal = Join-Path $case.Root '.specrew/runtime/authorization-sender-unverified.jsonl'
    [IO.Directory]::CreateDirectory((Split-Path -Parent $journal)) | Out-Null
    foreach ($n in 1, 2) {
        $other = [ordered]@{ turn_identity = ('c' * 64); sender = 'unverified'; accepted = $true; reason = 'host-has-no-transcript'; peer_name = ''; peer_address = ''; record_uuid = ''
            purpose = 'allowance reset'; host_kind = 'copilot'; checked_at = '2026-12-28T02:10:00.0000000+00:00' }
        Add-Content -LiteralPath $journal -Value ($other | ConvertTo-Json -Compress) -Encoding UTF8
    }
    $line = [string](Get-SpecrewAuthorizationSenderHealthLine -ProjectRoot $case.Root)
    Check ($line -match '^Approvals: 2 used since .*\(copilot: 2\): the host records no sender' -and $line -match ' Review approvals: 1 before-implement approval used for 1 review launch that Specrew ' -and @($line -split "`n").Count -eq 1) (
        "h: with both kinds on record the line counts each under its own sentence: {0}" -f $line)
    [IO.File]::WriteAllText($journal, '', $utf8)
    foreach ($n in 1, 2) { Add-Content -LiteralPath $journal -Value ($other | ConvertTo-Json -Compress) -Encoding UTF8 }
    $line = [string](Get-SpecrewAuthorizationSenderHealthLine -ProjectRoot $case.Root)
    Check ($line -match '^Approvals: 2 used since ' -and $line -notmatch 'Review approvals') ("h: with none of this kind on record the line is the sentence it was: {0}" -f $line)
}
finally {
    $tempPrefix = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    foreach ($r in $script:roots) { if ($r.StartsWith($tempPrefix, [StringComparison]::OrdinalIgnoreCase)) { Remove-Item -LiteralPath $r -Recurse -Force -ErrorAction SilentlyContinue } }
}
if ($script:failures) { Write-Host ("review-launch-conversation-file-absent: {0} of {1} assertions failed" -f $script:failures, $script:checks); exit 1 }
Write-Host ("review-launch-conversation-file-absent: all {0} assertions pass" -f $script:checks)
exit 0
