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

-ShardIndex/-ShardCount run one deterministic part of the census, so the release gate can spread it over
several runners (devops/ci-speed). The default 1 of 1 is the whole census, unchanged. The partition is
taken before -ExcludeRelativePath, so excluding a file never moves another file to a different shard; the
union of all shards is the unsharded list and no file is in two shards
(tests/unit/full-sweep-shard-partition.tests.ps1). Held files are listed by shard 1 only.

Every run writes a per-file timing record (path, kind, status, seconds, shard): under Actions to
RUNNER_TEMP/specrew-full-sweep-timings.json, so the workflow can upload it, and elsewhere to a unique
temp file. It is the measured input for rebalancing the shards.
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 16)][int]$MaxParallel = 4,
    [ValidateRange(1, 3600)][int]$PerFileTimeoutSeconds = 300,
    [string[]]$ExcludeRelativePath = @(),
    [ValidateRange(1, 64)][int]$ShardIndex = 1,
    [ValidateRange(1, 64)][int]$ShardCount = 1,
    # Diagnostic trace (devops/ci-speed, E114): a TRACE line when each file starts and ends, with UTC time, whether
    # RUNNER_TEMP, the temp folder and the checkout still exist, and the count of live pwsh processes; and the last 40
    # lines of output of every file that does not pass. Changes no file, order or outcome.
    [switch]$TraceFiles,
    # The way back from longest first (devops/ci-speed): Path starts the files in path order with no limit on heavy files,
    # as before 16 Dec 2026. What each shard holds is the same either way.
    [ValidateSet('LongestFirst', 'Path')][string]$StartOrder = 'LongestFirst',
    # The key under HKEY_CURRENT_USER that Pester keeps on Windows. A parameter only so that a test can name its own.
    [ValidateNotNullOrEmpty()][string]$PesterRegistrySubKey = 'Software\Pester',
    [switch]$ListOnly
)
if ($ShardIndex -gt $ShardCount) {
    throw ("-ShardIndex {0} is outside -ShardCount {1}: shards are numbered 1 to {1}." -f $ShardIndex, $ShardCount)
}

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
# Every included, non-held file, BEFORE -ExcludeRelativePath: the shard partition below is taken over this
# list, so an exclusion removes a file from its own shard and moves nothing else.
$candidates = @($census |
        Where-Object { $_.Included -and -not $_.Held } |
        ForEach-Object {
            $item = Get-Item -LiteralPath (Join-Path $repoRoot $_.Path)
            $kindByPath[$item.FullName] = $_.Kind
            $item
        } |
        Sort-Object FullName)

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
#
# This table and the serial and price tables below name files with backslashes. Every lookup in them goes through
# Get-SweepTableKey, so a file is found on Linux too, where its path has forward slashes.
function Get-SweepTableKey {
    param([Parameter(Mandatory)][string] $FullName)
    return ($FullName.Substring($repoRoot.Length + 1) -replace '/', '\')
}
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
    # devops/ci-speed: dry run 49910714192 stopped start-command at 420 s. It needed about 530 s there, by estimate. It
    # and the other files that had reached 75 % of their limits in seven dry runs got limits that put their slowest
    # time at about 60 %: start-command, conformance-detection (774 s), codex-capture-line (357 s), review-loop-stops
    # (352 s), review-budget-loop (316 s), message-identity (720 s), overclaim-dirty-check-separator (676 s) and
    # git-path-reads-sweep (450 s). The maintainer's "1. YES" of 17 Dec 2026, for the census; the registry keeps its own.
    'tests\integration\start-command.ps1' = 900
    # devops/ci-speed: the beta43 dry run (50539755382) cut it at the default 420 s on a runner at about 1.48, after 47 of
    # its 60 checks, all passed; alone on a laptop 244 s. About 565 s on the slowest runner seen (1.56), by estimate.
    # The maintainer's "Yes, 900 s for this file (Recommended)" of about 00:10 on 20 Dec 2026.
    'tests\integration\workshop-question-marker.tests.ps1' = 900
    'tests\integration\codex-capture-line-agrees-with-record.tests.ps1' = 600
    # devops/ci-speed: 495 of 600 s in the beta44 release run. The maintainer's "OK for both" of 13:04 on 30 Dec 2026: 900 s.
    'tests\unit\review-loop-stops.Tests.ps1' = 900
    'tests\unit\review-budget-loop.Tests.ps1' = 600
    # devops/ci-speed: 207 grew it from 8 to 47 tests for beta44. About 295 s on a runner and 363 s at the most, by
    # estimate from laptop times of up to 263 s. The maintainer's "Raise to 600 s (Recommended)" of 22:47 on 24 Dec 2026.
    'tests\unit\review-stop-answers.Tests.ps1' = 600
    'tests\integration\conformance-detection.tests.ps1' = 1300
    'tests\continuous-co-review\unit\review-public-campaign-command.Tests.ps1' = 900
    # 202's message-identity suite measured 196 seconds alone and crossed the 420-second bound in the
    # four-way census on 56c8829f. devops/ci-speed: it took 473 of 600 s in the beta42 publish run, and about 540 to 565
    # on the slowest runner seen, by estimate. The maintainer's "yes to both" of 19:17 on 16 Dec 2026: 900 s. Then
    # 1,200 s, with the eight above.
    'tests\unit\message-identity.tests.ps1' = 1200
    # 207 (E101): the beta42 census on 49f6425cb timed this one, validation-contract-lane (no longer a census file)
    # and validator-hardening-iteration2 (two files now, below) out at 420 seconds under the four-way overlap.
    # deployed-engine-launch measured 469.6 seconds alone; E101 splits the slow suites.
    # devops/ci-speed: on the slowest runner seen (1.56) it needs about 819 s, verdict-pairing 380 s and
    # project-path-resolution-regression 346 s: 91, 90 and 82 % of their old limits of 900, 420 and 420 s.
    'tests\unit\deployed-engine-launch.tests.ps1' = 1400
    'tests\unit\verdict-pairing.Tests.ps1' = 700
    'tests\integration\project-path-resolution-regression.ps1' = 600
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
    'tests\unit\overclaim-dirty-check-separator.tests.ps1' = 1200
    # devops/ci-speed: in dry runs 1 to 4 these two files reached 90 and 84 % of their limits (378.3 and 350.9 of
    # 420 s). The maintainer chose 600 s on 16 Dec 2026: "Yes, raise the three (Recommended)". git-path-reads-sweep then
    # got 800 s, with the eight above. It took 728 of them in the first beta45 dry run (52741708189), beside
    # lifecycle-walk-layer1 on a slow runner, after 382 s for beta44. The maintainer's "yes" of about 14:27 on 30 Dec 2026
    # to raising it from 800 to 1,200 s.
    'tests\unit\git-path-reads-sweep.tests.ps1' = 1200
    'tests\unit\host-binding-match.tests.ps1' = 600
    # 340 of 420 s in dry run 49761161505, on the slowest runner seen. The same decision of 16 Dec 2026, 19:17: 600 s.
    'tests\integration\stale-state-detection.tests.ps1' = 600
    # devops/ci-speed: three whole-lifecycle walks that 207 added for beta45. On a Windows laptop they took 435 to about
    # 670 s, 559 s and 546 s against the default 420 s; not yet timed in a census. The same decision of 30 Dec 2026,
    # 13:04 ("OK for both"): 1,800 s each.
    'tests\integration\lifecycle-walk-layer1.tests.ps1' = 1800
    'tests\integration\lifecycle-walk-older-beta.tests.ps1' = 1800
    'tests\integration\lifecycle-walk-moved-conversation.tests.ps1' = 1800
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
        'tests\integration\feature-018-render-budget.ps1',
        # E111: the sequential double-fire case races the product's 5 s repeat window under runner load; serial until
        # the 207 fix measures the window from the run's end. Seen in dry run 49425946918 (antigravity, one after the
        # other: 2 keys, not 1). A placement change only; the suite keeps every assertion.
        'tests\unit\position-key-identity.Tests.ps1')) {
    [void]$serialRelativePaths.Add($relativePath)
}

