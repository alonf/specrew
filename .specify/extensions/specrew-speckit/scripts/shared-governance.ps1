Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# The ONE git status reader (Get-SpecrewGitStatusEntries, ConvertFrom-SpecrewGitStatusZ, Invoke-SpecrewGitNulRecords) lives
# beside this file so scripts that do not load this one can load it alone (feature 207 round 2). Loaded when present: a
# copy of this file placed alone - as several suites stage it - still loads, and only a caller that reads status needs it.
$script:SpecrewGitStatusEntriesPath = Join-Path $PSScriptRoot 'git-status-entries.ps1'
if (Test-Path -LiteralPath $script:SpecrewGitStatusEntriesPath -PathType Leaf) { . $script:SpecrewGitStatusEntriesPath }

function Get-SpecrewEngineInternalRoot {
    # Feature 203 T002 (DA-8): the scripts/internal root that engine helpers load from. No live-engine pin
    # configured -> the project's own scripts/internal, as before. A valid pin -> the pin's. A configured but
    # unusable pin -> $null, so callers load nothing rather than fall back to unreviewed project-tree code.
    param([Parameter(Mandatory)][string]$ProjectRoot)
    $helper = Join-Path $PSScriptRoot 'live-engine-resolution.ps1'
    if (-not (Test-Path -LiteralPath $helper -PathType Leaf)) {
        # A pin record with the helper missing is a configured pin that cannot be resolved (T002 round 5, finding 3).
        if (Test-Path -LiteralPath (Join-Path $ProjectRoot '.specrew/runtime/live-engine.json') -PathType Leaf) { return $null }
        return (Join-Path $ProjectRoot 'scripts/internal')
    }
    if (-not (Get-Command Resolve-SpecrewLiveEngineInternalRoot -ErrorAction SilentlyContinue)) { . $helper }
    $resolved = Resolve-SpecrewLiveEngineInternalRoot -ProjectRoot $ProjectRoot
    if ([bool]$resolved.Refused) { return $null }
    return [string]$resolved.Root
}

function Resolve-ProjectPath {
    # Resolve a project path argument against PowerShell's current location rather than the
    # .NET process CurrentDirectory, which on Windows often stays at the shell startup dir
    # (e.g. $HOME) even after Set-Location/cd. Without this, [System.IO.Path]::GetFullPath('.')
    # returns the wrong absolute path and entry-point scripts falsely report "Missing config.yml".
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    if ([System.IO.Path]::IsPathRooted($Path)) {
        return [System.IO.Path]::GetFullPath($Path)
    }

    $cwd = (Get-Location).Path
    return [System.IO.Path]::GetFullPath((Join-Path -Path $cwd -ChildPath $Path))
}

function Get-SpecrewReleaseModelScalar {
    param(
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Content,
        [Parameter(Mandatory = $true)][string]$Name
    )

    $match = [regex]::Match($Content, ('(?m)^{0}:\s*(?<value>[^#\r\n]*)' -f [regex]::Escape($Name)))
    if (-not $match.Success) { return $null }
    $value = $match.Groups['value'].Value.Trim()
    if ($value.Length -ge 2 -and $value.StartsWith('"') -and $value.EndsWith('"')) {
        $value = $value.Substring(1, $value.Length - 2).Replace('\"', '"').Replace('\\', '\')
    }
    elseif ($value.Length -ge 2 -and $value.StartsWith("'") -and $value.EndsWith("'")) {
        $value = $value.Substring(1, $value.Length - 2).Replace("''", "'")
    }
    if ([string]::IsNullOrWhiteSpace($value) -or $value -in @('null', '~')) { return $null }
    return $value
}

function Resolve-SpecrewReleaseModel {
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [ValidateSet('auto', 'local-only', 'push-only', 'pr-flow', 'beta-stable')]
        [string]$RequestedModel = 'auto',
        [AllowNull()][string]$PublishTarget
    )

    $resolvedRoot = Resolve-ProjectPath -Path $ProjectRoot
    $governancePath = Join-Path $resolvedRoot '.specrew\repository-governance.yml'
    $content = if (Test-Path -LiteralPath $governancePath -PathType Leaf) {
        Get-Content -LiteralPath $governancePath -Raw -Encoding UTF8
    }
    else { '' }

    $recordedModel = Get-SpecrewReleaseModelScalar -Content $content -Name 'release_model'
    $recordedProvenance = Get-SpecrewReleaseModelScalar -Content $content -Name 'release_model_provenance'
    $recordedPublishTarget = Get-SpecrewReleaseModelScalar -Content $content -Name 'publish_target'
    if (-not [string]::IsNullOrWhiteSpace($recordedModel)) {
        if ($recordedModel -notin @('local-only', 'push-only', 'pr-flow', 'beta-stable')) {
            throw "Unsupported release_model '$recordedModel' in '$governancePath'."
        }
        if (-not [string]::IsNullOrWhiteSpace($recordedProvenance) -and $recordedProvenance -notin @('recorded', 'inferred')) {
            throw "Unsupported release_model_provenance '$recordedProvenance' in '$governancePath'."
        }
        if ($recordedModel -eq 'beta-stable' -and [string]::IsNullOrWhiteSpace($recordedPublishTarget)) {
            throw "release_model 'beta-stable' requires publish_target in '$governancePath'."
        }
        return [pscustomobject]@{
            Model = $recordedModel
            Provenance = if ($recordedProvenance) { $recordedProvenance } else { 'recorded' }
            PublishTarget = $recordedPublishTarget
            Source = 'repository-governance'
            GovernancePath = $governancePath
        }
    }

    $effectivePublishTarget = if (-not [string]::IsNullOrWhiteSpace($PublishTarget)) {
        $PublishTarget.Trim()
    }
    elseif (-not [string]::IsNullOrWhiteSpace($recordedPublishTarget)) {
        $recordedPublishTarget
    }
    else { $null }

    if ($RequestedModel -ne 'auto') {
        if ($RequestedModel -eq 'beta-stable' -and [string]::IsNullOrWhiteSpace($effectivePublishTarget)) {
            throw "Requested release model 'beta-stable' requires -PublishTarget."
        }
        if ($RequestedModel -ne 'beta-stable' -and -not [string]::IsNullOrWhiteSpace($effectivePublishTarget)) {
            throw "PublishTarget is only valid with release model 'beta-stable'."
        }
        return [pscustomobject]@{
            Model = $RequestedModel
            Provenance = 'recorded'
            PublishTarget = $effectivePublishTarget
            Source = 'init-selection'
            GovernancePath = $governancePath
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($effectivePublishTarget)) {
        return [pscustomobject]@{
            Model = 'beta-stable'
            Provenance = $(if (-not [string]::IsNullOrWhiteSpace($PublishTarget)) { 'recorded' } else { 'inferred' })
            PublishTarget = $effectivePublishTarget
            Source = 'publish-target'
            GovernancePath = $governancePath
        }
    }

    $providerMatch = [regex]::Match($content, '(?m)^(?:\s{2})?provider:\s*(?<value>[^#\r\n]+)')
    $provider = if ($providerMatch.Success) { $providerMatch.Groups['value'].Value.Trim().Trim([char[]]@('"', "'")).ToLowerInvariant() } else { '' }
    $remoteNames = @(& git -C $resolvedRoot remote 2>$null)
    if ($LASTEXITCODE -ne 0) { $remoteNames = @() }
    $remoteUrls = @()
    foreach ($remoteName in $remoteNames) {
        $url = @(& git -C $resolvedRoot remote get-url ([string]$remoteName) 2>$null)
        if ($LASTEXITCODE -eq 0 -and $url.Count -gt 0) { $remoteUrls += [string]$url[0] }
    }

    $hasForge = $provider -notin @('', 'none', 'local', 'manual') -or
        @($remoteUrls | Where-Object { $_ -match '(?i)(github\.com|gitlab\.com|bitbucket\.org|dev\.azure\.com|visualstudio\.com)' }).Count -gt 0
    $model = if ($hasForge) { 'pr-flow' } elseif ($remoteUrls.Count -gt 0) { 'push-only' } else { 'local-only' }
    return [pscustomobject]@{
        Model = $model
        Provenance = 'inferred'
        PublishTarget = $null
        Source = if ($hasForge) { 'forge' } elseif ($remoteUrls.Count -gt 0) { 'remote' } else { 'no-remote' }
        GovernancePath = $governancePath
    }
}

function Initialize-SpecrewReleaseModelRecord {
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [ValidateSet('auto', 'local-only', 'push-only', 'pr-flow', 'beta-stable')]
        [string]$RequestedModel = 'auto',
        [AllowNull()][string]$PublishTarget,
        [switch]$PreviewOnly
    )

    $resolved = Resolve-SpecrewReleaseModel -ProjectRoot $ProjectRoot -RequestedModel $RequestedModel -PublishTarget $PublishTarget
    $path = $resolved.GovernancePath
    $existingContent = if (Test-Path -LiteralPath $path -PathType Leaf) { Get-Content -LiteralPath $path -Raw -Encoding UTF8 } else { '' }
    if (-not [string]::IsNullOrWhiteSpace((Get-SpecrewReleaseModelScalar -Content $existingContent -Name 'release_model'))) {
        return [pscustomobject]@{ Action = 'preserved'; Path = $path; Record = $resolved }
    }

    if ($PreviewOnly) {
        return [pscustomobject]@{ Action = 'would-record'; Path = $path; Record = $resolved }
    }

    $lines = @(
        '# >>> specrew-managed release-model >>>'
        ('release_model: {0}' -f $resolved.Model)
        ('release_model_provenance: {0}' -f $resolved.Provenance)
        ('publish_target: {0}' -f $(if ($resolved.PublishTarget) { '"' + $resolved.PublishTarget.Replace('\', '\\').Replace('"', '\"') + '"' } else { 'null' }))
        '# <<< specrew-managed release-model <<<'
    )
    $prefix = if ([string]::IsNullOrWhiteSpace($existingContent)) { '' } else { $existingContent.TrimEnd() + [Environment]::NewLine + [Environment]::NewLine }
    Write-Utf8FileAtomic -Path $path -Content ($prefix + ($lines -join [Environment]::NewLine) + [Environment]::NewLine)
    return [pscustomobject]@{ Action = 'recorded'; Path = $path; Record = $resolved }
}

function Format-SpecrewFeatureCloseoutReleaseGuidance {
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot
    )

    $record = Resolve-SpecrewReleaseModel -ProjectRoot $ProjectRoot
    $header = 'Resolved feature-closeout release model: {0} (provenance: {1}).' -f $record.Model, $record.Provenance
    switch ($record.Model) {
        'local-only' {
            return @(
                $header
                'AGENT NEXT ACTION: finalize the local commit and closeout evidence only.'
                'N/A: remote delivery and release publication do not apply because no remote or publish target is recorded.'
                'HUMAN ACTION NEEDED: approve the local closeout; no external delivery validation is requested.'
            ) -join [Environment]::NewLine
        }
        'push-only' {
            return @(
                $header
                'AGENT NEXT ACTION: push the reviewed commit to the recorded remote after human approval.'
                'N/A: PR/MR review and release publication do not apply because no forge configuration or publish target is recorded.'
                'HUMAN ACTION NEEDED: approve the push and validate the delivered remote commit.'
            ) -join [Environment]::NewLine
        }
        'pr-flow' {
            return @(
                $header
                'AGENT NEXT ACTION: push, open the forge review, address the recorded review gate, and merge per the branch model after human approval.'
                'N/A: release publication and staged package validation do not apply because no publish target is recorded.'
                'HUMAN ACTION NEEDED: approve each external mutation and provide any required human review.'
            ) -join [Environment]::NewLine
        }
        'beta-stable' {
            return @(
                $header
                ('Publish target: {0}.' -f $record.PublishTarget)
                # specrew-applicability: project-detected; emitted only after repository governance resolves beta-stable with a publish target
                'AGENT NEXT ACTION: complete push/review/merge as configured, publish a prerelease, verify it, pause for human runtime validation, then publish stable only after PASS.'
                'HUMAN ACTION NEEDED: approve each external mutation and report PASS or FAIL from the installed prerelease before stable promotion.'
            ) -join [Environment]::NewLine
        }
    }
}

function Get-SpecrewSupportedStateSchemas {
    return @('v1', 'v2')
}

function Get-SpecrewStateSchemaVersion {
    param(
        [AllowNull()]
        [System.Collections.IDictionary]$State,

        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    if ($null -eq $State -or -not $State.Contains('schema') -or [string]::IsNullOrWhiteSpace([string]$State['schema'])) {
        Write-Debug "schema-implied-v0 for $Path"
        return 'v0'
    }

    $schema = [string]$State['schema']
    if ($schema -notin (Get-SpecrewSupportedStateSchemas)) {
        throw "Unsupported schema '$schema' in '$Path'. Supported schemas: v0 (implied), $((Get-SpecrewSupportedStateSchemas) -join ', ')."
    }

    return $schema
}

function Test-IsUnsupportedSpecrewSchemaError {
    param([AllowNull()][System.Management.Automation.ErrorRecord]$ErrorRecord)

    return $null -ne $ErrorRecord -and
        $null -ne $ErrorRecord.Exception -and
        $ErrorRecord.Exception.Message -like "Unsupported schema '*"
}

function Get-SpecrewValidatorSummaryPath {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    return Join-Path (Resolve-ProjectPath -Path $ProjectRoot) '.specrew\last-validator-summary.json'
}

function Write-SpecrewValidatorSummary {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$Command,

        [int]$SoftWarnings = 0,
        [int]$MediumWarnings = 0,
        [int]$HardWarnings = 0,

        [AllowNull()]
        [string]$RecordedAt,

        [int]$DurationMs = 0
    )

    $summaryPath = Get-SpecrewValidatorSummaryPath -ProjectRoot $ProjectRoot
    $effectiveRecordedAt = if ([string]::IsNullOrWhiteSpace($RecordedAt)) {
        (Get-Date).ToUniversalTime().ToString('o')
    }
    else {
        $RecordedAt
    }

    $summary = [ordered]@{
        schema      = 'v1'
        warnings    = [ordered]@{
            total  = ($SoftWarnings + $MediumWarnings + $HardWarnings)
            soft   = $SoftWarnings
            medium = $MediumWarnings
            hard   = $HardWarnings
        }
        command     = $Command
        duration_ms = $DurationMs
        recorded_at = $effectiveRecordedAt
    }

    Write-Utf8FileAtomic -Path $summaryPath -Content (([pscustomobject]$summary | ConvertTo-Json -Depth 6) + [Environment]::NewLine)
    return $summaryPath
}

function Complete-SpecrewFileLockRelease {
    # Feature 207 E211 (reopened by round 11, finding-a8fcaa7bca639b53): the one release step of Invoke-WithFileLock. The lock
    # is an exclusive open (FileShare.None) of '<path>.lock'. On Windows a file another process holds cannot be deleted, so
    # removing the lock file after closing it is safe and keeps the tree clean, exactly as before. Off Windows the exclusion
    # is an advisory lock on the open file and unlink ignores it: A closes, B opens that file, A unlinks the path, C creates
    # a new file, and B and C both hold "the" lock. So off Windows the lock file is never unlinked; the managed .gitignore
    # names it and the git status reader leaves it out (Test-SpecrewLockFilePath). Known limit: an older engine writing the
    # same project still unlinks on release, so on Linux and macOS the race remains until every writer runs this release.
    # HumanAuthorityStore.ps1, which cannot load this file, releases the same way (Complete-SpecrewDeferLedgerLockRelease).
    param(
        [AllowNull()][IO.FileStream]$LockStream,
        [Parameter(Mandatory = $true)][string]$LockPath,
        [bool]$OnWindows = ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT)
    )

    if ($null -ne $LockStream) {
        $LockStream.Dispose()
    }

    if ($OnWindows -and (Test-Path -LiteralPath $LockPath -PathType Leaf)) {
        Remove-Item -LiteralPath $LockPath -Force -ErrorAction SilentlyContinue
    }
}

function Invoke-WithFileLock {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [scriptblock]$ScriptBlock,

        [int]$RetryCount = 50,
        [int]$RetryDelayMilliseconds = 100
    )

    $resolvedPath = Resolve-ProjectPath -Path $Path
    $directory = Split-Path -Parent $resolvedPath
    if (-not [string]::IsNullOrWhiteSpace($directory) -and -not (Test-Path -LiteralPath $directory -PathType Container)) {
        $null = New-Item -ItemType Directory -Path $directory -Force
    }

    $lockPath = "$resolvedPath.lock"
    $lockStream = $null
    for ($attempt = 0; $attempt -lt $RetryCount; $attempt++) {
        try {
            $lockStream = [System.IO.File]::Open($lockPath, [System.IO.FileMode]::OpenOrCreate, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
            break
        }
        catch [System.IO.IOException] {
            if ($attempt -ge ($RetryCount - 1)) {
                throw "Could not acquire file lock for '$resolvedPath'."
            }

            Start-Sleep -Milliseconds $RetryDelayMilliseconds
        }
    }

    try {
        & $ScriptBlock
    }
    catch {
        throw "Locked update failed for '$resolvedPath': $($_.Exception.Message)"
    }
    finally {
        Complete-SpecrewFileLockRelease -LockStream $lockStream -LockPath $lockPath
    }
}

function Remove-OrphanedAtomicWriteArtifacts {
    # Runs when an atomic write fails (Write-Utf8FileAtomic here, Write-FileAtomically in sync-boundary-state.ps1), usually
    # inside Invoke-WithFileLock while the caller still holds '<path>.lock'. Feature 207 E211 (completed after round 11, found
    # in CI triage): off Windows a delete of that lock file is an unlink of a held lock, the release-then-delete shape
    # Complete-SpecrewFileLockRelease forbids, so the lock file is deleted only on Windows, where a held file cannot be
    # deleted and an unheld leftover is cleaned as before. No orphan case needs the delete off Windows: every lock is opened
    # with OpenOrCreate, so a leftover lock file is reopened, never refused.
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [AllowNull()]
        [string]$TempPath,

        [bool]$OnWindows = ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT)
    )

    $resolvedPath = Resolve-ProjectPath -Path $Path
    $lockPath = "$resolvedPath.lock"

    if (-not [string]::IsNullOrWhiteSpace($TempPath) -and (Test-Path -LiteralPath $TempPath -PathType Leaf)) {
        Remove-Item -LiteralPath $TempPath -Force -ErrorAction SilentlyContinue
    }

    $directory = Split-Path -Parent $resolvedPath
    $fileName = Split-Path -Leaf $resolvedPath
    if (-not [string]::IsNullOrWhiteSpace($directory) -and (Test-Path -LiteralPath $directory -PathType Container)) {
        Get-ChildItem -LiteralPath $directory -Filter "$fileName.*.tmp" -File -ErrorAction SilentlyContinue |
            Remove-Item -Force -ErrorAction SilentlyContinue
    }

    if ($OnWindows -and (Test-Path -LiteralPath $lockPath -PathType Leaf)) {
        Remove-Item -LiteralPath $lockPath -Force -ErrorAction SilentlyContinue
    }
}

function Write-Utf8FileAtomic {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Content
    )

    $resolvedPath = Resolve-ProjectPath -Path $Path
    $directory = Split-Path -Parent $resolvedPath
    if (-not [string]::IsNullOrWhiteSpace($directory) -and -not (Test-Path -LiteralPath $directory -PathType Container)) {
        $null = New-Item -ItemType Directory -Path $directory -Force
    }

    $tempPath = '{0}.{1}.tmp' -f $resolvedPath, ([guid]::NewGuid().ToString('N'))
    try {
        [System.IO.File]::WriteAllText($tempPath, $Content, [System.Text.UTF8Encoding]::new($false))
        if (-not (Test-Path -LiteralPath $tempPath -PathType Leaf)) {
            throw "Atomic write did not create the temp file '$tempPath'."
        }

        Move-Item -LiteralPath $tempPath -Destination $resolvedPath -Force -ErrorAction Stop
    }
    catch {
        Remove-OrphanedAtomicWriteArtifacts -Path $resolvedPath -TempPath $tempPath
        throw "Atomic write to '$resolvedPath' failed: $($_.Exception.Message)"
    }
    finally {
        if (Test-Path -LiteralPath $tempPath -PathType Leaf) {
            Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
        }
    }
}

function Update-LockedFileContent {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [scriptblock]$Transform
    )

    Invoke-WithFileLock -Path $Path -ScriptBlock {
        $currentContent = if (Test-Path -LiteralPath $Path -PathType Leaf) {
            Get-Content -LiteralPath $Path -Raw -Encoding UTF8
        }
        else {
            ''
        }

        $updatedContent = & $Transform $currentContent
        if ($null -eq $updatedContent) {
            throw "Transform for '$Path' returned null."
        }

        Write-Utf8FileAtomic -Path $Path -Content $updatedContent
        return $updatedContent
    }
}

function Get-DecisionsLedgerPath {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    return Join-Path (Resolve-ProjectPath -Path $ProjectRoot) '.squad\decisions.md'
}

function Get-ValidatorCachePath {
    # Proposal 086 Pillar 1: returns the path to the validator memoization cache file.
    # Lives under .specrew/.cache/ (gitignored, per-developer).
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )
    $resolvedProjectRoot = Resolve-ProjectPath -Path $ProjectRoot
    $cacheDir = Join-Path -Path $resolvedProjectRoot -ChildPath '.specrew\.cache'
    return Join-Path -Path $cacheDir -ChildPath 'validator-cache.json'
}

function Get-SpecrewPrReviewResolutionPath {
    # Proposal 089: returns the conventional path for the PR review resolution
    # artifact for a given iteration.
    # Example: specs/030-validator-speedup/iterations/001/pr-review-resolution.md
    param(
        [Parameter(Mandatory = $true)]
        [string]$IterationPath
    )
    return Join-Path -Path $IterationPath -ChildPath 'pr-review-resolution.md'
}

function Get-SpecrewAutomatedReviewOptIn {
    # Feature 182 (FR-019): read the project's review_gate.automated_review OPT-IN from
    # .specrew/repository-governance.yml. Forge-neutral default: OFF — human review is always-available;
    # an automated reviewer is active ONLY when the project explicitly opted in. Returns
    # @{ Enabled = <bool>; ProviderSuggestion = <string|null> }. Fail-open to disabled.
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )
    $govPath = Join-Path -Path (Resolve-ProjectPath -Path $ProjectRoot) -ChildPath '.specrew' -AdditionalChildPath 'repository-governance.yml'
    $result = @{ Enabled = $false; ProviderSuggestion = $null }
    if (-not (Test-Path -LiteralPath $govPath -PathType Leaf)) { return $result }
    $inAutomated = $false
    foreach ($line in (Get-Content -LiteralPath $govPath -ErrorAction SilentlyContinue)) {
        if ($line -match '^\s{4}automated_review:\s*(#.*)?$') { $inAutomated = $true; continue }
        if ($inAutomated -and $line -match '^\s{0,4}\S') { $inAutomated = $false }   # left the block (sibling/parent key)
        if ($inAutomated -and $line -match '^\s{6,}enabled:\s*(?<v>\S+)') {
            $result.Enabled = ([string]$Matches['v'] -match '^(?i:true)$')
        }
        if ($inAutomated -and $line -match '^\s{6,}provider_suggestion:\s*(?<v>\S+)') {
            $result.ProviderSuggestion = ([string]$Matches['v']).Trim()
        }
    }
    return $result
}

function Test-HostProvidesAutomatedPrReview {
    # Proposal 089 + Feature 182 (FR-019): reports the project's automated-PR-review reviewer, which is
    # OPT-IN and forge-neutral. Specrew NEVER bakes in a forge or a reviewer: an automated reviewer is
    # active ONLY when (a) the project opted in via review_gate.automated_review.enabled AND (b) the
    # configured provider's capability is actually present. v1 ships the GitHub adapter's Copilot
    # suggestion; other forges report Active = $false until a verified adapter is synthesized (honest —
    # no baked-in reviewer). Returns @{ Active, Host, Reviewer }.
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )
    $resolvedRoot = Resolve-ProjectPath -Path $ProjectRoot

    # Opt-in gate (FR-019): no governance / not opted in -> human review only (never a baked-in reviewer).
    $optIn = Get-SpecrewAutomatedReviewOptIn -ProjectRoot $resolvedRoot
    if (-not $optIn.Enabled) {
        return @{ Active = $false }
    }
    $provider = if (-not [string]::IsNullOrWhiteSpace($optIn.ProviderSuggestion)) { $optIn.ProviderSuggestion } else { 'copilot' }

    $ghAvailable = $false
    try {
        $ghCmd = Get-Command -Name 'gh' -ErrorAction Stop
        if ($null -ne $ghCmd) { $ghAvailable = $true }
    }
    catch { $ghAvailable = $false }

    $remoteIsGitHub = $false
    try {
        Push-Location -LiteralPath $resolvedRoot
        $remoteUrl = (& git remote get-url origin 2>$null) -join ''
        if (-not [string]::IsNullOrWhiteSpace($remoteUrl) -and $remoteUrl -match 'github\.com') {
            $remoteIsGitHub = $true
        }
    }
    catch { }
    finally {
        Pop-Location -ErrorAction SilentlyContinue
    }

    # Opted in + the GitHub adapter's capability is present -> the configured reviewer (GitHub: Copilot).
    if ($ghAvailable -and $remoteIsGitHub) {
        return @{
            Active   = $true
            Host     = 'github'
            Reviewer = "$provider-pull-request-reviewer"
        }
    }
    # Opted in, but the forge capability isn't present (no gh / non-GitHub forge) -> honest inactive.
    return @{ Active = $false }
}

function Get-SpecrewCommandLogPath {
    # Proposal 086 Pillar 5: returns the path to the command invocation log.
    # Lives under .specrew/.cache/ (gitignored, per-developer; same parent as
    # validator memoization cache from Pillar 1).
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )
    $resolvedProjectRoot = Resolve-ProjectPath -Path $ProjectRoot
    $cacheDir = Join-Path -Path $resolvedProjectRoot -ChildPath '.specrew\.cache'
    return Join-Path -Path $cacheDir -ChildPath 'last-commands.log'
}

function Add-SpecrewCommandInvocation {
    # Proposal 086 Pillar 5: appends {target_hash, code_hash, invoked_at, command}
    # to last-commands.log (JSON Lines). FIFO eviction at 20 entries. File-locked
    # for concurrent safety across parallel subprocesses.
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$Command,

        [Parameter(Mandatory = $true)]
        [string]$TargetHash,

        [Parameter(Mandatory = $true)]
        [string]$CodeHash
    )
    $logPath = Get-SpecrewCommandLogPath -ProjectRoot $ProjectRoot
    $logDir = Split-Path -Parent $logPath
    if (-not (Test-Path -LiteralPath $logDir -PathType Container)) {
        $null = New-Item -ItemType Directory -Path $logDir -Force
    }

    Invoke-WithFileLock -Path $logPath -ScriptBlock {
        $entries = New-Object System.Collections.Generic.List[hashtable]
        if (Test-Path -LiteralPath $logPath -PathType Leaf) {
            try {
                foreach ($line in (Get-Content -LiteralPath $logPath -Encoding UTF8)) {
                    if ([string]::IsNullOrWhiteSpace($line)) { continue }
                    try {
                        $entry = $line | ConvertFrom-Json -AsHashtable -Depth 4
                        if ($null -ne $entry) { $null = $entries.Add($entry) }
                    }
                    catch { continue }
                }
            }
            catch {
                # Corrupt log file — start fresh; non-fatal per FR-005
                $entries.Clear()
            }
        }

        $newEntry = @{
            command     = $Command
            target_hash = $TargetHash
            code_hash   = $CodeHash
            invoked_at  = (Get-Date -AsUTC -Format 'yyyy-MM-ddTHH:mm:ss.fffZ')
        }
        $null = $entries.Add($newEntry)

        # FIFO eviction at 20 entries
        while ($entries.Count -gt 20) {
            $entries.RemoveAt(0)
        }

        $serialized = ($entries | ForEach-Object { ConvertTo-Json -InputObject $_ -Depth 4 -Compress }) -join [Environment]::NewLine
        Set-Content -LiteralPath $logPath -Value $serialized -Encoding UTF8
    }
}

function Get-SpecrewRecentCommandInvocations {
    # Proposal 086 Pillar 5: reads last-commands.log and returns the N most-recent
    # entries (default 5). Returns empty array if file missing or corrupt.
    # Per Copilot review on PR #695: read inside Invoke-WithFileLock so concurrent
    # writers (Set-Content rewrites the whole file) can't observe partial state.
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [int]$Last = 5
    )
    $logPath = Get-SpecrewCommandLogPath -ProjectRoot $ProjectRoot
    if (-not (Test-Path -LiteralPath $logPath -PathType Leaf)) { return ,@() }

    $entries = New-Object System.Collections.Generic.List[hashtable]
    Invoke-WithFileLock -Path $logPath -ScriptBlock {
        try {
            foreach ($line in (Get-Content -LiteralPath $logPath -Encoding UTF8)) {
                if ([string]::IsNullOrWhiteSpace($line)) { continue }
                try {
                    $entry = $line | ConvertFrom-Json -AsHashtable -Depth 4
                    if ($null -ne $entry) { $null = $entries.Add($entry) }
                }
                catch { continue }
            }
        }
        catch {
            $entries.Clear()
        }
    }

    # Leading comma prevents PowerShell auto-unrolling when there's a single entry
    if ($entries.Count -le $Last) { return ,@($entries.ToArray()) }
    return ,@($entries.GetRange($entries.Count - $Last, $Last).ToArray())
}

function Test-SpecrewCommandRepetition {
    # Proposal 086 Pillar 5: counts CONSECUTIVE most-recent invocations matching
    # the given (target_hash, code_hash). Returns 0 if streak broken (different
    # hashes appeared between this call and the most recent same-hash invocation).
    # Use to detect "user ran validator N times against unchanged code."
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$TargetHash,

        [Parameter(Mandatory = $true)]
        [string]$CodeHash
    )
    $recent = Get-SpecrewRecentCommandInvocations -ProjectRoot $ProjectRoot -Last 10
    if ($recent.Count -eq 0) { return 0 }
    # Walk from most-recent backwards; count matches until first mismatch.
    $count = 0
    for ($i = $recent.Count - 1; $i -ge 0; $i--) {
        $e = $recent[$i]
        if ([string]$e.target_hash -eq $TargetHash -and [string]$e.code_hash -eq $CodeHash) {
            $count++
        }
        else {
            break
        }
    }
    return $count
}

function Get-SpecrewClosedIterationIndexPath {
    # Proposal 085: returns the path to the closed-iteration index file.
    # Lives under .specrew/ and is COMMITTED to the repo (not gitignored).
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )
    $resolvedProjectRoot = Resolve-ProjectPath -Path $ProjectRoot
    return Join-Path -Path $resolvedProjectRoot -ChildPath '.specrew\closed-iterations.yml'
}

function Get-SpecrewClosedIterationIndex {
    # Proposal 085: reads .specrew/closed-iterations.yml; returns a hashtable
    # keyed by "<feature>/<iteration>" with values @{ closed_at = '<ISO8601>'; closed_at_source = 'closeout' | $null }.
    # closed_at_source (FR-008) is 'closeout' only on entries iteration closeout wrote; the rest have none.
    # Returns an empty hashtable when the file is missing or empty.
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )
    $indexPath = Get-SpecrewClosedIterationIndexPath -ProjectRoot $ProjectRoot
    $result = @{}
    if (-not (Test-Path -LiteralPath $indexPath -PathType Leaf)) {
        return $result
    }
    $content = Get-Content -LiteralPath $indexPath -Raw -Encoding UTF8
    if ([string]::IsNullOrWhiteSpace($content)) {
        return $result
    }
    # Lightweight YAML parser: lines like
    #   - feature: 034
    #     iteration: 001
    #     closed_at: 2026-05-22T07:05:00Z
    $current = $null
    foreach ($rawLine in ($content -split "`r?`n")) {
        $line = $rawLine.TrimEnd()
        if ([string]::IsNullOrWhiteSpace($line) -or $line.TrimStart().StartsWith('#')) { continue }
        if ($line -match '^\s*-\s+feature:\s*(.+?)\s*$') {
            if ($null -ne $current -and $current.ContainsKey('feature') -and $current.ContainsKey('iteration')) {
                $key = "$($current['feature'])/$($current['iteration'])"
                $result[$key] = @{ closed_at = $current['closed_at']; closed_at_source = $current['closed_at_source'] }
            }
            $current = @{ feature = $Matches[1].Trim('"').Trim("'") }
            continue
        }
        if ($null -eq $current) { continue }
        if ($line -match '^\s*iteration:\s*(.+?)\s*$') {
            $current['iteration'] = $Matches[1].Trim('"').Trim("'")
            continue
        }
        if ($line -match '^\s*closed_at:\s*(.+?)\s*$') {
            $current['closed_at'] = $Matches[1].Trim('"').Trim("'")
            continue
        }
        if ($line -match '^\s*closed_at_source:\s*(.+?)\s*$') {
            $current['closed_at_source'] = $Matches[1].Trim('"').Trim("'")
            continue
        }
    }
    if ($null -ne $current -and $current.ContainsKey('feature') -and $current.ContainsKey('iteration')) {
        $key = "$($current['feature'])/$($current['iteration'])"
        $result[$key] = @{ closed_at = $current['closed_at']; closed_at_source = $current['closed_at_source'] }
    }
    return $result
}

function Normalize-SpecrewIterationNumber {
    param([AllowNull()][string]$IterationNumber)

    if ($null -eq $IterationNumber) { return $null }
    $trimmed = $IterationNumber.Trim()
    if ([string]::IsNullOrWhiteSpace($trimmed)) { return $trimmed }
    if ($trimmed -match '^\d+$') {
        return ([int]$trimmed).ToString('000')
    }
    return $trimmed
}

function Get-SpecrewLegacyFrozenIterationKeys {
    # The frozen legacy list (FR-007), .specrew/legacy-frozen.yml. Returns its
    # "<feature-dir>/<NNN>" keys; an absent or empty file gives none.
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )
    $path = Join-Path -Path (Resolve-ProjectPath -Path $ProjectRoot) -ChildPath '.specrew\legacy-frozen.yml'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        return @()
    }
    $keys = New-Object System.Collections.Generic.List[string]
    foreach ($rawLine in @(Get-Content -LiteralPath $path -Encoding UTF8)) {
        if ($rawLine -match '^\s*-\s+iteration:\s*(.+?)\s*$') {
            $value = $Matches[1].Trim('"').Trim("'")
            if ($value -match '^(.+)/([^/]+)$') {
                $keys.Add(('{0}/{1}' -f $Matches[1], (Normalize-SpecrewIterationNumber -IterationNumber $Matches[2]))) | Out-Null
            }
        }
    }
    return $keys.ToArray()
}

function Get-SpecrewIterationStatusValue {
    # The state.md "Iteration Status" value (FR-008a), lower-cased, without markdown backticks.
    # Returns '' when state.md or the field is missing.
    param(
        [Parameter(Mandatory = $true)]
        [string]$StatePath
    )
    if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) {
        return ''
    }
    foreach ($line in @(Get-Content -LiteralPath $StatePath -Encoding UTF8)) {
        if ($line -match '^\s*\*\*Iteration Status\*\*\s*:\s*(.*)$') {
            return (($Matches[1] -replace '`', '').Trim()).ToLowerInvariant()
        }
    }
    return ''
}

function Test-SpecrewIterationRulingRecorded {
    # FR-008 (T009): true when state.md records a maintainer ruling on the iteration: a `## Disposition`
    # section with a sentence that records the abandonment, by the maintainer's dated ruling, in an affirmative form.
    # 174/007, 197/006, 198/010 and 198/011 record one; an abandonment reason with no Disposition does not.
    param(
        [Parameter(Mandatory = $true)]
        [string]$StatePath
    )
    if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) {
        return $false
    }
    # Iteration 002 review round 2, finding 3: the section is read as Markdown. A code fence's lines are not text and
    # are no heading; any heading (any level) ends the section; HTML comments are removed before the sentences are read.
    $inDisposition = $false
    $fence = $null
    $section = New-Object System.Collections.Generic.List[string]
    # Iteration 002 review round 3, finding-a9d93413b59ece33: HTML comments are removed from the whole page before the
    # headings are read, so a Disposition heading inside a comment opened above it is no heading.
    $pageText = [string](Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8)
    $pageText = [regex]::Replace(($pageText -replace "`r`n?", "`n"), '(?s)<!--.*?-->', '')
    foreach ($line in @($pageText -split "`n")) {
        if ($null -ne $fence) {
            if ($line -match ('^\s{0,3}' + [regex]::Escape($fence) + '\s*$')) { $fence = $null }
            continue
        }
        if ($line -match '^\s{0,3}(?<f>```+|~~~+)') { $fence = $Matches['f']; continue }
        if ($line -match '^#{1,6}\s') {
            if ($inDisposition) { break }
            if ($line -match '^##\s+Disposition\b') {
                # The heading is not read: its date is when the section was written, not a ruling.
                $inDisposition = $true
            }
            continue
        }
        if ($inDisposition) { $section.Add($line) | Out-Null }
    }
    if ($section.Count -eq 0) {
        return $false
    }
    # One sentence must record the abandonment in an affirmative form (maintainer ruling, 2026-11-14: only the
    # listed forms count; a sentence in any other shape - rejected, declined, pending, proposed - is no ruling):
    #   abandoned[ and superseded | , superseded by iteration NNN,][,] by the maintainer's ruling|decision of|on YYYY-MM-DD[ (note)]
    #   [closed as ]abandoned[-superseded] (YYYY-MM-DD, maintainer's ruling|decision)
    # The sentence starts with the abandonment and ends with the ruling's date (or one bracketed note after it).
    $apostrophe = "['’]"
    $date = '\d{4}-\d{2}-\d{2}'
    $byRuling = "by the maintainer(?:$apostrophe" + 's)?\s+(?:ruling|decision)\s+(?:of|on)\s+' + $date
    $bracketed = '\(' + $date + ",\s+maintainer(?:$apostrophe" + 's)?\s+(?:ruling|decision)\)'
    # Iteration 002 review round 2, finding 3: the one bracketed note after the date is a listed form - where the
    # ruling was given, "(at ...)" - and never a word that denies or conditions it. The date is a real date, not later
    # than tomorrow (UTC, so a ruling typed late on the maintainer's local day still reads).
    $note = '\(at\s[^)]*\)'
    $affirmative = '^(?:closed as\s+)?abandoned(?:-superseded)?(?:,?\s+(?:and\s+)?superseded(?:\s+by\s+iteration\s+\d+)?)?,?\s+(?:' + $byRuling + '|' + $bracketed + ')(?:\s*' + $note + ')?$'
    $denies = '\b(?:not|no|never|pending|withdrawn|revoked|reversed|rejected|unconfirmed|awaiting|proposed|draft|if|unless|once|until|subject)\b'
    $latest = [datetime]::UtcNow.Date.AddDays(1)
    $text = ((([regex]::Replace(($section -join "`n"), '(?s)<!--.*?-->', ' ')) -replace '\s+', ' ') -replace '\*', '').ToLowerInvariant()
    foreach ($sentence in @($text -split '[.;!?](?:\s+|$)')) {
        $candidate = $sentence.Trim()
        if ($candidate -notmatch $affirmative) { continue }
        $noteText = [regex]::Match($candidate, '\([^)]*\)\s*$').Value
        if ($noteText -and $noteText -notmatch ('^\(' + $date) -and $noteText -match $denies) { continue }
        $dateOk = $true
        foreach ($d in [regex]::Matches($candidate, $date)) {
            $parsed = [datetime]::MinValue
            if (-not [datetime]::TryParseExact($d.Value, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$parsed) -or $parsed -gt $latest) { $dateOk = $false }
        }
        if ($dateOk) { return $true }
    }
    return $false
}

function Test-SpecrewIterationAbandonedByRuling {
    # FR-008 (T009; maintainer, 2026-11-11): state.md says `abandoned` and records the maintainer's ruling.
    # Such an iteration is not held to the plan-status rule (retro.md exists) or the review-verdict rule.
    param(
        [Parameter(Mandatory = $true)]
        [string]$StatePath
    )
    return ((Get-SpecrewIterationStatusValue -StatePath $StatePath) -eq 'abandoned') -and (Test-SpecrewIterationRulingRecorded -StatePath $StatePath)
}

function Test-SpecrewClosedCheckApplies {
    # FR-008 (T009): a check that judges closed iterations declares the date it shipped (`since`). It judges
    # an iteration only when iteration closeout stamped its index entry (closed_at_source: closeout) with a
    # closed_at on or after that date. An entry without the stamp (the 2026-08-06 rebuild and every older
    # one), or no entry, has no trusted closure date; that history is covered by the frozen list.
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$ClosedIndex,

        [Parameter(Mandatory = $true)]
        [string]$Feature,

        [Parameter(Mandatory = $true)]
        [string]$Iteration,

        [Parameter(Mandatory = $true)]
        [datetime]$Since
    )
    $key = '{0}/{1}' -f $Feature, (Normalize-SpecrewIterationNumber -IterationNumber $Iteration)
    if (-not $ClosedIndex.ContainsKey($key)) {
        return $false
    }
    # Read by key, not by property: an index from an older reader has no closed_at_source key, and under
    # strict mode a missing key read as a property throws. A missing key means no stamp.
    $entry = $ClosedIndex[$key]
    if ($entry -isnot [System.Collections.IDictionary] -or -not $entry.Contains('closed_at_source') -or [string]$entry['closed_at_source'] -ne 'closeout') {
        return $false
    }
    $closedAt = [datetimeoffset]::MinValue
    $styles = [System.Globalization.DateTimeStyles]::AssumeUniversal
    if (-not $entry.Contains('closed_at') -or -not [datetimeoffset]::TryParse([string]$entry['closed_at'], [System.Globalization.CultureInfo]::InvariantCulture, $styles, [ref]$closedAt)) {
        return $false
    }
    return ($closedAt.UtcDateTime.Date -ge $Since.Date)
}

function Test-SpecrewIterationClosed {
    # THE definition of a closed iteration (FR-008a), used by the validator's closed
    # filter, the dashboard check and the dashboard renderer.
    #   closed = in .specrew/closed-iterations.yml (Proposal 085), or state.md Iteration Status
    #            `complete`, or `abandoned` with the maintainer's ruling recorded (Test-SpecrewIterationRulingRecorded,
    #            T026), or a status that claims closure (Test-SpecrewClosureClaimStatus:
    #            the validator's own claim words, in one of the listed affirmative forms);
    #   an entry of .specrew/legacy-frozen.yml is never closed (frozen: judged by no check, FR-007);
    #   a review verdict never makes an iteration closed, and the old state.md text heuristic decides
    #   nothing here.
    # -ClosedIndex / -FrozenKeys let a caller that loops over many iterations read each file once.
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$Feature,

        [Parameter(Mandatory = $true)]
        [string]$Iteration,

        [AllowNull()]
        [hashtable]$ClosedIndex,

        [AllowNull()]
        [AllowEmptyCollection()]
        [string[]]$FrozenKeys
    )
    $normalizedIteration = Normalize-SpecrewIterationNumber -IterationNumber $Iteration
    $key = "$Feature/$normalizedIteration"

    $frozen = if ($PSBoundParameters.ContainsKey('FrozenKeys') -and $null -ne $FrozenKeys) { $FrozenKeys } else { @(Get-SpecrewLegacyFrozenIterationKeys -ProjectRoot $ProjectRoot) }
    if ($frozen -contains $key) {
        return $false
    }

    $index = if ($null -ne $ClosedIndex) { $ClosedIndex } else { Get-SpecrewClosedIterationIndex -ProjectRoot $ProjectRoot }
    if ($index.ContainsKey($key)) {
        return $true
    }

    $statePath = Join-Path -Path (Resolve-ProjectPath -Path $ProjectRoot) -ChildPath ('specs\{0}\iterations\{1}\state.md' -f $Feature, $Iteration)
    $status = Get-SpecrewIterationStatusValue -StatePath $statePath
    if ($status -eq 'abandoned') {
        # T026: abandoned is closed only with the maintainer's ruling recorded in state.md's
        # Disposition section. An abandonment reason alone is the agent's account, not a ruling.
        return (Test-SpecrewIterationRulingRecorded -StatePath $statePath)
    }
    return (($status -eq 'complete') -or (Test-SpecrewClosureClaimStatus -IterationStatus $status))
}

function Test-SpecrewClosureClaimStatus {
    # FR-008a: true when an Iteration Status claims closure in an affirmative form (maintainer ruling,
    # 2026-11-14: only the listed forms count, so "not closed", "to be closed", "may be closed" and "closed? no"
    # are no claims, without a list of the words that make them so). Each clause - the status split at '.' or ';'
    # followed by a space, or at a spaced dash - is read on its own, and one clause must be, in full:
    #   <claim>[ via|by|on|at|after|with ...]
    #   [the ][feature NNN ]iteration[ NNN][ is| was| has been][ formally] <claim>[ via|by|on|at|after|with ...]
    # where <claim> is "closed", "closeout complete", "iteration-closeout complete" or "closure complete".
    # A status written before the closed index existed ("iteration closed on 2026-05-13 via ...") still reads
    # closed; every status in this repository reads as it did before the ruling.
    # Test-ClosedIterationStatus itself is unchanged; its other caller (the closeout-evidence check) keeps
    # reading any claim word, so a "not closed" status is still checked for closeout evidence there.
    param([AllowNull()][string]$IterationStatus)

    if ([string]::IsNullOrWhiteSpace($IterationStatus)) {
        return $false
    }
    $claim = '(?:closed|(?:iteration-)?closeout complete|closure complete)'
    $tail = '(?:\s+(?:via|by|on|at|after|with)\b.*)?'
    $forms = @(
        ('^' + $claim + $tail + '$'),
        ('^(?:the\s+)?(?:feature\s+\d+\s+)?iteration(?:\s+\d+)?\s+(?:(?:is|was|has been)\s+)?(?:formally\s+)?' + $claim + $tail + '$')
    )
    foreach ($clause in @($IterationStatus.ToLowerInvariant() -split '[.;](?:\s+|$)|\s+[-–—]\s+')) {
        $text = $clause.Trim()
        foreach ($form in $forms) {
            if ($text -match $form) {
                return $true
            }
        }
    }
    return $false
}

function Add-SpecrewClosedIterationEntry {
    # Proposal 085: appends a {feature, iteration, closed_at} entry to the index.
    # Its one caller is the iteration-closeout approval, so the entry carries closed_at_source: closeout
    # (FR-008): closed_at is the real closure time. -RebuildClosedIndex writes entries without it.
    # Idempotent: if an entry already exists, no-op. Uses Invoke-WithFileLock to
    # serialize concurrent writes (multi-dev safety).
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$Feature,

        [Parameter(Mandatory = $true)]
        [string]$Iteration,

        [string]$ClosedAt
    )
    $normalizedIteration = Normalize-SpecrewIterationNumber -IterationNumber $Iteration
    if ([string]::IsNullOrWhiteSpace($ClosedAt)) {
        $ClosedAt = (Get-Date -AsUTC -Format 'yyyy-MM-ddTHH:mm:ssZ')
    }
    $indexPath = Get-SpecrewClosedIterationIndexPath -ProjectRoot $ProjectRoot
    $indexDir = Split-Path -Parent $indexPath
    if (-not (Test-Path -LiteralPath $indexDir -PathType Container)) {
        $null = New-Item -ItemType Directory -Path $indexDir -Force
    }

    Invoke-WithFileLock -Path $indexPath -ScriptBlock {
        $existing = Get-SpecrewClosedIterationIndex -ProjectRoot $ProjectRoot
        $key = "$Feature/$normalizedIteration"
        if ($existing.ContainsKey($key)) {
            return
        }
        $newEntryLines = @(
            "  - feature: $Feature",
            "    iteration: $normalizedIteration",
            "    closed_at: $ClosedAt",
            "    closed_at_source: closeout"
        )
        $needsHeader = -not (Test-Path -LiteralPath $indexPath -PathType Leaf) -or [string]::IsNullOrWhiteSpace((Get-Content -LiteralPath $indexPath -Raw -Encoding UTF8))
        if ($needsHeader) {
            $header = @(
                '# Specrew closed-iteration index (Proposal 085).',
                '# Append-only. Append at iteration-closeout boundary via Add-SpecrewClosedIterationEntry.',
                '# Regenerate from state.md walk via: validate-governance.ps1 -RebuildClosedIndex',
                'closed:'
            )
            $combined = ($header + $newEntryLines) -join [Environment]::NewLine
            Set-Content -LiteralPath $indexPath -Value $combined -Encoding UTF8
        }
        else {
            Add-Content -LiteralPath $indexPath -Value ($newEntryLines -join [Environment]::NewLine) -Encoding UTF8
        }
    }
}

function Get-SpecrewClosedIterationFromStateFile {
    # Proposal 085: heuristic detector — given a state.md path, returns
    # @{ feature, iteration, closed_at } if the iteration is closed, else $null.
    # Closed signals: phase=feature-closeout|iteration-closeout, or status=complete,
    # or body contains 'RETRO COMPLETE'.
    param(
        [Parameter(Mandatory = $true)]
        [string]$StatePath
    )
    if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) { return $null }
    $content = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8
    $isClosed = $false
    if ($content -match 'Current Phase[*\s]*:\s*(feature-closeout|iteration-closeout|complete|closed)') { $isClosed = $true }
    elseif ($content -match 'RETRO COMPLETE') { $isClosed = $true }
    elseif ($content -match '\bStatus[*\s]*:\s*complete\b') { $isClosed = $true }
    elseif ($content -match 'iteration[\s-]*closed\b') { $isClosed = $true }
    elseif ($content -match 'Retrospective complete') { $isClosed = $true }
    if (-not $isClosed) { return $null }

    # Path pattern: specs/<feature>/iterations/<iteration>/state.md
    # Use a portable separator pattern. Resolve to absolute paths to be safe.
    $normalized = $StatePath -replace '\\', '/'
    if ($normalized -notmatch 'specs/([^/]+)/iterations/([^/]+)/state\.md$') { return $null }
    $feature = $Matches[1]
    $iteration = Normalize-SpecrewIterationNumber -IterationNumber $Matches[2]
    # Strip leading numeric prefix from feature (e.g., "034-validator-memoization" → keep full slug)
    return @{ feature = $feature; iteration = $iteration; closed_at = (Get-Date -AsUTC -Format 'yyyy-MM-ddTHH:mm:ssZ') }
}

function Get-ValidatorCodeHash {
    # Proposal 086 Pillar 1: SHA256 hash of validator scripts + governance config
    # files. Per Copilot review on PR #594: governance config files (e.g.,
    # .specrew/iteration-config.yml) are included because rules invoked by
    # validator depend on them. Without folding them into the hash, changing
    # those files would yield stale cache hits.
    #
    # Validator scripts must exist (return $null otherwise). Governance config
    # files are optional — missing files contribute the literal 'missing' marker,
    # which is still deterministic and shifts when the file appears/disappears.
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )
    $resolvedProjectRoot = Resolve-ProjectPath -Path $ProjectRoot
    $hashSources = @(
        (Join-Path -Path $resolvedProjectRoot -ChildPath 'extensions\specrew-speckit\scripts\validate-governance.ps1'),
        (Join-Path -Path $resolvedProjectRoot -ChildPath 'extensions\specrew-speckit\scripts\shared-governance.ps1'),
        (Join-Path -Path $resolvedProjectRoot -ChildPath '.specrew\iteration-config.yml'),
        (Join-Path -Path $resolvedProjectRoot -ChildPath '.specrew\config.yml'),
        (Join-Path -Path $resolvedProjectRoot -ChildPath '.specrew\constitution.md'),
        (Join-Path -Path $resolvedProjectRoot -ChildPath '.specrew\role-assignments.yml'),
        (Join-Path -Path $resolvedProjectRoot -ChildPath '.specrew\roadmap.yml'),
        (Join-Path -Path $resolvedProjectRoot -ChildPath '.squad\identity\wisdom.md')
    )

    $validatorPath = $hashSources[0]
    $sharedPath = $hashSources[1]
    if (-not (Test-Path -LiteralPath $validatorPath -PathType Leaf) -or
        -not (Test-Path -LiteralPath $sharedPath -PathType Leaf)) {
        return $null
    }

    $componentHashes = New-Object System.Collections.Generic.List[string]
    foreach ($source in $hashSources) {
        if (Test-Path -LiteralPath $source -PathType Leaf) {
            $null = $componentHashes.Add((Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash)
        }
        else {
            $null = $componentHashes.Add('missing')
        }
    }
    $combinedHashInput = $componentHashes -join ':'
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($combinedHashInput)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hashBytes = $sha.ComputeHash($bytes)
        return -join ($hashBytes | ForEach-Object { $_.ToString('x2') })
    }
    finally {
        $sha.Dispose()
    }
}

function Get-ValidatorCacheKey {
    # Proposal 086 Pillar 1: computes the cache key for a given iteration path.
    # Key = SHA256(iteration content hash + validator code hash). Iteration content
    # hash is composed from SHA256 of every regular file under the iteration
    # directory. Validator code hash invalidates the whole cache when scripts
    # change, so we fold it into the per-iteration key for transparency.
    param(
        [Parameter(Mandatory = $true)]
        [string]$IterationPath,

        [Parameter(Mandatory = $true)]
        [string]$ValidatorCodeHash
    )

    if (-not (Test-Path -LiteralPath $IterationPath -PathType Container)) {
        return $null
    }

    $files = @(Get-ChildItem -LiteralPath $IterationPath -Recurse -File -ErrorAction SilentlyContinue | Sort-Object FullName)
    if ($files.Count -eq 0) {
        $contentHash = 'empty'
    }
    else {
        $perFileHashes = New-Object System.Collections.Generic.List[string]
        foreach ($file in $files) {
            try {
                $fileHash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
                $relPath = $file.FullName.Substring($IterationPath.Length).TrimStart('\','/')
                $null = $perFileHashes.Add(("{0}:{1}" -f $relPath, $fileHash))
            }
            catch {
                # Skip unreadable files
            }
        }
        $combined = ($perFileHashes -join "`n")
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($combined)
        $sha = [System.Security.Cryptography.SHA256]::Create()
        try {
            $hashBytes = $sha.ComputeHash($bytes)
            $contentHash = -join ($hashBytes | ForEach-Object { $_.ToString('x2') })
        }
        finally {
            $sha.Dispose()
        }
    }

    $keyInput = "$contentHash`:$ValidatorCodeHash"
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($keyInput)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hashBytes = $sha.ComputeHash($bytes)
        return -join ($hashBytes | ForEach-Object { $_.ToString('x2') })
    }
    finally {
        $sha.Dispose()
    }
}

function Get-ValidatorCacheEntry {
    # Proposal 086 Pillar 1: returns the cached entry for the given key, or $null
    # if absent. The entry shape is { errors: @(...), validated_at: '...' }.
    #
    # Per Copilot review on PR #594: this function is READ-ONLY. It does NOT
    # update last_access_at or rewrite the cache file. Concurrent reads from
    # parallel validator runs would corrupt the cache if we wrote on read.
    # LRU eviction bookkeeping uses validated_at (write timestamp) on Set; that
    # gives us "least-recently-validated" semantics which is functionally
    # equivalent for our use case (we re-validate cache misses, so "validated"
    # tracks usage).
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$CacheKey
    )

    $cachePath = Get-ValidatorCachePath -ProjectRoot $ProjectRoot
    if (-not (Test-Path -LiteralPath $cachePath -PathType Leaf)) {
        return $null
    }

    try {
        $cache = Get-Content -LiteralPath $cachePath -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 10
    }
    catch {
        return $null
    }

    if ($null -eq $cache -or -not $cache.ContainsKey('entries')) {
        return $null
    }

    if (-not $cache['entries'].ContainsKey($CacheKey)) {
        return $null
    }

    return $cache['entries'][$CacheKey]
}

function Set-ValidatorCacheEntry {
    # Proposal 086 Pillar 1: writes an entry to the cache file with LRU eviction
    # at 500 entries. Creates .specrew/.cache/ if missing.
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$CacheKey,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]]$Errors,

        [Parameter(Mandatory = $true)]
        [string]$ValidatorCodeHash
    )

    $cachePath = Get-ValidatorCachePath -ProjectRoot $ProjectRoot
    $cacheDir = Split-Path -Parent $cachePath
    if (-not (Test-Path -LiteralPath $cacheDir -PathType Container)) {
        $null = New-Item -ItemType Directory -Path $cacheDir -Force
    }

    # Proposal 084: file lock protects concurrent writes from parallel subprocesses.
    # Read → mutate → write happens atomically inside the lock so no entries get lost.
    # Reuses the existing Invoke-WithFileLock helper (defined earlier in this file).
    Invoke-WithFileLock -Path $cachePath -ScriptBlock {
        $cache = $null
        if (Test-Path -LiteralPath $cachePath -PathType Leaf) {
            try {
                $cache = Get-Content -LiteralPath $cachePath -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 10
            }
            catch {
                $cache = $null
            }
        }
        if ($null -eq $cache) {
            $cache = @{
                schema             = 'v1'
                validator_code_hash = $ValidatorCodeHash
                entries            = @{}
            }
        }

        if (-not $cache.ContainsKey('validator_code_hash') -or $cache['validator_code_hash'] -ne $ValidatorCodeHash) {
            $cache = @{
                schema             = 'v1'
                validator_code_hash = $ValidatorCodeHash
                entries            = @{}
            }
        }

        $now = (Get-Date -AsUTC -Format 'yyyy-MM-ddTHH:mm:ss.fffZ')
        $cache['entries'][$CacheKey] = @{
            errors       = @($Errors)
            validated_at = $now
        }

        # LRU eviction at 500 entries (validated_at write timestamp as LRU key per Copilot review PR #594)
        if ($cache['entries'].Keys.Count -gt 500) {
            $sortedKeys = $cache['entries'].GetEnumerator() | Sort-Object { $_.Value['validated_at'] } | Select-Object -ExpandProperty Key
            $excess = $cache['entries'].Keys.Count - 500
            for ($i = 0; $i -lt $excess; $i++) {
                $null = $cache['entries'].Remove($sortedKeys[$i])
            }
        }

        try {
            ConvertTo-Json -InputObject $cache -Depth 10 | Set-Content -LiteralPath $cachePath -Encoding UTF8
        }
        catch {
            # Cache write failure is non-fatal — validation continues
        }
    }
}

function Get-SpecrewCanonicalBoundaryTypes {
    # Canonical Specrew boundary types per scripts/internal/sync-boundary-state.ps1
    # ValidateSet. Used by Test-SessionStateBoundaryCanonical (Proposal 090) to
    # detect non-canonical strings like 'feature-closed' or 'iteration-closed'
    # that the Crew has been writing into state files when bypassing the canonical
    # Invoke-SpecrewBoundaryStateSync script.
    return @('specify', 'clarify', 'plan', 'tasks', 'before-implement', 'review-signoff', 'retro', 'iteration-closeout', 'feature-closeout')
}

function Get-SpecrewClosureBoundaryTypes {
    # Subset of canonical boundary types that mark feature closure (terminal/inactive
    # state). When session_state_active=true is combined with any of these, the
    # state files are in a contradictory state and the canonical sync was bypassed.
    # Note: 'iteration-closeout' is NOT in this set because the FEATURE remains
    # active across iteration closeouts (only feature-closeout sets active=false
    # per sync-boundary-state.ps1 line 253).
    return @('feature-closeout')
}

function Get-SpecrewBoundaryOrder {
    return @(Get-SpecrewCanonicalBoundaryTypes)
}

function Get-SpecrewBoundaryCycleReset {
    # FEATURE 202 T011 (FR-026, B4F-109): THE ONE CYCLE-RESET RULE. The canonical order is linear, but the lifecycle
    # loops twice: iterations loop inside a feature, and features follow one another in a project. Read as a plain
    # order, both look like a move backward. The rule lived in two copies (the pending-crossing deriver and the
    # authorization writer), and both knew only the iteration loop - so 202's specify, after 199's authorized
    # feature-closeout, opened no crossing and the writer refused it as backward. 202 had to be recorded out of band.
    #   - iteration: the last authorized boundary is iteration-closeout and the working boundary is plan or later,
    #     up to it. The new cycle's first ask is iteration-closeout -> plan.
    #   - feature: the last authorized boundary is feature-closeout and the working boundary is specify or later,
    #     for a different feature. The new cycle's first ask is feature-closeout -> specify. A re-sync of the SAME
    #     feature is never a reset; a closed feature the ledger did not name (a legacy entry) cannot be shown to be
    #     the same feature, and a closed feature does not specify again, so it counts as different.
    [OutputType([pscustomobject])]
    param(
        [AllowNull()][string]$LastAuthorizedBoundary,
        [AllowNull()][string]$WorkingBoundary,
        [AllowNull()][string]$ClosedFeatureRef,
        [AllowNull()][string]$WorkingFeatureRef
    )
    $none = [pscustomobject]@{ IsReset = $false; Kind = ''; FromBoundary = $null; ToBoundary = $null; IsMultiBoundaryGap = $false }
    if ([string]::IsNullOrWhiteSpace($LastAuthorizedBoundary) -or [string]::IsNullOrWhiteSpace($WorkingBoundary)) { return $none }
    $order = @(Get-SpecrewBoundaryOrder)
    $last = Normalize-SpecrewCanonicalBoundaryType -Boundary $LastAuthorizedBoundary
    $working = Normalize-SpecrewCanonicalBoundaryType -Boundary $WorkingBoundary
    $lastIdx = [Array]::IndexOf($order, $last)
    $workingIdx = [Array]::IndexOf($order, $working)
    if ($lastIdx -lt 0 -or $workingIdx -lt 0) { return $none }
    if ($last -eq 'iteration-closeout') {
        $planIdx = [Array]::IndexOf($order, 'plan')
        if ($workingIdx -ge $planIdx -and $workingIdx -le $lastIdx) {
            return [pscustomobject]@{ IsReset = $true; Kind = 'iteration'; FromBoundary = 'iteration-closeout'; ToBoundary = 'plan'; IsMultiBoundaryGap = ($workingIdx -gt $planIdx) }
        }
    }
    if ($last -eq 'feature-closeout') {
        $specifyIdx = [Array]::IndexOf($order, 'specify')
        $sameFeature = -not [string]::IsNullOrWhiteSpace($ClosedFeatureRef) -and -not [string]::IsNullOrWhiteSpace($WorkingFeatureRef) -and
            ((Split-Path -Leaf $ClosedFeatureRef) -ceq (Split-Path -Leaf $WorkingFeatureRef))
        if (-not $sameFeature -and $workingIdx -ge $specifyIdx -and $workingIdx -lt $lastIdx) {
            return [pscustomobject]@{ IsReset = $true; Kind = 'feature'; FromBoundary = 'feature-closeout'; ToBoundary = 'specify'; IsMultiBoundaryGap = ($workingIdx -gt $specifyIdx) }
        }
    }
    return $none
}

function Get-SpecrewClosedFeatureRef {
    # The feature whose feature-closeout was authorized most recently, from the ledger's own entry (new entries carry
    # feature_ref, 202 T011). $null for a legacy entry that does not name it - never inferred from other state.
    [OutputType([string])]
    param([AllowNull()]$VerdictHistory)
    $entries = @($VerdictHistory)
    for ($i = $entries.Count - 1; $i -ge 0; $i--) {
        $entry = ConvertTo-SpecrewBoundaryMap -Value $entries[$i]
        if ($null -eq $entry) { continue }
        if ((Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$entry['to_boundary'])) -ne 'feature-closeout') { continue }
        if ($entry.Contains('feature_ref') -and -not [string]::IsNullOrWhiteSpace([string]$entry['feature_ref'])) { return [string]$entry['feature_ref'] }
        return $null
    }
    return $null
}

function Get-SpecrewPendingBoundaryCrossing {
    # Derive the ONE boundary crossing the human can authorize next from the authoritative cursor state.
    # `intake` is marker-only: it names the pre-specify side of the first rendered verdict marker, but it is not
    # persisted as a canonical lifecycle boundary.
    [OutputType([pscustomobject])]
    param(
        [AllowNull()]
        [string]$LastAuthorizedBoundary,

        [AllowNull()]
        [string]$WorkingBoundary,

        # 202 T011: the features either side of a feature-closeout, for the one cycle-reset rule. Callers that do not
        # know them pass nothing, and an unnamed closed feature counts as a different one (see the rule).
        [AllowNull()][string]$ClosedFeatureRef,
        [AllowNull()][string]$WorkingFeatureRef
    )

    $result = [pscustomobject]@{
        HasPendingVerdict         = $false
        LastAuthorizedBoundary    = $null
        WorkingBoundary           = $null
        PendingFromBoundary       = $null
        PendingToBoundary         = $null
        PendingFromMarkerBoundary = $null
        PendingToMarkerBoundary   = $null
        IsFirstBoundary           = $false
        IsMultiBoundaryGap        = $false
    }

    try {
        if ([string]::IsNullOrWhiteSpace($WorkingBoundary)) { return $result }

        $order = @(Get-SpecrewBoundaryOrder)
        $workingCanonical = Normalize-SpecrewCanonicalBoundaryType -Boundary $WorkingBoundary
        $lastAuthCanonical = if ([string]::IsNullOrWhiteSpace($LastAuthorizedBoundary)) { $null } else { Normalize-SpecrewCanonicalBoundaryType -Boundary $LastAuthorizedBoundary }

        $result.WorkingBoundary = $workingCanonical
        $result.LastAuthorizedBoundary = $lastAuthCanonical

        $workingIdx = [Array]::IndexOf($order, $workingCanonical)
        $authIdx = if ([string]::IsNullOrWhiteSpace($lastAuthCanonical)) { -1 } else { [Array]::IndexOf($order, $lastAuthCanonical) }
        if ($workingIdx -lt 0) { return $result }

        # ITERATION CYCLE RESET (FR-004 of the hardening feature, field-found 2026-07-11): the canonical order is
        # linear but iterations LOOP - after an authorized `iteration-closeout`, the next
        # iteration re-enters at an earlier-phase boundary (plan/tasks/...). The old
        # `workingIdx -le authIdx` guard read that as "backward", so NO pending artifact was
        # written for any new-cycle crossing and the verdict capture refused with
        # MARKER_CURSOR_MISMATCH (two live instances: this feature's own iteration-002 plan and
        # before-implement). When the cursor sits at iteration-closeout and the working
        # boundary is an earlier-phase crossing, the pending ask is the new cycle's earliest
        # un-authorized boundary, from-side iteration-closeout.
        # 202 T011: the iteration loop and the feature loop, from the one rule (Get-SpecrewBoundaryCycleReset).
        $cycleReset = Get-SpecrewBoundaryCycleReset -LastAuthorizedBoundary $lastAuthCanonical -WorkingBoundary $workingCanonical -ClosedFeatureRef $ClosedFeatureRef -WorkingFeatureRef $WorkingFeatureRef
        if ($workingIdx -le $authIdx -and -not [bool]$cycleReset.IsReset) { return $result }

        if ([bool]$cycleReset.IsReset) {
            $result.HasPendingVerdict = $true
            $result.PendingFromBoundary = [string]$cycleReset.FromBoundary
            $result.PendingToBoundary = [string]$cycleReset.ToBoundary
            $result.PendingFromMarkerBoundary = [string]$cycleReset.FromBoundary
            $result.PendingToMarkerBoundary = [string]$cycleReset.ToBoundary
            $result.IsFirstBoundary = $false
            $result.IsMultiBoundaryGap = [bool]$cycleReset.IsMultiBoundaryGap
            return $result
        }

        $toIdx = $authIdx + 1
        if ($toIdx -lt 0 -or $toIdx -ge $order.Count) { return $result }

        $fromBoundary = if ($authIdx -ge 0) { $order[$authIdx] } else { $null }
        $fromMarkerBoundary = if ($authIdx -ge 0) { $order[$authIdx] } else { 'intake' }
        $toBoundary = $order[$toIdx]

        $result.HasPendingVerdict = $true
        $result.PendingFromBoundary = $fromBoundary
        $result.PendingToBoundary = $toBoundary
        $result.PendingFromMarkerBoundary = $fromMarkerBoundary
        $result.PendingToMarkerBoundary = $toBoundary
        $result.IsFirstBoundary = ($authIdx -lt 0)
        $result.IsMultiBoundaryGap = (($workingIdx - $authIdx) -gt 1)
    }
    catch { $null = $_ }

    return $result
}

function Normalize-SpecrewCanonicalBoundaryType {
    param([AllowNull()][string]$Boundary)

    if ([string]::IsNullOrWhiteSpace($Boundary)) {
        return $null
    }

    $normalized = $Boundary.Trim().ToLowerInvariant()
    $normalized = $normalized -replace '\s+', '-'
    $normalized = $normalized -replace '[^a-z0-9\-]+', '-'
    $normalized = $normalized.Trim('-')

    switch -Regex ($normalized) {
        '^specify(?:-boundary)?$' { return 'specify' }
        '^clarify(?:-boundary)?$' { return 'clarify' }
        '^plan(?:ning)?(?:-boundary)?$' { return 'plan' }
        '^tasks?(?:-boundary(?:-entry)?)?$' { return 'tasks' }
        '^before-implement(?:-boundary(?:-entry)?)?$' { return 'before-implement' }
        '^implementation(?:-boundary(?:-entry)?)?$' { return 'before-implement' }
        '^review(?:-boundary)?$' { return 'review-signoff' }
        '^review-signoff(?:-boundary)?$' { return 'review-signoff' }
        '^retro(?:spective)?(?:-boundary)?$' { return 'retro' }
        '^iteration-closeout(?:-boundary)?$' { return 'iteration-closeout' }
        '^feature-closeout(?:-boundary)?$' { return 'feature-closeout' }
        default { return $normalized }
    }
}

function Test-SpecrewCanonicalBoundaryType {
    param([AllowNull()][string]$Boundary)

    $normalized = Normalize-SpecrewCanonicalBoundaryType -Boundary $Boundary
    return (-not [string]::IsNullOrWhiteSpace($normalized) -and $normalized -in (Get-SpecrewCanonicalBoundaryTypes))
}

function Resolve-SpecrewCanonicalBoundaryType {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Boundary,

        [string]$ParameterName = 'Boundary'
    )

    $normalized = Normalize-SpecrewCanonicalBoundaryType -Boundary $Boundary
    if (-not (Test-SpecrewCanonicalBoundaryType -Boundary $normalized)) {
        throw "$ParameterName value '$Boundary' is not a canonical Specrew boundary. Canonical: $((Get-SpecrewCanonicalBoundaryTypes) -join ', ')."
    }

    return $normalized
}

function Get-SpecrewBoundaryEnforcementRecognizedVerdicts {
    param(
        [Parameter(Mandatory = $true)]
        [string]$RequestedBoundary
    )

    $canonicalBoundary = Resolve-SpecrewCanonicalBoundaryType -Boundary $RequestedBoundary -ParameterName 'RequestedBoundary'
    return @(
        "approved for $canonicalBoundary-boundary entry"
        "approved for $canonicalBoundary"
        "rejected for $canonicalBoundary"
        'parked'
    )
}

function Get-SpecrewBoundaryEnforcementSnippet {
    param([AllowNull()][string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return $null
    }

    $normalized = (($Value -replace '\s+', ' ').Trim())
    if ($normalized.Length -le 200) {
        return $normalized
    }

    return $normalized.Substring(0, 200)
}

function Test-SpecrewBoundaryBypassAttemptSnippet {
    param([AllowNull()][string]$Snippet)

    if ([string]::IsNullOrWhiteSpace($Snippet)) {
        return $false
    }

    $normalized = $Snippet.ToLowerInvariant()
    return (
        $normalized -match 'approved\s+for' -or
        $normalized -match '/speckit\.' -or
        $normalized -match '\bcontinue\b' -or
        $normalized -match '\bproceed\b' -or
        $normalized -match '->'
    )
}

function Get-SpecrewStartContextPath {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    return Join-Path (Resolve-ProjectPath -Path $ProjectRoot) '.specrew\start-context.json'
}

function Get-SpecrewStartContextState {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    $path = Get-SpecrewStartContextPath -ProjectRoot $ProjectRoot
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        return [pscustomobject]@{
            Path    = $path
            Exists  = $false
            Schema  = 'v0'
            Context = [ordered]@{}
        }
    }

    $context = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 24
    return [pscustomobject]@{
        Path    = $path
        Exists  = $true
        Schema  = Get-SpecrewStateSchemaVersion -State $context -Path $path
        Context = $context
    }
}

function Get-SpecrewStartContextBoundary {
    # THE CANONICAL v1/v2-tolerant reader for the ACTIVE boundary in start-context.json. v1 stored it at
    # session_state.boundary_type; the v2 schema migration moved it to boundary_enforcement.last_authorized_
    # boundary (a v2 file has NO session_state). Reading only v1 -> $null on a v2 project -> silent no-op
    # (iter-007 real-host dogfood: the navigator never fired + the handover hollowed). This is the ONE home
    # for that logic. The self-contained hot-path providers (refocus / hook-dispatcher / navigator) cannot
    # load shared-governance, so each carries a THIN local mirror; all are pinned identical to this function
    # by tests/continuous-co-review/unit/boundary-reader-conformance.Tests.ps1 (drift fails CI).
    # Accepts a parsed context (PSCustomObject OR hashtable) or a path. Returns $null when absent/unreadable.
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][AllowNull()] $StartContext)
    if ($null -eq $StartContext) { return $null }
    $ctx = $StartContext
    if ($StartContext -is [string]) {
        if (-not (Test-Path -LiteralPath $StartContext -PathType Leaf)) { return $null }
        try { $ctx = Get-Content -LiteralPath $StartContext -Raw -Encoding UTF8 | ConvertFrom-Json } catch { return $null }
    }
    $getp = {
        param($o, $n)
        if ($null -eq $o) { return $null }
        if ($o -is [System.Collections.IDictionary]) { if ($o.Contains($n)) { return $o[$n] } else { return $null } }
        $p = $o.PSObject.Properties[$n]; if ($p) { return $p.Value } else { return $null }
    }
    $b = [string](& $getp (& $getp $ctx 'session_state') 'boundary_type')          # v1
    if (-not [string]::IsNullOrWhiteSpace($b)) { return $b }
    $b = [string](& $getp (& $getp $ctx 'boundary_enforcement') 'last_authorized_boundary')  # v2
    if (-not [string]::IsNullOrWhiteSpace($b)) { return $b }
    return $null
}

function New-SpecrewBoundaryEnforcementState {
    param(
        [AllowNull()]
        [string]$CurrentBoundary,

        [AllowNull()]
        [string]$ProjectRoot
    )

    $normalizedCurrentBoundary = if ([string]::IsNullOrWhiteSpace($CurrentBoundary)) {
        $null
    }
    else {
        Resolve-SpecrewCanonicalBoundaryType -Boundary $CurrentBoundary -ParameterName 'CurrentBoundary'
    }

    return [ordered]@{
        enabled                  = $true
        last_authorized_boundary = $normalizedCurrentBoundary
        pending_next_boundary    = $null
        pending_crossing         = $null
        policy_classes           = Get-SpecrewBoundaryPolicyClassMap -ProjectRoot $ProjectRoot
        verdict_history          = @()
        correction_history       = @()
        bypass_history           = @()
    }
}

function ConvertTo-SpecrewBoundaryMap {
    param([AllowNull()]$Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [System.Collections.IDictionary]) { return $Value }
    return ($Value | ConvertTo-Json -Depth 24 | ConvertFrom-Json -AsHashtable -Depth 24)
}

function Get-SpecrewBoundarySha256 {
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Text)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [System.Text.UTF8Encoding]::new($false).GetBytes($Text)
        return ([System.BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '').ToLowerInvariant()
    }
    finally { $sha.Dispose() }
}

function Get-SpecrewBoundaryAuthorizationEntryId {
    # Legacy authorization entries predate stable IDs. Their full immutable evidence tuple is hashed so a
    # correction can name the exact historical fact without editing it. New writers persist the same ID.
    param(
        [Parameter(Mandatory = $true)]$Entry,
        [switch]$Derive
    )
    $map = ConvertTo-SpecrewBoundaryMap -Value $Entry
    if ($null -eq $map) { return $null }
    if (-not $Derive -and $map.Contains('authorization_id') -and [string]$map['authorization_id'] -match '^auth-[0-9a-f]{64}$') {
        return [string]$map['authorization_id']
    }
    $parts = foreach ($field in @('from_boundary', 'to_boundary', 'verdict_text', 'authorizing_human', 'recorded_at', 'auth_commit_hash', 'evidence_source', 'kind')) {
        if (-not $map.Contains($field) -or $null -eq $map[$field]) { ''; continue }
        $value = $map[$field]
        if ($field -eq 'recorded_at') {
            try { ([datetimeoffset]$value).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.fffffffZ', [System.Globalization.CultureInfo]::InvariantCulture) }
            catch { ([string]$value).Trim() }
        }
        elseif ($field -eq 'auth_commit_hash') { ([string]$value).Trim().ToLowerInvariant() }
        elseif ($field -in @('from_boundary', 'to_boundary')) { Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$value) }
        else { [string]$value }
    }
    return ('auth-{0}' -f (Get-SpecrewBoundarySha256 -Text ($parts -join "`u{001f}")))
}

function Get-SpecrewCrossingOwnerIdentity {
    # FR-032 (iteration 002, T023): the identity a pending crossing is OWNED by - the same `host|session`
    # shape the conformance provider already scopes material-turn attribution to, so one project has one
    # notion of "which actor is this". Resolution order: an explicit -SessionId (the hook path, where the
    # host supplies it), then $env:SPECREW_SESSION_ID, then the SessionStart marker on disk (the sync path,
    # which runs as a child process of the session that started it). No source -> 'unknown', which is a
    # first-class value here, never an error: a host that does not identify sessions must keep working.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [AllowNull()][string]$SessionId,
        [AllowNull()][string]$HostKind
    )
    $session = $SessionId
    $hostName = $HostKind
    if ([string]::IsNullOrWhiteSpace($session) -and -not [string]::IsNullOrWhiteSpace($env:SPECREW_SESSION_ID)) { $session = [string]$env:SPECREW_SESSION_ID }
    # ROUND-2 FINDING `global-marker-misassigns-owner`. session-marker.json is PROJECT-WIDE and
    # last-writer-wins: SessionBootstrapManager rewrites it on every SessionStart. With two sessions in one
    # worktree, session A running boundary sync reads B as the owner; the provider then SUPPRESSES the packet
    # in A - the session that did the work - and DEMANDS it from B. FR-032/SC-019 is not defeated by that, it
    # is INVERTED, and a governance stop lands in the wrong window. The exposed configuration is the one this
    # project runs in.
    #
    # So the marker is trusted for attribution only when it cannot be ambiguous: exactly one live session in
    # this project. With more than one, ownership reads `unknown`, which resolves to indeterminate and renders
    # the demand project-wide - noisy, and the pre-FR-032 behaviour, but never wrong about who owes what.
    # Method rule 12, fail open on the diagnosis and out loud: A WRONG OWNER IS WORSE THAN NO OWNER.
    #
    # This is the sound fallback, not the complete fix. Exact binding means threading a session id from each
    # host's hook into the sync chain, which today carries none at all - no parameter and no env seam.
    # `Set-SpecrewPendingBoundaryCrossingScope` now accepts -SessionId, so a caller that KNOWS its identity
    # binds exactly and never reaches this fallback; wiring the hosts to pass it is beta4.
    if ([string]::IsNullOrWhiteSpace($session)) {
        $liveSessionCount = Get-SpecrewLiveConformanceSessionCount -ProjectRoot $ProjectRoot
        if ($liveSessionCount -gt 1) {
            [Console]::Error.WriteLine(("[specrew-governance] NOTE CROSSING_OWNER_UNKNOWN_CONCURRENT {0} live sessions in this project, so the shared session marker cannot say which one is asking; recording the crossing owner as unknown rather than guessing. The packet renders for every session until one of them is identified." -f $liveSessionCount))
        }
        else {
            try {
                $markerPath = Join-Path (Resolve-ProjectPath -Path $ProjectRoot) '.specrew/runtime/session-marker.json'
                if (Test-Path -LiteralPath $markerPath -PathType Leaf) {
                    $raw = Get-Content -LiteralPath $markerPath -Raw -Encoding UTF8
                    if (-not [string]::IsNullOrWhiteSpace($raw)) {
                        $marker = $raw | ConvertFrom-Json
                        if ($marker -isnot [System.Array]) {
                            if ($null -ne $marker.PSObject.Properties['session_id']) { $session = [string]$marker.session_id }
                            if ([string]::IsNullOrWhiteSpace($hostName) -and $null -ne $marker.PSObject.Properties['host']) { $hostName = [string]$marker.host }
                        }
                    }
                }
            }
            catch { $null = $_ }
        }
    }
    if ([string]::IsNullOrWhiteSpace($session)) { return 'unknown' }
    $safeHost = if ([string]::IsNullOrWhiteSpace($hostName)) { 'unknown' } else { (($hostName -replace '[^a-zA-Z0-9-]+', '-').Trim('-').ToLowerInvariant()) }
    $safeSession = (($session -replace '[^a-zA-Z0-9-]+', '-').Trim('-'))
    if ([string]::IsNullOrWhiteSpace($safeSession)) { return 'unknown' }
    return ('{0}|{1}' -f $safeHost, $safeSession)
}

function Resolve-SpecrewCrossingOwnership {
    # FR-032 (T023): ownership resolves to exactly THREE states, and only one of them suppresses the demand.
    #
    #   owner-matches       -> this session recorded the arrival; it owes the packet.
    #   owner-differs       -> a DIFFERENT, identified session owns it; this one gets one informational line.
    #   owner-indeterminate -> no session id on this host, or a recorded owner this session cannot be
    #                          compared against (the owner resumed or compacted into a new id). The demand
    #                          RENDERS, plus one sentence saying ownership could not be confirmed.
    #
    # Indeterminate fails OPEN by construction (method rule 12, maintainer ruling 2026-08-29): a session must
    # never be locked out of its own crossing by an identity it cannot prove - that turns a diagnosis gap into
    # an outage, which is worse than the defect being fixed.
    [CmdletBinding()]
    param(
        [AllowNull()][string]$RecordedOwner,
        [AllowNull()][string]$CurrentOwner
    )
    $recorded = if ([string]::IsNullOrWhiteSpace($RecordedOwner)) { '' } else { $RecordedOwner.Trim() }
    $current = if ([string]::IsNullOrWhiteSpace($CurrentOwner)) { '' } else { $CurrentOwner.Trim() }
    $result = [pscustomobject]@{ State = 'owner-indeterminate'; RecordedOwner = $recorded; CurrentOwner = $current; DemandRenders = $true; Note = $null }
    if ([string]::IsNullOrWhiteSpace($recorded) -or $recorded -eq 'unknown') {
        $result.Note = 'This crossing was recorded without a session identity, so this demand may have reached a session that did not produce the work.'
        return $result
    }
    if ([string]::IsNullOrWhiteSpace($current) -or $current -eq 'unknown') {
        $result.Note = 'This host does not identify sessions here, so ownership could not be confirmed and this demand may have reached a session that did not produce the work.'
        return $result
    }
    if ($recorded -ceq $current) {
        $result.State = 'owner-matches'
        return $result
    }
    # Same host, different session id: a resumed or compacted session comes back with a new id, and it must
    # not be locked out of its own crossing. Only a DIFFERENT HOST, or a live sibling on the same host, is a
    # confident mismatch. The host prefix is the part that survives a resume.
    $recordedHost = ($recorded -split '\|', 2)[0]
    $currentHost = ($current -split '\|', 2)[0]
    if ($recordedHost -ceq $currentHost -and (Test-SpecrewCrossingOwnerSessionLive -Owner $recorded) -eq $false) {
        $result.Note = ("The session that recorded this crossing ({0}) is not answering here - it may have resumed or compacted into a new identity - so ownership could not be confirmed." -f $recorded)
        return $result
    }
    $result.State = 'owner-differs'
    $result.DemandRenders = $false
    $result.Note = ("A crossing is pending, owed by session '{0}'; this session owes nothing for it." -f $recorded)
    return $result
}

function Get-SpecrewLiveConformanceSessionCount {
    # How many DISTINCT sessions have been active in this project inside the liveness window.
    #
    # The conformance provider touches `.specrew/runtime/conformance-sessions/<sha256(owner)>` for the
    # session it runs in, so this directory count is the only per-session signal the project keeps. It
    # answers ONE question - whether the shared, last-writer-wins session marker can be trusted to name the
    # session that is asking. Never WHICH session; only how many.
    [CmdletBinding()]
    param([AllowNull()][string]$ProjectRoot, [int]$MaxAgeMinutes = 180)
    try {
        $root = if ([string]::IsNullOrWhiteSpace($ProjectRoot)) { (Get-Location).Path } else { Resolve-ProjectPath -Path $ProjectRoot }
        $dir = Join-Path $root '.specrew/runtime/conformance-sessions'
        if (-not (Test-Path -LiteralPath $dir -PathType Container)) { return 0 }
        $cutoff = (Get-Date).ToUniversalTime().AddMinutes(-1 * [Math]::Abs($MaxAgeMinutes))
        $live = 0
        foreach ($sessionDir in @(Get-ChildItem -LiteralPath $dir -Directory -ErrorAction SilentlyContinue)) {
            $newest = @(Get-ChildItem -LiteralPath $sessionDir.FullName -File -ErrorAction SilentlyContinue |
                    Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1)
            if ($newest.Count -gt 0 -and $newest[0].LastWriteTimeUtc -ge $cutoff) { $live++ }
        }
        return $live
    }
    catch { return 0 }
}

function Test-SpecrewCrossingOwnerSessionLive {
    # A recorded owner is "live" when its own conformance session state exists and has been touched inside the
    # liveness window. A resumed/compacted session leaves a stale directory behind, so its crossing reads
    # indeterminate (fail open) rather than differs (suppressed) - the difference the maintainer named.
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Owner, [int]$MaxAgeMinutes = 180, [AllowNull()][string]$ProjectRoot)
    if ([string]::IsNullOrWhiteSpace($Owner) -or $Owner -eq 'unknown') { return $false }
    try {
        $root = if ([string]::IsNullOrWhiteSpace($ProjectRoot)) { (Get-Location).Path } else { Resolve-ProjectPath -Path $ProjectRoot }
        $hash = Get-SpecrewBoundarySha256 -Text $Owner
        $dir = Join-Path (Join-Path $root '.specrew/runtime/conformance-sessions') $hash
        if (-not (Test-Path -LiteralPath $dir -PathType Container)) { return $false }
        $newest = @(Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1)
        if ($newest.Count -eq 0) { return $false }
        return ((Get-Date).ToUniversalTime() - $newest[0].LastWriteTimeUtc).TotalMinutes -le $MaxAgeMinutes
    }
    catch { return $false }
}

function New-SpecrewBoundaryCrossingIdentity {
    param(
        [Parameter(Mandatory = $true)][string]$FromBoundary,
        [Parameter(Mandatory = $true)][string]$ToBoundary,
        [Parameter(Mandatory = $true)][string]$BoundaryCommitHash,
        [Parameter(Mandatory = $true)][string]$ArtifactStateId,
        [AllowNull()][string]$WorkingBoundary,
        [AllowNull()][string]$RecordedAt,
        [AllowNull()][string]$Owner,
        # Co-review round 5 (202, FR-026): identity version 2 hashes the crossing's feature too, so two features at the
        # same boundary against the same committed tree are two crossings. A crossing without the version is legacy
        # (the five-field tuple) and still verifies as it was minted.
        [AllowNull()][string]$FeatureRef,
        [AllowNull()][string]$IdentityVersion
    )
    $normalizedFrom = Normalize-SpecrewCanonicalBoundaryType -Boundary $FromBoundary
    $from = if ($normalizedFrom -eq 'intake') { 'intake' } else { Resolve-SpecrewCanonicalBoundaryType -Boundary $FromBoundary -ParameterName 'FromBoundary' }
    $to = Resolve-SpecrewCanonicalBoundaryType -Boundary $ToBoundary -ParameterName 'ToBoundary'
    $working = if ([string]::IsNullOrWhiteSpace($WorkingBoundary)) { $to } else { Resolve-SpecrewCanonicalBoundaryType -Boundary $WorkingBoundary -ParameterName 'WorkingBoundary' }
    $commit = $BoundaryCommitHash.Trim().ToLowerInvariant()
    $artifact = $ArtifactStateId.Trim().ToLowerInvariant()
    if ([string]::IsNullOrWhiteSpace($commit) -or [string]::IsNullOrWhiteSpace($artifact)) { throw 'Boundary commit hash and artifact-state ID are required for a scoped crossing.' }
    $tuple = @($from, $to, $working, $commit, $artifact)
    $feature = if ([string]::IsNullOrWhiteSpace($FeatureRef)) { '' } else { Split-Path -Leaf $FeatureRef.Trim() }
    $versioned = ([string]$IdentityVersion).Trim() -eq '2'
    if ($versioned) {
        if ([string]::IsNullOrWhiteSpace($feature)) { throw 'A version-2 crossing identity names its feature.' }
        $tuple += ('feature:' + $feature)
    }
    elseif (-not [string]::IsNullOrWhiteSpace([string]$IdentityVersion)) { throw "Crossing identity version '$IdentityVersion' is not known." }
    $crossingId = 'crossing-{0}' -f (Get-SpecrewBoundarySha256 -Text ($tuple -join "`u{001f}"))
    $identity = [ordered]@{
        crossing_id          = $crossingId
        from_boundary        = $from
        to_boundary          = $to
        working_boundary     = $working
        boundary_commit_hash = $commit
        artifact_state_kind  = 'git-tree'
        artifact_state_id    = $artifact
        recorded_at          = if ([string]::IsNullOrWhiteSpace($RecordedAt)) { (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') } else { $RecordedAt.Trim() }
        # FR-032 (T023): the OWNER of the pending crossing - the session that recorded the arrival. It is
        # deliberately OUTSIDE the hashed crossing_id: an idempotent re-sync from a different session must
        # produce the same identity (the whole re-mint contract rests on that), so ownership travels beside
        # the identity rather than inside it.
        owner                = if ([string]::IsNullOrWhiteSpace($Owner)) { 'unknown' } else { $Owner.Trim() }
    }
    if ($versioned) { $identity['identity_version'] = '2'; $identity['feature_ref'] = $feature }
    return $identity
}

function Get-SpecrewCrossingIdentityFeatureArgs {
    # The feature inputs a stored crossing was minted with, for a verifier re-deriving its ID: version-2 crossings only.
    # A legacy crossing (no identity_version) re-derives from the five-field tuple, even when it carries a feature_ref.
    param([AllowNull()]$Map)
    if ($null -eq $Map -or -not $Map.Contains('identity_version') -or [string]::IsNullOrWhiteSpace([string]$Map['identity_version'])) { return @{} }
    return @{ IdentityVersion = [string]$Map['identity_version']; FeatureRef = $(if ($Map.Contains('feature_ref')) { [string]$Map['feature_ref'] } else { '' }) }
}

function Get-SpecrewGitArtifactStateId {
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$BoundaryCommitHash
    )
    $commit = $BoundaryCommitHash.Trim()
    $tree = @(& git -C (Resolve-ProjectPath -Path $ProjectRoot) rev-parse --verify ("{0}^{{tree}}" -f $commit) 2>$null)
    if ($LASTEXITCODE -ne 0 -or $tree.Count -ne 1 -or [string]$tree[0] -notmatch '^[0-9a-fA-F]{40,64}$') {
        throw "Boundary commit '$BoundaryCommitHash' does not resolve to one Git tree; scoped verdict state was not written."
    }
    return ([string]$tree[0]).Trim().ToLowerInvariant()
}

function Get-SpecrewEffectiveBoundaryEnforcementState {
    # Corrections invalidate an authorization only for the crossing identity they name. The historical verdict
    # remains in raw verdict_history; readers consume this filtered projection for the active scoped crossing.
    param([Parameter(Mandatory = $true)]$BoundaryEnforcement)
    $raw = ConvertTo-SpecrewBoundaryMap -Value $BoundaryEnforcement
    if ($null -eq $raw) { return $null }
    $pendingCrossing = if ($raw.Contains('pending_crossing')) { ConvertTo-SpecrewBoundaryMap -Value $raw['pending_crossing'] } else { $null }
    $scopeId = if ($null -ne $pendingCrossing -and $pendingCrossing.Contains('crossing_id')) { [string]$pendingCrossing['crossing_id'] } else { $null }
    $invalidated = New-Object 'System.Collections.Generic.HashSet[string]'
    $lastAuthorized = $raw['last_authorized_boundary']
    $pendingNext = $raw['pending_next_boundary']
    $corrections = if ($raw.Contains('correction_history')) { @($raw['correction_history']) } else { @() }
    foreach ($correction in $corrections) {
        $map = ConvertTo-SpecrewBoundaryMap -Value $correction
        if ($null -eq $map -or [string]$map['event_kind'] -ne 'invalidation' -or [string]$map['scope_crossing_id'] -ne $scopeId) { continue }
        [void]$invalidated.Add([string]$map['original_entry_id'])
        $resultState = ConvertTo-SpecrewBoundaryMap -Value $map['resulting_boundary_state']
        if ($null -ne $resultState) {
            if ($resultState.Contains('last_authorized_boundary')) { $lastAuthorized = $resultState['last_authorized_boundary'] }
            if ($resultState.Contains('pending_next_boundary')) { $pendingNext = $resultState['pending_next_boundary'] }
        }
    }
    $effectiveVerdicts = New-Object System.Collections.Generic.List[object]
    foreach ($entry in @($raw['verdict_history'])) {
        $entryId = Get-SpecrewBoundaryAuthorizationEntryId -Entry $entry
        if (-not $invalidated.Contains($entryId)) { $effectiveVerdicts.Add($entry) | Out-Null }
    }
    return [ordered]@{
        enabled                  = [bool]$raw['enabled']
        last_authorized_boundary = $lastAuthorized
        pending_next_boundary    = $pendingNext
        pending_crossing         = $pendingCrossing
        policy_classes           = if ($raw.Contains('policy_classes')) { $raw['policy_classes'] } else { $null }
        verdict_history          = @($effectiveVerdicts.ToArray())
        correction_history       = @($corrections)
        bypass_history           = @($raw['bypass_history'])
    }
}

function Get-SpecrewBoundaryPolicyClassMap {
    param(
        [AllowNull()]
        [string]$ProjectRoot
    )

    $map = [ordered]@{}
    foreach ($boundary in (Get-SpecrewCanonicalBoundaryTypes)) {
        $map[$boundary] = if ([string]::IsNullOrWhiteSpace($ProjectRoot)) {
            'human-judgment-required'
        }
        else {
            Get-SpecrewBoundaryPolicyClass -ProjectRoot $ProjectRoot -Boundary $boundary
        }
    }

    return $map
}

function Test-SpecrewBoundaryEnforcementStateShape {
    param(
        [AllowNull()]
        [object]$BoundaryEnforcement
    )

    $issues = New-Object System.Collections.Generic.List[string]
    if ($null -eq $BoundaryEnforcement) {
        $issues.Add('boundary_enforcement section is missing.') | Out-Null
        return $issues.ToArray()
    }

    $state = if ($BoundaryEnforcement -is [System.Collections.IDictionary]) {
        $BoundaryEnforcement
    }
    else {
        try {
            $BoundaryEnforcement | ConvertTo-Json -Depth 24 | ConvertFrom-Json -AsHashtable -Depth 24
        }
        catch {
            $issues.Add('boundary_enforcement section is not object-shaped.') | Out-Null
            return $issues.ToArray()
        }
    }

    foreach ($requiredKey in @('enabled', 'last_authorized_boundary', 'pending_next_boundary', 'verdict_history', 'bypass_history')) {
        if (-not $state.Contains($requiredKey)) {
            $issues.Add("boundary_enforcement.$requiredKey is missing.") | Out-Null
        }
    }

    if ($issues.Count -gt 0) {
        return $issues.ToArray()
    }

    if ($state['enabled'] -isnot [bool]) {
        $issues.Add('boundary_enforcement.enabled must be a boolean.') | Out-Null
    }

    foreach ($boundaryField in @('last_authorized_boundary', 'pending_next_boundary')) {
        $value = $state[$boundaryField]
        if ($null -ne $value -and -not [string]::IsNullOrWhiteSpace([string]$value)) {
            $normalized = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$value)
            if ($normalized -notin (Get-SpecrewCanonicalBoundaryTypes)) {
                $issues.Add("boundary_enforcement.$boundaryField value '$value' is not canonical.") | Out-Null
            }
        }
    }

    foreach ($arrayField in @('verdict_history', 'bypass_history')) {
        if ($null -eq $state[$arrayField] -or $state[$arrayField] -is [string]) {
            $issues.Add("boundary_enforcement.$arrayField must be an array.") | Out-Null
        }
    }

    if ($state.Contains('policy_classes')) {
        $policyClasses = $state['policy_classes']
        if ($null -eq $policyClasses -or $policyClasses -is [string]) {
            $issues.Add('boundary_enforcement.policy_classes must be an object.') | Out-Null
        }
        else {
            $policyMap = if ($policyClasses -is [System.Collections.IDictionary]) {
                $policyClasses
            }
            else {
                $policyClasses | ConvertTo-Json -Depth 12 | ConvertFrom-Json -AsHashtable -Depth 12
            }

            foreach ($boundary in (Get-SpecrewCanonicalBoundaryTypes)) {
                if (-not $policyMap.Contains($boundary)) {
                    $issues.Add("boundary_enforcement.policy_classes.$boundary is missing.") | Out-Null
                    continue
                }

                $value = [string]$policyMap[$boundary]
                if ($value -notin @('human-judgment-required', 'future-policy')) {
                    $issues.Add("boundary_enforcement.policy_classes.$boundary value '$value' is not recognized.") | Out-Null
                }
            }
        }
    }

    $verdictEntryIds = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($verdict in @($state['verdict_history'])) {
        $verdictMap = if ($verdict -is [System.Collections.IDictionary]) {
            $verdict
        }
        else {
            $verdict | ConvertTo-Json -Depth 12 | ConvertFrom-Json -AsHashtable -Depth 12
        }

        foreach ($field in @('from_boundary', 'to_boundary', 'verdict_text', 'authorizing_human', 'recorded_at', 'auth_commit_hash')) {
            if (-not $verdictMap.Contains($field)) {
                $issues.Add("boundary_enforcement.verdict_history entry is missing '$field'.") | Out-Null
            }
        }

        foreach ($field in @('from_boundary', 'to_boundary')) {
            if ($verdictMap.Contains($field) -and -not [string]::IsNullOrWhiteSpace([string]$verdictMap[$field])) {
                $normalized = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$verdictMap[$field])
                if ($normalized -notin (Get-SpecrewCanonicalBoundaryTypes)) {
                    $issues.Add("boundary_enforcement.verdict_history.$field value '$($verdictMap[$field])' is not canonical.") | Out-Null
                }
            }
        }

        if ($verdictMap.Contains('from_boundary') -and $verdictMap.Contains('to_boundary')) {
            $fromBoundary = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$verdictMap['from_boundary'])
            $toBoundary = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$verdictMap['to_boundary'])
            if (-not [string]::IsNullOrWhiteSpace($fromBoundary) -and $fromBoundary -eq $toBoundary) {
                $issues.Add("boundary_enforcement.verdict_history contains a self-edge '$fromBoundary -> $toBoundary'; a boundary cannot authorize itself.") | Out-Null
            }
        }
        if ($verdictMap.Contains('authorizing_human') -and
            ($verdictMap['authorizing_human'] -isnot [string] -or [string]::IsNullOrWhiteSpace([string]$verdictMap['authorizing_human']))) {
            $issues.Add('boundary_enforcement.verdict_history.authorizing_human must be a non-empty string.') | Out-Null
        }

        if ($verdictMap.Contains('authorization_id') -and [string]$verdictMap['authorization_id'] -notmatch '^auth-[0-9a-f]{64}$') {
            $issues.Add("boundary_enforcement.verdict_history.authorization_id '$($verdictMap['authorization_id'])' is malformed.") | Out-Null
        }
        $derivedVerdictId = Get-SpecrewBoundaryAuthorizationEntryId -Entry $verdictMap -Derive
        [void]$verdictEntryIds.Add($derivedVerdictId)
        if ($verdictMap.Contains('authorization_id') -and [string]$verdictMap['authorization_id'] -match '^auth-[0-9a-f]{64}$' -and [string]$verdictMap['authorization_id'] -ne $derivedVerdictId) {
            $issues.Add('boundary_enforcement.verdict_history.authorization_id does not match its immutable evidence tuple.') | Out-Null
        }
    }

    if ($state.Contains('pending_crossing') -and $null -ne $state['pending_crossing']) {
        $crossingMap = ConvertTo-SpecrewBoundaryMap -Value $state['pending_crossing']
        foreach ($field in @('crossing_id', 'from_boundary', 'to_boundary', 'working_boundary', 'boundary_commit_hash', 'artifact_state_kind', 'artifact_state_id', 'recorded_at')) {
            if (-not $crossingMap.Contains($field) -or [string]::IsNullOrWhiteSpace([string]$crossingMap[$field])) {
                $issues.Add("boundary_enforcement.pending_crossing.$field is missing or blank.") | Out-Null
            }
        }
        if ($crossingMap.Contains('crossing_id') -and [string]$crossingMap['crossing_id'] -notmatch '^crossing-[0-9a-f]{64}$') {
            $issues.Add('boundary_enforcement.pending_crossing.crossing_id is malformed.') | Out-Null
        }
        if ($crossingMap.Contains('artifact_state_kind') -and [string]$crossingMap['artifact_state_kind'] -ne 'git-tree') {
            $issues.Add('boundary_enforcement.pending_crossing.artifact_state_kind must be git-tree.') | Out-Null
        }
        foreach ($field in @('from_boundary', 'to_boundary', 'working_boundary')) {
            $allowedBoundaries = if ($field -eq 'from_boundary') { @('intake') + @(Get-SpecrewCanonicalBoundaryTypes) } else { @(Get-SpecrewCanonicalBoundaryTypes) }
            if ($crossingMap.Contains($field) -and (Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$crossingMap[$field])) -notin $allowedBoundaries) {
                $issues.Add("boundary_enforcement.pending_crossing.$field is not canonical.") | Out-Null
            }
        }
        if (@('crossing_id', 'from_boundary', 'to_boundary', 'working_boundary', 'boundary_commit_hash', 'artifact_state_id') | Where-Object { -not $crossingMap.Contains($_) -or [string]::IsNullOrWhiteSpace([string]$crossingMap[$_]) } | Measure-Object | Select-Object -ExpandProperty Count) {
            # Missing-field issues are already recorded above; do not invoke the identity constructor on them.
        }
        else {
            try {
                $crossingFeatureArgs = Get-SpecrewCrossingIdentityFeatureArgs -Map $crossingMap
                $derivedCrossing = New-SpecrewBoundaryCrossingIdentity -FromBoundary ([string]$crossingMap['from_boundary']) -ToBoundary ([string]$crossingMap['to_boundary']) -WorkingBoundary ([string]$crossingMap['working_boundary']) -BoundaryCommitHash ([string]$crossingMap['boundary_commit_hash']) -ArtifactStateId ([string]$crossingMap['artifact_state_id']) -RecordedAt ([string]$crossingMap['recorded_at']) @crossingFeatureArgs
                if ([string]$derivedCrossing['crossing_id'] -ne [string]$crossingMap['crossing_id']) {
                    $issues.Add('boundary_enforcement.pending_crossing.crossing_id does not match its immutable evidence tuple.') | Out-Null
                }
            }
            catch { $issues.Add("boundary_enforcement.pending_crossing identity is invalid: $($_.Exception.Message)") | Out-Null }
        }
    }

    if ($state.Contains('correction_history')) {
        if ($null -eq $state['correction_history'] -or $state['correction_history'] -is [string]) {
            $issues.Add('boundary_enforcement.correction_history must be an array.') | Out-Null
        }
        else {
            foreach ($correction in @($state['correction_history'])) {
                $correctionMap = ConvertTo-SpecrewBoundaryMap -Value $correction
                if ($null -eq $correctionMap) {
                    $issues.Add('boundary_enforcement.correction_history contains a null entry.') | Out-Null
                    continue
                }
                foreach ($field in @('correction_id', 'event_kind', 'original_entry_id', 'original_entry_identity', 'scope_crossing_id', 'correcting_authority', 'authority_verdict_text', 'authority_auth_commit_hash', 'reason', 'recorded_at', 'scope_identity', 'resulting_boundary_state')) {
                    if (-not $correctionMap.Contains($field) -or $null -eq $correctionMap[$field] -or ($correctionMap[$field] -is [string] -and [string]::IsNullOrWhiteSpace([string]$correctionMap[$field]))) {
                        $issues.Add("boundary_enforcement.correction_history.$field is missing or blank.") | Out-Null
                    }
                }
                if ([string]$correctionMap['correction_id'] -notmatch '^correction-[0-9a-f]{64}$' -or [string]$correctionMap['event_kind'] -ne 'invalidation') {
                    $issues.Add('boundary_enforcement.correction_history identity or event_kind is malformed.') | Out-Null
                }
                if ([string]$correctionMap['original_entry_id'] -notmatch '^auth-[0-9a-f]{64}$' -or [string]$correctionMap['scope_crossing_id'] -notmatch '^crossing-[0-9a-f]{64}$') {
                    $issues.Add('boundary_enforcement.correction_history target identity is malformed.') | Out-Null
                }
                $scopeMap = ConvertTo-SpecrewBoundaryMap -Value $correctionMap['scope_identity']
                $originalMap = ConvertTo-SpecrewBoundaryMap -Value $correctionMap['original_entry_identity']
                $resultMap = ConvertTo-SpecrewBoundaryMap -Value $correctionMap['resulting_boundary_state']
                if ($null -eq $scopeMap -or [string]$scopeMap['crossing_id'] -ne [string]$correctionMap['scope_crossing_id']) {
                    $issues.Add('boundary_enforcement.correction_history.scope_identity does not match scope_crossing_id.') | Out-Null
                }
                if ($null -eq $resultMap -or -not $resultMap.Contains('last_authorized_boundary') -or -not $resultMap.Contains('pending_next_boundary')) {
                    $issues.Add('boundary_enforcement.correction_history.resulting_boundary_state is incomplete.') | Out-Null
                }
                if ($null -eq $originalMap -or [string]$originalMap['authorization_id'] -ne [string]$correctionMap['original_entry_id']) {
                    $issues.Add('boundary_enforcement.correction_history.original_entry_identity does not match original_entry_id.') | Out-Null
                }
                if (-not $verdictEntryIds.Contains([string]$correctionMap['original_entry_id'])) {
                    $issues.Add('boundary_enforcement.correction_history targets an authorization entry that is not present in verdict_history.') | Out-Null
                }
                $expectedCorrectionId = 'correction-{0}' -f (Get-SpecrewBoundarySha256 -Text (@([string]$correctionMap['original_entry_id'], [string]$correctionMap['scope_crossing_id'], 'invalidation') -join "`u{001f}"))
                if ([string]$correctionMap['correction_id'] -ne $expectedCorrectionId) {
                    $issues.Add('boundary_enforcement.correction_history.correction_id does not match its immutable evidence tuple.') | Out-Null
                }
                if ([string]$correctionMap['authority_auth_commit_hash'] -notmatch '^[0-9a-fA-F]{40,64}$') {
                    $issues.Add('boundary_enforcement.correction_history.authority_auth_commit_hash is malformed.') | Out-Null
                }
                if ($null -ne $scopeMap) {
                    try {
                        $scopeFeatureArgs = Get-SpecrewCrossingIdentityFeatureArgs -Map $scopeMap
                        $derivedScope = New-SpecrewBoundaryCrossingIdentity -FromBoundary ([string]$scopeMap['from_boundary']) -ToBoundary ([string]$scopeMap['to_boundary']) -WorkingBoundary ([string]$scopeMap['working_boundary']) -BoundaryCommitHash ([string]$scopeMap['boundary_commit_hash']) -ArtifactStateId ([string]$scopeMap['artifact_state_id']) -RecordedAt ([string]$scopeMap['recorded_at']) @scopeFeatureArgs
                        if ([string]$derivedScope['crossing_id'] -ne [string]$scopeMap['crossing_id']) {
                            $issues.Add('boundary_enforcement.correction_history.scope_identity crossing ID is not derived from its immutable evidence tuple.') | Out-Null
                        }
                    }
                    catch { $issues.Add("boundary_enforcement.correction_history.scope_identity is invalid: $($_.Exception.Message)") | Out-Null }
                }
                if ($null -ne $resultMap -and $resultMap.Contains('last_authorized_boundary')) {
                    $resultBoundary = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$resultMap['last_authorized_boundary'])
                    $authorityVerdict = Parse-SpecrewBoundaryVerdict -VerdictText ([string]$correctionMap['authority_verdict_text'])
                    if ($resultBoundary -notin (Get-SpecrewCanonicalBoundaryTypes) -or -not $authorityVerdict.Authorized -or @($authorityVerdict.Boundaries).Count -ne 1 -or [string]$authorityVerdict.Boundaries[0] -ne $resultBoundary) {
                        $issues.Add('boundary_enforcement.correction_history authority verdict does not explicitly authorize the resulting boundary.') | Out-Null
                    }
                }
            }
        }
    }

    foreach ($bypass in @($state['bypass_history'])) {
        $bypassMap = if ($bypass -is [System.Collections.IDictionary]) {
            $bypass
        }
        else {
            $bypass | ConvertTo-Json -Depth 12 | ConvertFrom-Json -AsHashtable -Depth 12
        }

        foreach ($field in @('session_id', 'reason', 'recorded_at', 'boundary', 'launch_mode', 'agent_response_snippet', 'auth_commit_hash')) {
            if (-not $bypassMap.Contains($field)) {
                $issues.Add("boundary_enforcement.bypass_history entry is missing '$field'.") | Out-Null
            }
        }

        if ($bypassMap.Contains('reason') -and [string]::IsNullOrWhiteSpace([string]$bypassMap['reason'])) {
            $issues.Add('boundary_enforcement.bypass_history.reason cannot be blank.') | Out-Null
        }

        if ($bypassMap.Contains('boundary') -and -not [string]::IsNullOrWhiteSpace([string]$bypassMap['boundary'])) {
            $normalized = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$bypassMap['boundary'])
            if ($normalized -notin (Get-SpecrewCanonicalBoundaryTypes)) {
                $issues.Add("boundary_enforcement.bypass_history.boundary value '$($bypassMap['boundary'])' is not canonical.") | Out-Null
            }
        }

        if ($bypassMap.Contains('agent_response_snippet') -and -not [string]::IsNullOrWhiteSpace([string]$bypassMap['agent_response_snippet']) -and ([string]$bypassMap['agent_response_snippet']).Length -gt 200) {
            $issues.Add('boundary_enforcement.bypass_history.agent_response_snippet must be 200 chars or fewer.') | Out-Null
        }
    }

    return $issues.ToArray()
}

function Get-SpecrewBoundaryEnforcementState {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    $contextState = Get-SpecrewStartContextState -ProjectRoot $ProjectRoot
    $context = $contextState.Context
    $boundaryEnforcement = if ($context.Contains('boundary_enforcement')) { $context['boundary_enforcement'] } else { $null }
    $shapeIssues = @(Test-SpecrewBoundaryEnforcementStateShape -BoundaryEnforcement $boundaryEnforcement)

    return [pscustomobject]@{
        Path           = $contextState.Path
        Exists         = $contextState.Exists
        Schema         = $contextState.Schema
        Context        = $context
        State          = $boundaryEnforcement
        EffectiveState = if ($null -eq $boundaryEnforcement) { $null } else { Get-SpecrewEffectiveBoundaryEnforcementState -BoundaryEnforcement $boundaryEnforcement }
        NeedsMigration = ($contextState.Exists -and $contextState.Schema -in @('v0', 'v1') -and $null -eq $boundaryEnforcement)
        Issues         = $shapeIssues
    }
}

function Select-SpecrewProductSourcePaths {
    # W48 (2026-08-23): PRODUCT SOURCE IS THE CLASSIFIER'S ANSWER MINUS THE MACHINERY SPECREW ITSELF
    # DEPLOYS. Found live on the first downstream firing of the no-code guard: the refusal named
    # `scripts/internal/continuous-co-review/*` - Specrew's own review bundle, refreshed by the human's
    # own `specrew update` - as "product source written without approval". The shared classifier calls
    # those paths source because in the Specrew repository they ARE the product; in a DOWNSTREAM
    # project they are deployed machinery. This is DRIFT-104's blind spot in its fifth consumer, and
    # the fix is the same: the ONE machinery resolver (Get-ContinuousCoReviewMachineryPaths, ladder-
    # loaded from the project's own deployed bundle), never a parallel list. In the Specrew source
    # repository the resolver answers with the source-repo list, so engine code stays product THERE.
    #
    # Fail direction: resolver unavailable -> no exclusion, paths stay product. That direction is safe
    # because deployed-machinery edits are the INTEGRITY markers' jurisdiction, not this filter's -
    # excluding machinery here loses no coverage, and failing to exclude it merely nags, which the
    # named-exemption above it can absorb until the resolver loads.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [AllowEmptyCollection()][object[]]$Paths = @()
    )

    # The paths are git's (diff -z and the status reader): taken as they are, never rewritten (feature 207 round 5 sweep).
    $candidates = @($Paths | ForEach-Object { [string]$_ } |
            Where-Object { -not [string]::IsNullOrEmpty($_) -and (Test-SpecrewReviewAuthorshipSourcePath -Path $_) })
    if ($candidates.Count -eq 0) { return @() }

    if (-not (Get-Command -Name 'Get-ContinuousCoReviewMachineryPaths' -ErrorAction SilentlyContinue)) {
        $resolverPath = $null
        $engineInternal = Get-SpecrewEngineInternalRoot -ProjectRoot $ProjectRoot
        if ($engineInternal) { $resolverPath = Join-Path $engineInternal 'continuous-co-review/worktree-reviewer.ps1' }
        if ($resolverPath -and (Test-Path -LiteralPath $resolverPath -PathType Leaf)) { try { . $resolverPath } catch { $null = $_ } }
    }
    $machineryRoots = @()
    if (Get-Command -Name 'Get-ContinuousCoReviewMachineryPaths' -ErrorAction SilentlyContinue) {
        try {
            $machineryRoots = @(Get-ContinuousCoReviewMachineryPaths -RepoRoot $ProjectRoot |
                    ForEach-Object { (([string]$_).Replace([char]92, [char]47)).Trim('/') } |
                    Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        }
        catch { $machineryRoots = @() }
    }
    if ($machineryRoots.Count -eq 0) { return @($candidates) }

    return @($candidates | Where-Object {
            $path = $_
            $isMachinery = $false
            foreach ($root in $machineryRoots) {
                if ($path -eq $root -or $path.StartsWith($root + '/', [System.StringComparison]::OrdinalIgnoreCase)) { $isMachinery = $true; break }
            }
            -not $isMachinery
        })
}

function Get-SpecrewUnauthorizedSourceDrift {
    # W47 (2026-08-23): THE NO-CODE-WITHOUT-APPROVAL PROMISE, ENFORCED RATHER THAN ASSUMED.
    #
    # On the 2026-08-23 walk a session committed product source (7 files) while
    # last_authorized_boundary was `tasks`, the hardening gate was blocked, and no before-implement
    # crossing had even been minted. Nothing fired: state-advance-without-verdict watches the STATE,
    # and the state never advanced - the session just wrote code where it stood. The gate checks fire
    # at sync time, and a session that never runs the sync never meets them. The flagship guarantee
    # rested on agent compliance alone, and the first weak-model implement walk exposed it.
    #
    # The detector: product source (as the shared classifier defines it - the same one W33 coverage,
    # W34-B authorship, DRIFT-007 staleness and FR-009 records-only already use) that changed since the
    # last authorized boundary's own commit, while that boundary is still pre-implement. Consumed by
    # BOTH the validator (FAIL) and the conformance layer (live refusal), so the same fact is checked
    # at rest and in flight.
    #
    # FAIL-OPEN where the anchor is missing: no enforcement state, no verdict history, or an auth
    # commit git cannot resolve all return checked=$false and claim nothing - "could not tell" must
    # never manufacture a violation. STATED LIMIT: a history rewrite that discards the auth commit
    # silences this check; the boundary ledger itself still names the commit, so the rewrite is
    # visible there.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ProjectRoot)

    $result = [pscustomobject]@{
        checked = $false
        pre_implement = $false
        authorized_boundary = $null
        anchor_commit = $null
        committed_source = @()
        uncommitted_source = @()
        reason = 'not-evaluated'
    }

    if (-not (Get-Command -Name 'Get-SpecrewBoundaryEnforcementState' -ErrorAction SilentlyContinue)) { $result.reason = 'state-reader-unavailable'; return $result }
    $enforcement = $null
    try { $enforcement = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot } catch { $result.reason = 'state-unreadable'; return $result }
    if ($null -eq $enforcement -or -not [bool]$enforcement.Exists -or $null -eq $enforcement.State) { $result.reason = 'no-enforcement-state'; return $result }
    $state = $enforcement.State
    $enabled = if ($state.Contains('enabled')) { [bool]$state['enabled'] } else { $false }
    if (-not $enabled) { $result.reason = 'enforcement-disabled'; return $result }

    $lastAuthorized = [string]$state['last_authorized_boundary']
    if ([string]::IsNullOrWhiteSpace($lastAuthorized)) { $result.reason = 'no-authorized-boundary'; return $result }
    $order = @(Get-SpecrewBoundaryOrder)
    $authIdx = [Array]::IndexOf($order, (Normalize-SpecrewCanonicalBoundaryType -Boundary $lastAuthorized))
    $implementIdx = [Array]::IndexOf($order, 'before-implement')
    if ($authIdx -lt 0 -or $implementIdx -lt 0) { $result.reason = 'boundary-unrecognized'; return $result }
    $result.authorized_boundary = $lastAuthorized
    if ($authIdx -ge $implementIdx) {
        # Implementation is licensed: the before-implement verdict (or a later one) is on the ledger.
        $result.checked = $true
        $result.reason = 'implementation-authorized'
        return $result
    }
    $result.pre_implement = $true

    # The anchor: the commit the newest authorization was recorded against. Source that existed AT the
    # authorization was in front of the human when they approved; source that arrived AFTER it was not.
    $history = @($state['verdict_history'])
    if ($history.Count -eq 0) { $result.reason = 'no-verdict-history'; return $result }
    $newest = $history[-1]
    $newestMap = if ($newest -is [System.Collections.IDictionary]) { $newest } else { $newest | ConvertTo-Json -Depth 12 | ConvertFrom-Json -AsHashtable -Depth 12 }
    $anchor = ([string]$newestMap['auth_commit_hash']).Trim()
    if ([string]::IsNullOrWhiteSpace($anchor)) { $result.reason = 'no-anchor-commit'; return $result }
    $result.anchor_commit = $anchor

    $null = & git -C $ProjectRoot cat-file -e ("{0}^{{commit}}" -f $anchor) 2>$null
    if ($LASTEXITCODE -ne 0) { $result.reason = 'anchor-commit-unresolvable'; return $result }

    # Feature 207 round 2 sweep (reader 2): both sides read NUL-separated, UTF-8 decoded, so a non-ASCII path is named
    # literally (both reads escaped it) and a staged rename is its new path (the status read kept "old -> new").
    $committedRun = Invoke-SpecrewGitNulRecords -ProjectRoot $ProjectRoot -Arguments @('diff', '--name-only', '-z', ("{0}..HEAD" -f $anchor))
    if (-not $committedRun.Ok) { $result.reason = 'diff-failed'; return $result }
    $committedRaw = @($committedRun.Records)
    $uncommittedStatus = Get-SpecrewGitStatusEntries -ProjectRoot $ProjectRoot
    $uncommittedRaw = @(if ($uncommittedStatus.Ok) { @($uncommittedStatus.Entries) | ForEach-Object { [string]$_.Path } })

    # W48: machinery-aware - a `specrew update` refreshing the deployed bundle is not the project
    # writing product code, and the first downstream firing proved the difference matters.
    $result.committed_source = @(Select-SpecrewProductSourcePaths -ProjectRoot $ProjectRoot -Paths $committedRaw)
    $result.uncommitted_source = @(Select-SpecrewProductSourcePaths -ProjectRoot $ProjectRoot -Paths $uncommittedRaw)
    $result.checked = $true
    $result.reason = 'evaluated'
    return $result
}

function Get-SpecrewBoundaryStageEvidenceContract {
    <#
    FR-068 (T090). The boundary -> required-evidence contract.

    THIS DID NOT EXIST BEFORE. Nothing in the repository mapped the nine canonical boundaries to the
    artifacts each stage owes: the work-kind lifecycle contract names evidence CATEGORIES and names
    only `spec.md` as a file; the canonical boundary list in this file carries no artifact
    information; the governance validator's requirements are keyed on `plan.md`'s Status (five
    statuses against nine boundaries, with no mapping between the axes); and its one hard-coded
    artifact list is git-diff-gated, so it cannot answer a static "what does stage X owe".

    So this table is AUTHORED, not derived, and its provenance is recorded per row. It decides
    product-wide gate semantics, and every row is deliberately MINIMAL: the gate exists to catch "the
    stage produced nothing", not to audit completeness. A too-eager row here becomes a false block on
    a legitimate boundary, which is the failure mode this requirement's own correction must not
    introduce.

    `Kind` values:
      'iteration-file' - a file under specs/<feature>/iterations/<NNN>/
      'feature-file'   - a file under specs/<feature>/
      'content'        - a section that must exist INSIDE a feature file (clarify owns no file)
      'none'           - this boundary owes no checkable artifact; the gate never suppresses it
    #>
    return @(
        # specify: the spec itself. The only artifact named as a file in the work-kind contract.
        [pscustomobject]@{ Boundary = 'specify'; Kind = 'feature-file'; Paths = @('spec.md'); Marker = $null; Provenance = 'work-kind lifecycle contract (names spec.md explicitly)' }

        # clarify: owns NO file of its own - its output lands INSIDE spec.md. TWO arms satisfy it, and
        # EITHER is enough (maintainer ruling 2026-08-06): a dated Clarifications session block, OR a
        # recorded skip-with-rationale. Both are lived practice, and the skip arm is load-bearing: a
        # contract with only the session arm would force ceremony on projects whose workshop
        # legitimately resolved everything - the exact noise class this requirement exists to remove.
        #
        # STRICT, per the maintainer ruling of 2026-08-06 (DRIFT-198-I011-006). The first
        # implementation accepted `##\s+Clarifications` (ANY heading, including an empty placeholder)
        # and `clarif\w*[^.\r\n]{0,40}\bskip` — loose enough that NEGATED PROSE satisfied it: the
        # sentence "Clarifications must not be skipped" marked the stage done and re-enabled the
        # approval options this requirement exists to withhold. The contract rows were ruled CORRECT;
        # the gap was between the authored rows and the matcher.
        #
        # The ruling is asymmetric on purpose: over-blocking is VISIBLE and correctable (a human sees
        # a boundary refuse and fixes the spec), while under-blocking silently re-enables approval —
        # the exact defect class this iteration exists to kill. So each arm demands positive structure.
        #
        #   arm 1: the `## Clarifications` heading AND a dated `### Session YYYY-MM-DD` beneath it,
        #          confined to that section by `(?!^##[ \t])` so a dated session under some OTHER
        #          heading cannot satisfy clarify from across the document.
        #   arm 2: the structured `**Clarify Disposition**: skip ...` record with an actual rationale
        #          following it — a positive record of the decision, which prose about skipping is not.
        [pscustomobject]@{ Boundary = 'clarify'; Kind = 'content'; Paths = @('spec.md'); Markers = @(
                '(?ms)^##[ \t]+Clarifications[ \t]*\r?$(?:(?!^##[ \t]).)*?^###[ \t]+Session[ \t]+\d{4}-\d{2}-\d{2}',
                '(?im)^[ \t]*[-*][ \t]+\*\*Clarify Disposition\*\*[ \t]*:[ \t]*skip\b[^\r\n]{20,}'
            ); MarkerMatch = 'any'
            # AcceptedForms is CONSUMER-FACING and exists because the refusal used to say only
            # "spec.md required content". Measured on the Copilot walk: a hand-authored,
            # semantically-correct zero-question Clarifications record was refused, the message named
            # neither the expected form nor the mismatch, and the agent recovered by running the
            # validator and re-running the flow rather than by reading the refusal. The markers above are
            # regexes; a human cannot be asked to read them. This is the same standard already settled
            # for refusals - name the thing that actually failed - applied to a content contract.
            AcceptedForms = @(
                'a "## Clarifications" section containing a dated "### Session YYYY-MM-DD" subheading (what the governed clarify flow writes)',
                'or a line reading "- **Clarify Disposition**: skip <reason>", where the reason is at least 20 characters'
            )
            # The Provenance field is maintainer-facing rule-table data (who ruled what, when);
            # no consumer surface renders it.
            # specrew-internal-id-ok: maintainer-facing rule-table provenance data
            Provenance = 'MAINTAINER-RULED 2026-08-06 - session block OR recorded skip-with-rationale; STRICT forms ruled 2026-08-06 after DRIFT-198-I011-006' }

        # plan / tasks: the iteration plan. `tasks` records its breakdown in the SAME plan.md table in
        # this methodology, so both rows point at it rather than inventing a per-iteration tasks file.
        [pscustomobject]@{ Boundary = 'plan'; Kind = 'iteration-file'; Paths = @('plan.md'); Marker = $null; Provenance = 'scaffold-iteration-artifacts.ps1 emits plan/state/drift-log' }
        [pscustomobject]@{ Boundary = 'tasks'; Kind = 'iteration-file'; Paths = @('plan.md'); Marker = $null; Provenance = 'AUTHORED - the task breakdown lives in plan.md''s Tasks table' }

        # before-implement: hardening-gate.md AND the iteration plan, per the launch-contract
        # documentation table. Reconstructed from documentation rather than derived from code - and
        # the authoring act here is what promotes it to contract from this point forward (maintainer
        # ruling 2026-08-06). Consistency note: the validator already demands hardening-gate
        # follow-through at `complete` status, so this pair was half-enforced at the BACK door; the
        # contract makes the front door match it.
        [pscustomobject]@{ Boundary = 'before-implement'; Kind = 'iteration-file'; Paths = @('quality/hardening-gate.md', 'plan.md'); Marker = $null; Provenance = 'RECONSTRUCTED from launch-contract.ps1''s documentation table; promoted to contract 2026-08-06' }

        # review-signoff: review.md. This is the boundary the 2026-07-25 transcript demanded a verdict
        # for while the stage had produced nothing, so it is the row the reproduction exercises.
        [pscustomobject]@{ Boundary = 'review-signoff'; Kind = 'iteration-file'; Paths = @('review.md'); Marker = $null; Provenance = 'validator Test-ReviewArtifact treats review.md as required' }

        # retro: retro.md.
        [pscustomobject]@{ Boundary = 'retro'; Kind = 'iteration-file'; Paths = @('retro.md'); Marker = $null; Provenance = 'validator Test-RetroArtifact treats retro.md as required' }

        # iteration-closeout: state.md is the closeout's own record.
        [pscustomobject]@{ Boundary = 'iteration-closeout'; Kind = 'iteration-file'; Paths = @('state.md'); Marker = $null; Provenance = 'validator Test-StateArtifact treats state.md as required' }

        # feature-closeout: NOT gated. The closeout record's name and location come from the project's
        # repository-governance (release model, publish target), which this layer must not assume -
        # guessing here would block a legitimate closeout on a forge convention the project rejected.
        [pscustomobject]@{ Boundary = 'feature-closeout'; Kind = 'none'; Paths = @(); Marker = $null; Provenance = 'DELIBERATELY UNGATED - the closeout record is governance-defined, never assumed' }
    )
}

function Get-SpecrewReviewCampaignId {
    <#
    Resolve the public campaign identity used by the review engine from the lifecycle-owned
    feature and iteration identities. This intentionally mirrors the review engine's filesystem
    identity contract so boundary/validator readers inspect only the active campaign, never an
    unrelated valid result elsewhere in the store.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$FeatureRef,
        [Parameter(Mandatory = $true)][string]$IterationNumber
    )

    $feature = (Split-Path -Leaf $FeatureRef.Trim()).ToLowerInvariant()
    $slug = ($feature -replace '[^a-z0-9]+', '-').Trim('-')
    if ([string]::IsNullOrWhiteSpace($slug)) { $slug = 'review' }
    if ($slug.Length -gt 44) {
        $bytes = [Text.Encoding]::UTF8.GetBytes((Split-Path -Leaf $FeatureRef.Trim()))
        $hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)).ToLowerInvariant().Substring(0, 12)
        $slug = $slug.Substring(0, 31).TrimEnd('-') + '-' + $hash
    }
    return 'cmp-{0}-i{1}' -f $slug, $IterationNumber
}

function Get-SpecrewReviewCampaignEvidenceState {
    <#
    Lightweight review-existence floor for boundary and artifact readers. It does not replace the
    signoff gate's freshness, coverage, disposition, or finalization checks. It answers the narrower
    question exposed by dogfood: did the active feature/iteration campaign produce even one completed,
    valid result, or is review.md claiming outcomes for a review that never existed?
    #>
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$FeatureRef,
        [Parameter(Mandatory = $true)][string]$IterationNumber
    )

    $result = [pscustomobject][ordered]@{
        Checked = $true
        Satisfied = $false
        Unverifiable = $false
        CampaignId = $null
        ResultCount = 0
        ValidResultCount = 0
        Reason = 'no-campaign-result'
        Message = 'the active review campaign has no completed, valid campaign result'
    }

    try {
        if ([string]::IsNullOrWhiteSpace($FeatureRef) -or $IterationNumber -cnotmatch '^[0-9]{3,}$') {
            $result.Unverifiable = $true
            $result.Reason = 'campaign-scope-unresolvable'
            $result.Message = 'the active feature or iteration identity is missing, so its review campaign cannot be verified'
            return $result
        }

        $root = Resolve-ProjectPath -Path $ProjectRoot
        $result.CampaignId = Get-SpecrewReviewCampaignId -FeatureRef $FeatureRef -IterationNumber $IterationNumber
        $runsRoot = Join-Path $root ('.specrew/review/authority/campaigns/{0}/runs' -f $result.CampaignId)
        if (-not (Test-Path -LiteralPath $runsRoot -PathType Container)) { return $result }

        $runDirectories = @(Get-ChildItem -LiteralPath $runsRoot -Directory -ErrorAction Stop)
        foreach ($runDirectory in $runDirectories) {
            $resultPath = Join-Path $runDirectory.FullName 'result.json'
            if (-not (Test-Path -LiteralPath $resultPath -PathType Leaf)) { continue }
            $result.ResultCount++

            try { $fact = Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -AsHashtable -ErrorAction Stop }
            catch {
                $result.Unverifiable = $true
                $result.Reason = 'campaign-result-unreadable'
                $result.Message = "the active review campaign contains an unreadable result fact ('$($runDirectory.Name)')"
                return $result
            }

            if ($null -eq $fact -or -not $fact.ContainsKey('campaign_id') -or -not $fact.ContainsKey('run_id') -or
                [string]$fact['campaign_id'] -cne [string]$result.CampaignId -or
                [string]$fact['run_id'] -cne [string]$runDirectory.Name) {
                $result.Unverifiable = $true
                $result.Reason = 'campaign-result-identity-invalid'
                $result.Message = "the active review campaign contains a result whose campaign/run identity does not match its store path ('$($runDirectory.Name)')"
                return $result
            }

            if ([string]$fact['completion'] -ceq 'complete' -and [string]$fact['validation'] -ceq 'valid') {
                $result.ValidResultCount++
            }
        }

        if ($result.ValidResultCount -gt 0) {
            $result.Satisfied = $true
            $result.Reason = 'completed-valid-campaign-result'
            $result.Message = 'the active review campaign contains a completed, valid result'
        }
        elseif ($result.ResultCount -gt 0) {
            $result.Reason = 'campaign-results-not-usable'
            $result.Message = ("the active review campaign has {0} result(s), but none completed with validation=valid" -f $result.ResultCount)
        }
        return $result
    }
    catch {
        $result.Unverifiable = $true
        $result.Reason = 'campaign-store-unreadable'
        $result.Message = 'the active review campaign store could not be read safely: ' + [string]$_.Exception.Message
        return $result
    }
}

function Get-SpecrewBoundaryStageEvidence {
    <#
    FR-068 (T090, re-cut T092). Does the stage being approved actually have its evidence in the tree
    the crossing is bound to?

    Returns Satisfied/Checked/Unverifiable/Missing.

    FAILS CLOSED on anything it cannot verify. This docstring previously read "FAIL-OPEN by
    construction ... any read error returns Satisfied=$true" — that was the pre-re-cut posture and
    DRIFT-198-I011-005 is exactly what it produced: "I could not check" spelled identically to "it
    exists", so a demand was emitted against evidence nobody had verified. The text is corrected here
    rather than left to contradict the code beneath it, because a stale contract comment on an
    authorization-integrity function is how the next reader reintroduces the defect.

    Three distinct outcomes, deliberately not two:
      Satisfied=$true,  Checked=$false -> this boundary owes nothing checkable (unknown row, 'none')
      Satisfied=$false, Unverifiable=$true  -> could NOT be checked; the caller must SUPPRESS
      Satisfied=$false, Unverifiable=$false -> checked, and the evidence is genuinely absent
    #>
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [AllowNull()][string]$Boundary,
        [AllowNull()][string]$FeaturePath,
        [AllowNull()][string]$IterationNumber,
        [AllowNull()][string]$ArtifactStateId
    )

    # RE-CUT 2026-08-06 after certification round 1 (DRIFT-198-I011-003/-005, both blocking/major).
    #
    # The first version checked `Test-Path` against the MUTABLE LIVE filesystem while the marker it
    # gates authorizes an IMMUTABLE BOUND tree. Produce the missing artifact, stop again, and the same
    # old pending_crossing was still valid while the live file now passed — so the marker could
    # authorize a commit that never contained the artifact, possibly one still uncommitted. It also
    # ignored $ProjectRoot entirely and trusted a persisted ABSOLUTE feature_path, so a stale path
    # into another checkout could satisfy the gate with foreign artifacts.
    #
    # Evidence is now read FROM THE BOUND TREE by its artifact_state_id, using the same tree-reading
    # the review machinery already uses for digests. Paths are TREE-RELATIVE and resolved through
    # `git -C $ProjectRoot`, so there is no absolute live path left to redirect — the foreign-checkout
    # hole closes structurally rather than by validation. And it FAILS CLOSED: a tree that cannot be
    # read is malformed state, not "assume the evidence exists".
    $result = [pscustomobject]@{ Satisfied = $true; Checked = $false; Unverifiable = $false; Missing = @(); Boundary = $Boundary }
    try {
        if ([string]::IsNullOrWhiteSpace($Boundary)) { return $result }
        $row = @(Get-SpecrewBoundaryStageEvidenceContract | Where-Object { $_.Boundary -ceq $Boundary })
        if ($row.Count -ne 1) { return $result }
        $row = $row[0]
        if ([string]$row.Kind -ceq 'none') { return $result }

        # UNVERIFIABLE is its own outcome, and it SUPPRESSES rather than waves through. "I could not
        # check" is not "it exists" — that conflation is DRIFT-198-I011-005.
        $unverifiable = {
            param([string]$Why)
            [pscustomobject]@{ Satisfied = $false; Checked = $true; Unverifiable = $true; Missing = @($Why); Boundary = $Boundary }
        }

        if ([string]::IsNullOrWhiteSpace($ArtifactStateId) -or [string]$ArtifactStateId -notmatch '^[0-9a-fA-F]{40,64}$') {
            return (& $unverifiable 'the crossing carries no readable bound tree id, so its evidence cannot be verified')
        }

        $root = Resolve-ProjectPath -Path $ProjectRoot
        # TREE-RELATIVE, derived from the project root — never the persisted absolute feature path.
        # certify slice #4 (feature-path-prefix-false-containment, run-f198-beta2-4e7d002c-certify):
        # in-project resolution is CANONICAL RELATIVE containment with a separator boundary, not a
        # string prefix — the prefix check accepted a prefix sibling (repo-other vs repo) and, on a
        # case-sensitive volume, a case-distinct sibling checkout (/tmp/Repo vs /tmp/repo), mapping a
        # foreign feature onto this tree's paths. GetRelativePath compares with the platform's own
        # path semantics — the volume-correct identity for same-root containment — and an escape
        # leaves $featureRel null, which reads as UNVERIFIABLE below (fail-closed, never foreign).
        $featureRel = $null
        if (-not [string]::IsNullOrWhiteSpace($FeaturePath)) {
            try {
                $featureFull = [System.IO.Path]::GetFullPath($FeaturePath)
                $rootFull = [System.IO.Path]::GetFullPath($root)
                $relCandidate = [System.IO.Path]::GetRelativePath($rootFull, $featureFull)
                if (-not [System.IO.Path]::IsPathRooted($relCandidate) -and
                    $relCandidate -ne '.' -and $relCandidate -ne '..' -and
                    -not $relCandidate.StartsWith('..' + [System.IO.Path]::DirectorySeparatorChar) -and
                    -not $relCandidate.StartsWith('../')) {
                    $featureRel = ($relCandidate -replace '\\', '/')
                }
            }
            catch { $featureRel = $null }
        }
        if ([string]::IsNullOrWhiteSpace($featureRel)) {
            return (& $unverifiable 'the active feature could not be resolved inside this project, so its evidence cannot be verified')
        }

        # NUL-separated, through the shared reader, and no path is trimmed (feature 207 round 5 sweep, group #3): read as
        # lines, under a feature folder git quotes every entry was quoted, and the owed artifacts read as missing.
        $lsTreeRun = Invoke-SpecrewGitNulRecords -ProjectRoot $root -Arguments @('ls-tree', '-r', '-z', '--name-only', $ArtifactStateId)
        $lsTree = @($lsTreeRun.Records)
        if (-not $lsTreeRun.Ok -or $lsTree.Count -eq 0) {
            return (& $unverifiable ("the bound tree {0} could not be read, so the evidence cannot be verified" -f $ArtifactStateId.Substring(0, [Math]::Min(12, $ArtifactStateId.Length))))
        }
        # certify f4 (run-f198-beta2-c0c3cda6-certify): git tree entry names are CASE-SENSITIVE, and
        # for file-only rows this set membership is the only check — an OrdinalIgnoreCase comparer
        # let a committed Review.md satisfy the canonical review.md while the canonical artifact was
        # genuinely absent from the bound tree. Ordinal, matching the medium being read.
        $tracked = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($entry in $lsTree) { $null = $tracked.Add([string]$entry) }

        $missing = New-Object System.Collections.Generic.List[string]
        foreach ($rel in @($row.Paths)) {
            $relNorm = ($rel -replace '\\', '/')
            $treePath = if ([string]$row.Kind -ceq 'iteration-file') {
                if ([string]::IsNullOrWhiteSpace($IterationNumber)) { $null } else { ('{0}/iterations/{1}/{2}' -f $featureRel, $IterationNumber, $relNorm) }
            }
            else { ('{0}/{1}' -f $featureRel, $relNorm) }

            if ($null -eq $treePath) {
                return (& $unverifiable 'the iteration identity is missing, so the stage evidence cannot be located in the bound tree')
            }

            if (-not $tracked.Contains($treePath)) { $missing.Add($rel) | Out-Null; continue }

            if ([string]$row.Kind -ceq 'content') {
                $markers = @()
                if ($row.PSObject.Properties.Name -contains 'Markers') { $markers = @($row.Markers) }
                elseif (-not [string]::IsNullOrWhiteSpace([string]$row.Marker)) { $markers = @([regex]::Escape([string]$row.Marker)) }
                if ($markers.Count -eq 0) { continue }

                # Content comes from the BOUND TREE too, not the working copy. The path is the one ls-tree listed, relative
                # to the project root git runs in; `<tree>:<path>` would take it from the repository's top level, so it is
                # read as `<tree>:./<path>`, relative to the same folder - in a project nested inside its repository the
                # owed content was listed but never read (review round 6 sweep, git-object pair).
                $raw = (@(& git -C $root show ("{0}:./{1}" -f $ArtifactStateId, $treePath) 2>$null) -join "`n")
                if ($LASTEXITCODE -ne 0) {
                    return (& $unverifiable ("'{0}' could not be read from the bound tree, so its content cannot be verified" -f $relNorm))
                }
                $hits = @($markers | Where-Object { $raw -imatch $_ })
                $mode = if ($row.PSObject.Properties.Name -contains 'MarkerMatch') { [string]$row.MarkerMatch } else { 'all' }
                # 'any' is the clarify case: either a dated session block OR a recorded skip satisfies
                # it, so one hit is enough and reporting "missing" needs ALL arms absent.
                $satisfiedHere = if ($mode -ceq 'any') { $hits.Count -gt 0 } else { $hits.Count -eq $markers.Count }
                if (-not $satisfiedHere) {
                    $desc = if ($mode -ceq 'any') { 'a Clarifications session block or a recorded clarify skip-with-rationale' } else { ($markers -join ' + ') }
                    $missing.Add(("{0} ({1})" -f $rel, $desc)) | Out-Null
                }
            }
        }

        if ([string]$Boundary -ceq 'review-signoff') {
            $featureRef = if ([string]::IsNullOrWhiteSpace($FeaturePath)) { $null } else { Split-Path -Leaf $FeaturePath }
            $campaignEvidence = Get-SpecrewReviewCampaignEvidenceState -ProjectRoot $root -FeatureRef $featureRef -IterationNumber $IterationNumber
            if (-not [bool]$campaignEvidence.Satisfied) {
                $missing.Add([string]$campaignEvidence.Message) | Out-Null
                $result.Unverifiable = [bool]$campaignEvidence.Unverifiable
            }
        }

        $result.Checked = $true
        $result.Missing = @($missing)
        $result.Satisfied = ($missing.Count -eq 0)
        return $result
    }
    catch {
        # RESIDUAL FAIL-OPEN, closed 2026-08-06 while landing DRIFT-198-I011-006.
        #
        # This catch-all returned Satisfied=$true / Checked=$false, and Set-SpecrewStageEvidenceGate
        # reads Checked=$false as "nothing to say" and leaves the ordinary verdict demand intact. So
        # ANY unexpected throw inside the tree read re-armed a demand against evidence that was never
        # verified — the same conflation DRIFT-198-I011-005 was raised for, surviving in the one path
        # the re-cut did not rewrite. The named unverifiable returns above were converted; this was not.
        return [pscustomobject]@{
            Satisfied    = $false
            Checked      = $true
            Unverifiable = $true
            Missing      = @(("the stage evidence check failed unexpectedly, so it could not be verified: {0}" -f [string]$_.Exception.Message))
            Boundary     = $Boundary
        }
    }
}

function Set-SpecrewStageEvidenceGate {
    <#
    FR-068 (T090). Applied to BOTH branches of Get-SpecrewPendingVerdictState, from one place, so the
    two can never drift apart. Leaves HasPendingVerdict and IntegrityStatus untouched: only the DEMAND
    is suppressed, never the pending crossing itself.
    #>
    param(
        [Parameter(Mandatory = $true)][pscustomobject]$Result,
        [AllowNull()]$Enforcement,
        [AllowNull()][string]$TargetBoundary,
        [Parameter(Mandatory = $true)][string]$ProjectRoot
    )

    try {
        if ([string]::IsNullOrWhiteSpace($TargetBoundary)) { return $Result }
        $featurePath = $null; $iterationNumber = $null
        $ctx = if ($null -ne $Enforcement) { $Enforcement.Context } else { $null }
        if ($null -ne $ctx) {
            if ($ctx.Contains('feature_path')) { $featurePath = [string]$ctx['feature_path'] }
            if ($ctx.Contains('session_state') -and $null -ne $ctx['session_state']) {
                $ss = $ctx['session_state']
                if ($ss.Contains('iteration_number')) { $iterationNumber = [string]$ss['iteration_number'] }
            }
        }

        # The evidence is read from the crossing's OWN bound tree — the same tree the marker would
        # authorize — so producing an artifact after the fact cannot retro-satisfy an older crossing.
        $ev = Get-SpecrewBoundaryStageEvidence -ProjectRoot $ProjectRoot -Boundary $TargetBoundary -FeaturePath $featurePath -IterationNumber $iterationNumber -ArtifactStateId ([string]$Result.ArtifactStateId)
        if ($null -eq $ev -or -not [bool]$ev.Checked -or [bool]$ev.Satisfied) { return $Result }

        $Result.StageEvidenceAbsent = $true
        # Pre-tag slice #4: the three-outcome distinction travels. Both outcomes SUPPRESS the demand
        # (unchanged), but only CHECKED-AND-ABSENT may refuse a verdict capture — "could not verify"
        # is not "verified absent", and refusing capture on an unverifiable read would drop
        # legitimate verdicts on a component hiccup (the exact loss T090's design forbids).
        $Result.StageEvidenceUnverifiable = [bool]$ev.Unverifiable
        $Result.StageEvidenceMissing = @($ev.Missing)
        $Result.Message = if ([bool]$ev.Unverifiable) {
            # Suppress, and say why. "Could not verify" must never read as "verified".
            ("BOUNDARY EVIDENCE COULD NOT BE VERIFIED: '{0}' cannot be approved because its stage evidence could not be checked against the tree this crossing is bound to — {1}. No approval options and no verdict marker are offered: an unverifiable increment must not be authorized, and a verdict recorded now could not be shown to cover any particular work. Fix the recorded state, then stop for the verdict." -f $TargetBoundary, (@($ev.Missing) -join '; '))
        }
        else {
            ("BOUNDARY NOT READY FOR A VERDICT: the tree this crossing is bound to does not contain the evidence '{0}' owes, so there is nothing to approve yet. Missing from the bound tree: {1}. A verdict recorded now would authorize an increment that does not contain the work, and the ledger could not tell it apart from an approval of real work — so no approval options and no verdict marker are offered. Produce the missing artifact(s), COMMIT them, and stop again so the crossing rebinds to a tree that contains them." -f $TargetBoundary, (@($ev.Missing) -join ', '))
        }
        return $Result
    }
    catch { return $Result }
}

function Get-SpecrewReplyRecordingHealthLine {
    # Feature 202 T004 (FR-007): ONE line, shown only while reply recording is degraded - outage-buffer files
    # are pending, a legacy unhealthy file from an older version is present, or the hook-output health journal's
    # latest transition is 'degraded' (T003). $null otherwise, so a healthy project shows nothing. Project terms,
    # and it never implies loss: the buffered records are kept and replies are still checked against them.
    param([Parameter(Mandatory)][string]$ProjectRoot)
    try {
        $runtime = Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) '.specrew/runtime'
        $pending = @(Get-ChildItem -LiteralPath (Join-Path $runtime 'hook-output-buffer') -File -Filter '*.jsonl' -ErrorAction SilentlyContinue).Count
        $legacy = Test-Path -LiteralPath (Join-Path $runtime 'hook-output-authority.jsonl.unhealthy') -PathType Leaf
        $last = $null
        $healthPath = Join-Path $runtime 'hook-output-health.jsonl'
        if (Test-Path -LiteralPath $healthPath -PathType Leaf) {
            $stream = [IO.File]::Open($healthPath, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
            try { $reader = [IO.StreamReader]::new($stream); $lines = @($reader.ReadToEnd() -split "`r?`n" | Where-Object { $_.Trim() }); $reader.Dispose() } finally { $stream.Dispose() }
            if ($lines.Count -gt 0) { $last = $lines[$lines.Count - 1] | ConvertFrom-Json -ErrorAction Stop }
        }
        $lastDegraded = ($null -ne $last -and [string]$last.state -eq 'degraded')
        if (-not ($pending -gt 0 -or $legacy -or $lastDegraded)) { return $null }
        $since = if ($lastDegraded -and -not [string]::IsNullOrWhiteSpace([string]$last.first_seen)) { [string]$last.first_seen } else { 'an earlier session' }
        return ('Reply recording: degraded since {0}. Specrew could not write its usual record of its own output, so it is checking your replies against a backup record instead; it returns to normal on its own at the next successful write, and nothing is lost.' -f $since)
    }
    catch { return $null }
}

function Get-SpecrewAuthorizationSenderHealthLine {
    # Feature 203 T013 (B5F-066; maintainer ruling 2026-11-12): ONE line, shown while an approval was used whose transcript
    # record carried none of the fields that say who sent it (an older Claude), so the text rules alone decided it was the
    # human's. That is the unprotected path, and it must be visible. $null when no such approval has been used.
    # Feature 207 iteration 002 T026 (FR-076): a before-implement approval a review launch used while its conversation file
    # was not at its path (reason conversation-file-absent) is another unprotected path with another cause, so it has a
    # sentence of its own on the same line: counted by approval and by launch, never under the sentence that tells the
    # person to update the host.
    param([Parameter(Mandatory)][string]$ProjectRoot)
    try {
        $path = Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) '.specrew/runtime/authorization-sender-unverified.jsonl'
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
        $allRows = @(Get-Content -LiteralPath $path -ErrorAction Stop | Where-Object { $_.Trim() } | ForEach-Object { try { $_ | ConvertFrom-Json -ErrorAction Stop } catch { $null } } | Where-Object { $null -ne $_ })
        if ($allRows.Count -eq 0) { return $null }
        $isAbsent = { param($Row) [bool]($Row.PSObject.Properties['reason'] -and [string]$Row.reason -ceq 'conversation-file-absent') }
        $rows = @($allRows | Where-Object { -not (& $isAbsent $_) })
        $absent = @($allRows | Where-Object { & $isAbsent $_ })
        $sentences = [System.Collections.Generic.List[string]]::new()
        if ($rows.Count -gt 0) {
            $last = [string]$rows[$rows.Count - 1].checked_at
            # Maintainer ruling 2026-11-12: shown by host. Codex and Copilot record no sender, and an older Claude may not either.
            $byHost = @($rows | Group-Object { $h = [string]$_.host_kind; if ([string]::IsNullOrWhiteSpace($h)) { 'claude' } else { $h } } | Sort-Object Name | ForEach-Object { '{0}: {1}' -f $_.Name, $_.Count }) -join ', '
            $sentences.Add(('Approvals: {0} used since {1} that Specrew could not confirm you typed ({2}): the host records no sender, so only the text rules checked them. On Claude, update Claude Code so the sender is recorded.' -f $rows.Count, $(if ($last) { $last } else { 'an earlier session' }), $byHost))
        }
        if ($absent.Count -gt 0) {
            # Counted by approval: an ordinal set of authorization ids (the turn where a row names none), so two launches on one approval are one.
            $approvalIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            foreach ($row in $absent) { $null = $approvalIds.Add($(if ($row.PSObject.Properties['authorization_id'] -and -not [string]::IsNullOrWhiteSpace([string]$row.authorization_id)) { [string]$row.authorization_id } else { [string]$row.turn_identity })) }
            $approvals = $approvalIds.Count
            $sentences.Add(('Review approvals: {0} before-implement approval{1} used for {2} review launch{3} that Specrew could not confirm you typed, because the conversation {4} typed in is not on this machine (it was moved or cleaned away, or the project was opened somewhere else). The review ran all the same, and every later step still needs a line you type. Nothing needs doing if you gave that approval; if you did not, do not sign the review off.' -f
                    $approvals, $(if ($approvals -eq 1) { '' } else { 's' }), $absent.Count, $(if ($absent.Count -eq 1) { '' } else { 'es' }), $(if ($approvals -eq 1) { 'it was' } else { 'they were' })))
        }
        if ($sentences.Count -eq 0) { return $null }
        return ($sentences -join ' ')
    }
    catch { return $null }
}

function Get-SpecrewPendingVerdictState {
    # F-174 iteration 011 (T006, FR-027 / decision f174-i011-verdict-authority-stop-hook): is the session's
    # WORKING boundary ahead of the last HUMAN-AUTHORIZED boundary? A committed / in-progress boundary is NOT an
    # authorized one. session_state.boundary_type (the working position) is advanced MECHANICALLY by boundary-sync;
    # boundary_enforcement.last_authorized_boundary is advanced ONLY by a captured human verdict (the Stop/UPS hook
    # or the explicit re-confirm). When working is AHEAD of last-authorized, the crossing(s) between them are
    # AWAITING the human's verdict — the resume + `specrew where` SURFACE this and ask; they never auto-advance.
    # The wording names the crash-window possibility so a human who DID approve knows why they are asked again.
    # Fail-open: any read/parse problem returns "no pending" — it must never FABRICATE a pending state either.
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    $result = [pscustomobject]@{
        HasPendingVerdict      = $false
        WorkingBoundary        = $null
        LastAuthorizedBoundary = $null
        PendingFromBoundary    = $null
        PendingToBoundary      = $null
        PendingFromMarkerBoundary = $null
        PendingToMarkerBoundary   = $null
        IsFirstBoundary        = $false
        IsMultiBoundaryGap     = $false
        CrossingId             = $null
        CrossingOwner          = $null
        BoundaryCommitHash     = $null
        ArtifactStateKind      = $null
        ArtifactStateId        = $null
        IntegrityStatus        = 'unreadable'
        # FR-068 (T090). Deliberately SEPARATE from HasPendingVerdict and from IntegrityStatus.
        # Setting HasPendingVerdict=$false when evidence is missing would break verdict CAPTURE, not
        # just the demand: ConversationCaptureAccessor returns early when the state is not pending and
        # skips its marker cross-check, so a human's real verdict on a legitimately-pending boundary
        # would be silently dropped. That converts an over-demanding gate into a lost authorization —
        # worse than the defect. The crossing stays pending; only the DEMAND is suppressed.
        StageEvidenceAbsent    = $false
        StageEvidenceUnverifiable = $false
        StageEvidenceMissing   = @()
        Message                = $null
    }
    try {
        $enforcement = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot

        # FR-066 (amended 2026-08-03), T089. A project that reached a boundary before boundary
        # enforcement was ever bootstrapped has NO ledger to record the crossing in. That used to
        # return the default `unreadable` state — indistinguishable from "no enforcement configured"
        # and from "nothing pending" — so every surface downstream stayed silent and the consumer's
        # very first boundary passed with no enforcement surface at all (measured in T087).
        #
        # It is now its own status. The crossing genuinely CANNOT be recorded, so HasPendingVerdict
        # stays false and no marker or approval phrase is ever synthesized — but the state says WHY,
        # so a surface can speak to it instead of falling silent. Fail-open still holds: this never
        # fabricates a pending verdict.
        if ($null -ne $enforcement -and [bool]$enforcement.NeedsMigration) {
            $workingUnrecordable = $null
            $ctxUnrecordable = $enforcement.Context
            if ($null -ne $ctxUnrecordable -and $ctxUnrecordable.Contains('session_state') -and $null -ne $ctxUnrecordable['session_state']) {
                $ssUnrecordable = $ctxUnrecordable['session_state']
                if ($ssUnrecordable.Contains('boundary_type')) { $workingUnrecordable = [string]$ssUnrecordable['boundary_type'] }
            }
            if (-not [string]::IsNullOrWhiteSpace($workingUnrecordable)) {
                $result.IntegrityStatus = 'boundary-unrecordable'
                $result.IsFirstBoundary = $true
                $result.WorkingBoundary = $workingUnrecordable
                $result.Message = ("BOUNDARY REACHED BUT NOT RECORDABLE: this project arrived at '{0}' before its boundary approval ledger was initialized, so the crossing could not be recorded and no verdict can be captured for it yet. Missing: the project's boundary-enforcement state (run the Specrew start/bootstrap path for this project to create it). Until it exists there is nothing to approve — no approval options and no verdict marker are offered, deliberately, because approving an unrecorded crossing would authorize nothing." -f $workingUnrecordable)
            }
            return $result
        }

        if ($null -eq $enforcement -or $null -eq $enforcement.State -or -not [bool]$enforcement.State['enabled']) { return $result }
        if ($enforcement.Issues.Count -gt 0) {
            $result.IntegrityStatus = 'state-invalid'
            return $result
        }

        $effective = $enforcement.EffectiveState
        $lastAuth = [string]$effective['last_authorized_boundary']
        $result.LastAuthorizedBoundary = $lastAuth

        # New state is crossing-scoped. Once the field exists, session_state is never authority for a pending
        # verdict: null means clean, and a populated scope must verify against its immutable Git tree.
        if ($enforcement.State.Contains('pending_crossing')) {
            $scope = ConvertTo-SpecrewBoundaryMap -Value $enforcement.State['pending_crossing']
            if ($null -eq $scope) {
                $result.IntegrityStatus = 'scoped-clean'
                return $result
            }

            $result.CrossingId = [string]$scope['crossing_id']
            $result.CrossingOwner = if ($scope.Contains('owner')) { [string]$scope['owner'] } else { 'unknown' }
            $result.BoundaryCommitHash = [string]$scope['boundary_commit_hash']
            $result.ArtifactStateKind = [string]$scope['artifact_state_kind']
            $result.ArtifactStateId = [string]$scope['artifact_state_id']
            $result.WorkingBoundary = [string]$scope['working_boundary']
            if ($result.ArtifactStateKind -ne 'git-tree') {
                $result.IntegrityStatus = 'scope-invalid'
                return $result
            }

            $resolvedArtifactState = Get-SpecrewGitArtifactStateId -ProjectRoot $ProjectRoot -BoundaryCommitHash $result.BoundaryCommitHash
            if ($resolvedArtifactState -ne $result.ArtifactStateId) {
                $result.IntegrityStatus = 'artifact-state-mismatch'
                return $result
            }
            $expectedFeatureArgs = Get-SpecrewCrossingIdentityFeatureArgs -Map $scope
            $expectedScope = New-SpecrewBoundaryCrossingIdentity `
                -FromBoundary ([string]$scope['from_boundary']) `
                -ToBoundary ([string]$scope['to_boundary']) `
                -WorkingBoundary ([string]$scope['working_boundary']) `
                -BoundaryCommitHash $result.BoundaryCommitHash `
                -ArtifactStateId $resolvedArtifactState `
                -RecordedAt ([string]$scope['recorded_at']) @expectedFeatureArgs
            if ([string]$expectedScope['crossing_id'] -ne $result.CrossingId) {
                $result.IntegrityStatus = 'crossing-id-mismatch'
                return $result
            }

            # 202 T011: verified with the same inputs the mint used - the closed feature from the ledger, the crossing's own feature.
            $scopeFeature = if ($scope.Contains('feature_ref')) { [string]$scope['feature_ref'] } else { $null }
            $crossing = Get-SpecrewPendingBoundaryCrossing -LastAuthorizedBoundary $lastAuth -WorkingBoundary ([string]$scope['working_boundary']) `
                -ClosedFeatureRef (Get-SpecrewClosedFeatureRef -VerdictHistory @($effective['verdict_history'])) -WorkingFeatureRef $scopeFeature
            if (-not [bool]$crossing.HasPendingVerdict -or
                [string]$crossing.PendingFromMarkerBoundary -ne [string]$scope['from_boundary'] -or
                [string]$crossing.PendingToMarkerBoundary -ne [string]$scope['to_boundary']) {
                $result.IntegrityStatus = 'scope-state-mismatch'
                return $result
            }
            $result.PendingFromBoundary = $crossing.PendingFromBoundary
            $result.PendingToBoundary = $crossing.PendingToBoundary
            $result.PendingFromMarkerBoundary = $crossing.PendingFromMarkerBoundary
            $result.PendingToMarkerBoundary = $crossing.PendingToMarkerBoundary
            $result.IsFirstBoundary = [bool]$crossing.IsFirstBoundary
            $result.IsMultiBoundaryGap = [bool]$crossing.IsMultiBoundaryGap
            $result.HasPendingVerdict = $true
            $result.IntegrityStatus = 'scoped-verified'
            $authLabel = if ([string]::IsNullOrWhiteSpace([string]$crossing.LastAuthorizedBoundary)) { '(none recorded yet)' } else { [string]$crossing.LastAuthorizedBoundary }
            $result.Message = ("AWAITING YOUR VERDICT: crossing '{0}' ({1} -> {2}) at commit {3}, Git tree {4}, is NOT human-authorized (last authorized: {5}). Give the explicit verdict 'approved for {2}' to authorize this exact crossing; numeric replies are not authority." -f $result.CrossingId, $crossing.PendingFromMarkerBoundary, $crossing.PendingToMarkerBoundary, $result.BoundaryCommitHash, $result.ArtifactStateId, $authLabel)
            $result = Set-SpecrewStageEvidenceGate -Result $result -Enforcement $enforcement -TargetBoundary ([string]$crossing.PendingToMarkerBoundary) -ProjectRoot $ProjectRoot
            return $result
        }

        # Backward-compatible read for pre-scope ledgers and fixtures. A subsequent sync writes pending_crossing
        # and permanently leaves this legacy path.
        $result.IntegrityStatus = 'legacy-unscoped'
        $working = $null
        $ctx = $enforcement.Context
        if ($null -ne $ctx -and $ctx.Contains('session_state') -and $null -ne $ctx['session_state']) {
            $ss = $ctx['session_state']
            if ($ss.Contains('boundary_type')) { $working = [string]$ss['boundary_type'] }
        }
        $crossing = Get-SpecrewPendingBoundaryCrossing -LastAuthorizedBoundary $lastAuth -WorkingBoundary $working
        $result.LastAuthorizedBoundary = $crossing.LastAuthorizedBoundary
        $result.WorkingBoundary = $crossing.WorkingBoundary
        $result.PendingFromBoundary = $crossing.PendingFromBoundary
        $result.PendingToBoundary = $crossing.PendingToBoundary
        $result.PendingFromMarkerBoundary = $crossing.PendingFromMarkerBoundary
        $result.PendingToMarkerBoundary = $crossing.PendingToMarkerBoundary
        $result.IsFirstBoundary = [bool]$crossing.IsFirstBoundary
        $result.IsMultiBoundaryGap = [bool]$crossing.IsMultiBoundaryGap
        if ([string]::IsNullOrWhiteSpace($working)) { return $result }

        if ([bool]$crossing.HasPendingVerdict) {
            $result.HasPendingVerdict = $true
            $authLabel = if ([string]::IsNullOrWhiteSpace([string]$crossing.LastAuthorizedBoundary)) { '(none recorded yet)' } else { [string]$crossing.LastAuthorizedBoundary }
            $result.Message = ("AWAITING YOUR VERDICT: '{0}' is committed / in-progress but NOT human-authorized (last authorized: {1}). A committed boundary is not an approved one — the gate advances only when you confirm. Give the boundary verdict to authorize it; if you already approved, the session may have ended before your verdict was captured, so please re-confirm." -f $crossing.WorkingBoundary, $authLabel)
            # BOTH branches gate. Fixing only the scoped one would leave the identical demand reachable
            # through this path — the T082 shape (partial coverage under a complete-sounding claim).
            $result = Set-SpecrewStageEvidenceGate -Result $result -Enforcement $enforcement -TargetBoundary ([string]$crossing.PendingToMarkerBoundary) -ProjectRoot $ProjectRoot
        }
    }
    catch {
        $result.HasPendingVerdict = $false
        $result.IntegrityStatus = 'unreadable'
        $result.Message = $null
    }
    return $result
}

function Set-SpecrewBoundaryEnforcementState {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$BoundaryEnforcement,

        [AllowNull()]
        [System.Collections.IDictionary]$Context
    )

    $contextState = Get-SpecrewStartContextState -ProjectRoot $ProjectRoot
    $effectiveContext = [ordered]@{}
    if ($null -ne $Context) {
        foreach ($entry in $Context.GetEnumerator()) {
            $effectiveContext[$entry.Key] = $entry.Value
        }
    }
    else {
        foreach ($entry in $contextState.Context.GetEnumerator()) {
            $effectiveContext[$entry.Key] = $entry.Value
        }
    }

    $effectiveContext['schema'] = 'v2'
    $policyClasses = if ($BoundaryEnforcement.Contains('policy_classes')) {
        $policyMap = [ordered]@{}
        $sourcePolicy = if ($BoundaryEnforcement['policy_classes'] -is [System.Collections.IDictionary]) {
            $BoundaryEnforcement['policy_classes']
        }
        else {
            $BoundaryEnforcement['policy_classes'] | ConvertTo-Json -Depth 12 | ConvertFrom-Json -AsHashtable -Depth 12
        }

        foreach ($boundary in (Get-SpecrewCanonicalBoundaryTypes)) {
            $policyMap[$boundary] = if ($sourcePolicy.Contains($boundary) -and [string]$sourcePolicy[$boundary] -in @('human-judgment-required', 'future-policy')) {
                [string]$sourcePolicy[$boundary]
            }
            else {
                Get-SpecrewBoundaryPolicyClass -ProjectRoot $ProjectRoot -Boundary $boundary
            }
        }
        $policyMap
    }
    else {
        Get-SpecrewBoundaryPolicyClassMap -ProjectRoot $ProjectRoot
    }

    $existingBoundaryEnforcement = if ($effectiveContext.Contains('boundary_enforcement')) { ConvertTo-SpecrewBoundaryMap -Value $effectiveContext['boundary_enforcement'] } else { $null }
    $pendingCrossing = if ($BoundaryEnforcement.Contains('pending_crossing')) { $BoundaryEnforcement['pending_crossing'] } elseif ($null -ne $existingBoundaryEnforcement -and $existingBoundaryEnforcement.Contains('pending_crossing')) { $existingBoundaryEnforcement['pending_crossing'] } else { $null }
    $correctionHistory = if ($BoundaryEnforcement.Contains('correction_history')) { @($BoundaryEnforcement['correction_history']) } elseif ($null -ne $existingBoundaryEnforcement -and $existingBoundaryEnforcement.Contains('correction_history')) { @($existingBoundaryEnforcement['correction_history']) } else { @() }

    $effectiveContext['boundary_enforcement'] = [ordered]@{
        enabled                  = [bool]$BoundaryEnforcement['enabled']
        last_authorized_boundary = if ([string]::IsNullOrWhiteSpace([string]$BoundaryEnforcement['last_authorized_boundary'])) { $null } else { Resolve-SpecrewCanonicalBoundaryType -Boundary ([string]$BoundaryEnforcement['last_authorized_boundary']) -ParameterName 'last_authorized_boundary' }
        pending_next_boundary    = if ([string]::IsNullOrWhiteSpace([string]$BoundaryEnforcement['pending_next_boundary'])) { $null } else { Resolve-SpecrewCanonicalBoundaryType -Boundary ([string]$BoundaryEnforcement['pending_next_boundary']) -ParameterName 'pending_next_boundary' }
        pending_crossing         = $pendingCrossing
        policy_classes           = $policyClasses
        verdict_history          = @($BoundaryEnforcement['verdict_history'])
        correction_history       = @($correctionHistory)
        bypass_history           = @($BoundaryEnforcement['bypass_history'])
    }

    if (-not $effectiveContext.Contains('generated_at_utc') -or [string]::IsNullOrWhiteSpace([string]$effectiveContext['generated_at_utc'])) {
        $effectiveContext['generated_at_utc'] = (Get-Date).ToUniversalTime().ToString('o')
    }

    Write-Utf8FileAtomic -Path $contextState.Path -Content (([pscustomobject]$effectiveContext | ConvertTo-Json -Depth 24) + [Environment]::NewLine)
    return $contextState.Path
}

function Test-SpecrewBoundaryOwedArtifactsOnDisk {
    # FR-024 (iteration 002, T014): the LIVE-FILESYSTEM owed-artifact check consulted at MINT time.
    #
    # The bound-tree evidence readers (Get-SpecrewBoundaryStageEvidence) answer "did the tree the
    # verdict binds to carry the artifact"; at mint time there is no tree to bind yet, and a measured
    # case read as UNVERIFIABLE on that path because the iteration directory did not exist - which is exactly
    # the state a mint must call ABSENT. So this check asks the disk: does the boundary being ENTERED
    # have the artifacts its contract owes, under the directory the crossing would open? Missing
    # directory = missing artifact. Unverifiable is reserved for "no feature identity at all".
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$Boundary,
        [AllowNull()][string]$FromBoundary,
        [AllowNull()][string]$FeatureRef,
        [AllowNull()][string]$IterationNumber
    )
    $result = [pscustomobject]@{ Boundary = $Boundary; Kind = $null; Absent = $false; Unverifiable = $false; Missing = @(); ExpectedUnder = $null; Iteration = $null; Reason = 'present' }
    $canonical = Normalize-SpecrewCanonicalBoundaryType -Boundary $Boundary
    $contract = @(Get-SpecrewBoundaryStageEvidenceContract | Where-Object { [string]$_.Boundary -ceq [string]$canonical })
    if ($contract.Count -ne 1) { $result.Unverifiable = $true; $result.Reason = 'no-contract'; return $result }
    $result.Kind = [string]$contract[0].Kind
    if ($result.Kind -eq 'none') { $result.Reason = 'ungated'; return $result }
    $root = Resolve-ProjectPath -Path $ProjectRoot
    $feature = $FeatureRef
    $iteration = $IterationNumber
    if ([string]::IsNullOrWhiteSpace($feature) -or [string]::IsNullOrWhiteSpace($iteration)) {
        try {
            $ctxPath = Join-Path $root '.specrew/start-context.json'
            if (Test-Path -LiteralPath $ctxPath -PathType Leaf) {
                $ctx = Get-Content -LiteralPath $ctxPath -Raw -Encoding UTF8 | ConvertFrom-Json
                $ssProp = $ctx.PSObject.Properties['session_state']
                $ss = if ($null -ne $ssProp) { $ssProp.Value } else { $null }
                if ($null -ne $ss) {
                    if ([string]::IsNullOrWhiteSpace($feature) -and $null -ne $ss.PSObject.Properties['feature_ref']) { $feature = [string]$ss.feature_ref }
                    if ([string]::IsNullOrWhiteSpace($iteration) -and $null -ne $ss.PSObject.Properties['iteration_number']) { $iteration = [string]$ss.iteration_number }
                }
            }
        }
        catch { $null = $_ }
    }
    if ([string]::IsNullOrWhiteSpace($feature)) { $result.Unverifiable = $true; $result.Reason = 'no-feature-identity'; return $result }
    $featurePath = Join-Path $root ('specs/' + (Split-Path -Leaf $feature))
    $base = $featurePath
    if ($result.Kind -eq 'iteration-file') {
        # THE ITERATION HANDED IN IS THE ITERATION THE ENTERED STAGE OWES. This check used to add one for
        # iteration-closeout -> plan ("the next iteration's directory is what plan owes"), which was right for
        # the closeout authorization's rebind - the cursor still on the closed iteration - and wrong for the
        # plan sync, whose cursor already names the target: the sync recorded 002 and this check asked for
        # 003, in one invocation (fix 6, B4F-066, verbatim from the router-skill project). Two callers hand in
        # "the cursor"; this function cannot tell which; so it no longer guesses. The ONE place that resolves
        # the target is New-SpecrewPendingCrossingScope, from the crossing's working boundary.
        if ([string]::IsNullOrWhiteSpace($iteration)) { $result.Unverifiable = $true; $result.Reason = 'no-iteration-identity'; return $result }
        $result.Iteration = $iteration
        $base = Join-Path $featurePath ('iterations/' + $iteration)
    }
    $result.ExpectedUnder = $base
    $missing = New-Object System.Collections.Generic.List[string]
    foreach ($relative in @($contract[0].Paths)) {
        $candidate = Join-Path $base ([string]$relative)
        if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) { $missing.Add([string]$relative) | Out-Null }
    }
    if ($result.Kind -eq 'content' -and $missing.Count -eq 0) {
        $content = Get-Content -LiteralPath (Join-Path $base ([string]$contract[0].Paths[0])) -Raw -Encoding UTF8
        $markerMatches = @($contract[0].Markers | Where-Object { $content -match [string]$_ })
        if ($markerMatches.Count -eq 0) {
            # NAME THE EXPECTED FORM, not merely that content is missing. "spec.md required content" tells
            # a human that something is wrong with a file they are looking at and nothing about what would
            # satisfy it - so the only available move is trial and error, which is what the field walk did.
            $formText = ''
            if ($contract[0].PSObject.Properties.Name -contains 'AcceptedForms') {
                $formText = (@($contract[0].AcceptedForms) -join ' ')
            }
            $entry = if ([string]::IsNullOrWhiteSpace($formText)) {
                ([string]$contract[0].Paths[0] + ' required content')
            }
            else {
                ('{0} does not yet carry the record this boundary needs. It accepts {1}. The file itself is fine and nothing you wrote is lost - what is missing is one of those two forms.' -f [string]$contract[0].Paths[0], $formText)
            }
            $missing.Add($entry) | Out-Null
        }
    }
    $result.Missing = $missing.ToArray()
    if ($missing.Count -gt 0) { $result.Absent = $true; $result.Reason = 'absent' }
    return $result
}

function Write-SpecrewCrossingMintRefusal {
    # FR-024 (T014): the refusal names what failed, the instance, and the one thing that resumes the
    # work - and it is loud (stderr + journal), never a silent $null.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$FromBoundary,
        [Parameter(Mandatory = $true)][string]$ToBoundary,
        [AllowNull()][string[]]$Missing,
        [AllowNull()][string]$ExpectedUnder,
        [AllowNull()][string]$Iteration,
        [AllowNull()][string]$NowUtc,
        # Feature 203 T012 (FR-041): the typed turn the refused sync ran in. The sync has no message of its own, so when the
        # caller names none it is the newest turn the prompt hook reserved (Find-SpecrewNewestTypedTurn).
        [AllowNull()][AllowEmptyString()][string]$TurnIdentity
    )
    $when = if ([string]::IsNullOrWhiteSpace($NowUtc)) { (Get-Date).ToUniversalTime().ToString('o') } else { $NowUtc }
    # Maintainer ruling 2026-11-12: the record says how it got its turn. A sync can run in a continuation nobody typed (a
    # background task finishing, a scheduled task), and then the newest typed turn is an older, unrelated message.
    $turnSource = if ([string]::IsNullOrWhiteSpace($TurnIdentity)) { '' } else { 'caller' }
    if ([string]::IsNullOrWhiteSpace($TurnIdentity)) {
        try {
            if (-not (Get-Command Find-SpecrewNewestTypedTurn -ErrorAction SilentlyContinue)) {
                $decisionStore = Join-Path $PSScriptRoot 'design-decision-store.ps1'
                if (Test-Path -LiteralPath $decisionStore -PathType Leaf) { . $decisionStore }
            }
            if (Get-Command Find-SpecrewNewestTypedTurn -ErrorAction SilentlyContinue) {
                $newestTurn = Find-SpecrewNewestTypedTurn -ProjectRoot $ProjectRoot -Text ''
                if ([bool]$newestTurn.Found) { $TurnIdentity = [string]$newestTurn.TurnIdentity; $turnSource = 'newest-typed-turn' }
            }
        }
        catch { $TurnIdentity = '' }
    }
    $iterationText = if ([string]::IsNullOrWhiteSpace($Iteration)) { '' } else { (' for iteration {0}' -f $Iteration) }
    $whereText = if ([string]::IsNullOrWhiteSpace($ExpectedUnder)) { '' } else { (' (expected under {0})' -f $ExpectedUnder) }
    $message = ("The '{0}' -> '{1}' crossing was not opened: '{1}' owes {2}{3}{4} and it does not exist. The approvals already recorded are unchanged, and no new verdict is being asked for. Produce {2} through the '{1}' stage's own step, then run that boundary's sync again." -f $FromBoundary, $ToBoundary, (@($Missing) -join ', '), $iterationText, $whereText)
    try { [Console]::Error.WriteLine('[specrew-governance] WARN CROSSING_NOT_MINTED_OWED_ARTIFACTS_ABSENT ' + $message) } catch { $null = $_ }
    try {
        $journal = Join-Path (Resolve-ProjectPath -Path $ProjectRoot) '.specrew/runtime/handover-journal.jsonl'
        $dir = Split-Path -Parent $journal
        if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        (([pscustomobject]@{ event = 'crossing-not-minted-owed-artifacts-absent'; recorded_at = $when; from = $FromBoundary; to = $ToBoundary; missing = @($Missing); expected_under = $ExpectedUnder; iteration = $Iteration; message = $message; turn_identity = [string]$TurnIdentity; turn_identity_source = $turnSource }) | ConvertTo-Json -Compress) | Add-Content -LiteralPath $journal -Encoding UTF8
    }
    catch { $null = $_ }
    return $message
}

function Get-SpecrewVerdictMarkerText {
    # FR-024 (T014): the verdict marker carries the crossing identity, so a marker rendered against one
    # crossing cannot capture against a successor wearing the same <from> -> <to> label.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$FromBoundary,
        [Parameter(Mandatory = $true)][string]$ToBoundary,
        [AllowNull()][string]$CrossingId
    )
    if ([string]::IsNullOrWhiteSpace($CrossingId)) { return ('<!-- SPECREW-VERDICT-BOUNDARY: {0} -> {1} -->' -f $FromBoundary, $ToBoundary) }
    return ('<!-- SPECREW-VERDICT-BOUNDARY: {0} -> {1} @ {2} -->' -f $FromBoundary, $ToBoundary, $CrossingId)
}

function Get-SpecrewCloseoutHardeningMintReading {
    # Feature 207 E191: what the governance check will refuse in quality/hardening-gate.md once plan.md is at complete,
    # read for the crossing into iteration-closeout: the concern rows (see below). With
    # no feature or iteration to name, the reading is unverifiable and nothing is refused (FR-024's direction); a gate
    # that exists but cannot be read is an open item itself, never a silent pass.
    param([AllowNull()][string]$ProjectRoot, [AllowNull()][string]$FeatureRef, [AllowNull()][string]$IterationNumber)
    $reading = [pscustomobject]@{ GatePath = ''; Open = @() }
    if ([string]::IsNullOrWhiteSpace($ProjectRoot) -or [string]::IsNullOrWhiteSpace($FeatureRef) -or [string]::IsNullOrWhiteSpace($IterationNumber)) { return $reading }
    $iterationDir = $null
    try {
        $paths = Resolve-SpecrewCrossingMirrorPaths -ProjectRoot $ProjectRoot -FeatureRef $FeatureRef -IterationNumber $IterationNumber
        if ($null -ne $paths) { $iterationDir = [string]$paths.IterationDir }
    }
    catch { $iterationDir = $null }
    if ([string]::IsNullOrWhiteSpace($iterationDir)) { return $reading }
    $gatePath = Join-Path $iterationDir 'quality/hardening-gate.md'
    try { $reading.GatePath = ([IO.Path]::GetRelativePath((Resolve-ProjectPath -Path $ProjectRoot), $gatePath)).Replace([char]92, [char]47) } catch { $reading.GatePath = $gatePath }
    if (-not (Test-Path -LiteralPath $gatePath -PathType Leaf)) { return $reading }
    # Reviewer ruling for beta44 (B): the concern rows only - what Test-Phase2HardeningGate refuses at plan status complete
    # (validate-governance.ps1, the "still requires runtime evidence" refusal): every row is evaluated, and the rule applies
    # when any row carries the explicit evidence columns. The two verification lines stay T036's listed items: no check
    # refuses them at complete today (E205).
    try {
        $gateState = Get-HardeningGateState -Path $gatePath -ProjectRoot $ProjectRoot
        $rows = @($gateState.ConcernRows)
        $explicit = @($rows | Where-Object { [bool](Get-HardeningConcernEvaluation -Concern $_ -ProjectRoot $ProjectRoot).HasExplicitEvidenceFields })
        if ($explicit.Count -gt 0) {
            $reading.Open = @(foreach ($concern in @($rows | Where-Object { Test-HardeningConcernBlocksClosure -Concern $_ -ProjectRoot $ProjectRoot })) {
                    "concern '{0}' has no recorded post-implementation evidence ({1} / {2})" -f $concern.Concern, $concern.EvidenceBasis, $concern.RuntimeEvidenceStatus
                })
        }
    }
    catch { $reading.Open = @(('the file could not be read: {0}' -f $_.Exception.Message)) }
    return $reading
}

function Get-SpecrewItemDeferralLineForm {
    # Feature 207 iteration 002 T003 (FR-061): the form of the human's typed item deferral, written once. The messages
    # that name the line take it from here - the deferral's own refusals and the closeout's hardening refusal - so the
    # text a human is given is the text the prompt hook takes (Get-SpecrewItemDeferralShape, the human authority store;
    # tests/integration/hardening-deferral-one-definition.tests.ps1 types the refusal's line through the hook).
    [OutputType([string])]
    param([AllowNull()][AllowEmptyString()][string]$ItemKind)
    switch (([string]$ItemKind).Trim().ToLowerInvariant()) {
        'task' { return 'defer task <id> to <destination>' }
        'requirement' { return 'defer requirement <id> to <destination>' }
        default { return 'defer hardening <concern> to <destination>' }
    }
}

function Write-SpecrewCloseoutHardeningMintRefusal {
    # Feature 207 E191: the refusal names the file, each open concern and the two routes the hardening rule accepts, says the
    # recorded approvals are unchanged, and is loud the FR-024 way (stderr + journal). -Announce prints it on the normal
    # output as well, for the boundary sync; the sync still exits 0 with no crossing, as an FR-024 refusal does.
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$FromBoundary,
        [AllowNull()][string]$GatePath,
        [AllowNull()][string[]]$Open,
        [AllowNull()][string]$Iteration,
        [AllowNull()][string]$NowUtc,
        [switch]$Announce
    )
    $when = if ([string]::IsNullOrWhiteSpace($NowUtc)) { (Get-Date).ToUniversalTime().ToString('o') } else { $NowUtc }
    $file = if ([string]::IsNullOrWhiteSpace($GatePath)) { 'quality/hardening-gate.md' } else { $GatePath }
    $nl = [Environment]::NewLine
    $message = ("The '{0}' -> 'iteration-closeout' crossing was not opened: {1} still has open items, and the governance check refuses a complete iteration that has them:{2}{3}{2}" -f
        $FromBoundary, $file, $nl, ((@($Open) | ForEach-Object { '- ' + $_ }) -join $nl)) +
        ("Each open concern closes one of two ways, as the hardening rule accepts them: (1) record the runtime evidence - Evidence Basis runtime-evidence with Runtime Evidence Status recorded; or (2) when no runtime proof is needed, keep Evidence Basis planning-time-analysis and set Runtime Evidence Status not-needed (a concern that does not apply is Status not-applicable).{0}" -f $nl) +
        # Feature 207 iteration 002 T003 (FR-061, D-8; the reviewer session's ruling of 2026-12-27): the third way, where the
        # human is looking when they need it. It is the human's alone, and the line is the one the prompt hook takes.
        ("A third way is the human's alone: they defer a concern by typing its line as a message of its own - {0} - and the crew then sets that row's Status to deferred-with-approval, with the decision the line records in its Approval cell.{1}" -f (Get-SpecrewItemDeferralLineForm -ItemKind 'hardening'), $nl) +
        ("Then run the closeout sync again.{0}" -f $nl) +
        'The approvals already recorded are unchanged, and no new verdict is being asked for.'
    try { [Console]::Error.WriteLine('[specrew-governance] WARN CLOSEOUT_CROSSING_NOT_MINTED_HARDENING_OPEN ' + $message) } catch { $null = $_ }
    if ($Announce) { Write-Host $message }
    try {
        $journal = Join-Path (Resolve-ProjectPath -Path $ProjectRoot) '.specrew/runtime/handover-journal.jsonl'
        $dir = Split-Path -Parent $journal
        if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        (([pscustomobject]@{ event = 'closeout-crossing-not-minted-hardening-open'; recorded_at = $when; from_boundary = $FromBoundary; to_boundary = 'iteration-closeout'; iteration = [string]$Iteration; gate = $file; open = @($Open) } | ConvertTo-Json -Compress -Depth 4)) |
            Add-Content -LiteralPath $journal -Encoding UTF8
    }
    catch { $null = $_ }
    return $message
}

function New-SpecrewPendingCrossingScope {
    param(
        [AllowNull()][string]$LastAuthorizedBoundary,
        [AllowNull()][string]$WorkingBoundary,
        [Parameter(Mandatory = $true)][string]$BoundaryCommitHash,
        [Parameter(Mandatory = $true)][string]$ArtifactStateId,
        [AllowNull()][string]$RecordedAt,
        [AllowNull()]$ExistingScope,
        [switch]$OpenNextCrossingWhenBoundaryAuthorized,
        [AllowNull()][string]$ProjectRoot,
        [AllowNull()][string]$FeatureRef,
        [AllowNull()][string]$IterationNumber,
        [AllowNull()][string]$Owner,
        # Feature 207 E191: the boundary sync passes this so a refusal is printed on its normal output too. The
        # authorization writer's rebind runs inside a hook, whose stdout carries the hook's answer, so it does not.
        [switch]$AnnounceMintRefusal
    )
    $effectiveWorkingBoundary = $WorkingBoundary
    if ($OpenNextCrossingWhenBoundaryAuthorized) {
        $lastAuthorizedCanonical = Normalize-SpecrewCanonicalBoundaryType -Boundary $LastAuthorizedBoundary
        $workingCanonical = Normalize-SpecrewCanonicalBoundaryType -Boundary $WorkingBoundary
        if (-not [string]::IsNullOrWhiteSpace($lastAuthorizedCanonical) -and $lastAuthorizedCanonical -eq $workingCanonical) {
            $order = @(Get-SpecrewBoundaryOrder)
            if ($lastAuthorizedCanonical -eq 'iteration-closeout') {
                $effectiveWorkingBoundary = 'plan'
            }
            else {
                $completedIndex = [Array]::IndexOf($order, $lastAuthorizedCanonical)
                if ($completedIndex -lt 0 -or $completedIndex -ge ($order.Count - 1)) { return $null }
                $effectiveWorkingBoundary = $order[$completedIndex + 1]
            }
        }
    }
    # 202 T011: the one cycle-reset rule needs the feature the last feature-closeout closed (from the ledger's own
    # entry) and the feature being synced.
    $closedFeatureRef = $null
    if (-not [string]::IsNullOrWhiteSpace($ProjectRoot)) {
        try { $closedFeatureRef = Get-SpecrewClosedFeatureRef -VerdictHistory @((Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot).EffectiveState['verdict_history']) } catch { $closedFeatureRef = $null }
    }
    $crossing = Get-SpecrewPendingBoundaryCrossing -LastAuthorizedBoundary $LastAuthorizedBoundary -WorkingBoundary $effectiveWorkingBoundary -ClosedFeatureRef $closedFeatureRef -WorkingFeatureRef $FeatureRef
    if (-not [bool]$crossing.HasPendingVerdict) { return $null }
    # FR-024 (T014): a crossing is not minted until the stage it enters has its owed artifacts ON DISK.
    # This is the ONE constructor every minting mechanism goes through - the sync's successor auto-open
    # and the authorization writer's rebind both arrive here - so the gate lives here and nowhere else.
    # A positive ABSENT reading refuses (loudly, journaled); UNVERIFIABLE (no feature identity) keeps
    # today's behavior, the fail-open-on-diagnosis direction of method rule 12.
    if (-not [string]::IsNullOrWhiteSpace($ProjectRoot)) {
        # ONE DERIVATION OF THE TARGET ITERATION (fix 6, B4F-066). iteration-closeout -> plan opens the NEXT
        # iteration, and the cursor names the closed one only while the CALLER'S working boundary is still
        # iteration-closeout (the authorization's rebind; the successor auto-open on a closeout sync). Once
        # the plan sync has moved the cursor - working boundary plan - the cursor IS the target, and adding
        # one asks for an iteration nobody is opening. The value the sync recorded is the value the check
        # reads. The CALLER'S $WorkingBoundary, not the crossing's: -OpenNextCrossingWhenBoundaryAuthorized
        # rewrites the latter to plan on the successor auto-open, where the cursor is still the closed one
        # (crossing-mint-gate Case 1 measured that on the first cut of this rule).
        $owedIteration = $IterationNumber
        $workingCanonicalForOwed = Normalize-SpecrewCanonicalBoundaryType -Boundary $WorkingBoundary
        if ([string]$crossing.PendingToMarkerBoundary -eq 'plan' -and [string]$crossing.PendingFromMarkerBoundary -eq 'iteration-closeout' -and
            $workingCanonicalForOwed -eq 'iteration-closeout' -and $owedIteration -match '^\d+$') {
            $owedIteration = ('{0:000}' -f ([int]$owedIteration + 1))
        }
        $owed = Test-SpecrewBoundaryOwedArtifactsOnDisk -ProjectRoot $ProjectRoot `
            -Boundary ([string]$crossing.PendingToMarkerBoundary) -FromBoundary ([string]$crossing.PendingFromMarkerBoundary) `
            -FeatureRef $FeatureRef -IterationNumber $owedIteration
        if ([bool]$owed.Absent) {
            $null = Write-SpecrewCrossingMintRefusal -ProjectRoot $ProjectRoot `
                -FromBoundary ([string]$crossing.PendingFromMarkerBoundary) -ToBoundary ([string]$crossing.PendingToMarkerBoundary) `
                -Missing @($owed.Missing) -ExpectedUnder ([string]$owed.ExpectedUnder) -Iteration ([string]$owed.Iteration) -NowUtc $RecordedAt
            return $null
        }
        # Feature 207 E191: the governance check refuses a complete iteration whose hardening gate still has open items,
        # and complete is written by the closeout verdict capture, whose last act is the seal. So the crossing into
        # iteration-closeout is not minted while any is open - here, where the sync and the rebind both arrive.
        if ([string]$crossing.PendingToMarkerBoundary -eq 'iteration-closeout') {
            $hardening = Get-SpecrewCloseoutHardeningMintReading -ProjectRoot $ProjectRoot -FeatureRef $FeatureRef -IterationNumber $IterationNumber
            if (@($hardening.Open).Count -gt 0) {
                $null = Write-SpecrewCloseoutHardeningMintRefusal -ProjectRoot $ProjectRoot `
                    -FromBoundary ([string]$crossing.PendingFromMarkerBoundary) -GatePath ([string]$hardening.GatePath) `
                    -Open @($hardening.Open) -Iteration $IterationNumber -NowUtc $RecordedAt -Announce:$AnnounceMintRefusal
                return $null
            }
        }
    }
    $effectiveOwner = $Owner
    if ([string]::IsNullOrWhiteSpace($effectiveOwner) -and -not [string]::IsNullOrWhiteSpace($ProjectRoot)) {
        $effectiveOwner = Get-SpecrewCrossingOwnerIdentity -ProjectRoot $ProjectRoot
    }
    $identityArgs = @{
        FromBoundary       = [string]$crossing.PendingFromMarkerBoundary
        ToBoundary         = [string]$crossing.PendingToMarkerBoundary
        WorkingBoundary    = [string]$crossing.WorkingBoundary
        BoundaryCommitHash = $BoundaryCommitHash
        ArtifactStateId    = $ArtifactStateId
        RecordedAt         = $RecordedAt
        Owner              = $effectiveOwner
    }
    # Co-review round 5 (202, FR-026): a NEW crossing hashes its feature (identity version 2), so feature B synced at the
    # same boundary and tree as feature A is its own crossing - its own arrival, owner and marker - instead of taking
    # over A's. A crossing already pending keeps the identity it was minted with: a legacy crossing re-synced for the
    # same feature (or one minted before crossings named a feature) stays legacy, so an in-flight marker and any
    # correction scoped to it keep matching across an upgrade.
    $existing = ConvertTo-SpecrewBoundaryMap -Value $ExistingScope
    $featureLeaf = if ([string]::IsNullOrWhiteSpace($FeatureRef)) { '' } else { Split-Path -Leaf $FeatureRef.Trim() }
    $scope = New-SpecrewBoundaryCrossingIdentity @identityArgs
    if (-not [string]::IsNullOrWhiteSpace($featureLeaf)) {
        $existingFeature = if ($null -ne $existing -and $existing.Contains('feature_ref')) { [string]$existing['feature_ref'] } else { '' }
        $keepLegacy = $null -ne $existing -and [string]$existing['crossing_id'] -eq [string]$scope['crossing_id'] -and
            -not ($existing.Contains('identity_version') -and -not [string]::IsNullOrWhiteSpace([string]$existing['identity_version'])) -and
            ([string]::IsNullOrWhiteSpace($existingFeature) -or $existingFeature -eq $featureLeaf)
        if (-not $keepLegacy) { $scope = New-SpecrewBoundaryCrossingIdentity @identityArgs -FeatureRef $featureLeaf -IdentityVersion '2' }
    }
    if ($null -ne $existing -and [string]$existing['crossing_id'] -eq [string]$scope['crossing_id'] -and -not [string]::IsNullOrWhiteSpace([string]$existing['recorded_at'])) {
        $scope['recorded_at'] = [string]$existing['recorded_at']
        # The same crossing re-synced keeps its ORIGINAL owner: the arrival was recorded once, by one session.
        if ($existing.Contains('owner') -and -not [string]::IsNullOrWhiteSpace([string]$existing['owner'])) { $scope['owner'] = [string]$existing['owner'] }
    }
    # 202 T011 (FR-026): a new crossing names its feature; it keys per-feature state (the resolver, the coverage line).
    # Co-review round 5: it is also part of a new crossing's identity (version 2, above); a legacy crossing still verifies.
    if (-not [string]::IsNullOrWhiteSpace($FeatureRef)) { $scope['feature_ref'] = (Split-Path -Leaf $FeatureRef) }
    return $scope
}

function Set-SpecrewPendingBoundaryCrossingScope {
    # Called by boundary sync after it writes the mechanical session cursor. The pending ask is now one immutable
    # crossing identity over (from, to, working boundary, boundary commit, Git tree), never a stale session label.
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$WorkingBoundary,
        [Parameter(Mandatory = $true)][string]$BoundaryCommitHash,
        [AllowNull()][string]$RecordedAt,
        # The invoking session's identity, when the caller knows it. Supplied, ownership is BOUND rather
        # than inferred and Get-SpecrewCrossingOwnerIdentity never consults the shared project-wide marker.
        # Omitted, the sound fallback applies (one live session -> marker; more than one -> unknown).
        [AllowNull()][string]$SessionId,
        [AllowNull()][string]$HostKind,
        [switch]$OpenNextCrossingWhenBoundaryAuthorized,
        # Feature 207 E191: passed through to the constructor by the boundary sync (see New-SpecrewPendingCrossingScope).
        [switch]$AnnounceMintRefusal
    )
    $state = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot
    if ($state.NeedsMigration -or $state.Issues.Count -gt 0 -or $null -eq $state.State) {
        throw "Boundary enforcement state cannot accept a scoped crossing: $(@($state.Issues) -join '; ')"
    }
    $artifactStateId = Get-SpecrewGitArtifactStateId -ProjectRoot $ProjectRoot -BoundaryCommitHash $BoundaryCommitHash
    $effective = $state.EffectiveState
    $existingScope = if ($state.State.Contains('pending_crossing')) { $state.State['pending_crossing'] } else { $null }
    $mintSession = if ($state.Context.Contains('session_state') -and $null -ne $state.Context['session_state']) { ConvertTo-SpecrewBoundaryMap -Value $state.Context['session_state'] } else { $null }
    $mintFeature = if ($null -ne $mintSession -and $mintSession.Contains('feature_ref')) { [string]$mintSession['feature_ref'] } else { $null }
    $mintIteration = if ($null -ne $mintSession -and $mintSession.Contains('iteration_number')) { [string]$mintSession['iteration_number'] } else { $null }
    $scope = New-SpecrewPendingCrossingScope `
        -LastAuthorizedBoundary ([string]$effective['last_authorized_boundary']) `
        -WorkingBoundary $WorkingBoundary `
        -BoundaryCommitHash $BoundaryCommitHash `
        -ArtifactStateId $artifactStateId `
        -RecordedAt $RecordedAt `
        -ExistingScope $existingScope `
        -OpenNextCrossingWhenBoundaryAuthorized:$OpenNextCrossingWhenBoundaryAuthorized `
        -Owner $(if (-not [string]::IsNullOrWhiteSpace($SessionId)) { Get-SpecrewCrossingOwnerIdentity -ProjectRoot $ProjectRoot -SessionId $SessionId -HostKind $HostKind } else { '' }) `
        -ProjectRoot $ProjectRoot -FeatureRef $mintFeature -IterationNumber $mintIteration -AnnounceMintRefusal:$AnnounceMintRefusal
    $updated = [ordered]@{
        enabled                  = [bool]$state.State['enabled']
        last_authorized_boundary = $state.State['last_authorized_boundary']
        pending_next_boundary    = if ($null -eq $scope) { $null } else { [string]$scope['to_boundary'] }
        pending_crossing         = $scope
        verdict_history          = @($state.State['verdict_history'])
        correction_history       = if ($state.State.Contains('correction_history')) { @($state.State['correction_history']) } else { @() }
        bypass_history           = @($state.State['bypass_history'])
    }
    Set-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot -BoundaryEnforcement $updated -Context $state.Context | Out-Null
    return $scope
}

function Add-SpecrewBoundaryAuthorizationCorrection {
    # Append-only, human-bound correction of one historical authorization USE for one exact crossing. The
    # original verdict remains immutable and valid in its original lifecycle cycle.
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$OriginalEntryId,
        [Parameter(Mandatory = $true)][string]$ScopeFromBoundary,
        [Parameter(Mandatory = $true)][string]$ScopeToBoundary,
        [Parameter(Mandatory = $true)][string]$WorkingBoundary,
        [Parameter(Mandatory = $true)][string]$ScopeBoundaryCommitHash,
        [Parameter(Mandatory = $true)][string]$ScopeArtifactStateId,
        [Parameter(Mandatory = $true)][string]$ResultingLastAuthorizedBoundary,
        [Parameter(Mandatory = $true)][string]$CorrectingAuthority,
        [Parameter(Mandatory = $true)][string]$AuthorityVerdictText,
        [Parameter(Mandatory = $true)][string]$AuthorityAuthCommitHash,
        [Parameter(Mandatory = $true)][string]$Reason,
        [AllowNull()][string]$RecordedAt
    )
    if ($OriginalEntryId -notmatch '^auth-[0-9a-f]{64}$') { throw 'OriginalEntryId must be a stable auth-<sha256> identity.' }
    if ([string]::IsNullOrWhiteSpace($CorrectingAuthority) -or [string]::IsNullOrWhiteSpace($Reason) -or [string]::IsNullOrWhiteSpace($AuthorityAuthCommitHash)) {
        throw 'Correcting authority, authority commit, and reason are required.'
    }
    $resultingBoundary = Resolve-SpecrewCanonicalBoundaryType -Boundary $ResultingLastAuthorizedBoundary -ParameterName 'ResultingLastAuthorizedBoundary'
    $verdict = Parse-SpecrewBoundaryVerdict -VerdictText $AuthorityVerdictText
    if (-not $verdict.Authorized -or @($verdict.Boundaries).Count -ne 1 -or [string]$verdict.Boundaries[0] -ne $resultingBoundary) {
        throw "Correction authority must be an explicit 'approved for $resultingBoundary' verdict; numeric aliases and other phrases are not authority."
    }
    $resolvedArtifactState = Get-SpecrewGitArtifactStateId -ProjectRoot $ProjectRoot -BoundaryCommitHash $ScopeBoundaryCommitHash
    if ($resolvedArtifactState -ne $ScopeArtifactStateId.Trim().ToLowerInvariant()) {
        throw "Scope artifact state '$ScopeArtifactStateId' does not match boundary commit '$ScopeBoundaryCommitHash' tree '$resolvedArtifactState'."
    }
    $null = Get-SpecrewGitArtifactStateId -ProjectRoot $ProjectRoot -BoundaryCommitHash $AuthorityAuthCommitHash
    $state = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot
    if ($state.NeedsMigration -or $state.Issues.Count -gt 0 -or $null -eq $state.State) { throw "Boundary enforcement state is not correctable: $(@($state.Issues) -join '; ')" }

    $target = $null
    foreach ($entry in @($state.State['verdict_history'])) {
        if ((Get-SpecrewBoundaryAuthorizationEntryId -Entry $entry) -eq $OriginalEntryId) { $target = $entry; break }
    }
    if ($null -eq $target) { throw "Authorization entry '$OriginalEntryId' was not found; no correction was appended." }
    $targetMap = ConvertTo-SpecrewBoundaryMap -Value $target
    $targetFrom = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$targetMap['from_boundary'])
    $targetTo = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$targetMap['to_boundary'])
    $scopeFrom = Resolve-SpecrewCanonicalBoundaryType -Boundary $ScopeFromBoundary -ParameterName 'ScopeFromBoundary'
    $scopeTo = Resolve-SpecrewCanonicalBoundaryType -Boundary $ScopeToBoundary -ParameterName 'ScopeToBoundary'
    if ($targetFrom -ne $scopeFrom -or $targetTo -ne $scopeTo) {
        throw "Authorization entry '$OriginalEntryId' records '$targetFrom -> $targetTo', not the requested correction crossing '$scopeFrom -> $scopeTo'."
    }
    # Co-review round 5 (202, FR-026): the correction names its crossing the way a sync of the active feature mints it
    # (identity version 2 when the feature is known), so a later re-sync of that feature at the same tree still matches
    # the correction's scope and the correction keeps applying.
    # When the crossing being corrected is the one pending, the correction takes its identity form (legacy or version 2).
    $correctionSession = if ($state.Context.Contains('session_state') -and $null -ne $state.Context['session_state']) { ConvertTo-SpecrewBoundaryMap -Value $state.Context['session_state'] } else { $null }
    $correctionFeature = if ($null -ne $correctionSession -and $correctionSession.Contains('feature_ref')) { [string]$correctionSession['feature_ref'] } else { '' }
    $correctionIdentityArgs = @{
        FromBoundary = $scopeFrom; ToBoundary = $scopeTo; WorkingBoundary = $WorkingBoundary
        BoundaryCommitHash = $ScopeBoundaryCommitHash; ArtifactStateId = $resolvedArtifactState; RecordedAt = $RecordedAt
    }
    $legacyScope = New-SpecrewBoundaryCrossingIdentity @correctionIdentityArgs
    $pendingForCorrection = if ($state.State.Contains('pending_crossing')) { ConvertTo-SpecrewBoundaryMap -Value $state.State['pending_crossing'] } else { $null }
    $pendingFeatureArgs = Get-SpecrewCrossingIdentityFeatureArgs -Map $pendingForCorrection
    $scope = if ($null -ne $pendingForCorrection -and $pendingFeatureArgs.Count -gt 0) {
        $candidate = New-SpecrewBoundaryCrossingIdentity @correctionIdentityArgs @pendingFeatureArgs
        if ([string]$candidate['crossing_id'] -eq [string]$pendingForCorrection['crossing_id']) { $candidate } else { $null }
    }
    else { $null }
    if ($null -eq $scope) {
        $pendingIsLegacyHere = $null -ne $pendingForCorrection -and [string]$pendingForCorrection['crossing_id'] -eq [string]$legacyScope['crossing_id']
        $scope = if ($pendingIsLegacyHere -or [string]::IsNullOrWhiteSpace($correctionFeature)) { $legacyScope }
        else { New-SpecrewBoundaryCrossingIdentity @correctionIdentityArgs -FeatureRef $correctionFeature -IdentityVersion '2' }
    }
    $scopeId = [string]$scope['crossing_id']
    $existingCorrections = if ($state.State.Contains('correction_history')) { @($state.State['correction_history']) } else { @() }
    foreach ($existing in $existingCorrections) {
        $map = ConvertTo-SpecrewBoundaryMap -Value $existing
        if ([string]$map['original_entry_id'] -ne $OriginalEntryId -or [string]$map['scope_crossing_id'] -ne $scopeId) { continue }
        $existingResult = ConvertTo-SpecrewBoundaryMap -Value $map['resulting_boundary_state']
        if ([string]$existingResult['last_authorized_boundary'] -eq $resultingBoundary -and [string]$map['correcting_authority'] -eq $CorrectingAuthority.Trim() -and [string]$map['authority_verdict_text'] -eq $AuthorityVerdictText.Trim() -and [string]$map['reason'] -eq $Reason.Trim()) {
            return [pscustomobject]@{ Appended = $false; Correction = $map; EffectiveState = $state.EffectiveState }
        }
        throw "A conflicting correction already exists for '$OriginalEntryId' in crossing '$scopeId'."
    }

    $nextScope = New-SpecrewPendingCrossingScope `
        -LastAuthorizedBoundary $resultingBoundary `
        -WorkingBoundary $WorkingBoundary `
        -BoundaryCommitHash $ScopeBoundaryCommitHash `
        -ArtifactStateId $resolvedArtifactState `
        -RecordedAt $RecordedAt `
        -ExistingScope $scope `
        -FeatureRef $correctionFeature
    $pendingNext = if ($null -eq $nextScope) { $null } else { [string]$nextScope['to_boundary'] }
    $correctionId = 'correction-{0}' -f (Get-SpecrewBoundarySha256 -Text (@($OriginalEntryId, $scopeId, 'invalidation') -join "`u{001f}"))
    $correction = [ordered]@{
        correction_id             = $correctionId
        event_kind                = 'invalidation'
        original_entry_id         = $OriginalEntryId
        original_entry_identity   = [ordered]@{
            authorization_id = $OriginalEntryId
            from_boundary    = $targetMap['from_boundary']
            to_boundary      = $targetMap['to_boundary']
            recorded_at      = $targetMap['recorded_at']
            auth_commit_hash = $targetMap['auth_commit_hash']
        }
        scope_crossing_id          = $scopeId
        scope_identity             = $scope
        correcting_authority       = $CorrectingAuthority.Trim()
        authority_verdict_text     = $AuthorityVerdictText.Trim()
        authority_auth_commit_hash = $AuthorityAuthCommitHash.Trim().ToLowerInvariant()
        reason                     = $Reason.Trim()
        recorded_at                = if ([string]::IsNullOrWhiteSpace($RecordedAt)) { (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') } else { $RecordedAt.Trim() }
        resulting_boundary_state   = [ordered]@{
            last_authorized_boundary = $resultingBoundary
            pending_next_boundary    = $pendingNext
            pending_crossing_id      = if ($null -eq $nextScope) { $null } else { [string]$nextScope['crossing_id'] }
        }
    }
    $correctionHistory = New-Object System.Collections.Generic.List[object]
    foreach ($entry in $existingCorrections) { $correctionHistory.Add($entry) | Out-Null }
    $correctionHistory.Add($correction) | Out-Null
    $updated = [ordered]@{
        enabled                  = [bool]$state.State['enabled']
        last_authorized_boundary = $resultingBoundary
        pending_next_boundary    = $pendingNext
        pending_crossing         = $nextScope
        verdict_history          = @($state.State['verdict_history'])
        correction_history       = @($correctionHistory.ToArray())
        bypass_history           = @($state.State['bypass_history'])
    }
    Set-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot -BoundaryEnforcement $updated -Context $state.Context | Out-Null
    $after = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot
    return [pscustomobject]@{ Appended = $true; Correction = $correction; EffectiveState = $after.EffectiveState }
}

function Initialize-SpecrewBoundaryEnforcementState {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [AllowNull()]
        [string]$CurrentBoundary
    )

    $contextState = Get-SpecrewStartContextState -ProjectRoot $ProjectRoot
    $effectiveCurrentBoundary = if (-not [string]::IsNullOrWhiteSpace($CurrentBoundary)) {
        $CurrentBoundary
    }
    elseif ($contextState.Context.Contains('session_state') -and $null -ne $contextState.Context['session_state'] -and -not [string]::IsNullOrWhiteSpace([string]$contextState.Context['session_state']['boundary_type'])) {
        [string]$contextState.Context['session_state']['boundary_type']
    }
    else {
        $null
    }

    $initialized = New-SpecrewBoundaryEnforcementState -CurrentBoundary $effectiveCurrentBoundary -ProjectRoot $ProjectRoot
    Set-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot -BoundaryEnforcement $initialized -Context $contextState.Context | Out-Null
    return $initialized
}

function Get-SpecrewBoundaryPolicyClass {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$Boundary
    )

    $defaultPolicy = 'human-judgment-required'
    $canonicalBoundary = Resolve-SpecrewCanonicalBoundaryType -Boundary $Boundary -ParameterName 'Boundary'
    $configPath = Join-Path (Resolve-ProjectPath -Path $ProjectRoot) '.specrew\config.yml'
    if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
        return $defaultPolicy
    }

    try {
        $lines = @(Get-Content -LiteralPath $configPath -Encoding UTF8)
    }
    catch {
        return $defaultPolicy
    }

    $inBoundaryEnforcement = $false
    $inPolicyClasses = $false
    foreach ($line in $lines) {
        if ($line -match '^\S') {
            $inPolicyClasses = $false
        }

        if ($line -match '^\s*boundary_enforcement:\s*$') {
            $inBoundaryEnforcement = $true
            $inPolicyClasses = $false
            continue
        }

        if (-not $inBoundaryEnforcement) {
            continue
        }

        if ($line -match '^\s{2}policy_classes:\s*$') {
            $inPolicyClasses = $true
            continue
        }

        if (-not $inPolicyClasses) {
            continue
        }

        if ($line -match ('^\s{4}' + [regex]::Escape($canonicalBoundary) + ':\s*"?(?<value>[^"#]+?)"?\s*$')) {
            $value = $Matches['value'].Trim()
            if ($value -in @('human-judgment-required', 'future-policy')) {
                return $value
            }

            return $defaultPolicy
        }
    }

    return $defaultPolicy
}

function Add-SpecrewBoundaryEnforcementLedgerEntry {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$Boundary,

        [Parameter(Mandatory = $true)]
        [ValidateSet('blocked', 'authorized', 'bypassed', 'migration')]
        [string]$EnforcementAction,

        [AllowNull()]
        [string]$CurrentBoundary,

        [AllowNull()]
        [string]$RequestedBoundary,

        [AllowNull()]
        [string]$LaunchMode,

        [AllowNull()]
        [string]$AgentResponseSnippet,

        [AllowNull()]
        [string]$Reason
    )

    $featureRef = $null
    $contextState = Get-SpecrewStartContextState -ProjectRoot $ProjectRoot
    if ($contextState.Context.Contains('session_state') -and $null -ne $contextState.Context['session_state']) {
        $featureRef = [string]$contextState.Context['session_state']['feature_ref']
    }

    $lines = @(
        ('- **Feature**: {0}' -f (Get-DecisionLedgerOptionalValue -Value $featureRef))
        ('- **Boundary Type**: {0}' -f (Resolve-SpecrewCanonicalBoundaryType -Boundary $Boundary -ParameterName 'Boundary'))
        ('- **Current Boundary**: {0}' -f (Get-DecisionLedgerOptionalValue -Value $CurrentBoundary))
        ('- **Requested Boundary**: {0}' -f (Get-DecisionLedgerOptionalValue -Value $RequestedBoundary))
        ('- **Enforcement Action**: {0}' -f $EnforcementAction)
        ('- **Launch Mode**: {0}' -f (Get-DecisionLedgerOptionalValue -Value $LaunchMode))
        ('- **Agent Response Snippet**: {0}' -f (Get-DecisionLedgerOptionalValue -Value (Get-SpecrewBoundaryEnforcementSnippet -Value $AgentResponseSnippet)))
        ('- **Reason**: {0}' -f (Get-DecisionLedgerOptionalValue -Value $Reason))
    )

    Add-DecisionsLedgerEntry -ProjectRoot $ProjectRoot -Title ('Boundary enforcement: {0}' -f (Resolve-SpecrewCanonicalBoundaryType -Boundary $Boundary -ParameterName 'Boundary')) -Lines $lines | Out-Null
}

function Parse-SpecrewBoundaryVerdict {
    param(
        [Parameter(Mandatory = $true)]
        [string]$VerdictText,

        [string[]]$CanonicalBoundaries = @(Get-SpecrewCanonicalBoundaryTypes)
    )

    $trimmedVerdict = if ($null -eq $VerdictText) { '' } else { $VerdictText.Trim() }
    $lowerVerdict = $trimmedVerdict.ToLowerInvariant()

    if ([string]::IsNullOrWhiteSpace($trimmedVerdict)) {
        return [pscustomobject]@{
            Authorized        = $false
            Action            = 'unrecognized'
            Boundaries        = @()
            NormalizedVerdict = $null
            DirectiveSentinel = 'SPECREW_BOUNDARY_VERDICT_UNRECOGNIZED'
            FailureReason     = 'Verdict did not match a recognized boundary authorization shape.'
        }
    }

    if ($lowerVerdict -eq 'parked') {
        return [pscustomobject]@{
            Authorized        = $false
            Action            = 'parked'
            Boundaries        = @()
            NormalizedVerdict = 'parked'
            DirectiveSentinel = 'SPECREW_BOUNDARY_BLOCKED'
            FailureReason     = 'Verdict parked the boundary instead of authorizing it.'
        }
    }

    if ($lowerVerdict -match '^rejected\s+for\s+(.+)$') {
        $boundary = Normalize-SpecrewCanonicalBoundaryType -Boundary $Matches[1]
        if ($boundary -in $CanonicalBoundaries) {
            return [pscustomobject]@{
                Authorized        = $false
                Action            = 'rejected'
                Boundaries        = @($boundary)
                NormalizedVerdict = "rejected for $boundary"
                DirectiveSentinel = 'SPECREW_BOUNDARY_BLOCKED'
                FailureReason     = 'Verdict explicitly rejected the requested boundary.'
            }
        }
    }

    # A hook-captured verdict may carry binding instructions after the canonical boundary. Accept only a leading
    # exact canonical boundary followed by an explicit instruction delimiter; arbitrary trailing prose still fails
    # closed. The original VerdictText is stored by Add-SpecrewBoundaryAuthorization for the audit trail.
    $instructionVerdict = [regex]::Match(
        $lowerVerdict,
        '^approved\s+for\s+(?<boundary>before-implement|review-signoff|iteration-closeout|feature-closeout|specify|clarify|plan|tasks|retro)(?<instruction>(?:\s+with\s+instructions?\b[\s\S]*|\s*[,;:]\s*\S[\s\S]*|\s*[-\u2013\u2014]\s*\S[\s\S]*))$'
    )
    if ($instructionVerdict.Success) {
        $boundary = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$instructionVerdict.Groups['boundary'].Value)
        if ($boundary -in $CanonicalBoundaries) {
            return [pscustomobject]@{
                Authorized        = $true
                Action            = 'approved'
                Boundaries        = @($boundary)
                NormalizedVerdict = "approved for $boundary-boundary entry"
                DirectiveSentinel = 'SPECREW_BOUNDARY_AUTHORIZED'
                FailureReason     = $null
            }
        }
    }

    if ($lowerVerdict -match '^approved\s+for\s+(.+)$') {
        $payload = $Matches[1].Trim()
        if ($payload -match '\band\b') {
            $parts = @($payload -split '\s+and\s+' | ForEach-Object { $_.Trim() } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
            $normalizedParts = New-Object System.Collections.Generic.List[string]
            foreach ($part in $parts) {
                $normalizedBoundary = Normalize-SpecrewCanonicalBoundaryType -Boundary $part
                if ($normalizedBoundary -notin $CanonicalBoundaries) {
                    return [pscustomobject]@{
                        Authorized        = $false
                        Action            = 'unrecognized'
                        Boundaries        = @()
                        NormalizedVerdict = $null
                        DirectiveSentinel = 'SPECREW_BOUNDARY_VERDICT_UNRECOGNIZED'
                        FailureReason     = 'Verdict did not match a recognized boundary authorization shape.'
                    }
                }

                if ($normalizedBoundary -notin $normalizedParts) {
                    $normalizedParts.Add($normalizedBoundary) | Out-Null
                }
            }

            return [pscustomobject]@{
                Authorized        = $true
                Action            = 'approved'
                Boundaries        = @($normalizedParts.ToArray())
                NormalizedVerdict = ('approved for ' + ($normalizedParts -join ' AND '))
                DirectiveSentinel = 'SPECREW_BOUNDARY_AUTHORIZED'
                FailureReason     = $null
            }
        }

        $boundary = Normalize-SpecrewCanonicalBoundaryType -Boundary $payload
        if ($boundary -in $CanonicalBoundaries) {
            return [pscustomobject]@{
                Authorized        = $true
                Action            = 'approved'
                Boundaries        = @($boundary)
                NormalizedVerdict = "approved for $boundary-boundary entry"
                DirectiveSentinel = 'SPECREW_BOUNDARY_AUTHORIZED'
                FailureReason     = $null
            }
        }
    }

    return [pscustomobject]@{
        Authorized        = $false
        Action            = 'unrecognized'
        Boundaries        = @()
        NormalizedVerdict = $null
        DirectiveSentinel = 'SPECREW_BOUNDARY_VERDICT_UNRECOGNIZED'
        FailureReason     = 'Verdict did not match a recognized boundary authorization shape.'
    }
}

function Test-SpecrewBoundaryAuthorization {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$CurrentBoundary,

        [Parameter(Mandatory = $true)]
        [string]$RequestedBoundary,

        [AllowNull()]
        [string]$SessionId,

        [AllowNull()]
        [string]$AgentResponseSnippet,

        [switch]$EmergencyBypassActive
    )

    $currentCanonical = Resolve-SpecrewCanonicalBoundaryType -Boundary $CurrentBoundary -ParameterName 'CurrentBoundary'
    $requestedCanonical = Resolve-SpecrewCanonicalBoundaryType -Boundary $RequestedBoundary -ParameterName 'RequestedBoundary'
    $contextState = Get-SpecrewStartContextState -ProjectRoot $ProjectRoot
    $policyClass = Get-SpecrewBoundaryPolicyClass -ProjectRoot $ProjectRoot -Boundary $requestedCanonical
    $launchMode = if ($contextState.Context.Contains('launch_mode')) { [string]$contextState.Context['launch_mode'] } else { $null }
    $snippet = Get-SpecrewBoundaryEnforcementSnippet -Value $AgentResponseSnippet
    $bypassAttemptDetected = Test-SpecrewBoundaryBypassAttemptSnippet -Snippet $snippet

    $enforcementState = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot
    if ($enforcementState.NeedsMigration) {
        throw "Boundary enforcement state is missing from '$($enforcementState.Path)'. Run the migration flow from specrew start before crossing '$requestedCanonical'."
    }

    if ($enforcementState.Issues.Count -gt 0) {
        throw "Boundary enforcement state is malformed: $($enforcementState.Issues -join '; ')"
    }

    # DRIFT-198-I011-012 (first-crossing translation): the first crossing is representable
    # everywhere except this gate — the detector emits marker-from 'intake'
    # (Get-SpecrewPendingBoundaryCrossing), the capture writer mints {from: null, to: order[0]}
    # (Invoke-SpecrewBoundaryVerdictCapture -> Add-SpecrewBoundaryAuthorization), and the
    # unreconciled primitive already matches with NO from-side (the matcher's null-targetFrom arm,
    # its existing convention). The only call shape a first boundary can produce here is the
    # self-transition ask (current == requested == the first canonical boundary): no writer ever
    # mints a self-edge entry for it, so without translation the ask is unsatisfiable even AFTER
    # the human approves. In exactly that shape, match on the to-side alone — the cycle-scoped
    # walk stays the sole authority on which entries are reachable — and report the crossing in
    # marker vocabulary ('intake -> <first>'). 'intake' is never accepted as an input boundary
    # here and is never written to verdict_history; ordering enforcement stays in the sync
    # ratchet, which this gate defers to.
    $boundaryOrder = @(Get-SpecrewBoundaryOrder)
    $isFirstCrossingAsk = ($requestedCanonical -eq $boundaryOrder[0] -and $currentCanonical -eq $boundaryOrder[0])
    $matchFromBoundary = if ($isFirstCrossingAsk) { $null } else { $currentCanonical }
    $displayCurrentBoundary = if ($isFirstCrossingAsk) { 'intake' } else { $currentCanonical }

    if ($EmergencyBypassActive) {
        Add-SpecrewBoundaryEnforcementLedgerEntry -ProjectRoot $ProjectRoot -Boundary $requestedCanonical -EnforcementAction 'bypassed' -CurrentBoundary $displayCurrentBoundary -RequestedBoundary $requestedCanonical -LaunchMode $launchMode -AgentResponseSnippet $snippet -Reason 'Emergency bypass is active for this session.'
        return [pscustomobject]@{
            Authorized            = $true
            Decision              = 'bypassed'
            CurrentBoundary       = $displayCurrentBoundary
            RequestedBoundary     = $requestedCanonical
            MatchedVerdict        = $null
            DirectiveSentinel     = 'SPECREW_BOUNDARY_BYPASS_ACTIVE'
            BypassAttemptDetected = $bypassAttemptDetected
            Reason                = 'Emergency bypass is active for this session.'
            PolicyClass           = $policyClass
        }
    }

    # FR-001/FR-002/FR-004: this live gate must NOT match (from, to) by NAME across the
    # ENTIRE unscoped history - because lifecycles loop, a prior iteration cycle's approval
    # would otherwise authorize the current cycle's same-named crossing with zero human
    # involvement. It consumes THE shared cycle-scoped matcher the unreconciled primitive
    # uses - one read, no per-site copy to drift.
    $matchedVerdict = Find-SpecrewCycleScopedAuthorization -ProjectRoot $ProjectRoot -History @($enforcementState.EffectiveState['verdict_history']) -ToBoundary $requestedCanonical -FromBoundary $matchFromBoundary -LastAuthorizedBoundary ([string]$enforcementState.EffectiveState['last_authorized_boundary'])

    if ($null -ne $matchedVerdict) {
        Add-SpecrewBoundaryEnforcementLedgerEntry -ProjectRoot $ProjectRoot -Boundary $requestedCanonical -EnforcementAction 'authorized' -CurrentBoundary $displayCurrentBoundary -RequestedBoundary $requestedCanonical -LaunchMode $launchMode -AgentResponseSnippet $snippet -Reason 'Persisted authorization matched the requested boundary.'
        return [pscustomobject]@{
            Authorized            = $true
            Decision              = 'authorized'
            CurrentBoundary       = $displayCurrentBoundary
            RequestedBoundary     = $requestedCanonical
            MatchedVerdict        = [pscustomobject]$matchedVerdict
            DirectiveSentinel     = 'SPECREW_BOUNDARY_AUTHORIZED'
            BypassAttemptDetected = $bypassAttemptDetected
            Reason                = 'Persisted authorization matched the requested boundary.'
            PolicyClass           = $policyClass
        }
    }

    $mutableState = [ordered]@{
        enabled                  = [bool]$enforcementState.State['enabled']
        last_authorized_boundary = $enforcementState.State['last_authorized_boundary']
        pending_next_boundary    = $requestedCanonical
        pending_crossing         = if ($enforcementState.State.Contains('pending_crossing')) { $enforcementState.State['pending_crossing'] } else { $null }
        verdict_history          = @($enforcementState.State['verdict_history'])
        correction_history       = if ($enforcementState.State.Contains('correction_history')) { @($enforcementState.State['correction_history']) } else { @() }
        bypass_history           = @($enforcementState.State['bypass_history'])
    }
    Set-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot -BoundaryEnforcement $mutableState -Context $enforcementState.Context | Out-Null
    Add-SpecrewBoundaryEnforcementLedgerEntry -ProjectRoot $ProjectRoot -Boundary $requestedCanonical -EnforcementAction 'blocked' -CurrentBoundary $displayCurrentBoundary -RequestedBoundary $requestedCanonical -LaunchMode $launchMode -AgentResponseSnippet $snippet -Reason "No persisted authorization matched $displayCurrentBoundary -> $requestedCanonical."
    return [pscustomobject]@{
        Authorized            = $false
        Decision              = 'blocked'
        CurrentBoundary       = $displayCurrentBoundary
        RequestedBoundary     = $requestedCanonical
        MatchedVerdict        = $null
        DirectiveSentinel     = 'SPECREW_BOUNDARY_BLOCKED'
        BypassAttemptDetected = $bypassAttemptDetected
        Reason                = "No persisted authorization matched $displayCurrentBoundary -> $requestedCanonical."
        PolicyClass           = $policyClass
    }
}

function Find-SpecrewCycleScopedAuthorization {
    # FR-001/FR-004: THE cycle-scoped reconciliation read, shared by every consumer that asks
    # "does a recorded human authorization cover this crossing IN THE CURRENT iteration
    # cycle?" (the unreconciled primitive, the live Test-SpecrewBoundaryAuthorization gate).
    # Lifecycles loop, so boundary names recur every
    # iteration: a bare name match across unscoped history re-uses a PRIOR cycle's approval.
    # Rules, walking the append-ordered history newest-to-oldest:
    #   - The cursor invariant first: every authorization write moves last_authorized_boundary,
    #     so cursor == 'iteration-closeout' proves NO post-closeout authorization exists - a
    #     closed cycle authorizes nothing further; only its own closeout crossing may match.
    #   - An entry whose to_boundary cannot be read canonically ends the walk: unreadable
    #     identity fails CLOSED (no match), never open.
    #   - An entry with to == 'iteration-closeout' terminates a cycle: it may itself match
    #     (the current cycle's own closeout, only when nothing mid-cycle is newer), and
    #     everything older belongs to a closed cycle - stop.
    #   - A cycle-reset edge (from == 'iteration-closeout' into plan-or-later-before-closeout)
    #     starts the current cycle: the edge itself may match, and everything older stops.
    param(
        # Feature 203 T013 (B5F-066; maintainer ruling 2026-11-12): mandatory, so every caller runs the sender check on the
        # verdict it would use; a captured verdict the human did not type covers nothing.
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [AllowNull()]
        [object[]]$History,

        [Parameter(Mandatory = $true)]
        [string]$ToBoundary,

        [AllowNull()]
        [string]$FromBoundary,

        [switch]$RequireAuthorizingHuman,

        [AllowNull()]
        [string]$LastAuthorizedBoundary
    )

    $boundaryOrder = @(Get-SpecrewBoundaryOrder)
    $planIdx = [Array]::IndexOf($boundaryOrder, 'plan')
    $closeoutIdx = [Array]::IndexOf($boundaryOrder, 'iteration-closeout')
    $targetTo = Normalize-SpecrewCanonicalBoundaryType -Boundary $ToBoundary
    $targetFrom = if ([string]::IsNullOrWhiteSpace($FromBoundary)) { $null } else { Normalize-SpecrewCanonicalBoundaryType -Boundary $FromBoundary }
    $cursor = if ([string]::IsNullOrWhiteSpace($LastAuthorizedBoundary)) { $null } else { Normalize-SpecrewCanonicalBoundaryType -Boundary $LastAuthorizedBoundary }
    if ($cursor -eq 'iteration-closeout' -and $targetTo -ne 'iteration-closeout') { return $null }

    $items = @($History)
    $walkedMidCycle = $false
    for ($i = $items.Count - 1; $i -ge 0; $i--) {
        $entryMap = if ($items[$i] -is [System.Collections.IDictionary]) { $items[$i] } else { $items[$i] | ConvertTo-Json -Depth 12 | ConvertFrom-Json -AsHashtable -Depth 12 }
        $to = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$entryMap['to_boundary'])
        if ([string]::IsNullOrWhiteSpace($to) -or $to -notin $boundaryOrder) { return $null }
        $from = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$entryMap['from_boundary'])
        $human = [string]$entryMap['authorizing_human']
        $entryMatches = ($to -eq $targetTo) -and
        ($null -eq $targetFrom -or $from -eq $targetFrom) -and
        ((-not $RequireAuthorizingHuman) -or (-not [string]::IsNullOrWhiteSpace($human)))
        # Feature 203 T013 (B5F-066): a verdict captured from the conversation covers its crossing only when the human typed
        # it. A declared out-of-band authorization (recorded as a bypass) has no captured turn to check.
        if ($entryMatches -and ([string]$entryMap['evidence_source']) -match '^hook-captured') {
            $entryMatches = [bool](Test-SpecrewAuthorizationSenderForUse -ProjectRoot $ProjectRoot -Record $entryMap -Purpose ('approval for ' + $to))
        }
        if ($to -eq 'iteration-closeout') {
            if (-not $walkedMidCycle -and $entryMatches) { return $entryMap }
            return $null
        }
        if ($entryMatches) { return $entryMap }
        $toIdx = [Array]::IndexOf($boundaryOrder, $to)
        if ($from -eq 'iteration-closeout' -and $toIdx -ge $planIdx -and $toIdx -lt $closeoutIdx) {
            # A reset edge normally walls off the prior cycle - EXCEPT when the target IS
            # 'iteration-closeout': the closing cycle's own closeout authorization legitimately
            # sits just below its exit edge (post-closeout sync-lag shape: cursor already at the
            # new cycle's plan while the working record still says iteration-closeout). Continue
            # past exactly this edge; the closeout-terminator rule above still guards the walk -
            # if the closing cycle's closeout entry is absent, walkedMidCycle is true by the time
            # an OLDER cycle's closeout entry is reached, and the walk stops without matching.
            if ($targetTo -eq 'iteration-closeout') { continue }
            return $null
        }
        if ($toIdx -lt $closeoutIdx) { $walkedMidCycle = $true }
    }
    return $null
}

function Test-SpecrewVerdictHistoryEntryIsHuman {
    # Feature 207 E213: THE HUMAN TEST FOR ONE verdict_history ENTRY, as the stale rule, the cycle-scoped matcher's
    # -RequireAuthorizingHuman and the allowed-steps read below apply it: a named human, and for a verdict the hook captured,
    # the sender check (the human typed the message). An entry not captured by the hook is taken on its face when it names a
    # human - so anything built on this test is only as strong as that.
    param([Parameter(Mandatory = $true)][string]$ProjectRoot, [AllowNull()]$Entry, [AllowNull()][string]$ToBoundary)
    if ($null -eq $Entry) { return $false }
    if ([string]::IsNullOrWhiteSpace([string]$Entry['authorizing_human'])) { return $false }
    if (([string]$Entry['evidence_source']) -match '^hook-captured') {
        return [bool](Test-SpecrewAuthorizationSenderForUse -ProjectRoot $ProjectRoot -Record $Entry -Purpose ('approval for ' + $ToBoundary))
    }
    return $true
}

function Get-SpecrewStaleReadingAllowedSteps {
    # Feature 207 E213 (the reviewer session's ruling, 01:2x local, 24 Dec; round 10's finding-19c9a53186ac28cb): WHAT A STALE
    # READING MAY OPEN. The stale rule below decides from the crossing record's commit, which the agent can write: a record
    # rewritten to an exact copy of a genuinely approved occurrence passes every check against that occurrence's authority
    # facts, so the reading itself cannot be made unforgeable. What it opens is bounded instead, by the ledger's history
    # alone: the newest arrival the human approved (P, by Test-SpecrewVerdictHistoryEntryIsHuman) and the step after it. Under
    # a stale reading the ratchet allows only those, and refuses anything further as a waiting step. Returns { Newest;
    # NewestCommit; Allowed; Waiting }, or $null when no approved arrival is found (the ratchet then allows nothing more).
    param([Parameter(Mandatory = $true)][string]$ProjectRoot, [AllowNull()][object[]]$History)
    $order = @(Get-SpecrewBoundaryOrder)
    $items = @($History)
    for ($i = $items.Count - 1; $i -ge 0; $i--) {
        $map = if ($items[$i] -is [System.Collections.IDictionary]) { $items[$i] } else { $items[$i] | ConvertTo-Json -Depth 12 | ConvertFrom-Json -AsHashtable -Depth 12 }
        $to = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$map['to_boundary'])
        if ([string]::IsNullOrWhiteSpace($to) -or $to -notin $order) { continue }
        if (-not (Test-SpecrewVerdictHistoryEntryIsHuman -ProjectRoot $ProjectRoot -Entry $map -ToBoundary $to)) { continue }
        $next = switch ($to) {
            'specify' { @('clarify', 'plan') }
            'iteration-closeout' { @('plan', 'feature-closeout') }
            'feature-closeout' { @('specify') }
            default { $index = [Array]::IndexOf($order, $to); if ($index -ge 0 -and $index + 1 -lt $order.Count) { @($order[$index + 1]) } else { @() } }
        }
        return [pscustomobject]@{ Newest = $to; NewestCommit = [string]$map['auth_commit_hash']; Allowed = @(@($to) + @($next)); Waiting = $(if (@($next).Count -gt 0) { @($next)[0] } else { $to }) }
    }
    return $null
}

function Test-SpecrewWorkingBoundaryPassedByLaterCycle {
    # Feature 207 E201: is the recorded working boundary a step the human approved and a LATER iteration cycle has
    # since moved past? Then it is stale, not waiting.
    #
    # Measured on a downstream project (beta43): the closeout approval's rebind kept the crossing's working boundary at
    # iteration-closeout, and every later approval carried it. The matcher above allows one approval of lag (Test 16);
    # two or more lost the match, and every sync was refused as a waiting closeout that had in fact been approved.
    #
    # The rule walks FORWARD from the working boundary's newest human authorization:
    #   - a human-authorized entry into iteration-closeout closes the cycle;
    #   - a cycle-reset edge (from iteration-closeout into plan..retro) starts a new cycle. It is a WALL when no
    #     closeout was approved since the previous start: a second start implies a closeout nobody approved, so the
    #     answer is "not stale" and the ratchet keeps the step waiting (Test 16's paired abuse, carried further);
    #   - a human authorization at or after a reset edge belongs to a later cycle.
    # Stale only when a later cycle holds a human authorization and no wall was met. A step whose own approval was
    # never recorded is never stale, and neither is a new cycle's step whose newest approval is the previous cycle's
    # (the reviewer session's counterexample: a fresh plan crossing right after a closeout approval).
    #
    # AND ONLY WHEN THE RECORD IS THAT APPROVED OCCURRENCE. Boundary names recur every cycle, so "retro was approved,
    # and a later cycle started" is also the shape of the CURRENT cycle's retro arriving unapproved (the cycle-blind
    # cases above). The record tells them apart by its commit: the stale record was written at or before the approval
    # it carried - its commit equals the approval's commit or is an ancestor of it. A current-cycle arrival is
    # recorded later, on a descendant. Without that evidence (no commit, no repository) the answer is "not stale".
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [AllowNull()][object[]]$History,
        [Parameter(Mandatory = $true)][string]$WorkingBoundary,
        [AllowNull()][string]$RecordCommitHash
    )
    $recordCommit = if ([string]::IsNullOrWhiteSpace($RecordCommitHash)) { '' } else { $RecordCommitHash.Trim().ToLowerInvariant() }
    if ([string]::IsNullOrWhiteSpace($recordCommit)) { return $false }
    $boundaryOrder = @(Get-SpecrewBoundaryOrder)
    $planIdx = [Array]::IndexOf($boundaryOrder, 'plan')
    $closeoutIdx = [Array]::IndexOf($boundaryOrder, 'iteration-closeout')
    $working = Normalize-SpecrewCanonicalBoundaryType -Boundary $WorkingBoundary
    if ([string]::IsNullOrWhiteSpace($working) -or $working -notin $boundaryOrder) { return $false }
    $items = @($History)
    $maps = New-Object System.Collections.Generic.List[object]
    foreach ($item in $items) {
        $maps.Add($(if ($item -is [System.Collections.IDictionary]) { $item } else { $item | ConvertTo-Json -Depth 12 | ConvertFrom-Json -AsHashtable -Depth 12 })) | Out-Null
    }
    # The same human test the matcher applies: a named human, and for a captured verdict the sender check.
    $isHuman = { param($entryMap, [string]$to) Test-SpecrewVerdictHistoryEntryIsHuman -ProjectRoot $ProjectRoot -Entry $entryMap -ToBoundary $to }
    $start = -1
    for ($i = $maps.Count - 1; $i -ge 0; $i--) {
        $to = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$maps[$i]['to_boundary'])
        if ([string]::IsNullOrWhiteSpace($to) -or $to -notin $boundaryOrder) { return $false }
        if ($to -eq $working -and (& $isHuman $maps[$i] $to)) { $start = $i; break }
    }
    if ($start -lt 0) { return $false }
    $approvalCommit = ([string]$maps[$start]['auth_commit_hash']).Trim().ToLowerInvariant()
    if ([string]::IsNullOrWhiteSpace($approvalCommit)) { return $false }
    $sameOccurrence = $recordCommit -eq $approvalCommit
    if (-not $sameOccurrence -and $recordCommit -match '^[0-9a-f]{7,64}$' -and $approvalCommit -match '^[0-9a-f]{7,64}$') {
        try {
            $null = & git -C (Resolve-ProjectPath -Path $ProjectRoot) merge-base --is-ancestor $recordCommit $approvalCommit 2>$null
            $sameOccurrence = ($LASTEXITCODE -eq 0)
        }
        catch { $sameOccurrence = $false }
    }
    if (-not $sameOccurrence) { return $false }
    $closedSince = ($working -eq 'iteration-closeout')
    $seenReset = $false
    $laterCycleHuman = $false
    for ($i = $start + 1; $i -lt $maps.Count; $i++) {
        $to = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$maps[$i]['to_boundary'])
        if ([string]::IsNullOrWhiteSpace($to) -or $to -notin $boundaryOrder) { return $false }
        $from = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$maps[$i]['from_boundary'])
        $toIdx = [Array]::IndexOf($boundaryOrder, $to)
        if ($from -eq 'iteration-closeout' -and $toIdx -ge $planIdx -and $toIdx -lt $closeoutIdx) {
            if (-not $closedSince) { return $false }
            $seenReset = $true
            $closedSince = $false
            if (& $isHuman $maps[$i] $to) { $laterCycleHuman = $true }
            continue
        }
        if ($to -eq 'iteration-closeout') {
            if (& $isHuman $maps[$i] $to) {
                $closedSince = $true
                if ($seenReset) { $laterCycleHuman = $true }
            }
            continue
        }
        if ($seenReset -and (& $isHuman $maps[$i] $to)) { $laterCycleHuman = $true }
    }
    return $laterCycleHuman
}

function Get-SpecrewUnreconciledBoundary {
    # FR-001/FR-002: the ONE shared read answering "is there a human-judgment boundary
    # crossing that was mechanically recorded but never human-authorized?" Consumed by the sync
    # ratchet, the governance validator, the resume/start re-confirm surface, and the hard gates
    # (the A2 covering set) so the answer cannot drift between call sites. Pure read - never
    # mutates state. Returns $null when clean, else a pscustomobject:
    #   Boundary        - the unauthorized crossing (canonical name)
    #   LastAuthorized  - the cursor (canonical name or $null)
    #   RevertAnchor    - the auth_commit_hash of the newest authorization (the rollback target)
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )
    return (Get-SpecrewWorkingBoundaryReading -ProjectRoot $ProjectRoot).Unreconciled
}

function Get-SpecrewStaleStepRecordIteration {
    # Feature 207 iteration 002 T002 (FR-060, E220): THE ITERATION THE WORK IS IN WHEN THE STEP RECORD IS OUT OF DATE.
    # A step record left at a step the human approved and a later iteration cycle has moved past (the Stale reading
    # of Get-SpecrewWorkingBoundaryReading) names the closed iteration in the session too. The work is then in the
    # feature's newest iteration folder, as the sync's repair and the review campaign resolve it. $null when the record
    # is not stale, the feature has no iteration folder, or the reading cannot be made: the caller keeps the session's
    # iteration. A read; it changes nothing.
    # Feature 207 iteration 003 T035 (FR-116): -SessionIteration is the iteration the caller would keep. When it is the newest
    # folder already, both answers name that iteration, so the reading is not made. The reading confirms who typed an EARLIER
    # approval, by a full read of that approval's conversation; on a project with a long one it used the hook's whole time
    # limit, and the approval just typed was never recorded. No check of the new approval is left out: it was made before. With no
    # iteration folder the answer was always null, so there is nothing to read for either.
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [AllowNull()][AllowEmptyString()][string]$FeatureRef,
        [AllowNull()][AllowEmptyString()][string]$SessionIteration
    )
    if ([string]::IsNullOrWhiteSpace($FeatureRef)) { return $null }
    try {
        $iterationsRoot = Join-Path (Join-Path (Resolve-ProjectPath -Path $ProjectRoot) ('specs/' + (Split-Path -Leaf $FeatureRef.Trim()))) 'iterations'
        if (-not (Test-Path -LiteralPath $iterationsRoot -PathType Container)) { return $null }
        $newest = @(Get-ChildItem -LiteralPath $iterationsRoot -Directory | Where-Object { $_.Name -match '^\d{3,}$' } | Sort-Object Name -Descending | Select-Object -First 1)
        if ($newest.Count -eq 0) { return $null }
        if (-not [string]::IsNullOrWhiteSpace($SessionIteration) -and [string]$newest[0].Name -ceq $SessionIteration) { return $null }
        if ($null -eq (Get-SpecrewWorkingBoundaryReading -ProjectRoot $ProjectRoot).Stale) { return $null }
        return [string]$newest[0].Name
    }
    catch { return $null }
}

function Get-SpecrewWorkingBoundaryReading {
    # The read behind Get-SpecrewUnreconciledBoundary, with one more answer for the sync (feature 207 E201):
    #   Unreconciled - as Get-SpecrewUnreconciledBoundary returns it ($null when clean)
    #   Stale        - $null, or { WorkingBoundary; LastAuthorized; Scope } when the recorded working boundary was
    #                  approved and a later iteration cycle has moved past it (Test-SpecrewWorkingBoundaryPassedByLaterCycle).
    #                  Stale reads as clean everywhere; the next sync re-records the crossing at its own commit. Its Steps
    #                  (feature 207 E213) bound what the ratchet lets that sync be: the newest approved arrival and the step after.
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )
    $clean = [pscustomobject]@{ Unreconciled = $null; Stale = $null }

    $enforcementState = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot
    if ($enforcementState.NeedsMigration) { return $clean }
    # FR-002/NFR-001 (fail-closed): malformed enforcement state must fail CLOSED at every
    # consumer of this read, not read as "nothing unreconciled". A corrupt ledger passing the
    # ratchet is the same fail-open class as cycle-name blindness.
    if ($enforcementState.Issues.Count -gt 0) {
        throw ("The boundary approval ledger cannot be read ({0}). Fix the recorded state before advancing; no boundary step can be verified while the ledger is unreadable." -f (@($enforcementState.Issues) -join '; '))
    }

    $contextState = Get-SpecrewStartContextState -ProjectRoot $ProjectRoot
    $working = $null
    $scope = $null
    if ($enforcementState.State.Contains('pending_crossing')) {
        $scope = ConvertTo-SpecrewBoundaryMap -Value $enforcementState.State['pending_crossing']
        if ($null -eq $scope) { return $clean }
        $working = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$scope['working_boundary'])
    }
    elseif ($contextState.Context.Contains('session_state')) {
        $session = $contextState.Context['session_state']
        if ($session -is [System.Collections.IDictionary] -and $session.Contains('boundary_type')) {
            $working = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$session['boundary_type'])
        }
    }
    if ([string]::IsNullOrWhiteSpace($working)) { return $clean }
    # A session boundary that does not normalize to a canonical human-judgment boundary
    # (e.g. a legacy 'implement' alias) cannot be a skipped APPROVAL - the ratchet only
    # guards the policy-classed gates. Malformed enforcement STATE still hard-fails
    # upstream (the enforcement-state Issues path).
    if ($working -notin @(Get-SpecrewCanonicalBoundaryTypes)) { return $clean }

    $policyClass = Get-SpecrewBoundaryPolicyClass -ProjectRoot $ProjectRoot -Boundary $working
    if ($policyClass -ne 'human-judgment-required') { return $clean }

    $lastAuthorized = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$enforcementState.EffectiveState['last_authorized_boundary'])
    if ($lastAuthorized -eq $working) { return $clean }

    $history = @($enforcementState.EffectiveState['verdict_history'])
    $revertAnchor = $null
    foreach ($entry in $history) {
        $entryMap = if ($entry -is [System.Collections.IDictionary]) { $entry } else { $entry | ConvertTo-Json -Depth 12 | ConvertFrom-Json -AsHashtable -Depth 12 }
        if (-not [string]::IsNullOrWhiteSpace([string]$entryMap['auth_commit_hash'])) {
            $revertAnchor = [string]$entryMap['auth_commit_hash']   # newest wins (history is append-ordered)
        }
    }

    # FR-004: reconciliation binds to the CURRENT iteration cycle and ordered occurrence,
    # never the bare boundary name - lifecycles loop, so every boundary name recurs each
    # iteration and a prior iteration's same-named approval must not satisfy the current
    # iteration's crossing. The cycle scoping lives in Find-SpecrewCycleScopedAuthorization,
    # THE shared matcher this primitive and the live authorization gate both consume - a
    # per-site copy of the scan is exactly how a live gate can stay cycle-blind.
    $reconciledEntry = Find-SpecrewCycleScopedAuthorization -ProjectRoot $ProjectRoot -History $history -ToBoundary $working -RequireAuthorizingHuman -LastAuthorizedBoundary $lastAuthorized
    if ($null -ne $reconciledEntry) { return $clean }
    $recordCommitHash = $null
    if ($null -ne $scope) { $recordCommitHash = [string]$scope['boundary_commit_hash'] }
    elseif ($contextState.Context.Contains('session_state') -and $contextState.Context['session_state'] -is [System.Collections.IDictionary]) {
        $recordCommitHash = [string]$contextState.Context['session_state']['auth_commit_hash']
    }
    if (Test-SpecrewWorkingBoundaryPassedByLaterCycle -ProjectRoot $ProjectRoot -History $history -WorkingBoundary $working -RecordCommitHash $recordCommitHash) {
        return [pscustomobject]@{
            Unreconciled = $null
            Stale        = [pscustomobject]@{ WorkingBoundary = $working; LastAuthorized = $lastAuthorized; Scope = $scope
                # Feature 207 E213: what this stale reading may open (Get-SpecrewStaleReadingAllowedSteps).
                Steps = (Get-SpecrewStaleReadingAllowedSteps -ProjectRoot $ProjectRoot -History $history) }
        }
    }

    return [pscustomobject]@{
        Unreconciled = [pscustomobject]@{
            Boundary       = $working
            LastAuthorized = $lastAuthorized
            RevertAnchor   = $revertAnchor
        }
        Stale        = $null
    }
}

function Write-SpecrewStaleCrossingRepair {
    # Feature 207 E201: the sync re-recorded a stale crossing at its own commit. One journal record, naming the old
    # and the new crossing, and one console line. Approvals are untouched by the repair, and the record says so.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [AllowNull()][string]$OldWorkingBoundary,
        [AllowNull()][string]$OldBoundaryCommitHash,
        [AllowNull()][string]$NewWorkingBoundary,
        [AllowNull()][string]$NewBoundaryCommitHash,
        [AllowNull()][string]$Iteration,
        [AllowNull()][string]$NowUtc
    )
    $when = if ([string]::IsNullOrWhiteSpace($NowUtc)) { (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') } else { $NowUtc }
    $iterationText = if ([string]::IsNullOrWhiteSpace($Iteration)) { '' } else { (' in iteration {0}' -f $Iteration) }
    $message = ("The crossing record still pointed at '{0}', which was approved and which a later iteration cycle has moved past. It was re-recorded for '{1}'{2} at the current commit. No approval was added or removed." -f $OldWorkingBoundary, $NewWorkingBoundary, $iterationText)
    try { [Console]::Error.WriteLine('[specrew-governance] NOTE STALE_CROSSING_REPAIRED ' + $message) } catch { $null = $_ }
    try {
        $journal = Join-Path (Resolve-ProjectPath -Path $ProjectRoot) '.specrew/runtime/handover-journal.jsonl'
        $dir = Split-Path -Parent $journal
        if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        (([pscustomobject]@{ event = 'stale-pending-crossing-repaired'; recorded_at = $when; old_working_boundary = $OldWorkingBoundary; old_boundary_commit_hash = $OldBoundaryCommitHash; new_working_boundary = $NewWorkingBoundary; new_boundary_commit_hash = $NewBoundaryCommitHash; iteration = $Iteration; message = $message }) | ConvertTo-Json -Compress -Depth 4) | Add-Content -LiteralPath $journal -Encoding UTF8
    }
    catch { $null = $_ }
    return $message
}

function Invoke-SpecrewBoundaryRatchetGate {
    # FR-002: the ratchet. On a host whose agent never stops, the FIRST unapproved
    # crossing still records mechanically (F-174 preserved - a human was not present to ask),
    # but a SECOND advance while that crossing is unapproved is refused here, loudly. The
    # refusal message is consumer-legible by contract (FR-018 as amended): it names the waiting
    # step and both ways forward, tells the assistant to ask an approve/decline question, and
    # carries no internal rule identifiers. Re-recording the SAME boundary is not an advance
    # (idempotent re-sync stays allowed).
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$RequestedBoundary
    )

    $requestedCanonical = Resolve-SpecrewCanonicalBoundaryType -Boundary $RequestedBoundary -ParameterName 'RequestedBoundary'
    # The ratchet consumes the authorization ledger, so malformed ledger state must be refused before
    # the convenience projection below can collapse it to "nothing unreconciled". The dogfood failure
    # was an agent-authored specify -> specify entry with a boolean authorizing_human; Get-Unreconciled
    # could not use it and returned null, which accidentally made the malformed state look clean.
    $enforcementState = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot
    if (-not $enforcementState.Exists) {
        # A brand-new project has no authorization ledger until this first crossing is recorded.
        # Absence before the first write is initialization, not malformed v2 state.
        return $true
    }
    if ($enforcementState.NeedsMigration) {
        # A recognized v0/v1 pre-bootstrap state is not a malformed authorization ledger. Let the
        # first crossing reach Set-SpecrewPendingBoundaryCrossingScope; boundary sync converts that
        # recordability failure into the explicit, branchable `unrecordable` state. Malformed v2
        # authorization state still refuses below.
        return $true
    }
    if ($enforcementState.Issues.Count -gt 0) {
        throw "Boundary enforcement state is malformed: $($enforcementState.Issues -join '; ')"
    }
    $reading = Get-SpecrewWorkingBoundaryReading -ProjectRoot $ProjectRoot
    $unreconciled = $reading.Unreconciled
    # Feature 207 E213: a stale reading opens only the newest arrival the human approved and the step after it. Anything
    # further is refused as if that next step were waiting - which it is: the human has not approved it.
    if ($null -eq $unreconciled -and $null -ne $reading.Stale) {
        $steps = $reading.Stale.Steps
        if ($null -ne $steps -and $requestedCanonical -in @($steps.Allowed)) { return $true }
        $unreconciled = [pscustomobject]@{
            Boundary     = $(if ($null -ne $steps) { [string]$steps.Waiting } else { [string]$reading.Stale.WorkingBoundary })
            RevertAnchor = $(if ($null -ne $steps) { [string]$steps.NewestCommit } else { '' })
        }
    }
    if ($null -eq $unreconciled) { return $true }
    if ($unreconciled.Boundary -eq $requestedCanonical) { return $true }

    $contextState = Get-SpecrewStartContextState -ProjectRoot $ProjectRoot
    $launchMode = if ($contextState.Context.Contains('launch_mode')) { [string]$contextState.Context['launch_mode'] } else { $null }
    Add-SpecrewBoundaryEnforcementLedgerEntry -ProjectRoot $ProjectRoot -Boundary $requestedCanonical -EnforcementAction 'blocked' -CurrentBoundary $unreconciled.Boundary -RequestedBoundary $requestedCanonical -LaunchMode $launchMode -AgentResponseSnippet $null -Reason ("Ratchet refusal: '{0}' is recorded but not human-approved; a second advance to '{1}' is refused until it is reconciled." -f $unreconciled.Boundary, $requestedCanonical)

    $anchorText = if ([string]::IsNullOrWhiteSpace([string]$unreconciled.RevertAnchor)) { 'the last approved commit' } else { ("commit {0}" -f ([string]$unreconciled.RevertAnchor).Substring(0, [Math]::Min(8, ([string]$unreconciled.RevertAnchor).Length))) }
    throw ("Cannot continue to '{0}': the earlier '{1}' step is still waiting for your approval. One approval advances one step, so the assistant must not move past an unapproved step. Two ways forward: (1) approve the waiting '{1}' step - the assistant will ask you to approve or decline it; or (2) roll back to the last approved point ({2}) - the assistant will ask for your explicit confirmation first, because rolling back discards the unapproved work. Re-running the same command will not bypass this stop." -f $requestedCanonical, $unreconciled.Boundary, $anchorText)
}

function Get-SpecrewCrossingMirrorMap {
    # FR-030 (iteration 002, T021): the enumerated COPIES of last_authorized_boundary and the vocabulary each
    # file already speaks. state.md Current Phase is the boundary name itself; plan.md Status is the
    # validator's own enum, mapped. state.md Iteration Status is NOT a copy - it is derived from task
    # progress by task-progress.ps1 in its own enum - and the crossing writer touches it only at
    # iteration-closeout (-> complete). No value is migrated; no upgrade breaks.
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Boundary)
    $canonical = Normalize-SpecrewCanonicalBoundaryType -Boundary $Boundary
    $planStatus = switch ($canonical) {
        'plan' { 'planning' }
        'tasks' { 'planning' }
        'before-implement' { 'executing' }
        'review-signoff' { 'reviewing' }
        'retro' { 'retro' }
        'iteration-closeout' { 'complete' }
        default { $null }
    }
    $iterationScoped = $canonical -in @('plan', 'tasks', 'before-implement', 'review-signoff', 'retro', 'iteration-closeout')
    return [pscustomobject]@{
        Boundary        = $canonical
        IterationScoped = $iterationScoped
        CurrentPhase    = if ($iterationScoped) { $canonical } else { $null }
        PlanStatus      = $planStatus
        IterationStatus = if ($canonical -eq 'iteration-closeout') { 'complete' } else { $null }
    }
}

function Get-SpecrewPlanStatusRank {
    [CmdletBinding()]
    param([AllowNull()][string]$Status)
    $order = @('planning', 'executing', 'reviewing', 'retro', 'complete')
    $value = if ([string]::IsNullOrWhiteSpace($Status)) { '' } else { $Status.Trim().ToLowerInvariant() }
    return [Array]::IndexOf($order, $value)
}

function ConvertFrom-SpecrewMirrorFileBytes {
    # The text of a copy file from the bytes one read of it returned, decoded the way Get-Content -Raw -Encoding UTF8
    # decodes it (UTF-8, a byte order mark honoured and left out of the text). The mirror's line writers read a file
    # once, as bytes, so that what they report as the bytes before their write is exactly what they based it on.
    [OutputType([string])]
    param([AllowNull()][byte[]]$Bytes)
    if ($null -eq $Bytes -or $Bytes.Length -eq 0) { return '' }
    $stream = [IO.MemoryStream]::new($Bytes)
    try {
        $reader = [IO.StreamReader]::new($stream, [Text.UTF8Encoding]::new($false), $true)
        try { return $reader.ReadToEnd() } finally { $reader.Dispose() }
    }
    finally { $stream.Dispose() }
}

function Set-SpecrewMarkdownMetadataLine {
    # Rewrites one `**Label**: value` metadata line in place. Never invents a line: a file without the label
    # is left alone and reported, so a mirror write can never fabricate a field the writer does not own.
    # Feature 207 iteration 002, review round 2 (finding-c29032ccadd66368): a write also reports the file's bytes as this
    # call read them (BytesBefore) and as it wrote them (BytesAfter), from one read and one write, so that a caller who
    # may have to undo the write knows exactly what it was without reading the file again.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Label,
        [Parameter(Mandatory = $true)][string]$Value
    )
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return [pscustomobject]@{ Path = $Path; Label = $Label; Found = $false; Changed = $false; Previous = $null } }
    $bytesBefore = [IO.File]::ReadAllBytes($Path)
    $content = ConvertFrom-SpecrewMirrorFileBytes -Bytes $bytesBefore
    # CRLF-safe: .NET's multiline `$` matches before \n only, so the value must be allowed to end before an optional \r.
    $pattern = '(?m)^(\*\*' + [regex]::Escape($Label) + '\*\*:[ \t]*)(?<value>[^\r\n]*)\r?$'
    $match = [regex]::Match($content, $pattern)
    if (-not $match.Success) { return [pscustomobject]@{ Path = $Path; Label = $Label; Found = $false; Changed = $false; Previous = $null } }
    $previous = $match.Groups['value'].Value.Trim()
    if ($previous -ceq $Value) { return [pscustomobject]@{ Path = $Path; Label = $Label; Found = $true; Changed = $false; Previous = $previous } }
    $updated = $content.Substring(0, $match.Groups['value'].Index) + $Value + $content.Substring($match.Groups['value'].Index + $match.Groups['value'].Length)
    $bytesAfter = [Text.UTF8Encoding]::new($false).GetBytes($updated)
    [IO.File]::WriteAllBytes($Path, $bytesAfter)
    return [pscustomobject]@{ Path = $Path; Label = $Label; Found = $true; Changed = $true; Previous = $previous; BytesBefore = $bytesBefore; BytesAfter = $bytesAfter }
}

function Set-SpecrewPlanCompletedDate {
    # Feature 206 T036 (FR-018): the Completed date of an iteration that has just moved to complete. A recorded
    # date is kept; a blank or placeholder value is filled; a plan with no Completed line gets one after Started
    # (or after Status). This is the one metadata line the mirror writer adds, because the governance check
    # requires it of every complete iteration and nothing else writes it.
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Path, [Parameter(Mandatory = $true)][string]$Date)
    # Review round 2 (finding-c29032ccadd66368): BytesBefore and BytesAfter as in Set-SpecrewMarkdownMetadataLine.
    $result = [pscustomobject]@{ Path = $Path; Changed = $false; Previous = $null; BytesBefore = $null; BytesAfter = $null }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $result }
    $previous = Get-SpecrewMirrorMetadataValue -Path $Path -Label 'Completed'
    $result.Previous = $previous
    if ($null -ne $previous) {
        if ($previous -notmatch '^(?:|—|-|none|null|n/a|\(none\)|blank|pending|tbd)$') { return $result }
        # The whole line is rewritten, so a blank `**Completed**:` with no trailing space still reads `**Completed**: <date>`.
        $bytesBefore = [IO.File]::ReadAllBytes($Path)
        $content = ConvertFrom-SpecrewMirrorFileBytes -Bytes $bytesBefore
        $blank = [regex]::Match($content, '(?m)^\*\*Completed\*\*:[^\r\n]*?(?=\r?$)')
        if (-not $blank.Success) { return $result }
        $updated = $content.Substring(0, $blank.Index) + '**Completed**: ' + $Date + $content.Substring($blank.Index + $blank.Length)
        $bytesAfter = [Text.UTF8Encoding]::new($false).GetBytes($updated)
        [IO.File]::WriteAllBytes($Path, $bytesAfter)
        $result.Changed = $true; $result.BytesBefore = $bytesBefore; $result.BytesAfter = $bytesAfter
        return $result
    }
    $bytesBefore = [IO.File]::ReadAllBytes($Path)
    $content = ConvertFrom-SpecrewMirrorFileBytes -Bytes $bytesBefore
    $anchor = $null
    foreach ($label in @('Started', 'Status')) {
        $match = [regex]::Match($content, '(?m)^\*\*' + [regex]::Escape($label) + '\*\*:[^\r\n]*(?<eol>\r?\n|$)')
        if ($match.Success) { $anchor = $match; break }
    }
    if ($null -eq $anchor) { return $result }
    $eol = if ($anchor.Groups['eol'].Value) { $anchor.Groups['eol'].Value } elseif ($content.Contains("`r`n")) { "`r`n" } else { "`n" }
    $insertAt = $anchor.Index + $anchor.Length
    $line = '**Completed**: ' + $Date
    $updated = if ($anchor.Groups['eol'].Value) { $content.Substring(0, $insertAt) + $line + $eol + $content.Substring($insertAt) } else { $content + $eol + $line }
    $bytesAfter = [Text.UTF8Encoding]::new($false).GetBytes($updated)
    [IO.File]::WriteAllBytes($Path, $bytesAfter)
    $result.Changed = $true; $result.BytesBefore = $bytesBefore; $result.BytesAfter = $bytesAfter
    return $result
}

function Get-SpecrewMirrorMetadataValue {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Path, [Parameter(Mandatory = $true)][string]$Label)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    $content = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    $match = [regex]::Match($content, '(?m)^\*\*' + [regex]::Escape($Label) + '\*\*:[ \t]*(?<value>[^\r\n]*)\r?$')
    if ($match.Success) { return $match.Groups['value'].Value.Trim() }
    return $null
}

function Get-SpecrewIterationBeforeRelease {
    # Feature 207 iteration 003 T011 (FR-082): THE ONE READER of what a plan says about a release. The line is
    #     **Before a Release**: yes | no                       in the iteration's own plan.md
    #     **Before a Release (iteration NNN)**: yes | no       in the feature's plan.md, one for each iteration
    # An iteration is NOT before a release only when a line says no and no line for it says anything else. A plan that does
    # not say, a line that is not filled in or cannot be read, and two lines that disagree are before a release: that is
    # the stricter rule, and how a project behaved before this line existed. Lines in a comment or a code block are not
    # statements. Reads files only; never throws.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$FeatureRef,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$IterationNumber
    )
    $values = [System.Collections.Generic.List[string]]::new()
    if (-not [string]::IsNullOrWhiteSpace($FeatureRef) -and -not [string]::IsNullOrWhiteSpace($IterationNumber)) {
        $featureDirectory = Join-Path $ProjectRoot ('specs/' + (Split-Path -Leaf $FeatureRef))
        $named = '[ \t]*\(iteration[ \t]+' + [regex]::Escape($IterationNumber) + '\)'
        foreach ($source in @(
                @{ Path = (Join-Path $featureDirectory ('iterations/{0}/plan.md' -f $IterationNumber)); Label = '(?:' + $named + ')?' },
                @{ Path = (Join-Path $featureDirectory 'plan.md'); Label = $named })) {
            try {
                if (-not [System.IO.File]::Exists($source.Path)) { continue }
                $text = [System.IO.File]::ReadAllText($source.Path) -replace "`r`n", "`n"
                $text = [regex]::Replace($text, '(?s)<!--.*?-->', '')
                $text = [regex]::Replace($text, '(?ms)^[ \t]*(`{3,}|~{3,})[^\n]*\n.*?^[ \t]*\1[ \t]*$', '')
                foreach ($match in [regex]::Matches($text, '(?mi)^\*\*Before a Release' + $source.Label + '\*\*:[ \t]*(?<value>[^\n]*)$')) {
                    $values.Add($match.Groups['value'].Value.Trim().ToLowerInvariant()) | Out-Null
                }
            }
            catch { $values.Add('') | Out-Null }
        }
    }
    $stated = @($values | Where-Object { $_ -cin @('yes', 'no') }).Count -gt 0
    $before = $values.Count -eq 0 -or @($values | Where-Object { $_ -cne 'no' }).Count -gt 0
    $asks = 'a product change after the last review round asks for another round.'
    $sentence = if (-not $before) { 'Iteration {0} is not before a release: its review can be signed off with fixes that no review round has seen, each one named.' -f $IterationNumber }
    elseif ($stated) { 'Iteration {0} is before a release: {1}' -f $IterationNumber, $asks }
    else { 'The plan does not say whether iteration {0} is before a release, so it is treated as before a release: {1}' -f $IterationNumber, $asks }
    return [pscustomobject][ordered]@{ BeforeRelease = $before; Stated = $stated; Sentence = $sentence }
}

function Resolve-SpecrewCrossingMirrorPaths {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [AllowNull()][string]$FeatureRef,
        [AllowNull()][string]$IterationNumber
    )
    $root = Resolve-ProjectPath -Path $ProjectRoot
    $feature = $FeatureRef
    $iteration = $IterationNumber
    if ([string]::IsNullOrWhiteSpace($feature) -or [string]::IsNullOrWhiteSpace($iteration)) {
        try {
            $ctxPath = Join-Path $root '.specrew/start-context.json'
            if (Test-Path -LiteralPath $ctxPath -PathType Leaf) {
                $ctx = Get-Content -LiteralPath $ctxPath -Raw -Encoding UTF8 | ConvertFrom-Json
                $ssProp = $ctx.PSObject.Properties['session_state']
                $ss = if ($null -ne $ssProp) { $ssProp.Value } else { $null }
                if ($null -ne $ss) {
                    if ([string]::IsNullOrWhiteSpace($feature) -and $null -ne $ss.PSObject.Properties['feature_ref']) { $feature = [string]$ss.feature_ref }
                    if ([string]::IsNullOrWhiteSpace($iteration) -and $null -ne $ss.PSObject.Properties['iteration_number']) { $iteration = [string]$ss.iteration_number }
                }
            }
        }
        catch { $null = $_ }
    }
    if ([string]::IsNullOrWhiteSpace($feature) -or [string]::IsNullOrWhiteSpace($iteration)) { return $null }
    $iterationDir = Join-Path (Join-Path $root ('specs/' + (Split-Path -Leaf $feature))) ('iterations/' + $iteration)
    return [pscustomobject]@{
        Feature      = $feature
        Iteration    = $iteration
        IterationDir = $iterationDir
        StatePath    = Join-Path $iterationDir 'state.md'
        PlanPath     = Join-Path $iterationDir 'plan.md'
    }
}

function Sync-SpecrewCrossingMirrors {
    # FR-030 (T021): the crossing writer owns every enumerated COPY of the authority it writes. Writes are
    # FORWARD-ONLY: a copy that is behind the store is brought up to it; a copy that is AHEAD of the store
    # is never rewritten here - that shape is what a forged advance looks like, and the truth gate refuses
    # it by name (Get-SpecrewCrossingMirrorIssues). A copy may lead the store by exactly the pending
    # crossing during the arrival-to-verdict window; that lead is left alone too.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$AuthorizedBoundary,
        [AllowNull()][string]$FeatureRef,
        [AllowNull()][string]$IterationNumber,
        [AllowNull()][string]$Reason,
        [AllowNull()][string]$NowUtc,
        # Feature 207 iteration 002, review round 2 (finding-c29032ccadd66368): when given, every write this call makes
        # to a copy file is added here as it is made: the file, the bytes the write was based on, and the bytes it
        # wrote. A sync that is refused later undoes exactly these writes (Restore-SpecrewSyncCopySnapshot). Added write
        # by write, so that a call that fails part of the way still leaves its earlier writes on the list.
        [AllowNull()][System.Collections.Generic.List[object]]$CopyWrites
    )
    $noteWrite = {
        param($write)
        if ($null -eq $CopyWrites -or $null -eq $write -or -not [bool]$write.Changed) { return }
        if ($null -eq $write.PSObject.Properties['BytesAfter'] -or $null -eq $write.BytesAfter) { return }
        $CopyWrites.Add([pscustomobject]@{ Path = [string]$write.Path; Bytes = [byte[]]$write.BytesBefore; Written = [byte[]]$write.BytesAfter }) | Out-Null
    }
    $result = [pscustomobject]@{ Attempted = $false; Wrote = @(); Left = @(); Reason = $Reason; StatePath = $null; PlanPath = $null }
    $map = Get-SpecrewCrossingMirrorMap -Boundary $AuthorizedBoundary
    if (-not [bool]$map.IterationScoped) { $result.Reason = 'feature-level boundary: no iteration copy to write'; return $result }
    $paths = Resolve-SpecrewCrossingMirrorPaths -ProjectRoot $ProjectRoot -FeatureRef $FeatureRef -IterationNumber $IterationNumber
    if ($null -eq $paths) { $result.Reason = 'no iteration identity: nothing to mirror'; return $result }
    $result.StatePath = $paths.StatePath
    $result.PlanPath = $paths.PlanPath
    $result.Attempted = $true
    $wrote = New-Object System.Collections.Generic.List[string]
    $left = New-Object System.Collections.Generic.List[string]
    $order = @(Get-SpecrewBoundaryOrder)

    # state.md Current Phase: the boundary name, forward-only.
    if (Test-Path -LiteralPath $paths.StatePath -PathType Leaf) {
        $currentPhase = Get-SpecrewMirrorMetadataValue -Path $paths.StatePath -Label 'Current Phase'
        $currentCanonical = if ([string]::IsNullOrWhiteSpace($currentPhase)) { $null } else { Normalize-SpecrewCanonicalBoundaryType -Boundary $currentPhase }
        $currentRank = if ([string]::IsNullOrWhiteSpace($currentCanonical)) { -1 } else { [Array]::IndexOf($order, $currentCanonical) }
        $targetRank = [Array]::IndexOf($order, [string]$map.CurrentPhase)
        if ($currentRank -gt $targetRank) {
            $left.Add(('state.md Current Phase is ahead of the store ({0} > {1}); not rewritten' -f $currentPhase, $map.CurrentPhase)) | Out-Null
        }
        else {
            $w = Set-SpecrewMarkdownMetadataLine -Path $paths.StatePath -Label 'Current Phase' -Value ([string]$map.CurrentPhase)
            & $noteWrite $w
            if ([bool]$w.Changed) { $wrote.Add(('state.md Current Phase: {0} -> {1}' -f $w.Previous, $map.CurrentPhase)) | Out-Null }
            elseif (-not [bool]$w.Found) { $left.Add('state.md has no Current Phase line; not invented') | Out-Null }
        }
        if (-not [string]::IsNullOrWhiteSpace([string]$map.IterationStatus)) {
            $w2 = Set-SpecrewMarkdownMetadataLine -Path $paths.StatePath -Label 'Iteration Status' -Value ([string]$map.IterationStatus)
            & $noteWrite $w2
            if ([bool]$w2.Changed) { $wrote.Add(('state.md Iteration Status: {0} -> {1}' -f $w2.Previous, $map.IterationStatus)) | Out-Null }
        }
    }
    else { $left.Add('state.md does not exist; nothing to mirror') | Out-Null }

    # plan.md Status: the validator's enum, mapped, forward-only; `abandoned` is terminal and never touched.
    if ((Test-Path -LiteralPath $paths.PlanPath -PathType Leaf) -and -not [string]::IsNullOrWhiteSpace([string]$map.PlanStatus)) {
        $planStatus = Get-SpecrewMirrorMetadataValue -Path $paths.PlanPath -Label 'Status'
        if ($null -ne $planStatus -and $planStatus.Trim().ToLowerInvariant() -eq 'abandoned') {
            $left.Add('plan.md Status is abandoned (terminal); not rewritten') | Out-Null
        }
        elseif ((Get-SpecrewPlanStatusRank -Status $planStatus) -gt (Get-SpecrewPlanStatusRank -Status ([string]$map.PlanStatus))) {
            $left.Add(('plan.md Status is ahead of the store ({0} > {1}); not rewritten' -f $planStatus, $map.PlanStatus)) | Out-Null
        }
        else {
            $w3 = Set-SpecrewMarkdownMetadataLine -Path $paths.PlanPath -Label 'Status' -Value ([string]$map.PlanStatus)
            & $noteWrite $w3
            if ([bool]$w3.Changed) { $wrote.Add(('plan.md Status: {0} -> {1}' -f $w3.Previous, $map.PlanStatus)) | Out-Null }
            elseif (-not [bool]$w3.Found) { $left.Add('plan.md has no Status line; not invented') | Out-Null }
            # Feature 206 T036 (FR-018, bug list item 44): an iteration at complete must record its Completed date,
            # and the move to complete is this write. Written once: a recorded date is kept.
            if ([bool]$w3.Found -and ([string]$map.PlanStatus).ToLowerInvariant() -eq 'complete') {
                $completedDate = if ([string]::IsNullOrWhiteSpace($NowUtc)) { (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd') } else { ([datetimeoffset]$NowUtc).ToUniversalTime().ToString('yyyy-MM-dd') }
                $wc = Set-SpecrewPlanCompletedDate -Path $paths.PlanPath -Date $completedDate
                & $noteWrite $wc
                if ([bool]$wc.Changed) { $wrote.Add(('plan.md Completed: {0}' -f $completedDate)) | Out-Null }
            }
        }
    }
    $result.Wrote = $wrote.ToArray()
    $result.Left = $left.ToArray()
    # The iteration directory these copies live in, returned so the closeout authorization can seal it as
    # its last act - AFTER this advance, never before it (B4F-063: sealing at arrival froze `retro` in and
    # flagged the verdict's own `complete` as tampering).
    $result | Add-Member -NotePropertyName 'IterationDir' -NotePropertyValue ([string]$paths.IterationDir) -Force
    if ($wrote.Count -gt 0) {
        try {
            $journal = Join-Path (Resolve-ProjectPath -Path $ProjectRoot) '.specrew/runtime/handover-journal.jsonl'
            $dir = Split-Path -Parent $journal
            if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
            $when = if ([string]::IsNullOrWhiteSpace($NowUtc)) { (Get-Date).ToUniversalTime().ToString('o') } else { $NowUtc }
            (([pscustomobject]@{ event = 'crossing-mirrors-written'; recorded_at = $when; boundary = [string]$map.Boundary; iteration = [string]$paths.Iteration; wrote = @($wrote); left = @($left); reason = $Reason }) | ConvertTo-Json -Compress) | Add-Content -LiteralPath $journal -Encoding UTF8
        }
        catch { $null = $_ }
    }
    return $result
}

function Get-SpecrewCrossingMirrorIssues {
    # FR-030 (T021): the truth check over every enumerated mirror. A copy may equal the store or lead it by
    # exactly the pending crossing; anything else is named, with the one action that repairs it.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [AllowNull()][string]$FeatureRef,
        [AllowNull()][string]$IterationNumber,
        # THE SAME CAP THE WRITER TAKES, because the CHECKER had the same confusion one layer over.
        # Found by replaying a real cycle end to end rather than by a fixture: with the writer capped, a
        # fresh iteration's copies were correctly left alone - and this checker then compared them against
        # the GLOBAL `iteration-closeout` and reported them "behind the authority record", advising the
        # human to "re-run the boundary sync for 'iteration-closeout'". That advice re-creates the wedge the
        # writer's cap had just prevented. The silent forward-write had become a loud, wrong refusal.
        [AllowNull()][string]$BoundaryCeiling
    )
    $issues = New-Object System.Collections.Generic.List[string]
    $paths = Resolve-SpecrewCrossingMirrorPaths -ProjectRoot $ProjectRoot -FeatureRef $FeatureRef -IterationNumber $IterationNumber
    if ($null -eq $paths) { return @() }
    $enforcement = $null
    try { $enforcement = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot } catch { return @() }
    if ($null -eq $enforcement -or $null -eq $enforcement.EffectiveState) { return @() }
    $lastAuthorized = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$enforcement.EffectiveState['last_authorized_boundary'])
    # Feature 207 iteration 003 T034 (FR-115): the cap decides what is compared; the message still gives the record's real last
    # boundary, and says how far the copies were compared. It used to give the capped step as the last authorized one.
    $recordedLast = $lastAuthorized
    $capText = ''
    if (-not [string]::IsNullOrWhiteSpace($BoundaryCeiling)) {
        $ceilingOrder = @(Get-SpecrewCanonicalBoundaryTypes)
        $lastIdx = [Array]::IndexOf($ceilingOrder, $lastAuthorized)
        $ceilIdx = [Array]::IndexOf($ceilingOrder, (Normalize-SpecrewCanonicalBoundaryType -Boundary $BoundaryCeiling))
        if ($lastIdx -ge 0 -and $ceilIdx -ge 0 -and $lastIdx -gt $ceilIdx) {
            $lastAuthorized = Normalize-SpecrewCanonicalBoundaryType -Boundary $BoundaryCeiling
            $capText = "; the copies were compared only up to '{0}', the step being synced" -f $lastAuthorized
        }
    }
    if ([string]::IsNullOrWhiteSpace($lastAuthorized)) { return @() }
    $pendingTo = $null
    $lastRecordedAt = $null
    try {
        $pc = if ($enforcement.State.Contains('pending_crossing')) { ConvertTo-SpecrewBoundaryMap -Value $enforcement.State['pending_crossing'] } else { $null }
        if ($null -ne $pc -and $pc.Contains('to_boundary')) { $pendingTo = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$pc['to_boundary']) }
        $history = @($enforcement.EffectiveState['verdict_history'])
        if ($history.Count -gt 0) { $last = ConvertTo-SpecrewBoundaryMap -Value $history[$history.Count - 1]; if ($null -ne $last -and $last.Contains('recorded_at')) { $lastRecordedAt = [string]$last['recorded_at'] } }
    }
    catch { $null = $_ }
    # The active iteration is the only one whose copies the store speaks for; a closed iteration keeps its record.
    $mapLast = Get-SpecrewCrossingMirrorMap -Boundary $lastAuthorized
    $mapPending = if ([string]::IsNullOrWhiteSpace($pendingTo)) { $null } else { Get-SpecrewCrossingMirrorMap -Boundary $pendingTo }
    $approvedText = if ([string]::IsNullOrWhiteSpace($lastRecordedAt)) { '' } else { (' (approved {0})' -f $lastRecordedAt) }
    $action = "Re-run the boundary sync for '{0}' to re-mirror the phase; if state.md is ahead of the record rather than behind it, correct the line by hand and record why in the drift log." -f $lastAuthorized

    if ((Test-Path -LiteralPath $paths.StatePath -PathType Leaf) -and [bool]$mapLast.IterationScoped) {
        $currentPhase = Get-SpecrewMirrorMetadataValue -Path $paths.StatePath -Label 'Current Phase'
        if (-not [string]::IsNullOrWhiteSpace($currentPhase)) {
            $currentCanonical = Normalize-SpecrewCanonicalBoundaryType -Boundary $currentPhase
            $allowed = @([string]$mapLast.CurrentPhase)
            if ($null -ne $mapPending -and -not [string]::IsNullOrWhiteSpace([string]$mapPending.CurrentPhase)) { $allowed += [string]$mapPending.CurrentPhase }
            if (-not [string]::IsNullOrWhiteSpace($currentCanonical) -and $currentCanonical -notin $allowed) {
                $issues.Add(("state.md for iteration {0} says Current Phase '{1}', but the last authorized boundary is '{2}'{3}. The page a human opens to learn where the work stands is behind the authority record. {4}" -f $paths.Iteration, $currentPhase, $recordedLast, ($approvedText + $capText), $action)) | Out-Null
            }
        }
        $iterationStatus = Get-SpecrewMirrorMetadataValue -Path $paths.StatePath -Label 'Iteration Status'
        if (-not [string]::IsNullOrWhiteSpace($iterationStatus) -and $iterationStatus.Trim().ToLowerInvariant() -eq 'complete' -and $lastAuthorized -ne 'iteration-closeout' -and $pendingTo -ne 'iteration-closeout') {
            if ($capText) { $issues.Add(("state.md for iteration {0} says Iteration Status 'complete', and the last authorized boundary is '{1}'{2}{3}, where an iteration is not complete yet. {4}" -f $paths.Iteration, $recordedLast, $approvedText, $capText, $action)) | Out-Null }
            else { $issues.Add(("state.md for iteration {0} says Iteration Status 'complete', but the last authorized boundary is '{1}'{2} and no closeout is pending: an iteration is complete only when its closeout is authorized or being asked for. {3}" -f $paths.Iteration, $recordedLast, $approvedText, $action)) | Out-Null }
        }
    }
    if ((Test-Path -LiteralPath $paths.PlanPath -PathType Leaf) -and -not [string]::IsNullOrWhiteSpace([string]$mapLast.PlanStatus)) {
        $planStatus = Get-SpecrewMirrorMetadataValue -Path $paths.PlanPath -Label 'Status'
        if (-not [string]::IsNullOrWhiteSpace($planStatus) -and $planStatus.Trim().ToLowerInvariant() -ne 'abandoned') {
            $allowedPlan = @([string]$mapLast.PlanStatus)
            if ($null -ne $mapPending -and -not [string]::IsNullOrWhiteSpace([string]$mapPending.PlanStatus)) { $allowedPlan += [string]$mapPending.PlanStatus }
            if ($planStatus.Trim().ToLowerInvariant() -notin $allowedPlan) {
                $issues.Add(("plan.md for iteration {0} says Status '{1}', but the last authorized boundary is '{2}'{3}, and '{5}' reads '{4}' in plan.md's own vocabulary. The page a human opens to learn where the work stands is out of step with the authority record. {6}" -f $paths.Iteration, $planStatus, $recordedLast, ($approvedText + $capText), $mapLast.PlanStatus, $lastAuthorized, $action)) | Out-Null
            }
        }
    }
    return $issues.ToArray()
}

function Get-SpecrewClosedIterationSyncSentence {
    # Feature 207 iteration 003 T034 (FR-115): what the truth gate says when the step being synced is an earlier one than the
    # closeout and the iteration is closed, with copies that say so: its files are right, and the step belongs to a later
    # iteration. '' for anything else, a closed iteration with a copy that says something else included. The scaffold takes its
    # number from the caller, so no number is made up here.
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [AllowNull()][string]$FeatureRef,
        [AllowNull()][string]$IterationNumber,
        [Parameter(Mandatory = $true)][string]$Boundary
    )
    $paths = Resolve-SpecrewCrossingMirrorPaths -ProjectRoot $ProjectRoot -FeatureRef $FeatureRef -IterationNumber $IterationNumber
    if ($null -eq $paths) { return '' }
    $order = @(Get-SpecrewBoundaryOrder)
    $step = [Array]::IndexOf($order, [string](Normalize-SpecrewCanonicalBoundaryType -Boundary $Boundary))
    if ($step -lt 0 -or $step -ge [Array]::IndexOf($order, 'iteration-closeout')) { return '' }
    $last = ''
    try { $last = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string](Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot).EffectiveState['last_authorized_boundary']) } catch { $last = '' }
    if ($last -ne 'iteration-closeout' -and -not (Test-SpecrewIterationSealed -IterationDirectory $paths.IterationDir)) { return '' }
    $closed = Get-SpecrewCrossingMirrorMap -Boundary 'iteration-closeout'
    $phase = [string](Get-SpecrewMirrorMetadataValue -Path $paths.StatePath -Label 'Current Phase')
    if ([string]::IsNullOrWhiteSpace($phase) -or (Normalize-SpecrewCanonicalBoundaryType -Boundary $phase) -ne [string]$closed.CurrentPhase) { return '' }
    if ([string](Get-SpecrewMirrorMetadataValue -Path $paths.StatePath -Label 'Iteration Status') -ne [string]$closed.IterationStatus) { return '' }
    if ([string](Get-SpecrewMirrorMetadataValue -Path $paths.PlanPath -Label 'Status') -ne [string]$closed.PlanStatus) { return '' }
    $feature = Split-Path -Leaf ([string]$paths.Feature)
    $newest = @(Get-ChildItem -LiteralPath (Split-Path -Parent $paths.IterationDir) -Directory | Sort-Object Name -Descending | Select-Object -First 1)[0].Name
    $keep = 'iteration {0} is closed, and its files stay as they are.' -f $paths.Iteration
    if ($newest -ne [string]$paths.Iteration) { return ("{0} The newest iteration is {1}: run this sync for that one, or leave the iteration number out." -f $keep, $newest) }
    return ("{0} '{1}' belongs to the next iteration, which has no folder yet. Create it with its own number: pwsh -File .specify/extensions/specrew-speckit/scripts/scaffold-iteration-plan.ps1 -SpecPath specs/{2}/spec.md -IterationNumber <NNN> - then sync its plan step." -f $keep, $Boundary, $feature)
}

function Get-SpecrewReviewEngineLoadPath {
    # Feature 203 T007: the review engine's loader, from the same module tree the approval capture loads its other helpers
    # from (Resolve-SpecrewModuleInternalDirectory: the live-engine pin, SPECREW_MODULE_PATH, this file's module tree, the
    # installed module the extension was deployed from). $null when none carries it.
    param([Parameter(Mandatory)][string]$ProjectRoot)
    $internal = $null
    try { $internal = Resolve-SpecrewModuleInternalDirectory -ProjectRoot $ProjectRoot } catch { $internal = $null }
    if ([string]::IsNullOrWhiteSpace($internal)) { return $null }
    $load = Join-Path $internal 'continuous-co-review/_load.ps1'
    if (Test-Path -LiteralPath $load -PathType Leaf) { return $load }
    return $null
}

function New-SpecrewReviewBudgetRefusal {
    # Feature 203 T007 (DRIFT-048): one refusal of the before-implement verdict for its review budget. The capture reports
    # it as 'review-budget-refused' and shows the message as written, so the message carries the whole refusal standard:
    # what was not recorded, that nothing else changed, and the one action that unblocks it.
    param([Parameter(Mandatory)][string]$Message)
    $refusal = [System.InvalidOperationException]::new($Message)
    $refusal.Data['specrew_reason'] = 'review-budget-refused'
    return $refusal
}

function Invoke-SpecrewReviewBudgetSnapshot {
    # Feature 203 T007 (FR-002, FR-003, FR-008): recording the before-implement verdict snapshots the plan's review budget
    # for this iteration into a single grant, citing the verdict entry. Called by Add-SpecrewBoundaryAuthorization BEFORE
    # the verdict is saved, so whenever no grant can be written nothing is recorded: the refusal says why and how to go
    # on, and the human approves again. That covers a budget the snapshot refuses (above co_review_max_rounds, an unknown
    # reviewer, a block it cannot read), an approval that names no feature or iteration, and a review engine that cannot
    # be loaded. A before-implement verdict recorded without a grant would leave the iteration nothing to spend and no
    # way to make a grant, since a second approval for a boundary already crossed authorizes nothing (maintainer ruling,
    # DRIFT-048). Every refusal carries Data['specrew_reason'] = 'review-budget-refused' for the capture.
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [AllowNull()][AllowEmptyString()][string]$FeatureRef,
        [AllowNull()][AllowEmptyString()][string]$IterationNumber,
        [Parameter(Mandatory)][string]$VerdictEntry,
        [Parameter(Mandatory)][string]$ObservedAt,
        # Feature 203 T012 (FR-041): the typed turn the verdict was captured from, named on the budget grant it snapshots.
        [AllowNull()][AllowEmptyString()][string]$TurnIdentity = ''
    )
    $feature = if ([string]::IsNullOrWhiteSpace($FeatureRef)) { '' } else { Split-Path -Leaf $FeatureRef.Trim() }
    $iteration = if ([string]::IsNullOrWhiteSpace($IterationNumber)) { '' } else { $IterationNumber.Trim() }
    if ($iteration -match '^\d{1,2}$') { $iteration = '{0:000}' -f [int]$iteration }
    $resync = 'Sync the before-implement boundary again, naming the feature and the iteration (sync-boundary-state.ps1 -BoundaryType before-implement -FeatureRef <feature> -IterationNumber <NNN>), then send: approved for before-implement'
    if ([string]::IsNullOrWhiteSpace($feature)) {
        throw (New-SpecrewReviewBudgetRefusal -Message ('Specrew did not record the before-implement approval, because the lifecycle state names no feature for it, so the review budget it grants cannot be recorded. Nothing else was changed. ' + $resync))
    }
    if ($iteration -notmatch '^\d{3,}$') {
        throw (New-SpecrewReviewBudgetRefusal -Message ("Specrew did not record the before-implement approval, because the lifecycle state names no iteration of {0} for it, so the review budget it grants cannot be recorded. Nothing else was changed. {1}" -f $feature, $resync))
    }
    $loadedFrom = $null
    if (-not (Get-Command Resolve-ReviewBudgetForIteration -ErrorAction SilentlyContinue)) {
        $loadedFrom = Get-SpecrewReviewEngineLoadPath -ProjectRoot $ProjectRoot
        if ($null -ne $loadedFrom) { . $loadedFrom }
    }
    if (-not (Get-Command Resolve-ReviewBudgetForIteration -ErrorAction SilentlyContinue)) {
        $why = if ($null -eq $loadedFrom) { 'no Specrew review engine was found to load' } else { ("the review engine at {0} has no review budget support, so it is older than the approval capture" -f (Split-Path -Parent (Split-Path -Parent $loadedFrom))) }
        throw (New-SpecrewReviewBudgetRefusal -Message ("Specrew did not record the before-implement approval, because {0}, so the review budget it grants cannot be recorded. Nothing else was changed. Run specrew update to bring the project's Specrew files and its review engine to the same version, then send: approved for before-implement" -f $why))
    }
    $resolution = Resolve-ReviewBudgetForIteration -RepoRoot $ProjectRoot -FeatureId $feature -IterationNumber $iteration
    if (-not [bool]$resolution.ok) {
        throw (New-SpecrewReviewBudgetRefusal -Message ([string]$resolution.refusal))
    }
    $campaignId = Get-ReviewCampaignIdForIteration -FeatureId $feature -IterationNumber $iteration
    $grantArgs = @{ CampaignId = $campaignId; Resolution = $resolution; VerdictEntry = $VerdictEntry; ObservedAt = $ObservedAt }
    # A review engine older than T012 has no -TurnIdentity; the grant is still written, without the turn.
    if (-not [string]::IsNullOrWhiteSpace($TurnIdentity) -and (Get-Command New-ReviewBudgetGrantFact).Parameters.ContainsKey('TurnIdentity')) { $grantArgs['TurnIdentity'] = $TurnIdentity }
    $fact = New-ReviewBudgetGrantFact @grantArgs
    $null = Add-ReviewCampaignBudgetGrantFact -StoreRoot (Join-Path $ProjectRoot '.specrew/review/authority') -Fact $fact
    return $fact
}

function Invoke-SpecrewReviewBudgetPlanGate {
    # Feature 203 T007 (FR-002): the plan sync refuses a plan whose review budget the before-implement snapshot would
    # refuse, so the problem is met where the plan is written and not when the human approves the implementation.
    param([Parameter(Mandatory)][string]$ProjectRoot, [AllowNull()][AllowEmptyString()][string]$FeatureRef)
    $feature = if ([string]::IsNullOrWhiteSpace($FeatureRef)) { '' } else { Split-Path -Leaf $FeatureRef.Trim() }
    if ([string]::IsNullOrWhiteSpace($feature)) { return $null }
    if (-not (Test-Path -LiteralPath (Join-Path $ProjectRoot "specs/$feature/plan.md") -PathType Leaf)) { return $null }
    if (-not (Get-Command Test-ReviewBudgetPlan -ErrorAction SilentlyContinue)) {
        $load = Get-SpecrewReviewEngineLoadPath -ProjectRoot $ProjectRoot
        if ($null -ne $load) { . $load }
    }
    if (-not (Get-Command Test-ReviewBudgetPlan -ErrorAction SilentlyContinue)) {
        Write-Warning 'The plan''s review budget was not checked here because the review engine could not be loaded; the before-implement approval checks it again.'
        return $null
    }
    $check = Test-ReviewBudgetPlan -RepoRoot $ProjectRoot -FeatureId $feature
    if (-not [bool]$check.ok) { throw ([string]$check.refusal) }
    return $check
}

function Add-SpecrewBoundaryAuthorization {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$CurrentBoundary,

        [Parameter(Mandatory = $true)]
        [string]$AuthorizedBoundary,

        [Parameter(Mandatory = $true)]
        [string]$AuthorizingHuman,

        [Parameter(Mandatory = $true)]
        [string]$VerdictText,

        [AllowNull()]
        [string]$AuthCommitHash,

        [AllowNull()]
        [string]$RecordedAt,

        # F-174 iteration 011 (T004, FR-026): the provenance of THIS authorization's evidence —
        # 'hook-captured-from-transcript' (the Stop/UPS hook read the human's actual typed verdict) |
        # 'human-confirmed-at-resume' (the human explicitly re-confirmed a surfaced-pending boundary) |
        # 'unspecified'. Recorded on the verdict_history entry so the audit trail is honest about each
        # authorization's provenance strength. It is NEVER 'fabricated' — sync no longer writes authorizations.
        [AllowNull()]
        [string]$EvidenceSource,

        # AN AGENT-WRITTEN AUTHORIZATION MUST NOT BE INDISTINGUISHABLE FROM A CAPTURED ONE
        # (maintainer ruling 2026-08-12, from frozen dogfood evidence).
        #
        # Measured: verdict_history [2], bypass_history [0], on a run where capture failed three times
        # and the agent - having read this file and found this function - called it directly. Both
        # entries were stamped evidence_source 'human-confirmed-at-resume', kind 'standard': a REAL,
        # documented provenance label, self-asserted, with nothing verifying it. The ledger's entire
        # value is that a recorded human authorization means a human authorized.
        #
        # The label alone cannot be the discriminator, precisely because the agent chose a legitimate
        # one. So: only the CAPTURE PATH may claim a captured source, and any other caller must declare
        # itself here. A declared call is still recorded - the human's intent is not thrown away - but it
        # is ALSO written to bypass_history with this reason, so provenance is visible instead of silently
        # equivalent. An undeclared non-capture call is REFUSED.
        #
        # Same fabrication direction refused when a placeholder authorization reference arrived; here the
        # product's own failure induced it, which is why the guarantee moves from the agent's discipline
        # into the writer.
        [AllowNull()]
        [string]$OutOfBandReason,

        # FR-005: 'standard' (the verdict answered the live pending ask) | 'retroactive'
        # (the human reconciled an already-crossed boundary after the fact - the resume/re-confirm
        # surface, or a capture that missed its original stop). Recorded on the entry so
        # retroactive approvals are auditably distinct.
        [AllowNull()]
        [string]$Kind,

        # Feature 203 T004 (FR-022): A CAPTURED LABEL IS HONOURED ONLY THROUGH THE TURN IT CITES. The 2026-08-12 ruling
        # above made a non-capture caller declare itself, and left the captured labels on the caller's word: an agent
        # that cited the maintainer's real `confirm` turn got a verdict recorded (spec US2 scenario 5). A captured
        # source now needs the turn it came from: the host's id for it (or its act identity) and the host's record to
        # read it back from - the transcript, or the prompt as the host delivered it, which the prompt hook's own
        # reservation must vouch for. The turn is re-read and classified (Resolve-SpecrewCitedTypedAct), and only a
        # boundary verdict for this crossing is recorded, with the verdict line the turn says. Write-SpecrewTypedAct is
        # the writer that calls this; a direct call gets no further than it would.
        [AllowNull()]
        [string]$TurnIdentity,

        [AllowNull()]
        [string]$TranscriptPath,

        [AllowNull()]
        [string]$PromptText,

        [AllowNull()]
        [string]$HostKind,

        [AllowNull()]
        [string]$MessageIdentity
    )

    $currentCanonical = if ([string]::IsNullOrWhiteSpace($CurrentBoundary)) { $null } else { Resolve-SpecrewCanonicalBoundaryType -Boundary $CurrentBoundary -ParameterName 'CurrentBoundary' }
    $authorizedCanonical = Resolve-SpecrewCanonicalBoundaryType -Boundary $AuthorizedBoundary -ParameterName 'AuthorizedBoundary'
    $boundaryOrder = @(Get-SpecrewBoundaryOrder)
    $currentIndex = if ([string]::IsNullOrWhiteSpace($currentCanonical)) { -1 } else { [Array]::IndexOf($boundaryOrder, $currentCanonical) }
    $authorizedIndex = [Array]::IndexOf($boundaryOrder, $authorizedCanonical)
    # Cycle resets (FR-004 iterations; 202 T011 / FR-026 features): authorizing an earlier-phase boundary FROM a
    # closeout is the next cycle beginning, not a backward move. ONE rule, shared with the crossing deriver
    # (Get-SpecrewBoundaryCycleReset). The feature this authorization belongs to - the pending crossing's own, else
    # the active session's - is recorded on the entry too, so the next feature's reset can name what was closed.
    $authorizationFeatureRef = $null
    $closedFeatureRefForReset = $null
    try {
        $preState = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot
        $preScope = if ($null -ne $preState.EffectiveState -and $preState.EffectiveState.Contains('pending_crossing')) { ConvertTo-SpecrewBoundaryMap -Value $preState.EffectiveState['pending_crossing'] } else { $null }
        if ($null -ne $preScope -and $preScope.Contains('feature_ref') -and -not [string]::IsNullOrWhiteSpace([string]$preScope['feature_ref'])) { $authorizationFeatureRef = [string]$preScope['feature_ref'] }
        elseif ($null -ne $preState.Context -and $preState.Context.Contains('session_state') -and $null -ne $preState.Context['session_state']) {
            $preSession = ConvertTo-SpecrewBoundaryMap -Value $preState.Context['session_state']
            if ($null -ne $preSession -and $preSession.Contains('feature_ref') -and -not [string]::IsNullOrWhiteSpace([string]$preSession['feature_ref'])) { $authorizationFeatureRef = Split-Path -Leaf ([string]$preSession['feature_ref']) }
        }
        if ($null -ne $preState.EffectiveState) { $closedFeatureRefForReset = Get-SpecrewClosedFeatureRef -VerdictHistory @($preState.EffectiveState['verdict_history']) }
    }
    catch { $authorizationFeatureRef = $null; $closedFeatureRefForReset = $null }
    $cycleReset = Get-SpecrewBoundaryCycleReset -LastAuthorizedBoundary $currentCanonical -WorkingBoundary $authorizedCanonical -ClosedFeatureRef $closedFeatureRefForReset -WorkingFeatureRef $authorizationFeatureRef
    if ($authorizedIndex -lt $currentIndex -and -not [bool]$cycleReset.IsReset) {
        throw "Cannot authorize '$authorizedCanonical' from '$currentCanonical' because it moves backward in the canonical order."
    }

    $parseResult = Parse-SpecrewBoundaryVerdict -VerdictText $VerdictText
    if (-not $parseResult.Authorized) {
        throw "Verdict '$VerdictText' did not parse into an authorized boundary verdict."
    }

    $effectiveRecordedAt = if ([string]::IsNullOrWhiteSpace($RecordedAt)) { (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') } else { $RecordedAt.Trim() }
    $effectiveAuthCommitHash = if ([string]::IsNullOrWhiteSpace($AuthCommitHash)) {
        $resolvedHead = @(& git -C (Resolve-ProjectPath -Path $ProjectRoot) rev-parse --verify HEAD 2>$null)
        if ($LASTEXITCODE -eq 0 -and $resolvedHead.Count -gt 0) { [string]$resolvedHead[0] } else { $null }
    }
    else {
        $AuthCommitHash.Trim()
    }

    $enforcementState = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot
    if ($enforcementState.NeedsMigration) {
        Initialize-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot -CurrentBoundary $currentCanonical | Out-Null
        $enforcementState = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot
    }

    if ($enforcementState.Issues.Count -gt 0) {
        throw "Boundary enforcement state is malformed: $($enforcementState.Issues -join '; ')"
    }

    $effectiveEvidenceSource = if ([string]::IsNullOrWhiteSpace($EvidenceSource)) { 'unspecified' } else { $EvidenceSource.Trim() }
    # The sources the capture path actually emits, read from HandoverStore.ps1 rather than composed.
    # W45 added 'hook-captured-user-prompt': the prompt-entry event's own text, on hosts whose prompt
    # event carries no transcript path - the same channel and label the partial-signoff, workshop-repair
    # and round-approval writers use. It is captured provenance, not out-of-band: the hook saw the
    # human's typed turn at the moment they submitted it.
    $capturedEvidenceSources = @('hook-captured-from-transcript', 'hook-captured-from-transcript-pending-artifact', 'hook-captured-user-prompt')
    $isCapturedProvenance = $capturedEvidenceSources -ccontains $effectiveEvidenceSource
    # Feature 203 T004 (FR-022): the cited turn, re-derived before anything is read as a duplicate or written.
    $citedTurnIdentity = $null
    if ($isCapturedProvenance) {
        if (-not (Get-Command Resolve-SpecrewCitedTypedAct -ErrorAction SilentlyContinue)) {
            throw "A captured verdict is recorded only from the typed turn it came from, and the reader for that turn is not loaded; nothing was recorded."
        }
        if ([string]::IsNullOrWhiteSpace($TurnIdentity)) {
            throw ("A captured verdict is recorded only from the typed turn it came from, and no turn was cited; nothing was recorded. " +
                "Pass -TurnIdentity with the host's record of that turn, or, if a human approved out of band, -OutOfBandReason with a non-capture -EvidenceSource.")
        }
        $cited = Resolve-SpecrewCitedTypedAct -ProjectRoot $ProjectRoot -HostKind $HostKind -TurnIdentity $TurnIdentity -TranscriptPath $TranscriptPath -PromptText $PromptText -MessageIdentity $MessageIdentity
        if ([string]$cited.Kind -ceq 'none' -and [string]$cited.Reason -ceq 'already-recorded') {
            foreach ($recorded in @($enforcementState.EffectiveState['verdict_history'])) {
                $recordedMap = if ($recorded -is [System.Collections.IDictionary]) { $recorded } else { $recorded | ConvertTo-Json -Depth 12 | ConvertFrom-Json -AsHashtable -Depth 12 }
                if ($null -ne $recordedMap -and [string]$recordedMap['turn_identity'] -ceq [string]$cited.TurnIdentity) {
                    return [pscustomobject]@{
                        AuthorizedBoundary = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$recordedMap['to_boundary'])
                        StoredVerdict      = [string]$recordedMap['verdict_text']
                        RecordedAt         = [string]$recordedMap['recorded_at']
                        DirectiveSentinel  = 'SPECREW_BOUNDARY_AUTHORIZED'
                    }
                }
            }
        }
        if ([string]$cited.Kind -cne 'boundary-verdict') {
            # Feature 207 E84a P1: the act's reason travels with the refusal, so the capture can say the two order refusals a
            # real approval can meet in plain words (ConvertTo-SpecrewVerdictOrderCaptureRefusal). Same message, same type.
            $notVerdict = [System.Management.Automation.RuntimeException]::new(("The cited turn is not a boundary verdict ({0}: {1}); nothing was recorded." -f [string]$cited.Kind, [string]$cited.Reason))
            $notVerdict.Data['specrew_reason'] = [string]$cited.Reason
            throw $notVerdict
        }
        $expectedTarget = '{0}->{1}' -f [string]$currentCanonical, $authorizedCanonical
        if ([string]$cited.Target -cne $expectedTarget) {
            throw ("The cited verdict answers '{0}', not '{1}'; nothing was recorded." -f [string]$cited.Target, $expectedTarget)
        }
        $VerdictText = [string]$cited.VerdictText
        $citedTurnIdentity = [string]$cited.TurnIdentity
    }

    # IDEMPOTENCE ON (CROSSING + VERDICT TEXT) - T004/FR-010, maintainer constraint 2026-08-10.
    #
    # ONE human verdict reaches this writer TWICE BY DESIGN: Invoke-SpecrewBoundaryVerdictCapture is
    # called from the UserPromptSubmit/PreInvocation hook AND again from Stop at end-of-turn, and both
    # read the same transcript. Two history entries for one verdict is the FABRICATION direction and
    # the unrecoverable one - in the ledger, two authorizations are indistinguishable from two real
    # approvals.
    #
    # The key is the crossing's DESTINATION plus the VERDICT TEXT, matched against the NEWEST entry.
    # Three things about that, each load-bearing:
    #
    #   * NOT keyed on the cursor. The previous form required the cursor to ALREADY sit on the
    #     authorized boundary, so it was only correct once the first write had landed and moved it -
    #     it relied on the two paths never overlapping, which is precisely the wiring that drifts.
    #   * NOT keyed on from_boundary. The second write arrives AFTER the cursor advanced, so its
    #     from_boundary is the destination itself (a self-transition); comparing it would miss every
    #     real duplicate.
    #   * NOT the authorization entry id. Get-SpecrewBoundaryAuthorizationEntryId hashes recorded_at,
    #     which necessarily differs between a prompt-submit write and a Stop write of the same
    #     verdict, so it can never recognise the duplicate it would need to catch.
    #
    # Comparing the VERDICT TEXT is what makes this narrower than what it replaces: a genuinely
    # different verdict for the same boundary is no longer swallowed as a duplicate.
    #
    # NEWEST-ENTRY-ONLY is what keeps it from eating a legitimate repeat: a later iteration cycle
    # re-approving the same boundary with byte-identical text has other entries appended in between,
    # so it appends normally. Only a verdict that is its own immediate predecessor is a duplicate.
    #
    # Feature 207 E84a (the reviewer session's ruling, 13 Dec): KEYED ON THE CROSSING where both sides name one. An entry
    # carries the crossing it answered (crossing_id). The same crossing and the same boundary is one verdict, whatever the
    # turns (a queued retype gives no second entry, allowance or budget effect); a different crossing is never a duplicate
    # (a fresh approval with the same words as the last one was swallowed). An entry or a write with no crossing id keeps
    # the text rule above.
    $waitingCrossingId = ''
    try {
        $waitingForDuplicate = Get-SpecrewPendingVerdictState -ProjectRoot $ProjectRoot
        if ($null -ne $waitingForDuplicate -and [bool]$waitingForDuplicate.HasPendingVerdict) { $waitingCrossingId = ([string]$waitingForDuplicate.CrossingId).Trim() }
    }
    catch { $waitingCrossingId = '' }
    $existingHistory = @($enforcementState.EffectiveState['verdict_history'])
    if ($existingHistory.Count -gt 0) {
        $newestEntry = $existingHistory[-1]
        $newestMap = if ($newestEntry -is [System.Collections.IDictionary]) { $newestEntry } else { $newestEntry | ConvertTo-Json -Depth 12 | ConvertFrom-Json -AsHashtable -Depth 12 }
        $newestCrossingId = if ($newestMap.Contains('crossing_id')) { ([string]$newestMap['crossing_id']).Trim() } else { '' }
        $sameBoundary = ((Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$newestMap['to_boundary'])) -eq $authorizedCanonical)
        $isDuplicate = if (-not [string]::IsNullOrWhiteSpace($newestCrossingId) -and -not [string]::IsNullOrWhiteSpace($waitingCrossingId)) { $sameBoundary -and $newestCrossingId -ceq $waitingCrossingId }
        else { $sameBoundary -and [string]$newestMap['verdict_text'] -ceq [string]$VerdictText }
        if ($isDuplicate) {
            return [pscustomobject]@{
                AuthorizedBoundary = $authorizedCanonical
                StoredVerdict      = [string]$newestMap['verdict_text']
                RecordedAt         = [string]$newestMap['recorded_at']
                DirectiveSentinel  = 'SPECREW_BOUNDARY_AUTHORIZED'
            }
        }
    }

    $verdictHistory = New-Object System.Collections.Generic.List[object]
    foreach ($entry in @($enforcementState.State['verdict_history'])) {
        $verdictHistory.Add($entry) | Out-Null
    }
    $isOutOfBand = -not $isCapturedProvenance
    if ($isOutOfBand -and [string]::IsNullOrWhiteSpace($OutOfBandReason)) {
        throw ("This authorization was not recorded by Specrew's verdict capture, so it cannot be recorded as one. " +
            "If a human approved and capture did not take it, say so explicitly by passing -OutOfBandReason with what happened; " +
            "it will be recorded as an authorization AND as a bypass, so the audit trail shows how it was made. " +
            "Evidence source seen: '$effectiveEvidenceSource'.")
    }
    $effectiveKind = if ([string]::IsNullOrWhiteSpace($Kind)) { 'standard' } else { $Kind.Trim().ToLowerInvariant() }
    if ($effectiveKind -notin @('standard', 'retroactive')) {
        throw "Authorization kind '$Kind' is not recognized (standard | retroactive)."
    }
    $newAuthorization = [ordered]@{
        from_boundary     = $currentCanonical
        to_boundary       = $authorizedCanonical
        verdict_text      = $VerdictText
        authorizing_human = $AuthorizingHuman.Trim()
        recorded_at       = $effectiveRecordedAt
        auth_commit_hash  = $effectiveAuthCommitHash
        evidence_source   = $effectiveEvidenceSource
        kind              = $effectiveKind
        # Carried ON the entry, not only in bypass_history, so a reader of verdict_history alone can
        # still tell a captured authorization from a declared out-of-band one.
        out_of_band       = [bool]$isOutOfBand
    }
    $newAuthorization['authorization_id'] = Get-SpecrewBoundaryAuthorizationEntryId -Entry $newAuthorization
    # 202 T011 (FR-026): new entries name their feature. Added after the id, which hashes a fixed field list, so the
    # id derivation is unchanged; legacy entries are never rewritten.
    if (-not [string]::IsNullOrWhiteSpace($authorizationFeatureRef)) { $newAuthorization['feature_ref'] = $authorizationFeatureRef }
    # Feature 207 E84a: the crossing this verdict answered, for the duplicate rule (added after the id, as feature_ref is).
    if (-not [string]::IsNullOrWhiteSpace($waitingCrossingId)) { $newAuthorization['crossing_id'] = $waitingCrossingId }
    # Feature 203 T004 (FR-022, FR-023): a captured entry names the act identity it was re-derived from, never the text.
    if (-not [string]::IsNullOrWhiteSpace($citedTurnIdentity)) { $newAuthorization['turn_identity'] = $citedTurnIdentity }
    # Feature 207 E93 fix 3 (the reviewer session's ruling, 13 Dec): and the host that turn was typed on, so the sender check
    # looks for it on that host's record. An entry without it was looked up as a Claude turn: a Codex verdict was not found.
    if (-not [string]::IsNullOrWhiteSpace($citedTurnIdentity) -and -not [string]::IsNullOrWhiteSpace($HostKind)) { $newAuthorization['host_kind'] = $HostKind.Trim().ToLowerInvariant() }
    # Feature 203 T007 (FR-003): the before-implement verdict snapshots the review budget before it is saved, so a refused
    # budget records neither (Invoke-SpecrewReviewBudgetSnapshot).
    if ($authorizedCanonical -ceq 'before-implement') {
        $budgetSession = if ($null -ne $enforcementState.Context -and $enforcementState.Context.Contains('session_state') -and $null -ne $enforcementState.Context['session_state']) { ConvertTo-SpecrewBoundaryMap -Value $enforcementState.Context['session_state'] } else { $null }
        # The session's iteration belongs to the session's feature; when the pending crossing names another feature, it is
        # not this approval's iteration, and the snapshot refuses rather than grant the wrong one.
        $budgetSessionFeature = if ($null -ne $budgetSession -and $budgetSession.Contains('feature_ref') -and -not [string]::IsNullOrWhiteSpace([string]$budgetSession['feature_ref'])) { Split-Path -Leaf ([string]$budgetSession['feature_ref']).Trim() } else { '' }
        $budgetFeature = if ([string]::IsNullOrWhiteSpace($authorizationFeatureRef)) { '' } else { Split-Path -Leaf ([string]$authorizationFeatureRef).Trim() }
        $budgetIteration = if ($null -ne $budgetSession -and $budgetSession.Contains('iteration_number') -and $budgetSessionFeature -ceq $budgetFeature) { [string]$budgetSession['iteration_number'] } else { $null }
        # Feature 207 iteration 002 T002 (FR-060, E220): WHEN THE STEP RECORD IS OUT OF DATE THE SESSION NAMES THE CLOSED
        # ITERATION, and the grant was written on the closed iteration's campaign: the approved iteration had no budget,
        # and a review started with no iteration named ran on the closed one's. The approval is for the iteration the
        # work is in, so that iteration's campaign gets the grant.
        if (-not [string]::IsNullOrWhiteSpace($budgetIteration)) {
            $budgetWorkIteration = Get-SpecrewStaleStepRecordIteration -ProjectRoot $ProjectRoot -FeatureRef $budgetFeature -SessionIteration $budgetIteration
            if (-not [string]::IsNullOrWhiteSpace($budgetWorkIteration)) { $budgetIteration = $budgetWorkIteration }
        }
        $null = Invoke-SpecrewReviewBudgetSnapshot -ProjectRoot $ProjectRoot -FeatureRef $authorizationFeatureRef -IterationNumber $budgetIteration `
            -VerdictEntry ([string]$newAuthorization['authorization_id']) -ObservedAt $effectiveRecordedAt -TurnIdentity $citedTurnIdentity
    }
    $verdictHistory.Add($newAuthorization) | Out-Null

    # THE BYPASS RECORD IS THE POINT. Without this, a declared out-of-band authorization would still
    # leave bypass_history at zero - which is the exact state the frozen evidence shows and the reason
    # nobody could tell the run had gone off the sanctioned path.
    $bypassHistoryForAuthorization = New-Object System.Collections.Generic.List[object]
    foreach ($existingBypass in @($enforcementState.State['bypass_history'])) { $bypassHistoryForAuthorization.Add($existingBypass) | Out-Null }
    if ($isOutOfBand) {
        $bypassHistoryForAuthorization.Add([ordered]@{
                session_id             = $null
                reason                 = ('authorization-recorded-out-of-band: ' + $OutOfBandReason.Trim())
                recorded_at            = $effectiveRecordedAt
                boundary               = $authorizedCanonical
                launch_mode            = $null
                agent_response_snippet = Get-SpecrewBoundaryEnforcementSnippet -Value $VerdictText
                auth_commit_hash       = $effectiveAuthCommitHash
            }) | Out-Null
    }

    $nextScope = $null
    $scope = if ($enforcementState.State.Contains('pending_crossing')) { ConvertTo-SpecrewBoundaryMap -Value $enforcementState.State['pending_crossing'] } else { $null }
    $rebindSession = if ($enforcementState.Context.Contains('session_state') -and $null -ne $enforcementState.Context['session_state']) { ConvertTo-SpecrewBoundaryMap -Value $enforcementState.Context['session_state'] } else { $null }
    $rebindFeature = if ($null -ne $rebindSession -and $rebindSession.Contains('feature_ref')) { [string]$rebindSession['feature_ref'] } else { $null }
    $rebindIteration = if ($null -ne $rebindSession -and $rebindSession.Contains('iteration_number')) { [string]$rebindSession['iteration_number'] } else { $null }
    # The working boundary the rebind starts from: the stored crossing's, else the session's (the legacy branch below).
    $rebindWorking = if ($null -ne $scope) { [string]$scope['working_boundary'] } elseif ($null -ne $rebindSession -and $rebindSession.Contains('boundary_type')) { [string]$rebindSession['boundary_type'] } else { $null }
    $closeoutResetRebind = $authorizedCanonical -eq 'iteration-closeout' -and
        (Normalize-SpecrewCanonicalBoundaryType -Boundary $rebindWorking) -eq 'iteration-closeout' -and
        -not [string]::IsNullOrWhiteSpace($effectiveAuthCommitHash)
    $closeoutResetTree = $null
    if ($closeoutResetRebind) {
        try { $closeoutResetTree = Get-SpecrewGitArtifactStateId -ProjectRoot $ProjectRoot -BoundaryCommitHash $effectiveAuthCommitHash } catch { $closeoutResetTree = $null }
        if ([string]::IsNullOrWhiteSpace($closeoutResetTree)) { $closeoutResetRebind = $false }
    }
    if ($closeoutResetRebind) {
        # Feature 207 E201: the closeout approval opens the next iteration's plan crossing the way the sync's own successor
        # auto-open does - working boundary plan, at the approval's own commit and tree. It used to keep the closed
        # crossing's working boundary (iteration-closeout) and commit; every later approval carried them, and the ratchet
        # then read an approved closeout as a waiting one. The caller's working boundary stays iteration-closeout, so the
        # constructor still looks for the owed plan.md in the NEXT iteration.
        $nextScope = New-SpecrewPendingCrossingScope `
            -LastAuthorizedBoundary $authorizedCanonical `
            -WorkingBoundary 'iteration-closeout' `
            -BoundaryCommitHash $effectiveAuthCommitHash `
            -ArtifactStateId $closeoutResetTree `
            -RecordedAt $effectiveRecordedAt `
            -ExistingScope $null `
            -OpenNextCrossingWhenBoundaryAuthorized `
            -ProjectRoot $ProjectRoot -FeatureRef $rebindFeature -IterationNumber $rebindIteration
    }
    elseif ($null -ne $scope) {
        # FR-024 (T014): the rebind mints the NEXT crossing through the same gated constructor.
        $nextScope = New-SpecrewPendingCrossingScope `
            -LastAuthorizedBoundary $authorizedCanonical `
            -WorkingBoundary ([string]$scope['working_boundary']) `
            -BoundaryCommitHash ([string]$scope['boundary_commit_hash']) `
            -ArtifactStateId ([string]$scope['artifact_state_id']) `
            -RecordedAt $effectiveRecordedAt `
            -ExistingScope $null `
            -ProjectRoot $ProjectRoot -FeatureRef $rebindFeature -IterationNumber $rebindIteration
    }
    elseif (-not [string]::IsNullOrWhiteSpace($effectiveAuthCommitHash)) {
        $legacyWorking = $null
        if ($enforcementState.Context.Contains('session_state') -and $null -ne $enforcementState.Context['session_state']) {
            $legacySession = ConvertTo-SpecrewBoundaryMap -Value $enforcementState.Context['session_state']
            if ($legacySession.Contains('boundary_type')) { $legacyWorking = [string]$legacySession['boundary_type'] }
        }
        if (-not [string]::IsNullOrWhiteSpace($legacyWorking)) {
            try {
                $authTree = Get-SpecrewGitArtifactStateId -ProjectRoot $ProjectRoot -BoundaryCommitHash $effectiveAuthCommitHash
                $nextScope = New-SpecrewPendingCrossingScope -LastAuthorizedBoundary $authorizedCanonical -WorkingBoundary $legacyWorking -BoundaryCommitHash $effectiveAuthCommitHash -ArtifactStateId $authTree -RecordedAt $effectiveRecordedAt -ExistingScope $null -ProjectRoot $ProjectRoot -FeatureRef $rebindFeature -IterationNumber $rebindIteration
            }
            catch { $nextScope = $null }
        }
    }

    $updatedState = [ordered]@{
        enabled                  = [bool]$enforcementState.State['enabled']
        last_authorized_boundary = $authorizedCanonical
        pending_next_boundary    = if ($null -eq $nextScope) { $null } else { [string]$nextScope['to_boundary'] }
        pending_crossing         = $nextScope
        verdict_history          = @($verdictHistory.ToArray())
        correction_history       = if ($enforcementState.State.Contains('correction_history')) { @($enforcementState.State['correction_history']) } else { @() }
        # The list built above, not the pre-existing state: an out-of-band authorization appends a bypass
        # entry, and writing the original array back would discard it and leave bypass_history at zero -
        # the very reading that made the frozen evidence look like a clean run.
        bypass_history           = @($bypassHistoryForAuthorization.ToArray())
    }
    # 202 T032 (B4F-146's class): an approved feature closeout is where the feature stops being active - in the
    # session state this capture writes, never when the closeout is asked for.
    $featureCloseoutApproved = ($authorizedCanonical -ceq 'feature-closeout')
    if ($featureCloseoutApproved -and $null -ne $rebindSession -and $null -ne $enforcementState.Context) {
        $rebindSession['active'] = $false
        $enforcementState.Context['session_state'] = $rebindSession
    }

    Set-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot -BoundaryEnforcement $updatedState -Context $enforcementState.Context | Out-Null

    # 202 T032: and the rest of what the feature closeout releases - the pointer, the lock, the claim, the
    # frontmatter copies of the active flag. A failure is loud but never un-records the verdict.
    if ($featureCloseoutApproved -and -not [string]::IsNullOrWhiteSpace($rebindFeature)) {
        try { $null = Invoke-SpecrewFeatureCloseoutRelease -ProjectRoot $ProjectRoot -FeatureRef $rebindFeature -SessionState $rebindSession -ApprovedAt $effectiveRecordedAt }
        catch {
            try { [Console]::Error.WriteLine(('[specrew-governance] WARN FEATURE_CLOSEOUT_NOT_RELEASED the feature-closeout approval for {0} is recorded but its release failed: {1}' -f $rebindFeature, $_.Exception.Message)) } catch { $null = $_ }
        }
    }

    # 202 T031 (B4F-146): the iteration is listed as closed HERE, when the human's closeout approval is recorded -
    # never by the sync that asks for it. The entry is idempotent and lives outside the iteration, so the seal
    # below still pins exactly what the verdict accepted. A failure is loud but never un-records the verdict.
    if ($authorizedCanonical -ceq 'iteration-closeout' -and -not [string]::IsNullOrWhiteSpace($rebindFeature) -and -not [string]::IsNullOrWhiteSpace($rebindIteration)) {
        try {
            Add-SpecrewClosedIterationEntry -ProjectRoot $ProjectRoot -Feature $rebindFeature -Iteration $rebindIteration -ClosedAt $effectiveRecordedAt
        }
        catch {
            try { [Console]::Error.WriteLine(('[specrew-governance] WARN CLOSED_INDEX_NOT_WRITTEN the closeout verdict for {0}/{1} is recorded but the closed-iteration index could not be updated: {2}. Run: validate-governance.ps1 -RebuildClosedIndex' -f $rebindFeature, $rebindIteration, $_.Exception.Message)) } catch { $null = $_ }
        }
    }

    # FR-030 (T021): the authority is written; now every enumerated copy of it is written by the SAME writer,
    # in the same act. The mirror write is subordinate to the authority write - a failure here is loud but
    # never un-records the verdict - and the truth gate at the next sync compares every copy it names.
    $mirrorResult = $null
    try {
        $mirrorResult = Sync-SpecrewCrossingMirrors -ProjectRoot $ProjectRoot -AuthorizedBoundary $authorizedCanonical `
            -FeatureRef $rebindFeature -IterationNumber $rebindIteration -Reason 'authorization' -NowUtc $effectiveRecordedAt
        # THE SEAL IS THIS CAPTURE'S LAST ACT at iteration-closeout (fix 5, B4F-063). The advance above has
        # written `complete` into the copies; what is on disk now is what the human's verdict accepted, and
        # that is what the seal pins. Written here, after the mirrors, and never at the boundary's arrival.
        if ($authorizedCanonical -ceq 'iteration-closeout' -and $null -ne $mirrorResult -and [bool]$mirrorResult.Attempted -and
            $mirrorResult.PSObject.Properties['IterationDir'] -and -not [string]::IsNullOrWhiteSpace([string]$mirrorResult.IterationDir) -and
            (Get-Command -Name 'Invoke-SpecrewCloseoutSeal' -ErrorAction SilentlyContinue)) {
            # Feature 206 T035 (FR-017): redraw the closeout dashboard from the advanced records, then seal it. A failed
            # redraw is loud but never blocks the seal or un-records the verdict.
            try {
                Invoke-SpecrewCloseoutDashboardRedraw -ProjectRoot $ProjectRoot -IterationDirectory ([string]$mirrorResult.IterationDir) -Feature $rebindFeature -Iteration $rebindIteration
            }
            catch {
                try { [Console]::Error.WriteLine(('[specrew-governance] WARN CLOSEOUT_DASHBOARD_NOT_REDRAWN the closeout verdict for {0}/{1} is recorded and the iteration is sealed, but its dashboard still shows the arrival''s view: {2}. Run: specrew where --capture-kind iteration-closeout, then specrew reseal --feature {0} --iteration {1}' -f $rebindFeature, $rebindIteration, $_.Exception.Message)) } catch { $null = $_ }
            }
            try {
                $sealPath = Invoke-SpecrewCloseoutSeal -ProjectRoot $ProjectRoot -IterationDirectory ([string]$mirrorResult.IterationDir) -Feature $rebindFeature -Iteration $rebindIteration
                if (-not [string]::IsNullOrWhiteSpace([string]$sealPath)) { $mirrorResult | Add-Member -NotePropertyName 'SealPath' -NotePropertyValue ([string]$sealPath) -Force }
            }
            catch {
                try { [Console]::Error.WriteLine(('[specrew-governance] WARN ITERATION_NOT_SEALED the closeout verdict for {0}/{1} is recorded but the iteration could not be sealed: {2}. Run: specrew reseal --feature {0} --iteration {1}' -f $rebindFeature, $rebindIteration, $_.Exception.Message)) } catch { $null = $_ }
            }
        }
    }
    catch {
        try { [Console]::Error.WriteLine(('[specrew-governance] WARN CROSSING_MIRRORS_NOT_WRITTEN the verdict for {0} is recorded but its copies in state.md/plan.md could not be written: {1}. Re-run the boundary sync to re-mirror.' -f $authorizedCanonical, $_.Exception.Message)) } catch { $null = $_ }
    }

    return [pscustomobject]@{
        AuthorizedBoundary = $authorizedCanonical
        StoredVerdict      = $VerdictText
        RecordedAt         = $effectiveRecordedAt
        DirectiveSentinel  = 'SPECREW_BOUNDARY_AUTHORIZED'
        Mirrors            = $mirrorResult
    }
}

function Write-SpecrewBoundaryAuthorizationDirective {
    param(
        [Parameter(Mandatory = $true)]
        [string]$CurrentBoundary,

        [Parameter(Mandatory = $true)]
        [string]$RequestedBoundary,

        [Parameter(Mandatory = $true)]
        [string]$DirectiveSentinel,

        [AllowNull()]
        [pscustomobject]$ParseResult,

        [AllowNull()]
        [string]$BypassReason
    )

    # DRIFT-198-I011-012: the gate reports first crossings in marker vocabulary, so the from-side
    # may be the marker-only 'intake' — the same tolerance New-SpecrewBoundaryCrossingIdentity
    # already has. 'intake' is display vocabulary here; it is never a canonical boundary.
    $normalizedCurrent = Normalize-SpecrewCanonicalBoundaryType -Boundary $CurrentBoundary
    $currentCanonical = if ($normalizedCurrent -eq 'intake') { 'intake' } else { Resolve-SpecrewCanonicalBoundaryType -Boundary $CurrentBoundary -ParameterName 'CurrentBoundary' }
    $requestedCanonical = Resolve-SpecrewCanonicalBoundaryType -Boundary $RequestedBoundary -ParameterName 'RequestedBoundary'
    $sentinel = $DirectiveSentinel.Trim()
    if ($sentinel -notin @('SPECREW_BOUNDARY_BLOCKED', 'SPECREW_BOUNDARY_AUTHORIZED', 'SPECREW_BOUNDARY_BYPASS_ACTIVE', 'SPECREW_BOUNDARY_VERDICT_UNRECOGNIZED')) {
        throw "DirectiveSentinel '$DirectiveSentinel' is not recognized."
    }

    switch ($sentinel) {
        'SPECREW_BOUNDARY_AUTHORIZED' {
            return @(
                'SPECREW_BOUNDARY_AUTHORIZED'
                ('Boundary `{0} -> {1}` is authorized.' -f $currentCanonical, $requestedCanonical)
            ) -join [Environment]::NewLine
        }
        'SPECREW_BOUNDARY_BYPASS_ACTIVE' {
            return @(
                'SPECREW_BOUNDARY_BYPASS_ACTIVE'
                'Boundary enforcement is bypassed for this session.'
                ('Reason: {0}' -f (Get-DecisionLedgerOptionalValue -Value $BypassReason))
            ) -join [Environment]::NewLine
        }
        'SPECREW_BOUNDARY_VERDICT_UNRECOGNIZED' {
            return @(
                'SPECREW_BOUNDARY_VERDICT_UNRECOGNIZED'
                ('Boundary `{0} -> {1}` still requires explicit human authorization.' -f $currentCanonical, $requestedCanonical)
                'Recognized verdicts:'
            ) + @(Get-SpecrewBoundaryEnforcementRecognizedVerdicts -RequestedBoundary $requestedCanonical | ForEach-Object { "- $_" }) -join [Environment]::NewLine
        }
        default {
            return @(
                'SPECREW_BOUNDARY_BLOCKED'
                ('Boundary `{0} -> {1}` requires explicit human authorization.' -f $currentCanonical, $requestedCanonical)
                'Recognized verdicts:'
            ) + @(Get-SpecrewBoundaryEnforcementRecognizedVerdicts -RequestedBoundary $requestedCanonical | ForEach-Object { "- $_" }) -join [Environment]::NewLine
        }
    }
}

function Add-SpecrewBoundaryBypassRecord {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$SessionId,

        [Parameter(Mandatory = $true)]
        [string]$Reason,

        [AllowNull()]
        [string]$Boundary,

        [AllowNull()]
        [string]$LaunchMode,

        [AllowNull()]
        [string]$AgentResponseSnippet,

        [AllowNull()]
        [string]$AuthCommitHash
    )

    $enforcementState = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot
    if ($enforcementState.NeedsMigration) {
        Initialize-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot -CurrentBoundary $null | Out-Null
        $enforcementState = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot
    }

    if ($enforcementState.Issues.Count -gt 0) {
        throw "Boundary enforcement state is malformed: $($enforcementState.Issues -join '; ')"
    }

    $bypassHistory = New-Object System.Collections.Generic.List[object]
    foreach ($entry in @($enforcementState.State['bypass_history'])) {
        $bypassHistory.Add($entry) | Out-Null
    }

    $canonicalBoundary = if ([string]::IsNullOrWhiteSpace($Boundary)) { $null } else { Resolve-SpecrewCanonicalBoundaryType -Boundary $Boundary -ParameterName 'Boundary' }
    $bypassHistory.Add([ordered]@{
        session_id              = $SessionId
        reason                  = $Reason.Trim()
        recorded_at             = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        boundary                = $canonicalBoundary
        launch_mode             = $LaunchMode
        agent_response_snippet  = Get-SpecrewBoundaryEnforcementSnippet -Value $AgentResponseSnippet
        auth_commit_hash        = $AuthCommitHash
    }) | Out-Null

    $updatedState = [ordered]@{
        enabled                  = [bool]$enforcementState.State['enabled']
        last_authorized_boundary = $enforcementState.State['last_authorized_boundary']
        pending_next_boundary    = $enforcementState.State['pending_next_boundary']
        pending_crossing         = if ($enforcementState.State.Contains('pending_crossing')) { $enforcementState.State['pending_crossing'] } else { $null }
        verdict_history          = @($enforcementState.State['verdict_history'])
        correction_history       = if ($enforcementState.State.Contains('correction_history')) { @($enforcementState.State['correction_history']) } else { @() }
        bypass_history           = @($bypassHistory.ToArray())
    }
    Set-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot -BoundaryEnforcement $updatedState -Context $enforcementState.Context | Out-Null
    return $updatedState
}

function Get-SpecrewBoundaryEnforcementSummary {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    $state = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot
    if ($state.NeedsMigration -or $state.Issues.Count -gt 0 -or $null -eq $state.State) {
        return [pscustomobject]@{
            Enabled                = $false
            LastAuthorizedBoundary = $null
            PendingNextBoundary    = $null
            LastEnforcementAt      = $null
            EnforcementEventCount  = 0
            BypassEventCount       = 0
            CorrectionEventCount   = 0
        }
    }

    $verdictHistory = @($state.EffectiveState['verdict_history'])
    $correctionHistory = @()
    if ($state.State.Contains('correction_history')) { $correctionHistory = @($state.State['correction_history']) }
    $bypassHistory = @($state.State['bypass_history'])
    $latestTimestamp = @(
        $verdictHistory | ForEach-Object { [string]($_.recorded_at) }
        $bypassHistory | ForEach-Object { [string]($_.recorded_at) }
    ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object | Select-Object -Last 1

    return [pscustomobject]@{
        Enabled                = [bool]$state.EffectiveState['enabled']
        LastAuthorizedBoundary = $state.EffectiveState['last_authorized_boundary']
        PendingNextBoundary    = $state.EffectiveState['pending_next_boundary']
        LastEnforcementAt      = $latestTimestamp
        EnforcementEventCount  = ($verdictHistory.Count + $bypassHistory.Count)
        BypassEventCount       = $bypassHistory.Count
        CorrectionEventCount   = $correctionHistory.Count
    }
}

function Get-ValidatorGlobalStatePathspecs {
    # NOTE: `.specify/feature.json` was previously in this list but is purely a
    # "current feature pointer" consumed only by scaffold-feature-closeout-dashboard.ps1
    # for path resolution — no validator rule depends on it. Including it forced
    # every feature-transitioning PR (e.g., feature-closeout PRs) to fall back to
    # full-repo validation, multiplying the wait time on PR-CI. Removed per the
    # 2026-05-22 push-to-main scoping work (companion to Proposal 087).
    return @(
        '.specrew/config.yml'
        '.specrew/constitution.md'
        '.specrew/iteration-config.yml'
        '.specrew/role-assignments.yml'
        '.specrew/presets/'
        '.specrew/presets/**'
        '.specrew/lenses/'
        '.specrew/lenses/**'
        '.specrew/roadmap.yml'
        '.squad/identity/wisdom.md'
    )
}

function Get-ChangedMarkdownFiles {
    # Proposal 088: identifies .md files that the lint gate should check at boundary-sync time.
    #
    # Resolution order (Fix following F-040 calc-v2 dogfooding 2026-05-23):
    #   1. If a base ref AND HEAD are available, return `git diff <baseRef>...HEAD -- '*.md'`
    #      (committed changes since the branch diverged).
    #   2. Otherwise fall back to working-tree status: `git ls-files -m -o --exclude-standard -- '*.md'`
    #      (uncommitted modified + untracked-but-not-ignored .md files).
    #
    # The fallback is necessary because the original implementation went no-op when:
    #   - the repo has zero commits (greenfield-new), so `git rev-parse HEAD` fails AND
    #     `git diff baseRef...HEAD` has no HEAD to diff against;
    #   - the repo has no remote/origin (so `Get-SpecrewLocalScopeBaseRef` returns null).
    # Both conditions ride on top of any fresh-project run, defeating the lint gate during the
    # entire pre-first-commit scaffolding phase — exactly when the model writes the most markdown.
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    $resolvedProjectRoot = Resolve-ProjectPath -Path $ProjectRoot

    $markdownFiles = New-Object System.Collections.Generic.List[string]
    # Deduplicated ordinally (review round 7 sweep, C2): -notcontains compares without case, so on a case-sensitive
    # checkout the second of two changed files differing only in case was dropped and never linted.
    $seenMarkdownFiles = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)

    $baseRef = Get-SpecrewLocalScopeBaseRef -ProjectRoot $resolvedProjectRoot
    $usedDiffPath = $false
    if (-not [string]::IsNullOrWhiteSpace($baseRef)) {
        # Confirm HEAD exists before attempting the two-dot diff. Greenfield repos have a branch
        # ref but no commits, in which case `git diff baseRef...HEAD` fails fatally (128).
        $null = & git -C $resolvedProjectRoot rev-parse --verify --quiet HEAD 2>$null
        $headExists = ($LASTEXITCODE -eq 0)
        $global:LASTEXITCODE = 0

        if ($headExists) {
            # Both reads are NUL-separated, through the shared reader, and no path is trimmed (feature 207 round 5,
            # finding-45e3fe48fba68bc6): read as lines, git C-quoted a name with non-ASCII bytes, a tab or a double quote
            # under core.quotePath=true ("docs/na\303\257ve.md"), Test-Path missed that spelling and the file was silently
            # not linted; the trim lost a name's leading space.
            $diffRun = Invoke-SpecrewGitNulRecords -ProjectRoot $resolvedProjectRoot -Arguments @('diff', '--name-only', '-z', '--diff-filter=d', "$baseRef...HEAD", '--', '*.md')
            if ($diffRun.Ok) {
                $usedDiffPath = $true
                foreach ($relPath in @($diffRun.Records)) {
                    if ([string]::IsNullOrEmpty([string]$relPath)) { continue }
                    # Path.Combine and [IO.File], not Join-Path / Test-Path: off Windows those turn a backslash in a name
                    # git gave into '/' and name a different file (feature 207 round 5 sweep).
                    $absPath = [System.IO.Path]::Combine($resolvedProjectRoot, [string]$relPath)
                    if ([System.IO.File]::Exists($absPath) -and $seenMarkdownFiles.Add($absPath)) {
                        $null = $markdownFiles.Add($absPath)
                    }
                }
            }
        }
    }

    # Fallback: include working-tree changes (modified, added-but-uncommitted, untracked-not-ignored).
    # Activates when base-ref or HEAD is unavailable, OR when the diff path returned zero matches and
    # there might still be uncommitted edits the model just wrote.
    if (-not $usedDiffPath -or $markdownFiles.Count -eq 0) {
        $listRun = Invoke-SpecrewGitNulRecords -ProjectRoot $resolvedProjectRoot -Arguments @('ls-files', '-z', '-m', '-o', '--exclude-standard', '--', '*.md')
        if ($listRun.Ok) {
            foreach ($relPath in @($listRun.Records)) {
                if ([string]::IsNullOrEmpty([string]$relPath)) { continue }
                $absPath = [System.IO.Path]::Combine($resolvedProjectRoot, [string]$relPath)
                if ([System.IO.File]::Exists($absPath)) {
                    # Dedupe against anything already collected, from the diff path or earlier in this list.
                    if ($seenMarkdownFiles.Add($absPath)) {
                        $null = $markdownFiles.Add($absPath)
                    }
                }
            }
        }
    }

    # Closeout-gate false-positive fix (2026-06-03): exclude the .squad/ append-only runtime logs
    # (decisions.md, identity/now.md, …) from the lint gate. Those embed YAML decision-blocks whose
    # `---` separators markdownlint mis-reads as setext heading underlines (MD003) — unfixable false
    # positives that otherwise HALT every boundary-sync / feature closeout. They are append-only
    # runtime logs, not prose docs the gate should enforce; iteration artifacts + repo docs still lint.
    # Feature 207 (CI red on d49caac0b, rework on T010): every machinery root is excluded, not only .squad/. The step
    # linted and repaired Specrew's own untracked .specrew/runtime/pending-verdict-stop.md and halted the tasks sync on
    # its MD041; it passed before only because the tool ran from the caller's folder and read that folder's config. The
    # match is on the WHOLE first path segment, so a product file such as docs/.specrew-notes.md is still linted.
    $machineryRoots = @('.specrew', '.specify', '.squad')
    $filtered = @($markdownFiles.ToArray() | Where-Object {
        $keep = $true
        if ([string]::IsNullOrWhiteSpace($_)) {
            $keep = $false
        }
        elseif ($_.StartsWith($resolvedProjectRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
            # Split on the platform's separators only: off Windows a backslash is part of a name, and the root file
            # '.specrew\x.md' is a product file, not under .specrew (feature 207 round 5 sweep).
            $separators = [char[]]@('/', [System.IO.Path]::DirectorySeparatorChar)
            $relative = $_.Substring($resolvedProjectRoot.Length).TrimStart($separators)
            if (($relative.Split($separators, 2)[0]) -in $machineryRoots) { $keep = $false }
            # Feature 207 E182 (the reviewer session's ruling, 20 Dec): the Squad coordinator file, by its exact path. It is
            # Squad's file with Specrew's managed blocks composed into it, so a lint repair would rewrite both; a downstream
            # boundary sync stopped on an MD046 in it that the repair cannot fix. Exact and case-sensitive: every other
            # agent file, and a file of the same name anywhere else, is still linted.
            $segments = $relative.Split($separators, [System.StringSplitOptions]::RemoveEmptyEntries)
            if ($segments.Count -eq 3 -and $segments[0] -ceq '.github' -and $segments[1] -ceq 'agents' -and $segments[2] -ceq 'squad.agent.md') { $keep = $false }
        }
        $keep
    })
    return @($filtered)
}

function Test-SpecrewMarkdownLintUnavailableOutput {
    # The one rule both passes of the lint step use to decide that the tool is unavailable (feature 207 round 5,
    # finding-1131cf538678c533). Only npm's or the shell's own words count: npm's ENOENT code line, or a shell saying npx,
    # npm, node or markdownlint is not found or not recognized, each at the start of its line. Output that names a
    # Markdown file and line is never this: markdownlint prints the diagnostics it could not repair, each naming its file,
    # so a file named docs/ENOENT.md was read as the tool unavailable by the fix pass's old rule (any of ENOENT, "command
    # not found", "is not recognized" or "cannot find" anywhere), and the step returned with no violation. The tool's own
    # errors (a file it cannot open, a module it cannot find) are not the tool unavailable either: the tool ran.
    param(
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Text
    )

    if ([string]::IsNullOrEmpty($Text)) { return $false }
    if ($Text -match '(?m)^.+\.md:\d+') { return $false }
    $tool = '(?:npx|npm|node|markdownlint(?:-cli)?)'
    if ($Text -match '(?m)^npm (?:ERR!|error) code ENOENT\b') { return $true }
    if ($Text -match ('(?m)^(?:\S+: )?(?:line \d+: )?{0}: command not found' -f $tool)) { return $true }
    if ($Text -match ("(?m)^'{0}' is not recognized as an internal or external command" -f $tool)) { return $true }
    return $false
}

function Invoke-MarkdownLintAutoFix {
    # Proposal 088: runs `markdownlint-cli --fix` against the supplied .md files,
    # detects which were auto-fixed (via `git diff --quiet`), and collects any
    # remaining unfixable violations via a follow-up no-fix pass.
    #
    # Returns:
    #   AutoFixedFiles       array of file paths modified by --fix
    #   UnfixableViolations  array of "file:line: rule" strings
    #   MarkdownLintUnavailable  boolean — true when npx/markdownlint-cli can't launch
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]]$MarkdownFiles,

        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        # Feature 207 T012 (E44, FR-050): run only the check pass; nothing is launched with --fix, no file is written,
        # and UnfixableViolations then holds every finding (fixable or not).
        [switch]$CheckOnly
    )

    #   LaunchFailure        the reason a launch could not start (feature 207 T010, FR-007), or $null
    #   OversizedPaths       paths that alone make one launch longer than the limit; named, not launched
    #   UncheckedBatches     check launches that ran and exited nonzero naming no file and line: {FileCount, ExitCode,
    #                        Tail}. Their files were not checked (feature 207 round 3, finding-f2ddb1d3c354dc5f).
    $result = [pscustomobject]@{
        AutoFixedFiles          = @()
        UnfixableViolations     = @()
        MarkdownLintUnavailable = $false
        LaunchFailure           = $null
        OversizedPaths          = @()
        UncheckedBatches        = @()
    }

    # Every field the step gathers lives here from the start, and every return goes through $complete, which writes them
    # all into the result in one place. Three review rounds found one shape in this function: an early return dropped what
    # earlier batches had established - the repairs (round 2, finding-a7f9180d3f20d020), the unexplained exits (round 3,
    # finding-f2ddb1d3c354dc5f), the violations (round 4, finding-47ea153bdf4733aa). A return that builds its own subset
    # is how each was lost, so no return does.
    $launchable = New-Object System.Collections.Generic.List[string]
    # Keyed ORDINALLY (round 8, finding-904cecaf0412e15b, E156): a PowerShell hashtable compares keys without case, so on a
    # case-sensitive checkout 'docs/Guide.md' and 'docs/guide.md' shared one entry and the one listed last overwrote it: a
    # real repair was missed, or an untouched twin named as repaired. On a case-insensitive file system the two spellings
    # are one file, and each key then holds that one file's hash, so ordinal keys are right there too.
    $hashesBefore = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
    $violations = New-Object System.Collections.Generic.List[string]
    $unchecked = New-Object System.Collections.Generic.List[object]
    $complete = {
        # The files whose content the fix pass changed, by hash: after a fix pass that stopped part-way, the earlier
        # batches' repairs are on disk and the caller must know them. In check-only mode nothing was written, and the
        # list is empty.
        $autoFixed = New-Object System.Collections.Generic.List[string]
        foreach ($file in $launchable) {
            if (-not $hashesBefore.ContainsKey($file) -or -not [System.IO.File]::Exists($file)) { continue }
            if ($hashesBefore[$file] -ne [Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData([System.IO.File]::ReadAllBytes($file)))) { $null = $autoFixed.Add($file) }
        }
        $result.AutoFixedFiles = @($autoFixed.ToArray())
        $result.UnfixableViolations = @($violations.ToArray())
        $result.UncheckedBatches = @($unchecked.ToArray())
        return $result
    }

    if (-not $MarkdownFiles -or $MarkdownFiles.Count -eq 0) {
        return (& $complete)
    }

    $resolvedProjectRoot = Resolve-ProjectPath -Path $ProjectRoot

    if ($null -eq (Get-Command npx -ErrorAction SilentlyContinue)) {
        $result.MarkdownLintUnavailable = $true
        return (& $complete)
    }

    # Feature 207 T010 (E05, FR-006, FR-007): every changed file used to go, as an ABSOLUTE path, onto ONE npx command
    # line per pass; with enough files that line passed Windows' limit and the launch failed with an exception that
    # escaped the sync raw. Now: paths relative to the project root, launched from it, in batches whose command line stays
    # within 8,000 characters; a path that alone would exceed it is named, not launched; a launch that cannot start is
    # returned as LaunchFailure with its reason. The findings are the same: every batch's are collected.
    # An oversized path is set aside BEFORE any file-system call: on Linux, Test-Path throws PathTooLongException on a
    # name component over 255 bytes (measured in WSL on the first form of this fix), so it never reaches the disk.
    # The paths follow '--': markdownlint-cli reads an argument that starts with '-' as an option until it sees one, so a
    # relative path such as '--draft.md' stopped the run with "unknown option" before any file of its batch was checked
    # (measured on markdownlint-cli 0.50.1; feature 207 round 3, finding-f2ddb1d3c354dc5f). The marker is counted in the
    # line length.
    $lineLimit = 8000
    $linePrefix = 'npx --yes markdownlint-cli --fix --'
    $rootPrefix = $resolvedProjectRoot.TrimEnd('\', '/')
    $relativePaths = New-Object System.Collections.Generic.List[string]
    $oversized = New-Object System.Collections.Generic.List[string]
    foreach ($file in $MarkdownFiles) {
        $full = [IO.Path]::GetFullPath([string]$file)
        $path = if ($full.StartsWith($rootPrefix + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase) -or $full.StartsWith($rootPrefix + '/', [StringComparison]::OrdinalIgnoreCase)) {
            # Only the platform's separator becomes '/': off Windows a backslash is part of the name git gave, and
            # markdownlint-cli takes an argument that exists as a file literally (its prepareFileList), so the path is
            # passed as it is, never escaped (feature 207 round 5 sweep).
            [IO.Path]::GetRelativePath($resolvedProjectRoot, $full).Replace([IO.Path]::DirectorySeparatorChar, '/')
        }
        else { $full }
        $argLength = 1 + $path.Length + $(if ($path -match '\s') { 2 } else { 0 })
        if ($linePrefix.Length + $argLength -gt $lineLimit) { $oversized.Add($path) | Out-Null; continue }
        $launchable.Add([string]$file) | Out-Null
        $relativePaths.Add($path) | Out-Null
    }
    $result.OversizedPaths = @($oversized.ToArray())

    # Capture SHA256 hashes BEFORE invoking --fix so we can detect content
    # changes from --fix (regardless of git tracking state).
    foreach ($file in $launchable) {
        # [IO.File], not Test-Path / Get-FileHash: off Windows those turn a backslash in a name into '/' (feature 207 round
        # 5 sweep). The same upper-case hex SHA-256 as Get-FileHash.
        if ([System.IO.File]::Exists($file)) {
            $hashesBefore[$file] = [Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData([System.IO.File]::ReadAllBytes($file)))
        }
    }

    $batches = New-Object System.Collections.Generic.List[object]
    $current = New-Object System.Collections.Generic.List[string]
    $currentLength = $linePrefix.Length
    foreach ($path in $relativePaths) {
        $argLength = 1 + $path.Length + $(if ($path -match '\s') { 2 } else { 0 })
        if ($currentLength + $argLength -gt $lineLimit -and $current.Count -gt 0) {
            $batches.Add($current.ToArray()) | Out-Null
            $current = New-Object System.Collections.Generic.List[string]
            $currentLength = $linePrefix.Length
        }
        $current.Add($path) | Out-Null
        $currentLength += $argLength
    }
    if ($current.Count -gt 0) { $batches.Add($current.ToArray()) | Out-Null }
    if ($batches.Count -eq 0) { return (& $complete) }

    Push-Location -LiteralPath $resolvedProjectRoot
    try {
        # Pass 1: invoke markdownlint-cli --fix, batch by batch (never in check-only mode)
        foreach ($batch in $batches) {
            if ($CheckOnly.IsPresent) { break }
            $fixArgs = @('--yes', 'markdownlint-cli', '--fix', '--') + @($batch)
            try { $fixOutput = & npx @fixArgs 2>&1 }
            catch { $result.LaunchFailure = [string]$_.Exception.Message; return (& $complete) }
            $fixOutputText = ($fixOutput | ForEach-Object { [string]$_ }) -join "`n"
            # The tool unavailable at a fix launch, by the same rule as the check pass: the diagnostics this pass prints
            # for what it could not repair name their files, and a file's name is never read as the tool missing.
            if (Test-SpecrewMarkdownLintUnavailableOutput -Text $fixOutputText) {
                $result.MarkdownLintUnavailable = $true
                return (& $complete)
            }
        }

        # Pass 2: run markdownlint-cli without --fix to detect unfixable violations, batch by batch
        foreach ($batch in $batches) {
            $checkArgs = @('--yes', 'markdownlint-cli', '--') + @($batch)
            $global:LASTEXITCODE = 0
            try { $checkOutput = & npx @checkArgs 2>&1 }
            catch { $result.LaunchFailure = [string]$_.Exception.Message; return (& $complete) }
            $checkExit = $LASTEXITCODE
            $checkText = ($checkOutput | ForEach-Object { [string]$_ }) -join "`n"
            # The tool unavailable at a check launch (npm's ENOENT, a missing command) is the unavailable case, as it is in
            # the fix pass, whatever the exit code: before round 4 it was read as clean (exit 0) or as an unchecked batch
            # (nonzero), and the batches after it were launched anyway. Only npm's or the shell's own words count here, not
            # the tool's: markdownlint reporting a file it cannot open ("ENOENT: no such file") or a config it cannot find
            # ran and failed, and stays an unchecked batch. A line naming a file and line is never read as this. Both
            # passes use the one rule (round 5, finding-1131cf538678c533).
            if (Test-SpecrewMarkdownLintUnavailableOutput -Text $checkText) {
                $result.MarkdownLintUnavailable = $true
                return (& $complete)
            }
            if ($checkExit -ne 0) {
                $batchFindings = 0
                foreach ($line in ($checkText -split "`r?`n")) {
                    # markdownlint-cli prints `file:line error MD001/heading-increment ...` (the `error` column since
                    # 0.3x); the pattern without it matched nothing, so unfixable violations were never detected and
                    # this branch was dead (B4F-087, found building PRED-BETA4-043's unfixable case). Optional column.
                    if ($line -match '^(.+\.md):(\d+)(?::\d+)?\s+(?:error\s+|warning\s+)?(MD\d+/\S+)') {
                        $null = $violations.Add(("{0}:{1}: {2}" -f $matches[1], $matches[2], $matches[3]))
                        $batchFindings++
                    }
                }
                # The tool ran and failed without naming a file and line (an option error, a crash, a bad config): this
                # batch was not checked, and is never read as clean (feature 207 round 3, finding-f2ddb1d3c354dc5f).
                # The tool being unavailable is the separate MarkdownLintUnavailable / LaunchFailure case.
                if ($batchFindings -eq 0) {
                    $tail = @($checkText -split "`r?`n" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Last 3) -join ' / '
                    $null = $unchecked.Add([pscustomobject]@{ FileCount = @($batch).Count; ExitCode = $checkExit; Tail = $tail })
                }
            }
        }
    }
    finally { Pop-Location }

    return (& $complete)
}

function Resolve-SpecrewGitBaseRefCandidate {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [AllowNull()]
        [string]$Candidate
    )

    if ([string]::IsNullOrWhiteSpace($Candidate)) {
        return $null
    }

    $resolvedProjectRoot = Resolve-ProjectPath -Path $ProjectRoot
    $normalizedCandidate = [string]$Candidate
    $normalizedCandidate = $normalizedCandidate.Trim()

    if ($normalizedCandidate -match '^refs/remotes/') {
        $normalizedCandidate = $normalizedCandidate -replace '^refs/remotes/', ''
    }
    elseif ($normalizedCandidate -match '^refs/heads/') {
        $normalizedCandidate = 'origin/{0}' -f ($normalizedCandidate -replace '^refs/heads/', '')
    }
    elseif ($normalizedCandidate -notmatch '^origin/' -and
        $normalizedCandidate -notmatch '^[0-9a-fA-F]{7,40}$' -and
        $normalizedCandidate -notmatch '^HEAD(?:[~^].*)?$') {
        $normalizedCandidate = "origin/$normalizedCandidate"
    }

    # `^{commit}`: a bare 40-hex string passes `rev-parse --verify` whether or not the object exists (found by
    # PRED-BETA4-039's fall-through case); requiring a commit object makes an unfetched or mistyped SHA fall
    # through to the next candidate instead of "resolving" and failing the diff.
    $null = @(& git -C $resolvedProjectRoot rev-parse --verify "$normalizedCandidate^{commit}" 2>$null)
    if ($LASTEXITCODE -ne 0) {
        return $null
    }

    return $normalizedCandidate
}

function Get-SpecrewLocalScopeBaseRef {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    $resolvedProjectRoot = Resolve-ProjectPath -Path $ProjectRoot

    # Guard: only auto-scope when the project root IS a git repo's top-level.
    # If $ProjectRoot is a subdirectory of a different git repo (e.g., a test
    # fixture under .scratch/, or a nested working tree), the surrounding repo's
    # diff doesn't reflect the fixture's iteration state — auto-scoping against
    # it returns zero changed iterations and the validator silently skips work.
    # Refuse to auto-scope in that case; caller falls back to full-repo.
    # The top level through the shared single-value reader (its own process, UTF-8, only the final newline removed;
    # feature 207 round 5 sweep, D): through the native pipe a console whose code page is not UTF-8 decoded a folder
    # named 'café' as 'caf├⌐', Resolve-Path failed, and validation silently widened to the whole repository.
    $gitTopLevelRead = Invoke-SpecrewGitValue -ProjectRoot $resolvedProjectRoot -Arguments @('rev-parse', '--show-toplevel')
    if (-not $gitTopLevelRead.Ok -or [string]::IsNullOrEmpty([string]$gitTopLevelRead.Value)) {
        return $null
    }

    try {
        $gitTopLevelNormalized = (Resolve-Path -LiteralPath ([string]$gitTopLevelRead.Value)).Path
        $projectRootNormalized = (Resolve-Path -LiteralPath $resolvedProjectRoot).Path
    }
    catch {
        return $null
    }

    if (-not [string]::Equals($gitTopLevelNormalized, $projectRootNormalized, [System.StringComparison]::OrdinalIgnoreCase)) {
        return $null
    }

    $candidates = New-Object System.Collections.Generic.List[string]

    # SPECREW_SCOPE_BASE_REF FIRST (B4F-079 / PRED-BETA4-039). GitHub does not let a workflow overwrite its own
    # GITHUB_* variables, so a push job's `env: GITHUB_BASE_REF: ${{ github.event.before }}` is inert: the step
    # log showed the SHA and the step read an empty string, and every push validation scoped to origin/main -
    # full-repo on any branch whose .specrew/config.yml differs from main. A Specrew-owned name carries the base
    # the caller means; GITHUB_BASE_REF stays next for pull requests, where GitHub sets it itself.
    if (-not [string]::IsNullOrWhiteSpace($env:SPECREW_SCOPE_BASE_REF)) {
        $null = $candidates.Add([string]$env:SPECREW_SCOPE_BASE_REF)
    }

    if (-not [string]::IsNullOrWhiteSpace($env:GITHUB_BASE_REF)) {
        $null = $candidates.Add([string]$env:GITHUB_BASE_REF)
    }

    $originHeadRefs = @(
        & git -C $resolvedProjectRoot symbolic-ref refs/remotes/origin/HEAD 2>$null |
            ForEach-Object { [string]$_ } |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    )
    foreach ($originHeadRef in $originHeadRefs) {
        $null = $candidates.Add($originHeadRef)
    }

    $originFallbackRefs = @(
        & git -C $resolvedProjectRoot for-each-ref --format='%(refname:short)' refs/remotes/origin/main refs/remotes/origin/master 2>$null |
            ForEach-Object { [string]$_ } |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    )
    foreach ($originFallbackRef in $originFallbackRefs) {
        $null = $candidates.Add($originFallbackRef)
    }

    foreach ($candidate in @($candidates | Select-Object -Unique)) {
        $resolvedCandidate = Resolve-SpecrewGitBaseRefCandidate -ProjectRoot $resolvedProjectRoot -Candidate $candidate
        if (-not [string]::IsNullOrWhiteSpace($resolvedCandidate)) {
            return $resolvedCandidate
        }
    }

    return $null
}

function Get-ChangedIterations {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [AllowNull()]
        [string]$BaseBranch
    )

    $resolvedProjectRoot = Resolve-ProjectPath -Path $ProjectRoot
    $explicitBaseRequested = -not [string]::IsNullOrWhiteSpace($BaseBranch)
    $resolvedBaseRef = if ($explicitBaseRequested) {
        Resolve-SpecrewGitBaseRefCandidate -ProjectRoot $resolvedProjectRoot -Candidate $BaseBranch
    }
    else {
        Get-SpecrewLocalScopeBaseRef -ProjectRoot $resolvedProjectRoot
    }

    if ([string]::IsNullOrWhiteSpace($resolvedBaseRef)) {
        return [pscustomobject]@{
            UseScopedTargets = $false
            BaseRef          = $null
            IterationPaths   = @()
            DiffFileCount    = 0
            Reason           = if ($explicitBaseRequested) { 'base-ref-unresolved' } else { 'base-ref-undetectable' }
        }
    }

    # Both reads are NUL-separated, through the shared reader, and no path is trimmed (feature 207 round 5 sweep, group
    # #4): read as lines, a changed iteration under a feature folder git quotes ("specs/207-caf\303\251/...") failed the
    # iteration match below, and that iteration was silently not validated.
    $allDiffRun = Invoke-SpecrewGitNulRecords -ProjectRoot $resolvedProjectRoot -Arguments @('diff', '--name-only', '-z', "$resolvedBaseRef...HEAD", '--')
    $allDiffFiles = @($allDiffRun.Records)
    if (-not $allDiffRun.Ok) {
        return [pscustomobject]@{
            UseScopedTargets = $false
            BaseRef          = $resolvedBaseRef
            IterationPaths   = @()
            DiffFileCount    = 0
            Reason           = 'diff-failed'
        }
    }

    $diffFileCount = $allDiffFiles.Count
    $globalStateArgs = @('diff', '--name-only', '-z', "$resolvedBaseRef...HEAD", '--') + @(Get-ValidatorGlobalStatePathspecs)
    $globalStateRun = Invoke-SpecrewGitNulRecords -ProjectRoot $resolvedProjectRoot -Arguments $globalStateArgs
    $globalStateChanges = @($globalStateRun.Records)
    if (-not $globalStateRun.Ok) {
        return [pscustomobject]@{
            UseScopedTargets = $false
            BaseRef          = $resolvedBaseRef
            IterationPaths   = @()
            DiffFileCount    = $diffFileCount
            Reason           = 'global-state-diff-failed'
        }
    }

    if ($globalStateChanges.Count -gt 0) {
        return [pscustomobject]@{
            UseScopedTargets = $false
            BaseRef          = $resolvedBaseRef
            IterationPaths   = @()
            DiffFileCount    = $diffFileCount
            Reason           = 'global-state-changed'
        }
    }

    $changedIterationFiles = @(
        $allDiffFiles |
            Where-Object { $_ -match '^specs/[^/]+/iterations/' }
    )

    $iterationPaths = New-Object System.Collections.Generic.List[string]
    foreach ($changedFile in $changedIterationFiles) {
        $match = [regex]::Match([string]$changedFile, '^(specs/[^/]+/iterations/[^/]+)(?:/|$)')
        if (-not $match.Success) {
            continue
        }

        # Path.Combine and [IO.Directory], not Join-Path / Test-Path: off Windows those turn a backslash in the feature
        # folder's name into '/', and the iteration was never validated (feature 207 round 5 sweep).
        $iterationPath = [System.IO.Path]::Combine($resolvedProjectRoot, $match.Groups[1].Value)
        if ([System.IO.Directory]::Exists($iterationPath) -and -not $iterationPaths.Contains($iterationPath)) {
            $null = $iterationPaths.Add($iterationPath)
        }
    }

    return [pscustomobject]@{
        UseScopedTargets = $true
        BaseRef          = $resolvedBaseRef
        IterationPaths   = @($iterationPaths | Sort-Object)
        DiffFileCount    = $diffFileCount
        Reason           = 'scoped'
    }
}

function Get-NormalizedKeyword {
    param([AllowNull()][string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return $null
    }

    $normalized = $Value.ToLowerInvariant()
    if ($normalized -match '(planning|executing|reviewing|retro|complete|abandoned)') {
        return $Matches[1]
    }

    if ($normalized -match '(accepted|needs-rework|blocked)') {
        return $Matches[1]
    }

    return $normalized.Trim()
}

function Get-DeclaredCompletedTaskCount {
    param(
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$PlanLines,

        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$StateLines
    )

    $planTasks = @(Get-MarkdownSectionTable -Lines $PlanLines -Heading 'Tasks')
    if ($planTasks.Count -gt 0) {
        return @(
            $planTasks |
                Where-Object {
                    $_.PSObject.Properties['Status'] -and
                    (Normalize-MarkdownCell ([string]$_.Status)).ToLowerInvariant() -eq 'done'
                }
        ).Count
    }

    $stateTasks = @(Get-MarkdownSectionTable -Lines $StateLines -Heading 'Task Status')
    if ($stateTasks.Count -eq 0) {
        $stateTasks = @(Get-MarkdownSectionTable -Lines $StateLines -Heading 'Tasks')
    }

    return @(
        $stateTasks |
            Where-Object {
                if (-not $_.PSObject.Properties['Status']) { return $false }
                $normalizedStatus = Get-NormalizedKeyword ([string]$_.Status)
                $normalizedStatus -in @('done', 'pass')
            }
    ).Count
}

function Test-SpecrewLedgerTextHasIgnorableCharacter {
    # Feature 207 E210 (reopened after round 12's unstored lead; the reviewer session's ruling, 18:1x local, 24 Dec): whether a
    # ledger value holds a character a reader may not see - a Unicode format character (category Cf: soft hyphen, zero-width
    # space and joiners, bidirectional controls, the byte-order mark, tag characters) or another default-ignorable code point
    # (combining grapheme joiner, Hangul fillers, Mongolian free variation selectors, variation selectors). PowerShell's culture
    # comparison skips them, so ('de' + U+00AD + 'fer') -ceq 'defer' is True while the writer's guard sees another word.
    # The human defer writer holds the same pattern (Test-SpecrewDeferLedgerTextHasIgnorableCharacter, HumanAuthorityStore.ps1).
    [OutputType([bool])]
    param([AllowNull()][AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return $false }
    return [regex]::IsMatch($Text, '[\p{Cf}\u034F\u115F\u1160\u17B4\u17B5\u180B-\u180F\u3164\uFE00-\uFE0F\uFFA0\uFFF0-\uFFF8]|\uDB40[\uDC00-\uDFFF]|\uD82F[\uDCA0-\uDCA3]|\uD834[\uDD73-\uDD7A]')
}

function Test-SpecrewLedgerValueEquals {
    # Feature 207 E210 (reopened after round 12): THE comparison of a decisions-ledger field value that an authority decision
    # rests on (Type, Boundary, Affected Iteration, Affected Requirement, Decision ID, the deferred item). Ordinal, so it sees
    # the characters the writer's guard saw; case-insensitive (OrdinalIgnoreCase) unless -CaseSensitive, as the -eq it replaces
    # was. Never -eq, -ceq, -in or -ieq on a ledger value: those compare culture-sensitively and ignore format characters.
    [OutputType([bool])]
    param([AllowNull()][AllowEmptyString()][string]$Value, [AllowNull()][AllowEmptyString()][string]$Expected, [switch]$CaseSensitive)
    $comparison = if ($CaseSensitive) { [StringComparison]::Ordinal } else { [StringComparison]::OrdinalIgnoreCase }
    return [string]::Equals([string]$Value, [string]$Expected, $comparison)
}

function Test-SpecrewLedgerValueIn {
    # Feature 207 E210 (reopened after round 12): whether a ledger field value is one of a set, by Test-SpecrewLedgerValueEquals.
    [OutputType([bool])]
    param([AllowNull()][AllowEmptyString()][string]$Value, [AllowEmptyCollection()][string[]]$Set = @(), [switch]$CaseSensitive)
    foreach ($candidate in @($Set)) {
        if (Test-SpecrewLedgerValueEquals -Value $Value -Expected $candidate -CaseSensitive:$CaseSensitive) { return $true }
    }
    return $false
}

function Add-DecisionsLedgerEntry {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$Title,

        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [Parameter(Mandatory = $true)]
        [string[]]$Lines
    )

    # Feature 207 E187a: no defer entry through the general writer. A canonical defer entry is what the closure rules accept as
    # the human's deferral, so it is written only by Write-SpecrewDeferDecisionEntry (the human authority store), from the
    # human's captured typed line; a caller handing these lines over would be writing an approval in the human's name.
    # Feature 207 E210: every element is one physical line. The ledger reader parses physical lines, so an element (or the
    # title) holding a line break could carry a Type: defer line and its fields past the per-element check below. Free-text
    # values are flattened by their callers (Get-DecisionLedgerSingleLine, Get-DecisionLedgerOptionalValue) before they get here.
    if ($Title -match '[\r\n]') {
        throw 'ledger-line-refused: a decisions ledger title is one line; it holds a line break'
    }
    if (@($Lines | Where-Object { [string]$_ -match '[\r\n]' }).Count -gt 0) {
        throw 'ledger-line-refused: each decisions ledger line is one line; an element holds a line break'
    }
    # Feature 207 E210 (reopened after round 12): no value with a character a reader may not see. 'de' + U+00AD + 'fer' passed
    # the defer guard below and read as 'defer' to every culture-sensitive comparison; the class is refused here, in any field.
    if ((Test-SpecrewLedgerTextHasIgnorableCharacter -Text $Title) -or @($Lines | Where-Object { Test-SpecrewLedgerTextHasIgnorableCharacter -Text ([string]$_) }).Count -gt 0) {
        throw 'ledger-line-refused: a decisions ledger value holds an invisible formatting character (a Unicode format or default-ignorable code point), which reads as a different word to different readers'
    }
    if (@($Lines | Where-Object { [string]$_ -match '^\s*-\s+\*\*Type\*\*:\s*`?defer`?\s*$' }).Count -gt 0) {
        throw 'defer-entry-refused: a defer entry is written only from the human''s typed deferral (Write-SpecrewDeferDecisionEntry), never through Add-DecisionsLedgerEntry'
    }
    $ledgerPath = Get-DecisionsLedgerPath -ProjectRoot $ProjectRoot
    $timestamp = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    $entryBody = @(
        "## $timestamp — $Title"
        ''
    ) + @($Lines | Where-Object { $null -ne $_ }) + @('')
    $entryText = ($entryBody -join [Environment]::NewLine).TrimEnd() + [Environment]::NewLine
    # Feature 207 E210: the rendered block is checked as the reader will see it, whatever field a defer line came from.
    if (@($entryText -split '\r?\n|\r' | Where-Object { $_ -match '^\s*-\s+\*\*Type\*\*:\s*`?defer`?\s*$' }).Count -gt 0) {
        throw 'defer-entry-refused: a defer entry is written only from the human''s typed deferral (Write-SpecrewDeferDecisionEntry), never through Add-DecisionsLedgerEntry'
    }

    Invoke-WithFileLock -Path $ledgerPath -ScriptBlock {
        $existingContent = if (Test-Path -LiteralPath $ledgerPath -PathType Leaf) {
            Get-Content -LiteralPath $ledgerPath -Raw -Encoding UTF8
        }
        else {
            "# Decisions Ledger{0}{0}" -f [Environment]::NewLine
        }

        $updatedContent = $existingContent.TrimEnd()
        if (-not [string]::IsNullOrWhiteSpace($updatedContent)) {
            $updatedContent += [Environment]::NewLine + [Environment]::NewLine
        }

        $updatedContent += $entryText
        Write-Utf8FileAtomic -Path $ledgerPath -Content $updatedContent
    } | Out-Null

    return $ledgerPath
}

function Get-DecisionLedgerSingleLine {
    # Feature 207 E210: a free-text value on one ledger line; line breaks become single spaces.
    param([AllowNull()][string]$Value)

    if ($null -eq $Value) {
        return $Value
    }

    return ($Value -replace '\s*[\r\n]+\s*', ' ')
}

function Get-DecisionLedgerOptionalValue {
    param([AllowNull()][string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return '(none)'
    }

    return (Get-DecisionLedgerSingleLine -Value $Value).Trim()
}

function New-DecisionsLedgerEntryId {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Type
    )

    $prefix = ($Type.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-')
    return ('{0}-{1}' -f $prefix, ([guid]::NewGuid().ToString('N').Substring(0, 12)))
}

function Add-StructuredDecisionsLedgerEntry {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$Title,

        [Parameter(Mandatory = $true)]
        # Feature 207 E187a: no 'defer'. A canonical defer entry is written only by Write-SpecrewDeferDecisionEntry (the human
        # authority store), from the human's captured typed line; no helper writes one in the human's name.
        [ValidateSet('decision', 'escalation', 'routing-evidence', 'clarify-skip', 'review-gap')]
        [string]$Type,

        [string]$DecisionId,
        [string]$AffectedRequirement,
        [string]$AffectedIteration,
        [string]$ApprovingHuman,
        [string]$NextAction = 'none',
        [string]$Rationale,
        [string[]]$DetailLines
    )

    $recordedAt = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    $effectiveDecisionId = if ([string]::IsNullOrWhiteSpace($DecisionId)) {
        New-DecisionsLedgerEntryId -Type $Type
    }
    else {
        $DecisionId.Trim()
    }

    $lines = @(
        "- **Decision ID**: $effectiveDecisionId"
        "- **Type**: $Type"
        "- **Affected Requirement**: $(Get-DecisionLedgerOptionalValue -Value $AffectedRequirement)"
        "- **Affected Iteration**: $(Get-DecisionLedgerOptionalValue -Value $AffectedIteration)"
        "- **Approving Human**: $(Get-DecisionLedgerOptionalValue -Value $ApprovingHuman)"
        "- **Recorded At**: $recordedAt"
        "- **Next Action**: $(Get-DecisionLedgerOptionalValue -Value $NextAction)"
        "- **Rationale**: $(Get-DecisionLedgerOptionalValue -Value $Rationale)"
    )

    if ($null -ne $DetailLines -and $DetailLines.Count -gt 0) {
        $lines += @('') + @($DetailLines | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    }

    return Add-DecisionsLedgerEntry -ProjectRoot $ProjectRoot -Title $Title -Lines $lines
}

function Get-DecisionsLedgerEntries {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    $ledgerPath = Get-DecisionsLedgerPath -ProjectRoot $ProjectRoot
    if (-not (Test-Path -LiteralPath $ledgerPath -PathType Leaf)) {
        return @()
    }

    $lines = @(Get-Content -LiteralPath $ledgerPath -Encoding UTF8)
    $entries = New-Object System.Collections.Generic.List[object]
    $entryRegex = '^(?:##|###)\s+(\d{4}-\d{2}-\d{2}(?:T\d{2}:\d{2}:\d{2}Z)?)\s*[—:-]\s*(.+?)\s*$'

    $currentTimestamp = $null
    $currentTitle = $null
    $currentLines = New-Object System.Collections.Generic.List[string]

    foreach ($line in $lines) {
        $entryMatch = [regex]::Match($line, $entryRegex)
        if ($entryMatch.Success) {
            if ($null -ne $currentTimestamp) {
                $entries.Add((New-DecisionsLedgerParsedEntry -Timestamp $currentTimestamp -Title $currentTitle -EntryLines $currentLines)) | Out-Null
            }

            $currentTimestamp = $entryMatch.Groups[1].Value.Trim()
            $currentTitle = $entryMatch.Groups[2].Value.Trim()
            $currentLines = New-Object System.Collections.Generic.List[string]
            continue
        }

        if ($null -ne $currentTimestamp) {
            $currentLines.Add($line) | Out-Null
        }
    }

    if ($null -ne $currentTimestamp) {
        $entries.Add((New-DecisionsLedgerParsedEntry -Timestamp $currentTimestamp -Title $currentTitle -EntryLines $currentLines)) | Out-Null
    }

    return $entries.ToArray()
}

function New-DecisionsLedgerParsedEntry {
    param(
        [string]$Timestamp,
        [string]$Title,
        [System.Collections.Generic.List[string]]$EntryLines
    )

    $rawText = $EntryLines -join "`n"
    $authorizationTextLines = New-Object System.Collections.Generic.List[string]
    $captureAuthorizationText = $false
    foreach ($line in $EntryLines) {
        if (-not $captureAuthorizationText) {
            if ($line -match '^\s*-\s+\*\*Authorization Text\*\*:\s*$') {
                $captureAuthorizationText = $true
            }
            continue
        }

        if ($line -match '^\s*-\s+\*\*[^*]+\*\*:' -or $line -match '^##\s+') {
            break
        }

        if ($line.TrimStart().StartsWith('>')) {
            $authorizationTextLines.Add($line.Trim()) | Out-Null
            continue
        }

        if ([string]::IsNullOrWhiteSpace($line) -and $authorizationTextLines.Count -gt 0) {
            $authorizationTextLines.Add('') | Out-Null
            continue
        }

        break
    }

    $authorizationText = if ($authorizationTextLines.Count -gt 0) { ($authorizationTextLines -join "`n").Trim() } elseif (($rawText -match '(?ms)^-[ \t]+\*\*Authorization Text\*\*:\s*(?<text>.+)$')) { $Matches['text'].Trim() } else { $null }
    return [pscustomobject]@{
        Timestamp           = $Timestamp
        Title               = $Title
        DecisionId          = if (($rawText -match '(?m)^-[ \t]+\*\*Decision ID\*\*:[ \t]*(.+?)[ \t]*$')) { $Matches[1].Trim() } else { $null }
        Type                = if (($rawText -match '(?m)^-[ \t]+\*\*Type\*\*:[ \t]*(.+?)[ \t]*$')) { $Matches[1].Trim() } else { $null }
        Boundary            = if (($rawText -match '(?m)^-[ \t]+\*\*Boundary\*\*:[ \t]*(.+?)[ \t]*$')) { $Matches[1].Trim() } else { $null }
        AffectedRequirement = if (($rawText -match '(?m)^-[ \t]+\*\*Affected Requirement\*\*:[ \t]*(.+?)[ \t]*$')) { $Matches[1].Trim() } else { $null }
        AffectedIteration   = if (($rawText -match '(?m)^-[ \t]+\*\*Affected Iteration\*\*:[ \t]*(.+?)[ \t]*$')) { $Matches[1].Trim() } else { $null }
        ApprovingHuman      = if (($rawText -match '(?m)^-[ \t]+\*\*Approving Human\*\*:[ \t]*(.+?)[ \t]*$')) { $Matches[1].Trim() } else { $null }
        RecordedAt          = if (($rawText -match '(?m)^-[ \t]+\*\*Recorded At\*\*:[ \t]*(.+?)[ \t]*$')) { $Matches[1].Trim() } else { $Timestamp }
        CommitReference     = if (($rawText -match '(?m)^-[ \t]+\*\*Commit Reference\*\*:[ \t]*(.+?)[ \t]*$')) { $Matches[1].Trim() } else { $null }
        AuthorizationText   = $authorizationText
        NextAction          = if (($rawText -match '(?m)^-[ \t]+\*\*Next Action\*\*:[ \t]*(.+?)[ \t]*$')) { $Matches[1].Trim() } else { $null }
        RawLines            = $EntryLines.ToArray()
        RawText             = $rawText
        RoutingStatus       = if (($rawText -match 'status=(honored|fell-back)')) { $Matches[1] } else { $null }
        FallbackReason      = if (($rawText -match 'fallback=([^\r\n]+)')) { $Matches[1].Trim() } else { $null }
    }
}

function Get-InteractionModelBoundaryCatalog {
    return @(
        [pscustomobject]@{ Name = 'planning'; StopLabel = 'planning'; SubjectPatterns = @('^Feature \d+.* iteration \d+ planning boundary(?:\s|$)') },
        [pscustomobject]@{ Name = 'hardening-gate-and-implementation-auth'; StopLabel = 'hardening-gate-and-implementation-auth'; SubjectPatterns = @('^Feature \d+.* iteration \d+: record hardening-gate sign-off and implementation authorization(?:\s|$)') },
        [pscustomobject]@{ Name = 'implementation'; StopLabel = 'implementation'; SubjectPatterns = @('^Feature \d+.* iteration \d+: implement(?:\s|$)', '^Feature \d+.* iteration \d+: bounded(?:\s|$)', '^Feature \d+.* iteration \d+: implementation(?:\s|$)') },
        [pscustomobject]@{ Name = 'review-boundary'; StopLabel = 'review-boundary'; SubjectPatterns = @('^Feature \d+.* iteration \d+ review boundary(?:\s|$)') },
        [pscustomobject]@{ Name = 'review-verdict-signoff'; StopLabel = 'review-verdict-signoff'; SubjectPatterns = @('^Feature \d+.* iteration \d+ review-verdict-signoff boundary(?:\s|$)') },
        [pscustomobject]@{ Name = 'retro-boundary'; StopLabel = 'retro-boundary'; SubjectPatterns = @('^Feature \d+.* iteration \d+ retrospective boundary(?:\s|$)') },
        [pscustomobject]@{ Name = 'iteration-closeout'; StopLabel = 'iteration-closeout'; SubjectPatterns = @('^Feature \d+.* iteration \d+ closeout boundary(?:\s|$)') },
        [pscustomobject]@{ Name = 'feature-closeout'; StopLabel = 'feature-closeout'; SubjectPatterns = @('^Feature \d+.*: feature-closeout boundary(?:\s|$)') }
    )
}

function Normalize-InteractionModelBoundaryName {
    param([AllowNull()][string]$Boundary)

    if ([string]::IsNullOrWhiteSpace($Boundary)) {
        return $null
    }

    $normalized = $Boundary.Trim().ToLowerInvariant() -replace '[^a-z0-9]+', '-'
    switch -Regex ($normalized) {
        '^planning$' { return 'planning' }
        '^hardening-gate(?:-and-implementation-auth)?$' { return 'hardening-gate-and-implementation-auth' }
        '^hardening-gate-sign-?off$' { return 'hardening-gate-signoff' }
        '^hardening-gate-signoff$' { return 'hardening-gate-signoff' }
        '^implementation(?:-authorization)?$' { return 'implementation' }
        '^review$' { return 'review-boundary' }
        '^review-boundary$' { return 'review-boundary' }
        '^review-verdict-signoff$' { return 'review-verdict-signoff' }
        '^retro(?:spective)?(?:-boundary)?$' { return 'retro-boundary' }
        '^iteration-closeout$' { return 'iteration-closeout' }
        '^feature-closeout$' { return 'feature-closeout' }
        default { return $normalized.Trim('-') }
    }
}

function Get-InteractionModelSectionMap {
    param([AllowEmptyString()][string]$Text)

    $sectionMap = [ordered]@{}
    if ([string]::IsNullOrWhiteSpace($Text)) {
        return $sectionMap
    }

    $lines = $Text -replace "`r`n", "`n" -split "`n"
    $currentHeading = $null
    $currentLines = New-Object System.Collections.Generic.List[string]
    $headingPattern = '^(?:#{1,6}\s*)?(?:\*\*)?(What I just did|Why I stopped|What needs your review|What happens next|Discussion prompts|What I need from you)(?:\*\*)?\s*$'
    $canonicalHeadings = @{
        'what i just did'        = 'What I just did'
        'why i stopped'          = 'Why I stopped'
        'what needs your review' = 'What needs your review'
        'what happens next'      = 'What happens next'
        'discussion prompts'     = 'Discussion prompts'
        'what i need from you'   = 'What I need from you'
    }

    foreach ($line in $lines) {
        $trimmed = $line.Trim()
        if ($trimmed -match $headingPattern) {
            if ($null -ne $currentHeading) {
                $sectionMap[$currentHeading] = ($currentLines -join "`n").Trim()
                $currentLines.Clear()
            }

            $currentHeading = $canonicalHeadings[$Matches[1].ToLowerInvariant()]
            continue
        }

        if ($null -ne $currentHeading) {
            $null = $currentLines.Add($line)
        }
    }

    if ($null -ne $currentHeading) {
        $sectionMap[$currentHeading] = ($currentLines -join "`n").Trim()
    }

    return $sectionMap
}

function Get-InteractionModelSections {
    param([AllowEmptyString()][string]$Text)

    $sectionMap = Get-InteractionModelSectionMap -Text $Text
    if ($sectionMap.Count -eq 0) {
        return @($(if ([string]::IsNullOrWhiteSpace($Text)) { '' } else { $Text.Trim() }))
    }

    return @($sectionMap.GetEnumerator() | ForEach-Object { [string]$_.Value })
}

function Get-InteractionModelBoundaryCommitMatch {
    param([AllowNull()][string]$Subject)

    if ([string]::IsNullOrWhiteSpace($Subject)) {
        return $null
    }

    foreach ($boundary in Get-InteractionModelBoundaryCatalog) {
        foreach ($pattern in $boundary.SubjectPatterns) {
            if ($Subject -match $pattern) {
                $featureNumber = if ($Subject -match 'Feature\s+(?<feature>\d+)') { [int]$Matches['feature'] } else { $null }
                $iterationNumber = if ($Subject -match 'iteration\s+(?<iteration>\d+)') { [int]$Matches['iteration'] } else { $null }
                return [pscustomobject]@{
                    Boundary      = $boundary.Name
                    StopLabel     = $boundary.StopLabel
                    FeatureNumber = $featureNumber
                    IterationNumber = $iterationNumber
                    Subject       = $Subject.Trim()
                }
            }
        }
    }

    return $null
}

function Get-InteractionModelSettings {
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    $settings = [ordered]@{
        BarePathBoundaryHandoffSeverity = 'soft-warning'
        ExemptionExtensions = @()
        ConfigIssues = @()
    }

    $configPath = Join-Path $ProjectRoot '.specrew\config.yml'
    if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
        return [pscustomobject]$settings
    }

    $lines = @(Get-MarkdownContent -Path $configPath)
    $inInteractionModel = $false
    $inExemptions = $false
    $currentEntry = $null
    $extensions = New-Object System.Collections.Generic.List[object]

    foreach ($line in $lines) {
        if ($line -match '^\S') {
            if ($line -match '^interaction_model:\s*$') {
                $inInteractionModel = $true
                $inExemptions = $false
                continue
            }

            if ($inInteractionModel) {
                break
            }
        }

        if (-not $inInteractionModel) {
            continue
        }

        if ($line -match '^\s{2}bare_path_boundary_handoff_severity:\s*(?<value>\S.*?)\s*$') {
            $severity = $Matches['value'].Trim(" `t`r`n'`"")
            if ($severity -in @('soft-warning', 'validation-fail')) {
                $settings.BarePathBoundaryHandoffSeverity = $severity
            }
            else {
                $settings.ConfigIssues += "interaction_model bare_path_boundary_handoff_severity '$severity' is invalid; expected soft-warning or validation-fail."
            }
            continue
        }

        if ($line -match '^\s{2}exemption_extensions:\s*$') {
            $inExemptions = $true
            continue
        }

        if (-not $inExemptions) {
            continue
        }

        if ($line -match '^\s{4}-\s*id:\s*(?<value>\S.*?)\s*$') {
            if ($null -ne $currentEntry) {
                $extensions.Add([pscustomobject]$currentEntry) | Out-Null
            }

            $currentEntry = [ordered]@{
                Id = $Matches['value'].Trim(" `t`r`n'`"")
                Pattern = $null
                Approver = $null
                Rationale = $null
            }
            continue
        }

        if ($null -eq $currentEntry) {
            continue
        }

        if ($line -match '^\s{6}pattern:\s*(?<value>\S.*?)\s*$') {
            $currentEntry.Pattern = $Matches['value'].Trim(" `t`r`n'`"")
            continue
        }

        if ($line -match '^\s{6}approver:\s*(?<value>\S.*?)\s*$') {
            $currentEntry.Approver = $Matches['value'].Trim(" `t`r`n'`"")
            continue
        }

        if ($line -match '^\s{6}rationale:\s*(?<value>\S.*?)\s*$') {
            $currentEntry.Rationale = $Matches['value'].Trim(" `t`r`n'`"")
            continue
        }
    }

    if ($null -ne $currentEntry) {
        $extensions.Add([pscustomobject]$currentEntry) | Out-Null
    }

    foreach ($entry in $extensions) {
        if ([string]::IsNullOrWhiteSpace($entry.Pattern) -or [string]::IsNullOrWhiteSpace($entry.Approver) -or [string]::IsNullOrWhiteSpace($entry.Rationale)) {
            $settings.ConfigIssues += "interaction_model exemption extension '$($entry.Id)' must include pattern, approver, and rationale."
            continue
        }

        $settings.ExemptionExtensions += $entry
    }

    return [pscustomobject]$settings
}

function New-InteractionModelAuthorizationDecisionId {
    param(
        [Parameter(Mandatory = $true)][int]$FeatureNumber,
        [Parameter(Mandatory = $true)][int]$IterationNumber,
        [Parameter(Mandatory = $true)][string]$Boundary
    )

    $normalizedBoundary = (Normalize-InteractionModelBoundaryName -Boundary $Boundary) -replace '[^a-z0-9-]+', '-'
    return ('authorization-feature-{0:d3}-iter-{1:d3}-{2}' -f $FeatureNumber, $IterationNumber, $normalizedBoundary)
}

function Add-InteractionModelAuthorizationEntry {
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][int]$FeatureNumber,
        [Parameter(Mandatory = $true)][int]$IterationNumber,
        [Parameter(Mandatory = $true)][string]$Boundary,
        [Parameter(Mandatory = $true)][ValidateSet('authorization', 'sign-off')][string]$Type,
        [Parameter(Mandatory = $true)][string]$ApprovingHuman,
        [Parameter(Mandatory = $true)][string]$AuthorizationText,
        [string]$CommitReference = 'pending',
        [string]$RecordedAt,
        [string]$DecisionId
    )

    $normalizedBoundary = Normalize-InteractionModelBoundaryName -Boundary $Boundary
    $effectiveDecisionId = if ([string]::IsNullOrWhiteSpace($DecisionId)) {
        New-InteractionModelAuthorizationDecisionId -FeatureNumber $FeatureNumber -IterationNumber $IterationNumber -Boundary $normalizedBoundary
    }
    else {
        $DecisionId.Trim()
    }

    $effectiveRecordedAt = if ([string]::IsNullOrWhiteSpace($RecordedAt)) {
        (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    }
    else {
        $RecordedAt.Trim()
    }

    $lines = @(
        "- **Decision ID**: $effectiveDecisionId"
        "- **Type**: $Type"
        "- **Boundary**: $normalizedBoundary"
        "- **Approving Human**: $ApprovingHuman"
        "- **Recorded At**: $effectiveRecordedAt"
        "- **Commit Reference**: $(Get-DecisionLedgerOptionalValue -Value $CommitReference)"
        '- **Authorization Text**:'
    ) + @($AuthorizationText -replace "`r`n", "`n" -split "`n" | ForEach-Object { "  > $_" })

    return Add-DecisionsLedgerEntry -ProjectRoot $ProjectRoot -Title "Authorization: $normalizedBoundary" -Lines $lines
}

function Get-InteractionModelAuthorizationEntries {
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [int]$FeatureNumber,
        [int]$IterationNumber
    )

    return @(
        Get-DecisionsLedgerEntries -ProjectRoot $ProjectRoot |
            Where-Object {
                (Test-SpecrewLedgerValueIn -Value $_.Type -Set @('authorization', 'sign-off')) -and
                (-not $PSBoundParameters.ContainsKey('FeatureNumber') -or [string]$_.DecisionId -match ("authorization-feature-{0:d3}\b" -f $FeatureNumber)) -and
                (-not $PSBoundParameters.ContainsKey('IterationNumber') -or [string]$_.DecisionId -match ("iter-{0:d3}\b" -f $IterationNumber))
            }
    )
}

function ConvertTo-InteractionModelUtcSeconds {
    param([Parameter(Mandatory = $true)][string]$Timestamp)

    if ([string]::IsNullOrWhiteSpace($Timestamp)) {
        throw 'Timestamp cannot be blank.'
    }

    try {
        $parsed = [datetimeoffset]::Parse(
            $Timestamp.Trim(),
            [System.Globalization.CultureInfo]::InvariantCulture,
            [System.Globalization.DateTimeStyles]::AssumeUniversal
        )
    }
    catch {
        throw "Timestamp '$Timestamp' is not a valid ISO 8601 value."
    }

    return $parsed.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
}

function Set-InteractionModelAuthorizationMetadata {
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$DecisionId,
        [AllowNull()][string]$CommitReference,
        [AllowNull()][string]$RecordedAt
    )

    if ([string]::IsNullOrWhiteSpace($DecisionId)) {
        throw 'DecisionId cannot be blank.'
    }

    $ledgerPath = Get-DecisionsLedgerPath -ProjectRoot $ProjectRoot
    if (-not (Test-Path -LiteralPath $ledgerPath -PathType Leaf)) {
        throw "Decisions ledger not found at '$ledgerPath'."
    }

    $normalizedDecisionId = $DecisionId.Trim()
    $normalizedCommitReference = if ($PSBoundParameters.ContainsKey('CommitReference')) {
        if ([string]::IsNullOrWhiteSpace($CommitReference)) { 'pending' } else { $CommitReference.Trim() }
    }
    else {
        $null
    }

    $normalizedRecordedAt = if ($PSBoundParameters.ContainsKey('RecordedAt')) {
        ConvertTo-InteractionModelUtcSeconds -Timestamp $RecordedAt
    }
    else {
        $null
    }
    $updateCommitReference = $PSBoundParameters.ContainsKey('CommitReference')
    $updateRecordedAt = $PSBoundParameters.ContainsKey('RecordedAt')

    $updated = $false

    Update-LockedFileContent -Path $ledgerPath -Transform {
        param([string]$Content)

        $lines = @($Content -replace "`r`n", "`n" -split "`n")
        $insideTargetEntry = $false
        $foundDecision = $false
        $commitLineFound = $false
        $recordedAtLineFound = $false

        for ($index = 0; $index -lt $lines.Count; $index++) {
            $line = $lines[$index]

            if ($line -match '^##\s+') {
                if ($insideTargetEntry) {
                    break
                }

                $insideTargetEntry = $false
            }

            if ($line -match '^\s*-\s+\*\*Decision ID\*\*:\s*(.+?)\s*$' -and $Matches[1].Trim() -eq $normalizedDecisionId) {
                $insideTargetEntry = $true
                $foundDecision = $true
                continue
            }

            if (-not $insideTargetEntry) {
                continue
            }

            if ($updateRecordedAt -and $line -match '^\s*-\s+\*\*Recorded At\*\*:\s*.+$') {
                $lines[$index] = "- **Recorded At**: $normalizedRecordedAt"
                $recordedAtLineFound = $true
                $updated = $true
                continue
            }

            if ($updateCommitReference -and $line -match '^\s*-\s+\*\*Commit Reference\*\*:\s*.+$') {
                $lines[$index] = "- **Commit Reference**: $normalizedCommitReference"
                $commitLineFound = $true
                $updated = $true
                continue
            }
        }

        if (-not $foundDecision) {
            throw "Decision entry '$normalizedDecisionId' was not found in '$ledgerPath'."
        }

        if ($updateRecordedAt -and -not $recordedAtLineFound) {
            throw "Decision entry '$normalizedDecisionId' is missing a Recorded At line."
        }

        if ($updateCommitReference -and -not $commitLineFound) {
            throw "Decision entry '$normalizedDecisionId' is missing a Commit Reference line."
        }

        return (($lines -join "`n").TrimEnd() + "`n")
    } | Out-Null

    return [pscustomobject]@{
        DecisionId       = $normalizedDecisionId
        CommitReference  = $normalizedCommitReference
        RecordedAt       = $normalizedRecordedAt
        Updated          = $updated
        DecisionsLedger  = $ledgerPath
    }
}

function Sync-InteractionModelAuthorizationCommitReference {
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$DecisionId,
        [Parameter(Mandatory = $true)][string]$CommitHash,
        [switch]$UseShortHash,
        [ValidateRange(7, 40)][int]$ShortHashLength = 7
    )

    if ([string]::IsNullOrWhiteSpace($CommitHash)) {
        throw 'CommitHash cannot be blank.'
    }

    $normalizedHash = $CommitHash.Trim()
    if ($normalizedHash -notmatch '^[a-fA-F0-9]{7,40}$') {
        throw "CommitHash '$CommitHash' is not a valid git hash."
    }

    $effectiveCommitReference = if ($UseShortHash) {
        if ($ShortHashLength -gt $normalizedHash.Length) {
            throw "ShortHashLength $ShortHashLength exceeds commit hash length $($normalizedHash.Length)."
        }

        $normalizedHash.Substring(0, $ShortHashLength)
    }
    else {
        $normalizedHash
    }

    return Set-InteractionModelAuthorizationMetadata -ProjectRoot $ProjectRoot -DecisionId $DecisionId -CommitReference $effectiveCommitReference
}

function Get-InteractionModelFileUris {
    param([AllowEmptyString()][string]$Text)

    if ([string]::IsNullOrWhiteSpace($Text)) {
        return @()
    }

    return @(
        [regex]::Matches($Text, '(?i)file:///[^\s)`"''<>]+') |
            ForEach-Object { $_.Value.TrimEnd(',', '.', ';', ':') } |
            Select-Object -Unique
    )
}

function Convert-InteractionModelFileUriToWindowsPath {
    param([Parameter(Mandatory = $true)][string]$FileUri)

    try {
        $uri = [System.Uri]::new($FileUri)
    }
    catch {
        throw "File URI '$FileUri' is invalid."
    }

    if (-not $uri.IsAbsoluteUri -or $uri.Scheme -ne 'file') {
        throw "URI '$FileUri' is not an absolute file:/// URI."
    }

    return [System.IO.Path]::GetFullPath($uri.LocalPath)
}

function Invoke-InteractionModelStaleReferenceScan {
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [AllowEmptyString()][string]$Text
    )

    $resolvedProjectRoot = Resolve-ProjectPath -Path $ProjectRoot
    $missingReferences = New-Object System.Collections.Generic.List[string]
    $checkedReferences = New-Object System.Collections.Generic.List[string]

    foreach ($fileUri in @(Get-InteractionModelFileUris -Text $Text)) {
        $checkedReferences.Add($fileUri) | Out-Null
        try {
            $path = Convert-InteractionModelFileUriToWindowsPath -FileUri $fileUri
        }
        catch {
            $missingReferences.Add($fileUri) | Out-Null
            continue
        }

        if (-not $path.StartsWith($resolvedProjectRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
            $missingReferences.Add($fileUri) | Out-Null
            continue
        }

        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
            $missingReferences.Add($fileUri) | Out-Null
        }
    }

    return [pscustomobject]@{
        Status            = if ($missingReferences.Count -gt 0) { 'needs-fix' } else { 'clean' }
        CheckedReferences = $checkedReferences.ToArray()
        MissingReferences = $missingReferences.ToArray()
    }
}

function Get-MarkdownContent {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    return @(Get-Content -LiteralPath $Path -Encoding UTF8)
}

function Get-MarkdownMetadataValue {
    param(
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [Parameter(Mandatory = $true)]
        [string[]]$Lines,
        [Parameter(Mandatory = $true)]
        [string]$Label
    )

    $pattern = '^\*\*' + [regex]::Escape($Label) + '\*\*:\s*(.+?)\s*$'
    foreach ($line in $Lines) {
        if ($line -match $pattern) {
            return $Matches[1].Trim()
        }
    }

    return $null
}

function Get-MarkdownSectionTable {
    param(
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [Parameter(Mandatory = $true)]
        [string[]]$Lines,

        [Parameter(Mandatory = $true)]
        [string]$Heading
    )

    $headingPattern = '^#{2,3}\s+' + [regex]::Escape($Heading) + '\b'
    $startIndex = -1

    for ($index = 0; $index -lt $Lines.Count; $index++) {
        if ($Lines[$index] -match $headingPattern) {
            $startIndex = $index
            break
        }
    }

    if ($startIndex -lt 0) {
        return @()
    }

    $tableLines = New-Object System.Collections.Generic.List[string]
    for ($index = $startIndex + 1; $index -lt $Lines.Count; $index++) {
        $currentLine = $Lines[$index]
        if ($currentLine -match '^#{2,3}\s+') {
            break
        }

        if ($currentLine.Trim().StartsWith('|')) {
            $null = $tableLines.Add($currentLine)
        }
    }

    if ($tableLines.Count -lt 2) {
        return @()
    }

    $headers = ($tableLines[0].Trim('|') -split '\|') | ForEach-Object { $_.Trim() }
    $rows = New-Object System.Collections.Generic.List[object]

    for ($rowIndex = 1; $rowIndex -lt $tableLines.Count; $rowIndex++) {
        $cells = ($tableLines[$rowIndex].Trim('|') -split '\|') | ForEach-Object { $_.Trim() }
        $isSeparator = $true

        foreach ($cell in $cells) {
            if ($cell -notmatch '^:?-{3,}:?$') {
                $isSeparator = $false
                break
            }
        }

        if ($isSeparator) {
            continue
        }

        $row = [ordered]@{}
        for ($cellIndex = 0; $cellIndex -lt $headers.Count; $cellIndex++) {
            $value = if ($cellIndex -lt $cells.Count) { $cells[$cellIndex] } else { '' }
            $row[$headers[$cellIndex]] = $value
        }

        $rows.Add([pscustomobject]$row)
    }

    return $rows.ToArray()
}

function Get-MarkdownSectionLines {
    param(
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [Parameter(Mandatory = $true)]
        [string[]]$Lines,

        [Parameter(Mandatory = $true)]
        [string]$Heading
    )

    $headingPattern = '^#{2,3}\s+' + [regex]::Escape($Heading) + '\b'
    $startIndex = -1

    for ($index = 0; $index -lt $Lines.Count; $index++) {
        if ($Lines[$index] -match $headingPattern) {
            $startIndex = $index
            break
        }
    }

    if ($startIndex -lt 0) {
        return @()
    }

    $sectionLines = New-Object System.Collections.Generic.List[string]
    for ($index = $startIndex + 1; $index -lt $Lines.Count; $index++) {
        $currentLine = $Lines[$index]
        if ($currentLine -match '^#{2,3}\s+') {
            break
        }

        $null = $sectionLines.Add($currentLine)
    }

    return $sectionLines.ToArray()
}

function Normalize-MarkdownCell {
    param([AllowNull()][string]$Value)

    if ($null -eq $Value) {
        return ''
    }

    return $Value.Trim().Trim('`')
}

function Get-ObjectPropertyString {
    param(
        [Parameter(Mandatory = $true)]
        [object]$InputObject,

        [Parameter(Mandatory = $true)]
        [string[]]$PropertyNames
    )

    foreach ($propertyName in $PropertyNames) {
        $property = $InputObject.PSObject.Properties[$propertyName]
        if ($null -ne $property) {
            return [string]$property.Value
        }
    }

    return $null
}

function Test-IsNullish {
    param([AllowNull()][string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return $true
    }

    return $Value.Trim() -match '^(?:—|-|none|null|n/a|\(none\)|blank|tbd|unknown)$'
}

function Find-LineNumberByPattern {
    param(
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,
        [string]$Pattern,
        [switch]$CaseSensitive
    )

    if ($null -eq $Lines -or [string]::IsNullOrWhiteSpace($Pattern)) {
        return $null
    }

    for ($index = 0; $index -lt $Lines.Count; $index++) {
        $isMatch = if ($CaseSensitive) {
            $Lines[$index] -cmatch $Pattern
        }
        else {
            $Lines[$index] -match $Pattern
        }

        if ($isMatch) {
            return ($index + 1)
        }
    }

    return $null
}

function New-StructuredValidationFailureText {
    param(
        [AllowNull()][string]$FilePath,
        [AllowNull()][int]$LineNumber,
        [Parameter(Mandatory = $true)][string]$Category,
        [Parameter(Mandatory = $true)][string]$Message,
        [Parameter(Mandatory = $true)][string]$RemediationHint
    )

    $resolvedFilePath = if ([string]::IsNullOrWhiteSpace($FilePath)) { '(none)' } else { $FilePath.Trim() }
    $resolvedLineNumber = if ($null -eq $LineNumber -or $LineNumber -le 0) { '(none)' } else { [string]$LineNumber }
    return 'file_path={0} | line_number={1} | category={2} | message={3} | remediation_hint={4}' -f $resolvedFilePath, $resolvedLineNumber, $Category.Trim(), $Message.Trim(), $RemediationHint.Trim()
}

function Add-StructuredValidationFailure {
    param(
        [AllowEmptyCollection()]
        [Parameter(Mandatory = $true)]
        [System.Collections.Generic.List[string]]$Errors,

        [AllowNull()][string]$FilePath,
        [AllowNull()][int]$LineNumber,
        [Parameter(Mandatory = $true)][string]$Category,
        [Parameter(Mandatory = $true)][string]$Message,
        [Parameter(Mandatory = $true)][string]$RemediationHint
    )

    $Errors.Add((New-StructuredValidationFailureText -FilePath $FilePath -LineNumber $LineNumber -Category $Category -Message $Message -RemediationHint $RemediationHint)) | Out-Null
}

function Get-FeatureOrdinalFromIterationDirectory {
    param([AllowNull()][string]$IterationDirectory)

    if ([string]::IsNullOrWhiteSpace($IterationDirectory)) {
        return $null
    }

    $normalized = $IterationDirectory -replace '/', '\'
    $match = [regex]::Match($normalized, '[\\/]specs[\\/](?<feature>\d+)-[^\\/]+[\\/]iterations[\\/]')
    if ($match.Success) {
        return [int]$match.Groups['feature'].Value
    }

    return $null
}

function Test-IterationRequiresCanonicalStateSchema {
    param([AllowNull()][string]$IterationDirectory)

    $featureOrdinal = Get-FeatureOrdinalFromIterationDirectory -IterationDirectory $IterationDirectory
    if ($null -eq $featureOrdinal) {
        return $true
    }

    return $featureOrdinal -ge 13
}

function Test-IterationRequiresCanonicalHardeningConcerns {
    param([AllowNull()][string]$IterationDirectory)

    $featureOrdinal = Get-FeatureOrdinalFromIterationDirectory -IterationDirectory $IterationDirectory
    if ($null -eq $featureOrdinal) {
        return $true
    }

    return $featureOrdinal -ge 13
}

function Get-CanonicalIterationStateFields {
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    $contractPath = Join-Path $ProjectRoot 'specs\013-validator-hardening\contracts\iteration-state-schema.md'
    if (Test-Path -LiteralPath $contractPath -PathType Leaf) {
        $rows = @(Get-MarkdownSectionTable -Lines (Get-MarkdownContent -Path $contractPath) -Heading 'Canonical Fields')
        if ($rows.Count -gt 0) {
            return @(
                $rows |
                    ForEach-Object {
                        [pscustomobject]@{
                            FieldName = Normalize-MarkdownCell (Get-ObjectPropertyString -InputObject $_ -PropertyNames @('Field Name'))
                        }
                    } |
                    Where-Object { -not [string]::IsNullOrWhiteSpace($_.FieldName) }
            )
        }
    }

    return @(
        [pscustomobject]@{ FieldName = 'Schema' },
        [pscustomobject]@{ FieldName = 'Last Completed Task' },
        [pscustomobject]@{ FieldName = 'Tasks Remaining' },
        [pscustomobject]@{ FieldName = 'In Progress' },
        [pscustomobject]@{ FieldName = 'Baseline Ref' },
        [pscustomobject]@{ FieldName = 'Updated' },
        [pscustomobject]@{ FieldName = 'Current Phase' },
        [pscustomobject]@{ FieldName = 'Iteration Status' }
    )
}

function Get-CanonicalHardeningConcernDefinitions {
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    $contractPath = Join-Path $ProjectRoot 'specs\013-validator-hardening\contracts\hardening-gate-concerns.md'
    if (Test-Path -LiteralPath $contractPath -PathType Leaf) {
        $rows = @(Get-MarkdownSectionTable -Lines (Get-MarkdownContent -Path $contractPath) -Heading 'Canonical Concerns')
        if ($rows.Count -gt 0) {
            return @(
                $rows |
                    ForEach-Object {
                        $positionText = Normalize-MarkdownCell (Get-ObjectPropertyString -InputObject $_ -PropertyNames @('Position'))
                        $position = $null
                        if ($positionText -match '^\d+$') {
                            $position = [int]$positionText
                        }

                        [pscustomobject]@{
                            Position  = $position
                            ConcernId = Normalize-MarkdownCell (Get-ObjectPropertyString -InputObject $_ -PropertyNames @('Concern ID'))
                        }
                    } |
                    Where-Object { $null -ne $_.Position -and -not [string]::IsNullOrWhiteSpace($_.ConcernId) } |
                    Sort-Object Position
            )
        }
    }

    return @(
        [pscustomobject]@{ Position = 1; ConcernId = 'security-surface' },
        [pscustomobject]@{ Position = 2; ConcernId = 'error-handling-expectations' },
        [pscustomobject]@{ Position = 3; ConcernId = 'retry-idempotency-requirements' },
        [pscustomobject]@{ Position = 4; ConcernId = 'test-integrity-targets' },
        [pscustomobject]@{ Position = 5; ConcernId = 'operational-resilience-concerns' }
    )
}

function Normalize-ApprovalEvidenceQuote {
    param([AllowNull()][string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return ''
    }

    $normalized = $Value.Trim()
    $normalized = $normalized -replace '[*_]', ''
    $normalized = $normalized -replace '\s+', ' '
    return $normalized.Trim(" `t`r`n'`"")
}

function Test-BlanketAuthorizationScopeDeclared {
    param(
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines
    )

    foreach ($line in @($Lines)) {
        if ([string]::IsNullOrWhiteSpace($line)) {
            continue
        }

        $normalized = $line.ToLowerInvariant()
        if ($normalized.Contains('blanket') -and $normalized.Contains('multi-iteration authorization')) {
            return $true
        }
    }

    return $false
}

function Test-SpecrewHandoffBlockPresent {
    param(
        [AllowEmptyString()]
        [AllowNull()]
        [string]$CommitMessage = '',

        [AllowNull()]
        [object]$SessionMetadata = $null
    )

    $candidateTexts = New-Object System.Collections.Generic.List[string]
    if (-not [string]::IsNullOrWhiteSpace($CommitMessage)) {
        $candidateTexts.Add([string]$CommitMessage) | Out-Null
    }

    if ($null -ne $SessionMetadata) {
        foreach ($propertyName in @('response_text', 'ResponseText', 'handoff_text', 'HandoffText', 'text', 'Text')) {
            $property = $SessionMetadata.PSObject.Properties[$propertyName]
            if ($null -ne $property -and -not [string]::IsNullOrWhiteSpace([string]$property.Value)) {
                $candidateTexts.Add([string]$property.Value) | Out-Null
            }
        }
    }

    foreach ($candidateText in $candidateTexts) {
        if ($candidateText -match '(?ms)===\s*SPECREW HANDOFF\s*===.+?===\s*END SPECREW HANDOFF\s*===') {
            return $true
        }
        # Pre-tag slice #2 (testbeta3): the Rule 46 six-section packet (and the 46A five-section
        # variant) IS the primary stop contract — on packet hosts the legacy block above is
        # explicitly forbidden as a duplicate, so demanding it produced a WARN at every healthy
        # boundary stop. Three anchored headings in order keep the recognizer from going vacuous
        # on ordinary prose.
        if ($candidateText -match '(?ms)^##\s+What I Just Did\b.+^##\s+Why I Stopped\b.+^##\s+What I Need From You\b') {
            return $true
        }
    }

    return $false
}

function Add-SpecrewHandoffEvidence {
    <#
    .SYNOPSIS
    Pillar 1 live producer (Proposal 120 / FR-018): append a boundary_event to
    .specrew/handoff-evidence.json recording whether a === SPECREW HANDOFF === block accompanied a
    boundary/lifecycle stop, so Test-HandoffEvidenceGovernance detects missing handoffs in REAL runs
    rather than only against the synthesized F-047 fixture.

    .DESCRIPTION
    The coordinator passes its emitted handoff block via -HandoffText at boundary-sync time. An event
    whose response_text lacks the sentinel surfaces a missing-handoff WARN. Idempotent per
    (commit, boundary): re-syncing the same crossing replaces that event rather than duplicating, so a
    later handoff-bearing sync supersedes an earlier empty one (and vice versa) — no stale false-pass.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$Boundary,
        [AllowNull()][string]$Commit,
        [AllowNull()][string]$HandoffText,
        [AllowNull()][string]$RecordedAt
    )

    $resolvedRoot = Resolve-ProjectPath -Path $ProjectRoot
    $specrewDir = Join-Path $resolvedRoot '.specrew'
    if (-not (Test-Path -LiteralPath $specrewDir -PathType Container)) {
        $null = New-Item -ItemType Directory -Path $specrewDir -Force
    }
    $evidencePath = Join-Path $specrewDir 'handoff-evidence.json'

    $events = New-Object System.Collections.Generic.List[object]
    if (Test-Path -LiteralPath $evidencePath -PathType Leaf) {
        try {
            $parsed = Get-Content -LiteralPath $evidencePath -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 12
            $existing = if ($parsed -is [array]) { $parsed }
            elseif ($null -ne $parsed -and $null -ne $parsed.PSObject.Properties['boundary_events']) { $parsed.boundary_events }
            else { @() }
            foreach ($e in @($existing)) { if ($null -ne $e) { $events.Add($e) | Out-Null } }
        }
        catch {
            # Corrupt evidence file: start fresh (the detector warns separately on unreadable input).
        }
    }

    $commitValue = if ([string]::IsNullOrWhiteSpace($Commit)) { '' } else { $Commit.Trim() }
    $recordedValue = if ([string]::IsNullOrWhiteSpace($RecordedAt)) { (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') } else { $RecordedAt.Trim() }
    $textValue = if ($null -eq $HandoffText) { '' } else { [string]$HandoffText }
    $hasBlock = Test-SpecrewHandoffBlockPresent -CommitMessage $textValue

    $filtered = New-Object System.Collections.Generic.List[object]
    foreach ($e in $events) {
        $ec = ''; $eb = ''
        $pc = $e.PSObject.Properties['commit']; if ($pc) { $ec = [string]$pc.Value }
        $pb = $e.PSObject.Properties['boundary']; if ($pb) { $eb = [string]$pb.Value }
        if ($ec -eq $commitValue -and $eb -eq $Boundary) { continue }
        $filtered.Add($e) | Out-Null
    }
    $filtered.Add([pscustomobject][ordered]@{
            commit          = $commitValue
            boundary        = $Boundary
            response_text   = $textValue
            handoff_present = $hasBlock
            recorded_at     = $recordedValue
        }) | Out-Null

    $payload = [ordered]@{ schema = 'v1'; boundary_events = @($filtered.ToArray()) }
    $payload | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $evidencePath -Encoding UTF8
}

function Test-SpecrewRelativeFileListedAsSpelled {
    # True when the '/'-separated relative path names a file whose every segment is listed in its parent folder with exactly
    # this spelling. Test-Path folds case on a case-insensitive volume, so it also finds a file under a spelling git does not
    # hold (review round 7 sweep, C1). '.' and '..' segments are followed as they are.
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [Parameter(Mandatory = $true)][string]$RelativePath
    )
    try {
        $current = $Root
        $segments = @($RelativePath -split '/' | Where-Object { $_ -ne '' })
        if ($segments.Count -eq 0) { return $false }
        foreach ($segment in $segments) {
            if ($segment -ceq '.' -or $segment -ceq '..') { $current = [System.IO.Path]::Combine($current, $segment); continue }
            if (-not [System.IO.Directory]::Exists($current)) { return $false }
            $listed = $false
            foreach ($entry in [System.IO.Directory]::EnumerateFileSystemEntries($current)) {
                if ([System.IO.Path]::GetFileName($entry) -ceq $segment) { $listed = $true; break }
            }
            if (-not $listed) { return $false }
            $current = [System.IO.Path]::Combine($current, $segment)
        }
        return [System.IO.File]::Exists($current)
    }
    catch { return $false }
}

function Test-ReviewCitedFilesInTree {
    <#
    .SYNOPSIS
    Pillar 5 (Proposal 120 / FR-022): verify production files cited as delivered evidence in a
    review.md actually exist in the cited "Tree Under Review" commit.

    .DESCRIPTION
    Parses `**Tree Under Review**: <hash>` and the file paths cited in the review prose, then runs
    `git ls-tree -r <hash>` (read-only) to confirm presence. The dangerous Shape-5 case (PlanningPoC
    iter-004) is a production file cited as delivered that is present in the WORKING TREE but absent
    from the cited commit — i.e., accepted against working-tree-only state that can vanish via
    `git reset`/`clean`/fresh clone. That precise shape is returned as MissingProduction (FAIL-worthy);
    keying on working-tree presence avoids false hard-fails on paths merely mentioned in prose.

    Returns a [pscustomobject]:
      TreeHash          : parsed commit hash, or $null when review.md cites none
      TreeResolved      : $true when `git ls-tree` resolved the hash
      CheckedCount      : number of distinct cited code/config/doc paths examined
      MissingProduction : production files cited + absent from the tree + present in the working tree (FAIL)
      MissingTest       : test files cited + absent from the tree (WARN, AC10)
      UnresolvedCited   : cited production files absent from BOTH the tree and the working tree (WARN)
    #>
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][AllowNull()][AllowEmptyString()][string[]]$ReviewLines,
        [Parameter(Mandatory = $true)][string]$ProjectRoot
    )

    $result = [pscustomobject]@{
        TreeHash          = $null
        TreeResolved      = $false
        CheckedCount      = 0
        MissingProduction = @()
        MissingTest       = @()
        UnresolvedCited   = @()
    }

    $reviewText = (@($ReviewLines) -join "`n")
    if ([string]::IsNullOrWhiteSpace($reviewText)) { return $result }

    $treeMatch = [regex]::Match($reviewText, '(?im)^\s*\*\*Tree Under Review\*\*\s*:\s*`?([0-9a-fA-F]{7,40})`?')
    if (-not $treeMatch.Success) { return $result }
    $treeHash = $treeMatch.Groups[1].Value
    $result.TreeHash = $treeHash

    $tracked = @()
    try {
        # NUL-separated, through the shared reader, and no path is trimmed or rewritten (feature 207 round 5 sweep, group
        # #5): read as lines, a cited non-ASCII file in the tree was not found in the quoted listing, and because it was
        # on disk it was reported MissingProduction.
        $lsTreeRun = Invoke-SpecrewGitNulRecords -ProjectRoot $ProjectRoot -Arguments @('ls-tree', '-r', '-z', '--name-only', $treeHash)
        if ($lsTreeRun.Ok) {
            $tracked = @($lsTreeRun.Records)
            $result.TreeResolved = $true
        }
    }
    catch {
        # git unavailable or bad hash: leave TreeResolved = $false; caller decides severity.
    }
    if (-not $result.TreeResolved) { return $result }

    # Ordinal sets (review round 7 sweep, C1): a git tree is exact about case, and a PowerShell hashtable is not. Two
    # citations differing only in case folded into one check, and a cited 'src/foo.ps1' read as found because the tree held
    # 'src/Foo.ps1', so on a case-sensitive checkout a cited file present only in the working tree passed as delivered.
    $trackedSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($t in $tracked) { [void]$trackedSet.Add([string]$t) }

    $citedSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $pathRegex = [regex]'(?<path>(?:[\w.\-]+/)+[\w.\-]+\.(?:cs|tsx|ts|jsx|js|py|rs|go|ps1|psm1|psd1|java|rb|php|sql|md|ya?ml|json))'
    foreach ($m in $pathRegex.Matches($reviewText)) {
        $p = ($m.Groups['path'].Value -replace '\\', '/').Trim()
        $p = $p -replace '^\./', ''
        if ($p) { [void]$citedSet.Add($p) }
    }

    $productionExt = @('.cs', '.tsx', '.ts', '.jsx', '.js', '.py', '.rs', '.go', '.ps1', '.psm1', '.java', '.rb', '.php')
    $missingProd = New-Object System.Collections.Generic.List[string]
    $missingTest = New-Object System.Collections.Generic.List[string]
    $unresolved = New-Object System.Collections.Generic.List[string]

    foreach ($cited in $citedSet) {
        $result.CheckedCount++
        if ($trackedSet.Contains($cited)) { continue }

        $ext = [System.IO.Path]::GetExtension($cited).ToLowerInvariant()
        $isTest = ($cited -match '(?i)(^|/)tests?/') -or ($cited -match '(?i)\.(test|spec|tests)\.')
        # On disk only under this exact spelling: a case-insensitive volume finds the tree's own 'src/Foo.ps1' under a
        # cited 'src/foo.ps1', and that is not a working-tree-only file (review round 7 sweep, C1).
        $onDisk = Test-SpecrewRelativeFileListedAsSpelled -Root $ProjectRoot -RelativePath $cited

        if ($isTest) {
            $missingTest.Add($cited) | Out-Null
        }
        elseif ($productionExt -contains $ext) {
            if ($onDisk) { $missingProd.Add($cited) | Out-Null }
            else { $unresolved.Add($cited) | Out-Null }
        }
        # non-production, non-test (docs/config) absent → ignored (often illustrative references)
    }

    $result.MissingProduction = $missingProd.ToArray()
    $result.MissingTest = $missingTest.ToArray()
    $result.UnresolvedCited = $unresolved.ToArray()
    return $result
}

function Get-ImplementationApprovalEvidenceRecords {
    param(
        [Parameter(Mandatory = $true)]
        [string]$IterationDirectory,

        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    $records = New-Object System.Collections.Generic.List[object]
    $artifacts = @('plan.md', 'state.md')
    $headings = @('Implementation Authorization', 'Implementation Approval')
    $evidenceLabels = @(
        'Recorded Evidence',
        'Implementation Approval Evidence',
        'Implementation Approval',
        'Approval Evidence',
        'Evidence Statement',
        'Recorded Quote',
        'Authorization Quote'
    )

    foreach ($artifactName in $artifacts) {
        $artifactPath = Join-Path $IterationDirectory $artifactName
        if (-not (Test-Path -LiteralPath $artifactPath -PathType Leaf)) {
            continue
        }

        $lines = @(Get-MarkdownContent -Path $artifactPath)
        $relativeArtifactPath = ([System.IO.Path]::GetRelativePath($ProjectRoot, $artifactPath)) -replace '/', '\'

        foreach ($heading in $headings) {
            $sectionLines = @(Get-MarkdownSectionLines -Lines $lines -Heading $heading)
            if ($sectionLines.Count -eq 0) {
                continue
            }

            $blanketScopeDeclared = Test-BlanketAuthorizationScopeDeclared -Lines $sectionLines
            foreach ($sectionLine in $sectionLines) {
                $trimmedLine = $sectionLine.Trim()
                if ([string]::IsNullOrWhiteSpace($trimmedLine)) {
                    continue
                }

                $rawText = $null
                foreach ($label in $evidenceLabels) {
                    $pattern = '^(?:-\s*)?\*\*' + [regex]::Escape($label) + '\*\*:\s*(.+?)\s*$'
                    if ($trimmedLine -match $pattern) {
                        $rawText = $Matches[1].Trim()
                        break
                    }
                }

                if ([string]::IsNullOrWhiteSpace($rawText) -and $trimmedLine -match '^(?:-\s*)?["“](.+?)["”]\s*$') {
                    $rawText = $Matches[1].Trim()
                }

                if ([string]::IsNullOrWhiteSpace($rawText)) {
                    continue
                }

                $normalizedText = Normalize-ApprovalEvidenceQuote -Value $rawText
                if ([string]::IsNullOrWhiteSpace($normalizedText)) {
                    continue
                }

                $escapedLine = [regex]::Escape($sectionLine)
                $lineNumber = Find-LineNumberByPattern -Lines $lines -Pattern ('^\s*' + $escapedLine + '\s*$')

                $records.Add([pscustomobject]@{
                        ArtifactPath          = $artifactPath
                        RelativeArtifactPath  = $relativeArtifactPath
                        Heading               = $heading
                        RawText               = $rawText
                        NormalizedText        = $normalizedText
                        BlanketScopeDeclared  = $blanketScopeDeclared
                        LineNumber            = $lineNumber
                    }) | Out-Null
            }
        }
    }

    return $records.ToArray()
}

function Test-ClosedIterationStatus {
    param([AllowNull()][string]$IterationStatus)

    if (Test-IsNullish $IterationStatus) {
        return $false
    }

    $normalized = $IterationStatus.ToLowerInvariant()
    return ($normalized -match '\bclosed\b') -or
        ($normalized -match '\bcloseout complete\b') -or
        ($normalized -match '\bclosure complete\b')
}

function Convert-ToDecisionReferenceId {
    param([AllowNull()][string]$ApprovalRef)

    $normalized = Normalize-MarkdownCell $ApprovalRef
    if (Test-IsNullish $normalized) {
        return $null
    }

    if ($normalized -match '(?i)\.squad\\decisions\.md#(?<id>[a-z0-9][a-z0-9-]*)') {
        return $Matches['id'].Trim()
    }

    if ($normalized -match '(?i)#(?<id>[a-z0-9][a-z0-9-]*)$') {
        return $Matches['id'].Trim()
    }

    if ($normalized -match '(?i)\b(?<id>(?:decision|defer|escalation|routing-evidence|clarify-skip|review-gap)-[a-f0-9]{12})\b') {
        return $Matches['id'].Trim()
    }

    return $normalized
}

function Get-ApprovalReferenceRecord {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [AllowNull()][string]$ApprovalRef,

        [string[]]$AllowedTypes = @()
    )

    $normalizedRef = Normalize-MarkdownCell $ApprovalRef
    if (Test-IsNullish $normalizedRef) {
        return $null
    }

    $decisionId = Convert-ToDecisionReferenceId -ApprovalRef $normalizedRef
    $matchedItems = @(
        Get-DecisionsLedgerEntries -ProjectRoot $ProjectRoot |
            Where-Object {
                ((Test-SpecrewLedgerValueEquals -Value $_.DecisionId -Expected $decisionId) -or (Test-SpecrewLedgerValueEquals -Value $_.Title -Expected $normalizedRef)) -and
                ($AllowedTypes.Count -eq 0 -or (Test-SpecrewLedgerValueIn -Value $_.Type -Set $AllowedTypes))
            } |
            Select-Object -First 1
    )

    if ($matchedItems.Count -eq 0) {
        return [pscustomobject]@{
            ApprovalRef      = $normalizedRef
            DecisionId       = $decisionId
            Entry            = $null
            HasHumanApproval = $false
            ApprovingHuman   = $null
            Type             = $null
        }
    }

    $entry = $matchedItems[0]
    return [pscustomobject]@{
        ApprovalRef      = $normalizedRef
        DecisionId       = $entry.DecisionId
        Entry            = $entry
        HasHumanApproval = -not (Test-IsNullish $entry.ApprovingHuman)
        ApprovingHuman   = $entry.ApprovingHuman
        Type             = $entry.Type
    }
}

function Test-SpecrewTypedDeferralApproval {
    # SPECREW-AUTHORITY-CONSUMER: defer-entry
    # SPECREW-AUTHORITY-CONSUMER: item-deferral
    # Feature 207 E187, H2 (the user's decision, relayed by the reviewer session at 23:08 local, 22 Dec): whether an approval
    # record is the human's deferral, so that a deferred-with-approval hardening concern may close. Yes when the record is a
    # defer entry with an approving human and a destination. Where this project's capture store exists, its Authorization
    # Ref must also name a typed deferral the human made there whose text matches its hash. Without the store (CI, a fresh
    # clone) the entry is accepted by its form, the residual gap m3 (proposal 211): this reader checks a fact's kind and hash
    # but cannot run the sender check, which lives in the human authority store. Returns { Approved; Reason }.
    # Feature 207 E187c (the reviewer session, 00:5x local, 23 Dec): the reference is either kind of typed deferral - a
    # review-stop line (typed-stop-answer:, under .specrew/review/stop-answer/) or an item deferral (typed-item-deferral:,
    # under .specrew/authority/item-deferrals/) - and the store is missing only when neither folder is there. With -Concern,
    # an entry that names the item it defers must name this concern (refinement 4: an entry is used only for its item).
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [AllowNull()]$ApprovalRecord,

        [AllowNull()][string]$Concern
    )

    $no = { param([string]$Why) [pscustomobject]@{ Approved = $false; Reason = $Why } }
    if ($null -eq $ApprovalRecord -or $null -eq $ApprovalRecord.Entry) { return (& $no 'its Approval names no entry in .squad/decisions.md') }
    if (-not (Test-SpecrewLedgerValueEquals -Value ([string]$ApprovalRecord.Type) -Expected 'defer')) { return (& $no ("its Approval names a '{0}' entry, not the human's deferral" -f [string]$ApprovalRecord.Type)) }
    if (-not $ApprovalRecord.HasHumanApproval) { return (& $no 'its defer entry has no approving human') }
    $raw = [string]$ApprovalRecord.Entry.RawText
    $destination = if ($raw -match '(?m)^-\s+\*\*Destination\*\*:\s*(.+?)\s*$') { $Matches[1].Trim() } elseif ([string]$ApprovalRecord.Entry.NextAction -match '^deferred to\s+(\S.*)$') { $Matches[1].Trim() } else { '' }
    if (Test-IsNullish $destination) { return (& $no 'its defer entry names no destination') }
    $deferredItem = Get-SpecrewDecisionDeferredItem -Entry $ApprovalRecord.Entry
    if (-not [string]::IsNullOrWhiteSpace($Concern) -and -not [string]::IsNullOrWhiteSpace($deferredItem) -and -not (Test-SpecrewLedgerValueEquals -Value $deferredItem -Expected ('hardening ' + $Concern.Trim()))) {
        return (& $no ("its defer entry defers {0}, not the hardening concern '{1}'" -f $deferredItem, $Concern.Trim()))
    }
    $stopRoot = Join-Path $ProjectRoot '.specrew/review/stop-answer'
    $itemRoot = Join-Path $ProjectRoot '.specrew/authority/item-deferrals'
    if (-not [IO.Directory]::Exists($stopRoot) -and -not [IO.Directory]::Exists($itemRoot)) { return [pscustomobject]@{ Approved = $true; Reason = 'accepted by form: no capture store here' } }
    $kind = ''; $reference = ''
    if ($raw -match '(?m)^-\s+\*\*Authorization Ref\*\*:\s*typed-(?<kind>stop-answer|item-deferral):(?<hash>[0-9a-f]{32})\s*$') { $kind = $Matches['kind']; $reference = $Matches['hash'] }
    if ([string]::IsNullOrEmpty($reference)) { return (& $no 'its defer entry names no typed deferral (Authorization Ref)') }
    $folder = if ($kind -ceq 'stop-answer') { $stopRoot } else { $itemRoot }
    $factType = if ($kind -ceq 'stop-answer') { 'review-stop-answer' } else { 'item-deferral' }
    if ([IO.Directory]::Exists($folder)) {
        foreach ($file in @([IO.Directory]::EnumerateFiles($folder, '*.json', [IO.SearchOption]::AllDirectories) | Where-Object { $_.EndsWith('.json', [StringComparison]::OrdinalIgnoreCase) })) {
            $fact = $null
            try { $fact = [IO.File]::ReadAllText($file) | ConvertFrom-Json -ErrorAction Stop } catch { continue }
            $field = { param([string]$Name) if ($null -ne $fact -and $fact.PSObject.Properties[$Name]) { [string]$fact.$Name } else { '' } }
            if ((& $field 'fact_type') -cne $factType -or (& $field 'authority_kind') -cne 'human') { continue }
            # Feature 207 round 14 (finding-9b4c3d28f313a987, the class): the typed text says whether it is a deferral, by the form
            # Get-SpecrewStopAnswerShape reads (HumanAuthorityStore.ps1, not loaded here); the stored answer field is not asked.
            # Round 16: one line, as that recognizer reads it. Text with a line break inside it is a reply of several lines,
            # never a deferral, whatever its first line says.
            if ($kind -ceq 'stop-answer' -and ((& $field 'verdict_text').Trim() -match '[\r\n\v\f\u0085\u2028\u2029]' -or
                    ((& $field 'verdict_text').Trim() -replace '\s+', ' ') -notmatch '(?i)^defer finding \S+ to \S')) { continue }
            $hash = & $field 'response_hash'
            # Feature 207 E212: an item deferral's ref is its occurrence (Get-SpecrewItemDeferralOccurrenceHash); an entry written
            # before E212 named the text's hash, which is still read.
            $named = $hash.StartsWith($reference, [StringComparison]::Ordinal)
            if (-not $named -and $kind -ceq 'item-deferral') {
                $named = (Get-SpecrewItemDeferralOccurrenceHash -Feature (& $field 'feature') -Iteration (& $field 'iteration') -ItemKind (& $field 'item_kind') `
                        -Item (& $field 'item') -TurnIdentity (& $field 'turn_identity') -ResponseHash $hash).StartsWith($reference, [StringComparison]::Ordinal)
            }
            if (-not $named) { continue }
            $textHash = ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes((& $field 'verdict_text'))))).ToLowerInvariant()
            if ($textHash -ceq $hash) { return [pscustomobject]@{ Approved = $true; Reason = 'the human typed this deferral' } }
        }
    }
    return (& $no "its Authorization Ref names no typed deferral in this project's capture store")
}

function Test-ApprovalReferenceHasHumanApproval {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [AllowNull()][string]$ApprovalRef,

        [string[]]$AllowedTypes = @()
    )

    $record = Get-ApprovalReferenceRecord -ProjectRoot $ProjectRoot -ApprovalRef $ApprovalRef -AllowedTypes $AllowedTypes
    return $null -ne $record -and $record.HasHumanApproval
}

function ConvertTo-BooleanMarkdownValue {
    param([AllowNull()][string]$Value)

    $normalized = Normalize-MarkdownCell $Value
    if ([string]::IsNullOrWhiteSpace($normalized)) {
        return $false
    }

    return $normalized.ToLowerInvariant() -in @('true', 'yes', '1')
}

function Get-HardeningConcernEvidenceProjection {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Concern
    )

    $status = (Normalize-MarkdownCell ([string]$Concern.Status)).ToLowerInvariant()
    $explicitEvidenceBasis = Normalize-MarkdownCell ([string]$Concern.EvidenceBasis)
    $explicitRuntimeEvidenceStatus = Normalize-MarkdownCell ([string]$Concern.RuntimeEvidenceStatus)
    $explicitExpectedControls = Normalize-MarkdownCell ([string]$Concern.ExpectedControls)
    $hasExplicitEvidenceFields = -not (
        (Test-IsNullish $explicitEvidenceBasis) -and
        (Test-IsNullish $explicitRuntimeEvidenceStatus) -and
        (Test-IsNullish $explicitExpectedControls)
    )

    $evidenceBasis = $explicitEvidenceBasis
    $runtimeEvidenceStatus = $explicitRuntimeEvidenceStatus
    $expectedControls = $explicitExpectedControls

    if (-not $hasExplicitEvidenceFields) {
        switch ($status) {
            'addressed' {
                $evidenceBasis = 'planning-time-analysis'
                $runtimeEvidenceStatus = 'pending-post-implementation'
                $expectedControls = Normalize-MarkdownCell ([string]$Concern.Rationale)
            }
            'deferred-with-approval' {
                $evidenceBasis = 'planning-time-analysis'
                $runtimeEvidenceStatus = 'pending-post-implementation'
                $expectedControls = Normalize-MarkdownCell ([string]$Concern.Rationale)
            }
            'not-applicable' {
                $evidenceBasis = 'not-applicable'
                $runtimeEvidenceStatus = 'not-needed'
                $expectedControls = '—'
            }
            default {
                $evidenceBasis = '—'
                $runtimeEvidenceStatus = '—'
                $expectedControls = '—'
            }
        }
    }

    return [pscustomobject]@{
        Status                     = $status
        EvidenceBasis              = $evidenceBasis
        RuntimeEvidenceStatus      = $runtimeEvidenceStatus
        ExpectedControls           = $expectedControls
        HasExplicitEvidenceFields  = $hasExplicitEvidenceFields
    }
}

function Get-HardeningConcernEvaluation {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Concern,

        [string]$ProjectRoot
    )

    $issues = New-Object System.Collections.Generic.List[string]
    $status = (Normalize-MarkdownCell ([string]$Concern.Status)).ToLowerInvariant()
    $rationale = Normalize-MarkdownCell ([string]$Concern.Rationale)
    $approvalRef = Normalize-MarkdownCell ([string]$Concern.Approval)
    $evidence = Get-HardeningConcernEvidenceProjection -Concern $Concern
    $evidenceBasis = (Normalize-MarkdownCell ([string]$evidence.EvidenceBasis)).ToLowerInvariant()
    $runtimeEvidenceStatus = (Normalize-MarkdownCell ([string]$evidence.RuntimeEvidenceStatus)).ToLowerInvariant()
    $expectedControls = Normalize-MarkdownCell ([string]$evidence.ExpectedControls)
    $approvalRecord = if ([string]::IsNullOrWhiteSpace($ProjectRoot)) {
        $null
    }
    else {
        Get-ApprovalReferenceRecord -ProjectRoot $ProjectRoot -ApprovalRef $approvalRef -AllowedTypes @('decision', 'defer')
    }

    if (Test-IsNullish $rationale) {
        $issues.Add('must record rationale for the current hardening disposition') | Out-Null
    }

    switch ($status) {
        'addressed' {
            if ($evidence.HasExplicitEvidenceFields) {
                if ($evidenceBasis -notin @('planning-time-analysis', 'runtime-evidence')) {
                    $issues.Add("must use Evidence Basis 'planning-time-analysis' before closure or 'runtime-evidence' once runtime proof is recorded") | Out-Null
                }

                if (Test-IsNullish $expectedControls) {
                    $issues.Add('must record Expected Controls before implementation can proceed') | Out-Null
                }

                switch ($evidenceBasis) {
                    'planning-time-analysis' {
                        if ($runtimeEvidenceStatus -notin @('pending-post-implementation', 'not-needed')) {
                            $issues.Add("must keep Runtime Evidence Status 'pending-post-implementation' or 'not-needed' when Evidence Basis is planning-time-analysis") | Out-Null
                        }
                    }
                    'runtime-evidence' {
                        if ($runtimeEvidenceStatus -ne 'recorded') {
                            $issues.Add("must keep Runtime Evidence Status 'recorded' when Evidence Basis is runtime-evidence") | Out-Null
                        }
                    }
                }
            }
        }
        'not-applicable' {
            if ($evidence.HasExplicitEvidenceFields) {
                if ($evidenceBasis -ne 'not-applicable') {
                    $issues.Add("must use Evidence Basis 'not-applicable' when Status is not-applicable") | Out-Null
                }

                if ($runtimeEvidenceStatus -ne 'not-needed') {
                    $issues.Add("must use Runtime Evidence Status 'not-needed' when Status is not-applicable") | Out-Null
                }
            }
        }
        'deferred-with-approval' {
            if ($evidence.HasExplicitEvidenceFields) {
                if ($evidenceBasis -ne 'planning-time-analysis') {
                    $issues.Add("must keep Evidence Basis 'planning-time-analysis' when Status is deferred-with-approval") | Out-Null
                }

                if ($runtimeEvidenceStatus -ne 'pending-post-implementation') {
                    $issues.Add("must keep Runtime Evidence Status 'pending-post-implementation' when Status is deferred-with-approval") | Out-Null
                }

                if (Test-IsNullish $expectedControls) {
                    $issues.Add('must keep Expected Controls visible when Status is deferred-with-approval') | Out-Null
                }
            }

            if (Test-IsNullish $approvalRef) {
                $issues.Add('must record a human-approved Approval reference when Status is deferred-with-approval') | Out-Null
            }
            elseif (-not [string]::IsNullOrWhiteSpace($ProjectRoot) -and ($null -eq $approvalRecord -or -not $approvalRecord.HasHumanApproval)) {
                $issues.Add(("approval reference '{0}' is missing explicit human approval evidence" -f $approvalRef)) | Out-Null
            }
        }
        default {
            $issues.Add('must resolve the concern before implementation can proceed') | Out-Null
            if ($evidenceBasis -ne 'planning-time-analysis') {
                $issues.Add("must record planning-time analysis before implementation can proceed") | Out-Null
            }
            if (Test-IsNullish $expectedControls) {
                $issues.Add('must record Expected Controls before implementation can proceed') | Out-Null
            }
        }
    }

    $blocksClosure = $false
    switch ($status) {
        'addressed' {
            $blocksClosure = $runtimeEvidenceStatus -eq 'pending-post-implementation'
        }
        'deferred-with-approval' {
            # Feature 207 E187, H2: an approved deferral closes when its Approval is the human's deferral (a defer entry with an
            # approving human and a destination, backed by the typed line where the capture store exists); otherwise it blocks.
            $blocksClosure = [string]::IsNullOrWhiteSpace($ProjectRoot) -or -not (Test-SpecrewTypedDeferralApproval -ProjectRoot $ProjectRoot -ApprovalRecord $approvalRecord -Concern (Normalize-MarkdownCell ([string]$Concern.Concern))).Approved
        }
        'not-applicable' {
            $blocksClosure = $false
        }
        default {
            $blocksClosure = $true
        }
    }

    return [pscustomobject]@{
        Status                    = $status
        EvidenceBasis             = $evidence.EvidenceBasis
        RuntimeEvidenceStatus     = $evidence.RuntimeEvidenceStatus
        ExpectedControls          = $evidence.ExpectedControls
        HasExplicitEvidenceFields = $evidence.HasExplicitEvidenceFields
        ApprovalRecord            = $approvalRecord
        Issues                    = $issues.ToArray()
        BlocksImplementation      = $issues.Count -gt 0
        BlocksClosure             = $blocksClosure
        HasHumanApproval          = -not [string]::IsNullOrWhiteSpace($approvalRef) -and ($null -ne $approvalRecord -and $approvalRecord.HasHumanApproval)
    }
}

# ============================================================================
# Reviewer-Regression Governance Functions (Spec 008 Extension)
# ============================================================================

function Get-ReviewerRegressionLedgerPath {
    <#
    .SYNOPSIS
    Returns the path to the reviewer-regression ledger.
    
    .PARAMETER ProjectRoot
    The root directory of the project.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    return Join-Path $ProjectRoot '.specrew\reviewer-regression-log.md'
}

function Get-ReviewerRegressionLedgerEntries {
    <#
    .SYNOPSIS
    Parses the reviewer-regression ledger and returns all event entries.
    
    .PARAMETER ProjectRoot
    The root directory of the project.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    $ledgerPath = Get-ReviewerRegressionLedgerPath -ProjectRoot $ProjectRoot
    if (-not (Test-Path -LiteralPath $ledgerPath -PathType Leaf)) {
        return @()
    }

    $lines = @(Get-Content -LiteralPath $ledgerPath -Encoding UTF8)
    $entries = New-Object System.Collections.Generic.List[object]
    $eventRegex = '^#{3}\s+(RRE-\d{3,})\s*$'

    $currentEventId = $null
    $currentLines = New-Object System.Collections.Generic.List[string]

    foreach ($line in $lines) {
        $eventMatch = [regex]::Match($line, $eventRegex)
        if ($eventMatch.Success) {
            if ($null -ne $currentEventId) {
                $entries.Add((New-ReviewerRegressionEventEntry -EventId $currentEventId -EntryLines $currentLines)) | Out-Null
            }

            $currentEventId = $eventMatch.Groups[1].Value.Trim()
            $currentLines = New-Object System.Collections.Generic.List[string]
            continue
        }

        if ($null -ne $currentEventId) {
            $currentLines.Add($line) | Out-Null
        }
    }

    if ($null -ne $currentEventId) {
        $entries.Add((New-ReviewerRegressionEventEntry -EventId $currentEventId -EntryLines $currentLines)) | Out-Null
    }

    return $entries.ToArray()
}

function New-ReviewerRegressionEventEntry {
    <#
    .SYNOPSIS
    Creates a parsed reviewer-regression event object from ledger lines.
    
    .PARAMETER EventId
    The event identifier (e.g., RRE-001).
    
    .PARAMETER EntryLines
    The raw lines from the ledger entry.
    #>
    param(
        [string]$EventId,
        [System.Collections.Generic.List[string]]$EntryLines
    )

    $rawText = $EntryLines -join "`n"
    
    return [pscustomobject]@{
        EventId                = $EventId
        Feature                = Get-LedgerFieldValue -RawText $rawText -Label 'Feature'
        Iteration              = Get-LedgerFieldValue -RawText $rawText -Label 'Iteration'
        Slice                  = Get-LedgerFieldValue -RawText $rawText -Label 'Slice'
        PriorReviewerVerdict   = Get-LedgerFieldValue -RawText $rawText -Label 'Prior Reviewer Verdict'
        PriorReviewerClass     = Get-LedgerFieldValue -RawText $rawText -Label 'Prior Reviewer Class'
        PriorReviewerOwner     = Get-LedgerFieldValue -RawText $rawText -Label 'Prior Reviewer Owner'
        DefectDescription      = Get-LedgerFieldValue -RawText $rawText -Label 'Defect Description'
        DefectSourceLocation   = Get-LedgerFieldValue -RawText $rawText -Label 'Defect Source Location'
        EventStatus            = Get-LedgerFieldValue -RawText $rawText -Label 'Event Status'
        Severity               = Get-LedgerFieldValue -RawText $rawText -Label 'Severity'
        EscalationAction       = Get-LedgerFieldValue -RawText $rawText -Label 'Escalation Action'
        EscalatedToClass       = Get-LedgerFieldValue -RawText $rawText -Label 'Escalated To Class'
        SelectedReviewerOwner  = Get-LedgerFieldValue -RawText $rawText -Label 'Selected Reviewer Owner'
        SameClassFallbackOwner = Get-LedgerFieldValue -RawText $rawText -Label 'Same-Class Fallback Owner'
        CarryForwardIteration  = Get-LedgerFieldValue -RawText $rawText -Label 'Carry Forward Iteration'
        CandidateTrapStatus    = Get-LedgerFieldValue -RawText $rawText -Label 'Candidate Trap Status'
        WithdrawalReference    = Get-LedgerFieldValue -RawText $rawText -Label 'Withdrawal Reference'
        DeEscalationOutcome    = Get-LedgerFieldValue -RawText $rawText -Label 'De-Escalation Outcome'
        RecordedAt             = Get-LedgerFieldValue -RawText $rawText -Label 'Recorded At'
        RawLines               = $EntryLines.ToArray()
        RawText                = $rawText
    }
}

function Get-LedgerFieldValue {
    <#
    .SYNOPSIS
    Extracts a field value from ledger entry text.
    
    .PARAMETER RawText
    The raw text content of the ledger entry.
    
    .PARAMETER Label
    The field label to extract.
    #>
    param(
        [string]$RawText,
        [string]$Label
    )

    $pattern = '(?m)^-\s+\*\*' + [regex]::Escape($Label) + '\*\*:\s*`?(.+?)`?\s*$'
    if ($RawText -match $pattern) {
        $value = $Matches[1].Trim()
        if ($value -eq '(none)' -or $value -eq '(pending)' -or [string]::IsNullOrWhiteSpace($value)) {
            return $null
        }
        return $value
    }

    return $null
}

function Get-ActiveReviewerRegressionChain {
    <#
    .SYNOPSIS
    Returns the active reviewer-regression chain for a specific feature.
    
    .PARAMETER ProjectRoot
    The root directory of the project.
    
    .PARAMETER Feature
    The feature path to filter by.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,
        
        [Parameter(Mandatory = $true)]
        [string]$Feature
    )

    $entries = Get-ReviewerRegressionLedgerEntries -ProjectRoot $ProjectRoot
    $activeEntries = @($entries | Where-Object { 
        $_.Feature -eq $Feature -and 
        $_.EventStatus -eq 'active' 
    })

    if ($activeEntries.Count -eq 0) {
        return [pscustomobject]@{
            Status                     = 'inactive'
            Feature                    = $Feature
            ActiveEventIds             = @()
            StrongestUnresolvedAction  = $null
            CurrentReviewerClass       = $null
            PriorReviewerClass         = $null
            CurrentReviewerOwner       = $null
            CleanPassesRequired        = 1
            CleanPassesObserved        = 0
            CarryForwardFromIteration  = $null
            Notes                      = $null
        }
    }

    # Find the strongest unresolved escalation action
    $strongestAction = $null
    $currentClass = $null
    $priorClass = $null
    $currentOwner = $null
    $carryForward = $null

    foreach ($entry in $activeEntries) {
        if ($entry.EscalationAction -eq 'human-direction-hold') {
            $strongestAction = 'human-direction-hold'
            $currentClass = $entry.EscalatedToClass
            $priorClass = $entry.PriorReviewerClass
            $currentOwner = $null
            break
        }
        elseif ($entry.EscalationAction -eq 'stronger-class') {
            $strongestAction = 'stronger-class'
            $currentClass = $entry.EscalatedToClass
            $priorClass = $entry.PriorReviewerClass
            $currentOwner = $entry.SelectedReviewerOwner
        }
        elseif ($strongestAction -ne 'stronger-class' -and $entry.EscalationAction -eq 'same-class-independent-owner') {
            $strongestAction = 'same-class-independent-owner'
            $currentClass = $entry.PriorReviewerClass
            $priorClass = $entry.PriorReviewerClass
            $currentOwner = $entry.SameClassFallbackOwner
        }

        if (-not [string]::IsNullOrWhiteSpace([string]$entry.CarryForwardIteration)) {
            $carryForward = $entry.Iteration
        }
    }

    return [pscustomobject]@{
        Status                     = if ($strongestAction -eq 'human-direction-hold') { 'held' } else { 'active' }
        Feature                    = $Feature
        ActiveEventIds             = @($activeEntries | ForEach-Object { $_.EventId })
        StrongestUnresolvedAction  = $strongestAction
        CurrentReviewerClass       = $currentClass
        PriorReviewerClass         = $priorClass
        CurrentReviewerOwner       = $currentOwner
        CleanPassesRequired        = 1
        CleanPassesObserved        = 0
        CarryForwardFromIteration  = $carryForward
        Notes                      = $null
    }
}

function Add-StructuredDecisionsLedgerEntry {
    <#
    .SYNOPSIS
    Adds a structured decision entry to the decisions ledger with extended type support.
    
    .PARAMETER Type
    The decision type. Spec 008 adds: reviewer-regression-escalation, reviewer-regression-withdrawal, lockout-cap.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$Title,

        [Parameter(Mandatory = $true)]
        # Feature 207 E187a: no 'defer'. A canonical defer entry is written only by Write-SpecrewDeferDecisionEntry (the human
        # authority store), from the human's captured typed line; no helper writes one in the human's name.
        [ValidateSet('decision', 'escalation', 'routing-evidence', 'clarify-skip', 'review-gap',
                     'reviewer-regression-escalation', 'reviewer-regression-withdrawal', 'lockout-cap')]
        [string]$Type,

        [string]$DecisionId,
        [string]$AffectedRequirement,
        [string]$AffectedIteration,
        [string]$ApprovingHuman,
        [string]$NextAction = 'none',
        [string]$Rationale,
        [string[]]$DetailLines
    )

    $recordedAt = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    $effectiveDecisionId = if ([string]::IsNullOrWhiteSpace($DecisionId)) {
        New-DecisionsLedgerEntryId -Type $Type
    }
    else {
        $DecisionId.Trim()
    }

    $lines = @(
        "- **Decision ID**: $effectiveDecisionId"
        "- **Type**: $Type"
        "- **Affected Requirement**: $(Get-DecisionLedgerOptionalValue -Value $AffectedRequirement)"
        "- **Affected Iteration**: $(Get-DecisionLedgerOptionalValue -Value $AffectedIteration)"
        "- **Approving Human**: $(Get-DecisionLedgerOptionalValue -Value $ApprovingHuman)"
        "- **Recorded At**: $recordedAt"
        "- **Next Action**: $(Get-DecisionLedgerOptionalValue -Value $NextAction)"
        "- **Rationale**: $(Get-DecisionLedgerOptionalValue -Value $Rationale)"
    )

    if ($null -ne $DetailLines -and $DetailLines.Count -gt 0) {
        $lines += @('') + @($DetailLines | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    }

    return Add-DecisionsLedgerEntry -ProjectRoot $ProjectRoot -Title $Title -Lines $lines
}

function Test-HardeningConcernBlocksImplementation {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Concern,

        [string]$ProjectRoot
    )

    if (-not (ConvertTo-BooleanMarkdownValue -Value ([string]$Concern.Blocking))) {
        return $false
    }

    $evaluation = Get-HardeningConcernEvaluation -Concern $Concern -ProjectRoot $ProjectRoot
    return [bool]$evaluation.BlocksImplementation
}

function Get-SpecrewCloseoutOpenHardeningItems {
    # Feature 206 T036 (FR-018, bug list item 44): what the governance check will refuse in quality/hardening-gate.md
    # once plan.md is at complete - the same three tests, asked at the retro -> iteration-closeout arrival so the
    # closeout packet names them before the verdict instead of the check finding them after it. Returns one line per
    # open item; an iteration without a gate file returns none (the check reports the missing file on its own).
    param([Parameter(Mandatory = $true)][string]$IterationDirectory, [string]$ProjectRoot)
    $items = New-Object System.Collections.Generic.List[string]
    $gatePath = Join-Path $IterationDirectory 'quality/hardening-gate.md'
    if (-not (Test-Path -LiteralPath $gatePath -PathType Leaf)) { return @() }
    $gateLines = @(Get-MarkdownContent -Path $gatePath)
    $verification = Normalize-MarkdownCell (Get-MarkdownMetadataValue -Lines $gateLines -Label 'Post-Implementation Verification')
    if ((Test-IsNullish $verification) -or $verification.ToLowerInvariant().Contains('pending')) { $items.Add('Post-Implementation Verification is still pending') | Out-Null }
    $verifiedAt = Normalize-MarkdownCell (Get-MarkdownMetadataValue -Lines $gateLines -Label 'Verified At')
    if ((Test-IsNullish $verifiedAt) -or $verifiedAt.ToLowerInvariant().Contains('pending')) { $items.Add('Verified At is not recorded') | Out-Null }
    $gateState = Get-HardeningGateState -Path $gatePath -ProjectRoot $ProjectRoot
    foreach ($concern in @($gateState.ConcernRows | Where-Object { Test-HardeningConcernBlocksClosure -Concern $_ -ProjectRoot $ProjectRoot })) {
        $items.Add(("concern '{0}' has no recorded post-implementation evidence ({1} / {2})" -f $concern.Concern, $concern.EvidenceBasis, $concern.RuntimeEvidenceStatus)) | Out-Null
    }
    return @($items)
}

function Test-HardeningConcernBlocksClosure {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Concern,

        [string]$ProjectRoot
    )

    if (-not (ConvertTo-BooleanMarkdownValue -Value ([string]$Concern.Blocking))) {
        return $false
    }

    $evaluation = Get-HardeningConcernEvaluation -Concern $Concern -ProjectRoot $ProjectRoot
    return [bool]$evaluation.BlocksClosure
}

function Get-HardeningGateState {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [string]$ProjectRoot
    )

    $lines = @(Get-MarkdownContent -Path $Path)
    $metadata = [ordered]@{
        Schema               = Normalize-MarkdownCell (Get-MarkdownMetadataValue -Lines $lines -Label 'Schema')
        GateId               = Normalize-MarkdownCell (Get-MarkdownMetadataValue -Lines $lines -Label 'Gate ID')
        FeatureRef           = Normalize-MarkdownCell (Get-MarkdownMetadataValue -Lines $lines -Label 'Feature Ref')
        IterationRef         = Normalize-MarkdownCell (Get-MarkdownMetadataValue -Lines $lines -Label 'Iteration Ref')
        RequestedReviewClass = Normalize-MarkdownCell (Get-MarkdownMetadataValue -Lines $lines -Label 'Requested Review Class')
        EffectiveReviewClass = Normalize-MarkdownCell (Get-MarkdownMetadataValue -Lines $lines -Label 'Effective Review Class')
        OverallVerdict       = Normalize-MarkdownCell (Get-MarkdownMetadataValue -Lines $lines -Label 'Overall Verdict')
        ApprovalRef          = Normalize-MarkdownCell (Get-MarkdownMetadataValue -Lines $lines -Label 'Approval Ref')
        ReviewedBy           = Normalize-MarkdownCell (Get-MarkdownMetadataValue -Lines $lines -Label 'Reviewed By')
        ReviewedAt           = Normalize-MarkdownCell (Get-MarkdownMetadataValue -Lines $lines -Label 'Reviewed At')
    }

    $concerns = @(
        Get-MarkdownSectionTable -Lines $lines -Heading 'Concern Review' |
            ForEach-Object {
                [pscustomobject]@{
                    Concern               = Normalize-MarkdownCell (Get-ObjectPropertyString -InputObject $_ -PropertyNames @('Concern'))
                    Category              = Normalize-MarkdownCell (Get-ObjectPropertyString -InputObject $_ -PropertyNames @('Category'))
                    Status                = Normalize-MarkdownCell (Get-ObjectPropertyString -InputObject $_ -PropertyNames @('Status'))
                    EvidenceBasis         = Normalize-MarkdownCell (Get-ObjectPropertyString -InputObject $_ -PropertyNames @('Evidence Basis'))
                    RuntimeEvidenceStatus = Normalize-MarkdownCell (Get-ObjectPropertyString -InputObject $_ -PropertyNames @('Runtime Evidence Status'))
                    ExpectedControls      = Normalize-MarkdownCell (Get-ObjectPropertyString -InputObject $_ -PropertyNames @('Expected Controls'))
                    Blocking              = Normalize-MarkdownCell (Get-ObjectPropertyString -InputObject $_ -PropertyNames @('Blocking'))
                    Rationale             = Normalize-MarkdownCell (Get-ObjectPropertyString -InputObject $_ -PropertyNames @('Rationale'))
                    Approval              = Normalize-MarkdownCell (Get-ObjectPropertyString -InputObject $_ -PropertyNames @('Approval'))
                }
            }
    )

    $blockingConcerns = @(
        $concerns |
            Where-Object {
                Test-HardeningConcernBlocksImplementation -Concern $_ -ProjectRoot $ProjectRoot
            }
    )

    return [pscustomobject]@{
        Path                       = $Path
        Metadata                   = [pscustomobject]$metadata
        ConcernRows                = $concerns
        BlockingConcerns           = $blockingConcerns
        BlocksImplementation       = $blockingConcerns.Count -gt 0
        ApprovalRecord             = if ([string]::IsNullOrWhiteSpace($ProjectRoot)) {
            $null
        }
        else {
            Get-ApprovalReferenceRecord -ProjectRoot $ProjectRoot -ApprovalRef $metadata.ApprovalRef -AllowedTypes @('decision', 'defer')
        }
    }
}

function Get-RoutingEvidenceRecords {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [string]$IterationRelativePath
    )

    $pattern = '(?im)^\s*-\s+\*\*Routing Evidence\*\*:\s*(?<actor>[^|]+?)\s*\|\s*requested=(?<requested>[^|]+?)\s*\|\s*actual=(?<actual>[^|]+?)\s*\|\s*model=(?<model>[^|]+?)\s*\|\s*status=(?<status>[^|\r\n]+?)(?:\s*\|\s*fallback=(?<fallback>[^\r\n]+))?\s*$'
    return @(
        Get-DecisionsLedgerEntries -ProjectRoot $ProjectRoot |
            Where-Object {
                (Test-SpecrewLedgerValueEquals -Value $_.Type -Expected 'routing-evidence') -and
                (
                    [string]::IsNullOrWhiteSpace($IterationRelativePath) -or
                    (Test-SpecrewLedgerValueEquals -Value ([string]$_.AffectedIteration) -Expected $IterationRelativePath)
                )
            } |
            ForEach-Object {
                $entry = $_
                $match = [regex]::Match($entry.RawText, $pattern)
                [pscustomobject]@{
                    DecisionId     = $entry.DecisionId
                    AffectedIteration = $entry.AffectedIteration
                    Actor          = if ($match.Success) { $match.Groups['actor'].Value.Trim() } else { $null }
                    RequestedClass = if ($match.Success) { $match.Groups['requested'].Value.Trim() } else { $null }
                    EffectiveClass = if ($match.Success) { $match.Groups['actual'].Value.Trim() } else { $null }
                    Model          = if ($match.Success) { $match.Groups['model'].Value.Trim() } else { $null }
                    Status         = if ($match.Success) { $match.Groups['status'].Value.Trim() } else { $entry.RoutingStatus }
                    FallbackReason = if ($match.Success -and $match.Groups['fallback'].Success) { $match.Groups['fallback'].Value.Trim() } else { $entry.FallbackReason }
                    Entry          = $entry
                }
            }
    )
}

<#
.SYNOPSIS
Tests form-vs-meaning parity by comparing declared and observed metrics.

.DESCRIPTION
Compares a declared count/metric (form) against an observed count/metric (meaning) 
and returns structured result indicating gap and severity level.

This is a purely functional helper with no I/O side effects, designed for composition
by validator rules and governance scripts.

.PARAMETER Declared
Count/metric from declared state (form). Must be >= 0.
Example: Number of tasks marked complete in state.md.

.PARAMETER Observed
Count/metric from observed reality (meaning). Must be >= 0.
Example: Number of files in git diff baseline...HEAD.

.OUTPUTS
PSCustomObject with fields:
- Declared [int]: Echo of Declared parameter
- Observed [int]: Echo of Observed parameter  
- Gap [bool]: $true if Declared != Observed; $false otherwise
- Severity [string]: 'error' | 'warning' | 'info'

Severity Logic:
- 'error': Declared > 0 AND Observed = 0 (zero-diff, hard failure boundary)
- 'warning': Declared != Observed AND both > 0 (partial mismatch, non-blocking)
- 'info': Declared = Observed (no gap detected)

.EXAMPLE
$result = Test-FormMeaningParity -Declared 11 -Observed 0
# Returns: @{ Declared=11; Observed=0; Gap=$true; Severity='error' }

.EXAMPLE
$result = Test-FormMeaningParity -Declared 5 -Observed 3
# Returns: @{ Declared=5; Observed=3; Gap=$true; Severity='warning' }

.EXAMPLE
$result = Test-FormMeaningParity -Declared 0 -Observed 0
# Returns: @{ Declared=0; Observed=0; Gap=$false; Severity='info' }

.NOTES
Feature: F-028 (Review Evidence Integrity)
Contract: specs/028-review-evidence-integrity/contracts/test-formmeaningparity-contract.md
API Version: 1.0 (immutable per Q6 decision)
#>
function Test-FormMeaningParity {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]
        [int]$Declared,
        
        [Parameter(Mandatory=$true)]
        [int]$Observed
    )
    
    # Determine gap presence
    $gap = $Declared -ne $Observed
    
    # Determine severity level per Q1 resolution
    $severity = if (-not $gap) {
        # No gap: declared matches observed
        'info'
    }
    elseif ($Declared -gt 0 -and $Observed -eq 0) {
        # Zero-diff: declared work but nothing observed (hard failure)
        'error'
    }
    elseif ($Declared -gt $Observed -and $Observed -gt 0) {
        # Partial implementation: both > 0 but mismatch (non-blocking)
        'warning'
    }
    elseif ($Declared -eq 0 -and $Observed -eq 0) {
        # Legitimate empty state (no gap, spec-only iteration)
        'info'
    }
    else {
        # Other mismatches (e.g., over-delivery: observed > declared)
        'warning'
    }
    
    # Return structured result per contract
    return [PSCustomObject]@{
        Declared = $Declared
        Observed = $Observed
        Gap = $gap
        Severity = $severity
    }
}

function Test-SpecrewWorkshopRecordsPresent {
    # Feature 185: deterministic governance gate. The design workshop is MANDATORY before the specify
    # boundary can advance. Fail-CLOSED when the workshop output is missing/unworked; fail-OPEN only on
    # this check's own error (do not block a session on our bug).
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [string]$FeatureRef
    )
    try {
        $featureDir = $null
        $featureJsonPath = Join-Path $ProjectRoot '.specify/feature.json'
        if ([string]::IsNullOrWhiteSpace($FeatureRef) -and (Test-Path -LiteralPath $featureJsonPath)) {
            $fj = Get-Content -LiteralPath $featureJsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $FeatureRef = Split-Path -Leaf ([string]$fj.feature_directory)
        }
        if (-not [string]::IsNullOrWhiteSpace($FeatureRef)) {
            $candidate = Join-Path (Join-Path $ProjectRoot 'specs') $FeatureRef
            if (Test-Path -LiteralPath $candidate) { $featureDir = $candidate }
        }
        if ($null -eq $featureDir) {
            return [pscustomobject]@{ Present = $false; Reason = 'Cannot resolve the active feature directory to verify the design workshop ran.' }
        }
        $lensFile = Join-Path $featureDir 'lens-applicability.json'
        if (-not (Test-Path -LiteralPath $lensFile)) {
            return [pscustomobject]@{ Present = $false; Reason = "The design workshop has not run - 'lens-applicability.json' is missing under the feature directory." }
        }
        # -AsHashtable so missing keys return $null (fail-CLOSED) instead of throwing under StrictMode.
        # A not-yet-recorded selected lens previously threw on `$workshop.$lensName` -> hit the catch ->
        # failed OPEN, silently waving an incomplete workshop through (caught on the test-f185 live run).
        $lens = Get-Content -LiteralPath $lensFile -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable
        $workshop = $lens['workshop']
        if ($null -eq $workshop -or @($workshop.Keys).Count -eq 0) {
            return [pscustomobject]@{ Present = $false; Reason = 'lens-applicability.json has no per-lens workshop records - the workshop was not worked with the human.' }
        }
        foreach ($lensName in @($lens['selected'])) {
            $rec = $workshop[$lensName]
            if ($null -eq $rec -or [string]::IsNullOrWhiteSpace([string]$rec['confirmation'])) {
                return [pscustomobject]@{ Present = $false; Reason = ("Lens '{0}' has no recorded confirmation (or no workshop record at all) - every selected lens must be answered WITH the human in the design workshop (confirmed / delegated / skipped all count; silent omission does not)." -f $lensName) }
            }
        }
        return [pscustomobject]@{ Present = $true; Reason = 'Workshop lens records present and confirmed.' }
    }
    catch {
        # Fail-CLOSED on an unexpected error: a force-governance gate must block + report, never silently
        # pass. The prior fail-OPEN here is exactly what let a StrictMode property-access bug defeat the gate.
        [Console]::Error.WriteLine("[specrew-governance] WARN WORKSHOP_RECORDS_CHECK_FAILED $($_.Exception.Message)")
        return [pscustomobject]@{ Present = $false; Reason = ("Workshop-records check could not complete ({0}) - blocking; verify the workshop ran and lens-applicability.json is valid." -f $_.Exception.Message) }
    }
}

# ---------------------------------------------------------------------------------------------------
# W34-B: WHO WROTE THE VERDICT IS OBSERVED, NEVER DECLARED.
#
# W31 checks that a review record's cited run is complete, current, valid and a reviewed outcome.
# W33 checks that the cited run examined code. Neither asks who wrote the verdict, and that gap has
# now produced the same record twice on two projects:
#
#   specrew beta3, 2026-08-17 - the implementing session scaffolded review.md and wrote its own 13
#     task verdicts and an overall `accepted`, committed before the corroborating round finished.
#   KeyContextAI, 2026-08-19 - the session that wrote the code wrote the record claiming "the
#     independent review ran and passed against this exact tree".
#
# The second is caught now, because its cited run was partial and the store says so. THE FIRST IS
# NOT: its evidence was genuine, and a clean run plus an implementer-authored verdict passes every
# check that exists. DRIFT-199-I001-037 recorded this signature once already and only the
# campaign-evidence half was ever fixed.
#
# OBSERVED, NOT ASSERTED. An `authored_by` field written into review.md by the writing agent is this
# same class one level up - a claim about authority made by the thing whose authority is in
# question. So the fact is minted by the hook from what it watched the session write, exactly as
# typed-turn receipts and the W25 orientation receipt are, and the agent never supplies it.
# ---------------------------------------------------------------------------------------------------

# ---------------------------------------------------------------------------------------------------
# W43: THE REST OF THE DEPLOYED RUNTIME GETS THE INTEGRITY CHECK THE CO-REVIEW BUNDLE ALREADY HAD.
#
# `scripts/internal/continuous-co-review/` ships a `.specrew-runtime.json` with per-file hashes, and
# `review-engine-project-runtime-drifted` refuses when the deployed copy no longer matches. The other
# half of the deployed runtime - `.specify/extensions/specrew-speckit/`, which holds
# validate-governance.ps1, shared-governance.ps1 and every scaffold - had no marker and no check.
#
# During the 2026-08-21 walk a downstream agent hand-patched a deployed scaffold to clear a blocker.
# Its fix was right and it said so. Nothing stopped it, and nothing would have detected it had it
# edited the VALIDATOR instead - the file every guarantee from this iteration assumes runs as shipped.
#
# HONEST LIMIT, stated rather than implied: this is a self-check. An agent that edits the validator
# could also edit the marker, or this function. It raises the cost of an undetected edit from zero to
# three coordinated ones, and it catches every accidental or single-file edit - which is what actually
# happened. The stronger form, comparing the deployed copy against the INSTALLED module, is what the
# review engine already does for its own bundle; this deliberately mirrors the marker pattern instead
# so it still works when the module is absent.
function Get-SpecrewDeployedExtensionMarkerPath {
    param([Parameter(Mandatory)][string]$ProjectRoot)
    return (Join-Path $ProjectRoot '.specify/extensions/specrew-speckit/.specrew-extension-runtime.json')
}

function Get-SpecrewDeployedExtensionManifest {
    # Sorted relative path + per-file content hash, the same shape the co-review marker uses. The
    # marker file itself is excluded because it is about to contain the result.
    param([Parameter(Mandatory)][string]$ExtensionRoot)
    $root = (Resolve-Path -LiteralPath $ExtensionRoot -ErrorAction Stop).Path
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $entries = [System.Collections.Generic.List[object]]::new()
        $files = @(Get-ChildItem -LiteralPath $root -File -Recurse -Force -ErrorAction Stop |
                Where-Object { $_.Name -cne '.specrew-extension-runtime.json' } |
                Sort-Object { ([IO.Path]::GetRelativePath($root, $_.FullName)) -replace '\\', '/' })
        foreach ($file in $files) {
            $relative = ([IO.Path]::GetRelativePath($root, $file.FullName)) -replace '\\', '/'
            # LINE-ENDING NORMALISED, and the code has to actually do it. The comment here used to claim
            # normalisation while the line below hashed raw bytes - a false refusal waiting for the first
            # project that commits .specify/ (they all do) and is cloned with different line endings.
            # Git would hand one checkout CRLF and another LF, the hashes would differ, and the validator
            # would report tampering to someone who had touched nothing. A refusal that fires on innocent
            # state is worse than the gap it closes, because it teaches the reader to route around it.
            #
            # CR bytes are stripped for text; anything containing a NUL is treated as binary and hashed
            # whole, since stripping bytes from a binary would be corruption, not normalisation.
            $bytes = [IO.File]::ReadAllBytes($file.FullName)
            if ([Array]::IndexOf($bytes, [byte]0) -lt 0) {
                $text = [Text.Encoding]::UTF8.GetString($bytes).Replace("`r`n", "`n")
                $bytes = [Text.Encoding]::UTF8.GetBytes($text)
            }
            $hash = ([BitConverter]::ToString($sha.ComputeHash($bytes)) -replace '-', '').ToLowerInvariant()
            [void]$entries.Add([pscustomobject][ordered]@{ path = $relative; sha256 = $hash })
        }
        return @($entries)
    }
    finally { $sha.Dispose() }
}

function Write-SpecrewDeployedExtensionMarker {
    param([Parameter(Mandatory)][string]$ProjectRoot, [string]$SpecrewVersion = 'unknown')
    $extensionRoot = Join-Path $ProjectRoot '.specify/extensions/specrew-speckit'
    if (-not (Test-Path -LiteralPath $extensionRoot -PathType Container)) { return $null }
    $manifest = @(Get-SpecrewDeployedExtensionManifest -ExtensionRoot $extensionRoot)
    $payload = [ordered]@{
        schema_version = '1.0'
        specrew_version = [string]$SpecrewVersion
        managed_files = @($manifest)
        source = 'specrew-init-or-update'
    } | ConvertTo-Json -Depth 12
    $markerPath = Get-SpecrewDeployedExtensionMarkerPath -ProjectRoot $ProjectRoot
    [IO.File]::WriteAllText($markerPath, ($payload + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    return $markerPath
}

function Test-SpecrewDeployedExtensionIntegrity {
    # Returns the drifted relative paths. FAIL-OPEN on absence: a project deployed before the marker
    # existed has none, and refusing every one of them would wedge the installed base for a check they
    # never had. `specrew update` writes the marker, which is also the remedy for real drift.
    param([Parameter(Mandatory)][string]$ProjectRoot)
    $result = [pscustomobject]@{ checked = $false; drifted = @(); missing = @(); marker = $null }
    $markerPath = Get-SpecrewDeployedExtensionMarkerPath -ProjectRoot $ProjectRoot
    if (-not (Test-Path -LiteralPath $markerPath -PathType Leaf)) { return $result }
    $marker = $null
    try { $marker = Get-Content -LiteralPath $markerPath -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 12 }
    catch { return $result }
    if ($null -eq $marker -or -not $marker.PSObject.Properties['managed_files']) { return $result }

    $extensionRoot = Join-Path $ProjectRoot '.specify/extensions/specrew-speckit'
    if (-not (Test-Path -LiteralPath $extensionRoot -PathType Container)) { return $result }
    # Keyed ORDINALLY (E171, found by E156's sweep): a PowerShell hashtable folds case, so on a case-sensitive checkout a
    # case twin of a managed file, holding its recorded bytes, overwrote that file's entry and its change went unreported.
    # On a case-insensitive file system the two spellings are one file and one entry.
    $actual = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
    foreach ($entry in (Get-SpecrewDeployedExtensionManifest -ExtensionRoot $extensionRoot)) { $actual[[string]$entry.path] = [string]$entry.sha256 }

    $drifted = [System.Collections.Generic.List[string]]::new()
    $missing = [System.Collections.Generic.List[string]]::new()
    foreach ($entry in @($marker.managed_files)) {
        $relative = [string]$entry.path
        if (-not $actual.ContainsKey($relative)) { [void]$missing.Add($relative); continue }
        if ($actual[$relative] -cne [string]$entry.sha256) { [void]$drifted.Add($relative) }
    }
    return [pscustomobject]@{ checked = $true; drifted = @($drifted); missing = @($missing); marker = $markerPath }
}

function Get-SpecrewReviewAuthorshipPath {
    param([Parameter(Mandatory)][string]$ProjectRoot)
    return (Join-Path $ProjectRoot '.specrew/runtime/review-authorship.json')
}

function Test-SpecrewReviewAuthorshipSourcePath {
    # The same negative rule W33 uses on declared coverage: everything is source unless it is
    # recognisably a record or a document, so an unanticipated language is never mistaken for
    # paperwork. Kept deliberately identical in shape - if the two ever disagree, a session could
    # author code that this rule cannot see.
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Path)
    # A path is classified exactly as given, never trimmed (feature 207 round 5 sweep): trimmed, a change under a
    # top-level folder named " specs" read as specs/. A caller that parses free text trims where it parses.
    # Nor rewritten: a backslash in a path git gave is part of a name, and 'specs\x.ps1' at the root is source. A caller
    # holding a Windows file-system or free-text path converts it where it reads it (feature 207 round 5 sweep).
    $p = [string]$Path
    while ($p.StartsWith('./')) { $p = $p.Substring(2) }
    if ([string]::IsNullOrEmpty($p)) { return $false }
    if ($p -match '(?i)^(specs|docs)/') { return $false }
    # Round-16 finding (DRIFT-199-I001-126): .github/ was non-source WHOLESALE, so a commit
    # touching only .github/workflows/publish.yml read as records-only and signoff reused a review
    # of a tree that never held the executable change - while reviewed-state-digest already treated
    # workflows as reviewable, so the two consumers disagreed. The exemption now names the
    # GOVERNANCE RECORDS and host mirrors it was always about; everything else under .github,
    # workflows and composite actions included, is reviewable source.
    if ($p -match '(?i)^(?:\.specrew|\.squad|\.specify|\.agents|\.cursor|\.copilot|\.claude)/') { return $false }
    if ($p -match '(?i)^\.github/(?:skills|agents|prompts|instructions|chatmodes|ISSUE_TEMPLATE)/') { return $false }
    if ($p -match '(?i)^\.github/[^/]+\.md$') { return $false }
    # W37 REVERTED HERE, DELIBERATELY. Excluding scripts/internal/continuous-co-review/ as "a deployed
    # copy of Specrew's machinery" is wrong in the one repository where those paths ARE the product,
    # and this predicate is shared with W33's coverage classifier - so the blanket rule silently
    # recounted a real review's coverage from 17 source paths to 9, weakening a genuine independence
    # claim. A quiet degradation of a true claim is the exact failure this week has been about.
    #
    # The residual downstream case - a redeploy landing inside an EXACTLY attributed turn - needs a
    # project-aware discriminator (a downstream project has no Specrew.psd1 at its root), not a path
    # rule. That is a design decision, recorded rather than smuggled in. The attribution fix below
    # covers the case that actually occurred.
    if ($p -match '(?i)\.(md|markdown|txt|rst|adoc)$') { return $false }
    return $true
}

function Get-SpecrewReviewRecordPathMatch {
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Path)
    # Classified exactly as given, never trimmed or rewritten (feature 207 round 5 sweep): a backslash in a path git gave
    # is part of a name. The file-system callers convert where they read the path.
    $p = [string]$Path
    while ($p.StartsWith('./')) { $p = $p.Substring(2) }
    if ($p -match '(?i)^specs/[^/]+/iterations/[^/]+/review\.md$') { return $p }
    return $null
}

function Write-SpecrewReviewAuthorshipObservation {
    # Called from the Stop path with what the hook watched this turn change. Records two things and
    # judges neither: which (host, session) wrote a review record and when, and which (host, session)
    # was seen writing source and when. The verdict is derived at read time from those observations.
    #
    # FAIL-SILENT: this is bookkeeping on a hot path. Any error leaves the file as it was, because a
    # missing observation reads as `unattributed` - which is honest - while a thrown Stop is not.
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [AllowNull()][string]$HostKind,
        [AllowNull()][string]$SessionId,
        [AllowEmptyCollection()][string[]]$ChangedPaths = @(),
        # W37: how the turn delta was attributed. 'exact-turn' means the paths ARE what this turn
        # wrote; anything else means they are whatever happened to be dirty.
        [AllowNull()][string]$AttributionMode
    )
    if ([string]::IsNullOrWhiteSpace($SessionId)) { return }

    # W37: MINT NOTHING WHEN ATTRIBUTION IS DEGRADED.
    #
    # This function's own header says the fact is minted "from what it watched the session write".
    # In degraded-worktree mode it was minted from what happened to be DIRTY. On the KeyContextAI
    # walk a SessionStart redeploy rewrote 15 files under the project's deployed copy of Specrew's
    # runtime at 09:42; they stayed dirty all session, and a session that wrote only governance
    # artifacts was labelled `review-authored-by-implementer`.
    #
    # `conformance-turn-delta.ps1` already computes exactly the signal that names this problem, and
    # emits `changed_paths` identically in both modes. Its ONLY consumer outside that file picks a
    # display label - so a computed control decided wording and nothing else, while a FACTUAL
    # assertion about who wrote what never consulted it. Sixth instance of that pattern this week.
    #
    # NEITHER HALF IS MINTED, not just the source-writer half. Refusing only the source half would
    # let a degraded session's review-record write stand while its code writes vanished, and the
    # reader derives `independent-session` from the ABSENCE of source writes - turning an
    # unsupportable fact into a false CLEAN one, which is the dangerous direction. Minting nothing
    # leaves the record `unattributed`: unknown, which is what is actually true, and which the
    # validator already reports out loud as "unknown is not independent".
    #
    # FAIL-CLOSED ON ABSENCE, deliberately inverting W33's posture: an unstated mode is treated as
    # degraded, because a caller that does not say how it attributed cannot support a claim about
    # who wrote what.
    if ([string]::IsNullOrWhiteSpace($AttributionMode) -or $AttributionMode -cne 'exact-turn') { return }
    $paths = @(@($ChangedPaths) | Where-Object { -not [string]::IsNullOrEmpty([string]$_) })
    if ($paths.Count -eq 0) { return }
    $reviewPaths =@($paths | ForEach-Object { Get-SpecrewReviewRecordPathMatch -Path $_ } | Where-Object { $null -ne $_ })
    $wroteSource = @($paths | Where-Object { Test-SpecrewReviewAuthorshipSourcePath -Path $_ }).Count -gt 0
    if ($reviewPaths.Count -eq 0 -and -not $wroteSource) { return }

    try {
        $statePath = Get-SpecrewReviewAuthorshipPath -ProjectRoot $ProjectRoot
        $stateDir = Split-Path -Parent $statePath
        if (-not (Test-Path -LiteralPath $stateDir -PathType Container)) {
            New-Item -ItemType Directory -Path $stateDir -Force -ErrorAction Stop | Out-Null
        }
        $state = $null
        if (Test-Path -LiteralPath $statePath -PathType Leaf) {
            try { $state = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 12 } catch { $state = $null }
        }
        $records = [ordered]@{}
        $sourceSessions = [ordered]@{}
        if ($null -ne $state) {
            if ($state.PSObject.Properties['records'] -and $null -ne $state.records) {
                foreach ($prop in $state.records.PSObject.Properties) { $records[$prop.Name] = $prop.Value }
            }
            if ($state.PSObject.Properties['source_sessions'] -and $null -ne $state.source_sessions) {
                foreach ($prop in $state.source_sessions.PSObject.Properties) { $sourceSessions[$prop.Name] = $prop.Value }
            }
        }
        # A SORTABLE UTC DIGIT STAMP, not ISO-8601, and not by preference. ConvertFrom-Json parses an
        # ISO string into a LOCAL [datetime], so a round-trip through this file rewrote '...+00:00'
        # as '...+03:00' - and the ordering rule then compared 13:07+03:00 against 10:07+00:00 and
        # read a later source write as an earlier one, turning an independent record into an
        # implementing one. Digits are never date-converted, and lexicographic order is
        # chronological order. Found by reading the file the writer produced, not the writer.
        $observedAt = [DateTimeOffset]::UtcNow.ToString('yyyyMMddHHmmssfffffff')
        $safeHost = if ([string]::IsNullOrWhiteSpace($HostKind)) { 'unknown' } else { ([string]$HostKind).ToLowerInvariant() }
        $owner = '{0}|{1}' -f $safeHost, $SessionId

        if ($wroteSource) {
            $existing = if ($sourceSessions.Contains($owner)) { $sourceSessions[$owner] } else { $null }
            $first = if ($null -ne $existing -and $existing.PSObject.Properties['first_observed_at']) { [string]$existing.first_observed_at } else { $observedAt }
            $sourceSessions[$owner] = [ordered]@{ first_observed_at = $first; last_observed_at = $observedAt }
        }
        # NO DEDUP HERE ON PURPOSE. These are PATHS, and Sort-Object -Unique folds both case and
        # culture - so on a case-sensitive volume two genuinely different records would collapse
        # into one. The permanent path-identity class guard caught the first spelling of this line.
        # A repeat is harmless: the body is idempotent per owner, so the same path twice in one
        # turn just refreshes last_observed_at.
        foreach ($reviewPath in $reviewPaths) {
            $writers = [System.Collections.Generic.List[object]]::new()
            if ($records.Contains($reviewPath) -and $null -ne $records[$reviewPath] -and
                $records[$reviewPath].PSObject.Properties['writers']) {
                foreach ($w in @($records[$reviewPath].writers)) { if ($null -ne $w) { [void]$writers.Add($w) } }
            }
            $already = @($writers | Where-Object { [string]$_.owner -ceq $owner })
            if ($already.Count -gt 0) {
                foreach ($w in $already) { $w.last_observed_at = $observedAt }
            }
            else {
                [void]$writers.Add([ordered]@{ owner = $owner; host = $safeHost; session_id = [string]$SessionId; first_observed_at = $observedAt; last_observed_at = $observedAt })
            }
            $records[$reviewPath] = [ordered]@{ writers = @($writers) }
        }

        $payload = [ordered]@{ schema_version = '1.0'; records = $records; source_sessions = $sourceSessions } |
            ConvertTo-Json -Depth 12
        [IO.File]::WriteAllText($statePath, ($payload + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    }
    catch { return }
}

function Get-SpecrewReviewAuthorship {
    # THE RULE, stated here rather than left to a reader's inference, because this is the field a
    # future reader will lean on:
    #
    #   implementing-session  - the same (host, session) that wrote this review record was ALSO
    #                           observed writing source in this project, at or before the write.
    #                           PARTIAL authorship counts: judging one's own output is the concern,
    #                           and having written some of it is still having written it.
    #   independent-session   - a writer was observed, and no writer of this record was ever
    #                           observed writing source.
    #   unattributed          - no observation exists. An older record, another host, or a hook that
    #                           never fired. NOT the same as clean, and reported as its own state.
    #
    # A record written after a restart, by a NEW session with the same operator at the keyboard,
    # reads as `independent-session`. That is deliberate and is what the name means: session identity
    # is observable and operator identity is not, so claiming to measure the second would be the
    # assertion this whole rule exists to remove.
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][string]$ReviewPath
    )
    $unattributed = [pscustomobject]@{ state = 'unattributed'; writers = @(); implementing_writers = @() }
    $normalized = Get-SpecrewReviewRecordPathMatch -Path $ReviewPath
    if ([string]::IsNullOrWhiteSpace($normalized)) { return $unattributed }
    $statePath = Get-SpecrewReviewAuthorshipPath -ProjectRoot $ProjectRoot
    if (-not (Test-Path -LiteralPath $statePath -PathType Leaf)) { return $unattributed }
    $state = $null
    try { $state = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 12 } catch { return $unattributed }
    if ($null -eq $state -or -not $state.PSObject.Properties['records'] -or $null -eq $state.records) { return $unattributed }
    $record = $state.records.PSObject.Properties | Where-Object { $_.Name -ceq $normalized } | Select-Object -First 1
    if ($null -eq $record -or $null -eq $record.Value -or -not $record.Value.PSObject.Properties['writers']) { return $unattributed }
    $writers = @(@($record.Value.writers) | Where-Object { $null -ne $_ })
    if ($writers.Count -eq 0) { return $unattributed }

    $sourceOwners = @()
    if ($state.PSObject.Properties['source_sessions'] -and $null -ne $state.source_sessions) {
        $sourceOwners = @($state.source_sessions.PSObject.Properties | ForEach-Object {
                [pscustomobject]@{ owner = [string]$_.Name; first = [string]$_.Value.first_observed_at }
            })
    }
    $implementing = @($writers | Where-Object {
            $writer = $_
            @($sourceOwners | Where-Object {
                    $_.owner -ceq [string]$writer.owner -and
                    # "at or before the write" - source seen for the first time only AFTER this record
                    # was written cannot have been what the record judged.
                    (([string]$_.first) -le ([string]$writer.last_observed_at))
                }).Count -gt 0
        })
    $verdict = if ($implementing.Count -gt 0) { 'implementing-session' } else { 'independent-session' }
    return [pscustomobject]@{ state = $verdict; writers = @($writers); implementing_writers = @($implementing) }
}

# ---------------------------------------------------------------------------------------------------
# W34-A: THE INDEPENDENCE CLAIM IS DERIVED FROM THE STORE. THE JUDGEMENT AROUND IT IS AUTHORED.
#
# W27 established the principle - remove the decision rather than authenticate it - and the sharper
# statement of it is: remove the decision the machinery already makes, and do not delete judgement it
# cannot make. Both halves matter here.
#
# The KeyContextAI falsity was one sentence: "the independent review ran and passed against this exact
# tree". That is entirely a function of the authority store, so nobody should be writing it by hand,
# and this derives it instead.
#
# The per-task verdicts are NOT derivable and are deliberately left authored. A campaign result carries
# verdict, completion, findings, summary and examined_paths - nothing that reconstructs "T007 | FR-012,
# FR-013 | pass | named verification errors observed live on 2026-08-17: the runner named the failing
# command and the store named the exact contract violation". Generating that table from a run that
# never saw the tasks would trade a false independence claim for a false evidence table, which is the
# worse trade: it would manufacture exactly the confident-looking record this whole class is about.
#
# INTEGRITY COMES FROM RECOMPUTATION, not from trusting the writer. Anything may emit the block; the
# validator derives it again from the store and refuses a mismatch, so a hand-edited claim fails.
# ---------------------------------------------------------------------------------------------------

$script:SpecrewDerivedIndependenceOpen = '<!-- SPECREW-DERIVED-INDEPENDENT-REVIEW v1 -->'
$script:SpecrewDerivedIndependenceClose = '<!-- /SPECREW-DERIVED-INDEPENDENT-REVIEW -->'

function Test-SpecrewDerivedCoverageSourcePath {
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Path)
    return (Test-SpecrewReviewAuthorshipSourcePath -Path $Path)
}

# ---------------------------------------------------------------------------------------------------
# W51 part 3 (2026-08-24): A CLOSED ITERATION'S RECORDS ARE PRESERVED HISTORY, AND HISTORY REFUSES
# SILENT EDITS. Second live instance on the walk: a session reopened a closed iteration's review.md to
# chase a green validator, undoing the maintainer's explicit preserved-state ruling - and nothing
# noticed. The W43 shape applied: a seal written at iteration-closeout, after the records have landed,
# verified at validation, refusing on drift with the reachable paths named. Fail-open on absence -
# iterations closed before the seal existed have none, and refusing history for a check it never had
# would wedge every existing project.
#
# HONEST LIMIT, same as W43: a self-check. It catches every accidental or single-file edit - which is
# what happened - and turns a silent edit into three coordinated ones. The governed REOPEN mechanism
# (supersede) is the beta4 item this incident is the second live argument for; until it exists, the
# refusal names the paths that exist today.
# ---------------------------------------------------------------------------------------------------

# ---------------------------------------------------------------------------------------------------
# W52 (2026-08-24, maintainer ruling): EXHAUSTION IS A DECISION, NOT A CONDITION. The human must know
# when they need to replenish or authorize - and there is NO situation of no-review without the human
# saying so. Chosen absence is honest; accumulated absence is the thing this release exists to
# prevent. Two halves: a one-time decision stop when the allowance is exhausted AND source drift
# exists (the moment coverage is actually falling behind), and a standing coverage line in every
# re-entry packet, so the number climbing is its own alarm without any new interruption.
# ---------------------------------------------------------------------------------------------------

function Get-SpecrewReviewCoverageState {
    # The one coverage question, answered from the store and the tree: what was last DELIVERED, what
    # tree it covered, what product source has moved since, and how many rounds remain. Fail-open
    # everywhere - a project with no campaigns, no digest, or no loadable engine answers
    # available=$false and nothing downstream fires.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        # R1: the conformance provider's Stop-hook coverage line is advisory and passes this; nothing else does.
        [switch]$AllowCache
    )

    $state = [pscustomobject]@{
        available = $false
        campaign_id = $null
        last_delivered_run = $null
        covered_tree = $null
        current_tree = $null
        # Feature 207 iteration 003 T024 (FR-104): true only when this call built current_tree itself, never when the
        # advisory cache answered. Get-SpecrewReviewCoverageLine takes a state it is handed only with this mark.
        current_tree_built = $false
        source_drift = @()
        source_drift_count = 0
        rounds_used = $null
        budget_total = $null
        exhausted = $false
        # PRED-BETA4-051: the campaign this state was read from belongs to ONE iteration; the allowance that
        # governs the ACTIVE iteration is its own campaign's. Carried here so the label and the predicate read
        # one fact (field: the block demanded an allowance reset while its own line said the allowance was fresh).
        campaign_iteration = $null
        active_iteration = $null
        campaign_is_active = $true
        reason = 'not-evaluated'
    }
    $campaignsRoot = Join-Path $ProjectRoot '.specrew/review/authority/campaigns'
    if (-not (Test-Path -LiteralPath $campaignsRoot -PathType Container)) { $state.reason = 'no-campaigns'; return $state }

    # Latest DELIVERED run (completion complete) across campaigns - the same all-campaign walk the
    # derived-independence reader uses, keyed on DELIVERY per the W50 entitlement rule.
    #
    # Round-12 finding (DRIFT-199-I001-120): "latest" is a TIME claim, and run ids are not a
    # chronological contract - callers may mint any valid `run-[a-z0-9-]+` identifier, so the
    # case-sensitive lexicographic max let an older `run-z...` permanently outrank every newer
    # timestamped delivery and answer the coverage question with the wrong covered tree and the
    # wrong campaign's meter. Order by the result fact's own ended_at; an unparseable or absent
    # stamp sorts before every parseable one, and the ordinal run id is only the deterministic
    # tie-breaker.
    $delivered = $null
    $deliveredEnded = [System.DateTimeOffset]::MinValue
    # 202 T011 (FR-026, SC-009; B4F-109): only the RESOLVED feature's campaigns (cmp-<feature>-iNNN). The all-campaign
    # walk showed 199's campaign on 202's clarify stop: a closed feature's review answered the new feature's coverage
    # question. With no feature resolved, every campaign is read, as before.
    $coverageFeature = ''
    try { $coverageFeature = Resolve-SpecrewActiveFeatureRef -ProjectRoot $ProjectRoot } catch { $coverageFeature = '' }
    foreach ($campaign in @(Get-ChildItem -LiteralPath $campaignsRoot -Directory -ErrorAction SilentlyContinue)) {
        if (-not [string]::IsNullOrWhiteSpace($coverageFeature) -and -not $campaign.Name.StartsWith(('cmp-{0}-i' -f $coverageFeature), [StringComparison]::Ordinal)) { continue }
        $runsRoot = Join-Path $campaign.FullName 'runs'
        if (-not (Test-Path -LiteralPath $runsRoot -PathType Container)) { continue }
        foreach ($run in @(Get-ChildItem -LiteralPath $runsRoot -Directory -ErrorAction SilentlyContinue)) {
            $resultPath = Join-Path $run.FullName 'result.json'
            if (-not (Test-Path -LiteralPath $resultPath -PathType Leaf)) { continue }
            $result = $null
            try { $result = Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 20 } catch { continue }
            if ($null -eq $result -or [string]$result.completion -cne 'complete') { continue }
            $resultEnded = [System.DateTimeOffset]::MinValue
            # ConvertFrom-Json hands ended_at back as a [datetime]: read it as that instant, not through a [string]
            # cast that drops the fraction and so ties two results that ended in the same second.
            $endedValue = if ($result.PSObject.Properties['ended_at']) { $result.ended_at } else { $null }
            if ($endedValue -is [datetime] -or $endedValue -is [System.DateTimeOffset]) { $resultEnded = [System.DateTimeOffset]$endedValue }
            elseif (-not [string]::IsNullOrWhiteSpace([string]$endedValue)) {
                $parsedEnded = [System.DateTimeOffset]::MinValue
                if ([System.DateTimeOffset]::TryParse([string]$endedValue, [cultureinfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::None, [ref]$parsedEnded)) { $resultEnded = $parsedEnded }
            }
            $newer = ($null -eq $delivered) -or ($resultEnded -gt $deliveredEnded) -or
                (($resultEnded -eq $deliveredEnded) -and ([string]::CompareOrdinal([string]$result.run_id, [string]$delivered.run_id) -gt 0))
            if ($newer) { $delivered = $result; $deliveredEnded = $resultEnded }
        }
    }
    if ($null -eq $delivered) { $state.reason = 'no-delivered-review'; return $state }
    $state.last_delivered_run = [string]$delivered.run_id
    $state.covered_tree = [string]$delivered.target_digest
    $state.campaign_id = [string]$delivered.campaign_id

    # Source drift since the covered tree, on the ONE refined classification (machinery-aware,
    # execution-records-quiet, standard-artifacts-stale).
    if (-not (Get-Command -Name 'Get-ContinuousCoReviewReviewedStateDigest' -ErrorAction SilentlyContinue)) {
        $digestHelper = $null
        $engineInternal = Get-SpecrewEngineInternalRoot -ProjectRoot $ProjectRoot
        if ($engineInternal) { $digestHelper = Join-Path $engineInternal 'continuous-co-review/reviewed-state-digest.ps1' }
        if ($digestHelper -and (Test-Path -LiteralPath $digestHelper -PathType Leaf)) { try { . $digestHelper } catch { $null = $_ } }
    }
    if (Get-Command -Name 'Get-ContinuousCoReviewReviewedStateDigest' -ErrorAction SilentlyContinue) {
        try {
            $digest = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $ProjectRoot -AllowCache:$AllowCache
            if ($null -ne $digest -and [bool]$digest.ok) {
                $state.current_tree = [string]$digest.tree_id
                $builtMark = $digest.PSObject.Properties['built_by_this_call']
                $state.current_tree_built = ($null -ne $builtMark -and $builtMark.Value -is [bool] -and $builtMark.Value)
            }
            if ($null -ne $digest -and [bool]$digest.ok -and -not [string]::IsNullOrWhiteSpace([string]$state.covered_tree)) {
                $drift = Get-SpecrewReviewedTreeSourceDrift -ProjectRoot $ProjectRoot -CitedTreeId $state.covered_tree -CurrentTreeId ([string]$digest.tree_id)
                if ([bool]$drift.comparable) {
                    $state.source_drift = @($drift.source)
                    $state.source_drift_count = @($drift.source).Count
                }
            }
        }
        catch { $null = $_ }
    }

    # Rounds remaining, from the ONE production counter - never a parallel reimplementation. The
    # engine ladder-loads from the project's own deployed bundle (or this repository's source).
    if (-not (Get-Command -Name 'Get-ReviewCampaignRoundBudgetState' -ErrorAction SilentlyContinue)) {
        $engineLoad = $null
        $engineInternal = Get-SpecrewEngineInternalRoot -ProjectRoot $ProjectRoot
        if ($engineInternal) { $engineLoad = Join-Path $engineInternal 'continuous-co-review/_load.ps1' }
        if ($engineLoad -and (Test-Path -LiteralPath $engineLoad -PathType Leaf)) { try { . $engineLoad } catch { $null = $_ } }
    }
    if (Get-Command -Name 'Get-ReviewCampaignRoundBudgetState' -ErrorAction SilentlyContinue) {
        try {
            $budget = Get-ReviewCampaignRoundBudgetState -StoreRoot (Join-Path $ProjectRoot '.specrew/review/authority') `
                -CampaignId $state.campaign_id -RepoRoot $ProjectRoot
            $state.rounds_used = [int]$budget.rounds_used
            $state.budget_total = [int]$budget.budget_total
            $state.exhausted = [bool]$budget.budget_exhausted
        }
        catch { $null = $_ }
    }
    # PRED-BETA4-051: a delivered review's campaign belongs to one iteration (`…-i<NNN>`). When the active
    # iteration is a different one, the counter above is the PREVIOUS campaign's, and the active iteration's
    # allowance is fresh - so `exhausted` is false here, and the coverage-decision stop does not fire on a
    # budget the human cannot be asked to reset (they did, twice, on the router-skill project: two inert
    # reset facts on the new campaign and one unspent capture). The rounds figures stay the delivered
    # campaign's, and the line says whose they are.
    $campaignIteration = if ([string]$state.campaign_id -match '-i(?<n>\d+)$') { [string]$Matches['n'] } else { '' }
    $activeIteration = ''
    try {
        $ctxPath = Join-Path $ProjectRoot '.specrew/start-context.json'
        if (Test-Path -LiteralPath $ctxPath -PathType Leaf) {
            $ctx = Get-Content -LiteralPath $ctxPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $ss = $ctx.PSObject.Properties['session_state']
            if ($null -ne $ss -and $null -ne $ss.Value -and $null -ne $ss.Value.PSObject.Properties['iteration_number']) {
                $activeIteration = [string]$ss.Value.iteration_number
            }
        }
    }
    catch { $activeIteration = '' }
    $state.campaign_iteration = $(if ([string]::IsNullOrWhiteSpace($campaignIteration)) { $null } else { $campaignIteration })
    $state.active_iteration = $(if ([string]::IsNullOrWhiteSpace($activeIteration)) { $null } else { $activeIteration })
    if (-not [string]::IsNullOrWhiteSpace($campaignIteration) -and -not [string]::IsNullOrWhiteSpace($activeIteration) -and
        $campaignIteration.TrimStart('0') -ne $activeIteration.TrimStart('0')) {
        $state.campaign_is_active = $false
        $state.exhausted = $false
    }
    $state.available = $true
    $state.reason = 'evaluated'
    return $state
}

function Get-SpecrewReviewCoverageLine {
    # W52 part 2: THE STANDING COVERAGE LINE, one sentence for every re-entry packet. The human sees
    # coverage drift at every stop they already read; the number climbing is its own alarm.
    # Deviation from the ruling's wording, stated: it counts source FILES changed, not commits - the
    # covered identity is a digest TREE, which has no commit ancestry to count along.
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        # Feature 207 iteration 003 T024 (FR-104): the state this same hook run has already read for this project. Building
        # the reviewed tree is the slow part, so it is taken over, but only when that run built the tree itself: a packet's
        # line never comes from a cached tree. Any other state is as if none had been given.
        [AllowNull()]$CoverageState
    )
    $state = $null
    if ($null -ne $CoverageState) {
        $availableMark = $CoverageState.PSObject.Properties['available']
        $builtMark = $CoverageState.PSObject.Properties['current_tree_built']
        if ($null -ne $availableMark -and $availableMark.Value -is [bool] -and $availableMark.Value -and
            $null -ne $builtMark -and $builtMark.Value -is [bool] -and $builtMark.Value) { $state = $CoverageState }
    }
    if ($null -eq $state) { try { $state = Get-SpecrewReviewCoverageState -ProjectRoot $ProjectRoot } catch { return '' } }
    if ($null -eq $state -or -not [bool]$state.available) { return '' }
    # The figure in a packet's decision slot must be the figure that governs the
    # decision. The allowance is PER CAMPAIGN, and a campaign belongs to one iteration; when the active
    # iteration has no campaign of its own, this line was reporting the PREVIOUS campaign's remainder in the
    # position a reader takes the current constraint from - and it nearly produced a wrong split decision.
    #
    # Labelling only, as the maintainer's condition required: campaign_id is already in the state and the
    # active iteration is already in session_state, so nothing about WHICH campaign is selected changes -
    # only what the line SAYS about the one it found.
    $campaignId = [string]$state.campaign_id
    # PRED-BETA4-051: the distinction is the STATE's now (campaign_iteration / active_iteration /
    # campaign_is_active), read here rather than re-derived, so this line and the predicate agree by construction.
    $campaignIteration = [string]$state.campaign_iteration
    $activeIteration = [string]$state.active_iteration
    $roundsText = if ($null -ne $state.rounds_used -and $null -ne $state.budget_total) {
        $remaining = ('{0} of {1} rounds remaining' -f ([Math]::Max(0, [int]$state.budget_total - [int]$state.rounds_used)), [int]$state.budget_total)
        if (-not [bool]$state.campaign_is_active -and -not [string]::IsNullOrWhiteSpace($campaignIteration) -and -not [string]::IsNullOrWhiteSpace($activeIteration)) {
            ('{0} in campaign {1} (iteration {2}); iteration {3} has no campaign yet, so it starts with a fresh allowance' -f $remaining, $campaignId, $campaignIteration, $activeIteration)
        }
        elseif (-not [string]::IsNullOrWhiteSpace($campaignId)) {
            ('{0} in campaign {1}' -f $remaining, $campaignId)
        }
        else { $remaining }
    } else { 'rounds remaining unknown' }
    $shortTree = ([string]$state.covered_tree)
    if ($shortTree.Length -gt 8) { $shortTree = $shortTree.Substring(0, 8) }
    # Feature 207 E157: what moved, in words that never call a plan "source" nor code only a plan, and the advice when a
    # plan moved. The count is the same drift as before.
    $driftWording = $null
    try { $driftWording = Get-SpecrewReviewDriftWording -Paths @($state.source_drift) -FeatureId (Resolve-SpecrewActiveFeatureRef -ProjectRoot $ProjectRoot) } catch { $driftWording = $null }
    $countedText = if ($null -ne $driftWording) { [string]$driftWording.counted } else { '{0} source file(s)' -f [int]$state.source_drift_count }
    $line = ('Review coverage: last delivered review {0} covered tree {1}; {2} changed since; {3}.' -f `
            [string]$state.last_delivered_run, $shortTree, $countedText, $roundsText)
    if ($null -ne $driftWording -and -not [string]::IsNullOrWhiteSpace([string]$driftWording.advice)) { $line = $line + ' ' + [string]$driftWording.advice }
    return $line
}

# ---------------------------------------------------------------------------------------------------
# The chosen-absence disposition: `continue without coverage until the review phase`, the human's own
# words, recorded so the signoff gate can later distinguish deliberate deferral from nobody noticing.
# ---------------------------------------------------------------------------------------------------

function Get-SpecrewCoverageAuthorityHash {
    # Same algorithm as the bootstrap authority store's hash; defined here so the READER works in any
    # process that loads shared-governance alone (the validator), not only under the hook co-load.
    param([AllowEmptyString()][string]$Text)
    return ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes([string]$Text)))).ToLowerInvariant()
}

function Get-SpecrewCoverageDeferralRoot {
    param([Parameter(Mandatory)][string]$ProjectRoot)
    return Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) '.specrew/review/coverage-disposition'
}

function Test-SpecrewCoverageDeferralPhrase {
    [OutputType([pscustomobject])]
    param([AllowNull()][AllowEmptyString()][string]$Text)
    $r = [pscustomobject]@{ Matched = $false; Phrase = $null; Reason = $null }
    if ([string]::IsNullOrWhiteSpace($Text)) { return $r }
    $trimmed = $Text.Trim()
    if ($trimmed -match '(?is)^\s*<(?:hook_prompt\b|task-notification\b|turn_aborted\b|system-reminder\b|environment_context\b|command-name\b|local-command\b|bash-stdout\b)') { return $r }
    # W56 (DRIFT-199-I001-125) decided on the decision's OWN LINE. PRED-BETA4-022 (B4F-065) narrows
    # what may follow that line: nothing. A verdict is one line - the phrase, plus at most a same-line
    # instruction - and a message that continues into content is refused BY REASON, so the capture
    # table can disclose it. Defined locally rather than laddered from the bootstrap store, because
    # this recognizer must work when only shared-governance is loaded; the shared case matrix runs the
    # SAME cases against every copy, which is what rule 6 actually demands of a rule in more than one file.
    $parts = [regex]::new('\r\n|\n|\r').Split($trimmed, 2)
    $firstLine = $parts[0]
    $lower = (($firstLine -replace '\s+', ' ').Trim()).ToLowerInvariant()
    if ([string]::IsNullOrWhiteSpace($lower)) { return $r }
    if ($lower.EndsWith('?')) { return $r }
    $anchor = [regex]::Match($lower, '^\s*(?:(?:yes|confirmed)\s*[,;:\-]\s*)?continue\s+without\s+coverage(?:\s+until\s+the\s+review\s+phase)?\b')
    if (-not $anchor.Success) { return $r }
    if ($parts.Count -ge 2 -and -not [string]::IsNullOrWhiteSpace([string]$parts[1])) { $r.Reason = 'multi-line-refused'; return $r }
    $tail = $lower.Substring($anchor.Length)
    if (-not ([string]::IsNullOrWhiteSpace($tail) -or $tail -match '^\s*[-,.;:]')) { return $r }
    # W56: this copy never had the round-14 deferral scan at all - found by running the shared matrix
    # against all three recognizers rather than against the two the finding named. A deferred
    # disposition ("continue without coverage, once the walk finishes") must not silence the
    # coverage stop before the human's stated condition holds.
    # Co-review round 7 (iteration 002 of 202): every condition the shared guard names, not six of them. 'continue without
    # coverage until the review phase, provided the security checks pass' was saved at once. The shared guard is used when
    # it is loaded; this recognizer must also work alone, so the same words stand here as its fallback, and the shared
    # matrix runs every one of them against every recognizer.
    $conditional = if (Get-Command Test-SpecrewConditionalDeferralClause -ErrorAction SilentlyContinue) { Test-SpecrewConditionalDeferralClause -Text $tail }
    else { $tail -match '\b(?:later|after|once|when|unless|if|provided|providing|assuming|contingent|subject\s+to|as\s+long\s+as|so\s+long\s+as|pending)\b' }
    if ($conditional) { return $r }
    if ($lower -match '^\s*(?:do\s*not|never|not)\b') { return $r }
    # Round-16 (DRIFT-199-I001-126): a reversal AFTER the anchor is the same refusal as one before
    # it. The negation check was anchored to the start of the utterance and could not see
    # "..., but do not run it" - which minted authority against the human's explicit refusal.
    if ($tail -match "\b(?:do\s*not|don''t|dont|never|not\s+yet|no\s+longer|cancel|withdraw|revoke|rescind|retract|hold\s+off|stand\s+down|stop|abort|scratch\s+that|never\s+mind|nevermind|actually\s+(?:stop|no|not)|disregard|ignore\s+that)\b") { return $r }
    $r.Matched = $true; $r.Phrase = $trimmed
    return $r
}

function Write-SpecrewCoverageDeferralAuthorization {
    # SPECREW-AUTHORITY-CONTROL: coverage-deferral
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][string]$Response,
        [AllowNull()][string]$HostKind,
        [AllowNull()][string]$SourceEvent,
        # 203 T004 (FR-021): the typed act's identity; a later deferral supersedes the held one with a recorded fact.
        [AllowNull()][string]$TurnIdentity,
        [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o'))
    )
    if (-not (Get-Command -Name 'ConvertTo-SpecrewHumanAuthoritySourceEvent' -ErrorAction SilentlyContinue)) { return $null }
    $event = ConvertTo-SpecrewHumanAuthoritySourceEvent -SourceEvent $SourceEvent
    $evidenceSource = 'hook-captured-user-prompt'
    if ($null -eq $event) {
        if (([string]$SourceEvent).Trim().ToLowerInvariant() -in @('stop', 'stop-transcript')) { $event = 'Stop'; $evidenceSource = 'hook-captured-from-transcript' }
        else { return $null }
    }
    $recognized = Test-SpecrewCoverageDeferralPhrase -Text $Response
    if (-not [bool]$recognized.Matched) { return $null }
    $root = Get-SpecrewCoverageDeferralRoot -ProjectRoot $ProjectRoot
    [IO.Directory]::CreateDirectory($root) | Out-Null
    $path = Join-Path $root 'coverage-deferral.json'
    $coverage = $null
    try { $coverage = Get-SpecrewReviewCoverageState -ProjectRoot $ProjectRoot } catch { $coverage = $null }
    $fact = [pscustomobject][ordered]@{
        schema_version = '1.0'; fact_type = 'coverage-deferral'; authority_kind = 'human'
        authorized_by = 'unattributed-human'; verdict_text = [string]$recognized.Phrase
        response_hash = Get-SpecrewCoverageAuthorityHash -Text ([string]$recognized.Phrase)
        evidence_source = $evidenceSource; source_event = $event; host_kind = [string]$HostKind
        campaign_id = $(if ($null -ne $coverage) { [string]$coverage.campaign_id } else { '' })
        covered_tree_at_deferral = $(if ($null -ne $coverage) { [string]$coverage.covered_tree } else { '' })
        # Round-12 finding (DRIFT-199-I001-120): the tree the human actually SAW when they deferred -
        # the identity later drift is measured against, so one deferral cannot silently cover work
        # that came after it.
        current_tree_at_deferral = $(if ($null -ne $coverage) { [string]$coverage.current_tree } else { '' })
        source_drift_at_deferral = $(if ($null -ne $coverage) { [int]$coverage.source_drift_count } else { 0 })
        observed_at = $NowUtc
        turn_identity = [string]$TurnIdentity
    }
    # 203 T004 (FR-021): the deferral used to overwrite with no record of what it replaced. With the act's identity, the
    # same message is the same act, an older one arriving late keeps the newer, and a later one journals what it retires.
    if ([IO.File]::Exists($path) -and (Get-Command Resolve-SpecrewTypedActSupersession -ErrorAction SilentlyContinue)) {
        $existing = $null
        try { $existing = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 8 -ErrorAction Stop } catch { $existing = $null }
        $succession = Resolve-SpecrewTypedActSupersession -Existing $existing -TurnIdentity $TurnIdentity -NowUtc $NowUtc `
            -JournalPath (Join-Path $root 'supersessions.jsonl') -FactType 'coverage-deferral'
        if ($succession -cin @('same-act', 'keep-newer')) { return $existing }
        if ($succession -ceq 'refused') { return $null }
    }
    $json = $fact | ConvertTo-Json -Depth 8
    if (Get-Command Write-SpecrewFileAtomic -ErrorAction SilentlyContinue) { Write-SpecrewFileAtomic -Path $path -Content $json }
    else { [IO.File]::WriteAllText($path, $json, [Text.UTF8Encoding]::new($false)) }
    # W54: the human typed it in the chat, so any standing picker diagnosis is now history.
    if (Get-Command Clear-SpecrewQuestionUiPhraseObservation -ErrorAction SilentlyContinue) {
        Clear-SpecrewQuestionUiPhraseObservation -ProjectRoot $ProjectRoot
    }
    return $fact
}

function Get-SpecrewDecisionDeferredItem {
    # Feature 207 E187c: the item a defer entry defers, as its `- **Deferred Item**:` line names it (`task T002`, `requirement
    # FR-002`, `hardening <concern>`, `finding <id>`); '' for an entry written before entries named their item.
    [OutputType([string])]
    param([AllowNull()]$Entry)
    if ($null -eq $Entry -or -not $Entry.PSObject.Properties['RawText']) { return '' }
    if ([string]$Entry.RawText -match '(?m)^\s*-\s+\*\*Deferred Item\*\*:\s*(.+?)\s*$') { return $Matches[1].Trim() }
    return ''
}

function Resolve-SpecrewItemDeferralTarget {
    # Feature 207 E187c (the reviewer session's refinements 1 and 2, 00:2x local, 23 Dec): which item of which iteration a typed
    # `defer task|requirement|hardening ... to <destination>` names, or why it can be deferred by no one. The active feature's
    # newest iteration is looked in first; an item not there is looked for in the feature's other iterations: found in one, it
    # is that one, and the message names it; in several, the line is ambiguous; in none, unknown. Only an abandoned iteration
    # refuses; a complete or sealed one takes the deferral of an open item. Returns { Refusal; Detail; Feature; Iteration;
    # IterationDirectory; ItemKind; Item; Destination; Status; TasksDone }. TasksDone is true for a requirement whose tracing
    # tasks are all done (T030): it is deferred all the same, and its decision entry says so. Writes nothing.
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string]$ProjectRoot, [Parameter(Mandatory)]$Shape)
    $target = [pscustomobject]@{ Refusal = ''; Detail = ''; Feature = ''; Iteration = ''; IterationDirectory = ''; ItemKind = [string]$Shape.ItemKind; Item = [string]$Shape.Item; Destination = [string]$Shape.Destination; Status = ''; TasksDone = $false }
    $kindWord = if ($target.ItemKind -ceq 'hardening') { 'hardening concern' } else { $target.ItemKind }
    $form = Get-SpecrewItemDeferralLineForm -ItemKind $target.ItemKind
    $kept = 'Nothing you wrote is lost.'
    $root = [IO.Path]::GetFullPath($ProjectRoot)
    $feature = Resolve-SpecrewActiveFeatureRef -ProjectRoot $root
    if ([string]::IsNullOrWhiteSpace($feature)) {
        $target.Refusal = 'no-active-feature'
        $target.Detail = "Specrew could not tell which feature is active here, so nothing was deferred. $kept Ask the crew to open the feature, then type the line again."
        return $target
    }
    $target.Feature = $feature
    $iterationsRoot = Join-Path $root ('specs/{0}/iterations' -f $feature)
    $iterations = @(if ([IO.Directory]::Exists($iterationsRoot)) { [IO.Directory]::GetDirectories($iterationsRoot) | Where-Object { [IO.Path]::GetFileName($_) -match '^\d{3,}$' } | Sort-Object { [int][IO.Path]::GetFileName($_) } })
    $closedStatuses = @('done', 'complete', 'completed', 'closed', 'verified')
    # One iteration's answer: $null when the item is not there; else { Item; Destination; Status; Closed; Detail }.
    $find = {
        param([string]$IterationDirectory)
        $planPath = Join-Path $IterationDirectory 'plan.md'
        $rows = @(if ([IO.File]::Exists($planPath)) { Get-MarkdownSectionTable -Lines @(Get-MarkdownContent -Path $planPath) -Heading 'Tasks' })
        $ledger = Get-SpecrewLedgerTaskStatuses -IterationDirectory $IterationDirectory
        $statusOf = { param($Row)
            $id = Normalize-MarkdownCell ([string]$Row.Task)
            $key = @($ledger.Keys | Where-Object { [string]$_ -eq $id } | Select-Object -First 1)
            if ($key.Count -gt 0) { return ([string]$ledger[$key[0]]).Trim().ToLowerInvariant() }
            return (Normalize-MarkdownCell ([string](Get-ObjectPropertyString -InputObject $Row -PropertyNames @('Status')))).ToLowerInvariant() }
        switch ($target.ItemKind) {
            'task' {
                $row = @($rows | Where-Object { (Normalize-MarkdownCell ([string]$_.Task)) -eq $target.Item } | Select-Object -First 1)
                if ($row.Count -eq 0) { return $null }
                $status = & $statusOf $row[0]
                return [pscustomobject]@{ Item = (Normalize-MarkdownCell ([string]$row[0].Task)); Destination = $target.Destination; Status = $status; Closed = ($status -in $closedStatuses)
                    Detail = ("task {0} is already done, so there is nothing to defer. $kept" -f (Normalize-MarkdownCell ([string]$row[0].Task))) }
            }
            'requirement' {
                $pattern = '(?i)(?<![A-Za-z0-9-])' + [regex]::Escape($target.Item) + '(?![A-Za-z0-9])'
                $tracing = @($rows | Where-Object { (Get-ObjectPropertyString -InputObject $_ -PropertyNames @('Requirement', 'Requirements')) -match $pattern })
                if ($tracing.Count -eq 0) { return $null }
                $statuses = @($tracing | ForEach-Object { & $statusOf $_ })
                # Feature 207 iteration 002 T030 (FR-080): A REQUIREMENT WHOSE TASKS ARE ALL DONE CAN STILL BE DEFERRED. It was
                # refused as closed, "there is nothing to defer". A review finds a gap in a requirement whose tasks are
                # done as an ordinary outcome, and the governance check then asks the human for exactly this line: the
                # check asked for what the capture refused, and the iteration could not close. A done task and an
                # addressed hardening concern are still refused; a requirement is not closed by its tasks.
                return [pscustomobject]@{ Item = $target.Item.ToUpperInvariant(); Destination = $target.Destination; Status = ($statuses -join ','); Closed = $false
                    TasksDone = (@($statuses | Where-Object { $_ -notin $closedStatuses }).Count -eq 0); Detail = '' }
            }
            default {
                $gatePath = Join-Path $IterationDirectory 'quality/hardening-gate.md'
                if (-not [IO.File]::Exists($gatePath)) { return $null }
                $rest = [string]$Shape.Rest
                foreach ($concernRow in @((Get-HardeningGateState -Path $gatePath).ConcernRows)) {
                    $name = [string]$concernRow.Concern
                    if ([string]::IsNullOrWhiteSpace($name) -or $rest.Length -le $name.Length + 4) { continue }
                    if (-not $rest.Substring(0, $name.Length).Equals($name, [StringComparison]::OrdinalIgnoreCase)) { continue }
                    if (-not $rest.Substring($name.Length).StartsWith(' to ', [StringComparison]::OrdinalIgnoreCase)) { continue }
                    $status = (Normalize-MarkdownCell ([string]$concernRow.Status)).ToLowerInvariant()
                    # Feature 207 iteration 002 T003 (FR-061, D-8): ONE DEFINITION OF OPEN. The Status cell alone said
                    # "addressed, nothing to defer" for a row the closeout refuses as open (addressed, with its runtime
                    # evidence still pending), so the human's typed line was spent for nothing. A row whose Status reads
                    # closed is closed here only when the closeout's own test does not call it open.
                    # A read of that test that fails falls to the looser side: the addressed row stays deferrable. The other
                    # way spent the human's typed line with "nothing to defer" and no word that the read had failed; a
                    # deferral recorded for a row that proves closed changes no row and costs one ledger entry. A
                    # not-applicable row is closed for the closeout whatever its evidence cells say, so it is not asked.
                    $closedByStatus = ($status -in @('addressed', 'not-applicable'))
                    $openForCloseout = $false
                    if ($status -eq 'addressed') { try { $openForCloseout = [bool](Test-HardeningConcernBlocksClosure -Concern $concernRow -ProjectRoot $root) } catch { $openForCloseout = $true } }
                    return [pscustomobject]@{ Item = $name; Destination = $rest.Substring($name.Length + 4).Trim(); Status = $status; Closed = ($closedByStatus -and -not $openForCloseout)
                        Detail = ("hardening concern '{0}' is already addressed or not applicable (its status is {1}), so there is nothing to defer. $kept" -f $name, $status) }
                }
                return $null
            }
        }
    }
    $hit = $null; $hitDirectory = $null
    if ($iterations.Count -gt 0) {
        $active = $iterations[-1]
        $hit = & $find $active
        if ($null -ne $hit) { $hitDirectory = $active }
        else {
            $elsewhere = @(foreach ($directory in @($iterations | Select-Object -SkipLast 1)) { $answer = & $find $directory; if ($null -ne $answer) { [pscustomobject]@{ Directory = $directory; Answer = $answer } } })
            # T030: the requirement's tasks are only in earlier iterations and all done there. Nothing is open in those
            # iterations; the gap was found by the active iteration's review, and its governance check reads only its own
            # iteration's entries. The deferral is of the active iteration.
            $doneElsewhere = ($target.ItemKind -ceq 'requirement' -and $elsewhere.Count -gt 0 -and
                @($elsewhere | Where-Object { -not ($_.Answer.PSObject.Properties['TasksDone'] -and [bool]$_.Answer.TasksDone) }).Count -eq 0)
            if ($doneElsewhere) {
                $hit = [pscustomobject]@{ Item = [string]$elsewhere[0].Answer.Item; Destination = $target.Destination; Status = (@($elsewhere | ForEach-Object { [string]$_.Answer.Status }) -join ','); Closed = $false; TasksDone = $true; Detail = '' }
                $hitDirectory = $active
            }
            elseif ($elsewhere.Count -gt 1) {
                $names = @($elsewhere | ForEach-Object { [IO.Path]::GetFileName($_.Directory) })
                $target.Refusal = 'ambiguous-item'
                $target.Detail = ("{0} {1} is in iterations {2} of feature {3}, and not in the active iteration {4}, so Specrew cannot tell which one you mean, and nothing was deferred. $kept This line defers an item of the active iteration, or one found in exactly one other iteration." -f $kindWord, $target.Item, (($names[0..($names.Count - 2)] -join ', ') + ' and ' + $names[-1]), $feature, [IO.Path]::GetFileName($active))
                return $target
            }
            if (-not $doneElsewhere -and $elsewhere.Count -eq 1) { $hit = $elsewhere[0].Answer; $hitDirectory = $elsewhere[0].Directory }
        }
        # A requirement no task traces yet is deferred from the active iteration when the spec names it.
        if ($null -eq $hit -and $target.ItemKind -ceq 'requirement') {
            $specPath = Join-Path $root ('specs/{0}/spec.md' -f $feature)
            if ([IO.File]::Exists($specPath) -and [IO.File]::ReadAllText($specPath) -match ('(?i)(?<![A-Za-z0-9-])' + [regex]::Escape($target.Item) + '(?![A-Za-z0-9])')) {
                $hit = [pscustomobject]@{ Item = $target.Item.ToUpperInvariant(); Destination = $target.Destination; Status = ''; Closed = $false; Detail = '' }
                $hitDirectory = $active
            }
        }
    }
    if ($null -eq $hit) {
        $target.Refusal = 'unknown-item'
        $what = if ($target.ItemKind -ceq 'hardening') { [string]$Shape.Rest } else { $target.Item }
        $target.Detail = ("no {0} '{1}' is in feature {2}'s iterations, so nothing was deferred. $kept Check the name, then type the line again: '{3}'." -f $kindWord, $what, $feature, $form)
        return $target
    }
    $target.Item = [string]$hit.Item; $target.Destination = [string]$hit.Destination; $target.Status = [string]$hit.Status
    $target.TasksDone = [bool]($hit.PSObject.Properties['TasksDone'] -and [bool]$hit.TasksDone)
    $target.IterationDirectory = $hitDirectory; $target.Iteration = [IO.Path]::GetFileName($hitDirectory)
    if ((Get-SpecrewIterationStatusValue -StatePath (Join-Path $hitDirectory 'state.md')) -match '^abandoned\b') {
        $target.Refusal = 'iteration-closed'
        $target.Detail = ("iteration {0} of feature {1} was abandoned, so nothing in it can be deferred. $kept" -f $target.Iteration, $feature)
        return $target
    }
    if ([bool]$hit.Closed) { $target.Refusal = 'item-closed'; $target.Detail = [string]$hit.Detail; return $target }
    return $target
}

function Test-SpecrewReviewRoundRunning {
    # Feature 207 E187c: is a review round of this iteration running now? A run holds its campaign's claim from launch to its
    # end (review-authority-store.ps1, Request-ReviewAuthorityClaim): the newest generation of a target's claims holds one
    # 'held' fact and no released or abandoned one. Read from the files, because the hooks do not load the review modules.
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$ProjectRoot, [Parameter(Mandatory)][string]$CampaignId)
    $claimsRoot = Join-Path ([IO.Path]::GetFullPath($ProjectRoot)) ('.specrew/review/authority/campaigns/{0}/claims' -f $CampaignId)
    if (-not [IO.Directory]::Exists($claimsRoot)) { return $false }
    foreach ($lineage in [IO.Directory]::GetDirectories($claimsRoot)) {
        $byGeneration = @{}
        foreach ($file in [IO.Directory]::GetFiles($lineage, '*.json')) {
            $fact = $null
            try { $fact = [IO.File]::ReadAllText($file) | ConvertFrom-Json -ErrorAction Stop } catch { continue }
            $generation = 0
            if ($fact.PSObject.Properties['generation']) { $generation = [int]$fact.generation }
            if (-not $byGeneration.ContainsKey($generation)) { $byGeneration[$generation] = [System.Collections.Generic.List[string]]::new() }
            $byGeneration[$generation].Add($(if ($fact.PSObject.Properties['disposition']) { [string]$fact.disposition } else { '' })) | Out-Null
        }
        if ($byGeneration.Count -eq 0) { continue }
        $newest = @($byGeneration[(@($byGeneration.Keys) | Sort-Object -Descending | Select-Object -First 1)])
        if (@($newest | Where-Object { $_ -ceq 'held' }).Count -gt 0 -and @($newest | Where-Object { $_ -in @('released', 'abandoned') }).Count -eq 0) { return $true }
    }
    return $false
}

function Get-SpecrewItemDeferralOccurrenceHash {
    # Feature 207 E212: the identity of one typed item deferral, the same value as the bootstrap store's
    # Get-SpecrewItemDeferralOccurrence (the feature, iteration, item kind and id, typed turn and text, hashed). Written out
    # here because the capture writer below may run beside an older copy of that module; a test holds the two equal.
    param([AllowEmptyString()][string]$Feature, [AllowEmptyString()][string]$Iteration, [AllowEmptyString()][string]$ItemKind,
        [AllowEmptyString()][string]$Item, [AllowEmptyString()][string]$TurnIdentity, [AllowEmptyString()][string]$ResponseHash)
    $text = @('item-deferral', $Feature, $Iteration, $ItemKind, $Item, $TurnIdentity, $ResponseHash) -join "`n"
    return ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text)))).ToLowerInvariant()
}

function Write-SpecrewItemDeferralAuthorization {
    # SPECREW-AUTHORITY-CONTROL: item-deferral
    # Feature 207 E187c (the user's decision, relayed by the reviewer session at 23:08 local, 22 Dec; the forms approved by the
    # user word for word, relayed 00:2x local, 23 Dec): THE HUMAN'S TYPED DEFERRAL OF A TASK, A REQUIREMENT OR A HARDENING
    # CONCERN. E187a left the guarded writer as the only way to a defer entry, and it took only a typed review-stop line, so
    # nothing but a finding could be deferred at all. This captures `defer task|requirement|hardening ... to <destination>`
    # after checking the item against the plan, as an item-deferral fact in the authority store. The turn end writes the
    # decisions entry from it through the guarded writer, once the sender of the message can be checked
    # (Invoke-SpecrewItemDeferralLanding). A line that cannot defer its item records nothing and is said at the human's next
    # message, with why and the line form. Returns the fact, or $null.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][string]$Response,
        [AllowNull()][string]$HostKind,
        [AllowNull()][string]$SourceEvent,
        [AllowNull()][string]$TurnIdentity,
        [string]$NowUtc = ([DateTimeOffset]::UtcNow.ToString('o'))
    )
    foreach ($needed in @('Get-SpecrewItemDeferralShape', 'Get-SpecrewItemDeferralRoot', 'Get-SpecrewIterationCampaignId', 'Get-SpecrewHumanAuthorityHash', 'Write-SpecrewAuthorityNotRecordedReport')) {
        if (-not (Get-Command $needed -ErrorAction SilentlyContinue)) { throw "the human authority store is not loaded ($needed)" }
    }
    if (-not (Get-Command -Name 'ConvertTo-SpecrewHumanAuthoritySourceEvent' -ErrorAction SilentlyContinue)) { return $null }
    $event = ConvertTo-SpecrewHumanAuthoritySourceEvent -SourceEvent $SourceEvent
    $evidenceSource = 'hook-captured-user-prompt'
    if ($null -eq $event) {
        if (([string]$SourceEvent).Trim().ToLowerInvariant() -in @('stop', 'stop-transcript')) { $event = 'Stop'; $evidenceSource = 'hook-captured-from-transcript' }
        else { return $null }
    }
    $shape = Get-SpecrewItemDeferralShape -Text $Response
    if ($null -eq $shape -or [string]::IsNullOrWhiteSpace([string]$shape.Destination)) { return $null }
    $typed = $Response.Trim()
    $hash = Get-SpecrewHumanAuthorityHash -Text $typed
    $root = [IO.Path]::GetFullPath($ProjectRoot)
    $store = Get-SpecrewItemDeferralRoot -ProjectRoot $root
    $refusal = ''; $detail = ''
    $target = Resolve-SpecrewItemDeferralTarget -ProjectRoot $root -Shape $shape
    if (-not [string]::IsNullOrWhiteSpace([string]$target.Refusal)) { $refusal = [string]$target.Refusal; $detail = [string]$target.Detail }
    else {
        $label = '{0} {1}' -f $target.ItemKind, $target.Item
        # Feature 207 E212: this occurrence's identity and its capture file. Its own earlier capture (the same turn captured
        # again) and its own landed entry are not 'already deferred'.
        $occurrence = Get-SpecrewItemDeferralOccurrenceHash -Feature ([string]$target.Feature) -Iteration ([string]$target.Iteration) -ItemKind ([string]$target.ItemKind) `
            -Item ([string]$target.Item) -TurnIdentity ([string]$TurnIdentity) -ResponseHash $hash
        $ownName = $occurrence.Substring(0, 16) + '.json'
        $ownRef = 'typed-item-deferral:' + $occurrence.Substring(0, 32)
        $kindWord = if ($target.ItemKind -ceq 'hardening') { "hardening concern '$($target.Item)'" } else { $label }
        $relativeIteration = 'specs\{0}\iterations\{1}' -f $target.Feature, $target.Iteration
        if (Test-SpecrewReviewRoundRunning -ProjectRoot $root -CampaignId (Get-SpecrewIterationCampaignId -FeatureId $target.Feature -IterationNumber $target.Iteration)) {
            $refusal = 'round-in-progress'
            $detail = ("a review round is running now for iteration {0}, and a deferral would change what it is judging, so nothing was deferred. Nothing you wrote is lost. Type the line again when the round has ended." -f $target.Iteration)
        }
        else {
            $earlier = @(Get-DecisionsLedgerEntries -ProjectRoot $root | Where-Object { (Test-SpecrewLedgerValueEquals -Value $_.Type -Expected 'defer') -and (Test-SpecrewLedgerValueEquals -Value $_.AffectedIteration -Expected $relativeIteration) -and (Test-SpecrewLedgerValueEquals -Value (Get-SpecrewDecisionDeferredItem -Entry $_) -Expected $label) -and
                    [string]$_.RawText -notmatch ('(?m)^-\s+\*\*Authorization Ref\*\*:\s*' + [regex]::Escape($ownRef) + '\s*$') } | Select-Object -First 1)
            if ($earlier.Count -gt 0) {
                $refusal = 'already-deferred'
                $detail = ("{0} is already deferred, by decision {1} in .squad/decisions.md, so nothing changed. Nothing you wrote is lost." -f $kindWord, [string]$earlier[0].DecisionId)
            }
            elseif ([IO.Directory]::Exists($store)) {
                foreach ($file in @([IO.Directory]::GetFiles($store, '*.json') | Where-Object { $_.EndsWith('.json', [StringComparison]::OrdinalIgnoreCase) })) {
                    $pending = $null
                    try { $pending = [IO.File]::ReadAllText($file) | ConvertFrom-Json -ErrorAction Stop } catch { continue }
                    if ([string]$pending.feature -ceq $target.Feature -and [string]$pending.iteration -ceq $target.Iteration -and [string]$pending.item_kind -ceq $target.ItemKind -and
                        [string]$pending.item -ieq $target.Item -and -not [string]::Equals([IO.Path]::GetFileName($file), $ownName, [StringComparison]::Ordinal)) {
                        $refusal = 'already-deferred'
                        $detail = ("{0} is already deferred, by your earlier line '{1}', so nothing changed. Nothing you wrote is lost." -f $kindWord, [string]$pending.verdict_text)
                        break
                    }
                }
            }
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($refusal)) {
        $entryKey = if ([string]::IsNullOrWhiteSpace($TurnIdentity)) { 'item-deferral-refused:' + $hash.Substring(0, 16) } else { $TurnIdentity }
        $null = Write-SpecrewAuthorityNotRecordedReport -ProjectRoot $root -Shape ([pscustomobject]@{ Kind = 'item-deferral'; Retype = $typed }) -EntryKey $entryKey `
            -HostKind $HostKind -Reason $refusal -Typed $typed -Detail $detail -NowUtc $NowUtc
        return $null
    }
    $fact = [pscustomobject][ordered]@{
        schema_version = '1.0'; fact_type = 'item-deferral'; authority_kind = 'human'; authorized_by = 'unattributed-human'
        verdict_text = $typed; response_hash = $hash
        item_kind = [string]$target.ItemKind; item = [string]$target.Item; destination = [string]$target.Destination
        item_state = $(if ([bool]$target.TasksDone) { 'tasks-done' } else { '' })
        feature = [string]$target.Feature; iteration = [string]$target.Iteration
        evidence_source = $evidenceSource; source_event = $event; host_kind = [string]$HostKind; session_id = ''
        turn_identity = [string]$TurnIdentity; observed_at = $NowUtc
    }
    [IO.Directory]::CreateDirectory($store) | Out-Null
    $path = Join-Path $store $ownName
    $temporary = $path + '.' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.tmp'
    [IO.File]::WriteAllText($temporary, ($fact | ConvertTo-Json -Depth 6), [Text.UTF8Encoding]::new($false))
    [IO.File]::Move($temporary, $path, $true)
    return $fact
}

function Test-SpecrewAuthorizationSenderForUse {
    # Feature 203 T013 (B5F-066; maintainer rulings 2026-11-12): the store readers in this file run the same check as the
    # bootstrap store's (Test-SpecrewAuthorizationRecordSender): an authorization is used only when the human typed the
    # message it came from. This file is loaded by the sync scripts without the bootstrap store, so the check is loaded on
    # demand from the engine beside this file, or the installed module. A check that cannot be loaded refuses: an
    # authorization whose sender cannot be confirmed is not used. -ReadOnly: the same answer, storing and printing nothing.
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$ProjectRoot, [AllowNull()]$Record, [AllowNull()][AllowEmptyString()][string]$Purpose, [switch]$ReadOnly)
    if (-not (Get-Command Test-SpecrewAuthorizationRecordSender -ErrorAction SilentlyContinue)) {
        # Iteration review round C, finding 1: the check is loaded through the pin-aware loader beside this file
        # (Import-SpecrewAuthorizationSenderCheck): a configured live-engine pin is its only source, and an unusable pin, or
        # a loader that cannot be found, resolves none.
        $liveEnginePath = Join-Path $PSScriptRoot 'live-engine-resolution.ps1'
        try {
            if (-not (Get-Command Import-SpecrewAuthorizationSenderCheck -ErrorAction SilentlyContinue) -and (Test-Path -LiteralPath $liveEnginePath -PathType Leaf)) { . $liveEnginePath }
            if (Get-Command Import-SpecrewAuthorizationSenderCheck -ErrorAction SilentlyContinue) { $null = Import-SpecrewAuthorizationSenderCheck -ProjectRoot $ProjectRoot }
        }
        catch { $null = $_ }
    }
    if (-not (Get-Command Test-SpecrewAuthorizationRecordSender -ErrorAction SilentlyContinue)) {
        if ($ReadOnly) { return $false }
        $what = if ([string]::IsNullOrWhiteSpace($Purpose)) { 'approval' } else { $Purpose }
        $pinned = Test-Path -LiteralPath (Join-Path $ProjectRoot '.specrew/runtime/live-engine.json') -PathType Leaf
        $text = if ($pinned) { "Specrew: this {0} was not used, because the reviewed engine this project is pinned to cannot confirm that you typed it (the pinned copy has no such check, or cannot be used). Nothing else changed. The crew can move the pin to a reviewed commit that has the check (scripts/internal/live-engine-pin.ps1); ask it to, then type the line again in the terminal session." }
        else { "Specrew: this {0} was not used, because Specrew could not load the check that confirms you typed it. Nothing else changed. Run 'specrew update' (or reinstall Specrew), then type the line again in the terminal session." }
        try { [Console]::Error.WriteLine(($text -f $what)) } catch { $null = $_ }
        return $false
    }
    if ($ReadOnly) { return [bool](Test-SpecrewAuthorizationRecordSender -ProjectRoot $ProjectRoot -Record $Record -Purpose $Purpose -ReadOnly) }
    return [bool](Test-SpecrewAuthorizationRecordSender -ProjectRoot $ProjectRoot -Record $Record -Purpose $Purpose)
}

function Get-SpecrewCoverageDeferralAuthorization {
    # The standing deferral, or $null. A deferral is SUPERSEDED by a review delivered after it - a
    # fresh delivered review resets coverage, so the old choice no longer describes the state.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ProjectRoot)
    $path = Join-Path (Get-SpecrewCoverageDeferralRoot -ProjectRoot $ProjectRoot) 'coverage-deferral.json'
    if (-not [IO.File]::Exists($path)) { return $null }
    $fact = $null
    try { $fact = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 8 -ErrorAction Stop } catch { return $null }
    foreach ($name in @('schema_version', 'fact_type', 'authority_kind', 'verdict_text', 'response_hash', 'observed_at')) {
        $property = $fact.PSObject.Properties[$name]
        if (-not $property -or [string]::IsNullOrWhiteSpace([string]$property.Value)) { return $null }
    }
    if ([string]$fact.fact_type -cne 'coverage-deferral' -or [string]$fact.authority_kind -cne 'human') { return $null }
    if ([string]$fact.response_hash -cne (Get-SpecrewCoverageAuthorityHash -Text ([string]$fact.verdict_text))) { return $null }
    if (-not [bool](Test-SpecrewCoverageDeferralPhrase -Text ([string]$fact.verdict_text)).Matched) { return $null }
    # Feature 203 T013 (B5F-066): used only when the human typed it.
    if (-not (Test-SpecrewAuthorizationSenderForUse -ProjectRoot $ProjectRoot -Record $fact -Purpose 'coverage deferral')) { return $null }
    return $fact
}

function Test-SpecrewCoverageDeferralCurrent {
    # W52's binding, made real (round-12 finding, DRIFT-199-I001-120): the human deferred the drift
    # in front of them, not all future drift. A deferral therefore holds only while (a) it was
    # recorded against the SAME delivered review the coverage state now names, and (b) NO product
    # source has moved past the tree they saw when they deferred. Records moving stays deferred -
    # coverage is about source, on W51's one classification. Anything unverifiable - a fact without
    # the deferral tree, a state without the current tree, an incomparable diff - re-arms the stop,
    # because the human re-decides with one typed phrase and silence-by-default is the class W52
    # exists to prevent.
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [AllowNull()]$Deferral,
        [AllowNull()]$CoverageState
    )
    if ($null -eq $Deferral -or $null -eq $CoverageState) { return $false }
    if ([string]$Deferral.covered_tree_at_deferral -cne [string]$CoverageState.covered_tree) { return $false }
    $deferralTree = if ($Deferral.PSObject.Properties['current_tree_at_deferral']) { [string]$Deferral.current_tree_at_deferral } else { '' }
    if ([string]::IsNullOrWhiteSpace($deferralTree)) { return $false }
    $currentTree = if ($CoverageState.PSObject.Properties['current_tree']) { [string]$CoverageState.current_tree } else { '' }
    if ([string]::IsNullOrWhiteSpace($currentTree)) { return $false }
    if ($deferralTree -ceq $currentTree) { return $true }
    $since = $null
    try { $since = Get-SpecrewReviewedTreeSourceDrift -ProjectRoot $ProjectRoot -CitedTreeId $deferralTree -CurrentTreeId $currentTree } catch { return $false }
    return ($null -ne $since -and [bool]$since.comparable -and @($since.source).Count -eq 0)
}

function Get-SpecrewIterationSealPath {
    param([Parameter(Mandatory)][string]$IterationDirectory)
    return Join-Path $IterationDirectory '.specrew-iteration-seal.json'
}

function Get-SpecrewIterationSealManifest {
    # Line-ending-normalised hashes (the W43 lesson, learned once already: a CRLF/LF checkout
    # difference must never read as tampering). Files with a NUL byte hash whole.
    param([Parameter(Mandatory)][string]$IterationDirectory)
    $root = (Resolve-Path -LiteralPath $IterationDirectory -ErrorAction Stop).Path
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $entries = [System.Collections.Generic.List[object]]::new()
        $files = @(Get-ChildItem -LiteralPath $root -File -Recurse -Force -ErrorAction Stop |
                Where-Object { $_.Name -cne '.specrew-iteration-seal.json' } |
                Sort-Object { ([IO.Path]::GetRelativePath($root, $_.FullName)) -replace '\\', '/' })
        foreach ($file in $files) {
            $relative = ([IO.Path]::GetRelativePath($root, $file.FullName)) -replace '\\', '/'
            $bytes = [IO.File]::ReadAllBytes($file.FullName)
            if ([Array]::IndexOf($bytes, [byte]0) -lt 0) {
                $text = [Text.Encoding]::UTF8.GetString($bytes).Replace("`r`n", "`n")
                $bytes = [Text.Encoding]::UTF8.GetBytes($text)
            }
            $hash = ([BitConverter]::ToString($sha.ComputeHash($bytes)) -replace '-', '').ToLowerInvariant()
            [void]$entries.Add([pscustomobject][ordered]@{ path = $relative; sha256 = $hash })
        }
        return @($entries)
    }
    finally { $sha.Dispose() }
}

function Write-SpecrewIterationSeal {
    # Written LAST at iteration-closeout, after every record has landed, so the seal describes what is
    # actually on disk - the closed truth the human's verdict accepted.
    #
    # THE RULE AROUND THE SEAL (fix 5, reversed onto beta4 on measured cost - B4F-063, three post-seal
    # writers, one illness): the seal is written at AUTHORIZATION, as the closeout verdict capture's last act
    # after its own advance, and never at arrival; an UNAUTHORIZED writer skips sealed iterations and
    # journals the skip; a human re-seals with `specrew reseal`. Sealing at arrival froze the iteration one
    # boundary early - `retro` sealed in, the verdict's `complete` then flagged as tampering, and the next
    # session's resume flagged again. The seal records WHO sealed it
    # (`source`), so the capture's seal is distinguishable from a human's re-seal.
    param(
        [Parameter(Mandatory)][string]$IterationDirectory,
        [AllowNull()][string]$Feature,
        [AllowNull()][string]$Iteration,
        [AllowNull()][string]$Source = 'iteration-closeout'
    )
    if (-not (Test-Path -LiteralPath $IterationDirectory -PathType Container)) { return $null }
    $manifest = @(Get-SpecrewIterationSealManifest -IterationDirectory $IterationDirectory)
    $payload = [ordered]@{
        schema_version = '1.0'
        feature = [string]$Feature
        iteration = [string]$Iteration
        sealed_at = ([DateTimeOffset]::UtcNow.ToString('o'))
        sealed_files = @($manifest)
        source = $(if ([string]::IsNullOrWhiteSpace($Source)) { 'iteration-closeout' } else { $Source })
    } | ConvertTo-Json -Depth 12
    $sealPath = Get-SpecrewIterationSealPath -IterationDirectory $IterationDirectory
    [IO.File]::WriteAllText($sealPath, ($payload + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    return $sealPath
}

function Test-SpecrewIterationSealed {
    # Whether an iteration directory carries a seal at all. This is the question every writer asks before
    # touching records: sealed means the human's verdict accepted what is there, and the writer is either
    # authorized to move it (and re-seals) or is not (and skips).
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$IterationDirectory)
    if ([string]::IsNullOrWhiteSpace($IterationDirectory)) { return $false }
    return (Test-Path -LiteralPath (Get-SpecrewIterationSealPath -IterationDirectory $IterationDirectory) -PathType Leaf)
}

function Add-SpecrewSealJournalEvent {
    # One row in the handover journal for every seal event a writer produces - a re-seal by an authorized
    # writer, or a skip by an unauthorized one - so "who moved a sealed iteration, and who declined to" is
    # a fact on disk rather than a reconstruction from timestamps (which is how B4F-063's three witnesses
    # had to be told apart).
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][string]$Event,
        [Parameter(Mandatory)][string]$Writer,
        [AllowNull()][string]$IterationDirectory,
        [AllowNull()][string]$Detail
    )
    try {
        $journal = Join-Path (Resolve-ProjectPath -Path $ProjectRoot) '.specrew/runtime/handover-journal.jsonl'
        $dir = Split-Path -Parent $journal
        if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        $relative = $IterationDirectory
        try { $relative = ([IO.Path]::GetRelativePath((Resolve-ProjectPath -Path $ProjectRoot), $IterationDirectory)).Replace([char]92, [char]47) } catch { $null = $_ }
        (([pscustomobject]@{ event = $Event; recorded_at = (Get-Date).ToUniversalTime().ToString('o'); writer = $Writer; iteration_directory = [string]$relative; detail = [string]$Detail } | ConvertTo-Json -Compress)) |
            Add-Content -LiteralPath $journal -Encoding UTF8
    }
    catch { $null = $_ }
}

function Invoke-SpecrewCloseoutDashboardRedraw {
    # Feature 206 T035 (FR-017, bug list item 41, design D3-a): the closeout sync draws the iteration dashboard when the
    # retro -> iteration-closeout crossing opens, before the verdict. The capture redraws it after its mirrors have
    # moved the records to complete, so the sealed snapshot shows what the verdict accepted. specrew-where.ps1 sits in
    # the module's scripts/ folder, three levels above this file in both the module and the source tree. Throws when it
    # cannot be found or fails; the caller warns and seals anyway.
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][string]$IterationDirectory,
        [AllowNull()][string]$Feature,
        [AllowNull()][string]$Iteration
    )
    $candidates = @(Join-Path (Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))) 'scripts/specrew-where.ps1')
    if (-not [string]::IsNullOrWhiteSpace($env:SPECREW_MODULE_PATH)) { $candidates += Join-Path $env:SPECREW_MODULE_PATH 'scripts/specrew-where.ps1' }
    $whereScript = @($candidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1)
    if ($whereScript.Count -eq 0) { throw 'specrew-where.ps1 was not found beside this module' }
    $whereArgs = @('-ProjectPath', $ProjectRoot, '-OutputPath', (Join-Path $IterationDirectory 'dashboard.md'), '-CaptureKind', 'iteration-closeout', '-NoColor')
    if (-not [string]::IsNullOrWhiteSpace($Feature)) { $whereArgs += @('-FeatureId', $Feature) }
    if (-not [string]::IsNullOrWhiteSpace($Iteration)) { $whereArgs += @('-IterationNumber', $Iteration) }
    & pwsh -NoProfile -ExecutionPolicy Bypass -File $whereScript[0] @whereArgs *>&1 | Out-Null
    $whereExit = $LASTEXITCODE
    $global:LASTEXITCODE = 0
    if ($whereExit -ne 0) { throw ("specrew-where exited with code {0}" -f $whereExit) }
}

function Invoke-SpecrewCloseoutSeal {
    # THE SEAL, AT AUTHORIZATION - the closeout verdict capture's LAST act, after its own advance has
    # written `complete` into state.md and plan.md. Written here and nowhere else in the lifecycle: the
    # arrival-time seal in the boundary sync is gone. What it seals is what the human's verdict accepted,
    # as it stands the moment the verdict is recorded; nothing the lifecycle itself does afterwards touches
    # it, and the next iteration's plan sync finds it intact.
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][string]$IterationDirectory,
        [AllowNull()][string]$Feature,
        [AllowNull()][string]$Iteration
    )
    if (-not (Test-Path -LiteralPath $IterationDirectory -PathType Container)) { return $null }
    $sealPath = Write-SpecrewIterationSeal -IterationDirectory $IterationDirectory -Feature $Feature -Iteration $Iteration -Source 'iteration-closeout-authorization'
    Add-SpecrewSealJournalEvent -ProjectRoot $ProjectRoot -Event 'iteration-sealed-at-authorization' -Writer 'boundary-authorization:iteration-closeout' -IterationDirectory $IterationDirectory -Detail 'sealed as the closeout verdict capture''s last act, after its advance'
    return $sealPath
}

function Test-SpecrewIterationSealIntegrity {
    # Returns drifted/missing relative paths. FAIL-OPEN on absence: an iteration closed before the
    # seal existed has none. New files ADDED after the seal are also drift - history does not grow.
    param([Parameter(Mandatory)][string]$IterationDirectory)
    $result = [pscustomobject]@{ checked = $false; drifted = @(); missing = @(); added = @(); seal = $null }
    $sealPath = Get-SpecrewIterationSealPath -IterationDirectory $IterationDirectory
    if (-not (Test-Path -LiteralPath $sealPath -PathType Leaf)) { return $result }
    $seal = $null
    try { $seal = Get-Content -LiteralPath $sealPath -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 12 }
    catch { return $result }
    if ($null -eq $seal -or -not $seal.PSObject.Properties['sealed_files']) { return $result }
    if (-not (Test-Path -LiteralPath $IterationDirectory -PathType Container)) { return $result }

    # Keyed ORDINALLY (E170, found by E156's sweep): a PowerShell hashtable folds case, so on a case-sensitive checkout a
    # case twin of a sealed file, holding its sealed bytes, overwrote that file's entry and both its change and the
    # addition went unreported. On a case-insensitive file system the two spellings are one file and one entry.
    $actual = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
    foreach ($entry in (Get-SpecrewIterationSealManifest -IterationDirectory $IterationDirectory)) { $actual[[string]$entry.path] = [string]$entry.sha256 }
    $sealed = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
    foreach ($entry in @($seal.sealed_files)) { $sealed[[string]$entry.path] = [string]$entry.sha256 }

    $drifted = [System.Collections.Generic.List[string]]::new()
    $missing = [System.Collections.Generic.List[string]]::new()
    $added = [System.Collections.Generic.List[string]]::new()
    foreach ($path in $sealed.Keys) {
        if (-not $actual.ContainsKey($path)) { [void]$missing.Add($path); continue }
        if ($actual[$path] -cne $sealed[$path]) { [void]$drifted.Add($path) }
    }
    foreach ($path in $actual.Keys) {
        if (-not $sealed.ContainsKey($path)) { [void]$added.Add($path) }
    }
    return [pscustomobject]@{ checked = $true; drifted = @($drifted); missing = @($missing); added = @($added); seal = $sealPath }
}

function Get-SpecrewCurrentBranch {
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$ProjectRoot)
    try {
        $branch = ([string](& git -C $ProjectRoot rev-parse --abbrev-ref HEAD 2>$null)).Trim()
        if ($LASTEXITCODE -ne 0 -or $branch -eq 'HEAD') { return '' }
        return $branch
    }
    catch { return '' }
}

function Test-SpecrewWorkshopControllerInFlight {
    # A feature's design workshop is in flight while its controller's agenda awaits confirmation, or is confirmed
    # with selected lenses not yet moved on - the same reading the conformance provider applies.
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$ControllerPath)
    try {
        $controller = Get-Content -LiteralPath $ControllerPath -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 10 -ErrorAction Stop
        $status = [string]$controller.agenda_status
        if ($status -eq 'pending-confirmation') { return $true }
        if ($status -ne 'confirmed') { return $false }
        $selected = @($controller.selected).Count
        $done = 0
        if ($controller.PSObject.Properties['workshop'] -and $null -ne $controller.workshop) {
            $done = @($controller.workshop.PSObject.Properties | Where-Object { $_.Value.PSObject.Properties['moved_on'] -and [bool]$_.Value.moved_on }).Count
        }
        return ($done -lt $selected)
    }
    catch { return $false }
}

function Resolve-SpecrewActiveFeature {
    # FEATURE 202 T010 (FR-017, FR-018, DA-5; B4F-105): ONE ANSWER TO "WHAT ARE WE WORKING ON". Status, orientation and
    # resume each picked the feature their own way - the dashboard fell back to the lowest-numbered feature when the
    # pointer was empty, so a project in the middle of feature 201 showed 001 (Shipped) as active. Every reader now
    # asks this one resolver, which decides in the agreed order and says which source decided:
    #   1. the work in flight: a pending decision, the active lifecycle session (unless that feature is closed), or a
    #      design workshop still open. Two different features in flight is the one case that ASKS (resolved_by
    #      'ambiguous'); a pending decision outranks the rest, because it is authority state.
    #   2. the feature pointer (.specify/feature.json), only when it was written for the current branch;
    #   3. the branch name, as a hint only, when specs/<branch>/ exists;
    #   4. a pointer from before pointers recorded their branch, labelled as such.
    # "The branch is not the feature" (the DA-5 correction): 199 ran on branch 201-first-run-experience, so the branch
    # is never ahead of in-flight work or a matching pointer.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string]$ProjectRoot)

    $result = [pscustomobject]@{ feature_ref = ''; resolved_by = 'none'; candidates = @(); branch = '' }
    $root = [IO.Path]::GetFullPath($ProjectRoot)
    $branch = Get-SpecrewCurrentBranch -ProjectRoot $root
    $result.branch = $branch
    $specsRoot = Join-Path $root 'specs'

    # 1. In flight.
    $context = $null
    try { $context = Get-Content -LiteralPath (Join-Path $root '.specrew/start-context.json') -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 20 -ErrorAction Stop } catch { $context = $null }
    $session = if ($null -ne $context -and $context.PSObject.Properties['session_state']) { $context.session_state } else { $null }
    $enforcement = if ($null -ne $context -and $context.PSObject.Properties['boundary_enforcement']) { $context.boundary_enforcement } else { $null }
    $sessionFeature = if ($null -ne $session -and $session.PSObject.Properties['feature_ref']) { ([string]$session.feature_ref).Trim() } else { '' }
    $pendingFeature = ''
    if ($null -ne $enforcement -and $enforcement.PSObject.Properties['pending_crossing'] -and $null -ne $enforcement.pending_crossing) {
        $crossing = $enforcement.pending_crossing
        $pendingFeature = if ($crossing.PSObject.Properties['feature_ref'] -and -not [string]::IsNullOrWhiteSpace([string]$crossing.feature_ref)) { [string]$crossing.feature_ref } else { $sessionFeature }
    }
    if (-not [string]::IsNullOrWhiteSpace($pendingFeature)) {
        $result.feature_ref = $pendingFeature; $result.resolved_by = 'pending-decision'; $result.candidates = @($pendingFeature)
        return $result
    }
    $inFlight = [System.Collections.Generic.List[pscustomobject]]::new()
    $lastAuthorized = if ($null -ne $enforcement -and $enforcement.PSObject.Properties['last_authorized_boundary']) { [string]$enforcement.last_authorized_boundary } else { '' }
    $sessionActive = $null -ne $session -and $session.PSObject.Properties['active'] -and [bool]$session.active
    if ($sessionActive -and -not [string]::IsNullOrWhiteSpace($sessionFeature) -and $lastAuthorized -ne 'feature-closeout') {
        $inFlight.Add([pscustomobject]@{ feature = $sessionFeature; source = 'active-session' })
    }
    if (Test-Path -LiteralPath $specsRoot -PathType Container) {
        foreach ($featureDir in @(Get-ChildItem -LiteralPath $specsRoot -Directory -ErrorAction SilentlyContinue)) {
            # A workshop is the step BEFORE the spec, so it is in flight only while the spec is still the scaffold's
            # unauthored stub. A shipped feature whose controller never marked a lens moved on is not in flight.
            $controllerPath = Join-Path $featureDir.FullName 'lens-applicability.json'
            $specPath = Join-Path $featureDir.FullName 'spec.md'
            $specUnauthored = -not (Test-Path -LiteralPath $specPath -PathType Leaf)
            if (-not $specUnauthored) {
                try { $specUnauthored = (Get-Content -LiteralPath $specPath -Raw -Encoding UTF8) -match '<!--\s*specrew:spec-not-yet-authored\s*-->' } catch { $specUnauthored = $false }
            }
            if ($specUnauthored -and (Test-Path -LiteralPath $controllerPath -PathType Leaf) -and (Test-SpecrewWorkshopControllerInFlight -ControllerPath $controllerPath)) {
                $inFlight.Add([pscustomobject]@{ feature = $featureDir.Name; source = 'open-workshop' })
            }
        }
    }
    $distinct = @($inFlight | ForEach-Object { $_.feature } | Select-Object -Unique)
    if ($distinct.Count -eq 1) {
        $result.feature_ref = [string]$distinct[0]
        $result.resolved_by = [string](@($inFlight | Where-Object { $_.feature -eq $distinct[0] })[0].source)
        $result.candidates = @($distinct)
        return $result
    }
    if ($distinct.Count -gt 1) {
        $result.resolved_by = 'ambiguous'; $result.candidates = @($distinct)
        return $result
    }

    # 2 and 4. The pointer: trusted only when written for this branch; a pre-branch pointer comes last.
    $pointerFeature = ''; $pointerBranch = $null
    try {
        $pointer = Get-Content -LiteralPath (Join-Path $root '.specify/feature.json') -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        if ($pointer.PSObject.Properties['feature_directory'] -and -not [string]::IsNullOrWhiteSpace([string]$pointer.feature_directory)) { $pointerFeature = Split-Path -Leaf ([string]$pointer.feature_directory) }
        if ($pointer.PSObject.Properties['branch']) { $pointerBranch = [string]$pointer.branch }
    }
    catch { $pointerFeature = '' }
    if (-not [string]::IsNullOrWhiteSpace($pointerFeature) -and $null -ne $pointerBranch -and -not [string]::IsNullOrWhiteSpace($branch) -and $pointerBranch -ceq $branch) {
        $result.feature_ref = $pointerFeature; $result.resolved_by = 'pointer'; $result.candidates = @($pointerFeature)
        return $result
    }

    # 3. The branch, as a hint.
    if (-not [string]::IsNullOrWhiteSpace($branch) -and $branch -notmatch '[\\/]' -and (Test-Path -LiteralPath (Join-Path $specsRoot $branch) -PathType Container)) {
        $result.feature_ref = $branch; $result.resolved_by = 'branch-hint'; $result.candidates = @($branch)
        return $result
    }
    if (-not [string]::IsNullOrWhiteSpace($pointerFeature) -and $null -eq $pointerBranch) {
        $result.feature_ref = $pointerFeature; $result.resolved_by = 'pointer-without-branch'; $result.candidates = @($pointerFeature)
        return $result
    }
    return $result
}

function Resolve-SpecrewModuleInternalDirectory {
    # 202 T032: the module's scripts/internal folder, for a writer that runs outside the boundary sync (the approval
    # capture runs in the hook). In order: SPECREW_MODULE_PATH; the module tree this file belongs to, when it runs from
    # a module or Specrew's own repository (its helpers are then the same version as its own code); the project itself
    # when it is Specrew's own repository; then the installed modules - first the one whose version the deployed
    # extension records in .specrew-extension-runtime.json, so a consumer's capture pairs with the module its extension
    # was deployed from (iteration 003 round 1, finding-e1a26d059e3c7e32), then the newest. $null when none holds the
    # helpers. -ExtensionScriptsRoot and -InstalledModules exist for tests; callers omit them.
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [string]$ExtensionScriptsRoot = $PSScriptRoot,
        [AllowNull()][object[]]$InstalledModules
    )

    # Feature 203 T002 (DA-8): a configured live-engine pin is the only source; an unusable one resolves nothing.
    $liveEngineHelper = Join-Path $PSScriptRoot 'live-engine-resolution.ps1'
    if (Test-Path -LiteralPath $liveEngineHelper -PathType Leaf) {
        if (-not (Get-Command Resolve-SpecrewLiveEngineInternalRoot -ErrorAction SilentlyContinue)) { . $liveEngineHelper }
        $liveEngine = Resolve-SpecrewLiveEngineInternalRoot -ProjectRoot $ProjectRoot
        if ([bool]$liveEngine.Pin.Configured) {
            if ([bool]$liveEngine.Refused) { return $null }
            $pinned = [string]$liveEngine.Root
            if ((Test-Path -LiteralPath (Join-Path $pinned 'session-management.ps1') -PathType Leaf) -and
                (Test-Path -LiteralPath (Join-Path $pinned 'feature-claims.ps1') -PathType Leaf)) { return $pinned }
            return $null
        }
    }
    elseif (Test-Path -LiteralPath (Join-Path $ProjectRoot '.specrew/runtime/live-engine.json') -PathType Leaf) {
        return $null   # a pin record with the helper missing resolves nothing (T002 round 5, finding 3)
    }

    $candidates = [System.Collections.Generic.List[string]]::new()
    if (-not [string]::IsNullOrWhiteSpace($env:SPECREW_MODULE_PATH)) { $candidates.Add((Join-Path $env:SPECREW_MODULE_PATH 'scripts/internal')) }
    if (-not [string]::IsNullOrWhiteSpace($ExtensionScriptsRoot)) { $candidates.Add((Join-Path (Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $ExtensionScriptsRoot))) 'scripts/internal')) }
    $candidates.Add((Join-Path $ProjectRoot 'scripts/internal'))

    $modules = if ($null -ne $InstalledModules) { @($InstalledModules) } else {
        try {
            @(Get-Module -Name 'Specrew' -ListAvailable -ErrorAction SilentlyContinue | ForEach-Object {
                    $prerelease = try { [string]$_.PrivateData.PSData.Prerelease } catch { '' }
                    [pscustomobject]@{ ModuleBase = $_.ModuleBase; Version = $_.Version; Prerelease = $prerelease }
                })
        }
        catch { @() }
    }
    $deployedVersion = ''
    if (-not [string]::IsNullOrWhiteSpace($ExtensionScriptsRoot)) {
        try {
            $record = Join-Path (Split-Path -Parent $ExtensionScriptsRoot) '.specrew-extension-runtime.json'
            if (Test-Path -LiteralPath $record -PathType Leaf) { $deployedVersion = [string](Get-Content -LiteralPath $record -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop).specrew_version }
        }
        catch { $deployedVersion = '' }
    }
    $ordered = @($modules | Sort-Object -Property @{ Expression = { [version]$_.Version }; Descending = $true })
    if (-not [string]::IsNullOrWhiteSpace($deployedVersion)) {
        $matching = @($ordered | Where-Object {
                $label = if ([string]::IsNullOrWhiteSpace([string]$_.Prerelease)) { [string]$_.Version } else { '{0}-{1}' -f $_.Version, $_.Prerelease }
                $label -ceq $deployedVersion.Trim()
            })
        $ordered = @($matching) + @($ordered | Where-Object { $matching -notcontains $_ })
    }
    foreach ($module in $ordered) { $candidates.Add((Join-Path ([string]$module.ModuleBase) 'scripts/internal')) }

    foreach ($candidate in $candidates) {
        if ((Test-Path -LiteralPath (Join-Path $candidate 'session-management.ps1') -PathType Leaf) -and
            (Test-Path -LiteralPath (Join-Path $candidate 'feature-claims.ps1') -PathType Leaf)) { return $candidate }
    }
    return $null
}
function Get-SpecrewInactivePromptBody {
    # The launch prompt's body once no feature is active. Shared by the boundary sync and the feature-closeout
    # approval's capture (202 T032), so both write the same text.
    [OutputType([string])]
    param([AllowNull()][string]$FeatureRef, [AllowNull()][string]$Boundary, [AllowNull()][string]$RecordedAt, [AllowNull()][string]$AuthCommitHash)
    return @"
# Specrew Session State

- No active feature.
- Last feature: $(if ($FeatureRef) { $FeatureRef } else { '(none)' })
- Last boundary: $Boundary
- Recorded at: $RecordedAt
- Authorization commit: $(if ($AuthCommitHash) { $AuthCommitHash } else { '(none)' })
"@
}

function Get-SpecrewClosedFeatureIdentityBody {
    # The identity file's body once the human has approved a feature's closeout (202 T032).
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$FeatureRef, [AllowNull()][string]$ApprovedAt)
    $label = if ($FeatureRef -match '^(?<number>\d{3})') { 'Feature {0}' -f $Matches['number'] } else { $FeatureRef }
    return @"
# What We're Focused On

No active feature. Last completed: $label ($FeatureRef), its closeout approved at $ApprovedAt.
"@
}

function Set-SpecrewStateFileInactive {
    # 202 T032: a state file (the launch prompt, the identity file) rewritten for a feature whose closeout the human
    # has approved: the named frontmatter keys set (added when absent) and, when -Body is given, the body after the
    # frontmatter replaced. Every other frontmatter line is kept. A file without frontmatter is left as it is.
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][System.Collections.IDictionary]$Frontmatter, [AllowNull()][string]$Body)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
    $text = [IO.File]::ReadAllText($Path)
    $match = [regex]::Match($text, '\A---\r?\n(?<fm>[\s\S]*?)\r?\n---[^\r\n]*(\r?\n|\z)')
    if (-not $match.Success) { return $false }
    $nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($line in ($match.Groups['fm'].Value -split '\r?\n')) { $lines.Add($line) }
    foreach ($key in $Frontmatter.Keys) {
        $value = '{0}: {1}' -f $key, $Frontmatter[$key]
        $index = -1
        for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match ('^' + [regex]::Escape([string]$key) + ':')) { $index = $i; break } }
        if ($index -ge 0) { $lines[$index] = $value } else { $lines.Add($value) }
    }
    $rest = $text.Substring($match.Index + $match.Length)
    if (-not [string]::IsNullOrWhiteSpace($Body)) { $rest = $nl + (($Body.Trim()) -replace '\r?\n', $nl) + $nl }
    $updated = '---' + $nl + ($lines -join $nl) + $nl + '---' + $nl + $rest
    if ($updated -ceq $text) { return $false }
    [IO.File]::WriteAllText($Path, $updated, [Text.UTF8Encoding]::new($false))
    return $true
}
function Invoke-SpecrewFeatureCloseoutRelease {
    # 202 T032 (B4F-146's class): what a feature closeout releases, done when the human's approval is recorded and
    # never when the closeout is asked for. The capture itself writes the session state's `active: false`; this
    # writes the rest: the launch prompt and the identity file rewritten as inactive (their copy of the flag and
    # their text, which the closeout step now writes as awaiting approval), the active-feature
    # pointer (only when it names this feature), this machine's session lock for the feature, and the feature's
    # claim once its branch is merged to main. Each step is separate, so one failure leaves the others done; the
    # caller reports a failure without un-recording the approval.
    [OutputType([string[]])]
    param([Parameter(Mandatory)][string]$ProjectRoot, [Parameter(Mandatory)][string]$FeatureRef,
        [AllowNull()][System.Collections.IDictionary]$SessionState, [AllowNull()][string]$ApprovedAt)

    $root = [IO.Path]::GetFullPath($ProjectRoot)
    $released = [System.Collections.Generic.List[string]]::new()
    $problems = [System.Collections.Generic.List[string]]::new()

    $session = if ($null -ne $SessionState) { $SessionState } else { @{} }
    $sessionValue = { param([string]$Key) if ($session.Contains($Key) -and $null -ne $session[$Key]) { [string]$session[$Key] } else { '' } }
    $approvedAt = if ([string]::IsNullOrWhiteSpace($ApprovedAt)) { (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') } else { $ApprovedAt }
    $stateFiles = @(
        [pscustomobject]@{ Relative = '.specrew/last-start-prompt.md'; Frontmatter = [ordered]@{ session_state_active = 'false' }
            Body = (Get-SpecrewInactivePromptBody -FeatureRef $FeatureRef -Boundary 'feature-closeout' -RecordedAt $approvedAt -AuthCommitHash (& $sessionValue 'auth_commit_hash')) }
        [pscustomobject]@{ Relative = '.squad/identity/now.md'; Frontmatter = [ordered]@{ focus_area = '"No active feature"'; active_issues = '"[]"'; session_state_active = 'false' }
            Body = (Get-SpecrewClosedFeatureIdentityBody -FeatureRef $FeatureRef -ApprovedAt $approvedAt) }
    )
    foreach ($file in $stateFiles) {
        try { if (Set-SpecrewStateFileInactive -Path (Join-Path $root $file.Relative) -Frontmatter $file.Frontmatter -Body $file.Body) { $released.Add($file.Relative) } }
        catch { $problems.Add(('{0}: {1}' -f $file.Relative, $_.Exception.Message)) }
    }

    $pointerPath = Join-Path $root '.specify/feature.json'
    try {
        if (Test-Path -LiteralPath $pointerPath -PathType Leaf) {
            $pointer = [ordered]@{}
            $existing = Get-Content -LiteralPath $pointerPath -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -ErrorAction Stop
            foreach ($key in $existing.Keys) { $pointer[$key] = $existing[$key] }
            $current = if ($pointer.Contains('feature_directory')) { [string]$pointer['feature_directory'] } else { '' }
            if (-not [string]::IsNullOrWhiteSpace($current) -and (Split-Path -Leaf $current) -ceq (Split-Path -Leaf $FeatureRef)) {
                $pointer['feature_directory'] = ''
                if (-not $pointer.Contains('schema')) { $pointer['schema'] = 'v1' }
                $temp = $pointerPath + '.tmp-' + [guid]::NewGuid().ToString('N')
                try {
                    [IO.File]::WriteAllText($temp, ((([pscustomobject]$pointer) | ConvertTo-Json -Depth 5) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
                    [IO.File]::Move($temp, $pointerPath, $true)
                }
                finally { if (Test-Path -LiteralPath $temp -PathType Leaf) { Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue } }
                $released.Add('.specify/feature.json')
            }
        }
    }
    catch { $problems.Add(('.specify/feature.json: {0}' -f $_.Exception.Message)) }

    $internal = Resolve-SpecrewModuleInternalDirectory -ProjectRoot $root
    if ($null -eq $internal) {
        $problems.Add('the session lock and the feature claim: the Specrew module''s helpers were not found')
    }
    else {
        try {
            . (Join-Path $internal 'session-management.ps1')
            Remove-SessionLock -ProjectRoot $root -FeatureId $FeatureRef
            $released.Add('.specrew/active-sessions.yml')
        }
        catch { $problems.Add(('.specrew/active-sessions.yml: {0}' -f $_.Exception.Message)) }
        try {
            . (Join-Path $internal 'feature-claims.ps1')
            if (Remove-FeatureClaimIfMerged -ProjectRoot $root -FeatureId $FeatureRef) { $released.Add('.squad/active-features.yml') }
        }
        catch { $problems.Add(('.squad/active-features.yml: {0}' -f $_.Exception.Message)) }
    }

    if ($problems.Count -gt 0) {
        try { [Console]::Error.WriteLine(('[specrew-governance] WARN FEATURE_CLOSEOUT_NOT_FULLY_RELEASED the feature-closeout approval for {0} is recorded, but not everything it releases was released: {1}' -f $FeatureRef, ($problems -join '; '))) } catch { $null = $_ }
    }
    return @($released.ToArray())
}

function Set-SpecrewActiveFeaturePointer {
    # Feature 202 T010 (FR-017): the ONE pointer writer. Every Specrew writer of the active feature - the governed
    # feature scaffold and the boundary sync - records which branch it wrote the pointer on, so the resolver can
    # tell a pointer written for this branch from one carried over from another (199's pointer on branch 201).
    # Keys other writers own (Spec Kit's /speckit.specify writes this file too) are preserved.
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$ProjectRoot, [Parameter(Mandatory)][string]$FeatureRef)

    $path = Join-Path $ProjectRoot '.specify/feature.json'
    $pointer = [ordered]@{}
    try {
        if (Test-Path -LiteralPath $path -PathType Leaf) {
            $existing = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -ErrorAction Stop
            foreach ($key in $existing.Keys) { $pointer[$key] = $existing[$key] }
        }
    }
    catch { $pointer = [ordered]@{} }
    $pointer['feature_directory'] = ('specs/{0}' -f (Split-Path -Leaf $FeatureRef))
    $pointer['branch'] = Get-SpecrewCurrentBranch -ProjectRoot $ProjectRoot
    if (-not $pointer.Contains('schema')) { $pointer['schema'] = 'v1' }
    $temp = $null
    try {
        $directory = Split-Path -Parent $path
        if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
        $temp = $path + '.tmp-' + [guid]::NewGuid().ToString('N')
        [IO.File]::WriteAllText($temp, ((([pscustomobject]$pointer) | ConvertTo-Json -Depth 5) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
        [IO.File]::Move($temp, $path, $true)
        return $true
    }
    catch { return $false }
    finally { if ($temp -and (Test-Path -LiteralPath $temp -PathType Leaf)) { Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue } }
}

function Get-SpecrewActiveFeatureDisclosure {
    # The one line every reader shows beside the feature, naming the source that decided (FR-018).
    [OutputType([string])]
    param([Parameter(Mandatory)]$Resolution)
    switch ([string]$Resolution.resolved_by) {
        'pending-decision' { return ('Feature {0}, from the decision waiting for your verdict.' -f $Resolution.feature_ref) }
        'active-session' { return ('Feature {0}, from the work in flight.' -f $Resolution.feature_ref) }
        'open-workshop' { return ('Feature {0}, from its design workshop, which is still open.' -f $Resolution.feature_ref) }
        'pointer' { return ('Feature {0}, from the feature pointer written on branch {1}.' -f $Resolution.feature_ref, $Resolution.branch) }
        'branch-hint' { return ('Feature {0}, from the branch name only; nothing in flight names a feature.' -f $Resolution.feature_ref) }
        'pointer-without-branch' { return ('Feature {0}, from an older feature pointer that does not record its branch.' -f $Resolution.feature_ref) }
        'ambiguous' { return ('Two features are in flight ({0}); which one are we working on?' -f (@($Resolution.candidates) -join ', ')) }
        default { return 'No feature is in progress.' }
    }
}

function Resolve-SpecrewActiveFeatureRef {
    # The active feature ref alone, for callers that need only the name. It is Resolve-SpecrewActiveFeature's answer,
    # so no caller decides differently from status, orientation or resume (202 T010). Empty when nothing resolves,
    # including when two features compete.
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$ProjectRoot)
    try { return [string](Resolve-SpecrewActiveFeature -ProjectRoot $ProjectRoot).feature_ref } catch { return '' }
}

function Test-SpecrewLifecycleExecutionRecordPath {
    # W51 (2026-08-24, maintainer ruling): THE ONE CLASSIFICATION OF THE specs/ TREE, refined at the
    # FR-009 boundary INSIDE it. The standard artifacts - spec.md, plan design content, tasks.md
    # definitions, the workshop records - are the standard the code is judged against: change one and
    # what a review concluded changes, so they STALE. The execution records - state.md,
    # tasks-progress.yml, review.md, drift-log.md, the reviewer closeout set - are OUTPUT of executing
    # and reviewing: recording them cannot invalidate the review that produced them.
    #
    # ONE classification, BOTH consumers - the signoff gate's records-only exemption and the
    # validator's citation-staleness check - because the walk measured what a split costs: the
    # validator ruled that recording a review cannot invalidate it while the gate staled on the very
    # records the review had just measured, and every loop around that disagreement cost a human
    # approval.
    #
    # Scoped to the ACTIVE feature (FR-009's earlier narrowing, kept): another feature's records tree
    # is ordinary content. An unmatched path returns $false, which STALES - the allowlist fails toward
    # nagging, never toward silencing.
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Path,
        [AllowNull()][AllowEmptyString()][string]$FeatureId
    )
    if ([string]::IsNullOrEmpty($Path) -or [string]::IsNullOrWhiteSpace($FeatureId)) { return $false }
    # The path is classified exactly as given, never trimmed of spaces (feature 207 round 5 sweep): trimmed, a change
    # under a top-level folder named " specs" read as the active feature's records.
    # Nor rewritten '\' -> '/': a backslash in a path git gave is part of a name, and the root file
    # 'specs\<feature>\review.md' read as the feature's record (feature 207 round 5 sweep).
    $normalized = ([string]$Path).Trim('/')
    $featurePrefix = 'specs/' + $FeatureId.Trim().Trim('/') + '/'
    if (-not $normalized.StartsWith($featurePrefix, [System.StringComparison]::OrdinalIgnoreCase)) { return $false }

    $relative = $normalized.Substring($featurePrefix.Length)
    $iteration = [regex]::Match($relative, '^iterations/[^/]+/(?<rest>.*)$')
    if ($iteration.Success) { $relative = [string]$iteration.Groups['rest'].Value }
    if ([string]::IsNullOrWhiteSpace($relative)) { return $false }

    # Feature 207 iteration 002 T010 (FR-068): a scaffold that finds an accepted record writes its own version beside it as
    # <name>.pending. A draft is read as the file it stands beside: the draft of a record is a record, and the draft of
    # anything else is what that file is. The gate's fallback copy of this function does the same.
    if ($relative.Length -gt 8 -and $relative.EndsWith('.pending', [System.StringComparison]::OrdinalIgnoreCase)) { $relative = $relative.Substring(0, $relative.Length - 8) }

    # Process records and review OUTPUT. The review-evidence names are the same set the finalization
    # envelope allowlists, so the two cannot disagree about what counts as review evidence.
    # PRED-BETA4-048 (B4F-056, located): `dashboard.md` and `security-surface.md` are the reviewer scaffold's
    # own outputs (and the closeout auto-render's), and were absent here - so the product's review output
    # counted as uncovered source after the final round, and the Stop hook asked for a coverage decision the
    # sign-off had already made (the router-skill sign-off of 2026-09-13: source_drift = dashboard.md).
    $recordFiles = @(
        'drift-log.md', 'state.md', 'tasks-progress.yml',
        'review.md', 'reviewer-index.md', 'code-map.md', 'coverage-evidence.md', 'dependency-report.md', 'review-diagrams.md',
        'dashboard.md', 'security-surface.md',
        'review-signoff.md', 'review-signoff-listing.json', 'retro.md'
    )
    $comparison = [System.StringComparison]::OrdinalIgnoreCase
    foreach ($name in $recordFiles) {
        if ($relative.Equals($name, $comparison)) { return $true }
    }
    # Feature 207 E190: the closeout seal is written into the iteration folder as the closeout's last act, so it is a record
    # there. Nothing writes that name at the feature level, where it stays source.
    if ($iteration.Success -and $relative.Equals('.specrew-iteration-seal.json', $comparison)) { return $true }
    # Feature 207 E198: the reviewer scaffold writes current-architecture.md in the feature folder (the iteration-level files
    # it writes are in the list above); records-only-source-repo-narrowed derives that set from the scaffold's write calls.
    if (-not $iteration.Success -and $relative.Equals('current-architecture.md', $comparison)) { return $true }
    # Round 2 of 203 iteration 002's review (finding-7a5e1b6f01a5008d): a closeout* name and the descendants of quality/,
    # checklists/, dashboards/ and gates/ are records only when they are a record KIND, the document and data forms the
    # lifecycle writes there. Anything else is source wherever it sits (a script under quality/ can run). This list is for
    # places where nothing executes data files; do not copy it to a place where a .yml or .json is an agent definition or
    # hook settings. The gate's fallback copy of this function holds the same list (records-only-source-repo-narrowed
    # holds the two bodies equal).
    $recordKind = [IO.Path]::GetExtension($relative).ToLowerInvariant() -cin @('.md', '.markdown', '.txt', '.rst', '.adoc', '.json', '.jsonl', '.yml', '.yaml')
    if ($relative.StartsWith('closeout', $comparison) -and $relative -notmatch '/') { return $recordKind }

    # workshop/ IS DELIBERATELY ABSENT (maintainer ruling, 2026-08-11): the workshop holds the binding
    # standard the implementation is judged against - INPUT by the ruling's own test. An allowlist is
    # safe because omissions nag; that safety is void for any entry wrongly included.
    foreach ($directory in @('quality/', 'checklists/', 'dashboards/', 'gates/')) {
        if ($relative.StartsWith($directory, $comparison)) { return $recordKind }
    }
    return $false
}

function Test-SpecrewIterationPlanPath {
    # Feature 207 E147: an ITERATION's plan.md of the active feature (specs/<feature>/iterations/<n>/plan.md), the one
    # file the crossing mirror writes its Status and Completed lines into. The feature-level plan.md is not one. Classified
    # as given, like Test-SpecrewLifecycleExecutionRecordPath: never trimmed of spaces, never rewritten '\' -> '/'.
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Path,
        [AllowNull()][AllowEmptyString()][string]$FeatureId
    )
    if ([string]::IsNullOrEmpty($Path) -or [string]::IsNullOrWhiteSpace($FeatureId)) { return $false }
    $normalized = ([string]$Path).Trim('/')
    $featurePrefix = 'specs/' + $FeatureId.Trim().Trim('/') + '/'
    if (-not $normalized.StartsWith($featurePrefix, [System.StringComparison]::OrdinalIgnoreCase)) { return $false }
    return ($normalized.Substring($featurePrefix.Length) -match '^iterations/[^/]+/plan\.md$')
}

function Get-SpecrewReviewDriftWording {
    # Feature 207 E157 (major, found in a downstream project on beta42, part of E147): bookkeeping written into an
    # iteration's plan.md after the last review round (a capacity line, a round marked done) counts against that review,
    # because the plan is part of what it judged - and that is unchanged here. What this gives is the words. Every message
    # that counted such a change called it "product source" and said nothing about where such notes belong. Now: a
    # plan-only change is a "reviewed file"; a change that holds code too names both, so a code change is never described
    # as only a plan change; and when a plan moved, one line of advice says where such notes go and that restoring
    # plan.md to its reviewed content clears that change. The paths are classified by Test-SpecrewIterationPlanPath, the
    # classifier the drift itself uses (Get-SpecrewReviewedTreeSourceDrift).
    [CmdletBinding()]
    param(
        [AllowNull()][AllowEmptyCollection()][string[]]$Paths,
        [AllowNull()][AllowEmptyString()][string]$FeatureId
    )
    $plans = [System.Collections.Generic.List[string]]::new()
    $sources = [System.Collections.Generic.List[string]]::new()
    foreach ($path in @($Paths)) {
        if ([string]::IsNullOrEmpty([string]$path)) { continue }
        if (Test-SpecrewIterationPlanPath -Path ([string]$path) -FeatureId $FeatureId) { [void]$plans.Add([string]$path) }
        else { [void]$sources.Add([string]$path) }
    }
    $planNoun = if ($plans.Count -eq 1) { "the iteration's plan.md" } else { ('{0} iteration plan.md files' -f $plans.Count) }
    $planVerb = if ($plans.Count -eq 1) { 'has' } else { 'have' }
    if ($plans.Count -eq 0) {
        $counted = '{0} source file(s)' -f $sources.Count
        $moved = 'product source has moved beyond the last delivered review'
        $advice = ''
    }
    else {
        $counted = if ($sources.Count -eq 0) { '{0} reviewed file(s) ({1})' -f $plans.Count, $planNoun } else { '{0} source file(s) and {1}' -f $sources.Count, $planNoun }
        $moved = if ($sources.Count -eq 0) { '{0}, which the review judged, {1} changed since the last delivered review' -f $planNoun, $planVerb } else { 'product source and {0} have moved beyond the last delivered review' -f $planNoun }
        $advice = 'A change to an iteration''s plan.md after the last review round counts against that review, because the plan is part of what it judged. Notes written after the last round, such as capacity lines or a round marked done, belong in state.md, drift-log.md or the quality/ folder; restoring plan.md to its reviewed content clears that change.'
    }
    return [pscustomobject]@{ plan_paths = @($plans); source_paths = @($sources); counted = $counted; moved = $moved; advice = $advice }
}

function Test-SpecrewPlanLifecycleOnlyChange {
    # Feature 207 E147 (major, found in a downstream project on beta42): SPECREW'S OWN WORDS IN plan.md ARE A RECORD
    # CHANGE; EVERYTHING ELSE IN plan.md IS NOT.
    #
    # The crossing mirror (Sync-SpecrewCrossingMirrors) writes two lines into an iteration's plan.md: **Status**, one word
    # of the validator's iteration enum, at each iteration-scoped crossing, and **Completed**, a date, at closeout. plan.md
    # is not an execution record (W51: its design is the standard the code was judged against), and the staleness check
    # classified by path alone, so the mirror's write at review sign-off read as a design change and voided the review
    # the sign-off rested on. This compares the file's two versions by content: $true only when every line is unchanged
    # except a **Status** line whose value moved from one enum word to another, and a **Completed** line whose value moved
    # from a placeholder (or no line at all) to a date. Anything else - free text in Status, a recorded date changed, a
    # task row, a title, an effort, a line ending, any other line - answers $false and the file stays source.
    #
    # Reads both blobs from git by tree id; an unreadable side, a binary blob, or a missing git reader answers $false
    # (fail closed: an unread change stales). The sign-off gate holds a standalone copy of this body
    # (Test-ReviewCampaignPlanChangeIsLifecycleOnly); plan-lifecycle-write-keeps-review.tests.ps1 holds the two equal.
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][AllowEmptyString()][string]$OldTree,
        [Parameter(Mandatory)][AllowEmptyString()][string]$NewTree,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Path
    )
    if ([string]::IsNullOrEmpty($Path)) { return $false }
    foreach ($tree in @($OldTree, $NewTree)) { if ([string]$tree -cnotmatch '^[0-9a-f]{40}(?:[0-9a-f]{24})?$') { return $false } }
    if (-not (Get-Command -Name 'Invoke-SpecrewGitNulRecords' -ErrorAction SilentlyContinue)) { return $false }
    $texts = [System.Collections.Generic.List[string]]::new()
    foreach ($tree in @($OldTree, $NewTree)) {
        $run = Invoke-SpecrewGitNulRecords -ProjectRoot $ProjectRoot -Arguments @('cat-file', 'blob', ($tree + ':' + $Path))
        if (-not $run.Ok -or @($run.Records).Count -ne 1) { return $false }
        $texts.Add([string]@($run.Records)[0])
    }
    $old = [System.Collections.Generic.List[string]]::new([string[]][regex]::Split($texts[0], '(?<=\n)'))
    $new = [System.Collections.Generic.List[string]]::new([string[]][regex]::Split($texts[1], '(?<=\n)'))
    $enum = @('planning', 'executing', 'reviewing', 'retro', 'complete', 'abandoned')
    $placeholder = '^(?:|—|-|none|null|n/a|\(none\)|blank|pending|tbd)$'
    $datePattern = '^\d{4}-\d{2}-\d{2}$'
    # Feature 207 E189: the head ends at the colon. The space after it is not part of the head, so a blank `**Completed**:`
    # and the dated `**Completed**: 2026-12-22` share one head; the value is compared trimmed.
    $linePattern = '^(?<head>\*\*(?<label>Status|Completed)\*\*:)[ \t]*(?<value>[^\r\n]*?)[ \t]*(?<eol>\r?\n?)$'
    # The one line the mirror adds: a Completed line with a date, in a plan that had none.
    if ($new.Count -eq $old.Count + 1 -and @($old | Where-Object { $_ -cmatch '^\*\*Completed\*\*:' }).Count -eq 0) {
        $added = @(for ($i = 0; $i -lt $new.Count; $i++) {
                $m = [regex]::Match($new[$i], $linePattern)
                if ($m.Success -and $m.Groups['label'].Value -ceq 'Completed' -and $m.Groups['value'].Value -cmatch $datePattern) { $i }
            })
        if ($added.Count -eq 1) { $new.RemoveAt($added[0]) }
    }
    if ($new.Count -ne $old.Count) { return $false }
    for ($i = 0; $i -lt $old.Count; $i++) {
        if ($old[$i] -ceq $new[$i]) { continue }
        $a = [regex]::Match($old[$i], $linePattern)
        $b = [regex]::Match($new[$i], $linePattern)
        if (-not $a.Success -or -not $b.Success) { return $false }
        if ($a.Groups['head'].Value -cne $b.Groups['head'].Value -or $a.Groups['eol'].Value -cne $b.Groups['eol'].Value) { return $false }
        $before = $a.Groups['value'].Value.Trim()
        $after = $b.Groups['value'].Value.Trim()
        if ($a.Groups['label'].Value -ceq 'Status') {
            if ($before.ToLowerInvariant() -cin $enum -and $after.ToLowerInvariant() -cin $enum) { continue }
            return $false
        }
        if ($before -match $placeholder -and $after -cmatch $datePattern) { continue }
        return $false
    }
    return $true
}

function Get-SpecrewDeferredReviewRowProblems {
    # Feature 207 E197: THE ONE RULE for a review.md Task Verdicts row marked 'deferred', read by validate-governance and by
    # the retro scaffold's gate, so the two can never disagree about whether an approved deferral may close an iteration.
    # Returns the problems in plain words (empty when the deferral stands). Writes nothing.
    #   Feature 206 T033 (FR-015): the row names the decision that deferred the task, and the ledger holds it.
    #   Iteration 002 review round 2, finding 6: the plan must record the task as deferred too, and a decision the row
    #   denies or makes conditional ("not covered by", "without", "if ... is approved", "once ... is recorded") is not the
    #   decision that deferred it.
    #   Iteration 002 review round 3, finding-f194651984ecf15e: the lookup compares as the verdict-row check does
    #   (case-insensitively), and a deferred row that matches no plan task fails.
    #   Feature 207 E172 (found by E157's closeout measurement): the deferral is read from tasks-progress.yml first, as E147
    #   reads task status, because a deferral decided at sign-off would otherwise force a plan.md edit after the last round,
    #   and that edit stales the review. A plan cell that says deferred still counts; a task the ledger lacks is read from
    #   the plan's cell alone.
    param(
        [Parameter(Mandatory)]$Row,
        [Parameter(Mandatory)][string]$TaskId,
        [AllowEmptyCollection()][object[]]$PlanTasks = @(),
        [hashtable]$LedgerStatuses = @{},
        [AllowNull()][string]$ProjectRoot
    )
    $problems = [System.Collections.Generic.List[string]]::new()
    $rowText = (@($Row.PSObject.Properties | Where-Object { $_.Name -ne 'Task' -and $_.Name -ne 'Verdict' } | ForEach-Object { [string]$_.Value }) -join ' ')
    $decisionMatch = [regex]::Match($rowText, '(?i)\bdecision(?:\s+id)?\s*:?\s*`?(?<id>[A-Za-z0-9][A-Za-z0-9._-]*[A-Za-z0-9])`?')
    $planTask = @($PlanTasks | Where-Object { [string]$_.Task -eq $TaskId } | Select-Object -First 1)
    $planStatus = if ($planTask.Count -gt 0 -and $null -ne $planTask[0].PSObject.Properties['Status']) { (Normalize-MarkdownCell ([string]$planTask[0].Status)).ToLowerInvariant() } else { '' }
    $ledgerKey = @($LedgerStatuses.Keys | Where-Object { [string]$_ -eq $TaskId } | Select-Object -First 1)
    $ledgerStatus = if ($ledgerKey.Count -gt 0) { ([string]$LedgerStatuses[$ledgerKey[0]]).Trim().ToLowerInvariant() } else { '' }
    $deferredStatuses = @('deferred', 'deferred-with-approval')
    if ($planTask.Count -eq 0) {
        $problems.Add("review.md task '$TaskId' is deferred, but plan.md has no task '$TaskId'; a deferral is recorded in both")
    }
    elseif ($ledgerStatus -notin $deferredStatuses -and $planStatus -notin $deferredStatuses) {
        if ($ledgerKey.Count -gt 0) {
            $problems.Add("review.md task '$TaskId' is deferred, but tasks-progress.yml records its status as '$ledgerStatus' (plan.md: '$planStatus'); a deferral is recorded in the task ledger as well")
        }
        else {
            $problems.Add("review.md task '$TaskId' is deferred, but plan.md records its status as '$planStatus'; a deferral is recorded in both")
        }
    }
    # Read in the clause before the decision the row names, so a word inside the id itself is never read.
    $beforeDecision = if ($decisionMatch.Success) { $rowText.Substring(0, $decisionMatch.Index) } else { '' }
    $deniedDecision = [regex]::Match($beforeDecision, '(?i)\b(?:not|no|never|without|if|once|unless|until|pending|awaiting|proposed|subject\s+to)\b[^.;:]*$')
    if (-not $decisionMatch.Success) {
        $problems.Add("review.md task '$TaskId' is deferred but names no decision (expected 'decision <id>' on the row, naming an entry in .squad/decisions.md)")
    }
    elseif ($deniedDecision.Success) {
        $problems.Add("review.md task '$TaskId' is deferred, but the row denies or conditions the decision it names ('$($deniedDecision.Value)'); name the decision that deferred it")
    }
    else {
        $deferringDecision = $decisionMatch.Groups['id'].Value
        $decisionIds = @{}
        $ledgerPath = if (-not [string]::IsNullOrWhiteSpace($ProjectRoot)) { Get-DecisionsLedgerPath -ProjectRoot $ProjectRoot } else { $null }
        if ($ledgerPath -and (Test-Path -LiteralPath $ledgerPath -PathType Leaf)) {
            # Iteration 002 review round 2, finding 6: an id inside an HTML comment or a code fence is not an entry.
            # Iteration 002 review round 3, finding-877eda7300798107: line endings are made LF first, so the fence pattern's
            # '$' matches a closing fence line in a CRLF file too.
            $ledgerText = (Get-Content -LiteralPath $ledgerPath -Raw -Encoding UTF8) -replace "`r`n?", "`n"
            $ledgerText = [regex]::Replace($ledgerText, '(?s)<!--.*?-->', '')
            $ledgerText = [regex]::Replace($ledgerText, '(?ms)^[ ]{0,3}(```+|~~~+).*?^[ ]{0,3}\1[ \t]*$', '')
            foreach ($idMatch in [regex]::Matches($ledgerText, '(?m)^\s*-\s+\*\*Decision ID\*\*:\s*`?(?<id>[^`\r\n]+?)`?\s*$')) {
                $decisionIds[$idMatch.Groups['id'].Value.Trim()] = $true
            }
        }
        if (-not $decisionIds.ContainsKey($deferringDecision)) {
            $problems.Add("review.md task '$TaskId' is deferred by decision '$deferringDecision', which .squad/decisions.md does not hold")
        }
        elseif (-not [string]::IsNullOrWhiteSpace($ProjectRoot)) {
            # Feature 207 E187c (the reviewer session's refinement 4): an entry that names the item it defers is used for that item
            # only. An entry from before entries named their item keeps passing.
            $deferringEntry = @(Get-DecisionsLedgerEntries -ProjectRoot $ProjectRoot | Where-Object { Test-SpecrewLedgerValueEquals -Value $_.DecisionId -Expected $deferringDecision } | Select-Object -First 1)
            $deferredItem = if ($deferringEntry.Count -gt 0) { Get-SpecrewDecisionDeferredItem -Entry $deferringEntry[0] } else { '' }
            if (-not [string]::IsNullOrWhiteSpace($deferredItem) -and -not (Test-SpecrewLedgerValueEquals -Value $deferredItem -Expected ("task $TaskId"))) {
                $problems.Add("review.md task '$TaskId' is deferred by decision '$deferringDecision', which defers $deferredItem, not task '$TaskId'; name the decision that deferred this task")
            }
        }
    }
    return $problems.ToArray()
}

function Get-SpecrewLedgerTaskStatuses {
    # Feature 207 E147: each task's status as tasks-progress.yml records it - the ledger Set-TaskStatus and
    # Sync-IterationTaskProgress keep, and the one the boundary preflight's task-state check reads. The plan's Tasks table
    # is written at planning and kept by no writer afterwards, so a terminal-state rule that reads only the table asks for
    # a hand edit of the plan, which voids the review. Returns task id -> status (lower case); empty when there is no
    # ledger. Writes nothing.
    # Feature 207 E160 (the reviewer session, on efc45504e): A TASK ID IS WHAT THE WRITER WRITES, not T and digits. The
    # writer (ConvertTo-TaskProgressContent) writes each Task cell of the plan's table as it is, and both plan-table parsers
    # take the cell trimmed with no other rule, so a project's ids may be D01, RV or 'RV 2'; the writer's own reader
    # (Get-TaskProgressState) takes any key without a colon. This reader takes the same keys (a key with a colon cannot be
    # read back by any reader). Any other line at a task key's depth or shallower ends the task before it, so a status line
    # under a key not taken is given to no task, never to the one before it.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$IterationDirectory)
    $statuses = @{}
    $path = Join-Path $IterationDirectory 'tasks-progress.yml'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $statuses }
    $current = $null
    foreach ($line in [IO.File]::ReadAllLines($path)) {
        if ($line -match '^  (?<id>[^\s:](?:[^:]*[^\s:])?):\s*$') { $current = $Matches['id']; continue }
        if ($line -match '^ {0,2}\S') { $current = $null; continue }
        if ($null -ne $current -and $line -match '^    status:\s*["'']?(?<status>[^"''#\s]+)') {
            $statuses[$current] = $Matches['status'].Trim().ToLowerInvariant()
        }
    }
    return $statuses
}

function Get-SpecrewReviewedTreeSourceDrift {
    # DRIFT-007 (2026-08-22): WHETHER THE REVIEWED SURFACE MOVED, NOT WHETHER ANY BYTE MOVED.
    #
    # W38 compared the cited run's frozen tree-id against the current one for exact equality. The
    # reviewed-state digest deliberately excludes `.specrew/`, `.specify/`, `.squad/` and `.scratch/` -
    # but NOT `specs/`. So review.md, drift-log.md, state.md and every closeout artifact are inside the
    # digest, and RECORDING a review moves the tree the review is measured against. Every run went stale
    # at its own recording commit, and the two checks left no satisfiable state: with the derived block
    # present the record failed on staleness, and without it the absence arm failed instead. Each
    # check's only remedy was the state the other refused.
    #
    # The digest is not what is wrong - its scope is deliberate, and anything excluded from it is a
    # false-allow vector for the freshness gate. The wrong thing was the question. So the comparison
    # asks what a human asks: did any SOURCE change between these two trees. That is the judgement the
    # maintainer made by hand all week with `git diff <tree>..HEAD -- src tests data`.
    #
    # KNOWN LIMIT, shared with W33's coverage rule and W34-B's authorship rule and stated rather than
    # discovered: `Test-SpecrewReviewAuthorshipSourcePath` treats `specs/`, `docs/`, dot-directories and
    # any `.md` as not-source. In a repository whose PRODUCT is documentation, a genuine product change
    # therefore reads as records-only. Three checks now share that classifier, so it is one decision in
    # one place rather than three quiet ones - and changing it changes all three together.
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][AllowEmptyString()][string]$CitedTreeId,
        [Parameter(Mandatory)][AllowEmptyString()][string]$CurrentTreeId
    )

    if ([string]::IsNullOrWhiteSpace($CitedTreeId) -or [string]::IsNullOrWhiteSpace($CurrentTreeId)) {
        return [pscustomobject]@{ comparable = $false; changed = @(); source = @(); reason = 'tree-id-missing' }
    }
    if ($CitedTreeId -ceq $CurrentTreeId) {
        return [pscustomobject]@{ comparable = $true; changed = @(); source = @(); reason = 'identical' }
    }

    $changed = @()
    try {
        # NUL-separated, through the shared reader, and no path is trimmed (feature 207 round 5 sweep, group #6): read as
        # lines, a records-only change whose name git quotes missed the records exemptions and counted as source.
        $diffRun = Invoke-SpecrewGitNulRecords -ProjectRoot $ProjectRoot -Arguments @('diff', '--name-only', '-z', $CitedTreeId, $CurrentTreeId)
        if (-not $diffRun.Ok) {
            # The reviewed tree is a dangling object - written by the digest, never committed, and
            # collectable. Once it is gone, what changed cannot be established, and the honest answer is
            # that the citation can no longer be checked rather than that it is fine.
            return [pscustomobject]@{ comparable = $false; changed = @(); source = @(); reason = 'reviewed-tree-not-in-object-store' }
        }
        $changed = @($diffRun.Records)
    }
    catch {
        return [pscustomobject]@{ comparable = $false; changed = @(); source = @(); reason = 'diff-failed' }
    }

    # W48 note, measured rather than assumed: this detector needs NO machinery overlay. Both tree-ids
    # are reviewed-state DIGEST trees, and the digest's own machinery strip removes the deployed
    # bundle from both sides before this diff exists - a mutation proof against the overlay stayed
    # green here, which is how the difference was found.
    #
    # W51 refines the specs/ half of the DRIFT-007 known limit: the shared classifier calls the whole
    # specs/ tree non-source, but the STANDARD artifacts inside the active feature - spec.md, plan
    # design content, tasks.md, the workshop records - are the standard the code was judged against,
    # and changing one changes what the review concluded. They stale now. Execution records still do
    # not, which is the validator's original ruling kept: recording a review cannot invalidate it.
    # One classification, shared with the signoff gate's records-only exemption, so the two consumers
    # cannot disagree - the walk measured a human approval per loop when they did. Fail-open when no
    # active feature resolves: everything under specs/ stays quiet, the pre-W51 behavior.
    $activeFeature = Resolve-SpecrewActiveFeatureRef -ProjectRoot $ProjectRoot
    $activeFeaturePrefix = if ([string]::IsNullOrWhiteSpace($activeFeature)) { $null } else { 'specs/' + $activeFeature + '/' }
    $source = @($changed | Where-Object {
            $path = $_
            if (Test-SpecrewReviewAuthorshipSourcePath -Path $path) { return $true }
            if ($null -ne $activeFeaturePrefix -and
                ([string]$path).StartsWith($activeFeaturePrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
                if (Test-SpecrewLifecycleExecutionRecordPath -Path $path -FeatureId $activeFeature) { return $false }
                # Feature 207 E147: Specrew's own Status and Completed lines in an iteration's plan.md, read by content.
                if ((Test-SpecrewIterationPlanPath -Path $path -FeatureId $activeFeature) -and
                    (Test-SpecrewPlanLifecycleOnlyChange -ProjectRoot $ProjectRoot -OldTree $CitedTreeId -NewTree $CurrentTreeId -Path $path)) { return $false }
                return $true
            }
            return $false
        })
    return [pscustomobject]@{ comparable = $true; changed = @($changed); source = @($source); reason = 'compared' }
}

function Get-SpecrewReviewCurrentTreeId {
    # The tree that exists NOW, as a reviewed-state digest. Fail-open to '' - no git, a detached
    # state, the helper absent: nothing is claimed, which is the posture every other check here takes.
    param([Parameter(Mandatory)][string]$ProjectRoot)
    try {
        if (-not (Get-Command -Name 'Get-ContinuousCoReviewReviewedStateDigest' -ErrorAction SilentlyContinue)) {
            $helper = $null
            $engineInternal = Get-SpecrewEngineInternalRoot -ProjectRoot $ProjectRoot
            if ($engineInternal) { $helper = Join-Path $engineInternal 'continuous-co-review/reviewed-state-digest.ps1' }
            if ($helper -and (Test-Path -LiteralPath $helper -PathType Leaf)) { . $helper }
        }
        if (-not (Get-Command -Name 'Get-ContinuousCoReviewReviewedStateDigest' -ErrorAction SilentlyContinue)) { return '' }
        $state = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $ProjectRoot
        if ($null -eq $state -or -not [bool]$state.ok) { return '' }
        return [string]$state.tree_id
    }
    catch { return '' }
}

function Get-SpecrewReviewRunCoversCurrentSource {
    # W67 (maintainer ruling, 2026-08-26): THE CURRENTNESS QUESTION, ASKED - NOT READ.
    #
    # `currentness` is a field the run wrote about the tree that existed THEN. The validator has
    # recomputed it against the tree that exists now since W38; the block generator went on reading
    # the frozen field, so the two readers of one question could disagree - and did. The block would
    # have put a present-tense claim into review.md that a run covers a tree it does not, in the
    # signoff evidence of the feature whose subject is evidence honesty, with the validator's
    # recompute contradicting it on the same page.
    #
    # So the rule lives here and every reader asks it. Source-aware via DRIFT-007, so RECORDING a
    # review cannot stale it - exact tree equality made every run stale at its own recording commit.
    #
    # FAIL-OPEN when the trees cannot be resolved: "I could not tell" must never manufacture
    # staleness. NOT-COMPARABLE is different and is NOT fail-open - a reviewed tree that has left the
    # object store means the citation can no longer be checked, which is the validator's own reading.
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][AllowNull()]$Result,
        [AllowEmptyString()][string]$CurrentTreeId = ''
    )
    $answer = [pscustomobject]@{ covers = $true; established = $false; reason = 'unresolvable'; cited = ''; current = ''; source = @() }
    if ($null -eq $Result) { return [pscustomobject]@{ covers = $false; established = $true; reason = 'no-result'; cited = ''; current = ''; source = @() } }
    $cited = if ($Result.PSObject.Properties['target_digest']) { [string]$Result.target_digest } else { '' }
    if ([string]::IsNullOrWhiteSpace($CurrentTreeId)) { $CurrentTreeId = Get-SpecrewReviewCurrentTreeId -ProjectRoot $ProjectRoot }
    $answer.cited = $cited
    $answer.current = [string]$CurrentTreeId
    if ([string]::IsNullOrWhiteSpace($cited) -or [string]::IsNullOrWhiteSpace($CurrentTreeId)) { return $answer }
    if ($cited -ceq $CurrentTreeId) {
        return [pscustomobject]@{ covers = $true; established = $true; reason = 'identical'; cited = $cited; current = [string]$CurrentTreeId; source = @() }
    }
    $drift = $null
    if (Get-Command -Name 'Get-SpecrewReviewedTreeSourceDrift' -ErrorAction SilentlyContinue) {
        $drift = Get-SpecrewReviewedTreeSourceDrift -ProjectRoot $ProjectRoot -CitedTreeId $cited -CurrentTreeId $CurrentTreeId
    }
    if ($null -eq $drift -or -not [bool]$drift.comparable) {
        $reason = if ($null -ne $drift) { [string]$drift.reason } else { 'drift-helper-absent' }
        return [pscustomobject]@{ covers = $false; established = $false; reason = $reason; cited = $cited; current = [string]$CurrentTreeId; source = @() }
    }
    if (@($drift.source).Count -gt 0) {
        return [pscustomobject]@{ covers = $false; established = $true; reason = 'source-moved'; cited = $cited; current = [string]$CurrentTreeId; source = @($drift.source) }
    }
    return [pscustomobject]@{ covers = $true; established = $true; reason = 'records-only'; cited = $cited; current = [string]$CurrentTreeId; source = @() }
}

function Get-SpecrewReviewRunCandidates {
    # Every run the store holds that could evidence a review, newest LAST, each carrying the coverage
    # answer for the tree that exists now. Both the qualifying selector and the block's non-coverage
    # arm read this ONE list: keeping two copies of the filter chain is the divergence this whole
    # cycle has been correcting, and it would land here next.
    param([Parameter(Mandatory)][string]$ProjectRoot)
    $campaignsRoot = Join-Path $ProjectRoot '.specrew/review/authority/campaigns'
    if (-not (Test-Path -LiteralPath $campaignsRoot -PathType Container)) { return @() }
    $currentTreeId = Get-SpecrewReviewCurrentTreeId -ProjectRoot $ProjectRoot
    $candidates = [System.Collections.Generic.List[object]]::new()
    foreach ($campaign in @(Get-ChildItem -LiteralPath $campaignsRoot -Directory -ErrorAction SilentlyContinue)) {
        $runsRoot = Join-Path $campaign.FullName 'runs'
        if (-not (Test-Path -LiteralPath $runsRoot -PathType Container)) { continue }
        foreach ($run in @(Get-ChildItem -LiteralPath $runsRoot -Directory -ErrorAction SilentlyContinue)) {
            $resultPath = Join-Path $run.FullName 'result.json'
            if (-not (Test-Path -LiteralPath $resultPath -PathType Leaf)) { continue }
            $result = $null
            try { $result = Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 20 } catch { continue }
            if ($null -eq $result) { continue }
            if ([string]$result.completion -cne 'complete') { continue }
            # DRIFT-199-I001-134: StrictMode-safe. An absent verdict is not a passing one.
            $resultVerdict = if ($result.PSObject.Properties['verdict']) { [string]$result.verdict } else { '' }
            if ($resultVerdict -notin @('pass', 'findings')) { continue }
            # W72 (maintainer ruling, 2026-08-26): THE FROZEN FIELD IS THE QUESTION, NOT A FLOOR.
            #
            # W67 kept `currentness` as a floor on top of the recomputed answer, reasoning that a run
            # which knew it was not current when it ended never was. That reasoning is wrong about what
            # the field measures: it is SNAPSHOT-EXACT, so it reads `snapshot-moved` after ANY commit in
            # the review window - including a records-only one, which DRIFT-007 exists to make harmless.
            # Keeping it as a floor made it DECISIVE, which is precisely the pre-W67 reading W67 was
            # written to replace, reintroduced one layer up.
            #
            # Measured on run-20260826-194901162-77511bab: the floor excluded it from the candidate list
            # before the recomputed answer was consulted at all. A round could be disqualified by the
            # act of writing down what it found.
            #
            # The recomputed, source-aware answer is the answer WHENEVER IT CAN BE ESTABLISHED. The
            # frozen field survives only as a FALLBACK for when it cannot - no git, a collected tree,
            # the helper absent - because then it is the only signal there is, and a run that recorded
            # itself as not-current with no way to check it must not be promoted by our ignorance.
            # Caught by the pre-existing "says so plainly when nothing qualifies" case, which went red
            # when the field was removed outright: its fixture has no object store at all.
            if ([string]$result.validation -cne 'valid') { continue }
            $sourceCount = $null
            if ($result.PSObject.Properties['examined_paths']) {
                # A reviewer's declared paths are free text: trimmed here, where they are parsed, since the shared
                # classifiers take a path exactly as given (feature 207 round 5 sweep).
                # ...and a backslash in them, as a reviewer may write a Windows path, is converted here too: the shared
                # classifiers no longer rewrite (feature 207 round 5 sweep).
                $declared = @(@($result.examined_paths) | ForEach-Object { ([string]$_).Trim().Replace([char]92, [char]47) } | Where-Object { -not [string]::IsNullOrEmpty($_) })
                # Round-13 finding (DRIFT-199-I001-122): a PRESENT empty list is declared ZERO coverage.
                if (@($declared).Count -eq 0) { continue }
                $sourceCount = @($declared | Where-Object { Test-SpecrewDerivedCoverageSourcePath -Path $_ }).Count
                if ($sourceCount -eq 0) { continue }
            }
            $coverage = Get-SpecrewReviewRunCoversCurrentSource -ProjectRoot $ProjectRoot -Result $result -CurrentTreeId $currentTreeId
            if (-not [bool]$coverage.established -and [string]$result.currentness -cne 'current') { continue }
            [void]$candidates.Add([pscustomobject]@{ result = $result; source_count = $sourceCount; coverage = $coverage })
        }
    }
    if ($candidates.Count -eq 0) { return @() }
    # "Latest" is a TIME claim (the DRIFT-120 rule): order by the result's own ended_at, ordinal run
    # id only as the deterministic tie-breaker.
    return @($candidates | Sort-Object -Property @{ Expression = {
                $parsedEnded = [System.DateTimeOffset]::MinValue
                # The [datetime] ConvertFrom-Json made of ended_at is read as that instant, fraction included.
                $endedValue = if ($_.result.PSObject.Properties['ended_at']) { $_.result.ended_at } else { $null }
                if ($endedValue -is [datetime] -or $endedValue -is [System.DateTimeOffset]) { $parsedEnded = [System.DateTimeOffset]$endedValue }
                elseif (-not [string]::IsNullOrWhiteSpace([string]$endedValue)) {
                    $null = [System.DateTimeOffset]::TryParse([string]$endedValue, [cultureinfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::None, [ref]$parsedEnded)
                }
                $parsedEnded
            } }, @{ Expression = { [string]$_.result.run_id } })
}

function Get-SpecrewQualifyingIndependentRun {
    # A run qualifies as evidence of an independent review of code when the store says it completed,
    # with a valid candidate and a reviewed outcome - when, if it declared its coverage at all (W33),
    # that coverage included source - AND when it still COVERS the source that exists now.
    #
    # W67 (maintainer ruling, 2026-08-26): that last clause used to read the run's frozen
    # `currentness` field, so this reader and the validator answered one question two ways. It now
    # asks Get-SpecrewReviewRunCoversCurrentSource, which is the rule the validator has applied since
    # W38. A run that declared nothing is still left eligible on purpose: every reviewer deployed
    # before W33 declares nothing, and refusing them all would wedge the gate shut on the past.
    #
    # EXCLUDED ONLY WHEN NON-COVERAGE IS ESTABLISHED. "The reviewed tree is gone from the object store"
    # is not staleness - it is not knowing, which W38 reports as a WEAK claim and refuses at the
    # validator rather than treating as stale. Dropping such a run here would silence that refusal:
    # the block would say "no run qualifies", the record would validate clean, and a record whose only
    # evidence cannot be checked would have quietly received a pass. Caught by
    # review-record-survives-its-own-commit, which pins exactly that.
    param([Parameter(Mandatory)][string]$ProjectRoot)
    $covering = @(Get-SpecrewReviewRunCandidates -ProjectRoot $ProjectRoot |
            Where-Object { [bool]$_.coverage.covers -or -not [bool]$_.coverage.established })
    if ($covering.Count -eq 0) { return $null }
    return ($covering | Select-Object -Last 1)
}
function Get-SpecrewDerivedIndependenceBlock {
    # The canonical block, byte-stable for a given store state so recomputation can compare it.
    param([Parameter(Mandatory)][string]$ProjectRoot)
    $lines = [System.Collections.Generic.List[string]]::new()
    [void]$lines.Add($script:SpecrewDerivedIndependenceOpen)
    [void]$lines.Add('<!-- Derived from the review authority store. Do not hand-edit: the validator recomputes it. -->')
    $qualifying = Get-SpecrewQualifyingIndependentRun -ProjectRoot $ProjectRoot
    if ($null -eq $qualifying) {
        [void]$lines.Add('- No run in this project''s review store qualifies as an independent review of the current tree.')
        # W67: SAY WHY, when the store can say why. A run that ran and no longer reaches the code is a
        # different fact from no run at all, and the difference is the one a human deciding on signoff
        # needs. The RUN ID is deliberately absent: the validator reads any run id in this block as the
        # evidence the record rests on, so naming one here would turn a statement of non-coverage into
        # a stale citation - the block would say "does not cover" and be read as a claim of coverage.
        #
        # The CITED tree is named and the current one is not, so this text changes only when the store
        # does. Rendering the moved-file list would rewrite the block on every commit, and the block is
        # recomputed and compared at validation.
        $uncovered = @(Get-SpecrewReviewRunCandidates -ProjectRoot $ProjectRoot |
                Where-Object { -not [bool]$_.coverage.covers -and [bool]$_.coverage.established })
        if ($uncovered.Count -gt 0) {
            $newest = ($uncovered | Select-Object -Last 1)
            [void]$lines.Add(('- The most recent completed run reviewed tree {0} and does not cover the current source: source files have changed since it read them.' -f [string]$newest.coverage.cited))
            [void]$lines.Add('- It is evidence about the tree it read. It is not evidence about the code as it stands.')
        }
        [void]$lines.Add('- Any independence this record claims rests on something other than a campaign run, and must say what.')
    }
    else {
        $r = $qualifying.result
        $findingCount = @($r.findings).Count
        [void]$lines.Add(('- Run: {0} (harness {1})' -f [string]$r.run_id, [string]$r.harness_id))
        [void]$lines.Add(('- Outcome: {0}, {1}, {2}, {3} - {4} finding(s)' -f $(if ($r.PSObject.Properties['verdict']) { [string]$r.verdict } else { 'unknown' }), $(if ($r.PSObject.Properties['completion']) { [string]$r.completion } else { 'unknown' }), $(if ($r.PSObject.Properties['currentness']) { [string]$r.currentness } else { 'unknown' }), $(if ($r.PSObject.Properties['validation']) { [string]$r.validation } else { 'unknown' }), $findingCount))
        [void]$lines.Add(('- Reviewed tree: {0}' -f [string]$r.target_digest))
        if ($null -eq $qualifying.source_count) {
            # LABEL, DO NOT LAUNDER. Derived from the KeyContextAI store this branch names
            # run-20260820-083412478-d85dda20 - the 67-second run that read governance artifacts and
            # nothing else - because a run predating W33 declares no coverage and stays eligible so the
            # gate does not wedge shut on the past. Rendering that as a neutral field would lend derived
            # authority to a run nobody can show read the code, which is the defect this block exists to
            # stop. So the block says what is and is not established, in the record, where a reader sees
            # it beside the verdict.
            [void]$lines.Add('- Coverage: UNKNOWN. This run predates the declared-coverage contract, so nothing')
            [void]$lines.Add('  establishes which files it read. It is evidence that a review RAN, not evidence')
            [void]$lines.Add('  that the code was reviewed. Re-run to obtain a run that declares its coverage.')
        }
        else {
            [void]$lines.Add(('- Coverage: {0} source path(s) of {1} declared and checked against the frozen target.' -f [int]$qualifying.source_count, @($r.examined_paths).Count))
        }
    }
    [void]$lines.Add($script:SpecrewDerivedIndependenceClose)
    return ($lines -join "`n")
}

function Get-SpecrewEmbeddedIndependenceBlock {
    # Returns the block as it appears in the record, normalized to LF so a CRLF checkout does not read
    # as a tampered claim.
    # [Parameter(Mandatory)] on a string array rejects an EMPTY ELEMENT, not just an empty array, so
    # AllowEmptyString is what lets a markdown record - which is mostly blank lines - reach this at
    # all. Without it the check threw on every real review.md instead of reading it.
    param([Parameter(Mandatory)][AllowEmptyCollection()][AllowEmptyString()][string[]]$ReviewLines)
    $text = (@($ReviewLines) -join "`n").Replace("`r`n", "`n").Replace("`r", "`n")
    $start = $text.IndexOf($script:SpecrewDerivedIndependenceOpen, [StringComparison]::Ordinal)
    if ($start -lt 0) { return $null }
    $end = $text.IndexOf($script:SpecrewDerivedIndependenceClose, $start, [StringComparison]::Ordinal)
    if ($end -lt 0) { return $null }
    return $text.Substring($start, ($end - $start) + $script:SpecrewDerivedIndependenceClose.Length)
}
# specrew-self-provenance-ok: DRIFT-198-I011-003,DRIFT-198-I011-005,DRIFT-198-I011-006,DRIFT-198-I011-012,DRIFT-199-I001-037,DRIFT-199-I001-120,DRIFT-199-I001-122,DRIFT-199-I001-125,DRIFT-199-I001-126,F-028,F-040,F-047,F-174,DRIFT-199-I001-134; implementation history is recorded for maintainers and is never emitted as consumer instruction
