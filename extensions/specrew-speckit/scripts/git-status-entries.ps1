# The ONE reader of `git status` for every check that matches or classifies paths (feature 207 round 2,
# finding-711a4cc7460f83fa, and the reviewer session's sweep ruling, option A). Its own small file so a script that
# does not load shared-governance.ps1 - the hook dispatcher, the review navigator - can load it cheaply;
# shared-governance.ps1 dot-sources it. Functions only: dot-sourcing it sets no mode and runs nothing.
#
#   Get-SpecrewGitStatusEntries   - `git status --porcelain=v1 -z --untracked-files=all` as entries {Status, Path, SourcePath}
#   ConvertFrom-SpecrewGitStatusZ - the pure parse, for a caller that already has the -z text or its records
#   Invoke-SpecrewGitNulRecords   - any git command given -z, run in a dedicated process decoded as UTF-8

function Get-SpecrewGitStatusEntries {
    # ONE reader of `git status` for the checks that match or classify paths (feature 207 round 2,
    # finding-711a4cc7460f83fa, rework on T011). Plain `--porcelain` quotes a path with a space and escapes a non-ASCII
    # one - "docs/my guide.md", "docs/na\303\257ve.md"; core.quotepath=false stops only the escaping - so a check that
    # compared or classified those paths read the quoted form. This reads NUL-separated records (-z), which git never
    # quotes, decodes them as UTF-8 whatever the console encoding (a dedicated process, as checkpoint-diff-provider does),
    # and consumes a rename's or copy's second record - its source path - instead of reading it as another entry.
    # Paths are as git reports them: relative to the repository root, '/'-separated. git's warnings on stderr are not
    # entries. Writes nothing.
    #   Ok        - git ran and exited 0
    #   ExitCode  - git's exit code (-1 when it could not start)
    #   Entries   - Status (the two status letters), Path, SourcePath (a rename's or copy's source, else $null)
    # -ProjectRelative: for the checks that compare a path with names relative to the project root, or classify it by
    # patterns anchored there. Only the project's own folder is read (the pathspec '.', when none is given), and each
    # path is given relative to the project root: git's prefix for this folder (`rev-parse --show-prefix`, read raw) is
    # removed. In a project nested inside its repository git's top-relative 'proj/.specrew/x' matched none of them
    # (review round 6 sweep, string-only sites). A rename's source outside the project keeps git's path. Without the
    # prefix, nothing is read (Ok is $false).
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [AllowEmptyCollection()][string[]]$Pathspec = @(),
        [switch]$ProjectRelative
    )

    $prefix = ''
    if ($ProjectRelative.IsPresent) {
        $prefixRead = Invoke-SpecrewGitValue -ProjectRoot $ProjectRoot -Arguments @('rev-parse', '--show-prefix')
        if (-not $prefixRead.Ok) { return [pscustomobject]@{ Ok = $false; ExitCode = $prefixRead.ExitCode; Entries = @() } }
        $prefix = [string]$prefixRead.Value
        if (@($Pathspec).Count -eq 0) { $Pathspec = @('.') }
    }

    $arguments = @('status', '--porcelain=v1', '-z', '--untracked-files=all')
    if (@($Pathspec).Count -gt 0) { $arguments += @('--') + @($Pathspec | ForEach-Object { [string]$_ }) }
    $run = Invoke-SpecrewGitNulRecords -ProjectRoot $ProjectRoot -Arguments $arguments
    $result = [pscustomobject]@{ Ok = [bool]$run.Ok; ExitCode = $run.ExitCode; Entries = @() }
    if ($run.Ok) {
        $entries = @(ConvertFrom-SpecrewGitStatusZ -Records $run.Records)
        if ($prefix.Length -gt 0) {
            foreach ($entry in $entries) {
                if (([string]$entry.Path).StartsWith($prefix, [StringComparison]::Ordinal)) { $entry.Path = ([string]$entry.Path).Substring($prefix.Length) }
                if ($null -ne $entry.SourcePath -and ([string]$entry.SourcePath).StartsWith($prefix, [StringComparison]::Ordinal)) { $entry.SourcePath = ([string]$entry.SourcePath).Substring($prefix.Length) }
            }
        }
        # Feature 207 E211 (reopened by round 11): off Windows Specrew's own lock files stay on disk after release
        # (Complete-SpecrewFileLockRelease), and a project whose .gitignore predates the ignore lines shows them untracked.
        # They are never the project's change, so no gate that reads this reader counts them.
        $result.Entries = @($entries | Where-Object { -not ([string]$_.Status -ceq '??' -and (Test-SpecrewLockFilePath -Path ([string]$_.Path))) })
    }
    return $result
}

