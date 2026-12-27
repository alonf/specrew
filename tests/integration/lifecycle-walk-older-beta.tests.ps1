#requires -Version 7.0
# Feature 207 iteration 002 T015 (FR-048): the walk on a stored project of an older release.
#
# tests/fixtures/beta44 is a project as the released 0.40.0-beta44 left it after one whole feature: the
# walk's first layer was run with that release's scripts, and the files it left were stored. This suite lays that
# project down in a temporary folder, puts this repository's scripts over it as an update does, and has the first layer
# (tests/integration/lifecycle-walk-layer1.tests.ps1 -StoredProject) take a SECOND feature through the lifecycle on
# Claude Code's record shape. The older session was a Claude Code session; Codex is not walked here.
#
# What the stored project stands for, and what it does not:
#   - the same machine, the next session: the older session's conversation file is still where the stored records say
#     it is. Nothing here asserts what the product does when that file is gone;
#   - a project that was already updated: the older release's own deployed copies (the deployed extension, the scripts
#     under scripts/internal, the host skill folders) are not stored, and `specrew start` of this tree deploys its own.
#     The update command is not run;
#   - a rebuilt history of two commits (the first commit on main, the last on the feature's branch), so a record that
#     names a commit of the original history names one the laid-down repository does not hold.
#
# The second feature is walked in the same order as a new project's first: its spec is written, the specify sync is
# refused because no design workshop is recorded, and the human types the one line the refusal offers. On a second
# feature that line did nothing before 002 T023 (FR-074): the start context still named the closed feature, and a
# feature whose spec was written was not offered as the owner of the open question.
#
# The four states of an upgraded project, and where each comes from:
#   1. a step record left at the older feature's last approval        - as the release wrote it;
#   2. a closed iteration on a branch that was never merged          - as the release wrote it;
#   3. an installed module older than the project                    - made here, at test time (below);
#   4. an older iteration that was accepted and never closed, with project-wide files changed since
#                                                                    - added by hand to the stored files: a project
#                                                                      this release made cannot hold one. See
#                                                                      tests/fixtures/beta44/README.md.
# States 1 and 2 are asserted by the first layer before its first boundary. This file asserts the stored files, that
# state 4 is in them, state 3, and that the walk passes.
#
# State 4. The older feature's folder holds a second iteration, 002: the first iteration's records as they stood at its
# retrospective, renumbered, with a review record that says accepted and names no review run, as a release that kept no
# review campaign wrote it. It is not in the list of closed iterations. The governance check of the whole project fails
# on it with one message (the review was accepted and the campaign has no result); what is asserted here is only that
# the second feature is not stopped by it.
#
# State 3. A folder with a module named Specrew, version 0.40.0 with the prerelease label beta43, is put first on the
# module path of the walk's processes. Its engine folder (scripts/internal/bootstrap) holds the five files a hook loads,
# and each writes a line beside itself when it is loaded. The walk names this tree through SPECREW_MODULE_PATH, so a
# hook has no reason to look at installed modules; the assertion is that the older module was there to be found and
# that nothing loaded it.
#
# specrew-test-home: not-a-writer - starts tests/integration/lifecycle-walk-layer1.tests.ps1 in its own process, which
# builds a private home for itself (tests/support/lifecycle-walk.ps1); this file runs no entry point of the product.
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

$repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$stored = Join-Path $repoRoot 'tests/fixtures/beta44'
$layerOne = Join-Path $repoRoot 'tests/integration/lifecycle-walk-layer1.tests.ps1'

Write-Host '--- the stored files'
$origin = [IO.File]::ReadAllText((Join-Path $stored 'origin.json')) | ConvertFrom-Json
$branch = ([IO.File]::ReadAllText((Join-Path $stored 'branch.txt'))).Trim()
Assert-True ([string]$origin.release -eq '0.40.0-beta44' -and [string]$origin.host -eq 'claude' -and [string]$origin.last_boundary -eq 'feature-closeout' -and [string]$origin.feature -eq $branch) (
    "the stored project says where it comes from: release $($origin.release), a $($origin.host) session, left at $($origin.last_boundary) of the feature $($origin.feature) on the branch $branch")
