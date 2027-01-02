Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$sharedGovernancePath = Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'extensions\specrew-speckit\scripts\shared-governance.ps1'
if (-not (Test-Path -LiteralPath $sharedGovernancePath -PathType Leaf)) {
    throw "Missing shared governance helper '$sharedGovernancePath'."
}
. $sharedGovernancePath

$gatePreflightHelperPath = Join-Path $PSScriptRoot 'gate-preflight.ps1'
if (-not (Test-Path -LiteralPath $gatePreflightHelperPath -PathType Leaf)) {
    throw "Missing gate preflight helper '$gatePreflightHelperPath'."
}
. $gatePreflightHelperPath

$sessionManagementHelperPath = Join-Path $PSScriptRoot 'session-management.ps1'
if (-not (Test-Path -LiteralPath $sessionManagementHelperPath -PathType Leaf)) {
    throw "Missing session-management helper '$sessionManagementHelperPath'."
}
. $sessionManagementHelperPath

$featureClaimsHelperPath = Join-Path $PSScriptRoot 'feature-claims.ps1'
if (-not (Test-Path -LiteralPath $featureClaimsHelperPath -PathType Leaf)) {
    throw "Missing feature-claims helper '$featureClaimsHelperPath'."
}
. $featureClaimsHelperPath

$designAnalysisGateHelperPath = Join-Path $PSScriptRoot 'design-analysis-gate.ps1'
if (-not (Test-Path -LiteralPath $designAnalysisGateHelperPath -PathType Leaf)) {
    throw "Missing design-analysis gate helper '$designAnalysisGateHelperPath'."
}
. $designAnalysisGateHelperPath

$sessionConfigHelperPath = Join-Path $PSScriptRoot 'session-config.ps1'
if (-not (Test-Path -LiteralPath $sessionConfigHelperPath -PathType Leaf)) {
    throw "Missing session-config helper '$sessionConfigHelperPath'."
}
. $sessionConfigHelperPath

# T073 / FR-025: the opt-in continuous-co-review signoff-gate wiring seam. The gate DECISION
# module is loaded lazily (only when the gate fires); this file provides the thin flag-check +
# conditional-Assert entry point Invoke-SpecrewBoundaryStateSync calls at the review-signoff
# boundary.
$coReviewGateWiringPath = Join-Path $PSScriptRoot 'continuous-co-review\signoff-gate-wiring.ps1'
if (-not (Test-Path -LiteralPath $coReviewGateWiringPath -PathType Leaf)) {
    throw "Missing continuous-co-review signoff-gate wiring helper '$coReviewGateWiringPath'."
}
. $coReviewGateWiringPath
. (Join-Path $PSScriptRoot 'continuous-co-review\human-authority-store-root.ps1')

function Set-SpecrewBoundaryHumanAuthorityStoreRoot {
    # Feature 207 E86: the sign-off gate reads the human authority store; name it before the gate runs, unless the entry
    # point that loaded this file (the review command) already did. A configured live-engine pin is the only source, as for
    # the authorization sender check; with none, this module's own store, else the installed module's. Each candidate is
    # taken only when its final path lies outside the project; with none, no root is set and an engine inside the project
    # refuses as authority-store-unavailable.
    param([Parameter(Mandatory)][string]$ProjectRoot)
    if (-not [string]::IsNullOrWhiteSpace((Get-ContinuousCoReviewHumanAuthorityStoreRoot))) { return }
    $candidates = @()
    $pin = $null
    $pinReader = Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'extensions/specrew-speckit/scripts/live-engine-resolution.ps1'
    if (Test-Path -LiteralPath (Join-Path $ProjectRoot '.specrew/runtime/live-engine.json') -PathType Leaf) {
        if (Test-Path -LiteralPath $pinReader -PathType Leaf) {
            try { . $pinReader; $pin = Get-SpecrewLiveEnginePin -ProjectRoot $ProjectRoot } catch { $pin = $null }
        }
        if ($null -ne $pin -and [bool]$pin.Valid) { $candidates = @((Join-Path ([string]$pin.Root) 'scripts/internal/bootstrap')) }
    }
    else {
        $candidates = @((Join-Path $PSScriptRoot 'bootstrap')) + @(Get-ContinuousCoReviewInstalledStoreRootCandidates)
    }
    Set-ContinuousCoReviewHumanAuthorityStoreRoot -BootstrapDirectory ([string](Select-ContinuousCoReviewHumanAuthorityStoreRoot -ProjectRoot $ProjectRoot -Candidates $candidates))
}

$scriptRoot = Split-Path -Parent $PSScriptRoot
foreach ($helperName in @('decisions-split.ps1', 'append-only-logs.ps1', 'psd1-sort.ps1', 'auto-detection.ps1')) {
    $helperPath = Join-Path $scriptRoot $helperName
    if (-not (Test-Path -LiteralPath $helperPath -PathType Leaf)) {
        throw "Missing helper '$helperPath'."
    }
    . $helperPath
}

function Get-SpecrewSessionStatePaths {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    $resolvedProjectRoot = Resolve-ProjectPath -Path $ProjectRoot
    return [pscustomobject]@{
        ProjectRoot = $resolvedProjectRoot
        PromptPath  = Join-Path $resolvedProjectRoot '.specrew\last-start-prompt.md'
        ContextPath = Join-Path $resolvedProjectRoot '.specrew\start-context.json'
        IdentityPath = Join-Path $resolvedProjectRoot '.squad\identity\now.md'
        DecisionsPath = Join-Path $resolvedProjectRoot '.squad\decisions.md'
        FeatureJsonPath = Join-Path $resolvedProjectRoot '.specify\feature.json'
    }
}

function ConvertTo-SpecrewFrontmatterValue {
    param([AllowNull()][object]$Value)

    if ($null -eq $Value) {
        return '(none)'
    }

    $stringValue = [string]$Value
    if ([string]::IsNullOrWhiteSpace($stringValue)) {
        return '(none)'
    }

    if ($stringValue -match '^[A-Za-z0-9_\-./:]+$') {
        return $stringValue
    }

    return '"' + ($stringValue.Replace('"', '\"')) + '"'
}

function ConvertFrom-SpecrewFrontmatter {
    param([AllowNull()][string]$Content)

    $frontmatter = [ordered]@{}
    $body = if ($null -eq $Content) { '' } else { $Content }
    if ([string]::IsNullOrWhiteSpace($Content) -or $Content -notmatch '(?ms)^---\s*\r?\n(.*?)\r?\n---\s*\r?\n?(.*)$') {
        return [pscustomobject]@{
            Frontmatter = $frontmatter
            Body        = $body
        }
    }

    $frontmatterBlock = [string]$Matches[1]
    $bodyContent = [string]$Matches[2]
    foreach ($line in ($frontmatterBlock -split '\r?\n')) {
        if ($line -notmatch '^\s*([^:]+):\s*(.*?)\s*$') {
            continue
        }

        $key = $Matches[1].Trim()
        $value = $Matches[2].Trim()
        if ($value.StartsWith('"') -and $value.EndsWith('"') -and $value.Length -ge 2) {
            $value = $value.Substring(1, $value.Length - 2).Replace('\"', '"')
        }

        $frontmatter[$key] = $value
    }

    return [pscustomobject]@{
        Frontmatter = $frontmatter
        Body        = $bodyContent
    }
}

function New-SpecrewMarkdownContent {
    param(
        [Parameter(Mandatory = $true)]
        [System.Collections.Specialized.OrderedDictionary]$Frontmatter,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Body
    )

    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add('---') | Out-Null
    foreach ($entry in $Frontmatter.GetEnumerator()) {
        $lines.Add(('{0}: {1}' -f $entry.Key, (ConvertTo-SpecrewFrontmatterValue -Value $entry.Value))) | Out-Null
    }
    $lines.Add('---') | Out-Null
    $lines.Add('') | Out-Null

    $trimmedBody = $Body.Trim()
    if (-not [string]::IsNullOrWhiteSpace($trimmedBody)) {
        $lines.Add($trimmedBody) | Out-Null
        $lines.Add('') | Out-Null
    }

    return ($lines -join [Environment]::NewLine)
}

function Get-SpecrewPathRootKind {
    # What kind of path this is on ANY operating system, so a path written on one machine is read the same on another:
    #   'absolute'       - a drive letter with a separator (C:\x, C:/x), a UNC path (\\server\share, //server/share),
    #                      or a path this OS calls rooted;
    #   'drive-relative' - a drive letter with no separator (C:x), which names no fixed folder on any OS;
    #   'relative'       - anything else, a relative path that merely contains a colon included.
    # [IO.Path]::IsPathRooted alone answers for this OS only: on Linux it calls C:\x relative, and a caller that then
    # joins it under the project root reads another machine's path as a folder inside this one.
    param([AllowNull()][AllowEmptyString()][string]$Path)

    if ([string]::IsNullOrEmpty($Path)) { return 'relative' }
    if ($Path -match '^[A-Za-z]:[\\/]') { return 'absolute' }
    if ($Path -match '^[A-Za-z]:') { return 'drive-relative' }
    if ($Path -match '^[\\/]{2}[^\\/]') { return 'absolute' }
    if ([System.IO.Path]::IsPathRooted($Path)) { return 'absolute' }
    return 'relative'
}

function Test-SpecrewPathInsideProject {
    # F-206 T023 (FR-001, bug list item 23): whether a path is the project root or below it. Both sides are made full
    # and compared whole-segment, so a sibling whose name starts the same ('proj' and 'proj-sibling') is outside.
    # Case is ignored where the usual file system ignores it (Windows, macOS) and kept elsewhere.
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [AllowNull()][AllowEmptyString()][string]$Path
    )

    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    # A drive-relative path names no fixed folder, and another OS's absolute path (C:\x on Linux, a UNC path this OS
    # does not root) is a place on another machine: neither is inside. Joining either under the root would make it so.
    $kind = Get-SpecrewPathRootKind -Path $Path
    if ($kind -eq 'drive-relative') { return $false }
    if ($kind -eq 'absolute' -and -not [System.IO.Path]::IsPathRooted($Path)) { return $false }
    try {
        $rootFull = [System.IO.Path]::GetFullPath($ProjectRoot).TrimEnd('\', '/')
        $pathFull = [System.IO.Path]::GetFullPath($(if ($kind -eq 'absolute') { $Path } else { Join-Path $rootFull $Path })).TrimEnd('\', '/')
    }
    catch {
        return $false
    }

    # Case semantics come from the volume, through the one path-identity primitive, never from the OS family.
    # 'distinct' when undetermined (and Ordinal when the primitive is unreachable): a doubtful path is outside.
    if (-not (Get-Command -Name 'Get-ContinuousCoReviewPathComparison' -ErrorAction SilentlyContinue)) {
        $pathIdentityHelper = Join-Path $PSScriptRoot 'continuous-co-review/path-identity.ps1'
        if (Test-Path -LiteralPath $pathIdentityHelper -PathType Leaf) { . $pathIdentityHelper }
    }
    $comparison = [System.StringComparison]::Ordinal
    if (Get-Command -Name 'Get-ContinuousCoReviewPathComparison' -ErrorAction SilentlyContinue) {
        try { $comparison = Get-ContinuousCoReviewPathComparison -Path $rootFull -WhenUndetermined 'distinct' } catch { $comparison = [System.StringComparison]::Ordinal }
    }
    if ([string]::Equals($pathFull, $rootFull, $comparison)) { return $true }
    $lexicallyInside = $false
    foreach ($separator in @([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)) {
        if ($pathFull.StartsWith($rootFull + $separator, $comparison)) { $lexicallyInside = $true }
    }
    if (-not $lexicallyInside) { return $false }

    # Round 1, F3: the comparison above is lexical, so a junction or symlink below the root would pass while it leads
    # into another checkout. Every existing component below the root is classified by the one reparse-point policy
    # (read and called, not changed); a component that redirects is outside, and so is any answer that cannot be
    # established (the policy unreachable, or a component that cannot be read). Cloud placeholders redirect nothing.
    if (-not (Get-Command -Name 'Get-SpecrewReparseTagDisposition' -ErrorAction SilentlyContinue)) {
        $reparsePolicy = Join-Path $PSScriptRoot 'continuous-co-review/reparse-tag-policy.ps1'
        if (Test-Path -LiteralPath $reparsePolicy -PathType Leaf) { . $reparsePolicy }
    }
    if (-not (Get-Command -Name 'Get-SpecrewReparseTagDisposition' -ErrorAction SilentlyContinue)) { return $false }
    $walked = $rootFull
    $separators = [char[]]@([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    foreach ($segment in @($pathFull.Substring($rootFull.Length).Split($separators, [System.StringSplitOptions]::RemoveEmptyEntries))) {
        $walked = Join-Path $walked $segment
        if (-not (Test-Path -LiteralPath $walked)) { break }
        try {
            if ([string](Get-SpecrewReparseTagDisposition -Path $walked).disposition -ceq 'refuse-link') { return $false }
        }
        catch {
            return $false
        }
    }
    return $true
}

function ConvertTo-SpecrewIdentityFeaturePath {
    # F-206 T023 (bug list item 23): the tracked identity file (.squad/identity/now.md) carries the feature path
    # relative to the project, with forward slashes, so a clone elsewhere, or another machine, reads its own
    # checkout and never another one. A path outside the project, or none, is recorded as '(none)'.
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [AllowNull()][AllowEmptyString()][string]$FeaturePath
    )

    if ([string]::IsNullOrWhiteSpace($FeaturePath) -or $FeaturePath -eq '(none)') { return '(none)' }
    if (-not (Test-SpecrewPathInsideProject -ProjectRoot $ProjectRoot -Path $FeaturePath)) { return '(none)' }
    $rootFull = [System.IO.Path]::GetFullPath($ProjectRoot)
    $pathFull = [System.IO.Path]::GetFullPath($(if ((Get-SpecrewPathRootKind -Path $FeaturePath) -eq 'absolute') { $FeaturePath } else { Join-Path $rootFull $FeaturePath }))
    $relative = [System.IO.Path]::GetRelativePath($rootFull, $pathFull) -replace '\\', '/'
    if ([string]::IsNullOrWhiteSpace($relative) -or $relative -eq '.') { return '(none)' }
    return $relative
}

function Get-SpecrewSessionStateFromFrontmatter {
    param(
        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$Frontmatter
    )

    $featureRef = if ($Frontmatter.Contains('session_state_feature')) { [string]$Frontmatter['session_state_feature'] } else { $null }
    $boundaryType = if ($Frontmatter.Contains('session_state_boundary')) { [string]$Frontmatter['session_state_boundary'] } else { $null }
    if ([string]::IsNullOrWhiteSpace($featureRef) -and [string]::IsNullOrWhiteSpace($boundaryType)) {
        return $null
    }

    return [pscustomobject]@{
        feature_ref      = if ([string]::IsNullOrWhiteSpace($featureRef) -or $featureRef -eq '(none)') { $null } else { $featureRef }
        boundary_type    = if ([string]::IsNullOrWhiteSpace($boundaryType) -or $boundaryType -eq '(none)') { $null } else { $boundaryType }
        iteration_number = if ($Frontmatter.Contains('session_state_iteration') -and $Frontmatter['session_state_iteration'] -ne '(none)') { [string]$Frontmatter['session_state_iteration'] } else { $null }
        task_id          = if ($Frontmatter.Contains('session_state_task') -and $Frontmatter['session_state_task'] -ne '(none)') { [string]$Frontmatter['session_state_task'] } else { $null }
        auth_commit_hash = if ($Frontmatter.Contains('session_state_auth_commit') -and $Frontmatter['session_state_auth_commit'] -ne '(none)') { [string]$Frontmatter['session_state_auth_commit'] } else { $null }
        recorded_at      = if ($Frontmatter.Contains('session_state_recorded_at') -and $Frontmatter['session_state_recorded_at'] -ne '(none)') { [string]$Frontmatter['session_state_recorded_at'] } else { $null }
        feature_path     = if ($Frontmatter.Contains('session_state_feature_path') -and $Frontmatter['session_state_feature_path'] -ne '(none)') { [string]$Frontmatter['session_state_feature_path'] } else { $null }
        active           = if ($Frontmatter.Contains('session_state_active')) { [string]$Frontmatter['session_state_active'] } else { 'true' }
    }
}

function Resolve-SpecrewFeatureRef {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [AllowNull()]
        [string]$FeatureRef
    )

    if ([string]::IsNullOrWhiteSpace($FeatureRef)) {
        return $null
    }

    $trimmedFeatureRef = $FeatureRef.Trim()
    if ($trimmedFeatureRef -match '^[A-Za-z]:\\' -or $trimmedFeatureRef.StartsWith('\\')) {
        return Split-Path -Leaf $trimmedFeatureRef
    }

    if ($trimmedFeatureRef -match '^specs[\\/]') {
        return Split-Path -Leaf $trimmedFeatureRef
    }

    return $trimmedFeatureRef
}

function Resolve-SpecrewFeatureDirectory {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [AllowNull()]
        [string]$FeatureRef
    )

    $resolvedFeatureRef = Resolve-SpecrewFeatureRef -ProjectRoot $ProjectRoot -FeatureRef $FeatureRef
    if ([string]::IsNullOrWhiteSpace($resolvedFeatureRef)) {
        return $null
    }

    return Join-Path (Resolve-ProjectPath -Path $ProjectRoot) ('specs\' + $resolvedFeatureRef)
}

function Get-SpecrewFeatureNumber {
    param([AllowNull()][string]$FeatureRef)

    if ([string]::IsNullOrWhiteSpace($FeatureRef)) {
        return $null
    }

    if ($FeatureRef -match '^(?<number>\d{3})[-_]') {
        return $Matches['number']
    }

    return $null
}

function Get-SpecrewCurrentBranchName {
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    $branchOutput = @(& git -C $ProjectRoot branch --show-current 2>$null)
    if ($LASTEXITCODE -eq 0 -and $branchOutput.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace($branchOutput[0])) {
        return $branchOutput[0].ToString().Trim()
    }

    return $null
}

function Sync-SpecrewFeatureClaimForBoundary {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$BoundaryType,

        [AllowNull()]
        [string]$FeatureRef,

        [Parameter(Mandatory = $true)]
        [string]$NowUtc
    )

    if ([string]::IsNullOrWhiteSpace($FeatureRef)) {
        return
    }

    $branchName = Get-SpecrewCurrentBranchName -ProjectRoot $ProjectRoot
    if ([string]::IsNullOrWhiteSpace($branchName)) {
        $branchName = $FeatureRef
    }

    if ($BoundaryType -eq 'specify') {
        Add-FeatureClaim -ProjectRoot $ProjectRoot -FeatureId $FeatureRef -ClaimedBy (Get-SpecrewCoarseIdentity) -BranchName $branchName -NowUtc $NowUtc
        return
    }

    if ($BoundaryType -eq 'feature-closeout') {
        # 202 T032 (B4F-146's class): the claim is removed when the human APPROVES the feature closeout
        # (Invoke-SpecrewFeatureCloseoutRelease, from Add-SpecrewBoundaryAuthorization), never when it is asked for.
        return
    }

    Update-FeatureClaim -ProjectRoot $ProjectRoot -FeatureId $FeatureRef -ClaimedBy (Get-SpecrewCoarseIdentity) -BranchName $branchName -NowUtc $NowUtc
}

function Get-SpecrewBoundaryOrder {
    return @(Get-SpecrewCanonicalBoundaryTypes)
}

function Resolve-SpecrewBoundaryAuthCommitHash {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [AllowNull()]
        [string]$AuthCommitHash
    )

    $resolvedHead = @(& git -C $ProjectRoot rev-parse --verify HEAD 2>$null)
    if ($LASTEXITCODE -ne 0 -or $resolvedHead.Count -eq 0) {
        throw 'Failed to resolve the current HEAD commit hash.'
    }
    $candidateHead = $resolvedHead[0].ToString().Trim().ToLowerInvariant()
    if ($candidateHead -notmatch '^[0-9a-f]{40}$') {
        throw 'Failed to resolve the current HEAD commit hash.'
    }

    if ([string]::IsNullOrWhiteSpace($AuthCommitHash) -or $AuthCommitHash -eq 'HEAD') {
        return $candidateHead
    }

    $requested = $AuthCommitHash.Trim()
    $resolvedRequested = @(& git -C $ProjectRoot rev-parse --verify ("{0}^{{commit}}" -f $requested) 2>$null)
    if ($LASTEXITCODE -ne 0 -or $resolvedRequested.Count -eq 0) {
        throw "Boundary commit hash '$requested' does not resolve to a commit in the project repository."
    }
    $candidateRequested = $resolvedRequested[0].ToString().Trim().ToLowerInvariant()
    if ($candidateRequested -ne $candidateHead) {
        throw "Boundary commit hash '$candidateRequested' is stale; the actual current boundary commit is HEAD '$candidateHead'. Commit the boundary artifacts first, then sync that exact commit."
    }

    return $candidateHead
}

