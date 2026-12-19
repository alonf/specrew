Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Describe 'Boundary gate preflight' {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
        . (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
        . (Join-Path $repoRoot 'scripts/internal/gate-preflight.ps1')

        function New-PreflightRepo {
            param([Parameter(Mandatory)][string]$Name, [string]$ReleaseModel = 'local-only')
            $root = Join-Path $TestDrive $Name
            $null = New-Item -ItemType Directory -Path (Join-Path $root '.specrew') -Force
            $null = New-Item -ItemType Directory -Path (Join-Path $root 'specs/001-demo') -Force
            Set-Content -LiteralPath (Join-Path $root '.specrew/repository-governance.yml') -Value "release_model: $ReleaseModel`nrelease_model_provenance: recorded`npublish_target: null`n" -Encoding UTF8
            Set-Content -LiteralPath (Join-Path $root 'specs/001-demo/spec.md') -Value "# Demo`n" -Encoding UTF8
            & git -C $root init -q -b main
            & git -C $root config user.name preflight
            & git -C $root config user.email preflight@example.invalid
            & git -C $root add .
            & git -C $root commit -qm baseline
            return $root
        }

        function New-TaskStateRepo {
            # E161/E162 (feature 207): the ledger as Specrew's own writer writes it (ConvertTo-TaskProgressContent, loaded
            # in this function's scope only) and state.md's two lists as given, in the writer's own list form
            # (ConvertTo-TaskProgressIdList); then the real preflight at before-implement.
            param([string]$Name, [string[]]$Tasks, [string[]]$Remaining, [string[]]$InProgress)
            . (Join-Path $repoRoot 'scripts/internal/task-progress.ps1')
            $root = New-PreflightRepo $Name
            $iteration = Join-Path $root 'specs/001-demo/iterations/001'
            $null = New-Item -ItemType Directory -Path (Join-Path $iteration 'quality') -Force
            Set-Content -LiteralPath (Join-Path $iteration 'plan.md') -Value '# Plan'
            Set-Content -LiteralPath (Join-Path $iteration 'quality/hardening-gate.md') -Value '# Gate'
            $map = [ordered]@{}
            foreach ($t in $Tasks) { $at = $t.LastIndexOf('='); $map[$t.Substring(0, $at)] = [ordered]@{ title = 'task'; status = $t.Substring($at + 1); started_at = $null; completed_at = $null; blocked_reason = $null } }
            [IO.File]::WriteAllText((Join-Path $iteration 'tasks-progress.yml'), (ConvertTo-TaskProgressContent -FeatureRef '001-demo' -IterationNumber '001' -Tasks $map))
            Set-Content -LiteralPath (Join-Path $iteration 'state.md') -Value ("# State`n`n**Tasks Remaining**: {0}`n**In Progress**: {1}`n" -f (ConvertTo-TaskProgressIdList -TaskIds $Remaining), (ConvertTo-TaskProgressIdList -TaskIds $InProgress))
            & git -C $root add .
            & git -C $root commit -qm tasks
            return (Invoke-SpecrewGatePreflight -ProjectRoot $root -BoundaryType before-implement -FeatureRef 001-demo -IterationNumber 001)
        }
    }

    It 'treats the remote push check as not applicable for local-only projects' {
        $root = New-PreflightRepo 'local'
        $result = Invoke-SpecrewGatePreflight -ProjectRoot $root -BoundaryType specify -FeatureRef 001-demo
        $result.ok | Should -BeTrue
        ($result.checks | Where-Object name -eq pushed-head).status | Should -Be 'not-applicable'
    }

    It 'fails when a remote-delivered branch is not pushed at HEAD' {
        # T016 (FR-025): retargeted, not weakened. The unpushed HEAD is still refused at EVERY boundary -
        # under the name of the job that actually needs it, `verdict-commit-durable`, because three readers
        # resolve a boundary's auth_commit_hash back against git. `pushed-head` keeps only the DELIVERY job
        # its own schema describes, so at `specify` it is not-applicable and at a closeout it is the one that
        # refuses. Both halves are asserted here so neither can be silently dropped.
        $remote = Join-Path $TestDrive 'origin.git'
        & git init --bare -q $remote
        $root = New-PreflightRepo 'remote' 'push-only'
        & git -C $root remote add origin $remote
        & git -C $root push -q -u origin main
        Set-Content -LiteralPath (Join-Path $root 'README.md') -Value 'new' -Encoding UTF8
        & git -C $root add README.md
        & git -C $root commit -qm local-only-commit

        $atSpecify = Invoke-SpecrewGatePreflight -ProjectRoot $root -BoundaryType specify -FeatureRef 001-demo
        $atSpecify.ok | Should -BeFalse
        ($atSpecify.checks | Where-Object name -eq 'verdict-commit-durable').status | Should -Be 'fail'
        ($atSpecify.checks | Where-Object name -eq 'verdict-commit-durable').message | Should -Match 'git push origin'
        ($atSpecify.checks | Where-Object name -eq 'pushed-head').status | Should -Be 'not-applicable'

        $atCloseout = Invoke-SpecrewGatePreflight -ProjectRoot $root -BoundaryType iteration-closeout -FeatureRef 001-demo
        $atCloseout.ok | Should -BeFalse
        ($atCloseout.checks | Where-Object name -eq 'pushed-head').message | Should -Match 'not pushed'
    }

    It 'classifies dirty governance records separately from product or methodology paths' {
        $root = New-PreflightRepo 'dirty'
        $null = New-Item -ItemType Directory -Path (Join-Path $root '.specrew/runtime') -Force
        Set-Content -LiteralPath (Join-Path $root '.specrew/runtime/fact.json') -Value '{}'
        Set-Content -LiteralPath (Join-Path $root 'README.md') -Value 'dirty'
        $result = Invoke-SpecrewGatePreflight -ProjectRoot $root -BoundaryType specify -FeatureRef 001-demo
        $check = $result.checks | Where-Object name -eq working-tree
        $check.status | Should -Be fail
        @($check.evidence | Where-Object writer -eq governance-record).Count | Should -Be 1
        @($check.evidence | Where-Object writer -eq product-or-methodology).Count | Should -Be 1
    }

    It 'fails when task statuses or state summaries disagree' {
        $root = New-PreflightRepo 'tasks'
        $iteration = Join-Path $root 'specs/001-demo/iterations/001'
        $null = New-Item -ItemType Directory -Path (Join-Path $iteration 'quality') -Force
        Set-Content -LiteralPath (Join-Path $iteration 'plan.md') -Value '# Plan'
        Set-Content -LiteralPath (Join-Path $iteration 'quality/hardening-gate.md') -Value '# Gate'
        Set-Content -LiteralPath (Join-Path $iteration 'tasks-progress.yml') -Value "schema: v1`ntasks:`n  T001:`n    status: pending`n"
        Set-Content -LiteralPath (Join-Path $iteration 'state.md') -Value "# State`n`n**Tasks Remaining**: (none)`n**In Progress**: (none)`n"
        & git -C $root add .
        & git -C $root commit -qm inconsistent-tasks
        $result = Invoke-SpecrewGatePreflight -ProjectRoot $root -BoundaryType before-implement -FeatureRef 001-demo -IterationNumber 001
        $result.ok | Should -BeFalse
        ($result.checks | Where-Object name -eq task-state).status | Should -Be fail
    }

    Context 'E161 (feature 207): the task-state check reads every task id the ledger writer writes' {
        It 'reads ids such as D01, RV and V02 and finds state.md in agreement' {
            $result = New-TaskStateRepo -Name 'ids-agree' -Tasks @('D01=done', 'RV=pending', 'V02=blocked', 'RW=done') -Remaining @('RV', 'V02') -InProgress @()
            $check = $result.checks | Where-Object name -eq task-state
            $check.status | Should -Be pass
            $check.evidence.task_count | Should -Be 4
        }

        It 'fails when state.md names no remaining task while RV is still pending' {
            $result = New-TaskStateRepo -Name 'ids-disagree' -Tasks @('D01=done', 'RV=pending', 'RW=done') -Remaining @() -InProgress @()
            ($result.checks | Where-Object name -eq task-state).status | Should -Be fail
        }

        It 'never gives the status under V02 to the T task before it' {
            $result = New-TaskStateRepo -Name 'ids-mixed' -Tasks @('T001=pending', 'V02=done') -Remaining @('T001') -InProgress @()
            $check = $result.checks | Where-Object name -eq task-state
            $check.status | Should -Be pass
            $check.evidence.task_count | Should -Be 2
        }
    }

    Context 'E162 (feature 207): the task-state check asks only what every writer of state.md agrees on' {
        BeforeAll {
            function Invoke-WriterStatePreflight {
                # The ledger by Specrew's own writer (ConvertTo-TaskProgressContent) and state.md's lists by its own
                # summary writer (Update-IterationStateFromTaskProgress), loaded in this function's scope only; then the
                # real preflight. Returns the task-state check and the two lists the writer wrote.
                param([string]$Name, [string[]]$Tasks)
                . (Join-Path $repoRoot 'scripts/internal/task-progress.ps1')
                $root = New-PreflightRepo $Name
                $iteration = Join-Path $root 'specs/001-demo/iterations/001'
                $null = New-Item -ItemType Directory -Path (Join-Path $iteration 'quality') -Force
                Set-Content -LiteralPath (Join-Path $iteration 'plan.md') -Value "# Plan`n`n**Status**: executing`n"
                Set-Content -LiteralPath (Join-Path $iteration 'quality/hardening-gate.md') -Value '# Gate'
                Set-Content -LiteralPath (Join-Path $iteration 'state.md') -Value "# State`n`n**Current Phase**: before-implement`n**Iteration Status**: executing`n**Last Completed Task**: (none)`n**Tasks Remaining**: (none)`n**In Progress**: (none)`n"
                $map = [ordered]@{}
                foreach ($t in $Tasks) { $at = $t.LastIndexOf('='); $map[$t.Substring(0, $at)] = [ordered]@{ title = 'task'; status = $t.Substring($at + 1); started_at = $null; completed_at = $null; blocked_reason = $null } }
                [IO.File]::WriteAllText((Join-Path $iteration 'tasks-progress.yml'), (ConvertTo-TaskProgressContent -FeatureRef '001-demo' -IterationNumber '001' -Tasks $map))
                $written = Update-IterationStateFromTaskProgress -ProjectRoot $root -FeatureRef '001-demo' -IterationNumber '001' -Tasks $map
                & git -C $root add .
                & git -C $root commit -qm tasks
                $result = Invoke-SpecrewGatePreflight -ProjectRoot $root -BoundaryType before-implement -FeatureRef 001-demo -IterationNumber 001
                return [pscustomobject]@{ Check = ($result.checks | Where-Object name -eq task-state); Written = $written }
            }
        }

        It 'passes the state.md the writer writes with one task done, one in progress and one pending' {
            $r = Invoke-WriterStatePreflight -Name 'writer-mixed' -Tasks @('T001=done', 'T002=in-progress', 'T003=pending')
            $r.Written.TasksRemaining | Should -Be 'T003'
            $r.Written.InProgress | Should -Be 'T002'
            $r.Check.status | Should -Be pass
        }

        It 'passes the downstream shape: all done but three in progress, nothing remaining' {
            $r = Invoke-WriterStatePreflight -Name 'writer-downstream' -Tasks @('D01=done', 'C01=done', 'U01=in-progress', 'A01=done', 'V02=in-progress', 'RV=in-progress', 'RW=done')
            $r.Written.TasksRemaining | Should -Be '(none)'
            $r.Written.InProgress | Should -Be 'U01, V02, RV'
            $r.Check.status | Should -Be pass
        }

        It 'passes what the writer writes for blocked, deferred and needs-rework tasks' {
            $r = Invoke-WriterStatePreflight -Name 'writer-others' -Tasks @('T001=done', 'T002=blocked', 'T003=deferred', 'T004=needs-rework', 'T005=pending')
            $r.Written.TasksRemaining | Should -Be 'T003, T004, T005, T002'
            $r.Written.InProgress | Should -Be '(none)'
            $r.Check.status | Should -Be pass
        }

        It 'checks nothing about blocked, deferred and needs-rework, wherever state.md puts them' {
            foreach ($placing in @(@('T002, T003, T004', '(none)'), @('(none)', 'T002, T003, T004'), @('(none)', '(none)'))) {
                $r = New-TaskStateRepo -Name ('unasserted-' + [guid]::NewGuid().ToString('N').Substring(0, 6)) -Tasks @('T001=done', 'T002=blocked', 'T003=deferred', 'T004=needs-rework') -Remaining @($placing[0] -split ', ' | Where-Object { $_ -ne '(none)' }) -InProgress @($placing[1] -split ', ' | Where-Object { $_ -ne '(none)' })
                ($r.checks | Where-Object name -eq task-state).status | Should -Be pass -Because ("Remaining '{0}', In Progress '{1}'" -f $placing[0], $placing[1])
            }
        }

        It 'names each disagreeing task, its ledger status and the list it was expected in, and the two lines to write' {
            $r = New-TaskStateRepo -Name 'disagree-all' -Tasks @('T001=done', 'T002=in-progress', 'T003=pending', 'T004=blocked') -Remaining @('T001', 'T009') -InProgress @()
            $check = $r.checks | Where-Object name -eq task-state
            $check.status | Should -Be fail
            $check.message | Should -Match 'T002 \(in-progress\): expected under In Progress'
            $check.message | Should -Match 'T001 \(done\): expected in neither list'
            $check.message | Should -Match 'T003 \(pending\): expected under Tasks Remaining or In Progress'
            $check.message | Should -Match 'T009: named under Tasks Remaining but not in tasks-progress\.yml'
            $check.message | Should -Match ([regex]::Escape('**Tasks Remaining**: T003, T004'))
            $check.message | Should -Match ([regex]::Escape('**In Progress**: T002'))
            $check.message | Should -Not -Match 'T004 \('
        }
    }

    Context 'E162 (feature 207): a state.md last written by the resume helper reaches the preflight as it is' {
        BeforeAll {
            function Invoke-ResumeStatePreflight {
                # The ledger by Specrew's own writer, a plan whose task rows say the same, then resume-iteration.ps1 writes
                # state.md (as the specrew-iteration-resume skill runs it), then the real preflight. No boundary sync
                # rewrites state.md before its preflight (the structural guard below), so this file is what it reads.
                param([string]$Name, [string[]]$Tasks, [string]$Mode = 'continue')
                . (Join-Path $repoRoot 'scripts/internal/task-progress.ps1')
                $root = New-PreflightRepo $Name
                $iteration = Join-Path $root 'specs/001-demo/iterations/001'
                $null = New-Item -ItemType Directory -Path (Join-Path $iteration 'quality') -Force
                Set-Content -LiteralPath (Join-Path $iteration 'quality/hardening-gate.md') -Value '# Gate'
                $planStatus = @{ 'done' = 'done'; 'in-progress' = 'in-progress'; 'pending' = 'planned'; 'blocked' = 'blocked'; 'deferred' = 'deferred'; 'needs-rework' = 'needs-rework' }
                $map = [ordered]@{}
                $rows = foreach ($t in $Tasks) {
                    $at = $t.LastIndexOf('='); $id = $t.Substring(0, $at); $st = $t.Substring($at + 1)
                    $map[$id] = [ordered]@{ title = 'task'; status = $st; started_at = $null; completed_at = $null; blocked_reason = $null }
                    '| {0} | task | FR-001 | US1 | 1 | Implementer | {1} |' -f $id, $planStatus[$st]
                }
                Set-Content -LiteralPath (Join-Path $iteration 'plan.md') -Value ("# Plan`n`n**Status**: executing`n`n## Tasks`n`n| Task | Title | Requirement | Story | Effort | Owner | Status |`n| ---- | ----- | ----------- | ----- | ------ | ----- | ------ |`n" + ($rows -join "`n") + "`n")
                [IO.File]::WriteAllText((Join-Path $iteration 'tasks-progress.yml'), (ConvertTo-TaskProgressContent -FeatureRef '001-demo' -IterationNumber '001' -Tasks $map))
                $before = "# State`n`n**Current Phase**: before-implement`n**Iteration Status**: executing`n**Last Completed Task**: (none)`n**Tasks Remaining**: (none)`n**In Progress**: (none)`n**Updated**: 2026-12-19T00:00:00Z`n"
                [IO.File]::WriteAllText((Join-Path $iteration 'state.md'), $before)
                $resume = @(& pwsh -NoProfile -NonInteractive -File (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/resume-iteration.ps1') -IterationDirectory $iteration -ResumeMode $Mode -PassThru 2>&1 | ForEach-Object { [string]$_ })
                $after = [IO.File]::ReadAllText((Join-Path $iteration 'state.md'))
                & git -C $root add .
                & git -C $root commit -qm resumed
                $result = Invoke-SpecrewGatePreflight -ProjectRoot $root -BoundaryType before-implement -FeatureRef 001-demo -IterationNumber 001
                $value = { param($label) if ($after -match ('(?m)^\*\*' + $label + '\*\*:\s*(.+?)\s*$')) { $Matches[1] } else { $null } }
                return [pscustomobject]@{ Check = ($result.checks | Where-Object name -eq task-state); Rewritten = ($after -cne $before); Remaining = (& $value 'Tasks Remaining'); InProgress = (& $value 'In Progress'); Resume = ($resume -join "`n") }
            }
        }

        It 'with a blocked task (all six statuses) the helper in continue mode writes nothing, and the preflight reads the file as it was' {
            $r = Invoke-ResumeStatePreflight -Name 'resume-six' -Tasks @('T001=done', 'T002=in-progress', 'T003=pending', 'T004=blocked', 'T005=deferred', 'T006=needs-rework')
            $r.Rewritten | Should -BeFalse -Because $r.Resume
            $r.Check.status | Should -Be fail
            $r.Check.message | Should -Match 'T002 \(in-progress\): expected under In Progress'
        }

        It 'passes what the helper writes in continue mode for done, in-progress, pending, deferred and needs-rework' {
            $r = Invoke-ResumeStatePreflight -Name 'resume-five' -Tasks @('T001=done', 'T002=in-progress', 'T003=pending', 'T005=deferred', 'T006=needs-rework')
            $r.Rewritten | Should -BeTrue -Because $r.Resume
            $r.Remaining | Should -Be 'T003'
            $r.InProgress | Should -Be 'T002, T006'
            $r.Check.status | Should -Be pass -Because $r.Check.message
        }

        It 'passes the continue-mode move of a pending task into In Progress' {
            $r = Invoke-ResumeStatePreflight -Name 'resume-move' -Tasks @('T001=done', 'T002=pending', 'T003=pending', 'T005=deferred')
            $r.Rewritten | Should -BeTrue -Because $r.Resume
            $r.Remaining | Should -Be 'T003'
            $r.InProgress | Should -Be 'T002'
            $r.Check.status | Should -Be pass -Because $r.Check.message
        }

        It 'fails what the helper writes in replan mode, which empties In Progress while the ledger has a task in progress' {
            $r = Invoke-ResumeStatePreflight -Name 'resume-replan' -Tasks @('T001=done', 'T002=in-progress', 'T003=pending') -Mode 'replan'
            $r.Rewritten | Should -BeTrue -Because $r.Resume
            $r.InProgress | Should -Be '(none)'
            $r.Check.status | Should -Be fail
            $r.Check.message | Should -Match 'T002 \(in-progress\): expected under In Progress'
        }
    }

    It 'E162: no boundary sync writes the task summary of state.md before its preflight' {
        # The narrow rule stands because state.md reaches the preflight as its last writer left it. If a sync starts
        # rewriting state.md from the ledger first, this fails: the strict rule (task-progress.ps1's lists) could then be
        # reconsidered.
        $syncPath = Join-Path $repoRoot 'scripts/internal/sync-boundary-state.ps1'
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($syncPath, [ref]$null, [ref]$null)
        $commands = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true))
        $preflight = @($commands | Where-Object { $_.GetCommandName() -ceq 'Invoke-SpecrewGatePreflight' })
        $preflight.Count | Should -Be 1
        $writers = @($commands | Where-Object { $_.GetCommandName() -in @('Sync-IterationTaskProgress', 'Update-IterationStateFromTaskProgress', 'Set-TaskStatus', 'Set-TaskComplete', 'Set-TaskBlocked') -and $_.Extent.StartOffset -lt $preflight[0].Extent.StartOffset })
        $writers.Count | Should -Be 0 -Because (@($writers | ForEach-Object { $_.Extent.Text }) -join '; ')
    }

    It 'fails before a review-signoff packet when review.md is absent' {
        $root = New-PreflightRepo 'missing-review'
        $iteration = Join-Path $root 'specs/001-demo/iterations/001'
        $null = New-Item -ItemType Directory -Path $iteration -Force
        & git -C $root add .
        $result = Invoke-SpecrewGatePreflight -ProjectRoot $root -BoundaryType review-signoff -FeatureRef 001-demo -IterationNumber 001
        $result.ok | Should -BeFalse
        ($result.checks | Where-Object name -eq owed-artifact).message | Should -Match 'review.md'
    }

    It 'reports owed evidence as UNVERIFIABLE, never as absent, when the feature cannot be resolved' {
        # HelloWinUIReactive walk, 2026-08-30. With no resolvable feature - the ordinary state of a project
        # whose start-context carries no feature_ref - this check named `spec.md` as missing owed evidence
        # for a spec.md that existed on disk. Naming the same project with -FeatureRef made the identical
        # check pass. A refusal that is specific, confident and false is worse than one that admits a limit.
        #
        # FR-024's sibling reader already draws the distinction (Test-SpecrewBoundaryOwedArtifactsOnDisk
        # returns Absent=$false with no feature identity, method rule 12). Two readers of one contract
        # disagreed, and the one a human meets at a boundary was the wrong one.
        $root = New-PreflightRepo 'owed-unverifiable'
        $feature = Join-Path $root 'specs/001-demo'
        $null = New-Item -ItemType Directory -Path $feature -Force
        Set-Content -LiteralPath (Join-Path $feature 'spec.md') -Value '# Feature Specification: Demo' -Encoding UTF8
        & git -C $root add .
        $unresolved = Invoke-SpecrewGatePreflight -ProjectRoot $root -BoundaryType specify
        $owed = $unresolved.checks | Where-Object name -eq owed-artifact
        $owed.status | Should -Be 'not-applicable' -Because 'nothing was checked, so nothing may be reported as missing'
        $owed.message | Should -Not -Match 'is missing owed evidence' -Because 'a file that was never looked for must not be called absent'
        $owed.message | Should -Match 'could not resolve which feature' -Because 'the refusal names the actual limit'
        $owed.message | Should -Match '-Feature' -Because 'and the one action that resolves it'

        # And the same tree, with the feature named, still checks for real - the fix must not blind the check.
        $resolved = Invoke-SpecrewGatePreflight -ProjectRoot $root -BoundaryType specify -FeatureRef 001-demo
        ($resolved.checks | Where-Object name -eq owed-artifact).status | Should -Be 'pass'
    }

    It 'is wired before the boundary ratchet and every state mutation for initialized beta3 projects' {
        $source = Get-Content -LiteralPath (Join-Path $repoRoot 'scripts/internal/sync-boundary-state.ps1') -Raw -Encoding UTF8
        $preflightIndex = $source.IndexOf('Invoke-SpecrewGatePreflight', [StringComparison]::Ordinal)
        $ratchetIndex = $source.IndexOf('Invoke-SpecrewBoundaryRatchetGate', [StringComparison]::Ordinal)
        $preflightIndex | Should -BeGreaterThan -1
        $ratchetIndex | Should -BeGreaterThan $preflightIndex
        $source | Should -Match "repository-governance\.yml"
    }
}
