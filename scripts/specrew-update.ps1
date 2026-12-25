param(
    [string]$ProjectPath = '.',
    [switch]$InfoMode,
    [switch]$All,
    [switch]$Specrew,
    [switch]$Squad,
    [switch]$SpecKit,
    [switch]$SkipUpdateCheck,
    [switch]$UpstreamLatest,
    [switch]$Help,
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$CliArgs
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$sharedGovernancePath = Join-Path (Split-Path -Parent $PSScriptRoot) 'extensions\specrew-speckit\scripts\shared-governance.ps1'
if (-not (Test-Path -LiteralPath $sharedGovernancePath -PathType Leaf)) {
    throw "Missing shared governance helper '$sharedGovernancePath'."
}
. $sharedGovernancePath

$versionCheckHelperPath = Join-Path $PSScriptRoot 'internal\version-check.ps1'
if (-not (Test-Path -LiteralPath $versionCheckHelperPath -PathType Leaf)) {
    throw "Missing version-check helper '$versionCheckHelperPath'."
}
. $versionCheckHelperPath

$squadInstallHelperPath = Join-Path $PSScriptRoot 'internal\squad-install.ps1'
if (-not (Test-Path -LiteralPath $squadInstallHelperPath -PathType Leaf)) {
    throw "Missing squad-install helper '$squadInstallHelperPath'."
}
. $squadInstallHelperPath

$templateDeployHelperPath = Join-Path $PSScriptRoot 'init\template-deploy.ps1'
if (-not (Test-Path -LiteralPath $templateDeployHelperPath -PathType Leaf)) {
    throw "Missing init/template-deploy.ps1 helper at '$templateDeployHelperPath'."
}
. $templateDeployHelperPath

function Get-NativeExitCode {
    if (Get-Variable -Name LASTEXITCODE -Scope Global -ErrorAction SilentlyContinue) {
        return $global:LASTEXITCODE
    }

    return 0
}

function Convert-UnixStyleArguments {
    param(
        [string]$ProjectPath,
        [bool]$InfoMode,
        [bool]$All,
        [bool]$Specrew,
        [bool]$Squad,
        [bool]$SpecKit,
        [bool]$SkipUpdateCheck,
        [bool]$UpstreamLatest,
        [bool]$Help,
        [string[]]$CliArgs
    )

    $result = [ordered]@{
        ProjectPath     = $ProjectPath
        InfoMode        = $InfoMode
        All             = $All
        Specrew         = $Specrew
        Squad           = $Squad
        SpecKit         = $SpecKit
        SkipUpdateCheck = $SkipUpdateCheck
        UpstreamLatest  = $UpstreamLatest
        Help            = $Help
    }

    if (-not $CliArgs -or $CliArgs.Count -eq 0) {
        return [pscustomobject]$result
    }

    $index = 0
    while ($index -lt $CliArgs.Count) {
        $arg = $CliArgs[$index]
        switch ($arg) {
            '--project-path' {
                $index++
                if ($index -ge $CliArgs.Count) {
                    throw '--project-path requires a value.'
                }

                $result.ProjectPath = $CliArgs[$index]
            }
            '--info' {
                $result.InfoMode = $true
            }
            '--all' {
                $result.All = $true
            }
            '--specrew' {
                $result.Specrew = $true
            }
            '--squad' {
                $result.Squad = $true
            }
            '--spec-kit' {
                $result.SpecKit = $true
            }
            '--skip-update-check' {
                $result.SkipUpdateCheck = $true
            }
            '--upstream-latest' {
                $result.UpstreamLatest = $true
            }
            '--help' {
                $result.Help = $true
            }
            default {
                throw ("Unknown argument '{0}'." -f $arg)
            }
        }

        $index++
    }

    return [pscustomobject]$result
}

function Show-Usage {
    @'
specrew update [options]

Options:
  -ProjectPath | --project-path <path>
                         Target Specrew-managed project directory (defaults to current directory)
  -InfoMode | --info     Show current vs latest known versions without mutating the project
  -All | --all           Update Specrew, Spec Kit, and Squad together
  -Specrew | --specrew   Update Specrew-managed project surfaces only
  -Squad | --squad       Upgrade Squad to the latest known compatible version
  -SpecKit | --spec-kit  Upgrade Spec Kit to the latest known compatible version
  -SkipUpdateCheck | --skip-update-check
                         Skip the PSGallery latest-version check for this run
  -UpstreamLatest | --upstream-latest
                         Target upstream-latest versions instead of Specrew-validated
                         max_tested versions. Use this when you accept the risk of
                         running dependencies Specrew has not yet validated against.
  -Help | --help         Show usage

Behavior:
  - Bare `specrew update` refreshes Specrew-managed project assets only.
  - `specrew update --info` reports current versions alongside both LatestSupported
    (the highest version Specrew has validated against) and UpstreamLatest (advisory).
    Default upgrade targets the LatestSupported version.
  - `--upstream-latest` switches the upgrade target to UpstreamLatest. Use with care:
    Specrew may not have validated against versions beyond max_tested.
  - When Specrew-only update completes, the command still notifies you if newer Squad or Spec Kit versions are available.
'@ | Write-Host
}

function Get-ParsedVersion {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Value,

        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    $match = [regex]::Match($Value, '(?<version>\d+\.\d+\.\d+(?:\.\d+)?)')
    if (-not $match.Success) {
        throw "Could not parse $Name version from '$Value'."
    }

    return [version]$match.Groups['version'].Value
}

function Get-SpecrewUpdateDowngradeGuardResult {
    param(
        [AllowNull()]
        [string]$RunningVersion,

        [AllowNull()]
        [string]$ProjectBaselineVersion
    )

    if ([string]::IsNullOrWhiteSpace($ProjectBaselineVersion)) {
        return [pscustomobject]@{
            ShouldRefuse = $false
            Reason       = 'project-baseline-absent'
        }
    }

    try {
        $runningSemanticVersion = Get-ParsedVersion -Value $RunningVersion -Name 'running Specrew module'
    }
    catch {
        return [pscustomobject]@{
            ShouldRefuse = $true
            Reason       = 'running-version-unparsable'
            Detail       = $_.Exception.Message
        }
    }

    try {
        $projectSemanticVersion = Get-ParsedVersion -Value $ProjectBaselineVersion -Name 'project Specrew baseline'
    }
    catch {
        return [pscustomobject]@{
            ShouldRefuse = $true
            Reason       = 'project-baseline-unparsable'
            Detail       = $_.Exception.Message
        }
    }

    if ($runningSemanticVersion -lt $projectSemanticVersion) {
        return [pscustomobject]@{
            ShouldRefuse = $true
            Reason       = 'running-module-older-than-project'
        }
    }

    return [pscustomobject]@{
        ShouldRefuse = $false
        Reason       = 'running-module-current-or-newer'
    }
}

function Write-SpecrewUpdateDowngradeRefusal {
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$GuardResult,

        [AllowNull()]
        [string]$RunningVersion,

        [AllowNull()]
        [string]$ProjectBaselineVersion
    )

    $runningDisplay = if ([string]::IsNullOrWhiteSpace($RunningVersion)) { 'unknown' } else { $RunningVersion }
    $baselineDisplay = if ([string]::IsNullOrWhiteSpace($ProjectBaselineVersion)) { 'unknown' } else { $ProjectBaselineVersion }

    Write-Output 'ERROR: Refusing to run specrew update because this Specrew module cannot safely update the target project baseline.'
    Write-Output ("Running Specrew module version: {0}" -f $runningDisplay)
    Write-Output ("Project baseline (.specrew/config.yml specrew_version): {0}" -f $baselineDisplay)
    if ($GuardResult.Reason -eq 'project-baseline-unparsable' -or $GuardResult.Reason -eq 'running-version-unparsable') {
        Write-Output ("Reason: {0}" -f $GuardResult.Reason)
    }
    else {
        Write-Output 'Reason: running Specrew module is older than the project baseline.'
    }
    Write-Output 'No project files were changed.'
    Write-Output 'To proceed, update the module with Update-Module Specrew, or set SPECREW_MODULE_PATH to a matching Specrew development tree before retrying.'
}

function Get-ExtensionVersion {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ManifestPath
    )

    $manifestContent = Get-Content -LiteralPath $ManifestPath -Raw -Encoding UTF8
    $versionMatch = [regex]::Match($manifestContent, '(?m)^\s*version:\s*"?(?<version>[^"\r\n]+)')
    if (-not $versionMatch.Success) {
        throw "Could not determine version from '$ManifestPath'."
    }

    return $versionMatch.Groups['version'].Value.Trim()
}

