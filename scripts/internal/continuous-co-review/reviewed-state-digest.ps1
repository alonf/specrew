$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# HARD dependency (DRIFT-198-I009-018): absent, digest denial and machinery dedup silently
# compared with a DIFFERENT case rule instead of the volume's own.
if (-not (Get-Command -Name 'Get-ContinuousCoReviewPathCaseSensitive' -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'path-identity.ps1')
}
# The shared git readers (feature 207 round 5 sweep, groups #13 and #14). Every git read whose output is used as paths goes
# through the NUL reader, which runs git in its own process decoded as UTF-8: PowerShell's native pipe decodes by the
# console's code page, so on a console that is not UTF-8 a -z read still garbled a non-ASCII name. Loaded WHEN PRESENT,
# from the extension's scripts folder only - the source tree's, or a deployed project's .specify copy - the same as
# worktree-navigator.ps1; the digest and its key fail closed at call time without it. Never required at load: a hard
# dependency made the whole deployed runtime fail to load (Specrew CI red on 7974d1f2d, co-review-deploy-completeness).
if (-not (Get-Command -Name 'Invoke-SpecrewGitNulRecords' -ErrorAction SilentlyContinue)) {
    $specrewGitReaders = @((Join-Path $PSScriptRoot '../../../extensions/specrew-speckit/scripts/git-status-entries.ps1'), (Join-Path $PSScriptRoot '../../../.specify/extensions/specrew-speckit/scripts/git-status-entries.ps1')) |
        Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
    if (-not [string]::IsNullOrWhiteSpace([string]$specrewGitReaders)) { try { . $specrewGitReaders } catch { $null = $_ } }
}

# T065 / FR-025 / SEC-002: content-addressed reviewed-state identity.
#
# A co-review run records a digest of the EXACT worktree content it reviewed, computed via
# a TEMPORARY git index (GIT_INDEX_FILE) so the real index/HEAD are never touched. The
# digest is a git tree-id over tracked + untracked-non-ignored content (`git add -A`),
# minus methodology/runtime machinery and explicit human scope exclusions. Gitignored
# untracked files are excluded by Git's own repository policy; tracked files remain reviewable
# even when a later ignore rule matches them. The gate's freshness
# check is "current worktree tree-id == a passing run's recorded tree-id". This structurally
# closes the non-ignored untracked blind spot, the empty-diff trust (the empty tree has the
# well-known id below), and the diff path-parsing nits without pulling build/runtime artifacts
# into the review candidate.

function Get-ContinuousCoReviewSecretAmbientDenylist {
    # The DIGEST-IDENTITY denylist: paths kept OUT of the content-addressed tree-id.
    #
    # F1 (145 adversarial review): this list must exclude ONLY genuine non-source -
    # runtime/ambient directories and true secret/credential FILES (by exact name or
    # secret-file extension). It MUST NOT substring-match source names: a `*secret*` or
    # `*credential*` glob strips legitimate source like `src/credentials.ts` or
    # `lib/secret-rotation.go` from the gate identity, so a post-pass edit to that source
    # is invisible to freshness == a false-allow on un-reviewed source (the exact FR-025
    # defect this feature exists to prevent). Those two substring globs are intentionally
    # ABSENT here. (Confidentiality - not showing a secret FILE to the reviewer - is a
    # separate, broader concern owned by the reviewer-bundle path, not the gate identity.)
    return @(
        '.env', '.env.*', '*.pem', '*.pfx', '*.p12', '*.key', '*.token',
        'id_rsa', 'id_rsa.*', 'id_ed25519', 'id_ed25519.*', '.netrc', '.npmrc', '.pypirc',
        'node_modules/**', 'dist/**', 'build/**', 'out/**', 'target/**', 'bin/**', 'obj/**',
        '.venv/**', 'venv/**', '__pycache__/**', '.tox/**', '.gradle/**', '.next/**',
        '.git/**', '.specrew/**', '.squad/**', '.specify/**', '.scratch/**',
        # T017 INTERIM (2026-07-12): the SIX known review-closeout scaffolder staging
        # byproducts, path-and-name specific under specs/*/iterations/*. This classifier
        # remains narrow for reviewer-bundle compatibility; the digest now respects
        # `.gitignore` for every untracked path and never force-adds ignored content.
        # T017 REALIZED the ONE machinery source (Get-ContinuousCoReviewMachineryPaths, consumed by BOTH the digest
        # AND the worktree strip - see the $machineryPatterns wiring below). These .pending patterns are
        # digest-specific scaffolder-BYPRODUCT hygiene (NOT host machinery), so they correctly stay here, not in the
        # shared machinery list.
        'specs/*/iterations/*/code-map.md.pending',
        'specs/*/iterations/*/coverage-evidence.md.pending',
        'specs/*/iterations/*/dashboard.md.pending',
        'specs/*/iterations/*/dependency-report.md.pending',
        'specs/*/iterations/*/review-diagrams.md.pending',
        'specs/*/iterations/*/reviewer-index.md.pending'
    )
}