# THE SHARD PARTITION (devops/ci-speed). One runner took 117 of its 120 minutes on the beta42 census, and each run
# timed out a different set of slow files under the four-way overlap; the census is split over several runners
# instead. The split is deterministic and depends only on the census, the two tables above and the price table below, never on
# -MaxParallel, -PerFileTimeoutSeconds or -ExcludeRelativePath, so every shard of one commit computes the same
# partition.
#
# Greedy, longest first: each file gets an estimated cost in wall-clock seconds of its shard, the files are taken in
# descending cost (then path), and each goes to the shard with the lowest total so far (ties to the lowest index).
# No per-file durations were recorded before this change, so the cost is a model: a file with a timeout override is
# a known-slow file and is estimated at half its ceiling, any other file at 45 seconds (603 files in about 113
# minutes at four-way overlap). A parallel file shares the runner with three others, so it costs a quarter of its
# duration; a serial file drains the window and costs its whole duration. The timing records each run writes are the
# measured input for replacing this model.
$shardPartitionWidth = 4
$shardDefaultSeconds = 45
# Limits were raised on 16 and 17 Dec 2026 and the placement was kept: priced at half their new limits, these files would
# reshuffle most of the census, and the first three alone put two more pairs of process-killing suites side by side.
# They keep the price they had before. W7's measured durations replace this table. The two halves of
# validator-hardening-iteration2 are priced at half the measured seconds of the file they came from (1,074 s).
$shardPriceSeconds = @{
    'tests\integration\validator-hardening-iteration2-approval-reuse.ps1' = 537
    'tests\integration\validator-hardening-iteration2-over-claim.ps1' = 537
    'tests\unit\deployed-engine-launch.tests.ps1' = 450
    'tests\unit\verdict-pairing.Tests.ps1' = 45
    'tests\integration\project-path-resolution-regression.ps1' = 45
    'tests\integration\start-command.ps1' = 45
    'tests\integration\codex-capture-line-agrees-with-record.tests.ps1' = 45
    'tests\unit\review-loop-stops.Tests.ps1' = 45
    'tests\unit\review-budget-loop.Tests.ps1' = 45
    'tests\unit\review-stop-answers.Tests.ps1' = 45
    'tests\integration\conformance-detection.tests.ps1' = 450
    'tests\unit\overclaim-dirty-check-separator.tests.ps1' = 450
    'tests\unit\git-path-reads-sweep.tests.ps1' = 45
    'tests\unit\host-binding-match.tests.ps1' = 45
    'tests\unit\message-identity.tests.ps1' = 300
    'tests\integration\stale-state-detection.tests.ps1' = 45
    'tests\integration\lifecycle-walk-layer1.tests.ps1' = 45
    'tests\integration\lifecycle-walk-older-beta.tests.ps1' = 45
    'tests\integration\lifecycle-walk-moved-conversation.tests.ps1' = 45
}
$shardTotals = [double[]]::new($ShardCount)
$shardByRelativePath = @{}
$costed = @($candidates | ForEach-Object {
        $relativePath = Get-SweepTableKey -FullName $_.FullName
        $seconds = if ($shardPriceSeconds.ContainsKey($relativePath)) { [double]$shardPriceSeconds[$relativePath] }
        elseif ($fileTimeoutOverrides.ContainsKey($relativePath)) { [double]$fileTimeoutOverrides[$relativePath] / 2 }
        else { [double]$shardDefaultSeconds }
        $cost = if ($serialRelativePaths.Contains($relativePath)) { $seconds } else { $seconds / $shardPartitionWidth }
        [pscustomobject]@{ RelativePath = $relativePath; Key = ($relativePath -replace '\\', '/'); Cost = $cost }
    })
