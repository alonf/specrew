$ErrorActionPreference = 'Stop'

# Trace: FR-026, FR-030, FR-025.
# Detached navigator launches must fail loud. If the host cannot spawn the child
# reviewer process, the pending registry must record a failed run with a reason
# instead of leaving no artifact for the gate/reaper/human to inspect.
Describe 'Continuous co-review service detached launch failure evidence' {
    BeforeAll {
        $script:RepoRoot = (Resolve-Path "$PSScriptRoot/../../..").Path
        $env:SPECREW_MODULE_PATH = $script:RepoRoot
        Import-Module (Join-Path $script:RepoRoot 'Specrew.psd1') -Force
        . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/co-review-service.ps1')
    }

    BeforeEach {
        # These are retained legacy-service characterizations. Select that authority explicitly;
        # campaign-mode production correctly suppresses this service before it can spawn.
        Mock -CommandName Get-ContinuousCoReviewAuthorityDecision -MockWith {
            [pscustomobject]@{
                mode = 'legacy'; valid = $true; legacy_promotion_enabled = $true
                campaign_authority_enabled = $false; reason = 'authority-mode-legacy'
            }
        }
    }

    It 'persists a failed pending registry entry when the detached spawn throws' {
        $repo = Join-Path $TestDrive 'spawn-fails'
        New-Item -ItemType Directory -Path $repo -Force | Out-Null

        # The detached spawn is Win32_Process.Create (Invoke-CimMethod) on Windows, Start-Process on Unix (Issue-1
        # root fix: zero handle inheritance so the review can't hold the host's stdout pipe). Mock the one in use.
        if ($IsWindows) { Mock -CommandName Invoke-CimMethod -MockWith { throw 'fixture spawn failure' } }
        else { Mock -CommandName Start-Process -MockWith { throw 'fixture spawn failure' } }

        {
            Start-ContinuousCoReviewServiceRun `
                -RepoRoot $repo `
                -RunId 'spawnfail1' `
                -TreeId '0123456789abcdef0123456789abcdef01234567' `
                -Detached
        } | Should -Throw

        $registryPath = Join-Path $repo '.specrew/review/pending/spawnfail1.json'
        Test-Path -LiteralPath $registryPath -PathType Leaf | Should -Be $true
        $registry = Get-Content -LiteralPath $registryPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $registry.status | Should -Be 'failed'
        $registry.failure_reason | Should -Match 'detached-spawn-failed'
    }
}

