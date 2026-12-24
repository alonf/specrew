#requires -Version 7.0
# specrew-test-home: not-a-writer - loads the git status reader file, parses fixed -z texts, runs git on temp repositories, and stages the module into a temp folder with the release path's own staging function; runs no Specrew entry point
#
# Feature 207 round 2 (finding-711a4cc7460f83fa and the reviewer session's sweep ruling, option A; rework on T011).
# ONE reader of `git status` for every check that matches or classifies paths lives in its own small file,
# extensions/specrew-speckit/scripts/git-status-entries.ps1, so a script that does not load shared-governance.ps1
# (the hook dispatcher, the review navigator) can load it cheaply. This suite holds:
#   - the pure parser's cases: a rename and a copy with their source records; a space, a tab, a double quote and a
#     literal " -> " in a name; non-ASCII; an empty output; a trailing NUL;
#   - the process run on real repositories, and a failure;
#   - the shipped-file lists: the module FileList (which the release staging and the local-build install both read),
#     a staged copy, the .specify mirror and its managed-file record, which must equal the generator's entry.
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:AssertionCount = 0
$script:Failures = [Collections.Generic.List[string]]::new()
function Assert-True {
    param([bool] $Condition, [string] $Message)
    $script:AssertionCount++
    if (-not $Condition) { $script:Failures.Add($Message); Write-Host "FAIL: $Message" -ForegroundColor Red; return }
    Write-Host "PASS: $Message" -ForegroundColor Green
}
function Format-Entries { param($Entries) return ((@($Entries) | ForEach-Object { '[{0}]{1}<{2}>' -f $_.Status, $_.Path, $_.SourcePath }) -join ' ') }

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$relative = 'extensions/specrew-speckit/scripts/git-status-entries.ps1'
$source = Join-Path $repoRoot $relative
Assert-True (Test-Path -LiteralPath $source -PathType Leaf) "the reader file exists: $relative"
if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
    Write-Host ("git status entries: {0} of {1} assertions failed (the reader file is absent; nothing else can run)" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
. $source
$nul = [string][char]0

Write-Host 'Parser: renames and copies'
$e = @(ConvertFrom-SpecrewGitStatusZ -Text ('R  docs/new name.md' + $nul + 'docs/old name.md' + $nul))
Assert-True ($e.Count -eq 1 -and $e[0].Status -ceq 'R ' -and $e[0].Path -ceq 'docs/new name.md' -and $e[0].SourcePath -ceq 'docs/old name.md') ("a rename is one entry with its source ({0})" -f (Format-Entries $e))
$e = @(ConvertFrom-SpecrewGitStatusZ -Text ('C  copy.md' + $nul + 'orig.md' + $nul + ' M x.md' + $nul))
Assert-True ($e.Count -eq 2 -and $e[0].SourcePath -ceq 'orig.md' -and $e[1].Path -ceq 'x.md' -and $null -eq $e[1].SourcePath) ("a copy is one entry with its source, and the next record is its own entry ({0})" -f (Format-Entries $e))
$e = @(ConvertFrom-SpecrewGitStatusZ -Text ('RM moved.md' + $nul + 'was.md' + $nul + '?? new.md' + $nul))
Assert-True ($e.Count -eq 2 -and $e[0].Status -ceq 'RM' -and $e[0].SourcePath -ceq 'was.md' -and $e[1].Status -ceq '??') ("a rename with a worktree change keeps both letters ({0})" -f (Format-Entries $e))

Write-Host 'Parser: names git would quote'
$names = @('a b.md', ("tab" + [char]9 + "here.md"), 'q"uote.md', 'x -> y.md', ('na' + [char]0x00EF + 've.md'), 'back\slash.md')
$text = (@($names | ForEach-Object { ' M ' + $_ }) -join $nul) + $nul
$e = @(ConvertFrom-SpecrewGitStatusZ -Text $text)
Assert-True ($e.Count -eq $names.Count) ("one entry per record ({0} of {1})" -f $e.Count, $names.Count)
for ($i = 0; $i -lt [Math]::Min($e.Count, $names.Count); $i++) {
    Assert-True ($e[$i].Path -ceq $names[$i] -and $null -eq $e[$i].SourcePath) ("read literally: {0}" -f ($names[$i] -replace "`t", '<TAB>'))
}

Write-Host 'Parser: empty output and a trailing NUL'
Assert-True (@(ConvertFrom-SpecrewGitStatusZ -Text '').Count -eq 0) 'an empty output is no entry'
Assert-True (@(ConvertFrom-SpecrewGitStatusZ -Text $null).Count -eq 0) 'a null output is no entry'
Assert-True (@(ConvertFrom-SpecrewGitStatusZ -Records @()).Count -eq 0) 'no records is no entry'
$withNul = @(ConvertFrom-SpecrewGitStatusZ -Text (' M a.md' + $nul))
$withoutNul = @(ConvertFrom-SpecrewGitStatusZ -Text ' M a.md')
Assert-True ($withNul.Count -eq 1 -and $withoutNul.Count -eq 1 -and $withNul[0].Path -ceq 'a.md' -and $withoutNul[0].Path -ceq 'a.md') 'a trailing NUL adds no entry, and its absence loses none'
$one = @(ConvertFrom-SpecrewGitStatusZ -Records @(' M only.md'))
Assert-True ($one.Count -eq 1 -and $one[0].Path -ceq 'only.md') 'one record given as -Records is one entry (no unrolling into a string)'

$work = Join-Path ([IO.Path]::GetTempPath()) ('f207-gse-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    Write-Host 'The process run on a real repository'
    $repo = Join-Path $work 'repo'
    [IO.Directory]::CreateDirectory((Join-Path $repo 'docs')) | Out-Null
    $null = & git -C $repo init --quiet 2>&1
    $null = & git -C $repo config user.email 'test@example.com'
    $null = & git -C $repo config user.name 'Test'
    $null = & git -C $repo config core.autocrlf false
    $accented = 'docs/na' + [char]0x00EF + 've.md'
    foreach ($name in 'docs/old name.md', $accented) { [IO.File]::WriteAllText((Join-Path $repo $name), "one`n", [Text.UTF8Encoding]::new($false)) }
    $null = & git -C $repo add -A 2>&1
    $null = & git -C $repo commit --quiet -m base 2>&1
    $null = & git -C $repo mv 'docs/old name.md' 'docs/new name.md' 2>&1
    [IO.File]::WriteAllText((Join-Path $repo $accented), "two`n", [Text.UTF8Encoding]::new($false))
    [IO.File]::WriteAllText((Join-Path $repo 'docs/untracked one.md'), "u`n", [Text.UTF8Encoding]::new($false))
    $read = Get-SpecrewGitStatusEntries -ProjectRoot $repo
    $byPath = @{}; foreach ($x in @($read.Entries)) { $byPath[[string]$x.Path] = $x }
    Assert-True ($read.Ok -and $read.ExitCode -eq 0 -and @($read.Entries).Count -eq 3) ("three entries from git ({0})" -f (Format-Entries $read.Entries))
    Assert-True ($byPath.ContainsKey('docs/new name.md') -and [string]$byPath['docs/new name.md'].SourcePath -ceq 'docs/old name.md') 'the staged rename, with its source'
    Assert-True ($byPath.ContainsKey($accented) -and [string]$byPath[$accented].Status -ceq ' M') 'the non-ASCII path, literally, whatever the console encoding'
    Assert-True ($byPath.ContainsKey('docs/untracked one.md') -and [string]$byPath['docs/untracked one.md'].Status -ceq '??') 'an untracked file under its own path, not its folder'
    $scoped = Get-SpecrewGitStatusEntries -ProjectRoot $repo -Pathspec @($accented)
    Assert-True ($scoped.Ok -and @($scoped.Entries).Count -eq 1 -and [string]@($scoped.Entries)[0].Path -ceq $accented) 'a pathspec limits the read'
    $notRepo = Join-Path $work 'not-a-repo'
    [IO.Directory]::CreateDirectory($notRepo) | Out-Null
    $failed = Get-SpecrewGitStatusEntries -ProjectRoot $notRepo
    Assert-True (-not $failed.Ok -and $failed.ExitCode -ne 0 -and @($failed.Entries).Count -eq 0) ("outside a repository: not Ok, git's exit code, no entries (exit {0})" -f $failed.ExitCode)

    Write-Host 'Specrew''s own lock files (207 E211, reopened by round 11)'
    # On Linux and macOS a Specrew lock file is never unlinked on release, so it stays beside the file it locks. A project
    # whose .gitignore predates the ignore lines would show it as untracked to every gate that reads this reader; the
    # reader leaves out exactly Specrew's lock names, and a user's own lock files (yarn.lock, Cargo.lock, a notes.md.lock
    # elsewhere) stay visible.
    $lockRepo = Join-Path $work 'lock-repo'
    foreach ($dir in '.squad', '.specrew/quality', '.specrew/.cache', 'specs/001-x/iterations/001', 'docs') { [IO.Directory]::CreateDirectory((Join-Path $lockRepo $dir)) | Out-Null }
    $null = & git -C $lockRepo init --quiet 2>&1
    $null = & git -C $lockRepo config user.email 'test@example.com'
    $null = & git -C $lockRepo config user.name 'Test'
    $null = & git -C $lockRepo commit --quiet --allow-empty -m base 2>&1
    $specrewLocks = @('.squad/decisions.md.lock', '.squad/config.json.lock', '.specrew/closed-iterations.yml.lock', '.specrew/iteration-config.yml.lock',
        '.specrew/reviewer-regression-log.md.lock', '.specrew/quality/known-traps.md.lock', '.specrew/.cache/last-commands.log.lock',
        '.specrew/.cache/validator-cache.json.lock', 'specs/001-x/iterations/001/state.md.lock')
    $userLocks = @('yarn.lock', 'Cargo.lock', 'docs/notes.md.lock', 'specs/001-x/state.md.lock', '.squad/team.md.lock')
    foreach ($name in @($specrewLocks + $userLocks)) { [IO.File]::WriteAllBytes((Join-Path $lockRepo $name), [byte[]]@()) }
    $lockRead = Get-SpecrewGitStatusEntries -ProjectRoot $lockRepo
    $lockPaths = @($lockRead.Entries | ForEach-Object { [string]$_.Path })
    Assert-True ($lockRead.Ok) 'the read of a repository holding lock files succeeds'
    foreach ($name in $specrewLocks) { Assert-True ($lockPaths -cnotcontains $name) ("Specrew's own lock is left out: {0}" -f $name) }
    foreach ($name in $userLocks) { Assert-True ($lockPaths -ccontains $name) ("a lock file that is not Specrew's stays visible: {0}" -f $name) }
    Assert-True ((Get-Command -Name 'Test-SpecrewLockFilePath' -ErrorAction SilentlyContinue) -and (Test-SpecrewLockFilePath -Path 'nested/project/.squad/decisions.md.lock') -and
        -not (Test-SpecrewLockFilePath -Path '.squad/decisions.md.lock.bak') -and -not (Test-SpecrewLockFilePath -Path 'yarn.lock')) 'the lock-name test matches a nested project''s lock, and nothing longer or unrelated'

    Write-Host 'The shipped-file lists'
    $manifest = Import-PowerShellDataFile -LiteralPath (Join-Path $repoRoot 'Specrew.psd1')
    Assert-True (@($manifest.FileList) -contains $relative) 'the module FileList names the file (the release staging and the local-build install both package from it)'
    . (Join-Path $repoRoot 'scripts/internal/module-packaging.ps1')
    $stage = New-ReleaseStageRoot -RepositoryRoot $repoRoot -ScratchRoot (Join-Path $work 'stage') -ManifestPath (Join-Path $repoRoot 'Specrew.psd1')
    $staged = Join-Path $stage $relative
    Assert-True ((Test-Path -LiteralPath $staged -PathType Leaf) -and (Get-FileHash -LiteralPath $staged).Hash -eq (Get-FileHash -LiteralPath $source).Hash) 'the release staging carries it, byte-identical'
    $mirror = Join-Path $repoRoot '.specify/extensions/specrew-speckit/scripts/git-status-entries.ps1'
    Assert-True ((Test-Path -LiteralPath $mirror -PathType Leaf) -and (Get-FileHash -LiteralPath $mirror).Hash -eq (Get-FileHash -LiteralPath $source).Hash) 'the .specify mirror is byte-identical'
    . (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
    $generated = @(Get-SpecrewDeployedExtensionManifest -ExtensionRoot (Join-Path $repoRoot '.specify/extensions/specrew-speckit') | Where-Object { $_.path -ceq 'scripts/git-status-entries.ps1' })
    $record = Get-Content -LiteralPath (Join-Path $repoRoot '.specify/extensions/specrew-speckit/.specrew-extension-runtime.json') -Raw | ConvertFrom-Json
    $recorded = @($record.managed_files | Where-Object { $_.path -ceq 'scripts/git-status-entries.ps1' })
    Assert-True ($generated.Count -eq 1 -and $recorded.Count -eq 1 -and [string]$recorded[0].sha256 -ceq [string]$generated[0].sha256) 'the managed-file record names it with the hash the generator computes'
    Assert-True ((Get-Command -Name 'Get-SpecrewGitStatusEntries').ScriptBlock.File -eq (Get-Item -LiteralPath $source).FullName) 'shared-governance.ps1 loads the reader from this file, not a copy of its own'
}
finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($script:Failures.Count -gt 0) {
    Write-Host ("git status entries: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
Write-Host ("git status entries: all {0} assertions pass" -f $script:AssertionCount) -ForegroundColor Green
exit 0
