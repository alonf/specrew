#requires -Version 7.0
# specrew-test-home: not-a-writer - runs Specrew's own git-reading functions against scratch git repositories in a temp folder; runs no npm, no host CLI and no Specrew entry point that writes the home folder
#
# Feature 207 round 5 sweep (with finding-45e3fe48fba68bc6, rework on T010). Every git read in the shipped files whose
# output is used as paths goes through the shared NUL reader (Invoke-SpecrewGitNulRecords: -z, its own process, UTF-8)
# or the shared single-value reader, and trims no path. Read as lines, git C-quotes a name holding non-ASCII bytes (under
# core.quotePath=true, the default), a tab, a double quote or a backslash, and a .Trim() loses a leading space; each
# case below names what that broke in the product, and runs the REAL function on a scratch repository with
# core.quotePath=true. A tab or a double quote cannot be in a Windows file name; those names are made and checked where
# the platform allows them (the cases also run in WSL before each push).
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

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
. (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')

$work = Join-Path ([IO.Path]::GetTempPath()) ('f207-sweep-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
[IO.Directory]::CreateDirectory($work) | Out-Null

function New-SweepRepo {
    param([string]$Name)
    $repo = Join-Path $work $Name
    [IO.Directory]::CreateDirectory($repo) | Out-Null
    foreach ($a in @(@('init', '--quiet', '-b', 'main'), @('config', 'user.email', 'test@example.com'), @('config', 'user.name', 'Test'), @('config', 'core.autocrlf', 'false'), @('config', 'core.quotePath', 'true'))) { $null = & git -C $repo @a 2>&1 }
    return (Resolve-Path -LiteralPath $repo).Path
}
function Write-SweepFile {
    param([string]$Repo, [string]$Relative, [string]$Content = "# Title`n")
    $p = Join-Path $Repo $Relative
    [IO.Directory]::CreateDirectory((Split-Path -Parent $p)) | Out-Null
    [IO.File]::WriteAllText($p, $Content, [Text.UTF8Encoding]::new($false))
}
function Save-SweepCommit {
    param([string]$Repo, [string]$Message)
    $null = & git -C $Repo add -A 2>&1
    $null = & git -C $Repo commit --quiet -m $Message 2>&1
    return [string](& git -C $Repo rev-parse HEAD)
}
function Show-Name { param([string]$Name) return ($Name -replace "`t", '<TAB>') }
# The text of named functions from a script that is an entry point (dot-sourcing it would run it), read from its AST.
function Get-ScriptFunctionText {
    param([string]$RelativePath, [string[]]$Names)
    $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $repoRoot $RelativePath), [ref]$null, [ref]$null)
    $found = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -in $Names }, $true))
    if ($found.Count -ne $Names.Count) { throw ("expected {0} functions in {1}, found {2}" -f $Names.Count, $RelativePath, $found.Count) }
    return (($found | ForEach-Object { $_.Extent.Text }) -join "`n`n")
}

# Names whose spelling git changes in its line output, or a trim loses. The tab and double-quote names exist only off
# Windows.
$script:Cafe = 'caf' + [char]0x00E9
$script:UnusualSegments = @($script:Cafe, ' lead')
if (-not $IsWindows) { $script:UnusualSegments += @("tab`tname", 'quote"name') }