function Get-ConfigMap {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ConfigPath
    )

    $map = @{}
    if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) {
        return $map
    }

    foreach ($line in @(Get-Content -LiteralPath $ConfigPath -Encoding UTF8)) {
        $match = [regex]::Match($line, '^(?<key>[a-z_]+):\s*"?(?<value>[^"\r\n]*)"?\s*$')
        if ($match.Success) {
            $map[$match.Groups['key'].Value] = $match.Groups['value'].Value
        }
    }

    return $map
}

function Set-YamlScalarValue {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Content,

        [Parameter(Mandatory = $true)]
        [string]$Key,

        [Parameter(Mandatory = $true)]
        [string]$Value
    )

    $escapedKey = [regex]::Escape($Key)
    $replacement = '{0}: "{1}"' -f $Key, $Value.Replace('"', '\"')
    if ($Content -match ("(?m)^\s*{0}:\s*" -f $escapedKey)) {
        return [regex]::Replace($Content, "(?m)^\s*${escapedKey}:\s*.*$", $replacement)
    }

    $trimmed = $Content.TrimEnd()
    if ([string]::IsNullOrWhiteSpace($trimmed)) {
        return $replacement + [Environment]::NewLine
    }

    return $trimmed + [Environment]::NewLine + $replacement + [Environment]::NewLine
}

function Update-SpecrewConfig {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ConfigPath,

        [AllowNull()]
        [string]$SpecrewVersion,

        [AllowNull()]
        [string]$SpecKitVersion,

        [AllowNull()]
        [string]$SquadVersion
    )

    $existingContent = if (Test-Path -LiteralPath $ConfigPath -PathType Leaf) {
        Get-Content -LiteralPath $ConfigPath -Raw -Encoding UTF8
    }
    else {
        ''
    }

    $updatedContent = $existingContent
    $updatedContent = Set-YamlScalarValue -Content $updatedContent -Key 'schema' -Value 'v1'
    if (-not [string]::IsNullOrWhiteSpace($SpecrewVersion)) {
        $updatedContent = Set-YamlScalarValue -Content $updatedContent -Key 'specrew_version' -Value $SpecrewVersion
    }
    if (-not [string]::IsNullOrWhiteSpace($SpecKitVersion)) {
        $updatedContent = Set-YamlScalarValue -Content $updatedContent -Key 'speckit_version' -Value $SpecKitVersion
    }
    if (-not [string]::IsNullOrWhiteSpace($SquadVersion)) {
        $updatedContent = Set-YamlScalarValue -Content $updatedContent -Key 'squad_version' -Value $SquadVersion
    }

    if ($updatedContent -eq $existingContent) {
        return 'preserved'
    }

    [System.IO.File]::WriteAllText($ConfigPath, $updatedContent, [System.Text.UTF8Encoding]::new($false))
    return 'updated'
}

function Get-FirstNonEmptyOutputLine {
    param(
        [AllowEmptyCollection()]
        [string[]]$OutputLines
    )

    return @($OutputLines | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -First 1)[0]
}

function Get-VersionValidationResults {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ValidateScriptPath,

        [Parameter(Mandatory = $true)]
        [string]$MinimumSpecKitVersion,

        [Parameter(Mandatory = $true)]
        [string]$MinimumSquadVersion
    )

    # The validator prints the install and repair text; it names the paired SDK only when it is told it.
    $squadSdkVersion = [string](Get-SquadSdkVersionFor -CliVersion $MinimumSquadVersion)
    return @(
        & $ValidateScriptPath `
            -MinimumSpecKitVersion $MinimumSpecKitVersion `
            -MinimumSquadVersion $MinimumSquadVersion `
            -SquadSdkVersion $squadSdkVersion `
            -PassThru
    )
}

function Get-OverrideVersion {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    $value = [Environment]::GetEnvironmentVariable($Name, 'Process')
    if ([string]::IsNullOrWhiteSpace($value)) {
        return $null
    }

    return $value.Trim()
}

function Get-HighestSemanticVersion {
    param(
        [AllowEmptyCollection()]
        [string[]]$Candidates
    )

    $bestVersion = $null
    $bestText = $null
    foreach ($candidate in @($Candidates)) {
        if ([string]::IsNullOrWhiteSpace($candidate)) {
            continue
        }

        try {
            $parsed = Get-ParsedVersion -Value $candidate -Name 'candidate'
            if ($null -eq $bestVersion -or $parsed -gt $bestVersion) {
                $bestVersion = $parsed
                $bestText = $parsed.ToString()
            }
        }
        catch {
            continue
        }
    }

    return $bestText
}

function Get-LatestGitTagVersion {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Repository
    )

    $output = @(& git ls-remote --tags --refs $Repository 2>&1)
    if ((Get-NativeExitCode) -ne 0) {
        return $null
    }

    $versions = foreach ($line in $output) {
        $match = [regex]::Match([string]$line, 'refs/tags/(?<tag>v?\d+\.\d+\.\d+(?:\.\d+)?)$')
        if ($match.Success) {
            $match.Groups['tag'].Value
        }
    }

    return Get-HighestSemanticVersion -Candidates $versions
}

function Get-LatestNpmPackageVersion {
    param(
        [Parameter(Mandatory = $true)]
        [string]$PackageName
    )

    $output = @(& npm view $PackageName version 2>&1)
    if ((Get-NativeExitCode) -ne 0) {
        return $null
    }

    return Get-HighestSemanticVersion -Candidates $output
}

function Get-LatestVersionInfo {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('Specrew', 'Spec Kit', 'Squad')]
        [string]$Platform,

        [Parameter(Mandatory = $true)]
        [string]$RepoRoot,

        [Parameter(Mandatory = $true)]
        [string]$SpecrewVersion
    )

    switch ($Platform) {
        'Specrew' {
            $override = Get-OverrideVersion -Name 'SPECREW_UPDATE_LATEST_SPECREW'
            if ($override) {
                return [pscustomobject]@{
                    Version = $override
                    Source  = 'override'
                    Known   = $true
                }
            }

            # Check PSGallery first as the authoritative latest published source.
            $skip = if ($null -ne $SkipUpdateCheck) { [bool]$SkipUpdateCheck } else { $false }
            try {
                $psgInfo = Get-PSGalleryLatestVersion -ProjectRoot $RepoRoot -SkipCheck $skip
                if ($null -ne $psgInfo -and -not [string]::IsNullOrWhiteSpace($psgInfo.LatestVersion)) {
                    return [pscustomobject]@{
                        Version = $psgInfo.LatestVersion
                        Source  = $psgInfo.Source
                        Known   = $true
                    }
                }
            }
            catch {
                # Fall back on query failure
            }

            # Prefer the actually-installed module's manifest as the fallback "latest known" version.
            # Git tags lag behind real shipping (we ship 0.22.0 without yet tagging v0.22.0),
            # so origin-tags drift falsely reports older versions. Module manifest is authoritative.
            $moduleVersion = $null
            try {
                $moduleVersion = Get-SpecrewInstalledVersion -ProjectRoot $RepoRoot
            }
            catch {
                $moduleVersion = $null
            }

            if ($moduleVersion) {
                return [pscustomobject]@{
                    Version = $moduleVersion
                    Source  = 'module-manifest'
                    Known   = $true
                }
            }

            # Fall back to origin-tags only when no module manifest is reachable.
            $remoteUrl = @(& git -C $RepoRoot remote get-url origin 2>$null)
            $remoteVersion = if ((Get-NativeExitCode) -eq 0 -and $remoteUrl) {
                Get-LatestGitTagVersion -Repository ([string]$remoteUrl[0])
            }
            else {
                $null
            }

            if ($remoteVersion) {
                return [pscustomobject]@{
                    Version = $remoteVersion
                    Source  = 'origin-tags'
                    Known   = $true
                }
            }

            return [pscustomobject]@{
                Version = $SpecrewVersion
                Source  = 'local-source'
                Known   = $true
            }
        }
        'Spec Kit' {
            $override = Get-OverrideVersion -Name 'SPECREW_UPDATE_LATEST_SPECKIT'
            if ($override) {
                return [pscustomobject]@{
                    Version = $override
                    Source  = 'override'
                    Known   = $true
                }
            }

            $latest = Get-LatestGitTagVersion -Repository 'https://github.com/github/spec-kit.git'
            return [pscustomobject]@{
                Version = $latest
                Source  = if ($latest) { 'github-tags' } else { 'unavailable' }
                Known   = -not [string]::IsNullOrWhiteSpace($latest)
            }
        }
        'Squad' {
            $override = Get-OverrideVersion -Name 'SPECREW_UPDATE_LATEST_SQUAD'
            if ($override) {
                return [pscustomobject]@{
                    Version = $override
                    Source  = 'override'
                    Known   = $true
                }
            }

            $latest = Get-LatestNpmPackageVersion -PackageName '@bradygaster/squad-cli'
            return [pscustomobject]@{
                Version = $latest
                Source  = if ($latest) { 'npm' } else { 'unavailable' }
                Known   = -not [string]::IsNullOrWhiteSpace($latest)
            }
        }
    }
}

