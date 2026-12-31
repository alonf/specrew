#requires -Version 7.0

<#
Disk-wide test census. The F-198 registry is intentionally curated; this runner answers the
different question “which PowerShell test files are on disk, and do they execute?” without
turning probes, fixtures, or other support scripts into tests merely because they live below
tests/. What counts as a test is tests/support/test-census.ps1, the one definition the lane guard
(tests/unit/every-suite-is-named-by-a-lane.tests.ps1) reads too: every *.ps1 under tests/, whatever
its file name, except fixtures, support helpers and a listed exclusion with its reason.

Each file runs in a fresh pwsh process with bounded parallelism and a per-file timeout. Pester
containers (the census's kind) use Run.Exit so discovery/container failures cannot hide behind
FailedCount=0. Direct assertion scripts run with -File semantics.

-ListOnly prints the files the sweep would run, one "LIST <kind> <path>" line each, and exits 0
before running any of them.
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 16)][int]$MaxParallel = 4,
    [ValidateRange(1, 3600)][int]$PerFileTimeoutSeconds = 300,
    [string[]]$ExcludeRelativePath = @(),
    [switch]$ListOnly
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
. (Join-Path $PSScriptRoot 'support/test-census.ps1')

$excludedHere = @($ExcludeRelativePath | ForEach-Object { $_ -replace '\\', '/' })
$kindByPath = @{}
$census = @(Get-SpecrewTestCensus -RepoRoot $repoRoot)
# Held tests are listed, never run: a script nothing ran before the census counted it is read for home
# writes first (tests/support/test-census.ps1).
$heldTests = @($census | Where-Object { $_.Included -and $_.Held })
$files = @($census |
        Where-Object { $_.Included -and -not $_.Held -and $excludedHere -notcontains $_.Path } |
        ForEach-Object {
            $item = Get-Item -LiteralPath (Join-Path $repoRoot $_.Path)
            $kindByPath[$item.FullName] = $_.Kind
            $item
        } |
        Sort-Object FullName)

if ($ListOnly) {
    foreach ($file in $files) {
        Write-Output ('LIST {0} {1}' -f $kindByPath[$file.FullName], ($file.FullName.Substring($repoRoot.Length + 1) -replace '\\', '/'))
    }
    foreach ($entry in $heldTests) { Write-Output ('HELD {0} {1}' -f $entry.Kind, $entry.Path) }
    Write-Output ('LIST-TOTAL {0}' -f $files.Count)
    Write-Output ('HELD-TOTAL {0}' -f $heldTests.Count)
    exit 0
}

$baseline = @(& git -C $repoRoot status --porcelain=v1 --untracked-files=all)

