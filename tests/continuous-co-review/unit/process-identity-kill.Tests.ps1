#requires -Version 7.0
$ErrorActionPreference = 'Stop'

# E114 (feature 207): Specrew kills only processes it can prove are its own.
#
# Windows never updates a process's ParentProcessId when its parent exits, and it hands a freed PID to the next
# process that starts. A walk that trusts ParentProcessId alone therefore counts, as "descendants" of a new root,
# processes that were children of an earlier holder of the root's number: in the field, any user program whose
# launcher has exited (explorer.exe among them). A kill by bare number reaches whoever holds it now.
#
# R1 - the reaper (Stop-SpecrewIsolatedTask) kills a recorded supervisor or child only when the live process's start
#      time matches the start recorded for it; with no recorded start, or a different one, it kills nothing and the
#      run's journal says why.
# R2 - the walk: a process older than the root, whose recorded parent PID is the root's PID, is not a descendant; a
#      root that is dead, or whose PID now belongs to a younger process, names no descendants.
# R3 - the containment stop, job and tree-kill descriptors alike, spares such a process and journals what it killed
#      and what it spared.
# R4 - product level: the real Windows runtime port runs a real reviewer process; after the round's cleanup, a real
#      process of ours whose recorded parent PID is the reviewer's PID is still alive, and the runtime result's
#      process_kills names it as spared. Windows cannot be made to give a new process a chosen PID, so the one thing
#      this test supplies is the coincidence itself: the snapshot reports the victim's parent PID as the reviewer's.
#      The processes, the port, the cleanup and the kill calls are all real.
# Source guard - no kill path asks taskkill for a whole tree (/T): taskkill builds its own tree, and nothing here
#      proves that it checks creation times.
#
# R5 - the navigator's fallback reaper (used when the launcher cannot be loaded) follows R1, and when the identity
#      check itself cannot be loaded it kills nothing and journals that.
# Kill-site guard - every place in scripts/ and extensions/ that can end a process is on a reviewed list with the
#      reason it is safe; a new one, a changed one or a stale entry fails.
# E120 - the same for tests/, where a cleanup by a saved number can end a program of the developer's. A test ends such a
#      process through tests/support/owned-process.ps1, which fails the test when the process survives.
#
# Every process this suite starts is held by its Process object and killed through that object at the end.

BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
    . (Join-Path $script:RepoRoot 'scripts/internal/agent-tasks/isolated-task-launcher.ps1')
    . (Join-Path $script:RepoRoot 'scripts/internal/agent-tasks/process-tree.ps1')
    if ($IsWindows) {
        Import-Module CimCmdlets
        . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/review-authority-core.ps1')
        . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/review-authority-store.ps1')
        . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/review-result-ingestor.ps1')
        . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/review-windows-runtime-port.ps1')
    }
    $script:Pwsh = (Get-Command pwsh -CommandType Application | Select-Object -First 1).Source
    $script:Started = [System.Collections.Generic.List[System.Diagnostics.Process]]::new()

    function script:Start-HarmlessProcess {
        param([int]$Seconds = 120)
        $spArgs = @{ FilePath = $script:Pwsh; ArgumentList = @('-NoProfile', '-NonInteractive', '-Command', "Start-Sleep -Seconds $Seconds"); PassThru = $true }
        if ($IsWindows) { $spArgs.WindowStyle = 'Hidden' }
        $p = Start-Process @spArgs
        $script:Started.Add($p)
        $null = $p.StartTime   # opens the handle now, so this PID cannot be handed to anyone else while we hold it
        return $p
    }

    function script:Test-ProcessAlive {
        param([int]$ProcId, [Parameter(Mandatory)][datetime]$StartedAt)
        $p = Get-Process -Id $ProcId -ErrorAction SilentlyContinue
        if ($null -eq $p) { return $false }
        try { return [Math]::Abs(($p.StartTime.ToUniversalTime() - $StartedAt.ToUniversalTime()).TotalMilliseconds) -lt 50 } finally { $p.Dispose() }
    }

    function script:Wait-ProcessGone {
        param([Parameter(Mandatory)][System.Diagnostics.Process]$Process, [int]$Seconds = 10)
        try { return $Process.WaitForExit($Seconds * 1000) } catch { return $true }
    }

    # The real process table, read through the cmdlet's own CommandInfo object: a Get-CimInstance mock is resolved by
    # name, so invoking the object itself cannot reach the mock.
    $script:RealGetCimInstance = if ($IsWindows) { Get-Command -Name Get-CimInstance -CommandType Cmdlet } else { $null }
    function script:Get-RealProcessRows {
        foreach ($i in (& $script:RealGetCimInstance -ClassName Win32_Process -ErrorAction Stop)) {
            [pscustomobject]@{
                ProcessId       = [uint32]$i.ProcessId
                ParentProcessId = [uint32]$i.ParentProcessId
                CreationDate    = $i.CreationDate
                Name            = [string]$i.Name
            }
        }
    }

    function script:New-Row {
        param([int]$ProcId, [int]$ParentId, [datetime]$Created, [string]$Name)
        return [pscustomobject]@{ ProcessId = [uint32]$ProcId; ParentProcessId = [uint32]$ParentId; CreationDate = $Created; Name = $Name }
    }

    # The snapshot as the product will see it: the real table, with one row's parent PID replaced. Nothing is
    # replaced while $script:InjectVictim is 0, which is how the pass-through is checked before a test relies on it.
    $script:InjectVictim = 0
    $script:InjectParent = 0
    $script:InjectParentFile = $null
    function script:Get-InjectedProcessRows {
        $parent = $script:InjectParent
        if ($script:InjectParentFile -and (Test-Path -LiteralPath $script:InjectParentFile)) {
            $parent = [int]((Get-Content -LiteralPath $script:InjectParentFile -Raw).Trim())
        }
        foreach ($row in (Get-RealProcessRows)) {
            if ($script:InjectVictim -ne 0 -and $parent -ne 0 -and $row.ProcessId -eq [uint32]$script:InjectVictim) { $row.ParentProcessId = [uint32]$parent }
            $row
        }
    }

    # The walk returns its PID array whole (`return , ...`, the helper's long-standing convention); this unrolls it.
    function script:Get-DescendantIds {
        param([Parameter(Mandatory)][int]$RootPid, $RootStartedAt)
        $splat = @{ RootPid = $RootPid }
        if ($PSBoundParameters.ContainsKey('RootStartedAt')) { $splat.RootStartedAt = $RootStartedAt }
        $ids = [System.Collections.Generic.List[int]]::new()
        foreach ($item in @(Get-SpecrewProcessTreeDescendants @splat)) { foreach ($id in @($item)) { $ids.Add([int]$id) } }
        return , ($ids.ToArray())
    }

    function script:Read-JournalLines {
        param([Parameter(Mandatory)][string]$Path)
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return @() }
        return @(Get-Content -LiteralPath $Path | Where-Object { $_.Trim() } | ForEach-Object { $_ | ConvertFrom-Json })
    }
}

AfterAll {
    foreach ($p in $script:Started) {
        try { if (-not $p.HasExited) { $p.Kill($true) } } catch { $null = $_ }
        try { $p.Dispose() } catch { $null = $_ }
    }
}

