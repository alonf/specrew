Set-StrictMode -Version Latest

# F-184 iteration 002 (T002; FR-012 / FR-013 / FR-015 / FR-018): the single packaged
# source for the Specrew coordinator instruction section, plus the delimited
# managed-section merge primitive.
#
# Host-neutral by construction (FR-015): nothing here knows about a specific host or
# `agy`/Antigravity literals; callers pass the manifest-declared InstructionsFile path.
# The merge replaces ONLY the delimited Specrew-owned section and preserves every other
# byte of the target file (FR-012 / SC-012).

# Size budget vs Codex's 32 KiB AGENTS.md concatenation cap (before-implement verdict
# carry, 2026-06-17): hold the packaged fragment lean so a Specrew section atop a large
# user AGENTS.md cannot push the root->cwd concatenation past the cap.
$script:SpecrewCoordinatorFragmentMaxBytes = 4096
$script:SpecrewCoordinatorSectionName = 'coordinator'

function Get-SpecrewInstructionBeginMarker {
    param([Parameter(Mandatory = $true)][string]$SectionName)
    return ('<!-- >>> specrew-managed {0} >>> -->' -f $SectionName)
}

function Get-SpecrewInstructionEndMarker {
    param([Parameter(Mandatory = $true)][string]$SectionName)
    return ('<!-- <<< specrew-managed {0} <<< -->' -f $SectionName)
}

function Get-SpecrewCoordinatorFragmentPath {
    # scripts/internal -> module root -> templates/coordinator-instructions.md
    $moduleRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    return (Join-Path $moduleRoot 'templates\coordinator-instructions.md')
}

function Get-SpecrewCoordinatorFragment {
    # FR-018 single source: the packaged coordinator fragment content (trimmed). Both the
    # instruction-file merge (T002/T003) and the bootstrap (T004) read THIS function, so
    # the coordinator contract + the FR-013 guard text cannot drift between the two surfaces.
    $path = Get-SpecrewCoordinatorFragmentPath
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Packaged coordinator fragment not found at '$path'."
    }
    $fragment = (Get-Content -LiteralPath $path -Raw -Encoding UTF8).Trim()
    # Enforce the size budget at READ time (not only in tests): a packaged fragment that grows past
    # the cap would push a Specrew section atop a large user AGENTS.md past Codex's 32 KiB root->cwd
    # concatenation limit and silently regress startup. Fail loudly on the packaging regression.
    $fragmentBytes = [System.Text.Encoding]::UTF8.GetByteCount($fragment)
    if ($fragmentBytes -gt $script:SpecrewCoordinatorFragmentMaxBytes) {
        throw ("Packaged coordinator fragment is $fragmentBytes bytes, over the $($script:SpecrewCoordinatorFragmentMaxBytes)-byte budget (Codex AGENTS.md cap). Trim '$path'.")
    }
    return $fragment
}

function Merge-SpecrewManagedInstructionSection {
    # Pure: return $ExistingContent with the delimited managed section inserted (when
    # absent) or refreshed in place (when present), preserving every byte outside the
    # marker block. String-slicing, not regex replacement, so the preserved prefix/suffix
    # are byte-exact and replacement text needs no escaping.
    param(
        [AllowNull()][AllowEmptyString()][string]$ExistingContent,
        [Parameter(Mandatory = $true)][string]$ManagedContent,
        [string]$SectionName = $script:SpecrewCoordinatorSectionName
    )

    $begin = Get-SpecrewInstructionBeginMarker -SectionName $SectionName
    $end = Get-SpecrewInstructionEndMarker -SectionName $SectionName
    $block = $begin + [Environment]::NewLine + $ManagedContent.Trim() + [Environment]::NewLine + $end
    $existing = if ($null -eq $ExistingContent) { '' } else { $ExistingContent }

    $beginIdx = $existing.IndexOf($begin, [System.StringComparison]::Ordinal)
    if ($beginIdx -ge 0) {
        $endIdx = $existing.IndexOf($end, $beginIdx, [System.StringComparison]::Ordinal)
        if ($endIdx -ge 0) {
            $endIdx += $end.Length
            $prefix = $existing.Substring(0, $beginIdx)
            $suffix = $existing.Substring($endIdx)
            return $prefix + $block + $suffix
        }
    }

    if ([string]::IsNullOrEmpty($existing)) {
        return $block + [Environment]::NewLine
    }

    # Append after preserved user content with a blank-line separator.
    $separator = if ($existing.EndsWith("`n")) { [Environment]::NewLine } else { [Environment]::NewLine + [Environment]::NewLine }
    return $existing + $separator + $block + [Environment]::NewLine
}