function Get-SpecKitInstallArguments {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Version
    )

    $gitReference = if ($Version.StartsWith('v', [System.StringComparison]::OrdinalIgnoreCase)) {
        $Version
    }
    else {
        'v{0}' -f $Version
    }

    return @(
        'tool',
        'install',
        '--force',
        'specify-cli',
        '--from',
        ('git+https://github.com/github/spec-kit.git@{0}' -f $gitReference)
    )
}

function Install-PlatformVersion {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('Spec Kit', 'Squad')]
        [string]$Platform,

        [Parameter(Mandatory = $true)]
        [string]$Version
    )

    switch ($Platform) {
        'Spec Kit' {
            if (-not (Get-Command -Name 'uv' -ErrorAction SilentlyContinue)) {
                throw "Cannot upgrade Spec Kit because 'uv' is unavailable."
            }

            & uv @(Get-SpecKitInstallArguments -Version $Version)
            if ((Get-NativeExitCode) -ne 0) {
                throw ("Failed to upgrade Spec Kit to {0}." -f $Version)
            }
        }
        'Squad' {
            if (-not (Get-Command -Name 'npm' -ErrorAction SilentlyContinue)) {
                throw "Cannot upgrade Squad because 'npm' is unavailable."
            }

            # The CLI and its paired SDK in one command: a later install of the CLI alone nests the newest SDK again.
            $squadArguments = @(Get-SquadInstallArguments -CliVersion $Version -SdkVersion (Get-SquadSdkVersionFor -CliVersion $Version))
            & npm @squadArguments
            if ((Get-NativeExitCode) -ne 0) {
                throw ("Failed to upgrade Squad to {0}." -f $Version)
            }
        }
    }
}

function Test-SquadNeedsRepair {
    # A Squad that is installed but does not work: `squad` is on PATH, the probe ran, and the CLI did not start or gave
    # no usable version (validate-versions.ps1's IsOperational). Such a Squad is reinstalled whatever its status reads:
    # a crashed CLI's output can carry another program's version (Node's, from the crash trace), and the project's
    # recorded squad_version says nothing about whether the CLI works. A Squad that is missing, a healthy Squad and
    # Spec Kit keep their existing paths.
    param(
        [Parameter(Mandatory = $true)]
        [string]$Platform,

        [AllowNull()]
        [object]$Validation
    )

    if ($Platform -ne 'Squad' -or $null -eq $Validation) {
        return $false
    }

    return ([bool]$Validation.IsInstalled -and -not [bool]$Validation.IsOperational)
}

function Get-RequestedScopes {
    param(
        [bool]$All,
        [bool]$Specrew,
        [bool]$Squad,
        [bool]$SpecKit
    )

    $selectedSpecific = @()
    if ($Specrew) { $selectedSpecific += 'Specrew' }
    if ($Squad) { $selectedSpecific += 'Squad' }
    if ($SpecKit) { $selectedSpecific += 'Spec Kit' }

    if ($All -and $selectedSpecific.Count -gt 0) {
        throw 'Use either --all or explicit platform flags, not both.'
    }

    if ($All) {
        return @('Specrew', 'Spec Kit', 'Squad')
    }

    if ($selectedSpecific.Count -gt 0) {
        return $selectedSpecific
    }

    return @('Specrew')
}

function Compare-VersionState {
    param(
        [AllowNull()]
        [string]$CurrentVersion,

        [AllowNull()]
        [string]$LatestVersion
    )

    if ([string]::IsNullOrWhiteSpace($LatestVersion)) {
        return 'unknown'
    }

    if ([string]::IsNullOrWhiteSpace($CurrentVersion)) {
        return 'not-installed'
    }

    try {
        $current = Get-ParsedVersion -Value $CurrentVersion -Name 'current'
        $latest = Get-ParsedVersion -Value $LatestVersion -Name 'latest'
        if ($current -lt $latest) {
            return 'update-available'
        }

        if ($current -gt $latest) {
            return 'ahead-of-known'
        }

        return 'current'
    }
    catch {
        return 'unknown'
    }
}

function Get-TemplateRefreshMappings {
    param(
        [Parameter(Mandatory = $true)]
        [string]$RootPath
    )

    return @(
        [pscustomobject]@{
            SourceRoot         = Join-Path -Path $RootPath -ChildPath 'templates\specify\templates'
            TargetRelativeRoot = '.specify\templates'
            SourceLabelRoot    = 'templates/specify/templates'
        }
        [pscustomobject]@{
            SourceRoot         = Join-Path -Path $RootPath -ChildPath 'templates\squad'
            TargetRelativeRoot = '.squad'
            SourceLabelRoot    = 'templates/squad'
        }
        [pscustomobject]@{
            SourceRoot         = Join-Path -Path $RootPath -ChildPath 'templates\github\workflows'
            TargetRelativeRoot = '.github\workflows'
            SourceLabelRoot    = 'templates/github/workflows'
        }
    )
}

function Get-TemplateInventory {
    param(
        [Parameter(Mandatory = $true)]
        [string]$RootPath,

        [Parameter(Mandatory = $true)]
        [string]$ProjectPath
    )

    $inventory = @{}
    foreach ($mapping in @(Get-TemplateRefreshMappings -RootPath $RootPath)) {
        if (-not (Test-Path -LiteralPath $mapping.SourceRoot -PathType Container)) {
            continue
        }

        $files = @(Get-ChildItem -LiteralPath $mapping.SourceRoot -File -Recurse | Sort-Object FullName)
        foreach ($file in $files) {
            $relativeSourcePath = [System.IO.Path]::GetRelativePath($mapping.SourceRoot, $file.FullName)
            $projectRelativePath = Join-Path -Path $mapping.TargetRelativeRoot -ChildPath $relativeSourcePath
            $normalizedKey = $projectRelativePath.Replace('/', '\')
            $inventory[$normalizedKey] = [pscustomobject]@{
                SourcePath          = $file.FullName
                RelativeSourcePath  = $relativeSourcePath.Replace('\', '/')
                ProjectRelativePath = $normalizedKey
                TargetPath          = Join-Path -Path $ProjectPath -ChildPath $projectRelativePath
                SourceTemplatePath  = '{0}/{1}' -f $mapping.SourceLabelRoot.TrimEnd('/'), $relativeSourcePath.Replace('\', '/')
            }
        }
    }

    return $inventory
}

function Get-NullableFileContent {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        return $null
    }

    # Get-Content -Raw gives nothing for an empty file; only a file that is not there may read as $null (feature 207 E131).
    $text = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    if ($null -eq $text) { return '' }
    return $text
}

function Get-FileSha256 {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        return $null
    }

    # CRLF counts as LF, as in Test-SameTemplateText; any other byte counts (Latin-1 keeps each byte as one character).
    $bytes = [System.Text.Encoding]::Latin1.GetBytes([System.Text.Encoding]::Latin1.GetString([System.IO.File]::ReadAllBytes($Path)).Replace("`r`n", "`n"))
    return [System.Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData($bytes))
}

function Test-SameTemplateText {
    # Git may write the project's files with CRLF (core.autocrlf, which specrew init sets on Windows) while the module ships LF, so CRLF
    # and LF are the same here (feature 207 E133). Everything else is compared character by character: -eq ignores the letter case, and
    # -ceq still ignores characters that do not show. $null (no file) is not an empty text.
    param(
        [AllowNull()]
        $Left,

        [AllowNull()]
        $Right
    )

    if ($null -eq $Left -or $null -eq $Right) {
        return ($null -eq $Left -and $null -eq $Right)
    }

    return [string]::Equals(([string]$Left).Replace("`r`n", "`n"), ([string]$Right).Replace("`r`n", "`n"), [StringComparison]::Ordinal)
}

function ConvertTo-ProjectLineEndings {
    # The text with the line ending that most lines of the project's file have; LF when there are as many of each.
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Text,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$ProjectContent
    )

    $withLf = $Text.Replace("`r`n", "`n")
    $crlfCount = [regex]::Matches($ProjectContent, "`r`n").Count
    $lfCount = [regex]::Matches($ProjectContent, "(?<!`r)`n").Count
    if ($crlfCount -gt $lfCount) {
        return $withLf.Replace("`n", "`r`n")
    }

    return $withLf
}