# A file-level bound prevents wedges, but the default must not misclassify known, intentionally broad integration
# matrices. The changed-only suite creates fourteen isolated repositories and runs the full validator in each one;
# measured on this branch it needs about fourteen minutes alone and crossed fifteen minutes under normal four-way
# overlap. The cross-host conformance matrix normally takes about four minutes by itself but can exceed the generic
# five-minute bound while three other processes are active. The nested SC-012..015 proof matrix measured 543.1
# seconds alone, and the verification-plan end-to-end matrix measured 744.2 seconds alone; the pause/signoff
# matrices crossed five minutes in the independent registry. The baseline-hygiene matrix measured 225.4 seconds
# alone but crossed the generic five-minute bound under the four-way disk census; conformance measured 427.4
# seconds alone and likewise needs a nine-minute overlap margin. The changed-only matrix measured 1,333.9 seconds
# alone on the beta3 candidate, so its serial ceiling is 30 minutes. Keep exceptional ceilings explicit and reviewable
# instead of weakening the default for every other file.
$fileTimeoutOverrides = @{
    # PRED-BETA4-034: the real init and three real starts on a scratch project
    'tests\integration\crew-charter-ownership.tests.ps1' = 600
    'tests\bootstrap\Sc012to015Acceptance.Tests.ps1' = 900
    'tests\continuous-co-review\integration\verification-plan-end-to-end.Tests.ps1' = 1200
    'tests\continuous-co-review\unit\campaign-pause-wiring.Tests.ps1' = 600
    'tests\continuous-co-review\unit\continuous-co-review-navigator.Tests.ps1' = 600
    'tests\continuous-co-review\unit\degraded-evidence-gate.Tests.ps1' = 600
    'tests\continuous-co-review\unit\orchestrator-reviewer-integrity.Tests.ps1' = 600
    'tests\continuous-co-review\unit\recorded-run.Tests.ps1' = 600
    'tests\continuous-co-review\unit\review-campaign-verification.Tests.ps1' = 600
    'tests\continuous-co-review\unit\review-context-and-harvest-hardening.Tests.ps1' = 600
    'tests\continuous-co-review\unit\review-signoff-evidence-gate.Tests.ps1' = 600
    'tests\continuous-co-review\unit\review-target-port.Tests.ps1' = 600
    'tests\continuous-co-review\unit\reviewed-state-digest.Tests.ps1' = 600
    'tests\continuous-co-review\unit\signoff-gate-wiring.Tests.ps1' = 600
    'tests\continuous-co-review\unit\trunk-resolver.Tests.ps1' = 600
    'tests\continuous-co-review\unit\verification-plan-runner.Tests.ps1' = 900
    'tests\integration\validate-governance-changed-only.tests.ps1' = 1800
    'tests\integration\baseline-hygiene.tests.ps1' = 600
    'tests\integration\conformance-detection.tests.ps1' = 900
    'tests\continuous-co-review\unit\review-public-campaign-command.Tests.ps1' = 900
    # 202's message-identity suite measured 196 seconds alone and crossed the 420-second bound in the
    # four-way census on 56c8829f
    'tests\unit\message-identity.tests.ps1' = 600
    # 207 (E101): the beta42 census on 49f6425cb timed these two and validator-hardening-iteration2 (two files now, below) out at 420
    # seconds under the four-way overlap. deployed-engine-launch measured 469.6 seconds alone; E101 splits the slow suites.
    'tests\integration\validation-contract-lane.ps1' = 600
    'tests\unit\deployed-engine-launch.tests.ps1' = 900
    # 207 (E101, E107): the second beta42 census (dry run 49267989980) timed these out at 600 and 420 seconds. Alone
    # on a machine about half the runner's speed: 1,453.6 and 380.3 seconds. Both run validate-governance over a fixture
    # the same size as at beta41, so the validator itself is several times slower (E107). The maintainer's words of
    # 14:52 on 14 Dec 2026: "Yes, 1,800 s and 900 s (Recommended)".
    # devops/ci-speed: dry run 49865979968 stopped validator-hardening-iteration2 at 1,800 s in its sixth of nine validator
    # cases, so on that runner the whole file needed about 2,370 to 2,700 s. It is two files of equal length now, the
    # maintainer's "yes to all" of 16 Dec 2026. At that speed each needs at most about 1,350 s, 80 % of 1,700 s.
    # For beta45 they judge their closed fixtures again (-IncludeClosed). By estimate over-claim needs about 1,360 s on a
    # runner, 80 %, and approval-reuse up to about 1,310 s, 77 %. The maintainer's "yes" of 15:33 on 30 Dec 2026: 2,400 s.
    'tests\integration\validator-hardening-iteration2-approval-reuse.ps1' = 2400
    'tests\integration\validator-hardening-iteration2-over-claim.ps1' = 2400
    'tests\unit\overclaim-dirty-check-separator.tests.ps1' = 900
}

