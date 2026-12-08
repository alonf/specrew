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