foreach ($entry in @($costed | Sort-Object -Property @{ Expression = 'Cost'; Descending = $true }, @{ Expression = 'Key'; Descending = $false })) {
    $target = 0
    for ($shard = 1; $shard -lt $ShardCount; $shard++) { if ($shardTotals[$shard] -lt $shardTotals[$target]) { $target = $shard } }
    $shardTotals[$target] += $entry.Cost
    $shardByRelativePath[$entry.RelativePath] = $target + 1
}

$files = @($candidates | Where-Object {
        $relativePath = Get-SweepTableKey -FullName $_.FullName
        $shardByRelativePath[$relativePath] -eq $ShardIndex -and $excludedHere -notcontains ($relativePath -replace '\\', '/')
    })
# LONGEST FIRST (devops/ci-speed). The files used to start in path order, so a long file could start late, and a serial
# file behind it held the rest of the shard until it ended (dry run 49460597849: no file started for 17.3 minutes).
# Now the parallel files start in descending measured seconds, and the serial ones follow in the same way. Only the order
# changes: the partition above never reads these durations. They come from tests/support/census-durations.json, which
# tests/support/update-census-durations.ps1 builds from green runs; a file it does not list is ordered by the
# partition's own model. So the order is a function of the commit alone.
# AT MOST TWO HEAVY FILES AT ONCE. Longest first put the four heaviest files of a shard side by side, and in dry run
# 49865979968 they ran slower than that runner's speed explains. So a file of $heavyFileSeconds or more waits while
# $maxHeavyAtOnce such files run, and the next shorter file starts in its place (the dispatch loop below).
$heavyFileSeconds = 200
$maxHeavyAtOnce = 2
$heavyFiles = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$startSeconds = @{}
$censusDurationsPath = Join-Path $PSScriptRoot 'support/census-durations.json'
if (Test-Path -LiteralPath $censusDurationsPath -PathType Leaf) {
    $censusDurations = Get-Content -LiteralPath $censusDurationsPath -Raw | ConvertFrom-Json
    if ($null -eq $censusDurations.PSObject.Properties['files'] -or $null -eq $censusDurations.PSObject.Properties['built_from'] -or @($censusDurations.built_from).Count -eq 0) {
        throw 'tests/support/census-durations.json names no files or no runs it was built from; rebuild it with tests/support/update-census-durations.ps1.'
    }
    foreach ($property in $censusDurations.files.PSObject.Properties) { $startSeconds[$property.Name] = [double]$property.Value }
}
$serialKeys = @($serialRelativePaths | ForEach-Object { $_ -replace '\\', '/' })
if ($StartOrder -eq 'LongestFirst') {
    $files = @($files | ForEach-Object {
            $relativePath = Get-SweepTableKey -FullName $_.FullName
            $key = $relativePath -replace '\\', '/'
            $seconds = if ($startSeconds.ContainsKey($key)) { $startSeconds[$key] }
            elseif ($fileTimeoutOverrides.ContainsKey($relativePath)) { [double]$fileTimeoutOverrides[$relativePath] / 2 }
            else { [double]$shardDefaultSeconds }
            [pscustomobject]@{ File = $_; Key = $key; Serial = ($serialKeys -contains $key); Seconds = $seconds }
        } | Sort-Object -Property @{ Expression = 'Serial'; Descending = $false }, @{ Expression = 'Seconds'; Descending = $true }, @{ Expression = 'Key'; Descending = $false } |
            ForEach-Object {
                if (-not $_.Serial -and $_.Seconds -ge $heavyFileSeconds) { $null = $heavyFiles.Add($_.File.FullName) }
                $_.File
            })
}
$shardHeldTests = if ($ShardIndex -eq 1) { $heldTests } else { @() }

