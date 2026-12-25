$ErrorActionPreference = 'Stop'

Describe 'Linux cgroup and macOS process-group production runtimes (T057)' {
    BeforeAll {
        $script:RepoRoot = (Resolve-Path "$PSScriptRoot/../../..").Path
        . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/review-authority-core.ps1')
        . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/review-authority-store.ps1')
        . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/review-result-ingestor.ps1')
        . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/review-runtime-contract.ps1')
        . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/review-windows-runtime-port.ps1')
        . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/review-posix-runtime-common.ps1')
        . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/review-linux-runtime-port.ps1')
        . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/review-macos-runtime-port.ps1')
        . (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/review-runtime-factory.ps1')
        $script:PwshPath = (Get-Command pwsh -CommandType Application | Select-Object -First 1).Source

        function script:New-T057Invocation {
            param([Parameter(Mandatory)][string]$Root)
            $snapshot = Join-Path $Root 'snapshot'; $stage = Join-Path $Root 'stage'
            New-Item -ItemType Directory -Path $snapshot, $stage -Force | Out-Null
            return [pscustomobject][ordered]@{
                schema_version = '1.0'; campaign_id = 'cmp-posix'; run_id = 'run-posix'; target_digest = 'digest-posix'
                snapshot_path = $snapshot; review_scope = 'fixture'; prompt_path = (Join-Path $Root 'prompt.md')
                candidate_result_path = (Join-Path $stage 'candidate.json'); candidate_report_path = (Join-Path $stage 'candidate.md')
                deadline = '2026-07-17T00:00:00Z'
            }
        }

        function script:New-T057FixtureScripts {
            param([Parameter(Mandatory)][string]$Root)
            $sleeper = Join-Path $Root 'sleeper.ps1'; $runner = Join-Path $Root 'runner.ps1'
            [IO.File]::WriteAllText($sleeper, @'
param([string]$AlivePath)
[IO.File]::WriteAllText($AlivePath, [string]$PID)
while ($true) { [Console]::Out.WriteLine(('posix-child-' + ('x' * 256))); Start-Sleep -Milliseconds 50 }
'@, [Text.UTF8Encoding]::new($false))
            [IO.File]::WriteAllText($runner, @'
param([string]$CandidatePath, [string]$ChildPidPath, [string]$ChildAlivePath, [string]$SleeperPath, [string]$Mode)
$pwsh = (Get-Process -Id $PID).Path
$child = Start-Process -FilePath $pwsh -ArgumentList @('-NoProfile', '-File', $SleeperPath, $ChildAlivePath) -PassThru -NoNewWindow
[IO.File]::WriteAllText($ChildPidPath, [string]$child.Id)
$candidate = [ordered]@{
    schema_version = '1.0'; run_id = 'run-posix'; target_digest = 'digest-posix'
    completion = $(if ($Mode -eq 'timeout') { 'partial' } else { 'complete' })
    verdict = $(if ($Mode -eq 'timeout') { 'incomplete' } else { 'pass' })
    summary = 'posix runtime fixture'; findings = @()
}
[IO.File]::WriteAllText($CandidatePath, ($candidate | ConvertTo-Json -Compress), [Text.UTF8Encoding]::new($false))
if ($Mode -eq 'timeout') { Start-Sleep -Seconds 30 }
'@, [Text.UTF8Encoding]::new($false))
            return [pscustomobject]@{ runner = $runner; sleeper = $sleeper }
        }

        function script:New-T057Harness {
            param([Parameter(Mandatory)]$Invocation, [Parameter(Mandatory)]$Scripts, [Parameter(Mandatory)][string]$Mode, [int]$TimeoutSeconds)
            $childPid = Join-Path ([IO.Path]::GetDirectoryName($Invocation.candidate_result_path)) 'child.pid'
            $childAlive = Join-Path ([IO.Path]::GetDirectoryName($Invocation.candidate_result_path)) 'child-alive.pid'
            $spec = [pscustomobject][ordered]@{
                schema_version = '1.0'; harness_id = 'fixture-posix'; command = $script:PwshPath
                argument_list = @('-NoProfile', '-File', $Scripts.runner, $Invocation.candidate_result_path, $childPid, $childAlive, $Scripts.sleeper, $Mode)
                prompt_transport = 'argument'; stdin_text = $null; working_directory = $Invocation.snapshot_path
                environment_delta = [ordered]@{ SPECREW_REFOCUS_DISABLE = '1' }
                candidate_result_path = $Invocation.candidate_result_path; deadline = $Invocation.deadline
                timeout_seconds = $TimeoutSeconds; result_transport = 'file-primary'; stdout_authority = $false
            }
            $build = { param($invocationArg, $environment) return $spec }.GetNewClosure()
            return [pscustomobject]@{ id = 'fixture-posix'; build_process = $build; child_pid_path = $childPid; child_alive_path = $childAlive }
        }

        function script:Get-T057RuntimeCapability {
            if ($IsLinux) { return Test-ReviewLinuxCgroupAvailability }
            if ($IsMacOS) { return Test-ReviewMacProcessGroupAvailability }
            return [pscustomobject]@{ ok = $false; reason = 'posix-runtime-wrong-platform' }
        }

        function script:Get-T057RuntimePort {
            param([int]$TimeoutSeconds)
            if ($IsLinux) { return New-ReviewLinuxRuntimePort -TimeoutSeconds $TimeoutSeconds -TerminationGraceSeconds 0 }
            return New-ReviewMacOSRuntimePort -TimeoutSeconds $TimeoutSeconds -TerminationGraceSeconds 0
        }

        function script:Assert-T057CapabilityOrSkip {
            $capability = Get-T057RuntimeCapability
            if (-not $capability.ok) {
                if ($env:SPECREW_REQUIRE_POSIX_RUNTIME_PROOF -eq '1') { $capability.ok | Should -BeTrue -Because $capability.reason }
                Set-ItResult -Skipped -Because $capability.reason
                return $false
            }
            return $true
        }
    }

    It 'retries a transiently unreadable ready receipt but rejects a valid identity mismatch immediately' {
        $path = Join-Path $TestDrive 'ready.json'
        [IO.File]::WriteAllText($path, '')
        $script:readyReceiptReads = 0
        $transientRead = {
            param($ReadyPath)
            $null = $script:readyReceiptReads++
            if ($script:readyReceiptReads -eq 1) { return '{' }
            return '{"schema_version":"1.0","mode":"process-group","pid":42}'
        }
        # The reader and the sleep are injected, so only the wall clock could fail this case; a 100 ms budget did,
        # under a loaded sweep (aa06b3e5b). The production budget is 15,000 ms; the case checks retries, not speed.
        $ready = Wait-ReviewPosixReadyFile -Path $path -ExpectedMode process-group -TimeoutMilliseconds 30000 -ReadText $transientRead -Sleep { param($Milliseconds) }
        $ready.pid | Should -Be 42
        $script:readyReceiptReads | Should -Be 2

        $script:mismatchedReadyReceiptReads = 0
        $mismatchRead = {
            param($ReadyPath)
            $null = $script:mismatchedReadyReceiptReads++
            return '{"schema_version":"1.0","mode":"linux-cgroup","pid":42}'
        }
        Wait-ReviewPosixReadyFile -Path $path -ExpectedMode process-group -TimeoutMilliseconds 30000 -ReadText $mismatchRead -Sleep { param($Milliseconds) } | Should -BeNullOrEmpty
        $script:mismatchedReadyReceiptReads | Should -Be 1
    }

    It 'observes both stream drains concurrently under one bounded wall-clock budget' {
        $stdoutSource = [Threading.Tasks.TaskCompletionSource[bool]]::new()
        $stderr = [Threading.Tasks.Task]::CompletedTask
        $watch = [Diagnostics.Stopwatch]::StartNew()
        $state = Wait-ReviewRuntimeOutputDrains -StdoutDrain $stdoutSource.Task -StderrDrain $stderr -TimeoutMilliseconds 25
        $watch.Stop()
        $state.stdout_closed | Should -BeFalse
        $state.stderr_closed | Should -BeTrue
        $state.all_closed | Should -BeFalse
        $watch.ElapsedMilliseconds | Should -BeLessThan 250
    }

    It 'bounds the nested POSIX reviewer and uses the shared two-stream drain contract' {
        $hostSource = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/review-posix-process-host.ps1') -Raw
        $commonSource = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/review-posix-runtime-common.ps1') -Raw
        $hostSource | Should -Not -Match '\.WaitForExit\(\)'
        $hostSource | Should -Match 'WaitForExit\(\$timeoutSeconds \* 1000\)'
        $hostSource | Should -Match 'Wait-ReviewRuntimeOutputDrains'
        $hostSource | Should -Not -Match 'if \(-not \$streamState\.all_closed\) \{ exit 125 \}'
        $commonSource | Should -Match 'timeout_seconds = \$effectiveTimeout'
        $commonSource | Should -Match 'termination_wait_milliseconds = \$nestedTerminationWaitMilliseconds'
        $commonSource | Should -Match 'drain_timeout_milliseconds = \$nestedDrainTimeoutMilliseconds'
        $commonSource | Should -Match '\$timedOut = \(-not \$exited\) -or \(\$exitCode -eq 124\)'
        $commonSource | Should -Not -Match 'function Wait-ReviewPosixOutputDrains'
    }

    It 'shares the closed process contract and rejects scalar argument transport before launch' {
        $invocation = New-T057Invocation -Root (Join-Path $TestDrive 'contract')
        $spec = [pscustomobject][ordered]@{
            schema_version = '1.0'; harness_id = 'bad'; command = 'pwsh'; argument_list = 'one scalar'
            prompt_transport = 'argument'; working_directory = $invocation.snapshot_path; environment_delta = [ordered]@{}
            candidate_result_path = $invocation.candidate_result_path; timeout_seconds = 5; result_transport = 'file-primary'; stdout_authority = $false
        }
        $result = Test-ReviewRuntimeProcessSpec -Spec $spec -Invocation $invocation
        $result.valid | Should -BeFalse
        $result.errors | Should -Contain 'arguments-invalid'
    }

    It 'reports unavailable POSIX capability before a reviewer can start or spend' {
        $invocation = New-T057Invocation -Root (Join-Path $TestDrive 'unavailable')
        $linux = New-ReviewLinuxRuntimePort -CapabilityProbe { [pscustomobject]@{ ok = $false; reason = 'fixture-linux-unavailable' } }
        $mac = New-ReviewMacOSRuntimePort -CapabilityProbe { [pscustomobject]@{ ok = $false; reason = 'fixture-macos-unavailable' } }
        (& $linux.preflight $invocation).reason | Should -Be 'fixture-linux-unavailable'
        (& $mac.preflight $invocation).reason | Should -Be 'fixture-macos-unavailable'
    }

    It 'bounds transient macOS membership observation and still fails closed when it never stabilizes' {
        $descriptor = [pscustomobject]@{ pgid = 42; mode = 'process-group' }
        $ready = [pscustomobject]@{ containment_id = 42; mode = 'process-group' }
        $sequence = [Collections.Generic.Queue[bool]]::new(); $sequence.Enqueue($false); $sequence.Enqueue($false); $sequence.Enqueue($true)
        $observations = [Collections.Generic.List[bool]]::new()
        $transientProbe = { param($Descriptor, $Ready, $ProcessId) $next = $sequence.Dequeue(); $observations.Add($next) | Out-Null; return $next }.GetNewClosure()
        # The probe is injected, so only the wall clock could fail this call; a 100 ms budget did on a loaded CI runner.
        # 5,000 ms is the parameter's maximum, and production waits 1,000 ms; the case checks retries, not speed.
        Wait-ReviewMacProcessGroupMembership -Descriptor $descriptor -Ready $ready -ProcessId 42 -TimeoutMilliseconds 5000 -PollMilliseconds 1 -MembershipProbe $transientProbe | Should -BeTrue
        $observations.Count | Should -Be 3

        $refusedObservations = [Collections.Generic.List[bool]]::new()
        $refusedProbe = { param($Descriptor, $Ready, $ProcessId) $refusedObservations.Add($false) | Out-Null; return $false }.GetNewClosure()
        Wait-ReviewMacProcessGroupMembership -Descriptor $descriptor -Ready $ready -ProcessId 42 -TimeoutMilliseconds 25 -PollMilliseconds 1 -MembershipProbe $refusedProbe | Should -BeFalse
        # Under scheduler pressure the first probe itself may consume the
        # complete 25 ms budget. The contract is one-or-more observations,
        # bounded refusal, not an artificial minimum retry count.
        $refusedObservations.Count | Should -BeGreaterOrEqual 1

        $identityMismatchObservations = [Collections.Generic.List[bool]]::new()
        $identityMismatchProbe = { param($Descriptor, $Ready, $ProcessId) $identityMismatchObservations.Add($true) | Out-Null; return $true }.GetNewClosure()
        $mismatchedDescriptor = [pscustomobject]@{ pgid = 41; mode = 'process-group' }
        Wait-ReviewMacProcessGroupMembership -Descriptor $mismatchedDescriptor -Ready $ready -ProcessId 42 -TimeoutMilliseconds 100 -PollMilliseconds 1 -MembershipProbe $identityMismatchProbe | Should -BeFalse
        $identityMismatchObservations.Count | Should -Be 0
    }

    It 'selects exactly one production runtime for the current operating system' {
        $runtime = New-ReviewProductionRuntimePort -TimeoutSeconds 5
        if ($IsWindows) { $runtime.id | Should -Be 'windows-job-object-runtime' }
        elseif ($IsLinux) { $runtime.id | Should -Be 'linux-cgroup-v2-runtime' }
        elseif ($IsMacOS) { $runtime.id | Should -Be 'macos-process-group-runtime' }
        else { $runtime.id | Should -Be 'unavailable-runtime' }
    }

    It 'treats an already-empty persisted native containment identity as recovered' -Skip:$IsWindows {
        if ($IsLinux) {
            $root = Resolve-ReviewLinuxCgroupRoot
            $receipt = [pscustomobject]@{
                runtime_id = 'linux-cgroup-v2-runtime'; platform = 'linux'; containment_kind = 'cgroup-v2'
                containment_id = (Join-Path $root ('specrew-review-' + ('a' * 32))); process_id = 2147483000
                process_started_at = '2026-07-17T00:00:00Z'
            }
            $port = New-ReviewLinuxRuntimePort -CgroupRoot $root
        }
        else {
            $receipt = [pscustomobject]@{
                runtime_id = 'macos-process-group-runtime'; platform = 'macos'; containment_kind = 'process-group'
                containment_id = '2147483000'; process_id = 2147483000; process_started_at = '2026-07-17T00:00:00Z'
            }
            $port = New-ReviewMacOSRuntimePort
        }
        $recovered = & $port.recover $receipt
        $recovered.termination_verified | Should -BeTrue -Because $recovered.failure_reason
        $recovered.containment | Should -Be 'verified'
    }

    It 'exercises the native process-group mechanism on Unix without promoting cross-OS support' -Skip:$IsWindows {
        $root = Join-Path $TestDrive 'portable-pgid'; $invocation = New-T057Invocation -Root $root
        # The assertion needs a real nested descendant before timeout. One second is below a cold
        # PowerShell startup on loaded CI/WSL hosts, so use a still-bounded ten-second fixture window.
        $scripts = New-T057FixtureScripts -Root $root; $harness = New-T057Harness -Invocation $invocation -Scripts $scripts -Mode timeout -TimeoutSeconds 10
        $port = New-ReviewMacOSRuntimePort -TimeoutSeconds 10 -TerminationGraceSeconds 0 -CapabilityProbe { [pscustomobject]@{ ok = $true; reason = 'fixture-posix-pgid-ready' } }
        $heartbeats = [Collections.Generic.List[object]]::new(); $progress = { param($sample) $heartbeats.Add($sample) | Out-Null }.GetNewClosure()
        $runtime = & $port.invoke $harness $invocation {} @{} $progress
        $runtime.runtime_outcome | Should -Be 'timed-out' -Because $runtime.failure_reason
        $runtime.termination_verified | Should -BeTrue -Because $runtime.failure_reason
        $runtime.cleanup_verified | Should -BeTrue
        $heartbeats.Count | Should -BeGreaterThan 0
        @($heartbeats | Where-Object { -not [bool]$_.process_tree_live }).Count | Should -Be 0
        $childPid = [int]([IO.File]::ReadAllText($harness.child_pid_path))
        (Get-Process -Id $childPid -ErrorAction SilentlyContinue) | Should -BeNullOrEmpty
    }

    # E194: the host leads the review's group, so it asks the group to end before it exits, while no other group can have
    # its number, and reports who was still there. The run's own stop, after the host is gone, then has nothing to prove.
    It 'the process-group host ends its own group before a clean exit, and reports that it is empty (E194)' -Skip:$IsWindows {
        $root = Join-Path $TestDrive 'host-own-group'; $invocation = New-T057Invocation -Root $root
        $scripts = New-T057FixtureScripts -Root $root; $harness = New-T057Harness -Invocation $invocation -Scripts $scripts -Mode complete -TimeoutSeconds 60
        $spec = & $harness.build_process $invocation @{}
        $readyPath = Join-Path $root 'host-ready.json'
        $startInfo = [Diagnostics.ProcessStartInfo]::new(); $startInfo.FileName = $script:PwshPath
        foreach ($a in @('-NoProfile', '-File', (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/review-posix-process-host.ps1'), '-Mode', 'process-group', '-ReadyPath', $readyPath)) { [void]$startInfo.ArgumentList.Add($a) }
        $startInfo.UseShellExecute = $false; $startInfo.RedirectStandardInput = $true; $startInfo.RedirectStandardOutput = $true; $startInfo.RedirectStandardError = $true
        $hostProcess = [Diagnostics.Process]::Start($startInfo)
        try {
            $errorRead = $hostProcess.StandardError.ReadToEndAsync()
            (Wait-ReviewPosixReadyFile -Path $readyPath -ExpectedMode process-group) | Should -Not -BeNullOrEmpty
            $payload = [ordered]@{
                executable = $script:PwshPath; argument_list = @($spec.argument_list); working_directory = [string]$spec.working_directory
                environment_delta = [ordered]@{ SPECREW_REFOCUS_DISABLE = '1' }; prompt_transport = 'argument'; stdin_text = $null
                timeout_seconds = 60; termination_wait_milliseconds = 5000; drain_timeout_milliseconds = 2000
            }
            $hostProcess.StandardInput.Write(($payload | ConvertTo-Json -Compress -Depth 6)); $hostProcess.StandardInput.Close()
            $output = $hostProcess.StandardOutput.ReadToEnd()
            $hostProcess.WaitForExit(30000) | Should -BeTrue
            $hostProcess.ExitCode | Should -Be 0 -Because $errorRead.Result
            $line = @($output -split "`r?`n" | Where-Object { $_ -like 'specrew-posix-host-group:*' })
            $line.Count | Should -Be 1 -Because "the host writes its last word once; it wrote: $output"
            @(($line[0].Substring('specrew-posix-host-group:'.Length) | ConvertFrom-Json).members).Count | Should -Be 0 -Because 'the reviewer''s child ended when the host asked its group to end'
            $childPid = [int]([IO.File]::ReadAllText($harness.child_pid_path))
            (Get-Process -Id $childPid -ErrorAction SilentlyContinue) | Should -BeNullOrEmpty -Because 'the host ended its own group before it exited'
        }
        finally { if (-not $hostProcess.HasExited) { $hostProcess.Kill($true) }; $hostProcess.Dispose() }
    }

    It 'a clean exit through the process-group runtime leaves no descendant, and its own stop proves the group (E194)' -Skip:$IsWindows {
        $root = Join-Path $TestDrive 'pgid-clean'; $invocation = New-T057Invocation -Root $root
        $scripts = New-T057FixtureScripts -Root $root; $harness = New-T057Harness -Invocation $invocation -Scripts $scripts -Mode complete -TimeoutSeconds 60
        $port = New-ReviewMacOSRuntimePort -TimeoutSeconds 60 -TerminationGraceSeconds 0 -CapabilityProbe { [pscustomobject]@{ ok = $true; reason = 'fixture-posix-pgid-ready' } }
        $runtime = & $port.invoke $harness $invocation {} @{}
        $runtime.runtime_outcome | Should -Be 'completed' -Because $runtime.failure_reason
        $runtime.termination_verified | Should -BeTrue -Because $runtime.failure_reason
        $childPid = [int]([IO.File]::ReadAllText($harness.child_pid_path))
        (Get-Process -Id $childPid -ErrorAction SilentlyContinue) | Should -BeNullOrEmpty
    }

    It 'reaps a clean-exit descendant through the real current-OS POSIX containment' -Skip:$IsWindows {
        if (-not (Assert-T057CapabilityOrSkip)) { return }
        $root = Join-Path $TestDrive 'clean'; $invocation = New-T057Invocation -Root $root
        # This run must finish, so the window is only a bound: it returns as soon as the process ends.
        $scripts = New-T057FixtureScripts -Root $root; $harness = New-T057Harness -Invocation $invocation -Scripts $scripts -Mode complete -TimeoutSeconds 60
        $started = [Collections.Generic.List[string]]::new(); $onStarted = { $started.Add('started') | Out-Null; 'runtime-start-sentinel' }.GetNewClosure()
        $port = Get-T057RuntimePort -TimeoutSeconds 60
        $preflight = & $port.preflight $invocation
        $preflight.ok | Should -BeTrue -Because $preflight.reason
        $runtimeOutput = @(& $port.invoke $harness $invocation $onStarted @{})
        $runtimeOutput.Count | Should -Be 1 -Because 'an output-producing onStarted callback cannot change the scalar runtime result'
        $result = $runtimeOutput[0]
        $result.runtime_outcome | Should -Be 'completed' -Because $result.failure_reason
        $result.termination_verified | Should -BeTrue -Because $result.failure_reason
        $result.streams_closed | Should -BeTrue
        $result.cleanup_verified | Should -BeTrue
        $started.Count | Should -Be 1
        $childPid = [int]([IO.File]::ReadAllText($harness.child_pid_path))
        (Get-Process -Id $childPid -ErrorAction SilentlyContinue) | Should -BeNullOrEmpty
        (Read-ReviewCandidateResult -Path $invocation.candidate_result_path -ExpectedRunId run-posix -ExpectedTargetDigest digest-posix).valid | Should -BeTrue
    }

    It 'kills the real current-OS POSIX tree before returning timeout authority' -Skip:$IsWindows {
        if (-not (Assert-T057CapabilityOrSkip)) { return }
        $root = Join-Path $TestDrive 'timeout'; $invocation = New-T057Invocation -Root $root
        $scripts = New-T057FixtureScripts -Root $root; $harness = New-T057Harness -Invocation $invocation -Scripts $scripts -Mode timeout -TimeoutSeconds 10
        $port = Get-T057RuntimePort -TimeoutSeconds 10
        $runtime = & $port.invoke $harness $invocation {} @{}
        $runtime.runtime_outcome | Should -Be 'timed-out' -Because $runtime.failure_reason
        $runtime.termination_verified | Should -BeTrue -Because $runtime.failure_reason
        $runtime.failure_reason | Should -Match 'process tree verified dead, streams closed, containment cleaned'
        $childPid = [int]([IO.File]::ReadAllText($harness.child_pid_path))
        (Get-Process -Id $childPid -ErrorAction SilentlyContinue) | Should -BeNullOrEmpty

        $store = Join-Path $root 'store'; $staging = Join-Path $root 'staging'
        $paths = Initialize-ReviewRunStaging -StagingRoot $staging -CampaignId cmp-posix -RunId run-posix
        [IO.File]::Copy($invocation.candidate_result_path, $paths.candidate_result_path)
        $published = Invoke-ReviewResultIngress -StoreRoot $store -StagingRoot $staging -CampaignId cmp-posix -RunId run-posix -TargetDigest digest-posix -HarnessId fixture-posix `
            -RuntimeOutcome $runtime.runtime_outcome -Invoked $true -TerminationVerified $runtime.termination_verified -Containment $runtime.containment -Currentness current `
            -StartedAt '2026-07-16T21:00:00Z' -EndedAt '2026-07-16T21:00:03Z' -DurationMs 3000 -FailureReason $runtime.failure_reason
        $published.result.runtime_outcome | Should -Be 'timed-out'
        $published.result.termination_verified | Should -BeTrue
    }
}

# Feature 207, E116: Specrew stops a process group only when it can prove the group is still the review's.
#
# A group's number is the number of its first process (the leader). The operating system does not give that number out
# while the group exists, so a living leader with the recorded start time proves the group, and a process of the group
# seen a moment ago that is still there proves that the group never ended in between. Nothing else proves it.
#   - A clean-up from a stored record (the recovery of an interrupted review, the two reapers) signals only behind a
#     living, matching leader. Otherwise it stops nothing and says which processes are still there.
#   - The run that started the leader itself still closes its group after the leader has ended, as it always did.
#   - Every stop looks again between TERM and KILL, and sends KILL only while that chain of looks holds.
Describe 'E116: a process group is signalled only while it is provably the review''s' {
    BeforeAll {
        $script:E116Root = (Resolve-Path "$PSScriptRoot/../../..").Path
        $pwsh = (Get-Command pwsh -CommandType Application | Select-Object -First 1).Source
        # A process of its own: it replaces `ps`, Get-Process, the kill program and killpg by a table the test owns.
        $output = @(& $pwsh -NoProfile -NonInteractive -File (Join-Path $script:E116Root 'tests/support/fake-process-groups.ps1') -RepoRoot $script:E116Root 2>&1)
        $line = $output | Where-Object { [string]$_ -like 'E116-RESULTS *' } | Select-Object -First 1
        if (-not $line) { throw ("the fake process table gave no results:`n" + ($output -join "`n")) }
        $script:E116 = ([string]$line).Substring('E116-RESULTS '.Length) | ConvertFrom-Json -Depth 12

        function script:Get-E116 {
            param([Parameter(Mandatory)][string]$Scenario)
            $found = $script:E116.PSObject.Properties[$Scenario]
            if ($null -eq $found) { throw "no scenario '$Scenario'" }
            $found.Value.error | Should -BeNullOrEmpty -Because "$Scenario must run to its end"
            return $found.Value
        }
        function script:Get-E116Message { param($Result) if ($Result.returned.PSObject.Properties['message']) { return [string]$Result.returned.message } return '' }
    }

    Context 'macOS: closing an interrupted review from its record' {
        It 'leaves a group alone when the reviewer''s first process is gone (R1)' {
            $r = Get-E116 'recover-leader-gone-group-not-empty'
            $r.sent | Should -BeNullOrEmpty -Because 'any program may have that number by now'
            @($r.left) | Should -Be @('stranger')
            $r.returned.termination_verified | Should -BeFalse
        }

        It 'leaves a group alone when the leader ends just before the stop, and its number goes to a stranger (R1)' {
            $r = Get-E116 'recover-leader-ends-before-the-stop'
            $r.sent | Should -BeNullOrEmpty
            @($r.left) | Should -Be @('stranger')
            $r.returned.termination_verified | Should -BeFalse
        }

        It 'reads an empty group as ended' {
            $r = Get-E116 'recover-leader-gone-group-empty'
            $r.sent | Should -BeNullOrEmpty
            $r.returned.termination_verified | Should -BeTrue
        }

        It 'leaves a group alone when <Case> (R3, R4)' -TestCases @(
            @{ Case = 'another process has the leader''s number'; Scenario = 'recover-number-held-by-another' }
            @{ Case = 'the leader''s start time differs a little'; Scenario = 'recover-start-differs-a-little' }
            @{ Case = 'the leader''s start time cannot be read'; Scenario = 'recover-start-unreadable' }
            @{ Case = 'the process list cannot be read'; Scenario = 'recover-group-unreadable' }
        ) {
            param($Case, $Scenario)
            $r = Get-E116 $Scenario
            $r.sent | Should -BeNullOrEmpty
            @($r.left).Count | Should -BeGreaterThan 0
            $r.returned.termination_verified | Should -BeFalse -Because 'a process that may be the reviewer is not declared dead'
        }

        It 'closes the run when the list shows the leader''s number in another group, and the review''s group is empty' {
            $r = Get-E116 'recover-number-held-and-group-empty'
            $r.sent | Should -BeNullOrEmpty
            @($r.left) | Should -Be @('stranger')
            $r.returned.termination_verified | Should -BeTrue -Because 'a living leader cannot leave its own group, so this process is not the leader, and the group has ended'
        }

        It 'stays blocked, with a sentence, when <Case>' -TestCases @(
            @{ Case = 'the process with the leader''s number is not in the list'; Scenario = 'recover-number-held-but-not-listed' }
            @{ Case = 'the leader runs, but the list does not show it in its group'; Scenario = 'recover-leader-alive-but-group-empty' }
            @{ Case = 'the list has no line for Specrew''s own process'; Scenario = 'recover-blank-list' }
            @{ Case = 'the list ended with an error half way'; Scenario = 'recover-list-cut-short' }
            @{ Case = 'the list loses Specrew''s own process after TERM'; Scenario = 'recover-blank-list-after-term' }
        ) {
            param($Case, $Scenario)
            $r = Get-E116 $Scenario
            $r.returned.termination_verified | Should -BeFalse -Because 'an answer that contradicts itself does not show that the group has ended'
            @($r.left).Count | Should -Be 1
            Get-E116Message $r | Should -Match 'cannot be closed yet'
        }

        It 'ends the whole group of a living leader with the recorded start time, and nothing else (R5)' {
            $r = Get-E116 'recover-leader-alive'
            @($r.left) | Should -Be @('bystander')
            $r.returned.termination_verified | Should -BeTrue
        }

        It 'names the processes it could not prove, with number and name, when <Case> (R9)' -TestCases @(
            @{ Case = 'the leader is gone'; Scenario = 'recover-leader-gone-group-not-empty'; Names = @('900002 stranger') }
            @{ Case = 'another process has the leader''s number'; Scenario = 'recover-number-held-by-another'; Names = @('900001 stranger', '900003 strangers-child') }
            @{ Case = 'the start time differs a little'; Scenario = 'recover-start-differs-a-little'; Names = @('900001 reviewer-host') }
        ) {
            param($Case, $Scenario, $Names)
            $message = Get-E116Message (Get-E116 $Scenario)
            $message | Should -Match 'cannot be closed yet'
            foreach ($name in $Names) { $message | Should -Match ([regex]::Escape($name) + ' \(since ') }
            $message | Should -Match 'did not stop them'
            $message | Should -Match 'stays reserved until it is closed' -Because 'an interrupted round is not used yet, but it holds its place'
            $message | Should -Not -Match '(?i)\bkill\b|Stop-Process' -Because 'no command is offered that was not tested on a Mac'
        }

        It 'does not claim that nothing was done after it asked the review to end: <Case>' -TestCases @(
            @{ Case = 'the process list is gone'; Scenario = 'recover-blank-list-after-term' }
            @{ Case = 'the number went to a stranger'; Scenario = 'recover-number-goes-to-a-stranger-after-term' }
        ) {
            param($Case, $Scenario)
            $r = Get-E116 $Scenario
            $r.sent | Should -Be 'TERM'
            $message = Get-E116Message $r
            $message | Should -Match 'cannot be closed yet'
            $message | Should -Match 'asked (its|the review''s) processes to end'
            $message | Should -Not -Match 'Nothing was changed|did not stop anything'
        }

        It 'says that nothing was stopped when it could not read the process list (R9)' {
            $message = Get-E116Message (Get-E116 'recover-group-unreadable')
            $message | Should -Match 'cannot be closed yet'
            $message | Should -Match 'could not read'
            $message | Should -Match 'did not stop anything'
        }
    }

    Context 'macOS: between asking a group to end and ending it' {
        It 'sends no KILL to a group that ended, and does not wait out the grace time (R6)' {
            $r = Get-E116 'stop-group-ends-on-term'
            $r.sent | Should -Be 'TERM'
            $r.seconds | Should -BeLessThan 4 -Because 'the grace time is 5 s, and the group was empty at once'
            $r.returned.ended | Should -BeTrue
        }

        It 'sends no KILL when <Case> (R7)' -TestCases @(
            @{ Case = 'the number went to a stranger'; Scenario = 'stop-number-goes-to-a-stranger' }
            @{ Case = 'the stranger also has the number of a process of ours'; Scenario = 'stop-stranger-has-a-members-number' }
            @{ Case = 'the clean-up asks a second time'; Scenario = 'stop-twice-number-goes-to-a-stranger' }
        ) {
            param($Case, $Scenario)
            $r = Get-E116 $Scenario
            $r.sent | Should -Be 'TERM'
            @($r.left) | Should -Be @('stranger')
        }

        It 'sends KILL to a process that ignores TERM, <Case> (R8)' -TestCases @(
            @{ Case = 'after the grace time'; Scenario = 'stop-member-ignores-term' }
            @{ Case = 'with no grace time'; Scenario = 'stop-member-ignores-term-no-grace' }
        ) {
            param($Case, $Scenario)
            $r = Get-E116 $Scenario
            $r.sent | Should -Be 'TERM KILL'
            @($r.left).Count | Should -Be 0
        }

        It 'sends nothing blindly when the process list cannot be read <Case>' -TestCases @(
            @{ Case = 'before TERM'; Scenario = 'stop-list-unreadable'; Sent = '' }
            @{ Case = 'before KILL'; Scenario = 'stop-list-unreadable-after-term'; Sent = 'TERM' }
        ) {
            param($Case, $Scenario, $Sent)
            $r = Get-E116 $Scenario
            $r.sent | Should -Be $Sent
            $r.returned.ended | Should -BeFalse -Because 'the caller must hear that the group may still be there'
        }

        It 'asks again when the process list cannot be read at first' {
            $r = Get-E116 'stop-list-readable-at-the-third-try'
            $r.sent | Should -Be 'TERM KILL' -Because 'one short failure of `ps` must not leave a reviewer running'
            @($r.left).Count | Should -Be 0
        }

        It 'also ends a child that was born during the wait (R13)' {
            $r = Get-E116 'stop-child-born-during-the-wait'
            $r.sent | Should -Be 'TERM KILL'
            @($r.left).Count | Should -Be 0 -Because 'its parent, seen in the look before, was still there when the child was first seen'
        }
    }

    # E194: the run's own stop comes after its host, the group's leader, has ended and been reaped, so the number is free.
    # It signals only a group in which a process the run saw while the host led it is still running, with its start time.
    Context 'macOS: the run''s own stop proves the group before its first signal (E194)' {
        It 'signals nothing, and writes down whom it left alone, when <Case>' -TestCases @(
            @{ Case = 'a stranger''s new group has the number'; Scenario = 'stop-group-recycled-after-the-host-ended'; Left = @('stranger', 'strangers-child') }
            @{ Case = 'no process in the group was ever seen by the run'; Scenario = 'stop-no-member-was-seen'; Left = @('unknown') }
            @{ Case = 'the descriptor carries no look at all'; Scenario = 'stop-descriptor-without-a-look'; Left = @('reviewer') }
        ) {
            param($Case, $Scenario, $Left)
            $r = Get-E116 $Scenario
            $r.sent | Should -BeNullOrEmpty -Because 'an unprovable number is left alone'
            @($r.left) | Should -Be $Left
            $r.returned.reason | Should -Be 'group-not-provable'
            $spared = @($r.returned.journal | Where-Object { $_.event -eq 'process-spared' -and $_.reason -eq 'group-not-provable' })
            $spared.Count | Should -Be $Left.Count
        }

        It 'counts a process born while the host leads the group' {
            $r = Get-E116 'look-while-the-host-leads'
            @($r.returned) | Should -Be @(900001, 900002, 900070)
        }

        It 'keeps what it saw before when the host has ended and a stranger has the number' {
            $r = Get-E116 'look-after-the-host-ended'
            @($r.returned) | Should -Be @(900001, 900002)
        }

        It 'ends a process the host saw in its group last, after it asked the group to end' {
            $r = Get-E116 'host-reports-a-stubborn-member'
            @($r.returned.known) | Should -Be @(900080)
            $r.sent | Should -Be 'TERM KILL'
            @($r.left).Count | Should -Be 0
        }

        It 'signals nothing when the host said its group was empty as it ended' {
            $r = Get-E116 'host-reports-an-empty-group'
            @($r.returned.known).Count | Should -Be 0
            $r.sent | Should -BeNullOrEmpty
            @($r.left) | Should -Be @('stranger', 'strangers-child')
        }
    }

    Context 'the shared stop and close' {
        It 'signals nothing for <Case> when the leader is gone (R10, R14)' -TestCases @(
            @{ Case = 'a stop from a stored record'; Scenario = 'shared-stop-from-a-record-leader-gone' }
            @{ Case = 'a close from a stored record'; Scenario = 'shared-close-from-a-record-leader-gone' }
            @{ Case = 'a record that claims this run started the process'; Scenario = 'shared-record-claims-own-run' }
        ) {
            param($Case, $Scenario)
            $r = Get-E116 $Scenario
            $r.sent | Should -BeNullOrEmpty
            @($r.left) | Should -Be @('stranger')
        }

        It 'writes down that it left the group alone' {
            $records = @((Get-E116 'shared-stop-from-a-record-leader-gone').returned)
            @($records | Where-Object { $_.event -eq 'process-spared' -and $_.reason -eq 'leader-not-running' -and [int]$_.pid -eq 900002 -and $_.image -eq 'stranger' }).Count | Should -Be 1
            @($records | Where-Object { $_.event -eq 'group-signal' }).Count | Should -Be 0
        }

        It 'writes down, once, that it could not read the process list: <Case>' -TestCases @(
            @{ Case = 'the run''s own stop'; Scenario = 'shared-own-stop-list-unreadable' }
            @{ Case = 'the run''s own close'; Scenario = 'shared-own-close-list-unreadable' }
            @{ Case = 'a stop from a stored record'; Scenario = 'shared-stop-from-a-record-list-unreadable' }
        ) {
            param($Case, $Scenario)
            $r = Get-E116 $Scenario
            $r.sent | Should -BeNullOrEmpty
            $records = @($r.returned)
            $records.Count | Should -Be 1
            $records[0].event | Should -Be 'process-spared'
            $records[0].reason | Should -Be 'list-unreadable'
            [int]$records[0].pid | Should -Be 900001 -Because 'the record names the group'
        }

        It 'asks again when the process list cannot be read at first' {
            $r = Get-E116 'shared-own-close-list-readable-at-the-third-try'
            $r.sent | Should -Be 'KILL'
            @($r.left).Count | Should -Be 0
        }

        It 'still ends what the run''s own process left behind: <Case> (R11)' -TestCases @(
            @{ Case = 'stop, leader gone'; Scenario = 'shared-own-stop-leader-gone' }
            @{ Case = 'close, leader gone'; Scenario = 'shared-own-close-leader-gone' }
            @{ Case = 'stop from a record, leader alive and proven'; Scenario = 'shared-stop-from-a-record-leader-alive' }
        ) {
            param($Case, $Scenario)
            @((Get-E116 $Scenario).left).Count | Should -Be 0
        }

        It 'sends no KILL when the number went to a stranger after TERM: <Case> (R7, R15)' -TestCases @(
            @{ Case = 'the run''s own stop'; Scenario = 'shared-own-stop-number-goes-to-a-stranger' }
            @{ Case = 'the close that follows the stop'; Scenario = 'shared-own-stop-then-close-number-goes-to-a-stranger' }
        ) {
            param($Case, $Scenario)
            $r = Get-E116 $Scenario
            $r.sent | Should -Be 'TERM'
            @($r.left) | Should -Be @('stranger')
        }

        # E196: an unreadable start time is not an ended leader. The number is held, so the group is left alone and the
        # journal says why; nothing is signalled by the number.
        It 'signals nothing when a process with an unreadable start time holds the leader''s number: <Case> (E196)' -TestCases @(
            @{ Case = 'the run''s own stop'; Scenario = 'shared-own-stop-leader-number-unreadable' }
            @{ Case = 'the run''s own close'; Scenario = 'shared-own-close-leader-number-unreadable' }
        ) {
            param($Case, $Scenario)
            $r = Get-E116 $Scenario
            $r.error | Should -BeNullOrEmpty
            $r.sent | Should -BeNullOrEmpty
            @($r.left) | Should -Be @('unreadable-holder')
            $records = @($r.returned)
            @($records | Where-Object { $_.event -eq 'process-spared' -and $_.reason -eq 'identity-unreadable' -and [int]$_.pid -eq 900001 }).Count | Should -Be 1
        }
    }
}

Describe 'E116 with real processes: a leader that ended and left a child in its group' -Skip:$IsWindows {
    BeforeAll {
        $script:E116Repo = (Resolve-Path "$PSScriptRoot/../../..").Path
        . (Join-Path $script:E116Repo 'tests/support/owned-process.ps1')
        . (Join-Path $script:E116Repo 'scripts/internal/agent-tasks/isolated-task-launcher.ps1')
        . (Join-Path $script:E116Repo 'scripts/internal/continuous-co-review/continuous-co-review-navigator.ps1')

        function script:Start-E116Orphan {
            # A real process makes a group of its own, leaves `sleep` in it and ends. Returns both, as they were recorded.
            param([Parameter(Mandatory)][string]$Root)
            New-Item -ItemType Directory -Path $Root -Force | Out-Null
            $leaderFile = Join-Path $Root 'leader.txt'; $childFile = Join-Path $Root 'child.txt'; $body = Join-Path $Root 'leader.ps1'
            [IO.File]::WriteAllText($body, @"
Add-Type -TypeDefinition 'using System.Runtime.InteropServices; public static class E116Session { [DllImport("libc", SetLastError = true)] public static extern int setsid(); }'
if ([E116Session]::setsid() -ne `$PID) { exit 3 }
$(Get-OwnedProcessRecorder -Path $leaderFile)
`$child = Start-Process -FilePath sleep -ArgumentList 120 -PassThru
$(Get-OwnedProcessRecorder -Path $childFile -Variable child)
"@, [Text.UTF8Encoding]::new($false))
            $p = Start-Process -FilePath (Get-Command pwsh -CommandType Application | Select-Object -First 1).Source -ArgumentList @('-NoProfile', '-NonInteractive', '-File', $body) -PassThru
            $p.WaitForExit(60000) | Should -BeTrue
            $leader = Read-OwnedProcess -Path $leaderFile; $child = Read-OwnedProcess -Path $childFile
            $deadline = [DateTime]::UtcNow.AddSeconds(5)
            while ((Test-OwnedProcessAlive -Owned $leader) -and [DateTime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 50 }
            Test-OwnedProcessAlive -Owned $leader | Should -BeFalse -Because 'the leader has ended'
            Test-OwnedProcessAlive -Owned $child | Should -BeTrue -Because 'its child is still running'
            Get-SpecrewProcessGroupId -TargetPid $child.pid | Should -Be $leader.pid -Because 'the child is in the leader''s group'
            return [pscustomobject]@{ leader = $leader; child = $child; root = $Root }
        }
    }

    AfterEach { Assert-OwnedProcessesEnded }

    It 'is left alone by <Reaper>, which works from a stored record (R10)' -TestCases @(
        @{ Reaper = 'the launcher''s reaper' }
        @{ Reaper = 'the navigator''s reaper' }
    ) {
        param($Reaper)
        $o = Start-E116Orphan -Root (Join-Path $TestDrive ([guid]::NewGuid().ToString('N')))
        try {
            $registryPath = Join-Path $o.root 'registry.json'
            $registry = [ordered]@{ run_id = 'e116-r10'; status = 'running'; run_dir = $o.root; worktree_path = (Join-Path $o.root 'no-such-worktree')
                child_pid = $o.leader.pid; child_pgid = $o.leader.pid; child_started_at = $o.leader.started_at.ToString('o') }
            [IO.File]::WriteAllText($registryPath, ($registry | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
            if ($Reaper -match 'launcher') { $null = Stop-SpecrewIsolatedTask -RegistryPath $registryPath -Reason 'crashed' }
            else { Invoke-ContinuousCoReviewNavigatorInlineReap -RegistryPath $registryPath -Registry ([IO.File]::ReadAllText($registryPath) | ConvertFrom-Json) -Reason 'crashed' }
            Start-Sleep -Milliseconds 500
            Test-OwnedProcessAlive -Owned $o.child | Should -BeTrue -Because 'from a record alone, a group without its leader may be anyone''s'
            [string]([IO.File]::ReadAllText($registryPath) | ConvertFrom-Json).status | Should -Be 'crashed' -Because 'the entry is still closed'
            $spared = @([IO.File]::ReadAllLines((Join-Path $o.root 'process-kills.jsonl')) | ForEach-Object { $_ | ConvertFrom-Json } | Where-Object { $_.event -eq 'process-spared' -and [int]$_.pid -eq $o.child.pid })
            $spared.Count | Should -Be 1 -Because 'what was left running is written down'
        }
        finally { Stop-OwnedProcess -Owned @($o.child) }
    }

    It 'is ended by the <Call> of the run that started it (R11)' -TestCases @(@{ Call = 'stop' }, @{ Call = 'close' }) {
        param($Call)
        $o = Start-E116Orphan -Root (Join-Path $TestDrive ([guid]::NewGuid().ToString('N')))
        try {
            $own = @{}
            if ((Get-Command Stop-SpecrewProcessContainment).Parameters.ContainsKey('StartedByThisRun')) { $own = @{ StartedByThisRun = $true } }
            $containment = [pscustomobject]@{ mode = 'pgid'; child_pid = $o.leader.pid; child_pgid = $o.leader.pid; job_handle = $null; child_started_at = $o.leader.started_at }
            if ($Call -eq 'stop') { Stop-SpecrewProcessContainment -Containment $containment -GraceSeconds 1 @own } else { Close-SpecrewProcessContainment -Containment $containment @own }
            Wait-OwnedProcessEnd -Owned @($o.child) | Should -BeTrue -Because 'a run leaves nothing behind'
        }
        finally { Stop-OwnedProcess -Owned @($o.child) }
    }
}
