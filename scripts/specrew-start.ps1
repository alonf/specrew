[CmdletBinding()]
param(
    [Parameter(Mandatory = $false, Position = 0)]
    [string]$FeatureRequest,

    [Parameter(Mandatory = $false)]
    [string]$ProjectPath = '.',

    [Parameter(Mandatory = $false)]
    [string]$ResumeFeature,

    [Parameter(Mandatory = $false)]
    [string]$Agent = 'Squad',

    [Parameter(Mandatory = $false)]
    [string]$HostKind = '',

    [Parameter(Mandatory = $false)]
    [string]$PostRestartDirective = '',

    [switch]$NoLaunch,
    [switch]$NewWindow,
    [switch]$SameWindow,
    [switch]$AllowAll,
    [switch]$PromptApprovals,
    [switch]$Autonomous,
    [switch]$BypassBoundaryEnforcement,
    [string]$Reason,
    [switch]$Recover,
    [string]$RecoveryChoice,
    [switch]$SkipUpdateCheck,
    [switch]$Help,

    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$CliArgs
)

$sharedGovernancePath = Join-Path (Split-Path -Parent $PSScriptRoot) 'extensions\specrew-speckit\scripts\shared-governance.ps1'
if (-not (Test-Path -LiteralPath $sharedGovernancePath -PathType Leaf)) {
    throw "Missing shared governance helper '$sharedGovernancePath'."
}
. $sharedGovernancePath

$copilotInstructionsClassifierPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'extensions\specrew-speckit\scripts\Test-CopilotInstructionsChangeType.ps1'
if (-not (Test-Path -LiteralPath $copilotInstructionsClassifierPath -PathType Leaf)) {
    throw "Missing copilot-instructions classifier helper '$copilotInstructionsClassifierPath'."
}
. $copilotInstructionsClassifierPath

$boundaryStateHelperPath = Join-Path $PSScriptRoot 'internal\sync-boundary-state.ps1'
if (-not (Test-Path -LiteralPath $boundaryStateHelperPath -PathType Leaf)) {
    throw "Missing boundary-state helper '$boundaryStateHelperPath'."
}
. $boundaryStateHelperPath

$instructionFileMergeHelperPath = Join-Path $PSScriptRoot 'internal\instruction-file-merge.ps1'
if (-not (Test-Path -LiteralPath $instructionFileMergeHelperPath -PathType Leaf)) {
    throw "Missing instruction-file merge helper '$instructionFileMergeHelperPath'."
}
. $instructionFileMergeHelperPath

$sessionRecoveryHelperPath = Join-Path $PSScriptRoot 'internal\session-recovery.ps1'
if (-not (Test-Path -LiteralPath $sessionRecoveryHelperPath -PathType Leaf)) {
    throw "Missing session-recovery helper '$sessionRecoveryHelperPath'."
}
. $sessionRecoveryHelperPath

$taskProgressHelperPath = Join-Path $PSScriptRoot 'internal\task-progress.ps1'
if (-not (Test-Path -LiteralPath $taskProgressHelperPath -PathType Leaf)) {
    throw "Missing task-progress helper '$taskProgressHelperPath'."
}
. $taskProgressHelperPath

$worktreeHelperPath = Join-Path $PSScriptRoot 'internal\worktree-awareness.ps1'
if (-not (Test-Path -LiteralPath $worktreeHelperPath -PathType Leaf)) {
    throw "Missing worktree-awareness helper '$worktreeHelperPath'."
}
. $worktreeHelperPath

$coordinatorResumeHelperPath = Join-Path $PSScriptRoot 'internal\coordinator-resume.ps1'
if (-not (Test-Path -LiteralPath $coordinatorResumeHelperPath -PathType Leaf)) {
    throw "Missing coordinator-resume helper '$coordinatorResumeHelperPath'."
}
. $coordinatorResumeHelperPath

$versionCheckHelperPath = Join-Path $PSScriptRoot 'internal\version-check.ps1'
if (-not (Test-Path -LiteralPath $versionCheckHelperPath -PathType Leaf)) {
    throw "Missing version-check helper '$versionCheckHelperPath'."
}
. $versionCheckHelperPath

$detectHostsHelperPath = Join-Path $PSScriptRoot 'internal\detect-hosts.ps1'
if (-not (Test-Path -LiteralPath $detectHostsHelperPath -PathType Leaf)) {
    throw "Missing detect-hosts helper '$detectHostsHelperPath'."
}
. $detectHostsHelperPath

$skillCatalogStateHelperPath = Join-Path $PSScriptRoot 'internal\skill-catalog-state.ps1'
if (-not (Test-Path -LiteralPath $skillCatalogStateHelperPath -PathType Leaf)) {
    throw "Missing skill-catalog state helper '$skillCatalogStateHelperPath'."
}
. $skillCatalogStateHelperPath

$hostFlagTranslationHelperPath = Join-Path $PSScriptRoot 'internal\host-flag-translation.ps1'
if (-not (Test-Path -LiteralPath $hostFlagTranslationHelperPath -PathType Leaf)) {
    throw "Missing host-flag-translation helper '$hostFlagTranslationHelperPath'."
}
. $hostFlagTranslationHelperPath

$coordinatorPromptSurgeryHelperPath = Join-Path $PSScriptRoot 'internal\coordinator-prompt-surgery.ps1'
if (-not (Test-Path -LiteralPath $coordinatorPromptSurgeryHelperPath -PathType Leaf)) {
    throw "Missing coordinator-prompt-surgery helper '$coordinatorPromptSurgeryHelperPath'."
}
. $coordinatorPromptSurgeryHelperPath

# F-174 iter-006 (T035): the launch-contract generator (Get-StartPrompt + prompt-block helpers)
# was extracted to a shared lib so the SessionStart bootstrap provider can reuse the SAME
# generator (FR-023, no drift). specrew start dot-sources it here; the inline definitions below
# were removed in favor of these (one source of truth).
$launchContractHelperPath = Join-Path $PSScriptRoot 'internal\launch-contract.ps1'
if (-not (Test-Path -LiteralPath $launchContractHelperPath -PathType Leaf)) {
    throw "Missing launch-contract helper '$launchContractHelperPath'."
}
. $launchContractHelperPath

$userProfileHelperPath = Join-Path $PSScriptRoot 'internal\user-profile.ps1'
if (-not (Test-Path -LiteralPath $userProfileHelperPath -PathType Leaf)) {
    throw "Missing user-profile helper '$userProfileHelperPath'."
}
. $userProfileHelperPath

$sessionManagementHelperPath = Join-Path $PSScriptRoot 'internal\session-management.ps1'
if (-not (Test-Path -LiteralPath $sessionManagementHelperPath -PathType Leaf)) {
    throw "Missing session-management helper '$sessionManagementHelperPath'."
}
. $sessionManagementHelperPath

$featureClaimsHelperPath = Join-Path $PSScriptRoot 'internal\feature-claims.ps1'
if (-not (Test-Path -LiteralPath $featureClaimsHelperPath -PathType Leaf)) {
    throw "Missing feature-claims helper '$featureClaimsHelperPath'."
}
. $featureClaimsHelperPath

$autoDetectionHelperPath = Join-Path $PSScriptRoot 'auto-detection.ps1'
if (-not (Test-Path -LiteralPath $autoDetectionHelperPath -PathType Leaf)) {
    throw "Missing auto-detection helper '$autoDetectionHelperPath'."
}
. $autoDetectionHelperPath

function Convert-UnixStyleArguments {
    param(
        [string]$FeatureRequest,
        [string]$ProjectPath,
        [string]$ResumeFeature,
        [string]$Agent,
        [string]$HostKind,
        [string]$PostRestartDirective,
        [bool]$NoLaunch,
        [bool]$NewWindow,
        [bool]$SameWindow,
        [bool]$AllowAll,
        [bool]$PromptApprovals,
        [bool]$BypassBoundaryEnforcement,
        [AllowNull()][string]$Reason,
        [bool]$Recover,
        [AllowNull()][string]$RecoveryChoice,
        [bool]$SkipUpdateCheck,
        [bool]$Help,
        [string[]]$CliArgs
    )

    $result = [ordered]@{
        FeatureRequest = $FeatureRequest
        ProjectPath    = $ProjectPath
        ResumeFeature  = $ResumeFeature
        Agent          = $Agent
        HostKind       = $HostKind
        PostRestartDirective = $PostRestartDirective
        NoLaunch       = $NoLaunch
        NewWindow      = $false
        SameWindow     = $false
        AllowAll       = $AllowAll
        PromptApprovals = $PromptApprovals
        Autonomous     = $Autonomous
        BypassBoundaryEnforcement = $BypassBoundaryEnforcement
        Reason         = $Reason
        Recover        = $Recover
        RecoveryChoice = $RecoveryChoice
        SkipUpdateCheck = $SkipUpdateCheck
        Help           = $Help
    }

    if (-not $CliArgs -or $CliArgs.Count -eq 0) {
        return [pscustomobject]$result
    }

    $i = 0
    while ($i -lt $CliArgs.Count) {
        $arg = $CliArgs[$i]
        switch ($arg) {
            '--project-path' {
                $i++
                if ($i -lt $CliArgs.Count) { $result.ProjectPath = $CliArgs[$i] }
            }
            '--feature-request' {
                $i++
                if ($i -lt $CliArgs.Count) { $result.FeatureRequest = $CliArgs[$i] }
            }
            '--resume-feature' {
                $i++
                if ($i -lt $CliArgs.Count) { $result.ResumeFeature = $CliArgs[$i] }
            }
            '--agent' {
                $i++
                if ($i -lt $CliArgs.Count) { $result.Agent = $CliArgs[$i] }
            }
            '--host' {
                $i++
                if ($i -lt $CliArgs.Count) { $result.HostKind = $CliArgs[$i] }
            }
            '--post-restart-directive' {
                $i++
                if ($i -lt $CliArgs.Count) { $result.PostRestartDirective = $CliArgs[$i] }
            }
            '--no-launch' {
                $result.NoLaunch = $true
            }
            '--new-window' {
                $result.NewWindow = $true
            }
            '--same-window' {
                $result.SameWindow = $true
            }
            '--allow-all' {
                $result.AllowAll = $true
            }
            '--prompt-approvals' {
                $result.PromptApprovals = $true
            }
            '--autonomous' {
                $result.Autonomous = $true
            }
            '--bypass-boundary-enforcement' {
                $result.BypassBoundaryEnforcement = $true
            }
            '--reason' {
                $i++
                if ($i -lt $CliArgs.Count) { $result.Reason = $CliArgs[$i] }
            }
            '--recover' {
                $result.Recover = $true
            }
            '--recovery-choice' {
                $i++
                if ($i -lt $CliArgs.Count) { $result.RecoveryChoice = $CliArgs[$i].ToUpperInvariant() }
            }
            '--skip-update-check' {
                $result.SkipUpdateCheck = $true
            }
            '--help' {
                $result.Help = $true
            }
            default {
                if (-not $result.FeatureRequest) {
                    $result.FeatureRequest = $arg
                }
                else {
                    $result.FeatureRequest = '{0} {1}' -f $result.FeatureRequest, $arg
                }
            }
        }

        $i++
    }

    return [pscustomobject]$result
}

$parsedArgs = Convert-UnixStyleArguments `
    -FeatureRequest $FeatureRequest `
    -ProjectPath $ProjectPath `
    -ResumeFeature $ResumeFeature `
    -Agent $Agent `
    -HostKind $HostKind `
    -PostRestartDirective $PostRestartDirective `
    -NoLaunch $NoLaunch.IsPresent `
    -NewWindow $NewWindow.IsPresent `
    -SameWindow $SameWindow.IsPresent `
    -AllowAll $AllowAll.IsPresent `
    -PromptApprovals $PromptApprovals.IsPresent `
    -BypassBoundaryEnforcement $BypassBoundaryEnforcement.IsPresent `
    -Reason $Reason `
    -Recover $Recover.IsPresent `
    -RecoveryChoice $RecoveryChoice `
    -SkipUpdateCheck $SkipUpdateCheck.IsPresent `
    -Help $Help.IsPresent `
    -CliArgs $CliArgs

$FeatureRequest = $parsedArgs.FeatureRequest
$ProjectPath = $parsedArgs.ProjectPath
$ResumeFeature = $parsedArgs.ResumeFeature
$Agent = $parsedArgs.Agent
$HostKind = $parsedArgs.HostKind
$PostRestartDirective = $parsedArgs.PostRestartDirective
$NoLaunch = [bool]$parsedArgs.NoLaunch
$NewWindow = [bool]$parsedArgs.NewWindow
$SameWindow = [bool]$parsedArgs.SameWindow
$AllowAll = [bool]$parsedArgs.AllowAll
$PromptApprovals = [bool]$parsedArgs.PromptApprovals
$Autonomous = [bool]$parsedArgs.Autonomous
$BypassBoundaryEnforcement = [bool]$parsedArgs.BypassBoundaryEnforcement
$Reason = [string]$parsedArgs.Reason
$Recover = [bool]$parsedArgs.Recover
$RecoveryChoice = [string]$parsedArgs.RecoveryChoice
$SkipUpdateCheck = [bool]$parsedArgs.SkipUpdateCheck
$Help = [bool]$parsedArgs.Help

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Show-Usage {
    @'
specrew start - Start or resume the Crew-driven Spec Kit lifecycle

Usage:
  specrew start
  specrew start "Build a reporting dashboard"
  specrew start --feature-request "Add SSO login"
  specrew start --resume-feature auto
  specrew start --host claude "Build a TODO app"
  specrew start --host codex --resume-feature auto

Options:
  -ProjectPath | --project-path <path>     Target project directory (defaults to current directory)
  -ResumeFeature | --resume-feature <path|auto>
                                           Resume an existing feature directory, or use "auto"
  -Agent | --agent <name>                  Crew runtime agent label (default: Squad — required by Copilot host's --agent flag; non-Squad hosts ignore this since they don't have a host-side --agent surface)
  -HostKind | --host <copilot|claude|codex|cursor|antigravity>
                                           Select the agent host runtime (default: copilot). 'auto' remains
                                           reserved and is rejected with Proposal 104 deferred guidance.
  -NoLaunch | --no-launch                  Generate handoff prompt/context but do not launch the host CLI
  -NewWindow | --new-window                Launch the host CLI in a new PowerShell window instead of the current terminal
  -SameWindow | --same-window              Compatibility alias for the default current-terminal launch mode
  -AllowAll | --allow-all                  Launch the host with its tool-approval-bypass flag (Copilot --allow-all, Claude --dangerously-skip-permissions, Cursor --force, Codex --dangerously-bypass-approvals-and-sandbox, Antigravity --dangerously-skip-permissions). Default for tool calls; does not bypass lifecycle boundary approval.
  -PromptApprovals | --prompt-approvals    Keep the host's interactive tool-approval prompts enabled (disables --allow-all translation)
  -Autonomous | --autonomous               Specrew-side flag (independent of any host autopilot): the Crew advances through lifecycle gates without stopping for explicit approval. Use for unattended runs such as overnight execution; default is gate-respecting mode where the Crew stops at every approval boundary.
  --bypass-boundary-enforcement            Suspend boundary enforcement for this session only; requires --reason
  --reason "<text>"                        Required justification for --bypass-boundary-enforcement
  -Recover | --recover                     Bypass stale-state blocking and enter recovery mode directly
  -SkipUpdateCheck | --skip-update-check   Skip the PSGallery latest-version check for this run
  -Help | --help                           Show this help message

 Notes:
    - Running specrew start with no arguments launches Squad in intake/resume mode.
    - Squad should continue any in-progress feature when possible, or gather the missing feature/fix details from the human developer.
    - A quoted feature request is optional shorthand for a new feature, not a full spec document.
     - Specrew launches the selected host CLI (--host copilot|claude|codex, default copilot) from the target project directory, reuses the current terminal by default, and only uses --new-window when you explicitly ask for a detached shell.
     - Specrew auto-loads the bootstrap so the host reads the Crew handoff at `.specrew/last-start-prompt.md` and `.specrew/start-context.json` before doing anything else.
     - The default behavior is gate-respecting: the Crew stops at every lifecycle approval boundary (specify, clarify, plan, tasks, before-implement, review-signoff, retro, iteration-closeout, feature-closeout) and waits for explicit human verdict. Pass --autonomous to advance through gates without stopping (unattended runs).
     - --allow-all (default) and --autonomous are independent: --allow-all controls tool-call approval only (translated per host) and does not bypass lifecycle boundary approval; --autonomous controls whether the Crew advances through lifecycle gates without input. Intake stage stays interactive regardless of --autonomous so initial scope is never auto-resolved.
     - The selected host may still ask you to trust the project directory on first launch.
     - If the selected host CLI is unavailable, Specrew still writes a handoff prompt and context file.
'@ | Write-Host
}

function Write-Success {
    param([string]$Message)
    Write-Host $Message -ForegroundColor Green
}

function Write-Error-Message {
    param([string]$Message)
    Write-Host "ERROR: $Message" -ForegroundColor Red
}

function Write-Info {
    param([string]$Message)
    Write-Host $Message -ForegroundColor Cyan
}

function Read-SpecrewYesNo {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Prompt,

        [bool]$Default = $false
    )

    if ([Console]::IsInputRedirected) {
        $redirectedResponse = [Console]::In.ReadLine()
        if ([string]::IsNullOrWhiteSpace($redirectedResponse)) {
            return $Default
        }

        return ($redirectedResponse.Trim().ToLowerInvariant() -in @('y', 'yes'))
    }

    while ($true) {
        $response = Read-Host $Prompt
        if ([string]::IsNullOrWhiteSpace($response)) {
            return $Default
        }

        switch ($response.Trim().ToLowerInvariant()) {
            { $_ -in @('y', 'yes') } { return $true }
            { $_ -in @('n', 'no') } { return $false }
            default { Write-Info "Enter y/yes or n/no." }
        }
    }
}

function Invoke-SpecrewStartMultiSessionGuard {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [AllowNull()]
        [string]$ResolvedFeaturePath
    )

    if ([string]::IsNullOrWhiteSpace($ResolvedFeaturePath)) {
        return
    }

    $featureId = Split-Path -Leaf $ResolvedFeaturePath
    if ([string]::IsNullOrWhiteSpace($featureId)) {
        return
    }

    $fingerprint = Get-MachineFingerprint
    $identity = Get-SpecrewCoarseIdentity

    $cleared = Clear-StaleSessionLocks -ProjectRoot $ProjectRoot -ThresholdHours 24
    if ($cleared -gt 0) {
        Write-Info ("Cleared {0} stale active session lock(s)." -f $cleared)
    }

    $sessionCollision = Test-SessionCollision -ProjectRoot $ProjectRoot -FeatureId $featureId -Fingerprint $fingerprint
    if ($null -ne $sessionCollision) {
        $holder = ('{0}@{1}' -f $sessionCollision['user'], $sessionCollision['machine_fingerprint'])
        Write-Info ("WARN: Another active session detected for feature {0} (started by {1} at {2})." -f $featureId, $holder, $sessionCollision['session_start_time'])
    }

    $claimConflict = Test-FeatureClaimConflict -ProjectRoot $ProjectRoot -FeatureId $featureId -ClaimedBy $identity
    if ($null -ne $claimConflict) {
        Write-Info ("WARN: Feature {0} is already claimed by {1} on branch {2} (last refresh {3})." -f $featureId, $claimConflict['claimed_by'], $claimConflict['branch_name'], $claimConflict['last_refresh_time'])
        $continue = Read-SpecrewYesNo -Prompt 'Continue anyway? [y/N]' -Default $false
        if (-not $continue) {
            Write-Info 'Start declined; no active session lock was recorded.'
            exit 2
        }
    }

    Register-SessionLock -ProjectRoot $ProjectRoot -FeatureId $featureId -User ([System.Environment]::UserName) -Fingerprint $fingerprint

    $recommendation = Get-SpecrewMultiDeveloperRecommendation -ProjectRoot $ProjectRoot
    if (-not [string]::IsNullOrWhiteSpace($recommendation)) {
        Write-Info $recommendation
    }
}


function Get-InstalledSpecrewVersion {
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    $module = @(Get-Module -Name Specrew -ListAvailable | Sort-Object Version -Descending | Select-Object -First 1)
    if ($module.Count -gt 0 -and $module[0].Version) {
        return $module[0].Version.ToString()
    }

    $manifestCandidates = @(
        (Join-Path (Split-Path -Parent $PSScriptRoot) 'Specrew.psd1'),
        (Join-Path $ProjectRoot 'Specrew.psd1')
    ) | Select-Object -Unique

    foreach ($manifestPath in $manifestCandidates) {
        if (Test-Path -LiteralPath $manifestPath -PathType Leaf) {
            try {
                $manifest = Import-PowerShellDataFile -LiteralPath $manifestPath
                if ($manifest.ContainsKey('ModuleVersion')) {
                    return [string]$manifest.ModuleVersion
                }
            }
            catch {
            }
        }
    }

    return $null
}

