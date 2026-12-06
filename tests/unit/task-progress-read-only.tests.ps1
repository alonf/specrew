#requires -Version 7.0
# specrew-test-home: not-a-writer - calls the task-progress functions on fixture projects in temp folders; the resume cases and the session-start provider run in child processes whose HOME, USERPROFILE (and, for the provider, APPDATA and LOCALAPPDATA) point at a temp folder
#
# Feature 207 T004 (E13, FR-013). Reading task progress writes no file. Get-TaskProgressSummary - a GET verb, and what
# every session start reaches through the resume block (specrew start, the session-start hook and the bootstrap
# provider all build the launch contract: Get-StartPrompt -> Get-CoordinatorResumePromptBlock ->
# Get-CoordinatorResumeSnapshot -> Get-TaskProgressSummary) - computes the summary in memory. The sync writes only
# when a task entry changed. An iteration with no ledger reads as "no ledger yet", and the next status change or sync
# creates the ledger.
#
# Measured before the fix: the summary ran the sync, which rewrote tasks-progress.yml (its updated_at) and state.md
# (its Updated stamp and managed block) on every call, created a ledger where none was, and on a sealed iteration
# wrote a journal row.
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:AssertionCount = 0
$script:Failures = [Collections.Generic.List[string]]::new()
function Assert-True {
    param([bool] $Condition, [string] $Message)
    $script:AssertionCount++
    if (-not $Condition) { $script:Failures.Add($Message); Write-Host "FAIL: $Message" -ForegroundColor Red; return }
    Write-Host "PASS: $Message" -ForegroundColor Green
}

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
. (Join-Path $repoRoot 'scripts/internal/task-progress.ps1')