# These suites launch enough nested repositories/processes that overlapping them with three other
# files changes the thing being measured: Spec Kit init can fail transiently, process-containment
# tests can race machine-wide resources, and distribution-parity readers can observe another test's
# temporary deploy instead of the committed host surfaces. Keep the default parallel lane for the
# rest of the census, but drain it before each measured process-heavy or shared-surface suite and run
# that suite alone.
$serialRelativePaths = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
foreach ($relativePath in @(
        'tests\integration\validate-governance-changed-only.tests.ps1',
        'tests\unit\boundary-authorization-prompt-truth.tests.ps1',
        'tests\continuous-co-review\unit\isolated-task-launcher.Tests.ps1',
        'tests\bootstrap\HookRenderDedupe.Tests.ps1',
        'tests\integration\code-rules-skill-multihost.tests.ps1',
        'tests\integration\product-domain-multihost.tests.ps1',
        # 207 (E106): a wall-clock budget measures the machine when three other files share it - 838 ms alone,
        # 2,357 ms in the beta42 census on the same code; the fastest of five runs still fails under sustained load.
        'tests\integration\feature-018-render-budget.ps1')) {
    [void]$serialRelativePaths.Add($relativePath)
}

function Start-SweepFile {
    param([Parameter(Mandatory)]$File, [int]$Index)
    $kind = [string]$kindByPath[$File.FullName]
    $processArguments = if ($kind -ceq 'pester') {
        $quoted = $File.FullName.Replace("'", "''")
        # STRUCTURED FAILURE REPORTING - not a verbosity firehose.
        #
        # Measured 2026-09-02: 147 of 401 census files are Pester - 36.7% of this gate's subject set.
        # Every one of them ran with Output.Verbosity='None', so a failing Pester file produced ZERO
        # bytes on both streams and the census could report THAT it failed and never WHY. Two files in
        # the beta3 respin surfaced it; the share says the gate has been unable to explain a failure
        # across more than a third of the tree for its whole life.
        #
        # Verbosity is NOT raised to fix it. Detailed was measured against this: on a FAILING file it
        # emits 1866 bytes, mostly Pester banner, against PassThru's 557 that name the test and its
        # ErrorRecord; on a PASSING file it emits 1579 bytes against PassThru's ZERO - roughly 600KB of
        # noise per green run across 401 files. Silencing and flooding are the same failure: the reason
        # is unavailable either way.
        #
        # THE EXIT CODE COUNTS MORE THAN FAILED TESTS, and this is the false-green direction the
        # codebase already warns about. `FailedCount -gt 0` alone is a HOLE: a file that dies during
        # DISCOVERY - a parse error, a missing dot-sourced dependency, a throw before any Describe
        # body runs - defines zero tests, so FailedCount is 0 and the child exits 0. Measured:
        # a parse-error file and a throws-early file BOTH exited 0 under the count-only form.
        # That is strictly worse than the silence this fix removed - silence stops a publish and a
        # false green does not - and before -PassThru those files died loudly through Run.Exit.
        # A run is red unless tests were discovered AND none failed AND the run itself passed.
        # -PassThru returns a result object whose Failed entries carry their own ErrorRecord. Print
        # only those, keep the console silent, and propagate the exit code by hand since Run.Exit
        # would terminate before the reporting runs.
        $command = "Import-Module Pester -MinimumVersion 5.0 -Force; `$c=New-PesterConfiguration; `$c.Run.Path='$quoted'; `$c.Run.PassThru=`$true; `$c.Output.Verbosity='None'; `$r=Invoke-Pester -Configuration `$c; foreach (`$t in @(`$r.Failed)) { Write-Output ('FAILED: ' + `$t.ExpandedPath); if (`$t.ErrorRecord) { Write-Output ('  ' + (`$t.ErrorRecord | Out-String).Trim()) } }; exit ([int]((`$r.FailedCount -gt 0) -or (`$r.TotalCount -eq 0) -or (`$r.Result -ne 'Passed')))"
        $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command))
        @('-NoProfile', '-NonInteractive', '-EncodedCommand', $encoded)
    }
    else {
        # Run direct assertion scripts with the -File semantics promised by this runner's contract.
        # An invoked child script's `exit 1` returns control to a PowerShell wrapper, so wrapping it
        # and then issuing `exit 0` converts a real failure into a false green.
        $quotedFileArgument = '"{0}"' -f $File.FullName.Replace('"', '\"')
        @('-NoProfile', '-NonInteractive', '-File', $quotedFileArgument)
    }
    $token = '{0:D4}-{1}' -f $Index, ([guid]::NewGuid().ToString('N'))
    $stdout = Join-Path ([IO.Path]::GetTempPath()) "specrew-full-sweep-$token.out"
    $stderr = Join-Path ([IO.Path]::GetTempPath()) "specrew-full-sweep-$token.err"
    $start = Get-Date
    $relativePath = $File.FullName.Substring($repoRoot.Length + 1)
    $isSerial = $serialRelativePaths.Contains($relativePath)
    $timeoutSeconds = if ($fileTimeoutOverrides.ContainsKey($relativePath)) {
        [int]$fileTimeoutOverrides[$relativePath]
    }
    else { $PerFileTimeoutSeconds }
    $process = Start-Process pwsh -ArgumentList $processArguments `
        -WorkingDirectory $repoRoot -PassThru -NoNewWindow -RedirectStandardOutput $stdout -RedirectStandardError $stderr
    return [pscustomobject]@{
        index = $Index; file = $File; kind = $kind; process = $process; started = $start
        stdout = $stdout; stderr = $stderr; timeout_seconds = $timeoutSeconds; serial = $isSerial
    }
}

function Complete-SweepFile {
    param([Parameter(Mandatory)]$Running, [switch]$TimedOut)
    if ($TimedOut) {
        try { $Running.process.Kill($true) } catch { $null = $_ }
        try { $null = $Running.process.WaitForExit(5000) } catch { $null = $_ }
    }
    else { $Running.process.WaitForExit() }
    $output = ((Get-Content -LiteralPath $Running.stdout -Raw -ErrorAction SilentlyContinue) + "`n" +
        (Get-Content -LiteralPath $Running.stderr -Raw -ErrorAction SilentlyContinue))
    Remove-Item -LiteralPath $Running.stdout,$Running.stderr -Force -ErrorAction SilentlyContinue
    return [pscustomobject]@{
        index = $Running.index; path = $Running.file.FullName.Substring($repoRoot.Length + 1)
        kind = $Running.kind; status = if ($TimedOut) { 'timeout' } elseif ($Running.process.ExitCode -eq 0) { 'passed' } else { 'failed' }
        exit_code = if ($TimedOut) { $null } else { $Running.process.ExitCode }
        duration_seconds = ((Get-Date) - $Running.started).TotalSeconds
        output = $output
    }
}