function Remove-SpecrewManagedInstructionBlocks {
    # Pure (F-206 T003, FR-003): return $Content without its specrew-managed blocks, but ONLY when every
    # opening and closing marker forms a matched pair (same section name, in order, none nested). A missing,
    # orphaned or mismatched marker returns the content unchanged with Balanced = $false, so the caller
    # compares the whole file. Each removed block takes the one line break that follows it.
    param([AllowNull()][AllowEmptyString()][string]$Content)

    $text = if ($null -eq $Content) { '' } else { $Content }
    $markerPattern = '<!-- (?<dir>>>>|<<<) specrew-managed (?<name>[^\s<>]+) (?<tail>>>>|<<<) -->'
    $spans = New-Object System.Collections.Generic.List[object]
    $openName = $null
    $openStart = -1
    foreach ($match in [regex]::Matches($text, $markerPattern)) {
        # F-206 T032 (item 33): a marker's trailing arrows must point the same way as its leading ones, as Specrew
        # writes them; a mixed marker is not Specrew's, so the whole file is compared.
        if ($match.Groups['dir'].Value -cne $match.Groups['tail'].Value) {
            return [pscustomobject]@{ Content = $text; Balanced = $false; Stripped = $false }
        }
        $name = $match.Groups['name'].Value
        if ($match.Groups['dir'].Value -eq '>>>') {
            if ($null -ne $openName) {
                return [pscustomobject]@{ Content = $text; Balanced = $false; Stripped = $false }
            }
            $openName = $name
            $openStart = $match.Index
            continue
        }

        if ($null -eq $openName -or $openName -cne $name) {
            return [pscustomobject]@{ Content = $text; Balanced = $false; Stripped = $false }
        }

        $spanEnd = $match.Index + $match.Length
        if ($spanEnd -lt $text.Length -and $text[$spanEnd] -eq "`r") { $spanEnd++ }
        if ($spanEnd -lt $text.Length -and $text[$spanEnd] -eq "`n") { $spanEnd++ }
        $spans.Add([pscustomobject]@{ Start = $openStart; End = $spanEnd }) | Out-Null
        $openName = $null
    }

    if ($null -ne $openName) {
        return [pscustomobject]@{ Content = $text; Balanced = $false; Stripped = $false }
    }

    $builder = New-Object System.Text.StringBuilder
    $cursor = 0
    foreach ($span in $spans) {
        $null = $builder.Append($text, $cursor, $span.Start - $cursor)
        $cursor = $span.End
    }
    $null = $builder.Append($text, $cursor, $text.Length - $cursor)

    return [pscustomobject]@{ Content = $builder.ToString(); Balanced = $true; Stripped = ($spans.Count -gt 0) }
}

function Get-SpecrewInstructionComparisonPair {
    # Pure (F-206 T003, FR-003, design condition 3): the before/after pair a change classifier compares.
    # Specrew's own managed blocks are stripped from BOTH sides only when both sides are balanced; if either
    # side has a missing or unbalanced marker, both are returned whole, as before this change.
    param(
        [AllowNull()][AllowEmptyString()][string]$BeforeContent,
        [AllowNull()][AllowEmptyString()][string]$AfterContent
    )

    $before = Remove-SpecrewManagedInstructionBlocks -Content $BeforeContent
    $after = Remove-SpecrewManagedInstructionBlocks -Content $AfterContent
    if ($before.Balanced -and $after.Balanced) {
        return [pscustomobject]@{
            BeforeContent = $before.Content
            AfterContent  = $after.Content
            Stripped      = ($before.Stripped -or $after.Stripped)
        }
    }

    return [pscustomobject]@{
        BeforeContent = $(if ($null -eq $BeforeContent) { '' } else { $BeforeContent })
        AfterContent  = $(if ($null -eq $AfterContent) { '' } else { $AfterContent })
        Stripped      = $false
    }
}