$files = @(Get-ChildItem -LiteralPath $stored -Recurse -File -Force)
$bytes = [long](($files | Measure-Object -Property Length -Sum).Sum)
$parts = foreach ($part in 'main', 'head', 'worktree') { '{0} {1}' -f $part, @(Get-ChildItem -LiteralPath (Join-Path $stored $part) -Recurse -File -Force).Count }
Write-Host ("the stored project: {0} files, {1:N0} KB ({2})" -f $files.Count, ($bytes / 1KB), ($parts -join ', '))
# The length of a stored path. This repository's tracked paths may be at most 161 characters: the review round copies
# the tracked files under a folder of the user's profile, and tests/continuous-co-review/unit/
# review-public-campaign-command.Tests.ps1 adds the longest tracked path to a budget of 98 and needs the sum under 260.
# That case runs on Windows only; this one runs wherever this suite does. One folder of the project, a session's
# folder with a 64-character name, is stored under a shorter name and laid down under its own (origin.json).
$pathLimit = 161
$storedPaths = @($files | ForEach-Object { 'tests/fixtures/' + (Split-Path -Leaf $stored) + '/' + [IO.Path]::GetRelativePath($stored, $_.FullName).Replace([string][char]92, '/') })
$longest = $storedPaths | Sort-Object Length -Descending | Select-Object -First 1
Assert-True ($longest.Length -le $pathLimit) "no stored file's path in this repository is longer than $pathLimit characters (the longest: $($longest.Length), $longest)"
$sessionFolder = if ($origin.PSObject.Properties['session_folder']) { [string]$origin.session_folder } else { '' }
$sessionStoredAs = if ($origin.PSObject.Properties['session_folder_stored_as']) { [string]$origin.session_folder_stored_as } else { '' }
$underShortName = @($storedPaths | Where-Object { @($_ -split '/') -ccontains $sessionStoredAs }).Count
$underLongName = @($storedPaths | Where-Object { @($_ -split '/') -ccontains $sessionFolder }).Count
Assert-True ($sessionFolder -match '^[0-9a-f]{64}$' -and $sessionStoredAs -and $underShortName -gt 0 -and $underLongName -eq 0) (
    "the session folder is stored under a shorter name and origin.json names both ($underShortName files under '$sessionStoredAs', $underLongName under the 64-character name)")
$repositories = @(Get-ChildItem -LiteralPath $stored -Recurse -Force | Where-Object { $_.Name -eq '.git' })
Assert-True ($repositories.Count -eq 0) "the stored files hold no repository: the git state is made when the project is laid down ($($repositories.Count) found)"