$work = Join-Path ([IO.Path]::GetTempPath()) ('f207-t004-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$feature = '001-fixture'

function Initialize-FixtureProject {
    param([Parameter(Mandatory)][string]$Name, [switch]$WithLedger)
    $root = Join-Path $work $Name
    $featureDir = Join-Path $root "specs/$feature"
    $iter = Join-Path $featureDir 'iterations/001'
    [IO.Directory]::CreateDirectory($iter) | Out-Null
    $utf8 = [Text.UTF8Encoding]::new($false)
    [IO.File]::WriteAllText((Join-Path $featureDir 'spec.md'), "# Fixture`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $featureDir 'tasks.md'), "# Tasks`n`n- [ ] T001 Build the engine`n- [ ] T002 Wire the adapter`n- [ ] T003 Write the docs`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $iter 'plan.md'), (@(
                '# Iteration Plan: 001', '', '**Status**: executing', '', '## Tasks', '',
                '| Task | Title | Requirement | Story | Effort | Owner | Status |',
                '| --- | --- | --- | --- | --- | --- | --- |',
                '| T001 | Build the engine | FR-001 | US1 | 1 | Implementer | done |',
                '| T002 | Wire the adapter | FR-002 | US1 | 1 | Implementer | in-progress |',
                '| T003 | Write the docs | FR-003 | US1 | 1 | Implementer | planned |') -join "`n") + "`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $iter 'state.md'), (@(
                '# Iteration State: 001', '', '**Schema**: v2', '**Current Phase**: before-implement', '**Iteration Status**: executing',
                '**Last Completed Task**: T001', '**Tasks Remaining**: T002, T003', '**In Progress**: T002', '**Baseline Ref**: HEAD',
                '**Updated**: 2026-12-01T00:00:00Z', '', '## Execution Summary', '', '- Hand-written line.') -join "`n") + "`n", $utf8)
    if ($WithLedger) {
        [IO.File]::WriteAllText((Join-Path $iter 'tasks-progress.yml'), (@(
                    'schema: "v1"', "feature: `"$feature`"", 'iteration: "001"', 'updated_at: "2026-12-01T00:00:00Z"', 'tasks:',
                    '  T001:', '    title: "Build the engine"', '    status: "done"', '    started_at: "2026-12-01T00:00:00Z"', '    completed_at: "2026-12-01T01:00:00Z"', '    blocked_reason: ""',
                    '  T002:', '    title: "Wire the adapter"', '    status: "in-progress"', '    started_at: "2026-12-01T01:00:00Z"', '    completed_at: ""', '    blocked_reason: ""',
                    '  T003:', '    title: "Write the docs"', '    status: "pending"', '    started_at: ""', '    completed_at: ""', '    blocked_reason: ""') -join "`n") + "`n", $utf8)
    }
    return [pscustomobject]@{ Root = $root; Iteration = $iter; Ledger = (Join-Path $iter 'tasks-progress.yml'); State = (Join-Path $iter 'state.md') }
}

function Get-TreeHashMap {
    param([Parameter(Mandatory)][string]$Root)
    $map = [ordered]@{}
    foreach ($file in @(Get-ChildItem -LiteralPath $Root -Recurse -File -Force | Sort-Object FullName)) {
        $map[[IO.Path]::GetRelativePath($Root, $file.FullName).Replace('\', '/')] = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
    }
    return $map
}

function Get-TreeChangeList {
    param([Parameter(Mandatory)]$Before, [Parameter(Mandatory)]$After)
    $changes = [Collections.Generic.List[string]]::new()
    foreach ($key in $After.Keys) {
        if (-not $Before.Contains($key)) { $changes.Add("added $key") }
        elseif ($Before[$key] -cne $After[$key]) { $changes.Add("changed $key") }
    }
    foreach ($key in $Before.Keys) { if (-not $After.Contains($key)) { $changes.Add("removed $key") } }
    return @($changes)
}

function Get-OptionalProperty($Object, [string]$Name) {
    if ($null -ne $Object -and $Object.PSObject.Properties[$Name]) { return $Object.$Name }
    return $null
}

try {
    Write-Host 'Case 1: the summary of an iteration with a ledger writes nothing, on every call'
    $p = Initialize-FixtureProject -Name 'ledger' -WithLedger
    $before = Get-TreeHashMap -Root $p.Root
    $summary = Get-TaskProgressSummary -ProjectRoot $p.Root -FeatureRef $feature -IterationNumber '001'
    $summary2 = Get-TaskProgressSummary -ProjectRoot $p.Root -FeatureRef $feature -IterationNumber '001'
    $changes = @(Get-TreeChangeList -Before $before -After (Get-TreeHashMap -Root $p.Root))
    Assert-True ($changes.Count -eq 0) ("ledger: two summaries change no file (changed: {0})" -f ($changes -join ', '))
    Assert-True ((@($summary.Complete | ForEach-Object id) -join ',') -eq 'T001' -and (@($summary.InProgress | ForEach-Object id) -join ',') -eq 'T002' -and (@($summary.Pending | ForEach-Object id) -join ',') -eq 'T003') 'ledger: the summary reads the ledger (T001 done, T002 in progress, T003 pending)'
    Assert-True ($null -ne $summary.LatestCompleted -and [string]$summary.LatestCompleted.id -eq 'T001') 'ledger: the latest completed task is T001'
    Assert-True ((Get-OptionalProperty $summary 'LedgerPresent') -eq $true) 'ledger: the summary says a ledger is present'
    Assert-True (@($summary2.Complete).Count -eq 1) 'ledger: the second summary reads the same'

    Write-Host 'Case 2: the summary of an iteration with no ledger creates none and writes nothing'
    $p = Initialize-FixtureProject -Name 'no-ledger'
    $before = Get-TreeHashMap -Root $p.Root
    $summary = Get-TaskProgressSummary -ProjectRoot $p.Root -FeatureRef $feature -IterationNumber '001'
    $changes = @(Get-TreeChangeList -Before $before -After (Get-TreeHashMap -Root $p.Root))
    Assert-True (-not (Test-Path -LiteralPath $p.Ledger)) 'no-ledger: no tasks-progress.yml is created'
    Assert-True ($changes.Count -eq 0) ("no-ledger: no file changes (changed: {0})" -f ($changes -join ', '))
    Assert-True ((Get-OptionalProperty $summary 'LedgerPresent') -eq $false) 'no-ledger: the summary says there is no ledger yet'
    Assert-True ((@($summary.Pending | ForEach-Object id) -join ',') -eq 'T001,T002,T003') 'no-ledger: the iteration plan''s tasks are read in memory, all pending'

    Write-Host 'Case 3: a sync with no task entry changed writes nothing'
    $p = Initialize-FixtureProject -Name 'sync-unchanged' -WithLedger
    $before = Get-TreeHashMap -Root $p.Root
    $null = Sync-IterationTaskProgress -ProjectRoot $p.Root -FeatureRef $feature -IterationNumber '001'
    $changes = @(Get-TreeChangeList -Before $before -After (Get-TreeHashMap -Root $p.Root))
    Assert-True ($changes.Count -eq 0) ("sync-unchanged: no file changes (changed: {0})" -f ($changes -join ', '))

    Write-Host 'Case 4: a sync where a task entry changed writes the ledger and state.md'
    $tasksPath = Join-Path $p.Root "specs/$feature/tasks.md"
    [IO.File]::WriteAllText($tasksPath, "# Tasks`n`n- [x] T001 Build the engine`n- [ ] T002 Wire the adapter`n- [x] T003 Write the docs`n", [Text.UTF8Encoding]::new($false))
    $before = Get-TreeHashMap -Root $p.Root
    $null = Sync-IterationTaskProgress -ProjectRoot $p.Root -FeatureRef $feature -IterationNumber '001'
    $changes = @(Get-TreeChangeList -Before $before -After (Get-TreeHashMap -Root $p.Root))
    Assert-True ($changes -contains "changed specs/$feature/iterations/001/tasks-progress.yml" -and $changes -contains "changed specs/$feature/iterations/001/state.md") ("sync-changed: the ledger and state.md are written (changed: {0})" -f ($changes -join ', '))
    Assert-True ([IO.File]::ReadAllText($p.Ledger) -match '(?ms)T003:.*?status: "done"') 'sync-changed: T003 is done in the ledger'

    Write-Host 'Case 5: a sync on an iteration with no ledger creates it'
    $p = Initialize-FixtureProject -Name 'sync-creates'
    $null = Sync-IterationTaskProgress -ProjectRoot $p.Root -FeatureRef $feature -IterationNumber '001'
    Assert-True (Test-Path -LiteralPath $p.Ledger) 'sync-creates: tasks-progress.yml exists after the sync'

    Write-Host 'Case 6: a status change still writes the ledger and state.md'
    $p = Initialize-FixtureProject -Name 'status-change' -WithLedger
    $null = Set-TaskStatus -ProjectRoot $p.Root -FeatureRef $feature -IterationNumber '001' -TaskId 'T003' -Status 'in-progress'
    Assert-True ([IO.File]::ReadAllText($p.Ledger) -match '(?ms)T003:.*?status: "in-progress"') 'status-change: the ledger has T003 in progress'
    Assert-True ([IO.File]::ReadAllText($p.State) -match '\*\*In Progress\*\*:\s*T002, T003') 'status-change: state.md has T002 and T003 in progress'

    # Round 1's finding-bdcbccda04bb057d (minor, rework on T004): Set-TaskStatus wrote the ledger and state.md even when
    # the requested status changed no task entry, refreshing updated_at and the Updated stamp and dirtying the tree.
    Write-Host 'Case 6b: a status request that changes no task entry writes nothing'
    $p = Initialize-FixtureProject -Name 'status-noop' -WithLedger
    $before = Get-TreeHashMap -Root $p.Root
    $null = Set-TaskStatus -ProjectRoot $p.Root -FeatureRef $feature -IterationNumber '001' -TaskId 'T003' -Status 'pending'
    $changes = @(Get-TreeChangeList -Before $before -After (Get-TreeHashMap -Root $p.Root))
    Assert-True ($changes.Count -eq 0) ("status-noop: pending to pending changes no file (changed: {0})" -f ($changes -join ', '))
    $null = Set-TaskStatus -ProjectRoot $p.Root -FeatureRef $feature -IterationNumber '001' -TaskId 'T002' -Status 'in-progress'
    $changes = @(Get-TreeChangeList -Before $before -After (Get-TreeHashMap -Root $p.Root))
    Assert-True ($changes.Count -eq 0) ("status-noop: in-progress to in-progress changes no file (changed: {0})" -f ($changes -join ', '))
    $result = Set-TaskStatus -ProjectRoot $p.Root -FeatureRef $feature -IterationNumber '001' -TaskId 'T001' -Status 'done'
    $changes = @(Get-TreeChangeList -Before $before -After (Get-TreeHashMap -Root $p.Root))
    Assert-True ($changes.Count -eq 0) ("status-noop: done to done changes no file and keeps its completion time (changed: {0})" -f ($changes -join ', '))
    Assert-True ([string]$result.CompletedAt -eq '2026-12-01T01:00:00Z' -or [string]$result.CompletedAt -match '^2026-12-01T01:00:00') ("status-noop: the returned completion time is the recorded one ({0})" -f $result.CompletedAt)
    $null = Set-TaskStatus -ProjectRoot $p.Root -FeatureRef $feature -IterationNumber '001' -TaskId 'T003' -Status 'in-progress'
    $changes = @(Get-TreeChangeList -Before $before -After (Get-TreeHashMap -Root $p.Root))
    Assert-True ($changes -contains "changed specs/$feature/iterations/001/tasks-progress.yml" -and $changes -contains "changed specs/$feature/iterations/001/state.md") ("status-noop: a real change after them still writes both files (changed: {0})" -f ($changes -join ', '))

    Write-Host 'Case 7: the summary of a sealed iteration writes nothing, not even a journal row'
    $p = Initialize-FixtureProject -Name 'sealed' -WithLedger
    $null = Write-SpecrewIterationSeal -IterationDirectory $p.Iteration -Feature $feature -Iteration '001' -Source 'iteration-closeout'
    $before = Get-TreeHashMap -Root $p.Root
    $summary = Get-TaskProgressSummary -ProjectRoot $p.Root -FeatureRef $feature -IterationNumber '001'
    $changes = @(Get-TreeChangeList -Before $before -After (Get-TreeHashMap -Root $p.Root))
    Assert-True ($changes.Count -eq 0) ("sealed: no file changes or is added (changed: {0})" -f ($changes -join ', '))
    Assert-True (@($summary.Complete).Count -eq 1 -and @($summary.InProgress).Count -eq 1) 'sealed: the summary reads the sealed ledger'

    Write-Host 'Case 8: a session-start resume block on an iteration with no ledger changes no iteration file and says "no ledger yet"'
    $p = Initialize-FixtureProject -Name 'resume'
    $before = Get-TreeHashMap -Root (Join-Path $p.Root 'specs')
    $privateHome = Join-Path $work 'home'
    [IO.Directory]::CreateDirectory($privateHome) | Out-Null
    $child = @"
`$env:HOME = '$privateHome'; `$env:USERPROFILE = '$privateHome'
. '$(Join-Path $repoRoot 'scripts/internal/coordinator-resume.ps1')'
`$block = Get-CoordinatorResumePromptBlock -ProjectRoot '$($p.Root)' -ResolvedFeaturePath '$(Join-Path $p.Root "specs/$feature")' -SessionState ([pscustomobject]@{ feature_ref = '$feature'; iteration_number = '001'; boundary_type = 'before-implement' })
[string]`$block
"@
    $out = @(& pwsh -NoProfile -NonInteractive -Command $child 2>&1 | ForEach-Object { [string]$_ })
    $text = $out -join "`n"
    $changes = @(Get-TreeChangeList -Before $before -After (Get-TreeHashMap -Root (Join-Path $p.Root 'specs')))
    Assert-True ($changes.Count -eq 0) ("resume: no file under specs/ changes (changed: {0})" -f ($changes -join ', '))
    Assert-True ($text -match 'Task progress: no ledger yet') ("resume: the block says 'Task progress: no ledger yet' (its task line: {0})" -f (@($out | Where-Object { $_ -match 'Task progress' }) -join ' | '))
    Assert-True ($text -match 'Start T001') 'resume: it still suggests the first task from the iteration plan'

    # Round 1's finding-b94d248194b78dff (major, a regression from T004): the resume block reads progress twice - the
    # summary, then Get-SpecrewResumeFromDisk's own reader, which read the ledger file directly; before T004 the
    # summary's sync rewrote the ledger first. With a stale ledger the two disagreed. Both branches of that reader are
    # covered: a later iteration (it read the ledger) and iteration 001 (it read tasks.md's checkboxes).
    function Invoke-StaleLedgerResume {
        param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][string]$Iteration, [Parameter(Mandatory)][string[]]$PlanRows, [Parameter(Mandatory)][string[]]$LedgerTasks)
        $root = Join-Path $work $Name
        $featureDir = Join-Path $root "specs/$feature"
        $iter = Join-Path $featureDir "iterations/$Iteration"
        [IO.Directory]::CreateDirectory($iter) | Out-Null
        [IO.Directory]::CreateDirectory((Join-Path $root '.specrew')) | Out-Null
        $utf8 = [Text.UTF8Encoding]::new($false)
        [IO.File]::WriteAllText((Join-Path $featureDir 'spec.md'), "# Fixture`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $featureDir 'tasks.md'), "# Tasks`n`n- [ ] T001 Build the engine`n- [ ] T002 Wire the adapter`n- [ ] T003 Write the docs`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $iter 'plan.md'), ((@("# Iteration Plan: $Iteration", '', '**Status**: executing', '', '## Tasks', '',
                        '| Task | Title | Requirement | Story | Effort | Owner | Status |', '| --- | --- | --- | --- | --- | --- | --- |') + $PlanRows) -join "`n") + "`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $iter 'state.md'), "# Iteration State: $Iteration`n`n**Schema**: v2`n**Current Phase**: before-implement`n**Iteration Status**: executing`n**Updated**: 2026-12-01T00:00:00Z`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $iter 'tasks-progress.yml'), ((@('schema: "v1"', "feature: `"$feature`"", "iteration: `"$Iteration`"", 'updated_at: "2026-12-01T00:00:00Z"', 'tasks:') + $LedgerTasks) -join "`n") + "`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root '.specrew/start-context.json'), ([ordered]@{ schema = 'v1'; session_state = [ordered]@{ active = $true; boundary_type = 'before-implement'; feature_ref = $feature; iteration_number = $Iteration } } | ConvertTo-Json -Depth 4), $utf8)
        $beforeSpecs = Get-TreeHashMap -Root (Join-Path $root 'specs')
        $script = @"
`$env:HOME = '$privateHome'; `$env:USERPROFILE = '$privateHome'
. '$(Join-Path $repoRoot 'scripts/internal/coordinator-resume.ps1')'
`$block = Get-CoordinatorResumePromptBlock -ProjectRoot '$root' -ResolvedFeaturePath '$featureDir' -SessionState ([pscustomobject]@{ feature_ref = '$feature'; iteration_number = '$Iteration'; boundary_type = 'before-implement' })
[string]`$block
"@
        $lines = @(& pwsh -NoProfile -NonInteractive -Command $script 2>&1 | ForEach-Object { [string]$_ })
        return [pscustomobject]@{ Text = ($lines -join "`n"); Lines = $lines; Changes = @(Get-TreeChangeList -Before $beforeSpecs -After (Get-TreeHashMap -Root (Join-Path $root 'specs'))) }
    }
    function Get-ResumeLine([string[]]$Lines, [string]$Pattern) { return (@($Lines | Where-Object { $_ -match $Pattern }) -join ' | ') }

    Write-Host 'Case 9: iteration 002 with a stale ledger (T001 removed from the plan): the resume block names T002 everywhere and writes nothing'
    $r = Invoke-StaleLedgerResume -Name 'stale-002' -Iteration '002' -PlanRows @('| T002 | Wire the adapter | FR-002 | US1 | 1 | Implementer | planned |', '| T003 | Write the docs | FR-003 | US1 | 1 | Implementer | planned |') -LedgerTasks @(
        '  T001:', '    title: "Build the engine"', '    status: "pending"', '    started_at: ""', '    completed_at: ""', '    blocked_reason: ""',
        '  T002:', '    title: "Wire the adapter"', '    status: "pending"', '    started_at: ""', '    completed_at: ""', '    blocked_reason: ""')
    Assert-True ($r.Changes.Count -eq 0) ("stale-002: no file under specs/ changes (changed: {0})" -f ($r.Changes -join ', '))
    Assert-True ($r.Text -match 'Start T002') ("stale-002: the suggested action starts T002 ({0})" -f (Get-ResumeLine $r.Lines 'Start T0'))
    Assert-True ($r.Text -match 'Starting now: T002' -and $r.Text -notmatch 'Starting now: T001') ("stale-002: 'Starting now' names T002, not the removed T001 ({0})" -f (Get-ResumeLine $r.Lines 'Starting now'))
    Assert-True ($r.Text -notmatch 'T001') 'stale-002: the removed T001 appears nowhere in the block'

    Write-Host 'Case 10: iteration 001 with a stale ledger (T001 done, T002 in progress, tasks.md unchecked, T003 new in the plan): both places name T002'
    $r = Invoke-StaleLedgerResume -Name 'stale-001' -Iteration '001' -PlanRows @('| T001 | Build the engine | FR-001 | US1 | 1 | Implementer | done |', '| T002 | Wire the adapter | FR-002 | US1 | 1 | Implementer | in-progress |', '| T003 | Write the docs | FR-003 | US1 | 1 | Implementer | planned |') -LedgerTasks @(
        '  T001:', '    title: "Build the engine"', '    status: "done"', '    started_at: "2026-12-01T00:00:00Z"', '    completed_at: "2026-12-01T01:00:00Z"', '    blocked_reason: ""',
        '  T002:', '    title: "Wire the adapter"', '    status: "in-progress"', '    started_at: "2026-12-01T01:00:00Z"', '    completed_at: ""', '    blocked_reason: ""')
    Assert-True ($r.Changes.Count -eq 0) ("stale-001: no file under specs/ changes (changed: {0})" -f ($r.Changes -join ', '))
    Assert-True ($r.Text -match 'Resume T002') ("stale-001: the suggested action resumes T002 ({0})" -f (Get-ResumeLine $r.Lines '(Resume|Start) T0'))
    Assert-True ($r.Text -match 'Starting now: T002' -and $r.Text -notmatch 'Starting now: T001') ("stale-001: 'Starting now' names T002, the open task, not the done T001 ({0})" -f (Get-ResumeLine $r.Lines 'Starting now'))
    Assert-True ($r.Text -match 'Tasks: 1 of 3 done') ("stale-001: the progress line counts the plan's three tasks, one done ({0})" -f (Get-ResumeLine $r.Lines 'Tasks: '))

    # The reviewer session's condition on the fix (7 Dec): the reader reaches the derivation by name, behind a
    # Get-Command check, so prove that the real session-start path never takes the fallback. The provider runs as the
    # hook runs it (--event-json, --project-root), in a child process whose HOME, USERPROFILE, APPDATA and LOCALAPPDATA
    # point at a temp folder, on a git fixture whose iteration 002 has a stale ledger. The fallback would read the ledger
    # in its order and say "next T001"; only the derivation says T002.
    function Invoke-ProviderResume {
        param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][ValidateSet('internal', 'extension')][string]$Copy)
        $root = Join-Path $work $Name
        $homeDir = Join-Path $work "$Name-home"
        $featureDir = Join-Path $root "specs/$feature"
        $iter = Join-Path $featureDir 'iterations/002'
        [IO.Directory]::CreateDirectory($iter) | Out-Null
        [IO.Directory]::CreateDirectory((Join-Path $root '.specrew')) | Out-Null
        foreach ($d in 'AppData/Roaming', 'AppData/Local') { [IO.Directory]::CreateDirectory((Join-Path $homeDir $d)) | Out-Null }
        $utf8 = [Text.UTF8Encoding]::new($false)
        [IO.File]::WriteAllText((Join-Path $featureDir 'spec.md'), "# Fixture`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $root '.specrew/config.yml'), "specrew_version: 0.40.0`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $iter 'plan.md'), ((@('# Iteration Plan: 002', '', '**Status**: executing', '', '## Tasks', '', '| Task | Title | Requirement | Story | Effort | Owner | Status |', '| --- | --- | --- | --- | --- | --- | --- |',
                        '| T002 | Wire the adapter | FR-002 | US1 | 1 | Implementer | planned |', '| T003 | Write the docs | FR-003 | US1 | 1 | Implementer | planned |') -join "`n") + "`n"), $utf8)
        [IO.File]::WriteAllText((Join-Path $iter 'state.md'), "# Iteration State: 002`n`n**Schema**: v2`n**Current Phase**: before-implement`n**Iteration Status**: executing`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $iter 'tasks-progress.yml'), ((@('schema: "v1"', "feature: `"$feature`"", 'iteration: "002"', 'updated_at: "2026-12-01T00:00:00Z"', 'tasks:',
                        '  T001:', '    title: "Build the engine"', '    status: "pending"', '    started_at: ""', '    completed_at: ""', '    blocked_reason: ""',
                        '  T002:', '    title: "Wire the adapter"', '    status: "pending"', '    started_at: ""', '    completed_at: ""', '    blocked_reason: ""') -join "`n") + "`n"), $utf8)
        [IO.File]::WriteAllText((Join-Path $root '.specrew/start-context.json'), ([ordered]@{ schema = 'v1'; session_state = [ordered]@{ active = $true; boundary_type = 'before-implement'; feature_ref = $feature; iteration_number = '002' } } | ConvertTo-Json -Depth 4), $utf8)
        $null = & git -C $root init -q -b main 2>&1
        $null = & git -C $root config user.email 'fixture@test' 2>&1
        $null = & git -C $root config user.name 'fixture' 2>&1
        $null = & git -C $root config core.autocrlf false 2>&1
        $null = & git -C $root add -A 2>&1
        $null = & git -C $root commit -q -m fixture 2>&1
        $beforeSpecs = Get-TreeHashMap -Root (Join-Path $root 'specs')
        # The extension copy has no bootstrap folder beside it; with SPECREW_MODULE_PATH it resolves this tree's, as a
        # downstream install resolves the module's.
        $provider = if ($Copy -eq 'internal') { Join-Path $repoRoot 'scripts/internal/specrew-bootstrap-provider.ps1' } else { Join-Path $repoRoot 'extensions/specrew-speckit/scripts/specrew-bootstrap-provider.ps1' }
        $moduleLine = if ($Copy -eq 'extension') { "`$env:SPECREW_MODULE_PATH = '$repoRoot'" } else { 'Remove-Item Env:SPECREW_MODULE_PATH -ErrorAction SilentlyContinue' }
        $event = '{"session_id":"f207-t004-' + $Name + '","source":"startup","hook_event_name":"SessionStart"}'
        $script = @"
`$env:HOME = '$homeDir'; `$env:USERPROFILE = '$homeDir'; `$env:APPDATA = '$(Join-Path $homeDir 'AppData/Roaming')'; `$env:LOCALAPPDATA = '$(Join-Path $homeDir 'AppData/Local')'
$moduleLine
& '$provider' --event-json '$event' --project-root '$root' 2>&1 | ForEach-Object { [string]`$_ }
"@
        $lines = @(& pwsh -NoProfile -NonInteractive -Command $script 2>&1 | ForEach-Object { [string]$_ })
        return [pscustomobject]@{ Text = ($lines -join "`n"); Lines = $lines; Changes = @(Get-TreeChangeList -Before $beforeSpecs -After (Get-TreeHashMap -Root (Join-Path $root 'specs'))) }
    }

    foreach ($copy in 'internal', 'extension') {
        Write-Host "Case 11 ($copy): the session-start provider, run as the hook runs it, reaches the derivation, not the fallback"
        $r = Invoke-ProviderResume -Name "provider-$copy" -Copy $copy
        Assert-True ($r.Text -notmatch 'PROVIDER_FAILED|LIVE_ENGINE_REFUSED') ("provider-{0}: the provider ran (no PROVIDER_FAILED; {1} output lines)" -f $copy, $r.Lines.Count)
        Assert-True ($r.Text -match 'Starting now: T002' -and $r.Text -notmatch 'Starting now: T001') ("provider-{0}: 'Starting now' names T002 ({1})" -f $copy, (Get-ResumeLine $r.Lines 'Starting now'))
        Assert-True ($r.Text -match 'Tasks: 0 of 2 done; next T002') ("provider-{0}: the progress line is the plan's two tasks, next T002 ({1})" -f $copy, (Get-ResumeLine $r.Lines 'Tasks: '))
        Assert-True ($r.Changes.Count -eq 0) ("provider-{0}: no file under specs/ changes (changed: {1})" -f $copy, ($r.Changes -join ', '))
    }
}
finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($script:Failures.Count -gt 0) {
    Write-Host ("task-progress read-only: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
Write-Host ("task-progress read-only: all {0} assertions pass" -f $script:AssertionCount) -ForegroundColor Green
exit 0
