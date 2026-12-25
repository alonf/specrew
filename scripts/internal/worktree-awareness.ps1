Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$sharedGovernancePath = Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'extensions\specrew-speckit\scripts\shared-governance.ps1'
if (-not (Test-Path -LiteralPath $sharedGovernancePath -PathType Leaf)) {
    throw "Missing shared governance helper '$sharedGovernancePath'."
}
. $sharedGovernancePath

function ConvertFrom-SpecrewFrontmatterBlock {
    param([AllowNull()][string]$Content)

    $frontmatter = [ordered]@{}
    if ([string]::IsNullOrWhiteSpace($Content) -or $Content -notmatch '(?ms)^---\s*\r?\n(.*?)\r?\n---\s*\r?\n?(.*)$') {
        return $frontmatter
    }

    foreach ($line in ($Matches[1] -split '\r?\n')) {
        if ($line -match '^\s*([^:]+):\s*(.*?)\s*$') {
            $key = $Matches[1].Trim()
            $value = $Matches[2].Trim()
            if (($value.StartsWith('"') -and $value.EndsWith('"')) -or ($value.StartsWith("'") -and $value.EndsWith("'"))) {
                $value = $value.Substring(1, $value.Length - 2)
            }
            $frontmatter[$key] = $value
        }
    }

    return $frontmatter
}

function Get-WorktreeSessionState {
    param([Parameter(Mandatory = $true)][string]$WorktreePath)

    $promptPath = Join-Path $WorktreePath '.specrew\last-start-prompt.md'
    if (-not (Test-Path -LiteralPath $promptPath -PathType Leaf)) {
        return $null
    }

    $frontmatter = ConvertFrom-SpecrewFrontmatterBlock -Content (Get-Content -LiteralPath $promptPath -Raw -Encoding UTF8)
    if ($frontmatter.Count -eq 0) {
        return $null
    }

    return [pscustomobject]@{
        feature_ref   = if ($frontmatter.Contains('session_state_feature')) { [string]$frontmatter['session_state_feature'] } else { $null }
        boundary_type = if ($frontmatter.Contains('session_state_boundary')) { [string]$frontmatter['session_state_boundary'] } else { $null }
        recorded_at   = if ($frontmatter.Contains('session_state_recorded_at')) { [string]$frontmatter['session_state_recorded_at'] } else { $null }
        feature_path  = if ($frontmatter.Contains('session_state_feature_path')) { [string]$frontmatter['session_state_feature_path'] } else { $null }
        iteration     = if ($frontmatter.Contains('session_state_iteration')) { [string]$frontmatter['session_state_iteration'] } else { $null }
    }
}

function Get-WorktreeFeatureRef {
    param([Parameter(Mandatory = $true)][string]$WorktreePath)

    $featureJsonPath = Join-Path $WorktreePath '.specify\feature.json'
    if (Test-Path -LiteralPath $featureJsonPath -PathType Leaf) {
        try {
            # F-023: Use -AsHashtable for StrictMode compatibility; hashtable indexer tolerates missing fields
            $featureJson = Get-Content -LiteralPath $featureJsonPath -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 12

            # F-023: Legacy schema handling - missing 'schema' field implies v0
            $schema = Get-SpecrewStateSchemaVersion -State $featureJson -Path $featureJsonPath
            # v0 behavior: feature_directory field is optional
            # v1+ behavior: same as v0 for this field (no behavioral divergence yet)

            if (-not [string]::IsNullOrWhiteSpace([string]$featureJson['feature_directory'])) {
                return Split-Path -Leaf ([string]$featureJson['feature_directory'])
            }
        }
        catch {
            if (Test-IsUnsupportedSpecrewSchemaError -ErrorRecord $_) {
                throw
            }
        }
    }

    $sessionState = Get-WorktreeSessionState -WorktreePath $WorktreePath
    if ($null -ne $sessionState -and -not [string]::IsNullOrWhiteSpace([string]$sessionState.feature_ref) -and [string]$sessionState.feature_ref -ne '(none)') {
        return [string]$sessionState.feature_ref
    }

    return $null
}

function Get-WorktreeBoundarySummary {
    param([Parameter(Mandatory = $true)][string]$WorktreePath)

    $sessionState = Get-WorktreeSessionState -WorktreePath $WorktreePath
    if ($null -ne $sessionState -and -not [string]::IsNullOrWhiteSpace([string]$sessionState.boundary_type) -and [string]$sessionState.boundary_type -ne '(none)') {
        return $sessionState
    }

    return [pscustomobject]@{
        boundary_type = $null
        recorded_at   = $null
        feature_path  = $null
        iteration     = $null
    }
}

function Get-WorktreeFeatureNumber {
    param([AllowNull()][string]$FeatureRef)

    if ([string]::IsNullOrWhiteSpace($FeatureRef)) {
        return $null
    }

    if ($FeatureRef -match '^(?<number>\d{3})[-_]') {
        return $Matches['number']
    }

    return $FeatureRef
}

