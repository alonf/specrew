#requires -Version 7.0
# specrew-test-home: not-a-writer - loads conformance-turn-delta.ps1 and reads the turn snapshot of temp git repositories; runs no Specrew entry point and no hook
#
# Feature 207 round 2 sweep (reader 1; the reviewer session's ruling, with finding-711a4cc7460f83fa, rework on T011).
# Get-SpecrewTurnSnapshot's own read (when no hook snapshot describes the project) parsed plain porcelain lines:
# core.quotepath=false stops octal escapes but git still quotes a name with a space, a tab or a double quote (a tab is
# written "\t"), and the parse split any line on " -> " as if it were a rename. So a file named "a -> b.md" was taken
# for "b.md", and one with a tab for the two characters backslash-t.
#
# Neither name can exist as a file on Windows, so the fixture puts them in the INDEX (git update-index --cacheinfo): git
# lists them on every platform as added and missing from the work tree ("AD"), which is all the parse ever sees.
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
. (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/conformance-turn-delta.ps1')
Remove-Item Env:\SPECREW_HOOK_GIT_SNAPSHOT -ErrorAction SilentlyContinue

$work = Join-Path ([IO.Path]::GetTempPath()) ('f207-r1-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    [IO.Directory]::CreateDirectory($work) | Out-Null
    $null = & git -C $work init --quiet 2>&1
    $null = & git -C $work config user.email 'test@example.com'
    $null = & git -C $work config user.name 'Test'
    $null = & git -C $work config core.autocrlf false
    # Windows' git refuses a path NTFS cannot hold, even in the index; the names never reach the disk here.
    $null = & git -C $work config core.protectNTFS false
    [IO.File]::WriteAllText((Join-Path $work 'README.md'), "# Fixture`n", [Text.UTF8Encoding]::new($false))
    $null = & git -C $work add -A 2>&1
    $null = & git -C $work commit --quiet -m base 2>&1
    $blob = ([string](& git -C $work hash-object -w -- README.md)).Trim()
    $arrowName = 'docs/a -> b.md'
    $tabName = 'docs/tab' + [char]9 + 'here.md'
    foreach ($name in $arrowName, $tabName) { $null = & git -C $work update-index --add --cacheinfo ('100644,{0},{1}' -f $blob, $name) 2>&1 }
    $listed = @(& git -C $work ls-files)
    Assert-True ($listed.Count -eq 3) ("fixture: the index holds the two unusual names besides README.md ({0} entries)" -f $listed.Count)

    $turn = Get-SpecrewTurnSnapshot -ProjectRoot $work
    $paths = @($turn.entries | ForEach-Object { [string]$_.path })
    Assert-True ([bool]$turn.available) ("the turn snapshot is available (reason: {0})" -f $turn.reason)
    Assert-True ($paths -ccontains $arrowName) ("a name containing a literal "" -> "" is read as itself, not as a rename (paths: {0})" -f (($paths | ForEach-Object { $_ -replace "`t", '<TAB>' }) -join ' | '))
    Assert-True ($paths -ccontains $tabName) ("a name containing a tab is read as itself (paths: {0})" -f (($paths | ForEach-Object { $_ -replace "`t", '<TAB>' }) -join ' | '))
    Assert-True (@($paths | Where-Object { $_ -match '"' -or $_ -ceq 'b.md' -or $_ -ceq 'docs/b.md' }).Count -eq 0) 'no path keeps a quote or is cut at the arrow'
}
finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($script:Failures.Count -gt 0) {
    Write-Host ("turn delta status paths: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
Write-Host ("turn delta status paths: all {0} assertions pass" -f $script:AssertionCount) -ForegroundColor Green
exit 0
