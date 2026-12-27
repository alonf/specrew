#requires -Version 7.0
# Feature 207 iteration 002 T003 (FR-061; D-8 and D-10 of the first night of 0.40.0-beta44 on real projects).
#
# D-8. The iteration closeout and the typed hardening deferral read "open" differently for the same row. A row with
# Status addressed whose runtime evidence is still pending-post-implementation is open for the closeout: the
# retro -> iteration-closeout step is not opened and the refusal names the concern. The human then types
# `defer hardening <concern> to <destination>` and is told the concern is "already addressed or not applicable ... so
# there is nothing to defer", because the deferral read the Status cell alone. One typed line spent for nothing; the way
# through was for an agent to change the row's Status first and for the human to type the line a second time.
#
# D-10. After a deferral is recorded and the row reads deferred-with-approval with the decision in its Approval cell, the
# governance check refuses the gate file twice more: the header's Overall Verdict must read deferred-with-approval, not
# ready, and a gate-level Approval Ref must be recorded. The gate template says the verdict is computed; nothing names
# the two header fields to the human; and one gate-level reference cannot name two rows deferred by two decisions.
#
# What this suite holds:
#   - one definition of open: a concern the closeout calls open can be deferred by its typed line, and a concern the
#     closeout does not call open still cannot;
#   - the closeout refusal offers the typed line as a third way, and the line it gives is one the prompt hook takes;
#   - the walk case of this refusal (T013): from the refused closeout step, the line is typed as the refusal gives it
#     with the concern's name filled in, it is recorded, the row is set, and the same sync then opens the step;
#   - when the closeout's test cannot be read for a row, the typed line is still taken: a failed read does not spend it;
#   - after the deferral the check asks for no gate-level reference when every deferred row names a decision with the
#     human's approval, and takes the header verdict as computed or as the stale `ready`. Every other refusal stays.
#
# The typed line goes through the product's own hook program in the hosts' real order (the prompt hook, then the host's
# record, then the turn end), as tests/unit/item-deferral-real-order.tests.ps1 does. The closeout step is the real
# boundary sync on a temporary git project; the check is the validator's own function, pulled from
# validate-governance.ps1 as tests/unit/closeout-completed-and-open-rows.tests.ps1 pulls it.

$ErrorActionPreference = 'Stop'
$script:Failures = 0
$script:Checks = 0
function Assert-True {
    param([bool]$Condition, [string]$Message)
    $script:Checks++
    if ($Condition) { Write-Host ('  PASS: ' + $Message) } else { Write-Host ('  FAIL: ' + $Message); $script:Failures++ }
}

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$utf8 = [Text.UTF8Encoding]::new($false)
$feature = '001-fixture'; $iteration = '001'

. (Join-Path $repoRoot 'tests/support/private-test-home.ps1')
$homeState = Enter-SpecrewPrivateTestHome -Label 'hardening-deferral'
$Work = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('specrew-hardening-deferral-' + [guid]::NewGuid().ToString('N').Substring(0, 10))))
$envBefore = @{}
foreach ($name in @('USERPROFILE', 'HOME', 'TEMP', 'TMP', 'TMPDIR', 'SPECREW_MODULE_PATH')) { $envBefore[$name] = [Environment]::GetEnvironmentVariable($name) }