function New-SpecrewSessionState {
    param(
        [Parameter(Mandatory = $true)]
        [string]$BoundaryType,

        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [AllowNull()]
        [string]$FeatureRef,

        [AllowNull()]
        [string]$IterationNumber,

        [AllowNull()]
        [string]$TaskId,

        [AllowNull()]
        [string]$AuthCommitHash
    )

    $resolvedFeatureRef = Resolve-SpecrewFeatureRef -ProjectRoot $ProjectRoot -FeatureRef $FeatureRef
    $featurePath = Resolve-SpecrewFeatureDirectory -ProjectRoot $ProjectRoot -FeatureRef $resolvedFeatureRef
    $recordedAt = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')

    # AN EMPTY ITERATION NUMBER MUST NEVER PERSIST AS IF IT WERE A VALUE (maintainer ruling 2026-08-12).
    #
    # This recorded whatever the agent typed, INCLUDING NOTHING - no derivation, no check against disk -
    # and two boundaries then advanced against state that could not support the third. The plan gate
    # fails closed correctly, two stages too late. Measured across three dogfood runs from the SAME
    # machinery:
    #
    #   Claude   ran sync WITH -IterationNumber 001        -> registered, plan authorized
    #   Codex    scaffolded iterations/001, synced WITHOUT -> directory on disk, controller blank
    #   Copilot  never reached the sanctioned sync         -> neither
    #
    # Three harnesses, three outcomes, one contract: the differing results are evidence that the CONTRACT
    # is underspecified, not that the agents differ. So the controller derives it rather than trusting
    # what it was handed, and REFUSES when it cannot - fail closed HERE, not two gates later.
    #
    # "sync needs -IterationNumber" was already a known trap in the maintainer's own records. It has now
    # cost a dogfood run, which is the argument for fixing it in the controller rather than documenting
    # it a second time: a trap that must be remembered is not a contract.
    $effectiveIteration = Normalize-SpecrewIterationNumber -IterationNumber $IterationNumber
    if ([string]::IsNullOrWhiteSpace($effectiveIteration)) {
        $derived = Resolve-SpecrewIterationStateTruthDirectory -FeaturePath $featurePath -IterationNumber $null
        if ($null -ne $derived) { $effectiveIteration = Normalize-SpecrewIterationNumber -IterationNumber $derived.Name }
    }
    # CLARIFY IS EXEMPT, because it runs BEFORE the plan boundary creates iterations/001/ - the same reason
    # specify is. Measured on a consumer project (B4F-039): a brand-new feature's clarify sync refused with a
    # message telling the crew to create the iteration first, which only a LATER boundary does. The refusal's
    # own remedy could not clear its own condition: remedy-wrong-for-state, the B4F-030 family. It shipped
    # since aa25909b because the suite covering this script both passes -IterationNumber and seeds
    # iterations/001, so the pre-plan state was never exercised here until the fixture below was added.
    if ([string]::IsNullOrWhiteSpace($effectiveIteration) -and $BoundaryType -notin @('before-specify', 'specify', 'clarify', 'feature-closeout')) {
        # The -f is bound to the WHOLE message. It used to bind to the last string of the `+` chain only, so
        # `{0}` rendered verbatim and the one concrete thing the message had to offer - where it looked - was
        # the one thing it did not say.
        $iterationsRoot = Join-Path $featurePath 'iterations'
        throw (("Specrew cannot record this boundary because it does not know which iteration it belongs to. " +
            "No iteration was given and none was found under {0}. " +
            "Create the iteration first (the plan boundary scaffolds `iterations/001/`), or pass -IterationNumber with the one you mean.") -f $iterationsRoot)
    }

    return [pscustomobject]@{
        boundary_type    = $BoundaryType
        feature_ref      = $resolvedFeatureRef
        feature_number   = Get-SpecrewFeatureNumber -FeatureRef $resolvedFeatureRef
        feature_path     = $featurePath
        iteration_number = $effectiveIteration
        task_id          = if ([string]::IsNullOrWhiteSpace($TaskId)) { $null } else { $TaskId.Trim() }
        auth_commit_hash = if ([string]::IsNullOrWhiteSpace($AuthCommitHash)) { $null } else { $AuthCommitHash.Trim() }
        recorded_at      = $recordedAt
        # 202 T032: active at every arrival, feature-closeout included. The feature stops being active when the
        # human approves its closeout; the approval's capture writes `false`.
        active           = 'true'
    }
}

function Get-SpecrewPromptBody {
    param([pscustomobject]$SessionState)

    if ($SessionState.active -eq 'false') {
        # The same text the feature-closeout approval's capture writes (202 T032).
        return (Get-SpecrewInactivePromptBody -FeatureRef $SessionState.feature_ref -Boundary $SessionState.boundary_type -RecordedAt $SessionState.recorded_at -AuthCommitHash $SessionState.auth_commit_hash)
    }

    return @"
# Specrew Session State

- Active feature: $($SessionState.feature_ref)
- Current boundary: $($SessionState.boundary_type)
- Iteration: $(if ($SessionState.iteration_number) { $SessionState.iteration_number } else { '(none)' })
- Task: $(if ($SessionState.task_id) { $SessionState.task_id } else { '(none)' })
- Recorded at: $($SessionState.recorded_at)
- Authorization commit: $(if ($SessionState.auth_commit_hash) { $SessionState.auth_commit_hash } else { '(none)' })
"@
}

function Get-SpecrewIdentityBody {
    param([pscustomobject]$SessionState)

    if ($SessionState.active -eq 'false') {
        return @"
# What We're Focused On

No active feature. Last completed feature: $(if ($SessionState.feature_ref) { $SessionState.feature_ref } else { '(none)' }) at the $($SessionState.boundary_type) boundary ($($SessionState.recorded_at)).
"@
    }

    return @"
# What We're Focused On

Feature $($SessionState.feature_ref) is active at the $($SessionState.boundary_type) boundary.

- Iteration: $(if ($SessionState.iteration_number) { $SessionState.iteration_number } else { '(none)' })
- Task: $(if ($SessionState.task_id) { $SessionState.task_id } else { '(none)' })
- Recorded at: $($SessionState.recorded_at)
"@
}

function Update-SpecrewMarkdownStateFile {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [pscustomobject]$SessionState,

        [Parameter(Mandatory = $true)]
        [string]$DefaultBody,

        [AllowNull()]
        [System.Collections.IDictionary]$AdditionalFrontmatter,

        [AllowNull()]
        [string]$PreferredBody,

        [switch]$UsePreferredBody,

        [AllowNull()]
        [string]$SchemaVersion
    )

    $existingContent = if (Test-Path -LiteralPath $Path -PathType Leaf) {
        Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    }
    else {
        ''
    }

    $parsed = ConvertFrom-SpecrewFrontmatter -Content $existingContent
    $frontmatter = [ordered]@{}
    foreach ($entry in $parsed.Frontmatter.GetEnumerator()) {
        if ($entry.Key -like 'session_state_*') {
            continue
        }

        if ($entry.Key -eq 'updated_at') {
            continue
        }

        $frontmatter[$entry.Key] = $entry.Value
    }

    if ($null -ne $AdditionalFrontmatter) {
        foreach ($entry in $AdditionalFrontmatter.GetEnumerator()) {
            $frontmatter[[string]$entry.Key] = $entry.Value
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($SchemaVersion)) {
        $frontmatter['schema'] = $SchemaVersion
    }

    $frontmatter['updated_at'] = $SessionState.recorded_at
    $frontmatter['session_state_active'] = $SessionState.active
    $frontmatter['session_state_boundary'] = $SessionState.boundary_type
    $frontmatter['session_state_feature'] = if ($SessionState.feature_ref) { $SessionState.feature_ref } else { '(none)' }
    $frontmatter['session_state_feature_path'] = if ($SessionState.feature_path) { $SessionState.feature_path } else { '(none)' }
    $frontmatter['session_state_iteration'] = if ($SessionState.iteration_number) { $SessionState.iteration_number } else { '(none)' }
    $frontmatter['session_state_task'] = if ($SessionState.task_id) { $SessionState.task_id } else { '(none)' }
    $frontmatter['session_state_auth_commit'] = if ($SessionState.auth_commit_hash) { $SessionState.auth_commit_hash } else { '(none)' }
    $frontmatter['session_state_recorded_at'] = $SessionState.recorded_at

    $body = if ($UsePreferredBody) {
        if ([string]::IsNullOrWhiteSpace($PreferredBody)) { $DefaultBody } else { $PreferredBody.Trim() }
    }
    elseif ([string]::IsNullOrWhiteSpace($parsed.Body)) {
        $DefaultBody
    }
    else {
        $parsed.Body.Trim()
    }
    $content = New-SpecrewMarkdownContent -Frontmatter $frontmatter -Body $body
    Write-FileAtomically -Path $Path -Content ($content.TrimEnd() + [Environment]::NewLine)
}

