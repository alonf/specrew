$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# F-198 / T048: synchronous application service over target/harness/runtime/store/clock ports.
# One call performs at most one external invocation; it never schedules background work or retries a
# provider invisibly. Fixture ports are executable foundation proof, not production-support claims.

if (-not (Get-Command -Name 'Invoke-ReviewResultIngress' -ErrorAction SilentlyContinue)) { . (Join-Path $PSScriptRoot 'review-result-ingestor.ps1') }
if (-not (Get-Command -Name 'New-GitReviewTargetSnapshot' -ErrorAction SilentlyContinue)) { . (Join-Path $PSScriptRoot 'review-target-port.ps1') }
if (-not (Get-Command -Name 'Get-ContinuousCoReviewAuthorityDecision' -ErrorAction SilentlyContinue)) { . (Join-Path $PSScriptRoot 'review-authority-cutover.ps1') }
if (-not (Get-Command -Name 'New-ReviewProgressEvent' -ErrorAction SilentlyContinue)) { . (Join-Path $PSScriptRoot 'review-progress-projection.ps1') }
if (-not (Get-Command -Name 'Resolve-ContinuousCoReviewDesignContextSelection' -ErrorAction SilentlyContinue)) { . (Join-Path $PSScriptRoot 'review-design-context.ps1') }
if (-not (Get-Command -Name 'New-ReviewRunRecoveryFact' -ErrorAction SilentlyContinue)) { . (Join-Path $PSScriptRoot 'review-run-reconciler.ps1') }
# HARD dependency: the ONE path-identity primitive. Guarded on a name unique to it, never on a name
# a same-named duplicate could satisfy (DRIFT-198-I009-027).
if (-not (Get-Command -Name 'Get-ContinuousCoReviewPathCaseSensitive' -ErrorAction SilentlyContinue)) { . (Join-Path $PSScriptRoot 'path-identity.ps1') }

function New-ReviewSystemClockPort {
    return [pscustomobject]@{
        kind = 'system'
        utc_now = { [DateTimeOffset]::UtcNow.ToString('o') }
        monotonic_ms = { [Environment]::TickCount64 }
    }
}

function New-ReviewFixtureClockPort {
    param([string[]]$UtcValues = @('2026-07-16T00:00:00Z'), [long[]]$MonotonicValues = @(0, 1000))
    $utcQueue = [Collections.Generic.Queue[string]]::new(); foreach ($value in $UtcValues) { $utcQueue.Enqueue($value) }
    $monoQueue = [Collections.Generic.Queue[long]]::new(); foreach ($value in $MonotonicValues) { $monoQueue.Enqueue($value) }
    $utcState = [pscustomobject]@{ queue = $utcQueue; last = $UtcValues[-1] }
    $monoState = [pscustomobject]@{ queue = $monoQueue; last = $MonotonicValues[-1] }
    $utc = { if ($utcState.queue.Count -gt 0) { $utcState.last = $utcState.queue.Dequeue() }; return $utcState.last }.GetNewClosure()
    $mono = { if ($monoState.queue.Count -gt 0) { $monoState.last = $monoState.queue.Dequeue() }; return [long]$monoState.last }.GetNewClosure()
    return [pscustomobject]@{ kind = 'fixture'; utc_now = $utc; monotonic_ms = $mono }
}

function Read-ReviewClockUtc { param([Parameter(Mandatory)]$ClockPort); return [string](& $ClockPort.utc_now) }
function Read-ReviewClockMonotonic { param([Parameter(Mandatory)]$ClockPort); return [long](& $ClockPort.monotonic_ms) }

function ConvertTo-ReviewObservedTimestampString {
    param([AllowNull()]$Value)
    if ($Value -is [datetime]) { return ([DateTimeOffset]$Value).ToUniversalTime().ToString('o') }
    if ($Value -is [datetimeoffset]) { return ([DateTimeOffset]$Value).ToUniversalTime().ToString('o') }
    return [string]$Value
}

function Write-ReviewOrchestrationProgress {
    param(
        [AllowNull()][scriptblock]$Sink,
        [Parameter(Mandatory)]$ClockPort,
        [Parameter(Mandatory)][string]$CampaignId,
        [Parameter(Mandatory)][string]$RunId,
        [Parameter(Mandatory)][string]$Stage,
        [string]$Message,
        [AllowNull()]$ProcessTreeLive,
        [AllowNull()]$OutputActivity,
        [AllowNull()]$ValidatedFindingCount,
        [ValidateRange(0, 86400000)][long]$ElapsedMilliseconds = 0,
        [ValidateRange(1, 7200)][int]$TimeoutSeconds = 900,
        [AllowNull()]$Usage
    )
    if ($null -eq $Sink) { return }
    try {
        $event = New-ReviewProgressEvent -CampaignId $CampaignId -RunId $RunId -Stage $Stage -ObservedAt (Read-ReviewClockUtc -ClockPort $ClockPort) `
            -ElapsedMilliseconds $ElapsedMilliseconds -TimeoutSeconds $TimeoutSeconds -Message $Message -ProcessTreeLive $ProcessTreeLive `
            -OutputActivity $OutputActivity -ValidatedFindingCount $ValidatedFindingCount -Usage $Usage
        # Progress is side-channel information. Never let a sink's return values join the runtime adapter's
        # pipeline and change the shape of the authority-bearing result.
        $null = & $Sink $event
    }
    catch {
        # Progress is informational. A renderer/collector failure cannot change review authority,
        # spend, containment, or terminal publication.
        $null = $_
    }
}

function New-ReviewRunStateFact {
    param([string]$CampaignId, [string]$RunId, [string]$TargetDigest, [string]$HarnessId, [string]$State)
    return [pscustomobject][ordered]@{ schema_version = '1.0'; campaign_id = $CampaignId; run_id = $RunId; target_digest = $TargetDigest; harness_id = $HarnessId; state = $State }
}

function New-GitReviewTargetPort {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$OriginRepo,
        [string]$ExternalRoot,
        [AllowEmptyCollection()][string[]]$ExcludedPathPatterns = @()
    )
    # Capture CommandInfo objects as well as values. A PowerShell closure is backed by a dynamic
    # module and cannot otherwise resolve private functions from the module that constructed it.
    $prepareCommand = Get-Command -Name 'New-GitReviewTargetSnapshot' -CommandType Function
    $currentnessCommand = Get-Command -Name 'Test-GitReviewTargetCurrentness' -CommandType Function
    $integrityCommand = Get-Command -Name 'Test-GitReviewTargetSnapshotIntegrity' -CommandType Function
    $protectCommand = Get-Command -Name 'Enable-ReviewTargetReadOnlyProtection' -CommandType Function
    $unprotectCommand = Get-Command -Name 'Disable-ReviewTargetReadOnlyProtection' -CommandType Function
    $disposeCommand = Get-Command -Name 'Remove-GitReviewTargetSnapshot' -CommandType Function
    $prepare = {
        param($runId)
        & $prepareCommand -OriginRepo $OriginRepo -RunId $runId -ExternalRoot $ExternalRoot -ExcludedPathPatterns $ExcludedPathPatterns
    }.GetNewClosure()
    $currentness = { param($snapshot) & $currentnessCommand -Snapshot $snapshot }.GetNewClosure()
    $integrity = { param($snapshot) & $integrityCommand -Snapshot $snapshot }.GetNewClosure()
    $protect = { param($snapshot, $externalWritablePath) & $protectCommand -Snapshot $snapshot -ExternalWritablePath $externalWritablePath }.GetNewClosure()
    $unprotect = { param($snapshot, $lease) & $unprotectCommand -Snapshot $snapshot -Lease $lease }.GetNewClosure()
    $dispose = { param($snapshot) & $disposeCommand -Snapshot $snapshot }.GetNewClosure()
    return [pscustomobject]@{ kind = 'git'; prepare = $prepare; currentness = $currentness; integrity = $integrity; protect = $protect; unprotect = $unprotect; dispose = $dispose }
}

function New-ReviewFixtureTargetPort {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$SnapshotPath,
        [string]$TargetDigest = 'fixture-digest',
        [ValidateSet('current', 'snapshot-moved', 'unknown')][string]$Currentness = 'current',
        [bool]$IntegrityPass = $true,
        [string[]]$IntegrityChangedPaths = @()
    )
    $suppressionEnvironment = Get-ReviewTargetSuppressionEnvironment
    $prepare = { param($runId) [pscustomobject]@{ schema_version = '1.0'; target_kind = 'fixture'; run_id = $runId; target_digest = $TargetDigest; snapshot_path = $SnapshotPath; workspace_root = $SnapshotPath; origin_repo = $null; suppression_environment = $suppressionEnvironment } }.GetNewClosure()
    $checkCurrentness = { param($snapshot) [pscustomobject]@{ classification = $Currentness; exact = ($Currentness -ceq 'current'); reason = 'fixture-currentness' } }.GetNewClosure()
    $checkIntegrity = { param($snapshot) [pscustomobject]@{ intact = $IntegrityPass; classification = $(if ($IntegrityPass) { 'intact' } else { 'snapshot-tampered' }); changed_paths = @($IntegrityChangedPaths) } }.GetNewClosure()
    $protect = { param($snapshot, $externalWritablePath) [pscustomobject]@{ ok = $true; reason = 'fixture-read-only'; lease = $null } }
    $unprotect = { param($snapshot, $lease) [pscustomobject]@{ ok = $true; reason = 'fixture-read-only-removed' } }
    $dispose = { param($snapshot) [pscustomobject]@{ removed = $true; failure_reason = $null } }
    return [pscustomobject]@{ kind = 'fixture'; prepare = $prepare; currentness = $checkCurrentness; integrity = $checkIntegrity; protect = $protect; unprotect = $unprotect; dispose = $dispose }
}

function New-ReviewFixtureHarnessPort {
    [CmdletBinding()]
    param(
        [string]$HarnessId = 'fixture-harness',
        [bool]$PreflightPass = $true,
        [AllowNull()]$Candidate,
        [string]$RawCandidate
    )
    $preflight = { param($invocation) [pscustomobject]@{ ok = $PreflightPass; reason = $(if ($PreflightPass) { 'fixture-ready' } else { 'fixture-harness-unavailable' }) } }.GetNewClosure()
    $invoke = {
        param($invocation, $environment)
        if ($null -ne $Candidate) { $json = $Candidate | ConvertTo-Json -Depth 20 -Compress; [IO.File]::WriteAllText([string]$invocation.candidate_result_path, $json, [Text.UTF8Encoding]::new($false)) }
        elseif (-not [string]::IsNullOrEmpty($RawCandidate)) { [IO.File]::WriteAllText([string]$invocation.candidate_result_path, $RawCandidate, [Text.UTF8Encoding]::new($false)) }
        return [pscustomobject]@{ exit_code = 0; output_activity = $true; suppression_observed = [string]$environment.SPECREW_REFOCUS_DISABLE }
    }.GetNewClosure()
    return [pscustomobject]@{ id = $HarnessId; preflight = $preflight; invoke = $invoke }
}

function New-ReviewFixtureRuntimePort {
    [CmdletBinding()]
    param(
        [bool]$PreflightPass = $true,
        [ValidateSet('completed', 'launch-failed', 'timed-out', 'terminated', 'containment-violated', 'abandoned')][string]$Outcome = 'completed',
        [bool]$TerminationVerified = $true,
        [ValidateSet('verified', 'violated', 'unknown')][string]$Containment = 'verified',
        [string]$FailureReason,
        [AllowNull()]$Usage
    )
    $preflight = { param($invocation) [pscustomobject]@{ ok = $PreflightPass; reason = $(if ($PreflightPass) { 'fixture-runtime-ready' } else { 'fixture-runtime-unavailable' }) } }.GetNewClosure()
    $invoke = {
        param($harness, $invocation, $onStarted, $environment, $progress)
        if ($Outcome -ceq 'launch-failed') { return [pscustomobject]@{ runtime_outcome = 'launch-failed'; termination_verified = $true; containment = 'unknown'; failure_reason = $(if ($FailureReason) { $FailureReason } else { 'fixture launch failed' }); process_tree_live = $false; output_activity = $false } }
        $null = & $onStarted ([pscustomobject][ordered]@{
            schema_version = '1.0'; runtime_id = 'fixture-runtime'; platform = 'fixture'; containment_kind = 'fixture'
            containment_id = 'fixture-contained-process'; process_id = $PID
            process_started_at = (Get-Process -Id $PID).StartTime.ToUniversalTime().ToString('o')
        })
        if ($null -ne $progress) { try { $null = & $progress ([pscustomobject]@{ process_tree_live = $true; output_activity = $false }) } catch { $null = $_ } }
        $harnessResult = & $harness.invoke $invocation $environment
        return [pscustomobject]@{
            runtime_outcome = $Outcome; termination_verified = $TerminationVerified; containment = $Containment
            failure_reason = $FailureReason; process_tree_live = (-not $TerminationVerified); output_activity = [bool]$harnessResult.output_activity
            usage = $Usage
        }
    }.GetNewClosure()
    $recover = {
        param($receipt)
        $valid = $null -ne $receipt -and [string]$receipt.runtime_id -ceq 'fixture-runtime' -and [string]$receipt.containment_kind -ceq 'fixture'
        return [pscustomobject]@{ termination_verified = $valid; containment = $(if ($valid) { 'verified' } else { 'unknown' }); process_tree_live = $false; failure_reason = $(if ($valid) { $null } else { 'fixture-recovery-receipt-mismatch' }) }
    }
    return [pscustomobject]@{ id = 'fixture-runtime'; platform = 'fixture'; containment = 'fixture'; preflight = $preflight; invoke = $invoke; recover = $recover }
}

function New-ReviewFixtureVerificationPort {
    # Explicit test port: orchestration fixtures that are not exercising FR-048 can keep their
    # synthetic target digest without inventing a Git repository or a provider command.
    $execute = {
        param($snapshot)
        return [pscustomobject]@{
            ok = $true; reason = 'fixture-verification-ready'; state = 'fixture'
            review_scope_suffix = ''; command_count = 0; evidence_count = 0
        }
    }
    return [pscustomobject]@{ kind = 'fixture'; execute = $execute }
}

function Get-ReviewCampaignVerificationSupportManifest {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Snapshot)

    # The reviewer snapshot is intentionally the machinery-stripped canonical digest tree. Project
    # verification is different: release/distribution checks may legitimately need committed Specrew
    # mirrors and governance configuration. Stage only TRACKED machinery from the snapshot's pinned
    # origin commit, never the origin working tree, and remove it again before harness preflight.
    foreach ($name in @('snapshot_path', 'origin_head_before', 'machinery_paths_sha256')) {
        if (-not $Snapshot.PSObject.Properties[$name] -or [string]::IsNullOrWhiteSpace([string]$Snapshot.$name)) {
            return [pscustomobject]@{ commit = ''; paths = @(); files = @() }
        }
    }

    $snapshotPath = [IO.Path]::GetFullPath([string]$Snapshot.snapshot_path)
    $commit = [string]$Snapshot.origin_head_before
    # VOCABULARY CAPTURE (T066 attempt 06 finding f2): the digest resolver already
    # performed the one live marker/host scan that defines reviewable content. The
    # target port freezes that exact normalized vocabulary and currentness-binds its
    # hash. Verification reuses it without a second origin scan; only FILE CONTENT is
    # read from the pinned commit.
    $frozenPaths = Get-ContinuousCoReviewOrdinalUniquePath -Path @($Snapshot.machinery_paths |
            ForEach-Object { ([string]$_ -replace '\\', '/').Trim('/') })
    $pathBytes = [Text.Encoding]::UTF8.GetBytes(($frozenPaths -join "`n"))
    $pathHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($pathBytes)).ToLowerInvariant()
    if ($pathHash -cne [string]$Snapshot.machinery_paths_sha256) {
        throw 'verification-support-machinery-vocabulary-binding-mismatch'
    }
    $paths = @($frozenPaths | Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and $_ -cne '.git' })
    if ($paths.Count -eq 0) { return [pscustomobject]@{ commit = $commit; paths = @(); files = @() } }

    $files = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    for ($offset = 0; $offset -lt $paths.Count; $offset += 80) {
        $end = [Math]::Min($offset + 80, $paths.Count) - 1
        # LITERAL pathspecs for the same reason as the restore below: a machinery identity holding
        # glob metacharacters must not select unrelated tracked source into the support manifest.
        $chunk = @($paths[$offset..$end] | ForEach-Object { ConvertTo-ContinuousCoReviewLiteralPathspec -Path $_ })
        $listed = @(Get-GitReviewTargetTreeEntries -WorkingDirectory $snapshotPath -TreeId $commit -Pathspec $chunk)
        foreach ($entry in $listed) {
            # Verification support is controller scaffolding, not product source. Never
            # materialize a symlink from it into the otherwise-contained verification copy.
            if ([string]$entry.mode -ceq '120000') { continue }
            # git's path as it is - never rewritten or trimmed: a backslash in it is part of a file's name, and a rewrite
            # named a different file to restore and delete (feature 207 round 5 sweep, the backslash group).
            $normalized = [string]$entry.path
            if ([string]::IsNullOrEmpty($normalized)) { continue }
            # The selected plan is captured independently from current origin bytes,
            # hash-bound by the target port, and already materialized in the snapshot.
            # It is controller input, not pinned support to overwrite or remove.
            if ($normalized -ceq '.specrew/verification-plan.json') { continue }
            # Path.Combine, not Join-Path: off Windows the PowerShell path cmdlets turn a backslash in a name into '/'.
            $full = [IO.Path]::GetFullPath([IO.Path]::Combine($snapshotPath, $normalized))
            if (-not (Test-ReviewTargetPathUnderRoot -Path $full -Root $snapshotPath)) { throw "verification-support-path-unsafe:$normalized" }
            $null = $files.Add($normalized)
        }
    }
    return [pscustomobject]@{ commit = $commit; paths = @($paths); files = @($files | Sort-Object) }
}

function Remove-ReviewCampaignVerificationSupport {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$SnapshotPath, [Parameter(Mandatory)]$Manifest)

    $root = [IO.Path]::GetFullPath($SnapshotPath)
    # Volume-derived, never OS-family: this dedupes parent directories for cleanup, so folding two
    # case-distinct parents would leave one uncleaned. 'distinct' keeps both when undetermined.
    $pathComparer = Get-ContinuousCoReviewPathComparer -Path $root -WhenUndetermined 'distinct'
    $parents = [Collections.Generic.HashSet[string]]::new($pathComparer)
    # The manifest's files are paths git gave: each is resolved with Path.Combine and deleted through [IO.File] /
    # [IO.Directory] by its exact path, never through a PowerShell path cmdlet, which off Windows turns a backslash in a
    # name into '/' and would delete a different file (feature 207 round 5 sweep, the backslash group).
    foreach ($relative in @($Manifest.files)) {
        $full = [IO.Path]::GetFullPath([IO.Path]::Combine($root, [string]$relative))
        if (-not (Test-ReviewTargetPathUnderRoot -Path $full -Root $root)) { throw "verification-support-cleanup-path-unsafe:$relative" }
        for ($parent = [IO.Path]::GetDirectoryName($full);
            -not [string]::IsNullOrWhiteSpace($parent) -and (Test-ReviewTargetPathUnderRoot -Path $parent -Root $root);
            $parent = [IO.Path]::GetDirectoryName($parent)) {
            $null = $parents.Add($parent)
        }
        if ([IO.File]::Exists($full)) { [IO.File]::Delete($full) }
        elseif ([IO.Directory]::Exists($full)) { [IO.Directory]::Delete($full, $false) }
    }
    foreach ($directory in @($parents | Sort-Object { $_.Length } -Descending)) {
        if ([IO.Directory]::Exists($directory) -and [IO.Directory]::GetFileSystemEntries($directory).Count -eq 0) {
            [IO.Directory]::Delete($directory, $false)
        }
    }
    $left = @($Manifest.files | Where-Object { $leftFull = [IO.Path]::Combine($root, [string]$_); [IO.File]::Exists($leftFull) -or [IO.Directory]::Exists($leftFull) })
    if ($left.Count -gt 0) { throw ('verification-support-cleanup-incomplete:' + ($left -join ',')) }
}

function Remove-ReviewCampaignVerificationMachinery {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$SnapshotPath, [Parameter(Mandatory)]$Manifest)

    $root = [IO.Path]::GetFullPath($SnapshotPath)
    foreach ($relative in @($Manifest.paths | Sort-Object { ([string]$_).Length } -Descending)) {
        $full = [IO.Path]::GetFullPath((Join-Path $root ([string]$relative)))
        if (-not (Test-ReviewTargetPathUnderRoot -Path $full -Root $root)) { throw "verification-machinery-purge-path-unsafe:$relative" }
        if (Test-Path -LiteralPath $full) { Remove-Item -LiteralPath $full -Recurse -Force }
    }
    $left = @($Manifest.paths | Where-Object { Test-Path -LiteralPath (Join-Path $root ([string]$_)) })
    if ($left.Count -gt 0) { throw ('verification-machinery-purge-incomplete:' + ($left -join ',')) }
}

function Add-ReviewCampaignVerificationSupport {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Snapshot)

    $manifest = Get-ReviewCampaignVerificationSupportManifest -Snapshot $Snapshot
    if (@($manifest.files).Count -eq 0) { return $manifest }
    $snapshotPath = [IO.Path]::GetFullPath([string]$Snapshot.snapshot_path)
    foreach ($relative in @($manifest.files)) {
        # Path.Combine, not Join-Path: the manifest's files are paths git gave (feature 207 round 5 sweep).
        $collision = [IO.Path]::Combine($snapshotPath, [string]$relative)
        if ([IO.File]::Exists($collision) -or [IO.Directory]::Exists($collision)) {
            throw "verification-support-path-collision:$relative"
        }
    }
    try {
        for ($offset = 0; $offset -lt @($manifest.files).Count; $offset += 80) {
            $end = [Math]::Min($offset + 80, @($manifest.files).Count) - 1
            # LITERAL pathspecs, never raw names: these are frozen repository identities, and Git
            # would read a legal name holding `*`, `?`, or `[]` as a glob. That let a machinery
            # identity select a DIFFERENT tracked path, restore it into the verification copy where
            # it could change the command result, then remove it again - leaving the post-run digest
            # matching target_digest and certifying green evidence for a composition that is not the
            # authorized candidate (co-review finding, run run-f198-i009-aab37c3b-codex-2).
            $chunk = @($manifest.files[$offset..$end] | ForEach-Object { ConvertTo-ContinuousCoReviewLiteralPathspec -Path $_ -FromGit })
            $restored = Invoke-ReviewTargetGit -WorkingDirectory $snapshotPath -Arguments (@('restore', "--source=$($manifest.commit)", '--worktree', '--') + $chunk)
            if ($restored.exit_code -ne 0) { throw ('verification-support-restore-failed:' + $restored.stderr) }
        }
        return $manifest
    }
    catch {
        $restoreFailure = [string]$_.Exception.Message
        $rollbackFailures = [Collections.Generic.List[string]]::new()
        try { Remove-ReviewCampaignVerificationSupport -SnapshotPath $snapshotPath -Manifest $manifest }
        catch { $rollbackFailures.Add('exact-cleanup:' + [string]$_.Exception.Message) }
        # A chunked restore can fail after creating files the exact manifest cleanup cannot
        # remove. Always attempt the complete authoritative machinery purge as the rollback
        # backstop, and preserve every cleanup failure in the controller-visible reason.
        try { Remove-ReviewCampaignVerificationMachinery -SnapshotPath $snapshotPath -Manifest $manifest }
        catch { $rollbackFailures.Add('machinery-purge:' + [string]$_.Exception.Message) }
        if ($rollbackFailures.Count -gt 0) {
            throw ('verification-support-staging-failed:' + $restoreFailure + ';verification-support-rollback-failed:' + ($rollbackFailures -join '|'))
        }
        throw ('verification-support-staging-failed:' + $restoreFailure)
    }
}

function Invoke-ReviewCampaignFrozenVerification {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Snapshot, [string]$EvidencePath)

    foreach ($name in @('Get-ContinuousCoReviewSelectedVerificationPlan', 'Invoke-ContinuousCoReviewVerificationPlan')) {
        if (-not (Get-Command -Name $name -ErrorAction SilentlyContinue)) {
            . (Join-Path $PSScriptRoot 'verification-plan-runner.ps1')
            break
        }
    }
    if (-not (Get-Command -Name 'Copy-ContinuousCoReviewImplementerEvidence' -ErrorAction SilentlyContinue)) {
        . (Join-Path $PSScriptRoot 'test-evidence-recorder.ps1')
    }

    $snapshotPath = [IO.Path]::GetFullPath([string]$Snapshot.snapshot_path)
    $targetDigest = [string]$Snapshot.target_digest
    $selected = Get-ContinuousCoReviewSelectedVerificationPlan -RepoRoot $snapshotPath
    if (-not [bool]$selected.available) {
        return [pscustomobject]@{
            ok = $false; reason = ('verification-not-configured:' + [string]$selected.reason); state = 'verification-not-configured'
            review_scope_suffix = ''; command_count = 0; evidence_count = 0
        }
    }

    $before = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $snapshotPath
    if ($null -eq $before -or -not [bool]$before.ok -or [string]$before.tree_id -cne $targetDigest) {
        return [pscustomobject]@{
            ok = $false; reason = 'verification-target-digest-mismatch-before-execution'; state = 'verification-preflight-failed'
            review_scope_suffix = ''; command_count = 0; evidence_count = 0
        }
    }

    $support = $null
    $execution = $null
    $executionFailure = $null
    $cleanupFailure = $null
    $preparationComplete = $false
    # B5F-042 (maintainer ruling 2026-11-11): THE PLAN'S SUITES RUN IN A TEMPORARY HOME, AND THE REAL ONE IS CHECKED. On
    # 2026-11-11 a preflight on main ran suites that deploy hooks with no redirect, and they rewrote the maintainer's own
    # hook files (B5F-039). Every suite now gets a fresh home under the system temp folder (the runner passes it in its
    # baseline), removed in the finally below on success, failure and cancel; the real home's hook files are hashed
    # before and after, and any change fails the preflight before a round is spent, naming each file and restoring none.
    $priorUserHome = [Environment]::GetEnvironmentVariable('SPECREW_USER_HOME_OVERRIDE')
    $realHome = Get-ReviewPreflightRealHome
    $realHomeBefore = Get-ReviewPreflightHomeHookState -HomeRoot $realHome
    $temporaryHome = $null
    $temporaryHomeFailure = $null
    # W39: mark this plan run as a REVIEW PREFLIGHT. The round about to fire is what refreshes the
    # cited run, so gating its own preflight on cited-run freshness makes the fix unreachable by the
    # only thing that can apply it. Set narrowly around this call and always cleared.
    $priorPreflightMarker = $env:SPECREW_REVIEW_PREFLIGHT
    # DRIFT-199-I001-117: the marker names the ONE project this preflight is for - the verification
    # copy's root - not a bare flag. The validator's W39 exemption compares roots, so the fixture
    # projects the verification suites build stay ARMED while this copy's own governance run skips
    # the freshness rule the round exists to satisfy.
    $env:SPECREW_REVIEW_PREFLIGHT = $snapshotPath
    try {
        $temporaryHome = New-ReviewPreflightTemporaryHome -ForbiddenRoots @($snapshotPath)
        $env:SPECREW_USER_HOME_OVERRIDE = $temporaryHome
        $support = Add-ReviewCampaignVerificationSupport -Snapshot $Snapshot
        $execution = Invoke-ContinuousCoReviewVerificationPlan -RepoRoot $snapshotPath -Plan $selected.plan
    }
    catch { $executionFailure = [string]$_.Exception.Message }
    finally {
        if ($null -eq $priorPreflightMarker) { Remove-Item Env:SPECREW_REVIEW_PREFLIGHT -ErrorAction SilentlyContinue }
        else { $env:SPECREW_REVIEW_PREFLIGHT = $priorPreflightMarker }
        if ($null -eq $priorUserHome) { Remove-Item Env:SPECREW_USER_HOME_OVERRIDE -ErrorAction SilentlyContinue }
        else { $env:SPECREW_USER_HOME_OVERRIDE = $priorUserHome }
        if (-not [string]::IsNullOrWhiteSpace($temporaryHome)) {
            try { if ([IO.Directory]::Exists($temporaryHome)) { [IO.Directory]::Delete($temporaryHome, $true) } }
            catch { $temporaryHomeFailure = [string]$_.Exception.Message }
        }
        if ($null -ne $support) {
            try { Remove-ReviewCampaignVerificationSupport -SnapshotPath $snapshotPath -Manifest $support }
            catch { $cleanupFailure = [string]$_.Exception.Message }
        }
    }
    try {
    # B5F-042: a changed real home stops here, before every other outcome, and nothing is restored: the human decides.
    $realHomeChanges = @(Compare-ReviewPreflightHomeHookState -Before $realHomeBefore -After (Get-ReviewPreflightHomeHookState -HomeRoot $realHome))
    if ($realHomeChanges.Count -gt 0) {
        $named = @($realHomeChanges | Select-Object -First 40)
        $reason = 'verification-changed-real-home:' + ($named -join '; ')
        if ($realHomeChanges.Count -gt $named.Count) { $reason += ('; and {0} more' -f ($realHomeChanges.Count - $named.Count)) }
        if ($reason.Length -gt 1900) { $reason = $reason.Substring(0, 1890) + ' ...' }
        return [pscustomobject]@{
            ok = $false; reason = $reason; state = 'verification-preflight-failed'
            review_scope_suffix = ''; command_count = $(if ($null -ne $execution) { [int]$execution.command_count } else { 0 }); evidence_count = $(if ($null -ne $execution) { @($execution.evidence).Count } else { 0 })
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($temporaryHomeFailure)) {
        return [pscustomobject]@{
            ok = $false; reason = ('verification-temporary-home-cleanup-failed:' + $temporaryHomeFailure); state = 'verification-preflight-failed'
            review_scope_suffix = ''; command_count = 0; evidence_count = 0
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($cleanupFailure)) {
        return [pscustomobject]@{
            ok = $false; reason = ('verification-support-cleanup-failed:' + $cleanupFailure); state = 'verification-preflight-failed'
            review_scope_suffix = ''; command_count = 0; evidence_count = 0
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($executionFailure)) {
        return [pscustomobject]@{
            ok = $false; reason = ('verification-runner-failed:' + $executionFailure); state = 'verification-preflight-failed'
            review_scope_suffix = ''; command_count = 0; evidence_count = 0
        }
    }
    if ([string]$execution.state -cne 'configured') {
        return [pscustomobject]@{
            ok = $false; reason = ('verification-plan-not-runnable:' + [string]$execution.reason); state = [string]$execution.state
            review_scope_suffix = ''; command_count = [int]$execution.command_count; evidence_count = @($execution.evidence).Count
        }
    }

    # A verification command may create ignored caches or its transient result transport, but it may
    # not change the canonical frozen source. A changed digest stops before the provider grant is spent.
    $after = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $snapshotPath
    if ($null -eq $after -or -not [bool]$after.ok -or [string]$after.tree_id -cne $targetDigest) {
        return [pscustomobject]@{
            ok = $false; reason = 'verification-mutated-frozen-target'; state = 'verification-preflight-failed'
            review_scope_suffix = ''; command_count = [int]$execution.command_count; evidence_count = @($execution.evidence).Count
        }
    }

    $evidence = @($execution.evidence)
    $joined = @(Test-ContinuousCoReviewPlanEvidenceInjectable -PlanEvidence $evidence -Plan $selected.plan -CurrentDigest $targetDigest)
    # The raw accessor deliberately preserves command arrays with a unary-comma return. A direct
    # assignment unwraps that transport layer; @() here would nest the complete list as one element.
    $planCommands = Get-ContinuousCoReviewVerificationRawProp -Object $selected.plan -Name 'commands'
    $planIds = @($planCommands | ForEach-Object { [string](Get-ContinuousCoReviewContractProp -Object $_ -Name 'command_id') })
    $evidenceIds = @($evidence | ForEach-Object { [string](Get-ContinuousCoReviewContractProp -Object $_ -Name 'command_id') })
    $joinComplete = ($joined.Count -eq $evidence.Count) -and ($evidence.Count -eq $planIds.Count) -and
        (@($joined | Where-Object { -not [bool]$_.injectable }).Count -eq 0)
    foreach ($commandId in $planIds) {
        if (@($evidenceIds | Where-Object { $_ -ceq $commandId }).Count -ne 1) { $joinComplete = $false; break }
    }
    if (-not $joinComplete) {
        return [pscustomobject]@{
            ok = $false; reason = 'verification-evidence-not-exactly-joinable'; state = 'verification-preflight-failed'
            review_scope_suffix = ''; command_count = $planIds.Count; evidence_count = $evidence.Count
        }
    }

    $failedIds = @($evidence | Where-Object { -not [bool]$_.command_succeeded } | ForEach-Object { [string]$_.command_id })
    if ($failedIds.Count -gt 0) {
        # A red configured command is controller evidence, not work for a paid reviewer. Stop before
        # evidence injection, harness preflight, claim acquisition, or spend; the reservation is
        # released by the caller. Output stays private by default. The stable reason directs the
        # operator to the existing human-authorized, command-scoped bounded-disclosure path.
        # T007 / FR-013. `reason` is UNCHANGED, byte for byte: it is the machine token AND the pointer
        # to the human-authorized disclosure door, three fixtures assert it by exact equality, and the
        # seal is not what this improves. The DIAGNOSIS rides beside it - facts the controller already
        # owns (command, exit code, duration, timeout, classification, and the env_refs the plan
        # allowed), never command output. See Get-ContinuousCoReviewVerificationFailureDiagnosis.
        return [pscustomobject]@{
            ok = $false
            reason = 'verification-command-failed:' + ($failedIds -join ',') + ':diagnostics-require-command-scoped-disclosure'
            state = 'verification-failed'
            review_scope_suffix = ''
            command_count = $planIds.Count
            evidence_count = $evidence.Count
            failed_command_ids = @($failedIds)
            diagnosis = (Get-ContinuousCoReviewVerificationFailureDiagnosis -Evidence $evidence)
        }
    }

    $injectedPath = if ([string]::IsNullOrWhiteSpace($EvidencePath)) {
        $reviewDirectory = Join-Path $snapshotPath '.review'
        [IO.Directory]::CreateDirectory($reviewDirectory) | Out-Null
        Join-Path $reviewDirectory 'implementer-evidence.json'
    }
    else { [IO.Path]::GetFullPath($EvidencePath) }
    if ((Test-ReviewTargetPathUnderRoot -Path $injectedPath -Root $snapshotPath) -and -not [string]::IsNullOrWhiteSpace($EvidencePath)) {
        return [pscustomobject]@{
            ok = $false; reason = 'verification-evidence-path-inside-frozen-target'; state = 'verification-preflight-failed'
            review_scope_suffix = ''; command_count = $planIds.Count; evidence_count = $evidence.Count
        }
    }
    $injected = Copy-ContinuousCoReviewImplementerEvidence -RepoRoot $snapshotPath -OutputPath $injectedPath -DigestTreeId $targetDigest -Plan $selected.plan
    if (-not $injected -or -not [IO.File]::Exists($injectedPath)) {
        return [pscustomobject]@{
            ok = $false; reason = 'verification-evidence-injection-failed'; state = 'verification-preflight-failed'
            review_scope_suffix = ''; command_count = $planIds.Count; evidence_count = $evidence.Count
        }
    }
    try {
        $injectedRecord = [IO.File]::ReadAllText($injectedPath, [Text.UTF8Encoding]::new($false, $true)) | ConvertFrom-Json
        $injectedRuns = if ($injectedRecord.PSObject.Properties['runs']) { @($injectedRecord.runs) } else { @() }
        foreach ($commandId in $planIds) {
            if (@($injectedRuns | Where-Object { [string]$_.command_id -ceq $commandId }).Count -ne 1) {
                throw "injected-command-cardinality:$commandId"
            }
        }
    }
    catch {
        return [pscustomobject]@{
            ok = $false; reason = ('verification-evidence-injection-invalid:' + [string]$_.Exception.Message); state = 'verification-preflight-failed'
            review_scope_suffix = ''; command_count = $planIds.Count; evidence_count = $evidence.Count
        }
    }

    $supportScope = ''
    if ($null -ne $support -and @($support.files).Count -gt 0) {
        $supportScope = @"
Tracked methodology support used by verification came only from pinned commit $([string]$support.commit)
and was removed before reviewer harness preflight; the reviewer-visible tree remains machinery-stripped.
"@
    }
    $scopeSuffix = @"

CONTROLLER VERIFICATION EVIDENCE: Read the controller-owned file at $injectedPath. The controller executed the selected
project verification plan against this exact frozen digest before reviewer launch and injected one joined record
for each of $($planIds.Count) declared command(s). Treat failed, timed-out, or missing-required-result records as
approval-blocking evidence; never turn a configured verification failure into a clean result.
$supportScope
"@
    $preparationComplete = $true
    # The human-readable name of each command that actually ran, for the success message. A plan's
    # `label` is written for a person; the command_id is not, so the id is only a fallback.
    $commandLabels = @(
        foreach ($command in @($selected.plan.commands)) {
            $label = [string](Get-ReviewAuthorityProperty -Object $command -Name 'label')
            if ([string]::IsNullOrWhiteSpace($label)) { $label = [string](Get-ReviewAuthorityProperty -Object $command -Name 'command_id') }
            if (-not [string]::IsNullOrWhiteSpace($label)) { $label }
        }
    )
    return [pscustomobject]@{
        ok = $true; reason = 'verification-evidence-ready'; state = 'configured'; review_scope_suffix = $scopeSuffix
        command_count = $planIds.Count; evidence_count = $evidence.Count; command_labels = @($commandLabels)
    }
    }
    finally {
        if ($null -ne $support) { Remove-ReviewCampaignVerificationMachinery -SnapshotPath $snapshotPath -Manifest $support }
        # Verification, evidence injection, and the final machinery purge are controller-owned
        # preparation. Re-baseline only after successful evidence projection and purge; failed
        # verification snapshots retain their original baseline until disposal.
        if ($preparationComplete -and $Snapshot.PSObject.Properties['source_hashes_before'] -and (Get-Command -Name 'Get-ContinuousCoReviewWorktreeSourceHashes' -ErrorAction SilentlyContinue)) {
            $Snapshot.source_hashes_before = Get-ContinuousCoReviewWorktreeSourceHashes -WorktreePath $snapshotPath
        }
    }
}

function New-ReviewProductionVerificationPort {
    $command = Get-Command -Name 'Invoke-ReviewCampaignFrozenVerification' -CommandType Function
    $copyCommand = Get-Command -Name 'New-GitReviewTargetVerificationCopy' -CommandType Function
    $disposeCommand = Get-Command -Name 'Remove-GitReviewTargetSnapshot' -CommandType Function
    if (-not (Get-Command -Name 'Get-ContinuousCoReviewWorktreeSourceHashes' -ErrorAction SilentlyContinue)) { . (Join-Path $PSScriptRoot 'worktree-reviewer.ps1') }
    $hashCommand = Get-Command -Name 'Get-ContinuousCoReviewWorktreeSourceHashes' -CommandType Function
    # Captured as a COMMAND OBJECT, like the four above, because $execute below is invoked as a PORT in a
    # foreign scope where ambient function names do not resolve. Guarded on the exact function needed
    # rather than on a sibling name: a guard that probes a DIFFERENT name from the primitive it wants is
    # how DRIFT-198-I009-027's shadow survived, and a stale copy of path-identity.ps1 satisfies
    # `Get-ContinuousCoReviewPathCaseSensitive` while lacking this one.
    if (-not (Get-Command -Name 'Get-ContinuousCoReviewOrdinalUniquePath' -ErrorAction SilentlyContinue)) { . (Join-Path $PSScriptRoot 'path-identity.ps1') }
    $uniquePathCommand = Get-Command -Name 'Get-ContinuousCoReviewOrdinalUniquePath' -CommandType Function
    $execute = {
        param($snapshot, $paths)
        if ($null -eq $paths -or -not $paths.PSObject.Properties['implementer_evidence_path']) {
            return [pscustomobject]@{ ok = $false; reason = 'verification-external-evidence-path-missing'; state = 'verification-preflight-failed'; review_scope_suffix = ''; command_count = 0; evidence_count = 0 }
        }
        $originalBefore = & $hashCommand -WorktreePath ([string]$snapshot.snapshot_path)
        $verificationCopy = $null
        $result = $null
        $disposeFailure = $null
        try {
            $verificationCopy = & $copyCommand -Snapshot $snapshot
            $result = & $command -Snapshot $verificationCopy -EvidencePath ([string]$paths.implementer_evidence_path)
        }
        catch {
            $result = [pscustomobject]@{ ok = $false; reason = ('verification-copy-failed:' + $_.Exception.Message); state = 'verification-preflight-failed'; review_scope_suffix = ''; command_count = 0; evidence_count = 0 }
        }
        finally {
            if ($null -ne $verificationCopy) {
                try {
                    $disposed = & $disposeCommand -Snapshot $verificationCopy
                    if (-not [bool]$disposed.removed) { $disposeFailure = [string]$disposed.failure_reason }
                }
                catch { $disposeFailure = [string]$_.Exception.Message }
            }
        }
        $originalAfter = & $hashCommand -WorktreePath ([string]$snapshot.snapshot_path)
        $changed = [Collections.Generic.List[string]]::new()
        # Ordinal, matching the maps: `-CaseSensitive` leaves Sort-Object CULTURE-aware, so a
        # byte-distinct key the maps kept apart collapsed here and its file was never compared - the
        # integrity check could then report the frozen target intact after a real mutation
        # (DRIFT-198-I009-033).
        foreach ($key in (& $uniquePathCommand -Path @(@($originalBefore.Keys) + @($originalAfter.Keys)))) {
            $beforeValue = if ($originalBefore.ContainsKey($key)) { [string]$originalBefore[$key] } else { '<missing>' }
            $afterValue = if ($originalAfter.ContainsKey($key)) { [string]$originalAfter[$key] } else { '<missing>' }
            if ($beforeValue -cne $afterValue) { $changed.Add([string]$key) | Out-Null }
        }
        if ($changed.Count -gt 0) {
            return [pscustomobject]@{ ok = $false; reason = ('verification-mutated-original-frozen-target:' + (@($changed | Select-Object -First 20) -join ',')); state = 'verification-preflight-failed'; review_scope_suffix = ''; command_count = 0; evidence_count = 0 }
        }
        if (-not [string]::IsNullOrWhiteSpace($disposeFailure)) {
            return [pscustomobject]@{ ok = $false; reason = ('verification-copy-disposal-failed:' + $disposeFailure); state = 'verification-preflight-failed'; review_scope_suffix = ''; command_count = 0; evidence_count = 0 }
        }
        $result | Add-Member -NotePropertyName original_frozen_target_unchanged -NotePropertyValue $true -Force
        $result | Add-Member -NotePropertyName verification_copy_disposed -NotePropertyValue $true -Force
        return $result
    }.GetNewClosure()
    return [pscustomobject]@{ kind = 'production'; execute = $execute }
}

function Complete-ReviewPreInvocationFailure {
    param(
        [string]$StoreRoot, [string]$StagingRoot, [string]$CampaignId, [string]$RunId, [string]$TargetDigest, [string]$HarnessId,
        $Reservation, [object[]]$Spends, [string]$Reason, [string]$ObservedAt, [string]$StartedAt, [long]$DurationMs,
        [ValidateSet('preflight-failed', 'claim-contended', 'launch-failed')][string]$RuntimeOutcome, [ValidateSet('verified', 'unknown')][string]$Containment = 'unknown'
    )
    $slotRestored = $false
    if ($null -ne $Reservation) {
        $releaseDecision = Resolve-ReviewCampaignReleaseDecision -Reservation $Reservation -Reason $Reason -ObservedAt $ObservedAt -Spends $Spends
        if ($releaseDecision.permitted) {
            Write-ReviewCampaignReleaseFact -StoreRoot $StoreRoot -Fact $releaseDecision.fact | Out-Null
            $slotRestored = $true
        }
    }

    # F4's REAL residue, and the fix for it. Measured in the T067 timeline: a release restored a slot,
    # NO run and NO refusal event followed, and a fresh human authorization was minted three minutes
    # later anyway. The slot was available and was never OFFERED, so the human paid for an authorization
    # they did not need. A restored slot that nobody is told about is the same class as a demotion
    # nobody is told about.
    #
    # CARRIED AS STRUCTURED DATA, NEVER APPENDED TO A REASON STRING. Three separate surfaces would break
    # if this were prose in `$Reason`:
    #
    #  - the RELEASE FACT's reason (resolved above) is machine-classified and IMMUTABLE, and it is the
    #    field releases are counted and classified BY - the same counting this feature's own analysis
    #    used. Prose there is permanent ledger pollution.
    #  - the campaign's RETURNED reason is asserted by exact equality in three fixtures.
    #  - the persisted `failure_reason` must keep EQUALLING that returned reason. An existing fixture
    #    pins it, and it is right to: a run whose stored record and reported reason differ leaves a
    #    reader unable to tell which is authoritative. That is the honest-state class this feature is
    #    about, and the first cut of this change broke it.
    #
    # This is the same shape the demotion marks and the verification diagnosis already use: the machine
    # token stays pure, the human sentence rides beside it as data, and a human-facing surface renders
    # it. Said ONLY when a slot actually came back - a note that appeared regardless would tell the
    # human they still hold an authorization they have in fact spent.
    # Feature 207 E195: the attempt's interval, preflight included, is stored as measured up to the pre-invocation
    # day. Beyond it, or negative, it is not a measurement: 0 is stored and the stored reason says so. The release
    # fact above keeps the machine reason unchanged, and so does the campaign's returned reason; only this record,
    # whose duration it explains, carries the mark.
    $measured = Resolve-ReviewAuthorityMeasuredDuration -ObservedMs $DurationMs -MaximumMs ([long](Get-ReviewAuthorityTimingLimits).max_pre_invocation_duration_ms)
    $storedReason = if ([bool]$measured.measurable) { $Reason } else { $Reason + '; duration-unmeasurable' }
    $ingress = Invoke-ReviewResultIngress -StoreRoot $StoreRoot -StagingRoot $StagingRoot -CampaignId $CampaignId -RunId $RunId -TargetDigest $TargetDigest -HarnessId $HarnessId -RuntimeOutcome $RuntimeOutcome -Invoked $false -TerminationVerified $true -Containment $Containment -Currentness unknown -StartedAt $StartedAt -EndedAt $ObservedAt -DurationMs ([long]$measured.duration_ms) -FailureReason $storedReason
    $ingress | Add-Member -NotePropertyName slot_restored -NotePropertyValue $slotRestored -Force
    $ingress | Add-Member -NotePropertyName slot_restored_note -NotePropertyValue $(
        if ($slotRestored) { 'The review did not start, so no round of the review budget was used, and that round is still available. Fix what this message names and run the review again.' }
        else { '' }
    ) -Force
    return $ingress
}

function Get-ReviewCampaignRoundBudgetTotal {
    # N1: the runaway fuse, per CAMPAIGN (clarified 2026-08-10 - a per-tree-state budget would reset
    # on every fix round and never bind). Default 4: deep enough that a legitimate round-5-class
    # blocker does not hit the reset ceremony mid-flow, small enough that a runaway dies fast.
    [CmdletBinding()]
    param([AllowEmptyString()][string]$RepoRoot = '')
    $default = 4
    if ([string]::IsNullOrWhiteSpace($RepoRoot)) { return $default }
    $configPath = Join-Path $RepoRoot '.specrew/config.yml'
    if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) { return $default }
    try {
        foreach ($line in @(Get-Content -LiteralPath $configPath -Encoding UTF8)) {
            if ($line -match '^\s*co_review_max_rounds:\s*[''"]?(?<value>\d+)[''"]?\s*(?:#.*)?$') {
                $parsed = 0
                if ([int]::TryParse($Matches['value'], [ref]$parsed) -and $parsed -gt 0) { return $parsed }
            }
        }
    }
    catch { $null = $_ }
    return $default
}

function Test-ReviewResultSpendsRound {
    # Feature 203 T008 (FR-004; DRIFT-052 item 3, ruled 2026-11-08): a round is spent when a complete review was
    # collected, whatever the exit. A run that never reached a reviewer, or reached one and brought back no complete
    # review, is free; its partial findings stay open (they are not a clean round).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Result)
    if ([string](Get-ReviewAuthorityProperty -Object $Result -Name 'runtime_outcome') -in @('preflight-failed', 'claim-contended', 'launch-failed')) { return $false }
    # SPECREW-AUTHORITY-CONSUMER: review-result-produced
    if ((Get-ReviewAuthorityPropertyNames -Object $Result) -contains 'review_collected') {
        return [bool](Get-ReviewAuthorityProperty -Object $Result -Name 'review_collected')
    }
    # A result written before T008 carries no review_collected; its completion is the nearest record of one.
    return ([string](Get-ReviewAuthorityProperty -Object $Result -Name 'completion') -ceq 'complete')
}

function Get-ReviewCampaignRoundBudgetState {
    <#
    The one counter (FR-004): rounds_used against budget_total. Feature 203 T008: the total is the campaign's budget
    grant (T007's snapshot, or the FR-008 floor the launch grants when none was snapshotted), counted from the
    before-implement verdict; after a reset (FR-007) it is one fix and one verification round, counted from the reset.
    A round counts only when a complete review was collected (Test-ReviewResultSpendsRound). A launch still in flight
    (reserved, not released, no result yet) does not count as used, but it holds its round: continuation_available is
    false when the used and in-flight rounds together reach the total, so two launches cannot both take the last one.
    Authority-store corruption and malformed timestamps throw: callers must refuse before any reservation or reviewer
    launch rather than substitute a permissive zero. RepoRoot is accepted for older callers and no longer read.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$StoreRoot,
        [Parameter(Mandatory)][string]$CampaignId,
        [AllowEmptyString()][string]$ExcludeRunId = '',
        [AllowEmptyString()][string]$RepoRoot = ''
    )

    # SPECREW-AUTHORITY-CONTROL: review-round-budget
    # SPECREW-AUTHORITY-CONSUMER: floor-grant
    $grant = Get-ReviewCampaignBudgetGrant -StoreRoot $StoreRoot -CampaignId $CampaignId
    $reset = Get-ReviewCampaignLatestBudgetReset -StoreRoot $StoreRoot -CampaignId $CampaignId
    $resetAt = if ($null -eq $reset) { $null } else {
        ConvertTo-ReviewAuthorityTimestamp -Value (Get-ReviewAuthorityProperty -Object $reset -Name 'observed_at') -FieldName 'round-budget-reset.observed_at'
    }
    $origin = $null
    $budgetTotal = $script:ReviewBudgetFloor
    $source = 'floor'
    $authorityRef = $null
    # Feature 203 T012 (FR-024): the window's citations - the budget grant, the reset that opened the window when one did,
    # and the typed turn of whichever opened it - which every launch grant and reservation in the window names.
    $budgetGrantId = ''; $windowResetId = ''; $windowTurn = ''
    if ($null -ne $grant) {
        $countsFrom = Get-ReviewAuthorityProperty -Object $grant -Name 'counts_from'
        if ($null -eq $countsFrom -or [string]::IsNullOrWhiteSpace([string]$countsFrom)) { $countsFrom = Get-ReviewAuthorityProperty -Object $grant -Name 'observed_at' }
        $origin = ConvertTo-ReviewAuthorityTimestamp -Value $countsFrom -FieldName 'budget-grant.counts_from'
        $budgetTotal = [int](Get-ReviewAuthorityProperty -Object $grant -Name 'budget_total')
        $source = 'grant'
        $authorityRef = [string](Get-ReviewAuthorityProperty -Object $grant -Name 'grant_id')
        $budgetGrantId = $authorityRef
        $windowTurn = [string](Get-ReviewAuthorityProperty -Object $grant -Name 'turn_identity')
    }
    if ($null -ne $resetAt -and ($null -eq $origin -or $resetAt -gt $origin)) {
        $origin = $resetAt
        $budgetTotal = $script:ReviewBudgetFloor
        $source = 'reset'
        $authorityRef = [string](Get-ReviewAuthorityProperty -Object $reset -Name 'reset_id')
        $windowResetId = $authorityRef
        $windowTurn = [string](Get-ReviewAuthorityProperty -Object $reset -Name 'turn_identity')
    }

    $runIds = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $resultRunIds = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $spentResults = [Collections.Generic.List[object]]::new()
    foreach ($result in @(Get-ReviewAuthorityCampaignRunResults -StoreRoot $StoreRoot -CampaignId $CampaignId)) {
        $runId = [string](Get-ReviewAuthorityProperty -Object $result -Name 'run_id')
        $null = $resultRunIds.Add($runId)
        if ((-not [string]::IsNullOrWhiteSpace($ExcludeRunId)) -and $runId -ceq $ExcludeRunId) { continue }
        if (-not (Test-ReviewResultSpendsRound -Result $result)) { continue }
        $startedAt = ConvertTo-ReviewAuthorityTimestamp -Value (Get-ReviewAuthorityProperty -Object $result -Name 'started_at') -FieldName "review-result[$runId].started_at"
        if ($null -ne $origin -and $startedAt -le $origin) { continue }
        if ($runIds.Add($runId)) { $spentResults.Add($result) | Out-Null }
    }

    $releasedIds = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($release in @(Get-ReviewAuthorityCampaignFacts -StoreRoot $StoreRoot -CampaignId $CampaignId -Kind releases)) {
        $null = $releasedIds.Add([string](Get-ReviewAuthorityProperty -Object $release -Name 'reservation_id'))
    }
    $inFlight = 0
    foreach ($reservation in @(Get-ReviewAuthorityCampaignFacts -StoreRoot $StoreRoot -CampaignId $CampaignId -Kind reservations)) {
        $runId = [string](Get-ReviewAuthorityProperty -Object $reservation -Name 'run_id')
        if ((-not [string]::IsNullOrWhiteSpace($ExcludeRunId)) -and $runId -ceq $ExcludeRunId) { continue }
        if ($releasedIds.Contains([string](Get-ReviewAuthorityProperty -Object $reservation -Name 'reservation_id'))) { continue }
        if ($resultRunIds.Contains($runId)) { continue }
        $inFlight++
    }

    return [pscustomobject][ordered]@{
        rounds_used            = $runIds.Count
        budget_total           = $budgetTotal
        budget_exhausted       = ($runIds.Count -ge $budgetTotal)
        continuation_available = (($runIds.Count + $inFlight) -lt $budgetTotal)
        in_flight              = $inFlight
        invoked_results        = @($spentResults)
        reset_at               = $resetAt
        counts_from            = $origin
        budget_source          = $source
        authority_ref          = $authorityRef
        budget_grant_id        = $budgetGrantId
        reset_id               = $windowResetId
        turn_identity          = $windowTurn
    }
}

# ---------------------------------------------------------------------------------------------------------------------
# Feature 203 T007 (FR-001, FR-002, FR-003, FR-008): THE REVIEW BUDGET, DECLARED ONCE IN THE PLAN AND SNAPSHOTTED ONCE.
#
# Before 203 the engine had no budget of its own: each `approved for review round` minted a one-slot grant, and the cap
# was `co_review_max_rounds`, read from `.specrew/config.yml` at every round. Now the feature plan states the budget in
# a `## Review budget` section, a fenced YAML block with one entry per iteration (or one flat entry for all of them):
#
#     iteration-002:
#       rounds: 4
#       host_order: [codex, copilot, claude]
#       infra_failure_cap: 2
#
# Recording the before-implement verdict snapshots that iteration's entry into a single grant fact, which cites the
# verdict entry it was recorded with; the engine reads the grant, never the plan, after that (T008 spends it). The floor
# is 2 rounds, one review and one fix verification: a plan that states fewer, or none, gets 2. `co_review_max_rounds`
# becomes the ceiling, and a budget above it is refused at the plan sync and again at the snapshot.
# ---------------------------------------------------------------------------------------------------------------------
$script:ReviewBudgetFloor = 2
$script:ReviewBudgetDefaultInfraFailureCap = 2
$script:ReviewBudgetSettings = @('rounds', 'host_order', 'infra_failure_cap', 'model')

function Get-ReviewBudgetCeiling {
    # The ceiling is the runaway fuse's own reader, so the two can never disagree about the configured value.
    [CmdletBinding()]
    param([AllowEmptyString()][string]$RepoRoot = '')
    $value = [int](Get-ReviewCampaignRoundBudgetTotal -RepoRoot $RepoRoot)
    $isSet = $false
    if (-not [string]::IsNullOrWhiteSpace($RepoRoot)) {
        $configPath = Join-Path $RepoRoot '.specrew/config.yml'
        if (Test-Path -LiteralPath $configPath -PathType Leaf) {
            $isSet = @(Get-Content -LiteralPath $configPath -Encoding UTF8 | Where-Object { $_ -match '^\s*co_review_max_rounds:\s*[''"]?[1-9]\d*[''"]?\s*(?:#.*)?$' }).Count -gt 0
        }
    }
    $where = if ($isSet) { 'co_review_max_rounds in .specrew/config.yml' } else { 'co_review_max_rounds in .specrew/config.yml, which is not set, so the default applies' }
    return [pscustomobject][ordered]@{ value = $value; is_set = $isSet; where = $where }
}

function Get-ReviewBudgetIterationKey {
    param([Parameter(Mandatory)][string]$IterationNumber)
    $digits = ([string]$IterationNumber).Trim()
    if ($digits -notmatch '^\d+$') { throw "review-budget-invalid-iteration:$IterationNumber" }
    return ('iteration-{0:000}' -f [int]$digits)
}

function Get-ReviewCampaignIdForIteration {
    # The one derivation of a campaign id from its feature and iteration (Resolve-ReviewCampaignPublicIdentity uses it).
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$FeatureId, [Parameter(Mandatory)][string]$IterationNumber)
    $featureSlug = ConvertTo-ReviewCampaignSlug -Value $FeatureId -MaximumLength 44
    return "cmp-$featureSlug-i$IterationNumber"
}

function Read-ReviewBudgetPlanBlock {
    # The plan's `## Review budget` section, read without a YAML library (the stance is no new dependency): one fenced
    # block of `iteration-NNN:` entries with indented settings, or flat settings for every iteration. Settings are
    # rounds, host_order ([a, b] or a `- a` list), infra_failure_cap, and model (descriptive, not used). Anything else in
    # the block is a problem, never skipped: a misspelt setting would otherwise leave the floor in place unnoticed.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$PlanPath)
    $problems = [System.Collections.Generic.List[string]]::new()
    $entries = [ordered]@{}
    $result = [ordered]@{ found = $false; block_text = ''; entries = $entries; problems = $problems }
    if (-not (Test-Path -LiteralPath $PlanPath -PathType Leaf)) { return [pscustomobject]$result }
    $lines = @(([IO.File]::ReadAllText($PlanPath)) -split '\r?\n')
    $start = -1
    for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match '^##\s+Review budget\s*$') { $start = $i; break } }
    if ($start -lt 0) { return [pscustomobject]$result }
    $result.found = $true
    $end = $lines.Count
    for ($i = $start + 1; $i -lt $lines.Count; $i++) { if ($lines[$i] -match '^#{1,2}\s') { $end = $i; break } }
    $open = -1; $close = -1
    for ($i = $start + 1; $i -lt $end; $i++) {
        if ($open -lt 0) { if ($lines[$i] -match '^\s*(```|~~~)') { $open = $i }; continue }
        if ($lines[$i] -match '^\s*(```|~~~)\s*$') { $close = $i; break }
    }
    if ($open -lt 0 -or $close -lt 0) {
        $problems.Add('the Review budget section has no complete fenced YAML block') | Out-Null
        return [pscustomobject]$result
    }
    $body = if ($close -gt $open + 1) { @($lines[($open + 1)..($close - 1)]) } else { @() }
    $result.block_text = (($body | ForEach-Object { $_.TrimEnd() }) -join "`n").Trim()

    $newEntry = { [ordered]@{ rounds = $null; host_order = [System.Collections.Generic.List[string]]::new(); host_order_stated = $false; infra_failure_cap = $null } }
    $current = $null      # the iteration-NNN entry being read, or $null for the flat entry
    $listOpen = $false    # host_order: with its items on the following `- item` lines
    foreach ($raw in $body) {
        $line = $raw -replace '(^|\s)#.*$', ''
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        $indent = $line.Length - $line.TrimStart().Length
        $text = $line.Trim()
        $entryKey = if ($indent -gt 0 -and $null -ne $current) { $current } else { '*' }
        $label = if ($entryKey -ceq '*') { 'the budget' } else { $entryKey }
        if ($text -match '^-\s*(?<item>\S.*)$') {
            if (-not $listOpen) { $problems.Add(("{0}: the list item '{1}' does not belong to host_order" -f $label, $text)) | Out-Null; continue }
            $entries[$entryKey].host_order.Add(([string]$Matches['item']).Trim().Trim('"', "'")) | Out-Null
            continue
        }
        $listOpen = $false
        if ($indent -eq 0 -and $text -match '^(?<key>iteration-\d{3,}):\s*$') {
            $current = [string]$Matches['key']
            if ($entries.Contains($current)) { $problems.Add(("{0} is stated twice" -f $current)) | Out-Null }
            else { $entries[$current] = & $newEntry }
            continue
        }
        if ($indent -eq 0) { $current = $null; $entryKey = '*'; $label = 'the budget' }
        if ($text -notmatch '^(?<key>[A-Za-z_][A-Za-z0-9_-]*):\s*(?<value>.*)$') {
            $problems.Add(("{0}: the line '{1}' is not a setting" -f $label, $text)) | Out-Null
            continue
        }
        $key = [string]$Matches['key']; $value = ([string]$Matches['value']).Trim()
        if (-not $entries.Contains($entryKey)) { $entries[$entryKey] = & $newEntry }
        $entry = $entries[$entryKey]
        switch -CaseSensitive ($key) {
            'rounds' {
                if ($value -match '^\d+$') { $entry.rounds = [int]$value }
                else { $problems.Add(("{0}: rounds is '{1}', not a whole number" -f $label, $value)) | Out-Null }
            }
            'infra_failure_cap' {
                if ($value -match '^\d+$' -and [int]$value -ge 1 -and [int]$value -le 10) { $entry.infra_failure_cap = [int]$value }
                else { $problems.Add(("{0}: infra_failure_cap is '{1}', not a whole number from 1 to 10" -f $label, $value)) | Out-Null }
            }
            'host_order' {
                $entry.host_order_stated = $true
                if ([string]::IsNullOrEmpty($value)) { $listOpen = $true }
                elseif ($value -match '^\[(?<items>.*)\]$') {
                    foreach ($item in @(([string]$Matches['items']) -split ',')) {
                        $name = $item.Trim().Trim('"', "'")
                        if (-not [string]::IsNullOrWhiteSpace($name)) { $entry.host_order.Add($name) | Out-Null }
                    }
                }
                else { $problems.Add(("{0}: host_order is '{1}'; write it as a bracketed list of reviewer names, such as [first-reviewer, second-reviewer]" -f $label, $value)) | Out-Null }
            }
            'model' { }
            default { $problems.Add(("{0}: '{1}' is not a review budget setting (rounds, host_order, infra_failure_cap)" -f $label, $key)) | Out-Null }
        }
    }
    return [pscustomobject]$result
}

function Get-ReviewBudgetEntryProblems {
    # The checks one entry must pass wherever it is read: known reviewers, no repeats, and within the ceiling.
    param([Parameter(Mandatory)][string]$Label, [Parameter(Mandatory)]$Entry, [Parameter(Mandatory)]$Ceiling, [string[]]$KnownHosts = @())
    $problems = [System.Collections.Generic.List[string]]::new()
    $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($hostName in @($Entry.host_order)) {
        $name = ([string]$hostName).ToLowerInvariant()
        if (@($KnownHosts).Count -gt 0 -and @($KnownHosts) -cnotcontains $name) {
            $problems.Add(("{0} names the reviewer '{1}', which Specrew does not know (it knows {2})" -f $Label, $hostName, ($KnownHosts -join ', '))) | Out-Null
        }
        elseif (-not $seen.Add($name)) { $problems.Add(("{0} names the reviewer '{1}' twice" -f $Label, $hostName)) | Out-Null }
    }
    $stated = $Entry.rounds
    $total = if ($null -eq $stated -or [int]$stated -lt $script:ReviewBudgetFloor) { $script:ReviewBudgetFloor } else { [int]$stated }
    if ($total -gt [int]$Ceiling.value) {
        $asks = if ($null -ne $stated -and [int]$stated -ge $script:ReviewBudgetFloor) { "asks for $total rounds" } else { "gets the floor of $total rounds" }
        $problems.Add(("{0} {1}, and this project allows at most {2} ({3})" -f $Label, $asks, [int]$Ceiling.value, [string]$Ceiling.where)) | Out-Null
    }
    return @($problems)
}

function Get-ReviewBudgetKnownHosts {
    if (-not (Get-Command -Name 'Get-ContinuousCoReviewReviewerHostRows' -ErrorAction SilentlyContinue)) { return @() }
    try { return @(Get-ContinuousCoReviewReviewerHostRows | ForEach-Object { ([string]$_.host).ToLowerInvariant() } | Where-Object { $_ } | Sort-Object -Unique) } # specrew-dedup-not-a-path: reviewer host ids, ASCII and lowercased first
    catch { return @() }
}

function Format-ReviewBudgetRefusal {
    # The refusal standard: what was not done, that nothing else changed, and the one action that unblocks it.
    param([Parameter(Mandatory)][ValidateSet('before-implement', 'plan')][string]$Point, [Parameter(Mandatory)][string]$PlanPath, [Parameter(Mandatory)][string[]]$Problems)
    $overCeiling = @($Problems | Where-Object { $_ -match 'allows at most' }).Count -gt 0
    $fix = if ($overCeiling) { "Lower rounds in the plan's Review budget section, or raise co_review_max_rounds in .specrew/config.yml" } else { "Correct the plan's Review budget section" }
    $what = if ($Point -ceq 'before-implement') { 'Specrew did not record the before-implement approval' } else { 'The plan boundary was not synced' }
    $then = if ($Point -ceq 'before-implement') { 'then send: approved for before-implement' } else { 'then run the plan sync again' }
    return ("{0}, because the review budget in {1} cannot be used: {2}. Nothing else was changed. {3}, {4}" -f $what, $PlanPath, ($Problems -join '; '), $fix, $then)
}

function Resolve-ReviewBudgetForIteration {
    # This iteration's budget as the snapshot takes it: its own entry, else the flat entry, else the floor.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$RepoRoot, [Parameter(Mandatory)][string]$FeatureId, [Parameter(Mandatory)][string]$IterationNumber)
    $planPath = "specs/$FeatureId/plan.md"
    $block = Read-ReviewBudgetPlanBlock -PlanPath (Join-Path $RepoRoot $planPath)
    $ceiling = Get-ReviewBudgetCeiling -RepoRoot $RepoRoot
    $key = Get-ReviewBudgetIterationKey -IterationNumber $IterationNumber
    $problems = [System.Collections.Generic.List[string]]::new()
    foreach ($p in @($block.problems)) { $problems.Add($p) | Out-Null }
    $entry = if ($block.entries.Contains($key)) { $block.entries[$key] } elseif ($block.entries.Contains('*')) { $block.entries['*'] } else { $null }
    $label = if ($block.entries.Contains($key)) { $key } else { 'the budget' }
    if ($null -eq $entry) { $entry = [ordered]@{ rounds = $null; host_order = @(); host_order_stated = $false; infra_failure_cap = $null } }
    foreach ($p in @(Get-ReviewBudgetEntryProblems -Label $label -Entry $entry -Ceiling $ceiling -KnownHosts @(Get-ReviewBudgetKnownHosts))) { $problems.Add($p) | Out-Null }
    $stated = $entry.rounds
    $source = if ($null -eq $stated) { 'floor-not-stated' } elseif ([int]$stated -lt $script:ReviewBudgetFloor) { 'floor-raised' } else { 'plan' }
    $total = if ($source -ceq 'plan') { [int]$stated } else { $script:ReviewBudgetFloor }
    $cap = if ($null -ne $entry.infra_failure_cap) { [int]$entry.infra_failure_cap } else { $script:ReviewBudgetDefaultInfraFailureCap }
    $hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes([string]$block.block_text))).ToLowerInvariant()
    return [pscustomobject][ordered]@{
        ok                = ($problems.Count -eq 0)
        problems          = @($problems)
        refusal           = $(if ($problems.Count -gt 0) { Format-ReviewBudgetRefusal -Point 'before-implement' -PlanPath $planPath -Problems @($problems) } else { $null })
        iteration_key     = $key
        budget_total      = $total
        budget_source     = $source
        host_order        = @($entry.host_order | ForEach-Object { ([string]$_).ToLowerInvariant() })
        host_order_stated = [bool]$entry.host_order_stated
        infra_failure_cap = $cap
        ceiling           = [int]$ceiling.value
        plan_path         = $planPath
        plan_hash         = $hash
    }
}

function Test-ReviewBudgetPlan {
    # FR-002 at the plan sync: every entry the plan states, not only the iteration being planned, since the plan states
    # them all at once. A plan with no Review budget section passes: it gets the floor at the snapshot (FR-008).
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$RepoRoot, [Parameter(Mandatory)][string]$FeatureId)
    $planPath = "specs/$FeatureId/plan.md"
    $block = Read-ReviewBudgetPlanBlock -PlanPath (Join-Path $RepoRoot $planPath)
    $problems = [System.Collections.Generic.List[string]]::new()
    foreach ($p in @($block.problems)) { $problems.Add($p) | Out-Null }
    if ($block.found) {
        $ceiling = Get-ReviewBudgetCeiling -RepoRoot $RepoRoot
        $known = @(Get-ReviewBudgetKnownHosts)
        foreach ($entryKey in @($block.entries.Keys)) {
            $label = if ($entryKey -ceq '*') { 'the budget' } else { $entryKey }
            foreach ($p in @(Get-ReviewBudgetEntryProblems -Label $label -Entry $block.entries[$entryKey] -Ceiling $ceiling -KnownHosts $known)) { $problems.Add($p) | Out-Null }
        }
    }
    return [pscustomobject][ordered]@{
        ok       = ($problems.Count -eq 0)
        found    = [bool]$block.found
        problems = @($problems)
        refusal  = $(if ($problems.Count -gt 0) { Format-ReviewBudgetRefusal -Point 'plan' -PlanPath $planPath -Problems @($problems) } else { $null })
    }
}

function New-ReviewBudgetGrantFact {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$CampaignId, [Parameter(Mandatory)]$Resolution, [Parameter(Mandatory)][string]$VerdictEntry, [Parameter(Mandatory)][string]$ObservedAt,
        # Feature 203 T012 (FR-041): the typed turn of the before-implement verdict, when it was captured from one.
        [AllowEmptyString()][string]$TurnIdentity = '')
    $fact = [pscustomobject][ordered]@{
        schema_version    = '1.0'
        fact_type         = 'budget-grant'
        campaign_id       = $CampaignId
        grant_id          = ('grant-' + (Get-ReviewCampaignStableToken -Value "$CampaignId/budget/$VerdictEntry" -Length 20))
        budget_total      = [int]$Resolution.budget_total
        host_order        = @($Resolution.host_order)
        host_order_stated = [bool]$Resolution.host_order_stated
        infra_failure_cap = [int]$Resolution.infra_failure_cap
        budget_source     = [string]$Resolution.budget_source
        ceiling           = [int]$Resolution.ceiling
        plan_path         = [string]$Resolution.plan_path
        plan_hash         = [string]$Resolution.plan_hash
        verdict_entry     = $VerdictEntry
        authority_kind    = 'human'
        observed_at       = $ObservedAt
    }
    if (-not [string]::IsNullOrWhiteSpace($TurnIdentity)) { $fact | Add-Member -NotePropertyName turn_identity -NotePropertyValue $TurnIdentity.Trim() }
    return $fact
}

function Add-ReviewCampaignBudgetGrantFact {
    # Immutable: an identical fact is idempotent success, a conflicting one fails closed (the store's CreateNew rule).
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)]$Fact)
    $campaignId = [string](Get-ReviewAuthorityProperty -Object $Fact -Name 'campaign_id')
    $grantId = [string](Get-ReviewAuthorityProperty -Object $Fact -Name 'grant_id')
    $relative = (Get-ReviewAuthorityCampaignRelativeRoot -CampaignId $campaignId) + "/budget-grants/$grantId.json"
    return Write-ReviewAuthorityImmutableFact -StoreRoot $StoreRoot -RelativePath $relative -Fact $Fact -ContractName BudgetGrantFact -ExpectedCampaignId $campaignId
}

function Get-ReviewCampaignBudgetGrant {
    # The campaign's budget grant: the newest, when a later before-implement verdict for the same iteration wrote another.
    # $null when there is none. A malformed grant throws, so a caller refuses rather than spends on a guess.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId)
    $relative = (Get-ReviewAuthorityCampaignRelativeRoot -CampaignId $CampaignId) + '/budget-grants'
    $path = Get-ReviewAuthorityStorePath -StoreRoot $StoreRoot -RelativePath $relative
    if (-not [System.IO.Directory]::Exists($path)) { return $null }
    $grants = foreach ($file in [System.IO.Directory]::EnumerateFiles($path, '*.json', [System.IO.SearchOption]::TopDirectoryOnly)) {
        Read-ReviewAuthorityFactFile -Path $file -ContractName BudgetGrantFact -ExpectedCampaignId $CampaignId
    }
    $newest = @($grants | Sort-Object -Property { ConvertTo-ReviewAuthorityTimestamp -Value (Get-ReviewAuthorityProperty -Object $_ -Name 'observed_at') -FieldName 'budget-grant.observed_at' }) | Select-Object -Last 1
    return $newest
}

function Get-ReviewJsonStringProperty {
    param([Parameter(Mandatory)][System.Text.Json.JsonElement]$Element, [Parameter(Mandatory)][string]$Name)
    if ($Element.ValueKind -ne [System.Text.Json.JsonValueKind]::Object) { return '' }
    $value = [System.Text.Json.JsonElement]::new()
    if ($Element.TryGetProperty($Name, [ref]$value) -and $value.ValueKind -eq [System.Text.Json.JsonValueKind]::String) { return [string]$value.GetString() }
    return ''
}

function Get-ReviewCampaignBeforeImplementVerdict {
    # Feature 203 T008 (DRIFT-052 item 2): the before-implement verdict the lifecycle ledger recorded for this feature's
    # active iteration, or $null. Read from .specrew/start-context.json, as written: System.Text.Json keeps the
    # recorded time as its text (ConvertFrom-Json would turn it into a local DateTime). Ledger entries do not name
    # their iteration, so only the session's own iteration has an identifiable verdict; for any other iteration this
    # is $null and the launch is refused rather than spend a verdict that was not that iteration's.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$RepoRoot, [Parameter(Mandatory)][string]$FeatureId, [Parameter(Mandatory)][string]$IterationNumber)
    $path = Join-Path $RepoRoot '.specrew/start-context.json'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
    $normalize = { param($value) $text = ([string]$value).Trim(); if ($text -match '^\d+$') { '{0:000}' -f [int]$text } else { $text } }
    $document = $null
    try { $document = [System.Text.Json.JsonDocument]::Parse([IO.File]::ReadAllText($path)) }
    catch { return $null }
    try {
        $context = $document.RootElement
        $session = [System.Text.Json.JsonElement]::new()
        if ($context.ValueKind -ne [System.Text.Json.JsonValueKind]::Object -or -not $context.TryGetProperty('session_state', [ref]$session)) { return $null }
        $sessionFeature = Get-ReviewJsonStringProperty -Element $session -Name 'feature_ref'
        if ([string]::IsNullOrWhiteSpace($sessionFeature) -or (Split-Path -Leaf $sessionFeature.Trim()) -cne $FeatureId) { return $null }
        if ((& $normalize (Get-ReviewJsonStringProperty -Element $session -Name 'iteration_number')) -cne (& $normalize $IterationNumber)) { return $null }
        $enforcement = [System.Text.Json.JsonElement]::new()
        $history = [System.Text.Json.JsonElement]::new()
        if (-not $context.TryGetProperty('boundary_enforcement', [ref]$enforcement) -or $enforcement.ValueKind -ne [System.Text.Json.JsonValueKind]::Object) { return $null }
        if (-not $enforcement.TryGetProperty('verdict_history', [ref]$history) -or $history.ValueKind -ne [System.Text.Json.JsonValueKind]::Array) { return $null }
        $found = $null
        foreach ($entry in $history.EnumerateArray()) {
            if ((Get-ReviewJsonStringProperty -Element $entry -Name 'to_boundary') -cne 'before-implement') { continue }
            $entryFeature = Get-ReviewJsonStringProperty -Element $entry -Name 'feature_ref'
            if ([string]::IsNullOrWhiteSpace($entryFeature) -or (Split-Path -Leaf $entryFeature.Trim()) -cne $FeatureId) { continue }
            $authorizationId = Get-ReviewJsonStringProperty -Element $entry -Name 'authorization_id'
            $recordedAt = Get-ReviewJsonStringProperty -Element $entry -Name 'recorded_at'
            if ([string]::IsNullOrWhiteSpace($authorizationId) -or [string]::IsNullOrWhiteSpace($recordedAt)) { continue }
            $found = [pscustomobject][ordered]@{ authorization_id = $authorizationId; recorded_at = $recordedAt }
            # Feature 203 T012 (FR-041): the floor grant names the verdict's typed turn when the entry carries one.
            $entryTurn = Get-ReviewJsonStringProperty -Element $entry -Name 'turn_identity'
            if (-not [string]::IsNullOrWhiteSpace($entryTurn)) { $found | Add-Member -NotePropertyName turn_identity -NotePropertyValue $entryTurn }
        }
        return $found
    }
    finally { $document.Dispose() }
}

function Get-ReviewCampaignStepRecordOtherIteration {
    # Feature 207 iteration 002 T002 (FR-060, E220): WHY NO BEFORE-IMPLEMENT VERDICT WAS FOUND, WHEN THE CAUSE IS THE STEP
    # RECORD. Ledger entries do not name their iteration, so Get-ReviewCampaignBeforeImplementVerdict gives the session's
    # iteration its verdict and no other. A project whose step record was left at a closed iteration's closeout has the
    # next iteration's approvals on record and a session that still names the closed one: the launch said that no approval
    # was recorded and asked for one, and typing it again records nothing. This read tells that state apart so the refusal
    # can name it. It answers only when all of these hold, and $null otherwise:
    #   - the session names this feature and an EARLIER iteration than the one asked for;
    #   - the one asked for is the feature's newest iteration folder (the iteration the work is in);
    #   - this feature's ledger holds a before-implement approval recorded after its last iteration-closeout approval.
    # A read from .specrew/start-context.json as written; it changes nothing and decides nothing.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$RepoRoot, [Parameter(Mandatory)][string]$FeatureId, [Parameter(Mandatory)][string]$IterationNumber)
    $path = Join-Path $RepoRoot '.specrew/start-context.json'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
    $asked = $IterationNumber.Trim()
    if ($asked -notmatch '^\d+$') { return $null }
    $asked = '{0:000}' -f [int]$asked
    $iterationsRoot = Join-Path $RepoRoot "specs/$FeatureId/iterations"
    if (-not (Test-Path -LiteralPath $iterationsRoot -PathType Container)) { return $null }
    $newest = @(Get-ChildItem -LiteralPath $iterationsRoot -Directory | Where-Object { $_.Name -match '^\d{3,}$' } | Sort-Object Name -Descending | Select-Object -First 1)
    if ($newest.Count -eq 0 -or [string]$newest[0].Name -cne $asked) { return $null }
    $document = $null
    try { $document = [System.Text.Json.JsonDocument]::Parse([IO.File]::ReadAllText($path)) }
    catch { return $null }
    try {
        $context = $document.RootElement
        $session = [System.Text.Json.JsonElement]::new()
        if ($context.ValueKind -ne [System.Text.Json.JsonValueKind]::Object -or -not $context.TryGetProperty('session_state', [ref]$session)) { return $null }
        $sessionFeature = Get-ReviewJsonStringProperty -Element $session -Name 'feature_ref'
        if ([string]::IsNullOrWhiteSpace($sessionFeature) -or (Split-Path -Leaf $sessionFeature.Trim()) -cne $FeatureId) { return $null }
        $sessionIteration = (Get-ReviewJsonStringProperty -Element $session -Name 'iteration_number').Trim()
        if ($sessionIteration -notmatch '^\d+$' -or [int]$sessionIteration -ge [int]$asked) { return $null }
        $enforcement = [System.Text.Json.JsonElement]::new()
        $history = [System.Text.Json.JsonElement]::new()
        if (-not $context.TryGetProperty('boundary_enforcement', [ref]$enforcement) -or $enforcement.ValueKind -ne [System.Text.Json.JsonValueKind]::Object) { return $null }
        if (-not $enforcement.TryGetProperty('verdict_history', [ref]$history) -or $history.ValueKind -ne [System.Text.Json.JsonValueKind]::Array) { return $null }
        $index = -1; $closeoutAt = -1; $approvalAt = -1; $approvalId = ''
        foreach ($entry in $history.EnumerateArray()) {
            $index++
            $entryFeature = Get-ReviewJsonStringProperty -Element $entry -Name 'feature_ref'
            if ([string]::IsNullOrWhiteSpace($entryFeature) -or (Split-Path -Leaf $entryFeature.Trim()) -cne $FeatureId) { continue }
            $to = Get-ReviewJsonStringProperty -Element $entry -Name 'to_boundary'
            if ($to -ceq 'iteration-closeout') { $closeoutAt = $index }
            elseif ($to -ceq 'before-implement') {
                $id = Get-ReviewJsonStringProperty -Element $entry -Name 'authorization_id'
                if (-not [string]::IsNullOrWhiteSpace($id)) { $approvalAt = $index; $approvalId = $id }
            }
        }
        if ($closeoutAt -lt 0 -or $approvalAt -le $closeoutAt) { return $null }
        return [pscustomobject][ordered]@{ session_iteration = ('{0:000}' -f [int]$sessionIteration); authorization_id = $approvalId }
    }
    finally { $document.Dispose() }
}

function New-ReviewCampaignFloorGrantFact {
    # SPECREW-AUTHORITY-CONTROL: floor-grant
    # Feature 203 T008 (FR-008; DRIFT-052 item 2, ruled 2026-11-08): a campaign whose before-implement verdict was
    # recorded before Specrew snapshotted review budgets has no budget grant. It gets the floor of 2 rounds, citing that
    # verdict: no host order (the engine's first pick that is not the code's writer), the default infrastructure cap, and
    # no plan read. It is not a stop and not a reset; its rounds count from the verdict.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$CampaignId, [Parameter(Mandatory)]$Verdict, [Parameter(Mandatory)][string]$ObservedAt, [AllowEmptyString()][string]$RepoRoot = '')
    $ceiling = Get-ReviewBudgetCeiling -RepoRoot $RepoRoot
    $fact = [pscustomobject][ordered]@{
        schema_version    = '1.0'
        fact_type         = 'budget-grant'
        campaign_id       = $CampaignId
        grant_id          = ('grant-' + (Get-ReviewCampaignStableToken -Value "$CampaignId/budget-floor/$([string]$Verdict.authorization_id)" -Length 20))
        budget_total      = [int]$script:ReviewBudgetFloor
        host_order        = @()
        host_order_stated = $false
        infra_failure_cap = [int]$script:ReviewBudgetDefaultInfraFailureCap
        budget_source     = 'floor-no-grant'
        ceiling           = [int]$ceiling.value
        plan_path         = ''
        plan_hash         = ''
        verdict_entry     = [string]$Verdict.authorization_id
        authority_kind    = 'human'
        observed_at       = $ObservedAt
        floor_reason      = ('The before-implement approval {0}, recorded {1}, was given before Specrew recorded review budgets, so no budget was snapshotted for this campaign. It gets the floor of {2} rounds: one review and one fix verification, with no host order and the default cap, and the plan is not read.' -f [string]$Verdict.authorization_id, [string]$Verdict.recorded_at, [int]$script:ReviewBudgetFloor)
        counts_from       = [string]$Verdict.recorded_at
    }
    # Feature 203 T012 (FR-041): the verdict's typed turn, when the verdict was captured from one.
    $verdictTurn = if ($null -ne $Verdict -and $Verdict.PSObject.Properties['turn_identity']) { [string]$Verdict.turn_identity } else { '' }
    if (-not [string]::IsNullOrWhiteSpace($verdictTurn)) {
        $fact | Add-Member -NotePropertyName turn_identity -NotePropertyValue $verdictTurn.Trim()
        # Borrowed: the floor grant is written at a launch, citing a verdict typed earlier.
        $fact | Add-Member -NotePropertyName turn_identity_source -NotePropertyValue 'cited-verdict'
    }
    return $fact
}

function Get-ReviewCampaignVerdictHistoryEntry {
    # Feature 203 iteration review, round A finding 1: the lifecycle ledger's entry for one recorded verdict, by its
    # authorization id, as a map (the shape the shared verdict matcher hands the sender check), or $null.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$RepoRoot, [AllowEmptyString()][string]$AuthorizationId)
    if ([string]::IsNullOrWhiteSpace($AuthorizationId)) { return $null }
    $path = Join-Path $RepoRoot '.specrew/start-context.json'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
    $context = $null
    try { $context = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 32 -ErrorAction Stop } catch { return $null }
    if ($context -isnot [System.Collections.IDictionary] -or $context['boundary_enforcement'] -isnot [System.Collections.IDictionary]) { return $null }
    foreach ($entry in @($context['boundary_enforcement']['verdict_history'])) {
        if ($entry -is [System.Collections.IDictionary] -and [string]$entry['authorization_id'] -ceq $AuthorizationId) { return $entry }
    }
    return $null
}

function Test-ReviewCampaignVerdictSender {
    # Feature 203 iteration review, round A finding 1 (B5F-066): the before-implement verdict a review budget comes from is
    # used only when the human typed it. The verdict is captured, and its budget snapshotted, at the prompt hook, before the
    # host writes the transcript record that names the sender; the launch is where the budget is used, so the launch runs
    # the same check the boundary matcher runs on that verdict. A declared out-of-band verdict has no captured turn to check.
    # The check comes from the human authority store the entry point named (Import-ReviewCampaignHumanAuthorityStore); a
    # store that cannot be loaded throws authority-store-unavailable, for the launch to refuse under that name.
    [OutputType([bool])]
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$RepoRoot, [AllowNull()]$Entry)
    if ($null -eq $Entry) { return $false }
    if (([string]$Entry['evidence_source']) -notmatch '^hook-captured') { return $true }
    $null = Import-ReviewCampaignHumanAuthorityStore -RequiredFunctions @('Test-SpecrewAuthorizationRecordSender') -ProjectRoot $RepoRoot
    return [bool](Test-SpecrewAuthorizationRecordSender -ProjectRoot $RepoRoot -Record $Entry -Purpose 'before-implement approval this review budget comes from')
}

function Test-ReviewCampaignLegacyVerdictEntry {
    # Feature 207 E93 (b): a verdict entry the pre-203 writer captured - a hook-captured evidence source, and neither the turn
    # identity nor the host that feature 203's writer records. Only the review launch's floor path accepts one.
    [OutputType([bool])]
    param([AllowNull()]$Entry)
    if ($null -eq $Entry -or $Entry -isnot [System.Collections.IDictionary]) { return $false }
    if (([string]$Entry['evidence_source']) -notmatch '^hook-captured') { return $false }
    return ([string]::IsNullOrWhiteSpace([string]$Entry['turn_identity']) -and [string]::IsNullOrWhiteSpace([string]$Entry['host_kind']))
}


function Test-ReviewCampaignLegacyBudgetSource {
    # Feature 207 E99 (the reviewer session's rulings, 14 Dec): ONE RULE FOR A LEGACY BEFORE-IMPLEMENT VERDICT AS A REVIEW
    # BUDGET'S SOURCE, on every path that checks that source - the floor path (no grant yet) and the grant path. E93 (b)
    # accepted it on the floor path only, and that launch wrote the campaign's floor grant citing it, so every later launch
    # took the grant path and was refused. A legacy entry (Test-ReviewCampaignLegacyVerdictEntry) is accepted while it pays
    # for no more than the floor and the human's own typed resets:
    #   - with a grant, only the floor grant (budget_source floor-no-grant) whose allowance is exactly the floor; a planned
    #     (snapshotted) grant, or a floor grant with any other allowance, is an edited store and is refused. A reset never
    #     raises a grant: it opens a new window of the floor (Get-ReviewCampaignRoundBudgetState), so floor plus the typed
    #     resets is exactly this;
    #   - the reset that opens the current window - the campaign's newest reset - passes its own sender rule (an `approved
    #     for allowance reset` the human typed), or the campaign has no reset (the floor window). Older resets opened windows
    #     that are spent and grant nothing now, so they neither help nor block (the reviewer session's ruling, 14 Dec: a
    #     downstream campaign holds two resets recorded before resets kept their turn).
    # An accepted entry is journaled as unverified (legacy-record-no-sender-fields), one row per launch check. Returns $false
    # when the entry is not legacy or is refused; the caller then runs the strict sender check, which refuses it.
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$RepoRoot, [Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId,
        [AllowNull()]$Entry, [AllowNull()]$Grant
    )
    if (-not (Test-ReviewCampaignLegacyVerdictEntry -Entry $Entry)) { return $false }
    if ($null -ne $Grant) {
        if ([string](Get-ReviewAuthorityProperty -Object $Grant -Name 'budget_source') -cne 'floor-no-grant') { return $false }
        $total = 0
        if (-not [int]::TryParse([string](Get-ReviewAuthorityProperty -Object $Grant -Name 'budget_total'), [ref]$total) -or $total -ne [int]$script:ReviewBudgetFloor) { return $false }
    }
    $windowReset = if ([IO.Directory]::Exists($StoreRoot)) { Get-ReviewCampaignLatestBudgetReset -StoreRoot $StoreRoot -CampaignId $CampaignId } else { $null }
    if ($null -ne $windowReset) {
        $turn = [string](Get-ReviewAuthorityProperty -Object $windowReset -Name 'turn_identity')
        if ([string]::IsNullOrWhiteSpace($turn)) { return $false }
        $null = Import-ReviewCampaignHumanAuthorityStore -RequiredFunctions @('Test-SpecrewAuthorizationRecordSender') -ProjectRoot $RepoRoot
        $record = [ordered]@{ fact_type = 'allowance-reset-approval'; authority_kind = 'human'; verdict_text = 'approved for allowance reset'
            evidence_source = 'hook-captured-from-transcript'; turn_identity = $turn.Trim() }
        if (-not [bool](Test-SpecrewAuthorizationRecordSender -ProjectRoot $RepoRoot -Record $record -Purpose 'allowance reset')) { return $false }
    }
    $null = Import-ReviewCampaignHumanAuthorityStore -RequiredFunctions @('Add-SpecrewLegacyAuthorizationAcceptance') -ProjectRoot $RepoRoot
    $null = Add-SpecrewLegacyAuthorizationAcceptance -ProjectRoot $RepoRoot -AuthorizationId ([string]$Entry['authorization_id']) -Purpose 'before-implement approval this review budget comes from'
    return $true
}

function Test-ReviewCampaignAbsentConversationBudgetSource {
    # Feature 207 iteration 002 T026 (FR-076; drift log DRIFT-036 and DRIFT-043): A REVIEW ROUND STILL STARTS WHEN THE
    # CONVERSATION FILE OF THE BEFORE-IMPLEMENT APPROVAL IS GONE. The sender check reads who typed the approval from the
    # conversation file its turn's ledger row names. With that file moved or cleaned away, or the project opened where the
    # file is not, the launch was refused, and typing the approval again records nothing once the boundary is crossed: the
    # iteration could not be reviewed, signed off or closed. So, on both paths of the launch check, an approval that was
    # captured from a typed turn, whose turn has its ledger row, and whose conversation file is not at its path, pays for
    # its review rounds, journaled as unverified (conversation-file-absent). A file that is at its path and does not hold
    # the message, a turn with no row, and a row that names no file are not this case and stay refused by the full check.
    # WHAT THIS WEAKENS: an approval record forged together with a ledger row that names a missing file gets review rounds
    # run. It crosses no step and starts no implementation: the boundary matcher and the stop lines keep the full check
    # (Test-SpecrewAuthorizationRecordSender) and never call this.
    # $false on anything that goes wrong, a store older than this rule included, so the full check decides as before; an
    # approval is accepted here only when its acceptance was journaled.
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$RepoRoot, [AllowNull()]$Entry)
    if ($null -eq $Entry -or $Entry -isnot [System.Collections.IDictionary]) { return $false }
    if (([string]$Entry['evidence_source']) -notmatch '^hook-captured') { return $false }
    $turn = [string]$Entry['turn_identity']
    if ([string]::IsNullOrWhiteSpace($turn)) { return $false }
    try {
        $null = Import-ReviewCampaignHumanAuthorityStore -RequiredFunctions @('Get-SpecrewAuthorizationAbsentConversationRow', 'Add-SpecrewAbsentConversationAcceptance') -ProjectRoot $RepoRoot
        $row = Get-SpecrewAuthorizationAbsentConversationRow -ProjectRoot $RepoRoot -TurnIdentity $turn
        if ($null -eq $row) { return $false }
        $hostKind = if ($row.PSObject.Properties['host_kind']) { [string]$row.host_kind } else { [string]$Entry['host_kind'] }
        $null = Add-SpecrewAbsentConversationAcceptance -ProjectRoot $RepoRoot -TurnIdentity $turn -AuthorizationId ([string]$Entry['authorization_id']) `
            -Purpose 'before-implement approval this review budget comes from' -HostKind $hostKind
        return $true
    }
    catch { return $false }
}

function Import-ReviewCampaignHumanAuthorityStore {
    # Feature 203 iteration 002, round 4's stop (the maintainer's "land it with a preloaded launch, fix the loader in 203",
    # 2026-11-23 22:52 local): ONE LOADER FOR THE HUMAN AUTHORITY STORE. The budget verdict's sender check, the landing of
    # typed stop lines and the stop surface's stored lines all read it. Loaded as one module imported globally (the sender
    # check's own construct, moved here). Returns $true once every required function is present.
    # Feature 207 E86: loaded from the folder Resolve-ContinuousCoReviewHumanAuthorityStoreDirectory names for -ProjectRoot -
    # the root the entry point set, never the project tree - and a store that cannot be loaded throws, starting
    # 'authority-store-unavailable:' with the load error, instead of returning nothing (which the sender check reported as
    # "not typed by you" and the landing as an unexplained missing reader).
    [OutputType([bool])]
    [CmdletBinding()]
    param([Parameter(Mandatory)][string[]]$RequiredFunctions, [AllowNull()][AllowEmptyString()][string]$ProjectRoot)
    $missing = { @($RequiredFunctions | Where-Object { -not (Get-Command -Name $_ -ErrorAction SilentlyContinue) }) }
    if (@(& $missing).Count -eq 0) { return $true }
    if (-not (Get-Command -Name 'Resolve-ContinuousCoReviewHumanAuthorityStoreDirectory' -ErrorAction SilentlyContinue)) {
        . (Join-Path $PSScriptRoot 'human-authority-store-root.ps1')
    }
    $dir = Resolve-ContinuousCoReviewHumanAuthorityStoreDirectory -ProjectRoot $ProjectRoot
    $store = Join-Path $dir 'HumanAuthorityStore.ps1'
    $accessor = Join-Path $dir 'ConversationCaptureAccessor.ps1'
    if (-not ((Test-Path -LiteralPath $store -PathType Leaf) -and (Test-Path -LiteralPath $accessor -PathType Leaf))) {
        throw ("authority-store-unavailable: the human authority store is not at '{0}'" -f $dir)
    }
    try {
        $null = New-Module -Name 'SpecrewAuthorizationSenderCheck' -ArgumentList $accessor, $store -ScriptBlock {
            param($AccessorPath, $StorePath)
            . $AccessorPath
            . $StorePath
            Export-ModuleMember -Function *
        } | Import-Module -Global -Force -DisableNameChecking -PassThru
    }
    catch { throw ("authority-store-unavailable: the human authority store at '{0}' could not be loaded: {1}" -f $dir, $_.Exception.Message) }
    $stillMissing = @(& $missing)
    if ($stillMissing.Count -gt 0) {
        throw ("authority-store-unavailable: the human authority store at '{0}' loaded without {1}" -f $dir, ($stillMissing -join ', '))
    }
    return $true
}

function New-ReviewCampaignAuthorityStoreUnavailableRefusal {
    # Feature 207 E86: the launch refused because the store that checks who typed the before-implement approval could not be
    # loaded. Named for what failed - never "not typed by you", which blamed the human for a load error - with the error.
    param([Parameter(Mandatory)][string]$FeatureId, [Parameter(Mandatory)][string]$IterationNumber, [Parameter(Mandatory)][string]$LoadError)
    return [pscustomobject]@{
        ok = $false; reason = 'authority-store-unavailable'; budget_grant = $null; floor_verdict = $null
        detail = ('Specrew did not start the review for {0} iteration {1}, because it could not load the part that checks who typed the before-implement approval this review budget comes from ({2}). Your approval and your answers are unchanged, and nothing was launched, recorded or spent. Updating Specrew (specrew update) restores that part; should the crew do that?' -f $FeatureId, $IterationNumber, $LoadError)
    }
}

function New-ReviewCampaignVerdictNotConfirmedRefusal {
    param([Parameter(Mandatory)][string]$FeatureId, [Parameter(Mandatory)][string]$IterationNumber, [AllowEmptyString()][string]$AuthorizationId)
    return [pscustomobject]@{
        ok = $false; reason = 'review-budget-verdict-not-confirmed'; budget_grant = $null; floor_verdict = $null
        detail = ('Specrew did not start the review, because it could not confirm that you typed the before-implement approval ({0}) this review budget for {1} iteration {2} comes from: either the message was not typed by you, or the conversation it came from can no longer be found. Nothing was launched, recorded or spent.' -f $(if ([string]::IsNullOrWhiteSpace($AuthorizationId)) { 'not recorded' } else { $AuthorizationId }), $FeatureId, $IterationNumber)
    }
}

function Resolve-ReviewCampaignLaunchAuthority {
    # Feature 203 T008 (FR-003, FR-010): what a launch spends. Read only, so a refusal writes nothing. The campaign's
    # budget grant when there is one; otherwise the recorded before-implement verdict the floor grant will cite; with
    # neither, a refusal. Store corruption throws, for the caller to refuse.
    # Iteration review round A finding 1: either way the verdict is checked for its sender first (Test-ReviewCampaignVerdictSender).
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$RepoRoot, [Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId,
        [Parameter(Mandatory)][string]$FeatureId, [Parameter(Mandatory)][string]$IterationNumber
    )
    $grant = $null
    if ([IO.Directory]::Exists($StoreRoot)) { $grant = Get-ReviewCampaignBudgetGrant -StoreRoot $StoreRoot -CampaignId $CampaignId }
    if ($null -ne $grant) {
        $cited = [string](Get-ReviewAuthorityProperty -Object $grant -Name 'verdict_entry')
        # Feature 207 E99: a legacy verdict under the floor grant its own floor launch wrote, by the one shared rule.
        $legacyAccepted = $false
        try { $legacyAccepted = Test-ReviewCampaignLegacyBudgetSource -RepoRoot $RepoRoot -StoreRoot $StoreRoot -CampaignId $CampaignId -Entry (Get-ReviewCampaignVerdictHistoryEntry -RepoRoot $RepoRoot -AuthorizationId $cited) -Grant $grant }
        catch { if (([string]$_.Exception.Message).StartsWith('authority-store-unavailable:', [StringComparison]::Ordinal)) { return New-ReviewCampaignAuthorityStoreUnavailableRefusal -FeatureId $FeatureId -IterationNumber $IterationNumber -LoadError ([string]$_.Exception.Message) }; throw }
        if ($legacyAccepted) { return [pscustomobject]@{ ok = $true; reason = 'budget-grant'; detail = ''; budget_grant = $grant; floor_verdict = $null; sender = 'legacy-record-no-sender-fields' } }
        # Feature 207 iteration 002 T026 (FR-076): the approval's conversation file is not at its path.
        if (Test-ReviewCampaignAbsentConversationBudgetSource -RepoRoot $RepoRoot -Entry (Get-ReviewCampaignVerdictHistoryEntry -RepoRoot $RepoRoot -AuthorizationId $cited)) {
            return [pscustomobject]@{ ok = $true; reason = 'budget-grant'; detail = ''; budget_grant = $grant; floor_verdict = $null; sender = 'conversation-file-absent' }
        }
        $senderConfirmed = $false
        try { $senderConfirmed = Test-ReviewCampaignVerdictSender -RepoRoot $RepoRoot -Entry (Get-ReviewCampaignVerdictHistoryEntry -RepoRoot $RepoRoot -AuthorizationId $cited) }
        catch { if (([string]$_.Exception.Message).StartsWith('authority-store-unavailable:', [StringComparison]::Ordinal)) { return New-ReviewCampaignAuthorityStoreUnavailableRefusal -FeatureId $FeatureId -IterationNumber $IterationNumber -LoadError ([string]$_.Exception.Message) }; throw }
        if (-not $senderConfirmed) {
            return New-ReviewCampaignVerdictNotConfirmedRefusal -FeatureId $FeatureId -IterationNumber $IterationNumber -AuthorizationId $cited
        }
        return [pscustomobject]@{ ok = $true; reason = 'budget-grant'; detail = ''; budget_grant = $grant; floor_verdict = $null }
    }
    $verdict = Get-ReviewCampaignBeforeImplementVerdict -RepoRoot $RepoRoot -FeatureId $FeatureId -IterationNumber $IterationNumber
    if ($null -ne $verdict) {
        # Feature 207 E93 (b) (the reviewer session's ruling, 13 Dec): A BEFORE-IMPLEMENT APPROVAL RECORDED BEFORE SPECREW KEPT
        # ITS SENDER STILL PAYS FOR THE REVIEW FLOOR. An entry the pre-203 writer captured carries no turn identity and no host,
        # so the sender check has no turn to look up and refused it, and two downstream projects could not start a review mid-
        # implementation, where typing the approval again records nothing. Such an entry - captured, with neither field - is
        # accepted here, on the floor path only, and journaled as unverified (legacy-record-no-sender-fields) so the status
        # health line shows it. It is the iteration's last before-implement verdict (Get-ReviewCampaignBeforeImplementVerdict),
        # so a later verdict that carries a turn identity is checked instead; a budget grant citing it, the boundary matcher
        # and the stop lines keep the full check (Test-SpecrewAuthorizationRecordSender), which still refuses it.
        # Feature 207 E99: by the one shared rule (Test-ReviewCampaignLegacyBudgetSource), no grant yet.
        $floorEntry = Get-ReviewCampaignVerdictHistoryEntry -RepoRoot $RepoRoot -AuthorizationId ([string]$verdict.authorization_id)
        $floorLegacy = $false
        if (Test-ReviewCampaignLegacyVerdictEntry -Entry $floorEntry) {
            try { $floorLegacy = Test-ReviewCampaignLegacyBudgetSource -RepoRoot $RepoRoot -StoreRoot $StoreRoot -CampaignId $CampaignId -Entry $floorEntry -Grant $null }
            catch { if (([string]$_.Exception.Message).StartsWith('authority-store-unavailable:', [StringComparison]::Ordinal)) { return New-ReviewCampaignAuthorityStoreUnavailableRefusal -FeatureId $FeatureId -IterationNumber $IterationNumber -LoadError ([string]$_.Exception.Message) }; throw }
            if ($floorLegacy) { return [pscustomobject]@{ ok = $true; reason = 'budget-floor'; detail = ''; budget_grant = $null; floor_verdict = $verdict; sender = 'legacy-record-no-sender-fields' } }
        }
        # Feature 207 iteration 002 T026 (FR-076): the approval's conversation file is not at its path.
        if (Test-ReviewCampaignAbsentConversationBudgetSource -RepoRoot $RepoRoot -Entry $floorEntry) {
            return [pscustomobject]@{ ok = $true; reason = 'budget-floor'; detail = ''; budget_grant = $null; floor_verdict = $verdict; sender = 'conversation-file-absent' }
        }
        $senderConfirmed = $false
        try { $senderConfirmed = Test-ReviewCampaignVerdictSender -RepoRoot $RepoRoot -Entry (Get-ReviewCampaignVerdictHistoryEntry -RepoRoot $RepoRoot -AuthorizationId ([string]$verdict.authorization_id)) }
        catch { if (([string]$_.Exception.Message).StartsWith('authority-store-unavailable:', [StringComparison]::Ordinal)) { return New-ReviewCampaignAuthorityStoreUnavailableRefusal -FeatureId $FeatureId -IterationNumber $IterationNumber -LoadError ([string]$_.Exception.Message) }; throw }
        if (-not $senderConfirmed) {
            return New-ReviewCampaignVerdictNotConfirmedRefusal -FeatureId $FeatureId -IterationNumber $IterationNumber -AuthorizationId ([string]$verdict.authorization_id)
        }
        return [pscustomobject]@{ ok = $true; reason = 'budget-floor'; detail = ''; budget_grant = $null; floor_verdict = $verdict }
    }
    # Feature 207 iteration 002 T002 (FR-060, E220): the approval is on record and the step record names another iteration.
    # The refusal names that cause and the one step that ends it; the review command runs that step itself before it gets
    # here (scripts/specrew-review.ps1), so this is what any other caller, or a repair that could not run, is told.
    $otherIteration = Get-ReviewCampaignStepRecordOtherIteration -RepoRoot $RepoRoot -FeatureId $FeatureId -IterationNumber $IterationNumber
    if ($null -ne $otherIteration) {
        return [pscustomobject]@{
            ok = $false; reason = 'review-budget-step-record-names-another-iteration'; budget_grant = $null; floor_verdict = $null
            detail = ("Specrew did not start the review for {0} iteration {1}, because the project's step record still names iteration {2}, so the before-implement approval on record for {0} was not matched to iteration {1}. Your approval stands, and nothing was launched, recorded or spent. One step brings the step record up to date and asks for no new approval: the before-implement sync for iteration {1} (sync-boundary-state.ps1 -BoundaryType before-implement -FeatureRef {0} -IterationNumber {1}). Should the crew run it and start the review again?" -f $FeatureId, $IterationNumber, [string]$otherIteration.session_iteration)
        }
    }
    return [pscustomobject]@{
        ok = $false; reason = 'review-budget-no-verdict'; budget_grant = $null; floor_verdict = $null
        detail = ('Specrew did not start the review, because no before-implement approval is recorded for {0} iteration {1}, and review rounds are approved with the implementation, so there is no review budget to spend. Nothing was launched, recorded or spent. Once this iteration has its before-implement approval (approved for before-implement), run the review again.' -f $FeatureId, $IterationNumber)
    }
}

function Add-ReviewCampaignLaunchGrant {
    # Feature 203 T008 (FR-010): the one-slot grant a launch reserves, minted from the budget grant (or the reset that
    # topped it up), never from a per-round approval. The budget gate has already confirmed a round is left; this only
    # gives the reservation a slot. A slot that a pre-invocation failure released is reused, not minted again. Two
    # launches racing derive the same ordinal and so the same grant: one wins its slot, the other is refused.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId, [Parameter(Mandatory)][string]$AuthorityRef, [Parameter(Mandatory)][string]$ObservedAt,
        [AllowEmptyString()][string]$ReviewerHost = '',
        # Feature 203 T012 (FR-041): the typed turn of the grant or reset that opened the window ($AuthorityRef).
        [AllowEmptyString()][string]$TurnIdentity = '')
    $grants = @(Get-ReviewAuthorityCampaignFacts -StoreRoot $StoreRoot -CampaignId $CampaignId -Kind grants)
    $state = Get-ReviewCampaignAllowanceState -CampaignId $CampaignId -Grants $grants `
        -Reservations @(Get-ReviewAuthorityCampaignFacts -StoreRoot $StoreRoot -CampaignId $CampaignId -Kind reservations) `
        -Spends @(Get-ReviewAuthorityCampaignFacts -StoreRoot $StoreRoot -CampaignId $CampaignId -Kind spend) `
        -Releases @(Get-ReviewAuthorityCampaignFacts -StoreRoot $StoreRoot -CampaignId $CampaignId -Kind releases)
    if (-not $state.valid) { throw ('review-store-corruption:allowance-invalid:' + (@($state.errors) -join ',')) }
    if (@($state.available).Count -gt 0) { return $null }
    $ordinal = @($grants | Where-Object { [string](Get-ReviewAuthorityProperty -Object $_ -Name 'authorization_ref') -ceq $AuthorityRef }).Count + 1
    $fact = [pscustomobject][ordered]@{
        schema_version = '1.0'; fact_type = 'grant'; campaign_id = $CampaignId
        grant_id = ('grant-' + (Get-ReviewCampaignStableToken -Value "$CampaignId/$AuthorityRef/launch/$ordinal" -Length 20))
        slots = 1; authority_kind = 'human'; authorization_ref = $AuthorityRef; observed_at = $ObservedAt
    }
    # Feature 203 T008 (FR-009): the reviewer the engine chose for this round, which an empty host order approves.
    if (-not [string]::IsNullOrWhiteSpace($ReviewerHost)) { $fact | Add-Member -NotePropertyName reviewer_host -NotePropertyValue $ReviewerHost.Trim().ToLowerInvariant() }
    if (-not [string]::IsNullOrWhiteSpace($TurnIdentity)) {
        $fact | Add-Member -NotePropertyName turn_identity -NotePropertyValue $TurnIdentity.Trim()
        # Borrowed from the grant or reset that opened the window, not typed for this launch.
        $fact | Add-Member -NotePropertyName turn_identity_source -NotePropertyValue 'window'
    }
    try { $null = Add-ReviewCampaignGrantFact -StoreRoot $StoreRoot -Fact $fact }
    catch {
        # The same ordinal minted by a concurrent launch, with its own time: that launch's grant is the one.
        if ($_.Exception.Message -notlike 'review-store-corruption:conflicting-immutable-fact:*') { throw }
    }
    return $fact
}

function Add-ReviewCampaignAllowedReviewerFact {
    # SPECREW-AUTHORITY-CONTROL: allowed-reviewer
    # Feature 203 T008 (FR-009, FR-006(d)): the human's `allow reviewer <host>` appends that reviewer to the campaign's
    # approved order. Immutable and idempotent: allowing the same reviewer twice records it once.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId, [Parameter(Mandatory)][string]$HostName,
        [Parameter(Mandatory)][string]$AuthorizationRef, [Parameter(Mandatory)][string]$ObservedAt,
        # Feature 203 T012 (FR-041): the typed turn of the `allow reviewer <host>` line.
        [AllowEmptyString()][string]$TurnIdentity = '')
    $name = $HostName.Trim().ToLowerInvariant()
    $fact = [pscustomobject][ordered]@{
        schema_version = '1.0'; fact_type = 'allowed-reviewer'; campaign_id = $CampaignId; host = $name
        authority_kind = 'human'; authorization_ref = $AuthorizationRef; observed_at = $ObservedAt
    }
    if (-not [string]::IsNullOrWhiteSpace($TurnIdentity)) { $fact | Add-Member -NotePropertyName turn_identity -NotePropertyValue $TurnIdentity.Trim() }
    $relative = (Get-ReviewAuthorityCampaignRelativeRoot -CampaignId $CampaignId) + "/allowed-reviewers/$name.json"
    try { return Write-ReviewAuthorityImmutableFact -StoreRoot $StoreRoot -RelativePath $relative -Fact $fact -ContractName AllowedReviewerFact -ExpectedCampaignId $CampaignId }
    catch {
        # Allowed already, under another reference or time: the reviewer is in the order, which is all the fact says.
        if ($_.Exception.Message -like 'review-store-corruption:conflicting-immutable-fact:*') { return $null }
        throw
    }
}

function Get-ReviewCampaignAllowedReviewers {
    # The reviewers the human allowed with `allow reviewer <host>`, in the order they were allowed.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId)
    $relative = (Get-ReviewAuthorityCampaignRelativeRoot -CampaignId $CampaignId) + '/allowed-reviewers'
    $path = Get-ReviewAuthorityStorePath -StoreRoot $StoreRoot -RelativePath $relative
    if (-not [IO.Directory]::Exists($path)) { return @() }
    $facts = foreach ($file in [IO.Directory]::EnumerateFiles($path, '*.json', [IO.SearchOption]::TopDirectoryOnly)) {
        Read-ReviewAuthorityFactFile -Path $file -ContractName AllowedReviewerFact -ExpectedCampaignId $CampaignId
    }
    return @($facts | Sort-Object -Property { ConvertTo-ReviewAuthorityTimestamp -Value (Get-ReviewAuthorityProperty -Object $_ -Name 'observed_at') -FieldName 'allowed-reviewer.observed_at' } |
            ForEach-Object { [string](Get-ReviewAuthorityProperty -Object $_ -Name 'host') })
}

function Get-ReviewCampaignReviewerCatalog {
    # The project's reviewer catalog (its reviewer-hosts file), or $null when it has none or it cannot be read.
    param([Parameter(Mandatory)][string]$RepoRoot, [AllowEmptyString()][string]$ReviewerConfigPath = '')
    $path = if ([string]::IsNullOrWhiteSpace($ReviewerConfigPath)) { Join-Path $RepoRoot '.specrew/reviewer-hosts.json' } else { $ReviewerConfigPath }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
    if (-not (Get-Command -Name 'Get-ContinuousCoReviewReviewerHostCatalog' -ErrorAction SilentlyContinue)) { return $null }
    try { return Get-ContinuousCoReviewReviewerHostCatalog -Configuration (Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 100) }
    catch { return $null }
}

function Resolve-ReviewCampaignReviewerHost {
    # Feature 203 T008 (FR-009, FR-006(d); DRIFT-052 item 4, ruled 2026-11-08): THE ENGINE CHOOSES THE REVIEWER.
    #
    # The approved order is the budget grant's host order, plus every reviewer the human allowed since. A grant that
    # states no order approves exactly one reviewer: the engine's first pick that is not the code's writer, recorded on
    # that round's launch grant and read back from it for every later round. The current reviewer is the first in the
    # order with fewer than infra_failure_cap consecutive infrastructure failures (invoked runs that brought back no
    # complete review) since the last spent round. With every reviewer in the order past the cap, the cycle stops at (d)
    # and names the reviewer the engine would try next. With no catalog to pick from, the launch's own reviewer is the
    # first one (round B finding 3). Only with no order, no reviewer set up and no reviewer named for the launch is
    # nothing enforced (Enforced = $false).
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$RepoRoot, [Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId,
        [AllowEmptyString()][string]$ReviewerConfigPath = '', [AllowEmptyString()][string]$CodeWriterHost = '',
        # The reviewer the command would run this launch on: the first reviewer when there is no catalog to pick from.
        [AllowEmptyString()][string]$LaunchHost = ''
    )
    $grant = Get-ReviewCampaignBudgetGrant -StoreRoot $StoreRoot -CampaignId $CampaignId
    $cap = if ($null -ne $grant) { [int](Get-ReviewAuthorityProperty -Object $grant -Name 'infra_failure_cap') } else { [int]$script:ReviewBudgetDefaultInfraFailureCap }
    if ($cap -lt 1) { $cap = [int]$script:ReviewBudgetDefaultInfraFailureCap }
    $order = [Collections.Generic.List[string]]::new()
    if ($null -ne $grant) {
        # Assigned before wrapping: the accessor returns a collection unenumerated, so @(accessor) is one element.
        $grantOrder = Get-ReviewAuthorityProperty -Object $grant -Name 'host_order'
        foreach ($h in @($grantOrder)) {
            $name = ([string]$h).Trim().ToLowerInvariant()
            if (-not [string]::IsNullOrWhiteSpace($name) -and -not $order.Contains($name)) { $order.Add($name) }
        }
    }
    $catalog = Get-ReviewCampaignReviewerCatalog -RepoRoot $RepoRoot -ReviewerConfigPath $ReviewerConfigPath
    $writer = ([string]$CodeWriterHost).Trim().ToLowerInvariant()
    $pickFrom = {
        param([string[]]$Excluded)
        if ($null -eq $catalog -or -not (Get-Command -Name 'Select-ContinuousCoReviewReviewerCandidate' -ErrorAction SilentlyContinue)) { return '' }
        $remaining = @($catalog.hosts | Where-Object { @($Excluded) -notcontains ([string]$_.host).ToLowerInvariant() })
        if ($remaining.Count -eq 0) { return '' }
        $candidate = Select-ContinuousCoReviewReviewerCandidate -Catalog ([pscustomobject]@{ hosts = $remaining }) -CodeWriterHost $writer
        if ($null -eq $candidate) { return '' }
        return ([string]$candidate.host).ToLowerInvariant()
    }
    if ($order.Count -eq 0) {
        # The approved one, as the first round recorded it; before any round, the engine's pick now.
        $recorded = @(Get-ReviewAuthorityCampaignFacts -StoreRoot $StoreRoot -CampaignId $CampaignId -Kind grants |
                Where-Object { -not [string]::IsNullOrWhiteSpace([string](Get-ReviewAuthorityProperty -Object $_ -Name 'reviewer_host')) } |
                Sort-Object -Property { ConvertTo-ReviewAuthorityTimestamp -Value (Get-ReviewAuthorityProperty -Object $_ -Name 'observed_at') -FieldName 'grant.observed_at' }) | Select-Object -First 1
        $first = if ($null -ne $recorded) { ([string](Get-ReviewAuthorityProperty -Object $recorded -Name 'reviewer_host')).ToLowerInvariant() } else { & $pickFrom @() }
        # Iteration review round B finding 3 (FR-009, FR-006(d)): with no catalog to pick from, the reviewer this launch runs
        # on (an explicit --host, or the command's own default) is the approved first one, recorded on its launch grant, so
        # infra_failure_cap counts its failures and the cycle still stops at (d).
        if ([string]::IsNullOrWhiteSpace($first)) { $first = ([string]$LaunchHost).Trim().ToLowerInvariant() }
        if (-not [string]::IsNullOrWhiteSpace($first)) { $order.Add($first) }
    }
    # SPECREW-AUTHORITY-CONSUMER: allowed-reviewer
    foreach ($allowed in @(Get-ReviewCampaignAllowedReviewers -StoreRoot $StoreRoot -CampaignId $CampaignId)) {
        if (-not [string]::IsNullOrWhiteSpace($allowed) -and -not $order.Contains($allowed)) { $order.Add($allowed) }
    }
    if ($order.Count -eq 0) { return [pscustomobject]@{ Enforced = $false; Host = ''; Order = @(); NextHost = ''; Cap = $cap; Exhausted = $false } }

    $failures = @{}
    $results = @(Get-ReviewAuthorityCampaignRunResults -StoreRoot $StoreRoot -CampaignId $CampaignId |
            Sort-Object -Property { ConvertTo-ReviewAuthorityTimestamp -Value (Get-ReviewAuthorityProperty -Object $_ -Name 'started_at') -FieldName 'review-result.started_at' })
    foreach ($result in $results) {
        if ([string](Get-ReviewAuthorityProperty -Object $result -Name 'runtime_outcome') -in @('preflight-failed', 'claim-contended', 'launch-failed')) { continue }
        if (Test-ReviewResultSpendsRound -Result $result) { $failures = @{}; continue }
        $ranOn = ([string](Get-ReviewAuthorityProperty -Object $result -Name 'reviewer_host')).ToLowerInvariant()
        if ([string]::IsNullOrWhiteSpace($ranOn)) { continue }
        $failures[$ranOn] = 1 + $(if ($failures.ContainsKey($ranOn)) { [int]$failures[$ranOn] } else { 0 })
    }
    $current = @($order | Where-Object { -not $failures.ContainsKey($_) -or [int]$failures[$_] -lt $cap }) | Select-Object -First 1
    if ($null -ne $current) { return [pscustomobject]@{ Enforced = $true; Host = [string]$current; Order = @($order); NextHost = ''; Cap = $cap; Exhausted = $false } }
    return [pscustomobject]@{ Enforced = $true; Host = ''; Order = @($order); NextHost = (& $pickFrom @($order)); Cap = $cap; Exhausted = $true }
}

function Format-ReviewCampaignHostOrderExhaustedDetail {
    param([Parameter(Mandatory)]$Decision)
    $order = (@($Decision.Order) -join ', ')
    $next = [string]$Decision.NextHost
    $lead = 'Specrew did not start another review round, because every reviewer in the approved order ({0}) failed to bring back a complete review {1} times in a row, so the next reviewer is outside the order that was approved. Nothing was launched, recorded or spent.' -f $order, [int]$Decision.Cap
    if ([string]::IsNullOrWhiteSpace($next)) {
        return ($lead + ' No other reviewer is set up for this project. Once the human has named one: specrew review --host <name> --authorization-ref reviewer-chosen-by-human, then the human can type allow reviewer <name>.')
    }
    return ($lead + (' The next reviewer would be {0}. To continue with it, the human can type, as a normal chat message (a reply inside a question UI or picker is not captured): allow reviewer {0}' -f $next))
}

function Format-ReviewCampaignBudgetSpentDetail {
    param([Parameter(Mandatory)]$BudgetState)
    $since = if ([string]$BudgetState.budget_source -ceq 'reset') { ' since the last allowance reset' } else { '' }
    $running = if ([int]$BudgetState.in_flight -gt 0) { (' {0} more {1} still running.' -f [int]$BudgetState.in_flight, $(if ([int]$BudgetState.in_flight -eq 1) { 'round is' } else { 'rounds are' })) } else { '' }
    return ('Specrew did not start another review round, because this iteration''s review budget is used: {0} of {1} rounds{2}.{3} Nothing was launched, recorded or spent. The human can type approved for allowance reset, as a normal chat message (a reply inside a question UI or picker is not captured); it grants one fix round and one verification round.' -f [int]$BudgetState.rounds_used, [int]$BudgetState.budget_total, $since, $running)
}

# ---------------------------------------------------------------------------------------------------------------------
# Feature 203 T008 step (iii) (FR-005, FR-006, FR-011, FR-013; DRIFT-052 items 3 and 5, and the 2026-11-09 ruling on stop
# (c)): THE LOOP RUNS WITHOUT A HUMAN UNTIL ONE OF FOUR STOPS.
#
# Before step (iii) every round that collected a review wrote a pending pause, and the next round waited for the human's
# answer or for the files to move. Now a round writes a pause fact only for a stop: (a) the budget spent with findings
# open, (b) a dispute or a proposed deferral, (c) a judgment call, which includes a reviewer that changed the frozen copy
# it reviewed, and (d) a next reviewer outside the approved order. A clean round ends the review; a fix-needed round hands
# straight back to the crew, and the next round is refused, for free, until the files have moved.
#
# What is open is read from the results, never stored as a count: a finding from a round, or from a run that brought back
# only part of a review, stays open until a later complete round on moved files does not report it again (a fix), or the
# human's typed line defers or drops it. A pause written before step (iii) carries no stop_kind; it is history and stops
# nothing.
# ---------------------------------------------------------------------------------------------------------------------
$script:ReviewCampaignGatingSeverities = @('blocking', 'major')

function Get-ReviewCampaignFindingKey {
    # A finding is identified by the id the controller gave it when it was reported (maintainer ruling 2026-11-09). Its
    # location and title are not identity: a reworded title or a shifted line would make an open finding look "not reported
    # again", and it would close with nobody fixing it.
    [OutputType([string])]
    param([Parameter(Mandatory)]$Finding)
    return [string](Get-ReviewAuthorityProperty -Object $Finding -Name 'finding_id')
}

# Feature 207 round 13 (finding-3ea8cce38126191d; the reviewer session's ruling, 21:4x local, 24 Dec): ONE RULE FOR FINDING
# IDENTITY - exact, ordinal, canonical ids. The open-findings map was a PowerShell [ordered] dictionary (case-insensitive)
# while the still-open set was ordinal, so FINDING-<ID> resolved closed finding-<id> that the same review kept open. Every
# map keyed by a finding id, and every comparison of one, goes through this comparer: an answer that names no finding
# exactly closes nothing.
$script:ReviewCampaignFindingIdComparer = [StringComparer]::Ordinal

function New-ReviewCampaignFindingIdMap {
    # An insertion-ordered map keyed by exact finding id. Written with the comma so the empty map is not unrolled to nothing.
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param()
    return , ([System.Collections.Specialized.OrderedDictionary]::new($script:ReviewCampaignFindingIdComparer))
}

function Test-ReviewCampaignFindingIdEquals {
    [OutputType([bool])]
    param([AllowNull()][AllowEmptyString()][string]$Left, [AllowNull()][AllowEmptyString()][string]$Right)
    return [string]::Equals([string]$Left, [string]$Right, [StringComparison]::Ordinal)
}

function Add-ReviewCampaignFindingDisposition {
    # SPECREW-AUTHORITY-CONTROL: finding-disposition
    # The human's typed `defer finding <id> to <destination>`, `drop finding <id>` or `fix finding <id>`, for one open
    # finding. Immutable; a second answer for the same finding is a new fact, and the newest one stands.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId, [Parameter(Mandatory)][string]$FindingKey,
        [Parameter(Mandatory)][ValidateSet('defer', 'drop', 'fix')][string]$Answer, [AllowEmptyString()][string]$Argument = '',
        [Parameter(Mandatory)][string]$AuthorizationRef, [Parameter(Mandatory)][string]$ObservedAt,
        # Feature 203 T012 (FR-041): the typed turn of the finding's answer.
        [AllowEmptyString()][string]$TurnIdentity = ''
    )
    $fact = [pscustomobject][ordered]@{
        schema_version = '1.0'; fact_type = 'finding-disposition'; campaign_id = $CampaignId; finding_key = $FindingKey
        answer = $Answer; argument = $Argument; authority_kind = 'human'; authorization_ref = $AuthorizationRef; observed_at = $ObservedAt
    }
    # Only a deferral names a destination; an empty argument is left out rather than stored empty.
    if ([string]::IsNullOrWhiteSpace($Argument)) { $fact.PSObject.Properties.Remove('argument') }
    if (-not [string]::IsNullOrWhiteSpace($TurnIdentity)) { $fact | Add-Member -NotePropertyName turn_identity -NotePropertyValue $TurnIdentity.Trim() }
    $token = Get-ReviewCampaignStableToken -Value ('{0}/{1}/{2}/{3}' -f $FindingKey, $Answer, $Argument, $ObservedAt) -Length 20
    $relative = (Get-ReviewAuthorityCampaignRelativeRoot -CampaignId $CampaignId) + "/finding-dispositions/disp-$token.json"
    return Write-ReviewAuthorityImmutableFact -StoreRoot $StoreRoot -RelativePath $relative -Fact $fact -ContractName FindingDispositionFact -ExpectedCampaignId $CampaignId
}

function Get-ReviewCampaignFindingDispositions {
    # The newest typed answer per finding key.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId)
    $relative = (Get-ReviewAuthorityCampaignRelativeRoot -CampaignId $CampaignId) + '/finding-dispositions'
    $directory = Get-ReviewAuthorityStorePath -StoreRoot $StoreRoot -RelativePath $relative
    # Feature 207 round 13: keyed by exact finding id (a PowerShell @{} ignores case).
    $latest = [hashtable]::new($script:ReviewCampaignFindingIdComparer)
    if (-not [IO.Directory]::Exists($directory)) { return $latest }
    $facts = foreach ($file in [IO.Directory]::EnumerateFiles($directory, '*.json', [IO.SearchOption]::TopDirectoryOnly)) {
        # Feature 207 round 14: the fact a replaced line leaves (its reference says which line replaced it) records that its turn
        # was used. It is no decision about the finding, whatever its time.
        $read = Read-ReviewAuthorityFactFile -Path $file -ContractName FindingDispositionFact -ExpectedCampaignId $CampaignId
        if (-not ([string](Get-ReviewAuthorityProperty -Object $read -Name 'authorization_ref')).StartsWith('superseded-by:', [StringComparison]::Ordinal)) { $read }
    }
    foreach ($fact in @($facts | Sort-Object -Property { ConvertTo-ReviewAuthorityTimestamp -Value (Get-ReviewAuthorityProperty -Object $_ -Name 'observed_at') -FieldName 'finding-disposition.observed_at' })) {
        $latest[[string](Get-ReviewAuthorityProperty -Object $fact -Name 'finding_key')] = $fact
    }
    return $latest
}

function Get-ReviewCampaignStoredTypedLines {
    # SPECREW-AUTHORITY-CONSUMER: stop-answer
    # Feature 207 iteration 002, review round 1 (finding-61bb9816e5aade2e): THE TYPED STOP LINES SPECREW STORED AND APPLIED
    # FOR THIS CAMPAIGN. The prompt hook stores the human's `defer finding`, `drop finding` or `fix finding` line when they
    # send it, beside the review store (.specrew/review/stop-answer/<the stop's run>/), and the landing stamps the record
    # with the reference of the fact the line became, after the sender check. This reads those records and nothing else:
    # the conversation file is not opened again, so a host that cleans up its transcripts brings no finding back. A record
    # counts when it is a human stop line of this campaign, its text still has its recorded hash, the one recognizer
    # reads a finding line in that text (the stored answer, finding and argument are never trusted), and it is stamped.
    # The records are files in the project like the dispositions: this ties a disposition to what the capture left when
    # the line was typed; it does not make either file impossible to write by hand. Any failure returns no line (the
    # finding then stays open).
    [OutputType([object[]])]
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId)
    $lines = [Collections.Generic.List[object]]::new()
    try {
        $fullStore = [IO.Path]::GetFullPath($StoreRoot)
        $reviewRoot = Split-Path -Parent $fullStore
        $answerRoot = Join-Path $reviewRoot 'stop-answer'
        if (-not [IO.Directory]::Exists($answerRoot)) { return @() }
        $projectRoot = if ((($fullStore -replace '\\', '/') -split '/' | Select-Object -Last 3) -join '/' -ceq '.specrew/review/authority') { Split-Path -Parent (Split-Path -Parent $reviewRoot) } else { $reviewRoot }
        $null = Import-ReviewCampaignHumanAuthorityStore -RequiredFunctions @('Get-SpecrewStopAnswerShape') -ProjectRoot $projectRoot
        foreach ($directory in [IO.Directory]::EnumerateDirectories($answerRoot)) {
            foreach ($file in [IO.Directory]::EnumerateFiles($directory, '*.json', [IO.SearchOption]::TopDirectoryOnly)) {
                $record = $null
                try { $record = [IO.File]::ReadAllText($file, [Text.Encoding]::UTF8) | ConvertFrom-Json -Depth 8 -ErrorAction Stop } catch { continue }
                if ($null -eq $record) { continue }
                if ([string](Get-ReviewAuthorityProperty -Object $record -Name 'fact_type') -cne 'review-stop-answer' -or [string](Get-ReviewAuthorityProperty -Object $record -Name 'authority_kind') -cne 'human') { continue }
                if ([string](Get-ReviewAuthorityProperty -Object $record -Name 'campaign_id') -cne $CampaignId) { continue }
                $text = [string](Get-ReviewAuthorityProperty -Object $record -Name 'verdict_text')
                $hash = ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text)))).ToLowerInvariant()
                if ([string](Get-ReviewAuthorityProperty -Object $record -Name 'response_hash') -cne $hash) { continue }
                $shape = Get-SpecrewStopAnswerShape -Text $text
                if ($null -eq $shape -or [string]$shape.Answer -cnotin @('defer', 'drop')) { continue }
                $stamp = [string](Get-ReviewAuthorityProperty -Object $record -Name 'authorization_ref')
                if ([string]::IsNullOrWhiteSpace([string](Get-ReviewAuthorityProperty -Object $record -Name 'spent_at')) -or $stamp -cne ('typed-stop-answer:' + $hash.Substring(0, 32))) { continue }
                $lines.Add([pscustomobject]@{
                        reference = $stamp; answer = [string]$shape.Answer; finding = [string]$shape.Finding; argument = [string]$shape.Argument
                        turn_identity = [string](Get-ReviewAuthorityProperty -Object $record -Name 'turn_identity')
                    }) | Out-Null
            }
        }
    }
    catch { return @() }
    return $lines.ToArray()
}

function Test-ReviewCampaignFindingDispositionIsTyped {
    # Feature 207 iteration 002, review round 1 (finding-61bb9816e5aade2e): is this defer or drop disposition the fact one
    # stored, applied typed line became? Its reference is that line's stamp, the line says the same answer about this
    # finding (by its id or its key, exactly), a deferral names the same destination, and a disposition that names its
    # turn names the line's turn.
    [OutputType([bool])]
    param([Parameter(Mandatory)]$Disposition, [Parameter(Mandatory)]$Finding, [AllowEmptyCollection()][object[]]$StoredLines = @())
    $reference = [string](Get-ReviewAuthorityProperty -Object $Disposition -Name 'authorization_ref')
    $answer = [string](Get-ReviewAuthorityProperty -Object $Disposition -Name 'answer')
    $argument = [string](Get-ReviewAuthorityProperty -Object $Disposition -Name 'argument')
    $turn = [string](Get-ReviewAuthorityProperty -Object $Disposition -Name 'turn_identity')
    foreach ($line in @($StoredLines)) {
        if ($null -eq $line -or [string]$line.reference -cne $reference -or [string]$line.answer -cne $answer) { continue }
        if (-not ((Test-ReviewCampaignFindingIdEquals -Left ([string]$line.finding) -Right ([string]$Finding.finding_id)) -or (Test-ReviewCampaignFindingIdEquals -Left ([string]$line.finding) -Right ([string]$Finding.finding_key)))) { continue }
        if ($answer -ceq 'defer' -and [string]$line.argument -cne $argument) { continue }
        if (-not [string]::IsNullOrWhiteSpace($turn) -and [string]$line.turn_identity -cne $turn) { continue }
        return $true
    }
    return $false
}

$script:ReviewTreeObjectIds = [Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)

function Get-ReviewTreeObjectId {
    # The id git has for one path in one stored tree (a file's or a folder's), '' when the tree or the path is not there.
    # Git's own lookup, so a path is matched exactly as it is written, on every system. An id found is kept for the process:
    # a tree never changes.
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$ProjectRoot, [AllowEmptyString()][string]$TreeId, [Parameter(Mandatory)][string]$Path)
    if ($TreeId -cnotmatch '^([0-9a-f]{40}|[0-9a-f]{64})$') { return '' }
    $key = $ProjectRoot + "`n" + $TreeId + ':' + $Path
    if ($script:ReviewTreeObjectIds.ContainsKey($key)) { return $script:ReviewTreeObjectIds[$key] }
    $id = & git -C $ProjectRoot rev-parse --verify --quiet ($TreeId + ':' + $Path) 2>$null
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace([string]$id)) { return '' }
    $script:ReviewTreeObjectIds[$key] = [string]$id
    return [string]$id
}

function Get-ReviewFindingPlacePaths {
    # Feature 207 iteration 003 T008 (FR-093, FR-084): THE PATHS AT A FINDING'S PLACE, for every rule that asks. A place is
    # the reviewer's free text, mostly "path:line"; it can name several. Each path is one git tracks in the given tree,
    # written as git writes it. readable is $false when the text names no such path, or also something that looks like a path
    # and is none: then the place as a whole is not known.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ProjectRoot, [AllowNull()]$Location, [AllowEmptyString()][string]$TreeId)
    $text = if ($null -eq $Location) { '' } elseif ($Location -is [string]) { $Location } else { [string](Get-ReviewAuthorityProperty -Object $Location -Name 'path') }
    $clean = {
        param([string]$Value)
        $path = $Value.Trim().Trim([char[]]@([char]96, [char]34, [char]39, '(', ')', '[', ']', '<', '>')).Replace([char]92, [char]47)
        $path = [regex]::Replace($path, '(:\d+([-:]\d+)*|#L\d+(-L?\d+)?):?$', '')
        $path = [regex]::Replace($path, '^(\./)+', '').TrimEnd('/')
        # A step out of the tree, or a path from the root of a disk, is not a path of the project.
        if ($path -eq '' -or @($path -split '/' | Where-Object { $_ -cin @('', '.', '..') }).Count -gt 0) { return '' }
        return $path
    }
    $whole = & $clean $text
    if ($whole -and (Get-ReviewTreeObjectId -ProjectRoot $ProjectRoot -TreeId $TreeId -Path $whole)) { return [pscustomobject]@{ readable = $true; paths = [string[]]@($whole) } }
    $paths = [Collections.Generic.List[string]]::new(); $unread = $false
    foreach ($token in @([regex]::Split($text, '[\s,;]+') | Where-Object { $_ })) {
        $path = & $clean $token
        if ($path -and (Get-ReviewTreeObjectId -ProjectRoot $ProjectRoot -TreeId $TreeId -Path $path)) { if (-not $paths.Contains($path)) { $paths.Add($path) | Out-Null } }
        elseif ($token -match '[\\/]|\.[A-Za-z]') { $unread = $true }
    }
    return [pscustomobject]@{ readable = ($paths.Count -gt 0 -and -not $unread); paths = $paths.ToArray() }
}

function Get-ReviewStoreProjectRoot {
    # Feature 207 iteration 003 T014 (the Linux jobs on 47217458e): the project whose review store this is
    # (<project>/.specrew/review/authority), or '' for a store in any other place, which tells nothing about a project.
    # In any letter case: a disk that takes another case reaches the same store.
    # Three folders up from there is another folder, or none near the top of the disk.
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$StoreRoot)
    $full = [IO.Path]::GetFullPath($StoreRoot).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
    if ((($full -replace '\\', '/') -split '/' | Select-Object -Last 3) -join '/' -ine '.specrew/review/authority') { return '' }
    return [string](Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $full)))
}

function Test-ReviewFindingPlaceUnchanged {
    # Whether every path at a finding's place is the same in the two trees. A place that cannot be read in the first tree, or
    # a tree that is no longer there, is not unchanged. Nor is one of a project that is not known.
    [OutputType([bool])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$ProjectRoot, [AllowNull()]$Location, [AllowEmptyString()][string]$FromTree, [AllowEmptyString()][string]$ToTree)
    if (-not $ProjectRoot) { return $false }
    $place = Get-ReviewFindingPlacePaths -ProjectRoot $ProjectRoot -Location $Location -TreeId $FromTree
    if (-not $place.readable) { return $false }
    foreach ($path in $place.paths) {
        $from = Get-ReviewTreeObjectId -ProjectRoot $ProjectRoot -TreeId $FromTree -Path $path
        if (-not $from -or $from -cne (Get-ReviewTreeObjectId -ProjectRoot $ProjectRoot -TreeId $ToTree -Path $path)) { return $false }
    }
    return $true
}

function Get-ReviewCampaignEarlierCampaignIds {
    # The reviews of the same feature's earlier iterations, oldest first: ids that differ from this one only in a lower
    # iteration number. -All returns every review of the feature.
    [OutputType([string[]])]
    param([Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId, [switch]$All)
    if ($CampaignId -cnotmatch '^(?<prefix>cmp-.+-i)(?<number>\d{3})$') { return @() }
    $prefix = $Matches['prefix']; $number = [int]$Matches['number']
    $campaigns = Get-ReviewAuthorityStorePath -StoreRoot $StoreRoot -RelativePath 'campaigns'
    if (-not [IO.Directory]::Exists($campaigns)) { return @() }
    return [string[]]@([IO.Directory]::EnumerateDirectories($campaigns) | ForEach-Object { [IO.Path]::GetFileName($_) } | Sort-Object | Where-Object {
            $_.StartsWith($prefix, [StringComparison]::Ordinal) -and $_.Substring($prefix.Length) -cmatch '^\d{3}$' -and ($All -or [int]$_.Substring($prefix.Length) -lt $number)
        })
}

function Get-ReviewCampaignCarriedFindings {
    # Feature 207 iteration 003 T017 (FR-090): THE ONE READER of what this review was given from earlier ones, as it was stored.
    # A fact that does not name a review of an earlier iteration of the same feature is not one of them.
    [OutputType([object[]])]
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId)
    $directory = Get-ReviewAuthorityStorePath -StoreRoot $StoreRoot -RelativePath ((Get-ReviewAuthorityCampaignRelativeRoot -CampaignId $CampaignId) + '/carried-findings')
    if (-not [IO.Directory]::Exists($directory)) { return @() }
    $earlier = @(Get-ReviewCampaignEarlierCampaignIds -StoreRoot $StoreRoot -CampaignId $CampaignId)
    $facts = @(foreach ($file in [IO.Directory]::EnumerateFiles($directory, '*.json', [IO.SearchOption]::TopDirectoryOnly)) { Read-ReviewAuthorityFactFile -Path $file -ContractName CarriedFindingFact -ExpectedCampaignId $CampaignId })
    return @($facts | Where-Object { $earlier -ccontains [string]$_.source_campaign_id } | Sort-Object -Property source_campaign_id, finding_id)
}

function Get-ReviewCampaignFindingsToCarry {
    # Feature 207 iteration 003 T017 (FR-090): what the earlier iterations' reviews leave for this one and it does not have yet:
    # each recorded fix no round has answered, first, and each finding the human deferred or dropped. Reads only.
    [OutputType([object[]])]
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$RepoRoot, [Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId)
    $earlier = @(Get-ReviewCampaignEarlierCampaignIds -StoreRoot $StoreRoot -CampaignId $CampaignId)
    if ($earlier.Count -eq 0) { return @() }
    $have = [string[]]@(Get-ReviewCampaignCarriedFindings -StoreRoot $StoreRoot -CampaignId $CampaignId | ForEach-Object { [string]$_.finding_id })
    $new = {
        param([string]$Kind, [string]$Source, $Finding, [string]$Tree, [string]$Commit)
        [pscustomobject][ordered]@{
            schema_version = '1.0'; fact_type = 'carried-finding'; campaign_id = $CampaignId; source_campaign_id = $Source; kind = $Kind
            finding_id = [string]$Finding.finding_id; severity = [string]$Finding.severity; title = [string]$Finding.title; location = $Finding.location
            run_id = [string]$Finding.run_id; target_digest = $Tree; commit_id = $(if ($Commit) { $Commit } else { $null }); observed_at = ''
        }
    }
    return @(
        foreach ($fix in @(Get-ReviewFeatureUnreviewedFixes -RepoRoot $RepoRoot -StoreRoot $StoreRoot -CampaignId $CampaignId)) {
            if ($earlier -ccontains [string]$fix.campaign_id -and $have -cnotcontains [string]$fix.finding_id) { & $new 'fix' ([string]$fix.campaign_id) $fix ([string]$fix.reviewed_tree) ([string]$fix.commit_id) }
        }
        foreach ($source in $earlier) {
            foreach ($finding in @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $source -ClosedByTypedLine -OwnDecisions)) {
                if ($have -cnotcontains [string]$finding.finding_id) { & $new 'decided' $source $finding ([string]$finding.target_digest) '' }
            }
        }
    )
}

function Add-ReviewCampaignCarriedFindings {
    # Feature 207 iteration 003 T017 (FR-090): THE ONE WRITER, at a launch. Each finding is carried into a review once.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$RepoRoot, [Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId)
    foreach ($fact in @(Get-ReviewCampaignFindingsToCarry -RepoRoot $RepoRoot -StoreRoot $StoreRoot -CampaignId $CampaignId)) {
        $fact.observed_at = [DateTimeOffset]::UtcNow.ToString('o')
        $token = Get-ReviewCampaignStableToken -Value ('{0}/{1}' -f [string]$fact.source_campaign_id, [string]$fact.finding_id) -Length 20
        $relative = (Get-ReviewAuthorityCampaignRelativeRoot -CampaignId $CampaignId) + "/carried-findings/carried-$token.json"
        try { $null = Write-ReviewAuthorityImmutableFact -StoreRoot $StoreRoot -RelativePath $relative -Fact $fact -ContractName CarriedFindingFact -ExpectedCampaignId $CampaignId }
        catch {
            # A concurrent launch carried the same finding first.
            if ($_.Exception.Message -notlike 'review-store-corruption:conflicting-immutable-fact:*') { throw }
        }
    }
}

function Get-ReviewCampaignOpenFindings {
    # The findings still open in this campaign, oldest first. A finding opens when a round, or a run that brought back only
    # part of a review, reports it at a gating severity. It closes only when a later round that collected a complete review
    # of moved files answers it `resolved` (its finding_resolutions; the open findings are given to that reviewer), or when
    # the human's typed line defers or drops it (maintainer ruling 2026-11-09). `still-open`, no answer, or `resolved` on
    # files that did not move keeps it open; `fix finding` keeps it open for the crew.
    # Feature 207 iteration 002, review round 1 (finding-61bb9816e5aade2e): a defer or drop disposition closes its finding
    # only when it is the fact a stored, applied typed line became (Test-ReviewCampaignFindingDispositionIsTyped). Any
    # other disposition is as if no line had been typed: the finding is open, here and for every reader, and the same
    # typed line as before answers it.
    # -ClosedByTypedLine (feature 207 iteration 002 T006 follow-up) returns the other half of the last step instead: the
    # findings that would be open but for the human's typed `defer finding` or `drop finding` line.
    # Feature 207 iteration 003 T008 (FR-093): a finding that names a finding the human decided does not open while the
    # decided finding's place and its own place are both what they were in the tree the decided finding was reported on, and
    # its severity is not higher. One that names a finding kept closed this way is compared with the finding the human
    # decided, so small changes cannot add up. Otherwise it opens, and reported_again_note says what it was.
    # -KeptClosed returns the ones kept closed, each with decided_finding_id. A reviewer's answer on a decided finding
    # changes nothing: the reviewer is now shown those (FR-091).
    # Feature 207 iteration 003 T017 (FR-090): what was carried from earlier reviews comes first. A carried fix is open here and
    # is answered like any open finding. A carried decision, defer or drop, counts while the human's line stands in the review it came from,
    # read there each time; carried_decision marks it. -OwnDecisions leaves those out: they were named where the line was typed.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId, [switch]$ClosedByTypedLine, [switch]$KeptClosed, [switch]$OwnDecisions)
    $open = New-ReviewCampaignFindingIdMap
    # SPECREW-AUTHORITY-CONSUMER: finding-disposition
    $dispositions = Get-ReviewCampaignFindingDispositions -StoreRoot $StoreRoot -CampaignId $CampaignId
    # Read once, and only when a disposition asks to close a finding.
    $typedLines = @{ read = $false; lines = @() }
    $carriedDecisions = New-ReviewCampaignFindingIdMap
    foreach ($carried in @(Get-ReviewCampaignCarriedFindings -StoreRoot $StoreRoot -CampaignId $CampaignId)) {
        $id = [string]$carried.finding_id; $source = [string]$carried.source_campaign_id
        if ($OwnDecisions -and [string]$carried.kind -ceq 'decided') { continue }
        $seed = [pscustomobject][ordered]@{
            finding_key = $id; finding_id = $id; severity = [string]$carried.severity; title = [string]$carried.title; location = (Get-ReviewAuthorityProperty -Object $carried -Name 'location')
            run_id = [string]$carried.run_id; target_digest = [string]$carried.target_digest; source = 'carried'
            carried_from = $source.Substring($source.Length - 3); carried_at = (Get-ReviewAuthorityProperty -Object $carried -Name 'observed_at'); carried_commit = [string](Get-ReviewAuthorityProperty -Object $carried -Name 'commit_id')
        }
        if ([string]$carried.kind -ceq 'decided') {
            $there = @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $source -ClosedByTypedLine -OwnDecisions | Where-Object { Test-ReviewCampaignFindingIdEquals -Left ([string]$_.finding_id) -Right $id }) | Select-Object -First 1
            if ($null -ne $there) {
                $carriedDecisions[$id] = [pscustomobject]@{ answer = [string]$there.decision; argument = [string]$there.decided_to }
                $seed | Add-Member -NotePropertyName carried_decision -NotePropertyValue $true
            }
        }
        $open[$id] = $seed
    }
    $decisionOf = { param([string]$Key) if ($dispositions.ContainsKey($Key)) { $dispositions[$Key] } else { $carriedDecisions[$Key] } }
    $isDecided = {
        param($Finding)
        if ($carriedDecisions.Contains([string]$Finding.finding_key)) { return $true }
        if (-not $dispositions.ContainsKey([string]$Finding.finding_key)) { return $false }
        $given = $dispositions[[string]$Finding.finding_key]
        if ([string](Get-ReviewAuthorityProperty -Object $given -Name 'answer') -cnotin @('defer', 'drop')) { return $false }
        if (-not $typedLines.read) { $typedLines.lines = @(Get-ReviewCampaignStoredTypedLines -StoreRoot $StoreRoot -CampaignId $CampaignId); $typedLines.read = $true }
        return (Test-ReviewCampaignFindingDispositionIsTyped -Disposition $given -Finding $Finding -StoredLines $typedLines.lines)
    }
    $kept = New-ReviewCampaignFindingIdMap
    $projectRoot = Get-ReviewStoreProjectRoot -StoreRoot $StoreRoot
    $results = @(Get-ReviewAuthorityCampaignRunResults -StoreRoot $StoreRoot -CampaignId $CampaignId |
            Where-Object { [string](Get-ReviewAuthorityProperty -Object $_ -Name 'runtime_outcome') -notin @('preflight-failed', 'claim-contended', 'launch-failed') } |
            Sort-Object -Property { ConvertTo-ReviewAuthorityTimestamp -Value (Get-ReviewAuthorityProperty -Object $_ -Name 'started_at') -FieldName 'review-result.started_at' })
    foreach ($result in $results) {
        $digest = [string](Get-ReviewAuthorityProperty -Object $result -Name 'target_digest')
        $runId = [string](Get-ReviewAuthorityProperty -Object $result -Name 'run_id')
        $collected = Test-ReviewResultSpendsRound -Result $result
        $resultFindings = Get-ReviewAuthorityProperty -Object $result -Name 'findings'
        $reported = New-ReviewCampaignFindingIdMap
        foreach ($finding in @($resultFindings)) {
            if ($null -eq $finding) { continue }
            $severity = ([string](Get-ReviewAuthorityProperty -Object $finding -Name 'severity')).Trim().ToLowerInvariant()
            if ($script:ReviewCampaignGatingSeverities -cnotcontains $severity) { continue }
            $key = Get-ReviewCampaignFindingKey -Finding $finding
            $reported[$key] = [pscustomobject][ordered]@{
                finding_key = $key; finding_id = [string](Get-ReviewAuthorityProperty -Object $finding -Name 'finding_id')
                severity = $severity; title = [string](Get-ReviewAuthorityProperty -Object $finding -Name 'title')
                location = Get-ReviewAuthorityProperty -Object $finding -Name 'location'
                run_id = $runId; target_digest = $digest; source = $(if ($collected) { 'round' } else { 'partial' })
            }
            $names = [string](Get-ReviewAuthorityProperty -Object $finding -Name 'earlier_finding_id')
            if ($names) { $reported[$key] | Add-Member -NotePropertyName earlier_finding_id -NotePropertyValue $names }
        }
        if ($collected) {
            # The reviewer's explicit `resolved`, on files that moved since the finding was reported, is its fix.
            $answered = Get-ReviewAuthorityProperty -Object $result -Name 'finding_resolutions'
            $answerList = @($answered | ForEach-Object { $_ } | Where-Object { $null -ne $_ })
            # Feature 207 E214 (reopened after round 12's unstored lead): a finding the same review also answers still-open
            # stays open, whichever answer comes first. Identical duplicates are harmless, and duplicates stay schema-valid:
            # refusing them would throw away a whole review again.
            # Feature 207 round 13 (finding-3ea8cce38126191d): the open map, this set and every lookup use the one exact
            # comparer, and the statuses compare ordinally too, so an answer whose id or status is not exactly an open
            # finding's id and 'resolved' closes nothing. Such an answer is kept, not refused (refusing it would throw the whole
            # review away, E214's harm); the run's report lists it as unmatched.
            $stillOpenIds = [Collections.Generic.HashSet[string]]::new($script:ReviewCampaignFindingIdComparer)
            foreach ($answer in $answerList) {
                if ([string]::Equals([string](Get-ReviewAuthorityProperty -Object $answer -Name 'status'), 'still-open', [StringComparison]::Ordinal)) {
                    $null = $stillOpenIds.Add([string](Get-ReviewAuthorityProperty -Object $answer -Name 'finding_id'))
                }
            }
            foreach ($answer in $answerList) {
                $answeredId = [string](Get-ReviewAuthorityProperty -Object $answer -Name 'finding_id')
                if (-not [string]::Equals([string](Get-ReviewAuthorityProperty -Object $answer -Name 'status'), 'resolved', [StringComparison]::Ordinal) -or -not $open.Contains($answeredId)) { continue }
                if ($stillOpenIds.Contains($answeredId) -or (& $isDecided $open[$answeredId])) { continue }
                if (-not [string]::Equals([string]$open[$answeredId].target_digest, $digest, [StringComparison]::Ordinal)) { $open.Remove($answeredId) }
            }
        }
        foreach ($key in $reported.Keys) {
            $finding = $reported[$key]
            $names = if ($finding.PSObject.Properties['earlier_finding_id']) { [string]$finding.earlier_finding_id } else { '' }
            if ($names) {
                $decidedId = if ($kept.Contains($names)) { [string]$kept[$names].decided_finding_id } else { $names }
                $decided = if ($open.Contains($decidedId)) { $open[$decidedId] } else { $null }
                if ($null -ne $decided -and (& $isDecided $decided)) {
                    $worse = ([string]$finding.severity -ceq 'blocking' -and [string]$decided.severity -cne 'blocking')
                    if (-not $worse -and (Test-ReviewFindingPlaceUnchanged -ProjectRoot $projectRoot -Location $decided.location -FromTree $decided.target_digest -ToTree $digest) -and
                        (Test-ReviewFindingPlaceUnchanged -ProjectRoot $projectRoot -Location $finding.location -FromTree $decided.target_digest -ToTree $digest)) {
                        $given = & $decisionOf ([string]$decided.finding_key)
                        $finding | Add-Member -NotePropertyMembers ([ordered]@{
                                decided_finding_id = $decidedId; decision = [string](Get-ReviewAuthorityProperty -Object $given -Name 'answer')
                                decided_to = [string](Get-ReviewAuthorityProperty -Object $given -Name 'argument')
                                decided_severity = [string]$decided.severity; decided_location = $decided.location
                            })
                        $kept[$key] = $finding
                        continue
                    }
                    $note = if ($worse) { 'reported again at a higher severity; decided earlier as ' } else { 'reported again after a change; decided earlier as ' }
                    $finding | Add-Member -NotePropertyName reported_again_note -NotePropertyValue ($note + $decidedId)
                }
            }
            $open[$key] = $finding
        }
    }
    if ($KeptClosed) { return @($kept.Values) }
    $selected = [Collections.Generic.List[object]]::new()
    foreach ($finding in @($open.Values)) {
        $closedByLine = [bool](& $isDecided $finding)
        if ($closedByLine -ne [bool]$ClosedByTypedLine) { continue }
        if ($closedByLine) {
            # Feature 207 iteration 003 T006 (FR-091): what the human decided, and where a deferral goes, beside the finding.
            $disposition = & $decisionOf ([string]$finding.finding_key)
            $finding | Add-Member -NotePropertyName decision -NotePropertyValue ([string](Get-ReviewAuthorityProperty -Object $disposition -Name 'answer')) -Force
            $finding | Add-Member -NotePropertyName decided_to -NotePropertyValue ([string](Get-ReviewAuthorityProperty -Object $disposition -Name 'argument')) -Force
        }
        $selected.Add($finding) | Out-Null
    }
    return $selected.ToArray()
}

function Get-ReviewCampaignKnownFindingIds {
    # Feature 207 iteration 003 T007 (FR-092): every finding id this campaign's stored results carry, open, closed or a
    # follow-up. It is what the earlier id a new finding may name is matched against, exactly.
    [OutputType([string[]])]
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId)
    $ids = [Collections.Generic.HashSet[string]]::new($script:ReviewCampaignFindingIdComparer)
    foreach ($result in @(Get-ReviewAuthorityCampaignRunResults -StoreRoot $StoreRoot -CampaignId $CampaignId)) {
        $findings = Get-ReviewAuthorityProperty -Object $result -Name 'findings'
        foreach ($finding in @($findings)) {
            $id = [string](Get-ReviewAuthorityProperty -Object $finding -Name 'finding_id')
            if (-not [string]::IsNullOrWhiteSpace($id)) { $null = $ids.Add($id) }
        }
    }
    # T017: and every id carried into it, which the reviewer is shown.
    foreach ($carried in @(Get-ReviewCampaignCarriedFindings -StoreRoot $StoreRoot -CampaignId $CampaignId)) { $null = $ids.Add([string]$carried.finding_id) }
    return [string[]]@($ids)
}

function Format-ReviewCampaignPlace {
    # Where a finding is, as the reviewer wrote it; '' when it gave no place.
    [OutputType([string])]
    param([AllowNull()]$Location)
    if ($null -eq $Location -or [string]::IsNullOrWhiteSpace([string]$Location)) { return '' }
    if ($Location -is [string]) { return $Location }
    return ($Location | ConvertTo-Json -Compress -Depth 4)
}

function Format-ReviewCampaignReportedAgainText {
    # Feature 207 iteration 003 T009 (FR-094): ONE WORDING for a finding reported again, kept closed or opened, for the round
    # report, the stop, the sign-off and its listing. A kept one names the decided finding, the decision and, where they
    # differ, the severity and the place it was decided with. '' for a finding that is not a re-report.
    [OutputType([string])]
    param([Parameter(Mandatory)]$Finding)
    $note = $Finding.PSObject.Properties['reported_again_note']
    if ($null -ne $note) { return [string]$note.Value }
    if ($null -eq $Finding.PSObject.Properties['decided_finding_id']) { return '' }
    $decision = if ([string]$Finding.decision -ceq 'defer') { 'deferred to ' + [string]$Finding.decided_to } else { 'dropped' }
    $text = 'reported again; decided earlier as {0} ({1})' -f [string]$Finding.decided_finding_id, $decision
    $then = @(
        if ([string]$Finding.decided_severity -cne [string]$Finding.severity) { [string]$Finding.decided_severity }
        $place = Format-ReviewCampaignPlace -Location $Finding.decided_location
        if ($place -and $place -cne (Format-ReviewCampaignPlace -Location $Finding.location)) { 'at ' + $place }
    )
    if ($then.Count -gt 0) { $text += ', then ' + ($then -join ' ') }
    return $text
}

function Get-ReviewCampaignReportedAgain {
    # The re-reports one run brought back, by their finding id: whether each is kept closed, and its words.
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId, [Parameter(Mandatory)][string]$RunId)
    $again = New-ReviewCampaignFindingIdMap
    foreach ($finding in @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $CampaignId -KeptClosed | Where-Object { [string]$_.run_id -ceq $RunId })) {
        $again[[string]$finding.finding_id] = [pscustomobject]@{ kept = $true; text = (Format-ReviewCampaignReportedAgainText -Finding $finding) }
    }
    foreach ($finding in @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $CampaignId | Where-Object { [string]$_.run_id -ceq $RunId })) {
        $text = Format-ReviewCampaignReportedAgainText -Finding $finding
        if ($text) { $again[[string]$finding.finding_id] = [pscustomobject]@{ kept = $false; text = $text } }
    }
    return , $again
}

function Get-ReviewCampaignKeptClosedFindings {
    # The re-reports kept closed, for a stop and the sign-off: the newest one for each finding the human decided.
    [OutputType([object[]])]
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId)
    $newest = New-ReviewCampaignFindingIdMap
    foreach ($finding in @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $CampaignId -KeptClosed)) { $newest[[string]$finding.decided_finding_id] = $finding }
    return @($newest.Values)
}

function Format-ReviewCampaignRoundFindingLine {
    # One finding of a round, as the review command prints it.
    [OutputType([string])]
    param([Parameter(Mandatory)]$Finding, [AllowNull()][System.Collections.IDictionary]$ReportedAgain = $null)
    $id = [string](Get-ReviewAuthorityProperty -Object $Finding -Name 'finding_id')
    $again = if ($null -ne $ReportedAgain -and $ReportedAgain.Contains($id)) { [string]$ReportedAgain[$id].text + '. ' } else { '' }
    # The id is what --record-fix, --dispute and the human's typed lines name (T013).
    return ('  [{0}] {1} {2}{3}: {4}' -f [string]$Finding.severity, $id, $again, [string]$Finding.title, [string]$Finding.description)
}

function Get-ReviewCampaignTypedClosureLine {
    # Feature 207 iteration 002 T006 follow-up (the reviewer session's ruling, 27 Dec): WHAT THE HUMAN DEFERRED OR DROPPED IS
    # COUNTED WHERE THEY SIGN OFF. With FR-064 a finding closed by its own typed line no longer holds the sign-off, whatever its
    # severity, and the sign-off listing names only what is still open, a follow-up or demoted. This is one sentence for the
    # sign-off stop: how many findings of the campaign are closed by a typed line, and how many of those a round reported as
    # blocking. Counts only: naming each with its destination is FR-032. '' when there is none.
    [OutputType([string])]
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId)
    $closed = @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $CampaignId -ClosedByTypedLine -OwnDecisions)
    if ($closed.Count -eq 0) { return '' }
    $blocking = @($closed | Where-Object { [string]$_.severity -ceq 'blocking' }).Count
    return ('Findings of this review deferred or dropped by your typed lines: {0}, of them blocking: {1}.' -f $closed.Count, $blocking)
}

function Add-ReviewCampaignOpenFindingsToScope {
    # The open findings, by id, appended to what the reviewer is asked to do, with the answer the controller reads back.
    [OutputType([string])]
    # Feature 207 iteration 003 T016 (FR-089): one with a recorded fix (Get-ReviewCampaignFindingFixes) names the commit.
    param([Parameter(Mandatory)][string]$ReviewScope, [AllowEmptyCollection()][object[]]$OpenFindings = @(), [AllowEmptyCollection()][object[]]$Fixes = @())
    $findings = @($OpenFindings | Where-Object { $null -ne $_ -and -not [string]::IsNullOrWhiteSpace([string]$_.finding_id) })
    if ($findings.Count -eq 0) { return $ReviewScope }
    $lines = [Collections.Generic.List[string]]::new()
    $lines.Add('') | Out-Null
    $lines.Add('Open findings from earlier rounds. For each one, say in finding_resolutions whether it is resolved in the files as they are now (status "resolved") or not (status "still-open"). Do not report them again as new findings. If you have no new findings, the verdict follows these answers: "pass" when every one is resolved, or "findings" with an empty findings array when any is still-open; a still-open answer keeps that finding open whatever the verdict.') | Out-Null
    foreach ($finding in $findings) {
        $location = $finding.location
        $where = if ($null -eq $location) { '' } elseif ($location -is [string]) { (' at ' + $location) } else { (' at ' + ($location | ConvertTo-Json -Compress -Depth 4)) }
        $fix = @($Fixes | Where-Object { $null -ne $_ -and (Test-ReviewCampaignFindingIdEquals -Left ([string]$_.finding_id) -Right ([string]$finding.finding_id)) }) | Select-Object -First 1
        $fixed = if ($null -eq $fix) { '' } else {
            # T017 (FR-090): a fix carried from an earlier iteration names its files too: this review may not list them as changed.
            ' - the crew says commit {0} fixes it{1}; check the files as they are now' -f ([string]$fix.commit_id).Substring(0, 10),
            $(if ([string]$fix.carried_from) { ', after the last review of iteration {0}{1}' -f [string]$fix.carried_from, $(if (@($fix.paths).Count -gt 0) { '; files: ' + (@($fix.paths) -join ', ') } else { '' }) } else { '' })
        }
        $lines.Add(('- {0} ({1}) {2}{3}{4}' -f [string]$finding.finding_id, [string]$finding.severity, [string]$finding.title, $where, $fixed)) | Out-Null
    }
    return ($ReviewScope + [Environment]::NewLine + ($lines -join [Environment]::NewLine))
}

function Add-ReviewCampaignDecidedFindingsToScope {
    # Feature 207 iteration 003 T006 (FR-091): the findings the human deferred or dropped, under a heading of their own after
    # the open ones, so the reviewer does not report them again as new. Each line: id, severity, title, place, the decision.
    # T017: earlier iterations' decisions join them. The whole brief has a limit (16000 characters, with what the verification
    # adds), so past 10000 characters a finding is named by id and decision only, and past 13000 the rest are counted. The brief
    # and a warning to the crew say so; nothing is left out in silence.
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$ReviewScope, [AllowEmptyCollection()][object[]]$DecidedFindings = @())
    $findings = @($DecidedFindings | Where-Object { $null -ne $_ -and -not [string]::IsNullOrWhiteSpace([string]$_.finding_id) })
    if ($findings.Count -eq 0) { return $ReviewScope }
    $lines = [Collections.Generic.List[string]]::new()
    $lines.Add('') | Out-Null
    $lines.Add('Findings the human already decided. Do not report any of these again unless the code at its place has changed and made it worse. If you report one again, give its id in earlier_finding_id.') | Out-Null
    $length = $ReviewScope.Length + $lines[1].Length; $short = 0; $left = 0
    foreach ($finding in $findings) {
        $location = $finding.location
        $where = if ($null -eq $location) { '' } elseif ($location -is [string]) { (' at ' + $location) } else { (' at ' + ($location | ConvertTo-Json -Compress -Depth 4)) }
        $decision = if ([string]$finding.decision -ceq 'defer') { 'deferred to ' + [string]$finding.decided_to } else { 'dropped by the human' }
        $line = '- {0} ({1}) {2}{3}: {4}' -f [string]$finding.finding_id, [string]$finding.severity, [string]$finding.title, $where, $decision
        if (($length + $line.Length) -gt 10000) { $line = '- {0}: {1}' -f [string]$finding.finding_id, $(if ([string]$finding.decision -ceq 'defer') { 'deferred' } else { 'dropped by the human' }); $short++ }
        if (($length + $line.Length) -gt 13000) { $left++; $short--; continue }
        $length += $line.Length + [Environment]::NewLine.Length
        $lines.Add($line) | Out-Null
    }
    if ($short -gt 0 -or $left -gt 0) {
        $note = 'The list of decided findings is long: {0} named by id only, {1} not listed.' -f $short, $left
        $lines.Add($note) | Out-Null
        Write-Warning ('What the reviewer is told is near its size limit. ' + $note)
    }
    return ($ReviewScope + [Environment]::NewLine + ($lines -join [Environment]::NewLine))
}

function Test-ReviewResultContainmentViolated {
    # The reviewer changed the frozen copy it reviewed (the 2026-11-09 ruling): such a result never counts as clean.
    [OutputType([bool])]
    param([Parameter(Mandatory)]$Result)
    return ([string](Get-ReviewAuthorityProperty -Object $Result -Name 'containment') -ceq 'violated' -or
        [string](Get-ReviewAuthorityProperty -Object $Result -Name 'runtime_outcome') -ceq 'containment-violated')
}

function Get-ReviewCampaignLoopState {
    # Where the loop stands: the last round that collected a review, the findings still open, and whether the review has
    # ended clean. Clean means the last such round reviewed the files without changing them and nothing is open; a
    # containment-violated round is never clean (the 2026-11-09 ruling), whatever it found.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId)
    $lastSpent = @(Get-ReviewAuthorityCampaignRunResults -StoreRoot $StoreRoot -CampaignId $CampaignId |
            Where-Object { Test-ReviewResultSpendsRound -Result $_ } |
            Sort-Object -Property { ConvertTo-ReviewAuthorityTimestamp -Value (Get-ReviewAuthorityProperty -Object $_ -Name 'started_at') -FieldName 'review-result.started_at' }) | Select-Object -Last 1
    $openFindings = @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $CampaignId)
    $violated = ($null -ne $lastSpent -and (Test-ReviewResultContainmentViolated -Result $lastSpent))
    $lastComplete = ($null -ne $lastSpent -and [string](Get-ReviewAuthorityProperty -Object $lastSpent -Name 'completion') -ceq 'complete')
    # A judgment the human gave on that round's own stop lets the crew run it again on the same files.
    $judged = $false
    if ($null -ne $lastSpent) {
        $lastRunId = [string](Get-ReviewAuthorityProperty -Object $lastSpent -Name 'run_id')
        $record = @(Get-ReviewCampaignPauseRecords -StoreRoot $StoreRoot -CampaignId $CampaignId | Where-Object { [string]$_.run_id -ceq $lastRunId }) | Select-Object -First 1
        $judged = ($null -ne $record -and [bool]$record.answered -and [string](Get-ReviewAuthorityProperty -Object $record.pause -Name 'stop_kind') -ceq 'c-judgment')
    }
    # Fix 6 (maintainer ruling 2026-11-09): `stop the review here` - answering a stop, or typed between stops - ends the
    # campaign's rounds until an allowance reset recorded after it reopens the review.
    $reset = Get-ReviewCampaignLatestBudgetReset -StoreRoot $StoreRoot -CampaignId $CampaignId
    $resetAt = if ($null -ne $reset) { ConvertTo-ReviewAuthorityTimestamp -Value (Get-ReviewAuthorityProperty -Object $reset -Name 'observed_at') -FieldName 'round-budget-reset.observed_at' } else { $null }
    $stoppedHere = $false
    foreach ($record in @(Get-ReviewCampaignPauseRecords -StoreRoot $StoreRoot -CampaignId $CampaignId | Where-Object { $_.answered })) {
        if ([string](Get-ReviewAuthorityProperty -Object $record.decision -Name 'choice') -cne 'stop-here') { continue }
        $stoppedAt = ConvertTo-ReviewAuthorityTimestamp -Value (Get-ReviewAuthorityProperty -Object $record.decision -Name 'observed_at') -FieldName 'pause-decision.observed_at'
        if ($null -eq $resetAt -or $stoppedAt -gt $resetAt) { $stoppedHere = $true }
    }
    return [pscustomobject][ordered]@{
        stopped_here = $stoppedHere
        last_spent_result = $lastSpent
        last_spent_run_id = $(if ($null -ne $lastSpent) { [string](Get-ReviewAuthorityProperty -Object $lastSpent -Name 'run_id') } else { '' })
        last_spent_digest = $(if ($null -ne $lastSpent) { [string](Get-ReviewAuthorityProperty -Object $lastSpent -Name 'target_digest') } else { '' })
        open_findings = $openFindings
        containment_violated = $violated
        rerun_judged = $judged
        # Iteration review round B finding 2 (FR-004, FR-005): SPENT IS NOT COVERED. A round is spent when a complete review
        # was collected, but the controller can still degrade it (a review that examined no source on a source tree, a
        # complete review from a run that then failed) to a result that cannot approve the files. Such a round ends
        # nothing: only a complete result is clean coverage.
        last_spent_complete = $lastComplete
        ended_clean = ($lastComplete -and -not $violated -and $openFindings.Count -eq 0)
    }
}

function Get-ReviewCampaignOpenStop {
    # The newest stop still waiting for the human, or $null. A stop closes with the human's answer (its pause decision);
    # (a) also closes with an allowance reset after it, and (d) with a reviewer allowed after it.
    # Feature 207 iteration 003 T012 (FR-083): and (a), in an iteration that is not before a release, when every finding
    # still open has a recorded fix: the sign-off then opens without the round the budget no longer has.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId)
    $records = @(Get-ReviewCampaignPauseRecords -StoreRoot $StoreRoot -CampaignId $CampaignId |
            Where-Object { -not [string]::IsNullOrWhiteSpace([string](Get-ReviewAuthorityProperty -Object $_.pause -Name 'stop_kind')) -and -not $_.answered })
    if ($records.Count -eq 0) { return $null }
    $reset = Get-ReviewCampaignLatestBudgetReset -StoreRoot $StoreRoot -CampaignId $CampaignId
    $resetAt = if ($null -ne $reset) { ConvertTo-ReviewAuthorityTimestamp -Value (Get-ReviewAuthorityProperty -Object $reset -Name 'observed_at') -FieldName 'round-budget-reset.observed_at' } else { $null }
    $allowedAt = $null
    $allowedRelative = (Get-ReviewAuthorityCampaignRelativeRoot -CampaignId $CampaignId) + '/allowed-reviewers'
    $allowedRoot = Get-ReviewAuthorityStorePath -StoreRoot $StoreRoot -RelativePath $allowedRelative
    if ([IO.Directory]::Exists($allowedRoot)) {
        foreach ($file in [IO.Directory]::EnumerateFiles($allowedRoot, '*.json', [IO.SearchOption]::TopDirectoryOnly)) {
            $allowed = Read-ReviewAuthorityFactFile -Path $file -ContractName AllowedReviewerFact -ExpectedCampaignId $CampaignId
            $at = ConvertTo-ReviewAuthorityTimestamp -Value (Get-ReviewAuthorityProperty -Object $allowed -Name 'observed_at') -FieldName 'allowed-reviewer.observed_at'
            if ($null -eq $allowedAt -or $at -gt $allowedAt) { $allowedAt = $at }
        }
    }
    # A record is bound to a name first: inside a switch, $_ is the switch's own value.
    $stillOpen = @(foreach ($record in $records) {
            $fixedForward = {
                $root = Get-ReviewStoreProjectRoot -StoreRoot $StoreRoot
                try { $forward = Get-ReviewCampaignFixForward -RepoRoot $root -StoreRoot $StoreRoot -CampaignId $CampaignId } catch { return $false }
                return (-not [bool]$forward.before_release -and @($forward.unfixed).Count -eq 0)
            }
            $closed = switch ([string](Get-ReviewAuthorityProperty -Object $record.pause -Name 'stop_kind')) {
                # (a) is about the open findings: with every one fixed, deferred or dropped there is nothing left to decide.
                'a-budget-spent' { ($null -ne $resetAt -and $resetAt -gt $record.observed_at) -or @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $CampaignId).Count -eq 0 -or (& $fixedForward) }
                'd-host-outside-order' { $null -ne $allowedAt -and $allowedAt -gt $record.observed_at }
                default { $false }
            }
            if (-not $closed) { $record }
        })
    if ($stillOpen.Count -eq 0) { return $null }
    return $stillOpen[-1].pause
}

function Get-ReviewCampaignStopOtherFindings {
    # Feature 207 E118 and E123: what the review reported besides the open findings, for the stop and for the sign-off listing
    # (Get-ReviewCampaignSignoffFindings), so the two never name different findings. Only blocking and major findings
    # hold the review open (the maintainer's count); the ingestor marks one of those down to minor when it states no concrete
    # failure scenario, and a stop that says nothing about it hides a serious finding from the human. Counted from the last
    # round that collected a complete review, with every run since that brought back part of one.
    [OutputType([object[]])]
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId)
    $others = New-ReviewCampaignFindingIdMap
    $results = @(Get-ReviewAuthorityCampaignRunResults -StoreRoot $StoreRoot -CampaignId $CampaignId |
            Sort-Object -Property { ConvertTo-ReviewAuthorityTimestamp -Value (Get-ReviewAuthorityProperty -Object $_ -Name 'started_at') -FieldName 'review-result.started_at' })
    foreach ($result in $results) {
        if (Test-ReviewResultSpendsRound -Result $result) { $others.Clear() }
        $resultFindings = Get-ReviewAuthorityProperty -Object $result -Name 'findings'
        foreach ($finding in @($resultFindings | ForEach-Object { $_ } | Where-Object { $null -ne $_ })) {
            $severity = ([string](Get-ReviewAuthorityProperty -Object $finding -Name 'severity')).Trim().ToLowerInvariant()
            $key = Get-ReviewCampaignFindingKey -Finding $finding
            if ($script:ReviewCampaignGatingSeverities -ccontains $severity) { continue }
            $others[$key] = [pscustomobject][ordered]@{
                finding_id = $key; severity = $severity; title = [string](Get-ReviewAuthorityProperty -Object $finding -Name 'title')
                location = Get-ReviewAuthorityProperty -Object $finding -Name 'location'
                demoted = [bool](Get-ReviewAuthorityProperty -Object $finding -Name 'demoted'); demoted_from = [string](Get-ReviewAuthorityProperty -Object $finding -Name 'demoted_from')
            }
        }
    }
    return @($others.Values)
}

function Get-ReviewCampaignNotOpenFindingExplanation {
    # Feature 207 E184: why a finding a line names is not open, said the same way to the crew (its stop writer) and to the
    # human (the stop's lines for what they typed). A follow-up (below major) never holds the review open, and an id that no
    # finding in this review has is most often a review.md label; both were told only "not open", and a downstream crew
    # wrote review.md by hand. A blocking or major finding that a later round resolved, or a typed line deferred or dropped,
    # is still "not open". Returns the reason code and the sentence, without "Nothing was recorded.".
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId, [Parameter(Mandatory)][string]$FindingId,
        [Parameter(Mandatory)][ValidateSet('defer', 'drop', 'fix', 'dispute')][string]$Action
    )
    $followUp = @(Get-ReviewCampaignStopOtherFindings -StoreRoot $StoreRoot -CampaignId $CampaignId | Where-Object { Test-ReviewCampaignFindingIdEquals -Left ([string]$_.finding_id) -Right $FindingId }) | Select-Object -First 1
    if ($null -ne $followUp) {
        $nothing = switch ($Action) { 'fix' { 'mark for fixing' } default { $Action } }
        $only = switch ($Action) {
            'dispute' { 'Only blocking and major findings are disputed, deferred or dropped.' }
            'fix' { 'Only blocking and major findings are deferred, dropped or marked for fixing.' }
            default { 'Only blocking and major findings are deferred or dropped.' }
        }
        return [pscustomobject]@{
            reason = 'finding-is-follow-up'
            sentence = ('Finding {0} is a follow-up ({1}), not an open finding. It does not hold the review open, so there is nothing to {2}: the sign-off lists it as a follow-up. {3}' -f $FindingId, [string]$followUp.severity, $nothing, $only)
        }
    }
    $known = @(Get-ReviewCampaignCarriedFindings -StoreRoot $StoreRoot -CampaignId $CampaignId | Where-Object { Test-ReviewCampaignFindingIdEquals -Left ([string]$_.finding_id) -Right $FindingId }).Count -gt 0
    foreach ($result in @(Get-ReviewAuthorityCampaignRunResults -StoreRoot $StoreRoot -CampaignId $CampaignId)) {
        foreach ($reported in @(Get-ReviewAuthorityProperty -Object $result -Name 'findings' | ForEach-Object { $_ } | Where-Object { $null -ne $_ })) {
            if ((Test-ReviewCampaignFindingIdEquals -Left ([string](Get-ReviewAuthorityProperty -Object $reported -Name 'finding_id')) -Right $FindingId) -or (Test-ReviewCampaignFindingIdEquals -Left (Get-ReviewCampaignFindingKey -Finding $reported) -Right $FindingId)) { $known = $true; break }
        }
        if ($known) { break }
    }
    if (-not $known) {
        return [pscustomobject]@{
            reason = 'finding-unknown'
            sentence = ('No finding in this review has the id {0}. Finding ids look like finding-<16 hex>; the sign-off listing names each one.' -f $FindingId)
        }
    }
    $verb = switch ($Action) { 'fix' { 'mark for fixing' } default { $Action } }
    return [pscustomobject]@{ reason = 'finding-not-open'; sentence = ('Finding {0} is not open in this review, so there is nothing to {1}.' -f $FindingId, $verb) }
}

function Format-ReviewCampaignStopSurface {
    # FR-011: every review stop in one layout - why; what happened, counted; the one decision; the lines the human can
    # send, each stating its consequence. No line asks for a round (FR-006).
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]$Stop, [AllowEmptyCollection()][object[]]$OpenFindings = @(), [AllowNull()]$PendingCrossing = $null,
        # Feature 207 E118: Get-ReviewCampaignStopOtherFindings. Every caller passes it; left out, the stop says nothing about them.
        [AllowNull()][AllowEmptyCollection()][object[]]$OtherFindings = $null,
        # Feature 207 iteration 003 T009 (FR-094): Get-ReviewCampaignKeptClosedFindings. Every caller passes it.
        [AllowNull()][AllowEmptyCollection()][object[]]$KeptClosedFindings = $null,
        # One sentence per line the human already typed for this stop (Get-ReviewCampaignStopStoredAnswerLines).
        [AllowEmptyCollection()][string[]]$StoredAnswerLines = @()
    )
    $kind = [string](Get-ReviewAuthorityProperty -Object $Stop -Name 'stop_kind')
    $reason = [string](Get-ReviewAuthorityProperty -Object $Stop -Name 'stop_reason')
    $used = [int](Get-ReviewAuthorityProperty -Object $Stop -Name 'rounds_used'); $total = [int](Get-ReviewAuthorityProperty -Object $Stop -Name 'budget_total')
    $findings = @($OpenFindings | Where-Object { $null -ne $_ })
    $stopLine = @{ line = 'stop the review here'; does = 'ends the review now; the sign-off lists every finding still open as not covered' }
    switch ($kind) {
        'a-budget-spent' {
            $why = ('the review budget is spent ({0} of {1} rounds) and {2} still open.' -f $used, $total, $(if ($findings.Count -eq 1) { '1 finding is' } else { ('{0} findings are' -f $findings.Count) }))
            $decision = 'Decide what happens to the open findings.'
            $sendable = @(
                @{ line = 'approved for allowance reset'; does = 'grants one fix round and one verification round, and the review goes on; type it as a normal chat message (a reply inside a question UI or picker is not captured)' }
                $stopLine
                @{ line = 'defer finding <id> to <backlog item or iteration>'; does = 'moves that finding to the place you name and closes it here; the destination is required' }
                @{ line = 'drop finding <id>'; does = 'closes that finding with no fix' }
            )
        }
        'b-dispute-or-defer' {
            # Each writer's own reason (maintainer ruling 2026-11-09): Add-ReviewCampaignCrewStop records which act raised it.
            $recommendation = [string](Get-ReviewAuthorityProperty -Object $Stop -Name 'recommendation')
            $why = if ($reason -ceq 'dispute' -and -not [string]::IsNullOrWhiteSpace($recommendation)) { 'the crew disputes ' + $recommendation }
            elseif ($reason -ceq 'propose-defer' -and -not [string]::IsNullOrWhiteSpace($recommendation)) { 'the crew proposes to defer ' + $recommendation }
            else { 'the crew disputes a finding, or proposes to defer it: ' + $recommendation }
            $decision = 'Decide what happens to that finding.'
            $sendable = @(
                @{ line = 'fix finding <id>'; does = 'the crew fixes it within the approved tasks, and the next round checks the fix' }
                @{ line = 'defer finding <id> to <backlog item or iteration>'; does = 'moves that finding to the place you name and closes it here; the destination is required' }
                @{ line = 'drop finding <id>'; does = 'closes that finding with no fix' }
            )
        }
        'c-judgment' {
            $why = if ($reason -ceq 'containment-violated') {
                'the reviewer changed the frozen copy of your files it was reviewing, so its review cannot count as clean, whatever it found.'
            }
            else { 'the crew needs your judgment: ' + [string](Get-ReviewAuthorityProperty -Object $Stop -Name 'recommendation') }
            $decision = 'Decide how the review goes on.'
            $sendable = @(
                @{ line = 'your answer, in your own words'; does = 'the crew follows it; the review waits for it' }
                $stopLine
            )
        }
        'd-host-outside-order' {
            $nextHost = [string](Get-ReviewAuthorityProperty -Object $Stop -Name 'next_host')
            $why = [string](Get-ReviewAuthorityProperty -Object $Stop -Name 'recommendation')
            $decision = 'Decide whether another reviewer may continue the review.'
            $sendable = @(
                $(if (-not [string]::IsNullOrWhiteSpace($nextHost)) { @{ line = ('allow reviewer {0}' -f $nextHost); does = ('adds {0} to the approved order, and the review goes on with it' -f $nextHost) } })
                $stopLine
            ) | Where-Object { $null -ne $_ }
        }
        default { throw "review-stop-kind-unknown:$kind" }
    }
    $lines = [Collections.Generic.List[string]]::new()
    $lines.Add('Specrew review stopped - your decision is needed.') | Out-Null
    $lines.Add('Why: ' + $why) | Out-Null
    $lines.Add(('What happened: {0} of {1} rounds used; {2} open.' -f $used, $total, $(if ($findings.Count -eq 1) { '1 finding' } else { ('{0} findings' -f $findings.Count) }))) | Out-Null
    $whereOf = { param($location) if ($null -eq $location -or [string]::IsNullOrWhiteSpace([string]$location)) { '' } elseif ($location -is [string]) { (' at ' + $location) } else { (' at ' + ($location | ConvertTo-Json -Compress -Depth 4)) } }
    foreach ($finding in $findings) {
        $where = & $whereOf $finding.location
        $again = Format-ReviewCampaignReportedAgainText -Finding $finding
        $lines.Add(('  - {0} ({1}) {2}{3}{4}' -f $(if ($finding.finding_id) { $finding.finding_id } else { $finding.finding_key }), $finding.severity, $finding.title, $where, $(if ($again) { ' - ' + $again } else { '' }))) | Out-Null
    }
    $keptClosed = @($KeptClosedFindings | Where-Object { $null -ne $_ })
    if ($keptClosed.Count -gt 0) {
        $lines.Add(('Reported again and kept closed, as you decided: {0}.' -f $keptClosed.Count)) | Out-Null
        foreach ($finding in $keptClosed) {
            $lines.Add(('  - {0} ({1}) {2}{3} - {4}' -f [string]$finding.finding_id, [string]$finding.severity, [string]$finding.title, (& $whereOf $finding.location), (Format-ReviewCampaignReportedAgainText -Finding $finding))) | Out-Null
        }
    }
    if ($null -ne $OtherFindings) {
        # Each finding the reviewer called serious is named; one it called minor itself is counted. No line is offered for either.
        $markedDown = @($OtherFindings | Where-Object { $_.demoted })
        $parts = @(
            if ($markedDown.Count -gt 0) { ('{0} marked down to minor, named here' -f $markedDown.Count) }
            foreach ($severity in @('minor', 'note')) {
                $count = @($OtherFindings | Where-Object { -not $_.demoted -and [string]$_.severity -ceq $severity }).Count
                if ($count -gt 0) { ('{0} {1}' -f $count, $severity) }
            }
        )
        $lines.Add($(if ($OtherFindings.Count -eq 0) { 'Also reported: no other findings.' }
                elseif ($OtherFindings.Count -eq 1) { ('Also reported: 1 other finding that does not hold the review open ({0}).' -f $parts[0]) }
                else { ('Also reported: {0} other findings that do not hold the review open ({1}).' -f $OtherFindings.Count, ($parts -join '; ')) })) | Out-Null
        foreach ($finding in $markedDown) {
            $lines.Add(('  - {0} (reported as {1}, recorded as {2} because it states no concrete failure scenario) {3}{4}' -f $finding.finding_id, $finding.demoted_from, $finding.severity, $finding.title, (& $whereOf $finding.location))) | Out-Null
        }
    }
    $lines.Add('Your decision: ' + $decision) | Out-Null
    $lines.Add('Send one of these lines as a normal chat message (a reply inside a question UI or picker is not captured):') | Out-Null
    foreach ($entry in @($sendable)) { $lines.Add(('  {0} - {1}' -f $entry.line, $entry.does)) | Out-Null }
    # Feature 203 iteration 002, round 4's stop: a line the human already typed is named, waiting or not applied, so the stop
    # never asks again for a line it has, and never hides one it could not apply.
    foreach ($stored in @($StoredAnswerLines | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })) { $lines.Add([string]$stored) | Out-Null }
    # Fix 5 (maintainer classification 2026-11-09; T003's adjudication): when a lifecycle crossing is recorded and waiting,
    # the stop says it does not decide that approval, naming the crossing by its boundaries. The identifier stays on the
    # agent's channel (Build-ReviewCampaignStopAgentDirective). A half-written crossing names nothing.
    $crossingFrom = ''; $crossingTo = ''
    if ($null -ne $PendingCrossing) {
        foreach ($name in @('from_boundary', 'to_boundary', 'working_boundary')) {
            $property = $PendingCrossing.PSObject.Properties[$name]
            $value = if ($null -ne $property -and $null -ne $property.Value) { [string]$property.Value } else { '' }
            switch ($name) { 'from_boundary' { $crossingFrom = $value } 'to_boundary' { $crossingTo = $value } 'working_boundary' { if ([string]::IsNullOrWhiteSpace($crossingTo)) { $crossingTo = $value } } }
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($crossingTo)) {
        $step = if ([string]::IsNullOrWhiteSpace($crossingFrom)) { ('the move to {0}' -f $crossingTo) } else { ('the move from {0} to {1}' -f $crossingFrom, $crossingTo) }
        $lines.Add(('This review stop does not decide the approval you still owe for {0}; that approval is answered on its own, as before.' -f $step)) | Out-Null
    }
    return @($lines)
}

function Get-ReviewCampaignTurnLandings {
    # Feature 207 round 14, the class of finding-9b4c3d28f313a987 (the reviewer session's ruling, 25 Dec): ONE TYPED TURN LANDS
    # ONCE. A capture's own fields (spent_at, observed_at, run_id) are writable and prove nothing about whether its line was
    # used; the facts it became name its typed turn, which the sender check ties to its text. Returns every landed fact, in any
    # campaign and run, that names this turn exactly. An empty turn matches nothing: the sender check refuses such a line
    # before this is asked. A file that cannot be read is passed over here; its own campaign's readers report it.
    [OutputType([object[]])]
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StoreRoot, [AllowNull()][AllowEmptyString()][string]$TurnIdentity)
    $turn = ([string]$TurnIdentity).Trim()
    $campaigns = Join-Path $StoreRoot 'campaigns'
    if ([string]::IsNullOrEmpty($turn) -or -not [IO.Directory]::Exists($campaigns)) { return @() }
    $found = [Collections.Generic.List[object]]::new()
    foreach ($campaign in [IO.Directory]::EnumerateDirectories($campaigns)) {
        $files = @(
            foreach ($folder in @('finding-dispositions', 'allowed-reviewers', 'dispositions')) {
                $path = Join-Path $campaign $folder
                if ([IO.Directory]::Exists($path)) { [IO.Directory]::EnumerateFiles($path, '*.json', [IO.SearchOption]::AllDirectories) }
            }
            $runs = Join-Path $campaign 'runs'
            if ([IO.Directory]::Exists($runs)) {
                foreach ($run in [IO.Directory]::EnumerateDirectories($runs)) {
                    $path = Join-Path $run 'pause-decision.json'
                    if ([IO.File]::Exists($path)) { $path }
                }
            }
        )
        foreach ($file in $files) {
            try {
                $fact = [IO.File]::ReadAllText($file) | ConvertFrom-Json -Depth 16 -ErrorAction Stop
                if (-not [string]::Equals(([string](Get-ReviewAuthorityProperty -Object $fact -Name 'turn_identity')).Trim(), $turn, [StringComparison]::Ordinal)) { continue }
                $found.Add([pscustomobject]@{
                        fact_type = [string](Get-ReviewAuthorityProperty -Object $fact -Name 'fact_type')
                        campaign_id = [string](Get-ReviewAuthorityProperty -Object $fact -Name 'campaign_id'); run_id = [string](Get-ReviewAuthorityProperty -Object $fact -Name 'run_id')
                        replaced = ([string](Get-ReviewAuthorityProperty -Object $fact -Name 'authorization_ref')).StartsWith('superseded-by:', [StringComparison]::Ordinal)
                        observed_at = ConvertTo-ReviewAuthorityTimestamp -Value (Get-ReviewAuthorityProperty -Object $fact -Name 'observed_at') -FieldName 'landed-turn.observed_at'
                    }) | Out-Null
            }
            catch { $null = $_ }
        }
    }
    return $found.ToArray()
}
function Invoke-ReviewCampaignStopAnswerLanding {
    # SPECREW-AUTHORITY-CONSUMER: stop-answer
    # Feature 203 T008 step (iii) (FR-006, FR-011; DRIFT-052 item 5): THE NEXT LAUNCH READS THE ANSWER. The hook captured
    # the human's typed stop line bound to the open stop (Write-SpecrewStopAnswerAuthorization); before a launch the review
    # command lands each one as the campaign's own fact, then spends it: `allow reviewer <host>` as the allowed-reviewer
    # fact (closing (d)), `defer`/`drop`/`fix finding <id>` as that finding's disposition, and free text at (c) as the
    # stop's answer. A line naming a finding that is not open is left unspent and reported. The capture store is read
    # through the two functions passed in (the bootstrap module's by default), so the engine takes no dependency on it.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot, [Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId,
        [scriptblock]$ReadAnswers, [scriptblock]$CompleteAnswer
    )
    if ($null -eq $ReadAnswers) {
        # Feature 203 iteration 002, round 4's stop: the landing loads the store it reads. A store that cannot be loaded is
        # a named failure the review command reports, never an empty result (which applied nothing and said nothing).
        # Feature 207 E86: loaded from the root the entry point named; one that cannot be loaded keeps this landing's own
        # reason code, with the loader's error after it.
        try { $null = Import-ReviewCampaignHumanAuthorityStore -RequiredFunctions @('Get-SpecrewStopAnswerAuthorizations', 'Complete-SpecrewStopAnswerAuthorization') -ProjectRoot $ProjectRoot }
        catch { throw ('stop-answer-reader-unavailable: the store of typed stop lines could not be loaded ({0})' -f $_.Exception.Message) }
        # Bound by value: a closure's own scope cannot see a function the caller dot-sourced.
        $reader = (Get-Command -Name 'Get-SpecrewStopAnswerAuthorizations').ScriptBlock
        $ReadAnswers = { param($runId) & $reader -ProjectRoot $ProjectRoot -RunId $runId -CampaignId $CampaignId }.GetNewClosure()
    }
    if ($null -eq $CompleteAnswer) { $CompleteAnswer = { param($answer, $ref) Complete-SpecrewStopAnswerAuthorization -Path ([string]$answer.path) -AuthorizationRef $ref } }
    $landed = [Collections.Generic.List[object]]::new(); $skipped = [Collections.Generic.List[object]]::new()
    $replacedAt = [DateTimeOffset]::MinValue
    $stop = Get-ReviewCampaignOpenStop -StoreRoot $StoreRoot -CampaignId $CampaignId
    if ($null -eq $stop) {
        # Maintainer ruling 2026-11-09: with no stop open, the human's typed `stop the review here` (captured unbound) halts
        # the active campaign - recorded as a stop answered `stop-here`, which launches no further round until an allowance
        # reset reopens the review (fix 6).
        $halt = Invoke-ReviewCampaignHaltLanding -ProjectRoot $ProjectRoot -StoreRoot $StoreRoot -CampaignId $CampaignId
        return [pscustomobject]@{ landed = @($(if ($null -ne $halt) { $halt })); skipped = @() }
    }
    $stopRunId = [string](Get-ReviewAuthorityProperty -Object $stop -Name 'run_id')
    $stopKind = [string](Get-ReviewAuthorityProperty -Object $stop -Name 'stop_kind')
    # Feature 207 round 15 (finding-bb754a0a24901bce): an open stop the human's own halt wrote is that halt, stopped before its
    # decision. It is finished from the line they typed, and they are asked nothing.
    if ([string](Get-ReviewAuthorityProperty -Object $stop -Name 'stop_reason') -ceq 'human-halt') {
        $halt = Invoke-ReviewCampaignHaltLanding -ProjectRoot $ProjectRoot -StoreRoot $StoreRoot -CampaignId $CampaignId -FinishOnly
        if ($null -ne $halt) { return [pscustomobject]@{ landed = @($halt); skipped = @() } }
    }
    $answerRef = { param($a) 'typed-stop-answer:' + ([string]$a.response_hash).Substring(0, [Math]::Min(32, ([string]$a.response_hash).Length)) }
    # What happens to each line is decided once, by the plan the stop text reads too (Resolve-ReviewCampaignStopAnswerPlan).
    # Feature 207 round 14: a line whose turn already has a landed fact is taken out first, so it neither lands nor counts as
    # the newest line for its finding. It is stamped and said to be applied. One landing writes two facts, the finding's and
    # its dispute stop's: when only the first of the two was written, after this stop opened, the second is written now,
    # because the closed finding leaves no new line that could.
    $offered = @(foreach ($answer in @(& $ReadAnswers $stopRunId | Where-Object { $null -ne $_ })) {
            $turnLandings = @(Get-ReviewCampaignTurnLandings -StoreRoot $StoreRoot -TurnIdentity ([string](Get-ReviewAuthorityProperty -Object $answer -Name 'turn_identity')))
            if ($turnLandings.Count -eq 0) { $answer; continue }
            if ($stopKind -ceq 'b-dispute-or-defer') {
                $openedAt = ConvertTo-ReviewAuthorityTimestamp -Value (Get-ReviewAuthorityProperty -Object $stop -Name 'observed_at') -FieldName 'pending-pause.observed_at'
                $here = @($turnLandings | Where-Object { $_.fact_type -ceq 'finding-disposition' -and -not $_.replaced -and $_.campaign_id -ceq $CampaignId -and $_.observed_at -ge $openedAt })
                if ($here.Count -gt 0 -and @($turnLandings | Where-Object { $_.fact_type -ceq 'pause-decision' }).Count -eq 0) {
                    $null = Write-ReviewCampaignPauseDecisionFact -StoreRoot $StoreRoot -Fact (New-ReviewCampaignPauseDecisionFact -CampaignId $CampaignId -RunId $stopRunId -Choice answered `
                            -ObservedAt ([DateTimeOffset]::UtcNow.ToString('o')) -TurnIdentity ([string]$answer.turn_identity))
                }
            }
            $null = & $CompleteAnswer $answer (& $answerRef $answer)
            $skipped.Add([pscustomobject]@{ answer = $answer; reason = 'already-applied' }) | Out-Null
        })
    $plan = @(Resolve-ReviewCampaignStopAnswerPlan -Answers $offered -Stop $stop -CampaignId $CampaignId `
            -OpenFindings @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $CampaignId))
    # Feature 207 E187a and E206: labelled, because a bare `continue` inside the switch below leaves only the switch.
    :landing foreach ($step in $plan) {
        $answer = $step.answer
        if ([string]$step.action -ceq 'skip') { $skipped.Add([pscustomobject]@{ answer = $answer; reason = [string]$step.reason }) | Out-Null; continue }
        if ([string]$step.action -ceq 'superseded') {
            # Feature 207 rounds 14 and 15: a line a newer one replaced leaves its own fact, marked, so its turn is known to be used.
            # It is written before its stamp and before the newer line lands (the plan is oldest first), so a launch that stops
            # anywhere between them leaves no replaced line that could still land. The mark keeps it from deciding anything. A
            # deferral with no destination has no fact to leave, and can never land.
            $replacedTurn = [string](Get-ReviewAuthorityProperty -Object $answer -Name 'turn_identity')
            if (-not [string]::IsNullOrWhiteSpace($replacedTurn) -and -not ([string]$answer.answer -ceq 'defer' -and [string]::IsNullOrWhiteSpace([string]$answer.argument))) {
                # A fact is filed by its finding, answer and time: two replaced lines that say the same never share a time.
                $replacedAt = if ([DateTimeOffset]::UtcNow -gt $replacedAt) { [DateTimeOffset]::UtcNow } else { $replacedAt.AddTicks(1) }
                $null = Add-ReviewCampaignFindingDisposition -StoreRoot $StoreRoot -CampaignId $CampaignId -FindingKey ([string]$step.finding_key) -Answer ([string]$answer.answer) `
                    -Argument ([string]$answer.argument) -AuthorizationRef ('superseded-by:' + (& $answerRef $step.superseded_by)) -ObservedAt ($replacedAt.ToString('o')) -TurnIdentity $replacedTurn
            }
            $null = & $CompleteAnswer $answer ('superseded-by:' + (& $answerRef $step.superseded_by))
            $skipped.Add([pscustomobject]@{ answer = $answer; reason = 'superseded-by-newer-answer' }) | Out-Null
            continue
        }
        $kind = [string]$answer.answer
        $ref = & $answerRef $answer
        # Feature 203 T012 (FR-024, FR-041): each landed fact names the answer's typed turn.
        $answerTurn = if ($answer.PSObject.Properties['turn_identity']) { [string]$answer.turn_identity } else { '' }
        $at = [DateTimeOffset]::UtcNow.ToString('o')
        switch ($kind) {
            'allow-reviewer' {
                $null = Add-ReviewCampaignAllowedReviewerFact -StoreRoot $StoreRoot -CampaignId $CampaignId -HostName ([string]$answer.argument) -AuthorizationRef $ref -ObservedAt $at -TurnIdentity $answerTurn
            }
            { $_ -cin @('defer', 'drop', 'fix') } {
                # Read again here: a line landed earlier in this loop may have closed the finding.
                $named = [string]$answer.finding
                $target = @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $CampaignId | Where-Object { (Test-ReviewCampaignFindingIdEquals -Left ([string]$_.finding_id) -Right $named) -or (Test-ReviewCampaignFindingIdEquals -Left ([string]$_.finding_key) -Right $named) }) | Select-Object -First 1
                # Feature 207 E206: `continue landing`, not a bare `continue`, which inside this switch left only the switch, so the
                # skipped line was then spent and reported landed though nothing applied it.
                if ($null -eq $target) { $skipped.Add([pscustomobject]@{ answer = $answer; reason = 'finding-not-open' }) | Out-Null; continue landing }
                # Feature 207 E187a (the reviewer session's ruling, 23:08 local, 22 Dec): a deferral also writes the canonical
                # defer entry in .squad/decisions.md that the closure rules read, through the one guarded writer, which takes the
                # captured line's file and nothing else. It is written before the disposition: a line the writer refuses (not a
                # line the human typed, or no captured line at all) defers nothing and stays unspent, and an entry already
                # written for this line is not written twice when the landing runs again.
                if ($kind -ceq 'defer') {
                    try {
                        $null = Import-ReviewCampaignHumanAuthorityStore -RequiredFunctions @('Write-SpecrewDeferDecisionEntry') -ProjectRoot $ProjectRoot
                        $null = Write-SpecrewDeferDecisionEntry -ProjectRoot $ProjectRoot -CapturePath ([string]$answer.path)
                    }
                    catch {
                        $skipped.Add([pscustomobject]@{ answer = $answer; reason = ('defer-not-captured: ' + $_.Exception.Message) }) | Out-Null
                        continue landing
                    }
                }
                $null = Add-ReviewCampaignFindingDisposition -StoreRoot $StoreRoot -CampaignId $CampaignId -FindingKey ([string]$target.finding_key) `
                    -Answer $kind -Argument ([string]$answer.argument) -AuthorizationRef $ref -ObservedAt $at -TurnIdentity $answerTurn
            }
            'judgment' {
                $decisionFact = New-ReviewCampaignPauseDecisionFact -CampaignId $CampaignId -RunId $stopRunId -Choice answered -ObservedAt $at -TurnIdentity $answerTurn
                $null = Write-ReviewCampaignPauseDecisionFact -StoreRoot $StoreRoot -Fact $decisionFact
            }
        }
        # A dispute or deferral stop (b) is answered once its finding has the human's line.
        if ($stopKind -ceq 'b-dispute-or-defer' -and $kind -cin @('defer', 'drop', 'fix')) {
            try { $null = Write-ReviewCampaignPauseDecisionFact -StoreRoot $StoreRoot -Fact (New-ReviewCampaignPauseDecisionFact -CampaignId $CampaignId -RunId $stopRunId -Choice answered -ObservedAt $at -TurnIdentity $answerTurn) }
            catch { if ($_.Exception.Message -notlike 'review-store-corruption:conflicting-immutable-fact:*') { throw } }
        }
        $null = & $CompleteAnswer $answer $ref
        $landed.Add($answer) | Out-Null
    }
    return [pscustomobject]@{ landed = @($landed); skipped = @($skipped) }
}

function Get-ReviewCampaignStopAnswerWaitingLines {
    # Feature 207 iteration 002 T028 (FR-078): THE LINES THE LANDING WOULD APPLY NOW, READ WITHOUT WRITING. For the
    # preflight-only sign-off sync, which says what the sync will apply and applies nothing. The same reader, sender check
    # and plan as Invoke-ReviewCampaignStopAnswerLanding; a line whose typed turn already landed is not waiting. A typed
    # line that ends the review is relayed by the landing when no stop is open, and is not named here.
    [OutputType([string[]])]
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ProjectRoot, [Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId)
    $stop = Get-ReviewCampaignOpenStop -StoreRoot $StoreRoot -CampaignId $CampaignId
    if ($null -eq $stop) { return @() }
    $null = Import-ReviewCampaignHumanAuthorityStore -RequiredFunctions @('Get-SpecrewStopAnswerAuthorizations') -ProjectRoot $ProjectRoot
    $stopRunId = [string](Get-ReviewAuthorityProperty -Object $stop -Name 'run_id')
    $offered = @(Get-SpecrewStopAnswerAuthorizations -ProjectRoot $ProjectRoot -RunId $stopRunId -CampaignId $CampaignId -ReadOnly | Where-Object {
            $null -ne $_ -and @(Get-ReviewCampaignTurnLandings -StoreRoot $StoreRoot -TurnIdentity ([string](Get-ReviewAuthorityProperty -Object $_ -Name 'turn_identity'))).Count -eq 0
        })
    $plan = @(Resolve-ReviewCampaignStopAnswerPlan -Answers $offered -Stop $stop -CampaignId $CampaignId `
            -OpenFindings @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $CampaignId))
    return @($plan | Where-Object { [string]$_.action -ceq 'land' } | ForEach-Object { [string]$_.answer.verdict_text })
}

function Test-ReviewCampaignAskStopAnsweredByLines {
    # Feature 207 iteration 002 T028 (FR-078; the reviewer session's ruling of 28 Dec): A QUESTION THE CREW ASKED ABOUT THE
    # OPEN FINDINGS IS ANSWERED, FOR THE SIGN-OFF, BY THE HUMAN'S TYPED LINES ABOUT THOSE FINDINGS. $true when the stop is
    # the crew's question (stop kind c-judgment, stop reason "ask") and at least one finding was deferred or dropped by a
    # typed line applied since the stop was raised; whether a blocking or major finding is still open is the caller's
    # check. Any other stop that waits for the human's judgment (the reviewer changed its frozen copy) is not this one.
    # The review loop itself is not changed: there the stop is closed by its own answer, as before.
    [OutputType([bool])]
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId, [AllowNull()]$Stop)
    if ($null -eq $Stop) { return $false }
    if ([string](Get-ReviewAuthorityProperty -Object $Stop -Name 'stop_kind') -cne 'c-judgment' -or
        [string](Get-ReviewAuthorityProperty -Object $Stop -Name 'stop_reason') -cne 'ask') { return $false }
    $raisedAt = ConvertTo-ReviewAuthorityTimestamp -Value (Get-ReviewAuthorityProperty -Object $Stop -Name 'observed_at') -FieldName 'pending-pause.observed_at'
    $dispositions = Get-ReviewCampaignFindingDispositions -StoreRoot $StoreRoot -CampaignId $CampaignId
    foreach ($finding in @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $CampaignId -ClosedByTypedLine)) {
        $key = [string]$finding.finding_key
        if (-not $dispositions.ContainsKey($key)) { continue }
        $appliedAt = ConvertTo-ReviewAuthorityTimestamp -Value (Get-ReviewAuthorityProperty -Object $dispositions[$key] -Name 'observed_at') -FieldName 'finding-disposition.observed_at'
        if ($appliedAt -ge $raisedAt) { return $true }
    }
    return $false
}

function Resolve-ReviewCampaignStopAnswerPlan {
    # What the landing does with each unspent typed line bound to the open stop, decided before anything is written: land,
    # superseded (spent, naming the newer line) or skip (left unspent, with a reason). The landing follows it, and the stop
    # text reads it to say the same thing (Feature 203 iteration 002, round 4's stop). Pure: it reads and writes nothing.
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()][object[]]$Answers = @(), [Parameter(Mandatory)]$Stop, [Parameter(Mandatory)][string]$CampaignId,
        [AllowEmptyCollection()][object[]]$OpenFindings = @()
    )
    $stopKind = [string](Get-ReviewAuthorityProperty -Object $Stop -Name 'stop_kind')
    $plan = [Collections.Generic.List[object]]::new()
    $step = { param($a, [string]$Action, [string]$Reason, $By) [pscustomobject]@{ answer = $a; action = $Action; reason = $Reason; superseded_by = $By; finding_key = '' } }
    # Iteration review round B finding 4 (FR-006, FR-011): A LINE ANSWERS THE STOP IT WAS TYPED FOR. Captures are filed by run
    # ID, and two campaigns can each hold an open stop on the same explicit run ID; a line bound to another campaign's stop,
    # or to another kind of stop, is not this stop's answer. It is left unspent, for the stop it was typed for.
    $answers = @(foreach ($a in @($Answers | Where-Object { $null -ne $_ })) {
            $forCampaign = if ($a.PSObject.Properties['campaign_id']) { [string]$a.campaign_id } else { '' }
            $forKind = if ($a.PSObject.Properties['stop_kind']) { [string]$a.stop_kind } else { '' }
            if ($forCampaign -cne $CampaignId -or $forKind -cne $stopKind) { $plan.Add((& $step $a 'skip' 'typed-for-another-stop' $null)) | Out-Null; continue }
            $a
        })
    # Iteration review round A finding 2 (FR-021): THE NEWEST LINE FOR A FINDING IS THE HUMAN'S INSTRUCTION. The reader hands
    # the unspent lines oldest first; for each finding open now, only the newest `defer`/`drop`/`fix` line naming it is
    # applied. An older line for the same finding is not applied: it is spent as superseded, naming the newer line, so it
    # cannot land later. (Before, the older line closed the finding and the newer one was skipped as finding-not-open.)
    $openNow = @($OpenFindings | Where-Object { $null -ne $_ })
    $targetKeyOf = {
        param($a)
        if ([string]$a.answer -cnotin @('defer', 'drop', 'fix')) { return '' }
        $named = [string]$a.finding
        $hit = @($openNow | Where-Object { (Test-ReviewCampaignFindingIdEquals -Left ([string]$_.finding_id) -Right $named) -or (Test-ReviewCampaignFindingIdEquals -Left ([string]$_.finding_key) -Right $named) }) | Select-Object -First 1
        if ($null -eq $hit) { return '' }
        return [string]$hit.finding_key
    }
    $newestFor = [hashtable]::new($script:ReviewCampaignFindingIdComparer)
    foreach ($a in $answers) { $key = & $targetKeyOf $a; if ($key) { $newestFor[$key] = $a } }
    foreach ($answer in $answers) {
        $kind = [string]$answer.answer
        $targetKey = & $targetKeyOf $answer
        if ($targetKey -and -not [object]::ReferenceEquals($newestFor[$targetKey], $answer)) {
            $replaced = & $step $answer 'superseded' 'superseded-by-newer-answer' $newestFor[$targetKey]
            $replaced.finding_key = $targetKey
            $plan.Add($replaced) | Out-Null
            continue
        }
        $outcome = switch ($kind) {
            'allow-reviewer' { 'land' }
            { $_ -cin @('defer', 'drop', 'fix') } { if ($targetKey) { 'land' } else { 'finding-not-open' } }
            'judgment' { if ($stopKind -ceq 'c-judgment') { 'land' } else { 'not-a-judgment-stop' } }
            default { 'unknown-answer' }
        }
        if ($outcome -ceq 'land') { $plan.Add((& $step $answer 'land' '' $null)) | Out-Null }
        else { $plan.Add((& $step $answer 'skip' $outcome $null)) | Out-Null }
    }
    return @($plan)
}

function Get-ReviewCampaignStopStoredAnswerLines {
    # Feature 203 iteration 002, round 4's stop (FR-011; the promise at the review command's landing call: a line that cannot
    # land stays unspent and the stop says so again): one sentence per unspent line the human typed for this stop. A line the
    # next launch applies is waiting; a line it cannot apply is named with its reason; a store that cannot be read is said.
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot, [Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId,
        [Parameter(Mandatory)]$Stop, [AllowEmptyCollection()][object[]]$OpenFindings = @()
    )
    $unreadable = 'Specrew could not check whether you already typed a line for this stop; a line you typed may be waiting.'
    try { $null = Import-ReviewCampaignHumanAuthorityStore -RequiredFunctions @('Get-SpecrewStopAnswerAuthorizations') -ProjectRoot $ProjectRoot }
    catch { return @($unreadable) }
    $runId = [string](Get-ReviewAuthorityProperty -Object $Stop -Name 'run_id')
    $answers = @()
    try { $answers = @(Get-SpecrewStopAnswerAuthorizations -ProjectRoot $ProjectRoot -RunId $runId -CampaignId $CampaignId | Where-Object { $null -ne $_ }) }
    catch { return @($unreadable) }
    $because = @{
        'typed-for-another-stop' = 'it was typed for a different review stop'
        'finding-not-open'       = 'the finding it names is not open'
        'not-a-judgment-stop'    = 'this stop does not take an answer in your own words'
        'unknown-answer'         = 'Specrew does not recognize that line'
    }
    $lines = [Collections.Generic.List[string]]::new()
    # Feature 207 round 14: a line whose turn already has a landed fact is said to be applied, as the next launch reads it.
    $answers = @(foreach ($answer in $answers) {
            if (@(Get-ReviewCampaignTurnLandings -StoreRoot $StoreRoot -TurnIdentity ([string](Get-ReviewAuthorityProperty -Object $answer -Name 'turn_identity'))).Count -eq 0) { $answer }
            else { $lines.Add(('Your line "{0}" was already applied.' -f [string]$answer.verdict_text)) | Out-Null }
        })
    foreach ($step in @(Resolve-ReviewCampaignStopAnswerPlan -Answers $answers -Stop $Stop -CampaignId $CampaignId -OpenFindings $OpenFindings)) {
        $typed = [string]$step.answer.verdict_text
        switch ([string]$step.action) {
            # Feature 207 iteration 002 T027 (FR-077): names both things that apply the line; since T028 (FR-078) the
            # sign-off sync applies stored typed lines as the review command does.
            'land' { $lines.Add(('Your line "{0}" is recorded. It is applied at the next review launch or at the sign-off, whichever comes first.' -f $typed)) | Out-Null }
            'superseded' { $lines.Add(('Your line "{0}" is replaced by the newer line you typed for the same finding.' -f $typed)) | Out-Null }
            default {
                # Feature 207 E184: a follow-up or an unknown id is said as such, in the crew's words.
                $why = $null
                if ([string]$step.reason -ceq 'finding-not-open' -and [string]$step.answer.answer -cin @('defer', 'drop', 'fix') -and -not [string]::IsNullOrWhiteSpace([string]$step.answer.finding)) {
                    $why = Get-ReviewCampaignNotOpenFindingExplanation -StoreRoot $StoreRoot -CampaignId $CampaignId -FindingId ([string]$step.answer.finding) -Action ([string]$step.answer.answer)
                }
                if ($null -ne $why -and $why.reason -cne 'finding-not-open') {
                    $lines.Add(('Your line "{0}" was recorded but is not applied. {1}' -f $typed, $why.sentence)) | Out-Null
                }
                else {
                    $reason = if ($because.ContainsKey([string]$step.reason)) { $because[[string]$step.reason] } else { [string]$step.reason }
                    $lines.Add(('Your line "{0}" was recorded but is not applied: {1}.' -f $typed, $reason)) | Out-Null
                }
            }
        }
    }
    return @($lines)
}

function Get-ReviewCampaignSignoffFindings {
    # Feature 203 T008 step (iii) (FR-011, FR-013; maintainer rulings 2026-11-09): what the review leaves behind, finding by
    # finding (id, title, where, severity), never only a count. Every finding still open is not covered (after `stop the
    # review here` too); every non-gating finding of the last complete round, or of a partial run after it, is a follow-up; every finding the ingestor demoted is
    # named with the reviewer's original severity, because a demoted blocker opens no finding and the loop can end clean on
    # it. Structured (correction 3): the sign-off renders these, the crossing stores them, and the demotion lead reads
    # `demoted_from` here rather than parsing a rendered line.
    # -RepoRoot is the project, whose files the recorded fixes are checked against; without it, the project of the store.
    [OutputType([object[]])]
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId, [AllowEmptyString()][string]$RepoRoot = '')
    $where = { param($f) $l = Get-ReviewAuthorityProperty -Object $f -Name 'location'; if ($null -eq $l -or [string]::IsNullOrWhiteSpace([string]$l)) { '' } elseif ($l -is [string]) { $l } else { $l | ConvertTo-Json -Compress -Depth 4 } }
    $item = { param([string]$Kind, $f, [string]$Severity, [string]$From)
        [pscustomobject][ordered]@{
            kind = $Kind; finding_id = [string](Get-ReviewAuthorityProperty -Object $f -Name 'finding_id'); title = [string](Get-ReviewAuthorityProperty -Object $f -Name 'title')
            location = [string](& $where $f); severity = $Severity; demoted_from = $From
        } }
    $items = [Collections.Generic.List[object]]::new()
    $projectRoot = if ($RepoRoot) { $RepoRoot } else { Get-ReviewStoreProjectRoot -StoreRoot $StoreRoot }
    $fixes = @(Get-ReviewCampaignFindingFixes -RepoRoot $projectRoot -StoreRoot $StoreRoot -CampaignId $CampaignId)
    foreach ($open in @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $CampaignId)) {
        $entry = & $item 'not-covered' $open ([string]$open.severity) ''
        $again = Format-ReviewCampaignReportedAgainText -Finding $open
        if ($again) { $entry | Add-Member -NotePropertyName note -NotePropertyValue $again }
        # Feature 207 iteration 003 T014 (FR-085): THE THIRD STATE, fixed by the crew and not reviewed. The kind stays
        # not-covered, which is true and which an older deployed retro scaffold can read; the state says which of the two it is.
        $fix = @($fixes | Where-Object { Test-ReviewCampaignFindingIdEquals -Left ([string]$_.finding_id) -Right ([string]$open.finding_id) }) | Select-Object -First 1
        if ($null -ne $fix) { $entry | Add-Member -NotePropertyMembers ([ordered]@{ state = 'fixed-not-reviewed'; fix_commit = [string]$fix.commit_id; fix_place_checkable = [bool]$fix.place_checkable }) }
        $items.Add($entry) | Out-Null
    }
    foreach ($other in @(Get-ReviewCampaignStopOtherFindings -StoreRoot $StoreRoot -CampaignId $CampaignId)) {
        if ($other.demoted) { $items.Add((& $item 'demoted' $other $other.severity $other.demoted_from)) | Out-Null }
        else { $items.Add((& $item 'follow-up' $other $other.severity '')) | Out-Null }
    }
    return @($items)
}

function Get-ReviewCampaignSignoffDecidedFindings {
    # Feature 207 iteration 003 T009 (FR-094): what the sign-off shows beside the findings of Get-ReviewCampaignSignoffFindings,
    # and the listing stores in a field of its own ("decided"), because an older deployed retro scaffold refuses a kind it does
    # not know. state: deferred (deferred_to says where to) or dropped, by the human's typed line (T010; FR-096); and
    # reported-again (kept closed, the human decided it earlier).
    [OutputType([object[]])]
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId)
    return @(
        foreach ($finding in @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $CampaignId -ClosedByTypedLine -OwnDecisions)) {
            $deferred = [string]$finding.decision -ceq 'defer'
            [pscustomobject][ordered]@{
                state = $(if ($deferred) { 'deferred' } else { 'dropped' }); finding_id = [string]$finding.finding_id; title = [string]$finding.title
                location = (Format-ReviewCampaignPlace -Location $finding.location); severity = [string]$finding.severity
                deferred_to = $(if ($deferred) { [string]$finding.decided_to } else { '' }); decided_finding_id = ''; note = ''
            }
        }
        foreach ($finding in @(Get-ReviewCampaignKeptClosedFindings -StoreRoot $StoreRoot -CampaignId $CampaignId)) {
            [pscustomobject][ordered]@{
                state = 'reported-again'; finding_id = [string]$finding.finding_id; title = [string]$finding.title
                location = (Format-ReviewCampaignPlace -Location $finding.location); severity = [string]$finding.severity
                deferred_to = ''; decided_finding_id = [string]$finding.decided_finding_id; note = (Format-ReviewCampaignReportedAgainText -Finding $finding)
            }
        }
    )
}

function Format-ReviewCampaignSignoffDecidedLine {
    # One line of the sign-off for one entry of Get-ReviewCampaignSignoffDecidedFindings.
    [OutputType([string])]
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Item)
    $at = if ([string]::IsNullOrWhiteSpace([string]$Item.location)) { '' } else { ' at ' + [string]$Item.location }
    switch -CaseSensitive ([string]$Item.state) {
        'deferred' { return ('Deferred to {0}: {1} ({2}) {3}{4}' -f [string]$Item.deferred_to, [string]$Item.finding_id, [string]$Item.severity, [string]$Item.title, $at) }
        'dropped' { return ('Dropped: {0} ({1}) {2}{3}' -f [string]$Item.finding_id, [string]$Item.severity, [string]$Item.title, $at) }
        'reported-again' { return ('Kept closed: {0} ({1}) {2}{3} - {4}' -f [string]$Item.finding_id, [string]$Item.severity, [string]$Item.title, $at, [string]$Item.note) }
        default { throw ('review-signoff-listing-unknown-state:' + [string]$Item.state) }
    }
}

function Format-ReviewCampaignSignoffFindingLine {
    # One line of the sign-off listing, rendered from one structured item of Get-ReviewCampaignSignoffFindings.
    [OutputType([string])]
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Item)
    $at = if ([string]::IsNullOrWhiteSpace([string]$Item.location)) { '' } else { ' at ' + [string]$Item.location }
    $noteProperty = $Item.PSObject.Properties['note']
    if ($null -ne $noteProperty -and -not [string]::IsNullOrWhiteSpace([string]$noteProperty.Value)) { $at += ' - ' + [string]$noteProperty.Value }
    switch -CaseSensitive ([string]$Item.kind) {
        'not-covered' {
            $stateProperty = $Item.PSObject.Properties['state']
            if ($null -ne $stateProperty -and [string]$stateProperty.Value -ceq 'fixed-not-reviewed') {
                return ('Fixed by the crew, not reviewed: {0} ({1}) {2}{3} - commit {4}{5}' -f [string]$Item.finding_id, [string]$Item.severity, [string]$Item.title, $at, ([string]$Item.fix_commit).Substring(0, 10),
                    $(if ([bool]$Item.fix_place_checkable) { '' } else { ' (claimed by the crew, place not checkable)' }))
            }
            # Feature 203 T022: a finding the human accepted at the stop is still not fixed, so it stays not covered; the line
            # says the human answered it, so the sign-off does not read as if the stop had been ignored.
            $acceptedFlag = $Item.PSObject.Properties['accepted']
            if ($null -ne $acceptedFlag -and [bool]$acceptedFlag.Value) {
                return ('Not covered (open, accepted at your stop): {0} ({1}) {2}{3}' -f [string]$Item.finding_id, [string]$Item.severity, [string]$Item.title, $at)
            }
            return ('Not covered (still open): {0} ({1}) {2}{3}' -f [string]$Item.finding_id, [string]$Item.severity, [string]$Item.title, $at)
        }
        'demoted' { return ('Demoted: {0} {1}{2} - the reviewer reported it as {3}; it was recorded as {4} because it states no concrete failure scenario.' -f [string]$Item.finding_id, [string]$Item.title, $at, [string]$Item.demoted_from, [string]$Item.severity) }
        'follow-up' { return ('Follow-up: {0} ({1}) {2}{3}' -f [string]$Item.finding_id, [string]$Item.severity, [string]$Item.title, $at) }
        default { throw ('review-signoff-listing-unknown-kind:' + [string]$Item.kind) }
    }
}

function Get-ReviewCampaignSignoffFindingLines {
    # The sign-off listing as the human reads it: one line per structured item.
    [OutputType([string[]])]
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId)
    return @(@(Get-ReviewCampaignSignoffFindings -StoreRoot $StoreRoot -CampaignId $CampaignId) | ForEach-Object { Format-ReviewCampaignSignoffFindingLine -Item $_ })
}

function Get-ReviewCampaignFindingFixBase {
    # The review a fix of this open finding has to follow: the newest run that brought back a complete review, or the run
    # that reported the finding when that is newer. Its tree is what the fix is compared with. For a carried finding (T017) only
    # a run after it was carried counts; until one has, it is the run and the tree it was carried with.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId, [Parameter(Mandatory)]$Finding)
    $carriedAt = if ($Finding.PSObject.Properties['carried_at']) { ConvertTo-ReviewAuthorityTimestamp -Value $Finding.carried_at -FieldName 'carried-finding.observed_at' } else { $null }
    $base = @(Get-ReviewAuthorityCampaignRunResults -StoreRoot $StoreRoot -CampaignId $CampaignId |
            Where-Object { $null -eq $carriedAt -or (ConvertTo-ReviewAuthorityTimestamp -Value (Get-ReviewAuthorityProperty -Object $_ -Name 'started_at') -FieldName 'review-result.started_at') -ge $carriedAt } |
            Where-Object { (Test-ReviewResultSpendsRound -Result $_) -or [string](Get-ReviewAuthorityProperty -Object $_ -Name 'run_id') -ceq [string]$Finding.run_id } |
            Sort-Object -Property { ConvertTo-ReviewAuthorityTimestamp -Value (Get-ReviewAuthorityProperty -Object $_ -Name 'started_at') -FieldName 'review-result.started_at' } |
            Select-Object -Last 1)
    if ($base.Count -eq 0 -and $null -ne $carriedAt) { return [pscustomobject]@{ run_id = [string]$Finding.run_id; target_digest = [string]$Finding.target_digest } }
    return $base
}

function Test-ReviewFindingFixCommit {
    # Feature 207 iteration 003 T013 (FR-084): what Specrew can check of a fix the crew names. The commit is in the history of
    # the files as they are, and a path at the finding's place differs from the reviewed tree, in that commit and still now.
    # A place that names no path git tracks, in the reviewed tree or in the commit, cannot be checked: place not-checkable.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$RepoRoot, [AllowNull()]$Location, [Parameter(Mandatory)][string]$CommitId, [Parameter(Mandatory)][string]$ReviewedTree)
    $no = { param([string]$Reason, [string[]]$Paths = @()) [pscustomobject]@{ valid = $false; reason = $Reason; place = ''; paths = $Paths } }
    $null = & git -C $RepoRoot merge-base --is-ancestor $CommitId HEAD 2>$null
    if ($LASTEXITCODE -ne 0) { return (& $no 'commit-not-in-history') }
    $fixedTree = [string](& git -C $RepoRoot rev-parse --verify --quiet ($CommitId + '^{tree}') 2>$null)
    $headTree = [string](& git -C $RepoRoot rev-parse --verify --quiet 'HEAD^{tree}' 2>$null)
    $paths = [string[]]@(@((Get-ReviewFindingPlacePaths -ProjectRoot $RepoRoot -Location $Location -TreeId $ReviewedTree).paths) +
        @((Get-ReviewFindingPlacePaths -ProjectRoot $RepoRoot -Location $Location -TreeId $fixedTree).paths) | Where-Object { $_ } | Select-Object -Unique)
    if ($paths.Count -eq 0) { return [pscustomobject]@{ valid = $true; reason = ''; place = 'not-checkable'; paths = $paths } }
    foreach ($path in $paths) {
        $reviewed = Get-ReviewTreeObjectId -ProjectRoot $RepoRoot -TreeId $ReviewedTree -Path $path
        if ($reviewed -cne (Get-ReviewTreeObjectId -ProjectRoot $RepoRoot -TreeId $fixedTree -Path $path) -and
            $reviewed -cne (Get-ReviewTreeObjectId -ProjectRoot $RepoRoot -TreeId $headTree -Path $path)) {
            return [pscustomobject]@{ valid = $true; reason = ''; place = 'changed'; paths = $paths }
        }
    }
    return (& $no 'place-unchanged' $paths)
}

function Add-ReviewCampaignFindingFix {
    # Feature 207 iteration 003 T013 (FR-084): THE ONE WRITER of a recorded fix, for `specrew review --record-fix <finding-id>
    # --commit <commit>`. It closes no finding: a round or the human does that. A refusal says why and writes nothing. The same
    # finding, round and commit give one fact, however often they are recorded.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$RepoRoot, [Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId,
        [AllowEmptyString()][string]$FindingId = '', [AllowEmptyString()][string]$Commit = '',
        [string]$ObservedAt = ([DateTimeOffset]::UtcNow.ToString('o'))
    )
    $refuse = { param([string]$Reason, [string]$Message) [pscustomobject]@{ written = $false; reason = $Reason; message = ($Message + ' Nothing was recorded.'); fact = $null } }
    $FindingId = ([string]$FindingId).Trim(); $Commit = ([string]$Commit).Trim()
    if ($FindingId -eq '' -or $Commit -eq '') { return (& $refuse 'finding-and-commit-required' 'A recorded fix names the finding and the commit that fixed it: --record-fix <finding-id> --commit <commit>.') }
    $finding = @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $CampaignId | Where-Object { Test-ReviewCampaignFindingIdEquals -Left ([string]$_.finding_id) -Right $FindingId }) | Select-Object -First 1
    if ($null -eq $finding) {
        $why = Get-ReviewCampaignNotOpenFindingExplanation -StoreRoot $StoreRoot -CampaignId $CampaignId -FindingId $FindingId -Action fix
        return (& $refuse $why.reason $why.sentence)
    }
    $commitId = if ($Commit.StartsWith('-')) { '' } else { [string](& git -C $RepoRoot rev-parse --verify --quiet ($Commit + '^{commit}') 2>$null) }
    if ([string]::IsNullOrWhiteSpace($commitId)) { return (& $refuse 'commit-unknown' ('This project has no commit {0}.' -f $Commit)) }
    $base = Get-ReviewCampaignFindingFixBase -StoreRoot $StoreRoot -CampaignId $CampaignId -Finding $finding
    $tree = [string](Get-ReviewAuthorityProperty -Object $base -Name 'target_digest')
    $check = Test-ReviewFindingFixCommit -RepoRoot $RepoRoot -Location $finding.location -CommitId $commitId -ReviewedTree $tree
    $short = $commitId.Substring(0, 10)
    if (-not $check.valid) {
        $sentence = if ($check.reason -ceq 'commit-not-in-history') { 'Commit {0} is not in the history of the files as they are now.' -f $short }
        else { 'Nothing at the place of finding {0} ({1}) is different from what the last review saw, in commit {2} or in the files as they are now.' -f $FindingId, ($check.paths -join ', '), $short }
        return (& $refuse $check.reason $sentence)
    }
    $runId = [string](Get-ReviewAuthorityProperty -Object $base -Name 'run_id')
    $message = 'Recorded: finding {0} is fixed by commit {1}{2}. No review round has seen it yet.' -f $FindingId, $short, $(if ($check.place -ceq 'not-checkable') { ' (claimed by the crew, place not checkable)' } else { '' })
    $token = Get-ReviewCampaignStableToken -Value ('{0}/{1}/{2}' -f $runId, $FindingId, $commitId) -Length 20
    $relative = (Get-ReviewAuthorityCampaignRelativeRoot -CampaignId $CampaignId) + "/finding-fixes/fix-$token.json"
    $path = Get-ReviewAuthorityStorePath -StoreRoot $StoreRoot -RelativePath $relative
    if ([IO.File]::Exists($path)) {
        return [pscustomobject]@{ written = $true; reason = 'already-recorded'; message = $message; fact = (Read-ReviewAuthorityFactFile -Path $path -ContractName FindingFixFact -ExpectedCampaignId $CampaignId) }
    }
    $fact = [pscustomobject][ordered]@{
        schema_version = '1.0'; fact_type = 'finding-fix'; campaign_id = $CampaignId; run_id = $runId; finding_id = $FindingId
        commit_id = $commitId; reviewed_tree = $tree; place = $check.place; authority_kind = 'crew'; observed_at = $ObservedAt
    }
    $null = Write-ReviewAuthorityImmutableFact -StoreRoot $StoreRoot -RelativePath $relative -Fact $fact -ContractName FindingFixFact -ExpectedCampaignId $CampaignId
    return [pscustomobject]@{ written = $true; reason = 'recorded'; message = $message; fact = $fact }
}

function Get-ReviewCampaignFindingFixes {
    # Feature 207 iteration 003 T013 (FR-084): THE ONE READER of the recorded fixes that count now: the newest one for each
    # finding still open, recorded after the newest review of it, and still true of the files as they are. A later round
    # answers a recorded fix, so it ends the record. What was checked when it was written is checked again here.
    # -All (T015, FR-088) also returns a recorded fix that is no longer true of the files: no review has seen it either.
    # With no Git repository to check a recorded fix against, this is an error, never "no fix recorded".
    [OutputType([object[]])]
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$RepoRoot, [Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId, [switch]$All)
    $directory = Get-ReviewAuthorityStorePath -StoreRoot $StoreRoot -RelativePath ((Get-ReviewAuthorityCampaignRelativeRoot -CampaignId $CampaignId) + '/finding-fixes')
    # T017: a fix carried into this review counts like one recorded here, until a round has answered it.
    $facts = @(
        foreach ($carried in @(Get-ReviewCampaignCarriedFindings -StoreRoot $StoreRoot -CampaignId $CampaignId | Where-Object { [string]$_.kind -ceq 'fix' })) { $carried }
        if ([IO.Directory]::Exists($directory)) { foreach ($file in [IO.Directory]::EnumerateFiles($directory, '*.json', [IO.SearchOption]::TopDirectoryOnly)) { Read-ReviewAuthorityFactFile -Path $file -ContractName FindingFixFact -ExpectedCampaignId $CampaignId } }
    )
    if ($facts.Count -eq 0) { return @() }
    $isProject = $false
    if ($RepoRoot) { $null = & git -C $RepoRoot rev-parse --is-inside-work-tree 2>$null; $isProject = ($LASTEXITCODE -eq 0) }
    if (-not $isProject) { throw ("finding-fix-project-unreadable: '{0}' is not the folder of a project, so its recorded fixes cannot be checked" -f $RepoRoot) }
    $facts = @($facts | Sort-Object -Descending -Property { ConvertTo-ReviewAuthorityTimestamp -Value (Get-ReviewAuthorityProperty -Object $_ -Name 'observed_at') -FieldName 'finding-fix.observed_at' })
    return @(foreach ($finding in @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $CampaignId)) {
            $mine = @($facts | Where-Object { Test-ReviewCampaignFindingIdEquals -Left ([string]$_.finding_id) -Right ([string]$finding.finding_id) })
            if ($mine.Count -eq 0) { continue }
            $base = Get-ReviewCampaignFindingFixBase -StoreRoot $StoreRoot -CampaignId $CampaignId -Finding $finding
            $tree = [string](Get-ReviewAuthorityProperty -Object $base -Name 'target_digest')
            foreach ($fact in @($mine | Where-Object { [string]$_.run_id -ceq [string](Get-ReviewAuthorityProperty -Object $base -Name 'run_id') })) {
                $check = Test-ReviewFindingFixCommit -RepoRoot $RepoRoot -Location $finding.location -CommitId ([string]$fact.commit_id) -ReviewedTree $tree
                if (-not $check.valid -and -not $All) { continue }
                [pscustomobject][ordered]@{
                    finding_id = [string]$finding.finding_id; finding_key = [string]$finding.finding_key; severity = [string]$finding.severity; title = [string]$finding.title
                    location = $finding.location; run_id = [string]$fact.run_id; commit_id = [string]$fact.commit_id; reviewed_tree = $tree
                    place_checkable = ($check.place -ceq 'changed'); paths = $check.paths; still_true = [bool]$check.valid
                    carried_from = $(if ([string]$fact.fact_type -ceq 'carried-finding') { [string]$finding.carried_from } else { '' })
                }
                break
            }
        })
}

function Get-ReviewCampaignFixesForRound {
    # The recorded fixes the next round is asked about: those that count now, and each carried one (T017) whatever happened to
    # its files since, because no review has seen it.
    [OutputType([object[]])]
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$RepoRoot, [Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId)
    return @(Get-ReviewCampaignFindingFixes -RepoRoot $RepoRoot -StoreRoot $StoreRoot -CampaignId $CampaignId -All | Where-Object { [bool]$_.still_true -or [string]$_.carried_from })
}

function Get-ReviewFeatureUnreviewedFixes {
    # Feature 207 iteration 003 T015 (FR-088): every recorded fix of one feature that no review round has answered, over the
    # reviews of all its iterations. The feature's reviews are those whose id differs from the named one only in the iteration.
    # T017: a fix carried into a later review is that review's to answer. -UpToThisIteration leaves out later iterations' fixes.
    [OutputType([object[]])]
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$RepoRoot, [Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId, [switch]$UpToThisIteration)
    $campaignIds = @(Get-ReviewCampaignEarlierCampaignIds -StoreRoot $StoreRoot -CampaignId $CampaignId -All)
    $handedOn = @(foreach ($id in $campaignIds) { foreach ($carried in @(Get-ReviewCampaignCarriedFindings -StoreRoot $StoreRoot -CampaignId $id)) { if ([string]$carried.kind -ceq 'fix') { [string]$carried.source_campaign_id + '/' + [string]$carried.finding_id } } })
    return @(foreach ($id in $campaignIds) {
            $iteration = $id.Substring($id.Length - 3)
            if ($UpToThisIteration -and [string]::CompareOrdinal($id, $CampaignId) -gt 0) { continue }
            foreach ($fix in @(Get-ReviewCampaignFindingFixes -RepoRoot $RepoRoot -StoreRoot $StoreRoot -CampaignId $id -All)) {
                if ($handedOn -ccontains ($id + '/' + [string]$fix.finding_id)) { continue }
                $fix | Add-Member -NotePropertyMembers ([ordered]@{ campaign_id = $id; iteration = $iteration }) -PassThru
            }
        })
}

function Format-ReviewUnreviewedFixes {
    # The fixes no review has seen, in one sentence part: id, severity, title, place, commit, iteration.
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Fixes)
    return (@($Fixes | ForEach-Object {
                $place = Format-ReviewCampaignPlace -Location $_.location
                '{0} ({1}) {2}{3} - commit {4}, iteration {5}' -f [string]$_.finding_id, [string]$_.severity, [string]$_.title, $(if ($place) { ' at ' + $place } else { '' }), ([string]$_.commit_id).Substring(0, 10), [string]$_.iteration
            }) -join '; ')
}

function Get-ReviewReleaseWarning {
    # Feature 207 iteration 003 T015 (FR-088; the maintainer's decision of 1 January 2027): THE ONE SENTENCE for an iteration
    # before a release with fixes no review has seen. It stands in the answer to a recorded fix, in the refusal of the
    # ordinary sign-off, and in the packet and the record of a partial one. '' when it does not apply.
    [OutputType([string])]
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$RepoRoot, [Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId, [AllowEmptyString()][string]$FeatureId = '', [AllowEmptyString()][string]$IterationNumber = '')
    $fixes = @(Get-ReviewFeatureUnreviewedFixes -RepoRoot $RepoRoot -StoreRoot $StoreRoot -CampaignId $CampaignId -UpToThisIteration)
    if ($fixes.Count -eq 0 -or -not [bool](Get-ReviewCampaignFixForward -RepoRoot $RepoRoot -StoreRoot $StoreRoot -CampaignId $CampaignId -FeatureId $FeatureId -IterationNumber $IterationNumber).before_release) { return '' }
    return ('This iteration is before a release, and these fixes have not been reviewed: {0}.' -f (Format-ReviewUnreviewedFixes -Fixes $fixes))
}

function Get-ReviewRecordBlockReminder {
    # Feature 207 iteration 003 (the reviewer session's ruling, 2 January 2027): the answer to a recorded fix tells the crew when
    # the review record was written before it. The record's derived block then names a round that no longer covers the source,
    # and the governance check refuses the record after the sign-off. Only said when the block differs from the one derived
    # now: a record written after the fix is right. '' otherwise, and when anything cannot be read. Nothing is written.
    [OutputType([string])]
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$RepoRoot, [AllowEmptyString()][string]$FeatureId = '', [AllowEmptyString()][string]$IterationNumber = '')
    try {
        if (-not $FeatureId -or -not $IterationNumber -or -not (Get-Command -Name 'Get-SpecrewEmbeddedIndependenceBlock' -ErrorAction SilentlyContinue)) { return '' }
        $iterationPath = 'specs/{0}/iterations/{1}' -f $FeatureId, $IterationNumber
        $record = Join-Path $RepoRoot ($iterationPath + '/review.md')
        if (-not [IO.File]::Exists($record)) { return '' }
        $held = [string](Get-SpecrewEmbeddedIndependenceBlock -ReviewLines ([IO.File]::ReadAllLines($record)))
        if (-not $held -or $held -ceq [string](Get-SpecrewDerivedIndependenceBlock -ProjectRoot $RepoRoot)) { return '' }
        return ('The review record was written before this fix, so its independent-review block is out of date. Renew it before you ask for the review sign-off: run pwsh -File .specify/extensions/specrew-speckit/scripts/validate-governance.ps1 -ProjectPath . -IterationPath {0} and replace the block in {0}/review.md with the one it prints.' -f $iterationPath)
    }
    catch { return '' }
}

function Get-ReviewCampaignFixForward {
    # Feature 207 iteration 003 T012 (FR-083, FR-086, FR-087): what the sign-off needs to know about fixes made after the
    # round: whether the campaign's iteration is before a release, as its plan says (Get-SpecrewIterationBeforeRelease), the
    # recorded fixes that count now, and the blocking and major findings still open without one. A plan that cannot be read,
    # a reader that is not loaded, or a campaign that is not the one of the named iteration is before a release: the
    # stricter rule. The iteration is the caller's, or the one whose campaign this is: the id is built from the feature and
    # the iteration number, so the iteration folders answer it, whatever the session works on now.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$RepoRoot, [Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId,
        [AllowEmptyString()][string]$FeatureId = '', [AllowEmptyString()][string]$IterationNumber = ''
    )
    $before = $true; $owners = @()
    try {
        # The turn's end loads the review engine without the shared governance functions. They are loaded here, for this call
        # only, from the engine's own version.
        if (-not (Get-Command -Name 'Get-SpecrewIterationBeforeRelease' -ErrorAction SilentlyContinue)) {
            $shared = Join-Path $PSScriptRoot '../../../extensions/specrew-speckit/scripts/shared-governance.ps1'
            if (Test-Path -LiteralPath $shared -PathType Leaf) { . $shared }
        }
        if (Get-Command -Name 'Get-SpecrewIterationBeforeRelease' -ErrorAction SilentlyContinue) {
            $named = @(if ($FeatureId -and $IterationNumber) { [pscustomobject]@{ feature = $FeatureId; iteration = $IterationNumber } }
                else {
                    foreach ($featureFolder in [IO.Directory]::EnumerateDirectories((Join-Path $RepoRoot 'specs'))) {
                        $iterations = Join-Path $featureFolder 'iterations'
                        if (-not [IO.Directory]::Exists($iterations)) { continue }
                        foreach ($iterationFolder in [IO.Directory]::EnumerateDirectories($iterations)) {
                            [pscustomobject]@{ feature = [IO.Path]::GetFileName($featureFolder); iteration = [IO.Path]::GetFileName($iterationFolder) }
                        }
                    }
                })
            $owners = @($named | Where-Object { [string]$_.iteration -match '^\d{3}$' -and (Get-ReviewCampaignIdForIteration -FeatureId ([string]$_.feature) -IterationNumber ([string]$_.iteration)) -ceq $CampaignId })
            if ($owners.Count -eq 1) {
                $before = [bool](Get-SpecrewIterationBeforeRelease -ProjectRoot $RepoRoot -FeatureRef ([string]$owners[0].feature) -IterationNumber ([string]$owners[0].iteration)).BeforeRelease
            }
        }
    }
    catch { $before = $true }
    $fixes = @(Get-ReviewCampaignFindingFixes -RepoRoot $RepoRoot -StoreRoot $StoreRoot -CampaignId $CampaignId)
    $fixed = [string[]]@($fixes | ForEach-Object { [string]$_.finding_key })
    return [pscustomobject][ordered]@{
        before_release = $before; fixes = $fixes
        feature_id = $(if ($owners.Count -eq 1) { [string]$owners[0].feature } else { '' }); iteration_number = $(if ($owners.Count -eq 1) { [string]$owners[0].iteration } else { '' })
        unfixed = @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $CampaignId | Where-Object { $fixed -cnotcontains [string]$_.finding_key })
    }
}

function Get-ReviewCampaignFixForwardHint {
    # The same, read from the store. '' when it cannot be read: a hint costs nothing.
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$RepoRoot, [Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId)
    try { return (Format-ReviewCampaignFixForwardHint -FixForward (Get-ReviewCampaignFixForward -RepoRoot $RepoRoot -StoreRoot $StoreRoot -CampaignId $CampaignId)) }
    catch { return '' }
}

function Get-ReviewCampaignRecordedFixWay {
    # Feature 207 iteration 003 (the reviewer session's ruling, 2 January 2027): what the refused line that ends a review says
    # when the crew recorded a fix and the iteration is not before a release. `opens` is the sign-off's own answer, asked of the
    # function the sign-off asks, so that the two cannot disagree. `missing` names the findings without a recorded fix. Both
    # empty: the refusal keeps its text, also when anything here cannot be read.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$RepoRoot, [Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId)
    $none = [pscustomobject]@{ opens = $false; missing = '' }
    try {
        $forward = Get-ReviewCampaignFixForward -RepoRoot $RepoRoot -StoreRoot $StoreRoot -CampaignId $CampaignId
        if ([bool]$forward.before_release -or @($forward.fixes).Count -eq 0) { return $none }
        if (@($forward.unfixed).Count -gt 0) { return [pscustomobject]@{ opens = $false; missing = [string](Format-ReviewCampaignFixForwardHint -FixForward $forward) } }
        $signoff = Get-ReviewCampaignVerdictPacketDecision -RepoRoot $RepoRoot -StoreRoot $StoreRoot -FeatureId $forward.feature_id -IterationNumber $forward.iteration_number -NoPublish
        return [pscustomobject]@{ opens = ([bool]$signoff.gate_allows -and [string]$signoff.campaign_id -ceq $CampaignId); missing = '' }
    }
    catch { return $none }
}

function Add-ReviewCampaignCrewStop {
    # Feature 203 T008 step (iii) (FR-006, FR-011; maintainer ruling 2026-11-09, condition 2): THE CREW'S OWN ENTRY POINTS FOR
    # STOPS (b) AND (c). The crew raises the stop - it disputes an open finding, proposes to defer one, or asks the human for
    # a judgment - and the human's typed line answers it (Invoke-ReviewCampaignStopAnswerLanding). Each writer sets its own
    # reason, never a sentence from the old menu. One stop at a time: while one waits for the human, no other is raised. A
    # refusal says why in plain words, returns written = $false and writes nothing.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$StoreRoot,
        [Parameter(Mandatory)][string]$CampaignId,
        [Parameter(Mandatory)][ValidateSet('dispute', 'propose-defer', 'ask')][string]$Kind,
        [AllowEmptyString()][string]$FindingId = '',
        [AllowEmptyString()][string]$Text = '',
        [AllowEmptyString()][string]$TargetDigest = 'unresolved',
        [string]$ObservedAt = ([DateTimeOffset]::UtcNow.ToString('o'))
    )
    $refuse = { param([string]$Reason, [string]$Message) [pscustomobject]@{ written = $false; reason = $Reason; message = ($Message + ' Nothing was recorded.'); stop = $null; surface = @() } }
    $FindingId = ([string]$FindingId).Trim(); $Text = ([string]$Text).Trim()
    switch ($Kind) {
        'dispute' {
            if ([string]::IsNullOrWhiteSpace($FindingId)) { return (& $refuse 'finding-required' 'A dispute names the finding it disputes: --dispute <finding-id> --reason <why>.') }
            if ([string]::IsNullOrWhiteSpace($Text)) { return (& $refuse 'reason-required' 'A dispute needs the crew''s reason, so the human can judge it: --dispute <finding-id> --reason <why>.') }
        }
        'propose-defer' {
            if ([string]::IsNullOrWhiteSpace($FindingId)) { return (& $refuse 'finding-required' 'A deferral names the finding it would move: --propose-defer <finding-id> --to <backlog item or iteration>.') }
            if ([string]::IsNullOrWhiteSpace($Text)) { return (& $refuse 'destination-required' 'A deferral needs the place the finding would go: --propose-defer <finding-id> --to <backlog item or iteration>.') }
        }
        'ask' {
            if ([string]::IsNullOrWhiteSpace($Text)) { return (& $refuse 'question-required' 'A question for the human needs its text: --ask <question>.') }
        }
    }
    if ($Text.Length -gt 2000) { return (& $refuse 'text-too-long' 'The text is longer than 2000 characters; say it shorter.') }
    if ($null -ne (Get-ReviewCampaignOpenStop -StoreRoot $StoreRoot -CampaignId $CampaignId)) {
        return (& $refuse 'stop-already-open' 'A review stop is already waiting for the human''s typed line, and it is answered first.')
    }
    if ([bool](Get-ReviewCampaignLoopState -StoreRoot $StoreRoot -CampaignId $CampaignId).stopped_here) {
        return (& $refuse 'review-stopped-here' 'The human stopped the review here, so there is no review left to raise a stop in.')
    }
    $label = ''
    if ($Kind -cne 'ask') {
        $finding = @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $CampaignId | Where-Object { (Test-ReviewCampaignFindingIdEquals -Left ([string]$_.finding_id) -Right $FindingId) -or (Test-ReviewCampaignFindingIdEquals -Left ([string]$_.finding_key) -Right $FindingId) }) | Select-Object -First 1
        if ($null -eq $finding) {
            $why = Get-ReviewCampaignNotOpenFindingExplanation -StoreRoot $StoreRoot -CampaignId $CampaignId -FindingId $FindingId -Action $(if ($Kind -ceq 'dispute') { 'dispute' } else { 'defer' })
            return (& $refuse $why.reason $why.sentence)
        }
        $label = ('{0} ({1})' -f $(if ($finding.finding_id) { [string]$finding.finding_id } else { [string]$finding.finding_key }), [string]$finding.title)
    }
    $recommendation = switch ($Kind) {
        'dispute' { '{0}: {1}' -f $label, $Text }
        'propose-defer' { '{0} to {1}.' -f $label, $Text }
        default { $Text }
    }
    $budget = Get-ReviewCampaignRoundBudgetState -StoreRoot $StoreRoot -CampaignId $CampaignId
    $decision = Resolve-ReviewCampaignPauseDecision -Findings @() -RoundsUsed ([int]$budget.rounds_used) -BudgetTotal ([Math]::Max(1, [int]$budget.budget_total))
    $runId = 'run-crew-' + (Get-ReviewCampaignStableToken -Value ('{0}/{1}/{2}/{3}/{4}' -f $CampaignId, $Kind, $FindingId, $Text, $ObservedAt) -Length 20)
    $stopKind = if ($Kind -ceq 'ask') { 'c-judgment' } else { 'b-dispute-or-defer' }
    $fact = New-ReviewCampaignPendingPauseFact -CampaignId $CampaignId -RunId $runId -TargetDigest $(if ([string]::IsNullOrWhiteSpace($TargetDigest)) { 'unresolved' } else { $TargetDigest }) `
        -Decision $decision -ObservedAt $ObservedAt -StopKind $stopKind -StopReason $Kind
    $fact | Add-Member -NotePropertyName recommendation -NotePropertyValue $recommendation -Force
    $null = Write-ReviewCampaignPendingPauseFact -StoreRoot $StoreRoot -Fact $fact
    $openFindings = @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $CampaignId)
    return [pscustomobject]@{ written = $true; reason = $Kind; message = ''; stop = $fact; surface = @(Format-ReviewCampaignStopSurface -Stop $fact -OpenFindings $openFindings -OtherFindings @(Get-ReviewCampaignStopOtherFindings -StoreRoot $StoreRoot -CampaignId $CampaignId) -KeptClosedFindings @(Get-ReviewCampaignKeptClosedFindings -StoreRoot $StoreRoot -CampaignId $CampaignId)) }
}

function Test-ReviewCampaignStopHereTurnUsed {
    # Feature 207 round 14: whether the typed `stop the review here` of this capture already stopped a review. Its decision is
    # the landing. Its acceptance of the findings is written first, and a sign-off that then fails leaves the human's answer
    # standing for that same round, so an acceptance counts only when it is another round's.
    [OutputType([bool])]
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)]$Capture, [AllowEmptyString()][string]$CampaignId = '', [AllowEmptyString()][string]$RunId = '')
    foreach ($landing in @(Get-ReviewCampaignTurnLandings -StoreRoot $StoreRoot -TurnIdentity ([string](Get-ReviewAuthorityProperty -Object $Capture -Name 'turn_identity')))) {
        if ($landing.fact_type -ceq 'pause-decision' -or $landing.run_id -cne $RunId -or $landing.campaign_id -cne $CampaignId) { return $true }
    }
    return $false
}

function Invoke-ReviewCampaignHaltLanding {
    # The typed `stop the review here`, captured with no stop open (bound to no run), lands as a stop of its own: a pause
    # fact (stop (c), reason human-halt) answered `stop-here` in the same act, then the capture is spent. Returns the capture
    # it landed, or $null when there is none.
    # Feature 207 round 15 (finding-bb754a0a24901bce): the stop's run ID is made from the captured line, so a landing that stopped
    # after writing the stop is found again by it, and finished: the same decision, at the stop's own time, then the stamp.
    # -FinishOnly finishes such a halt and starts none, for a caller whose campaign already has a stop open.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ProjectRoot, [Parameter(Mandatory)][string]$StoreRoot, [Parameter(Mandatory)][string]$CampaignId, [switch]$FinishOnly)
    if (-not (Get-Command -Name 'Get-SpecrewPauseDecisionAuthorization' -ErrorAction SilentlyContinue)) { return $null }
    $capture = Get-SpecrewPauseDecisionAuthorization -ProjectRoot $ProjectRoot -Choice stop-here
    if ($null -eq $capture -or -not [string]::IsNullOrWhiteSpace([string]$capture.run_id)) { return $null }
    # Feature 207 round 14: a typed line that stopped a review once is only stamped; it does not stop it again after a reset.
    if (Test-ReviewCampaignStopHereTurnUsed -StoreRoot $StoreRoot -Capture $capture) {
        $null = Complete-SpecrewPauseDecisionAuthorization -ProjectRoot $ProjectRoot -Choice stop-here -AuthorizationRef 'already-applied'
        return $null
    }
    $haltRunId = { param([string]$Id) 'run-halt-' + (Get-ReviewCampaignStableToken -Value ('{0}/{1}' -f $Id, [string]$capture.response_hash + [string]$capture.observed_at) -Length 20) }
    # One typed line halts one review: a halt this line began in another campaign is finished there.
    $campaigns = Join-Path $StoreRoot 'campaigns'
    if ([IO.Directory]::Exists($campaigns)) {
        foreach ($directory in [IO.Directory]::EnumerateDirectories($campaigns)) {
            $id = [IO.Path]::GetFileName($directory)
            if ([IO.File]::Exists([IO.Path]::Combine($directory, 'runs', (& $haltRunId $id), 'pending-pause.json'))) { $CampaignId = $id; break }
        }
    }
    $runId = & $haltRunId $CampaignId
    $started = @(Get-ReviewCampaignPauseRecords -StoreRoot $StoreRoot -CampaignId $CampaignId | Where-Object { [string]$_.run_id -ceq $runId }) | Select-Object -First 1
    if ($null -ne $started) { $at = ConvertTo-ReviewObservedTimestampString -Value (Get-ReviewAuthorityProperty -Object $started.pause -Name 'observed_at') }
    elseif ($FinishOnly) { return $null }
    else {
        $at = [DateTimeOffset]::UtcNow.ToString('o')
        $digest = 'unresolved'
        try { $state = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $ProjectRoot; if ($null -ne $state -and [bool]$state.ok) { $digest = [string]$state.tree_id } } catch { $digest = 'unresolved' }
        $budget = Get-ReviewCampaignRoundBudgetState -StoreRoot $StoreRoot -CampaignId $CampaignId
        $decision = Resolve-ReviewCampaignPauseDecision -Findings @() -RoundsUsed ([int]$budget.rounds_used) -BudgetTotal ([Math]::Max(1, [int]$budget.budget_total))
        $fact = New-ReviewCampaignPendingPauseFact -CampaignId $CampaignId -RunId $runId -TargetDigest $digest -Decision $decision -ObservedAt $at -StopKind 'c-judgment' -StopReason 'human-halt'
        $fact | Add-Member -NotePropertyName recommendation -NotePropertyValue 'The human stopped the review here between stops.' -Force
        $null = Write-ReviewCampaignPendingPauseFact -StoreRoot $StoreRoot -Fact $fact
    }
    $haltTurn = if ($capture.PSObject.Properties['turn_identity']) { [string]$capture.turn_identity } else { '' }
    $null = Write-ReviewCampaignPauseDecisionFact -StoreRoot $StoreRoot -Fact (New-ReviewCampaignPauseDecisionFact -CampaignId $CampaignId -RunId $runId -Choice stop-here -ObservedAt $at -TurnIdentity $haltTurn)
    if (Get-Command -Name 'Complete-SpecrewPauseDecisionAuthorization' -ErrorAction SilentlyContinue) {
        $null = Complete-SpecrewPauseDecisionAuthorization -ProjectRoot $ProjectRoot -Choice stop-here -AuthorizationRef ('review-halt:' + $runId)
    }
    return $capture
}

function New-ReviewCampaignOpenStopRefusal {
    # The launch refused because a stop waits for the human: nothing reserved, launched or spent, and the stop's own
    # surface carried out so the CLI and the navigator show the same text.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Identity, [Parameter(Mandatory)][string]$StoreRoot, [AllowNull()]$DesignContext,
        [Parameter(Mandatory)]$Stop, [AllowEmptyCollection()][object[]]$Diagnostics = @()
    )
    $kind = [string](Get-ReviewAuthorityProperty -Object $Stop -Name 'stop_kind')
    $openFindings = @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId ([string]$Identity.campaign_id))
    # Feature 203 iteration 002, round 4's stop: the refusal names the lines the human already typed for this stop. The
    # project is the one whose campaign store this is (<project>/.specrew/review/authority); any other store names none.
    $storedLines = @()
    $fullStore = [IO.Path]::GetFullPath($StoreRoot).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
    if ((($fullStore -replace '\\', '/') -split '/' | Select-Object -Last 3) -join '/' -ceq '.specrew/review/authority') {
        $projectRoot = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $fullStore))
        try { $storedLines = @(Get-ReviewCampaignStopStoredAnswerLines -ProjectRoot $projectRoot -StoreRoot $StoreRoot -CampaignId ([string]$Identity.campaign_id) -Stop $Stop -OpenFindings $openFindings) }
        catch { $storedLines = @('Specrew could not check whether you already typed a line for this stop; a line you typed may be waiting.') }
    }
    return [pscustomobject][ordered]@{
        status = 'paused'; reason = ('review-stop-open:' + $kind)
        reason_detail = [string](Get-ReviewAuthorityProperty -Object $Stop -Name 'recommendation')
        stop_kind = $kind; next_host = [string](Get-ReviewAuthorityProperty -Object $Stop -Name 'next_host')
        invoked = $false; result = $null
        campaign_id = [string]$Identity.campaign_id; run_id = [string]$Identity.run_id; target_lineage = [string]$Identity.target_lineage
        store_root = [IO.Path]::GetFullPath($StoreRoot); authority_mode = 'campaign'
        design_context = if ($null -ne $DesignContext) { [string]$DesignContext.classification } else { '' }
        resolved_design_context = if ($null -ne $DesignContext) { @($DesignContext.resolved_refs) } else { @() }
        unresolved_design_context = @()
        pause = $Stop; pause_decision = $null; pause_run_id = [string](Get-ReviewAuthorityProperty -Object $Stop -Name 'run_id')
        pause_surface = @(Format-ReviewCampaignStopSurface -Stop $Stop -OpenFindings $openFindings -StoredAnswerLines $storedLines `
                -OtherFindings @(Get-ReviewCampaignStopOtherFindings -StoreRoot $StoreRoot -CampaignId ([string]$Identity.campaign_id)) `
                -KeptClosedFindings @(Get-ReviewCampaignKeptClosedFindings -StoreRoot $StoreRoot -CampaignId ([string]$Identity.campaign_id)))
        continuation_authorized = $false; continuation_reason = ('review-stop-open:' + $kind)
        diagnostics = @($Diagnostics)
    }
}

function New-ReviewCampaignAuthorityStoreRefusal {
    # SPECREW-AUTHORITY-CONSUMER: authority-store-read-failure
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Identity,
        [Parameter(Mandatory)][string]$StoreRoot,
        [AllowNull()]$DesignContext,
        [AllowEmptyCollection()][object[]]$Diagnostics = @(),
        [Parameter(Mandatory)][string]$FailureReason
    )
    return [pscustomobject][ordered]@{
        status = 'paused'; reason = 'review-authority-store-invalid'
        invoked = $false; result = $null
        campaign_id = [string]$Identity.campaign_id; run_id = [string]$Identity.run_id; target_lineage = [string]$Identity.target_lineage
        store_root = [IO.Path]::GetFullPath($StoreRoot); authority_mode = 'campaign'
        design_context = if ($null -ne $DesignContext) { [string]$DesignContext.classification } else { '' }
        resolved_design_context = if ($null -ne $DesignContext) { @($DesignContext.resolved_refs) } else { @() }
        unresolved_design_context = @()
        pause = $null; pause_decision = $null
        pause_surface = @(
            'Specrew could not read its review authority safely, so it will not start another reviewer.',
            '',
            ('What went wrong: ' + $FailureReason),
            '',
            'Repair or restore the files under .specrew/review/authority, then run the review again.'
        )
        continuation_authorized = $false
        continuation_reason = 'review-authority-store-invalid'
        diagnostics = @($Diagnostics)
    }
}

function Add-ReviewCampaignRoundPause {
    # T001 / FR-001. THE ROUND TERMINAL. Every round ends here: the engine records what it found and
    # what it cost, then hands the decision back to the human. It never starts another round on its
    # own - that is the whole point. Ledger F8 measured what the missing pause cost: fifteen fix
    # rounds on one target with no sanctioned way to stop.
    #
    # Cost is CUMULATIVE across the campaign, so the human sees what the campaign has spent rather
    # than what this one round took.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$StoreRoot,
        [Parameter(Mandatory)][string]$CampaignId,
        [Parameter(Mandatory)][string]$RunId,
        [Parameter(Mandatory)][string]$TargetDigest,
        [Parameter(Mandatory)][string]$ProjectName,
        [Parameter(Mandatory)]$Result,
        [Parameter(Mandatory)][string]$ObservedAt,
        [AllowEmptyString()][string]$RepoRoot = ''
    )

    # Feature 203 T008 (DRIFT-052 item 3): the rounds used are the prior rounds that collected a complete review, plus
    # this one only when it did too. A run that brought back no complete review costs no round, so its pause must not
    # say it did.
    $budgetState = Get-ReviewCampaignRoundBudgetState -StoreRoot $StoreRoot -CampaignId $CampaignId -ExcludeRunId $RunId -RepoRoot $RepoRoot
    $invokedPrior = @($budgetState.invoked_results)
    $roundsUsed = [int]$budgetState.rounds_used + $(if (Test-ReviewResultSpendsRound -Result $Result) { 1 } else { 0 })

    $elapsedMs = [double]([long](Get-ReviewAuthorityProperty -Object $Result -Name 'duration_ms'))
    foreach ($prior in $invokedPrior) {
        $priorMs = [long](Get-ReviewAuthorityProperty -Object $prior -Name 'duration_ms')
        if ($priorMs -gt 0) { $elapsedMs += $priorMs }
    }

    # Assigned to a variable BEFORE wrapping. Get-ReviewAuthorityProperty returns collections with
    # -NoEnumerate, so `@(Get-ReviewAuthorityProperty ...)` inline nests the whole findings array inside
    # a single element and the decision counted a wrapper instead of findings. The callee now flattens
    # defensively as well; this line is corrected too, because relying on a downstream repair to make a
    # wrong call right is how the next caller gets it wrong again.
    $resultFindings = Get-ReviewAuthorityProperty -Object $Result -Name 'findings'
    # -Result carried so an unfinished review cannot render as a clean one: findings=0 on a timed-out
    # run means WE DO NOT KNOW, not NOTHING WAS FOUND.
    $decision = Resolve-ReviewCampaignPauseDecision -Result $Result -Findings @($resultFindings) `
        -RoundsUsed $roundsUsed -BudgetTotal ([int]$budgetState.budget_total) `
        -ElapsedMinutes ([Math]::Round($elapsedMs / 60000, 0))

    # Feature 203 T008 step (iii) (FR-005, FR-006; DRIFT-052 item 5): a round writes a pause fact only for a stop. A
    # reviewer that changed the frozen copy stops at (c) and never counts as clean (the 2026-11-09 ruling); the round
    # that spends the last of the budget with a finding still open stops at (a). Any other round - clean, or fix-needed
    # within the budget - writes nothing: the crew fixes and runs the next round, and no stop asks for one.
    $stopKind = ''; $stopReason = ''
    $openFindings = @()
    if (Test-ReviewResultContainmentViolated -Result $Result) { $stopKind = 'c-judgment'; $stopReason = 'containment-violated' }
    else {
        $openFindings = @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $CampaignId)
        if ($roundsUsed -ge [int]$budgetState.budget_total -and $openFindings.Count -gt 0) { $stopKind = 'a-budget-spent'; $stopReason = 'budget-spent' }
    }
    if ([string]::IsNullOrWhiteSpace($stopKind)) {
        return [pscustomobject]@{ recorded = $false; decision = $decision; fact = $null; surface = $null; stop_kind = '' }
    }
    $fact = New-ReviewCampaignPendingPauseFact -CampaignId $CampaignId -RunId $RunId -TargetDigest $TargetDigest -Decision $decision -ObservedAt $ObservedAt `
        -StopKind $stopKind -StopReason $stopReason
    # The stop's own reason (maintainer ruling 2026-11-09): never a sentence from the old menu.
    $stopReasonText = if ($stopKind -ceq 'c-judgment') { 'The reviewer changed the frozen copy of your files it was reviewing, so its review cannot count as clean, whatever it found.' }
    else { 'The review budget is spent and findings are still open.' }
    $fact | Add-Member -NotePropertyName recommendation -NotePropertyValue $stopReasonText -Force
    $recorded = $false
    try { $recorded = [bool](Write-ReviewCampaignPendingPauseFact -StoreRoot $StoreRoot -Fact $fact).created }
    catch { $recorded = $false }
    $surface = @(Format-ReviewCampaignStopSurface -Stop $fact -OpenFindings $openFindings -OtherFindings @(Get-ReviewCampaignStopOtherFindings -StoreRoot $StoreRoot -CampaignId $CampaignId) `
            -KeptClosedFindings @(Get-ReviewCampaignKeptClosedFindings -StoreRoot $StoreRoot -CampaignId $CampaignId))
    return [pscustomobject]@{ recorded = $recorded; decision = $decision; fact = $fact; surface = $surface; stop_kind = $stopKind }
}

function Invoke-ReviewCampaignStopHereLanding {
    # T002 / FR-005. The "stop here" choice, landed as ONE action.
    #
    # T067's endgame is why this exists: a bare stop ruling wedged against the signoff gate, because
    # accepted-residuals-on-an-unreviewed-tree was inexpressible. The session correctly refused to
    # bypass, and the human was left adjudicating between two governors by hand - which a consumer
    # cannot do. Composing the three sanctioned steps removes the collision instead of documenting it.
    #
    # The ORDER is a safety property, not sequencing convenience:
    #   1. verify the frozen tree            - so acceptance describes a tree that was just checked
    #   2. record the identity-bound accept  - so the gate has something real to consult
    #   3. sync the gate                     - which now finds the evidence it demands
    # A failed step STOPS the chain. Accepting residuals against an unverified tree is precisely the
    # state this feature exists to make impossible, so it must not be reachable by falling forward.
    #
    # Each step is an injectable port with a real default, matching this module's existing port
    # style, so the composition is testable without a live reviewer.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][string]$StoreRoot,
        [Parameter(Mandatory)][string]$CampaignId,
        [Parameter(Mandatory)][string]$RunId,
        [Parameter(Mandatory)][string]$AuthorizedBy,
        [Parameter(Mandatory)][string]$AuthorizationRef,
        [Parameter(Mandatory)][string]$Rationale,
        # Feature 203 T012 (FR-024, FR-041): the typed turn of the `stop the review here` this landing spends.
        [AllowEmptyString()][string]$TurnIdentity = '',
        [scriptblock]$GatingPrecondition,
        [scriptblock]$VerifyPort,
        [scriptblock]$AcceptPort,
        [scriptblock]$GateSyncPort
    )

    $context = [pscustomobject]@{
        project_root = $ProjectRoot; store_root = $StoreRoot; campaign_id = $CampaignId; run_id = $RunId
        authorized_by = $AuthorizedBy; authorization_ref = $AuthorizationRef; rationale = $Rationale; turn_identity = $TurnIdentity
    }

    if ($null -eq $VerifyPort) {
        $VerifyPort = {
            param($ctx)
            # THIS DEFAULT HAD NEVER EXECUTED. It called New-GitReviewTargetSnapshot with -RepoRoot -
            # a parameter that does not exist - and supplied no -RunId, which is mandatory. PowerShell
            # threw on the binding before verification began, so the PUBLIC option-2 path could not
            # complete a sign-off at all. Every fixture in the stop-here suite injects -VerifyPort,
            # including the ones added the same morning to guard this very landing, so nothing saw it.
            #
            # CORRECTING THE ARGUMENTS IS NOT THE FIX. The fix is that the defaults now RUN in at least
            # one path (see campaign-stop-here-real-ports.Tests.ps1); otherwise the next defect inside
            # this function is exactly as invisible and we meet it a round later.
            # IT REUSES THE PRODUCTION VERIFICATION PORT rather than calling the verifier directly, and
            # that is the actual fix rather than the argument correction.
            #
            # Correcting -OriginRepo/-RunId made the call bind, and the chain still stopped at
            # verification reporting "no verification plan" for a project that HAS one. The reason is a
            # second defect the first one was hiding: `.specrew/**` is excluded from the snapshot tree,
            # so the plan is captured as bytes and materialized only by New-GitReviewTargetVerificationCopy.
            # Verifying against the raw snapshot could therefore NEVER find a plan - the default was
            # wrong in two independent ways, and one throw concealed the other.
            #
            # New-ReviewProductionVerificationPort already does the whole sequence the campaign run
            # relies on: make the verification copy, run the plan inside it, dispose it, and confirm the
            # ORIGINAL frozen target was not mutated. Reusing it means stop-here verifies exactly the way
            # a review round does, and there is one implementation to keep correct instead of two that
            # drift.
            $snapshot = $null
            $verification = $null
            $evidenceDirectory = $null
            try {
                $snapshot = New-GitReviewTargetSnapshot -OriginRepo $ctx.project_root -RunId $ctx.run_id
                # implementer_evidence_path is a FILE, not a directory - the ingestor builds it as
                # `<run>/implementer-evidence.json`. Passing a directory made the evidence writer try to
                # OPEN it and fail with an access error, which surfaced as a warning while verification
                # carried on: the exact shape of a defect that a fixture with an injected port could
                # never have shown, found on the second run of the real one.
                # UNIQUE PER ATTEMPT, not per run. A fixed path per run id collides the moment stop-here
                # is attempted twice for the same round - which is exactly what a REFUSED landing now
                # invites, since the answer survives and the human is told to try again. The second
                # attempt then fails writing evidence, and verification reports a failure that has
                # nothing to do with the project. Found by running this test twice.
                $evidenceDirectory = Join-Path ([IO.Path]::GetTempPath()) ("specrew-stop-here-evidence/" + [string]$ctx.run_id + '/' + [guid]::NewGuid().ToString('N').Substring(0, 12))
                [IO.Directory]::CreateDirectory($evidenceDirectory) | Out-Null
                $evidenceFile = Join-Path $evidenceDirectory 'implementer-evidence.json'
                $verificationPort = New-ReviewProductionVerificationPort
                $verification = & $verificationPort.execute $snapshot ([pscustomobject]@{ implementer_evidence_path = $evidenceFile })
            }
            finally {
                # The snapshot is a linked git worktree. Leaving it behind on every stop-here accumulates
                # worktrees the consumer never asked for and git later complains about.
                if ($null -ne $snapshot) {
                    try { Remove-GitReviewTargetSnapshot -Snapshot $snapshot | Out-Null } catch { $null = $_ }
                }
                # Round-13 finding (DRIFT-199-I001-122): the attempt directory is TRANSPORT - the
                # verification outcome object already carries everything the caller reads below - so
                # leaving it meant every stop-here attempt, landed or refused, accumulated a GUID
                # directory under the system temp path forever. Removed here, with the per-run parent
                # folded away when this was its last attempt; a cleanup failure stays non-fatal.
                if (-not [string]::IsNullOrWhiteSpace([string]$evidenceDirectory)) {
                    try {
                        if (Test-Path -LiteralPath $evidenceDirectory) { Remove-Item -LiteralPath $evidenceDirectory -Recurse -Force }
                        $evidenceRunParent = Split-Path -Parent $evidenceDirectory
                        if ((Test-Path -LiteralPath $evidenceRunParent) -and @([IO.Directory]::GetFileSystemEntries($evidenceRunParent)).Count -eq 0) {
                            [IO.Directory]::Delete($evidenceRunParent)
                        }
                    }
                    catch { $null = $_ }
                }
            }
            # The diagnosis is carried THROUGH the port, not dropped here. A port that narrows its
            # result to {ok, reason} is where a derived explanation quietly dies (FR-013).
            return [pscustomobject]@{
                ok = [bool]$verification.ok; reason = [string]$verification.reason
                diagnosis = [string](Get-ReviewAuthorityProperty -Object $verification -Name 'diagnosis')
                command_labels = (Get-ReviewAuthorityProperty -Object $verification -Name 'command_labels')
            }
        }
    }
    if ($null -eq $AcceptPort) {
        $AcceptPort = {
            param($ctx)
            $disposition = Add-ReviewCampaignHumanDisposition -StoreRoot $ctx.store_root -CampaignId $ctx.campaign_id `
                -RunId $ctx.run_id -Decision accept-current -AuthorizedBy $ctx.authorized_by `
                -AuthorizationRef $ctx.authorization_ref -Rationale $ctx.rationale -TurnIdentity ([string]$ctx.turn_identity)
            return [pscustomobject]@{ ok = ($null -ne $disposition); reason = 'residuals-accepted' }
        }
    }
    if ($null -eq $GateSyncPort) {
        $GateSyncPort = {
            param($ctx)
            # signoff-gate-wiring.ps1 is NOT in _load.ps1's set, so this default threw
            # "Invoke-ContinuousCoReviewSignoffGateIfEnabled is not recognized" the first time it was
            # ever executed. Third load-order defect of the day in a production default, and the third
            # found by running rather than by testing - the suites dot-source this file in BeforeAll,
            # which is a load order production does not have.
            if (-not (Get-Command -Name 'Invoke-ContinuousCoReviewSignoffGateIfEnabled' -ErrorAction SilentlyContinue)) {
                $gateWiring = Join-Path $PSScriptRoot 'signoff-gate-wiring.ps1'
                if (Test-Path -LiteralPath $gateWiring -PathType Leaf) { try { . $gateWiring } catch { $null = $_ } }
            }
            Invoke-ContinuousCoReviewSignoffGateIfEnabled -ProjectRoot $ctx.project_root -BoundaryType 'review-signoff'
            return [pscustomobject]@{ ok = $true; reason = 'signoff-gate-allow' }
        }
    }

    if ($null -eq $GatingPrecondition) {
        $GatingPrecondition = {
            param($ctx)
            # READ THE RESULT, NEVER THE SUMMARY (maintainer ruling 2026-08-11, live-store hazard).
            #
            # This landing completes review sign-off. Until now it trusted that the human had been shown
            # an accurate decision surface - and DRIFT-199-I001-033 wrote a pending-pause fact into the
            # LIVE store reading `blocking 0, major 0, minor 1, "Nothing here blocks you. Stopping here
            # saves the minor findings as follow-ups"` for a round whose result holds 2 BLOCKING and 5
            # MAJOR findings. The fix corrected the code; it could not correct a fact already written,
            # and authority facts are immutable by design. So the surface actively RECOMMENDED the
            # option that completes sign-off on a round with two blocking findings.
            #
            # A derived count is written by whatever logic held at the time. The terminal result is what
            # the reviewer actually returned. Those are different trust levels, and only one of them is
            # safe to sign off against. Fails CLOSED: an unreadable or absent result refuses, because a
            # sign-off that cannot see what it is signing off is the failure this whole feature exists
            # to prevent.
            #
            # Severities are read POST-demotion, which is correct rather than incidental: the T005
            # contract lowers a gating finding that states no concrete failure scenario, and a finding
            # the contract demoted genuinely does not gate. This counts what still gates.
            $result = $null
            try { $result = Get-ReviewRunAuthorityFact -StoreRoot $ctx.store_root -CampaignId $ctx.campaign_id -RunId $ctx.run_id -Stage result }
            catch { $result = $null }
            if ($null -eq $result) {
                return [pscustomobject]@{
                    ok = $false; reason = 'stop-here-result-unavailable'
                    diagnosis = 'Specrew cannot find the saved result for this review round, so it cannot confirm what the round found. Run a fresh review of your files as they are now before completing sign-off: specrew review --live'
                }
            }
            # Direct assignment, never @(...) around the call: the accessor returns collections with
            # -NoEnumerate, and wrapping the CALL nests the whole list as one element. That exact trap
            # is what produced the wrong fact this guard exists to catch.
            $rawFindings = Get-ReviewAuthorityProperty -Object $result -Name 'findings'
            $findings = [Collections.Generic.List[object]]::new()
            foreach ($item in @($rawFindings)) {
                if ($null -eq $item) { continue }
                if ($item -is [System.Collections.IEnumerable] -and $item -isnot [string] -and $item -isnot [System.Collections.IDictionary]) {
                    foreach ($inner in $item) { if ($null -ne $inner) { $findings.Add($inner) | Out-Null } }
                    continue
                }
                $findings.Add($item) | Out-Null
            }
            $blocking = 0; $major = 0
            foreach ($finding in $findings) {
                switch (([string](Get-ReviewAuthorityProperty -Object $finding -Name 'severity')).Trim().ToLowerInvariant()) {
                    'blocking' { $blocking++ }
                    'major' { $major++ }
                }
            }

            # ARM 1 - BLOCKING ALWAYS REFUSES. Accepting a blocking finding as a residual defeats what
            # the severity means. No summary agreement can license it.
            if ($blocking -gt 0) {
                $way = Get-ReviewCampaignRecordedFixWay -RepoRoot $ctx.project_root -StoreRoot $ctx.store_root -CampaignId $ctx.campaign_id
                if ($way.opens) {
                    return [pscustomobject]@{
                        ok = $false; reason = ('stop-here-refused-blocking-findings:blocking={0}' -f $blocking)
                        diagnosis = ('This review round found {0} blocking finding{1}, so this line cannot end the review. It is not needed: every finding still open has a recorded fix, and this iteration is not before a release, as its plan says, so the ordinary review sign-off opens over the recorded fixes, without another round. The sign-off names each fix as not reviewed, and the next review starts with them.' -f $blocking, $(if ($blocking -eq 1) { '' } else { 's' }))
                        next_step = 'go on with the review sign-off; this line is not needed again.'
                    }
                }
                return [pscustomobject]@{
                    ok = $false; reason = ('stop-here-refused-blocking-findings:blocking={0}' -f $blocking)
                    # Feature 207 iteration 002 (the reviewer session's ruling, 27 Dec): the text named "option 1 and a new
                    # authorization reference", a numbered menu that no longer exists. It names the routes that exist. What is
                    # refused is unchanged.
                    diagnosis = ('This review round found {0} finding{1} that must be fixed before sign-off, so this line cannot end the review. What works: fix {2} and run another round; or answer each blocking finding by its own typed line, as the review stop lists them (a finding you defer or drop by its id is closed here), and the review sign-off is then offered without this line.' -f $blocking, $(if ($blocking -eq 1) { '' } else { 's' }), $(if ($blocking -eq 1) { 'it' } else { 'them' })) +
                    $(if ($way.missing) { ' ' + $way.missing } else { '' })
                }
            }

            # ARMS 2 AND 3 - CONSENT GIVEN AGAINST FALSE INFORMATION IS NOT CONSENT.
            #
            # Majors are MEANT to be acceptable as residuals: the decision surface itself says "Look at
            # the major findings; fix what matters to you, then stop here." Refusing them outright would
            # leave stop-here technically present and practically dead, since a minor-only round never
            # needed it - minors do not gate.
            #
            # So the question is not whether majors are acceptable. It is whether the human SAW them.
            # The live-store hazard was never that majors might be accepted; it was that the surface
            # said there were none while the result held five. What must be verified is that the number
            # they consented to is the number that is true.
            #
            # This is STRICTER than a plain "no majors" test where it matters: a summary claiming 5
            # majors when the result holds 7 passes "no majors" and fails this. Tighter on the failure
            # that occurred, looser on the one that never did.
            #
            # Both counts are POST-demotion - the pause fact's counts are derived from the ingested
            # result, whose severities the T005 contract has already lowered - so a demoted finding is
            # counted identically on both sides and cannot manufacture a false mismatch.
            if ($major -gt 0) {
                $pauseRecord = $null
                try {
                    $pauseRecord = @(Get-ReviewCampaignPauseRecords -StoreRoot $ctx.store_root -CampaignId $ctx.campaign_id |
                            Where-Object { [string]$_.run_id -ceq [string]$ctx.run_id }) | Select-Object -First 1
                }
                catch { $pauseRecord = $null }

                if ($null -eq $pauseRecord) {
                    return [pscustomobject]@{
                        ok = $false; reason = ('stop-here-refused-consent-unverifiable:major={0}' -f $major)
                        diagnosis = ('This round found {0} finding{1} worth your attention, but Specrew has no record of the summary you were shown, so it cannot treat your answer as informed. Run a fresh review of your files as they are now to see the real numbers: specrew review --live' -f $major, $(if ($major -eq 1) { '' } else { 's' }))
                    }
                }

                # Feature 207 iteration 002 T005 (FR-063; E219): compared only when the stop record carries a count.
                #
                # Since the numbered menu was removed (feature 203 T008 step (iii)) a stop names its open findings one by
                # one and its record carries no count. A missing count read here as 0, so the line the stop itself offers
                # was refused for every round with a major finding: "it reported 0 findings ... the round actually found
                # 1". What that human was shown is the findings themselves, listed by the stop from the store, so there
                # is no second number that could disagree with the result. A record written before, which does carry a
                # count, is still compared: the hazard this check exists for is a stored summary that is wrong.
                $pauseFact = $pauseRecord.pause
                if ((Get-ReviewAuthorityPropertyNames -Object $pauseFact) -cnotcontains 'major_count') {
                    return [pscustomobject]@{ ok = $true; reason = ('stop-lists-its-findings:major={0}' -f $major) }
                }
                $shownMajor = [int](Get-ReviewAuthorityProperty -Object $pauseFact -Name 'major_count')
                if ($shownMajor -ne $major) {
                    return [pscustomobject]@{
                        ok = $false; reason = ('stop-here-refused-summary-mismatch:shown={0};actual={1}' -f $shownMajor, $major)
                        diagnosis = ('The summary you were shown does not match what this round found - it reported {0} finding{1} needing your attention, and the round actually found {2}. Specrew cannot treat your answer as informed, so sign-off will not complete. Run a fresh review of your files as they are now to see the real numbers: specrew review --live' -f $shownMajor, $(if ($shownMajor -eq 1) { '' } else { 's' }), $major)
                    }
                }
            }

            return [pscustomobject]@{ ok = $true; reason = ('consent-matches-result:major={0}' -f $major) }
        }
    }

    $steps = [Collections.Generic.List[object]]::new()
    # The precondition runs FIRST, before verification, so a gating round costs nothing at all: no
    # frozen-tree verification, no residual acceptance, no gate sync. A failed step stops the chain.
    $ordered = @(
        @{ name = 'gating-precondition'; port = $GatingPrecondition },
        @{ name = 'verification'; port = $VerifyPort },
        @{ name = 'residual-acceptance'; port = $AcceptPort },
        @{ name = 'gate-sync'; port = $GateSyncPort }
    )

    $failedStep = $null
    $failureReason = $null
    $failureDiagnosis = ''
    $failureNextStep = ''
    $verificationLabels = @()
    foreach ($step in $ordered) {
        $outcome = $null
        try { $outcome = & $step.port $context }
        catch { $outcome = [pscustomobject]@{ ok = $false; reason = [string]$_.Exception.Message } }
        $ok = ($null -ne $outcome -and [bool]$outcome.ok)
        $steps.Add([pscustomobject]@{ name = [string]$step.name; ok = $ok; reason = [string]$outcome.reason })
        if ($ok -and [string]$step.name -ceq 'verification') {
            # Read defensively: a port returning the ordinary {ok, reason} shape must not throw here.
            # DIRECT ASSIGNMENT, never @(...): the accessor preserves arrays with a unary-comma
            # -NoEnumerate return, so wrapping nests the whole list as ONE element and the message
            # renders "1 command: System.Object[]". The same trap is documented at the evidence join
            # above; it caught this line too.
            $verificationLabels = Get-ReviewAuthorityProperty -Object $outcome -Name 'command_labels'
        }
        if (-not $ok) {
            $failedStep = [string]$step.name
            $failureReason = [string]$outcome.reason
            # Read defensively: most ports return {ok, reason} only, and a missing property must not
            # throw under StrictMode.
            $failureDiagnosis = [string](Get-ReviewAuthorityProperty -Object $outcome -Name 'diagnosis')
            $failureNextStep = [string](Get-ReviewAuthorityProperty -Object $outcome -Name 'next_step')
            break
        }
    }

    $landed = ($null -eq $failedStep)
    $message = if ($landed) {
        # Maintainer ruling 2026-08-10. The starter plan means a project is never left unable to verify,
        # but it can now be verifying ONLY governance while its own tests never run - and being told
        # "verification passed". That is a degradation the consumer cannot SEE, the same class as a
        # silent demotion.
        #
        # The answer is honest reporting, not shadow-detection: name what actually ran, here, in the one
        # sentence that tells a human the check happened. A project reading "1 command: Specrew
        # governance validation" can act on it; a count alone, in reviewer-facing text, tells them
        # nothing. Rendered only when the verification step supplied labels, so a port that returns the
        # ordinary {ok, reason} shape produces no dangling fragment.
        $labels = @(@($verificationLabels) | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
        $ran = if ($labels.Count -gt 0) {
            ' ({0} command{1}: {2})' -f $labels.Count, $(if ($labels.Count -eq 1) { '' } else { 's' }), ($labels -join ', ')
        }
        else { '' }
        # Round-11 finding (DRIFT-199-I001-118): the stop-here precondition DELIBERATELY accepts major
        # residuals when the pause record proves the human saw their count - so a completion sentence
        # naming only "minor findings" told a human who had just accepted two majors that nothing
        # above minor remained. The severity-neutral phrase is honest for both shapes; the accepted
        # counts themselves live in the pause record and the result, not in this scope.
        ('Review is signed off. Any remaining findings are listed, one by one, in the review sign-off, and the final check ran on your files exactly as they were{0}.' -f $ran)
    }
    else {
        $whatFailed = switch ($failedStep) {
            'verification' { 'the final check on your files did not pass' }
            'residual-acceptance' { 'the remaining findings could not be recorded as accepted' }
            default { 'sign-off could not be completed' }
        }
        # T007 / FR-013. This sentence tells the human to "fix what the message above names", so the
        # message has to NAME something. A sealed verification failure used to arrive here as a machine
        # token and a locked door, which named nothing they could act on. The derived diagnosis is
        # rendered only when a step supplied one - a section that is always present, most often empty,
        # teaches the reader to skip exactly where the useful part appears.
        $diagnosisSection = if ([string]::IsNullOrWhiteSpace($failureDiagnosis)) { '' }
        else { ([Environment]::NewLine * 2) + 'What the check reported:' + [Environment]::NewLine + $failureDiagnosis + ([Environment]::NewLine * 2) }
        ('Stopping here did not finish: {0} ({1}). Nothing was signed off, and your review findings are unchanged. ' -f $whatFailed, $failureReason) +
        $diagnosisSection +
        $(if ($failureNextStep) { 'What to do next: ' + $failureNextStep } else { 'What to do next: fix what the message above names, then choose "stop here" again - the whole landing runs as one step, so there is nothing else for you to reconcile by hand.' })
    }

    return [pscustomobject]@{
        landed      = $landed
        steps       = @($steps)
        failed_step = $failedStep
        reason      = $failureReason
        message     = $message
    }
}

function Get-ReviewCampaignStableToken {
    param([Parameter(Mandatory)][string]$Value, [ValidateRange(8, 32)][int]$Length = 16)
    $bytes = [Text.Encoding]::UTF8.GetBytes($Value)
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)).ToLowerInvariant().Substring(0, $Length)
}

function ConvertTo-ReviewCampaignSlug {
    param([Parameter(Mandatory)][string]$Value, [ValidateRange(8, 60)][int]$MaximumLength = 48)
    $slug = ($Value.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-')
    if ([string]::IsNullOrWhiteSpace($slug)) { $slug = 'review' }
    if ($slug.Length -le $MaximumLength) { return $slug }
    $hash = Get-ReviewCampaignStableToken -Value $Value -Length 12
    return ($slug.Substring(0, $MaximumLength - 13).TrimEnd('-') + '-' + $hash)
}

function Test-ReviewCampaignTargetRootWritable {
    param([Parameter(Mandatory)][string]$Path)
    $probePath = $null
    try {
        if (Test-Path -LiteralPath $Path -PathType Leaf) {
            return [pscustomobject]@{ ok = $false; reason = 'path-is-file' }
        }
        # Candidate roots are intentionally retained after both successful and failed file probes.
        # Deleting an empty-looking shared directory races another process populating it between
        # inspection and deletion; individual rt-* worktrees remain the cleanup unit.
        [IO.Directory]::CreateDirectory($Path) | Out-Null
        $probePath = Join-Path $Path ('.specrew-write-probe-' + [guid]::NewGuid().ToString('N'))
        $stream = [IO.File]::Open($probePath, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
        $stream.Dispose(); [IO.File]::Delete($probePath); $probePath = $null
        return [pscustomobject]@{ ok = $true; reason = 'writable' }
    }
    catch {
        if ($probePath -and [IO.File]::Exists($probePath)) { try { [IO.File]::Delete($probePath) } catch { $null = $_ } }
        return [pscustomobject]@{ ok = $false; reason = $_.Exception.GetType().Name }
    }
}

function Get-ReviewCampaignRepositoryToken {
    param([Parameter(Mandatory)][string]$GitRoot)
    $identity = [IO.Path]::GetFullPath($GitRoot)
    $comparison = Get-ContinuousCoReviewPathComparison -Path $identity -WhenUndetermined 'distinct'
    if ($comparison -eq [StringComparison]::OrdinalIgnoreCase) { $identity = $identity.ToUpperInvariant() }
    # Filesystem namespace only: immutable campaign/run identity remains full-length in authority
    # facts, while the workspace leaf is drawn from 96 independent random source bits (about 83
    # effective namespace bits after case-folding). Sixteen hex characters keep the repository
    # namespace bounded without becoming review authority.
    return Get-ReviewCampaignStableToken -Value $identity -Length 16
}

function Resolve-ReviewCampaignTargetExternalRoot {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$RepoRoot,
        [string]$RequestedRoot
    )
    $root = (Resolve-Path -LiteralPath $RepoRoot).Path
    $gitRootResult = Invoke-ReviewTargetGit -WorkingDirectory $root -Arguments @('rev-parse', '--show-toplevel')
    if ($gitRootResult.exit_code -ne 0) { throw ('review-campaign-target-root-repo-invalid:' + $gitRootResult.stderr) }
    # Feature 207 round 5 sweep (D): the top level as git wrote it - the raw output with only its final newline removed,
    # never trimmed. Trimmed, a repository folder whose name ends in a space (legal off Windows) was taken for its
    # sibling, and a target root inside the repository passed the containment check below.
    $gitRootText = [string]$gitRootResult.stdout_raw
    if ($gitRootText.EndsWith("`n")) { $gitRootText = $gitRootText.Substring(0, $gitRootText.Length - 1) }
    $gitRoot = [IO.Path]::GetFullPath($gitRootText)

    if (-not [string]::IsNullOrWhiteSpace($RequestedRoot)) {
        $requestedFull = [IO.Path]::GetFullPath($RequestedRoot, $root)
        if (Test-ReviewTargetPathUnderRoot -Path $requestedFull -Root $gitRoot) { throw 'review-campaign-target-root-inside-origin' }
        $probe = Test-ReviewCampaignTargetRootWritable -Path $requestedFull
        if (-not $probe.ok) { throw ('review-campaign-target-root-unusable:' + $probe.reason) }
        return $requestedFull
    }

    $repoToken = Get-ReviewCampaignRepositoryToken -GitRoot $gitRoot
    $candidates = [Collections.Generic.List[string]]::new()
    $parent = Split-Path -Parent $root
    if (-not [string]::IsNullOrWhiteSpace($parent)) { $candidates.Add((Join-Path $parent '.specrew-targets')) | Out-Null }
    if ([OperatingSystem]::IsWindows()) {
        # AppData\Local\Temp reproduced MAX_PATH failure on this repository. Keep the fallback
        # under the writable user home with a deliberately short leaf; --run-root remains the
        # escape hatch for unusually long homes or constrained layouts. The repo-token namespace
        # directory is intentionally retained (at most one per resolved repository identity):
        # deleting a shared empty-looking root races concurrent runs. Individual rt-* worktrees
        # are still removed by the target port.
        $userHome = [Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)
        if (-not [string]::IsNullOrWhiteSpace($userHome)) { $candidates.Add((Join-Path $userHome ".sr/$repoToken")) | Out-Null }
    }
    else {
        $candidates.Add((Join-Path ([IO.Path]::GetTempPath()) "specrew-review-targets/$repoToken")) | Out-Null
    }

    $failures = [Collections.Generic.List[string]]::new()
    # Volume-derived, never OS-family: this dedupes candidate external target roots. 'distinct' keeps
    # two case-distinct candidates apart when the volume cannot be determined, so a viable root is
    # never silently discarded as a duplicate of another.
    $comparer = Get-ContinuousCoReviewPathComparer -Path $gitRoot -WhenUndetermined 'distinct'
    $seen = [Collections.Generic.HashSet[string]]::new($comparer)
    foreach ($candidate in @($candidates)) {
        $full = [IO.Path]::GetFullPath($candidate)
        if (-not $seen.Add($full)) { continue }
        if (Test-ReviewTargetPathUnderRoot -Path $full -Root $gitRoot) {
            $failures.Add("inside-origin:$full") | Out-Null
            continue
        }
        $probe = Test-ReviewCampaignTargetRootWritable -Path $full
        if ($probe.ok) { return $full }
        $failures.Add("$($probe.reason):$full") | Out-Null
    }
    throw ('review-campaign-target-root-unavailable:' + ($failures -join ','))
}

function New-ReviewCampaignTargetPort {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$RepoRoot,
        [string]$RequestedRoot,
        [AllowEmptyCollection()][string[]]$ExcludedPathPatterns = @()
    )
    $targetRoot = Resolve-ReviewCampaignTargetExternalRoot -RepoRoot $RepoRoot -RequestedRoot $RequestedRoot
    return New-GitReviewTargetPort -OriginRepo ((Resolve-Path -LiteralPath $RepoRoot).Path) -ExternalRoot $targetRoot -ExcludedPathPatterns $ExcludedPathPatterns
}

function Resolve-ReviewCampaignPublicIdentity {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$RepoRoot,
        [string]$FeatureId,
        [string]$IterationNumber,
        [string]$RunId
    )
    $root = (Resolve-Path -LiteralPath $RepoRoot).Path
    $feature = $FeatureId
    if ([string]::IsNullOrWhiteSpace($feature)) {
        $featureRoot = $null
        if (Get-Command -Name 'Get-ContinuousCoReviewNavigatorFeatureRoot' -ErrorAction SilentlyContinue) {
            try { $featureRoot = Get-ContinuousCoReviewNavigatorFeatureRoot -RepoRoot $root } catch { $featureRoot = $null }
        }
        if (-not [string]::IsNullOrWhiteSpace([string]$featureRoot)) { $feature = Split-Path -Leaf $featureRoot }
    }
    if ([string]::IsNullOrWhiteSpace($feature)) {
        $branch = Invoke-ReviewTargetGit -WorkingDirectory $root -Arguments @('branch', '--show-current')
        if ($branch.exit_code -eq 0 -and -not [string]::IsNullOrWhiteSpace($branch.stdout) -and (Test-Path -LiteralPath (Join-Path $root "specs/$($branch.stdout)") -PathType Container)) {
            $feature = $branch.stdout
        }
    }
    # LIFECYCLE STATE IS ASKED BEFORE THE CALLER IS. Same class as the -IterationNumber trap: a value
    # the controller can resolve, required from the caller instead. Measured - Codex's first review
    # failed here even though the lifecycle context named the active feature, and recovered only by
    # reading SKILL.md and passing --project-path, --feature, --iteration and --design-context-ref by
    # hand.
    if ([string]::IsNullOrWhiteSpace($feature)) {
        foreach ($probe in @(
                @{ Path = '.specify/feature.json'; Read = { param($t) (($t | ConvertFrom-Json).feature) } },
                @{ Path = '.specrew/start-context.json'; Read = { param($t) (($t | ConvertFrom-Json).session_state.feature_ref) } }
            )) {
            $probePath = Join-Path $root $probe.Path
            if (-not (Test-Path -LiteralPath $probePath -PathType Leaf)) { continue }
            try {
                $candidate = [string](& $probe.Read (Get-Content -LiteralPath $probePath -Raw))
                if (-not [string]::IsNullOrWhiteSpace($candidate)) {
                    $candidate = Split-Path -Leaf $candidate.Trim()
                    if (Test-Path -LiteralPath (Join-Path $root "specs/$candidate") -PathType Container) { $feature = $candidate; break }
                }
            }
            catch { $null = $_ }
        }
    }
    if (-not (Test-ReviewCampaignFeatureIdentity -Value $feature)) {
        # A SILENT OR CRYPTIC REFUSAL INVITES THE WORST DIAGNOSIS. The bare token sent an agent to
        # conclude the feature did not exist and to propose bypassing the gate.
        throw ('Specrew could not work out which feature this review is for. It looked at the lifecycle ' +
            'state, the active feature record, and the branch name, and none of them named one. ' +
            'Tell it directly: specrew review --live --feature <feature-id>. The review budget approved with the implementation pays for the round.')
    }
    $featureDirectory = Join-Path $root "specs/$feature"
    if (-not (Test-Path -LiteralPath $featureDirectory -PathType Container)) { throw "review-campaign-feature-missing:$feature" }

    $iteration = $IterationNumber
    # Feature 207 E202: an iteration given as a bare number ("5", from `--iteration 5`) names the folder it means (005),
    # exactly as the session's iteration is read below. Anything that is not all digits is left alone and still refused.
    if (-not [string]::IsNullOrWhiteSpace($iteration) -and $iteration.Trim() -match '^\d+$') { $iteration = '{0:000}' -f [int]$iteration.Trim() }
    # Feature 207 E93 fix 2 (the reviewer session's ruling, 13 Dec): THE ITERATION A REVIEW COMMAND NAMES WITHOUT --iteration
    # IS THE SESSION'S. The highest iterations folder was taken, so an allowance reset approved on iteration 004 was filed under
    # iteration 005's campaign on a project that had already created the next folder. When the lifecycle session names this
    # feature, its iteration (when that folder exists) is the campaign's; the highest folder is the fallback for a project
    # with no session naming the feature.
    if ([string]::IsNullOrWhiteSpace($iteration)) {
        $sessionPath = Join-Path $root '.specrew/start-context.json'
        if (Test-Path -LiteralPath $sessionPath -PathType Leaf) {
            try {
                $sessionState = (Get-Content -LiteralPath $sessionPath -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 32 -ErrorAction Stop).session_state
                $sessionFeature = if ($null -ne $sessionState -and $sessionState.PSObject.Properties['feature_ref']) { [string]$sessionState.feature_ref } else { '' }
                $sessionIteration = if ($null -ne $sessionState -and $sessionState.PSObject.Properties['iteration_number']) { ([string]$sessionState.iteration_number).Trim() } else { '' }
                if ($sessionIteration -match '^\d+$') { $sessionIteration = '{0:000}' -f [int]$sessionIteration }
                if (-not [string]::IsNullOrWhiteSpace($sessionFeature) -and (Split-Path -Leaf $sessionFeature.Trim()) -ceq $feature -and
                    (Test-ReviewCampaignIterationIdentity -Value $sessionIteration) -and (Test-Path -LiteralPath (Join-Path $featureDirectory "iterations/$sessionIteration") -PathType Container)) {
                    $iteration = $sessionIteration
                }
            }
            catch { $null = $_ }
        }
    }
    if ([string]::IsNullOrWhiteSpace($iteration)) {
        $iterationsRoot = Join-Path $featureDirectory 'iterations'
        if (Test-Path -LiteralPath $iterationsRoot -PathType Container) {
            $iteration = @(Get-ChildItem -LiteralPath $iterationsRoot -Directory | Where-Object { $_.Name -match '^\d{3,}$' } | Sort-Object Name -Descending | Select-Object -First 1 -ExpandProperty Name)
        }
    }
    if ($iteration -is [array]) { $iteration = if ($iteration.Count -gt 0) { [string]$iteration[0] } else { '' } }
    if (-not (Test-ReviewCampaignIterationIdentity -Value $iteration)) { throw 'review-campaign-active-iteration-unresolved' }

    $featureSlug = ConvertTo-ReviewCampaignSlug -Value $feature -MaximumLength 44
    $campaignId = Get-ReviewCampaignIdForIteration -FeatureId $feature -IterationNumber ([string]$iteration)
    $lineageId = "lin-$featureSlug"
    if ([string]::IsNullOrWhiteSpace($RunId)) {
        # DRIFT-199-I001-007: the stamp separator must stay LOWERCASE-SAFE. Run ids become
        # filesystem path segments under the authority store, so the identifier rule's
        # lowercase-only, case-SENSITIVE match is a path-identity containment rule (the beta2
        # certify-round-3 class) and is never relaxed to accommodate a minter. The ISO-style
        # 'T' separator this format used to carry could not satisfy it, so every run without an
        # explicit --run-id died at identity resolution before a reviewer was invoked.
        $stamp = [DateTimeOffset]::UtcNow.ToString('yyyyMMdd-HHmmssfff')
        $RunId = "run-$stamp-" + [guid]::NewGuid().ToString('N').Substring(0, 8)
    }
    if (-not (Test-ReviewAuthorityIdentifier -Value $RunId -Kind run)) { throw "review-campaign-invalid-run-id:$RunId" }
    $reservationId = 'res-' + (Get-ReviewCampaignStableToken -Value "$campaignId/$RunId/reservation" -Length 20)
    return [pscustomobject][ordered]@{
        campaign_id = $campaignId; run_id = $RunId; reservation_id = $reservationId
        target_lineage = $lineageId; feature_id = $feature; iteration_number = [string]$iteration
    }
}

function New-ReviewUnavailableHarnessPort {
    param([string]$HarnessId = 'unavailable-harness', [string]$Reason = 'production-harness-unavailable')
    $preflight = { param($invocation) [pscustomobject]@{ ok = $false; reason = $Reason } }.GetNewClosure()
    $invoke = { param($invocation, $environment) throw $Reason }.GetNewClosure()
    return [pscustomobject]@{ id = $HarnessId; preflight = $preflight; invoke = $invoke }
}

function New-ReviewUnavailableRuntimePort {
    param([string]$Reason = 'production-runtime-unavailable')
    $preflight = { param($invocation) [pscustomobject]@{ ok = $false; reason = $Reason } }.GetNewClosure()
    $invoke = { param($harness, $invocation, $onStarted, $environment) throw $Reason }.GetNewClosure()
    $recover = { param($receipt) [pscustomobject]@{ termination_verified = $false; containment = 'unknown'; process_tree_live = $null; failure_reason = $Reason } }.GetNewClosure()
    return [pscustomobject]@{ id = 'unavailable-runtime'; platform = 'unknown'; containment = 'unknown'; preflight = $preflight; invoke = $invoke; recover = $recover }
}

function New-ReviewCampaignProductionPorts {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$RepoRoot,
        [string]$ReviewerHost,
        [string]$Model,
        [string]$TargetRoot,
        [AllowEmptyCollection()][string[]]$ExcludedPathPatterns = @(),
        [ValidateRange(1, 7200)][int]$TimeoutSeconds = 900
    )
    # The one target-root policy is reused by live execution and reconciliation. It prefers the
    # short sibling root proven by T060, falls back to a writable platform root when the parent is
    # unavailable, supports an explicit external override, and fails with a domain-named reason.
    $target = New-ReviewCampaignTargetPort -RepoRoot $RepoRoot -RequestedRoot $TargetRoot -ExcludedPathPatterns $ExcludedPathPatterns
    $harness = if (Get-Command -Name 'New-ReviewProductionHarnessPort' -ErrorAction SilentlyContinue) {
        New-ReviewProductionHarnessPort -HostName $ReviewerHost -Model $Model -TimeoutSeconds $TimeoutSeconds
    }
    else { New-ReviewUnavailableHarnessPort -HarnessId $(if ($ReviewerHost) { $ReviewerHost } else { 'unselected-harness' }) -Reason 'production-harness-catalog-not-installed' }
    $runtime = if (Get-Command -Name 'New-ReviewProductionRuntimePort' -ErrorAction SilentlyContinue) {
        New-ReviewProductionRuntimePort -TimeoutSeconds $TimeoutSeconds
    }
    else { New-ReviewUnavailableRuntimePort -Reason 'production-os-runtime-not-installed' }
    return [pscustomobject]@{
        target = $target; harness = $harness; runtime = $runtime; verification = New-ReviewProductionVerificationPort; clock = New-ReviewSystemClockPort
        prompt_path = (Join-Path $PSScriptRoot 'reviewer-candidate-prompt.md')
    }
}

function Invoke-ReviewCampaignCommand {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$RepoRoot,
        [string]$FeatureId,
        [string]$IterationNumber,
        [string]$RunId,
        [string]$ReviewerHost,
        [switch]$ReviewerHostExplicit,
        [string]$Model,
        [AllowEmptyCollection()][string[]]$DesignContextRefs = @(),
        [AllowEmptyCollection()][string[]]$ExcludedPathPatterns = @(),
        [string]$ReviewScope = 'Review the complete frozen target and return the versioned candidate JSON contract.',
        [ValidateRange(1, 7200)][int]$TimeoutSeconds = 900,
        [string]$AuthorityConfigPath,
        [string]$StoreRoot,
        [string]$StagingRoot,
        [string]$TargetRoot,
        [AllowNull()]$Ports,
        [scriptblock]$ProgressSink,
        # Feature 203 T008 (FR-009): what the engine needs to choose the reviewer: who wrote the code, the project's reviewer
        # catalog, and (tests) how to build the ports for the reviewer it chose.
        [AllowEmptyString()][string]$CodeWriterHost = '',
        [AllowEmptyString()][string]$ReviewerConfigPath = '',
        [scriptblock]$PortsFactory
    )
    $progressCollector = New-ReviewProgressCollector -ExternalSink $ProgressSink
    $authority = Get-ContinuousCoReviewAuthorityDecision -ConfigPath $AuthorityConfigPath
    if (-not $authority.campaign_authority_enabled) {
        return [pscustomobject]@{
            status = 'suppressed'; reason = ('campaign-authority-disabled:' + $authority.reason); invoked = $false; result = $null
            authority_mode = $authority.mode; diagnostics = Get-ReviewProgressDiagnostics -Events @($progressCollector.events)
        }
    }
    $root = (Resolve-Path -LiteralPath $RepoRoot).Path
    $identity = Resolve-ReviewCampaignPublicIdentity -RepoRoot $root -FeatureId $FeatureId -IterationNumber $IterationNumber -RunId $RunId
    # T034b: reject every invalid explicit ref before grant persistence, harness selection,
    # reservation, snapshot creation, or provider spend. Omitted refs use the same auto resolver
    # as legacy review and carry an explicit bounded partial-evidence degrade when none resolve.
    # W50: the RESOLVED feature, not the raw parameter - resolution in two places is how the walk's
    # invocation minted an approval and then crashed on the unresolved copy of the same value.
    $designContext = Resolve-ContinuousCoReviewDesignContextSelection -RepoRoot $root -DesignContextFiles $DesignContextRefs -FeatureId ([string]$identity.feature_id)
    if (-not $designContext.valid) {
        return [pscustomobject][ordered]@{
            status = 'not-started'; reason = [string]$designContext.reason; invoked = $false; result = $null
            campaign_id = $identity.campaign_id; run_id = $identity.run_id; target_lineage = $identity.target_lineage
            authority_mode = 'campaign'; design_context = 'unresolved'; resolved_design_context = @()
            unresolved_design_context = @($designContext.unresolved_refs)
            diagnostics = Get-ReviewProgressDiagnostics -Events @($progressCollector.events)
        }
    }
    try { $ReviewScope = Add-ContinuousCoReviewDesignContextToScope -ReviewScope $ReviewScope -Selection $designContext }
    catch {
        return [pscustomobject][ordered]@{
            status = 'not-started'; reason = [string]$_.Exception.Message; invoked = $false; result = $null
            campaign_id = $identity.campaign_id; run_id = $identity.run_id; target_lineage = $identity.target_lineage
            authority_mode = 'campaign'; design_context = [string]$designContext.classification
            resolved_design_context = @($designContext.resolved_refs); unresolved_design_context = @()
            diagnostics = Get-ReviewProgressDiagnostics -Events @($progressCollector.events)
        }
    }
    if ($ReviewerHostExplicit) {
        $hostDefinition = Get-ContinuousCoReviewProductionHarnessDefinition -HostName $ReviewerHost
        $hostCommandAvailable = $null -ne $hostDefinition -and
            -not [string]::IsNullOrWhiteSpace([string]$hostDefinition.command) -and
            $null -ne (Get-Command -Name ([string]$hostDefinition.command) -ErrorAction SilentlyContinue)
        if ($null -eq $hostDefinition -or -not $hostCommandAvailable) {
            # T014: SAY WHICH CONDITION FAILED. A host that is not catalogued and a host that is not installed are fixed
            # in different places. Feature 203 T008 (FR-010): there is no third, approval condition; the budget grant is
            # the launch authority, checked below.
            $failedCondition = if ($null -eq $hostDefinition) { 'not-cataloged' } else { 'not-installed' }
            $conditionSentence = switch ($failedCondition) {
                'not-cataloged' { "Specrew does not recognise the reviewer '$ReviewerHost'. Check the name, or list the reviewers this project can use with: specrew review --list-hosts" }
                default { "The reviewer '$ReviewerHost' is set up for this project, but its command is not on this machine. Install it, or choose one that is available with: specrew review --list-hosts" }
            }
            # The long-standing `requested-host-not-available:` prefix is kept: other tooling classifies on it.
            $reasonToken = "requested-host-not-available:{0}:{1}" -f $failedCondition, $ReviewerHost
            return [pscustomobject][ordered]@{
                status = 'not-started'
                reason = $reasonToken
                # The human sentence rides BESIDE the machine token, never inside it - the token is
                # classified and counted, the sentence is read.
                reason_detail = $conditionSentence
                host_condition = $failedCondition
                invoked = $false; result = $null; campaign_id = $identity.campaign_id; run_id = $identity.run_id
                target_lineage = $identity.target_lineage; authority_mode = 'campaign'
                design_context = [string]$designContext.classification
                resolved_design_context = @($designContext.resolved_refs); unresolved_design_context = @()
                resolved_timeout_seconds = $TimeoutSeconds
                diagnostics = Get-ReviewProgressDiagnostics -Events @($progressCollector.events)
            }
        }
    }
    if ([string]::IsNullOrWhiteSpace($StoreRoot)) { $StoreRoot = Join-Path $root '.specrew/review/authority' }
    if ([string]::IsNullOrWhiteSpace($StagingRoot)) {
        $repoToken = Get-ReviewCampaignStableToken -Value $root -Length 20
        $StagingRoot = Join-Path ([IO.Path]::GetTempPath()) "specrew-review-staging/$repoToken"
    }
    $StagingRoot = [IO.Path]::GetFullPath($StagingRoot)
    if (Test-ReviewTargetPathUnderRoot -Path $StagingRoot -Root $root) {
        throw "review-campaign-staging-root-inside-origin:$StagingRoot"
    }
    # Feature 203 T008 (FR-003, FR-008, FR-010; DRIFT-052): THE LAUNCH AUTHORITY. The campaign's budget grant, or the
    # floor its recorded before-implement verdict earns; there is no per-round approval. Resolved read-only before any
    # pause, grant, reservation or snapshot, so a refusal writes nothing and spends nothing.
    $launchAuthority = $null
    try {
        $launchAuthority = Resolve-ReviewCampaignLaunchAuthority -RepoRoot $root -StoreRoot $StoreRoot -CampaignId $identity.campaign_id `
            -FeatureId ([string]$identity.feature_id) -IterationNumber ([string]$identity.iteration_number)
    }
    catch {
        return New-ReviewCampaignAuthorityStoreRefusal -Identity $identity -StoreRoot $StoreRoot -DesignContext $designContext `
            -Diagnostics (Get-ReviewProgressDiagnostics -Events @($progressCollector.events)) -FailureReason $_.Exception.Message
    }
    if (-not [bool]$launchAuthority.ok) {
        return [pscustomobject][ordered]@{
            status = 'not-started'; reason = [string]$launchAuthority.reason; reason_detail = [string]$launchAuthority.detail
            invoked = $false; result = $null; campaign_id = $identity.campaign_id; run_id = $identity.run_id
            target_lineage = $identity.target_lineage; authority_mode = 'campaign'
            design_context = [string]$designContext.classification
            resolved_design_context = @($designContext.resolved_refs); unresolved_design_context = @()
            resolved_timeout_seconds = $TimeoutSeconds
            diagnostics = Get-ReviewProgressDiagnostics -Events @($progressCollector.events)
        }
    }
    # Feature 203 T008 step (iii) (FR-005, FR-006; DRIFT-052 item 5): THE LOOP'S OWN GATE, before any grant, reservation or
    # snapshot, so a refusal writes and spends nothing. It refuses for two reasons only. A stop that waits for the human's
    # typed line. And files unchanged since the last round that collected a review: after a fix-needed round that waits for
    # the crew's fix, and after a clean round it means the review has ended. Neither asks the human for a round (FR-006).
    $openStop = $null; $loopState = $null
    try {
        $openStop = Get-ReviewCampaignOpenStop -StoreRoot $StoreRoot -CampaignId $identity.campaign_id
        if ($null -eq $openStop) { $loopState = Get-ReviewCampaignLoopState -StoreRoot $StoreRoot -CampaignId $identity.campaign_id }
    }
    catch {
        return New-ReviewCampaignAuthorityStoreRefusal -Identity $identity -StoreRoot $StoreRoot -DesignContext $designContext `
            -Diagnostics (Get-ReviewProgressDiagnostics -Events @($progressCollector.events)) -FailureReason $_.Exception.Message
    }
    if ($null -ne $openStop) {
        return New-ReviewCampaignOpenStopRefusal -Identity $identity -StoreRoot $StoreRoot -DesignContext $designContext -Stop $openStop `
            -Diagnostics (Get-ReviewProgressDiagnostics -Events @($progressCollector.events))
    }
    # Fix 7 (maintainer classification 2026-11-09): a round that stops at (c) must be recorded as a stop. Recording it is
    # forgiving so a failed write cannot destroy the review the human paid for, which leaves a containment-violated round
    # with no stop on record - and that must not read as "no stop". The launch records the missing (c) stop now and shows
    # it; when that write fails too, it refuses and says what could not be saved. Nothing is launched or spent either way.
    if ([bool]$loopState.containment_violated -and -not [string]::IsNullOrWhiteSpace([string]$loopState.last_spent_run_id)) {
        $violatedRunId = [string]$loopState.last_spent_run_id
        $hasRecord = $false
        try { $hasRecord = @(Get-ReviewCampaignPauseRecords -StoreRoot $StoreRoot -CampaignId $identity.campaign_id | Where-Object { [string]$_.run_id -ceq $violatedRunId }).Count -gt 0 }
        catch { $hasRecord = $false }
        if (-not $hasRecord) {
            $recordedStop = $null; $writeFailure = ''
            try {
                $budgetNow = Get-ReviewCampaignRoundBudgetState -StoreRoot $StoreRoot -CampaignId $identity.campaign_id
                $missingDecision = Resolve-ReviewCampaignPauseDecision -Findings @() -RoundsUsed ([int]$budgetNow.rounds_used) -BudgetTotal ([Math]::Max(1, [int]$budgetNow.budget_total))
                $missingStop = New-ReviewCampaignPendingPauseFact -CampaignId $identity.campaign_id -RunId $violatedRunId -TargetDigest ([string]$loopState.last_spent_digest) `
                    -Decision $missingDecision -ObservedAt ([DateTimeOffset]::UtcNow.ToString('o')) -StopKind 'c-judgment' -StopReason 'containment-violated'
                $missingStop | Add-Member -NotePropertyName recommendation -NotePropertyValue 'The reviewer changed the frozen copy of your files it was reviewing, so its review cannot count as clean, whatever it found.' -Force
                $null = Write-ReviewCampaignPendingPauseFact -StoreRoot $StoreRoot -Fact $missingStop
                $recordedStop = Get-ReviewCampaignOpenStop -StoreRoot $StoreRoot -CampaignId $identity.campaign_id
            }
            catch { $writeFailure = $_.Exception.Message }
            if ($null -ne $recordedStop) {
                return New-ReviewCampaignOpenStopRefusal -Identity $identity -StoreRoot $StoreRoot -DesignContext $designContext -Stop $recordedStop `
                    -Diagnostics (Get-ReviewProgressDiagnostics -Events @($progressCollector.events))
            }
            return [pscustomobject][ordered]@{
                status = 'paused'; reason = 'pause-record-missing-for-completed-round'; reason_detail = $writeFailure
                invoked = $false; result = $null; campaign_id = $identity.campaign_id; run_id = $identity.run_id
                target_lineage = $identity.target_lineage; store_root = [IO.Path]::GetFullPath($StoreRoot); authority_mode = 'campaign'
                design_context = [string]$designContext.classification
                resolved_design_context = @($designContext.resolved_refs); unresolved_design_context = @()
                pause = $null; pause_decision = $null
                pause_surface = @(
                    'Specrew did not start another review round. The last round''s reviewer changed the frozen copy of your files it was reviewing, so that round is a review stop that needs your decision, and Specrew could not save the record of that stop.',
                    '',
                    ('What could not be saved: ' + $(if ([string]::IsNullOrWhiteSpace($writeFailure)) { 'the stop could not be read back after writing it' } else { $writeFailure })),
                    '',
                    'Nothing was launched, recorded or spent. Check that the folder .specrew/review/authority in this project can be written, then run the review again; the stop is shown to you then.'
                )
                continuation_authorized = $false; continuation_reason = 'pause-record-missing-for-completed-round'
                diagnostics = Get-ReviewProgressDiagnostics -Events @($progressCollector.events)
            }
        }
    }
    if ([bool]$loopState.stopped_here) {
        $uncovered = @($loopState.open_findings | ForEach-Object {
                $where = if ($null -eq $_.location) { '' } elseif ($_.location -is [string]) { (' at ' + $_.location) } else { '' }
                ('{0} ({1}) {2}{3}' -f [string]$_.finding_id, [string]$_.severity, [string]$_.title, $where)
            })
        $stoppedDetail = ('Specrew did not start another review round, because the human stopped the review here. {0} Nothing was launched, recorded or spent. To reopen the review, the human can type, as a normal chat message (a reply inside a question UI or picker is not captured): approved for allowance reset.' -f `
                $(if ($uncovered.Count -gt 0) { 'Still uncovered: ' + ($uncovered -join '; ') + '.' } else { 'Nothing is left open.' }))
        return [pscustomobject][ordered]@{
            status = 'not-started'; reason = 'review-stopped-here'; reason_detail = $stoppedDetail; open_findings = @($loopState.open_findings)
            invoked = $false; result = $null; campaign_id = $identity.campaign_id; run_id = $identity.run_id
            target_lineage = $identity.target_lineage; store_root = [IO.Path]::GetFullPath($StoreRoot); authority_mode = 'campaign'
            design_context = [string]$designContext.classification
            resolved_design_context = @($designContext.resolved_refs); unresolved_design_context = @()
            continuation_authorized = $false; continuation_reason = 'review-stopped-here'
            diagnostics = Get-ReviewProgressDiagnostics -Events @($progressCollector.events)
        }
    }
    # Round B finding 2: the same files are refused only when the last round established something to wait on - clean
    # coverage, or findings that need a change to the code. A degraded round with nothing open covered nothing, so the
    # same files can be reviewed again while the budget lasts.
    if (-not [string]::IsNullOrWhiteSpace([string]$loopState.last_spent_digest) -and -not [bool]$loopState.rerun_judged -and
        ([bool]$loopState.ended_clean -or @($loopState.open_findings).Count -gt 0)) {
        # Fail-open on an unreadable digest: the snapshot that follows refuses on its own, and the budget still bounds it.
        $currentState = $null
        try { $currentState = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $root } catch { $currentState = $null }
        # Feature 207 iteration 003 T017 (FR-088, FR-090): a fix of an earlier iteration that no round has answered is something new
        # to ask on the same files, and a sign-off or a closeout that waits for it names this round.
        $carriedFixWaits = $false
        try {
            $carriedFixWaits = @(Get-ReviewCampaignFindingsToCarry -RepoRoot $root -StoreRoot $StoreRoot -CampaignId $identity.campaign_id | Where-Object { [string]$_.kind -ceq 'fix' }).Count -gt 0 -or
            @(Get-ReviewCampaignFixesForRound -RepoRoot $root -StoreRoot $StoreRoot -CampaignId $identity.campaign_id | Where-Object { [string]$_.carried_from }).Count -gt 0
        }
        catch { $carriedFixWaits = $false }
        if (-not $carriedFixWaits -and $null -ne $currentState -and [bool]$currentState.ok -and [string]$currentState.tree_id -ceq [string]$loopState.last_spent_digest) {
            $unchangedDetail = if ([bool]$loopState.ended_clean) {
                'Specrew did not start another review round, because the review of these files has ended clean: the last round reviewed them as they are now and nothing is open. Nothing was launched, recorded or spent.'
            }
            else {
                ('Specrew did not start another review round, because the last round already reviewed these files as they are now and {0} still open. Fix {1} within the approved tasks; the next round runs once the files have changed. Nothing was launched, recorded or spent.' -f `
                        $(if (@($loopState.open_findings).Count -eq 1) { '1 finding is' } else { ('{0} findings are' -f @($loopState.open_findings).Count) }), $(if (@($loopState.open_findings).Count -eq 1) { 'it' } else { 'them' }))
            }
            return [pscustomobject][ordered]@{
                status = 'not-started'; reason = 'review-tree-unchanged'; reason_detail = $unchangedDetail
                ended_clean = [bool]$loopState.ended_clean; open_findings = @($loopState.open_findings)
                invoked = $false; result = $null; campaign_id = $identity.campaign_id; run_id = $identity.run_id
                target_lineage = $identity.target_lineage; store_root = [IO.Path]::GetFullPath($StoreRoot); authority_mode = 'campaign'
                design_context = [string]$designContext.classification
                resolved_design_context = @($designContext.resolved_refs); unresolved_design_context = @()
                continuation_authorized = $false; continuation_reason = 'review-tree-unchanged'
                diagnostics = Get-ReviewProgressDiagnostics -Events @($progressCollector.events)
            }
        }
    }
    # Feature 203 T008 (FR-004, FR-008, FR-010): THE BUDGET GATE, for every launch. A floor grant is recorded first when
    # the campaign has none (it cites the verdict resolved above); then the one counter decides, and the launch gets
    # a one-slot grant minted from the budget. No reviewer is invoked past budget_total.
    $launchBudget = $null
    try {
        if ($null -ne $launchAuthority.floor_verdict) {
            $floorGrant = New-ReviewCampaignFloorGrantFact -CampaignId $identity.campaign_id -Verdict $launchAuthority.floor_verdict `
                -ObservedAt ([DateTimeOffset]::UtcNow.ToString('o')) -RepoRoot $root
            try { $null = Add-ReviewCampaignBudgetGrantFact -StoreRoot $StoreRoot -Fact $floorGrant }
            catch {
                # A concurrent launch recorded the same floor first; its grant is the campaign's.
                if ($_.Exception.Message -notlike 'review-store-corruption:conflicting-immutable-fact:*') { throw }
            }
        }
        $launchBudget = Get-ReviewCampaignRoundBudgetState -StoreRoot $StoreRoot -CampaignId $identity.campaign_id -ExcludeRunId $identity.run_id -RepoRoot $root
    }
    catch {
        return New-ReviewCampaignAuthorityStoreRefusal -Identity $identity -StoreRoot $StoreRoot -DesignContext $designContext `
            -Diagnostics (Get-ReviewProgressDiagnostics -Events @($progressCollector.events)) -FailureReason $_.Exception.Message
    }
    # SPECREW-AUTHORITY-CONSUMER: review-round-budget
    if (-not [bool]$launchBudget.continuation_available) {
        return [pscustomobject][ordered]@{
            status = 'not-started'; reason = 'review-round-budget-exhausted'; reason_detail = (Format-ReviewCampaignBudgetSpentDetail -BudgetState $launchBudget)
            invoked = $false; result = $null; campaign_id = $identity.campaign_id; run_id = $identity.run_id
            target_lineage = $identity.target_lineage; store_root = [IO.Path]::GetFullPath($StoreRoot); authority_mode = 'campaign'
            design_context = [string]$designContext.classification
            resolved_design_context = @($designContext.resolved_refs); unresolved_design_context = @()
            rounds_used = [int]$launchBudget.rounds_used; budget_total = [int]$launchBudget.budget_total
            continuation_authorized = $false; continuation_reason = 'review-round-budget-exhausted'
            diagnostics = Get-ReviewProgressDiagnostics -Events @($progressCollector.events)
        }
    }
    # Feature 203 T008 (FR-009, FR-006(d)): THE ENGINE CHOOSES THE REVIEWER from the approved order. A --host is accepted
    # only when it names the engine's current choice; an exhausted order stops at (d), naming the next reviewer.
    $hostDecision = $null
    try {
        $hostDecision = Resolve-ReviewCampaignReviewerHost -RepoRoot $root -StoreRoot $StoreRoot -CampaignId $identity.campaign_id `
            -ReviewerConfigPath $ReviewerConfigPath -CodeWriterHost $CodeWriterHost -LaunchHost $ReviewerHost
    }
    catch {
        return New-ReviewCampaignAuthorityStoreRefusal -Identity $identity -StoreRoot $StoreRoot -DesignContext $designContext `
            -Diagnostics (Get-ReviewProgressDiagnostics -Events @($progressCollector.events)) -FailureReason $_.Exception.Message
    }
    $launchHost = $ReviewerHost
    if ([bool]$hostDecision.Enforced) {
        if ([bool]$hostDecision.Exhausted) {
            # Feature 203 T008 step (iii) (FR-006(d)): the exhausted order is stop (d), written once as a pause fact, so the
            # navigator stops on it and `allow reviewer <host>` closes it. The launch that found it reserves nothing.
            try {
                $exhaustedDigest = ''
                try { $exhaustedState = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $root; if ($null -ne $exhaustedState -and [bool]$exhaustedState.ok) { $exhaustedDigest = [string]$exhaustedState.tree_id } } catch { $exhaustedDigest = '' }
                if ([string]::IsNullOrWhiteSpace($exhaustedDigest)) { $exhaustedDigest = 'unresolved' }
                $exhaustedDecision = Resolve-ReviewCampaignPauseDecision -Findings @() -RoundsUsed ([int]$launchBudget.rounds_used) -BudgetTotal ([Math]::Max(1, [int]$launchBudget.budget_total))
                $stopFact = New-ReviewCampaignPendingPauseFact -CampaignId $identity.campaign_id -RunId $identity.run_id -TargetDigest $exhaustedDigest `
                    -Decision $exhaustedDecision -ObservedAt ([DateTimeOffset]::UtcNow.ToString('o')) -StopKind 'd-host-outside-order' `
                    -StopReason 'host-order-exhausted' -NextHost ([string]$hostDecision.NextHost)
                $stopFact | Add-Member -NotePropertyName recommendation -NotePropertyValue (Format-ReviewCampaignHostOrderExhaustedDetail -Decision $hostDecision) -Force
                $null = Write-ReviewCampaignPendingPauseFact -StoreRoot $StoreRoot -Fact $stopFact
            }
            catch {
                return New-ReviewCampaignAuthorityStoreRefusal -Identity $identity -StoreRoot $StoreRoot -DesignContext $designContext `
                    -Diagnostics (Get-ReviewProgressDiagnostics -Events @($progressCollector.events)) -FailureReason $_.Exception.Message
            }
            $refusal = New-ReviewCampaignOpenStopRefusal -Identity $identity -StoreRoot $StoreRoot -DesignContext $designContext -Stop $stopFact `
                -Diagnostics (Get-ReviewProgressDiagnostics -Events @($progressCollector.events))
            $refusal | Add-Member -NotePropertyName host_order -NotePropertyValue @($hostDecision.Order)
            return $refusal
        }
        if ($ReviewerHostExplicit -and -not [string]::IsNullOrWhiteSpace($ReviewerHost) -and $ReviewerHost.Trim().ToLowerInvariant() -cne [string]$hostDecision.Host) {
            return [pscustomobject][ordered]@{
                status = 'not-started'; reason = 'review-host-not-current'
                reason_detail = ('Specrew did not start the review on {0}, because the reviewer for this round is {1}, the current one in the approved order ({2}). Nothing was launched, recorded or spent. Run the review without --host, or with --host {1}.' -f $ReviewerHost.Trim().ToLowerInvariant(), [string]$hostDecision.Host, (@($hostDecision.Order) -join ', '))
                current_host = [string]$hostDecision.Host
                invoked = $false; result = $null; campaign_id = $identity.campaign_id; run_id = $identity.run_id
                target_lineage = $identity.target_lineage; authority_mode = 'campaign'
                design_context = [string]$designContext.classification
                resolved_design_context = @($designContext.resolved_refs); unresolved_design_context = @()
                diagnostics = Get-ReviewProgressDiagnostics -Events @($progressCollector.events)
            }
        }
        $launchHost = [string]$hostDecision.Host
    }
    try {
        $null = Add-ReviewCampaignLaunchGrant -StoreRoot $StoreRoot -CampaignId $identity.campaign_id -AuthorityRef ([string]$launchBudget.authority_ref) `
            -ObservedAt ([DateTimeOffset]::UtcNow.ToString('o')) -ReviewerHost $(if ([bool]$hostDecision.Enforced) { $launchHost } else { '' }) `
            -TurnIdentity ([string]$launchBudget.turn_identity)
    }
    catch {
        return New-ReviewCampaignAuthorityStoreRefusal -Identity $identity -StoreRoot $StoreRoot -DesignContext $designContext `
            -Diagnostics (Get-ReviewProgressDiagnostics -Events @($progressCollector.events)) -FailureReason $_.Exception.Message
    }
    # Maintainer ruling 2026-11-09: the reviewer is given the open findings by id, and only its explicit answer closes one.
    # Feature 207 iteration 003 T006 (FR-091): and the findings the human already decided, so it does not report them as new.
    # T017 (FR-090): and, once, what the earlier iterations' reviews left: fixes no round has seen first, and the human's decisions.
    try {
        Add-ReviewCampaignCarriedFindings -RepoRoot $root -StoreRoot $StoreRoot -CampaignId $identity.campaign_id
        $ReviewScope = Add-ReviewCampaignOpenFindingsToScope -ReviewScope $ReviewScope -OpenFindings @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $identity.campaign_id) `
            -Fixes @(Get-ReviewCampaignFixesForRound -RepoRoot $root -StoreRoot $StoreRoot -CampaignId $identity.campaign_id)
        $ReviewScope = Add-ReviewCampaignDecidedFindingsToScope -ReviewScope $ReviewScope -DecidedFindings @(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $identity.campaign_id -ClosedByTypedLine)
    }
    catch {
        return New-ReviewCampaignAuthorityStoreRefusal -Identity $identity -StoreRoot $StoreRoot -DesignContext $designContext `
            -Diagnostics (Get-ReviewProgressDiagnostics -Events @($progressCollector.events)) -FailureReason $_.Exception.Message
    }
    if ($null -eq $Ports -and $null -ne $PortsFactory) { $Ports = & $PortsFactory $launchHost }
    if ($null -eq $Ports) {
        $Ports = New-ReviewCampaignProductionPorts -RepoRoot $root -ReviewerHost $launchHost -Model $Model -TargetRoot $TargetRoot `
            -ExcludedPathPatterns $ExcludedPathPatterns -TimeoutSeconds $TimeoutSeconds
    }
    $run = Invoke-ReviewCampaignRun -StoreRoot $StoreRoot -StagingRoot $StagingRoot -CampaignId $identity.campaign_id -RunId $identity.run_id `
        -ReservationId $identity.reservation_id -TargetLineage $identity.target_lineage -TargetPort $Ports.target -HarnessPort $Ports.harness `
        -RuntimePort $Ports.runtime -VerificationPort $Ports.verification -ClockPort $Ports.clock -PromptPath ([string]$Ports.prompt_path) -TimeoutSeconds $TimeoutSeconds `
        -ReviewScope $ReviewScope -DesignContextEmpty:([bool]$designContext.design_context_empty) `
        -FeatureId $(if (-not [string]::IsNullOrWhiteSpace($FeatureId)) { $FeatureId } else { Split-Path -Leaf $root }) -RepoRoot $root `
        -ProgressSink $progressCollector.sink -AuthorityConfigPath $AuthorityConfigPath `
        -BudgetGrantId ([string]$launchBudget.budget_grant_id) -WindowResetId ([string]$launchBudget.reset_id) -TurnIdentity ([string]$launchBudget.turn_identity)
    # THIS PROJECTION IS WHERE TWO CAPABILITIES DIED, and both were fully built on either side of it.
    # Invoke-ReviewCampaignRun returns `pause` on a terminal round and slot_restored/_note on a
    # pre-invocation failure; specrew-review.ps1 already contains the code to render the restored-slot
    # note. The explicit field list in between silently dropped all three, so the decision surface never
    # reached a consumer and F4's disclosure was fixed everywhere except the one place it travels.
    # Same shape as the demoted-mark drop in the result ingestor: a closed field list that nobody
    # updated when a field was added upstream.
    return [pscustomobject][ordered]@{
        status = $run.status; reason = $run.reason; invoked = $run.invoked; result = $run.result
        result_path = $(if ($run.PSObject.Properties['result_path']) { $run.result_path } else { $null })
        report_path = $(if ($run.PSObject.Properties['report_path']) { $run.report_path } else { $null })
        campaign_id = $identity.campaign_id; run_id = $identity.run_id; target_lineage = $identity.target_lineage
        store_root = [IO.Path]::GetFullPath($StoreRoot); authority_mode = 'campaign'
        design_context = [string]$designContext.classification; resolved_design_context = @($designContext.resolved_refs)
        unresolved_design_context = @()
        pause = (Get-ReviewAuthorityProperty -Object $run -Name 'pause')
        slot_restored = [bool](Get-ReviewAuthorityProperty -Object $run -Name 'slot_restored')
        slot_restored_note = [string](Get-ReviewAuthorityProperty -Object $run -Name 'slot_restored_note')
        # Feature 207 E215: the plain-words note for a run closed because it outlived its duration bound.
        duration_bound_note = [string](Get-ReviewAuthorityProperty -Object $run -Name 'duration_bound_note')
        continuation_authorized = $true
        diagnostics = Get-ReviewProgressDiagnostics -Events @($progressCollector.events)
    }
}

function Add-ReviewCampaignHumanDisposition {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$StoreRoot,
        [Parameter(Mandatory)][string]$CampaignId,
        [Parameter(Mandatory)][string]$RunId,
        [Parameter(Mandatory)][ValidateSet('accept-current', 'require-correction')][string]$Decision,
        [Parameter(Mandatory)][string]$AuthorizedBy,
        [Parameter(Mandatory)][string]$AuthorizationRef,
        [Parameter(Mandatory)][string]$Rationale,
        # Feature 203 T012 (FR-041): the typed turn of the decision this disposition records.
        [AllowEmptyString()][string]$TurnIdentity = ''
    )
    $result = Get-ReviewRunAuthorityFact -StoreRoot $StoreRoot -CampaignId $CampaignId -RunId $RunId -Stage result
    if ($null -eq $result) { throw 'review-human-disposition-result-missing' }
    if ([string]$result.completion -cne 'complete' -or [string]$result.validation -cne 'valid' -or [string]$result.currentness -cne 'current') {
        throw 'review-human-disposition-requires-complete-current-valid-result'
    }
    # A CLEAN REVIEW MUST NOT BE HARDER TO CLOSE THAN A DIRTY ONE (2026-08-18 walk, W24).
    #
    # This guard exists so a human cannot "accept" a result that is not a real reviewed outcome. The
    # check above already enforces complete + valid + current, so the only verdict this line still
    # excluded was `pass` - the BEST outcome. The surface meanwhile RECOMMENDS closing on it
    # ("Nothing was found. Stopping here completes your sign-off"), so a consumer who followed the
    # engine's own advice on a clean round got `accept-requires-findings-result` and could not sign
    # off at all. Measured in the calculator walk and reproduced on this project's own campaign.
    #
    # `accept-current` was named for accepting outstanding findings, and nobody modelled having none.
    # Accepting a pass is strictly safer than accepting findings: there is nothing left outstanding.
    # W27 REVERSES W24, because W24 treated a symptom. W24 widened this to accept `pass` after a walk
    # showed a human unable to close a clean review. The real defect was upstream: the signoff gate
    # ALREADY releases the boundary on a complete, current, approvable `pass` with no disposition in the
    # path at all, so the human was being asked to answer a menu the machinery never consulted. The menu
    # is gone (W27); accepting a clean result is therefore unreachable through any surface, and allowing
    # it only kept a forgeable `authorized_by: human` record reachable by typing the flag.
    #
    # `accept-current` means "I accept these findings". With no findings there is nothing to accept and
    # nothing for the record to mean.
    if ($Decision -ceq 'accept-current' -and [string]$result.verdict -cne 'findings') { throw 'review-human-disposition-accept-requires-findings-to-accept' }
    if ([string]::IsNullOrWhiteSpace($AuthorizedBy) -or [string]::IsNullOrWhiteSpace($AuthorizationRef) -or [string]::IsNullOrWhiteSpace($Rationale)) {
        throw 'review-human-disposition-requires-explicit-human-evidence'
    }
    # W34-C: A RATIONALE MUST NOT CONTRADICT THE RESULT IT DISPOSES OF.
    #
    # The forged KeyContextAI disposition reads "Remaining findings accepted as follow-ups at the
    # review pause" against a run with ZERO findings. Nobody needs to establish who typed that to
    # know it is false: the record contradicts the result it cites, which is checkable at write time
    # and needs no judgement. W27 closed the surface that produced it; this closes the shape, so a
    # disposition that talks about findings a run never had is refused at the moment of creation
    # rather than found a day later in an immutable store with no supersede mechanism.
    # Split into named steps rather than one compound condition: the first spelling of this
    # guard was written through sed, which turned the regex's word-boundary escapes into literal
    # BACKSPACE bytes - so the pattern read (?i)[BS]findings?[BS], never matched, and the guard
    # sat in the file looking correct while doing nothing. A probe printing both operands as
    # true beside an `if` that did not fire is what exposed it.
    $disposedFindingCount = @($result.findings).Count
    # Word boundaries are back, written directly rather than through a text-mangling tool this time.
    # They stop a substring match only. They do NOT address the sharper case: a rationale reading
    # "no findings, accepting current state" contains the WORD findings and still trips this guard,
    # so an honest negation is refused against a zero-finding run.
    #
    # That is accepted, not overlooked. This is a backstop on a path W27 already removed - accepting
    # a clean result is unreachable through any surface - and its failure direction is closed: it can
    # refuse an honest rationale, never admit a false one. Detecting negation in prose would mean
    # putting a judgement heuristic where this whole slice has been removing them, and a brittle one:
    # "no findings" and "findings: none" and "nothing found" are the easy third of the space.
    #
    # IF THE DISPOSITION PATH EVER BECOMES LEGITIMATE FOR CLEAN RUNS AGAIN, this fires on honest
    # rationales and must be narrowed then. Pinned by a test so it is a known limit, not a discovery.
    $rationaleCitesFindings = [regex]::IsMatch([string]$Rationale, '\bfindings?\b', [Text.RegularExpressions.RegexOptions]::IgnoreCase)
    if ($disposedFindingCount -eq 0 -and $rationaleCitesFindings) {
        throw 'review-human-disposition-rationale-contradicts-result:cites-findings-against-a-zero-finding-run'
    }
    $token = Get-ReviewCampaignStableToken -Value "$CampaignId/$RunId/$($result.target_digest)/$Decision/$AuthorizationRef" -Length 20
    $fact = [pscustomobject][ordered]@{
        schema_version = '1.0'; fact_type = 'human-disposition'; disposition_id = "disposition-$token"
        campaign_id = $CampaignId; run_id = $RunId; target_digest = [string]$result.target_digest; decision = $Decision
        authority_kind = 'human'; authorized_by = $AuthorizedBy; authorization_ref = $AuthorizationRef; rationale = $Rationale
        observed_at = [DateTimeOffset]::UtcNow.ToString('o')
    }
    if (-not [string]::IsNullOrWhiteSpace($TurnIdentity)) { $fact | Add-Member -NotePropertyName turn_identity -NotePropertyValue $TurnIdentity.Trim() }
    $existing = @(Get-ReviewCampaignHumanDispositionFacts -StoreRoot $StoreRoot -CampaignId $CampaignId -RunId $RunId | Where-Object { [string]$_.disposition_id -ceq $fact.disposition_id })
    if ($existing.Count -gt 0) {
        return [pscustomobject]@{ fact = $existing[0]; created = $false; idempotent = $true; path = $null }
    }
    try { $write = Write-ReviewCampaignHumanDispositionFact -StoreRoot $StoreRoot -Fact $fact }
    catch {
        if ($_.Exception.Message -notlike 'review-store-corruption:conflicting-immutable-fact:*') { throw }
        $existing = @(Get-ReviewCampaignHumanDispositionFacts -StoreRoot $StoreRoot -CampaignId $CampaignId -RunId $RunId | Where-Object { [string]$_.disposition_id -ceq $fact.disposition_id })
        if ($existing.Count -ne 1) { throw }
        return [pscustomobject]@{ fact = $existing[0]; created = $false; idempotent = $true; path = $null }
    }
    return [pscustomobject]@{ fact = $fact; created = $write.created; idempotent = $write.idempotent; path = $write.path }
}

function Invoke-ReviewCampaignRun {
    [CmdletBinding()]
    param(
        # Feature 203 T012 (FR-024): the window the reservation is spent in (the budget grant, and the reset that opened the
        # window when one did) and the typed turn that opened it, named on the reservation itself.
        [AllowEmptyString()][string]$BudgetGrantId = '',
        [AllowEmptyString()][string]$WindowResetId = '',
        [AllowEmptyString()][string]$TurnIdentity = '',
        [Parameter(Mandatory)][string]$StoreRoot,
        [Parameter(Mandatory)][string]$StagingRoot,
        [Parameter(Mandatory)][string]$CampaignId,
        [Parameter(Mandatory)][string]$RunId,
        [Parameter(Mandatory)][string]$ReservationId,
        [Parameter(Mandatory)][string]$TargetLineage,
        [Parameter(Mandatory)]$TargetPort,
        [Parameter(Mandatory)]$HarnessPort,
        [Parameter(Mandatory)]$RuntimePort,
        [Parameter(Mandatory)]$VerificationPort,
        [Parameter(Mandatory)]$ClockPort,
        [Parameter(Mandatory)][string]$PromptPath,
        # ROOT CAUSE OF DRIFT-199-I002-018. The terminal pause call below referenced `$FeatureId` and
        # `$RepoRoot`, and this function declared NEITHER - line 2097 was the only mention of `$FeatureId`
        # in the whole function body. Under `Set-StrictMode -Version Latest` the pause call therefore threw
        # on argument binding EVERY TIME, the bare catch swallowed it, and the campaign was left with a
        # published result and no pause. The pattern was copied from the caller's own working call site,
        # where both variables exist; the copy landed where they do not. The values are passed in now
        # rather than derived, because the caller has both and a derivation would be a second guess at
        # something already known.
        [string]$FeatureId,
        [string]$RepoRoot = '',
        [string]$ReviewScope = 'Review the complete frozen target and return the versioned candidate JSON contract.',
        [switch]$DesignContextEmpty,
        [ValidateScript({
            $limits = Get-ReviewAuthorityTimingLimits
            if ($_ -lt 1 -or $_ -gt [int]$limits.max_invocation_timeout_seconds) {
                throw "TimeoutSeconds must be between 1 and $($limits.max_invocation_timeout_seconds)."
            }
            return $true
        })][int]$TimeoutSeconds = 900,
        [scriptblock]$ProgressSink,
        [string]$AuthorityConfigPath
    )
    $authority = Get-ContinuousCoReviewAuthorityDecision -ConfigPath $AuthorityConfigPath
    if (-not $authority.campaign_authority_enabled) { return [pscustomobject]@{ status = 'suppressed'; reason = ('campaign-authority-disabled:' + $authority.reason); invoked = $false; result = $null } }
    $attemptStartedAt = Read-ReviewClockUtc -ClockPort $ClockPort
    $attemptMono = Read-ReviewClockMonotonic -ClockPort $ClockPort
    $progressWatch = [Diagnostics.Stopwatch]::StartNew()
    Write-ReviewOrchestrationProgress -Sink $ProgressSink -ClockPort $ClockPort -CampaignId $CampaignId -RunId $RunId -Stage 'requested' -Message 'run requested' -ElapsedMilliseconds 0 -TimeoutSeconds $TimeoutSeconds

    $placeholderDigest = 'pending-target'
    Write-ReviewRunAuthorityFact -StoreRoot $StoreRoot -CampaignId $CampaignId -RunId $RunId -Stage requested -Fact (New-ReviewRunStateFact -CampaignId $CampaignId -RunId $RunId -TargetDigest $placeholderDigest -HarnessId ([string]$HarnessPort.id) -State requested) | Out-Null
    $reservationResult = Request-ReviewCampaignReservationFact -StoreRoot $StoreRoot -CampaignId $CampaignId -RunId $RunId -ReservationId $ReservationId -ObservedAt (Read-ReviewClockUtc -ClockPort $ClockPort) `
        -BudgetGrantId $BudgetGrantId -ResetId $WindowResetId -TurnIdentity $TurnIdentity
    if (-not $reservationResult.acquired) {
        Write-ReviewOrchestrationProgress -Sink $ProgressSink -ClockPort $ClockPort -CampaignId $CampaignId -RunId $RunId -Stage failed -Message ([string]$reservationResult.reason) -ProcessTreeLive $false -ElapsedMilliseconds $progressWatch.ElapsedMilliseconds -TimeoutSeconds $TimeoutSeconds
        return [pscustomobject]@{ status = 'not-started'; reason = $reservationResult.reason; invoked = $false; result = $null }
    }
    $reservation = $reservationResult.fact
    Write-ReviewRunAuthorityFact -StoreRoot $StoreRoot -CampaignId $CampaignId -RunId $RunId -Stage reserved -Fact (New-ReviewRunStateFact -CampaignId $CampaignId -RunId $RunId -TargetDigest $placeholderDigest -HarnessId ([string]$HarnessPort.id) -State reserved) | Out-Null

    $snapshot = $null; $disposeSnapshot = $true; $targetProtection = $null
    try {
        try {
            $snapshot = & $TargetPort.prepare $RunId
            $targetDigest = [string]$snapshot.target_digest
            $paths = Initialize-ReviewRunStaging -StagingRoot $StagingRoot -CampaignId $CampaignId -RunId $RunId
            $verification = & $VerificationPort.execute $snapshot $paths
            if (-not [bool]$verification.ok) {
                $reason = [string]$verification.reason
                $endedAt = Read-ReviewClockUtc -ClockPort $ClockPort; $duration = (Read-ReviewClockMonotonic -ClockPort $ClockPort) - $attemptMono
                $failed = Complete-ReviewPreInvocationFailure -StoreRoot $StoreRoot -StagingRoot $StagingRoot -CampaignId $CampaignId -RunId $RunId -TargetDigest $targetDigest -HarnessId ([string]$HarnessPort.id) -Reservation $reservation -Spends @() -Reason $reason -ObservedAt $endedAt -StartedAt $attemptStartedAt -DurationMs $duration -RuntimeOutcome preflight-failed
                Write-ReviewOrchestrationProgress -Sink $ProgressSink -ClockPort $ClockPort -CampaignId $CampaignId -RunId $RunId -Stage failed -Message $reason -ProcessTreeLive $false -ElapsedMilliseconds $progressWatch.ElapsedMilliseconds -TimeoutSeconds $TimeoutSeconds
                # slot_restored/_note are carried, not dropped. A result narrowed at a boundary is where
                # an explanation dies - the verification diagnosis was lost at exactly this shape, and
                # `reason` is deliberately untouched so the exact-equality fixtures still hold.
                return [pscustomobject]@{ status = 'failed'; reason = $reason; invoked = $false; result = $failed.result; result_path = $failed.result_path; report_path = $failed.report_path; slot_restored = [bool](Get-ReviewAuthorityProperty -Object $failed -Name 'slot_restored'); slot_restored_note = [string](Get-ReviewAuthorityProperty -Object $failed -Name 'slot_restored_note') }
            }
            $effectiveReviewScope = $ReviewScope + [string]$verification.review_scope_suffix
            $deadline = ([DateTimeOffset]::Parse((Read-ReviewClockUtc -ClockPort $ClockPort))).AddSeconds($TimeoutSeconds).ToString('o')
            $invocation = [pscustomobject][ordered]@{
                schema_version = '1.0'; campaign_id = $CampaignId; run_id = $RunId; target_digest = $targetDigest
                snapshot_path = [string]$snapshot.snapshot_path; review_scope = $effectiveReviewScope; prompt_path = [IO.Path]::GetFullPath($PromptPath)
                candidate_result_path = $paths.candidate_result_path; candidate_report_path = $paths.candidate_report_path; deadline = $deadline
            }
            $contract = Test-ReviewAuthorityContractObject -ContractName ReviewInvocation -InputObject $invocation -ExpectedCampaignId $CampaignId -ExpectedRunId $RunId -ExpectedTargetDigest $targetDigest
            $targetReady = -not [string]::IsNullOrWhiteSpace($targetDigest) -and [IO.Directory]::Exists([string]$snapshot.snapshot_path) -and [IO.File]::Exists([string]$invocation.prompt_path)
            $protection = if ($TargetPort.PSObject.Properties['protect']) {
                & $TargetPort.protect $snapshot ([string]$invocation.candidate_result_path)
            }
            elseif ([string]$TargetPort.kind -ceq 'fixture') { [pscustomobject]@{ ok = $true; reason = 'fixture-read-only'; lease = $null } }
            else { [pscustomobject]@{ ok = $false; reason = 'review-target-protection-port-missing'; lease = $null } }
            if ([bool]$protection.ok) { $targetProtection = $protection.lease }
            # Protection is a prerequisite, not merely another collected boolean. Do not let a
            # host adapter inspect or bootstrap inside an unprotected governed target.
            $harnessReady = if ([bool]$protection.ok) { & $HarnessPort.preflight $invocation } else { [pscustomobject]@{ ok = $false; reason = 'blocked-by-target-protection' } }
            $runtimeReady = if ([bool]$protection.ok) { & $RuntimePort.preflight $invocation } else { [pscustomobject]@{ ok = $false; reason = 'blocked-by-target-protection' } }
            $preflight = @{ target = $targetReady; target_protection = [bool]$protection.ok; store = $true; contract = [bool]$contract.valid; containment = $targetReady; verification = [bool]$verification.ok; harness = [bool]$harnessReady.ok; runtime = [bool]$runtimeReady.ok }
            if (@($preflight.Values | Where-Object { -not [bool]$_ }).Count -gt 0) {
                $reason = 'preflight-failed:' + (@($preflight.Keys | Where-Object { -not [bool]$preflight[$_] } | Sort-Object) -join ',')
                if (-not [bool]$protection.ok) { $reason += ':' + [string]$protection.reason }
                $endedAt = Read-ReviewClockUtc -ClockPort $ClockPort; $duration = (Read-ReviewClockMonotonic -ClockPort $ClockPort) - $attemptMono
                $failed = Complete-ReviewPreInvocationFailure -StoreRoot $StoreRoot -StagingRoot $StagingRoot -CampaignId $CampaignId -RunId $RunId -TargetDigest $targetDigest -HarnessId ([string]$HarnessPort.id) -Reservation $reservation -Spends @() -Reason $reason -ObservedAt $endedAt -StartedAt $attemptStartedAt -DurationMs $duration -RuntimeOutcome preflight-failed
                Write-ReviewOrchestrationProgress -Sink $ProgressSink -ClockPort $ClockPort -CampaignId $CampaignId -RunId $RunId -Stage failed -Message $reason -ProcessTreeLive $false -ElapsedMilliseconds $progressWatch.ElapsedMilliseconds -TimeoutSeconds $TimeoutSeconds
                # slot_restored/_note are carried, not dropped. A result narrowed at a boundary is where
                # an explanation dies - the verification diagnosis was lost at exactly this shape, and
                # `reason` is deliberately untouched so the exact-equality fixtures still hold.
                return [pscustomobject]@{ status = 'failed'; reason = $reason; invoked = $false; result = $failed.result; result_path = $failed.result_path; report_path = $failed.report_path; slot_restored = [bool](Get-ReviewAuthorityProperty -Object $failed -Name 'slot_restored'); slot_restored_note = [string](Get-ReviewAuthorityProperty -Object $failed -Name 'slot_restored_note') }
            }
        }
        catch {
            $reason = 'preflight-failed:' + $_.Exception.Message
            $endedAt = Read-ReviewClockUtc -ClockPort $ClockPort; $duration = (Read-ReviewClockMonotonic -ClockPort $ClockPort) - $attemptMono
            $failed = Complete-ReviewPreInvocationFailure -StoreRoot $StoreRoot -StagingRoot $StagingRoot -CampaignId $CampaignId -RunId $RunId -TargetDigest $placeholderDigest -HarnessId ([string]$HarnessPort.id) -Reservation $reservation -Spends @() -Reason $reason -ObservedAt $endedAt -StartedAt $attemptStartedAt -DurationMs $duration -RuntimeOutcome preflight-failed
            Write-ReviewOrchestrationProgress -Sink $ProgressSink -ClockPort $ClockPort -CampaignId $CampaignId -RunId $RunId -Stage failed -Message $reason -ProcessTreeLive $false -ElapsedMilliseconds $progressWatch.ElapsedMilliseconds -TimeoutSeconds $TimeoutSeconds
            # Carried here too. These returns are indented differently from their siblings, which is
            # exactly why a bulk edit missed them and the source guard caught it.
            return [pscustomobject]@{ status = 'failed'; reason = $reason; invoked = $false; result = $failed.result; result_path = $failed.result_path; report_path = $failed.report_path; slot_restored = [bool](Get-ReviewAuthorityProperty -Object $failed -Name 'slot_restored'); slot_restored_note = [string](Get-ReviewAuthorityProperty -Object $failed -Name 'slot_restored_note') }
        }

        Write-ReviewRunAuthorityFact -StoreRoot $StoreRoot -CampaignId $CampaignId -RunId $RunId -Stage preflighted -Fact (New-ReviewRunStateFact -CampaignId $CampaignId -RunId $RunId -TargetDigest $targetDigest -HarnessId ([string]$HarnessPort.id) -State preflighted) | Out-Null
        try {
            $contractVersion = if ($HarnessPort.PSObject.Properties['contract_version']) { [string]$HarnessPort.contract_version } else { '1.0' }
            $priorResults = @(Get-ReviewAuthorityCampaignRunResults -StoreRoot $StoreRoot -CampaignId $CampaignId)
            $duplicate = Test-ReviewCampaignDuplicateCombination -TargetDigest $targetDigest -HarnessId ([string]$HarnessPort.id) -ContractVersion $contractVersion -Runs $priorResults
            if ($duplicate.duplicate) {
                $priorIds = (@($duplicate.prior_run_ids | Select-Object -First 10) -join ',')
                Write-ReviewOrchestrationProgress -Sink $ProgressSink -ClockPort $ClockPort -CampaignId $CampaignId -RunId $RunId -Stage duplicate-warning -Message ("same target/harness/contract previously reviewed by: $priorIds") -ElapsedMilliseconds $progressWatch.ElapsedMilliseconds -TimeoutSeconds $TimeoutSeconds
            }
        }
        catch {
            # Duplicate detection is advisory and cannot block or authorize a run.
            $null = $_
        }
        $claim = Request-ReviewAuthorityClaim -StoreRoot $StoreRoot -CampaignId $CampaignId -RunId $RunId -TargetLineage $TargetLineage -ObservedAt (Read-ReviewClockUtc -ClockPort $ClockPort)
        if (-not $claim.acquired) {
            $endedAt = Read-ReviewClockUtc -ClockPort $ClockPort; $duration = (Read-ReviewClockMonotonic -ClockPort $ClockPort) - $attemptMono
            $failed = Complete-ReviewPreInvocationFailure -StoreRoot $StoreRoot -StagingRoot $StagingRoot -CampaignId $CampaignId -RunId $RunId -TargetDigest $targetDigest -HarnessId ([string]$HarnessPort.id) -Reservation $reservation -Spends @() -Reason ('claim-not-acquired:' + $claim.reason) -ObservedAt $endedAt -StartedAt $attemptStartedAt -DurationMs $duration -RuntimeOutcome claim-contended -Containment unknown
            Write-ReviewOrchestrationProgress -Sink $ProgressSink -ClockPort $ClockPort -CampaignId $CampaignId -RunId $RunId -Stage failed -Message ('claim-not-acquired:' + $claim.reason) -ProcessTreeLive $false -ElapsedMilliseconds $progressWatch.ElapsedMilliseconds -TimeoutSeconds $TimeoutSeconds
            # A contended claim is a PRE-INVOCATION failure like the others: -Spends @() above means the
            # release permits, so the slot comes back and the human owes nothing. Its status reads
            # 'not-started' rather than 'failed', which is exactly why the first source guard - keyed on
            # the status literal - could not see this line.
            return [pscustomobject]@{ status = 'not-started'; reason = ('claim-not-acquired:' + $claim.reason); invoked = $false; result = $failed.result; result_path = $failed.result_path; report_path = $failed.report_path; slot_restored = [bool](Get-ReviewAuthorityProperty -Object $failed -Name 'slot_restored'); slot_restored_note = [string](Get-ReviewAuthorityProperty -Object $failed -Name 'slot_restored_note') }
        }
        # Iteration review round B finding 1 (FR-004, FR-010): THE BUDGET IS DECIDED UNDER THE CLAIM. The command's budget check
        # runs before this launch holds anything, so two launches can both pass it; a launch delayed while the other spends
        # the last round then mints a launch grant of its own and reaches this point. The invocation claim is the one thing
        # launches of a campaign cannot hold together, and a round's result is published before its claim is released, so
        # the rounds counted here, holding the claim, are every round that will be spent before this one. A launch whose
        # round is no longer in the budget is released here, before any reviewer runs: nothing is spent.
        if (-not [string]::IsNullOrWhiteSpace($BudgetGrantId)) {
            $budgetAtClaim = $null; $budgetReadFailure = ''
            try { $budgetAtClaim = Get-ReviewCampaignRoundBudgetState -StoreRoot $StoreRoot -CampaignId $CampaignId -ExcludeRunId $RunId } catch { $budgetReadFailure = $_.Exception.Message }
            if ($null -eq $budgetAtClaim -or [int]$budgetAtClaim.rounds_used -ge [int]$budgetAtClaim.budget_total) {
                $reason = if ($null -eq $budgetAtClaim) { 'review-round-budget-unreadable-at-claim:' + $budgetReadFailure } else { 'review-round-budget-exhausted-at-claim' }
                $endedAt = Read-ReviewClockUtc -ClockPort $ClockPort; $duration = (Read-ReviewClockMonotonic -ClockPort $ClockPort) - $attemptMono
                $failed = Complete-ReviewPreInvocationFailure -StoreRoot $StoreRoot -StagingRoot $StagingRoot -CampaignId $CampaignId -RunId $RunId -TargetDigest $targetDigest -HarnessId ([string]$HarnessPort.id) -Reservation $reservation -Spends @() -Reason $reason -ObservedAt $endedAt -StartedAt $attemptStartedAt -DurationMs $duration -RuntimeOutcome preflight-failed -Containment unknown
                Complete-ReviewAuthorityClaim -StoreRoot $StoreRoot -CampaignId $CampaignId -RunId $RunId -TargetLineage $TargetLineage -Disposition released -ObservedAt $endedAt | Out-Null
                Write-ReviewOrchestrationProgress -Sink $ProgressSink -ClockPort $ClockPort -CampaignId $CampaignId -RunId $RunId -Stage failed -Message $reason -ProcessTreeLive $false -ElapsedMilliseconds $progressWatch.ElapsedMilliseconds -TimeoutSeconds $TimeoutSeconds
                $detail = if ($null -eq $budgetAtClaim) { 'Specrew did not start the review, because it could not read how much of the review budget is left. Nothing was launched or spent.' }
                else { ('Specrew did not start the review, because another review used the last round of the budget ({0} of {1}) while this one was starting. Nothing was launched or spent.' -f [int]$budgetAtClaim.rounds_used, [int]$budgetAtClaim.budget_total) }
                return [pscustomobject]@{ status = 'not-started'; reason = $reason; reason_detail = $detail; invoked = $false; result = $failed.result; result_path = $failed.result_path; report_path = $failed.report_path; slot_restored = [bool](Get-ReviewAuthorityProperty -Object $failed -Name 'slot_restored'); slot_restored_note = [string](Get-ReviewAuthorityProperty -Object $failed -Name 'slot_restored_note') }
            }
        }
        Write-ReviewRunAuthorityFact -StoreRoot $StoreRoot -CampaignId $CampaignId -RunId $RunId -Stage claimed -Fact (New-ReviewRunStateFact -CampaignId $CampaignId -RunId $RunId -TargetDigest $targetDigest -HarnessId ([string]$HarnessPort.id) -State claimed) | Out-Null
        Write-ReviewOrchestrationProgress -Sink $ProgressSink -ClockPort $ClockPort -CampaignId $CampaignId -RunId $RunId -Stage 'preflighted' -Message 'target, verification, store, contract, containment, harness, and runtime preflight passed' -ElapsedMilliseconds $progressWatch.ElapsedMilliseconds -TimeoutSeconds $TimeoutSeconds

        $readClockCommand = Get-Command -Name 'Read-ReviewClockUtc' -CommandType Function
        $getFactsCommand = Get-Command -Name 'Get-ReviewAuthorityCampaignFacts' -CommandType Function
        $resolveSpendCommand = Get-Command -Name 'Resolve-ReviewCampaignSpendDecision' -CommandType Function
        $writeSpendCommand = Get-Command -Name 'Write-ReviewCampaignSpendFact' -CommandType Function
        $writeRunCommand = Get-Command -Name 'Write-ReviewRunAuthorityFact' -CommandType Function
        $newRunFactCommand = Get-Command -Name 'New-ReviewRunStateFact' -CommandType Function
        $newRecoveryFactCommand = Get-Command -Name 'New-ReviewRunRecoveryFact' -CommandType Function
        $writeRecoveryFactCommand = Get-Command -Name 'Write-ReviewRunRecoveryFact' -CommandType Function
        $writeProgressCommand = Get-Command -Name 'Write-ReviewOrchestrationProgress' -CommandType Function
        $readMonotonicCommand = Get-Command -Name 'Read-ReviewClockMonotonic' -CommandType Function
        # Feature 207 E192: the invocation's own monotonic start. The recovery fact and the stored result both measure from
        # it, the same instant their started_at names, so a long preflight never counts against the invocation's ceiling.
        # A reference holder, because the closure below cannot assign to this scope.
        $invocationClock = [pscustomobject]@{ monotonic_ms = $null }
        $onStarted = {
            param($runtimeReceipt)
            $startedAt = & $readClockCommand -ClockPort $ClockPort
            $invocationClock.monotonic_ms = [long](& $readMonotonicCommand -ClockPort $ClockPort)
            $recoveryFact = & $newRecoveryFactCommand -CampaignId $CampaignId -RunId $RunId -TargetDigest $targetDigest -HarnessId ([string]$HarnessPort.id) `
                -TargetLineage $TargetLineage -RuntimeReceipt $runtimeReceipt -Snapshot $snapshot -StagingRoot $StagingRoot `
                -InvocationStartedAt $startedAt -InvocationStartedMonotonicMs $invocationClock.monotonic_ms
            & $writeRecoveryFactCommand -StoreRoot $StoreRoot -Fact $recoveryFact | Out-Null
            $existingSpends = @(& $getFactsCommand -StoreRoot $StoreRoot -CampaignId $CampaignId -Kind spend)
            $existingReleases = @(& $getFactsCommand -StoreRoot $StoreRoot -CampaignId $CampaignId -Kind releases)
            $spendDecision = & $resolveSpendCommand -Reservation $reservation -InvocationStartedAt $startedAt -Preflight $preflight -Spends $existingSpends -Releases $existingReleases
            if (-not $spendDecision.permitted) { throw ('review-invocation-spend-refused:' + $spendDecision.reason) }
            & $writeSpendCommand -StoreRoot $StoreRoot -Fact $spendDecision.fact | Out-Null
            & $writeRunCommand -StoreRoot $StoreRoot -CampaignId $CampaignId -RunId $RunId -Stage invoked -Fact (& $newRunFactCommand -CampaignId $CampaignId -RunId $RunId -TargetDigest $targetDigest -HarnessId ([string]$HarnessPort.id) -State invoked) | Out-Null
            & $writeProgressCommand -Sink $ProgressSink -ClockPort $ClockPort -CampaignId $CampaignId -RunId $RunId -Stage running -Message 'reviewer invoked under verified containment' -ProcessTreeLive $true -OutputActivity $false -ElapsedMilliseconds $progressWatch.ElapsedMilliseconds -TimeoutSeconds $TimeoutSeconds
        }.GetNewClosure()

        $runtimeProgress = {
            param($sample)
            $treeLive = if ($null -ne $sample -and $sample.PSObject.Properties['process_tree_live']) { $sample.process_tree_live } else { $true }
            $activity = if ($null -ne $sample -and $sample.PSObject.Properties['output_activity']) { $sample.output_activity } else { $null }
            & $writeProgressCommand -Sink $ProgressSink -ClockPort $ClockPort -CampaignId $CampaignId -RunId $RunId -Stage running -Message 'reviewer heartbeat; activity is not semantic progress' -ProcessTreeLive $treeLive -OutputActivity $activity -ElapsedMilliseconds $progressWatch.ElapsedMilliseconds -TimeoutSeconds $TimeoutSeconds
        }.GetNewClosure()

        try { $runtimeResult = & $RuntimePort.invoke $HarnessPort $invocation $onStarted $snapshot.suppression_environment $runtimeProgress }
        catch { $runtimeResult = [pscustomobject]@{ runtime_outcome = 'abandoned'; termination_verified = $false; containment = 'unknown'; failure_reason = ('runtime-adapter-failed:' + $_.Exception.Message); process_tree_live = $null; output_activity = $null } }
        # E114: what the runtime's cleanup killed, and what it spared, goes to the project's runtime journal, one line
        # each with the campaign and run, so a wrong kill is never silent. Fail-soft: the journal cannot change the run.
        try {
            $processKills = @()
            if ($null -ne $runtimeResult -and $runtimeResult.PSObject.Properties['process_kills']) { $processKills = @($runtimeResult.process_kills) }
            if ($processKills.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace($RepoRoot)) {
                $killJournal = Join-Path $RepoRoot '.specrew/runtime/review-process-kills.jsonl'
                $killJournalDir = Split-Path -Parent $killJournal
                if (-not (Test-Path -LiteralPath $killJournalDir)) { New-Item -ItemType Directory -Path $killJournalDir -Force | Out-Null }
                $killLines = foreach ($kill in $processKills) {
                    $line = [ordered]@{ campaign_id = $CampaignId; run_id = $RunId }
                    foreach ($property in $kill.PSObject.Properties) { $line[$property.Name] = $property.Value }
                    ([pscustomobject]$line | ConvertTo-Json -Compress)
                }
                [IO.File]::AppendAllText($killJournal, (($killLines -join "`n") + "`n"), [Text.UTF8Encoding]::new($false))
            }
        }
        catch { [Console]::Error.WriteLine(("[specrew-review] WARN REVIEW_PROCESS_KILL_JOURNAL_FAILED campaign '{0}' run '{1}': {2}" -f $CampaignId, $RunId, $_.Exception.Message)) }
        $spends = @(Get-ReviewAuthorityCampaignFacts -StoreRoot $StoreRoot -CampaignId $CampaignId -Kind spend | Where-Object { [string]$_.run_id -ceq $RunId })
        $invoked = $spends.Count -gt 0
        if (-not $invoked) {
            $endedAt = Read-ReviewClockUtc -ClockPort $ClockPort; $duration = (Read-ReviewClockMonotonic -ClockPort $ClockPort) - $attemptMono
            $reason = if ($runtimeResult.failure_reason) { [string]$runtimeResult.failure_reason } else { 'launch failed before invocation' }
            $failed = Complete-ReviewPreInvocationFailure -StoreRoot $StoreRoot -StagingRoot $StagingRoot -CampaignId $CampaignId -RunId $RunId -TargetDigest $targetDigest -HarnessId ([string]$HarnessPort.id) -Reservation $reservation -Spends $spends -Reason $reason -ObservedAt $endedAt -StartedAt $attemptStartedAt -DurationMs $duration -RuntimeOutcome launch-failed -Containment unknown
            Complete-ReviewAuthorityClaim -StoreRoot $StoreRoot -CampaignId $CampaignId -RunId $RunId -TargetLineage $TargetLineage -Disposition abandoned -ObservedAt $endedAt | Out-Null
            Write-ReviewOrchestrationProgress -Sink $ProgressSink -ClockPort $ClockPort -CampaignId $CampaignId -RunId $RunId -Stage failed -Message $reason -ProcessTreeLive $false -ElapsedMilliseconds $progressWatch.ElapsedMilliseconds -TimeoutSeconds $TimeoutSeconds
            # Carried here too. These returns are indented differently from their siblings, which is
            # exactly why a bulk edit missed them and the source guard caught it.
            return [pscustomobject]@{ status = 'failed'; reason = $reason; invoked = $false; result = $failed.result; result_path = $failed.result_path; report_path = $failed.report_path; slot_restored = [bool](Get-ReviewAuthorityProperty -Object $failed -Name 'slot_restored'); slot_restored_note = [string](Get-ReviewAuthorityProperty -Object $failed -Name 'slot_restored_note') }
        }

        $observedUsage = if ($runtimeResult.PSObject.Properties['usage']) { $runtimeResult.usage } else { $null }
        Write-ReviewOrchestrationProgress -Sink $ProgressSink -ClockPort $ClockPort -CampaignId $CampaignId -RunId $RunId -Stage 'terminalizing' -Message 'runtime returned; validating target and candidate' -ProcessTreeLive $runtimeResult.process_tree_live -OutputActivity $runtimeResult.output_activity -ElapsedMilliseconds $progressWatch.ElapsedMilliseconds -TimeoutSeconds $TimeoutSeconds -Usage $observedUsage
        $containment = [string]$runtimeResult.containment; $runtimeOutcome = [string]$runtimeResult.runtime_outcome
        $failureReason = [string]$runtimeResult.failure_reason
        try { $integrity = & $TargetPort.integrity $snapshot } catch { $integrity = [pscustomobject]@{ intact = $false; classification = 'integrity-check-failed' } }
        if (-not $integrity.intact) {
            $containment = 'violated'; $runtimeOutcome = 'containment-violated'
            $changedPaths = @()
            if ($integrity.PSObject.Properties['changed_paths']) {
                $changedPaths = @($integrity.changed_paths | ForEach-Object { [string]$_ } | Select-Object -First 20)
            }
            $integrityReason = 'target-integrity-failed:' + [string]$integrity.classification
            if ($changedPaths.Count -gt 0) { $integrityReason += ':' + ($changedPaths -join ',') }
            $failureReason = if ([string]::IsNullOrWhiteSpace($failureReason)) { $integrityReason } else { $failureReason + ';' + $integrityReason }
            $failureReason = ConvertTo-ReviewAuthorityBoundedText -Value $failureReason -MaximumLength 1900
        }
        try { $currentness = & $TargetPort.currentness $snapshot } catch { $currentness = [pscustomobject]@{ classification = 'unknown'; exact = $false; reason = 'currentness-check-failed' } }
        $endedAt = Read-ReviewClockUtc -ClockPort $ClockPort
        # Feature 207 E192: from the invocation's start, the interval started_at opens (a spend exists, so the start was read).
        $durationStartMono = if ($null -ne $invocationClock.monotonic_ms) { [long]$invocationClock.monotonic_ms } else { $attemptMono }
        $duration = [Math]::Max(0, (Read-ReviewClockMonotonic -ClockPort $ClockPort) - $durationStartMono)
        # Feature 207 E215 (the reviewer session's ruling, 18:1x local, 24 Dec): AN INVOKED RUN NEVER ENDS WITHOUT A TERMINAL
        # RECORD. The monotonic source counts time the machine spent asleep, so a review that ran across a sleep measures
        # past the invocation-derived ceiling, and the store refuses such a duration. Round 12 measured about 10,004 s
        # against 7,330 s after a laptop sleep: the refusal threw out of the review command, and the run kept no result,
        # held its claim and blocked the next launch until a manual reconcile. Resolve-ReviewInvokedDurationBound decides it,
        # for this path and the reconciler's alike: no review is collected even for a complete candidate - the E195 rule that
        # an over-bound invoked result is never accepted as a review. The claim is released with the published result below;
        # the slot stays spent.
        $durationBound = Resolve-ReviewInvokedDurationBound -ObservedMs ([long]$duration) -RuntimeOutcome $runtimeOutcome -FailureReason $failureReason
        $outsideDurationBound = [bool]$durationBound.outside_bound
        $durationBoundNote = [string]$durationBound.note
        if ($outsideDurationBound) {
            $duration = [long]$durationBound.duration_ms; $runtimeOutcome = [string]$durationBound.runtime_outcome; $failureReason = [string]$durationBound.failure_reason
        }
        $startedAt = ConvertTo-ReviewObservedTimestampString -Value $spends[0].invocation_started_at
        $degradeReason = if ($DesignContextEmpty) { 'DESIGN_CONTEXT_EMPTY: no spec, design analysis, or formal contract resolved; this run is partial evidence and cannot approve the current target.' } else { $null }
        # W33. Whether the tree the controller FROZE holds source at all. The ingestor needs this to
        # judge a declared docs-only review: on a genuinely docs-only target such a review is correct
        # and must not be degraded, and only the orchestrator holds the snapshot to tell them apart.
        # FAIL-OPEN: any error answers `no source`, so an unreadable snapshot never invents a degrade.
        $targetHasSource = $false
        try {
            $snapshotRoot = [string]$snapshot.snapshot_path
            if (-not [string]::IsNullOrWhiteSpace($snapshotRoot) -and (Test-Path -LiteralPath $snapshotRoot -PathType Container)) {
                foreach ($file in (Get-ChildItem -LiteralPath $snapshotRoot -File -Recurse -Force -ErrorAction SilentlyContinue)) {
                    $rel = [IO.Path]::GetRelativePath($snapshotRoot, $file.FullName)
                    if (($rel.Replace([char]92, [char]47)) -match '(?i)(^|/)\.git(/|$)') { continue }
                    if (Test-ReviewExaminedPathIsSource -Path $rel) { $targetHasSource = $true; break }
                }
            }
        }
        catch { $targetHasSource = $false }
        $reviewerHostRan = if ($HarnessPort.PSObject.Properties['host'] -and -not [string]::IsNullOrWhiteSpace([string]$HarnessPort.host)) { [string]$HarnessPort.host } else { [string]$HarnessPort.id }
        # Feature 207 round 13 (finding-3ea8cce38126191d): the findings open before this result, for the report's list of
        # answers that name none of them exactly. Read-only and for the report alone; unreadable, the report omits the list.
        $openFindingIdsGiven = $null
        try { $openFindingIdsGiven = [string[]]@(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $CampaignId | ForEach-Object { [string]$_.finding_id }) }
        catch { $openFindingIdsGiven = $null }
        # Feature 207 iteration 003 T007 (FR-092): what an earlier id is matched against; unreadable, no id matches.
        $knownFindingIds = $null
        $decidedFindingIds = $null
        try { $decidedFindingIds = [string[]]@(Get-ReviewCampaignOpenFindings -StoreRoot $StoreRoot -CampaignId $CampaignId -ClosedByTypedLine | ForEach-Object { [string]$_.finding_id }) }
        catch { $decidedFindingIds = $null }
        # Feature 207 iteration 003 T016 (FR-089): the fixes recorded before this round, for the report; unreadable, it omits them.
        $recordedFixes = @()
        try { if (-not [string]::IsNullOrWhiteSpace($RepoRoot)) { $recordedFixes = @(Get-ReviewCampaignFixesForRound -RepoRoot $RepoRoot -StoreRoot $StoreRoot -CampaignId $CampaignId) } }
        catch { $recordedFixes = @() }
        try { $knownFindingIds = [string[]]@(Get-ReviewCampaignKnownFindingIds -StoreRoot $StoreRoot -CampaignId $CampaignId) }
        catch { $knownFindingIds = $null }
        $ingress = Invoke-ReviewResultIngress -RecordedFixes $recordedFixes -ReviewerHost $reviewerHostRan -StoreRoot $StoreRoot -StagingRoot $StagingRoot -CampaignId $CampaignId -RunId $RunId -TargetDigest $targetDigest -HarnessId ([string]$HarnessPort.id) -RuntimeOutcome $runtimeOutcome -Invoked $true -TerminationVerified ([bool]$runtimeResult.termination_verified) -Containment $containment -Currentness ([string]$currentness.classification) -StartedAt $startedAt -EndedAt $endedAt -DurationMs $duration -FailureReason $failureReason -ControllerDegradeReason $degradeReason -TargetHasSource $targetHasSource -TargetRoot ([string]$snapshot.snapshot_path) -OutsideDurationBound:$outsideDurationBound -OpenFindingIds $openFindingIdsGiven -KnownFindingIds $knownFindingIds -DecidedFindingIds $decidedFindingIds
        if ($ingress.published) {
            Complete-ReviewAuthorityClaim -StoreRoot $StoreRoot -CampaignId $CampaignId -RunId $RunId -TargetLineage $TargetLineage -Disposition released -ObservedAt (Read-ReviewClockUtc -ClockPort $ClockPort) | Out-Null
            $findingCount = if ($ingress.candidate_category -ceq 'valid' -and [string]$ingress.result.completion -ceq 'complete' -and [string]$ingress.result.validation -ceq 'valid') { @($ingress.result.findings).Count } else { $null }
            Write-ReviewOrchestrationProgress -Sink $ProgressSink -ClockPort $ClockPort -CampaignId $CampaignId -RunId $RunId -Stage 'terminal' -Message $ingress.reason -ProcessTreeLive $false -OutputActivity $runtimeResult.output_activity -ValidatedFindingCount $findingCount -ElapsedMilliseconds $progressWatch.ElapsedMilliseconds -TimeoutSeconds $TimeoutSeconds -Usage $observedUsage
            # FR-001: the round ENDS here. Record what it found and what the campaign has spent, then
            # hand the decision to the human. Fail-soft: a pause that cannot be recorded must not
            # destroy a published review result, so the round still returns its terminal outcome.
            $roundPause = $null
            # Feature 203 T008 (FR-009; DRIFT-052 item 3): a run that brought back no complete review is not a round. It spent
            # nothing and writes no pause; the next launch runs on the current reviewer, which the engine advances after
            # infra_failure_cap such runs in a row.
            if (Test-ReviewResultSpendsRound -Result $ingress.result) { try {
                # ProjectName addresses the human in the pause surface and must never be the reason a
                # pause is lost. An empty FeatureId falls back to the campaign identity, which encodes it.
                $pauseProjectName = if (-not [string]::IsNullOrWhiteSpace($FeatureId)) { $FeatureId }
                elseif ([string]$CampaignId -match '^cmp-(?<name>.+)-i\d+$') { $Matches['name'] }
                else { [string]$CampaignId }
                $roundPause = Add-ReviewCampaignRoundPause -StoreRoot $StoreRoot -CampaignId $CampaignId -RunId $RunId `
                    -TargetDigest $targetDigest -ProjectName $pauseProjectName -Result $ingress.result `
                    -ObservedAt (Read-ReviewClockUtc -ClockPort $ClockPort) -RepoRoot $RepoRoot
            }
            catch {
                # EVERY FAIL-SOFT OWES A TRACE. This catch previously discarded the exception object
                # entirely - no journal, no stderr - and a wedged campaign was later explained to the
                # human as a folder-permission problem on a folder that was writable, because the guard
                # reading this absence had nothing to read. The fail-soft itself is right and stays; what
                # changes is that the cause survives it. DRIFT-199-I002-018.
                $roundPause = $null
                [Console]::Error.WriteLine(("[specrew-review] WARN REVIEW_PAUSE_WRITE_FAILED campaign '{0}' run '{1}': {2}" -f $CampaignId, $RunId, $_.Exception.Message))
                try {
                    $pauseTrace = Join-Path $RepoRoot '.specrew/runtime/review-pause-write-failures.jsonl'
                    $pauseTraceDir = Split-Path -Parent $pauseTrace
                    if ($pauseTraceDir -and -not (Test-Path -LiteralPath $pauseTraceDir)) { New-Item -ItemType Directory -Path $pauseTraceDir -Force | Out-Null }
                    (([pscustomobject][ordered]@{ event = 'review-pause-write-failed'; campaign_id = $CampaignId; run_id = $RunId; target_digest = $targetDigest; exception_type = $_.Exception.GetType().FullName; message = $_.Exception.Message }) | ConvertTo-Json -Compress) | Add-Content -LiteralPath $pauseTrace -Encoding UTF8
                }
                catch { $null = $_ }
            } }
            return [pscustomobject]@{ status = 'terminal'; reason = $ingress.reason; invoked = $true; result = $ingress.result; result_path = $ingress.result_path; report_path = $ingress.report_path; pause = $roundPause; duration_bound_note = $durationBoundNote }
        }
        # A reviewer tree may still be using the frozen target. Recovery owns disposal after it proves
        # termination; removing the worktree here could race a live process or strand an OS-specific
        # cleanup failure.
        $disposeSnapshot = $false
        Write-ReviewOrchestrationProgress -Sink $ProgressSink -ClockPort $ClockPort -CampaignId $CampaignId -RunId $RunId -Stage failed -Message $ingress.reason -ProcessTreeLive $runtimeResult.process_tree_live -OutputActivity $runtimeResult.output_activity -ElapsedMilliseconds $progressWatch.ElapsedMilliseconds -TimeoutSeconds $TimeoutSeconds -Usage $observedUsage
        return [pscustomobject]@{ status = 'awaiting-termination-verification'; reason = $ingress.reason; invoked = $true; result = $null; result_path = $null }
    }
    finally {
        if ($null -ne $snapshot -and $disposeSnapshot) {
            if ($TargetPort.PSObject.Properties['unprotect']) { try { $null = & $TargetPort.unprotect $snapshot $targetProtection } catch { $null = $_ } }
            try { $null = & $TargetPort.dispose $snapshot } catch { $null = $_ }
        }
    }
}