function Test-SpecrewLockFilePath {
    # Feature 207 E211 (reopened by round 11): whether a path git gave is one of the lock files Specrew's own writers keep
    # beside the files they lock ('<file>.lock' from Invoke-WithFileLock, Update-LockedFileContent and the defer writer). Exact
    # names only, at the project root or a nested project's root: a user's yarn.lock, Cargo.lock or notes.md.lock is never
    # one. The managed .gitignore names the same files (file-classification.ps1).
    param([AllowNull()][string]$Path)
    if ([string]::IsNullOrEmpty($Path)) { return $false }
    return [bool]($Path -cmatch '(?:^|/)(?:\.squad/(?:decisions\.md|config\.json)|\.specrew/(?:closed-iterations\.yml|iteration-config\.yml|reviewer-regression-log\.md|quality/known-traps\.md|\.cache/(?:last-commands\.log|validator-cache\.json))|specs/[^/]+/iterations/[^/]+/state\.md)\.lock$')
}

function ConvertFrom-SpecrewGitStatusZ {
    # The PURE parse of `git status --porcelain=v1 -z` output into entries {Status, Path, SourcePath}, for a caller that
    # already has the text (-Text) or its NUL-split records (-Records). A rename's or copy's second record is its
    # SourcePath, consumed with it. No quoting to undo: -z output is never quoted. Writes and runs nothing.
    param(
        [AllowNull()][AllowEmptyString()][string]$Text,
        [AllowNull()][AllowEmptyCollection()][AllowEmptyString()][string[]]$Records
    )

    # @() around the whole if: an if-expression unrolls a one-item array into a bare string
    $items = @(if ($PSBoundParameters.ContainsKey('Records')) { $Records } elseif (-not [string]::IsNullOrEmpty($Text)) { $Text -split "`0" })
    $entries = New-Object System.Collections.Generic.List[object]
    for ($index = 0; $index -lt $items.Count; $index++) {
        $record = [string]$items[$index]
        if ($record.Length -lt 4) { continue }
        $status = $record.Substring(0, 2)
        $sourcePath = $null
        if ($status -cmatch '[RC]') {
            # a rename or copy: the NEXT record is its source path, not an entry of its own
            if ($index + 1 -lt $items.Count) { $index++; $sourcePath = [string]$items[$index] }
        }
        $entries.Add([pscustomobject][ordered]@{ Status = $status; Path = $record.Substring(3); SourcePath = $sourcePath }) | Out-Null
    }
    return @($entries.ToArray())
}

