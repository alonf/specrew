# specrew-test-home: private-home - runs the real hook dispatcher on a scratch clone with SPECREW_USER_HOME_OVERRIDE pointing into the test's temp folder; never the real home
#
# Feature 207 round 2 sweep (readers 3 and 4; the reviewer session's load ruling, condition 3). The dispatcher loads the
# one git status reader (git-status-entries.ps1) from beside itself. A project deployed before that file shipped does not
# have it: the hook run must still succeed, its snapshot must list nothing, and orientation must show one warning saying
# so. Entered as the host enters it: the real dispatcher and provider catalog on a scratch clone of this repository with
# the reader file removed, the Stop payload on stdin, a redirected home - the hook-run-git-snapshot harness.

BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
    $script:Work = Join-Path ([IO.Path]::GetTempPath()) ('hook-reader-missing-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
    $null = New-Item -ItemType Directory -Path $script:Work -Force

    $script:Project = Join-Path $script:Work 'proj'
    $null = & git clone -q --shared --no-checkout $script:RepoRoot $script:Project 2>&1
    $null = & git -C $script:Project -c advice.detachedHead=false checkout -q --detach ([string](& git -C $script:RepoRoot rev-parse HEAD)) 2>&1
    # Feature 207 round 2: through the one helper, which stops the suite when the changes cannot apply.
    . (Join-Path $script:RepoRoot 'tests/support/scratch-clone-pending.ps1')
    $null = Copy-SpecrewPendingChangesToClone -SourceRoot $script:RepoRoot -CloneRoot $script:Project -PatchPath (Join-Path $script:Work 'pending.patch')
    # The deployed-before-the-file shape: no reader beside the dispatcher, and none in the project's .specify copy.
    foreach ($relative in 'extensions/specrew-speckit/scripts/git-status-entries.ps1', '.specify/extensions/specrew-speckit/scripts/git-status-entries.ps1') {
        $file = Join-Path $script:Project $relative
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force }
    }
    # A user change, so the Stop run's handover refresh has material work to describe.
    Set-Content -LiteralPath (Join-Path $script:Project 'README.md') -Value 'changed by the fixture' -Encoding utf8NoBOM
    $context = [ordered]@{
        schema_version       = '1.0'
        session_state        = [ordered]@{ active = $true; boundary_type = 'before-implement'; feature_ref = '203-beta5-stabilization'; iteration_number = '002' }
        boundary_enforcement = [ordered]@{
            enabled = $true; last_authorized_boundary = 'before-implement'; pending_next_boundary = $null; pending_crossing = $null
            policy_classes = @{}; verdict_history = @(); correction_history = @(); bypass_history = @()
        }
    }
    $null = New-Item -ItemType Directory -Path (Join-Path $script:Project '.specrew/runtime') -Force
    Set-Content -LiteralPath (Join-Path $script:Project '.specrew/start-context.json') -Value ($context | ConvertTo-Json -Depth 6) -Encoding utf8NoBOM

    $script:HomeDir = Join-Path $script:Work 'home'
    $null = New-Item -ItemType Directory -Path $script:HomeDir -Force
    $script:Transcript = Join-Path $script:Work 'transcript.jsonl'
    Set-Content -LiteralPath $script:Transcript -Value @(
        '{"type":"user","message":{"role":"user","content":"status"},"uuid":"u-1","promptId":"p-1"}',
        '{"type":"assistant","message":{"id":"msg_1","role":"assistant","content":[{"type":"text","text":"Changed the readme."}]},"uuid":"a-1"}'
    ) -Encoding utf8NoBOM

    $payload = [ordered]@{ session_id = 'hook-reader-missing'; transcript_path = $script:Transcript; cwd = $script:Project; hook_event_name = 'Stop'; stop_hook_active = $false }
    $dispatcher = Join-Path $script:Project 'extensions/specrew-speckit/scripts/specrew-hook-dispatcher.ps1'
    $psi = [Diagnostics.ProcessStartInfo]::new('pwsh')
    foreach ($a in @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $dispatcher, '-Event', 'Stop', '-HostKind', 'claude', '-ProviderTimeoutSeconds', '180')) { $psi.ArgumentList.Add($a) }
    $psi.WorkingDirectory = $script:Project; $psi.UseShellExecute = $false
    $psi.RedirectStandardInput = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $psi.Environment['SPECREW_USER_HOME_OVERRIDE'] = $script:HomeDir
    $process = [Diagnostics.Process]::new(); $process.StartInfo = $psi
    [void]$process.Start()
    $process.StandardInput.Write(($payload | ConvertTo-Json -Compress)); $process.StandardInput.Close()
    $stdout = $process.StandardOutput.ReadToEndAsync(); $stderr = $process.StandardError.ReadToEndAsync()
    $process.WaitForExit()
    $script:Run = [pscustomobject]@{ ExitCode = $process.ExitCode; StdOut = $stdout.Result; StdErr = $stderr.Result }
    $handover = Join-Path $script:Project '.specrew/handover/session-handover.md'
    $script:Handover = if (Test-Path -LiteralPath $handover) { [IO.File]::ReadAllText($handover) } else { '' }
}

AfterAll {
    if ((Split-Path -Leaf $script:Work) -like 'hook-reader-missing-*') { Remove-Item -LiteralPath $script:Work -Recurse -Force -ErrorAction SilentlyContinue }
}

Describe 'Round 2 sweep: a dispatcher without the git status reader' {
    It 'the hook run still succeeds' {
        $script:Run.ExitCode | Should -Be 0 -Because ("stderr: " + $script:Run.StdErr)
    }

    It 'the handover is written, and its context shows one warning naming the missing reader' {
        $script:Handover | Should -Not -BeNullOrEmpty -Because 'the Stop run refreshes the handover on a user change'
        @([regex]::Matches($script:Handover, 'git-status-entries\.ps1')).Count | Should -Be 1 -Because ("orientation shows the warning once; the handover was:`n" + $script:Handover)
    }
}