function Resolve-PreviousSpecrewRoot {
    param(
        [Parameter(Mandatory = $true)]
        [string]$CurrentRoot,

        [AllowNull()]
        [string]$CurrentVersion,

        [AllowNull()]
        [string]$ProjectVersion
    )

    if ([string]::IsNullOrWhiteSpace($ProjectVersion)) {
        return $null
    }

    if ($ProjectVersion -eq $CurrentVersion) {
        return $CurrentRoot
    }

    $parentRoot = Split-Path -Parent $CurrentRoot
    if ([string]::IsNullOrWhiteSpace($parentRoot)) {
        return $null
    }

    $candidateRoot = Join-Path -Path $parentRoot -ChildPath $ProjectVersion
    $candidateUpdateScript = Join-Path -Path $candidateRoot -ChildPath 'scripts\specrew-update.ps1'
    if ((Test-Path -LiteralPath $candidateRoot -PathType Container) -and (Test-Path -LiteralPath $candidateUpdateScript -PathType Leaf)) {
        return $candidateRoot
    }

    return $null
}

function Get-TemplateArtifactBaseName {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRelativePath
    )

    $trimmed = $ProjectRelativePath.TrimStart('.', '\', '/')
    $safeName = $trimmed -replace '[\\/:*?"<>|]+', '__'
    $safeName = $safeName.Trim('_')
    if ([string]::IsNullOrWhiteSpace($safeName)) {
        return 'template-refresh'
    }

    return $safeName
}

function Ensure-ParentDirectory {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $parent = Split-Path -Parent $Path
    if (-not [string]::IsNullOrWhiteSpace($parent) -and -not (Test-Path -LiteralPath $parent -PathType Container)) {
        $null = New-Item -ItemType Directory -Path $parent -Force
    }
}

function Format-ConflictArtifactContent {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$UserContent,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$ModuleContent,

        [Parameter(Mandatory = $true)]
        [string]$PreservedAt,

        [Parameter(Mandatory = $true)]
        [string]$ModuleVersion,

        [Parameter(Mandatory = $true)]
        [string]$SourceTemplatePath
    )

    $builder = [System.Text.StringBuilder]::new()
    $null = $builder.Append('<<<<<<< user-version (preserved at: ').Append($PreservedAt).Append(')').Append([Environment]::NewLine)
    $null = $builder.Append($UserContent)
    if (-not $UserContent.EndsWith("`n")) {
        $null = $builder.Append([Environment]::NewLine)
    }

    $null = $builder.Append('=======').Append([Environment]::NewLine)
    $null = $builder.Append($ModuleContent)
    if (-not $ModuleContent.EndsWith("`n")) {
        $null = $builder.Append([Environment]::NewLine)
    }

    $null = $builder.Append('>>>>>>> module-version (specrew_version: ').Append($ModuleVersion).Append(', source: ').Append($SourceTemplatePath).Append(')').Append([Environment]::NewLine)
    return $builder.ToString()
}

function Format-DeletionArtifactContent {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRelativePath,

        [Parameter(Mandatory = $true)]
        [string]$PreservedAt,

        [Parameter(Mandatory = $true)]
        [string]$PreviousVersion,

        [Parameter(Mandatory = $true)]
        [string]$CurrentVersion,

        [Parameter(Mandatory = $true)]
        [string]$SourceTemplatePath
    )

    return @(
        '# Specrew template deletion review'
        ''
        ('preserved_at_utc: {0}' -f $PreservedAt)
        ('template_path: {0}' -f $ProjectRelativePath)
        ('previous_specrew_version: {0}' -f $PreviousVersion)
        ('current_specrew_version: {0}' -f $CurrentVersion)
        ('previous_source: {0}' -f $SourceTemplatePath)
        'resolution: pending-manual-review'
        ''
        'The current Specrew module no longer ships this template.'
        'Review the preserved project file and decide whether to keep it, archive it, or remove it manually.'
    ) -join [Environment]::NewLine
}

function Get-TemplateChangeClassification {
    # $null means the file is not there. The three contents have no type: [string] would turn that into an empty text, and a file the
    # project does not have would read as one it emptied (feature 207 E131).
    param(
        [AllowNull()]
        $BaselineContent,

        [AllowNull()]
        $ProjectContent,

        [AllowNull()]
        $CurrentContent,

        [Parameter(Mandatory = $true)]
        [string]$CurrentVersion,

        [AllowNull()]
        [string]$ProjectVersion
    )

    if ($null -eq $CurrentContent) {
        return 'absent'
    }

    if ($null -eq $ProjectContent) {
        if ($null -eq $BaselineContent) {
            return 'new-template'
        }
        # Someone removed it. It comes back only when the template itself changed.
        if (Test-SameTemplateText $CurrentContent $BaselineContent) {
            return 'user-only'
        }

        return 'module-only'
    }

    if ($null -eq $BaselineContent) {
        if (Test-SameTemplateText $ProjectContent $CurrentContent) {
            return 'no-change'
        }

        if ($CurrentVersion -eq $ProjectVersion) {
            return 'user-only'
        }

        return 'both-modified'
    }

    $userChanged = -not (Test-SameTemplateText $ProjectContent $BaselineContent)
    $moduleChanged = -not (Test-SameTemplateText $CurrentContent $BaselineContent)

    if (-not $userChanged -and -not $moduleChanged) {
        return 'no-change'
    }
    if ($userChanged -and -not $moduleChanged) {
        return 'user-only'
    }
    if (-not $userChanged -and $moduleChanged) {
        return 'module-only'
    }

    return 'both-modified'
}

