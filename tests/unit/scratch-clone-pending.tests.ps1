#requires -Version 7.0
# specrew-test-home: not-a-writer - creates temp git repositories and scratch clones, and reads two suites' text; runs no Specrew entry point and no hook
#
# Feature 207 round 2 (the reviewer session's ruling after the sweep; rework on T011). The real-dispatcher harnesses
# (hook-run-git-snapshot, hook-run-status-reader-missing) clone this repository at HEAD and carry the checkout's
# uncommitted changes over with `git diff HEAD | Set-Content` and `git apply`, whose failure they discarded. Measured:
# the pipeline rewrites the patch's line endings, so a change to a file with CRLF lines in the work tree (the runtime
# claims file) failed to apply, git apply refused the whole patch, and the suite ran the COMMITTED head without saying
# so - a false red here, and a false green whenever the committed head passes and the uncommitted change would not.
# The one helper writes the patch with git itself and stops the suite with a clear error when it does not apply.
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
$helper = Join-Path $repoRoot 'tests/support/scratch-clone-pending.ps1'
Assert-True (Test-Path -LiteralPath $helper -PathType Leaf) 'the shared helper exists: tests/support/scratch-clone-pending.ps1'
$helperLoaded = $false
if (Test-Path -LiteralPath $helper -PathType Leaf) { . $helper; $helperLoaded = [bool](Get-Command -Name 'Copy-SpecrewPendingChangesToClone' -ErrorAction SilentlyContinue) }

function New-SourceAndClone {
    param([string]$Work, [string]$Name)
    $source = Join-Path $Work "$Name-source"
    [IO.Directory]::CreateDirectory($source) | Out-Null
    $null = & git -C $source init --quiet 2>&1
    $null = & git -C $source config user.email 'test@example.com'
    $null = & git -C $source config user.name 'Test'
    [IO.File]::WriteAllText((Join-Path $source 'claims.yml'), "one: 1`ntwo: 2`nthree: 3`n", [Text.UTF8Encoding]::new($false))
    [IO.File]::WriteAllText((Join-Path $source 'code.txt'), "alpha`nbeta`n", [Text.UTF8Encoding]::new($false))
    $null = & git -C $source add -A 2>&1
    $null = & git -C $source commit --quiet -m base 2>&1
    $clone = Join-Path $Work "$Name-clone"
    $null = & git clone -q --shared --no-checkout $source $clone 2>&1
    $null = & git -C $clone -c advice.detachedHead=false checkout -q --detach ([string](& git -C $source rev-parse HEAD)) 2>&1
    return [pscustomobject]@{ Source = $source; Clone = $clone }
}

$work = Join-Path ([IO.Path]::GetTempPath()) ('f207-pending-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    [IO.Directory]::CreateDirectory($work) | Out-Null
    if ($helperLoaded) {
        Write-Host 'Case 1: a change to a file with CRLF lines in the work tree is carried over'
        $pair = New-SourceAndClone -Work $work -Name 'crlf'
        [IO.File]::WriteAllText((Join-Path $pair.Source 'claims.yml'), "one: 1`r`ntwo: 2`r`nthree: 3`r`nfour: 4`r`n", [Text.UTF8Encoding]::new($false))
        [IO.File]::WriteAllText((Join-Path $pair.Source 'code.txt'), "alpha`nbeta`ngamma`n", [Text.UTF8Encoding]::new($false))
        $err = $null
        try { $null = Copy-SpecrewPendingChangesToClone -SourceRoot $pair.Source -CloneRoot $pair.Clone -PatchPath (Join-Path $work 'crlf.patch') } catch { $err = $_.Exception.Message }
        Assert-True ($null -eq $err) ("the patch applies ({0})" -f $err)
        Assert-True (([IO.File]::ReadAllText((Join-Path $pair.Clone 'code.txt')).Replace("`r`n", "`n")) -ceq "alpha`nbeta`ngamma`n") 'the clone carries the uncommitted code change (line endings as the checkout writes them)'
        Assert-True (([IO.File]::ReadAllText((Join-Path $pair.Clone 'claims.yml'))) -match 'four: 4') 'and the CRLF file''s change'

        Write-Host 'Case 2: an unrelated dirty file that cannot apply stops the suite with a clear error'
        $pair = New-SourceAndClone -Work $work -Name 'conflict'
        [IO.File]::WriteAllText((Join-Path $pair.Source 'claims.yml'), "one: 1`ntwo: changed`nthree: 3`n", [Text.UTF8Encoding]::new($false))
        [IO.File]::WriteAllText((Join-Path $pair.Source 'code.txt'), "alpha`nbeta`ngamma`n", [Text.UTF8Encoding]::new($false))
        [IO.File]::WriteAllText((Join-Path $pair.Clone 'claims.yml'), "something else entirely`n", [Text.UTF8Encoding]::new($false))
        $err = $null
        try { $null = Copy-SpecrewPendingChangesToClone -SourceRoot $pair.Source -CloneRoot $pair.Clone -PatchPath (Join-Path $work 'conflict.patch') } catch { $err = $_.Exception.Message }
        Assert-True ($null -ne $err -and $err -match 'could not be applied' -and $err -match 'claims\.yml') ("the helper throws, naming the file git refused (got: {0})" -f $err)
        Assert-True (([IO.File]::ReadAllText((Join-Path $pair.Clone 'code.txt')).Replace("`r`n", "`n")) -ceq "alpha`nbeta`n") 'and nothing was half-applied'
    }

    Write-Host 'Case 3: both real-dispatcher harnesses use the helper, and neither applies a patch itself'
    foreach ($suite in 'tests/integration/hook-run-git-snapshot.tests.ps1', 'tests/integration/hook-run-status-reader-missing.tests.ps1') {
        $text = [IO.File]::ReadAllText((Join-Path $repoRoot $suite))
        Assert-True ($text -match 'Copy-SpecrewPendingChangesToClone' -and $text -notmatch 'git[^\r\n]*\bapply\b') ("{0} carries the changes through the helper" -f $suite)
    }
}
finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($script:Failures.Count -gt 0) {
    Write-Host ("scratch clone pending: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
Write-Host ("scratch clone pending: all {0} assertions pass" -f $script:AssertionCount) -ForegroundColor Green
exit 0