function Get-ManifestSpecrewVersionText {
    param([Parameter(Mandatory = $true)][System.Collections.IDictionary]$Manifest)

    if (-not $Manifest.ContainsKey('ModuleVersion') -or [string]::IsNullOrWhiteSpace([string]$Manifest.ModuleVersion)) {
        return $null
    }

    $version = [string]$Manifest.ModuleVersion
    $prerelease = ''
    if ($Manifest.ContainsKey('PrivateData') -and
        $null -ne $Manifest.PrivateData -and
        $Manifest.PrivateData.ContainsKey('PSData') -and
        $null -ne $Manifest.PrivateData.PSData -and
        $Manifest.PrivateData.PSData.ContainsKey('Prerelease') -and
        $null -ne $Manifest.PrivateData.PSData.Prerelease) {
        $prerelease = [string]$Manifest.PrivateData.PSData.Prerelease
    }

    if ([string]::IsNullOrWhiteSpace($prerelease)) {
        return $version
    }

    return ('{0}-{1}' -f $version, $prerelease.Trim())
}

function Get-InstalledSpecrewRuntimeVersion {
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    $manifestCandidates = @(
        (Join-Path (Split-Path -Parent $PSScriptRoot) 'Specrew.psd1'),
        (Join-Path $ProjectRoot 'Specrew.psd1')
    ) | Select-Object -Unique

    foreach ($manifestPath in $manifestCandidates) {
        if (Test-Path -LiteralPath $manifestPath -PathType Leaf) {
            try {
                $manifest = Import-PowerShellDataFile -LiteralPath $manifestPath
                $versionText = Get-ManifestSpecrewVersionText -Manifest $manifest
                if (-not [string]::IsNullOrWhiteSpace($versionText)) {
                    return $versionText
                }
            }
            catch {
            }
        }
    }

    $module = @(Get-Module -Name Specrew -ListAvailable -ErrorAction SilentlyContinue | Sort-Object Version -Descending | Select-Object -First 1)
    if ($module.Count -gt 0) {
        $moduleVersion = if ($module[0].Version) { $module[0].Version.ToString() } else { '' }
        $modulePrerelease = ''
        if ($module[0].PrivateData -and $module[0].PrivateData.PSData -and $module[0].PrivateData.PSData.Prerelease) {
            $modulePrerelease = [string]$module[0].PrivateData.PSData.Prerelease
        }

        if (-not [string]::IsNullOrWhiteSpace($moduleVersion)) {
            if (-not [string]::IsNullOrWhiteSpace($modulePrerelease)) {
                return ('{0}-{1}' -f $moduleVersion, $modulePrerelease.Trim())
            }

            return $moduleVersion
        }
    }

    return $null
}

function Get-SpecrewRuntimeClassForStatus {
    param([AllowNull()][string]$CrewRuntimeStatus)

    if ([string]$CrewRuntimeStatus -eq 'squad-runtime') {
        return 'Squad'
    }

    return 'non-Squad'
}

function Get-SpecrewVersionMismatchWarning {
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    $projectVersion = Get-SpecrewConfigValue -ProjectRoot $ProjectRoot -Key 'specrew_version'
    $installedVersion = Get-InstalledSpecrewVersion -ProjectRoot $ProjectRoot
    if ([string]::IsNullOrWhiteSpace($projectVersion) -or [string]::IsNullOrWhiteSpace($installedVersion)) {
        return $null
    }

    if ($projectVersion -eq $installedVersion) {
        return $null
    }

    return "Module version mismatch detected: installed $installedVersion, project expects $projectVersion. To update: specrew update"
}


function Get-UnresolvedTemplateRefreshArtifacts {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ResolvedProjectPath
    )

    $artifactRoot = Join-Path $ResolvedProjectPath '.specrew\template-conflicts'
    if (-not (Test-Path -LiteralPath $artifactRoot -PathType Container)) {
        return @()
    }

    return @(
        Get-ChildItem -LiteralPath $artifactRoot -File -Recurse -ErrorAction SilentlyContinue |
            Where-Object { $_.Extension -in @('.conflict', '.deletion') } |
            Sort-Object FullName |
            ForEach-Object {
                [pscustomobject]@{
                    Path         = $_.FullName
                    RelativePath = Get-DisplayPathFromProjectRoot -ResolvedProjectPath $ResolvedProjectPath -Path $_.FullName
                    Kind         = $_.Extension.TrimStart('.')
                }
            }
    )
}

function Test-BootstrapSurface {
    param(
        [string]$Root,
        [string]$RelativePath
    )

    return Test-Path -LiteralPath (Join-Path $Root $RelativePath)
}

function Resolve-SpecrewStartAutoFeaturePath {
    # Co-review round 4 (202, FR-018 / SC-006): a plain `specrew start` (no feature named) resumes the feature the shared
    # resolver names - the one status and the first-prompt orientation name. It used to read .specify/feature.json
    # directly, without the pointer's branch, so after a branch switch the resume could describe the old feature while
    # status and orientation named the new one. No feature, or two competing ones, resolves to none here.
    param([Parameter(Mandatory)][string]$Root)
    try {
        $active = Resolve-SpecrewActiveFeature -ProjectRoot $Root
        $ref = [string]$active.feature_ref
        if ([string]::IsNullOrWhiteSpace($ref) -or [string]$active.resolved_by -in @('none', 'ambiguous')) { return $null }
        $path = Join-Path $Root (Join-Path 'specs' $ref)
        if (Test-Path -LiteralPath $path -PathType Container) { return $path }
    }
    catch { $null = $_ }
    return $null
}

function Resolve-FeatureDirectory {
    param(
        [string]$Root,
        [string]$ResumeFeature
    )

    # F-206 T023 (FR-001, bug list item 23): start resumes only a feature inside the project it was given. A rooted
    # path to another checkout was accepted, and start then wrote into that checkout.
    $assertInsideProject = {
        param([string]$Candidate)
        if (-not (Test-SpecrewPathInsideProject -ProjectRoot $Root -Path $Candidate)) {
            throw ("specrew start could not continue: the feature folder '{0}' is outside the project '{1}', and start resumes only a feature inside the project it was given. Nothing was written. Run it again with a feature folder inside the project, for example: specrew start --resume-feature specs/<feature>" -f $Candidate, $Root)
        }
        return $Candidate
    }

    if ($ResumeFeature) {
        if ($ResumeFeature -eq 'auto') {
            $featureJsonPath = Join-Path $Root '.specify\feature.json'
            if (-not (Test-Path -LiteralPath $featureJsonPath)) {
                throw "Cannot resolve --resume-feature auto because '.specify\feature.json' is missing."
            }

            # F-023: Use -AsHashtable for StrictMode compatibility; hashtable indexer tolerates missing fields
            $featureJson = Get-Content -LiteralPath $featureJsonPath -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 12

            # F-023: Legacy schema handling - missing 'schema' field implies v0
            $schema = Get-SpecrewStateSchemaVersion -State $featureJson -Path $featureJsonPath
            # v0 behavior: feature_directory field is required
            # v1+ behavior: same as v0 for this field (no behavioral divergence yet)

            if (-not $featureJson['feature_directory']) {
                throw "Cannot resolve --resume-feature auto because '.specify\feature.json' does not contain feature_directory."
            }

            $candidate = [string]$featureJson['feature_directory']
            # Another OS's absolute path or a drive-relative one is refused as it is written, before GetFullPath could
            # read it as a folder under the current directory.
            if ((Get-SpecrewPathRootKind -Path $candidate) -eq 'relative') {
                $candidate = Join-Path $Root $candidate
            }
            else {
                $null = & $assertInsideProject $candidate
            }

            return (& $assertInsideProject ([System.IO.Path]::GetFullPath($candidate)))
        }

        $candidatePath = $ResumeFeature
        if ((Get-SpecrewPathRootKind -Path $candidatePath) -eq 'relative') {
            $candidatePath = Join-Path $Root $candidatePath
        }
        else {
            $null = & $assertInsideProject $candidatePath
        }

        return (& $assertInsideProject ([System.IO.Path]::GetFullPath($candidatePath)))
    }

    $featureJsonPath = Join-Path $Root '.specify\feature.json'
    if (Test-Path -LiteralPath $featureJsonPath) {
        try {
            # F-023: Use -AsHashtable for StrictMode compatibility; hashtable indexer tolerates missing fields
            $featureJson = Get-Content -LiteralPath $featureJsonPath -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 12

            # F-023: Legacy schema handling - missing 'schema' field implies v0
            $schema = Get-SpecrewStateSchemaVersion -State $featureJson -Path $featureJsonPath
            # v0 behavior: feature_directory field is optional
            # v1+ behavior: same as v0 for this field (no behavioral divergence yet)

            if ($featureJson['feature_directory']) {
                $candidate = [string]$featureJson['feature_directory']
                if (-not [System.IO.Path]::IsPathRooted($candidate)) {
                    $candidate = Join-Path $Root $candidate
                }

                return [System.IO.Path]::GetFullPath($candidate)
            }
        }
        catch {
            throw "Failed to parse '.specify\feature.json': $($_.Exception.Message)"
        }
    }

    return $null
}

function Get-MarkdownContent {
    param([string]$Path)

    return @(Get-Content -LiteralPath $Path -Encoding UTF8)
}