function Get-MissingTemplateDecision {
    # A template file the project does not have: 'write' it, leave it 'absent', or leave it absent and say so ('not-restored'). What
    # someone removed does not come back on every update (feature 207 E131; the reviewer session's ruling, 17 Dec).
    param(
        [Parameter(Mandatory = $true)][string]$ProjectPath,
        [Parameter(Mandatory = $true)][string]$ProjectRelativePath,
        [Parameter(Mandatory = $true)][hashtable]$PreviousInventory,
        [Parameter(Mandatory = $true)][string]$Classification
    )
    $parts = $ProjectRelativePath.Split('\')
    # The run says elsewhere that .squad or .specify is absent; its templates do not create it.
    if ($parts[0] -cin @('.squad', '.specify') -and -not (Test-Path -LiteralPath (Join-Path $ProjectPath $parts[0]) -PathType Container)) { return 'absent' }
    # init does not give a project on another forge the GitHub workflows, so update does not either.
    if ($ProjectRelativePath.StartsWith('.github\workflows\', [StringComparison]::Ordinal)) {
        $provider = Get-SpecrewTemplateDeploymentProvider -ProjectPath $ProjectPath
        if (-not [string]::IsNullOrWhiteSpace($provider) -and $provider -cne 'github') { return 'absent' }
    }
    # An agent someone removed as a whole stays removed, also when one of its files changed: no lone history.
    if ($parts.Count -ge 4 -and $parts[0] -ceq '.squad' -and $parts[1] -ceq 'agents' -and -not (Test-Path -LiteralPath (Join-Path $ProjectPath ('.squad/agents/{0}' -f $parts[2])) -PathType Container)) {
        $agentRoot = '.squad\agents\{0}\' -f $parts[2]
        if (@($PreviousInventory.Keys | Where-Object { $_.StartsWith($agentRoot, [StringComparison]::Ordinal) }).Count -gt 0) { return 'not-restored' }
    }
    if ($Classification -eq 'user-only') { return 'not-restored' }
    return 'write'
}

function Invoke-TemplateRefresh {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectPath,

        [Parameter(Mandatory = $true)]
        [string]$CurrentRoot,

        [AllowNull()]
        [string]$PreviousRoot,

        [Parameter(Mandatory = $true)]
        [string]$CurrentVersion,

        [AllowNull()]
        [string]$ProjectVersion
    )

    $actions = [System.Collections.ArrayList]::new()
    $artifactRoot = Join-Path -Path $ProjectPath -ChildPath '.specrew\template-conflicts'
    $currentInventory = Get-TemplateInventory -RootPath $CurrentRoot -ProjectPath $ProjectPath
    $previousInventory = if ($PreviousRoot) {
        Get-TemplateInventory -RootPath $PreviousRoot -ProjectPath $ProjectPath
    }
    else {
        @{}
    }

    if ($PreviousRoot -or $currentVersion -eq $ProjectVersion) {
        foreach ($projectRelativePath in @($currentInventory.Keys | Sort-Object)) {
            $currentTemplate = $currentInventory[$projectRelativePath]
            $previousTemplate = if ($previousInventory.ContainsKey($projectRelativePath)) { $previousInventory[$projectRelativePath] } else { $null }
            $baselineContent = if ($null -ne $previousTemplate) { Get-NullableFileContent -Path $previousTemplate.SourcePath } else { $null }
            $projectContent = Get-NullableFileContent -Path $currentTemplate.TargetPath
            $currentContent = Get-NullableFileContent -Path $currentTemplate.SourcePath
            $classification = Get-TemplateChangeClassification `
                -BaselineContent $baselineContent `
                -ProjectContent $projectContent `
                -CurrentContent $currentContent `
                -CurrentVersion $CurrentVersion `
                -ProjectVersion $ProjectVersion

            if ($null -eq $projectContent) {
                $decision = Get-MissingTemplateDecision -ProjectPath $ProjectPath -ProjectRelativePath $currentTemplate.ProjectRelativePath -PreviousInventory $previousInventory -Classification $classification
                if ($decision -eq 'not-restored') {
                    $null = $actions.Add([pscustomobject]@{
                            Action   = 'template-not-restored'
                            Detail   = ('{0} is missing in this project and was not restored' -f $currentTemplate.ProjectRelativePath)
                            Template = $currentTemplate.ProjectRelativePath
                        })
                }
                if ($decision -ne 'write') { continue }
            }
            elseif (Test-SpecrewProjectAgentFile -TargetPath $currentTemplate.TargetPath) { continue }

            switch ($classification) {
                'module-only' {
                    Ensure-ParentDirectory -Path $currentTemplate.TargetPath
                    if ($null -ne $projectContent) { $currentContent = ConvertTo-ProjectLineEndings -Text $currentContent -ProjectContent $projectContent }
                    Write-Utf8FileAtomic -Path $currentTemplate.TargetPath -Content $currentContent
                    $null = $actions.Add([pscustomobject]@{
                            Action   = 'template-updated'
                            Detail   = $currentTemplate.ProjectRelativePath
                            Template = $currentTemplate.ProjectRelativePath
                        })
                }
                'new-template' {
                    Ensure-ParentDirectory -Path $currentTemplate.TargetPath
                    Write-Utf8FileAtomic -Path $currentTemplate.TargetPath -Content $currentContent
                    $null = $actions.Add([pscustomobject]@{
                            Action   = 'template-added'
                            Detail   = $currentTemplate.ProjectRelativePath
                            Template = $currentTemplate.ProjectRelativePath
                        })
                }
                'both-modified' {
                    $preservedAt = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
                    $artifactBaseName = Get-TemplateArtifactBaseName -ProjectRelativePath $currentTemplate.ProjectRelativePath
                    $artifactPath = Join-Path -Path $artifactRoot -ChildPath ('{0}.conflict' -f $artifactBaseName)
                    $conflictContent = Format-ConflictArtifactContent `
                        -UserContent $projectContent `
                        -ModuleContent $currentContent `
                        -PreservedAt $preservedAt `
                        -ModuleVersion $CurrentVersion `
                        -SourceTemplatePath $currentTemplate.SourceTemplatePath
                    $conflictContent = ConvertTo-ProjectLineEndings -Text $conflictContent -ProjectContent $projectContent

                    Write-Utf8FileAtomic -Path $artifactPath -Content $conflictContent
                    Write-Utf8FileAtomic -Path $currentTemplate.TargetPath -Content $conflictContent
                    $null = $actions.Add([pscustomobject]@{
                            Action   = 'template-conflict'
                            Detail   = ('{0} -> {1}' -f $currentTemplate.ProjectRelativePath, $artifactPath)
                            Template = $currentTemplate.ProjectRelativePath
                        })
                }
            }
        }

        foreach ($projectRelativePath in @($previousInventory.Keys | Sort-Object)) {
            if ($currentInventory.ContainsKey($projectRelativePath)) {
                continue
            }

            $previousTemplate = $previousInventory[$projectRelativePath]
            if (-not (Test-Path -LiteralPath $previousTemplate.TargetPath -PathType Leaf) -or (Test-SpecrewProjectAgentFile -TargetPath $previousTemplate.TargetPath)) {
                continue
            }

            $previousSourceHash = Get-FileSha256 -Path $previousTemplate.SourcePath
            $projectFileHash = Get-FileSha256 -Path $previousTemplate.TargetPath
            if ($null -ne $previousSourceHash -and $previousSourceHash -eq $projectFileHash) {
                Remove-Item -LiteralPath $previousTemplate.TargetPath -Force
                $null = $actions.Add([pscustomobject]@{
                        Action   = 'template-retired-removed'
                        Detail   = $projectRelativePath
                        Template = $projectRelativePath
                    })
                continue
            }

            $preservedAt = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
            $artifactBaseName = Get-TemplateArtifactBaseName -ProjectRelativePath $projectRelativePath
            $artifactPath = Join-Path -Path $artifactRoot -ChildPath ('{0}.deletion' -f $artifactBaseName)
            $artifactContent = Format-DeletionArtifactContent `
                -ProjectRelativePath $projectRelativePath `
                -PreservedAt $preservedAt `
                -PreviousVersion $(if ($ProjectVersion) { $ProjectVersion } else { 'unknown' }) `
                -CurrentVersion $CurrentVersion `
                -SourceTemplatePath $previousTemplate.SourceTemplatePath

            Write-Utf8FileAtomic -Path $artifactPath -Content $artifactContent
            Write-Warning ("Retired Specrew template '{0}' was user-modified; preserving it for manual review. Evidence: '{1}'." -f $projectRelativePath, $artifactPath)
            $null = $actions.Add([pscustomobject]@{
                    Action   = 'template-retired-warning'
                    Detail   = ('WARN: retired user-modified template preserved: {0} -> {1}' -f $projectRelativePath, $artifactPath)
                    Template = $projectRelativePath
                })
        }
    }
    else {
        $null = $actions.Add([pscustomobject]@{
                Action   = 'template-baseline-unavailable'
                Detail   = ('Could not locate module version {0}; template refresh fell back to managed asset updates only.' -f $ProjectVersion)
                Template = $null
            })
    }

    return $actions
}

$parsedArgs = Convert-UnixStyleArguments `
    -ProjectPath $ProjectPath `
    -InfoMode $InfoMode.IsPresent `
    -All $All.IsPresent `
    -Specrew $Specrew.IsPresent `
    -Squad $Squad.IsPresent `
    -SpecKit $SpecKit.IsPresent `
    -SkipUpdateCheck $SkipUpdateCheck.IsPresent `
    -UpstreamLatest $UpstreamLatest.IsPresent `
    -Help $Help.IsPresent `
    -CliArgs $CliArgs

$ProjectPath = $parsedArgs.ProjectPath
$InfoMode = [bool]$parsedArgs.InfoMode
$All = [bool]$parsedArgs.All
$Specrew = [bool]$parsedArgs.Specrew
$Squad = [bool]$parsedArgs.Squad
$SpecKit = [bool]$parsedArgs.SpecKit
$SkipUpdateCheck = [bool]$parsedArgs.SkipUpdateCheck
$UpstreamLatest = [bool]$parsedArgs.UpstreamLatest
$Help = [bool]$parsedArgs.Help

if ($Help) {
    Show-Usage
    exit 0
}

$resolvedProjectPath = Resolve-ProjectPath -Path $ProjectPath
$repoRoot = Split-Path -Parent $PSScriptRoot
$configPath = Join-Path $resolvedProjectPath '.specrew\config.yml'
$specrewManifestPath = Join-Path $repoRoot 'extensions\specrew-speckit\extension.yml'
$validateVersionsScript = Join-Path $repoRoot 'extensions\specrew-speckit\scripts\validate-versions.ps1'
$deploySpeckitExtensionScript = Join-Path $repoRoot 'extensions\specrew-speckit\scripts\deploy-speckit-extension.ps1'
$deploySquadRuntimeScript = Join-Path $repoRoot 'extensions\specrew-speckit\scripts\deploy-squad-runtime.ps1'

# Load module-side supported-versions declaration (Proposal 079). Maintainer-managed
# data shipped with the module. Falls back to historical hardcoded mins if the file
# is missing or malformed (graceful degradation; warns the user).
$supportedVersions = Get-SpecrewSupportedVersions
if ($null -ne $supportedVersions) {
    $minimumSpecKitVersion = $supportedVersions.Speckit.Min
    $minimumSquadVersion = $supportedVersions.Squad.Min
}
else {
    Write-Warning "Could not load module-side scripts/internal/supported-versions.yml. Falling back to historical minimums (Spec Kit 0.12.9 / Squad 0.11.0); --info status will use two-state model."
    $minimumSpecKitVersion = '0.12.9'
    $minimumSquadVersion = '0.11.0'
}

foreach ($requiredPath in @($specrewManifestPath, $validateVersionsScript, $deploySpeckitExtensionScript, $deploySquadRuntimeScript)) {
    if (-not (Test-Path -LiteralPath $requiredPath -PathType Leaf)) {
        Write-Error ("Required helper is missing: {0}" -f $requiredPath)
        exit 1
    }
}

if (-not (Test-Path -LiteralPath $resolvedProjectPath -PathType Container)) {
    Write-Error ("Project path does not exist: {0}" -f $resolvedProjectPath)
    exit 1
}

if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
    Write-Error ("Project is not Specrew-managed. Missing '{0}'." -f $configPath)
    exit 1
}

$scopes = @()
try {
    $scopes = @(Get-RequestedScopes -All $All -Specrew $Specrew -Squad $Squad -SpecKit $SpecKit)
}
catch {
    Write-Error $_.Exception.Message
    exit 1
}

$projectConfig = Get-ConfigMap -ConfigPath $configPath
$sourceSpecrewVersion = Get-ExtensionVersion -ManifestPath $specrewManifestPath
$projectSpecrewBaselineVersion = if ($projectConfig.ContainsKey('specrew_version')) {
    [string]$projectConfig['specrew_version']
}
else {
    $null
}
$deployedSpecrewManifestPath = Join-Path $resolvedProjectPath '.specify\extensions\specrew-speckit\extension.yml'
$currentSpecrewVersion = if (Test-Path -LiteralPath $deployedSpecrewManifestPath -PathType Leaf) {
    Get-ExtensionVersion -ManifestPath $deployedSpecrewManifestPath
}
elseif ($projectSpecrewBaselineVersion) {
    $projectSpecrewBaselineVersion
}
else {
    $null
}

if (-not $InfoMode) {
    $downgradeGuard = Get-SpecrewUpdateDowngradeGuardResult `
        -RunningVersion $sourceSpecrewVersion `
        -ProjectBaselineVersion $projectSpecrewBaselineVersion

    if ($downgradeGuard.ShouldRefuse) {
        Write-SpecrewUpdateDowngradeRefusal `
            -GuardResult $downgradeGuard `
            -RunningVersion $sourceSpecrewVersion `
            -ProjectBaselineVersion $projectSpecrewBaselineVersion
        exit 1
    }
}