function Get-WorktreeRecords {
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    $resolvedProjectRoot = Resolve-ProjectPath -Path $ProjectRoot
    # Read NUL-separated through the shared reader (loaded with shared-governance.ps1), and each path taken exactly as
    # git gives it (feature 207 round 5 sweep, group #19): through the native pipe, a non-ASCII worktree path came back
    # misspelled on a console whose code page is not UTF-8, and a trim lost a folder name's trailing space - either way
    # the worktree read as "(path not found; run git worktree prune)".
    if (-not (Get-Command -Name 'Invoke-SpecrewGitNulRecords' -ErrorAction SilentlyContinue)) {
        throw "Failed to enumerate git worktrees: Specrew's shared git reader (git-status-entries.ps1) is missing from its extension scripts. Running 'specrew update' restores it."
    }
    $listed = Invoke-SpecrewGitNulRecords -ProjectRoot $resolvedProjectRoot -Arguments @('worktree', 'list', '--porcelain', '-z')
    $lines = @($listed.Records)
    if (-not $listed.Ok -and $listed.ExitCode -eq 129) {
        # `worktree list --porcelain -z` needs git 2.36; Specrew supports git 2.30. An older git refuses -z as an unknown
        # option (its usage error, exit 129), so the list is read again without -z - still through the shared reader's
        # UTF-8 decoding, split on LF only, nothing trimmed. The one limit of that form: git C-quotes a worktree path
        # there only when the path holds a newline, and such a path is not found.
        $listed = Invoke-SpecrewGitNulRecords -ProjectRoot $resolvedProjectRoot -Arguments @('worktree', 'list', '--porcelain')
        $lines = @(@($listed.Records) | ForEach-Object { ([string]$_).Split("`n") } | Where-Object { $_.Length -gt 0 })
    }
    if (-not $listed.Ok) {
        throw ("Failed to enumerate git worktrees: git worktree list --porcelain exited with code {0}." -f $listed.ExitCode)
    }

    $records = New-Object System.Collections.Generic.List[object]
    $current = $null
    foreach ($record in $lines) {
        $text = [string]$record
        if ($text.StartsWith('worktree ', [StringComparison]::Ordinal)) {
            if ($null -ne $current) {
                $records.Add([pscustomobject]$current) | Out-Null
            }

            $current = [ordered]@{
                path     = $text.Substring('worktree '.Length)
                branch   = $null
                head     = $null
                prunable = $false
            }
            continue
        }

        if ($null -eq $current) {
            continue
        }

        if ($text.StartsWith('branch ', [StringComparison]::Ordinal)) {
            $current.branch = $text.Substring('branch '.Length)
        }
        elseif ($text.StartsWith('HEAD ', [StringComparison]::Ordinal)) {
            $current.head = $text.Substring('HEAD '.Length)
        }
        elseif ($text -ceq 'prunable' -or $text.StartsWith('prunable ', [StringComparison]::Ordinal)) {
            $current.prunable = $true
        }
    }

    if ($null -ne $current) {
        $records.Add([pscustomobject]$current) | Out-Null
    }

    return $records.ToArray()
}

function Get-WorktreeState {
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    $resolvedProjectRoot = Resolve-ProjectPath -Path $ProjectRoot
    $records = @(Get-WorktreeRecords -ProjectRoot $resolvedProjectRoot)
    $states = New-Object System.Collections.Generic.List[object]

    # `git worktree list` gives each worktree's TOP LEVEL. A project nested inside its repository sits at the same
    # prefix in every worktree, so its .specify and .specrew are found there, and the current worktree is the one whose
    # top level is this project's (review round 6 sweep, G4). Both read raw through the shared single-value reader,
    # which Get-WorktreeRecords has already required.
    $prefixRead = Invoke-SpecrewGitValue -ProjectRoot $resolvedProjectRoot -Arguments @('rev-parse', '--show-prefix')
    $topRead = Invoke-SpecrewGitValue -ProjectRoot $resolvedProjectRoot -Arguments @('rev-parse', '--show-toplevel')
    if (-not $prefixRead.Ok -or -not $topRead.Ok -or [string]::IsNullOrEmpty([string]$topRead.Value)) {
        throw ("Failed to locate this project inside its git worktree: git rev-parse exited with code {0}." -f $(if (-not $prefixRead.Ok) { $prefixRead.ExitCode } else { $topRead.ExitCode }))
    }
    $projectPrefix = [string]$prefixRead.Value
    if ($projectPrefix.EndsWith('/')) { $projectPrefix = $projectPrefix.Substring(0, $projectPrefix.Length - 1) }
    $projectTopLevel = [System.IO.Path]::GetFullPath([string]$topRead.Value)

    foreach ($record in $records) {
        $worktreePath = [System.IO.Path]::GetFullPath([string]$record.path)
        $exists = Test-Path -LiteralPath $worktreePath -PathType Container
        $projectInWorktree = if ([string]::IsNullOrEmpty($projectPrefix)) { $worktreePath } else { [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($worktreePath, $projectPrefix)) }
        $featureRef = if ($exists) { Get-WorktreeFeatureRef -WorktreePath $projectInWorktree } else { $null }
        $boundary = if ($exists) { Get-WorktreeBoundarySummary -WorktreePath $projectInWorktree } else { $null }
        $lastActivity = if ($null -ne $boundary -and -not [string]::IsNullOrWhiteSpace([string]$boundary.recorded_at) -and [string]$boundary.recorded_at -ne '(none)') {
            [string]$boundary.recorded_at
        }
        elseif ($exists) {
            $promptPath = Join-Path $projectInWorktree '.specrew\last-start-prompt.md'
            if (Test-Path -LiteralPath $promptPath -PathType Leaf) {
                (Get-Item -LiteralPath $promptPath).LastWriteTimeUtc.ToString('o')
            }
            else {
                $null
            }
        }
        else {
            $null
        }

        $states.Add([pscustomobject]@{
                path           = $worktreePath
                is_current     = ($worktreePath -eq $projectTopLevel)
                exists         = $exists
                feature_ref    = $featureRef
                feature_number = Get-WorktreeFeatureNumber -FeatureRef $featureRef
                boundary_type  = if ($exists -and $null -ne $boundary) { [string]$boundary.boundary_type } else { $null }
                last_activity  = $lastActivity
                branch         = [string]$record.branch
                head           = [string]$record.head
                note           = if (-not $exists) { '(path not found; run git worktree prune)' } elseif ($record.prunable) { '(prunable)' } else { $null }
            }) | Out-Null
    }

    return $states.ToArray()
}