function Get-ContinuousCoReviewDigestRuntimeStripList {
    # The DIGEST-IDENTITY strip list: paths removed from the FINAL index (the tree-id).
    #
    # 145 correctness review: anything excluded from the identity is a FALSE-ALLOW vector (a
    # post-pass edit to an excluded path leaves the tree-id unchanged -> the gate allows
    # un-reviewed source). So this list excludes ONLY genuinely-non-source paths by anchored
    # subtree: the tool's own runtime trees and package-manager-managed dirs. It MUST NOT
    # contain secret-FILE/extension globs (`*.key`/`*.token`/`*.pem` strip real source like
    # `src/keymap.key`) or ambiguous build-output dirs (`bin/`/`obj/`/`dist/` are committed
    # source in polyglot repos). Secret CONFIDENTIALITY is the reviewer-bundle path's concern,
    # not the gate identity. Gitignored ambient/secret junk is kept out by normal Git semantics.
    return @(
        '.git/**', '.specrew/**', '.squad/**', '.specify/**', '.scratch/**',
        'node_modules/**', '.venv/**', 'venv/**', '__pycache__/**', '.tox/**', '.gradle/**', '.next/**'
    )
}

function Get-ContinuousCoReviewEmptyTreeId {
    # The well-known git SHA-1 of the empty tree; the no-content guard for the gate (NEW-2).
    return '4b825dc642cb6eb9a060e54bf8d69288fbee4904'
}

function Test-ContinuousCoReviewDigestPathDenied {
    param(
        [Parameter(Mandatory)]
        [string] $Path,

        [string[]] $Denylist = @(),

        # LITERAL repository identities (machinery paths). Matched by exact identity and subtree
        # only - never as globs, because a legal directory name holding wildcard metacharacters
        # (`generated[1]`) would otherwise match unrelated source (`generated1`) and drop real
        # reviewable code out of the tree identity, which is the false-allow this list prevents.
        [string[]] $LiteralPath = @(),

        # Root whose VOLUME decides case semantics. Case sensitivity is a volume property, not an
        # OS-family one; undetermined resolves to 'distinct' so this predicate strips LESS and can
        # never remove a case-distinct reviewable path from the identity.
        [string] $CaseRoot = '.',

        # The path is one git gave, which always separates with '/': a backslash in it is part of a file's name (legal
        # off Windows) and is kept. Rewritten, the root file `.specrew\notes.md` read as machinery under `.specrew/`
        # (feature 207 round 5 sweep, the backslash group). Without it the path is read as a Windows file-system path.
        [switch] $FromGit
    )

    $normalized = if ($FromGit) { ([string]$Path).TrimEnd('/') } else { ($Path -replace '\\', '/').TrimEnd('/') }
    if ([string]::IsNullOrWhiteSpace($normalized)) {
        return $true
    }

    $leaf = $normalized.Split('/')[-1]
    $comparison = Get-ContinuousCoReviewPathComparison -Path $CaseRoot -WhenUndetermined 'distinct'
    $wildcardOptions = if ($comparison -eq [System.StringComparison]::OrdinalIgnoreCase) { [System.Management.Automation.WildcardOptions]::IgnoreCase } else { [System.Management.Automation.WildcardOptions]::None }

    foreach ($literal in @($LiteralPath)) {
        if ([string]::IsNullOrWhiteSpace($literal)) { continue }
        $normalizedLiteral = ([string]$literal -replace '\\', '/').Trim('/')
        if ([string]::IsNullOrWhiteSpace($normalizedLiteral)) { continue }
        if ($normalized.Equals($normalizedLiteral, $comparison) -or $normalized.StartsWith("$normalizedLiteral/", $comparison)) {
            return $true
        }
    }

    foreach ($pattern in @($Denylist)) {
        if ([string]::IsNullOrWhiteSpace($pattern)) {
            continue
        }

        $normalizedPattern = ($pattern -replace '\\', '/')
        if ($normalizedPattern.EndsWith('/**')) {
            $prefix = $normalizedPattern.Substring(0, $normalizedPattern.Length - 3)
            if ($normalized.Equals($prefix, $comparison) -or $normalized.StartsWith("$prefix/", $comparison)) {
                return $true
            }
            continue
        }

        $wildcard = [System.Management.Automation.WildcardPattern]::new($normalizedPattern, $wildcardOptions)
        if ($wildcard.IsMatch($normalized) -or $wildcard.IsMatch($leaf)) {
            return $true
        }
    }

    return $false
}

function New-ContinuousCoReviewDigestResult {
    param(
        [Parameter(Mandatory)]
        [bool] $Ok,

        [AllowNull()]
        [string] $TreeId,

        [AllowNull()]
        [string] $FailureReason,

        [int] $IncludedIgnoredCount = 0,

        [string[]] $MachineryPaths = @(),

        [string[]] $ExcludedPathPatterns = @()
    )

    $canonicalExclusions = @($ExcludedPathPatterns | ForEach-Object {
        $normalized = ([string]$_ -replace '\\', '/').Trim()
        while ($normalized.StartsWith('./', [StringComparison]::Ordinal)) { $normalized = $normalized.Substring(2) }
        $normalized
    })
    $canonicalExclusions = Get-ContinuousCoReviewOrdinalUniquePath -Path $canonicalExclusions
    # Dedup is load-bearing, and it must be ORDINAL. Sort-Object -Unique folds case by default, so on a
    # case-sensitive worktree `Foo/**` and `foo/**` - two DIFFERENT operator authorities - collapsed
    # to one, and the discarded subtree stayed in the reviewed digest and the materialized target
    # even though the operator explicitly excluded it (co-review finding, run
    # run-f198-i009-aab37c3b-codex-2). Keeping both spellings is safe on every volume: where the
    # volume folds case they select the same files, and where it does not they are genuinely
    # distinct authorities. Never fold here - that direction can only ever under-exclude.
    # `-CaseSensitive` was the earlier fix and was NOT enough: it flips only the case flag and leaves
    # the comparison culture-aware, so composed vs decomposed Unicode still collapsed
    # (DRIFT-198-I009-033). The primitive above is Ordinal in both dedup and ordering.
    $exclusionBytes = [Text.Encoding]::UTF8.GetBytes(($canonicalExclusions -join "`n"))
    $exclusionSha256 = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($exclusionBytes)).ToLowerInvariant()
    return [pscustomobject][ordered]@{
        schema_version         = '1.0'
        ok                     = $Ok
        tree_id                = $TreeId
        is_empty               = ($Ok -and $TreeId -eq (Get-ContinuousCoReviewEmptyTreeId))
        included_ignored_count = $IncludedIgnoredCount
        machinery_paths        = @($MachineryPaths)
        excluded_path_patterns = @($canonicalExclusions)
        excluded_path_patterns_sha256 = $exclusionSha256
        failure_reason         = $FailureReason
    }
}