Describe 'E114 R1: the reaper kills nothing it cannot prove belongs to the run' {
    It 'leaves alive a process named as supervisor and child with <Case>' -TestCases @(
        @{ Case = 'no recorded start time'; Shift = $null; Reason = 'identity-unproven' }
        @{ Case = 'a different recorded start time'; Shift = -7; Reason = 'identity-mismatch' }
    ) {
        param($Case, $Shift, $Reason)
        $h = Start-HarmlessProcess
        $start = $h.StartTime.ToUniversalTime()
        $runDir = Join-Path $TestDrive ('run-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $runDir -Force | Out-Null
        $reg = [ordered]@{ run_id = 'e114-r1'; status = 'running'; supervisor_pid = $h.Id; child_pid = $h.Id; run_dir = $runDir; worktree_path = (Join-Path $runDir 'no-such-worktree') }
        if ($null -ne $Shift) {
            $reg.supervisor_started_at = $start.AddMinutes($Shift).ToString('o')
            $reg.child_started_at = $start.AddMinutes($Shift).ToString('o')
        }
        $regPath = Join-Path $runDir 'registry.json'
        [IO.File]::WriteAllText($regPath, ($reg | ConvertTo-Json -Depth 4), [Text.UTF8Encoding]::new($false))

        $null = Stop-SpecrewIsolatedTask -RegistryPath $regPath -Reason 'crashed'
        Start-Sleep -Milliseconds 1500

        Test-ProcessAlive -ProcId $h.Id -StartedAt $start | Should -BeTrue -Because "the reaper must not kill a process it cannot prove is the run's own ($Case)"
        $records = @(Read-JournalLines -Path (Join-Path $runDir 'process-kills.jsonl'))
        @($records | Where-Object { $_.event -eq 'process-spared' -and [int]$_.pid -eq $h.Id -and $_.reason -eq $Reason }).Count | Should -BeGreaterThan 0 -Because 'a spared process is journaled with the reason, so a skipped reap is visible'
        @($records | Where-Object { $_.event -eq 'process-kill' -and [int]$_.pid -eq $h.Id }).Count | Should -Be 0
    }

    It 'still kills the run''s own process when its recorded start time matches (control)' {
        $h = Start-HarmlessProcess
        $start = $h.StartTime.ToUniversalTime()
        $runDir = Join-Path $TestDrive ('run-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $runDir -Force | Out-Null
        $reg = [ordered]@{
            run_id = 'e114-r1-control'; status = 'running'; supervisor_pid = $h.Id; child_pid = $h.Id; run_dir = $runDir
            worktree_path = (Join-Path $runDir 'no-such-worktree'); supervisor_started_at = $start.ToString('o'); child_started_at = $start.ToString('o')
        }
        $regPath = Join-Path $runDir 'registry.json'
        [IO.File]::WriteAllText($regPath, ($reg | ConvertTo-Json -Depth 4), [Text.UTF8Encoding]::new($false))

        $null = Stop-SpecrewIsolatedTask -RegistryPath $regPath -Reason 'crashed'

        Wait-ProcessGone -Process $h | Should -BeTrue -Because 'a proven orphan is still reaped'
    }
}

Describe 'E193: the verified kill holds the process handle from the identity check through the kill' -Skip:(-not $IsWindows) {
    # Round 9 (unstored run): for a Process found by its number, .NET opens a temporary handle to read StartTime and closes
    # it, and Kill() opens another by number; taskkill acts on the number. Between the check and the kill the process can
    # exit and Windows can give its number to another process, which is then killed. Windows does not reuse a number while
    # a handle to the process is open, so the handle is opened (SafeHandle) before the start time is read and held until
    # the kill is done. The fake records the order: what was read, and whether the handle was held at the time.
    BeforeEach {
        $script:FakeLog = [Collections.Generic.List[string]]::new()
        $script:Fake = [pscustomobject]@{ Held = $false; FailHandle = $false; Start = [datetime]::Now.AddMinutes(-3) }
        $script:Fake | Add-Member -MemberType ScriptProperty -Name SafeHandle -Value {
            $script:FakeLog.Add('handle'); if ($this.FailHandle) { throw 'Access is denied' }; $this.Held = $true; return 'fake-handle' }
        $script:Fake | Add-Member -MemberType ScriptProperty -Name StartTime -Value { $script:FakeLog.Add('start-time held=' + $this.Held); return $this.Start }
        $script:Fake | Add-Member -MemberType NoteProperty -Name ProcessName -Value 'fake-process'
        $script:Fake | Add-Member -MemberType NoteProperty -Name HasExited -Value $false
        $script:Fake | Add-Member -MemberType ScriptMethod -Name Kill -Value { $script:FakeLog.Add('kill held=' + $this.Held) }
        $script:Fake | Add-Member -MemberType ScriptMethod -Name Dispose -Value { $script:FakeLog.Add('dispose'); $this.Held = $false }
        Mock -CommandName Get-Process -MockWith { $script:Fake }
        Mock -CommandName taskkill -MockWith { $script:FakeLog.Add('taskkill held=' + $script:Fake.Held) }
    }

    It 'opens the handle before reading the start time, and kills while it is held' {
        $journal = [Collections.Generic.List[object]]::new()
        Stop-SpecrewVerifiedProcess -ProcessId 424242 -ExpectedStartedAt $script:Fake.Start.ToUniversalTime() -Reason 'e193' -Journal $journal
        ($script:FakeLog -join ' | ') | Should -BeExactly 'handle | start-time held=True | kill held=True | dispose'
        @($journal | Where-Object { $_.event -eq 'process-kill' }).Count | Should -Be 1
    }

    It 'asks the process to close by its number only while the handle is held (graceful)' {
        Stop-SpecrewVerifiedProcess -ProcessId 424242 -ExpectedStartedAt $script:Fake.Start.ToUniversalTime() -Reason 'e193' -Graceful
        ($script:FakeLog -join ' | ') | Should -BeExactly 'handle | start-time held=True | taskkill held=True | dispose'
    }

    It 'spares a process whose handle cannot be opened, without reading its start time or killing it' {
        $script:Fake.FailHandle = $true
        $journal = [Collections.Generic.List[object]]::new()
        Stop-SpecrewVerifiedProcess -ProcessId 424242 -ExpectedStartedAt $script:Fake.Start.ToUniversalTime() -Reason 'e193' -Journal $journal
        @($script:FakeLog | Where-Object { $_ -like 'kill*' -or $_ -like 'taskkill*' -or $_ -like 'start-time*' }).Count | Should -Be 0
        @($journal | Where-Object { $_.event -eq 'process-spared' -and $_.reason -eq 'handle-unavailable' }).Count | Should -Be 1
    }
}

Describe 'E114 R2: the walk counts only real descendants' -Skip:(-not $IsWindows) {
    BeforeAll {
        $script:T0 = [datetime]::Now.AddHours(-1)
        $script:Rows = @(
            New-Row -ProcId 4 -ParentId 0 -Created $script:T0.AddDays(-1) -Name 'System'
            New-Row -ProcId 61000 -ParentId 4 -Created $script:T0 -Name 'root.exe'
            New-Row -ProcId 61004 -ParentId 61000 -Created $script:T0.AddSeconds(5) -Name 'child.exe'
            New-Row -ProcId 61008 -ParentId 61004 -Created $script:T0.AddSeconds(6) -Name 'grandchild.exe'
            New-Row -ProcId 62000 -ParentId 61000 -Created $script:T0.AddSeconds(-30) -Name 'stranger.exe'
            New-Row -ProcId 62004 -ParentId 62000 -Created $script:T0.AddSeconds(-20) -Name 'stranger-child.exe'
        )
    }

    It 'does not count a process older than the root whose recorded parent PID is the root''s PID' {
        Mock -CommandName Get-CimInstance -MockWith { $script:Rows }
        $found = @((Get-DescendantIds -RootPid 61000) | Sort-Object)
        ($found -join ',') | Should -Be '61004,61008' -Because 'stranger.exe was the child of an earlier holder of PID 61000, and its own child goes with it'
    }

    It 'names no descendants for a root that is no longer running' {
        $rows = @($script:Rows | Where-Object { $_.ProcessId -ne 61000 })
        Mock -CommandName Get-CimInstance -MockWith { $rows }.GetNewClosure()
        (Get-DescendantIds -RootPid 61000).Count | Should -Be 0 -Because 'once the root has exited, nothing proves which processes it started'
    }

    It 'names no descendants when the root''s PID now belongs to a younger process' {
        Mock -CommandName Get-CimInstance -MockWith { $script:Rows }
        # The caller recorded the root as started 10 minutes before the process that now holds PID 61000.
        $recorded = $script:T0.AddMinutes(-10).ToUniversalTime()
        (Get-DescendantIds -RootPid 61000 -RootStartedAt $recorded).Count | Should -Be 0
    }
}

Describe 'E114 R2 (both platforms): the walk refuses a root whose start time does not match' {
    It 'returns nothing for a live root recorded with a different start time' {
        $h = Start-HarmlessProcess
        $wrong = $h.StartTime.ToUniversalTime().AddMinutes(-5)
        (Get-DescendantIds -RootPid $h.Id -RootStartedAt $wrong).Count | Should -Be 0
        $refused = Get-SpecrewProcessTreeMembers -RootPid $h.Id -RootStartedAt $wrong
        $refused.root | Should -BeNullOrEmpty
        $refused.reason | Should -Be 'identity-mismatch'
        # Control: the same live root with its real start time is accepted.
        $accepted = Get-SpecrewProcessTreeMembers -RootPid $h.Id -RootStartedAt $h.StartTime.ToUniversalTime()
        [int]$accepted.root.pid | Should -Be $h.Id
    }
}

Describe 'E114 R3: the containment stop spares a process whose recorded parent PID is the root''s' -Skip:(-not $IsWindows) {
    BeforeEach {
        $script:InjectVictim = 0; $script:InjectParent = 0; $script:InjectParentFile = $null
        Mock -CommandName Get-CimInstance -MockWith { Get-InjectedProcessRows }
    }

    It 'passes the real process table through unchanged when nothing is injected (probe check)' {
        $real = @(Get-RealProcessRows | Where-Object { $_.ProcessId -eq [uint32]$PID })
        $wrapped = @(Get-CimInstance Win32_Process | Where-Object { $_.ProcessId -eq [uint32]$PID })
        $wrapped.Count | Should -Be 1
        $wrapped[0].ParentProcessId | Should -Be $real[0].ParentProcessId
        $wrapped[0].CreationDate | Should -Be $real[0].CreationDate
    }

    It 'with a <Kind> descriptor: the root dies, the older process survives' -TestCases @(
        @{ Kind = 'tree-kill' }
        @{ Kind = 'job-object' }
    ) {
        param($Kind)
        $victim = Start-HarmlessProcess
        $victimStart = $victim.StartTime.ToUniversalTime()
        Start-Sleep -Milliseconds 300
        $root = Start-HarmlessProcess
        if ($Kind -eq 'job-object') {
            Initialize-SpecrewProcessContainmentRuntime
            $desc = New-SpecrewProcessContainment -ChildPid $root.Id
            $desc.mode | Should -Be 'job-object'
        }
        else {
            $desc = [pscustomobject]@{ mode = 'tree-kill'; child_pid = $root.Id; child_pgid = $null; job_handle = $null; degraded_reason = 'e114-test'; child_started_at = $root.StartTime.ToUniversalTime() }
        }
        $script:InjectVictim = $victim.Id; $script:InjectParent = $root.Id
        $seen = @(Get-CimInstance Win32_Process | Where-Object { $_.ProcessId -eq [uint32]$victim.Id })
        [int]$seen[0].ParentProcessId | Should -Be $root.Id -Because 'the snapshot the product reads must carry the injected parent, or this test proves nothing'
        try { Stop-SpecrewProcessContainment -Containment $desc -GraceSeconds 0 }
        finally { if ($Kind -eq 'job-object') { Close-SpecrewProcessContainment -Containment $desc } }

        Wait-ProcessGone -Process $root | Should -BeTrue -Because 'the root is ours and proven, so it is killed'
        Start-Sleep -Milliseconds 500
        Test-ProcessAlive -ProcId $victim.Id -StartedAt $victimStart | Should -BeTrue -Because 'a process older than the root is not its child, whatever its recorded parent PID says'
    }

    It 'journals what it killed and what it spared, in the list and in the file' {
        $victim = Start-HarmlessProcess
        Start-Sleep -Milliseconds 300
        $root = Start-HarmlessProcess
        $desc = [pscustomobject]@{ mode = 'tree-kill'; child_pid = $root.Id; child_pgid = $null; job_handle = $null; degraded_reason = 'e114-test'; child_started_at = $root.StartTime.ToUniversalTime() }
        $script:InjectVictim = $victim.Id; $script:InjectParent = $root.Id
        $journal = [System.Collections.Generic.List[object]]::new()
        $journalPath = Join-Path $TestDrive ('kills-' + [guid]::NewGuid().ToString('N') + '.jsonl')

        Stop-SpecrewProcessContainment -Containment $desc -GraceSeconds 0 -Journal $journal -JournalPath $journalPath

        $spared = @($journal | Where-Object { $_.event -eq 'process-spared' -and [int]$_.pid -eq $victim.Id })
        $spared.Count | Should -Be 1
        $spared[0].reason | Should -Be 'parent-pid-reused'
        [int]$spared[0].root_pid | Should -Be $root.Id
        $spared[0].image | Should -Not -BeNullOrEmpty
        $spared[0].started_at | Should -Not -BeNullOrEmpty
        $killed = @($journal | Where-Object { $_.event -eq 'process-kill' -and [int]$_.pid -eq $root.Id })
        $killed.Count | Should -Be 1
        $killed[0].image | Should -Not -BeNullOrEmpty
        $killed[0].reason | Should -Not -BeNullOrEmpty
        $fileRecords = @(Read-JournalLines -Path $journalPath)
        $fileRecords.Count | Should -Be $journal.Count -Because 'the file holds the same records as the list'
        @($fileRecords | Where-Object { $_.event -eq 'process-spared' -and [int]$_.pid -eq $victim.Id }).Count | Should -Be 1
    }
}

Describe 'E114 R4: a review round''s cleanup leaves an unrelated process alive' -Skip:(-not $IsWindows) {
    BeforeAll {
        $script:R4Runner = Join-Path $TestDrive 'r4-runner.ps1'
        [IO.File]::WriteAllText($script:R4Runner, @'
param([string]$RootPidPath, [string]$CandidatePath, [string]$Mode)
[IO.File]::WriteAllText($RootPidPath, [string]$PID)
$candidate = [ordered]@{ schema_version = '1.0'; run_id = 'run-one'; target_digest = 'digest-one'; completion = 'complete'; verdict = 'pass'; summary = 'e114 r4'; findings = @() }
[IO.File]::WriteAllText($CandidatePath, ($candidate | ConvertTo-Json -Compress), [Text.UTF8Encoding]::new($false))
if ($Mode -eq 'timeout') { Start-Sleep -Seconds 30 } else { Start-Sleep -Milliseconds 800 }
'@, [Text.UTF8Encoding]::new($false))
    }

    BeforeEach {
        $script:InjectVictim = 0; $script:InjectParent = 0; $script:InjectParentFile = $null
        Mock -CommandName Get-CimInstance -MockWith { Get-InjectedProcessRows }
    }

    It 'after a round that <Mode>: the process survives and the result journals it' -TestCases @(
        @{ Mode = 'timeout'; Outcome = 'timed-out'; Timeout = 2; ExpectSpared = $true }
        @{ Mode = 'complete'; Outcome = 'completed'; Timeout = 20; ExpectSpared = $false }
    ) {
        param($Mode, $Outcome, $Timeout, $ExpectSpared)
        $root = Join-Path $TestDrive ('r4-' + $Mode)
        $snapshot = Join-Path $root 'snapshot'; $stage = Join-Path $root 'stage'
        New-Item -ItemType Directory -Path $snapshot, $stage -Force | Out-Null
        $invocation = [pscustomobject][ordered]@{
            schema_version = '1.0'; campaign_id = 'cmp-demo'; run_id = 'run-one'; target_digest = 'digest-one'
            snapshot_path = $snapshot; review_scope = 'fixture'; prompt_path = (Join-Path $root 'prompt.md')
            candidate_result_path = (Join-Path $stage 'candidate.json'); candidate_report_path = (Join-Path $stage 'candidate.md')
            deadline = '2026-12-31T00:00:00Z'
        }
        $rootPidPath = Join-Path $stage 'root.pid'
        $spec = [pscustomobject][ordered]@{
            schema_version = '1.0'; harness_id = 'fixture-process'; command = $script:Pwsh
            argument_list = @('-NoProfile', '-File', $script:R4Runner, $rootPidPath, $invocation.candidate_result_path, $Mode)
            prompt_transport = 'argument'; stdin_text = $null; working_directory = $snapshot
            environment_delta = [ordered]@{ SPECREW_REFOCUS_DISABLE = '1' }
            candidate_result_path = $invocation.candidate_result_path; deadline = $invocation.deadline
            timeout_seconds = $Timeout; result_transport = 'file-primary'; stdout_authority = $false
        }
        $harness = [pscustomobject]@{ id = 'fixture-process'; build_process = { param($i, $e) $spec }.GetNewClosure() }

        $victim = Start-HarmlessProcess
        $victimStart = $victim.StartTime.ToUniversalTime()
        Start-Sleep -Milliseconds 300
        $script:InjectVictim = $victim.Id; $script:InjectParentFile = $rootPidPath

        $result = & (New-ReviewWindowsRuntimePort -TimeoutSeconds $Timeout -TerminationGraceSeconds 0).invoke $harness $invocation {} @{}

        $result.runtime_outcome | Should -Be $Outcome -Because ([string]$result.failure_reason)
        Test-Path -LiteralPath $rootPidPath | Should -BeTrue -Because 'the reviewer ran, so its PID was the recorded parent'
        Start-Sleep -Milliseconds 500
        Test-ProcessAlive -ProcId $victim.Id -StartedAt $victimStart | Should -BeTrue -Because 'the round''s cleanup must not kill a process older than its reviewer'
        $seen = @(Get-InjectedProcessRows | Where-Object { $_.ProcessId -eq [uint32]$victim.Id })
        [int]$seen[0].ParentProcessId | Should -Be ([int]((Get-Content -LiteralPath $rootPidPath -Raw).Trim())) -Because 'the snapshot the product read must carry the injected parent, or this test proves nothing'
        $result.PSObject.Properties.Name | Should -Contain 'process_kills'
        if ($ExpectSpared) {
            @($result.process_kills | Where-Object { $_.event -eq 'process-spared' -and [int]$_.pid -eq $victim.Id -and $_.reason -eq 'parent-pid-reused' }).Count | Should -Be 1
        }
        @($result.process_kills | Where-Object { $_.event -eq 'process-kill' -and [int]$_.pid -eq $victim.Id }).Count | Should -Be 0
    }
}

Describe 'E114 R5: the navigator''s fallback reaper kills nothing it cannot prove belongs to the run' {
    BeforeAll {
        . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/continuous-co-review-navigator.ps1')

        function script:New-FallbackReapEntry {
            # A pending entry naming one live process as supervisor and as child, the child either in the registry or in
            # the run's telemetry (the detached entry records it there).
            param([Parameter(Mandatory)][int]$ProcId, [AllowNull()]$StartedAt, [switch]$ChildInTelemetry, [switch]$NoSupervisor)
            $runDir = Join-Path $TestDrive ('fallback-' + [guid]::NewGuid().ToString('N'))
            New-Item -ItemType Directory -Path $runDir -Force | Out-Null
            $start = if ($null -ne $StartedAt) { ([datetime]$StartedAt).ToUniversalTime().ToString('o') } else { $null }
            $reg = [ordered]@{ run_id = 'e114-r5'; status = 'running'; run_dir = $runDir; worktree_path = (Join-Path $runDir 'no-such-worktree') }
            if (-not $NoSupervisor) { $reg.supervisor_pid = $ProcId; if ($start) { $reg.supervisor_started_at = $start } }
            $child = [ordered]@{ child_pid = $ProcId; child_pgid = $ProcId }
            if ($start) { $child.child_started_at = $start }
            if ($ChildInTelemetry) {
                [IO.File]::WriteAllText((Join-Path $runDir 'status.json'), (([ordered]@{ status = 'running'; reviewer_telemetry = $child }) | ConvertTo-Json -Depth 4), [Text.UTF8Encoding]::new($false))
            }
            else { foreach ($k in $child.Keys) { $reg[$k] = $child[$k] } }
            $regPath = Join-Path $runDir 'registry.json'
            [IO.File]::WriteAllText($regPath, ($reg | ConvertTo-Json -Depth 4), [Text.UTF8Encoding]::new($false))
            return [pscustomobject]@{ path = $regPath; journal = (Join-Path $runDir 'process-kills.jsonl') }
        }
    }

    It 'leaves alive a process named with <Case>' -TestCases @(
        @{ Case = 'no recorded start time'; Shift = $null; Telemetry = $false; Reason = 'identity-unproven' }
        @{ Case = 'a different recorded start time'; Shift = -7; Telemetry = $false; Reason = 'identity-mismatch' }
        @{ Case = 'a different start time, as a child in the run''s telemetry only'; Shift = -7; Telemetry = $true; Reason = 'identity-mismatch' }
    ) {
        param($Case, $Shift, $Telemetry, $Reason)
        $h = Start-HarmlessProcess
        $start = $h.StartTime.ToUniversalTime()
        $recorded = if ($null -ne $Shift) { $start.AddMinutes($Shift) } else { $null }
        $entry = New-FallbackReapEntry -ProcId $h.Id -StartedAt $recorded -ChildInTelemetry:$Telemetry -NoSupervisor:$Telemetry

        Invoke-ContinuousCoReviewNavigatorInlineReap -RegistryPath $entry.path -Registry (Get-Content -LiteralPath $entry.path -Raw | ConvertFrom-Json) -Reason 'crashed'
        Start-Sleep -Milliseconds 1500

        Test-ProcessAlive -ProcId $h.Id -StartedAt $start | Should -BeTrue -Because "the fallback reaper must not kill a process it cannot prove is the run's own ($Case)"
        $records = @(Read-JournalLines -Path $entry.journal)
        @($records | Where-Object { $_.event -eq 'process-spared' -and [int]$_.pid -eq $h.Id -and $_.reason -eq $Reason }).Count | Should -BeGreaterThan 0 -Because 'a spared process is journaled with the reason'
        [string](Get-Content -LiteralPath $entry.path -Raw | ConvertFrom-Json).status | Should -Be 'crashed' -Because 'the entry is still marked terminal'
    }

    It 'still kills the run''s own process when its recorded start time matches, <Where> (control)' -TestCases @(
        @{ Where = 'as supervisor and child'; Telemetry = $false }
        @{ Where = 'as a child in the run''s telemetry only'; Telemetry = $true }
    ) {
        param($Where, $Telemetry)
        $h = Start-HarmlessProcess
        $entry = New-FallbackReapEntry -ProcId $h.Id -StartedAt $h.StartTime -ChildInTelemetry:$Telemetry -NoSupervisor:$Telemetry

        Invoke-ContinuousCoReviewNavigatorInlineReap -RegistryPath $entry.path -Registry (Get-Content -LiteralPath $entry.path -Raw | ConvertFrom-Json) -Reason 'crashed'

        Wait-ProcessGone -Process $h | Should -BeTrue -Because 'a proven orphan is still reaped'
        # A child is asked to close first, so it may be gone before the hard kill; either way the journal names it.
        @(Read-JournalLines -Path $entry.journal | Where-Object { $_.event -in @('process-kill', 'process-close-requested') -and [int]$_.pid -eq $h.Id }).Count | Should -BeGreaterThan 0 -Because 'a kill is journaled'
    }

    It 'kills nothing and says so when the identity check cannot be loaded, even with a matching start time' {
        # The function alone, in a folder with no agent-tasks beside it, run in its own process: nothing there can
        # prove who holds the number.
        $tokens = $null; $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/continuous-co-review-navigator.ps1'), [ref]$tokens, [ref]$errors)
        $fn = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Invoke-ContinuousCoReviewNavigatorInlineReap' }, $true)
        $fn | Should -Not -BeNullOrEmpty
        $alone = Join-Path $TestDrive 'alone/continuous-co-review'
        New-Item -ItemType Directory -Path $alone -Force | Out-Null
        [IO.File]::WriteAllText((Join-Path $alone 'fallback.ps1'), $fn.Extent.Text, [Text.UTF8Encoding]::new($false))
        [IO.File]::WriteAllText((Join-Path $alone 'run.ps1'), @'
param([string]$RegistryPath)
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'fallback.ps1')
Invoke-ContinuousCoReviewNavigatorInlineReap -RegistryPath $RegistryPath -Registry (Get-Content -LiteralPath $RegistryPath -Raw | ConvertFrom-Json) -Reason 'crashed'
'@, [Text.UTF8Encoding]::new($false))
        $h = Start-HarmlessProcess
        $start = $h.StartTime.ToUniversalTime()
        $entry = New-FallbackReapEntry -ProcId $h.Id -StartedAt $start

        & $script:Pwsh -NoProfile -NonInteractive -File (Join-Path $alone 'run.ps1') $entry.path 2>&1 | Out-Null
        Start-Sleep -Milliseconds 1000

        Test-ProcessAlive -ProcId $h.Id -StartedAt $start | Should -BeTrue -Because 'with no identity check there is no proof, and no proof means no kill'
        $records = @(Read-JournalLines -Path $entry.journal)
        @($records | Where-Object { $_.event -eq 'process-spared' -and [int]$_.pid -eq $h.Id -and $_.reason -eq 'identity-check-unavailable' }).Count | Should -BeGreaterThan 0 -Because 'a skipped reap is visible'
        [string](Get-Content -LiteralPath $entry.path -Raw | ConvertFrom-Json).status | Should -Be 'crashed'
    }
}

Describe 'E114 source guard: no kill path asks taskkill for a whole tree' {
    It 'process-tree.ps1 never passes /T to taskkill' {
        $source = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'scripts/internal/agent-tasks/process-tree.ps1') -Raw
        $source | Should -Not -Match '(?im)^[^#\r\n]*taskkill[^\r\n#]*\s/T\b' -Because 'taskkill /T builds its own tree, and nothing proves it checks creation times'
    }
}

Describe 'E114 kill-site guard: every place that can end a process is on the reviewed list' {
    BeforeAll {
        # What counts as a kill site, in code (comments are blanked first). In order: the cmdlets, with Stop-Process's
        # aliases spps and kill; the native commands; killpg and kill(2), also through P/Invoke; the .NET methods and
        # WMI/CIM Terminate; the Win32 calls; the cgroup file; and any lookup or call of a program named kill.
        $script:KillPattern = '(?i)' + (@(
                '\bStop-Process\b', '\bspps\b', '\bStop-Job\b', '\btaskkill\b', '\btskill\b', '\bpkill\b', '\bkillall\b', '\bwmic\b'
                '\bkillpg\b', '\bkill\('
                '\.\s*(Kill|Terminate|CloseMainWindow)\s*\(', 'Terminate(Process|JobObject)\b'
                '-(Method)?Name\s+[''"]?Terminate\b', 'cgroup\.kill\b'
                '-Name\s+[''"]?kill\b', '[''"]kill[''"]', '/kill\b', '(^|[;|&{(=])\s*kill\s+\S', '&\s*\$\w*kill\w*'
            ) -join '|')

        function script:Get-KillSites {
            # The code lines of one file that match, with comments blanked by the PowerShell tokenizer for .ps1/.psm1.
            param([Parameter(Mandatory)][AllowEmptyString()][string]$Text, [bool]$IsPowerShell = $true)
            $code = $Text
            if ($IsPowerShell) {
                $tokens = $null; $errors = $null
                $null = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$tokens, [ref]$errors)
                $chars = $Text.ToCharArray()
                foreach ($t in $tokens) {
                    if ($t.Kind -ne [System.Management.Automation.Language.TokenKind]::Comment) { continue }
                    for ($i = $t.Extent.StartOffset; $i -lt $t.Extent.EndOffset; $i++) { if ($chars[$i] -ne "`n" -and $chars[$i] -ne "`r") { $chars[$i] = ' ' } }
                }
                $code = [string]::new($chars)
            }
            $n = 0
            foreach ($line in ($code -split "`r?`n")) {
                $n++
                if ($line -match $script:KillPattern) { [pscustomobject]@{ line = $n; text = $line.Trim() } }
            }
        }

        # The reviewed list: file, the exact code line (comments removed), how many times it occurs, and why it cannot
        # reach a process Specrew did not start. "Held object" = .NET's Process object for a process this same function
        # started and still holds: the handle keeps the number from being reused, and Kill($true) walks the children
        # with .NET's own start-time rule (Process.IsParentOf).
        $held = 'held object: the function started this process and still holds it'
        $tree = 'scripts/internal/agent-tasks/process-tree.ps1'
        $ccr = 'scripts/internal/continuous-co-review/'
        $killLookup = '$killBin = Get-Command -Name ''kill'' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1'
        $script:Reviewed = @(
            @{ file = $tree; count = 1; text = 'if ($IsWindows) { try { & taskkill /PID $ProcessId 2>&1 | Out-Null } catch { $null = $_ } }'; why = 'a close request for one process, inside Stop-SpecrewVerifiedProcess after its start time matched and while its handle is open; no /T, no /F' }
            @{ file = $tree; count = 3; text = $killLookup; why = 'finds the kill program; the calls below are the kill sites' }
            @{ file = $tree; count = 1; text = 'if ($killBin) { try { & $killBin.Source -TERM $ProcessId 2>$null } catch { $null = $_ } }'; why = 'a close request for one process, inside Stop-SpecrewVerifiedProcess after its start time matched' }
            @{ file = $tree; count = 1; text = '$p.Kill()'; why = 'THE kill: Stop-SpecrewVerifiedProcess ends the handle whose start time it has just compared' }
            @{ file = $tree; count = 1; text = 'public static extern bool TerminateJobObject(IntPtr hJob, uint uExitCode);'; why = 'the declaration' }
            @{ file = $tree; count = 1; text = 'try { $terminated = [bool][SpecrewJobNative]::TerminateJobObject($Containment.job_handle, 137) } catch { $terminated = $false }'; why = 'the job holds only the child we assigned to it and that child''s own children' }
            @{ file = $tree; count = 1; text = 'try { & $killBin.Source "-$signal" -- "-$group" 2>$null } catch { $null = $_ }'; why = 'the group signal of Stop-SpecrewProcessGroup: TERM after the group was proven by its living leader, or by the run that started it; KILL only right after a look that still shows a process of the look before' }
            @{ file = $tree; count = 1; text = '& $SendSignal $ProcessGroupId ''KILL'''; why = 'Stop-SpecrewProcessGroup: right after a look that succeeded and still shows a process of the look before' }
            @{ file = $tree; count = 1; text = 'try { & $killBin.Source -KILL -- "-$pgid" 2>$null } catch { $null = $_ }'; why = 'the straggler sweep at the end of the run: the leader is proven, or the run that started it has just seen it end; never after a stop that already dealt with the group' }
            @{ file = 'scripts/init/_utilities.ps1'; count = 1; text = '$process.Kill($true)'; why = $held }
            @{ file = ($ccr + 'hook-health-receipt.ps1'); count = 2; text = 'try { $proc.Kill($true) } catch { $null = $_ }'; why = $held }
            @{ file = ($ccr + 'review-linux-runtime-port.ps1'); count = 1; text = 'foreach ($name in @(''cgroup.procs'', ''cgroup.events'', ''cgroup.kill'')) {'; why = 'checks that the control files exist; writes nothing' }
            @{ file = ($ccr + 'review-linux-runtime-port.ps1'); count = 1; text = '$kill = Get-Command -Name kill -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1'; why = 'finds the kill program' }
            @{ file = ($ccr + 'review-linux-runtime-port.ps1'); count = 1; text = 'try { & $kill.Source -TERM $processId 2>$null } catch { $null = $_ }'; why = 'a close request to a member listed by the review''s own cgroup a moment before; nothing joins that cgroup but the reviewer and its children' }
            @{ file = ($ccr + 'review-linux-runtime-port.ps1'); count = 1; text = 'try { [IO.File]::WriteAllText((Join-Path ([string]$Descriptor.path) ''cgroup.kill''), ''1'', [Text.UTF8Encoding]::new($false)) } catch { $null = $_ }'; why = 'the kernel ends the members of the review''s own cgroup; no process number is involved' }
            @{ file = ($ccr + 'review-linux-runtime-port.ps1'); count = 1; text = 'try { if (-not $probe.HasExited) { $probe.Kill($true); [void]$probe.WaitForExit(5000) } } catch { $null = $_ }'; why = $held }
            @{ file = ($ccr + 'review-macos-runtime-port.ps1'); count = 1; text = 'public static extern int killpg(int pgrp, int sig);'; why = 'the declaration' }
            @{ file = ($ccr + 'review-macos-runtime-port.ps1'); count = 1; text = '$send = { param($group, $signal) try { $null = [SpecrewReviewMacSignalNative]::killpg($group, $(if ($signal -eq ''KILL'') { 9 } else { 15 })) } catch { $null = $_ } }'; why = 'the group signal of Stop-SpecrewProcessGroup: a group in which a process this run saw while its host led the group is still running with its start time (E194), or one whose living leader matched the record; KILL only while the group is provably the same one' }
            @{ file = ($ccr + 'review-macos-runtime-port.ps1'); count = 1; text = 'try { if (-not $process.HasExited) { $process.Kill($true); [void]$process.WaitForExit(5000) } } catch { $null = $_ }'; why = $held }
            @{ file = ($ccr + 'review-posix-process-host.ps1'); count = 1; text = 'try { $reviewer.Kill($true) } catch { $null = $_ }'; why = $held }
            @{ file = ($ccr + 'review-posix-process-host.ps1'); count = 1; text = 'public static extern int kill(int pid, int sig);'; why = 'the declaration' }
            @{ file = ($ccr + 'review-posix-process-host.ps1'); count = 1; text = '$null = [SpecrewReviewPosixSessionNative]::kill(-$PID, 15)'; why = 'E194: the host asks its own group to end while it still leads it; no other group can have its number while it lives' }
            @{ file = ($ccr + 'review-target-port.ps1'); count = 1; text = 'try { $process.Kill($true) } catch { }'; why = $held }
            @{ file = ($ccr + 'test-evidence-recorder.ps1'); count = 1; text = 'try { $proc.Kill($true) } catch { $null = $_ }'; why = $held }
            @{ file = ($ccr + 'worktree-reviewer.ps1'); count = 1; text = 'try { $proc.Kill($true) } catch { $null = $_ }'; why = $held }
            @{ file = ($ccr + 'worktree-reviewer.ps1'); count = 1; text = 'if (-not $proc.WaitForExit(5000)) { $timedOut = $true; try { $proc.Kill($true) } catch { $null = $_ }; [void]$proc.WaitForExit() }'; why = $held }
            @{ file = 'scripts/internal/specrew-hook-dispatcher.ps1'; count = 1; text = 'try { $proc.Kill($true) } catch { $null = $_ }'; why = $held }
            @{ file = 'extensions/specrew-speckit/scripts/specrew-hook-dispatcher.ps1'; count = 1; text = 'try { $proc.Kill($true) } catch { $null = $_ }'; why = $held }
            @{ file = 'scripts/internal/specrew-hook-health.ps1'; count = 1; text = 'try { $process.Kill($true) } catch { $null = $_ }'; why = $held }
            @{ file = 'scripts/internal/version-check.ps1'; count = 1; text = 'Stop-Job -Job $job -ErrorAction SilentlyContinue | Out-Null'; why = 'PowerShell ends the job object this function started and holds' }
        )
    }

    It 'sees every shape of kill, and not a comment (the scanner''s own check)' {
        foreach ($shape in @(
                'Stop-Process -Id $x -Force', 'spps $x', 'taskkill /PID $x', '& pkill -P $x', 'kill $x', '$x | kill -Force', 'if ($y) { kill $x }', '& kill -9 $x', '$k = Get-Command kill; & $killer $x'
                '$p.Kill()', '$p.Kill($true)', '$p . Kill ($true)', '$p.CloseMainWindow()', '[N]::TerminateProcess($h, 1)', '& /bin/kill -9 $x', 'Start-Process -FilePath ''kill'' -ArgumentList $x'
                'Invoke-CimMethod -InputObject $c -MethodName Terminate', 'Invoke-WmiMethod -InputObject $c -Name Terminate', '$w.Terminate()', 'wmic process where processid=1 delete'
                '[N]::killpg($g, 9)', '[N]::kill($x, 9)', 'public static extern int kill(int pid, int sig);', '[N]::NtTerminateProcess($h, 1)', '[N]::TerminateJobObject($j, 1)', 'tskill $x', 'killall pwsh'
            )) {
            @(Get-KillSites -Text $shape).Count | Should -Be 1 -Because "'$shape' ends a process"
        }
        foreach ($shape in @('# Stop-Process -Id $x', '<# taskkill /T #>', '$killSwitch = $true', 'Write-Host "the kill switch is on"', 'Stop-SpecrewVerifiedProcess -ProcessId $x')) {
            @(Get-KillSites -Text $shape).Count | Should -Be 0 -Because "'$shape' ends nothing by itself"
        }
        $mixed = @(Get-KillSites -Text "`$a = 1 # kill `$x`n`$p.Kill() # why")
        $mixed.Count | Should -Be 1
        $mixed[0].line | Should -Be 2
        $mixed[0].text | Should -Be '$p.Kill()'
    }

    It 'every kill site in scripts/ and extensions/ is on the list, and every entry on the list is still there' {
        $found = [ordered]@{}
        $scanned = 0
        foreach ($top in @('scripts', 'extensions')) {
            foreach ($f in (Get-ChildItem -LiteralPath (Join-Path $script:RepoRoot $top) -Recurse -File -Force)) {
                # Documentation describes kills; everything else could run one.
                if ($f.Extension -in @('.md', '.gitkeep')) { continue }
                $scanned++
                $rel = [IO.Path]::GetRelativePath($script:RepoRoot, $f.FullName).Replace('\', '/')
                foreach ($site in @(Get-KillSites -Text ([IO.File]::ReadAllText($f.FullName)) -IsPowerShell ($f.Extension -in @('.ps1', '.psm1', '.psd1')))) {
                    $key = $rel + ' :: ' + $site.text
                    if (-not $found.Contains($key)) { $found[$key] = [System.Collections.Generic.List[int]]::new() }
                    $found[$key].Add([int]$site.line)
                }
            }
        }
        $scanned | Should -BeGreaterThan 200 -Because 'a scan that reads nothing proves nothing'
        $listed = @{}
        foreach ($r in $script:Reviewed) {
            [string]::IsNullOrWhiteSpace([string]$r.why) | Should -BeFalse -Because "the entry for $($r.file) needs its reason"
            $listed[($r.file + ' :: ' + $r.text)] = [int]$r.count
        }
        $problems = [System.Collections.Generic.List[string]]::new()
        foreach ($key in $found.Keys) {
            $lines = $found[$key] -join ','
            if (-not $listed.ContainsKey($key)) { $problems.Add("NOT REVIEWED (line $lines): $key") }
            elseif ($listed[$key] -ne $found[$key].Count) { $problems.Add("COUNT $($found[$key].Count), the list says $($listed[$key]) (line $lines): $key") }
        }
        foreach ($key in $listed.Keys) { if (-not $found.Contains($key)) { $problems.Add("STALE ENTRY, no longer in the code: $key") } }
        ($problems -join "`n") | Should -BeNullOrEmpty -Because 'a place that can end a process must prove whose process it is (Stop-SpecrewVerifiedProcess) or hold the process it started; add it here with the reason only after that check'
    }

    Context 'in tests/ (E120)' {
        BeforeAll {
            function script:Get-UnprovenTestKills {
                # The kill sites of one test file, without `$x.Kill(...)` on a process object the file did not look up by
                # number: .NET ends the process that object was opened for, never a later holder of its number.
                param([Parameter(Mandatory)][AllowEmptyString()][string]$Text, [bool]$IsPowerShell = $true)
                $heldLines = [System.Collections.Generic.HashSet[int]]::new()
                if ($IsPowerShell) {
                    $tokens = $null; $errors = $null
                    $ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$tokens, [ref]$errors)
                    $lookedUp = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Right.Extent.Text -match '\bGet-Process\b|\bgps\b|GetProcess(es|ById)' }, $true) | ForEach-Object { $_.Left.Extent.Text })
                    foreach ($call in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and $n.Member.Extent.Text -eq 'Kill' }, $true)) {
                        $target = $call.Expression
                        $isObject = $target -is [System.Management.Automation.Language.VariableExpressionAst] -or ($target -is [System.Management.Automation.Language.MemberExpressionAst] -and $target -isnot [System.Management.Automation.Language.InvokeMemberExpressionAst] -and -not $target.Static)
                        if ($isObject -and $target.Extent.Text -notin $lookedUp) { $null = $heldLines.Add($call.Extent.StartLineNumber) }
                    }
                }
                foreach ($site in @(Get-KillSites -Text $Text -IsPowerShell $IsPowerShell)) {
                    $rest = [regex]::Replace($site.text, '(?i)\.\s*Kill\s*\(', '(')
                    if ($heldLines.Contains([int]$site.line) -and $rest -notmatch $script:KillPattern) { continue }
                    $site
                }
            }

            $unit = 'tests/continuous-co-review/unit/'
            $script:ReviewedInTests = @(
                @{ file = ($unit + 'human-gated-status-notes.tests.ps1'); count = 1; text = 'finally { try { Stop-Process -Id $sleeper.Id -Force -ErrorAction SilentlyContinue } catch { } ; Remove-Item -LiteralPath $running -Recurse -Force -ErrorAction SilentlyContinue }'; why = 'the test started $sleeper and still holds its object' }
                @{ file = ($unit + 'lineage-lease.Tests.ps1'); count = 1; text = 'if (-not $owner.WaitForExit(10000)) { Stop-Process -Id $owner.Id -Force -ErrorAction SilentlyContinue }'; why = 'the test started $owner, holds its object, and has just seen it running' }
                @{ file = ($unit + 'review-windows-runtime.Tests.ps1'); count = 1; text = 'if (-not $process.HasExited) { Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue }'; why = 'the test started $process, holds its object, and has just seen it running' }
                @{ file = 'tests/integration/conformance-detection.tests.ps1'; count = 1; text = '$jobs | Stop-Job -ErrorAction SilentlyContinue'; why = 'PowerShell ends the job objects this test started and holds' }
                @{ file = ($unit + 'co-review-service.Tests.ps1'); count = 1; text = 'foreach ($a in @(''-NoProfile'', ''-NonInteractive'', ''-Command'', ("Start-Sleep -Milliseconds 1500; Stop-Process -Id {0} -Force -ErrorAction SilentlyContinue" -f $script:LateFixtureProcess.Id))) { [void]$killer.ArgumentList.Add($a) }'; why = 'the test started $script:LateFixtureProcess and holds its object, so the number stays its own until the late killer has run' }
                @{ file = 'tests/integration/stopblock-deployed-binding.tests.ps1'; count = 1; text = '$pKill = Start-Process -FilePath ''pwsh'' `'; why = 'a variable name, not a kill: the run with the hook kill switch on' }
                @{ file = 'tests/integration/stopblock-deployed-binding.tests.ps1'; count = 1; text = 'Assert-True ($pKill.ExitCode -eq 0) ''codex dispatcher kill-switch exits 0'''; why = 'the same variable' }
                @{ file = 'tests/support/fake-process-groups.ps1'; count = 1; text = '$global:World.signals.Add([pscustomobject]@{ signal = $(if ($Signal -eq 9) { ''KILL'' } else { ''TERM'' }); reached = @($reached | ForEach-Object { $_.name }) })'; why = 'a table that the test owns (E116): nothing here reaches a real process' }
                @{ file = 'tests/support/fake-process-groups.ps1'; count = 1; text = '$seen | Add-Member -MemberType ScriptMethod -Name Kill -Value { $null = $global:World.table.Remove($this.fake) }'; why = 'a table that the test owns (E116): nothing here reaches a real process' }
                @{ file = 'tests/support/fake-process-groups.ps1'; count = 1; text = 'if ($Name -eq ''kill'') { return [pscustomobject]@{ Source = ''Invoke-FakeKillProgram'' } }'; why = 'a table that the test owns (E116): nothing here reaches a real process' }
                @{ file = 'tests/support/fake-process-groups.ps1'; count = 1; text = 'public static int killpg(int pgrp, int sig) { return Handler(pgrp, sig); }'; why = 'a table that the test owns (E116): nothing here reaches a real process' }
                @{ file = ($unit + 'review-posix-runtime.Tests.ps1'); count = 1; text = '$message | Should -Not -Match ''(?i)\bkill\b|Stop-Process'' -Because ''no command is offered that was not tested on a Mac'''; why = 'a text the message must not contain' }
                @{ file = ($unit + 'review-posix-runtime.Tests.ps1'); count = 1; text = '$r.sent | Should -Be ''KILL'''; why = 'what the test expects to read' }
                @{ file = 'tests/real-host/terminal.py'; count = 1; text = '_winapi.TerminateProcess(self._handle, 1)'; why = 'the driver opened this handle when it started the host, and holds it to the end; its job object, in job.py, ends the rest' }
                @{ file = 'tests/real-host/test_driver.py'; count = 1; text = 'end_it = terminal._winapi.TerminateProcess'; why = 'the call above, wrapped by a test: it ends the shell that the test started, through the handle the driver holds' }
                @{ file = 'tests/real-host/test_driver.py'; count = 1; text = 'with mock.patch.object(terminal._winapi, "TerminateProcess", ending):'; why = 'the same wrapped call' }
                @{ file = 'tests/real-host/job.py'; count = 1; text = 'end_job = declare("TerminateJobObject", B, H, wintypes.UINT)'; why = 'it ends a job by the handle of the job the driver created: only programs that the driver put in it, and what they started' }
            )
        }

        It 'sees a kill by number, however it is written, and accepts a kill on a held object (the scanner''s own check)' {
            foreach ($shape in @(
                    'Stop-Process -Id $x -Force', '$p = Get-Process -Id $n; $p.Kill()', '(Get-Process -Id $n).Kill()', '[Diagnostics.Process]::GetProcessById($n).Kill($true)'
                    '$p = [Diagnostics.Process]::GetProcessById($n); $p.Kill($true)', '$s = ''$p.Kill()''', '$p.Kill(); Stop-Process -Id $x'
                )) {
                @(Get-UnprovenTestKills -Text $shape).Count | Should -Be 1 -Because "'$shape' can end a process by its number"
            }
            foreach ($shape in @('$p = Start-Process pwsh -PassThru; $p.Kill($true)', 'if (-not $Run.Process.WaitForExit(9)) { $Run.Process.Kill($true) }', 'Stop-OwnedProcess -RecordPath $f')) {
                @(Get-UnprovenTestKills -Text $shape).Count | Should -Be 0 -Because "'$shape' can only end the process it holds or can prove"
            }
        }

        It 'every kill by number in tests/ is on the list, and every entry on the list is still there' {
            $found = @{}; $scanned = 0
            foreach ($f in (Get-ChildItem -LiteralPath (Join-Path $script:RepoRoot 'tests') -Recurse -File -Force)) {
                if ($f.Extension -notin @('.ps1', '.psm1', '.psd1', '.sh', '.cmd', '.js', '.mjs', '.py')) { continue }
                $scanned++
                # This suite names every shape of kill as text; its own processes are held by object (Start-HarmlessProcess).
                if ($f.FullName -eq $PSCommandPath) { continue }
                $rel = [IO.Path]::GetRelativePath($script:RepoRoot, $f.FullName).Replace('\', '/')
                foreach ($site in @(Get-UnprovenTestKills -Text ([IO.File]::ReadAllText($f.FullName)) -IsPowerShell ($f.Extension -in @('.ps1', '.psm1', '.psd1')))) {
                    $key = $rel + ' :: ' + $site.text
                    if (-not $found.ContainsKey($key)) { $found[$key] = [System.Collections.Generic.List[int]]::new() }
                    $found[$key].Add([int]$site.line)
                }
            }
            $scanned | Should -BeGreaterThan 400 -Because 'a scan that reads nothing proves nothing'
            $listed = @{}
            foreach ($r in $script:ReviewedInTests) { [string]::IsNullOrWhiteSpace([string]$r.why) | Should -BeFalse; $listed[($r.file + ' :: ' + $r.text)] = [int]$r.count }
            $problems = [System.Collections.Generic.List[string]]::new()
            foreach ($key in ($found.Keys | Sort-Object)) {
                $lines = $found[$key] -join ','
                if (-not $listed.ContainsKey($key)) { $problems.Add("NOT REVIEWED (line $lines): $key") }
                elseif ($listed[$key] -ne $found[$key].Count) { $problems.Add("COUNT $($found[$key].Count), the list says $($listed[$key]) (line $lines): $key") }
            }
            foreach ($key in $listed.Keys) { if (-not $found.ContainsKey($key)) { $problems.Add("STALE ENTRY, no longer in the code: $key") } }
            ($problems -join "`n") | Should -BeNullOrEmpty -Because 'by the time a test cleans up, the number can belong to a program of the developer''s: use tests/support/owned-process.ps1, or hold the process object'
        }

        It 'every suite that ends its processes through the helper also fails for a survivor' {
            $users = 0
            foreach ($f in (Get-ChildItem -LiteralPath (Join-Path $script:RepoRoot 'tests') -Recurse -File -Filter '*.ps1')) {
                if ($f.FullName -eq $PSCommandPath -or $f.Name -eq 'owned-process.ps1') { continue }
                $text = [IO.File]::ReadAllText($f.FullName)
                if ($text -notmatch '\bStop-OwnedProcess\b') { continue }
                $users++
                $reports = if ($text -match '(?m)^\s*Describe\b') { 'AfterEach \{ Assert-OwnedProcessesEnded \}' } else { '\bAssert-OwnedProcessesEnded\b' }
                $text | Should -Match $reports -Because "$($f.Name) must report a process that survived its cleanup"
            }
            $users | Should -BeGreaterThan 5 -Because 'a check that reads nothing proves nothing'
        }
    }
}