$active = [Collections.Generic.List[object]]::new()
$results = [Collections.Generic.List[object]]::new()
$next = 0
while ($next -lt $files.Count -or $active.Count -gt 0) {
    while ($next -lt $files.Count -and $active.Count -lt $MaxParallel) {
        $nextRelativePath = $files[$next].FullName.Substring($repoRoot.Length + 1)
        $nextIsSerial = $serialRelativePaths.Contains($nextRelativePath)
        $serialIsRunning = @($active | Where-Object { $_.serial }).Count -gt 0
        if ($serialIsRunning -or ($nextIsSerial -and $active.Count -gt 0)) { break }
        $active.Add((Start-SweepFile -File $files[$next] -Index $next)) | Out-Null
        $next++
        if ($nextIsSerial) { break }
    }
    $progress = $false
    foreach ($running in @($active.ToArray())) {
        $timedOut = ((Get-Date) - $running.started).TotalSeconds -ge $running.timeout_seconds
        if ($running.process.HasExited -or $timedOut) {
            $result = Complete-SweepFile -Running $running -TimedOut:$timedOut
            $results.Add($result) | Out-Null
            $active.Remove($running) | Out-Null
            $progress = $true
            if ($result.status -cne 'passed') {
                Write-Host ("{0}: {1} ({2}, {3:N2}s)" -f $result.status.ToUpperInvariant(), $result.path, $result.kind, $result.duration_seconds) -ForegroundColor Red
            }
            elseif ($results.Count % 25 -eq 0) {
                Write-Host ("Progress: {0}/{1} named test files completed" -f $results.Count, $files.Count) -ForegroundColor DarkGray
            }
        }
    }
    if (-not $progress -and $active.Count -gt 0) { Start-Sleep -Milliseconds 100 }
}