function ConvertFrom-ContinuousCoReviewNulList {
    param(
        [AllowNull()]
        $Raw
    )

    $text = if ($null -eq $Raw) { '' } elseif ($Raw -is [array]) { $Raw -join "`n" } else { [string] $Raw }
    return @($text -split "`0" | Where-Object { $_ -ne '' })
}

function Invoke-ContinuousCoReviewGitPathBatch {
    # Run `git <GitArgs> -- <paths>` in CHUNKS from the CURRENT location (+ the ambient GIT_INDEX_FILE).
    # Replaces an O(files) subprocess-PER-PATH fan-out: the reviewed-state digest staged/stripped one
    # path per git call, which was ~24s on a real .specify-deployed tree (172 files) -> the navigator
    # blew the dispatcher's ~20s provider budget and NEVER fired (the iter-006 live-e2e third first-run
    # failure). Identity-preserving: the SAME paths reach the index, so git write-tree yields the SAME
    # tree-id. Chunked to stay under the OS command-line length limit.
    param(
        [Parameter(Mandatory)]
        [string[]] $GitArgs,

        [string[]] $Paths = @(),

        [int] $ChunkSize = 200
    )

    if ($null -eq $Paths -or $Paths.Count -eq 0) { return }
    # These are LITERAL repository identities from `git ls-files`, not user globs. Without literal
    # pathspec magic a legal name holding metacharacters (`generated[1]`) would select unrelated
    # source and strip it from - or stage it into - the reviewed identity.
    # Called directly: the file-scope load above guarantees the primitive. The former per-path
    # `Get-Command` guard carried a hand-copied second implementation of it, which is the
    # duplicate-rule problem the primitive exists to remove (DRIFT-198-I009-018).
    # -FromGit: every caller passes paths git gave, and a backslash in one is part of its name - rewritten, the batch
    # named a different file (feature 207 round 5 sweep, the backslash group).
    $literalPaths = @($Paths | ForEach-Object { ConvertTo-ContinuousCoReviewLiteralPathspec -Path $_ -FromGit })
    for ($i = 0; $i -lt $literalPaths.Count; $i += $ChunkSize) {
        $end = [Math]::Min($i + $ChunkSize, $literalPaths.Count) - 1
        $chunk = @($literalPaths[$i..$end])
        & git @GitArgs -- @chunk 2>$null | Out-Null
    }
}

