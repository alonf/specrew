<#
.SYNOPSIS
    File-classification helpers for Specrew multi-session foundation (F-051, US2).

.DESCRIPTION
    Classifies Specrew-managed paths into four categories (FR-004), generates the
    per-session .gitignore block (FR-005), and removes previously tracked per-session
    files from the git index without deleting working copies (FR-006).

    Categories:
      shared             - committed, identical across developers
      per-session        - gitignored (ephemeral per-developer state)
      append-only-shared - committed, atomic-append discipline (JSON Lines)
      regenerable        - generated from shared sources

    Dot-source this file to use Get-FileClassification / Update-GitignoreForSession /
    Remove-TrackedPerSessionFiles.
#>

Set-StrictMode -Version Latest

# Canonical per-session patterns (FR-005). Order is the gitignore write order.
$script:SpecrewPerSessionPatterns = @(
    '.specrew/last-*'
    '.specify/feature.json'
    '.specrew/start-context.json'
    '.specrew/host-history.json'
    '.specrew/.cache/'
    '.specrew/version-check-cache.json'
    '.specrew/handover/'
    '.specrew/runtime/'
    '.specrew/review/authority/'
    '.specrew/review/inline/'
    '.specrew/review/pending/'
    '.specrew/review/runs/'
    '.specrew/review/signoff-gate/'
    '.specrew/review/test-evidence/'
    '.squad/sessions/'
    '.squad/decisions/inbox/'
    '.specrew/last-validator-summary.json'
    '.specrew/active-sessions.yml'
    '.specrew/workshop-visuals/'
    '.agents/hooks.json'
    '.claude/settings.local.json'
    # Feature 207 E211 (reopened by round 11): Specrew's own lock files, which stay on disk off Windows after release. Exact
    # names only: a bare '*.lock' would hide a user's committed yarn.lock, Cargo.lock, poetry.lock or flake.lock. The ones
    # under .specrew/.cache/ are covered above; Test-SpecrewLockFilePath (git-status-entries.ps1) matches the same set.
    '.squad/decisions.md.lock'
    '.squad/config.json.lock'
    '.specrew/closed-iterations.yml.lock'
    '.specrew/iteration-config.yml.lock'
    '.specrew/reviewer-regression-log.md.lock'
    '.specrew/quality/known-traps.md.lock'
    'specs/*/iterations/*/state.md.lock'
    # Machine-local test report. Untracked and matched by no ignore rule, it was pulled into the
    # frozen review candidate by the untracked-product-file rule, where its NUnit environment and
    # suite attributes disclose the origin working directory, machine/user identity, and absolute
    # test paths, and stale output made candidate identity depend on machine-local state.
    'testResults.xml'
)

$script:SpecrewGitignoreSectionHeader = '# Specrew per-session files (F-051 multi-session foundation) - do not commit'

function Get-FileClassification {
    <#
    .SYNOPSIS
        Return the static file-classification rule set (FR-004): pattern, category, reason.
    #>
    [OutputType([System.Collections.Generic.List[psobject]])]
    param()

    $rules = [System.Collections.Generic.List[psobject]]::new()

    foreach ($pattern in $script:SpecrewPerSessionPatterns) {
        $rules.Add([pscustomobject]@{
                pattern  = $pattern
                category = 'per-session'
                reason   = 'Ephemeral per-developer session state; gitignored to avoid cross-developer merge conflicts.'
            })
    }

    # Representative shared / append-only-shared / regenerable rules. Shared and
    # regenerable paths are NOT gitignored; append-only-shared is committed with
    # JSON Lines atomic-append discipline (FR-018, Iteration 2b).
    $rules.Add([pscustomobject]@{ pattern = '.specrew/config.yml'; category = 'shared'; reason = 'Project configuration; committed and identical across developers.' })
    $rules.Add([pscustomobject]@{ pattern = '.squad/team.md'; category = 'shared'; reason = 'Crew roster; shared project truth.' })
    $rules.Add([pscustomobject]@{ pattern = '.squad/decisions.md'; category = 'append-only-shared'; reason = 'Decision ledger; append-only, mechanically mergeable.' })
    $rules.Add([pscustomobject]@{ pattern = '.specrew/session-start.log'; category = 'append-only-shared'; reason = 'JSON Lines event log; appended atomically.' })
    $rules.Add([pscustomobject]@{ pattern = 'specs/*/iterations/*/dashboard.md'; category = 'regenerable'; reason = 'Rendered from iteration state; regenerable from shared sources.' })

    return $rules
}

function Get-SpecrewPerSessionPattern {
    <# Return the canonical per-session glob patterns (FR-005). #>
    [OutputType([string[]])]
    param()
    return $script:SpecrewPerSessionPatterns
}