$validationResults = @()
try {
    $validationResults = @(Get-VersionValidationResults -ValidateScriptPath $validateVersionsScript -MinimumSpecKitVersion $minimumSpecKitVersion -MinimumSquadVersion $minimumSquadVersion)
}
catch {
    Write-Error ("Failed to probe installed Spec Kit / Squad versions. {0}" -f $_.Exception.Message)
    exit 1
}

$validationByPlatform = @{}
foreach ($result in $validationResults) {
    $validationByPlatform[$result.Platform] = $result
}

$latestByPlatform = @{
    'Specrew'  = Get-LatestVersionInfo -Platform 'Specrew' -RepoRoot $repoRoot -SpecrewVersion $sourceSpecrewVersion
    'Spec Kit' = Get-LatestVersionInfo -Platform 'Spec Kit' -RepoRoot $repoRoot -SpecrewVersion $sourceSpecrewVersion
    'Squad'    = Get-LatestVersionInfo -Platform 'Squad' -RepoRoot $repoRoot -SpecrewVersion $sourceSpecrewVersion
}

$specKitCurrent = if ($validationByPlatform.ContainsKey('Spec Kit') -and $validationByPlatform['Spec Kit'].Version) {
    [string]$validationByPlatform['Spec Kit'].Version
} elseif ($projectConfig.ContainsKey('speckit_version')) {
    [string]$projectConfig['speckit_version']
} else {
    $null
}

$squadCurrent = if ($validationByPlatform.ContainsKey('Squad') -and $validationByPlatform['Squad'].Version) {
    [string]$validationByPlatform['Squad'].Version
} elseif ($projectConfig.ContainsKey('squad_version')) {
    [string]$projectConfig['squad_version']
} else {
    $null
}

$specKitUpstream = if ($latestByPlatform['Spec Kit'].Known) { [string]$latestByPlatform['Spec Kit'].Version } else { $null }
$squadUpstream = if ($latestByPlatform['Squad'].Known) { [string]$latestByPlatform['Squad'].Version } else { $null }

# Proposal 079: LatestSupported = max_tested from supported-versions.yml; UpstreamLatest = upstream-latest (advisory).
# For Specrew itself, the supported-versions matrix does not apply (Specrew defines itself); LatestSupported mirrors UpstreamLatest.
$specKitMaxTested = if ($null -ne $supportedVersions) { [string]$supportedVersions.Speckit.MaxTested } else { $null }
$squadMaxTested = if ($null -ne $supportedVersions) { [string]$supportedVersions.Squad.MaxTested } else { $null }

# Proposal 079 AC5: --upstream-latest opts into the historical two-state model.
# Status reflects current-vs-upstream comparison (not current-vs-max_tested).
$specKitStatus = if ($null -ne $supportedVersions -and -not $UpstreamLatest) {
    Get-SpecrewVersionStatus -Current $specKitCurrent -Min $supportedVersions.Speckit.Min -MaxTested $specKitMaxTested
} else {
    Compare-VersionState -CurrentVersion $specKitCurrent -LatestVersion $specKitUpstream
}

$squadStatus = if ($null -ne $supportedVersions -and -not $UpstreamLatest) {
    Get-SpecrewVersionStatus -Current $squadCurrent -Min $supportedVersions.Squad.Min -MaxTested $squadMaxTested
} else {
    Compare-VersionState -CurrentVersion $squadCurrent -LatestVersion $squadUpstream
}

$infoRows = @(
    [pscustomobject]@{
        Platform        = 'Specrew'
        Current         = if ($currentSpecrewVersion) { $currentSpecrewVersion } else { 'not-recorded' }
        LatestSupported = if ($latestByPlatform['Specrew'].Known) { $latestByPlatform['Specrew'].Version } else { 'unavailable' }
        UpstreamLatest  = if ($latestByPlatform['Specrew'].Known) { $latestByPlatform['Specrew'].Version } else { 'unavailable' }
        Status          = Compare-VersionState -CurrentVersion $currentSpecrewVersion -LatestVersion $latestByPlatform['Specrew'].Version
        Source          = $latestByPlatform['Specrew'].Source
    }
    [pscustomobject]@{
        Platform        = 'Spec Kit'
        Current         = if ($specKitCurrent) { $specKitCurrent } else { 'not-installed' }
        LatestSupported = if ($specKitMaxTested) { $specKitMaxTested } else { 'unavailable' }
        UpstreamLatest  = if ($specKitUpstream) { $specKitUpstream } else { 'unavailable' }
        Status          = $specKitStatus
        Source          = $latestByPlatform['Spec Kit'].Source
    }
    [pscustomobject]@{
        Platform        = 'Squad'
        Current         = if ($squadCurrent) { $squadCurrent } else { 'not-installed' }
        LatestSupported = if ($squadMaxTested) { $squadMaxTested } else { 'unavailable' }
        UpstreamLatest  = if ($squadUpstream) { $squadUpstream } else { 'unavailable' }
        Status          = $squadStatus
        Source          = $latestByPlatform['Squad'].Source
    }
)

if ($InfoMode) {
    Write-Host ("Version info for {0}" -f $resolvedProjectPath) -ForegroundColor Green
    $infoRows | Format-Table -AutoSize

    # Proposal 079 AC5: when --upstream-latest is set, the user has opted into upstream-prominent display.
    # Suppress the advisory text (no need to warn about something the user explicitly chose to see).
    # Proposal 079: Advisory line when upstream beyond max_tested OR notes set on the supported declaration.
    if ($null -ne $supportedVersions -and -not $UpstreamLatest) {
        $advisoryLines = @()
        foreach ($advisoryRow in @(
            [pscustomobject]@{ Platform = 'Spec Kit'; Current = $specKitCurrent; MaxTested = $specKitMaxTested; Upstream = $specKitUpstream; Notes = $supportedVersions.Speckit.Notes; Status = $specKitStatus }
            [pscustomobject]@{ Platform = 'Squad';    Current = $squadCurrent;   MaxTested = $squadMaxTested;   Upstream = $squadUpstream;   Notes = $supportedVersions.Squad.Notes;   Status = $squadStatus }
        )) {
            $upstreamBeyond = $false
            if ($advisoryRow.MaxTested -and $advisoryRow.Upstream) {
                $maxParsed = ConvertTo-SpecrewSemanticVersion -Value $advisoryRow.MaxTested
                $upstreamParsed = ConvertTo-SpecrewSemanticVersion -Value $advisoryRow.Upstream
                if ($maxParsed -and $upstreamParsed -and ($upstreamParsed -gt $maxParsed)) {
                    $upstreamBeyond = $true
                }
            }

            if ($upstreamBeyond) {
                $advisoryLines += ("Note: {0} {1} is available upstream but Specrew has validated only through {2}. Status '{3}' reflects this. Upgrading beyond {2} is at your own risk; consider waiting for a Specrew release that validates against {1}." -f $advisoryRow.Platform, $advisoryRow.Upstream, $advisoryRow.MaxTested, $advisoryRow.Status)
            }

            if (-not [string]::IsNullOrWhiteSpace($advisoryRow.Notes)) {
                $advisoryLines += ("Note ({0}): {1}" -f $advisoryRow.Platform, $advisoryRow.Notes)
            }
        }

        foreach ($advisoryLine in $advisoryLines) {
            Write-Host $advisoryLine -ForegroundColor Yellow
        }
    }

    exit 0
}