# T019 step 6 piece 2b: the reviewer spawn is gated by an ATOMIC per-lineage lease acquire. A failed acquire
# (a duplicate same-generation fire, or a newer tree queued behind a live owner) SUPPRESSES the spawn - no
# reviewer starts, so it consumes neither provider spend nor a review round.
Describe 'Continuous co-review service lease-gated spawn (T019 step 6 piece 2b)' {
    BeforeAll {
        $script:RepoRoot = (Resolve-Path "$PSScriptRoot/../../..").Path
        $env:SPECREW_MODULE_PATH = $script:RepoRoot
        . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/co-review-lineage-lease.ps1')
        . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/review-identity-contracts.ps1')
        . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/co-review-service.ps1')
    }

    BeforeEach {
        Mock -CommandName Get-ContinuousCoReviewAuthorityDecision -MockWith {
            [pscustomobject]@{
                mode = 'legacy'; valid = $true; legacy_promotion_enabled = $true
                campaign_authority_enabled = $false; reason = 'authority-mode-legacy'
            }
        }
    }

    It 'a duplicate same-generation fire is SUPPRESSED before spawn: no reviewer spawns, no pending registry' {
        $repo = Join-Path $TestDrive 'lease-suppress'
        New-Item -ItemType Directory -Path $repo -Force | Out-Null
        $tree = '0123456789abcdef0123456789abcdef01234567'
        $lineage = 'L-fixture'
        # An in-flight review already OWNS the lease for this lineage + generation.
        (Request-ContinuousCoReviewLineageLease -RepoRoot $repo -LineageId $lineage -Generation $tree -RunId 'incumbent').acquired | Should -BeTrue
        # Prove the spawn is NEVER reached: mock it to throw.
        if ($IsWindows) { Mock -CommandName Invoke-CimMethod -MockWith { throw 'SPAWN MUST NOT HAPPEN' } }
        else { Mock -CommandName Start-Process -MockWith { throw 'SPAWN MUST NOT HAPPEN' } }

        $result = Start-ContinuousCoReviewServiceRun -RepoRoot $repo -RunId 'dup-fire' -TreeId $tree -LineageId $lineage -Detached
        $result.status | Should -Be 'suppressed'
        $result.suppressed_reason | Should -Be 'duplicate-same-generation'
        $result.spawned | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $repo '.specrew/review/pending/dup-fire.json') | Should -BeFalse -Because 'a suppressed run never starts, so no pending registry (and no spend/round) is recorded'
    }

    It 'a first fire for a fresh lineage ACQUIRES and reaches the spawn; a spawn failure releases the lease' {
        $repo = Join-Path $TestDrive 'lease-acquire'
        New-Item -ItemType Directory -Path $repo -Force | Out-Null
        if ($IsWindows) { Mock -CommandName Invoke-CimMethod -MockWith { throw 'reached-spawn' } }
        else { Mock -CommandName Start-Process -MockWith { throw 'reached-spawn' } }
        { Start-ContinuousCoReviewServiceRun -RepoRoot $repo -RunId 'fresh' -TreeId '1111111111111111111111111111111111111111' -LineageId 'L-fresh' -Detached } | Should -Throw
        (Get-ContinuousCoReviewLineageLease -RepoRoot $repo -LineageId 'L-fresh') | Should -BeNullOrEmpty -Because 'the acquire succeeded (reached the spawn) and the lease was RELEASED on the spawn failure, so the lineage is not stuck'
    }

    It 'a FAILED lease owner-handoff STOPS the spawned supervisor, marks the registry failed, and releases the lease - never status=running with an unprotected reviewer (review finding f5, run 20260714T215545754)' {
        $repo = Join-Path $TestDrive 'lease-handoff'
        New-Item -ItemType Directory -Path $repo -Force | Out-Null
        # The mocked spawn launches a REAL harmless long-lived process so the transaction has a live target.
        if ($IsWindows) {
            Mock -CommandName Invoke-CimMethod -MockWith {
                $p = Microsoft.PowerShell.Management\Start-Process pwsh -ArgumentList @('-NoProfile', '-NonInteractive', '-Command', 'Start-Sleep -Seconds 120') -PassThru -WindowStyle Hidden
                Set-Content -LiteralPath (Join-Path $TestDrive 'lease-handoff-pid.txt') -Value $p.Id -Encoding UTF8
                [pscustomobject]@{ ReturnValue = 0; ProcessId = $p.Id }
            }
        }
        else {
            # Create the harmless process before installing the Start-Process mock. Calling even the
            # module-qualified cmdlet from inside a Pester mock re-enters the mock on Linux and overflows the
            # call stack, so the mock only returns this already-created process to the production handoff path.
            $script:HandoffFixtureProcess = Start-Process pwsh -ArgumentList @('-NoProfile', '-NonInteractive', '-Command', 'Start-Sleep -Seconds 120') -PassThru
            Set-Content -LiteralPath (Join-Path $TestDrive 'lease-handoff-pid.txt') -Value $script:HandoffFixtureProcess.Id -Encoding UTF8
            Mock -CommandName Start-Process -MockWith {
                $script:HandoffFixtureProcess
            }
        }
        # FORCE the ownership handoff to fail: the post-spawn transaction must then stop the supervisor.
        Mock -CommandName Update-ContinuousCoReviewLineageLeaseOwnerProcess -MockWith { $false }

        { Start-ContinuousCoReviewServiceRun -RepoRoot $repo -RunId 'handoff-fail' -TreeId '2222222222222222222222222222222222222222' -LineageId 'L-handoff' -Detached } |
            Should -Throw -ExpectedMessage '*lease-owner-handoff-failed*'
        # the spawned supervisor was deterministically STOPPED (no unprotected running reviewer).
        $supPid = [int](Get-Content -LiteralPath (Join-Path $TestDrive 'lease-handoff-pid.txt') -Raw).Trim()
        $alive = $null; try { $alive = Get-Process -Id $supPid -ErrorAction Stop } catch { $alive = $null }
        if ($null -ne $alive) { try { Stop-Process -Id $supPid -Force } catch { $null = $_ } }   # cleanup if the assertion is about to fail
        $alive | Should -BeNullOrEmpty -Because 'a supervisor whose lease handoff failed must not keep running unprotected'
        # the registry records the failure (never running), and the lease is released.
        $reg = Get-Content -LiteralPath (Join-Path $repo '.specrew/review/pending/handoff-fail.json') -Raw | ConvertFrom-Json
        [string]$reg.status | Should -Be 'failed'
        [string]$reg.failure_reason | Should -Match 'lease-owner-handoff-failed'
        (Get-ContinuousCoReviewLineageLease -RepoRoot $repo -LineageId 'L-handoff') | Should -BeNullOrEmpty -Because 'the lease is released so the lineage is not stuck'
    }

    It 'E114: a detached run records its supervisor''s start time, so the reaper can prove and end that supervisor later' {
        # The reaper (Stop-SpecrewIsolatedTask) kills a recorded supervisor only when the start time matches the one
        # recorded. This launcher recorded the number alone, so an overdue supervisor of a detached run was never ended.
        $repo = Join-Path $TestDrive 'e114-supervisor-start'
        New-Item -ItemType Directory -Path $repo -Force | Out-Null
        $sleeper = [System.Diagnostics.ProcessStartInfo]::new((Get-Process -Id $PID).Path)
        $sleeper.UseShellExecute = $false
        foreach ($a in @('-NoProfile', '-NonInteractive', '-Command', 'Start-Sleep -Seconds 120')) { [void]$sleeper.ArgumentList.Add($a) }
        $script:StartFixtureProcess = [System.Diagnostics.Process]::Start($sleeper)
        if ($IsWindows) {
            Mock -CommandName Invoke-CimMethod -MockWith { [pscustomobject]@{ ReturnValue = 0; ProcessId = $script:StartFixtureProcess.Id } }
        }
        else {
            Mock -CommandName Start-Process -MockWith { $script:StartFixtureProcess }
        }
        Mock -CommandName Update-ContinuousCoReviewLineageLeaseOwnerProcess -MockWith { $true }
        try {
            $run = Start-ContinuousCoReviewServiceRun -RepoRoot $repo -RunId 'e114-start' -TreeId '6666666666666666666666666666666666666666' -LineageId 'L-e114-start' -Detached
            $run.status | Should -Be 'running'
            $regPath = Join-Path $repo '.specrew/review/pending/e114-start.json'
            $reg = Get-Content -LiteralPath $regPath -Raw | ConvertFrom-Json
            [int]$reg.supervisor_pid | Should -Be $script:StartFixtureProcess.Id
            $reg.PSObject.Properties.Name | Should -Contain 'supervisor_started_at'
            [Math]::Abs((([datetime]$reg.supervisor_started_at).ToUniversalTime() - $script:StartFixtureProcess.StartTime.ToUniversalTime()).TotalMilliseconds) | Should -BeLessThan 50

            $null = Stop-SpecrewIsolatedTask -RegistryPath $regPath -Reason 'reaped'
            $script:StartFixtureProcess.WaitForExit(10000) | Should -BeTrue -Because 'the reaper ends the supervisor this run recorded'
        }
        finally {
            if (-not $script:StartFixtureProcess.HasExited) { try { $script:StartFixtureProcess.Kill() } catch { $null = $_ } }
        }
    }

    It 'E114: the stop after a failed handoff goes through the identity check and is journaled in the run' {
        $repo = Join-Path $TestDrive 'e114-handoff-journal'
        New-Item -ItemType Directory -Path $repo -Force | Out-Null
        $sleeper = [System.Diagnostics.ProcessStartInfo]::new((Get-Process -Id $PID).Path)
        $sleeper.UseShellExecute = $false
        foreach ($a in @('-NoProfile', '-NonInteractive', '-Command', 'Start-Sleep -Seconds 120')) { [void]$sleeper.ArgumentList.Add($a) }
        $script:JournalFixtureProcess = [System.Diagnostics.Process]::Start($sleeper)
        $fixtureStart = $script:JournalFixtureProcess.StartTime.ToUniversalTime()
        if ($IsWindows) {
            Mock -CommandName Invoke-CimMethod -MockWith { [pscustomobject]@{ ReturnValue = 0; ProcessId = $script:JournalFixtureProcess.Id } }
        }
        else {
            Mock -CommandName Start-Process -MockWith { $script:JournalFixtureProcess }
        }
        Mock -CommandName Update-ContinuousCoReviewLineageLeaseOwnerProcess -MockWith { $false }
        try {
            { Start-ContinuousCoReviewServiceRun -RepoRoot $repo -RunId 'e114-journal' -TreeId '7777777777777777777777777777777777777777' -LineageId 'L-e114-journal' -Detached } |
                Should -Throw -ExpectedMessage '*lease-owner-handoff-failed*'
            $script:JournalFixtureProcess.WaitForExit(10000) | Should -BeTrue
            $journal = Join-Path $repo '.specrew/review/pending/e114-journal/process-kills.jsonl'
            Test-Path -LiteralPath $journal -PathType Leaf | Should -BeTrue -Because 'every kill leaves a record'
            $kills = @(Get-Content -LiteralPath $journal | ForEach-Object { $_ | ConvertFrom-Json } | Where-Object { $_.event -eq 'process-kill' })
            $kills.Count | Should -Be 1
            [int]$kills[0].pid | Should -Be $script:JournalFixtureProcess.Id
            [Math]::Abs((([datetime]$kills[0].started_at).ToUniversalTime() - $fixtureStart).TotalMilliseconds) | Should -BeLessThan 50
        }
        finally {
            if (-not $script:JournalFixtureProcess.HasExited) { try { $script:JournalFixtureProcess.Kill() } catch { $null = $_ } }
        }
    }

    It 'T015 site 13: after a failed handoff the stop WAITS for the supervisor to exit, even when the kill takes effect late (deterministic)' {
        # B5F-051 site 13 (DRIFT-004): the stop was Stop-Process -Force with no wait, and process termination is
        # asynchronous, so the supervisor could still be listed when the transaction returned (the CI flake on the
        # case above). Here the kill is made late on purpose: the mocked stop (Stop-SpecrewVerifiedProcess since E114,
        # Stop-Process before it) starts a separate killer that
        # ends the supervisor about 1.5 s later and returns at once. A transaction that does not wait for the exit
        # returns while the supervisor is still alive.
        $repo = Join-Path $TestDrive 'lease-handoff-late'
        New-Item -ItemType Directory -Path $repo -Force | Out-Null
        $pwshPath = (Get-Process -Id $PID).Path
        $sleeper = [System.Diagnostics.ProcessStartInfo]::new($pwshPath)
        $sleeper.UseShellExecute = $false
        foreach ($a in @('-NoProfile', '-NonInteractive', '-Command', 'Start-Sleep -Seconds 120')) { [void]$sleeper.ArgumentList.Add($a) }
        $script:LateFixtureProcess = [System.Diagnostics.Process]::Start($sleeper)
        $script:LatePwsh = $pwshPath
        if ($IsWindows) {
            Mock -CommandName Invoke-CimMethod -MockWith { [pscustomobject]@{ ReturnValue = 0; ProcessId = $script:LateFixtureProcess.Id } }
        }
        else {
            Mock -CommandName Start-Process -MockWith { $script:LateFixtureProcess }
        }
        Mock -CommandName Update-ContinuousCoReviewLineageLeaseOwnerProcess -MockWith { $false }
        Mock -CommandName Stop-SpecrewVerifiedProcess -MockWith {
            $killer = [System.Diagnostics.ProcessStartInfo]::new($script:LatePwsh)
            $killer.UseShellExecute = $false
            foreach ($a in @('-NoProfile', '-NonInteractive', '-Command', ("Start-Sleep -Milliseconds 1500; Stop-Process -Id {0} -Force -ErrorAction SilentlyContinue" -f $script:LateFixtureProcess.Id))) { [void]$killer.ArgumentList.Add($a) }
            [void][System.Diagnostics.Process]::Start($killer)
        }
        try {
            { Start-ContinuousCoReviewServiceRun -RepoRoot $repo -RunId 'handoff-late' -TreeId '3333333333333333333333333333333333333333' -LineageId 'L-handoff-late' -Detached } |
                Should -Throw -ExpectedMessage '*lease-owner-handoff-failed*'
            $script:LateFixtureProcess.Refresh()
            $script:LateFixtureProcess.HasExited | Should -BeTrue -Because 'the transaction returns only after the stopped supervisor has actually exited'
        }
        finally {
            if (-not $script:LateFixtureProcess.HasExited) { try { $script:LateFixtureProcess.Kill() } catch { $null = $_ } }
        }
    }

    It 'a stop that has not taken effect is never reported as done: the throw and the registry say the reviewer was still running (203 iteration 002, round 4)' {
        # Round 4 of 203 iteration 002's review (minor): the throw said "the spawned reviewer was stopped" whatever the wait
        # found, and the registry added "(never an unprotected running reviewer)" to a reviewer it had just found running.
        $repo = Join-Path $TestDrive 'lease-handoff-still-running'
        New-Item -ItemType Directory -Path $repo -Force | Out-Null
        $pwshPath = (Get-Process -Id $PID).Path
        $sleeper = [System.Diagnostics.ProcessStartInfo]::new($pwshPath)
        $sleeper.UseShellExecute = $false
        foreach ($a in @('-NoProfile', '-NonInteractive', '-Command', 'Start-Sleep -Seconds 120')) { [void]$sleeper.ArgumentList.Add($a) }
        $script:StillRunningFixtureProcess = [System.Diagnostics.Process]::Start($sleeper)
        if ($IsWindows) {
            Mock -CommandName Invoke-CimMethod -MockWith { [pscustomobject]@{ ReturnValue = 0; ProcessId = $script:StillRunningFixtureProcess.Id } }
        }
        else {
            Mock -CommandName Start-Process -MockWith { $script:StillRunningFixtureProcess }
        }
        Mock -CommandName Update-ContinuousCoReviewLineageLeaseOwnerProcess -MockWith { $false }
        # The stop is requested and does not take effect within the wait.
        Mock -CommandName Stop-SpecrewVerifiedProcess -MockWith { }
        Mock -CommandName Wait-ContinuousCoReviewProcessExit -MockWith { $false }
        try {
            $thrown = $null
            try { Start-ContinuousCoReviewServiceRun -RepoRoot $repo -RunId 'handoff-still-running' -TreeId '4444444444444444444444444444444444444444' -LineageId 'L-handoff-still-running' -Detached }
            catch { $thrown = $_.Exception.Message }
            $thrown | Should -Match 'lease-owner-handoff-failed'
            $thrown | Should -Not -Match 'the spawned reviewer was stopped' -Because 'the wait found the reviewer still running'
            $thrown | Should -Match 'still running'
            $reg = Get-Content -LiteralPath (Join-Path $repo '.specrew/review/pending/handoff-still-running.json') -Raw | ConvertFrom-Json
            [string]$reg.status | Should -Be 'failed'
            [string]$reg.failure_reason | Should -Match 'still running'
            [string]$reg.failure_reason | Should -Not -Match 'never an unprotected running reviewer' -Because 'that claim is false for a reviewer found running'
        }
        finally {
            if (-not $script:StillRunningFixtureProcess.HasExited) { try { $script:StillRunningFixtureProcess.Kill() } catch { $null = $_ } }
        }
    }

    It 'a stop that took effect keeps both sentences: the throw says the reviewer was stopped, the registry says never an unprotected running reviewer' {
        $repo = Join-Path $TestDrive 'lease-handoff-stopped-text'
        New-Item -ItemType Directory -Path $repo -Force | Out-Null
        $pwshPath = (Get-Process -Id $PID).Path
        $sleeper = [System.Diagnostics.ProcessStartInfo]::new($pwshPath)
        $sleeper.UseShellExecute = $false
        foreach ($a in @('-NoProfile', '-NonInteractive', '-Command', 'Start-Sleep -Seconds 120')) { [void]$sleeper.ArgumentList.Add($a) }
        $script:StoppedTextFixtureProcess = [System.Diagnostics.Process]::Start($sleeper)
        if ($IsWindows) {
            Mock -CommandName Invoke-CimMethod -MockWith { [pscustomobject]@{ ReturnValue = 0; ProcessId = $script:StoppedTextFixtureProcess.Id } }
        }
        else {
            Mock -CommandName Start-Process -MockWith { $script:StoppedTextFixtureProcess }
        }
        Mock -CommandName Update-ContinuousCoReviewLineageLeaseOwnerProcess -MockWith { $false }
        try {
            $thrown = $null
            try { Start-ContinuousCoReviewServiceRun -RepoRoot $repo -RunId 'handoff-stopped-text' -TreeId '5555555555555555555555555555555555555555' -LineageId 'L-handoff-stopped-text' -Detached }
            catch { $thrown = $_.Exception.Message }
            $thrown | Should -Match 'the spawned reviewer was stopped'
            $reg = Get-Content -LiteralPath (Join-Path $repo '.specrew/review/pending/handoff-stopped-text.json') -Raw | ConvertFrom-Json
            [string]$reg.failure_reason | Should -Match 'the spawned reviewer was stopped \(never an unprotected running reviewer\)'
        }
        finally {
            if (-not $script:StoppedTextFixtureProcess.HasExited) { try { $script:StoppedTextFixtureProcess.Kill() } catch { $null = $_ } }
        }
    }
}