# E116 (feature 207): who may signal a group whose leader is gone is decided by the caller, never by a record.
Describe 'E116 caller guard: every caller of the shared stop and close is listed as "started it" or "works from a record"' {
    BeforeAll {
        # started: this run started the process and has just seen it end; it passes -StartedByThisRun.
        # record:  the numbers come from a file; it must not pass the switch.
        # windows: the job object decides there; the group path is never taken, and the switch has no meaning.
        $script:StopCallers = @{
            'scripts/internal/agent-tasks/isolated-task-supervisor.ps1 :: Stop-SpecrewProcessContainment'               = 'started 1'
            'scripts/internal/agent-tasks/isolated-task-supervisor.ps1 :: Close-SpecrewProcessContainment'              = 'started 1'
            'scripts/internal/continuous-co-review/worktree-reviewer.ps1 :: Stop-SpecrewProcessContainment'             = 'started 1'
            'scripts/internal/continuous-co-review/worktree-reviewer.ps1 :: Close-SpecrewProcessContainment'            = 'started 1'
            'scripts/internal/agent-tasks/isolated-task-launcher.ps1 :: Stop-SpecrewProcessContainment'                 = 'record 1'
            'scripts/internal/continuous-co-review/continuous-co-review-navigator.ps1 :: Stop-SpecrewProcessContainment' = 'record 1'
            'scripts/internal/continuous-co-review/review-windows-runtime-port.ps1 :: Stop-SpecrewProcessContainment'   = 'windows 1'
            'scripts/internal/continuous-co-review/review-windows-runtime-port.ps1 :: Close-SpecrewProcessContainment'  = 'windows 1'
        }

        function script:Get-StopCallers {
            # Each mention of the two functions in one file's code: a call (with or without the switch), or the function
            # taken as a value or by its name, which a later call through a variable would hide.
            param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
            $tokens = $null; $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$tokens, [ref]$errors)
            $pattern = '^(function:)?(Stop|Close)-SpecrewProcessContainment$'
            $nodes = $ast.FindAll({ param($n) ($n -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $n.Value -match $pattern) -or
                    ($n -is [System.Management.Automation.Language.VariableExpressionAst] -and $n.VariablePath.UserPath -match $pattern) }, $true)
            foreach ($node in $nodes) {
                $name = if ($node -is [System.Management.Automation.Language.VariableExpressionAst]) { $node.VariablePath.UserPath } else { $node.Value }
                $call = $node.Parent -is [System.Management.Automation.Language.CommandAst] -and $node.Parent.CommandElements[0] -eq $node
                $switch = $call -and @($node.Parent.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] -and 'StartedByThisRun'.StartsWith($_.ParameterName, [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0
                $splat = $call -and @($node.Parent.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.VariableExpressionAst] -and $_.Splatted }).Count -gt 0
                [pscustomobject]@{ name = ($name -replace '^function:', ''); line = $node.Extent.StartLineNumber; call = $call; switch = $switch; splat = $splat }
            }
        }

        function script:Get-StopCallerProblems {
            # -Files: path -> text. One line for each caller that is not listed, no longer there, or treated as the other kind.
            param([Parameter(Mandatory)][System.Collections.IDictionary]$Files)
            $seen = @{}
            foreach ($path in $Files.Keys) {
                foreach ($c in @(Get-StopCallers -Text $Files[$path])) {
                    $key = $path + ' :: ' + $c.name
                    $seen[$key] = 1 + [int]$seen[$key]
                    $kind = if ($script:StopCallers.ContainsKey($key)) { ($script:StopCallers[$key] -split ' ')[0] } else { '' }
                    $at = '{0} (line {1})' -f $key, $c.line
                    if (-not $kind) { "NOT LISTED: $at" }
                    elseif ($kind -ne 'windows' -and -not $c.call) { "HIDDEN CALL, the function is passed on as a value: $at" }
                    elseif ($c.splat) { "HIDDEN SWITCH, the call takes its parameters from a variable: $at" }
                    elseif ($kind -eq 'started' -and -not $c.switch) { "STARTED IT, BUT DOES NOT SAY SO: $at" }
                    elseif ($kind -eq 'record' -and $c.switch) { "WORKS FROM A RECORD, BUT CLAIMS IT STARTED IT: $at" }
                }
            }
            foreach ($key in $script:StopCallers.Keys) {
                $expected = [int](($script:StopCallers[$key] -split ' ')[1])
                if ([int]$seen[$key] -ne $expected) { "COUNT $([int]$seen[$key]), the list says ${expected}: $key" }
            }
        }

        $script:CallerFiles = [ordered]@{}
        foreach ($top in @('scripts', 'extensions')) {
            foreach ($f in (Get-ChildItem -LiteralPath (Join-Path $script:RepoRoot $top) -Recurse -File -Force -Include '*.ps1', '*.psm1')) {
                $rel = [IO.Path]::GetRelativePath($script:RepoRoot, $f.FullName).Replace('\', '/')
                if ($rel -eq 'scripts/internal/agent-tasks/process-tree.ps1') { continue }   # where the two are defined
                $script:CallerFiles[$rel] = [IO.File]::ReadAllText($f.FullName)
            }
        }
    }

    It 'every caller is on the list, and says what the list says' {
        $script:CallerFiles.Count | Should -BeGreaterThan 100 -Because 'a scan that reads nothing proves nothing'
        (@(Get-StopCallerProblems -Files $script:CallerFiles) -join "`n") | Should -BeNullOrEmpty -Because 'a caller that works from a stored record must never signal a group whose leader is gone; one that started the process itself must say so with -StartedByThisRun'
    }

    It 'notices <Case> (the guard''s own check)' -TestCases @(
        @{ Case = 'a new caller'; Code = 'Stop-SpecrewProcessContainment -Containment $c'; Says = 'NOT LISTED' }
        @{ Case = 'a new caller that says it started it'; Code = 'Close-SpecrewProcessContainment -Containment $c -StartedByThisRun'; Says = 'NOT LISTED' }
        @{ Case = 'the function passed on as a value'; Code = '$s = ${function:Stop-SpecrewProcessContainment}'; Says = 'NOT LISTED' }
        @{ Case = 'the function called by a name in quotes'; Code = '& ''Stop-SpecrewProcessContainment'' -Containment $c'; Says = 'NOT LISTED' }
    ) {
        param($Case, $Code, $Says)
        $copy = [ordered]@{}; foreach ($k in $script:CallerFiles.Keys) { $copy[$k] = $script:CallerFiles[$k] }
        $copy['scripts/internal/new-caller.ps1'] = $Code
        @(Get-StopCallerProblems -Files $copy | Where-Object { $_ -like "${Says}: scripts/internal/new-caller.ps1*" }).Count | Should -Be 1
    }

    It 'notices a clean-up from a record that claims the process as its own (the guard''s own check)' {
        $copy = [ordered]@{}; foreach ($k in $script:CallerFiles.Keys) { $copy[$k] = $script:CallerFiles[$k] }
        $reaper = 'scripts/internal/agent-tasks/isolated-task-launcher.ps1'
        $changed = $copy[$reaper].Replace('Stop-SpecrewProcessContainment -Containment $desc', 'Stop-SpecrewProcessContainment -StartedByThisRun -Containment $desc')
        $changed | Should -Not -Be $copy[$reaper]
        $copy[$reaper] = $changed
        @(Get-StopCallerProblems -Files $copy | Where-Object { $_ -like 'WORKS FROM A RECORD*isolated-task-launcher.ps1*' }).Count | Should -Be 1
    }
}