function Write-FileAtomically {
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
            throw "Atomic write did not create '$tempPath'."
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

function Get-SpecrewPendingVerdictStopPath {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    return Join-Path (Resolve-ProjectPath -Path $ProjectRoot) '.specrew\runtime\pending-verdict-stop.md'
}

function Sync-SpecrewPendingVerdictStopArtifact {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [pscustomobject]$SessionState
    )

    $artifactPath = Get-SpecrewPendingVerdictStopPath -ProjectRoot $ProjectRoot
    $pendingState = Get-SpecrewPendingVerdictState -ProjectRoot $ProjectRoot
    # FR-066 (amended 2026-08-03): `RecordStatus` exists so a caller can tell "no verdict is
    # pending" apart from "the crossing could not be recorded". Before this, both resolved to
    # HasPendingVerdict=$false and were indistinguishable on the wire, which is why nothing
    # downstream branched on the failure. `IsFirstBoundary` is threaded for the same reason: it was
    # computed in shared-governance and had no consumer anywhere in the tree.
    $result = [pscustomobject]@{
        HasPendingVerdict = $false
        RecordStatus      = 'established'
        FailureReason     = $null
        IsFirstBoundary   = if ($null -ne $pendingState) { [bool]$pendingState.IsFirstBoundary } else { $false }
        Path              = $artifactPath
        Boundary          = $null
        ApprovalPhrase    = $null
        Marker            = $null
        CrossingId        = $null
        BoundaryCommitHash = $null
        ArtifactStateKind = $null
        ArtifactStateId   = $null
    }

    if ($null -eq $pendingState -or -not [bool]$pendingState.HasPendingVerdict) {
        if (Test-Path -LiteralPath $artifactPath -PathType Leaf) {
            Remove-Item -LiteralPath $artifactPath -Force -ErrorAction Stop
        }
        return $result
    }

    # FR-068 (T090). The crossing IS pending, so capture stays live — but the stage owes evidence it
    # has not produced, and this artifact is what the packet renderer reads the MARKER out of. Writing
    # it here would hand over an approval phrase and a verdict marker for an empty increment, which is
    # exactly what the requirement forbids: suppressing the demand in the provider while still
    # supplying the marker through this file would be a partial correction under a complete-sounding
    # claim (the T082 shape, one surface over). Found by asking who else consumes the marker.
    if ($pendingState.PSObject.Properties.Name -contains 'StageEvidenceAbsent' -and [bool]$pendingState.StageEvidenceAbsent) {
        if (Test-Path -LiteralPath $artifactPath -PathType Leaf) {
            Remove-Item -LiteralPath $artifactPath -Force -ErrorAction Stop
        }
        $result.RecordStatus = 'stage-evidence-absent'
        $result.FailureReason = ("the '{0}' stage has not produced: {1}" -f [string]$pendingState.PendingToMarkerBoundary, (@($pendingState.StageEvidenceMissing) -join ', '))
        return $result
    }

    $fromMarkerBoundary = [string]$pendingState.PendingFromMarkerBoundary
    $toMarkerBoundary = [string]$pendingState.PendingToMarkerBoundary
    if ([string]::IsNullOrWhiteSpace($fromMarkerBoundary) -or [string]::IsNullOrWhiteSpace($toMarkerBoundary)) {
        if (Test-Path -LiteralPath $artifactPath -PathType Leaf) {
            Remove-Item -LiteralPath $artifactPath -Force -ErrorAction Stop
        }
        return $result
    }

    $boundary = ('{0} -> {1}' -f $fromMarkerBoundary, $toMarkerBoundary)
    $approvalPhrase = ('approved for {0}' -f $toMarkerBoundary)
    # FR-024 (T014): the marker carries the crossing identity when the pending state has one.
    $marker = if ([string]::IsNullOrWhiteSpace([string]$pendingState.CrossingId)) { ('<!-- SPECREW-VERDICT-BOUNDARY: {0} -->' -f $boundary) } else { ('<!-- SPECREW-VERDICT-BOUNDARY: {0} @ {1} -->' -f $boundary, [string]$pendingState.CrossingId) }
    $lastAuthorized = if ([string]::IsNullOrWhiteSpace([string]$pendingState.LastAuthorizedBoundary)) { '(none recorded yet)' } else { [string]$pendingState.LastAuthorizedBoundary }
    $featureRef = if ([string]::IsNullOrWhiteSpace([string]$SessionState.feature_ref)) { '(none)' } else { [string]$SessionState.feature_ref }
    $boundaryCommit = if ([string]::IsNullOrWhiteSpace([string]$pendingState.BoundaryCommitHash)) { '(none)' } else { [string]$pendingState.BoundaryCommitHash }
    $crossingId = if ([string]::IsNullOrWhiteSpace([string]$pendingState.CrossingId)) { '(legacy-unscoped)' } else { [string]$pendingState.CrossingId }
    $artifactStateKind = if ([string]::IsNullOrWhiteSpace([string]$pendingState.ArtifactStateKind)) { '(none)' } else { [string]$pendingState.ArtifactStateKind }
    $artifactStateId = if ([string]::IsNullOrWhiteSpace([string]$pendingState.ArtifactStateId)) { '(none)' } else { [string]$pendingState.ArtifactStateId }
    $workingBoundary = if ([string]::IsNullOrWhiteSpace([string]$pendingState.WorkingBoundary)) { [string]$SessionState.boundary_type } else { [string]$pendingState.WorkingBoundary }
    $recordedAt = if ([string]::IsNullOrWhiteSpace([string]$SessionState.recorded_at)) {
        (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    }
    else {
        try { ([datetimeoffset]$SessionState.recorded_at).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') }
        catch { ([string]$SessionState.recorded_at).Trim() }
    }

    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add('# Specrew Pending Verdict Stop') | Out-Null
    $lines.Add('') | Out-Null
    $lines.Add('STOP NOW for human verdict. Render the full six-section boundary re-entry packet, using the exact values below. Do not infer the marker from the phase you are about to enter.') | Out-Null
    $lines.Add('') | Out-Null
    $lines.Add(('Boundary to ask for: {0}' -f $boundary)) | Out-Null
    $lines.Add(('Human approval phrase: {0}' -f $approvalPhrase)) | Out-Null
    $lines.Add('Approval choice: {0}' -f $approvalPhrase) | Out-Null
    $lines.Add('Numeric labels are non-authoritative; reply with the full human approval phrase.') | Out-Null
    $lines.Add('Marker last line exactly:') | Out-Null
    $lines.Add($marker) | Out-Null
    $lines.Add('') | Out-Null
    $lines.Add(('Working boundary: {0}' -f $workingBoundary)) | Out-Null
    $lines.Add(('Last authorized boundary: {0}' -f $lastAuthorized)) | Out-Null
    $lines.Add(('Feature: {0}' -f $featureRef)) | Out-Null
    $lines.Add(('Crossing ID: {0}' -f $crossingId)) | Out-Null
    $lines.Add(('Boundary commit hash: {0}' -f $boundaryCommit)) | Out-Null
    $lines.Add(('Artifact state: {0} {1}' -f $artifactStateKind, $artifactStateId)) | Out-Null
    $lines.Add(('Multi-boundary gap: {0}' -f ([bool]$pendingState.IsMultiBoundaryGap).ToString().ToLowerInvariant())) | Out-Null
    $lines.Add(('Recorded at: {0}' -f $recordedAt)) | Out-Null
    $lines.Add('') | Out-Null
    # Feature 206 T036 (FR-018, bug list item 44): at the closeout arrival, name what the governance check will refuse
    # in the hardening gate once the verdict moves plan.md to complete, so the human sees it before approving.
    if ($toMarkerBoundary -ceq 'iteration-closeout' -and (Get-Command -Name 'Get-SpecrewCloseoutOpenHardeningItems' -ErrorAction SilentlyContinue)) {
        try {
            $closeoutPaths = Resolve-SpecrewCrossingMirrorPaths -ProjectRoot $ProjectRoot -FeatureRef ([string]$SessionState.feature_ref) -IterationNumber ([string]$SessionState.iteration_number)
            if ($null -ne $closeoutPaths -and -not [string]::IsNullOrWhiteSpace([string]$closeoutPaths.IterationDir)) {
                $openItems = @(Get-SpecrewCloseoutOpenHardeningItems -IterationDirectory ([string]$closeoutPaths.IterationDir) -ProjectRoot $ProjectRoot)
                if ($openItems.Count -gt 0) {
                    $lines.Add('Open in quality/hardening-gate.md (name these in the packet''s What Needs Your Review; the governance check refuses a complete iteration that still has them):') | Out-Null
                    foreach ($item in $openItems) { $lines.Add(('- {0}' -f $item)) | Out-Null }
                    $lines.Add('') | Out-Null
                }
            }
        }
        catch { $null = $_ }
    }
    $lines.Add('After rendering the packet, stop. Do not record authorization yourself; the Stop/UserPromptSubmit verdict capture writes authorization only after the human replies.') | Out-Null
    $lines.Add('') | Out-Null
    # W45 (2026-08-22): the spurious re-ask. On a host whose capture lands only at Stop, the controller
    # cannot show the verdict DURING the turn that is processing it. A session that verified mid-turn
    # saw "unauthorized", asked again, and the capture landed at that very turn's Stop - one wasted
    # approval cycle and a confused human, at every boundary. The artifact the session reads mid-turn
    # is the right place to say what an in-flight verdict looks like and what to do with it.
    # W52 part 2: the standing coverage line - the human sees coverage drift at every stop they
    # already read, and the number climbing is its own alarm. Rendered into the packet verbatim.
    if (Get-Command -Name 'Get-SpecrewReviewCoverageLine' -ErrorAction SilentlyContinue) {
        try {
            $coverageLine = [string](Get-SpecrewReviewCoverageLine -ProjectRoot $paths.ProjectRoot)
            if (-not [string]::IsNullOrWhiteSpace($coverageLine)) {
                $lines.Add(('Coverage line (include it verbatim in the packet''s Why I Stopped): {0}' -f $coverageLine)) | Out-Null
                $lines.Add('') | Out-Null
            }
        }
        catch { $null = $_ }
    }
    # Feature 207 iteration 003 T011 (FR-082): the plan approval shows whether the iteration is before a release, which
    # decides what its review sign-off will ask.
    if ($toMarkerBoundary -ceq 'plan' -and (Get-Command -Name 'Get-SpecrewIterationBeforeRelease' -ErrorAction SilentlyContinue)) {
        $planIteration = if ([string]::IsNullOrWhiteSpace([string]$SessionState.iteration_number)) { '001' } else { [string]$SessionState.iteration_number }
        $releaseStatement = Get-SpecrewIterationBeforeRelease -ProjectRoot $ProjectRoot -FeatureRef ([string]$SessionState.feature_ref) -IterationNumber $planIteration
        $lines.Add(('Before a release line (include it verbatim in the packet''s What Needs Your Review): {0}' -f $releaseStatement.Sentence)) | Out-Null
        $lines.Add('') | Out-Null
    }
    # Feature 207 iteration 002 T006 follow-up: at the review sign-off, the count of findings the human closed by a typed
    # defer or drop line, as the sign-off gate of this same run read it from the campaign's finding ledger. Absent when there
    # is none, and when the gate did not run.
    if ($toMarkerBoundary -ceq 'review-signoff') {
        $closureVariable = Get-Variable -Name 'ContinuousCoReviewSignoffTypedClosureLine' -Scope Script -ErrorAction SilentlyContinue
        $closureLine = if ($null -ne $closureVariable) { [string]$closureVariable.Value } else { '' }
        if (-not [string]::IsNullOrWhiteSpace($closureLine)) {
            $lines.Add(('Deferred findings line (include it verbatim in the packet''s What Needs Your Review): {0}' -f $closureLine)) | Out-Null
            $lines.Add('') | Out-Null
        }
        # Feature 207 iteration 003 T010 (FR-096): each finding the sign-off leaves behind, and that it is partial.
        $leftVariable = Get-Variable -Name 'ContinuousCoReviewSignoffLeftBehindLines' -Scope Script -ErrorAction SilentlyContinue
        $leftBehind = @(if ($null -ne $leftVariable) { $leftVariable.Value | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } })
        if ($leftBehind.Count -gt 0) {
            $lines.Add('Left behind by this sign-off (include each line verbatim in the packet''s What Needs Your Review):') | Out-Null
            foreach ($left in $leftBehind) { $lines.Add(('- {0}' -f (([string]$left) -replace '\s+', ' '))) | Out-Null }
            $lines.Add('') | Out-Null
        }
    }
    $lines.Add('AUTHORITY IN FLIGHT: if the human''s immediately-preceding turn is the bare approval phrase above, that verdict IS given - the hooks may not have recorded it yet, because on some hosts capture lands only at end-of-turn. Do not ask again. Proceed on it, and verify the recorded authorization at the START of your next turn rather than blocking mid-turn. If it is still unrecorded THEN, ask once - and only then.') | Out-Null

    Write-FileAtomically -Path $artifactPath -Content (($lines -join [Environment]::NewLine) + [Environment]::NewLine)

    $result.HasPendingVerdict = $true
    $result.Boundary = $boundary
    $result.ApprovalPhrase = $approvalPhrase
    $result.Marker = $marker
    $result.CrossingId = $pendingState.CrossingId
    $result.BoundaryCommitHash = $pendingState.BoundaryCommitHash
    $result.ArtifactStateKind = $pendingState.ArtifactStateKind
    $result.ArtifactStateId = $pendingState.ArtifactStateId
    return $result
}

function Get-SpecrewMarkdownMetadataValue {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Content,

        [Parameter(Mandatory = $true)]
        [string]$Label
    )

    $pattern = '(?m)^\*\*' + [regex]::Escape($Label) + '\*\*:\s*(?<value>.+?)\s*$'
    $match = [regex]::Match($Content, $pattern)
    if ($match.Success) {
        return $match.Groups['value'].Value.Trim()
    }

    return $null
}

function Test-SpecrewNullishMarkdownValue {
    param([AllowNull()][string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return $true
    }

    return ($Value.Trim() -match '^(?:—|-|none|null|n/a|\(none\)|blank|\(populate from plan\.md\))$')
}

function Resolve-SpecrewIterationStateTruthDirectory {
    param(
        [Parameter(Mandatory = $true)]
        [string]$FeaturePath,

        [AllowNull()]
        [string]$IterationNumber
    )

    if (-not (Test-Path -LiteralPath $FeaturePath -PathType Container)) {
        return $null
    }

    if (-not [string]::IsNullOrWhiteSpace($IterationNumber)) {
        $candidate = Join-Path $FeaturePath ('iterations\{0}' -f (Normalize-SpecrewIterationNumber -IterationNumber $IterationNumber))
        if (Test-Path -LiteralPath $candidate -PathType Container) {
            return (Get-Item -LiteralPath $candidate)
        }

        return $null
    }

    $iterationsRoot = Join-Path $FeaturePath 'iterations'
    if (-not (Test-Path -LiteralPath $iterationsRoot -PathType Container)) {
        return $null
    }

    return @(
        Get-ChildItem -LiteralPath $iterationsRoot -Directory |
            Sort-Object Name -Descending |
            Select-Object -First 1
    )[0]
}

function Get-SpecrewIterationStateTruthIssues {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [AllowNull()]
        [string]$FeatureRef,

        [AllowNull()]
        [string]$FeaturePath,

        [AllowNull()]
        [string]$IterationNumber,

        [switch]$RequireStateFile
    )

    $resolvedProjectRoot = Resolve-ProjectPath -Path $ProjectRoot
    $effectiveFeaturePath = $FeaturePath
    if ([string]::IsNullOrWhiteSpace($effectiveFeaturePath) -and -not [string]::IsNullOrWhiteSpace($FeatureRef)) {
        $effectiveFeaturePath = Resolve-SpecrewFeatureDirectory -ProjectRoot $resolvedProjectRoot -FeatureRef $FeatureRef
    }

    if ([string]::IsNullOrWhiteSpace($effectiveFeaturePath)) {
        return @()
    }

    $iterationDirectory = Resolve-SpecrewIterationStateTruthDirectory -FeaturePath $effectiveFeaturePath -IterationNumber $IterationNumber
    if ($null -eq $iterationDirectory) {
        return @()
    }

    $statePath = Join-Path $iterationDirectory.FullName 'state.md'
    $evidenceRelativePaths = @(
        'code-map.md'
        'coverage-evidence.md'
        'dashboard.md'
        'dependency-report.md'
        'review-diagrams.md'
        'reviewer-index.md'
        'review.md'
    )
    $evidenceFiles = @(
        foreach ($relativePath in $evidenceRelativePaths) {
            $candidate = Join-Path $iterationDirectory.FullName $relativePath
            if (Test-Path -LiteralPath $candidate -PathType Leaf) {
                $relativePath
            }
        }
    )

    if (-not (Test-Path -LiteralPath $statePath -PathType Leaf)) {
        if ($RequireStateFile -and $evidenceFiles.Count -gt 0) {
            return @("Iteration state truth mismatch: '$statePath' is missing while implementation/review evidence exists: $($evidenceFiles -join ', ').")
        }

        return @()
    }

    $issues = [System.Collections.Generic.List[string]]::new()
    $stateContent = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8
    $currentPhase = Get-SpecrewMarkdownMetadataValue -Content $stateContent -Label 'Current Phase'
    $iterationStatus = Get-SpecrewMarkdownMetadataValue -Content $stateContent -Label 'Iteration Status'
    $lastCompletedTask = Get-SpecrewMarkdownMetadataValue -Content $stateContent -Label 'Last Completed Task'
    $tasksRemaining = Get-SpecrewMarkdownMetadataValue -Content $stateContent -Label 'Tasks Remaining'
    $inProgress = Get-SpecrewMarkdownMetadataValue -Content $stateContent -Label 'In Progress'
    $hasLastCompletedTask = $null -ne $lastCompletedTask
    $hasTasksRemaining = $null -ne $tasksRemaining
    $hasInProgress = $null -ne $inProgress
    $summarySaysNotStarted = ($stateContent -match '(?im)^\s*-\s*Execution has not started yet\.?\s*$')
    $hasEvidence = ($evidenceFiles.Count -gt 0)
    # Feature 207 T005 (E13, FR-015): 'plan' is the phase a plan sync writes (its crossing mirror), into a state.md
    # that is still scaffolded; it implies no progress. Without it here the sync's own check refused its own write.
    $phaseImpliesProgress = (-not [string]::IsNullOrWhiteSpace($currentPhase) -and $currentPhase -notin @('plan', 'tasks', 'before-implement', 'planning', 'not-started'))
    $statusImpliesProgress = (-not [string]::IsNullOrWhiteSpace($iterationStatus) -and $iterationStatus -notin @('planning', 'planned', 'not-started', 'scaffolded'))
    $taskFieldsImplyProgress = ($hasLastCompletedTask -and -not (Test-SpecrewNullishMarkdownValue -Value $lastCompletedTask)) -or
        ($hasInProgress -and -not (Test-SpecrewNullishMarkdownValue -Value $inProgress))
    $scaffoldTaskFields = $hasLastCompletedTask -and $hasTasksRemaining -and $hasInProgress -and
        (Test-SpecrewNullishMarkdownValue -Value $lastCompletedTask) -and
        (Test-SpecrewNullishMarkdownValue -Value $inProgress) -and
        (Test-SpecrewNullishMarkdownValue -Value $tasksRemaining)

    # Feature 207 T005 (E13, FR-015): these file names are reserved for implementation and review evidence; a file
    # under one of them counts as evidence whatever it holds. When nothing but such a file says work has started, the
    # refusal says so - the name alone is the cause - instead of only "evidence artifacts exist".
    $reservedNote = if ($hasEvidence) {
        (" These names are reserved for implementation and review evidence ({0}); a file under one of them counts as evidence whatever it holds. If {1} is a planning note, its name alone is the cause: rename it, or move it out of the iteration folder." -f ($evidenceRelativePaths -join ', '), ($evidenceFiles -join ', '))
    }
    else { '' }
    if ($summarySaysNotStarted -and ($hasEvidence -or $phaseImpliesProgress -or $statusImpliesProgress -or $taskFieldsImplyProgress)) {
        $reason = if ($hasEvidence) {
            "evidence artifacts exist: $($evidenceFiles -join ', ').$reservedNote The rest of this message applies when it is real evidence"
        }
        else {
            "metadata says Current Phase='$currentPhase', Iteration Status='$iterationStatus', Last Completed Task='$lastCompletedTask', In Progress='$inProgress'"
        }
        $issues.Add(("Iteration state truth mismatch: '$statePath' still says 'Execution has not started yet.' even though {0}. Update Current Phase, Iteration Status, Last Completed Task, Tasks Remaining, In Progress, Updated, and Execution Summary through the normal task/gate path." -f $reason)) | Out-Null
    }

    if ($hasEvidence -and $scaffoldTaskFields) {
        $issues.Add(("Iteration state truth mismatch: '$statePath' still has scaffold task fields while implementation/review evidence exists: {0}. State updates must happen during task execution/review, not only at closeout.{1}" -f ($evidenceFiles -join ', '), $reservedNote)) | Out-Null
    }

    return $issues.ToArray()
}

function Get-SpecrewSyncKeptEditSentence {
    # Feature 207 iteration 002, review round 1 (finding-c29032ccadd66368): the one sentence a refusal gains when the
    # put-back left a file alone because something else had changed it. '' when no file was kept.
    [OutputType([string])]
    param([AllowNull()][string[]]$Names)
    $kept = @($Names | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    if ($kept.Count -eq 0) { return '' }
    if ($kept.Count -eq 1) { return ('{0} was changed by something else while this sync ran, so it was left as it is: that change is kept, and so is the line this sync wrote into it.' -f $kept[0]) }
    return ('{0} were changed by something else while this sync ran, so they were left as they are: those changes are kept, and so are the lines this sync wrote into them.' -f ($kept -join ' and '))
}

function Restore-SpecrewSyncCopySnapshot {
    # Feature 207 iteration 002 T002 (FR-060): puts back the copy files a refused sync wrote forward, and says so once in
    # the handover journal beside the line that recorded the write. Called only when a refusal ends the sync.
    # Review round 1 (finding-c29032ccadd66368): ONLY WHAT THIS SYNC WROTE, AND ONLY WHILE THE FILE STILL HOLDS IT. A file
    # that holds exactly what the sync left in it is put back to what it held before. A file that already holds that is
    # left alone. A file that holds anything else was changed by something else in the meantime, a person's saved edit
    # or another writer: it is left exactly as it is, the sync's own line in it included, and its name is returned so
    # that the refusal can say so. Before this the put-back restored every file whose bytes differed from the sync's
    # first read, and a saved edit was lost on a refused command.
    # Review round 2 (the same finding, still open): WHAT THE SYNC WROTE IS WHAT ITS WRITER REPORTED, NEVER A COMPARISON.
    # Each entry is one write, reported by the call that made it: the file, the bytes that write was based on, and the
    # bytes it wrote (Sync-SpecrewCrossingMirrors -CopyWrites). Round 1 read the files before the write forward and
    # again after it and took every difference for the sync's write, so a save by something else between the two reads
    # was put back over. A file with no entry was not written by this sync and is never touched. A file with several
    # entries is put back to what the first write was based on, and only when each later write was based on exactly
    # what the one before it had written and the file still holds the last one: anything else means something else
    # wrote in between, and the file is kept as it is.
    # Returns the names of the files it kept.
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [AllowNull()][object[]]$Snapshot,
        [AllowNull()][string]$BoundaryType
    )
    $restored = New-Object System.Collections.Generic.List[string]
    $kept = New-Object System.Collections.Generic.List[string]
    $same = { param($left, $right) ($null -ne $left) -and ($null -ne $right) -and [System.Linq.Enumerable]::SequenceEqual([byte[]]$left, [byte[]]$right) }
    $order = [System.Collections.Generic.List[string]]::new()
    $byPath = @{}
    foreach ($copy in @($Snapshot)) {
        if ($null -eq $copy) { continue }
        $written = if ($null -ne $copy.PSObject.Properties['Written']) { $copy.Written } else { $null }
        if ($null -eq $written -or $null -eq $copy.Bytes) { continue }
        $key = [string]$copy.Path
        if (-not $byPath.ContainsKey($key)) { $byPath[$key] = [System.Collections.Generic.List[object]]::new(); $order.Add($key) | Out-Null }
        $byPath[$key].Add($copy) | Out-Null
    }
    foreach ($path in $order) {
        $writes = $byPath[$path].ToArray()
        $before = $writes[0].Bytes
        $last = $writes[$writes.Count - 1].Written
        $unbroken = $true
        for ($index = 1; $index -lt $writes.Count; $index++) { if (-not (& $same $writes[$index].Bytes $writes[$index - 1].Written)) { $unbroken = $false; break } }
        try {
            $current = if (Test-Path -LiteralPath $path -PathType Leaf) { [IO.File]::ReadAllBytes($path) } else { $null }
            if (& $same $current $before) { continue }
            if (-not $unbroken -or -not (& $same $current $last)) {
                $kept.Add((Split-Path -Leaf $path)) | Out-Null
                continue
            }
            [IO.File]::WriteAllBytes($path, [byte[]]$before)
            $restored.Add((Split-Path -Leaf $path)) | Out-Null
        }
        catch { Write-Warning ("[crossing-mirrors] a refused sync could not put back '{0}': {1}" -f $path, $_.Exception.Message) }
    }
    if ($restored.Count -gt 0 -or $kept.Count -gt 0) {
        try {
            $journal = Join-Path (Resolve-ProjectPath -Path $ProjectRoot) '.specrew/runtime/handover-journal.jsonl'
            if (Test-Path -LiteralPath (Split-Path -Parent $journal) -PathType Container) {
                (([pscustomobject]@{ event = 'crossing-mirrors-restored'; recorded_at = (Get-Date).ToUniversalTime().ToString('o'); boundary = [string]$BoundaryType; restored = @($restored); kept_changed_since = @($kept); reason = 'the sync was refused after the copies were written forward' }) | ConvertTo-Json -Compress -Depth 4) | Add-Content -LiteralPath $journal -Encoding UTF8
            }
        }
        catch { $null = $_ }
    }
    return $kept.ToArray()
}