if ($ListOnly) {
    if ($ShardCount -gt 1) { Write-Output ('SHARD {0}/{1}' -f $ShardIndex, $ShardCount) }
    foreach ($file in $files) {
        Write-Output ('LIST {0} {1}' -f $kindByPath[$file.FullName], ($file.FullName.Substring($repoRoot.Length + 1) -replace '\\', '/'))
    }
    foreach ($entry in $shardHeldTests) { Write-Output ('HELD {0} {1}' -f $entry.Kind, $entry.Path) }
    Write-Output ('LIST-TOTAL {0}' -f $files.Count)
    Write-Output ('HELD-TOTAL {0}' -f @($shardHeldTests).Count)
    exit 0
}

$baseline = @(& git -C $repoRoot status --porcelain=v1 --untracked-files=all)

# PESTER'S REGISTRY KEY EXISTS BEFORE THE FIRST FILE STARTS (devops/ci-speed). On Windows, Pester looks for this key and
# creates it when it is missing, in two steps, and creating a key that exists is an error. On a fresh machine two Pester
# files that start together can both find no key, and the later one then breaks before its first case: the likely cause
# of the red file in dry run 49948722861. CreateSubKey opens or creates in one step, so a key that another process makes
# at the same moment is no error, and a key that exists keeps all it holds. Never New-Item -Force here: it deletes the
# key first.
if ($IsWindows) {
    try { [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($PesterRegistrySubKey).Dispose() }
    catch {
        Write-Host ("FAIL: the sweep could not open or create Pester's registry key HKCU:\{0}, so no file was run. {1}" -f $PesterRegistrySubKey, $_.Exception.Message)
        exit 1
    }
}

function Get-SweepTraceState {
    $runnerTempState = if ([string]::IsNullOrWhiteSpace($env:RUNNER_TEMP)) { 'unset' } else { [string](Test-Path -LiteralPath $env:RUNNER_TEMP -PathType Container) }
    $pwshCount = @(Get-Process -Name pwsh -ErrorAction SilentlyContinue).Count
    'runner_temp={0} temp={1} checkout={2} pwsh={3}' -f $runnerTempState,
        (Test-Path -LiteralPath ([IO.Path]::GetTempPath()) -PathType Container),
        (Test-Path -LiteralPath (Join-Path $repoRoot 'tests') -PathType Container), $pwshCount
}

function Start-SweepFile {
    param([Parameter(Mandatory)]$File, [int]$Index)
    $kind = [string]$kindByPath[$File.FullName]
    $token = '{0:D4}-{1}' -f $Index, ([guid]::NewGuid().ToString('N'))
    $caseLog = Join-Path ([IO.Path]::GetTempPath()) "specrew-full-sweep-$token.cases"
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
        #
        # A RUN THAT BREAKS OUTSIDE A CASE (devops/ci-speed, dry run 49948722861) fails its cases without an error record:
        # the error belongs to the file or to the block around them. Those errors are printed after the cases, the first
        # 20 lines of each, so that they stay inside the last lines the log shows. The exit code does not depend on it.
        #
        # CASE TIMES (devops/ci-speed). A silent file that is stopped at its limit used to show nothing, so slow and
        # stuck looked the same (dry run 49910714192). The child notes when each case starts and ends in a file of its
        # own, and the sweep reads it only for a file that fails or times out. The child's stdout and stderr are not
        # touched. The notes come through the plugin hook Pester keeps for the VS Code runner. Pester warns that the
        # hook may change, and it runs before Pester fills in the case's result, so the error record gives the word here;
        # a case without a path is not noted, and one without an error record ends as Unknown, so a changed hook shows.
        # Nothing depends on the hook: every step swallows its own error, and without the hook the file
        # runs as before and the sweep says that no case was noted.
        $caseHook = 'try { $n = { param($Mark, $Test, $Result) try { if (-not ($Test.Path -join '''')) { return }; [IO.File]::AppendAllText(''CASELOG'', (@($Mark, [DateTime]::UtcNow.ToString(''o''), $Result, ($Test.Path -join ''.''), (@($Test.ExpandedPath, ($Test.Path -join ''.'')) | Where-Object { $_ } | Select-Object -First 1)) -replace ''\s+'', '' '' -join "`t") + "`n") } catch { $null = $_ } }.GetNewClosure(); ' +
            '$s = { param($Context) try { & $n ''S'' $Context.Test '''' } catch { $null = $_ } }.GetNewClosure(); $e = { param($Context) try { $x = @($Context.Test.ErrorRecord | Where-Object { $_ }); & $n ''E'' $Context.Test $(if ($Context.Test.Skip) { ''Skipped'' } elseif ($null -eq $Context.Test.PSObject.Properties[''ErrorRecord'']) { ''Unknown'' } elseif ($x.Count -eq 0) { ''Passed'' } elseif ([string]$x[0].FullyQualifiedErrorId -match ''^PesterTest(Skipped|Inconclusive|Pending)'') { ''Skipped'' } else { ''Failed'' }) } catch { $null = $_ } }.GetNewClosure(); ' +
            '& (Get-Module Pester) { param($s, $e) $script:additionalPlugins = @(New-PluginObject -Name ''SpecrewCaseTimes'' -EachTestSetupStart $s -EachTestTeardownEnd $e) } $s $e } catch { $null = $_ }; '
        $caseHook = $caseHook.Replace('CASELOG', $caseLog.Replace("'", "''"))
        $command = "Import-Module Pester -MinimumVersion 5.0 -Force; $caseHook`$c=New-PesterConfiguration; `$c.Run.Path='$quoted'; `$c.Run.PassThru=`$true; `$c.Output.Verbosity='None'; `$r=Invoke-Pester -Configuration `$c; foreach (`$t in @(`$r.Failed)) { Write-Output ('FAILED: ' + `$t.ExpandedPath); if (`$t.ErrorRecord) { Write-Output ('  ' + (`$t.ErrorRecord | Out-String).Trim()) } }; try { foreach (`$b in @(`$r.FailedContainers) + @(`$r.FailedBlocks)) { foreach (`$x in @(`$b.ErrorRecord)) { if (`$x) { Write-Output ('BROKEN OUTSIDE A CASE: ' + `$b); (`$x | Out-String).Trim() -split '\r?\n' | Select-Object -First 20 | ForEach-Object { Write-Output ('  ' + `$_) } } } } } catch { `$null = `$_ }; exit ([int]((`$r.FailedCount -gt 0) -or (`$r.TotalCount -eq 0) -or (`$r.Result -ne 'Passed')))"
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
    $stdout = Join-Path ([IO.Path]::GetTempPath()) "specrew-full-sweep-$token.out"
    $stderr = Join-Path ([IO.Path]::GetTempPath()) "specrew-full-sweep-$token.err"
    $start = Get-Date
    $relativePath = Get-SweepTableKey -FullName $File.FullName
    $isSerial = $serialRelativePaths.Contains($relativePath)
    $timeoutSeconds = if ($fileTimeoutOverrides.ContainsKey($relativePath)) {
        [int]$fileTimeoutOverrides[$relativePath]
    }
    else { $PerFileTimeoutSeconds }
    if ($TraceFiles) {
        Write-Host ('TRACE start {0:yyyy-MM-ddTHH:mm:ss.fffZ} {1} {2}' -f [DateTime]::UtcNow, ($relativePath -replace '\\', '/'), (Get-SweepTraceState))
    }
    $process = Start-Process pwsh -ArgumentList $processArguments `
        -WorkingDirectory $repoRoot -PassThru -NoNewWindow -RedirectStandardOutput $stdout -RedirectStandardError $stderr
    return [pscustomobject]@{
        index = $Index; file = $File; kind = $kind; process = $process; started = $start
        stdout = $stdout; stderr = $stderr; timeout_seconds = $timeoutSeconds; serial = $isSerial; case_log = $caseLog
    }
}

# The cases of one Pester file, as its child noted them: one line per ended case, then the cases without an end. Cases
# run one after the other, so only the last of those, in a file that was stopped, can have been running.
function Get-SweepCaseTimes {
    param([Parameter(Mandatory)]$Running, [switch]$TimedOut)
    if ($Running.kind -cne 'pester') { return }
    $origin = $Running.started.ToUniversalTime()
    $now = [DateTime]::UtcNow
    $open = [Collections.Generic.List[object]]::new()
    foreach ($line in @(Get-Content -LiteralPath $Running.case_log -ErrorAction SilentlyContinue)) {
        # The path as written pairs an end with its start: a case made from a template has its own name only at the end.
        $mark, $stamp, $caseResult, $path, $name = ([string]$line) -split "`t", 5
        $at = [DateTime]::MinValue
        if (-not [DateTime]::TryParse($stamp, [cultureinfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind, [ref]$at)) { continue }
        if ($mark -ceq 'S') { $open.Add([pscustomobject]@{ Path = $path; Name = $name; At = $at }); continue }
        if ($mark -cne 'E') { continue }
        $begun = @($open | Where-Object { $_.Path -ceq $path }) | Select-Object -Last 1
        if ($null -eq $begun) { continue }
        $null = $open.Remove($begun)
        [string]::Format([cultureinfo]::InvariantCulture, 'ended at {0:F1} s, took {1:F1} s: {2} {3}', ($at - $origin).TotalSeconds, ($at - $begun.At).TotalSeconds, $caseResult, $name)
    }
    for ($i = 0; $i -lt $open.Count; $i++) {
        $case = $open[$i]
        if (-not $TimedOut -or $i -lt $open.Count - 1) {
            [string]::Format([cultureinfo]::InvariantCulture, 'started at {0:F1} s, no end was noted: {1}', ($case.At - $origin).TotalSeconds, $case.Name)
            continue
        }
        [string]::Format([cultureinfo]::InvariantCulture, 'started at {0:F1} s, still running {1:F1} s later: {2}', ($case.At - $origin).TotalSeconds, ($now - $case.At).TotalSeconds, $case.Name)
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
    [string[]]$caseTimes = @(if ($TimedOut -or $Running.process.ExitCode -ne 0) { Get-SweepCaseTimes -Running $Running -TimedOut:$TimedOut })
    Remove-Item -LiteralPath $Running.stdout,$Running.stderr,$Running.case_log -Force -ErrorAction SilentlyContinue
    return [pscustomobject]@{
        index = $Running.index; path = $Running.file.FullName.Substring($repoRoot.Length + 1)
        kind = $Running.kind; status = if ($TimedOut) { 'timeout' } elseif ($Running.process.ExitCode -eq 0) { 'passed' } else { 'failed' }
        exit_code = if ($TimedOut) { $null } else { $Running.process.ExitCode }
        duration_seconds = ((Get-Date) - $Running.started).TotalSeconds
        output = $output
        case_times = $caseTimes
    }
}

$active = [Collections.Generic.List[object]]::new()
$results = [Collections.Generic.List[object]]::new()
$pending = [Collections.Generic.List[object]]::new()
foreach ($file in $files) { $pending.Add($file) }
$startedCount = 0
while ($pending.Count -gt 0 -or $active.Count -gt 0) {
    while ($pending.Count -gt 0 -and $active.Count -lt $MaxParallel) {
        # The first pending file that may start now. A heavy file waits for a place among the heavy ones and is passed
        # over, never dropped: with nothing running it is the first again. Serial files come last in the order and need
        # an empty runner, and a waiting heavy file means a heavy one is running, so none starts in its place.
        $heavyRunning = @($active | Where-Object { $heavyFiles.Contains($_.file.FullName) }).Count
        $pick = 0
        while ($pick -lt $pending.Count -and $heavyRunning -ge $maxHeavyAtOnce -and $heavyFiles.Contains($pending[$pick].FullName)) { $pick++ }
        if ($pick -ge $pending.Count) { break }
        $nextFile = $pending[$pick]
        $nextIsSerial = $serialRelativePaths.Contains((Get-SweepTableKey -FullName $nextFile.FullName))
        $serialIsRunning = @($active | Where-Object { $_.serial }).Count -gt 0
        if ($serialIsRunning -or ($nextIsSerial -and $active.Count -gt 0)) { break }
        $pending.RemoveAt($pick)
        $active.Add((Start-SweepFile -File $nextFile -Index $startedCount)) | Out-Null
        $startedCount++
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
            if ($TraceFiles) {
                Write-Host ('TRACE end {0:yyyy-MM-ddTHH:mm:ss.fffZ} {1} {2} {3:N2}s exit={4} {5}' -f [DateTime]::UtcNow, ($result.path -replace '\\', '/'),
                    $result.status, $result.duration_seconds, $(if ($null -eq $result.exit_code) { 'none' } else { $result.exit_code }), (Get-SweepTraceState))
                if ($result.status -cne 'passed') {
                    Write-Host ('----- {0}: last 40 lines -----' -f ($result.path -replace '\\', '/'))
                    @([string]$result.output -split "`r?`n") | Select-Object -Last 40 | ForEach-Object { Write-Host "  $_" }
                    Write-Host '-------------------------'
                }
            }
            if ($result.status -cne 'passed') {
                Write-Host ("{0}: {1} ({2}, {3:N2}s)" -f $result.status.ToUpperInvariant(), $result.path, $result.kind, $result.duration_seconds) -ForegroundColor Red
                if ($result.kind -ceq 'pester') {
                    $caseLines = @($result.case_times)
                    if ($caseLines.Count -eq 0) { Write-Host ('  {0}: no case started, or Pester noted none' -f ($result.path -replace '\\', '/')) }
                    if ($caseLines.Count -gt 40) { Write-Host ('  {0} earlier cases are in the failures file' -f ($caseLines.Count - 40)) }
                    $caseLines | Select-Object -Last 40 | ForEach-Object { Write-Host "  $_" }
                }
            }
            elseif ($results.Count % 25 -eq 0) {
                Write-Host ("Progress: {0}/{1} named test files completed" -f $results.Count, $files.Count) -ForegroundColor DarkGray
            }
        }
    }
    if (-not $progress -and $active.Count -gt 0) { Start-Sleep -Milliseconds 100 }
}

# THE TIMING RECORD, written on every run, green or red: the measured per-file durations the shard partition above
# only models. Under Actions it goes to RUNNER_TEMP under a fixed name for the workflow to upload; elsewhere to a
# unique temp name, so concurrent local sweeps cannot overwrite each other.
$timingPath = if (-not [string]::IsNullOrWhiteSpace($env:RUNNER_TEMP)) {
    Join-Path $env:RUNNER_TEMP 'specrew-full-sweep-timings.json'
}
else {
    Join-Path ([IO.Path]::GetTempPath()) ("specrew-full-sweep-timings-{0}.json" -f ([guid]::NewGuid().ToString('N')))
}
$timingRecord = [ordered]@{
    shard_index = $ShardIndex; shard_count = $ShardCount; max_parallel = $MaxParallel
    files = @($results | Sort-Object -Property @{ Expression = 'duration_seconds'; Descending = $true } | ForEach-Object {
            [ordered]@{
                path = ($_.path -replace '\\', '/'); kind = $_.kind; status = $_.status
                seconds = [math]::Round($_.duration_seconds, 1); serial = $serialRelativePaths.Contains(($_.path -replace '/', '\'))
            }
        })
}
[IO.File]::WriteAllText($timingPath, ($timingRecord | ConvertTo-Json -Depth 5), [Text.UTF8Encoding]::new($false))
Write-Host ("Per-file timings: {0}" -f $timingPath)

$after = @(& git -C $repoRoot status --porcelain=v1 --untracked-files=all)
$contaminated = ($baseline -join "`n") -cne ($after -join "`n")
$failed = @($results | Where-Object status -cne 'passed')
$pesterCount = @($results | Where-Object kind -ceq 'pester').Count
$scriptCount = @($results | Where-Object kind -ceq 'script').Count
Write-Host ''
Write-Host ("Full PowerShell test sweep{5}: files={0}, pester={1}, scripts={2}, failed={3}, caller_contaminated={4}" -f
        $files.Count, $pesterCount, $scriptCount, $failed.Count, $contaminated, $(if ($ShardCount -gt 1) { " (shard $ShardIndex of $ShardCount)" } else { '' }))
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
# A green run writes no failures file, so one at the fixed CI name was left by something else - a nested fixture sweep
# that inherited this RUNNER_TEMP - and would be uploaded as this run's. Remove it (devops/ci-speed, dry run
# 49431700282). The suites that run the sweep give their fixtures a RUNNER_TEMP of their own; this is the belt.
if (-not [string]::IsNullOrWhiteSpace($env:RUNNER_TEMP)) {
    Remove-Item -LiteralPath (Join-Path $env:RUNNER_TEMP 'specrew-full-sweep-failures.json') -Force -ErrorAction SilentlyContinue
}
Write-Host 'Full PowerShell test sweep: all named test files green.' -ForegroundColor Green