function Get-MarkdownSectionTable {
    param(
        [string[]]$Lines,
        [string]$Heading
    )

    $headingPattern = '^##\s+' + [regex]::Escape($Heading) + '\b'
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
        if ($currentLine -match '^##\s+') {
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

function ConvertFrom-YamlBoolean {
    param([AllowNull()][string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return $false
    }

    return $Value.Trim().ToLowerInvariant() -in @('true', 'yes', 'on')
}

function Get-TeamRoster {
    param([string]$Root)

    $teamPath = Join-Path $Root '.squad\team.md'
    if (-not (Test-Path -LiteralPath $teamPath -PathType Leaf)) {
        return [pscustomobject]@{
            team_path              = $teamPath
            mode                   = 'missing'
            team_status_configured = $false
            baseline_roles         = @()
            supplemental_members   = @()
        }
    }

    $teamContent = Get-Content -LiteralPath $teamPath -Raw -Encoding UTF8
    $teamLines = Get-MarkdownContent -Path $teamPath
    $baselineRoles = @(
        Get-MarkdownSectionTable -Lines $teamLines -Heading 'Specrew Baseline Roles' |
            ForEach-Object {
                [pscustomobject]@{
                    role    = [string]$_.Role
                    charter = [string]$_.Charter
                    status  = [string]$_.Status
                    type    = 'baseline'
                }
            }
    )
    $supplementalMembers = @(
        Get-MarkdownSectionTable -Lines $teamLines -Heading 'Domain-Specific Members' |
            ForEach-Object {
                [pscustomobject]@{
                    role    = [string]$_.Role
                    charter = [string]$_.Charter
                    status  = [string]$_.Status
                    type    = 'supplemental'
                }
            }
    )

    return [pscustomobject]@{
        team_path              = $teamPath
        mode                   = if ($baselineRoles.Count -gt 0) { 'specrew-managed' } else { 'generic-squad' }
        team_status_configured = ($teamContent -match '\*\*Team Status\*\*:\s*configured')
        baseline_roles         = @($baselineRoles)
        supplemental_members   = @($supplementalMembers)
    }
}

function Get-IterationAgentConfig {
    param([string]$Root)

    $configPath = Join-Path $Root '.specrew\iteration-config.yml'
    $agents = [ordered]@{
        copilot = [pscustomobject]@{
            name        = 'copilot'
            enabled     = $true
            access_path = 'copilot_default'
            availability = 'available'
        }
        claude = [pscustomobject]@{
            name        = 'claude'
            enabled     = $false
            access_path = 'copilot_agent_hq'
            availability = 'unavailable'
        }
        codex = [pscustomobject]@{
            name        = 'codex'
            enabled     = $false
            access_path = 'copilot_agent_hq'
            availability = 'unavailable'
        }
    }

    if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
        return $agents
    }

    $lines = Get-MarkdownContent -Path $configPath
    $inManagedAgentsBlock = $false
    $currentAgent = $null
    foreach ($line in $lines) {
        if ($line -match '^# >>> specrew-managed agents >>>') {
            $inManagedAgentsBlock = $true
            continue
        }

        if (-not $inManagedAgentsBlock) {
            continue
        }

        if ($line -match '^# <<< specrew-managed agents <<<') {
            break
        }

        if ($line -match '^\s{2}([a-z0-9_-]+):\s*$') {
            $currentAgent = $Matches[1]
            continue
        }

        if (-not $currentAgent -or -not $agents.Contains($currentAgent)) {
            continue
        }

        if ($line -match '^\s{4}enabled:\s*("?)([^"#]+)\1\s*$') {
            $agents[$currentAgent].enabled = ConvertFrom-YamlBoolean -Value $Matches[2]
            continue
        }

        if ($line -match '^\s{4}access_path:\s*("?)([^"#]+)\1\s*$') {
            $agents[$currentAgent].access_path = $Matches[2].Trim()
            continue
        }

        if ($line -match '^\s{4}availability:\s*("?)([^"#]+)\1\s*$') {
            $agents[$currentAgent].availability = $Matches[2].Trim()
        }
    }

    return $agents
}

function Get-RoleAssignments {
    param([string]$Root)

    $roleAssignmentsPath = Join-Path $Root '.specrew\role-assignments.yml'
    if (-not (Test-Path -LiteralPath $roleAssignmentsPath -PathType Leaf)) {
        return @()
    }

    $lines = Get-MarkdownContent -Path $roleAssignmentsPath
    $roles = New-Object System.Collections.Generic.List[object]
    $currentRole = $null

    foreach ($line in $lines) {
        if ($line -match '^\s*-\s*name:\s*"([^"]+)"') {
            if ($null -ne $currentRole) {
                $roles.Add([pscustomobject]$currentRole)
            }

            $currentRole = [ordered]@{
                name            = $Matches[1]
                type            = $null
                assigned_to     = $null
                preferred_agent = 'copilot'
            }
            continue
        }

        if ($null -eq $currentRole) {
            continue
        }

        if ($line -match '^\s{4}type:\s*"([^"]+)"') {
            $currentRole.type = $Matches[1]
            continue
        }

        if ($line -match '^\s{4}assigned_to:\s*"([^"]*)"') {
            $currentRole.assigned_to = $Matches[1]
            continue
        }

        if ($line -match '^\s{4}preferred_agent:\s*"([^"]+)"') {
            $currentRole.preferred_agent = $Matches[1].Trim().ToLowerInvariant()
        }
    }

    if ($null -ne $currentRole) {
        $roles.Add([pscustomobject]$currentRole)
    }

    return $roles.ToArray()
}

function Get-PreferredEnabledAgent {
    param(
        [string[]]$EnabledAgents,
        [string[]]$Priority,
        [string]$Exclude
    )

    foreach ($candidate in $Priority) {
        if (($EnabledAgents -contains $candidate) -and ($candidate -ne $Exclude)) {
            return $candidate
        }
    }

    return $null
}

function Resolve-RoleAgentPlan {
    param(
        [string]$RoleName,
        [string]$PreferredAgent,
        [System.Collections.IDictionary]$AgentLookup,
        [string[]]$EnabledAgents,
        [string]$ImplementerAgent,
        [string]$SelectedHost,
        [switch]$RequireIndependentOversight
    )

    $requestedAgent = if ([string]::IsNullOrWhiteSpace($PreferredAgent)) { 'copilot' } else { $PreferredAgent.Trim().ToLowerInvariant() }
    $resolvedHost = if ([string]::IsNullOrWhiteSpace($SelectedHost)) { 'copilot' } else { $SelectedHost.Trim().ToLowerInvariant() }
    $fallbackReasons = New-Object System.Collections.Generic.List[string]
    $effectiveAgent = $null

    if ($EnabledAgents -contains $requestedAgent) {
        $effectiveAgent = $requestedAgent
    }
    else {
        $null = $fallbackReasons.Add(("preferred agent '{0}' is not enabled" -f $requestedAgent))
    }

    if ($RequireIndependentOversight -and $EnabledAgents.Count -gt 1 -and $effectiveAgent -eq $ImplementerAgent) {
        $null = $fallbackReasons.Add('independent oversight requires a different agent than Implementer')
        # Proposal 107: host-first oversight priority (prefer the launch host over copilot when it can play
        # both implementer and reviewer-of-record). The constraint that follows still requires the agent to
        # differ from the Implementer for true independence — that's a separate gap tracked in Proposal 102.
        $oversightPriority = @($resolvedHost, 'claude', 'codex', 'copilot') | Select-Object -Unique
        $effectiveAgent = Get-PreferredEnabledAgent -EnabledAgents $EnabledAgents -Priority $oversightPriority -Exclude $ImplementerAgent
    }

    if (-not $effectiveAgent) {
        # Proposal 107: host-first fallback. The launch host is the only agent we know is runnable in this
        # session — copilot can't be invoked from inside Claude/Codex — so we prefer it before copilot.
        $fallbackPriority = if ($RequireIndependentOversight -and $EnabledAgents.Count -gt 1) {
            @($resolvedHost, 'claude', 'codex', 'copilot') | Select-Object -Unique
        }
        else {
            @($resolvedHost, 'copilot', 'claude', 'codex') | Select-Object -Unique
        }

        $effectiveAgent = Get-PreferredEnabledAgent -EnabledAgents $EnabledAgents -Priority $fallbackPriority -Exclude $(if ($RequireIndependentOversight -and $EnabledAgents.Count -gt 1) { $ImplementerAgent } else { $null })
        if (-not $effectiveAgent) {
            $effectiveAgent = Get-PreferredEnabledAgent -EnabledAgents $EnabledAgents -Priority (@($resolvedHost, 'copilot', 'claude', 'codex') | Select-Object -Unique) -Exclude $null
        }
    }

    $effectiveAgentConfig = $AgentLookup[$effectiveAgent]
    return [pscustomobject]@{
        role             = $RoleName
        requested_agent  = $requestedAgent
        effective_agent  = $effectiveAgent
        delegated        = ($effectiveAgent -ne 'copilot')
        access_path      = if ($null -ne $effectiveAgentConfig) { $effectiveAgentConfig.access_path } else { $null }
        fallback_reason  = if ($fallbackReasons.Count -gt 0) { $fallbackReasons -join '; ' } else { $null }
    }
}

function Get-DelegatedRoutingPlan {
    param(
        [object[]]$RoleAssignments,
        [System.Collections.IDictionary]$AgentLookup,
        [string]$SelectedHost = 'copilot'
    )

    $roleLookup = @{}
    foreach ($roleAssignment in $RoleAssignments) {
        $roleLookup[$roleAssignment.name] = $roleAssignment
    }

    $resolvedHost = if ([string]::IsNullOrWhiteSpace($SelectedHost)) { 'copilot' } else { $SelectedHost.Trim().ToLowerInvariant() }

    $enabledAgents = @(
        foreach ($agentName in @('copilot', 'claude', 'codex')) {
            if ($AgentLookup.Contains($agentName) -and $AgentLookup[$agentName].enabled -and $AgentLookup[$agentName].availability -eq 'available') {
                $agentName
            }
        }
    )
    # Proposal 107: the launch host is always enabled-for-routing, even when iteration-config.yml marks
    # it disabled. The user explicitly chose to run in this host, so it IS the runnable process — any role
    # routing to it is literally the same process serving multiple slots.
    if (-not [string]::IsNullOrWhiteSpace($resolvedHost) -and ($enabledAgents -notcontains $resolvedHost)) {
        $enabledAgents = @($resolvedHost) + $enabledAgents
    }
    if ($enabledAgents.Count -eq 0) {
        $enabledAgents = @('copilot')
    }

    $routingRoles = [ordered]@{}
    $implementedRoles = New-Object System.Collections.Generic.List[string]
    foreach ($roleName in @('Implementer', 'Spec Steward', 'Planner', 'Reviewer', 'Retro Facilitator')) {
        $implementedRoles.Add($roleName)
    }

    $implementerPreference = if ($roleLookup.ContainsKey('Implementer')) { $roleLookup['Implementer'].preferred_agent } else { 'copilot' }
    $implementerPlan = Resolve-RoleAgentPlan -RoleName 'Implementer' -PreferredAgent $implementerPreference -AgentLookup $AgentLookup -EnabledAgents $enabledAgents -ImplementerAgent $null -SelectedHost $resolvedHost
    $routingRoles['Implementer'] = $implementerPlan

    foreach ($roleName in @('Spec Steward', 'Planner', 'Reviewer', 'Retro Facilitator')) {
        $preferredAgent = if ($roleLookup.ContainsKey($roleName)) { $roleLookup[$roleName].preferred_agent } else { 'copilot' }
        $routingRoles[$roleName] = Resolve-RoleAgentPlan `
            -RoleName $roleName `
            -PreferredAgent $preferredAgent `
            -AgentLookup $AgentLookup `
            -EnabledAgents $enabledAgents `
            -ImplementerAgent $implementerPlan.effective_agent `
            -SelectedHost $resolvedHost `
            -RequireIndependentOversight:($roleName -in @('Spec Steward', 'Reviewer'))
    }

    foreach ($roleAssignment in $RoleAssignments) {
        if ($routingRoles.Contains($roleAssignment.name)) {
            continue
        }

        $routingRoles[$roleAssignment.name] = Resolve-RoleAgentPlan `
            -RoleName $roleAssignment.name `
            -PreferredAgent $roleAssignment.preferred_agent `
            -AgentLookup $AgentLookup `
            -EnabledAgents $enabledAgents `
            -ImplementerAgent $implementerPlan.effective_agent `
            -SelectedHost $resolvedHost
    }

    $fallbackEvents = @(
        foreach ($roleEntry in $routingRoles.GetEnumerator()) {
            if (-not [string]::IsNullOrWhiteSpace($roleEntry.Value.fallback_reason)) {
                [pscustomobject]@{
                    role            = $roleEntry.Value.role
                    requested_agent = $roleEntry.Value.requested_agent
                    actual_agent    = $roleEntry.Value.effective_agent
                    reason          = $roleEntry.Value.fallback_reason
                }
            }
        }
    )

    return [pscustomobject]@{
        enabled_agents              = @($enabledAgents)
        independent_oversight_active = ($enabledAgents.Count -gt 1)
        roles                       = $routingRoles
        fallback_events             = @($fallbackEvents)
    }
}



function Get-ProjectStateSnapshot {
    param(
        [string]$Root,
        [string]$ResolvedFeaturePath
    )

    $bootstrapEntries = @(
        '.git',
        '.github',
        '.copilot',
        '.specify',
        '.specrew',
        '.squad',
        '.gitignore',
        '.gitattributes'
    )

    $topLevelEntries = @(
        Get-ChildItem -LiteralPath $Root -Force |
            Where-Object { $bootstrapEntries -notcontains $_.Name }
    )

    $brownfieldIndicators = @(
        'src',
        'app',
        'apps',
        'api',
        'client',
        'server',
        'lib',
        'cmd',
        'services',
        'web',
        'tests',
        'test',
        'package.json',
        'package-lock.json',
        'pnpm-lock.yaml',
        'yarn.lock',
        'pyproject.toml',
        'requirements.txt',
        'Pipfile',
        'go.mod',
        'Cargo.toml',
        'pom.xml',
        'build.gradle',
        'build.gradle.kts',
        'settings.gradle',
        'settings.gradle.kts',
        'composer.json',
        'Gemfile',
        'mix.exs',
        'Dockerfile',
        'docker-compose.yml',
        'docker-compose.yaml'
    )

    $hasBrownfieldIndicators = $false
    foreach ($entry in $topLevelEntries) {
        if ($brownfieldIndicators -contains $entry.Name) {
            $hasBrownfieldIndicators = $true
            break
        }

        if ($entry.PSIsContainer -and $entry.Name -match '^(frontend|backend|service|services|worker|workers)$') {
            $hasBrownfieldIndicators = $true
            break
        }

        if (-not $entry.PSIsContainer -and $entry.Name -match '\.(csproj|fsproj|vbproj|sln)$') {
            $hasBrownfieldIndicators = $true
            break
        }
    }

    $specDirectories = @()
    $specsRoot = Join-Path $Root 'specs'
    if (Test-Path -LiteralPath $specsRoot -PathType Container) {
        $specDirectories = @(
            Get-ChildItem -LiteralPath $specsRoot -Directory -ErrorAction SilentlyContinue |
                Select-Object -ExpandProperty FullName
        )
    }

    $state = if ($ResolvedFeaturePath) {
        'existing-continue'
    }
    elseif ($hasBrownfieldIndicators) {
        'brownfield-new'
    }
    else {
        'greenfield-new'
    }

    return [pscustomobject]@{
        state                = $state
        detected_entries     = @($topLevelEntries | ForEach-Object { $_.Name })
        has_brownfield_indicators = $hasBrownfieldIndicators
        has_specs_directory  = (Test-Path -LiteralPath $specsRoot -PathType Container)
        spec_directories     = @($specDirectories | ForEach-Object { Split-Path -Leaf $_ })
    }
}



function Get-RelativeDisplayPath {
    param(
        [string]$Root,
        [string]$Path
    )

    # Use System.IO.Path.GetRelativePath (cross-platform safe on .NET Core 2.0+).
    # The previous System.Uri / MakeRelativeUri approach failed on Linux because
    # bare absolute paths like "/home/user/foo" are not auto-recognized as
    # absolute URIs by the [System.Uri] constructor without a "file://" scheme,
    # producing "This operation is not supported for a relative URI" exceptions.
    $rootFull = [System.IO.Path]::GetFullPath($Root)
    $targetFull = [System.IO.Path]::GetFullPath($Path)
    return [System.IO.Path]::GetRelativePath($rootFull, $targetFull)
}

function Get-LanguageNameFromExtension {
    param([string]$Extension)

    switch ($Extension.ToLowerInvariant()) {
        '.ts' { return 'TypeScript' }
        '.tsx' { return 'TypeScript React' }
        '.js' { return 'JavaScript' }
        '.jsx' { return 'JavaScript React' }
        '.py' { return 'Python' }
        '.go' { return 'Go' }
        '.rs' { return 'Rust' }
        '.cs' { return 'C#' }
        '.java' { return 'Java' }
        '.kt' { return 'Kotlin' }
        '.swift' { return 'Swift' }
        '.php' { return 'PHP' }
        '.rb' { return 'Ruby' }
        '.md' { return 'Markdown' }
        '.yml' { return 'YAML' }
        '.yaml' { return 'YAML' }
        '.json' { return 'JSON' }
        '.sql' { return 'SQL' }
        default {
            if ([string]::IsNullOrWhiteSpace($Extension)) {
                return '(no extension)'
            }

            return $Extension.TrimStart('.').ToUpperInvariant()
        }
    }
}

function Get-BrownfieldLanguageSummary {
    param([string]$Root)

    $excludePatterns = @(
        '\.git[\\/]',
        '\.specify[\\/]',
        '\.specrew[\\/]',
        '\.squad[\\/]',
        '\.copilot[\\/]',
        'node_modules[\\/]',
        'dist[\\/]',
        'build[\\/]',
        'coverage[\\/]',
        'vendor[\\/]',
        'bin[\\/]',
        'obj[\\/]'
    )

    $extensionCounts = @{}
    $files = @(Get-ChildItem -LiteralPath $Root -Recurse -File -ErrorAction SilentlyContinue)
    foreach ($file in $files) {
        $relativePath = Get-RelativeDisplayPath -Root $Root -Path $file.FullName
        $skip = $false
        foreach ($pattern in $excludePatterns) {
            if ($relativePath -match $pattern) {
                $skip = $true
                break
            }
        }

        if ($skip) {
            continue
        }

        $extension = if ([string]::IsNullOrWhiteSpace($file.Extension)) { '(none)' } else { $file.Extension.ToLowerInvariant() }
        if (-not $extensionCounts.ContainsKey($extension)) {
            $extensionCounts[$extension] = 0
        }

        $extensionCounts[$extension]++
    }

    $topExtensions = @(
        $extensionCounts.GetEnumerator() |
            Sort-Object -Property Value -Descending |
            Select-Object -First 6 |
            ForEach-Object {
                [pscustomobject]@{
                    extension = $_.Key
                    language  = Get-LanguageNameFromExtension -Extension $_.Key
                    count     = [int]$_.Value
                }
            }
    )

    return [pscustomobject]@{
        total_files    = $files.Count
        top_extensions = $topExtensions
    }
}

function Add-TechnologyEvidence {
    param(
        [System.Collections.Generic.List[object]]$Bucket,
        [System.Collections.Generic.HashSet[string]]$Seen,
        [string]$Name,
        [string]$Reason
    )

    if ([string]::IsNullOrWhiteSpace($Name)) {
        return
    }

    if ($Seen.Add($Name)) {
        $Bucket.Add([pscustomobject]@{
            name   = $Name
            reason = $Reason
        }) | Out-Null
    }
}

function Get-BrownfieldTechnologySignals {
    param([string]$Root)

    $technologies = New-Object System.Collections.Generic.List[object]
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

    $packageJsonPath = Join-Path $Root 'package.json'
    if (Test-Path -LiteralPath $packageJsonPath -PathType Leaf) {
        Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name 'Node.js' -Reason 'package.json present'

        try {
            $packageJson = Get-Content -LiteralPath $packageJsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $dependencyNames = New-Object System.Collections.Generic.List[string]
            foreach ($propertyName in @('dependencies', 'devDependencies', 'peerDependencies')) {
                $property = $null
                if ($packageJson -is [System.Collections.IDictionary]) {
                    if ($packageJson.Contains($propertyName)) {
                        $property = $packageJson[$propertyName]
                    }
                }
                else {
                    $propertyBag = @($packageJson.PSObject.Properties | Where-Object { $_.Name -eq $propertyName } | Select-Object -First 1)
                    if ($propertyBag.Count -gt 0) {
                        $property = $propertyBag[0].Value
                    }
                }

                if ($null -ne $property) {
                    if ($property -is [System.Collections.IDictionary]) {
                        foreach ($name in $property.Keys) {
                            $dependencyNames.Add([string]$name) | Out-Null
                        }
                    }
                    else {
                        foreach ($noteProperty in @($property.PSObject.Properties | Where-Object { $_.MemberType -eq 'NoteProperty' })) {
                            $dependencyNames.Add([string]$noteProperty.Name) | Out-Null
                        }
                    }
                }
            }

            $dependencySet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            foreach ($name in $dependencyNames) {
                $dependencySet.Add($name) | Out-Null
            }

            if ($dependencySet.Contains('typescript')) { Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name 'TypeScript' -Reason 'package.json dependency' }
            if ($dependencySet.Contains('react')) { Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name 'React' -Reason 'package.json dependency' }
            if ($dependencySet.Contains('next')) { Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name 'Next.js' -Reason 'package.json dependency' }
            if ($dependencySet.Contains('vue')) { Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name 'Vue' -Reason 'package.json dependency' }
            if ($dependencySet.Contains('@angular/core')) { Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name 'Angular' -Reason 'package.json dependency' }
            if ($dependencySet.Contains('svelte')) { Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name 'Svelte' -Reason 'package.json dependency' }
            if ($dependencySet.Contains('express')) { Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name 'Express' -Reason 'package.json dependency' }
            if ($dependencySet.Contains('@nestjs/core')) { Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name 'NestJS' -Reason 'package.json dependency' }
            if ($dependencySet.Contains('fastify')) { Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name 'Fastify' -Reason 'package.json dependency' }
            if ($dependencySet.Contains('electron')) { Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name 'Electron' -Reason 'package.json dependency' }
            if ($dependencySet.Contains('vite')) { Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name 'Vite' -Reason 'package.json dependency' }
            if ($dependencySet.Contains('tailwindcss')) { Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name 'Tailwind CSS' -Reason 'package.json dependency' }
            if ($dependencySet.Contains('prisma')) { Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name 'Prisma' -Reason 'package.json dependency' }
            if ($dependencySet.Contains('pg')) { Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name 'PostgreSQL' -Reason 'package.json dependency' }
            if ($dependencySet.Contains('mongoose')) { Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name 'MongoDB' -Reason 'package.json dependency' }
            if ($dependencySet.Contains('redis')) { Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name 'Redis' -Reason 'package.json dependency' }
            if ($dependencySet.Contains('playwright')) { Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name 'Playwright' -Reason 'package.json dependency' }
            if ($dependencySet.Contains('cypress')) { Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name 'Cypress' -Reason 'package.json dependency' }
            if ($dependencySet.Contains('vitest')) { Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name 'Vitest' -Reason 'package.json dependency' }
            if ($dependencySet.Contains('jest')) { Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name 'Jest' -Reason 'package.json dependency' }
        }
        catch {
            Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name 'Node.js' -Reason 'package.json present but unreadable'
        }
    }

    foreach ($manifest in @(
        @{ Path = 'pyproject.toml'; Name = 'Python'; Reason = 'pyproject.toml present' },
        @{ Path = 'requirements.txt'; Name = 'Python'; Reason = 'requirements.txt present' },
        @{ Path = 'go.mod'; Name = 'Go'; Reason = 'go.mod present' },
        @{ Path = 'Cargo.toml'; Name = 'Rust'; Reason = 'Cargo.toml present' },
        @{ Path = 'pom.xml'; Name = 'Java'; Reason = 'pom.xml present' },
        @{ Path = 'build.gradle'; Name = 'Gradle'; Reason = 'build.gradle present' },
        @{ Path = 'build.gradle.kts'; Name = 'Gradle'; Reason = 'build.gradle.kts present' },
        @{ Path = 'Gemfile'; Name = 'Ruby'; Reason = 'Gemfile present' },
        @{ Path = 'composer.json'; Name = 'PHP'; Reason = 'composer.json present' },
        @{ Path = 'Dockerfile'; Name = 'Docker'; Reason = 'Dockerfile present' },
        @{ Path = 'docker-compose.yml'; Name = 'Docker Compose'; Reason = 'docker-compose.yml present' },
        @{ Path = 'docker-compose.yaml'; Name = 'Docker Compose'; Reason = 'docker-compose.yaml present' }
    )) {
        if (Test-Path -LiteralPath (Join-Path $Root $manifest.Path) -PathType Leaf) {
            Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name $manifest.Name -Reason $manifest.Reason
        }
    }

    $csprojFiles = @(Get-ChildItem -LiteralPath $Root -Recurse -Filter *.csproj -File -ErrorAction SilentlyContinue | Select-Object -First 1)
    if ($csprojFiles.Count -gt 0) {
        Add-TechnologyEvidence -Bucket $technologies -Seen $seen -Name '.NET' -Reason (($csprojFiles[0].Name) + ' present')
    }

    return $technologies.ToArray()
}

function Get-BrownfieldDocsSnapshot {
    param([string]$Root)

    $docFiles = New-Object System.Collections.Generic.List[object]
    $candidates = New-Object System.Collections.Generic.List[System.IO.FileInfo]

    foreach ($pattern in @('README*.md', '*.md')) {
        foreach ($file in @(Get-ChildItem -LiteralPath $Root -Filter $pattern -File -ErrorAction SilentlyContinue)) {
            if ($file.Name -like 'README*' -or $file.Name -in @('README.md', 'readme.md', 'docs.md', 'architecture.md')) {
                $candidates.Add($file) | Out-Null
            }
        }
    }

    $docsRoot = Join-Path $Root 'docs'
    if (Test-Path -LiteralPath $docsRoot -PathType Container) {
        foreach ($file in @(Get-ChildItem -LiteralPath $docsRoot -Recurse -Filter *.md -File -ErrorAction SilentlyContinue | Select-Object -First 6)) {
            $candidates.Add($file) | Out-Null
        }
    }

    $seenPaths = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($file in $candidates) {
        if (-not $seenPaths.Add($file.FullName)) {
            continue
        }

        $lines = @(Get-Content -LiteralPath $file.FullName -Encoding UTF8 -ErrorAction SilentlyContinue | Select-Object -First 40)
        $summary = $null
        foreach ($line in $lines) {
            $trimmed = $line.Trim()
            if ($trimmed -match '^#\s+') {
                $summary = $trimmed.TrimStart('#').Trim()
                break
            }

            if (-not [string]::IsNullOrWhiteSpace($trimmed)) {
                $summary = $trimmed
                break
            }
        }

        $docFiles.Add([pscustomobject]@{
            path    = Get-RelativeDisplayPath -Root $Root -Path $file.FullName
            summary = if ($summary) { $summary } else { '(no summary found)' }
        }) | Out-Null
    }

    return @($docFiles | Select-Object -First 6)
}

function Get-BrownfieldRecentCommits {
    param([string]$Root)

    if (-not (Test-Path -LiteralPath (Join-Path $Root '.git'))) {
        return @()
    }

    $gitCommand = Get-Command git -ErrorAction SilentlyContinue
    if (-not $gitCommand) {
        return @()
    }

    $commitLines = @(& $gitCommand.Source -C $Root log --max-count=6 --pretty=format:%s 2>$null)
    if ($LASTEXITCODE -ne 0) {
        return @()
    }

    return @($commitLines | ForEach-Object { ([string]$_).Trim() } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
}

function Get-BrownfieldDomainSignals {
    param(
        [object[]]$DocsSnapshot,
        [string[]]$RecentCommits,
        [pscustomobject]$ProjectState
    )

    $textFragments = New-Object System.Collections.Generic.List[string]
    foreach ($doc in $DocsSnapshot) {
        $textFragments.Add([string]$doc.summary) | Out-Null
        $textFragments.Add([string]$doc.path) | Out-Null
    }
    foreach ($commit in $RecentCommits) {
        $textFragments.Add([string]$commit) | Out-Null
    }
    foreach ($entry in $ProjectState.detected_entries) {
        $textFragments.Add([string]$entry) | Out-Null
    }

    $combined = ($textFragments -join ' ').ToLowerInvariant()
    $signals = New-Object System.Collections.Generic.List[string]

    foreach ($signal in @(
        @{ Name = 'Authentication & Security'; Pattern = '\b(auth|oauth|oidc|jwt|login|identity|permission|rbac|security)\b' },
        @{ Name = 'Analytics & Reporting'; Pattern = '\b(report|reporting|analytics|dashboard|metric|kpi)\b' },
        @{ Name = 'Messaging & Notifications'; Pattern = '\b(message|messaging|chat|email|notification|queue|webhook)\b' },
        @{ Name = 'Sync & Data Transfer'; Pattern = '\b(sync|synchroni[sz]e|clipboard|import|export|replication|offline)\b' },
        @{ Name = 'AI & Knowledge Workflows'; Pattern = '\b(ai|llm|copilot|agent|prompt|rag|embedding|search)\b' },
        @{ Name = 'Commerce & Billing'; Pattern = '\b(cart|checkout|billing|invoice|payment|order|subscription)\b' },
        @{ Name = 'Media & Content'; Pattern = '\b(image|video|audio|media|content|asset)\b' }
    )) {
        if ($combined -match $signal.Pattern) {
            $signals.Add($signal.Name) | Out-Null
        }
    }

    return $signals.ToArray()
}

function Get-BrownfieldSpecialistRecommendations {
    param(
        [object[]]$TechnologySignals,
        [string[]]$DomainSignals,
        [pscustomobject]$TeamRoster
    )

    $recommendations = New-Object System.Collections.Generic.List[object]
    $seenRoles = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $existingRoles = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

    foreach ($member in @($TeamRoster.baseline_roles) + @($TeamRoster.supplemental_members)) {
        $existingRoles.Add([string]$member.role) | Out-Null
    }

    function Add-Recommendation {
        param(
            [string]$Role,
            [string]$MemberName,
            [string]$Charter,
            [string]$Reason
        )

        if ($existingRoles.Contains($Role)) {
            return
        }

        if ($seenRoles.Add($Role)) {
            $recommendations.Add([pscustomobject]@{
                role        = $Role
                member_name = $MemberName
                charter     = $Charter
                reason      = $Reason
            }) | Out-Null
        }
    }

    $technologyNames = @($TechnologySignals | ForEach-Object { $_.name })
    if ($technologyNames -contains 'React' -or $technologyNames -contains 'Next.js' -or $technologyNames -contains 'Vue' -or $technologyNames -contains 'Angular' -or $technologyNames -contains 'Svelte') {
        $frontendTech = @($technologyNames | Where-Object { $_ -in @('React', 'Next.js', 'Vue', 'Angular', 'Svelte') } | Select-Object -First 1)[0]
        Add-Recommendation -Role ("{0} Frontend Specialist" -f $frontendTech) -MemberName (($frontendTech.ToLowerInvariant() -replace '[^a-z0-9]+', '-') + '-frontend-specialist') -Charter ("Own architecture and implementation guidance for the existing {0} frontend surface, component patterns, and UI integration constraints." -f $frontendTech) -Reason ("Detected {0} in repo dependencies." -f $frontendTech)
    }

    if ($technologyNames -contains 'Express' -or $technologyNames -contains 'NestJS' -or $technologyNames -contains 'Fastify') {
        $backendTech = @($technologyNames | Where-Object { $_ -in @('NestJS', 'Express', 'Fastify', 'Node.js') } | Select-Object -First 1)[0]
        Add-Recommendation -Role 'Backend API Specialist' -MemberName 'backend-api-specialist' -Charter ("Own the existing {0} service boundaries, API contracts, and backend implementation constraints." -f $backendTech) -Reason ("Detected {0}-based backend signals." -f $backendTech)
    }

    if ($technologyNames -contains 'Python' -or $technologyNames -contains 'Go' -or $technologyNames -contains '.NET' -or $technologyNames -contains 'Rust') {
        $platformTech = @($technologyNames | Where-Object { $_ -in @('Python', 'Go', '.NET', 'Rust', 'Java') } | Select-Object -First 1)[0]
        Add-Recommendation -Role ("{0} Platform Specialist" -f $platformTech) -MemberName (($platformTech.ToLowerInvariant() -replace '[^a-z0-9]+', '-') + '-platform-specialist') -Charter ("Own architecture, implementation constraints, and maintenance patterns for the existing {0} codebase." -f $platformTech) -Reason ("Detected {0} project manifests or source files." -f $platformTech)
    }

    if ($technologyNames -contains 'PostgreSQL' -or $technologyNames -contains 'MongoDB' -or $technologyNames -contains 'Prisma' -or $technologyNames -contains 'Redis') {
        Add-Recommendation -Role 'Data Persistence Specialist' -MemberName 'data-persistence-specialist' -Charter 'Own schema, query, migration, and data-integrity decisions across the existing persistence layer.' -Reason 'Detected persistence technology signals in the existing repo.'
    }

    if ($technologyNames -contains 'Docker' -or $technologyNames -contains 'Docker Compose') {
        Add-Recommendation -Role 'Platform DevOps Specialist' -MemberName 'platform-devops-specialist' -Charter 'Own container, deployment, and runtime-environment concerns for the existing system.' -Reason 'Detected deployment/runtime manifests in the existing repo.'
    }

    foreach ($domain in $DomainSignals) {
        switch ($domain) {
            'Authentication & Security' {
                Add-Recommendation -Role 'Security Specialist' -MemberName 'security-specialist' -Charter 'Own authentication, authorization, identity, and security hardening decisions for the existing product.' -Reason 'Repo docs or git history mention auth/security concerns.'
            }
            'Analytics & Reporting' {
                Add-Recommendation -Role 'Analytics Domain Specialist' -MemberName 'analytics-domain-specialist' -Charter 'Own reporting, metrics, and dashboard domain constraints while clarifying brownfield requirements.' -Reason 'Repo docs or git history mention reporting/analytics concepts.'
            }
            'Sync & Data Transfer' {
                Add-Recommendation -Role 'Synchronization Specialist' -MemberName 'synchronization-specialist' -Charter 'Own sync flows, import/export boundaries, and state-consistency concerns in the existing product.' -Reason 'Repo docs or git history mention sync/data-transfer concepts.'
            }
            'AI & Knowledge Workflows' {
                Add-Recommendation -Role 'AI Integration Specialist' -MemberName 'ai-integration-specialist' -Charter 'Own agent, LLM, prompt, or retrieval workflow concerns present in the existing product.' -Reason 'Repo docs or git history mention AI/agent workflows.'
            }
        }
    }

    return @($recommendations | Select-Object -First 4)
}

function Get-BrownfieldDiscoverySnapshot {
    param(
        [string]$Root,
        [pscustomobject]$ProjectState,
        [pscustomobject]$TeamRoster
    )

    if ($ProjectState.state -ne 'brownfield-new') {
        return $null
    }

    $languageSummary = Get-BrownfieldLanguageSummary -Root $Root
    $technologySignals = @(Get-BrownfieldTechnologySignals -Root $Root)
    $docsSnapshot = @(Get-BrownfieldDocsSnapshot -Root $Root)
    $recentCommits = @(Get-BrownfieldRecentCommits -Root $Root)
    $domainSignals = @(Get-BrownfieldDomainSignals -DocsSnapshot $docsSnapshot -RecentCommits $recentCommits -ProjectState $ProjectState)
    $specialistRecommendations = @(Get-BrownfieldSpecialistRecommendations -TechnologySignals $technologySignals -DomainSignals $domainSignals -TeamRoster $TeamRoster)

    return [pscustomobject]@{
        technologies             = $technologySignals
        dominant_languages       = @($languageSummary.top_extensions | ForEach-Object { $_.language })
        docs_snapshot            = $docsSnapshot
        recent_commits           = $recentCommits
        domain_signals           = $domainSignals
        suggested_specialists    = $specialistRecommendations
    }
}



function Get-DeliveryGuidanceTextProfile {
    param(
        [string]$FeatureRequest,
        [pscustomobject]$ProjectState,
        [AllowNull()][pscustomobject]$BrownfieldDiscovery
    )

    $textFragments = New-Object System.Collections.Generic.List[string]
    if (-not [string]::IsNullOrWhiteSpace($FeatureRequest)) {
        $textFragments.Add($FeatureRequest) | Out-Null
    }

    if ($null -ne $BrownfieldDiscovery) {
        foreach ($technology in @($BrownfieldDiscovery.technologies)) {
            if ($null -eq $technology) {
                continue
            }

            $textFragments.Add([string]$technology.name) | Out-Null
            $textFragments.Add([string]$technology.reason) | Out-Null
        }

        foreach ($domain in @($BrownfieldDiscovery.domain_signals)) {
            $textFragments.Add([string]$domain) | Out-Null
        }

        foreach ($doc in @($BrownfieldDiscovery.docs_snapshot)) {
            if ($null -eq $doc) {
                continue
            }

            $textFragments.Add([string]$doc.summary) | Out-Null
        }

        foreach ($commit in @($BrownfieldDiscovery.recent_commits)) {
            $textFragments.Add([string]$commit) | Out-Null
        }
    }

    foreach ($entry in @($ProjectState.detected_entries)) {
        $textFragments.Add([string]$entry) | Out-Null
    }

    $technologyNames = if ($null -ne $BrownfieldDiscovery) {
        @($BrownfieldDiscovery.technologies | ForEach-Object { $_.name })
    }
    else {
        @()
    }

    return [pscustomobject]@{
        combined_text        = ($textFragments -join ' ').ToLowerInvariant()
        technology_names     = $technologyNames
        feature_request_text = if ([string]::IsNullOrWhiteSpace($FeatureRequest)) { '' } else { $FeatureRequest.ToLowerInvariant() }
    }
}

function Get-FeatureWorkstreamMatchProfile {
    param([string]$FeatureRequestText)

    if ([string]::IsNullOrWhiteSpace($FeatureRequestText)) {
        return [pscustomobject]@{
            frontend_workstream_count = 0
            backend_workstream_count  = 0
            frontend_conflict_count   = 0
            backend_conflict_count    = 0
        }
    }

    return [pscustomobject]@{
        frontend_workstream_count = @([regex]::Matches($FeatureRequestText, '\b(dashboard|report|reporting|export|form|admin|page|component|ui|workflow)\b')).Count
        backend_workstream_count  = @([regex]::Matches($FeatureRequestText, '\b(api|service|endpoint|worker|queue|sync|realtime|webhook|import|export|integration)\b')).Count
        frontend_conflict_count   = @([regex]::Matches($FeatureRequestText, '\b(shared state|global state|migration|monolith|rewrite)\b')).Count
        backend_conflict_count    = @([regex]::Matches($FeatureRequestText, '\b(schema|migration|lock|transaction|global refactor)\b')).Count
    }
}

# Builds intake/planning guidance from repo signals, brownfield discovery, and feature-request cues.
function Get-DeliveryGuidanceSnapshot {
    param(
        [string]$FeatureRequest,
        [pscustomobject]$ProjectState,
        [AllowNull()][pscustomobject]$BrownfieldDiscovery,
        [pscustomobject]$TeamRoster
    )

    $existingRoles = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($member in @($TeamRoster.baseline_roles) + @($TeamRoster.supplemental_members)) {
        if (-not [string]::IsNullOrWhiteSpace([string]$member.role)) {
            $existingRoles.Add([string]$member.role) | Out-Null
        }
    }

    $specialistHints = New-Object System.Collections.Generic.List[object]
    $sameSpecialtyPairHints = New-Object System.Collections.Generic.List[object]
    $qualityAttributes = New-Object System.Collections.Generic.List[object]
    $semanticsWatchouts = New-Object System.Collections.Generic.List[string]
    $parallelismSignals = New-Object System.Collections.Generic.List[string]
    $routingGuardrails = New-Object System.Collections.Generic.List[string]
    $seenSpecialists = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $seenPairs = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $seenQualities = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $seenWatchouts = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $seenParallelSignals = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $seenRoutingGuardrails = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

    function Add-SpecialistHint {
        param(
            [string]$Role,
            [string]$MemberName,
            [string]$Charter,
            [string]$Reason
        )

        if ([string]::IsNullOrWhiteSpace($Role) -or $existingRoles.Contains($Role)) {
            return
        }

        if ($seenSpecialists.Add($Role)) {
            $specialistHints.Add([pscustomobject]@{
                role        = $Role
                member_name = $MemberName
                charter     = $Charter
                reason      = $Reason
            }) | Out-Null
        }
    }

    function Add-QualityAttribute {
        param(
            [string]$Name,
            [string]$Reason,
            [string]$ValidationFocus
        )

        if ([string]::IsNullOrWhiteSpace($Name)) {
            return
        }

        if ($seenQualities.Add($Name)) {
            $qualityAttributes.Add([pscustomobject]@{
                name             = $Name
                reason           = $Reason
                validation_focus = $ValidationFocus
            }) | Out-Null
        }
    }

    function Add-ParallelismSignal {
        param([string]$Message)

        if ([string]::IsNullOrWhiteSpace($Message)) {
            return
        }

        if ($seenParallelSignals.Add($Message)) {
            $parallelismSignals.Add($Message) | Out-Null
        }
    }

    function Add-RoutingGuardrail {
        param([string]$Message)

        if ([string]::IsNullOrWhiteSpace($Message)) {
            return
        }

        if ($seenRoutingGuardrails.Add($Message)) {
            $routingGuardrails.Add($Message) | Out-Null
        }
    }

    function Add-SemanticsWatchout {
        param([string]$Message)

        if ([string]::IsNullOrWhiteSpace($Message)) {
            return
        }

        if ($seenWatchouts.Add($Message)) {
            $semanticsWatchouts.Add($Message) | Out-Null
        }
    }

    function Add-SameSpecialtyPairHint {
        param(
            [string]$Specialty,
            [string]$Reason,
            [string]$JuniorTaskProfile,
            [string]$SeniorTaskProfile,
            [string]$ParallelismGuard
        )

        if ([string]::IsNullOrWhiteSpace($Specialty)) {
            return
        }

        $pairKey = $Specialty.Trim()
        if (-not $seenPairs.Add($pairKey)) {
            return
        }

        $specialtySlug = ($Specialty.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-')
        $juniorRole = "Junior $Specialty Developer"
        $seniorRole = "Senior $Specialty Developer"

        if ($existingRoles.Contains($juniorRole) -and $existingRoles.Contains($seniorRole)) {
            return
        }

        $sameSpecialtyPairHints.Add([pscustomobject]@{
                specialty             = $Specialty
                junior_role           = $juniorRole
                junior_member_name    = "junior-$specialtySlug-developer"
                junior_charter        = "Implement bounded, lower-risk $($Specialty.ToLowerInvariant()) slices with a high professional bar once ownership boundaries and acceptance criteria are clear. Be careful, responsible, knowledgeable, and review-ready: check correctness, edge cases, tests, and maintainability before handoff."
                senior_role           = $seniorRole
                senior_member_name    = "senior-$specialtySlug-developer"
                senior_charter        = "Own ambiguous, cross-cutting, integration-heavy, or higher-risk $($Specialty.ToLowerInvariant()) work and provide escalation support for Junior-owned slices when needed. Bring deep technical judgment across architecture, systems thinking, computer science fundamentals, tradeoff analysis, forecasting, and long-range software engineering consequences."
                reason                = $Reason
                junior_task_profile   = $JuniorTaskProfile
                senior_task_profile   = $SeniorTaskProfile
                parallelism_guard     = $ParallelismGuard
            }) | Out-Null
    }

    if ($null -ne $BrownfieldDiscovery) {
        foreach ($specialist in @($BrownfieldDiscovery.suggested_specialists)) {
            if ($null -eq $specialist) {
                continue
            }

            Add-SpecialistHint -Role $specialist.role -MemberName $specialist.member_name -Charter $specialist.charter -Reason $specialist.reason
        }
    }

    $guidanceTextProfile = Get-DeliveryGuidanceTextProfile -FeatureRequest $FeatureRequest -ProjectState $ProjectState -BrownfieldDiscovery $BrownfieldDiscovery
    $combinedText = [string]$guidanceTextProfile.combined_text
    $technologyNames = @($guidanceTextProfile.technology_names)

    Add-QualityAttribute `
        -Name 'Maintainability & Testability' `
        -Reason 'Every feature should stay reviewable, modular, and covered by meaningful verification rather than only compiling or passing a happy-path test.' `
        -ValidationFocus 'Keep responsibilities clear, avoid speculative complexity, and explain how tests exercise the requirement-critical paths.'

    if ($combinedText -match '\b(auth|oauth|oidc|jwt|login|identity|permission|rbac|security|secret|token|privacy)\b') {
        Add-SpecialistHint -Role 'Security Specialist' -MemberName 'security-specialist' -Charter 'Own authentication, authorization, secrets handling, and security hardening decisions for this feature.' -Reason 'The request or repo context indicates auth, security, or privacy-sensitive behavior.'
        Add-QualityAttribute -Name 'Security & Privacy' -Reason 'The requested behavior touches auth, secrets, permissions, or privacy-sensitive data.' -ValidationFocus 'Validate authentication and authorization flows, secret handling, and abuse-resistant failure behavior.'
        Add-SemanticsWatchout 'Validate authn/authz and secret handling end to end rather than treating schemas, guards, or token fields as sufficient proof of security.'
    }

    if (($technologyNames -contains 'Express') -or
        ($technologyNames -contains 'Fastify') -or
        ($technologyNames -contains 'NestJS') -or
        ($technologyNames -contains '.NET') -or
        ($technologyNames -contains 'Go') -or
        ($technologyNames -contains 'Python') -or
        ($technologyNames -contains 'Java') -or
        ($technologyNames -contains 'Rust') -or
        ($combinedText -match '\b(api|backend|service|endpoint|webhook|worker)\b')) {
        Add-SpecialistHint -Role 'Backend API Specialist' -MemberName 'backend-api-specialist' -Charter 'Own service boundaries, integration contracts, and backend runtime behavior for this feature.' -Reason 'The request or repo context indicates service, API, or backend work.'
    }

    if ($combinedText -match '\b(api|backend|service|endpoint|webhook|integration|sync|realtime|queue|worker|websocket|retry|error|telemetry|logging|observability)\b' -or $ProjectState.state -eq 'brownfield-new') {
        Add-QualityAttribute -Name 'Error Handling & Observability' -Reason 'Service, brownfield, or integration work needs actionable failure behavior and diagnostics to be production-usable.' -ValidationFocus 'Make retry/error paths explicit, ensure logs and telemetry are actionable, and avoid silent failures or success-shaped fallbacks.'
    }

    if ($combinedText -match '\b(sync|realtime|websocket|retry|idempot|dedupe|conflict|concurr|lock|revision|event|queue|clipboard|import|export|offline)\b') {
        Add-SpecialistHint -Role 'Synchronization Specialist' -MemberName 'synchronization-specialist' -Charter 'Own sync, retry, concurrency, and state-consistency behavior for collaborative or cross-system flows.' -Reason 'The request or repo context indicates synchronization, retry, or conflict-prone behavior.'
        Add-QualityAttribute -Name 'Reliability & Idempotency' -Reason 'The feature appears to rely on retries, synchronization, or repeated delivery where duplicate or stale operations can corrupt behavior.' -ValidationFocus 'Verify retry, dedupe, conflict handling, reconnect, and ordering behavior under unhappy paths rather than only on the happy path.'
        Add-SemanticsWatchout 'Do not add revision, idempotency, retry, conflict, or lock fields unless the runtime actually enforces those semantics.'
    }

    if ($combinedText -match '\b(data|database|postgres|redis|cache|schema|migration|store|persist|import|export|analytics|reporting)\b') {
        Add-SpecialistHint -Role 'Data Persistence Specialist' -MemberName 'data-persistence-specialist' -Charter 'Own schema, migration, persistence, and data-integrity decisions for this feature.' -Reason 'The request or repo context indicates persistence, data movement, or reporting behavior.'
        Add-QualityAttribute -Name 'Data Integrity & Safe Change' -Reason 'The feature reads, writes, or transports state that must remain internally consistent as the system evolves.' -ValidationFocus 'Check migration safety, stale-write protection, compatibility of stored data, and whether protocol/state fields have real semantics.'
    }

    if ($combinedText -match '\b(ui|ux|frontend|dashboard|page|form|react|next|vue|angular|svelte)\b') {
        Add-SpecialistHint -Role 'Frontend Experience Specialist' -MemberName 'frontend-experience-specialist' -Charter 'Own user-facing flows, UI consistency, and frontend integration quality for this feature.' -Reason 'The request or repo context indicates a significant UI or frontend surface.'
    }

    if ($combinedText -match '\b(metric|metrics|telemetry|logging|monitor|observability|trace|tracing|alert)\b') {
        Add-SpecialistHint -Role 'Observability Specialist' -MemberName 'observability-specialist' -Charter 'Own telemetry, operational visibility, and production diagnostics for this feature.' -Reason 'The request or repo context explicitly mentions telemetry or operational observability.'
        Add-SemanticsWatchout 'Ensure logging and telemetry produce actionable runtime signals instead of decorative wrappers or permanently disabled sinks.'
    }

    if ($combinedText -match '\b(report|reporting|dashboard|search|stream|realtime|performance|latency|throughput|scale)\b') {
        Add-QualityAttribute -Name 'Performance & Capacity' -Reason 'The feature includes dashboarding, reporting, or other flows where latency or throughput can materially affect usability.' -ValidationFocus 'Check the slow path, not just the happy path, and justify any caching, batching, or pagination behavior.'
    }

    if ($ProjectState.state -eq 'brownfield-new') {
        Add-QualityAttribute -Name 'Brownfield Compatibility' -Reason 'Changes landing in an existing codebase must respect current contracts, extension points, and operational behavior.' -ValidationFocus 'Validate that the feature integrates with existing structure, keeps compatibility where required, and documents any intentional contract changes.'
    }

    if ($combinedText -match '\b(sync|realtime|websocket|queue|event|cache)\b') {
        Add-SemanticsWatchout 'Validate reconnect, retry, dedupe, and ordering behavior under failure paths instead of assuming eventual consistency from protocol shape alone.'
    }

    $featureRequestText = [string]$guidanceTextProfile.feature_request_text
    if (-not [string]::IsNullOrWhiteSpace($featureRequestText)) {
        $workstreamMatchProfile = Get-FeatureWorkstreamMatchProfile -FeatureRequestText $featureRequestText

        if ($workstreamMatchProfile.frontend_workstream_count -ge 3 -and $workstreamMatchProfile.frontend_conflict_count -eq 0) {
            Add-ParallelismSignal 'The requested feature hints at multiple frontend-facing workstreams that can likely be partitioned after clarify.'
            Add-RoutingGuardrail 'Only run Junior/Senior frontend work in parallel when screens, components, or acceptance slices are explicitly partitioned.'
            Add-SameSpecialtyPairHint `
                -Specialty 'Frontend' `
                -Reason 'The feature request implies multiple frontend-facing slices (for example dashboard/reporting, export flows, forms, or UI workflows) that could be executed in parallel after clarify.' `
                -JuniorTaskProfile 'Bounded component work, view wiring, small UI states, and well-scoped test additions once the interface contract is clear. Junior execution must still be careful, knowledgeable, and review-ready, with explicit checks for correctness, edge cases, and maintainability.' `
                -SeniorTaskProfile 'Ambiguous UX decisions, shared-state boundaries, complex integration paths, and risky frontend slices that need deeper reasoning or final integration ownership. Senior ownership should reflect deep technical understanding, architectural judgment, systems thinking, and strong forecasting of long-term frontend consequences.' `
                -ParallelismGuard 'Partition ownership by screen, component tree, or acceptance slice before launching parallel frontend work. Escalate shared-surface or repeated gate failures to the Senior frontend role.'
        }

        if ($workstreamMatchProfile.backend_workstream_count -ge 3 -and $workstreamMatchProfile.backend_conflict_count -eq 0) {
            Add-ParallelismSignal 'The requested feature hints at multiple backend/service workstreams that may justify same-specialty parallel execution after planning.'
            Add-RoutingGuardrail 'Only run Junior/Senior backend work in parallel when APIs, workers, or data-flow slices have explicit ownership boundaries.'
            Add-SameSpecialtyPairHint `
                -Specialty 'Backend' `
                -Reason 'The feature request implies multiple backend slices (for example APIs, workers, sync paths, webhooks, or service integrations) that could be partitioned safely after clarify and planning.' `
                -JuniorTaskProfile 'Bounded endpoint handlers, isolated service methods, adapter wiring, and well-scoped tests once the contract is stable. Junior execution must still be careful, knowledgeable, and review-ready, with explicit checks for correctness, edge cases, and maintainability.' `
                -SeniorTaskProfile 'Shared contracts, concurrency-sensitive behavior, cross-service integration, data consistency concerns, and escalation ownership for repeated failures. Senior ownership should reflect deep technical understanding, architectural judgment, systems thinking, computer science depth, and strong forecasting of long-term backend consequences.' `
                -ParallelismGuard 'Partition ownership by API surface, worker boundary, or integration slice before parallel backend execution. Escalate shared-contract or repeated gate failures to the Senior backend role.'
        }
    }

    if ($sameSpecialtyPairHints.Count -gt 0) {
        Add-RoutingGuardrail 'Do not treat Junior/Senior pairs as cloned identities. They are distinct named members with different task profiles and escalation responsibilities.'
    }

    return [pscustomobject]@{
        specialist_hints          = @($specialistHints | Select-Object -First 5)
        same_specialty_pair_hints = @($sameSpecialtyPairHints | Select-Object -First 3)
        parallelism_signals       = $parallelismSignals.ToArray()
        routing_guardrails        = $routingGuardrails.ToArray()
        quality_attributes        = $qualityAttributes.ToArray()
        semantics_watchouts       = $semanticsWatchouts.ToArray()
    }
}



function Get-ModelForRoleRouting {
    param(
        [string]$RoleName,
        [pscustomobject]$RolePlan
    )

    switch ($RolePlan.effective_agent) {
        'codex' {
            return 'gpt-5.2-codex'
        }
        'claude' {
            if ($RoleName -in @('Reviewer', 'Spec Steward')) {
                return 'claude-sonnet-4.5'
            }

            if ($RoleName -eq 'Implementer') {
                return 'claude-sonnet-4.5'
            }

            return 'claude-sonnet-4.5'
        }
        default {
            return $null
        }
    }
}

function Get-SquadConfigPath {
    param([string]$Root)

    return Join-Path $Root '.squad\config.json'
}

function Get-SquadConfig {
    param([string]$Root)

    $configPath = Get-SquadConfigPath -Root $Root
    if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
        return [ordered]@{ version = 1 }
    }

    try {
        $existingConfig = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable
        if ($null -eq $existingConfig) {
            return [ordered]@{ version = 1 }
        }

        return $existingConfig
    }
    catch {
        throw "Failed to parse Squad config '$configPath': $($_.Exception.Message)"
    }
}

function Set-SquadModelOverrides {
    param(
        [string]$Root,
        [pscustomobject]$RoutingPlan
    )

    $configPath = Get-SquadConfigPath -Root $Root
    $agentModelOverrides = [ordered]@{}
    $roleAgentFamilies = [ordered]@{}
    foreach ($roleEntry in $RoutingPlan.roles.GetEnumerator()) {
        $roleAgentFamilies[$roleEntry.Key] = $roleEntry.Value.effective_agent
        $resolvedModel = Get-ModelForRoleRouting -RoleName $roleEntry.Key -RolePlan $roleEntry.Value
        if (-not [string]::IsNullOrWhiteSpace($resolvedModel)) {
            $agentModelOverrides[$roleEntry.Key] = $resolvedModel
        }
    }

    $null = Update-LockedFileContent -Path $configPath -Transform {
        param([string]$CurrentContent)

        $config = if ([string]::IsNullOrWhiteSpace($CurrentContent)) {
            [ordered]@{ version = 1 }
        }
        else {
            try {
                $parsedConfig = $CurrentContent | ConvertFrom-Json -AsHashtable
                if ($null -eq $parsedConfig) { [ordered]@{ version = 1 } } else { $parsedConfig }
            }
            catch {
                throw "Failed to parse Squad config '$configPath': $($_.Exception.Message)"
            }
        }

        if (-not $config.ContainsKey('version')) {
            $config['version'] = 1
        }

        if ($agentModelOverrides.Count -gt 0) {
            $config['agentModelOverrides'] = $agentModelOverrides
        }
        elseif ($config.ContainsKey('agentModelOverrides')) {
            $config.Remove('agentModelOverrides')
        }

        $config['specrewManagedModelRouting'] = [ordered]@{
            baselineAgentModelOverrides = $agentModelOverrides
            roleAgentFamilies           = $roleAgentFamilies
            activeEscalation            = [ordered]@{
                status            = 'inactive'
                role              = $null
                tier              = 'efficiency'
                sourceIteration   = $null
                sourceArtifact    = $null
                sourceGate        = $null
                updatedAt         = $null
            }
        }

        return (($config | ConvertTo-Json -Depth 10) + [Environment]::NewLine)
    }

    return $agentModelOverrides
}



function Get-SessionLoadedPaths {
    return @(
        '.github/agents/*'
        '.github/copilot-instructions.md'
        'extensions/specrew-speckit/squad-templates/coordinator/*'
        '.specify/extensions/specrew-speckit/squad-templates/coordinator/*'
        '.squad/agents/*/charter.md'
    )
}

function Get-BaselineCommitHash {
    param(
        [string]$ResolvedProjectPath
    )

    $promptPath = Join-Path $ResolvedProjectPath '.specrew\last-start-prompt.md'
    if (-not (Test-Path -LiteralPath $promptPath -PathType Leaf)) {
        return $null
    }

    try {
        $content = Get-Content -LiteralPath $promptPath -Raw -Encoding UTF8
        if ($content -match '(?ms)^---\s*\r?\n(.*?)\r?\n---') {
            $frontmatterBlock = $Matches[1]
            if ($frontmatterBlock -match '(?m)^\s*baseline_commit_hash:\s*([0-9a-f]{40})\s*$'){ 
                return $Matches[1]
            }
        }
    }
    catch {
        # Parsing failed; return null to default to HEAD
    }

    return $null
}

function Test-SessionLoadedFilesChanged {
    param(
        [string]$ResolvedProjectPath,
        [AllowNull()][string]$BaselineCommitHash
    )

    try {
        $gitRoot = & git -C $ResolvedProjectPath rev-parse --show-toplevel 2>&1
        if ($LASTEXITCODE -ne 0) {
            return @()
        }

        $currentHead = & git -C $ResolvedProjectPath rev-parse HEAD 2>&1
        if ($LASTEXITCODE -ne 0) {
            return @()
        }

        $baseline = if ([string]::IsNullOrWhiteSpace($BaselineCommitHash)) { $currentHead } else { $BaselineCommitHash }

        $sessionLoadedGlobs = Get-SessionLoadedPaths
        $changedFiles = @()

        # Read NUL-separated through the shared reader (loaded with shared-governance.ps1), stdout only (feature 207 round
        # 5 sweep, group #20 with E3): read as lines with 2>&1, a session-loaded file under a folder git quotes was listed
        # by its quoted spelling, and each line of a warning git printed on stderr was listed as a changed file.
        if (-not (Get-Command -Name 'Invoke-SpecrewGitNulRecords' -ErrorAction SilentlyContinue)) {
            return @()
        }
        foreach ($glob in $sessionLoadedGlobs) {
            # --relative: each name relative to the project root, as start's written-files record and the shared
            # instructions file are named - from the top level, a project nested inside its repository had every one
            # read as the user's change (review round 6 sweep, string-only sites).
            $diffRun = Invoke-SpecrewGitNulRecords -ProjectRoot $ResolvedProjectPath -Arguments @('diff', '--name-only', '--relative', '-z', $baseline, 'HEAD', '--', $glob)
            if ($diffRun.Ok) {
                $changedFiles += @($diffRun.Records)
            }
        }

        return @($changedFiles | Select-Object -Unique)
    }
    catch {
        return @()
    }
}

function Get-RestartTriggerFiles {
    param(
        [string]$ResolvedProjectPath,
        [AllowNull()][string]$BaselineCommitHash,
        [string[]]$ChangedFiles,
        [AllowNull()][System.Collections.IDictionary]$StartWrittenFiles
    )

    $restartTriggerFiles = New-Object System.Collections.Generic.List[string]
    foreach ($changedFile in @($ChangedFiles | Select-Object -Unique)) {
        if ([string]::IsNullOrWhiteSpace($changedFile)) {
            continue
        }

        # The Windows-form copy is for the list shown to the user only; every lookup and comparison below uses git's path
        # as it is, never trimmed or rewritten (feature 207 round 5 sweep): off Windows a backslash is part of a name.
        $normalizedChangedFile = ([string]$changedFile) -replace '/', '\'
        # F-206 T020 (FR-003, D5-a): a whole file start created or repaired itself is bookkeeping while its committed
        # content still matches the hash start recorded when it wrote it; any edit changes the hash, so it is the
        # user's. A file with no record entry is the user's.
        # Round 1, F1: a file Specrew and the user share (copilot-instructions.md) is never consulted in the record,
        # even if an older record holds it; T003's block-aware classifier below decides it.
        $recordKey = [string]$changedFile
        if (-not (Get-Command -Name 'Get-SpecrewCommittedContentHash' -ErrorAction SilentlyContinue)) {
            . (Join-Path $PSScriptRoot 'internal\instruction-file-merge.ps1')
        }
        if ($null -ne $StartWrittenFiles -and $StartWrittenFiles.Contains($recordKey) -and -not (Test-SpecrewSharedInstructionFile -RelativePath $recordKey)) {
            $committedHash = Get-SpecrewCommittedContentHash -ProjectPath $ResolvedProjectPath -RelativePath $recordKey
            if (-not [string]::IsNullOrWhiteSpace($committedHash) -and $committedHash -ceq [string]$StartWrittenFiles[$recordKey]) {
                continue
            }
        }
        if ([string]$changedFile -ieq '.github/copilot-instructions.md') {
            # F-206 T003 (FR-003): start heals Specrew's coordinator block into this file before it classifies,
            # so compare with Specrew's matched specrew-managed blocks stripped from both sides; an unbalanced
            # marker on either side compares the whole files.
            if (-not (Get-Command -Name 'Get-SpecrewInstructionComparisonPair' -ErrorAction SilentlyContinue)) {
                . (Join-Path $PSScriptRoot 'internal\instruction-file-merge.ps1')
            }
            $instructionsPath = Join-Path $ResolvedProjectPath '.github\copilot-instructions.md'
            $afterContent = if (Test-Path -LiteralPath $instructionsPath -PathType Leaf) { Get-Content -LiteralPath $instructionsPath -Raw -Encoding UTF8 } else { '' }
            $beforeContent = $afterContent
            if (-not [string]::IsNullOrWhiteSpace($BaselineCommitHash)) {
                # './': the project's own file, read from the folder git runs in, which can be nested inside the
                # repository (review round 6 sweep, string-only sites).
                $beforeOutput = @(& git -C $ResolvedProjectPath show ("{0}:./.github/copilot-instructions.md" -f $BaselineCommitHash) 2>$null)
                $beforeContent = if ($LASTEXITCODE -eq 0) { $beforeOutput -join [Environment]::NewLine } else { '' }
            }
            # A side may be empty: the file added or deleted since the baseline (compared as empty, as before
            # T003), or a file holding only Specrew's managed block, which strips to empty (review round 2,
            # finding 1). The classifier accepts an empty side.
            $comparisonPair = Get-SpecrewInstructionComparisonPair -BeforeContent $beforeContent -AfterContent $afterContent
            $classification = Test-CopilotInstructionsChangeType -BeforeContent $comparisonPair.BeforeContent -AfterContent $comparisonPair.AfterContent
            if ($classification.RequiresRestart) {
                $restartTriggerFiles.Add($normalizedChangedFile) | Out-Null
            }
            continue
        }

        $restartTriggerFiles.Add($normalizedChangedFile) | Out-Null
    }

    return $restartTriggerFiles.ToArray()
}



function Get-DelegatedRoutingSummaryLines {
    param(
        [pscustomobject]$RoutingPlan,
        [System.Collections.IDictionary]$SquadModelOverrides
    )

    $lines = New-Object System.Collections.Generic.List[string]
    foreach ($roleEntry in $RoutingPlan.roles.GetEnumerator()) {
        $modelId = if ($SquadModelOverrides.Contains($roleEntry.Key)) { [string]$SquadModelOverrides[$roleEntry.Key] } else { '(platform default)' }
        $status = if ([string]::IsNullOrWhiteSpace($roleEntry.Value.fallback_reason)) { 'honored' } else { 'fell-back' }
        $fallbackReason = if ([string]::IsNullOrWhiteSpace($roleEntry.Value.fallback_reason)) { '(none)' } else { Get-DecisionLedgerSingleLine -Value ([string]$roleEntry.Value.fallback_reason) }
        $lines.Add(("  - {0} | requested={1} | actual={2} | model={3} | status={4} | fallback={5}" -f $roleEntry.Value.role, $roleEntry.Value.requested_agent, $roleEntry.Value.effective_agent, $modelId, $status, $fallbackReason)) | Out-Null
    }

    return $lines.ToArray()
}

function Write-DelegatedRoutingLedgerEntries {
    param(
        [string]$ResolvedProjectPath,
        [pscustomobject]$RoutingPlan,
        [System.Collections.IDictionary]$SquadModelOverrides
    )

    $hasDelegatedAssignment = $false
    foreach ($roleEntry in $RoutingPlan.roles.GetEnumerator()) {
        if ($roleEntry.Value.delegated -or -not [string]::IsNullOrWhiteSpace($roleEntry.Value.fallback_reason)) {
            $hasDelegatedAssignment = $true
            break
        }
    }

    if (-not $hasDelegatedAssignment) {
        return
    }

    $ledgerLines = @(
        "- **Enabled Agents**: $(@($RoutingPlan.enabled_agents) -join ', ')"
        "- **Independent Oversight Active**: $($RoutingPlan.independent_oversight_active)"
        '- **Roles**:'
    ) + (Get-DelegatedRoutingSummaryLines -RoutingPlan $RoutingPlan -SquadModelOverrides $SquadModelOverrides)

    Add-DecisionsLedgerEntry -ProjectRoot $ResolvedProjectPath -Title 'Delegated routing plan' -Lines $ledgerLines | Out-Null

    foreach ($roleEntry in $RoutingPlan.roles.GetEnumerator()) {
        if (-not $roleEntry.Value.delegated -and [string]::IsNullOrWhiteSpace($roleEntry.Value.fallback_reason)) {
            continue
        }

        $modelId = if ($SquadModelOverrides.Contains($roleEntry.Key)) { [string]$SquadModelOverrides[$roleEntry.Key] } else { '(platform default)' }
        $status = if ([string]::IsNullOrWhiteSpace($roleEntry.Value.fallback_reason)) { 'honored' } else { 'fell-back' }
        $fallbackReason = if ([string]::IsNullOrWhiteSpace($roleEntry.Value.fallback_reason)) { '(none)' } else { Get-DecisionLedgerSingleLine -Value ([string]$roleEntry.Value.fallback_reason) }

        Add-StructuredDecisionsLedgerEntry -ProjectRoot $ResolvedProjectPath -Title ("Routing evidence: {0}" -f $roleEntry.Value.role) -Type 'routing-evidence' -AffectedRequirement 'delegated-lifecycle routing policy' -NextAction 'none' -Rationale ("Delegated lifecycle routing was applied for role '{0}'." -f $roleEntry.Value.role) -DetailLines @(
            ('- **Routing Evidence**: {0} | requested={1} | actual={2} | model={3} | status={4} | fallback={5}' -f $roleEntry.Value.role, $roleEntry.Value.requested_agent, $roleEntry.Value.effective_agent, $modelId, $status, $fallbackReason)
        ) | Out-Null
    }
}

function Get-StartSummaryContent {
    param(
        [string]$ResolvedProjectPath,
        [string]$Mode,
        [string]$FeatureRequest,
        [string]$ResolvedFeaturePath,
        [string]$ApprovalMode,
        [string]$LaunchMode,
        [bool]$UseAutopilot,
        [pscustomobject]$ProjectState,
        [AllowNull()][pscustomobject]$BrownfieldDiscovery,
        [pscustomobject]$DeliveryGuidance,
        [pscustomobject]$RoutingPlan,
        [System.Collections.IDictionary]$SquadModelOverrides,
        [string]$ApprovalOperatorNote,
        [AllowNull()][pscustomobject]$RecoverySession
    )

    $summaryLines = New-Object System.Collections.Generic.List[string]
    $summaryLines.Add('# Specrew Start Summary') | Out-Null
    $summaryLines.Add('') | Out-Null
    $summaryLines.Add(("## Session")) | Out-Null
    $summaryLines.Add(("- **Mode**: {0}" -f $Mode)) | Out-Null
    $summaryLines.Add(("- **Project State**: {0}" -f $ProjectState.state)) | Out-Null
    $summaryLines.Add(("- **Feature Request**: {0}" -f $(if ([string]::IsNullOrWhiteSpace($FeatureRequest)) { '(none provided)' } else { $FeatureRequest }))) | Out-Null
    $summaryLines.Add(("- **Active Feature Path**: {0}" -f $(if ([string]::IsNullOrWhiteSpace($ResolvedFeaturePath)) { '(create or resolve during lifecycle)' } else { Get-DisplayPathFromProjectRoot -ResolvedProjectPath $ResolvedProjectPath -Path $ResolvedFeaturePath }))) | Out-Null
    $summaryLines.Add('') | Out-Null
    
    # Feature 049 Iteration 003 (FR-026) + Iteration 005 (FR-032/FR-038): current-user Crew Interaction Profile.
    # This is soft, current-user collaboration guidance for all agents — not shared project truth.
    $userProfile = Get-UserProfile
    if ($null -ne $userProfile) {
        $summaryLines.Add('## Crew Interaction Profile (current user)') | Out-Null
        $profileSummary = Show-UserProfileSummary -Profile $userProfile
        foreach ($line in $profileSummary -split "`n") {
            if (-not [string]::IsNullOrWhiteSpace($line)) {
                $summaryLines.Add($line) | Out-Null
            }
        }
        $summaryLines.Add('') | Out-Null
    }
    
    $summaryLines.Add('## Launch Contract') | Out-Null
    $summaryLines.Add(("- **Approval Mode**: {0}" -f $ApprovalMode)) | Out-Null
    $summaryLines.Add(("- **Launch Mode**: {0}" -f $LaunchMode)) | Out-Null
    $summaryLines.Add(("- **Host Autopilot** (Copilot --autopilot / Codex --dangerously-bypass-approvals-and-sandbox; Claude has no equivalent): {0}" -f $UseAutopilot)) | Out-Null
    $summaryLines.Add(("- **Operator Note**: {0}" -f $ApprovalOperatorNote)) | Out-Null
    $summaryLines.Add('') | Out-Null
    if ($null -ne $RecoverySession) {
        $summaryLines.Add('## Recovery') | Out-Null
        $summaryLines.Add(("- **Entry Mode**: {0}" -f $RecoverySession.entry_mode)) | Out-Null
        $summaryLines.Add(("- **Selected Choice**: {0}" -f $(if ($RecoverySession.selected_choice) { $RecoverySession.selected_choice } else { '(none)' }))) | Out-Null
        $summaryLines.Add(("- **Bypass Gate**: {0}" -f $RecoverySession.bypass_gate)) | Out-Null
        $summaryLines.Add(("- **Approval Mode Changed**: {0}" -f $RecoverySession.approval_mode_changed)) | Out-Null
        $summaryLines.Add(("- **Next Action**: {0}" -f $RecoverySession.next_action_message)) | Out-Null
        $summaryLines.Add('') | Out-Null
    }
    $summaryLines.Add('## Human Gates') | Out-Null
    $summaryLines.Add('- Clarify is mandatory for newly generated specs unless a concrete skip rationale is recorded first.') | Out-Null
    $summaryLines.Add('- After spec + clarify, Squad presents the final team and asks for explicit implementation approval.') | Out-Null
    $summaryLines.Add('- Review/closure use a no-gap policy: known gaps are fixed now or explicitly deferred with human approval and recorded in artifacts.') | Out-Null
    $summaryLines.Add('- End-of-run handoff includes a developer-facing implementation briefing.') | Out-Null
    $summaryLines.Add('') | Out-Null
    $summaryLines.Add('## Delegated Routing') | Out-Null
    $summaryLines.Add(("- **Enabled Agents**: {0}" -f $(@($RoutingPlan.enabled_agents) -join ', '))) | Out-Null
    $summaryLines.Add(("- **Independent Oversight Active**: {0}" -f $RoutingPlan.independent_oversight_active)) | Out-Null
    foreach ($line in Get-DelegatedRoutingSummaryLines -RoutingPlan $RoutingPlan -SquadModelOverrides $SquadModelOverrides) {
        $summaryLines.Add($line) | Out-Null
    }

    if ($null -ne $BrownfieldDiscovery) {
        $summaryLines.Add('') | Out-Null
        $summaryLines.Add('## Brownfield Discovery') | Out-Null
        $technologies = @($BrownfieldDiscovery.technologies | ForEach-Object { $_.name })
        $summaryLines.Add(("- **Technologies**: {0}" -f $(if ($technologies.Count -gt 0) { $technologies -join ', ' } else { '(none inferred)' }))) | Out-Null
        $summaryLines.Add(("- **Domain Signals**: {0}" -f $(if (@($BrownfieldDiscovery.domain_signals).Count -gt 0) { @($BrownfieldDiscovery.domain_signals) -join ', ' } else { '(none inferred)' }))) | Out-Null
    }

    $qualityNames = @($DeliveryGuidance.quality_attributes | ForEach-Object { $_.name })
    $summaryLines.Add('') | Out-Null
    $summaryLines.Add('## Quality Focus') | Out-Null
    $summaryLines.Add(("- **Applicable Attributes**: {0}" -f $(if ($qualityNames.Count -gt 0) { $qualityNames -join ', ' } else { '(none inferred)' }))) | Out-Null

    return (($summaryLines -join [Environment]::NewLine).TrimEnd() + [Environment]::NewLine)
}

function Save-StartArtifacts {
    param(
        [string]$ResolvedProjectPath,
        [string]$PromptContent,
        [string]$Mode,
        [string]$FeatureRequest,
        [string]$ResolvedFeaturePath,
        [string]$Agent,
        [string]$ApprovalMode,
        [pscustomobject]$TeamRoster,
        [pscustomobject]$RoutingPlan,
        [System.Collections.IDictionary]$SquadModelOverrides,
        [string]$LaunchMode,
        [bool]$UseAutopilot,
        [pscustomobject]$ProjectState,
        [AllowNull()][pscustomobject]$BrownfieldDiscovery,
        [pscustomobject]$DeliveryGuidance,
        [string]$ApprovalOperatorNote,
        [AllowNull()][pscustomobject]$SessionState,
        [AllowNull()][pscustomobject]$RecoverySession,
        [string]$PostRestartDirective = '',
        [bool]$BypassBoundaryEnforcement = $false,
        [AllowNull()][string]$BoundaryBypassReason,
        [AllowNull()][string]$SelectedHost,
        [AllowNull()][string]$CrewRuntimeStatus,
        [AllowNull()][string]$RuntimeClass,
        [AllowNull()][string]$SpecrewRuntimeVersion,
        [AllowNull()][System.Collections.IDictionary]$AvailableHostsMap,
        [AllowNull()][string]$HostResolution
    )

    $specrewRoot = Join-Path $ResolvedProjectPath '.specrew'
    $promptPath = Join-Path $specrewRoot 'last-start-prompt.md'
    $contextPath = Join-Path $specrewRoot 'start-context.json'
    $summaryPath = Join-Path $specrewRoot 'start-summary.md'
    $existingStartContextState = Get-SpecrewStartContextState -ProjectRoot $ResolvedProjectPath
    $existingBoundaryEnforcement = if ($existingStartContextState.Context.Contains('boundary_enforcement')) { $existingStartContextState.Context['boundary_enforcement'] } else { $null }
    $resolvedBoundaryPolicyClasses = Get-SpecrewBoundaryPolicyClassMap -ProjectRoot $ResolvedProjectPath

    # Get current HEAD for baseline tracking
    $currentHead = $null
    try {
        $currentHead = & git -C $ResolvedProjectPath rev-parse HEAD 2>&1
        if ($LASTEXITCODE -ne 0) {
            $currentHead = $null
        }
    }
    catch {
        $currentHead = $null
    }

    # Get baseline commit and check for session-loaded file changes
    $baselineCommit = Get-BaselineCommitHash -ResolvedProjectPath $ResolvedProjectPath
    $changedFiles = @(Test-SessionLoadedFilesChanged -ResolvedProjectPath $ResolvedProjectPath -BaselineCommitHash $baselineCommit)
    $startWrittenFiles = @{}
    try {
        $startWrittenFiles = Read-SpecrewStartWrittenFilesRecord -ProjectPath $ResolvedProjectPath
    }
    catch {
        Write-Verbose ("Start-written files record not read: {0}" -f $_.Exception.Message)
    }
    $restartTriggerFiles = @(Get-RestartTriggerFiles -ResolvedProjectPath $ResolvedProjectPath -BaselineCommitHash $baselineCommit -ChangedFiles $changedFiles -StartWrittenFiles $startWrittenFiles)
    $hasChanges = ($restartTriggerFiles.Count -gt 0)
    $templateRefreshArtifacts = @(Get-UnresolvedTemplateRefreshArtifacts -ResolvedProjectPath $ResolvedProjectPath)

    # Build frontmatter with baseline hash and changed files visibility
    $frontmatterLines = @('---')
    if ($null -ne $currentHead -and $currentHead -match '^[0-9a-f]{40}$') {
        $frontmatterLines += "baseline_commit_hash: $currentHead"
    }
    else {
        # FR-013 greenfield guidance: a repo with no resolvable git HEAD (no commit yet) has
        # no commit to anchor a baseline. Preserve the Feature-029 zero-commit fail-safe -- do
        # NOT stamp a baseline and do NOT create a commit on the user's behalf -- and instead
        # nudge the user to establish history so governance can anchor a baseline themselves.
        Write-Warning 'No baseline commit yet: this project has no resolvable git HEAD. Make an initial commit (for example: `git add -A; git commit -m "chore: initial commit"`) so Specrew can anchor a baseline commit for change detection.'
    }
    if ($null -ne $SessionState) {
        $frontmatterLines += ('session_state_active: {0}' -f $SessionState.active)
        $frontmatterLines += ('session_state_boundary: {0}' -f $SessionState.boundary_type)
        $frontmatterLines += ('session_state_feature: {0}' -f $(if ($SessionState.feature_ref) { $SessionState.feature_ref } else { '(none)' }))
        $frontmatterLines += ('session_state_feature_path: {0}' -f $(if ($SessionState.feature_path) { $SessionState.feature_path } else { '(none)' }))
        $frontmatterLines += ('session_state_iteration: {0}' -f $(if ($SessionState.iteration_number) { $SessionState.iteration_number } else { '(none)' }))
        $frontmatterLines += ('session_state_task: {0}' -f $(if ($SessionState.task_id) { $SessionState.task_id } else { '(none)' }))
        $frontmatterLines += ('session_state_auth_commit: {0}' -f $(if ($SessionState.auth_commit_hash) { $SessionState.auth_commit_hash } else { '(none)' }))
        $frontmatterLines += ('session_state_recorded_at: {0}' -f $SessionState.recorded_at)
    }
    if ($hasChanges) {
        $frontmatterLines += 'session_loaded_files_changed:'
        foreach ($file in $restartTriggerFiles) {
            $frontmatterLines += "  - $file"
        }
    }
    $frontmatterLines += '---'
    $frontmatterBlock = ($frontmatterLines -join [Environment]::NewLine)

    # Build directive blocks
    $directiveBlocks = @()

    # Prepend custom post-restart directive if provided
    if (-not [string]::IsNullOrWhiteSpace($PostRestartDirective)) {
        $directiveBlocks += @"

## Post-Restart Directive

$PostRestartDirective
"@
    }

    if ($BypassBoundaryEnforcement) {
        $directiveBlocks += @"

## Boundary Enforcement Bypass

[BYPASS ACTIVE] Boundary enforcement is bypassed for this session.
Reason: $BoundaryBypassReason
"@
    }

    $recoveryPromptBlock = Get-CoordinatorRecoveryPromptBlock -RecoverySession $RecoverySession
    if (-not [string]::IsNullOrWhiteSpace($recoveryPromptBlock)) {
        $directiveBlocks += ([Environment]::NewLine + $recoveryPromptBlock)
    }

    # Inject pause-and-confirm directive if session-loaded files changed
    if ($hasChanges) {
        $fileListFormatted = ($restartTriggerFiles | ForEach-Object { "- $_" }) -join [Environment]::NewLine
        $directiveBlocks += @"

## PAUSE-AND-CONFIRM: Session-Loaded Files Changed

**Session-loaded files have changed since the last run.** Review the changes below and provide any additional context or directives before continuing.

### Changed Files

$fileListFormatted

**What to do next:**
- Type **CONFIRM** to continue with the lifecycle as planned
- OR provide a directive to adjust the approach (e.g., "Skip iteration planning and go directly to implementation")
- OR provide context about the changes (e.g., "The agent charter was updated to improve escalation handling")
"@
    }

    if ($templateRefreshArtifacts.Count -gt 0) {
        $artifactListFormatted = ($templateRefreshArtifacts | ForEach-Object { "- $($_.RelativePath)" }) -join [Environment]::NewLine
        $directiveBlocks += @"

## ACTION REQUIRED: Unresolved Template Refresh Artifacts

specrew update left $($templateRefreshArtifacts.Count) unresolved template-refresh artifact(s). Review these before continuing:

$artifactListFormatted

- For .conflict artifacts, guide the user through accept-new, keep-user, or manual-resolve.
- For .deletion artifacts, review whether the preserved project file should be kept, archived, or removed manually.
"@
    }

    # Combine all parts: frontmatter + directives + original prompt
    $promptContentWithFrontmatter = $frontmatterBlock + [Environment]::NewLine + ($directiveBlocks -join '') + [Environment]::NewLine + $PromptContent

    Write-Utf8FileAtomic -Path $promptPath -Content $promptContentWithFrontmatter

    $context = [ordered]@{
        schema           = if ($null -ne $existingBoundaryEnforcement) { 'v2' } else { 'v1' }
        mode             = $Mode
        feature_request  = $FeatureRequest
        feature_path     = $ResolvedFeaturePath
        agent            = $Agent
        approval_mode    = $ApprovalMode
        launch_mode      = $LaunchMode
        copilot_autopilot = $UseAutopilot
        project_state    = $ProjectState
        brownfield_discovery = $BrownfieldDiscovery
        delivery_guidance = $DeliveryGuidance
        team_roster      = $TeamRoster
        delegated_routing = $RoutingPlan
        delegated_routing_evidence = [ordered]@{
            ledger_path     = '.squad\decisions.md'
            required_fields = @('role_or_work_item', 'requested_agent', 'actual_agent', 'model_id', 'status', 'fallback_reason')
        }
        session_state    = if ($null -ne $SessionState) {
            [ordered]@{
                active           = ($SessionState.active -eq 'true')
                boundary_type    = $SessionState.boundary_type
                feature_ref      = $SessionState.feature_ref
                feature_path     = $SessionState.feature_path
                iteration_number = $SessionState.iteration_number
                task_id          = $SessionState.task_id
                auth_commit_hash = $SessionState.auth_commit_hash
                recorded_at      = $SessionState.recorded_at
            }
        }
        else {
            $null
        }
        recovery_session = if ($null -ne $RecoverySession) {
            [ordered]@{
                entry_mode            = $RecoverySession.entry_mode
                stale_reasons         = @($RecoverySession.stale_reasons)
                choice_set            = @($RecoverySession.choice_set)
                selected_choice       = $RecoverySession.selected_choice
                bypass_gate           = $RecoverySession.bypass_gate
                approval_mode_changed = $RecoverySession.approval_mode_changed
                next_action_message   = $RecoverySession.next_action_message
            }
        }
        else {
            $null
        }
        squad_model_overrides = $SquadModelOverrides
        prompt_path      = $promptPath
        summary_path     = $summaryPath
        generated_at_utc = [DateTime]::UtcNow.ToString('o')
        # F-040: per-host launch metadata (FR-006)
        specrew_version  = if ([string]::IsNullOrWhiteSpace($SpecrewRuntimeVersion)) { $null } else { $SpecrewRuntimeVersion }
        selected_host    = if ([string]::IsNullOrWhiteSpace($SelectedHost)) { 'copilot' } else { $SelectedHost.ToLowerInvariant() }
        available_hosts  = if ($null -ne $AvailableHostsMap) {
            $hostsOrdered = [ordered]@{}
            foreach ($key in $AvailableHostsMap.Keys) { $hostsOrdered[$key] = [bool]$AvailableHostsMap[$key] }
            $hostsOrdered
        }
        else {
            $null
        }
        crew_runtime_status = if ([string]::IsNullOrWhiteSpace($CrewRuntimeStatus)) { 'bootstrap_only' } else { $CrewRuntimeStatus }
        runtime_class = if ([string]::IsNullOrWhiteSpace($RuntimeClass)) { 'non-Squad' } else { $RuntimeClass }
        # F-043 FR-012: record HOW the host was resolved + the alternatives at probe time
        host_resolution = if (-not [string]::IsNullOrWhiteSpace($HostResolution)) { $HostResolution } else { $null }
    }

    # Feature 049 Iteration 003 (FR-026) + Iteration 005 (FR-038/FR-040): surface the resolved
    # current-user Crew Interaction Profile as SOFT runtime guidance, explicitly not shared project
    # truth, and applied hard only inside /speckit.specify. Stable persisted keys + persona IDs preserved.
    $userProfile = Get-UserProfile
    if ($null -ne $userProfile) {
        $context['user_profile'] = New-CrewInteractionProfileSessionContext -Profile $userProfile
    }

    if ($null -ne $existingBoundaryEnforcement) {
        $boundaryEnforcementForContext = [ordered]@{}
        $existingBoundaryMap = if ($existingBoundaryEnforcement -is [System.Collections.IDictionary]) {
            $existingBoundaryEnforcement
        }
        else {
            $existingBoundaryEnforcement | ConvertTo-Json -Depth 12 | ConvertFrom-Json -AsHashtable -Depth 12
        }

        foreach ($entry in $existingBoundaryMap.GetEnumerator()) {
            $boundaryEnforcementForContext[$entry.Key] = $entry.Value
        }
        $boundaryEnforcementForContext['policy_classes'] = $resolvedBoundaryPolicyClasses
        $context['boundary_enforcement'] = $boundaryEnforcementForContext
    }

    $context = $context | ConvertTo-Json -Depth 12

    Write-Utf8FileAtomic -Path $contextPath -Content $context
    Write-Utf8FileAtomic -Path $summaryPath -Content (Get-StartSummaryContent `
            -ResolvedProjectPath $ResolvedProjectPath `
            -Mode $Mode `
            -FeatureRequest $FeatureRequest `
            -ResolvedFeaturePath $ResolvedFeaturePath `
            -ApprovalMode $ApprovalMode `
            -LaunchMode $LaunchMode `
            -UseAutopilot $UseAutopilot `
            -ProjectState $ProjectState `
            -BrownfieldDiscovery $BrownfieldDiscovery `
            -DeliveryGuidance $DeliveryGuidance `
            -RoutingPlan $RoutingPlan `
            -SquadModelOverrides $SquadModelOverrides `
            -ApprovalOperatorNote $ApprovalOperatorNote `
            -RecoverySession $RecoverySession)

    # Bootstrap boundary_enforcement on every start (Fix following F-040 calc-v2 dogfooding 2026-05-23).
    # Previously this was gated on $SessionState -ne $null, which meant greenfield-new projects never
    # got the boundary_enforcement block written. Any subsequent Test-SpecrewBoundaryAuthorization call
    # then threw "Boundary enforcement state is missing from '<context>'. Run the migration flow from
    # specrew start before crossing '<boundary>'." — even though the user HAD run specrew start.
    $effectiveBoundaryEnforcement = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ResolvedProjectPath
    if ($effectiveBoundaryEnforcement.NeedsMigration) {
        $boundaryTypeForInit = if ($null -ne $SessionState) { $SessionState.boundary_type } else { $null }
        Initialize-SpecrewBoundaryEnforcementState -ProjectRoot $ResolvedProjectPath -CurrentBoundary $boundaryTypeForInit | Out-Null
        if ($null -ne $SessionState) {
            # Real schema-migration from a session that pre-dates schema v2 — record it in the ledger.
            Add-SpecrewBoundaryEnforcementLedgerEntry -ProjectRoot $ResolvedProjectPath -Boundary $SessionState.boundary_type -EnforcementAction 'migration' -CurrentBoundary $SessionState.boundary_type -RequestedBoundary $null -LaunchMode $LaunchMode -Reason 'Migrated start-context.json to schema v2 boundary_enforcement state.'
        }
        # Greenfield-new: no migration ledger entry needed — the block is being written for the
        # first time in a brand-new project, which is normal lifecycle initialization, not a fix-up.
    }

    if ($BypassBoundaryEnforcement) {
        $runtimeContextState = Get-SpecrewStartContextState -ProjectRoot $ResolvedProjectPath
        $runtimeSessionId = if ($runtimeContextState.Context.Contains('generated_at_utc')) { [string]$runtimeContextState.Context['generated_at_utc'] } else { [guid]::NewGuid().ToString() }
        Add-SpecrewBoundaryBypassRecord -ProjectRoot $ResolvedProjectPath -SessionId $runtimeSessionId -Reason $BoundaryBypassReason -Boundary $(if ($null -ne $SessionState) { $SessionState.boundary_type } else { $null }) -LaunchMode $LaunchMode -AgentResponseSnippet '[BYPASS ACTIVE] specrew start session bootstrap' -AuthCommitHash $(if ($null -ne $SessionState) { $SessionState.auth_commit_hash } else { $null }) | Out-Null
        Add-SpecrewBoundaryEnforcementLedgerEntry -ProjectRoot $ResolvedProjectPath -Boundary $(if ($null -ne $SessionState) { $SessionState.boundary_type } else { 'before-implement' }) -EnforcementAction 'bypassed' -CurrentBoundary $(if ($null -ne $SessionState) { $SessionState.boundary_type } else { $null }) -RequestedBoundary $(if ($null -ne $SessionState) { $SessionState.boundary_type } else { $null }) -LaunchMode $LaunchMode -AgentResponseSnippet '[BYPASS ACTIVE] specrew start session bootstrap' -Reason $BoundaryBypassReason
    }

    return [pscustomobject]@{
        PromptPath               = $promptPath
        ContextPath              = $contextPath
        SummaryPath              = $summaryPath
        TemplateRefreshArtifacts = $templateRefreshArtifacts
    }
}

function Get-DisplayRelativePath {
    param(
        [string]$ProjectRoot,
        [string]$ResolvedPath
    )

    $trimmedProjectRoot = $ProjectRoot.TrimEnd('\', '/')
    if ($ResolvedPath.StartsWith($trimmedProjectRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
        $relativePath = $ResolvedPath.Substring($trimmedProjectRoot.Length).TrimStart('\', '/')
        if (-not [string]::IsNullOrWhiteSpace($relativePath)) {
            return $relativePath
        }
    }

    return $ResolvedPath
}

function Get-DisplayPathFromProjectRoot {
    param(
        [string]$ResolvedProjectPath,
        [string]$Path
    )

    $projectRoot = [System.IO.Path]::GetFullPath($ResolvedProjectPath)
    $resolvedPath = [System.IO.Path]::GetFullPath($Path)
    return Get-DisplayRelativePath -ProjectRoot $projectRoot -ResolvedPath $resolvedPath
}

function Get-HostBootstrapInput {
    param(
        [string]$ResolvedProjectPath,
        [string]$PromptPath,
        [string]$ContextPath,
        [bool]$RequireInteractiveIntake
    )

    $promptDisplayPath = Get-DisplayPathFromProjectRoot -ResolvedProjectPath $ResolvedProjectPath -Path $PromptPath
    $contextDisplayPath = Get-DisplayPathFromProjectRoot -ResolvedProjectPath $ResolvedProjectPath -Path $ContextPath
    $lines = @(
        "Read '$promptDisplayPath' and '$contextDisplayPath' from the project root before doing anything else."
        "Treat '$promptDisplayPath' as the authoritative Specrew handoff and '$contextDisplayPath' as the current lifecycle state."
    )

    if ($RequireInteractiveIntake) {
        $lines += "If intake is still unresolved after reading those files, ask the next intake question and wait for the human developer's answer before invoking any Speckit lifecycle agent or command, skipping clarify, or guessing missing scope."
    }
    else {
        $lines += "After reading those files, follow the lifecycle exactly as directed by the handoff and do not bypass required clarify or governance gates."
    }

    return $lines -join ' '
}

function Get-SpecrewHostLaunchInvocation {
    <#
    .SYNOPSIS
    Build the per-host launch invocation (Binary + Args) for the selected host — registry-driven (Phase C refactor).
    Per F-040 research.md Task 1 (verified per-host CLI surfaces).

    .DESCRIPTION
    Delegates to hosts/<kind>/handlers.ps1 New-<Kind>LaunchInvocation via Invoke-HostHandler.
    Adding a new host = creating hosts/<kind>/ — no edits to this function. The ValidateSet
    accepts every registered host kind; the legacy 3-host limitation is removed.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('copilot', 'claude', 'codex', 'antigravity', 'cursor')]
        [string]$HostKind,

        [Parameter(Mandatory = $true)]
        [string]$ResolvedProjectPath,

        [Parameter(Mandatory = $true)]
        [string]$BootstrapPrompt,

        [Parameter(Mandatory = $true)]
        [string]$Agent,

        [bool]$AllowAll = $false,

        [bool]$UseAutopilot = $false,

        [bool]$UseRemote = $false
    )

    return Invoke-HostHandler -Kind $HostKind -ContractFunction NewLaunchInvocation -Arguments @{
        ProjectPath  = $ResolvedProjectPath
        Prompt       = $BootstrapPrompt
        Agent        = $Agent
        AllowAll     = $AllowAll
        UseAutopilot = $UseAutopilot
        UseRemote    = $UseRemote
    }
}

function Get-ManualLaunchCommand {
    <#
    .SYNOPSIS
    Generate a printable, host-aware manual launch command string.
    Name retained for back-compat — covers all hosts now.
    #>
    param(
        [string]$ResolvedProjectPath,
        [string]$PromptPath,
        [string]$ContextPath,
        [string]$Agent,
        [bool]$AllowAll,
        [bool]$UseAutopilot,
        [bool]$RequireInteractiveIntake,
        [string]$HostKind = 'copilot'
    )

    $bootstrapInput = Get-HostBootstrapInput -ResolvedProjectPath $ResolvedProjectPath -PromptPath $PromptPath -ContextPath $ContextPath -RequireInteractiveIntake $RequireInteractiveIntake

    $invocation = Get-SpecrewHostLaunchInvocation `
        -HostKind $HostKind `
        -ResolvedProjectPath $ResolvedProjectPath `
        -BootstrapPrompt $bootstrapInput `
        -Agent $Agent `
        -AllowAll $AllowAll `
        -UseAutopilot $UseAutopilot

    $binary = Get-SpecrewHostBinary -HostKind $HostKind
    # Quote every arg whose preceding token introduces a value (`--agent`, `--add-dir`, `-i`, `-p`, `--cd`).
    # Flag tokens (start with `-`) stay unquoted; value tokens stay quoted for unambiguous copy-paste.
    $quotedArgs = @()
    $argList = @($invocation.Args)
    for ($i = 0; $i -lt $argList.Count; $i++) {
        $arg = $argList[$i]
        if ($arg.StartsWith('-')) {
            $quotedArgs += $arg
        }
        else {
            $quotedArgs += "'" + $arg.Replace("'", "''") + "'"
        }
    }
    return "$binary $($quotedArgs -join ' ')"
}

function Get-AllowAllRuntimePlan {
    param([bool]$AllowAll)

    return [pscustomobject]@{
        PassAllowAll        = $AllowAll
        ApprovalMode        = if ($AllowAll) { 'allow-all' } else { 'prompt-approvals' }
        DisplayMode         = if ($AllowAll) { 'allow-all' } else { 'prompt-approvals' }
        SuppressionNote     = $null
        ApprovalOperatorNote = if ($AllowAll) {
            'allow-all controls tool-call approval only; it does not bypass lifecycle boundary approval.'
        }
        else {
            'prompt-approvals keeps the host CLI permission prompts interactive throughout the session.'
        }
    }
}

function Get-SpecrewCrewRuntimeStatusForLaunch {
    param(
        [string]$SelectedHost,
        [string]$Agent
    )

    if ((-not [string]::IsNullOrWhiteSpace($SelectedHost)) -and
        $SelectedHost.ToLowerInvariant() -eq 'copilot' -and
        (-not [string]::IsNullOrWhiteSpace($Agent)) -and
        $Agent.ToLowerInvariant() -eq 'squad') {
        return 'squad-runtime'
    }

    return 'bootstrap_only'
}

function Start-HostSession {
    <#
    .SYNOPSIS
    Launch the selected host (copilot/claude/codex) with Specrew's bootstrap context.
    Per F-040: dispatcher uses Get-SpecrewHostLaunchInvocation to build per-host argv.
    Name retained for back-compat — handles all three hosts now.
    #>
    param(
        [string]$ResolvedProjectPath,
        [string]$PromptPath,
        [string]$ContextPath,
        [string]$Agent,
        [bool]$AllowAll,
        [bool]$SameWindow,
        [bool]$UseAutopilot,
        [bool]$RequireInteractiveIntake,
        [string]$HostKind = 'copilot'
    )

    $hostBinary = Get-SpecrewHostBinary -HostKind $HostKind
    $hostCommand = Get-Command $hostBinary -ErrorAction SilentlyContinue
    if (-not $hostCommand) {
        return $false
    }

    $bootstrapInput = Get-HostBootstrapInput -ResolvedProjectPath $ResolvedProjectPath -PromptPath $PromptPath -ContextPath $ContextPath -RequireInteractiveIntake $RequireInteractiveIntake

    $invocation = Get-SpecrewHostLaunchInvocation `
        -HostKind $HostKind `
        -ResolvedProjectPath $ResolvedProjectPath `
        -BootstrapPrompt $bootstrapInput `
        -Agent $Agent `
        -AllowAll $AllowAll `
        -UseAutopilot $UseAutopilot

    foreach ($notice in $invocation.Notices) {
        if (-not [string]::IsNullOrWhiteSpace($notice)) {
            Write-Info ("[host-flag] {0}" -f $notice)
        }
    }

    $launchArgs = @($invocation.Args)
    $resolvedBinary = $invocation.Binary

    if ($IsWindows) {
        $quotedProjectPath = $ResolvedProjectPath.Replace("'", "''")
        $quotedBinary = $resolvedBinary.Replace("'", "''")
        $launchArgsLiteral = ($launchArgs | ForEach-Object {
            "'" + ($_.ToString().Replace("'", "''")) + "'"
        }) -join ', '
        $launchScript = @'
Set-Location -LiteralPath '{0}'
$launchArgs = @({1})
& '{2}' @launchArgs
'@ -f $quotedProjectPath, $launchArgsLiteral, $quotedBinary

        if ($SameWindow) {
            $process = Start-Process -FilePath 'pwsh' -ArgumentList @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', $launchScript) -WorkingDirectory $ResolvedProjectPath -NoNewWindow -PassThru -Wait
            return ($null -ne $process -and $process.ExitCode -eq 0)
        }

        Start-Process -FilePath 'pwsh' -ArgumentList @('-NoLogo', '-NoExit', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', $launchScript) -WorkingDirectory $ResolvedProjectPath | Out-Null
        return $true
    }

    # Linux/macOS: defer the actual launch to the Specrew module function so
    # it happens in PowerShell FUNCTION context (which preserves TTY on Linux)
    # instead of SCRIPT context (which strips TTY for native command children).
    # Mechanism unchanged from pre-F-040; only the args list is now per-host.
    $deferredLaunchPath = $env:SPECREW_DEFERRED_LAUNCH_FILE
    if ([string]::IsNullOrWhiteSpace($deferredLaunchPath)) {
        # Direct script invocation (not via the module proxy). Fall back to
        # in-script launch — TUI won't render but the command will run.
        Push-Location -LiteralPath $ResolvedProjectPath
        try {
            & $resolvedBinary @launchArgs
            return $true
        }
        finally {
            Pop-Location
        }
    }

    $launchInfo = [pscustomobject]@{
        CopilotPath      = $resolvedBinary
        CopilotArgs      = @($launchArgs)
        WorkingDirectory = $ResolvedProjectPath
        HostKind         = $HostKind.ToLowerInvariant()
    }
    $launchInfo | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $deferredLaunchPath -Encoding UTF8
    return $true
}

if ($Help) {
    Show-Usage
    exit 0
}

$resolvedProjectPath = Resolve-ProjectPath -Path $ProjectPath

if (-not (Test-Path -LiteralPath $resolvedProjectPath -PathType Container)) {
    Write-Error-Message "Project path does not exist: $resolvedProjectPath"
    exit 1
}

$requiredBootstrapPaths = @(
    '.specrew\config.yml',
    '.specify',
    '.squad',
    '.github\agents\squad.agent.md'
)

$missingBootstrapPaths = @(
    foreach ($relativePath in $requiredBootstrapPaths) {
        if (-not (Test-BootstrapSurface -Root $resolvedProjectPath -RelativePath $relativePath)) {
            $relativePath
        }
    }
)

if ($missingBootstrapPaths.Count -gt 0) {
    Write-Error-Message "Project is not fully bootstrapped for Specrew start."
    Write-Error-Message ("Missing required paths: {0}" -f ($missingBootstrapPaths -join ', '))
    Write-Error-Message "Run 'specrew init' first."
    exit 1
}

# F-206 T020 (FR-003, D5-a) and round 1 F5: each of start's writing steps records the session-loaded files it
# creates or repairs, in a region of its own (this heal, the skill catalog repair, the crew runtime sync), so nothing a
# user or another tool changes while start waits on a prompt between them is recorded as Specrew's. Fail-open.
$startWrittenGlobs = @(Get-SessionLoadedPaths)

# F-184 iter-002 (T003, FR-016): heal/refresh the coordinator instruction section in each
# supported host's InstructionsFile (idempotent backstop; init/update are the primary deploy
# path). Fail-open + silent: never fails `specrew start`.
$healRegion = Start-SpecrewStartWrittenRegion -ProjectPath $resolvedProjectPath -Globs $startWrittenGlobs
try {
    . (Join-Path $PSScriptRoot 'internal\instruction-deploy.ps1')
    $null = @(Invoke-SpecrewInstructionDeployment -ProjectPath $resolvedProjectPath)
}
catch {
    Write-Verbose ("Coordinator-instruction heal skipped: {0}" -f $_.Exception.Message)
}
Complete-SpecrewStartWrittenRegion -ProjectPath $resolvedProjectPath -Globs $startWrittenGlobs -Before $healRegion

# Feature 049 Iteration 003: User profile first-run check (FR-023, FR-024, FR-026)
# Check for user profile and prompt on first run
if (-not (Test-UserProfileExists)) {
    Write-Host ""
    Write-Host "First-time setup: Configuring your Crew Interaction Profile..." -ForegroundColor Cyan
    Write-Host ""
    
    $expertiseDials = Invoke-FirstRunExpertisePrompt -NonInteractive:([Console]::IsInputRedirected)
    Save-UserProfile -ExpertiseDials $expertiseDials
    
    Write-Host ""
    Write-Host "Setup complete! Starting Specrew..." -ForegroundColor Green
    Write-Host ""
}

if ($AllowAll -and $PromptApprovals) {
    Write-Error-Message "Use either --allow-all or --prompt-approvals, not both."
    exit 1
}

# F-040 + F-043: Host selection chain (per F-043 spec FR-002)
#   priority order: --host flag → host-history last_selected_host → first-run probe → exit-with-guidance (non-TTY)
$hostHistoryHelperPath = Join-Path $PSScriptRoot 'internal\host-history.ps1'
if (Test-Path -LiteralPath $hostHistoryHelperPath -PathType Leaf) {
    . $hostHistoryHelperPath
}
$hostRuntimeInventoryHelperPath = Join-Path $PSScriptRoot 'internal\host-runtime-inventory.ps1'
if (Test-Path -LiteralPath $hostRuntimeInventoryHelperPath -PathType Leaf) {
    . $hostRuntimeInventoryHelperPath
}

# Proposal 108 Slice 9: crew-bootstrap dispatcher (translates .specrew/team/agents/<role>.md
# to selected host's native location every launch — keeps per-host views in sync with the canonical).
$crewBootstrapHelperPath = Join-Path $PSScriptRoot 'init\crew-bootstrap.ps1'
if (Test-Path -LiteralPath $crewBootstrapHelperPath -PathType Leaf) {
    . $crewBootstrapHelperPath
}

$hostResolution = $null   # tracks how the host was resolved, for FR-012 start-context.json

if (-not [string]::IsNullOrWhiteSpace($HostKind)) {
    # 1. --host flag explicitly provided
    $selectedHost = $HostKind.ToLowerInvariant()
    $hostResolution = 'flag'
}
else {
    # 2. Try host-history.json last_selected_host (F-043 FR-002)
    $historyResult = $null
    if (Get-Command Resolve-SpecrewHostFromHistory -ErrorAction SilentlyContinue) {
        $historyResult = Resolve-SpecrewHostFromHistory -ProjectPath $resolvedProjectPath
    }

    if ($null -ne $historyResult -and $historyResult.Source -eq 'last-selected') {
        $selectedHost = $historyResult.Host
        $hostResolution = 'last-selected'
        Write-Info ("Host resolved from .specrew/host-history.json: {0} (use --host to override)" -f $selectedHost)
    }
    elseif (Get-Command Invoke-SpecrewFirstRunHostProbe -ErrorAction SilentlyContinue) {
        # 3. First-run probe (FR-003 + FR-013)
        $probe = Invoke-SpecrewFirstRunHostProbe
        switch ($probe.Source) {
            'auto-single-available' {
                $selectedHost = $probe.Host
                $hostResolution = 'auto-single-available'
                Write-Info ("Auto-selected the only available host: {0}" -f $selectedHost)
            }
            'first-run-prompt' {
                $selectedHost = $probe.Host
                $hostResolution = 'first-run-prompt'
                # Probe already wrote the selection to console; no extra log line needed
            }
            'non-interactive-no-default' {
                # FR-013 non-TTY exit with actionable guidance, BUT dry-run (-NoLaunch)
                # callers still need the host gate to fall through to a default so that
                # baseline-tracking + start-prompt artifacts are still written. Same
                # rationale as the missing-host check below (lines ~3771).
                if ($NoLaunch) {
                    $selectedHost = 'copilot'
                    $hostResolution = 'no-launch-default'
                }
                else {
                    Write-Error-Message ("Non-interactive run with no --host flag and no last-selected host on file.")
                    Write-Error-Message ("Available hosts on PATH: {0}" -f ($probe.Available -join ', '))
                    Write-Error-Message ("Pass --host <kind> explicitly (e.g., 'specrew start --host copilot') or run interactively to pick a host.")
                    exit 1
                }
            }
            'no-hosts-available' {
                # FR-003 zero-hosts case; same -NoLaunch carve-out as above
                if ($NoLaunch) {
                    $selectedHost = 'copilot'
                    $hostResolution = 'no-launch-default'
                }
                else {
                    Write-Error-Message 'No supported host CLIs found on PATH.'
                    foreach ($k in Get-SpecrewSupportedHostKinds) {
                        Write-Error-Message ("  " + (Get-SpecrewHostInstallGuidance -HostKind $k))
                    }
                    exit 1
                }
            }
            default {
                # Defensive fallback: shouldn't reach here; fall back to copilot
                $selectedHost = 'copilot'
                $hostResolution = 'fallback-copilot'
            }
        }
    }
    else {
        # Legacy path (host-history helper not loaded; pre-F-043 behavior)
        $selectedHost = 'copilot'
        $hostResolution = 'legacy-default'
    }
}

$availableHostsMap = Get-SpecrewAvailableHosts

# Reject deferred hosts with explicit guidance per research.md Task 3
if ($selectedHost -in (Get-SpecrewDeferredHostKinds)) {
    Write-Error-Message (Get-SpecrewDeferredHostGuidance -HostKind $selectedHost)
    exit 1
}

# Validate the host kind is supported
if ($selectedHost -notin (Get-SpecrewSupportedHostKinds)) {
    $supported = (Get-SpecrewSupportedHostKinds) -join ', '
    $deferred = (Get-SpecrewDeferredHostKinds) -join ', '
    Write-Error-Message ("Unsupported --host '{0}'. Supported: {1}. Reserved-but-deferred: {2}." -f $selectedHost, $supported, $deferred)
    exit 1
}

# Probe PATH for selected host. With --no-launch we still want to write the
# handoff prompt/context/summary artifacts (the user may install the host CLI
# later and run the printed manual launch command), so the missing-host check
# is enforced ONLY when an actual launch is requested. Pre-F-040 behavior:
# Start-CopilotSession returned $false on missing copilot, then the no-launch
# path printed the manual command anyway. F-040 preserves that contract by
# deferring the missing-host fail-fast to the launch path below.
if (-not $availableHostsMap[$selectedHost] -and -not $NoLaunch) {
    Write-Error-Message (Get-SpecrewHostInstallGuidance -HostKind $selectedHost)
    exit 1
}

# Skill catalog verification and repair. Missing roots are deployable gaps, not
# operator action items, so start repairs them before normal continuation.
$skillCatalogState = Get-SpecrewSkillCatalogState -ProjectPath $resolvedProjectPath
if ($skillCatalogState.HasMissingRoots) {
    Write-Info ("WARN: Skill catalog directories missing: {0}" -f (Format-SpecrewSkillCatalogRoots -Roots $skillCatalogState.MissingRoots))
    Write-Info "Attempting skill catalog auto-repair via bundled runtime deployment."
    $skillRepairRegion = Start-SpecrewStartWrittenRegion -ProjectPath $resolvedProjectPath -Globs $startWrittenGlobs
    try {
        $skillCatalogRepair = Invoke-SpecrewSkillCatalogRepair -ProjectPath $resolvedProjectPath
        foreach ($repairAction in @($skillCatalogRepair.Actions)) {
            if ($repairAction.PSObject.Properties['Action'] -and $repairAction.PSObject.Properties['Path']) {
                Write-Info ("Skill catalog repair: {0}: {1}" -f $repairAction.Action, $repairAction.Path)
            }
        }

        if ($skillCatalogRepair.AfterState.HasMissingRoots) {
            Write-Info ("WARN: Skill catalog auto-repair incomplete: {0}" -f (Format-SpecrewSkillCatalogRoots -Roots $skillCatalogRepair.AfterState.MissingRoots))
        }
        else {
            Write-Info "Skill catalog auto-repair completed."
        }
    }
    catch {
        Write-Info ("WARN: Skill catalog auto-repair failed: {0}" -f $_.Exception.Message)
    }
    Complete-SpecrewStartWrittenRegion -ProjectPath $resolvedProjectPath -Globs $startWrittenGlobs -Before $skillRepairRegion
}

# Per-host skill verification (FR-009 non-fatal warning; FR-013 Codex informational note)
$skillCheck = Test-HostSkillRoot -HostKind $selectedHost -ProjectPath $resolvedProjectPath
foreach ($warning in $skillCheck.Warnings) {
    if ($warning -like 'INFO:*') {
        Write-Info $warning
    }
    else {
        Write-Info ("WARN: {0}" -f $warning)
    }
}

if ($BypassBoundaryEnforcement -and [string]::IsNullOrWhiteSpace($Reason)) {
    Write-Error-Message 'Boundary enforcement bypass requires --reason "<text>".'
    exit 1
}

if (-not $BypassBoundaryEnforcement -and -not [string]::IsNullOrWhiteSpace($Reason)) {
    Write-Error-Message "Use --reason only together with --bypass-boundary-enforcement."
    exit 1
}

if (-not [string]::IsNullOrWhiteSpace($RecoveryChoice) -and $RecoveryChoice -notin @('A', 'B', 'C')) {
    Write-Error-Message "Recovery choice must be A, B, or C."
    exit 1
}

if ($Recover -and -not [string]::IsNullOrWhiteSpace($RecoveryChoice)) {
    Write-Error-Message "Use either --recover or --recovery-choice, not both."
    exit 1
}

if ($NewWindow -and $SameWindow) {
    Write-Error-Message "Use either --new-window or --same-window, not both."
    exit 1
}

$staleSessionStateCheck = Test-SpecrewStaleSessionState -ProjectRoot $resolvedProjectPath
$validatedSessionState = $staleSessionStateCheck.SessionState
$recoverySession = $null
$recoveryDirective = $PostRestartDirective
$skipAutoResumeResolution = $false
$forceNoLaunch = $false

if ($Recover) {
    $recoveryReasons = if ($staleSessionStateCheck.Issues.Count -gt 0) {
        @($staleSessionStateCheck.Issues)
    }
    else {
        @('Recovery mode was requested explicitly by the operator.')
    }

    $recoverySession = New-SpecrewRecoverySession -EntryMode 'explicit-recover-flag' -StaleReasons $recoveryReasons -BypassGate $true -SelectedChoice $null -NextActionMessage 'Recovery mode is active. Review the stale-state evidence, choose whether to re-anchor or start fresh, and continue without changing approval behavior.'
    if (-not [string]::IsNullOrWhiteSpace($recoveryDirective)) {
        $recoveryDirective += [Environment]::NewLine + [Environment]::NewLine
    }
    $recoveryDirective += 'Recovery mode was entered with --recover. Bypass the stale-state gate, preserve the existing approval/autopilot behavior, and guide the operator through the next recovery action explicitly.'
}
elseif ($staleSessionStateCheck.IsStale) {
    Write-Output 'Stale state detected.'
    foreach ($issue in $staleSessionStateCheck.Issues) {
        Write-Output ("- {0}" -f $issue)
    }
    Write-Output 'Options:'
    Write-Output '  A) re-anchor to the correct feature'
    Write-Output '  B) create a new feature'
    Write-Output '  C) exit and manually fix state'

    $selectedRecoveryChoice = Read-SpecrewRecoveryChoice -PreferredChoice $RecoveryChoice
    if ([string]::IsNullOrWhiteSpace($selectedRecoveryChoice)) {
        Write-Output (Get-SpecrewRecoveryRefusalMessage)
        exit 1
    }
    $recoveryPlan = Resolve-SpecrewRecoverySelection -Choice $selectedRecoveryChoice -SessionState $validatedSessionState
    $recoverySession = New-SpecrewRecoverySession -EntryMode 'detected-stale-state' -StaleReasons @($staleSessionStateCheck.Issues) -BypassGate $false -SelectedChoice $selectedRecoveryChoice -NextActionMessage $recoveryPlan.NextActionMessage
    $ResumeFeature = $recoveryPlan.ResumeFeatureOverride
    $skipAutoResumeResolution = $recoveryPlan.SkipAutoResume
    $forceNoLaunch = $recoveryPlan.ForceNoLaunch
    if (-not [string]::IsNullOrWhiteSpace($recoveryDirective)) {
        $recoveryDirective += [Environment]::NewLine + [Environment]::NewLine
    }
    $recoveryDirective += $recoveryPlan.Directive

    # FR-024: when the plan asked to clear a stale (deleted/external) feature anchor,
    # require explicit human confirmation, then clear ONLY the runtime session refs.
    if (($recoveryPlan.PSObject.Properties.Name -contains 'RequiresStaleCleanupConfirmation') -and $recoveryPlan.RequiresStaleCleanupConfirmation) {
        $staleAnchor = if ($recoveryPlan.PSObject.Properties.Name -contains 'StaleFeaturePath') { [string]$recoveryPlan.StaleFeaturePath } else { '<unknown>' }
        Write-Output ''
        Write-Output ("Stale feature anchor '{0}' no longer exists on disk." -f $staleAnchor)
        Write-Output 'Clearing it removes only the active-session/start-context references (no feature artifacts, no commits).'
        $confirmStaleCleanup = Read-SpecrewYesNo -Prompt 'Clear the stale session references now? [y/N]' -Default $false
        $cleanupOutcome = Invoke-SpecrewStaleSessionCleanupDecision -RecoveryPlan $recoveryPlan -ProjectRoot $resolvedProjectPath -SessionState $validatedSessionState -Confirmed $confirmStaleCleanup
        if ($cleanupOutcome.Confirmed -and $null -ne $cleanupOutcome.Result -and $cleanupOutcome.Result.Cleared) {
            Write-Output ("Cleared stale references: {0}" -f ($cleanupOutcome.Result.ClearedRefs -join ', '))
            # FR-024: the stale session_state was just cleared on disk, but the end-of-run
            # start-context regeneration would otherwise re-serialize this in-memory copy and
            # silently re-anchor the deleted feature — defeating the cleanup and re-detecting the
            # same stale session on the next start. Drop the in-memory session so the regenerated
            # context records no active session (mode falls to intake-or-resume). Every downstream
            # use of $validatedSessionState already guards on $null.
            $validatedSessionState = $null
        }
        elseif ($cleanupOutcome.Attempted -and -not $cleanupOutcome.Confirmed) {
            Write-Output 'Skipped stale-reference cleanup (not confirmed). The stale anchor remains; rerun specrew start to decide again.'
        }
    }
}

$versionMismatchWarning = Get-SpecrewVersionMismatchWarning -ProjectRoot $resolvedProjectPath
# Specrew's OWN update check uses the PowerShell Gallery (PSGallery) — this is Specrew-specific
# machinery (Specrew is published there), NOT a downstream mandate. A downstream project checks its
# own package registry per .specrew/repository-governance.yml; nothing here requires PSGallery of them.
$psGalleryUpdateWarning = Get-PSGalleryUpdateWarning -ProjectRoot $resolvedProjectPath -SkipCheck:$SkipUpdateCheck

if ($FeatureRequest -and -not $ResumeFeature) {
    $resolvedFeaturePath = $null
}
elseif ($skipAutoResumeResolution) {
    $resolvedFeaturePath = $null
}
elseif (-not $FeatureRequest -and -not $ResumeFeature) {
    # Co-review round 4 (202, FR-018): the shared resolver, as status and orientation use it.
    $resolvedFeaturePath = Resolve-SpecrewStartAutoFeaturePath -Root $resolvedProjectPath
}
else {
    try {
        $resolvedFeaturePath = Resolve-FeatureDirectory -Root $resolvedProjectPath -ResumeFeature $ResumeFeature
    }
    catch {
        Write-Error-Message $_.Exception.Message
        exit 1
    }
}

if ($null -eq $resolvedFeaturePath -and $null -ne $validatedSessionState -and -not [string]::IsNullOrWhiteSpace([string]$validatedSessionState.feature_path)) {
    # F-206 T023 (bug list item 23): never adopt a saved feature path outside the project, such as an absolute path
    # an older identity file carries from another checkout.
    if ((Test-Path -LiteralPath ([string]$validatedSessionState.feature_path) -PathType Container) -and
        (Test-SpecrewPathInsideProject -ProjectRoot $resolvedProjectPath -Path ([string]$validatedSessionState.feature_path))) {
        $resolvedFeaturePath = [string]$validatedSessionState.feature_path
    }
}

$validatedSessionState = if ($null -ne $validatedSessionState -and $resolvedFeaturePath) {
    [pscustomobject]@{
        active           = if ($validatedSessionState.active) { $validatedSessionState.active } else { 'true' }
        boundary_type    = $validatedSessionState.boundary_type
        feature_ref      = if ($validatedSessionState.feature_ref) { $validatedSessionState.feature_ref } else { Split-Path -Leaf $resolvedFeaturePath }
        feature_path     = $resolvedFeaturePath
        iteration_number = $validatedSessionState.iteration_number
        task_id          = $validatedSessionState.task_id
        auth_commit_hash = $validatedSessionState.auth_commit_hash
        recorded_at      = $validatedSessionState.recorded_at
    }
}
elseif ($null -ne $validatedSessionState -and -not [string]::IsNullOrWhiteSpace([string]$validatedSessionState.feature_path) -and
    -not (Test-SpecrewPathInsideProject -ProjectRoot $resolvedProjectPath -Path ([string]$validatedSessionState.feature_path))) {
    # Round 1, F4: an outside feature path start did not adopt is not written back into the prompt or the start
    # context either, or it would persist into the next start; the rest of the session state is kept.
    $clearedSessionState = $validatedSessionState.PSObject.Copy()
    $clearedSessionState.feature_path = $null
    $clearedSessionState
}
else {
    $validatedSessionState
}

Invoke-SpecrewStartMultiSessionGuard -ProjectRoot $resolvedProjectPath -ResolvedFeaturePath $resolvedFeaturePath

$mode = if ($FeatureRequest) {
    'new-feature'
}
elseif ($ResumeFeature -or $resolvedFeaturePath) {
    'resume-feature'
}
else {
    'intake-or-resume'
}
$teamRoster = Get-TeamRoster -Root $resolvedProjectPath
$projectState = Get-ProjectStateSnapshot -Root $resolvedProjectPath -ResolvedFeaturePath $resolvedFeaturePath
$brownfieldDiscovery = Get-BrownfieldDiscoverySnapshot -Root $resolvedProjectPath -ProjectState $projectState -TeamRoster $teamRoster
$deliveryGuidance = Get-DeliveryGuidanceSnapshot -FeatureRequest $FeatureRequest -ProjectState $projectState -BrownfieldDiscovery $brownfieldDiscovery -TeamRoster $teamRoster
$agentConfig = Get-IterationAgentConfig -Root $resolvedProjectPath
$roleAssignments = @(Get-RoleAssignments -Root $resolvedProjectPath)
$routingPlan = Get-DelegatedRoutingPlan -RoleAssignments $roleAssignments -AgentLookup $agentConfig -SelectedHost $HostKind
$squadModelOverrides = Set-SquadModelOverrides -Root $resolvedProjectPath -RoutingPlan $routingPlan
Write-DelegatedRoutingLedgerEntries -ResolvedProjectPath $resolvedProjectPath -RoutingPlan $routingPlan -SquadModelOverrides $squadModelOverrides
$requiresInteractiveIntake = ($mode -eq 'intake-or-resume' -and -not $FeatureRequest -and -not $resolvedFeaturePath)
# Default: gate-respecting mode. Specrew stops at every lifecycle gate for explicit human approval.
# Autopilot mode is opt-in via -Autonomous flag (or --autonomous CLI argument) for unattended runs
# such as overnight execution. Intake stage still requires interactive scope grounding regardless
# of -Autonomous, so Specrew never tries to auto-resolve initial scope decisions.
$useAutopilot = $Autonomous -and -not $requiresInteractiveIntake
$requestedAllowAll = if ($PromptApprovals) { $false } else { $true }
$allowAllRuntimePlan = Get-AllowAllRuntimePlan -AllowAll $requestedAllowAll
$approvalMode = $allowAllRuntimePlan.ApprovalMode
$approvalOperatorNote = if ($useAutopilot -and $approvalMode -eq 'allow-all') {
    'autopilot mode is on (Specrew advances through lifecycle gates without explicit approval) and allow-all is on (tool calls run without approval prompts). Unattended-run posture.'
}
elseif ($useAutopilot) {
    'autopilot mode is on (Specrew advances through lifecycle gates without explicit approval) but prompt-approvals is on (each tool call still prompts).'
}
elseif ($approvalMode -eq 'allow-all') {
    'gate-respecting mode (default): Specrew stops at every lifecycle approval boundary for human verdict. allow-all controls tool-call approval only; it does not bypass lifecycle boundary approval.'
}
else {
    'gate-respecting mode (default) plus prompt-approvals: Specrew stops at every lifecycle gate and the selected host prompts before each tool call.'
}
$launchMode = if ($NoLaunch -or $forceNoLaunch) { 'none' } elseif ($NewWindow -and $IsWindows) { 'new-window' } else { 'same-window' }
$crewRuntimeStatus = Get-SpecrewCrewRuntimeStatusForLaunch -SelectedHost $selectedHost -Agent $Agent
$runtimeClass = Get-SpecrewRuntimeClassForStatus -CrewRuntimeStatus $crewRuntimeStatus
$specrewRuntimeVersion = Get-InstalledSpecrewRuntimeVersion -ProjectRoot $resolvedProjectPath
$promptContent = Get-StartPrompt `
    -ResolvedProjectPath $resolvedProjectPath `
    -Mode $mode `
    -FeatureRequest $FeatureRequest `
    -ResolvedFeaturePath $resolvedFeaturePath `
    -TeamRoster $teamRoster `
    -RoutingPlan $routingPlan `
    -ProjectState $projectState `
    -BrownfieldDiscovery $brownfieldDiscovery `
    -DeliveryGuidance $deliveryGuidance `
    -SessionState $validatedSessionState `
    -RecoverySession $recoverySession

# F-040: apply per-host coordinator-prompt surgery (FR-011 universal header for all hosts;
# FR-012 Squad-runtime-path strip for non-Copilot; FR-014 Codex pwsh-form rewrite;
# release-closeout Step 11: host-accurate orientation rendered from selected host + runtime status)
$promptContent = Invoke-SpecrewCoordinatorPromptSurgery `
    -Prompt $promptContent `
    -HostKind $selectedHost `
    -CrewRuntimeStatus $crewRuntimeStatus `
    -SpecrewVersion $specrewRuntimeVersion `
    -LifecycleMode $mode `
    -FeatureRef $(if ($null -ne $validatedSessionState -and -not [string]::IsNullOrWhiteSpace([string]$validatedSessionState.feature_ref)) { [string]$validatedSessionState.feature_ref } elseif ($resolvedFeaturePath) { Split-Path -Leaf $resolvedFeaturePath } else { $null }) `
    -BoundaryType $(if ($null -ne $validatedSessionState -and -not [string]::IsNullOrWhiteSpace([string]$validatedSessionState.boundary_type)) { [string]$validatedSessionState.boundary_type } else { $null }) `
    -ExpertiseLine (Get-SpecrewProfileOrientationLine -CorrectionReference (Get-SpecrewProfileCorrectionReference -HostKind $selectedHost))  # 202 T009 (FR-016)

$artifactPaths = Save-StartArtifacts `
    -ResolvedProjectPath $resolvedProjectPath `
    -PromptContent $promptContent `
    -Mode $mode `
    -FeatureRequest $FeatureRequest `
    -ResolvedFeaturePath $resolvedFeaturePath `
    -Agent $Agent `
    -ApprovalMode $approvalMode `
    -TeamRoster $teamRoster `
    -RoutingPlan $routingPlan `
    -SquadModelOverrides $squadModelOverrides `
    -LaunchMode $launchMode `
    -UseAutopilot $useAutopilot `
    -ProjectState $projectState `
    -BrownfieldDiscovery $brownfieldDiscovery `
    -DeliveryGuidance $deliveryGuidance `
    -ApprovalOperatorNote $approvalOperatorNote `
    -SessionState $validatedSessionState `
    -RecoverySession $recoverySession `
    -PostRestartDirective $recoveryDirective `
    -BypassBoundaryEnforcement $BypassBoundaryEnforcement `
    -BoundaryBypassReason $Reason `
    -SelectedHost $selectedHost `
    -CrewRuntimeStatus $crewRuntimeStatus `
    -RuntimeClass $runtimeClass `
    -SpecrewRuntimeVersion $specrewRuntimeVersion `
    -AvailableHostsMap $availableHostsMap `
    -HostResolution $hostResolution

# F-043 FR-004: update host-history.json after host selection (any source)
if (Get-Command Update-SpecrewHostHistory -ErrorAction SilentlyContinue) {
    try {
        $hostInventory = $null
        if (Get-Command Get-SpecrewHostRuntimeInventory -ErrorAction SilentlyContinue) {
            $hostInventory = Get-SpecrewHostRuntimeInventory -ProjectPath $resolvedProjectPath
        }
        $crewInstalled = $false
        $crewPath = ''
        if ($null -ne $hostInventory -and $hostInventory.Contains($selectedHost)) {
            $crewInstalled = [bool]$hostInventory[$selectedHost].installed
            $crewPath = [string]$hostInventory[$selectedHost].path
        }
        $null = Update-SpecrewHostHistory `
            -ProjectPath $resolvedProjectPath `
            -SelectedHost $selectedHost `
            -CrewRuntimeInstalled $crewInstalled `
            -CrewRuntimePath $crewPath
    }
    catch {
        Write-Info ("WARN: Failed to update .specrew/host-history.json: {0}" -f $_.Exception.Message)
    }
}

# Proposal 108 Slice 9: deploy the selected host's Crew runtime from the canonical .specrew/team/.
# Translation runs every launch — cheap (~50ms for 5-7 files), keeps per-host view in sync.
if (Get-Command Invoke-CrewBootstrap -ErrorAction SilentlyContinue) {
    $crewRegion = Start-SpecrewStartWrittenRegion -ProjectPath $resolvedProjectPath -Globs $startWrittenGlobs
    try {
        $crewResult = Invoke-CrewBootstrap -ProjectPath $resolvedProjectPath -HostKind $selectedHost
        $writeCount = @($crewResult.Actions | Where-Object { $_.Action -in @('written', 'updated') }).Count
        if ($writeCount -gt 0) {
            Write-Info ("Crew runtime synced: {0} agent file(s) written to {1}." -f $writeCount, $crewResult.CrewRuntimePath)
        }
        foreach ($notice in $crewResult.Notices) {
            Write-Info ("Crew runtime: {0}" -f $notice)
        }
    }
    catch {
        Write-Info ("WARN: Crew runtime sync failed for host '{0}': {1}" -f $selectedHost, $_.Exception.Message)
    }
    Complete-SpecrewStartWrittenRegion -ProjectPath $resolvedProjectPath -Globs $startWrittenGlobs -Before $crewRegion
}

Write-Success "Prepared Specrew start context."
if ($selectedHost -ne 'copilot') {
    Write-Info ("Selected host: {0} (non-Squad runtime; coordinator prompt rewritten for this host)" -f $selectedHost)
}
$promptDisplayPath = Get-DisplayPathFromProjectRoot -ResolvedProjectPath $resolvedProjectPath -Path $artifactPaths.PromptPath
$contextDisplayPath = Get-DisplayPathFromProjectRoot -ResolvedProjectPath $resolvedProjectPath -Path $artifactPaths.ContextPath
$summaryDisplayPath = Get-DisplayPathFromProjectRoot -ResolvedProjectPath $resolvedProjectPath -Path $artifactPaths.SummaryPath
Write-Info ("Prompt:  {0}" -f $promptDisplayPath)
Write-Info ("Context: {0}" -f $contextDisplayPath)
Write-Info ("Summary: {0}" -f $summaryDisplayPath)
Write-Info ("Approval mode: {0}" -f $allowAllRuntimePlan.DisplayMode)
if ($artifactPaths.TemplateRefreshArtifacts.Count -gt 0) {
    Write-Info ("Unresolved template-refresh artifacts detected: {0}" -f $artifactPaths.TemplateRefreshArtifacts.Count)
    foreach ($artifact in $artifactPaths.TemplateRefreshArtifacts) {
        Write-Info ("  - {0}" -f $artifact.RelativePath)
    }
}
if (-not [string]::IsNullOrWhiteSpace($versionMismatchWarning)) {
    Write-Output ("WARN: {0}" -f $versionMismatchWarning)
}
if (-not [string]::IsNullOrWhiteSpace($psGalleryUpdateWarning)) {
    Write-Output ("WARN: {0}" -f $psGalleryUpdateWarning)
}
if (-not $useAutopilot) {
    Write-Info 'Specrew auto-loads the bootstrap with -i and stays out of autopilot until the request is grounded.'
}
elseif ($approvalMode -eq 'allow-all') {
    Write-Info 'allow-all reduces tool-approval blocking after the request is grounded.'
}
if ($BypassBoundaryEnforcement) {
    Write-Info ("[BYPASS ACTIVE] Boundary enforcement is bypassed for this session only. Reason: {0}" -f $Reason)
}
if (-not [string]::IsNullOrWhiteSpace($allowAllRuntimePlan.SuppressionNote)) {
    Write-Info $allowAllRuntimePlan.SuppressionNote
}

if ($NoLaunch -or $forceNoLaunch) {
    Write-Info "Launch skipped by --no-launch."
    Write-Info ("Manual launch command (run from the project root; bootstrap is auto-loaded): {0}" -f (Get-ManualLaunchCommand -ResolvedProjectPath $resolvedProjectPath -PromptPath $artifactPaths.PromptPath -ContextPath $artifactPaths.ContextPath -Agent $Agent -AllowAll $allowAllRuntimePlan.PassAllowAll -UseAutopilot $useAutopilot -RequireInteractiveIntake $requiresInteractiveIntake -HostKind $selectedHost))
    exit 0
}

if ($launchMode -eq 'same-window') {
    $hostLabel = switch ($selectedHost) {
        'copilot' { "Copilot + $Agent" }
        'claude'  { 'Claude Code' }
        'codex'   { 'Codex CLI' }
        default   { $selectedHost }
    }
    Write-Info ("Delegating to {0} in the current terminal with auto-loaded bootstrap..." -f $hostLabel)
}
else {
    $hostLabel = switch ($selectedHost) {
        'copilot' { "Copilot + $Agent" }
        'claude'  { 'Claude Code' }
        'codex'   { 'Codex CLI' }
        default   { $selectedHost }
    }
    Write-Info ("Delegating to {0} in a new PowerShell window with auto-loaded bootstrap..." -f $hostLabel)
}

$hostStarted = Start-HostSession `
    -ResolvedProjectPath $resolvedProjectPath `
    -PromptPath $artifactPaths.PromptPath `
    -ContextPath $artifactPaths.ContextPath `
    -Agent $Agent `
    -AllowAll $allowAllRuntimePlan.PassAllowAll `
    -SameWindow ($launchMode -eq 'same-window') `
    -UseAutopilot $useAutopilot `
    -RequireInteractiveIntake $requiresInteractiveIntake `
    -HostKind $selectedHost

if (-not $hostStarted) {
    Write-Info ("{0} CLI was not available, so Specrew wrote a resume-safe handoff prompt instead." -f $selectedHost)
    Write-Info ("Manual launch command (run from {0}; bootstrap is auto-loaded): {1}" -f $resolvedProjectPath, (Get-ManualLaunchCommand -ResolvedProjectPath $resolvedProjectPath -PromptPath $artifactPaths.PromptPath -ContextPath $artifactPaths.ContextPath -Agent $Agent -AllowAll $allowAllRuntimePlan.PassAllowAll -UseAutopilot $useAutopilot -RequireInteractiveIntake $requiresInteractiveIntake -HostKind $selectedHost))
    exit 0
}

if ($launchMode -eq 'new-window') {
    Write-Success ("Delegated to {0} in a new PowerShell window." -f $hostLabel)
    Write-Info "Continue the lifecycle in the new window. This terminal can stay open for reference."
}