# Nothing of the machine the project was made on: the folder it stood in is the neutral one origin.json names, its claim
# owner is the made-up owner@machine, and no file holds a profile folder or an address.
$storedWork = [string]$origin.work
$workSpellings = @($storedWork, $storedWork.Replace('\', '\\'), $storedWork.Replace('\', '/'))
$profilePattern = '(?i)[A-Za-z]:[\\/]+Users[\\/]|[\\/]home[\\/][a-z0-9_-]+[\\/]|/Users/[A-Za-z0-9_-]+/|[\\/]AppData[\\/]|[\\/]OneDrive[ \\/-]'
$addressPattern = '[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}'
$drivePattern = '(?<![A-Za-z])[A-Za-z]:(?:\\\\|\\|/)[A-Za-z0-9_.-]+'
$latin = [Text.Encoding]::Latin1
$found = [Collections.Generic.List[string]]::new()
$owners = [Collections.Generic.HashSet[string]]::new()
foreach ($file in $files) {
    $text = $latin.GetString([IO.File]::ReadAllBytes($file.FullName))
    $name = [IO.Path]::GetRelativePath($stored, $file.FullName).Replace('\', '/')
    foreach ($match in [regex]::Matches($text, $profilePattern)) { $found.Add("$name holds a profile folder: $($match.Value)") }
    foreach ($match in [regex]::Matches($text, $addressPattern)) { $found.Add("$name holds an address: $($match.Value)") }
    foreach ($match in [regex]::Matches($text, $drivePattern)) {
        $at = $match.Index
        $isWork = $false
        foreach ($spelling in $workSpellings) {
            $head = $spelling.Substring(0, [Math]::Min($spelling.Length, $text.Length - $at))
            if ($text.Substring($at, $head.Length) -ceq $head) { $isWork = $true; break }
            # The folder the stored one stood in (its parent) is named too, by the session's temporary files. A Windows
            # path, taken apart as text: this suite also runs where a backslash is not a separator.
            $parent = $storedWork.Substring(0, $storedWork.LastIndexOf([char]92))
            foreach ($parentSpelling in @($parent, $parent.Replace('\', '\\'), $parent.Replace('\', '/'))) {
                if ($at + $parentSpelling.Length -le $text.Length -and $text.Substring($at, $parentSpelling.Length) -ceq $parentSpelling) { $isWork = $true }
            }
            if ($isWork) { break }
        }
        if (-not $isWork) { $found.Add("$name holds a folder that is not the stored project's: $($match.Value)") }
    }
    foreach ($match in [regex]::Matches($text, '(?m)\b(?:owner|claimed_by|claim_owner)["'']?\s*[:=]\s*["'']?(?<who>[^\s"'',}]+@[^\s"'',}]+)')) { $null = $owners.Add($match.Groups['who'].Value) }
}
Assert-True ($found.Count -eq 0) ("no stored file holds a profile folder, an address, or a folder other than the neutral one the project stood in ({0} found{1})" -f $found.Count,
    $(if ($found.Count) { ': ' + (@($found | Select-Object -First 5) -join '; ') } else { '' }))
Assert-True ([string]$origin.claim_owner -eq 'owner@machine' -and @($owners | Where-Object { $_ -cne 'owner@machine' }).Count -eq 0 -and $owners.Count -ge 1) (
    "the feature claim in the stored files names the made-up owner@machine and nobody else (named: $(@($owners) -join ', '))")

Write-Host '--- an older iteration that was accepted and never closed'
$olderIteration = Join-Path $stored "head/specs/$branch/iterations/002"
$olderReview = if ([IO.File]::Exists((Join-Path $olderIteration 'review.md'))) { [IO.File]::ReadAllText((Join-Path $olderIteration 'review.md')) } else { '' }
$closedList = [IO.File]::ReadAllText((Join-Path $stored 'head/.specrew/closed-iterations.yml'))
$closedNumbers = @([regex]::Matches($closedList, '(?m)^\s*-?\s*iteration:\s*["'']?(?<number>\d+)') | ForEach-Object { $_.Groups['number'].Value })
Assert-True ($olderReview.Contains('**Overall Verdict**: accepted') -and $olderReview.Contains('<!-- SPECREW-REVIEW-EVIDENCE: -->') -and -not $olderReview.Contains('SPECREW-DERIVED-INDEPENDENT-REVIEW') -and
    $closedNumbers -contains '001' -and $closedNumbers -notcontains '002') (
    "the stored project holds iteration 002 of $branch with a review record that says accepted and names no review run, and the list of closed iterations names 001 only (closed: $($closedNumbers -join ', '))")

Write-Host '--- an installed module older than the project, first on the module path'
$scratch = Join-Path ([IO.Path]::GetTempPath()) ('specrew-older-module-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$exitCode = 1
try {
    $moduleBase = Join-Path $scratch 'Modules/Specrew/0.40.0'
    $engine = Join-Path $moduleBase 'scripts/internal/bootstrap'
    [IO.Directory]::CreateDirectory($engine) | Out-Null
    $utf8 = [Text.UTF8Encoding]::new($false)
    $tripwire = "[IO.File]::AppendAllText((Join-Path `$PSScriptRoot ('loaded-' + [IO.Path]::GetFileNameWithoutExtension(`$PSCommandPath) + '.txt')), ('loaded by process ' + `$PID + [Environment]::NewLine))" + [Environment]::NewLine
    [IO.File]::WriteAllText((Join-Path $moduleBase 'Specrew.psd1'), "@{ ModuleVersion = '0.40.0'; GUID = '$([guid]::NewGuid())'; RootModule = 'Specrew.psm1'; FunctionsToExport = @(); PrivateData = @{ PSData = @{ Prerelease = 'beta43' } } }" + [Environment]::NewLine, $utf8)
    [IO.File]::WriteAllText((Join-Path $moduleBase 'Specrew.psm1'), $tripwire, $utf8)
    foreach ($name in 'HandoverStore', 'ClassificationEngine', 'ProjectMetadataAccessor', 'ConversationCaptureAccessor', 'HumanAuthorityStore') {
        [IO.File]::WriteAllText((Join-Path $engine "$name.ps1"), $tripwire, $utf8)
    }
    $modulePath = (Join-Path $scratch 'Modules') + [IO.Path]::PathSeparator + $env:PSModulePath

    $start = {
        param([string[]]$Arguments)
        $info = [Diagnostics.ProcessStartInfo]::new()
        $info.FileName = 'pwsh'
        foreach ($argument in $Arguments) { $info.ArgumentList.Add($argument) }
        $info.Environment['PSModulePath'] = $modulePath
        $info.WorkingDirectory = $repoRoot
        $info.UseShellExecute = $false; $info.CreateNoWindow = $true
        $info.RedirectStandardOutput = $true; $info.RedirectStandardError = $true
        $process = [Diagnostics.Process]::Start($info)
        $out = $process.StandardOutput.ReadToEndAsync(); $err = $process.StandardError.ReadToEndAsync()
        $process.WaitForExit()
        return [pscustomobject]@{ ExitCode = $process.ExitCode; Out = [string]$out.Result; Err = [string]$err.Result }
    }

    # What a hook with no engine beside it and no tree named would do: list the installed modules named Specrew, and take
    # the one with the highest version that carries the engine folder. The older module must be one it would be offered.
    $listing = & $start @('-NoProfile', '-NonInteractive', '-Command',
        "Get-Module -ListAvailable Specrew | Where-Object { Test-Path -LiteralPath (Join-Path `$_.ModuleBase 'scripts/internal/bootstrap') } | ForEach-Object { '{0}|{1}' -f `$_.Version, `$_.ModuleBase }")
    $listed = @($listing.Out -split "`r?`n" | Where-Object { $_.Trim() })
    $olderListed = @($listed | Where-Object { ($_ -split '\|', 2)[1] -and [IO.Path]::GetFullPath(($_ -split '\|', 2)[1]) -eq [IO.Path]::GetFullPath($moduleBase) })
    Write-Host ("installed modules named Specrew that carry an engine folder, as the walk's processes see them: {0}" -f $listed.Count)
    Assert-True ($listing.ExitCode -eq 0 -and $olderListed.Count -eq 1) "the older module is installed where the walk's processes look: it is listed, with its engine folder, at version 0.40.0 (exit $($listing.ExitCode))"

    Write-Host '--- the first layer on the stored project'
    $walk = & $start @('-NoProfile', '-NonInteractive', '-File', $layerOne, '-HostKind', 'claude', '-StoredProject', $stored)
    foreach ($line in @(($walk.Out + "`n" + $walk.Err) -split "`r?`n" | Where-Object { $_.Trim() })) { Write-Host ($line -replace '\x1b\[[0-9;]*m', '') }
    $reach = [regex]::Match($walk.Out, 'lifecycle walk, layer 1 \S+ all (\d+) assertions pass; reached: (?<reach>[^\r\n]+)')
    Assert-True ($walk.ExitCode -eq 0 -and $reach.Success) ("the first layer passes on the stored project (exit {0}; {1})" -f $walk.ExitCode,
        $(if ($reach.Success) { "$($reach.Groups[1].Value) assertions; reached: $($reach.Groups['reach'].Value.Trim())" } else { 'no summary line' }))

    $loaded = @(Get-ChildItem -LiteralPath $scratch -Recurse -File -Filter 'loaded-*.txt')
    Assert-True ($loaded.Count -eq 0) ("nothing in the walk loaded the older installed module or its engine ({0} of its files were loaded{1})" -f $loaded.Count,
        $(if ($loaded.Count) { ': ' + (@($loaded | ForEach-Object { $_.Name }) -join ', ') } else { '' }))
    $exitCode = if ($script:Failures.Count -gt 0) { 1 } else { 0 }
}
finally {
    if ([IO.Directory]::Exists($scratch)) { [IO.Directory]::Delete($scratch, $true) }
}

if ($script:Failures.Count -gt 0) {
    $script:Failures | Select-Object -First 8 | ForEach-Object { Write-Host ('FAIL: ' + $_.Substring(0, [Math]::Min(400, $_.Length))) -ForegroundColor Red }
    Write-Host ("lifecycle walk on a stored older project: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
Write-Host ("lifecycle walk on a stored older project: all {0} assertions pass" -f $script:AssertionCount) -ForegroundColor Green
exit $exitCode