function Invoke-SpecrewIterationStateTruthGate {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$BoundaryType,

        [AllowNull()]
        [string]$FeatureRef,

        [AllowNull()]
        [string]$IterationNumber,

        # Review round 1 and round 2 (finding-c29032ccadd66368): when given, every write this gate makes to a copy file
        # is added here by the call that makes it, with the bytes it was based on and the bytes it wrote
        # (Sync-SpecrewCrossingMirrors -CopyWrites).
        [AllowNull()]
        [System.Collections.Generic.List[object]]$CopyWrites
    )

    # FR-030 (T021): the truth gate runs at EVERY iteration-scoped boundary, not only the last four - a copy
    # that drifted at plan is a copy the human reads at plan. First the copies are brought FORWARD from the
    # store (never backward, never past a lead of exactly the pending crossing), then every enumerated
    # mirror is compared.
    if ($BoundaryType -notin @('plan', 'tasks', 'before-implement', 'review-signoff', 'retro', 'iteration-closeout', 'feature-closeout')) {
        return
    }
    if ($BoundaryType -ne 'feature-closeout' -and (Get-Command -Name 'Sync-SpecrewCrossingMirrors' -ErrorAction SilentlyContinue)) {
        try {
            $mirrorState = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot
            $mirrorLast = if ($null -ne $mirrorState -and $null -ne $mirrorState.EffectiveState) { [string]$mirrorState.EffectiveState['last_authorized_boundary'] } else { $null }
            # NEVER REPLAY A BOUNDARY LATER THAN THE ONE BEING SYNCED. (Round-3 blocking finding
            # `cycle-reset-mirror-wedge`, DRIFT-199-I002-030.)
            #
            # `last_authorized_boundary` is GLOBAL - the store keeps no iteration alongside it, and
            # verdict_history entries carry none either. So on the first `plan` sync of a NEW iteration the
            # last authorization is the PREVIOUS iteration's `iteration-closeout`, and replaying it wrote the
            # new plan scaffold forward from `planning` to `complete`. Measured:
            #     BEFORE planning -> first plan sync -> complete -> later plan authorization -> STILL complete
            # The mirrors are forward-only by design, so nothing moves it back, and the next `tasks` sync
            # rejects a plan mirror reading `complete` where `planning` is required. Every next-iteration
            # cycle wedged, deterministically - against an acceptance bar that names a wedged gate.
            #
            # The cap is the fix, and the DIRECTION of the error is why it is safe. Under-mirroring is
            # recoverable: the mirror simply has not advanced yet, and the next sync at that boundary
            # advances it. Over-mirroring is NOT, because forward-only means the copy can never come back.
            # Where the two risks are asymmetric, the guard belongs on the irreversible side.
            $mirrorOrder = @(Get-SpecrewCanonicalBoundaryTypes)
            $mirrorLastIndex = [Array]::IndexOf($mirrorOrder, $mirrorLast)
            $mirrorHereIndex = [Array]::IndexOf($mirrorOrder, [string]$BoundaryType)
            if ($mirrorLastIndex -ge 0 -and $mirrorHereIndex -ge 0 -and $mirrorLastIndex -gt $mirrorHereIndex) {
                Write-Verbose ("[crossing-mirrors] the store's last authorization ({0}) is later than the boundary being synced ({1}); capping the replay at '{1}' rather than writing this iteration's copies forward past their own state." -f $mirrorLast, $BoundaryType)
                $mirrorLast = [string]$BoundaryType
            }
            if (-not [string]::IsNullOrWhiteSpace($mirrorLast)) {
                # Review round 2 (finding-c29032ccadd66368): the write forward itself reports each write it makes, with
                # the bytes it was based on and the bytes it wrote. A refusal undoes those writes and nothing else
                # (Restore-SpecrewSyncCopySnapshot). Round 1 compared the files before and after this call instead, and a
                # save by something else during the call was taken for a write of the sync.
                $null = Sync-SpecrewCrossingMirrors -ProjectRoot $ProjectRoot -AuthorizedBoundary $mirrorLast -FeatureRef $FeatureRef -IterationNumber $IterationNumber -Reason ('sync:' + $BoundaryType) -CopyWrites $CopyWrites
            }
        }
        catch { Write-Warning ('[crossing-mirrors] the copies could not be re-mirrored from the store before the truth gate: {0}' -f $_.Exception.Message) }
    }

    $issues = @(Get-SpecrewIterationStateTruthIssues -ProjectRoot $ProjectRoot -FeatureRef $FeatureRef -IterationNumber $IterationNumber -RequireStateFile:($BoundaryType -eq 'review-signoff'))
    $stateIssueCount = $issues.Count
    if ($BoundaryType -ne 'feature-closeout' -and (Get-Command -Name 'Get-SpecrewCrossingMirrorIssues' -ErrorAction SilentlyContinue)) {
        $issues = @($issues) + @(Get-SpecrewCrossingMirrorIssues -ProjectRoot $ProjectRoot -FeatureRef $FeatureRef -IterationNumber $IterationNumber -BoundaryCeiling $BoundaryType)
    }
    if ($issues.Count -eq 0) {
        return
    }

    # Feature 207 iteration 003 T034 (FR-115): a closed iteration whose copies match its closeout has nothing to repair.
    if ($stateIssueCount -eq 0 -and (Get-Command -Name 'Get-SpecrewClosedIterationSyncSentence' -ErrorAction SilentlyContinue)) {
        $closedSentence = Get-SpecrewClosedIterationSyncSentence -ProjectRoot $ProjectRoot -FeatureRef $FeatureRef -IterationNumber $IterationNumber -Boundary $BoundaryType
        if ($closedSentence) { throw ("[iteration-state-truth-gate] Boundary sync '{0}' for iteration {1} refused: {2}" -f $BoundaryType, $IterationNumber, $closedSentence) }
    }

    $messageLines = [System.Collections.Generic.List[string]]::new()
    $forIteration = if ([string]::IsNullOrWhiteSpace($IterationNumber)) { '' } else { ' for iteration ' + $IterationNumber }
    $messageLines.Add(("[iteration-state-truth-gate] Boundary sync '{0}'{1} refused because iteration state.md is stale or internally inconsistent." -f $BoundaryType, $forIteration)) | Out-Null
    foreach ($issue in $issues) {
        $messageLines.Add(("  - {0}" -f $issue)) | Out-Null
    }
    $messageLines.Add('') | Out-Null
    $messageLines.Add('Repair state.md through the normal task-progress/resume/gate path or record an explicit send-back; do not let SessionEnd/on-exit silently rewrite lifecycle truth.') | Out-Null
    throw ($messageLines -join "`n")
}

function Get-SpecrewCurrentHeadCommitHash {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    $resolvedHead = @(& git -C $ProjectRoot rev-parse --verify HEAD 2>$null)
    if ($LASTEXITCODE -ne 0 -or $resolvedHead.Count -eq 0) {
        throw "Failed to resolve the current HEAD commit hash."
    }

    $candidateHead = $resolvedHead[0].ToString().Trim()
    if ($candidateHead -notmatch '^[0-9a-f]{40}$') {
        throw "Failed to resolve the current HEAD commit hash."
    }

    return $candidateHead
}

function Update-BaselineCommitHashInFrontmatter {
    param(
        [Parameter(Mandatory = $true)]
        [string]$PromptPath,

        [Parameter(Mandatory = $true)]
        [string]$NewBaselineHash
    )

    if ([string]::IsNullOrWhiteSpace($NewBaselineHash) -or $NewBaselineHash -notmatch '^[0-9a-f]{40}$') {
        throw "Baseline commit hash must be a full 40-character git commit hash."
    }

    $existingContent = if (Test-Path -LiteralPath $PromptPath -PathType Leaf) {
        Get-Content -LiteralPath $PromptPath -Raw -Encoding UTF8
    }
    else {
        ''
    }

    $parsed = ConvertFrom-SpecrewFrontmatter -Content $existingContent
    $frontmatter = [ordered]@{}
    $baselineUpdated = $false
    foreach ($entry in $parsed.Frontmatter.GetEnumerator()) {
        if ($entry.Key -eq 'baseline_commit_hash') {
            $frontmatter['baseline_commit_hash'] = $NewBaselineHash
            $baselineUpdated = $true
        }
        else {
            $frontmatter[[string]$entry.Key] = $entry.Value
        }
    }

    if (-not $baselineUpdated) {
        $updatedFrontmatter = [ordered]@{
            baseline_commit_hash = $NewBaselineHash
        }
        foreach ($entry in $frontmatter.GetEnumerator()) {
            $updatedFrontmatter[[string]$entry.Key] = $entry.Value
        }
        $frontmatter = $updatedFrontmatter
    }

    $lineEnding = if ($existingContent -match "`r`n") { "`r`n" } else { [Environment]::NewLine }
    $updatedContent = New-SpecrewMarkdownContent -Frontmatter $frontmatter -Body $parsed.Body
    Write-FileAtomically -Path $PromptPath -Content ($updatedContent.TrimEnd() + $lineEnding)
}

function Update-SpecrewStartContext {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [pscustomobject]$SessionState
    )

    $context = [ordered]@{}
    if (Test-Path -LiteralPath $Path -PathType Leaf) {
        try {
            $existing = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 12
            $schema = Get-SpecrewStateSchemaVersion -State $existing -Path $Path
            # v0/v1 behavior: preserve any unrelated properties before refreshing session_state payload
            foreach ($entry in $existing.GetEnumerator()) {
                $context[$entry.Key] = $entry.Value
            }
        }
        catch {
            if (Test-IsUnsupportedSpecrewSchemaError -ErrorRecord $_) {
                throw
            }
            $context = [ordered]@{}
        }
    }

    if ($context.Contains('boundary_enforcement') -and $null -ne $context['boundary_enforcement']) {
        $context['schema'] = 'v2'
    }
    else {
        $context['schema'] = 'v1'
    }
    $context['feature_path'] = if ($SessionState.feature_path) { $SessionState.feature_path } else { $null }
    $context['generated_at_utc'] = $SessionState.recorded_at
    $context['session_state'] = [ordered]@{
        active           = ($SessionState.active -eq 'true')
        boundary_type    = $SessionState.boundary_type
        feature_ref      = $SessionState.feature_ref
        feature_path     = $SessionState.feature_path
        iteration_number = $SessionState.iteration_number
        task_id          = $SessionState.task_id
        auth_commit_hash = $SessionState.auth_commit_hash
        recorded_at      = $SessionState.recorded_at
        # Feature 202 T010 (DA-5): the branch this session state was written on. "The branch is not the feature" -
        # 199 ran on branch 201 - so it is recorded beside the feature, never used in place of it.
        branch           = $(try { Get-SpecrewCurrentBranch -ProjectRoot (Split-Path -Parent (Split-Path -Parent $Path)) } catch { '' })
    }

    Write-FileAtomically -Path $Path -Content (([pscustomobject]$context | ConvertTo-Json -Depth 12) + [Environment]::NewLine)
}

function Clear-SpecrewActiveFeature {
    param(
        [Parameter(Mandatory = $true)]
        [string]$FeatureJsonPath
    )

    $featureJson = [ordered]@{
        feature_directory = ''
    }

    if (Test-Path -LiteralPath $FeatureJsonPath -PathType Leaf) {
        try {
            $existing = Get-Content -LiteralPath $FeatureJsonPath -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 10
            $schema = Get-SpecrewStateSchemaVersion -State $existing -Path $FeatureJsonPath
            foreach ($entry in $existing.GetEnumerator()) {
                if ($entry.Key -eq 'feature_directory') {
                    continue
                }

                $featureJson[$entry.Key] = $entry.Value
            }
        }
        catch {
            if (Test-IsUnsupportedSpecrewSchemaError -ErrorRecord $_) {
                throw
            }
        }
    }

    $featureJson['schema'] = 'v1'
    Write-FileAtomically -Path $FeatureJsonPath -Content (([pscustomobject]$featureJson | ConvertTo-Json -Depth 10) + [Environment]::NewLine)
}

function Add-SpecrewBoundarySyncLedgerEntry {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [pscustomobject]$SessionState
    )

    $lines = @(
        ('- **Boundary Type**: {0}' -f $SessionState.boundary_type)
        ('- **Feature Ref**: {0}' -f $(if ($SessionState.feature_ref) { $SessionState.feature_ref } else { '(none)' }))
        ('- **Iteration Number**: {0}' -f $(if ($SessionState.iteration_number) { $SessionState.iteration_number } else { '(none)' }))
        ('- **Task ID**: {0}' -f $(if ($SessionState.task_id) { $SessionState.task_id } else { '(none)' }))
        ('- **Auth Commit Hash**: {0}' -f $(if ($SessionState.auth_commit_hash) { $SessionState.auth_commit_hash } else { '(none)' }))
        ('- **Recorded At**: {0}' -f $SessionState.recorded_at)
    )

    Add-DecisionsLedgerEntry -ProjectRoot $ProjectRoot -Title ('Boundary sync: {0}' -f $SessionState.boundary_type) -Lines $lines | Out-Null
}