function Get-ContinuousCoReviewDigestWorktreeKey {
    # THE CACHE KEY IS THE WORKTREE'S CONTENT STATE, read the way git reads it: HEAD, the porcelain listing
    # (every staged, modified, and untracked-non-ignored path with its status), and the size and mtime of
    # each listed file - git's own stat cache trusts exactly this. Two worktrees with the same key have the
    # same reviewable content, so they have the same tree id. Anything that changes content changes the
    # listing or a listed file's stat, and the key with it. Returns '' when it cannot be built, and '' never
    # matches a stored key.
    param([Parameter(Mandatory)][string] $RepoRoot, [string[]] $ExcludedPathPatterns = @())
    # Without the shared reader there is no key: '' never matches a stored key, and nothing is cached under it.
    if (-not (Get-Command -Name 'Invoke-SpecrewGitNulRecords' -ErrorAction SilentlyContinue)) { return '' }
    if (-not (Get-Command -Name 'Invoke-SpecrewGitValue' -ErrorAction SilentlyContinue)) { return '' }
    try {
        Push-Location -LiteralPath $RepoRoot
        try {
            $head = ([string](& git rev-parse HEAD 2>$null)).Trim()
            if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($head)) { return '' }
            # GIT'S PATHS ARE RELATIVE TO THE REPOSITORY'S TOP LEVEL, not to $RepoRoot, which can be a project nested
            # inside its repository (review round 6, finding-0df8fa627c2e5d36). The top level is read once, raw, and
            # every listed file is found from it with [IO.Path]::Combine, which keeps git's spelling: Join-Path reads a
            # '\' in a name as a separator off Windows. Without the top level there is no key, so no cached digest is
            # reused; falling back to $RepoRoot would stat the wrong files in a nested project.
            $topRun = Invoke-SpecrewGitValue -ProjectRoot $RepoRoot -Arguments @('rev-parse', '--show-toplevel')
            if (-not $topRun.Ok -or [string]::IsNullOrEmpty([string]$topRun.Value)) { return '' }
            $gitTop = [string]$topRun.Value
            # Through the shared NUL reader (UTF-8 whatever the console's code page; feature 207 round 5 sweep, #13): a
            # garbled name failed File.Exists below, its size and mtime left the key, and a further edit reused a stale
            # digest.
            $statusRun = Invoke-SpecrewGitNulRecords -ProjectRoot $RepoRoot -Arguments @('status', '--porcelain=v1', '-z', '--untracked-files=all')
            if (-not $statusRun.Ok) { return '' }
            $rawStatus = @($statusRun.Records)
            $parts = [System.Collections.Generic.List[string]]::new()
            $parts.Add('head=' + $head)
            $parts.Add('exclusions=' + (@($ExcludedPathPatterns) -join '|'))
            # A rename or copy is written "XY <new>\0<old>\0": its second record is the SOURCE path, consumed with its
            # entry and kept in the entry's line, never read as another "XY path" entry - which cut three characters off
            # it (feature 207 round 2 sweep, reader 10).
            $records = @($rawStatus)
            $entries = [System.Collections.Generic.List[object]]::new()
            for ($recordIndex = 0; $recordIndex -lt $records.Count; $recordIndex++) {
                $record = [string]$records[$recordIndex]
                if ([string]::IsNullOrWhiteSpace($record) -or $record.Length -lt 4) { continue }
                $source = ''
                if ($record.Substring(0, 2) -cmatch '[RC]' -and $recordIndex + 1 -lt $records.Count) {
                    $recordIndex++
                    $source = [string]$records[$recordIndex]
                }
                $entries.Add([pscustomobject]@{ Status = $record.Substring(0, 2); Path = $record.Substring(3); Source = $source })
            }
            # THE INDEX MODE IS PART OF THE KEY (R1, the independent review of ebb7597f). `git update-index
            # --chmod=+x` on a staged file under core.filemode=false changes the tree identity and nothing this key
            # used to read: not the porcelain letters, not the bytes, not the size, not the mtime. One `ls-files
            # -s` over the listed paths carries the mode the tree will carry. Keyed ORDINALLY (review round 7,
            # finding-cfee449e4a05f2cf): a PowerShell hashtable compares keys without case, so on a case-sensitive
            # checkout 'src/foo.sh' overwrote the mode of 'src/Foo.sh' and a chmod of the first left the key unchanged.
            $indexModes = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
            $listedPaths = @($entries | ForEach-Object { [string]$_.Path } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
            if ($listedPaths.Count -gt 0) {
                # git's own names, passed back as literal pathspecs through the one primitive: a name holding '*', '?' or
                # '[' is that file. Run from the top level, where a pathspec and the names ls-files prints are relative
                # to the same folder as the porcelain paths, so the modes are keyed by the listed path (round 6).
                $stageRun = Invoke-SpecrewGitNulRecords -ProjectRoot $gitTop -Arguments (@('ls-files', '-s', '-z', '--') + @($listedPaths | ForEach-Object { ConvertTo-ContinuousCoReviewLiteralPathspec -Path $_ -FromGit }))
                if ($stageRun.Ok) {
                    foreach ($stageEntry in @($stageRun.Records)) {
                        # "<mode> <sha> <stage>\t<path>"
                        $tab = $stageEntry.IndexOf([char]9)
                        if ($tab -lt 0) { continue }
                        $meta = $stageEntry.Substring(0, $tab).Split(' ')
                        if ($meta.Count -ge 1) { $indexModes[$stageEntry.Substring($tab + 1)] = [string]$meta[0] }
                    }
                }
            }
            foreach ($entry in $entries) {
                # the source path joins the status letters, so a rename from a different source keys differently
                $status = if ([string]::IsNullOrEmpty([string]$entry.Source)) { [string]$entry.Status } else { '{0}<{1}' -f $entry.Status, $entry.Source }
                $relative = [string]$entry.Path
                $stat = ''
                $full = [IO.Path]::Combine($gitTop, $relative)
                if ([IO.File]::Exists($full)) {
                    $info = [IO.FileInfo]::new($full)
                    $stat = '{0}:{1}' -f $info.Length, $info.LastWriteTimeUtc.Ticks
                }
                $mode = if ($indexModes.ContainsKey($relative)) { [string]$indexModes[$relative] } else { '' }
                $parts.Add(('{0} {1} {2} {3}' -f $status, $relative, $stat, $mode))
            }
            $bytes = [Text.Encoding]::UTF8.GetBytes(($parts -join "`n"))
            return ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))).ToLowerInvariant()
        }
        finally { Pop-Location }
    }
    catch { return '' }
}

function Get-ContinuousCoReviewDigestCachePath {
    # THE CACHE LIVES IN THE GIT DIRECTORY, not in the worktree. The first version wrote it under
    # `.specrew/runtime`, and on a repository that does not ignore that directory the cache file appeared in
    # `git status` - which is (a) a worktree mutation the verification runner rightly refuses, and (b) a
    # change to the very porcelain listing the cache key is built from, so every write would have
    # invalidated the entry it just stored. A git-derived identity belongs where git keeps its own derived
    # state; `--git-path` resolves per worktree, and nothing under the git dir is ever in a listing or a tree.
    param([Parameter(Mandatory)][string] $RepoRoot)
    try {
        Push-Location -LiteralPath $RepoRoot
        try {
            # Feature 207 round 5 sweep (D): through the shared single-value reader (its own process, UTF-8, only the
            # final newline removed). In a linked worktree git answers with an absolute path under the main repository's
            # git dir, which the native pipe decoded by the console's code page. Without the reader, no cache path.
            if (-not (Get-Command -Name 'Invoke-SpecrewGitValue' -ErrorAction SilentlyContinue)) { return '' }
            $gitPathRead = Invoke-SpecrewGitValue -ProjectRoot $RepoRoot -Arguments @('rev-parse', '--git-path', 'specrew-reviewed-state-digest-cache.json')
            $gitPath = if ($gitPathRead.Ok) { [string]$gitPathRead.Value } else { '' }
            if ([string]::IsNullOrEmpty($gitPath)) { return '' }
            if (-not [IO.Path]::IsPathRooted($gitPath)) { $gitPath = [IO.Path]::GetFullPath((Join-Path $RepoRoot $gitPath)) }
            return $gitPath
        }
        finally { Pop-Location }
    }
    catch { return '' }
}