function Set-SpecrewInstructionFileSection {
    # Deploy/refresh the managed section into the InstructionsFile at $Path. Reads the
    # current file (or treats it as empty), merges, and writes atomically ONLY when the
    # content changed (idempotent: init/update/start-heal converge without rewriting an
    # already-current file). Returns { Path, Changed, Created }.
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$ManagedContent,
        [string]$SectionName = $script:SpecrewCoordinatorSectionName
    )

    $existed = Test-Path -LiteralPath $Path -PathType Leaf
    $existing = if ($existed) { Get-Content -LiteralPath $Path -Raw -Encoding UTF8 } else { '' }
    if ($null -eq $existing) { $existing = '' }
    $merged = Merge-SpecrewManagedInstructionSection -ExistingContent $existing -ManagedContent $ManagedContent -SectionName $SectionName

    $changed = ($merged -ne $existing)
    if ($changed) {
        $dir = Split-Path -Parent $Path
        if (-not [string]::IsNullOrWhiteSpace($dir) -and -not (Test-Path -LiteralPath $dir -PathType Container)) {
            $null = New-Item -ItemType Directory -Path $dir -Force
        }
        $tempPath = '{0}.{1}.tmp' -f $Path, ([guid]::NewGuid().ToString('N'))
        $backupPath = $null
        try {
            [System.IO.File]::WriteAllText($tempPath, $merged, [System.Text.UTF8Encoding]::new($false))
            if (Test-Path -LiteralPath $Path -PathType Leaf) {
                # Atomic in-place swap via the repo's established primitive (HandoverStore uses the same
                # [IO.File]::Replace = Win32 ReplaceFile): one call swaps in the new file and preserves the
                # destination's attributes. File.Replace REQUIRES a backup path (a bare $null marshals to an
                # empty string in PowerShell and throws), so use a transient backup and remove it below.
                $backupPath = '{0}.{1}.bak' -f $Path, ([guid]::NewGuid().ToString('N'))
                [System.IO.File]::Replace($tempPath, $Path, $backupPath)
            }
            else {
                [System.IO.File]::Move($tempPath, $Path)
            }
        }
        finally {
            foreach ($cleanup in @($tempPath, $backupPath)) {
                if ($cleanup -and (Test-Path -LiteralPath $cleanup -PathType Leaf)) {
                    Remove-Item -LiteralPath $cleanup -Force -ErrorAction SilentlyContinue
                }
            }
        }
    }

    return [pscustomobject]@{ Path = $Path; Changed = $changed; Created = (-not $existed) }
}

# --- F-206 T020 (FR-003, SC-002, bug list item 21, design D5-a): whole files `specrew start` wrote itself ---------
# Start heals `.github/agents/squad.agent.md` and creates the `.squad/agents/*/charter.md` files. Once those writes are
# committed, the next start's change detection read them as the user's. Start records, in a git-ignored runtime
# record, the SHA-256 of each session-loaded file it created or changed during its run; a changed file whose committed
# content still matches its recorded hash is Specrew's own. Any edit changes the hash, so it is the user's; a file
# with no record entry is the user's (the error is toward pausing). The record holds relative paths and hashes only.

# Round 1, F1: files Specrew and the user share. Start writes only its managed block into them and keeps every other
# byte, so they are never files start wrote whole; T003's block-aware classifier decides their changes. The record
# neither stores them nor is consulted for them.
$script:SpecrewSharedInstructionFiles = @('.github/copilot-instructions.md')

function Test-SpecrewSharedInstructionFile {
    param([AllowNull()][AllowEmptyString()][string]$RelativePath)
    if ([string]::IsNullOrWhiteSpace($RelativePath)) { return $false }
    # Exact match: the paths come from git and the record (keyed by the snapshot below), which give the tracked
    # spelling. Never trimmed or rewritten: off Windows a backslash is part of a name, and the root file
    # '.github\copilot-instructions.md' is not the shared instructions file (feature 207 round 5 sweep).
    return (@($script:SpecrewSharedInstructionFiles | Where-Object { $_ -ceq $RelativePath }).Count -gt 0)
}

function Get-SpecrewStartWrittenFilesRecordPath {
    param([Parameter(Mandatory = $true)][string]$ProjectPath)
    return (Join-Path (Join-Path $ProjectPath '.specrew\runtime') 'start-written-files.json')
}

function Get-SpecrewStartWrittenContentHash {
    # Pure: SHA-256 (lowercase hex) of text with a leading BOM removed, CRLF read as LF and trailing newlines dropped,
    # so the working-tree file and the committed blob hash the same whatever the checkout's line endings.
    param([AllowNull()][AllowEmptyString()][string]$Content)

    if ($null -eq $Content) { return $null }
    $normalized = ($Content.TrimStart([char]0xFEFF) -replace "`r`n", "`n").TrimEnd("`n")
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = $sha.ComputeHash([System.Text.UTF8Encoding]::new($false).GetBytes($normalized))
        return (($bytes | ForEach-Object { $_.ToString('x2') }) -join '')
    }
    finally {
        $sha.Dispose()
    }
}

