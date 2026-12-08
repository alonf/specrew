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
    foreach ($rel in $proposals7.Values) { Write-SweepFile $repo7 $rel $baseText7 }
    $null = Save-SweepCommit $repo7 'base'
    $null = & git -C $repo7 update-ref refs/remotes/origin/main HEAD 2>&1
    $null = & git -C $repo7 checkout --quiet -B feature/post-ship 2>&1
    foreach ($rel in $proposals7.Values) { Write-SweepFile $repo7 $rel $editText7 }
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