function Update-GitignoreForSession {
    <#
    .SYNOPSIS
        Merge the per-session patterns into <ProjectRoot>/.gitignore (FR-005).
    .DESCRIPTION
        Idempotent and non-destructive: existing lines (comments, unrelated entries,
        already-present per-session patterns) are preserved; only missing per-session
        patterns are appended under a managed section header. Returns the patterns added.
    #>
    [OutputType([string[]])]
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    $gitignorePath = Join-Path $ProjectRoot '.gitignore'

    $existingLines = @()
    if (Test-Path -LiteralPath $gitignorePath -PathType Leaf) {
        $existingLines = @(Get-Content -LiteralPath $gitignorePath -Encoding UTF8)
    }
    $existingTrimmed = @($existingLines | ForEach-Object { $_.Trim() })

    $missing = @($script:SpecrewPerSessionPatterns | Where-Object { $existingTrimmed -notcontains $_ })
    if ($missing.Count -eq 0) {
        return @()
    }

    $appendLines = [System.Collections.Generic.List[string]]::new()
    # Separate from prior content with a blank line when the file is non-empty.
    if ($existingLines.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace(($existingLines -join ''))) {
        $appendLines.Add('')
    }
    if ($existingTrimmed -notcontains $script:SpecrewGitignoreSectionHeader) {
        $appendLines.Add($script:SpecrewGitignoreSectionHeader)
    }
    foreach ($pattern in $missing) {
        $appendLines.Add($pattern)
    }

    $finalLines = @($existingLines) + @($appendLines)
    $content = ($finalLines -join "`n").TrimEnd() + "`n"

    $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    $tempPath = '{0}.{1}.tmp' -f $gitignorePath, ([System.Guid]::NewGuid().ToString('N'))
    [System.IO.File]::WriteAllText($tempPath, $content, $utf8NoBom)
    Move-Item -LiteralPath $tempPath -Destination $gitignorePath -Force

    return $missing
}

function Test-PathMatchesPerSession {
    <# True when a forward-slash git path matches any canonical per-session pattern. #>
    [OutputType([bool])]
    param([Parameter(Mandatory = $true)][string]$Path)

    # git's path as it is: a backslash in it is part of a name, and rewritten, a user's root file
    # '.squad\sessions\notes.md' read as per-session and was untracked (feature 207 round 5 sweep).
    $normalized = [string]$Path
    foreach ($pattern in $script:SpecrewPerSessionPatterns) {
        if ($pattern.EndsWith('/')) {
            if ($normalized.StartsWith($pattern, [System.StringComparison]::Ordinal)) { return $true }
        }
        elseif ($pattern.Contains('*')) {
            if ($normalized -like $pattern) { return $true }
        }
        elseif ($normalized -eq $pattern) {
            return $true
        }
    }
    return $false
}

function Remove-TrackedPerSessionFiles {
    <#
    .SYNOPSIS
        Remove previously tracked per-session files from the git index (FR-006).
    .DESCRIPTION
        Runs `git rm --cached` (NOT a working-tree delete) for every tracked path that
        matches a per-session pattern, mirroring the F-049 437338f6 cleanup. Returns the
        list of paths removed from the index. A no-op (returns @()) when none are tracked.
    #>
    [OutputType([string[]])]
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    Push-Location -LiteralPath $ProjectRoot
    try {
        $insideRepo = (git rev-parse --is-inside-work-tree 2>$null)
        if ($LASTEXITCODE -ne 0 -or $insideRepo -ne 'true') {
            return @()
        }

        # The tracked list is read NUL-separated through the shared reader, and each path is removed as a literal
        # pathspec (feature 207 round 5 sweep, group #18): read as lines, a per-session file whose name git quotes
        # failed the per-session prefix and stayed tracked. The reader is loaded when present - from the extension
        # scripts beside this one or the project's .specify copy - and without it nothing is untracked, and the
        # warning says why.
        if (-not (Get-Command -Name 'Invoke-SpecrewGitNulRecords' -ErrorAction SilentlyContinue)) {
            $statusReader = @((Join-Path $PSScriptRoot '../../extensions/specrew-speckit/scripts/git-status-entries.ps1'), (Join-Path $ProjectRoot '.specify/extensions/specrew-speckit/scripts/git-status-entries.ps1')) |
                Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
            if (-not [string]::IsNullOrWhiteSpace([string]$statusReader)) { try { . $statusReader } catch { $null = $_ } }
        }
        if (-not (Get-Command -Name 'Invoke-SpecrewGitNulRecords' -ErrorAction SilentlyContinue)) {
            Write-Warning "Per-session files were not untracked: Specrew's shared git reader (git-status-entries.ps1) is missing from its extension scripts. Running 'specrew update' restores it."
            return @()
        }
        $listed = Invoke-SpecrewGitNulRecords -ProjectRoot $ProjectRoot -Arguments @('ls-files', '-z')
        if (-not $listed.Ok) {
            return @()
        }
        $toRemove = @(@($listed.Records) | Where-Object { Test-PathMatchesPerSession -Path $_ })
        if ($toRemove.Count -eq 0) {
            return @()
        }

        foreach ($path in $toRemove) {
            git --literal-pathspecs rm --cached --quiet -- $path 2>$null | Out-Null
        }
        return $toRemove
    }
    finally {
        Pop-Location
    }
}