function Get-SpecrewGlobFile {
    # The files matching a project-relative glob ('/'-separated, a wildcard only within a segment, such as
    # '.squad/agents/*/charter.md'), walked one segment at a time through [IO.Directory]. Get-ChildItem's wildcard
    # expansion turns a backslash in a name into '/' off Windows, so 'a\b/charter.md' came back as 'a/b/charter.md'
    # (feature 207 round 5 sweep). The same answer as Get-ChildItem -File -Force for ordinary names:
    #   - wildcards: '*' only, within one segment (the only one the session-loaded globs use). Any other wildcard - '?',
    #     '[', ']', or '**' - throws, never read as a literal;
    #   - matching: simple, as PowerShell's wildcard is (no Win32 8.3 quirks). Case as Get-ChildItem did it, measured on
    #     both platforms: the literal folders before the first wildcard segment resolve as the file system does
    #     (ignoring case on Windows, exactly on Linux), and from the first wildcard segment on names match ignoring case
    #     everywhere;
    #   - hidden entries are included, as -Force did; an unreadable folder is skipped, as -ErrorAction SilentlyContinue did;
    #   - a symlinked or junction folder is followed only when its target lies inside the root - never out of the project.
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [Parameter(Mandatory = $true)][string]$Glob
    )

    $segments = @($Glob.Split('/') | Where-Object { $_ -ne '' })
    if ($segments.Count -eq 0) { return @() }
    foreach ($segment in $segments) {
        if ($segment.Contains('**') -or $segment.IndexOfAny([char[]]@('?', '[', ']')) -ge 0) {
            throw "Unsupported wildcard in session-loaded glob '$Glob': only '*' within one segment is supported."
        }
    }
    $newOptions = {
        param([System.IO.MatchCasing]$Casing)
        $built = [System.IO.EnumerationOptions]::new()
        $built.MatchType = [System.IO.MatchType]::Simple
        $built.MatchCasing = $Casing
        $built.AttributesToSkip = [System.IO.FileAttributes]0
        $built.IgnoreInaccessible = $true
        $built.RecurseSubdirectories = $false
        $built
    }
    $fileSystemCase = & $newOptions ([System.IO.MatchCasing]::PlatformDefault)
    $ignoreCase = & $newOptions ([System.IO.MatchCasing]::CaseInsensitive)
    $firstWildcard = -1
    for ($index = 0; $index -lt $segments.Count; $index++) { if ($segments[$index].Contains('*')) { $firstWildcard = $index; break } }
    $optionsFor = { param([int]$Index) if ($firstWildcard -ge 0 -and $Index -ge $firstWildcard) { $ignoreCase } else { $fileSystemCase } }
    $rootFull = [System.IO.Path]::GetFullPath($Root).TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    # The containment comparison's case rule comes from the volume, through the one path-identity primitive - never the
    # OS family. 'distinct' when undetermined, and exact when the primitive is absent: an in-project link may then be
    # skipped, but a link out of the project is never followed.
    if (-not (Get-Command -Name 'Get-ContinuousCoReviewPathComparison' -ErrorAction SilentlyContinue)) {
        $pathIdentity = Join-Path $PSScriptRoot 'continuous-co-review/path-identity.ps1'
        if (Test-Path -LiteralPath $pathIdentity -PathType Leaf) { try { . $pathIdentity } catch { $null = $_ } }
    }
    $rootComparison = if (Get-Command -Name 'Get-ContinuousCoReviewPathComparison' -ErrorAction SilentlyContinue) {
        Get-ContinuousCoReviewPathComparison -Path $rootFull -WhenUndetermined 'distinct'
    }
    else { [StringComparison]::Ordinal }
    $insideRoot = {
        param([string]$Directory)
        $info = [System.IO.DirectoryInfo]::new($Directory)
        if (-not $info.Attributes.HasFlag([System.IO.FileAttributes]::ReparsePoint)) { return $true }
        $target = $null
        try { $target = $info.ResolveLinkTarget($true) } catch { return $false }
        if ($null -eq $target) { return $false }
        $targetFull = [System.IO.Path]::GetFullPath($target.FullName).TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
        return ($targetFull.Equals($rootFull, $rootComparison) -or $targetFull.StartsWith($rootFull + [System.IO.Path]::DirectorySeparatorChar, $rootComparison))
    }
    $current = @($Root)
    for ($index = 0; $index -lt $segments.Count - 1; $index++) {
        $next = [System.Collections.Generic.List[string]]::new()
        foreach ($directory in $current) {
            try {
                foreach ($found in [System.IO.Directory]::EnumerateDirectories($directory, $segments[$index], (& $optionsFor $index))) {
                    if (& $insideRoot $found) { $next.Add($found) }
                }
            }
            catch { $null = $_ }
        }
        $current = @($next)
    }
    $files = [System.Collections.Generic.List[string]]::new()
    foreach ($directory in $current) {
        try { foreach ($found in [System.IO.Directory]::EnumerateFiles($directory, $segments[-1], (& $optionsFor ($segments.Count - 1)))) { $files.Add($found) } } catch { $null = $_ }
    }
    return @($files)
}

