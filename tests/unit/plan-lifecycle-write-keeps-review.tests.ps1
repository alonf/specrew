# Feature 207 E147 (major, found in a downstream project on beta42): SPECREW'S OWN STATUS WRITE INTO plan.md VOIDED THE
# REVIEW IT RESTS ON, AND THE VALIDATOR READ TASK STATUS ONLY FROM THE PLAN'S TABLE, WHICH NO WRITER KEEPS.
#
# After the review sign-off verdict the crossing mirror (Sync-SpecrewCrossingMirrors) moved plan.md's Status line from
# executing to reviewing. plan.md is not an execution record (W51: the plan's design is the standard the code was judged
# against), and the staleness check and the sign-off gate classified by path alone, so Specrew's one-word lifecycle write
# read as a design change: "it reviewed tree X and 1 source file(s) have changed since: .../plan.md". The validator then
# also refused "Reviewing iterations require all tasks to be in terminal states", because it read the task rows of plan.md
# (in-progress, as planned) while tasks-progress.yml, the ledger every writer keeps, said done.
#
# The fix, as briefed and accepted (reviewer session, 18 Dec): (a) a change to an iteration's plan.md that differs only in
# the two lines Specrew writes - **Status** from one value of the validator's enum to another, and **Completed** from a
# placeholder (or no line) to a date - is a record change, for both consumers (Get-SpecrewReviewedTreeSourceDrift and the
# sign-off gate's Test-ReviewCampaignDeltaIsRecordsOnly, whose standalone fallback copy is held equal to the shared one);
# anything else in plan.md stays source. (b) the validator takes a task's status from the ledger when the ledger has the
# task, and from the plan's cell only when it does not.
#
# Cases 1 to 3 use the real writers (Set-SpecrewMarkdownMetadataLine, Set-SpecrewPlanCompletedDate,
# Sync-SpecrewCrossingMirrors) on a real repository, and compare reviewed-state digests as the round does.

$ErrorActionPreference = 'Stop'
$script:Failures = 0
function Assert-True { param([bool]$Condition, [string]$Message) if ($Condition) { Write-Host ('  PASS: ' + $Message) } else { Write-Host ('  FAIL: ' + $Message); $script:Failures++ } }

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$sharedGovernance = Join-Path $repoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1'
$gatePath = Join-Path $repoRoot 'scripts/internal/continuous-co-review/review-signoff-evidence-gate.ps1'
$validator = Join-Path $repoRoot 'extensions/specrew-speckit/scripts/validate-governance.ps1'
. $sharedGovernance
. (Join-Path $repoRoot 'scripts/internal/continuous-co-review/reviewed-state-digest.ps1')
. $gatePath

$feature = '001-feat'
$planRel = "specs/$feature/iterations/001/plan.md"
$utf8 = [Text.UTF8Encoding]::new($false)
$temps = [Collections.Generic.List[string]]::new()

function New-PlanText {
    param([string]$Status = 'executing', [AllowNull()][object]$Completed = $null, [string[]]$Rows, [string]$Eol = "`n", [string]$Approach = 'Read the input, then write the report.')
    if (-not $Rows) { $Rows = @('| T001 | Read the input | FR-001 | US1 | 1 | Implementer | src/** | in-progress | — | — | — |', '| T002 | Write the report | FR-002 | US1 | 2 | Implementer | src/** | in-progress | — | — | — |') }
    $lines = [Collections.Generic.List[string]]::new()
    foreach ($l in @('# Iteration Plan: 001', '', '**Schema**: v1', "**Status**: $Status", '**Capacity**: 3/10 points', '**Started**: 2026-12-01')) { $lines.Add($l) }
    if ($null -ne $Completed) { $lines.Add("**Completed**: $Completed") }
    foreach ($l in @('', '## Approach', '', $Approach, '', '## Tasks', '', '| Task | Title | Requirement | Story | Effort | Owner | Owner File Globs | Status | Agent | Actual | Verdict |', '| ---- | ----- | ----------- | ----- | ------ | ----- | ---------------- | ------ | ----- | ------ | ------- |')) { $lines.Add($l) }
    foreach ($r in $Rows) { $lines.Add($r) }
    return (($lines -join $Eol) + $Eol)
}

function New-Fixture {
    param([string]$PlanText, [string]$Ledger = $null, [string]$Name = 'plw')
    $root = Join-Path ([IO.Path]::GetTempPath()) ($Name + '-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $temps.Add($root)
    $iter = Join-Path $root "specs/$feature/iterations/001"
    New-Item -ItemType Directory -Path $iter, (Join-Path $root 'src'), (Join-Path $root '.specrew'), (Join-Path $root '.specify') -Force | Out-Null
    & git -C $root init -q -b main
    & git -C $root config user.email 'f@f'; & git -C $root config user.name 'f'; & git -C $root config core.autocrlf false
    [IO.File]::WriteAllText((Join-Path $root 'src/app.ps1'), "function Get-App { 'v1' }`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $root "specs/$feature/spec.md"), "# Feature Specification: Feat`n`nBody.`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $root "specs/$feature/plan.md"), "# Implementation Plan: Feat`n`n**Status**: executing`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $iter 'plan.md'), $PlanText, $utf8)
    [IO.File]::WriteAllText((Join-Path $iter 'state.md'), "# State: Iteration 001`n`n**Current Phase**: before-implement`n**Iteration Status**: in-progress`n", $utf8)
    if ($null -ne $Ledger) { [IO.File]::WriteAllText((Join-Path $iter 'tasks-progress.yml'), $Ledger, $utf8) }
    [IO.File]::WriteAllText((Join-Path $root '.specify/feature.json'), ('{{"feature":"{0}","feature_directory":"specs/{0}"}}' -f $feature), $utf8)
    [IO.File]::WriteAllText((Join-Path $root '.specrew/start-context.json'), ('{{"schema":"v2","session_state":{{"active":true,"feature_ref":"{0}","iteration_number":"001","boundary_type":"before-implement"}}}}' -f $feature), $utf8)
    [IO.File]::WriteAllText((Join-Path $root '.gitignore'), ".specrew/`n", $utf8)
    # The validator checks the team and the session state before any iteration; a baseline team lets it reach them.
    New-Item -ItemType Directory -Path (Join-Path $root '.squad') -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $root '.squad/team.md'), "# Squad Team`n`n## Members`n`n| Name | Role |`n| ---- | ---- |`n| spec-steward | Spec Steward |`n| planner | Planner |`n| implementer | Implementer |`n| reviewer | Reviewer |`n| retro-facilitator | Retro Facilitator |`n", $utf8)
    & git -C $root add -A 2>$null; & git -C $root commit -q -m reviewed 2>$null
    return $root
}

