#requires -Version 7.0
# specrew-test-home: not-a-writer - loads the worktree navigator and runs its coverage-delta predicate on temp git repositories; runs no Specrew entry point
#
# Feature 207 round 2 sweep (reader 6; the reviewer session's ruling, with finding-711a4cc7460f83fa, rework on T011).
# Test-ReviewCampaignCoverageDeltaHasImplementation (worktree-navigator.ps1) read the committed delta with
# `diff --name-only` and the working tree with plain `status --porcelain`, both without -z: a non-ASCII path came back
# octal-escaped (core.quotepath), so the path the predicate names as implementation was not the file's path.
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
. (Join-Path $repoRoot 'scripts/internal/continuous-co-review/worktree-navigator.ps1')

function New-FeatureRepo {
    # main holds README.md (and -OnMain, if given); HEAD is a feature branch on top of it
    param([string]$Label, [string]$OnMain)
    $root = Join-Path $script:Work $Label
    [IO.Directory]::CreateDirectory((Join-Path $root 'src')) | Out-Null
    $null = & git -C $root init --quiet -b main 2>&1
    $null = & git -C $root config user.email 'test@example.com'
    $null = & git -C $root config user.name 'Test'
    $null = & git -C $root config core.autocrlf false
    [IO.File]::WriteAllText((Join-Path $root 'README.md'), "# Fixture`n", [Text.UTF8Encoding]::new($false))
    if ($OnMain) { [IO.File]::WriteAllText((Join-Path $root $OnMain), "export const m = 0;`n", [Text.UTF8Encoding]::new($false)) }
    $null = & git -C $root add -A 2>&1
    $null = & git -C $root commit --quiet -m base 2>&1
    $null = & git -C $root checkout --quiet -b feature 2>&1
    return $root
}

$script:Work = Join-Path ([IO.Path]::GetTempPath()) ('f207-r6-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    [IO.Directory]::CreateDirectory($script:Work) | Out-Null

    $committedName = 'src/na' + [char]0x00EF + 've.ts'
    $root = New-FeatureRepo -Label 'committed'
    [IO.File]::WriteAllText((Join-Path $root $committedName), "export const a = 1;`n", [Text.UTF8Encoding]::new($false))
    $null = & git -C $root add -A 2>&1
    $null = & git -C $root commit --quiet -m 'feat: a' 2>&1
    $result = Test-ReviewCampaignCoverageDeltaHasImplementation -RepoRoot $root
    Assert-True ([bool]$result.has_implementation -and [string]$result.reason -ceq ('implementation-present:' + $committedName)) ("a committed non-ASCII source file is named literally (got: {0})" -f $result.reason)

    $untrackedName = 'src/caf' + [char]0x00E9 + '.ts'
    $root = New-FeatureRepo -Label 'untracked'
    [IO.File]::WriteAllText((Join-Path $root $untrackedName), "export const b = 2;`n", [Text.UTF8Encoding]::new($false))
    $result = Test-ReviewCampaignCoverageDeltaHasImplementation -RepoRoot $root
    Assert-True ([bool]$result.has_implementation -and [string]$result.reason -ceq ('implementation-present:' + $untrackedName)) ("an uncommitted non-ASCII source file is named literally (got: {0})" -f $result.reason)

    $root = New-FeatureRepo -Label 'renamed' -OnMain 'src/old name.ts'
    $null = & git -C $root mv 'src/old name.ts' 'src/new name.ts' 2>&1
    $result = Test-ReviewCampaignCoverageDeltaHasImplementation -RepoRoot $root
    Assert-True ([bool]$result.has_implementation -and [string]$result.reason -ceq 'implementation-present:src/new name.ts') ("a staged rename is named by its new path (got: {0})" -f $result.reason)
}
finally {
    if (Test-Path -LiteralPath $script:Work) { Remove-Item -LiteralPath $script:Work -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($script:Failures.Count -gt 0) {
    Write-Host ("coverage delta paths: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
Write-Host ("coverage delta paths: all {0} assertions pass" -f $script:AssertionCount) -ForegroundColor Green
exit 0