function Add-SpecrewBoundarySyncWarningLedgerEntry {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$BoundaryType,

        [AllowNull()]
        [pscustomobject]$LatestBoundary,

        [Parameter(Mandatory = $true)]
        [string]$Message
    )

    $lines = @(
        ('- **Boundary Type**: {0}' -f $BoundaryType)
        ('- **Latest Recorded Boundary**: {0}' -f $(if ($null -ne $LatestBoundary -and $LatestBoundary.boundary_type) { $LatestBoundary.boundary_type } else { '(none)' }))
        ('- **Recorded At**: {0}' -f ((Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')))
        ('- **Warning**: {0}' -f (Get-DecisionLedgerSingleLine -Value $Message))
    )

    Add-DecisionsLedgerEntry -ProjectRoot $ProjectRoot -Title ('Boundary sync warning: {0}' -f $BoundaryType) -Lines $lines | Out-Null
}

function Get-SpecrewGitFileTextAtCommit {
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$CommitHash,
        [Parameter(Mandatory = $true)][string]$RelativePath
    )

    $gitObject = '{0}:{1}' -f $CommitHash.Trim(), $RelativePath.Replace([char]92, [char]47)
    $output = @(& git -C $ProjectRoot show --no-textconv $gitObject 2>$null)
    if ($LASTEXITCODE -ne 0) {
        return $null
    }

    return ($output -join "`n")
}

function Get-SpecrewConstraintValue {
    param(
        [AllowNull()][string]$Content,
        [Parameter(Mandatory = $true)][ValidateSet('capacity_per_iteration', 'review_baseline_ref')][string]$Field
    )

    if ([string]::IsNullOrWhiteSpace($Content)) {
        return $null
    }

    $pattern = if ($Field -eq 'capacity_per_iteration') {
        '(?m)^\s*capacity_per_iteration\s*:\s*(?<value>[^#\r\n]+?)\s*(?:#.*)?$'
    }
    else {
        '(?m)^\s*\*\*Baseline Ref\*\*\s*:\s*(?<value>[^\r\n]+?)\s*$'
    }
    $match = [regex]::Match($Content, $pattern)
    if (-not $match.Success) {
        return $null
    }

    return $match.Groups['value'].Value.Trim().Trim('"', "'")
}

function Get-SpecrewConstraintChanges {
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [AllowNull()][string]$FeatureRef,
        [AllowNull()][string]$IterationNumber,
        [Parameter(Mandatory = $true)][string]$PreviousCommitHash,
        [Parameter(Mandatory = $true)][string]$CurrentCommitHash
    )

    if ([string]::IsNullOrWhiteSpace($PreviousCommitHash) -or
        [string]::IsNullOrWhiteSpace($CurrentCommitHash) -or
        $PreviousCommitHash.Trim() -eq $CurrentCommitHash.Trim()) {
        return @()
    }

    $descriptors = New-Object System.Collections.Generic.List[object]
    $descriptors.Add([pscustomobject]@{
        Field = 'capacity_per_iteration'
        ArtifactPath = '.specrew/iteration-config.yml'
    }) | Out-Null
    if (-not [string]::IsNullOrWhiteSpace($FeatureRef) -and -not [string]::IsNullOrWhiteSpace($IterationNumber)) {
        $descriptors.Add([pscustomobject]@{
            Field = 'review_baseline_ref'
            ArtifactPath = ('specs/{0}/iterations/{1}/state.md' -f $FeatureRef.Trim(), $IterationNumber.Trim())
        }) | Out-Null
    }

    $changes = New-Object System.Collections.Generic.List[object]
    foreach ($descriptor in $descriptors) {
        $previousContent = Get-SpecrewGitFileTextAtCommit -ProjectRoot $ProjectRoot -CommitHash $PreviousCommitHash -RelativePath $descriptor.ArtifactPath
        $currentContent = Get-SpecrewGitFileTextAtCommit -ProjectRoot $ProjectRoot -CommitHash $CurrentCommitHash -RelativePath $descriptor.ArtifactPath
        $previousValue = Get-SpecrewConstraintValue -Content $previousContent -Field $descriptor.Field
        $currentValue = Get-SpecrewConstraintValue -Content $currentContent -Field $descriptor.Field

        # Creation is scaffold setup, not an edit. Only a value that existed at both governed
        # snapshots can represent the silent constraint mutation this record is intended to expose.
        if ([string]::IsNullOrWhiteSpace($previousValue) -or
            [string]::IsNullOrWhiteSpace($currentValue) -or
            $previousValue -eq $currentValue) {
            continue
        }

        $keyMaterial = '{0}|{1}|{2}|{3}|{4}' -f $descriptor.Field, $PreviousCommitHash.Trim().ToLowerInvariant(), $CurrentCommitHash.Trim().ToLowerInvariant(), $previousValue, $currentValue
        $changes.Add([pscustomobject]@{
            ChangeKey = 'constraint-' + (Get-SpecrewBoundarySha256 -Text $keyMaterial).Substring(0, 20)
            Field = $descriptor.Field
            ArtifactPath = $descriptor.ArtifactPath
            PreviousValue = $previousValue
            CurrentValue = $currentValue
            PreviousCommitHash = $PreviousCommitHash.Trim().ToLowerInvariant()
            CurrentCommitHash = $CurrentCommitHash.Trim().ToLowerInvariant()
        }) | Out-Null
    }

    return $changes.ToArray()
}

function Publish-SpecrewConstraintChangeRecords {
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$BoundaryType,
        [AllowEmptyCollection()][Parameter(Mandatory = $true)][object[]]$Changes,
        [AllowNull()][string]$NowUtc
    )

    if ($Changes.Count -eq 0) {
        return
    }
    if ([string]::IsNullOrWhiteSpace($NowUtc)) {
        $NowUtc = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    }

    $decisionsPath = Get-DecisionsLedgerPath -ProjectRoot $ProjectRoot
    $ledgerContent = if (Test-Path -LiteralPath $decisionsPath -PathType Leaf) {
        Get-Content -LiteralPath $decisionsPath -Raw -Encoding UTF8
    }
    else { '' }
    $eventsPath = Get-SpecrewLifecycleEventsPath -ProjectRoot $ProjectRoot
    $eventContent = if (Test-Path -LiteralPath $eventsPath -PathType Leaf) {
        Get-Content -LiteralPath $eventsPath -Raw -Encoding UTF8
    }
    else { '' }

    foreach ($change in $Changes) {
        $ledgerMarker = '**Change Key**: {0}' -f $change.ChangeKey
        if (-not $ledgerContent.Contains($ledgerMarker)) {
            $lines = @(
                ('- **Change Key**: {0}' -f $change.ChangeKey)
                ('- **Boundary Attempt**: {0}' -f $BoundaryType)
                ('- **Artifact**: {0}' -f $change.ArtifactPath)
                ('- **Previous Value**: {0}' -f (Get-DecisionLedgerSingleLine -Value ([string]$change.PreviousValue)))
                ('- **Current Value**: {0}' -f (Get-DecisionLedgerSingleLine -Value ([string]$change.CurrentValue)))
                ('- **Previous Auth Commit**: {0}' -f $change.PreviousCommitHash)
                ('- **Current Auth Commit**: {0}' -f $change.CurrentCommitHash)
                '- **Authority**: This record makes the edit visible; it does not authorize the change.'
            )
            Add-DecisionsLedgerEntry -ProjectRoot $ProjectRoot -Title ('Constraint change detected: {0}' -f $change.Field) -Lines $lines | Out-Null
            $ledgerContent += "`n$ledgerMarker"
            Write-Host ("Specrew constraint change detected: {0} changed from '{1}' to '{2}'. The edit is recorded but not authorized by this record." -f $change.Field, $change.PreviousValue, $change.CurrentValue) -ForegroundColor Yellow
        }

        if (-not $eventContent.Contains([string]$change.ChangeKey)) {
            Add-SpecrewLifecycleEvent -ProjectRoot $ProjectRoot -EventType 'constraint-change' -NowUtc $NowUtc -Payload @{
                change_key = $change.ChangeKey
                boundary_type = $BoundaryType
                field = $change.Field
                artifact_path = $change.ArtifactPath
                previous_value = $change.PreviousValue
                current_value = $change.CurrentValue
                previous_auth_commit = $change.PreviousCommitHash
                current_auth_commit = $change.CurrentCommitHash
                authority = 'visibility-only-not-authorization'
            }
            $eventContent += [string]$change.ChangeKey
        }
    }
}

function Get-LatestSpecrewBoundarySyncState {
    # Feature 203 T031 (B5F-093): with -FeatureRef, the last "Boundary sync:" entry whose Feature Ref names that feature
    # (compared by its last path segment, so 'specs/203-x' and '203-x' match); none for that feature returns $null, never
    # another feature's entry. After a feature takes main in, decisions.md holds other features' later entries, and the
    # last entry by position was another feature's state. Without -FeatureRef the answer is the last entry by position, as
    # before; a caller that cannot tell the session's feature passes none and keeps that answer.
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [AllowNull()]
        [string]$FeatureRef
    )

    $paths = Get-SpecrewSessionStatePaths -ProjectRoot $ProjectRoot
    if (-not (Test-Path -LiteralPath $paths.DecisionsPath -PathType Leaf)) {
        return $null
    }

    $lines = @(Get-Content -LiteralPath $paths.DecisionsPath -Encoding UTF8)
    if (-not [string]::IsNullOrWhiteSpace($FeatureRef)) {
        $wantedFeature = (([string]$FeatureRef).Trim() -replace '\\', '/').TrimEnd('/').Split('/')[-1]
        for ($headingIndex = $lines.Count - 1; $headingIndex -ge 0; $headingIndex--) {
            if ($lines[$headingIndex] -notmatch '^## .* — Boundary sync: ') { continue }
            $entryValues = @{}
            for ($index = $headingIndex + 1; $index -lt $lines.Count -and $lines[$index] -notmatch '^## '; $index++) {
                if ($lines[$index] -match '^- \*\*(.+?)\*\*:\s*(.+?)\s*$') { $entryValues[$Matches[1]] = $Matches[2] }
            }
            if (-not $entryValues.ContainsKey('Boundary Type')) { continue }
            $entryFeature = [string]$entryValues['Feature Ref']
            if ([string]::IsNullOrWhiteSpace($entryFeature) -or $entryFeature -eq '(none)') { continue }
            if ((($entryFeature.Trim() -replace '\\', '/').TrimEnd('/').Split('/')[-1]) -cne $wantedFeature) { continue }
            return [pscustomobject]@{
                boundary_type    = [string]$entryValues['Boundary Type']
                feature_ref      = $entryFeature
                iteration_number = if ($entryValues['Iteration Number'] -and $entryValues['Iteration Number'] -ne '(none)') { [string]$entryValues['Iteration Number'] } else { $null }
                task_id          = if ($entryValues['Task ID'] -and $entryValues['Task ID'] -ne '(none)') { [string]$entryValues['Task ID'] } else { $null }
                auth_commit_hash = if ($entryValues['Auth Commit Hash'] -and $entryValues['Auth Commit Hash'] -ne '(none)') { [string]$entryValues['Auth Commit Hash'] } else { $null }
                recorded_at      = if ($entryValues['Recorded At']) { [string]$entryValues['Recorded At'] } else { $null }
                active           = 'true'
            }
        }
        return $null
    }

    $startIndex = -1
    for ($index = $lines.Count - 1; $index -ge 0; $index--) {
        if ($lines[$index] -match '^## .* — Boundary sync: ') {
            $startIndex = $index
            break
        }
    }

    if ($startIndex -lt 0) {
        return $null
    }

    $entryLines = New-Object System.Collections.Generic.List[string]
    for ($index = $startIndex + 1; $index -lt $lines.Count; $index++) {
        if ($lines[$index] -match '^## ') {
            break
        }

        $entryLines.Add($lines[$index]) | Out-Null
    }

    $values = @{}
    foreach ($line in $entryLines) {
        if ($line -match '^- \*\*(.+?)\*\*:\s*(.+?)\s*$') {
            $values[$Matches[1]] = $Matches[2]
        }
    }

    if (-not $values.ContainsKey('Boundary Type')) {
        return $null
    }

    return [pscustomobject]@{
        boundary_type    = [string]$values['Boundary Type']
        feature_ref      = if ($values['Feature Ref'] -and $values['Feature Ref'] -ne '(none)') { [string]$values['Feature Ref'] } else { $null }
        iteration_number = if ($values['Iteration Number'] -and $values['Iteration Number'] -ne '(none)') { [string]$values['Iteration Number'] } else { $null }
        task_id          = if ($values['Task ID'] -and $values['Task ID'] -ne '(none)') { [string]$values['Task ID'] } else { $null }
        auth_commit_hash = if ($values['Auth Commit Hash'] -and $values['Auth Commit Hash'] -ne '(none)') { [string]$values['Auth Commit Hash'] } else { $null }
        recorded_at      = if ($values['Recorded At']) { [string]$values['Recorded At'] } else { $null }
        active           = if ([string]::IsNullOrWhiteSpace([string]$values['Feature Ref']) -or $values['Feature Ref'] -eq '(none)') { 'false' } else { 'true' }
    }
}

function Get-SpecrewLintUncheckedText {
    # The text for check launches that ran and exited nonzero naming no file and line (feature 207 round 3,
    # finding-f2ddb1d3c354dc5f): how many files went unchecked, the exit code, the tool's own last lines, and one step.
    param([Parameter(Mandatory = $true)][object[]]$Batches)
    $fileCount = (@($Batches | ForEach-Object { [int]$_.FileCount }) | Measure-Object -Sum).Sum
    $details = (@($Batches) | ForEach-Object { "  - {0} file(s), exit {1}: {2}" -f $_.FileCount, $_.ExitCode, $_.Tail }) -join "`n"
    return ("markdownlint exited with an error without naming a file and line, so {0} file(s) were not checked. The tool's last lines:`n{1}`nTo see the tool's full output, run it on those files: npx --yes markdownlint-cli -- <file>" -f $fileCount, $details)
}

function Invoke-PreBoundaryMarkdownLintGate {
    # Proposal 088: runs `markdownlint-cli --fix` on changed .md files BEFORE
    # boundary-sync writes any state. If unfixable violations remain, throws with
    # file:line messages. If markdownlint-cli is unavailable, emits a warning and
    # proceeds.
    #
    # B4F-083 / PRED-BETA4-043: a SUCCESSFUL auto-fix no longer halts. It used to throw with a four-step
    # manual git sequence ("git push" included) and refuse the sync until the human committed the product's
    # own repair - measured on the 9154f72b walk as the one unexpected repair prompt, a commit picker at the
    # specify preflight over MD022/MD032 blank lines in three agent-written lens records. The files are
    # already repaired on disk when the gate runs; the boundary commit that follows the sync carries them.
    # The gate now says what it fixed and proceeds.
    #
    # Feature 207 T011 (E20, FR-009): the gate RETURNS the files it repaired that were clean before it ran
    # (RepairedCleanPaths, relative to the project root, '/'-separated). The sync hands them to the working-tree checks
    # that follow in the same sync - the gate preflight's and, at feature-closeout, the closeout gate - which used to
    # refuse on the lint step's own repairs. A file already uncommitted before the gate is the crew's work and is never
    # in the list; when the tree's state before the run cannot be read, the list is empty (nothing is exempted).
    #
    # Feature 207 T012 (E44, FR-050): -ReportOnly is the preflight-only sync's mode. The step launches the check pass
    # only, writes no file, names every finding as a warning and refuses on none of them (the full sync repairs what it
    # can and refuses on the rest), and returns no repaired files.
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectPath,

        [switch]$ReportOnly
    )

    $gateResult = [pscustomobject]@{ RepairedCleanPaths = @() }
    $resolvedProjectRoot = Resolve-ProjectPath -Path $ProjectPath

    # Step 1: identify changed .md files via Proposal 083's base-ref helper
    $changedFiles = @(Get-ChangedMarkdownFiles -ProjectRoot $resolvedProjectRoot)
    if ($changedFiles.Count -eq 0) {
        # No .md files in diff — gate is a no-op
        return $gateResult
    }

    if ($ReportOnly.IsPresent) {
        # Each thing the check established is said on its own: a launch that could not start, or the tool becoming
        # unavailable, after earlier batches reported does not hide what they reported (feature 207 round 4,
        # finding-47ea153bdf4733aa).
        $report = Invoke-MarkdownLintAutoFix -MarkdownFiles $changedFiles -ProjectRoot $resolvedProjectRoot -CheckOnly
        $reportViolations = @($report.UnfixableViolations)
        $reportUnchecked = @(if ($report.PSObject.Properties['UncheckedBatches']) { @($report.UncheckedBatches) })
        $reportLaunchFailure = if ($report.PSObject.Properties['LaunchFailure'] -and -not [string]::IsNullOrWhiteSpace([string]$report.LaunchFailure)) { ([string]$report.LaunchFailure).Trim().TrimEnd('.') } else { $null }
        $reportEstablished = ($reportViolations.Count -gt 0 -or $reportUnchecked.Count -gt 0)
        if ($reportViolations.Count -gt 0) {
            Write-Warning ("[markdownlint-gate] preflight only: markdownlint reports {0} location(s); nothing was repaired. The boundary sync repairs what it can and stops on the rest:`n{1}" -f $reportViolations.Count, (($reportViolations | ForEach-Object { "  - $_" }) -join "`n"))
        }
        if ($reportUnchecked.Count -gt 0) {
            Write-Warning ("[markdownlint-gate] preflight only: {0}" -f (Get-SpecrewLintUncheckedText -Batches $reportUnchecked))
        }
        if ($null -ne $reportLaunchFailure) {
            Write-Warning ("[markdownlint-gate] preflight only: the lint step could not start: {0}. {1}Nothing was repaired. To check that it starts, run: npx --yes markdownlint-cli --version" -f $reportLaunchFailure, $(if ($reportEstablished) { 'The files after that launch were not checked. ' } else { '' }))
        }
        if ($report.MarkdownLintUnavailable) {
            if ($reportEstablished) { Write-Warning '[markdownlint-gate] preflight only: markdownlint-cli became unavailable at a later launch; the files after it were not checked and nothing was repaired' }
            else { Write-Warning '[markdownlint-gate] preflight only: markdownlint-cli unavailable; nothing was checked and nothing was repaired' }
        }
        if (-not $reportEstablished -and $null -eq $reportLaunchFailure -and -not $report.MarkdownLintUnavailable) {
            Write-Warning '[markdownlint-gate] preflight only: markdownlint reports nothing; nothing was repaired'
        }
        if (@($report.OversizedPaths).Count -gt 0) {
            Write-Warning ("[markdownlint-gate] preflight only: {0} file path(s) are too long to pass to the lint step and were not checked" -f @($report.OversizedPaths).Count)
        }
        return $gateResult
    }

    # The tree's uncommitted paths BEFORE the lint step, through the shared NUL-separated reader: no path is quoted, and a
    # rename's source is its own path - the earlier inline read cut its first three characters as if it were an entry
    # (feature 207 round 2, with finding-711a4cc7460f83fa).
    $dirtyBefore = $null
    try {
        # -ProjectRelative: compared with the repaired files' paths relative to the project root, which can be nested
        # inside the repository (review round 6 sweep, string-only sites).
        $statusBefore = Get-SpecrewGitStatusEntries -ProjectRoot $resolvedProjectRoot -ProjectRelative
        if ($statusBefore.Ok) {
            $dirtyBefore = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            foreach ($entry in @($statusBefore.Entries)) {
                $null = $dirtyBefore.Add([string]$entry.Path)
                if ($null -ne $entry.SourcePath) { $null = $dirtyBefore.Add([string]$entry.SourcePath) }
            }
        }
    }
    catch { $dirtyBefore = $null }

    # Step 2: invoke markdownlint --fix on the scoped files
    $result = Invoke-MarkdownLintAutoFix -MarkdownFiles $changedFiles -ProjectRoot $resolvedProjectRoot

    # Step 3: handle each outcome. The repaired list is derived, and the repairs said, FIRST: a launch that fails or
    # reports the tool unavailable after earlier batches repaired files leaves those repairs on disk, and the sync's
    # working-tree checks must still know them (feature 207 round 2, finding-a7f9180d3f20d020).
    if ($null -ne $dirtyBefore) {
        $gateResult.RepairedCleanPaths = @(foreach ($fixedFile in @($result.AutoFixedFiles)) {
                # Only the platform's separator becomes '/', so the path is compared with git's status paths as git gives
                # them: off Windows a backslash is part of a name (feature 207 round 5 sweep).
                $relativeFixed = [IO.Path]::GetRelativePath($resolvedProjectRoot, [IO.Path]::GetFullPath([string]$fixedFile)).Replace([IO.Path]::DirectorySeparatorChar, '/')
                if ($relativeFixed.StartsWith('../') -or [IO.Path]::IsPathRooted($relativeFixed)) { continue }
                if (-not $dirtyBefore.Contains($relativeFixed)) { $relativeFixed }
            })
    }

    # Auto-fixed files: said, on stderr (where the sync's other gate notices go), and the sync proceeds; the
    # boundary commit that follows carries the repaired files (B4F-083).
    if (@($result.AutoFixedFiles).Count -gt 0) {
        $fixedList = (@($result.AutoFixedFiles) | ForEach-Object { "  - $_" }) -join "`n"
        [Console]::Error.WriteLine(("[markdownlint-gate] auto-fixed markdownlint violations in {0} file(s); the boundary commit carries the repaired files:`n{1}" -f @($result.AutoFixedFiles).Count, $fixedList))
    }

    # A path that alone makes a launch longer than the limit is not launched; it is named so it can be linted by hand.
    if ($result.PSObject.Properties['OversizedPaths'] -and @($result.OversizedPaths).Count -gt 0) {
        $oversizedList = (@($result.OversizedPaths) | ForEach-Object { "  - {0}..." -f ([string]$_).Substring(0, [Math]::Min(120, ([string]$_).Length)) }) -join "`n"
        Write-Warning ("[markdownlint-gate] {0} file path(s) are too long to pass to the lint step and were not linted; lint them by hand:`n{1}" -f @($result.OversizedPaths).Count, $oversizedList)
    }

    # Failures the lint step already established refuse FIRST, before any warning-only path (feature 207 round 4,
    # finding-47ea153bdf4733aa): a later launch that could not start, or the tool becoming unavailable, used to return
    # with a warning before the gate looked at the violations or the unchecked batches earlier launches had found, and
    # the sync went on past a known violation. The message names everything established, and why the rest went
    # unchecked.
    $violationsFound = @($result.UnfixableViolations)
    # A check that ran and exited nonzero naming no file and line left its files unchecked; the sync does not read that
    # as clean (feature 207 round 3, finding-f2ddb1d3c354dc5f). This is not the tool being unavailable.
    $uncheckedBatches = @(if ($result.PSObject.Properties['UncheckedBatches']) { @($result.UncheckedBatches) })
    $launchFailure = if ($result.PSObject.Properties['LaunchFailure'] -and -not [string]::IsNullOrWhiteSpace([string]$result.LaunchFailure)) { ([string]$result.LaunchFailure).Trim().TrimEnd('.') } else { $null }
    if ($violationsFound.Count -gt 0 -or $uncheckedBatches.Count -gt 0) {
        $messageLines = New-Object System.Collections.Generic.List[string]
        $halts = New-Object System.Collections.Generic.List[string]
        if ($violationsFound.Count -gt 0) {
            # Unfixable violations are semantic and halt: the human, or the agent, edits the named lines.
            $null = $messageLines.Add(("[markdownlint-gate] Unfixable markdownlint violations remain in {0} location(s):" -f $violationsFound.Count))
            $null = $messageLines.Add((($violationsFound | ForEach-Object { "  - $_" }) -join "`n"))
            $null = $messageLines.Add('')
            $null = $messageLines.Add('These violations are semantic (e.g., MD013 line-length, MD024 duplicate-heading)')
            $null = $messageLines.Add('and require manual editing. Edit those file:line locations, then re-run boundary-sync.')
            $null = $messageLines.Add('')
            $null = $halts.Add('the unfixable lint findings are resolved')
        }
        if ($uncheckedBatches.Count -gt 0) {
            $null = $messageLines.Add(("[markdownlint-gate] {0}" -f (Get-SpecrewLintUncheckedText -Batches $uncheckedBatches)))
            $null = $messageLines.Add('')
        }
        if ($null -ne $launchFailure) {
            $null = $messageLines.Add(("[markdownlint-gate] A later lint launch could not start: {0}. The files after it were not checked. To check that it starts, run: npx --yes markdownlint-cli --version" -f $launchFailure))
            $null = $messageLines.Add('')
        }
        elseif ($result.MarkdownLintUnavailable) {
            $null = $messageLines.Add('[markdownlint-gate] markdownlint-cli became unavailable at a later launch, so the files after it were not checked.')
            $null = $messageLines.Add('')
        }
        if ($uncheckedBatches.Count -gt 0 -or $null -ne $launchFailure -or $result.MarkdownLintUnavailable) {
            $null = $halts.Add('the lint step checks the files it could not check')
        }
        $null = $messageLines.Add(('Boundary-sync HALTED until {0}.' -f ($halts -join ' and ')))
        throw ($messageLines -join "`n")
    }

    if ($result.MarkdownLintUnavailable) {
        Write-Warning '[markdownlint-gate] markdownlint-cli unavailable; skipping gate'
        return $gateResult
    }

    # Feature 207 T010 (E05, FR-007): a launch that cannot start is named with its reason and one step, as the
    # unavailable case is, instead of escaping as a raw error. CI's own markdownlint still checks the files.
    if ($null -ne $launchFailure) {
        Write-Warning ("[markdownlint-gate] the lint step could not start: {0}. The sync goes on without it. To check that it starts, run: npx --yes markdownlint-cli --version" -f $launchFailure)
        return $gateResult
    }

    return $gateResult
}