function Get-SpecrewSessionLoadedFileSnapshot {
    # The hash of every existing file matching the session-loaded globs, keyed by its project-relative path with
    # forward slashes. Globs are project-relative (for example '.squad/agents/*/charter.md').
    param(
        [Parameter(Mandatory = $true)][string]$ProjectPath,
        [Parameter(Mandatory = $true)][string[]]$Globs
    )

    $root = (Resolve-Path -LiteralPath $ProjectPath).ProviderPath
    $snapshot = @{}
    foreach ($glob in $Globs) {
        if ([string]::IsNullOrWhiteSpace($glob)) { continue }
        foreach ($filePath in @(Get-SpecrewGlobFile -Root $root -Glob $glob)) {
            # Only the platform's own separator becomes '/': on Windows that is '\'; off Windows a backslash is part of
            # a name and stays, so the key matches the path git gives (feature 207 round 5 sweep).
            $relative = ([System.IO.Path]::GetRelativePath($root, $filePath)).Replace([System.IO.Path]::DirectorySeparatorChar, '/')
            if ($snapshot.ContainsKey($relative)) { continue }
            $snapshot[$relative] = Get-SpecrewStartWrittenContentHash -Content ([System.IO.File]::ReadAllText($filePath))
        }
    }

    return $snapshot
}

function Read-SpecrewStartWrittenFilesRecord {
    # The recorded hashes, keyed by relative path. A missing or unreadable record reads as empty.
    param([Parameter(Mandatory = $true)][string]$ProjectPath)

    $record = @{}
    $recordPath = Get-SpecrewStartWrittenFilesRecordPath -ProjectPath $ProjectPath
    if (-not (Test-Path -LiteralPath $recordPath -PathType Leaf)) { return $record }
    try {
        $parsed = Get-Content -LiteralPath $recordPath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        if ($null -ne $parsed -and $parsed.PSObject.Properties['files'] -and $null -ne $parsed.files) {
            foreach ($property in $parsed.files.PSObject.Properties) {
                if (Test-SpecrewSharedInstructionFile -RelativePath ([string]$property.Name)) { continue }
                if ([string]$property.Value -match '^[0-9a-f]{64}$') {
                    $record[[string]$property.Name] = [string]$property.Value
                }
            }
        }
    }
    catch {
        return @{}
    }

    return $record
}

function Save-SpecrewStartWrittenFilesRecord {
    # Merge this run's writes into the record: a file whose hash differs between the snapshots taken before and
    # after the run's writes (or that did not exist before) is recorded with its new hash; earlier entries are kept
    # while their file exists; entries for deleted files are dropped. Written whole, atomically.
    param(
        [Parameter(Mandatory = $true)][string]$ProjectPath,
        [Parameter(Mandatory = $true)][System.Collections.IDictionary]$Before,
        [Parameter(Mandatory = $true)][System.Collections.IDictionary]$After
    )

    $merged = @{}
    $existing = Read-SpecrewStartWrittenFilesRecord -ProjectPath $ProjectPath
    foreach ($key in @($existing.Keys)) {
        if ($After.Contains($key)) { $merged[$key] = $existing[$key] }
    }
    foreach ($key in @($After.Keys)) {
        if (Test-SpecrewSharedInstructionFile -RelativePath ([string]$key)) { continue }
        if (-not $Before.Contains($key) -or [string]$Before[$key] -ne [string]$After[$key]) {
            $merged[$key] = [string]$After[$key]
        }
    }

    $files = [ordered]@{}
    foreach ($key in @($merged.Keys | Sort-Object)) { $files[$key] = $merged[$key] }
    $json = ([ordered]@{ schema = 1; files = $files } | ConvertTo-Json -Depth 4) + "`n"

    $recordPath = Get-SpecrewStartWrittenFilesRecordPath -ProjectPath $ProjectPath
    $dir = Split-Path -Parent $recordPath
    if (-not (Test-Path -LiteralPath $dir -PathType Container)) { $null = New-Item -ItemType Directory -Path $dir -Force }
    $tempPath = '{0}.{1}.tmp' -f $recordPath, ([guid]::NewGuid().ToString('N'))
    try {
        [System.IO.File]::WriteAllText($tempPath, $json, [System.Text.UTF8Encoding]::new($false))
        [System.IO.File]::Move($tempPath, $recordPath, $true)
    }
    finally {
        if (Test-Path -LiteralPath $tempPath -PathType Leaf) { Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue }
    }
}