$after = @(& git -C $repoRoot status --porcelain=v1 --untracked-files=all)
$contaminated = ($baseline -join "`n") -cne ($after -join "`n")
$failed = @($results | Where-Object status -cne 'passed')
$pesterCount = @($results | Where-Object kind -ceq 'pester').Count
$scriptCount = @($results | Where-Object kind -ceq 'script').Count
Write-Host ''
Write-Host ("Full PowerShell test sweep: files={0}, pester={1}, scripts={2}, failed={3}, caller_contaminated={4}" -f
        $files.Count, $pesterCount, $scriptCount, $failed.Count, $contaminated)
if ($heldTests.Count -gt 0) {
    Write-Host ("Held, not run ({0}; tests/support/test-census.ps1): {1}" -f $heldTests.Count, (@($heldTests | ForEach-Object { $_.Path }) -join ', '))
}
if ($contaminated) {
    Write-Host 'FAIL: the caller working-tree status changed during the sweep.' -ForegroundColor Red
    # NAME WHAT MOVED. This refusal used to report the class and stop, so the reader was told a file
    # changed and never which one - and the only way to find out was to re-run the whole hour-long
    # sweep while guessing. A refusal that names no reachable action is one this project has a rule
    # against; the sweep was exempt from it only because nobody had hit the branch until 2026-08-26.
    $before = [Collections.Generic.HashSet[string]]::new([string[]]$baseline, [StringComparer]::Ordinal)
    $now = [Collections.Generic.HashSet[string]]::new([string[]]$after, [StringComparer]::Ordinal)
    foreach ($line in @($after | Where-Object { -not $before.Contains($_) })) { Write-Host ("  appeared: {0}" -f $line) -ForegroundColor Red }
    foreach ($line in @($baseline | Where-Object { -not $now.Contains($_) })) { Write-Host ("  cleared:  {0}" -f $line) -ForegroundColor Red }
    Write-Host 'A file listed here was changed while the sweep ran - by a test, or by whatever else was working in this repo at the time.'
    exit 1
}
if ($failed.Count -gt 0) {
    # DIAGNOSTICS MUST OUTLIVE THE RUNNER (DRIFT-199-I003-022). This file used to be written to the
    # process temp directory and nothing uploaded it, so a failed release gate preserved a list of
    # filenames and not one reason - the 2026-08-31 census failure cost a full local reproduction to
    # learn WHY 23 files failed. Under Actions, write it to RUNNER_TEMP under a deterministic name so
    # the workflow can upload it as an artifact. Outside CI, keep the unique temp name so concurrent
    # local sweeps cannot overwrite each other.
    $reportPath = if (-not [string]::IsNullOrWhiteSpace($env:RUNNER_TEMP)) {
        Join-Path $env:RUNNER_TEMP 'specrew-full-sweep-failures.json'
    }
    else {
        Join-Path ([IO.Path]::GetTempPath()) ("specrew-full-sweep-failures-{0}.json" -f ([guid]::NewGuid().ToString('N')))
    }
    [IO.File]::WriteAllText($reportPath, ($failed | ConvertTo-Json -Depth 5), [Text.UTF8Encoding]::new($false))
    Write-Host 'Failed paths:' -ForegroundColor Red
    @($failed | Sort-Object path) | ForEach-Object { Write-Host ("  - {0}" -f $_.path) -ForegroundColor Red }
    Write-Host ("Full diagnostics: {0}" -f $reportPath) -ForegroundColor Red
    exit 1
}
Write-Host 'Full PowerShell test sweep: all named test files green.' -ForegroundColor Green