function Invoke-PreFeatureCloseoutWorkingTreeGate {
    # Closes the Rule 14B / Proposal 099 gap exposed by F-039: at feature-closeout
    # boundary, the git working tree must NOT contain unstaged or untracked
    # feature-implementation files. The 2026-05-22 F-039 release shipped its
    # closeout declaration ("F-039 shipped as v0.25.0") while ~1900 lines of
    # implementation code (helpers, ValidateSet additions, bypass flag, gate
    # preambles, tests) sat uncommitted in the working tree. Closeout should
    # not have advanced. This gate prevents the same failure class.
    #
    # Triggered only at feature-closeout boundary (not earlier boundaries — those
    # are governed by Rule 14B at every-boundary cadence; feature-closeout is
    # the last enforcement point before the audit trail goes immutable).
    #
    # Feature 207 T011 (E20, FR-009): -LintRepairedPaths are the files this sync's lint gate repaired that were clean
    # before it (relative, '/'-separated). They are the boundary's own repair, not uncommitted implementation work: they
    # are not counted, and they are named. A file uncommitted before the lint gate is never in the list.
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectPath,

        [Parameter(Mandatory = $true)]
        [string]$BoundaryType,

        [AllowEmptyCollection()]
        [string[]]$LintRepairedPaths = @()
    )

    if ($BoundaryType -ne 'feature-closeout') { return }

    $resolvedProjectRoot = Resolve-ProjectPath -Path $ProjectPath

    # Feature 207 round 2 (finding-711a4cc7460f83fa): the shared NUL-separated reader. Plain porcelain quoted a path
    # with a space or a non-ASCII character, so the lint step's literal repaired paths never matched it. git's warnings
    # on stderr ("could not open directory ...") are not entries: the reader keeps them out, as the ErrorRecord skip did.
    try {
        # -ProjectRelative: the patterns below and the lint step's repaired paths are relative to the project root, which
        # can be nested inside the repository (review round 6 sweep, string-only sites).
        $status = Get-SpecrewGitStatusEntries -ProjectRoot $resolvedProjectRoot -ProjectRelative
    }
    catch {
        Write-Warning ("[feature-closeout-working-tree-gate] git status raised: {0}; skipping gate." -f $_.Exception.Message)
        return
    }

    if (-not $status.Ok) {
        Write-Warning ("[feature-closeout-working-tree-gate] git status non-zero exit ({0}); skipping gate." -f $status.ExitCode)
        return
    }

    $statusEntries = @($status.Entries)
    if ($statusEntries.Count -eq 0) { return }

    # Session-state paths that legitimately churn during boundary work.
    # These are written by canonical sync helpers and expected to be
    # mid-update at boundary-sync time. Excluded from the gate.
    $excludePathPatterns = @(
        '\.specrew/last-validator-summary\.json'
        '\.specrew/last-start-prompt\.md'
        '\.specrew/start-context\.json'
        '\.specrew/version-check-cache\.json'
        '\.specrew/\.cache/'
        '\.squad/identity/now\.md'
        '\.squad/decisions\.md'
        '\.specify/feature\.json'
        # The feature closeout-dashboard is generated AT this boundary by
        # scaffold-feature-closeout-dashboard.ps1 (which then calls this sync), so it cannot be
        # committed before the gate runs -- like the session-state churn above, it is a
        # boundary-produced artifact, not pre-boundary implementation work. The exclusion is
        # narrow and fully anchored: ^specs/<feature>/closeout-dashboard.md exactly. Start-anchoring
        # keeps docs/specs/.../closeout-dashboard.md and scripts/specs/... gated by ^docs/ / ^scripts/;
        # end-anchoring keeps closeout-dashboard.md.bak / .tmp gated. Other specs/ surfaces (spec.md,
        # plan.md, ...) stay gated by the ^specs/ relevance pattern below.
        '^specs/[^/]+/closeout-dashboard\.md$'
    )

    # Feature-implementation surfaces that MUST be committed before closeout.
    # Treat deployed Spec Kit / Specrew extension companions as one surface:
    # excluding only boundary-owned session state prevents partial closeout
    # commits where `.specify/extensions/` is visible but its registration or
    # template companions are silently ignored.
    $featureRelevantPathPatterns = @(
        '^scripts/'
        '^extensions/'
        '^\.specify/'
        '^tests/'
        '^docs/'
        '^proposals/'
        '^specs/'
        '^README'
        '^CHANGELOG'
        '^NOTICE'
        '^Specrew\.psd1'
    )

    $relevantUncommitted = New-Object System.Collections.Generic.List[string]
    $lintRepairedExempt = New-Object System.Collections.Generic.List[string]
    foreach ($entry in $statusEntries) {
        # git's warnings on stderr never reach here: under the old `2>&1` read they arrived as ErrorRecords, and
        # `.Length` on one of them under StrictMode killed the feature-closeout sync (found running the nine-boundary
        # harness against a package from a deep path). A rename is one entry under its new path; its refusal line
        # keeps git's "old -> new" form.
        $normalizedPath = [string]$entry.Path
        if ([string]::IsNullOrWhiteSpace($normalizedPath)) { continue }
        $line = if ($null -ne $entry.SourcePath) { '{0} {1} -> {2}' -f $entry.Status, $entry.SourcePath, $normalizedPath } else { '{0} {1}' -f $entry.Status, $normalizedPath }

        $isExcluded = $false
        foreach ($p in $excludePathPatterns) {
            if ($normalizedPath -match $p) { $isExcluded = $true; break }
        }
        if ($isExcluded) { continue }
        if (@($LintRepairedPaths) -ccontains $normalizedPath) { $null = $lintRepairedExempt.Add($normalizedPath); continue }

        $isRelevant = $false
        foreach ($p in $featureRelevantPathPatterns) {
            if ($normalizedPath -match $p) { $isRelevant = $true; break }
        }
        if ($isRelevant) {
            $null = $relevantUncommitted.Add($line.Trim())
        }
    }

    if ($lintRepairedExempt.Count -gt 0) {
        Write-Warning ("[feature-closeout-working-tree-gate] {0} file(s) the lint step repaired in this sync, clean before it, are not counted; the boundary commit carries them:`n{1}" -f $lintRepairedExempt.Count, (($lintRepairedExempt | ForEach-Object { "  - $_" }) -join "`n"))
    }

    if ($relevantUncommitted.Count -eq 0) { return }

    $upstreamBranch = Get-SpecrewGitUpstreamBranch -ProjectRoot $resolvedProjectRoot
    $hasUpstream = -not [string]::IsNullOrWhiteSpace($upstreamBranch)
    $commitRequirementLine = if ($hasUpstream) {
        ("Feature-closeout requires ALL implementation work to be committed AND pushed to the configured upstream ({0})." -f $upstreamBranch)
    }
    else {
        'Feature-closeout requires ALL implementation work to be committed before closeout.'
    }
    $deliveryStep = if ($hasUpstream) {
        ("  4. Push to upstream ({0}): git push" -f $upstreamBranch)
    }
    else {
        '  4. No upstream is configured for this branch; after committing, continue locally or configure a remote only if your delivery path requires one.'
    }

    $fileList = ($relevantUncommitted | ForEach-Object { "  - $_" }) -join "`n"
    $messageLines = @(
        ("[feature-closeout-working-tree-gate] {0} feature-implementation file(s) are unstaged or uncommitted at feature-closeout boundary:" -f $relevantUncommitted.Count)
        $fileList
        ''
        $commitRequirementLine
        'This gate exists because the F-039 / Proposal 065 closeout on 2026-05-22 declared'
        '"shipped as v0.25.0" while ~1900 lines of implementation code sat uncommitted in'
        'the working tree. The closeout boundary advanced under that hollow state.'
        ''
        'Per Coordinator governance Rule 14B + memory feedback-pr-at-feature-close-sdlc:'
        ''
        '  1. Review the unstaged surfaces: git status'
        '  2. Stage them: git add <files>'
        "  3. Commit: git commit -m 'feat(F-NNN): <description>'"
        $deliveryStep
        '  5. Re-invoke /speckit.specrew-speckit.sync-feature-closeout'
        ''
        'Boundary-sync HALTED until the working tree contains no uncommitted feature-implementation surfaces.'
    )
    throw ($messageLines -join "`n")
}

function Get-SpecrewGitUpstreamBranch {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot
    )

    $upstreamOutput = @(& git -C $ProjectRoot rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>$null)
    $upstreamExitCode = $LASTEXITCODE
    $global:LASTEXITCODE = 0
    if ($upstreamExitCode -ne 0) {
        return $null
    }

    foreach ($line in $upstreamOutput) {
        $candidate = ([string]$line).Trim()
        if (-not [string]::IsNullOrWhiteSpace($candidate)) {
            return $candidate
        }
    }

    return $null
}

function Invoke-SpecrewAutoRenderDashboard {
    # Proposal 046 (auto-render at iteration + feature closeout) — inlined as part of the
    # F-040 dogfooding fix bundle (2026-05-23). Shells out to specrew-where.ps1 with the
    # appropriate --capture-kind and --output-path so the per-iteration dashboard.md and
    # per-feature closeout-dashboard.md artifacts exist without manual invocation.
    #
    # Errors are caller-wrapped (try/catch with Write-Warning) so a renderer failure
    # never blocks the boundary-sync — boundary state writes already happened above.
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$OutputPath,

        [Parameter(Mandatory = $true)]
        [ValidateSet('iteration-closeout', 'feature-closeout')]
        [string]$CaptureKind,

        [AllowNull()]
        [string]$FeatureRef,

        [AllowNull()]
        [string]$IterationNumber,

        [switch]$PreserveExistingArtifact
    )

    # Locate specrew-where.ps1 in the same scripts/ root that holds this file.
    $scriptsRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $whereScript = Join-Path $scriptsRoot 'scripts\specrew-where.ps1'
    if (-not (Test-Path -LiteralPath $whereScript -PathType Leaf)) {
        # Module-installed layout: scripts/internal/sync-boundary-state.ps1 sits beside
        # scripts/specrew-where.ps1 at the module root.
        $whereScript = Join-Path (Split-Path -Parent $PSScriptRoot) 'specrew-where.ps1'
    }
    if (-not (Test-Path -LiteralPath $whereScript -PathType Leaf)) {
        Write-Warning "[auto-dashboard] specrew-where.ps1 not found near sync-boundary-state.ps1; skipping render."
        return
    }

    $whereArgs = @(
        '-ProjectPath', $ProjectRoot,
        '-OutputPath', $OutputPath,
        '-CaptureKind', $CaptureKind,
        '-NoColor'
    )
    if ($PreserveExistingArtifact.IsPresent) {
        $whereArgs += '-PreserveExistingArtifact'
    }
    if (-not [string]::IsNullOrWhiteSpace($FeatureRef)) {
        $whereArgs += @('-FeatureId', $FeatureRef)
    }
    $effectiveIterationNumber = Normalize-SpecrewIterationNumber -IterationNumber $IterationNumber
    if (-not [string]::IsNullOrWhiteSpace($effectiveIterationNumber)) {
        $whereArgs += @('-IterationNumber', $effectiveIterationNumber)
    }

    & pwsh -NoProfile -ExecutionPolicy Bypass -File $whereScript @whereArgs *>&1 | Out-Null
    $whereExit = $LASTEXITCODE
    $global:LASTEXITCODE = 0
    if ($whereExit -ne 0) {
        Write-Warning ("[auto-dashboard] specrew-where exited with code {0}; '{1}' may be missing or stale." -f $whereExit, $OutputPath)
    }
}