function Get-SpecrewCommittedContentHash {
    # The hash of a file's content at HEAD, or $null when HEAD has no such file. The change detection compares
    # commits, so the committed content (not a working-tree copy this run may already have rewritten) is what counts.
    param(
        [Parameter(Mandatory = $true)][string]$ProjectPath,
        [Parameter(Mandatory = $true)][string]$RelativePath
    )

    # git's path as it is (a backslash in it is part of a name), read through the shared single-value reader: UTF-8,
    # its own process, whatever the console (feature 207 round 5 sweep). Rewritten, '.squad/agents/a\b/charter.md' read
    # the content of '.squad/agents/a/b/charter.md'. Without the reader there is no hash, and the file counts as changed.
    if (-not (Get-Command -Name 'Invoke-SpecrewGitValue' -ErrorAction SilentlyContinue)) {
        $gitReader = @((Join-Path $PSScriptRoot '../../extensions/specrew-speckit/scripts/git-status-entries.ps1'), (Join-Path $ProjectPath '.specify/extensions/specrew-speckit/scripts/git-status-entries.ps1')) |
            Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
        if (-not [string]::IsNullOrWhiteSpace([string]$gitReader)) { try { . $gitReader } catch { $null = $_ } }
    }
    if (-not (Get-Command -Name 'Invoke-SpecrewGitValue' -ErrorAction SilentlyContinue)) { return $null }
    try {
        # './': $RelativePath is relative to the project root git runs in, which can be nested inside the repository;
        # `HEAD:<path>` alone is read from the top level (review round 6 sweep, string-only sites).
        $show = Invoke-SpecrewGitValue -ProjectRoot $ProjectPath -Arguments @('show', ('HEAD:./{0}' -f $RelativePath))
        if (-not $show.Ok) { return $null }
        return (Get-SpecrewStartWrittenContentHash -Content ([string]$show.Value))
    }
    catch {
        return $null
    }
}

function Start-SpecrewStartWrittenRegion {
    # Round 1, F5: one writing step's before snapshot. Each of start's writing steps is its own region, so a change a
    # user or another tool makes while start waits between steps (on a prompt) is never recorded as Specrew's own.
    # Fail-open: $null when the snapshot cannot be taken, and the region then records nothing.
    param(
        [Parameter(Mandatory = $true)][string]$ProjectPath,
        [Parameter(Mandatory = $true)][string[]]$Globs
    )
    try { return (Get-SpecrewSessionLoadedFileSnapshot -ProjectPath $ProjectPath -Globs $Globs) }
    catch { Write-Verbose ("Start-written region not opened: {0}" -f $_.Exception.Message); return $null }
}

function Complete-SpecrewStartWrittenRegion {
    # Records the session-loaded files the region's step created or changed. Fail-open: a failed record only means the
    # next start may pause on these files, as it did before T020.
    param(
        [Parameter(Mandatory = $true)][string]$ProjectPath,
        [Parameter(Mandatory = $true)][string[]]$Globs,
        [AllowNull()][System.Collections.IDictionary]$Before
    )
    if ($null -eq $Before) { return }
    try {
        $after = Get-SpecrewSessionLoadedFileSnapshot -ProjectPath $ProjectPath -Globs $Globs
        Save-SpecrewStartWrittenFilesRecord -ProjectPath $ProjectPath -Before $Before -After $after
    }
    catch {
        Write-Warning ("Could not record the files start wrote: {0}" -f $_.Exception.Message)
    }
}