function Get-ContinuousCoReviewReviewedStateDigest {
    param(
        [Parameter(Mandatory)]
        [string] $RepoRoot,

        [string[]] $ExcludedPathPatterns = @(),

        # AN AUTHORITY CHECK NEVER TRUSTS A CACHE (R1, the independent review of ebb7597f). The digest is
        # DIRECT by default. Only the advisory Stop-hook path - the navigator's packet decision and older-tree
        # note, the checkpoint identity, the conformance provider's coverage line - passes -AllowCache, because a
        # key made of metadata is not tree equality: a same-length edit with its mtime put back reads as
        # unchanged, and the gate that decides sign-off must never read that. Measured after the pruned walk,
        # the direct computation is 2-3 s on the self-host repo; the cache saves ~2 s on a path that can afford
        # to be advisory and nothing on a path that cannot.
        [switch] $AllowCache,

        # Retained for callers that spell the default out: never read the cache (the default now).
        [switch] $NoCache
    )

    $resolvedRepoRoot = (Resolve-Path -LiteralPath $RepoRoot).Path

    # Fail closed without the shared git reader: the digest reads its index listings through it, never through the
    # console's code page (feature 207 round 5 sweep).
    if (-not (Get-Command -Name 'Invoke-SpecrewGitNulRecords' -ErrorAction SilentlyContinue)) {
        return New-ContinuousCoReviewDigestResult -Ok $false -FailureReason "git-reader-unavailable: Specrew's shared git reader (git-status-entries.ps1) is missing from the extension scripts; run 'specrew update' to restore it" -ExcludedPathPatterns $ExcludedPathPatterns
    }

    # THE DIGEST IS CACHED BY WORKTREE STATE (PRED-BETA4-018). Measured on the self-host repo: 18-37 s per
    # computation, inside a Stop hook whose whole budget is 20 s shared by three providers - the conformance
    # provider was killed before the turn counter and the token consumption on every material stop, and the
    # navigator was never reached. A stop that changed nothing since the last digest gets the last answer,
    # keyed by content state, not by time: any change to HEAD, to the porcelain listing, or to a listed
    # file's size or mtime is a different key. The cache lives in the GIT DIRECTORY (see
    # Get-ContinuousCoReviewDigestCachePath), which is never in a listing or a tree, so writing it does not
    # move the key it protects. A miss, a corrupt file, or an unwritable directory all fall through to the
    # full computation; nothing here can make the digest wrong, only slower.
    $worktreeKey = if ($AllowCache -and -not $NoCache) { Get-ContinuousCoReviewDigestWorktreeKey -RepoRoot $resolvedRepoRoot -ExcludedPathPatterns $ExcludedPathPatterns } else { '' }
    $cachePath = Get-ContinuousCoReviewDigestCachePath -RepoRoot $resolvedRepoRoot
    if ([string]::IsNullOrWhiteSpace($cachePath)) { $worktreeKey = '' }
    if (-not [string]::IsNullOrWhiteSpace($worktreeKey) -and (Test-Path -LiteralPath $cachePath -PathType Leaf)) {
        try {
            $cached = Get-Content -LiteralPath $cachePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
            if ($null -ne $cached -and [string]$cached.schema_version -ceq '1.0' -and [string]$cached.worktree_key -ceq $worktreeKey -and
                [string]$cached.tree_id -match '^[0-9a-f]{40}$') {
                return New-ContinuousCoReviewDigestResult -Ok $true -TreeId ([string]$cached.tree_id) -IncludedIgnoredCount ([int]$cached.included_ignored_count) `
                    -MachineryPaths @($cached.machinery_paths | ForEach-Object { [string]$_ }) -ExcludedPathPatterns @($cached.excluded_path_patterns | ForEach-Object { [string]$_ })
            }
        }
        catch { $null = $_ }
    }
    # T017 (FR-012): the METHODOLOGY MACHINERY excluded from the digest identity is the SAME single source the
    # WORKTREE strip uses - Get-ContinuousCoReviewMachineryPaths (core tool dirs + marker-detected + host-mirror
    # subdirs, context-aware). By construction the digest and worktree strip the SAME machinery, so they cannot
    # drift, and the identity covers EXACTLY the reviewable content the reviewer sees (machinery stripped from the
    # worktree is also out of the identity - NOT a false-allow: the reviewer never sees machinery, so it is not
    # reviewed source; .github/workflows and all non-machinery source stay IN both). Converted to strip patterns
    # (<path> for a file, <path>/** for a subtree). Applied to BOTH digest lists.
    # The ONE machinery source (Get-ContinuousCoReviewMachineryPaths) lives in worktree-reviewer.ps1, which _load.ps1
    # does NOT dot-source (it loads only shared leaf-modules). BOOTSTRAP it if absent (same pattern as the T100
    # process-tree helper). FAIL LOUDLY if it cannot be LOADED or EXECUTED - a silent no-strip would let the digest
    # identity DIVERGE from the worktree strip (both must derive machinery from the SAME resolver; maintainer
    # acceptance 2026-07-12). The worktree strip likewise throws if the resolver fails.
    if (-not (Get-Command -Name 'Get-ContinuousCoReviewMachineryPaths' -ErrorAction SilentlyContinue)) {
        $wrPath = Join-Path $PSScriptRoot 'worktree-reviewer.ps1'
        if (Test-Path -LiteralPath $wrPath -PathType Leaf) { try { . $wrPath } catch { $null = $_ } }
    }
    if (-not (Get-Command -Name 'Get-ContinuousCoReviewMachineryPaths' -ErrorAction SilentlyContinue)) {
        return New-ContinuousCoReviewDigestResult -Ok $false -FailureReason 'machinery-resolver-unavailable (the one shared machinery resolver could not be loaded - refusing a digest that would diverge from the worktree strip)'
    }
    $machineryPaths = @()
    try {
        foreach ($m in @(Get-ContinuousCoReviewMachineryPaths -RepoRoot $resolvedRepoRoot)) {
            if ([string]::IsNullOrWhiteSpace($m)) { continue }
            $normalized = ([string]$m -replace '\\', '/').Trim('/')
            if ([string]::IsNullOrWhiteSpace($normalized)) { continue }
            $machineryPaths += $normalized
        }
        # Dedup on the worktree's real case rule. Sort-Object -Unique folds case by default, which
        # discarded one of two case-distinct machinery directories on a case-sensitive worktree and
        # left its files in the frozen candidate.
        $machineryComparer = Get-ContinuousCoReviewPathComparer -Path $resolvedRepoRoot -WhenUndetermined 'distinct'
        $machinerySet = [Collections.Generic.HashSet[string]]::new($machineryComparer)
        foreach ($candidate in $machineryPaths) { $null = $machinerySet.Add($candidate) }
        $machineryPaths = @($machinerySet | Sort-Object)
    }
    catch {
        return New-ContinuousCoReviewDigestResult -Ok $false -FailureReason ('machinery-resolver-failed: ' + [string]$_.Exception.Message)
    }
    $canonicalExclusions = @($ExcludedPathPatterns | ForEach-Object {
        $normalized = ([string]$_ -replace '\\', '/').Trim()
        while ($normalized.StartsWith('./', [StringComparison]::Ordinal)) { $normalized = $normalized.Substring(2) }
        $normalized
    })
    $canonicalExclusions = Get-ContinuousCoReviewOrdinalUniquePath -Path $canonicalExclusions
    # Dedup is load-bearing, and it must be ORDINAL. Sort-Object -Unique folds case by default, so on a
    # case-sensitive worktree `Foo/**` and `foo/**` - two DIFFERENT operator authorities - collapsed
    # to one, and the discarded subtree stayed in the reviewed digest and the materialized target
    # even though the operator explicitly excluded it (co-review finding, run
    # run-f198-i009-aab37c3b-codex-2). Keeping both spellings is safe on every volume: where the
    # volume folds case they select the same files, and where it does not they are genuinely
    # distinct authorities. Never fold here - that direction can only ever under-exclude.
    # `-CaseSensitive` was the earlier fix and was NOT enough: it flips only the case flag and leaves
    # the comparison culture-aware, so composed vs decomposed Unicode still collapsed
    # (DRIFT-198-I009-033). The primitive above is Ordinal in both dedup and ordering.
    # Machinery identities stay LITERAL and are passed separately; only the shipped strip globs and
    # the human's exclusion patterns are glob-evaluated.
    $stripList = @(Get-ContinuousCoReviewDigestRuntimeStripList) + @($canonicalExclusions)
    $tempIndex = Join-Path ([System.IO.Path]::GetTempPath()) ('ccr-idx-' + [System.Guid]::NewGuid().ToString('N'))

    $hadPreviousIndex = Test-Path env:GIT_INDEX_FILE
    $previousIndex = if ($hadPreviousIndex) { $env:GIT_INDEX_FILE } else { $null }

    Push-Location -LiteralPath $resolvedRepoRoot
    try {
        # core.filemode=false hosts (the Windows default): the filesystem carries NO executable bit,
        # so git preserves modes from the PRIOR index entry — but this digest stages into a FRESH
        # EMPTY index, where no prior entry exists. `git add -A` then stages every file as 100644,
        # silently stripping the bit from tracked 100755 entrypoints (bin/*, install.sh), and the
        # reviewer's baseline->digest diff fabricates a mode regression on every shipped Unix
        # wrapper (the recurring co-review phantom / DRIFT-198-I001-001). Capture the REAL index's
        # 100755 paths BEFORE switching indexes, and restore them after staging. Applied only when
        # filemode is off: on Unix the filesystem bit is authoritative and a deliberate working-tree
        # chmod must keep flowing into the digest. (Reused verbatim from Devin ec90e1b6, T034b partial.)
        $execBitPaths = @()
        $coreFilemode = ([string](& git config --get core.filemode 2>$null)).Trim()
        if ($coreFilemode -ieq 'false') {
            # Through the shared NUL reader (feature 207 round 5 sweep, #14): decoded by a console that is not UTF-8, a
            # non-ASCII 100755 path failed Test-Path below and lost its exec bit in the digest tree.
            $indexRun = Invoke-SpecrewGitNulRecords -ProjectRoot $resolvedRepoRoot -Arguments @('ls-files', '-z', '-s')
            if ($indexRun.Ok) {
                foreach ($indexEntry in @($indexRun.Records)) {
                    if ($indexEntry -match '^100755 [0-9a-f]{40,64} \d\t(.+)$') { $execBitPaths += $Matches[1] }
                }
            }
        }

        # Seed the temporary index from the repository's real index. This preserves every
        # tracked path (including a tracked file later matched by .gitignore), staged additions,
        # and executable modes without mutating the caller's index. `git add -A` then overlays
        # the current working tree and adds only untracked NON-IGNORED files. Starting from an
        # empty temporary index would incorrectly drop tracked-but-ignored paths.
        # Feature 207 round 5 sweep (D): the real index's path through the shared single-value reader (its own process,
        # UTF-8, only the final newline removed). In a linked worktree git answers with an absolute path under the main
        # repository's git dir; decoded by the console's code page it named no file, the seed below was skipped, and
        # tracked-but-ignored files silently left the reviewed identity.
        $realIndexRead = Invoke-SpecrewGitValue -ProjectRoot $resolvedRepoRoot -Arguments @('rev-parse', '--git-path', 'index')
        if (-not $realIndexRead.Ok -or [string]::IsNullOrEmpty([string]$realIndexRead.Value)) {
            return New-ContinuousCoReviewDigestResult -Ok $false -FailureReason 'git-index-path-unavailable' -ExcludedPathPatterns $canonicalExclusions
        }
        $realIndexPath = [string]$realIndexRead.Value
        if (-not [IO.Path]::IsPathRooted($realIndexPath)) {
            $realIndexPath = [IO.Path]::GetFullPath((Join-Path $resolvedRepoRoot $realIndexPath))
        }
        if ([IO.File]::Exists($realIndexPath)) {
            Copy-Item -LiteralPath $realIndexPath -Destination $tempIndex -Force
        }
        $env:GIT_INDEX_FILE = $tempIndex

        & git add -A 2>$null | Out-Null
        if ($LASTEXITCODE -ne 0) {
            return New-ContinuousCoReviewDigestResult -Ok $false -FailureReason 'git-add-all-failed' -ExcludedPathPatterns $canonicalExclusions
        }
        if ($execBitPaths.Count -gt 0) {
            # Only restore paths still present in the working tree: update-index aborts a whole
            # chunk on the first missing path (deleted-in-worktree file), and the batch helper
            # swallows that failure — which would leave later paths in the chunk unrestored.
            # Path.Combine, not a PowerShell path cmdlet: off Windows those turn a backslash in a name git gave into '/'.
            $execBitPaths = @($execBitPaths | Where-Object { [IO.File]::Exists([IO.Path]::Combine($resolvedRepoRoot, [string]$_)) })
            Invoke-ContinuousCoReviewGitPathBatch -GitArgs @('update-index', '--chmod=+x') -Paths $execBitPaths
        }

        # Deliberately do not force-add ignored files. `.gitignore` is the repository's product
        # source boundary for untracked content; build outputs, local settings, and runtime
        # databases must never inflate or destabilize a review candidate.
        $included = 0

        # Strip only the genuinely-non-source runtime/dep paths from the final index (e.g. the
        # gate's own .specrew/review evidence, which must NEVER perturb the digest it checks).
        # This uses the MINIMAL strip list, NOT the broad denylist, so tracked SOURCE - even a
        # file named `keymap.key` or a script in `bin/` - stays in the tree-id and its drift is
        # detected (the 145 correctness false-allow fix).
        # Through the shared NUL reader (feature 207 round 5 sweep, #14), which inherits GIT_INDEX_FILE and so lists the
        # temporary index: decoded by a console that is not UTF-8, a non-ASCII machinery path was garbled, its batched
        # `git rm --cached` matched nothing and failed, and that path - with every path in its batch - stayed in the tree.
        $stagedRun = Invoke-SpecrewGitNulRecords -ProjectRoot $resolvedRepoRoot -Arguments @('ls-files', '-z')
        $rawStaged = @($stagedRun.Records)
        if ($stagedRun.Ok) {
            # Collect the genuinely-non-source staged paths, then drop them from the index in BATCHED
            # git calls (NOT one `git rm --cached` per path - the ~24s O(files) fan-out on .specify).
            #
            # THE PREDICATE IS NOT CALLED FOR EVERY PATH, and the reason is measured (PRED-BETA4-018): on
            # the self-host repo, 5,792 tracked paths x ~2.4 ms a call = 14 s, inside a Stop hook whose
            # whole budget is 20 s - the conformance provider was killed before the turn counter and the
            # token consumption on every material stop. A path can only be denied by a LITERAL machinery
            # path or a `<prefix>/**` pattern if its FIRST segment equals the first segment of that
            # prefix, so those first segments are collected once and paths outside them skip the call.
            # The predicate itself is unchanged, and the tree id it produces is byte-identical. The one
            # case that defeats a prefix test - a pattern that is not `<prefix>/**`, such as `*.tmp` - forces
            # the full scan for every path, which is the pre-existing cost and the pre-existing result.
            $pathComparer = Get-ContinuousCoReviewPathComparer -Path $resolvedRepoRoot -WhenUndetermined 'distinct'
            $deniableFirstSegments = [Collections.Generic.HashSet[string]]::new($pathComparer)
            $everyPathNeedsThePredicate = $false
            foreach ($literal in @($machineryPaths)) {
                $normalizedLiteral = ([string]$literal -replace '\\', '/').Trim('/')
                if ([string]::IsNullOrWhiteSpace($normalizedLiteral)) { continue }
                $null = $deniableFirstSegments.Add($normalizedLiteral.Split('/')[0])
            }
            foreach ($pattern in @($stripList)) {
                if ([string]::IsNullOrWhiteSpace($pattern)) { continue }
                $normalizedPattern = ([string]$pattern -replace '\\', '/')
                if ($normalizedPattern.EndsWith('/**')) {
                    $prefix = $normalizedPattern.Substring(0, $normalizedPattern.Length - 3).Trim('/')
                    if ([string]::IsNullOrWhiteSpace($prefix)) { $everyPathNeedsThePredicate = $true; break }
                    $null = $deniableFirstSegments.Add($prefix.Split('/')[0])
                }
                else { $everyPathNeedsThePredicate = $true; break }
            }
            $toStrip = @()
            foreach ($staged in $rawStaged) {
                if (-not $everyPathNeedsThePredicate -and -not [string]::IsNullOrWhiteSpace($staged)) {
                    # git's path as it is: a backslash in it is part of a name, never a separator.
                    $firstSegment = (([string]$staged).TrimStart('/')).Split('/')[0]
                    if (-not $deniableFirstSegments.Contains($firstSegment)) { continue }
                }
                if (Test-ContinuousCoReviewDigestPathDenied -Path $staged -Denylist $stripList -LiteralPath $machineryPaths -CaseRoot $resolvedRepoRoot -FromGit) {
                    $toStrip += $staged
                }
            }
            # Feature 207 E211 (reopened by round 11): off Windows Specrew's own lock files stay on disk after release, untracked
            # in a project whose .gitignore predates the ignore lines; one appearing after a review would make the reviewed
            # state look changed. Matched by exact name, one regex a path, not through the strip globs above: a glob that is
            # not a '/**' subtree sends every path through the predicate (PRED-BETA4-018).
            if (Get-Command -Name 'Test-SpecrewLockFilePath' -ErrorAction SilentlyContinue) {
                $toStrip += @($rawStaged | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) -and (Test-SpecrewLockFilePath -Path ([string]$_)) -and $toStrip -cnotcontains [string]$_ })
            }
            Invoke-ContinuousCoReviewGitPathBatch -GitArgs @('rm', '--cached', '--quiet') -Paths $toStrip
        }

        $treeOutput = & git write-tree 2>$null
        if ($LASTEXITCODE -ne 0) {
            return New-ContinuousCoReviewDigestResult -Ok $false -FailureReason 'git-write-tree-failed' -ExcludedPathPatterns $canonicalExclusions
        }
        $treeId = ([string] (@($treeOutput) | Select-Object -First 1)).Trim()
        if ($treeId -notmatch '^[0-9a-f]{40}$') {
            return New-ContinuousCoReviewDigestResult -Ok $false -FailureReason 'git-write-tree-malformed' -ExcludedPathPatterns $canonicalExclusions
        }

        $digestResult = New-ContinuousCoReviewDigestResult -Ok $true -TreeId $treeId -IncludedIgnoredCount $included -MachineryPaths $machineryPaths -ExcludedPathPatterns $canonicalExclusions
        # Feature 207 iteration 003 T024 (FR-104): only a tree built by THIS call carries the mark. An answer from the cache
        # has none, and neither has an engine older than the mark, so a reader takes its absence as "not built here".
        $digestResult | Add-Member -NotePropertyName built_by_this_call -NotePropertyValue $true
        if (-not [string]::IsNullOrWhiteSpace($worktreeKey)) {
            try {
                $cacheDir = Split-Path -Parent $cachePath
                if (-not (Test-Path -LiteralPath $cacheDir -PathType Container)) { New-Item -ItemType Directory -Path $cacheDir -Force | Out-Null }
                $cacheRecord = [ordered]@{
                    schema_version = '1.0'; worktree_key = $worktreeKey; tree_id = $treeId; included_ignored_count = $included
                    machinery_paths = @($machineryPaths); excluded_path_patterns = @($canonicalExclusions)
                    computed_at = [DateTimeOffset]::UtcNow.ToString('o')
                }
                $cacheTemp = $cachePath + '.tmp-' + [guid]::NewGuid().ToString('N')
                [IO.File]::WriteAllText($cacheTemp, ($cacheRecord | ConvertTo-Json -Depth 6 -Compress), [Text.UTF8Encoding]::new($false))
                [IO.File]::Move($cacheTemp, $cachePath, $true)
            }
            catch { $null = $_ }
        }
        return $digestResult
    }
    catch {
        return New-ContinuousCoReviewDigestResult -Ok $false -FailureReason 'digest-exception'
    }
    finally {
        Pop-Location
        if ($hadPreviousIndex) {
            $env:GIT_INDEX_FILE = $previousIndex
        }
        else {
            Remove-Item env:GIT_INDEX_FILE -ErrorAction SilentlyContinue
        }
        Remove-Item -LiteralPath $tempIndex -Force -ErrorAction SilentlyContinue
    }
}