Describe 'E120: a test ends only its own process, and fails when that process survives' {
    BeforeAll { . (Join-Path $script:RepoRoot 'tests/support/owned-process.ps1') }

    It 'ends the process that a started script recorded' {
        $file = Join-Path $TestDrive 'it''s-recorded.txt'
        $h = Start-Process -FilePath $script:Pwsh -PassThru -ArgumentList @('-NoProfile', '-NonInteractive', '-EncodedCommand', [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes((Get-OwnedProcessRecorder -Path $file) + '; Start-Sleep -Seconds 120')))
        $script:Started.Add($h)
        $deadline = [DateTime]::UtcNow.AddSeconds(30)
        while (-not (Test-Path -LiteralPath $file) -and [DateTime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 100 }
        $owned = Read-OwnedProcess -Path $file
        $owned.pid | Should -Be $h.Id
        Test-OwnedProcessAlive -Owned $owned | Should -BeTrue

        Stop-OwnedProcess -RecordPath $file

        $h.WaitForExit(5000) | Should -BeTrue
        Test-OwnedProcessAlive -Owned $owned | Should -BeFalse
        { Assert-OwnedProcessesEnded } | Should -Not -Throw
    }

    It 'leaves a stranger under the same number alone, and reads our process as gone' {
        $h = Start-HarmlessProcess
        $ours = ConvertTo-OwnedProcess -Id $h.Id -StartedAt $h.StartTime.AddMinutes(-5)
        Test-OwnedProcessAlive -Owned $ours | Should -BeFalse

        Stop-OwnedProcess -Owned $ours

        $h.WaitForExit(1000) | Should -BeFalse -Because 'the number belongs to another process now'
        { Assert-OwnedProcessesEnded } | Should -Not -Throw
    }

    It 'fails the test when the verified kill does nothing, and only once' {
        $h = Start-HarmlessProcess
        Mock -CommandName Stop-SpecrewVerifiedProcess -MockWith { }

        { Stop-OwnedProcess -Owned (ConvertTo-OwnedProcess -Process $h) } | Should -Not -Throw -Because 'a throw in a finally block would hide the test''s own failure'

        { Assert-OwnedProcessesEnded } | Should -Throw -ExpectedMessage "*process $($h.Id), started *is still running*"
        { Assert-OwnedProcessesEnded } | Should -Not -Throw
    }

    It 'fails the test when the record cannot be read, and ignores one that was never written' {
        $file = Join-Path $TestDrive 'broken.txt'
        [IO.File]::WriteAllText($file, '1234')
        Stop-OwnedProcess -RecordPath $file
        { Assert-OwnedProcessesEnded } | Should -Throw -ExpectedMessage '*holds no process record*'
        Stop-OwnedProcess -RecordPath (Join-Path $TestDrive 'never-written.txt')
        { Assert-OwnedProcessesEnded } | Should -Not -Throw
    }
}