Write-Host 'hardening-deferral-one-definition'
try {
    $privateHome = Join-Path $Work 'home'; $privateTemp = Join-Path $Work 'tmp'
    New-Item -ItemType Directory -Path $privateHome, $privateTemp -Force | Out-Null
    $env:USERPROFILE = $privateHome; $env:HOME = $privateHome; $env:TEMP = $privateTemp; $env:TMP = $privateTemp; $env:TMPDIR = $privateTemp
    $env:SPECREW_MODULE_PATH = $repoRoot

    $provider = Join-Path $repoRoot 'scripts/internal/specrew-handover-provider.ps1'
    $syncWrapper = Join-Path $repoRoot '.specify/extensions/specrew-speckit/scripts/sync-boundary-state.ps1'
    $validator = Join-Path $repoRoot 'extensions/specrew-speckit/scripts/validate-governance.ps1'
    . (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
    . (Join-Path $repoRoot 'scripts/internal/bootstrap/HumanAuthorityStore.ps1')
    # The validator's own functions, each one the shared file does not already define.
    $parseTokens = $null; $parseErrors = $null
    $validatorAst = [System.Management.Automation.Language.Parser]::ParseFile($validator, [ref]$parseTokens, [ref]$parseErrors)
    foreach ($definition in @($validatorAst.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] })) {
        if (-not (Get-Command -Name $definition.Name -CommandType Function -ErrorAction SilentlyContinue)) { . ([scriptblock]::Create($definition.Extent.Text)) }
    }
    $null = Get-Command Test-Phase2HardeningGate -ErrorAction Stop
    $ErrorActionPreference = 'Stop'

    function Invoke-FixtureGit([string]$Root, [string[]]$A) { $o = & git -C $Root @A 2>&1; if ($LASTEXITCODE -ne 0) { throw ('git failed: ' + ($A -join ' ') + ' :: ' + ($o -join ' ')) } }
    function Save-FixtureCommit([string]$Root, [string]$Message) { Invoke-FixtureGit $Root @('add', '-A'); $null = & git -C $Root commit -q -m $Message 2>&1 }

    function New-FixtureGateBody {
        # The gate file in the shape the scaffold writes: the header fields, then one row per concern.
        param([string]$Verdict = 'ready', [string]$ApprovalRef = '—', [object[]]$Rows)
        $lines = @(
            "# Hardening Gate: Iteration $iteration", '',
            '**Schema**: v1', '**Gate ID**: `pre-implementation-hardening`', ('**Feature Ref**: `specs/{0}/spec.md`' -f $feature),
            ('**Iteration Ref**: `specs/{0}/iterations/{1}`' -f $feature, $iteration), '**Requested Review Class**: `strongest-available`',
            '**Effective Review Class**: `strongest-available`', ('**Overall Verdict**: `{0}`' -f $Verdict), ('**Approval Ref**: `{0}`' -f $ApprovalRef),
            '**Reviewed By**: Planner, planning-time analysis', '**Reviewed At**: 2026-12-26T11:50:31Z',
            '**Post-Implementation Verification**: recorded in review.md', '**Verified At**: 2026-12-26T12:00:00Z', '',
            '## Concern Review', '',
            '| Concern | Category | Status | Evidence Basis | Runtime Evidence Status | Expected Controls | Blocking | Rationale | Approval |',
            '| ------- | -------- | ------ | -------------- | ----------------------- | ----------------- | -------- | --------- | -------- |')
        foreach ($row in @($Rows)) {
            $lines += ('| `{0}` | `operational` | `{1}` | `{2}` | `{3}` | Named controls. | true | {4} | {5} |' -f $row.Concern, $row.Status, $row.Basis, $row.Runtime, $row.Rationale, $row.Approval)
        }
        return (($lines -join "`n") + "`n")
    }
    function New-FixtureRow([string]$Concern, [string]$Status, [string]$Basis = 'planning-time-analysis', [string]$Runtime = 'pending-post-implementation', [string]$Rationale = 'Built; part of its runtime evidence failed.', [string]$Approval = '—') {
        [pscustomobject]@{ Concern = $Concern; Status = $Status; Basis = $Basis; Runtime = $Runtime; Rationale = $Rationale; Approval = $Approval }
    }

    function New-FixtureProject {
        # An iteration whose retro is approved and whose closeout is next, with the given gate file.
        param([string]$Name, [string]$GateBody)
        $root = Join-Path $Work $Name
        foreach ($d in @('.specrew/runtime', '.specify', '.squad', '.github/agents', "specs/$feature/iterations/$iteration/quality")) { New-Item -ItemType Directory -Path (Join-Path $root $d) -Force | Out-Null }
        [IO.File]::WriteAllText((Join-Path $root 'README.md'), "# Fixture`n", $utf8)
        Invoke-FixtureGit $root @('init', '-q', '-b', 'main'); Invoke-FixtureGit $root @('config', 'user.email', 'fixture@specrew.local'); Invoke-FixtureGit $root @('config', 'user.name', 'Fixture'); Invoke-FixtureGit $root @('config', 'core.autocrlf', 'false')
        Save-FixtureCommit $root 'trunk'
        Invoke-FixtureGit $root @('checkout', '-q', '-b', $feature)
        [IO.File]::WriteAllText((Join-Path $root '.specrew/config.yml'), "project_name: fixture`nspecrew_version: `"0.40.0`"`nbootstrap_date: `"2026-09-01`"`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root '.specify/feature.json'), "{`n  `"feature_directory`": `"specs/$feature`"`n}`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root '.squad/team.md'), "# Team`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root '.squad/config.json'), "{}`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root '.squad/decisions.md'), "# Decisions Ledger`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root '.github/agents/squad.agent.md'), "# Squad Agent`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root "specs/$feature/spec.md"), "# Spec`n`n- **FR-001**: one`n", $utf8)
        $iter = Join-Path $root "specs/$feature/iterations/$iteration"
        [IO.File]::WriteAllText((Join-Path $iter 'plan.md'), "# Iteration Plan: $iteration`n`n**Status**: retro`n**Started**: 2026-11-10`n**Completed**:`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $iter 'state.md'), "# Iteration State: $iteration`n`n**Current Phase**: retro`n**Iteration Status**: retro`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $iter 'review.md'), "# Iteration Review: $iteration`n`n**Overall Verdict**: accepted`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $iter 'retro.md'), "# Iteration Retro: $iteration`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $iter 'quality/hardening-gate.md'), $GateBody, $utf8)
        $context = [ordered]@{
            schema               = 'v2'
            feature_path         = (Join-Path $root "specs/$feature")
            generated_at_utc     = '2026-06-22T00:00:00Z'
            session_state        = [ordered]@{ active = $true; boundary_type = $null; feature_ref = $feature; feature_path = (Join-Path $root "specs/$feature"); iteration_number = $iteration; task_id = $null; auth_commit_hash = $null; recorded_at = '2026-06-22T00:00:00Z' }
            boundary_enforcement = [ordered]@{ enabled = $true; last_authorized_boundary = 'retro'; pending_next_boundary = $null; verdict_history = @(); bypass_history = @() }
        }
        [IO.File]::WriteAllText((Join-Path $root '.specrew/start-context.json'), ($context | ConvertTo-Json -Depth 12), $utf8)
        Save-FixtureCommit $root 'the iteration at its retro'
        return [pscustomobject]@{ Root = $root; Iteration = $iter; Gate = (Join-Path $iter 'quality/hardening-gate.md') }
    }

    function Invoke-FixtureCloseoutStep {
        # The sync that opens the retro -> iteration-closeout step, in its own process. Returns what it printed, whether the
        # step is open, and the refusals it journaled.
        param($Project)
        $root = $Project.Root
        $artifact = Join-Path $root '.specrew/runtime/pending-verdict-stop.md'
        if (Test-Path -LiteralPath $artifact) { Remove-Item -LiteralPath $artifact -Force }
        $journal = Join-Path $root '.specrew/runtime/handover-journal.jsonl'
        $before = @(if (Test-Path -LiteralPath $journal -PathType Leaf) { Get-Content -LiteralPath $journal -Encoding UTF8 }).Count
        $out = @(& pwsh -NoProfile -NonInteractive -File $syncWrapper -ProjectPath $root -BoundaryType retro -FeatureRef $feature -IterationNumber $iteration -AuthCommitHash HEAD 2>&1 | ForEach-Object { ([string]$_) -replace '\x1b\[[0-9;]*m', '' })
        $exit = $LASTEXITCODE
        $rows = @(if (Test-Path -LiteralPath $journal -PathType Leaf) { Get-Content -LiteralPath $journal -Encoding UTF8 | Select-Object -Skip $before })
        return [pscustomobject]@{
            ExitCode = $exit
            Text     = ($out -join "`n")
            Open     = (Test-Path -LiteralPath $artifact -PathType Leaf) -and ((Get-Content -LiteralPath $artifact -Raw -Encoding UTF8) -match 'iteration-closeout')
            Refusals = @($rows | Where-Object { $_ -match '"event":"closeout-crossing-not-minted-hardening-open"' })
        }
    }

    function Add-FixtureHostRecord {
        # What Claude Code writes into its conversation file (the shape of tests/unit/item-deferral-real-order.tests.ps1).
        param($Conversation, [string]$MessageId, [string]$Role, [string]$Text)
        $stamp = [DateTimeOffset]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ss.fffZ')
        $record = if ($Role -eq 'user') {
            [ordered]@{ type = 'user'; uuid = [guid]::NewGuid().ToString(); promptId = $MessageId; sessionId = $Conversation.Session; timestamp = $stamp
                origin = [ordered]@{ kind = 'human' }; turnOrigin = 'human'; promptSource = 'typed'; message = [ordered]@{ role = 'user'; content = $Text }
            }
        }
        else {
            [ordered]@{ type = 'assistant'; uuid = [guid]::NewGuid().ToString(); sessionId = $Conversation.Session; timestamp = $stamp
                message = [ordered]@{ role = 'assistant'; content = @([ordered]@{ type = 'text'; text = $Text }) }
            }
        }
        [IO.File]::AppendAllText($Conversation.Transcript, (($record | ConvertTo-Json -Compress -Depth 10) + "`n"), $utf8)
    }

    function Get-FixtureDeferralStore {
        param([string]$Root)
        $journal = Join-Path $Root '.specrew/authority/item-deferrals/landings.jsonl'
        $rows = @(if (Test-Path -LiteralPath $journal) { Get-Content -LiteralPath $journal | Where-Object { $_.Trim() } | ForEach-Object { $_ | ConvertFrom-Json } })
        $entries = @(Get-DecisionsLedgerEntries -ProjectRoot $Root | Where-Object { Test-SpecrewLedgerValueEquals -Value $_.Type -Expected 'defer' })
        return [pscustomobject]@{ Landed = @($rows | Where-Object { [string]$_.outcome -ceq 'landed' }); Refused = @($rows | Where-Object { [string]$_.outcome -ceq 'refused' }); Entries = $entries }
    }

    function Invoke-FixtureTypedLine {
        # One typed line in the hosts' real order: the prompt hook, then the host's record, then the turn end.
        param($Project, [string]$Line)
        $root = $Project.Root
        $tag = [guid]::NewGuid().ToString('N').Substring(0, 8)
        $conversation = [pscustomobject]@{ Transcript = (Join-Path $Work "tx-$tag.jsonl"); Session = "session-$tag" }
        [IO.File]::WriteAllText($conversation.Transcript, '', $utf8)
        Add-FixtureHostRecord $conversation ('msg-' + [guid]::NewGuid().ToString('N').Substring(0, 12)) 'user' 'hello'
        Add-FixtureHostRecord $conversation '' 'assistant' 'Hello.'
        $messageId = 'msg-' + [guid]::NewGuid().ToString('N').Substring(0, 12)
        $entriesBefore = @((Get-FixtureDeferralStore -Root $root).Entries).Count
        $promptOut = @(& pwsh -NoProfile -NonInteractive -File $provider --project-root $root --host-kind claude --source-event UserPromptSubmit --transcript-path $conversation.Transcript `
                --last-user-message $Line --turn-origin typed-user --message-identity declared --message-id $messageId --session-id $conversation.Session 2>&1 | ForEach-Object { ([string]$_) -replace '\x1b\[[0-9;]*m', '' })
        Add-FixtureHostRecord $conversation $messageId 'user' $Line
        Add-FixtureHostRecord $conversation '' 'assistant' 'Noted.'
        $stopOut = @(& pwsh -NoProfile -NonInteractive -File $provider --event-json '{"hook_event_name":"Stop"}' --project-root $root --host-kind claude --transcript-path $conversation.Transcript `
                --message-identity declared --session-id $conversation.Session 2>&1 | ForEach-Object { ([string]$_) -replace '\x1b\[[0-9;]*m', '' })
        # What the human is told at their next message, where a refusal is said.
        $nextId = 'msg-' + [guid]::NewGuid().ToString('N').Substring(0, 12)
        $nextOut = @(& pwsh -NoProfile -NonInteractive -File $provider --project-root $root --host-kind claude --source-event UserPromptSubmit --transcript-path $conversation.Transcript `
                --last-user-message 'and now?' --turn-origin typed-user --message-identity declared --message-id $nextId --session-id $conversation.Session 2>&1 | ForEach-Object { ([string]$_) -replace '\x1b\[[0-9;]*m', '' })
        $store = Get-FixtureDeferralStore -Root $root
        $newEntries = @($store.Entries | Select-Object -Skip $entriesBefore)
        return [pscustomobject]@{
            Said       = ((@($promptOut) + @($stopOut) + @($nextOut)) -join "`n")
            Recorded   = (@($stopOut | Where-Object { $_ -match [regex]::Escape("your '$Line' is recorded") }).Count -ge 1)
            NewEntries = $newEntries
            DecisionId = $(if ($newEntries.Count -eq 1) { [string]$newEntries[0].DecisionId } else { '' })
        }
    }

    function Get-FixtureGateErrors {
        # The governance check's own gate function on the project's iteration; only the messages this task is about.
        param($Project, [string]$IterationStatus = 'retro')
        $errors = New-Object System.Collections.Generic.List[string]
        Test-Phase2HardeningGate -IterationDirectory $Project.Iteration -ProjectRoot $Project.Root -PlanLines @(Get-Content -LiteralPath (Join-Path $Project.Iteration 'plan.md')) -IterationStatus $IterationStatus -Errors $errors
        return [pscustomobject]@{
            All       = @($errors)
            Verdict   = @($errors | Where-Object { $_ -match 'overall verdict should be' })
            GateRef   = @($errors | Where-Object { $_ -match 'gate-level Approval Ref' })
            Approval  = @($errors | Where-Object { $_ -match 'human approval|Approval reference|approval reference' })
        }
    }
    function Set-FixtureGate($Project, [string]$Body, [string]$Message) { [IO.File]::WriteAllText($Project.Gate, $Body, $utf8); Save-FixtureCommit $Project.Root $Message }

    # ------------------------------------------------------------------------------------------------------------------
    Write-Host ''
    Write-Host '  group 1: one definition of an open hardening concern (D-8), and the walk case of the closeout refusal'
    $open = 'security-surface'; $closedConcern = 'test-integrity-targets'
    $rowsA = @(
        (New-FixtureRow $open 'addressed'),
        (New-FixtureRow $closedConcern 'addressed' 'runtime-evidence' 'recorded' 'Built and proven by its named tests.'))
    $a = New-FixtureProject -Name 'one-definition' -GateBody (New-FixtureGateBody -Rows $rowsA)

    $closeoutOpen = @(Get-SpecrewCloseoutOpenHardeningItems -IterationDirectory $a.Iteration -ProjectRoot $a.Root)
    Assert-True (@($closeoutOpen | Where-Object { $_ -match [regex]::Escape("concern '$open'") }).Count -eq 1 -and @($closeoutOpen | Where-Object { $_ -match [regex]::Escape("concern '$closedConcern'") }).Count -eq 0) `
        ("the fixture: the closeout calls '$open' open and does not call '$closedConcern' open (it names: {0})" -f ($closeoutOpen -join ' / '))

    $first = Invoke-FixtureCloseoutStep $a
    Assert-True (-not $first.Open -and $first.Refusals.Count -eq 1 -and $first.Text -match [regex]::Escape("concern '$open'")) `
        ("the closeout step is not opened and the refusal names '$open' (open: {0}; refusals journaled: {1})" -f $first.Open, $first.Refusals.Count)
    # The refusal is where the human is looking when they need the line, so it gives it. The line is taken from the
    # refusal's own text and filled in, never written here, so a refusal whose wording the prompt hook does not take
    # fails the cases below.
    $offered = [regex]::Match($first.Text, 'defer hardening (?<concern><[^>]+>) to (?<destination><[^>]+>)')
    Assert-True ($offered.Success -and $first.Text -match 'runtime-evidence' -and $first.Text -match 'not-needed') `
        ("the closeout refusal offers the typed deferral line beside the two edits of the gate file it named before (offered: {0})" -f $(if ($offered.Success) { $offered.Value } else { 'no line' }))
    Save-FixtureCommit $a.Root 'records of the refused closeout step'

    $lineOpen = if ($offered.Success) { $offered.Value.Replace($offered.Groups['concern'].Value, $open).Replace($offered.Groups['destination'].Value, 'beta46') } else { "defer hardening $open to beta46" }
    $shapeOpen = Get-SpecrewItemDeferralShape -Text $lineOpen
    Assert-True ($offered.Success -and $null -ne $shapeOpen -and [string]$shapeOpen.ItemKind -ceq 'hardening' -and [string]$shapeOpen.Destination -ceq 'beta46') "the refusal's line, with the concern and a destination filled in, is one the prompt hook takes ('$lineOpen')"
    $targetOpen = Resolve-SpecrewItemDeferralTarget -ProjectRoot $a.Root -Shape (Get-SpecrewItemDeferralShape -Text $lineOpen)
    Assert-True ([string]::IsNullOrWhiteSpace([string]$targetOpen.Refusal)) ("a concern the closeout calls open can be deferred (refusal: '{0}'; said: {1})" -f [string]$targetOpen.Refusal, ([string]$targetOpen.Detail -replace '^(.{0,140}).*$', '$1'))
    $targetClosed = Resolve-SpecrewItemDeferralTarget -ProjectRoot $a.Root -Shape (Get-SpecrewItemDeferralShape -Text "defer hardening $closedConcern to beta46")
    Assert-True ([string]$targetClosed.Refusal -ceq 'item-closed') ("a concern the closeout does not call open still cannot be deferred (refusal: '{0}')" -f [string]$targetClosed.Refusal)

    # A read of the closeout's test that fails must not spend the human's line: the row stays deferrable.
    $closeoutTest = ${function:Test-HardeningConcernBlocksClosure}
    try {
        Set-Item -Path function:Test-HardeningConcernBlocksClosure -Value { throw 'the gate row could not be read' }
        $targetUnread = Resolve-SpecrewItemDeferralTarget -ProjectRoot $a.Root -Shape (Get-SpecrewItemDeferralShape -Text $lineOpen)
    }
    finally { Set-Item -Path function:Test-HardeningConcernBlocksClosure -Value $closeoutTest }
    Assert-True ([string]::IsNullOrWhiteSpace([string]$targetUnread.Refusal)) ("when the closeout's test cannot be read for an addressed row, the typed line is still taken (refusal: '{0}')" -f [string]$targetUnread.Refusal)
    $targetReadAgain = Resolve-SpecrewItemDeferralTarget -ProjectRoot $a.Root -Shape (Get-SpecrewItemDeferralShape -Text "defer hardening $closedConcern to beta46")
    Assert-True ([string]$targetReadAgain.Refusal -ceq 'item-closed') 'the fixture: the closeout test is back in place after that case'

    $typedA = Invoke-FixtureTypedLine $a $lineOpen
    Assert-True ($typedA.NewEntries.Count -eq 1 -and $typedA.Recorded) ("the line typed as the refusal gives it, '$lineOpen', is recorded once and the human is told so (defer entries added: {0}; told: {1})" -f $typedA.NewEntries.Count, $typedA.Recorded)
    Assert-True ($typedA.Said -notmatch 'nothing to defer') 'the human is not told there is nothing to defer'

    # The crew's edit of the row: Status and the decision the deferral recorded. The header is left as it was.
    $decisionA = if ([string]::IsNullOrWhiteSpace($typedA.DecisionId)) { 'no-decision-recorded' } else { $typedA.DecisionId }
    $rowsA[0] = New-FixtureRow $open 'deferred-with-approval' -Approval $decisionA
    Set-FixtureGate $a (New-FixtureGateBody -Rows $rowsA) 'the row is deferred with the recorded decision'
    $afterEdit = @(Get-SpecrewCloseoutOpenHardeningItems -IterationDirectory $a.Iteration -ProjectRoot $a.Root)
    Assert-True (@($afterEdit | Where-Object { $_ -match [regex]::Escape("concern '$open'") }).Count -eq 0) ("with the row deferred by that decision the closeout no longer calls '$open' open (it names: {0})" -f ($afterEdit -join ' / '))
    $second = Invoke-FixtureCloseoutStep $a
    Assert-True ($second.Open -and $second.Refusals.Count -eq 0) ("the same sync then opens the closeout step (open: {0}; refusals journaled: {1})" -f $second.Open, $second.Refusals.Count)
    $checkA = Get-FixtureGateErrors $a
    Assert-True ($checkA.Verdict.Count -eq 0 -and $checkA.GateRef.Count -eq 0) ("and the governance check asks for neither header field (verdict: {0}; gate-level reference: {1})" -f $checkA.Verdict.Count, $checkA.GateRef.Count)

    # ------------------------------------------------------------------------------------------------------------------
    Write-Host ''
    Write-Host '  group 2: after the deferral the check asks for no gate-level reference and takes the header verdict (D-10)'
    $one = 'security-surface'; $two = 'operational-resilience-concerns'
    $rowsB = @((New-FixtureRow $one 'pending' -Rationale 'Not built yet.'), (New-FixtureRow $two 'pending' -Rationale 'Not built yet.'))
    $b = New-FixtureProject -Name 'after-the-deferral' -GateBody (New-FixtureGateBody -Rows $rowsB)
    $typedOne = Invoke-FixtureTypedLine $b "defer hardening $one to beta46"
    Assert-True ($typedOne.NewEntries.Count -eq 1 -and $typedOne.Recorded) ("the fixture: the typed deferral of '$one' is recorded (defer entries added: {0})" -f $typedOne.NewEntries.Count)
    $decisionOne = if ([string]::IsNullOrWhiteSpace($typedOne.DecisionId)) { 'no-decision-recorded' } else { $typedOne.DecisionId }

    $rowsB[0] = New-FixtureRow $one 'deferred-with-approval' -Rationale 'Deferred by the human.' -Approval $decisionOne
    Set-FixtureGate $b (New-FixtureGateBody -Rows $rowsB) 'one row deferred, one unresolved'
    $mixed = Get-FixtureGateErrors $b
    Assert-True (@($mixed.Verdict | Where-Object { $_ -match "should be 'blocked'" }).Count -eq 1) ("control: with another concern unresolved, a header that reads ready is still refused as blocked (found: {0})" -f ($mixed.Verdict -join ' / '))

    $typedTwo = Invoke-FixtureTypedLine $b "defer hardening $two to the release after"
    Assert-True ($typedTwo.NewEntries.Count -eq 1 -and $typedTwo.Recorded) ("the fixture: the typed deferral of '$two' is recorded by a second decision (defer entries added: {0})" -f $typedTwo.NewEntries.Count)
    $decisionTwo = if ([string]::IsNullOrWhiteSpace($typedTwo.DecisionId)) { 'no-decision-recorded' } else { $typedTwo.DecisionId }
    $rowsB[1] = New-FixtureRow $two 'deferred-with-approval' -Rationale 'Deferred by the human.' -Approval $decisionTwo
    Assert-True ($decisionOne -cne $decisionTwo) "the two rows name two decisions ($decisionOne, $decisionTwo)"

    Set-FixtureGate $b (New-FixtureGateBody -Verdict 'ready' -Rows $rowsB) 'both rows deferred; the header still reads ready'
    $stale = Get-FixtureGateErrors $b
    Assert-True ($stale.Verdict.Count -eq 0) ("two rows deferred by two decisions, header verdict ready: the verdict is not refused (found: {0})" -f ($stale.Verdict -join ' / '))
    Assert-True ($stale.GateRef.Count -eq 0) ("and no gate-level reference is asked for (found: {0})" -f ($stale.GateRef -join ' / '))
    Assert-True ($stale.Approval.Count -eq 0) ("and no row is refused for its approval (found: {0})" -f ($stale.Approval -join ' / '))
    $staleComplete = Get-FixtureGateErrors $b 'complete'
    Assert-True ($staleComplete.Verdict.Count -eq 0 -and $staleComplete.GateRef.Count -eq 0) ("the same once the iteration is complete (verdict: {0}; gate-level reference: {1})" -f $staleComplete.Verdict.Count, $staleComplete.GateRef.Count)

    Set-FixtureGate $b (New-FixtureGateBody -Verdict 'deferred-with-approval' -Rows $rowsB) 'the header reads the computed verdict'
    $computed = Get-FixtureGateErrors $b
    Assert-True ($computed.Verdict.Count -eq 0 -and $computed.GateRef.Count -eq 0) ("header verdict as computed, no gate-level reference: neither is refused (verdict: {0}; gate-level reference: {1})" -f $computed.Verdict.Count, $computed.GateRef.Count)

    Set-FixtureGate $b (New-FixtureGateBody -Verdict 'deferred-with-approval' -ApprovalRef $decisionOne -Rows $rowsB) 'a gate-level reference is recorded'
    $withRef = Get-FixtureGateErrors $b
    Assert-True ($withRef.Verdict.Count -eq 0 -and $withRef.GateRef.Count -eq 0 -and $withRef.Approval.Count -eq 0) ("control: a gate-level reference that names a decision of the human is accepted as before (errors: {0})" -f (@($withRef.Verdict + $withRef.GateRef + $withRef.Approval) -join ' / '))

    Set-FixtureGate $b (New-FixtureGateBody -Verdict 'deferred-with-approval' -ApprovalRef 'D-999-no-such-decision' -Rows $rowsB) 'a gate-level reference that names nothing'
    $badRef = Get-FixtureGateErrors $b
    Assert-True ($badRef.Approval.Count -ge 1) ("control: a gate-level reference that names no decision of the human is still refused (found: {0})" -f $badRef.Approval.Count)

    Set-FixtureGate $b (New-FixtureGateBody -Verdict 'blocked' -Rows $rowsB) 'the header reads blocked'
    $blocked = Get-FixtureGateErrors $b
    Assert-True ($blocked.Verdict.Count -eq 1) ("control: a header verdict that is neither the computed one nor ready is still refused (found: {0})" -f $blocked.Verdict.Count)

    $rowsBad = @($rowsB[0], (New-FixtureRow $two 'deferred-with-approval' -Rationale 'Deferred.' -Approval 'D-999-no-such-decision'))
    Set-FixtureGate $b (New-FixtureGateBody -Verdict 'ready' -Rows $rowsBad) 'one deferred row names no decision'
    $badRow = Get-FixtureGateErrors $b
    Assert-True (($badRow.Approval.Count + $badRow.GateRef.Count + $badRow.Verdict.Count) -ge 1) ("control: a deferred row that names no decision of the human is still refused (approval: {0}; gate-level reference: {1}; verdict: {2})" -f $badRow.Approval.Count, $badRow.GateRef.Count, $badRow.Verdict.Count)
}
finally {
    Exit-SpecrewPrivateTestHome -State $homeState
    foreach ($name in $envBefore.Keys) { [Environment]::SetEnvironmentVariable($name, $envBefore[$name]) }
    try { if ([IO.Directory]::Exists($Work)) { Get-ChildItem -LiteralPath $Work -Recurse -Force -File | ForEach-Object { $_.Attributes = 'Normal' }; [IO.Directory]::Delete($Work, $true) } }
    catch { Write-Warning ("temporary folder not removed: {0}: {1}" -f $Work, $_.Exception.Message) }
}

Write-Host ''
if ($script:Failures -gt 0) { Write-Host ("hardening-deferral-one-definition: {0} of {1} assertions FAILED" -f $script:Failures, $script:Checks); exit 1 }
Write-Host ("hardening-deferral-one-definition: all {0} assertions pass" -f $script:Checks)
exit 0