function Invoke-SpecrewGitValue {
    # Runs `git -C <root> <Arguments>` - a command that prints one raw value, such as `rev-parse --show-toplevel`,
    # `--show-prefix` or `--git-path` - in a dedicated process decoded as UTF-8 whatever the console encoding, and
    # returns Ok (exit 0), ExitCode (-1 when git could not start) and Value: stdout with only its final newline removed,
    # never trimmed. Read through PowerShell's native pipe, such a value was decoded by the console's code page (a
    # project under a non-ASCII folder came back misspelled) and the .Trim() each site added cut a folder name's edge
    # space (feature 207 round 5 sweep, D). git's stderr is drained and dropped. Writes nothing.
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string[]]$Arguments
    )

    $result = [pscustomobject]@{ Ok = $false; ExitCode = -1; Value = '' }
    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = 'git'
    foreach ($argument in @('-C', $ProjectRoot) + @($Arguments)) { [void]$psi.ArgumentList.Add([string]$argument) }
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [System.Text.UTF8Encoding]::new($false)
    $psi.StandardErrorEncoding = [System.Text.UTF8Encoding]::new($false)

    $stdout = ''
    $process = $null
    try {
        $process = [System.Diagnostics.Process]::Start($psi)
        $stderrRead = $process.StandardError.ReadToEndAsync()
        $stdout = $process.StandardOutput.ReadToEnd()
        $process.WaitForExit()
        $null = $stderrRead.Result
        $result.ExitCode = $process.ExitCode
    }
    catch { return $result }
    finally { if ($null -ne $process) { $process.Dispose() } }
    if ($result.ExitCode -ne 0) { return $result }

    if ($stdout.EndsWith("`r`n", [StringComparison]::Ordinal)) { $stdout = $stdout.Substring(0, $stdout.Length - 2) }
    elseif ($stdout.EndsWith("`n", [StringComparison]::Ordinal)) { $stdout = $stdout.Substring(0, $stdout.Length - 1) }
    $result.Value = $stdout
    $result.Ok = $true
    return $result
}

function Invoke-SpecrewGitNulRecords {
    # Runs `git -C <root> <Arguments>` - a command given -z - in a dedicated process decoded as UTF-8 whatever the
    # console encoding (as checkpoint-diff-provider does), and returns its stdout split on NUL: Ok, ExitCode (-1 when git
    # could not start), Records (no empty records). git's stderr is drained and dropped. Writes nothing.
    #
    # -InputRecords (feature 207 round 5 sweep, group #16): records written to git's stdin, each NUL-terminated, UTF-8
    # with no byte-order mark - for a command given --stdin -z, such as `git check-ignore --stdin -z`. stdout and stderr
    # are both drained asynchronously before the input is written, so git blocking on a full stdout pipe can never
    # stall the write (the stdin/stdout pipe deadlock). The exit code is returned as it is: Ok is $true only for 0, and
    # what any other code means (check-ignore's 1 is "nothing matched") is the caller's to decide.
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [AllowEmptyCollection()][string[]]$InputRecords
    )

    $hasInput = $PSBoundParameters.ContainsKey('InputRecords')
    $result = [pscustomobject]@{ Ok = $false; ExitCode = -1; Records = @() }
    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = 'git'
    foreach ($argument in @('-C', $ProjectRoot) + @($Arguments)) { [void]$psi.ArgumentList.Add([string]$argument) }
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [System.Text.UTF8Encoding]::new($false)
    $psi.StandardErrorEncoding = [System.Text.UTF8Encoding]::new($false)
    if ($hasInput) {
        $psi.RedirectStandardInput = $true
        $psi.StandardInputEncoding = [System.Text.UTF8Encoding]::new($false)
    }

    $stdout = ''
    $process = $null
    try {
        $process = [System.Diagnostics.Process]::Start($psi)
        # stderr is drained alongside stdout, so a warning-heavy run cannot fill its pipe and stall the read
        $stderrRead = $process.StandardError.ReadToEndAsync()
        if ($hasInput) {
            $stdoutRead = $process.StandardOutput.ReadToEndAsync()
            $payload = -join @(@($InputRecords) | ForEach-Object { [string]$_ + [char]0 })
            # git may stop reading early (a refused argument exits at once); the closed pipe is not this reader's error,
            # the exit code below is what reports it
            try { $process.StandardInput.WriteAsync($payload).Wait() } catch { $null = $_ }
            try { $process.StandardInput.Close() } catch { $null = $_ }
            $stdout = $stdoutRead.Result
        }
        else {
            $stdout = $process.StandardOutput.ReadToEnd()
        }
        $process.WaitForExit()
        $null = $stderrRead.Result
        $result.ExitCode = $process.ExitCode
    }
    catch { return $result }
    finally { if ($null -ne $process) { $process.Dispose() } }
    if ($result.ExitCode -ne 0) { return $result }

    $result.Records = @($stdout -split "`0" | Where-Object { $_.Length -gt 0 })
    $result.Ok = $true
    return $result
}