try {
    # The shared NUL reader takes input records on stdin (feature 207 round 5 sweep, for group #16): `git check-ignore`
    # gives NUL-separated output only with --stdin, and writing paths in while git writes matches back deadlocks the
    # moment a pipe fills unless both are read and written at once (DRIFT-198-I009-001). Names whose spelling a line
    # reader changes go through as they are, and a batch far larger than a pipe buffer completes.
    Write-Host 'Case R: the shared NUL reader passes input records to git on stdin, as they are, without deadlocking'
    $repoR = New-SweepRepo 'gR'
    Write-SweepFile $repoR '.gitignore' "/ign-*`n/ lead-ign`n"
    $ignoredR = @('ign-plain', ' lead-ign') + @($script:UnusualSegments | ForEach-Object { "ign-$_" })
    $runR = $null
    try { $runR = Invoke-SpecrewGitNulRecords -ProjectRoot $repoR -Arguments @('check-ignore', '--stdin', '-z') -InputRecords (@($ignoredR) + @('kept')) } catch { Write-Host ("reader threw: {0}" -f $_.Exception.Message) }
    Assert-True ($null -ne $runR -and [bool]$runR.Ok) ("the reader runs git with input records (ok: {0}; exit: {1})" -f $(if ($null -ne $runR) { $runR.Ok } else { 'none' }), $(if ($null -ne $runR) { $runR.ExitCode } else { 'none' }))
    if ($null -ne $runR) {
        $gotR = @($runR.Records)
        Assert-True ($gotR.Count -eq $ignoredR.Count -and -not ('kept' -cin $gotR)) ("only the ignored names come back (got: {0})" -f (($gotR | ForEach-Object { Show-Name ([string]$_) }) -join ' | '))
        foreach ($name in $ignoredR) {
            Assert-True ($name -cin $gotR) ("'{0}' comes back by its name (got: {1})" -f (Show-Name $name), (($gotR | ForEach-Object { Show-Name ([string]$_) }) -join ' | '))
        }
        # The input is UTF-8 with no byte-order mark: with one, the first record would read as U+FEFF + 'ign-plain', match
        # no pattern, and be missing.
        Assert-True ($gotR.Count -gt 0 -and [string]$gotR[0] -ceq 'ign-plain') ("the first record sent, 'ign-plain', is the first to come back, with no byte-order mark before it (got: {0})" -f $(if ($gotR.Count -gt 0) { [Convert]::ToHexString([Text.Encoding]::UTF8.GetBytes([string]$gotR[0])) } else { 'nothing' }))
    }
    # The reader stays neutral on exit codes: check-ignore exits 1 when nothing is ignored, and the reader returns that
    # code without records or an error; the caller decides what 1 means.
    $runNoneR = $null
    try { $runNoneR = Invoke-SpecrewGitNulRecords -ProjectRoot $repoR -Arguments @('check-ignore', '--stdin', '-z') -InputRecords @('kept', 'also-kept') } catch { Write-Host ("reader threw: {0}" -f $_.Exception.Message) }
    Assert-True ($null -ne $runNoneR -and -not [bool]$runNoneR.Ok -and [int]$runNoneR.ExitCode -eq 1 -and @($runNoneR.Records).Count -eq 0) ("when nothing is ignored the reader returns exit code 1 and no records (ok: {0}; exit: {1})" -f $(if ($null -ne $runNoneR) { $runNoneR.Ok } else { 'none' }), $(if ($null -ne $runNoneR) { $runNoneR.ExitCode } else { 'none' }))
    # A batch far larger than a pipe buffer, in a child process with a hard timeout, so a deadlock fails this case
    # instead of hanging the suite.
    $childR = Join-Path $work 'reader-big-child.ps1'
    [IO.File]::WriteAllText($childR, @'
param([string]$Reader, [string]$RepoRoot)
$ErrorActionPreference = 'Stop'
. $Reader
$names = @(1..6000 | ForEach-Object { 'ign-big/' + ('x' * 150) + $_ })
$run = Invoke-SpecrewGitNulRecords -ProjectRoot $RepoRoot -Arguments @('check-ignore', '--stdin', '-z') -InputRecords $names
'BIG ok={0} exit={1} count={2} last={3}' -f $run.Ok, $run.ExitCode, @($run.Records).Count, ([string]@($run.Records)[-1] -ceq $names[-1])
'@, [Text.UTF8Encoding]::new($false))
    $psiR = [Diagnostics.ProcessStartInfo]::new('pwsh')
    foreach ($a in @('-NoProfile', '-File', $childR, '-Reader', (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/git-status-entries.ps1'), '-RepoRoot', $repoR)) { [void]$psiR.ArgumentList.Add($a) }
    $psiR.RedirectStandardOutput = $true
    $psiR.RedirectStandardError = $true
    $psiR.UseShellExecute = $false
    $procR = [Diagnostics.Process]::Start($psiR)
    $outTaskR = $procR.StandardOutput.ReadToEndAsync()
    $errTaskR = $procR.StandardError.ReadToEndAsync()
    $finishedR = $procR.WaitForExit(120000)
    if (-not $finishedR) { try { $procR.Kill($true) } catch { $null = $_ } }
    $bigOutR = if ($finishedR) { $outTaskR.Result + $errTaskR.Result } else { '' }
    Assert-True ($finishedR -and $bigOutR -match 'BIG ok=True exit=0 count=6000 last=True') ("a batch of 6000 names, about 1 MB each way, completes within 120 s (finished: {0}; output: {1})" -f $finishedR, ($bigOutR -replace '\s+', ' ').Trim())

    # Group #4 (fail-open). Get-ChangedIterations read `git diff --name-only` as lines: a changed iteration under a
    # feature folder git quotes ("specs/207-caf\303\251/iterations/001/plan.md") failed the iteration regex, and the
    # validator was silently not scoped to it, so that iteration was not validated.
    Write-Host 'Case 4: Get-ChangedIterations scopes every changed iteration, whatever its feature folder is called'
    $repo4 = New-SweepRepo 'g4'
    Write-SweepFile $repo4 'README.md'
    $base4 = Save-SweepCommit $repo4 'base'
    $expected4 = @('specs/207-plain/iterations/001') + @($script:UnusualSegments | ForEach-Object { "specs/207-$_/iterations/001" })
    foreach ($it in $expected4) { Write-SweepFile $repo4 "$it/plan.md" }
    $null = Save-SweepCommit $repo4 'iterations'
    $scope4 = Get-ChangedIterations -ProjectRoot $repo4 -BaseBranch $base4
    $got4 = @($scope4.IterationPaths | ForEach-Object { [IO.Path]::GetRelativePath($repo4, [string]$_).Replace('\', '/') })
    Assert-True ([bool]$scope4.UseScopedTargets) ("fixture: the validator is scoped (reason: {0})" -f $scope4.Reason)
    foreach ($it in $expected4) {
        Assert-True ($it -in $got4) ("'{0}' is a scoped iteration (got: {1})" -f (Show-Name $it), (($got4 | ForEach-Object { Show-Name $_ }) -join ' | '))
    }

    # Group #7 (fail-open). Test-PostShipProposalAmendmentGovernance read `git diff --name-only -- proposals/*.md` as
    # trimmed lines: a shipped proposal whose name git quotes looked deleted on disk, its baseline could not be read, it
    # was not treated as post-ship, and a body edit to it escaped the check without a word. Run through the real
    # validator, as tests/unit/validate-governance.post-ship-proposal-amendment.tests.ps1 does, on a minimal workspace.
    Write-Host 'Case 7: the post-ship proposal check warns on a body edit to a shipped proposal, whatever the proposal is called'
    $repo7 = New-SweepRepo 'g7'
    $fixtures7 = Join-Path $repoRoot 'tests/unit/fixtures/168-post-ship-proposal-amendment-discipline'
    Write-SweepFile $repo7 'specs/168-post-ship-fixture/iterations/001/plan.md' ((@(
                '# Iteration Plan: 001', '', '**Schema**: v1', '**Spec**: specs/168-post-ship-fixture/spec.md', '**Status**: planning',
                '**Capacity**: 0.25/20 story_points', '**Started**: 2026-06-06', '', '## Tasks', '',
                '| Task | Requirement | Story | Effort | Owner | Status |', '|---|---|---|---|---|---|', '| T001 | FR-001 | US1 | 0.25 | Implementer | planned |', '',
                '## Effort Model', '', '| Setting | Value | Notes |', '|---|---|---|', '| Effort Unit | story_points | Fixture unit. |',
                '| Planned Effort | 0.25 | Fixture planned effort. |', '| Capacity per Iteration | 20 | Fixture capacity. |', '| Iteration Bounding | scope | Fixture bounding. |',
                '| Time Limit (hours) | n/a | Scope-bounded fixture. |', '| Overcommit Threshold | 1.0 | Fixture threshold. |', '| Defer Strategy | manual | Fixture strategy. |',
                '| Calibration Enabled | true | Fixture calibration setting. |', '', '## Concurrency Rationale', '', 'All fixture work is serial.', '') -join "`n"))
    Write-SweepFile $repo7 'specs/168-post-ship-fixture/spec.md' "# Fixture Spec`n`n## Requirements`n`n- FR-001: Fixture requirement.`n"
    Write-SweepFile $repo7 '.squad/team.md' ((@('# Team', '', '## Specrew Baseline Roles', '', '| Role | Owner |', '|---|---|', '| Spec Steward | Spec Steward |', '| Planner | Planner |', '| Implementer | Implementer |', '| Reviewer | Reviewer |', '| Retro Facilitator | Retro Facilitator |', '') -join "`n"))
    $baseText7 = [IO.File]::ReadAllText((Join-Path $fixtures7 'base-proposal.md')).Replace('__STATUS__', 'shipped')
    $editText7 = [IO.File]::ReadAllText((Join-Path $fixtures7 'unsafe-body-edit.md')).Replace('__STATUS__', 'shipped')
    $proposals7 = [ordered]@{ '901' = 'proposals/901-plain.md' }
    $n7 = 902
    foreach ($segment in $script:UnusualSegments) { $proposals7[[string]$n7] = "proposals/$n7-$segment.md"; $n7++ }
    # Review round 6 sweep, G1: off Windows the check found each proposal through Join-Path and Test-Path, which read a
    # '\' in git's name as a separator, so 'proposals/9xx-back\slash.md' looked deleted and its body edit was not checked.
    if (-not $IsWindows) { $proposals7[[string]$n7] = "proposals/$n7-back\slash.md"; $n7++ }
    # Written with Path.Combine and [IO.File]: Write-SweepFile's Join-Path would make 'back\slash' a folder off Windows.
    $write7 = { param($Rel, $Text) $p = [IO.Path]::Combine($repo7, $Rel); [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($p)) | Out-Null; [IO.File]::WriteAllText($p, $Text, [Text.UTF8Encoding]::new($false)) }
    foreach ($rel in $proposals7.Values) { & $write7 $rel $baseText7 }
    $null = Save-SweepCommit $repo7 'base'
    $null = & git -C $repo7 update-ref refs/remotes/origin/main HEAD 2>&1
    $null = & git -C $repo7 checkout --quiet -B feature/post-ship 2>&1
    foreach ($rel in $proposals7.Values) { & $write7 $rel $editText7 }
    $null = Save-SweepCommit $repo7 'edit'
    $saved7 = @{ Scope = $env:SPECREW_SCOPE_BASE_REF; Github = $env:GITHUB_BASE_REF }
    try {
        $env:SPECREW_SCOPE_BASE_REF = ''; $env:GITHUB_BASE_REF = ''
        $out7 = @(& pwsh -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/validate-governance.ps1') -ProjectPath $repo7 -IterationPath (Join-Path $repo7 'specs/168-post-ship-fixture/iterations/001') -NoCacheRead -NoParallel 2>&1 | ForEach-Object { [string]$_ })
    }
    finally { $env:SPECREW_SCOPE_BASE_REF = $saved7.Scope; $env:GITHUB_BASE_REF = $saved7.Github }
    $warn7 = @($out7 | Where-Object { $_ -match 'WARN \[post-ship-proposal\] normative-body-edit' })
    Assert-True (@($warn7 | Where-Object { $_ -match 'proposals/901-plain\.md' }).Count -ge 1) ("control: the plain proposal's body edit is warned (warnings: {0})" -f ($warn7 -join ' | '))
    foreach ($key in @($proposals7.Keys | Where-Object { $_ -ne '901' })) {
        Assert-True (@($warn7 | Where-Object { $_ -match ('proposals/{0}-' -f $key) }).Count -ge 1) ("'{0}': its body edit is warned (warnings: {1})" -f (Show-Name $proposals7[$key]), (($warn7 | ForEach-Object { Show-Name $_ }) -join ' | '))
        # The proposal is on disk: it is warned as edited, never as deleted (round 6 sweep, G1).
        Assert-True (@($warn7 | Where-Object { $_ -match ('proposals/{0}-' -f $key) -and $_ -match 'was deleted' }).Count -eq 0) ("'{0}': it is not reported as deleted (warnings: {1})" -f (Show-Name $proposals7[$key]), (($warn7 | ForEach-Object { Show-Name $_ }) -join ' | '))
    }

    # Group #8 (fail-open). Get-ReviewerCloseoutDiffArtifacts read `git diff --name-only`, `git ls-files -m` and
    # `git ls-files --others` as trimmed lines: a source file whose name git quotes had the extension `.ps1"`, so it was not
    # source, and an iteration whose only code change it was did not owe the reviewer closeout artifacts; a root file's
    # leading space was trimmed away. The real functions, read from validate-governance.ps1 (an entry point).
    Write-Host 'Case 8: the reviewer closeout diff lists every committed, modified and untracked source file by its real name'
    . ([scriptblock]::Create((Get-ScriptFunctionText 'extensions/specrew-speckit/scripts/validate-governance.ps1' @('Get-ReviewerCloseoutDiffArtifacts', 'Test-IsManifestPath', 'Test-IsReviewerSourcePath'))))
    $repo8 = New-SweepRepo 'g8'
    Write-SweepFile $repo8 'README.md'
    $kinds8 = @{ c = 'committed'; m = 'modified'; u = 'untracked' }
    $names8 = @{}
    foreach ($k in $kinds8.Keys) { $names8[$k] = @('plain-' + $k + '.ps1') + @($script:UnusualSegments | ForEach-Object { "$_-$k.ps1" }) }
    foreach ($rel in $names8['m']) { Write-SweepFile $repo8 $rel "Write-Output 1`n" }
    $base8 = Save-SweepCommit $repo8 'base'
    foreach ($rel in $names8['c']) { Write-SweepFile $repo8 $rel "Write-Output 1`n" }
    $null = Save-SweepCommit $repo8 'committed'
    foreach ($rel in $names8['m']) { Write-SweepFile $repo8 $rel "Write-Output 2`n" }
    foreach ($rel in $names8['u']) { Write-SweepFile $repo8 $rel "Write-Output 1`n" }
    $diff8 = Get-ReviewerCloseoutDiffArtifacts -ProjectRoot $repo8 -BaselineRef $base8
    foreach ($k in @('c', 'm', 'u')) {
        foreach ($rel in $names8[$k]) {
            $entry = @($diff8.Files | Where-Object { [string]$_.Path -ceq $rel })
            Assert-True ($entry.Count -eq 1 -and [bool]$entry[0].IsSource) ("{0} '{1}' is listed by its name, as source (got: {2})" -f $kinds8[$k], (Show-Name $rel), ((@($diff8.Files) | ForEach-Object { Show-Name ([string]$_.Path) }) -join ' | '))
        }
    }

    # Group #9 (fail-open) with E3. Get-ContinuousCoReviewCheckpointDiff read `git diff --name-only` as lines: a changed
    # file whose name git quotes was listed by its quoted spelling, the follow-up `git diff -- <that spelling>` matched
    # nothing, and the co-reviewer never saw that file's diff. Invoke-ContinuousCoReviewGit also appended git's stderr to
    # its Output, so a warning git prints while exiting 0 (the line-ending warning, measured) was read as a changed path.
    Write-Host 'Case 9: the co-review checkpoint diff lists and shows every changed file by its real name, and no warning as a path'
    . (Join-Path $repoRoot 'scripts/internal/continuous-co-review/checkpoint-diff-provider.ps1')
    $repo9 = New-SweepRepo 'g9'
    Write-SweepFile $repo9 'README.md'
    $names9 = [ordered]@{}
    $n9 = 1
    foreach ($segment in @('plain') + $script:UnusualSegments) { $names9["src/$segment-c.ps1"] = "marker-committed-$n9"; $names9["src/$segment-w.ps1"] = "marker-worktree-$n9"; $n9++ }
    # The -w files are tracked from the base and modified in the working tree (git diff lists no untracked file).
    foreach ($rel in @($names9.Keys | Where-Object { $_ -match '-w\.ps1$' })) { Write-SweepFile $repo9 $rel "Write-Output 'base'`n" }
    $base9 = Save-SweepCommit $repo9 'base'
    foreach ($rel in @($names9.Keys | Where-Object { $_ -match '-c\.ps1$' })) { Write-SweepFile $repo9 $rel ("Write-Output '{0}'`n" -f $names9[$rel]) }
    $null = Save-SweepCommit $repo9 'committed'
    foreach ($rel in @($names9.Keys | Where-Object { $_ -match '-w\.ps1$' })) { Write-SweepFile $repo9 $rel ("Write-Output '{0}'`n" -f $names9[$rel]) }
    $set9 = Get-ContinuousCoReviewCheckpointDiff -RepoRoot $repo9 -BaselineRef $base9 -CheckpointId 'cp-sweep-9'
    $paths9 = @($set9.changed_paths | ForEach-Object { [string]$_ })
    foreach ($rel in $names9.Keys) {
        Assert-True ($rel -cin $paths9) ("'{0}' is a changed path by its name (got: {1})" -f (Show-Name $rel), (($paths9 | ForEach-Object { Show-Name $_ }) -join ' | '))
        Assert-True ([string]$set9.diff_inline -match [regex]::Escape($names9[$rel])) ("'{0}': its diff is in what the co-reviewer sees ({1})" -f (Show-Name $rel), $names9[$rel])
    }
    $repo9w = New-SweepRepo 'g9w'
    $null = & git -C $repo9w config core.autocrlf true 2>&1
    Write-SweepFile $repo9w 'src/warned.ps1' "Write-Output 'one'`n"
    $base9w = Save-SweepCommit $repo9w 'base'
    Write-SweepFile $repo9w 'src/warned.ps1' "Write-Output 'two'`n"
    $fixture9w = @(& git -C $repo9w diff --name-only $base9w -- 2>&1 | ForEach-Object { [string]$_ })
    Assert-True (@($fixture9w | Where-Object { $_ -match '^warning:' }).Count -ge 1) ("fixture: git warns on stderr and exits 0 for this diff (got: {0})" -f ($fixture9w -join ' | '))
    $set9w = Get-ContinuousCoReviewCheckpointDiff -RepoRoot $repo9w -BaselineRef $base9w -CheckpointId 'cp-sweep-9w'
    $paths9w = @($set9w.changed_paths | ForEach-Object { [string]$_ })
    Assert-True ($paths9w.Count -eq 1 -and $paths9w[0] -ceq 'src/warned.ps1') ("git's warning is not read as a changed path (got: {0})" -f ($paths9w -join ' | '))
    Assert-True ([string]$set9w.diff_inline -notmatch '(?m)^warning:') 'git''s warning is not part of the diff the co-reviewer sees'

    # Groups #13 and #14 (fail-open). The reviewed-state digest read `git status -z`, `git ls-files -s -z` and
    # `git ls-files -z` through PowerShell's native pipe, which decodes by the console's code page: -z, but a non-ASCII
    # name came back garbled on a console that is not UTF-8 (a CLI run; the hook processes set UTF-8). Then the cache
    # key left out the file's size and mtime, so a further edit reused a stale digest (#13); a 100755 file under
    # core.filemode=false lost its exec bit in the digest tree, and a machinery file was not stripped from it (#14).
    # Run in a child pwsh whose console code page is OEM 437; the tree is read back here through the NUL reader.
    $repo13 = New-SweepRepo 'g13'
    $null = & git -C $repo13 config core.filemode false 2>&1
    $exec13 = 'tools/' + $script:Cafe + '.sh'
    $machinery13 = '.specrew/' + $script:Cafe + '.json'
    $edited13 = 'docs/' + $script:Cafe + '.md'
    Write-SweepFile $repo13 'README.md'; Write-SweepFile $repo13 $exec13 "echo one`n"; Write-SweepFile $repo13 $machinery13 "{}`n"; Write-SweepFile $repo13 '.specrew/plain.json' "{}`n"; Write-SweepFile $repo13 $edited13 "# One`n"
    $null = & git -C $repo13 add -A 2>&1
    $null = & git -C $repo13 update-index --chmod=+x -- $exec13 2>&1
    $null = & git -C $repo13 commit --quiet -m base 2>&1
    $child13 = Join-Path $work 'digest-child.ps1'
    [IO.File]::WriteAllText($child13, @'
param([string]$RepoRoot, [string]$DigestScript, [string]$EditedPath)
$ErrorActionPreference = 'Stop'
try { [Text.Encoding]::RegisterProvider([Text.CodePagesEncodingProvider]::Instance) } catch { $null = $_ }
[Console]::OutputEncoding = [Text.Encoding]::GetEncoding(437)
. $DigestScript
$edited = Join-Path $RepoRoot $EditedPath
[IO.File]::WriteAllText($edited, "# Two`n", [Text.UTF8Encoding]::new($false))
$key1 = Get-ContinuousCoReviewDigestWorktreeKey -RepoRoot $RepoRoot
[IO.File]::WriteAllText($edited, "# Three, longer`n", [Text.UTF8Encoding]::new($false))
$key2 = Get-ContinuousCoReviewDigestWorktreeKey -RepoRoot $RepoRoot
$digest = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $RepoRoot
[pscustomobject]@{ CodePage = [Console]::OutputEncoding.CodePage; Key1 = $key1; Key2 = $key2; Ok = [bool]$digest.ok; TreeId = [string]$digest.tree_id; Reason = [string]$(if ($digest.PSObject.Properties['failure_reason']) { $digest.failure_reason } else { '' }) } | ConvertTo-Json -Compress
'@, [Text.UTF8Encoding]::new($false))
    Write-Host 'Case 13: the digest cache key changes when a non-ASCII file is edited again, on a console that is not UTF-8'
    $childOut13 = @(& pwsh -NoProfile -File $child13 -RepoRoot $repo13 -DigestScript (Join-Path $repoRoot 'scripts/internal/continuous-co-review/reviewed-state-digest.ps1') -EditedPath $edited13 2>&1 | ForEach-Object { [string]$_ })
    $result13 = $null
    try { $result13 = ($childOut13 | Where-Object { $_ -match '^\{' } | Select-Object -Last 1) | ConvertFrom-Json } catch { $result13 = $null }
    Assert-True ($null -ne $result13 -and [int]$result13.CodePage -eq 437) ("fixture: the child's console code page is 437 (got: {0})" -f ($childOut13 -join ' | '))
    if ($null -ne $result13) {
        Assert-True (-not [string]::IsNullOrEmpty([string]$result13.Key1) -and [string]$result13.Key1 -ne [string]$result13.Key2) ("the key after the second edit differs from the key after the first (key1 {0}, key2 {1})" -f $result13.Key1, $result13.Key2)
        Write-Host 'Case 14: the digest tree keeps a non-ASCII file''s exec bit and strips a non-ASCII machinery file, on a console that is not UTF-8'
        Assert-True ([bool]$result13.Ok -and [string]$result13.TreeId -match '^[0-9a-f]{40}$') ("fixture: the digest was computed (ok: {0}; tree: {1}; reason: {2})" -f $result13.Ok, $result13.TreeId, $result13.Reason)
        $tree14 = Invoke-SpecrewGitNulRecords -ProjectRoot $repo13 -Arguments @('ls-tree', '-r', '-z', [string]$result13.TreeId)
        $entries14 = @{}
        foreach ($rec in @($tree14.Records)) { $tab = $rec.IndexOf([char]9); if ($tab -gt 0) { $entries14[$rec.Substring($tab + 1)] = $rec.Substring(0, $tab).Split(' ')[0] } }
        Assert-True ($entries14.ContainsKey($exec13) -and $entries14[$exec13] -eq '100755') ("'{0}' keeps mode 100755 in the digest tree (got: {1})" -f $exec13, $(if ($entries14.ContainsKey($exec13)) { $entries14[$exec13] } else { 'absent' }))
        Assert-True (-not $entries14.ContainsKey($machinery13) -and -not $entries14.ContainsKey('.specrew/plain.json')) ("the machinery files are stripped from the digest tree (tree holds: {0})" -f (@($entries14.Keys | Sort-Object) -join ' | '))
    }

    # Group #1. Get-SpecrewPrContext read `git diff --name-only` as trimmed lines: a changed file whose name git quotes
    # failed every allowed-scope glob of the work-kind validator (a false changed-file-scope failure), and a root file's
    # leading space was trimmed away.
    Write-Host 'Case 1: the forge-neutral PR context lists every changed file by its real name'
    . (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/provider-adapter.ps1')
    $repo1 = New-SweepRepo 'g1'
    Write-SweepFile $repo1 'README.md'
    $base1 = Save-SweepCommit $repo1 'base'
    $names1 = @('docs/plain.md') + @($script:UnusualSegments | ForEach-Object { "docs/$_.md" }) + @($script:UnusualSegments | ForEach-Object { "$_-root.md" })
    foreach ($rel in $names1) { Write-SweepFile $repo1 $rel }
    $null = Save-SweepCommit $repo1 'changed'
    $context1 = Get-SpecrewPrContext -ProjectPath $repo1 -BaseRef $base1 -HeadRef 'HEAD'
    $files1 = @($context1['changed_files'] | ForEach-Object { [string]$_ })
    foreach ($rel in $names1) {
        Assert-True ($rel -cin $files1) ("'{0}' is a changed file by its name (got: {1})" -f (Show-Name $rel), (($files1 | ForEach-Object { Show-Name $_ }) -join ' | '))
    }

    # Group #2 with E1. Get-DiffArtifacts (scaffold-reviewer-artifacts.ps1) read `git diff --numstat` and
    # `git diff --name-status` as trimmed lines: a changed file whose name git quotes was listed by its quoted spelling,
    # so the sensitive-touchpoint scan and the public-API delta skipped it; and a rename came as `src/{old.ps1 =>
    # new.ps1}` in --numstat and `R100<TAB>old<TAB>new` in --name-status, which the status pattern never matched. The
    # real functions, read from the script (an entry point).
    Write-Host 'Case 2: the reviewer artifacts diff lists every changed file by its real name, a rename by its new name'
    . ([scriptblock]::Create((Get-ScriptFunctionText 'extensions/specrew-speckit/scripts/scaffold-reviewer-artifacts.ps1' @('Get-DiffArtifacts', 'Test-IsManifestPath'))))
    $repo2 = New-SweepRepo 'g2'
    Write-SweepFile $repo2 'src/old-name.ps1' "Write-Output 'kept'`nWrite-Output 'same'`nWrite-Output 'lines'`n"
    Write-SweepFile $repo2 'src/plain.ps1' "Write-Output 1`n"
    $base2 = Save-SweepCommit $repo2 'base'
    $added2 = @($script:UnusualSegments | ForEach-Object { "src/$_.ps1" }) + @($script:UnusualSegments | ForEach-Object { "$_-root.ps1" })
    foreach ($rel in $added2) { Write-SweepFile $repo2 $rel "Write-Output 1`nWrite-Output 2`nWrite-Output 3`n" }
    Write-SweepFile $repo2 'src/plain.ps1' "Write-Output 2`n"
    $null = & git -C $repo2 mv 'src/old-name.ps1' 'src/new-name.ps1' 2>&1
    $null = Save-SweepCommit $repo2 'changed'
    $diff2 = Get-DiffArtifacts -ProjectRoot $repo2 -BaselineRef $base2
    $files2 = @($diff2.Files)
    $shown2 = (($files2 | ForEach-Object { '{0}={1}' -f (Show-Name ([string]$_.Path)), $_.Status }) -join ' | ')
    foreach ($rel in $added2) {
        $entry = @($files2 | Where-Object { [string]$_.Path -ceq $rel })
        Assert-True ($entry.Count -eq 1 -and [string]$entry[0].Status -eq 'A' -and [string]$entry[0].Added -eq '3') ("added '{0}' is listed by its name, status A, 3 lines (got: {1})" -f (Show-Name $rel), $shown2)
    }
    $plain2 = @($files2 | Where-Object { [string]$_.Path -ceq 'src/plain.ps1' })
    Assert-True ($plain2.Count -eq 1 -and [string]$plain2[0].Status -eq 'M') ("control: the modified plain file is listed, status M (got: {0})" -f $shown2)
    $renamed2 = @($files2 | Where-Object { [string]$_.Path -ceq 'src/new-name.ps1' })
    Assert-True ($renamed2.Count -eq 1 -and [string]$renamed2[0].Status -eq 'R') ("the rename is listed by its new name, status R (got: {0})" -f $shown2)
    Assert-True (@($files2 | Where-Object { [string]$_.Path -match '=>|^\{|\}$|^"' }).Count -eq 0) ("no entry is git's rename or quoted notation (got: {0})" -f $shown2)

    # Group #3. Get-SpecrewBoundaryStageEvidence read `git ls-tree -r --name-only` of the bound tree as trimmed lines:
    # under a feature folder git quotes, every entry was quoted, so the owed spec, plan or review read as missing from
    # the bound tree and the stage-evidence gate flagged or blocked the boundary.
    Write-Host 'Case 3: the stage-evidence gate finds the owed spec in the bound tree, whatever the feature folder is called'
    $repo3 = New-SweepRepo 'g3'
    $features3 = @('specs/207-plain') + @($script:UnusualSegments | ForEach-Object { "specs/207-$_" })
    foreach ($feature in $features3) { Write-SweepFile $repo3 "$feature/spec.md" "# Spec`n" }
    $null = Save-SweepCommit $repo3 'specs'
    $tree3 = [string](& git -C $repo3 rev-parse 'HEAD^{tree}')
    foreach ($feature in $features3) {
        $evidence3 = Get-SpecrewBoundaryStageEvidence -ProjectRoot $repo3 -Boundary 'specify' -FeaturePath (Join-Path $repo3 $feature) -ArtifactStateId $tree3
        Assert-True ([bool]$evidence3.Satisfied -and [bool]$evidence3.Checked) ("'{0}': the owed spec.md is found in the bound tree (satisfied: {1}; missing: {2})" -f (Show-Name $feature), $evidence3.Satisfied, (@($evidence3.Missing) -join ' | '))
    }

    # Group #5. Test-ReviewCitedFilesInTree read `git ls-tree -r --name-only` of the Tree Under Review as trimmed lines:
    # a cited production file with a non-ASCII name was in the tree but not found in the quoted listing, and because it
    # is on disk it was reported MissingProduction - a false Pillar-5 failure. (The citation pattern takes word
    # characters, dots and dashes, so a tab or a double quote is never cited.)
    Write-Host 'Case 5: a cited production file in the Tree Under Review is found there, whatever it is called'
    $repo5 = New-SweepRepo 'g5'
    $cited5 = @('src/plain.ps1', ('src/' + $script:Cafe + '.ps1'), ('src/na' + [char]0x00EF + 've/tool.ps1'))
    foreach ($rel in $cited5) { Write-SweepFile $repo5 $rel "Write-Output 1`n" }
    $null = Save-SweepCommit $repo5 'cited'
    $tree5 = [string](& git -C $repo5 rev-parse 'HEAD^{tree}')
    $review5 = @('# Review', '', ('**Tree Under Review**: `{0}`' -f $tree5), '') + @($cited5 | ForEach-Object { "- The change touches $_ as planned." })
    $cite5 = Test-ReviewCitedFilesInTree -ReviewLines $review5 -ProjectRoot $repo5
    Assert-True ([bool]$cite5.TreeResolved -and [int]$cite5.CheckedCount -eq $cited5.Count) ("fixture: the tree resolves and every cited file is checked ({0} of {1})" -f $cite5.CheckedCount, $cited5.Count)
    Assert-True (@($cite5.MissingProduction).Count -eq 0 -and @($cite5.UnresolvedCited).Count -eq 0) ("no cited file reads as missing from the tree (missing: {0}; unresolved: {1})" -f (@($cite5.MissingProduction) -join ' | '), (@($cite5.UnresolvedCited) -join ' | '))

    # Group #6. Get-SpecrewReviewedTreeSourceDrift read `git diff --name-only` between two reviewed trees as lines: a
    # records-only change whose name git quotes ("docs/caf\303\251.md") missed the docs/ and .md exemptions, counted as
    # source, and the review or coverage deferral it measured read as stale.
    Write-Host 'Case 6: a records-only change between two reviewed trees is not source drift, whatever the record is called'
    $repo6 = New-SweepRepo 'g6'
    Write-SweepFile $repo6 'src/plain.ps1' "Write-Output 1`n"
    $null = Save-SweepCommit $repo6 'reviewed'
    $treeA6 = [string](& git -C $repo6 rev-parse 'HEAD^{tree}')
    $records6 = @('docs/plain.md') + @($script:UnusualSegments | ForEach-Object { "docs/$_.md" })
    foreach ($rel in $records6) { Write-SweepFile $repo6 $rel }
    $null = Save-SweepCommit $repo6 'records'
    $treeB6 = [string](& git -C $repo6 rev-parse 'HEAD^{tree}')
    $drift6 = Get-SpecrewReviewedTreeSourceDrift -ProjectRoot $repo6 -CitedTreeId $treeA6 -CurrentTreeId $treeB6
    Assert-True ([bool]$drift6.comparable -and @($drift6.source).Count -eq 0) ("a records-only change is no source drift (source: {0})" -f ((@($drift6.source) | ForEach-Object { Show-Name ([string]$_) }) -join ' | '))
    foreach ($rel in $records6) {
        Assert-True ($rel -cin @($drift6.changed)) ("'{0}' is a changed path by its name (got: {1})" -f (Show-Name $rel), ((@($drift6.changed) | ForEach-Object { Show-Name ([string]$_) }) -join ' | '))
    }
    Write-SweepFile $repo6 'src/plain.ps1' "Write-Output 2`n"
    $null = Save-SweepCommit $repo6 'source'
    $treeC6 = [string](& git -C $repo6 rev-parse 'HEAD^{tree}')
    $drift6c = Get-SpecrewReviewedTreeSourceDrift -ProjectRoot $repo6 -CitedTreeId $treeA6 -CurrentTreeId $treeC6
    Assert-True ('src/plain.ps1' -cin @($drift6c.source)) ("control: a source change is source drift (source: {0})" -f (@($drift6c.source) -join ' | '))

    # Groups #10 to #12: the review sign-off gate (review-signoff-evidence-gate.ps1), loaded through the co-review
    # runtime's own loader.
    . (Join-Path $repoRoot 'scripts/internal/continuous-co-review/_load.ps1')
    $feature10 = '207-demo'
    $records10 = @('plain') + @($script:UnusualSegments) | ForEach-Object { "specs/$feature10/quality/$_.md" }

    # Group #12 (fail-open). Get-ReviewCampaignChangedPathsSinceResult read `git diff --name-only` between the reviewed
    # and current trees as trimmed lines, and the records-only classifier trimmed each path again: a change under a
    # top-level folder named " specs" read as the active feature's records, so a review it moved past stayed current.
    # A records file whose name git quotes read as source instead, and staled the review.
    Write-Host 'Case 12: the changed paths since a reviewed tree are listed by their names, and only the feature''s records are records'
    $repo12 = New-SweepRepo 'g12'
    Write-SweepFile $repo12 'src/plain.ps1' "Write-Output 1`n"
    $null = Save-SweepCommit $repo12 'reviewed'
    $treeA12 = [string](& git -C $repo12 rev-parse 'HEAD^{tree}')
    foreach ($rel in $records10) { Write-SweepFile $repo12 $rel }
    $null = Save-SweepCommit $repo12 'records'
    $treeB12 = [string](& git -C $repo12 rev-parse 'HEAD^{tree}')
    $lead12 = " specs/$feature10/review-signoff-listing.json"
    Write-SweepFile $repo12 $lead12 '{}'
    $null = Save-SweepCommit $repo12 'not records'
    $treeC12 = [string](& git -C $repo12 rev-parse 'HEAD^{tree}')
    $changedB12 = @(Get-ReviewCampaignChangedPathsSinceResult -RepoRoot $repo12 -ReviewedDigest $treeA12 -CurrentDigest $treeB12)
    foreach ($rel in $records10) {
        Assert-True ($rel -cin $changedB12) ("'{0}' is a changed path by its name (got: {1})" -f (Show-Name $rel), (($changedB12 | ForEach-Object { Show-Name ([string]$_) }) -join ' | '))
    }
    Assert-True (Test-ReviewCampaignDeltaIsRecordsOnly -ChangedPaths $changedB12 -RepoRoot $repo12 -FeatureId $feature10) ("a change to the feature's records only is records-only (paths: {0})" -f (($changedB12 | ForEach-Object { Show-Name ([string]$_) }) -join ' | '))
    $changedC12 = @(Get-ReviewCampaignChangedPathsSinceResult -RepoRoot $repo12 -ReviewedDigest $treeB12 -CurrentDigest $treeC12)
    Assert-True ($changedC12.Count -eq 1 -and $changedC12[0] -ceq $lead12) ("'{0}' is a changed path by its name (got: {1})" -f $lead12, (($changedC12 | ForEach-Object { "[$_]" }) -join ' | '))
    Assert-True (-not (Test-ReviewCampaignDeltaIsRecordsOnly -ChangedPaths @("specs/$feature10/review.md", ' ') -RepoRoot $repo12 -FeatureId $feature10)) "a change to a file named ' ' (one space, a legal name off Windows) is not skipped as an empty path: the delta is not records-only"
    Assert-True (Test-ReviewCampaignDeltaIsRecordsOnly -ChangedPaths @("specs/$feature10/review-signoff-listing.json") -RepoRoot $repo12 -FeatureId $feature10) "control: the feature's own review-signoff-listing.json is records"

    # Group #12 on a console whose code page is not UTF-8: PowerShell's pipe from `& git` decoded git's UTF-8 by the
    # console code page, so with core.quotepath=false a non-ASCII name still came back misspelled.
    $child12 = Join-Path $work 'gate-child.ps1'
    [IO.File]::WriteAllText($child12, @'
param([string]$RepoRoot, [string]$Runtime, [string]$Reviewed, [string]$Current)
$ErrorActionPreference = 'Stop'
try { [Text.Encoding]::RegisterProvider([Text.CodePagesEncodingProvider]::Instance) } catch { $null = $_ }
[Console]::OutputEncoding = [Text.Encoding]::GetEncoding(437)
$global:OutputEncoding = [Text.Encoding]::GetEncoding(437)
. (Join-Path $Runtime '_load.ps1')
$paths = @(Get-ReviewCampaignChangedPathsSinceResult -RepoRoot $RepoRoot -ReviewedDigest $Reviewed -CurrentDigest $Current)
[ordered]@{ CodePage = [Console]::OutputEncoding.CodePage; Hex = @($paths | ForEach-Object { [Convert]::ToHexString([Text.Encoding]::UTF8.GetBytes([string]$_)) }) } | ConvertTo-Json -Compress
'@, [Text.UTF8Encoding]::new($false))
    $childOut12 = @(& pwsh -NoProfile -File $child12 -RepoRoot $repo12 -Runtime (Join-Path $repoRoot 'scripts/internal/continuous-co-review') -Reviewed $treeA12 -Current $treeB12 2>&1 | ForEach-Object { [string]$_ })
    $result12 = $null
    try { $result12 = ($childOut12 | Where-Object { $_ -match '^\{"CodePage"' } | Select-Object -Last 1) | ConvertFrom-Json } catch { $null = $_ }
    Assert-True ($null -ne $result12 -and [int]$result12.CodePage -eq 437) ("fixture: the child's console code page is 437 (got: {0})" -f ($childOut12 -join ' | '))
    if ($null -ne $result12) {
        $cafe12 = "specs/$feature10/quality/$($script:Cafe).md"
        $got12 = @($result12.Hex | ForEach-Object { [Text.Encoding]::UTF8.GetString([Convert]::FromHexString([string]$_)) })
        Assert-True ($cafe12 -cin $got12) ("on a code page 437 console, '{0}' is a changed path by its name (got: {1})" -f $cafe12, ($got12 -join ' | '))
    }

    # Group #11. Get-SpecrewCarriedSignoffOverrideAuthorization read `git diff --name-only` between the accepted tree
    # and the current one as lines under core.quotePath=true: a records-only move whose record git quotes
    # ("specs/207-demo/quality/caf\303\251.md") read as source, so the human's acceptance did not carry and the gate
    # asked for the same acceptance again.
    Write-Host 'Case 11: a partial sign-off acceptance carries across a records-only change, whatever the record is called'
    $override11 = Join-Path $repo12 '.specrew/review/signoff-gate/override-authorizations'
    [IO.Directory]::CreateDirectory($override11) | Out-Null
    $fact11 = [ordered]@{ fact_type = 'review-signoff-partial-override'; authority_kind = 'human'; campaign_id = 'cmp-207-demo-i001'; target_tree_id = $treeA12; observed_at = '2026-12-08T00:00:00Z' }
    [IO.File]::WriteAllText((Join-Path $override11 'accepted.json'), ($fact11 | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
    $carried11 = Get-SpecrewCarriedSignoffOverrideAuthorization -ProjectRoot $repo12 -CurrentTreeId $treeB12 -CampaignId 'cmp-207-demo-i001' -FeatureId $feature10
    Assert-True ($null -ne $carried11 -and [string]$carried11.target_tree_id -ceq $treeA12) ("the acceptance carries across the records-only change ({0})" -f (($records10 | ForEach-Object { Show-Name $_ }) -join ' | '))
    Write-SweepFile $repo12 'src/plain.ps1' "Write-Output 2`n"
    $null = Save-SweepCommit $repo12 'source'
    $treeD12 = [string](& git -C $repo12 rev-parse 'HEAD^{tree}')
    $notCarried11 = Get-SpecrewCarriedSignoffOverrideAuthorization -ProjectRoot $repo12 -CurrentTreeId $treeD12 -CampaignId 'cmp-207-demo-i001' -FeatureId $feature10
    Assert-True ($null -eq $notCarried11) 'control: the acceptance does not carry across a change to src/plain.ps1'

    # The shared path classifiers in shared-governance.ps1 (Test-SpecrewReviewAuthorshipSourcePath,
    # Get-SpecrewReviewRecordPathMatch, Test-SpecrewLifecycleExecutionRecordPath) trimmed every path they were given. Their
    # git-sourced callers pass the NUL reader's path as it is, so a change under a top-level folder named " specs" was
    # classified as specs/ - the active feature's records to the sign-off gate (fail-open: the review stayed current and a
    # partial acceptance carried across it), and not source to the validator's reviewed-tree drift check (fail-open: the
    # review still covered the tree). Each classifier now takes a path exactly as given; the one caller that parses free
    # text, the run's declared examined_paths, trims where it parses.
    Write-Host 'Case 12b: a change under a top-level folder named '' specs'' is not the feature''s records, nor anything but source'
    Assert-True (-not (Test-ReviewCampaignDeltaIsRecordsOnly -ChangedPaths $changedC12 -RepoRoot $repo12 -FeatureId $feature10)) ("the sign-off gate: a change under the top-level folder ' specs' is not records-only (paths: {0})" -f (($changedC12 | ForEach-Object { "[$_]" }) -join ' | '))
    $override12b = Join-Path $repo12 '.specrew/review/signoff-gate/override-authorizations'
    $fact12b = [ordered]@{ fact_type = 'review-signoff-partial-override'; authority_kind = 'human'; campaign_id = 'cmp-207-demo-i002'; target_tree_id = $treeB12; observed_at = '2026-12-08T00:00:00Z' }
    [IO.File]::WriteAllText((Join-Path $override12b 'accepted-b.json'), ($fact12b | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
    $carried12b = Get-SpecrewCarriedSignoffOverrideAuthorization -ProjectRoot $repo12 -CurrentTreeId $treeC12 -CampaignId 'cmp-207-demo-i002' -FeatureId $feature10
    Assert-True ($null -eq $carried12b) ("the sign-off gate: a partial acceptance does not carry across a change to '{0}'" -f $lead12)
    $drift12b = Get-SpecrewReviewedTreeSourceDrift -ProjectRoot $repo12 -CitedTreeId $treeB12 -CurrentTreeId $treeC12
    Assert-True ([bool]$drift12b.comparable -and $lead12 -cin @($drift12b.source)) ("the validator: '{0}' is source drift (source: {1})" -f $lead12, ((@($drift12b.source) | ForEach-Object { "[$_]" }) -join ' | '))
    $product12b = @(Select-SpecrewProductSourcePaths -ProjectRoot $repo12 -Paths @($lead12))
    Assert-True ($product12b.Count -eq 1 -and $product12b[0] -ceq $lead12) ("the pre-implement source check: '{0}' is product source (got: {1})" -f $lead12, (($product12b | ForEach-Object { "[$_]" }) -join ' | '))

    # Control: a path a reviewer declared in free text (a run's examined_paths) is still trimmed where it is parsed, so
    # "  specs/x/review.md " is a record and "  src/a.ps1 " is source, as before.
    $runs12b = Join-Path $repo12 '.specrew/review/authority/campaigns/cmp-207-demo-i003/runs'
    foreach ($run in @(@{ id = 'run-records'; paths = @('  specs/x/review.md ') }, @{ id = 'run-source'; paths = @('  src/a.ps1 ', ' specs/x/review.md') })) {
        [IO.Directory]::CreateDirectory((Join-Path $runs12b $run.id)) | Out-Null
        $runResult = [ordered]@{ run_id = $run.id; completion = 'complete'; verdict = 'pass'; validation = 'valid'; currentness = 'current'; target_digest = ''; ended_at = '2026-12-08T00:00:00Z'; examined_paths = @($run.paths) }
        [IO.File]::WriteAllText((Join-Path (Join-Path $runs12b $run.id) 'result.json'), ($runResult | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
    }
    $candidates12b = @(Get-SpecrewReviewRunCandidates -ProjectRoot $repo12)
    Assert-True ($candidates12b.Count -eq 1 -and [string]$candidates12b[0].result.run_id -ceq 'run-source' -and [int]$candidates12b[0].source_count -eq 1) ("control: declared examined_paths are trimmed where they are parsed - '  specs/x/review.md ' is a record and '  src/a.ps1 ' is source (candidates: {0})" -f ((@($candidates12b) | ForEach-Object { '{0}:{1}' -f $_.result.run_id, $_.source_count }) -join ' | '))

    # Group #10. Test-ReviewCampaignFinalizationEnvelope read `git diff --name-only` (the reviewed digest against the
    # reviewed commit) and `git diff-tree --name-status` (the finalization commit) as lines: a machinery file whose name
    # git quotes was not recognised as stripped from the digest, and a valid finalization was refused. Its review
    # contract checks are stood in for here; the git reads are real.
    Write-Host 'Case 10: a finalization is valid when the reviewed digest differs from its commit only in machinery, whatever those files are called'
    $repo10 = New-SweepRepo 'g10'
    Write-SweepFile $repo10 'src/plain.ps1' "Write-Output 1`n"
    $null = Save-SweepCommit $repo10 'source'
    $digest10 = [string](& git -C $repo10 rev-parse 'HEAD^{tree}')
    foreach ($seg in @('plain') + @($script:UnusualSegments)) { Write-SweepFile $repo10 ".specrew/$seg.json" '{}' }
    $reviewedCommit10 = Save-SweepCommit $repo10 'machinery'
    Write-SweepFile $repo10 "specs/$feature10/iterations/001/review.md" "# Final review evidence`n"
    $finalization10 = Save-SweepCommit $repo10 'finalization'
    $current10 = [string](& git -C $repo10 rev-parse 'HEAD^{tree}')
    $result10 = [pscustomobject]@{ completion = 'complete'; verdict = 'pass'; runtime_outcome = 'completed'; termination_verified = $true; containment = 'verified'; currentness = 'current'; validation = 'valid'; can_approve_current = $true }
    $factObj10 = [pscustomobject]@{ run_id = 'run-sweep-10'; reviewed_digest = $digest10; finalization_commit = $finalization10 }
    $envelope10 = & {
        function Test-ReviewAuthorityContractObject { param($ContractName, $InputObject, $ExpectedCampaignId, $ExpectedRunId, $ExpectedTargetDigest) [pscustomobject]@{ valid = $true; category = '' } }
        Test-ReviewCampaignFinalizationEnvelope -RepoRoot $repo10 -CampaignId 'cmp-207-demo-i001' -Result $result10 -Fact $factObj10 -CurrentDigest $current10 -FeatureId $feature10 -IterationNumber '001'
    }
    Assert-True ([string]$envelope10.reason -ceq 'valid') ("the finalization is valid (reason: {0}; machinery: {1})" -f $envelope10.reason, ((@('plain') + @($script:UnusualSegments) | ForEach-Object { Show-Name ".specrew/$_.json" }) -join ' | '))
    Assert-True (@($envelope10.changed_paths).Count -eq 1 -and [string]@($envelope10.changed_paths)[0] -ceq "specs/$feature10/iterations/001/review.md") ("the finalization's changed path is its review.md (got: {0})" -f (@($envelope10.changed_paths) -join ' | '))
    Write-SweepFile $repo10 'src/plain.ps1' "Write-Output 2`n"
    $null = & git -C $repo10 add -A 2>&1
    $null = & git -C $repo10 commit --quiet --amend --no-edit 2>&1
    $finalization10b = [string](& git -C $repo10 rev-parse HEAD)
    $factObj10b = [pscustomobject]@{ run_id = 'run-sweep-10'; reviewed_digest = $digest10; finalization_commit = $finalization10b }
    $envelope10b = & {
        function Test-ReviewAuthorityContractObject { param($ContractName, $InputObject, $ExpectedCampaignId, $ExpectedRunId, $ExpectedTargetDigest) [pscustomobject]@{ valid = $true; category = '' } }
        Test-ReviewCampaignFinalizationEnvelope -RepoRoot $repo10 -CampaignId 'cmp-207-demo-i001' -Result $result10 -Fact $factObj10b -CurrentDigest ([string](& git -C $repo10 rev-parse 'HEAD^{tree}')) -FeatureId $feature10 -IterationNumber '001'
    }
    Assert-True ([string]$envelope10b.reason -like 'finalization-path-denied:*') ("control: a finalization commit that also changes source is refused (reason: {0})" -f $envelope10b.reason)

    # Group #15. Get-ContinuousCoReviewTrackerOnlyDelta (tracker-honesty-check.ps1) read `git diff --name-only` between
    # two reviewed trees as lines: under a feature folder git quotes, a change to the iteration's state.md failed the
    # tracker pattern, so a tracker-only delta read as non-tracker and the review it followed went stale.
    Write-Host 'Case 15: a change to an iteration''s trackers only is tracker-only, whatever its feature folder is called'
    $repo15 = New-SweepRepo 'g15'
    $features15 = @('207-plain') + @($script:UnusualSegments | ForEach-Object { "207-$_" })
    foreach ($feature in $features15) {
        Write-SweepFile $repo15 "specs/$feature/iterations/001/review.md" "# Review`n"
        Write-SweepFile $repo15 "specs/$feature/iterations/001/state.md" "# State`n"
    }
    $null = Save-SweepCommit $repo15 'reviewed'
    $treeA15 = [string](& git -C $repo15 rev-parse 'HEAD^{tree}')
    foreach ($feature in $features15) {
        $state15 = "specs/$feature/iterations/001/state.md"
        Write-SweepFile $repo15 $state15 "# State`n`nUpdated.`n"
        $null = Save-SweepCommit $repo15 "tracker $feature"
        $treeB15 = [string](& git -C $repo15 rev-parse 'HEAD^{tree}')
        $delta15 = Get-ContinuousCoReviewTrackerOnlyDelta -RepoRoot $repo15 -FromTreeId $treeA15 -ToTreeId $treeB15
        Assert-True ([bool]$delta15.Ok -and [bool]$delta15.TrackerOnly -and @($delta15.Paths).Count -eq 1 -and [string]@($delta15.Paths)[0] -ceq $state15) ("'{0}' alone is a tracker-only delta, listed by its name (reason: {1}; paths: {2})" -f (Show-Name $state15), $delta15.Reason, ((@($delta15.Paths) | ForEach-Object { Show-Name ([string]$_) }) -join ' | '))
        $treeA15 = $treeB15
    }
    Write-SweepFile $repo15 'src/plain.ps1' "Write-Output 1`n"
    $null = Save-SweepCommit $repo15 'source'
    $delta15c = Get-ContinuousCoReviewTrackerOnlyDelta -RepoRoot $repo15 -FromTreeId $treeA15 -ToTreeId ([string](& git -C $repo15 rev-parse 'HEAD^{tree}'))
    Assert-True ([bool]$delta15c.Ok -and -not [bool]$delta15c.TrackerOnly) ("control: a source change is not tracker-only (reason: {0})" -f $delta15c.Reason)
    # Inventory group B, tracker-honesty-check.ps1: the tracker-only bypass rewrote each path git gave '\' -> '/' before
    # matching the tracker pattern, and again before reading it, so off Windows a changed root file named
    # 'specs\207-demo\iterations\001\state.md' passed as a tracker and the honesty check read the real tracker instead
    # (fail-open: a changed file that is not a tracker let the review stay current).
    Write-Host 'Case 15b: a root file whose name merely looks like a tracker is never a tracker'
    $honest15b = Test-ContinuousCoReviewTrackerReconcileHonest -RepoRoot $repo15 -FromTreeId $treeA15 -ToTreeId $treeA15 -TrackerPaths @('specs\207-demo\iterations\001\state.md')
    Assert-True (-not [bool]$honest15b.Honest -and [string]$honest15b.Reason -match '^non-tracker path') ("the reconcile check calls 'specs\207-demo\iterations\001\state.md' a non-tracker path (reason: {0})" -f $honest15b.Reason)
    if (-not $IsWindows) {
        $repo15b = New-SweepRepo 'g15b'
        Write-SweepFile $repo15b 'specs/207-demo/iterations/001/review.md' "# Review`n"
        Write-SweepFile $repo15b 'specs/207-demo/iterations/001/state.md' "# State`n"
        [IO.File]::WriteAllText($repo15b + '/specs\207-demo\iterations\001\state.md', "# A root file`n")
        $null = Save-SweepCommit $repo15b 'reviewed'
        $treeA15b = [string](& git -C $repo15b rev-parse 'HEAD^{tree}')
        [IO.File]::WriteAllText($repo15b + '/specs\207-demo\iterations\001\state.md', "# A root file, changed`n")
        $null = Save-SweepCommit $repo15b 'root file changed'
        $delta15b = Get-ContinuousCoReviewTrackerOnlyDelta -RepoRoot $repo15b -FromTreeId $treeA15b -ToTreeId ([string](& git -C $repo15b rev-parse 'HEAD^{tree}'))
        Assert-True ([bool]$delta15b.Ok -and -not [bool]$delta15b.TrackerOnly) ("a change to the root file 'specs\207-demo\iterations\001\state.md' is not tracker-only (reason: {0})" -f $delta15b.Reason)
    }

    # Group #16. The machinery list's git-ignore pass (Remove-ContinuousCoReviewGitIgnoredPath in
    # Get-ContinuousCoReviewMachineryPaths) read `git check-ignore` as trimmed lines: an ignored marker folder whose
    # name git quotes, or whose leading space the trim lost, never matched its own input, so it stayed on the machinery
    # list - an ignored scratch copy enumerated as deployed machinery.
    Write-Host 'Case 16: an ignored folder holding a deployment marker is dropped from the machinery list, whatever it is called'
    . (Join-Path $repoRoot 'scripts/internal/continuous-co-review/worktree-reviewer.ps1')
    $repo16 = New-SweepRepo 'g16'
    Write-SweepFile $repo16 '.gitignore' "/ign-*`n/ lead-ign`n"
    Write-SweepFile $repo16 'kept-marked/.specrew-managed' "managed`n"
    $ignored16 = @('ign-plain', ' lead-ign') + @($script:UnusualSegments | ForEach-Object { "ign-$_" })
    foreach ($dir in $ignored16) { Write-SweepFile $repo16 "$dir/.specrew-managed" "managed`n" }
    $null = Save-SweepCommit $repo16 'markers'
    $machinery16 = @(Get-ContinuousCoReviewMachineryPaths -RepoRoot $repo16)
    Assert-True ('kept-marked' -cin $machinery16) ("control: a marked folder that is not ignored is machinery (list: {0})" -f (($machinery16 | ForEach-Object { Show-Name ([string]$_) }) -join ' | '))
    foreach ($dir in $ignored16) {
        Assert-True (-not ($dir -cin $machinery16)) ("'{0}' is ignored, so it is not on the machinery list (list: {1})" -f (Show-Name $dir), (($machinery16 | ForEach-Object { Show-Name ([string]$_) }) -join ' | '))
    }
    # Control: when no marked folder is ignored, git check-ignore exits 1, which means "nothing ignored", not a failure -
    # every marked folder stays on the list and nothing throws.
    $repo16n = New-SweepRepo 'g16n'
    $marked16n = @('kept-a', 'kept-b')
    foreach ($dir in $marked16n) { Write-SweepFile $repo16n "$dir/.specrew-managed" "managed`n" }
    $null = Save-SweepCommit $repo16n 'markers'
    $machinery16n = $null
    try { $machinery16n = @(Get-ContinuousCoReviewMachineryPaths -RepoRoot $repo16n) } catch { Write-Host ("machinery list threw: {0}" -f $_.Exception.Message) }
    Assert-True ($null -ne $machinery16n -and @($marked16n | Where-Object { $_ -cin $machinery16n }).Count -eq $marked16n.Count) ("control: with nothing ignored, every marked folder stays on the machinery list (list: {0})" -f $(if ($null -ne $machinery16n) { $machinery16n -join ' | ' } else { 'threw' }))

    # Group #18. Remove-TrackedPerSessionFiles (file-classification.ps1, run by specrew init) read `git ls-files` as
    # lines: a tracked per-session file whose name git quotes failed the per-session prefix and stayed tracked.
    Write-Host 'Case 18: init untracks every tracked per-session file, whatever it is called, and keeps its working copy'
    . (Join-Path $repoRoot 'scripts/internal/file-classification.ps1')
    $repo18 = New-SweepRepo 'g18'
    $session18 = @('.squad/sessions/plain.md') + @($script:UnusualSegments | ForEach-Object { ".squad/sessions/$_.md" })
    foreach ($rel in $session18) { Write-SweepFile $repo18 $rel }
    Write-SweepFile $repo18 'docs/keep.md'
    $null = Save-SweepCommit $repo18 'tracked per-session files'
    $removed18 = @(Remove-TrackedPerSessionFiles -ProjectRoot $repo18 | ForEach-Object { [string]$_ })
    $tracked18 = @((Invoke-SpecrewGitNulRecords -ProjectRoot $repo18 -Arguments @('ls-files', '-z')).Records)
    foreach ($rel in $session18) {
        Assert-True ($rel -cin $removed18 -and -not ($rel -cin $tracked18)) ("'{0}' is untracked and reported by its name (removed: {1}; still tracked: {2})" -f (Show-Name $rel), (($removed18 | ForEach-Object { Show-Name $_ }) -join ' | '), (($tracked18 | ForEach-Object { Show-Name ([string]$_) }) -join ' | '))
        Assert-True (Test-Path -LiteralPath (Join-Path $repo18 $rel) -PathType Leaf) ("'{0}': its working copy is kept" -f (Show-Name $rel))
    }
    Assert-True ('docs/keep.md' -cin $tracked18 -and -not ('docs/keep.md' -cin $removed18)) 'control: a file that is not per-session stays tracked'
    # Inventory group B, file-classification.ps1: Test-PathMatchesPerSession rewrote the path git gave '\' -> '/' before
    # matching, so off Windows a tracked root file '.squad\sessions\notes.md' - a user's file, not under .squad/sessions/ -
    # read as per-session and init removed it from the index.
    if (-not $IsWindows) {
        Write-Host 'Case 18b: init never untracks a root file whose name merely looks like a per-session path'
        $repo18b = New-SweepRepo 'g18b'
        [IO.File]::WriteAllText($repo18b + '/.squad\sessions\notes.md', "# A user's notes`n")
        Write-SweepFile $repo18b '.squad/sessions/real.md'
        $null = Save-SweepCommit $repo18b 'tracked'
        $removed18b = @(Remove-TrackedPerSessionFiles -ProjectRoot $repo18b | ForEach-Object { [string]$_ })
        $tracked18b = @((Invoke-SpecrewGitNulRecords -ProjectRoot $repo18b -Arguments @('ls-files', '-z')).Records)
        Assert-True ('.squad\sessions\notes.md' -cin $tracked18b -and -not ('.squad\sessions\notes.md' -cin $removed18b)) ("the root file '.squad\sessions\notes.md' stays tracked (removed: {0}; tracked: {1})" -f ($removed18b -join ' | '), ($tracked18b -join ' | '))
        Assert-True ('.squad/sessions/real.md' -cin $removed18b) "control: '.squad/sessions/real.md' is per-session and untracked"
    }

    # E2. Test-IsManifestPath (validate-governance.ps1) matched a manifest's name only at the root or after a backslash,
    # and git gives every path with '/': a nested manifest (src/app/package.json) was not a manifest, so the reviewer
    # closeout did not see that a dependency manifest had changed. Its own child scope, so another script's copy of the
    # same function cannot answer for it.
    Write-Host 'Case E2a: the reviewer closeout sees a nested dependency manifest as a manifest (validate-governance)'
    $repoE2 = New-SweepRepo 'gE2'
    Write-SweepFile $repoE2 'README.md'
    $baseE2 = Save-SweepCommit $repoE2 'base'
    $manifestsE2 = @('package.json', 'src/app/package.json', 'web/Web.csproj', 'svc/go.mod', ('src/' + $script:Cafe + '/pyproject.toml'))
    foreach ($rel in $manifestsE2) { Write-SweepFile $repoE2 $rel "{}`n" }
    Write-SweepFile $repoE2 'src/app/index.js' "module.exports = 1`n"
    $null = Save-SweepCommit $repoE2 'manifests'
    $diffE2a = & {
        . ([scriptblock]::Create((Get-ScriptFunctionText 'extensions/specrew-speckit/scripts/validate-governance.ps1' @('Get-ReviewerCloseoutDiffArtifacts', 'Test-IsManifestPath', 'Test-IsReviewerSourcePath'))))
        Get-ReviewerCloseoutDiffArtifacts -ProjectRoot $repoE2 -BaselineRef $baseE2
    }
    $filesE2a = @($diffE2a.Files)
    foreach ($rel in $manifestsE2) {
        $entry = @($filesE2a | Where-Object { [string]$_.Path -ceq $rel })
        $label = if ($rel -ceq 'package.json') { "control: the root-level '{0}' is a manifest" } else { "the nested '{0}' is a manifest" }
        Assert-True ($entry.Count -eq 1 -and [bool]$entry[0].IsManifest) (($label -f $rel) + (" (files: {0})" -f (($filesE2a | ForEach-Object { '{0}={1}' -f $_.Path, $_.IsManifest }) -join ' | ')))
    }
    $plainE2a = @($filesE2a | Where-Object { [string]$_.Path -ceq 'src/app/index.js' })
    Assert-True ($plainE2a.Count -eq 1 -and -not [bool]$plainE2a[0].IsManifest) 'control: src/app/index.js is not a manifest'

    # E2, the second copy: scaffold-reviewer-artifacts.ps1 holds its own Test-IsManifestPath with the same pattern, so
    # the reviewer artifacts it writes (the dependency report among them) missed a nested manifest the same way.
    Write-Host 'Case E2b: the reviewer artifacts see a nested dependency manifest as a manifest (scaffold-reviewer-artifacts)'
    $diffE2b = & {
        . ([scriptblock]::Create((Get-ScriptFunctionText 'extensions/specrew-speckit/scripts/scaffold-reviewer-artifacts.ps1' @('Get-DiffArtifacts', 'Test-IsManifestPath'))))
        Get-DiffArtifacts -ProjectRoot $repoE2 -BaselineRef $baseE2
    }
    $filesE2b = @($diffE2b.Files)
    foreach ($rel in $manifestsE2) {
        $entry = @($filesE2b | Where-Object { [string]$_.Path -ceq $rel })
        $label = if ($rel -ceq 'package.json') { "control: the root-level '{0}' is a manifest" } else { "the nested '{0}' is a manifest" }
        Assert-True ($entry.Count -eq 1 -and [bool]$entry[0].IsManifest) (($label -f $rel) + (" (files: {0})" -f (($filesE2b | ForEach-Object { '{0}={1}' -f $_.Path, $_.IsManifest }) -join ' | ')))
    }
    $plainE2b = @($filesE2b | Where-Object { [string]$_.Path -ceq 'src/app/index.js' })
    Assert-True ($plainE2b.Count -eq 1 -and -not [bool]$plainE2b[0].IsManifest) 'control: src/app/index.js is not a manifest'

    # Group #20 with E3. Test-SessionLoadedFilesChanged (specrew-start.ps1) read `git diff --name-only ... 2>&1` as lines:
    # a session-loaded file under a folder git quotes (".squad/agents/caf\303\251/charter.md") missed its start-written
    # record and recommended a restart for nothing, and a warning git printed on stderr was listed as a changed file.
    Write-Host 'Case 20: the session-loaded files changed since start are listed by their names, and a git warning is never one of them'
    . ([scriptblock]::Create((Get-ScriptFunctionText 'scripts/specrew-start.ps1' @('Test-SessionLoadedFilesChanged', 'Get-SessionLoadedPaths'))))
    $repo20 = New-SweepRepo 'g20'
    Write-SweepFile $repo20 'README.md'
    $base20 = Save-SweepCommit $repo20 'base'
    $charters20 = @('.squad/agents/plain/charter.md') + @($script:UnusualSegments | ForEach-Object { ".squad/agents/$_/charter.md" })
    foreach ($rel in $charters20) { Write-SweepFile $repo20 $rel }
    $null = Save-SweepCommit $repo20 'charters'
    $changed20 = @(Test-SessionLoadedFilesChanged -ResolvedProjectPath $repo20 -BaselineCommitHash $base20 | ForEach-Object { [string]$_ })
    foreach ($rel in $charters20) {
        Assert-True ($rel -cin $changed20) ("'{0}' is a changed session-loaded file by its name (got: {1})" -f (Show-Name $rel), (($changed20 | ForEach-Object { Show-Name $_ }) -join ' | '))
    }
    Assert-True ($changed20.Count -eq $charters20.Count) ("only the changed charters are listed (got: {0})" -f (($changed20 | ForEach-Object { Show-Name $_ }) -join ' | '))
    # E3: a branch named after the baseline's full hash makes git warn on stderr that the name is ambiguous, and exit 0.
    $null = & git -C $repo20 branch $base20 2>&1
    $fixture20 = @(& git -C $repo20 diff --name-only $base20 HEAD -- '.squad/agents/*/charter.md' 2>&1 | ForEach-Object { [string]$_ })
    Assert-True ($LASTEXITCODE -eq 0 -and @($fixture20 | Where-Object { $_ -match '^warning:' }).Count -ge 1) ("fixture: git warns on stderr and exits 0 for this diff (got: {0})" -f ($fixture20 -join ' | '))
    $warned20 = @(Test-SessionLoadedFilesChanged -ResolvedProjectPath $repo20 -BaselineCommitHash $base20 | ForEach-Object { [string]$_ })
    Assert-True ($warned20.Count -eq $charters20.Count -and @($warned20 | Where-Object { -not ($_ -cin $charters20) }).Count -eq 0) ("no line of git's warning is listed as a changed file: the list is the changed charters only (got: {0})" -f (($warned20 | ForEach-Object { Show-Name $_ }) -join ' | '))

    # Group #19. Get-WorktreeRecords (worktree-awareness.ps1, behind `specrew where --worktrees`) read `git worktree list
    # --porcelain` through PowerShell's native pipe as trimmed lines: on a console whose code page is not UTF-8 a
    # non-ASCII worktree path came back misspelled, and a trailing space in a folder name (legal off Windows) was
    # trimmed away - either way the worktree read as missing, "(path not found; run git worktree prune)".
    #
    # The linked worktrees live inside this case's own scratch repository under the test's temp root, which the
    # finally block deletes by its exact path. No `git worktree remove`, `prune` or `clean` is run anywhere, and the
    # real repository's worktree list is checked byte-identical before and after (the reviewer session's ruling).
    Write-Host 'Case 19: every linked worktree is found by its path, whatever its folder is called'
    function Get-RealWorktreeListHash {
        $psi = [Diagnostics.ProcessStartInfo]::new('git')
        foreach ($a in @('-C', $repoRoot, 'worktree', 'list', '--porcelain', '-z')) { [void]$psi.ArgumentList.Add($a) }
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.UseShellExecute = $false
        $p = [Diagnostics.Process]::Start($psi)
        $ms = [IO.MemoryStream]::new()
        $errTask = $p.StandardError.ReadToEndAsync()
        $p.StandardOutput.BaseStream.CopyTo($ms)
        $p.WaitForExit()
        $null = $errTask.Result
        return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($ms.ToArray()))
    }
    $realBefore19 = Get-RealWorktreeListHash
    . (Join-Path $repoRoot 'scripts/internal/worktree-awareness.ps1')
    $repo19 = New-SweepRepo 'g19'
    Write-SweepFile $repo19 'README.md'
    $null = Save-SweepCommit $repo19 'base'
    $names19 = @('wt-plain', ('wt-' + $script:Cafe), ' lead-wt')
    if (-not $IsWindows) { $names19 += @("wt-tab`tname", 'wt-quote"name', 'wt-trail ') }
    $root19 = Join-Path $work 'wt19'
    [IO.Directory]::CreateDirectory($root19) | Out-Null
    $paths19 = @()
    foreach ($name in $names19) {
        $wt = Join-Path $root19 $name
        $null = & git -C $repo19 worktree add --detach --quiet $wt HEAD 2>&1
        $paths19 += [IO.Path]::GetFullPath($wt)
    }
    Assert-True (@($paths19 | Where-Object { Test-Path -LiteralPath $_ -PathType Container }).Count -eq $paths19.Count) ("fixture: every linked worktree folder exists ({0})" -f (($paths19 | ForEach-Object { Show-Name $_ }) -join ' | '))
    $states19 = @(Get-WorktreeState -ProjectRoot $repo19)
    foreach ($path in $paths19) {
        $state = @($states19 | Where-Object { [string]$_.path -ceq $path })
        Assert-True ($state.Count -eq 1 -and [bool]$state[0].exists -and [string]$state[0].note -notmatch 'path not found') ("'{0}' is found by its path, with no '(path not found...)' note (listed: {1})" -f (Show-Name $path), ((@($states19) | ForEach-Object { '{0} [{1}]' -f (Show-Name ([string]$_.path)), $_.note }) -join ' | '))
    }
    # On a code page 437 console.
    $child19 = Join-Path $work 'worktree-child.ps1'
    [IO.File]::WriteAllText($child19, @'
param([string]$Helper, [string]$RepoRoot)
$ErrorActionPreference = 'Stop'
try { [Text.Encoding]::RegisterProvider([Text.CodePagesEncodingProvider]::Instance) } catch { $null = $_ }
[Console]::OutputEncoding = [Text.Encoding]::GetEncoding(437)
$global:OutputEncoding = [Text.Encoding]::GetEncoding(437)
. $Helper
$states = @(Get-WorktreeState -ProjectRoot $RepoRoot)
[ordered]@{ CodePage = [Console]::OutputEncoding.CodePage; States = @($states | ForEach-Object { [ordered]@{ Hex = [Convert]::ToHexString([Text.Encoding]::UTF8.GetBytes([string]$_.path)); Exists = [bool]$_.exists; Note = [string]$_.note } }) } | ConvertTo-Json -Compress -Depth 5
'@, [Text.UTF8Encoding]::new($false))
    $childOut19 = @(& pwsh -NoProfile -File $child19 -Helper (Join-Path $repoRoot 'scripts/internal/worktree-awareness.ps1') -RepoRoot $repo19 2>&1 | ForEach-Object { [string]$_ })
    $result19 = $null
    try { $result19 = ($childOut19 | Where-Object { $_ -match '^\{"CodePage"' } | Select-Object -Last 1) | ConvertFrom-Json } catch { $null = $_ }
    Assert-True ($null -ne $result19 -and [int]$result19.CodePage -eq 437) ("fixture: the child's console code page is 437 (got: {0})" -f ($childOut19 -join ' | '))
    if ($null -ne $result19) {
        $childStates19 = @($result19.States | ForEach-Object { [pscustomobject]@{ path = [Text.Encoding]::UTF8.GetString([Convert]::FromHexString([string]$_.Hex)); exists = [bool]$_.Exists; note = [string]$_.Note } })
        foreach ($path in $paths19) {
            $state = @($childStates19 | Where-Object { $_.path -ceq $path })
            Assert-True ($state.Count -eq 1 -and $state[0].exists -and $state[0].note -notmatch 'path not found') ("on a code page 437 console, '{0}' is found by its path (listed: {1})" -f (Show-Name $path), (($childStates19 | ForEach-Object { '{0} [{1}]' -f (Show-Name $_.path), $_.note }) -join ' | '))
        }
    }
    # Group #19, older git: `worktree list --porcelain -z` needs git 2.36, and Specrew supports git 2.30. On an older git
    # the -z call is refused as an unknown option (exit 129), and the list must still come back - read without -z, LF
    # separated, through the same reader. Simulated by running the real git with an option it does not know in place
    # of -z, so the 129 is git's own. Any other failure still throws.
    Write-Host 'Case 19b: on a git older than 2.36 the worktree list still comes back; any other failure still throws'
    $realNul19 = ${function:Invoke-SpecrewGitNulRecords}
    $old19 = & {
        function Invoke-SpecrewGitNulRecords {
            param([string]$ProjectRoot, [string[]]$Arguments, [string[]]$InputRecords)
            $passed = @($Arguments | ForEach-Object { if ($_ -ceq '-z' -and ($Arguments -ccontains 'worktree')) { '--no-such-option-before-2-36' } else { $_ } })
            & $realNul19 -ProjectRoot $ProjectRoot -Arguments $passed
        }
        $probe = Invoke-SpecrewGitNulRecords -ProjectRoot $repo19 -Arguments @('worktree', 'list', '--porcelain', '-z')
        $states = $null; $threw = ''
        try { $states = @(Get-WorktreeState -ProjectRoot $repo19) } catch { $threw = $_.Exception.Message }
        [pscustomobject]@{ ProbeExit = $probe.ExitCode; States = $states; Threw = $threw }
    }
    Assert-True ([int]$old19.ProbeExit -eq 129) ("fixture: the stood-in -z call exits 129, git's unknown-option usage error (got: {0})" -f $old19.ProbeExit)
    Assert-True ([string]::IsNullOrEmpty([string]$old19.Threw)) ("nothing throws on the older git (got: {0})" -f $old19.Threw)
    foreach ($path in $paths19) {
        $state = @(@($old19.States) | Where-Object { $null -ne $_ -and [string]$_.path -ceq $path })
        Assert-True ($state.Count -eq 1 -and [bool]$state[0].exists -and [string]$state[0].note -notmatch 'path not found') ("on the older git, '{0}' is found by its path (listed: {1})" -f (Show-Name $path), ((@($old19.States) | Where-Object { $null -ne $_ } | ForEach-Object { '{0} [{1}]' -f (Show-Name ([string]$_.path)), $_.note }) -join ' | '))
    }
    $notRepo19 = Join-Path $work 'not-a-repo-19'
    [IO.Directory]::CreateDirectory($notRepo19) | Out-Null
    $threw19 = ''
    try { $null = Get-WorktreeRecords -ProjectRoot $notRepo19 } catch { $threw19 = $_.Exception.Message }
    Assert-True ($threw19 -match 'Failed to enumerate git worktrees') ("control: outside a repository (git exit 128) the list still throws 'Failed to enumerate git worktrees' (got: {0})" -f $threw19)
    Assert-True ((Get-RealWorktreeListHash) -ceq $realBefore19) "the real repository's worktree list is byte-identical before and after this case"

    # Group #17. New-ContinuousCoReviewStrippedWorktree read `git diff --name-only` for the review's changed paths as
    # lines: a changed file whose name git quotes was listed by its quoted spelling in the run's changed_paths.
    Write-Host 'Case 17: the stripped review worktree lists each changed path by its name'
    $repo17 = New-SweepRepo 'g17'
    Write-SweepFile $repo17 'README.md'
    $base17 = Save-SweepCommit $repo17 'base'
    $changed17 = @('src/plain.ps1') + @($script:UnusualSegments | ForEach-Object { "src/$_.ps1" })
    foreach ($rel in $changed17) { Write-SweepFile $repo17 $rel "Write-Output 1`n" }
    $null = Save-SweepCommit $repo17 'changes'
    $eph17 = Join-Path $work 'eph17'
    [IO.Directory]::CreateDirectory($eph17) | Out-Null
    $tree17 = $null
    try { $tree17 = New-ContinuousCoReviewStrippedWorktree -RepoRoot $repo17 -BaselineRef $base17 -EphemeralRoot $eph17 } catch { Write-Host ("stripped worktree threw: {0}" -f $_.Exception.Message) }
    Assert-True ($null -ne $tree17) 'fixture: the stripped review worktree was made'
    if ($null -ne $tree17) {
        $paths17 = @($tree17.changed_paths | ForEach-Object { [string]$_ })
        foreach ($rel in $changed17) {
            Assert-True ($rel -cin $paths17) ("'{0}' is a changed path by its name (got: {1})" -f (Show-Name $rel), (($paths17 | ForEach-Object { Show-Name $_ }) -join ' | '))
        }
        Assert-True ([int]$tree17.changed_count -eq $changed17.Count) ("the changed count is {0} (got: {1})" -f $changed17.Count, $tree17.changed_count)
    }

    # Inventory group A, review-target-port.ps1. Test-GitReviewTargetSymlinkContained decides whether a symlink in the
    # reviewed tree stays inside it. It rewrote the link's own path, which git gave, '\' -> '/': a link at 'a\b/link'
    # (inside the folder 'a\b', one level down, as Linux checks it out) was measured two levels down, so a target of
    # '../../x' - which escapes the copy from one level down - counted as contained. A tree accepted on one host must stay
    # safe on another (its own comment), so a link is contained only when it is contained under BOTH readings of its
    # path: '/' alone (Linux) and '\' as well (Windows, where 'a\b/link' is a/b/link). Pure string logic: runs everywhere.
    Write-Host 'Case A1: a symlink is contained only when it is contained under both the Linux and the Windows reading of its path'
    $escapeA1 = Test-GitReviewTargetSymlinkContained -LinkPath 'a\b/link' -Target '../../x'
    Assert-True (-not [bool]$escapeA1) "'a\b/link' -> '../../x' escapes the copy as Linux checks it out (the link is one level down), so it is refused"
    Assert-True ([bool](Test-GitReviewTargetSymlinkContained -LinkPath 'a\b/link' -Target '../x')) "control: 'a\b/link' -> '../x' stays inside under both readings"
    Assert-True ([bool](Test-GitReviewTargetSymlinkContained -LinkPath 'a/link' -Target '../x')) "control: 'a/link' -> '../x' stays inside"
    Assert-True (-not [bool](Test-GitReviewTargetSymlinkContained -LinkPath 'a/link' -Target '../../x')) "control: 'a/link' -> '../../x' escapes and is refused"
    Assert-True (-not [bool](Test-GitReviewTargetSymlinkContained -LinkPath 'link' -Target '..\x')) "control: a target's backslash is still read as a separator (the stricter reading): 'link' -> '..\x' escapes"

    # Inventory group A, checkpoint-diff-provider.ps1. Test-ContinuousCoReviewPathExcluded trimmed and rewrote the changed
    # path git gave before matching the caller's exclusion patterns, so a changed ' .specrew/notes.md' (a top-level
    # folder named ' .specrew') or a root file '.specrew\notes.md' matched '.specrew/**' and was hidden from the
    # co-reviewer (fail-open). The patterns are the caller's configuration and keep their normalization.
    Write-Host 'Case A2: the checkpoint diff hides only what an exclusion pattern names, never a path a trim or rewrite made match'
    Assert-True (-not (Test-ContinuousCoReviewPathExcluded -Path ' .specrew/notes.md' -ExcludedPathPatterns @('.specrew/**'))) "' .specrew/notes.md' is not under '.specrew/**'"
    Assert-True (-not (Test-ContinuousCoReviewPathExcluded -Path '.specrew\notes.md' -ExcludedPathPatterns @('.specrew/**'))) "the root file '.specrew\notes.md' is not under '.specrew/**'"
    Assert-True (Test-ContinuousCoReviewPathExcluded -Path '.specrew/notes.md' -ExcludedPathPatterns @('.specrew/**')) "control: '.specrew/notes.md' is under '.specrew/**'"
    Assert-True (Test-ContinuousCoReviewPathExcluded -Path '.specrew/notes.md' -ExcludedPathPatterns @('.specrew\**')) "control: a pattern written with a backslash is still normalized: '.specrew\**' excludes '.specrew/notes.md'"
    $repoA2 = New-SweepRepo 'gA2'
    Write-SweepFile $repoA2 'README.md'
    $baseA2 = Save-SweepCommit $repoA2 'base'
    Write-SweepFile $repoA2 ' .specrew/notes.md'
    Write-SweepFile $repoA2 '.specrew/notes.md'
    $null = Save-SweepCommit $repoA2 'changes'
    $setA2 = Get-ContinuousCoReviewCheckpointDiff -RepoRoot $repoA2 -BaselineRef $baseA2 -CheckpointId 'cp-sweep-a2' -ExcludedPathPatterns @('.specrew/**')
    $changedA2 = @($setA2.changed_paths | ForEach-Object { [string]$_ })
    Assert-True (' .specrew/notes.md' -cin $changedA2 -and -not ('.specrew/notes.md' -cin $changedA2)) ("the co-reviewer sees ' .specrew/notes.md' and not the excluded '.specrew/notes.md' (changed: {0})" -f (($changedA2 | ForEach-Object { "[$_]" }) -join ' | '))

    # Inventory group A, the shared classifiers in shared-governance.ps1 (Test-SpecrewLifecycleExecutionRecordPath,
    # Test-SpecrewReviewAuthorshipSourcePath, Get-SpecrewReviewRecordPathMatch). Each rewrote the path it was given
    # '\' -> '/'. Their git-sourced callers pass a path in which a backslash is part of a name, so the root file
    # 'specs\207-demo\review.md' read as the feature's review record and the root script 'specs\x.ps1' as not source
    # (fail-open). The one caller that parses free text - a run's declared examined_paths - converts where it parses.
    Write-Host 'Case A3: the shared classifiers read a path git gave as it is; free text still converts where it is parsed'
    Assert-True (-not (Test-SpecrewLifecycleExecutionRecordPath -Path 'specs\207-demo\review.md' -FeatureId '207-demo')) "the root file 'specs\207-demo\review.md' is not the feature's review record"
    Assert-True (Test-SpecrewLifecycleExecutionRecordPath -Path 'specs/207-demo/review.md' -FeatureId '207-demo') "control: 'specs/207-demo/review.md' is the feature's review record"
    Assert-True (Test-SpecrewReviewAuthorshipSourcePath -Path 'specs\x.ps1') "the root script 'specs\x.ps1' is source"
    Assert-True (-not (Test-SpecrewReviewAuthorshipSourcePath -Path 'specs/x.ps1')) "control: 'specs/x.ps1' is under specs/ and not source"
    Assert-True ($null -eq (Get-SpecrewReviewRecordPathMatch -Path 'specs\f\iterations\001\review.md')) "the root file 'specs\f\iterations\001\review.md' is not a review record"
    Assert-True ([string](Get-SpecrewReviewRecordPathMatch -Path 'specs/f/iterations/001/review.md') -ceq 'specs/f/iterations/001/review.md') "control: 'specs/f/iterations/001/review.md' is a review record"
    $repoA3 = New-SweepRepo 'gA3'
    Write-SweepFile $repoA3 'README.md'
    $null = Save-SweepCommit $repoA3 'base'
    $runsA3 = Join-Path $repoA3 '.specrew/review/authority/campaigns/cmp-a3/runs'
    foreach ($run in @(@{ id = 'run-text-records'; paths = @(' specs\x\review.md ') }, @{ id = 'run-text-source'; paths = @(' src\a.ps1 ') })) {
        [IO.Directory]::CreateDirectory((Join-Path $runsA3 $run.id)) | Out-Null
        $runResult = [ordered]@{ run_id = $run.id; completion = 'complete'; verdict = 'pass'; validation = 'valid'; currentness = 'current'; target_digest = ''; ended_at = '2026-12-09T00:00:00Z'; examined_paths = @($run.paths) }
        [IO.File]::WriteAllText((Join-Path (Join-Path $runsA3 $run.id) 'result.json'), ($runResult | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
    }
    $candidatesA3 = @(Get-SpecrewReviewRunCandidates -ProjectRoot $repoA3)
    Assert-True ($candidatesA3.Count -eq 1 -and [string]$candidatesA3[0].result.run_id -ceq 'run-text-source') ("control: a reviewer's declared paths are free text, converted where they are parsed - ' specs\x\review.md ' is a record and ' src\a.ps1 ' is source (candidates: {0})" -f ((@($candidatesA3) | ForEach-Object { [string]$_.result.run_id }) -join ' | '))

    # Inventory group A, the review campaign's records-only rules. The sign-off gate's records classifier
    # (Test-ReviewCampaignDeltaIsRecordsOnly) rewrote each changed path git gave '\' -> '/', so the root file
    # 'specs\207-demo\review.md' read as the active feature's review record; and the worktree navigator's coverage check
    # (Test-ReviewCampaignCoverageDeltaHasImplementation) rewrote and trimmed each path, so a change under a top-level
    # folder ' specs' read as records and the campaign surface went quiet with implementation present (fail-open).
    Write-Host 'Case A4: a path git gave is records only by its own name - no rewrite or trim makes it one'
    # A record name that is not Markdown: downstream, any root-level .md is a document and records anyway.
    Assert-True (-not (Test-ReviewCampaignDeltaIsRecordsOnly -ChangedPaths @('specs\207-demo\tasks-progress.yml') -RepoRoot $repo12 -FeatureId $feature10)) "the gate: the root file 'specs\207-demo\tasks-progress.yml' is not the feature's records"
    Assert-True (Test-ReviewCampaignDeltaIsRecordsOnly -ChangedPaths @("specs/$feature10/tasks-progress.yml") -RepoRoot $repo12 -FeatureId $feature10) "control: the gate's 'specs/207-demo/tasks-progress.yml' is records"
    . (Join-Path $repoRoot 'scripts/internal/continuous-co-review/worktree-navigator.ps1')
    $repoA4 = New-SweepRepo 'gA4'
    Write-SweepFile $repoA4 'README.md'
    $null = Save-SweepCommit $repoA4 'base on main'
    $null = & git -C $repoA4 checkout --quiet -b 207-demo 2>&1
    Write-SweepFile $repoA4 ' specs/x.md'
    $null = Save-SweepCommit $repoA4 'a change under the top-level folder " specs"'
    $navA4 = Test-ReviewCampaignCoverageDeltaHasImplementation -RepoRoot $repoA4
    Assert-True ([bool]$navA4.has_implementation -and [string]$navA4.reason -ceq 'implementation-present: specs/x.md') ("the navigator: a change under the top-level folder ' specs' is implementation, named by its path (reason: [{0}])" -f $navA4.reason)
    $repoA4c = New-SweepRepo 'gA4c'
    Write-SweepFile $repoA4c 'README.md'
    $null = Save-SweepCommit $repoA4c 'base on main'
    $null = & git -C $repoA4c checkout --quiet -b 207-demo 2>&1
    Write-SweepFile $repoA4c 'specs/207-demo/notes.md'
    $null = Save-SweepCommit $repoA4c 'records'
    $navA4c = Test-ReviewCampaignCoverageDeltaHasImplementation -RepoRoot $repoA4c
    Assert-True (-not [bool]$navA4c.has_implementation -and [string]$navA4c.reason -ceq 'coverage-delta-is-records-only') ("control: the navigator reads a change under specs/ as records only (reason: [{0}])" -f $navA4c.reason)

    # Inventory group B, scaffold-reviewer-artifacts.ps1. The reviewer artifacts read a changed file's baseline text with
    # `git show <ref>:<path>` after rewriting the path git gave '\' -> '/', and its current text through Join-Path and
    # Test-Path, which turn '\' into '/' off Windows: for 'src/a\b.ps1' both reads landed on 'src/a/b.ps1', a different
    # file, so the public-API delta and the dependency report described the wrong file. The module id rewrote
    # '/' -> '\' and back, merging 'src/a\b.ps1' into 'src/a/b'.
    Write-Host 'Case B5: the reviewer artifacts read the file git named, at the baseline and now'
    $fnB5 = Get-ScriptFunctionText 'extensions/specrew-speckit/scripts/scaffold-reviewer-artifacts.ps1' @('Get-FileTextAtBaseline', 'Get-ManifestDiffRows', 'Get-PackageJsonDependencies', 'Get-PublicApiDelta', 'Get-PublicApiSymbolsFromText', 'Test-IsManifestPath', 'Get-ModuleIdFromPath', 'Get-ScaffoldGitTopLevel', 'Read-ScaffoldChangedFileText')
    $moduleB5 = & { . ([scriptblock]::Create($fnB5)); Get-ModuleIdFromPath -Path 'src/a\b.ps1' }
    Assert-True ([string]$moduleB5 -ceq 'src/a\b') ("the module id of 'src/a\b.ps1' is 'src/a\b', never merged into 'src/a/b' (got: {0})" -f $moduleB5)
    $moduleB5c = & { . ([scriptblock]::Create($fnB5)); Get-ModuleIdFromPath -Path 'src/app/main.ps1' }
    Assert-True ([string]$moduleB5c -ceq 'src/app/main') ("control: the module id of 'src/app/main.ps1' is 'src/app/main' (got: {0})" -f $moduleB5c)
    if (-not $IsWindows) {
        $repoB5 = New-SweepRepo 'gB5'
        foreach ($dir in @('src/a', 'web')) { [IO.Directory]::CreateDirectory($repoB5 + '/' + $dir) | Out-Null }
        [IO.File]::WriteAllText($repoB5 + '/src/a/b.ps1', "function Get-Slash { }`n")
        [IO.File]::WriteAllText($repoB5 + '/src/a\b.ps1', "function Get-Base { }`n")
        [IO.File]::WriteAllText($repoB5 + '/web/package.json', '{ "dependencies": { "left-pad": "1.0.0" } }')
        [IO.File]::WriteAllText($repoB5 + '/web\package.json', '{ "dependencies": { } }')
        $baseB5 = Save-SweepCommit $repoB5 'base'
        [IO.File]::WriteAllText($repoB5 + '/src/a\b.ps1', "function Get-New { }`n")
        [IO.File]::WriteAllText($repoB5 + '/web\package.json', '{ "dependencies": { "right-pad": "2.0.0" } }')
        $null = Save-SweepCommit $repoB5 'head'
        $resultB5 = & {
            . ([scriptblock]::Create($fnB5))
            [pscustomobject]@{
                Baseline = Get-FileTextAtBaseline -ProjectRoot $repoB5 -BaselineRef $baseB5 -Path 'src/a\b.ps1'
                Api      = Get-PublicApiDelta -ProjectRoot $repoB5 -BaselineRef $baseB5 -Files @([pscustomobject]@{ Path = 'src/a\b.ps1' })
                Manifest = Get-ManifestDiffRows -ProjectRoot $repoB5 -BaselineRef $baseB5 -ManifestFiles @([pscustomobject]@{ Path = 'web\package.json' }) -PlanTasks @()
            }
        }
        Assert-True ([string]$resultB5.Baseline -match 'Get-Base' -and [string]$resultB5.Baseline -notmatch 'Get-Slash') ("the baseline text of 'src/a\b.ps1' is its own (got: {0})" -f $resultB5.Baseline)
        Assert-True (@(@($resultB5.Api.Added) | Where-Object { $_ -match '^Get-New\b' }).Count -eq 1 -and @(@($resultB5.Api.Removed) | Where-Object { $_ -match '^Get-Base\b' }).Count -eq 1 -and @(@($resultB5.Api.Added) + @($resultB5.Api.Removed) | Where-Object { $_ -match 'Get-Slash' }).Count -eq 0) ("the public-API delta of 'src/a\b.ps1' adds Get-New and removes Get-Base (added: {0}; removed: {1})" -f (@($resultB5.Api.Added) -join ','), (@($resultB5.Api.Removed) -join ','))
        $rowsB5 = @($resultB5.Manifest.Rows)
        Assert-True ($rowsB5.Count -eq 1 -and [string]$rowsB5[0].Package -ceq 'right-pad' -and [string]$rowsB5[0].ChangeType -ceq 'added') ("the dependency report for 'web\package.json' adds right-pad only (rows: {0})" -f (($rowsB5 | ForEach-Object { '{0}:{1}' -f $_.Package, $_.ChangeType }) -join ', '))
    }

    # Inventory group B, specrew start's restart check (specrew-start.ps1 Get-RestartTriggerFiles, with
    # instruction-file-merge.ps1). The record of files start wrote is keyed by a session-loaded file's path; the check
    # trimmed git's path and rewrote it '\' -> '/' before looking it up and before reading its committed content with
    # `git show`, and compared a '/' -> '\' copy against the shared instructions file. The record's writer rewrote every
    # backslash too. Off Windows a backslash is part of a name: '.squad/agents/a\b/charter.md' missed its own record entry
    # (a restart recommended for start's own write), and a root file '.github\copilot-instructions.md' was taken for the
    # shared instructions file. The list shown to the user keeps its Windows form: display only.
    Write-Host 'Case B6: the restart check looks up and reads the file git named; the list shown keeps its form'
    . (Join-Path $repoRoot 'scripts/internal/instruction-file-merge.ps1')
    $classifierAstB6 = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $repoRoot 'extensions/specrew-speckit/scripts/Test-CopilotInstructionsChangeType.ps1'), [ref]$null, [ref]$null)
    $classifierFnsB6 = @($classifierAstB6.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Extent.Text }) -join "`n`n"
    $fnB6 = (Get-ScriptFunctionText 'scripts/specrew-start.ps1' @('Get-RestartTriggerFiles')) + "`n`n" + $classifierFnsB6
    $repoB6c = New-SweepRepo 'gB6c'
    Write-SweepFile $repoB6c '.squad/agents/planner/charter.md' "# Planner`n"
    $baseB6c = Save-SweepCommit $repoB6c 'base'
    Write-SweepFile $repoB6c '.squad/agents/planner/charter.md' "# Planner`n`nEdited.`n"
    $null = Save-SweepCommit $repoB6c 'user edit'
    $shownB6 = & { . ([scriptblock]::Create($fnB6)); @(Get-RestartTriggerFiles -ResolvedProjectPath $repoB6c -BaselineCommitHash $baseB6c -ChangedFiles @('.squad/agents/planner/charter.md') -StartWrittenFiles @{}) }
    Assert-True (@($shownB6).Count -eq 1 -and [string]@($shownB6)[0] -ceq '.squad\agents\planner\charter.md') ("control: a user's edit triggers, shown in its Windows form (got: {0})" -f (@($shownB6) -join ' | '))
    # The session-loaded snapshot's file walk (the reviewer session's conditions on B2): for ordinary names it returns
    # exactly what Get-ChildItem -File -Force returned - written out here per platform, never compared at run time -
    # with hidden folders included, nested folders not matched by a one-segment '*', empty folders contributing nothing,
    # and case matched as the platform does. It follows no symlinked or junction folder out of the project, and it
    # supports only '*': any other wildcard throws.
    Write-Host 'Case B6b: the session-loaded file walk returns the expected set, follows no link out of the project, and supports only *'
    $rootB6b = Join-Path $work 'gB6b'
    foreach ($rel in @('.squad/agents/planner/charter.md', '.squad/agents/Reviewer/charter.md', '.squad/agents/.x/charter.md', '.squad/agents/caps/Charter.md', '.squad/agents/nested/deep/charter.md', '.github/agents/squad.agent.md', '.github/agents/.hidden.agent.md', '.github/agents/sub/inner.md', '.github/copilot-instructions.md', 'notes.md')) { Write-SweepFile $rootB6b $rel }
    [IO.Directory]::CreateDirectory((Join-Path $rootB6b '.squad/agents/empty')) | Out-Null
    $outsideB6b = Join-Path $work 'outside-b6b'
    Write-SweepFile $outsideB6b 'charter.md' "# Outside the project`n"
    $linkOutB6b = Join-Path $rootB6b '.squad/agents/escape'
    $linkInB6b = Join-Path $rootB6b '.squad/agents/inlink'
    if ($IsWindows) {
        $null = New-Item -ItemType Junction -Path $linkOutB6b -Target $outsideB6b
        $null = New-Item -ItemType Junction -Path $linkInB6b -Target (Join-Path $rootB6b '.squad/agents/planner')
    }
    else {
        $null = [IO.Directory]::CreateSymbolicLink($linkOutB6b, $outsideB6b)
        $null = [IO.Directory]::CreateSymbolicLink($linkInB6b, (Join-Path $rootB6b '.squad/agents/planner'))
    }
    $globsB6b = @('.github/agents/*', '.github/copilot-instructions.md', 'extensions/specrew-speckit/squad-templates/coordinator/*', '.specify/extensions/specrew-speckit/squad-templates/coordinator/*', '.squad/agents/*/charter.md')
    # Case, as Get-ChildItem did it (measured on both platforms): from the first wildcard segment on, names match
    # ignoring case everywhere - so 'caps/Charter.md' is a charter on Linux too; the literal folders before the first
    # wildcard resolve as the file system does - ignoring case on Windows, exactly on Linux (pinned below).
    $expectedB6b = @('.github/agents/.hidden.agent.md', '.github/agents/squad.agent.md', '.github/copilot-instructions.md', '.squad/agents/.x/charter.md', '.squad/agents/caps/Charter.md', '.squad/agents/inlink/charter.md', '.squad/agents/planner/charter.md', '.squad/agents/Reviewer/charter.md')
    $snapB6b = Get-SpecrewSessionLoadedFileSnapshot -ProjectPath $rootB6b -Globs $globsB6b
    $gotB6b = @($snapB6b.Keys | Sort-Object -CaseSensitive)
    $wantB6b = @($expectedB6b | Sort-Object -CaseSensitive)
    Assert-True ((@(Compare-Object -ReferenceObject $wantB6b -DifferenceObject $gotB6b -CaseSensitive).Count -eq 0) -and $gotB6b.Count -eq $wantB6b.Count) ("the walk returns exactly the expected set for this platform (expected: {0}; got: {1})" -f ($wantB6b -join ' | '), ($gotB6b -join ' | '))
    Assert-True (-not $snapB6b.ContainsKey('.squad/agents/escape/charter.md')) "a symlinked or junction folder pointing out of the project is not followed"
    $upperB6b = Get-SpecrewSessionLoadedFileSnapshot -ProjectPath $rootB6b -Globs @('.SQUAD/agents/planner/*')
    if ($IsWindows) { Assert-True ($upperB6b.Count -eq 1) ("on Windows the literal folder '.SQUAD' resolves to '.squad', ignoring case (got: {0})" -f (@($upperB6b.Keys) -join ' | ')) }
    else { Assert-True ($upperB6b.Count -eq 0) ("on Linux the literal folder '.SQUAD' does not resolve to '.squad' (got: {0})" -f (@($upperB6b.Keys) -join ' | ')) }
    $wildcardB6b = ''
    try { $null = Get-SpecrewGlobFile -Root $rootB6b -Glob '.squad/agents/?/charter.md' } catch { $wildcardB6b = $_.Exception.Message }
    Assert-True ($wildcardB6b -match 'Unsupported wildcard') ("'?' in a glob throws as unsupported (got: {0})" -f $wildcardB6b)
    $doubleB6b = ''
    try { $null = Get-SpecrewGlobFile -Root $rootB6b -Glob '.squad/**/charter.md' } catch { $doubleB6b = $_.Exception.Message }
    Assert-True ($doubleB6b -match 'Unsupported wildcard') ("'**' in a glob throws as unsupported (got: {0})" -f $doubleB6b)

    if (-not $IsWindows) {
        $repoB6 = New-SweepRepo 'gB6'
        [IO.Directory]::CreateDirectory($repoB6 + '/.squad/agents/a\b') | Out-Null
        [IO.Directory]::CreateDirectory($repoB6 + '/.squad/agents/a/b') | Out-Null
        $startWroteB6 = "# A charter start wrote`n"
        [IO.File]::WriteAllText($repoB6 + '/.squad/agents/a\b/charter.md', $startWroteB6)
        [IO.File]::WriteAllText($repoB6 + '/.squad/agents/a/b/charter.md', "# A different charter`n")
        [IO.File]::WriteAllText($repoB6 + '/.github\copilot-instructions.md', "# A root file, not the shared instructions file`n")
        $baseB6 = Save-SweepCommit $repoB6 'base'
        $snapB6 = Get-SpecrewSessionLoadedFileSnapshot -ProjectPath $repoB6 -Globs @('.squad/agents/*/charter.md')
        Assert-True ($snapB6.ContainsKey('.squad/agents/a\b/charter.md')) ("the record writer keys '.squad/agents/a\b/charter.md' by its own name (keys: {0})" -f (@($snapB6.Keys) -join ' | '))
        $recordB6 = @{ '.squad/agents/a\b/charter.md' = (Get-SpecrewStartWrittenContentHash -Content $startWroteB6) }
        $resultB6 = & { . ([scriptblock]::Create($fnB6)); @(Get-RestartTriggerFiles -ResolvedProjectPath $repoB6 -BaselineCommitHash $baseB6 -ChangedFiles @('.squad/agents/a\b/charter.md') -StartWrittenFiles $recordB6) }
        Assert-True (@($resultB6).Count -eq 0) ("a charter start wrote, whose committed content still matches its record, recommends no restart (got: {0})" -f (@($resultB6) -join ' | '))
        $sharedB6 = & { . ([scriptblock]::Create($fnB6)); @(Get-RestartTriggerFiles -ResolvedProjectPath $repoB6 -BaselineCommitHash $baseB6 -ChangedFiles @('.github\copilot-instructions.md') -StartWrittenFiles @{}) }
        Assert-True (@($sharedB6).Count -eq 1) ("the root file '.github\copilot-instructions.md' is a changed file of its own, not the shared instructions file (got: {0})" -f (@($sharedB6) -join ' | '))
    }

    # Inventory group B, the markdown lint chain (shared-governance.ps1 Get-ChangedMarkdownFiles and
    # Invoke-MarkdownLintAutoFix, sync-boundary-state.ps1 Invoke-PreBoundaryMarkdownLintGate). The changed files' absolute
    # paths were built with Join-Path and checked with Test-Path, the tool's arguments rewritten '\' -> '/', and the
    # repaired files' relative paths rewritten again before they were compared with git's status paths: off Windows a
    # changed 'docs\x.md' became 'docs/x.md', so the step linted and repaired the file beside it, and the repaired set
    # named the wrong file. markdownlint-cli takes an argument that exists as a file literally (its prepareFileList), so
    # the fix passes git's path as it is - no escaping.
    Write-Host 'Case B7: the markdown lint step lints, repairs and reports the file git named'
    . (Join-Path $repoRoot 'scripts/internal/sync-boundary-state.ps1')
    if (-not $IsWindows) {
        $repoB7 = New-SweepRepo 'gB7'
        [IO.Directory]::CreateDirectory($repoB7 + '/docs') | Out-Null
        [IO.File]::WriteAllText($repoB7 + '/docs/x.md', "# Fine neighbour`n")
        [IO.File]::WriteAllText($repoB7 + '/docs\x.md', "# Fine root file`n")
        $baseB7 = Save-SweepCommit $repoB7 'base'
        [IO.File]::WriteAllText($repoB7 + '/docs\x.md', "#Fixable root file`n")
        $null = Save-SweepCommit $repoB7 'the root file changes'
        $savedScopeB7 = $env:SPECREW_SCOPE_BASE_REF
        $env:SPECREW_SCOPE_BASE_REF = $baseB7
        try {
            $changedB7 = @(Get-ChangedMarkdownFiles -ProjectRoot $repoB7)
            $expectedB7 = [IO.Path]::GetFullPath([IO.Path]::Combine($repoB7, 'docs\x.md'))
            Assert-True ($changedB7.Count -eq 1 -and [IO.Path]::GetFullPath([string]$changedB7[0]) -ceq $expectedB7) ("the changed Markdown file is 'docs\x.md' itself (got: {0})" -f ($changedB7 -join ' | '))
            $runB7 = & {
                $recorded = [Collections.Generic.List[string]]::new()
                function npx {
                    $argList = @($args | ForEach-Object { [string]$_ })
                    $global:LASTEXITCODE = 0
                    if ($argList -contains '--fix') {
                        foreach ($rel in @($argList | Where-Object { $_ -match '\.md$' })) {
                            $recorded.Add($rel)
                            $full = [IO.Path]::Combine((Get-Location).Path, $rel)
                            $text = [IO.File]::ReadAllText($full)
                            $fixed = $text -replace '(?m)^#(?=[A-Za-z])', '# '
                            if ($fixed -cne $text) { [IO.File]::WriteAllText($full, $fixed, [Text.UTF8Encoding]::new($false)) }
                        }
                    }
                }
                $gate = Invoke-PreBoundaryMarkdownLintGate -ProjectPath $repoB7 2>$null
                [pscustomobject]@{ Gate = $gate; Args = @($recorded) }
            }
            Assert-True ('docs\x.md' -cin @($runB7.Args) -and -not ('docs/x.md' -cin @($runB7.Args))) ("the tool is given 'docs\x.md', never 'docs/x.md' (given: {0})" -f (@($runB7.Args) -join ' | '))
            $repairedB7 = @(if ($null -ne $runB7.Gate -and $runB7.Gate.PSObject.Properties['RepairedCleanPaths']) { @($runB7.Gate.RepairedCleanPaths) })
            Assert-True ($repairedB7.Count -eq 1 -and [string]$repairedB7[0] -ceq 'docs\x.md') ("the repaired set names 'docs\x.md' as git does (got: {0})" -f ($repairedB7 -join ' | '))
            Assert-True ([IO.File]::ReadAllText($repoB7 + '/docs/x.md') -ceq "# Fine neighbour`n") "the neighbour 'docs/x.md' is untouched"
            Assert-True ([IO.File]::ReadAllText($repoB7 + '/docs\x.md') -ceq "# Fixable root file`n") "the root file 'docs\x.md' is the one repaired"
        }
        finally { $env:SPECREW_SCOPE_BASE_REF = $savedScopeB7 }
    }
    else {
        # The real markdownlint-cli, as lint-gate-autofix-proceeds runs it, with npm's cache and prefix in this test's
        # temp folder: 'docs/a[1].md' (an MD001 heading jump) beside 'docs/a1.md' (a fixable MD009 trailing space). A
        # glob reading of 'docs/a[1].md' would select 'docs/a1.md'; the tool must report and touch the named file only.
        $repoB7r = New-SweepRepo 'gB7r'
        [IO.Directory]::CreateDirectory((Join-Path $repoB7r 'docs')) | Out-Null
        $targetB7r = [IO.Path]::Combine($repoB7r, 'docs', 'a[1].md')
        $neighbourB7r = [IO.Path]::Combine($repoB7r, 'docs', 'a1.md')
        [IO.File]::WriteAllText($targetB7r, "# Title`n`n### Skipped level`n")
        [IO.File]::WriteAllText($neighbourB7r, "# Neighbour   `n")
        $savedCacheB7 = $env:npm_config_cache; $savedPrefixB7 = $env:npm_config_prefix
        $env:npm_config_cache = Join-Path $work 'npm-cache'; $env:npm_config_prefix = Join-Path $work 'npm-prefix'
        $lintB7 = $null
        try { $lintB7 = Invoke-MarkdownLintAutoFix -MarkdownFiles @($targetB7r) -ProjectRoot $repoB7r }
        finally { $env:npm_config_cache = $savedCacheB7; $env:npm_config_prefix = $savedPrefixB7 }
        $violationsB7 = @(if ($null -ne $lintB7) { @($lintB7.UnfixableViolations) })
        Assert-True ($null -ne $lintB7 -and -not [bool]$lintB7.MarkdownLintUnavailable) ("fixture: the real markdownlint-cli ran (unavailable: {0}; launch failure: {1})" -f $(if ($lintB7) { $lintB7.MarkdownLintUnavailable } else { 'n/a' }), $(if ($lintB7) { $lintB7.LaunchFailure } else { 'n/a' }))
        Assert-True (@($violationsB7 | Where-Object { $_ -match 'a\[1\]\.md' -and $_ -match 'MD001' }).Count -ge 1 -and @($violationsB7 | Where-Object { $_ -match 'a1\.md' }).Count -eq 0) ("the real tool reports MD001 for 'docs/a[1].md' and nothing for 'docs/a1.md' (violations: {0})" -f ($violationsB7 -join ' | '))
        Assert-True ([IO.File]::ReadAllText($neighbourB7r) -ceq "# Neighbour   `n") "the neighbour 'docs/a1.md' keeps its trailing spaces: the fix pass never touched it"
    }

    # Inventory group C, work-kind-common.ps1. Test-SpecrewWorkKindGlob matched a changed path against the work kind's
    # scope and allowlist globs after `-replace '\\','/'` and `.TrimStart('./')`. TrimStart strips CHARACTERS, not a
    # prefix: every leading '.' and '/' went, so '.github/**' matched 'github/workflows/ci.yml' and '.env' matched 'env';
    # and a path git gave with a backslash in a name ('src\a.ps1' at the root) matched 'src/**'. Only a leading './'
    # prefix is removed now; git's path is otherwise matched as it is; the catalog's patterns still normalize.
    Write-Host 'Case C4: a work-kind glob matches a path git gave by its own name; only a ./ prefix is removed'
    . (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/work-kind-common.ps1')
    Assert-True (-not (Test-SpecrewWorkKindGlob -Path 'github/workflows/ci.yml' -Pattern '.github/**')) "'.github/**' does not match 'github/workflows/ci.yml'"
    Assert-True (-not (Test-SpecrewWorkKindGlob -Path 'env' -Pattern '.env')) "'.env' does not match 'env'"
    Assert-True (-not (Test-SpecrewWorkKindGlob -Path 'src\a.ps1' -Pattern 'src/**')) "'src/**' does not match the root file 'src\a.ps1'"
    Assert-True (Test-SpecrewWorkKindGlob -Path '.github/workflows/ci.yml' -Pattern '.github/**') "control: '.github/**' matches '.github/workflows/ci.yml'"
    Assert-True (Test-SpecrewWorkKindGlob -Path './src/a.ps1' -Pattern 'src/**') "control: a leading './' prefix is removed: './src/a.ps1' matches 'src/**'"
    Assert-True (Test-SpecrewWorkKindGlob -Path '.github/x.yml' -Pattern '.github\**') "control: a catalog pattern written with a backslash still normalizes: '.github\**' matches '.github/x.yml'"

    # Inventory group C, specrew-conformance-provider.ps1. Two decisions of the Stop provider read the paths the turn
    # changed (git status): whether the product-domain record changed, and whether every changed path is part of the
    # workshop. Both rewrote each path '\' -> '/', so off Windows a root file named 'specs\f\workshop\a.md' read as a
    # workshop record and a material turn went quiet (fail-open), and a root file 'workshop\product-domain.md' read as
    # the product-domain record; and the turn's path list skipped a file named ' ' as empty. The two decisions are the
    # named functions Test-SpecrewTurnPathInsideWorkshop and Test-SpecrewProductDomainRecordPath (extracted unchanged
    # first); the wiring pin checks the provider's main body decides both only through them, with no rewrite beside them.
    Write-Host 'Case C1: the conformance provider decides workshop paths by the names git gave'
    $providerC1 = 'extensions/specrew-speckit/scripts/specrew-conformance-provider.ps1'
    $fnC1 = Get-ScriptFunctionText $providerC1 @('Test-SpecrewTurnPathInsideWorkshop', 'Test-SpecrewProductDomainRecordPath')
    $resultC1 = & {
        . ([scriptblock]::Create($fnC1))
        [pscustomobject]@{
            RootWorkshop  = Test-SpecrewTurnPathInsideWorkshop -Path 'specs\f\workshop\a.md' -WorkshopSpecPath $null -WorkshopIntermediate $true
            RealWorkshop  = Test-SpecrewTurnPathInsideWorkshop -Path 'specs/f/workshop/a.md' -WorkshopSpecPath $null -WorkshopIntermediate $true
            Space         = Test-SpecrewTurnPathInsideWorkshop -Path ' ' -WorkshopSpecPath $null -WorkshopIntermediate $true
            Readme        = Test-SpecrewTurnPathInsideWorkshop -Path 'README.md' -WorkshopSpecPath $null -WorkshopIntermediate $true
            RootProduct   = Test-SpecrewProductDomainRecordPath -Path 'workshop\product-domain.md'
            RealProduct   = Test-SpecrewProductDomainRecordPath -Path 'specs/f/workshop/product-domain.md'
        }
    }
    Assert-True (-not [bool]$resultC1.RootWorkshop) "the root file 'specs\f\workshop\a.md' is not part of the workshop"
    Assert-True ([bool]$resultC1.RealWorkshop) "control: 'specs/f/workshop/a.md' is part of the workshop"
    Assert-True (-not [bool]$resultC1.Space) "a file named ' ' is not part of the workshop"
    Assert-True ([bool]$resultC1.Readme) "control: README.md during a workshop is documentation the human asked for (W26)"
    Assert-True (-not [bool]$resultC1.RootProduct) "the root file 'workshop\product-domain.md' is not the product-domain record"
    Assert-True ([bool]$resultC1.RealProduct) "control: 'specs/f/workshop/product-domain.md' is the product-domain record"
    # The wiring pin: in the provider's main body (outside any function), the assignments that make these two decisions
    # call the named functions, rewrite nothing, and the turn's path list skips only an empty path.
    $astC1 = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $repoRoot $providerC1), [ref]$null, [ref]$null)
    $assignC1 = @($astC1.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true) | Where-Object {
            $owner = $_.Parent; $inFunction = $false
            while ($null -ne $owner) { if ($owner -is [System.Management.Automation.Language.FunctionDefinitionAst]) { $inFunction = $true; break }; $owner = $owner.Parent }
            -not $inFunction
        })
    $byVarC1 = { param([string]$Name) @($assignC1 | Where-Object { $_.Left.Extent.Text -ceq ('$' + $Name) }) }
    $productC1 = @(& $byVarC1 'productDomainRecordChanged')
    $outsideC1 = @(& $byVarC1 'outsideWorkshop')
    $repairC1 = @(& $byVarC1 'changedPathsForWorkshopRepair')
    $turnC1 = @(& $byVarC1 'turnPaths')
    $rewrite = '\[char\]92|-replace\s+''\\\\\\\\''|\.Replace\(''\\\\'''
    Assert-True ($productC1.Count -ge 1 -and @($productC1 | Where-Object { $_.Extent.Text -notmatch 'Test-SpecrewProductDomainRecordPath' }).Count -eq 0) "the provider decides 'product-domain record changed' only through Test-SpecrewProductDomainRecordPath"
    Assert-True ($outsideC1.Count -ge 1 -and @($outsideC1 | Where-Object { $_.Extent.Text -notmatch 'Test-SpecrewTurnPathInsideWorkshop' }).Count -eq 0) "the provider decides 'outside the workshop' only through Test-SpecrewTurnPathInsideWorkshop"
    Assert-True (@(@($productC1) + @($outsideC1) + @($repairC1) + @($turnC1) | Where-Object { $_.Extent.Text -match $rewrite }).Count -eq 0) "no backslash rewrite sits beside either decision in the provider's main body"
    Assert-True ($turnC1.Count -ge 1 -and @($turnC1 | Where-Object { $_.Extent.Text -match 'IsNullOrWhiteSpace' }).Count -eq 0) "the turn's path list skips only an empty path, never a whitespace-only name"

    # Inventory group C, validate-governance.ps1 Get-IterationDirtyCanonicalArtifacts: the iteration's canonical record
    # paths and the status pathspec came from GetRelativePath with an unconditional '\' -> '/', and each status path
    # was rewritten the same way. Off Windows: a file named 'quality\hardening-gate.md' inside an iteration was read as
    # the canonical 'quality/hardening-gate.md' record (a false dirty-record refusal), and under a feature folder named
    # 'f\g' the pathspec became 'specs/f/g/...', so a dirty plan.md there was never seen (fail-open).
    if (-not $IsWindows) {
        Write-Host 'Case C2: the dirty-record check reads the iteration and its records by the names git and the file system give'
        $fnC2 = Get-ScriptFunctionText 'extensions/specrew-speckit/scripts/validate-governance.ps1' @('Get-IterationDirtyCanonicalArtifacts', 'Get-IterationCanonicalArtifactRelativePaths')
        $repoC2 = New-SweepRepo 'gC2'
        $iterC2 = $repoC2 + '/specs/f/iterations/001'
        [IO.Directory]::CreateDirectory($iterC2) | Out-Null
        [IO.File]::WriteAllText($iterC2 + '/plan.md', "# Plan`n")
        [IO.File]::WriteAllText($iterC2 + '/quality\hardening-gate.md', "# Not the hardening gate`n")
        $iterC2b = $repoC2 + '/specs/f\g/iterations/001'
        [IO.Directory]::CreateDirectory($iterC2b) | Out-Null
        [IO.File]::WriteAllText($iterC2b + '/plan.md', "# Plan`n")
        $null = Save-SweepCommit $repoC2 'iterations'
        [IO.File]::WriteAllText($iterC2 + '/quality\hardening-gate.md', "# Not the hardening gate, edited`n")
        [IO.File]::WriteAllText($iterC2b + '/plan.md', "# Plan, edited`n")
        $dirtyC2 = & { . ([scriptblock]::Create($fnC2)); @(Get-IterationDirtyCanonicalArtifacts -IterationDirectory $iterC2 -ProjectRoot $repoC2) }
        Assert-True (@($dirtyC2).Count -eq 0) ("a file named 'quality\hardening-gate.md' is not the iteration's hardening-gate record (dirty: {0})" -f ((@($dirtyC2) | ForEach-Object { $_.Path }) -join ' | '))
        $dirtyC2b = & { . ([scriptblock]::Create($fnC2)); @(Get-IterationDirtyCanonicalArtifacts -IterationDirectory $iterC2b -ProjectRoot $repoC2) }
        Assert-True (@($dirtyC2b | Where-Object { [string]$_.Path -ceq 'specs/f\g/iterations/001/plan.md' }).Count -eq 1) ("under the feature folder 'f\g' the edited plan.md is a dirty record (dirty: {0})" -f ((@($dirtyC2b) | ForEach-Object { $_.Path }) -join ' | '))
    }

    # Inventory group C, the changed-iterations chain: Get-ChangedIterations (shared-governance.ps1) built each changed
    # iteration's folder from git's path with Join-Path and checked it with Test-Path, which off Windows turn a
    # backslash in a feature folder's name into '/', so the iteration under 'specs/f\g/' was never validated (fail-open,
    # the class of group #4); and validate-governance read the feature and iteration out of each target after an
    # unconditional '\' -> '/' (the finding record, and the frozen and closed filters inline in its main body).
    Write-Host 'Case C3: every changed iteration is found and named by its own folder, whatever the feature folder holds'
    $vgTextC3 = [IO.File]::ReadAllText((Join-Path $repoRoot 'extensions/specrew-speckit/scripts/validate-governance.ps1'))
    $oldFrozenC3 = '$normalized = ([string]$tp) -replace ' + "'\\', '/'"
    $oldClosedC3 = '$normalized = $tp -replace ' + "'\\', '/'"
    Assert-True (-not $vgTextC3.Contains($oldFrozenC3) -and -not $vgTextC3.Contains($oldClosedC3)) "the validator's frozen and closed target filters convert only the platform's separator, not every backslash"
    if (-not $IsWindows) {
        $repoC3 = New-SweepRepo 'gC3'
        Write-SweepFile $repoC3 'README.md'
        $baseC3 = Save-SweepCommit $repoC3 'base'
        $iterC3 = $repoC3 + '/specs/f\g/iterations/001'
        [IO.Directory]::CreateDirectory($iterC3) | Out-Null
        [IO.File]::WriteAllText($iterC3 + '/plan.md', "# Plan`n")
        $null = Save-SweepCommit $repoC3 'an iteration under f\g'
        $scopeC3 = Get-ChangedIterations -ProjectRoot $repoC3 -BaseBranch $baseC3
        $pathsC3 = @($scopeC3.IterationPaths | ForEach-Object { [string]$_ })
        Assert-True ($pathsC3.Count -eq 1 -and [IO.Path]::GetFullPath($pathsC3[0]) -ceq [IO.Path]::GetFullPath($iterC3)) ("the iteration under 'specs/f\g/' is a changed iteration, by its own folder (got: {0}; reason: {1})" -f ($pathsC3 -join ' | '), $scopeC3.Reason)
        $recordC3 = & {
            . ([scriptblock]::Create((Get-ScriptFunctionText 'extensions/specrew-speckit/scripts/validate-governance.ps1' @('Add-ValidatorFindingRecord'))))
            $script:ValidatorFindingRecords = [Collections.Generic.List[object]]::new()
            Add-ValidatorFindingRecord -TargetPath $iterC3 -ProjectRoot $repoC3 -Message 'x' -Rule 'r'
            @($script:ValidatorFindingRecords)[0]
        }
        Assert-True ([string]$recordC3.iteration -ceq 'f\g/001') ("the finding record names the iteration 'f\g/001' (got: {0})" -f $recordC3.iteration)
    }

    # The backslash group. git gives every path with '/', so a '\' in a path git gave is part of a file's name (legal
    # off Windows): `a\b.md` is a file at the root, not `a/b.md`. The one literal-pathspec primitive rewrote every '\'
    # to '/', which is right only for a path read from the Windows file system; given a path git gave, it named a
    # different file. -FromGit passes git's path as it is.
    Write-Host 'Case B1: the literal-pathspec primitive passes a path git gave as it is, and still converts a Windows file-system path'
    $b1 = $null
    try { $b1 = ConvertTo-ContinuousCoReviewLiteralPathspec -Path 'a\b.md' -FromGit } catch { Write-Host ("primitive threw: {0}" -f $_.Exception.Message) }
    Assert-True ([string]$b1 -ceq ':(literal)a\b.md') ("a path git gave keeps its backslash: 'a\b.md' -> ':(literal)a\b.md' (got: {0})" -f $b1)
    Assert-True ((ConvertTo-ContinuousCoReviewLiteralPathspec -Path 'a\b') -ceq ':(literal)a/b') "control: a Windows file-system path is still converted: 'a\b' -> ':(literal)a/b'"

    # The reviewed-state digest's strip predicate and its batched git calls rewrote a backslash in a path git gave: a
    # root file `.specrew\notes.md` read as machinery under `.specrew/`, and the batched `rm --cached` naming the
    # rewritten path matched nothing, failed, and left the real machinery (`.specrew/config.yml`) in the tree; the
    # exec-bit restore for `a\b.sh` set the bit on `a/b.sh`. A '\' cannot be in a Windows file name, so this runs off
    # Windows only (the suite runs in WSL before each push).
    if (-not $IsWindows) {
        Write-Host 'Case B2: the reviewed-state digest strips and restores the file git named, never the one a backslash rewrite names'
        $repoB2 = New-SweepRepo 'gB2'
        $null = & git -C $repoB2 config core.filemode false 2>&1
        foreach ($rel in @('a/b.sh', '.specrew/config.yml', 'src/x.ps1')) { Write-SweepFile $repoB2 $rel "x`n" }
        # Written through .NET, not Join-Path: PowerShell's path cmdlets turn '\' into '/' off Windows, which would make
        # these the very files they sit next to.
        foreach ($name in @('a\b.sh', '.specrew\notes.md')) { [IO.File]::WriteAllText($repoB2 + '/' + $name, "x`n", [Text.UTF8Encoding]::new($false)) }
        $null = & git -C $repoB2 add -A 2>&1
        $null = & git -C $repoB2 update-index --chmod=+x -- 'a\b.sh' 2>&1
        $null = & git -C $repoB2 commit --quiet -m base 2>&1
        $indexB2 = @((Invoke-SpecrewGitNulRecords -ProjectRoot $repoB2 -Arguments @('ls-files', '-s', '-z')).Records)
        Assert-True (@($indexB2 | Where-Object { $_ -cmatch '^100755 .*\ta\\b\.sh$' }).Count -eq 1 -and @($indexB2 | Where-Object { $_ -cmatch '\t\.specrew\\notes\.md$' }).Count -eq 1) ("fixture: the index holds 'a\b.sh' (100755) and '.specrew\notes.md' beside 'a/b.sh' and '.specrew/config.yml' (index: {0})" -f ($indexB2 -join ' | '))
        $digestB2 = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $repoB2
        Assert-True ([bool]$digestB2.ok) ("fixture: the digest was computed (reason: {0})" -f $digestB2.failure_reason)
        $entriesB2 = @{}
        foreach ($record in @((Invoke-SpecrewGitNulRecords -ProjectRoot $repoB2 -Arguments @('ls-tree', '-r', '-z', [string]$digestB2.tree_id)).Records)) {
            $tab = $record.IndexOf([char]9)
            if ($tab -gt 0) { $entriesB2[$record.Substring($tab + 1)] = $record.Substring(0, $tab).Split(' ')[0] }
        }
        $shownB2 = (@($entriesB2.Keys | Sort-Object) | ForEach-Object { '{0}={1}' -f $_, $entriesB2[$_] }) -join ' | '
        Assert-True ($entriesB2.ContainsKey('a\b.sh') -and $entriesB2['a\b.sh'] -ceq '100755') ("'a\b.sh' keeps mode 100755 in the digest tree (tree: {0})" -f $shownB2)
        Assert-True ($entriesB2.ContainsKey('a/b.sh') -and $entriesB2['a/b.sh'] -ceq '100644') ("'a/b.sh' keeps mode 100644 - the exec bit was not set on it (tree: {0})" -f $shownB2)
        Assert-True ($entriesB2.ContainsKey('.specrew\notes.md')) ("the root file '.specrew\notes.md' is reviewable source and stays in the digest tree (tree: {0})" -f $shownB2)
        Assert-True (-not $entriesB2.ContainsKey('.specrew/config.yml')) ("the machinery file '.specrew/config.yml' is stripped from the digest tree (tree: {0})" -f $shownB2)
        Assert-True ($entriesB2.ContainsKey('src/x.ps1')) ("control: src/x.ps1 is in the digest tree (tree: {0})" -f $shownB2)

        # The sign-off gate's finalization check (Test-ReviewCampaignFinalizationEnvelope) rewrote each path git gave
        # before asking the strip predicate, so a reviewed commit that added a root file `.specrew\evil.json` -
        # reviewable source the reviewed digest never held - read as stripped machinery, and the finalization was valid
        # (fail-open). Its review contract checks are stood in for, as in case 10.
        Write-Host 'Case B3: the finalization check never takes a root file with a backslash in its name for stripped machinery'
        $repoB3 = New-SweepRepo 'gB3'
        Write-SweepFile $repoB3 'src/plain.ps1' "Write-Output 1`n"
        $null = Save-SweepCommit $repoB3 'source'
        $digestB3 = [string](& git -C $repoB3 rev-parse 'HEAD^{tree}')
        [IO.File]::WriteAllText($repoB3 + '/.specrew\evil.json', "{}`n", [Text.UTF8Encoding]::new($false))
        $reviewedB3 = Save-SweepCommit $repoB3 'a root file named .specrew\evil.json'
        Write-SweepFile $repoB3 "specs/$feature10/iterations/001/review.md" "# Final review evidence`n"
        $finalB3 = Save-SweepCommit $repoB3 'finalization'
        $treeListB3 = @((Invoke-SpecrewGitNulRecords -ProjectRoot $repoB3 -Arguments @('ls-tree', '-r', '-z', '--name-only', $reviewedB3)).Records)
        Assert-True ('.specrew\evil.json' -cin $treeListB3) ("fixture: the reviewed commit holds the root file '.specrew\evil.json' (tree: {0})" -f ($treeListB3 -join ' | '))
        $factB3 = [pscustomobject]@{ run_id = 'run-sweep-b3'; reviewed_digest = $digestB3; finalization_commit = $finalB3 }
        $envelopeB3 = & {
            function Test-ReviewAuthorityContractObject { param($ContractName, $InputObject, $ExpectedCampaignId, $ExpectedRunId, $ExpectedTargetDigest) [pscustomobject]@{ valid = $true; category = '' } }
            Test-ReviewCampaignFinalizationEnvelope -RepoRoot $repoB3 -CampaignId 'cmp-207-demo-i001' -Result $result10 -Fact $factB3 -CurrentDigest ([string](& git -C $repoB3 rev-parse 'HEAD^{tree}')) -FeatureId $feature10 -IterationNumber '001'
        }
        Assert-True ([string]$envelopeB3.reason -ceq 'reviewed-digest-not-parent-state') ("the finalization is refused: the reviewed digest lacks the source file '.specrew\evil.json' (reason: {0})" -f $envelopeB3.reason)

        # The review campaign's verification support (review-campaign-orchestrator.ps1) lists the machinery files of the
        # pinned commit from a git tree listing, then restores them into the verification copy and deletes them after.
        # It rewrote each listed path's '\' to '/' and trimmed it, passed the rewritten path to `git restore`, and
        # resolved each delete through Join-Path, which also turns '\' into '/' off Windows: a tracked 'm/x\y' was
        # restored and deleted as 'm/x/y' - a different file. Here 'm' is the machinery folder, 'm/x\y' is its tracked
        # file (absent from the copy, as stripped machinery is), and 'm/x/y' is an untracked sentinel beside it that
        # neither the restore nor the delete may touch.
        Write-Host 'Case B4: the verification support restores and deletes the machinery file git named, and nothing beside it'
        $repoB4 = New-SweepRepo 'gB4'
        Write-SweepFile $repoB4 'src/plain.ps1' "Write-Output 1`n"
        [IO.Directory]::CreateDirectory($repoB4 + '/m') | Out-Null
        [IO.File]::WriteAllText($repoB4 + '/m/x\y', "tracked machinery`n", [Text.UTF8Encoding]::new($false))
        $commitB4 = Save-SweepCommit $repoB4 'machinery m/x\y'
        [IO.File]::Delete($repoB4 + '/m/x\y')
        [IO.Directory]::CreateDirectory($repoB4 + '/m/x') | Out-Null
        $sentinelB4 = $repoB4 + '/m/x/y'
        [IO.File]::WriteAllText($sentinelB4, "sentinel - not machinery`n", [Text.UTF8Encoding]::new($false))
        $frozenB4 = @('m')
        $snapshotB4 = [pscustomobject]@{
            snapshot_path = $repoB4; origin_head_before = $commitB4; machinery_paths = $frozenB4
            machinery_paths_sha256 = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes(($frozenB4 -join "`n")))).ToLowerInvariant()
        }
        $manifestB4 = $null; $addErrorB4 = ''
        try { $manifestB4 = Add-ReviewCampaignVerificationSupport -Snapshot $snapshotB4 } catch { $addErrorB4 = $_.Exception.Message }
        Assert-True ([string]::IsNullOrEmpty($addErrorB4)) ("the support is restored without error (error: {0})" -f $addErrorB4)
        Assert-True ($null -ne $manifestB4 -and @($manifestB4.files).Count -eq 1 -and [string]@($manifestB4.files)[0] -ceq 'm/x\y') ("the support manifest names 'm/x\y' as git gave it (files: {0})" -f $(if ($null -ne $manifestB4) { @($manifestB4.files) -join ' | ' } else { 'none' }))
        Assert-True ([IO.File]::Exists($repoB4 + '/m/x\y') -and [IO.File]::ReadAllText($repoB4 + '/m/x\y') -ceq "tracked machinery`n") "the restore wrote 'm/x\y' with its committed bytes"
        Assert-True ([IO.File]::Exists($sentinelB4) -and [IO.File]::ReadAllText($sentinelB4) -ceq "sentinel - not machinery`n") "the restore left the sentinel 'm/x/y' untouched"
        if ($null -ne $manifestB4) {
            $removeErrorB4 = ''
            try { Remove-ReviewCampaignVerificationSupport -SnapshotPath $repoB4 -Manifest $manifestB4 } catch { $removeErrorB4 = $_.Exception.Message }
            Assert-True ([string]::IsNullOrEmpty($removeErrorB4) -and -not [IO.File]::Exists($repoB4 + '/m/x\y')) ("the cleanup deleted 'm/x\y' (error: {0})" -f $removeErrorB4)
            Assert-True ([IO.File]::Exists($sentinelB4) -and [IO.File]::ReadAllText($sentinelB4) -ceq "sentinel - not machinery`n") "the cleanup left the sentinel 'm/x/y' in place, bytes unchanged"
        }
        # Containment: nothing outside the verification copy was written or deleted.
        $outsideB4 = Join-Path $work 'outside-b4.txt'
        Assert-True (-not [IO.File]::Exists($outsideB4) -and [IO.Directory]::Exists($repoB4 + '/src')) 'containment: the work stayed inside the verification copy'
    }

    # D, the shared single-value reader. `git rev-parse --show-toplevel` / `--show-prefix` / `--git-path` print one raw
    # value, never quoted - but read through PowerShell's native pipe it is decoded by the console's code page, so a
    # project under a non-ASCII folder came back misspelled on a console that is not UTF-8, and the .Trim() each site
    # added cut a folder name's leading or trailing space. Invoke-SpecrewGitValue runs git in its own process, decodes
    # UTF-8, and strips only the final newline.
    Write-Host 'Case D1: the shared single-value reader returns git''s value exactly, on any console'
    $rootD1 = Join-Path $work (' lead ' + $script:Cafe)
    [IO.Directory]::CreateDirectory($rootD1) | Out-Null
    foreach ($a in @(@('init', '--quiet', '-b', 'main'), @('config', 'user.email', 'test@example.com'), @('config', 'user.name', 'Test'))) { $null = & git -C $rootD1 @a 2>&1 }
    $subD1 = Join-Path $rootD1 ' sub'
    [IO.Directory]::CreateDirectory($subD1) | Out-Null
    $expectedTopD1 = ([IO.Path]::GetFullPath($rootD1)).Replace('\', '/')
    $topD1 = $null; $prefixD1 = $null; $rootPrefixD1 = $null; $outsideD1 = $null
    try {
        $topD1 = Invoke-SpecrewGitValue -ProjectRoot $subD1 -Arguments @('rev-parse', '--show-toplevel')
        $prefixD1 = Invoke-SpecrewGitValue -ProjectRoot $subD1 -Arguments @('rev-parse', '--show-prefix')
        $rootPrefixD1 = Invoke-SpecrewGitValue -ProjectRoot $rootD1 -Arguments @('rev-parse', '--show-prefix')
        $notRepoD1 = Join-Path $work 'not-a-repo-d1'
        [IO.Directory]::CreateDirectory($notRepoD1) | Out-Null
        $outsideD1 = Invoke-SpecrewGitValue -ProjectRoot $notRepoD1 -Arguments @('rev-parse', '--show-toplevel')
    }
    catch { Write-Host ("reader threw: {0}" -f $_.Exception.Message) }
    Assert-True ($null -ne $topD1 -and [bool]$topD1.Ok -and [string]$topD1.Value -ceq $expectedTopD1) ("--show-toplevel is the repository's path exactly, leading space and all (expected [{0}]; got [{1}])" -f $expectedTopD1, $(if ($null -ne $topD1) { $topD1.Value } else { 'none' }))
    Assert-True ($null -ne $prefixD1 -and [bool]$prefixD1.Ok -and [string]$prefixD1.Value -ceq ' sub/') ("--show-prefix keeps the subfolder's leading space: [ sub/] (got [{0}])" -f $(if ($null -ne $prefixD1) { $prefixD1.Value } else { 'none' }))
    Assert-True ($null -ne $rootPrefixD1 -and [bool]$rootPrefixD1.Ok -and [string]$rootPrefixD1.Value -ceq '') ("at the root, --show-prefix is empty: only the final newline is stripped (got [{0}])" -f $(if ($null -ne $rootPrefixD1) { $rootPrefixD1.Value } else { 'none' }))
    Assert-True ($null -ne $outsideD1 -and -not [bool]$outsideD1.Ok -and [int]$outsideD1.ExitCode -eq 128) ("outside a repository the reader is not Ok and returns git's exit code 128 (got: {0}/{1})" -f $(if ($null -ne $outsideD1) { $outsideD1.Ok } else { 'none' }), $(if ($null -ne $outsideD1) { $outsideD1.ExitCode } else { 'none' }))
    $childD1 = Join-Path $work 'value-child.ps1'
    [IO.File]::WriteAllText($childD1, @'
param([string]$Reader, [string]$Dir)
$ErrorActionPreference = 'Stop'
try { [Text.Encoding]::RegisterProvider([Text.CodePagesEncodingProvider]::Instance) } catch { $null = $_ }
[Console]::OutputEncoding = [Text.Encoding]::GetEncoding(437)
$global:OutputEncoding = [Text.Encoding]::GetEncoding(437)
. $Reader
$run = Invoke-SpecrewGitValue -ProjectRoot $Dir -Arguments @('rev-parse', '--show-toplevel')
[ordered]@{ CodePage = [Console]::OutputEncoding.CodePage; Ok = [bool]$run.Ok; Hex = [Convert]::ToHexString([Text.Encoding]::UTF8.GetBytes([string]$run.Value)) } | ConvertTo-Json -Compress
'@, [Text.UTF8Encoding]::new($false))
    $childOutD1 = @(& pwsh -NoProfile -File $childD1 -Reader (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/git-status-entries.ps1') -Dir $subD1 2>&1 | ForEach-Object { [string]$_ })
    $resultD1 = $null
    try { $resultD1 = ($childOutD1 | Where-Object { $_ -match '^\{"CodePage"' } | Select-Object -Last 1) | ConvertFrom-Json } catch { $null = $_ }
    $childValueD1 = if ($null -ne $resultD1) { [Text.Encoding]::UTF8.GetString([Convert]::FromHexString([string]$resultD1.Hex)) } else { '' }
    Assert-True ($null -ne $resultD1 -and [int]$resultD1.CodePage -eq 437 -and [bool]$resultD1.Ok -and $childValueD1 -ceq $expectedTopD1) ("on a code page 437 console, --show-toplevel is the repository's path exactly (expected [{0}]; got [{1}]; child: {2})" -f $expectedTopD1, $childValueD1, ($childOutD1 -join ' | '))

    # D, end to end: the turn snapshot (conformance-turn-delta.ps1 Get-SpecrewTurnSnapshot, the Stop provider's record of
    # what a turn changed) read the project's prefix with `git rev-parse --show-prefix` through PowerShell's native pipe
    # and trimmed it. A project in a subfolder named ' lead café' lost the prefix's leading space (any console) and, on a
    # console whose code page is not UTF-8, its 'é' too, so no changed path matched the prefix and every file was recorded
    # under the wrong path - its fingerprint read from a file that does not exist.
    Write-Host 'Case D2: the turn snapshot records a project''s files by their own paths, under any folder name, on any console'
    $repoD2 = New-SweepRepo 'gD2'
    $projectD2 = Join-Path $repoD2 (' lead ' + $script:Cafe)
    Write-SweepFile $projectD2 'README.md'
    $null = Save-SweepCommit $repoD2 'base'
    Write-SweepFile $projectD2 'notes.md' "# Notes`n"
    $childD2 = Join-Path $work 'turn-child.ps1'
    [IO.File]::WriteAllText($childD2, @'
param([string]$Delta, [string]$Project, [int]$CodePage)
$ErrorActionPreference = 'Stop'
if ($CodePage -gt 0) {
    try { [Text.Encoding]::RegisterProvider([Text.CodePagesEncodingProvider]::Instance) } catch { $null = $_ }
    [Console]::OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
    $global:OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
}
Remove-Item Env:SPECREW_HOOK_GIT_SNAPSHOT -ErrorAction SilentlyContinue
. $Delta
$snap = Get-SpecrewTurnSnapshot -ProjectRoot $Project
[ordered]@{ CodePage = [Console]::OutputEncoding.CodePage; Available = [bool]$snap.available; Hex = @(@($snap.entries) | ForEach-Object { [Convert]::ToHexString([Text.Encoding]::UTF8.GetBytes([string]$_.path)) }) } | ConvertTo-Json -Compress
'@, [Text.UTF8Encoding]::new($false))
    foreach ($pageD2 in @(0, 437)) {
        $outD2 = @(& pwsh -NoProfile -File $childD2 -Delta (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/conformance-turn-delta.ps1') -Project $projectD2 -CodePage $pageD2 2>&1 | ForEach-Object { [string]$_ })
        $resultD2 = $null
        try { $resultD2 = ($outD2 | Where-Object { $_ -match '^\{"CodePage"' } | Select-Object -Last 1) | ConvertFrom-Json } catch { $null = $_ }
        $pathsD2 = @(if ($null -ne $resultD2) { @($resultD2.Hex) | ForEach-Object { [Text.Encoding]::UTF8.GetString([Convert]::FromHexString([string]$_)) } })
        $label = if ($pageD2 -eq 437) { 'on a code page 437 console' } else { 'on this console' }
        Assert-True ($null -ne $resultD2 -and [bool]$resultD2.Available -and 'notes.md' -cin $pathsD2) ("{0}, the turn snapshot records 'notes.md' by its path inside the project (got: {1}; child: {2})" -f $label, (($pathsD2 | ForEach-Object { "[$_]" }) -join ' | '), $(if ($null -eq $resultD2) { $outD2 -join ' | ' } else { 'ok' }))
    }

    # D, the hook dispatcher: its one git snapshot per hook run (New-DispatcherHookGitSnapshot) read the work-tree flag,
    # the prefix and the branch with one `git rev-parse` through PowerShell's native pipe and trimmed each, so every
    # provider that took the snapshot's prefix got ' lead café/' without its leading space (and, on a console whose code
    # page is not UTF-8, without its 'é').
    Write-Host 'Case D3: the hook dispatcher''s snapshot carries the project''s prefix as git gave it, on any console'
    $childD3 = Join-Path $work 'dispatcher-child.ps1'
    [IO.File]::WriteAllText($childD3, @'
param([string]$Dispatcher, [string]$Reader, [string]$Project, [int]$CodePage)
$ErrorActionPreference = 'Stop'
if ($CodePage -gt 0) {
    try { [Text.Encoding]::RegisterProvider([Text.CodePagesEncodingProvider]::Instance) } catch { $null = $_ }
    [Console]::OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
    $global:OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
}
$ast = [Management.Automation.Language.Parser]::ParseFile($Dispatcher, [ref]$null, [ref]$null)
$writer = $ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'New-DispatcherHookGitSnapshot' }, $true)
. ([scriptblock]::Create($writer.Extent.Text))
$file = New-DispatcherHookGitSnapshot -ProjectRoot $Project -StatusReaderPath $Reader
$snap = if ($file -and [IO.File]::Exists($file)) { [IO.File]::ReadAllText($file, [Text.UTF8Encoding]::new($false)) | ConvertFrom-Json } else { $null }
if ($file -and [IO.File]::Exists($file)) { [IO.File]::Delete($file) }
[ordered]@{ Written = ($null -ne $snap); Ok = [bool]$(if ($snap) { $snap.rev_parse_ok }); Prefix = $(if ($snap) { [Convert]::ToHexString([Text.Encoding]::UTF8.GetBytes([string]$snap.prefix)) } else { '' }); Branch = $(if ($snap) { [string]$snap.branch } else { '' }) } | ConvertTo-Json -Compress
'@, [Text.UTF8Encoding]::new($false))
    # D, the bootstrap side: the session delta (ProjectMetadataAccessor.ps1 Get-SpecrewSessionDelta, orientation's and
    # the handover's list of uncommitted files) strips the project's prefix from each path git gave. Get-SpecrewGitScanScope
    # trimmed that prefix, whether it came from the hook snapshot or from its own `git rev-parse --show-prefix` through
    # PowerShell's native pipe, so in a project under ' lead café' no path matched and every file was listed under the
    # subfolder's name.
    Write-Host 'Case D4: the session delta lists a project''s uncommitted files by their own paths, with or without the hook snapshot, on any console'
    $childD4 = Join-Path $work 'delta-child.ps1'
    [IO.File]::WriteAllText($childD4, @'
param([string]$Accessor, [string]$Project, [int]$CodePage, [string]$SnapshotPrefixHex)
$ErrorActionPreference = 'Stop'
if ($CodePage -gt 0) {
    try { [Text.Encoding]::RegisterProvider([Text.CodePagesEncodingProvider]::Instance) } catch { $null = $_ }
    [Console]::OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
    $global:OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
}
Remove-Item Env:SPECREW_HOOK_GIT_SNAPSHOT -ErrorAction SilentlyContinue
$snapFile = $null
if (-not [string]::IsNullOrEmpty($SnapshotPrefixHex)) {
    $prefix = [Text.Encoding]::UTF8.GetString([Convert]::FromHexString($SnapshotPrefixHex))
    $snapFile = [IO.Path]::Combine([IO.Path]::GetTempPath(), 'f207-d4-snap-' + [guid]::NewGuid().ToString('N') + '.json')
    $snap = [ordered]@{ schema = '2'; project_root = [IO.Path]::GetFullPath($Project).TrimEnd([char]'\', [char]'/'); rev_parse_ok = $true; inside = 'true'; prefix = $prefix; branch = 'main'; head_ok = $true; head = 'h'; head_short = 'h'; subject = 's'; status_ok = $true; status_entries = @([ordered]@{ status = '??'; path = $prefix + 'notes.md'; source = $null }); status_warning = '' }
    [IO.File]::WriteAllText($snapFile, ($snap | ConvertTo-Json -Depth 5), [Text.UTF8Encoding]::new($false))
    $env:SPECREW_HOOK_GIT_SNAPSHOT = $snapFile
    $env:SPECREW_HOOK_GIT_SNAPSHOT_SHA256 = ([Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData([IO.File]::ReadAllBytes($snapFile)))).ToLowerInvariant()
}
try {
    . $Accessor
    $delta = Get-SpecrewSessionDelta -ProjectRoot $Project
    [ordered]@{ Files = @(@($delta.user_files) | ForEach-Object { [Convert]::ToHexString([Text.Encoding]::UTF8.GetBytes([string]$_)) }) } | ConvertTo-Json -Compress
}
finally { if ($snapFile -and [IO.File]::Exists($snapFile)) { [IO.File]::Delete($snapFile) } }
'@, [Text.UTF8Encoding]::new($false))
    $prefixHexD4 = [Convert]::ToHexString([Text.Encoding]::UTF8.GetBytes(' lead ' + $script:Cafe + '/'))
    foreach ($modeD4 in @('', $prefixHexD4)) {
        foreach ($pageD4 in @(0, 437)) {
            $outD4 = @(& pwsh -NoProfile -File $childD4 -Accessor (Join-Path $repoRoot 'scripts/internal/bootstrap/ProjectMetadataAccessor.ps1') -Project $projectD2 -CodePage $pageD4 -SnapshotPrefixHex $modeD4 2>&1 | ForEach-Object { [string]$_ })
            $resultD4 = $null
            try { $resultD4 = ($outD4 | Where-Object { $_ -match '^\{"Files"' } | Select-Object -Last 1) | ConvertFrom-Json } catch { $null = $_ }
            $filesD4 = @(if ($null -ne $resultD4) { @($resultD4.Files) | ForEach-Object { [Text.Encoding]::UTF8.GetString([Convert]::FromHexString([string]$_)) } })
            $label = '{0}, {1}' -f $(if ($modeD4) { 'from the hook snapshot' } else { 'reading git itself' }), $(if ($pageD4 -eq 437) { 'on a code page 437 console' } else { 'on this console' })
            Assert-True ($null -ne $resultD4 -and 'notes.md' -cin $filesD4) ("{0}, the session delta lists 'notes.md' by its path inside the project (got: {1}; child: {2})" -f $label, (($filesD4 | ForEach-Object { "[$_]" }) -join ' | '), $(if ($null -eq $resultD4) { $outD4 -join ' | ' } else { 'ok' }))
        }
    }

    # D, the validator's scope: Get-SpecrewLocalScopeBaseRef (shared-governance.ps1) scopes validation to the changed
    # iterations only when the project IS its repository's top level, and read that top level with `git rev-parse
    # --show-toplevel` through PowerShell's native pipe. On a console whose code page is not UTF-8 a repository in a
    # folder named 'café' came back as 'caf├⌐', Resolve-Path failed, and validation silently widened to the whole
    # repository.
    Write-Host 'Case D5: the validator scopes a repository in a folder named café to its base ref, on any console'
    $repoD5 = Join-Path $work ('top-' + $script:Cafe)
    [IO.Directory]::CreateDirectory($repoD5) | Out-Null
    $null = & git -C $repoD5 init --quiet 2>&1
    $null = & git -C $repoD5 config user.email 'test@example.com'
    $null = & git -C $repoD5 config user.name 'Test'
    Write-SweepFile $repoD5 'README.md'
    $null = & git -C $repoD5 add -A 2>&1
    $null = & git -C $repoD5 commit --quiet -m base 2>&1
    $baseD5 = ([string](& git -C $repoD5 rev-parse HEAD)).Trim()
    $childD5 = Join-Path $work 'scope-child.ps1'
    [IO.File]::WriteAllText($childD5, @'
param([string]$Governance, [string]$Project, [int]$CodePage, [string]$Base)
$ErrorActionPreference = 'Stop'
if ($CodePage -gt 0) {
    try { [Text.Encoding]::RegisterProvider([Text.CodePagesEncodingProvider]::Instance) } catch { $null = $_ }
    [Console]::OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
    $global:OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
}
Remove-Item Env:GITHUB_BASE_REF -ErrorAction SilentlyContinue
$env:SPECREW_SCOPE_BASE_REF = $Base
. $Governance
$ref = Get-SpecrewLocalScopeBaseRef -ProjectRoot $Project
[ordered]@{ Ref = [string]$ref } | ConvertTo-Json -Compress
'@, [Text.UTF8Encoding]::new($false))
    foreach ($pageD5 in @(0, 437)) {
        $outD5 = @(& pwsh -NoProfile -File $childD5 -Governance (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1') -Project $repoD5 -CodePage $pageD5 -Base $baseD5 2>&1 | ForEach-Object { [string]$_ })
        $resultD5 = $null
        try { $resultD5 = ($outD5 | Where-Object { $_ -match '^\{"Ref"' } | Select-Object -Last 1) | ConvertFrom-Json } catch { $null = $_ }
        $label = if ($pageD5 -eq 437) { 'on a code page 437 console' } else { 'on this console' }
        Assert-True ($null -ne $resultD5 -and [string]$resultD5.Ref -ceq $baseD5) ("{0}, the validator scopes the repository in 'top-café' to its base ref (got: [{1}]; child: {2})" -f $label, $(if ($resultD5) { $resultD5.Ref }), $(if ($null -eq $resultD5) { $outD5 -join ' | ' } else { 'ok' }))
    }

    # D, the co-review identity: Get-ContinuousCoReviewWorktreeIdentity (co-review-service.ps1, the checkpoint identity's
    # fallback when the digest fails) names the reviewed subtree by HEAD:<prefix>. It trimmed the prefix ' lead café/'
    # to 'lead café', and read the top level through PowerShell's native pipe, so for a project in that folder no tree
    # was found and the identity was empty.
    Write-Host 'Case D6: the co-review worktree identity is the project''s own subtree, under any folder name, on any console'
    $wantD6 = ([string](& git -C $projectD2 rev-parse 'HEAD:./' 2>$null)).Trim()
    $childD6 = Join-Path $work 'identity-child.ps1'
    [IO.File]::WriteAllText($childD6, @'
param([string]$Service, [string]$Project, [int]$CodePage)
$ErrorActionPreference = 'Stop'
if ($CodePage -gt 0) {
    try { [Text.Encoding]::RegisterProvider([Text.CodePagesEncodingProvider]::Instance) } catch { $null = $_ }
    [Console]::OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
    $global:OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
}
. $Service
[ordered]@{ Tree = [string](Get-ContinuousCoReviewWorktreeIdentity -RepoRoot $Project) } | ConvertTo-Json -Compress
'@, [Text.UTF8Encoding]::new($false))
    foreach ($pageD6 in @(0, 437)) {
        $outD6 = @(& pwsh -NoProfile -File $childD6 -Service (Join-Path $repoRoot 'scripts/internal/continuous-co-review/co-review-service.ps1') -Project $projectD2 -CodePage $pageD6 2>&1 | ForEach-Object { [string]$_ })
        $resultD6 = $null
        try { $resultD6 = ($outD6 | Where-Object { $_ -match '^\{"Tree"' } | Select-Object -Last 1) | ConvertFrom-Json } catch { $null = $_ }
        $label = if ($pageD6 -eq 437) { 'on a code page 437 console' } else { 'on this console' }
        Assert-True ($wantD6 -match '^[0-9a-f]{40,64}$' -and $null -ne $resultD6 -and [string]$resultD6.Tree -ceq $wantD6) ("{0}, the co-review worktree identity is the tree of ' lead café' [{1}] (got: [{2}]; child: {3})" -f $label, $wantD6, $(if ($resultD6) { $resultD6.Tree }), $(if ($null -eq $resultD6) { ($outD6 | Select-Object -Last 3) -join ' | ' } else { 'ok' }))
    }

    # D, the reviewer's worktree: New-ContinuousCoReviewStrippedWorktree (worktree-reviewer.ps1) materializes the reviewed
    # subtree from <source>:<prefix> in the repository's top level. It read both through PowerShell's native pipe and
    # trimmed the prefix, so for a project in ' lead café' the tree was never found and git archive failed - no review.
    Write-Host 'Case D7: the reviewer''s worktree is materialized from the project''s own subtree, under any folder name, on any console'
    $childD7 = Join-Path $work 'stripped-child.ps1'
    [IO.File]::WriteAllText($childD7, @'
param([string]$Loader, [string]$Project, [int]$CodePage, [string]$Ephemeral)
$ErrorActionPreference = 'Stop'
if ($CodePage -gt 0) {
    try { [Text.Encoding]::RegisterProvider([Text.CodePagesEncodingProvider]::Instance) } catch { $null = $_ }
    [Console]::OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
    $global:OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
}
. $Loader
$tree = ''; $err = ''
try { $r = New-ContinuousCoReviewStrippedWorktree -RepoRoot $Project -BaselineRef 'HEAD' -EphemeralRoot $Ephemeral; $tree = [string]$r.tree_id } catch { $err = [string]$_.Exception.Message }
[ordered]@{ Tree = $tree; Error = $err } | ConvertTo-Json -Compress
'@, [Text.UTF8Encoding]::new($false))
    foreach ($pageD7 in @(0, 437)) {
        $ephemeralD7 = Join-Path $work ('eph-' + $pageD7)
        [IO.Directory]::CreateDirectory($ephemeralD7) | Out-Null
        $outD7 = @(& pwsh -NoProfile -File $childD7 -Loader (Join-Path $repoRoot 'scripts/internal/continuous-co-review/worktree-reviewer.ps1') -Project $projectD2 -CodePage $pageD7 -Ephemeral $ephemeralD7 2>&1 | ForEach-Object { [string]$_ })
        $resultD7 = $null
        try { $resultD7 = ($outD7 | Where-Object { $_ -match '^\{"Tree"' } | Select-Object -Last 1) | ConvertFrom-Json } catch { $null = $_ }
        $label = if ($pageD7 -eq 437) { 'on a code page 437 console' } else { 'on this console' }
        Assert-True ($null -ne $resultD7 -and [string]$resultD7.Tree -ceq $wantD6) ("{0}, the reviewer's worktree is materialized from the tree of ' lead café' [{1}] (got: [{2}]; error: [{3}]; child: {4})" -f $label, $wantD6, $(if ($resultD7) { $resultD7.Tree }), $(if ($resultD7) { $resultD7.Error }), $(if ($null -eq $resultD7) { ($outD7 | Select-Object -Last 3) -join ' | ' } else { 'ok' }))
    }

    # D, the checkpoint diff: Get-ContinuousCoReviewCheckpointDiff (checkpoint-diff-provider.ps1, what the co-reviewer is
    # given) scopes git diff to the project's subtree with the prefix git gave. Its own UTF-8 reader kept the 'é', but it
    # trimmed the prefix ' lead café/' to 'lead café', so the scope matched nothing and the co-reviewer saw no change.
    Write-Host 'Case D8: the checkpoint diff lists a changed file in a project under '' lead café'''
    $repoD8 = New-SweepRepo 'gD8'
    $projectD8 = Join-Path $repoD8 (' lead ' + $script:Cafe)
    Write-SweepFile $projectD8 'README.md' "one`n"
    $null = Save-SweepCommit $repoD8 'base'
    Write-SweepFile $projectD8 'README.md' "two`n"
    $childD8 = Join-Path $work 'checkpoint-child.ps1'
    [IO.File]::WriteAllText($childD8, @'
param([string]$Loader, [string]$Project, [int]$CodePage)
$ErrorActionPreference = 'Stop'
if ($CodePage -gt 0) {
    try { [Text.Encoding]::RegisterProvider([Text.CodePagesEncodingProvider]::Instance) } catch { $null = $_ }
    [Console]::OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
    $global:OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
}
. $Loader
$r = Get-ContinuousCoReviewCheckpointDiff -RepoRoot $Project -BaselineRef 'HEAD' -CheckpointId 'd8' -ExcludedPathPatterns @()
[ordered]@{ Status = [string]$r.status; Changed = @(@($r.changed_paths) | ForEach-Object { [Convert]::ToHexString([Text.Encoding]::UTF8.GetBytes([string]$_)) }) } | ConvertTo-Json -Compress
'@, [Text.UTF8Encoding]::new($false))
    foreach ($pageD8 in @(0, 437)) {
        $outD8 = @(& pwsh -NoProfile -File $childD8 -Loader (Join-Path $repoRoot 'scripts/internal/continuous-co-review/_load.ps1') -Project $projectD8 -CodePage $pageD8 2>&1 | ForEach-Object { [string]$_ })
        $resultD8 = $null
        try { $resultD8 = ($outD8 | Where-Object { $_ -match '^\{"Status"' } | Select-Object -Last 1) | ConvertFrom-Json } catch { $null = $_ }
        $changedD8 = @(if ($null -ne $resultD8) { @($resultD8.Changed) | ForEach-Object { [Text.Encoding]::UTF8.GetString([Convert]::FromHexString([string]$_)) } })
        $label = if ($pageD8 -eq 437) { 'on a code page 437 console' } else { 'on this console' }
        $wantD8 = ' lead ' + $script:Cafe + '/README.md'
        Assert-True ($null -ne $resultD8 -and $wantD8 -cin $changedD8) ("{0}, the checkpoint diff lists [{1}] (status: {2}; got: {3}; child: {4})" -f $label, $wantD8, $(if ($resultD8) { $resultD8.Status }), (($changedD8 | ForEach-Object { "[$_]" }) -join ' | '), $(if ($null -eq $resultD8) { ($outD8 | Select-Object -Last 3) -join ' | ' } else { 'ok' }))
    }

    # D, the review target: New-GitReviewTargetSnapshot (review-target-port.ps1, the campaign's snapshot of the code under
    # review) reads the top level and the prefix through its own UTF-8 reader but took the trimmed output, so for a project
    # in ' lead café' the snapshot looked for 'lead café' in the target worktree and refused
    # (review-target-snapshot-subtree-missing). The snapshot's linked worktree lives in this test's own scratch repository
    # and its own temp folder, and is removed through the port's own remover.
    Write-Host 'Case D9: the review target snapshot is taken of the project''s own subtree under '' lead café'''
    $childD9 = Join-Path $work 'target-child.ps1'
    [IO.File]::WriteAllText($childD9, @'
param([string]$Port, [string]$Project, [string]$External)
$ErrorActionPreference = 'Stop'
. $Port
$path = ''; $err = ''
try {
    $snap = New-GitReviewTargetSnapshot -OriginRepo $Project -RunId 'run-d9-sweep' -ExternalRoot $External
    $path = [string]$snap.snapshot_path
    $null = Remove-GitReviewTargetSnapshot -Snapshot $snap
}
catch { $err = [string]$_.Exception.Message }
[ordered]@{ Leaf = $(if ($path) { [Convert]::ToHexString([Text.Encoding]::UTF8.GetBytes([IO.Path]::GetFileName($path))) } else { '' }); Error = $err } | ConvertTo-Json -Compress
'@, [Text.UTF8Encoding]::new($false))
    $externalD9 = Join-Path $work 'targets-d9'
    $outD9 = @(& pwsh -NoProfile -File $childD9 -Port (Join-Path $repoRoot 'scripts/internal/continuous-co-review/review-target-port.ps1') -Project $projectD8 -External $externalD9 2>&1 | ForEach-Object { [string]$_ })
    $resultD9 = $null
    try { $resultD9 = ($outD9 | Where-Object { $_ -match '^\{"Leaf"' } | Select-Object -Last 1) | ConvertFrom-Json } catch { $null = $_ }
    $leafD9 = if ($null -ne $resultD9 -and -not [string]::IsNullOrEmpty([string]$resultD9.Leaf)) { [Text.Encoding]::UTF8.GetString([Convert]::FromHexString([string]$resultD9.Leaf)) } else { '' }
    Assert-True ($leafD9 -ceq (' lead ' + $script:Cafe)) ("the review target snapshot is the subtree [ lead {0}] (got: [{1}]; error: [{2}]; child: {3})" -f $script:Cafe, $leafD9, $(if ($resultD9) { $resultD9.Error }), $(if ($null -eq $resultD9) { ($outD9 | Select-Object -Last 3) -join ' | ' } else { 'ok' }))

    # D, the reviewer's process context: Write-ContinuousCoReviewProcessContext (worktree-reviewer.ps1) scrubs the origin's
    # absolute paths - the project root AND the repository's top level - out of the progress snapshots the reviewer reads.
    # It read the top level through PowerShell's native pipe, so on a console whose code page is not UTF-8 a repository in
    # a folder named 'top-café' was never scrubbed and its absolute path reached the reviewer.
    Write-Host 'Case D10: the reviewer''s process context scrubs the repository''s top level of a nested project, on any console'
    $repoD10 = Join-Path $work ('wr-top-' + $script:Cafe)
    [IO.Directory]::CreateDirectory($repoD10) | Out-Null
    $null = & git -C $repoD10 init --quiet 2>&1
    $projectD10 = Join-Path $repoD10 'proj'
    $topD10 = ([string](& git -C $repoD10 rev-parse --show-toplevel 2>$null))
    $topD10Text = [IO.Path]::GetFullPath($repoD10).Replace('\', '/')
    Write-SweepFile $projectD10 '.specify/feature.json' '{"feature_directory":"specs/001-x"}'
    Write-SweepFile $projectD10 'specs/001-x/tasks.md' ("- see " + $topD10Text + "/sibling.txt`n")
    $childD10 = Join-Path $work 'process-context-child.ps1'
    [IO.File]::WriteAllText($childD10, @'
param([string]$Reviewer, [string]$Project, [int]$CodePage, [string]$ReviewDir)
$ErrorActionPreference = 'Stop'
if ($CodePage -gt 0) {
    try { [Text.Encoding]::RegisterProvider([Text.CodePagesEncodingProvider]::Instance) } catch { $null = $_ }
    [Console]::OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
    $global:OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
}
. $Reviewer
Write-ContinuousCoReviewProcessContext -RepoRoot $Project -ReviewDir $ReviewDir
$copy = [IO.Path]::Combine($ReviewDir, 'process', 'tasks.md')
[ordered]@{ Tasks = $(if ([IO.File]::Exists($copy)) { [Convert]::ToHexString([IO.File]::ReadAllBytes($copy)) } else { '' }) } | ConvertTo-Json -Compress
'@, [Text.UTF8Encoding]::new($false))
    foreach ($pageD10 in @(0, 437)) {
        $reviewD10 = Join-Path $work ('review-d10-' + $pageD10)
        $outD10 = @(& pwsh -NoProfile -File $childD10 -Reviewer (Join-Path $repoRoot 'scripts/internal/continuous-co-review/worktree-reviewer.ps1') -Project $projectD10 -CodePage $pageD10 -ReviewDir $reviewD10 2>&1 | ForEach-Object { [string]$_ })
        $resultD10 = $null
        try { $resultD10 = ($outD10 | Where-Object { $_ -match '^\{"Tasks"' } | Select-Object -Last 1) | ConvertFrom-Json } catch { $null = $_ }
        $copyD10 = if ($null -ne $resultD10 -and -not [string]::IsNullOrEmpty([string]$resultD10.Tasks)) { [Text.Encoding]::UTF8.GetString([Convert]::FromHexString([string]$resultD10.Tasks)) } else { '' }
        $label = if ($pageD10 -eq 437) { 'on a code page 437 console' } else { 'on this console' }
        Assert-True ($copyD10 -like '*<project>/sibling.txt*' -and $copyD10.IndexOf($topD10Text, [StringComparison]::OrdinalIgnoreCase) -lt 0) ("{0}, the reviewer's copy of tasks.md names the repository's top level as <project> (got: [{1}]; git top: [{2}]; child: {3})" -f $label, $copyD10.Trim(), $topD10, $(if ($null -eq $resultD10) { ($outD10 | Select-Object -Last 3) -join ' | ' } else { 'ok' }))
    }

    # D, the review orchestrator: Resolve-ContinuousCoReviewWorktreeBaseline (worktree-review-orchestrator.ps1) resolves the
    # review baseline from the repository's top level, read through PowerShell's native pipe; on a console whose code page
    # is not UTF-8 a repository in a folder named 'top-café' resolved no trunk and the review refused to start. The
    # containment monitor's origin roots (the same file, inside the review run) read the top level the same way; that
    # read is pinned structurally, since it runs only inside a full review.
    Write-Host 'Case D11: the review orchestrator resolves the baseline of a repository in a folder named café, on any console'
    $childD11 = Join-Path $work 'baseline-child.ps1'
    [IO.File]::WriteAllText($childD11, @'
param([string]$Orchestrator, [string]$Project, [int]$CodePage)
$ErrorActionPreference = 'Stop'
if ($CodePage -gt 0) {
    try { [Text.Encoding]::RegisterProvider([Text.CodePagesEncodingProvider]::Instance) } catch { $null = $_ }
    [Console]::OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
    $global:OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
}
. $Orchestrator
$baseline = $null; $err = ''
try { $baseline = Resolve-ContinuousCoReviewWorktreeBaseline -RepoRoot $Project } catch { $err = [string]$_.Exception.Message }
[ordered]@{ Baseline = [string]$baseline; Error = $err } | ConvertTo-Json -Compress
'@, [Text.UTF8Encoding]::new($false))
    foreach ($pageD11 in @(0, 437)) {
        $outD11 = @(& pwsh -NoProfile -File $childD11 -Orchestrator (Join-Path $repoRoot 'scripts/internal/continuous-co-review/worktree-review-orchestrator.ps1') -Project $repoD5 -CodePage $pageD11 2>&1 | ForEach-Object { [string]$_ })
        $resultD11 = $null
        try { $resultD11 = ($outD11 | Where-Object { $_ -match '^\{"Baseline"' } | Select-Object -Last 1) | ConvertFrom-Json } catch { $null = $_ }
        $label = if ($pageD11 -eq 437) { 'on a code page 437 console' } else { 'on this console' }
        Assert-True ($null -ne $resultD11 -and [string]::IsNullOrEmpty([string]$resultD11.Error) -and -not [string]::IsNullOrEmpty([string]$resultD11.Baseline)) ("{0}, the review baseline of the repository in 'top-café' resolves (got: [{1}]; error: [{2}]; child: {3})" -f $label, $(if ($resultD11) { $resultD11.Baseline }), $(if ($resultD11) { $resultD11.Error }), $(if ($null -eq $resultD11) { ($outD11 | Select-Object -Last 3) -join ' | ' } else { 'ok' }))
    }
    $orchestratorSource = [IO.File]::ReadAllText((Join-Path $repoRoot 'scripts/internal/continuous-co-review/worktree-review-orchestrator.ps1'))
    $containmentLine = @($orchestratorSource -split "`r?`n" | Where-Object { $_ -match '\$containmentOriginRoots \+=' })
    $nativeContainment = @($containmentLine | Where-Object { $_.Contains('& git -C $RepoRoot rev-parse --show-toplevel') })
    Assert-True (@($containmentLine | Where-Object { $_.Contains('Invoke-SpecrewGitValue') }).Count -ge 1 -and @($nativeContainment | Where-Object { $_.TrimStart() -notmatch '^else\s*\{' }).Count -eq 0) ("the containment monitor's origin roots read the top level through the shared single-value reader, the native pipe only as the reader-missing fallback (lines: {0})" -f (($containmentLine | ForEach-Object { $_.Trim() }) -join ' | '))

    # D, the implementer evidence: Copy-ContinuousCoReviewImplementerEvidence (test-evidence-recorder.ps1) scrubs the
    # origin's absolute paths - the project root AND the repository's top level - from the evidence copy the reviewer
    # reads. It read the top level through PowerShell's native pipe, so on a console whose code page is not UTF-8 a
    # repository folder named 'ev-top-café' was never scrubbed and its absolute path reached the reviewer.
    Write-Host 'Case D12: the implementer evidence copy scrubs the repository''s top level of a nested project, on any console'
    $repoD12 = Join-Path $work ('ev-top-' + $script:Cafe)
    [IO.Directory]::CreateDirectory($repoD12) | Out-Null
    $null = & git -C $repoD12 init --quiet 2>&1
    $null = & git -C $repoD12 config user.email 'test@example.com'
    $null = & git -C $repoD12 config user.name 'Test'
    $projectD12 = Join-Path $repoD12 'proj'
    Write-SweepFile $projectD12 'README.md'
    $null = & git -C $repoD12 add -A 2>&1
    $null = & git -C $repoD12 commit --quiet -m base 2>&1
    $topD12Text = [IO.Path]::GetFullPath($repoD12).Replace('\', '/')
    $childD12 = Join-Path $work 'evidence-child.ps1'
    [IO.File]::WriteAllText($childD12, @'
param([string]$Loader, [string]$Project, [int]$CodePage, [string]$Top, [string]$Out)
$ErrorActionPreference = 'Stop'
if ($CodePage -gt 0) {
    try { [Text.Encoding]::RegisterProvider([Text.CodePagesEncodingProvider]::Instance) } catch { $null = $_ }
    [Console]::OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
    $global:OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
}
. $Loader
$record = Write-ContinuousCoReviewTestEvidence -RepoRoot $Project -Suite 'sweep' -Passed 1 -ExitCode 0 -Command ('pwsh -File ' + $Top + '/sibling/run.ps1')
$copied = $false
if ($null -ne $record) { $copied = Copy-ContinuousCoReviewImplementerEvidence -RepoRoot $Project -OutputPath $Out -DigestTreeId ([string]$record.reviewed_digest_tree_id) }
[ordered]@{ Copied = [bool]$copied; Text = $(if ([IO.File]::Exists($Out)) { [Convert]::ToHexString([IO.File]::ReadAllBytes($Out)) } else { '' }) } | ConvertTo-Json -Compress
'@, [Text.UTF8Encoding]::new($false))
    foreach ($pageD12 in @(0, 437)) {
        $outFileD12 = Join-Path $work ('evidence-d12-' + $pageD12 + '.json')
        $outD12 = @(& pwsh -NoProfile -File $childD12 -Loader (Join-Path $repoRoot 'scripts/internal/continuous-co-review/_load.ps1') -Project $projectD12 -CodePage $pageD12 -Top $topD12Text -Out $outFileD12 2>&1 | ForEach-Object { [string]$_ })
        $resultD12 = $null
        try { $resultD12 = ($outD12 | Where-Object { $_ -match '^\{"Copied"' } | Select-Object -Last 1) | ConvertFrom-Json } catch { $null = $_ }
        $textD12 = if ($null -ne $resultD12 -and -not [string]::IsNullOrEmpty([string]$resultD12.Text)) { [Text.Encoding]::UTF8.GetString([Convert]::FromHexString([string]$resultD12.Text)) } else { '' }
        $label = if ($pageD12 -eq 437) { 'on a code page 437 console' } else { 'on this console' }
        Assert-True ($null -ne $resultD12 -and [bool]$resultD12.Copied -and $textD12 -like '*<project>/sibling/run.ps1*' -and $textD12.IndexOf($topD12Text, [StringComparison]::OrdinalIgnoreCase) -lt 0) ("{0}, the reviewer's evidence copy names the repository's top level as <project> (copied: {1}; command in copy: [{2}]; child: {3})" -f $label, $(if ($resultD12) { $resultD12.Copied }), ([regex]::Match($textD12, '"command":\s*"([^"]*)"').Groups[1].Value), $(if ($null -eq $resultD12) { ($outD12 | Select-Object -Last 3) -join ' | ' } else { 'ok' }))
    }

    # D, the review campaign's target root: Resolve-ReviewCampaignTargetExternalRoot (review-campaign-orchestrator.ps1)
    # refuses a requested target root inside the origin repository. It took the top level from its reader's TRIMMED
    # output, so on Linux a repository in a folder whose name ends in a space was taken to be the sibling folder without
    # it, and a target root inside the repository passed the containment check. (Windows cannot create such a folder.)
    if (-not $IsWindows) {
        Write-Host 'Case D13: the campaign refuses a target root inside a repository whose folder name ends in a space'
        $repoD13 = Join-Path $work 'trail-top '
        [IO.Directory]::CreateDirectory($repoD13) | Out-Null
        $null = & git -C $repoD13 init --quiet 2>&1
        $null = & git -C $repoD13 config user.email 'test@example.com'
        $null = & git -C $repoD13 config user.name 'Test'
        Write-SweepFile $repoD13 'README.md'
        $null = & git -C $repoD13 add -A 2>&1
        $null = & git -C $repoD13 commit --quiet -m base 2>&1
        $childD13 = Join-Path $work 'campaign-root-child.ps1'
        [IO.File]::WriteAllText($childD13, @'
param([string]$Orchestrator, [string]$Project, [string]$Requested)
$ErrorActionPreference = 'Stop'
. $Orchestrator
$result = ''; $err = ''
try { $result = [string](Resolve-ReviewCampaignTargetExternalRoot -RepoRoot $Project -RequestedRoot $Requested) } catch { $err = [string]$_.Exception.Message }
[ordered]@{ Result = $result; Error = $err } | ConvertTo-Json -Compress
'@, [Text.UTF8Encoding]::new($false))
        $outD13 = @(& pwsh -NoProfile -File $childD13 -Orchestrator (Join-Path $repoRoot 'scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1') -Project $repoD13 -Requested ($repoD13 + '/targets') 2>&1 | ForEach-Object { [string]$_ })
        $resultD13 = $null
        try { $resultD13 = ($outD13 | Where-Object { $_ -match '^\{"Result"' } | Select-Object -Last 1) | ConvertFrom-Json } catch { $null = $_ }
        Assert-True ($null -ne $resultD13 -and [string]$resultD13.Error -like '*review-campaign-target-root-inside-origin*') ("a requested target root inside 'trail-top ' is refused as inside the origin (result: [{0}]; error: [{1}]; child: {2})" -f $(if ($resultD13) { $resultD13.Result }), $(if ($resultD13) { $resultD13.Error }), $(if ($null -eq $resultD13) { ($outD13 | Select-Object -Last 3) -join ' | ' } else { 'ok' }))
    }

    # D, the reviewed-state digest: Get-ContinuousCoReviewReviewedStateDigest (reviewed-state-digest.ps1) seeds its
    # temporary index from the real one, found with `git rev-parse --git-path index`; in a linked worktree git answers
    # with an absolute path under the main repository's git dir, and through PowerShell's native pipe on a console whose
    # code page is not UTF-8 a main repository folder named 'dg-café' came back wrongly, the seed was skipped, and a
    # tracked-but-ignored file silently left the reviewed identity. The digest cache path
    # (Get-ContinuousCoReviewDigestCachePath) is read the same way. The linked worktree belongs to this test's own scratch
    # repository and lives in its own temp folder.
    Write-Host 'Case D14: in a linked worktree the reviewed-state digest keeps a tracked-but-ignored file and finds its cache under the real git dir, on any console'
    $repoD14 = Join-Path $work ('dg-' + $script:Cafe)
    [IO.Directory]::CreateDirectory($repoD14) | Out-Null
    $null = & git -C $repoD14 init --quiet 2>&1
    $null = & git -C $repoD14 config user.email 'test@example.com'
    $null = & git -C $repoD14 config user.name 'Test'
    $projectD14 = Join-Path $repoD14 'proj'
    Write-SweepFile $projectD14 'README.md'
    Write-SweepFile $projectD14 '.gitignore' "kept-ignored.txt`n"
    Write-SweepFile $projectD14 'kept-ignored.txt' "tracked although ignored`n"
    $null = & git -C $repoD14 add -A 2>&1
    $null = & git -C $repoD14 add -f -- 'proj/kept-ignored.txt' 2>&1
    $null = & git -C $repoD14 commit --quiet -m base 2>&1
    $worktreeD14 = Join-Path $work 'dg-wt'
    $null = & git -C $repoD14 worktree add --quiet --detach $worktreeD14 2>&1
    $projectD14 = Join-Path $worktreeD14 'proj'
    $cacheWantD14 = [IO.Path]::GetFullPath([IO.Path]::Combine($repoD14, '.git', 'worktrees', 'dg-wt', 'specrew-reviewed-state-digest-cache.json'))
    $childD14 = Join-Path $work 'digest-child.ps1'
    [IO.File]::WriteAllText($childD14, @'
param([string]$Digest, [string]$Project, [int]$CodePage)
$ErrorActionPreference = 'Stop'
if ($CodePage -gt 0) {
    try { [Text.Encoding]::RegisterProvider([Text.CodePagesEncodingProvider]::Instance) } catch { $null = $_ }
    [Console]::OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
    $global:OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
}
. $Digest
$dg = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $Project
$cache = [string](Get-ContinuousCoReviewDigestCachePath -RepoRoot $Project)
[ordered]@{ Ok = [bool]$dg.ok; Tree = [string]$dg.tree_id; Reason = [string]$dg.failure_reason; Cache = [Convert]::ToHexString([Text.Encoding]::UTF8.GetBytes($cache)) } | ConvertTo-Json -Compress
'@, [Text.UTF8Encoding]::new($false))
    foreach ($pageD14 in @(0, 437)) {
        $outD14 = @(& pwsh -NoProfile -File $childD14 -Digest (Join-Path $repoRoot 'scripts/internal/continuous-co-review/reviewed-state-digest.ps1') -Project $projectD14 -CodePage $pageD14 2>&1 | ForEach-Object { [string]$_ })
        $resultD14 = $null
        try { $resultD14 = ($outD14 | Where-Object { $_ -match '^\{"Ok"' } | Select-Object -Last 1) | ConvertFrom-Json } catch { $null = $_ }
        $label = if ($pageD14 -eq 437) { 'on a code page 437 console' } else { 'on this console' }
        $namesD14 = @(if ($null -ne $resultD14 -and [bool]$resultD14.Ok) { & git -C $repoD14 ls-tree -r --name-only ([string]$resultD14.Tree) 2>$null })
        Assert-True ($null -ne $resultD14 -and [bool]$resultD14.Ok -and @($namesD14 | Where-Object { ([string]$_).EndsWith('kept-ignored.txt') }).Count -eq 1) ("{0}, the reviewed-state digest keeps the tracked-but-ignored kept-ignored.txt (ok: {1}; reason: [{2}]; tree names: {3}; child: {4})" -f $label, $(if ($resultD14) { $resultD14.Ok }), $(if ($resultD14) { $resultD14.Reason }), ($namesD14 -join ' | '), $(if ($null -eq $resultD14) { ($outD14 | Select-Object -Last 3) -join ' | ' } else { 'ok' }))
        $cacheD14 = if ($null -ne $resultD14 -and -not [string]::IsNullOrEmpty([string]$resultD14.Cache)) { [IO.Path]::GetFullPath([Text.Encoding]::UTF8.GetString([Convert]::FromHexString([string]$resultD14.Cache))) } else { '' }
        Assert-True ($cacheD14 -ceq $cacheWantD14) ("{0}, the digest cache path is under the repository's own git dir (got: [{1}]; want: [{2}])" -f $label, $cacheD14, $cacheWantD14)
    }

    # D, the isolated task worktree: New-SpecrewIsolatedTaskWorktree (agent-tasks/isolated-task-launcher.ps1) archives the
    # tree from the repository's absolute git dir, read with `git rev-parse --absolute-git-dir` through PowerShell's
    # native pipe; on a console whose code page is not UTF-8 a repository in a folder named 'top-café' came back wrongly,
    # git archive failed, and the task worktree was never materialized.
    Write-Host 'Case D15: the isolated task worktree is materialized from a repository in a folder named café, on any console'
    $treeD15 = ([string](& git -C $repoD5 rev-parse 'HEAD^{tree}' 2>$null)).Trim()
    $childD15 = Join-Path $work 'itask-child.ps1'
    [IO.File]::WriteAllText($childD15, @'
param([string]$Launcher, [string]$Project, [int]$CodePage, [string]$Tree, [string]$Ephemeral)
$ErrorActionPreference = 'Stop'
if ($CodePage -gt 0) {
    try { [Text.Encoding]::RegisterProvider([Text.CodePagesEncodingProvider]::Instance) } catch { $null = $_ }
    [Console]::OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
    $global:OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)
}
. $Launcher
$made = ''; $err = ''
try { $r = New-SpecrewIsolatedTaskWorktree -RepoRoot $Project -TreeId $Tree -EphemeralRoot $Ephemeral; $made = [string]$(if ($r -is [string]) { $r } elseif ($r.PSObject.Properties['worktree_path']) { $r.worktree_path } elseif ($r.PSObject.Properties['Path']) { $r.Path } else { $r }) } catch { $err = [string]$_.Exception.Message }
[ordered]@{ Made = $made; Readme = [bool]($made -and [IO.File]::Exists([IO.Path]::Combine($made, 'README.md'))); Error = $err } | ConvertTo-Json -Compress
'@, [Text.UTF8Encoding]::new($false))
    foreach ($pageD15 in @(0, 437)) {
        $ephemeralD15 = Join-Path $work ('itask-' + $pageD15)
        [IO.Directory]::CreateDirectory($ephemeralD15) | Out-Null
        $outD15 = @(& pwsh -NoProfile -File $childD15 -Launcher (Join-Path $repoRoot 'scripts/internal/agent-tasks/isolated-task-launcher.ps1') -Project $repoD5 -CodePage $pageD15 -Tree $treeD15 -Ephemeral $ephemeralD15 2>&1 | ForEach-Object { [string]$_ })
        $resultD15 = $null
        try { $resultD15 = ($outD15 | Where-Object { $_ -match '^\{"Made"' } | Select-Object -Last 1) | ConvertFrom-Json } catch { $null = $_ }
        $label = if ($pageD15 -eq 437) { 'on a code page 437 console' } else { 'on this console' }
        Assert-True ($null -ne $resultD15 -and [string]::IsNullOrEmpty([string]$resultD15.Error) -and [bool]$resultD15.Readme) ("{0}, the isolated task worktree of the repository in 'top-café' is materialized with its README.md (readme: {1}; error: [{2}]; child: {3})" -f $label, $(if ($resultD15) { $resultD15.Readme }), $(if ($resultD15) { $resultD15.Error }), $(if ($null -eq $resultD15) { ($outD15 | Select-Object -Last 3) -join ' | ' } else { 'ok' }))
    }

    # D, the rolling handover's material-change test: Update-SpecrewRollingHandover (HandoverStore.ps1) strips the hook
    # snapshot's prefix from each changed path so Specrew's own .specrew runtime churn does not count as the user's
    # change. It trimmed the prefix, so in a project under ' lead café' no path matched, the handover file it had just
    # written counted as a change, and every PostToolUse rewrote the handover.
    Write-Host 'Case D16: the rolling handover does not count its own .specrew writes as a change, in a project under '' lead café'''
    $repoD16 = New-SweepRepo 'gD16'
    $projectD16 = Join-Path $repoD16 (' lead ' + $script:Cafe)
    Write-SweepFile $projectD16 'README.md'
    $null = Save-SweepCommit $repoD16 'base'
    $childD16 = Join-Path $work 'handover-child.ps1'
    [IO.File]::WriteAllText($childD16, @'
param([string]$Bootstrap, [string]$Project)
$ErrorActionPreference = 'Stop'
. ([IO.Path]::Combine($Bootstrap, 'HandoverStore.ps1'))
. ([IO.Path]::Combine($Bootstrap, 'ClassificationEngine.ps1'))
. ([IO.Path]::Combine($Bootstrap, 'ProjectMetadataAccessor.ps1'))
Remove-Item Env:SPECREW_HOOK_GIT_SNAPSHOT -ErrorAction SilentlyContinue
$first = Update-SpecrewRollingHandover -ProjectRoot $Project -HostKind claude -Source 'stop' -NowUtc '2026-12-09T10:00:00Z'
$prefix = ' lead caf' + [char]0x00E9 + '/'
$snapFile = [IO.Path]::Combine([IO.Path]::GetTempPath(), 'f207-d16-snap-' + [guid]::NewGuid().ToString('N') + '.json')
$snap = [ordered]@{ schema = '2'; project_root = [IO.Path]::GetFullPath($Project).TrimEnd([char]'\', [char]'/'); rev_parse_ok = $true; inside = 'true'; prefix = $prefix; branch = 'main'; head_ok = $true; head = 'h'; head_short = 'h'; subject = 's'; status_ok = $true; status_entries = @([ordered]@{ status = '??'; path = $prefix + '.specrew/handover/session-handover.md'; source = $null }); status_warning = '' }
[IO.File]::WriteAllText($snapFile, ($snap | ConvertTo-Json -Depth 5), [Text.UTF8Encoding]::new($false))
$env:SPECREW_HOOK_GIT_SNAPSHOT = $snapFile
$env:SPECREW_HOOK_GIT_SNAPSHOT_SHA256 = ([Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData([IO.File]::ReadAllBytes($snapFile)))).ToLowerInvariant()
try { $second = Update-SpecrewRollingHandover -ProjectRoot $Project -HostKind claude -Source 'PostToolUse' -NowUtc '2026-12-09T10:01:00Z' }
finally { [IO.File]::Delete($snapFile) }
[ordered]@{ FirstWrote = [bool]$first.wrote; SecondWrote = [bool]$second.wrote; SecondReason = [string]$second.reason } | ConvertTo-Json -Compress
'@, [Text.UTF8Encoding]::new($false))
    $outD16 = @(& pwsh -NoProfile -File $childD16 -Bootstrap (Join-Path $repoRoot 'scripts/internal/bootstrap') -Project $projectD16 2>&1 | ForEach-Object { [string]$_ })
    $resultD16 = $null
    try { $resultD16 = ($outD16 | Where-Object { $_ -match '^\{"FirstWrote"' } | Select-Object -Last 1) | ConvertFrom-Json } catch { $null = $_ }
    Assert-True ($null -ne $resultD16 -and [bool]$resultD16.FirstWrote -and -not [bool]$resultD16.SecondWrote) ("a PostToolUse whose only change is the project's own .specrew handover does not rewrite it (first wrote: {0}; second wrote: {1}; reason: [{2}]; child: {3})" -f $(if ($resultD16) { $resultD16.FirstWrote }), $(if ($resultD16) { $resultD16.SecondWrote }), $(if ($resultD16) { $resultD16.SecondReason }), $(if ($null -eq $resultD16) { ($outD16 | Select-Object -Last 3) -join ' | ' } else { 'ok' }))

    # D, the T060 smoke runners: each compares `git rev-parse --show-toplevel` with its root before it runs, read through
    # PowerShell's native pipe with stderr merged in and trimmed, so a clone in a folder named 'café' on a console whose
    # code page is not UTF-8 refused with 't060-repo-root-mismatch'. Running them end to end spends a real review, so
    # the read is pinned structurally: the top level comes from the shared single-value reader.
    Write-Host 'Case D17: the T060 macOS smoke reads its top level through the shared single-value reader'
    $macosSmokeSource = [IO.File]::ReadAllText((Join-Path $repoRoot 'scripts/t060-local-macos-smoke.ps1'))
    $macosTopLine = @($macosSmokeSource -split "`r?`n" | Where-Object { $_.Contains("'--show-toplevel'") })
    Assert-True (@($macosTopLine | Where-Object { $_.Contains('Invoke-SpecrewGitValue') }).Count -eq 1 -and @($macosTopLine | Where-Object { $_.Contains('Invoke-T060Git') }).Count -eq 0) ("t060-local-macos-smoke.ps1 reads its top level through Invoke-SpecrewGitValue, not the native pipe (lines: {0})" -f (($macosTopLine | ForEach-Object { $_.Trim() }) -join ' | '))

    Write-Host 'Case D18: the T060 platform smoke reads its top level through the shared single-value reader'
    $platformSmokeSource = [IO.File]::ReadAllText((Join-Path $repoRoot 'scripts/t060-local-platform-smoke.ps1'))
    $platformTopLine = @($platformSmokeSource -split "`r?`n" | Where-Object { $_.Contains("'--show-toplevel'") })
    Assert-True (@($platformTopLine | Where-Object { $_.Contains('Invoke-SpecrewGitValue') }).Count -eq 1 -and @($platformTopLine | Where-Object { $_.Contains('Invoke-T060LocalGit') }).Count -eq 0) ("t060-local-platform-smoke.ps1 reads its top level through Invoke-SpecrewGitValue, not the native pipe (lines: {0})" -f (($platformTopLine | ForEach-Object { $_.Trim() }) -join ' | '))

    # The magic pathspec: the reviewer's change-set and names diffs (worktree-reviewer.ps1 New-ContinuousCoReviewStrippedWorktree)
    # exclude Specrew's deployed skill machinery with one glob per parent ('<prefix>/<parent>/specrew-*'), the prefix
    # embedded unescaped. The scope and the literal excludes match through git's literal-first pathspec comparison, but a
    # glob never matches literally, so for a project folder named 'proj[1]' (an everyday name) the glob read as 'proj1'
    # and the project's own .claude/skills/specrew-x machinery stayed in the reviewer's change set. The checkpoint diff's
    # scope is pinned beside it (git's literal-first match keeps it right). Paths reach the child hex-encoded: on Linux,
    # PowerShell globs a native command's argument, and 'proj[1]' would arrive as the sibling 'proj1'.
    foreach ($magicName in @('proj[1]') + $(if ($IsWindows) { @() } else { @('proj*') })) {
        $siblingName = if ($magicName -eq 'proj[1]') { 'proj1' } else { 'projX' }
        Write-Host ("Case P: a project folder named '{0}' is reviewed by its own change only, without its sibling '{1}' or its own machinery" -f $magicName, $siblingName)
        $repoP = New-SweepRepo ('gP-' + $siblingName)
        $projectP = $repoP + [IO.Path]::DirectorySeparatorChar + $magicName
        $siblingP = $repoP + [IO.Path]::DirectorySeparatorChar + $siblingName
        Write-SweepFile $projectP 'a.txt' "one`n"
        Write-SweepFile $siblingP 'b.txt' "one`n"
        Write-SweepFile $projectP '.specrew/state.yml' "machinery: 1`n"
        Write-SweepFile $projectP '.claude/skills/specrew-x/SKILL.md' "# skill 1`n"
        Write-SweepFile $projectP '.claude/skills/specrew-x/.specrew-managed' "managed`n"
        $baseP = Save-SweepCommit $repoP 'base'
        Write-SweepFile $projectP 'a.txt' "two`n"
        Write-SweepFile $siblingP 'b.txt' "two`n"
        Write-SweepFile $projectP '.specrew/state.yml' "machinery: 2`n"
        Write-SweepFile $projectP '.claude/skills/specrew-x/SKILL.md' "# skill 2`n"
        $wantP = $magicName + '/a.txt'
        $childP = Join-Path $work 'pathspec-child.ps1'
        [IO.File]::WriteAllText($childP, @'
param([string]$Loader, [string]$Reviewer, [string]$ProjectHex, [string]$Base, [string]$EphemeralHex, [string]$Mode)
$ErrorActionPreference = 'Stop'
$Project = [Text.Encoding]::UTF8.GetString([Convert]::FromHexString($ProjectHex))
$Ephemeral = [Text.Encoding]::UTF8.GetString([Convert]::FromHexString($EphemeralHex))
. $Loader
if ($Mode -eq 'checkpoint') {
    $r = Get-ContinuousCoReviewCheckpointDiff -RepoRoot $Project -BaselineRef 'HEAD' -CheckpointId 'p' -ExcludedPathPatterns @()
}
else {
    . $Reviewer
    $r = New-ContinuousCoReviewStrippedWorktree -RepoRoot $Project -BaselineRef $Base -EphemeralRoot $Ephemeral
}
[ordered]@{ Paths = @(@($r.changed_paths) | ForEach-Object { [Convert]::ToHexString([Text.Encoding]::UTF8.GetBytes([string]$_)) }) } | ConvertTo-Json -Compress
'@, [Text.UTF8Encoding]::new($false))
        $hexP = [Convert]::ToHexString([Text.Encoding]::UTF8.GetBytes($projectP))
        $hexEph = [Convert]::ToHexString([Text.Encoding]::UTF8.GetBytes($work))
        foreach ($modeP in @('checkpoint', 'reviewer')) {
            # The checkpoint diff reads the working tree against HEAD; the reviewer's change set reads base..HEAD, so the
            # changes are committed before it runs.
            if ($modeP -eq 'reviewer') { $null = Save-SweepCommit $repoP 'change' }
            $outP = @(& pwsh -NoProfile -File $childP -Loader (Join-Path $repoRoot 'scripts/internal/continuous-co-review/_load.ps1') -Reviewer (Join-Path $repoRoot 'scripts/internal/continuous-co-review/worktree-reviewer.ps1') -ProjectHex $hexP -Base $baseP -EphemeralHex $hexEph -Mode $modeP 2>&1 | ForEach-Object { [string]$_ })
            $resultP = $null
            try { $resultP = ($outP | Where-Object { $_ -match '^\{"Paths"' } | Select-Object -Last 1) | ConvertFrom-Json } catch { $null = $_ }
            $pathsP = @(if ($null -ne $resultP) { @($resultP.Paths) | ForEach-Object { [Text.Encoding]::UTF8.GetString([Convert]::FromHexString([string]$_)) } })
            $machineryOk = ($modeP -eq 'checkpoint') -or -not ($pathsP | Where-Object { $_.Contains('/.specrew/') -or $_.Contains('/.claude/skills/specrew-') })
            Assert-True ($wantP -cin $pathsP -and -not ($pathsP | Where-Object { $_.StartsWith($siblingName + '/') }) -and $machineryOk) ("the {0} of '{1}' lists [{2}], nothing of '{3}'{4} (got: {5}; child: {6})" -f $(if ($modeP -eq 'checkpoint') { 'checkpoint diff' } else { "reviewer's change set" }), $magicName, $wantP, $siblingName, $(if ($modeP -eq 'checkpoint') { '' } else { ' and none of its own machinery' }), (($pathsP | ForEach-Object { "[$_]" }) -join ' | '), $(if ($null -eq $resultP) { ($outP | Select-Object -Last 3) -join ' | ' } else { 'ok' }))
        }
    }

    # STRUCTURAL GUARD (round 5 sweep, last): a path git gives as a single value - the prefix, the top level, a git dir or
    # a --git-path answer - is read through the shared single-value reader, never through PowerShell's native pipe
    # (which decodes it with the console's code page, and trims it at the callers); and the shared readers' output is
    # never trimmed or rewritten from '\' to '/'. The only native reads left are listed here by file and function, each
    # with its count and the reason it cannot change a result. It does not ban '& git -C' as such (E68's later work).
    Write-Host 'Case G: no native single-path git read and no trimmed or rewritten shared-reader output outside the recorded list'
    # Every PowerShell file type that ships (.ps1 and .psm1) under the shipped roots - scripts/, extensions/, the deployed
    # .specify/extensions/ mirror, hosts/ and templates/ - and the root module (Specrew.psm1) at the top.
    function Get-SweepGuardSourceFile {
        param([string]$Root)
        foreach ($rel in @('scripts', 'extensions', '.specify/extensions', 'hosts', 'templates')) {
            $dir = [IO.Path]::Combine($Root, $rel)
            if (-not [IO.Directory]::Exists($dir)) { continue }
            foreach ($pattern in @('*.ps1', '*.psm1')) { [IO.Directory]::EnumerateFiles($dir, $pattern, [IO.SearchOption]::AllDirectories) }
        }
        if ([IO.Directory]::Exists($Root)) { [IO.Directory]::EnumerateFiles($Root, '*.psm1', [IO.SearchOption]::TopDirectoryOnly) }
    }
    function Get-SweepGuardFunctionName {
        param($Ast, [int]$Line)
        $fn = @($Ast.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Extent.StartLineNumber -le $Line -and $n.Extent.EndLineNumber -ge $Line }, $true) | Sort-Object { $_.Extent.StartLineNumber } -Descending | Select-Object -First 1)
        if ($fn.Count) { return $fn[0].Name } else { return '<script>' }
    }
    function Get-SweepGuardFinding {
        param([string]$Root)
        $nativeRead = '&\s*git(\.exe)?\b[^#\r\n]*rev-parse[^#\r\n]*--(show-prefix|show-toplevel|git-path|absolute-git-dir|git-common-dir|git-dir)\b'
        foreach ($file in @(Get-SweepGuardSourceFile -Root $Root)) {
            $text = [IO.File]::ReadAllText($file)
            $rel = [IO.Path]::GetRelativePath($Root, $file).Replace([IO.Path]::DirectorySeparatorChar, '/')
            $lines = $text -split "`r?`n"
            $readerVars = @([regex]::Matches($text, '\$(\w+)\s*=\s*Invoke-SpecrewGit(Value|NulRecords)\b') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
            $ast = $null
            for ($i = 0; $i -lt $lines.Count; $i++) {
                $line = $lines[$i]
                if ($line -match '^\s*#') { continue }
                $kind = $null
                if ($line -match $nativeRead) { $kind = 'native-single-path-read' }
                else {
                    foreach ($v in $readerVars) {
                        if ($line -match ('\$' + [regex]::Escape($v) + '\.(Value|Records)\b') -and ($line -match '\.Trim(Start|End)?\(' -or $line -match "-replace\s+'\\\\\\\\'" -or $line -match "\.Replace\('\\'")) { $kind = 'reader-output-rewritten'; break }
                    }
                }
                if ($null -eq $kind) { continue }
                if ($null -eq $ast) { $ast = [Management.Automation.Language.Parser]::ParseInput($text, [ref]$null, [ref]$null) }
                [pscustomobject]@{ Kind = $kind; File = $rel; Function = (Get-SweepGuardFunctionName -Ast $ast -Line ($i + 1)); Line = $i + 1 }
            }
        }
    }
    # The recorded list: file | function | kind -> count, and why no result can change.
    $guardAllow = [ordered]@{
        # The reader-missing fallbacks: each runs only when git-status-entries.ps1 cannot be loaded (a project deployed
        # before it shipped), where the native read is the only read there is and the pre-207 behaviour is kept.
        'scripts/internal/specrew-hook-dispatcher.ps1|New-DispatcherHookGitSnapshot|native-single-path-read' = 1
        'extensions/specrew-speckit/scripts/specrew-hook-dispatcher.ps1|New-DispatcherHookGitSnapshot|native-single-path-read' = 1
        '.specify/extensions/specrew-speckit/scripts/specrew-hook-dispatcher.ps1|New-DispatcherHookGitSnapshot|native-single-path-read' = 1
        'scripts/internal/agent-tasks/isolated-task-launcher.ps1|New-SpecrewIsolatedTaskWorktree|native-single-path-read' = 1
        'scripts/internal/bootstrap/ProjectMetadataAccessor.ps1|Get-SpecrewGitScanScope|native-single-path-read' = 1
        'scripts/internal/continuous-co-review/test-evidence-recorder.ps1|Copy-ContinuousCoReviewImplementerEvidence|native-single-path-read' = 1
        'scripts/internal/continuous-co-review/worktree-review-orchestrator.ps1|Resolve-ContinuousCoReviewWorktreeBaseline|native-single-path-read' = 1
        'scripts/internal/continuous-co-review/worktree-review-orchestrator.ps1|Invoke-ContinuousCoReviewWorktreeReviewRun|native-single-path-read' = 1
        'scripts/internal/continuous-co-review/worktree-reviewer.ps1|Write-ContinuousCoReviewProcessContext|native-single-path-read' = 1
        # Read for its emptiness only (a prefix always ends in '/', so a trim never empties it).
        'scripts/internal/bootstrap/ProjectMetadataAccessor.ps1|Test-SpecrewIsGitRepoRoot|native-single-path-read' = 1
        'scripts/init/post-bootstrap-output.ps1|Get-SpecrewProjectGitScope|native-single-path-read' = 1
        # Display only: shown in the init message and the action outcome text.
        'scripts/init/post-bootstrap-output.ps1|Get-SpecrewEnclosingTopLevel|native-single-path-read' = 1
        # Exit code only: the value is never used (one occurrence of the variable in the function).
        'scripts/specrew-start.ps1|Test-SessionLoadedFilesChanged|native-single-path-read' = 1
        # check-ignore -z echoes its inputs, which the caller already converted with the platform's separator: a no-op.
        'scripts/internal/continuous-co-review/worktree-reviewer.ps1|Remove-ContinuousCoReviewGitIgnoredPath|reader-output-rewritten' = 1
    }
    $guardFound = @(Get-SweepGuardFinding -Root $repoRoot)
    $guardGroups = @($guardFound | Group-Object { '{0}|{1}|{2}' -f $_.File, $_.Function, $_.Kind })
    $guardUnlisted = @($guardGroups | Where-Object { -not $guardAllow.Contains($_.Name) -or $_.Count -gt [int]$guardAllow[$_.Name] } | ForEach-Object { '{0} (x{1}; lines {2})' -f $_.Name, $_.Count, (($_.Group | ForEach-Object { $_.Line }) -join ',') })
    Assert-True ($guardUnlisted.Count -eq 0) ("no native single-path git read and no trimmed or rewritten shared-reader output outside the recorded list (unlisted: {0})" -f ($guardUnlisted -join ' ; '))
    # A recorded file absent from this checkout (a partial copy) cannot hide a read, so only present files are held to it.
    $guardStale = @($guardAllow.Keys | Where-Object { $k = $_; [IO.File]::Exists([IO.Path]::Combine($repoRoot, ($k -split '\|')[0])) -and -not ($guardGroups | Where-Object { $_.Name -eq $k -and $_.Count -eq [int]$guardAllow[$k] }) })
    Assert-True ($guardStale.Count -eq 0) ("every recorded exception still exists with its recorded count, so the list cannot hide a moved or added read (stale: {0})" -f ($guardStale -join ' ; '))
    # CONTROL: the guard fires on a planted native read and on a planted trim of reader output, in a scratch tree, and an
    # allowlisted function name in another file is still caught (the list is keyed by file).
    $controlRoot = Join-Path $work 'guard-control'
    Write-SweepFile $controlRoot 'scripts/internal/planted.ps1' ("function Get-Planted {`n    param([string]`$Root)`n    `$top = (& git -C `$Root rev-parse --show-toplevel 2>`$null).Trim()`n    `$read = Invoke-SpecrewGitValue -ProjectRoot `$Root -Arguments @('rev-parse', '--show-prefix')`n    return ([string]`$read.Value).Trim()`n}`n")
    Write-SweepFile $controlRoot 'scripts/specrew-start-copy.ps1' ("function Test-SessionLoadedFilesChanged {`n    `$gitRoot = & git -C `$P rev-parse --show-toplevel 2>&1`n}`n")
    Write-SweepFile $controlRoot 'Planted.psm1' ("function Get-PlantedModule {`n    `$d = & git -C `$R rev-parse --absolute-git-dir`n}`n")
    Write-SweepFile $controlRoot 'templates/work-kind/planted.psm1' ("function Get-PlantedTemplate {`n    `$d = & git rev-parse --git-path index`n}`n")
    $controlFound = @(Get-SweepGuardFinding -Root $controlRoot)
    $controlKinds = @($controlFound | ForEach-Object { '{0}|{1}|{2}' -f $_.File, $_.Function, $_.Kind })
    Assert-True ('scripts/internal/planted.ps1|Get-Planted|native-single-path-read' -cin $controlKinds -and 'scripts/internal/planted.ps1|Get-Planted|reader-output-rewritten' -cin $controlKinds -and 'scripts/specrew-start-copy.ps1|Test-SessionLoadedFilesChanged|native-single-path-read' -cin $controlKinds -and -not $guardAllow.Contains('scripts/specrew-start-copy.ps1|Test-SessionLoadedFilesChanged|native-single-path-read')) ("CONTROL: the guard fires on a planted native read, a planted trim of reader output, and an allowlisted function name in another file (found: {0})" -f ($controlKinds -join ' ; '))
    Assert-True ('Planted.psm1|Get-PlantedModule|native-single-path-read' -cin $controlKinds -and 'templates/work-kind/planted.psm1|Get-PlantedTemplate|native-single-path-read' -cin $controlKinds) ("CONTROL: the guard reads every shipped PowerShell file type - a root .psm1 and a .psm1 under templates/ (found: {0})" -f ($controlKinds -join ' ; '))

    $wantD3 = ' lead ' + $script:Cafe + '/'
    foreach ($dispatcherD3 in @('scripts/internal/specrew-hook-dispatcher.ps1', 'extensions/specrew-speckit/scripts/specrew-hook-dispatcher.ps1')) {
        foreach ($pageD3 in @(0, 437)) {
            $outD3 = @(& pwsh -NoProfile -File $childD3 -Dispatcher (Join-Path $repoRoot $dispatcherD3) -Reader (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/git-status-entries.ps1') -Project $projectD2 -CodePage $pageD3 2>&1 | ForEach-Object { [string]$_ })
            $resultD3 = $null
            try { $resultD3 = ($outD3 | Where-Object { $_ -match '^\{"Written"' } | Select-Object -Last 1) | ConvertFrom-Json } catch { $null = $_ }
            $prefixD3 = if ($null -ne $resultD3 -and -not [string]::IsNullOrEmpty([string]$resultD3.Prefix)) { [Text.Encoding]::UTF8.GetString([Convert]::FromHexString([string]$resultD3.Prefix)) } else { '' }
            $label = if ($pageD3 -eq 437) { 'on a code page 437 console' } else { 'on this console' }
            Assert-True ($null -ne $resultD3 -and [bool]$resultD3.Written -and [bool]$resultD3.Ok -and $prefixD3 -ceq $wantD3 -and -not [string]::IsNullOrEmpty([string]$resultD3.Branch)) ("{0} ({1}), the dispatcher's snapshot prefix is [{2}] (got: [{3}]; child: {4})" -f $dispatcherD3, $label, $wantD3, $prefixD3, $(if ($null -eq $resultD3) { $outD3 -join ' | ' } else { 'ok' }))
        }
    }

    # CI red on 7974d1f2d (Specrew CI, Deterministic gate: co-review-deploy-completeness, "Expected: 'LOADS-AND-FIRES'").
    # Groups #9 and #13/#14 made the shared reader a hard dependency that threw at load. A deployed project's co-review
    # runtime (scripts/internal/continuous-co-review/, placed by deploy-squad-runtime.ps1) finds the reader only in the
    # project's .specify copy; without it the whole runtime failed to load. The reader is now loaded when present - from
    # the source tree's extension scripts or a deployed project's .specify copy, nowhere else - and each reader that needs
    # it fails closed at call time, naming the missing file and the remedy. Run in child processes on a runtime deployed by
    # the real deploy script, so this process's loaded functions cannot mask a missing file.
    $child21 = Join-Path $work 'runtime-child.ps1'
    [IO.File]::WriteAllText($child21, @'
param([string]$RuntimeRoot, [string]$RepoRoot)
$ErrorActionPreference = 'Stop'
$out = [ordered]@{ Loaded = $false; LoadError = ''; ReaderDefined = $false; Digest = ''; Key = 'unset'; Checkpoint = '' }
try { . (Join-Path $RuntimeRoot '_load.ps1'); $out.Loaded = $true } catch { $out.LoadError = [string]$_.Exception.Message }
if ($out.Loaded) {
    $out.ReaderDefined = [bool](Get-Command -Name 'Invoke-SpecrewGitNulRecords' -ErrorAction SilentlyContinue)
    try { $out.Digest = (Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $RepoRoot | ConvertTo-Json -Depth 8 -Compress) } catch { $out.Digest = 'THREW: ' + $_.Exception.Message }
    try { $out.Key = [string](Get-ContinuousCoReviewDigestWorktreeKey -RepoRoot $RepoRoot) } catch { $out.Key = 'THREW: ' + $_.Exception.Message }
    $base = [string](& git -C $RepoRoot rev-parse HEAD)
    try { $out.Checkpoint = (Get-ContinuousCoReviewCheckpointDiff -RepoRoot $RepoRoot -BaselineRef $base -CheckpointId 'cp-reader' | ConvertTo-Json -Depth 8 -Compress) } catch { $out.Checkpoint = 'THREW: ' + $_.Exception.Message }
}
$out | ConvertTo-Json -Compress
'@, [Text.UTF8Encoding]::new($false))
    $repo21 = New-SweepRepo 'g21'
    Write-SweepFile $repo21 'README.md'
    $null = Save-SweepCommit $repo21 'base'
    Write-SweepFile $repo21 'README.md' "# Changed`n"
    function New-DeployedRuntime {
        param([string]$Name)
        $proj = Join-Path $work $Name
        foreach ($d in @('.squad', '.specrew', '.specify')) { [IO.Directory]::CreateDirectory((Join-Path $proj $d)) | Out-Null }
        $null = & (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/deploy-squad-runtime.ps1') -ProjectPath $proj 6>$null
        return $proj
    }
    function Invoke-RuntimeChild {
        param([string]$Project, [string]$WorkingDirectory)
        Push-Location -LiteralPath $WorkingDirectory
        try { $lines = @(& pwsh -NoProfile -File $child21 -RuntimeRoot (Join-Path $Project 'scripts/internal/continuous-co-review') -RepoRoot $repo21 2>&1 | ForEach-Object { [string]$_ }) }
        finally { Pop-Location }
        $json = $lines | Where-Object { $_ -match '^\{"Loaded"' } | Select-Object -Last 1
        if ($null -eq $json) { return [pscustomobject]@{ Loaded = $false; LoadError = ($lines -join ' | '); ReaderDefined = $false; Digest = ''; Key = ''; Checkpoint = '' } }
        return ($json | ConvertFrom-Json)
    }
    $remedy21 = '(?s)git-status-entries\.ps1.*specrew update'

    Write-Host 'Case 21: a deployed co-review runtime without the shared reader loads, and each reader fails closed at call time'
    $proj21a = New-DeployedRuntime 'deployed-absent'
    Assert-True (Test-Path -LiteralPath (Join-Path $proj21a 'scripts/internal/continuous-co-review/_load.ps1')) 'fixture: the real deploy script placed the runtime'
    $r21a = Invoke-RuntimeChild -Project $proj21a -WorkingDirectory $work
    Assert-True ([bool]$r21a.Loaded) ("the runtime loads with the reader absent (load error: {0})" -f $r21a.LoadError)
    if ([bool]$r21a.Loaded) {
        Assert-True (-not [bool]$r21a.ReaderDefined) 'fixture: no reader is defined in the child'
        Assert-True ([string]$r21a.Digest -match '"ok":false' -and [string]$r21a.Digest -match 'git-reader-unavailable' -and [string]$r21a.Digest -match $remedy21) ("the digest returns ok=false, git-reader-unavailable, naming the file and the remedy (got: {0})" -f $r21a.Digest)
        Assert-True ([string]$r21a.Key -ceq '') ("the worktree key is empty (got: '{0}')" -f $r21a.Key)
        Assert-True ([string]$r21a.Checkpoint -match 'infrastructure_failure' -and [string]$r21a.Checkpoint -match $remedy21) ("the checkpoint diff returns its infrastructure failure, naming the file and the remedy (got: {0})" -f $r21a.Checkpoint)
    }

    Write-Host 'Case 21b: a deployed project whose .specify copy holds the reader gets the real reader'
    $proj21b = New-DeployedRuntime 'deployed-present'
    $specifyScripts21 = Join-Path $proj21b '.specify/extensions/specrew-speckit/scripts'
    [IO.Directory]::CreateDirectory($specifyScripts21) | Out-Null
    Copy-Item -LiteralPath (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/git-status-entries.ps1') -Destination $specifyScripts21
    $r21b = Invoke-RuntimeChild -Project $proj21b -WorkingDirectory $work
    Assert-True ([bool]$r21b.Loaded -and [bool]$r21b.ReaderDefined -and [string]$r21b.Digest -match '"ok":true' -and [string]$r21b.Key -match '^[0-9a-f]{64}$') ("the runtime loads the real reader from the .specify copy and the digest and key are computed (loaded: {0}; reader: {1}; key: {2}; digest: {3})" -f $r21b.Loaded, $r21b.ReaderDefined, $r21b.Key, $r21b.Digest)

    Write-Host 'Case 21c: a reader file anywhere else - beside the deployed runtime, or in the caller''s folder - is not loaded'
    $proj21c = New-DeployedRuntime 'deployed-planted'
    $planted21 = "function Invoke-SpecrewGitNulRecords { 'PLANTED' }`n"
    [IO.File]::WriteAllText((Join-Path $proj21c 'scripts/internal/continuous-co-review/git-status-entries.ps1'), $planted21, [Text.UTF8Encoding]::new($false))
    $callerDir21 = Join-Path $work 'caller-folder'
    [IO.Directory]::CreateDirectory($callerDir21) | Out-Null
    [IO.File]::WriteAllText((Join-Path $callerDir21 'git-status-entries.ps1'), $planted21, [Text.UTF8Encoding]::new($false))
    $r21c = Invoke-RuntimeChild -Project $proj21c -WorkingDirectory $callerDir21
    Assert-True ([bool]$r21c.Loaded -and -not [bool]$r21c.ReaderDefined -and [string]$r21c.Digest -match 'git-reader-unavailable') ("no planted reader is loaded, and the digest still reports the reader unavailable (loaded: {0}; reader: {1}; digest: {2}; load error: {3})" -f $r21c.Loaded, $r21c.ReaderDefined, $r21c.Digest, $r21c.LoadError)

    Write-Host 'Case 21d: an empty worktree key never reads a cached digest - the digest is recomputed'
    . (Join-Path $repoRoot 'scripts/internal/continuous-co-review/reviewed-state-digest.ps1')
    $real21 = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $repo21
    $cache21 = Get-ContinuousCoReviewDigestCachePath -RepoRoot $repo21
    $fake21 = 'f' * 40
    [IO.Directory]::CreateDirectory((Split-Path -Parent $cache21)) | Out-Null
    $seed21 = ([ordered]@{ schema_version = '1.0'; worktree_key = ''; tree_id = $fake21; included_ignored_count = 0; machinery_paths = @(); excluded_path_patterns = @(); computed_at = '2026-12-08T00:00:00Z' } | ConvertTo-Json -Compress)
    [IO.File]::WriteAllText($cache21, $seed21, [Text.UTF8Encoding]::new($false))
    $cached21 = & {
        function Get-ContinuousCoReviewDigestWorktreeKey { param([string]$RepoRoot, [string[]]$ExcludedPathPatterns) return '' }
        Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $repo21 -AllowCache
    }
    Assert-True ([bool]$real21.ok -and [string]$cached21.tree_id -ceq [string]$real21.tree_id -and [string]$cached21.tree_id -cne $fake21) ("with an empty key the cached entry keyed '' is not used: the digest is recomputed (real {0}; got {1})" -f $real21.tree_id, $cached21.tree_id)
    Assert-True ([IO.File]::ReadAllText($cache21) -ceq $seed21) 'and nothing is cached under an empty key'

    # Review round 6, finding-0df8fa627c2e5d36. Get-ContinuousCoReviewDigestWorktreeKey took each listed file's size and
    # mtime from `Join-Path $RepoRoot <porcelain path>`. Off Windows, Join-Path reads a '\' in git's name as a separator,
    # so a tracked 'src/a\b.ps1' was looked up as 'src/a/b.ps1' (22a). Porcelain paths are relative to the repository's
    # top level, so in a project nested inside its repository the path was joined to the wrong folder (22b), and the
    # index-mode listing ran from the project folder, where git takes a pathspec and prints a name relative to that
    # folder, so its keys never matched the porcelain path (22c). In each case the key missed the change: a further edit
    # kept the key, and the cached digest (-AllowCache, the Stop-hook path) returned the previous tree.
    function Set-Case22File {
        param([string]$Path, [string]$Text, [int]$Minutes)
        [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false))
        [IO.File]::SetLastWriteTimeUtc($Path, [datetime]::new(2026, 1, 1, 0, 0, 0, [DateTimeKind]::Utc).AddMinutes($Minutes))
    }
    # Edit, key and cache the digest, edit again, key again; then the cached read against a direct one.
    function Test-Case22TwoEdits {
        param([string]$Name, [string]$Root, [string]$File)
        Set-Case22File $File "# Two`n" 10
        $k1 = Get-ContinuousCoReviewDigestWorktreeKey -RepoRoot $Root
        $null = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $Root -AllowCache
        Set-Case22File $File "# Three, longer`n" 20
        $k2 = Get-ContinuousCoReviewDigestWorktreeKey -RepoRoot $Root
        $cached = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $Root -AllowCache
        $direct = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $Root
        Assert-True (-not [string]::IsNullOrEmpty($k1) -and $k1 -cne $k2) ("{0}: the key after the second edit differs from the key after the first (key1 {1}, key2 {2})" -f $Name, $k1, $k2)
        Assert-True ([bool]$direct.ok -and [string]$cached.tree_id -ceq [string]$direct.tree_id) ("{0}: the cached digest after the second edit is the current tree (cached {1}; direct {2}; reason: {3})" -f $Name, $cached.tree_id, $direct.tree_id, $(if ($direct.PSObject.Properties['failure_reason']) { $direct.failure_reason } else { '' }))
    }

    if (-not $IsWindows) {
        Write-Host 'Case 22a: the digest cache key sees a second edit of a tracked file whose name holds a backslash (off Windows)'
        $repo22a = New-SweepRepo 'g22a'
        [IO.Directory]::CreateDirectory((Join-Path $repo22a 'src')) | Out-Null
        $file22a = [IO.Path]::Combine($repo22a, 'src', 'a\b.ps1')
        Set-Case22File $file22a "# One`n" 0
        $null = Save-SweepCommit $repo22a 'base'
        Test-Case22TwoEdits 'a tracked src/a\b.ps1 (no src/a/b.ps1)' $repo22a $file22a
    }

    Write-Host 'Case 22b: the digest cache key sees a second edit in a project nested inside its repository'
    $repo22b = New-SweepRepo 'g22b'
    $proj22b = Join-Path $repo22b 'proj'
    [IO.Directory]::CreateDirectory($proj22b) | Out-Null
    $file22b = Join-Path $proj22b 'notes.md'
    Set-Case22File $file22b "# One`n" 0
    $null = Save-SweepCommit $repo22b 'base'
    Test-Case22TwoEdits 'a nested project' $proj22b $file22b
    $file22bTop = Join-Path $repo22b 'top.md'
    Set-Case22File $file22bTop "# One`n" 0
    $null = Save-SweepCommit $repo22b 'top file'
    Test-Case22TwoEdits 'control: the same repository keyed from its top level' $repo22b $file22bTop

    Write-Host 'Case 22c: the digest cache key sees an index-mode change in a project nested inside its repository'
    $repo22c = New-SweepRepo 'g22c'
    $null = & git -C $repo22c config core.filemode false 2>&1
    $proj22c = Join-Path $repo22c 'proj'
    [IO.Directory]::CreateDirectory($proj22c) | Out-Null
    foreach ($spec22c in @(@{ Name = 'a nested project'; Root = $proj22c; Rel = 'proj/run.sh' }, @{ Name = 'control: a top-level file'; Root = $repo22c; Rel = 'top.sh' })) {
        $file22c = Join-Path $repo22c $spec22c.Rel
        Set-Case22File $file22c "echo one`n" 0
        $null = Save-SweepCommit $repo22c ('base ' + $spec22c.Rel)
        Set-Case22File $file22c "echo two, longer`n" 10
        $null = & git -C $repo22c add -- $spec22c.Rel 2>&1
        $k1 = Get-ContinuousCoReviewDigestWorktreeKey -RepoRoot $spec22c.Root
        $null = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $spec22c.Root -AllowCache
        $null = & git -C $repo22c update-index --chmod=+x -- $spec22c.Rel 2>&1
        $k2 = Get-ContinuousCoReviewDigestWorktreeKey -RepoRoot $spec22c.Root
        $cached = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $spec22c.Root -AllowCache
        $direct = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $spec22c.Root
        Assert-True (-not [string]::IsNullOrEmpty($k1) -and $k1 -cne $k2) ("{0}: the key after 'update-index --chmod=+x' of a staged file differs (key1 {1}, key2 {2})" -f $spec22c.Name, $k1, $k2)
        Assert-True ([bool]$direct.ok -and [string]$cached.tree_id -ceq [string]$direct.tree_id) ("{0}: the cached digest after the mode change is the current tree (cached {1}; direct {2})" -f $spec22c.Name, $cached.tree_id, $direct.tree_id)
        $null = & git -C $repo22c commit --quiet -m ('mode ' + $spec22c.Rel) 2>&1
    }

    # Review round 6 sweep, G1 (scaffold-reviewer-artifacts.ps1). The module graph and the sensitive-touchpoint scan read
    # each changed file git listed through `Join-Path $ProjectRoot <path>` and Test-Path/Get-Content. git's diff paths
    # are relative to the repository's top level, so in a project nested inside its repository the file was looked for
    # under '<project>/<project>/...' and never read: no import edge, and a secret in the file's text went unreported.
    # Off Windows the cmdlets also read a '\' in git's name as a separator, even with -LiteralPath.
    $scaffoldFns23 = & {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $repoRoot 'extensions/specrew-speckit/scripts/scaffold-reviewer-artifacts.ps1'), [ref]$null, [ref]$null)
        @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Parent -is [System.Management.Automation.Language.NamedBlockAst] }, $false) | ForEach-Object { $_.Extent.Text }) -join "`n`n"
    }
    # A changed main.ps1 dot-sources util.ps1 beside it, and a changed vault.ps1 holds 'secret_key' in its text only.
    function New-Case23Repo {
        param([string]$Name, [string]$Prefix, [string]$VaultName = 'vault.ps1')
        $repo = New-SweepRepo $Name
        $root = if ($Prefix) { Join-Path $repo $Prefix } else { $repo }
        [IO.Directory]::CreateDirectory([IO.Path]::Combine($root, 'src')) | Out-Null
        [IO.File]::WriteAllText([IO.Path]::Combine($repo, 'README.md'), "# Base`n")
        $base = Save-SweepCommit $repo 'base'
        [IO.File]::WriteAllText([IO.Path]::Combine($root, 'src', 'main.ps1'), ". ./util.ps1`nGet-Util`n")
        [IO.File]::WriteAllText([IO.Path]::Combine($root, 'src', 'util.ps1'), "function Get-Util { }`n")
        [IO.File]::WriteAllText([IO.Path]::Combine($root, 'src', $VaultName), "`$secret_key = 'x'`n")
        $null = Save-SweepCommit $repo 'head'
        return [pscustomobject]@{ Root = (Resolve-Path -LiteralPath $root).Path; Base = $base }
    }
    function Get-Case23Evidence {
        param([string]$Root, [string]$Base)
        & {
            . ([scriptblock]::Create($scaffoldFns23))
            $files = @((Get-DiffArtifacts -ProjectRoot $Root -BaselineRef $Base).Files)
            [pscustomobject]@{
                Files       = @($files | ForEach-Object { [string]$_.Path })
                Graph       = Get-ModuleGraphEvidence -ProjectRoot $Root -ChangedFiles $files -TestPathGlobs @()
                Touchpoints = @(Get-SensitiveTouchpoints -ProjectRoot $Root -ChangedFiles $files -Patterns @('*secret_key*'))
            }
        }
    }
    foreach ($spec23 in @(@{ Name = 'a nested project'; Repo = 'g23n'; Prefix = 'proj' }, @{ Name = 'control: a top-level project'; Repo = 'g23t'; Prefix = '' })) {
        Write-Host ("Case 23 ({0}): the module graph and the sensitive-touchpoint scan read each changed file's text" -f $spec23.Name)
        $made23 = New-Case23Repo $spec23.Repo $spec23.Prefix
        $ev23 = Get-Case23Evidence $made23.Root $made23.Base
        $edges23 = @(@($ev23.Graph.Edges) | ForEach-Object { '{0}->{1}' -f $_.From.ModuleId, $_.To.ModuleId })
        Assert-True (@($edges23 | Where-Object { $_ -match 'src/main->.*src/util$' }).Count -eq 1) ("{0}: main.ps1's dot-source of util.ps1 is an edge (files: {1}; edges: {2})" -f $spec23.Name, ($ev23.Files -join ' | '), ($edges23 -join ' | '))
        Assert-True (@($ev23.Touchpoints | Where-Object { $_ -match 'src/vault\.ps1 \(matched: \*secret_key\*\)' }).Count -eq 1) ("{0}: vault.ps1's text matches '*secret_key*' (touchpoints: {1})" -f $spec23.Name, ($ev23.Touchpoints -join ' | '))
    }
    if (-not $IsWindows) {
        Write-Host 'Case 23 (off Windows): the sensitive-touchpoint scan reads a changed file whose name holds a backslash'
        $made23b = New-Case23Repo 'g23b' '' 'va\ult.ps1'
        $ev23b = Get-Case23Evidence $made23b.Root $made23b.Base
        Assert-True (@($ev23b.Touchpoints | Where-Object { $_ -match 'src/va\\ult\.ps1 \(matched: \*secret_key\*\)' }).Count -eq 1) ("'src/va\ult.ps1': its text matches '*secret_key*' (touchpoints: {0})" -f ($ev23b.Touchpoints -join ' | '))
    }

    # Review round 6 sweep, G2 (scaffold-reviewer-artifacts.ps1). The public-API delta and the dependency report read a
    # changed file's current text from [IO.Path]::Combine($ProjectRoot, <git's path>). git's path is relative to the
    # repository's top level, so in a project nested inside its repository the current text was not found while the
    # baseline (`git show <ref>:<path>`, top-relative) was: every symbol read as removed, every dependency as removed.
    foreach ($spec24 in @(@{ Name = 'a nested project'; Repo = 'g24n'; Prefix = 'proj' }, @{ Name = 'control: a top-level project'; Repo = 'g24t'; Prefix = '' })) {
        Write-Host ("Case 24 ({0}): the public-API delta and the dependency report read a changed file's current text" -f $spec24.Name)
        $repo24 = New-SweepRepo $spec24.Repo
        $root24 = if ($spec24.Prefix) { Join-Path $repo24 $spec24.Prefix } else { $repo24 }
        [IO.Directory]::CreateDirectory([IO.Path]::Combine($root24, 'src')) | Out-Null
        [IO.File]::WriteAllText([IO.Path]::Combine($root24, 'src', 'api.ps1'), "function Get-Kept { }`nfunction Get-Old { }`n")
        [IO.File]::WriteAllText([IO.Path]::Combine($root24, 'package.json'), '{ "dependencies": { "kept-dep": "1.0.0" } }')
        $base24 = Save-SweepCommit $repo24 'base'
        [IO.File]::WriteAllText([IO.Path]::Combine($root24, 'src', 'api.ps1'), "function Get-Kept { }`nfunction Get-New { }`n")
        [IO.File]::WriteAllText([IO.Path]::Combine($root24, 'package.json'), '{ "dependencies": { "kept-dep": "1.0.0", "new-dep": "2.0.0" } }')
        $null = Save-SweepCommit $repo24 'head'
        $rootFull24 = (Resolve-Path -LiteralPath $root24).Path
        $ev24 = & {
            . ([scriptblock]::Create($scaffoldFns23))
            $files = @((Get-DiffArtifacts -ProjectRoot $rootFull24 -BaselineRef $base24).Files)
            [pscustomobject]@{
                Files    = @($files | ForEach-Object { [string]$_.Path })
                Api      = Get-PublicApiDelta -ProjectRoot $rootFull24 -BaselineRef $base24 -Files @($files | Where-Object { -not $_.IsManifest })
                Manifest = Get-ManifestDiffRows -ProjectRoot $rootFull24 -BaselineRef $base24 -ManifestFiles @($files | Where-Object { $_.IsManifest }) -PlanTasks @()
            }
        }
        $added24 = @(@($ev24.Api.Added) | ForEach-Object { [string]$_ }); $removed24 = @(@($ev24.Api.Removed) | ForEach-Object { [string]$_ })
        Assert-True (@($added24 | Where-Object { $_ -match '^Get-New\b' }).Count -eq 1 -and @($removed24 | Where-Object { $_ -match '^Get-Old\b' }).Count -eq 1 -and @($added24 + $removed24 | Where-Object { $_ -match 'Get-Kept' }).Count -eq 0) ("{0}: the API delta adds Get-New and removes Get-Old, and Get-Kept is unchanged (files: {1}; added: {2}; removed: {3})" -f $spec24.Name, ($ev24.Files -join ' | '), ($added24 -join ','), ($removed24 -join ','))
        $rows24 = @(@($ev24.Manifest.Rows) | ForEach-Object { '{0}:{1}' -f $_.Package, $_.ChangeType })
        Assert-True ($rows24.Count -eq 1 -and $rows24[0] -ceq 'new-dep:added') ("{0}: the dependency report adds new-dep only (rows: {1})" -f $spec24.Name, ($rows24 -join ', '))
    }

    # Review round 6 sweep, G4. `specrew where --worktrees` (Get-WorktreeState, worktree-awareness.ps1) read each
    # worktree's .specify/feature.json and .specrew/last-start-prompt.md at the worktree's top level, and marked the
    # current worktree by comparing its top level with the project root. In a project nested inside its repository those
    # files live under the project's folder in every worktree, so no feature or boundary was shown, and no worktree was
    # the current one. The review baseline (Resolve-ContinuousCoReviewWorktreeBaseline) read co_review_trunk from
    # .specrew/config.yml at the top level, so a nested project's configured trunk was never used.
    foreach ($spec25 in @(@{ Name = 'a nested project'; Repo = 'g25n'; Prefix = 'proj' }, @{ Name = 'control: a top-level project'; Repo = 'g25t'; Prefix = '' })) {
        Write-Host ("Case 25 ({0}): the worktree list shows each worktree's feature and boundary, and marks the current one" -f $spec25.Name)
        $repo25 = New-SweepRepo $spec25.Repo
        $root25 = if ($spec25.Prefix) { [IO.Path]::Combine($repo25, $spec25.Prefix) } else { $repo25 }
        foreach ($dir25 in @('.specify', '.specrew')) { [IO.Directory]::CreateDirectory([IO.Path]::Combine($root25, $dir25)) | Out-Null }
        [IO.File]::WriteAllText([IO.Path]::Combine($root25, '.specify', 'feature.json'), '{ "feature_directory": "specs/207-nested" }')
        [IO.File]::WriteAllText([IO.Path]::Combine($root25, '.specrew', 'last-start-prompt.md'), "---`nsession_state_feature: 207-nested`nsession_state_boundary: plan`nsession_state_recorded_at: 2026-01-01T00:00:00Z`n---`n# Prompt`n")
        [IO.File]::WriteAllText([IO.Path]::Combine($repo25, 'README.md'), "# Base`n")
        $null = Save-SweepCommit $repo25 'base'
        $wt25 = Join-Path $work ($spec25.Repo + '-second')
        $null = & git -C $repo25 worktree add --quiet -b second $wt25 2>&1
        $states25 = @(Get-WorktreeState -ProjectRoot (Resolve-Path -LiteralPath $root25).Path)
        $shown25 = (($states25 | ForEach-Object { '{0}: feature={1} boundary={2} current={3}' -f $_.path, $_.feature_ref, $_.boundary_type, $_.is_current }) -join ' | ')
        Assert-True ($states25.Count -eq 2 -and @($states25 | Where-Object { [string]$_.feature_ref -ceq '207-nested' -and [string]$_.boundary_type -ceq 'plan' }).Count -eq 2) ("{0}: both worktrees show feature 207-nested at boundary plan ({1})" -f $spec25.Name, $shown25)
        Assert-True (@($states25 | Where-Object { [bool]$_.is_current }).Count -eq 1 -and -not [bool](@($states25 | Where-Object { [IO.Path]::GetFullPath([string]$_.path) -eq [IO.Path]::GetFullPath($wt25) })[0].is_current)) ("{0}: exactly one worktree is the current one, and it is not the second ({1})" -f $spec25.Name, $shown25)
        $null = & git -C $repo25 worktree remove --force $wt25 2>&1
    }

    # Review round 6 sweep, the git-object pair. The stage-evidence gate (Get-SpecrewBoundaryStageEvidence,
    # shared-governance.ps1) lists the bound tree with `git ls-tree` from the project root - which lists the project's
    # own folder, relative to it - then reads a content row with `git show <tree>:<path>`, where the path is taken from
    # the repository's top level. In a project nested inside its repository the owed spec.md is listed but not read,
    # so the clarify evidence reads as unverifiable. Get-DiffPatchLines (scaffold-reviewer-artifacts.ps1) passed git's
    # top-relative path as a plain pathspec, which git takes relative to the project and as a glob.
    foreach ($spec26 in @(@{ Name = 'a nested project'; Repo = 'g26n'; Prefix = 'proj' }, @{ Name = 'control: a top-level project'; Repo = 'g26t'; Prefix = '' })) {
        Write-Host ("Case 26 ({0}): the stage-evidence gate reads a content row from the bound tree" -f $spec26.Name)
        $repo26 = New-SweepRepo $spec26.Repo
        $root26 = if ($spec26.Prefix) { [IO.Path]::Combine($repo26, $spec26.Prefix) } else { $repo26 }
        [IO.Directory]::CreateDirectory([IO.Path]::Combine($root26, 'specs', '207-nested')) | Out-Null
        [IO.File]::WriteAllText([IO.Path]::Combine($root26, 'specs', '207-nested', 'spec.md'), "# Spec`n`n## Clarifications`n`n### Session 2026-01-01`n`n- Q: none`n")
        $null = Save-SweepCommit $repo26 'spec'
        $tree26 = [string](& git -C $repo26 rev-parse 'HEAD^{tree}')
        $rootFull26 = (Resolve-Path -LiteralPath $root26).Path
        $ev26 = Get-SpecrewBoundaryStageEvidence -ProjectRoot $rootFull26 -Boundary 'clarify' -FeaturePath ([IO.Path]::Combine($rootFull26, 'specs', '207-nested')) -ArtifactStateId $tree26
        Assert-True ([bool]$ev26.Satisfied -and [bool]$ev26.Checked -and -not [bool]$ev26.Unverifiable) ("{0}: the clarify session in spec.md is read from the bound tree (satisfied: {1}; unverifiable: {2}; missing: {3})" -f $spec26.Name, $ev26.Satisfied, $ev26.Unverifiable, (@($ev26.Missing) -join ' | '))

        Write-Host ("Case 26b ({0}): the patch of one changed file is that file's patch only" -f $spec26.Name)
        [IO.Directory]::CreateDirectory([IO.Path]::Combine($root26, 'src')) | Out-Null
        [IO.File]::WriteAllText([IO.Path]::Combine($root26, 'src', 'one.ps1'), "1`n")
        $base26 = Save-SweepCommit $repo26 'base'
        [IO.File]::WriteAllText([IO.Path]::Combine($root26, 'src', 'one.ps1'), "1`n2`n")
        [IO.File]::WriteAllText([IO.Path]::Combine($root26, 'src', '[ab].ps1'), "x`n")
        [IO.File]::WriteAllText([IO.Path]::Combine($root26, 'src', 'a.ps1'), "y`n")
        $null = Save-SweepCommit $repo26 'head'
        $patch26 = & {
            . ([scriptblock]::Create($scaffoldFns23))
            $files = @((Get-DiffArtifacts -ProjectRoot $rootFull26 -BaselineRef $base26).Files)
            $result = [ordered]@{}
            foreach ($leaf in @('one.ps1', '[ab].ps1')) {
                $entry = @($files | Where-Object { ([string]$_.Path).EndsWith('src/' + $leaf, [StringComparison]::Ordinal) })
                $result[$leaf] = if ($entry.Count -eq 1) { @(Get-DiffPatchLines -ProjectRoot $rootFull26 -BaselineRef $base26 -Path ([string]$entry[0].Path) | Where-Object { ([string]$_).StartsWith('+++ ', [StringComparison]::Ordinal) }) } else { @('(not listed)') }
            }
            [pscustomobject]$result
        }
        $prefix26 = if ($spec26.Prefix) { $spec26.Prefix + '/' } else { '' }
        Assert-True (@($patch26.'one.ps1').Count -eq 1 -and [string]@($patch26.'one.ps1')[0] -ceq ('+++ b/' + $prefix26 + 'src/one.ps1')) ("{0}: src/one.ps1's patch is its own (got: [{1}])" -f $spec26.Name, (@($patch26.'one.ps1') -join ' | '))
        Assert-True (@($patch26.'[ab].ps1').Count -eq 1 -and [string]@($patch26.'[ab].ps1')[0] -ceq ('+++ b/' + $prefix26 + 'src/[ab].ps1')) ("{0}: src/[ab].ps1's patch is its own, its name never read as a pattern that matches src/a.ps1 (got: [{1}])" -f $spec26.Name, (@($patch26.'[ab].ps1') -join ' | '))
    }

    # Review round 6 sweep, the string-only sites. `git status --porcelain` names a path from the repository's top level;
    # these checks compare it with names relative to the project root, or classify it by patterns anchored there. In a
    # project nested inside its repository: the validator's dirty-artifact check (validate-governance.ps1
    # Get-IterationDirtyCanonicalArtifacts) saw no dirty iteration record; the gate preflight (gate-preflight.ps1) took
    # a .specrew record for product work; the lint gate (sync-boundary-state.ps1) returned the crew's own dirty file as
    # one it repaired; and neither working-tree check exempted the lint step's repairs - the closeout gate counted no
    # uncommitted implementation file at all.
    $fnValidate27 = Get-ScriptFunctionText 'extensions/specrew-speckit/scripts/validate-governance.ps1' @('Get-IterationCanonicalArtifactRelativePaths', 'Get-IterationDirtyCanonicalArtifacts')
    foreach ($spec27 in @(@{ Name = 'a nested project'; Repo = 'g27n'; Prefix = 'proj' }, @{ Name = 'control: a top-level project'; Repo = 'g27t'; Prefix = '' })) {
        Write-Host ("Case 27 ({0}): the working-tree checks read git's status paths as paths in this project" -f $spec27.Name)
        $repo27 = New-SweepRepo $spec27.Repo
        $root27 = if ($spec27.Prefix) { [IO.Path]::Combine($repo27, $spec27.Prefix) } else { $repo27 }
        $iter27 = [IO.Path]::Combine($root27, 'specs', '207-n', 'iterations', '001')
        [IO.Directory]::CreateDirectory($iter27) | Out-Null
        [IO.Directory]::CreateDirectory([IO.Path]::Combine($root27, 'docs')) | Out-Null
        [IO.Directory]::CreateDirectory([IO.Path]::Combine($root27, '.specrew')) | Out-Null
        [IO.File]::WriteAllText([IO.Path]::Combine($iter27, 'state.md'), "# State`n")
        [IO.File]::WriteAllText([IO.Path]::Combine($root27, '.specrew', 'notes.md'), "notes`n")
        [IO.File]::WriteAllText([IO.Path]::Combine($root27, 'docs', 'guide.md'), "#Fixable guide`n")
        [IO.File]::WriteAllText([IO.Path]::Combine($root27, 'docs', 'crew-note.md'), "# Note`n")
        $null = Save-SweepCommit $repo27 'base'
        $rootFull27 = (Resolve-Path -LiteralPath $root27).Path
        $iterFull27 = [IO.Path]::Combine($rootFull27, 'specs', '207-n', 'iterations', '001')

        [IO.File]::WriteAllText([IO.Path]::Combine($iter27, 'state.md'), "# State`n`nEdited.`n")
        $dirty27 = @(& { . ([scriptblock]::Create($fnValidate27)); Get-IterationDirtyCanonicalArtifacts -IterationDirectory $iterFull27 -ProjectRoot $rootFull27 })
        Assert-True (@($dirty27 | Where-Object { ([string]$_.Path).EndsWith('specs/207-n/iterations/001/state.md', [StringComparison]::Ordinal) }).Count -eq 1) ("{0}: the validator sees the iteration's state.md dirty (got: [{1}])" -f $spec27.Name, (@($dirty27 | ForEach-Object { $_.Path }) -join ' | '))
        $null = & git -C $repo27 checkout --quiet -- . 2>&1

        [IO.File]::WriteAllText([IO.Path]::Combine($root27, '.specrew', 'notes.md'), "notes`nmore`n")
        $status27 = @(Get-SpecrewGatePreflightStatus -ProjectRoot $rootFull27)
        $notes27 = @($status27 | Where-Object { ([string]$_.path).EndsWith('.specrew/notes.md', [StringComparison]::Ordinal) })
        Assert-True ($notes27.Count -eq 1 -and [string]$notes27[0].writer -ceq 'governance-record') ("{0}: the gate preflight classes .specrew/notes.md as a governance record (got: [{1}])" -f $spec27.Name, (@($status27 | ForEach-Object { '{0}={1}' -f $_.path, $_.writer }) -join ' | '))
        $null = & git -C $repo27 checkout --quiet -- . 2>&1

        # The lint step repairs docs/guide.md (clean before it) and docs/crew-note.md (the crew's own edit, dirty before it).
        [IO.File]::WriteAllText([IO.Path]::Combine($root27, 'docs', 'crew-note.md'), "# Note`n`n#Fixable crew edit`n")
        $changed27 = @('guide.md', 'crew-note.md' | ForEach-Object { [IO.Path]::Combine($rootFull27, 'docs', $_) })
        $gate27 = & {
            function Get-ChangedMarkdownFiles { param([string]$ProjectRoot) return $changed27 }
            function npx {
                $argList = @($args | ForEach-Object { [string]$_ })
                $global:LASTEXITCODE = 0
                if ($argList -contains '--fix') {
                    foreach ($rel in @($argList | Where-Object { $_ -match '\.md$' })) {
                        $full = [IO.Path]::Combine((Get-Location).Path, $rel)
                        $text = [IO.File]::ReadAllText($full)
                        $fixed = $text -replace '(?m)^#(?=[A-Za-z])', '# '
                        if ($fixed -cne $text) { [IO.File]::WriteAllText($full, $fixed, [Text.UTF8Encoding]::new($false)) }
                    }
                }
            }
            Invoke-PreBoundaryMarkdownLintGate -ProjectPath $rootFull27 2>$null
        }
        $repaired27 = [string[]]@(if ($null -ne $gate27 -and $gate27.PSObject.Properties['RepairedCleanPaths']) { @($gate27.RepairedCleanPaths) })
        Assert-True ($repaired27.Count -eq 1 -and ([string]$repaired27[0]).EndsWith('docs/guide.md', [StringComparison]::Ordinal)) ("{0}: the lint gate returns docs/guide.md only, never the crew's dirty docs/crew-note.md (got: [{1}])" -f $spec27.Name, ($repaired27 -join ' | '))
        $null = & git -C $repo27 checkout --quiet -- (($spec27.Prefix + '/docs/crew-note.md').TrimStart('/')) 2>&1
        $check27 = @((Invoke-SpecrewGatePreflight -ProjectRoot $rootFull27 -BoundaryType plan -LintRepairedPaths $repaired27).checks | Where-Object { $_.name -eq 'working-tree' })[0]
        Assert-True ([string]$check27.status -ceq 'pass') ("{0}: the gate preflight does not count the lint step's own repair (status: {1}; {2})" -f $spec27.Name, $check27.status, $check27.message)
        $closeErr27 = $null
        try { Invoke-PreFeatureCloseoutWorkingTreeGate -ProjectPath $rootFull27 -BoundaryType 'feature-closeout' -LintRepairedPaths $repaired27 3>$null } catch { $closeErr27 = $_.Exception.Message }
        Assert-True ($null -eq $closeErr27) ("{0}: the closeout gate does not count the lint step's own repair (refused: {1})" -f $spec27.Name, $closeErr27)
        $closeErrNoList27 = $null
        try { Invoke-PreFeatureCloseoutWorkingTreeGate -ProjectPath $rootFull27 -BoundaryType 'feature-closeout' 3>$null } catch { $closeErrNoList27 = $_.Exception.Message }
        Assert-True ($null -ne $closeErrNoList27 -and $closeErrNoList27.Contains('docs/guide.md')) ("{0}: without the repaired list the closeout gate refuses on the uncommitted docs/guide.md (refused: {1})" -f $spec27.Name, $closeErrNoList27)
    }

    # Review round 6 sweep, the string-only sites: specrew start's restart check. `git diff --name-only` names a changed
    # session-loaded file from the repository's top level; start's record of the files it wrote is keyed relative to the
    # project root, and the shared instructions file is compared as '.github/copilot-instructions.md' and read at the
    # baseline as `<commit>:.github/copilot-instructions.md`, a path from the top level. In a project nested inside its
    # repository a charter start wrote itself, and an instructions file whose only change is Specrew's managed block,
    # each recommended a restart.
    $fnStart28 = (Get-ScriptFunctionText 'scripts/specrew-start.ps1' @('Get-SessionLoadedPaths', 'Test-SessionLoadedFilesChanged', 'Get-RestartTriggerFiles')) + "`n`n" + $classifierFnsB6
    foreach ($spec28 in @(@{ Name = 'a nested project'; Repo = 'g28n'; Prefix = 'proj' }, @{ Name = 'control: a top-level project'; Repo = 'g28t'; Prefix = '' })) {
        Write-Host ("Case 28 ({0}): the restart check recognises start's own writes and the shared instructions file" -f $spec28.Name)
        $repo28 = New-SweepRepo $spec28.Repo
        $root28 = if ($spec28.Prefix) { [IO.Path]::Combine($repo28, $spec28.Prefix) } else { $repo28 }
        foreach ($dir28 in @('.github', '.squad/agents/planner')) { [IO.Directory]::CreateDirectory([IO.Path]::Combine($root28, $dir28)) | Out-Null }
        $instr28 = "# Instructions`n`nThe user's own text.`n`n<!-- >>> specrew-managed coordinator >>> -->`n{0}`n<!-- <<< specrew-managed coordinator <<< -->`n"
        [IO.File]::WriteAllText([IO.Path]::Combine($root28, '.github', 'copilot-instructions.md'), ($instr28 -f 'old managed text'))
        [IO.File]::WriteAllText([IO.Path]::Combine($root28, 'README.md'), "# Base`n")
        $base28 = Save-SweepCommit $repo28 'base'
        $charter28 = "# Planner`n`nWritten by start.`n"
        [IO.File]::WriteAllText([IO.Path]::Combine($root28, '.squad', 'agents', 'planner', 'charter.md'), $charter28)
        [IO.File]::WriteAllText([IO.Path]::Combine($root28, '.github', 'copilot-instructions.md'), ($instr28 -f 'new managed text'))
        $null = Save-SweepCommit $repo28 'start writes'
        $rootFull28 = (Resolve-Path -LiteralPath $root28).Path
        $record28 = @{ '.squad/agents/planner/charter.md' = (Get-SpecrewStartWrittenContentHash -Content $charter28) }
        $run28 = & {
            . ([scriptblock]::Create($fnStart28))
            $changed = @(Test-SessionLoadedFilesChanged -ResolvedProjectPath $rootFull28 -BaselineCommitHash $base28)
            [pscustomobject]@{
                Changed  = $changed
                Triggers = @(Get-RestartTriggerFiles -ResolvedProjectPath $rootFull28 -BaselineCommitHash $base28 -ChangedFiles $changed -StartWrittenFiles $record28)
            }
        }
        Assert-True (@($run28.Changed).Count -eq 2) ("{0}: both session-loaded files are listed as changed (got: [{1}])" -f $spec28.Name, (@($run28.Changed) -join ' | '))
        Assert-True (@($run28.Triggers).Count -eq 0) ("{0}: neither start's own charter nor a managed-block-only instructions change recommends a restart (triggers: [{1}])" -f $spec28.Name, (@($run28.Triggers) -join ' | '))
    }

    $child25 = Join-Path $work 'trunk-child.ps1'
    [IO.File]::WriteAllText($child25, @'
param([string]$Orchestrator, [string]$Project)
$ErrorActionPreference = 'Stop'
. $Orchestrator
$baseline = $null; $err = ''
try { $baseline = Resolve-ContinuousCoReviewWorktreeBaseline -RepoRoot $Project } catch { $err = [string]$_.Exception.Message }
[ordered]@{ Baseline = [string]$baseline; Error = $err } | ConvertTo-Json -Compress
'@, [Text.UTF8Encoding]::new($false))
    foreach ($spec25b in @(@{ Name = 'a nested project'; Repo = 'g25bn'; Prefix = 'proj' }, @{ Name = 'control: a top-level project'; Repo = 'g25bt'; Prefix = '' })) {
        Write-Host ("Case 25b ({0}): the review baseline uses the project's configured co_review_trunk" -f $spec25b.Name)
        $repo25b = New-SweepRepo $spec25b.Repo
        $root25b = if ($spec25b.Prefix) { [IO.Path]::Combine($repo25b, $spec25b.Prefix) } else { $repo25b }
        [IO.Directory]::CreateDirectory([IO.Path]::Combine($root25b, '.specrew')) | Out-Null
        [IO.File]::WriteAllText([IO.Path]::Combine($root25b, '.specrew', 'config.yml'), "co_review_trunk: base-line`n")
        [IO.File]::WriteAllText([IO.Path]::Combine($root25b, 'a.txt'), "a`n")
        $commitA = Save-SweepCommit $repo25b 'A on main'
        $null = & git -C $repo25b checkout --quiet -b base-line 2>&1
        [IO.File]::WriteAllText([IO.Path]::Combine($root25b, 'b.txt'), "b`n")
        $commitB = Save-SweepCommit $repo25b 'B on base-line'
        $null = & git -C $repo25b checkout --quiet -b feature 2>&1
        [IO.File]::WriteAllText([IO.Path]::Combine($root25b, 'c.txt'), "c`n")
        $null = Save-SweepCommit $repo25b 'C on feature'
        $out25b = @(& pwsh -NoProfile -File $child25 -Orchestrator (Join-Path $repoRoot 'scripts/internal/continuous-co-review/worktree-review-orchestrator.ps1') -Project (Resolve-Path -LiteralPath $root25b).Path 2>&1 | ForEach-Object { [string]$_ })
        $result25b = $null
        try { $result25b = ($out25b | Where-Object { $_ -match '^\{"Baseline"' } | Select-Object -Last 1) | ConvertFrom-Json } catch { $null = $_ }
        Assert-True ($null -ne $result25b -and [string]$result25b.Baseline -ceq $commitB) ("{0}: the baseline is the merge-base with the configured base-line ({1}), not with main ({2}) (got: [{3}]; error: [{4}]; child: {5})" -f $spec25b.Name, $commitB, $commitA, $(if ($result25b) { $result25b.Baseline }), $(if ($result25b) { $result25b.Error }), $(if ($null -eq $result25b) { ($out25b | Select-Object -Last 3) -join ' | ' } else { 'ok' }))
    }

    # Review round 7, finding-cfee449e4a05f2cf. The digest key's index-mode map was a PowerShell hashtable, which compares
    # its string keys without case. On a case-sensitive checkout git lists 'src/Foo.sh' before 'src/foo.sh', so the second
    # mode overwrote the first and both paths keyed with it: 'update-index --chmod=+x -- src/Foo.sh' on a staged file under
    # core.filemode=false left the key unchanged (HEAD, porcelain letters, size and mtime are all unchanged), and the cached
    # digest (-AllowCache, the Stop-hook path) returned the previous tree. A case-sensitive checkout cannot exist on Windows;
    # the control, one staged file with no case twin, runs everywhere.
    $specs29 = @(@{ Name = 'control: one staged file, no case twin'; Repo = 'g29c'; Files = @('src/Bar.sh'); Chmod = 'src/Bar.sh' })
    if (-not $IsWindows) {
        $specs29 = @(@{ Name = 'two staged files differing only in case, the first listed made executable'; Repo = 'g29'; Files = @('src/Foo.sh', 'src/foo.sh'); Chmod = 'src/Foo.sh' }) + $specs29
    }
    foreach ($spec29 in $specs29) {
        Write-Host ("Case 29 ({0}): the digest cache key sees an index-mode change" -f $spec29.Name)
        $repo29 = New-SweepRepo $spec29.Repo
        $null = & git -C $repo29 config core.filemode false 2>&1
        [IO.Directory]::CreateDirectory([IO.Path]::Combine($repo29, 'src')) | Out-Null
        foreach ($rel29 in $spec29.Files) { Set-Case22File ([IO.Path]::Combine($repo29, $rel29)) "echo one`n" 0 }
        $null = Save-SweepCommit $repo29 'base'
        foreach ($rel29 in $spec29.Files) {
            Set-Case22File ([IO.Path]::Combine($repo29, $rel29)) "echo two, longer`n" 10
            $null = & git -C $repo29 add -- $rel29 2>&1
        }
        $k1 = Get-ContinuousCoReviewDigestWorktreeKey -RepoRoot $repo29
        $null = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $repo29 -AllowCache
        $null = & git -C $repo29 update-index --chmod=+x -- $spec29.Chmod 2>&1
        $modes29 = @(& git -C $repo29 ls-files -s -- 'src' 2>$null | ForEach-Object { [string]$_ })
        $k2 = Get-ContinuousCoReviewDigestWorktreeKey -RepoRoot $repo29
        $cached = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $repo29 -AllowCache
        $direct = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $repo29
        Assert-True (@($modes29 | Where-Object { $_ -match '^100755 ' }).Count -eq 1) ("{0}: the index now holds exactly one executable entry (index: [{1}])" -f $spec29.Name, ($modes29 -join ' | '))
        Assert-True (-not [string]::IsNullOrEmpty($k1) -and $k1 -cne $k2) ("{0}: the key after 'update-index --chmod=+x -- {1}' differs (key1 {2}, key2 {3})" -f $spec29.Name, $spec29.Chmod, $k1, $k2)
        Assert-True ([bool]$direct.ok -and [string]$cached.tree_id -ceq [string]$direct.tree_id) ("{0}: the cached digest after the mode change is the current tree (cached {1}; direct {2})" -f $spec29.Name, $cached.tree_id, $direct.tree_id)
    }

    # Review round 7 sweep, C1. Test-ReviewCitedFilesInTree kept the Tree Under Review's paths and the cited paths in
    # PowerShell hashtables, which compare keys without case. A git tree is exact about case, so two citations differing
    # only in case folded into one check, and a citation whose case twin was in the tree read as found. On a case-sensitive
    # checkout that let a cited file present only in the working tree pass as delivered (the Shape-5 case). A cited spelling
    # that is not in the tree is on disk only when that exact spelling is listed: a case-insensitive volume finds the
    # tree's own file under a wrong-case citation, which is not a working-tree-only file.
    Write-Host 'Case 30a: two citations differing only in case are two checks, and a wrong-case citation of a tree file is unresolved, not missing'
    $repo30 = New-SweepRepo 'g30'
    Write-SweepFile $repo30 'src/Foo.ps1' "Write-Output 1`n"
    $null = Save-SweepCommit $repo30 'cited'
    $tree30 = [string](& git -C $repo30 rev-parse 'HEAD^{tree}')
    $review30 = @('# Review', '', ('**Tree Under Review**: `{0}`' -f $tree30), '', '- The change touches src/Foo.ps1 as planned.', '- It also names src/foo.ps1.')
    $cite30 = Test-ReviewCitedFilesInTree -ReviewLines $review30 -ProjectRoot $repo30
    Assert-True ([bool]$cite30.TreeResolved -and [int]$cite30.CheckedCount -eq 2) ("both spellings are checked (checked: {0})" -f $cite30.CheckedCount)
    Assert-True (@($cite30.MissingProduction).Count -eq 0) ("no citation reads as delivered from the working tree only (missing: [{0}])" -f (@($cite30.MissingProduction) -join ' | '))
    Assert-True ((@($cite30.UnresolvedCited) -join '|') -ceq 'src/foo.ps1') ("only the wrong-case citation is unresolved; the exact citation src/Foo.ps1 is found (unresolved: [{0}])" -f (@($cite30.UnresolvedCited) -join ' | '))
    if (-not $IsWindows) {
        Write-Host 'Case 30b (off Windows): a cited file present only in the working tree is missing, though its case twin is in the tree'
        $repo30b = New-SweepRepo 'g30b'
        Write-SweepFile $repo30b 'src/Foo.ps1' "Write-Output 1`n"
        $null = Save-SweepCommit $repo30b 'cited'
        Write-SweepFile $repo30b 'src/foo.ps1' "Write-Output 2`n"
        $tree30b = [string](& git -C $repo30b rev-parse 'HEAD^{tree}')
        $review30b = @('# Review', '', ('**Tree Under Review**: `{0}`' -f $tree30b), '', '- The change delivers src/foo.ps1.')
        $cite30b = Test-ReviewCitedFilesInTree -ReviewLines $review30b -ProjectRoot $repo30b
        Assert-True ((@($cite30b.MissingProduction) -join '|') -ceq 'src/foo.ps1') ("src/foo.ps1, untracked beside the committed src/Foo.ps1, reads as missing from the tree (missing: [{0}]; unresolved: [{1}])" -f (@($cite30b.MissingProduction) -join ' | '), (@($cite30b.UnresolvedCited) -join ' | '))
    }

    # Review round 7 sweep, C2. Get-ChangedMarkdownFiles deduplicated its working-tree list with -notcontains, which
    # compares without case: on a case-sensitive checkout the second of two changed markdown files differing only in case
    # was dropped and never linted. A case-sensitive checkout cannot exist on Windows; the control, one changed file listed
    # once, runs everywhere.
    Write-Host 'Case 31: the lint list keeps every changed markdown file by its own name, each once'
    $repo31 = New-SweepRepo 'g31'
    Write-SweepFile $repo31 'README.md' "# Base`n"
    $null = Save-SweepCommit $repo31 'base'
    $files31 = @('docs/notes.md')
    if (-not $IsWindows) { $files31 += 'docs/Notes.md' }
    foreach ($rel31 in $files31) { Write-SweepFile $repo31 $rel31 "# Notes`n" }
    $md31 = @(Get-ChangedMarkdownFiles -ProjectRoot $repo31 | ForEach-Object { [IO.Path]::GetRelativePath($repo31, [string]$_).Replace([IO.Path]::DirectorySeparatorChar, '/') } | Sort-Object -CaseSensitive)
    $want31 = @($files31 | Sort-Object -CaseSensitive)
    Assert-True (($md31 -join '|') -ceq ($want31 -join '|')) ("the lint list is exactly [{0}] (got: [{1}])" -f ($want31 -join ' | '), ($md31 -join ' | '))

    # Review round 7 sweep, C3. Get-IterationDirtyCanonicalArtifacts lowercased the canonical record paths and each status
    # path before comparing them. On a case-sensitive checkout an edited 'State.md' beside a clean 'state.md' read as the
    # iteration's state record (a false dirty-record refusal). The lowercasing also carried a real case: where git says
    # core.ignorecase=true (git sets it at init or clone on a case-insensitive volume), the index can hold a record under
    # another spelling, and on that volume 'State.md' is the state record; that is kept. Cases 32a and 32b are controls
    # and run everywhere; 32c needs a case-sensitive checkout.
    $fn32 = Get-ScriptFunctionText 'extensions/specrew-speckit/scripts/validate-governance.ps1' @('Get-IterationDirtyCanonicalArtifacts', 'Get-IterationCanonicalArtifactRelativePaths')
    $specs32 = @(
        @{ Name = '32a: an edited state.md is a dirty record'; Repo = 'g32a'; IgnoreCase = $null; Files = @('state.md'); Edit = 'state.md'; Want = 'specs/f/iterations/001/state.md' },
        @{ Name = '32b: under core.ignorecase=true an edited record held as State.md is the dirty state record'; Repo = 'g32b'; IgnoreCase = 'true'; Files = @('State.md'); Edit = 'State.md'; Want = 'specs/f/iterations/001/State.md' }
    )
    if (-not $IsWindows) {
        $specs32 += @{ Name = '32c (off Windows): on a case-sensitive checkout an edited State.md beside a clean state.md is not the state record'; Repo = 'g32c'; IgnoreCase = 'false'; Files = @('state.md', 'State.md'); Edit = 'State.md'; Want = '' }
    }
    foreach ($spec32 in $specs32) {
        Write-Host ("Case {0}" -f $spec32.Name)
        $repo32 = New-SweepRepo $spec32.Repo
        if ($null -ne $spec32.IgnoreCase) { $null = & git -C $repo32 config core.ignorecase $spec32.IgnoreCase 2>&1 }
        $iter32 = [IO.Path]::Combine($repo32, 'specs', 'f', 'iterations', '001')
        [IO.Directory]::CreateDirectory($iter32) | Out-Null
        foreach ($file32 in $spec32.Files) { [IO.File]::WriteAllText([IO.Path]::Combine($iter32, $file32), "# $file32`n") }
        $null = Save-SweepCommit $repo32 'iteration'
        [IO.File]::WriteAllText([IO.Path]::Combine($iter32, $spec32.Edit), "# $($spec32.Edit), edited`n")
        $dirty32 = & { . ([scriptblock]::Create($fn32)); @(Get-IterationDirtyCanonicalArtifacts -IterationDirectory $iter32 -ProjectRoot $repo32) }
        $got32 = (@($dirty32) | ForEach-Object { [string]$_.Path }) -join '|'
        Assert-True ($got32 -ceq $spec32.Want) ("{0}: the dirty records are [{1}] (got: [{2}])" -f $spec32.Name, $spec32.Want, $got32)
    }

    # Review round 7 sweep, the structural guard (narrow form). Inside one function that calls a shared git reader, a value
    # is tainted when it comes from that reader: a variable assigned from a reader variable's .Records or .Entries, a foreach
    # variable over a tainted expression, and any variable assigned from an expression holding a tainted variable. A tainted
    # value must not meet a case-insensitive compare: an index, ContainsKey, Add or Remove on a variable initialised with @{}
    # (a PowerShell hashtable); -contains or -notcontains with it on the right, -in or -notin with it on the left; or
    # ToLower, ToLowerInvariant, ToUpper or ToUpperInvariant called on it. At 3346d8b16 (before the round 7 fix and the
    # sweep) this found exactly the round's finding and C1, C2 and C3 (5 constructs at 4 sites) and nothing else; the self
    # check below holds one copy of each shape. Its limit: a path that reaches a function as a parameter, or code outside a
    # function, is not traced.
    function Find-SweepCaseFoldedGitPathUse {
        param([string]$Root, [string[]]$RelativeFiles)
        $readers = 'Invoke-SpecrewGitNulRecords', 'Get-SpecrewGitStatusEntries', 'Invoke-SpecrewGitValue'
        $found = [Collections.Generic.List[string]]::new()
        foreach ($relFile in $RelativeFiles) {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile([IO.Path]::Combine($Root, $relFile), [ref]$null, [ref]$null)
            foreach ($fn in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
                $owned = { param($n) $p = $n.Parent; while ($p) { if ($p -is [System.Management.Automation.Language.FunctionDefinitionAst]) { return ($p -eq $fn) }; $p = $p.Parent }; return $false }
                $body = $fn.Body
                if (@($body.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -in $readers }, $true) | Where-Object { & $owned $_ }).Count -eq 0) { continue }
                $assigns = @($body.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left -is [System.Management.Automation.Language.VariableExpressionAst] }, $true) | Where-Object { & $owned $_ })
                $loops = @($body.FindAll({ param($n) $n -is [System.Management.Automation.Language.ForEachStatementAst] }, $true) | Where-Object { & $owned $_ })
                $readerVars = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
                foreach ($as in $assigns) { if (@($as.Right.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -in $readers }, $true)).Count -gt 0) { [void]$readerVars.Add($as.Left.VariablePath.UserPath) } }
                $tainted = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
                $isTainted = {
                    param($expr)
                    if ($null -eq $expr) { return $false }
                    foreach ($m in @($expr.FindAll({ param($n) $n -is [System.Management.Automation.Language.MemberExpressionAst] }, $true))) {
                        if ([string]$m.Member.Extent.Text -in 'Records', 'Entries' -and $m.Expression -is [System.Management.Automation.Language.VariableExpressionAst] -and $readerVars.Contains($m.Expression.VariablePath.UserPath)) { return $true }
                    }
                    foreach ($v in @($expr.FindAll({ param($n) $n -is [System.Management.Automation.Language.VariableExpressionAst] }, $true))) { if ($tainted.Contains($v.VariablePath.UserPath)) { return $true } }
                    return $false
                }
                do {
                    $before = $tainted.Count
                    foreach ($as in $assigns) { if (-not $readerVars.Contains($as.Left.VariablePath.UserPath) -and (& $isTainted $as.Right)) { [void]$tainted.Add($as.Left.VariablePath.UserPath) } }
                    foreach ($fe in $loops) { if (& $isTainted $fe.Condition) { [void]$tainted.Add($fe.Variable.VariablePath.UserPath) } }
                } while ($tainted.Count -gt $before)
                if ($tainted.Count -eq 0) { continue }
                $hashVars = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
                foreach ($as in $assigns) { if ($as.Right.Extent.Text.Trim() -ceq '@{}') { [void]$hashVars.Add($as.Left.VariablePath.UserPath) } }
                $note = { param($node, $kind) $found.Add(('{0}:{1} [{2}] {3}' -f $relFile, $node.Extent.StartLineNumber, $fn.Name, $kind)) }
                foreach ($ix in @($body.FindAll({ param($n) $n -is [System.Management.Automation.Language.IndexExpressionAst] }, $true) | Where-Object { & $owned $_ })) {
                    if ($ix.Target -is [System.Management.Automation.Language.VariableExpressionAst] -and $hashVars.Contains($ix.Target.VariablePath.UserPath) -and (& $isTainted $ix.Index)) { & $note $ix 'hashtable-index' }
                }
                foreach ($inv in @($body.FindAll({ param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] }, $true) | Where-Object { & $owned $_ })) {
                    $member = [string]$inv.Member.Extent.Text
                    if ($member -in 'ContainsKey', 'Add', 'Remove' -and $inv.Expression -is [System.Management.Automation.Language.VariableExpressionAst] -and $hashVars.Contains($inv.Expression.VariablePath.UserPath) -and $inv.Arguments.Count -ge 1 -and (& $isTainted $inv.Arguments[0])) { & $note $inv "hashtable-$member" }
                    if ($member -in 'ToLower', 'ToLowerInvariant', 'ToUpper', 'ToUpperInvariant' -and (& $isTainted $inv.Expression)) { & $note $inv $member }
                }
                foreach ($bin in @($body.FindAll({ param($n) $n -is [System.Management.Automation.Language.BinaryExpressionAst] }, $true) | Where-Object { & $owned $_ })) {
                    $op = [string]$bin.Operator
                    if ($op -in 'Icontains', 'Inotcontains' -and (& $isTainted $bin.Right)) { & $note $bin ('-' + $op.Substring(1).ToLowerInvariant()) }
                    if ($op -in 'Iin', 'Inotin' -and (& $isTainted $bin.Left)) { & $note $bin ('-' + $op.Substring(1).ToLowerInvariant()) }
                }
            }
        }
        return @($found)
    }

    # Round 8, finding-904cecaf0412e15b (E156). The lint step keeps the hash of each file before its fix pass in a
    # PowerShell hashtable, which compares its keys without case. On a case-sensitive checkout two files that differ only in
    # case share one entry: the one listed last overwrites it. When the repaired file ends up with its twin's bytes, the
    # repair is missed, and the boundary then refuses over the lint step's own change; listed the other way round, the
    # untouched twin is named as repaired. A case-sensitive checkout cannot exist on Windows; the control, one file with no
    # case twin, runs everywhere.
    $specs34 = @(@{ Name = 'control: one repaired file, no case twin'; Files = @(, @('docs/Guide.md', "#Same heading`n")); Order = @('docs/Guide.md'); Repaired = @('docs/Guide.md') })
    if (-not $IsWindows) {
        # Pairs, not a hashtable literal: that folds the two names into one key as well.
        $twins34 = @(@('docs/Guide.md', "#Same heading`n"), @('docs/guide.md', "# Same heading`n"))
        $specs34 = @(
            @{ Name = 'two files differing only in case, the repaired one listed first'; Files = $twins34; Order = @('docs/Guide.md', 'docs/guide.md'); Repaired = @('docs/Guide.md') },
            @{ Name = 'two files differing only in case, the repaired one listed last'; Files = $twins34; Order = @('docs/guide.md', 'docs/Guide.md'); Repaired = @('docs/Guide.md') }
        ) + $specs34
    }
    foreach ($spec34 in $specs34) {
        Write-Host ("Case 34 ({0}): the lint step names exactly the files its fix pass changed" -f $spec34.Name)
        $dir34 = [IO.Path]::Combine($work, 'g34-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
        [IO.Directory]::CreateDirectory([IO.Path]::Combine($dir34, 'docs')) | Out-Null
        foreach ($pair34 in $spec34.Files) { [IO.File]::WriteAllText([IO.Path]::Combine($dir34, [string]$pair34[0]), [string]$pair34[1], [Text.UTF8Encoding]::new($false)) }
        $targets34 = @($spec34.Order | ForEach-Object { [IO.Path]::Combine($dir34, $_) })
        $lint34 = & {
            function npx {
                $argList = @($args | ForEach-Object { [string]$_ })
                $global:LASTEXITCODE = 0
                if ($argList -contains '--fix') {
                    foreach ($rel in @($argList | Where-Object { $_ -match '\.md$' })) {
                        $full = [IO.Path]::Combine((Get-Location).Path, $rel)
                        $text = [IO.File]::ReadAllText($full)
                        $fixed = $text -replace '(?m)^#(?=[A-Za-z])', '# '
                        if ($fixed -cne $text) { [IO.File]::WriteAllText($full, $fixed, [Text.UTF8Encoding]::new($false)) }
                    }
                }
            }
            Invoke-MarkdownLintAutoFix -MarkdownFiles $targets34 -ProjectRoot $dir34
        }
        $fixed34 = @(if ($null -ne $lint34) { @($lint34.AutoFixedFiles) })
        $got34 = @($fixed34 | ForEach-Object { [IO.Path]::GetRelativePath($dir34, [string]$_).Replace([IO.Path]::DirectorySeparatorChar, '/') } | Sort-Object -CaseSensitive)
        Assert-True ((@($got34) -join '|') -ceq (@($spec34.Repaired) -join '|')) ("{0}: the repaired files are exactly [{1}] (got: [{2}])" -f $spec34.Name, (@($spec34.Repaired) -join ' | '), (@($got34) -join ' | '))
    }

    # E170, found by E156's sweep (round 8): the closed-iteration seal (Test-SpecrewIterationSealIntegrity) builds the
    # iteration folder's current file list in a PowerShell hashtable, which folds case. On a case-sensitive checkout a case
    # twin of a sealed file, holding that file's sealed bytes, overwrites its entry when it is listed after it: the sealed
    # file's own change is not reported, nor is the twin as an addition, so a closed iteration's records can change
    # unseen. Which twin is listed last depends on the file system's order, so the case runs with the change on either
    # spelling. The control, one file changed with no twin, runs everywhere.
    $specs35 = @(@{ Name = 'control: one file changed, no case twin'; Changed = 'Notes.md'; Twin = $null })
    if (-not $IsWindows) {
        $specs35 = @(
            @{ Name = 'the upper-case spelling changed, its lower-case twin holds the original'; Changed = 'Notes.md'; Twin = 'notes.md' },
            @{ Name = 'the lower-case spelling changed, its upper-case twin holds the original'; Changed = 'notes.md'; Twin = 'Notes.md' }
        ) + $specs35
    }
    foreach ($spec35 in $specs35) {
        Write-Host ("Case 35 ({0}): the closed-iteration seal reports a changed file" -f $spec35.Name)
        $iter35 = [IO.Path]::Combine($work, 'g35-' + [guid]::NewGuid().ToString('N').Substring(0, 6), 'specs', '207-n', 'iterations', '001')
        [IO.Directory]::CreateDirectory($iter35) | Out-Null
        [IO.File]::WriteAllText([IO.Path]::Combine($iter35, $spec35.Changed), "original`n")
        $null = Write-SpecrewIterationSeal -IterationDirectory $iter35 -Feature '207-n' -Iteration '001'
        if ($spec35.Twin) { [IO.File]::WriteAllText([IO.Path]::Combine($iter35, $spec35.Twin), "original`n") }
        [IO.File]::WriteAllText([IO.Path]::Combine($iter35, $spec35.Changed), "changed`n")
        $seal35 = Test-SpecrewIterationSealIntegrity -IterationDirectory $iter35
        Assert-True ([bool]$seal35.checked -and (@($seal35.drifted) -ccontains $spec35.Changed)) ("{0}: the seal reports {1} as changed (drifted: [{2}]; added: [{3}])" -f $spec35.Name, $spec35.Changed, (@($seal35.drifted) -join ' | '), (@($seal35.added) -join ' | '))
        if ($spec35.Twin) {
            Assert-True (@($seal35.added) -ccontains $spec35.Twin) ("{0}: the seal reports the twin {1} as added (added: [{2}])" -f $spec35.Name, $spec35.Twin, (@($seal35.added) -join ' | '))
        }
    }

    # E171, found by E156's sweep (round 8): the deployed extension's integrity marker (Test-SpecrewDeployedExtensionIntegrity)
    # builds the extension folder's current file list in a PowerShell hashtable, which folds case. On a case-sensitive
    # checkout a case twin of a managed file, holding that file's recorded bytes, overwrites its entry when it is listed
    # after it, and the managed file's own change is not reported: a changed governance script reads as intact. The
    # control, one file changed with no twin, runs everywhere.
    $specs36 = @(@{ Name = 'control: one file changed, no case twin'; Changed = 'Gate.ps1'; Twin = $null })
    if (-not $IsWindows) {
        $specs36 = @(
            @{ Name = 'the upper-case spelling changed, its lower-case twin holds the original'; Changed = 'Gate.ps1'; Twin = 'gate.ps1' },
            @{ Name = 'the lower-case spelling changed, its upper-case twin holds the original'; Changed = 'gate.ps1'; Twin = 'Gate.ps1' }
        ) + $specs36
    }
    foreach ($spec36 in $specs36) {
        Write-Host ("Case 36 ({0}): the extension marker reports a changed file" -f $spec36.Name)
        $dir36 = [IO.Path]::Combine($work, 'g36-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
        $ext36 = [IO.Path]::Combine($dir36, '.specify', 'extensions', 'specrew-speckit', 'scripts')
        [IO.Directory]::CreateDirectory($ext36) | Out-Null
        [IO.File]::WriteAllText([IO.Path]::Combine($ext36, $spec36.Changed), "original`n")
        $null = Write-SpecrewDeployedExtensionMarker -ProjectRoot $dir36 -SpecrewVersion 'test'
        if ($spec36.Twin) { [IO.File]::WriteAllText([IO.Path]::Combine($ext36, $spec36.Twin), "original`n") }
        [IO.File]::WriteAllText([IO.Path]::Combine($ext36, $spec36.Changed), "changed`n")
        $integrity36 = Test-SpecrewDeployedExtensionIntegrity -ProjectRoot $dir36
        Assert-True ([bool]$integrity36.checked -and (@($integrity36.drifted) -ccontains ('scripts/' + $spec36.Changed))) ("{0}: the extension marker reports scripts/{1} as changed (drifted: [{2}]; missing: [{3}])" -f $spec36.Name, $spec36.Changed, (@($integrity36.drifted) -join ' | '), (@($integrity36.missing) -join ' | '))
    }

    Write-Host 'Case 33a: the case-fold guard finds each shape the round 7 sweep fixed, and not its ordinal form'
    $guardDir33 = [IO.Path]::Combine($work, 'g33')
    [IO.Directory]::CreateDirectory($guardDir33) | Out-Null
    $fixture33 = @'
function Fixture-DigestKey { $run = Invoke-SpecrewGitNulRecords -ProjectRoot . -Arguments @('ls-files'); $modes = @{}; foreach ($e in @($run.Records)) { $tab = $e.IndexOf([char]9); $modes[$e.Substring($tab + 1)] = 'x' } }
function Fixture-CitedSet { $run = Invoke-SpecrewGitNulRecords -ProjectRoot . -Arguments @('ls-tree'); $tracked = @($run.Records); $set = @{}; foreach ($t in $tracked) { $set[$t] = $true } }
function Fixture-MarkdownList { $run = Invoke-SpecrewGitNulRecords -ProjectRoot . -Arguments @('ls-files'); $list = [System.Collections.Generic.List[string]]::new(); foreach ($r in @($run.Records)) { $abs = [System.IO.Path]::Combine('.', $r); if ($list -notcontains $abs) { $list.Add($abs) } } }
function Fixture-DirtyRecords { $status = Get-SpecrewGitStatusEntries -ProjectRoot .; $canon = @('a/state.md'); foreach ($entry in @($status.Entries)) { $p = [string]$entry.Path; if ($p.ToLowerInvariant() -notin $canon) { continue } } }
function Fixture-Ordinal { $run = Invoke-SpecrewGitNulRecords -ProjectRoot . -Arguments @('ls-files'); $set = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal); $list = [System.Collections.Generic.List[string]]::new(); foreach ($r in @($run.Records)) { [void]$set.Add($r); if ($list -cnotcontains $r) { $list.Add($r) } } }
'@
    [IO.File]::WriteAllText([IO.Path]::Combine($guardDir33, 'fixture.ps1'), $fixture33, [Text.UTF8Encoding]::new($false))
    $selfHits33 = @(Find-SweepCaseFoldedGitPathUse -Root $guardDir33 -RelativeFiles @('fixture.ps1'))
    foreach ($fixtureFn in 'Fixture-DigestKey', 'Fixture-CitedSet', 'Fixture-MarkdownList', 'Fixture-DirtyRecords') {
        Assert-True (@($selfHits33 | Where-Object { $_.Contains(" [$fixtureFn] ") }).Count -ge 1) ("the guard finds the shape in {0} (hits: [{1}])" -f $fixtureFn, ($selfHits33 -join ' | '))
    }
    Assert-True (@($selfHits33 | Where-Object { $_.Contains(' [Fixture-Ordinal] ') }).Count -eq 0) ("the guard passes the ordinal form (hits: [{0}])" -f ($selfHits33 -join ' | '))

    Write-Host 'Case 33b: no shipped function compares a path a shared git reader gave without case'
    # The shipped folders as the file system lists them (a sweep copy need not be a git checkout); test folders excluded.
    $shipped33 = @(foreach ($top33 in 'scripts', 'extensions', 'hosts', 'templates') {
            $dir33 = [IO.Path]::Combine($repoRoot, $top33)
            if ([IO.Directory]::Exists($dir33)) { [IO.Directory]::EnumerateFiles($dir33, '*', [IO.SearchOption]::AllDirectories) }
        }) + @([IO.Directory]::EnumerateFiles($repoRoot, '*.psm1')) |
        ForEach-Object { [IO.Path]::GetRelativePath($repoRoot, $_).Replace([IO.Path]::DirectorySeparatorChar, '/') } |
        Where-Object { $_ -cmatch '\.psm?1$' -and $_ -cnotmatch '(^|/)tests/' }
    $guardHits33 = @(Find-SweepCaseFoldedGitPathUse -Root $repoRoot -RelativeFiles $shipped33)
    Assert-True ($shipped33.Count -gt 100 -and $guardHits33.Count -eq 0) ("no case-insensitive compare of a git-read path in {0} shipped files (hits: [{1}])" -f $shipped33.Count, ($guardHits33 -join ' | '))
}
finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($script:Failures.Count -gt 0) {
    Write-Host ("git path reads sweep: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
Write-Host ("git path reads sweep: all {0} assertions pass" -f $script:AssertionCount) -ForegroundColor Green
exit 0
