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