function Invoke-SpecrewBoundaryStateSync {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectPath,

        [Parameter(Mandatory = $true)]
        [string]$BoundaryType,

        [AllowNull()]
        [string]$FeatureRef,

        [AllowNull()]
        [string]$IterationNumber,

        [AllowNull()]
        [string]$TaskId,

        [AllowNull()]
        [string]$AuthCommitHash,

        [AllowNull()]
        [string]$IdentityFocusArea,

        [AllowNull()]
        [string]$IdentityActiveIssues,

        [AllowNull()]
        [string]$IdentityBody,

        [AllowNull()]
        [string]$HandoffText,

        [switch]$PreflightOnly
    )

    $aliasMap = @{
        'spec'               = 'specify'
        'specify'            = 'specify'
        'clarify'            = 'clarify'
        'plan'               = 'plan'
        'tasks'              = 'tasks'
        'before-implement'   = 'before-implement'
        'implement'          = 'review-signoff'
        'review'             = 'review-signoff'
        'review-signoff'     = 'review-signoff'
        'retro'              = 'retro'
        'iteration'          = 'iteration-closeout'
        'iteration-closeout' = 'iteration-closeout'
        'closeout'           = 'iteration-closeout'
        'feature'            = 'feature-closeout'
        'feature-closeout'   = 'feature-closeout'
    }

    $normalizedInput = if ($null -eq $BoundaryType) { '' } else { $BoundaryType.Trim().ToLowerInvariant() }
    if (-not $aliasMap.ContainsKey($normalizedInput)) {
        $suggestions = New-Object System.Collections.Generic.List[string]
        foreach ($key in $aliasMap.Keys) {
            if ($key -like "*$normalizedInput*" -or $normalizedInput -like "*$key*") {
                $suggestions.Add(("{0} -> {1}" -f $key, $aliasMap[$key])) | Out-Null
            }
        }
        $suggestionText = if ($suggestions.Count -gt 0) {
            " Did you mean one of: $($suggestions -join ', ')."
        } else {
            " Valid boundaries and aliases are: specify, clarify, plan, tasks, before-implement, review-signoff, retro, iteration-closeout, feature-closeout."
        }
        throw "Unrecognized boundary type or alias '$BoundaryType'.$suggestionText"
    }

    $BoundaryType = $aliasMap[$normalizedInput]
    $effectiveIterationNumber = Normalize-SpecrewIterationNumber -IterationNumber $IterationNumber
    $paths = Get-SpecrewSessionStatePaths -ProjectRoot $ProjectPath

    if (-not [string]::IsNullOrWhiteSpace($HandoffText)) {
        $moduleRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
        $handoffValidatorScript = Join-Path $moduleRoot 'extensions\specrew-speckit\validators\handoff-governance-validator.ps1'
        if (-not (Test-Path -LiteralPath $handoffValidatorScript -PathType Leaf)) {
            throw ("Boundary sync '{0}' cannot validate handoff text because the handoff validator is missing at {1}." -f $BoundaryType, $handoffValidatorScript)
        }

        $packetOutput = @(& pwsh -NoProfile -ExecutionPolicy Bypass -File $handoffValidatorScript -ProjectRoot $paths.ProjectRoot -ResponseText $HandoffText -BoundaryName $BoundaryType -ResponseScope boundary-handoff -BarePathBoundaryHandoffSeverity validation-fail 2>&1)
        if ($LASTEXITCODE -ne 0) {
            $messageLines = New-Object System.Collections.Generic.List[string]
            $messageLines.Add(("[boundary-handoff-validation-gate] Boundary sync '{0}' rejected the supplied handoff text before state advancement." -f $BoundaryType)) | Out-Null
            foreach ($line in $packetOutput) {
                $messageLines.Add(("  {0}" -f $line)) | Out-Null
            }
            throw ($messageLines -join "`n")
        }
    }

    # Proposal 088: pre-sync markdownlint gate. Catches lint violations at
    # boundary-time so they never reach PR-CI Lint and cause the catch-fix-retry
    # cycle. Runs BEFORE any state-file writes; if violations are found, throws
    # with a clear directive instead of half-syncing.
    # Feature 207 T011 (E20, FR-009): the files the lint gate repaired, clean before it, go to both working-tree checks
    # of this sync, which neither count them nor stay silent about them.
    # Feature 207 T012 (E44, FR-050): a preflight-only sync changes no file, so its lint step reports and repairs nothing.
    $lintGateResult = Invoke-PreBoundaryMarkdownLintGate -ProjectPath $ProjectPath -ReportOnly:$PreflightOnly
    $lintRepairedPaths = [string[]]@(if ($null -ne $lintGateResult -and $lintGateResult.PSObject.Properties['RepairedCleanPaths']) { @($lintGateResult.RepairedCleanPaths) })
    Invoke-PreFeatureCloseoutWorkingTreeGate -ProjectPath $ProjectPath -BoundaryType $BoundaryType -LintRepairedPaths $lintRepairedPaths

    $effectiveFeatureRef = $FeatureRef
    if ([string]::IsNullOrWhiteSpace($effectiveFeatureRef) -and (Test-Path -LiteralPath $paths.FeatureJsonPath -PathType Leaf)) {
        try {
            $featureJson = Get-Content -LiteralPath $paths.FeatureJsonPath -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 12
            $schema = Get-SpecrewStateSchemaVersion -State $featureJson -Path $paths.FeatureJsonPath
            # v0/v1 behavior: feature_directory remains the feature-ref source of truth
            if (-not [string]::IsNullOrWhiteSpace([string]$featureJson['feature_directory'])) {
                $effectiveFeatureRef = Split-Path -Leaf ([string]$featureJson['feature_directory'])
            }
        }
        catch {
            if (Test-IsUnsupportedSpecrewSchemaError -ErrorRecord $_) {
                throw
            }
        }
    }

    # Feature 207 E201, and iteration 003 T034 (FR-115): ONE SYNC WORKS IN ONE ITERATION, resolved here, before the plan gates:
    # the iteration given, else the newest folder, as the review campaign and the session resolve it. Without this the steps
    # below each found their own: the truth gate read the copies of the iteration the session still named, so after a closed
    # iteration 001 the plan sync for 002, which the sync-plan command runs without a number, was refused over 001's files.
    # specify and clarify come before any iteration, and a feature with no iteration folder stays unresolved as before.
    if ([string]::IsNullOrWhiteSpace($effectiveIterationNumber) -and -not [string]::IsNullOrWhiteSpace($effectiveFeatureRef) -and $BoundaryType -notin @('specify', 'clarify')) {
        try {
            $activeFeaturePath = Resolve-SpecrewFeatureDirectory -ProjectRoot $paths.ProjectRoot -FeatureRef $effectiveFeatureRef
            $activeIterationDir = Resolve-SpecrewIterationStateTruthDirectory -FeaturePath $activeFeaturePath -IterationNumber $null
            if ($null -ne $activeIterationDir) { $effectiveIterationNumber = Normalize-SpecrewIterationNumber -IterationNumber $activeIterationDir.Name }
        }
        catch { $null = $_ }
    }

    if ($BoundaryType -eq 'specify') {
        # FR-027 (A3): the lens-applicability intake must complete before the specify boundary is
        # synced, so the accepted spec is lens-informed. Enforced here (not prompt-only): refuses
        # sync-specify for a substantive feature in a lens-catalog project until the feature-level
        # lens-applicability.json exists.
        Invoke-SpecrewSpecifyBoundaryLensGate `
            -ProjectRoot $paths.ProjectRoot `
            -FeatureRef $effectiveFeatureRef | Out-Null
    }

    if ($BoundaryType -eq 'plan') {
        Invoke-SpecrewDesignAnalysisPlanBoundaryGate `
            -ProjectRoot $paths.ProjectRoot `
            -FeatureRef $effectiveFeatureRef `
            -IterationNumber $effectiveIterationNumber | Out-Null
        # Feature 203 T007 (FR-002): a review budget above co_review_max_rounds, naming an unknown reviewer, or unreadable
        # is refused here, before any state write, and again when the before-implement verdict snapshots it.
        Invoke-SpecrewReviewBudgetPlanGate -ProjectRoot $paths.ProjectRoot -FeatureRef $effectiveFeatureRef | Out-Null
    }

    # Feature 207 iteration 003 T015 (FR-088): before any state write, and in the preflight too.
    if ($BoundaryType -eq 'feature-closeout') {
        Invoke-ReviewUnreviewedFixesCloseoutGate -ProjectRoot $paths.ProjectRoot -FeatureRef $effectiveFeatureRef | Out-Null
    }

    # Beta3 class closure for the "reviewer cannot catch the packet's own structural defect" class:
    # the zero-spend checks run before the ratchet, provider work, or any state write. PreflightOnly is
    # the workshop's pre-writer probe and intentionally does not demand a clean/committed artifact tree.
    $repositoryGovernancePath = Join-Path $paths.ProjectRoot '.specrew/repository-governance.yml'
    if (-not $PreflightOnly.IsPresent -and (Test-Path -LiteralPath $repositoryGovernancePath -PathType Leaf)) {
        Invoke-SpecrewGatePreflight `
            -ProjectRoot $paths.ProjectRoot `
            -BoundaryType $BoundaryType `
            -FeatureRef $effectiveFeatureRef `
            -IterationNumber $effectiveIterationNumber `
            -LintRepairedPaths $lintRepairedPaths `
            -FailOnError | Out-Null
    }

    # Beta3 stabilization: let the workshop run the exact boundary validation BEFORE it invokes
    # the spec writer or creates a boundary commit. This deliberately returns before the ratchet,
    # lifecycle truth gates, constraint ledger, and every state-file write. A successful preflight
    # proves only that the current artifacts are structurally ready to enter the boundary command;
    # it never records or authorizes a crossing.
    if ($PreflightOnly) {
        # Feature 207 iteration 002 T006 (FR-064, E216): the preflight reaches the review sign-off gate, read-only, so
        # that a sign-off the sync will refuse is not reported as ready. Measured on feature 207 iteration 001
        # (DRIFT-095): the preflight reported success, and three minutes later the sync refused at this gate.
        if ($BoundaryType -eq 'review-signoff') {
            Set-SpecrewBoundaryHumanAuthorityStoreRoot -ProjectRoot $paths.ProjectRoot
            Invoke-ContinuousCoReviewSignoffGateIfEnabled `
                -ProjectRoot $paths.ProjectRoot `
                -BoundaryType $BoundaryType `
                -PreflightOnly | Out-Null
        }
        return [pscustomobject]@{
            success          = $true
            preflight_only   = $true
            boundary_type    = $BoundaryType
            feature_ref      = $effectiveFeatureRef
            iteration_number = $effectiveIterationNumber
        }
    }

    # F-198 FR-002: the boundary ratchet. The first unapproved crossing still records (F-174 -
    # no human was present to ask on a non-stopping host), but a SECOND advance while an earlier
    # human-judgment crossing is unapproved refuses loudly here - deterministic, host-neutral,
    # no hook dependency. Re-syncing the SAME boundary stays allowed (idempotent re-record).
    Invoke-SpecrewBoundaryRatchetGate `
        -ProjectRoot $paths.ProjectRoot `
        -RequestedBoundary $BoundaryType | Out-Null

    # Feature 207 E201: a crossing record left at a step the human approved and a later iteration cycle has moved past
    # (the ratchet read it as clean above) names the closed iteration in the session too. This sync works in the iteration
    # resolved above. The crossing itself is re-recorded below at this sync's commit, and the repair is journaled once.
    $staleWorking = $null
    try { $staleWorking = (Get-SpecrewWorkingBoundaryReading -ProjectRoot $paths.ProjectRoot).Stale } catch { $staleWorking = $null }

    # Feature 207 iteration 002 T002 (FR-060, E220): A REFUSED SYNC CHANGES NO FILE. The truth gate below first brings the
    # iteration's copies (state.md Current Phase, plan.md Status) forward from the approval ledger, and three refusals can
    # follow that write: the gate's own, a boundary commit that is not the current one, and the review sign-off gate.
    # Each left plan.md changed in the working tree after a sync that recorded nothing; the human met an uncommitted
    # change they had not made, and the next sync refused a tree that was not clean. The copies are read here and put
    # back when one of those refusals ends the sync. A sync that goes through keeps what it wrote, as before.
    # Review round 1 (finding-c29032ccadd66368): the truth gate notes the writes it makes, each with the bytes before and
    # after; the put-back undoes those and only while the file still holds them. A file that something else changed in
    # the meantime is kept as it is, and the refusal says so in one sentence.
    $copyWrites = New-Object System.Collections.Generic.List[object]
    try {
        Invoke-SpecrewIterationStateTruthGate `
            -ProjectRoot $paths.ProjectRoot `
            -BoundaryType $BoundaryType `
            -FeatureRef $effectiveFeatureRef `
            -IterationNumber $effectiveIterationNumber `
            -CopyWrites $copyWrites

        # Feature 203 T031 (B5F-093): the previous commit is this feature's own last sync, not another feature's later one
        # merged in from main; with no feature known, the last entry by position as before.
        $latestBoundary = Get-LatestSpecrewBoundarySyncState -ProjectRoot $paths.ProjectRoot -FeatureRef $effectiveFeatureRef
        $effectiveAuthCommitHash = Resolve-SpecrewBoundaryAuthCommitHash -ProjectRoot $paths.ProjectRoot -AuthCommitHash $AuthCommitHash
        try {
            if ($null -ne $latestBoundary -and -not [string]::IsNullOrWhiteSpace([string]$latestBoundary.auth_commit_hash)) {
                $constraintChanges = @(Get-SpecrewConstraintChanges `
                    -ProjectRoot $paths.ProjectRoot `
                    -FeatureRef $effectiveFeatureRef `
                    -IterationNumber $effectiveIterationNumber `
                    -PreviousCommitHash ([string]$latestBoundary.auth_commit_hash) `
                    -CurrentCommitHash $effectiveAuthCommitHash)
                Publish-SpecrewConstraintChangeRecords `
                    -ProjectRoot $paths.ProjectRoot `
                    -BoundaryType $BoundaryType `
                    -Changes $constraintChanges `
                    -NowUtc ((Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'))
            }
        }
        catch {
            Write-Warning ("Boundary sync '{0}' could not record constraint edits: {1}" -f $BoundaryType, $_.Exception.Message)
        }

        # T073 / FR-025 / SC-019 / SC-020: opt-in continuous-co-review signoff gate. A no-op for
        # every boundary except review-signoff and a no-op unless co_review_gate_enforcement is
        # enabled; when ON it refuses signoff (throws) on un-reviewed/stale/uncovered state. $BoundaryType
        # is canonical here (implement/review both alias to review-signoff). Out-Null guards the
        # boundary-sync result pipeline against the gate's allow-path return value.
        Set-SpecrewBoundaryHumanAuthorityStoreRoot -ProjectRoot $paths.ProjectRoot
        Invoke-ContinuousCoReviewSignoffGateIfEnabled `
            -ProjectRoot $paths.ProjectRoot `
            -BoundaryType $BoundaryType | Out-Null
    }
    catch {
        $refusal = $_
        $keptEdits = @(Restore-SpecrewSyncCopySnapshot -ProjectRoot $paths.ProjectRoot -Snapshot $copyWrites.ToArray() -BoundaryType $BoundaryType)
        if ($keptEdits.Count -gt 0) { throw ((([string]$refusal.Exception.Message).TrimEnd()) + ' ' + (Get-SpecrewSyncKeptEditSentence -Names $keptEdits)) }
        throw
    }

    $boundaryOrder = @(Get-SpecrewBoundaryOrder)
    $expectedBoundaryType = if ($null -eq $latestBoundary) {
        $boundaryOrder[0]
    }
    else {
        $latestBoundaryIndex = [Array]::IndexOf($boundaryOrder, [string]$latestBoundary.boundary_type)
        if ($latestBoundaryIndex -ge 0 -and $latestBoundaryIndex -lt ($boundaryOrder.Count - 1)) {
            $boundaryOrder[$latestBoundaryIndex + 1]
        }
        else {
            $null
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($expectedBoundaryType) -and $expectedBoundaryType -ne $BoundaryType) {
        Add-SpecrewBoundarySyncWarningLedgerEntry -ProjectRoot $paths.ProjectRoot -BoundaryType $BoundaryType -LatestBoundary $latestBoundary -Message ("Expected next boundary '{0}' but received '{1}'." -f $expectedBoundaryType, $BoundaryType)
    }

    $sessionState = New-SpecrewSessionState `
        -BoundaryType $BoundaryType `
        -ProjectRoot $paths.ProjectRoot `
        -FeatureRef $effectiveFeatureRef `
        -IterationNumber $effectiveIterationNumber `
        -TaskId $TaskId `
        -AuthCommitHash $effectiveAuthCommitHash

    Sync-SpecrewFeatureClaimForBoundary `
        -ProjectRoot $paths.ProjectRoot `
        -BoundaryType $BoundaryType `
        -FeatureRef $sessionState.feature_ref `
        -NowUtc $sessionState.recorded_at

    $identityAdditionalFrontmatter = $null
    if (-not [string]::IsNullOrWhiteSpace($IdentityFocusArea) -or -not [string]::IsNullOrWhiteSpace($IdentityActiveIssues)) {
        $identityAdditionalFrontmatter = [ordered]@{}
        if (-not [string]::IsNullOrWhiteSpace($IdentityFocusArea)) {
            $identityAdditionalFrontmatter['focus_area'] = $IdentityFocusArea.Trim()
        }
        if (-not [string]::IsNullOrWhiteSpace($IdentityActiveIssues)) {
            $identityAdditionalFrontmatter['active_issues'] = $IdentityActiveIssues.Trim()
        }
    }

    # Post-F-029 corrigendum: at feature-closeout, force body refresh so the
    # resume directive does not persist into the next session and trick the Crew
    # into re-investigating the closed feature. Other boundaries preserve any
    # human-edited body via the existing "preserve existing body" path.
    $promptBody = Get-SpecrewPromptBody -SessionState $sessionState
    Update-SpecrewMarkdownStateFile `
        -Path $paths.PromptPath `
        -SessionState $sessionState `
        -DefaultBody $promptBody `
        -PreferredBody $promptBody `
        -UsePreferredBody:($BoundaryType -eq 'feature-closeout')
    try {
        $baselineCommitHash = Get-SpecrewCurrentHeadCommitHash -ProjectRoot $paths.ProjectRoot
        Update-BaselineCommitHashInFrontmatter -PromptPath $paths.PromptPath -NewBaselineHash $baselineCommitHash
    }
    catch {
        # Brittle coupling: keep this thrown-message literal aligned with the catch-condition match below.
        if ($_.Exception.Message -eq 'Failed to resolve the current HEAD commit hash.') {
            Write-Warning ("Boundary sync '{0}' could not refresh baseline_commit_hash because the current HEAD commit hash could not be resolved." -f $BoundaryType)
        }
        else {
            throw "Failed to refresh baseline_commit_hash in '$($paths.PromptPath)': $($_.Exception.Message)"
        }
    }
    # F-174 iteration 011 (T005, FR-026 / decision f174-i011-verdict-authority-stop-hook) — boundary-sync NO
    # LONGER asserts boundary authorization. The verdict is the most integrity-critical state in the system: it
    # is the one signal asserting a HUMAN authorized a boundary crossing. Sync is params-only AND agent-invoked,
    # so it has NO agent-unforgeable human-verdict signal — therefore it MUST NOT record one. The code that was
    # here fabricated `approved for <boundary>` (a literal string) attributed to the git committer with NO human
    # signal at all; an agent that ran sync on a bare "continue" (DF-5) wrote a verdict_history record asserting
    # a human approved when none did. That fabrication is DELETED.
    #
    # Sync now records ONLY the MECHANICAL crossing (session_state.boundary_type via Update-SpecrewStartContext
    # below + the boundary-sync ledger / lifecycle event). It NEVER advances last_authorized_boundary and NEVER
    # appends verdict_history. Authorization is captured by TWO mechanisms, both grounded in a REAL human action,
    # neither fabricating:
    #   - PRIMARY (deterministic): the Stop / UserPromptSubmit hook — the only surface that sees the human's
    #     actual typed verdict in the host transcript — captures the verdict token tied to the crossed boundary
    #     and advances last_authorized_boundary (Update-SpecrewRollingHandover, T004; evidence source
    #     'hook-captured-from-transcript').
    #   - SECOND CHANCE (explicit re-confirm): when the hook did not capture (a crash between this sync and the
    #     Stop, an ambiguous/markerless packet) OR the host has NO hooks (antigravity), the crossing stays
    #     un-authorized; the resume / `specrew where` / `specrew start` surface "<boundary> committed, AWAITING
    #     your verdict" and ask, and the human's confirmation is recorded via the EXISTING
    #     Add-SpecrewBoundaryAuthorization writer (T006; evidence source 'human-confirmed-at-resume'). On a hook
    #     host that re-confirmation is a new human turn caught by the next hook fire (still deterministic); on a
    #     hookless host it is agent-relayed — functional, but honestly weaker than a hook capture.
    # Invariant, every host: sync never auto-invents an approval; the gate advances only on a real
    # surfaced-pending -> human-response cycle. Safety rule (the maintainer's): prefer losing a real approval
    # (the human re-confirms once) over inventing, inferring, or carrying forward an unproven one.

    Update-SpecrewStartContext -Path $paths.ContextPath -SessionState $sessionState
    # Feature 202 T010 (FR-017): a sync is a feature writer, so it stamps the pointer with this feature and branch.
    # feature-closeout clears it further down, so a closed feature never stays the pointer's answer.
    if ($BoundaryType -ne 'feature-closeout' -and -not [string]::IsNullOrWhiteSpace([string]$sessionState.feature_ref) -and [string]$sessionState.feature_ref -ne '(none)') {
        $null = Set-SpecrewActiveFeaturePointer -ProjectRoot $paths.ProjectRoot -FeatureRef ([string]$sessionState.feature_ref)
    }
    $pendingVerdictStop = $null
    try {
        Set-SpecrewPendingBoundaryCrossingScope `
            -ProjectRoot $paths.ProjectRoot `
            -WorkingBoundary $BoundaryType `
            -BoundaryCommitHash $effectiveAuthCommitHash `
            -RecordedAt $sessionState.recorded_at `
            -OpenNextCrossingWhenBoundaryAuthorized `
            -AnnounceMintRefusal | Out-Null
        if ($null -ne $staleWorking) {
            $repairedScope = $null
            try {
                $repairedState = Get-SpecrewBoundaryEnforcementState -ProjectRoot $paths.ProjectRoot
                if ($repairedState.State.Contains('pending_crossing')) { $repairedScope = ConvertTo-SpecrewBoundaryMap -Value $repairedState.State['pending_crossing'] }
            }
            catch { $repairedScope = $null }
            $oldScope = $staleWorking.Scope
            $oldRepairCommit = if ($null -ne $oldScope -and $oldScope.Contains('boundary_commit_hash')) { [string]$oldScope['boundary_commit_hash'] } else { $null }
            $newRepairWorking = if ($null -ne $repairedScope) { [string]$repairedScope['working_boundary'] } else { [string]$BoundaryType }
            $newRepairCommit = if ($null -ne $repairedScope) { [string]$repairedScope['boundary_commit_hash'] } else { [string]$effectiveAuthCommitHash }
            $null = Write-SpecrewStaleCrossingRepair -ProjectRoot $paths.ProjectRoot `
                -OldWorkingBoundary ([string]$staleWorking.WorkingBoundary) `
                -OldBoundaryCommitHash $oldRepairCommit `
                -NewWorkingBoundary $newRepairWorking `
                -NewBoundaryCommitHash $newRepairCommit `
                -Iteration ([string]$sessionState.iteration_number) -NowUtc $sessionState.recorded_at
            # The same repair in plain words on the sync's normal output, so the human reading it learns what changed.
            $shortCommit = { param([string]$c) if ([string]::IsNullOrWhiteSpace($c)) { 'no commit' } else { 'commit ' + $c.Trim().Substring(0, [Math]::Min(9, $c.Trim().Length)) } }
            Write-Host ("Specrew repaired an out-of-date step record. It still pointed at '{0}' ({1}), which was approved and which a later iteration has moved past. It now points at '{2}' in iteration {3} ({4}). No approval was added or removed." -f `
                    [string]$staleWorking.WorkingBoundary, (& $shortCommit $oldRepairCommit), $newRepairWorking, [string]$sessionState.iteration_number, (& $shortCommit $newRepairCommit))
        }
        $pendingVerdictStop = Sync-SpecrewPendingVerdictStopArtifact -ProjectRoot $paths.ProjectRoot -SessionState $sessionState
    }
    catch {
        # FR-066 (amended 2026-08-03), T088. This catch used to degrade to a bare
        # HasPendingVerdict=$false behind a Write-Warning — a value identical to "no verdict is
        # pending", so no caller could tell that the crossing had FAILED to record. T087 measured
        # the consequence: sync returned success=true, wrote no artifact, and the provider then
        # emitted nothing at all, so a brand-new project's first boundary passed with no
        # enforcement surface and no human-visible signal.
        #
        # The failure is now a first-class state. A warning is NOT a state a caller can branch on
        # (NFR-002), so the warning is kept for the console and the STATE is what travels.
        $failureReason = [string]$_.Exception.Message
        Write-Warning ("Boundary sync '{0}' could not establish the boundary crossing record: {1}" -f $BoundaryType, $failureReason)
        $pendingVerdictStop = [pscustomobject]@{
            HasPendingVerdict = $false
            RecordStatus      = 'unrecordable'
            FailureReason     = $failureReason
            IsFirstBoundary   = $true
            Path              = Get-SpecrewPendingVerdictStopPath -ProjectRoot $paths.ProjectRoot
            Boundary          = $null
            ApprovalPhrase    = $null
            Marker            = $null
            CrossingId        = $null
            BoundaryCommitHash = $null
            ArtifactStateKind = $null
            ArtifactStateId   = $null
        }
    }
    # F-206 T023 (bug list item 23): the tracked identity file records the feature path relative to the project.
    $identitySessionState = $sessionState.PSObject.Copy()
    $identitySessionState.feature_path = ConvertTo-SpecrewIdentityFeaturePath -ProjectRoot $paths.ProjectRoot -FeaturePath ([string]$sessionState.feature_path)
    Update-SpecrewMarkdownStateFile -Path $paths.IdentityPath -SessionState $identitySessionState -DefaultBody (Get-SpecrewIdentityBody -SessionState $sessionState) -AdditionalFrontmatter $identityAdditionalFrontmatter -PreferredBody $IdentityBody -UsePreferredBody:(-not [string]::IsNullOrWhiteSpace($IdentityBody)) -SchemaVersion 'v1'

    Add-SpecrewBoundarySyncLedgerEntry -ProjectRoot $paths.ProjectRoot -SessionState $sessionState

    try {
        Add-SpecrewLifecycleEvent `
            -ProjectRoot $paths.ProjectRoot `
            -EventType 'boundary-sync' `
            -NowUtc $sessionState.recorded_at `
            -Payload @{
                boundary_type    = $sessionState.boundary_type
                feature_ref      = $sessionState.feature_ref
                iteration_number = $sessionState.iteration_number
                task_id          = $sessionState.task_id
                auth_commit_hash = $sessionState.auth_commit_hash
            }
    }
    catch {
        Write-Warning ("Boundary sync '{0}' could not append lifecycle event JSONL: {1}" -f $BoundaryType, $_.Exception.Message)
    }

    try {
        if ((Get-SessionMode -ProjectRoot $paths.ProjectRoot) -eq 'multi') {
            Split-SpecrewDecisionsByIteration -ProjectRoot $paths.ProjectRoot | Out-Null
        }
    }
    catch {
        Write-Warning ("Boundary sync '{0}' could not split decisions by iteration: {1}" -f $BoundaryType, $_.Exception.Message)
    }

    # FR-029: the Specrew.psd1 FileList-sort is a Specrew-repo-only operation. Downstream projects have
    # no module manifest, so guard on its presence — never emit the "Manifest not found" warning there.
    $manifestPath = Join-Path $paths.ProjectRoot 'Specrew.psd1'
    if (Test-Path -LiteralPath $manifestPath -PathType Leaf) {
        try {
            Sort-SpecrewManifestFileList -ManifestPath $manifestPath | Out-Null
        }
        catch {
            Write-Warning ("Boundary sync '{0}' could not sort Specrew.psd1 FileList: {1}" -f $BoundaryType, $_.Exception.Message)
        }
    }

    try {
        $multiDeveloperSignals = Get-SpecrewMultiDeveloperSignals -ProjectRoot $paths.ProjectRoot
        if ($multiDeveloperSignals.has_multi_developer_signal) {
            Write-Host ("Multi-developer activity detected: {0}" -f $multiDeveloperSignals.summary) -ForegroundColor Yellow
        }
    }
    catch {
        Write-Warning ("Boundary sync '{0}' could not evaluate multi-developer activity signals: {1}" -f $BoundaryType, $_.Exception.Message)
    }

    # Pillar 1 live producer (Proposal 120 / FR-018): record a boundary_event capturing whether a
    # === SPECREW HANDOFF === block accompanied this stop, so Test-HandoffEvidenceGovernance detects
    # missing handoffs in REAL lifecycle runs (not only fixtures). The coordinator passes its emitted
    # handoff block via -HandoffText; a sync without it records an empty event -> missing-handoff WARN.
    try {
        Add-SpecrewHandoffEvidence -ProjectRoot $paths.ProjectRoot -Boundary $BoundaryType -Commit $effectiveAuthCommitHash -HandoffText $HandoffText
    }
    catch {
        Write-Warning ("Boundary sync '{0}' could not record handoff evidence: {1}" -f $BoundaryType, $_.Exception.Message)
    }

    # THE CLOSED-ITERATION INDEX ENTRY IS NOT WRITTEN HERE ANY MORE (202 T031, B4F-146). This sync runs when the
    # crew ASKS for the closeout; an entry written now listed the iteration as closed while the human's decision
    # was pending, and kept it closed had the answer been no. Like the seal (B4F-063, below), the entry is written
    # by the approval's capture, in Add-SpecrewBoundaryAuthorization.
    if ($BoundaryType -eq 'iteration-closeout' -and -not [string]::IsNullOrWhiteSpace($effectiveFeatureRef) -and -not [string]::IsNullOrWhiteSpace($effectiveIterationNumber)) {

        # Proposal 046 (inline-ship per F-040 dogfooding 2026-05-23): auto-render the iteration
        # dashboard snapshot to specs/<feature>/iterations/<NNN>/dashboard.md so the historical
        # velocity / boundary / verdict view exists without the human having to invoke
        # `specrew where --capture-kind iteration-closeout` manually. Calc-v2 closed iteration
        # 001 without ever producing dashboard.md, which is the empirical motivation.
        try {
            $iterationDashboardPath = Join-Path $paths.ProjectRoot ("specs\{0}\iterations\{1}\dashboard.md" -f $effectiveFeatureRef, $effectiveIterationNumber)
            Invoke-SpecrewAutoRenderDashboard -ProjectRoot $paths.ProjectRoot -OutputPath $iterationDashboardPath -CaptureKind 'iteration-closeout' -FeatureRef $effectiveFeatureRef -IterationNumber $effectiveIterationNumber
        }
        catch {
            Write-Warning ("Boundary sync 'iteration-closeout' could not auto-render iteration dashboard: {0}" -f $_.Exception.Message)
        }

        # THE SEAL IS NOT WRITTEN HERE ANY MORE (fix 5, B4F-063). This sync runs at the boundary's ARRIVAL - the
        # crew asking for the closeout verdict - and a seal written now froze `Iteration Status: retro` into
        # the iteration; the human's verdict then established `complete`, the capture's advance wrote it, and
        # the arrival-time seal flagged the verdict's own write as tampering, and a later session's resume
        # tripped it again - both measured on a consumer project. FR-031/T022
        # had already moved the seal after the dashboard render for the same class of reason - the seal must
        # be the LAST write - and the last write of closeout is the verdict's advance, which lives in
        # Add-SpecrewBoundaryAuthorization. The seal is written there, as that capture's last act, and never
        # at arrival. The dashboard render above stays where it is: it precedes the verdict.
    }

    if ($BoundaryType -eq 'feature-closeout') {
        # 202 T032 (B4F-146's class): the session lock and the active-feature pointer are NOT released here any more.
        # This sync asks for the feature closeout; releasing them now told every reader the feature was closed while
        # the decision was pending. Add-SpecrewBoundaryAuthorization releases them when the approval is recorded.

        # Proposal 046 feature-level companion: auto-render specs/<feature>/closeout-dashboard.md
        # so the feature-wide rollup exists at feature-closeout without manual invocation.
        if (-not [string]::IsNullOrWhiteSpace($effectiveFeatureRef)) {
            try {
                $featureDashboardPath = Join-Path $paths.ProjectRoot ("specs\{0}\closeout-dashboard.md" -f $effectiveFeatureRef)
                Invoke-SpecrewAutoRenderDashboard -ProjectRoot $paths.ProjectRoot -OutputPath $featureDashboardPath -CaptureKind 'feature-closeout' -FeatureRef $effectiveFeatureRef -IterationNumber $null
            }
            catch {
                Write-Warning ("Boundary sync 'feature-closeout' could not auto-render closeout dashboard: {0}" -f $_.Exception.Message)
            }
        }
    }

    # FR-066 (amended 2026-08-03): a crossing that could not be recorded MUST NOT be reported as
    # success. Every other step may have succeeded; the boundary record is the point of the call.
    $boundaryRecordStatus = if ($null -ne $pendingVerdictStop -and $pendingVerdictStop.PSObject.Properties.Name -contains 'RecordStatus') {
        [string]$pendingVerdictStop.RecordStatus
    }
    else { 'established' }
    $boundaryRecordFailureReason = if ($null -ne $pendingVerdictStop -and $pendingVerdictStop.PSObject.Properties.Name -contains 'FailureReason') {
        $pendingVerdictStop.FailureReason
    }
    else { $null }

    return [pscustomobject]@{
        success          = ($boundaryRecordStatus -ne 'unrecordable')
        boundary_record_status = $boundaryRecordStatus
        boundary_record_failure_reason = $boundaryRecordFailureReason
        is_first_boundary = if ($null -ne $pendingVerdictStop -and $pendingVerdictStop.PSObject.Properties.Name -contains 'IsFirstBoundary') { [bool]$pendingVerdictStop.IsFirstBoundary } else { $false }
        boundary_type    = $sessionState.boundary_type
        feature_ref      = $sessionState.feature_ref
        iteration_number = $sessionState.iteration_number
        task_id          = $sessionState.task_id
        recorded_at      = $sessionState.recorded_at
        prompt_path      = $paths.PromptPath
        context_path     = $paths.ContextPath
        identity_path    = $paths.IdentityPath
        decisions_path   = $paths.DecisionsPath
        auth_commit_hash = $sessionState.auth_commit_hash
        pending_verdict_stop_path = if ($null -ne $pendingVerdictStop) { $pendingVerdictStop.Path } else { $null }
        pending_verdict_has_pending = if ($null -ne $pendingVerdictStop) { [bool]$pendingVerdictStop.HasPendingVerdict } else { $false }
        pending_verdict_boundary = if ($null -ne $pendingVerdictStop) { $pendingVerdictStop.Boundary } else { $null }
        pending_verdict_approval_phrase = if ($null -ne $pendingVerdictStop) { $pendingVerdictStop.ApprovalPhrase } else { $null }
        pending_verdict_marker = if ($null -ne $pendingVerdictStop) { $pendingVerdictStop.Marker } else { $null }
        pending_verdict_crossing_id = if ($null -ne $pendingVerdictStop) { $pendingVerdictStop.CrossingId } else { $null }
        pending_verdict_boundary_commit_hash = if ($null -ne $pendingVerdictStop) { $pendingVerdictStop.BoundaryCommitHash } else { $null }
        pending_verdict_artifact_state_kind = if ($null -ne $pendingVerdictStop) { $pendingVerdictStop.ArtifactStateKind } else { $null }
        pending_verdict_artifact_state_id = if ($null -ne $pendingVerdictStop) { $pendingVerdictStop.ArtifactStateId } else { $null }
    }
}