$summary = [System.Collections.ArrayList]::new()
$installFailureMessage = $null
# Feature 207 T007 (E01): the hook step's actions, kept so a failed host is reported as the update's last lines and
# makes it end nonzero, as a failed platform install does.
$hookDeploymentActions = @()
$previousSpecrewRoot = Resolve-PreviousSpecrewRoot `
    -CurrentRoot $repoRoot `
    -CurrentVersion $sourceSpecrewVersion `
    -ProjectVersion $currentSpecrewVersion

if ($scopes -contains 'Specrew') {
    $versionTransition = if ([string]::IsNullOrWhiteSpace($currentSpecrewVersion)) {
        'not-recorded -> {0}' -f $sourceSpecrewVersion
    }
    else {
        '{0} -> {1}' -f $currentSpecrewVersion, $sourceSpecrewVersion
    }

    $null = $summary.Add([pscustomobject]@{
            Platform = 'Specrew'
            Action   = 'module-version-detected'
            Detail   = $versionTransition
        })
}

if ($scopes -contains 'Specrew') {
    if (Test-Path -LiteralPath (Join-Path $resolvedProjectPath '.specify') -PathType Container) {
        # Feature 171 (T017): capture refocus-catalog user keys BEFORE the wholesale
        # mirror so per-trigger disables + user provider rows survive the update
        # (managed-with-overlay; update never silently flips a disable decision).
        . (Join-Path $repoRoot 'scripts\internal\refocus-deploy-integration.ps1')
        $refocusOverlay = Get-RefocusCatalogOverlay -ProjectPath $resolvedProjectPath

        $specKitDeploymentActions = @(
            & $deploySpeckitExtensionScript `
                -ProjectPath $resolvedProjectPath `
                -RefreshExisting `
                -PassThru
        )

        if (Set-RefocusCatalogOverlay -ProjectPath $resolvedProjectPath -Overlay $refocusOverlay) {
            $null = $summary.Add([pscustomobject]@{ Platform = 'Specrew'; Action = 'refocus-catalog-overlay'; Detail = 'user trigger flags/provider rows re-applied after canonical refresh' })
        }

        foreach ($action in $specKitDeploymentActions) {
            $null = $summary.Add([pscustomobject]@{
                    Platform = 'Specrew'
                    Action   = [string]$action.Action
                    Detail   = [string]$action.Path
                })
        }
    }
    else {
        $null = $summary.Add([pscustomobject]@{
                Platform = 'Specrew'
                Action   = 'skipped'
                Detail   = '.specify is absent in this project'
            })
    }

    if (Test-Path -LiteralPath (Join-Path $resolvedProjectPath '.squad') -PathType Container) {
        $squadDeploymentActions = @(
            & $deploySquadRuntimeScript `
                -ProjectPath $resolvedProjectPath `
                -PassThru
        )

        foreach ($action in $squadDeploymentActions) {
            $null = $summary.Add([pscustomobject]@{
                    Platform = 'Specrew'
                    Action   = [string]$action.Action
                    Detail   = [string]$action.Path
                })
        }

        $null = $summary.Add([pscustomobject]@{
                Platform = 'Specrew'
                Action   = 'slash-surface-refreshed'
                Detail   = '/specrew-where, /specrew-status, /specrew-update, /specrew-team, /specrew-review, /specrew-help, /specrew-version across .claude/skills, .github/skills, and .agents/skills'
            })
    }
    else {
        $null = $summary.Add([pscustomobject]@{
                Platform = 'Specrew'
                Action   = 'skipped'
                Detail   = '.squad is absent in this project'
            })
    }

    # Feature 171 (T017): deploy refocus hooks AFTER the Squad-runtime refresh that
    # provisions .claude/skills (and therefore .claude). claude detection is
    # directory-based, so deploying earlier would skip Claude on a workspace that only
    # gains .claude during THIS update (PR #2152 codex review — same ordering the init
    # path already uses). Fail-open; respects recorded opt-outs.
    if (Test-Path -LiteralPath (Join-Path $resolvedProjectPath '.specify') -PathType Container) {
        . (Join-Path $repoRoot 'scripts\internal\refocus-deploy-integration.ps1')
        $hookDeploymentActions = @(Invoke-RefocusHookDeployment -ProjectPath $resolvedProjectPath -DeployScriptPath (Join-Path $repoRoot 'scripts\internal\deploy-refocus-hooks.ps1'))
        foreach ($hookAction in $hookDeploymentActions) {
            $null = $summary.Add([pscustomobject]@{ Platform = 'Specrew'; Action = [string]$hookAction.Action; Detail = ('{0}: {1}' -f $hookAction.HostKind, $hookAction.Detail) })
        }
        # A host whose hooks were not replaced ('refocus-hooks-failed') is reported after the summary, as the last lines.

        # F-184 iter-002 (T003, FR-016): refresh the coordinator instruction section in each
        # supported host's InstructionsFile from the packaged single source. Host-neutral,
        # preserves user content, idempotent.
        . (Join-Path $repoRoot 'scripts\internal\instruction-deploy.ps1')
        foreach ($ia in @(Invoke-SpecrewInstructionDeployment -ProjectPath $resolvedProjectPath)) {
            $null = $summary.Add([pscustomobject]@{ Platform = 'Specrew'; Action = [string]$ia.Action; Detail = ('{0}: {1}' -f $ia.HostKind, $ia.Detail) })
        }
    }

    $templateRefreshActions = @(
        Invoke-TemplateRefresh `
            -ProjectPath $resolvedProjectPath `
            -CurrentRoot $repoRoot `
            -PreviousRoot $previousSpecrewRoot `
            -CurrentVersion $sourceSpecrewVersion `
            -ProjectVersion $currentSpecrewVersion
    )

    foreach ($action in $templateRefreshActions) {
        $null = $summary.Add([pscustomobject]@{
                Platform = 'Specrew'
                Action   = [string]$action.Action
                Detail   = [string]$action.Detail
            })
    }

    # Managed Specrew-owned templates have now passed through their existing
    # hash-aware refresh policy. The consumer checker is intentionally advisory:
    # it flags authored project files but never rewrites them.
    $consumerAssumptionChecker = Join-Path $resolvedProjectPath '.specify/extensions/specrew-speckit/scripts/test-consumer-assumptions.ps1'
    if (Test-Path -LiteralPath $consumerAssumptionChecker -PathType Leaf) {
        $consumerAssumptionResult = & $consumerAssumptionChecker -ProjectPath $resolvedProjectPath -PassThru
        $consumerAssumptionDetail = if (-not $consumerAssumptionResult.rules_valid) {
            'rule surface unavailable; advisory warning emitted and user files preserved'
        }
        elseif ([int]$consumerAssumptionResult.finding_count -eq 0) {
            "clean: $([int]$consumerAssumptionResult.scanned_files) consumer files checked after managed refresh"
        }
        else {
            "$([int]$consumerAssumptionResult.finding_count) advisory finding(s); user files preserved"
        }
        $null = $summary.Add([pscustomobject]@{
                Platform = 'Specrew'
                Action   = 'consumer-assumption-advisory'
                Detail   = $consumerAssumptionDetail
            })
    }
    else {
        $null = $summary.Add([pscustomobject]@{
                Platform = 'Specrew'
                Action   = 'consumer-assumption-advisory'
                Detail   = 'checker unavailable after extension refresh; user files preserved'
            })
    }

    . (Join-Path $repoRoot 'scripts\internal\continuous-co-review\verification-plan-materializer.ps1')
    $verificationPlanSetup = Invoke-ContinuousCoReviewVerificationPlanMaterialization -RepoRoot $resolvedProjectPath
    $null = $summary.Add([pscustomobject]@{
            Platform = 'Specrew'
            Action   = 'verification-plan'
            Detail   = ("{0}: {1}" -f $verificationPlanSetup.Action, $(if ($verificationPlanSetup.Warning) { $verificationPlanSetup.Warning } else { $verificationPlanSetup.State }))
        })

    # Feature 202 T022 (FR-033, DA-5): the shared receipt-outcomes journal is retired - each session keeps its outcome in
    # its own folder now. It is deleted rather than left behind, because agents read runtime files directly and a stale
    # journal would be read as current.
    $retiredReceiptJournal = Join-Path $resolvedProjectPath '.specrew/runtime/workshop-receipt-outcomes.jsonl'
    if (Test-Path -LiteralPath $retiredReceiptJournal -PathType Leaf) {
        try {
            Remove-Item -LiteralPath $retiredReceiptJournal -Force -ErrorAction Stop
            $null = $summary.Add([pscustomobject]@{
                    Platform = 'Specrew'
                    Action   = 'runtime-retired-removed'
                    Detail   = '.specrew/runtime/workshop-receipt-outcomes.jsonl: no longer used; each session keeps its reply outcomes in its own folder'
                })
        }
        catch {
            $null = $summary.Add([pscustomobject]@{
                    Platform = 'Specrew'
                    Action   = 'runtime-retired-warning'
                    Detail   = ('.specrew/runtime/workshop-receipt-outcomes.jsonl could not be removed ({0}); nothing reads or writes it any more' -f $_.Exception.Message)
                })
        }
    }
}

foreach ($platform in @('Spec Kit', 'Squad')) {
    if ($scopes -notcontains $platform) {
        continue
    }

    $latestInfo = $latestByPlatform[$platform]
    $platformMaxTested = if ($platform -eq 'Spec Kit') { $specKitMaxTested } else { $squadMaxTested }

    # Proposal 079: default upgrade target is LatestSupported (max_tested).
    # --upstream-latest opts into the historical behavior (upstream-latest).
    # Fall back to upstream-latest if max_tested is unavailable (supported-versions.yml missing).
    $upgradeTarget = if ($UpstreamLatest -and $latestInfo.Known) {
        [string]$latestInfo.Version
    }
    elseif ($platformMaxTested) {
        $platformMaxTested
    }
    elseif ($latestInfo.Known) {
        [string]$latestInfo.Version
    }
    else {
        $null
    }

    if (-not $upgradeTarget) {
        Write-Error ("Cannot update {0} because no upgrade target could be determined (supported-versions.yml missing and upstream-latest unavailable)." -f $platform)
        exit 1
    }

    $currentVersion = if ($validationByPlatform.ContainsKey($platform)) {
        [string]$validationByPlatform[$platform].Version
    }
    else {
        $null
    }

    $platformStatus = if ($platform -eq 'Spec Kit') { $specKitStatus } else { $squadStatus }

    # An installed Squad that does not work is reinstalled, and the output says so: the status above can read
    # "current" (from the recorded squad_version) or "ahead-of-supported" (from a version in the crash output).
    $platformValidation = if ($validationByPlatform.ContainsKey($platform)) { $validationByPlatform[$platform] } else { $null }
    $repairDetail = $null
    if (Test-SquadNeedsRepair -Platform $platform -Validation $platformValidation) {
        $repairCommand = Get-SquadInstallCommandText -CliVersion $upgradeTarget -SdkVersion (Get-SquadSdkVersionFor -CliVersion $upgradeTarget)
        $probeDetail = if ($platformValidation.ProbeError) { [string]$platformValidation.ProbeError } else { 'it gave no usable version' }
        Write-Host ("Squad is installed but the 'squad' command does not work ({0}). Reinstalling it: {1}" -f $probeDetail, $repairCommand) -ForegroundColor Yellow
        $repairDetail = "was installed but not working; reinstalled: {0}" -f $repairCommand
    }

    # Skip upgrade when already current OR ahead of supported (user intentionally beyond max_tested).
    # ahead-of-supported requires --upstream-latest to actually do anything (and even then, upstream might equal current).
    if (-not $repairDetail -and $platformStatus -eq 'current') {
        $null = $summary.Add([pscustomobject]@{
                Platform = $platform
                Action   = 'already-current'
                Detail   = $upgradeTarget
            })
        continue
    }

    if (-not $repairDetail -and $platformStatus -eq 'ahead-of-supported' -and -not $UpstreamLatest) {
        $null = $summary.Add([pscustomobject]@{
                Platform = $platform
                Action   = 'ahead-of-supported'
                Detail   = ("Current {0} is beyond Specrew-validated max_tested {1}. Use --upstream-latest to target upstream. No action taken." -f $currentVersion, $platformMaxTested)
            })
        continue
    }

    try {
        Install-PlatformVersion -Platform $platform -Version $upgradeTarget
        $null = $summary.Add([pscustomobject]@{
                Platform = $platform
                Action   = if ($repairDetail) { 'repaired' } else { 'upgraded' }
                Detail   = if ($repairDetail) { $repairDetail } else { $upgradeTarget }
            })
    }
    catch {
        $installFailureMessage = $_.Exception.Message
        $null = $summary.Add([pscustomobject]@{
                Platform = $platform
                Action   = 'failed'
                Detail   = $installFailureMessage
            })
        break
    }
}

$postValidationResults = @()
try {
    $postValidationResults = @(Get-VersionValidationResults -ValidateScriptPath $validateVersionsScript -MinimumSpecKitVersion $minimumSpecKitVersion -MinimumSquadVersion $minimumSquadVersion)
}
catch {
    Write-Error ("Failed to refresh recorded versions after update. {0}" -f $_.Exception.Message)
    exit 1
}

$postValidationByPlatform = @{}
foreach ($result in $postValidationResults) {
    $postValidationByPlatform[$result.Platform] = $result
}

$configAction = Update-SpecrewConfig `
    -ConfigPath $configPath `
    -SpecrewVersion $(if ($scopes -contains 'Specrew') { $sourceSpecrewVersion } else { $null }) `
    -SpecKitVersion $(if ($postValidationByPlatform.ContainsKey('Spec Kit')) { [string]$postValidationByPlatform['Spec Kit'].Version } elseif ($projectConfig.ContainsKey('speckit_version')) { [string]$projectConfig['speckit_version'] } else { $null }) `
    -SquadVersion $(if ($postValidationByPlatform.ContainsKey('Squad')) { [string]$postValidationByPlatform['Squad'].Version } elseif ($projectConfig.ContainsKey('squad_version')) { [string]$projectConfig['squad_version'] } else { $null })

$null = $summary.Add([pscustomobject]@{
        Platform = 'Specrew'
        Action   = $configAction
        Detail   = $configPath
    })

Write-Host ("Update summary for {0}" -f $resolvedProjectPath) -ForegroundColor Green
$summary | Format-Table -AutoSize

$otherUpdates = @($infoRows | Where-Object { $scopes -notcontains $_.Platform -and ($_.Status -eq 'update-available' -or $_.Status -eq 'update-available-supported') })
if ($otherUpdates.Count -gt 0) {
    Write-Host ''
    Write-Host 'Additional platform updates are available:' -ForegroundColor Yellow
    $otherUpdates | Select-Object Platform, Current, LatestSupported, UpstreamLatest | Format-Table -AutoSize
}

$psGalleryUpdateWarning = Get-PSGalleryUpdateWarning -ProjectRoot $resolvedProjectPath -SkipCheck:$SkipUpdateCheck
if (-not [string]::IsNullOrWhiteSpace($psGalleryUpdateWarning)) {
    Write-Output ("WARN: {0}" -f $psGalleryUpdateWarning)
}

# Feature 207 T007 (E01; the reviewer session's finding of 7 Dec): a hook step that failed for any host is the update's
# last word, and the update ends nonzero - the released Claude commands it exists to replace would otherwise stay in
# place behind one summary line. `specrew update` passes this exit code on (scripts/specrew.ps1).
# @() around the whole expression: an if-expression that yields an empty array assigns $null.
$hookFailureLines = @(if (@($hookDeploymentActions).Count -gt 0) { Get-RefocusHookDeploymentFailureLines -Actions $hookDeploymentActions })
if ($hookFailureLines.Count -gt 0) {
    Write-Host ''
    foreach ($hookFailureLine in $hookFailureLines) { Write-Host $hookFailureLine -ForegroundColor Red }
}

if ($installFailureMessage) {
    Write-Error $installFailureMessage
    exit 1
}

if ($hookFailureLines.Count -gt 0) {
    exit 1
}

exit 0