function Get-Tree {
    param([string]$Root, [string]$Message = 'change')
    & git -C $Root add -A 2>$null; & git -C $Root commit -q -m $Message --allow-empty 2>$null
    $digest = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $Root
    if (-not [bool]$digest.ok) { throw "digest failed in $Root" }
    return [string]$digest.tree_id
}

function Get-SourceAfter {
    # The source paths the staleness check finds between the reviewed tree and the tree after $Change.
    param([string]$PlanText, [scriptblock]$Change)
    $root = New-Fixture -PlanText $PlanText
    $t1 = Get-Tree -Root $root -Message 'base'
    & $Change $root
    $t2 = Get-Tree -Root $root
    $drift = Get-SpecrewReviewedTreeSourceDrift -ProjectRoot $root -CitedTreeId $t1 -CurrentTreeId $t2
    return [pscustomobject]@{ Root = $root; T1 = $t1; T2 = $t2; Drift = $drift; Source = @($drift.source) }
}

function Set-PlanText { param([string]$Root, [string]$Text) [IO.File]::WriteAllText((Join-Path $Root $planRel), $Text, $utf8) }

function Get-LedgerText {
    param([string[]]$Statuses)
    $sb = [Text.StringBuilder]::new()
    [void]$sb.Append("schema: `"v1`"`nfeature: `"$feature`"`niteration: `"001`"`nupdated_at: `"2026-12-10T00:00:00Z`"`ntasks:`n")
    for ($i = 0; $i -lt $Statuses.Count; $i++) {
        [void]$sb.Append(("  T{0:000}:`n    title: `"task {0}`"`n    status: `"{1}`"`n    blocked_reason: `"`"`n" -f ($i + 1), $Statuses[$i]))
    }
    return $sb.ToString()
}

function Invoke-ValidatorText {
    param([string]$Root)
    $iter = Join-Path $Root "specs/$feature/iterations/001"
    return (@(& pwsh -NoProfile -NonInteractive -File $validator -ProjectPath $Root -IterationPath $iter -NoCacheRead -NoParallel 2>&1 | ForEach-Object { [string]$_ }) -join "`n")
}

$taskProgress = Join-Path $repoRoot 'scripts/internal/task-progress.ps1'

function New-WriterLedger {
    # The ledger as Specrew's own writer writes it (ConvertTo-TaskProgressContent). task-progress.ps1 is loaded in this
    # function's scope only. Tasks: 'id=status'.
    param([string[]]$Tasks)
    . $taskProgress
    $map = [ordered]@{}
    foreach ($t in $Tasks) {
        $at = $t.LastIndexOf('=')
        $map[$t.Substring(0, $at)] = [ordered]@{ title = ('task ' + $t.Substring(0, $at)); status = $t.Substring($at + 1); started_at = $null; completed_at = $null; blocked_reason = $null }
    }
    return (ConvertTo-TaskProgressContent -FeatureRef $feature -IterationNumber '001' -Tasks $map)
}

function Get-WriterReading {
    # The ledger as the writer's own reader reads it (Get-TaskProgressState): id -> status, in ledger order.
    param([string]$Path)
    . $taskProgress
    $state = Get-TaskProgressState -Path $Path
    $out = [ordered]@{}
    foreach ($k in $state.Tasks.Keys) { $out[$k] = [string]$state.Tasks[$k].status }
    return $out
}

$terminalError = 'require all tasks to be in terminal states'

Write-Host 'plan-lifecycle-write-keeps-review'
try {
    Write-Host '  --- case 1: Specrew''s own Status write does not stale the review (red before the fix) ---'
    $r = Get-SourceAfter -PlanText (New-PlanText) -Change { param($root) $null = Set-SpecrewMarkdownMetadataLine -Path (Join-Path $root $planRel) -Label 'Status' -Value 'reviewing' }
    Assert-True ([bool]$r.Drift.comparable -and @($r.Drift.changed) -contains $planRel) ('the trees differ in plan.md only (changed: {0})' -f (@($r.Drift.changed) -join ','))
    Assert-True ($r.Source.Count -eq 0) ('Status executing -> reviewing, written by the mirror''s own writer, is not source (source: {0})' -f ($r.Source -join ','))

    $r = Get-SourceAfter -PlanText (New-PlanText -Eol "`r`n") -Change { param($root) $null = Set-SpecrewMarkdownMetadataLine -Path (Join-Path $root $planRel) -Label 'Status' -Value 'reviewing' }
    Assert-True ($r.Source.Count -eq 0) ('the same write in a plan with CRLF line endings is not source (source: {0})' -f ($r.Source -join ','))

    Write-Host '  --- case 2: the Completed date written at closeout does not stale the review (red before the fix) ---'
    $r = Get-SourceAfter -PlanText (New-PlanText -Status 'retro' -Completed '—') -Change {
        param($root)
        $p = Join-Path $root $planRel
        $null = Set-SpecrewMarkdownMetadataLine -Path $p -Label 'Status' -Value 'complete'
        $null = Set-SpecrewPlanCompletedDate -Path $p -Date '2026-12-19'
    }
    Assert-True ($r.Source.Count -eq 0) ('Status retro -> complete and a placeholder Completed filled with a date is not source (source: {0})' -f ($r.Source -join ','))

    # The plan before has no Completed line at all (the helper's Completed stays $null; a [string] parameter would make it ''
    # and write an empty Completed line, which is the placeholder case above, not this one).
    Assert-True ((New-PlanText -Status 'retro') -notmatch 'Completed') 'the plan before the write has no Completed line'
    $r = Get-SourceAfter -PlanText (New-PlanText -Status 'retro') -Change {
        param($root)
        $p = Join-Path $root $planRel
        $null = Set-SpecrewMarkdownMetadataLine -Path $p -Label 'Status' -Value 'complete'
        $null = Set-SpecrewPlanCompletedDate -Path $p -Date '2026-12-19'
    }
    Assert-True ((Get-Content -LiteralPath (Join-Path $r.Root $planRel) -Raw) -match '(?m)^\*\*Completed\*\*: 2026-12-19') 'the writer added the Completed line (the plan had none)'
    Assert-True ($r.Source.Count -eq 0) ('Status retro -> complete and an added Completed line is not source (source: {0})' -f ($r.Source -join ','))

    Write-Host '  --- case 3: everything else in plan.md still stales (green before and after) ---'
    $sides = [ordered]@{
        'a design line changed'                     = { param($root) Set-PlanText $root (New-PlanText -Approach 'Read the input, then write the report and a summary.') }
        'Status set to free text'                   = { param($root) Set-PlanText $root (New-PlanText -Status 'reviewing - waiting on the owner') }
        'a task row added'                          = { param($root) Set-PlanText $root (New-PlanText -Rows @('| T001 | Read the input | FR-001 | US1 | 1 | Implementer | src/** | in-progress | — | — | — |', '| T002 | Write the report | FR-002 | US1 | 2 | Implementer | src/** | in-progress | — | — | — |', '| T003 | Mail it | FR-003 | US1 | 1 | Implementer | src/** | pending | — | — | — |')) }
        'a task title changed'                      = { param($root) Set-PlanText $root (New-PlanText -Rows @('| T001 | Read every input | FR-001 | US1 | 1 | Implementer | src/** | in-progress | — | — | — |', '| T002 | Write the report | FR-002 | US1 | 2 | Implementer | src/** | in-progress | — | — | — |')) }
        'a task Status cell changed'                = { param($root) Set-PlanText $root (New-PlanText -Rows @('| T001 | Read the input | FR-001 | US1 | 1 | Implementer | src/** | done | — | — | — |', '| T002 | Write the report | FR-002 | US1 | 2 | Implementer | src/** | in-progress | — | — | — |')) }
        'Status changed and a design line changed'  = { param($root) Set-PlanText $root (New-PlanText -Status 'reviewing' -Approach 'Read the input twice.') }
        'Status changed and the line ending changed' = { param($root) Set-PlanText $root (New-PlanText -Status 'reviewing' -Eol "`r`n") }
    }
    foreach ($name in $sides.Keys) {
        $r = Get-SourceAfter -PlanText (New-PlanText) -Change $sides[$name]
        Assert-True ($r.Source -contains $planRel) ("$name stays source (source: {0})" -f ($r.Source -join ','))
    }
    $r = Get-SourceAfter -PlanText (New-PlanText -Status 'complete' -Completed '2026-12-01') -Change { param($root) Set-PlanText $root (New-PlanText -Status 'complete' -Completed '2026-12-19') }
    Assert-True ($r.Source -contains $planRel) ('a recorded Completed date changed to another date stays source (source: {0})' -f ($r.Source -join ','))
    $r = Get-SourceAfter -PlanText (New-PlanText) -Change { param($root) [IO.File]::WriteAllText((Join-Path $root "specs/$feature/plan.md"), "# Implementation Plan: Feat`n`n**Status**: reviewing`n", $utf8) }
    Assert-True ($r.Source -contains "specs/$feature/plan.md") ('the feature-level plan.md (not an iteration''s) stays source on a Status change (source: {0})' -f ($r.Source -join ','))

    Write-Host '  --- case 4: the sign-off gate answers the same (red before the fix) ---'
    $r = Get-SourceAfter -PlanText (New-PlanText) -Change { param($root) $null = Set-SpecrewMarkdownMetadataLine -Path (Join-Path $root $planRel) -Label 'Status' -Value 'reviewing' }
    $gateAnswer = $null
    try { $gateAnswer = [bool](Test-ReviewCampaignDeltaIsRecordsOnly -ChangedPaths @($planRel) -RepoRoot $r.Root -FeatureId $feature -ReviewedTree $r.T1 -CurrentTree $r.T2) } catch { Write-Host ('    ' + $_.Exception.Message) }
    Assert-True ($gateAnswer -eq $true) ('the gate, given both trees, reads the Status write as records-only (answer: {0})' -f $gateAnswer)
    Assert-True (-not [bool](Test-ReviewCampaignDeltaIsRecordsOnly -ChangedPaths @($planRel) -RepoRoot $r.Root -FeatureId $feature)) 'without the two trees the gate cannot read the change, and plan.md stays source (fail closed)'
    $r = Get-SourceAfter -PlanText (New-PlanText) -Change { param($root) Set-PlanText $root (New-PlanText -Status 'reviewing' -Approach 'Read the input twice.') }
    $gateAnswer = $null
    try { $gateAnswer = [bool](Test-ReviewCampaignDeltaIsRecordsOnly -ChangedPaths @($planRel) -RepoRoot $r.Root -FeatureId $feature -ReviewedTree $r.T1 -CurrentTree $r.T2) } catch { Write-Host ('    ' + $_.Exception.Message) }
    Assert-True ($gateAnswer -eq $false) ('the gate, given both trees, still stales on a design change beside the Status write (answer: {0})' -f $gateAnswer)

    # Every call of the records-only check in the gate has both trees at hand; each passes them.
    $ast = [Management.Automation.Language.Parser]::ParseFile($gatePath, [ref]$null, [ref]$null)
    $calls = @($ast.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'Test-ReviewCampaignDeltaIsRecordsOnly' }, $true))
    $withTrees = @($calls | Where-Object { $_.Extent.Text -match '-ReviewedTree\b' -and $_.Extent.Text -match '-CurrentTree\b' })
    Assert-True ($calls.Count -ge 3 -and $withTrees.Count -eq $calls.Count) ('every call of the records-only check in the gate passes both trees ({0} of {1})' -f $withTrees.Count, $calls.Count)

    Write-Host '  --- case 5: the gate''s standalone copy and the shared function agree (red before the fix) ---'
    $probeRoot = New-Fixture -PlanText (New-PlanText) -Name 'plw-probe'
    $probeTrees = [Collections.Generic.List[string]]::new()
    $probeTrees.Add((Get-Tree -Root $probeRoot -Message 'p0'))
    foreach ($text in @((New-PlanText -Status 'reviewing'), (New-PlanText -Status 'reviewing' -Approach 'Other.'), (New-PlanText -Status 'Reviewing'), (New-PlanText -Status 'complete' -Completed '2026-12-19'), (New-PlanText -Status 'complete' -Completed 'soon'), (New-PlanText -Status 'reviewing' -Eol "`r`n"), (New-PlanText -Status 'abandoned'))) {
        Set-PlanText $probeRoot $text
        $probeTrees.Add((Get-Tree -Root $probeRoot -Message 'p'))
    }
    $pairs = @(for ($i = 1; $i -lt $probeTrees.Count; $i++) { '{0} {1}' -f $probeTrees[0], $probeTrees[$i] }) + @(('{0} {1}' -f $probeTrees[1], $probeTrees[2]), ('{0} {0}' -f $probeTrees[1]))
    $pairFile = Join-Path $probeRoot '.specrew/pairs.txt'
    [IO.File]::WriteAllLines($pairFile, [string[]]$pairs)
    $loop = "foreach (`$l in [IO.File]::ReadAllLines('$pairFile')) { `$t = `$l.Split(' '); '{0}={1}' -f `$l, [bool](FN -ProjectRoot '$probeRoot' -OldTree `$t[0] -NewTree `$t[1] -Path '$planRel') }"
    $gateOnly = "Set-StrictMode -Version Latest; . '$gatePath'; " + $loop.Replace('FN', 'Test-ReviewCampaignPlanChangeIsLifecycleOnly')
    $sharedOnly = "Set-StrictMode -Version Latest; . '$sharedGovernance'; " + $loop.Replace('FN', 'Test-SpecrewPlanLifecycleOnlyChange')
    $fromGate = @(& pwsh -NoProfile -NonInteractive -Command $gateOnly 2>&1 | ForEach-Object { [string]$_ })
    $fromShared = @(& pwsh -NoProfile -NonInteractive -Command $sharedOnly 2>&1 | ForEach-Object { [string]$_ })
    $agree = $fromGate.Count -eq $pairs.Count -and $fromShared.Count -eq $pairs.Count
    if ($agree) { for ($i = 0; $i -lt $pairs.Count; $i++) { if ($fromGate[$i] -cne $fromShared[$i]) { $agree = $false } } }
    Assert-True $agree ('the two bodies agree pair by pair ({0} pairs; gate: {1}; shared: {2})' -f $pairs.Count, ($fromGate -join ' | '), ($fromShared -join ' | '))
    $expected = @('True', 'False', 'True', 'True', 'False', 'False', 'True', 'False', 'True')
    $got = @($fromShared | ForEach-Object { ($_ -split '=')[-1] })
    Assert-True (($got -join ',') -ceq ($expected -join ',')) ('the shared answers are the expected ones: {0} (got {1})' -f ($expected -join ','), ($got -join ','))

    Write-Host '  --- case 6: the validator reads task status from the ledger (red before the fix) ---'
    $root = New-Fixture -PlanText (New-PlanText -Status 'reviewing') -Ledger (Get-LedgerText @('done', 'done'))
    $out = Invoke-ValidatorText -Root $root
    Assert-True ($out -notmatch [regex]::Escape($terminalError)) 'plan rows in-progress, the ledger all done, Status reviewing: no terminal-states error'
    $root = New-Fixture -PlanText (New-PlanText -Status 'reviewing') -Ledger (Get-LedgerText @('done', 'in-progress'))
    $out = Invoke-ValidatorText -Root $root
    Assert-True ($out -match [regex]::Escape($terminalError)) 'one ledger task still in-progress: the terminal-states error stays'
    $root = New-Fixture -PlanText (New-PlanText -Status 'reviewing')
    $out = Invoke-ValidatorText -Root $root
    Assert-True ($out -match [regex]::Escape($terminalError)) 'no ledger: the plan''s cells decide, as before (in-progress -> the error)'
    $root = New-Fixture -PlanText (New-PlanText -Status 'reviewing' -Rows @('| T001 | Read the input | FR-001 | US1 | 1 | Implementer | src/** | done | — | — | — |', '| T002 | Write the report | FR-002 | US1 | 2 | Implementer | src/** | done | — | — | — |'))
    $out = Invoke-ValidatorText -Root $root
    Assert-True ($out -notmatch [regex]::Escape($terminalError)) 'no ledger and the plan''s cells done: no error, as before'
    $root = New-Fixture -PlanText (New-PlanText -Status 'reviewing') -Ledger (Get-LedgerText @('done'))
    $out = Invoke-ValidatorText -Root $root
    Assert-True ($out -match [regex]::Escape($terminalError)) 'a task the ledger does not have is read from the plan''s cell (T002 in-progress -> the error)'

    Write-Host '  --- case 7: the downstream shape, end to end (red before the fix) ---'
    $rows = @(1..5 | ForEach-Object { '| T{0:000} | Task {0} | FR-00{0} | US1 | 1 | Implementer | src/** | in-progress | — | — | — |' -f $_ })
    $root = New-Fixture -PlanText (New-PlanText -Rows $rows) -Ledger (Get-LedgerText @('done', 'done', 'done', 'done', 'done')) -Name 'plw-downstream'
    $t1 = Get-Tree -Root $root -Message 'the reviewed tree'
    $mirror = Sync-SpecrewCrossingMirrors -ProjectRoot $root -AuthorizedBoundary 'review-signoff' -FeatureRef $feature -IterationNumber '001'
    Assert-True (@(@($mirror.Wrote) -match 'plan\.md Status: executing -> reviewing').Count -eq 1) ('the review-signoff crossing''s mirror wrote plan.md Status (wrote: {0})' -f (@($mirror.Wrote) -join '; '))
    $t2 = Get-Tree -Root $root -Message 'the mirror write'
    $covers = Get-SpecrewReviewRunCoversCurrentSource -ProjectRoot $root -Result ([pscustomobject]@{ target_digest = $t1 }) -CurrentTreeId $t2
    Assert-True ([bool]$covers.covers) ('the review of the earlier tree still covers the project after the write (reason: {0}; source: {1})' -f $covers.reason, (@($covers.source) -join ','))
    $out = Invoke-ValidatorText -Root $root
    Assert-True ($out -notmatch [regex]::Escape($terminalError)) 'the validator does not ask for terminal task states that the ledger already records'

    Write-Host '  --- case 8: the retro and closeout crossings, written by the mirror itself, do not stale the review ---'
    $r = Get-SourceAfter -PlanText (New-PlanText -Status 'reviewing') -Change {
        param($root) $script:mirror = Sync-SpecrewCrossingMirrors -ProjectRoot $root -AuthorizedBoundary 'retro' -FeatureRef $feature -IterationNumber '001'
    }
    Assert-True (@(@($script:mirror.Wrote) -match 'plan\.md Status: reviewing -> retro').Count -eq 1) ('the retro crossing''s mirror wrote plan.md Status (wrote: {0})' -f (@($script:mirror.Wrote) -join '; '))
    Assert-True ($r.Source.Count -eq 0) ('Status reviewing -> retro, written by the mirror, is not source (source: {0})' -f ($r.Source -join ','))
    foreach ($completed in @('—', $null)) {
        $label = if ($null -eq $completed) { 'no Completed line' } else { 'a placeholder Completed line' }
        $r = Get-SourceAfter -PlanText (New-PlanText -Status 'retro' -Completed $completed) -Change {
            param($root) $script:mirror = Sync-SpecrewCrossingMirrors -ProjectRoot $root -AuthorizedBoundary 'iteration-closeout' -FeatureRef $feature -IterationNumber '001' -NowUtc '2026-12-19T10:00:00Z'
        }
        $wrote = @($script:mirror.Wrote)
        Assert-True (@($wrote -match 'plan\.md Status: retro -> complete').Count -eq 1 -and @($wrote -match 'plan\.md Completed: 2026-12-19').Count -eq 1) ("the closeout crossing's mirror wrote Status and Completed into a plan with $label (wrote: {0})" -f ($wrote -join '; '))
        Assert-True ($r.Source.Count -eq 0) ("those two writes into a plan with $label are not source (source: {0})" -f ($r.Source -join ','))
    }

    Write-Host '  --- case 9: E160 - the ledger is read for every task id its writer writes, not only T and digits (red before the fix) ---'
    # A downstream project on beta42: its plan's task ids are of the forms D01, C01, U01, A01, V02, RV and RW, and Specrew's
    # own writer keeps its ledger. The validator found none of them in the ledger and read the plan's cells.
    $ids = @('D01', 'D02', 'C01', 'C02', 'U01', 'U02', 'U03', 'A01', 'A02', 'V01', 'V02', 'RV', 'RW')
    $rows = @($ids | ForEach-Object { '| {0} | Task {0} | FR-001 | US1 | 1 | Implementer | src/** | in-progress | — | — | — |' -f $_ })
    $root = New-Fixture -PlanText (New-PlanText -Status 'reviewing' -Rows $rows) -Ledger (New-WriterLedger -Tasks @($ids | ForEach-Object { "$_=done" }))
    $out = Invoke-ValidatorText -Root $root
    Assert-True ($out -notmatch [regex]::Escape($terminalError)) 'ids D01 to RW, plan rows in-progress, the writer''s ledger all done: no terminal-states error'
    $root = New-Fixture -PlanText (New-PlanText -Status 'reviewing' -Rows $rows) -Ledger (New-WriterLedger -Tasks @($ids | ForEach-Object { if ($_ -ceq 'RV') { "$_=in-progress" } else { "$_=done" } }))
    $out = Invoke-ValidatorText -Root $root
    Assert-True ($out -match [regex]::Escape($terminalError)) 'the same with RV still in-progress in the ledger: the terminal-states error stays'

    Write-Host '  --- case 10: E160 - the reader takes what the writer''s own reader takes, and never gives one task''s status to another (red before the fix) ---'
    $mixed = @('T001=in-progress', 'V02=done', 'RV 2=blocked', 'T002=done', 'RW=needs-rework')
    $dir = Join-Path ([IO.Path]::GetTempPath()) ('plw-ledger-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $temps.Add($dir)
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $ledgerPath = Join-Path $dir 'tasks-progress.yml'
    [IO.File]::WriteAllText($ledgerPath, (New-WriterLedger -Tasks $mixed), $utf8)
    $writerReading = Get-WriterReading -Path $ledgerPath
    $ours = Get-SpecrewLedgerTaskStatuses -IterationDirectory $dir
    $writerText = (@($writerReading.Keys | ForEach-Object { '{0}={1}' -f $_, $writerReading[$_] }) -join ', ')
    $oursText = (@($writerReading.Keys | ForEach-Object { '{0}={1}' -f $_, $(if ($ours.ContainsKey($_)) { $ours[$_] } else { '(absent)' }) }) -join ', ')
    Assert-True ($writerText -ceq ($mixed -join ', ')) ('the writer''s own reader reads its ledger back as written ({0})' -f $writerText)
    Assert-True ($oursText -ceq $writerText -and $ours.Count -eq $writerReading.Count) ('the validator''s reader reads the same ledger the same way (writer: {0}; ours: {1}; count {2})' -f $writerText, $oursText, $ours.Count)
    # A key line no writer can read back (a colon inside it) belongs to no task: the status under it is given to nobody.
    [IO.File]::WriteAllText($ledgerPath, "schema: `"v1`"`ntasks:`n  T001:`n    status: `"in-progress`"`n  A:B:`n    status: `"done`"`n", $utf8)
    $ours = Get-SpecrewLedgerTaskStatuses -IterationDirectory $dir
    Assert-True ($ours.Count -eq 1 -and [string]$ours['T001'] -ceq 'in-progress') ('the status under an unreadable key is not carried to the task before it (read: {0})' -f (@($ours.Keys | ForEach-Object { '{0}={1}' -f $_, $ours[$_] }) -join ', '))
    $rows = @('| T001 | Task 1 | FR-001 | US1 | 1 | Implementer | src/** | in-progress | — | — | — |', '| V02 | Task 2 | FR-001 | US1 | 1 | Implementer | src/** | done | — | — | — |')
    $root = New-Fixture -PlanText (New-PlanText -Status 'reviewing' -Rows $rows) -Ledger (New-WriterLedger -Tasks @('T001=in-progress', 'V02=done'))
    $out = Invoke-ValidatorText -Root $root
    Assert-True ($out -match [regex]::Escape($terminalError)) 'a mixed ledger, T001 in-progress before V02 done: the terminal-states error (V02''s status is not T001''s)'

    Write-Host '  --- case 11: E160 - the downstream shape with its own ids, end to end (red before the fix) ---'
    $ids = @('D01', 'C01', 'U01', 'A01', 'V02', 'RV', 'RW')
    $rows = @($ids | ForEach-Object { '| {0} | Task {0} | FR-001 | US1 | 1 | Implementer | src/** | in-progress | — | — | — |' -f $_ })
    $root = New-Fixture -PlanText (New-PlanText -Rows $rows) -Ledger (New-WriterLedger -Tasks @($ids | ForEach-Object { "$_=done" })) -Name 'plw-downstream-ids'
    $t1 = Get-Tree -Root $root -Message 'the reviewed tree'
    $mirror = Sync-SpecrewCrossingMirrors -ProjectRoot $root -AuthorizedBoundary 'review-signoff' -FeatureRef $feature -IterationNumber '001'
    $t2 = Get-Tree -Root $root -Message 'the mirror write'
    $covers = Get-SpecrewReviewRunCoversCurrentSource -ProjectRoot $root -Result ([pscustomobject]@{ target_digest = $t1 }) -CurrentTreeId $t2
    Assert-True ([bool]$covers.covers) ('the review still covers the project after the mirror''s write (reason: {0})' -f $covers.reason)
    $out = Invoke-ValidatorText -Root $root
    Assert-True ($out -notmatch [regex]::Escape($terminalError)) 'the validator does not ask for terminal task states that the ledger records under ids D01 to RW'

    Write-Host '  --- case 12: E172 - a task deferred at review is read from the ledger, so plan.md is not edited after the last round (red before the fix) ---'
    # Measured for E157 (closeout probe B, 20 Dec): review.md's 'deferred' row required plan.md's Status cell to say
    # deferred, read from the plan only. A deferral decided at sign-off then forced a plan.md edit after the last round,
    # which stales the review. The ledger says deferred; the plan's cell is as planned and reviewed.
    $deferralError = "task 'T002' is deferred, but "   # the refusal, whichever record it names
    function Set-ClosedRecords {
        # The records of an iteration at $Status after an accepted review whose T002 row is deferred.
        param([string]$Root, [string]$Status, [switch]$NoDecision)
        $iter = Join-Path $Root "specs/$feature/iterations/001"
        $phase = switch ($Status) { 'reviewing' { 'review-signoff' } 'retro' { 'retro' } default { 'iteration-closeout' } }
        [IO.File]::WriteAllText((Join-Path $iter 'state.md'), ("# State: Iteration 001`n`n**Current Phase**: {0}`n**Iteration Status**: {1}`n**Last Completed Task**: T001`n**Tasks Remaining**: 0`n`n## In Progress`n`n- None`n`n## Pending`n`n- None`n" -f $phase, $(if ($Status -eq 'complete') { 'complete' } else { 'in-progress' })), $utf8)
        [IO.File]::WriteAllText((Join-Path $iter 'drift-log.md'), "# Drift Log: Iteration 001`n`nNo drift.`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $iter 'review.md'), "# Review: Iteration 001`n`n**Overall Verdict**: accepted`n`n## Task Verdicts`n`n| Task | Verdict | Notes |`n| ---- | ------- | ----- |`n| T001 | pass | Input read and tested. |`n| T002 | deferred | Moved to iteration 2, decision dec-defer-t002. |`n`n## Gap Ledger`n`nNo gaps.`n", $utf8)
        if ($Status -eq 'complete') { [IO.File]::WriteAllText((Join-Path $iter 'retro.md'), "# Retro: Iteration 001`n`n## What went well`n`nThe report.`n", $utf8) }
        if (-not $NoDecision) { [IO.File]::WriteAllText((Join-Path $Root '.squad/decisions.md'), "# Decisions`n`n- **Decision ID**: dec-defer-t002`n  - Deferred T002 to iteration 2.`n", $utf8) }
        [IO.File]::WriteAllText((Join-Path $Root '.specrew/start-context.json'), ('{{"schema":"v2","session_state":{{"active":true,"feature_ref":"{0}","iteration_number":"001","boundary_type":"{1}"}}}}' -f $feature, $phase), $utf8)
        & git -C $Root add -A 2>$null; & git -C $Root commit -q -m "records at $Status" 2>$null
    }
    foreach ($closedStatus in 'reviewing', 'retro', 'complete') {
        $completedDate = if ($closedStatus -eq 'complete') { '2026-12-12' } else { $null }
        $root = New-Fixture -PlanText (New-PlanText -Status $closedStatus -Completed $completedDate) -Ledger (New-WriterLedger -Tasks @('T001=done', 'T002=deferred')) -Name "plw-defer-$closedStatus"
        Set-ClosedRecords -Root $root -Status $closedStatus
        $out = Invoke-ValidatorText -Root $root
        Assert-True ($out -notmatch [regex]::Escape($deferralError)) ("at {0}: the ledger's deferral counts, and plan.md's cell as planned is not asked to change (validator: {1})" -f $closedStatus, (@($out -split "`n" | Where-Object { $_ -match 'deferred' }) -join ' | '))
    }
    $root = New-Fixture -PlanText (New-PlanText -Status 'retro') -Ledger (New-WriterLedger -Tasks @('T001=done', 'T002=deferred')) -Name 'plw-defer-nodecision'
    Set-ClosedRecords -Root $root -Status 'retro' -NoDecision
    $out = Invoke-ValidatorText -Root $root
    Assert-True ($out -match [regex]::Escape("is deferred by decision 'dec-defer-t002', which .squad/decisions.md does not hold")) 'control: a deferral whose decision is not on record still fails'
    $planDeferredRows = @('| T001 | Read the input | FR-001 | US1 | 1 | Implementer | src/** | done | — | — | — |', '| T002 | Write the report | FR-002 | US1 | 2 | Implementer | src/** | deferred | — | — | — |')
    $root = New-Fixture -PlanText (New-PlanText -Status 'retro' -Rows $planDeferredRows) -Ledger (New-WriterLedger -Tasks @('T001=done')) -Name 'plw-defer-plancell'
    Set-ClosedRecords -Root $root -Status 'retro'
    $out = Invoke-ValidatorText -Root $root
    Assert-True ($out -notmatch [regex]::Escape($deferralError)) 'control: a deferral recorded only in the plan''s cell (the ledger lacks the task) still passes'
    $root = New-Fixture -PlanText (New-PlanText -Status 'retro') -Ledger (New-WriterLedger -Tasks @('T001=done', 'T002=done')) -Name 'plw-defer-neither'
    Set-ClosedRecords -Root $root -Status 'retro'
    $out = Invoke-ValidatorText -Root $root
    Assert-True ($out -match [regex]::Escape($deferralError)) 'control: a deferral that neither the ledger nor the plan records still fails'

    Write-Host '  --- case 13: E157 - a closeout that follows the closeout instruction keeps the review ---'
    # refocus/iteration-closeout.md items 1 and 3 now say the plan's numbers are settled by the last review round and a
    # correction after it goes to state.md or drift-log.md. Measured for E157 (closeout probe A, 20 Dec): no validator
    # rule asks plan.md's Actual column, its Capacity arithmetic or a task cell to change at retro or complete. Here the
    # plan stays as reviewed (cells as planned, Actual empty, Capacity as planned); the retro and closeout crossings write
    # only Specrew's own Status and Completed lines; the closeout's Capacity correction goes to state.md and drift-log.md.
    $root = New-Fixture -PlanText (New-PlanText -Status 'reviewing') -Ledger (New-WriterLedger -Tasks @('T001=done', 'T002=done')) -Name 'plw-closeout'
    $iter = Join-Path $root "specs/$feature/iterations/001"
    [IO.File]::WriteAllText((Join-Path $iter 'review.md'), "# Review: Iteration 001`n`n**Overall Verdict**: accepted`n`n## Task Verdicts`n`n| Task | Verdict | Notes |`n| ---- | ------- | ----- |`n| T001 | pass | Input read and tested. |`n| T002 | pass | Report written and tested. |`n`n## Gap Ledger`n`nNo gaps.`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $iter 'drift-log.md'), "# Drift Log: Iteration 001`n`nNo drift.`n", $utf8)
    $t1 = Get-Tree -Root $root -Message 'the reviewed tree'
    $null = Sync-SpecrewCrossingMirrors -ProjectRoot $root -AuthorizedBoundary 'retro' -FeatureRef $feature -IterationNumber '001'
    [IO.File]::WriteAllText((Join-Path $iter 'retro.md'), "# Retro: Iteration 001`n`n## What went well`n`nThe report.`n", $utf8)
    $null = Sync-SpecrewCrossingMirrors -ProjectRoot $root -AuthorizedBoundary 'iteration-closeout' -FeatureRef $feature -IterationNumber '001'
    $planStatus = Get-MarkdownMetadataValue -Lines @(Get-Content -LiteralPath (Join-Path $root $planRel) -Encoding UTF8) -Label 'Status'
    [IO.File]::WriteAllText((Join-Path $iter 'state.md'), "# State: Iteration 001`n`n**Current Phase**: iteration-closeout`n**Iteration Status**: complete`n**Last Completed Task**: T002`n**Tasks Remaining**: 0`n`n## In Progress`n`n- None`n`n## Pending`n`n- None`n`n## Capacity correction`n`n- Used 3 of 10 points, as the Actuals sum; plan.md is left as reviewed.`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $iter 'drift-log.md'), "# Drift Log: Iteration 001`n`nNo drift.`n`n- Closeout note: the capacity figure is corrected in state.md, not in plan.md.`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $root '.specrew/start-context.json'), ('{{"schema":"v2","session_state":{{"active":true,"feature_ref":"{0}","iteration_number":"001","boundary_type":"iteration-closeout"}}}}' -f $feature), $utf8)
    $t2 = Get-Tree -Root $root -Message 'the closeout'
    $covers = Get-SpecrewReviewRunCoversCurrentSource -ProjectRoot $root -Result ([pscustomobject]@{ target_digest = $t1 }) -CurrentTreeId $t2
    Assert-True ([bool]$covers.covers) ('the review of the reviewed tree still covers the project after the closeout (reason: {0}; source: {1}; plan Status now {2})' -f $covers.reason, (@($covers.source) -join ','), $planStatus)
    $out = Invoke-ValidatorText -Root $root
    $planErrors = @($out -split "`n" | Where-Object { $_ -match '^\s*-\s' -and $_ -match 'plan\.md|terminal states|is deferred, but' })
    Assert-True ($planErrors.Count -eq 0) ('the validator asks nothing of plan.md at complete (errors naming the plan: {0})' -f ($planErrors -join ' | '))

    Write-Host '  --- case 10 (E189): a blank Completed line with no space after the colon, then dated, LF and CRLF (red before the fix) ---'
    # Feature 207 E189: the line pattern's head group took the space after the colon, so `**Completed**:` and
    # `**Completed**: 2026-12-22` had different heads and the mask refused - closeout then made the review out of date.
    $e189Probe = New-Fixture -PlanText (New-PlanText) -Name 'plw-e189'
    $e189Pairs = [Collections.Generic.List[string]]::new()
    $e189Labels = [Collections.Generic.List[string]]::new()
    foreach ($eol in @("`n", "`r`n")) {
        $eolName = if ($eol -eq "`n") { 'LF' } else { 'CRLF' }
        $blank = (New-PlanText -Status 'retro' -Completed '' -Eol $eol).Replace(('**Completed**: ' + $eol), ('**Completed**:' + $eol))
        Set-PlanText $e189Probe $blank
        $tBlank = Get-Tree -Root $e189Probe -Message ('blank ' + $eolName)
        Set-PlanText $e189Probe (New-PlanText -Status 'complete' -Completed '2026-12-22' -Eol $eol)
        $tDated = Get-Tree -Root $e189Probe -Message ('dated ' + $eolName)
        Set-PlanText $e189Probe ((New-PlanText -Status 'complete' -Completed 'soon' -Eol $eol))
        $tSoon = Get-Tree -Root $e189Probe -Message ('soon ' + $eolName)
        $e189Pairs.Add(('{0} {1}' -f $tBlank, $tDated)); $e189Labels.Add(('blank -> dated, ' + $eolName))
        $e189Pairs.Add(('{0} {1}' -f $tBlank, $tSoon)); $e189Labels.Add(('blank -> free text, ' + $eolName))
    }
    $e189File = Join-Path $e189Probe '.specrew/e189-pairs.txt'
    [IO.File]::WriteAllLines($e189File, [string[]]$e189Pairs)
    $e189Loop = "foreach (`$l in [IO.File]::ReadAllLines('$e189File')) { `$t = `$l.Split(' '); [string][bool](FN -ProjectRoot '$e189Probe' -OldTree `$t[0] -NewTree `$t[1] -Path '$planRel') }"
    $e189Gate = @(& pwsh -NoProfile -NonInteractive -Command ("Set-StrictMode -Version Latest; . '$gatePath'; " + $e189Loop.Replace('FN', 'Test-ReviewCampaignPlanChangeIsLifecycleOnly')) 2>&1 | ForEach-Object { [string]$_ })
    $e189Shared = @(& pwsh -NoProfile -NonInteractive -Command ("Set-StrictMode -Version Latest; . '$sharedGovernance'; " + $e189Loop.Replace('FN', 'Test-SpecrewPlanLifecycleOnlyChange')) 2>&1 | ForEach-Object { [string]$_ })
    $e189Expected = @('True', 'False', 'True', 'False')
    for ($i = 0; $i -lt $e189Expected.Count; $i++) {
        $g = if ($i -lt $e189Gate.Count) { $e189Gate[$i] } else { '(none)' }
        $s = if ($i -lt $e189Shared.Count) { $e189Shared[$i] } else { '(none)' }
        Assert-True ($s -ceq $e189Expected[$i]) ('shared: {0} reads {1} (got {2})' -f $e189Labels[$i], $e189Expected[$i], $s)
        Assert-True ($g -ceq $e189Expected[$i]) ('gate copy: {0} reads {1} (got {2})' -f $e189Labels[$i], $e189Expected[$i], $g)
    }
}
finally {
    foreach ($t in $temps) { if (Test-Path -LiteralPath $t) { Remove-Item -LiteralPath $t -Recurse -Force -ErrorAction SilentlyContinue } }
}

if ($script:Failures -gt 0) { Write-Host ("plan-lifecycle-write-keeps-review: {0} FAILED" -f $script:Failures); exit 1 }
Write-Host 'plan-lifecycle-write-keeps-review: all passed'
# Said explicitly: without it the script's exit code is the last native command's, here the validator's last run,
# and the lane command reads $LASTEXITCODE.
exit 0
